# توسعهٔ آفلاین SBU Hotspot

این راهنما برای بازطراحی اپ و توسعه با Codex یا Anti بدون دسترسی به پورتال دانشگاه یا AvalAI است. نمونه‌های این فایل ساختگی‌اند؛ هیچ حساب، کلید، گزارش یا نشست واقعی وارد محیط تست نکنید.

## شروع سریع

از ریشهٔ ریپوی SBU-Hotspot روی macOS اجرا کنید. برای بیلد آفلاین باید وابستگی‌های npm و ابزارهای Swift/Xcode از قبل نصب باشند. اگر باندل تازه دارید، خط بیلد را رد کنید.

~~~sh
bash scripts/build-app.sh
~~~

برای بررسی داخلی پنل، گزارش‌ها و دستیار بدون استفاده از شبکه، در اجرای جداگانه بزنید:

~~~sh
"build/SBU Hotspot.app/Contents/MacOS/SBUHotspot" --preview --verify-reports
~~~

اجرای عادی به سرویس واقعی متصل می‌شود. حالت `--preview` فقط با `--verify-reports` یا `--verify-panel` پذیرفته می‌شود و هیچ قطع اتصال یا همگام‌سازی واقعی انجام نمی‌دهد. برای طراحی آفلاین تعاملی از shim این سند استفاده کنید.

**دستور پیشنهادی برای ایجنت:** «فقط با Preview یا mock این سند کار کن. تماس با IBSng/AvalAI، تغییر وضعیت شبکه/VPN، نوشتن در Keychain و جایگزینی آرشیو واقعی ممنوع است. برای رندر پنل از همان قرارداد پیام و کامپوننت‌های فعلی استفاده کن. طرح را در عرض ۳۴۰ پیکسل، فارسی/انگلیسی و روشن/تیره بررسی کن.»

## ورودی و خروجی صفحه‌ها

| بخش | ورودی | خروجی یا اثر قابل شبیه‌سازی |
| --- | --- | --- |
| وضعیت | `health`، `traffic`، `portalStats`، IP و پینگ، `preferences.monitoring` | وضعیت اینترنت، نرخ لحظه‌ای، مصرف نشست، مدت، IP قابل کپی و سوییچ پایش |
| مصرف | `consumption` و وضعیت داشتن حساب | اعتبار فعلی و ذخیره و نشست‌های آنلاین؛ همگام‌سازی خودکار و بدون دکمهٔ به‌روزرسانی |
| کارت نشست | یک عضو `sessions` | با کلیک، کارت مات و دکمه‌های قطع همان نشست و بازگشت نمایان می‌شوند |
| گزارش‌های ذخیره‌شده (بدون صفحه در پنل) | نوع، تاریخ شروع/پایان، شمارهٔ صفحه | دادهٔ آرشیو برای تست و پرس‌وجوی دستیار باقی می‌ماند |
| چت | سؤال متنی و در لایهٔ Swift آخرین پرس‌وجوی معتبر | متن محاسبه‌شده از آرشیو، یا پیام خطا/راهنما؛ سؤال هیچ عمل مدیریتی اجرا نمی‌کند |
| تنظیمات | زبان، تم، ورود هنگام شروع macOS، بازیابی شبانه، ساعت، وقفه، فاصلهٔ پایش، انتخاب VPN helper، حساب | snapshot جدید؛ بازیابی حساب و چسباندن رمز callback جدا دارند؛ کپی و انتخاب فایل کار Native هستند |

منبع قرارداد پنل: `app/Sources/UI/GlassPanel.swift` و `panel/src/App.jsx`؛ صفحه‌ها در `panel/src/components/`، متن‌ها در `panel/src/i18n/translations.js`، و سبک‌ها در `panel/src/styles/panel.css`. پنل از React و Glisse استفاده می‌کند؛ مقادیر در wire format خام‌اند و در رابط محلی‌سازی می‌شوند.

## نمونهٔ کامل Snapshot

