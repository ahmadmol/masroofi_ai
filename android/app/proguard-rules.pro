# ── مصروفي: قواعد R8 لبناء الإنتاج ──────────────────────────────

# Flutter embedding & deferred components (Play Core غير مستخدم).
-keep class io.flutter.** { *; }
-dontwarn com.google.android.play.core.**

# flutter_local_notifications: يسلسل الإعدادات عبر Gson وينعكس على الأنواع.
-keep class com.dexterous.** { *; }
-keep class com.google.gson.** { *; }
-keepattributes Signature, *Annotation*, EnclosingMethod, InnerClasses
-keep class * extends com.google.gson.TypeAdapter
-keep class * implements com.google.gson.TypeAdapterFactory
-keep class * implements com.google.gson.JsonSerializer
-keep class * implements com.google.gson.JsonDeserializer

# التعرف على الكلام والتسجيل الصوتي.
-keep class com.csdcorp.speech_to_text.** { *; }
-keep class com.llfbandit.record.** { *; }

# مكونات التطبيق الأصلية (الأداة، البلاطة، القناة).
-keep class com.masroofi.masroofi_ai.** { *; }

# Room opens WorkManager's generated database via its no-argument constructor.
# Keep the reflected names and constructor in R8 full mode.
-keepnames class androidx.work.impl.WorkDatabase
-keep class androidx.work.impl.WorkDatabase_Impl {
    public <init>();
}

# Firebase Messaging (قواعد المستهلك تكفي غالباً، نحتاط للتحذيرات).
-dontwarn com.google.firebase.**
