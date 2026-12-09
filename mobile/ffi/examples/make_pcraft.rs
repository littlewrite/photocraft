//! Host-only fixture generator for the Android SAF test.
use photocraft_color::{ColorMode, SampleType};
use photocraft_doc::{Document, Fill, Layer, LayerContent, Path, ShapeLayer, Subpath};

fn main() {
    let mut doc = Document::with_background("Triangle", photocraft_doc::Size::new(800, 600), ColorMode::Rgb, SampleType::U8, photocraft_doc::Color::WHITE);
    // The compositor draws a shape from its rasterized cache; a layer built
    // outside the app must fill that cache itself.
    let mut shape = ShapeLayer {
        path: Path::new(vec![Subpath::polygon(&[(500.0, 300.0), (600.0, 400.0), (400.0, 400.0)])]),
        fill: Some(Fill::Solid(photocraft_doc::Color::rgb(0.9, 0.1, 0.1))),
        ..Default::default()
    };
    shape.cache = Some(photocraft_vector::render_shape(&shape, doc.pixel_format(), doc.bounds()));
    doc.layers.push(Layer::new("Triangle 1", LayerContent::Shape(shape)));
    let bytes = photocraft_format::save_to_bytes(&doc, &Default::default()).unwrap();
    std::fs::write("../fixtures/triangle.pcraft", &bytes).unwrap();
    println!("wrote ../fixtures/triangle.pcraft ({} bytes)", bytes.len());
}
