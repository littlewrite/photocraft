//! Minimal Android surface + C ABI spike for PhotoCraft Mobile.
//!
//! This crate is deliberately outside the PhotoCraft workspace: the workspace
//! forbids unsafe code, while this spike must call `wgpu`'s unsafe surface
//! creation API. The production FFI crate will need a scoped exception.

use std::cell::RefCell;
use std::ffi::c_void;
use std::ptr::NonNull;

use raw_window_handle::{
    AndroidDisplayHandle, AndroidNdkWindowHandle, DisplayHandle, HandleError, HasDisplayHandle,
    RawDisplayHandle, RawWindowHandle,
};

thread_local! {
    static STATE: RefCell<Option<State>> = const { RefCell::new(None) };
}

struct State {
    surface: wgpu::Surface<'static>,
    device: wgpu::Device,
    queue: wgpu::Queue,
    config: wgpu::SurfaceConfiguration,
    color_index: usize,
    pipeline: wgpu::RenderPipeline,
    sampler: wgpu::Sampler,
    image: Option<Image>,
}

struct Image {
    bind_group: wgpu::BindGroup,
    _texture: wgpu::Texture,
}

const IMAGE_SHADER: &str = r#"
struct VsOut {
  @builtin(position) pos: vec4<f32>,
  @location(0) uv: vec2<f32>,
};

@vertex
fn vs(@builtin(vertex_index) i: u32) -> VsOut {
  var p = array<vec2<f32>, 3>(vec2(-1.0, -1.0), vec2(3.0, -1.0), vec2(-1.0, 3.0));
  var out: VsOut;
  out.pos = vec4(p[i], 0.0, 1.0);
  out.uv = vec2((p[i].x + 1.0) * 0.5, (1.0 - p[i].y) * 0.5);
  return out;
}

@group(0) @binding(0) var image: texture_2d<f32>;
@group(0) @binding(1) var image_sampler: sampler;

@fragment
fn fs(in: VsOut) -> @location(0) vec4<f32> {
  return textureSample(image, image_sampler, in.uv);
}
"#;

const COLORS: [[f64; 4]; 5] = [
    [0.06, 0.10, 0.16, 1.0],
    [0.12, 0.28, 0.42, 1.0],
    [0.36, 0.16, 0.42, 1.0],
    [0.52, 0.20, 0.14, 1.0],
    [0.10, 0.38, 0.26, 1.0],
];

#[cfg(target_os = "android")]
fn init_logging() {
    use std::sync::Once;
    static ONCE: Once = Once::new();
    ONCE.call_once(|| {
        android_logger::init_once(
            android_logger::Config::default()
                .with_max_level(log::LevelFilter::Info)
                .with_tag("PhotoCraftSpike"),
        );
    });
}

#[cfg(not(target_os = "android"))]
fn init_logging() {}

fn log_info(message: &str) {
    #[cfg(target_os = "android")]
    log::info!("{message}");
    #[cfg(not(target_os = "android"))]
    eprintln!("{message}");
}

#[derive(Debug)]
struct AndroidDisplay;

impl HasDisplayHandle for AndroidDisplay {
    fn display_handle(&self) -> Result<DisplayHandle<'_>, HandleError> {
        // SAFETY: the Android display handle has no borrowed data; it is a unit
        // handle that EGL resolves from the current process.
        Ok(unsafe {
            DisplayHandle::borrow_raw(RawDisplayHandle::Android(AndroidDisplayHandle::new()))
        })
    }
}

