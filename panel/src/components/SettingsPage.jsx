import React from "react";
import {Button, Input, Stepper} from "glisse";
import {items, themes} from "../i18n/translations.js";
import {send} from "../utils/bridge.js";
import {clock} from "../utils/format.js";
import {Row, Segments, Switch} from "./Common.jsx";
import {clipboard, eye, Glyph, shield} from "./Icons.jsx";

export function SettingsPage({
  hidden,
  state,
  setState,
  preferences,
  rtl,
  t,
  translated,
  number,
  change,
  time,
  setTime,
  error,
  setError,
  changeTime,
  accountOpen,
  setAccountOpen,
  username,
  setUsername,
  password,
  setPassword,
  passwordVisible,
  setPasswordVisible,
  passwordBox,
  accountRequest,
  requestPaste,
  passwordKeys,
}) {
  return (
    <section className="page settings" hidden={hidden}>
      <Row label={t("زبان")}>
        <Segments
          rtl={rtl}
          size="sm"
          aria-label={t("زبان")}
          items={items([["fa", "فارسی"], ["en", "English"]])}
          value={state.language}
          onValueChange={value => { if (value) send("language", {value}); }}
        />
      </Row>
      <Row label={t("ظاهر")}>
        <Segments
          rtl={rtl}
          className="appearance-tabs"
          size="sm"
          aria-label={t("ظاهر")}
          items={translated(themes)}
          value={state.theme}
          onValueChange={value => {
            if (value) {
              setState(previous => ({...previous, theme: value}));
