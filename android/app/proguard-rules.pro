# Keep kotlinx.serialization generated serializers & annotations
-keepattributes *Annotation*, InnerClasses
-dontnote kotlinx.serialization.AnnotationsKt

-keepclassmembers class kotlinx.serialization.json.** {
    *** Companion;
}
-keepclasseswithmembers class kotlinx.serialization.json.** {
    kotlinx.serialization.KSerializer serializer(...);
}
-keep,includedescriptorclasses class com.timeeternal.memora.model.**$$serializer { *; }
-keepclassmembers class com.timeeternal.memora.model.** {
    *** Companion;
}
-keepclasseswithmembers class com.timeeternal.memora.model.** {
    kotlinx.serialization.KSerializer serializer(...);
}
-keep class com.timeeternal.memora.model.** { *; }

# Keep OkHttp / Coil / ML Kit
-dontwarn okhttp3.**
-dontwarn okio.**
-dontwarn javax.annotation.**
-keep class com.google.mlkit.** { *; }
-keep class com.google.android.gms.** { *; }
-dontwarn com.google.mlkit.**
-dontwarn com.google.android.gms.**
