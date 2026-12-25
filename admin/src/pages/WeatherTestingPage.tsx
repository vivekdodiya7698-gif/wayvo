import React, { useEffect, useState } from 'react';
import { apiFetch } from '../services/api';
import { SectionHeader, StatusPill } from '../components/AdminUI';

interface PresetScenario {
  key: string;
  label: string;
  summary: string;
  temperatureC: number;
  condition: string;
  rainProbability: number;
  humidity: number;
  windSpeedKmh: number;
  visibilityKm: number;
  alertSeverity: string;
  alertType: string;
}

interface AlertTypeOption {
  key: string;
  label: string;
}

interface TestLogItem {
  id: string;
  timestamp: string;
  action: string;
  actorName: string;
  summary: string;
}

function tempColorBadge(tempC: number) {
  if (tempC < 20) {
    return { label: 'Cold (< 20°C)', bg: 'bg-blue-100 text-blue-800 border-blue-300' };
  }
  if (tempC < 40) {
    return { label: 'Normal (20–40°C)', bg: 'bg-emerald-100 text-emerald-800 border-emerald-300' };
  }
  if (tempC < 50) {
    return { label: 'Hot (40–50°C)', bg: 'bg-yellow-100 text-yellow-900 border-yellow-300' };
  }
  return { label: 'Extreme (≥ 50°C)', bg: 'bg-orange-100 text-orange-900 border-orange-300' };
}

