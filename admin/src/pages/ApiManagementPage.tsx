import React, { useEffect, useState } from 'react';
import { apiFetch, downloadCsv } from '../services/api';
import { MiniBarChart, SectionHeader, StatusPill } from '../components/AdminUI';

export default function ApiManagementPage({
  mode,
  onToast,
}: {
  mode: 'providers' | 'usage' | 'logs' | 'costs';
  onToast: (type: 'success' | 'error' | 'info', msg: string) => void;
}) {
  const [providers, setProviders] = useState<any[]>([]);
  const [usage, setUsage] = useState<any>({
    providerTable: [],
    dailySeries: [],
    moduleSeries: [],
  });
  const [logs, setLogs] = useState<any[]>([]);
  const [alerts, setAlerts] = useState<any[]>([]);
  const [range, setRange] = useState('30d');
  const [logProvider, setLogProvider] = useState('');
  const [selectedCredProvider, setSelectedCredProvider] = useState('');
  const [newApiKey, setNewApiKey] = useState('');
  const [editingProvider, setEditingProvider] = useState<any | null>(null);
  const [editForm, setEditForm] = useState({
    endpointUrl: '',
    dailyLimit: '',
    monthlyLimit: '',
    cacheTtlSeconds: '900',
  });
  const [newProvider, setNewProvider] = useState({
    providerName: '',
    providerKey: '',
    serviceType: 'other',
    endpointUrl: '',
    dailyLimit: '',
    requiresKey: true,
  });

  async function loadAll() {
    try {
      if (mode === 'providers' || mode === 'costs') {
        const [p, a, u] = await Promise.all([
          apiFetch<any[]>('/admin/api-providers'),
          apiFetch<any[]>('/admin/api-alerts'),
          apiFetch<any>(`/admin/api-usage?range=${range}`),
        ]);
        setProviders(p);
        setAlerts(a);
        setUsage(u);
      } else if (mode === 'usage') {
        const u = await apiFetch<any>(`/admin/api-usage?range=${range}`);
        setUsage(u);
      } else if (mode === 'logs') {
        const l = await apiFetch<any[]>(
          `/admin/api-logs?providerKey=${encodeURIComponent(logProvider)}`,
        );
        setLogs(l);
      }
    } catch (err: any) {
      onToast('error', err.message);
    }
  }

  useEffect(() => {
    loadAll();
  }, [mode, range, logProvider]);

  async function handleSaveCredential(e: React.FormEvent) {
    e.preventDefault();
    if (!selectedCredProvider || !newApiKey.trim()) return;
    try {
      const res = await apiFetch<{ maskedKey: string }>('/admin/api-credentials', {
        method: 'POST',
        body: { providerId: Number(selectedCredProvider), apiKey: newApiKey.trim() },
      });
      onToast('success', `Saved AES-256 encrypted credential (${res.maskedKey})`);
      setNewApiKey('');
      loadAll();
    } catch (err: any) {
      onToast('error', err.message);
    }
  }

  async function handleTestProvider(id: number) {
    try {
      const res = await apiFetch<{ status: string; message: string }>(
        `/admin/api-providers/${id}/test`,
        { method: 'POST' },
      );
      onToast(
        res.status === 'healthy' ? 'success' : 'info',
        `${res.status.toUpperCase()}: ${res.message}`,
      );
      loadAll();
    } catch (err: any) {
      onToast('error', err.message);
    }
  }

  async function handleToggleProvider(p: any) {
    try {
      await apiFetch(`/admin/api-providers/${p.id}`, {
        method: 'PUT',
        body: {
          isActive: !p.is_active,
          dailyLimit: p.daily_limit,
          monthlyLimit: p.monthly_limit,
          cacheTtlSeconds: p.cache_ttl_seconds,
          pricingUnit: p.pricing_unit,
          costPerUnitUsd: p.cost_per_unit_usd,
        },
      });
      onToast('success', `${p.provider_name} updated`);
      loadAll();
    } catch (err: any) {
      onToast('error', err.message);
    }
  }

  function startEditProvider(p: any) {
    setEditingProvider(p);
    setEditForm({
      endpointUrl: p.endpoint_url || '',
      dailyLimit: p.daily_limit != null ? String(p.daily_limit) : '',
      monthlyLimit: p.monthly_limit != null ? String(p.monthly_limit) : '',
      cacheTtlSeconds: p.cache_ttl_seconds != null ? String(p.cache_ttl_seconds) : '900',
    });
  }

  async function handleSaveProviderConfig(e: React.FormEvent) {
    e.preventDefault();
    if (!editingProvider) return;
    try {
      await apiFetch(`/admin/api-providers/${editingProvider.id}`, {
        method: 'PUT',
        body: {
          endpointUrl: editForm.endpointUrl.trim(),
          dailyLimit: editForm.dailyLimit === '' ? null : Number(editForm.dailyLimit),
          monthlyLimit: editForm.monthlyLimit === '' ? null : Number(editForm.monthlyLimit),
          cacheTtlSeconds: Number(editForm.cacheTtlSeconds || 0),
          pricingUnit: editingProvider.pricing_unit,
          costPerUnitUsd: editingProvider.cost_per_unit_usd,
        },
      });
      onToast('success', `Saved configuration for ${editingProvider.provider_name}`);
      setEditingProvider(null);
      loadAll();
    } catch (err: any) {
      onToast('error', err.message);
    }
  }

  async function handleAddProvider(e: React.FormEvent) {
    e.preventDefault();
    try {
      await apiFetch('/admin/api-providers', { method: 'POST', body: newProvider });
      onToast('success', 'Integration provider registered');
      setNewProvider({
        providerName: '',
        providerKey: '',
        serviceType: 'other',
        endpointUrl: '',
        dailyLimit: '',
        requiresKey: true,
      });
      loadAll();
    } catch (err: any) {
      onToast('error', err.message);
    }
  }

  async function updatePricing(p: any, pricingUnit: string, costPerUnitUsd: string) {
    try {
      await apiFetch(`/admin/api-providers/${p.id}`, {
        method: 'PUT',
        body: {
          pricingUnit,
          costPerUnitUsd: costPerUnitUsd === '' ? null : Number(costPerUnitUsd),
          dailyLimit: p.daily_limit,
          monthlyLimit: p.monthly_limit,
        },
      });
      onToast('success', `Updated pricing for ${p.provider_name}`);
      loadAll();
    } catch (err: any) {
      onToast('error', err.message);
    }
  }

  if (mode === 'providers') {
    return (
      <div>
        <SectionHeader
          title="API Management & Credential Vault"
          subtitle="Configure external integrations, encrypt API keys with AES-256-GCM at rest, and test live connectivity"
        />

        <div className="grid grid-cols-2 lg:grid-cols-5 gap-3 mb-5">
          <div className="card !mb-0">
            <div className="text-xs text-slate-500">Total Requests</div>
            <div className="text-xl font-extrabold">{usage.summary?.totalCalls ?? 0}</div>
          </div>
          <div className="card !mb-0">
            <div className="text-xs text-slate-500">Successful</div>
            <div className="text-xl font-extrabold text-emerald-600">{usage.summary?.successCalls ?? 0}</div>
          </div>
          <div className="card !mb-0">
            <div className="text-xs text-slate-500">Failed Requests</div>
            <div className="text-xl font-extrabold text-red-500">{usage.summary?.failedCalls ?? 0}</div>
          </div>
          <div className="card !mb-0">
            <div className="text-xs text-slate-500">Cache Hits</div>
            <div className="text-xl font-extrabold text-blue-600">{usage.summary?.cacheHits ?? 0}</div>
          </div>
          <div className="card !mb-0">
            <div className="text-xs text-slate-500">Est. Total Cost</div>
            <div className="text-xl font-extrabold">${Number(usage.summary?.estimatedCostUsd || 0).toFixed(4)}</div>
          </div>
        </div>

        <div className="grid grid-cols-1 lg:grid-cols-2 gap-4 mb-5">
          <form className="card !mb-0" onSubmit={handleSaveCredential}>
            <h3 className="text-sm font-bold mb-3">Add or Rotate API Key (Encrypted Vault)</h3>
            <div className="space-y-3">
              <div>
                <label>Provider</label>
                <select
                  required
                  value={selectedCredProvider}
                  onChange={(e) => setSelectedCredProvider(e.target.value)}
                >
                  <option value="">Choose provider...</option>
                  {providers.map((p) => (
                    <option key={p.id} value={p.id}>
                      {p.provider_name} ({p.service_type})
                    </option>
                  ))}
                </select>
              </div>
              <div>
                <label>Secret API Key (never returned raw to browser)</label>
                <input
                  required
                  type="password"
                  placeholder="Paste API key to encrypt..."
                  value={newApiKey}
                  onChange={(e) => setNewApiKey(e.target.value)}
                />
              </div>
              <button type="submit" className="btn btn-primary">
                Encrypt & Save Credential
              </button>
            </div>
          </form>

          <form className="card !mb-0" onSubmit={handleAddProvider}>
            <h3 className="text-sm font-bold mb-3">Register Custom Integration</h3>
            <div className="grid">
              <div>
                <label>Provider Name</label>
                <input
                  required
                  value={newProvider.providerName}
                  onChange={(e) =>
                    setNewProvider({ ...newProvider, providerName: e.target.value })
                  }
                />
              </div>
              <div>
                <label>Provider Key</label>
                <input
                  required
                  placeholder="e.g. photon_geo"
                  value={newProvider.providerKey}
                  onChange={(e) =>
                    setNewProvider({ ...newProvider, providerKey: e.target.value })
                  }
                />
              </div>
              <div>
                <label>Endpoint URL</label>
                <input
                  required
                  value={newProvider.endpointUrl}
                  onChange={(e) =>
                    setNewProvider({ ...newProvider, endpointUrl: e.target.value })
                  }
                />
              </div>
              <div>
                <label>Daily Limit (optional)</label>
                <input
                  type="number"
                  value={newProvider.dailyLimit}
                  onChange={(e) =>
                    setNewProvider({ ...newProvider, dailyLimit: e.target.value })
                  }
                />
              </div>
            </div>
            <button type="submit" className="btn btn-outline mt-3">
              Add Provider
            </button>
          </form>
        </div>

        <div className="card">
          <table>
            <thead>
              <tr>
                <th>Provider</th>
                <th>Endpoint & Credential</th>
                <th>Today / Month Calls</th>
                <th>Status</th>
                <th>Actions</th>
              </tr>
            </thead>
            <tbody>
              {providers.map((p) => (
                <tr key={p.id}>
                  <td>
                    <div className="font-bold">{p.provider_name}</div>
                    <div className="text-xs text-slate-500">
                      {p.service_type} · {p.environment}
                    </div>
                    <div className="text-xs text-slate-500 mt-0.5">
                      Cache: {Math.round((Number(p.cache_ttl_seconds ?? 900)) / 60)} min ·{' '}
                      Last sync:{' '}
                      {p.last_success_at
                        ? new Date(p.last_success_at).toLocaleString()
                        : 'Never'}
                    </div>
                  </td>
                  <td>
                    <div className="text-xs font-mono truncate max-w-xs">
                      {p.endpoint_url || '(Endpoint unconfigured)'}
                    </div>
                    <div className="text-xs text-slate-500 mt-1">
                      Key:{' '}
                      {p.requires_key
                        ? p.masked_key || (p.has_credential ? 'Configured in .env' : 'Missing — Add Key')
                        : 'Keyless / Open Endpoint'}
                    </div>
                    {p.last_error && (
                      <div className="text-xs text-red-500 mt-1">Last error: {p.last_error}</div>
                    )}
                  </td>
                  <td>
                    <div className="font-bold">
                      {p.calls_today} {p.daily_limit ? `/ ${p.daily_limit}` : ''} today
                    </div>
                    <div className="text-xs text-slate-500">
                      {p.calls_month} this month
                      {p.daily_remaining != null ? ` · ${p.daily_remaining} left today` : ''}
                    </div>
                  </td>
                  <td>
                    <StatusPill
                      ok={Boolean(p.is_active) && p.config_status !== 'unconfigured'}
                      label={
                        !p.is_active
                          ? 'Disabled'
                          : p.config_status === 'unconfigured'
                            ? 'Key Needed'
                            : p.config_status === 'degraded'
                              ? 'Degraded'
                              : 'Active'
                      }
                    />
                  </td>
                  <td>
                    <div className="flex flex-wrap gap-1.5">
                      <button
                        className="btn btn-primary"
                        onClick={() => handleTestProvider(p.id)}
                      >
                        Test
                      </button>
                      <button
                        className="btn btn-outline"
                        onClick={() => startEditProvider(p)}
                      >
                        Config
                      </button>
                      <button
                        className="btn btn-outline"
                        onClick={() => handleToggleProvider(p)}
                      >
                        {p.is_active ? 'Disable' : 'Enable'}
                      </button>
                    </div>
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>

        {editingProvider && (
          <form className="card mt-4" onSubmit={handleSaveProviderConfig}>
            <h3 className="text-sm font-bold mb-3">
              Configure {editingProvider.provider_name}
            </h3>
            <div className="grid">
              <div>
                <label>Endpoint URL</label>
                <input
                  value={editForm.endpointUrl}
                  onChange={(e) =>
                    setEditForm({ ...editForm, endpointUrl: e.target.value })
                  }
                />
              </div>
              <div>
                <label>Daily Quota Limit</label>
                <input
                  type="number"
                  value={editForm.dailyLimit}
                  onChange={(e) =>
                    setEditForm({ ...editForm, dailyLimit: e.target.value })
                  }
                />
              </div>
              <div>
                <label>Monthly Quota Limit</label>
                <input
                  type="number"
                  value={editForm.monthlyLimit}
                  onChange={(e) =>
                    setEditForm({ ...editForm, monthlyLimit: e.target.value })
                  }
                />
              </div>
              <div>
                <label>Cache Duration (seconds)</label>
                <input
                  type="number"
                  min={0}
                  value={editForm.cacheTtlSeconds}
                  onChange={(e) =>
                    setEditForm({ ...editForm, cacheTtlSeconds: e.target.value })
                  }
                />
              </div>
            </div>
            <div className="flex gap-2 mt-3">
              <button type="submit" className="btn btn-primary">
                Save Settings
              </button>
              <button
                type="button"
                className="btn btn-outline"
                onClick={() => setEditingProvider(null)}
              >
                Cancel
              </button>
            </div>
          </form>
        )}
      </div>
    );
  }

  if (mode === 'usage') {
    return (
      <div>
        <SectionHeader
          title="API Usage & Analytics"
          subtitle="Real external HTTP requests only (cached hits tracked separately without double-counting)"
          actions={
            <select
              style={{ width: 180 }}
              value={range}
              onChange={(e) => setRange(e.target.value)}
            >
              <option value="today">Today</option>
              <option value="yesterday">Yesterday</option>
              <option value="7d">Last 7 Days</option>
              <option value="30d">Last 30 Days</option>
              <option value="this_month">This Month</option>
              <option value="last_month">Last Month</option>
            </select>
          }
        />

        <div className="grid grid-cols-2 lg:grid-cols-5 gap-3 mb-5">
          <div className="card !mb-0">
            <div className="text-xs text-slate-500">Total Requests</div>
            <div className="text-xl font-extrabold">{usage.summary?.totalCalls ?? 0}</div>
          </div>
          <div className="card !mb-0">
            <div className="text-xs text-slate-500">Successful</div>
            <div className="text-xl font-extrabold text-emerald-600">{usage.summary?.successCalls ?? 0}</div>
          </div>
          <div className="card !mb-0">
            <div className="text-xs text-slate-500">Failed Requests</div>
            <div className="text-xl font-extrabold text-red-500">{usage.summary?.failedCalls ?? 0}</div>
          </div>
          <div className="card !mb-0">
            <div className="text-xs text-slate-500">Cache Hits</div>
            <div className="text-xl font-extrabold text-blue-600">{usage.summary?.cacheHits ?? 0}</div>
          </div>
          <div className="card !mb-0">
            <div className="text-xs text-slate-500">Est. Total Cost</div>
            <div className="text-xl font-extrabold">${Number(usage.summary?.estimatedCostUsd || 0).toFixed(4)}</div>
          </div>
        </div>

        <div className="grid grid-cols-1 lg:grid-cols-2 gap-4 mb-5">
          <MiniBarChart
            title="External API Calls by Day"
            data={(usage.dailySeries || []).map((d: any) => ({
              label: d.day,
              value: Number(d.external_calls || 0),
            }))}
            barColor="#1668e3"
          />
          <MiniBarChart
            title="External Calls by Module"
            data={(usage.moduleSeries || []).map((m: any) => ({
              label: m.source_module,
              value: Number(m.calls || 0),
            }))}
            barColor="#8b5cf6"
          />
        </div>

        <div className="card">
          <h3 className="text-sm font-bold mb-3">Provider Usage Table (Real Tracked Requests)</h3>
          <table>
            <thead>
              <tr>
                <th>Provider</th>
                <th>Status</th>
                <th>External Calls</th>
                <th>Success</th>
                <th>Failed</th>
                <th>Cache Hits (0 Cost)</th>
                <th>Remaining Today</th>
                <th>Avg Latency</th>
                <th>Est. Cost</th>
              </tr>
            </thead>
            <tbody>
              {(usage.providerTable || []).map((row: any) => {
                const rem =
                  row.daily_limit != null
                    ? Math.max(0, Number(row.daily_limit) - Number(row.calls_today || 0))
                    : null;
                return (
                  <tr key={row.provider_key}>
                    <td className="font-bold">{row.provider_name}</td>
                    <td>
                      <StatusPill ok={Boolean(row.is_active)} label={row.is_active ? 'Active' : 'Disabled'} />
                    </td>
                    <td>{row.total_calls}</td>
                    <td className="text-emerald-600 font-semibold">{row.success_calls}</td>
                    <td className="text-red-500 font-semibold">{row.failed_calls}</td>
                    <td>{row.cache_hits}</td>
                    <td>{rem != null ? `${rem} / ${row.daily_limit}` : 'Unlimited / N/A'}</td>
                    <td>{row.avg_latency_ms} ms</td>
                    <td>
                      {row.pricing_unit === 'free'
                        ? '$0.00 (Free)'
                        : row.cost_per_unit_usd == null
                          ? 'Not configured'
                          : `$${Number(row.estimated_cost_usd || 0).toFixed(4)}`}
                    </td>
                  </tr>
                );
              })}
            </tbody>
          </table>
        </div>
      </div>
    );
  }

  if (mode === 'logs') {
    return (
      <div>
        <SectionHeader
          title="API Request Logs"
          subtitle="Audited external API calls and cache hits with credentials stripped"
          actions={
            <div className="flex gap-2">
              <input
                style={{ width: 200 }}
                placeholder="Filter provider key..."
                value={logProvider}
                onChange={(e) => setLogProvider(e.target.value)}
              />
              <button
                className="btn btn-outline"
                onClick={() => downloadCsv('/admin/api-logs/export-csv', 'api_usage_logs.csv')}
              >
                Export CSV
              </button>
            </div>
          }
        />

        <div className="card">
          <table>
            <thead>
              <tr>
                <th>Request ID / Time</th>
                <th>Provider & Module</th>
                <th>Endpoint</th>
                <th>Status</th>
                <th>Latency</th>
              </tr>
            </thead>
            <tbody>
              {logs.map((l) => (
                <tr key={l.id}>
                  <td>
                    <div className="font-mono text-xs">{String(l.request_id).slice(0, 12)}...</div>
                    <div className="text-xs text-slate-500">
                      {new Date(l.created_at).toLocaleString()}
                    </div>
                  </td>
                  <td>
                    <div className="font-bold">{l.provider_key}</div>
                    <div className="text-xs text-slate-500">{l.source_module}</div>
                  </td>
                  <td>
                    <span className="pill">{l.http_method}</span> {l.endpoint_category}
                    {l.is_cache_hit ? <span className="pill">CACHE HIT</span> : null}
                  </td>
                  <td>
                    <StatusPill
                      ok={Boolean(l.success)}
                      label={`${l.http_status || (l.success ? 'OK' : 'ERR')}${l.error_category ? ` · ${l.error_category}` : ''}`}
                    />
                  </td>
                  <td>{l.response_time_ms} ms</td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      </div>
    );
  }

  return (
    <div>
      <SectionHeader
        title="API Cost Management & Usage Alerts"
        subtitle="Estimated external provider expenditure (distinct from provider invoices) and usage threshold alerts"
      />

      <div className="card">
        <h3 className="text-sm font-bold mb-3">Provider Pricing & Daily Quota Limits</h3>
        <table>
          <thead>
            <tr>
              <th>Provider</th>
              <th>Pricing Model</th>
              <th>Est. Usage Cost</th>
              <th>Quick Configure</th>
            </tr>
          </thead>
          <tbody>
            {(usage.providerTable || []).map((row: any) => {
              const p = providers.find((x) => x.provider_key === row.provider_key) || row;
              return (
                <tr key={row.provider_key}>
                  <td className="font-bold">{row.provider_name}</td>
                  <td>
                    {row.pricing_unit === 'free'
                      ? 'Free / Open'
                      : row.cost_per_unit_usd == null
                        ? 'Not configured'
                        : `$${row.cost_per_unit_usd} (${row.pricing_unit})`}
                  </td>
                  <td className="font-bold">
                    {row.cost_per_unit_usd == null && row.pricing_unit !== 'free'
                      ? 'Not configured'
                      : `$${Number(row.estimated_cost_usd || 0).toFixed(4)}`}
                  </td>
                  <td>
                    <div className="flex gap-2 items-center">
                      <button
                        className="btn btn-outline"
                        onClick={() => updatePricing(p, 'per_1000_calls', '1.5')}
                      >
                        Set $1.50 / 1K
                      </button>
                      <button
                        className="btn btn-outline"
                        onClick={() => updatePricing(p, 'free', '0')}
                      >
                        Mark Free
                      </button>
                    </div>
                  </td>
                </tr>
              );
            })}
          </tbody>
        </table>
      </div>

      <div className="card">
        <h3 className="text-sm font-bold mb-3">Threshold & Quota Alerts</h3>
        {alerts.length === 0 ? (
          <p className="text-sm text-slate-500">No active quota or rate-limit alerts.</p>
        ) : (
          <table>
            <thead>
              <tr>
                <th>Provider</th>
                <th>Severity</th>
                <th>Message</th>
                <th>Action</th>
              </tr>
            </thead>
            <tbody>
              {alerts.map((a) => (
                <tr key={a.id}>
                  <td className="font-bold">{a.provider_key}</td>
                  <td>
                    <span className="pill">{a.severity}</span>
                  </td>
                  <td>{a.message}</td>
                  <td>
                    {a.is_acknowledged ? (
                      <span className="text-xs text-slate-500">Acknowledged</span>
                    ) : (
                      <button
                        className="btn btn-outline"
                        onClick={async () => {
                          await apiFetch(`/admin/api-alerts/${a.id}/ack`, { method: 'PATCH' });
                          loadAll();
                        }}
                      >
                        Acknowledge
                      </button>
                    )}
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
        )}
      </div>
    </div>
  );
}
