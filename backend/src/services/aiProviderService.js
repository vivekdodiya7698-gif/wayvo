const axios = require('axios');
const env = require('../config/environment');
const { pool } = require('../config/database');
const {
  executeTrackedRequest,
  getActiveCredentialForProvider,
  getProviderRecord,
} = require('./apiUsageTrackingService');

async function resolveGeminiKey() {
  if (env.geminiApiKey && String(env.geminiApiKey).trim()) {
    return String(env.geminiApiKey).trim();
  }
  const vaultKey = await getActiveCredentialForProvider('gemini_ai');
  return vaultKey ? String(vaultKey).trim() : '';
}

async function fetchGroundingDestinations({ queryNames = [], stateHint = '' }) {
  try {
    const terms = queryNames.map((n) => String(n || '').trim()).filter(Boolean);
    const like = terms[0] ? `%${terms[0]}%` : (stateHint ? `%${stateHint}%` : '%');
    const [rows] = await pool.query(
      `SELECT d.id, d.name, d.district, d.visit_minutes, d.latitude, d.longitude,
              c.name AS city_name, s.name AS state_name, cat.name AS category_name
       FROM destinations d
       JOIN cities c ON c.id = d.city_id
       JOIN states s ON s.id = d.state_id
       JOIN destination_categories cat ON cat.id = d.category_id
       WHERE d.is_active = 1 AND d.deleted_at IS NULL
         AND (d.name LIKE ? OR c.name LIKE ? OR s.name LIKE ? OR d.is_popular = 1)
       ORDER BY d.is_featured DESC, d.is_popular DESC
       LIMIT 12`,
      [like, like, like],
    );
    return rows;
  } catch (_) {
    return [];
  }
}

function buildCuratedFallbackPlan({
  fromName = 'Origin',
  toName = 'Destination',
  stops = [],
  days = 2,
  budgetInr = null,
  travelMode = 'car',
  travellers = 2,
  groundedDestinations = [],
}) {
  const safeDays = Math.max(1, Math.min(14, Number(days) || 2));
  const routeChain = [fromName, ...stops.filter(Boolean), toName].filter(Boolean);
  const perDay = [];

  for (let d = 1; d <= safeDays; d += 1) {
    const legStart = routeChain[Math.min(d - 1, Math.max(0, routeChain.length - 1))] || fromName;
    const legEnd =
      d === safeDays
        ? toName
        : routeChain[Math.min(d, Math.max(0, routeChain.length - 1))] || toName;
    const suggested = groundedDestinations
      .slice((d - 1) * 2, (d - 1) * 2 + 2)
      .map((g) => `${g.name} (${g.city_name})`);

    perDay.push({
      day: d,
      title: `Day ${d}: ${legStart} → ${legEnd}`,
      focus: suggested.length > 0
        ? `Visit ${suggested.join(' and ')}`
        : `Explore scenic halts along ${legStart} to ${legEnd}`,
      breakTip:
        travelMode === 'bike'
          ? 'Plan a hydration + fuel break every 90–120 km.'
          : 'Plan a refreshment and stretch stop mid-journey (~2–3 hrs in).',
      overnightRecommendation: d < safeDays ? `Overnight halt near ${legEnd}` : null,
    });
  }

  return {
    provider: 'tripmitra_curated_planner',
    aiPowered: false,
    summary: `${safeDays}-day ${travelMode.toUpperCase()} itinerary from ${fromName} to ${toName} for ${travellers} traveller(s). Distances, hotel availability, and weather forecasts remain verified separately via OSRM, OpenWeatherMap, and curated DB listings.`,
    dayWisePlan: perDay,
    suggestedAttractions: groundedDestinations.slice(0, 6).map((g) => ({
      id: Number(g.id),
      name: g.name,
      city: g.city_name,
      state: g.state_name,
      category: g.category_name,
      visitMinutes: Number(g.visit_minutes || 90),
    })),
    budgetNote: budgetInr
      ? `Target budget guidance: INR ${Number(budgetInr).toLocaleString()} total across fuel, meals, and optional stays.`
      : 'Use the Fuel & Expense Calculator on the trip summary to track real estimates.',
    disclaimer:
      'AI/curated recommendations assist trip organization only and do not invent live hotel prices, availability, weather, or distances.',
  };
}

/**
 * Generates grounded AI travel plans (Gemini if configured & active, otherwise deterministic DB planner).
 */
