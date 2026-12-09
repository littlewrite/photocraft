//! The Camera destination shares one worker and one session with the File menu entry.

mod diagnostics;
mod discovery;
mod workspace;

use std::io::{Cursor, Write};
use std::net::{IpAddr, SocketAddr};
use std::path::{Path, PathBuf};
use std::sync::mpsc::{self, Receiver, Sender, TryRecvError};
use std::time::{Duration, Instant};

use craft::ui::runtime::access::{Politeness, announce};
use photocraft_tether::{CameraOptions, CameraSnapshot, TetherCamera};

enum Reply {
    Ready(Box<CameraSnapshot>),
    Frame(egui::ColorImage, Duration),
    PreviewPending(u16),
    Finished(Result<(), String>),
}

const MAX_PREVIEW_POLLS: usize = 120;

#[derive(Default)]
pub(super) struct Panel {
    pub(super) visible: bool,
    directory: Option<PathBuf>,
    host: String,
    port: String,
    status: String,
    camera: Option<CameraSnapshot>,
    discovery: Option<Receiver<Result<Vec<discovery::Camera>, String>>>,
    devices: Vec<discovery::Camera>,
    discovery_status: String,
    searched: bool,
    streaming: bool,
    next_frame: Option<Instant>,
    texture: Option<egui::TextureHandle>,
    replies: Option<Receiver<Reply>>,
    requests: Option<Sender<()>>,
    ready: bool,
    preview_waits: usize,
    monitor_open: bool,
    preview_expanded: bool,
    preview_grid: bool,
}

impl super::PhotocraftApp {
    pub fn set_camera_config_dir(&mut self, directory: Option<PathBuf>) {
        self.sony_camera.directory = directory;
        self.sony_camera.port = "15740".into();
    }
}

fn pairing_id(directory: &Path) -> Result<[u8; 16], String> {
    let path = directory.join("camera-client-id");
    std::fs::create_dir_all(directory).map_err(|error| error.to_string())?;
    match std::fs::File::create_new(&path) {
        Ok(mut file) => {
            let guid = uuid::Uuid::new_v4().into_bytes();
            file.write_all(&guid).map_err(|error| error.to_string())?;
            Ok(guid)
        }
        Err(error) if error.kind() == std::io::ErrorKind::AlreadyExists => {
            std::fs::read(path).map_err(|error| error.to_string())?.try_into().map_err(|_| tl!("Invalid camera pairing ID").to_owned())
        }
        Err(error) => Err(error.to_string()),
    }
}

fn decode(jpeg: Vec<u8>) -> Result<egui::ColorImage, String> {
    let mut reader = image::ImageReader::with_format(Cursor::new(jpeg), image::ImageFormat::Jpeg);
    let mut limits = image::Limits::default();
    limits.max_image_width = Some(4096);
    limits.max_image_height = Some(4096);
    limits.max_alloc = Some(64 << 20);
    reader.limits(limits);
    let pixels = reader.decode().map_err(|error| error.to_string())?.into_rgb8();
    Ok(egui::ColorImage::from_rgb([pixels.width() as usize, pixels.height() as usize], pixels.as_raw()))
}

fn session(endpoint: SocketAddr, directory: PathBuf, requests: Receiver<()>, publish: &impl Fn(Reply)) -> Result<(), String> {
    let options = CameraOptions { name: "PhotoCraft macOS".into(), guid: pairing_id(&directory)?, ..Default::default() };
    log::info!(target: "photocraft_camera", "starting camera connection");
    let mut link = diagnostics::Factory::new(endpoint);
    let mut camera = TetherCamera::open(&mut link, options).map_err(|error| error.to_string())?;
    let snapshot = camera.snapshot();
    log::info!(target: "photocraft_camera", "handshake complete; {} properties", snapshot.property_count);
    let mut first_frame = true;
    let mut preview_waiting = false;
    publish(Reply::Ready(Box::new(snapshot)));
    while requests.recv().is_ok() {
        let start = Instant::now();
        let jpeg = match camera.live_view_frame() {
            Ok(jpeg) => jpeg,
            Err(photocraft_tether::Error::LiveViewNotReady(code)) => {
                if !preview_waiting {
                    log::info!(target: "photocraft_camera", "preview warming up: code=0x{code:04X}");
                    preview_waiting = true;
                }
                publish(Reply::PreviewPending(code));
                continue;
            }
            Err(error) => return Err(format!("{}: {error}", tl!("Preview request failed"))),
        };
        if preview_waiting {
            log::info!(target: "photocraft_camera", "preview warm-up finished");
            preview_waiting = false;
        }
        let elapsed = start.elapsed();
        match decode(jpeg) {
            Ok(image) => {
                if first_frame {
                    log::info!(target: "photocraft_camera", "first preview decoded: {} x {}, elapsed_ms={}", image.size[0], image.size[1], elapsed.as_millis());
                    first_frame = false;
                }
                publish(Reply::Frame(image, elapsed));
            }
            Err(error) => {
                camera.close();
                return Err(format!("{}: {error}", tl!("Preview decode failed")));
            }
        }
    }
    camera.close();
    Ok(())
}

