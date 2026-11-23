# Masroofi AI — Design System Document (Script 01)

## 1. Overview
نظام تصميم **مصروفي (Masroofi AI)** مبني على أسس **Material Design 3** مدعوماً بلمسات عصرية مستوحاة من **Liquid Glass** (الأسطح الزجاجية شبه الشفافة ذات الانعكاس والضبابية الخفيفة)، مع مراعاة كاملة لثقافة المستخدم السوري وتفضيلات اللغة العربية واتجاه النص (RTL).

---

## 2. Design Tokens

### 2.1 Colors (`AppColors`)
- **Primary / Emerald Accent**:
  - Light: `#0D9488` (Teal 600)
  - Dark: `#14B8A6` (Teal 500)
- **Backgrounds**:
  - Light: `#F8FAFC` (Slate 50)
  - Dark: `#0B132B` (Deep Navy / Midnight)
- **Surfaces**:
  - Light Card: `#FFFFFF` مع حدود ناعمة `#E2E8F0`
  - Dark Card: `#131D3B` مع حدود `#223154`
- **Liquid Glass**:
  - Light Surface: `rgba(255, 255, 255, 0.72)` مع حدود `rgba(255, 255, 255, 0.45)`
  - Dark Surface: `rgba(19, 29, 59, 0.70)` مع حدود `rgba(255, 255, 255, 0.12)`
- **Financial Status Colors**:
  - Income (أخضر زمردي): Light `#10B981` / Dark `#34D399`
  - Expense (أحمر مرجاني دافئ): Light `#EF4444` / Dark `#F87171`
  - Debts / Warning: `#EAB308` (Amber)

### 2.2 Typography (`AppTypography`)
- الخط الأساسي: خط **Cairo** المريح والمقروء في كافة الأحجام.
- نمط الأرقام: دعم عرض الأرقام المغربية والمشرقية بدقة واتساق، مع مراعاة ثبات ارتفاع الأسطر وعدم قص الحروف الصاعدة والهابطة في اللغة العربية.

### 2.3 Spacing & Radius
- **Spacing**: مقياس مضاعفات الـ 4 والـ 8 (s4, s8, s12, s16, s20, s24, s32, s40, s48).
- **Radius**: حواف مستديرة عصرية (r8, r12, r16, r20, r24, r28, rPill).

---

## 3. UI Components

| Component | Responsibility | Special Features |
|---|---|---|
| `GlassSurface` | أسطح زجاجية تفاعلية | تستخدم `BackdropFilter`، وتتعطل تلقائياً في نمط تقليل الحركة |
| `AppCard` | بطاقة محتوى أساسية | مبنية على `Material 3` لتجنب تعارضات Ink splashes مع هوامش وحواف متسقة |
| `AppNavigationBar` | شريط التنقل السفلي المطور | سطح زجاجي يطفو فوق المحتوى، مع زر صوت بارز في المنتصف |
| `AmountText` | عرض المبالغ المالية | يضمن ترتيب RTL الصحيح، ويلون الأرقام وفق طبيعة الحركة (دخل/مصروف/حيادي) |
| `AppBalanceCard` | بطاقة الرصيد الرئيسي | تدرج لوني هادئ يعرض صافي الأموال والعملة المختارة وحالة فارغة صادقة |
| `FinanceMetricCard` | كروت المؤشرات السريعة | تعرض ملخصات اليوم والشهر دون بيانات وهمية |
| `AppButton` | أزرار التطبيق التفاعلية | تدعم أنواع (filled, tonal, outlined, text) ومقاس نقر لا يقل عن 48dp |
| `AppEmptyState` | الحالات الفارغة الصادقة | إيضاح حالة الميزة وخارطة طريق المراحل القادمة |
| `VoiceInfoSheet` | النافذة التوضيحية للصوت | تشرح ميزة تسجيل المصاريف بالعامية السورية المجدولة للمرحلة 3 |

---

## 4. Accessibility & Responsiveness
- **اتجاه النص**: التطبيق يعمل بالكامل باتجاه اليمين لليسار (`TextDirection.rtl`).
- **تقليل الحركة (Reduced Motion)**: خيار تفاعلي في الإعدادات يعطل ضبابية الزجاج والأنيميشن تلقائياً للأجهزة الضعيفة أو حسب رغبة المستخدم.
- **تكبير الخط (Text Scaling)**: تم اختبار كافة الكروت وشريط التنقل تحت نسب تكبير 1.5x وشاشات ضيقة (360dp) مع منع أي Flex Overflow.
