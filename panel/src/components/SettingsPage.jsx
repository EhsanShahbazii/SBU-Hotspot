import React, {useEffect, useId, useRef, useState} from "react";
import {Button, Input, Stepper} from "glisse";
import {items, themes} from "../i18n/translations.js";
import {send} from "../utils/bridge.js";
import {clock} from "../utils/format.js";
import {Row, Segments, Switch} from "./Common.jsx";
import {eye, Glyph, shield} from "./Icons.jsx";

function SettingsDisclosure({open, onToggle, label, children}) {
  const id = useId();
  return (
    <div className="settings-disclosure" data-open={open}>
      <button type="button" className="settings-disclosure-trigger"
        aria-expanded={open} aria-controls={id} onClick={onToggle}>{label}</button>
      <div className="settings-disclosure-panel" id={id} inert={!open}>
        <div className="settings-disclosure-content">{children}</div>
      </div>
    </div>
  );
}

function AvalaiKeySettings({active, status, flushKey, t}) {
  const [open, setOpen] = useState(false);
  const [key, setKey] = useState("");
  const [visible, setVisible] = useState(false);
  const request = useRef(0);
  const dirty = useRef(false);
  const box = useRef(null);
  const keyLabel = t("کلید API دستیار");
  const storedLabel = status === "saved" ? t("ذخیره شده") : "";
  const problem = {
    invalid: "کلید نباید فاصله داشته باشد.",
    failed: "کلید ذخیره نشد. دوباره تلاش کن.",
    unavailable: "خواندن کلید ذخیره‌شده ممکن نشد.",
  }[status];

  function saveKey() {
    if (!dirty.current) return;
    dirty.current = false;
    send("saveAvalaiKey", {value: key.trim()});
  }
  flushKey.current = saveKey;

  useEffect(() => {
    if (!active) setOpen(false);
    if (!active || !open) {
      request.current++;
      dirty.current = false;
      setKey("");
      setVisible(false);
      return;
    }
    window.hotspotPasteAvalaiKey = (value, response) => {
      if (response !== request.current) return;
      dirty.current = true;
      setKey(value.trim());
    };
    window.hotspotFillAvalaiKey = (value, response) => {
      if (response !== request.current || !value) return;
      setKey(value);
    };
    send("readAvalaiKey", {request: ++request.current});
    return () => {
      request.current++;
      delete window.hotspotPasteAvalaiKey;
      delete window.hotspotFillAvalaiKey;
    };
  }, [active, open]);

  function paste() {
    box.current?.querySelector("input")?.focus();
    send("pasteAvalaiKey", {request: ++request.current});
  }

  return (
    <SettingsDisclosure open={open} label={keyLabel + (storedLabel ? " · " + storedLabel : "")}
      onToggle={() => {
        if (open) saveKey();
        setOpen(!open);
      }}>
      <form className="avalai-key-form"
        onBlur={event => { if (!event.currentTarget.contains(event.relatedTarget)) saveKey(); }}
        onSubmit={event => { event.preventDefault(); saveKey(); }}>
        <div className="password-box" ref={box}>
          <Input size="sm" dir="ltr" type={visible ? "text" : "password"}
            aria-label={keyLabel} autoComplete="off" autoCorrect="off"
            autoCapitalize="none" spellCheck={false} maxLength={4096} placeholder={keyLabel}
            value={key} aria-describedby={problem ? "avalai-key-error" : undefined}
            onValueChange={value => { request.current++; dirty.current = true; setKey(value); }}
            onKeyDown={event => {
              if ((event.metaKey || event.ctrlKey) && !event.altKey && !event.shiftKey && event.key.toLowerCase() === "v") {
                event.preventDefault();
                paste();
              }
            }}/>
          <Button type="button" size="sm" className="password-tool" disabled={!key}
            aria-pressed={visible} aria-label={t(visible ? "پنهان کردن کلید API" : "نمایش کلید API")}
            onClick={() => setVisible(value => !value)}><Glyph path={visible ? eye + "M3 3l18 18" : eye}/></Button>
        </div>
        {problem && <small id="avalai-key-error" role="alert">{t(problem)}</small>}
      </form>
    </SettingsDisclosure>
  );
}

