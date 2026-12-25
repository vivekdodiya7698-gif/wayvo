/**
 * Idempotent seed script for the 4 new Dwarka-region approved destinations:
 *   16 — Bet Dwarka
 *   17 — Nageshwar Mahadev Temple
 *   18 — Shivrajpur Beach
 *   19 — Rukmini Mandir
 *
 * Preserves all existing destinations (1, 3, 4, 5, 15), users, trips, and expenses.
 * Uses only the user's exact uploaded image groups (11 photographs total).
 */
const fs = require('fs');
const path = require('path');
const crypto = require('crypto');

process.chdir(path.resolve(__dirname, '..'));
const { pool, withTransaction } = require('../src/config/database');

const UPLOAD_DIR = path.resolve(__dirname, '..', 'uploads', 'destinations');
const VERIFIED_DATE = '2026-12-23';

function sha256Of(filename) {
  const fullPath = path.join(UPLOAD_DIR, filename);
  if (!fs.existsSync(fullPath)) {
    throw new Error(`Missing required destination image file: ${fullPath}`);
  }
  const buf = fs.readFileSync(fullPath);
  return crypto.createHash('sha256').update(buf).digest('hex');
}

const DESTINATIONS = [
  {
    id: 16,
    stateId: 7, // Gujarat
    cityId: 4, // Dwarka
    categoryId: 2, // Religious Places
    name: 'Bet Dwarka',
    slug: 'bet-dwarka',
    district: 'Devbhumi Dwarka',
    address: 'Bet Dwarka Island (Beyt Shankhodhar), Near Okha, Devbhumi Dwarka, Gujarat 361350',
    summary:
      'Sacred island in the Gulf of Kutch believed to be the residential abode of Lord Krishna, connected to the mainland via India’s longest cable-stayed bridge (Sudarshan Setu) and Okha Jetty ferries.',
    latitude: 22.4494,
    longitude: 69.1172,
    openingHours: '06:30 AM – 12:30 PM, 05:00 PM – 09:00 PM',
    ticketPriceAdult: 0,
    ticketPriceChild: 0,
    visitMinutes: 150,
    rating: 4.8,
    isIndoor: false,
    isFeatured: true,
    isPopular: true,
    history: {
      historicalBackground:
        'Also known as Beyt Shankhodhar, Bet Dwarka is revered as the original residential palace of Lord Krishna during his rule over ancient Dwaraka. Archaeological explorations around the island coast have revealed ancient maritime artifacts and submerged stone structures.',
      constructionPeriod: 'Ancient origins; present temple structures expanded in 15th–19th centuries',
      importantEvents:
        'Linked closely to the legend of Krishna welcoming his childhood friend Sudama with humble hospitality. Connected to the mainland by the 2.32 km Sudarshan Setu bridge inaugurated in February 2024.',
      architecture:
        'Traditional coastal Vaishnavite shrine complex surrounded by narrow island lanes, housing the main Keshavraiji (Dwarkadhish) sanctum and multiple smaller shrines to Krishna’s consorts.',
      culturalSignificance:
        'A vital stop of the Dwarka pilgrimage circuit alongside Dwarkadhish Temple, Nageshwar Mahadev, and Rukmini Mandir.',
      famousFacts:
        'Accessible both by road over the toll-free Sudarshan Setu (2.32 km) and by traditional passenger ferry (20–25 min) from Okha Jetty.',
      touristTips:
        'Verify midday temple closure (12:30 PM – 5:00 PM) before crossing; carry drinking water, sun protection, and modest attire.',
    },
    specialInfo: {
      en: {
        aboutPlace:
          'Bet Dwarka (Beyt Shankhodhar) is a serene island off the coast of Okha in the Gulf of Kutch, Devbhumi Dwarka, Gujarat. Revered in Hindu tradition as the ancient home of Lord Krishna, it blends island coastal scenery, maritime history, and vibrant pilgrimage life.',
        whySpecial:
          'Combines sacred Krishna heritage (famous for the Sudama–Krishna meeting), coastal island geography, and seamless road access across India’s longest cable-stayed bridge, Sudarshan Setu (2.32 km).',
        historyBackground:
          'Regarded as part of ancient Dwaraka where Lord Krishna resided while conducting royal affairs in Dwarka city. The present Bet Dwarka Temple (Shri Keshavraiji / Dwarkadhish) reflects centuries of Vaishnavite devotion, with coastal archaeology near Okha–Bet Dwarka shedding light on ancient western Indian sea trade.',
        historicalImportance:
          'Historically served as a strategic coastal port and pilgrimage island in the Gulf of Kutch. Its name "Shankhodhar" references the abundant conch shells (shankh) historically found along its sandy shores.',
        culturalReligiousImportance:
          'Devotees believe a Dwarka pilgrimage is fulfilled by visiting Bet Dwarka. Traditional offerings include rice (tandul) commemorating Sudama’s gift to Lord Krishna.',
        famousAttractions:
          'Bet Dwarka Temple (Shri Keshavraiji), Sudarshan Setu viewpoint, Okha–Bet Dwarka Ferry Jetty, Hanuman Dandi Temple, Dunny Point beach coast, and nearby coastal shrines.',
        interestingFacts:
          '• Sudarshan Setu (inaugurated Feb 2024) spans 2.32 km and is open 24/7 toll-free.\n• Traditional shared passenger ferries run from Okha Jetty (~6:00 AM – 7:00 PM, ~20–25 min crossing, approx. ₹40–50 per person).\n• Ferry services may pause during rough seas or strong monsoon winds.',
        architectureUniqueFeatures:
          'Island temple courtyard featuring ornate golden-toned entrance gateways, carved pillars, peacock motifs, and traditional coastal shrines linked by compact lanes.',
        bestTimeToVisit:
          'October to March for pleasant coastal weather, calm seas, and comfortable island exploration. Early morning visits avoid afternoon heat and midday closure.',
        travelTips:
          'How to reach: ~30–33 km north of Dwarka via NH-51 toward Okha, then cross Sudarshan Setu by car/taxi or take the ferry from Okha Jetty. Nearest rail: Okha (3 km to jetty) / Dwarka (~32 km). Nearest airport: Jamnagar (~150 km). Nearby attractions: Dwarkadhish Temple, Nageshwar Mahadev, Gopi Talav, Shivrajpur Beach, Rukmini Mandir. Guidelines: Dress modestly, keep beaches plastic-free, follow ferry life-jacket rules, and note temple closes 12:30 PM – 5:00 PM. Sources: Gujarat Tourism (gujarattourism.com), Shree Dwarkadhish & Bet Dwarka guides. Last verified: 2026-12-23.',
      },
      gu: {
        aboutPlace:
          'બેટ દ્વારકા (બેટ શંખોદ્ધાર) ગુજરાતના દેવભૂમિ દ્વારકા જિલ્લામાં ઓખા નજીક કચ્છના અખાતમાં આવેલો પવિત્ર ટાપુ છે. પરંપરા અનુસાર આ સ્થળ ભગવાન શ્રીકૃષ્ણનું મૂળ નિવાસસ્થાન માનવામાં આવે છે.',
        whySpecial:
          'શ્રીકૃષ્ણ અને સુદામાની અમર મિત્રતા સાથે જોડાયેલું આ સ્થળ હવે ભારતના સૌથી લાંબા કેબલ-સ્ટેડ બ્રિજ "સુદર્શન સેતુ" (૨.૩૨ કિમી) દ્વારા સીધું જ જમીનમાર્ગે જોડાયેલું છે.',
        historyBackground:
          'પ્રાચીન દ્વારકાના ભાગરૂપે ઓળખાતા બેટ દ્વારકામાં કેશવરાયજી (દ્વારકાધીશ) મંદિર અને અનેક પૌરાણિક મંદિરો આવેલા છે. અહીંની દરિયાઈ સીમાઓ પાસે પુરાતત્ત્વીય સંશોધનોમાં પ્રાચીન બંદર સંસ્કૃતિના અવશેષો મળ્યા છે.',
        historicalImportance:
          'કચ્છના અખાતનું ઐતિહાસિક બંદર અને યાત્રાધામ હોવા ઉપરાંત અહીં શંખોની વિપુલતાને કારણે તેને "શંખોદ્ધાર" પણ કહેવાય છે.',
        culturalReligiousImportance:
          'દ્વારકાની યાત્રા બેટ દ્વારકાના દર્શન વિના અધૂરી માનવામાં આવે છે. ભક્તો સુદામાની ભેટની સ્મૃતિમાં ચોખા (તંદુલ) અર્પણ કરે છે.',
        famousAttractions:
          'બેટ દ્વારકા મંદિર (શ્રી કેશવરાયજી), સુદર્શન સેતુ, ઓખા-બેટ દ્વારકા ફેરી જેટી, હનુમાન દાંડી મંદિર અને ડની પોઈન્ટ બીચ.',
        interestingFacts:
          '• સુદર્શન સેતુ (ફેબ્રુઆરી ૨૦૨૪ માં ઉદ્ઘાટન) ૨.૩૨ કિમી લાંબો અને ૨૪/૭ ટોલ-ફ્રી છે.\n• ઓખા જેટીથી પરંપરાગત ફેરી બોટ (~સવારે ૬:૦૦ થી સાંજે ૭:૦૦, ૨૦–૨૫ મિનિટ, અંદાજે ₹૪૦–૫૦ પ્રતિ વ્યક્તિ).\n• ભારે પવન અથવા ચોમાસામાં ફેરી બંધ રહી શકે છે.',
        architectureUniqueFeatures:
          'સોનેરી રંગનું ભવ્ય પ્રવેશદ્વાર, મોરપંખની કોતરણી અને સાંકડી ટાપુ ગલીઓમાં આવેલા પરંપરાગત વૈષ્ણવ મંદિરો.',
        bestTimeToVisit:
          'ઓક્ટોબરથી માર્ચ દરમિયાન હવામાન ખુશનુમા રહે છે. બપોરની ગરમી અને મંદિર બંધ થવાના સમયને ટાળવા સવારે મુલાકાત લેવી ઉત્તમ છે.',
        travelTips:
          'કેવી રીતે પહોંચવું: દ્વારકાથી અંદાજે ૩૦–૩૩ કિમી દૂર ઓખા પહોંચી સુદર્શન સેતુ અથવા ફેરી દ્વારા જઈ શકાય છે. નજીકનું રેલવે સ્ટેશન: ઓખા / દ્વારકા. નજીકનું એરપોર્ટ: જામનગર (~૧૫૦ કિમી). મંદિર બપોરે ૧૨:૩૦ થી ૫:૦૦ બંધ રહે છે. સાદાં વસ્ત્રો પહેરો અને સ્વચ્છતા જાળવો.',
      },
    },
    schedule: {
      weeklyClosedDay: null,
      lunchBreakInfo: '12:30 PM – 5:00 PM (Midday Temple Closure)',
      lastEntryTime: '8:30 PM',
      entryFeeVerified:
        'Temple entry: Free. Sudarshan Setu road bridge: Toll-free (24/7). Optional Okha Jetty public ferry: approx. ₹40–50 per person one-way.',
      requiredBookingInfo:
        'No mandatory advance booking for temple darshan. Ferry tickets purchased at Okha Jetty counter.',
      festivalSpecialTimings:
        'Extended darshan hours during Janmashtami, Holi, and Diwali; Mangla Aarti around 6:30 AM. Ferry may pause in rough weather.',
      verificationSource: 'Gujarat Tourism & Bet Dwarka / Sudarshan Setu Public Schedule (gujarattourism.com)',
      slots: [
        { label: 'Morning Darshan', open: '06:30:00', close: '12:30:00', notes: 'Mangla Aarti ~6:30 AM' },
        { label: 'Evening Darshan', open: '17:00:00', close: '21:00:00', notes: 'Evening prayers & closing' },
      ],
    },
    images: [
      // Exact Image Group 1: Images 1, 2, 3 (Cover = Image 3 full entrance)
      {
        filename: 'bet_dwarka_1_entrance.jpg',
        caption: 'Bet Dwarka — Shri Sone Ki Dwarka Pavan Dham Main Entrance',
        attribution: 'User Upload — Bet Dwarka (Image 3)',
        source: 'user_upload',
        isPrimary: true,
        sortOrder: 1,
      },
      {
        filename: 'bet_dwarka_2_facade.jpg',
        caption: 'Bet Dwarka — Golden Temple Entrance Facade & Krishna Motif',
        attribution: 'User Upload — Bet Dwarka (Image 1)',
        source: 'user_upload',
        isPrimary: false,
        sortOrder: 2,
      },
      {
        filename: 'bet_dwarka_3_route_map.jpg',
        caption: 'Dwarka Pilgrimage Route Map highlighting Bet Dwarka & Nearby Shrines',
        attribution: 'User Upload — Bet Dwarka (Image 2)',
        source: 'user_upload',
        isPrimary: false,
        sortOrder: 3,
      },
    ],
  },
  {
    id: 17,
    stateId: 7,
    cityId: 4,
    categoryId: 2,
    name: 'Nageshwar Mahadev Temple',
    slug: 'nageshwar-mahadev-temple',
    district: 'Devbhumi Dwarka',
    address: 'Daarukavanam, Dwarka–Okha Highway, Devbhumi Dwarka, Gujarat 361335',
    summary:
      'One of the twelve traditionally recognized sacred Jyotirlingas of Lord Shiva, renowned for its subterranean sanctum and iconic 25-metre (85 ft) seated Lord Shiva statue.',
    latitude: 22.3359,
    longitude: 69.0869,
    openingHours: '06:00 AM – 12:30 PM, 05:00 PM – 09:30 PM',
    ticketPriceAdult: 0,
    ticketPriceChild: 0,
    visitMinutes: 90,
    rating: 4.9,
    isIndoor: false,
    isFeatured: true,
    isPopular: true,
    history: {
      historicalBackground:
        'Situated along the route between Dwarka and Bet Dwarka in the area identified with ancient Daarukavanam, Nageshwar Mahadev Temple is widely revered as one of the twelve sacred Jyotirlingas of Lord Shiva.',
      constructionPeriod: 'Ancient Jyotirlinga tradition; modern temple complex rebuilt late 20th century',
      importantEvents:
        'According to the Shiva Purana, Lord Shiva appeared here to protect his devotee Supriya from the demon Daruka. Draws huge crowds every Maha Shivaratri and Shravan month.',
      architecture:
        'Built in classic vibrant sandstone/pink-stone Nagara style with a calm underground garbhagriha housing the Dwarkashila (coral stone) Jyotirlinga, complemented by a towering 25 m (85 ft) seated Shiva statue in the forecourt.',
      culturalSignificance:
        'Symbolizes divine protection from fear, negativity, and poison (spiritual and worldly), deeply respected by Shaivite pilgrims across India.',
      famousFacts:
        'The giant outdoor Lord Shiva statue stands approximately 25 metres (85 feet) tall and is visible from far along the highway.',
      touristTips:
        'Men entering the inner sanctum for Abhishek traditionally wear dhoti; photography inside the inner sanctum is restricted. Closed midday 12:30 PM – 5:00 PM.',
    },
    specialInfo: {
      en: {
        aboutPlace:
          'Nageshwar Mahadev Temple (Nagnath), located about 17–18 km from Dwarka along the Okha–Bet Dwarka road, is one of the twelve traditionally recognized Jyotirlingas dedicated to Lord Shiva.',
        whySpecial:
          'Holds immense spiritual prestige as a Jyotirlinga shrine combined with one of Gujarat’s most recognizable sacred landmarks — a colossal 25-metre (85 ft) seated statue of Lord Shiva overlooking peaceful open grounds.',
        historyBackground:
          'Mentioned in the sacred Shiva Purana as the shrine in Daarukavanam, where Lord Shiva manifested as a column of light (Jyotirlinga) to rescue his devotee Supriya from the demon Daruka and his wife Daruki. The modern temple complex underwent major restoration in the late 20th century.',
        historicalImportance:
          'A centuries-old Shaivite pilgrimage destination anchoring the spiritual circuit of Saurashtra alongside Somnath Jyotirlinga and Dwarkadhish Temple.',
        culturalReligiousImportance:
          'Thousands gather daily for Rudrabhishek, Bhasma/evening Aarti, and Shravan Mondays. Maha Shivaratri is celebrated with night-long devotion and special processions.',
        famousAttractions:
          'Underground Garbhagriha Jyotirlinga (tri-mukhi Rudraksha-like Dwarkashila), 25-metre Giant Lord Shiva Statue, landscaped temple garden courtyard, and nearby Gopi Talav.',
        interestingFacts:
          '• One of the 12 traditionally recognized Jyotirlingas of India.\n• The giant seated Shiva statue rises ~25 m (85 ft) above the temple plaza.\n• Features a south-facing main deity posture, unique among major Jyotirlingas.',
        architectureUniqueFeatures:
          'Vibrant crimson-red and cream Nagara-style temple tower (shikhara) paired with an open meditation garden, traditional colonnades, and a subterranean sanctum descended by stone steps.',
        bestTimeToVisit:
          'October to March for pleasant daylight visits; early mornings (6:00–8:00 AM) are peaceful for Rudrabhishek, and dusk brings striking lighting on the giant statue.',
        travelTips:
          'How to reach: ~17–18 km from Dwarka city via Dwarka–Okha Highway (25–30 min drive). Nearest railway station: Dwarka (~17 km). Nearest airport: Jamnagar (~130 km). Nearby attractions: Gopi Talav, Shivrajpur Beach, Bet Dwarka, Dwarkadhish Temple, Rukmini Mandir. Guidelines: General entry is free; remove footwear outside; inner sanctum photography is restricted; plan around 12:30 PM – 5:00 PM midday break. Sources: Gujarat Tourism (gujarattourism.com), Dwarka Jyotirlinga temple records. Last verified: 2026-12-23.',
      },
      gu: {
        aboutPlace:
          'દ્વારકાથી ઓખા-બેટ દ્વારકા માર્ગે અંદાજે ૧૭–૧૮ કિમી દૂર આવેલું નાગેશ્વર મહાદેવ મંદિર ભગવાન શિવના બાર પવિત્ર જ્યોતિર્લિંગોમાંનું એક પ્રસિદ્ધ તીર્થધામ છે.',
        whySpecial:
          'પવિત્ર જ્યોતિર્લિંગની સાથે અહીં ભગવાન શિવની ૨૫ મીટર (૮૫ ફૂટ) ઊંચી વિશાળ ધ્યાનમગ્ન પ્રતિમા મુખ્ય આકર્ષણનું કેન્દ્ર છે.',
        historyBackground:
          'શિવ પુરાણ અનુસાર પ્રાચીન દારુકાવનમાં ભક્ત સુપ્રિયાની રક્ષા માટે ભગવાન શિવ દારુકાસુરનો વધ કરીને જ્યોતિર્લિંગ સ્વરૂપે અહીં પ્રગટ થયા હતા.',
        historicalImportance:
          'સૌરાષ્ટ્રની પ્રાચીન શૈવ પરંપરાનું આ મહત્વપૂર્ણ કેન્દ્ર સોમનાથ અને દ્વારકાની સાથે યાત્રાનો મુખ્ય ભાગ છે.',
        culturalReligiousImportance:
          'મહાશિવરાત્રી અને શ્રાવણ માસના સોમવારે અહીં લાખો શ્રદ્ધાળુઓ દર્શન અને રુદ્રાભિષેક માટે આવે છે.',
        famousAttractions:
          'ભૂગર્ભ ગર્ભગૃહમાં બિરાજમાન નાગેશ્વર જ્યોતિર્લિંગ, ૨૫ મીટર ઊંચી શિવ પ્રતિમા, શાંત મંદિર પરિસર અને નજીકનું ગોપી તળાવ.',
        interestingFacts:
          '• ભારતના ૧૨ પવિત્ર જ્યોતિર્લિંગોમાંનું એક.\n• વિશાળ શિવ પ્રતિમાની ઊંચાઈ અંદાજે ૨૫ મીટર (૮૫ ફૂટ) છે.\n• અહીંનું જ્યોતિર્લિંગ દક્ષિણામુખી માનવામાં આવે છે.',
        architectureUniqueFeatures:
          'લાલ અને સફેદ રંગની નાગર શૈલીની ભવ્ય શિખર રચના, વિશાળ ખુલ્લો પ્રાંગણ બગીચો અને પગથિયાં ઉતરીને જવાતું ભૂગર્ભ ગર્ભગૃહ.',
        bestTimeToVisit:
          'ઓક્ટોબરથી માર્ચ શ્રેષ્ઠ સમય છે. સવારે ૬:૦૦ થી ૮:૦૦ વાગ્યે શાંત દર્શન અને સાંજે આરતીનો વિશેષ લાભ મળે છે.',
        travelTips:
          'કેવી રીતે પહોંચવું: દ્વારકાથી અંદાજે ૧૭–૧૮ કિમી (૨૫–૩૦ મિનિટ ડ્રાઇવ). નજીકનું રેલવે સ્ટેશન: દ્વારકા. નજીકનું એરપોર્ટ: જામનગર. પ્રવેશ નિઃશુલ્ક છે; ગર્ભગૃહમાં ફોટોગ્રાફી પર પ્રતિબંધ છે; બપોરે ૧૨:૩૦ થી ૫:૦૦ મંદિર બંધ રહે છે.',
      },
    },
    schedule: {
      weeklyClosedDay: null,
      lunchBreakInfo: '12:30 PM – 5:00 PM (Midday Closure)',
      lastEntryTime: '9:00 PM',
      entryFeeVerified: 'Free entry for all visitors. Optional special Abhishek/Puja charges at temple office.',
      requiredBookingInfo: 'No advance ticket required for general darshan.',
      festivalSpecialTimings:
        'Morning Rudrabhishek 6:00 AM – 8:00 AM; Evening Aarti around 7:00 PM. Extended overnight hours during Maha Shivaratri.',
      verificationSource: 'Gujarat Tourism (gujarattourism.com) & Nageshwar Jyotirlinga Temple Schedule',
      slots: [
        { label: 'Morning Darshan', open: '06:00:00', close: '12:30:00', notes: 'Rudrabhishek 6:00–8:00 AM' },
        { label: 'Evening Darshan', open: '17:00:00', close: '21:30:00', notes: 'Evening Aarti ~7:00 PM' },
      ],
    },
    images: [
      // Exact Image Group 2: Images 4, 5, 6 (Cover = Image 4 giant Shiva statue)
      {
        filename: 'nageshwar_1_statue.jpg',
        caption: 'Nageshwar Mahadev — Iconic 25-metre Seated Lord Shiva Statue',
        attribution: 'User Upload — Nageshwar Mahadev (Image 4)',
        source: 'user_upload',
        isPrimary: true,
        sortOrder: 1,
      },
      {
        filename: 'nageshwar_2_jyotirlinga.jpg',
        caption: 'Nageshwar Jyotirlinga — Sacred Decorated Shivling & Trishul',
        attribution: 'User Upload — Nageshwar Mahadev (Image 5)',
        source: 'user_upload',
        isPrimary: false,
        sortOrder: 2,
      },
      {
        filename: 'nageshwar_3_temple.jpg',
        caption: 'Nageshwar Mahadev Temple — Complex Exterior & Nagara Architecture',
        attribution: 'User Upload — Nageshwar Mahadev (Image 6)',
        source: 'user_upload',
        isPrimary: false,
        sortOrder: 3,
      },
    ],
  },
  {
    id: 18,
    stateId: 7,
    cityId: 4,
    categoryId: 4, // Beaches
    name: 'Shivrajpur Beach',
    slug: 'shivrajpur-beach',
    district: 'Devbhumi Dwarka',
    address: 'Shivrajpur, Dwarka–Okha Coastal Highway, Devbhumi Dwarka, Gujarat 361335',
    summary:
      'Internationally acclaimed Blue Flag certified beach near Dwarka featuring crystal-clear turquoise Arabian Sea waters, white sandy shores, lifeguards, and coastal water sports.',
    latitude: 22.336,
    longitude: 68.948,
    openingHours: '08:00 AM – 07:00 PM',
    ticketPriceAdult: 30,
    ticketPriceChild: 30,
    visitMinutes: 150,
    rating: 4.8,
    isIndoor: false,
    isFeatured: true,
    isPopular: true,
    history: {
      historicalBackground:
        'Stretching gracefully along the Saurashtra coastline 12–14 km north of Dwarka, Shivrajpur Beach evolved from a quiet fishing shoreline into one of India’s premier eco-certified coastal destinations.',
      constructionPeriod: 'Awarded international Blue Flag certification by FEE (Denmark) in 2020',
      importantEvents:
        'Recognized globally under the Foundation for Environmental Education (FEE) Blue Flag program for meeting 33 stringent environmental, water-quality, safety, and accessibility standards.',
      architecture:
        'Eco-friendly solar-powered beach infrastructure, accessible boardwalks, bamboo seating pavilions, watchtowers, changing rooms, and separate swimming vs. water-sport zones.',
      culturalSignificance:
        'Balances sustainable coastal tourism with Devbhumi Dwarka’s pilgrimage heritage, drawing families, swimmers, and marine nature lovers.',
      famousFacts:
        'One of Gujarat’s first Blue Flag beaches, known for calm azure waters, dramatic Arabian Sea sunsets, and seasonal morning dolphin sightings.',
      touristTips:
        'Swim only inside buoy-marked lifeguard zones. Carry hats, reef-safe sunscreen, and extra clothes; respect no-plastic rules.',
    },
    specialInfo: {
      en: {
        aboutPlace:
          'Shivrajpur Beach is a pristine, Blue Flag certified stretch of white sand and clear turquoise sea along the Arabian Sea, situated about 12–14 km from Dwarka on the Okha Highway.',
        whySpecial:
          'Holds international Blue Flag certification (FEE, Denmark) for ultra-clean water quality, eco-friendly solar facilities, lifeguard safety, and accessible pathways—rare among mainland Indian beaches.',
        historyBackground:
          'Historically a tranquil coastal stretch near Shivrajpur village, the beach gained global recognition after earning the prestigious Blue Flag eco-label in 2020 following major conservation and cleanliness initiatives.',
        historicalImportance:
          'Serves as Gujarat’s flagship model for sustainable marine tourism, zero-litter beach management, and coastal biodiversity protection.',
        culturalReligiousImportance:
          'Offers pilgrims and families a rejuvenating natural pause along the Dwarka–Nageshwar–Bet Dwarka coastal circuit.',
        famousAttractions:
          'Blue Flag certified white-sand shore, clear azure swimming zones, approved water-sports arena (jet ski, banana boat, scuba/snorkeling), sunrise/sunset viewing decks, and coastal birdwatching.',
        interestingFacts:
          '• Awarded Blue Flag status based on 33 strict international criteria.\n• Features disabled-friendly beach access mats, clean showers, and solar lighting.\n• Calm early morning tides sometimes reveal dolphins and coastal seabirds.',
        architectureUniqueFeatures:
          'Minimal-footprint eco-infrastructure with wooden walkways, shaded gazebos, watchtowers, solid-waste recycling stations, and clearly zoned aquatic activity corridors.',
        bestTimeToVisit:
          'October to April for pleasant temperatures, calm transparent sea water, and active water sports. Late afternoon (4:00 PM – 6:45 PM) offers the best Arabian Sea sunset views.',
        travelTips:
          'Entry fee: approx. ₹30 per person (parking ~₹50 for 4-wheelers; water sports & lockers charged separately by approved operators). Hours: 8:00 AM – 7:00 PM daily (water activities operate during safe daylight hours). How to reach: 15–20 min drive north of Dwarka (~12–14 km). Nearest rail: Dwarka (~14 km). Nearest airport: Jamnagar (~138 km). Nearby attractions: Nageshwar Mahadev, Dwarkadhish Temple, Rukmini Mandir, Lighthouse. Safety: Obey lifeguard whistles & tide flags; avoid swimming after sunset. Sources: Gujarat Tourism (gujarattourism.com), Devbhumi Dwarka district guidelines. Last verified: 2026-12-23.',
      },
      gu: {
        aboutPlace:
          'શિવરાજપુર બીચ દ્વારકાથી અંદાજે ૧૨–૧૪ કિમી દૂર અરબી સમુદ્ર કિનારે આવેલો આંતરરાષ્ટ્રીય "બ્લુ ફ્લેગ" પ્રમાણિત અત્યંત સ્વચ્છ અને સુંદર દરિયાકિનારો છે.',
        whySpecial:
          'ડેનમાર્કની FEE સંસ્થા દ્વારા આપવામાં આવેલ "બ્લુ ફ્લેગ" પ્રમાણપત્ર તેને ઉત્તમ પાણીની ગુણવત્તા, સ્વચ્છતા, લાઈફગાર્ડ સુરક્ષા અને પર્યાવરણ-મૈત્રીપૂર્ણ સુવિધાઓ માટે વિશ્વસ્તરીય બનાવે છે.',
        historyBackground:
          '૨૦૨૦માં આંતરરાષ્ટ્રીય બ્લુ ફ્લેગ સન્માન મળ્યા બાદ શિવરાજપુર બીચ ગુજરાતનું અગ્રણી ઈકો-ટુરિઝમ દરિયાઈ સ્થળ બન્યું છે.',
        historicalImportance:
          'ટકાઉ દરિયાઈ પર્યટન, પ્લાસ્ટિક-મુક્ત વ્યવસ્થાપન અને દરિયાઈ જીવસૃષ્ટિ સંરક્ષણનું ઉત્તમ ઉદાહરણ.',
        culturalReligiousImportance:
          'દ્વારકા-નાગેશ્વર-બેટ દ્વારકા યાત્રા દરમિયાન પરિવારો માટે આ સૌથી આકર્ષક કુદરતી વિશ્રામ સ્થળ છે.',
        famousAttractions:
          'વાદળી સ્વચ્છ પાણી, સફેદ રેતીનો કિનારો, જેટ સ્કી, બનાના બોટ, સ્કૂબા ડાઇવિંગ/સ્નોર્કલિંગ અને સુંદર સૂર્યાસ્તના દ્રશ્યો.',
        interestingFacts:
          '• ૩૩ આંતરરાષ્ટ્રીય માપદંડોના આધારે બ્લુ ફ્લેગ પ્રમાણપત્ર પ્રાપ્ત.\n• દિવ્યાંગજનો માટે સુલભ પાથવે, સોલાર લાઈટિંગ અને સ્વચ્છ શાવર/ચેન્જિંગ રૂમ.\n• વહેલી સવારે શાંત સમુદ્રમાં ડોલ્ફિન જોવા મળી શકે છે.',
        architectureUniqueFeatures:
          'લાકડાના વોકવે, છાંયડાવાળા પવેલિયન, વોચટાવર અને તરવા તથા વોટર સ્પોર્ટ્સ માટે અલગ સુરક્ષિત ઝોન.',
        bestTimeToVisit:
          'ઓક્ટોબરથી એપ્રિલ શ્રેષ્ઠ સીઝન છે. અદભૂત સૂર્યાસ્ત જોવા સાંજે ૪:૦૦ થી ૬:૪૫ દરમિયાન મુલાકાત લો.',
        travelTips:
          'સમય: સવારે ૮:૦૦ થી સાંજે ૭:૦૦. પ્રવેશ ફી: અંદાજે ₹૩૦ પ્રતિ વ્યક્તિ (પાર્કિંગ અને વોટર સ્પોર્ટ્સ ચાર્જ અલગ). લાઈફગાર્ડના નિર્દેશોનું પાલન કરો અને ફક્ત નિર્ધારિત ઝોનમાં જ સ્નાન કરો. દ્વારકાથી અંદાજે ૧૫–૨૦ મિનિટ ડ્રાઇવ.',
      },
    },
    schedule: {
      weeklyClosedDay: null,
      lunchBreakInfo: null,
      lastEntryTime: '6:30 PM',
      entryFeeVerified:
        'Entry ticket: ₹30 per person. Parking: approx. ₹50 (4-wheeler). Water sports, scuba diving, lockers & showers charged separately.',
      requiredBookingInfo:
        'Entry tickets issued at the Blue Flag gate counter. Water activity slots booked on-site with licensed operators.',
      festivalSpecialTimings:
        'Water sports operate during safe daylight hours and may pause during monsoon or high-tide advisories.',
      verificationSource: 'Gujarat Tourism (gujarattourism.com) & Blue Flag Beach Management',
      slots: [
        { label: 'Beach Visiting Hours', open: '08:00:00', close: '19:00:00', notes: 'Best sunset 5:30–6:45 PM' },
      ],
    },
    images: [
      // Exact Image Group 3: Images 7, 8 (Cover = Image 7 aerial turquoise shore)
      {
        filename: 'shivrajpur_1_aerial.jpg',
        caption: 'Shivrajpur Beach — Aerial View of Blue Flag Certified Coastline & Turquoise Water',
        attribution: 'User Upload — Shivrajpur Beach (Image 7)',
        source: 'user_upload',
        isPrimary: true,
        sortOrder: 1,
      },
      {
        filename: 'shivrajpur_2_activities.jpg',
        caption: 'Shivrajpur Beach — Shoreline & Approved Water Sports Zone',
        attribution: 'User Upload — Shivrajpur Beach (Image 8)',
        source: 'user_upload',
        isPrimary: false,
        sortOrder: 2,
      },
    ],
  },
  {
    id: 19,
    stateId: 7,
    cityId: 4,
    categoryId: 2,
    name: 'Rukmini Mandir',
    slug: 'rukmini-mandir',
    district: 'Devbhumi Dwarka',
    address: 'Rukmini Devi Temple Road, ~2 km Northeast of Dwarkadhish Temple, Dwarka, Gujarat 361335',
    summary:
      'Exquisitely carved 12th-century Nagara-style temple dedicated to Goddess Rukmini, chief queen of Lord Krishna, celebrated for its sculptures and sacred Jal Daan (water offering) tradition.',
    latitude: 22.2564,
    longitude: 68.9673,
    openingHours: '06:30 AM – 12:30 PM, 05:00 PM – 09:00 PM',
    ticketPriceAdult: 0,
    ticketPriceChild: 0,
    visitMinutes: 60,
    rating: 4.8,
    isIndoor: false,
    isFeatured: true,
    isPopular: true,
    history: {
      historicalBackground:
        'Located about 2–2.5 km northeast of the main Dwarkadhish Temple, Rukmini Devi Mandir is dedicated to Goddess Rukmini (incarnation of Goddess Lakshmi), the revered chief consort of Lord Krishna.',
      constructionPeriod: '12th Century CE (with periodic conservation and restoration)',
      importantEvents:
        'Rooted in the Puranic legend of Sage Durvasa’s curse explaining why Rukmini’s shrine stands separately from Dwarkadhish Temple and inspiring the centuries-old Jal Daan (water donation) ritual.',
      architecture:
        'Classic Nagara-style carved sandstone temple with a richly sculpted shikhara, domed mandapa hall, intricate naratharas (human figures), and gajatharas (elephant frieze panels) along the plinth.',
      culturalSignificance:
        'By cherished Dwarka tradition, a pilgrimage to Dwarkadhish Temple is regarded as complete only after visiting Rukmini Devi Mandir and performing Jal Daan.',
      famousFacts:
        'The four-armed marble idol of Goddess Rukmini holds a conch, chakra, mace, and lotus. Visitors often offer drinking water in honor of the legend.',
      touristTips:
        'Easily combined with Dwarkadhish Temple and Nageshwar Mahadev by auto-rickshaw or car; note midday break 12:30 PM – 5:00 PM.',
    },
    specialInfo: {
      en: {
        aboutPlace:
          'Rukmini Mandir (Rukmini Devi Temple) is a revered 12th-century Hindu shrine situated roughly 2–2.5 km northeast of Dwarkadhish Temple in Dwarka, Gujarat, dedicated to Goddess Rukmini, chief queen of Lord Krishna.',
        whySpecial:
          'Renowned both for its intricate medieval stone carvings and its deeply moving Jal Daan (water offering) custom stemming from the legend of Sage Durvasa.',
        historyBackground:
          'While devotional traditions link the site to the era of Lord Krishna, the surviving carved stone temple architecture dates primarily to the 12th century. According to legend, when Sage Durvasa visited Krishna and Rukmini, Rukmini drank water first before serving the sage—prompting Durvasa to curse her to dwell separately from Krishna and render the surrounding land arid.',
        historicalImportance:
          'A treasured architectural specimen of medieval Saurashtra stone masonry demonstrating refined Nagara-style relief sculpture.',
        culturalReligiousImportance:
          'Pilgrims traditionally visit Rukmini Mandir to complete their Dwarka darshan and perform Jal Daan (donating drinking water), which is shared with devotees as sacred prasad.',
        famousAttractions:
          'Main carved Nagara-style temple spire, plinth friezes of naratharas (human figures) and gajatharas (elephants), domed Sabhamandapa hall, four-armed marble idol of Goddess Rukmini, and Jal Daan pavilion.',
        interestingFacts:
          '• Stands ~2 km apart from Dwarkadhish Temple, mirroring the Sage Durvasa legend.\n• Features fine sandstone reliefs depicting deities, celestial figures, and elephant processions.\n• Water donated by devotees supports local water distribution traditions.',
        architectureUniqueFeatures:
          'Hybrid medieval design uniting a soaring Nagara-style sculpted shikhara with a smooth domed mandapa roof and square latticed windows, resting over carved elephant and human frieze tiers.',
        bestTimeToVisit:
          'October to March for comfortable sightseeing and clear daylight photography of the carvings; early morning (6:30–9:30 AM) or sunset Aarti (~6:30 PM) are serene.',
        travelTips:
          'How to reach: ~2–2.5 km northeast of Dwarkadhish Temple (5–10 min auto/taxi). Nearest railway station: Dwarka (~3.5 km). Nearest airport: Jamnagar (~130 km). Nearby attractions: Dwarkadhish Temple, Gomti Ghat, Nageshwar Mahadev, Shivrajpur Beach, Bet Dwarka. Guidelines: Free entry; dress modestly; temple closes 12:30 PM – 5:00 PM; avoid touching ancient sandstone carvings. Sources: Gujarat Tourism (gujarattourism.com), Incredible India (incredibleindia.gov.in). Last verified: 2026-12-23.',
      },
      gu: {
        aboutPlace:
          'રુક્મિણી મંદિર (રુક્મિણી દેવી મંદિર) દ્વારકાના મુખ્ય દ્વારકાધીશ મંદિરથી અંદાજે ૨–૨.૫ કિમી ઉત્તર-પૂર્વમાં આવેલું ભગવાન શ્રીકૃષ્ણનાં પટરાણી માતા રુક્મિણીને સમર્પિત ૧૨મી સદીનું ભવ્ય મંદિર છે.',
        whySpecial:
          'તેના અદ્ભુત પ્રાચીન શિલ્પકામ અને ઋષિ દુર્વાસાના શ્રાપની કથા સાથે જોડાયેલી અનોખી "જળદાન" પરંપરા માટે આ મંદિર વિશેષ પ્રખ્યાત છે.',
        historyBackground:
          'પૌરાણિક કથા અનુસાર દુર્વાસા ઋષિના શ્રાપને કારણે માતા રુક્મિણીને શ્રીકૃષ્ણથી અલગ રહેવું પડ્યું હતું. વર્તમાન પથ્થરનું મંદિર ૧૨મી સદીમાં નિર્મિત હોવાનું મનાય છે.',
        historicalImportance:
          'મધ્યકાલીન સૌરાષ્ટ્રની નાગર શૈલીની સ્થાપત્યકલા અને બારીક કોતરણીનો ઉત્તમ નમૂનો.',
        culturalReligiousImportance:
          'એવી માન્યતા છે કે રુક્મિણી મંદિરના દર્શન અને જળદાન વિના દ્વારકાની યાત્રા પૂર્ણ થતી નથી.',
        famousAttractions:
          'કોતરણીયુક્ત નાગર શૈલીનું શિખર, નરથર (માનવ આકૃતિઓ) અને ગજથર (હાથીઓની હારમાળા) ના શિલ્પો, અને માતા રુક્મિણીની ચતુર્ભુજ આરસની પ્રતિમા.',
        interestingFacts:
          '• દ્વારકાધીશ મંદિરથી અંદાજે ૨ કિમી અલગ સ્થિત.\n• ભક્તો અહીં જળદાન કરીને પુણ્ય પ્રાપ્ત કરે છે.\n• સુંદર ગુંબજવાળો મંડપ અને નાગર શિખરનો અનોખો સંગમ.',
        architectureUniqueFeatures:
          'રેતાળ પથ્થર પર દેવી-દેવતાઓ, હાથીઓ અને માનવ આકૃતિઓનું બારીક શિલ્પકામ તથા જાળીદાર બારીઓ.',
        bestTimeToVisit:
          'ઓક્ટોબરથી માર્ચ શ્રેષ્ઠ સમય છે. સવારની આરતી (~૯:૦૦ વાગ્યે) અને સાંજની આરતી (~૬:૩૦ વાગ્યે) દર્શન માટે શુભ છે.',
        travelTips:
          'કેવી રીતે પહોંચવું: દ્વારકાધીશ મંદિરથી ૫–૧૦ મિનિટનું અંતર (ઓટો/ટેક્સી). પ્રવેશ નિઃશુલ્ક છે; બપોરે ૧૨:૩૦ થી ૫:૦૦ મંદિર બંધ રહે છે. પ્રાચીન કોતરણીને સ્પર્શ ન કરવા વિનંતી.',
      },
    },
    schedule: {
      weeklyClosedDay: null,
      lunchBreakInfo: '12:30 PM – 5:00 PM (Midday Closure)',
      lastEntryTime: '8:30 PM',
      entryFeeVerified: 'Free entry for all visitors. Optional Jal Daan water donation offered voluntarily.',
      requiredBookingInfo: 'No advance ticket required.',
      festivalSpecialTimings:
        'Morning Aarti ~9:00 AM; Evening Aarti ~6:30 PM. Special decorations during Janmashtami and Sharad Purnima.',
      verificationSource: 'Gujarat Tourism (gujarattourism.com) & Incredible India',
      slots: [
        { label: 'Morning Darshan', open: '06:30:00', close: '12:30:00', notes: 'Morning Aarti ~9:00 AM' },
        { label: 'Evening Darshan', open: '17:00:00', close: '21:00:00', notes: 'Evening Aarti ~6:30 PM' },
      ],
    },
    images: [
      // Exact Image Group 4: Images 9, 10, 11 (Cover = Image 9 carved temple exterior)
      {
        filename: 'rukmini_1_exterior.jpg',
        caption: 'Rukmini Devi Mandir — Carved 12th-Century Sandstone Exterior & Shikhar',
        attribution: 'User Upload — Rukmini Mandir (Image 9)',
        source: 'user_upload',
        isPrimary: true,
        sortOrder: 1,
      },
      {
        filename: 'rukmini_2_view.jpg',
        caption: 'Rukmini Devi Mandir — Coastal Approach & Scenic Temple Profile',
        attribution: 'User Upload — Rukmini Mandir (Image 10)',
        source: 'user_upload',
        isPrimary: false,
        sortOrder: 2,
      },
      {
        filename: 'rukmini_3_deity.jpg',
        caption: 'Rukmini Devi Mandir — Sanctum Darshan of Goddess Rukmini',
        attribution: 'User Upload — Rukmini Mandir (Image 11)',
        source: 'user_upload',
        isPrimary: false,
        sortOrder: 3,
      },
    ],
  },
];

