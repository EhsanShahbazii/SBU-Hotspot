export const digits = value =>
  value.replace(/[۰-۹٠-٩]/g, digit => String(digit.charCodeAt(0) % 16));

export const clock = ({hour, minute}) =>
  [hour, minute].map(number => String(number).padStart(2, "0")).join(":");

export const formatBytes = (value, rtl, rate = false) => {
  if (value == null) return "—";
  const units = rtl ? ["بایت", "کیلوبایت", "مگابایت", "گیگابایت", "ترابایت"]
    : rate ? ["B/s", "kB/s", "MB/s", "GB/s", "TB/s"] : ["B", "KiB", "MiB", "GiB", "TiB"];
  const base = !rtl && !rate ? 1024 : 1000;
  let unit = 0;
  while (value >= base && unit < units.length - 1) { value /= base; unit++; }
  return new Intl.NumberFormat(rtl ? "fa-IR" : "en-US", {maximumFractionDigits: unit ? 1 : 0}).format(value)
    + " " + units[unit] + (rtl && rate ? "/ثانیه" : "");
};

export const formatDuration = (elapsed, rtl) => {
  const minutes = Math.max(0, Math.floor(elapsed / 60000));
  if (!minutes) return rtl ? "کمتر از یک دقیقه" : "Less than a minute";
  const hours = Math.floor(minutes / 60);
  const parts = [[hours, "hour", "ساعت"], [minutes % 60, "minute", "دقیقه"]];
  return parts.filter(([value]) => value > 0)
    .map(([value, unit, persian]) => new Intl.NumberFormat(rtl ? "fa-IR" : "en-US").format(value)
      + " " + (rtl ? persian : unit + (value === 1 ? "" : "s"))).join(rtl ? " و " : " ");
};

export const formatRechargeDeposit = (megabytes, rtl) => {
  if (!Number.isFinite(megabytes)) return "—";
  return `${new Intl.NumberFormat(rtl ? "fa-IR" : "en-US", {maximumFractionDigits: 2}).format(megabytes)} ${rtl ? "مگابایت" : "MB"}`;
};

export const formatCredit = (megabytes, rtl) => {
  if (megabytes == null || !Number.isFinite(megabytes)) return "—";
  const format = (value, digits) =>
    new Intl.NumberFormat(rtl ? "fa-IR" : "en-US", {maximumFractionDigits: digits}).format(value);
  if (Math.abs(megabytes) >= 1024) {
    return `${format(megabytes / 1024, 2)} ${rtl ? "گیگابایت" : "GB"}`;
  }
  return `${format(megabytes, 1)} ${rtl ? "مگابایت" : "MB"}`;
};
