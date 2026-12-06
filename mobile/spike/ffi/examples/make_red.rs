use photocraft_color::{ColorMode, SampleType};
use photocraft_doc::Document;
fn main() {
    let doc = Document::with_background("Red", photocraft_doc::Size::new(400, 300), ColorMode::Rgb, SampleType::U8, photocraft_doc::Color::rgb(0.9, 0.1, 0.1));
    let bytes = photocraft_format::save_to_bytes(&doc, &Default::default()).unwrap();
    std::fs::write("../fixtures/red.pcraft", &bytes).unwrap();
    println!("wrote ../fixtures/red.pcraft ({} bytes)", bytes.len());
}
