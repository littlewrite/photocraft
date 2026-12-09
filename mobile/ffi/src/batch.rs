//! Mobile jobs reuse the registered batch command on a private worker session.
//! Cancellation stops before the next photo; an in-flight photo finishes.

use std::collections::{HashMap, HashSet};
use std::path::PathBuf;
use std::sync::atomic::{AtomicBool, AtomicU64, Ordering};
use std::sync::{Arc, Mutex, OnceLock};

use serde_json::{json, Value};

const MAX_INPUTS: usize = 256;
const MAX_JOBS: usize = 8;
const ADJUSTMENTS: &[&str] = &[
    "layer.newAdjustmentLayer.exposure",
    "layer.newAdjustmentLayer.hueSaturation",
    "layer.newAdjustmentLayer.brightnessContrast",
    "layer.newAdjustmentLayer.colorBalance",
    "image.imageSize",
];
static NEXT_ID: AtomicU64 = AtomicU64::new(1);
static JOBS: OnceLock<Mutex<HashMap<u64, Arc<Job>>>> = OnceLock::new();

struct Request {
    inputs: Vec<String>,
    output: PathBuf,
    steps: Value,
    format: String,
}

impl Request {
    fn parse(params: &Value) -> Result<Self, String> {
        let inputs = params["inputs"].as_array().ok_or("inputs must be an array of scoped file paths")?;
        if inputs.is_empty() || inputs.len() > MAX_INPUTS {
            return Err(format!("select between 1 and {MAX_INPUTS} photos"));
        }
        let mut seen = HashSet::new();
        let inputs = inputs
            .iter()
            .map(|input| {
                let path = input.as_str().filter(|path| !path.is_empty() && !path.contains('\0')).ok_or("invalid input path")?;
                if !PathBuf::from(path).is_absolute() {
                    return Err("input paths must be absolute".to_string());
                }
                if !seen.insert(path) {
                    return Err("duplicate input path".to_string());
                }
                Ok(path.to_string())
            })
            .collect::<Result<Vec<_>, String>>()?;
        let output = PathBuf::from(params["output"].as_str().filter(|path| !path.is_empty()).ok_or("output folder is required")?);
        if !output.is_absolute() {
            return Err("output folder must be absolute".to_string());
        }
        let steps = params["steps"].as_array().ok_or("steps must be an array")?;
        if steps.len() > 16 {
            return Err("at most 16 adjustment steps are supported".to_string());
        }
        for step in steps {
            let pair = step.as_array().filter(|pair| pair.len() == 2).ok_or("each step must be [command, params]")?;
            let id = pair[0].as_str().ok_or("step command must be a string")?;
            if !ADJUSTMENTS.contains(&id) || !pair[1].is_object() {
                return Err(format!("unsupported mobile batch adjustment: {id}"));
            }
            if photocraft_engine::find(id).is_none() {
                return Err(format!("unregistered adjustment: {id}"));
            }
        }
        let format = params.get("format").and_then(Value::as_str).unwrap_or("png");
        if !matches!(format, "png" | "jpg") {
            return Err("format must be png or jpg".to_string());
        }
        Ok(Self { inputs, output, steps: json!(steps), format: format.to_string() })
    }
}

struct Job {
    cancel: AtomicBool,
    state: Mutex<Value>,
}

impl Job {
    fn new(id: u64, inputs: &[String]) -> Self {
        Self {
            cancel: AtomicBool::new(false),
            state: Mutex::new(json!({
                "id": id, "state": "running", "completed": 0, "total": inputs.len(),
                "cancelRequested": false, "output": null, "error": null,
                "items": inputs.iter().map(|path| json!({"source": path, "state": "pending", "files": [], "error": null})).collect::<Vec<_>>()
            })),
        }
    }

    fn update(&self, f: impl FnOnce(&mut Value)) {
        let mut state = self.state.lock().unwrap_or_else(|error| error.into_inner());
        f(&mut state);
    }

    fn snapshot(&self) -> Value {
        self.state.lock().unwrap_or_else(|error| error.into_inner()).clone()
    }

    fn terminal(&self) -> bool {
        self.snapshot()["state"] != "running"
    }

    fn finish(&self, error: Option<String>) {
        self.update(|state| {
            let cancelled = self.cancel.load(Ordering::Acquire);
            let failed = state["items"].as_array().is_some_and(|items| items.iter().any(|item| item["state"] == "failed"));
            state["state"] = json!(if error.is_some() {
                "failed"
            } else if cancelled {
                "cancelled"
            } else if failed {
                "completedWithErrors"
            } else {
                "done"
            });
            state["error"] = json!(error);
            if let Some(items) = state["items"].as_array_mut() {
                for item in items {
                    if item["state"] == "pending" || item["state"] == "running" {
                        item["state"] = json!(if cancelled { "cancelled" } else { "failed" });
                    }
                }
            }
        });
    }
}

fn jobs() -> &'static Mutex<HashMap<u64, Arc<Job>>> {
    JOBS.get_or_init(|| Mutex::new(HashMap::new()))
}

