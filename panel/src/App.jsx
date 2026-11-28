import React, {useEffect, useRef, useState} from "react";
import {english, pages} from "./i18n/translations.js";
import {initial, send} from "./utils/bridge.js";
import {digits} from "./utils/format.js";
import {Segments} from "./components/Common.jsx";
import {WifiIcon} from "./components/Icons.jsx";
import {StatusPage} from "./components/StatusPage.jsx";
import {SettingsPage} from "./components/SettingsPage.jsx";

export function Panel() {
  const [state, setState] = useState({preferences: initial, theme: "system", health: "idle", language: "fa"});
  const rtl = state.language !== "en";
  const t = label => rtl ? label : english[label] ?? label;
  const number = new Intl.NumberFormat(rtl ? "fa-IR" : "en-US");
  const translated = options => options.map(item => ({...item, label: t(item.label)}));
  const preferences = state.preferences;
  const [page, setPage] = useState("status");
  const [username, setUsername] = useState("");
  const [password, setPassword] = useState("");
  const [passwordVisible, setPasswordVisible] = useState(false);
  const passwordBox = useRef(null);
  const pasteRequest = useRef(0);
  const accountRequest = useRef(0);
  const [panelVisible, setPanelVisible] = useState(true);
  const [accountOpen, setAccountOpen] = useState(false);
  const [time, setTime] = useState(null);
  const [error, setError] = useState(false);
  const [now, setNow] = useState(Date.now);
  const portal = preferences.monitoring && state.health === "online" ? state.portalStats : null;
  const connectionStart = page === "status" ? portal?.startedAt : null;
  const change = (field, value) => send("settings", {[field]: value});

  useEffect(() => {
    if (connectionStart == null) return;
    const timer = setInterval(() => setNow(Date.now()), 1000);
    setNow(Date.now());
    return () => clearInterval(timer);
  }, [connectionStart]);

  useEffect(() => {
    window.hotspotUpdate = setState;
    window.hotspotShow = () => setPanelVisible(true);
    window.hotspotDismiss = () => {
      accountRequest.current++;
      pasteRequest.current++;
      setPanelVisible(false);
      setPassword("");
      setPasswordVisible(false);
    };
    window.hotspotFillAccount = (name, secret, request) => {
      if (request !== accountRequest.current) return;
      setUsername(name);
      setPassword(secret);
    };
    window.hotspotPastePassword = (value, request) => {
      if (request !== pasteRequest.current) return;
      const input = passwordBox.current?.querySelector("input");
      if (!input || document.activeElement !== input) return;
      const start = input.selectionStart ?? input.value.length;
      const end = input.selectionEnd ?? start;
      const inserted = value.replace(/[\r\n]/g, "");
      setPassword(input.value.slice(0, start) + inserted + input.value.slice(end));
      requestAnimationFrame(() => input.setSelectionRange(start + inserted.length, start + inserted.length));
