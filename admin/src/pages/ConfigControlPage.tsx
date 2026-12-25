import React, { useEffect, useState } from 'react';
import { apiFetch } from '../services/api';
import { SectionHeader, StatusPill } from '../components/AdminUI';

export default function ConfigControlPage({
  mode,
  onToast,
}: {
  mode: 'weather' | 'maps' | 'features' | 'settings';
  onToast: (type: 'success' | 'error' | 'info', msg: string) => void;
}) {
  const [settings, setSettings] = useState<any[]>([]);
  const [flags, setFlags] = useState<any[]>([]);

  async function load() {
    try {
      if (mode === 'features') {
        setFlags(await apiFetch<any[]>('/admin/features'));
      } else {
        const endpoint =
          mode === 'weather'
            ? '/admin/weather'
            : mode === 'maps'
              ? '/admin/maps'
              : '/admin/settings?category=general';
        setSettings(await apiFetch<any[]>(endpoint));
      }
    } catch (err: any) {
      onToast('error', err.message);
    }
  }

  useEffect(() => {
    load();
  }, [mode]);

  async function saveSettings(e: React.FormEvent) {
    e.preventDefault();
    try {
      const endpoint =
        mode === 'weather'
          ? '/admin/weather'
          : mode === 'maps'
            ? '/admin/maps'
            : '/admin/settings';
      await apiFetch(endpoint, {
        method: 'PUT',
        body: {
          category: mode === 'weather' ? 'weather' : mode === 'maps' ? 'map' : 'general',
          entries: settings.map((s) => ({
            settingKey: s.setting_key,
            settingValue: s.setting_value,
            category: s.category,
            isPublic: Boolean(s.is_public),
          })),
        },
      });
      onToast('success', 'Configuration saved & synced for mobile clients');
    } catch (err: any) {
      onToast('error', err.message);
    }
  }

  async function toggleFlag(flag: any) {
    try {
      const updated = await apiFetch<any[]>(`/admin/features/${flag.flag_key}`, {
        method: 'PUT',
        body: { isEnabled: !flag.is_enabled },
      });
      setFlags(updated);
      onToast(
        'info',
        `${flag.label} ${!flag.is_enabled ? 'enabled' : 'disabled'} on mobile app`,
      );
    } catch (err: any) {
      onToast('error', err.message);
    }
  }

  if (mode === 'features') {
    return (
      <div>
        <SectionHeader
          title="App Feature Control"
          subtitle="Live toggle control for mobile modules synced through /api/app/bootstrap and Socket.IO"
        />
        <div className="card">
          <table>
            <thead>
              <tr>
                <th>Feature Module</th>
                <th>Key</th>
                <th>Status</th>
                <th>Toggle</th>
              </tr>
            </thead>
            <tbody>
              {flags.map((f) => (
                <tr key={f.flag_key}>
                  <td>
                    <div className="font-bold">{f.label}</div>
                    <div className="text-xs text-slate-500">{f.description}</div>
                  </td>
                  <td className="font-mono text-xs">{f.flag_key}</td>
                  <td>
                    <StatusPill
                      ok={Boolean(f.is_enabled)}
                      label={f.is_enabled ? 'Enabled' : 'Disabled'}
                    />
                  </td>
                  <td>
                    <button
                      className={`btn ${f.is_enabled ? 'btn-danger' : 'btn-success'}`}
                      onClick={() => toggleFlag(f)}
                    >
                      {f.is_enabled ? 'Disable Feature' : 'Enable Feature'}
                    </button>
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      </div>
    );
  }

  const titleMap = {
    weather: 'Weather Settings & Alert Thresholds',
    maps: 'Map Settings (OSM / OSRM / Geofence)',
    settings: 'App Settings & Version Control',
  };

  return (
    <div>
      <SectionHeader
        title={titleMap[mode]}
        subtitle="Changes apply cleanly across backend endpoints and synced mobile clients"
      />
      <form className="card" onSubmit={saveSettings}>
        <div className="grid mb-4">
          {settings.map((s, idx) => (
            <div key={s.setting_key}>
              <label>{s.setting_key.replace(/_/g, ' ').toUpperCase()}</label>
              <input
                value={s.setting_value}
                onChange={(e) => {
                  const copy = [...settings];
                  copy[idx] = { ...s, setting_value: e.target.value };
                  setSettings(copy);
                }}
              />
            </div>
          ))}
        </div>
        <button type="submit" className="btn btn-primary">
          Save & Sync Configuration
        </button>
      </form>
    </div>
  );
}
