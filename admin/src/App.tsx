import React, { useEffect, useMemo, useState } from 'react';
import {
  Activity,
  ArrowLeftRight,
  BarChart3,
  Bell,
  Building2,
  CloudSun,
  FlaskConical,
  DollarSign,
  FileText,
  Globe,
  HelpCircle,
  Image as ImageIcon,
  KeyRound,
  LayoutDashboard,
  ListChecks,
  LogOut,
  MapPin,
  Menu,
  Moon,
  Navigation,
  Settings,
  ShieldCheck,
  Sliders,
  Sun,
  UserCog,
  Users,
  UtensilsCrossed,
} from 'lucide-react';
import { BrowserRouter, NavLink, Navigate, Route, Routes } from 'react-router-dom';
import {
  AdminUser,
  apiFetch,
  getKnownAdmins,
  getRefreshToken,
  getToken,
  KnownAdminSummary,
  rememberKnownAdmin,
  setSessionTokens,
} from './services/api';
import { ToastItem, ToastStack } from './components/AdminUI';
import DashboardPage from './pages/DashboardPage';
import { TripsAdminPage, UsersPage } from './pages/UsersTripsPage';
import DestinationsManagerPage from './pages/DestinationsManagerPage';
import ApiManagementPage from './pages/ApiManagementPage';
import ConfigControlPage from './pages/ConfigControlPage';
import WeatherTestingPage from './pages/WeatherTestingPage';
import CmsSupportHealthPage from './pages/CmsSupportHealthPage';
import HotelsPage from './pages/HotelsPage.jsx';
import RestaurantsPage from './pages/RestaurantsPage.jsx';
import DestinationsPage from './pages/DestinationsPage.jsx';

interface NavItem {
  to: string;
  label: string;
  permKey: string;
  icon: React.ReactNode;
}

const NAV_ITEMS: NavItem[] = [
  { to: '/', label: 'Dashboard', permKey: 'dashboard', icon: <LayoutDashboard size={16} /> },
  { to: '/users', label: 'Users', permKey: 'users', icon: <Users size={16} /> },
  { to: '/destinations', label: 'Destinations', permKey: 'destinations', icon: <MapPin size={16} /> },
  { to: '/images', label: 'Location Images', permKey: 'images', icon: <ImageIcon size={16} /> },
  { to: '/hotels', label: 'Hotels', permKey: 'hotels', icon: <Building2 size={16} /> },
  { to: '/restaurants', label: 'Restaurants', permKey: 'restaurants', icon: <UtensilsCrossed size={16} /> },
  { to: '/trips', label: 'Trips', permKey: 'trips', icon: <Navigation size={16} /> },
  { to: '/weather', label: 'Weather', permKey: 'weather', icon: <CloudSun size={16} /> },
  { to: '/weather-testing', label: 'Weather Testing', permKey: 'weather|api_providers', icon: <FlaskConical size={16} /> },
  { to: '/maps', label: 'Map Settings', permKey: 'maps', icon: <Globe size={16} /> },
  { to: '/api-management', label: 'API Management', permKey: 'api_providers', icon: <KeyRound size={16} /> },
  { to: '/api-usage', label: 'API Usage & Analytics', permKey: 'api_usage', icon: <BarChart3 size={16} /> },
  { to: '/api-logs', label: 'API Request Logs', permKey: 'api_logs', icon: <ListChecks size={16} /> },
  { to: '/api-costs', label: 'API Cost Management', permKey: 'api_costs', icon: <DollarSign size={16} /> },
  { to: '/cms', label: 'CMS', permKey: 'cms', icon: <FileText size={16} /> },
  { to: '/notifications', label: 'Notifications', permKey: 'notifications', icon: <Bell size={16} /> },
  { to: '/features', label: 'Feature Control', permKey: 'features', icon: <Sliders size={16} /> },
  { to: '/settings', label: 'App Settings', permKey: 'settings', icon: <Settings size={16} /> },
  { to: '/support', label: 'Support', permKey: 'support', icon: <HelpCircle size={16} /> },
  { to: '/audit-logs', label: 'Audit Logs', permKey: 'audit_logs', icon: <ShieldCheck size={16} /> },
  { to: '/system-health', label: 'System Health', permKey: 'system_health', icon: <Activity size={16} /> },
  { to: '/admins', label: 'Admin Management', permKey: 'admins', icon: <UserCog size={16} /> },
];

