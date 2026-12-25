import React, { useEffect, useState } from 'react';
import { apiFetch, uploadImageFile } from '../api.js';

const CATEGORIES = [
  ['budget', 'Budget Hotel'],
  ['standard', 'Standard Hotel'],
  ['premium', 'Premium Hotel'],
  ['luxury', 'Luxury Hotel'],
  ['resort', 'Resort'],
  ['guest_house', 'Guest House'],
];

const EMPTY_FORM = {
  id: null,
  name: '',
  category: 'standard',
  destinationId: '',
  address: '',
  description: '',
  latitude: '',
  longitude: '',
  indicativePricePerNightInr: '',
  bookingUrl: '',
  amenitiesText: 'Wi-Fi, Parking, AC',
  primaryImageUrl: '',
  isActive: true,
};

export default function HotelsPage({ destinations }) {
  const [hotels, setHotels] = useState([]);
  const [search, setSearch] = useState('');
  const [form, setForm] = useState(EMPTY_FORM);
  const [showForm, setShowForm] = useState(false);
  const [uploading, setUploading] = useState(false);
  const [statusMsg, setStatusMsg] = useState('');

  async function loadHotels() {
    const data = await apiFetch('/hotels?includeDisabled=true');
    setHotels(data || []);
  }

  useEffect(() => {
    loadHotels().catch((e) => setStatusMsg(e.message));
  }, []);

  function startEdit(h) {
    setForm({
      id: h.id,
      name: h.name || '',
      category: h.category || 'standard',
      destinationId: h.destinationId ? String(h.destinationId) : '',
      address: h.address || '',
      description: h.description || '',
      latitude: String(h.latitude ?? ''),
      longitude: String(h.longitude ?? ''),
      indicativePricePerNightInr:
        h.indicativePricePerNightInr != null
          ? String(h.indicativePricePerNightInr)
          : '',
      bookingUrl: h.bookingUrl || '',
      amenitiesText: (h.amenities || []).join(', '),
      primaryImageUrl: h.primaryImageUrl || '',
      isActive: h.isActive !== false,
    });
    setShowForm(true);
  }

  async function handleFileUpload(e) {
    const file = e.target.files?.[0];
    if (!file) return;
    setUploading(true);
    try {
      const url = await uploadImageFile(file);
      setForm((prev) => ({ ...prev, primaryImageUrl: url }));
      if (form.id) {
        await apiFetch(`/hotels/${form.id}/images`, {
          method: 'POST',
          body: { photoUrl: url, caption: form.name, isPrimary: true },
        });
        await loadHotels();
      }
      setStatusMsg('Hotel image uploaded cleanly.');
    } catch (err) {
      setStatusMsg(err.message);
    } finally {
      setUploading(false);
    }
  }

  async function handleSubmit(e) {
    e.preventDefault();
    setStatusMsg('');
    const payload = {
      name: form.name.trim(),
      category: form.category,
      destinationId: form.destinationId ? Number(form.destinationId) : null,
      address: form.address.trim(),
      description: form.description.trim(),
      latitude: Number(form.latitude),
      longitude: Number(form.longitude),
      indicativePricePerNightInr: form.indicativePricePerNightInr
        ? Number(form.indicativePricePerNightInr)
        : null,
      bookingUrl: form.bookingUrl.trim() || null,
      amenities: form.amenitiesText
        .split(',')
        .map((a) => a.trim())
        .filter(Boolean),
      primaryImageUrl: form.primaryImageUrl.trim() || null,
      isActive: form.isActive,
    };

    try {
      if (form.id) {
        await apiFetch(`/hotels/${form.id}`, { method: 'PUT', body: payload });
        setStatusMsg('Hotel updated.');
      } else {
        await apiFetch('/hotels', { method: 'POST', body: payload });
        setStatusMsg('Hotel added.');
      }
      setShowForm(false);
      setForm(EMPTY_FORM);
      await loadHotels();
    } catch (err) {
      setStatusMsg(err.message);
    }
  }

  async function handleToggle(h) {
    await apiFetch(`/hotels/${h.id}/toggle`, {
      method: 'PATCH',
      body: { isActive: !h.isActive },
    });
    await loadHotels();
  }

  async function handleDelete(id) {
    if (!window.confirm('Delete this hotel listing?')) return;
    await apiFetch(`/hotels/${id}`, { method: 'DELETE' });
    await loadHotels();
  }

  const filtered = hotels.filter(
    (h) =>
      h.name.toLowerCase().includes(search.toLowerCase()) ||
      h.address.toLowerCase().includes(search.toLowerCase()),
  );

  return (
    <div>
      <div className="row" style={{ justifyContent: 'space-between', marginBottom: 16 }}>
        <h2 style={{ margin: 0 }}>Hotels & Stays ({filtered.length})</h2>
        <div className="row">
          <input
            placeholder="Search hotel or city..."
            value={search}
            onChange={(e) => setSearch(e.target.value)}
            style={{ width: 240 }}
          />
          <button
            className="btn btn-primary"
            onClick={() => {
              setForm(EMPTY_FORM);
              setShowForm((v) => !v);
            }}
          >
            {showForm ? 'Close Form' : '+ Add Hotel'}
          </button>
        </div>
      </div>

      {statusMsg && (
        <div className="card" style={{ padding: 12, background: '#e8f1fd' }}>
          {statusMsg}
        </div>
      )}

      {showForm && (
        <form className="card" onSubmit={handleSubmit}>
          <h3 style={{ marginTop: 0 }}>
            {form.id ? `Edit Hotel: ${form.name}` : 'Add New Hotel'}
          </h3>
          <div className="grid">
            <div>
              <label>Hotel Name *</label>
              <input
                required
                value={form.name}
                onChange={(e) => setForm({ ...form, name: e.target.value })}
              />
            </div>
            <div>
              <label>Category</label>
              <select
                value={form.category}
                onChange={(e) => setForm({ ...form, category: e.target.value })}
              >
                {CATEGORIES.map(([val, lbl]) => (
                  <option key={val} value={val}>
                    {lbl}
                  </option>
                ))}
              </select>
            </div>
            <div>
              <label>Linked Destination (optional)</label>
              <select
                value={form.destinationId}
                onChange={(e) => setForm({ ...form, destinationId: e.target.value })}
              >
                <option value="">None / Highway Corridor</option>
                {destinations.map((d) => (
                  <option key={d.id} value={d.id}>
                    {d.name}
                  </option>
                ))}
              </select>
            </div>
            <div>
              <label>Indicative Price / Night (INR)</label>
              <input
                type="number"
                min="0"
                placeholder="Leave blank if unavailable"
                value={form.indicativePricePerNightInr}
                onChange={(e) =>
                  setForm({ ...form, indicativePricePerNightInr: e.target.value })
                }
              />
            </div>
            <div>
              <label>Latitude *</label>
              <input
                type="number"
                step="any"
                required
                value={form.latitude}
                onChange={(e) => setForm({ ...form, latitude: e.target.value })}
              />
            </div>
            <div>
              <label>Longitude *</label>
              <input
                type="number"
                step="any"
                required
                value={form.longitude}
                onChange={(e) => setForm({ ...form, longitude: e.target.value })}
              />
            </div>
          </div>
          <div className="grid" style={{ marginTop: 12 }}>
            <div>
              <label>Address *</label>
              <input
                required
                value={form.address}
                onChange={(e) => setForm({ ...form, address: e.target.value })}
              />
            </div>
            <div>
              <label>External Booking Website URL</label>
              <input
                placeholder="https://..."
                value={form.bookingUrl}
                onChange={(e) => setForm({ ...form, bookingUrl: e.target.value })}
              />
            </div>
            <div>
              <label>Facilities (comma-separated)</label>
              <input
                value={form.amenitiesText}
                onChange={(e) => setForm({ ...form, amenitiesText: e.target.value })}
              />
            </div>
            <div>
              <label>Image URL or Upload Image</label>
              <input
                placeholder="/uploads/... or https://..."
                value={form.primaryImageUrl}
                onChange={(e) => setForm({ ...form, primaryImageUrl: e.target.value })}
              />
              <input
                type="file"
                accept="image/png,image/jpeg,image/webp"
                onChange={handleFileUpload}
                style={{ marginTop: 6 }}
              />
              {uploading && <small>Uploading image...</small>}
            </div>
          </div>
          <div style={{ marginTop: 12 }}>
            <label>Description</label>
            <textarea
              rows={2}
              value={form.description}
              onChange={(e) => setForm({ ...form, description: e.target.value })}
            />
          </div>
          <div className="row" style={{ marginTop: 14 }}>
            <button type="submit" className="btn btn-primary">
              {form.id ? 'Save Changes' : 'Create Hotel'}
            </button>
          </div>
        </form>
      )}

      <div className="card" style={{ overflowX: 'auto' }}>
        <table>
          <thead>
            <tr>
              <th>Photo</th>
              <th>Hotel & Address</th>
              <th>Category</th>
              <th>Indicative Price</th>
              <th>Facilities</th>
              <th>Status</th>
              <th>Actions</th>
            </tr>
          </thead>
          <tbody>
            {filtered.map((h) => (
              <tr key={h.id}>
                <td>
                  {h.primaryImageUrl ? (
                    <img className="thumb" src={h.primaryImageUrl} alt={h.name} />
                  ) : (
                    <div className="thumb" />
                  )}
                </td>
                <td>
                  <strong>{h.name}</strong>
                  <div style={{ fontSize: 12, color: '#516584' }}>{h.address}</div>
                  {h.destinationName && (
                    <span className="pill">{h.destinationName}</span>
                  )}
                </td>
                <td>{h.category}</td>
                <td>
                  {h.indicativePricePerNightInr != null
                    ? `₹${h.indicativePricePerNightInr} (indicative)`
                    : 'Unavailable'}
                </td>
                <td>
                  {(h.amenities || []).map((am) => (
                    <span key={am} className="pill">
                      {am}
                    </span>
                  ))}
                </td>
                <td>
                  <span className={`badge ${h.isActive ? 'badge-on' : 'badge-off'}`}>
                    {h.isActive ? 'Active' : 'Disabled'}
                  </span>
                </td>
                <td>
                  <div className="row" style={{ gap: 6 }}>
                    <button
                      className="btn btn-outline"
                      onClick={() => startEdit(h)}
                    >
                      Edit
                    </button>
                    <button
                      className={`btn ${h.isActive ? 'btn-outline' : 'btn-success'}`}
                      onClick={() => handleToggle(h)}
                    >
                      {h.isActive ? 'Disable' : 'Enable'}
                    </button>
                    <button
                      className="btn btn-danger"
                      onClick={() => handleDelete(h.id)}
                    >
                      Delete
                    </button>
                  </div>
                </td>
              </tr>
            ))}
          </tbody>
        </table>
      </div>
    </div>
  );
}
