//! Host-only fixture generator for the multi-layer project test (S4-10).
use photocraft_color::{ColorMode, SampleType};
use photocraft_doc::{Color, Document, Fill, Group, Layer, LayerContent, Path, ShapeLayer, Size, Subpath};

fn shape(name: &str, points: &[(f64, f64)], color: Color, doc: &Document) -> Layer {
    let mut shape = ShapeLayer { path: Path::new(vec![Subpath::polygon(points)]), fill: Some(Fill::Solid(color)), ..Default::default() };
    // The compositor draws a shape from its rasterized cache; a layer built
    // outside the app must fill that cache itself.
    shape.cache = Some(photocraft_vector::render_shape(&shape, doc.pixel_format(), doc.bounds()));
    Layer::new(name, LayerContent::Shape(shape))
}

fn group(name: &str, children: Vec<Layer>) -> Layer {
    Layer::new(name, LayerContent::Group(Group { children, expanded: true, artboard: None, frame_stroke: None }))
}

fn main() {
    let mut doc = Document::with_background("Studio", Size::new(1600, 1200), ColorMode::Rgb, SampleType::U8, Color::rgb(0.93, 0.93, 0.90));

    let triangle = shape("Red triangle", &[(800.0, 300.0), (1050.0, 750.0), (550.0, 750.0)], Color::rgb(0.85, 0.15, 0.15), &doc);
    let square = shape("Blue square", &[(200.0, 200.0), (500.0, 200.0), (500.0, 500.0), (200.0, 500.0)], Color::rgb(0.15, 0.35, 0.85), &doc);
    let bar = shape("Yellow bar", &[(150.0, 900.0), (1450.0, 900.0), (1450.0, 1030.0), (150.0, 1030.0)], Color::rgb(0.95, 0.80, 0.15), &doc);
    let dot = shape("Green dot", &[(1250.0, 250.0), (1380.0, 250.0), (1380.0, 380.0), (1250.0, 380.0)], Color::rgb(0.15, 0.65, 0.30), &doc);

    // Two levels of nesting so `layer.list` has to report depth 0, 1 and 2.
    let shapes = group("Shapes", vec![triangle, square]);
    let scene = group("Scene", vec![shapes, bar, dot]);
    doc.layers.push(scene);

    let bytes = photocraft_format::save_to_bytes(&doc, &Default::default()).unwrap();
    std::fs::write("../fixtures/studio.pcraft", &bytes).unwrap();
    println!("wrote ../fixtures/studio.pcraft ({} bytes, {} top-level layers)", bytes.len(), doc.layers.len());
}
