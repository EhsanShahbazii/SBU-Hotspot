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