async function run() {
  await withTransaction(async (conn) => {
    for (const d of DESTINATIONS) {
      // 1. Upsert main destination record
      await conn.query(
        `INSERT INTO destinations
          (id, state_id, city_id, category_id, name, slug, district, address, summary,
           latitude, longitude, opening_hours, ticket_price_adult, ticket_price_child,
           visit_minutes, rating, is_indoor, is_featured, is_popular, is_active, deleted_at)
         VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 1, NULL)
         ON DUPLICATE KEY UPDATE
           state_id = VALUES(state_id),
           city_id = VALUES(city_id),
           category_id = VALUES(category_id),
           name = VALUES(name),
           slug = VALUES(slug),
           district = VALUES(district),
           address = VALUES(address),
           summary = VALUES(summary),
           latitude = VALUES(latitude),
           longitude = VALUES(longitude),
           opening_hours = VALUES(opening_hours),
           ticket_price_adult = VALUES(ticket_price_adult),
           ticket_price_child = VALUES(ticket_price_child),
           visit_minutes = VALUES(visit_minutes),
           rating = VALUES(rating),
           is_indoor = VALUES(is_indoor),
           is_featured = VALUES(is_featured),
           is_popular = VALUES(is_popular),
           is_active = 1,
           deleted_at = NULL`,
        [
          d.id,
          d.stateId,
          d.cityId,
          d.categoryId,
          d.name,
          d.slug,
          d.district,
          d.address,
          d.summary,
          d.latitude,
          d.longitude,
          d.openingHours,
          d.ticketPriceAdult,
          d.ticketPriceChild,
          d.visitMinutes,
          d.rating,
          d.isIndoor ? 1 : 0,
          d.isFeatured ? 1 : 0,
          d.isPopular ? 1 : 0,
        ],
      );

      // 2. Upsert destination_history
      const [histExisting] = await conn.query(
        'SELECT id FROM destination_history WHERE destination_id = ? LIMIT 1',
        [d.id],
      );
      if (histExisting.length > 0) {
        await conn.query(
          `UPDATE destination_history
           SET historical_background = ?, construction_period = ?, important_events = ?,
               architecture = ?, cultural_significance = ?, famous_facts = ?, tourist_tips = ?
           WHERE destination_id = ?`,
          [
            d.history.historicalBackground,
            d.history.constructionPeriod,
            d.history.importantEvents,
            d.history.architecture,
            d.history.culturalSignificance,
            d.history.famousFacts,
            d.history.touristTips,
            d.id,
          ],
        );
      } else {
        await conn.query(
          `INSERT INTO destination_history
            (destination_id, historical_background, construction_period, important_events,
             architecture, cultural_significance, famous_facts, tourist_tips)
           VALUES (?, ?, ?, ?, ?, ?, ?, ?)`,
          [
            d.id,
            d.history.historicalBackground,
            d.history.constructionPeriod,
            d.history.importantEvents,
            d.history.architecture,
            d.history.culturalSignificance,
            d.history.famousFacts,
            d.history.touristTips,
          ],
        );
      }

      // 3. Upsert destination_special_info (both 'en' and 'gu')
      for (const lang of ['en', 'gu']) {
        const info = d.specialInfo[lang];
        await conn.query(
          `INSERT INTO destination_special_info
            (destination_id, language_code, about_place, why_special, history_background,
             historical_importance, cultural_religious_importance, famous_attractions,
             interesting_facts, architecture_unique_features, best_time_to_visit, travel_tips,
             fact_source, is_published, last_verified_at)
           VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 'verified_curated', 1, ?)
           ON DUPLICATE KEY UPDATE
             about_place = VALUES(about_place),
             why_special = VALUES(why_special),
             history_background = VALUES(history_background),
             historical_importance = VALUES(historical_importance),
             cultural_religious_importance = VALUES(cultural_religious_importance),
             famous_attractions = VALUES(famous_attractions),
             interesting_facts = VALUES(interesting_facts),
             architecture_unique_features = VALUES(architecture_unique_features),
             best_time_to_visit = VALUES(best_time_to_visit),
             travel_tips = VALUES(travel_tips),
             fact_source = 'verified_curated',
             is_published = 1,
             last_verified_at = VALUES(last_verified_at)`,
          [
            d.id,
            lang,
            info.aboutPlace,
            info.whySpecial,
            info.historyBackground,
            info.historicalImportance,
            info.culturalReligiousImportance,
            info.famousAttractions,
            info.interestingFacts,
            info.architectureUniqueFeatures,
            info.bestTimeToVisit,
            info.travelTips,
            `${VERIFIED_DATE} 00:00:00`,
          ],
        );
      }

      // 4. Upsert destination_schedules + 7-day slots
      const s = d.schedule;
      await conn.query(
        `INSERT INTO destination_schedules
          (destination_id, timezone, weekly_closed_day, lunch_break_info, last_entry_time,
           entry_fee_verified, required_booking_info, festival_special_timings,
           is_temporarily_closed, temporary_closure_reason, verification_source, is_verified, last_verified_at)
         VALUES (?, 'Asia/Kolkata', ?, ?, ?, ?, ?, ?, 0, NULL, ?, 1, ?)
         ON DUPLICATE KEY UPDATE
           weekly_closed_day = VALUES(weekly_closed_day),
           lunch_break_info = VALUES(lunch_break_info),
           last_entry_time = VALUES(last_entry_time),
           entry_fee_verified = VALUES(entry_fee_verified),
           required_booking_info = VALUES(required_booking_info),
           festival_special_timings = VALUES(festival_special_timings),
           is_temporarily_closed = 0,
           temporary_closure_reason = NULL,
           verification_source = VALUES(verification_source),
           is_verified = 1,
           last_verified_at = VALUES(last_verified_at)`,
        [
          d.id,
          s.weeklyClosedDay,
          s.lunchBreakInfo,
          s.lastEntryTime,
          s.entryFeeVerified,
          s.requiredBookingInfo,
          s.festivalSpecialTimings,
          s.verificationSource,
          VERIFIED_DATE,
        ],
      );

      await conn.query('DELETE FROM destination_schedule_slots WHERE destination_id = ?', [d.id]);
      for (let day = 0; day < 7; day += 1) {
        for (const slot of s.slots) {
          await conn.query(
            `INSERT INTO destination_schedule_slots
              (destination_id, day_of_week, special_date, slot_label, open_time, close_time, is_closed, notes)
             VALUES (?, ?, NULL, ?, ?, ?, 0, ?)`,
            [d.id, day, slot.label, slot.open, slot.close, slot.notes],
          );
        }
      }

      // 5. Replace only this destination's image records with exact mapped uploads
      await conn.query('DELETE FROM destination_images WHERE destination_id = ?', [d.id]);
      await conn.query('DELETE FROM destination_photos WHERE destination_id = ?', [d.id]);

      for (const img of d.images) {
        const url = `/uploads/destinations/${img.filename}`;
        const hash = sha256Of(img.filename);
        await conn.query(
          `INSERT INTO destination_images
            (destination_id, image_url, thumbnail_url, caption, file_hash, image_source, image_attribution, is_primary, sort_order)
           VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)`,
          [d.id, url, url, img.caption, hash, img.source, img.attribution, img.isPrimary ? 1 : 0, img.sortOrder],
        );
        await conn.query(
          `INSERT INTO destination_photos
            (destination_id, photo_url, caption, attribution, source, is_primary, sort_order)
           VALUES (?, ?, ?, ?, ?, ?, ?)`,
          [d.id, url, img.caption.slice(0, 200), img.attribution, img.source, img.isPrimary ? 1 : 0, img.sortOrder],
        );
      }

      console.log(`SEEDED destination ${d.id}: ${d.name} (${d.images.length} images)`);
    }
  });

  await pool.end();
  console.log('SEED_DWARKA_FOUR_COMPLETE');
}

run().catch(async (err) => {
  console.error(err);
  try {
    await pool.end();
  } catch (_) {}
  process.exit(1);
});