fn create_state(window: *mut c_void, width: u32, height: u32) -> Result<State, String> {
    init_logging();
    let window = NonNull::new(window).ok_or_else(|| "null ANativeWindow".to_string())?;
    let mut instance_desc =
        wgpu::InstanceDescriptor::new_with_display_handle(Box::new(AndroidDisplay));
    instance_desc.backends = wgpu::Backends::GL | wgpu::Backends::VULKAN;
    let instance = wgpu::Instance::new(instance_desc);
    let target = wgpu::SurfaceTargetUnsafe::RawHandle {
        raw_display_handle: Some(RawDisplayHandle::Android(AndroidDisplayHandle::new())),
        raw_window_handle: RawWindowHandle::AndroidNdk(AndroidNdkWindowHandle::new(window)),
    };
    // SAFETY: the caller guarantees the ANativeWindow outlives this surface. The
    // AndroidNativeSurface delegate detaches the surface before destruction.
    let surface = unsafe { instance.create_surface_unsafe(target) }
        .map_err(|e| format!("create_surface: {e}"))?;

    let adapter = pollster::block_on(instance.request_adapter(&wgpu::RequestAdapterOptions {
        power_preference: wgpu::PowerPreference::HighPerformance,
        compatible_surface: Some(&surface),
        force_fallback_adapter: false,
        apply_limit_buckets: false,
    }))
    .map_err(|e| format!("request_adapter: {e}"))?;
    let info = adapter.get_info();
    log_info(&format!("adapter={} backend={:?} type={:?}", info.name, info.backend, info.device_type));

    let (device, queue) = pollster::block_on(adapter.request_device(&wgpu::DeviceDescriptor {
        label: Some("photocraft_mobile_spike"),
        required_features: wgpu::Features::empty(),
        required_limits: adapter.limits(),
        ..Default::default()
    }))
    .map_err(|e| format!("request_device: {e}"))?;

    let caps = surface.get_capabilities(&adapter);
    if caps.formats.is_empty() {
        return Err("surface has no formats".to_string());
    }
    let format = caps.formats.iter().copied().find(|f| f.is_srgb()).unwrap_or(caps.formats[0]);
    let config = wgpu::SurfaceConfiguration {
        usage: wgpu::TextureUsages::RENDER_ATTACHMENT,
        format,
        color_space: wgpu::SurfaceColorSpace::Auto,
        width: width.max(1),
        height: height.max(1),
        present_mode: wgpu::PresentMode::Fifo,
        alpha_mode: caps.alpha_modes.first().copied().unwrap_or(wgpu::CompositeAlphaMode::Auto),
        view_formats: vec![],
        desired_maximum_frame_latency: 2,
    };
    surface.configure(&device, &config);

    let shader = device.create_shader_module(wgpu::ShaderModuleDescriptor {
        label: Some("photocraft_image_shader"),
        source: wgpu::ShaderSource::Wgsl(IMAGE_SHADER.into()),
    });
    let layout = device.create_bind_group_layout(&wgpu::BindGroupLayoutDescriptor {
        label: Some("photocraft_image_layout"),
        entries: &[
            wgpu::BindGroupLayoutEntry {
                binding: 0,
                visibility: wgpu::ShaderStages::FRAGMENT,
                ty: wgpu::BindingType::Texture {
                    sample_type: wgpu::TextureSampleType::Float { filterable: true },
                    view_dimension: wgpu::TextureViewDimension::D2,
                    multisampled: false,
                },
                count: None,
            },
            wgpu::BindGroupLayoutEntry {
                binding: 1,
                visibility: wgpu::ShaderStages::FRAGMENT,
                ty: wgpu::BindingType::Sampler(wgpu::SamplerBindingType::Filtering),
                count: None,
            },
        ],
    });
    let pipeline_layout = device.create_pipeline_layout(&wgpu::PipelineLayoutDescriptor {
        label: Some("photocraft_image_pipeline_layout"),
        bind_group_layouts: &[Some(&layout)],
        immediate_size: 0,
    });
    let pipeline = device.create_render_pipeline(&wgpu::RenderPipelineDescriptor {
        label: Some("photocraft_image_pipeline"),
        layout: Some(&pipeline_layout),
        vertex: wgpu::VertexState {
            module: &shader,
            entry_point: Some("vs"),
            buffers: &[],
            compilation_options: Default::default(),
        },
        fragment: Some(wgpu::FragmentState {
            module: &shader,
            entry_point: Some("fs"),
            targets: &[Some(wgpu::ColorTargetState {
                format: config.format,
                blend: None,
                write_mask: wgpu::ColorWrites::ALL,
            })],
            compilation_options: Default::default(),
        }),
        primitive: wgpu::PrimitiveState::default(),
        depth_stencil: None,
        multisample: wgpu::MultisampleState::default(),
        multiview_mask: None,
        cache: None,
    });
    let sampler = device.create_sampler(&wgpu::SamplerDescriptor {
        label: Some("photocraft_image_sampler"),
        mag_filter: wgpu::FilterMode::Linear,
        min_filter: wgpu::FilterMode::Linear,
        ..Default::default()
    });
    log_info(&format!(
        "surface configured {}x{} format={:?} alpha={:?}",
        config.width, config.height, config.format, config.alpha_mode
    ));

    Ok(State { surface, device, queue, config, color_index: 0, pipeline, sampler, image: None })
}

