# مصروفي AI — التوثيق التقني والمنتجي للحالة المنفّذة

**المرجع** · نسخة المصدر `1.0.0+13` في `D:\FlutterProjects\masroofi_ai`، مراجعة 20 نوفمبر 2026، بتوقيت دمشق. يصف المرجع ما تفعله الشيفرة الحالية وما أثبتته سجلات الجودة المؤرخة. جميع أمثلة المبالغ والسجلات في الشرح اصطناعية. تعرض نتائج الصوت مقاييس مجمّعة من تقارير الاختبار دون نسخ التسجيلات أو نصوص نتائجها الخام.

## الفهرس

1. [المنتج وهويته](#product)
2. [بنية المشروع وبيئة البناء](#structure)
3. [المعمارية وتدفق البيانات](#architecture)
4. [الشاشات والتنقل](#screens)
5. [نظام التصميم وتجربة الاستخدام](#design)
6. [المحرك المالي](#finance)
7. [التسجيل والتعرّف الصوتي المحلي](#voice)
8. [الإدخال بجملة](#text-entry)
9. [التخزين والاستعادة والتصدير](#storage)
10. [الخصوصية والأمان وFirebase](#security)
11. [رحلات الاستخدام](#journeys)
12. [الجودة والاختبارات والأداء](#qa)
13. [جرد الميزات وحالتها](#features)
14. [المرجع التقني وتتبع المصدر](#reference)
15. [حدود الإثبات](#verification)

<a id="product"></a>

## 1. المنتج وهويته

**مصروفي** هو تطبيق Android عربي لإدارة المال الشخصي للمستخدم السوري. يعرض Launcher الاسم **Masroofi AI** ويضبط Flutter عنوان التطبيق على «مصروفي» واللغة على `ar_SY`. نقطة البدء دفتر محلي يتابع النقد والمحافظ والحسابات الأخرى، ويجمع المصروف والدخل والتحويل، والديون والسلف، والميزانيات الشهرية حسب التصنيف، والالتزامات المتكررة. تساعده التقارير على الإجابة عن أسئلة مثل كم أنفق اليوم، وما التصنيفات الأكثر إنفاقاً، وما المتبقي من الدين أو الميزانية. إعداد التطبيق وإنشاء حساب مالي محلي عمليتان مستقلتان عن أي هوية دخول شبكية. [جذر التطبيق](../lib/app/masroofi_app.dart#L11) · [Android Manifest](../android/app/src/main/AndroidManifest.xml#L6)

يراعي المنتج اختلاف تسميات الليرة السورية في الكلام اليومي ويستخدم الليرة الجديدة للإدخال المالي والعرض التشغيلي. يمكن تسجيل الحركة بنموذج رقمي أو بجملة عربية أو بتسجيل صوتي. يحول ASR التسجيل محلياً إلى نص، ثم يقترح محلل حتمي بنية مالية قابلة للتعديل. يبقى التأكيد بيد المستخدم. تُعرض الأرصدة المجهولة صراحة، ويُفصل التحويل الداخلي عن دخل المستخدم ومصروفه. ميزة التطبيق العملية هي اجتماع هذه السلوكيات مع العربية وRTL ودفتر قابل للمراجعة والاستعادة. [الرئيسية](../lib/features/dashboard/presentation/dashboard_screen.dart#L130) · [المحلل](../lib/features/voice_capture/domain/arabic_financial_parser.dart#L53) · [الإسقاط المالي](../lib/core/ledger/ledger_projection.dart#L215)

**Offline-first** يعني أن إنشاء الحسابات والحركات، الحسابات والتقارير، الإدخال بجملة، النسخ الاحتياطي والتصدير تعمل بملفات الجهاز. يعمل فكّ الصوت دون اتصال بعد توفر حزمة نموذج صالحة. الاتصال مطلوب لجلب ملفات النموذج، ولتسجيل الإشعارات السحابية واستقبالها عند الموافقة. يبقى قبول دقة الصوت باللهجة السورية مفتوحاً بحالة `BLOCKED_ASR_ACCURACY`. القياس البشري الموثّق منفصل عن نجاح اختبارات المحلل النصي. [مدير النموذج](../lib/features/voice_capture/data/asr_model_manager.dart#L63) · [قبول الإصدار +13](PRODUCT_UPGRADE_1_0_0_13.md#L27)

| هوية النسخة | مصدر الإثبات |
| --- | --- |
| Package `masroofi_ai`، VersionName `1.0.0`، BuildNumber/VersionCode `13` في المصدر | [pubspec.yaml](../pubspec.yaml#L19) · [تمرير الإصدار إلى Gradle](../android/app/build.gradle.kts#L18) |
| Application ID وnamespace `com.masroofi.masroofi_ai` | [Gradle](../android/app/build.gradle.kts#L8) |
| فرع المشروع وGit Commit | مجلد المصدر المقدم يخلو من بيانات `.git` القابلة للقراءة، وأعاد `git status` أن المسار خارج أي مستودع. الفرع وHEAD غير متاحين. الحقل `revision` في `.metadata` يخص SDK/قالب Flutter. |
| الإصدار على الهاتف | السجل التاريخي بتاريخ 19 نوفمبر 2026 يوثّق +13. لم تُفحص حالة أي هاتف أثناء إعداد الوثيقة. [سجل التسليم](PRODUCT_UPGRADE_1_0_0_13.md#L58) |

<a id="structure"></a>

## 2. بنية المشروع وبيئة البناء

```text
masroofi_ai/
├── pubspec.yaml, pubspec.lock, analysis_options.yaml, .metadata
├── lib/
│   ├── main.dart, firebase_options.dart
│   ├── app/                       # bootstrap، MaterialApp، GoRouter، ThemeData
│   ├── core/
│   │   ├── audio/                 # عقود التسجيل والتفريغ والأخطاء
│   │   ├── design_system/         # components وtokens
│   │   ├── ledger/                # أنواع الأحداث، المفاتيح، الإسقاط وProvider القراءة
│   │   ├── money/                 # القيمة الصحيحة، الحقبة، التحليل والتنسيق
│   │   ├── notifications/         # تنبيهات مشتقة محلياً ومحوّل FCM
│   │   ├── security/              # القفل وPIN وتشفير حزمة النسخ
│   │   └── storage/               # JSONL وAtomicJsonFile والمسارات وأخطاء التخزين
│   └── features/
│       ├── dashboard/, onboarding/, reports/   # واجهات تجمع بيانات الوحدات
│       ├── accounts/, transactions/, categories/ # الحسابات والحركات والتصنيفات
│       ├── debts/, budgets/, obligations/        # الدين والسداد والميزانية والالتزام
│       ├── voice_capture/                        # تسجيل وASR ومراجعة ومسودات وتشخيص
│       ├── quick_entry/                          # نموذج القوالب ومستودعها
│       └── settings/, backup_restore/           # التفضيلات والخصوصية والنسخ والتصدير
├── android/
│   ├── settings.gradle.kts, build.gradle.kts, gradle.properties, gradle/wrapper/
│   └── app/
│       ├── build.gradle.kts
│       └── src/{main,debug,profile,test}/         # Manifest وKotlin وres واختبار Robolectric
├── models/arabic_asr/              # ملفات Whisper Tiny محلية في مساحة العمل
├── test/{core,features}/           # اختبارات Dart وFlutter، مع widget_test.dart
├── tool/                           # أدوات قياس الصوت وتوثيق الحالة السابقة
├── docs/evidence/                  # نتائج QA التاريخية
└── .dart_tool/, build/, build_local/, build_old/  # مخرجات وأدلة ولقطات سابقة
```

تحتوي الوحدات المالية والصوتية على مجلدات `domain` للنماذج والعقود أو التحليل و`data` للمستودعات والمحوّلات و`presentation` للشاشات والمتحكمات حسب الحاجة. `obligations` تعرض المحرر، ويتولى تبويب الميزانيات عرضها. `quick_entry` يقدم إدارة القوالب برمجياً ويدخل في الـProjection، وتفتقر الواجهة الحالية إلى مدخل قوالب. مصدر التطبيق الحي في الشجرة العليا `lib/` و`android/app/src/`. تحفظ بعض مجلدات المخرجات نسخاً زمنية تفيد في إثبات النتائج السابقة.

| إعداد | القيمة المثبتة |
| --- | --- |
| Flutter / Dart المستخدمان في مساحة العمل | Flutter Stable `3.44.5`، Dart `3.12.2` بحسب `.dart_tool/version` وبيانات SDK المحلية. قيد التطبيق `^3.12.2`. يطلب Lockfile ‏Dart `>=3.12.2 <4.0.0` وFlutter `>=3.44.0`. [.metadata](../.metadata) · [pubspec.lock](../pubspec.lock#L685) |
| Android Toolchain | Gradle Wrapper `9.1.0`، AGP `9.0.1`، Kotlin `2.3.20`، Google Services plugin `4.4.2`، Java/Kotlin target 17. يعين Gradle القيم من Flutter Extension المحلية: ‏compileSdk وtargetSdk ‏36، ‏minSdk ‏24، ‏NDK `28.2.13676358`. [settings.gradle.kts](../android/settings.gradle.kts) · [app build](../android/app/build.gradle.kts) · [Wrapper](../android/gradle/wrapper/gradle-wrapper.properties) |
| Build variants | `main` مشترك، وManifest لكل من Debug وProfile يصرح بـInternet أيضاً، وRelease يستخدم `signingConfigs.debug`. الـRoot Gradle يوجه المخرجات إلى `build/`. Android هو هدف البناء الظاهر في هذه النسخة. [Gradle](../android/build.gradle.kts) · [Release](../android/app/build.gradle.kts#L25) |
| Assets | `uses-material-design: true`. لا يعرّف Pubspec ملفات أصول أو خطوط حية. أيقونات Launcher وواجهات الإقلاع الفاتحة والداكنة تحت `android/app/src/main/res/`. ملفات ONNX وtokens الموجودة في `models/arabic_asr/` حزمة تطوير محلية، وهاتف الإنتاج يبحث عن حزمته في مجلد دعم التطبيق. [Pubspec](../pubspec.yaml#L68) · [المحرك](../lib/features/voice_capture/data/on_device_speech_engine.dart#L241) |
| إعدادات النظام | `local.properties` يوصل Gradle إلى SDK محلي. `firebase_options.dart` مخرجات إعداد FlutterFire، وملف Google Services يخص Android. `analysis_options.yaml` يستورد Flutter Lints. قيم إعداد Firebase غير منقولة. [إعداد Loader](../android/settings.gradle.kts#L1) · [Lint](../analysis_options.yaml) |

| اعتماد مباشر في Pubspec | قيده واستخدامه |
| --- | --- |
| `flutter` و`flutter_localizations` | SDK، Material 3 وتعريب Material/Widgets/Cupertino |
| `flutter_riverpod ^3.5.0` و`go_router ^18.1.4` | حقن الاعتماديات والحالة، والملاحة والتحويل التلقائي |
| `path_provider ^2.1.6` و`path ^1.9.1` | مجلدات التطبيق وعمليات المسارات |
| `uuid ^4.6.0` و`crypto ^3.0.8` | هويات الأحداث والكيانات، SHA-256 وHMAC واشتقاق مفاتيح النسخة |
| `intl ^0.20.2` و`cupertino_icons ^1.0.8` | تنسيق التواريخ/الأرقام، وحزمة أيقونات Cupertino مصرح بها |
| `record ^7.2.0` و`sherpa_onnx ^2.0.1` | تسجيل WAV وتشغيل ASR محلياً عبر bindings أصلية |
| `firebase_core ^5.2.0` و`firebase_messaging ^17.1.0` | تهيئة Firebase عبر Dart عند استخدام طبقة FCM |
| اعتمادات التطوير | SDK `flutter_test`، `flutter_lints ^6.0.0`، و`firebase_core_platform_interface ^8.2.0` للحزم الاختبارية. Android ‏JUnit ‏4.13.2 وRobolectric ‏4.14.1 وFirebase Messaging ‏26.0.2 لاختبار startup. |

الإصدارات المحلولة تطابق الأرقام الأساسية أعلاه لكل اعتماد مستضاف مباشر، باستثناء `cupertino_icons` الذي حُلّ إلى `1.0.9` تحت قيد `^1.0.8`. يحفظ `pubspec.lock` الأرقام الانتقالية أيضاً.

[التصريحات](../pubspec.yaml#L30) · [الإصدارات المحلولة والاعتمادات الانتقالية](../pubspec.lock) · [اعتمادات اختبار Android](../android/app/build.gradle.kts#L36)

<a id="architecture"></a>

## 3. المعمارية وتدفق البيانات

التنظيم **Feature-based**، وفصل المسؤوليات عملي بين Widget وNotifier/Use Case وRepository وملفات محلية. يظهر **Event Sourcing** في الدفتر مع فصل واجهة الأوامر عن `LedgerReadModel` المشتق، وهو فصل قراءة/كتابة على مستوى التطبيق. تستدعي واجهات، منها محرر الحركة، المستودع مباشرة، وتستورد وحدة الإسقاط نماذج الميزات، ويعتمد المستودع الافتراضي للحسابات على إعدادات التهيئة. لذا يصف الرسم الاعتماديات الموجودة التي تتجاوز حدود طبقات Clean Architecture النظرية. [المحرر](../lib/features/transactions/presentation/transaction_editor_screen.dart#L141) · [الإسقاط](../lib/core/ledger/ledger_projection.dart#L14) · [مستودع الحسابات](../lib/features/accounts/data/event_sourced_accounts_repository.dart#L123)

```mermaid
flowchart TB
  Boot["main → bootstrap → ProviderScope"] --> App["MasroofiApp · ar_SY · Theme · AppLockGate"]
  App --> Router["GoRouter · indexedStack + Root Navigator"]
  Router --> UI["واجهات الميزات · حالة النماذج المحلية"]
  UI --> Commands["Repositories · ConfirmVoiceCandidatesUseCase"]
  UI --> VC["VoiceCaptureController / VoiceDrafts"]
  VC --> ASR["Recorder → Sherpa-ONNX → ArabicFinancialParser"]
  VC --> Commands
  Commands --> Store["LocalEventStore · JSONL"]
  Store --> Projection["LedgerNotifier → LedgerProjection"]
  Projection --> UI
  UI --> Settings["SettingsController → LocalAppSettingsRepository"]
  Settings --> Router
  Settings --> JSON["AtomicJsonFile"]
  Settings --> FCM["FirebasePushNotificationAdapter"]
  Settings --> Backup["BackupRestoreService"]
  Store --> Backup
  Projection --> Center["تنبيهات محلية مشتقة"]
  FCM --> Center
  Center --> UI
```

- **الإقلاع والحقن**. `bootstrap()` يهيئ Flutter وتنسيق تاريخ العربية، يفتح الدفتر قبل `runApp` ويحقنه في `ProviderScope` مع تهيئة المرجع العالمي لدعم الوصول. يبني `MasroofiApp` السمات من الإعدادات ويتابع تدفق التنبيهات، ثم يطبق RTL وإشارة تقليل الحركة وقفل التطبيق. خطأ تهيئة الدفتر غير المستعاد يمكن أن يمنع الوصول إلى `runApp`، بينما خطأ تهيئة تنسيق التاريخ يُتجاوز. [bootstrap.dart](../lib/app/bootstrap.dart#L11) · [masroofi_app.dart](../lib/app/masroofi_app.dart#L15)
- **عرض وحالة**. Riverpod يوصل Repositories وخدمات الصوت والتخزين ومحوّل الدفع، وتبني الواجهات حالات `AsyncValue` في تدفقات الإعدادات والدفتر والمسودات. الحالة العابرة، مثل الفلاتر والحقول والخطوة وحالة الزر، تبقى في Widget أو Notifier. يوفر `GoRouter` الفروع الأربعة في `StatefulShellRoute.indexedStack`، ويحفظ مكدس كل فرع. تستمع آلية `refreshListenable` للإعدادات قبل قرار التهيئة. [Router](../lib/app/router/app_router.dart#L20) · [LedgerNotifier](../lib/core/ledger/ledger_read_model_provider.dart#L11)
- **معالجة الأحداث**. يُسند المستودع payload مناسباً ومفتاح العملية ويستدعي `append`. يخصص المتجر sequence ويحسب Checksum ويفرّغ الكتابة ثم يبث الحدث. يقرأ `LedgerNotifier` كل الأحداث ويعيد بناء `LedgerReadModel` وينشر `AsyncData`. يشتق العرض الإجماليات من هذا النموذج. لا يوجد جدول أرصدة مستقل يجب مزامنته. تنظيف ذيل JSONL، وإعادة التحقق، وإعادة الإسقاط موضّحة في القسم 9. [append](../lib/core/storage/local_event_store.dart#L192) · [project](../lib/core/ledger/ledger_projection.dart#L409)
- **التزامن ودورة الحياة**. `LocalEventStore` و`AtomicJsonFile` يصفّان عمليات المثيل بـFuture/Completer، و`DebtsRepository` يستخدم قفلاً مشتركاً داخل العملية لتسلسل القراءة والتحقق والكتابة. المسودات تصفّ الكتابات والاستدلال، والمحرك يصفّ فكّ التسجيلات ويستخدم عاملاً على Android. رقم جيل الالتقاط ومعرّف الجلسة يمنعان نتيجة قديمة من استبدال نص جلسة أحدث. يزيل مراقبو الواجهة اشتراكاتهم ويُعاد قفل التطبيق عند العودة من الخلفية وفق الإعداد. ضمانات التسلسل داخل العملية. لا يحمل JSONL قفلاً موزعاً بين عمليات نظام مستقلة. [المتجر](../lib/core/storage/local_event_store.dart#L31) · [الديون](../lib/features/debts/data/debts_repository.dart#L63) · [المسودات](../lib/features/voice_capture/presentation/voice_drafts.dart#L29) · [المتحكم](../lib/features/voice_capture/presentation/voice_capture_controller.dart#L198) · [القفل](../lib/core/security/app_lock_gate.dart#L34)
- **الأخطاء**. تعرض الشاشات حالة التحميل أو الفراغ أو خطأ `AsyncValue` بحسب الموضع. تستخدم المحررات أخطاء حقول وSnackBar وحواجز حفظ، ويميز الصوت حالة غياب النموذج أو فشل التفريغ أو عدم وضوح الكلام. التخزين يرمي `StorageFailure` أو أخطاء تلف/مخطط، وترفض الاستعادة بيانات غير موثوقة وتدير التراجع. فشل مرشح صوتي واحد قد يترك مرشحين ناجحين محفوظين. [فشل التخزين](../lib/core/storage/storage_failure.dart) · [منطق التأكيد](../lib/features/voice_capture/domain/confirm_voice_candidates_use_case.dart#L39) · [الاستعادة](../lib/features/backup_restore/data/backup_restore_service.dart#L202)

```mermaid
sequenceDiagram
  actor U as المستخدم
  participant W as TransactionEditorScreen
  participant R as TransactionsRepository
  participant S as LocalEventStore
  participant P as LedgerNotifier
  participant V as الشاشة المراقبة
  U->>W: إدخال مبلغ واختيار النوع والحساب ثم تأكيد الحفظ
  W->>W: MoneyParser وفحص التصنيف أو وجهة التحويل
  W->>R: recordTransaction أو amendTransaction
  R->>S: append مع payload ومفتاح العملية
  alt مفتاح محفوظ سابقاً
    S-->>R: الحدث السابق
  else حدث جديد
    S->>S: sequence + checksum + append + flush
    S-->>P: eventStream
    S-->>R: الحدث المسجل
    P->>S: readAll مع فحص السلامة
    P->>P: LedgerProjection.project
    P-->>V: AsyncData وتحديث الحساب والسجل والتقارير
  end
  R-->>W: نتيجة الحفظ
  W-->>U: إغلاق المحرر وإشارة النتيجة
```

<a id="screens"></a>

## 4. الشاشات والتنقل

تسري `ar_SY` وRTL وسمات Material 3 وText Scaling للنظام على كل مكوّن داخل الجذر. الجداول تحدد استجابة الشاشات الفعلية: قوائم تمرير و`Wrap` وتمدد داخل الصفوف، وSheets تستوعب لوحة المفاتيح حسب الاستعمال.

### خريطة الملاحة

```mermaid
flowchart TD
  Launch["Android LaunchTheme → Bootstrap"] --> Gate["AppLockGate عند وجود PIN"]
  Gate --> Route["GoRouter"]
  Route --> |تهيئة غير مكتملة| Intro["/onboarding · ثلاث خطوات"]
  Intro --> |إنهاء أو تخطٍّ| Home["/ · الرئيسية"]
  Route --> |بعد التهيئة| Shell["أربعة فروع محفوظة"]
  Shell --> Home
  Shell --> Logs["/transactions · السجل"]
  Shell --> Reports["/reports · التقارير"]
  Shell --> Accounts["/accounts · أموالي"]
  Legacy["/records"] --> Logs
  Shell --> |الميكروفون| VoiceSheet["VoiceCaptureSheet · تسجيل"]
  Home --> |إضافة بجملة| TextSheet["VoiceCaptureSheet · نص"]
  Home --> VoiceScreen["/voice-capture · شاشة الصوت"]
  VoiceSheet --> Review["VoiceCandidatesReviewView"]
  TextSheet --> Review
  VoiceScreen --> Transcript["TranscriptionReviewView"]
  Transcript --> Review
  VoiceSheet --> Drafts["مسودات الصوت داخل السجل"]
  VoiceScreen --> Drafts
  Logs --> Drafts
  Drafts --> DraftEditor["محرّر المسودة"]
  DraftEditor --> VoiceScreen
  Home --> Day["تفاصيل اليوم"]
  Logs --> Day
  Home --> TxDetails["تفاصيل الحركة"]
  Logs --> TxDetails
  Day --> TxDetails
  TxDetails --> Tx["محرر حركة يدوية"]
  Day --> Tx
  Home --> Tx
  Logs --> Tx
  Accounts --> Cash["الحسابات → محرر حساب / التصنيفات"]
  Accounts --> Debts["الديون والسلف → محرر دين"]
  Debts --> Debt["/debts/:id → تعديل / سداد / تأكيد إلغاء"]
  Accounts --> Budgets["الميزانيات → محرر ميزانية / محرر التزام"]
  Budgets --> Tx
  Home --> Settings["/settings"]
  Accounts --> Settings
  Home --> Alerts["مركز التنبيهات"]
  Settings --> Alerts
  Settings --> Privacy["PIN / بيان الخصوصية"]
  Settings --> Recovery["نسخ / استعادة / تصدير"]
  Settings --> Diagnostics["تشخيص الصوت المشروط"]
```

المسارات النصية معرفة في `RouteNames`. تستخدم التفاصيل اليومية والتصنيفات ومحرر المسودة والتشخيص `Navigator.push / MaterialPageRoute` بلا مسار GoRouter. تستخدم المحررات والمراجعة السريعة وواجهات الخصوصية والنسخ مسارات إظهار مودالية. يبدل شريط القاع الفرع عبر `goBranch`، والضغط مجدداً على الفرع النشط يعيد موقع بدايته. يحوّل `/records` إلى `/transactions` مع الإبقاء على بقية URI. [المسارات](../lib/app/router/route_names.dart) · [التسجيل](../lib/app/router/app_router.dart#L27)

### شاشات الإقلاع والفروع وتفاصيل السجل

| الشاشة ومصدرها | ترتيب العناصر والبيانات والسلوك |
| --- | --- |
| إقلاع Android · LaunchTheme | خلفية الإقلاع الفاتحة/الداكنة حسب موارد Android، ثم Widget الجذر بعد تهيئة الدفتر. يحدد Manifest سمة الإقلاع وNormalTheme. تظهر حالات تحميل البيانات داخل الفروع. لا يوجد مسار Splash مستقل في GoRouter. [styles](../android/app/src/main/res/values/styles.xml) · [styles الداكنة](../android/app/src/main/res/values-night/styles.xml) · [bootstrap](../lib/app/bootstrap.dart#L11) |
| التهيئة `/onboarding` · `OnboardingScreen` | مؤشر بثلاث خطوات و`SafeArea` ثم ترحيب ومزايا، شرح الجديدة ومعادل القديمة، وأخيراً حقلا رصيد افتتاحي وميزانية شهرية اختياريان. يحتفظ Widget بالخطوة والحقول والأخطاء. «رجوع»، «متابعة»، «إنهاء»، و«تخطي حالياً». يُرفض مبلغ رقمي غير صالح في الحقل ويُحفظ `OnboardingDraft` وإكمال التهيئة. يحتفظ حقل الميزانية بقيمة تهيئة فقط. [المصدر](../lib/features/onboarding/presentation/onboarding_screen.dart#L47) |
| الرئيسية `/` · `DashboardScreen` | AppBar وهوية/تاريخ وتنبيهات وإعدادات، `AppBalanceCard` للرصيد وحركة الشهر، اختصارات مصروف ودخل وتحويل، «إضافة بجملة»، بطاقتا دخل ومصروف اليوم، حتى خمس حركات حديثة، وبطاقة شاشة الصوت الكاملة. مراقبة الإعدادات والدفتر ومعرّف/عدد التنبيهات. الضغط على المؤشر يفتح اليوم، والصف يفتح الحركة، وزر القائمة ينقل للسجل. تحميل موحد، خطأ نصي، فراغ للحركات وحالة «رصيد غير محدد». مقدار الرصيد والحركات يدعم الحجب المحلي. يستخدم ListView وFlex و`AmountText`. [المصدر](../lib/features/dashboard/presentation/dashboard_screen.dart#L32) |
| السجل `/transactions` · `TransactionsScreen` | عنوان وبحث وإضافة، ثم مدخل المسودات، بحث نصي قابل للطي، حساب وتصنيف وفرز، شرائح الكل/مصروف/دخل/تحويل، مجموعات بالتاريخ وملخصات وأسطـر الحركات. الفلاتر والترتيب حالة Widget، والبيانات من إسقاط الدفتر. يبحث النص في النوع والملاحظة والتصنيف وأسماء الحسابات والمبلغ بعد تطبيع الأرقام، وفلتر الحساب يشمل طرفي التحويل. يعرض حالات انتظار، خطأ قابل لإعادة المحاولة، فراغ الدفتر، أو عدم تطابق النتائج مع إمكانية مسح الفلاتر. ضغط اليوم يفتح تفاصيله، والحركة تفتح Sheet. تمرير وWrap للفلاتر. [المصدر](../lib/features/transactions/presentation/transactions_screen.dart#L29) |
| تفاصيل يوم · `DayDetailsScreen` | AppBar بالتاريخ العربي، ملخص الدخل/المصروف/الصافي، قائمة الحركة لذلك اليوم حسب التاريخ المحلي، وزر إضافة حركة بتاريخ مبدئي. يراقب الدفتر ويعرض انتظاراً، خطأ أو يوماً فارغاً. لمس صف يفتح التفاصيل. زر الإضافة يفتح المحرر. [المصدر](../lib/features/transactions/presentation/day_details_screen.dart#L18) |
| تفاصيل حركة · `TransactionDetailsScreen` | Sheet يتابع الحركة بمعرّفها من الدفتر. يتدرج من عنوان ونوع/مبلغ إلى التاريخ والحساب والوجهة أو التصنيف، المصدر والملاحظة ومعلومات المبلغ حسب توفرها. يعالج التحميل والخطأ وغياب الحركة. «تعديل» يغلق التفاصيل ويفتح المحرر. «حذف» يعرض Dialog، ثم يضيف حدث إلغاء ويعرض SnackBar بتراجع يؤدي إلى حدث استعادة. [التفاصيل](../lib/features/transactions/presentation/transaction_details_screen.dart#L17) · [التأكيد والتراجع](../lib/features/transactions/presentation/transaction_details_screen.dart#L256) |
| محرر الحركة · `TransactionEditorScreen` | Sheet يقبل معطيات أولية للنوع/اليوم/الحساب/التصنيف/المبلغ أو حركة للتعديل. شرائح النوع، حقل المبلغ بالجديدة ومرجع المقابل القديم عند توفر معاينة، حساب مصدر، ثم وجهة مختلفة أو تصنيف، حقل ملاحظة واختيار تاريخ Material، ثم زر التأكيد. يتابع الحسابات والتصنيفات فتظهر حالة تحميل/فشل، ويحافظ على مدخلات محلية وأخطاء، ويمنع حفظ مبلغ غير موجب أو حساب/تصنيف ناقص. التحويل يفلتر وجهة المصدر، وحفظ التعديل يحتفظ بمعرّفات الحركة. لوحة المفاتيح تدفع المحتوى عبر viewInsets والواجهة قابلة للتمرير. [المصدر](../lib/features/transactions/presentation/transaction_editor_screen.dart#L18) |
| التقارير `/reports` · `ReportsScreen` | شرائح أفقية لليوم/الأسبوع/الشهر/السنة، الشهر افتراضياً. بعدها المصروف والدخل والصافي، مجموعات التصنيفات بأشرطة نسبية، ومؤشرات الذمم. يبدأ الأسبوع حسب Settings ويقرأ من الدفتر. تعرض الواجهة انتظاراً وخطأ، وقيماً صفرية أو رسائل غياب البيانات بحسب الجزء. يمرر المحتوى عمودياً ويخضع تبديل الشريحة لتقليل الحركة. الأشرطة مبنية بـWidgets داخل الشاشة. [المصدر](../lib/features/reports/presentation/reports_screen.dart#L31) |

### أموالي والحسابات والديون

| الشاشة أو التبويب | ترتيب العناصر والحالة والإجراءات |
| --- | --- |
| أموالي `/accounts` · `AccountsScreen`، تبويب «الحسابات» | AppBar بإضافة حساب وإعدادات، ثم TabBar «الحسابات»، «الديون والسلف»، «الميزانيات». يدمج الدفتر والإعدادات مع حالة انتظار/خطأ. تبويب الحسابات يعرض الثروة والذمم، حسابات نقدية ومحافظ مع شارة الأساسي، مبلغاً أو صافي حركة عند جهل الرصيد، وفراغاً بإجراء إضافة. الضغط على حساب يفتح محرره. في أسفل التدفق مدخل التصنيفات. [المصدر](../lib/features/accounts/presentation/accounts_screen.dart#L23) |
| محرر الحساب · `AccountEditorSheet` | الاسم، نوع الحساب عبر شرائح (نقدي/محفظة/آخر)، الرصيد الاختياري بالجديدة ومقابله، خيار الأساسي، حفظ. اسم مطلوب ورصيد اختياري صالح، مع دوران الحفظ وخطأ inline أو SnackBar. ينشئ الحساب أو يحفظ تغييرات الاسم والرصيد/الافتراضي حيث تنطبق. التمرير وviewInsets يحميان الحقول مع لوحة المفاتيح. [المصدر](../lib/features/accounts/presentation/account_editor_sheet.dart#L34) |
| التصنيفات · `CategoriesScreen` وDialog إنشاء | تبويبا مصروف ودخل مع قائمة تصنيفات نشطة من الدفتر وحالة تحميل/خطأ/فراغ. زر إضافة يعرض Dialog باسم وأيقونة من `Wrap`، ويمرر اللون الافتراضي `teal`. يلزم اسم غير فارغ ويحفظ `CategoryCreated`. المصدر يدعم update/archive في المستودع، ومدخل الشاشة يتيح الإضافة. [الشاشة](../lib/features/categories/presentation/categories_screen.dart#L40) · [المستودع](../lib/features/categories/data/category_repository.dart) |
| تبويب الديون والسلف · `DebtsTabView` | بطاقتا الذمم لنا وعلينا، توزيع وفلاتر محلية وقائمة الديون وحالة الغياب. يقرأ الدفتر، ويفتح الزر `DebtEditorSheet`، وتفتح البطاقة `/debts/:id`. حالة الدين واتجاهه والمبالغ تعرض في بطاقات تمرير. [المصدر](../lib/features/debts/presentation/debts_tab_view.dart#L16) |
| تفاصيل دين `/debts/:id` · `DebtDetailsScreen` | اسم الطرف، الحالة، الأصل والمسدد والمتبقي، تواريخ الإنشاء والاستحقاق والحساب والملاحظات، وسجل السداد. يقرأ الدين الحي من الإسقاط ويعالج الانتظار/الخطأ/معرّفاً غائباً. يفتح التعديل والسداد وفق الحالة، ويعرض تأكيد إلغاء قبل المستودع. الدين المكتمل يعطل إجراء سداد جديد. [المصدر](../lib/features/debts/presentation/debt_details_screen.dart#L19) · [Dialog الإلغاء](../lib/features/debts/presentation/debt_details_screen.dart#L420) |
| إضافة/تعديل دين · `DebtEditorSheet` | اتجاه «لي/عليّ»، اسم جهة، مبلغ، خيار ارتباط بالتدفق النقدي وحساب عند انطباقه، تاريخ نشوء واستحقاق عبر DatePicker، ملاحظات. يتحقق من الاسم والمبلغ والحساب المطلوب ويعرض خطأ/انشغال قبل استدعاء مستودع الديون. أثناء التعديل تؤثر الدفعات القائمة في الحقول المسموح بها وفي تحقق المستودع. [المصدر](../lib/features/debts/presentation/debt_editor_sheet.dart#L90) |
| سداد · `DebtPaymentSheet` | المتبقي، حقل مبلغ، اختصار ملء المتبقي، حساب، تاريخ وملاحظات، زر تسجيل. يمنع الصفر والقيمة الأعلى من المتبقي ويطلب حساباً صالحاً. حالات تحميل ذات صلة بالحسابات وحالة إرسال وخطأ، وSheet تمرير تستوعب لوحة المفاتيح. يضيف `DebtPaymentRecorded`. [المصدر](../lib/features/debts/presentation/debt_payment_sheet.dart#L70) |
| تبويب الميزانيات · `BudgetsAndObligationsTabView` | يعرض حدود الشهر الجاري لكل تصنيف، المصروف والمتبقي وشريط التقدم والتجاوز، ثم الالتزامات النشطة وحالة الدفع/التأخر حسب طريقة العرض. لكل قائمة فراغ وCTA. الضغط على بطاقة الميزانية يفتح محررها. للالتزام زر إنشاء مستقل، وتعرض بطاقته إجراءات الدفع دون مدخل تحرير. «تسجيل كحركة مصروف» يفتح نموذجاً معبأً، و«تعليم كمدفوع» إجراء مستقل يغير الالتزام. [المصدر](../lib/features/budgets/presentation/budgets_and_obligations_tab_view.dart#L21) · [إجراءات الالتزام](../lib/features/budgets/presentation/budgets_and_obligations_tab_view.dart#L410) |
| محرر الميزانية · `BudgetEditorSheet` | Dropdown لتصنيف المصروف، حقل سقف الميزانية بالليرة الجديدة ثم حفظ. يأخذ شهر وسنة الجهاز عند الإنشاء أو فترة الميزانية عند التعديل، ولا يقدّم منتقي شهر أو سنة. يرفض حدّاً غير موجب أو تصنيفاً غائباً، ويميّز الحفظ الجاري والخطأ. يقرأ التصنيفات/نموذج الدفتر ويكتب عبر `BudgetsRepository`. [المصدر](../lib/features/budgets/presentation/budget_editor_sheet.dart#L84) |
| محرر الالتزام · `ObligationEditorSheet` | عنوان، مبلغ، تردد أسبوعي/شهري/سنوي، يوم الاستحقاق، تصنيف اختياري وملاحظات، حفظ. يتحقق من العنوان والمبلغ ومن يوم بين 1 و31 في النموذج ويكتب عبر `ObligationsRepository`. يستخدم Dropdown وForm وSheet تمرير مع keyboard insets ورسالة خطأ وحالة إرسال. [المصدر](../lib/features/obligations/presentation/obligation_editor_sheet.dart#L79) |

### الصوت والنص والمسودات

| السطح | الترتيب، المصدر والحالة |
| --- | --- |
| ميكروفون شريط القاع · `VoiceCaptureSheet` | Root modal يبدأ التسجيل بعد الفتح. عنوان وزر إغلاق، حالة تجهيز/تسجيل مع عدّاد ومستوى، «إنهاء» أو إلغاء، معالجة، ثم حقل النص وبطاقات المراجعة. يتابع `VoiceCaptureController` ووضع النموذج، يعرض إعادة تفريغ، حفظ مسودة، إعادة التسجيل أو الكتابة حسب الفشل/الفراغ. الإغلاق مع صوت غير محفوظ ينقل الملف إلى تدفق المسودات. يعطل السحب والإغلاق عبر الحاجز ويدير الرجوع أثناء العمليات. يستخدم SafeArea والتمرير وInsets وارتفاعاً نسبياً. [المصدر](../lib/features/voice_capture/presentation/voice_capture_sheet.dart#L13) |
| «إضافة بجملة» · نفس الـSheet في وضع النص | يبدأ بحقل نص عوض فتح الميكروفون، ويوفر «عرض الحركات للمراجعة» دون تنزيل. يقرأ التصنيفات والحسابات عندما يتوفر الدفتر. النص الفارغ وحالة المعالجة لا يؤديان إلى قيد. النتائج الملتبسة ترجع إلى بطاقات قابلة للتحرير. تأكيد كامل يغلق النافذة ويبلغ بالحفظ. [المصدر](../lib/features/voice_capture/presentation/voice_capture_sheet.dart#L53) |
| الصوت الكامل `/voice-capture` · `VoiceCaptureScreen` و`VoiceRecordingView` | من بطاقة الرئيسية، مع AppBar وحالات فحص/غياب/فساد النموذج وتقدم تنزيل قابل للإلغاء، دليل التسجيل، عداد وسعة، بدء/إيقاف مؤقت/استئناف/إنهاء/إلغاء وإدخال نص يدوي. ينتقل من التسجيل إلى مراجعة التفريغ ثم المرشحين. لديه Dialog تأكيد إلغاء تسجيل نشط، وحفظ قبل الخروج إذا توفر صوت صالح ولم يُرحّل. يعيد فحص الجاهزية حسب دورة الحياة. [الشاشة](../lib/features/voice_capture/presentation/voice_capture_screen.dart#L14) · [عرض التسجيل](../lib/features/voice_capture/presentation/voice_recording_view.dart#L13) |
| مراجعة التفريغ · `TranscriptionReviewView` | يعرض النص المحرر وحالة وضوح التفريغ، أمثلة للكتابة، إقرار مراجعة النص حين يلزم، زر تحليل، إعادة تفريغ التسجيل أو حفظ مسودة أو إلغاء. يفصل النص الخام عن تحرير المستخدم. يمكّن الاستمرار بعد اكتمال شروط التحليل، ويترك السجل للمراجعة التالية. [المصدر](../lib/features/voice_capture/presentation/transcription_review_view.dart#L18) |
| مراجعة المرشحين · `VoiceCandidatesReviewView` و`VoiceCandidateCard` | ملخص المراجعة وقائمة بطاقات قابلة للتعديل أو التجاهل/الإزالة وإضافة حركة. تظهر اقتراحات النوع والمبلغ بالحسابات الجديدة. حقول النوع والمبلغ والحساب والتصنيف، والوجهة للتحويل، ورسائل الغموض ومرجع القديمة حيث ينطبق. من شاشة الصوت الكاملة تظهر نتيجة الحفظ مع العودة أو السجل. الحفظ الجزئي والأخطاء يتركان مجالاً لإعادة المحاولة. تخطي المرشح وموافقته جزء من الحالة. [العرض](../lib/features/voice_capture/presentation/voice_candidates_review_view.dart#L22) · [البطاقة](../lib/features/voice_capture/presentation/voice_candidate_card.dart#L16) |
| مسودات الصوت · `VoiceDraftEntries` و`_DraftEditor` | قسم قابل للتوسيع في السجل. يبيّن عدد المسودات وحالتها وعنوانها ويعرض الانتظار أو خطأ القراءة ضمن المكوّن. تفتح المسودة مسار Navigator فيه حقول النص/العنوان، حالة ASR والمرشحون وبيانات المراجعة، محاولات إعادة التفريغ أو تجهيز النموذج بفتح شاشة الصوت، حفظ التعديلات أو تأكيد الحركة بعد الإقرار. يخزن `VoiceDrafts` المسودة محلياً ويوصل الـLedger عند التأكيد فقط. [المصدر](../lib/features/voice_capture/presentation/voice_draft_entries.dart#L28) |
| وضع المطور · `AsrDiagnosticsScreen` | دخول مشروط من الإعدادات. إعداد شروط قياس، تسجيل أو اختيار WAV سابق حسب السياق، معاينته، A/B/C، حالة النماذج ونتائج WAV/التفريغ/التقطيع وتقرير الجلسة. أخطاء وصول/نموذج/تشغيل تعرض في أداة القياس. بيانات التشخيص في الجهاز، وقياساته معزولة عن دفتر المعاملات. [الشاشة](../lib/features/voice_capture/presentation/asr_diagnostics_screen.dart#L175) · [المدخل المشروط](../lib/features/settings/presentation/settings_screen.dart#L499) |
| مكوّنات بلا مدخل إنتاجي مرصود | `QuickVoiceCapture` يقدّم Sheet مصغرة للتسجيل وإرساله لقائمة المسودات، وتغطيه الاختبارات. `VoiceInfoSheet` مكوّن معلومات تاريخي. وجودهما في الشيفرة مستقل عن التدفق الفعلي لشريط التنقل الذي يستدعي `showVoiceCaptureSheet`. [المكوّن المصغر](../lib/features/voice_capture/presentation/quick_voice_capture.dart#L20) · [نافذة المعلومات](../lib/features/voice_capture/presentation/voice_info_sheet.dart#L10) · [الربط النشط](../lib/app/router/app_router.dart#L115) |

### الإعدادات والخصوصية والنوافذ المساندة

| السطح | العرض والتفاعل والحالة |
| --- | --- |
| الإعدادات `/settings` · `SettingsScreen` | ListView من المظهر (نظام/فاتح/داكن)، شرح العملة، PIN والقفل التلقائي وحجب الرئيسية، مركز التنبيهات وتفضيلاتها وFCM، نسخ/استعادة/تصدير، بيان الخصوصية وتنظيف الصوت والحذف الآلي، وضع مطوّر مشروط، بداية الأسبوع وتقليل الحركة ومعلومات الإصدار. الإعدادات AsyncValue مع انتظار/خطأ. عناصر Switch وDropdown وSettingsTile تكتب التفضيلات عبر المتحكم. سطر الإصدار يقرأ VersionName وVersionCode من PackageManager عبر MethodChannel، ويعرض «رقم الإصدار غير متاح» عند تعذّر القراءة. [الشاشة](../lib/features/settings/presentation/settings_screen.dart#L59) · [الإصدار](../lib/features/settings/presentation/installed_version_label.dart#L5) |
| ضبط PIN · `PinSetupSheet`، وشاشة قفل التطبيق `AppLockScreen` | Sheet بلوحة رقمية ومرحلة التحقق من القديم عند التغيير ثم PIN جديد وتأكيده، ويدعم إزالة القفل وفق تدفق الشاشة. تُعرض أخطاء عدم التطابق. بوابة القفل تعرض لوحة مستقلة عن Router مع نقاط، حذف رقم ورسالة محاولات/انتظار. طبقة الحالة في `AppLockNotifier`. [الضبط](../lib/features/settings/presentation/pin_setup_sheet.dart#L93) · [شاشة القفل](../lib/features/settings/presentation/app_lock_screen.dart#L13) |
| مركز التنبيهات · `NotificationsSheet` | من الجرس أو الإعدادات. قائمة قابلة للتمرير حتى 75% من ارتفاع الشاشة، مع صفوف عنوان ورسالة وتاريخ/أيقونة حسب النوع وحالة فراغ. يقرأ القائمة المشتقة وتنبيهات FCM في الذاكرة، وتُمسح قائمة FCM من الذاكرة عند تعطيل الإشعارات السحابية. [المصدر](../lib/features/settings/presentation/notifications_sheet.dart#L11) |
| بيان الخصوصية · `PrivacyStatementSheet` | Sheet نصية، أقسام بيانات الجهاز والصوت والنسخ وحالة الإشعارات، وزر «فهمت ذلك». محتوى محلي ثابت قابل للتمرير في ارتفاع مقيد. يُرجع إلى سلوك التخزين الفعلي في القسمين 9 و10 عند هندسة الخصوصية. [المصدر](../lib/features/settings/presentation/privacy_statement_sheet.dart#L8) |
| إنشاء نسخة · `CreateBackupSheet` | شرح، حقلا كلمة مرور وتكرارها مع إمكان إظهارها، تحقق طول/تطابق، زر إنشاء، انتظار، خطأ أو نجاح مع مسار الملف. يستدعي `BackupRestoreService` ويكتب في مجلد backups. حد الارتفاع 85% تقريباً مع insets. [المصدر](../lib/features/backup_restore/presentation/backup_restore_sheets.dart#L16) |
| استعادة · `RestoreBackupSheet` | قائمة نسخ محلية مع حالة غيابها، كلمة مرور، «معاينة»، ثم عدد الأحداث والتوافق والسلامة ومعطيات المعاينة، وتحذير استبدال البيانات مع زر التأكيد. ينتقل إلى تقدم الاستعادة أو نجاح/خطأ ويحدّث Providers بعد النجاح. يتطلب معاينة متحققة. Sheet تمرير بحد 88% تقريباً وInsets. [المصدر](../lib/features/backup_restore/presentation/backup_restore_sheets.dart#L255) |
| تصدير · `ExportDataSheet` | شرح محتوى CSV/JSON ومرجع العملة القديمة في CSV، زران منفصلان، انشغال ثم المسار أو خطأ. يخرج ملفاً محلياً عبر الخدمة. [المصدر](../lib/features/backup_restore/presentation/backup_restore_sheets.dart#L693) |
| نوافذ الإدخال الأصلية | إذن الميكروفون عند طلب التسجيل، إذن FCM عند التفعيل وفق النظام، DatePicker في نماذج الحركات والدين/السداد، Dialog إضافة تصنيف وإلغاء حركة/دين وإلغاء تسجيل نشط. تعرض الواجهات النتيجة في نفس سياق الإجراء. [إذن الصوت](../lib/features/voice_capture/data/local_audio_recorder_service.dart#L33) · [إذن FCM](../lib/core/notifications/push_notification_adapter.dart#L164) |

<a id="design"></a>

## 5. نظام التصميم وتجربة الاستخدام

### الألوان

القيم التالية من `AppColors` بصيغة `#RRGGBB`، وقيم الزجاج بصيغة `#AARRGGBB`. Teal هو اللون التشغيلي للتمييز، مع درجات خضراء للحاويات والرصيد، ودرجات Coral للحالات المالية السالبة. يساوي `secondary` اللون الأساسي في `ColorScheme` الحالي. [AppColors](../lib/core/design_system/tokens/app_colors.dart#L4)

| Token أو دور Material | Light | Dark |
| --- | --- | --- |
| Primary وSecondary | `#0D9488` | `#2DD4BF` |
| OnPrimary وOnSecondary | `#FFFFFF` | `#003833` |
| PrimaryContainer / OnPrimaryContainer | `#CCFBF1` / `#115E59` | `#0D4742` / `#99F6E4` |
| Scaffold background | `#F5F7FA` | `#0C1422` |
| Surface / SurfaceVariant token | `#FFFFFF` / `#F1F5F9` | `#1A2938` / `#223547` |
| Main / Secondary text token | `#0F172A` / `#64748B` | `#F8FAFC` / `#A5B4C4` |
| Border/Outline / OutlineVariant | `#E2E8F0` / `#CBD5E1` | `#334155` / `#475569` |
| Income / IncomeContainer | `#0D9488` / `#D1FAE5` | `#2DD4BF` / `#064E3B` |
| Expense وError / Container | `#DC6B57` / `#FFE4E0` | `#FB9989` / `#4C1D18` |
| OnError / OnErrorContainer | `#FFFFFF` / `#7F1D1D` | `#3B0D08` / `#FECDD3` |
| GlassSurface / GlassBorder | `#B3FFFFFF` / `#66FFFFFF` | `#BF1A2938` / `#4D334155` |

تستخدم بطاقة الرصيد تدرج `#E4F5F3 → #EAF7ED` في الفاتح و`#173837 → #162C25` في الداكن. للمؤشرات في الديون والتقارير والميزانيات قيم ثابتة، منها `#10B981` للذمم المدينة/الدخل/النجاح، `#EF4444` للدائنة/المصروف/التجاوز، `#F59E0B` للتحذير، `#3B82F6` للتحويل في الرئيسية، و`#EAB308` لتحذير الدين في الصوت. يستخدم زر الخطر `#DC2626` افتراضياً، وتختار شاشة التنبيهات درجات Material البرتقالي والأحمر والأزرق وفق النوع. يحمل `CategoryIcons` خريطة قائمة بذاتها لألوان التصنيفات، مثل `teal #0D9488`، ويحافظ الرمز والاسم على معنى التصنيف. [بطاقة الرصيد](../lib/core/design_system/components/app_balance_card.dart#L45) · [ألوان التصنيفات](../lib/features/categories/presentation/category_icons.dart#L39) · [ميزانيات](../lib/features/budgets/presentation/budgets_and_obligations_tab_view.dart#L185) · [الدين](../lib/features/debts/presentation/debt_details_screen.dart#L353)

### الخط والأرقام والمسافات

| مرجع التصميم | التطبيق |
| --- | --- |
| الخط | `AppTypography.fontName = 'Cairo'` في ThemeData ولا يحتوي pubspec على Cairo مرفق. تعتمد العائلة المعروضة فعلياً على توفر الخط وآلية fallback في الجهاز. |
| Headlines | Large ‏32/700/1.25 مع letterSpacing ‏−0.5، Medium ‏26/700/1.30، Small ‏22/600/1.35. ترتيب القيم هو الحجم/الوزن/ارتفاع السطر. |
| Titles | Large ‏20/600/1.4، Medium ‏17/600/1.4، Small ‏15/500/1.4. يرفع AppBar وزن العنوان إلى 700. |
| Body | Large ‏16/400/1.5، Medium ‏14/400/1.5، Small ‏12/400/1.45 ولونه alpha ‏0.8. |
| Labels | Large ‏15/600/1.3، Medium ‏13/500/1.3، Small ‏11/500/1.3 ولونه alpha ‏0.8. |
| Spacing | `s4, s6, s8, s10, s12, s16, s20, s24, s32, s48`. صفحات كثيرة تبدأ بـ16، وتكون 8/12 بين الحقول والرموز و16/20 للبطاقات. التخطيط الفعلي Row/Column وListView وWrap وExpanded. لا توجد شبكة تصميم responsive موحدة. |
| Radius | `r8, r12, r16, r20, r24, r28, pill=999` مع نظائر `br…`. Card الافتراضي 20، الرصيد 24، أعلى Sheets 28، `AppButton` ‏16. |
| الأرقام والـRTL | الجذر يفرض RTL والنص العربي، و`AmountText` يعرض سلسلة المال في `Directionality.rtl` ويعطي قارئ الشاشة اسم العملة كاملاً عبر `semanticsLabel` إذا كان العرض مختصراً. التقسيم الافتراضي غربي بفواصل آلاف ونقطة، و`MoneyFormatter` يدعم أرقاماً مشرقية عند الطلب. تظهر النسب في أشرطة التقارير باتجاه LTR. يستخدم `AlignmentDirectional` في مكوّنات، وتوجد أيضاً حواف ثابتة في مواضع محلية. |

[Typography](../lib/core/design_system/tokens/app_typography.dart) · [Spacing](../lib/core/design_system/tokens/app_spacing.dart) · [Radius](../lib/core/design_system/tokens/app_radius.dart) · [Theme](../lib/app/theme/app_theme.dart) · [AmountText](../lib/core/design_system/components/amount_text.dart)

### المكوّنات والحركة وإمكانية الوصول

| المجموعة | النمط الفعلي |
| --- | --- |
| أسطح وبطاقات | `AppCard` سطح وحدّ ولمس عبر InkWell عند وجود الإجراء. padding ‏16 افتراضياً. ThemeCard بلا elevation وبحد 1. `AppBalanceCard` يضم المجموع/الحجب والسياق الشهري، و`FinanceMetricCard` أيقونة ومؤشر ومبلغ. `GlassSurface` يطبق blur افتراضي sigma ‏12 إذا سمحت الإعدادات ويعود إلى سطح بديل عند تعطيله. شريط القاع يستخدم حاوية منحنية وزر ميكروفون بدائرة وظل blur ‏8. |
| أزرار وحقول | `AppButton` يقدم بدائل filled وtonal وoutlined وtext وdanger وحالة spinner وتعطيل. الارتفاع الافتراضي 52 للأزرار و48 للزر النصي، و`SettingsTile`/`ThemeSelector` لمجموعة الإعدادات. المحررات تستخدم Material `TextField` و`TextFormField` وDropdown وChoiceChip/segmented controls مع `InputDecoration` محلية، لذا تختلف الأبعاد والزخرفة بين التدفقات. يوجد `CurrencySelector` في المكونات ويعرض الإعداد المالي الحالي نصاً ثابتاً للعملة. |
| Sheets وDialogs | `AppBottomSheet` مكوّن عام بعنوان ومقبض وحشوات. عدة محررات وSheets تُنشأ بتركيب مستقل مع `showModalBottomSheet` وviewInsets. التأكيدات القصيرة تستخدم `AlertDialog`. Sheet الصوت تمنع السحب وتستخدم ارتفاعاً نسبياً وتمريراً داخلياً. |
| الملاحة والمخططات | `AppNavigationBar` أربع وجهات عربية وميكروفون في الوسط، `SafeArea`، ارتفاع هدف لمس أدناه 48 للوجهات ودائرة 48 للميكروفون. تقارير التصنيفات والميزانيات تستخدم أشرطة نسبية محلية و`LinearProgressIndicator`. لا توجد حزمة رسوم بيانية مستقلة. |
| الحالات | `AppLoadingState` spinner ونص اختياري، `AppEmptyState` أيقونة وعنوان ووصف واختصار حيث يلزم، `AppErrorState` نص وإعادة محاولة عند تزويد callback. شاشات مثل Settings والمحرر تعرض أيضاً مؤشرات Material أو نصوص خطأ محلية. |
| الحركة | `AppMotion` ‏150/250/350 ms و`easeInOutCubic / easeOutCubic / easeInCubic`. تتجاوب حركة اختيارات التقارير وblur وبعض انتقالات الصوت مع `MediaQuery.disableAnimations`. Padding الصوت ‏180 ms وأعمدة الموجة ‏100 ms حيث الحركة مفعّلة. بقية الانتقالات تستخدم سلوك Material/GoRouter، ولم يجرِ تدقيق شامل لامتثال كل Animation. |
| الوصول | `Semantics` لوجهات التنقل والاختيار والميكروفون، tooltips لعدد من الأيقونات، وتسميات خاصة للأرقام المحجوبة. يرث التطبيق تكبير النظام ويدعم التمرير وSafeArea وWrap/Flexible حسب الشاشة. بعض النصوص تستخدم ellipsis، وبعض الأهداف تعتمد على قيود Material أو تصميم محلي. توجد اختبارات Widget لأحجام أضيق، RTL، الثيم وتكبير النص في تدفقات محددة. التباين الرقمي الشامل وTalkBack والحواف في كل مقاس غير مقيسة. |

[البطاقات](../lib/core/design_system/components/app_card.dart) · [الزجاج](../lib/core/design_system/components/glass_surface.dart#L31) · [زر موحد](../lib/core/design_system/components/app_buttons.dart) · [Sheet عام](../lib/core/design_system/components/app_bottom_sheet.dart) · [الملاحة](../lib/core/design_system/components/app_navigation_bar.dart#L24) · [الحركة](../lib/core/design_system/tokens/app_motion.dart) · [اختبارات التصميم](../test/features/ui/design_system_components_test.dart)

<a id="finance"></a>

## 6. المحرك المالي

### العملة والقيمة الدقيقة

**الليرة السورية الجديدة هي العملة التشغيلية الوحيدة لإدخال المبالغ الرقمية وعرض القيم المالية.** `ل.س` في واجهة المبلغ تعني الجديدة. تظهر القديمة مرجعاً ثانوياً أو حقبةً لكلام المستخدم. تخزّن الحركات `amountNewSypQirsh` وتستخدم `MoneyAmount.newSypQirsh`. كل 100 ليرة قديمة تعادل ليرة جديدة واحدة، وكل ليرة قديمة تعادل قرشاً جديداً واحداً. قاعدة التحويل المسجلة `syp-2026-100-to-1`. يتبقى `CurrencyEra.oldEra` و`unknown` لقراءة السجل والتفسير، ويعيد `AppSettings` الجديدة كتفضيل تشغيلي عند القراءة. [MoneyAmount](../lib/core/money/money_amount.dart#L14) · [CurrencyEra](../lib/core/money/currency_era.dart) · [AppSettings](../lib/features/settings/domain/app_settings.dart#L240)

| سلوك | عقد التنفيذ |
| --- | --- |
| التحليل الرقمي اليدوي | `MoneyParser.tryParseNewSyp`. يقبل الغربي والمشرقي والفارسي، ويطبّع `٫` إلى نقطة ويحذف علامات تجميع محددة، والمسافة والشرطة السفلية. الفاصلة الغربية تجميع في الجزء الصحيح. يقبل `ج` الصريحة ويرفض `ق` في حقول الجديدة. `tryParse` العام يفهم لاحقتي الحقبة. |
| الكسر والحد | للجديدة منزلتان عشريتان كحد أقصى في المحلل اليدوي، وللقديمة يدعم المحلل العام القيم الصحيحة. الحد الأعلى المطلق عند التحويل/التحليل `9,000,000,000,000,000` قرش جديد، أي 90 تريليون ليرة جديدة. يسمح النوع بتمثيل سالب، والمحلل الافتراضي يرفض السالب في المدخل. الصفر قيمة رصيد افتتاحي صالحة، والحركة وحد الميزانية والدين والدفعة تحتاج قيمة موجبة. |
| الحساب والعرض | الجمع والطرح والمقارنة في الدفتر تستخدم `int`. تستعمل أشرطة التقدم والتنسيق المختصر حساباً عشرياً للعرض. المنسق الدقيق يضيف منزلتين إذا وجد جزء قرش ويستخدم علامة وفواصل. `0.50` من الليرة الجديدة تساوي 50 قرشاً جديداً أو 50 ليرة قديمة. |
| حفظ الأصل | الحدث يحمل `spokenOrEnteredAmount`، `enteredCurrencyEra`، `conversionRuleVersion` و`source`. يبدأ المحرر بقيمة الجديدة. إذا بقيت قيمة القروش نفسها عند التعديل حافظ على نص المبلغ وحقبته السابقين، وإذا تغيرت يسجل الإدخال الجديد. مصدر الحركة يبقى من الحركة الأصلية في الإسقاط. السجل التاريخي يحتفظ بترتيب التعديلات. |

[المحلل المالي الرقمي](../lib/core/money/money_parser.dart#L16) · [المنسق](../lib/core/money/money_formatter.dart#L6) · [حفظ الحركة وتعديلها](../lib/features/transactions/data/event_sourced_transactions_repository.dart#L51) · [محرر الحركة](../lib/features/transactions/presentation/transaction_editor_screen.dart#L141)

### قواعد العمليات والإسقاطات

| الوظيفة | القاعدة المنفّذة |
| --- | --- |
| حسابات ورصيد افتتاحي | `FinancialAccount` يرتبط بـSYP وله نوع نقد/محفظة/آخر ومعرف وأرشفة/أساسي. إذا لم يُنشأ أي حساب، يضيف bootstrap حساب «نقدي» بمعرّف ثابت ومفتاح ترحيل واحد، ويأخذ `openingBalanceNewQirsh` من مسودة التهيئة إن وجدت. يوفّر المستودع الإنشاء وإعادة التسمية وتعيين الافتتاحي/الافتراضي والأرشفة والاستعادة. إنشاء الحساب ثم تعيين الافتتاحي لا يخلق دخل فترة. |
| مصروف ودخل | يزيد الدخل رصيد الحساب ويخصم المصروف منه. يتطلب النموذج حساباً وتصنيفاً لنوع الحركة، ومبلغاً موجباً وتاريخاً، وتبقى الملاحظة اختيارية. يعيد المستودع فحص الموجب والتصنيف عند التسجيل. فحوص المراجع والنوع موزعة بين الواجهات والمستودعات، وتحقق تعديل الحركة أقل اتساعاً من تحقق إنشائها. |
| تحويل | قيد واحد يخصم من المصدر ويضيف إلى الوجهة ويطلب حسابين مختلفين. لا تصنيف في تدفق النموذج، ولا يدخل في الدخل أو المصروف أو صافي الدخل مطروحاً منه المصروف. قد تظهر حركة التحويل في السجل ومجموعات الحركات. |
| حالة الرصيد | الرصيد = الافتتاحي + الدخل − المصروف + الداخلة من التحويل − الخارجة إليه + صافي نقد الديون. إذا كان الافتتاحي `null`، يبقى رصيد الحساب مجهولاً مع إمكانية عرض صافي حركته. مجموع الأرصدة النشطة مجهول إذا وجد واحد مجهول. لا يفرض تدفق تسجيل الحركة رصيداً كافياً. يمكن حساب قيمة سالبة. |
| الدين والسلف | `lend` ذمة مدينة و`borrow` ذمة دائنة. نشوء الدين وحده ينشئ التزاماً في نموذج الدين. إن ارتبط بحساب، خصم أصل السلفة المعطاة أو زاد أصل الاقتراض. إذا سجّل الدين دون حساب عند النشوء، فلا حركة نقد لذلك النشوء. السداد بحساب يمكن أن يحرّك نقداً لاحقاً. «متبقٍ» = الأصل − مجموع الدفعات. صافي الثروة = إجمالي الأرصدة المعروفة + الذمم المدينة المتبقية − الدائنة المتبقية، ويعود مجهولاً عند جهل مجموع الأرصدة. |
| سداد وتعديل وإلغاء دين | سداد `lend` مبلغ داخل، وسداد `borrow` خارج، في حساب الدفعة. يرفض المستودع تجاوز المتبقي والدين المفقود/الملغى، ويقارن المراجعة عند التعديل ويرفض أصلاً أقل من المسدد. تحفظ الدفعات السابقة مع التعديل، ويُرفض إلغاء دين له دفعات. القيد والتعديل والإلغاء تتحقق على إسقاط حديث تحت قفل. لا يظهر أصل الدين أو سداده كمصروف/دخل عادي. |
| التصنيفات والقوالب | يبدأ `LedgerProjection` بقائمة تصنيفات دخل/مصروف مضمّنة ويطبق الإنشاء والتحديث والأرشفة. تعرض شاشة التصنيفات الإضافة بقائمة أيقونات. المستودع والإسقاط للقوالب جاهزان لبيانات `TransactionTemplate`، ولا يوجد إجراء واجهة مطبق لاستخدامها. |
| الميزانية الشهرية | `CategoryBudget` يحمل تصنيف مصروف وسنة وشهراً وحداً موجباً. تُجمع حركات المصروف النشطة المطابقة في الشهر المحلي لفئة بعينها. لا تستعير الواجهة حداً من شهر آخر. المتبقي = الحد − الإنفاق، تحذير عند 80% فأكثر قبل التجاوز، والتجاوز عند الإنفاق الأكبر من الحد. تقتصر النسبة المرئية بالشريط على 0 إلى 1. الميزانية تؤثر في المؤشر والتنبيه ولا تمنع تسجيل حركة. |
| الالتزامات المتكررة | عنوان ومبلغ وفترة ويوم وتصنيف اختياري وملاحظات و`lastPaidDateUtc`. مؤشرات الدفع والتأخر الشهرية تقارن الشهر الحالي وتقص يوم الاستحقاق إلى آخر يوم من الشهر. يدعم النموذج تخزين أسبوعي وسنوي وتعرضهما البطاقة مع يوم مسجل وآخر تعليم إن وجد، ولا تحسب لهما دورة استحقاق مكافئة للشهري. إنشاء مصروف من البطاقة تعبئة مسبقة تحتاج تأكيداً. «تعليم كمدفوع» يحدّث تاريخ الالتزام بنفسه. |
| التقارير والمراجعات | تحفظ الحركات الوقت UTC، وتحوّل الشاشات التقويم المحلي إلى فترات نصف مفتوحة `[startUtc, endUtc)`. تجميع المصروف والدخل والفئات للمدّة المختارة. الذمم وصافي الثروة في التقرير من الوضع الحالي للدفتر. تقارن بطاقة الرئيسية صافي مدة من أيام الشهر المنقضية بأيام مناظرة للشهر السابق عند وجود بيانات في المدتين. لا توجد توقعات نقدية مجدولة. كلمة Projection في هذا المشروع تشير إلى إعادة بناء الحالة من الأحداث. |

[الحسابات](../lib/features/accounts/data/event_sourced_accounts_repository.dart#L38) · [الديون](../lib/features/debts/data/debts_repository.dart#L58) · [الرصيد والصافي](../lib/core/ledger/ledger_projection.dart#L151) · [الميزانية](../lib/features/budgets/domain/category_budget.dart#L106) · [الالتزامات](../lib/features/budgets/presentation/budgets_and_obligations_tab_view.dart#L310) · [التقارير](../lib/features/reports/presentation/reports_screen.dart#L42)

### مثال محاسبي مركّب

يفترض المثال أن جميع العمليات في شهر واحد والحسابين نشطان والرصيدان الافتتاحيان محددان. كل القيم ليرات سورية جديدة.

| الإجراء | النقدي | المحفظة | أثره على التقرير والذمم |
| --- | ---: | ---: | --- |
| افتتاحي نقدي 10,000 ومحفظة 1,000 | 10,000 | 1,000 | إجمالي 11,000، دخل ومصروف 0 |
| دخل 3,000 نقداً | 13,000 | 1,000 | دخل الفترة 3,000 |
| مصروف مواصلات 2,000 نقداً | 11,000 | 1,000 | مصروف الفترة 2,000، والصافي 1,000. لو كان حد المواصلات 2,500 يظهر 80% و500 متبقية |
| تحويل 1,500 من النقدي للمحفظة | 9,500 | 2,500 | الإجمالي يبقى 12,000. الدخل والمصروف كما هما |
| سلفة للغير 1,000 من النقدي | 8,500 | 2,500 | ذمة مدينة 1,000، صافي الثروة 12,000، مصروف الفترة يبقى 2,000 |
| تحصيل 400 في المحفظة | 8,500 | 2,900 | ذمة مدينة 600، نقد إجمالي 11,400، صافي الثروة 12,000، دخل الفترة يبقى 3,000 |

تعديل مصروف 2,000 إلى 1,800 يسجّل `TransactionAmended` ويرفع الرصيد الحالي 200 ويخفض مصروف الفترة 200. الإلغاء/التراجع يبدلان أهلية الحركة في الإسقاط بأحداث `TransactionVoided` و`TransactionRestored`. تضمن مفاتيح `form…` ضمن جلسة المحرر و`voice:<captureId>:<candidateId>` ضمن المرشحين إعادة نفس العملية دون تكرار عند إعادة استخدام المفتاح. `LocalEventStore` يعيد الحدث الموجود عند تطابق المفتاح. مستودع الديون يتحقق أيضاً من سياق العملية المقصودة في مساراته. نفس المبلغ في عملية جديدة يمكن تسجيله كمصروف مستقل. [المفاتيح](../lib/core/ledger/idempotency_keys.dart) · [الأحداث](../lib/core/ledger/ledger_event_types.dart) · [إسقاط التعديل](../lib/core/ledger/ledger_projection.dart#L528)

<a id="voice"></a>

## 7. التسجيل والتعرّف الصوتي المحلي

```mermaid
flowchart LR
  Mic["إذن المستخدم → ميكروفون"] --> WAV["record · PCM16 WAV · 16 kHz · Mono"]
  WAV --> Inspect["فحص RIFF وخصائص الإشارة"]
  Inspect --> Prep["AudioPreprocessor · تشذيب · تطبيع · تقسيم"]
  Prep --> ASR["Sherpa-ONNX · Whisper Tiny INT8 · CPU"]
  ASR --> Text["نص خام قابل للتحرير"]
  Type["إضافة بجملة"] --> Parser["DeterministicArabicFinancialParser"]
  Text --> Parser
  Parser --> Review["مرشحون · مراجعة وتأكيد بشري"]
  Review --> UseCase["ConfirmVoiceCandidatesUseCase"]
  UseCase --> Ledger["TransactionsRepository → Ledger"]
  WAV --> Draft["مسودة وإعادة محاولة عند التعثر أو الخروج"]
  Draft --> ASR
  Draft --> Review
```

### التسجيل، المعالجة وفك الترميز

1. **الميكروفون.** يطلب `LocalAudioRecorderService` إذن `RECORD_AUDIO` عند فعل المستخدم عبر `record`. يرفض معرّف الالتقاط غير الصالح أو جلسة متزامنة. يبدأ `AudioEncoder.wav` عند 16,000 Hz وقناة واحدة، ويقرأ ASR PCM 16-bit. تخزن جلسة التسجيل `voice_temp/<captureId>/recording.wav` في Application Support، ويجمع العارض عينات السعة كل 100 ms. يتحكم `VoiceCaptureController` في البدء/الإيقاف المؤقت/الاستئناف/الإيقاف وحد 60 ثانية. الـSheet ينهي التسجيل عند الانتقال إلى `paused` وفق حالة الجلسة. [Recorder](../lib/features/voice_capture/data/local_audio_recorder_service.dart#L33) · [المتحكم](../lib/features/voice_capture/presentation/voice_capture_controller.dart#L302) · [Lifecycle](../lib/features/voice_capture/presentation/voice_capture_sheet.dart#L70)
2. **WAV وتحضير الإشارة.** يفحص `WavInspection` الحاوية RIFF ومقاطعها وخصائص PCM والتردد والقناة، ويجمع المدة والذروة وRMS والقص وغيرها. `AudioPreprocessor` يتعامل مع إشارة خامدة عند ذروة دون 0.005، ويفحص حواف الكلام بطاقة RMS ‏0.012 مع هوامش 160/200 ms، ويطبع نحو ذروة 0.90 مع كسب أقصاه ×10. يقسّم المقاطع الطويلة إلى وحدات بحد 25 ثانية مستخدماً نقاط طاقة منخفضة عند توفرها. لا يحوّل WAV الأصلي إلى ملف جديد في مسار الإنتاج. `LocalAsrPipeline` يسجّل نطاقات العينات وبصماتها ويتأكد من تطابق WAV قبل/بعد، ويجمع نصوص القطع بالمسافات دون إصلاح أرقام أو حذف تكرار في الناتج. [معالجة الإشارة](../lib/features/voice_capture/data/audio_preprocessor.dart#L42) · [WAV](../lib/features/voice_capture/data/wav_diagnostics.dart#L5) · [خط ASR](../lib/features/voice_capture/data/local_asr_pipeline.dart#L13)
3. **النموذج.** الإنتاج يستخدم `sherpa_onnx` مع Whisper Tiny INT8، encoder وdecoder وtokenizer. مجموع حزمة الملفات المثبتة في المواصفات 103,609,903 بايت. المجلد `models/arabic_asr` تحت Application Support. يفرق التطبيق بين غياب الحزمة وفسادها وفشل إنشاء المحرك، ويتحقق من الحجم وSHA-256 قبل إعلان الجاهزية. الإعدادات الإنتاجية `language=ar` و`task=transcribe` و`greedy_search`، ‏16 kHz و80 بُعداً، خيطان CPU، `tailPaddings=1000`. يجلب المدير الأصول من Hugging Face عند طلب التنزيل، يعيد استخدام الملفات الصحيحة، يكتب `.part`، يتحقق من الطول والبصمة ثم يعيد التسمية، ويقدم تقدماً وإلغاءً وإعادة محاولة. مهلة الشبكة 30 ثانية، ويبدأ الملف الناقص من جديد عند إعادة المحاولة مع الإبقاء على الملفات المكتملة المطابقة. تسمي الحزمة الملفات `tiny-encoder.int8.onnx` (12,937,772 بايت) و`tiny-decoder.int8.onnx` (89,855,401 بايت) و`tiny-tokens.txt` (816,730 بايت). يعمل الاستدلال بعد التجهيز دون اتصال. [مواصفات الحزمة](../lib/features/voice_capture/data/asr_model_manager.dart#L63) · [تهيئة Whisper](../lib/features/voice_capture/data/whisper_configuration.dart)
4. **العامل والتفريغ.** `OnDeviceSpeechEngine` يصف الاستدلال، ويمكن حقن محرك اختبار. يستخدم `Isolate.run` بمداخل بسيطة في المسار الافتراضي للعامل، مع callbacks عليا لتجنب التقاط حالة المحرك. يدخل كل مقطع إلى Offline stream ويفك ثم يحرر stream. `TranscriptionResult` يحمل النص الأصلي والقطع ومدة التشغيل وبيانات تشخيصية. تعرض طبقة الواجهة حالة الجاهزية/المعالجة أو خطأ تفريغ أو عدم وضوح. [المحرك](../lib/features/voice_capture/data/on_device_speech_engine.dart#L22) · [نتيجة التفريغ](../lib/core/audio/transcription_result.dart)
5. **الاستخراج والتأكيد.** يستقبل `DeterministicArabicFinancialParser` النص مع سياق الحسابات والتصنيفات والتاريخ. النتيجة مقترحات فقط. تؤكد شاشة الصوت الكاملة مراجعة التفريغ قبل التحليل، ويجمع التدفق المضمّن الإقرار والتأكيد في المراجعة. تتطلب الحركة حقولاً كاملة ومبلغاً موجباً، ويُحجب الدفع الشامل عند بقاء مرشح غير صالح في قائمة المراجعة. يحفظ `ConfirmVoiceCandidatesUseCase` المرشحين بالتتابع ويتعامل مع الخطأ لكل مرشح، فتظل الحركات الناجحة محفوظة ويمكن إعادة إرسال المتبقي دون تكرار المفتاح. [واجهة المراجعة](../lib/features/voice_capture/presentation/voice_candidates_review_view.dart#L249) · [الأهلية](../lib/features/voice_capture/domain/extraction_candidate.dart#L173) · [التأكيد](../lib/features/voice_capture/domain/confirm_voice_candidates_use_case.dart#L39)

### فهم الكلام وإدارة التعثر

- يطبّع المحلل أشكال الحروف والأرقام العربية ويستخدم قواعد ولهجة ومعاجم. يفصل جُملاً وعناصر حركية مثل «وبعدين»، ويميّز التصحيح («لا قصدي») من حركة إضافية، ويحذر من النفي والاستعلام أو الالتزام المستقبلي أو عملة غير مدعومة. يحدد التاريخ النسبي من مفردات مدعومة، ويستنتج نوع مصروف/دخل/تحويل من الأفعال والسياق. يقترح تصنيفاً من تطابق الاسم أو المعجم مثل «مواصلات»، ويطابق أسماء الحسابات أو يقترح الحساب الافتراضي حيث يناسب. يحتاج التحويل حسابين مختلفين. الدين/السلفة المكتشفان حالة مراجعة غير قابلة للترحيل العام، والإدخال المالي للدين في وحدة الديون. [التطبيع](../lib/features/voice_capture/domain/arabic_financial_parser.dart#L305) · [النية](../lib/features/voice_capture/domain/arabic_financial_parser.dart#L580) · [الحسابات والفئات](../lib/features/voice_capture/domain/arabic_financial_parser.dart#L853)
- في المثال النصي «دفعت ميتين ألف قديمة مواصلات»، يميز فعل المصروف ويقرأ العدد 200,000 مع علامة القديمة، ويقترح تصنيف المواصلات. تصبح القيمة `200000` قرش جديد = **2,000 ل.س جديدة**، وتظهر القديمة كمرجع. بعد مراجعة الحساب والتأكيد يسجل `TransactionRecorded` بالقروش، ويحفظ حقبة الأصل والنص الرقمي المتاح. هذا اختبار تفسير للنص المرجعي. تسجيل WAV للجملة يظل رهناً بجودة مرحلة ASR. «دفعت مية ألف» تحت سياق الحقبة الصريحة يبقي المبلغ بحاجة إلى إدخال أو توضيح حتى لا تُحفظ نتيجة بتخمين الحقبة. [استخراج الرقم والحقبة](../lib/features/voice_capture/domain/arabic_financial_parser.dart#L620) · [اختبارات المحلل](../test/features/voice_capture/arabic_financial_parser_test.dart)
- عند غياب النموذج أو تعذر التفريغ يحتفظ المسار بالتسجيل ويوفر إعادة تفريغ WAV نفسه أو الكتابة أو الحفظ كمسودة. تتحقق طبقة التحكم من `captureId` والجيل قبل نشر نتائج غير متزامنة. تحفظ المسودة عنواناً، نصاً خاماً ومحرراً إن وجدا، حالةً، مرشحين وإيصالات حفظ. حالات `processing` و`waitingForModel` و`unclearTranscript` و`readyForReview` و`incomplete` و`failed` و`confirmed`. عند الإقلاع تستأنف المسودات في processing، ويمكن استرجاع مجلد تسجيل orphan بالبادئة `quick_` إذا وجد WAV صالح للاكتشاف. تأكيد المسودة يحفظ قرار الاعتماد والهوية قبل الكتابة، ويتابع إيصالات المرشحين المحفوظين. [المتحكم](../lib/features/voice_capture/presentation/voice_capture_controller.dart#L467) · [المسودات](../lib/features/voice_capture/presentation/voice_drafts.dart#L38) · [التأكيد من مسودة](../lib/features/voice_capture/presentation/voice_drafts.dart#L316)
- الإلغاء من تدفق التسجيل يستطيع حذف WAV الجاري. عند الحفظ الكامل في `VoiceCaptureController` يحاول حذف WAV مباشرة ويعالج خطأ الحذف دون إلغاء القيد. `VoiceDrafts.confirm` يحفظ حالة المسودة وإيصالاتها دون حذف WAV ضمن ذلك التابع. تفاصيل مفتاح الحذف في الخصوصية بالقسم 10. [حذف ملف التسجيل](../lib/features/voice_capture/data/local_audio_recorder_service.dart#L174) · [الحفظ المباشر](../lib/features/voice_capture/presentation/voice_capture_controller.dart#L677)

### نتائج الجودة الصوتية المسجّلة

**الحالة `BLOCKED_ASR_ACCURACY` مفتوحة.** أظهر المرجع البشري الوحيد في مقارنة الإصدار +13 أن العطل وقع في النص الناتج عن ASR قبل التحليل. تحققت المواصفات على عينة طولها 9.3 ثوانٍ، 148,800 عينة، ذروة 0.894، وصفر samples مقصوصة. احتفظ التحضير بكل العينات في مقطع واحد، وطابقت بصمة عينات Float32 المختبر والهاتف. عند إعطاء المحلل النص المرجعي الصحيح، استخرج الحقول المالية المتوقعة. هذه المقارنة لا تحدد سبب خلل النموذج الداخلي أو قابلية التعميم للهجة. [تقرير +13](PRODUCT_UPGRADE_1_0_0_13.md#L27)

| القياس التاريخي | WER / CER | زمن التفريغ / زمن المحرك | نتيجة الحقول |
| --- | --- | --- | --- |
| +10، ‏A ‏WAV أصلي / B محضّر / C إنتاج | ‏380% / 100% / 100% WER | A ‏6,172/13,204 ms، B ‏2,255/8,406 ms، C ‏2,494/9,062 ms | المبلغ والحقبة والنوع والتصنيف 0/1 لكل مسار |
| +12، نفس WAV في وضع الطيران مع Wi-Fi مغلق | ‏380% / 100% / 100% WER | A ‏3,996/8,555 ms، B ‏1,374/5,605 ms، C ‏1,361/5,676 ms | ‏0/1 في الحقول الأربعة لكل مسار، وتطابق النص بين B وC |
| +13 Profile، وضع الطيران، A | ‏380% / 226.1% | ‏4,352 / 8,557 ms | ‏0/1 لكل حقل |
| +13 Profile، وضع الطيران، B | ‏100% / 82.6% | ‏1,450 / 5,460 ms | ‏0/1 لكل حقل |
| +13 Profile، وضع الطيران، C | ‏100% / 82.6% | ‏1,494 / 5,577 ms | ‏0/1 لكل حقل |

المسار A يفك WAV بلا التحضير، وB يستخدم التحضير، وC يمر عبر مسار الإنتاج. كل قياس هاتف تجربة واحدة لكل حالة على WAV البشري نفسه. WER وCER هما نسبة تبديلات وحذف وإدراج الكلمات أو الحروف إلى حجم المرجع بعد تطبيع إملائي دون إصلاح الأرقام. قد تتجاوز النتيجة 100% مع الإدراج. [سجل الهاتف +10](QA_UI_REGRESSION_2026-11-18.md#L55) · [سجل +12](VOICE_ACCURACY_QA_REPORT.md#L34) · [Profile +13](PRODUCT_UPGRADE_1_0_0_13.md#L44)

| مقارنة مختبرية مسجلة في +13 | ما ثبت في سجل المقارنة |
| --- | --- |
| Whisper Tiny INT8 على Windows | بعد التحضير 280% WER و256.5% CER، إخفاق الحقول الأربعة، وسيط التفريغ 2,051 ms، وذروة ذاكرة العملية 359.3 MB |
| Moonshine Base Arabic عبر Sherpa على Windows | 100% WER و82.6% CER، أصاب النوع والتصنيف وأخفق المبلغ والحقبة. وسيط 846 ms وذروة 396.9 MB. نموذج للمقارنة وليس اختيار الإنتاج |
| Moonshine Arabic Tiny Streaming | منع Windows Application Control تحميل المكتبة المشار إليها في التقرير، ولم تقَس الدقة أو الزمن أو الذاكرة |
| Android On-device SpeechRecognizer | تحقُق استكشافي من وجود مزودي النظام. دعم العربية المحلية واستقبال PCM لم يُثبتا، والمقاييس غير متاحة. لا يستعمله تدفق الإنتاج |
| حزم البدائل في قياس +12 على الهاتف | غير متوفرة في تجربة المختبر المشار إليها، وسُجل `MODEL_NOT_PROVISIONED` |

أرقام Windows من ثلاثة تكرارات للحالة على عينة واحدة. لم يعتمد بروتوكول مجموعة بشرية متعددة ولا توجد منه نتائج P95 للتفريغ. واجهة `MASROOFI_ASR_DIAGNOSTICS` في Debug/Profile المشروطين تدعم التجارب وعزلها من الدفتر. [المقارنة](PRODUCT_UPGRADE_1_0_0_13.md#L33) · [البروتوكول التاريخي](P0_VOICE_ACCEPTANCE.md) · [مختبر النماذج](../lib/features/voice_capture/data/asr_model_comparison.dart) · [مدخل أداة التشخيص](../lib/features/settings/presentation/settings_screen.dart#L492)

<a id="text-entry"></a>

## 8. الإدخال بجملة

«إضافة بجملة» في الرئيسية تستدعي `showVoiceCaptureSheet(startWithText: true)`. عند فتح النافذة يبدأ `VoiceCaptureController` جلسة نصية بمعرّف مستقل. يكتب المستخدم عبارة سورية ثم «عرض الحركات للمراجعة». يتولى `previewTranscript` تشغيل المحلل بعد أن يمرر له الدفتر الحسابات النشطة والتصنيفات والحساب الأساسي. ينتج `ParsingResult` نصاً مطبعاً وقائمة `ExtractionCandidate` ورسائل حيث يلزم. [زر الرئيسية](../lib/features/dashboard/presentation/dashboard_screen.dart#L273) · [تهيئة السياق](../lib/features/voice_capture/presentation/voice_capture_sheet.dart#L84) · [previewTranscript](../lib/features/voice_capture/presentation/voice_capture_controller.dart#L628)

- **مثال إدخال رقمي.** «دفعت 2500 مواصلات» من وضع الكتابة يصير 250,000 قرش جديد، بمصروف واقتراح تصنيف المواصلات وحساب افتراضي إذا كانا متاحين. `assumeNewSypForTypedDigits` يخص الأرقام المكتوبة المجردة من مقياس مذكور في جلسة نصية بلا WAV. الرقم الهجائي دون حقبة أو رقمٌ مقترن بمقياس ملتبس يحتاج مراجعة. صيغة قديمة صريحة مثل «2500 ق» في جملة تفسَّر بمقدار 25 ل.س جديدة. [السياسة النصية](../lib/features/voice_capture/domain/arabic_financial_parser.dart#L620)
- **الغموض.** تكرار مبلغين في مرشح واحد، حقبتان متعارضتان، غياب النوع/الحساب/التصنيف أو وجهة التحويل، وعملة غير مدعومة أسباب نقص. لا يختار المحلل تصنيفاً لمجرد وجود تصنيفات أخرى. تظهر القيم الآمنة للاقتراح ومؤشرات النقص، ويستطيع المستخدم تحرير النص أو النوع والمبلغ بالجديدة والتصنيف والحساب أو إزالة المرشح وإضافة آخر. تعدد الجمل المدعومة ينتج معرّفات مرشحين منفصلة. [أسباب الغموض](../lib/features/voice_capture/domain/extraction_candidate.dart#L52) · [التحرير](../lib/features/voice_capture/presentation/voice_candidate_card.dart#L16)
- **الحفظ.** بطاقة المراجعة نفسها تستعملها الكتابة والصوت. بعد «تأكيد وحفظ» تكتب الحركات من طريق `ConfirmVoiceCandidatesUseCase` إلى `TransactionsRepository`. `TransactionSource.manual` للنص بلا صوت، و`voice` عند وجود ملف الصوت. يستخدم المصدران مفاتيح تثبيت على مستوى الالتقاط والمرشح. يطلب إدخال النص نفسه صفر أذونات ميكروفون وأوزان ASR. [التأكيد والمصدر](../lib/features/voice_capture/presentation/voice_candidates_review_view.dart#L249) · [المستودع](../lib/features/transactions/data/event_sourced_transactions_repository.dart#L51)

<a id="storage"></a>

## 9. التخزين والاستعادة والتصدير

### مسارات البيانات داخل Application Support

| المكوّن | المسار النسبي والصيغة |
| --- | --- |
| دفتر الأحداث | `masroofi/v1/event-log/segment-000001.jsonl`. مخطط أحداث `1`. مقطع واحد في التنفيذ الحالي. |
| الإعدادات | `masroofi/v1/settings.json` مع `.bak` و`.tmp` عند الحاجة. مخطط `1`، ويُقرأ عبر `AtomicJsonFile`. |
| المسودات والصوت | `voice_drafts_v1/<captureId>.json` و`voice_temp/<captureId>/recording.wav` مباشرة تحت Application Support. تحفظ `VoiceDraftStore` snapshot بـwrite/flush/rename. يرشح قارئ المسودات ملفات JSON ويرتبها بالأحدث. |
| أوزان الصوت | `models/arabic_asr/` مع آثار تنزيل مؤقتة `.part` تحت Application Support، و`asr_diagnostics/` لتقارير محلية مشروطة. |
| النسخ والتصدير | `masroofi/v1/backups/masroofi_backup_*.masroofi_bak`، و`backups/safety_snapshots/` تحت مجلد الإصدار، و`masroofi/v1/exports/` لـCSV وJSON. |

[دليل المجلدات](../lib/core/storage/app_directories.dart) · [Settings file](../lib/features/settings/data/app_settings_repository.dart#L23) · [VoiceDraftStore](../lib/features/voice_capture/data/voice_draft_store.dart#L135) · [نماذج](../lib/features/voice_capture/data/asr_model_manager.dart#L109) · [النسخ والتصدير](../lib/features/backup_restore/data/backup_restore_service.dart)

### الدفتر والاسترداد

يسجل كل سطر `schemaVersion, eventId, sequence, eventType, occurredAtUtc, idempotencyKey, payload, checksum`. يبني `EventEnvelope` SHA-256 من حقول الغلاف وJSON payload بمفاتيح مرتبة، بما فيها الخرائط المتداخلة. الفحص يكشف تلف السطر، ومجموع التسلسل يجب أن يبدأ من 1 ويستمر دون فجوة. تعيد القراءة فهرس المفاتيح من الأحداث. عملية append تفصل الكتابة وflush عن تحديث الفهرس والبث. إذا لم يعد آخر سطر غير فارغ قابلاً لفك JSON أو بناء غلاف أو لم يطابق checksum، تعيد القراءة كتابة الجزء الصحيح. تلف داخلي أو فجوة توفر خطأ، وتهيئة المخزن تحاول منه الرجوع إلى `.bak` عند وجوده. مخطط أحدث من المدعوم يثير خطأ توافق. آخر سطر غير صالح يمكن أن يُستبعد، ونسخة `.bak` ليست لقطة من كل عملية append. [الغلاف](../lib/core/storage/event_envelope.dart#L48) · [الفحص والاسترداد](../lib/core/storage/local_event_store.dart#L48)

تكتب الإعدادات ذَرّياً عبر مؤقت وflush ونسخ الملف السابق إلى `.bak` ثم rename. يستطيع القارئ استعادة `.bak` من ملف أساسي غائب أو فاسد، ويرمي فساداً إذا لم تتوفر نسخة قابلة للقراءة. يزيل مسار Windows الملف الهدف قبل rename عندما يلزم ويحتفظ بمسار التراجع. استعادة الدفتر باستخدام `replaceAllEvents` تتحقق من القائمة مسبقاً، وتكتب `.restore_tmp`، تأخذ `.bak`، ثم تستبدل وتعيد التحميل. الاستبدال القائم على delete/rename والاسترجاع عبر `.bak` هي ضمانات التنفيذ الفعلية، بما فيها احتمال فقد آخر حدث غير مكتمل عند انقطاع الكتابة. [AtomicJsonFile](../lib/core/storage/atomic_json_file.dart#L7) · [replaceAllEvents](../lib/core/storage/local_event_store.dart#L253)

```mermaid
flowchart TD
  Action["أمر مؤكد"] --> Append["إضافة إلى JSONL مع flush"]
  Append --> Read["قراءة + مخطط + sequence + checksum"]
  Read --> Project["إسقاط وإعادة رسم"]
  Read --> |ذيل غير صالح| Truncate["إعادة كتابة السطور السليمة"]
  Truncate --> Project
  Config["تفضيلات"] --> Atomic["Settings JSON · tmp / bak"]
  Append --> Backup["نسخة مشفرة · أحداث وإعدادات"]
  Atomic --> Backup
  Backup --> Preview["معاينة HMAC والمخطط وChecksum وHash"]
  Preview --> |تأكيد| Safety["Snapshot أمان مشفر"]
  Safety --> Replace["استبدال الدفتر ثم الإعدادات"]
  Replace --> |نجاح| Project
  Replace --> |خطأ مؤجل في الإعدادات| Rollback["استرجاع الأحداث السابقة"]
  Read --> Export["CSV أو JSON محلي"]
  Audio["تسجيل"] --> Draft["WAV + snapshot للمسودة"]
  Draft --> |تأكيد حركات صحيحة| Append
```

### حزمة الاستعادة وصيغ الملفات

1. **النسخ.** الخدمة تجمع snapshots أحداث وإعدادات، تبني `BackupManifest` مع نسخة المخطط والعدادات و`eventsHash` ووقت الإنشاء، و`BackupPayload` يتضمن الوقائع والإعدادات. تكتب ملف `.masroofi_bak` مشفراً بكلمة مرور المستخدم. نطاق الحزمة هو الأحداث والإعدادات. ملفات المسودة وWAV والنماذج منفصلة عن payload. [الإنشاء](../lib/features/backup_restore/data/backup_restore_service.dart#L46) · [البنية](../lib/features/backup_restore/domain/backup_payload.dart)
2. **المعاينة والاستعادة.** تفك الخدمة الحزمة، تتحقق من مصادقتها ومن كل غلاف والـhash الإجمالي، وتبحث توافق إصدار الحزمة. بعد تأكيد الاستبدال من الشاشة تحفظ snapshot أمان مشفرة، وتستبدل الأحداث، ثم تحفظ الإعدادات، وإذا أخفقت الإعدادات تحاول إعادة الأحداث السابقة. يشير الفصل بين الملفين إلى استعادة متعددة الخطوات ذات تراجع، وليس معاملة نظام ملفات واحدة. «استعادة» في التطبيق تختار ملفاً من مجلد النسخ المتاحة، ولا تعرض منتقي ملفات عام أو دمجاً للأحداث. [المعاينة](../lib/features/backup_restore/data/backup_restore_service.dart#L125) · [الاستعادة](../lib/features/backup_restore/data/backup_restore_service.dart#L202) · [اللقطة](../lib/features/backup_restore/data/backup_restore_service.dart#L264)
3. **التصدير.** `exportCsv` يسجل الحركات النشطة وكتلة الديون في UTF-8 مع BOM لدعم Excel العربي، ويهتم باقتباس CSV وتحييد بدايات قادرة على التفسير كصيغ في الحقول النصية. تعرض أعمدة القروش/الليرة الجديدة والقديمة للمقارنة وفق تنسيق التصدير. `exportJson` يكتب معلومات الإصدار والوقت والإعدادات والأحداث. كلا الملفين تصدير محلي غير مشفر، ويعرض الـSheet مسار الملف. JSON التصدير يتضمن الإعدادات المسلسلة بما فيها الحقول الأمنية إذا ضبطها المستخدم. يختلف عقده عن حزمة الاستعادة المشفرة. [CSV](../lib/features/backup_restore/data/backup_restore_service.dart#L311) · [JSON](../lib/features/backup_restore/data/backup_restore_service.dart#L411)
4. **التوافق.** يحفظ الدفتر نص المبلغ وحقبته بجانب القروش. يؤثر تغيير عرض الجديدة في صيغ العرض أكثر من بنية الدفتر، وتظل أسماء حقول وأعمدة تاريخية حيث يتطلب العقد. تستخدم نماذج fromJson قيماً افتراضية لحقول موجودة تاريخياً عند نقصها. bootstrap الحساب الافتراضي يستخدم مفتاح ترحيل ثابت. محاولات إعادة التحميل لا تخلق حساباً افتراضياً إضافياً. ترفض خدمات القراءة مخططاً أحدث، ولا يظهر نظام ترحيل عام لنسخ مستقبلية. [StorageVersion](../lib/core/storage/storage_version.dart) · [الإعدادات](../lib/features/settings/domain/app_settings.dart#L240) · [التسليم +13](PRODUCT_UPGRADE_1_0_0_13.md#L5)

<a id="security"></a>

## 10. الخصوصية والأمان وFirebase

| جانب | التطبيق الفعلي |
| --- | --- |
| PIN ووقت القفل | تدفق ضبط/تغيير PIN من أربعة أرقام في UI. `PinHasher` يولد salt عشوائياً ويخزن SHA-256 لسلسلة تضم salt وPIN، ويقارن بعملية XOR على طول البصمة. `AppLockGate` يحجب شجرة التنقل عند وجود PIN مهيأ وقفل، ويقفل عند العودة إذا بلغت مدة الخلفية التفضيل. بعد 5 أخطاء يُحجب التحقق 30 ثانية. عداد المحاولات ووقت الحجب حالة ذاكرة، وإعدادات القفل والـsalt والبصمة محلية. يبدأ التفضيل بلا قفل. |
| الحماية المحلية | الدفتر والإعدادات وWAV والمسودات في مجلد التطبيق. `allowBackup=false` في Manifest. JSONL وJSON والصوت على القرص بصيغها المحلية غير المشفرة بواسطة التطبيق. PIN بوابة واجهة، وSHA-256 للدفتر فحص سلامة بلا مفتاح. لا توجد طبقة Android Keystore أو Flutter Secure Storage لقفل الدفتر. `biometricsEnabled` قابل للتسلسل دون تدفق تحقق بيومتري نشط. |
| تشفير النسخ | `AuthenticatedCipher` يشتق 64 بايت بـPBKDF2-HMAC-SHA256، ‏10,000 دورة وsalt ‏16 بايت. يستخدم مفتاحين للتشفير AES-256-CTR ولمصادقة HMAC-SHA256، وIV ‏16 بايت وMAC ‏32 بايت. تتحقق القراءة من الترويسة والمصادقة قبل فك المحتوى. تدفق كلمة مرور النسخة مستقل عن PIN، ولا يحفظ التطبيق كلمة المرور كإعداد أو كسجل. |
| الصوت والحذف | إذن تسجيل صريح. أصل الصوت والتفريغ ومسودة المراجعة محلية، وقد يحتفظ بها التطبيق لتمكين إعادة المحاولة. محدِّد الحذف المباشر يتحقق من موقع WAV المسموح ويفحص الروابط الرمزية. خيار `autoDeleteAudioAfterConfirmation` يظهر ويُحفظ في Settings، لكن الحذف المباشر بعد النجاح لا يستشير التفضيل، وتأكيد المسودة لا يتضمن حذف WAV. |
| تنظيف يدوي | زر التنظيف يستدعي `cleanTemporaryAudioFiles`، ويحاول حماية مجلدات الالتقاط التي لها معرّف مسودة ويتجنب النماذج والتقارير والدفتر. في المسار الحالي تُشتق مواقع `voice_temp` و`voice_drafts_v1` من والد `masroofi/v1` أي `masroofi`، بينما يضع المسجل والمسودات المجلدين مباشرة تحت Application Support. هذا اختلاف مثبت في مسار الشيفرة، ولذلك لا يمكن اعتبار الزر ضماناً لمسح WAV المنتج. |
| Manifest والتوقيع | يصرح `RECORD_AUDIO` و`INTERNET` و`POST_NOTIFICATIONS`، ويضبط `POST_NOTIFICATIONS` عبر تدفق إذن FCM حسب نظام Android. Debug وProfile يحتويان تصريح إنترنت للتطوير، والتصريح موجود في Main أيضاً. بناء Release الحالي يستخدم توقيع Debug. لا تظهر تهيئة توقيع إنتاج بمفتاح مخصص في ملف البناء. |

[PIN](../lib/core/security/pin_hasher.dart) · [دورة القفل](../lib/core/security/app_lock_gate.dart#L34) · [التأخير](../lib/core/security/app_lock_controller.dart#L106) · [التشفير](../lib/core/security/authenticated_cipher.dart#L18) · [الخصوصية الصوتية](../lib/features/voice_capture/presentation/voice_capture_controller.dart#L704) · [التنظيف](../lib/features/backup_restore/data/backup_restore_service.dart#L450) · [Manifest](../android/app/src/main/AndroidManifest.xml) · [التوقيع](../android/app/build.gradle.kts#L25)

### إشعارات محلية وسحابية

- **المركز المحلي.** `LocalNotificationService` يشتق التنبيهات عند حساب القائمة من الإعدادات والدفتر والوقت الحالي. تذكير المساء، افتراضياً 21:00 محلياً، يظهر بعد الوقت إذا غاب مصروف اليوم. تنبيه ميزانية الشهر عند الاقتراب/التجاوز، وتنبيه لدين غير مسدد عند الاستحقاق خلال ثلاثة أيام أو بعده. يمكن إخفاء مقادير التفاصيل. هذه تنبيهات داخل واجهة التطبيق. لا يوجد مجدول OS ظاهر للتذكير المالي في الخلفية. الشارة تمثل طول قائمة التنبيهات النشطة، بغير دفتر قراءة مستقل. [المصدر](../lib/core/notifications/local_notification_service.dart#L73)
- **بدء FCM والموافقة.** `fcmPushEnabled` افتراضيه false. يوقف Android ‏FCM auto-init وAnalytics في Manifest، ويمسح `MasroofiApplication.attachBaseContext` تفضيل auto-init الموروث قبل FirebaseInitProvider. توجد تهيئة Firebase أصلية عبر Android، ويهيئ محول Dart ما يلزمه عند الاستدعاء إذا لم يكن Firebase مهيأ. `SettingsController` يزامن الموافقة المحفوظة مع المحول عبر عمليات متسلسلة وحالة دقيقة للرفض أو فشل الحفظ أو التفعيل أو الإلغاء. عند التفعيل يطلب الإذن ويستدعي `getToken` مع بقاء auto-init معطلاً، ويتعامل مع تحديث الرمز. عند الإلغاء يمحو الذاكرة ويحاول إلغاء تسجيل الرمز عبر `deleteToken` مع إبقاء auto-init معطلاً. يستخدم التطبيق وضع الرمز، ولا يستدعي `unregister` الخاص بوضع FID، وتهيئة الإصدار الحالي تشمل تنظيف التسجيل الموروث وفق التدفق. [بدء Android](../android/app/src/main/kotlin/com/masroofi/masroofi_ai/MasroofiApplication.kt#L6) · [المزامنة](../lib/features/settings/presentation/settings_controller.dart#L227) · [المحول](../lib/core/notifications/push_notification_adapter.dart#L72)
- **الاستقبال والرمز.** تدخل رسائل `onMessage` و`onMessageOpenedApp` ورسالة التشغيل الأولي في تدفق المحول، وتظهر وفق الحالة في مركز التنبيهات مع إزالة التكرار حسب الهوية. Android يعالج عرض payload الإشعار في الخلفية، ومعالج Dart الخلفي معطل في Manifest. رمز الجهاز مخزّن في ذاكرة المحول على مستوى الشيفرة، مع زر نسخ صريح عبر قناة Android ووسم Clipboard بالحساسية. لا يوجد في الشيفرة دفتر Tokens في ledger أو واجهة إرسال نسخة مالية إلى Firebase. [محوّل الرسائل](../lib/core/notifications/push_notification_adapter.dart) · [التنبيهات المستلمة](../lib/core/notifications/local_notification_service.dart#L19) · [القناة الأصلية](../android/app/src/main/kotlin/com/masroofi/masroofi_ai/MainActivity.kt#L17)

| وجهة البيانات | ما يحدث |
| --- | --- |
| الجهاز | أحداث الأموال والتصنيفات والالتزامات والديون والإعدادات، النصوص وWAV، مسودات الصوت وملفات التشخيص ونواتج النسخ والتصدير. |
| شبكة تهيئة ASR | طلبات HTTP(S) لجلب ملفات النموذج بحجم وبصمات متوقعة. بيانات الدفتر والصوت ليست جزءاً من الطلب. |
| Firebase/FCM | عمليات تهيئة SDK وتسجيل/حذف رمز وتسجيل تثبيت واستقبال إشعار وفق مسار الموافقة وحالة التسجيل السابقة. مخاطبة SDK لا تتضمن وقت كتابة الدفتر أو المبالغ أو نصوص الصوت. تفاصيل حركة الشبكة الداخلية لـSDK لم تُقَس في هذه المراجعة. |

[مدير التنزيل](../lib/features/voice_capture/data/asr_model_manager.dart#L168) · [Firebase Adapter](../lib/core/notifications/push_notification_adapter.dart#L98) · [سجل دمج FCM](FIREBASE_FCM_INTEGRATION_REPORT.md)

<a id="journeys"></a>

## 11. رحلات الاستخدام

«الحساب» في هذه الرحلات حساب نقد أو محفظة ضمن التطبيق المحلي.

| فعل المستخدم | حالة الواجهة | منطق التطبيق | عملية البيانات | النتيجة |
| --- | --- | --- | --- | --- |
| فتح التطبيق للمرة الأولى | LaunchTheme ثم ثلاث خطوات مع خيار التخطي | Router يقرأ `onboardingCompleted`. الإنهاء يجمع المدخلات الاختيارية | كتابة `OnboardingDraft` والإعدادات وbootstrap حساب نقدي عند الحاجة | الرئيسية مع دفتر محلي ورصيد معروف إذا توفر افتتاحي |
| إنشاء حساب | أموالي ← إضافة حساب، اسم ونوع وخيار أساسي | `AccountEditorSheet` يتحقق من الاسم والمبلغ الاختياري | `AccountCreated` ومفتاح جلسة | الحساب في أموالي وقوائم الحركة |
| إضافة رصيد افتتاحي | حقل التهيئة أو الإنشاء أو تحرير حساب قائم | تحليل بالجديدة، والصفر معلوم عند إدخاله | افتتاحي داخل `AccountCreated` أو `AccountOpeningBalanceSet` | يتغيّر الرصيد المحسوب ويبقى دخل الفترة كما كان |
| تسجيل مصروف يدوي | الرئيسية أو السجل، اختيار حساب وفئة ومبلغ ثم تأكيد | `MoneyParser` وقواعد النوع والحساب | `TransactionRecorded` بالمصدر `manual` | تنخفض قيمة الحساب ويظهر المصروف في التقرير والميزانية المطابقة |
| تسجيل مصروف صوتي | الميكروفون، إذن، التسجيل، «إنهاء»، مراجعة بطاقة | WAV محلي، ASR ثم تحليل وتأكيد مرشح مكتمل | حفظ WAV، ثم `TransactionRecorded` بالمصدر `voice` عند التأكيد | مصروف إذا صحّ التفريغ أو صححه المستخدم. عند التعثر يمكن إعادة المحاولة أو فتح مسودة |
| تسجيل مصروف بجملة | الرئيسية ← إضافة بجملة، كتابة، معاينة، تعديل أو تأكيد | محلل سوري وسياق دفتر | مرشح عابر حتى التأكيد، ثم `TransactionRecorded` بالمصدر `manual` | نفس الأثر المالي للنموذج اليدوي |
| مراجعة مبلغ ملتبس | البطاقة تظهر نقص الحقبة أو المبلغ أو غموضاً | يحرّر المستخدم النص أو المبلغ بالجديدة ويكمل الحقول | لا قيد للمقترح الناقص، ثم مفتاح المرشح عند اعتماده | حفظ القيمة المعتمدة أو إزالة المرشح أو حفظ الصوت كمسودة |
| تسجيل دخل | «إضافة دخل» أو اختيار دخل في المحرر | مبلغ موجب وحساب وتصنيف دخل | `TransactionRecorded` بنوع income | زيادة رصيد الحساب ودخل الفترة |
| تحويل بين الحسابات | تحديد مصدر ووجهة مختلفة ومبلغ | تحقق من اختلاف الحسابين | حدث واحد مع `accountId` و`toAccountId` | المصدر ينخفض والوجهة ترتفع. دخل ومصروف الفترة مستقلان عن التحويل |
| تعديل أو إلغاء حركة | تفاصيل الحركة ← تعديل أو تأكيد حذف ثم تراجع إن لزم | تحرير أو إلغاء واستعادة | `TransactionAmended` أو `TransactionVoided` أو `TransactionRestored` | إعادة احتساب الرصيد والفئات من الحالة الجديدة |
| إدارة دين وسداد | أموالي ← الديون والسلف ← إضافة/تفاصيل ← دفعة | يحدد الاتجاه والأثر عند النشوء ويتحقق من المتبقي والمراجعة | `DebtCreated` ثم `DebtPaymentRecorded` مع تعديل/إلغاء بشروط | تحديث الذمة والثروة والحساب المرتبط |
| إنشاء ميزانية | أموالي ← الميزانيات ← تحديد ميزانية | تصنيف وحد موجب وسنة وشهر | `BudgetCreated` أو `BudgetUpdated` | تقدم من إنفاق الفئة وتنبيه حسب القواعد |
| إضافة التزام | أموالي ← الميزانيات ← إضافة التزام | تحقق مبلغ وعنوان ويوم، وحالة اشتقاق شهرية | `RecurringObligationCreated` ثم تحديث عند تعليم الدفع | بطاقة التزام، وفتح مصروف مسبق التعبئة عند طلب المستخدم |
| استعراض التقارير | تبويب التقارير وتحديد فترة | حدود محلية وتجميع أنواع الحركة وأعلى التصنيفات | قراءة `LedgerReadModel` والإعدادات | ملخص تدفق الفترة والذمم والثروة الحالية |
| حفظ نسخة مشفرة | الإعدادات ← إنشاء نسخة، كلمة مرور وتأكيد | جمع الأحداث والإعدادات والتشفير والمصادقة | ملف `.masroofi_bak` محلي | مسار الملف وملخص النتيجة |
| استعادة نسخة | اختيار ملف وكلمة مرور ومعاينة وتأكيد | Verify وSnapshot وReplace ثم refresh أو تراجع عند فشل كتابة الإعدادات | استبدال الدفتر والإعدادات | عرض الحالة المستعادة أو رسالة خطأ والتراجع عند نجاحه |
| حجب الأرقام وضبط PIN | الإعدادات ← PIN والقفل التلقائي والحجب | `PinHasher` و`AppLockNotifier` وتطبيق mask | تفضيلات وsalt/hash بالإعدادات | شاشة قفل عند تحقق الشرط وحجب مواضع الرئيسية |
| استقبال تنبيه | الجرس أو مركز التنبيهات، مع FCM اختياري | قواعد مالية محلية أو تحويل رسالة FCM بعد تسجيل مأذون | إعدادات محلية، والتنبيهات المستلمة في الذاكرة | قائمة أو فراغ. التنبيهات المالية المشتقة تعمل محلياً |

تقتصر الميزانية العامة في التهيئة على قيمة مسودة. تبدأ الميزانية التي تؤثر في التقارير والتنبيهات من تبويب الميزانيات حسب التصنيف. اكتشاف الدين من الكلام يتطلب استعمال تدفق الديون لإنشاء الالتزام. التردد الأسبوعي والسنوي يخزن المرجع ويعرضه، وحساب حالة الاستحقاق الدورية في البطاقة يخص الشهري. [التهيئة](../lib/features/settings/presentation/settings_controller.dart#L98) · [الديون في المحلل](../lib/features/voice_capture/domain/arabic_financial_parser.dart#L151) · [عرض الالتزامات](../lib/features/budgets/presentation/budgets_and_obligations_tab_view.dart#L310)

<a id="qa"></a>

## 12. الجودة والاختبارات والأداء

### تغطية الشجرة الحالية

| المجال | الاختبارات وما تغطيه |
| --- | --- |
| Unit للمال والإسقاط | الإنشاء والحدود والأرقام العربية والفارسية والتنسيق والتحويل، غياب الافتتاحي، المصدر والوجهة، الدخل والمصروف وتطبيق الأحداث. [المبلغ](../test/core/money/money_amount_test.dart) · [التحليل والتنسيق](../test/core/money/money_formatter_parser_test.dart) · [الإسقاط](../test/core/ledger/ledger_projection_test.dart) |
| التزامن وسلامة المجال | إنشاء/تعديل/إلغاء/استعادة حركة، التزامن وإعادة الطلب وسياق دين متعارض، الثروة والسداد، مطابقة شهر الميزانية وتعليم الالتزام. [الحركات](../test/features/transactions/transactions_repository_test.dart) · [تزامن الديون](../test/features/debts/debts_concurrency_and_integrity_test.dart) · [إسقاط الديون](../test/features/debts/ledger_projection_debt_test.dart) · [الميزانيات والالتزامات](../test/features/budgets/budgets_and_obligations_test.dart) |
| Persistence/Backup/Security | JSONL والمفاتيح والذيل غير المكتمل، AtomicJsonFile، التهيئة والتعافي من الاستعادة، المصادقة ورفض الحزمة وCSV وتقييد PIN. [المتجر](../test/core/storage/local_event_store_test.dart) · [التراجع](../test/core/storage/restore_resilience_test.dart) · [JSON](../test/core/storage/atomic_json_file_test.dart) · [الحزمة](../test/features/backup_restore/backup_restore_service_test.dart) · [التشفير](../test/core/security/authenticated_cipher_test.dart) · [القفل](../test/core/security/app_lock_controller_test.dart) |
| Parser وعقود الصوت | سورية وتطبيع الأعداد والحقبة، التصحيح وتعدد المرشحين والكلام عن دين، WER/CER ومقاييس الحقول. [Parser](../test/features/voice_capture/arabic_financial_parser_test.dart) · [ديون الصوت](../test/features/debts/debts_voice_recognition_test.dart) · [WER](../test/features/voice_capture/wer_scoring_test.dart) |
| التسجيل والاستدلال والمسودات | WAV والإشارة والتقطيع، الأوزان وSherpa ونقل العامل، عزل الجلسات وإعادة المحاولة وسلامة الحفظ الجزئي. اختبار تنزيل حي ضمن `SCRIPT03_NETWORK_QA` ومتجاوز افتراضياً. [WAV](../test/features/voice_capture/wav_diagnostics_test.dart) · [التحضير](../test/features/voice_capture/audio_preprocessor_test.dart) · [المسار](../test/features/voice_capture/local_asr_pipeline_test.dart) · [العامل](../test/features/voice_capture/asr_worker_transport_test.dart) · [الحزمة](../test/features/voice_capture/asr_model_manager_test.dart) · [التنزيل](../test/features/voice_capture/model_download_acceptance_test.dart) · [العزل](../test/features/voice_capture/voice_session_isolation_test.dart) · [المسودات](../test/features/voice_capture/voice_drafts_test.dart) |
| Widget والملاحة والوصول | الإقلاع والتهيئة والرئيسية والسجل والتقارير والصوت. RTL وLight/Dark، تكبير 1.5 في التقارير و1.6 في Sheet ضيقة، وتجربة تركيب مجموعات السجل المرئية. توجد fixtures وoverrides. [الإقلاع](../test/widget_test.dart) · [الملاحة](../test/features/ui/onboarding_navigation_test.dart) · [الرئيسية والسجل](../test/features/ui/dashboard_and_components_test.dart) · [التصميم](../test/features/ui/design_system_components_test.dart) · [التقارير](../test/features/reports/reports_screen_test.dart) · [صوت](../test/features/voice_capture/voice_capture_sheet_test.dart) |
| الإشعارات وAndroid | قواعد مالية، إذن وإلغاء وإعادة تهيئة FCM عبر واجهات الاختبار، `FcmStartupTest` مع Robolectric لتفضيل auto-init الموروث. اختبار إصدار التطبيق عبر MethodChannel. [التنبيهات](../test/core/notifications/local_notification_service_test.dart) · [FCM](../test/core/notifications/push_notification_adapter_test.dart) · [Robolectric](../android/app/src/test/kotlin/com/masroofi/masroofi_ai/FcmStartupTest.kt) · [الإصدار](../test/features/settings/installed_version_label_test.dart) |

تجمع `test/` اختبارات وحدة وWidget وتكامل خدمات ومستودعات بملفات مؤقتة. يحتوي `android/app/src/test/` اختبار Android أصلياً، ولا يظهر مجلد `integration_test/` لمجموعة Flutter End-to-End مركبة على هاتف. تؤخذ أدلة أذونات النظام الحقيقية، وحفظ البيانات عبر تحديث APK، والاستدلال في وضع الطيران، وتسجيل بشري بميكروفون الجهاز، والتدقيق البصري وProfile من التجارب الميدانية السابقة.

### نتائج التنفيذ التاريخية

| التاريخ والإصدار | النتيجة المسجلة |
| --- | --- |
| 15 نوفمبر · تقارير الأساس الأولى | 39 ثم 56 اختباراً ناجحاً في تقريرين مستقلين وتحليل بلا ملاحظات مسجلة. [الأساس](QA_SCRIPT_01.md) · [الدفتر](QA_SCRIPT_02.md) |
| 16–17 نوفمبر · نقاط التحقق الصوتية المبكرة | سجل +2 يبيّن 135 ناجحاً، و+4 يبيّن 140 ناجحاً، و+6 يبيّن 149 ناجحاً، مع 1 متجاوز في كل تشغيل مذكور. [أدلة +2](evidence/asr_p0/deployment.json) · [اختبارات +2](evidence/asr_p0/flutter_test.log) · [حزمة +4](evidence/voice_sheet_p0/apk_metadata.txt) · [اختبارات +4](evidence/voice_sheet_p0/flutter_test.log) · [حزمة +6](evidence/path_parity_p0/apk6_metadata.txt) · [اختبارات +6](evidence/path_parity_p0/flutter_test.log) |
| 17 نوفمبر · `1.0.0+7` | 155 ناجحاً و1 تنزيل اختياري متجاوز وتحليل نظيف وبناء Debug. قبول ASR البشري مفتوح. [QA الصوت](QA_SCRIPT_03.md) · [Flutter](evidence/week01/flutter_test.log) |
| 17 نوفمبر · `1.0.0+8` | 179 ناجحاً و1 متجاوز وتحليل نظيف. [QA التدفقات المالية](QA_SCRIPT_04.md) |
| 17–18 نوفمبر · `1.0.0+9` | 217 ناجحاً و1 متجاوز في تدقيق الأمان. 228 ناجحاً و1 متجاوز في تقرير FCM الأحدث للرقم نفسه، مع نجاح اختبار Robolectric واحد. [الأمان](QA_SCRIPT_05.md) · [دمج FCM](FIREBASE_FCM_INTEGRATION_REPORT.md) |
| 18 نوفمبر · `1.0.0+10` | 237 ناجحاً و1 متجاوز وتحليل نظيف. القبول الميداني سجل حجباً بسبب ASR ومشكلات إصدار وعرض مع تكبير النص في تلك الجولة. [انحدار UI](QA_UI_REGRESSION_2026-11-18.md) · [Flutter](../build_local/ui_regression_20261118/flutter_test.log) |
| 18 نوفمبر · متابعة `1.0.0+11` | يسجل التشغيل الشامل في مجلد هذه الجولة 238 ناجحاً و1 متجاوز و2 فاشلين في عرض الإصدار وتبويبات RTL المكبرة. ويسجل التشغيل الموجه 5 ناجحة، والتحليل نظيف. تُذكر النتائج بحدود تشغيلاتها. [الإصدار](../build_local/asr_followup_20261118/install_verification.txt) · [الشامل](../build_local/asr_followup_20261118/flutter_test.log) · [الموجّه](../build_local/asr_followup_20261118/targeted_test.log) · [التحليل](../build_local/asr_followup_20261118/analyze.log) |
| 19 نوفمبر · `1.0.0+12` | 243 ناجحاً و1 متجاوز وتحليل بلا ملاحظات، وإعادة القياس على WAV بشري سابق في وضع الطيران. [التحليل](../build_local/refinement_20261119/analyze.log) · [Flutter](../build_local/refinement_20261119/flutter_test.log) · [الصوت](VOICE_ACCURACY_QA_REPORT.md) |
| 19 نوفمبر · `1.0.0+13` | **245 ناجحاً و1 متجاوز**، `flutter analyze` بلا ملاحظات، ومخرجات Debug/Profile/Release. وثق تقرير التسليم مقارنة التوقيع واستمرارية بصمات نطاق البيانات عند تحديث هاتف حقيقي. [Flutter](../build_local/product_upgrade_20261119/flutter_test.log) · [التحليل](../build_local/product_upgrade_20261119/analyze.log) · [التسليم](PRODUCT_UPGRADE_1_0_0_13.md) |

أعداد الجدول من السجلات التاريخية. تخطي اختبار الشبكة لا يثبت تنزيله، وتغطية Widget لا تقيس جودة كلام بشري. لم تُشغّل أوامر الاختبار أو البناء في جلسة التوثيق. [البروتوكول](P0_VOICE_ACCEPTANCE.md) · [اختبار الشبكة المشروط](../test/features/voice_capture/model_download_acceptance_test.dart#L63)

### أداء Profile المقاس

- هاتف Android ‏15، ‏+13، جلسة تنقل وتشخيص حقيقية. سجّل `dumpsys gfxinfo` ‏296 إطاراً، منها 75 متعثراً (25.34%)، وP50 ‏27 ms وP90 ‏40 ms وP95 ‏46 ms. القياس على مستوى النافذة عبر الجلسة. التفاصيل الخاصة بكل تدفق Flutter غير متوفرة. [سجل الإطارات](../build_local/product_upgrade_20261119/profile_gfxinfo.txt) · [التقرير](PRODUCT_UPGRADE_1_0_0_13.md#L44)
- ذاكرة عملية التطبيق بعد ASR على المرجع نفسه في A/B/C ‏468.6 / 473.8 / 329.0 MB. أزمنة التفريغ ‏4,352 / 1,450 / 1,494 ms. نقطة قياس واحدة لكل مسار، وتعكس كامل العملية. مقاييس P95 الصوت عبر متحدثين وأجهزة وأثر الجلسات الممتدة غير متاحة. [قياس Profile](PRODUCT_UPGRADE_1_0_0_13.md#L44)

<a id="features"></a>

## 13. جرد الميزات وحالتها

`Implemented` لمسار المستخدم الموصول في المصدر. `Partially Implemented` لسلوك محدود النطاق أو لطبقة موجودة مع مدخل ناقص. `Experimental` للتشخيص والمقارنة. `Disabled` لكود لا يصل إليه المستخدم في التهيئة المعنية. `Not Implemented` لوظيفة بلا تنفيذ نشط.

| الميزة والوحدة | المدخل والسلوك | الاعتماد والحفظ والمصدر | الحالة |
| --- | --- | --- | --- |
| التهيئة · onboarding | أول تشغيل، ترحيب وعملة ومدخلات اختيارية | SettingsController ومسودة في JSON وbootstrap الحساب. [Onboarding](../lib/features/onboarding/presentation/onboarding_screen.dart) | Implemented |
| الرئيسية ومؤشرات اليوم والشهر · dashboard | فرع الرئيسية، الرصيد والسياق الشهري واليوم وآخر الحركات | الدفتر والإعدادات. [Dashboard](../lib/features/dashboard/presentation/dashboard_screen.dart) | Implemented |
| حسابات وافتتاحي وافتراضي · accounts | أموالي أو الإقلاع، إنشاء/تحرير، والرصيد غير المعيّن مجهول | AccountsRepository وأحداث الحساب. [المحرر](../lib/features/accounts/presentation/account_editor_sheet.dart) | Implemented |
| أرشفة/استعادة حساب · accounts | أوامر Repository بلا مدخل محرر حالي | `AccountArchived / AccountRestored`. [المستودع](../lib/features/accounts/data/event_sourced_accounts_repository.dart) | Partially Implemented |
| مصروف ودخل يدويان · transactions | الرئيسية/السجل/اليوم، موجب وتصنيف وحساب | MoneyParser وTransactionsRepository وJSONL. [المحرر](../lib/features/transactions/presentation/transaction_editor_screen.dart) | Implemented |
| تحويل داخلي · transactions | الرئيسية أو نوع التحويل، حسابان مختلفان | قيد واحد بحسابين خارج مجاميع الدخل والمصروف. [المستودع](../lib/features/transactions/data/event_sourced_transactions_repository.dart) | Implemented |
| تصفية وبحث وفرز وتفاصيل وتعديل/حذف وتراجع · transactions | السجل وتفاصيل اليوم والحركة وتأكيد الحذف | حالة عرض عابرة، وأحداث تعديل/إلغاء/استعادة. [السجل](../lib/features/transactions/presentation/transactions_screen.dart) · [التفاصيل](../lib/features/transactions/presentation/transaction_details_screen.dart) | Implemented |
| ليرة جديدة ومعادل قديمة · money | المحررات والمراجعة والعرض وإيضاح الإعدادات | القروش الصحيحة وبيانات الأصل. [المحلل](../lib/core/money/money_parser.dart) · [الحركة](../lib/features/transactions/domain/financial_transaction.dart) | Implemented |
| التصنيفات · categories | أموالي ← فئات مصروف ودخل وإضافة باسم وأيقونة | فئات مضمّنة و`CategoryCreated`. update/archive في المستودع والإسقاط. [الشاشة](../lib/features/categories/presentation/categories_screen.dart) · [المستودع](../lib/features/categories/data/category_repository.dart) | Partially Implemented |
| تقارير التدفق والثروة · reports | اليوم/الأسبوع/الشهر/السنة، مصاريف التصنيفات والذمم | قراءة الدفتر والإعدادات بلا إجماليات محفوظة مستقلاً. [التقارير](../lib/features/reports/presentation/reports_screen.dart) | Implemented |
| الدين والسلف والسداد · debts | تبويب وتفاصيل وإنشاء وتعديل وسداد وإلغاء مشروط | تحقق المتبقي والمراجعة، قفل للأوامر وأحداث. [المستودع](../lib/features/debts/data/debts_repository.dart) | Implemented |
| ميزانية شهرية حسب التصنيف · budgets | تبويب الميزانيات وإضافة/تعديل | أحداث وإسقاط شهري من المصروف الفعلي. [الإسقاط](../lib/core/ledger/ledger_projection.dart#L161) · [المحرر](../lib/features/budgets/presentation/budget_editor_sheet.dart) | Implemented |
| حد الميزانية العامة في التهيئة · onboarding | الحقل الاختياري في الخطوة الثالثة | مخزن في `OnboardingDraft` بلا ميزانية فئة أو حد عام في الدفتر. [الإعدادات](../lib/features/settings/domain/app_settings.dart#L57) | Partially Implemented |
| الالتزامات الشهرية · obligations | تبويب الميزانيات، إضافة، وفتح مصروف أو تعليم مدفوع | أحداث الاستحقاق وآخر دفع، والإجراءان مستقلان. [العرض](../lib/features/budgets/presentation/budgets_and_obligations_tab_view.dart#L310) | Implemented |
| تعديل/أرشفة ميزانية أو التزام · budgets / obligations | تعديل الميزانية من بطاقتها. محرر الالتزام يقبل سجلاً قائماً برمجياً، وقائمة الالتزامات لا تستدعي هذا الفرع | يوفّر المستودعان أحداث الأرشفة. لا زر أرشفة متصل في التبويب. [المحرر](../lib/features/obligations/presentation/obligation_editor_sheet.dart) · [الميزانيات](../lib/features/budgets/data/budgets_repository.dart#L71) · [الالتزامات](../lib/features/obligations/data/obligations_repository.dart#L184) | Partially Implemented |
| الالتزامات الأسبوعية والسنوية · obligations | اختيار التردد وعرض المرجع وآخر دفع | يحفظ النموذج حقول الفترة، ودورة الاستحقاق الفعلية في البطاقة شهرية. [النموذج](../lib/features/obligations/domain/recurring_obligation.dart) · [العرض](../lib/features/budgets/presentation/budgets_and_obligations_tab_view.dart#L320) | Partially Implemented |
| إضافة بجملة · voice_capture | الرئيسية، إدخال ومعاينة وتأكيد | المحلل الحتمي وUse Case والدفتر بمصدر manual. [النافذة](../lib/features/voice_capture/presentation/voice_capture_sheet.dart) | Implemented |
| التقاط WAV وتجهيز النموذج وإعادة المحاولة · voice_capture | الميكروفون وشاشة الصوت، تنزيل وفحص وكتابة بديلة | record وAsrModelManager وملفات محلية. [التسجيل](../lib/features/voice_capture/data/local_audio_recorder_service.dart) · [التجهيز](../lib/features/voice_capture/data/asr_model_manager.dart) | Implemented |
| التفريغ السوري من تسجيل · voice_capture | تسجيل أو إعادة تشغيل مسودة ثم مراجعة | Whisper Tiny INT8 عبر Sherpa. القبول `BLOCKED_ASR_ACCURACY`. [المحرك](../lib/features/voice_capture/data/on_device_speech_engine.dart) · [السجل](PRODUCT_UPGRADE_1_0_0_13.md) | Partially Implemented |
| مراجعة المرشحين ومسودات الصوت · voice_capture | بعد الصوت/النص أو من مسودات السجل | تحرير وتأكيد وحفظ جزئي وإيصالات. JSON/WAV ثم الدفتر عند التأكيد. [المراجعة](../lib/features/voice_capture/presentation/voice_candidates_review_view.dart) · [المسودات](../lib/features/voice_capture/presentation/voice_drafts.dart) | Implemented |
| فهم دين أو التزام من جملة · voice_capture | محلل النص والصوت يميز الدين والنية المستقبلية | حالة خاصة في المرشح، وإنشاء الكيان من محرر وحدته المختصة. [المحلل](../lib/features/voice_capture/domain/arabic_financial_parser.dart#L115) | Partially Implemented |
| التقاط مصغر ونافذة معلومات الصوت · voice_capture | مكونات موجودة في المصدر. شريط القاع يستعمل VoiceCaptureSheet | الالتقاط المصغّر معزول ومختبَر. [QuickVoiceCapture](../lib/features/voice_capture/presentation/quick_voice_capture.dart) · [VoiceInfoSheet](../lib/features/voice_capture/presentation/voice_info_sheet.dart) | Disabled |
| تشخيص A/B/C ومقارنة نماذج · voice_capture | الإعدادات في Debug/Profile مع flag | WAV ومقاييس محلية، والبدائل تتطلب ملفات منفصلة. [التشخيص](../lib/features/voice_capture/presentation/asr_diagnostics_screen.dart) | Experimental |
| دخول التشخيص في Release · settings | تحجب نسخة Release الإجراء | شرط `!kReleaseMode`. [الشرط](../lib/features/settings/presentation/settings_screen.dart#L492) | Disabled |
| التنبيهات المحلية · notifications | جرس الرئيسية والإعدادات، ميزانية ودين وتذكير مسائي | قائمة مشتقة من الدفتر والتفضيلات. [الخدمة](../lib/core/notifications/local_notification_service.dart) | Implemented |
| جدولة إشعار مالي في نظام التشغيل · notifications | يقدم المنتج مركز التنبيهات داخل التطبيق | لا يظهر مجدول OS للتذكير المالي. [الخدمة](../lib/core/notifications/local_notification_service.dart) | Not Implemented |
| FCM والاستقبال · notifications | إعدادات وموافقة وإذن Android ثم تسجيل، افتراضياً متوقف | Adapter وFirebase، التفضيل في JSON والرمز في ذاكرة Dart. [FCM](../lib/core/notifications/push_notification_adapter.dart) | Implemented |
| المظهر وRTL وبداية الأسبوع وتقليل الحركة · settings | الإعدادات، أثر في الجذر والتقرير والمكونات | SettingsController وJSON. [الإعدادات](../lib/features/settings/presentation/settings_screen.dart) | Implemented |
| PIN وحجب الرئيسية · security | إعدادات وشاشة القفل | hash/salt وتفضيلات، ومحاولات/مهلة في الذاكرة. [القفل](../lib/core/security/app_lock_controller.dart) | Implemented |
| تحقق بيومتري وتشفير دفتر نشط · security | يوجد حقل بيومتري وأداة تشفير للنسخ | لا تدفق بيومتري أو تشفير تطبيقي للدفتر على القرص. [Settings](../lib/features/settings/domain/app_settings.dart) · [آلة التشفير](../lib/core/security/authenticated_cipher.dart) | Not Implemented |
| تنظيف الصوت وتفضيل الحذف · backup_restore / settings | الإعدادات والحفظ المباشر | اختلاف مسار التنظيف عن مجلدات التسجيل، وخيار الحذف قائم بلا ربط مباشر بسلوك التأكيد. [التنظيف](../lib/features/backup_restore/data/backup_restore_service.dart#L450) | Partially Implemented |
| النسخ والاستعادة المشفرة · backup_restore | الإعدادات، اختيار محلي ومعاينة وتأكيد | استبدال متعدد الخطوات ولقطة تراجع، أحداث وإعدادات. [الخدمة](../lib/features/backup_restore/data/backup_restore_service.dart) | Implemented |
| CSV وJSON · backup_restore | الإعدادات ← تصدير | ملفات محلية وعقد CSV متوافق مع العربية. [التصدير](../lib/features/backup_restore/data/backup_restore_service.dart#L331) | Implemented |
| القوالب · quick_entry | كائنات ومستودع بلا مدخل للمستخدم | `TransactionTemplate` وأحداث وإسقاط. [القوالب](../lib/features/quick_entry/data/templates_repository.dart) | Partially Implemented |
| هوية مستخدم ومزامنة دفتر سحابية · app | إنشاء الحساب يخص كياناً مالياً محلياً | لا توجد شاشة تسجيل دخول، ولا مستودع مزامنة أو Firebase Auth. [الاعتمادات](../pubspec.yaml#L30) · [المتجر](../lib/core/storage/local_event_store.dart) | Not Implemented |
| توقعات مستقبلية وتنبيه تكرار وتعلم التصنيف · ledger / voice_capture | مؤشرات فعلية وتحرير يدوي ومراجعة | التثبيت يخص مفاتيح العمليات والمحلل حتمي. [الإسقاط](../lib/core/ledger/ledger_projection.dart) · [المحلل](../lib/features/voice_capture/domain/arabic_financial_parser.dart) | Not Implemented |

<a id="reference"></a>

## 14. المرجع التقني وتتبع المصدر

روابط الشيفرة نسبة إلى مجلد `docs/`. تشير `#L…` إلى مواضع في نسخة المصدر التي روجعت. يربط القسم 4 ملفات الواجهات بأسماء الشاشات، وتربط الجداول التالية الأنواع والمستودعات وProviders بالتنفيذ.

### الملفات والأنواع والخدمات

| الوحدة | الرموز ومصدرها |
| --- | --- |
| App | `main`، `bootstrap`، `MasroofiApp`، `AppTheme`، `RouteNames`. [main](../lib/main.dart#L3) · [bootstrap](../lib/app/bootstrap.dart#L11) · [App](../lib/app/masroofi_app.dart#L11) · [Theme](../lib/app/theme/app_theme.dart#L7) · [Routes](../lib/app/router/route_names.dart#L2) |
| تخزين | `AppDirectories` و`StorageVersion` و`EventEnvelope` و`LocalEventStore` و`AtomicJsonFile`، وأخطاء `StorageFailure` و`UnsupportedSchemaVersionFailure` و`CorruptDataFailure`. [المجلدات](../lib/core/storage/app_directories.dart#L6) · [المخطط](../lib/core/storage/storage_version.dart#L2) · [الغلاف](../lib/core/storage/event_envelope.dart#L5) · [المتجر](../lib/core/storage/local_event_store.dart#L12) · [JSON](../lib/core/storage/atomic_json_file.dart#L7) · [الأخطاء](../lib/core/storage/storage_failure.dart) |
| الإسقاط | `LedgerEventTypes`، `IdempotencyKeys`، `LedgerReadModel`، `LedgerProjection`، و`LedgerNotifier` للقراءات الحية. [الأنواع](../lib/core/ledger/ledger_event_types.dart#L2) · [المفاتيح](../lib/core/ledger/idempotency_keys.dart#L2) · [النموذج](../lib/core/ledger/ledger_projection.dart#L14) · [الإسقاط](../lib/core/ledger/ledger_projection.dart#L409) · [المراقب](../lib/core/ledger/ledger_read_model_provider.dart#L11) |
| المال والحساب | `MoneyAmount` و`MoneyParser` و`MoneyFormatter` و`CurrencyEra` و`FinancialAccount/AccountType`. [المبلغ](../lib/core/money/money_amount.dart#L14) · [التحليل](../lib/core/money/money_parser.dart#L16) · [التنسيق](../lib/core/money/money_formatter.dart#L6) · [الحقبة](../lib/core/money/currency_era.dart#L2) · [الحساب](../lib/features/accounts/domain/financial_account.dart#L28) |
| الحركات والفئات والقوالب | `FinancialTransaction` و`TransactionType` و`TransactionSource`، `Category/CategoryKind`، `TransactionTemplate`. [الحركة](../lib/features/transactions/domain/financial_transaction.dart#L53) · [الفئة](../lib/features/categories/domain/category.dart#L22) · [القالب](../lib/features/quick_entry/domain/transaction_template.dart#L4) |
| الذمم والميزانية والالتزام | `FinancialDebt/DebtType/DebtStatus`، `DebtPayment`، `CategoryBudget/BudgetProgress`، `RecurringObligation/ObligationFrequency`. [الدين](../lib/features/debts/domain/financial_debt.dart#L67) · [الدفعة](../lib/features/debts/domain/debt_payment.dart#L5) · [الميزانية](../lib/features/budgets/domain/category_budget.dart#L5) · [الالتزام](../lib/features/obligations/domain/recurring_obligation.dart#L33) |
| عقود الصوت | `AudioRecorderService` و`MicrophonePermissionStatus` و`AudioCaptureFailure` و`RecordingSession/RecordedAudio` و`SpeechTranscriptionEngine/OfflineModelStatus` و`TranscriptionResult`. [Recorder](../lib/core/audio/audio_recorder_service.dart) · [Permission](../lib/core/audio/microphone_permission_status.dart) · [Failures](../lib/core/audio/audio_capture_failure.dart) · [Session](../lib/core/audio/recording_session.dart) · [ASR](../lib/core/audio/transcription_engine.dart) · [Result](../lib/core/audio/transcription_result.dart) |
| تنفيذ الصوت | `LocalAudioRecorderService`، `AudioPreprocessor/ProcessedAudioChunks`، `WavInspection`، `LocalAsrPipeline`، `OnDeviceSpeechEngine`، `AsrModelManager/AsrModelFileSpec/ModelDownloadProgress`. [Recorder](../lib/features/voice_capture/data/local_audio_recorder_service.dart#L12) · [WAV](../lib/features/voice_capture/data/wav_diagnostics.dart#L5) · [Preprocessor](../lib/features/voice_capture/data/audio_preprocessor.dart#L42) · [Pipeline](../lib/features/voice_capture/data/local_asr_pipeline.dart#L13) · [Engine](../lib/features/voice_capture/data/on_device_speech_engine.dart#L22) · [Model Manager](../lib/features/voice_capture/data/asr_model_manager.dart#L63) |
| تفسير ومراجعة | `ArabicFinancialParser` و`DeterministicArabicFinancialParser` و`ParsingContext`، `ParsingResult`، `ExtractionCandidate/TransactionIntent/CandidateReviewStatus/AmbiguityReason`، `ConfirmVoiceCandidatesUseCase/VoiceCommitResult`. [Parser](../lib/features/voice_capture/domain/arabic_financial_parser.dart#L10) · [Result](../lib/features/voice_capture/domain/parsing_result.dart#L4) · [Candidate](../lib/features/voice_capture/domain/extraction_candidate.dart) · [Use Case](../lib/features/voice_capture/domain/confirm_voice_candidates_use_case.dart#L39) |
| حالة الصوت والمسودات | `VoiceCaptureState/VoiceFlowStage/VoiceCaptureController` و`VoiceDrafts/VoiceDraftStore/VoiceDraft/VoiceDraftStatus`. [المتحكم](../lib/features/voice_capture/presentation/voice_capture_controller.dart#L18) · [Draft Notifier](../lib/features/voice_capture/presentation/voice_drafts.dart#L29) · [Draft Model وStore](../lib/features/voice_capture/data/voice_draft_store.dart) |
| الإعدادات والقفل | `AppSettings` و`OnboardingDraft` و`AppThemeMode` و`WeekStartDay`، `SettingsController`، `AppLockState/AppLockNotifier/AppLockGate`، `PinHasher`. [Settings](../lib/features/settings/domain/app_settings.dart#L99) · [Controller](../lib/features/settings/presentation/settings_controller.dart#L49) · [Lock](../lib/core/security/app_lock_controller.dart#L6) · [Gate](../lib/core/security/app_lock_gate.dart#L8) · [PIN](../lib/core/security/pin_hasher.dart#L6) |
| النسخ والتشفير | `AuthenticatedCipher/Aes256Ctr`، `BackupRestoreService`، `BackupManifest/BackupPreview/BackupPayload`. [Cipher](../lib/core/security/authenticated_cipher.dart#L18) · [AES](../lib/core/security/aes_cipher.dart#L7) · [Service](../lib/features/backup_restore/data/backup_restore_service.dart#L32) · [Manifest](../lib/features/backup_restore/domain/backup_manifest.dart) · [Payload](../lib/features/backup_restore/domain/backup_payload.dart) |
| الإشعارات | `NotificationItem/NotificationType`، `LocalNotificationService`، `ReceivedPushNotificationsNotifier`، `PushNotificationAdapter/NoopPushNotificationAdapter/FirebasePushNotificationAdapter` و`FcmStatusNotifier`. [الكيان](../lib/core/notifications/notification_item.dart) · [الخدمة](../lib/core/notifications/local_notification_service.dart#L107) · [المحول](../lib/core/notifications/push_notification_adapter.dart#L28) · [الحالة](../lib/features/settings/presentation/settings_controller.dart#L27) |
| Kotlin والجسور | `MasroofiApplication` لمسح تفضيل بدء FCM الموروث. `MainActivity` لقنوات `masroofi/app_info` و`masroofi/fcm_clipboard` و`masroofi/audio_diagnostics`. [Application](../android/app/src/main/kotlin/com/masroofi/masroofi_ai/MasroofiApplication.kt#L6) · [Activity](../android/app/src/main/kotlin/com/masroofi/masroofi_ai/MainActivity.kt#L14) |

### Repositories وProviders

| عقد المستودع وتنفيذه | Provider والمصدر |
| --- | --- |
| `AccountsRepository → EventSourcedAccountsRepository` | `accountsRepositoryProvider`. [الملف](../lib/features/accounts/data/event_sourced_accounts_repository.dart#L152) |
| `TransactionsRepository → EventSourcedTransactionsRepository` | `transactionsRepositoryProvider`. [الملف](../lib/features/transactions/data/event_sourced_transactions_repository.dart#L173) |
| `CategoriesRepository → EventSourcedCategoriesRepository` | `categoriesRepositoryProvider`. [الملف](../lib/features/categories/data/category_repository.dart#L84) |
| `DebtsRepository → EventSourcedDebtsRepository` | `debtsRepositoryProvider`. [الملف](../lib/features/debts/data/debts_repository.dart#L429) |
| `BudgetsRepository → EventSourcedBudgetsRepository` | `budgetsRepositoryProvider`. [الملف](../lib/features/budgets/data/budgets_repository.dart#L82) |
| `ObligationsRepository → EventSourcedObligationsRepository` | `obligationsRepositoryProvider`. [الملف](../lib/features/obligations/data/obligations_repository.dart#L195) |
| `TemplatesRepository → EventSourcedTemplatesRepository` | `templatesRepositoryProvider`. [الملف](../lib/features/quick_entry/data/templates_repository.dart#L102) |
| `AppSettingsRepository → LocalAppSettingsRepository` | `appSettingsRepositoryProvider` مع `appDirectoriesProvider`. [التنفيذ](../lib/features/settings/data/app_settings_repository.dart#L13) · [الحقن](../lib/features/settings/presentation/settings_controller.dart#L11) |

| المجموعة | بقية Providers |
| --- | --- |
| Router والملفات والقراءة | `appRouterProvider`، `localEventStoreDirProvider`، `localEventStoreProvider`، `ledgerReadModelProvider`. [Router](../lib/app/router/app_router.dart#L27) · [Store](../lib/core/storage/local_event_store_provider.dart#L6) · [Ledger](../lib/core/ledger/ledger_read_model_provider.dart#L7) |
| الإعدادات والأمان والإصدار | `settingsControllerProvider`، `fcmStatusProvider`، `appLockControllerProvider`، `_installedVersionProvider` الخاص. [Settings](../lib/features/settings/presentation/settings_controller.dart#L22) · [Lock](../lib/core/security/app_lock_controller.dart#L47) · [Version](../lib/features/settings/presentation/installed_version_label.dart#L5) |
| خدمات الصوت | `audioRecorderServiceProvider`، `speechTranscriptionEngineProvider`، `asrModelManagerProvider`، `arabicFinancialParserProvider`، `voiceCaptureControllerProvider`، `quickRecorderProvider`. [الحقن](../lib/features/voice_capture/presentation/voice_capture_controller.dart#L167) · [Quick](../lib/features/voice_capture/presentation/quick_voice_capture.dart#L12) |
| مسودات ونسخ | `voiceDraftDirectoryProvider`، `voiceDraftsProvider`، `backupRestoreServiceProvider`. [Drafts](../lib/features/voice_capture/presentation/voice_drafts.dart#L22) · [Backup](../lib/features/backup_restore/data/backup_restore_service.dart#L20) |
| تنبيهات | `firebasePushNotificationAdapterProvider`، `pushNotificationAdapterProvider`، `receivedPushNotificationsProvider`، `localNotificationServiceProvider`، `activeNotificationsProvider`، `unreadNotificationCountProvider`. [FCM](../lib/core/notifications/push_notification_adapter.dart#L10) · [المركز](../lib/core/notifications/local_notification_service.dart#L14) |

### المسارات والرموز ومصادر QA

| المرجع | الملفات |
| --- | --- |
| Branch routes | `/`، `/transactions`، `/reports`، `/accounts`. [Shell](../lib/app/router/app_router.dart#L95) |
| Root/alias routes | `/onboarding`، `/settings`، `/voice-capture`، `/debts/:id`، و`/records` للتحويل للسجل. [الثوابت](../lib/app/router/route_names.dart#L2) · [التسجيل](../lib/app/router/app_router.dart#L53) |
| Design tokens | `AppColors` و`AppTypography` و`AppSpacing` و`AppRadius` و`AppMotion`، والربط في `AppTheme`. [Color](../lib/core/design_system/tokens/app_colors.dart) · [Typography](../lib/core/design_system/tokens/app_typography.dart) · [Spacing](../lib/core/design_system/tokens/app_spacing.dart) · [Radius](../lib/core/design_system/tokens/app_radius.dart) · [Motion](../lib/core/design_system/tokens/app_motion.dart) · [Theme](../lib/app/theme/app_theme.dart) |
| الأدوات والأدلة | `script03_score.dart` يحسب نتائج المقارنة من مدخلات الاختبار، و`script03_device_snapshot.ps1` من أدوات أدلة الجهاز السابقة. الاختبارات من `test/` والأدلة التاريخية ‏`docs/evidence/` وملفات مختارة من `build_local/`. [Score](../tool/script03_score.dart) · [Snapshot](../tool/script03_device_snapshot.ps1) · [جرد الاختبارات](#qa) |

<a id="verification"></a>

## 15. حدود الإثبات

- **هوية Git.** الإصدار ومعرّف التطبيق وSDK موثّقة من الملفات. تعذّر استخراج الفرع وCommit من نسخة المصدر المقدمة لغياب مستودع Git. بيانات Flutter SDK تخص SDK نفسه.
- **اختبارات وتكوين الجهاز.** نتائج المرور والأداء من السجلات المؤرخة. لم يُعد تشغيل الاختبارات أو بناء APK في مراجعة التوثيق، ولم تُنفذ أوامر هاتف. حالة هاتف بعينه بعد آخر سجل تاريخي غير معلومة.
- **قبول الصوت.** توجد أدلة تشغيل أوفلاين وقياس مباشر لعينة بشرية واحدة في المقارنة الأخيرة. لا تتوفر قياسات قبول شاملة عبر المتحدثين والتسجيلات الطويلة والأجهزة، أو قياس Android للبدائل في السجلات المبينة. حالة `BLOCKED_ASR_ACCURACY` مفتوحة.
- **الأداء والوصول والشبكة.** تتوفر قياسات Profile لجلسة واحدة واختبارات Widget محددة. لم يثبت تدقيق تباين وTalkBack شامل أو تفصيل أزمنة Flutter لكل شاشة أو قياس لحركة Firebase SDK في هذه المراجعة.
