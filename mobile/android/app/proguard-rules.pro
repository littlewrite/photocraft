# JNI entry points are resolved by name from native code.
-keep class dev.photocraft.mobile.** { *; }
-keep class dev.crossswiftui.android.** { *; }
-keepclasseswithmembers class * { native <methods>; }
