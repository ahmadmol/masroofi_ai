# معمارية دفتر الأحداث المحلي (Event Sourcing Architecture) - Script 02

## 1. مبادئ التخزين المعتمدة
- **Append-Only Event Store:** تخزين محلي يعتمد حصراً على ملفات الأحداث المتتالية (`segment-000001.jsonl`).
- **لا قواعد بيانات:** لا يتم استخدام SQLite أو Drift أو Hive أو Isar أو أي محرك خارجي.
- **سلامة البيانات (Data Integrity):**
  - كل حدث يحمل `schemaVersion`, `eventId`, `sequence`, `eventType`, `occurredAtUtc`, `idempotencyKey`, `payload`, و `checksum`.
  - معالجة الانقطاع المفاجئ: عزل السطر الأخير التالف تلقائياً عند إعادة فتح المتجر.
  - منع التكرار (`Idempotency`): فحص المفاتيح الفريدة قبل الإضافة لمنع تكرار القيود عند إعادة المحاولة.
  - قفل التزامن لمنع سباق الخيوط (`Re-entrant Deadlock Prevention`).

## 2. قائمة الأحداث المعتمدة (Canonical Event Types)
- `account_created`: إنشاء حساب مالي (نقدي، محفظة، بنكي).
- `account_renamed`: إعادة تسمية الحساب.
- `account_opening_balance_set`: تعديل أو تعيين الرصيد الابتدائي.
- `account_archived`: أرشفة حساب مالي.
- `account_restored`: إلغاء أرشفة حساب مالي.
- `default_account_changed`: تغيير الحساب الافتراضي.
- `transaction_recorded`: تسجيل عملية مالية (مصروف، دخل، تحويل) مع رقم مراجعة `revision = 1`.
- `transaction_amended`: تعديل عملية مالية مع زيادة رقم المراجعة `revision + 1`.
- `transaction_voided`: إلغاء عملية مالية ناعماً (Soft Void).
- `transaction_restored`: استعادة عملية مالية ملغاة.
- `category_created`: إنشاء تصنيف مخصص.
- `category_updated`: تعديل تصنيف مخصص.
- `category_archived`: أرشفة تصنيف.
- `template_created`: إنشاء قالب سريع.
- `template_updated`: تعديل قالب سريع.
- `template_deleted`: حذف قالب سريع.

## 3. محرك الإسقاط (Ledger Projection Engine)
- دالة إسقاط رياضية نقية `LedgerProjection.project(events)` تعيد بناء الـ `LedgerReadModel` بالكامل بدقة متناهية.
- البث الحي `LocalEventStore.eventStream` يحدث الـ State فورياً عبر Riverpod `ledgerReadModelProvider`.
