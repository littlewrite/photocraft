//! C ABI over the real PhotoCraft engine for the mobile hosts.
//!
//! It proves that Swift can create a session, run a real command and read a JSON
//! result through the same boundary the production `photocraft-ffi` will use.
//! Sessions are thread-local: every call must come from the UI thread, which is
//! the production rule too (one engine thread, commands queued).

mod adjustment_preview;
mod batch;

use std::cell::RefCell;
use std::collections::VecDeque;
use std::ffi::{c_char, CStr, CString};
use std::panic::{catch_unwind, AssertUnwindSafe};
use std::sync::{mpsc, Arc, Mutex};

use serde_json::{json, Value};

thread_local! {
    static SESSION: RefCell<Option<photocraft_engine::Session>> = const { RefCell::new(None) };
}

/// The estimate behind the last refused import, kept until the next import
/// clears it. The hosts show this in the high-memory approval dialog instead
/// of parsing the error text.
#[derive(Clone, Copy)]
struct ImportApproval {
    required: u64,
    soft_limit: u64,
    hard_limit: u64,
}

thread_local! {
    static IMPORT_APPROVAL: RefCell<Option<ImportApproval>> = const { RefCell::new(None) };
}

#[cfg(target_os = "android")]
fn log_line(message: &str) {
    use std::sync::Once;
    static ONCE: Once = Once::new();
    ONCE.call_once(|| {
        android_logger::init_once(android_logger::Config::default().with_max_level(log::LevelFilter::Info).with_tag("PhotoCraftEngine"));
    });
    log::info!("{message}");
}

#[cfg(not(target_os = "android"))]
fn log_line(message: &str) {
    eprintln!("{message}");
}

// The Android system trace puts Rust work on the same timeline as input and frames.
struct TraceSection;

impl TraceSection {
    fn new(_name: &CStr) -> Self {
        #[cfg(target_os = "android")]
        // SAFETY: the name is NUL-terminated and both calls run on the same thread.
        unsafe {
            ATrace_beginSection(_name.as_ptr())
        };
        Self
    }
}

impl Drop for TraceSection {
    fn drop(&mut self) {
        #[cfg(target_os = "android")]
        // SAFETY: this closes the section begun by this guard on the same thread.
        unsafe {
            ATrace_endSection()
        };
    }
}

#[cfg(target_os = "android")]
#[link(name = "android")]
extern "C" {
    fn ATrace_beginSection(name: *const c_char);
    fn ATrace_endSection();
}

// Leave headroom for the renderer, current operation, runtime and system.
#[cfg(target_os = "android")]
const ANDROID_DOCUMENT_BUDGET_MIB: u32 = 320;

fn respond(value: Value) -> *mut c_char {
    let text = value.to_string();
    match CString::new(text) {
        Ok(text) => text.into_raw(),
        Err(_) => CString::new("{\"ok\":false,\"error\":\"nul byte\"}").map(CString::into_raw).unwrap_or(std::ptr::null_mut()),
    }
}

#[no_mangle]
pub extern "C" fn pc_engine_abi_version() -> u32 {
    2
}

/// Graphics backend behind the attached surface: 1 Vulkan, 2 GL, 3 Metal,
/// 4 other, 0 not attached. A host that can resize a surface in place should
/// do that instead of rebuilding the device and losing the navigation proxy.
#[no_mangle]
pub extern "C" fn pc_engine_backend() -> u32 {
    RENDER.with(|slot| match slot.borrow().as_ref() {
        Some(state) => match state.backend {
            wgpu::Backend::Vulkan => 1,
            wgpu::Backend::Gl => 2,
            wgpu::Backend::Metal => 3,
            _ => 4,
        },
        None => 0,
    })
}

/// Create a session and a document. Returns 0 on success.
#[no_mangle]
pub extern "C" fn pc_engine_create(width: u32, height: u32) -> i32 {
    catch_unwind(AssertUnwindSafe(|| {
        let started = std::time::Instant::now();
        SESSION.with(|slot| {
            let mut slot = slot.borrow_mut();
            let mut session = photocraft_engine::Session::new();
            #[cfg(target_os = "android")]
            session.edit_prefs(|prefs| {
                prefs.performance.memory_usage_percent = None;
                prefs.performance.memory_usage_mb = ANDROID_DOCUMENT_BUDGET_MIB;
                // The desktop scratch configuration bypasses History's byte cap.
                // Keep the mobile undo working set bounded without disk paging.
                prefs.scratch_disks.disks.clear();
            });
            let new_started = std::time::Instant::now();
            match session.execute("file.new", json!({"width": width, "height": height, "background": "#3366cc"})) {
                Ok(result) => {
                    *slot = Some(session);
                    invalidate_render_proxy();
                    log_line(&format!(
                        "file.new ok: {} (session {} ms, file.new {} ms)",
                        summarize(&result),
                        new_started.duration_since(started).as_millis(),
                        new_started.elapsed().as_millis()
                    ));
                    0
                }
                Err(error) => {
                    log_line(&format!("file.new failed: {error}"));
                    -3
                }
            }
        })
    }))
    .unwrap_or(-5)
}

/// Run a command by id with a JSON params string. Returns a heap string:
/// `{"ok":true,"result":...}` or `{"ok":false,"error":"..."}`. Free it with
/// `pc_engine_string_free`.
#[no_mangle]
pub extern "C" fn pc_engine_execute(id: *const c_char, params: *const c_char) -> *mut c_char {
    execute(id, params, false)
}

/// Keep the last displayed image while the host queues a replacement preview.
#[no_mangle]
pub extern "C" fn pc_engine_execute_preserving_frame(id: *const c_char, params: *const c_char) -> *mut c_char {
    execute(id, params, true)
}

/// Document identity for editor actions queued while a transform is running.
#[no_mangle]
pub extern "C" fn pc_engine_document_id() -> u64 {
    active_doc().map_or(0, |doc| doc.id.0)
}

/// History panel rows, oldest first: the undo and current labels, then the
/// redo labels, and the index of the current row. The UI returns to a row with
/// the `history.selectState` command.
#[no_mangle]
pub extern "C" fn pc_engine_history() -> *mut c_char {
    let outcome = catch_unwind(AssertUnwindSafe(|| -> Result<Value, String> {
        SESSION.with(|slot| {
            let slot = slot.borrow();
            let session = slot.as_ref().ok_or("engine not created")?;
            let state = session.active().ok_or("no document")?;
            let mut labels = state.history.entries();
            labels.extend(state.history.redo_labels().map(str::to_string));
            Ok(json!({ "labels": labels, "current": state.history.past_len() }))
        })
    }));
    match outcome {
        Ok(Ok(value)) => respond(json!({ "ok": true, "result": value })),
        Ok(Err(error)) => respond(json!({ "ok": false, "error": error })),
        Err(_) => respond(json!({ "ok": false, "error": "engine panicked" })),
    }
}

/// Start one transform on the session thread. Only the engine's immutable snapshot
/// crosses to the job thread. The caller polls and applies it before starting another.
#[no_mangle]
pub extern "C" fn pc_engine_start_transform(params: *const c_char) -> *mut c_char {
    let started = std::time::Instant::now();
    let outcome = catch_unwind(AssertUnwindSafe(|| -> Result<Value, String> {
        if params.is_null() {
            return Err("missing transform parameters".into());
        }
        // SAFETY: the caller supplies a NUL-terminated string for the duration of this call.
        let params = serde_json::from_slice(unsafe { CStr::from_ptr(params) }.to_bytes()).map_err(|e| e.to_string())?;
        SESSION.with(|slot| {
            let mut slot = slot.borrow_mut();
            let session = slot.as_mut().ok_or("engine not created")?;
            match session.start("edit.transform", params).map_err(|e| e.to_string())? {
                photocraft_engine::jobs::Started::Job(id) => Ok(json!({"job":id.0})),
                photocraft_engine::jobs::Started::Done(value) => Ok(json!({"ok":true,"result":value})),
            }
        })
    }));
    log_line(&format!("edit.transform dispatch in {} ms", started.elapsed().as_millis()));
    transform_reply(outcome)
}

/// NULL while computing. A terminal reply carries the actual command result or error.
#[no_mangle]
pub extern "C" fn pc_engine_poll_transform(id: u64) -> *mut c_char {
    let outcome = catch_unwind(AssertUnwindSafe(|| -> Result<Value, String> {
        SESSION.with(|slot| {
            let mut slot = slot.borrow_mut();
            let session = slot.as_mut().ok_or("engine not created")?;
            let id = photocraft_engine::jobs::JobId(id);
            let job_document = session.job(id).and_then(|job| job.document);
            let started = std::time::Instant::now();
            session.poll_jobs();
            if session.job(id).is_some() {
                return Ok(Value::Null);
            }
            // The job has left the running set. wait_job reads its recorded outcome.
            let result = session.wait_job(id).map_err(|e| e.to_string())?;
            if job_document.is_some_and(|doc| session.active().is_some_and(|active| active.doc.id == doc)) {
                RENDER.with(|slot| {
                    if let Some(state) = slot.borrow_mut().as_mut() {
                        state.invalidate_proxy();
                    }
                });
            }
            log_line(&format!("edit.transform applied job {} in {} ms", id.0, started.elapsed().as_millis()));
            Ok(json!({"ok":true,"result":result}))
        })
    }));
    if matches!(&outcome, Ok(Ok(Value::Null))) { std::ptr::null_mut() } else { transform_reply(outcome) }
}

fn transform_reply(outcome: std::thread::Result<Result<Value, String>>) -> *mut c_char {
    match outcome {
        Ok(Ok(value)) => respond(value),
        Ok(Err(error)) => respond(json!({"ok":false,"error":error})),
        Err(_) => respond(json!({"ok":false,"error":"engine panicked"})),
    }
}

/// Start decoding a file on the engine's job worker. Only the path crosses to
/// the worker; the caller polls and the finished document is added to the
/// session on this thread before the next open starts.
#[no_mangle]
pub extern "C" fn pc_engine_start_import_path(path: *const c_char) -> *mut c_char {
    let started = std::time::Instant::now();
    let outcome = catch_unwind(AssertUnwindSafe(|| -> Result<Value, String> {
        if path.is_null() {
            return Err("missing path".into());
        }
        // SAFETY: the caller supplies a NUL-terminated string for the duration of this call.
        let path = unsafe { CStr::from_ptr(path) }.to_str().map_err(|_| "path is not UTF-8")?.to_owned();
        SESSION.with(|slot| {
            let mut slot = slot.borrow_mut();
            let session = slot.as_mut().ok_or("engine not created")?;
            let source = photocraft_engine::jobs::OpenSource::Path(path.clone());
            match session.start_open(&path, source).map_err(|e| e.to_string())? {
                photocraft_engine::jobs::Started::Job(id) => Ok(json!({"job": id.0})),
                photocraft_engine::jobs::Started::Done(value) => Ok(json!({"ok": true, "result": value})),
            }
        })
    }));
    log_line(&format!("import dispatch in {} ms", started.elapsed().as_millis()));
    transform_reply(outcome)
}

/// NULL while decoding. A terminal reply carries the open result or an error.
/// The document is installed (and the navigation proxy dropped) before this
/// returns a terminal reply.
#[no_mangle]
pub extern "C" fn pc_engine_poll_import(id: u64) -> *mut c_char {
    let outcome = catch_unwind(AssertUnwindSafe(|| -> Result<Value, String> {
        SESSION.with(|slot| {
            let mut slot = slot.borrow_mut();
            let session = slot.as_mut().ok_or("engine not created")?;
            let id = photocraft_engine::jobs::JobId(id);
            session.poll_jobs();
            if session.job(id).is_some() {
                return Ok(Value::Null);
            }
            let result = session.wait_job(id).map_err(|e| e.to_string())?;
            if result.get("document").is_some() {
                invalidate_render_proxy();
            }
            log_line(&format!(
                "import applied job {}: {}",
                id.0,
                summarize(&result)
            ));
            // The mobile editor has no confirmation sheet for a held open
            // (damaged PSD or a color-profile question); say that instead of
            // pretending the document is ready.
            if result.get("held").is_some() || result.get("pendingPreflight").is_some() {
                return Err("this file needs a confirmation the mobile editor does not show".into());
            }
            Ok(json!({"ok": true, "result": result}))
        })
    }));
    if matches!(&outcome, Ok(Ok(Value::Null))) { std::ptr::null_mut() } else { transform_reply(outcome) }
}

/// Ask a job started through this ABI to stop. Returns whether it was running.
#[no_mangle]
pub extern "C" fn pc_engine_cancel_job(id: u64) -> i32 {
    i32::from(catch_unwind(AssertUnwindSafe(|| {
        SESSION.with(|slot| {
            let mut slot = slot.borrow_mut();
            let Some(session) = slot.as_mut() else { return false };
            session.cancel_job(photocraft_engine::jobs::JobId(id))
        })
    }))
    .unwrap_or(false))
}

fn execute(id: *const c_char, params: *const c_char, keep_frame: bool) -> *mut c_char {
    if id.is_null() {
        return respond(json!({"ok": false, "error": "null command id"}));
    }
    let id = match unsafe { CStr::from_ptr(id) }.to_str() {
        Ok(id) => id.to_owned(),
        Err(_) => return respond(json!({"ok": false, "error": "command id is not UTF-8"})),
    };
    let params = if params.is_null() {
        Value::Null
    } else {
        match unsafe { CStr::from_ptr(params) }.to_str().map(serde_json::from_str::<Value>) {
            Ok(Ok(value)) => value,
            Ok(Err(error)) => return respond(json!({"ok": false, "error": format!("params JSON: {error}")})),
            Err(_) => return respond(json!({"ok": false, "error": "params are not UTF-8"})),
        }
    };

    if id.starts_with("batch.") {
        return respond(batch::command(&id, &params));
    }

    if id.starts_with("camera.") {
        return camera_command(&id, &params);
    }

    let started = std::time::Instant::now();
    let outcome = catch_unwind(AssertUnwindSafe(|| {
        // Panic probe: a panic must be caught here, never cross into Swift.
        if id == "debug.panic" {
            panic!("deliberate panic probe");
        }
        SESSION.with(|slot| {
            let mut slot = slot.borrow_mut();
            let Some(session) = slot.as_mut() else {
                return Err("engine not created".to_string());
            };
            let trace = (id == "edit.transform").then(|| TraceSection::new(c"PC edit.transform"));
            let (result, changed) = execute_tracking_document(session, &id, params);
            if trace.is_some() && result.is_ok() {
                if let Some(doc) = session.active() {
                    log_line(&format!(
                        "transform document and history {} KiB (budget {} MiB)",
                        doc.memory_bytes() / 1024,
                        session.prefs().performance.effective_memory_usage_mb()
                    ));
                }
            }
            if changed {
                RENDER.with(|slot| {
                    if let Some(state) = slot.borrow_mut().as_mut() {
                        if keep_frame && result.is_ok() {
                            state.cancel_preview();
                        } else {
                            state.invalidate_proxy();
                        }
                    }
                });
            }
            result
        })
    }));

    match outcome {
        Ok(Ok(result)) => {
            log_line(&format!("{id} ok in {} ms: {}", started.elapsed().as_millis(), summarize(&result)));
            respond(json!({"ok": true, "result": result}))
        }
        Ok(Err(error)) => {
            log_line(&format!("{id} error in {} ms: {error}", started.elapsed().as_millis()));
            respond(json!({"ok": false, "error": error}))
        }
        Err(_) => {
            log_line(&format!("{id} panicked"));
            respond(json!({"ok": false, "error": "engine panicked"}))
        }
    }
}

/// Queries and view-only commands keep the navigation image. Compare engine
/// revisions rather than journal metadata: undo is not journaled but changes
/// pixels, and an unsuccessful command may still have changed the document.
fn execute_tracking_document(session: &mut photocraft_engine::Session, id: &str, params: Value) -> (Result<Value, String>, bool) {
    let before = session.active().map(|state| (state.doc.id, state.revision));
    let result = session.execute(id, params).map_err(|error| error.to_string());
    let after = session.active().map(|state| (state.doc.id, state.revision));
    (result, before != after)
}

/// Round-trip the active document through the real `.pcraft` bundle codec:
/// save to bytes, load those bytes into a new document, and make it active.
/// This proves the format on Android without a platform file picker.
#[no_mangle]
pub extern "C" fn pc_engine_pcraft_roundtrip() -> *mut c_char {
    let outcome = catch_unwind(AssertUnwindSafe(|| -> Result<Value, String> {
        let started = std::time::Instant::now();
        let doc = active_doc()?;
        let save_started = std::time::Instant::now();
        let bytes = photocraft_format::save_to_bytes(doc.as_ref(), &photocraft_format::SaveOptions::default()).map_err(|e| format!("pcraft save: {e}"))?;
        let save_ms = save_started.elapsed().as_millis();
        let load_started = std::time::Instant::now();
        let loaded = photocraft_format::load_from_bytes(&bytes).map_err(|e| format!("pcraft load: {e}"))?;
        let load_ms = load_started.elapsed().as_millis();
        let size = [loaded.bounds().width(), loaded.bounds().height()];
        let name = loaded.name.clone();
        let is_pcraft = photocraft_format::is_pcraft(&bytes);
        SESSION.with(|slot| {
            let mut slot = slot.borrow_mut();
            let session = slot.as_mut().ok_or_else(|| "engine not created".to_string())?;
            session.add_document(loaded, Some("roundtrip.pcraft".to_string()));
            Ok::<(), String>(())
        })?;
        RENDER.with(|slot| {
            if let Some(state) = slot.borrow_mut().as_mut() {
                state.invalidate_proxy();
            }
        });
        let result = json!({
            "ok": true,
            "bytes": bytes.len(),
            "save_ms": save_ms,
            "load_ms": load_ms,
            "size": size,
            "name": name,
            "is_pcraft": is_pcraft,
            "total_ms": started.elapsed().as_millis(),
        });
        log_line(&format!("pcraft roundtrip: {}", summarize(&result)));
        Ok(result)
    }));
    match outcome {
        Ok(Ok(value)) => respond(value),
        Ok(Err(error)) => {
            log_line(&format!("pcraft roundtrip error: {error}"));
            respond(json!({"ok": false, "error": error}))
        }
        Err(_) => respond(json!({"ok": false, "error": "pcraft roundtrip panicked"})),
    }
}

/// Open a `.pcraft` bundle from a real path. The Android picker copies the
/// picked URI into the app cache and passes that path here.
#[no_mangle]
pub extern "C" fn pc_engine_open_pcraft_path(path: *const c_char) -> i32 {
    ffi_result(|| {
        if path.is_null() {
            return Err("null path".to_string());
        }
        // SAFETY: the caller passes a NUL-terminated string that lives for the call.
        let path = unsafe { CStr::from_ptr(path) }.to_str().map_err(|_| "path is not UTF-8".to_string())?.to_owned();
        let started = std::time::Instant::now();
        let doc = photocraft_format::load_path(std::path::Path::new(&path)).map_err(|e| format!("pcraft load: {e}"))?;
        activate_document(doc, Some(path.clone()), &path, started)
    })
}

/// Open a document from a file descriptor the platform handed us (SAF). The
/// fd is read through a duplicate, so the caller keeps ownership and no cache
/// copy or invented POSIX path is needed. Whole-file read for now; a streaming
/// reader is the next step for very large PSDs.
#[no_mangle]
pub extern "C" fn pc_engine_open_pcraft_fd(fd: i32) -> i32 {
    ffi_result(|| {
        #[cfg(unix)]
        {
            use std::io::Read;
            use std::os::fd::BorrowedFd;
            if fd < 0 {
                return Err(format!("bad fd {fd}"));
            }
            let started = std::time::Instant::now();
            // SAFETY: the caller keeps the descriptor open for the duration of this call.
            let borrowed = unsafe { BorrowedFd::borrow_raw(fd) };
            let owned = borrowed.try_clone_to_owned().map_err(|e| format!("dup fd: {e}"))?;
            let mut file = std::fs::File::from(owned);
            let mut bytes = Vec::new();
            file.read_to_end(&mut bytes).map_err(|e| format!("read fd: {e}"))?;
            let read_ms = started.elapsed().as_millis();
            let doc = photocraft_format::load_from_bytes(&bytes).map_err(|e| format!("pcraft load: {e}"))?;
            let label = format!("fd:{fd} ({} bytes, read {read_ms} ms)", bytes.len());
            activate_document(doc, None, &label, started)
        }
        #[cfg(not(unix))]
        {
            let _ = fd;
            Err("fd open is only implemented on unix targets".to_string())
        }
    })
}

/// Import a PSD/PSB (or any format `photocraft_io` reads) from a real path and
/// make it the active document. Whole-file read for now; streaming is S1-17.
#[no_mangle]
pub extern "C" fn pc_engine_import_path(path: *const c_char) -> i32 {
    ffi_result(|| {
        if path.is_null() {
            return Err("null path".to_string());
        }
        // SAFETY: the caller passes a NUL-terminated string that lives for the call.
        let path = unsafe { CStr::from_ptr(path) }.to_str().map_err(|_| "path is not UTF-8".to_string())?.to_owned();
        let started = std::time::Instant::now();
        let bytes = std::fs::read(&path).map_err(|e| format!("read {path}: {e}"))?;
        import_bytes(&path, bytes, Some(path.clone()), started, false)
    })
}

/// [`pc_engine_import_path`] after the person approved an import whose PSD
/// pixel estimate exceeds the soft limit (the desktop dialog's High Memory
/// approval). The engine still enforces its hard limit.
#[no_mangle]
pub extern "C" fn pc_engine_import_path_approved(path: *const c_char) -> i32 {
    ffi_result(|| {
        if path.is_null() {
            return Err("null path".to_string());
        }
        // SAFETY: the caller passes a NUL-terminated string that lives for the call.
        let path = unsafe { CStr::from_ptr(path) }.to_str().map_err(|_| "path is not UTF-8".to_string())?.to_owned();
        let started = std::time::Instant::now();
        let bytes = std::fs::read(&path).map_err(|e| format!("read {path}: {e}"))?;
        import_bytes(&path, bytes, Some(path.clone()), started, true)
    })
}

/// Import through a platform file descriptor (SAF). The fd is duplicated, so
/// the caller keeps ownership.
#[no_mangle]
pub extern "C" fn pc_engine_import_fd(fd: i32) -> i32 {
    ffi_result(|| {
        #[cfg(unix)]
        {
            use std::io::Read;
            use std::os::fd::BorrowedFd;
            if fd < 0 {
                return Err(format!("bad fd {fd}"));
            }
            let started = std::time::Instant::now();
            // SAFETY: the caller keeps the descriptor open for the duration of this call.
            let borrowed = unsafe { BorrowedFd::borrow_raw(fd) };
            let owned = borrowed.try_clone_to_owned().map_err(|e| format!("dup fd: {e}"))?;
            let mut file = std::fs::File::from(owned);
            let mut bytes = Vec::new();
            file.read_to_end(&mut bytes).map_err(|e| format!("read fd: {e}"))?;
            import_bytes(&format!("fd:{fd}"), bytes, None, started, false)
        }
        #[cfg(not(unix))]
        {
            let _ = fd;
            Err("fd import is only implemented on unix targets".to_string())
        }
    })
}

/// [`pc_engine_import_fd`] after the person approved the import's pixel
/// estimate. The fd is read again, so the caller reopens it.
#[no_mangle]
pub extern "C" fn pc_engine_import_fd_approved(fd: i32) -> i32 {
    ffi_result(|| {
        #[cfg(unix)]
        {
            use std::io::Read;
            use std::os::fd::BorrowedFd;
            if fd < 0 {
                return Err(format!("bad fd {fd}"));
            }
            let started = std::time::Instant::now();
            // SAFETY: the caller keeps the descriptor open for the duration of this call.
            let borrowed = unsafe { BorrowedFd::borrow_raw(fd) };
            let owned = borrowed.try_clone_to_owned().map_err(|e| format!("dup fd: {e}"))?;
            let mut file = std::fs::File::from(owned);
            let mut bytes = Vec::new();
            file.read_to_end(&mut bytes).map_err(|e| format!("read fd: {e}"))?;
            import_bytes(&format!("fd:{fd}"), bytes, None, started, true)
        }
        #[cfg(not(unix))]
        {
            let _ = fd;
            Err("fd import is only implemented on unix targets".to_string())
        }
    })
}

