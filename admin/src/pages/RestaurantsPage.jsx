import React, { useEffect, useState } from 'react';
import { apiFetch, uploadImageFile } from '../api.js';

const FOOD_TYPES = [
  ['pure_veg', 'Pure Vegetarian'],
  ['veg', 'Vegetarian'],
  ['non_veg', 'Non-Vegetarian'],
  ['multi', 'Multi / Both'],
];

const EMPTY_FORM = {
  id: null,
  name: '',
  categoryId: '',
  destinationId: '',
  foodType: 'pure_veg',
  cuisineTags: 'Gujarati, Pure Vegetarian, Family Restaurant',
  address: '',
  latitude: '',
  longitude: '',
  avgPricePerPersonInr: '',
  openingHours: '09:00 AM - 10:30 PM',
  isBudgetFriendly: true,
  isFamilyFriendly: true,
  primaryImageUrl: '',
  isActive: true,
};

export default function RestaurantsPage({ destinations }) {
  const [restaurants, setRestaurants] = useState([]);
  const [categories, setCategories] = useState([]);
  const [newCategoryName, setNewCategoryName] = useState('');
  const [search, setSearch] = useState('');
  const [form, setForm] = useState(EMPTY_FORM);
  const [showForm, setShowForm] = useState(false);
  const [uploading, setUploading] = useState(false);
  const [statusMsg, setStatusMsg] = useState('');

  async function loadAll() {
    const [restData, catData] = await Promise.all([
      apiFetch('/restaurants?includeDisabled=true'),
      apiFetch('/restaurants/categories'),
    ]);
    setRestaurants(restData || []);
    setCategories(catData || []);
  }

  useEffect(() => {
    loadAll().catch((e) => setStatusMsg(e.message));
  }, []);

  function startEdit(r) {
    setForm({
      id: r.id,
      name: r.name || '',
      categoryId: r.categoryId ? String(r.categoryId) : '',
      destinationId: r.destinationId ? String(r.destinationId) : '',
      foodType: r.foodType || 'multi',
      cuisineTags: (r.cuisineTags || []).join(', '),
      address: r.address || '',
      latitude: String(r.latitude ?? ''),
      longitude: String(r.longitude ?? ''),
      avgPricePerPersonInr:
        r.avgPricePerPersonInr != null ? String(r.avgPricePerPersonInr) : '',
      openingHours: r.openingHours || '',
      isBudgetFriendly: Boolean(r.isBudgetFriendly),
      isFamilyFriendly: Boolean(r.isFamilyFriendly),
      primaryImageUrl: r.primaryImageUrl || '',
      isActive: r.isActive !== false,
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
        await apiFetch(`/restaurants/${form.id}/images`, {
          method: 'POST',
          body: { photoUrl: url, caption: form.name, isPrimary: true },
        });
        await loadAll();
      }
      setStatusMsg('Restaurant image uploaded.');
    } catch (err) {
      setStatusMsg(err.message);
    } finally {
      setUploading(false);
    }
  }

  async function handleAddCategory(e) {
    e.preventDefault();
    if (!newCategoryName.trim()) return;
    await apiFetch('/restaurants/categories', {
      method: 'POST',
      body: { name: newCategoryName.trim() },
    });
    setNewCategoryName('');
    await loadAll();
  }

  async function handleSubmit(e) {
    e.preventDefault();
    setStatusMsg('');
    const payload = {
      name: form.name.trim(),
      categoryId: form.categoryId ? Number(form.categoryId) : null,
      destinationId: form.destinationId ? Number(form.destinationId) : null,
      foodType: form.foodType,
      cuisineTags: form.cuisineTags
        .split(',')
        .map((c) => c.trim())
        .filter(Boolean),
      address: form.address.trim(),
      latitude: Number(form.latitude),
      longitude: Number(form.longitude),
      avgPricePerPersonInr: form.avgPricePerPersonInr
        ? Number(form.avgPricePerPersonInr)
        : null,
      openingHours: form.openingHours.trim() || null,
      isBudgetFriendly: form.isBudgetFriendly,
      isFamilyFriendly: form.isFamilyFriendly,
      primaryImageUrl: form.primaryImageUrl.trim() || null,
      isActive: form.isActive,
    };

    try {
      if (form.id) {
        await apiFetch(`/restaurants/${form.id}`, { method: 'PUT', body: payload });
        setStatusMsg('Restaurant updated.');
      } else {
        await apiFetch('/restaurants', { method: 'POST', body: payload });
        setStatusMsg('Restaurant added.');
      }
      setShowForm(false);
      setForm(EMPTY_FORM);
      await loadAll();
    } catch (err) {
      setStatusMsg(err.message);
    }
  }

  async function handleToggle(r) {
    await apiFetch(`/restaurants/${r.id}/toggle`, {
      method: 'PATCH',
      body: { isActive: !r.isActive },
    });
    await loadAll();
  }

  async function handleDelete(id) {
    if (!window.confirm('Delete this restaurant listing?')) return;
    await apiFetch(`/restaurants/${id}`, { method: 'DELETE' });
    await loadAll();
  }

  const filtered = restaurants.filter(
    (r) =>
      r.name.toLowerCase().includes(search.toLowerCase()) ||
      r.address.toLowerCase().includes(search.toLowerCase()),
  );

  return (
    <div>
      <div className="row" style={{ justifyContent: 'space-between', marginBottom: 16 }}>
        <h2 style={{ margin: 0 }}>Restaurants & Cuisines ({filtered.length})</h2>
        <div className="row">
          <input
            placeholder="Search restaurant or cuisine..."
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
            {showForm ? 'Close Form' : '+ Add Restaurant'}
          </button>
        </div>
      </div>

      {statusMsg && (
        <div className="card" style={{ padding: 12, background: '#e8f1fd' }}>
          {statusMsg}
        </div>
      )}

      <div className="card">
        <div className="row" style={{ justifyContent: 'space-between' }}>
          <div>
            <strong>Cuisine Categories ({categories.length}):</strong>{' '}
            {categories.map((c) => (
              <span key={c.id} className="pill">
                {c.name}
              </span>
            ))}
          </div>
          <form className="row" onSubmit={handleAddCategory}>
            <input
              placeholder="New category..."
              value={newCategoryName}
              onChange={(e) => setNewCategoryName(e.target.value)}
              style={{ width: 170 }}
            />
            <button type="submit" className="btn btn-outline">
              Add Category
            </button>
          </form>
        </div>
      </div>

      {showForm && (
        <form className="card" onSubmit={handleSubmit}>
          <h3 style={{ marginTop: 0 }}>
            {form.id ? `Edit Restaurant: ${form.name}` : 'Add New Restaurant'}
          </h3>
          <div className="grid">
            <div>
              <label>Restaurant Name *</label>
              <input
                required
                value={form.name}
                onChange={(e) => setForm({ ...form, name: e.target.value })}
              />
            </div>
            <div>
              <label>Primary Category</label>
              <select
                value={form.categoryId}
                onChange={(e) => setForm({ ...form, categoryId: e.target.value })}
              >
                <option value="">Select Category</option>
                {categories.map((c) => (
                  <option key={c.id} value={c.id}>
                    {c.name}
                  </option>
                ))}
              </select>
            </div>
            <div>
              <label>Dietary Type</label>
              <select
                value={form.foodType}
                onChange={(e) => setForm({ ...form, foodType: e.target.value })}
              >
                {FOOD_TYPES.map(([val, lbl]) => (
                  <option key={val} value={val}>
                    {lbl}
                  </option>
                ))}
              </select>
            </div>
            <div>
              <label>Linked Destination</label>
              <select
                value={form.destinationId}
                onChange={(e) => setForm({ ...form, destinationId: e.target.value })}
              >
                <option value="">Highway / Corridor</option>
                {destinations.map((d) => (
                  <option key={d.id} value={d.id}>
                    {d.name}
                  </option>
                ))}
              </select>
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
              <label>Address</label>
              <input
                value={form.address}
                onChange={(e) => setForm({ ...form, address: e.target.value })}
              />
            </div>
            <div>
              <label>Cuisines (comma-separated)</label>
              <input
                value={form.cuisineTags}
                onChange={(e) => setForm({ ...form, cuisineTags: e.target.value })}
              />
            </div>
            <div>
              <label>Approx. Meal Price / Person (INR)</label>
              <input
                type="number"
                min="0"
                value={form.avgPricePerPersonInr}
                onChange={(e) =>
                  setForm({ ...form, avgPricePerPersonInr: e.target.value })
                }
              />
            </div>
            <div>
              <label>Opening Hours</label>
              <input
                value={form.openingHours}
                onChange={(e) => setForm({ ...form, openingHours: e.target.value })}
              />
            </div>
          </div>
          <div className="grid" style={{ marginTop: 12 }}>
            <div>
              <label>Image URL or Upload</label>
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
            <div className="row" style={{ alignItems: 'center', paddingTop: 18 }}>
              <label style={{ display: 'flex', alignItems: 'center', gap: 6 }}>
                <input
                  type="checkbox"
                  style={{ width: 'auto' }}
                  checked={form.isBudgetFriendly}
                  onChange={(e) =>
                    setForm({ ...form, isBudgetFriendly: e.target.checked })
                  }
                />
                Budget-friendly
              </label>
              <label style={{ display: 'flex', alignItems: 'center', gap: 6 }}>
                <input
                  type="checkbox"
                  style={{ width: 'auto' }}
                  checked={form.isFamilyFriendly}
                  onChange={(e) =>
                    setForm({ ...form, isFamilyFriendly: e.target.checked })
                  }
                />
                Family Restaurant
              </label>
            </div>
          </div>
          <div className="row" style={{ marginTop: 14 }}>
            <button type="submit" className="btn btn-primary">
              {form.id ? 'Save Changes' : 'Create Restaurant'}
            </button>
          </div>
        </form>
      )}

      <div className="card" style={{ overflowX: 'auto' }}>
        <table>
          <thead>
            <tr>
              <th>Photo</th>
              <th>Restaurant & Address</th>
              <th>Food & Cuisines</th>
              <th>Approx. Price</th>
              <th>Status</th>
              <th>Actions</th>
            </tr>
          </thead>
          <tbody>
            {filtered.map((r) => (
              <tr key={r.id}>
                <td>
                  {r.primaryImageUrl ? (
                    <img className="thumb" src={r.primaryImageUrl} alt={r.name} />
                  ) : (
                    <div className="thumb" />
                  )}
                </td>
                <td>
                  <strong>{r.name}</strong>
                  <div style={{ fontSize: 12, color: '#516584' }}>{r.address}</div>
                  {r.openingHours && (
                    <div style={{ fontSize: 11.5, color: '#1668e3' }}>
                      {r.openingHours}
                    </div>
                  )}
                </td>
                <td>
                  <div style={{ fontWeight: 700, fontSize: 12 }}>{r.foodType}</div>
                  {(r.cuisineTags || []).map((c) => (
                    <span key={c} className="pill">
                      {c}
                    </span>
                  ))}
                </td>
                <td>
                  {r.avgPricePerPersonInr != null
                    ? `₹${r.avgPricePerPersonInr}/person`
                    : 'Unavailable'}
                </td>
                <td>
                  <span className={`badge ${r.isActive ? 'badge-on' : 'badge-off'}`}>
                    {r.isActive ? 'Active' : 'Disabled'}
                  </span>
                </td>
                <td>
                  <div className="row" style={{ gap: 6 }}>
                    <button
                      className="btn btn-outline"
                      onClick={() => startEdit(r)}
                    >
                      Edit
                    </button>
                    <button
                      className={`btn ${r.isActive ? 'btn-outline' : 'btn-success'}`}
                      onClick={() => handleToggle(r)}
                    >
                      {r.isActive ? 'Disable' : 'Enable'}
                    </button>
                    <button
                      className="btn btn-danger"
                      onClick={() => handleDelete(r.id)}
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
