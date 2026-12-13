# مصروفي — Masroofi

> **قول شو صرفت بلهجتك، ومصروفي بيفهم ويسجّل ويحسبلك كل شي.**
>
> **English summary** — Masroofi is a voice-first personal finance app for Syrian users, built with Flutter. Speak in Syrian Arabic, review the transactions, and save them **locally on your phone**. Voice entry uses Gemini when configured and can fall back to Android speech recognition and local parsing. The app tracks accounts, budgets, debts, and savings circles, with spending reports, integer-based money handling, and encrypted backups.
>
> **Status** — Under active development.

<p align="center">
  <b>Flutter · Riverpod 3 · Gemini (free tier) · Android widget & Quick Settings tile · Local storage & optional encrypted backup</b>
</p>

---

## ✨ الميزات

| | |
| --- | --- |
| 🎙️ **إدخال صوتي ذكي** | زر مركزي يفتح بطاقة زجاجية عائمة تسمعك فوراً. قل «دفعت تكسي عشرين ألف وأكلت شاورما بعشرة» ← عمليتان جاهزتان للمراجعة والحفظ. |
| 🤖 **ذكاء اصطناعي مجاني** | Gemini Flash‑Lite يفرّغ الصوت ويحلله باللهجة السورية في طلب واحد ويختار التصنيف والحساب والتاريخ («مبارح»). |
| 🛑 **إيقاف طبيعي** | زر إيقاف، أو قل «خلص/وقف/stop» (التعرف المباشر)، أو اسكت ثانيتين (تسجيل الذكاء الاصطناعي). |
| 📴 **يعمل بلا إنترنت** | بدون مفتاح أو بلا شبكة: التعرف على الكلام في الهاتف + محلل محلي قطعي (35+ سيناريو سوري مختبر). يمكن إعادة التسجيل في الجلسة نفسها. |
| 🏠 **من خارج التطبيق** | أداة شاشة رئيسية «سجّل مصروف» + بلاطة في الإعدادات السريعة + اختصار عند الضغط المطوّل — تفعيل/تعطيل من الإعدادات. |
| 💰 **العملات** | الليرة السورية الجديدة والدولار الأمريكي، مع حسابات ومجاميع لكل عملة. تبقى الحركات القديمة محفوظة بقيمتها. |
| 📊 **تقارير** | يومي / أسبوعي / شهري / سنوي، تقويم حراري للشهر، اضغط على أي يوم لتفاصيله، توزيع التصنيفات ومقارنة بالفترة السابقة. |
| 👛 **أموالي** | الحسابات (كاش، محفظة إلكترونية…)، صافي الثروة والكاش، الديون والسلف (لي/علي وسلف العمل)، الميزانيات، **الجمعيات**، وإدارة التصنيفات. |
| 🔔 **إشعارات** | إشعار فوري بكل مصروف/دخل/سحب مع الرصيد المتبقي، تنبيهات الميزانيات والديون، ودعم Firebase Cloud Messaging اختياري. |
| 🔒 **خصوصية** | سجل أحداث محلي بسلامة SHA‑256، قفل PIN، نسخ محلية، و[نسخ سحابي مشفّر اختياري](docs/CLOUD_BACKUP.md) عبر Supabase. |

## 🎙️ كيف يعمل الصوت

```
                ┌─────────────── مع مفتاح Gemini (افتراضي) ───────────────┐
 Mic ─► WAV 16k ─► Gemini Flash‑Lite (صوت + تعليمات + تصنيفاتك + حساباتك)
                    └─► JSON منظم {transcript, items[type, amount, era, category, account, day_offset, note]}
                ┌─────────────── بدون مفتاح / بلا شبكة ────────────────┐
 Mic ─► Android SpeechRecognizer (ar‑SY → ar‑JO → ar‑LB …، نص حي، كلمة «خلص»)
        └─► Gemini نصي (إن توفر) أو المحلل المحلي القطعي
                                   ▼
            بطاقات مراجعة قابلة للتعديل ─► تأكيد ─► دفتر محلي (Idempotent)
```