/// The estimate behind the last refused import, as JSON:
/// `{"pending":true,"required":2877078304,"softLimit":…,"hardLimit":…}`.
/// `pending` is false after a successful import or a non-budget failure.
#[no_mangle]
pub extern "C" fn pc_engine_import_approval() -> *mut c_char {
    let approval = IMPORT_APPROVAL.with(|slot| *slot.borrow());
    match approval {
        Some(a) => respond(json!({
            "pending": true,
            "required": a.required,
            "softLimit": a.soft_limit,
            "hardLimit": a.hard_limit,
        })),
        None => respond(json!({ "pending": false })),
    }
}

/// Decode `bytes` with the same importer the desktop uses and activate the result.
fn import_bytes(name: &str, bytes: Vec<u8>, path: Option<String>, started: std::time::Instant, approve_high_memory: bool) -> Result<(), String> {
    let size = bytes.len();
    IMPORT_APPROVAL.with(|slot| *slot.borrow_mut() = None);
    let opts = photocraft_io::ImportOptions { psd_high_memory_approved: approve_high_memory, ..Default::default() };
    let result = match photocraft_io::import_with_options(name, &bytes, &opts) {
        Ok(result) => result,
        Err(photocraft_io::IoError::PsdApprovalRequired { required, soft_limit, hard_limit, .. }) => {
            IMPORT_APPROVAL.with(|slot| {
                *slot.borrow_mut() = Some(ImportApproval { required, soft_limit, hard_limit });
            });
            return Err(format!("import {name}: approval required for {required} bytes"));
        }
        Err(e) => return Err(format!("import {name}: {e}")),
    };
    let warnings = result.warnings.len();
    let layers = result.document.layers.len();
    if warnings > 0 {
        log_line(&format!("import {name}: {warnings} warnings, first {:?}", result.warnings.first()));
    }
    let doc = result.document;
    let width = doc.bounds().width();
    let height = doc.bounds().height();
    activate_document(doc, path, &format!("{name} ({size} bytes)"), started)?;
    log_line(&format!("import ok {width}x{height} {layers} top-level layers in {} ms", started.elapsed().as_millis()));
    Ok(())
}

/// Install a freshly loaded document as the active one and drop the navigation
/// proxy so the next present composites it.
fn activate_document(doc: photocraft_doc::Document, path: Option<String>, label: &str, started: std::time::Instant) -> Result<(), String> {
    let size = [doc.bounds().width(), doc.bounds().height()];
    let name = doc.name.clone();
    SESSION.with(|slot| {
        let mut slot = slot.borrow_mut();
        let session = slot.as_mut().ok_or_else(|| "engine not created".to_string())?;
        session.add_document(doc, path);
        Ok::<(), String>(())
    })?;
    RENDER.with(|slot| {
        if let Some(state) = slot.borrow_mut().as_mut() {
            state.invalidate_proxy();
        }
    });
    log_line(&format!("open pcraft ok {}x{} name={:?} in {} ms: {}", size[0], size[1], name, started.elapsed().as_millis(), label));
    Ok(())
}

// ---------------------------------------------------------------------------
// Camera backend (S6-03, S23, S24). `camera.open` with no parameters keeps the
// simulated body used by every UI fixture. A Wi-Fi request hands the session to
// a dedicated worker thread: connect, property writes and shutter sequences run
// there, so a three-second socket timeout never blocks the UI (P-112). The UI
// thread queues a request and reads the worker's latest snapshot and events.
// ---------------------------------------------------------------------------

const SHUTTER_LABELS: [&str; 7] = ["1/15", "1/30", "1/60", "1/125", "1/250", "1/500", "1/1000"];
const APERTURE_LABELS: [&str; 8] = ["1.4", "2", "2.8", "4", "5.6", "8", "11", "16"];
const ISO_LABELS: [&str; 8] = ["100", "200", "400", "800", "1600", "3200", "6400", "12800"];
const WHITE_BALANCE_LABELS: [&str; 6] = ["AWB", "日光", "阴天", "白炽灯", "荧光", "5600K"];
const ASPECT_LABELS: [&str; 4] = ["3:2", "16:9", "4:3", "1:1"];

/// A synthetic 320×240 test pattern, used only by the simulated body so the
/// capture → save → import UI path can run without hardware. It is a generated
/// pattern, not a photograph.
const SIMULATED_CAPTURE: &[u8] = include_bytes!("../../fixtures/camera-sample.jpg");
const SIMULATED_CAPTURE_NAME: &str = "simulated-capture.jpg";

#[derive(Clone)]
struct SimulatedCamera {
    connected: bool,
    shutter: f64,
    aperture: f64,
    iso: f64,
    ev: f64,
    white_balance: f64,
    aspect: f64,
    focused: bool,
    shots: u32,
    live: bool,
}

impl Default for SimulatedCamera {
    fn default() -> Self {
        Self { connected: false, shutter: 0.6, aperture: 0.45, iso: 0.5, ev: 0.0, white_balance: 0.0, aspect: 2.0 / 3.0, focused: false, shots: 0, live: false }
    }
}

/// What the UI thread can answer from without touching the worker. A Wi-Fi
/// session is always `Remote` here; the real `TetherCamera` is created and
/// dropped on the worker thread and is never moved across threads.
enum CameraBody {
    Simulated(SimulatedCamera),
    Remote,
}

impl Default for CameraBody {
    fn default() -> Self {
        Self::Simulated(SimulatedCamera::default())
    }
}

impl CameraBody {
    fn connected(&self) -> bool {
        match self {
            Self::Simulated(camera) => camera.connected,
            Self::Remote => false,
        }
    }
}

thread_local! {
    static CAMERA: RefCell<CameraBody> = RefCell::new(CameraBody::default());
    static CAMERA_EVENTS: RefCell<VecDeque<Value>> = RefCell::new(VecDeque::new());
    static CAMERA_WORKER: RefCell<Option<CameraWorker>> = const { RefCell::new(None) };
}

/// Status is a whole-body snapshot, so a drag's tail of updates only needs the
/// newest one; capture events are discrete and are never merged. The queue is
/// bounded so a client that stops polling cannot grow it without limit.
const MAX_CAMERA_EVENTS: usize = 16;

fn push_camera_event(name: &str, snapshot: &Value) {
    let mut event = snapshot.clone();
    if let Some(object) = event.as_object_mut() {
        object.insert("event".to_string(), json!(name));
    }
    CAMERA_EVENTS.with(|queue| {
        let mut queue = queue.borrow_mut();
        if name == "camera.status" {
            if let Some(last) = queue.back_mut() {
                if last["event"] == "camera.status" {
                    *last = event;
                    return;
                }
            }
        }
        if queue.len() == MAX_CAMERA_EVENTS {
            queue.pop_front();
        }
        queue.push_back(event);
    });
}

struct CameraConnection {
    host: String,
    port: u16,
    timeout: std::time::Duration,
    name: String,
    guid: [u8; 16],
}

fn camera_connection(params: &Value) -> Result<Option<CameraConnection>, String> {
    if params.is_null() {
        return Ok(None);
    }
    let object = params.as_object().ok_or_else(|| "camera.open needs an object".to_string())?;
    if object.is_empty() {
        return Ok(None);
    }
    let mode = object.get("mode").and_then(Value::as_str).unwrap_or(if object.contains_key("host") { "wifi" } else { "simulated" });
    match mode {
        "simulated" | "mock" => return Ok(None),
        "wifi" | "ptpip" => {}
        other => return Err(format!("unknown camera mode {other}")),
    }
    let host = object
        .get("host")
        .and_then(Value::as_str)
        .map(str::trim)
        .filter(|host| !host.is_empty())
        .ok_or_else(|| "Wi-Fi camera needs a host".to_string())?
        .to_string();
    let port = object.get("port").and_then(Value::as_u64).unwrap_or(15_740);
    if !(1..=u16::MAX as u64).contains(&port) {
        return Err(format!("camera port {port} is outside 1..65535"));
    }
    let timeout_ms = object.get("timeoutMs").and_then(Value::as_u64).unwrap_or(3_000).clamp(500, 15_000);
    let name = object.get("name").and_then(Value::as_str).unwrap_or("PhotoCraft mobile").to_string();
    let guid = match object.get("guid").and_then(Value::as_str) {
        Some(text) => parse_camera_guid(text).ok_or_else(|| "camera guid must be 32 hex digits".to_string())?,
        None => *b"PhotoCraftMobile",
    };
    Ok(Some(CameraConnection { host, port: port as u16, timeout: std::time::Duration::from_millis(timeout_ms), name, guid }))
}

fn parse_camera_guid(text: &str) -> Option<[u8; 16]> {
    let text = text.trim();
    if text.len() != 32 {
        return None;
    }
    let mut guid = [0u8; 16];
    for (index, byte) in guid.iter_mut().enumerate() {
        *byte = u8::from_str_radix(&text[index * 2..index * 2 + 2], 16).ok()?;
    }
    Some(guid)
}

enum CameraRequest {
    Open(CameraConnection),
    Close,
    Set { name: String, value: f64 },
    Focus,
    Capture { path: Option<String> },
    LiveView { on: bool },
}

/// Shared between the UI thread and its camera worker. The worker publishes a
/// whole snapshot per event; the UI thread only ever copies the latest one.
struct CameraMailbox {
    snapshot: Value,
    events: VecDeque<Value>,
    /// The newest live-view JPEG the worker fetched. The UI copies it through
    /// `pc_camera_live_frame`; it never travels through the event queue.
    frame: Option<Vec<u8>>,
    frame_seq: u64,
}

struct CameraWorker {
    requests: mpsc::Sender<CameraRequest>,
    mailbox: Arc<Mutex<CameraMailbox>>,
}

impl CameraWorker {
    fn send(&self, request: CameraRequest) -> Result<(), String> {
        self.requests.send(request).map_err(|_| "camera worker stopped".to_string())
    }

    fn snapshot(&self) -> Value {
        camera_mailbox(&self.mailbox).snapshot.clone()
    }

    fn set_snapshot(&self, snapshot: Value) {
        camera_mailbox(&self.mailbox).snapshot = snapshot;
    }

    fn clear_events(&self) {
        camera_mailbox(&self.mailbox).events.clear();
    }
}

/// A poisoned lock only means a publish panicked; the queued JSON is still
/// valid, so recover it instead of panicking across the FFI boundary.
fn camera_mailbox(mailbox: &Arc<Mutex<CameraMailbox>>) -> std::sync::MutexGuard<'_, CameraMailbox> {
    match mailbox.lock() {
        Ok(guard) => guard,
        Err(poisoned) => poisoned.into_inner(),
    }
}

fn with_camera_worker<T>(f: impl FnOnce(&CameraWorker) -> T) -> T {
    CAMERA_WORKER.with(|slot| {
        let mut slot = slot.borrow_mut();
        let worker = slot.get_or_insert_with(spawn_camera_worker);
        f(worker)
    })
}

/// One worker per UI thread, matching the engine's one-thread command rule.
/// The thread is created lazily on the first Wi-Fi command and ends when the
/// owning thread drops its handle.
fn spawn_camera_worker() -> CameraWorker {
    let (requests, receiver) = mpsc::channel();
    let mailbox = Arc::new(Mutex::new(CameraMailbox { snapshot: pending_camera_snapshot(false), events: VecDeque::new(), frame: None, frame_seq: 0 }));
    let worker_mailbox = Arc::clone(&mailbox);
    if let Err(error) = std::thread::Builder::new().name("photocraft-camera".into()).spawn(move || camera_worker_loop(receiver, worker_mailbox)) {
        log_line(&format!("camera worker failed to start: {error}"));
    }
    CameraWorker { requests, mailbox }
}

/// One live-view frame every 100 ms. A failed frame is retried; ten failures
/// in a row stop the stream and surface one `实时取景失败` error.
const LIVE_VIEW_INTERVAL: std::time::Duration = std::time::Duration::from_millis(100);
const LIVE_VIEW_MAX_ERRORS: u32 = 10;

fn camera_worker_loop(receiver: mpsc::Receiver<CameraRequest>, mailbox: Arc<Mutex<CameraMailbox>>) {
    let mut body: Option<photocraft_tether::TetherCamera> = None;
    let mut live = false;
    let mut live_errors = 0u32;
    let mut next_frame = std::time::Instant::now();
    loop {
        // While a stream is on, wake for the next frame; otherwise block until
        // a command arrives. The UI never waits for a frame.
        let request = if live {
            let wait = next_frame.saturating_duration_since(std::time::Instant::now()).clamp(std::time::Duration::from_millis(5), LIVE_VIEW_INTERVAL);
            match receiver.recv_timeout(wait) {
                Ok(request) => Some(request),
                Err(mpsc::RecvTimeoutError::Timeout) => None,
                Err(mpsc::RecvTimeoutError::Disconnected) => break,
            }
        } else {
            match receiver.recv() {
                Ok(request) => Some(request),
                Err(_) => break,
            }
        };
        if let Some(request) = request {
        match request {
            CameraRequest::Open(connection) => {
                if let Some(mut camera) = body.take() {
                    camera.close();
                }
                live = false;
                live_errors = 0;
                {
                    let mut state = camera_mailbox(&mailbox);
                    state.frame = None;
                    state.frame_seq += 1;
                }
                let host = format!("{}:{}", connection.host, connection.port);
                publish_camera_snapshot(&mailbox, pending_camera_snapshot(false), true);
                let mut factory = photocraft_tether::TcpLinkFactory::new(connection.host, connection.port, connection.timeout);
                let options = photocraft_tether::CameraOptions { name: connection.name, guid: connection.guid, ..photocraft_tether::CameraOptions::default() };
                match photocraft_tether::TetherCamera::open(&mut factory, options) {
                    Ok(camera) => {
                        log_line(&format!("camera open ok ({host})"));
                        publish_camera_event(&mailbox, "camera.status", &tether_camera_snapshot(&camera));
                        body = Some(camera);
                    }
                    Err(error) => {
                        log_line(&format!("camera open failed ({host}): {error}"));
                        publish_camera_error(&mailbox, &format!("连接失败：{error}"));
                    }
                }
            }
            CameraRequest::Close => {
                live = false;
                live_errors = 0;
                if let Some(mut camera) = body.take() {
                    camera.close();
                }
                {
                    let mut state = camera_mailbox(&mailbox);
                    state.frame = None;
                    state.frame_seq += 1;
                }
                publish_camera_snapshot(&mailbox, pending_camera_snapshot(false), true);
            }
            CameraRequest::Set { name, value } => match body.as_mut() {
                Some(camera) => match camera.set(&name, value) {
                    Ok(()) => publish_camera_event(&mailbox, "camera.status", &tether_camera_snapshot(camera)),
                    Err(error) => {
                        log_line(&format!("camera set {name} failed: {error}"));
                        publish_camera_error(&mailbox, &format!("设置失败：{error}"));
                    }
                },
                None => publish_camera_error(&mailbox, "camera not connected"),
            },
            CameraRequest::Focus => match body.as_mut() {
                Some(camera) => match camera.focus() {
                    Ok(()) => publish_camera_event(&mailbox, "camera.focused", &tether_camera_snapshot(camera)),
                    Err(error) => {
                        log_line(&format!("camera focus failed: {error}"));
                        publish_camera_error(&mailbox, &format!("对焦失败：{error}"));
                    }
                },
                None => publish_camera_error(&mailbox, "camera not connected"),
            },
            CameraRequest::Capture { path } => match body.as_mut() {
                Some(camera) => match camera.capture() {
                    Ok(()) => {
                        let mut snapshot = tether_camera_snapshot(camera);
                        let mut transfer_error = None;
                        if let Some(path) = path {
                            match camera.fetch_last_capture() {
                                Ok(image) => match std::fs::write(&path, &image.data) {
                                    Ok(()) => {
                                        attach_capture_file(&mut snapshot, &path, &image.name, image.data.len());
                                        log_line(&format!("camera capture saved {} ({} bytes) to {path}", image.name, image.data.len()));
                                    }
                                    Err(error) => {
                                        log_line(&format!("camera capture save {path} failed: {error}"));
                                        transfer_error = Some(format!("保存失败：{error}"));
                                    }
                                },
                                Err(error) => {
                                    log_line(&format!("camera capture fetch failed: {error}"));
                                    transfer_error = Some(format!("取文件失败：{error}"));
                                }
                            }
                        }
                        publish_camera_event(&mailbox, "camera.captured", &snapshot);
                        if let Some(error) = transfer_error {
                            publish_camera_error(&mailbox, &error);
                        }
                    }
                    Err(error) => {
                        log_line(&format!("camera capture failed: {error}"));
                        publish_camera_error(&mailbox, &format!("拍摄失败：{error}"));
                    }
                },
                None => publish_camera_error(&mailbox, "camera not connected"),
            },
            CameraRequest::LiveView { on } => {
                live = on && body.is_some();
                live_errors = 0;
                if let Some(camera) = body.as_mut() {
                    camera.set_live_view(live);
                }
                if let Some(camera) = body.as_ref() {
                    publish_camera_event(&mailbox, "camera.status", &tether_camera_snapshot(camera));
                }
                next_frame = std::time::Instant::now();
            }
        }
        }
        if live && std::time::Instant::now() >= next_frame {
            if let Some(camera) = body.as_mut() {
                match camera.live_view_frame() {
                    Ok(frame) => {
                        live_errors = 0;
                        let mut state = camera_mailbox(&mailbox);
                        state.frame = Some(frame);
                        state.frame_seq += 1;
                    }
                    Err(error) => {
                        live_errors += 1;
                        if live_errors == 1 || live_errors >= LIVE_VIEW_MAX_ERRORS {
                            log_line(&format!("camera live view failed ({live_errors}): {error}"));
                        }
                        if live_errors >= LIVE_VIEW_MAX_ERRORS {
                            live = false;
                            camera.set_live_view(false);
                            let mut snapshot = tether_camera_snapshot(camera);
                            if let Some(result) = snapshot.get_mut("result").and_then(Value::as_object_mut) {
                                result.insert("live".to_string(), json!(false));
                            }
                            publish_camera_snapshot(&mailbox, snapshot, false);
                            publish_camera_error(&mailbox, &format!("实时取景失败：{error}"));
                        }
                    }
                }
            }
            next_frame = std::time::Instant::now() + LIVE_VIEW_INTERVAL;
        }
    }
}

fn publish_camera_snapshot(mailbox: &Arc<Mutex<CameraMailbox>>, snapshot: Value, clear_events: bool) {
    let mut state = camera_mailbox(mailbox);
    state.snapshot = snapshot;
    if clear_events {
        state.events.clear();
    }
}

fn publish_camera_event(mailbox: &Arc<Mutex<CameraMailbox>>, name: &str, snapshot: &Value) {
    let mut event = snapshot.clone();
    if let Some(object) = event.as_object_mut() {
        object.insert("event".to_string(), json!(name));
    }
    let mut state = camera_mailbox(mailbox);
    state.snapshot = snapshot.clone();
    if name == "camera.status" {
        if let Some(last) = state.events.back_mut() {
            if last["event"] == "camera.status" {
                *last = event;
                return;
            }
        }
    }
    if state.events.len() == MAX_CAMERA_EVENTS {
        state.events.pop_front();
    }
    state.events.push_back(event);
}

/// An error keeps the last known body fields so a failed dial move does not
/// blank the camera header; only `error` and `pending` change.
fn publish_camera_error(mailbox: &Arc<Mutex<CameraMailbox>>, message: &str) {
    let mut state = camera_mailbox(mailbox);
    let mut snapshot = state.snapshot.clone();
    if let Some(result) = snapshot.get_mut("result").and_then(Value::as_object_mut) {
        result.insert("error".to_string(), json!(message));
        result.insert("pending".to_string(), json!(false));
    }
    state.snapshot = snapshot.clone();
    let mut event = snapshot;
    if let Some(object) = event.as_object_mut() {
        object.insert("event".to_string(), json!("camera.error"));
    }
    if state.events.len() == MAX_CAMERA_EVENTS {
        state.events.pop_front();
    }
    state.events.push_back(event);
}

/// Adds the file a capture produced to the reply/event. The page shows the
/// name and may hand the path to the import command.
fn attach_capture_file(snapshot: &mut Value, path: &str, name: &str, bytes: usize) {
    if let Some(result) = snapshot.get_mut("result").and_then(Value::as_object_mut) {
        result.insert("file".to_string(), json!(path));
        result.insert("name".to_string(), json!(name));
        result.insert("bytes".to_string(), json!(bytes));
    }
}

fn pending_camera_snapshot(simulated: bool) -> Value {
    json!({
        "ok": true,
        "result": {
            "connected": false,
            "simulated": simulated,
            "pending": true,
            "error": "",
            "live": false,
            "model": if simulated { "ZV-E10" } else { "" },
            "manufacturer": "",
            "serial": "",
            "propertyCount": 0,
            "shutter": "—",
            "aperture": "—",
            "iso": "—",
            "ev": "—",
            "wb": "—",
            "focus": "—",
            "shots": 0,
            "file": "",
            "name": "",
            "bytes": 0,
            "values": {
                "shutter": 0.0,
                "aperture": 0.0,
                "iso": 0.0,
                "ev": 0.0,
                "wb": 0.0,
            },
        }
    })
}

fn camera_is_remote() -> bool {
    CAMERA.with(|cell| matches!(&*cell.borrow(), CameraBody::Remote))
}

fn remote_camera_snapshot() -> Value {
    with_camera_worker(CameraWorker::snapshot)
}

/// The newest live-view JPEG. The simulator serves its generated fixture so
/// the page's decode path runs on any simulator; a Wi-Fi body's frame is the
/// worker's last fetch. Cheap enough to call twice (size, then copy).
fn camera_live_frame() -> Option<Vec<u8>> {
    if camera_is_remote() {
        return with_camera_worker(|worker| camera_mailbox(&worker.mailbox).frame.clone());
    }
    CAMERA.with(|cell| match &*cell.borrow() {
        CameraBody::Simulated(camera) if camera.live => Some(SIMULATED_CAPTURE.to_vec()),
        _ => None,
    })
}

