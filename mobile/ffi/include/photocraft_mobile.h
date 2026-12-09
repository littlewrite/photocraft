/*
 * PhotoCraft mobile engine — C ABI v1.
 *
 * One string-in / string-out command surface shared by the iOS app, the Android
 * app and (later) the HarmonyOS app. Swift and Kotlin do not link against Rust
 * types: they pass UTF-8 JSON and receive UTF-8 JSON back.
 *
 * Threading: every call except the camera and AI job calls must happen on the
 * host's UI/session thread. `pc_engine_present`, `pc_ai_job_*` and the camera
 * calls may be made from a background thread; the engine serialises them.
 *
 * Strings: every `char *` result is an owned buffer. Release it with
 * `pc_engine_string_free`; never free it with the host allocator. A NULL result
 * means the engine could not allocate, and the command failed.
 *
 * Errors: a command that cannot run returns JSON `{"ok":false,"error":"..."}`.
 * A return of `i32` is 0 on success and non-zero on failure, with the detail in
 * the log. Results stay valid until the next engine call on the same thread.
 */
#ifndef PHOTOCRAFT_MOBILE_H
#define PHOTOCRAFT_MOBILE_H

#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

/* The version `pc_engine_abi_version` must answer. Bump only with a written
 * contract change in docs/mobile/contract.md. */
#define PC_ENGINE_ABI_VERSION 2u

/* ---- Session ----------------------------------------------------------- */

/* Answers PC_ENGINE_ABI_VERSION. */
uint32_t pc_engine_abi_version(void);

/* Creates the session and its document surface at `width` x `height` points. */
int32_t pc_engine_create(uint32_t width, uint32_t height);

/* Drops the session, its document and its GPU resources. */
void pc_engine_destroy(void);

/* Runs one engine command. `id` is a dotted name ("image.crop"), `params` a
 * JSON object; the answer carries `{"ok":true,...}` and the command's result. */
char *pc_engine_execute(const char *id, const char *params);

/* Command variant that retains the last frame while the host requests a replacement. */
char *pc_engine_execute_preserving_frame(const char *id, const char *params);

/* UI thread. Start returns {"job":id} or a terminal command reply. Poll returns
 * NULL while running or a terminal reply. Free all non-NULL replies. */
uint64_t pc_engine_document_id(void);
char *pc_engine_start_transform(const char *params);
char *pc_engine_poll_transform(uint64_t job);

/* History rows, oldest first: {"ok":true,"result":{"labels":[…],"current":n}}. */
char *pc_engine_history(void);

/* Decode a file on the job worker; poll with pc_engine_poll_import. */
char *pc_engine_start_import_path(const char *path);
char *pc_engine_poll_import(uint64_t job);
int pc_engine_cancel_job(uint64_t job);

/* Drains the next queued engine event as JSON, or NULL when the queue is empty. */
char *pc_engine_poll_event(void);

/* Frees a string returned by this ABI. */
void pc_engine_string_free(char *text);

/* ---- Documents --------------------------------------------------------- */

/* Opens a `.pcraft` from a filesystem path or an open descriptor. 0 on success. */
int32_t pc_engine_open_pcraft_path(const char *path);
int32_t pc_engine_open_pcraft_fd(int32_t fd);
/* Import a PSD/PSB (or any `photocraft_io` format) and make it active. */
int32_t pc_engine_import_path(const char *path);
/// Same import after the person approved high PSD memory use.
int32_t pc_engine_import_path_approved(const char *path);
int32_t pc_engine_import_fd(int32_t fd);
/// Same descriptor import after the person approved high PSD memory use.
int32_t pc_engine_import_fd_approved(int32_t fd);
/// JSON estimate behind the last refused import: {"pending":…,"required":…}.
char *pc_engine_import_approval(void);

/* Saves the active document. 0 on success. */
int32_t pc_engine_save_pcraft_path(const char *path);
int32_t pc_engine_save_pcraft_fd(int32_t fd);

