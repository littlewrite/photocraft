#include <ace/xcomponent/native_interface_xcomponent.h>
#include <hilog/log.h>
#include <napi/native_api.h>
#include <string>

#include "photocraft_mobile.h"

// Defined in harmony_app_host.cpp: adds the CrossSwift host exports to this
// module. Two N-API modules named "entry" cannot both answer an import.
void RegisterHarmonyAppHostApi(napi_env env, napi_value exports);

namespace {
constexpr unsigned int kLogDomain = 0x0f00;
constexpr char kLogTag[] = "PhotoCraftEditor";
// ArkUI surface callbacks and NAPI commands share the UI/session thread.
bool attached = false;
bool sessionCreated = false;
uint64_t surfaceWidth = 0;
uint64_t surfaceHeight = 0;

void Attach(OH_NativeXComponent* component, void* window) {
    uint64_t width = 0;
    uint64_t height = 0;
    if (OH_NativeXComponent_GetXComponentSize(component, window, &width, &height) != 0 ||
        width == 0 || height == 0 || (attached && width == surfaceWidth && height == surfaceHeight)) {
        return;
    }
    attached = pc_engine_attach(window, width, height) == 0;
    surfaceWidth = width;
    surfaceHeight = height;
    OH_LOG_Print(LOG_APP, LOG_INFO, kLogDomain, kLogTag,
                 "canvas %{public}llu×%{public}llu attached=%{public}d",
                 static_cast<unsigned long long>(width), static_cast<unsigned long long>(height), attached);
    if (!attached) return;
    if (!sessionCreated) sessionCreated = pc_engine_create(1024, 768) == 0;
    if (sessionCreated) pc_engine_present();
}

void Detach(OH_NativeXComponent*, void*) {
    if (attached) pc_engine_detach();
    attached = false;
}

void DispatchTouchEvent(OH_NativeXComponent*, void*) {}

napi_value Integer(napi_env env, int32_t number) {
    napi_value value = nullptr;
    napi_create_int32(env, number, &value);
    return value;
}

napi_value Reply(napi_env env, char* json) {
    const char* text = json ? json : R"({"ok":false,"error":"Engine did not reply"})";
    napi_value value = nullptr;
    napi_create_string_utf8(env, text, NAPI_AUTO_LENGTH, &value);
    if (json) pc_engine_string_free(json);
    return value;
}

bool ReadString(napi_env env, napi_value value, std::string& text) {
    size_t length = 0;
    if (napi_get_value_string_utf8(env, value, nullptr, 0, &length) != napi_ok) return false;
    text.resize(length + 1);
    if (napi_get_value_string_utf8(env, value, text.data(), text.size(), &length) != napi_ok) return false;
    text.resize(length);
    return text.find('\0') == std::string::npos;
}

napi_value Execute(napi_env env, napi_callback_info info) {
    size_t argc = 3;
    napi_value args[3] = {};
    std::string command;
    std::string params;
    bool keepFrame = false;
    if (napi_get_cb_info(env, info, &argc, args, nullptr, nullptr) != napi_ok || argc != 3 ||
        !ReadString(env, args[0], command) || !ReadString(env, args[1], params) ||
        napi_get_value_bool(env, args[2], &keepFrame) != napi_ok) {
        return Reply(env, nullptr);
    }
    return Reply(env, keepFrame ? pc_engine_execute_preserving_frame(command.c_str(), params.c_str())
                               : pc_engine_execute(command.c_str(), params.c_str()));
}

napi_value OpenPhoto(napi_env env, napi_callback_info info) {
    size_t argc = 1;
    napi_value args[1] = {};
    int32_t fd = -1;
    if (napi_get_cb_info(env, info, &argc, args, nullptr, nullptr) != napi_ok || argc != 1 ||
        napi_get_value_int32(env, args[0], &fd) != napi_ok || fd < 0 || !sessionCreated) {
        return Integer(env, -1);
    }
    return Integer(env, pc_engine_import_fd(fd));
}

napi_value Ready(napi_env env, napi_callback_info) { return Integer(env, attached && sessionCreated ? 1 : 0); }
napi_value View(napi_env env, napi_callback_info) { return Reply(env, pc_engine_view_transform()); }
napi_value History(napi_env env, napi_callback_info) { return Reply(env, pc_engine_history()); }
napi_value Present(napi_env env, napi_callback_info) { return Integer(env, pc_engine_present()); }
napi_value Rebuild(napi_env env, napi_callback_info) {
    pc_engine_invalidate_proxy();
    const int32_t result = pc_engine_build_proxy();
    return Integer(env, result == 0 ? pc_engine_present() : result);
}
napi_value BeginPreview(napi_env env, napi_callback_info) {
    return Integer(env, pc_engine_request_adjustment_preview(1024));
}
napi_value PollPreview(napi_env env, napi_callback_info) {
    return Integer(env, pc_engine_poll_adjustment_preview());
}

napi_value Init(napi_env env, napi_value exports) {
    napi_property_descriptor methods[] = {
        {"ready", nullptr, Ready, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"execute", nullptr, Execute, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"openPhoto", nullptr, OpenPhoto, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"view", nullptr, View, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"history", nullptr, History, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"present", nullptr, Present, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"rebuild", nullptr, Rebuild, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"beginPreview", nullptr, BeginPreview, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"pollPreview", nullptr, PollPreview, nullptr, nullptr, nullptr, napi_default, nullptr},
    };
    napi_define_properties(env, exports, sizeof(methods) / sizeof(methods[0]), methods);
    RegisterHarmonyAppHostApi(env, exports);

    napi_value instance = nullptr;
    OH_NativeXComponent* component = nullptr;
    if (napi_get_named_property(env, exports, OH_NATIVE_XCOMPONENT_OBJ, &instance) == napi_ok &&
        napi_unwrap(env, instance, reinterpret_cast<void**>(&component)) == napi_ok && component) {
        static OH_NativeXComponent_Callback callbacks = {Attach, Attach, Detach, DispatchTouchEvent};
        OH_NativeXComponent_RegisterCallback(component, &callbacks);
    }
    return exports;
}
} // namespace

static napi_module module = {1, 0, nullptr, Init, "entry", nullptr, {0}};
extern "C" __attribute__((constructor)) void RegisterEntryModule() {
    napi_module_register(&module);
}
