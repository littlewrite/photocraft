// JNI bridge between the SwiftUI demo and the Kotlin ML Kit adapter.
//
// The UI starts a platform AI job through the Rust C ABI; this bridge asks
// Kotlin to run ML Kit on the engine's RGBA snapshot; Kotlin returns the
// normalized regions through the same job store. All job calls happen on the
// Android UI thread, which is the thread that owns the Rust thread-local job
// store.
#include <jni.h>

#include <cstdint>
#include <cstddef>
#include <cstring>

extern "C" {
int64_t pc_ai_snapshot_size(uint32_t *out_width, uint32_t *out_height);
int64_t pc_ai_snapshot(uint8_t *out, size_t capacity, uint32_t *out_width, uint32_t *out_height);
char *pc_ai_job_complete(int64_t id, const char *json);
char *pc_ai_job_complete_mask(int64_t id, const char *json, uint32_t width, uint32_t height,
                             const uint8_t *data, size_t len);
char *pc_ai_job_apply_mask(int64_t id, uint64_t layer_id);
char *pc_ai_job_apply_selection(int64_t id);
char *pc_ai_job_apply_region_selection(int64_t id, uint32_t index);
char *pc_ai_job_fail(int64_t id, const char *message);
char *pc_engine_import_approval(void);
void pc_engine_string_free(char *text);
}

namespace {

JavaVM *g_vm = nullptr;
jobject g_activity = nullptr;

const char *kActivityClass = "dev/photocraft/mobile/PhotoCraftActivity";

void detach_if_needed(JavaVM *vm, bool attached) {
    if (attached) {
        vm->DetachCurrentThread();
    }
}

}  // namespace

extern "C" void pc_ai_bridge_init(JNIEnv *env, jobject activity) {
    if (env == nullptr || activity == nullptr || g_vm != nullptr) {
        return;
    }
    if (env->GetJavaVM(&g_vm) != JNI_OK) {
        g_vm = nullptr;
        return;
    }
    g_activity = env->NewGlobalRef(activity);
}

/// Call `PhotoCraftActivity.runAiJob(job, kind)` on a background-capable
/// thread. Returns 0 when the call was made.
extern "C" int32_t pc_ai_bridge_run(int64_t job, const char *kind) {
    if (g_vm == nullptr || g_activity == nullptr || kind == nullptr) {
        return -1;
    }
    JNIEnv *env = nullptr;
    bool attached = false;
    jint status = g_vm->GetEnv(reinterpret_cast<void **>(&env), JNI_VERSION_1_6);
    if (status == JNI_EDETACHED) {
        if (g_vm->AttachCurrentThread(&env, nullptr) != JNI_OK) {
            return -2;
        }
        attached = true;
    } else if (status != JNI_OK || env == nullptr) {
        return -2;
    }
    int32_t result = -3;
    jclass cls = env->FindClass(kActivityClass);
    if (cls != nullptr) {
        jmethodID method = env->GetMethodID(cls, "runAiJob", "(JLjava/lang/String;)V");
        if (method != nullptr) {
            jstring name = env->NewStringUTF(kind);
            if (name != nullptr) {
                env->CallVoidMethod(g_activity, method, static_cast<jlong>(job), name);
                env->DeleteLocalRef(name);
                result = 0;
            }
        }
        env->DeleteLocalRef(cls);
    }
    if (env->ExceptionCheck()) {
        env->ExceptionClear();
        result = -4;
    }
    detach_if_needed(g_vm, attached);
    return result;
}

/// Ask the activity to run a UI request from SwiftUI: "open" starts the SAF
/// open picker, "save" the create-document picker. Like `pc_ai_bridge_run`,
/// it resolves the current thread's JNIEnv and calls back on the main thread.
extern "C" int32_t pc_ui_bridge_request(const char *what) {
    if (g_vm == nullptr || g_activity == nullptr || what == nullptr) {
        return -1;
    }
    JNIEnv *env = nullptr;
    bool attached = false;
    jint status = g_vm->GetEnv(reinterpret_cast<void **>(&env), JNI_VERSION_1_6);
    if (status == JNI_EDETACHED) {
        if (g_vm->AttachCurrentThread(&env, nullptr) != JNI_OK) {
            return -2;
        }
        attached = true;
    } else if (status != JNI_OK || env == nullptr) {
        return -2;
    }
    int32_t result = -3;
    jclass cls = env->FindClass(kActivityClass);
    if (cls != nullptr) {
        jmethodID method = env->GetMethodID(cls, "uiRequest", "(Ljava/lang/String;)V");
        if (method != nullptr) {
            jstring value = env->NewStringUTF(what);
            if (value != nullptr) {
                env->CallVoidMethod(g_activity, method, value);
                env->DeleteLocalRef(value);
                result = 0;
            }
        }
        env->DeleteLocalRef(cls);
    }
    if (env->ExceptionCheck()) {
        env->ExceptionClear();
        result = -4;
    }
    detach_if_needed(g_vm, attached);
    return result;
}