- **العملة في الصوت:** النموذج يُرجع الرقم كما قيل مع رمز العملة والحقبة. يقبل مصروفي الدولار والليرة السورية الجديدة في الحركات الجديدة.
- **احتياط النماذج:** `gemini-3.5-flash-lite` ← `gemini-3.1-flash-lite` ← `gemini-2.5-flash-lite` تلقائياً عند عدم التوفر.
- **أخطاء مفهومة:** مفتاح غير صالح، حد الاستخدام، منطقة غير مدعومة، انقطاع الشبكة — كلها برسائل عربية وخيار «تعرّف بالهاتف» أو «اكتبها».
- **الحفظ بالتأكيد:** راجع المبلغ والنوع والتصنيف والحساب والتاريخ في بطاقة التسجيل، ثم أكّد الحفظ أو أعد التسجيل.

### الحصول على مفتاح مجاني

1. افتح <https://aistudio.google.com/apikey> وسجّل الدخول بحساب Google.
2. **Create API key** ← انسخه.
3. في التطبيق: **الإعدادات ← الذكاء الاصطناعي والصوت ← الصق ← اختبار وحفظ**.

المفتاح يُحفظ على الهاتف فقط ولا يُرسل إلا إلى Google. يمكن أيضاً تضمين مفتاحك الشخصي في بنائك الخاص:
`flutter run --dart-define=GEMINI_API_KEY=xxxx` (لا تنشر APK يحوي مفتاحك).

> ملاحظة: Google أضافت سوريا إلى المناطق المدعومة لـ Gemini API مؤخراً. إن ظهرت رسالة «غير متاحة من منطقتك» يبقى التعرف المباشر والمحلل المحلي متاحين.

## 🎨 نظام التصميم

دمج لغتي تطبيقي **إحسان (Zad)** و**المدرسة**: زمردي عميق مع لمسات ذهبية وخلفية كريمية، حدود 1px وظلال شبه خفية، تدرج ثلاثي للبطاقة البطلة والأزرار، شريط تنقل عائم بزر صوت مركزي، أيقونات بحاويات مصبوغة، خط Cairo، ووضع داكن مصمم بشكل مستقل. التفاصيل في [`docs/DESIGN_SYSTEM.md`](docs/DESIGN_SYSTEM.md).

## 🧱 البنية

```
lib/
├─ app/                 # MaterialApp, router, AppShell (nav + voice + home-entry actions)
├─ core/
│  ├─ design_system/    # tokens (colors, finance ThemeExtension, type, motion, shadows) + components
│  ├─ ledger/           # event-sourced projection (accounts, transactions, debts, budgets…)
│  ├─ money/            # integer qirsh math, Syrian old/new rule, formatting
│  ├─ notifications/    # in-app center, per-transaction system alerts, FCM adapter
│  ├─ platform/         # HomeEntryBridge (widget / QS tile / shortcut channel)
│  └─ storage/          # atomic JSON files + SHA-256 chained JSONL event store
└─ features/
   ├─ voice_capture/    # GeminiClient, VoiceAnalysisService, LiveSpeechService, session controller, glass sheet
   ├─ dashboard/ transactions/ reports/ accounts/ debts/ budgets/ categories/ savings_circles/
   └─ settings/ onboarding/ backup_restore/ cloud_backup/ widgets_sync/
android/app/src/main/kotlin/…  # VoiceWidgetProvider, VoiceTileService, HomeEntryChannel
```

## 🚀 التشغيل

المتطلبات: Flutter 3.44+ / Dart 3.12+، Android API 26+.

```bash
cp lib/firebase_options.dart.example lib/firebase_options.dart   # قيم تجريبية تكفي لـ qa
flutter pub get
flutter run --flavor qa --target lib/main_qa.dart                 # نسخة التجربة
flutter build apk --release --flavor prod                         # يتطلب google-services.json الحقيقي
```

### الاختبارات

```bash
flutter analyze
flutter test
```

## 🤝 المساهمة

الاقتراحات والتحسينات مرحب بها — خاصة عينات صوتية من لهجات سورية مختلفة لتحسين التعليمات والمحلل المحلي. افتح Issue أو Pull Request.

## 📄 الرخصة والخطوط

الكود: لم تُحدَّد الرخصة بعد (أضف ملف `LICENSE` قبل النشر). خط Cairo مرخّص بـ SIL Open Font License 1.1 (`assets/fonts/OFL.txt`).
