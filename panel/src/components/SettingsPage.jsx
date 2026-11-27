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
      <details>
        <summary>{t("فیلترشکن")}</summary>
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
      </details>
      <details open={accountOpen} onToggle={event => setAccountOpen(event.currentTarget.open)}>
        <summary>{t("حساب دانشگاه")}{state.hasCredentials ? " · " + t("ذخیره شده") : ""}</summary>
        <form
          onSubmit={event => {
            event.preventDefault();
            if (state.saving || !username || !password) return;
            accountRequest.current++;
            send("account", {username, password});
            setPasswordVisible(false);
          }}
        >
          <Input
            size="sm"
            aria-label={t("شناسهٔ بهشتی")}
            placeholder={t("شناسهٔ بهشتی")}
            autoComplete="off"
            value={username}
            onValueChange={value => { accountRequest.current++; setUsername(value); }}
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
              onValueChange={value => { accountRequest.current++; setPassword(value); }}
              onKeyDown={passwordKeys}
            />
            <Button type="button" size="sm" className="password-tool" aria-label={t("چسباندن گذرواژه")} title={t("چسباندن گذرواژه")} onClick={requestPaste}>
              <Glyph path={clipboard}/>
            </Button>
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
          <Button size="sm" type="submit" aria-busy={state.saving || undefined} aria-disabled={state.saving || undefined} disabled={!username || !password}>
            {t("ذخیرهٔ حساب")}
          </Button>
        </form>
      </details>
    </section>
  );
}
