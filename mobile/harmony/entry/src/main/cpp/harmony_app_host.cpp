// N-API surface of the CrossSwift Harmony host, as the product app needs it.
//
// `pages/SwiftShell.ets` is the ArkTS half of CrossSwift's host template: it
// asks this module for the SwiftUI element tree and sends back input events.
// The module is the same `libentry.so` the ArkUI editor already loads, so it
// registers its exports into that module's `exports` object instead of adding
// a second N-API module with the same name.
//
// The Swift side is `Sources/PhotoCraftMobile/HarmonyHostBridge.swift`, which
// installs the renderer through `photocraftHarmonyConfigure` and lets
// `photocraftHarmonyCreate` hand it the shared root view.
//
// The two functions the shared tree calls that need the ability — a picker
// request and a photo-library save — dispatch through handlers the ability
// registers here. Returning 0 only after a handler accepted the request keeps
// a missing handler a real failure instead of a fake dialog or save.
#include <cmath>
#include <cstdint>
#include <cstdlib>
#include <cstring>
#include <memory>
#include <string>
#include <napi/native_api.h>
#include <hilog/log.h>
#include <native_drawing/drawing_font_collection.h>
#include <native_drawing/drawing_text_typography.h>
#include "ohos_runtime.h"
#include "swift_ohos_runtime.h"

