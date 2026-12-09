//! Native desktop tether workspace: session review in the center, live view in the inspector.

use egui::{Align, Layout, Rect, RichText, Ui, UiBuilder, Vec2, pos2, vec2};

use super::Panel;
use crate::theme::Tokens;

impl Panel {
    /// Returns the Home navigation action; changing destinations never closes the camera worker.
    pub(crate) fn workspace(&mut self, ui: &mut Ui, t: &Tokens) -> bool {
        let rect = ui.available_rect_before_wrap();
        ui.allocate_rect(rect, egui::Sense::hover());
        let unit = ui.spacing().interact_size.y;
        let header = Rect::from_min_max(rect.min, pos2(rect.right(), rect.top() + unit + 20.0));
        region(ui, header, "camera-header", t.chrome, |ui| {
            ui.horizontal(|ui| {
                ui.strong(tl!("Camera"));
                if let Some(camera) = &self.camera {
                    ui.label(RichText::new(format!("{} · Wi-Fi", camera.model)).color(t.text_dim));
                }
                ui.with_layout(Layout::right_to_left(Align::Center), |ui| {
                    if self.monitor_open {
                        if ui.button(tl!("Find cameras")).clicked() {
                            self.monitor_open = false;
                        }
                    } else if self.replies.is_some() && ui.button(tl!("Continue monitoring")).clicked() {
                        self.monitor_open = true;
                    }
                });
            });
        });
        let body = Rect::from_min_max(pos2(rect.left(), header.bottom()), rect.max);
        let sidebar_width = (unit * 7.5).clamp(150.0, 190.0).min(body.width() * 0.25);
        let sidebar = Rect::from_min_max(body.min, pos2(body.left() + sidebar_width, body.bottom()));
        let home = region(ui, sidebar, "camera-sources", t.dock, |ui| self.sources(ui, t));
        let content = Rect::from_min_max(pos2(sidebar.right() + 1.0, body.top()), body.max);
        if self.monitor_open {
            self.monitor_workspace(ui, content, t);
        } else {
            region(ui, content, "camera-discovery", t.card, |ui| {
                egui::ScrollArea::vertical().id_salt("camera-discovery-scroll").show(ui, |ui| self.discovery_page(ui, t));
            });
        }
        home
    }

    fn sources(&mut self, ui: &mut Ui, t: &Tokens) -> bool {
        ui.small(RichText::new(tl!("Sources")).color(t.text_dim));
        let home = ui.add_sized([ui.available_width(), 30.0], egui::Button::new(tl!("Home")).frame(false)).clicked();
        ui.add_sized([ui.available_width(), 30.0], egui::Button::new(tl!("Camera")).selected(true));
        ui.add_space(16.0);
        ui.separator();
        ui.small(tl!("Camera body"));
        if let Some(camera) = &self.camera {
            ui.strong(&camera.model);
            ui.label(RichText::new(tl!("Connected")).color(t.accent));
            ui.small(format!("Wi-Fi · {}", self.host));
            ui.add_space(8.0);
            ui.small(format!("{}: {}", tl!("Aspect ratio"), camera.aspect));
            ui.small(tl!("Battery and card storage unavailable"));
        } else if self.replies.is_some() {
            ui.label(if self.requests.is_some() { tl!("Connecting…") } else { tl!("Disconnecting…") });
            ui.spinner();
        } else {
            ui.label(tl!("No camera connected"));
        }
        ui.add_space(16.0);
        ui.separator();
        ui.small(tl!("This session"));
        ui.label(tl!("No photos retrieved"));
        ui.add_space(16.0);
        if self.replies.is_some()
            && ui
                .add_enabled(self.requests.is_some(), egui::Button::new(if self.camera.is_some() { tl!("Disconnect") } else { tl!("Cancel connection") }))
                .clicked()
        {
            self.disconnect();
            self.monitor_open = false;
        }
        home
    }

