// libswiftCore.a in the Swift 6.4.2 Android SDK references
// std::__ndk1::__hash_memory, but no released NDK libc++_shared exports it.
// CrossSwift's SwiftUIRuntime now defines it for Android
// (AndroidLibCxxCompat.swift), so this file must not define it too: two
// definitions are a duplicate-symbol link failure, not a fallback chain.
// Everything below is the JNI half this archive still owns.

// JNI helpers for the platform-service bridge. Kotlin passes a jstring path to
// Swift; the Swift UI cannot call JNIEnv's function table directly, so these
// two C functions do the GetStringUTFChars pair.
#include <jni.h>
extern "C" const char* photocraft_jstring_utf8(JNIEnv* env, jstring value) {
  if (!value) return nullptr;
  return env->GetStringUTFChars(value, nullptr);
}
extern "C" void* photocraft_jstring_new(JNIEnv* env, const char* text) {
    return text ? env->NewStringUTF(text) : nullptr;
}

extern "C" void photocraft_jstring_release(JNIEnv* env, jstring value, const char* chars) {
  if (value && chars) env->ReleaseStringUTFChars(value, chars);
}