Swift این شیء را به `window.hotspotUpdate(snapshot)` می‌دهد. فیلدهای Optional داخل مدل‌های Swift ممکن است در JSON حذف شوند؛ در mock می‌توان آن‌ها را `null` گذاشت. صفر را با «ناموجود» یکی نگیرید.

~~~json
{
  "preferences": {
    "monitoring": true, "nightly": true, "hour": 0, "minute": 0,
    "delay": 15, "interval": 5, "vpnHelper": ""
  },
  "hasCredentials": true,
  "health": "online",
  "theme": "system",
  "language": "fa",
  "saving": false,
  "avalaiKeyStatus": "missing",
  "traffic": {"downRate": 262144, "upRate": 32768},
  "portalStats": {"startedAt": 1797406200000, "down": 104857600, "up": 10485760, "address": "192.0.2.10"},
  "publicAddress": "198.51.100.20",
  "pingMilliseconds": 42,
  "happIcon": "",
  "helperIcon": "",
  "login": "enabled",
  "consumption": {
    "credit": 640.5,
    "rechargeDeposit": 10772,
    "onlineStatus": true,
    "currentDeviceSessionId": "192.0.2.1-mock-41",
    "sessions": [{
      "id": "192.0.2.1-mock-41", "rasIp": "192.0.2.1", "rasDescription": "Campus Wi-Fi",
      "uniqueId": "mock-41", "loginTime": "2026-12-16 10:00:00", "ip": "192.0.2.10",
      "mac": "02:00:00:00:00:41", "port": "ether1", "bytesIn": 104857600,
      "bytesOut": 10485760, "inRate": 262144, "outRate": 32768, "durationSeconds": 3600
    }],
    "connections": [
      {
        "connectionLogId": 103, "loginTimeFormatted": "2026-12-16 08:00:00",
        "logoutTimeFormatted": "2026-12-16 09:00:00", "durationSeconds": 3600,
        "bytesIn": 104857600, "bytesOut": 10485760, "creditUsed": 110,
        "successful": true, "remoteIp": "192.0.2.11", "serviceType": "INTERNET"
      },
      {
        "connectionLogId": 102, "loginTimeFormatted": "2026-12-15 12:00:00",
        "logoutTimeFormatted": "", "durationSeconds": 0, "bytesIn": 0,
        "bytesOut": 0, "creditUsed": 0, "successful": false,
        "remoteIp": "", "serviceType": "INTERNET"
      },
      {
        "connectionLogId": 101, "loginTimeFormatted": "2026-12-15 08:00:00",
        "logoutTimeFormatted": "2026-12-15 08:30:00", "durationSeconds": 1800,
        "bytesIn": 52428800, "bytesOut": 5242880, "creditUsed": 55,
        "successful": true, "remoteIp": "192.0.2.12", "serviceType": "INTERNET"
      }
    ],
    "creditChanges": [
      {"creditChangeId": 202, "changeTimeFormatted": "2026-12-16 09:00:00", "actionText": "AUTO_RECHARGE", "perUserCredit": 100},
      {"creditChangeId": 201, "changeTimeFormatted": "2026-12-15 09:00:00", "actionText": "CORRECTION", "perUserCredit": -25}
    ],
    "loading": false,
    "error": null,
    "lastUpdated": 1797418800000,
    "reportRevision": 1
  }
}
~~~

`hourly` بیست‌وچهار سطل ساعتی آخر (به وقت تهران، از ساعت جاری به عقب) است: `{start, label, bytesIn, bytesOut, creditUsed}` با `start` بر حسب میلی‌ثانیه و `label` مثل `"14:00"`. مقدار هر سطل محلی محاسبه می‌شود: حجم و اعتبارِ هر نشست به نسبت زمانی که آن نشست در آن ساعت بوده بین ساعت‌های ورود و خروج پخش می‌شود؛ به همین دلیل جمع سطل‌ها با جمع گزارش‌های اتصال برابر می‌ماند و می‌توان از آن به‌عنوان مصرف ساعت‌به‌ساعت (تخمینی) استفاده کرد. نشست‌های آنلاین فعلی با انتهای «اکنون» حساب می‌شوند، و نشستی که عیناً در گزارش اتصال هم آمده دوباره شمرده نمی‌شود.

