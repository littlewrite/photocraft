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

    @State private var selected = 2
    @State private var showsGrid = true
    @State private var mode = 0
    @State private var countdown: Int?
    /// The host owns the message binding so an asynchronous import (the photo
    /// picker) can report back into the same line a command writes.
    @Binding private var status: String
    @State private var showsMore = false
    @State private var focusPoint = CGPoint(x: 0.5, y: 0.5)
    @State private var host = ""
    @State private var port = "15740"
    @State private var polling = false
    @State private var liveFrameData: Data?


    public init(snapshot: CameraSnapshot,
                status: Binding<String>,
                close: @escaping () -> Void,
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
                poll: @escaping () -> Void) {
        self.snapshot = snapshot
        self._status = status
        self.close = close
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
    }

    public var body: some View {
        GeometryReader { geo in
            let compact = geo.size.height < 720
            let landscape = geo.size.width > geo.size.height
            VStack(spacing: 0) {
                topBar
                if landscape {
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
    }

    /// Wi-Fi commands are queued to the camera worker; their results arrive as
    /// events. Polling from the page keeps both hosts on one path and never
    /// touches the worker from a view body.
    private func pollTick() {
        guard polling else { return }
        poll()
        // Ask unconditionally: the engine returns nil until a frame exists,
        // and the timer closure must not depend on a snapshot captured when
        // the loop started. The host decides when to request a stream.
        if let data = liveFrame(), data != liveFrameData {
            liveFrameData = data
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
            pollTick()
        }
    }

    private func portraitBody(size: CGSize, compact: Bool) -> some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(spacing: compact ? 10 : 14) {
                preview(width: min(size.width - 28, compact ? 310 : 560),
                        height: min((size.width - 28) * previewRatio, compact ? 232 : 420))
                // Settings open directly under the preview. Keeping
                // them below the shutter pushed the white-balance row
                // off a phone screen and made it unreachable (P-106).
                if showsMore { moreSettings }
                parameterChips
                dial(size: compact ? 146 : 174)
                modeRow
                shutterRow
                statusLine
                if !snapshot.file.isEmpty { captureResultRow }
            }
            .padding(.horizontal, 14)
            .padding(.top, 6)
            .padding(.bottom, 16)
            .frame(maxWidth: 640)
            .frame(maxWidth: .infinity)
        }
    }

    /// A landscape phone has only ~330 points below the top bar. The preview
    /// sits on the left and the controls scroll on the right; the shutter is
    /// pinned so it never moves off the screen while a setting is adjusted.
    private func landscapeBody(size: CGSize, compact: Bool) -> some View {
        let sideWidth = min(max(size.width * 0.36, 260), 320)
        let previewWidth = max(200, size.width - sideWidth - 44)
        let previewHeight = max(150, min(previewWidth * previewRatio, size.height - 112))
        return HStack(alignment: .top, spacing: 12) {
            VStack(spacing: 8) {
                preview(width: previewWidth, height: previewHeight)
                statusLine
                if !snapshot.file.isEmpty { captureResultRow }
                Spacer(minLength: 0)
            }
            .padding(.leading, 14)
            .padding(.vertical, 6)

            VStack(spacing: 8) {
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(spacing: 8) {
                        parameterChips
                        dial(size: compact ? 140 : 174)
                        modeRow
                        if showsMore { moreSettings }
                    }
                    .padding(.bottom, 2)
                }
                // The shutter's 74-point circle overhangs the 52-point side
                // buttons; reserve that height so it cannot cover the scroll.
                shutterRow.frame(height: 74)
            }
            .frame(width: sideWidth)
            .padding(.trailing, 14)
            .padding(.vertical, 6)
        }
    }

    private var topBar: some View {
        HStack(spacing: 9) {
            Button(action: close) {
                Text("×")
                    .font(.system(size: 20, weight: .semibold))
                    .frame(width: 38, height: 38)
                    .background(Color.white.opacity(0.13))
                    .clipShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("关闭相机")

            HStack(spacing: 7) {
                Circle()
                    .fill(snapshot.connected ? Color.green : Color.white.opacity(0.35))
                    .frame(width: 7, height: 7)
                Text(snapshot.model.isEmpty ? "相机" : snapshot.model)
                    .font(.footnote.weight(.semibold))
                    .lineLimit(1)
                Text(snapshot.simulated ? "模拟" : "Wi-Fi")
                    .font(.caption2)
                    .foregroundColor(.white.opacity(0.55))
            }
            .padding(.horizontal, 11)
            .frame(height: 36)
            .background(Color.white.opacity(0.12))
            .clipShape(Capsule())

            Spacer(minLength: 4)

            Button {
                let current = snapshot.values["aspect"] ?? (2.0 / 3.0)
                let next = (((current * 3).rounded() + 1).truncatingRemainder(dividingBy: 4)) / 3
                set("aspect", next)
                status = "画幅 · camera.set"
            } label: {
                Text(aspectLabel)
                    .font(.footnote.weight(.semibold))
                    .padding(.horizontal, 11)
                    .frame(height: 36)
                    .background(Color.white.opacity(0.12))
                    .clipShape(Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("画幅")
            .accessibilityValue(aspectLabel)

            Button {
                showsMore.toggle()
            } label: {
                Text("•••")
                    .font(.footnote.weight(.bold))
                    .frame(width: 38, height: 38)
                    .background(Color.white.opacity(0.12))
                    .clipShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("拍摄菜单")
            .accessibilityIdentifier("camera.menu")
        }
        .foregroundColor(.white)
        .padding(.horizontal, 12)
        .padding(.top, 6)
        .padding(.bottom, 4)
        .frame(maxWidth: 640)
        .frame(maxWidth: .infinity)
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
            if let liveFrameData {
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

            if showsGrid {
                Path { path in
                    for part in [1.0 / 3.0, 2.0 / 3.0] {
                        path.move(to: CGPoint(x: width * part, y: 0))
                        path.addLine(to: CGPoint(x: width * part, y: height))
                        path.move(to: CGPoint(x: 0, y: height * part))
                        path.addLine(to: CGPoint(x: width, y: height * part))
                    }
                }
                .stroke(Color.white.opacity(0.20), lineWidth: 0.5)
            }

            focusReticle(width: width, height: height)

            VStack {
                HStack(alignment: .top, spacing: 7) {
                    HStack(spacing: 5) {
                        Circle()
                            .fill(snapshot.live ? Color.green : Color.white.opacity(0.35))
                            .frame(width: 6, height: 6)
                        Text("LIVE")
                            .font(.caption2.weight(.bold))
                            .foregroundColor(snapshot.live ? .white : .white.opacity(0.5))
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Color.black.opacity(0.55))
                    .clipShape(Capsule())

                    Text(snapshot.exposureText)
                        .font(.caption2.monospacedDigit())
                        .lineLimit(1)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Color.black.opacity(0.55))
                        .clipShape(Capsule())
                    Spacer(minLength: 0)
                }
                Spacer()
                HStack {
                    Text("轻点画面设置对焦点")
                        .font(.caption2)
                        .foregroundColor(.white.opacity(0.58))
                    Spacer()
                    Text("AF")
                        .font(.caption2.weight(.semibold))
                        .foregroundColor(.white.opacity(0.75))
                }
            }
            .padding(10)
        }
        .frame(width: width, height: height)
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(Color.white.opacity(0.12), lineWidth: 0.5)
        )
        .contentShape(RoundedRectangle(cornerRadius: 12))
        .gesture(
            DragGesture(minimumDistance: 0)
                .onEnded { value in
                    focusPoint = CGPoint(
                        x: min(0.92, max(0.08, value.location.x / max(width, 1))),
                        y: min(0.92, max(0.08, value.location.y / max(height, 1)))
                    )
                    focus()
                    status = "对焦 · camera.focus"
                }
        )
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("camera.preview")
        .accessibilityValue(aspectLabel)
    }

    private func focusReticle(width: CGFloat, height: CGFloat) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: 3)
                .stroke(Color.white.opacity(0.92), lineWidth: 1.5)
                .frame(width: 42, height: 42)
            Rectangle()
                .fill(Color.white.opacity(0.65))
                .frame(width: 8, height: 1)
            Rectangle()
                .fill(Color.white.opacity(0.65))
                .frame(width: 1, height: 8)
        }
        .position(x: focusPoint.x * width, y: focusPoint.y * height)
        .allowsHitTesting(false)
    }

    private var parameterChips: some View {
        HStack(spacing: 6) {
            ForEach(0..<4, id: \.self) { index in
                Button {
                    selected = index
                } label: {
                    VStack(spacing: 1) {
                        Text(CameraPanelTables.titles[index])
                            .font(.caption2)
                            .foregroundColor(.white.opacity(0.52))
                        Text(chipValueText(index))
                            .font(.caption.monospacedDigit())
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 34)
                    .background(index == selected ? Color(red: 0.93, green: 0.07, blue: 0.34).opacity(0.28)
                                                  : Color.white.opacity(0.08))
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                }
                .buttonStyle(.plain)
            }
        }
        .foregroundColor(.white)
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
                              ? Color(red: 0.93, green: 0.07, blue: 0.34)
                              : Color.white.opacity(0.28))
                        .frame(width: max(2, size * 0.016), height: stroke * 0.72)
                        .rotationEffect(.degrees(degrees))
                        .offset(x: radius * CGFloat(sin(radians)),
                                y: -radius * CGFloat(cos(radians)))
                }
            }

            VStack(spacing: 2) {
                Text(CameraPanelTables.titles[selected])
                    .font(.caption2)
                    .foregroundColor(.white.opacity(0.52))
                Text(valueText(selected))
                    .font(.title3.monospacedDigit())
                Text("转动圆环调节")
                    .font(.caption2)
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
                        .font(.caption.weight(mode == index ? .semibold : .regular))
                        .foregroundColor(mode == index ? .black : .white.opacity(0.67))
                        .padding(.horizontal, 15)
                        .frame(height: 28)
                        .background(mode == index ? Color.white : Color.white.opacity(0.10))
                        .clipShape(Capsule())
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
                    Text("▣").font(.title3)
                    Text(snapshot.shots == 0 ? "相册" : "\(snapshot.shots) 张")
                        .font(.caption2)
                }
                .frame(width: 52, height: 52)
                .background(Color.white.opacity(0.10))
                .clipShape(RoundedRectangle(cornerRadius: 11))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("相册")
            .accessibilityIdentifier("camera.album")

            Spacer()

            Button {
                showsMore.toggle()
            } label: {
                VStack(spacing: 3) {
                    Text("⚙").font(.title3)
                    Text("设置").font(.caption2)
                }
                .frame(width: 52, height: 52)
                .background(Color.white.opacity(0.10))
                .clipShape(RoundedRectangle(cornerRadius: 11))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("拍摄设置")
            .accessibilityIdentifier("camera.settings")
        }
        .overlay(shutterButton, alignment: .center)
        .foregroundColor(.white)
    }

    private var shutterButton: some View {
        Button(action: fire) {
            ZStack {
                Circle()
                    .stroke(Color.white.opacity(0.35), lineWidth: 3)
                    .frame(width: 74, height: 74)
                Circle()
                    .fill(Color.white)
                    .frame(width: 61, height: 61)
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
            capture()
            status = "正在拍摄…"
            return
        }
        countdown = seconds
        tickDown(seconds)
    }

    private func tickDown(_ remaining: Int) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
            if remaining <= 1 {
                countdown = nil
                capture()
                status = "正在拍摄…"
            } else {
                countdown = remaining - 1
                tickDown(remaining - 1)
            }
        }
    }

    private var moreSettings: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack {
                Text("相机设置").font(.footnote.weight(.semibold))
                Spacer()
                Button("收起") { showsMore = false }
                    .font(.caption)
                    .buttonStyle(.plain)
            }
            VStack(alignment: .leading, spacing: 6) {
                Text("Wi-Fi 连接").font(.caption).foregroundColor(.white.opacity(0.48))
                HStack(spacing: 6) {
                    TextField("相机 IP", text: $host)
                        .padding(.horizontal, 8)
                        .frame(height: 34)
                        .background(Color.white.opacity(0.10))
                        .clipShape(RoundedRectangle(cornerRadius: 7))
                        .accessibilityIdentifier("camera.host")
                    TextField("端口", text: $port)
                        .padding(.horizontal, 8)
                        .frame(width: 74, height: 34)
                        .background(Color.white.opacity(0.10))
                        .clipShape(RoundedRectangle(cornerRadius: 7))
                        .accessibilityIdentifier("camera.port")
                }
                HStack(spacing: 10) {
                    Button("连接 Wi-Fi") {
                        let address = host.trimmingCharacters(in: .whitespaces)
                        guard !address.isEmpty else {
                            status = "请输入相机 IP"
                            return
                        }
                        connect(address, UInt16(port) ?? 15740)
                        status = "连接中 · \(address):\(port)"
                    }
                    .accessibilityIdentifier("camera.connect")
                    Button("恢复模拟") {
                        open()
                        status = "模拟机身"
                    }
                    .accessibilityIdentifier("camera.simulate")
                }
                .font(.caption.weight(.semibold))
                if !snapshot.error.isEmpty {
                    Text(snapshot.error)
                        .font(.caption2)
                        .foregroundColor(.orange)
                        .accessibilityIdentifier("camera.connectError")
                }
            }
            .padding(9)
            .background(Color.white.opacity(0.06))
            .clipShape(RoundedRectangle(cornerRadius: 9))
            row("对焦", "轻点预览 · \(snapshot.focus)")
            settingButton("白平衡", snapshot.whiteBalance) {
                let count = 6.0
                let current = snapshot.values["wb"] ?? 0
                let next = (current * (count - 1)).rounded()
                let value = (next + 1).truncatingRemainder(dividingBy: count) / (count - 1)
                set("wb", value)
                status = "白平衡 · camera.set"
            }
            .accessibilityIdentifier("camera.whiteBalance")
            settingButton("实时取景", snapshot.live ? "开" : "关") {
                liveView(!snapshot.live)
                status = "实时取景 · camera.liveView"
            }
            .accessibilityIdentifier("camera.liveToggle")
            row("文件", "RAW + JPEG")
            row("目标", "当前画布")
        }
        .padding(11)
        .background(Color.white.opacity(0.07))
        .clipShape(RoundedRectangle(cornerRadius: 10))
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
            Text(snapshot.shots == 0 ? "尚未拍摄"
                 : (snapshot.file.isEmpty
                    ? (snapshot.simulated ? "已拍摄 \(snapshot.shots) 张" : "已拍摄 \(snapshot.shots) 张 · 未取回")
                    : "已保存 \(snapshot.shots) 张"))
                .font(.caption2)
                .foregroundColor(.white.opacity(0.55))
            Text("·").foregroundColor(.white.opacity(0.3))
            Text(connectionStatus)
                .font(.caption2)
                .foregroundColor(snapshot.error.isEmpty ? Color.white.opacity(0.55) : Color.orange)
                .lineLimit(1)
            Spacer(minLength: 0)
            Text(snapshot.simulated ? "模拟" : "\(snapshot.propertyCount) 项")
                .font(.caption2)
                .foregroundColor(Color(red: 0.93, green: 0.07, blue: 0.34))
        }
    }

    /// Shown once the body's object has actually landed on disk. Importing is
    /// explicit: replacing the canvas is the person's choice, not a side
    /// effect of pressing the shutter.
    private var captureResultRow: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 1) {
                Text(snapshot.name.isEmpty ? "capture" : snapshot.name)
                    .font(.caption2.monospacedDigit())
                    .lineLimit(1)
                    .accessibilityIdentifier("camera.captureFile")
                Text(byteText)
                    .font(.caption2)
                    .foregroundColor(.white.opacity(0.5))
            }
            Spacer(minLength: 4)
            Button("导入到画布") {
                status = importFile(snapshot.file) ? "已导入到画布 · \(snapshot.name)" : "导入失败"
            }
            .font(.caption.weight(.semibold))
            .padding(.horizontal, 10)
            .frame(height: 30)
            .background(Color.white.opacity(0.14))
            .clipShape(Capsule())
            .buttonStyle(.plain)
            .accessibilityIdentifier("camera.import")
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(Color.white.opacity(0.07))
        .clipShape(RoundedRectangle(cornerRadius: 9))
        .foregroundColor(.white)
    }

    private var byteText: String {
        snapshot.bytes >= 1024
            ? String(format: "%.1f KB", Double(snapshot.bytes) / 1024)
            : "\(snapshot.bytes) B"
    }

    private var connectionStatus: String {
        if !snapshot.error.isEmpty { return snapshot.error }
        if snapshot.pending { return "正在连接 Wi-Fi 相机…" }
        if !status.isEmpty { return status }
        if snapshot.connected {
            return "相机已连接 · \(snapshot.simulated ? "模拟机身" : "Wi-Fi 机身")"
        }
        return "相机待连接"
    }

    private func valueText(_ index: Int) -> String {
        switch index {
        case 0: return snapshot.shutter
        case 1: return snapshot.aperture
        case 2: return "ISO " + snapshot.iso
        default: return snapshot.ev + " EV"
        }
    }

    /// Parameter chips already carry the label, so repeating ISO/EV there
    /// would read as "ISO ISO 1600" in the accessibility tree.
    private func chipValueText(_ index: Int) -> String {
        switch index {
        case 0: return snapshot.shutter
        case 1: return snapshot.aperture
        case 2: return snapshot.iso
        default: return snapshot.ev
        }
    }

    private func normalized(_ index: Int) -> Double {
        let field = CameraPanelTables.fields[index]
        let raw = snapshot.values[field] ?? 0.5
        if field == "ev" {
            return min(1, max(0, (raw + 3) / 6))
        }
        return min(1, max(0, raw))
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
