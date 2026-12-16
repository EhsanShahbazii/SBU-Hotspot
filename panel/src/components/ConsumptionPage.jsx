import React, {useEffect, useRef, useState} from "react";
import {Button} from "glisse";
import {send} from "../utils/bridge.js";
import {formatBytes, formatCredit, formatDuration, formatRechargeDeposit} from "../utils/format.js";
import {AnimatedValue} from "./Common.jsx";

function Section({title, count, children}) {
  return (
    <div className="c-section">
      <div className="c-section-head">
        <span>{title}</span>
        {count != null && <span className="c-count">{count}</span>}
      </div>
      {children}
    </div>
  );
}

function SessionCard({session, ownDevice, expanded, pending, busy, onToggle, onDisconnect, rtl, t}) {
  const trigger = useRef(null);
  const actions = useRef(null);
  useEffect(() => {
    if (expanded) actions.current?.querySelector(".c-session-back")?.focus();
  }, [expanded]);

  const close = () => {
    onToggle();
    trigger.current?.focus();
  };
  const name = session.rasDescription || session.port || t("اتصال");
  return (
    <li className="c-session" data-expanded={expanded} onKeyDown={event => {
      if (expanded && event.key === "Escape") {
        event.stopPropagation();
        close();
      }
    }}>
      <button className="c-session-card" type="button" aria-expanded={expanded}
        aria-label={[name, session.ip, ownDevice && t("این مک")].filter(Boolean).join(" · ")} ref={trigger} onClick={onToggle}>
        <span className="c-session-main">
          <span className="c-session-name">
            <strong>{name}</strong>
            {ownDevice && <span className="c-session-device">{t("این مک")}</span>}
          </span>
          <small>
            <bdi dir="ltr">{session.ip}</bdi>
            {" · "}
            {formatDuration(session.durationSeconds * 1000, rtl)}
          </small>
        </span>
        <span className="c-session-traffic">
          <span>↓ {formatBytes(session.bytesIn, rtl)}</span>
          <span>↑ {formatBytes(session.bytesOut, rtl)}</span>
        </span>
      </button>
      <div className="c-session-actions" ref={actions} inert={!expanded}>
        <Button size="sm" variant="filled" destructive disabled={busy || !session.uniqueId} onClick={onDisconnect}>
          {t(pending ? "در حال قطع اتصال…" : "قطع اتصال")}
        </Button>
        <Button className="c-session-back" size="sm" onClick={close}>{t("بازگشت")}</Button>
      </div>
    </li>
  );
}

function HourlyUsage({buckets, rtl, t}) {
  if (buckets.length === 0) return <p className="c-empty">—</p>;
  const busiest = Math.max(1, ...buckets.map(bucket => bucket.bytesIn + bucket.bytesOut));
  const download = buckets.reduce((total, bucket) => total + bucket.bytesIn, 0);
  const upload = buckets.reduce((total, bucket) => total + bucket.bytesOut, 0);
  const clock = value => rtl ? value.replace(/\d/g, digit => "۰۱۲۳۴۵۶۷۸۹"[digit]) : value;
  return (
    <>
      <div className="c-hourly" dir="ltr">
        {buckets.map((bucket, index) => {
          const volume = bucket.bytesIn + bucket.bytesOut;
          return (
            <span key={bucket.start} className="c-hourly-bar" data-empty={volume === 0}
              data-current={index === buckets.length - 1}
              style={{height: `${Math.max(6, Math.round(volume / busiest * 100))}%`}}
              title={`${clock(bucket.label)} · ${formatBytes(volume, rtl)}`}/>
          );
        })}
      </div>
      <div className="c-hourly-meta">
        <span>{t("۲۴ ساعت اخیر")}</span>
        <span dir="ltr">↓ {formatBytes(download, rtl)} · ↑ {formatBytes(upload, rtl)}</span>
      </div>
    </>
  );
}

export function ConsumptionPage({hidden, panelVisible, state, rtl, t, number}) {
  const data = state.consumption ?? {};
  const sessions = data.sessions ?? [];
  const sessionsKnown = data.onlineStatus != null || sessions.length > 0;
  const [expandedSessionId, setExpandedSessionId] = useState(null);

  useEffect(() => {
    if (expandedSessionId !== null && (hidden || !panelVisible ||
        !sessions.some(session => session.id === expandedSessionId))) {
      setExpandedSessionId(null);
    }
  }, [hidden, panelVisible, sessions, expandedSessionId]);

  return (
    <section className="page consumption" hidden={hidden}>
      <div className="c-credit">
        <div className="c-credit-metric">
          <small>{t("اعتبار فعلی")}</small>
          <AnimatedValue className="c-credit-value" value={formatCredit(data.credit, rtl)}/>
        </div>
        <div className="c-credit-metric">
          <small>{t("اعتبار ذخیره")}</small>
          <AnimatedValue className="c-credit-value" value={formatRechargeDeposit(data.rechargeDeposit, rtl)}/>
        </div>
      </div>

      {data.error && <p className="c-error" role="alert">{t(data.error)}</p>}

      <Section title={t("مصرف ساعتی")}
        count={(data.hourly ?? []).length ? formatBytes((data.hourly ?? []).reduce(
          (total, bucket) => total + bucket.bytesIn + bucket.bytesOut, 0), rtl) : null}>
        <HourlyUsage buckets={data.hourly ?? []} rtl={rtl} t={t}/>
      </Section>

      <Section title={t("اتصالات آنلاین")} count={sessionsKnown ? number.format(sessions.length) : null}>
        {sessions.length === 0 ? (
          <p className="c-empty">{sessionsKnown ? t("اتصال فعالی نیست") : "—"}</p>
        ) : (
          <ul className="c-sessions">
            {sessions.map(session => (
              <SessionCard key={session.id} session={session} rtl={rtl} t={t}
                ownDevice={data.currentDeviceSessionId === session.id}
                expanded={expandedSessionId === session.id}
                pending={data.disconnectingSessionId === session.id}
                busy={data.disconnectingSessionId != null}
                onToggle={() => setExpandedSessionId(current => current === session.id ? null : session.id)}
                onDisconnect={() => send("disconnect", {sessionId: session.id})}/>
            ))}
          </ul>
        )}
      </Section>

    </section>
  );
}
