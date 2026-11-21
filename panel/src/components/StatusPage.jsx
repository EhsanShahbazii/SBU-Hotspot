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