fn render_state(state: &mut State) -> Result<(), String> {
    let frame = match state.surface.get_current_texture() {
        wgpu::CurrentSurfaceTexture::Success(texture) | wgpu::CurrentSurfaceTexture::Suboptimal(texture) => texture,
        other => return Err(format!("get_current_texture: {other:?}")),
    };
    let view = frame.texture.create_view(&wgpu::TextureViewDescriptor::default());
    let color = COLORS[state.color_index % COLORS.len()];
    let mut encoder = state.device.create_command_encoder(&wgpu::CommandEncoderDescriptor {
        label: Some("photocraft_mobile_spike_clear"),
    });
    {
        let mut pass = encoder.begin_render_pass(&wgpu::RenderPassDescriptor {
            label: Some("photocraft_mobile_spike_pass"),
            color_attachments: &[Some(wgpu::RenderPassColorAttachment {
                view: &view,
                depth_slice: None,
                resolve_target: None,
                ops: wgpu::Operations {
                    load: wgpu::LoadOp::Clear(wgpu::Color {
                        r: color[0],
                        g: color[1],
                        b: color[2],
                        a: color[3],
                    }),
                    store: wgpu::StoreOp::Store,
                },
            })],
            depth_stencil_attachment: None,
            timestamp_writes: None,
            occlusion_query_set: None,
            multiview_mask: None,
        });
        if let Some(image) = &state.image {
            pass.set_pipeline(&state.pipeline);
            pass.set_bind_group(0, &image.bind_group, &[]);
            pass.draw(0..3, 0..1);
        }
    }
    state.queue.submit(Some(encoder.finish()));
    state.queue.present(frame);
    Ok(())
}

fn ffi_result(f: impl FnOnce() -> Result<(), String> + std::panic::UnwindSafe) -> i32 {
    match std::panic::catch_unwind(f) {
        Ok(Ok(())) => 0,
        Ok(Err(e)) => {
            log_info(&format!("ffi error: {e}"));
            -3
        }
        Err(_) => {
            log_info("ffi panic");
            -5
        }
    }
}

#[no_mangle]
pub extern "C" fn pc_spike_abi_version() -> u32 {
    1
}

#[no_mangle]
pub extern "C" fn pc_spike_attach(window: *mut c_void, width: u32, height: u32) -> i32 {
    ffi_result(|| {
        let state = create_state(window, width, height)?;
        STATE.with(|slot| {
            *slot.borrow_mut() = Some(state);
        });
        Ok(())
    })
}

#[no_mangle]
pub extern "C" fn pc_spike_resize(width: u32, height: u32) -> i32 {
    ffi_result(|| {
        STATE.with(|slot| {
            let mut slot = slot.borrow_mut();
            let state = slot.as_mut().ok_or_else(|| "surface not attached".to_string())?;
            state.config.width = width.max(1);
            state.config.height = height.max(1);
            state.surface.configure(&state.device, &state.config);
            Ok(())
        })
    })
}

