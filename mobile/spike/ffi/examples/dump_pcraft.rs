//! Host-only: print what a .pcraft file actually contains.
use std::path::Path;

fn main() {
    let path = std::env::args().nth(1).unwrap_or_else(|| "/tmp/triangle.pcraft".into());
    let doc = photocraft_format::load_path(Path::new(&path)).unwrap();
    println!("name={:?} size={}x{} layers={}", doc.name, doc.size.width, doc.size.height, doc.layers.len());
    for (i, layer) in doc.layers.iter().enumerate() {
        println!("  [{i}] id={:?} name={:?} visible={} opacity={}", layer.id, layer.name, layer.visible, layer.opacity);
        match &layer.content {
            photocraft_doc::LayerContent::Shape(s) => {
                println!("      shape fill={:?} subpaths={}", s.fill, s.path.subpaths.len());
                for sp in &s.path.subpaths {
                    println!("        subpath {:?}", sp);
                }
            }
            other => println!("      content={other:?}"),
        }
    }
}
