//! Bounded CPU preview for mobile RGB8 raster edits and brightness/contrast. The render
//! thread keeps ownership of the window, device and presentation texture.

use std::panic::{catch_unwind, AssertUnwindSafe};
use std::sync::{Arc, Condvar, Mutex};
use std::time::Instant;

use photocraft_color::{ColorMode, SampleType};
use photocraft_doc::{Adjustment, DocId, Document, LayerContent, LayerId};
use photocraft_geom::Size;
use photocraft_raster::{Rgba8Image, Surface};

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub(crate) struct Key {
    pub doc: DocId,
    pub revision: u64,
    pub long_edge: u32,
}

struct Request {
    key: Key,
    sequence: u64,
    doc: Arc<Document>,
    queued: Instant,
}

pub(crate) struct Frame {
    pub image: Rgba8Image,
    pub queued: Instant,
}

type Outcome = (Key, Result<Frame, &'static str>);

#[derive(Default)]
struct Mailbox {
    wanted: Option<Key>,
    sequence: u64,
    next: Option<Request>,
    ready: Option<Outcome>,
    closed: bool,
}

impl Mailbox {
    fn publish(&mut self, key: Key, sequence: u64, frame: Result<Frame, &'static str>) {
        if self.wanted == Some(key) && self.sequence == sequence && !self.closed {
            self.ready = Some((key, frame));
        }
    }
}

pub(crate) struct Worker {
    mailbox: Arc<(Mutex<Mailbox>, Condvar)>,
}

impl Worker {
    pub fn start(retain_input: bool) -> std::io::Result<Self> {
        let mailbox: Arc<(Mutex<Mailbox>, Condvar)> = Arc::default();
        let background = mailbox.clone();
        std::thread::Builder::new().name("pc-raster-preview".into()).spawn(move || Self::run(&background, retain_input))?;
        Ok(Self { mailbox })
    }

    pub fn request(&self, key: Key, doc: Arc<Document>) {
        let (lock, wake) = &*self.mailbox;
        let mut mailbox = lock.lock().unwrap_or_else(|e| e.into_inner());
        mailbox.sequence = mailbox.sequence.wrapping_add(1);
        mailbox.wanted = Some(key);
        mailbox.next = Some(Request { key, sequence: mailbox.sequence, doc, queued: Instant::now() });
        mailbox.ready = None;
        wake.notify_one();
    }

    pub fn cancel(&self) {
        let mut mailbox = self.mailbox.0.lock().unwrap_or_else(|e| e.into_inner());
        mailbox.sequence = mailbox.sequence.wrapping_add(1);
        mailbox.wanted = None;
        mailbox.next = None;
        mailbox.ready = None;
    }

    pub fn take(&self, key: Key) -> Option<Result<Frame, &'static str>> {
        let mut mailbox = self.mailbox.0.lock().unwrap_or_else(|e| e.into_inner());
        if mailbox.wanted == Some(key) && mailbox.ready.as_ref().is_some_and(|(ready, _)| *ready == key) {
            mailbox.ready.take().map(|(_, frame)| frame)
        } else {
            None
        }
    }

    fn run((lock, wake): &(Mutex<Mailbox>, Condvar), retain_input: bool) {
        let mut cache = InputCache::default();
        loop {
            let request = {
                let mailbox = lock.lock().unwrap_or_else(|e| e.into_inner());
                let mut mailbox = wake.wait_while(mailbox, |m| !m.closed && m.next.is_none()).unwrap_or_else(|e| e.into_inner());
                if mailbox.closed {
                    return;
                }
                mailbox.next.take()
            };
            let Some(Request { key, sequence, doc, queued }) = request else { continue };
            let _trace = super::TraceSection::new(c"PC preview compose");
            let started = Instant::now();
            let rendered = catch_unwind(AssertUnwindSafe(|| cache.render(&doc, key.long_edge)));
            if !retain_input {
                cache = InputCache::default();
            }
            let outcome = match rendered {
                Ok((image, reused)) => {
                    super::log_line(&format!(
                        "reduced preview built {}x{} revision {} in {} ms cached={reused}",
                        image.width,
                        image.height,
                        key.revision,
                        started.elapsed().as_millis()
                    ));
                    Ok(Frame { image, queued })
                }
                Err(_) => Err("reduced preview worker panicked"),
            };
            let mut mailbox = lock.lock().unwrap_or_else(|e| e.into_inner());
            mailbox.publish(key, sequence, outcome);
        }
    }
}

impl Drop for Worker {
    fn drop(&mut self) {
        let (lock, wake) = &*self.mailbox;
        let mut mailbox = lock.lock().unwrap_or_else(|e| e.into_inner());
        mailbox.closed = true;
        mailbox.next = None;
        mailbox.ready = None;
        wake.notify_one();
    }
}