export default function App() {
  const [token, setTokenState] = useState(getToken());
  const [user, setUser] = useState<AdminUser | null>(null);
  const [destinations, setDestinations] = useState<any[]>([]);
  const [identifier, setIdentifier] = useState('');
  const [password, setPassword] = useState('');
  const [loginError, setLoginError] = useState('');
  const [dark, setDark] = useState(() => localStorage.getItem('tm_admin_dark') === '1');
  const [sidebarOpen, setSidebarOpen] = useState(false);
  const [navFilter, setNavFilter] = useState('');
  const [toasts, setToasts] = useState<ToastItem[]>([]);

  // Account Switcher Modal (requires password confirmation, never shares credentials)
  const [switchOpen, setSwitchOpen] = useState(false);
  const [knownAdmins, setKnownAdmins] = useState<KnownAdminSummary[]>(() => getKnownAdmins());
  const [switchTarget, setSwitchTarget] = useState('');
  const [switchPassword, setSwitchPassword] = useState('');
  const [switchError, setSwitchError] = useState('');

  const toastTimestampsRef = React.useRef<Map<string, number>>(new Map());

  function pushToast(type: 'success' | 'error' | 'info', message: string) {
    const cleanMsg = String(message || 'Something went wrong').trim();
    const dedupeKey = `${type}:${cleanMsg}`;
    const now = Date.now();
    const lastSeen = toastTimestampsRef.current.get(dedupeKey) || 0;
    // Prevent spamming identical error toasts (e.g. rate-limit / offline bursts).
    if (now - lastSeen < 4000) return;
    toastTimestampsRef.current.set(dedupeKey, now);

    const id = now + Math.floor(Math.random() * 1000);
    setToasts((prev) => {
      const withoutDup = prev.filter(
        (t) => !(t.type === type && t.message === cleanMsg),
      );
      return [...withoutDup, { id, type, message: cleanMsg }].slice(-4);
    });
    setTimeout(() => {
      setToasts((prev) => prev.filter((t) => t.id !== id));
    }, 4500);
  }

  useEffect(() => {
    document.documentElement.classList.toggle('dark', dark);
    localStorage.setItem('tm_admin_dark', dark ? '1' : '0');
  }, [dark]);

  useEffect(() => {
    const onUnauth = () => {
      setSessionTokens('', '');
      setTokenState('');
      setUser(null);
      setDestinations([]);
    };
    window.addEventListener('tripmitra:unauthorized', onUnauth);
    return () => window.removeEventListener('tripmitra:unauthorized', onUnauth);
  }, []);

  useEffect(() => {
    if (!token) return;
    Promise.all([apiFetch<AdminUser>('/admin/auth/me'), apiFetch<any>('/destinations')])
      .then(([me, destData]) => {
        setUser(me);
        rememberKnownAdmin(me);
        setKnownAdmins(getKnownAdmins());
        setDestinations(Array.isArray(destData) ? destData : destData?.items || []);
      })
      .catch((err: any) => {
        const msg = String(err?.message || '').toLowerCase();
        // Never log out the admin on temporary 429 rate-limit or transient errors.
        if (msg.includes('too many requests') || msg.includes('network')) {
          pushToast('error', err.message || 'Server busy. Please try again shortly.');
          return;
        }
        setSessionTokens('', '');
        setTokenState('');
        setUser(null);
      });
  }, [token]);

  async function handleLogin(e: React.FormEvent) {
    e.preventDefault();
    setLoginError('');
    try {
      const data = await apiFetch<{
        user: AdminUser;
        token: string;
        refreshToken: string;
        sessionId: string;
      }>('/admin/auth/login', {
        method: 'POST',
        body: { email: identifier, password },
      });
      setSessionTokens(data.token, data.refreshToken);
      setUser({ ...data.user, sessionId: data.sessionId });
      rememberKnownAdmin(data.user);
      setKnownAdmins(getKnownAdmins());
      setTokenState(data.token);
      setPassword('');
    } catch (err: any) {
      setLoginError(err.message || 'Sign in failed');
    }
  }

  async function logout() {
    const rt = getRefreshToken();
    try {
      await apiFetch('/admin/auth/logout', {
        method: 'POST',
        body: { refreshToken: rt, sessionId: user?.sessionId },
      });
    } catch {}
    setSessionTokens('', '');
    setTokenState('');
    setUser(null);
    setDestinations([]);
  }

  async function handleAccountSwitch(e: React.FormEvent) {
    e.preventDefault();
    setSwitchError('');
    try {
      // Revoke outgoing tab session before authenticating replacement account
      const rt = getRefreshToken();
      if (token) {
        try {
          await apiFetch('/admin/auth/logout', {
            method: 'POST',
            body: { refreshToken: rt, sessionId: user?.sessionId },
          });
        } catch {}
      }
      setSessionTokens('', '');

      const data = await apiFetch<{
        user: AdminUser;
        token: string;
        refreshToken: string;
        sessionId: string;
      }>('/admin/auth/login', {
        method: 'POST',
        body: { email: switchTarget, password: switchPassword },
      });

      setSessionTokens(data.token, data.refreshToken);
      setUser({ ...data.user, sessionId: data.sessionId });
      rememberKnownAdmin(data.user);
      setKnownAdmins(getKnownAdmins());
      setTokenState(data.token);
      setSwitchOpen(false);
      setSwitchTarget('');
      setSwitchPassword('');
      pushToast('info', `Switched isolated session to ${data.user.name} (${data.user.adminRole})`);
    } catch (err: any) {
      setSwitchError(err.message || 'Account switch failed');
    }
  }

  function hasPermission(permKey: string): boolean {
    if (!user) return false;
    if (user.adminRole === 'super_admin') return true;
    const allowed = Array.isArray(user.permissions) ? user.permissions : [];
    return permKey.split('|').some((k) => allowed.includes(k));
  }

  const visibleNav = useMemo(
    () =>
      NAV_ITEMS.filter(
        (item) =>
          hasPermission(item.permKey) &&
          item.label.toLowerCase().includes(navFilter.toLowerCase()),
      ),
    [user, navFilter],
  );

  function Guarded({ permKey, element }: { permKey: string; element: React.ReactNode }) {
    if (!user) return <div className="card text-sm">Loading isolated session...</div>;
    if (!hasPermission(permKey)) {
      return (
        <div className="card border-l-4 border-l-red-600">
          <h2 className="text-lg font-extrabold text-red-600">403 · Access Restricted</h2>
          <p className="text-sm text-slate-500 mt-1">
            Role <strong>{user.adminRole}</strong> does not have explicit permission (
            <code>{permKey}</code>) for this module.
          </p>
        </div>
      );
    }
    return <>{element}</>;
  }

  if (!token) {
    return (
      <div className="min-h-screen flex items-center justify-center p-5 bg-slate-100 dark:bg-slate-950">
        <form className="card w-full max-w-md shadow-xl" onSubmit={handleLogin}>
          <div className="mb-3 rounded-xl bg-[#f7faf3] px-3 py-2 flex items-center justify-center">
            <img src="/admin/logo.png" alt="TripMitra AI" className="h-12 object-contain" />
          </div>
          <p className="text-xs text-slate-500 dark:text-slate-400 mb-4">
            Isolated Multi-Admin Session Portal (Super Admin, Content Admin, Support Admin, API Admin)
          </p>
          {loginError && (
            <div className="mb-3 rounded-lg bg-red-50 dark:bg-red-950 px-3 py-2 text-xs font-bold text-red-600 dark:text-red-300">
              {loginError}
            </div>
          )}
          <div className="mb-3">
            <label>Admin Email or Username</label>
            <input
              required
              placeholder="admin@tripmitra.in or superadmin"
              value={identifier}
              onChange={(e) => setIdentifier(e.target.value)}
            />
          </div>
          <div className="mb-4">
            <label>Password</label>
            <input
              type="password"
              required
              placeholder="Enter admin password"
              value={password}
              onChange={(e) => setPassword(e.target.value)}
            />
          </div>
          <button type="submit" className="btn btn-primary w-full py-2.5">
            Sign In (Isolated Tab Session)
          </button>
          {knownAdmins.length > 0 && (
            <div className="mt-4 pt-3 border-t border-slate-200 dark:border-slate-700">
              <div className="text-[11px] font-bold text-slate-500 mb-1.5">
                Quick-Fill Known Admin Accounts (Password Required)
              </div>
              <div className="flex flex-wrap gap-1.5">
                {knownAdmins.map((ka) => (
                  <button
                    type="button"
                    key={ka.email}
                    className="btn btn-outline !py-1 !px-2 !text-xs"
                    onClick={() => setIdentifier(ka.email)}
                  >
                    {ka.name} ({ka.adminRole})
                  </button>
                ))}
              </div>
            </div>
          )}
        </form>
      </div>
    );
  }

  return (
    <BrowserRouter basename="/admin">
      {/* Re-key entire app tree by current admin identity + token so previous account UI state never leaks */}
      <div
        key={user?.id != null ? `admin-${user.id}` : `token-${token.slice(-12)}`}
        className="min-h-screen flex bg-[#f1f6fd] dark:bg-[#0b1220]"
      >
        <aside
          className={`fixed inset-y-0 left-0 z-40 w-64 bg-[#122b52] dark:bg-[#0d1526] text-white flex flex-col transition-transform lg:static lg:translate-x-0 ${
            sidebarOpen ? 'translate-x-0' : '-translate-x-full'
          }`}
        >
          <div className="px-4 py-3 border-b border-white/10 flex items-center justify-between gap-2">
            <div className="flex items-center gap-2.5 min-w-0">
              <img
                src="/admin/favicon.png"
                alt="TripMitra AI"
                className="w-8 h-8 rounded-lg shrink-0"
              />
              <span className="font-extrabold text-base truncate">TripMitra Admin</span>
            </div>
            <button className="lg:hidden text-slate-300" onClick={() => setSidebarOpen(false)}>
              ✕
            </button>
          </div>
          <div className="px-3 py-2">
            <input
              placeholder="Quick filter menu..."
              className="!bg-white/10 !border-white/15 !text-white placeholder:!text-slate-300 text-xs"
              value={navFilter}
              onChange={(e) => setNavFilter(e.target.value)}
            />
          </div>
          <nav className="flex-1 overflow-y-auto px-2.5 pb-4 space-y-0.5">
            {visibleNav.map((item) => (
              <NavLink
                key={item.to}
                to={item.to}
                end={item.to === '/'}
                onClick={() => setSidebarOpen(false)}
                className={({ isActive }) =>
                  `flex items-center gap-2.5 px-3 py-2 rounded-lg text-[13px] font-semibold transition-colors ${
                    isActive
                      ? 'bg-[#1668e3] text-white shadow-sm'
                      : 'text-slate-300 hover:bg-white/10 hover:text-white'
                  }`
                }
              >
                {item.icon}
                <span>{item.label}</span>
              </NavLink>
            ))}
          </nav>
        </aside>

        <div className="flex-1 flex flex-col min-w-0">
          <header className="h-14 bg-white dark:bg-[#111b2e] border-b border-slate-200 dark:border-slate-800 px-4 lg:px-6 flex items-center justify-between gap-3 sticky top-0 z-30">
            <div className="flex items-center gap-3">
              <button
                className="lg:hidden btn btn-outline !px-2.5 !py-1.5"
                onClick={() => setSidebarOpen(true)}
              >
                <Menu size={18} />
              </button>
              <span className="text-xs font-bold uppercase tracking-wider text-slate-500 dark:text-slate-400">
                Isolated Session Console
              </span>
            </div>

            <div className="flex items-center gap-2">
              <span className="pill">{user?.adminRole?.replace('_', ' ') || 'loading'}</span>
              <span className="hidden sm:inline text-xs font-semibold text-slate-700 dark:text-slate-300">
                {user?.name || 'Admin'}
              </span>
              <button
                className="btn btn-outline !px-2.5 !py-1.5 flex items-center gap-1"
                title="Switch Admin Account (requires password confirmation)"
                onClick={() => {
                  setSwitchError('');
                  setSwitchTarget('');
                  setSwitchPassword('');
                  setSwitchOpen(true);
                }}
              >
                <ArrowLeftRight size={14} />
                <span className="hidden md:inline">Switch Account</span>
              </button>
              <button
                className="btn btn-outline !p-2"
                title="Toggle light/dark theme"
                onClick={() => setDark(!dark)}
              >
                {dark ? <Sun size={15} /> : <Moon size={15} />}
              </button>
              <button
                className="btn btn-danger !px-3 !py-1.5 flex items-center gap-1"
                onClick={logout}
              >
                <LogOut size={14} />
                <span className="hidden sm:inline">Logout</span>
              </button>
            </div>
          </header>

          <main className="flex-1 p-4 lg:p-6 max-w-[1400px] w-full mx-auto">
            <Routes>
              <Route path="/" element={<Guarded permKey="dashboard" element={<DashboardPage onToast={pushToast} />} />} />
              <Route path="/users" element={<Guarded permKey="users" element={<UsersPage onToast={pushToast} />} />} />
              <Route path="/destinations" element={<Guarded permKey="destinations" element={<DestinationsManagerPage onToast={pushToast} />} />} />
              <Route path="/images" element={<Guarded permKey="images" element={<DestinationsPage destinations={destinations} />} />} />
              <Route path="/hotels" element={<Guarded permKey="hotels" element={<HotelsPage destinations={destinations} />} />} />
              <Route path="/restaurants" element={<Guarded permKey="restaurants" element={<RestaurantsPage destinations={destinations} />} />} />
              <Route path="/trips" element={<Guarded permKey="trips" element={<TripsAdminPage onToast={pushToast} />} />} />
              <Route path="/weather" element={<Guarded permKey="weather" element={<ConfigControlPage mode="weather" onToast={pushToast} />} />} />
              <Route path="/weather-testing" element={<Guarded permKey="weather|api_providers" element={<WeatherTestingPage onToast={pushToast} />} />} />
              <Route path="/maps" element={<Guarded permKey="maps" element={<ConfigControlPage mode="maps" onToast={pushToast} />} />} />
              <Route path="/api-management" element={<Guarded permKey="api_providers" element={<ApiManagementPage mode="providers" onToast={pushToast} />} />} />
              <Route path="/api-usage" element={<Guarded permKey="api_usage" element={<ApiManagementPage mode="usage" onToast={pushToast} />} />} />
              <Route path="/api-logs" element={<Guarded permKey="api_logs" element={<ApiManagementPage mode="logs" onToast={pushToast} />} />} />
              <Route path="/api-costs" element={<Guarded permKey="api_costs" element={<ApiManagementPage mode="costs" onToast={pushToast} />} />} />
              <Route path="/cms" element={<Guarded permKey="cms" element={<CmsSupportHealthPage mode="cms" onToast={pushToast} />} />} />
              <Route path="/notifications" element={<Guarded permKey="notifications" element={<CmsSupportHealthPage mode="notifications" onToast={pushToast} />} />} />
              <Route path="/features" element={<Guarded permKey="features" element={<ConfigControlPage mode="features" onToast={pushToast} />} />} />
              <Route path="/settings" element={<Guarded permKey="settings" element={<ConfigControlPage mode="settings" onToast={pushToast} />} />} />
              <Route path="/support" element={<Guarded permKey="support" element={<CmsSupportHealthPage mode="support" onToast={pushToast} />} />} />
              <Route path="/audit-logs" element={<Guarded permKey="audit_logs" element={<CmsSupportHealthPage mode="audit" onToast={pushToast} />} />} />
              <Route path="/system-health" element={<Guarded permKey="system_health" element={<CmsSupportHealthPage mode="health" onToast={pushToast} />} />} />
              <Route path="/admins" element={<Guarded permKey="admins" element={<CmsSupportHealthPage mode="admins" onToast={pushToast} />} />} />
              <Route path="*" element={<Navigate to="/" replace />} />
            </Routes>
          </main>
        </div>
      </div>

      {switchOpen && (
        <div className="fixed inset-0 z-50 bg-black/60 flex items-center justify-center p-4">
          <form className="card w-full max-w-md shadow-2xl !mb-0" onSubmit={handleAccountSwitch}>
            <div className="flex items-center justify-between mb-3">
              <h3 className="text-base font-extrabold">Switch Admin Account</h3>
              <button
                type="button"
                className="btn btn-outline !py-1 !px-2.5"
                onClick={() => setSwitchOpen(false)}
              >
                Close
              </button>
            </div>
            <p className="text-xs text-slate-500 mb-3">
              Switching revokes your current tab session, clears UI state, and requires password confirmation.
            </p>
            {switchError && (
              <div className="mb-3 rounded-lg bg-red-50 dark:bg-red-950 px-3 py-2 text-xs font-bold text-red-600 dark:text-red-300">
                {switchError}
              </div>
            )}
            {knownAdmins.filter((k) => k.email !== user?.email).length > 0 && (
              <div className="mb-3">
                <div className="text-[11px] font-bold text-slate-500 mb-1">
                  Other Admin Profiles on This Device
                </div>
                <div className="flex flex-wrap gap-1.5">
                  {knownAdmins
                    .filter((k) => k.email !== user?.email)
                    .map((ka) => (
                      <button
                        type="button"
                        key={ka.email}
                        className="btn btn-outline !py-1 !px-2 !text-xs"
                        onClick={() => setSwitchTarget(ka.email)}
                      >
                        {ka.name} ({ka.adminRole})
                      </button>
                    ))}
                </div>
              </div>
            )}
            <div className="mb-3">
              <label>Target Admin Email or Username</label>
              <input
                required
                placeholder="content.admin@tripmitra.in or apiadmin"
                value={switchTarget}
                onChange={(e) => setSwitchTarget(e.target.value)}
              />
            </div>
            <div className="mb-4">
              <label>Confirm Target Account Password</label>
              <input
                required
                type="password"
                value={switchPassword}
                onChange={(e) => setSwitchPassword(e.target.value)}
              />
            </div>
            <button type="submit" className="btn btn-primary w-full">
              Verify Password & Switch Session
            </button>
          </form>
        </div>
      )}

      <ToastStack
        toasts={toasts}
        onDismiss={(id) => setToasts((prev) => prev.filter((t) => t.id !== id))}
      />
    </BrowserRouter>
  );
}