#[no_mangle]
pub extern "C" fn pc_spike_render() -> i32 {
    ffi_result(|| {
        STATE.with(|slot| {
            let mut slot = slot.borrow_mut();
            let state = slot.as_mut().ok_or_else(|| "surface not attached".to_string())?;
            render_state(state)
        })
    })
}

#[no_mangle]
pub extern "C" fn pc_spike_bump() -> i32 {
    ffi_result(|| {
        STATE.with(|slot| {
            let mut slot = slot.borrow_mut();
            let state = slot.as_mut().ok_or_else(|| "surface not attached".to_string())?;
            state.color_index = state.color_index.wrapping_add(1);
            render_state(state)
        })
    })
}

#[no_mangle]
pub extern "C" fn pc_spike_reset() -> i32 {
    ffi_result(|| {
        STATE.with(|slot| {
            let mut slot = slot.borrow_mut();
            let state = slot.as_mut().ok_or_else(|| "surface not attached".to_string())?;
            state.color_index = 0;
            render_state(state)
        })
    })
}

#[no_mangle]
pub extern "C" fn pc_spike_upload_image(
    pixels: *const u8,
    width: u32,
    height: u32,
) -> i32 {
    if pixels.is_null() || width == 0 || height == 0 {
        return -2;
    }
    ffi_result(|| {
        STATE.with(|slot| {
            let mut slot = slot.borrow_mut();
            let state = slot.as_mut().ok_or_else(|| "surface not attached".to_string())?;
            let bytes = unsafe {
                std::slice::from_raw_parts(pixels, width as usize * height as usize * 4)
            };
            let row = width * 4;
            let padded = row.div_ceil(256) * 256;
            let mut upload = Vec::with_capacity(padded as usize * height as usize);
            for y in 0..height as usize {
                let start = y * row as usize;
                upload.extend_from_slice(&bytes[start..start + row as usize]);
                upload.resize(upload.len() + (padded - row) as usize, 0);
            }
            let texture = state.device.create_texture(&wgpu::TextureDescriptor {
                label: Some("photocraft_engine_image"),
                size: wgpu::Extent3d { width, height, depth_or_array_layers: 1 },
                mip_level_count: 1,
                sample_count: 1,
                dimension: wgpu::TextureDimension::D2,
                format: wgpu::TextureFormat::Rgba8Unorm,
                usage: wgpu::TextureUsages::TEXTURE_BINDING | wgpu::TextureUsages::COPY_DST,
                view_formats: &[],
            });
            state.queue.write_texture(
                wgpu::TexelCopyTextureInfo {
                    texture: &texture,
                    mip_level: 0,
                    origin: wgpu::Origin3d::ZERO,
                    aspect: wgpu::TextureAspect::All,
                },
                &upload,
                wgpu::TexelCopyBufferLayout {
                    offset: 0,
                    bytes_per_row: Some(padded),
                    rows_per_image: Some(height),
                },
                wgpu::Extent3d { width, height, depth_or_array_layers: 1 },
            );
            let view = texture.create_view(&wgpu::TextureViewDescriptor::default());
            let bind_group = state.device.create_bind_group(&wgpu::BindGroupDescriptor {
                label: Some("photocraft_image_bind_group"),
                layout: &state.pipeline.get_bind_group_layout(0),
                entries: &[
                    wgpu::BindGroupEntry { binding: 0, resource: wgpu::BindingResource::TextureView(&view) },
                    wgpu::BindGroupEntry { binding: 1, resource: wgpu::BindingResource::Sampler(&state.sampler) },
                ],
            });
            state.image = Some(Image { bind_group, _texture: texture });
            log_info(&format!("uploaded {width}x{height} image"));
            render_state(state)
        })
    })
}

#[no_mangle]
pub extern "C" fn pc_spike_detach() {
    STATE.with(|slot| {
        *slot.borrow_mut() = None;
    });
}
