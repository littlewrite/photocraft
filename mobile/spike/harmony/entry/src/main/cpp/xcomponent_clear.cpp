// Minimal HarmonyOS surface probe: an ArkTS XComponent hands its native
// window to this NAPI module, and EGL/GLES clears it to a known color.
#include <napi/native_api.h>
#include <ace/xcomponent/native_interface_xcomponent.h>
#include <hilog/log.h>
#include <EGL/egl.h>
#include <EGL/eglext.h>
#include <GLES3/gl3.h>
#include <cstring>

// The spike FFI: same C ABI as Android and iOS.
extern "C" {
int32_t pc_engine_attach(void* window, uint32_t width, uint32_t height);
int32_t pc_engine_create(uint32_t width, uint32_t height);
int32_t pc_engine_present(void);
char* pc_engine_execute(const char* id, const char* params);
void pc_engine_string_free(char* text);
}

namespace {
constexpr unsigned int kDomain = 0x0f00;
#define LOGI(...) OH_LOG_Print(LOG_APP, LOG_INFO, kDomain, "PCXComponent", __VA_ARGS__)
#define LOGE(...) OH_LOG_Print(LOG_APP, LOG_ERROR, kDomain, "PCXComponent", __VA_ARGS__)

struct Renderer {
    OH_NativeXComponent* component = nullptr;
    EGLDisplay display = EGL_NO_DISPLAY;
    EGLConfig config = nullptr;
    EGLContext context = EGL_NO_CONTEXT;
    EGLSurface surface = EGL_NO_SURFACE;
    int width = 0;
    int height = 0;

    bool InitDisplay() {
        if (display != EGL_NO_DISPLAY) return true;
        display = eglGetDisplay(EGL_DEFAULT_DISPLAY);
        EGLint major = 0, minor = 0;
        if (display == EGL_NO_DISPLAY || !eglInitialize(display, &major, &minor)) {
            LOGE("eglInitialize failed 0x%{public}x", eglGetError());
            display = EGL_NO_DISPLAY;
            return false;
        }
        const EGLint attrs[] = {
            EGL_RENDERABLE_TYPE, EGL_OPENGL_ES3_BIT,
            EGL_SURFACE_TYPE, EGL_WINDOW_BIT,
            EGL_RED_SIZE, 8, EGL_GREEN_SIZE, 8, EGL_BLUE_SIZE, 8, EGL_ALPHA_SIZE, 8,
            EGL_NONE,
        };
        EGLint count = 0;
        if (!eglChooseConfig(display, attrs, &config, 1, &count) || count < 1) {
            LOGE("eglChooseConfig failed 0x%{public}x count %{public}d", eglGetError(), count);
            return false;
        }
        const EGLint ctxAttrs[] = {EGL_CONTEXT_CLIENT_VERSION, 3, EGL_NONE};
        context = eglCreateContext(display, config, EGL_NO_CONTEXT, ctxAttrs);
        if (context == EGL_NO_CONTEXT) {
            LOGE("eglCreateContext failed 0x%{public}x", eglGetError());
            return false;
        }
        LOGI("EGL %{public}d.%{public}d ready", major, minor);
        return true;
    }

    void CreateSurface(void* window) {
        if (!InitDisplay()) return;
        if (surface != EGL_NO_SURFACE) {
            eglDestroySurface(display, surface);
            surface = EGL_NO_SURFACE;
        }
        surface = eglCreateWindowSurface(display, config, reinterpret_cast<EGLNativeWindowType>(window), nullptr);
        if (surface == EGL_NO_SURFACE) {
            LOGE("eglCreateWindowSurface failed 0x%{public}x", eglGetError());
            return;
        }
        if (!eglMakeCurrent(display, surface, surface, context)) {
            LOGE("eglMakeCurrent failed 0x%{public}x", eglGetError());
            return;
        }
        glViewport(0, 0, width, height);
        // The same #3366cc as the Android and iOS slices, so screenshots compare.
        glClearColor(51.0f / 255.0f, 102.0f / 255.0f, 204.0f / 255.0f, 1.0f);
        glClear(GL_COLOR_BUFFER_BIT);
        if (!eglSwapBuffers(display, surface)) {
            LOGE("eglSwapBuffers failed 0x%{public}x", eglGetError());
        }
        LOGI("surface %{public}dx%{public}d cleared", width, height);
    }