/// The first fast path covers flat RGB8 photos with pixel-local brightness /
/// contrast. Layers whose appearance depends on document-space geometry use
/// the regular presenter until they have a matching reduced renderer.
pub(crate) fn supports(doc: &Document) -> bool {
    doc.mode == ColorMode::Rgb
        && doc.depth == SampleType::U8
        && doc.quick_mask.is_none()
        && doc.channels.is_empty()
        && doc.timeline.is_none()
        && !doc.size.is_empty()
        && !doc.layers.is_empty()
        && doc.layers.iter().all(|layer| {
            layer.mask.as_ref().is_none_or(|mask| !mask.enabled || (mask.surface.tile_count() == 0 && mask.feather == 0.0))
                && layer.vector_mask.is_none()
                && layer.frame.is_none()
                && layer.fill_cache.is_none()
                && layer.video.is_none()
                && (!layer.effects.enabled || layer.effects.items.is_empty())
                && match &layer.content {
                    LayerContent::Raster(_) => true,
                    LayerContent::Text(text) => text.cache.is_some(),
                    LayerContent::Adjustment(Adjustment::BrightnessContrast { .. }) => true,
                    _ => false,
                }
        })
}

#[derive(Default)]
struct InputCache {
    doc: Option<DocId>,
    size: Option<Size>,
    factor: u32,
    rasters: Vec<(LayerId, u64, Surface)>,
}