    fn discovery_page(&mut self, ui: &mut Ui, t: &Tokens) {
        ui.add_space(16.0);
        ui.horizontal(|ui| {
            ui.heading(tl!("Find cameras"));
            ui.with_layout(Layout::right_to_left(Align::Center), |ui| {
                if ui.add_enabled(self.discovery.is_none(), egui::Button::new(tl!("Refresh"))).clicked() {
                    self.search(ui.ctx());
                }
            });
        });
        ui.label(tl!("Choose a camera to enter the monitoring workspace."));
        ui.add_space(16.0);
        ui.horizontal(|ui| {
            ui.strong(tl!("Available cameras"));
            ui.add(egui::Button::new("Wi-Fi").selected(true));
            ui.add_enabled(false, egui::Button::new("USB")).on_disabled_hover_text(tl!("USB connection is not supported in this macOS build."));
            if self.discovery.is_some() {
                ui.spinner();
            }
        });
        ui.label(RichText::new(&self.discovery_status).color(t.text_dim));
        ui.add_space(8.0);
        let mut selected = None;
        for device in &self.devices {
            egui::Frame::new().fill(t.dock).stroke(egui::Stroke::new(1.0, t.separator)).corner_radius(t.radius).inner_margin(16.0).show(ui, |ui| {
                ui.set_width(ui.available_width());
                ui.horizontal(|ui| {
                    ui.vertical(|ui| {
                        ui.strong(&device.name);
                        ui.small(format!("Wi-Fi · {}", device.endpoint));
                    });
                    ui.with_layout(Layout::right_to_left(Align::Center), |ui| {
                        if ui
                            .add_enabled(self.replies.is_none(), egui::Button::new(RichText::new(tl!("Connect")).color(t.primary_text)).fill(t.primary_bg))
                            .clicked()
                        {
                            selected = Some(device.endpoint);
                        }
                    });
                });
            });
            ui.add_space(8.0);
        }
        if let Some(endpoint) = selected {
            self.host = endpoint.ip().to_string();
            self.port = endpoint.port().to_string();
            if let Err(error) = self.connect(ui.ctx()) {
                self.status = error;
            }
        }
        ui.add_space(16.0);
        ui.collapsing(tl!("Manual connection"), |ui| {
            ui.label(tl!("If your camera does not appear, enter its IP address from the camera network settings."));
            ui.add_enabled_ui(self.replies.is_none(), |ui| {
                egui::Grid::new("camera-manual-address").num_columns(2).show(ui, |ui| {
                    let label = ui.label(tl!("Camera IP"));
                    ui.add(egui::TextEdit::singleline(&mut self.host).desired_width(210.0).hint_text("192.168.1.42")).labelled_by(label.id);
                    ui.end_row();
                    let label = ui.label(tl!("Port"));
                    ui.add(egui::TextEdit::singleline(&mut self.port).desired_width(90.0)).labelled_by(label.id);
                    ui.end_row();
                });
                if ui.button(tl!("Connect by IP")).clicked()
                    && let Err(error) = self.connect(ui.ctx())
                {
                    self.status = error;
                }
            });
        });
        ui.add_space(20.0);
        ui.separator();
        ui.strong(tl!("Before connecting"));
        ui.label(tl!("Enable PC Remote on the camera and connect this Mac to the same network."));
        ui.small(tl!("Only Sony Wi-Fi cameras are supported in this macOS build."));
        if !self.status.is_empty() {
            ui.add_space(12.0);
            ui.label(&self.status);
        }
    }

