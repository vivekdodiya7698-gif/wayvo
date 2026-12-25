import React, { useEffect, useState } from 'react';
import { apiFetch } from '../api.js';

function fileToBase64(file) {
  return new Promise((resolve, reject) => {
    const reader = new FileReader();
    reader.onload = () => resolve(String(reader.result));
    reader.onerror = () => reject(new Error('Could not read selected image file'));
    reader.readAsDataURL(file);
  });
}

export default function DestinationsPage({ destinations }) {
  const [selectedId, setSelectedId] = useState(
    destinations[0]?.id ? String(destinations[0].id) : '',
  );
  const [photos, setPhotos] = useState([]);
  const [imageUrl, setImageUrl] = useState('');
  const [caption, setCaption] = useState('');
  const [attribution, setAttribution] = useState('Admin Verified Photo');
  const [isPrimary, setIsPrimary] = useState(false);
  const [pendingFile, setPendingFile] = useState(null);
  const [previewDataUrl, setPreviewDataUrl] = useState('');
  const [saving, setSaving] = useState(false);
  const [msg, setMsg] = useState('');
  const [msgType, setMsgType] = useState('info');

  // Inline caption / attribution editor
  const [editingPhoto, setEditingPhoto] = useState(null);
  const [editCaption, setEditCaption] = useState('');
  const [editAttribution, setEditAttribution] = useState('');
  const [editReplaceUrl, setEditReplaceUrl] = useState('');
  const [editReplaceFile, setEditReplaceFile] = useState(null);

  function notify(text, type = 'info') {
    setMsg(text);
    setMsgType(type);
  }

  useEffect(() => {
    if (!selectedId && destinations.length > 0) {
      setSelectedId(String(destinations[0].id));
    }
  }, [destinations, selectedId]);

  async function loadPhotos(destId) {
    if (!destId) return;
    try {
      const data = await apiFetch(`/destinations/${destId}/photos`);
      setPhotos(data?.photos || []);
    } catch (e) {
      notify(e.message, 'error');
    }
  }

  useEffect(() => {
    loadPhotos(selectedId);
    setEditingPhoto(null);
    setPendingFile(null);
    setPreviewDataUrl('');
  }, [selectedId]);

  async function handleFileSelect(e) {
    const file = e.target.files?.[0];
    if (!file) return;
    const allowed = ['image/jpeg', 'image/jpg', 'image/png', 'image/webp'];
    if (!allowed.includes(file.type.toLowerCase())) {
      notify('Only JPEG, PNG, and WebP images are supported.', 'error');
      return;
    }
    if (file.size > 5 * 1024 * 1024) {
      notify('Image size must be 5 MB or smaller.', 'error');
      return;
    }
    try {
      const dataUrl = await fileToBase64(file);
      setPendingFile(file);
      setPreviewDataUrl(dataUrl);
      setImageUrl('');
      notify(`Preview ready: ${file.name} (${Math.round(file.size / 1024)} KB)`, 'info');
    } catch (err) {
      notify(err.message, 'error');
    }
  }

  async function handlePublish(e) {
    e.preventDefault();
    if (!selectedId) return;
    if (!pendingFile && !imageUrl.trim()) {
      notify('Select an image file or paste a verified image URL first.', 'error');
      return;
    }

    setSaving(true);
    try {
      const body = pendingFile
        ? {
            imageBase64: previewDataUrl,
            mimeType: pendingFile.type || 'image/jpeg',
            caption: caption.trim() || undefined,
            imageAttribution: attribution.trim() || 'Admin Verified Upload',
            isPrimary,
            imageSource: 'admin_upload',
          }
        : {
            imageUrl: imageUrl.trim(),
            caption: caption.trim() || undefined,
            imageAttribution: attribution.trim() || 'Admin Verified Upload',
            isPrimary,
            imageSource: 'admin_upload',
          };

      await apiFetch(`/destinations/${selectedId}/photos`, {
        method: 'POST',
        body,
      });

      setPendingFile(null);
      setPreviewDataUrl('');
      setImageUrl('');
      setCaption('');
      setIsPrimary(false);
      notify('Destination photograph published and stored in MySQL.', 'success');
      await loadPhotos(selectedId);
    } catch (err) {
      notify(err.message, 'error');
    } finally {
      setSaving(false);
    }
  }

  async function handleSetCover(photo) {
    try {
      await apiFetch(`/destinations/${selectedId}/photos/${photo.id}`, {
        method: 'PUT',
        body: { isPrimary: true },
      });
      notify(`Set "${photo.caption || 'Selected photo'}" as main cover photograph.`, 'success');
      await loadPhotos(selectedId);
    } catch (err) {
      notify(err.message, 'error');
    }
  }

  async function handleMove(index, direction) {
    const next = [...photos];
    const target = index + direction;
    if (target < 0 || target >= next.length) return;
    const [item] = next.splice(index, 1);
    next.splice(target, 0, item);
    setPhotos(next);
    try {
      const res = await apiFetch(`/destinations/${selectedId}/photos/reorder`, {
        method: 'POST',
        body: { orderedIds: next.map((p) => p.id) },
      });
      if (Array.isArray(res?.photos)) setPhotos(res.photos);
      notify('Gallery order updated.', 'success');
    } catch (err) {
      notify(err.message, 'error');
      await loadPhotos(selectedId);
    }
  }

  function openEdit(photo) {
    setEditingPhoto(photo);
    setEditCaption(photo.caption || '');
    setEditAttribution(photo.imageAttribution || photo.attribution || '');
    setEditReplaceUrl('');
    setEditReplaceFile(null);
  }

  async function handleSaveEdit(e) {
    e.preventDefault();
    if (!editingPhoto) return;
    setSaving(true);
    try {
      const body = {
        caption: editCaption.trim(),
        imageAttribution: editAttribution.trim(),
      };
      if (editReplaceFile) {
        body.imageBase64 = await fileToBase64(editReplaceFile);
        body.mimeType = editReplaceFile.type || 'image/jpeg';
      } else if (editReplaceUrl.trim()) {
        body.imageUrl = editReplaceUrl.trim();
      }
      await apiFetch(`/destinations/${selectedId}/photos/${editingPhoto.id}`, {
        method: 'PUT',
        body,
      });
      setEditingPhoto(null);
      notify('Image details updated.', 'success');
      await loadPhotos(selectedId);
    } catch (err) {
      notify(err.message, 'error');
    } finally {
      setSaving(false);
    }
  }

  async function handleDelete(photoId) {
    if (!window.confirm('Remove this photograph from the destination gallery?')) return;
    try {
      await apiFetch(`/destinations/${selectedId}/photos/${photoId}`, {
        method: 'DELETE',
      });
      notify('Photograph removed.', 'info');
      await loadPhotos(selectedId);
    } catch (err) {
      notify(err.message, 'error');
    }
  }

  const activeDest = destinations.find((d) => String(d.id) === String(selectedId));

  return (
    <div>
      <div className="row" style={{ justifyContent: 'space-between', marginBottom: 16 }}>
        <div>
          <h2 style={{ margin: 0 }}>
            Destination Image Management ({photos.length})
          </h2>
          {activeDest && (
            <div style={{ fontSize: 12.5, color: '#516584' }}>
              Managing verified photographs for <strong>{activeDest.name}</strong> (ID #{activeDest.id})
            </div>
          )}
        </div>
        <select
          style={{ width: 320 }}
          value={selectedId}
          onChange={(e) => setSelectedId(e.target.value)}
        >
          {destinations.map((d) => (
            <option key={d.id} value={d.id}>
              {d.name} ({d.city || d.district || ''})
            </option>
          ))}
        </select>
      </div>

      {msg && (
        <div
          className="card"
          style={{
            padding: 12,
            background:
              msgType === 'error'
                ? '#fee2e2'
                : msgType === 'success'
                  ? '#dcfce7'
                  : '#e8f1fd',
            color:
              msgType === 'error'
                ? '#991b1b'
                : msgType === 'success'
                  ? '#166534'
                  : '#1e3a8a',
            fontWeight: 600,
          }}
        >
          {msg}
        </div>
      )}

      {/* Upload / Preview Form */}
      <form className="card" onSubmit={handlePublish}>
        <h3 style={{ marginTop: 0 }}>Upload & Preview New Destination Photograph</h3>
        <div className="grid">
          <div>
            <label>Upload From Device (JPEG / PNG / WebP, max 5 MB)</label>
            <input
              type="file"
              accept="image/png,image/jpeg,image/webp"
              onChange={handleFileSelect}
            />
          </div>
          <div>
            <label>Or Verified Image URL</label>
            <input
              placeholder="/uploads/destinations/... or https://..."
              value={imageUrl}
              onChange={(e) => {
                setImageUrl(e.target.value);
                if (e.target.value.trim()) {
                  setPendingFile(null);
                  setPreviewDataUrl(e.target.value.trim());
                }
              }}
            />
          </div>
          <div>
            <label>Caption / Description</label>
            <input
              placeholder="e.g. Asiatic Lion — Gir National Park"
              value={caption}
              onChange={(e) => setCaption(e.target.value)}
            />
          </div>
          <div>
            <label>Attribution / Source</label>
            <input
              value={attribution}
              onChange={(e) => setAttribution(e.target.value)}
            />
          </div>
        </div>

        {previewDataUrl && (
          <div style={{ marginTop: 12, display: 'flex', gap: 14, alignItems: 'center', flexWrap: 'wrap' }}>
            <img
              src={previewDataUrl}
              alt="Preview before publishing"
              style={{
                maxHeight: 160,
                maxWidth: 260,
                objectFit: 'contain',
                borderRadius: 10,
                border: '1px solid #cbd5e1',
                background: '#f8fafc',
              }}
            />
            <div style={{ fontSize: 12.5, color: '#475569' }}>
              <div><strong>Preview before publishing</strong></div>
              <div>Destination: {activeDest?.name || `#${selectedId}`}</div>
              <div>Caption: {caption || '(Destination name default)'}</div>
              <button
                type="button"
                className="btn btn-outline"
                style={{ marginTop: 8 }}
                onClick={() => {
                  setPendingFile(null);
                  setPreviewDataUrl('');
                  setImageUrl('');
                }}
              >
                Clear Preview
              </button>
            </div>
          </div>
        )}

        <div className="row" style={{ alignItems: 'center', marginTop: 14 }}>
          <label style={{ display: 'flex', alignItems: 'center', gap: 6 }}>
            <input
              type="checkbox"
              style={{ width: 'auto' }}
              checked={isPrimary}
              onChange={(e) => setIsPrimary(e.target.checked)}
            />
            Set as Cover Photograph
          </label>
          <button type="submit" className="btn btn-primary" disabled={saving}>
            {saving ? 'Publishing...' : 'Publish Photograph'}
          </button>
        </div>
      </form>

      {/* Edit / Replace Modal Card */}
      {editingPhoto && (
        <form className="card" onSubmit={handleSaveEdit} style={{ borderLeft: '4px solid #1668e3' }}>
          <div className="row" style={{ justifyContent: 'space-between', marginBottom: 10 }}>
            <h3 style={{ margin: 0 }}>Edit / Replace Photo #{editingPhoto.id}</h3>
            <button
              type="button"
              className="btn btn-outline"
              onClick={() => setEditingPhoto(null)}
            >
              Cancel
            </button>
          </div>
          <div className="grid">
            <div>
              <label>Caption / Description</label>
              <input
                value={editCaption}
                onChange={(e) => setEditCaption(e.target.value)}
              />
            </div>
            <div>
              <label>Attribution / Source</label>
              <input
                value={editAttribution}
                onChange={(e) => setEditAttribution(e.target.value)}
              />
            </div>
            <div>
              <label>Replace File (Optional)</label>
              <input
                type="file"
                accept="image/png,image/jpeg,image/webp"
                onChange={(e) => setEditReplaceFile(e.target.files?.[0] || null)}
              />
            </div>
            <div>
              <label>Or Replace With URL (Optional)</label>
              <input
                placeholder="Leave blank to keep existing photo"
                value={editReplaceUrl}
                onChange={(e) => setEditReplaceUrl(e.target.value)}
              />
            </div>
          </div>
          <button type="submit" className="btn btn-primary" style={{ marginTop: 12 }} disabled={saving}>
            {saving ? 'Saving...' : 'Save Changes'}
          </button>
        </form>
      )}

      {/* Gallery Grid */}
      <div className="card">
        <div className="grid">
          {photos.length === 0 ? (
            <div style={{ color: '#516584' }}>
              No curated images uploaded yet for this destination.
            </div>
          ) : (
            photos.map((p, idx) => (
              <div
                key={p.id}
                style={{
                  border: p.isPrimary ? '2px solid #1668e3' : '1px solid #dde6f3',
                  borderRadius: 12,
                  padding: 10,
                  display: 'flex',
                  flexDirection: 'column',
                  gap: 6,
                }}
              >
                <div
                  style={{
                    width: '100%',
                    height: 170,
                    background: '#f1f5f9',
                    borderRadius: 8,
                    display: 'flex',
                    alignItems: 'center',
                    justifyContent: 'center',
                    overflow: 'hidden',
                  }}
                >
                  <img
                    src={p.imageUrl || p.photoUrl}
                    alt={p.caption || activeDest?.name || 'Destination'}
                    style={{
                      maxWidth: '100%',
                      maxHeight: '100%',
                      objectFit: 'contain',
                    }}
                  />
                </div>
                <div style={{ fontSize: 12.5, fontWeight: 700 }}>
                  {p.caption || activeDest?.name || 'Untitled'}
                </div>
                <div style={{ fontSize: 11.5, color: '#516584' }}>
                  <strong>{p.isPrimary ? 'Cover Photo' : `Gallery #${idx + 1}`}</strong> ·{' '}
                  {p.imageSource || p.source} · {p.imageAttribution || p.attribution || 'Verified'}
                </div>
                <div className="row" style={{ flexWrap: 'wrap', gap: 6, marginTop: 'auto' }}>
                  {!p.isPrimary && (
                    <button
                      type="button"
                      className="btn btn-primary"
                      style={{ padding: '5px 9px', fontSize: 11.5 }}
                      onClick={() => handleSetCover(p)}
                    >
                      Set Cover
                    </button>
                  )}
                  <button
                    type="button"
                    className="btn btn-outline"
                    style={{ padding: '5px 9px', fontSize: 11.5 }}
                    onClick={() => openEdit(p)}
                  >
                    Edit / Replace
                  </button>
                  <button
                    type="button"
                    className="btn btn-outline"
                    disabled={idx === 0}
                    style={{ padding: '5px 8px', fontSize: 11.5 }}
                    onClick={() => handleMove(idx, -1)}
                  >
                    ←
                  </button>
                  <button
                    type="button"
                    className="btn btn-outline"
                    disabled={idx === photos.length - 1}
                    style={{ padding: '5px 8px', fontSize: 11.5 }}
                    onClick={() => handleMove(idx, 1)}
                  >
                    →
                  </button>
                  <button
                    type="button"
                    className="btn btn-danger"
                    style={{ padding: '5px 9px', fontSize: 11.5 }}
                    onClick={() => handleDelete(p.id)}
                  >
                    Delete
                  </button>
                </div>
              </div>
            ))
          )}
        </div>
      </div>
    </div>
  );
}
