import SwiftUI
import Foundation

/// One snapshot behind the `camera.*` command family, whether the body is the
/// simulator or a Wi-Fi tether. Both hosts decode the same reply; the panel
/// neither invents values nor keeps a second copy after a command is sent.
public struct CameraSnapshot {
    public var connected = false
    public var simulated = true
    public var pending = false
    public var error = ""
    public var model = "ZV-E10"
    public var propertyCount = 0
    public var shutter = "—"
    public var aperture = "—"
    public var iso = "—"
    public var ev = "—"
    public var whiteBalance = "—"
    public var aspect = "—"
    public var focus = "—"
    public var shots = 0
    /// True while the body is streaming frames the page can ask for.
    public var live = false
    /// Set only after the body's object was fetched and written to disk. The
    /// row under the status line is the proof the shutter was not the end of
    /// the story.
    public var file = ""
    public var name = ""
    public var bytes = 0
    public var values: [String: Double] = [:]

    public init() {}

    public init?(reply: String?) {
        guard let reply,
              let data = reply.data(using: .utf8),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              (root["ok"] as? Bool) == true,
              let result = root["result"] as? [String: Any] else { return nil }
        connected = result["connected"] as? Bool ?? false
        simulated = result["simulated"] as? Bool ?? true
        pending = result["pending"] as? Bool ?? false
        error = result["error"] as? String ?? ""
        model = result["model"] as? String ?? "ZV-E10"
        propertyCount = result["propertyCount"] as? Int ?? 0
        shutter = result["shutter"] as? String ?? "—"
        aperture = result["aperture"] as? String ?? "—"
        iso = result["iso"] as? String ?? "—"
        ev = result["ev"] as? String ?? "—"
        whiteBalance = result["wb"] as? String ?? "—"
        aspect = result["aspect"] as? String ?? "—"
        focus = result["focus"] as? String ?? "—"
        shots = result["shots"] as? Int ?? 0
        live = result["live"] as? Bool ?? false
        file = result["file"] as? String ?? ""
        name = result["name"] as? String ?? ""
        bytes = result["bytes"] as? Int ?? 0
        values = result["values"] as? [String: Double] ?? [:]
    }

    /// The top plate reads the same four values in the order a photographer
    /// changes them. Missing readings stay visible as an em dash.
    public var exposureText: String {
        "\(shutter)   \(aperture)   ISO \(iso)"
    }
}

/// The body the camera page drives: the phone's own camera or a tethered one.
public enum CameraSource {
    case local
    case tether
}

/// Device-camera state the shared page renders. The platform host owns the
/// capture session; the page only reads this state and dispatches actions.
public struct LocalCameraState: Equatable {
    public var available = false
    public var running = false
    public var error = ""
    public var lens = "后置"
    public var flash = "关"
    public var ev: Double = 0
    public var file = ""
    public var name = ""
    public var bytes = 0
    public var shots = 0
    public init() {}
}

/// The dial's bands. They live outside `CameraPanel` because a generic type
/// cannot hold stored static properties.
private enum CameraPanelTables {
    static let fields = ["shutter", "aperture", "iso", "ev"]
    static let titles = ["快门", "光圈", "ISO", "EV"]
    static let modes = [(title: "照片", seconds: 0), (title: "3 秒", seconds: 3), (title: "10 秒", seconds: 10)]
}

/// The shared capture page. The layout follows Compositor's camera page: a
/// 4:3 preview carries the grid, focus point and exposure; the shutter has its
/// own row; the four exposure bands live on a separate circular dial so a
/// drag on the ring can never consume a shutter press (P-057).
public struct CameraPanel<Live: View>: View {
    public var snapshot: CameraSnapshot
    public var close: () -> Void
    /// Returns to camera discovery. When present the top bar shows a "相机"
    /// pill instead of a close button; the discovery page is the only place
    /// that starts a connection.
    public var discover: (() -> Void)?
    /// Called once when the page appears. A host resumes the body already in
    /// the engine (connected, pending, or failed) before falling back to the
    /// simulated body; `open` is reserved for the explicit "restore simulator"
    /// action and must not overwrite an active Wi-Fi session.
    public var resume: () -> Void
    public var open: () -> Void
    public var connect: (String, UInt16) -> Void
    public var set: (String, Double) -> Void
    public var focus: () -> Void
    public var capture: () -> Void
    /// The newest live-view JPEG from the engine, or nil when nothing new is
    /// ready. The host supplies the bytes; the panel owns the cadence so both
    /// platforms poll the same way.
    public var liveFrame: () -> Data?
    /// Turns the JPEG into this platform's image view. iOS decodes with
    /// UIImage; the Android host has no bitmap path yet and never receives a
    /// frame, so the placeholder stays.
    public var liveLayer: (Data) -> Live
    public var liveView: (Bool) -> Void
    public var importFile: (String) -> Bool
    /// The host opens its scoped photo picker; the chosen photo is placed
    /// into the open project as a layer, exactly like a capture.
    public var pickPhoto: () -> Void
    public var poll: () -> Void
    /// Captures saved during this connection. The entry opens the shared batch
    /// panel with them; the camera page itself stays a capture surface.
    public var sessionCount: Int
    public var batchSession: () -> Void
    /// Which body the page drives, plus the host-owned device-camera state and
    /// actions. Defaults keep the tether behaviour where no local camera runs.
    public var source: CameraSource
    /// Hidden until the host can actually drive both bodies; a switch with no
    /// handler would be a dead control.
    public var showsSourceSwitch: Bool
    public var setSource: (CameraSource) -> Void
    public var local: LocalCameraState
    public var localPreview: (CGFloat, CGFloat) -> AnyView
    public var captureLocal: () -> Void
    public var switchLocalLens: () -> Void
    public var cycleLocalFlash: () -> Void
    public var setLocalEV: (Double) -> Void
    public var focusLocal: (CGPoint) -> Void