    fn monitor_workspace(&mut self, ui: &mut Ui, rect: Rect, t: &Tokens) {
        let inspector_width = (ui.spacing().interact_size.y * 12.0).clamp(260.0, 320.0).min(rect.width() * 0.48);
        let inspector = Rect::from_min_max(pos2(rect.right() - inspector_width, rect.top()), rect.max);
        let review = Rect::from_min_max(rect.min, pos2(inspector.left() - 1.0, rect.bottom()));
        self.review(ui, review, t);
        region(ui, inspector, "camera-inspector", t.card, |ui| {
            ui.horizontal(|ui| {
                ui.strong(tl!("Camera monitor"));
                ui.with_layout(Layout::right_to_left(Align::Center), |ui| {
                    ui.menu_button(tl!("Camera details"), |ui| {
                        if let Some(camera) = &self.camera {
                            ui.strong(&camera.model);
                            ui.label(&camera.manufacturer);
                            ui.label(format!("{}: {}", tl!("Properties"), camera.property_count));
                        }
                        ui.label(tl!("Exposure values were read on connection."));
                    });
                });
            });
            ui.separator();
            egui::ScrollArea::vertical().id_salt("camera-inspector-scroll").show(ui, |ui| {
                self.exposure(ui);
                ui.add_space(6.0);
                ui.separator();
                ui.strong(tl!("Live view"));
                self.preview(ui, vec2(ui.available_width(), ui.available_width() * 9.0 / 16.0), t);
                if ui
                    .add_enabled(self.camera.is_some() && self.requests.is_some(), egui::Checkbox::new(&mut self.streaming, tl!("Continuous preview")))
                    .changed()
                {
                    self.next_frame = self.streaming.then(std::time::Instant::now);
                }
                ui.horizontal(|ui| {
                    if ui.add_enabled(self.ready, egui::Button::new(tl!("Read Preview Frame"))).clicked() {
                        self.preview_waits = 0;
                        self.request_frame();
                    }
                    ui.add_enabled(self.texture.is_some(), egui::Checkbox::new(&mut self.preview_expanded, tl!("Enlarge")));
                });
                ui.small(&self.status);
                if self.replies.is_none() {
                    ui.label(tl!("Preview stopped. Check the camera connection, then find the camera again."));
                    if ui.button(tl!("Find cameras")).clicked() {
                        self.monitor_open = false;
                        self.search(ui.ctx());
                    }
                }
                ui.add_space(6.0);
                ui.separator();
                ui.strong(tl!("Camera body"));
                if let Some(camera) = &self.camera {
                    property_row(ui, tl!("White balance"), &camera.wb);
                    property_row(ui, tl!("Aspect ratio"), &camera.aspect);
                }
                ui.add_space(6.0);
                ui.separator();
                ui.strong(tl!("Monitor overlays"));
                ui.checkbox(&mut self.preview_grid, tl!("Grid"));
                ui.horizontal_wrapped(|ui| {
                    for label in [tl!("Histogram"), tl!("Focus peaking"), tl!("Zebra"), "LUT"] {
                        ui.add_enabled(false, egui::Button::new(label)).on_disabled_hover_text(tl!("This monitor overlay is not implemented yet."));
                    }
                });
            });
        });
    }

    fn exposure(&self, ui: &mut Ui) {
        ui.strong(tl!("Exposure"));
        let values = self.camera.as_ref().map(|camera| [camera.shutter.as_str(), camera.aperture.as_str(), camera.iso.as_str(), camera.ev.as_str()]);
        for (index, label) in [tl!("Shutter"), tl!("Aperture"), tl!("ISO"), tl!("Exposure compensation")].into_iter().enumerate() {
            property_row(ui, label, values.map_or("—", |values| values[index]));
        }
        ui.small(tl!("Read on connection"));
    }