namespace {
constexpr unsigned int kLogDomain = 0x0f00;
constexpr char kLogTag[] = "PhotoCraftSwift";

using Update = void (*)(void*, const char*);

// PhotoCraft's product host bridge (HarmonyHostBridge.swift).
extern "C" void photocraftHarmonyConfigure(void* context, Update update, double width,
                                           double height, double pixelsPerPoint);
extern "C" std::int64_t photocraftHarmonyCreate(const char* rootPath);
extern "C" void photocraftHarmonyResize(double width, double height);
extern "C" void photocraftHarmonyEvent(std::intptr_t id, std::int32_t event, const char* text);
extern "C" void photocraftHarmonySetColorScheme(std::int32_t isDark);
extern "C" void photocraftHarmonyUnmount();
extern "C" std::int32_t photocraftHarmonyPickedDocument(std::int32_t fd);
extern "C" std::int32_t photocraftHarmonyPickedImage(std::int32_t fd);
extern "C" std::int32_t photocraftHarmonyPickedBatch(const char* payload);
extern "C" std::int32_t photocraftHarmonyPickedPhotoLayer(const char* path);

struct AppHost {
  napi_env env = nullptr;
  napi_ref callback = nullptr;
  // Ability-level picker dispatcher. Unlike `callback` it survives page
  // unmount: the ability registers it once and the shared tree may ask for a
  // picker on any later render pass.
  napi_ref uiRequest = nullptr;
  // Ability-level save handler, same lifetime as `uiRequest`: the photo
  // library needs the ability context, and the shared tree may export from any
  // later render pass.
  napi_ref publishImage = nullptr;
} app;

// Files directory the Swift tree keeps its project library in, set once by the
// ability before the page mounts.
std::string appDataDir;
/// Density reported by ArkTS when the SwiftUI tree mounted. The XComponent
/// callback reports pixels; the Swift surface delegate works in points.
double g_pixelsPerPoint = 1.0;

// The legacy ArkUI page has no app callback and keeps the C++ engine attach
// path. The SwiftUI page has one, so its XComponent surface belongs to the
// shared CanvasController instead.
extern "C" bool HarmonyAppHostMounted() { return app.callback != nullptr; }
extern "C" double HarmonyAppHostPixelScale() { return g_pixelsPerPoint; }

void UpdateTree(void* context, const char* json) {
  auto& host = *static_cast<AppHost*>(context);
  napi_value callback, receiver, argument;
  if (napi_get_reference_value(host.env, host.callback, &callback) != napi_ok ||
      napi_get_undefined(host.env, &receiver) != napi_ok ||
      napi_create_string_utf8(host.env, json, NAPI_AUTO_LENGTH, &argument) != napi_ok) return;
  napi_call_function(host.env, receiver, callback, 1, &argument, nullptr);
}

napi_value Undefined(napi_env env) {
  napi_value result;
  return napi_get_undefined(env, &result) == napi_ok ? result : nullptr;
}

void Unmount(void*) {
  photocraftHarmonyUnmount();
  if (app.callback != nullptr) napi_delete_reference(app.env, app.callback);
  app = {};
}

bool Dimensions(napi_env env, const napi_value* args, double& width, double& height) {
  return napi_get_value_double(env, args[0], &width) == napi_ok &&
         napi_get_value_double(env, args[1], &height) == napi_ok &&
         std::isfinite(width) && std::isfinite(height) && width > 0 && height > 0;
}

bool MountArguments(napi_env env, napi_callback_info info, std::size_t expected, bool withSurface,
                    napi_value& callback, double& width, double& height, double& pixelsPerPoint) {
  napi_value args[5];
  std::size_t count = expected;
  napi_valuetype type;
  if (napi_get_cb_info(env, info, &count, args, nullptr, nullptr) != napi_ok || count != expected) {
    return false;
  }
  const napi_value* rest = withSurface ? args + 1 : args;
  return napi_typeof(env, rest[0], &type) == napi_ok && type == napi_function &&
         Dimensions(env, rest + 1, width, height) &&
         napi_get_value_double(env, rest[3], &pixelsPerPoint) == napi_ok &&
         std::isfinite(pixelsPerPoint) && pixelsPerPoint > 0 && (callback = rest[0], true);
}

std::string TextArgument(napi_env env, napi_value value) {
  std::size_t length = 0;
  if (napi_get_value_string_utf8(env, value, nullptr, 0, &length) != napi_ok) return {};
  std::string text(length + 1, '\0');
  if (napi_get_value_string_utf8(env, value, text.data(), text.size(), nullptr) != napi_ok) return {};
  text.resize(length);
  return text;
}

napi_value MountResolved(napi_env env, napi_value callback, double width, double height,
                         double pixelsPerPoint) {
  if (app.callback != nullptr) {
    napi_throw_error(env, nullptr, "The SwiftUI tree is already mounted");
    return nullptr;
  }
  if (appDataDir.empty()) {
    OH_LOG_Print(LOG_APP, LOG_ERROR, kLogDomain, kLogTag,
                 "no app data directory: call setAppDataDir before mountApp");
    return nullptr;
  }
  if (napi_create_reference(env, callback, 1, &app.callback) != napi_ok) return nullptr;
  app.env = env;
  if (napi_add_env_cleanup_hook(env, Unmount, nullptr) != napi_ok) {
    Unmount(nullptr);
    return nullptr;
  }
  g_pixelsPerPoint = pixelsPerPoint;
  photocraftHarmonyConfigure(&app, UpdateTree, width, height, pixelsPerPoint);
  const std::int64_t handle = photocraftHarmonyCreate(appDataDir.c_str());
  if (handle == 0) {
    OH_LOG_Print(LOG_APP, LOG_ERROR, kLogDomain, kLogTag,
                 "photocraftHarmonyCreate refused root '%{public}s'", appDataDir.c_str());
    return nullptr;
  }
  return Undefined(env);
}

// mountApp(callback, width, height, pixelsPerPoint)
napi_value MountApp(napi_env env, napi_callback_info info) {
  napi_value callback;
  double width, height, pixelsPerPoint;
  if (!MountArguments(env, info, 4, false, callback, width, height, pixelsPerPoint)) {
    napi_throw_type_error(env, nullptr, "Expected a tree callback, width, height and pixel density");
    return nullptr;
  }
  return MountResolved(env, callback, width, height, pixelsPerPoint);
}

// mountSurface(surfaceId, callback, width, height, pixelsPerPoint)
napi_value MountSurface(napi_env env, napi_callback_info info) {
  napi_value args[5];
  std::size_t count = 5;
  std::int32_t surfaceId = 0;
  if (napi_get_cb_info(env, info, &count, args, nullptr, nullptr) != napi_ok || count != 5 ||
      napi_get_value_int32(env, args[0], &surfaceId) != napi_ok) {
    napi_throw_type_error(env, nullptr, "Expected a surface id, tree callback and dimensions");
    return nullptr;
  }
  napi_value callback;
  double width, height, pixelsPerPoint;
  if (!MountArguments(env, info, 5, true, callback, width, height, pixelsPerPoint)) {
    napi_throw_type_error(env, nullptr, "Expected a tree callback, width, height and pixel density");
    return nullptr;
  }
  if (surfaceId == 0) return MountResolved(env, callback, width, height, pixelsPerPoint);
  // A second surface would need its own callback reference and its own renderer.
  // Until the canvas takeover lands, say so rather than render nothing.
  OH_LOG_Print(LOG_APP, LOG_WARN, kLogDomain, kLogTag,
               "surface %{public}d asked to mount; only the app surface is hosted yet",
               surfaceId);
  return Undefined(env);
}

napi_value ResizeApp(napi_env env, napi_callback_info info) {
  napi_value args[2];
  std::size_t count = 2;
  double width, height;
  if (napi_get_cb_info(env, info, &count, args, nullptr, nullptr) != napi_ok || count != 2 ||
      !Dimensions(env, args, width, height)) {
    napi_throw_type_error(env, nullptr, "Expected a positive size");
    return nullptr;
  }
  photocraftHarmonyResize(width, height);
  return Undefined(env);
}

napi_value ResizeSurface(napi_env env, napi_callback_info info) {
  napi_value args[3];
  std::size_t count = 3;
  std::int32_t surfaceId = 0;
  double width, height;
  if (napi_get_cb_info(env, info, &count, args, nullptr, nullptr) != napi_ok || count != 3 ||
      napi_get_value_int32(env, args[0], &surfaceId) != napi_ok ||
      !Dimensions(env, args + 1, width, height)) {
    napi_throw_type_error(env, nullptr, "Expected a surface id and a positive size");
    return nullptr;
  }
  if (surfaceId != 0) return Undefined(env);
  photocraftHarmonyResize(width, height);
  return Undefined(env);
}

napi_value SetColorScheme(napi_env env, napi_callback_info info) {
  napi_value argument;
  std::size_t count = 1;
  bool isDark = false;
  if (napi_get_cb_info(env, info, &count, &argument, nullptr, nullptr) != napi_ok || count != 1 ||
      napi_get_value_bool(env, argument, &isDark) != napi_ok) {
    napi_throw_type_error(env, nullptr, "Expected a boolean colour scheme");
    return nullptr;
  }
  photocraftHarmonySetColorScheme(isDark ? 1 : 0);
  return Undefined(env);
}

// appEvent(id, event, text) and surfaceEvent(surfaceId, id, event, text).
napi_value DispatchEvent(napi_env env, napi_callback_info info, bool withSurface) {
  napi_value args[4];
  std::size_t count = withSurface ? 4 : 3;
  std::int32_t surfaceId = 0, event = 0;
  std::int64_t id = 0;
  if (napi_get_cb_info(env, info, &count, args, nullptr, nullptr) != napi_ok ||
      count != (withSurface ? 4u : 3u)) {
    napi_throw_type_error(env, nullptr, "Expected a node id, an event and text");
    return nullptr;
  }
  const napi_value* rest = args;
  if (withSurface) {
    if (napi_get_value_int32(env, args[0], &surfaceId) != napi_ok) return nullptr;
    rest = args + 1;
  }
  if (napi_get_value_int64(env, rest[0], &id) != napi_ok ||
      napi_get_value_int32(env, rest[1], &event) != napi_ok) {
    napi_throw_type_error(env, nullptr, "Expected a node id and an event number");
    return nullptr;
  }
  const std::string text = TextArgument(env, rest[2]);
  if (withSurface && surfaceId != 0) return Undefined(env);
  photocraftHarmonyEvent(static_cast<std::intptr_t>(id), event, text.c_str());
  return Undefined(env);
}

napi_value AppEvent(napi_env env, napi_callback_info info) { return DispatchEvent(env, info, false); }
napi_value SurfaceEvent(napi_env env, napi_callback_info info) {
  return DispatchEvent(env, info, true);
}

napi_value UnmountApp(napi_env env, napi_callback_info) {
  if (app.callback != nullptr && app.env == env) {
    napi_remove_env_cleanup_hook(env, Unmount, nullptr);
    Unmount(nullptr);
  }
  return Undefined(env);
}

napi_value UnmountSurface(napi_env env, napi_callback_info info) {
  napi_value argument;
  std::size_t count = 1;
  std::int32_t surfaceId = 0;
  if (napi_get_cb_info(env, info, &count, &argument, nullptr, nullptr) != napi_ok || count != 1 ||
      napi_get_value_int32(env, argument, &surfaceId) != napi_ok) {
    napi_throw_type_error(env, nullptr, "Expected a surface id");
    return nullptr;
  }
  if (surfaceId == 0) return UnmountApp(env, info);
  return Undefined(env);
}

napi_value SetAppDataDir(napi_env env, napi_callback_info info) {
  napi_value argument;
  std::size_t count = 1;
  if (napi_get_cb_info(env, info, &count, &argument, nullptr, nullptr) != napi_ok || count != 1) {
    napi_throw_type_error(env, nullptr, "Expected a files directory");
    return nullptr;
  }
  appDataDir = TextArgument(env, argument);
  if (appDataDir.empty() || appDataDir.find('\0') != std::string::npos) {
    napi_throw_type_error(env, nullptr, "Expected a non-empty files directory");
    return nullptr;
  }
  OH_LOG_Print(LOG_APP, LOG_INFO, kLogDomain, kLogTag, "app data dir %{public}s",
               appDataDir.c_str());
  return Undefined(env);
}
}  // namespace