/// The shared body behind the engine's `camera.*` command family. Simulated
/// commands stay synchronous and deterministic for the UI fixtures; Wi-Fi
/// commands queue to the worker and report `pending` until an event arrives.
fn camera_command(id: &str, params: &Value) -> *mut c_char {
    match id {
        "camera.open" => {
            let connection = match camera_connection(params) {
                Ok(connection) => connection,
                Err(error) => return respond(json!({"ok": false, "error": error})),
            };
            if let Some(connection) = connection {
                let host = format!("{}:{}", connection.host, connection.port);
                // The simulated queue must not answer for the new Wi-Fi body.
                CAMERA_EVENTS.with(|queue| queue.borrow_mut().clear());
                let pending = pending_camera_snapshot(false);
                let request = CameraRequest::Open(connection);
                let queued = with_camera_worker(|worker| {
                    worker.clear_events();
                    worker.set_snapshot(pending.clone());
                    worker.send(request)
                });
                return match queued {
                    Ok(()) => {
                        CAMERA.with(|cell| *cell.borrow_mut() = CameraBody::Remote);
                        log_line(&format!("camera open queued ({host})"));
                        respond(pending)
                    }
                    Err(error) => respond(json!({"ok": false, "error": error})),
                };
            }
            // A new simulated body starts a new status stream: drop any
            // in-flight Wi-Fi session and events from the previous session.
            CAMERA_WORKER.with(|slot| {
                if let Some(worker) = slot.borrow().as_ref() {
                    let _ = worker.send(CameraRequest::Close);
                    worker.clear_events();
                }
            });
            CAMERA_EVENTS.with(|queue| queue.borrow_mut().clear());
            let mut camera = SimulatedCamera::default();
            camera.connected = true;
            // The simulated body always "sees" its fixture, so the page's
            // live-view path runs on every simulator without hardware.
            camera.live = true;
            log_line("camera open simulated");
            let body = CameraBody::Simulated(camera);
            let snapshot = simulated_camera_snapshot(match &body {
                CameraBody::Simulated(camera) => camera,
                CameraBody::Remote => return respond(json!({"ok": false, "error": "camera mode changed"})),
            });
            CAMERA.with(|cell| *cell.borrow_mut() = body);
            push_camera_event("camera.status", &snapshot);
            respond(snapshot)
        }
        "camera.state" => {
            if camera_is_remote() {
                respond(remote_camera_snapshot())
            } else {
                CAMERA.with(|cell| match &*cell.borrow() {
                    CameraBody::Simulated(camera) => respond(simulated_camera_snapshot(camera)),
                    CameraBody::Remote => respond(remote_camera_snapshot()),
                })
            }
        }
        "camera.set" => {
            let Some(name) = params.get("name").and_then(Value::as_str) else {
                return respond(json!({"ok": false, "error": "camera.set needs a name"}));
            };
            let Some(value) = params.get("value").and_then(Value::as_f64) else {
                return respond(json!({"ok": false, "error": "camera.set needs a numeric value"}));
            };
            if !value.is_finite() {
                return respond(json!({"ok": false, "error": "camera.set needs a finite value"}));
            }
            if camera_is_remote() {
                let current = remote_camera_snapshot();
                if current["result"]["connected"].as_bool() != Some(true) {
                    return respond(json!({"ok": false, "error": "camera not connected"}));
                }
                let request = CameraRequest::Set { name: name.to_string(), value };
                return match with_camera_worker(|worker| worker.send(request)) {
                    Ok(()) => respond(current),
                    Err(error) => respond(json!({"ok": false, "error": error})),
                };
            }
            CAMERA.with(|cell| {
                let mut body = cell.borrow_mut();
                match &mut *body {
                    CameraBody::Simulated(camera) => match name {
                        "shutter" => camera.shutter = value.clamp(0.0, 1.0),
                        "aperture" => camera.aperture = value.clamp(0.0, 1.0),
                        "iso" => camera.iso = value.clamp(0.0, 1.0),
                        "ev" => camera.ev = value.clamp(-3.0, 3.0),
                        "wb" => camera.white_balance = value.clamp(0.0, 1.0),
                        "aspect" => camera.aspect = value.clamp(0.0, 1.0),
                        other => return respond(json!({"ok": false, "error": format!("unknown field {other}")})),
                    },
                    CameraBody::Remote => return respond(json!({"ok": false, "error": "camera mode changed"})),
                }
                let snapshot = simulated_camera_snapshot(match &*body {
                    CameraBody::Simulated(camera) => camera,
                    CameraBody::Remote => return respond(json!({"ok": false, "error": "camera mode changed"})),
                });
                push_camera_event("camera.status", &snapshot);
                respond(snapshot)
            })
        }
        "camera.focus" => {
            if camera_is_remote() {
                let current = remote_camera_snapshot();
                if current["result"]["connected"].as_bool() != Some(true) {
                    return respond(json!({"ok": false, "error": "camera not connected"}));
                }
                return match with_camera_worker(|worker| worker.send(CameraRequest::Focus)) {
                    Ok(()) => respond(current),
                    Err(error) => respond(json!({"ok": false, "error": error})),
                };
            }
            CAMERA.with(|cell| {
                let mut body = cell.borrow_mut();
                if !body.connected() {
                    return respond(json!({"ok": false, "error": "camera not connected"}));
                }
                if let CameraBody::Simulated(camera) = &mut *body {
                    camera.focused = true;
                    log_line("camera focus (simulated)");
                } else {
                    return respond(json!({"ok": false, "error": "camera mode changed"}));
                }
                let snapshot = simulated_camera_snapshot(match &*body {
                    CameraBody::Simulated(camera) => camera,
                    CameraBody::Remote => return respond(json!({"ok": false, "error": "camera mode changed"})),
                });
                push_camera_event("camera.focused", &snapshot);
                respond(snapshot)
            })
        }
        "camera.capture" => {
            if camera_is_remote() {
                let current = remote_camera_snapshot();
                if current["result"]["connected"].as_bool() != Some(true) {
                    return respond(json!({"ok": false, "error": "camera not connected"}));
                }
                let path = params.get("path").and_then(Value::as_str).map(str::trim).filter(|path| !path.is_empty()).map(str::to_string);
                return match with_camera_worker(|worker| worker.send(CameraRequest::Capture { path })) {
                    Ok(()) => respond(current),
                    Err(error) => respond(json!({"ok": false, "error": error})),
                };
            }
            CAMERA.with(|cell| {
                let mut body = cell.borrow_mut();
                if !body.connected() {
                    return respond(json!({"ok": false, "error": "camera not connected"}));
                }
                if let CameraBody::Simulated(camera) = &mut *body {
                    camera.shots += 1;
                    log_line(&format!("camera capture {} (simulated)", camera.shots));
                } else {
                    return respond(json!({"ok": false, "error": "camera mode changed"}));
                }
                let mut snapshot = simulated_camera_snapshot(match &*body {
                    CameraBody::Simulated(camera) => camera,
                    CameraBody::Remote => return respond(json!({"ok": false, "error": "camera mode changed"})),
                });
                if let Some(path) = params.get("path").and_then(Value::as_str).map(str::trim).filter(|path| !path.is_empty()) {
                    match std::fs::write(path, SIMULATED_CAPTURE) {
                        Ok(()) => {
                            attach_capture_file(&mut snapshot, path, SIMULATED_CAPTURE_NAME, SIMULATED_CAPTURE.len());
                            log_line(&format!("camera capture (simulated) saved to {path}"));
                        }
                        Err(error) => {
                            log_line(&format!("camera capture (simulated) save {path} failed: {error}"));
                            return respond(json!({"ok": false, "error": format!("保存失败：{error}")}));
                        }
                    }
                }
                push_camera_event("camera.captured", &snapshot);
                respond(snapshot)
            })
        }
        "camera.liveView" => {
            let on = params.get("on").and_then(Value::as_bool).unwrap_or(true);
            if camera_is_remote() {
                let current = remote_camera_snapshot();
                if current["result"]["connected"].as_bool() != Some(true) {
                    return respond(json!({"ok": false, "error": "camera not connected"}));
                }
                return match with_camera_worker(|worker| worker.send(CameraRequest::LiveView { on })) {
                    Ok(()) => respond(current),
                    Err(error) => respond(json!({"ok": false, "error": error})),
                };
            }
            CAMERA.with(|cell| {
                let mut body = cell.borrow_mut();
                if !body.connected() {
                    return respond(json!({"ok": false, "error": "camera not connected"}));
                }
                if let CameraBody::Simulated(camera) = &mut *body {
                    camera.live = on;
                } else {
                    return respond(json!({"ok": false, "error": "camera mode changed"}));
                }
                let snapshot = simulated_camera_snapshot(match &*body {
                    CameraBody::Simulated(camera) => camera,
                    CameraBody::Remote => return respond(json!({"ok": false, "error": "camera mode changed"})),
                });
                push_camera_event("camera.status", &snapshot);
                respond(snapshot)
            })
        }
        other => respond(json!({"ok": false, "error": format!("unknown camera command {other}")})),
    }
}

