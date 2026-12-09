//! Sony PTP/IP discovery. Only a DigitalImaging advertisement is a camera candidate;
//! a listening TCP port alone is not proof that the device is a supported camera.

use std::io::{Read, Write};
use std::net::{Ipv4Addr, SocketAddr, TcpStream, UdpSocket};
use std::time::{Duration, Instant};

const SERVICE: &str = "urn:schemas-sony-com:service:DigitalImaging:1";
const SCAN_TIME: Duration = Duration::from_secs(3);
const DESCRIPTION_TIME: Duration = Duration::from_secs(1);
const MAX_DESCRIPTION: u64 = 64 * 1024;

#[derive(Clone, Debug, PartialEq, Eq)]
pub(super) struct Camera {
    pub(super) endpoint: SocketAddr,
    pub(super) name: String,
}

/// An advertisement supplies a description on the responding device, never a third-party URL.
fn location(response: &str, source: Ipv4Addr) -> Option<(SocketAddr, String)> {
    let mut lines = response.lines();
    if !lines.next()?.starts_with("HTTP/1.1 200") {
        return None;
    }
    let mut service_matches = false;
    let mut url = None;
    for line in lines {
        let Some((key, value)) = line.split_once(':') else { continue };
        if key.eq_ignore_ascii_case("st") {
            service_matches = value.trim() == SERVICE;
        } else if key.eq_ignore_ascii_case("location") {
            url = Some(value.trim());
        }
    }
    if !service_matches {
        return None;
    }
    let (authority, path) = url?.strip_prefix("http://")?.split_once('/')?;
    let endpoint = authority.parse::<SocketAddr>().ok().or_else(|| authority.parse::<Ipv4Addr>().ok().map(|ip| SocketAddr::from((ip, 80))))?;
    if endpoint.ip() != source || path.chars().any(char::is_control) {
        return None;
    }
    Some((endpoint, format!("/{path}")))
}

fn description(endpoint: SocketAddr, path: &str) -> Option<String> {
    let mut stream = TcpStream::connect_timeout(&endpoint, DESCRIPTION_TIME).ok()?;
    stream.set_read_timeout(Some(DESCRIPTION_TIME)).ok()?;
    stream.set_write_timeout(Some(DESCRIPTION_TIME)).ok()?;
    write!(stream, "GET {path} HTTP/1.0\r\nHost: {endpoint}\r\nConnection: close\r\n\r\n").ok()?;
    let mut bytes = Vec::new();
    stream.take(MAX_DESCRIPTION + 1).read_to_end(&mut bytes).ok()?;
    if bytes.len() as u64 > MAX_DESCRIPTION {
        return None;
    }
    let response = std::str::from_utf8(&bytes).ok()?;
    let (headers, body) = response.split_once("\r\n\r\n")?;
    if headers.lines().next()?.split_whitespace().nth(1) != Some("200") {
        return None;
    }
    name(body)
}

fn name(xml: &str) -> Option<String> {
    let doc = roxmltree::Document::parse(xml).ok()?;
    for key in ["X_ModelName", "friendlyName", "modelName"] {
        if let Some(value) = doc.descendants().find(|node| node.has_tag_name(key)).and_then(|node| node.text()) {
            let value: String = value.trim().chars().filter(|ch| !ch.is_control()).take(160).collect();
            if !value.is_empty() {
                return Some(value);
            }
        }
    }
    None
}

pub(super) fn scan() -> Result<Vec<Camera>, String> {
    let scan = || -> std::io::Result<Vec<Camera>> {
        let socket = UdpSocket::bind((Ipv4Addr::UNSPECIFIED, 0))?;
        socket.set_read_timeout(Some(Duration::from_millis(200)))?;
        socket.set_multicast_ttl_v4(2)?;
        let request = format!("M-SEARCH * HTTP/1.1\r\nHOST: 239.255.255.250:1900\r\nMAN: \"ssdp:discover\"\r\nMX: 1\r\nST: {SERVICE}\r\n\r\n");
        for _ in 0..2 {
            socket.send_to(request.as_bytes(), (Ipv4Addr::new(239, 255, 255, 250), 1900))?;
        }
        let start = Instant::now();
        let mut candidates = Vec::new();
        let mut packet = [0_u8; 8192];
        while start.elapsed() < SCAN_TIME && candidates.len() < 8 {
            match socket.recv_from(&mut packet) {
                Ok((count, SocketAddr::V4(source))) => {
                    if let Ok(response) = std::str::from_utf8(&packet[..count])
                        && let Some(candidate) = location(response, *source.ip())
                        && !candidates.contains(&candidate)
                    {
                        candidates.push(candidate);
                    }
                }
                Err(error) if matches!(error.kind(), std::io::ErrorKind::WouldBlock | std::io::ErrorKind::TimedOut | std::io::ErrorKind::Interrupted) => {}
                Err(error) => return Err(error),
                _ => {}
            }
        }
        let mut found = Vec::new();
        for (endpoint, path) in candidates {
            let endpoint_ptp = SocketAddr::new(endpoint.ip(), 15740);
            if found.iter().any(|camera: &Camera| camera.endpoint == endpoint_ptp) {
                continue;
            }
            found.push(Camera { endpoint: endpoint_ptp, name: description(endpoint, &path).unwrap_or_else(|| tl!("Sony camera").into()) });
        }
        found.sort_by_key(|camera| camera.endpoint);
        Ok(found)
    };
    scan().map_err(|error| format!("{}: {error}", tl!("Camera search failed")))
}

#[cfg(test)]
mod tests {
    use super::*;

    fn response(service: &str, url: &str) -> String {
        format!("HTTP/1.1 200 OK\r\nsT: {service}\r\nlocation: {url}\r\n\r\n")
    }

    #[test]
    fn only_camera_advertisements_on_the_responding_device_are_used() {
        let source = Ipv4Addr::new(192, 168, 1, 42);
        let valid = response(SERVICE, "http://192.168.1.42:64321/dd.xml");
        assert_eq!(location(&valid, source), Some((SocketAddr::from((source, 64321)), "/dd.xml".into())));
        assert!(location(&response("upnp:rootdevice", "http://192.168.1.42/dd.xml"), source).is_none());
        assert!(location(&response(SERVICE, "http://192.168.1.99/dd.xml"), source).is_none());
        assert!(location(&response(SERVICE, "http://example.com/dd.xml"), source).is_none());
        assert!(location(&valid.replace("200 OK", "404 Not Found"), source).is_none());
    }

    #[test]
    fn camera_names_are_bounded_and_xml_namespaces_are_accepted() {
        assert_eq!(name("<root xmlns:s='urn:sony'><friendlyName>Camera</friendlyName><s:X_ModelName>ZV-E10</s:X_ModelName></root>"), Some("ZV-E10".into()));
        assert_eq!(name("<root><friendlyName>  Sony &amp; Camera  </friendlyName></root>"), Some("Sony & Camera".into()));
        assert!(name("<root>").is_none());
        assert!(name("<root><friendlyName> </friendlyName></root>").is_none());
        assert!(name(&format!("<root><modelName>{}</modelName></root>", "a".repeat(200))).unwrap().len() < 200);
    }
}
