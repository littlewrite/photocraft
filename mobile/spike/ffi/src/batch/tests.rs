use super::*;

struct Temp(PathBuf);
impl Temp {
    fn new() -> Self {
        let path = std::env::temp_dir().join(format!("photocraft-mobile-batch-{}-{}", std::process::id(), NEXT_ID.fetch_add(1, Ordering::Relaxed)));
        std::fs::create_dir(&path).unwrap();
        Self(path)
    }
    fn image(&self, name: &str, value: u8) -> String {
        let image = photocraft_codecs::Image::from_u8(8, 4, photocraft_codecs::ChannelLayout::Rgb, vec![value; 96]).unwrap();
        let bytes = photocraft_codecs::encode(&image, photocraft_codecs::Format::Png, &Default::default()).unwrap();
        let path = self.0.join(name);
        std::fs::create_dir_all(path.parent().unwrap()).unwrap();
        std::fs::write(&path, bytes).unwrap();
        path.to_string_lossy().into_owned()
    }
}
impl Drop for Temp {
    fn drop(&mut self) {
        let _ = std::fs::remove_dir_all(&self.0);
    }
}

fn wait(id: u64) -> Value {
    let started = std::time::Instant::now();
    loop {
        let result = command("batch.state", &json!({"id": id}));
        assert_eq!(result["ok"], true, "{result}");
        if result["result"]["state"] != "running" {
            return result["result"].clone();
        }
        assert!(started.elapsed().as_secs() < 30, "batch did not finish");
        std::thread::sleep(std::time::Duration::from_millis(5));
    }
}

#[test]
fn selection_and_steps_are_validated_before_starting() {
    let tmp = Temp::new();
    let input = tmp.image("one.png", 80);
    let base = json!({"inputs": [input], "output": tmp.0, "steps": []});
    assert!(Request::parse(&base).is_ok());
    for change in [
        json!({"inputs": []}),
        json!({"inputs": [input, input]}),
        json!({"inputs": ["relative.png"]}),
        json!({"output": "relative"}),
        json!({"format": "unknown"}),
        json!({"steps": [["file.save", {"path": input}]]}),
        json!({"steps": [["actions.play", {}]]}),
        json!({"steps": [["layer.newAdjustmentLayer.exposure", null]]}),
    ] {
        let mut params = base.clone();
        params.as_object_mut().unwrap().extend(change.as_object().unwrap().clone());
        assert!(Request::parse(&params).is_err(), "{params}");
    }
}

#[test]
fn worker_reuses_real_adjustments_preserves_sources_and_reports_partial_failure() {
    let tmp = Temp::new();
    let a = tmp.image("a/same.png", 80);
    let b = tmp.image("b/same.png", 120);
    let before_a = std::fs::read(&a).unwrap();
    let before_b = std::fs::read(&b).unwrap();
    // The editing session remains on the caller's thread and must not change.
    assert_eq!(crate::pc_engine_create(64, 48), 0);
    let started = command(
        "batch.start",
        &json!({
            "inputs": [a, tmp.0.join("missing.png"), b], "output": tmp.0.join("results"),
            "steps": [["layer.newAdjustmentLayer.exposure", {"exposure": 1.0}], ["image.imageSize", {"percent": 50}]]
        }),
    );
    assert_eq!(started["ok"], true, "{started}");
    let id = started["result"]["id"].as_u64().unwrap();
    let result = wait(id);
    assert_eq!(result["state"], "completedWithErrors", "{result}");
    assert_eq!(result["completed"], 3);
    assert_eq!(result["items"][1]["state"], "failed");
    assert!(result["items"][1]["error"].as_str().unwrap().contains("readable file"));
    let mut outputs = Vec::new();
    for index in [0, 2] {
        assert_eq!(result["items"][index]["state"], "succeeded", "{result}");
        let output = result["items"][index]["files"][0].as_str().unwrap();
        let bytes = std::fs::read(output).unwrap();
        // PNG IHDR carries the dimensions independently of our command plan.
        assert_eq!(u32::from_be_bytes(bytes[16..20].try_into().unwrap()), 4);
        assert_eq!(u32::from_be_bytes(bytes[20..24].try_into().unwrap()), 2);
        let rgba = photocraft_codecs::decode(&bytes).unwrap().to_rgba8();
        let source_gray = if index == 0 { 80 } else { 120 };
        assert!(rgba[0] > source_gray, "+1 EV must actually brighten the exported pixels: {}", rgba[0]);
        let original = if index == 0 { &before_a } else { &before_b };
        assert_ne!(&bytes, original);
        outputs.push(output.to_string());
    }
    assert_ne!(outputs[0], outputs[1], "identical input names must not collide");
    assert_eq!(std::fs::read(&a).unwrap(), before_a);
    assert_eq!(std::fs::read(&b).unwrap(), before_b);
    crate::SESSION.with(|slot| {
        let slot = slot.borrow();
        let doc = &slot.as_ref().unwrap().active().unwrap().doc;
        assert_eq!((doc.size.width, doc.size.height), (64, 48));
    });
    let cancelled = command("batch.cancel", &json!({"id": id}));
    assert_eq!(cancelled["result"]["state"], "completedWithErrors");
    assert_eq!(command("batch.release", &json!({"id": id}))["ok"], true);
    assert_eq!(command("batch.state", &json!({"id": id}))["ok"], false);
    crate::pc_engine_destroy();
}

#[test]
fn cancellation_keeps_unstarted_photos_untouched_and_output_reservations_are_unique() {
    let tmp = Temp::new();
    let input = tmp.image("one.png", 80);
    let request = Request::parse(&json!({"inputs": [input], "output": tmp.0, "steps": []})).unwrap();
    let job = Job::new(9000, &request.inputs);
    job.cancel.store(true, Ordering::Release);
    run(&job, request).unwrap();
    job.finish(None);
    let snapshot = job.snapshot();
    assert_eq!(snapshot["state"], "cancelled");
    assert_eq!(snapshot["completed"], 0);
    assert_eq!(snapshot["items"][0]["state"], "cancelled");
    let folder = PathBuf::from(snapshot["output"].as_str().unwrap());
    assert_eq!(std::fs::read_dir(&folder).unwrap().count(), 0);
    assert_ne!(folder, output_folder(&tmp.0).unwrap());
}

#[test]
fn output_errors_are_failures_and_are_never_reported_as_success() {
    let tmp = Temp::new();
    let input = tmp.image("one.png", 80);
    let request = Request::parse(&json!({"inputs": [input], "output": input, "steps": []})).unwrap();
    let job = Job::new(9001, &request.inputs);
    let error = run(&job, request).unwrap_err();
    job.finish(Some(error));
    let snapshot = job.snapshot();
    assert_eq!(snapshot["state"], "failed");
    assert!(snapshot["error"].as_str().unwrap().contains("output folder"));
    assert_eq!(snapshot["items"][0]["state"], "failed");
}