    fn review(&mut self, ui: &mut Ui, rect: Rect, t: &Tokens) {
        let footer_height = (ui.spacing().interact_size.y * 6.5).min(rect.height() * 0.4);
        let canvas = Rect::from_min_max(rect.min, pos2(rect.right(), rect.bottom() - footer_height));
        region(ui, canvas, "camera-session-review", t.canvas, |ui| {
            ui.horizontal(|ui| {
                ui.strong(if self.preview_expanded { tl!("Live view") } else { tl!("Latest capture") });
                if self.preview_expanded && ui.small_button(tl!("Return to captures")).clicked() {
                    self.preview_expanded = false;
                }
            });
            if self.preview_expanded {
                self.preview(ui, ui.available_size(), t);
            } else {
                let height = (ui.available_height() * 0.36).max(0.0);
                ui.add_space(height);
                ui.vertical_centered(|ui| {
                    ui.heading(tl!("No photos retrieved"));
                    ui.label(tl!("Captured photos will be reviewed here; live view stays in the right panel."));
                    ui.small(tl!("Capture and photo retrieval are not available in this macOS build."));
                    if self.texture.is_some() && ui.button(tl!("Enlarge live view")).clicked() {
                        self.preview_expanded = true;
                    }
                });
            }
        });
        let footer = Rect::from_min_max(pos2(rect.left(), canvas.bottom()), rect.max);
        region(ui, footer, "camera-session-footer", t.dock, |ui| {
            ui.horizontal(|ui| {
                ui.strong(tl!("This session"));
                ui.label(tl!("No photos retrieved"));
                ui.with_layout(Layout::right_to_left(Align::Center), |ui| {
                    for label in [tl!("Batch export"), tl!("Batch adjustments")] {
                        ui.add_enabled(false, egui::Button::new(label)).on_disabled_hover_text(tl!("Available after camera photo retrieval is implemented."));
                    }
                });
            });
            ui.separator();
            ui.add_space(4.0);
            ui.small(tl!("Session photos will appear here."));
            ui.add_space(4.0);
            ui.separator();
            ui.horizontal(|ui| {
                ui.add_enabled(false, egui::Button::new(tl!("Focus"))).on_disabled_hover_text(tl!("Remote focus is not available in this macOS build."));
                ui.checkbox(&mut self.preview_grid, tl!("Grid"));
                ui.with_layout(Layout::right_to_left(Align::Center), |ui| {
                    ui.add_enabled(false, egui::Button::new(tl!("Capture")))
                        .on_disabled_hover_text(tl!("Capture and photo retrieval are not available in this macOS build."));
                });
            });
            ui.small(if self.camera.is_some() {
                tl!("Wi-Fi · Camera connected")
            } else if self.requests.is_some() {
                tl!("Connecting…")
            } else {
                tl!("Camera disconnected")
            });
        });
    }

    fn preview(&self, ui: &mut Ui, size: Vec2, t: &Tokens) {
        let (rect, _) = ui.allocate_exact_size(size.max(vec2(1.0, 1.0)), egui::Sense::hover());
        ui.painter().rect_filled(rect, t.radius, t.canvas);
        // A child paints inside the allocated preview without moving the parent's cursor.
        let mut preview_ui = ui.new_child(UiBuilder::new().max_rect(rect).layout(Layout::top_down(Align::Center)));
        let Some(texture) = &self.texture else {
            preview_ui.add_space((rect.height() * 0.25).max(0.0));
            preview_ui.label(if self.camera.is_some() { tl!("Waiting for a preview frame from the camera…") } else { tl!("Live view unavailable") });
            return;
        };
        let pixels = texture.size_vec2();
        let scale = (rect.width() / pixels.x).min(rect.height() / pixels.y);
        let image_rect = Rect::from_center_size(rect.center(), pixels * scale);
        preview_ui.put(image_rect, egui::Image::from_texture(texture).fit_to_exact_size(image_rect.size()).alt_text(tl!("Camera live view")));
        if self.preview_grid {
            let stroke = egui::Stroke::new(1.0, t.text_dim);
            for fraction in [1.0 / 3.0, 2.0 / 3.0] {
                let x = image_rect.left() + image_rect.width() * fraction;
                let y = image_rect.top() + image_rect.height() * fraction;
                ui.painter().line_segment([pos2(x, image_rect.top()), pos2(x, image_rect.bottom())], stroke);
                ui.painter().line_segment([pos2(image_rect.left(), y), pos2(image_rect.right(), y)], stroke);
            }
        }
    }
}

fn region<R>(ui: &mut Ui, rect: Rect, id: &str, fill: egui::Color32, body: impl FnOnce(&mut Ui) -> R) -> R {
    ui.painter().rect_filled(rect, 0.0, fill);
    ui.scope_builder(UiBuilder::new().id_salt(id).max_rect(rect.shrink(12.0)).layout(Layout::top_down(Align::Min)), |ui| {
        ui.set_clip_rect(rect.intersect(ui.clip_rect()));
        body(ui)
    })
    .inner
}

fn property_row(ui: &mut Ui, label: &str, value: &str) {
    ui.horizontal(|ui| {
        ui.label(label);
        ui.with_layout(Layout::right_to_left(Align::Center), |ui| {
            ui.strong(value);
        });
    });
}

#[cfg(test)]
mod tests {
    use egui_kittest::{Harness, kittest::Queryable};

    use super::*;