/// Text metrics for SwiftUI layout, the same contract `HarmonyBackend` asks for
/// through `@_silgen_name("harmony_measure_text")`.
extern "C" bool harmony_measure_text(const char* text, const char* family, double fontSize,
                                     int weight, double* width, double* height) {
  auto* fonts = OH_Drawing_GetFontCollectionGlobalInstance();
  std::unique_ptr<OH_Drawing_TypographyStyle, decltype(&OH_Drawing_DestroyTypographyStyle)>
      paragraph(OH_Drawing_CreateTypographyStyle(), OH_Drawing_DestroyTypographyStyle);
  std::unique_ptr<OH_Drawing_TextStyle, decltype(&OH_Drawing_DestroyTextStyle)>
      style(OH_Drawing_CreateTextStyle(), OH_Drawing_DestroyTextStyle);
  if (!fonts || !paragraph || !style) return false;
  OH_Drawing_SetTypographyTextDirection(paragraph.get(), TEXT_DIRECTION_LTR);
  OH_Drawing_SetTextStyleFontSize(style.get(), fontSize);
  OH_Drawing_SetTextStyleFontWeight(style.get(), weight);
  if (*family != '\0') OH_Drawing_SetTextStyleFontFamilies(style.get(), 1, &family);
  std::unique_ptr<OH_Drawing_TypographyCreate, decltype(&OH_Drawing_DestroyTypographyHandler)>
      builder(OH_Drawing_CreateTypographyHandler(paragraph.get(), fonts),
              OH_Drawing_DestroyTypographyHandler);
  if (!builder) return false;
  OH_Drawing_TypographyHandlerPushTextStyle(builder.get(), style.get());
  OH_Drawing_TypographyHandlerAddText(builder.get(), *text == '\0' ? " " : text);
  OH_Drawing_TypographyHandlerPopTextStyle(builder.get());
  std::unique_ptr<OH_Drawing_Typography, decltype(&OH_Drawing_DestroyTypography)>
      layout(OH_Drawing_CreateTypography(builder.get()), OH_Drawing_DestroyTypography);
  if (!layout) return false;
  OH_Drawing_TypographyLayout(layout.get(), INFINITY);
  *width = *text == '\0' ? 0 : std::ceil(OH_Drawing_TypographyGetLongestLine(layout.get()));
  *height = std::ceil(OH_Drawing_TypographyGetHeight(layout.get()));
  return std::isfinite(*width) && std::isfinite(*height) && *height > 0;
}