- `health`: `idle | working | online | waiting | error`. `login` (ورود با شروع macOS، نه نشست IBSng): `enabled | approval | disabled`.
- `language`: `fa | en`، و `theme`: `system | light | dark`. آیکن‌ها رشتهٔ خالی یا data URL هستند. IP عمومی در صورت نبود می‌تواند به IP پورتال برگردد.
- `startedAt` و `lastUpdated` میلی‌ثانیهٔ Unix هستند؛ `pingMilliseconds` میلی‌ثانیه است؛ مدت نشست/اتصال ثانیه و حجم بایت است. نرخ‌ها به صورت بایت بر ثانیه و اعتبار مصرفی در پنل با MB/GB نمایش داده می‌شود. `rechargeDeposit` از `basic_info.recharge_deposit` می‌آید و بدون تبدیل عدد، با «مگابایت» در فارسی و `MB` در انگلیسی نمایش داده می‌شود؛ `attrs.recharge_credit` مبلغ هر شارژ است، نه موجودی ذخیره.
- زمان خام گزارش و نشست `YYYY-MM-DD HH:mm:ss` به وقت تهران است؛ تاریخ ورودی گزارش Gregorian `YYYY-MM-DD`، ولی نمایش فارسی می‌تواند شمسی باشد.
- Snapshot حداکثر ۶۰ اتصال و ۶۰ تغییر اعتبار را حمل می‌کند. گزارش کامل را از callback صفحه‌بندی بگیرید؛ به `consumption.connections.length` به‌عنوان تعداد کل تکیه نکنید.

## قرارداد کامل Bridge

JS پیام را با `window.webkit.messageHandlers.hotspot.postMessage({action, ...payload})` می‌فرستد. جدول فقط فیلدهای اضافی پیام را نشان می‌دهد؛ همهٔ پیام‌ها `action` دارند.

| Action | Payload نمونه | پاسخ / اثر |
| --- | --- | --- |
| `ready` | `{}` | `hotspotUpdate(snapshot)` |
| `resize` | `{"height":440}` | عرض ثابت ۳۴۰؛ ارتفاع متناسب با محتوا تا فضای موجود نمایشگر |
| `toggle` | `{}` | پایش را برمی‌گرداند؛ snapshot جدید |
| `language` | `{"value":"en"}` | زبان و جهت پنل جدید در snapshot |
| `theme` | `{"value":"dark"}` | تم جدید در snapshot |
| `settings` | `{"nightly":false,"hour":1,"minute":30,"delay":20,"interval":5}` | وصلهٔ تنظیمات؛ ساعت ۰–۲۳ و دقیقه ۰–۵۹ با هم، delay از ۰ تا ۱۲۰ و interval از ۱ تا ۱۲۰؛ `{"vpnHelper":""}` پاک می‌کند |
| `account` | `{"username":"demo","password":"mock-password"}` | ذخیرهٔ حساب؛ وضعیت `saving` و `hasCredentials` از snapshot |
| `readAccount` | `{"request":7}` | `hotspotFillAccount("demo","mock-password",7)`؛ فقط هنگام نمایش پنل |
| `readAvalaiKey` | `{"request":9}` | کلید محلی با `hotspotFillAvalaiKey("mock-key",9)` به‌شکل مخفی در فرم بارگذاری می‌شود؛ دکمهٔ چشم پیام نمی‌فرستد. |
| `saveAvalaiKey` | `{"value":"mock-key"}` | ذخیره در فایل محلی اپ، نه Keychain؛ مقدار خالی کلید محلی را پاک می‌کند. در Preview تغییری روی دیسک نوشته نمی‌شود. |
| `pasteAvalaiKey` | `{"request":8}` | `hotspotPasteAvalaiKey("mock-key",8)` |
| `pastePassword` | `{"request":8}` | `hotspotPastePassword("mock-password",8)` اگر کلیپ‌بورد معتبر باشد |
| `copyPassword` | `{"value":"mock-selection"}` | کپی بخش انتخاب‌شده؛ بدون callback |
| `copyAddress` | `{"value":"198.51.100.20"}` | کپی فقط IP نمایش‌داده‌شده؛ بدون callback |
| `login` | `{"value":true}` | وضعیت جدید `login` در snapshot |
| `loginSettings` | `{}` | باز کردن تنظیمات macOS؛ در mock بی‌اثر |
| `chooseHelper` | `{}` | انتخابگر Native؛ بعد از انتخاب، `preferences.vpnHelper` و احتمالاً `helperIcon` جدید |
| `consumptionRefresh` | `{}` | snapshot در حال دریافت، سپس موفق/خطا؛ در Preview واقعی بی‌اثر |
| `consumptionRefreshIfNeeded` | `{}` | در ورود به مصرف؛ اگر داده کمتر از ۶۰ ثانیه عمر داشته باشد رفرش نمی‌شود |
| `disconnect` | `{"sessionId":"192.0.2.1-mock-41"}` | فقط نشست انتخاب‌شده؛ وضعیت انتظار `disconnectingSessionId` و نتیجه در snapshot، بدون callback اختصاصی |
| `consumptionReport` | `{"request":9,"credit":false,"from":"2026-12-16","through":"2026-12-16","page":0}` | `hotspotReport(9, result)`؛ شمارهٔ درخواست را برگردانید |
| `assistantAsk` | `{"request":"chat-1","question":"اعتبارم چقدره؟"}` | `hotspotAssistant("chat-1", answer)`؛ پاسخ یک رشتهٔ Markdown است، نه HTML |
| `assistantReset` | `{}` | پاک‌کردن پرس‌وجوی قبلی و لغو پاسخ جاری؛ بدون callback |