impl Panel {
    fn connect(&mut self, ctx: &egui::Context) -> Result<(), String> {
        if self.replies.is_some() {
            return Err(tl!("Disconnect the current camera before connecting another one").into());
        }
        let host = self.host.trim().parse::<IpAddr>().map_err(|_| tl!("Enter the camera IP address"))?;
        let port = self.port.trim().parse::<u16>().ok().filter(|port| *port > 0).ok_or(tl!("Enter a port from 1 to 65535"))?;
        let directory = self.directory.clone().ok_or(tl!("Camera pairing directory unavailable"))?;
        let (request_tx, request_rx) = mpsc::channel();
        let (reply_tx, reply_rx) = mpsc::channel();
        let ctx = ctx.clone();
        std::thread::Builder::new()
            .name("sony-wifi".into())
            .spawn(move || {
                let publish = |reply| {
                    let _ = reply_tx.send(reply);
                    ctx.request_repaint();
                };
                let result = session(SocketAddr::new(host, port), directory, request_rx, &publish);
                match &result {
                    Ok(()) => log::info!(target: "photocraft_camera", "camera session closed"),
                    Err(error) => log::warn!(target: "photocraft_camera", "camera session failed: {error}"),
                }
                publish(Reply::Finished(result));
            })
            .map_err(|error| error.to_string())?;
        self.monitor_open = true;
        self.streaming = true;
        self.preview_waits = 0;
        self.requests = Some(request_tx);
        self.replies = Some(reply_rx);
        self.status = tl!("Connecting…").into();
        Ok(())
    }

    fn disconnect(&mut self) {
        self.requests = None;
        self.ready = false;
        self.preview_waits = 0;
        self.camera = None;
        self.streaming = false;
        self.next_frame = None;
        self.texture = None;
        self.status = tl!("Disconnecting…").into();
    }

    fn poll(&mut self, ctx: &egui::Context) {
        while let Some(replies) = &self.replies {
            match replies.try_recv() {
                Ok(Reply::Ready(description)) if self.requests.is_some() => {
                    announce(ctx, tl!("Camera connected").to_owned(), Politeness::Polite);
                    self.camera = Some(*description);
                    self.next_frame = Some(Instant::now());
                    self.status = tl!("Connected").into();
                    self.ready = true;
                }
                Ok(Reply::Frame(image, elapsed)) if self.requests.is_some() => {
                    if self.texture.is_none() {
                        announce(ctx, tl!("Camera preview available").to_owned(), Politeness::Polite);
                    }
                    self.preview_waits = 0;
                    self.status = format!("{} × {} · {} ms", image.size[0], image.size[1], elapsed.as_millis());
                    self.texture = Some(ctx.load_texture("sony-preview", image, egui::TextureOptions::LINEAR));
                    self.ready = true;
                    self.next_frame = self.streaming.then(|| Instant::now() + Duration::from_millis(250));
                }
                Ok(Reply::PreviewPending(code)) if self.requests.is_some() => {
                    self.ready = true;
                    self.preview_waits += 1;
                    if self.preview_waits < MAX_PREVIEW_POLLS {
                        self.status = format!("{} (0x{code:04X})", tl!("Camera connected; waiting for preview to start…"));
                        self.next_frame = Some(Instant::now() + Duration::from_millis(100));
                    } else {
                        self.streaming = false;
                        self.next_frame = None;
                        self.status = format!("{} (0x{code:04X})", tl!("Camera connected, but preview is not ready. Select Read Preview Frame to retry."));
                        log::warn!(target: "photocraft_camera", "preview still unavailable after {} polls; keeping camera connected", self.preview_waits);
                    }
                }
                Err(TryRecvError::Empty) => return,
                result @ (Ok(Reply::Finished(_)) | Err(TryRecvError::Disconnected)) => {
                    self.disconnect();
                    self.replies = None;
                    self.status = match result {
                        Ok(Reply::Finished(Err(error))) => error,
                        Err(_) => tl!("Camera worker stopped").into(),
                        _ => tl!("Disconnected").into(),
                    };
                    announce(ctx, self.status.clone(), Politeness::Polite);
                }
                _ => {}
            }
        }
    }