/// Entry points kept for older callers: thin wrappers over the command family so both
/// clients exercise the same event-producing path.
fn pick_label(labels: &[&'static str], normalized: f64) -> &'static str {
    let last = labels.len() - 1;
    let index = ((normalized.clamp(0.0, 1.0) * last as f64).round() as usize).min(last);
    labels[index]
}

fn tether_camera_snapshot(camera: &photocraft_tether::TetherCamera) -> Value {
    let snapshot = camera.snapshot();
    json!({
        "ok": true,
        "result": {
            "connected": snapshot.connected,
            "simulated": snapshot.simulated,
            "pending": false,
            "error": "",
            "model": snapshot.model,
            "manufacturer": snapshot.manufacturer,
            "serial": snapshot.serial,
            "propertyCount": snapshot.property_count,
            "shutter": snapshot.shutter,
            "aperture": snapshot.aperture,
            "iso": snapshot.iso,
            "ev": snapshot.ev,
            "wb": snapshot.wb,
            "aspect": snapshot.aspect,
            "focus": snapshot.focus,
            "shots": snapshot.shots,
            "live": camera.live_viewing(),
            "file": "",
            "name": "",
            "bytes": 0,
            "values": {
                "shutter": snapshot.values.shutter,
                "aperture": snapshot.values.aperture,
                "iso": snapshot.values.iso,
                "ev": snapshot.values.ev,
                "wb": snapshot.values.wb,
                "aspect": snapshot.values.aspect,
            },
        }
    })
}

fn simulated_camera_snapshot(camera: &SimulatedCamera) -> Value {
    json!({
        "ok": true,
        "result": {
            "connected": camera.connected,
            "simulated": true,
            "pending": false,
            "error": "",
            "model": "ZV-E10",
            "manufacturer": "Sony Corporation",
            "serial": "",
            "propertyCount": 0,
            "shutter": pick_label(&SHUTTER_LABELS, camera.shutter),
            "aperture": format!("f/{}", pick_label(&APERTURE_LABELS, camera.aperture)),
            "iso": pick_label(&ISO_LABELS, camera.iso),
            "ev": format!("{:+.1}", camera.ev),
            "wb": pick_label(&WHITE_BALANCE_LABELS, camera.white_balance),
            "aspect": pick_label(&ASPECT_LABELS, camera.aspect),
            "focus": if camera.focused { "AF-S 已合焦" } else { "AF-S" },
            "live": camera.live,
            "file": "",
            "name": "",
            "bytes": 0,
            "values": {
                "shutter": camera.shutter,
                "aperture": camera.aperture,
                "iso": camera.iso,
                "ev": camera.ev,
                "wb": camera.white_balance,
                "aspect": camera.aspect,
            },
            "shots": camera.shots,
        }
    })
}

/// Connect the simulated body. Kept for older callers; new callers use
/// `pc_engine_execute("camera.open", ...)`.
#[no_mangle]
pub extern "C" fn pc_camera_open() -> *mut c_char {
    camera_command("camera.open", &Value::Null)
}

#[no_mangle]
pub extern "C" fn pc_camera_state() -> *mut c_char {
    camera_command("camera.state", &Value::Null)
}

/// `name` is `shutter`, `aperture`, `iso` (0..1) or `ev` (-3..3).
#[no_mangle]
pub extern "C" fn pc_camera_set(name: *const c_char, value: f64) -> *mut c_char {
    if name.is_null() || !value.is_finite() {
        return respond(json!({"ok": false, "error": "bad camera value"}));
    }
    let Ok(name) = (unsafe { CStr::from_ptr(name) }).to_str() else {
        return respond(json!({"ok": false, "error": "name is not UTF-8"}));
    };
    let params = json!({"name": name, "value": value});
    camera_command("camera.set", &params)
}

#[no_mangle]
pub extern "C" fn pc_camera_capture() -> *mut c_char {
    camera_command("camera.capture", &Value::Null)
}

/// Copy the newest live-view JPEG into `out` and return its byte count, or 0
/// when no frame is available. A negative return is `-(required)` when `out`
/// is null or too small, so a caller can size one buffer and retry.
#[no_mangle]
pub extern "C" fn pc_camera_live_frame(out: *mut u8, capacity: usize) -> i64 {
    let frame = match catch_unwind(AssertUnwindSafe(camera_live_frame)) {
        Ok(frame) => frame,
        Err(_) => {
            log_line("camera live frame panicked");
            return -1;
        }
    };
    let Some(frame) = frame else { return 0 };
    if out.is_null() || capacity < frame.len() {
        return -(frame.len() as i64);
    }
    unsafe {
        std::ptr::copy_nonoverlapping(frame.as_ptr(), out, frame.len());
    }
    frame.len() as i64
}

/// Pop the next engine event, or null when the queue is empty. Events use the
/// same `{"ok":true,"result":...}` body with an `"event"` name added.
#[no_mangle]
pub extern "C" fn pc_engine_poll_event() -> *mut c_char {
    // Only the active body's queue may answer. Draining a stale simulated
    // event while a Wi-Fi open is pending would overwrite the pending state.
    if camera_is_remote() {
        let event = with_camera_worker(|worker| camera_mailbox(&worker.mailbox).events.pop_front());
        return match event {
            Some(event) => respond(event),
            None => std::ptr::null_mut(),
        };
    }
    match CAMERA_EVENTS.with(|queue| queue.borrow_mut().pop_front()) {
        Some(event) => respond(event),
        None => std::ptr::null_mut(),
    }
}

// ---------------------------------------------------------------------------
// Deterministic AI job contract (S6-05). This is a contract, not
// inference: a job moves queued -> running -> done on poll and returns
// normalized result-level boxes. Production replaces the body behind the same
// calls with a platform adapter (Vision / ML Kit / MediaPipe) and a mask handle.
// ---------------------------------------------------------------------------

use std::cell::Cell;

#[derive(Clone, Default)]
struct AiRegion {
    label: String,
    x: f64,
    y: f64,
    width: f64,
    height: f64,
    confidence: f64,
}

impl AiRegion {
    fn to_json(&self) -> Value {
        json!({
            "label": self.label,
            "x": self.x, "y": self.y, "width": self.width, "height": self.height,
            "confidence": self.confidence,
        })
    }
}

/// One pose joint, normalized to the document with a top-left origin.
/// `person` groups the joints of one detected person; `label` is the stable
/// platform-neutral name (`left_shoulder`, `left_elbow`, ...).
#[derive(Clone, Default)]
struct AiPoint {
    label: String,
    person: u32,
    x: f64,
    y: f64,
    confidence: f64,
}

impl AiPoint {
    fn to_json(&self) -> Value {
        json!({
            "label": self.label,
            "person": self.person,
            "x": self.x, "y": self.y,
            "confidence": self.confidence,
        })
    }
}

/// A platform mask result: one GRAY8 buffer, 0 = hide, 255 = reveal.
/// The bytes stay in Rust; hosts never pass a mask image back through the UI.
#[derive(Clone)]
struct AiMask {
    width: u32,
    height: u32,
    gray: Vec<u8>,
}

#[derive(Clone)]
struct AiJob {
    id: i64,
    kind: &'static str,
    polls: u32,
    cancelled: bool,
    /// A platform backend (Vision / ML Kit) fills the job through
    /// `pc_ai_job_complete`; the deterministic step counter is only the
    /// mock used before a backend is attached.
    platform: bool,
    finished: bool,
    regions: Vec<AiRegion>,
    points: Vec<AiPoint>,
    mask: Option<AiMask>,
    error: Option<String>,
}

thread_local! {
    static AI_JOBS: RefCell<Vec<AiJob>> = const { RefCell::new(Vec::new()) };
    static AI_NEXT_ID: Cell<i64> = const { Cell::new(1) };
}

fn ai_job_result(job: &AiJob) -> Value {
    let mut result = json!({
        "id": job.id,
        "kind": job.kind,
        "backend": if job.platform { "platform" } else { "mock" },
    });
    if job.cancelled {
        result["state"] = json!("cancelled");
        result["progress"] = json!(0.0);
        result["regions"] = json!([]);
        result["points"] = json!([]);
        return json!({ "ok": true, "result": result });
    }
    if let Some(error) = &job.error {
        result["state"] = json!("failed");
        result["progress"] = json!(0.0);
        result["regions"] = json!([]);
        result["points"] = json!([]);
        result["error"] = json!(error);
        return json!({ "ok": true, "result": result });
    }
    if job.platform {
        let done = job.finished;
        result["state"] = json!(if done { "done" } else { "running" });
        result["progress"] = json!(if done { 1.0 } else { 0.0 });
        result["regions"] = Value::Array(job.regions.iter().map(AiRegion::to_json).collect());
        result["points"] = Value::Array(job.points.iter().map(AiPoint::to_json).collect());
        if let Some(mask) = &job.mask {
            result["mask"] = json!({
                "width": mask.width,
                "height": mask.height,
                "bytes": mask.gray.len(),
            });
        }
        return json!({ "ok": true, "result": result });
    }
    // The mock advances one step per poll.
    let progress = (job.polls as f64 / 3.0).min(1.0);
    let done = job.polls >= 3;
    result["state"] = json!(if done { "done" } else { "running" });
    result["progress"] = json!(progress);
    let boxes: &[(&str, f64, f64, f64, f64, f64)] = match job.kind {
        "face" => &[("face 1", 0.30, 0.22, 0.18, 0.22, 0.97), ("face 2", 0.58, 0.26, 0.15, 0.19, 0.91)],
        "pose" | "subject" => &[("person", 0.22, 0.16, 0.56, 0.78, 0.95)],
        _ => &[("torso", 0.30, 0.42, 0.40, 0.42, 0.93)],
    };
    result["regions"] = if done {
        Value::Array(
            boxes
                .iter()
                .map(|(label, x, y, w, h, confidence)| {
                    json!({
                        "label": label,
                        "x": x, "y": y, "width": w, "height": h,
                        "confidence": confidence,
                    })
                })
                .collect(),
        )
    } else {
        json!([])
    };
    // The mock pose carries a small skeleton so the overlay can be checked on
    // simulators where Vision/ML Kit pose has no inference context. The
    // coordinates sit inside the mock person box above.
    let points: &[(&str, f64, f64, f64)] = if job.kind == "pose" {
        &[
            ("nose", 0.5000, 0.3160, 0.96),
            ("neck", 0.5000, 0.3940, 0.95),
            ("left_shoulder", 0.4160, 0.4330, 0.94),
            ("right_shoulder", 0.5840, 0.4330, 0.94),
            ("left_elbow", 0.3768, 0.5344, 0.91),
            ("right_elbow", 0.6232, 0.5344, 0.91),
            ("left_wrist", 0.3488, 0.6280, 0.88),
            ("right_wrist", 0.6512, 0.6280, 0.88),
            ("root", 0.5000, 0.5890, 0.95),
            ("left_hip", 0.4552, 0.6124, 0.93),
            ("right_hip", 0.5448, 0.6124, 0.93),
            ("left_knee", 0.4440, 0.7450, 0.89),
            ("right_knee", 0.5560, 0.7450, 0.89),
            ("left_ankle", 0.4328, 0.8776, 0.84),
            ("right_ankle", 0.5672, 0.8776, 0.84),
        ]
    } else {
        &[]
    };
    result["points"] = if done {
        Value::Array(
            points
                .iter()
                .map(|(label, x, y, confidence)| {
                    json!({
                        "label": label, "person": 0,
                        "x": x, "y": y, "confidence": confidence,
                    })
                })
                .collect(),
        )
    } else {
        json!([])
    };
    json!({ "ok": true, "result": result })
}

/// Start a job. `params` may carry `{"backend":"platform"}`, which leaves the
/// job running until the host fills it with `pc_ai_job_complete`; the default
/// (or `"mock"`) is the deterministic three-poll contract. Returns the id, or
/// a negative error code.
#[no_mangle]
pub extern "C" fn pc_ai_job_start(kind: *const c_char, params: *const c_char) -> i64 {
    if kind.is_null() {
        return -2;
    }
    let Ok(kind) = (unsafe { CStr::from_ptr(kind) }).to_str() else {
        return -3;
    };
    let kind: &'static str = match kind {
        "face" => "face",
        "pose" => "pose",
        "torso" => "torso",
        "subject" => "subject",
        _ => return -4,
    };
    let mut platform = false;
    if !params.is_null() {
        let Ok(text) = (unsafe { CStr::from_ptr(params) }).to_str() else {
            return -3;
        };
        if let Ok(value) = serde_json::from_str::<Value>(text) {
            platform = value.get("backend").and_then(Value::as_str) == Some("platform");
        }
    }
    AI_JOBS.with(|jobs| {
        let id = AI_NEXT_ID.with(|next| {
            let id = next.get();
            next.set(id + 1);
            id
        });
        jobs.borrow_mut().push(AiJob {
            id,
            kind,
            polls: 0,
            cancelled: false,
            platform,
            finished: false,
            regions: Vec::new(),
            points: Vec::new(),
            mask: None,
            error: None,
        });
        log_line(&format!("ai job {id} started: {kind} ({})", if platform { "platform backend" } else { "mock" }));
        id
    })
}

fn ai_job_snapshot(id: i64, f: impl FnOnce(&mut AiJob)) -> *mut c_char {
    AI_JOBS.with(|jobs| {
        let mut jobs = jobs.borrow_mut();
        let Some(job) = jobs.iter_mut().find(|job| job.id == id) else {
            return respond(json!({ "ok": false, "error": "no such job" }));
        };
        f(job);
        respond(ai_job_result(job))
    })
}

/// Advance the mock one step and return the snapshot; a platform job is not
/// advanced by polling and shows what the backend has delivered.
#[no_mangle]
pub extern "C" fn pc_ai_job_poll(id: i64) -> *mut c_char {
    ai_job_snapshot(id, |job| {
        if !job.platform && !job.cancelled && job.polls < 3 {
            job.polls += 1;
        }
    })
}

#[no_mangle]
pub extern "C" fn pc_ai_job_cancel(id: i64) -> *mut c_char {
    let reply = ai_job_snapshot(id, |job| {
        job.cancelled = true;
        job.regions.clear();
        job.points.clear();
        job.mask = None;
    });
    log_line(&format!("ai job {id} cancelled"));
    reply
}

/// The platform backend (Vision on iOS, ML Kit on Android) delivers normalized
/// boxes. `json` is `{"regions":[{"label","x","y","width","height",
/// "confidence"}]}` in document coordinates, origin at the top left.
/// Parse the `regions` array a platform backend returns, in document
/// coordinates, origin at the top left.
fn parse_regions(text: &str) -> Result<Vec<AiRegion>, String> {
    let parsed = serde_json::from_str::<Value>(text).map_err(|error| format!("bad result json: {error}"))?;
    let mut regions = Vec::new();
    for item in parsed.get("regions").and_then(Value::as_array).map(Vec::as_slice).unwrap_or(&[]) {
        let number = |key: &str| item.get(key).and_then(Value::as_f64).filter(|v| v.is_finite());
        let (Some(x), Some(y), Some(width), Some(height)) = (number("x"), number("y"), number("width"), number("height")) else {
            return Err("a region needs finite x, y, width, height".to_string());
        };
        if width <= 0.0 || height <= 0.0 {
            return Err("a region needs a positive width and height".to_string());
        }
        regions.push(AiRegion {
            label: item.get("label").and_then(Value::as_str).unwrap_or("region").to_string(),
            x: x.clamp(0.0, 1.0),
            y: y.clamp(0.0, 1.0),
            width: width.clamp(0.0, 1.0),
            height: height.clamp(0.0, 1.0),
            confidence: number("confidence").unwrap_or(1.0).clamp(0.0, 1.0),
        });
        if regions.len() >= 64 {
            break;
        }
    }
    Ok(regions)
}

/// Parse the optional `points` array of a pose result. A region-only result
/// (face, torso, subject) simply has no points.
fn parse_points(text: &str) -> Result<Vec<AiPoint>, String> {
    let parsed = serde_json::from_str::<Value>(text).map_err(|error| format!("bad result json: {error}"))?;
    let mut points = Vec::new();
    for item in parsed.get("points").and_then(Value::as_array).map(Vec::as_slice).unwrap_or(&[]) {
        let number = |key: &str| item.get(key).and_then(Value::as_f64).filter(|v| v.is_finite());
        let (Some(x), Some(y)) = (number("x"), number("y")) else {
            return Err("a point needs finite x and y".to_string());
        };
        points.push(AiPoint {
            label: item.get("label").and_then(Value::as_str).unwrap_or("point").to_string(),
            person: item.get("person").and_then(Value::as_u64).unwrap_or(0).min(63) as u32,
            x: x.clamp(0.0, 1.0),
            y: y.clamp(0.0, 1.0),
            confidence: number("confidence").unwrap_or(1.0).clamp(0.0, 1.0),
        });
        if points.len() >= 128 {
            break;
        }
    }
    Ok(points)
}

#[no_mangle]
pub extern "C" fn pc_ai_job_complete(id: i64, json_text: *const c_char) -> *mut c_char {
    if json_text.is_null() {
        return respond(json!({ "ok": false, "error": "no result json" }));
    }
    let Ok(text) = (unsafe { CStr::from_ptr(json_text) }).to_str() else {
        return respond(json!({ "ok": false, "error": "result is not UTF-8" }));
    };
    let regions = match parse_regions(text) {
        Ok(regions) => regions,
        Err(error) => return respond(json!({ "ok": false, "error": error })),
    };
    let points = match parse_points(text) {
        Ok(points) => points,
        Err(error) => return respond(json!({ "ok": false, "error": error })),
    };
    let (count, point_count) = (regions.len(), points.len());
    let reply = ai_job_snapshot(id, |job| {
        job.platform = true;
        job.finished = true;
        job.regions = regions;
        job.points = points;
        job.error = None;
        job.cancelled = false;
    });
    log_line(&format!("ai job {id} completed with {count} region(s) and {point_count} point(s)"));
    reply
}

/// Complete a job with a mask result: normalized regions plus a GRAY8 mask
/// (0 = hide, 255 = reveal), row-major, at any resolution. The bytes are copied
/// into the job and never travel back through the UI.
#[no_mangle]
pub extern "C" fn pc_ai_job_complete_mask(id: i64, json_text: *const c_char, width: u32, height: u32, data: *const u8, len: usize) -> *mut c_char {
    if data.is_null() || width == 0 || height == 0 {
        return respond(json!({ "ok": false, "error": "a mask needs a buffer and a non-zero size" }));
    }
    let needed = width as usize * height as usize;
    if needed > 64 * 1024 * 1024 {
        return respond(json!({ "ok": false, "error": "mask is larger than 64 MB" }));
    }
    if len < needed {
        return respond(json!({ "ok": false, "error": format!("mask has {len} bytes, needs {needed}") }));
    }
    // SAFETY: the caller guarantees `data` is readable for `len >= needed` bytes.
    let gray = unsafe { std::slice::from_raw_parts(data, needed) }.to_vec();
    let mut regions = Vec::new();
    let mut points = Vec::new();
    if !json_text.is_null() {
        let Ok(text) = (unsafe { CStr::from_ptr(json_text) }).to_str() else {
            return respond(json!({ "ok": false, "error": "result is not UTF-8" }));
        };
        match parse_regions(text) {
            Ok(parsed) => regions = parsed,
            Err(error) => return respond(json!({ "ok": false, "error": error })),
        }
        match parse_points(text) {
            Ok(parsed) => points = parsed,
            Err(error) => return respond(json!({ "ok": false, "error": error })),
        }
    }
    let foreground = gray.iter().filter(|value| **value >= 128).count();
    let coverage = foreground as f64 / needed as f64;
    let count = regions.len();
    let reply = ai_job_snapshot(id, |job| {
        job.platform = true;
        job.finished = true;
        job.regions = regions;
        job.points = points;
        job.mask = Some(AiMask { width, height, gray });
        job.error = None;
        job.cancelled = false;
    });
    log_line(&format!("ai job {id} completed with {count} region(s) and a {width}x{height} mask ({:.1}% foreground)", coverage * 100.0));
    reply
}

/// Scale a job's mask to `bounds` as a GRAY8 surface. Rows are filled in
/// bands so a 24 MP canvas never needs its full f32 buffer next to the
/// surface.
fn mask_surface(mask: &AiMask, bounds: photocraft_doc::Rect) -> photocraft_doc::Surface {
    let (width, height) = (bounds.width(), bounds.height());
    let mut surface = photocraft_doc::Surface::with_default(photocraft_doc::PixelFormat::GRAY8, &[0.0]);
    const BAND: u32 = 256;
    let mut y0 = 0;
    while y0 < height {
        let rows = (height - y0).min(BAND);
        let mut values = Vec::with_capacity((width * rows) as usize);
        for y in y0..y0 + rows {
            let sy = (y as u64 * mask.height as u64 / height as u64).min(mask.height as u64 - 1) as u32;
            for x in 0..width {
                let sx = (x as u64 * mask.width as u64 / width as u64).min(mask.width as u64 - 1) as u32;
                values.push(mask.gray[(sy * mask.width + sx) as usize] as f32 / 255.0);
            }
        }
        surface.write_region(photocraft_doc::Rect::new(bounds.x0, bounds.y0 + y0 as i32, bounds.x1, bounds.y0 + (y0 + rows) as i32), &values);
        y0 += rows;
    }
    surface
}

/// Apply a job's mask to a layer as a pixel mask, scaled to the document
/// canvas. Pass `layer_id` 0 for the active layer. The mask then renders
/// through the normal compositor, so the canvas shows the cutout and no mask
/// pixels pass through UI state. The mask is an undoable edit (P-071).
#[no_mangle]
pub extern "C" fn pc_ai_job_apply_mask(id: i64, layer_id: u64) -> *mut c_char {
    let mask = AI_JOBS.with(|jobs| jobs.borrow().iter().find(|job| job.id == id).and_then(|job| job.mask.clone()));
    let Some(mask) = mask else {
        return respond(json!({ "ok": false, "error": "job has no mask" }));
    };
    let outcome = catch_unwind(AssertUnwindSafe(|| -> Result<Value, String> {
        let (target, doc_width, doc_height) = SESSION.with(|slot| {
            let mut slot = slot.borrow_mut();
            let session = slot.as_mut().ok_or_else(|| "engine not created".to_string())?;
            let (target, bounds) = {
                let state = session.active().ok_or_else(|| "no active document".to_string())?;
                let target =
                    if layer_id != 0 { photocraft_doc::LayerId(layer_id) } else { state.active_layer().ok_or_else(|| "no active layer".to_string())? };
                (target, state.doc.bounds())
            };
            let (width, height) = (bounds.width(), bounds.height());
            if width <= 0 || height <= 0 {
                return Err("empty document canvas".to_string());
            }
            let surface = mask_surface(&mask, bounds);
            session
                .edit("Add Layer Mask", |doc, _| {
                    let layer = doc.layer_mut(target).ok_or_else(|| photocraft_engine::EngineError::Other(format!("no such layer: {}", target.0)))?;
                    layer.mask = Some(photocraft_doc::LayerMask { surface, enabled: true, linked: true, density: 1.0, feather: 0.0 });
                    Ok(())
                })
                .map_err(|error| error.to_string())?;
            Ok((target.0, width, height))
        })?;
        Ok(json!({
            "ok": true,
            "result": {
                "layer": target,
                "width": doc_width,
                "height": doc_height,
                "maskWidth": mask.width,
                "maskHeight": mask.height,
            }
        }))
    }));
    match outcome {
        Ok(Ok(value)) => {
            // The document changed outside a command; the navigation proxy
            // must not keep the unmasked composite.
            RENDER.with(|slot| {
                if let Some(state) = slot.borrow_mut().as_mut() {
                    state.invalidate_proxy();
                }
            });
            log_line(&format!("ai job {id} mask applied to layer {}", mask_layer_id(&value)));
            respond(value)
        }
        Ok(Err(error)) => respond(json!({ "ok": false, "error": error })),
        Err(_) => respond(json!({ "ok": false, "error": "engine panicked" })),
    }
}

/// Write a normalized mask into the document selection as one undoable edit.
/// The mask is scaled to the active document; no mask pixels return to the UI.
fn apply_selection_mask(mask: &AiMask, edit_name: &str) -> Result<Value, String> {
    catch_unwind(AssertUnwindSafe(|| -> Result<Value, String> {
        let (width, height) = SESSION.with(|slot| {
            let mut slot = slot.borrow_mut();
            let session = slot.as_mut().ok_or_else(|| "engine not created".to_string())?;
            let bounds = session.active().ok_or_else(|| "no active document".to_string())?.doc.bounds();
            let (width, height) = (bounds.width(), bounds.height());
            if width <= 0 || height <= 0 {
                return Err("empty document canvas".to_string());
            }
            let surface = mask_surface(mask, bounds);
            session
                .edit(edit_name, |doc, _| {
                    doc.selection = Some(surface);
                    Ok(())
                })
                .map_err(|error| error.to_string())?;
            Ok((width, height))
        })?;
        Ok(json!({
            "ok": true,
            "result": {
                "selection": true,
                "width": width,
                "height": height,
                "maskWidth": mask.width,
                "maskHeight": mask.height,
            }
        }))
    }))
    .map_err(|_| "engine panicked".to_string())?
}

fn clear_proxy_after_mask_change() {
    // The mask lands in the document, not the composite cache.
    RENDER.with(|slot| {
        if let Some(state) = slot.borrow_mut().as_mut() {
            state.invalidate_proxy();
        }
    });
}

/// Apply a job's mask as the document selection, scaled to the canvas.
/// The selection is an undoable "Select Subject" edit, so an adjustment that
/// follows is limited to the person even though the mask came from the
/// platform model rather than the engine's own select-subject heuristic.
#[no_mangle]
pub extern "C" fn pc_ai_job_apply_selection(id: i64) -> *mut c_char {
    let mask = AI_JOBS.with(|jobs| jobs.borrow().iter().find(|job| job.id == id).and_then(|job| job.mask.clone()));
    let Some(mask) = mask else {
        return respond(json!({ "ok": false, "error": "job has no mask" }));
    };
    match apply_selection_mask(&mask, "Select Subject") {
        Ok(value) => {
            clear_proxy_after_mask_change();
            log_line(&format!("ai job {id} mask applied as the document selection"));
            respond(value)
        }
        Err(error) => respond(json!({ "ok": false, "error": error })),
    }
}

/// The AI mask generated for a detected region is a soft-edged shape at a
/// fixed normalized resolution. It is scaled by `mask_surface` exactly like a
/// model mask, so the document selection path stays one implementation.
const AI_REGION_MASK_SIDE: u32 = 1024;

fn smoothstep(value: f64) -> f64 {
    let t = value.clamp(0.0, 1.0);
    t * t * (3.0 - 2.0 * t)
}

/// Turn one detected region into a selection mask: an ellipse for a face and
/// a soft-edged rectangle for a person/torso. The mask is normalized to the
/// document, so it does not depend on the preview size.
fn region_selection_mask(region: &AiRegion) -> Result<AiMask, String> {
    let side = AI_REGION_MASK_SIDE;
    let x0 = (region.x.clamp(0.0, 1.0) * side as f64).floor() as u32;
    let y0 = (region.y.clamp(0.0, 1.0) * side as f64).floor() as u32;
    let x1 = ((region.x + region.width).clamp(0.0, 1.0) * side as f64).ceil() as u32;
    let y1 = ((region.y + region.height).clamp(0.0, 1.0) * side as f64).ceil() as u32;
    if x1 <= x0 + 1 || y1 <= y0 + 1 {
        return Err("AI region is outside the canvas".to_string());
    }
    let mut gray = vec![0u8; (side * side) as usize];
    let is_face = region.label.eq_ignore_ascii_case("face");
    let cx = (x0 as f64 + x1 as f64) * 0.5;
    let cy = (y0 as f64 + y1 as f64) * 0.5;
    let rx = (x1 - x0) as f64 * 0.5;
    let ry = (y1 - y0) as f64 * 0.5;
    let feather_x = ((x1 - x0) as f64 * 0.045).max(2.0);
    let feather_y = ((y1 - y0) as f64 * 0.045).max(2.0);
    for y in y0..y1 {
        for x in x0..x1 {
            let alpha = if is_face {
                let nx = (x as f64 + 0.5 - cx) / rx;
                let ny = (y as f64 + 0.5 - cy) / ry;
                let d2 = nx * nx + ny * ny;
                // Keep the central face solid and fade the last 12% of the
                // radius, so the selection follows a face rather than its box.
                smoothstep((1.0 - d2) / 0.12)
            } else {
                let dx = (x as f64 + 0.5 - x0 as f64).min(x1 as f64 - (x as f64 + 0.5));
                let dy = (y as f64 + 0.5 - y0 as f64).min(y1 as f64 - (y as f64 + 0.5));
                smoothstep(dx.min(dy) / feather_x.min(feather_y))
            };
            if alpha > 0.0 {
                gray[(y * side + x) as usize] = (alpha * 255.0).round() as u8;
            }
        }
    }
    Ok(AiMask { width: side, height: side, gray })
}

/// Turn one result row into the document selection. The host sends the row
/// index it drew; no pixels cross the ABI.
#[no_mangle]
pub extern "C" fn pc_ai_job_apply_region_selection(id: i64, index: u32) -> *mut c_char {
    let region = AI_JOBS.with(|jobs| jobs.borrow().iter().find(|job| job.id == id).and_then(|job| job.regions.get(index as usize).cloned()));
    let Some(region) = region else {
        return respond(json!({ "ok": false, "error": "no such AI region" }));
    };
    let mask = match region_selection_mask(&region) {
        Ok(mask) => mask,
        Err(error) => return respond(json!({ "ok": false, "error": error })),
    };
    match apply_selection_mask(&mask, "Select AI Region") {
        Ok(mut value) => {
            clear_proxy_after_mask_change();
            value["result"]["region"] = json!(index);
            value["result"]["label"] = json!(region.label);
            log_line(&format!("ai job {id} region {index} ({}) applied as the document selection", region.label));
            respond(value)
        }
        Err(error) => respond(json!({ "ok": false, "error": error })),
    }
}

fn mask_layer_id(value: &Value) -> u64 {
    value.get("result").and_then(|result| result.get("layer")).and_then(Value::as_u64).unwrap_or(0)
}

/// Report a backend failure; the panel shows it instead of an empty success.
#[no_mangle]
pub extern "C" fn pc_ai_job_fail(id: i64, message: *const c_char) -> *mut c_char {
    let text =
        if message.is_null() { "backend failed".to_string() } else { (unsafe { CStr::from_ptr(message) }).to_str().unwrap_or("backend failed").to_string() };
    let reply = ai_job_snapshot(id, |job| {
        job.platform = true;
        job.error = Some(text.clone());
        job.regions.clear();
        job.points.clear();
    });
    log_line(&format!("ai job {id} failed: {text}"));
    reply
}

/// The RGBA8 size a platform AI backend must allocate, from the active
/// document's canvas. Cheap: this does not render.
#[no_mangle]
pub extern "C" fn pc_ai_snapshot_size(out_width: *mut u32, out_height: *mut u32) -> i64 {
    let size = SESSION.with(|slot| {
        let slot = slot.borrow();
        let Some(session) = slot.as_ref() else {
            return Err("engine not created".to_string());
        };
        let state = session.active().ok_or_else(|| "no active document".to_string())?;
        Ok(state.doc.size)
    });
    match size {
        Ok(size) => {
            unsafe {
                if !out_width.is_null() {
                    *out_width = size.width;
                }
                if !out_height.is_null() {
                    *out_height = size.height;
                }
            }
            i64::from(size.width) * i64::from(size.height) * 4
        }
        Err(error) => {
            log_line(&format!("ai snapshot size error: {error}"));
            -1
        }
    }
}

/// Render the active document to RGBA8 for a platform AI backend and report
/// its size. Returns the byte count or a negative error code; the caller
/// allocates `capacity` bytes.
#[no_mangle]
pub extern "C" fn pc_ai_snapshot(out: *mut u8, capacity: usize, out_width: *mut u32, out_height: *mut u32) -> i64 {
    let outcome = catch_unwind(AssertUnwindSafe(|| -> Result<(Vec<u8>, u32, u32), String> { render_active_rgba8() }));
    match outcome {
        Ok(Ok((bytes, width, height))) => {
            if out.is_null() || capacity < bytes.len() {
                return -(bytes.len() as i64);
            }
            unsafe {
                std::ptr::copy_nonoverlapping(bytes.as_ptr(), out, bytes.len());
                if !out_width.is_null() {
                    *out_width = width;
                }
                if !out_height.is_null() {
                    *out_height = height;
                }
            }
            bytes.len() as i64
        }
        Ok(Err(error)) => {
            log_line(&format!("ai snapshot error: {error}"));
            -1
        }
        Err(_) => {
            log_line("ai snapshot panicked");
            -5
        }
    }
}

/// Write the active document's `.pcraft` bytes to a writable descriptor
/// (Android SAF `CreateDocument`). The descriptor is duplicated for the call;
/// the caller keeps ownership of its own.
#[no_mangle]
pub extern "C" fn pc_engine_save_pcraft_fd(fd: i32) -> i32 {
    ffi_result(|| {
        #[cfg(unix)]
        {
            use std::io::Write;
            use std::os::fd::BorrowedFd;
            if fd < 0 {
                return Err(format!("bad fd {fd}"));
            }
            let doc = active_doc()?;
            let started = std::time::Instant::now();
            let bytes = photocraft_format::save_to_bytes(&doc, &Default::default()).map_err(|e| format!("pcraft save: {e}"))?;
            // SAFETY: the caller keeps the descriptor open for the duration of this call.
            let borrowed = unsafe { BorrowedFd::borrow_raw(fd) };
            let owned = borrowed.try_clone_to_owned().map_err(|e| format!("dup fd: {e}"))?;
            let mut file = std::fs::File::from(owned);
            file.write_all(&bytes).map_err(|e| format!("write fd: {e}"))?;
            file.flush().ok();
            log_line(&format!("save pcraft ok {} bytes in {} ms: fd:{fd}", bytes.len(), started.elapsed().as_millis()));
            Ok(())
        }
        #[cfg(not(unix))]
        {
            let _ = fd;
            Err("fd save is only implemented on unix targets".to_string())
        }
    })
}

/// Same save to a real path, for hosts that have one (iOS Documents, tests).
#[no_mangle]
pub extern "C" fn pc_engine_save_pcraft_path(path: *const c_char) -> i32 {
    ffi_result(|| {
        if path.is_null() {
            return Err("null path".to_string());
        }
        let path = unsafe { CStr::from_ptr(path) }.to_str().map_err(|_| "path is not UTF-8".to_string())?.to_owned();
        let doc = active_doc()?;
        let started = std::time::Instant::now();
        let bytes = photocraft_format::save_to_bytes(&doc, &Default::default()).map_err(|e| format!("pcraft save: {e}"))?;
        std::fs::write(&path, &bytes).map_err(|e| format!("write {path}: {e}"))?;
        log_line(&format!("save pcraft ok {} bytes in {} ms: {path}", bytes.len(), started.elapsed().as_millis()));
        Ok(())
    })
}

/// Deliberately writes through a null pointer so the crash report has a
/// native frame inside this library. Used to validate symbolication (S1-12).
#[no_mangle]
pub extern "C" fn pc_engine_crash_probe() {
    log_line("crash probe: writing through null");
    // SAFETY: never safe; this is the point of the probe.
    unsafe { std::ptr::write_volatile(std::ptr::null_mut::<u32>(), 0xDEAD_BEEF) }
}

#[no_mangle]
pub extern "C" fn pc_engine_string_free(text: *mut c_char) {
    if !text.is_null() {
        drop(unsafe { CString::from_raw(text) });
    }
}

#[no_mangle]
pub extern "C" fn pc_engine_render_probe() -> *mut c_char {
    let outcome = catch_unwind(AssertUnwindSafe(|| -> Result<Value, String> {
        let doc = SESSION.with(|slot| {
            let slot = slot.borrow();
            let Some(session) = slot.as_ref() else {
                return Err("engine not created".to_string());
            };
            session.active().map(|state| state.doc.clone()).ok_or_else(|| "no active document".to_string())
        })?;
        render_document(doc.as_ref())
    }));
    match outcome {
        Ok(Ok(value)) => {
            log_line(&format!("render probe ok: {value}"));
            respond(value)
        }
        Ok(Err(error)) => {
            log_line(&format!("render probe error: {error}"));
            respond(json!({"ok": false, "error": error}))
        }
        Err(_) => respond(json!({"ok": false, "error": "render probe panicked"})),
    }
}

#[derive(Debug)]
struct AndroidDisplay;

impl raw_window_handle::HasDisplayHandle for AndroidDisplay {
    fn display_handle(&self) -> Result<raw_window_handle::DisplayHandle<'_>, raw_window_handle::HandleError> {
        // SAFETY: the Android display handle is a unit handle with no borrowed data.
        Ok(unsafe {
            raw_window_handle::DisplayHandle::borrow_raw(raw_window_handle::RawDisplayHandle::Android(raw_window_handle::AndroidDisplayHandle::new()))
        })
    }
}

fn render_pixels(doc: &photocraft_doc::Document) -> Result<(Vec<[f32; 4]>, u32, u32, String, u128), String> {
    use std::time::Instant;
    let started = Instant::now();
    #[cfg(target_os = "android")]
    let mut desc = wgpu::InstanceDescriptor::new_with_display_handle(Box::new(AndroidDisplay));
    #[cfg(not(target_os = "android"))]
    let mut desc = wgpu::InstanceDescriptor::new_without_display_handle();
    #[cfg(target_os = "android")]
    {
        desc.backends = wgpu::Backends::VULKAN | wgpu::Backends::GL;
    }
    #[cfg(target_os = "ios")]
    {
        desc.backends = wgpu::Backends::METAL;
    }
    let instance = wgpu::Instance::new(desc);
    let adapter = pollster::block_on(instance.request_adapter(&wgpu::RequestAdapterOptions {
        power_preference: wgpu::PowerPreference::HighPerformance,
        compatible_surface: None,
        force_fallback_adapter: false,
        apply_limit_buckets: false,
    }))
    .map_err(|e| format!("request_adapter: {e}"))?;
    let info = adapter.get_info();
    let (device, queue) = pollster::block_on(adapter.request_device(&wgpu::DeviceDescriptor {
        label: Some("photocraft_ffi_probe"),
        required_features: wgpu::Features::empty(),
        required_limits: adapter.limits(),
        ..Default::default()
    }))
    .map_err(|e| format!("request_device: {e}"))?;

    let acc = photocraft_gpu::Compositor::preferred_acc_format(&adapter);
    let mut compositor = photocraft_gpu::Compositor::try_new_with_format(&device, acc).map_err(|e| format!("compositor: {e}"))?;
    let bounds = doc.bounds();
    let rect = photocraft_geom::Rect::from_xywh(0, 0, bounds.width(), bounds.height());
    let pixels = photocraft_gpu::readback::render_to_vec(&mut compositor, &device, &queue, doc, rect).map_err(|e| format!("render: {e}"))?;
    Ok((pixels, bounds.width(), bounds.height(), info.name, started.elapsed().as_millis()))
}

fn render_document(doc: &photocraft_doc::Document) -> Result<Value, String> {
    let (pixels, w, h, adapter, ms) = render_pixels(doc)?;
    let w = w as usize;
    let h = h as usize;
    let sample = |x: usize, y: usize| {
        let p = pixels[y * w + x];
        [p[0], p[1], p[2], p[3]]
    };
    Ok(json!({
        "ok": true,
        "adapter": adapter,
        "size": [w, h],
        "top_left": sample(0, 0),
        "center": sample(w / 2, h / 2),
        "ms": ms,
    }))
}

/// Render the active document to tightly packed RGBA8. Returns the byte count,
/// or a negative error code when `out` is null or too small.
/// Composite the active document to rows of RGBA8. One wgpu device is
/// created per call; this is the readback path for CPU consumers (AI
/// snapshots, probes), never the on-screen frame path.
fn render_active_rgba8() -> Result<(Vec<u8>, u32, u32), String> {
    let doc = SESSION.with(|slot| {
        let slot = slot.borrow();
        let Some(session) = slot.as_ref() else {
            return Err("engine not created".to_string());
        };
        session.active().map(|state| state.doc.clone()).ok_or_else(|| "no active document".to_string())
    })?;
    let (pixels, w, h, _, _) = render_pixels(doc.as_ref())?;
    let needed = w as usize * h as usize * 4;
    let mut bytes = Vec::with_capacity(needed);
    for p in &pixels {
        for channel in p {
            bytes.push((channel.clamp(0.0, 1.0) * 255.0 + 0.5) as u8);
        }
    }
    Ok((bytes, w, h))
}

/// Composite the active document at full size, encode a JPEG and write it to
/// `path`. Returns the byte count or a negative error code. The platform then
/// publishes the file to its photo library; the engine never touches the
/// library itself.
#[no_mangle]
pub extern "C" fn pc_engine_export_jpeg(path: *const c_char) -> i64 {
    let outcome = catch_unwind(AssertUnwindSafe(|| -> Result<i64, String> {
        if path.is_null() {
            return Err("path is null".to_string());
        }
        // SAFETY: the caller passes a NUL-terminated string for this call.
        let path = unsafe { CStr::from_ptr(path) }.to_str().map_err(|error| format!("path: {error}"))?;
        let (bytes, width, height) = render_active_rgba8()?;
        let image = photocraft_codecs::Image::from_raw(
            width,
            height,
            photocraft_codecs::ChannelLayout::Rgba,
            photocraft_codecs::SampleType::U8,
            bytes,
        )
        .map_err(|error| format!("image: {error}"))?;
        let mut options = photocraft_codecs::EncodeOptions::default();
        options.jpeg_quality = 92;
        let jpeg = photocraft_codecs::encode(&image, photocraft_codecs::Format::Jpeg, &options)
            .map_err(|error| format!("encode: {error}"))?;
        std::fs::write(path, &jpeg).map_err(|error| format!("write {path}: {error}"))?;
        Ok(jpeg.len() as i64)
    }));
    match outcome {
        Ok(Ok(bytes)) => bytes,
        Ok(Err(error)) => {
            log_line(&format!("export jpeg error: {error}"));
            -1
        }
        Err(_) => {
            log_line("export jpeg panicked");
            -5
        }
    }
}

#[no_mangle]
pub extern "C" fn pc_engine_render_rgba8(out: *mut u8, capacity: usize) -> i64 {
    let outcome = catch_unwind(AssertUnwindSafe(|| -> Result<i64, String> {
        let (bytes, _, _) = render_active_rgba8()?;
        if out.is_null() || capacity < bytes.len() {
            return Err(format!("buffer too small: need {} bytes", bytes.len()));
        }
        // SAFETY: the caller guarantees `out` is writable for `capacity` bytes,
        // and `bytes.len() <= capacity` was checked above.
        unsafe { std::ptr::copy_nonoverlapping(bytes.as_ptr(), out, bytes.len()) };
        Ok(bytes.len() as i64)
    }));
    match outcome {
        Ok(Ok(bytes)) => bytes,
        Ok(Err(error)) => {
            log_line(&format!("render_rgba8 error: {error}"));
            -1
        }
        Err(_) => {
            log_line("render_rgba8 panicked");
            -5
        }
    }
}