/// Harmony counterpart of Android's `pc_ui_bridge_request`: the shared UI asks
/// the host to run a picker. The ability registers a dispatcher (see
/// `RegisterUiRequest`) which returns true only for requests it actually
/// handles; everything else still reports failure instead of pretending a
/// dialog opened. Swift's main queue runs on this N-API loop, so calling into
/// ArkTS here is the same thread the tree updates arrive on.
extern "C" std::int32_t pc_ui_bridge_request(const char* what) {
  if (what == nullptr || app.env == nullptr || app.uiRequest == nullptr) {
    OH_LOG_Print(LOG_APP, LOG_WARN, kLogDomain, kLogTag,
                 "host request '%{public}s' has no Harmony picker handler",
                 what != nullptr ? what : "");
    return -1;
  }
  napi_value handler, receiver, argument, result;
  if (napi_get_reference_value(app.env, app.uiRequest, &handler) != napi_ok ||
      napi_get_undefined(app.env, &receiver) != napi_ok ||
      napi_create_string_utf8(app.env, what, NAPI_AUTO_LENGTH, &argument) != napi_ok ||
      napi_call_function(app.env, receiver, handler, 1, &argument, &result) != napi_ok) {
    bool pending = false;
    if (napi_is_exception_pending(app.env, &pending) == napi_ok && pending) {
      napi_value ignored;
      napi_get_and_clear_last_exception(app.env, &ignored);
    }
    OH_LOG_Print(LOG_APP, LOG_WARN, kLogDomain, kLogTag,
                 "host request '%{public}s' could not be dispatched", what);
    return -1;
  }
  bool accepted = false;
  napi_get_value_bool(app.env, result, &accepted);
  if (!accepted) {
    OH_LOG_Print(LOG_APP, LOG_WARN, kLogDomain, kLogTag,
                 "host request '%{public}s' is not supported by the Harmony host", what);
    return -1;
  }
  OH_LOG_Print(LOG_APP, LOG_INFO, kLogDomain, kLogTag,
               "host request '%{public}s' dispatched to the Harmony picker", what);
  return 0;
}

