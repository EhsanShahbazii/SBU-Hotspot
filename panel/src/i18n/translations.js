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
  "در حال بررسی": "Checking", "خطا در پایش": "Monitoring error", "پایش متوقف است": "Monitoring paused",
  "بازنشانی": "Reset", "بازنشانی خاموش": "Reset off", "حساب هنوز ذخیره نشده": "No account saved",
  "پایش خودکار": "Auto monitor", "افزودن حساب": "Add account", "زبان": "Language", "ظاهر": "Appearance",
  "سیستم": "System", "روشن": "Light", "تاریک": "Dark", "اجرا با ورود به مک": "Launch at login",
  "تأیید در تنظیمات مک": "Approve in macOS Settings", "بازنشانی شبانه": "Nightly reset",
  "ساعت": "Time", "ساعت بازنشانی": "Reset time", "مکث": "Wait", "بررسی": "Check",
  "ثانیه": "sec", "مکث پیش از ورود": "Wait before login", "فاصلهٔ بررسی": "Check interval",
  "فیلترشکن": "VPN", "Happ و VPN مک": "Happ and macOS VPN", "خودکار": "Auto", "انتخاب": "Choose",
  "حساب دانشگاه": "University account", "ذخیره شده": "Saved", "شناسهٔ بهشتی": "SBU username",
  "رمز عبور": "Password", "ذخیرهٔ حساب": "Save account",
  "دانلود": "Download", "آپلود": "Upload", "ساعت اتصال": "Connected since", "حجم این اتصال": "Session total",
  "آی‌پی دانشگاه": "Campus IP",
  "آی‌پی عمومی": "Public IP",
  "پینگ لحظه‌ای": "Live ping", "میلی‌ثانیه": "ms", "کپی آی‌پی": "Copy IP",
  "نمایش گذرواژه": "Show password", "پنهان کردن گذرواژه": "Hide password", "چسباندن گذرواژه": "Paste password",
};