#[no_mangle]
pub extern "C" fn pc_engine_destroy() {
    let _ = catch_unwind(AssertUnwindSafe(|| {
        SESSION.with(|slot| {
            *slot.borrow_mut() = None;
            invalidate_render_proxy();
        })
    }));
}

/// Pin the BufferQueue to the pixel size the engine draws in. A TextureView
/// otherwise leaves its SurfaceTexture at the window size and stretches it to
/// the view, which squashes the composited frame.
#[cfg(target_os = "android")]
fn set_buffers_geometry(window: *mut std::ffi::c_void, width: u32, height: u32) {
    unsafe extern "C" {
        fn ANativeWindow_setBuffersGeometry(window: *mut std::ffi::c_void, width: i32, height: i32, format: i32) -> i32;
    }
    // WINDOW_FORMAT_RGBA_8888. Only the buffer size matters here; the surface
    // configuration still chooses the actual swapchain format.
    const WINDOW_FORMAT_RGBA_8888: i32 = 1;
    let rc = unsafe { ANativeWindow_setBuffersGeometry(window, width as i32, height as i32, WINDOW_FORMAT_RGBA_8888) };
    if rc != 0 {
        log_line(&format!("setBuffersGeometry {width}x{height} failed: {rc}"));
    }
}

fn ffi_result(f: impl FnOnce() -> Result<(), String>) -> i32 {
    match catch_unwind(AssertUnwindSafe(f)) {
        Ok(Ok(())) => 0,
        Ok(Err(error)) => {
            log_line(&format!("ffi error: {error}"));
            -1
        }
        Err(_) => {
            log_line("ffi panicked");
            -5
        }
    }
}

fn summarize(value: &Value) -> String {
    let mut text = value.to_string();
    if text.len() > 240 {
        text.truncate(240);
        text.push('…');
    }
    text
}

// ---------------------------------------------------------------------------
// Zero-readback presentation: the engine composites straight into the Android
// surface. The compositor hands each finished chunk to the sink; the sink
// draws that chunk into the surface texture.
// ---------------------------------------------------------------------------

struct ProxyTexture {
    texture: wgpu::Texture,
    width: u32,
    height: u32,
    // Presenter resources are tied to the texture, not the frame: a pan or
    // zoom only rewrites the uniform, so navigation creates no GPU objects.
    buffer: wgpu::Buffer,
    bind_group: wgpu::BindGroup,
}

/// Navigation viewport: 1.0 fits the document, pan is in surface pixels.
#[derive(Clone, Copy)]
struct Viewport {
    zoom: f32,
    pan_x: f32,
    pan_y: f32,
}

impl Default for Viewport {
    fn default() -> Self {
        Self { zoom: 1.0, pan_x: 0.0, pan_y: 0.0 }
    }
}

/// Thread-safe copy of the surface metrics needed to map document points to
/// the canvas. The wgpu render state is thread-local (it owns a raw window
/// handle); UI overlays still need the transform from the UI thread, so this
/// plain snapshot is updated on attach/resize/viewport and read anywhere.
#[derive(Clone, Copy)]
struct SurfaceMetrics {
    width: f32,
    height: f32,
    viewport: Viewport,
}

static SURFACE_METRICS: std::sync::Mutex<Option<SurfaceMetrics>> = std::sync::Mutex::new(None);

fn set_metrics(update: impl FnOnce(&mut SurfaceMetrics)) {
    if let Ok(mut guard) = SURFACE_METRICS.lock() {
        if let Some(metrics) = guard.as_mut() {
            update(metrics);
        }
    }
}

fn clear_metrics() {
    if let Ok(mut guard) = SURFACE_METRICS.lock() {
        if guard.is_some() {
            log_line("metrics cleared");
        }
        *guard = None;
    }
}

/// Fit the document, apply the zoom, then offset by the pan. Shared by the
/// full-resolution and proxy present paths so a zoom means the same thing in
/// both.
fn view_transform(surface_w: f32, surface_h: f32, bounds: photocraft_geom::Rect, viewport: Viewport) -> (f32, f32, f32) {
    let doc_w = (bounds.width() as f32).max(1.0);
    let doc_h = (bounds.height() as f32).max(1.0);
    let fit = (surface_w / doc_w).min(surface_h / doc_h);
    let scale = fit * viewport.zoom.clamp(0.05, 16.0);
    let origin_x = (surface_w - doc_w * scale) * 0.5 + viewport.pan_x;
    let origin_y = (surface_h - doc_h * scale) * 0.5 + viewport.pan_y;
    (scale, origin_x, origin_y)
}

struct RenderState {
    // The device outlives the window: rotation and panel switches replace the
    // surface but keep the adapter, compiled pipelines and navigation proxy.
    instance: wgpu::Instance,
    adapter: wgpu::Adapter,
    surface: Option<wgpu::Surface<'static>>,
    // The ANativeWindow behind the surface, so a resize can pin the BufferQueue
    // to the new pixel size. The delegate detaches before Android releases it.
    window: *mut std::ffi::c_void,
    backend: wgpu::Backend,
    device: wgpu::Device,
    queue: wgpu::Queue,
    config: wgpu::SurfaceConfiguration,
    compositor: photocraft_gpu::Compositor,
    pipeline: wgpu::RenderPipeline,
    layout: wgpu::BindGroupLayout,
    // Navigation proxy: the document composited once at a bounded size, then
    // sampled for every pan/zoom frame. Rebuilt when the document changes.
    proxy: Option<ProxyTexture>,
    adjustment_worker: Option<adjustment_preview::Worker>,
    pending_adjustment: Option<adjustment_preview::Key>,
    compare_worker: Option<adjustment_preview::Worker>,
    pending_compare: Option<(adjustment_preview::Key, photocraft_geom::Rect)>,
    compare_proxy: Option<(ProxyTexture, photocraft_geom::Rect)>,
    proxy_pipeline: wgpu::RenderPipeline,
    proxy_layout: wgpu::BindGroupLayout,
    sampler: wgpu::Sampler,
    viewport: Viewport,
}

impl RenderState {
    fn cancel_preview(&mut self) {
        self.pending_adjustment = None;
        if let Some(worker) = &self.adjustment_worker {
            worker.cancel();
        }
        self.cancel_compare();
    }

    fn cancel_compare(&mut self) {
        self.pending_compare = None;
        self.compare_proxy = None;
        if let Some(worker) = &self.compare_worker {
            worker.cancel();
        }
    }

    fn invalidate_proxy(&mut self) {
        self.cancel_preview();
        self.proxy = None;
    }
}

fn invalidate_render_proxy() {
    RENDER.with(|slot| {
        if let Some(state) = slot.borrow_mut().as_mut() {
            state.invalidate_proxy();
        }
    });
}

const BLIT_SHADER: &str = r#"
// `rect` is the destination in NDC. `uv` is the part of the source texture the
// chunk actually owns: the compositor hands back page-sized textures, so a
// 1024x768 document arrives in a 1024x1024 texture with the rest unused.
struct Params { rect: vec4<f32>, uv: vec4<f32> };

@group(0) @binding(0) var<uniform> params: Params;
@group(0) @binding(1) var image: texture_2d<f32>;

struct VsOut {
  @builtin(position) pos: vec4<f32>,
  @location(0) uv: vec2<f32>,
};

@vertex
fn vs(@builtin(vertex_index) i: u32) -> VsOut {
  var corner = array<vec2<f32>, 6>(
    vec2(0.0, 0.0), vec2(1.0, 0.0), vec2(0.0, 1.0),
    vec2(0.0, 1.0), vec2(1.0, 0.0), vec2(1.0, 1.0)
  );
  let c = corner[i];
  var out: VsOut;
  out.pos = vec4(
    mix(params.rect.x, params.rect.z, c.x),
    mix(params.rect.y, params.rect.w, c.y),
    0.0,
    1.0
  );
  out.uv = vec2(
    mix(params.uv.x, params.uv.z, c.x),
    mix(params.uv.y, params.uv.w, c.y)
  );
  return out;
}

@fragment
fn fs(in: VsOut) -> @location(0) vec4<f32> {
  let dims = vec2<f32>(textureDimensions(image, 0));
  let p = clamp(vec2<i32>(in.uv * dims), vec2<i32>(0), vec2<i32>(dims) - vec2<i32>(1));
  return textureLoad(image, p, 0);
}
"#;

const PROXY_SHADER: &str = r#"
struct Params { rect: vec4<f32> };

@group(0) @binding(0) var<uniform> params: Params;
@group(0) @binding(1) var image: texture_2d<f32>;
@group(0) @binding(2) var samp: sampler;

struct VsOut {
  @builtin(position) pos: vec4<f32>,
  @location(0) uv: vec2<f32>,
};

@vertex
fn vs(@builtin(vertex_index) i: u32) -> VsOut {
  var corner = array<vec2<f32>, 6>(
    vec2(0.0, 0.0), vec2(1.0, 0.0), vec2(0.0, 1.0),
    vec2(0.0, 1.0), vec2(1.0, 0.0), vec2(1.0, 1.0)
  );
  let c = corner[i];
  var out: VsOut;
  out.pos = vec4(
    mix(params.rect.x, params.rect.z, c.x),
    mix(params.rect.y, params.rect.w, c.y),
    0.0,
    1.0
  );
  out.uv = c;
  return out;
}

@fragment
fn fs(in: VsOut) -> @location(0) vec4<f32> {
  return textureSampleLevel(image, samp, in.uv, 0.0);
}
"#;

thread_local! {
    static RENDER: RefCell<Option<RenderState>> = const { RefCell::new(None) };
}

fn create_pipeline(
    device: &wgpu::Device,
    format: wgpu::TextureFormat,
    layout: &wgpu::BindGroupLayout,
    label: &str,
    source: &'static str,
) -> wgpu::RenderPipeline {
    let shader = device.create_shader_module(wgpu::ShaderModuleDescriptor { label: Some(label), source: wgpu::ShaderSource::Wgsl(source.into()) });
    let pipeline_layout = device.create_pipeline_layout(&wgpu::PipelineLayoutDescriptor {
        label: Some("photocraft_blit_layout"),
        bind_group_layouts: &[Some(layout)],
        immediate_size: 0,
    });
    device.create_render_pipeline(&wgpu::RenderPipelineDescriptor {
        label: Some(label),
        layout: Some(&pipeline_layout),
        vertex: wgpu::VertexState { module: &shader, entry_point: Some("vs"), buffers: &[], compilation_options: Default::default() },
        fragment: Some(wgpu::FragmentState {
            module: &shader,
            entry_point: Some("fs"),
            targets: &[Some(wgpu::ColorTargetState { format, blend: None, write_mask: wgpu::ColorWrites::ALL })],
            compilation_options: Default::default(),
        }),
        primitive: wgpu::PrimitiveState::default(),
        depth_stencil: None,
        multisample: wgpu::MultisampleState::default(),
        multiview_mask: None,
        cache: None,
    })
}

fn choose_surface_format(caps: &wgpu::SurfaceCapabilities) -> wgpu::TextureFormat {
    // The document stores sRGB-encoded components and the shader copies them
    // through unchanged, so the surface must not re-encode them. Prefer a
    // plain UNORM format; Apple's layer offers Bgra8UnormSrgb first.
    caps.formats
        .iter()
        .copied()
        .find(|f| matches!(f, wgpu::TextureFormat::Bgra8Unorm | wgpu::TextureFormat::Rgba8Unorm))
        .or_else(|| caps.formats.iter().copied().find(|f| f.is_srgb()))
        .unwrap_or(caps.formats[0])
}

/// Attach the engine to an Android window. The first call creates the device,
/// pipelines and compositor; a call after `pc_engine_detach` only creates and
/// configures the new surface, so rotation and panel switches keep the
/// compiled GPU state and the navigation proxy.
#[cfg(any(target_os = "android", target_os = "ios", target_env = "ohos"))]
#[no_mangle]
pub extern "C" fn pc_engine_attach(window: *mut std::ffi::c_void, width: u32, height: u32) -> i32 {
    ffi_result(|| {
        let window = std::ptr::NonNull::new(window).ok_or_else(|| "null ANativeWindow".to_string())?;
        #[cfg(target_os = "android")]
        let target = wgpu::SurfaceTargetUnsafe::RawHandle {
            raw_display_handle: Some(raw_window_handle::RawDisplayHandle::Android(raw_window_handle::AndroidDisplayHandle::new())),
            raw_window_handle: raw_window_handle::RawWindowHandle::AndroidNdk(raw_window_handle::AndroidNdkWindowHandle::new(window)),
        };
        #[cfg(target_os = "ios")]
        let target = wgpu::SurfaceTargetUnsafe::RawHandle {
            raw_display_handle: Some(raw_window_handle::RawDisplayHandle::UiKit(raw_window_handle::UiKitDisplayHandle::new())),
            raw_window_handle: raw_window_handle::RawWindowHandle::UiKit(raw_window_handle::UiKitWindowHandle::new(window)),
        };
        #[cfg(target_env = "ohos")]
        let target = wgpu::SurfaceTargetUnsafe::RawHandle {
            raw_display_handle: Some(raw_window_handle::RawDisplayHandle::Ohos(raw_window_handle::OhosDisplayHandle::new())),
            raw_window_handle: raw_window_handle::RawWindowHandle::OhosNdk(raw_window_handle::OhosNdkWindowHandle::new(window)),
        };

        // A surface replacement is not a device replacement. Drop only the
        // window-bound surface, wait for its last frame, and configure a new
        // one against the device that already owns the pipelines and proxy.
        let existing = RENDER.with(|slot| slot.borrow_mut().take());
        if let Some(mut state) = existing {
            let _ = state.device.poll(wgpu::PollType::wait_indefinitely());
            state.surface = None;
            let surface = unsafe { state.instance.create_surface_unsafe(target) }.map_err(|e| format!("create_surface: {e}"))?;
            let caps = surface.get_capabilities(&state.adapter);
            if caps.formats.is_empty() {
                return Err("surface has no formats".to_string());
            }
            let format = choose_surface_format(&caps);
            if format != state.config.format {
                // Pipelines and the proxy texture are tied to the target format.
                state.invalidate_proxy();
                state.pipeline = create_pipeline(&state.device, format, &state.layout, "photocraft_blit_pipeline", BLIT_SHADER);
                state.proxy_pipeline = create_pipeline(&state.device, format, &state.proxy_layout, "photocraft_proxy_pipeline", PROXY_SHADER);
            }
            let config = wgpu::SurfaceConfiguration {
                usage: wgpu::TextureUsages::RENDER_ATTACHMENT,
                format,
                color_space: wgpu::SurfaceColorSpace::Auto,
                width: width.max(1),
                height: height.max(1),
                present_mode: wgpu::PresentMode::Fifo,
                alpha_mode: caps.alpha_modes.first().copied().unwrap_or(wgpu::CompositeAlphaMode::Auto),
                view_formats: vec![],
                desired_maximum_frame_latency: 2,
            };
            surface.configure(&state.device, &config);
            // EGL may reset the native buffer geometry when it connects a new
            // window surface. Apply the render size after that connection.
            #[cfg(target_os = "android")]
            set_buffers_geometry(window.as_ptr(), width, height);
            let info = state.adapter.get_info();
            log_line(&format!(
                "surface reattached {}x{} format={:?} adapter={} backend={:?}",
                config.width, config.height, config.format, info.name, info.backend
            ));
            state.surface = Some(surface);
            state.window = window.as_ptr();
            state.backend = info.backend;
            state.config = config;
            let metric_width = state.config.width as f32;
            let metric_height = state.config.height as f32;
            let metric_viewport = state.viewport;
            RENDER.with(|slot| *slot.borrow_mut() = Some(state));
            if let Ok(mut guard) = SURFACE_METRICS.lock() {
                *guard = Some(SurfaceMetrics { width: metric_width, height: metric_height, viewport: metric_viewport });
                log_line(&format!("metrics set {metric_width}x{metric_height}"));
            }
            return Ok(());
        }

        #[cfg(target_os = "android")]
        let mut desc = wgpu::InstanceDescriptor::new_with_display_handle(Box::new(AndroidDisplay));
        #[cfg(not(target_os = "android"))]
        let mut desc = wgpu::InstanceDescriptor::new_without_display_handle();
        #[cfg(target_os = "android")]
        {
            desc.backends = wgpu::Backends::VULKAN | wgpu::Backends::GL;
        }
        #[cfg(target_os = "ios")]
        {
            desc.backends = wgpu::Backends::METAL;
        }
        #[cfg(target_env = "ohos")]
        {
            // The OHOS emulator exposes GLES through EGL; Vulkan is device-specific.
            desc.backends = wgpu::Backends::GL;
        }
        let instance = wgpu::Instance::new(desc);
        // SAFETY: the delegate detaches before the Android surface is released.
        let surface = unsafe { instance.create_surface_unsafe(target) }.map_err(|e| format!("create_surface: {e}"))?;
        let adapter = pollster::block_on(instance.request_adapter(&wgpu::RequestAdapterOptions {
            power_preference: wgpu::PowerPreference::HighPerformance,
            compatible_surface: Some(&surface),
            force_fallback_adapter: false,
            apply_limit_buckets: false,
        }))
        .map_err(|e| format!("request_adapter: {e}"))?;
        let info = adapter.get_info();
        let (device, queue) = pollster::block_on(adapter.request_device(&wgpu::DeviceDescriptor {
            label: Some("photocraft_engine_surface"),
            required_features: wgpu::Features::empty(),
            required_limits: adapter.limits(),
            ..Default::default()
        }))
        .map_err(|e| format!("request_device: {e}"))?;
        let caps = surface.get_capabilities(&adapter);
        if caps.formats.is_empty() {
            return Err("surface has no formats".to_string());
        }
        let format = choose_surface_format(&caps);
        let config = wgpu::SurfaceConfiguration {
            usage: wgpu::TextureUsages::RENDER_ATTACHMENT,
            format,
            color_space: wgpu::SurfaceColorSpace::Auto,
            width: width.max(1),
            height: height.max(1),
            present_mode: wgpu::PresentMode::Fifo,
            alpha_mode: caps.alpha_modes.first().copied().unwrap_or(wgpu::CompositeAlphaMode::Auto),
            view_formats: vec![],
            desired_maximum_frame_latency: 2,
        };
        surface.configure(&device, &config);
        #[cfg(target_os = "android")]
        set_buffers_geometry(window.as_ptr(), width, height);
        let layout = device.create_bind_group_layout(&wgpu::BindGroupLayoutDescriptor {
            label: Some("photocraft_blit_bind_layout"),
            entries: &[
                wgpu::BindGroupLayoutEntry {
                    binding: 0,
                    visibility: wgpu::ShaderStages::VERTEX,
                    ty: wgpu::BindingType::Buffer { ty: wgpu::BufferBindingType::Uniform, has_dynamic_offset: false, min_binding_size: None },
                    count: None,
                },
                wgpu::BindGroupLayoutEntry {
                    binding: 1,
                    visibility: wgpu::ShaderStages::FRAGMENT,
                    ty: wgpu::BindingType::Texture {
                        sample_type: wgpu::TextureSampleType::Float { filterable: false },
                        view_dimension: wgpu::TextureViewDimension::D2,
                        multisampled: false,
                    },
                    count: None,
                },
            ],
        });
        let pipeline = create_pipeline(&device, format, &layout, "photocraft_blit_pipeline", BLIT_SHADER);
        let proxy_layout = device.create_bind_group_layout(&wgpu::BindGroupLayoutDescriptor {
            label: Some("photocraft_proxy_bind_layout"),
            entries: &[
                wgpu::BindGroupLayoutEntry {
                    binding: 0,
                    visibility: wgpu::ShaderStages::VERTEX,
                    ty: wgpu::BindingType::Buffer { ty: wgpu::BufferBindingType::Uniform, has_dynamic_offset: false, min_binding_size: None },
                    count: None,
                },
                wgpu::BindGroupLayoutEntry {
                    binding: 1,
                    visibility: wgpu::ShaderStages::FRAGMENT,
                    ty: wgpu::BindingType::Texture {
                        sample_type: wgpu::TextureSampleType::Float { filterable: true },
                        view_dimension: wgpu::TextureViewDimension::D2,
                        multisampled: false,
                    },
                    count: None,
                },
                wgpu::BindGroupLayoutEntry {
                    binding: 2,
                    visibility: wgpu::ShaderStages::FRAGMENT,
                    ty: wgpu::BindingType::Sampler(wgpu::SamplerBindingType::Filtering),
                    count: None,
                },
            ],
        });
        let proxy_pipeline = create_pipeline(&device, format, &proxy_layout, "photocraft_proxy_pipeline", PROXY_SHADER);
        let sampler = device.create_sampler(&wgpu::SamplerDescriptor {
            label: Some("photocraft_proxy_sampler"),
            address_mode_u: wgpu::AddressMode::ClampToEdge,
            address_mode_v: wgpu::AddressMode::ClampToEdge,
            address_mode_w: wgpu::AddressMode::ClampToEdge,
            mag_filter: wgpu::FilterMode::Linear,
            min_filter: wgpu::FilterMode::Linear,
            mipmap_filter: wgpu::MipmapFilterMode::Nearest,
            lod_min_clamp: 0.0,
            lod_max_clamp: 32.0,
            compare: None,
            anisotropy_clamp: 1,
            border_color: None,
        });
        let acc = photocraft_gpu::Compositor::preferred_acc_format(&adapter);
        let compositor = photocraft_gpu::Compositor::try_new_with_format(&device, acc).map_err(|e| format!("compositor: {e}"))?;
        log_line(&format!("attached {}x{} format={:?} adapter={} backend={:?}", config.width, config.height, config.format, info.name, info.backend));
        let metric_width = config.width as f32;
        let metric_height = config.height as f32;
        RENDER.with(|slot| {
            *slot.borrow_mut() = Some(RenderState {
                instance,
                adapter,
                surface: Some(surface),
                window: window.as_ptr(),
                backend: info.backend,
                device,
                queue,
                config,
                compositor,
                pipeline,
                layout,
                proxy: None,
                adjustment_worker: None,
                pending_adjustment: None,
                compare_worker: None,
                pending_compare: None,
                compare_proxy: None,
                proxy_pipeline,
                proxy_layout,
                sampler,
                viewport: Viewport::default(),
            });
        });
        if let Ok(mut guard) = SURFACE_METRICS.lock() {
            *guard = Some(SurfaceMetrics { width: metric_width, height: metric_height, viewport: Viewport::default() });
            log_line(&format!("metrics set {metric_width}x{metric_height}"));
        }
        Ok(())
    })
}

/// The host build has no platform surface; attach is device-only.
#[cfg(not(any(target_os = "android", target_os = "ios", target_env = "ohos")))]
#[no_mangle]
pub extern "C" fn pc_engine_attach(window: *mut std::ffi::c_void, width: u32, height: u32) -> i32 {
    let _ = (window, width, height);
    -1
}

#[no_mangle]
pub extern "C" fn pc_engine_resize(width: u32, height: u32) -> i32 {
    let _trace = TraceSection::new(c"PC surface reconfigure");
    #[cfg(target_os = "android")]
    {
        // Recreate the EGL window surface on a size change. Reconfiguring its
        // swapchain alone can leave the default framebuffer at the old size,
        // stretching or repeating the image after an inspector opens. Attach
        // keeps the existing device, compositor and navigation image.
        let window = RENDER.with(|slot| slot.borrow().as_ref().filter(|state| state.backend == wgpu::Backend::Gl).map(|state| state.window));
        if let Some(window) = window {
            return pc_engine_attach(window, width, height);
        }
    }
    let result = ffi_result(|| {
        RENDER.with(|slot| {
            let mut slot = slot.borrow_mut();
            let state = slot.as_mut().ok_or_else(|| "surface not attached".to_string())?;
            let surface = state.surface.as_ref().ok_or_else(|| "surface not attached".to_string())?;
            state.config.width = width.max(1);
            state.config.height = height.max(1);
            #[cfg(target_os = "android")]
            set_buffers_geometry(state.window, width, height);
            // Drain the frame in flight before replacing the swapchain; a
            // configure during present is what timed out on Adreno before.
            let _ = state.device.poll(wgpu::PollType::wait_indefinitely());
            surface.configure(&state.device, &state.config);
            log_line(&format!("surface resized {}x{}", state.config.width, state.config.height));
            Ok(())
        })
    });
    if result == 0 {
        set_metrics(|metrics| {
            metrics.width = width.max(1) as f32;
            metrics.height = height.max(1) as f32;
        });
    }
    result
}

