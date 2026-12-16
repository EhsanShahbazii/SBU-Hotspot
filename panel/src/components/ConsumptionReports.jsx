import React, {useEffect, useRef, useState} from "react";
import {Button} from "glisse";
import {send} from "../utils/bridge.js";
import {formatBytes, formatCredit, formatDuration} from "../utils/format.js";
import {Segments} from "./Common.jsx";
import {creditActions} from "../i18n/translations.js";

const kinds = [{value: "connections", label: "گزارش اتصالات"}, {value: "credit", label: "تغییرات اعتبار"}];

export function ConsumptionReports({data, rtl, t, number, onBack}) {
  const [kind, setKind] = useState("connections");
  const [from, setFrom] = useState("");
  const [through, setThrough] = useState("");
  const [page, setPage] = useState(0);
  const [report, setReport] = useState(null);
  const sequence = useRef(0);
  const invalid = from && through && from > through;
  const credit = kind === "credit";
  const dateFormat = new Intl.DateTimeFormat(rtl ? "fa-IR" : "en-GB", {
    calendar: rtl ? "persian" : "gregory", dateStyle: "medium", timeStyle: "short", timeZone: "Asia/Tehran"
  });
  const displayDate = value => {
    const parsed = new Date(value?.replace(" ", "T") + "+03:30");
    return Number.isNaN(parsed.getTime()) ? value || "—" : dateFormat.format(parsed);
  };

  useEffect(() => {
    const request = ++sequence.current;
    window.hotspotReport = (response, value) => {
      if (response === request) setReport(value);
    };
    if (!invalid) send("consumptionReport", {request, credit, from, through, page});
    return () => { delete window.hotspotReport; };
  }, [credit, from, through, page, invalid, data.reportRevision]);

  function changeFilter(setter, value) {
    setReport(null);
    setter(value);
    setPage(0);
  }

  return (
    <div className="c-reports">
      <div className="c-report-head">
        <Button size="sm" onClick={onBack}>{t("بازگشت")}</Button>
        <Button size="sm" disabled={data.loading} onClick={() => send("consumptionRefresh")}>{t("به‌روزرسانی")}</Button>
      </div>
      <Segments rtl={rtl} size="sm" className="c-report-tabs" aria-label={t("نوع گزارش")}
        items={kinds.map(item => ({...item, label: t(item.label)}))} value={kind}
        onValueChange={value => { if (value && value !== kind) changeFilter(setKind, value); }}/>
      <div className="c-date-filters">
        <label>{t("از تاریخ (میلادی)")}
          <input type="date" dir="ltr" value={from} max={through || undefined}
            onChange={event => changeFilter(setFrom, event.target.value)}/>
        </label>
        <label>{t("تا تاریخ (میلادی)")}
          <input type="date" dir="ltr" value={through} min={from || undefined}
            onChange={event => changeFilter(setThrough, event.target.value)}/>
        </label>
      </div>
      <div className="c-report-meta" role="status">
        {invalid ? t("بازهٔ تاریخ نامعتبر است") : report && <span>{number.format(report.count)} {t("رکورد")}</span>}
        {data.loading && <span>{t("در حال همگام‌سازی گزارش‌ها…")}</span>}
      </div>
      {data.error && <p className="c-error" role="alert">{t(data.error)}</p>}
      {!invalid && report?.count === 0 && !data.loading && <p className="c-empty">{t("گزارشی در این بازه نیست")}</p>}
      {!invalid && report && (
        <>
          <ul className="c-history c-report-list">
            {credit ? report.creditChanges.map(item => (
              <li key={item.creditChangeId} className="c-history-row">
                <div className="c-history-main">
                  <strong>{t(Object.hasOwn(creditActions, item.actionText) ? creditActions[item.actionText] : item.actionText) || "—"}</strong>
                  <small>{displayDate(item.changeTimeFormatted)}</small>
                </div>
                <bdi className="c-history-credit">{item.perUserCredit > 0 ? "+" : ""}{formatCredit(item.perUserCredit, rtl)}</bdi>
              </li>
            )) : report.connections.map(item => (
              <li key={item.connectionLogId} className="c-report-connection">
                <details>
                  <summary>
                    <span>{displayDate(item.loginTimeFormatted)}</span>
                    <bdi>{formatBytes(item.bytesIn + item.bytesOut, rtl)}</bdi>
                  </summary>
                  <dl>
                    <dt>{t("پایان اتصال")}</dt><dd>{displayDate(item.logoutTimeFormatted)}</dd>
                    <dt>{t("مدت اتصال")}</dt><dd>{formatDuration(item.durationSeconds * 1000, rtl)}</dd>
                    <dt>{t("دانلود")}</dt><dd>{formatBytes(item.bytesIn, rtl)}</dd>
                    <dt>{t("آپلود")}</dt><dd>{formatBytes(item.bytesOut, rtl)}</dd>
                    <dt>{t("اعتبار مصرف‌شده")}</dt><dd>{formatCredit(item.creditUsed, rtl)}</dd>
                    <dt>{t("آی‌پی دانشگاه")}</dt><dd><bdi>{item.remoteIp || "—"}</bdi></dd>
                    <dt>{t("وضعیت")}</dt><dd>{t(item.successful ? "موفق" : "ناموفق")}</dd>
                  </dl>
                </details>
              </li>
            ))}
          </ul>
          {report.pageCount > 1 && <div className="c-foot">
            <Button size="sm" disabled={report.page === 0} onClick={() => setPage(report.page - 1)}>{t("قبلی")}</Button>
            <bdi>{number.format(report.page + 1)} / {number.format(report.pageCount)}</bdi>
            <Button size="sm" disabled={report.page + 1 === report.pageCount} onClick={() => setPage(report.page + 1)}>{t("بعدی")}</Button>
          </div>}
        </>
      )}
    </div>
  );
}