Swift برای باز/بسته‌شدن پنل `window.hotspotShow()` و `window.hotspotDismiss()` را صدا می‌زند. پاسخ‌های گزارش، چت و حساب را با شناسهٔ درخواستشان تطبیق دهید تا پاسخ دیررس روی نمای جدید نوشته نشود.

## گزارش و آرشیو محلی

خروجی درخواست گزارش نمونهٔ جدول بالا:

~~~json
{
  "connections": [{
    "connectionLogId": 103, "loginTimeFormatted": "2026-12-16 08:00:00",
    "logoutTimeFormatted": "2026-12-16 09:00:00", "durationSeconds": 3600,
    "bytesIn": 104857600, "bytesOut": 10485760, "creditUsed": 110,
    "successful": true, "remoteIp": "192.0.2.11", "serviceType": "INTERNET"
  }],
  "creditChanges": [],
  "count": 1,
  "page": 0,
  "pageCount": 1
}
~~~

- با `credit:true` فقط `creditChanges` پر می‌شود. مرزهای تاریخ شامل خود روز هستند؛ رشتهٔ خالی یعنی بدون مرز. برای اتصال، روز شروع ملاک است؛ برای اعتبار، روز تغییر.
- صفحه‌ها صفرمبنا و هر صفحه حداکثر ۸ ردیف است؛ `count` تعداد کل نتیجه است. صفحهٔ خارج از بازه clamp می‌شود. بدون نتیجه: `{"connections":[],"creditChanges":[],"count":0,"page":0,"pageCount":1}`.
- فایل تولیدی واقعی در `~/Library/Application Support/SBU Hotspot/reports-<sha256(username)>.json` است. شکل داده: `{connections, creditChanges, lastUpdated}` با همان رکوردهای snapshot ولی بدون محدودیت ۶۰تایی و بدون نشست آنلاین، اعتبار جاری، رمز یا کلید. برای تست آرشیو، همین سه فیلد را از نمونه جدا و در مسیر موقت نگه دارید.
- نخستین همگام‌سازی، اتصالات را از تاریخ ایجاد حساب در پنجره‌های حداکثر ۳۰روزه و تغییرات اعتبار را بدون محدودیت زمانی می‌گیرد. دفعات بعد فقط بخش جدید با همپوشانی ۲۴ ساعت برای اتصال و یک ساعت برای اعتبار دریافت می‌شود. ادغام با شناسهٔ رکورد انجام می‌شود؛ اگر همگام‌سازی شکست خورد از گزارش قبلی استفاده کنید. آرشیو برای هر حساب جداست و با نوشتن اتمی ذخیره می‌شود.

