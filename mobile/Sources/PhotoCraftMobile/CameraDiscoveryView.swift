import SwiftUI

/// Camera preparation: find a body, enter its manual address, use the device
/// camera, or resume an existing session. Connecting goes straight to the
/// monitor; there is no status dashboard in between.
struct CameraDiscoveryView: View {
    var close: () -> Void
    var connect: (String, UInt16) -> Void
    var useLocal: () -> Void
    var simulate: () -> Void
    var resume: (() -> Void)? = nil
    var connectedName: String = ""
    var error: String = ""
    var openLibrary: (() -> Void)? = nil
    var openProjects: (() -> Void)? = nil

    @State private var filter = 0
    @State private var showsManual = false
    @State private var host = ""
    @State private var port = "15740"
    @State private var note = ""

    var body: some View {
        GeometryReader { geo in
            if geo.size.width >= 760, openLibrary != nil || openProjects != nil {
                HStack(spacing: 0) {
                    rootRail
                    VStack(spacing: 0) {
                        header
                        discoveryList
                    }
                }
            } else {
                VStack(spacing: 0) {
                    header
                    discoveryList
                    if openLibrary != nil || openProjects != nil {
                        rootTabs
                    }
                }
            }
        }
        .background(MobileStyle.warm)
        .accessibilityIdentifier("camera.discovery")
    }

