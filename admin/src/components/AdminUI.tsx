import React from 'react';

export interface ToastItem {
  id: number;
  type: 'success' | 'error' | 'info';
  message: string;
}

export function ToastStack({
  toasts,
  onDismiss,
}: {
  toasts: ToastItem[];
  onDismiss: (id: number) => void;
}) {
  if (toasts.length === 0) return null;
  return (
    <div className="fixed bottom-4 right-4 z-50 flex flex-col gap-2 max-w-sm">
      {toasts.map((t) => (
        <div
          key={t.id}
          onClick={() => onDismiss(t.id)}
          className={`cursor-pointer rounded-xl px-4 py-3 text-sm font-semibold shadow-lg border ${
            t.type === 'error'
              ? 'bg-red-600 text-white border-red-700'
              : t.type === 'info'
                ? 'bg-blue-600 text-white border-blue-700'
                : 'bg-emerald-600 text-white border-emerald-700'
          }`}
        >
          {t.message}
        </div>
      ))}
    </div>
  );
}

export function SectionHeader({
  title,
  subtitle,
  actions,
}: {
  title: string;
  subtitle?: string;
  actions?: React.ReactNode;
}) {
  return (
    <div className="flex flex-wrap items-center justify-between gap-3 mb-5">
      <div>
        <h1 className="text-2xl font-extrabold tracking-tight text-slate-900 dark:text-white">
          {title}
        </h1>
        {subtitle && (
          <p className="text-sm text-slate-500 dark:text-slate-400 mt-0.5">{subtitle}</p>
        )}
      </div>
      {actions && <div className="flex flex-wrap gap-2">{actions}</div>}
    </div>
  );
}

export function StatCard({
  label,
  value,
  hint,
  accent = 'blue',
}: {
  label: string;
  value: string | number;
  hint?: string;
  accent?: 'blue' | 'emerald' | 'amber' | 'violet' | 'rose';
}) {
  const accentMap: Record<string, string> = {
    blue: 'border-l-blue-600',
    emerald: 'border-l-emerald-600',
    amber: 'border-l-amber-500',
    violet: 'border-l-violet-600',
    rose: 'border-l-rose-600',
  };
  return (
    <div className={`card border-l-4 ${accentMap[accent]} !mb-0`}>
      <div className="text-xs font-bold uppercase tracking-wide text-slate-500 dark:text-slate-400">
        {label}
      </div>
      <div className="text-2xl font-extrabold mt-1 text-slate-900 dark:text-white">
        {value}
      </div>
      {hint && (
        <div className="text-xs text-slate-500 dark:text-slate-400 mt-1">{hint}</div>
      )}
    </div>
  );
}

export function MiniBarChart({
  title,
  data,
  barColor = '#1668e3',
  emptyText = 'No recorded activity in this window yet.',
}: {
  title: string;
  data: { label: string; value: number }[];
  barColor?: string;
  emptyText?: string;
}) {
  const max = Math.max(1, ...data.map((d) => d.value));
  return (
    <div className="card !mb-0">
      <h3 className="text-sm font-bold text-slate-800 dark:text-slate-100 mb-3">{title}</h3>
      {data.length === 0 ? (
        <p className="text-xs text-slate-500 dark:text-slate-400 py-8 text-center">
          {emptyText}
        </p>
      ) : (
        <div className="flex items-end gap-2 h-36 pt-3">
          {data.map((item) => {
            const pct = Math.max(6, Math.round((item.value / max) * 100));
            return (
              <div
                key={item.label}
                className="flex-1 flex flex-col items-center gap-1 min-w-0"
                title={`${item.label}: ${item.value}`}
              >
                <span className="text-[10px] font-bold text-slate-600 dark:text-slate-300">
                  {item.value}
                </span>
                <div className="w-full bg-slate-100 dark:bg-slate-800 rounded-t-md h-24 flex items-end overflow-hidden">
                  <div
                    className="w-full rounded-t-md transition-all"
                    style={{ height: `${pct}%`, background: barColor }}
                  />
                </div>
                <span className="text-[10px] text-slate-500 dark:text-slate-400 truncate w-full text-center">
                  {item.label.slice(-5)}
                </span>
              </div>
            );
          })}
        </div>
      )}
    </div>
  );
}

export function StatusPill({
  ok,
  label,
}: {
  ok: boolean;
  label: string;
}) {
  return (
    <span className={`badge ${ok ? 'badge-on' : 'badge-off'}`}>{label}</span>
  );
}
