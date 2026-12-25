import React, { useEffect, useState } from 'react';
import { apiFetch } from '../services/api';
import { SectionHeader, StatusPill } from '../components/AdminUI';

export default function CmsSupportHealthPage({
  mode,
  onToast,
}: {
  mode: 'cms' | 'notifications' | 'support' | 'audit' | 'health' | 'admins';
  onToast: (type: 'success' | 'error' | 'info', msg: string) => void;
}) {
  const [cms, setCms] = useState<{ banners: any[]; pages: any[] }>({ banners: [], pages: [] });
  const [notifications, setNotifications] = useState<any[]>([]);
  const [tickets, setTickets] = useState<any[]>([]);
  const [auditLogs, setAuditLogs] = useState<any[]>([]);
  const [health, setHealth] = useState<any>(null);
  const [admins, setAdmins] = useState<any[]>([]);

  const [bannerForm, setBannerForm] = useState({ title: '', subtitle: '', actionTarget: '/explore' });
  const [pageForm, setPageForm] = useState({
    contentKey: 'travel_tips',
    contentType: 'tip',
    title: '',
    body: '',
  });
  const [notifForm, setNotifForm] = useState({
    title: '',
    body: '',
    type: 'announcement',
    targetGroup: 'all_users',
  });
  const [adminForm, setAdminForm] = useState({
    name: '',
    email: '',
    username: '',
    password: '',
    adminRole: 'content_admin',
    isActive: true,
    permissions: [
      'dashboard',
      'destinations',
      'images',
      'hotels',
      'restaurants',
      'cms',
      'notifications',
    ] as string[],
    confirmPassword: '',
  });
  const [permMeta, setPermMeta] = useState<{
    allPermissions: string[];
    roleDefaults: Record<string, string[]>;
  }>({ allPermissions: [], roleDefaults: {} });
  const [replyByTicket, setReplyByTicket] = useState<Record<number, string>>({});

  async function load() {
    try {
      if (mode === 'cms') setCms(await apiFetch('/admin/content'));
      else if (mode === 'notifications') setNotifications(await apiFetch('/admin/notifications'));
      else if (mode === 'support') setTickets(await apiFetch('/admin/support'));
      else if (mode === 'audit') setAuditLogs(await apiFetch('/admin/audit-logs'));
      else if (mode === 'health') setHealth(await apiFetch('/admin/system-health'));
      else if (mode === 'admins') {
        const [list, meta] = await Promise.all([
          apiFetch<any[]>('/admin/admins'),
          apiFetch<any>('/admin/permissions-meta'),
        ]);
        setAdmins(list);
        setPermMeta(meta);
      }
    } catch (err: any) {
      onToast('error', err.message);
    }
  }

  useEffect(() => {
    load();
  }, [mode]);

  if (mode === 'cms') {
    return (
      <div>
        <SectionHeader
          title="Content Management System (CMS)"
          subtitle="Manage Home banners, travel tips, FAQ, policies, and announcements"
        />
        <div className="grid grid-cols-1 lg:grid-cols-2 gap-4 mb-4">
          <form
            className="card !mb-0"
            onSubmit={async (e) => {
              e.preventDefault();
              await apiFetch('/admin/content/banners', { method: 'POST', body: bannerForm });
              onToast('success', 'Banner published to mobile Home');
              setBannerForm({ title: '', subtitle: '', actionTarget: '/explore' });
              load();
            }}
          >
            <h3 className="text-sm font-bold mb-3">Add Home Banner</h3>
            <div className="space-y-2">
              <input
                required
                placeholder="Banner Title"
                value={bannerForm.title}
                onChange={(e) => setBannerForm({ ...bannerForm, title: e.target.value })}
              />
              <input
                placeholder="Subtitle"
                value={bannerForm.subtitle}
                onChange={(e) => setBannerForm({ ...bannerForm, subtitle: e.target.value })}
              />
              <input
                placeholder="Route Target (/explore, /plan)"
                value={bannerForm.actionTarget}
                onChange={(e) => setBannerForm({ ...bannerForm, actionTarget: e.target.value })}
              />
              <button className="btn btn-primary" type="submit">
                Publish Banner
              </button>
            </div>
          </form>

          <form
            className="card !mb-0"
            onSubmit={async (e) => {
              e.preventDefault();
              await apiFetch('/admin/content/pages', { method: 'PUT', body: pageForm });
              onToast('success', 'CMS content saved');
              setPageForm({ ...pageForm, title: '', body: '' });
              load();
            }}
          >
            <h3 className="text-sm font-bold mb-3">Edit CMS Page / Travel Tip</h3>
            <div className="space-y-2">
              <div className="flex gap-2">
                <select
                  value={pageForm.contentKey}
                  onChange={(e) => setPageForm({ ...pageForm, contentKey: e.target.value })}
                >
                  <option value="travel_tips">Travel Tips</option>
                  <option value="about">About Page</option>
                  <option value="help_faq">Help & FAQ</option>
                  <option value="terms">Terms & Conditions</option>
                  <option value="privacy">Privacy Policy</option>
                  <option value="safety_info">Safety Info</option>
                </select>
                <input
                  required
                  placeholder="Title"
                  value={pageForm.title}
                  onChange={(e) => setPageForm({ ...pageForm, title: e.target.value })}
                />
              </div>
              <textarea
                required
                rows={3}
                placeholder="Content body..."
                value={pageForm.body}
                onChange={(e) => setPageForm({ ...pageForm, body: e.target.value })}
              />
              <button className="btn btn-primary" type="submit">
                Save Content
              </button>
            </div>
          </form>
        </div>

        <div className="card">
          <h3 className="text-sm font-bold mb-2">Active Banners ({cms.banners.length})</h3>
          <table>
            <thead>
              <tr>
                <th>Title</th>
                <th>Subtitle</th>
                <th>Action</th>
              </tr>
            </thead>
            <tbody>
              {cms.banners.map((b) => (
                <tr key={b.id}>
                  <td className="font-bold">{b.title}</td>
                  <td>{b.subtitle}</td>
                  <td>
                    <button
                      className="btn btn-danger"
                      onClick={async () => {
                        await apiFetch(`/admin/content/banners/${b.id}`, { method: 'DELETE' });
                        load();
                      }}
                    >
                      Delete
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

  if (mode === 'notifications') {
    return (
      <div>
        <SectionHeader
          title="Notifications & Announcements"
          subtitle="Broadcast announcements, weather advisories, and maintenance notices to travellers"
        />
        <form
          className="card"
          onSubmit={async (e) => {
            e.preventDefault();
            await apiFetch('/admin/notifications', { method: 'POST', body: notifForm });
            onToast('success', 'Notification sent to eligible users');
            setNotifForm({ ...notifForm, title: '', body: '' });
            load();
          }}
        >
          <div className="grid mb-3">
            <div>
              <label>Title</label>
              <input
                required
                value={notifForm.title}
                onChange={(e) => setNotifForm({ ...notifForm, title: e.target.value })}
              />
            </div>
            <div>
              <label>Type</label>
              <select
                value={notifForm.type}
                onChange={(e) => setNotifForm({ ...notifForm, type: e.target.value })}
              >
                <option value="announcement">Announcement</option>
                <option value="weather_alert">Weather Alert</option>
                <option value="travel_alert">Travel Alert</option>
                <option value="maintenance">Maintenance</option>
                <option value="app_update">App Update</option>
              </select>
            </div>
            <div>
              <label>Target Group</label>
              <select
                value={notifForm.targetGroup}
                onChange={(e) => setNotifForm({ ...notifForm, targetGroup: e.target.value })}
              >
                <option value="all_users">All Opted-in Users</option>
                <option value="active_trip_users">Active Trip Travellers</option>
              </select>
            </div>
          </div>
          <label>Message Body</label>
          <textarea
            required
            rows={2}
            value={notifForm.body}
            onChange={(e) => setNotifForm({ ...notifForm, body: e.target.value })}
          />
          <button type="submit" className="btn btn-primary mt-3">
            Send Notification
          </button>
        </form>

        <div className="card">
          <table>
            <thead>
              <tr>
                <th>Title & Message</th>
                <th>Type</th>
                <th>Status</th>
              </tr>
            </thead>
            <tbody>
              {notifications.map((n) => (
                <tr key={n.id}>
                  <td>
                    <div className="font-bold">{n.title}</div>
                    <div className="text-xs text-slate-500">{n.body}</div>
                  </td>
                  <td>
                    <span className="pill">{n.type}</span>
                  </td>
                  <td>
                    <StatusPill ok={n.status === 'sent'} label={n.status} />
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      </div>
    );
  }

  if (mode === 'support') {
    return (
      <div>
        <SectionHeader
          title="Support & Feedback Tickets"
          subtitle="Manage user bug reports, trip assistance requests, and status transitions"
        />
        <div className="card">
          {tickets.length === 0 ? (
            <p className="text-sm text-slate-500">No support tickets submitted yet.</p>
          ) : (
            <table>
              <thead>
                <tr>
                  <th>Ticket</th>
                  <th>Status</th>
                  <th>Reply / Update</th>
                </tr>
              </thead>
              <tbody>
                {tickets.map((t) => (
                  <tr key={t.id}>
                    <td>
                      <div className="font-bold">
                        #{t.id} {t.subject}
                      </div>
                      <div className="text-xs text-slate-500">
                        {t.user_email || 'Guest'} · {t.category}
                      </div>
                      <div className="text-xs mt-1">{t.latest_message}</div>
                    </td>
                    <td>
                      <select
                        style={{ width: 140 }}
                        value={t.status}
                        onChange={async (e) => {
                          await apiFetch(`/admin/support/${t.id}`, {
                            method: 'PATCH',
                            body: { status: e.target.value },
                          });
                          onToast('success', `Ticket #${t.id} status updated`);
                          load();
                        }}
                      >
                        <option value="open">Open</option>
                        <option value="in_progress">In Progress</option>
                        <option value="resolved">Resolved</option>
                        <option value="closed">Closed</option>
                      </select>
                    </td>
                    <td>
                      <div className="flex gap-2">
                        <input
                          placeholder="Reply or internal note..."
                          value={replyByTicket[t.id] || ''}
                          onChange={(e) =>
                            setReplyByTicket({ ...replyByTicket, [t.id]: e.target.value })
                          }
                        />
                        <button
                          className="btn btn-primary"
                          onClick={async () => {
                            const msg = replyByTicket[t.id];
                            if (!msg?.trim()) return;
                            await apiFetch(`/admin/support/${t.id}`, {
                              method: 'PATCH',
                              body: { replyMessage: msg },
                            });
                            setReplyByTicket({ ...replyByTicket, [t.id]: '' });
                            onToast('success', 'Reply saved');
                            load();
                          }}
                        >
                          Send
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

  if (mode === 'audit') {
    return (
      <div>
        <SectionHeader
          title="Admin Audit Logs"
          subtitle="Tracks admin logins, logouts, sessions, device info, role/permission modifications, and record updates"
        />
        <div className="card">
          <table>
            <thead>
              <tr>
                <th>Time</th>
                <th>Admin & Role</th>
                <th>Action</th>
                <th>Session & Device</th>
                <th>Entity</th>
              </tr>
            </thead>
            <tbody>
              {auditLogs.map((l) => (
                <tr key={l.id}>
                  <td className="text-xs text-slate-500">
                    {new Date(l.created_at).toLocaleString()}
                  </td>
                  <td>
                    <div className="font-bold">
                      #{l.admin_user_id || '?'} {l.admin_name || 'System'}
                    </div>
                    <div className="text-xs text-slate-500">{l.admin_role}</div>
                  </td>
                  <td>
                    <span className="pill">{l.action}</span>
                  </td>
                  <td className="text-xs text-slate-500">
                    <div>{l.device_info || 'Admin Console'}</div>
                    {l.session_id && (
                      <div className="font-mono">{String(l.session_id).slice(0, 8)}</div>
                    )}
                  </td>
                  <td className="text-xs">
                    {l.entity_type} {l.entity_id ? `#${l.entity_id}` : ''}
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      </div>
    );
  }

  if (mode === 'health') {
    return (
      <div>
        <SectionHeader
          title="System Health"
          subtitle="Live connectivity across Express backend, MySQL database, storage uploads, and external API providers"
          actions={
            <button className="btn btn-outline" onClick={load}>
              Re-check Health
            </button>
          }
        />
        {health && (
          <>
            <div className="grid mb-4">
              <div className="card !mb-0">
                <div className="text-xs font-bold text-slate-500">BACKEND API</div>
                <div className="mt-1">
                  <StatusPill ok={health.backendStatus === 'healthy'} label={health.backendStatus} />
                </div>
                <div className="text-xs mt-1">Uptime: {health.uptimeSeconds}s</div>
              </div>
              <div className="card !mb-0">
                <div className="text-xs font-bold text-slate-500">MYSQL DATABASE</div>
                <div className="mt-1">
                  <StatusPill ok={health.database === 'connected'} label={health.database} />
                </div>
              </div>
              <div className="card !mb-0">
                <div className="text-xs font-bold text-slate-500">UPLOAD STORAGE</div>
                <div className="mt-1">
                  <StatusPill ok={health.storageStatus === 'writable'} label={health.storageStatus} />
                </div>
              </div>
              <div className="card !mb-0">
                <div className="text-xs font-bold text-slate-500">JOBS & TELEMETRY</div>
                <div className="text-xs mt-1 font-semibold">{health.cronStatus}</div>
              </div>
            </div>

            <div className="card">
              <h3 className="text-sm font-bold mb-2">Provider Status Summary</h3>
              <table>
                <thead>
                  <tr>
                    <th>Provider</th>
                    <th>Active</th>
                    <th>Last Success</th>
                    <th>Last Error</th>
                  </tr>
                </thead>
                <tbody>
                  {(health.providers || []).map((p: any) => (
                    <tr key={p.provider_key}>
                      <td className="font-bold">{p.provider_name}</td>
                      <td>
                        <StatusPill ok={Boolean(p.is_active)} label={p.is_active ? 'Active' : 'Off'} />
                      </td>
                      <td className="text-xs text-slate-500">
                        {p.last_success_at ? new Date(p.last_success_at).toLocaleString() : 'Never'}
                      </td>
                      <td className="text-xs text-red-500">{p.last_error || 'None'}</td>
                    </tr>
                  ))}
                </tbody>
              </table>
            </div>
          </>
        )}
      </div>
    );
  }

  return (
    <div>
      <SectionHeader
        title="Multi-Admin Role & Permission Control (RBAC)"
        subtitle="Create or edit Super Admin, Content Admin, Support Admin, and API Admin accounts, customize module permissions, and revoke active sessions"
      />
      <form
        className="card"
        onSubmit={async (e) => {
          e.preventDefault();
          try {
            await apiFetch('/admin/auth/verify-password', {
              method: 'POST',
              body: { password: adminForm.confirmPassword },
            });
            await apiFetch('/admin/admins', {
              method: 'POST',
              body: {
                name: adminForm.name,
                email: adminForm.email,
                username: adminForm.username,
                password: adminForm.password,
                adminRole: adminForm.adminRole,
                isActive: adminForm.isActive,
                permissions: adminForm.permissions,
              },
            });
            onToast('success', 'Admin account & permissions updated cleanly');
            setAdminForm({
              name: '',
              email: '',
              username: '',
              password: '',
              adminRole: 'content_admin',
              isActive: true,
              permissions: permMeta.roleDefaults.content_admin || ['dashboard'],
              confirmPassword: '',
            });
            load();
          } catch (err: any) {
            onToast('error', err.message);
          }
        }}
      >
        <div className="grid mb-3">
          <div>
            <label>Name</label>
            <input
              required
              value={adminForm.name}
              onChange={(e) => setAdminForm({ ...adminForm, name: e.target.value })}
            />
          </div>
          <div>
            <label>Email</label>
            <input
              required
              type="email"
              value={adminForm.email}
              onChange={(e) => setAdminForm({ ...adminForm, email: e.target.value })}
            />
          </div>
          <div>
            <label>Username (unique)</label>
            <input
              placeholder="e.g. apiadmin"
              value={adminForm.username}
              onChange={(e) => setAdminForm({ ...adminForm, username: e.target.value })}
            />
          </div>
          <div>
            <label>Role</label>
            <select
              value={adminForm.adminRole}
              onChange={(e) => {
                const nextRole = e.target.value;
                setAdminForm({
                  ...adminForm,
                  adminRole: nextRole,
                  permissions: permMeta.roleDefaults[nextRole] || ['dashboard'],
                });
              }}
            >
              <option value="super_admin">Super Admin (Full System Access)</option>
              <option value="content_admin">Content Admin (Catalog & CMS)</option>
              <option value="support_admin">Support Admin (Users & Tickets)</option>
              <option value="api_admin">API Admin (Grant API permissions below)</option>
            </select>
          </div>
          <div>
            <label>Admin Password (required for new account / optional reset)</label>
            <input
              type="password"
              value={adminForm.password}
              onChange={(e) => setAdminForm({ ...adminForm, password: e.target.value })}
            />
          </div>
          <div>
            <label>Confirm YOUR Super Admin Password to Apply</label>
            <input
              required
              type="password"
              placeholder="Security confirmation"
              value={adminForm.confirmPassword}
              onChange={(e) =>
                setAdminForm({ ...adminForm, confirmPassword: e.target.value })
              }
            />
          </div>
        </div>

        {adminForm.adminRole !== 'super_admin' && permMeta.allPermissions.length > 0 && (
          <div className="mb-3 p-3 rounded-xl bg-slate-50 dark:bg-slate-900 border border-slate-200 dark:border-slate-700">
            <div className="text-xs font-bold mb-2">
              Explicit Module Permissions ({adminForm.permissions.length} granted)
            </div>
            <div className="flex flex-wrap gap-2">
              {permMeta.allPermissions.map((perm) => {
                const checked = adminForm.permissions.includes(perm);
                return (
                  <label
                    key={perm}
                    className="flex items-center gap-1.5 !mb-0 px-2.5 py-1 rounded-lg border border-slate-300 dark:border-slate-600 cursor-pointer text-xs"
                  >
                    <input
                      type="checkbox"
                      style={{ width: 14 }}
                      checked={checked}
                      onChange={(e) => {
                        const next = e.target.checked
                          ? [...adminForm.permissions, perm]
                          : adminForm.permissions.filter((p) => p !== perm);
                        setAdminForm({ ...adminForm, permissions: next });
                      }}
                    />
                    <span>{perm}</span>
                  </label>
                );
              })}
            </div>
          </div>
        )}

        <div className="row justify-between">
          <label className="flex items-center gap-2 !mb-0 cursor-pointer">
            <input
              type="checkbox"
              style={{ width: 16 }}
              checked={adminForm.isActive}
              onChange={(e) => setAdminForm({ ...adminForm, isActive: e.target.checked })}
            />
            Account Active
          </label>
          <button type="submit" className="btn btn-primary">
            Confirm Password & Save Admin
          </button>
        </div>
      </form>

      <div className="card">
        <table>
          <thead>
            <tr>
              <th>Admin</th>
              <th>Role & Granted Modules</th>
              <th>Active Sessions</th>
              <th>Actions</th>
            </tr>
          </thead>
          <tbody>
            {admins.map((a) => (
              <tr key={a.id}>
                <td>
                  <div className="font-bold">{a.name}</div>
                  <div className="text-xs text-slate-500">
                    {a.email} {a.username ? `(@${a.username})` : ''}
                  </div>
                  <div className="mt-1">
                    <StatusPill
                      ok={!a.is_blocked && a.is_active !== 0}
                      label={a.is_active === 0 ? 'Deactivated' : 'Active'}
                    />
                  </div>
                </td>
                <td>
                  <span className="pill">{a.admin_role}</span>
                  <div className="text-[11px] text-slate-500 mt-1 max-w-sm">
                    {a.admin_role === 'super_admin'
                      ? 'All modules'
                      : (a.permissions || []).join(', ')}
                  </div>
                </td>
                <td>
                  <span className="pill">{a.active_sessions || 0} active</span>
                </td>
                <td>
                  <div className="flex flex-wrap gap-1.5">
                    <button
                      type="button"
                      className="btn btn-outline"
                      onClick={() =>
                        setAdminForm({
                          name: a.name,
                          email: a.email,
                          username: a.username || '',
                          password: '',
                          adminRole: a.admin_role,
                          isActive: a.is_active !== 0,
                          permissions: a.permissions || ['dashboard'],
                          confirmPassword: '',
                        })
                      }
                    >
                      Edit Role/Perms
                    </button>
                    <button
                      type="button"
                      className="btn btn-danger"
                      onClick={async () => {
                        const pwd = window.prompt(
                          `Confirm YOUR password to revoke all active sessions for ${a.email}:`,
                        );
                        if (!pwd) return;
                        try {
                          await apiFetch('/admin/auth/verify-password', {
                            method: 'POST',
                            body: { password: pwd },
                          });
                          const res = await apiFetch<{ revokedCount: number }>(
                            `/admin/admins/${a.id}/revoke-sessions`,
                            { method: 'POST' },
                          );
                          onToast(
                            'info',
                            `Revoked ${res.revokedCount} active session(s) for ${a.name}`,
                          );
                          load();
                        } catch (err: any) {
                          onToast('error', err.message);
                        }
                      }}
                    >
                      Revoke Sessions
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