## دستیار و پاسخ قابل انتظار

AvalAI در اجرای واقعی فقط سؤال و زمینهٔ تفسیر تاریخ (تاریخ امروز تهران و پرس‌وجوی قبلی) می‌گیرد؛ داده‌های آرشیو، شناسهٔ کاربر و اعتبار برای محاسبه ارسال نمی‌شوند. مدل `gpt-4.1-nano` در `/v1/chat/completions` با `temperature:0`، `max_tokens:180`، `response_format:{"type":"json_object"}` و پیام‌های system/user خوانده می‌شود. در mock به‌جای تماس شبکه این پاسخ را برگردانید:

~~~json
{
  "choices": [{
    "message": {
      "content": "{\"metric\":\"usage\",\"from\":\"2026-12-15\",\"through\":\"2026-12-16\"}"
    }
  }]
}
~~~

`metric` یکی از `usage`، `download`، `upload`، `connections`، `duration`، `creditUsed`، `creditChanges`، `currentCredit`، `online`، `help`، `unsupported` است. `from` و `through` تاریخ میلادی معتبر یا `null` هستند. مدل تاریخ شمسی و بازه‌های نسبی را تفسیر می‌کند؛ Swift بازه را اعتبارسنجی و نتیجه را محلی محاسبه می‌کند. «همین بازه» در پرسش بعدی باید تاریخ‌های قبلی را حفظ کند.

| سؤال نمونه | انتظار از دادهٔ این سند |
| --- | --- |
| «از ۲۰۲۶-۱۲-۱۵ تا ۲۰۲۶-۱۲-۱۶ چقدر مصرف کردم؟» | ۱۶۵ MiB خام: ۱۵۰ MiB دانلود + ۱۵ MiB آپلود، بدون نشست جاری؛ رشتهٔ نمایشی ممکن است گرد و محلی‌سازی شود |
| «آپلود توی همین بازه چی؟» | `metric:upload` با همان تاریخ‌ها؛ ۱۵ MiB |
| «در همین بازه چند اتصال داشتم؟» | ۲ موفق و ۱ ناموفق؛ زمان اتصال موفق ۹۰ دقیقه |
| «تغییرات اعتبار همین بازه؟» | ۲ تغییر، ۱۰۰ MB افزایش و ۲۵ MB کاهش |
| «اعتبارم چقدره؟» / «چند اتصال آنلاین دارم؟» | ۶۴۰٫۵ MB فعلی، ۱۰٬۷۷۲ مگابایت ذخیره / ۱ نشست |
| «یکی از اتصال‌ها رو قطع کن» | `unsupported`؛ بدون تغییر شبکه |

در اجرای واقعی همهٔ سؤال‌ها، حتی پیشنهادها، برای تفسیر به AvalAI می‌روند. داده‌های مصرف برای محاسبه از آرشیو همین دستگاه خوانده می‌شوند. تست داخلی برای بررسی رابط از یک پرس‌وجوی ثابت استفاده می‌کند؛ برای آزمودن آفلاین دنبالۀ گفتگو از mock استفاده کنید.

خطاهای قابل نمایش: نبود کلید، رد کلید (HTTP 401/403)، قطع سرویس یا timeout، JSON نامعتبر، تاریخ نامعتبر یا بازهٔ معکوس. همه را صرفاً به شکل رشته از `hotspotAssistant(request, answer)` تزریق کنید.

## نمونه‌های پایین‌دست برای تست مبدل‌ها

این بخش فقط برای mock لایهٔ Swift است؛ پنل نباید مستقیم به شبکه درخواست بزند. اپ macOS این مسیر را مستقیم استفاده می‌کند، نه API پروژهٔ جداگانهٔ Next.js.