/// Hands a rendered JPEG to the activity, which inserts it into MediaStore.
/// Returns 0 when the insert succeeded, negative when it did not.
extern "C" int32_t pc_android_publish_image(const char *path) {
    if (g_vm == nullptr || g_activity == nullptr || path == nullptr) {
        return -1;
    }
    JNIEnv *env = nullptr;
    bool attached = false;
    jint status = g_vm->GetEnv(reinterpret_cast<void **>(&env), JNI_VERSION_1_6);
    if (status == JNI_EDETACHED) {
        if (g_vm->AttachCurrentThread(&env, nullptr) != JNI_OK) {
            return -2;
        }
        attached = true;
    } else if (status != JNI_OK || env == nullptr) {
        return -2;
    }
    int32_t result = -3;
    jclass cls = env->FindClass(kActivityClass);
    if (cls != nullptr) {
        jmethodID method = env->GetMethodID(cls, "publishImage", "(Ljava/lang/String;)Z");
        if (method != nullptr) {
            jstring value = env->NewStringUTF(path);
            if (value != nullptr) {
                jboolean ok = env->CallBooleanMethod(g_activity, method, value);
                env->DeleteLocalRef(value);
                result = ok == JNI_TRUE ? 0 : -4;
            }
        }
        env->DeleteLocalRef(cls);
    }
    if (env->ExceptionCheck()) {
        env->ExceptionClear();
        result = -5;
    }
    detach_if_needed(g_vm, attached);
    return result;
}

// Plain C entry points called from Swift `@_cdecl` wrappers. Swift exports
// the Java_* symbols itself; the shim archive is linked with -exclude-libs,
// which would otherwise hide JNI entries compiled here.
extern "C" void pc_jni_ai_init(void *env, void *activity) {
    pc_ai_bridge_init(static_cast<JNIEnv *>(env), static_cast<jobject>(activity));
}

extern "C" int64_t pc_jni_ai_snapshot_info(void) {
    uint32_t width = 0;
    uint32_t height = 0;
    int64_t bytes = pc_ai_snapshot_size(&width, &height);
    if (bytes <= 0 || width == 0 || height == 0) {
        return 0;
    }
    return (static_cast<int64_t>(width) << 32) | static_cast<int64_t>(height);
}

extern "C" int32_t pc_jni_ai_snapshot_into(void *env_pointer, void *out) {
    JNIEnv *env = static_cast<JNIEnv *>(env_pointer);
    if (env == nullptr || out == nullptr) {
        return -1;
    }
    auto array = static_cast<jbyteArray>(out);
    jsize length = env->GetArrayLength(array);
    jbyte *buffer = env->GetByteArrayElements(array, nullptr);
    if (buffer == nullptr) {
        return -1;
    }
    uint32_t width = 0;
    uint32_t height = 0;
    int64_t written = pc_ai_snapshot(
        reinterpret_cast<uint8_t *>(buffer), static_cast<size_t>(length), &width, &height);
    env->ReleaseByteArrayElements(array, buffer, 0);
    if (written <= 0 || written > length) {
        return -1;
    }
    return static_cast<int32_t>(written);
}

extern "C" void pc_jni_ai_complete(void *env_pointer, int64_t job, void *json) {
    JNIEnv *env = static_cast<JNIEnv *>(env_pointer);
    if (env == nullptr || json == nullptr) {
        return;
    }
    auto text_value = static_cast<jstring>(json);
    const char *text = env->GetStringUTFChars(text_value, nullptr);
    if (text != nullptr) {
        char *reply = pc_ai_job_complete(job, text);
        env->ReleaseStringUTFChars(text_value, text);
        if (reply != nullptr) {
            pc_engine_string_free(reply);
        }
    }
}