/* Save-to-bytes then load-back, for the round-trip test. Returns JSON. */
char *pc_engine_pcraft_roundtrip(void);

/* ---- Surface ----------------------------------------------------------- */

/* Publishes the frame into the platform surface. */
int32_t pc_engine_attach(void *window, uint32_t width, uint32_t height);
int32_t pc_engine_resize(uint32_t width, uint32_t height);
int32_t pc_engine_clear(float r, float g, float b);
int32_t pc_engine_present(void);
void pc_engine_detach(void);

/* Proxy path for very large documents. 0 on success. */
int32_t pc_engine_build_proxy(void);
int32_t pc_engine_invalidate_proxy(void);

/* Queues a reduced preview for a supported RGB8 document. 0 when queued. */
int32_t pc_engine_request_adjustment_preview(uint32_t long_edge);
/* Uploads a completed preview. 0 uploaded, 1 waiting, 2 canceled, negative on error. */
int32_t pc_engine_poll_adjustment_preview(void);
/* Hold-to-compare uses the opening snapshot and a temporary texture. */
int32_t pc_engine_request_compare_preview(uint32_t long_edge);
/* 0 presented, 1 waiting, 2 canceled, negative on error. */
int32_t pc_engine_poll_compare_preview(void);
/* Discards the pending or displayed comparison. Present to restore the live view. */
void pc_engine_cancel_compare_preview(void);

/* View state: zoom and pan in document pixels; transform answers the JSON the
 * crop UI needs to map a drag frame back to document coordinates. */
int32_t pc_engine_set_viewport(float zoom, float pan_x, float pan_y);
char *pc_engine_view_transform(void);
char *pc_engine_viewport(void);

/* Reads the composited frame back as RGBA8 (test and export only). */
int64_t pc_engine_render_rgba8(uint8_t *out, size_t capacity);
char *pc_engine_render_probe(void);

/* ---- Camera ------------------------------------------------------------ */

/* Opens the tethered body. Returns JSON with the device and its properties. */
char *pc_camera_open(void);
char *pc_camera_state(void);
/* Sets one property by its engine name; the answer echoes the read-back. */
char *pc_camera_set(const char *name, double value);
/* Presses the shutter once and returns the file the body published. */
char *pc_camera_capture(void);

/* ---- AI jobs ----------------------------------------------------------- */

/* Starts a platform-backend job; `kind` and `params` are JSON. Returns the id. */
int64_t pc_ai_job_start(const char *kind, const char *params);
char *pc_ai_job_poll(int64_t id);
char *pc_ai_job_cancel(int64_t id);
char *pc_ai_job_fail(int64_t id, const char *message);

/* A backend that computed a result off-thread hands it back here. */
char *pc_ai_job_complete(int64_t id, const char *json_text);
char *pc_ai_job_complete_mask(int64_t id, const char *json_text,
                              uint32_t width, uint32_t height,
                              const uint8_t *data, size_t len);
/* Applies a finished job's result to a layer. */
char *pc_ai_job_apply_mask(int64_t id, uint64_t layer_id);

/* Applies a finished job's mask as the document selection (undoable). */
char *pc_ai_job_apply_selection(int64_t id);

/// Turn one detected region (by row index) into a soft-edged selection mask
/// and apply it as the document selection.
char *pc_ai_job_apply_region_selection(int64_t id, uint32_t index);

/* The composited frame a backend may read (e.g. for a segmentation input). */
int64_t pc_ai_snapshot_size(uint32_t *out_width, uint32_t *out_height);
int64_t pc_ai_snapshot(uint8_t *out, size_t capacity,
                       uint32_t *out_width, uint32_t *out_height);

/* ---- Diagnostics ------------------------------------------------------- */

/* Deliberately faults, to prove crash symbolication end to end. */
void pc_engine_crash_probe(void);

#ifdef __cplusplus
}
#endif

#endif /* PHOTOCRAFT_MOBILE_H */