    @State private var selected = 2
    @State private var showsGrid = true
    @State private var mode = 0
    @State private var countdown: Int?
    /// The host owns the message binding so an asynchronous import (the photo
    /// picker) can report back into the same line a command writes.
    @Binding private var status: String
    @State private var showsMore = false
    @State private var focusPoint = CGPoint(x: 0.5, y: 0.5)
    /// The EV thumb follows the finger; the host hears one bias per drag, not
    /// one per tick.
    @State private var evDraft: Double?
    @State private var host = ""
    @State private var port = "15740"
    @State private var polling = false
    @State private var liveFrameData: Data?


    public init(snapshot: CameraSnapshot,
                status: Binding<String>,
                close: @escaping () -> Void,
                discover: (() -> Void)? = nil,
                resume: @escaping () -> Void,
                open: @escaping () -> Void,
                connect: @escaping (String, UInt16) -> Void,
                set: @escaping (String, Double) -> Void,
                focus: @escaping () -> Void,
                capture: @escaping () -> Void,
                liveFrame: @escaping () -> Data?,
                liveLayer: @escaping (Data) -> Live,
                liveView: @escaping (Bool) -> Void,
                importFile: @escaping (String) -> Bool,
                pickPhoto: @escaping () -> Void,
                poll: @escaping () -> Void,
                sessionCount: Int = 0,
                batchSession: @escaping () -> Void = {},
                source: CameraSource = .tether,
                showsSourceSwitch: Bool = true,
                setSource: @escaping (CameraSource) -> Void = { _ in },
                local: LocalCameraState = LocalCameraState(),
                localPreview: @escaping (CGFloat, CGFloat) -> AnyView = { _, _ in AnyView(Color.black) },
                captureLocal: @escaping () -> Void = {},
                switchLocalLens: @escaping () -> Void = {},
                cycleLocalFlash: @escaping () -> Void = {},
                setLocalEV: @escaping (Double) -> Void = { _ in },
                focusLocal: @escaping (CGPoint) -> Void = { _ in }) {
        self.snapshot = snapshot
        self._status = status
        self.close = close
        self.discover = discover
        self.resume = resume
        self.open = open
        self.connect = connect
        self.set = set
        self.focus = focus
        self.capture = capture
        self.liveFrame = liveFrame
        self.liveLayer = liveLayer
        self.liveView = liveView
        self.importFile = importFile
        self.pickPhoto = pickPhoto
        self.poll = poll
        self.sessionCount = sessionCount
        self.batchSession = batchSession
        self.source = source
        self.showsSourceSwitch = showsSourceSwitch
        self.setSource = setSource
        self.local = local
        self.localPreview = localPreview
        self.captureLocal = captureLocal
        self.switchLocalLens = switchLocalLens
        self.cycleLocalFlash = cycleLocalFlash
        self.setLocalEV = setLocalEV
        self.focusLocal = focusLocal
    }

    public var body: some View {
        GeometryReader { geo in
            let compact = geo.size.height < 720
            let wide = geo.size.width >= 760
            let landscape = geo.size.width > geo.size.height
            VStack(spacing: 0) {
                topBar
                if wide {
                    wideBody(size: geo.size, compact: compact)
                } else if landscape {
                    landscapeBody(size: geo.size, compact: compact)
                } else {
                    portraitBody(size: geo.size, compact: compact)
                }
            }
            .background(Color.black.ignoresSafeArea())
        }
        .onAppear {
            resume()
            polling = true
            pollTick()
        }
        .onDisappear {
            polling = false
        }
        .onChange(of: snapshot.connected) { _, connected in
            if !connected { liveFrameData = nil }
        }
        .onChange(of: snapshot.file) { _, file in
            // The event that carries the saved file replaces "正在拍摄…" with
            // the row that names it. Clearing the transient line here keeps
            // the status from claiming a capture that already finished.
            if !file.isEmpty { status = "" }
        }
        .onChange(of: local.file) { _, file in
            if source == .local, !file.isEmpty { status = "" }
        }
    }

