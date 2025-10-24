# Flutter ProGuard Rules

# Keep Flutter classes
-keep class io.flutter.app.** { *; }
-keep class io.flutter.plugin.**  { *; }
-keep class io.flutter.util.**  { *; }
-keep class io.flutter.view.**  { *; }
-keep class io.flutter.**  { *; }
-keep class io.flutter.plugins.**  { *; }

# Keep Pedometer plugin
-keep class com.google.android.gms.** { *; }
-dontwarn com.google.android.gms.**

# Keep Permission Handler
-keep class com.baseflow.permissionhandler.** { *; }

# Keep Foreground Task
-keep class com.pravera.flutter_foreground_task.** { *; }

# Keep WakeLock
-keep class dev.fluttercommunity.plus.wakelock.** { *; }

# Don't warn about missing classes
-dontwarn okio.**
-dontwarn javax.annotation.**

# Keep native methods
-keepclassmembers class * {
    native <methods>;
}

# Keep Parcelable classes
-keep class * implements android.os.Parcelable {
  public static final android.os.Parcelable$Creator *;
}

# Keep Google Play Core library classes
-keep class com.google.android.play.** { *; }
-dontwarn com.google.android.play.**