    void OnCreated(OH_NativeXComponent* c, void* window) {
        component = c;
        uint64_t w = 0, h = 0;
        OH_NativeXComponent_GetXComponentSize(c, window, &w, &h);
        width = static_cast<int>(w);
        height = static_cast<int>(h);
        const int32_t attached = pc_engine_attach(window, static_cast<uint32_t>(width), static_cast<uint32_t>(height));
        LOGI("pc_engine_attach -> %{public}d", attached);
        if (attached == 0) {
            const int32_t created = pc_engine_create(1024, 768);
            LOGI("pc_engine_create -> %{public}d", created);
            const int32_t presented = pc_engine_present();
            LOGI("pc_engine_present -> %{public}d", presented);
        } else {
            // Keep a visible fallback so a failed engine still proves the surface.
            CreateSurface(window);
        }
    }

    void OnChanged(OH_NativeXComponent* c, void* window) {
        uint64_t w = 0, h = 0;
        OH_NativeXComponent_GetXComponentSize(c, window, &w, &h);
        width = static_cast<int>(w);
        height = static_cast<int>(h);
        CreateSurface(window);
    }

    void OnDestroyed(OH_NativeXComponent*, void*) {
        if (display != EGL_NO_DISPLAY) {
            eglMakeCurrent(display, EGL_NO_SURFACE, EGL_NO_SURFACE, EGL_NO_CONTEXT);
            if (surface != EGL_NO_SURFACE) eglDestroySurface(display, surface);
            if (context != EGL_NO_CONTEXT) eglDestroyContext(display, context);
            eglTerminate(display);
        }
        display = EGL_NO_DISPLAY;
        surface = EGL_NO_SURFACE;
        context = EGL_NO_CONTEXT;
        config = nullptr;
        LOGI("surface destroyed");
    }
};

Renderer g_renderer;

void OnSurfaceCreated(OH_NativeXComponent* component, void* window) {
    g_renderer.OnCreated(component, window);
}
void OnSurfaceChanged(OH_NativeXComponent* component, void* window) {
    g_renderer.OnChanged(component, window);
}
void OnSurfaceDestroyed(OH_NativeXComponent* component, void* window) {
    g_renderer.OnDestroyed(component, window);
}
void DispatchTouchEvent(OH_NativeXComponent*, void*) {}

napi_value Run(napi_env env, napi_callback_info info) {
    size_t argc = 2;
    napi_value argv[2] = {nullptr, nullptr};
    napi_get_cb_info(env, info, &argc, argv, nullptr, nullptr);
    char command[128] = {0};
    char params[256] = {0};
    size_t length = 0;
    if (argc > 0) napi_get_value_string_utf8(env, argv[0], command, sizeof(command), &length);
    if (argc > 1) napi_get_value_string_utf8(env, argv[1], params, sizeof(params), &length);
    char* reply = pc_engine_execute(command, params);
    int32_t ok = 0;
    if (reply != nullptr) {
        LOGI("%{public}s -> %{public}s", command, reply);
        ok = strstr(reply, "\"ok\":true") != nullptr ? 1 : 0;
        pc_engine_string_free(reply);
    }
    const int32_t presented = pc_engine_present();
    LOGI("present after %{public}s -> %{public}d", command, presented);
    napi_value result = nullptr;
    napi_create_int32(env, ok, &result);
    return result;
}

napi_value Version(napi_env, napi_callback_info) {
    napi_value result = nullptr;
    napi_create_int32(nullptr, 1, &result);
    return result;
}

napi_value Init(napi_env env, napi_value exports) {
    napi_property_descriptor desc[] = {
        {"version", nullptr, Version, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"run", nullptr, Run, nullptr, nullptr, nullptr, napi_default, nullptr},
    };
    napi_define_properties(env, exports, sizeof(desc) / sizeof(desc[0]), desc);

    napi_value instance = nullptr;
    napi_get_named_property(env, exports, OH_NATIVE_XCOMPONENT_OBJ, &instance);
    OH_NativeXComponent* component = nullptr;
    napi_unwrap(env, instance, reinterpret_cast<void**>(&component));
    if (component == nullptr) {
        // A plain `import native from 'libentry.so'` also runs Init; only the
        // XComponent loader adds the component to the exports object.
        return exports;
    }
    // The framework keeps this pointer past Init; a stack-local struct becomes
    // garbage by the time the first vsync creates the surface.
    static OH_NativeXComponent_Callback callback = {
        OnSurfaceCreated,
        OnSurfaceChanged,
        OnSurfaceDestroyed,
        DispatchTouchEvent,
    };
    OH_NativeXComponent_RegisterCallback(component, &callback);
    LOGI("XComponent callbacks registered");
    return exports;
}
}  // namespace

NAPI_MODULE(entry, Init)