    /// Wi-Fi commands are queued to the camera worker; their results arrive as
    /// events. Polling from the page keeps both hosts on one path and never
    /// touches the worker from a view body.
    private func pollTick() {
        guard polling else { return }
        // The host routes this to the active body: engine events for a tether,
        // the device camera's mailbox for the local source.
        poll()
        if source == .tether {
            // Ask unconditionally: the engine returns nil until a frame exists,
            // and the timer closure must not depend on a snapshot captured when
            // the loop started. The host decides when to request a stream.
            if let data = liveFrame(), data != liveFrameData {
                liveFrameData = data
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
            pollTick()
        }
    }

    private func portraitBody(size: CGSize, compact: Bool) -> some View {
        VStack(spacing: 0) {
            VStack(spacing: 6) {
                exposureStrip
                if source == .local { localExposureRow }
                shutterRow
            }
            .padding(.horizontal, 10)
            .padding(.top, 6)
            .padding(.bottom, 8)
            .background(Color.black)

            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: compact ? 10 : 14) {
                    if source == .tether && showsMore { moreSettings }
                    if source == .local && showsMore { localInfo }
                    preview(width: min(size.width - 20, 560),
                            height: min((size.width - 20) * previewRatio, compact ? 232 : 420))
                    if source == .tether {
                        dial(size: compact ? 146 : 174)
                    } else {
                        localSettings
                    }
                    modeRow
                    statusLine
                    if !activeFile.isEmpty { captureResultRow }
                    if sessionCount > 0 { sessionRow }
                }
                .padding(.horizontal, 14)
                .padding(.top, 8)
                .padding(.bottom, 16)
                .frame(maxWidth: 640)
                .frame(maxWidth: .infinity)
            }
        }
    }

    /// A wide window is the same capture page as the landscape phone, with the
    /// picture on the left and a fixed exposure/shutter column on the right.
    private func wideBody(size: CGSize, compact: Bool) -> some View {
        let sideWidth = min(max(size.width * 0.32, 300), 360)
        let previewWidth = max(320, size.width - sideWidth - 48)
        let previewHeight = max(240, size.height - 220)
        return HStack(alignment: .top, spacing: 16) {
            VStack(spacing: 10) {
                preview(width: previewWidth, height: previewHeight)
                statusLine
                if !activeFile.isEmpty { captureResultRow }
                if sessionCount > 0 { sessionRow }
                Spacer(minLength: 0)
            }
            .padding(.leading, 18)
            .padding(.vertical, 10)

            VStack(spacing: 6) {
                exposureStrip
                if source == .local { localExposureRow }
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(spacing: 8) {
                        if source == .tether {
                            dial(size: compact ? 148 : 174)
                            modeRow
                            if showsMore { moreSettings }
                        } else {
                            localSettings
                            if showsMore { localInfo }
                            modeRow
                        }
                    }
                    .padding(.bottom, 2)
                }
                shutterRow.frame(height: 74)
            }
            .frame(width: sideWidth)
            .padding(.trailing, 18)
            .padding(.vertical, 8)
        }
    }

    /// A landscape phone has only ~330 points below the top bar. The preview
    /// sits on the left and the controls scroll on the right; the shutter and
    /// exposure strip stay pinned so they never move off the screen.
    private func landscapeBody(size: CGSize, compact: Bool) -> some View {
        let sideWidth = min(max(size.width * 0.36, 260), 320)
        let previewWidth = max(200, size.width - sideWidth - 44)
        let previewHeight = max(150, min(previewWidth * previewRatio, size.height - 112))
        return HStack(alignment: .top, spacing: 12) {
            VStack(spacing: 8) {
                preview(width: previewWidth, height: previewHeight)
                statusLine
                if !activeFile.isEmpty { captureResultRow }
                if sessionCount > 0 { sessionRow }
                Spacer(minLength: 0)
            }
            .padding(.leading, 14)
            .padding(.vertical, 6)

            VStack(spacing: 6) {
                exposureStrip
                if source == .local { localExposureRow }
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(spacing: 8) {
                        if source == .tether {
                            dial(size: compact ? 140 : 174)
                            modeRow
                            if showsMore { moreSettings }
                        } else {
                            localSettings
                            if showsMore { localInfo }
                            modeRow
                        }
                    }
                    .padding(.bottom, 2)
                }
                shutterRow.frame(height: 74)
            }
            .frame(width: sideWidth)
            .padding(.trailing, 14)
            .padding(.vertical, 6)
        }
    }

    private var exposureStrip: some View {
        HStack(spacing: 2) {
            if source == .local {
                stripReadout("镜头", local.lens)
                stripReadout("闪光", local.flash)
                stripReadout("EV", String(format: "%+.1f", local.ev))
                stripReadout("已拍", "\(local.shots)")
            } else {
                stripButton("画幅", aspectLabel, active: false) { cycleAspect() }
                stripButton("光圈", snapshot.aperture, active: selected == 1) { selected = 1 }
                stripButton("快门", snapshot.shutter, active: selected == 0) { selected = 0 }
                stripButton("ISO", snapshot.iso, active: selected == 2) { selected = 2 }
                stripButton("EV", snapshot.ev, active: selected == 3) { selected = 3 }
                stripButton("白平衡", snapshot.whiteBalance, active: false) { cycleWhiteBalance() }
            }
        }
        .frame(maxWidth: 640)
        .frame(maxWidth: .infinity)
    }

    private func stripButton(_ label: String, _ value: String, active: Bool,
                             action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 1) {
                Text(value)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(active ? MobileStyle.accentBright : .white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .monospacedDigit()
                Text(label)
                    .font(.system(size: 9))
                    .foregroundColor(Color.white.opacity(0.42))
            }
            .frame(maxWidth: .infinity)
            .frame(height: 36)
            .background(active ? Color.white.opacity(0.06) : Color.clear)
            .clipShape(RoundedRectangle(cornerRadius: 4))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(stripAccessibilityLabel(label))
        .accessibilityValue(value)
    }

    private func stripAccessibilityLabel(_ label: String) -> String {
        if label == "画幅" { return "画幅" }
        if label == "白平衡" { return "WB参数" }
        return label + "参数"
    }

    private func stripReadout(_ label: String, _ value: String) -> some View {
        VStack(spacing: 1) {
            Text(value)
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .monospacedDigit()
            Text(label)
                .font(.system(size: 9))
                .foregroundColor(Color.white.opacity(0.42))
        }
        .frame(maxWidth: .infinity)
        .frame(height: 36)
    }

    private func cycleAspect() {
        let current = snapshot.values["aspect"] ?? (2.0 / 3.0)
        let next = (((current * 3).rounded() + 1).truncatingRemainder(dividingBy: 4)) / 3
        set("aspect", next)
        status = "画幅 · camera.set"
    }

    private func cycleWhiteBalance() {
        let count = 6.0
        let current = snapshot.values["wb"] ?? 0
        let next = (current * (count - 1)).rounded()
        let value = (next + 1).truncatingRemainder(dividingBy: count) / (count - 1)
        set("wb", value)
        status = "白平衡 · camera.set"
    }

    private var topBar: some View {
        HStack(spacing: 8) {
            if let discover {
                Button(action: discover) {
                    HStack(spacing: 4) {
                        Image(systemName: "chevron.left").font(.system(size: 11, weight: .semibold))
                        Text("相机").font(.system(size: 11.5, weight: .semibold))
                    }
                    .foregroundColor(.white)
                    .padding(.horizontal, 10)
                    .frame(height: 34)
                    .background(Color.white.opacity(0.10))
                    .clipShape(RoundedRectangle(cornerRadius: 6))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("返回相机发现")
            } else {
                Button(action: close) {
                    Image(systemName: "xmark")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(.white)
                        .frame(width: 34, height: 34)
                        .background(Color.white.opacity(0.10))
                        .clipShape(RoundedRectangle(cornerRadius: 6))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("关闭相机")
            }

            if showsSourceSwitch {
                sourceSwitch
            }

            HStack(spacing: 6) {
                Circle()
                    .fill(dotColor)
                    .frame(width: 6, height: 6)
                Text(identityText)
                    .font(.system(size: 11.5, weight: .semibold))
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            .padding(.horizontal, 10)
            .frame(height: 34)
            .background(Color.white.opacity(0.08))
            .clipShape(RoundedRectangle(cornerRadius: 6))

            Spacer(minLength: 4)

            if let discover {
                Button(action: discover) {
                    Image(systemName: "plus")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(.white)
                        .frame(width: 34, height: 34)
                        .background(Color.white.opacity(0.10))
                        .clipShape(RoundedRectangle(cornerRadius: 6))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("查找其他相机")
            }

            Button {
                showsMore.toggle()
            } label: {
                Image(systemName: "info.circle")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(.white)
                    .frame(width: 34, height: 34)
                    .background(Color.white.opacity(0.10))
                    .clipShape(RoundedRectangle(cornerRadius: 6))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("相机信息")
            .accessibilityIdentifier("camera.menu")
        }
        .foregroundColor(.white)
        .padding(.horizontal, 10)
        .padding(.top, 4)
        .padding(.bottom, 4)
        .frame(maxWidth: .infinity)
    }

    private var dotColor: Color {
        if source == .local { return local.running ? .green : Color.white.opacity(0.35) }
        if snapshot.pending { return MobileStyle.accentBright }
        return snapshot.connected ? .green : Color.white.opacity(0.35)
    }

    private var identityText: String {
        if source == .local {
            return local.available ? "本机 · \(local.lens)" : "本机相机"
        }
        return snapshot.model.isEmpty ? "相机" : snapshot.model
    }

    /// The page drives one body at a time. Switching is the host's job; the
    /// panel only reports the choice.
    private var sourceSwitch: some View {
        HStack(spacing: 0) {
            sourceButton("本机", .local)
            sourceButton("联机", .tether)
        }
        .padding(2)
        .background(Color.white.opacity(0.12))
        .clipShape(Capsule())
    }

    private func sourceButton(_ title: String, _ value: CameraSource) -> some View {
        Button {
            setSource(value)
        } label: {
            Text(title)
                .font(.caption.weight(source == value ? .semibold : .regular))
                .foregroundColor(source == value ? .black : .white.opacity(0.7))
                .padding(.horizontal, 9)
                .frame(height: 28)
                .background(source == value ? Color.white : Color.clear)
                .clipShape(Capsule())
                .fixedSize()
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(title)相机")
        .accessibilityIdentifier(value == .local ? "camera.source.local" : "camera.source.tether")
    }

    /// The label the aspect button shows and exposes. It is the body's
    /// confirmed value, never the local request that was just sent.
    private var aspectLabel: String {
        snapshot.aspect == "—" ? "4:3" : snapshot.aspect
    }

    /// The preview follows the body's confirmed aspect, not a local label.
    private var previewRatio: CGFloat {
        switch snapshot.aspect {
        case "3:2": return 2.0 / 3.0
        case "16:9": return 9.0 / 16.0
        case "1:1": return 1
        default: return 3.0 / 4.0
        }
    }

    private func preview(width: CGFloat, height: CGFloat) -> some View {
        ZStack {
            if source == .local {
                if local.available {
                    localPreview(width, height)
                        .frame(width: width, height: height)
                        .clipped()
                        .allowsHitTesting(false)
                        .accessibilityIdentifier("camera.localImage")
                } else {
                    VStack(spacing: 6) {
                        Text("本机相机不可用")
                            .font(.footnote.weight(.semibold))
                        Text(local.error.isEmpty ? "在设置中允许访问相机" : local.error)
                            .font(.caption2)
                            .multilineTextAlignment(.center)
                            .foregroundColor(.white.opacity(0.6))
                    }
                    .padding(12)
                    .frame(width: width, height: height)
                    .background(Color.black.opacity(0.55))
                    .foregroundColor(.white)
                    .accessibilityIdentifier("camera.localUnavailable")
                }
            } else if let liveFrameData {
                liveLayer(liveFrameData)
                    .frame(width: width, height: height)
                    .clipped()
                    .allowsHitTesting(false)
                    .accessibilityIdentifier("camera.liveImage")
            } else {
                // The stand-in until the first frame arrives; the LIVE badge
                // says whether a stream is actually running.
                LinearGradient(
                    colors: [Color(red: 0.27, green: 0.30, blue: 0.35),
                             Color(red: 0.08, green: 0.09, blue: 0.11)],
                    startPoint: .top,
                    endPoint: .bottom
                )
                Ellipse()
                    .fill(Color.white.opacity(0.10))
                    .frame(width: width * 0.30, height: height * 0.56)
                    .offset(y: height * 0.13)
                Rectangle()
                    .fill(Color.black.opacity(0.30))
                    .frame(height: 1)
                    .offset(y: height * 0.28)
            }

            if showsGrid && previewHasFeed {
                Path { path in
                    for part in [1.0 / 3.0, 2.0 / 3.0] {
                        path.move(to: CGPoint(x: width * part, y: 0))
                        path.addLine(to: CGPoint(x: width * part, y: height))
                        path.move(to: CGPoint(x: 0, y: height * part))
                        path.addLine(to: CGPoint(x: width, y: height * part))
                    }
                }
                .stroke(Color.white.opacity(0.16), lineWidth: 0.5)
            }

            if previewHasFeed {
                focusReticle(width: width, height: height)
            }

            VStack {
                HStack(alignment: .top, spacing: 7) {
                    HStack(spacing: 5) {
                        Circle()
                            .fill(liveIsRunning ? Color.green : Color.white.opacity(0.35))
                            .frame(width: 6, height: 6)
                        Text("LIVE")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundColor(liveIsRunning ? .white : .white.opacity(0.5))
                    }
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(Color.black.opacity(0.55))
                    .clipShape(RoundedRectangle(cornerRadius: 3))

                    Text(previewExposureText)
                        .font(.system(size: 9).monospacedDigit())
                        .lineLimit(1)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(Color.black.opacity(0.55))
                        .clipShape(RoundedRectangle(cornerRadius: 3))
                    Spacer(minLength: 0)
                }
                Spacer()
                if previewHasFeed {
                    HStack {
                        Text("轻点画面设置对焦点")
                            .font(.system(size: 9.5))
                            .foregroundColor(.white.opacity(0.58))
                        Spacer()
                        Text("AF")
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundColor(MobileStyle.accentBright)
                    }
                }
            }
            .padding(10)
        }
        .frame(width: width, height: height)
        .clipShape(RoundedRectangle(cornerRadius: 4))
        .overlay(
            RoundedRectangle(cornerRadius: 4)
                .stroke(Color.white.opacity(0.10), lineWidth: 0.5)
        )
        .contentShape(RoundedRectangle(cornerRadius: 4))
        .gesture(
            DragGesture(minimumDistance: 0)
                .onEnded { value in
                    let point = CGPoint(
                        x: min(0.92, max(0.08, value.location.x / max(width, 1))),
                        y: min(0.92, max(0.08, value.location.y / max(height, 1)))
                    )
                    focusPoint = point
                    if source == .local {
                        focusLocal(point)
                        status = "对焦 · 本机相机"
                    } else {
                        focus()
                        status = "对焦 · camera.focus"
                    }
                }
        )
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("camera.preview")
        .accessibilityValue(aspectLabel)
    }

    private var liveIsRunning: Bool {
        source == .local ? local.running : snapshot.live
    }

    /// Framing aids only make sense over a live picture; the local surface
    /// says why it has none instead of drawing a reticle on black.
    private var previewHasFeed: Bool {
        source != .local || local.available
    }

    private var previewExposureText: String {
        source == .local
            ? String(format: "%+.1f EV", local.ev)
            : snapshot.exposureText
    }

    /// The device camera has no body dial: lens, flash and exposure bias are
    /// the controls that change the next frame.
    private var localSettings: some View {
        HStack(spacing: 8) {
            localSettingButton("镜头", local.lens, id: "camera.lens", action: switchLocalLens)
            localSettingButton("闪光", local.flash, id: "camera.flash", action: cycleLocalFlash)
        }
        .foregroundColor(.white)
    }

    private func localSettingButton(_ title: String,
                                    _ value: String,
                                    id: String,
                                    action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Text(title)
                    .font(.caption2)
                    .foregroundColor(.white.opacity(0.52))
                Text(value)
                    .font(.caption.weight(.semibold))
            }
            .frame(maxWidth: .infinity)
            .frame(height: 36)
            .background(Color.white.opacity(0.10))
            .clipShape(RoundedRectangle(cornerRadius: 9))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(title) \(value)")
        .accessibilityIdentifier(id)
    }

    private var localExposureRow: some View {
        let shown = evDraft ?? local.ev
        return HStack(spacing: 8) {
            Text("EV")
                .font(.caption2)
                .foregroundColor(.white.opacity(0.52))
            Slider(value: Binding(get: { evDraft ?? local.ev },
                                  set: { evDraft = $0 }),
                   in: -3...3, step: 0.5) { editing in
                guard !editing else { return }
                setLocalEV(evDraft ?? local.ev)
                evDraft = nil
            }
            .tint(MobileStyle.accent)
            .accessibilityIdentifier("camera.localEV")
            Text(String(format: "%+.1f", shown))
                .font(.caption.monospacedDigit())
                .frame(width: 40, alignment: .trailing)
            Button {
                evDraft = nil
                setLocalEV(0)
            } label: {
                Image(systemName: "arrow.counterclockwise").font(.caption2)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("曝光归零")
        }
        .foregroundColor(.white)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(Color.white.opacity(0.07))
        .clipShape(RoundedRectangle(cornerRadius: 9))
    }

    private var localInfo: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack {
                Text("相机信息").font(.system(size: 11.5, weight: .semibold))
                Spacer()
                Button("收起") { showsMore = false }
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundColor(MobileStyle.accent)
                    .buttonStyle(.plain)
            }
            VStack(alignment: .leading, spacing: 6) {
                row("机型", "本机 · \(local.lens)")
                row("连接", "设备摄像头")
                row("状态", local.error.isEmpty ? (local.running ? "运行中" : "已停止") : local.error)
                row("闪光", local.flash)
                row("EV", String(format: "%+.1f", local.ev))
                row("本会话", "\(local.shots) 张")
                if !local.name.isEmpty { row("最近文件", local.name) }
            }
            .padding(9)
            .background(Color.white.opacity(0.06))
            .clipShape(RoundedRectangle(cornerRadius: 6))
        }
        .foregroundColor(.white)
    }

    private var activeFile: String { source == .local ? local.file : snapshot.file }
    private var activeName: String { source == .local ? local.name : snapshot.name }
    private var activeBytes: Int { source == .local ? local.bytes : snapshot.bytes }
    private var activeShots: Int { source == .local ? local.shots : snapshot.shots }

    private func focusReticle(width: CGFloat, height: CGFloat) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: 3)
                .stroke(MobileStyle.accentBright, lineWidth: 1.5)
                .frame(width: 36, height: 36)
            Rectangle()
                .fill(MobileStyle.accentBright.opacity(0.8))
                .frame(width: 7, height: 1)
            Rectangle()
                .fill(MobileStyle.accentBright.opacity(0.8))
                .frame(width: 1, height: 7)
        }
        .position(x: focusPoint.x * width, y: focusPoint.y * height)
        .allowsHitTesting(false)
    }

    private func dial(size: CGFloat) -> some View {
        let stroke = size * 0.115
        let radius = (size - stroke) / 2
        return ZStack {
            Circle()
                .stroke(Color.white.opacity(0.10), lineWidth: stroke)
                .frame(width: size - stroke, height: size - stroke)

            // CrossSwift's Android host does not paint custom arc paths or a
            // trimmed Circle reliably. The ring is a full circle with ticks
            // laid out by sine/cosine; only offset Capsules are involved.
            ForEach(0..<4, id: \.self) { index in
                ForEach(0..<7, id: \.self) { tick in
                    let degrees = Double(index) * 90 + 10 + Double(tick) * 12
                    let radians = degrees * Double.pi / 180
                    Capsule()
                        .fill(index == selected
                              ? MobileStyle.accent
                              : Color.white.opacity(0.28))
                        .frame(width: max(2, size * 0.016), height: stroke * 0.72)
                        .rotationEffect(.degrees(degrees))
                        .offset(x: radius * CGFloat(sin(radians)),
                                y: -radius * CGFloat(cos(radians)))
                }
            }

            VStack(spacing: 2) {
                Text(CameraPanelTables.titles[selected])
                    .font(.system(size: 9.5))
                    .foregroundColor(.white.opacity(0.52))
                Text(valueText(selected))
                    .font(.system(size: 18, weight: .medium).monospacedDigit())
                Text("转动圆环调节")
                    .font(.system(size: 9))
                    .foregroundColor(.white.opacity(0.36))
            }
            .frame(width: size - stroke * 2.7, height: size - stroke * 2.7)
            .background(Color.black.opacity(0.38))
            .clipShape(Circle())

            // CrossSwift resolves a touch to the leaf that painted last. A
            // nearly transparent disk above the ticks gives the dial one hit
            // target without changing what the ring looks like.
            Circle()
                .fill(Color.black.opacity(0.02))
                .frame(width: size, height: size)
                .contentShape(Circle())
                .gesture(
                    DragGesture(minimumDistance: 2)
                        .onChanged { value in
                            applyDial(location: value.location, size: size)
                        }
                        // CrossSwift's Android host delivers the first
                        // location to onChanged but not the whole move
                        // stream. Send the last point again so a drag lands
                        // where the finger stopped.
                        .onEnded { value in
                            applyDial(location: value.location, size: size)
                        }
                )
        }
        .frame(width: size, height: size)
        .foregroundColor(.white)
        // A stable handle for the UI test: the ring has no title text of its
        // own, and a coordinate guess would differ between screen sizes.
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("camera.dial")
    }

    private func applyDial(location: CGPoint, size: CGFloat) {
        let centre = size / 2
        let dx = location.x - centre
        let dy = location.y - centre
        let distance = sqrt(dx * dx + dy * dy)
        guard distance >= size * 0.28 else { return }
        var degrees = atan2(dy, dx) * 180 / .pi + 90
        if degrees < 0 { degrees += 360 }
        let index = min(3, max(0, Int(degrees / 90)))
        selected = index
        setFromDial(index: index, location: location, size: size)
    }

    private func setFromDial(index: Int, location: CGPoint, size: CGFloat) {
        let centre = size / 2
        let dx = location.x - centre
        let dy = location.y - centre
        var degrees = atan2(dy, dx) * 180 / .pi + 90
        if degrees < 0 { degrees += 360 }
        let local = min(1, max(0, (degrees - Double(index) * 90) / 90))
        let field = CameraPanelTables.fields[index]
        let target = field == "ev" ? local * 6 - 3 : local
        set(field, target)
        // The body's confirmed value arrives in the next snapshot; do not
        // write the stale pre-command value into the status line.
        status = "\(CameraPanelTables.titles[index]) · camera.set"
    }

    /// Timer modes get their own row. A shutter overlaid on this row hid the
    /// middle timer on Android and swallowed its taps (P-057's sibling).
    private var modeRow: some View {
        HStack(spacing: 8) {
            ForEach(0..<3, id: \.self) { index in
                Button {
                    mode = index
                } label: {
                    Text(CameraPanelTables.modes[index].title)
                        .font(.system(size: 11, weight: mode == index ? .semibold : .regular))
                        .foregroundColor(mode == index ? .black : .white.opacity(0.67))
                        .padding(.horizontal, 14)
                        .frame(height: 28)
                        .background(mode == index ? Color.white : Color.white.opacity(0.10))
                        .clipShape(RoundedRectangle(cornerRadius: 4))
                }
                .buttonStyle(.plain)
            }
        }
        .foregroundColor(.white)
    }

    private var shutterRow: some View {
        HStack {
            Button {
                status = "从相册导入…"
                pickPhoto()
            } label: {
                VStack(spacing: 3) {
                    Image(systemName: "photo").font(.system(size: 16))
                    Text(activeShots == 0 ? "相册" : "\(activeShots) 张")
                        .font(.system(size: 9))
                }
                .frame(width: 46, height: 46)
                .background(Color.white.opacity(0.10))
                .clipShape(RoundedRectangle(cornerRadius: 6))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("相册")
            .accessibilityIdentifier("camera.album")

            Spacer()

            if source == .tether {
                Button {
                    showsMore.toggle()
                } label: {
                    VStack(spacing: 3) {
                        Image(systemName: "slider.horizontal.3").font(.system(size: 16))
                        Text("参数").font(.system(size: 9))
                    }
                    .frame(width: 46, height: 46)
                    .background(Color.white.opacity(0.10))
                    .clipShape(RoundedRectangle(cornerRadius: 6))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("拍摄设置")
                .accessibilityIdentifier("camera.settings")
            }
        }
        .frame(height: 70)
        .overlay(shutterButton, alignment: .center)
        .foregroundColor(.white)
    }

    private var shutterButton: some View {
        Button(action: fire) {
            ZStack {
                Circle()
                    .stroke(Color.white.opacity(0.35), lineWidth: 3)
                    .frame(width: 70, height: 70)
                Circle()
                    .fill(Color.white)
                    .frame(width: 58, height: 58)
                if let countdown {
                    Text("\(countdown)")
                        .font(.title2.weight(.semibold))
                        .foregroundColor(.black)
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("快门")
    }

    private func fire() {
        guard countdown == nil else { return }
        let seconds = CameraPanelTables.modes[mode].seconds
        if seconds == 0 {
            fireCapture()
            return
        }
        countdown = seconds
        tickDown(seconds)
    }

    private func fireCapture() {
        if source == .local {
            captureLocal()
        } else {
            capture()
        }
        status = "正在拍摄…"
    }

    private func tickDown(_ remaining: Int) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
            if remaining <= 1 {
                countdown = nil
                fireCapture()
            } else {
                countdown = remaining - 1
                tickDown(remaining - 1)
            }
        }
    }

    private var moreSettings: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack {
                Text("相机信息").font(.system(size: 11.5, weight: .semibold))
                Spacer()
                Button("收起") { showsMore = false }
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundColor(MobileStyle.accent)
                    .buttonStyle(.plain)
            }
            VStack(alignment: .leading, spacing: 6) {
                row("机型", snapshot.model)
                row("连接", snapshot.simulated ? "演示机身" : "Wi-Fi")
                row("对焦", snapshot.focus)
                settingButton("白平衡", snapshot.whiteBalance) { cycleWhiteBalance() }
                    .accessibilityIdentifier("camera.whiteBalance")
                settingButton("实时取景", snapshot.live ? "开" : "关") {
                    liveView(!snapshot.live)
                    status = "实时取景 · camera.liveView"
                }
                .accessibilityIdentifier("camera.liveToggle")
                row("文件", "RAW + JPEG")
                row("目标", "当前画布")
            }
            .padding(9)
            .background(Color.white.opacity(0.06))
            .clipShape(RoundedRectangle(cornerRadius: 6))

            VStack(alignment: .leading, spacing: 6) {
                Text("重新连接")
                    .font(.system(size: 10))
                    .foregroundColor(.white.opacity(0.48))
                HStack(spacing: 6) {
                    TextField("相机 IP", text: $host)
                        .font(.system(size: 11))
                        .padding(.horizontal, 8)
                        .frame(height: 32)
                        .background(Color.white.opacity(0.08))
                        .clipShape(RoundedRectangle(cornerRadius: 5))
                        .accessibilityIdentifier("camera.host")
                    TextField("端口", text: $port)
                        .font(.system(size: 11))
                        .padding(.horizontal, 8)
                        .frame(width: 88, height: 32)
                        .background(Color.white.opacity(0.08))
                        .clipShape(RoundedRectangle(cornerRadius: 5))
                        .accessibilityIdentifier("camera.port")
                }
                HStack(spacing: 8) {
                    Button {
                        let address = host.trimmingCharacters(in: .whitespaces)
                        guard !address.isEmpty else {
                            status = "请输入相机 IP"
                            return
                        }
                        connect(address, UInt16(port) ?? 15740)
                        status = "连接中 · \(address):\(port)"
                    } label: {
                        Text("连接 Wi-Fi")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(.black)
                            .frame(width: 100, height: 30)
                            .background(Color.white)
                            .clipShape(RoundedRectangle(cornerRadius: 4))
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("camera.connect")
                    Button {
                        open()
                        status = "模拟机身"
                    } label: {
                        Text("演示机身")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(.white)
                            .frame(width: 84, height: 30)
                            .background(Color.white.opacity(0.12))
                            .clipShape(RoundedRectangle(cornerRadius: 4))
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("camera.simulate")
                }
                .foregroundColor(.white)
                if !snapshot.error.isEmpty {
                    Text(snapshot.error)
                        .font(.system(size: 9.5))
                        .foregroundColor(MobileStyle.accentBright)
                        .accessibilityIdentifier("camera.connectError")
                }
            }
            .padding(9)
            .background(Color.white.opacity(0.04))
            .clipShape(RoundedRectangle(cornerRadius: 6))
        }
        .padding(10)
        .background(Color.white.opacity(0.04))
        .clipShape(RoundedRectangle(cornerRadius: 6))
        .foregroundColor(.white)
    }

    private func row(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title).font(.caption).foregroundColor(.white.opacity(0.48))
            Spacer()
            Text(value).font(.caption)
        }
    }

    private func settingButton(_ title: String, _ value: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Text(title).font(.caption).foregroundColor(.white.opacity(0.48))
                Spacer()
                Text(value).font(.caption)
                Text("切换").font(.caption2).foregroundColor(.white.opacity(0.42))
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundColor(.white)
        .accessibilityLabel("\(title) \(value)")
    }

    private var statusLine: some View {
        HStack(spacing: 6) {
            // Until the object fetch lands, a real body has only pressed the
            // shutter; claiming a save would overstate what happened.
            Text(source == .local
                 ? (activeShots == 0 ? "尚未拍摄"
                    : (activeFile.isEmpty ? "已拍摄 \(activeShots) 张" : "已保存 \(activeShots) 张"))
                 : (activeShots == 0 ? "尚未拍摄"
                    : (snapshot.file.isEmpty
                       ? (snapshot.simulated ? "已拍摄 \(activeShots) 张" : "已拍摄 \(activeShots) 张 · 未取回")
                       : "已保存 \(activeShots) 张")))
                .font(.system(size: 9.5))
                .foregroundColor(.white.opacity(0.55))
            Text("·").foregroundColor(.white.opacity(0.3))
            Text(connectionStatus)
                .font(.system(size: 9.5))
                .foregroundColor(statusIsError ? MobileStyle.accentBright : Color.white.opacity(0.55))
                .lineLimit(1)
            Spacer(minLength: 0)
            Text(source == .local ? "本机" : (snapshot.simulated ? "演示" : "\(snapshot.propertyCount) 项"))
                .font(.system(size: 9.5, weight: .medium))
                .foregroundColor(MobileStyle.accentBright)
        }
    }

    /// Shown once the body's object has actually landed on disk. Importing is
    /// explicit: replacing the canvas is the person's choice, not a side
    /// effect of pressing the shutter.
    private var captureResultRow: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 1) {
                Text(activeName.isEmpty ? "capture" : activeName)
                    .font(.caption2.monospacedDigit())
                    .lineLimit(1)
                    .accessibilityIdentifier("camera.captureFile")
                Text(byteText)
                    .font(.caption2)
                    .foregroundColor(.white.opacity(0.5))
            }
            Spacer(minLength: 4)
            Button("导入到画布") {
                status = importFile(activeFile) ? "已导入到画布 · \(activeName)" : "导入失败"
            }
            .font(.system(size: 11, weight: .semibold))
            .foregroundColor(MobileStyle.accentBright)
            .padding(.horizontal, 10)
            .frame(height: 28)
            .background(MobileStyle.accent.opacity(0.16))
            .clipShape(RoundedRectangle(cornerRadius: 4))
            .buttonStyle(.plain)
            .accessibilityIdentifier("camera.import")
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(Color.white.opacity(0.06))
        .clipShape(RoundedRectangle(cornerRadius: 5))
        .foregroundColor(.white)
    }

    private var byteText: String {
        activeBytes >= 1024
            ? String(format: "%.1f KB", Double(activeBytes) / 1024)
            : "\(activeBytes) B"
    }

    /// This connection's captures as one batch entry, mirroring the v3 tether
    /// strip: the page collects them, the batch panel applies the adjustments.
    private var sessionRow: some View {
        HStack(spacing: 8) {
            Image(systemName: "camera").font(.caption2)
            Text("本次拍摄 \(sessionCount) 张").font(.caption).monospacedDigit()
            Spacer(minLength: 4)
            Button("选择", action: batchSession)
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(MobileStyle.accentBright)
                .padding(.horizontal, 10)
                .frame(minHeight: 28)
                .background(MobileStyle.accent.opacity(0.16))
                .clipShape(RoundedRectangle(cornerRadius: 4))
                .buttonStyle(.plain)
                .accessibilityIdentifier("camera.sessionBatch")
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(Color.white.opacity(0.05))
        .clipShape(RoundedRectangle(cornerRadius: 5))
        .foregroundColor(.white.opacity(0.9))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("camera.session")
    }

    private var connectionStatus: String {
        if source == .local {
            if !local.error.isEmpty { return local.error }
            if !local.available { return "本机相机不可用" }
            if !status.isEmpty { return status }
            return local.running ? "本机相机运行中" : "本机相机未启动"
        }
        if !snapshot.error.isEmpty { return snapshot.error }
        if snapshot.pending { return "正在连接 Wi-Fi 相机…" }
        if !status.isEmpty { return status }
        if snapshot.connected {
            return "相机已连接 · \(snapshot.simulated ? "模拟机身" : "Wi-Fi 机身")"
        }
        return "相机待连接"
    }

    private var statusIsError: Bool {
        source == .local ? !local.error.isEmpty : !snapshot.error.isEmpty
    }

    private func valueText(_ index: Int) -> String {
        switch index {
        case 0: return snapshot.shutter
        case 1: return snapshot.aperture
        case 2: return "ISO " + snapshot.iso
        default: return snapshot.ev + " EV"
        }
    }

}

/// Minimal JSON string for the hosts' `camera.open` request. The address comes
/// from a text field, so quotes and backslashes must not break the params.
func cameraJSONString(_ value: String) -> String {
    var out = "\""
    for scalar in value.unicodeScalars {
        switch scalar {
        case "\"": out += "\\\""
        case "\\": out += "\\\\"
        case "\n": out += "\\n"
        case "\r": out += "\\r"
        case "\t": out += "\\t"
        default: out += String(scalar)
        }
    }
    return out + "\""
}
