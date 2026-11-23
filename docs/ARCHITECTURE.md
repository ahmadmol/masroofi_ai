# Masroofi AI — Architecture Document (Script 01)

## 1. Overview
تطبيق **مصروفي (Masroofi AI)** مبني وفق مبادئ **Clean Architecture** المعدلة لتناسب تطبيقات Flutter الحديثة، مع التركيز الصارم على:
- العمل محلياً دون أي خادم خارجي أو اتصال بالإنترنت في هذه المرحلة.
- عدم استخدام أي محرك قاعدة بيانات تقليدي (No SQLite / Drift / Hive / Isar / Firestore / Supabase).
- التخزين الآمن والموثوق للأحداث والإعدادات عبر الملفات المشفرة بالتحقق الرياضي (JSON / JSONL).

---

## 2. Layered Structure

```
lib/
├── app/                      # طبقة التطبيق الأساسية
│   ├── bootstrap.dart        # تهيئة الويدجتس وتشغيل التطبيق
│   ├── masroofi_app.dart     # MaterialApp.router وإعدادات RTL والسمات
│   ├── router/               # توجيه الصفحات عبر GoRouter
│   │   ├── app_router.dart   # StatefulShellRoute للفروع الأربعة والحماية
│   │   └── route_names.dart  # مسارات التنقل الثابتة
│   └── theme/                # سمات المظهر (Material 3 + Liquid Glass)
│       └── app_theme.dart    # lightTheme & darkTheme
├── core/                     # المكونات المشتركة
│   ├── design_system/        # نظام التصميم
│   │   ├── components/       # مكونات الويدجتس القابلة لإعادة الاستخدام
│   │   └── tokens/           # قيم الألوان، المسافات، الحواف، الخطوط
│   ├── money/                # محرك العملات والحسابات المالية
│   │   ├── currency_era.dart # العصر المالي (جديدة / قديمة)
│   │   ├── money_amount.dart # تخزين المبالغ بالقروش السورية كعدد صحيح
│   │   ├── money_formatter.dart # التنسيق العربي مع علامة العملة
│   │   └── money_parser.dart    # التحليل الدقيق للأرقام المشرقية والمغربية
│   └── storage/              # طبقة التخزين المحلي الآمنة
│       ├── app_directories.dart   # مسار Application Support الآمن
│       ├── atomic_json_file.dart  # الكتابة الذرية مع النسخ الاحتياطي
│       ├── event_envelope.dart    # مغلف الحدث المالي مع بصمة SHA-256
│       ├── local_event_store.dart # متجر الأحداث التراكمي (Append-only JSONL)
│       ├── storage_failure.dart   # تصنيف الأخطاء والاستثناءات
│       └── storage_version.dart   # إصدارات المخطط التخزيني
└── features/                 # الميزات الوظيفية
    ├── accounts/             # ميزة الحسابات والمحافظ
    ├── dashboard/            # لوحة التحكم والرئيسية
    ├── onboarding/           # خطوات التهيئة الأولية الثلاث
    ├── reports/              # التقارير المالية والتحليلات
    ├── settings/             # الإعدادات والتفضيلات المحلية
    ├── transactions/         # سجل الحركات المالية
    └── voice_capture/        # واجهة التسجيل الصوتي الذكي (توضيحية للمرحلة 3)
```

---

## 3. State Management (Flutter Riverpod)
- تم اعتماد **Flutter Riverpod 3.5.0** كحل رسمي وحيد لإدارة الحالة وحقن الاعتماديات (DI).
- نمط المتحكم: `AsyncNotifier` و `AsyncNotifierProvider` في إدارة حالة الإعدادات (`SettingsController`).
- إمكانية استبدال المستودعات للاختبار: استخدام `overrideWithValue` لحقن المستودعات الاختبارية والمجلدات المؤقتة بسلاسة وسرعة فائقة.

---

## 4. Routing Architecture (GoRouter)
- استخدام `GoRouter 18.1.4`.
- اعتماد `StatefulShellRoute.indexedStack` للمحافظة على حالة وتاريخ التصفح في الفروع الأربعة:
  1. **الرئيسية (`/`)**: نظرة عامة ومقاييس سريعة.
  2. **السجل (`/transactions`)**: سجل العمليات التاريخية.
  3. **التقارير (`/reports`)**: التحليلات والرسوم البيانية.
  4. **أموالي (`/accounts`)**: المحافظ النقدية، الحسابات، والديون.
- حماية التوجيه (`redirect`): التحقق الصارم من حالة إتمام التهيئة (`onboardingCompleted`). يتم توجيه المستخدم تلقائياً إلى `/onboarding` إذا لم يكمل التهيئة.

---

## 5. Storage Design (Event Sourcing & Atomic JSON)
1. **الإعدادات والتفضيلات**:
   - تحفظ كملف JSON وحيد داخل المجلد الآمن: `settings.json`.
   - يتم التعامل معه عبر `AtomicJsonFile` الذي يكتب في `.tmp` أولاً مع تفريغ فوري للقرص (flush: true)، ثم ينقل الملف ويحتفظ بـ `.bak` لمنع أي فقد للبيانات عند انقطاع مفاجئ للطاقة.
2. **سجل الأحداث المالية (Event Store)**:
   - مبني وفق نمط **Event Sourcing** التراكمي.
   - ملفات مقاطع JSONL غير قابلة للتعديل (`segment-000001.jsonl`).
   - كل حدث يحتوي على: `eventId`, `streamId`, `sequenceNumber`, `idempotencyKey`, وبصمة كانونية مشفرة بـ `sha256Hash`.