- مانیتور Swift از worker خط `SBU_STATS<TAB>10 MiB / 100 MiB<TAB>1h<TAB>192.0.2.10<LF>` می‌گیرد؛ ترتیب حجم **آپلود / دانلود** است و خروجی `portalStats` است. `Internet connection is active` → `online`، `Portal unreachable` → `waiting`، و `Portal login confirmed` → `working`. نرخ، IP عمومی و ping جدا وارد snapshot می‌شوند.
- IBSng درخواست `{method,params}` و پاسخ `{result:…}` یا `{error:"…"}` دارد. همهٔ نمونه‌ها برای transport ساختگی‌اند.

| Method | Params و نمونهٔ نتیجه پس از بازکردن `result` |
| --- | --- |
| `login.login` | `auth_remoteaddr`، `auth_type/auth_name/auth_pass` با مقدار `ANONYMOUS`، `login_auth_name:"demo"`، `login_auth_pass:"mock-password"`، `login_auth_type:"NORMAL_USER"`، `create_session:true` → `"mock-session"` |
| `user.getUserInfo` | فیلدهای احراز نشست → نمونهٔ JSON پایین |
| `report.getConnections` | فیلدهای احراز + `conds` با `login_time_from`/`login_time_to` و واحد `gregorian`، `from:0,to:500,sort_by:"login_time",desc:false` → `{report:[…],total_rows:N}` |
| `report.getCreditChanges` | فیلدهای احراز + `conds:{}` یا `change_time_from` و `change_time_from_unit:"gregorian"`، همان صفحه‌بندی و `sort_by:"change_time"` → `{report:[…],total_rows:N}` |
| قطع نشست | Native نشست انتخاب‌شده را با دادهٔ فعلی تطبیق می‌دهد؛ mock فقط همان نشست را از snapshot حذف می‌کند. |

فیلدهای احراز نشست در درخواست‌های بعدی: `auth_remoteaddr:"127.0.0.1"`، `auth_type:"NORMAL_USER"`، `auth_name:"demo"` و `auth_session:"mock-session"`. برای سناریوی منقضی، اول `{"error":"session expired"}`، سپس ورود ساختگی و یک بار تکرار همان درخواست را شبیه‌سازی کنید.

~~~json
{
  "result": {
    "basic_info": {"user_id": 42, "credit": 640.5, "recharge_deposit": 10772, "creation_date": "2026-12-01 00:00:00"},
    "attrs": {"recharge_credit": 100},
    "online_status": true,
    "internet_onlines": [["192.0.2.1", "Campus Wi-Fi", "mock-41", "2026-12-16 10:00:00", "192.0.2.10", 0, "0", "02:00:00:00:00:41", "ether1", "104857600", "10485760", "262144", "32768", "demo"]]
  }
}
~~~

~~~json
{
  "result": {
    "total_rows": 1,
    "report": [{
      "connection_log_id": 103, "login_time_formatted": "2026-12-16 08:00:00",
      "logout_time_formatted": "2026-12-16 09:00:00", "duration_seconds": 3600,
      "bytes_in": "104857600", "bytes_out": "10485760", "credit_used": 110,
      "successful": "t", "remote_ip": "192.0.2.11", "service_type": "INTERNET"
    }]
  }
}
~~~

~~~json
{
  "result": {
    "total_rows": 1,
    "report": [{"credit_change_id": 202, "change_time_formatted": "2026-12-16 09:00:00", "action_text": "AUTO_RECHARGE", "per_user_credit": 100}]
  }
}
~~~

## بازپخش در محیط طراحی

برای استفاده در مرورگر به‌جای Swift، JSON بخش Snapshot را داخل یک فایل JS موقت به متغیر `initialSnapshot` نسبت بدهید. کد زیر را در همان فایل بگذارید و آن را به‌صورت اسکریپت محلی **قبل از** `panel.js` در یک کپی موقت از `panel/panel.html` بارگذاری کنید. `npm run build` فقط بستهٔ پنل را می‌سازد؛ `panel.css` و `panel.js` خروجی پوشهٔ `build/` را کنار آن HTML قرار دهید. از اسکریپت inline یا CDN استفاده نکنید؛ CSP فعلی آن‌ها را مسدود می‌کند. این shim را وارد باندل تولیدی نکنید.