    private var discoveryList: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 12) {
                Text("查找可连接的相机")
                    .font(.system(size: 24, weight: .bold))
                    .foregroundColor(MobileStyle.ink)
                Text("选择 Wi-Fi 或本机相机，连接后直接进入监看。")
                    .font(.system(size: 12))
                    .foregroundColor(MobileStyle.muted)
                filterRow
                if !connectedName.isEmpty, let resume {
                    connectedCard(resume)
                }
                if filter != 2 {
                    wifiCard
                    if showsManual { manualForm }
                }
                if filter != 1 {
                    localCard
                }
                help
                Button {
                    simulate()
                } label: {
                    Text("使用演示机身（不连接真实相机）")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(MobileStyle.accent)
                        .frame(maxWidth: .infinity, minHeight: 36)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("camera.simulate")
                if !error.isEmpty {
                    Text(error)
                        .font(.system(size: 11))
                        .foregroundColor(.red)
                        .accessibilityIdentifier("camera.connectError")
                }
            }
            .padding(.horizontal, MobileStyle.pageInset)
            .padding(.top, 4)
            .padding(.bottom, 24)
            .frame(maxWidth: 760, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .center)
        }
    }

    private var rootRail: some View {
        VStack(spacing: 4) {
            rootRailItem("图库", symbol: "photo", active: false) { openLibrary?() }
            rootRailItem("相机", symbol: "camera", active: true) {}
            rootRailItem("项目", symbol: "rectangle.stack", active: false) { openProjects?() }
            Spacer(minLength: 0)
        }
        .frame(width: 76)
        .padding(.top, 10)
        .background(MobileStyle.warm)
        .overlay(
            Rectangle().fill(MobileStyle.hairline).frame(width: 1),
            alignment: .trailing
        )
    }

    private func rootRailItem(_ title: String, symbol: String, active: Bool,
                              action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: symbol).font(.system(size: 21))
                Text(title)
                    .font(.system(size: 10.5, weight: active ? .semibold : .regular))
            }
            .frame(width: 62, height: 56)
            .foregroundColor(active ? MobileStyle.accent : MobileStyle.muted)
            .background(
                RoundedRectangle(cornerRadius: 6)
                    .fill(active ? MobileStyle.card : Color.clear)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 6)
                    .stroke(active ? MobileStyle.hairline : Color.clear, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("camera.rail." + (title == "图库" ? "library" : title == "相机" ? "camera" : "projects"))
        .accessibilityValue(active ? "Selected" : "")
    }

    private var rootTabs: some View {
        HStack(spacing: 0) {
            rootTab("图库", symbol: "photo", active: false) { openLibrary?() }
            rootTab("相机", symbol: "camera", active: true) {}
            rootTab("项目", symbol: "rectangle.stack", active: false) { openProjects?() }
        }
        .padding(.top, 4)
        .background(MobileStyle.warm)
        .overlay(
            Rectangle().fill(MobileStyle.hairline).frame(height: 1),
            alignment: .top
        )
    }

    private func rootTab(_ title: String, symbol: String, active: Bool,
                         action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 3) {
                Image(systemName: symbol).font(.system(size: 21))
                Text(title)
                    .font(.system(size: 10.5, weight: active ? .semibold : .regular))
            }
            .frame(maxWidth: .infinity, minHeight: 54)
            .foregroundColor(active ? MobileStyle.accent : MobileStyle.muted)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("camera.tab." + (title == "图库" ? "library" : title == "相机" ? "camera" : "projects"))
        .accessibilityValue(active ? "Selected" : "")
    }

    private var header: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text("相机")
                    .font(.system(size: 26, weight: .bold))
                    .foregroundColor(MobileStyle.ink)
                Text("发现 · 连接 · 监看")
                    .font(.system(size: 11.5))
                    .foregroundColor(MobileStyle.muted)
            }
            Spacer(minLength: 0)
            Button(action: close) {
                Image(systemName: "xmark")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(MobileStyle.ink)
                    .frame(width: 36, height: 36)
                    .overlay(
                        RoundedRectangle(cornerRadius: MobileStyle.controlRadius)
                            .stroke(MobileStyle.hairline, lineWidth: 1)
                    )
            }
            .buttonStyle(.plain)
            .accessibilityLabel("关闭相机")
        }
        .padding(.horizontal, MobileStyle.pageInset)
        .padding(.top, 8)
        .padding(.bottom, 6)
        .frame(maxWidth: 760, alignment: .leading)
        .frame(maxWidth: .infinity, alignment: .center)
    }

    private var filterRow: some View {
        HStack(spacing: 6) {
            filterButton("全部", 0)
            filterButton("Wi-Fi", 1)
            filterButton("本机", 2)
            Spacer(minLength: 0)
        }
        .padding(.top, 2)
    }

    private func filterButton(_ title: String, _ value: Int) -> some View {
        Button {
            filter = value
            if value == 2 { showsManual = false }
        } label: {
            Text(title)
                .font(.system(size: 11.5, weight: filter == value ? .semibold : .regular))
                .foregroundColor(filter == value ? .white : MobileStyle.ink)
                .padding(.horizontal, 12)
                .frame(height: 30)
                .background(filter == value ? MobileStyle.ink : MobileStyle.card)
                .overlay(
                    RoundedRectangle(cornerRadius: 5)
                        .stroke(filter == value ? Color.clear : MobileStyle.hairline, lineWidth: 1)
                )
                .clipShape(RoundedRectangle(cornerRadius: 5))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityValue(filter == value ? "Selected" : "")
    }

    private func connectedCard(_ resume: @escaping () -> Void) -> some View {
        HStack(spacing: 10) {
            Circle()
                .fill(Color.green)
                .frame(width: 7, height: 7)
            VStack(alignment: .leading, spacing: 2) {
                Text("已连接 · \(connectedName)")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(MobileStyle.ink)
                    .lineLimit(1)
                Text("连接保持中，可以继续监看或查找其他设备。")
                    .font(.system(size: 11))
                    .foregroundColor(MobileStyle.muted)
            }
            Spacer(minLength: 0)
            Button("继续监看", action: resume)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundColor(MobileStyle.accent)
                .padding(.horizontal, 10)
                .frame(height: 30)
                .background(MobileStyle.accentSoft)
                .clipShape(RoundedRectangle(cornerRadius: 5))
                .buttonStyle(.plain)
                .accessibilityIdentifier("camera.resume")
        }
        .padding(10)
        .background(MobileStyle.card)
        .overlay(
            RoundedRectangle(cornerRadius: MobileStyle.cornerRadius)
                .stroke(MobileStyle.hairline, lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: MobileStyle.cornerRadius))
    }

    private var wifiCard: some View {
        Button {
            showsManual.toggle()
        } label: {
            HStack(spacing: 11) {
                ZStack {
                    RoundedRectangle(cornerRadius: 8)
                        .fill(MobileStyle.accentSoft)
                    Image(systemName: "antenna.radiowaves.left.and.right")
                        .font(.system(size: 16, weight: .medium))
                        .foregroundColor(MobileStyle.accent)
                }
                .frame(width: 38, height: 38)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Wi-Fi 相机")
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundColor(MobileStyle.ink)
                    Text(addressText)
                        .font(.system(size: 11))
                        .foregroundColor(MobileStyle.muted)
                        .lineLimit(1)
                    Text("相机需开启远程控制并连接到同一网络")
                        .font(.system(size: 10.5))
                        .foregroundColor(MobileStyle.muted)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
                Text(showsManual ? "收起" : "连接")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 12)
                    .frame(height: 30)
                    .background(MobileStyle.accent)
                    .clipShape(RoundedRectangle(cornerRadius: 5))
            }
            .padding(10)
            .background(MobileStyle.card)
            .overlay(
                RoundedRectangle(cornerRadius: MobileStyle.cornerRadius)
                    .stroke(MobileStyle.hairline, lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: MobileStyle.cornerRadius))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("camera.discovery.wifi")
    }

    private var addressText: String {
        let address = host.trimmingCharacters(in: .whitespaces)
        return address.isEmpty ? "手动地址 · 未填写" : "手动地址 · \(address):\(port)"
    }

    private var manualForm: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text("相机地址")
                .font(.system(size: 10.5))
                .foregroundColor(MobileStyle.muted)
            HStack(spacing: 6) {
                TextField("192.168.5.42", text: $host)
                    .font(.system(size: 12))
                    .foregroundColor(MobileStyle.ink)
                    .padding(.horizontal, 9)
                    .frame(height: 36)
                    .background(MobileStyle.warm)
                    .clipShape(RoundedRectangle(cornerRadius: 5))
                    .accessibilityIdentifier("camera.host")
                TextField("端口", text: $port)
                    .font(.system(size: 12))
                    .foregroundColor(MobileStyle.ink)
                    .padding(.horizontal, 9)
                    .frame(width: 88, height: 36)
                    .background(MobileStyle.warm)
                    .clipShape(RoundedRectangle(cornerRadius: 5))
                    .accessibilityIdentifier("camera.port")
            }
            HStack(spacing: 8) {
                Button {
                    let address = host.trimmingCharacters(in: .whitespaces)
                    guard !address.isEmpty else {
                        note = "请输入相机 IP"
                        return
                    }
                    let value = UInt16(port) ?? 15740
                    note = ""
                    connect(address, value)
                } label: {
                    Text("连接")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 36)
                        .background(MobileStyle.accent)
                        .clipShape(RoundedRectangle(cornerRadius: 5))
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("camera.connect")
                Button {
                    showsManual = false
                    note = ""
                } label: {
                    Text("取消")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(MobileStyle.ink)
                        .frame(width: 62, height: 36)
                        .background(MobileStyle.card)
                        .overlay(
                            RoundedRectangle(cornerRadius: 5)
                                .stroke(MobileStyle.hairline, lineWidth: 1)
                        )
                        .clipShape(RoundedRectangle(cornerRadius: 5))
                }
                .buttonStyle(.plain)
            }
            if !note.isEmpty {
                Text(note)
                    .font(.system(size: 10.5))
                    .foregroundColor(.red)
            }
        }
        .padding(10)
        .background(MobileStyle.card)
        .overlay(
            RoundedRectangle(cornerRadius: MobileStyle.cornerRadius)
                .stroke(MobileStyle.hairline, lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: MobileStyle.cornerRadius))
    }

    private var localCard: some View {
        Button(action: useLocal) {
            HStack(spacing: 11) {
                ZStack {
                    RoundedRectangle(cornerRadius: 8)
                        .fill(MobileStyle.accentSoft)
                    Image(systemName: "camera")
                        .font(.system(size: 16, weight: .medium))
                        .foregroundColor(MobileStyle.accent)
                }
                .frame(width: 38, height: 38)
                VStack(alignment: .leading, spacing: 2) {
                    Text("本机相机")
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundColor(MobileStyle.ink)
                    Text("设备摄像头 · 照片 / 3 秒 / 10 秒")
                        .font(.system(size: 11))
                        .foregroundColor(MobileStyle.muted)
                }
                Spacer(minLength: 0)
                Text("打开")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundColor(MobileStyle.accent)
                    .padding(.horizontal, 12)
                    .frame(height: 30)
                    .background(MobileStyle.accentSoft)
                    .clipShape(RoundedRectangle(cornerRadius: 5))
            }
            .padding(10)
            .background(MobileStyle.card)
            .overlay(
                RoundedRectangle(cornerRadius: MobileStyle.cornerRadius)
                    .stroke(MobileStyle.hairline, lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: MobileStyle.cornerRadius))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("camera.discovery.local")
    }

    private var help: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("没有找到相机？")
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(MobileStyle.ink)
            Text("Wi-Fi：先连接相机热点或同一局域网，再填写机身显示的地址。本机：允许相机权限后使用。")
                .font(.system(size: 11))
                .foregroundColor(MobileStyle.muted)
                .lineSpacing(2)
        }
        .padding(.top, 4)
    }
}
