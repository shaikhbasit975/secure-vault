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