pub(super) fn command(id: &str, params: &Value) -> Value {
    let result = std::panic::catch_unwind(std::panic::AssertUnwindSafe(|| dispatch(id, params))).unwrap_or_else(|_| Err("batch adapter panicked".to_string()));
    match result {
        Ok(result) => json!({"ok": true, "result": result}),
        Err(error) => json!({"ok": false, "error": error}),
    }
}

fn dispatch(command: &str, params: &Value) -> Result<Value, String> {
    if command == "batch.start" {
        let request = Request::parse(params)?;
        let mut jobs = jobs().lock().map_err(|_| "batch registry unavailable")?;
        if jobs.values().any(|job| !job.terminal()) {
            return Err("a batch is already running".to_string());
        }
        if jobs.len() >= MAX_JOBS {
            return Err("release completed batch jobs before starting another".to_string());
        }
        let id = NEXT_ID.fetch_add(1, Ordering::Relaxed);
        let job = Arc::new(Job::new(id, &request.inputs));
        let worker = Arc::clone(&job);
        std::thread::Builder::new()
            .name("photocraft-batch".to_string())
            .spawn(move || {
                let outcome = std::panic::catch_unwind(std::panic::AssertUnwindSafe(|| run(&worker, request)));
                worker.finish(match outcome {
                    Ok(Ok(())) => None,
                    Ok(Err(error)) => Some(error),
                    Err(_) => Some("batch worker panicked".to_string()),
                });
            })
            .map_err(|error| format!("cannot start batch worker: {error}"))?;
        jobs.insert(id, Arc::clone(&job));
        return Ok(job.snapshot());
    }
    if !matches!(command, "batch.state" | "batch.cancel" | "batch.release") {
        return Err(format!("unknown command {command}"));
    }
    let id = params["id"].as_u64().ok_or("batch job id is required")?;
    let mut jobs = jobs().lock().map_err(|_| "batch registry unavailable")?;
    let job = jobs.get(&id).ok_or("unknown batch job")?;
    match command {
        "batch.cancel" => {
            // Serialize the cancel flag with completion so cancelling an already
            // finished job cannot change its outcome.
            job.update(|state| {
                if state["state"] == "running" {
                    job.cancel.store(true, Ordering::Release);
                    state["cancelRequested"] = json!(true);
                }
            });
            Ok(job.snapshot())
        }
        "batch.release" => {
            if !job.terminal() {
                return Err("cancel and wait for the current photo before releasing the batch".to_string());
            }
            jobs.remove(&id);
            Ok(json!({"released": id}))
        }
        _ => Ok(job.snapshot()),
    }
}

fn output_folder(parent: &std::path::Path) -> Result<PathBuf, String> {
    std::fs::create_dir_all(parent).map_err(|error| format!("output folder: {error}"))?;
    // Atomic directory creation reserves the destination across launches and
    // processes. Repeated source names never overwrite another photo's output.
    for _ in 0..1024 {
        let path = parent.join(format!("batch-{}", NEXT_ID.fetch_add(1, Ordering::Relaxed)));
        match std::fs::create_dir(&path) {
            Ok(()) => return Ok(path),
            Err(error) if error.kind() == std::io::ErrorKind::AlreadyExists => continue,
            Err(error) => return Err(format!("batch output: {error}")),
        }
    }
    Err("cannot reserve a batch output folder".to_string())
}

fn run(job: &Job, request: Request) -> Result<(), String> {
    let output = output_folder(&request.output)?;
    job.update(|state| state["output"] = json!(output));
    for (index, input) in request.inputs.iter().enumerate() {
        if job.cancel.load(Ordering::Acquire) {
            break;
        }
        job.update(|state| state["items"][index]["state"] = json!("running"));
        let result = process(input, &output.join(format!("{:04}", index + 1)), &request.steps, &request.format);
        job.update(|state| {
            let item = &mut state["items"][index];
            match result {
                Ok(files) => {
                    item["state"] = json!("succeeded");
                    item["files"] = json!(files);
                }
                Err(error) => {
                    item["state"] = json!("failed");
                    item["error"] = json!(error);
                }
            }
            state["completed"] = json!(index + 1);
        });
    }
    Ok(())
}

fn process(input: &str, output: &std::path::Path, steps: &Value, format: &str) -> Result<Vec<String>, String> {
    if !std::path::Path::new(input).is_file() {
        return Err("input is not a readable file".to_string());
    }
    // Both the worker and the engine's scratch document belong to this thread;
    // neither borrows the editor's thread-local session or render surface.
    let mut session = photocraft_engine::Session::new();
    let result = session
        .execute(
            "file.automate.batch",
            json!({
                "input": [input], "output": output, "format": format, "steps": steps,
                "includeNonImages": true
            }),
        )
        .map_err(|error| error.to_string())?;
    if result["errors"].as_array().is_some_and(|errors| !errors.is_empty()) {
        return Err(result["errors"].to_string());
    }
    if result["cancelled"] == true {
        return Err("engine batch was cancelled".to_string());
    }
    let files = result["files"].as_array().ok_or("engine returned no output list")?.iter().filter_map(Value::as_str).map(str::to_string).collect::<Vec<_>>();
    if files.len() != 1 {
        return Err(format!("expected one output, received {}", files.len()));
    }
    Ok(files)
}

#[cfg(test)]
mod tests;