    pub(super) fn open(&mut self, ctx: &egui::Context) {
        self.visible = true;
        if self.port.is_empty() {
            self.port = "15740".into();
        }
        if !self.searched {
            self.search(ctx);
        }
    }

    fn search(&mut self, ctx: &egui::Context) {
        if self.discovery.is_some() {
            return;
        }
        let (tx, rx) = mpsc::channel();
        let ctx = ctx.clone();
        match std::thread::Builder::new().name("sony-discovery".into()).spawn(move || {
            let result = discovery::scan();
            match &result {
                Ok(cameras) => log::info!(target: "photocraft_camera", "discovery finished: {} candidates", cameras.len()),
                Err(error) => log::warn!(target: "photocraft_camera", "discovery failed: {error}"),
            }
            let _ = tx.send(result);
            ctx.request_repaint();
        }) {
            Ok(_) => {
                self.discovery = Some(rx);
                self.searched = true;
                self.devices.clear();
                self.discovery_status = tl!("Searching for cameras…").into();
            }
            Err(error) => self.discovery_status = format!("{}: {error}", tl!("Camera search failed")),
        }
    }

    fn request_frame(&mut self) {
        if !self.ready {
            return;
        }
        if let Some(requests) = &self.requests {
            if requests.send(()).is_ok() {
                self.ready = false;
                self.next_frame = None;
                self.status = tl!("Reading preview…").into();
            } else {
                self.disconnect();
                self.status = tl!("Camera worker stopped").into();
            }
        }
    }