    fn monitor(size: Vec2) -> Harness<'static, Panel> {
        let panel = Panel {
            visible: true,
            monitor_open: true,
            searched: true,
            camera: Some(photocraft_tether::CameraSnapshot {
                connected: true,
                simulated: false,
                model: "Test body".into(),
                manufacturer: "Test".into(),
                serial: String::new(),
                property_count: 3,
                shutter: "1/125".into(),
                aperture: "f/2.8".into(),
                iso: "400".into(),
                ev: "+0.0".into(),
                wb: "Auto".into(),
                aspect: "3:2".into(),
                focus: String::new(),
                shots: 0,
                values: Default::default(),
            }),
            ..Default::default()
        };
        let mut h = Harness::builder().with_size(size).with_max_steps(64).build_ui_state(
            |ui, panel: &mut Panel| {
                panel.workspace(ui, &crate::theme::AppTheme::default().tokens());
            },
            panel,
        );
        let texture = h.ctx.load_texture("test-live-frame", egui::ColorImage::new([16, 9], vec![egui::Color32::GRAY; 144]), Default::default());
        h.state_mut().texture = Some(texture);
        h.run_steps(4);
        h
    }

    #[test]
    fn live_view_stays_right_of_capture_review_with_exposure_above_it() {
        for size in [vec2(900.0, 640.0), vec2(1100.0, 720.0), vec2(1440.0, 900.0)] {
            let h = monitor(size);
            let capture = h.get_by_label("Latest capture").rect();
            let preview = h.get_by_label("Camera live view").rect();
            assert!(capture.right() < preview.left(), "preview belongs in the right inspector at {size:?}");
            assert!(h.get_by_label("Shutter").rect().bottom() < preview.top(), "exposure must remain above the preview");
            assert!(preview.bottom() < h.get_by_label("Continuous preview").rect().top(), "preview controls stay below the image");
            assert!(h.get_by_label("Capture").rect().top() > capture.bottom(), "capture action stays below the review canvas");
            assert!(h.get_by_label("Home").rect().right() < capture.left(), "source navigation is separate from the review");
            assert!(h.ctx.content_rect().contains_rect(h.get_by_label("Capture").rect()), "capture stays in the visible window");
        }
    }

    #[test]
    fn empty_preview_keeps_its_space_above_the_controls() {
        let mut h = monitor(vec2(1100.0, 720.0));
        h.state_mut().texture = None;
        h.run_steps(3);
        let heading = h.get_by_label("Live view").rect();
        let controls = h.get_by_label("Continuous preview").rect();
        assert!(controls.top() - heading.bottom() > 100.0, "the empty preview reserves the same area as a frame");
        assert!(h.get_by_label("Waiting for a preview frame from the camera…").rect().bottom() < controls.top());
    }

    #[test]
    fn discovering_another_camera_preserves_the_session_and_preview() {
        let mut h = monitor(vec2(1100.0, 720.0));
        let (requests, _worker) = std::sync::mpsc::channel();
        let (_replies, receiver) = std::sync::mpsc::channel();
        h.state_mut().requests = Some(requests);
        h.state_mut().replies = Some(receiver);
        h.run_steps(2);
        h.get_by_label("Find cameras").click();
        h.run_steps(3);
        assert!(h.query_by_label("Available cameras").is_some());
        assert!(h.state().requests.is_some());
        assert!(h.state().texture.is_some());
        h.get_by_label("Continue monitoring").click();
        h.run_steps(3);
        assert!(h.state().monitor_open);
        assert!(h.query_by_label("Camera live view").is_some());
    }

    #[test]
    fn a_preview_failure_stays_in_the_monitor_with_a_recovery_action() {
        let mut h = monitor(vec2(1100.0, 720.0));
        let (replies, receiver) = std::sync::mpsc::channel();
        h.state_mut().replies = Some(receiver);
        replies.send(super::super::Reply::Finished(Err("Preview request timed out".into()))).unwrap();
        let ctx = h.ctx.clone();
        h.state_mut().poll(&ctx);
        h.run_steps(3);
        assert!(h.state().monitor_open);
        assert!(h.query_by_label("Latest capture").is_some());
        assert!(h.query_by_label("Preview request timed out").is_some());
        assert!(h.query_by_label("Available cameras").is_none());
        assert!(h.query_all_by_label("Find cameras").next().is_some());
    }
}
