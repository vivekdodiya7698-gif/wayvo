import axios, { AxiosRequestConfig } from 'axios';

const API_BASE = '/api';

export type AdminRole =
  | 'super_admin'
  | 'content_admin'
  | 'support_admin'
  | 'api_admin'
  | 'none';

export interface AdminUser {
  id: number;
  name: string;
  email: string;
  username?: string | null;
  role: string;
  adminRole: AdminRole;
  permissions: string[];
  sessionId?: string | null;
}

export interface KnownAdminSummary {
  id: number;
  name: string;
  email: string;
  username?: string | null;
  adminRole: AdminRole;
}

// Per-tab isolated sessionStorage ensures multiple admins logged in simultaneously
// on the same computer NEVER overwrite or leak each other's tokens or dashboards.
const TAB_TOKEN_KEY = 'tripmitra_admin_tab_token';
const TAB_REFRESH_KEY = 'tripmitra_admin_tab_refresh';
const KNOWN_ADMINS_KEY = 'tripmitra_known_admin_profiles';

export function getToken(): string {
  return sessionStorage.getItem(TAB_TOKEN_KEY) || '';
}

export function getRefreshToken(): string {
  return sessionStorage.getItem(TAB_REFRESH_KEY) || '';
}

export function setSessionTokens(token: string, refreshToken = ''): void {
  if (token) {
    sessionStorage.setItem(TAB_TOKEN_KEY, token);
    if (refreshToken) sessionStorage.setItem(TAB_REFRESH_KEY, refreshToken);
  } else {
    sessionStorage.removeItem(TAB_TOKEN_KEY);
    sessionStorage.removeItem(TAB_REFRESH_KEY);
  }
}

export function setToken(token: string): void {
  setSessionTokens(token, getRefreshToken());
}

export function getKnownAdmins(): KnownAdminSummary[] {
  try {
    const raw = localStorage.getItem(KNOWN_ADMINS_KEY);
    if (!raw) return [];
    const parsed = JSON.parse(raw);
    return Array.isArray(parsed) ? parsed : [];
  } catch {
    return [];
  }
}

export function rememberKnownAdmin(admin: AdminUser): void {
  // Never store passwords or auth tokens in shared localStorage—display metadata only.
  const list = getKnownAdmins().filter((a) => a.email !== admin.email);
  list.unshift({
    id: admin.id,
    name: admin.name,
    email: admin.email,
    username: admin.username,
    adminRole: admin.adminRole,
  });
  localStorage.setItem(KNOWN_ADMINS_KEY, JSON.stringify(list.slice(0, 8)));
}

export const apiClient = axios.create({
  baseURL: API_BASE,
  timeout: 15000,
});

apiClient.interceptors.request.use((config) => {
  const token = getToken();
  if (token) {
    config.headers.Authorization = `Bearer ${token}`;
  }
  return config;
});

apiClient.interceptors.response.use(
  (res) => res,
  async (err) => {
    const cfg = err?.config as (AxiosRequestConfig & { _retried?: boolean }) | undefined;
    if (
      err?.response?.status === 401 &&
      cfg &&
      !cfg._retried &&
      !String(cfg.url || '').includes('/auth/login') &&
      !String(cfg.url || '').includes('/auth/refresh') &&
      !String(cfg.url || '').includes('/auth/verify-password')
    ) {
      const rt = getRefreshToken();
      if (rt) {
        try {
          cfg._retried = true;
          const res = await axios.post(`${API_BASE}/admin/auth/refresh`, {
            refreshToken: rt,
          });
          const data = res.data?.data;
          if (data?.token) {
            setSessionTokens(data.token, data.refreshToken || rt);
            cfg.headers = {
              ...(cfg.headers || {}),
              Authorization: `Bearer ${data.token}`,
            };
            return apiClient.request(cfg);
          }
        } catch {
          setSessionTokens('', '');
        }
      }
    }

    if (
      err?.response?.status === 401 &&
      !String(cfg?.url || '').includes('/auth/verify-password')
    ) {
      window.dispatchEvent(new CustomEvent('tripmitra:unauthorized'));
    }
    const msg =
      err?.response?.data?.message ||
      err?.message ||
      `HTTP ${err?.response?.status || 'Error'}`;
    return Promise.reject(new Error(msg));
  },
);

const inFlightGets = new Map<string, Promise<any>>();

export async function apiFetch<T = any>(
  path: string,
  options: { method?: string; body?: unknown } = {},
): Promise<T> {
  const method = (options.method || 'GET').toUpperCase();
  const token = getToken();
  const dedupeKey = method === 'GET' ? `${token.slice(-12)}:${path}` : '';

  if (dedupeKey && inFlightGets.has(dedupeKey)) {
    return inFlightGets.get(dedupeKey)! as Promise<T>;
  }

  const run = async (): Promise<T> => {
    const cfg: AxiosRequestConfig = {
      url: path,
      method: method as AxiosRequestConfig['method'],
      ...(options.body != null ? { data: options.body } : {}),
    };
    const res = await apiClient.request(cfg);
    if (res.data && typeof res.data === 'object' && 'success' in res.data) {
      if (res.data.success === false) {
        throw new Error(res.data.message || 'API error');
      }
      return res.data.data as T;
    }
    return res.data as T;
  };

  if (!dedupeKey) {
    return run();
  }

  const promise = run().finally(() => {
    inFlightGets.delete(dedupeKey);
  });
  inFlightGets.set(dedupeKey, promise);
  return promise;
}

export async function downloadCsv(path: string, filename: string): Promise<void> {
  const res = await apiClient.get(path, { responseType: 'blob' });
  const blobUrl = URL.createObjectURL(res.data);
  const a = document.createElement('a');
  a.href = blobUrl;
  a.download = filename;
  document.body.appendChild(a);
  a.click();
  a.remove();
  URL.revokeObjectURL(blobUrl);
}

export async function uploadImageFile(file: File): Promise<string> {
  const dataBase64 = await new Promise<string>((resolve, reject) => {
    const reader = new FileReader();
    reader.onload = () => resolve(String(reader.result));
    reader.onerror = () => reject(new Error('Could not read file'));
    reader.readAsDataURL(file);
  });
  const uploaded = await apiFetch<{ url: string }>('/admin/upload', {
    method: 'POST',
    body: { filename: file.name, dataBase64 },
  });
  return uploaded.url;
}
