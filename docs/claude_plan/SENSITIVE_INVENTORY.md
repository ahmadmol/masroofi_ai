# جرد المسارات الحساسة

جرد 20 نوفمبر 2026. المسارات النسبية من جذر المشروع. الأحجام بالبايت.

| المسار | البايت |
| --- | ---: |
| `android/local.properties` | 136 |
| `android/app/google-services.json` قبل النقل إلى `src/prod` | 716 |
| `build_local/p0_asr_preserved_20261116_151529/android/local.properties` | 132 |
| `build_local/ui_regression_20261118/physical_qa/ledger_projection_totals.json` | 1165 |
| `%USERPROFILE%/.android/debug.keystore` خارج المشروع | 2618 |

يشمل `build_local/` أدلة تشغيل سابقة وصوراً ونتائج تشخيص من الهاتف. تُحفظ ضمن النطاق المحلي فقط. فحص امتدادات التسجيلات والنسخ في شجرة العمل لم يجد ملفات WAV أو M4A أو OGG أو `.masroofi_bak`. بيانات التطبيق الخاصة على الهاتف خارج نطاق هذا الجرد.

جذر المشروع `D:\FlutterProjects\masroofi_ai` والآباء مجلدات عادية خارج مسار OneDrive المكتشف. موقع اللقطة الأساسي `%LOCALAPPDATA%\MasroofiRecovery`.
