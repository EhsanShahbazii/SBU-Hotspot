import React, {useEffect, useRef, useState} from "react";
import {english, pages} from "./i18n/translations.js";
import {initial, send} from "./utils/bridge.js";
import {digits} from "./utils/format.js";
import {Segments} from "./components/Common.jsx";
import {WifiIcon} from "./components/Icons.jsx";
import {StatusPage} from "./components/StatusPage.jsx";
import {ConsumptionPage} from "./components/ConsumptionPage.jsx";
import {ConsumptionAssistant} from "./components/ConsumptionAssistant.jsx";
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
  const accountDirty = useRef(false);
  const flushCredentials = useRef(null);
  const [panelVisible, setPanelVisible] = useState(true);
  const [accountOpen, setAccountOpen] = useState(false);
  const [time, setTime] = useState(null);
  const [error, setError] = useState(false);
  const [now, setNow] = useState(Date.now);
  const portal = preferences.monitoring && state.health === "online" ? state.portalStats : null;
  const connectionStart = page === "status" ? portal?.startedAt : null;
  const change = (field, value) => send("settings", {[field]: value});

  function saveAccount() {
    if (!accountDirty.current || !username.trim() || !password) return;
    accountDirty.current = false;
    send("account", {username: username.trim(), password});
  }

  useEffect(() => {
    if (connectionStart == null) return;
    const timer = setInterval(() => setNow(Date.now()), 1000);
    setNow(Date.now());
    return () => clearInterval(timer);
  }, [connectionStart]);

  useEffect(() => {
    if (panelVisible && page === "consumption") send("consumptionRefreshIfNeeded");
  }, [panelVisible, page]);

  useEffect(() => {
    window.hotspotUpdate = setState;
    window.hotspotShow = () => setPanelVisible(true);
    window.hotspotDismiss = () => {
      flushCredentials.current?.();
      accountRequest.current++;
      pasteRequest.current++;
      setPanelVisible(false);
      setUsername("");
      setPassword("");
      setPasswordVisible(false);
    };
    window.hotspotFillAccount = (name, secret, request) => {
      if (request !== accountRequest.current) return;
      accountDirty.current = false;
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
      accountDirty.current = true;
      setPassword(input.value.slice(0, start) + inserted + input.value.slice(end));
      requestAnimationFrame(() => input.setSelectionRange(start + inserted.length, start + inserted.length));
    };
    send("ready");
  }, []);

  useEffect(() => {
    const request = ++accountRequest.current;
    if (panelVisible && page === "settings" && accountOpen && state.hasCredentials && !accountDirty.current) {
      send("readAccount", {request});
    }
    return () => {
      accountRequest.current++;
      pasteRequest.current++;
    };
  }, [panelVisible, page, accountOpen, state.hasCredentials]);

  useEffect(() => {
    if (panelVisible && page === "settings" && accountOpen) return;
    accountDirty.current = false;
    setUsername("");
    setPassword("");
    setPasswordVisible(false);
  }, [panelVisible, page, accountOpen]);

  useEffect(() => {
    const panel = document.querySelector("main");
    const resize = new ResizeObserver(() => send("resize", {height: Math.ceil(panel.getBoundingClientRect().height)}));
    resize.observe(panel);
    return () => resize.disconnect();
  }, []);

  useEffect(() => {
    document.documentElement.lang = state.language;
    document.documentElement.dir = rtl ? "rtl" : "ltr";
    document.title = t("اینترنت بهشتی");
  }, [state.language]);

  function changeTime(value) {
    setTime(value);
    const match = /^(\d{2}):(\d{2})$/.exec(digits(value).trim());
    if (!match || +match[1] > 23 || +match[2] > 59) {
      setError(true);
      return;
    }
    setError(false);
    send("settings", {hour: +match[1], minute: +match[2]});
  }

  const activity = preferences.monitoring ? state.health : "paused";
  const traffic = activity === "online" ? state.traffic : null;
  const address = state.publicAddress ?? portal?.address;
  const requestPaste = () => {
    accountRequest.current++;
    passwordBox.current?.querySelector("input")?.focus();
    send("pastePassword", {request: ++pasteRequest.current});
  };
  const passwordKeys = event => {
    if (!(event.metaKey || event.ctrlKey) || event.altKey || event.shiftKey) return;
    const key = event.key.toLowerCase();
    if (key === "v") { event.preventDefault(); requestPaste(); return; }
    if (key !== "c" && key !== "x") return;
    event.preventDefault();
    if (!passwordVisible) return;
    const input = event.currentTarget;
    const start = input.selectionStart;
    const end = input.selectionEnd;
    if (start === end) return;
    send("copyPassword", {value: input.value.slice(start, end)});
    if (key === "x") {
      accountRequest.current++;
      accountDirty.current = true;
      setPassword(input.value.slice(0, start) + input.value.slice(end));
      requestAnimationFrame(() => input.setSelectionRange(start, start));
    }
  };

  return (
    <main lang={state.language} dir={rtl ? "rtl" : "ltr"} data-theme={state.theme === "system" ? undefined : state.theme}>
      <header>
        <div className="identity">{WifiIcon}<h1>{t("اینترنت بهشتی")}</h1></div>
        <Segments
          rtl={rtl}
          className="tabs"
          size="sm"
          aria-label={t("صفحه")}
          items={translated(pages)}
          value={page}
          onValueChange={value => {
            if (!value || value === page) return;
            flushCredentials.current?.();
            setPage(value);
          }}
        />
      </header>
      <StatusPage
        hidden={page !== "status"}
        state={state}
        preferences={preferences}
        activity={activity}
        address={address}
        portal={portal}
        traffic={traffic}
        now={now}
        rtl={rtl}
        t={t}
        number={number}
        onAddAccount={() => { setAccountOpen(true); setPage("settings"); }}
      />
      <ConsumptionPage
        hidden={page !== "consumption"}
        panelVisible={panelVisible}
        state={state}
        rtl={rtl}
        t={t}
        number={number}
      />
      <ConsumptionAssistant
        hidden={page !== "assistant"}
        t={t}
      />
      <SettingsPage
        hidden={page !== "settings"}
        panelVisible={panelVisible}
        state={state}
        setState={setState}
        preferences={preferences}
        rtl={rtl}
        t={t}
        translated={translated}
        number={number}
        change={change}
        time={time}
        setTime={setTime}
        error={error}
        setError={setError}
        changeTime={changeTime}
        accountOpen={accountOpen}
        setAccountOpen={setAccountOpen}
        username={username}
        setUsername={setUsername}
        password={password}
        setPassword={setPassword}
        passwordVisible={passwordVisible}
        setPasswordVisible={setPasswordVisible}
        passwordBox={passwordBox}
        accountRequest={accountRequest}
        accountDirty={accountDirty}
        saveAccount={saveAccount}
        flushCredentials={flushCredentials}
        passwordKeys={passwordKeys}
      />
    </main>
  );
}
