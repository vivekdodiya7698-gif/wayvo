import React, { useEffect, useState } from 'react';
import { apiFetch } from '../services/api';
import { SectionHeader, StatusPill } from '../components/AdminUI';
import { sanitizeLocationName, sanitizeTripTitle } from '../utils/locationFormat';

export function UsersPage({
  onToast,
}: {
  onToast: (type: 'success' | 'error' | 'info', msg: string) => void;
}) {
  const [users, setUsers] = useState<any[]>([]);
  const [q, setQ] = useState('');
  const [loading, setLoading] = useState(true);

  async function load(query = q) {
    setLoading(true);
    try {
      const data = await apiFetch<{ items: any[] }>(
        `/admin/users?q=${encodeURIComponent(query)}`,
      );
      setUsers(data.items || []);
    } catch (err: any) {
      onToast('error', err.message);
    } finally {
      setLoading(false);
    }
  }

  useEffect(() => {
    load('');
  }, []);

  async function toggleUser(user: any, patch: { isBlocked?: boolean; isActive?: boolean }) {
    try {
      await apiFetch(`/admin/users/${user.id}`, { method: 'PATCH', body: patch });
      onToast('success', `Updated account for ${user.name}`);
      load();
    } catch (err: any) {
      onToast('error', err.message);
    }
  }

  return (
    <div>
      <SectionHeader
        title="Users Management"
        subtitle="Manage traveller accounts, block/unblock access, and view non-sensitive trip counts"
        actions={
          <div className="flex gap-2">
            <input
              style={{ width: 240 }}
              placeholder="Search name, email or phone"
              value={q}
              onChange={(e) => setQ(e.target.value)}
            />
            <button className="btn btn-primary" onClick={() => load(q)}>
              Search
            </button>
          </div>
        }
      />

      <div className="card">
        {loading ? (
          <p className="text-sm text-slate-500">Loading travellers...</p>
        ) : (
          <table>
            <thead>
              <tr>
                <th>ID</th>
                <th>Name & Contact</th>
                <th>Trips</th>
                <th>Status</th>
                <th>Joined</th>
                <th>Actions</th>
              </tr>
            </thead>
            <tbody>
              {users.map((u) => (
                <tr key={u.id}>
                  <td>#{u.id}</td>
                  <td>
                    <div className="font-bold">{u.name}</div>
                    <div className="text-xs text-slate-500">
                      {u.email} {u.mobile_number ? `· ${u.mobile_number}` : ''}
                    </div>
                  </td>
                  <td>
                    <span className="pill">{u.trip_count} trips</span>
                  </td>
                  <td>
                    <StatusPill
                      ok={!u.is_blocked && u.is_active !== 0}
                      label={u.is_blocked ? 'Blocked' : u.is_active === 0 ? 'Deactivated' : 'Active'}
                    />
                  </td>
                  <td className="text-xs text-slate-500">
                    {new Date(u.created_at).toLocaleDateString()}
                  </td>
                  <td>
                    <div className="flex gap-2">
                      <button
                        className={`btn ${u.is_blocked ? 'btn-success' : 'btn-danger'}`}
                        onClick={() => toggleUser(u, { isBlocked: !u.is_blocked })}
                      >
                        {u.is_blocked ? 'Unblock' : 'Block'}
                      </button>
                      <button
                        className="btn btn-outline"
                        onClick={() => toggleUser(u, { isActive: u.is_active === 0 })}
                      >
                        {u.is_active === 0 ? 'Activate' : 'Deactivate'}
                      </button>
                    </div>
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

export function TripsAdminPage({
  onToast,
}: {
  onToast: (type: 'success' | 'error' | 'info', msg: string) => void;
}) {
  const [trips, setTrips] = useState<any[]>([]);
  const [statusFilter, setStatusFilter] = useState('');
  const [categories, setCategories] = useState<any[]>([]);
  const [catForm, setCatForm] = useState({
    key: '',
    label: '',
    summaryGroup: 'other',
    colorHex: '#1565C0',
    sortOrder: 20,
  });

  async function load(status = statusFilter) {
    try {
      const [tripData, catData] = await Promise.all([
        apiFetch<any[]>(
          `/admin/trips${status ? `?status=${encodeURIComponent(status)}` : ''}`,
        ),
        apiFetch<any[]>('/admin/expense-categories'),
      ]);
      setTrips(tripData);
      setCategories(catData);
    } catch (err: any) {
      onToast('error', err.message);
    }
  }

  useEffect(() => {
    load('');
  }, []);

  async function saveCategory(e: React.FormEvent) {
    e.preventDefault();
    try {
      const items = await apiFetch<any[]>('/admin/expense-categories', {
        method: 'POST',
        body: catForm,
      });
      setCategories(items);
      setCatForm({ key: '', label: '', summaryGroup: 'other', colorHex: '#1565C0', sortOrder: 20 });
      onToast('success', 'Expense category saved');
    } catch (err: any) {
      onToast('error', err.message);
    }
  }

  async function toggleCategory(c: any) {
    try {
      const items = await apiFetch<any[]>(`/admin/expense-categories/${c.id}`, {
        method: 'PUT',
        body: {
          key: c.key,
          label: c.label,
          summaryGroup: c.summaryGroup,
          iconKey: c.iconKey,
          colorHex: c.colorHex,
          sortOrder: c.sortOrder,
          isActive: !c.isActive,
        },
      });
      setCategories(items);
      onToast('info', `${c.label} ${!c.isActive ? 'enabled' : 'disabled'}`);
    } catch (err: any) {
      onToast('error', err.message);
    }
  }

  return (
    <div>
      <SectionHeader
        title="Trips Overview"
        subtitle="Read-only trip planning summaries (live private GPS coordinates remain hidden from admins)"
        actions={
          <select
            style={{ width: 180 }}
            value={statusFilter}
            onChange={(e) => {
              setStatusFilter(e.target.value);
              load(e.target.value);
            }}
          >
            <option value="">All Statuses</option>
            <option value="upcoming">Planned / Upcoming</option>
            <option value="active">Active</option>
            <option value="paused">Paused</option>
            <option value="completed">Completed</option>
            <option value="cancelled">Cancelled</option>
          </select>
        }
      />

      <div className="card">
        <table>
          <thead>
            <tr>
              <th>Trip ID</th>
              <th>Title & Stops</th>
              <th>Traveller</th>
              <th>Distance / Duration</th>
              <th>Status</th>
            </tr>
          </thead>
          <tbody>
            {trips.map((t) => (
              <tr key={t.id}>
                <td>#{t.id}</td>
                <td>
                  <div className="font-bold">{sanitizeTripTitle(t.title, t.start_name)}</div>
                  <div className="text-xs text-slate-500">
                    {sanitizeLocationName(t.start_name)} → {t.stops_summary || 'Custom route'}
                  </div>
                </td>
                <td>{t.user_name || (t.user_id ? `User #${t.user_id}` : 'Guest')}</td>
                <td>
                  {Number(t.planned_distance_km || 0).toFixed(1)} km · {t.estimated_duration_min} min
                </td>
                <td>
                  <span className="pill">{t.status}</span>
                </td>
              </tr>
            ))}
          </tbody>
        </table>
      </div>

      <div className="card mt-6">
        <h3 className="text-base font-extrabold mb-1">Trip Expense Categories</h3>
        <p className="text-xs text-slate-500 mb-4">
          Manage categories available in the WAYVO mobile Trip Expenses Tracker.
        </p>

        <form className="grid grid-cols-1 md:grid-cols-5 gap-2 mb-4" onSubmit={saveCategory}>
          <input
            required
            placeholder="Key (e.g. ferry)"
            value={catForm.key}
            onChange={(e) => setCatForm({ ...catForm, key: e.target.value })}
          />
          <input
            required
            placeholder="Display label"
            value={catForm.label}
            onChange={(e) => setCatForm({ ...catForm, label: e.target.value })}
          />
          <select
            value={catForm.summaryGroup}
            onChange={(e) => setCatForm({ ...catForm, summaryGroup: e.target.value })}
          >
            <option value="fuel">Fuel & Charging</option>
            <option value="food">Food & Drinks</option>
            <option value="hotel">Hotel</option>
            <option value="toll_parking">Toll & Parking</option>
            <option value="other">Other Expenses</option>
          </select>
          <input
            type="color"
            value={catForm.colorHex}
            onChange={(e) => setCatForm({ ...catForm, colorHex: e.target.value })}
          />
          <button type="submit" className="btn btn-primary">
            Add / Update Category
          </button>
        </form>

        <table>
          <thead>
            <tr>
              <th>Category</th>
              <th>Key</th>
              <th>Summary Group</th>
              <th>Status</th>
              <th>Action</th>
            </tr>
          </thead>
          <tbody>
            {categories.map((c) => (
              <tr key={c.id || c.key}>
                <td className="font-bold flex items-center gap-2">
                  <span
                    className="inline-block w-3 h-3 rounded-full"
                    style={{ background: c.colorHex || '#546E7A' }}
                  />
                  {c.label}
                </td>
                <td className="font-mono text-xs">{c.key}</td>
                <td>{c.summaryGroup}</td>
                <td>
                  <StatusPill ok={Boolean(c.isActive)} label={c.isActive ? 'Active' : 'Disabled'} />
                </td>
                <td>
                  <button className="btn btn-outline !py-1 !px-2" onClick={() => toggleCategory(c)}>
                    {c.isActive ? 'Disable' : 'Enable'}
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
