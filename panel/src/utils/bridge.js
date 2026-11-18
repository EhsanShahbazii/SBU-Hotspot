export const send = (action, values = {}) =>
  window.webkit?.messageHandlers.hotspot?.postMessage({action, ...values});

export const initial = {
  monitoring: true,
  nightly: true,
  hour: 0,
  minute: 0,
  delay: 15,
  interval: 5,
  vpnHelper: "",
};
