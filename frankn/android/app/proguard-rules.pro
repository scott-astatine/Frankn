# Flutter
-keep class io.flutter.app.** { *; }
-keep class io.flutter.plugin.**  { *; }
-keep class io.flutter.util.**  { *; }
-keep class io.flutter.view.**  { *; }
-keep class io.flutter.**  { *; }
-keep class io.flutter.plugins.**  { *; }

# WebRTC
-keep class org.webrtc.** { *; }
-keep class com.cloudwebrtc.webrtc.** { *; }
-keep class org.jni_zero.** { *; }

# Flutter Foreground Task
-keep class com.pravera.flutter_foreground_task.** { *; }
-keep class com.pravera.flutter_foreground_task.models.** { *; }
-keep class com.pravera.flutter_foreground_task.services.** { *; }

# Awesome Notifications
-keep class me.carda.awesome_notifications.** { *; }
-keep class me.carda.awesome_notifications.core.** { *; }

# JNI & Callbacks
-keepclasseswithmembernames class * {
    native <methods>;
}
-keepclassmembers class * {
    @androidx.annotation.Keep *;
}
-keepnames class * implements java.io.Serializable

# ML Kit & Mobile Scanner (fix R8 stripping ComponentRegistrar constructors)
-keep class com.google.mlkit.** { *; }
-keep class * implements com.google.firebase.components.ComponentRegistrar {
    public <init>();
    *;
}
-keep class com.google.android.libraries.barhopper.** { *; }
-keep class com.google.photos.** { *; }
-keep class dev.steenbakker.mobile_scanner.** { *; }

# Ignore missing Google Play core libraries
-dontwarn com.google.android.play.core.**
-dontwarn io.flutter.embedding.engine.deferredcomponents.**