extern "C" void pc_jni_ai_complete_mask(void *env_pointer, int64_t job, int32_t width,
                                        int32_t height, void *gray) {
    JNIEnv *env = static_cast<JNIEnv *>(env_pointer);
    if (env == nullptr || gray == nullptr) {
        return;
    }
    auto array = static_cast<jbyteArray>(gray);
    jsize length = env->GetArrayLength(array);
    jbyte *bytes = env->GetByteArrayElements(array, nullptr);
    if (bytes == nullptr) {
        return;
    }
    char *reply = pc_ai_job_complete_mask(
        job, "{\"regions\":[]}", static_cast<uint32_t>(width), static_cast<uint32_t>(height),
        reinterpret_cast<const uint8_t *>(bytes), static_cast<size_t>(length));
    env->ReleaseByteArrayElements(array, bytes, JNI_ABORT);
    if (reply != nullptr) {
        pc_engine_string_free(reply);
    }
}

/// Applies the completed mask to the active layer. Returns 0 on success.
/// Writes one IME evidential line to Android's log. The shared SwiftUI Text
/// panel has no console on Android, so this is its only durable feed.
extern "C" void pc_ime_log(const char *text) {
    if (g_vm == nullptr || g_activity == nullptr || text == nullptr) {
        return;
    }
    JNIEnv *env = nullptr;
    bool attached = false;
    jint status = g_vm->GetEnv(reinterpret_cast<void **>(&env), JNI_VERSION_1_6);
    if (status == JNI_EDETACHED) {
        if (g_vm->AttachCurrentThread(&env, nullptr) != JNI_OK) {
            return;
        }
        attached = true;
    } else if (status != JNI_OK || env == nullptr) {
        return;
    }
    jclass cls = env->FindClass(kActivityClass);
    if (cls != nullptr) {
        jmethodID method = env->GetMethodID(cls, "logIme", "(Ljava/lang/String;)V");
        if (method != nullptr) {
            jstring line = env->NewStringUTF(text);
            if (line != nullptr) {
                env->CallVoidMethod(g_activity, method, line);
                env->DeleteLocalRef(line);
            }
        }
        env->DeleteLocalRef(cls);
    }
    if (env->ExceptionCheck()) {
        env->ExceptionClear();
    }
    detach_if_needed(g_vm, attached);
}

extern "C" int32_t pc_jni_ai_apply_mask(int64_t job) {
    char *reply = pc_ai_job_apply_mask(job, 0);
    if (reply == nullptr) {
        return -1;
    }
    int32_t result = std::strstr(reply, "\"ok\":true") != nullptr ? 0 : -2;
    pc_engine_string_free(reply);
    return result;
}

extern "C" int32_t pc_jni_ai_apply_region_selection(int64_t job, int32_t index) {
    if (index < 0) {
        return -2;
    }
    char *reply = pc_ai_job_apply_region_selection(job, static_cast<uint32_t>(index));
    if (reply == nullptr) {
        return -1;
    }
    int32_t result = std::strstr(reply, "\"ok\":true") != nullptr ? 0 : -2;
    pc_engine_string_free(reply);
    return result;
}

extern "C" int32_t pc_jni_ai_apply_selection(int64_t job) {
    char *reply = pc_ai_job_apply_selection(job);
    if (reply == nullptr) {
        return -1;
    }
    int32_t result = std::strstr(reply, "\"ok\":true") != nullptr ? 0 : -2;
    pc_engine_string_free(reply);
    return result;
}

extern "C" void pc_jni_ai_fail(void *env_pointer, int64_t job, void *message) {
    JNIEnv *env = static_cast<JNIEnv *>(env_pointer);
    if (env == nullptr || message == nullptr) {
        return;
    }
    auto text_value = static_cast<jstring>(message);
    const char *text = env->GetStringUTFChars(text_value, nullptr);
    if (text != nullptr) {
        char *reply = pc_ai_job_fail(job, text);
        env->ReleaseStringUTFChars(text_value, text);
        if (reply != nullptr) {
            pc_engine_string_free(reply);
        }
    }
}