/// Harmony counterpart of Android's `pc_android_publish_image`: hand a finished
/// render to the ability, which asks the photo library to save it. The handler
/// returns true once it accepts the path; the save itself is asynchronous in
/// ArkTS because the media library dialog is.
extern "C" std::int32_t pc_android_publish_image(const char* path) {
  if (path == nullptr || app.env == nullptr || app.publishImage == nullptr) {
    OH_LOG_Print(LOG_APP, LOG_WARN, kLogDomain, kLogTag,
                 "publishing '%{public}s' has no Harmony photo-library handler",
                 path != nullptr ? path : "");
    return -1;
  }
  napi_value handler, receiver, argument, result;
  if (napi_get_reference_value(app.env, app.publishImage, &handler) != napi_ok ||
      napi_get_undefined(app.env, &receiver) != napi_ok ||
      napi_create_string_utf8(app.env, path, NAPI_AUTO_LENGTH, &argument) != napi_ok ||
      napi_call_function(app.env, receiver, handler, 1, &argument, &result) != napi_ok) {
    bool pending = false;
    if (napi_is_exception_pending(app.env, &pending) == napi_ok && pending) {
      napi_value ignored;
      napi_get_and_clear_last_exception(app.env, &ignored);
    }
    OH_LOG_Print(LOG_APP, LOG_WARN, kLogDomain, kLogTag,
                 "publishing '%{public}s' could not be dispatched", path);
    return -1;
  }
  bool accepted = false;
  napi_get_value_bool(app.env, result, &accepted);
  if (!accepted) {
    OH_LOG_Print(LOG_APP, LOG_WARN, kLogDomain, kLogTag,
                 "the Harmony host did not accept '%{public}s'", path);
    return -1;
  }
  OH_LOG_Print(LOG_APP, LOG_INFO, kLogDomain, kLogTag,
               "publishing '%{public}s' to the Harmony photo library", path);
  // The media library dialog is asynchronous, so the save has only been
  // handed to the system at this point; -2 keeps the shared UI from claiming
  // the photo is already in the library.
  return -2;
}

// The Swift runtime on Harmony runs its main queue on the N-API uv loop, and
// `DispatchQueue.main.async` — every render after the first is scheduled there
// — only pumps once the ability context is attached. Without it the first tree
// arrives (mount renders synchronously) and every later state change is lost:
// taps run their actions and nothing repaints. The runtime probe attached the
// context from its ability; the product must do the same.
napi_value SetAbilityContext(napi_env env, napi_callback_info info, bool attach) {
  napi_value context, result;
  size_t count = 1;
  if (napi_get_cb_info(env, info, &count, &context, nullptr, nullptr) != napi_ok || count != 1) {
    napi_throw_type_error(env, nullptr, "Expected the owning UIAbility context");
    return nullptr;
  }
  const bool ok = attach ? nativeapi::ohos::AttachContext(env, context)
                         : nativeapi::ohos::DetachContext(env, context);
  if (!ok) {
    OH_LOG_Print(LOG_APP, LOG_ERROR, kLogDomain, kLogTag,
                 "could not %{public}s the ability context", attach ? "attach" : "detach");
  }
  return napi_get_boolean(env, ok, &result) == napi_ok ? result : nullptr;
}

