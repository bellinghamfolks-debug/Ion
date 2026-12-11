-keepattributes *Annotation*, InnerClasses
-dontnote kotlinx.serialization.**
-keepclassmembers class com.basir.android.** { *** Companion; }
-keepclasseswithmembers class com.basir.android.** { kotlinx.serialization.KSerializer serializer(...); }
-dontwarn org.slf4j.**
# pdfbox-android: JPEG 2000 support is an optional extra; its own classes load by name.
-dontwarn com.gemalto.jp2.**
-keep class com.tom_roush.pdfbox.** { *; }
-keep class com.tom_roush.fontbox.** { *; }