/// Clear the surface to a color and present.
#[no_mangle]
pub extern "C" fn pc_engine_clear(r: f32, g: f32, b: f32) -> i32 {
    ffi_result(|| {
        RENDER.with(|slot| {
            let mut slot = slot.borrow_mut();
            let state = slot.as_mut().ok_or_else(|| "surface not attached".to_string())?;
            let surface = state.surface.as_ref().ok_or_else(|| "surface not attached".to_string())?;
            let frame = match surface.get_current_texture() {
                wgpu::CurrentSurfaceTexture::Success(texture) | wgpu::CurrentSurfaceTexture::Suboptimal(texture) => texture,
                other => return Err(format!("get_current_texture: {other:?}")),
            };
            let view = frame.texture.create_view(&wgpu::TextureViewDescriptor::default());
            let mut encoder = state.device.create_command_encoder(&wgpu::CommandEncoderDescriptor { label: Some("photocraft_clear") });
            {
                let _pass = encoder.begin_render_pass(&wgpu::RenderPassDescriptor {
                    label: Some("photocraft_clear_pass"),
                    color_attachments: &[Some(wgpu::RenderPassColorAttachment {
                        view: &view,
                        depth_slice: None,
                        resolve_target: None,
                        ops: wgpu::Operations {
                            load: wgpu::LoadOp::Clear(wgpu::Color { r: r as f64, g: g as f64, b: b as f64, a: 1.0 }),
                            store: wgpu::StoreOp::Store,
                        },
                    })],
                    depth_stencil_attachment: None,
                    timestamp_writes: None,
                    occlusion_query_set: None,
                    multiview_mask: None,
                });
            }
            state.queue.submit(Some(encoder.finish()));
            state.queue.present(frame);
            Ok(())
        })
    })
}

fn active_doc() -> Result<Arc<photocraft_doc::Document>, String> {
    active_snapshot().map(|(doc, _)| doc)
}

fn active_snapshot() -> Result<(Arc<photocraft_doc::Document>, u64), String> {
    SESSION.with(|slot| {
        let slot = slot.borrow();
        let Some(session) = slot.as_ref() else {
            return Err("engine not created".to_string());
        };
        session.active().map(|state| (Arc::clone(&state.doc), state.revision)).ok_or_else(|| "no active document".to_string())
    })
}

/// Long edge of the navigation proxy, in document pixels.
const PROXY_LONG_EDGE: u32 = 2048;

fn proxy_size(width: u32, height: u32, long_edge: u32) -> (u32, u32) {
    let long = width.max(height);
    if long <= long_edge {
        return (width.max(1), height.max(1));
    }
    let scale = long_edge as f32 / long as f32;
    (((width as f32 * scale).round() as u32).max(1), ((height as f32 * scale).round() as u32).max(1))
}

/// Composite the active document once into a bounded-size texture. Navigation
/// then samples that texture instead of recompositing every document pixel.
/// `long_edge` lets a continuous edit preview at a lower resolution.
#[no_mangle]
pub extern "C" fn pc_engine_build_proxy_sized(long_edge: u32) -> i32 {
    ffi_result(|| {
        let doc = active_doc()?;
        RENDER.with(|slot| {
            let mut slot = slot.borrow_mut();
            let state = slot.as_mut().ok_or_else(|| "surface not attached".to_string())?;
            state.cancel_preview();
            build_proxy_locked(state, doc.as_ref(), long_edge.clamp(256, PROXY_LONG_EDGE)).map(|_| ())
        })
    })
}

#[no_mangle]
pub extern "C" fn pc_engine_build_proxy() -> i32 {
    pc_engine_build_proxy_sized(PROXY_LONG_EDGE)
}

/// Drop the proxy after a document change; the next present rebuilds or
/// composites the full document.
#[no_mangle]
pub extern "C" fn pc_engine_invalidate_proxy() -> i32 {
    ffi_result(|| {
        RENDER.with(|slot| {
            let mut slot = slot.borrow_mut();
            let state = slot.as_mut().ok_or_else(|| "surface not attached".to_string())?;
            state.invalidate_proxy();
            Ok(())
        })
    })
}

/// Queue a reduced composite on the worker. Unsupported documents use the
/// normal compositor. All FFI calls still belong to the surface thread.
#[no_mangle]
pub extern "C" fn pc_engine_request_adjustment_preview(long_edge: u32) -> i32 {
    ffi_result(|| {
        let (doc, revision) = active_snapshot()?;
        if !adjustment_preview::supports(&doc) {
            return Err("document needs the regular compositor".into());
        }
        RENDER.with(|slot| {
            let mut slot = slot.borrow_mut();
            let state = slot.as_mut().ok_or("surface not attached")?;
            if state.surface.is_none() {
                return Err("surface not attached".into());
            }
            if !matches!(state.config.format, wgpu::TextureFormat::Rgba8Unorm | wgpu::TextureFormat::Bgra8Unorm) {
                return Err("adjustment preview requires an 8-bit UNORM surface".into());
            }
            let key = adjustment_preview::Key { doc: doc.id, revision, long_edge: long_edge.clamp(256, PROXY_LONG_EDGE) };
            if state.pending_adjustment != Some(key) {
                if state.adjustment_worker.is_none() {
                    state.adjustment_worker = Some(adjustment_preview::Worker::start(true).map_err(|err| err.to_string())?);
                }
                state.adjustment_worker.as_ref().ok_or("worker not started")?.request(key, doc);
                state.pending_adjustment = Some(key);
            }
            Ok(())
        })
    })
}

fn compare_snapshot() -> Result<Arc<photocraft_doc::Document>, String> {
    SESSION.with(|slot| {
        let slot = slot.borrow();
        let session = slot.as_ref().ok_or("engine not created")?;
        let state = session.active().ok_or("no active document")?;
        let snapshot = state.opening_snapshot().ok_or("opening snapshot is unavailable")?;
        Ok(Arc::clone(&snapshot.doc))
    })
}

/// Queue the opening snapshot for hold-to-compare.
#[no_mangle]
pub extern "C" fn pc_engine_request_compare_preview(long_edge: u32) -> i32 {
    ffi_result(|| {
        let doc = compare_snapshot()?;
        if !adjustment_preview::supports(&doc) {
            return Err("document needs the regular compositor".into());
        }
        RENDER.with(|slot| {
            let mut slot = slot.borrow_mut();
            let state = slot.as_mut().ok_or("surface not attached")?;
            if state.surface.is_none() {
                return Err("surface not attached".into());
            }
            if !matches!(state.config.format, wgpu::TextureFormat::Rgba8Unorm | wgpu::TextureFormat::Bgra8Unorm) {
                return Err("compare preview requires an 8-bit UNORM surface".into());
            }
            if state.compare_worker.is_none() {
                state.compare_worker = Some(adjustment_preview::Worker::start(false).map_err(|err| err.to_string())?);
            }
            let key = adjustment_preview::Key { doc: doc.id, revision: 0, long_edge: long_edge.clamp(256, PROXY_LONG_EDGE) };
            let bounds = doc.bounds();
            state.cancel_compare();
            state.compare_worker.as_ref().ok_or("worker not started")?.request(key, doc);
            state.pending_compare = Some((key, bounds));
            Ok(())
        })
    })
}

/// Upload and present the opening snapshot. Returns 0 when presented, 1 while
/// waiting, 2 when canceled, or a negative error code.
#[no_mangle]
pub extern "C" fn pc_engine_poll_compare_preview() -> i32 {
    let mut status = 2;
    let result = ffi_result(|| {
        let doc = active_doc()?;
        RENDER.with(|slot| {
            let mut slot = slot.borrow_mut();
            let state = slot.as_mut().ok_or("surface not attached")?;
            let Some((key, bounds)) = state.pending_compare else { return Ok(()) };
            if key.doc != doc.id {
                state.cancel_compare();
                return Ok(());
            }
            let Some(frame) = state.compare_worker.as_ref().and_then(|worker| worker.take(key)) else {
                status = 1;
                return Ok(());
            };
            state.pending_compare = None;
            let proxy = upload_preview(state, None, frame?, key)?;
            present_proxy_locked(state, &proxy, bounds)?;
            state.compare_proxy = Some((proxy, bounds));
            status = 0;
            Ok(())
        })
    });
    if result == 0 { status } else { result }
}

#[no_mangle]
pub extern "C" fn pc_engine_cancel_compare_preview() {
    RENDER.with(|slot| {
        if let Some(state) = slot.borrow_mut().as_mut() {
            state.cancel_compare();
        }
    });
}

/// Publish the newest preview into the existing GPU texture. Returns 0 when
/// uploaded, 1 while waiting, 2 when canceled, or a negative error code.
#[no_mangle]
pub extern "C" fn pc_engine_poll_adjustment_preview() -> i32 {
    let mut status = 2;
    let result = ffi_result(|| {
        let (doc, revision) = active_snapshot()?;
        RENDER.with(|slot| {
            let mut slot = slot.borrow_mut();
            let state = slot.as_mut().ok_or("surface not attached")?;
            let Some(key) = state.pending_adjustment else { return Ok(()) };
            if key.doc != doc.id || key.revision != revision {
                state.invalidate_proxy();
                return Ok(());
            }
            let Some(frame) = state.adjustment_worker.as_ref().and_then(|worker| worker.take(key)) else {
                status = 1;
                return Ok(());
            };
            state.pending_adjustment = None;
            let frame = frame?;
            let previous = state.proxy.take();
            state.proxy = Some(upload_preview(state, previous, frame, key)?);
            status = 0;
            Ok(())
        })
    });
    if result == 0 {
        status
    } else {
        result
    }
}

fn upload_preview(state: &RenderState, previous: Option<ProxyTexture>, frame: adjustment_preview::Frame, key: adjustment_preview::Key) -> Result<ProxyTexture, String> {
    let adjustment_preview::Frame { mut image, queued } = frame;
    let _trace = TraceSection::new(c"PC preview upload");
    let started = std::time::Instant::now();
    match state.config.format {
        wgpu::TextureFormat::Bgra8Unorm => {
            for pixel in image.pixels.chunks_exact_mut(4) {
                pixel.swap(0, 2);
            }
        }
        wgpu::TextureFormat::Rgba8Unorm => {}
        _ => return Err("surface format changed during reduced preview".into()),
    }
    let proxy = proxy_texture(state, previous, image.width, image.height);
    state.queue.write_texture(
        wgpu::TexelCopyTextureInfo { texture: &proxy.texture, mip_level: 0, origin: wgpu::Origin3d::ZERO, aspect: wgpu::TextureAspect::All },
        &image.pixels,
        wgpu::TexelCopyBufferLayout { offset: 0, bytes_per_row: Some(image.width * 4), rows_per_image: Some(image.height) },
        wgpu::Extent3d { width: image.width, height: image.height, depth_or_array_layers: 1 },
    );
    log_line(&format!(
        "reduced preview uploaded revision {} in {} ms ({} ms since request)",
        key.revision,
        started.elapsed().as_millis(),
        queued.elapsed().as_millis()
    ));
    Ok(proxy)
}

/// Composite the active document straight into the surface. No CPU readback.
#[no_mangle]
pub extern "C" fn pc_engine_present() -> i32 {
    ffi_result(|| {
        let doc = active_doc()?;
        RENDER.with(|slot| {
            let mut slot = slot.borrow_mut();
            let state = slot.as_mut().ok_or_else(|| "surface not attached".to_string())?;
            present_locked(state, doc.as_ref())
        })
    })
}

/// Set the navigation viewport. `zoom` 1.0 fits the document; pan is in
/// surface pixels. Call `pc_engine_present` afterwards to draw the frame.
#[no_mangle]
pub extern "C" fn pc_engine_set_viewport(zoom: f32, pan_x: f32, pan_y: f32) -> i32 {
    ffi_result(|| {
        if !zoom.is_finite() || !pan_x.is_finite() || !pan_y.is_finite() {
            return Err("viewport values must be finite".into());
        }
        RENDER.with(|slot| {
            let mut slot = slot.borrow_mut();
            let state = slot.as_mut().ok_or_else(|| "surface not attached".to_string())?;
            state.viewport = Viewport { zoom, pan_x, pan_y };
            set_metrics(|metrics| {
                metrics.viewport = Viewport { zoom, pan_x, pan_y };
            });
            Ok(())
        })
    })
}

/// Document-to-surface transform for the current viewport. The UI maps
/// normalized result boxes (AI, guides) onto the canvas with this; pixels stay
/// in the engine.
#[no_mangle]
pub extern "C" fn pc_engine_view_transform() -> *mut c_char {
    let outcome = catch_unwind(AssertUnwindSafe(|| {
        let doc = active_doc()?;
        let bounds = doc.bounds();
        let metrics = SURFACE_METRICS.lock().ok().and_then(|guard| *guard).ok_or_else(|| {
            log_line("view_transform: metrics missing");
            "surface not attached".to_string()
        })?;
        let surface_w = metrics.width;
        let surface_h = metrics.height;
        let (scale, origin_x, origin_y) = view_transform(surface_w, surface_h, bounds, metrics.viewport);
        Ok::<Value, String>(json!({
            "ok": true,
            "result": {
                "scale": scale,
                "originX": origin_x,
                "originY": origin_y,
                "docX": bounds.x0,
                "docY": bounds.y0,
                "docWidth": bounds.width(),
                "docHeight": bounds.height(),
                "surfaceWidth": surface_w,
                "surfaceHeight": surface_h,
                "zoom": metrics.viewport.zoom,
                "panX": metrics.viewport.pan_x,
                "panY": metrics.viewport.pan_y,
            }
        }))
    }));
    match outcome {
        Ok(Ok(value)) => respond(value),
        Ok(Err(error)) => respond(json!({ "ok": false, "error": error })),
        Err(_) => respond(json!({ "ok": false, "error": "engine panicked" })),
    }
}

/// The viewport is view state, not document state; the UI owns the value and
/// this query exists for tests and automation.
#[no_mangle]
pub extern "C" fn pc_engine_viewport() -> *mut c_char {
    let viewport = RENDER.with(|slot| slot.borrow().as_ref().map(|state| state.viewport));
    match viewport {
        Some(v) => respond(json!({
            "ok": true,
            "result": { "zoom": v.zoom, "panX": v.pan_x, "panY": v.pan_y }
        })),
        None => respond(json!({ "ok": false, "error": "surface not attached" })),
    }
}

fn present_locked(state: &mut RenderState, doc: &photocraft_doc::Document) -> Result<(), String> {
    if let Some((proxy, bounds)) = &state.compare_proxy {
        present_proxy_locked(state, proxy, *bounds)
    } else if let Some(proxy) = &state.proxy {
        present_proxy_locked(state, proxy, doc.bounds())
    } else if state.pending_adjustment.is_some() {
        // The window keeps its previous contents until the first preview arrives.
        Ok(())
    } else {
        present_full_locked(state, doc)
    }
}

fn present_full_locked(state: &mut RenderState, doc: &photocraft_doc::Document) -> Result<(), String> {
    let started = std::time::Instant::now();
    let surface = state.surface.as_ref().ok_or_else(|| "surface not attached".to_string())?;
    let frame = match surface.get_current_texture() {
        wgpu::CurrentSurfaceTexture::Success(texture) | wgpu::CurrentSurfaceTexture::Suboptimal(texture) => texture,
        other => return Err(format!("get_current_texture: {other:?}")),
    };
    let view = frame.texture.create_view(&wgpu::TextureViewDescriptor::default());
    let surface_w = state.config.width as f32;
    let surface_h = state.config.height as f32;
    let bounds = doc.bounds();
    let bx = bounds.x0 as f32;
    let by = bounds.y0 as f32;
    let doc_w = bounds.width() as f32;
    let doc_h = bounds.height() as f32;
    let (scale, origin_x, origin_y) = view_transform(surface_w, surface_h, bounds, state.viewport);

    let RenderState { compositor, device, queue, pipeline, layout, .. } = state;
    // Clear the surface up front. The compositor yields nothing for a document
    // with no drawable chunks, and a sink-time clear would then never run,
    // leaving the previous frame's contents on screen.
    {
        let mut encoder = device.create_command_encoder(&wgpu::CommandEncoderDescriptor { label: Some("photocraft_present_clear") });
        {
            let _pass = encoder.begin_render_pass(&wgpu::RenderPassDescriptor {
                label: Some("photocraft_present_clear_pass"),
                color_attachments: &[Some(wgpu::RenderPassColorAttachment {
                    view: &view,
                    depth_slice: None,
                    resolve_target: None,
                    ops: wgpu::Operations { load: wgpu::LoadOp::Clear(wgpu::Color::BLACK), store: wgpu::StoreOp::Store },
                })],
                depth_stencil_attachment: None,
                timestamp_writes: None,
                occlusion_query_set: None,
                multiview_mask: None,
            });
        }
        queue.submit(Some(encoder.finish()));
    }
    compositor
        .render(device, queue, doc, bounds, |encoder, out| {
            let x0 = ((origin_x + (out.rect.x0 as f32 - bx) * scale) / surface_w) * 2.0 - 1.0;
            let y0 = 1.0 - ((origin_y + (out.rect.y0 as f32 - by) * scale) / surface_h) * 2.0;
            let x1 = ((origin_x + (out.rect.x0 as f32 - bx + out.rect.width() as f32) * scale) / surface_w) * 2.0 - 1.0;
            let y1 = 1.0 - ((origin_y + (out.rect.y0 as f32 - by + out.rect.height() as f32) * scale) / surface_h) * 2.0;

            let (tw, th) = (out.texture.width() as f32, out.texture.height() as f32);
            let params = [x0, y0, x1, y1, 0.0, 0.0, out.rect.width() as f32 / tw, out.rect.height() as f32 / th];
            let buffer = device.create_buffer(&wgpu::BufferDescriptor {
                label: Some("photocraft_blit_params"),
                size: 32,
                usage: wgpu::BufferUsages::UNIFORM | wgpu::BufferUsages::COPY_DST,
                mapped_at_creation: false,
            });
            queue.write_buffer(&buffer, 0, &params.iter().flat_map(|v| v.to_le_bytes()).collect::<Vec<u8>>());
            let bind_group = device.create_bind_group(&wgpu::BindGroupDescriptor {
                label: Some("photocraft_blit_bind_group"),
                layout,
                entries: &[
                    wgpu::BindGroupEntry { binding: 0, resource: buffer.as_entire_binding() },
                    wgpu::BindGroupEntry {
                        binding: 1,
                        resource: wgpu::BindingResource::TextureView(&out.texture.create_view(&wgpu::TextureViewDescriptor::default())),
                    },
                ],
            });
            let mut pass = encoder.begin_render_pass(&wgpu::RenderPassDescriptor {
                label: Some("photocraft_blit_pass"),
                color_attachments: &[Some(wgpu::RenderPassColorAttachment {
                    view: &view,
                    depth_slice: None,
                    resolve_target: None,
                    ops: wgpu::Operations { load: wgpu::LoadOp::Load, store: wgpu::StoreOp::Store },
                })],
                depth_stencil_attachment: None,
                timestamp_writes: None,
                occlusion_query_set: None,
                multiview_mask: None,
            });
            // Pin the viewport to the surface: do not inherit a size from the
            // compositor's own chunk passes through the same encoder.
            pass.set_viewport(0.0, 0.0, surface_w, surface_h, 0.0, 1.0);
            pass.set_pipeline(pipeline);
            pass.set_bind_group(0, &bind_group, &[]);
            pass.draw(0..6, 0..1);
        })
        .map_err(|e| format!("compositor render: {e}"))?;
    queue.present(frame);
    log_line(&format!("present full {}x{} doc {}x{} in {} ms", surface_w as u32, surface_h as u32, doc_w as u32, doc_h as u32, started.elapsed().as_millis()));
    Ok(())
}

fn present_proxy_locked(state: &RenderState, proxy: &ProxyTexture, bounds: photocraft_geom::Rect) -> Result<(), String> {
    let _trace = TraceSection::new(c"PC present proxy");
    let started = std::time::Instant::now();
    let surface = state.surface.as_ref().ok_or_else(|| "surface not attached".to_string())?;
    let frame = match surface.get_current_texture() {
        wgpu::CurrentSurfaceTexture::Success(texture) | wgpu::CurrentSurfaceTexture::Suboptimal(texture) => texture,
        other => return Err(format!("get_current_texture: {other:?}")),
    };
    let view = frame.texture.create_view(&wgpu::TextureViewDescriptor::default());
    let surface_w = state.config.width as f32;
    let surface_h = state.config.height as f32;
    let (scale, origin_x, origin_y) = view_transform(surface_w, surface_h, bounds, state.viewport);
    let doc_w = bounds.width() as f32;
    let doc_h = bounds.height() as f32;

    let RenderState { device, queue, proxy_pipeline, .. } = state;

    let x0 = (origin_x / surface_w) * 2.0 - 1.0;
    let y0 = 1.0 - (origin_y / surface_h) * 2.0;
    let x1 = ((origin_x + doc_w * scale) / surface_w) * 2.0 - 1.0;
    let y1 = 1.0 - ((origin_y + doc_h * scale) / surface_h) * 2.0;
    let params = [x0, y0, x1, y1];
    queue.write_buffer(&proxy.buffer, 0, &params.iter().flat_map(|v| v.to_le_bytes()).collect::<Vec<u8>>());
    let mut encoder = device.create_command_encoder(&wgpu::CommandEncoderDescriptor { label: Some("photocraft_proxy_present") });
    {
        let mut pass = encoder.begin_render_pass(&wgpu::RenderPassDescriptor {
            label: Some("photocraft_proxy_present_pass"),
            color_attachments: &[Some(wgpu::RenderPassColorAttachment {
                view: &view,
                depth_slice: None,
                resolve_target: None,
                ops: wgpu::Operations { load: wgpu::LoadOp::Clear(wgpu::Color::BLACK), store: wgpu::StoreOp::Store },
            })],
            depth_stencil_attachment: None,
            timestamp_writes: None,
            occlusion_query_set: None,
            multiview_mask: None,
        });
        pass.set_pipeline(proxy_pipeline);
        pass.set_bind_group(0, &proxy.bind_group, &[]);
        pass.draw(0..6, 0..1);
    }
    queue.submit(Some(encoder.finish()));
    queue.present(frame);
    log_line(&format!("present proxy {}x{} doc {}x{} in {} ms", surface_w as u32, surface_h as u32, doc_w as u32, doc_h as u32, started.elapsed().as_millis()));
    Ok(())
}

fn proxy_texture(state: &RenderState, previous: Option<ProxyTexture>, proxy_w: u32, proxy_h: u32) -> ProxyTexture {
    // Reuse the proxy target and its presenter objects unless the proxy size
    // changed, so an adjustment drag does not churn a large texture per tick.
    let (texture, buffer, bind_group) = match previous {
        Some(old) if old.width == proxy_w && old.height == proxy_h => (old.texture, old.buffer, old.bind_group),
        _ => {
            let texture = state.device.create_texture(&wgpu::TextureDescriptor {
                label: Some("photocraft_navigation_proxy"),
                size: wgpu::Extent3d { width: proxy_w, height: proxy_h, depth_or_array_layers: 1 },
                mip_level_count: 1,
                sample_count: 1,
                dimension: wgpu::TextureDimension::D2,
                format: state.config.format,
                usage: wgpu::TextureUsages::RENDER_ATTACHMENT | wgpu::TextureUsages::TEXTURE_BINDING | wgpu::TextureUsages::COPY_DST,
                view_formats: &[],
            });
            let view = texture.create_view(&wgpu::TextureViewDescriptor::default());
            let buffer = state.device.create_buffer(&wgpu::BufferDescriptor {
                label: Some("photocraft_proxy_params"),
                size: 16,
                usage: wgpu::BufferUsages::UNIFORM | wgpu::BufferUsages::COPY_DST,
                mapped_at_creation: false,
            });
            let bind_group = state.device.create_bind_group(&wgpu::BindGroupDescriptor {
                label: Some("photocraft_proxy_bind_group"),
                layout: &state.proxy_layout,
                entries: &[
                    wgpu::BindGroupEntry { binding: 0, resource: buffer.as_entire_binding() },
                    wgpu::BindGroupEntry { binding: 1, resource: wgpu::BindingResource::TextureView(&view) },
                    wgpu::BindGroupEntry { binding: 2, resource: wgpu::BindingResource::Sampler(&state.sampler) },
                ],
            });
            (texture, buffer, bind_group)
        }
    };
    ProxyTexture { texture, width: proxy_w, height: proxy_h, buffer, bind_group }
}