napi_value AttachNativeAPI(napi_env env, napi_callback_info info) {
  return SetAbilityContext(env, info, true);
}

napi_value DetachNativeAPI(napi_env env, napi_callback_info info) {
  return SetAbilityContext(env, info, false);
}

/// The ability registers one picker dispatcher for the lifetime of the
/// process. It returns a boolean so an unhandled request names stays a real
/// failure on the Swift side instead of a fake success.
napi_value RegisterUiRequest(napi_env env, napi_callback_info info) {
  napi_value args[1], result;
  std::size_t count = 1;
  napi_valuetype type;
  if (napi_get_cb_info(env, info, &count, args, nullptr, nullptr) != napi_ok ||
      count != 1 || napi_typeof(env, args[0], &type) != napi_ok || type != napi_function) {
    napi_throw_type_error(env, nullptr, "Expected a picker request handler");
    return nullptr;
  }
  if (app.uiRequest != nullptr && app.env != nullptr) {
    napi_delete_reference(app.env, app.uiRequest);
    app.uiRequest = nullptr;
  }
  app.env = env;
  if (napi_create_reference(env, args[0], 1, &app.uiRequest) != napi_ok) {
    napi_throw_error(env, nullptr, "Could not retain the picker request handler");
    return nullptr;
  }
  return napi_get_boolean(env, true, &result) == napi_ok ? result : nullptr;
}

/// The ability registers the photo-library saver for the lifetime of the
/// process, like the picker dispatcher. A false return keeps the export a real
/// failure on the Swift side instead of claiming a save that never started.
napi_value RegisterPublishImage(napi_env env, napi_callback_info info) {
  napi_value args[1], result;
  std::size_t count = 1;
  napi_valuetype type;
  if (napi_get_cb_info(env, info, &count, args, nullptr, nullptr) != napi_ok ||
      count != 1 || napi_typeof(env, args[0], &type) != napi_ok || type != napi_function) {
    napi_throw_type_error(env, nullptr, "Expected a photo-library save handler");
    return nullptr;
  }
  if (app.publishImage != nullptr && app.env != nullptr) {
    napi_delete_reference(app.env, app.publishImage);
    app.publishImage = nullptr;
  }
  app.env = env;
  if (napi_create_reference(env, args[0], 1, &app.publishImage) != napi_ok) {
    napi_throw_error(env, nullptr, "Could not retain the photo-library save handler");
    return nullptr;
  }
  return napi_get_boolean(env, true, &result) == napi_ok ? result : nullptr;
}

/// ArkUI opens a URI and hands the engine a borrowed fd; the engine duplicates
/// it, so ArkUI closes its own copy as soon as this returns.
napi_value PickedDocumentFd(napi_env env, napi_callback_info info) {
  napi_value args[1], result;
  std::size_t count = 1;
  std::int32_t fd = -1;
  if (napi_get_cb_info(env, info, &count, args, nullptr, nullptr) != napi_ok ||
      count != 1 || napi_get_value_int32(env, args[0], &fd) != napi_ok || fd < 0) {
    napi_throw_type_error(env, nullptr, "Expected a readable file descriptor");
    return nullptr;
  }
  return napi_create_int32(env, photocraftHarmonyPickedDocument(fd), &result) == napi_ok
             ? result : nullptr;
}

napi_value PickedImageFd(napi_env env, napi_callback_info info) {
  napi_value args[1], result;
  std::size_t count = 1;
  std::int32_t fd = -1;
  if (napi_get_cb_info(env, info, &count, args, nullptr, nullptr) != napi_ok ||
      count != 1 || napi_get_value_int32(env, args[0], &fd) != napi_ok || fd < 0) {
    napi_throw_type_error(env, nullptr, "Expected a readable file descriptor");
    return nullptr;
  }
  return napi_create_int32(env, photocraftHarmonyPickedImage(fd), &result) == napi_ok
             ? result : nullptr;
}