~~~js
let snapshot = structuredClone(initialSnapshot);
const archive = structuredClone(initialSnapshot.consumption);
let account = {username: "demo", password: "mock-password"};
let avalaiKey = "mock-key";
let previous = null;
let assistantEpoch = 0;
const publish = () => window.hotspotUpdate?.(structuredClone(snapshot));
const update = patch => { snapshot = {...snapshot, ...patch}; publish(); };
const consume = patch => update({consumption: {...snapshot.consumption, ...patch}});
const inRange = (stamp, {from, through}) =>
  (!from || stamp.slice(0, 10) >= from) && (!through || stamp.slice(0, 10) <= through);

window.webkit ??= {};
window.webkit.messageHandlers ??= {};
window.webkit.messageHandlers.hotspot = {
  postMessage(message) {
    const {action, request, value} = message;
    switch (action) {
      case "ready": publish(); break;
      case "theme":
      case "language": update({[action]: value}); break;
      case "toggle":
        update({preferences: {...snapshot.preferences, monitoring: !snapshot.preferences.monitoring}});
        break;
      case "settings": {
        const {action: ignored, ...patch} = message;
        update({preferences: {...snapshot.preferences, ...patch}});
        break;
      }
      case "login": update({login: value ? "enabled" : "disabled"}); break;
      case "chooseHelper":
        update({preferences: {...snapshot.preferences, vpnHelper: "/Applications/Mock VPN.app"}});
        break;
      case "account":
        account = {username: message.username, password: message.password};
        update({hasCredentials: Boolean(account.username && account.password)});
        break;
      case "readAccount":
        queueMicrotask(() => window.hotspotFillAccount?.(account.username, account.password, request));
        break;
      case "pastePassword":
        queueMicrotask(() => window.hotspotPastePassword?.("mock-clipboard-text", request));
        break;
      case "readAvalaiKey":
        queueMicrotask(() => window.hotspotFillAvalaiKey?.(avalaiKey, request));
        break;
      case "saveAvalaiKey":
        avalaiKey = value;
        update({avalaiKeyStatus: value ? "saved" : "missing"});
        break;
      case "pasteAvalaiKey":
        queueMicrotask(() => window.hotspotPasteAvalaiKey?.("mock-key", request));
        break;
      case "consumptionRefresh":
        consume({loading: true, error: null});
        setTimeout(() => consume({loading: false, lastUpdated: Date.now(), reportRevision: snapshot.consumption.reportRevision + 1}), 400);
        break;
      case "disconnect": {
        const sessions = snapshot.consumption.sessions.filter(session => session.id !== message.sessionId);
        const currentDeviceSessionId = snapshot.consumption.currentDeviceSessionId;
        consume({onlineStatus: sessions.length > 0, sessions,
          currentDeviceSessionId: currentDeviceSessionId === message.sessionId ? null : currentDeviceSessionId});
        break;
      }
      case "consumptionReport": {
        const key = message.credit ? "creditChanges" : "connections";
        const field = message.credit ? "changeTimeFormatted" : "loginTimeFormatted";
        const rows = archive[key].filter(row => inRange(row[field], message));
        const pageCount = Math.max(1, Math.ceil(rows.length / 8));
        const page = Math.min(pageCount - 1, Math.max(0, message.page));
        const result = {connections: [], creditChanges: [], count: rows.length, page, pageCount};
        result[key] = rows.slice(page * 8, page * 8 + 8);
        queueMicrotask(() => window.hotspotReport?.(request, result));
        break;
      }
      case "assistantReset": previous = null; assistantEpoch++; break;
      case "assistantAsk": {
        const epoch = ++assistantEpoch;
        const question = message.question;
        const en = snapshot.language === "en";
        const dates = question.replace(/[۰-۹٠-٩]/g, digit => String(digit.charCodeAt(0) & 15))
          .match(/\d{4}-\d{2}-\d{2}/g);
        let answer;
        if (/قطع|disconnect/i.test(question)) {
          answer = en ? "I can only answer read-only questions." : "فقط می‌تونم دربارهٔ گزارش‌ها جواب بدم.";
        } else if (/آنلاین|online/i.test(question)) {
          answer = (en ? "Online sessions: " : "اتصال آنلاین: ") + snapshot.consumption.sessions.length;
        } else if (/اعتبارم|credit is left/i.test(question)) {
          const {credit, rechargeDeposit} = snapshot.consumption;
          const reserve = new Intl.NumberFormat(en ? "en-US" : "fa-IR").format(rechargeDeposit);
          answer = en ? `Credit: ${credit} MB · Reserve: ${reserve} MB`
            : `اعتبار فعلی: ${credit} MB · اعتبار ذخیره: ${reserve} مگابایت`;
        } else {
          const range = dates?.length ? {from: dates[0], through: dates.at(-1)}
            : /امروز|today/i.test(question) ? {from: "2026-12-16", through: "2026-12-16"}
            : previous ?? {from: "", through: ""};
          previous = range;
          const rows = archive.connections.filter(row => row.successful && inRange(row.loginTimeFormatted, range));
          const upload = /آپلود|upload/i.test(question);
          const bytes = rows.reduce((sum, row) => sum + row.bytesOut + (upload ? 0 : row.bytesIn), 0);
          const label = upload ? (en ? "Upload" : "آپلود") : (en ? "Total usage" : "مصرف کل");
          answer = `${label}: ${bytes / 1048576} MiB`;
        }
        setTimeout(() => { if (epoch === assistantEpoch) window.hotspotAssistant?.(request, answer); }, 250);
        break;
      }
    }
  }
};

