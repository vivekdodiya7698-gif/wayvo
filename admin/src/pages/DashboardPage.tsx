import React, { useEffect, useState } from 'react';
import { apiFetch } from '../services/api';
import { MiniBarChart, SectionHeader, StatCard, StatusPill } from '../components/AdminUI';
import { sanitizeLocationName, sanitizeTripTitle } from '../utils/locationFormat';

interface DashboardData {
  stats: {
    totalUsers: number;
    activeUsers: number;
    totalTrips: number;
    totalDestinations: number;
    totalHotels: number;
    totalRestaurants: number;
    savedPlaces: number;
  };
  recentTrips: Array<{
    id: number;
    title: string;
    start_name: string;
    status: string;
    planned_distance_km: number;
    created_at: string;
  }>;
  recentUsers: Array<{
    id: number;
    name: string;
    email: string;
    is_active: number;
    is_blocked: number;
    created_at: string;
  }>;
  popularDestinations: Array<{
    id: number;
    name: string;
    city: string;
    state: string;
    trip_hits: number;
  }>;
  charts: {
    registrationsDaily: Array<{ day: string; count: number }>;
    tripsDaily: Array<{ day: string; count: number }>;
  };
}

export default function DashboardPage({
  onToast,
}: {
  onToast: (type: 'success' | 'error' | 'info', msg: string) => void;
}) {
  const [data, setData] = useState<DashboardData | null>(null);
  const [loading, setLoading] = useState(true);

  async function load() {
    setLoading(true);
    try {
      const res = await apiFetch<DashboardData>('/admin/dashboard');
      setData(res);
    } catch (err: any) {
      onToast('error', err.message);
    } finally {
      setLoading(false);
    }
  }

  useEffect(() => {
    load();
  }, []);

  if (loading || !data) {
    return (
      <div className="card text-sm text-slate-500 dark:text-slate-400">
        Loading real-time MySQL dashboard analytics...
      </div>
    );
  }

  const s = data.stats;
  return (
    <div>
      <SectionHeader
        title="Platform Dashboard"
        subtitle="Live MySQL statistics across travellers, curated destinations, stays, and routes"
        actions={
          <button className="btn btn-outline" onClick={load}>
            Refresh Stats
          </button>
        }
      />

      <div className="grid grid-cols-2 md:grid-cols-4 xl:grid-cols-7 gap-3 mb-5">
        <StatCard label="Total Users" value={s.totalUsers} accent="blue" />
        <StatCard label="Active Users" value={s.activeUsers} accent="emerald" />
        <StatCard label="Trips Planned" value={s.totalTrips} accent="violet" />
        <StatCard label="Destinations" value={s.totalDestinations} accent="blue" />
        <StatCard label="Hotels" value={s.totalHotels} accent="amber" />
        <StatCard label="Restaurants" value={s.totalRestaurants} accent="emerald" />
        <StatCard label="Saved Places" value={s.savedPlaces} accent="rose" />
      </div>

      <div className="grid grid-cols-1 lg:grid-cols-2 gap-4 mb-5">
        <MiniBarChart
          title="Daily Registrations (Last 14 Days)"
          data={data.charts.registrationsDaily.map((r) => ({
            label: r.day,
            value: Number(r.count),
          }))}
          barColor="#1668e3"
        />
        <MiniBarChart
          title="Trips Created (Last 14 Days)"
          data={data.charts.tripsDaily.map((r) => ({
            label: r.day,
            value: Number(r.count),
          }))}
          barColor="#10b981"
        />
      </div>

      <div className="grid grid-cols-1 xl:grid-cols-3 gap-4">
        <div className="card !mb-0">
          <h3 className="text-sm font-bold mb-3">Popular Destinations</h3>
          <table>
            <thead>
              <tr>
                <th>Destination</th>
                <th>Trip Hits</th>
              </tr>
            </thead>
            <tbody>
              {data.popularDestinations.map((d) => (
                <tr key={d.id}>
                  <td>
                    <div className="font-semibold">{d.name}</div>
                    <div className="text-xs text-slate-500">
                      {d.city}, {d.state}
                    </div>
                  </td>
                  <td className="font-bold">{d.trip_hits}</td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>

        <div className="card !mb-0">
          <h3 className="text-sm font-bold mb-3">Recent Trips</h3>
          <table>
            <thead>
              <tr>
                <th>Route</th>
                <th>Status</th>
              </tr>
            </thead>
            <tbody>
              {data.recentTrips.map((t) => (
                <tr key={t.id}>
                  <td>
                    <div className="font-semibold">{sanitizeTripTitle(t.title, t.start_name)}</div>
                    <div className="text-xs text-slate-500">
                      From {sanitizeLocationName(t.start_name)} · {Number(t.planned_distance_km || 0).toFixed(0)} km
                    </div>
                  </td>
                  <td>
                    <span className="pill">{t.status}</span>
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>

        <div className="card !mb-0">
          <h3 className="text-sm font-bold mb-3">Recent Registrations</h3>
          <table>
            <thead>
              <tr>
                <th>Traveller</th>
                <th>Status</th>
              </tr>
            </thead>
            <tbody>
              {data.recentUsers.map((u) => (
                <tr key={u.id}>
                  <td>
                    <div className="font-semibold">{u.name}</div>
                    <div className="text-xs text-slate-500">{u.email}</div>
                  </td>
                  <td>
                    <StatusPill
                      ok={!u.is_blocked && u.is_active !== 0}
                      label={u.is_blocked ? 'Blocked' : u.is_active === 0 ? 'Inactive' : 'Active'}
                    />
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      </div>
    </div>
  );
}