/// Multi-select results arrive as a JSON array of app-owned paths, matching
/// the shape the Android host already hands to the shared library/batch code.
napi_value PickedBatch(napi_env env, napi_callback_info info) {
  napi_value args[1], result;
  std::size_t count = 1;
  if (napi_get_cb_info(env, info, &count, args, nullptr, nullptr) != napi_ok || count != 1) {
    napi_throw_type_error(env, nullptr, "Expected the picked photo list");
    return nullptr;
  }
  const std::string payload = TextArgument(env, args[0]);
  return napi_create_int32(env, photocraftHarmonyPickedBatch(payload.c_str()), &result) == napi_ok
             ? result : nullptr;
}

napi_value PickedPhotoLayer(napi_env env, napi_callback_info info) {
  napi_value args[1], result;
  std::size_t count = 1;
  if (napi_get_cb_info(env, info, &count, args, nullptr, nullptr) != napi_ok || count != 1) {
    napi_throw_type_error(env, nullptr, "Expected an app-owned photo path");
    return nullptr;
  }
  const std::string path = TextArgument(env, args[0]);
  return napi_create_int32(env, photocraftHarmonyPickedPhotoLayer(path.c_str()), &result) == napi_ok
             ? result : nullptr;
}

/// Called from the module init in editor_surface.cpp: adds the SwiftUI host
/// functions to the same `libentry.so` exports the editor page imports.
void RegisterHarmonyAppHostApi(napi_env env, napi_value exports) {
  // A failed init must not take the ArkUI editor down with it; the host then
  // reports itself unavailable instead of rendering a tree that never updates.
  if (!nativeapi::ohos::Initialize(env) || !nativeapi::swift_ohos::Initialize(env)) {
    OH_LOG_Print(LOG_APP, LOG_ERROR, kLogDomain, kLogTag,
                 "cannot initialize the NativeAPI / Swift runtime on the UI thread");
  }
  napi_property_descriptor methods[] = {
      {"attachNativeAPI", nullptr, AttachNativeAPI, nullptr, nullptr, nullptr, napi_default, nullptr},
      {"detachNativeAPI", nullptr, DetachNativeAPI, nullptr, nullptr, nullptr, napi_default, nullptr},
      {"mountApp", nullptr, MountApp, nullptr, nullptr, nullptr, napi_default, nullptr},
      {"mountSurface", nullptr, MountSurface, nullptr, nullptr, nullptr, napi_default, nullptr},
      {"resizeApp", nullptr, ResizeApp, nullptr, nullptr, nullptr, napi_default, nullptr},
      {"resizeSurface", nullptr, ResizeSurface, nullptr, nullptr, nullptr, napi_default, nullptr},
      {"setColorScheme", nullptr, SetColorScheme, nullptr, nullptr, nullptr, napi_default, nullptr},
      {"appEvent", nullptr, AppEvent, nullptr, nullptr, nullptr, napi_default, nullptr},
      {"surfaceEvent", nullptr, SurfaceEvent, nullptr, nullptr, nullptr, napi_default, nullptr},
      {"unmountApp", nullptr, UnmountApp, nullptr, nullptr, nullptr, napi_default, nullptr},
      {"unmountSurface", nullptr, UnmountSurface, nullptr, nullptr, nullptr, napi_default, nullptr},
      {"setAppDataDir", nullptr, SetAppDataDir, nullptr, nullptr, nullptr, napi_default, nullptr},
      {"registerUiRequest", nullptr, RegisterUiRequest, nullptr, nullptr, nullptr, napi_default, nullptr},
      {"registerPublishImage", nullptr, RegisterPublishImage, nullptr, nullptr, nullptr, napi_default, nullptr},
      {"pickedDocumentFd", nullptr, PickedDocumentFd, nullptr, nullptr, nullptr, napi_default, nullptr},
      {"pickedImageFd", nullptr, PickedImageFd, nullptr, nullptr, nullptr, napi_default, nullptr},
      {"pickedBatch", nullptr, PickedBatch, nullptr, nullptr, nullptr, napi_default, nullptr},
      {"pickedPhotoLayer", nullptr, PickedPhotoLayer, nullptr, nullptr, nullptr, napi_default, nullptr},
  };
  napi_define_properties(env, exports, sizeof(methods) / sizeof(methods[0]), methods);
}
