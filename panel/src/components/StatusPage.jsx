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
