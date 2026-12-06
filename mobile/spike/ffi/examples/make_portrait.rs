//! Host-only: turn a photo into a `.pcraft` fixture for the AI smoke test.
//! Usage: cargo run --release --example make_portrait -- <photo> <out.pcraft>
use std::path::Path;

fn main() {
    let args: Vec<String> = std::env::args().collect();
    let (Some(input), Some(output)) = (args.get(1), args.get(2)) else {
        eprintln!("usage: make_portrait <photo> <out.pcraft>");
        std::process::exit(2);
    };
    let options = photocraft_io::ImportOptions::default();
    let ctl = photocraft_raster::Interrupt::default();
    let name = Path::new(input).file_name().and_then(|n| n.to_str()).unwrap_or("portrait");
    let result = photocraft_io::import_file(name, Path::new(input), &options, &ctl).unwrap_or_else(|error| panic!("import {input}: {error}"));
    let bytes = photocraft_format::save_to_bytes(&result.document, &Default::default()).unwrap_or_else(|error| panic!("save: {error}"));
    std::fs::write(output, &bytes).unwrap_or_else(|error| panic!("write {output}: {error}"));
    println!("wrote {output} ({} bytes, {}x{}, {} warnings)", bytes.len(), result.document.size.width, result.document.size.height, result.warnings.len());
}