    /// Pump workers even while Home or a document is in front. Hidden pages pause streaming.
    pub(super) fn update(&mut self, ctx: &egui::Context, foreground: bool) {
        self.poll(ctx);
        if let Some(discovery) = &self.discovery {
            match discovery.try_recv() {
                Ok(result) => {
                    self.discovery = None;
                    match result {
                        Ok(devices) => {
                            self.devices = devices;
                            self.discovery_status = if self.devices.is_empty() {
                                tl!("No camera advertised on this network. You can try a manual connection.").into()
                            } else {
                                tl!("Select a camera to connect.").into()
                            };
                        }
                        Err(error) => self.discovery_status = error,
                    }
                }
                Err(TryRecvError::Disconnected) => {
                    self.discovery = None;
                    self.discovery_status = tl!("Camera search stopped").into();
                }
                Err(TryRecvError::Empty) => {}
            }
        }
        if foreground
            && self.visible
            && self.monitor_open
            && let Some(next) = self.next_frame
        {
            if Instant::now() >= next {
                self.request_frame();
            } else {
                ctx.request_repaint_after(next.saturating_duration_since(Instant::now()));
            }
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn only_one_preview_request_can_be_in_flight() {
        let (tx, rx) = mpsc::channel();
        let mut panel = Panel { requests: Some(tx), ready: true, ..Default::default() };
        panel.request_frame();
        panel.request_frame();
        assert!(rx.try_recv().is_ok());
        assert!(matches!(rx.try_recv(), Err(TryRecvError::Empty)));
        assert!(!panel.ready);
    }

    #[test]
    fn cancelled_sessions_ignore_late_preview_frames_and_release_the_worker() {
        let (tx, rx) = mpsc::channel();
        let (requests, _) = mpsc::channel();
        let mut panel = Panel { replies: Some(rx), requests: Some(requests), ready: true, ..Default::default() };
        panel.disconnect();
        tx.send(Reply::PreviewPending(0x200F)).unwrap();
        tx.send(Reply::Frame(egui::ColorImage::new([1, 1], vec![egui::Color32::WHITE]), Duration::ZERO)).unwrap();
        tx.send(Reply::Finished(Ok(()))).unwrap();
        panel.poll(&egui::Context::default());
        assert!(panel.texture.is_none());
        assert!(!panel.ready);
        assert!(panel.replies.is_none());
        assert!(panel.requests.is_none());
    }

    #[test]
    fn preview_warmup_retries_are_bounded_without_disconnecting_the_camera() {
        let (tx, rx) = mpsc::channel();
        let (requests, requested) = mpsc::channel();
        let mut panel = Panel { replies: Some(rx), requests: Some(requests), streaming: true, ..Default::default() };
        let ctx = egui::Context::default();
        for attempt in 1..=MAX_PREVIEW_POLLS {
            tx.send(Reply::PreviewPending(0x200F)).unwrap();
            panel.poll(&ctx);
            assert!(panel.ready);
            assert!(panel.requests.is_some());
            assert!(panel.replies.is_some());
            assert_eq!(panel.next_frame.is_some(), attempt < MAX_PREVIEW_POLLS);
        }
        assert!(!panel.streaming);
        assert!(requested.try_recv().is_err(), "polling alone must not send a second in-flight request");
        panel.request_frame();
        assert!(requested.try_recv().is_ok(), "manual retry remains available after warm-up expires");
        tx.send(Reply::Frame(egui::ColorImage::new([1, 1], vec![egui::Color32::WHITE]), Duration::ZERO)).unwrap();
        panel.poll(&ctx);
        assert!(panel.texture.is_some());
        assert_eq!(panel.preview_waits, 0);
        assert!(panel.requests.is_some());
    }

    #[test]
    fn connection_validation_does_not_start_a_worker() {
        let directory = tempfile::tempdir().unwrap();
        let mut panel = Panel { directory: Some(directory.path().into()), host: "not-an-address".into(), port: "15740".into(), ..Default::default() };
        let ctx = egui::Context::default();
        assert!(panel.connect(&ctx).is_err());
        panel.host = "192.168.1.42".into();
        for port in ["0", "65536", "abc"] {
            panel.port = port.into();
            assert!(panel.connect(&ctx).is_err());
        }
        assert!(panel.requests.is_none());
        assert!(panel.replies.is_none());
    }

    #[test]
    fn pairing_identity_is_reused_on_reconnect() {
        let directory = tempfile::tempdir().unwrap();
        assert_eq!(pairing_id(directory.path()).unwrap(), pairing_id(directory.path()).unwrap());
    }

    #[test]
    fn camera_and_home_navigation_preserve_the_open_document() {
        use egui_kittest::Harness;
        use egui_kittest::kittest::Queryable;
        use serde_json::json;

        let mut session = photocraft_engine::Session::new();
        session.execute("file.new", json!({"width": 8, "height": 8})).unwrap();
        let document = session.active().unwrap().doc.id;
        let mut h = Harness::builder().with_size(egui::vec2(1100.0, 800.0)).with_max_steps(64).build_eframe(move |cc| {
            super::super::PhotocraftApp::setup_context(&cc.egui_ctx, Default::default());
            let mut app = super::super::PhotocraftApp::with_context(cc.egui_ctx.clone(), session, Default::default());
            app.sony_camera.searched = true; // No real network scan in a navigation test.
            app.ui.chrome.reveal_home(1);
            app
        });
        h.run_steps(6);
        h.get_by_label("Camera").click();
        h.run_steps(6);
        assert!(h.state().sony_camera.visible);
        assert!(h.query_all_by_label("Available cameras").next().is_some());
        assert!(h.query_all_by_label("Drop an image or PSD anywhere to open it.").next().is_none());
        assert!(h.query_all_by_label("Sony Camera (Wi-Fi)").next().is_none(), "the old floating window is not opened");
        assert_eq!(h.state().session.active().unwrap().doc.id, document);
        h.get_by_label("Home").click();
        h.run_steps(6);
        assert!(!h.state().sony_camera.visible);
        assert!(h.query_all_by_label("Drop an image or PSD anywhere to open it.").next().is_some());
        assert_eq!(h.state().session.documents().len(), 1);
        assert_eq!(h.state().session.active().unwrap().doc.id, document);
    }
}
