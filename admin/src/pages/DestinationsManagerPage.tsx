import React, { useEffect, useState } from 'react';
import { apiFetch, downloadCsv } from '../services/api';
import { SectionHeader, StatusPill } from '../components/AdminUI';
import DestinationInfoScheduleModal from '../components/DestinationInfoScheduleModal';

export default function DestinationsManagerPage({
  onToast,
}: {
  onToast: (type: 'success' | 'error' | 'info', msg: string) => void;
}) {
  const [items, setItems] = useState<any[]>([]);
  const [q, setQ] = useState('');
  const [editingInfoDest, setEditingInfoDest] = useState<{ id: number; name: string } | null>(null);
  const [editingBasicDest, setEditingBasicDest] = useState<any | null>(null);
  const [basicForm, setBasicForm] = useState({
    name: '',
    address: '',
    summary: '',
    openingHours: '',
    ticketPriceAdult: '0',
    ticketPriceChild: '0',
    visitMinutes: '90',
    isFeatured: false,
    isActive: true,
  });

  async function load(search = q) {
    try {
      const list = await apiFetch<any[]>(`/admin/destinations?q=${encodeURIComponent(search)}`);
      setItems(list);
    } catch (err: any) {
      onToast('error', err.message);
    }
  }

  useEffect(() => {
    load('');
  }, []);

  function openBasicEdit(dest: any) {
    setEditingBasicDest(dest);
    setBasicForm({
      name: dest.name || '',
      address: dest.address || '',
      summary: dest.summary || '',
      openingHours: dest.opening_hours || '',
      ticketPriceAdult: String(dest.ticket_price_adult ?? 0),
      ticketPriceChild: String(dest.ticket_price_child ?? 0),
      visitMinutes: String(dest.visit_minutes ?? 90),
      isFeatured: Boolean(dest.is_featured),
      isActive: Boolean(dest.is_active),
    });
  }

  async function handleSaveBasicEdit(e: React.FormEvent) {
    e.preventDefault();
    if (!editingBasicDest) return;
    try {
      await apiFetch(`/admin/destinations/${editingBasicDest.id}`, {
        method: 'PUT',
        body: {
          name: basicForm.name.trim(),
          address: basicForm.address.trim(),
          summary: basicForm.summary.trim(),
          openingHours: basicForm.openingHours.trim() || null,
          ticketPriceAdult: Number(basicForm.ticketPriceAdult || 0),
          ticketPriceChild: Number(basicForm.ticketPriceChild || 0),
          visitMinutes: Number(basicForm.visitMinutes || 90),
          isFeatured: basicForm.isFeatured,
          isActive: basicForm.isActive,
        },
      });
      onToast('success', `Updated ${basicForm.name}`);
      setEditingBasicDest(null);
      load();
    } catch (err: any) {
      onToast('error', err.message);
    }
  }

  async function toggleFlag(dest: any, field: 'is_active' | 'is_featured') {
    try {
      await apiFetch(`/admin/destinations/${dest.id}`, {
        method: 'PUT',
        body:
          field === 'is_active'
            ? { isActive: !dest.is_active }
            : { isFeatured: !dest.is_featured },
      });
      onToast('success', `Updated ${dest.name}`);
      load();
    } catch (err: any) {
      onToast('error', err.message);
    }
  }

  return (
    <div>
      <SectionHeader
        title="Destinations Catalog (Approved Set)"
        subtitle="Manage all 9 approved destinations including Dwarka region sites (Bet Dwarka, Nageshwar Mahadev, Shivrajpur Beach, Rukmini Mandir), photos, timings, fees, and EN/GU descriptions."
        actions={
          <button
            className="btn btn-outline"
            onClick={() => downloadCsv('/admin/destinations/export-csv', 'destinations.csv')}
          >
            Export CSV
          </button>
        }
      />

      {editingBasicDest && (
        <div className="card">
          <div className="row justify-between mb-3">
            <h3 className="text-sm font-bold m-0">
              Edit Destination Details · {editingBasicDest.name}
            </h3>
            <button
              className="btn btn-outline"
              type="button"
              onClick={() => setEditingBasicDest(null)}
            >
              Cancel
            </button>
          </div>
          <form onSubmit={handleSaveBasicEdit}>
            <div className="grid mb-3">
              <div>
                <label>Destination Name</label>
                <input
                  required
                  value={basicForm.name}
                  onChange={(e) => setBasicForm({ ...basicForm, name: e.target.value })}
                />
              </div>
              <div>
                <label>Opening Hours Summary</label>
                <input
                  value={basicForm.openingHours}
                  onChange={(e) => setBasicForm({ ...basicForm, openingHours: e.target.value })}
                />
              </div>
              <div>
                <label>Address</label>
                <input
                  value={basicForm.address}
                  onChange={(e) => setBasicForm({ ...basicForm, address: e.target.value })}
                />
              </div>
              <div>
                <label>Description / Summary</label>
                <input
                  value={basicForm.summary}
                  onChange={(e) => setBasicForm({ ...basicForm, summary: e.target.value })}
                />
              </div>
              <div>
                <label>Adult Entry Fee (₹)</label>
                <input
                  type="number"
                  min={0}
                  value={basicForm.ticketPriceAdult}
                  onChange={(e) =>
                    setBasicForm({ ...basicForm, ticketPriceAdult: e.target.value })
                  }
                />
              </div>
              <div>
                <label>Child Entry Fee (₹)</label>
                <input
                  type="number"
                  min={0}
                  value={basicForm.ticketPriceChild}
                  onChange={(e) =>
                    setBasicForm({ ...basicForm, ticketPriceChild: e.target.value })
                  }
                />
              </div>
              <div>
                <label>Suggested Visit Minutes</label>
                <input
                  type="number"
                  min={15}
                  value={basicForm.visitMinutes}
                  onChange={(e) =>
                    setBasicForm({ ...basicForm, visitMinutes: e.target.value })
                  }
                />
              </div>
            </div>
            <div className="row justify-between">
              <div className="flex gap-4">
                <label className="flex items-center gap-2 !mb-0 cursor-pointer">
                  <input
                    type="checkbox"
                    style={{ width: 16 }}
                    checked={basicForm.isFeatured}
                    onChange={(e) =>
                      setBasicForm({ ...basicForm, isFeatured: e.target.checked })
                    }
                  />
                  Feature on Home
                </label>
                <label className="flex items-center gap-2 !mb-0 cursor-pointer">
                  <input
                    type="checkbox"
                    style={{ width: 16 }}
                    checked={basicForm.isActive}
                    onChange={(e) =>
                      setBasicForm({ ...basicForm, isActive: e.target.checked })
                    }
                  />
                  Published
                </label>
              </div>
              <button type="submit" className="btn btn-primary">
                Save Changes
              </button>
            </div>
          </form>
        </div>
      )}

      <div className="card">
        <div className="row justify-between mb-3">
          <h3 className="text-sm font-bold m-0">
            Approved Destinations ({items.length})
          </h3>
          <div className="flex gap-2">
            <input
              style={{ width: 220 }}
              placeholder="Filter allowed destinations..."
              value={q}
              onChange={(e) => setQ(e.target.value)}
            />
            <button className="btn btn-outline" onClick={() => load(q)}>
              Filter
            </button>
          </div>
        </div>

        <table>
          <thead>
            <tr>
              <th>Photo</th>
              <th>Destination</th>
              <th>Category</th>
              <th>Status</th>
              <th>Actions</th>
            </tr>
          </thead>
          <tbody>
            {items.map((d) => (
              <tr key={d.id}>
                <td>
                  {d.primary_image_url ? (
                    <img className="thumb" src={d.primary_image_url} alt={d.name} />
                  ) : (
                    <div className="thumb flex items-center justify-center text-[10px]">
                      No Photo
                    </div>
                  )}
                </td>
                <td>
                  <div className="font-bold">{d.name}</div>
                  <div className="text-xs text-slate-500">
                    {d.city_name}, {d.state_name} ({Number(d.latitude).toFixed(3)},{' '}
                    {Number(d.longitude).toFixed(3)})
                  </div>
                </td>
                <td>
                  <span className="pill">{d.category_name}</span>
                  {d.is_featured ? <span className="pill">Featured</span> : null}
                </td>
                <td>
                  <StatusPill
                    ok={Boolean(d.is_active)}
                    label={d.is_active ? 'Published' : 'Hidden'}
                  />
                </td>
                <td>
                  <div className="flex flex-wrap gap-1.5">
                    <button
                      className="btn btn-primary"
                      onClick={() => openBasicEdit(d)}
                    >
                      Edit Details
                    </button>
                    <button
                      className="btn btn-outline"
                      onClick={() => setEditingInfoDest({ id: d.id, name: d.name })}
                    >
                      Info & Timings
                    </button>
                    <button
                      className="btn btn-outline"
                      onClick={() => toggleFlag(d, 'is_active')}
                    >
                      {d.is_active ? 'Unpublish' : 'Publish'}
                    </button>
                    <button
                      className="btn btn-outline"
                      onClick={() => toggleFlag(d, 'is_featured')}
                    >
                      {d.is_featured ? 'Unfeature' : 'Feature'}
                    </button>
                  </div>
                </td>
              </tr>
            ))}
          </tbody>
        </table>
      </div>
      {editingInfoDest && (
        <DestinationInfoScheduleModal
          destination={editingInfoDest}
          onClose={() => setEditingInfoDest(null)}
          onToast={onToast}
        />
      )}
    </div>
  );
}