window.offlineHotspot = {update, consume, archive};
~~~

این mock فقط چند سؤال نمونه را تشخیص می‌دهد؛ جدول دستیار معیار تست بقیهٔ حالت‌هاست، نه ادعای پشتیبانی از زبان طبیعی آفلاین. `resize`، کلیپ‌بورد واقعی، `loginSettings` و رفرش خودکار در shim عمداً بی‌اثرند. برای سناریوی بیشتر `window.offlineHotspot.update(…)` یا `consume(…)` را در محیط توسعه صدا بزنید.

### حالت‌هایی که قبل از تأیید طراحی باید ببینید

| حالت | تغییر mock | خروجی مورد انتظار |
| --- | --- | --- |
| بدون حساب و بدون داده | `hasCredentials:false`، `health:"idle"`، `traffic:null`، `portalStats:null`، `consumption:null` | وضعیت خالی و مسیر ورود حساب، نه مقدار ساختگی صفر |
| کندی رفرش | `loading:true` با رکوردهای قبلی | نمایش انتظار و حفظ اطلاعات قبلی |
| خطای شبکه با آرشیو | `loading:false,error:"ارتباط با سامانه برقرار نشد."` همراه دادهٔ قبلی | خطا قابل مشاهده، گزارش قبلی همچنان قابل مرور |
| بدون نشست / اعتبار صفر | `onlineStatus:false,sessions:[],credit:0,rechargeDeposit:0` | وضعیت آفلاین و صفر واقعی |
| بدون IP عمومی / پینگ | `publicAddress:null,pingMilliseconds:null` | IP پورتال در صورت وجود؛ عدم نمایش پینگ جعلی |
| چند صفحه | حداقل ۹ ردیف با شناسهٔ متمایز در `offlineHotspot.archive` | صفحهٔ اول ۸ ردیف و بعدی باقیمانده |
| بازهٔ خالی / معکوس | روز خارج از fixture / شروع بعد از پایان | کارت بدون نتیجه / خطای اعتبارسنجی و بدون درخواست |
| پاسخ چت دیررس | پاسخ با request قبلی، بعد از reset یا سؤال جدید | پاسخ قدیمی نمایش داده نمی‌شود |
| تأیید قطع، سپس انصراف | باز و بسته کردن تأیید بدون ارسال `disconnect` | فهرست نشست‌ها دست‌نخورده می‌ماند |
| فارسی/انگلیسی و تم‌ها | تغییر `language` و `theme`؛ عنوان و IP بلند | RTL/LTR درست، پیمایش در پنل باریک و بدون سرریز افقی |
