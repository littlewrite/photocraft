//! Host-only: load a .pcraft and composite it on the GPU to a buffer.
use photocraft_gpu::Compositor;

fn main() -> Result<(), Box<dyn std::error::Error>> {
    let path = std::env::args().nth(1).unwrap_or_else(|| "/tmp/triangle.pcraft".into());
    let doc = photocraft_format::load_path(std::path::Path::new(&path))?;
    let mut desc = wgpu::InstanceDescriptor::new_without_display_handle();
    desc.backends = wgpu::Backends::METAL;
    let instance = wgpu::Instance::new(desc);
    let adapter = pollster::block_on(
        instance.request_adapter(&wgpu::RequestAdapterOptions { power_preference: wgpu::PowerPreference::HighPerformance, ..Default::default() }),
    )?;
    let (device, queue) = pollster::block_on(adapter.request_device(&wgpu::DeviceDescriptor::default()))?;
    let mut comp = Compositor::new(&device);
    let rect = doc.bounds();
    let pixels = photocraft_gpu::render_to_vec(&mut comp, &device, &queue, &doc, rect).map_err(|e| e.to_string())?;
    let w = rect.width() as usize;
    println!("rendered {}x{} pixels={}", rect.width(), rect.height(), pixels.len());
    for (name, x, y) in [("bg", 10, 10), ("tri", 500, 350), ("tri2", 450, 380)] {
        let p = pixels[y * w + x];
        println!("  {name} ({x},{y}) = {p:?}");
    }
    Ok(())
}
