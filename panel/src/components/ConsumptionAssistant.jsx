import React, {useEffect, useLayoutEffect, useRef, useState} from "react";
import {Button, Input} from "glisse";
import Markdown from "react-markdown";
import remarkGfm from "remark-gfm";
import {send} from "../utils/bridge.js";

const prompts = ["مصرف امروز چقدر بود؟", "هفتهٔ پیش چقدر دانلود کردم؟", "اعتبارم چقدره؟"];
let nextRequest = 0;
const markdownComponents = {
  a: ({children}) => <span className="c-markdown-link">{children}</span>,
  img: ({alt}) => alt ? <span>{alt}</span> : null,
};

export function ConsumptionAssistant({hidden, t}) {
  const [question, setQuestion] = useState("");
  const [messages, setMessages] = useState([]);
  const [busy, setBusy] = useState(false);
  const pending = useRef(null);
  const answerTimer = useRef(null);
  const log = useRef(null);
  const followLatest = useRef(true);

  useLayoutEffect(() => {
    const history = log.current;
    if (hidden || !history) return;
    const limit = history.scrollHeight - history.clientHeight;
    history.dataset.overflow = String(limit > 0);
    if (followLatest.current && limit > history.scrollTop) history.scrollTop = limit;
  }, [busy, hidden, messages]);

  useEffect(() => {
    window.hotspotAssistant = (request, answer) => {
      if (pending.current?.request !== request) return;
      clearTimeout(answerTimer.current);
      answerTimer.current = setTimeout(() => {
        if (pending.current?.request !== request) return;
        pending.current = null;
        setMessages(items => [...items, {request, role: "assistant", text: answer}]);
        setBusy(false);
      }, Math.max(0, 280 - (performance.now() - pending.current.started)));
    };
    return () => {
      delete window.hotspotAssistant;
      clearTimeout(answerTimer.current);
      send("assistantReset");
    };
  }, []);

  function ask(value) {
    const text = value.trim();
    if (!text || pending.current !== null) return;
    const request = String(++nextRequest);
    followLatest.current = true;
    pending.current = {request, started: performance.now()};
    setMessages(items => [...items, {request, role: "user", text}]);
    setQuestion("");
    setBusy(true);
    send("assistantAsk", {request, question: text});
  }

  function resetChat() {
    pending.current = null;
    followLatest.current = true;
    clearTimeout(answerTimer.current);
    setBusy(false);
    setMessages([]);
    send("assistantReset");
  }

  return (
    <section className="page assistant" hidden={hidden}>
      <div className="c-assistant">
        {messages.length === 0 ? (
          <div className="c-assistant-prompts">
            {prompts.map(prompt => (
              <button key={prompt} type="button" className="c-assistant-prompt" onClick={() => ask(t(prompt))}>
                <span>{t(prompt)}</span>
                <span className="c-prompt-arrow" aria-hidden="true">‹</span>
              </button>
            ))}
          </div>
        ) : (
          <div className="c-assistant-log" dir="ltr" role="log" tabIndex={0} aria-label={t("گفت‌وگو")}
            ref={log} onScroll={event => {
              const history = event.currentTarget;
              followLatest.current = history.scrollHeight - history.scrollTop - history.clientHeight <= 16;
            }}>
            <div className="c-assistant-messages">{messages.map(message => (
              <div key={`${message.request}-${message.role}`} className="c-assistant-bubble" data-role={message.role} dir="auto">
                {message.role === "assistant"
                  ? <Markdown skipHtml remarkPlugins={[remarkGfm]} components={markdownComponents}>{message.text}</Markdown>
                  : message.text}
              </div>
            ))}
            {busy && (
              <div className="c-assistant-bubble c-assistant-wait" data-role="assistant" role="status" dir="auto">
                {t("در حال بررسی…")}
                <span className="c-assistant-dots" aria-hidden="true"><i/><i/><i/></span>
              </div>
            )}</div>
          </div>
        )}
        <form className="c-assistant-form" onSubmit={event => { event.preventDefault(); ask(question); }}>
          <Input
            size="sm"
            aria-label={t("سؤال")}
            placeholder={t("مثلاً مصرف هفتهٔ پیش؟")}
            maxLength={480}
            value={question}
            onValueChange={setQuestion}
          />
          <Button type="submit" size="sm" variant="filled" disabled={busy || !question.trim()}>
            {t("بپرس")}
          </Button>
        </form>
        {messages.length > 0 && (
          <div className="c-assistant-actions">
            <button type="button" className="c-assistant-reset" onClick={resetChat}>
              {t("گفت‌وگوی جدید")}
            </button>
          </div>
        )}
      </div>
    </section>
  );
}