fn build_proxy_locked(state: &mut RenderState, doc: &photocraft_doc::Document, long_edge: u32) -> Result<(u32, u32), String> {
    let _trace = TraceSection::new(c"PC full proxy build");
    let started = std::time::Instant::now();
    let bounds = doc.bounds();
    let (proxy_w, proxy_h) = proxy_size(bounds.width(), bounds.height(), long_edge);
    let previous = state.proxy.take();
    let proxy = proxy_texture(state, previous, proxy_w, proxy_h);
    let texture = &proxy.texture;
    let view = texture.create_view(&wgpu::TextureViewDescriptor::default());
    let bx = bounds.x0 as f32;
    let by = bounds.y0 as f32;
    let bw = bounds.width() as f32;
    let bh = bounds.height() as f32;

    let RenderState { compositor, device, queue, pipeline, layout, .. } = state;
    let mut first = true;
    compositor
        .render(device, queue, doc, bounds, |encoder, out| {
            let x0 = ((out.rect.x0 as f32 - bx) / bw) * 2.0 - 1.0;
            let y0 = 1.0 - ((out.rect.y0 as f32 - by) / bh) * 2.0;
            let x1 = ((out.rect.x0 as f32 - bx + out.rect.width() as f32) / bw) * 2.0 - 1.0;
            let y1 = 1.0 - ((out.rect.y0 as f32 - by + out.rect.height() as f32) / bh) * 2.0;
            let (tw, th) = (out.texture.width() as f32, out.texture.height() as f32);
            let params = [x0, y0, x1, y1, 0.0, 0.0, out.rect.width() as f32 / tw, out.rect.height() as f32 / th];
            let buffer = device.create_buffer(&wgpu::BufferDescriptor {
                label: Some("photocraft_proxy_blit_params"),
                size: 32,
                usage: wgpu::BufferUsages::UNIFORM | wgpu::BufferUsages::COPY_DST,
                mapped_at_creation: false,
            });
            queue.write_buffer(&buffer, 0, &params.iter().flat_map(|v| v.to_le_bytes()).collect::<Vec<u8>>());
            let bind_group = device.create_bind_group(&wgpu::BindGroupDescriptor {
                label: Some("photocraft_proxy_blit_bind_group"),
                layout,
                entries: &[
                    wgpu::BindGroupEntry { binding: 0, resource: buffer.as_entire_binding() },
                    wgpu::BindGroupEntry {
                        binding: 1,
                        resource: wgpu::BindingResource::TextureView(&out.texture.create_view(&wgpu::TextureViewDescriptor::default())),
                    },
                ],
            });
            let load = if first {
                first = false;
                wgpu::LoadOp::Clear(wgpu::Color::BLACK)
            } else {
                wgpu::LoadOp::Load
            };
            let mut pass = encoder.begin_render_pass(&wgpu::RenderPassDescriptor {
                label: Some("photocraft_proxy_blit_pass"),
                color_attachments: &[Some(wgpu::RenderPassColorAttachment {
                    view: &view,
                    depth_slice: None,
                    resolve_target: None,
                    ops: wgpu::Operations { load, store: wgpu::StoreOp::Store },
                })],
                depth_stencil_attachment: None,
                timestamp_writes: None,
                occlusion_query_set: None,
                multiview_mask: None,
            });
            pass.set_pipeline(pipeline);
            pass.set_bind_group(0, &bind_group, &[]);
            pass.draw(0..6, 0..1);
        })
        .map_err(|e| format!("proxy render: {e}"))?;
    // The compositor submits its encoder asynchronously. Wait before storing the
    // proxy so the first navigation frame does not inherit the build cost, and
    // so the measurement is the real build time rather than encode time.
    let _ = state.device.poll(wgpu::PollType::wait_indefinitely());
    state.proxy = Some(proxy);
    log_line(&format!("proxy built {}x{} doc {}x{} in {} ms", proxy_w, proxy_h, bounds.width(), bounds.height(), started.elapsed().as_millis()));
    Ok((proxy_w, proxy_h))
}

#[no_mangle]
pub extern "C" fn pc_engine_detach() {
    RENDER.with(|slot| {
        let mut slot = slot.borrow_mut();
        if let Some(state) = slot.as_mut() {
            state.cancel_compare();
            // Only the window-bound surface goes away; the device, compiled
            // pipelines and navigation proxy survive for the next attach.
            let _ = state.device.poll(wgpu::PollType::wait_indefinitely());
            if state.surface.take().is_some() {
                log_line("surface detached");
            }
            state.window = std::ptr::null_mut();
        }
    });
    clear_metrics();
}

/// Whether the engine still holds a navigation proxy for the current
/// document, so a re-attached surface can present it without recompositing.
#[no_mangle]
pub extern "C" fn pc_engine_proxy_ready() -> i32 {
    i32::from(RENDER.with(|slot| slot.borrow().as_ref().is_some_and(|state| state.proxy.is_some())))
}

#[cfg(test)]
mod import_job_tests {
    use super::*;
    use std::ffi::CString;

    fn take(reply: *mut c_char) -> Value {
        assert!(!reply.is_null(), "reply must not be null");
        let text = unsafe { CString::from_raw(reply) };
        serde_json::from_str(text.to_str().unwrap()).unwrap()
    }

    #[test]
    fn an_import_job_installs_the_document_when_polled() {
        assert_eq!(pc_engine_create(64, 48), 0);
        let path = std::path::Path::new(env!("CARGO_MANIFEST_DIR")).join("../../../docs/images/photocraft-demo.jpg");
        let path = CString::new(path.to_str().unwrap()).unwrap();
        let started = take(pc_engine_start_import_path(path.as_ptr()));
        let job = started["job"].as_u64().expect("the import must be a background job");
        let deadline = std::time::Instant::now() + std::time::Duration::from_secs(60);
        let reply = loop {
            let poll = pc_engine_poll_import(job);
            if !poll.is_null() {
                break take(poll);
            }
            assert!(std::time::Instant::now() < deadline, "the import did not finish");
            std::thread::sleep(std::time::Duration::from_millis(5));
        };
        assert_eq!(reply["ok"], true, "{reply}");
        assert!(reply["result"]["docId"].as_u64().is_some(), "{reply}");
        let doc = active_doc().unwrap();
        assert_eq!((doc.bounds().width(), doc.bounds().height()), (2400, 1500));
    }
}

#[cfg(test)]
mod history_tests {
    use super::*;
    use std::ffi::CString;

    fn take(reply: *mut c_char) -> Value {
        assert!(!reply.is_null(), "reply must not be null");
        let text = unsafe { CString::from_raw(reply) };
        serde_json::from_str(text.to_str().unwrap()).unwrap()
    }

    fn execute(id: &str, params: &str) -> Value {
        let id = CString::new(id).unwrap();
        let params = CString::new(params).unwrap();
        take(pc_engine_execute(id.as_ptr(), params.as_ptr()))
    }