export default function WeatherTestingPage({
  onToast,
}: {
  onToast: (type: 'success' | 'error' | 'info', msg: string) => void;
}) {
  const [active, setActive] = useState(false);
  const [session, setSession] = useState<any>(null);
  const [preview, setPreview] = useState<any>(null);
  const [conditions, setConditions] = useState<string[]>([
    'Sunny',
    'Partly Cloudy',
    'Cloudy',
    'Rain',
    'Heavy Rain',
    'Thunderstorm',
    'Storm',
    'Fog',
    'Snow',
  ]);
  const [alertTypes, setAlertTypes] = useState<AlertTypeOption[]>([]);
  const [presets, setPresets] = useState<PresetScenario[]>([]);
  const [logs, setLogs] = useState<TestLogItem[]>([]);
  const [sampleAlertBanner, setSampleAlertBanner] = useState<any>(null);
  const [loading, setLoading] = useState(false);

  // Manual simulation controls
  const [temperatureC, setTemperatureC] = useState(28);
  const [condition, setCondition] = useState('Sunny');
  const [rainProbability, setRainProbability] = useState(5);
  const [humidity, setHumidity] = useState(42);
  const [windSpeedKmh, setWindSpeedKmh] = useState(12);
  const [visibilityKm, setVisibilityKm] = useState(10);
  const [alertSeverity, setAlertSeverity] = useState('auto');
  const [alertType, setAlertType] = useState('auto');
  const [expiryMinutes, setExpiryMinutes] = useState(30);
  const [targetUserId, setTargetUserId] = useState('');

  // Sample test alert trigger fields
  const [testAlertType, setTestAlertType] = useState('heavy_rain');
  const [testAlertSeverity, setTestAlertSeverity] = useState('warning');
  const [testAlertMessage, setTestAlertMessage] = useState('');

  async function loadStatus() {
    try {
      const data = await apiFetch<any>('/admin/weather/testing');
      setActive(Boolean(data.active));
      setSession(data.session || null);
      setPreview(data.preview || null);
      if (Array.isArray(data.conditions)) setConditions(data.conditions);
      if (Array.isArray(data.alertTypes)) setAlertTypes(data.alertTypes);
      if (Array.isArray(data.presets)) setPresets(data.presets);
      if (Array.isArray(data.logs)) setLogs(data.logs);
      if (data.session?.config) {
        const c = data.session.config;
        setTemperatureC(Number(c.temperatureC ?? 28));
        setCondition(String(c.condition || 'Sunny'));
        setRainProbability(Number(c.rainProbability ?? 0));
        setHumidity(Number(c.humidity ?? 50));
        setWindSpeedKmh(Number(c.windSpeedKmh ?? 12));
        setVisibilityKm(Number(c.visibilityKm ?? 10));
        setAlertSeverity(String(c.alertSeverity || 'auto'));
        setAlertType(String(c.alertType || 'auto'));
        setExpiryMinutes(Number(c.expiryMinutes ?? 30));
        setTargetUserId(c.targetUserId != null ? String(c.targetUserId) : '');
      }
    } catch (err: any) {
      onToast('error', err.message || 'Could not load Weather Testing status');
    }
  }

  useEffect(() => {
    loadStatus();
  }, []);

  function applyPresetToForm(preset: PresetScenario) {
    setTemperatureC(preset.temperatureC);
    setCondition(preset.condition);
    setRainProbability(preset.rainProbability);
    setHumidity(preset.humidity);
    setWindSpeedKmh(preset.windSpeedKmh);
    setVisibilityKm(preset.visibilityKm);
    setAlertSeverity(preset.alertSeverity);
    setAlertType(preset.alertType);
    onToast('info', `Loaded preset: ${preset.label} (${preset.summary})`);
  }

  async function handleApply(e: React.FormEvent) {
    e.preventDefault();
    setLoading(true);
    try {
      await apiFetch('/admin/weather/testing/apply', {
        method: 'POST',
        body: {
          temperatureC: Number(temperatureC),
          condition,
          rainProbability: Number(rainProbability),
          humidity: Number(humidity),
          windSpeedKmh: Number(windSpeedKmh),
          visibilityKm: Number(visibilityKm),
          alertSeverity,
          alertType,
          expiryMinutes: Number(expiryMinutes),
          targetUserId: targetUserId.trim() ? Number(targetUserId) : null,
        },
      });
      await loadStatus();
      onToast('success', 'TEST WEATHER MODE activated (isolated from live API cache & history)');
    } catch (err: any) {
      onToast('error', err.message || 'Failed to apply test weather');
    } finally {
      setLoading(false);
    }
  }

  async function handleReset() {
    setLoading(true);
    try {
      await apiFetch('/admin/weather/testing/reset', { method: 'POST' });
      setSampleAlertBanner(null);
      await loadStatus();
      onToast('info', 'Reset to Live Weather complete');
    } catch (err: any) {
      onToast('error', err.message || 'Failed to reset to live weather');
    } finally {
      setLoading(false);
    }
  }

  async function handleTriggerTestAlert() {
    setLoading(true);
    try {
      const alert = await apiFetch<any>('/admin/weather/testing/test-alert', {
        method: 'POST',
        body: {
          alertType: testAlertType,
          severity: testAlertSeverity,
          message: testAlertMessage.trim() || undefined,
        },
      });
      setSampleAlertBanner(alert);
      await loadStatus();
      onToast('info', `${alert.title} triggered (TEST ONLY)`);
    } catch (err: any) {
      onToast('error', err.message || 'Failed to trigger test alert');
    } finally {
      setLoading(false);
    }
  }

  const badge = tempColorBadge(Number(temperatureC));

  return (
    <div className="space-y-4">
      <SectionHeader
        title="Weather Testing"
        subtitle="Developer & authorized admin simulation console — isolated from live weather API responses and history"
        action={
          <StatusPill
            ok={!active}
            label={active ? 'TEST WEATHER MODE' : 'Live Weather Active'}
          />
        }
      />

      {active && session && (
        <div className="card border-l-4 border-l-blue-600 bg-blue-50 dark:bg-blue-950/40">
          <div className="flex flex-wrap items-center justify-between gap-3">
            <div>
              <div className="text-xs font-extrabold tracking-wide text-blue-700 dark:text-blue-300 uppercase">
                TEST WEATHER MODE ACTIVE
              </div>
              <div className="text-sm font-semibold mt-0.5">
                {session.config.condition} · {session.config.temperatureC}°C ·{' '}
                {session.config.rainProbability}% rain · Visibility{' '}
                {session.config.visibilityKm} km
              </div>
              <div className="text-xs text-slate-600 dark:text-slate-300 mt-1">
                Activated by <strong>{session.activatedByName}</strong> at{' '}
                {new Date(session.activatedAt).toLocaleString()} · Auto-expires{' '}
                {new Date(session.expiresAt).toLocaleString()}
              </div>
              <div className="text-xs font-mono mt-1 text-slate-600 dark:text-slate-300">
                Test Token (for Flutter X-Weather-Test-Token header):{' '}
                <strong>{session.testToken}</strong>
              </div>
            </div>
            <button
              type="button"
              className="btn btn-danger"
              disabled={loading}
              onClick={handleReset}
            >
              Reset to Live Weather
            </button>
          </div>
        </div>
      )}

      {sampleAlertBanner && (
        <div
          className={`card border-l-4 ${
            sampleAlertBanner.severity === 'severe'
              ? 'border-l-red-600 bg-red-50 dark:bg-red-950/40'
              : sampleAlertBanner.severity === 'warning'
                ? 'border-l-amber-500 bg-amber-50 dark:bg-amber-950/40'
                : 'border-l-blue-500 bg-blue-50 dark:bg-blue-950/40'
          }`}
        >
          <div className="flex items-start justify-between gap-3">
            <div>
              <div className="text-xs font-extrabold uppercase tracking-wide">
                {sampleAlertBanner.title} · {sampleAlertBanner.severity.toUpperCase()}
              </div>
              <p className="text-sm mt-1">{sampleAlertBanner.message}</p>
              <p className="text-xs text-slate-500 mt-1">
                {sampleAlertBanner.recommendation}
              </p>
            </div>
            <button
              type="button"
              className="btn btn-outline !py-1 !px-2 text-xs"
              onClick={() => setSampleAlertBanner(null)}
            >
              Dismiss
            </button>
          </div>
        </div>
      )}

      {/* Preset Test Scenarios */}
      <div className="card">
        <h3 className="text-sm font-extrabold mb-2">Preset Test Scenarios</h3>
        <div className="flex flex-wrap gap-2">
          {presets.map((p) => (
            <button
              key={p.key}
              type="button"
              className="btn btn-outline !py-1.5 !px-3 text-xs"
              onClick={() => applyPresetToForm(p)}
            >
              <span className="font-bold">{p.label}</span>
              <span className="ml-1.5 opacity-70">{p.summary}</span>
            </button>
          ))}
        </div>
      </div>

      {/* Manual Weather Control Form */}
      <form className="card space-y-4" onSubmit={handleApply}>
        <div className="flex items-center justify-between flex-wrap gap-2">
          <h3 className="text-sm font-extrabold">Manual Weather Controls</h3>
          <span className={`px-2.5 py-1 rounded-full text-xs font-bold border ${badge.bg}`}>
            {temperatureC}°C · {badge.label}
          </span>
        </div>

        <div className="grid">
          <div>
            <label>Temperature (°C)</label>
            <input
              type="number"
              step="0.5"
              min={-30}
              max={65}
              value={temperatureC}
              onChange={(e) => setTemperatureC(Number(e.target.value))}
            />
          </div>

          <div>
            <label>Weather Condition</label>
            <select value={condition} onChange={(e) => setCondition(e.target.value)}>
              {conditions.map((c) => (
                <option key={c} value={c}>
                  {c}
                </option>
              ))}
            </select>
          </div>

          <div>
            <label>Wind Speed (km/h)</label>
            <input
              type="number"
              step="1"
              min={0}
              max={250}
              value={windSpeedKmh}
              onChange={(e) => setWindSpeedKmh(Number(e.target.value))}
            />
          </div>

          <div>
            <label>Visibility (km)</label>
            <input
              type="number"
              step="0.1"
              min={0.1}
              max={30}
              value={visibilityKm}
              onChange={(e) => setVisibilityKm(Number(e.target.value))}
            />
          </div>

          <div>
            <label>Rain Probability: {rainProbability}%</label>
            <input
              type="range"
              min={0}
              max={100}
              value={rainProbability}
              onChange={(e) => setRainProbability(Number(e.target.value))}
              className="w-full"
            />
          </div>

          <div>
            <label>Humidity: {humidity}%</label>
            <input
              type="range"
              min={0}
              max={100}
              value={humidity}
              onChange={(e) => setHumidity(Number(e.target.value))}
              className="w-full"
            />
          </div>

          <div>
            <label>Alert Severity</label>
            <select
              value={alertSeverity}
              onChange={(e) => setAlertSeverity(e.target.value)}
            >
              <option value="auto">Auto (from configured thresholds)</option>
              <option value="info">Info</option>
              <option value="warning">Warning</option>
              <option value="severe">Severe</option>
            </select>
          </div>

          <div>
            <label>Simulated Alert Type</label>
            <select value={alertType} onChange={(e) => setAlertType(e.target.value)}>
              {alertTypes.map((a) => (
                <option key={a.key} value={a.key}>
                  {a.label}
                </option>
              ))}
            </select>
          </div>

          <div>
            <label>Session Expiry (minutes, 5–240)</label>
            <input
              type="number"
              min={5}
              max={240}
              value={expiryMinutes}
              onChange={(e) => setExpiryMinutes(Number(e.target.value))}
            />
          </div>

          <div>
            <label>Target User ID (Optional — leave blank for Admin/Token only)</label>
            <input
              type="number"
              min={1}
              placeholder="e.g. 12 (never affects other users)"
              value={targetUserId}
              onChange={(e) => setTargetUserId(e.target.value)}
            />
          </div>
        </div>

        <p className="text-xs text-slate-500">
          Configured thresholds are advisory testing values only and are not official safety thresholds. Test weather is never stored as actual weather history and never overwrites live API responses.
        </p>

        <div className="flex flex-wrap gap-2">
          <button type="submit" className="btn btn-primary" disabled={loading}>
            Apply Test Weather
          </button>
          <button
            type="button"
            className="btn btn-danger"
            disabled={loading}
            onClick={handleReset}
          >
            Reset to Live Weather
          </button>
        </div>
      </form>

      {/* Notification / Sample Test Alert Trigger */}
      <div className="card space-y-3">
        <h3 className="text-sm font-extrabold">Notification & Alert Testing</h3>
        <div className="grid">
          <div>
            <label>Test Alert Type</label>
            <select
              value={testAlertType}
              onChange={(e) => setTestAlertType(e.target.value)}
            >
              {alertTypes
                .filter((t) => t.key !== 'auto')
                .map((t) => (
                  <option key={t.key} value={t.key}>
                    {t.label}
                  </option>
                ))}
            </select>
          </div>
          <div>
            <label>Severity Level</label>
            <select
              value={testAlertSeverity}
              onChange={(e) => setTestAlertSeverity(e.target.value)}
            >
              <option value="info">Info</option>
              <option value="warning">Warning</option>
              <option value="severe">Severe</option>
            </select>
          </div>
          <div>
            <label>Custom Message (Optional)</label>
            <input
              placeholder="Sample alert text..."
              value={testAlertMessage}
              onChange={(e) => setTestAlertMessage(e.target.value)}
            />
          </div>
        </div>
        <button
          type="button"
          className="btn btn-outline"
          disabled={loading}
          onClick={handleTriggerTestAlert}
        >
          Send Test Alert
        </button>
      </div>

      {/* Preview of Active Alerts */}
      {preview?.alerts?.length > 0 && (
        <div className="card">
          <h3 className="text-sm font-extrabold mb-2">
            Active Simulated Alerts ({preview.alerts.length})
          </h3>
          <div className="space-y-2">
            {preview.alerts.map((a: any) => (
              <div
                key={a.id}
                className="p-3 rounded-lg border border-slate-200 dark:border-slate-700"
              >
                <div className="text-xs font-bold">
                  {a.title} ({String(a.severity).toUpperCase()})
                </div>
                <div className="text-xs text-slate-600 dark:text-slate-300 mt-0.5">
                  {a.message}
                </div>
              </div>
            ))}
          </div>
        </div>
      )}

      {/* Audit Log */}
      <div className="card">
        <h3 className="text-sm font-extrabold mb-2">Recent Weather Testing Activity</h3>
        {logs.length === 0 ? (
          <p className="text-xs text-slate-500">No testing sessions recorded yet.</p>
        ) : (
          <table>
            <thead>
              <tr>
                <th>Time</th>
                <th>Action</th>
                <th>Admin</th>
                <th>Details</th>
              </tr>
            </thead>
            <tbody>
              {logs.map((l) => (
                <tr key={l.id}>
                  <td className="text-xs font-mono whitespace-nowrap">
                    {new Date(l.timestamp).toLocaleString()}
                  </td>
                  <td className="text-xs font-bold uppercase">{l.action}</td>
                  <td className="text-xs">{l.actorName}</td>
                  <td className="text-xs">{l.summary}</td>
                </tr>
              ))}
            </tbody>
          </table>
        )}
      </div>
    </div>
  );
}
