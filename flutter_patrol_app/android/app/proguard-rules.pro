# Google ML Kit Text Recognition (Offline Korean) R8 / ProGuard rules
-keep class com.google.mlkit.** { *; }
-dontwarn com.google.mlkit.**

# Ignore optional non-bundled language scripts to prevent R8 missing class errors
-dontwarn com.google.mlkit.vision.text.chinese.**
-dontwarn com.google.mlkit.vision.text.devanagari.**
-dontwarn com.google.mlkit.vision.text.japanese.**
-dontwarn com.google.mlkit.vision.text.korean.**
-dontwarn com.google.mlkit.vision.text.latin.**
-dontwarn com.google.android.play.core.**
-dontwarn javax.annotation.**