    #[test]
    fn the_history_query_lists_steps_and_tracks_a_jump() {
        assert_eq!(pc_engine_create(32, 24), 0);
        execute("layer.newAdjustmentLayer.brightnessContrast", r#"{"brightness":10}"#);
        execute("layer.newAdjustmentLayer.brightnessContrast", r#"{"brightness":30}"#);
        let history = take(pc_engine_history());
        assert_eq!(history["ok"], true, "{history}");
        assert_eq!(history["result"]["labels"].as_array().map(Vec::len), Some(3), "{history}");
        assert_eq!(history["result"]["current"], 2);

        let reply = execute("history.selectState", r#"{"state":0}"#);
        assert_eq!(reply["ok"], true, "{reply}");
        let after = take(pc_engine_history());
        assert_eq!(after["result"]["current"], 0, "{after}");
    }
}

#[cfg(test)]
mod ai_job_tests {
    use super::*;
    use std::ffi::CString;

    fn take(reply: *mut c_char) -> Value {
        assert!(!reply.is_null(), "reply must not be null");
        let text = unsafe { CString::from_raw(reply) };
        serde_json::from_str(text.to_str().unwrap()).unwrap()
    }

    fn start(kind: &str, params: &str) -> i64 {
        let kind = CString::new(kind).unwrap();
        let params = CString::new(params).unwrap();
        pc_ai_job_start(kind.as_ptr(), params.as_ptr())
    }

    fn complete(id: i64, json: &str) -> Value {
        let json = CString::new(json).unwrap();
        take(pc_ai_job_complete(id, json.as_ptr()))
    }

    #[test]
    fn mask_scales_to_the_canvas_and_renders_through_the_compositor() {
        assert_eq!(pc_engine_create(64, 48), 0);
        let id = start("subject", "{\"backend\":\"platform\"}");
        assert!(id > 0);
        // 8x6 mask: the left half reveals, the right half hides.
        let mut gray = vec![0u8; 8 * 6];
        for y in 0..6 {
            for x in 0..4 {
                gray[y * 8 + x] = 255;
            }
        }
        let regions = CString::new("{\"regions\":[{\"label\":\"person\",\"x\":0.1,\"y\":0.1,\"width\":0.5,\"height\":0.8,\"confidence\":0.9}]}").unwrap();
        let reply = take(pc_ai_job_complete_mask(id, regions.as_ptr(), 8, 6, gray.as_ptr(), gray.len()));
        assert_eq!(reply["result"]["state"], "done");
        assert_eq!(reply["result"]["mask"]["width"], 8);
        assert_eq!(reply["result"]["mask"]["height"], 6);

        let applied = take(pc_ai_job_apply_mask(id, 0));
        assert_eq!(applied["ok"], true, "{applied}");
        assert_eq!(applied["result"]["width"], 64);
        assert_eq!(applied["result"]["height"], 48);

        SESSION.with(|slot| {
            let slot = slot.borrow();
            let state = slot.as_ref().unwrap().active().unwrap();
            let layer_id = state.active_layer().unwrap();
            let layer = state.doc.layer(layer_id).unwrap();
            let mask = layer.mask.as_ref().expect("mask attached to the active layer");
            assert!((mask.surface.sample_channel(0, 0, 0) - 1.0).abs() < 1e-6);
            assert!(mask.surface.sample_channel(63, 0, 0).abs() < 1e-6);
        });

        // The same composite the canvas presents: the masked side is gone.
        let (bytes, width, height) = render_active_rgba8().unwrap();
        assert_eq!((width, height), (64, 48));
        let alpha = |x: usize, y: usize| bytes[(y * 64 + x) * 4 + 3];
        assert_eq!(alpha(2, 2), 255, "revealed side stays opaque");
        assert_eq!(alpha(61, 2), 0, "masked side is transparent");
    }

    #[test]
    fn export_jpeg_writes_a_decodable_image() {
        assert_eq!(pc_engine_create(64, 48), 0);
        let path = std::env::temp_dir().join(format!("photocraft-export-{}.jpg", std::process::id()));
        let text = CString::new(path.to_str().unwrap()).unwrap();
        let bytes = pc_engine_export_jpeg(text.as_ptr());
        assert!(bytes > 4, "export returned {bytes}");
        let data = std::fs::read(&path).unwrap();
        assert_eq!(data.len() as i64, bytes);
        assert_eq!(&data[..2], &[0xFF, 0xD8], "JPEG SOI");
        let image = photocraft_codecs::decode(&data).expect("export must decode");
        assert_eq!((image.width(), image.height()), (64, 48));
        let _ = std::fs::remove_file(&path);
    }

    #[test]
    fn mock_job_still_advances_on_poll() {
        let id = start("face", "{}");
        assert!(id > 0);
        let first = take(pc_ai_job_poll(id));
        assert_eq!(first["result"]["state"], "running");
        assert_eq!(first["result"]["backend"], "mock");
        for _ in 0..2 {
            take(pc_ai_job_poll(id));
        }
        let done = take(pc_ai_job_poll(id));
        assert_eq!(done["result"]["state"], "done");
        assert_eq!(done["result"]["regions"].as_array().unwrap().len(), 2);
    }

    #[test]
    fn mock_pose_carries_a_skeleton() {
        let id = start("pose", "{}");
        for _ in 0..3 {
            take(pc_ai_job_poll(id));
        }
        let done = take(pc_ai_job_poll(id));
        assert_eq!(done["result"]["state"], "done");
        let points = done["result"]["points"].as_array().unwrap();
        assert_eq!(points.len(), 15);
        assert!(points.iter().any(|p| p["label"] == "left_shoulder"));
        assert!(points.iter().all(|p| p["person"] == 0));
    }

    #[test]
    fn platform_pose_points_are_stored() {
        let id = start("pose", r#"{"backend":"platform"}"#);
        let filled = complete(
            id,
            r#"{"regions":[{"label":"person","x":0.1,"y":0.2,"width":0.4,"height":0.6,"confidence":0.9}],"points":[{"label":"left_shoulder","person":0,"x":0.2,"y":0.3,"confidence":0.8},{"label":"left_elbow","person":0,"x":0.25,"y":0.45,"confidence":0.7}]}"#,
        );
        assert_eq!(filled["result"]["state"], "done");
        let points = filled["result"]["points"].as_array().unwrap();
        assert_eq!(points.len(), 2);
        assert_eq!(points[0]["label"], "left_shoulder");
        assert_eq!(points[1]["confidence"], 0.7);
        let again = take(pc_ai_job_poll(id));
        assert_eq!(again["result"]["points"].as_array().unwrap().len(), 2);
    }

    #[test]
    fn complete_rejects_a_point_without_coordinates() {
        let id = start("pose", r#"{"backend":"platform"}"#);
        let bad = complete(id, r#"{"regions":[],"points":[{"label":"nose"}]}"#);
        assert_eq!(bad["ok"], false);
        let still = take(pc_ai_job_poll(id));
        assert_eq!(still["result"]["state"], "running");
    }

    #[test]
    fn platform_job_waits_for_the_backend() {
        let id = start("pose", r#"{"backend":"platform"}"#);
        assert!(id > 0);
        let waiting = take(pc_ai_job_poll(id));
        assert_eq!(waiting["result"]["state"], "running");
        assert_eq!(waiting["result"]["backend"], "platform");
        assert!(waiting["result"]["regions"].as_array().unwrap().is_empty());

        let filled = complete(id, r#"{"regions":[{"label":"person","x":0.1,"y":0.2,"width":0.4,"height":0.6,"confidence":0.9}]}"#);
        assert_eq!(filled["result"]["state"], "done");
        assert_eq!(filled["result"]["progress"], 1.0);
        assert_eq!(filled["result"]["regions"][0]["label"], "person");

        // Polling after completion does not lose the result.
        let again = take(pc_ai_job_poll(id));
        assert_eq!(again["result"]["state"], "done");
        assert_eq!(again["result"]["regions"].as_array().unwrap().len(), 1);
    }

    #[test]
    fn an_empty_result_is_still_done() {
        let id = start("face", r#"{"backend":"platform"}"#);
        let filled = complete(id, r#"{"regions":[]}"#);
        assert_eq!(filled["result"]["state"], "done");
        assert!(filled["result"]["regions"].as_array().unwrap().is_empty());
    }

    #[test]
    fn complete_rejects_a_region_without_a_size() {
        let id = start("face", r#"{"backend":"platform"}"#);
        let bad = complete(id, r#"{"regions":[{"label":"face","x":0.1,"y":0.2}]}"#);
        assert_eq!(bad["ok"], false);
        let still = take(pc_ai_job_poll(id));
        assert_eq!(still["result"]["state"], "running");
    }

    #[test]
    fn fail_reports_the_backend_error() {
        let id = start("face", r#"{"backend":"platform"}"#);
        let message = CString::new("model unavailable").unwrap();
        take(pc_ai_job_fail(id, message.as_ptr()));
        let state = take(pc_ai_job_poll(id));
        assert_eq!(state["result"]["state"], "failed");
        assert_eq!(state["result"]["error"], "model unavailable");
    }

    #[test]
    fn a_face_region_becomes_an_ellipse_mask() {
        let mask = region_selection_mask(&AiRegion { label: "face".to_string(), x: 0.25, y: 0.25, width: 0.5, height: 0.5, confidence: 1.0 }).unwrap();
        assert_eq!((mask.width, mask.height), (AI_REGION_MASK_SIDE, AI_REGION_MASK_SIDE));
        let at = |x: u32, y: u32| mask.gray[(y * AI_REGION_MASK_SIDE + x) as usize];
        assert_eq!(at(512, 512), 255, "the middle of the face is solid");
        assert_eq!(at(256, 256), 0, "the corner of the box is outside the ellipse");
        assert_eq!(at(768 - 1, 768 - 1), 0);
        assert_eq!(at(752, 512), 255, "the horizontal midline stays inside the ellipse");
    }

    #[test]
    fn a_torso_region_becomes_a_soft_rectangle() {
        let mask = region_selection_mask(&AiRegion { label: "torso".to_string(), x: 0.1, y: 0.2, width: 0.4, height: 0.5, confidence: 1.0 }).unwrap();
        let at = |x: u32, y: u32| mask.gray[(y * AI_REGION_MASK_SIDE + x) as usize];
        assert_eq!(at(307, 460), 255, "the middle of the torso is solid");
        assert!(at(102, 460) <= 2, "the box edge fades out");
        assert!(at(102, 204) <= 2, "the box corner is empty");
        assert_eq!(at(130, 234), 255, "just inside the feather it is solid");
        assert_eq!(at(0, 0), 0, "outside the box stays empty");
    }

    #[test]
    fn applying_a_region_writes_an_undoable_selection() {
        assert_eq!(pc_engine_create(64, 48), 0);
        let id = start("face", r#"{"backend":"platform"}"#);
        complete(id, r#"{"regions":[{"label":"face","x":0.25,"y":0.25,"width":0.5,"height":0.5,"confidence":0.9}]}"#);
        let applied = take(pc_ai_job_apply_region_selection(id, 0));
        assert_eq!(applied["ok"], true, "{applied}");
        assert_eq!(applied["result"]["selection"], true);
        assert_eq!(applied["result"]["region"], 0);
        assert_eq!(applied["result"]["label"], "face");
        assert_eq!(applied["result"]["width"], 64);
        assert_eq!(applied["result"]["height"], 48);

        SESSION.with(|slot| {
            let slot = slot.borrow();
            let state = slot.as_ref().unwrap().active().unwrap();
            let selection = state.doc.selection.as_ref().expect("document selection");
            assert!((selection.sample_channel(32, 24, 0) - 1.0).abs() < 1e-6);
            assert!(selection.sample_channel(16, 12, 0).abs() < 1e-6);
        });

        // Undo removes the selection: the region did not change any pixels.
        let undo = CString::new("edit.undo").unwrap();
        let params = CString::new("{}").unwrap();
        let undone = take(pc_engine_execute(undo.as_ptr(), params.as_ptr()));
        assert_eq!(undone["ok"], true, "{undone}");
        SESSION.with(|slot| {
            let slot = slot.borrow();
            assert!(slot.as_ref().unwrap().active().unwrap().doc.selection.is_none());
        });
    }

    #[test]
    fn an_out_of_range_region_is_rejected() {
        assert_eq!(pc_engine_create(64, 48), 0);
        let id = start("face", r#"{"backend":"platform"}"#);
        complete(id, r#"{"regions":[{"label":"face","x":0.1,"y":0.1,"width":0.2,"height":0.2,"confidence":0.9}]}"#);
        let bad = take(pc_ai_job_apply_region_selection(id, 7));
        assert_eq!(bad["ok"], false);
        assert_eq!(bad["error"], "no such AI region");
        SESSION.with(|slot| {
            let slot = slot.borrow();
            assert!(slot.as_ref().unwrap().active().unwrap().doc.selection.is_none());
        });
    }

    #[test]
    fn cancel_clears_a_platform_result() {
        let id = start("face", r#"{"backend":"platform"}"#);
        complete(id, r#"{"regions":[{"label":"face","x":0.1,"y":0.1,"width":0.2,"height":0.2}]}"#);
        take(pc_ai_job_cancel(id));
        let state = take(pc_ai_job_poll(id));
        assert_eq!(state["result"]["state"], "cancelled");
        assert!(state["result"]["regions"].as_array().unwrap().is_empty());
    }
}

#[cfg(test)]
mod camera_command_tests {
    use super::*;
    use std::ffi::CString;
    use std::io::{Read, Write};
    use std::net::{TcpListener, TcpStream};
    use std::time::Duration;

    fn take(reply: *mut c_char) -> Value {
        assert!(!reply.is_null(), "reply must not be null");
        let text = unsafe { CString::from_raw(reply) };
        serde_json::from_str(text.to_str().unwrap()).unwrap()
    }

    fn call(id: &str, params: &str) -> Value {
        let id = CString::new(id).unwrap();
        let params = CString::new(params).unwrap();
        take(pc_engine_execute(id.as_ptr(), params.as_ptr()))
    }

    fn next_event() -> Option<Value> {
        let reply = pc_engine_poll_event();
        if reply.is_null() {
            None
        } else {
            Some(take(reply))
        }
    }

    /// The Wi-Fi path is asynchronous on purpose; the test thread waits for
    /// the worker event the same way the UI's poll loop does.
    fn wait_event(mut predicate: impl FnMut(&Value) -> bool, timeout: Duration) -> Option<Value> {
        let deadline = std::time::Instant::now() + timeout;
        loop {
            if let Some(event) = next_event() {
                if predicate(&event) {
                    return Some(event);
                }
                continue;
            }
            if std::time::Instant::now() >= deadline {
                return None;
            }
            std::thread::sleep(Duration::from_millis(5));
        }
    }

    fn ptp_string(text: &str) -> Vec<u8> {
        let units: Vec<u16> = text.encode_utf16().collect();
        let mut bytes = vec![units.len() as u8 + 1];
        for unit in units {
            bytes.extend_from_slice(&unit.to_le_bytes());
        }
        bytes.extend_from_slice(&0u16.to_le_bytes());
        bytes
    }

    fn device_info() -> Vec<u8> {
        let mut bytes = Vec::new();
        bytes.extend_from_slice(&100u16.to_le_bytes());
        bytes.extend_from_slice(&0u32.to_le_bytes());
        bytes.extend_from_slice(&100u16.to_le_bytes());
        bytes.extend_from_slice(&ptp_string(""));
        bytes.extend_from_slice(&0u16.to_le_bytes());
        for _ in 0..5 {
            bytes.extend_from_slice(&0u32.to_le_bytes());
        }
        bytes.extend_from_slice(&ptp_string("Sony Corporation"));
        bytes.extend_from_slice(&ptp_string("ZV-E10"));
        bytes.extend_from_slice(&ptp_string("2.00"));
        bytes.extend_from_slice(&ptp_string("1234567"));
        bytes
    }

    fn extended_info() -> Vec<u8> {
        let mut bytes = Vec::new();
        bytes.extend_from_slice(&1u16.to_le_bytes());
        bytes.extend_from_slice(&5u16.to_le_bytes());
        for code in [0x500D, 0x5007, 0xD21E, 0x5010, 0x5005u16] {
            bytes.extend_from_slice(&code.to_le_bytes());
        }
        bytes.extend_from_slice(&1u16.to_le_bytes());
        bytes.extend_from_slice(&0xD2C1u16.to_le_bytes());
        bytes
    }

    fn allowed_tail(data_type: u16, values: &[i64]) -> Vec<u8> {
        let mut tail = Vec::new();
        for _ in 0..2 {
            tail.extend_from_slice(&(values.len() as u16).to_le_bytes());
            for value in values {
                match data_type {
                    4 => tail.extend_from_slice(&(*value as u16).to_le_bytes()),
                    6 => tail.extend_from_slice(&(*value as u32).to_le_bytes()),
                    5 => tail.extend_from_slice(&(*value as i32).to_le_bytes()),
                    _ => unimplemented!(),
                }
            }
        }
        tail
    }

    fn descriptor(data: &mut Vec<u8>, code: u16, data_type: u16, default: &[u8], current: &[u8], values: &[i64]) {
        data.extend_from_slice(&code.to_le_bytes());
        data.extend_from_slice(&data_type.to_le_bytes());
        data.push(1);
        data.push(1);
        data.extend_from_slice(default);
        data.extend_from_slice(current);
        data.push(2);
        data.extend_from_slice(&allowed_tail(data_type, values));
    }

    fn properties(iso: u32) -> Vec<u8> {
        let mut data = vec![0u8; 8];
        descriptor(&mut data, 0x500D, 6, &1250u32.to_le_bytes(), &1250u32.to_le_bytes(), &[10, 20, 40, 80, 160, 320, 640, 1250, 2500, 5000, 10000]);
        descriptor(&mut data, 0x5007, 4, &400u16.to_le_bytes(), &400u16.to_le_bytes(), &[140, 200, 280, 400, 560, 800, 1100, 1600, 2200]);
        descriptor(&mut data, 0xD21E, 6, &800u32.to_le_bytes(), &iso.to_le_bytes(), &[100, 200, 400, 800, 1600, 3200, 6400, 12800]);
        descriptor(&mut data, 0x5010, 5, &0i32.to_le_bytes(), &0i32.to_le_bytes(), &[-3000, -2000, -1000, 0, 1000, 2000, 3000]);
        descriptor(&mut data, 0x5005, 4, &2u16.to_le_bytes(), &2u16.to_le_bytes(), &[2, 4, 0x8010, 6, 0x8001, 0x8012]);
        data
    }

    fn write_packet(stream: &mut TcpStream, kind: u32, payload: &[u8]) {
        let mut frame = Vec::with_capacity(8 + payload.len());
        frame.extend_from_slice(&((8 + payload.len()) as u32).to_le_bytes());
        frame.extend_from_slice(&kind.to_le_bytes());
        frame.extend_from_slice(payload);
        stream.write_all(&frame).expect("write packet");
    }

    fn read_packet(stream: &mut TcpStream) -> (u32, Vec<u8>) {
        let mut header = [0u8; 8];
        stream.read_exact(&mut header).expect("packet header");
        let length = u32::from_le_bytes([header[0], header[1], header[2], header[3]]) as usize;
        let kind = u32::from_le_bytes([header[4], header[5], header[6], header[7]]);
        let mut payload = vec![0u8; length - 8];
        stream.read_exact(&mut payload).expect("packet payload");
        (kind, payload)
    }

    fn response(stream: &mut TcpStream, transaction: u32, data: Option<&[u8]>) {
        if let Some(data) = data {
            let mut start = Vec::new();
            start.extend_from_slice(&transaction.to_le_bytes());
            start.extend_from_slice(&(data.len() as u64).to_le_bytes());
            write_packet(stream, 0x0009, &start);
            let mut body = transaction.to_le_bytes().to_vec();
            body.extend_from_slice(data);
            write_packet(stream, 0x000C, &body);
        }
        let mut payload = 0x2001u16.to_le_bytes().to_vec();
        payload.extend_from_slice(&transaction.to_le_bytes());
        write_packet(stream, 0x0007, &payload);
    }

    /// The same `0xFFFFC003` package shape the body returns for a captured
    /// file: offset/length/ObjectInfo then the JPEG and the info.
    fn captured_package() -> Vec<u8> {
        let jpeg = [0xFFu8, 0xD8, 1, 2, 3, 0xFF, 0xD9];
        let name = "DSC02782.JPG";
        let units: Vec<u16> = name.encode_utf16().collect();
        let info_offset = 12 + jpeg.len();
        let mut info = vec![0u8; 0x35];
        info[4..6].copy_from_slice(&0x3801u16.to_le_bytes());
        info[0x34] = units.len() as u8;
        for unit in &units {
            info.extend_from_slice(&unit.to_le_bytes());
        }
        let mut package = Vec::new();
        package.extend_from_slice(&12u32.to_le_bytes());
        package.extend_from_slice(&(jpeg.len() as u32).to_le_bytes());
        package.extend_from_slice(&(info_offset as u32).to_le_bytes());
        package.extend_from_slice(&jpeg);
        package.extend_from_slice(&info);
        package
    }

    fn fake_sony_server() -> (u16, std::thread::JoinHandle<()>) {
        let listener = TcpListener::bind("127.0.0.1:0").expect("bind fake body");
        let port = listener.local_addr().unwrap().port();
        let handle = std::thread::spawn(move || {
            let (mut control, _) = listener.accept().expect("control connection");
            control.set_read_timeout(Some(Duration::from_secs(10))).unwrap();
            let (kind, _) = read_packet(&mut control);
            assert_eq!(kind, 0x0001, "init request");
            write_packet(&mut control, 0x0002, &1u32.to_le_bytes());

            let (mut events, _) = listener.accept().expect("event connection");
            events.set_read_timeout(Some(Duration::from_secs(10))).unwrap();
            let (kind, _) = read_packet(&mut events);
            assert_eq!(kind, 0x0003, "init event request");

            let mut iso = 800u32;
            let mut captured_handle = 0u32;
            // 7 handshake/property operations + 2 for ISO + 2 for focus + 4 for
            // capture + 1 for 0xD215 + 1 for GetObject.
            for _ in 0..17 {
                let (kind, payload) = read_packet(&mut control);
                assert_eq!(kind, 0x0006, "operation request");
                let phase = u32::from_le_bytes(payload[0..4].try_into().unwrap());
                let opcode = u16::from_le_bytes(payload[4..6].try_into().unwrap());
                let transaction = u32::from_le_bytes(payload[6..10].try_into().unwrap());
                let mut out = Vec::new();
                if phase == 2 {
                    let (start_kind, _) = read_packet(&mut control);
                    assert_eq!(start_kind, 0x0009);
                    let (end_kind, end) = read_packet(&mut control);
                    assert_eq!(end_kind, 0x000C);
                    out = end.get(4..).unwrap_or_default().to_vec();
                }
                match opcode {
                    0x1001 => response(&mut control, transaction, Some(&device_info())),
                    0x9202 => response(&mut control, transaction, Some(&extended_info())),
                    0x9209 => response(&mut control, transaction, Some(&properties(iso))),
                    0x9205 => {
                        iso = u32::from_le_bytes(out[..4].try_into().unwrap());
                        response(&mut control, transaction, None);
                    }
                    0x9204 => {
                        let property = u32::from_le_bytes(payload[10..14].try_into().unwrap());
                        let data = if property == 0xD215 { captured_handle.to_le_bytes().to_vec() } else { iso.to_le_bytes().to_vec() };
                        response(&mut control, transaction, Some(&data));
                    }
                    0x9207 => {
                        let control_code = u32::from_le_bytes(payload[10..14].try_into().unwrap());
                        if control_code == 0xD2C2 && out.first() == Some(&2) {
                            captured_handle = 0x1234_5678;
                        }
                        response(&mut control, transaction, None);
                    }
                    0x1009 => {
                        let handle = u32::from_le_bytes(payload[10..14].try_into().unwrap());
                        assert_eq!(handle, captured_handle, "GetObject handle");
                        response(&mut control, transaction, Some(&captured_package()));
                    }
                    0x9201 => response(&mut control, transaction, None),
                    0x1003 => response(&mut control, transaction, None),
                    other => panic!("unexpected opcode 0x{other:04X}"),
                }
            }
        });
        (port, handle)
    }

    #[test]
    fn camera_wifi_open_drives_the_tether_backend() {
        let (port, server) = fake_sony_server();
        let opened = call("camera.open", &format!(r#"{{"mode":"wifi","host":"127.0.0.1","port":{port},"timeoutMs":2000}}"#));
        assert_eq!(opened["ok"], true, "{opened}");
        assert_eq!(opened["result"]["pending"], true);
        assert_eq!(opened["result"]["simulated"], false);

        let status = wait_event(|event| event["event"] == "camera.status", Duration::from_secs(5)).expect("open emits a status event");
        assert_eq!(status["result"]["simulated"], false);
        assert_eq!(status["result"]["model"], "ZV-E10");
        assert_eq!(status["result"]["propertyCount"], 5);
        assert_eq!(status["result"]["iso"], "800");
        assert_eq!(status["result"]["shutter"], "1/8");
        assert_eq!(status["result"]["aperture"], "f/4");

        let set = call("camera.set", r#"{"name":"iso","value":1.0}"#);
        assert_eq!(set["ok"], true, "{set}");
        let status =
            wait_event(|event| event["event"] == "camera.status" && event["result"]["iso"] == "12800", Duration::from_secs(5)).expect("ISO write event");
        assert_eq!(status["result"]["iso"], "12800");

        let focus = call("camera.focus", "{}");
        assert_eq!(focus["ok"], true, "{focus}");
        let focused = wait_event(|event| event["event"] == "camera.focused", Duration::from_secs(5)).expect("focus event");
        assert_eq!(focused["result"]["focus"], "AF-S 已合焦");

        let capture_path = std::env::temp_dir().join(format!("photocraft-capture-{}-{port}.jpg", std::process::id()));
        let capture_params = format!(r#"{{"path":{}}}"#, serde_json::to_string(capture_path.to_str().unwrap()).unwrap());
        let capture = call("camera.capture", &capture_params);
        assert_eq!(capture["ok"], true, "{capture}");
        let captured = wait_event(|event| event["event"] == "camera.captured", Duration::from_secs(5)).expect("capture event");
        assert_eq!(captured["result"]["shots"], 1);
        assert_eq!(captured["result"]["name"], "DSC02782.JPG");
        assert_eq!(captured["result"]["bytes"], 7);
        assert_eq!(std::fs::read(&capture_path).expect("captured file"), [0xFF, 0xD8, 1, 2, 3, 0xFF, 0xD9]);
        let _ = std::fs::remove_file(&capture_path);
        server.join().expect("fake body");
    }

    /// A body that accepts the socket but never answers is the worst case for a
    /// synchronous connect. The command must return before the timeout, leave a
    /// pending snapshot, and deliver the failure as an event on the worker.
    /// A simulated status left in the queue must not answer for a Wi-Fi body.
    /// If it did, the page would flip back to `simulated:true` right after the
    /// pending reply and hide the real connection failure.
    #[test]
    fn switching_to_wifi_drops_queued_simulated_events() {
        let _ = call("camera.open", "{}");
        let opened = call("camera.open", r#"{"mode":"wifi","host":"127.0.0.1","port":1,"timeoutMs":500}"#);
        assert_eq!(opened["ok"], true, "{opened}");
        assert_eq!(opened["result"]["pending"], true);
        let event =
            wait_event(|event| event["event"] == "camera.error" || event["event"] == "camera.status", Duration::from_secs(5)).expect("Wi-Fi outcome event");
        assert_eq!(event["event"], "camera.error", "a simulated status leaked into the Wi-Fi session: {event}");
        assert_eq!(event["result"]["simulated"], false);
        assert!(event["result"]["error"].as_str().unwrap_or("").contains("连接失败"), "{event}");
    }

    #[test]
    fn camera_open_returns_before_the_worker_connects() {
        let listener = TcpListener::bind("127.0.0.1:0").expect("bind stalled body");
        let port = listener.local_addr().unwrap().port();
        let stalled = std::thread::spawn(move || {
            let (_stream, _) = listener.accept().expect("accept");
            std::thread::sleep(Duration::from_millis(900));
        });

        let started = std::time::Instant::now();
        let opened = call("camera.open", &format!(r#"{{"mode":"wifi","host":"127.0.0.1","port":{port},"timeoutMs":500}}"#));
        let elapsed = started.elapsed();
        assert!(elapsed < Duration::from_millis(250), "camera.open blocked its caller for {elapsed:?}");
        assert_eq!(opened["ok"], true, "{opened}");
        assert_eq!(opened["result"]["pending"], true);

        let state = call("camera.state", "{}");
        assert_eq!(state["result"]["pending"], true);

        let error = wait_event(|event| event["event"] == "camera.error", Duration::from_secs(5)).expect("connection failure event");
        assert_eq!(error["result"]["connected"], false);
        assert!(!error["result"]["error"].as_str().unwrap_or("").is_empty(), "{error}");
        stalled.join().expect("stalled body");
    }

    #[test]
    fn opening_a_new_body_clears_stale_events() {
        let _ = call("camera.open", "{}");
        let _ = next_event().expect("first open status");
        let again = call("camera.open", "{}");
        assert_eq!(again["ok"], true);
        assert_eq!(next_event().expect("second open status")["event"], "camera.status");
        assert!(next_event().is_none(), "a status from the previous body survived open");
    }

    #[test]
    fn camera_commands_drive_the_simulated_body() {
        let opened = call("camera.open", "{}");
        assert_eq!(opened["ok"], true);
        assert_eq!(opened["result"]["connected"], true);
        assert_eq!(opened["result"]["simulated"], true);

        let status = next_event().expect("open emits a status event");
        assert_eq!(status["event"], "camera.status");
        assert_eq!(status["result"]["connected"], true);

        let set = call("camera.set", r#"{"name":"iso","value":1.0}"#);
        assert_eq!(set["result"]["iso"], "12800");
        let status = next_event().expect("set emits a status event");
        assert_eq!(status["event"], "camera.status");
        assert_eq!(status["result"]["iso"], "12800");

        let wb = call("camera.set", r#"{"name":"wb","value":0.4}"#);
        assert_eq!(wb["result"]["wb"], "阴天");
        let status = next_event().expect("white balance emits a status event");
        assert_eq!(status["event"], "camera.status");
        assert_eq!(status["result"]["wb"], "阴天");

        let aspect = call("camera.set", r#"{"name":"aspect","value":1.0}"#);
        assert_eq!(aspect["result"]["aspect"], "1:1");
        let status = next_event().expect("aspect emits a status event");
        assert_eq!(status["event"], "camera.status");
        assert_eq!(status["result"]["aspect"], "1:1");

        let focus = call("camera.focus", "{}");
        assert_eq!(focus["result"]["focus"], "AF-S 已合焦");
        let focused = next_event().expect("focus emits an event");
        assert_eq!(focused["event"], "camera.focused");
        assert_eq!(focused["result"]["focus"], "AF-S 已合焦");

        let capture = call("camera.capture", "{}");
        assert_eq!(capture["result"]["shots"], 1);
        let captured = next_event().expect("capture emits a captured event");
        assert_eq!(captured["event"], "camera.captured");
        assert_eq!(captured["result"]["shots"], 1);
        assert!(next_event().is_none());
    }

    #[test]
    fn simulated_capture_writes_the_fixture_when_a_path_is_given() {
        let _ = call("camera.open", "{}");
        let _ = next_event();
        let path = std::env::temp_dir().join(format!("photocraft-sim-capture-{}.jpg", std::process::id()));
        let params = format!(r#"{{"path":{}}}"#, serde_json::to_string(path.to_str().unwrap()).unwrap());
        let reply = call("camera.capture", &params);
        assert_eq!(reply["ok"], true, "{reply}");
        assert_eq!(reply["result"]["shots"], 1);
        assert_eq!(reply["result"]["name"], "simulated-capture.jpg");
        assert_eq!(reply["result"]["file"], path.to_str().unwrap());
        let bytes = std::fs::read(&path).expect("capture file");
        assert!(bytes.starts_with(&[0xFF, 0xD8]), "not a JPEG");
        assert_eq!(bytes.len(), SIMULATED_CAPTURE.len());
        let _ = std::fs::remove_file(&path);
        let captured = next_event().expect("capture event");
        assert_eq!(captured["event"], "camera.captured");
        assert_eq!(captured["result"]["name"], "simulated-capture.jpg");
    }

    #[test]
    fn camera_commands_reject_bad_params() {
        let missing_name = call("camera.set", r#"{"value":1}"#);
        assert_eq!(missing_name["ok"], false);
        let missing_value = call("camera.set", r#"{"name":"iso"}"#);
        assert_eq!(missing_value["ok"], false);
        let unknown = call("camera.set", r#"{"name":"nope","value":1}"#);
        assert_eq!(unknown["ok"], false);
        let unknown_command = call("camera.nope", "{}");
        assert_eq!(unknown_command["ok"], false);
    }

    #[test]
    fn capture_requires_a_connection() {
        let reply = call("camera.capture", "{}");
        assert_eq!(reply["ok"], false);
        assert_eq!(reply["error"], "camera not connected");
    }

    #[test]
    fn drag_burst_coalesces_status_events() {
        let _ = call("camera.open", "{}");
        for step in 0..40 {
            let value = step as f64 / 40.0;
            let _ = call("camera.set", &format!(r#"{{"name":"iso","value":{value}}}"#));
        }
        let status = next_event().expect("one coalesced status for the whole drag");
        assert_eq!(status["event"], "camera.status");
        assert_eq!(status["result"]["iso"], "12800");
        assert!(next_event().is_none(), "a drag must not queue one status per step");
    }

    #[test]
    fn event_queue_is_bounded() {
        let _ = call("camera.open", "{}");
        for _ in 0..(MAX_CAMERA_EVENTS * 4) {
            let _ = call("camera.capture", "{}");
        }
        let mut count = 0;
        while let Some(event) = next_event() {
            assert_eq!(event["event"], "camera.captured");
            count += 1;
        }
        assert_eq!(count, MAX_CAMERA_EVENTS, "queue keeps only the newest events");
    }

    fn live_view_package() -> Vec<u8> {
        let jpeg = [0xFFu8, 0xD8, 7, 6, 5, 0xFF, 0xD9];
        let mut package = Vec::new();
        package.extend_from_slice(&8u32.to_le_bytes());
        package.extend_from_slice(&(jpeg.len() as u32).to_le_bytes());
        package.extend_from_slice(&jpeg);
        package
    }

    /// Serves the handshake, then one live frame per GetObject for the Sony
    /// live-view handle until the client closes the session.
    fn fake_live_sony_server() -> (u16, std::thread::JoinHandle<()>) {
        let listener = TcpListener::bind("127.0.0.1:0").expect("bind fake body");
        let port = listener.local_addr().unwrap().port();
        let handle = std::thread::spawn(move || {
            let (mut control, _) = listener.accept().expect("control connection");
            control.set_read_timeout(Some(Duration::from_secs(10))).unwrap();
            let (kind, _) = read_packet(&mut control);
            assert_eq!(kind, 0x0001, "init request");
            write_packet(&mut control, 0x0002, &1u32.to_le_bytes());

            let (mut events, _) = listener.accept().expect("event connection");
            events.set_read_timeout(Some(Duration::from_secs(10))).unwrap();
            let (kind, _) = read_packet(&mut events);
            assert_eq!(kind, 0x0003, "init event request");

            let mut iso = 800u32;
            control.set_read_timeout(Some(Duration::from_secs(2))).unwrap();
            loop {
                let mut header = [0u8; 8];
                if control.read_exact(&mut header).is_err() {
                    break;
                }
                let length = u32::from_le_bytes([header[0], header[1], header[2], header[3]]) as usize;
                let kind = u32::from_le_bytes([header[4], header[5], header[6], header[7]]);
                let mut payload = vec![0u8; length - 8];
                control.read_exact(&mut payload).expect("packet payload");
                assert_eq!(kind, 0x0006, "operation request");
                let phase = u32::from_le_bytes(payload[0..4].try_into().unwrap());
                let opcode = u16::from_le_bytes(payload[4..6].try_into().unwrap());
                let transaction = u32::from_le_bytes(payload[6..10].try_into().unwrap());
                let mut out = Vec::new();
                if phase == 2 {
                    let (start_kind, _) = read_packet(&mut control);
                    assert_eq!(start_kind, 0x0009);
                    let (end_kind, end) = read_packet(&mut control);
                    assert_eq!(end_kind, 0x000C);
                    out = end.get(4..).unwrap_or_default().to_vec();
                }
                match opcode {
                    0x1001 => response(&mut control, transaction, Some(&device_info())),
                    0x9202 => response(&mut control, transaction, Some(&extended_info())),
                    0x9209 => response(&mut control, transaction, Some(&properties(iso))),
                    0x9205 => {
                        iso = u32::from_le_bytes(out[..4].try_into().unwrap());
                        response(&mut control, transaction, None);
                    }
                    0x9204 => {
                        let property = u32::from_le_bytes(payload[10..14].try_into().unwrap());
                        let data = if property == 0xD215 { 0u32.to_le_bytes().to_vec() } else { iso.to_le_bytes().to_vec() };
                        response(&mut control, transaction, Some(&data));
                    }
                    0x9207 => response(&mut control, transaction, None),
                    0x1009 => {
                        let handle = u32::from_le_bytes(payload[10..14].try_into().unwrap());
                        let data = if handle == 0xFFFF_C002 { live_view_package() } else { captured_package() };
                        response(&mut control, transaction, Some(&data));
                    }
                    0x9201 => response(&mut control, transaction, None),
                    0x1003 => response(&mut control, transaction, None),
                    other => panic!("unexpected opcode 0x{other:04X}"),
                }
            }
        });
        (port, handle)
    }

    #[test]
    fn simulated_live_view_serves_the_fixture_and_toggles() {
        let opened = call("camera.open", "{}");
        assert_eq!(opened["result"]["live"], true);
        let required = pc_camera_live_frame(std::ptr::null_mut(), 0);
        assert_eq!(required, -(SIMULATED_CAPTURE.len() as i64));
        let mut buffer = vec![0u8; SIMULATED_CAPTURE.len()];
        let written = pc_camera_live_frame(buffer.as_mut_ptr(), buffer.len());
        assert_eq!(written as usize, SIMULATED_CAPTURE.len());
        assert_eq!(buffer, SIMULATED_CAPTURE);

        let off = call("camera.liveView", r#"{"on":false}"#);
        assert_eq!(off["result"]["live"], false);
        assert_eq!(pc_camera_live_frame(std::ptr::null_mut(), 0), 0, "no frame once the stream stops");
    }

    #[test]
    fn wifi_live_view_serves_frames_from_the_body() {
        let (port, server) = fake_live_sony_server();
        let opened = call("camera.open", &format!(r#"{{"mode":"wifi","host":"127.0.0.1","port":{port},"timeoutMs":2000}}"#));
        assert_eq!(opened["result"]["pending"], true);
        assert!(
            wait_event(|event| event["event"] == "camera.status" && event["result"]["connected"] == true, Duration::from_secs(5)).is_some(),
            "connect status"
        );

        let on = call("camera.liveView", r#"{"on":true}"#);
        assert_eq!(on["ok"], true, "{on}");
        assert!(
            wait_event(|event| event["event"] == "camera.status" && event["result"]["live"] == true, Duration::from_secs(5)).is_some(),
            "live status"
        );

        let jpeg = [0xFFu8, 0xD8, 7, 6, 5, 0xFF, 0xD9];
        let deadline = std::time::Instant::now() + Duration::from_secs(5);
        let mut frame = Vec::new();
        while std::time::Instant::now() < deadline {
            let required = pc_camera_live_frame(std::ptr::null_mut(), 0);
            if required < 0 {
                let mut buffer = vec![0u8; (-required) as usize];
                let written = pc_camera_live_frame(buffer.as_mut_ptr(), buffer.len());
                if written > 0 {
                    buffer.truncate(written as usize);
                    frame = buffer;
                    break;
                }
            }
            std::thread::sleep(Duration::from_millis(20));
        }
        assert_eq!(frame, jpeg, "the worker must copy the body's live view JPEG");

        let off = call("camera.liveView", r#"{"on":false}"#);
        assert_eq!(off["ok"], true, "{off}");
        assert!(
            wait_event(|event| event["event"] == "camera.status" && event["result"]["live"] == false, Duration::from_secs(5)).is_some(),
            "live off status"
        );

        // Back to the simulated body so the worker closes the socket and the
        // server thread can finish.
        let _ = call("camera.open", "{}");
        server.join().expect("live server exits after the session closes");
    }

    #[test]
    fn legacy_entry_points_share_the_command_path() {
        let opened = take(pc_camera_open());
        assert_eq!(opened["result"]["connected"], true);
        let _ = next_event();
        let name = CString::new("aperture").unwrap();
        let set = take(pc_camera_set(name.as_ptr(), 1.0));
        assert_eq!(set["result"]["aperture"], "f/16");
        let _ = next_event();
    }
}

#[cfg(test)]
mod navigation_invalidation_tests {
    use super::*;

    #[test]
    fn queries_keep_navigation_but_edits_and_history_invalidate_it() {
        let mut session = photocraft_engine::Session::new();
        let (result, changed) = execute_tracking_document(&mut session, "file.new", json!({"width": 32, "height": 24}));
        result.unwrap();
        assert!(changed);
        for id in ["file.fileInfo", "layer.list"] {
            let (result, changed) = execute_tracking_document(&mut session, id, json!({}));
            result.unwrap();
            assert!(!changed, "{id} must preserve the navigation image");
        }
        for id in ["layer.new.layer", "edit.undo", "edit.redo", "history.undo", "history.redo"] {
            let (result, changed) = execute_tracking_document(&mut session, id, json!({}));
            result.unwrap();
            assert!(changed, "{id} must invalidate the navigation image");
        }
        let (result, changed) = execute_tracking_document(&mut session, "unknown.command", json!({}));
        assert!(result.is_err());
        assert!(!changed);
    }
}