impl InputCache {
    fn render(&mut self, doc: &Document, long_edge: u32) -> (Rgba8Image, bool) {
        let factor = doc.size.width.max(doc.size.height).div_ceil(long_edge).max(1);
        if self.doc != Some(doc.id) || self.size != Some(doc.size) || self.factor != factor {
            self.doc = Some(doc.id);
            self.size = Some(doc.size);
            self.factor = factor;
            self.rasters.clear();
        }
        let mut reduced = doc.clone();
        reduced.size = Size::new(doc.size.width.div_ceil(factor), doc.size.height.div_ceil(factor));
        let clip = reduced.bounds();
        let mut reused = true;
        let mut rasters = Vec::new();
        for layer in &mut reduced.layers {
            let surface = match &mut layer.content {
                LayerContent::Raster(surface) => Some(surface),
                LayerContent::Text(text) => text.cache.as_mut(),
                _ => None,
            };
            if let Some(surface) = surface {
                let generation = surface.generation();
                let small = match self.rasters.iter().find(|(id, g, _)| *id == layer.id && *g == generation) {
                    Some((_, _, cached)) => cached.clone(),
                    None => {
                        reused = false;
                        photocraft_compose::proxy::downsample_clipped(surface, factor, clip)
                    }
                };
                *surface = small.clone();
                rasters.push((layer.id, generation, small));
            }
        }
        self.rasters = rasters;
        (photocraft_compose::render(&reduced, reduced.bounds()).to_rgba8(), reused)
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use photocraft_color::{Color, PixelFormat};
    use photocraft_doc::{Layer, LayerMask};
    use serde_json::json;

    #[test]
    fn an_imported_photo_is_previewable() {
        let path = std::path::Path::new(env!("CARGO_MANIFEST_DIR")).join("../../../docs/images/photocraft-demo.jpg");
        let result = photocraft_io::import_with_options("demo.jpg", &std::fs::read(path).unwrap(), &Default::default()).unwrap();
        let doc = result.document;
        assert!(supports(&doc), "an imported photo falls back to the slow compositor: {:?}", doc.layers.iter().map(|l| (&l.name, &l.content, l.mask.is_some(), l.frame.is_some(), l.fill_cache.is_some(), l.effects.enabled, l.effects.items.len())).collect::<Vec<_>>());
    }

    #[test]
    fn a_superseded_or_canceled_frame_cannot_be_published() {
        let doc = Document::new("photo", Size::new(20, 20), ColorMode::Rgb, SampleType::U8);
        let first = Key { doc: doc.id, revision: 5, long_edge: 1024 };
        let second = Key { revision: 6, ..first };
        let mut mailbox = Mailbox { wanted: Some(second), ..Default::default() };
        mailbox.publish(first, 0, Err("first"));
        assert!(mailbox.ready.is_none());
        mailbox.publish(second, 0, Err("second"));
        assert_eq!(mailbox.ready.take().map(|(key, _)| key), Some(second));
        mailbox.wanted = None;
        mailbox.publish(second, 0, Err("canceled"));
        assert!(mailbox.ready.is_none());
        mailbox.wanted = Some(second);
        mailbox.sequence = 1;
        mailbox.publish(second, 0, Err("canceled before the same preview was requested again"));
        assert!(mailbox.ready.is_none());
        mailbox.publish(second, 1, Err("current"));
        assert_eq!(mailbox.ready.take().map(|(key, _)| key), Some(second));
    }

    #[test]
    fn adjustment_ticks_reuse_input_until_pixels_or_size_change() {
        let mut doc = Document::with_background("photo", Size::new(12, 8), ColorMode::Rgb, SampleType::U8, Color::WHITE);
        let mut surface = Surface::new(PixelFormat::RGBA8);
        surface.fill_rect(doc.bounds(), &[0.25, 0.5, 0.75, 1.0]);
        doc.layers[0].content = LayerContent::Raster(surface);
        let mut layer = Layer::new("brightness", LayerContent::Adjustment(Adjustment::BrightnessContrast { brightness: 15.0, contrast: 5.0, legacy: false }));
        layer.mask = Some(LayerMask::reveal_all());
        doc.layers.push(layer);
        assert!(supports(&doc));

        let mut cache = InputCache::default();
        let (first, reused) = cache.render(&doc, 6);
        assert!(!reused);
        assert_eq!((first.width, first.height), (6, 4));
        doc.layers[1].content = LayerContent::Adjustment(Adjustment::BrightnessContrast { brightness: 80.0, contrast: -5.0, legacy: false });
        let (second, reused) = cache.render(&doc, 6);
        assert!(reused);
        assert_ne!(first, second);
        assert_eq!(&second.pixels[..4], &photocraft_compose::render(&doc, doc.bounds()).to_rgba8().pixels[..4]);

        let LayerContent::Raster(surface) = &mut doc.layers[0].content else { panic!("expected raster") };
        surface.write_pixel(0, 0, &[0.0, 0.0, 0.0, 1.0]);
        let (changed, reused) = cache.render(&doc, 6);
        assert!(!reused);
        assert_ne!(&changed.pixels[..4], &second.pixels[..4]);
        assert!(!cache.render(&doc, 4).1);
        doc.size = Size::new(11, 8);
        assert!(!cache.render(&doc, 4).1);

        doc.layers[1].mask.as_mut().unwrap().surface.write_pixel(0, 0, &[0.0]);
        assert!(!supports(&doc));
    }

    #[test]
    fn cached_text_keeps_its_position_and_uncached_text_uses_the_regular_compositor() {
        let mut doc = Document::with_background("photo", Size::new(30, 18), ColorMode::Rgb, SampleType::U8, Color::WHITE);
        let mut ink = Surface::new(PixelFormat::RGBA8);
        ink.fill_rect(photocraft_geom::Rect::new(6, 3, 12, 9), &[0.0, 0.0, 0.0, 1.0]);
        doc.layers.push(Layer::new("caption", LayerContent::Text(photocraft_doc::TextLayer { cache: Some(ink), ..Default::default() })));
        assert!(supports(&doc));
        let full = photocraft_compose::render(&doc, doc.bounds()).to_rgba8();
        let (proxy, _) = InputCache::default().render(&doc, 10);
        for y in 0..6 {
            for x in 0..10 {
                let a = (y * 10 + x) * 4;
                let b = (y * 3 * 30 + x * 3) * 4;
                assert_eq!(proxy.pixels[a..a + 4], full.pixels[b..b + 4]);
            }
        }
        doc.layers[1].content = LayerContent::Text(Default::default());
        assert!(!supports(&doc));
    }

    #[test]
    fn the_final_tick_is_kept_and_each_gesture_undoes_separately() {
        let mut session = photocraft_engine::Session::new();
        session.execute("file.new", json!({"width": 40, "height": 20})).unwrap();
        let id =
            session.execute("layer.newAdjustmentLayer.brightnessContrast", json!({"brightness": 10, "coalesce": "drag-1"})).unwrap()["layer"].as_u64().unwrap();
        for (coalesce, brightness) in [("drag-1", 30), ("drag-2", 50), ("drag-2", 70)] {
            session.execute("layer.setAdjustment", json!({"layer": id, "brightness": brightness, "coalesce": coalesce})).unwrap();
        }
        let brightness = |session: &photocraft_engine::Session| match &session.active()?.doc.layer(LayerId(id))?.content {
            LayerContent::Adjustment(Adjustment::BrightnessContrast { brightness, .. }) => Some(*brightness),
            _ => None,
        };
        assert_eq!(brightness(&session), Some(70.0));
        assert!(session.undo());
        assert_eq!(brightness(&session), Some(30.0));
        assert!(session.undo());
        assert_eq!(brightness(&session), None);
        assert!(session.redo());
        assert_eq!(brightness(&session), Some(30.0));
    }
}
