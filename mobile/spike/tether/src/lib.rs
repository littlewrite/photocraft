//! Spike-only Rust tether core (ADR-006, S4-07).
//!
//! The platform supplies whole-packet links; this crate owns PTP/IP framing, the
//! Sony session handshake and the property/live-view commands. No platform
//! camera API is called here, so the same code runs on iOS, Android and macOS.
//!
//! The layer below this crate is deliberately small: one `Link` per TCP
//! connection (control and events), and one `LinkFactory` that opens them. A TCP
//! adapter is included for macOS and the emulator; a host that needs
//! Network.framework or a USB fd implements the same two methods.

pub mod camera;
pub mod ptp;
pub mod ptpip;
pub mod sony;
pub mod transcript;

pub use camera::{CameraOptions, CameraSnapshot, CameraValues, TetherCamera};
pub use ptp::{CapturedImage, DeviceInfo, ExtendedDeviceInfo, PropertyDescriptor, PtpValue};
pub use ptpip::{Error, InitFormat, Link, LinkFactory, PtpIpSession, TcpLink, TcpLinkFactory};
pub use sony::{HandshakeOptions, HandshakeReport, ShutterControl};

#[cfg(test)]
mod tests;