async function generateTripSuggestions(payload = {}, userId = null, httpPost = axios.post) {
  const fromName = String(payload.fromName || 'Ahmedabad').trim();
  const toName = String(payload.toName || 'Mumbai').trim();
  const stops = Array.isArray(payload.stops) ? payload.stops.map(String) : [];
  const days = Math.max(1, Math.min(14, Number(payload.days) || Math.max(1, stops.length + 1)));
  const budgetInr = payload.budgetInr ? Number(payload.budgetInr) : null;
  const travelMode = String(payload.travelMode || 'car');
  const travellers = Math.max(1, Number(payload.travellers) || 2);

  const grounded = await fetchGroundingDestinations({
    queryNames: [toName, ...stops, fromName],
  });
  const fallback = buildCuratedFallbackPlan({
    fromName,
    toName,
    stops,
    days,
    budgetInr,
    travelMode,
    travellers,
    groundedDestinations: grounded,
  });

  const provider = await getProviderRecord('gemini_ai');
  if (provider && provider.is_active === 0) {
    return fallback;
  }
  const apiKey = await resolveGeminiKey();
  if (!apiKey) {
    return fallback;
  }

  const endpointBase = provider?.endpoint_url || 'https://generativelanguage.googleapis.com/v1beta';
  const modelName = env.geminiModel || 'gemini-2.0-flash';
  const url = `${endpointBase.replace(/\/$/, '')}/models/${modelName}:generateContent?key=${apiKey}`;

  const groundingList = grounded
    .slice(0, 8)
    .map((g) => `- ${g.name} (${g.city_name}, ${g.state_name}) [${g.category_name}]`)
    .join('\n');

  const promptText = [
    `You are TripMitra AI Travel Assistant. Create a practical JSON response ONLY (no markdown fences) for:`,
    `From: ${fromName}, Stops: ${stops.join(', ') || 'None'}, To: ${toName}, Days: ${days}, Travellers: ${travellers}, Mode: ${travelMode}, Budget INR: ${budgetInr || 'Flexible'}.`,
    `Curated verified DB places you may reference:\n${groundingList}`,
    `STRICT RULES: Do NOT invent room prices, availability, customer ratings, distances in km, or fake weather numbers.`,
    `Return JSON with keys: "summary" (string), "dayWisePlan" (array of {day, title, focus, breakTip, overnightRecommendation}), "travelTips" (array of 3 concise strings).`,
  ].join('\n');

  try {
    const res = await executeTrackedRequest({
      providerKey: 'gemini_ai',
      serviceName: 'Gemini AI Travel Assistant',
      endpointCategory: 'generate_itinerary',
      sourceModule: 'ai_assistant',
      userId,
      httpMethod: 'POST',
      runner: () =>
        httpPost(
          url,
          {
            contents: [{ parts: [{ text: promptText }] }],
            generationConfig: { temperature: 0.4, maxOutputTokens: 900 },
          },
          { timeout: 12000 },
        ),
    });

    const rawText = res.data?.candidates?.[0]?.content?.parts?.[0]?.text || '';
    const cleaned = rawText.replace(/```json|```/gi, '').trim();
    const parsed = JSON.parse(cleaned);
    return {
      ...fallback,
      provider: 'gemini_ai',
      aiPowered: true,
      summary: parsed.summary || fallback.summary,
      dayWisePlan:
        Array.isArray(parsed.dayWisePlan) && parsed.dayWisePlan.length > 0
          ? parsed.dayWisePlan
          : fallback.dayWisePlan,
      travelTips: Array.isArray(parsed.travelTips) ? parsed.travelTips : [],
    };
  } catch (_) {
    return fallback;
  }
}

async function getTravelTips({ destination = '', weatherCondition = '' }) {
  try {
    const [rows] = await pool.query(
      "SELECT title, body FROM app_content WHERE content_type = 'tip' AND is_published = 1 ORDER BY updated_at DESC LIMIT 5",
    );
    const tips = rows.map((r) => ({ title: r.title, body: r.body }));
    if (destination || weatherCondition) {
      tips.unshift({
        title: `Route Guidance${destination ? ` for ${destination}` : ''}`,
        body: weatherCondition
          ? `Current condition (${weatherCondition}): adjust departure buffer and check route weather along intermediate stops.`
          : 'Confirm fuel stops and check route weather prior to starting your journey.',
      });
    }
    return { tips };
  } catch (_) {
    return {
      tips: [
        {
          title: 'Pre-Trip Checklist',
          body: 'Verify route weather along intermediate stops, keep offline itinerary handy, and take breaks every 2–3 hours.',
        },
      ],
    };
  }
}

module.exports = {
  generateTripSuggestions,
  getTravelTips,
};
