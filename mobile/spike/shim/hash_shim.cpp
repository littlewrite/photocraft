// libswiftCore.a in the Swift 6.4.2 Android SDK references
// std::__ndk1::__hash_memory, but no released NDK libc++_shared exports it.
// The function is the same cityhash helper libc++ uses for strings, so define
// it here and link it into the Swift library. Remove once the NDK ships a
// libc++ that exports this symbol.
#include <cstddef>
#include <__functional/hash.h>

namespace std {
inline namespace __ndk1 {
size_t __hash_memory(const void* data, size_t size) noexcept {
  return __murmur2_or_cityhash<size_t>()(data, size);
}
} // namespace __ndk1
} // namespace std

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
