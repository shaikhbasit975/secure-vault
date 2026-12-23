# Flutter's engine references optional Play Core classes that this app does not use.
-dontwarn com.google.android.play.core.**
-dontwarn io.flutter.embedding.engine.deferredcomponents.**

# flutter_local_notifications (stores scheduled alerts with Gson)
-keep class com.dexterous.flutterlocalnotifications.** { *; }
-keepattributes Signature
-keep class com.google.gson.reflect.TypeToken { *; }
-keep class * extends com.google.gson.reflect.TypeToken

# ML Kit text recognition references optional non-Latin recognisers
-dontwarn com.google.mlkit.vision.text.**

# Optional classes referenced by libraries (Tink, Play services, annotations):
# missing ones must not fail the release build.
-dontwarn com.google.errorprone.annotations.**
-dontwarn javax.annotation.**
-dontwarn org.checkerframework.**
-dontwarn com.google.crypto.tink.**
-dontwarn com.google.android.gms.**
-dontwarn com.google.mlkit.**
-ignorewarnings

# ---------------------------------------------------------------------------
# Google ML Kit (document scanner, text recognition) and Google Play services.
# These libraries find their own classes by name (component registrars read
# from the manifest) and parcel objects reflectively. R8 renaming/removing
# them caused NullPointerException in release builds. Keep them untouched.
# ---------------------------------------------------------------------------
-keepattributes *Annotation*,Signature,InnerClasses,EnclosingMethod,Exceptions
-keep class com.google.mlkit.** { *; }
-keep class com.google.android.gms.internal.mlkit_** { *; }
-keep class com.google.android.gms.dynamite.** { *; }
-keep class com.google.android.gms.tasks.** { *; }
-keep class com.google.android.gms.common.annotation.** { *; }
-keep class com.google.android.gms.common.api.** { *; }
-keep class com.google.android.gms.auth.** { *; }
-keep class com.google.android.datatransport.** { *; }
-keep class com.google.firebase.components.** { *; }
-keep class * implements com.google.firebase.components.ComponentRegistrar { *; }
-keep @com.google.android.gms.common.annotation.KeepName class * { *; }
-keepclassmembers class * {
    @com.google.android.gms.common.annotation.KeepName *;
}
