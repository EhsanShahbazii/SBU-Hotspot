import React from "react";
import {Button} from "glisse";
import {labels} from "../i18n/translations.js";
import {send} from "../utils/bridge.js";
import {clock, formatBytes, formatDuration} from "../utils/format.js";
import {AnimatedValue, Row, Switch} from "./Common.jsx";
import {Glyph, WifiIcon} from "./Icons.jsx";

export function StatusPage({
  hidden,
  state,
  preferences,
  activity,
  address,
  portal,
  traffic,
  now,
  rtl,
  t,
  number,
  onAddAccount,
}) {
  return (
    <section className="page status" hidden={hidden}>
      <div className="connection">
        <div className="connection-summary">
          <div className="connection-main" role="status">
            <span className="signal" data-health={activity} aria-hidden="true">{WifiIcon}</span>
            <strong key={activity}>{t(preferences.monitoring ? labels[state.health] : "پایش متوقف است")}</strong>
          </div>
          <div className="subline">
            {state.hasCredentials ? (
              state.preferences.nightly
                ? <>{t("بازنشانی")} <bdi>{clock(state.preferences).replace(/\d/g, digit => number.format(digit))}</bdi></>
                : t("بازنشانی خاموش")
            ) : t("حساب هنوز ذخیره نشده")}
          </div>
        </div>
        {address && (
          <div className="connection-address">
            <div className="connection-metric">
              <small>{t(state.publicAddress ? "آی‌پی عمومی" : "آی‌پی دانشگاه")}</small>
              <button
                type="button"
                className="copy-address"
                aria-label={`${t("کپی آی‌پی")}: ${address}`}
                title={t("کپی آی‌پی")}
                onClick={() => send("copyAddress", {value: address})}
              >
                <AnimatedValue dir="ltr" value={address}/>
              </button>
            </div>
            {state.pingMilliseconds != null && (
              <div className="connection-metric connection-ping" title={`${t("پینگ لحظه‌ای")} · 1.1.1.1`}>
                <small>{t("پینگ لحظه‌ای")}</small>
                <AnimatedValue value={`${number.format(state.pingMilliseconds)} ${t("میلی‌ثانیه")}`}/>
              </div>
            )}
          </div>
        )}
      </div>
      <div className="traffic">
        {[["down", "دانلود", "M12 4v15m-5-5 5 5 5-5"], ["up", "آپلود", "M12 20V5m-5 5 5-5 5 5"]].map(([key, label, path]) => (
          <div className="traffic-meter" key={key}>
            <span className="traffic-label"><Glyph path={path}/>{t(label)}</span>
            <AnimatedValue className="traffic-speed" value={formatBytes(traffic?.[key + "Rate"], rtl, true)}/>
            <AnimatedValue className="traffic-total" title={t("حجم این اتصال")} value={formatBytes(portal?.[key], rtl)}/>
          </div>
        ))}
      </div>
      <Row label={t("ساعت اتصال")}>
        <span className="connection-time">
          <AnimatedValue
            className="connected-since"
            value={portal ? new Intl.DateTimeFormat(rtl ? "fa-IR" : "en-US", {hour: "2-digit", minute: "2-digit", hourCycle: "h23"}).format(portal.startedAt) : "—"}
          />
          {portal && (
            <>
              <span className="connected-separator" aria-hidden="true">-</span>
              <AnimatedValue className="connected-duration" value={formatDuration(now - portal.startedAt, rtl)}/>
            </>
          )}
        </span>
      </Row>
      <Row label={t("پایش خودکار")}>
        <Switch aria-label={t("پایش خودکار")} checked={state.preferences.monitoring} onCheckedChange={() => send("toggle")}/>
      </Row>
      {!state.hasCredentials && (
        <Button size="sm" variant="filled" onClick={onAddAccount}>{t("افزودن حساب")}</Button>
      )}
    </section>
  );
}