export function SettingsPage({
  hidden,
  panelVisible,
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
  accountDirty,
  saveAccount,
  flushCredentials,
  passwordKeys,
}) {
  const flushKey = useRef(null);
  const [vpnOpen, setVpnOpen] = useState(false);
  flushCredentials.current = () => {
    saveAccount();
    flushKey.current?.();
  };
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
              send("theme", {value});
            }
          }}
        />
      </Row>
      <Row label={t("اجرا با ورود به مک")}>
        <Switch
          aria-label={t("اجرا با ورود به مک")}
          checked={state.login === "enabled"}
          disabled={state.login === "approval"}
          onCheckedChange={value => send("login", {value})}
        />
      </Row>
      {state.login === "approval" && (
        <Button size="sm" onClick={() => send("loginSettings")}>{t("تأیید در تنظیمات مک")}</Button>
      )}
      <Row label={t("بازنشانی شبانه")}>
        <Switch
          aria-label={t("بازنشانی شبانه")}
          checked={preferences.nightly}
          onCheckedChange={value => { change("nightly", value); setTime(null); setError(false); }}
        />
      </Row>
      {preferences.nightly && (
        <Row label={t("ساعت")}>
          <div className="clock" dir="ltr">
            <Input
              size="sm"
              aria-label={t("ساعت بازنشانی")}
              aria-invalid={error}
              value={time ?? clock(preferences)}
              maxLength={5}
              onValueChange={changeTime}
              onBlur={() => { setTime(null); setError(false); }}
            />
          </div>
        </Row>
      )}
      {[["مکث", "مکث پیش از ورود", "delay", 0], ["بررسی", "فاصلهٔ بررسی", "interval", 1]].map(([label, aria, key, min]) => (
        <Row key={key} label={`${t(label)} · ${number.format(preferences[key])} ${t("ثانیه")}`}>
          <Stepper dir="ltr" size="sm" aria-label={t(aria)} value={preferences[key]} min={min} max={120} onValueChange={value => change(key, value)}/>
        </Row>
      ))}
      <SettingsDisclosure open={vpnOpen} label={t("فیلترشکن")} onToggle={() => setVpnOpen(!vpnOpen)}>
        <Row
          label={
            <span className="vpn-label">
              <span className="vpn-icons">
                {!preferences.vpnHelper && state.happIcon && <img src={state.happIcon} alt=""/>}
                {preferences.vpnHelper && state.helperIcon ? <img src={state.helperIcon} alt=""/> : <Glyph path={shield}/>}
              </span>
              <bdi title={preferences.vpnHelper ? preferences.vpnHelper.split("/").pop() : undefined}>
                {preferences.vpnHelper ? preferences.vpnHelper.split("/").pop() : t("Happ و VPN مک")}
              </bdi>
            </span>
          }
        >
          {preferences.vpnHelper && <Button size="sm" onClick={() => change("vpnHelper", "")}>{t("خودکار")}</Button>}
          <Button size="sm" onClick={() => send("chooseHelper")}>{t("انتخاب")}</Button>
        </Row>
      </SettingsDisclosure>
      <SettingsDisclosure open={accountOpen}
        label={t("حساب دانشگاه") + (state.hasCredentials ? " · " + t("ذخیره شده") : "")}
        onToggle={() => {
          if (accountOpen) saveAccount();
          setAccountOpen(!accountOpen);
        }}>
        <form
          onBlur={event => { if (!event.currentTarget.contains(event.relatedTarget)) saveAccount(); }}
          onSubmit={event => { event.preventDefault(); saveAccount(); }}
        >
          <Input
            size="sm"
            aria-label={t("شناسهٔ بهشتی")}
            placeholder={t("شناسهٔ بهشتی")}
            autoComplete="off"
            value={username}
            onValueChange={value => { accountRequest.current++; accountDirty.current = true; setUsername(value); }}
          />
          <div className="password-box" ref={passwordBox}>
            <Input
              size="sm"
              aria-label={t("رمز عبور")}
              placeholder={t("رمز عبور")}
              type={passwordVisible ? "text" : "password"}
              autoComplete="off"
              autoCorrect="off"
              autoCapitalize="none"
              spellCheck={false}
              value={password}
              onValueChange={value => { accountRequest.current++; accountDirty.current = true; setPassword(value); }}
              onKeyDown={passwordKeys}
            />
            <Button
              type="button"
              size="sm"
              className="password-tool"
              aria-pressed={passwordVisible}
              aria-label={t(passwordVisible ? "پنهان کردن گذرواژه" : "نمایش گذرواژه")}
              title={t(passwordVisible ? "پنهان کردن گذرواژه" : "نمایش گذرواژه")}
              onClick={() => setPasswordVisible(visible => !visible)}
            >
              <Glyph path={passwordVisible ? eye + "M3 3l18 18" : eye}/>
            </Button>
          </div>
        </form>
      </SettingsDisclosure>
      <AvalaiKeySettings active={!hidden && panelVisible} status={state.avalaiKeyStatus} flushKey={flushKey} t={t}/>
    </section>
  );
}
