export const items = (pairs) => pairs.map(([value, label]) => ({value, label}));

export const pages = items([["status", "وضعیت"], ["settings", "تنظیمات"]]);
export const themes = items([["system", "سیستم"], ["light", "روشن"], ["dark", "تاریک"]]);
export const labels = {
  idle: "آمادهٔ شروع",
  online: "متصل",
  waiting: "منتظر اتصال",
  working: "در حال بررسی",
  error: "خطا در پایش",
};

export const english = {
  "اینترنت بهشتی": "Beheshti Wi-Fi", "وضعیت": "Status", "تنظیمات": "Settings", "صفحه": "Page",
  "آمادهٔ شروع": "Ready", "متصل": "Connected", "منتظر اتصال": "Waiting for Wi-Fi",
