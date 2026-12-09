import SwiftUI
#if os(iOS)
import UIKit
#endif

struct MobileHome: View {
    @ObservedObject var library: MobileLibrary
    var hasSession: Bool
    var resume: () -> Void
    var importPhotos: () -> Void
    var openPhoto: (String) -> Void
    var batch: () -> Void
    var camera: () -> Void
    var openProject: () -> Void
    var newProject: () -> Void
    @Binding var showsProjects: Bool

    var body: some View {
        GeometryReader { geo in
            if geo.size.width >= 760 {
                HStack(spacing: 0) {
                    rail
                    VStack(spacing: 0) {
                        header
                        if showsProjects { projectList }
                        else { photoLibrary }
                        if library.selecting && !showsProjects { selectionBar }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                }
            } else {
                VStack(spacing: 0) {
                    header
                    if showsProjects { projectList }
                    else { photoLibrary }
                    if library.selecting && !showsProjects { selectionBar }
                    navigation
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(MobileStyle.warm)
    }

    /// Wide windows use the same three destinations as the phone tab, as a
    /// sidebar. Tasks still replace the whole window, so the rail never sits
    /// beside a tool panel.
    private var rail: some View {
        VStack(spacing: 4) {
            railItem("图库", symbol: "photo", selected: !showsProjects) {
                showsProjects = false
            }
            railItem("相机", symbol: "camera", selected: false, action: camera)
            railItem("项目", symbol: "rectangle.stack", selected: showsProjects) {
                showsProjects = true
            }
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

    private func railItem(_ title: String, symbol: String, selected: Bool,
                          action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: symbol)
                    .font(.system(size: 21))
                Text(title)
                    .font(.system(size: 10.5, weight: selected ? .semibold : .regular))
            }
            .frame(width: 62, height: 56)
            .foregroundColor(selected ? MobileStyle.accent : MobileStyle.muted)
            .background(
                RoundedRectangle(cornerRadius: 6)
                    .fill(selected ? MobileStyle.card : Color.clear)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 6)
                    .stroke(selected ? MobileStyle.hairline : Color.clear, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("navigation." + (title == "图库" ? "library" : title == "相机" ? "camera" : "projects"))
        .accessibilityValue(selected ? "Selected" : "")
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .center, spacing: 7) {
                    Text(showsProjects ? "项目" : "图库")
                        .font(.system(size: 26, weight: .bold))
                        .foregroundColor(MobileStyle.ink)
                    Text("\(showsProjects ? library.projects.count : library.photos.count)")
                        .font(.system(size: 12))
                        .foregroundColor(MobileStyle.muted)
                        .monospacedDigit()
                }
                Text(showsProjects ? "可继续编辑的项目文件" : "照片，随时开始编辑")
                    .font(.system(size: 11.5))
                    .foregroundColor(MobileStyle.muted)
            }
            Spacer(minLength: 0)
            if !showsProjects && !library.photos.isEmpty {
                Button(library.selecting ? "取消" : "选择") {
                    if library.selecting { library.endSelection() }
                    else { library.selecting = true }
                }
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(library.selecting ? MobileStyle.accent : MobileStyle.ink)
                .padding(.horizontal, 11)
                .frame(height: 30)
                .overlay(
                    RoundedRectangle(cornerRadius: MobileStyle.controlRadius)
                        .stroke(MobileStyle.hairline, lineWidth: 1)
                )
                .buttonStyle(.plain)
                .accessibilityIdentifier("library.select")
                .disabled(library.importing)
            }
        }
        .padding(.horizontal, MobileStyle.pageInset)
        .padding(.top, 8)
        .padding(.bottom, 8)
    }

    private var photoLibrary: some View {
        GeometryReader { geo in
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 0) {
                    importRow
                    if hasSession { resumeRow }
                    if !library.error.isEmpty {
                        Text(library.error)
                            .font(.system(size: 11))
                            .foregroundColor(.red)
                            .padding(.horizontal, MobileStyle.pageInset)
                            .padding(.top, 8)
                    }
                    if library.photos.isEmpty {
                        emptyLibrary
                    } else {
                        HStack(alignment: .center) {
                            Text("最近")
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundColor(MobileStyle.ink)
                            Spacer(minLength: 0)
                            Text("\(library.photos.count) 张")
                                .font(.system(size: 11))
                                .foregroundColor(MobileStyle.muted)
                        }
                        .padding(.horizontal, MobileStyle.pageInset)
                        .padding(.top, 16)
                        .padding(.bottom, 8)
                        LazyVGrid(columns: gridColumns(for: geo.size.width), spacing: 4) {
                            ForEach(library.photos) { photo in
                                LibraryPhotoTile(photo: photo, selecting: library.selecting,
                                                 selected: library.selected.contains(photo.path)) {
                                    if library.selecting { library.toggle(photo.path) }
                                    else { openPhoto(photo.path) }
                                }
                            }
                        }
                        .padding(.horizontal, MobileStyle.pageInset)
                        .padding(.bottom, 16)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private func gridColumns(for width: CGFloat) -> [GridItem] {
        let usable = max(0, width - MobileStyle.pageInset * 2)
        let target = width >= 700 ? 4 : 3
        let count = max(2, min(target, Int((usable + 4) / 108)))
        return Array(repeating: GridItem(.flexible(), spacing: 4), count: count)
    }

    private var importRow: some View {
        Button(action: importPhotos) {
            HStack(spacing: 11) {
                ZStack {
                    RoundedRectangle(cornerRadius: 8)
                        .fill(MobileStyle.accent)
                    Image(systemName: "plus")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(.white)
                }
                .frame(width: 36, height: 36)
                VStack(alignment: .leading, spacing: 2) {
                    Text(library.importing ? "正在导入…" : "导入照片或项目")
                        .font(.system(size: 14.5, weight: .semibold))
                        .foregroundColor(MobileStyle.ink)
                    Text("照片 · .pcraft · PSD · 相册")
                        .font(.system(size: 11))
                        .foregroundColor(MobileStyle.muted)
                }
                Spacer(minLength: 0)
                Text("\(library.photos.count) 张")
                    .font(.system(size: 11))
                    .foregroundColor(MobileStyle.muted)
                    .monospacedDigit()
            }
            .padding(.horizontal, 13)
            .frame(maxWidth: .infinity, minHeight: 58, alignment: .leading)
            .background(MobileStyle.card)
            .overlay(
                RoundedRectangle(cornerRadius: MobileStyle.cornerRadius)
                    .stroke(MobileStyle.hairline, lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: MobileStyle.cornerRadius))
        }
        .buttonStyle(.plain)
        .disabled(library.importing)
        .padding(.horizontal, MobileStyle.pageInset)
        .padding(.top, 6)
        .accessibilityIdentifier("library.import")
    }

    private var resumeRow: some View {
        Button(action: resume) {
            HStack(spacing: 9) {
                Image(systemName: "arrow.uturn.backward")
                    .font(.system(size: 13))
                    .foregroundColor(MobileStyle.accent)
                Text("继续编辑")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(MobileStyle.ink)
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.system(size: 11))
                    .foregroundColor(MobileStyle.muted)
            }
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity, minHeight: 42, alignment: .leading)
            .background(MobileStyle.card)
            .overlay(
                RoundedRectangle(cornerRadius: MobileStyle.cornerRadius)
                    .stroke(MobileStyle.hairline, lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: MobileStyle.cornerRadius))
        }
        .buttonStyle(.plain)
        .padding(.horizontal, MobileStyle.pageInset)
        .padding(.top, 8)
        .accessibilityIdentifier("library.resume")
    }

    private var emptyLibrary: some View {
        VStack(spacing: 10) {
            Spacer(minLength: 40)
            Image(systemName: "photo")
                .font(.system(size: 28))
                .foregroundColor(MobileStyle.muted)
            Text("从照片开始")
                .font(.system(size: 16, weight: .semibold))
                .foregroundColor(MobileStyle.ink)
            Text("导入照片逐张编辑，或选中多张后应用同一组调整。")
                .font(.system(size: 12))
                .foregroundColor(MobileStyle.muted)
                .multilineTextAlignment(.center)
            Text("导入的原片不会被改动。")
                .font(.system(size: 11))
                .foregroundColor(MobileStyle.muted)
            Spacer(minLength: 40)
        }
        .frame(maxWidth: .infinity)
        .padding(24)
    }

    private var selectionBar: some View {
        let batchDisabled = library.selected.isEmpty || library.importing
        return HStack(spacing: 10) {
            Text("已选 \(library.selected.count) 张")
                .font(.system(size: 12))
                .foregroundColor(MobileStyle.ink)
                .monospacedDigit()
                .accessibilityIdentifier("library.selectionCount")
            Spacer(minLength: 0)
            Button("全选") { library.selected = Set(library.photos.prefix(256).map(\.path)) }
                .font(.system(size: 12, weight: .medium))
                .foregroundColor(MobileStyle.ink)
                .padding(.horizontal, 10)
                .frame(height: 30)
                .background(MobileStyle.card)
                .overlay(
                    RoundedRectangle(cornerRadius: MobileStyle.controlRadius)
                        .stroke(MobileStyle.hairline, lineWidth: 1)
                )
                .clipShape(RoundedRectangle(cornerRadius: MobileStyle.controlRadius))
                .buttonStyle(.plain)
            Button("批量调整", action: batch)
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(batchDisabled ? MobileStyle.muted : .white)
                .padding(.horizontal, 12)
                .frame(height: 30)
                .background(batchDisabled ? Color(white: 0.88) : MobileStyle.accent)
                .clipShape(RoundedRectangle(cornerRadius: MobileStyle.controlRadius))
                .buttonStyle(.plain)
                .disabled(batchDisabled)
                .accessibilityIdentifier("library.batch")
        }
        .padding(.horizontal, MobileStyle.pageInset)
        .padding(.vertical, 8)
        .background(MobileStyle.warm)
        .overlay(
            Rectangle().fill(MobileStyle.hairline).frame(height: 1),
            alignment: .top
        )
    }

    private var projectList: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 8) {
                projectAction("新建项目", detail: "空白画布 · 从一张照片开始",
                              symbol: "plus", id: "projects.new", action: newProject)
                projectAction("打开项目或文档", detail: "文件 · .pcraft · PSD",
                              symbol: "folder", id: nil, action: openProject)
                if hasSession { resumeRow }
                if library.projects.isEmpty {
                    Text("在编辑器里保存项目后，会出现在这里。")
                        .font(.system(size: 12))
                        .foregroundColor(MobileStyle.muted)
                        .padding(.vertical, 18)
                        .padding(.horizontal, 4)
                } else {
                    HStack(alignment: .center) {
                        Text("最近编辑")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundColor(MobileStyle.ink)
                        Spacer(minLength: 0)
                        Text("\(library.projects.count) 个")
                            .font(.system(size: 11))
                            .foregroundColor(MobileStyle.muted)
                    }
                    .padding(.top, 10)
                    .padding(.bottom, 2)
                    ForEach(library.projects) { project in
                        Button { openPhoto(project.path) } label: { projectCard(project) }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("project." + URL(fileURLWithPath: project.path).lastPathComponent)
                    }
                }
                if !library.error.isEmpty {
                    Text(library.error).font(.system(size: 11)).foregroundColor(.red)
                }
            }
            .padding(.horizontal, MobileStyle.pageInset)
            .padding(.top, 6)
            .padding(.bottom, 16)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func projectAction(_ title: String, detail: String, symbol: String,
                               id: String?, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 11) {
                ZStack {
                    RoundedRectangle(cornerRadius: 8)
                        .fill(MobileStyle.accentSoft)
                    Image(systemName: symbol)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(MobileStyle.accent)
                }
                .frame(width: 36, height: 36)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(MobileStyle.ink)
                    Text(detail)
                        .font(.system(size: 11))
                        .foregroundColor(MobileStyle.muted)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity, minHeight: 54, alignment: .leading)
            .background(MobileStyle.card)
            .overlay(
                RoundedRectangle(cornerRadius: MobileStyle.cornerRadius)
                    .stroke(MobileStyle.hairline, lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: MobileStyle.cornerRadius))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(id ?? "projects.open")
    }

    private func projectCard(_ project: LibraryProject) -> some View {
        HStack(spacing: 11) {
            ZStack {
                RoundedRectangle(cornerRadius: 6)
                    .fill(MobileStyle.warm)
                Image(systemName: "doc")
                    .font(.system(size: 20))
                    .foregroundColor(MobileStyle.muted)
            }
            .frame(width: 84, height: 62)
            VStack(alignment: .leading, spacing: 2) {
                Text(project.title)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(MobileStyle.ink)
                    .lineLimit(1)
                if !project.detail.isEmpty {
                    Text(project.detail)
                        .font(.system(size: 11))
                        .foregroundColor(MobileStyle.muted)
                        .lineLimit(1)
                }
                if !project.isAutoNamed {
                    Text(project.dateText)
                        .font(.system(size: 10.5))
                        .foregroundColor(MobileStyle.muted)
                }
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right")
                .font(.system(size: 11))
                .foregroundColor(MobileStyle.muted)
        }
        .padding(8)
        .frame(maxWidth: .infinity, minHeight: 78, alignment: .leading)
        .background(MobileStyle.card)
        .overlay(
            RoundedRectangle(cornerRadius: MobileStyle.cornerRadius)
                .stroke(MobileStyle.hairline, lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: MobileStyle.cornerRadius))
        .contentShape(Rectangle())
    }

    private var navigation: some View {
        HStack(spacing: 0) {
            tab("图库", symbol: "photo", id: "library", selected: !showsProjects) {
                showsProjects = false
            }
            tab("相机", symbol: "camera", id: "camera", selected: false, action: camera)
            tab("项目", symbol: "rectangle.stack", id: "projects", selected: showsProjects) {
                showsProjects = true
            }
        }
        .padding(.top, 4)
        .background(MobileStyle.warm)
        .overlay(
            Rectangle().fill(MobileStyle.hairline).frame(height: 1),
            alignment: .top
        )
    }

    private func tab(_ title: String, symbol: String, id: String, selected: Bool,
                     action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 3) {
                Image(systemName: symbol)
                    .font(.system(size: 21))
                Text(title)
                    .font(.system(size: 10.5, weight: selected ? .semibold : .regular))
            }
            .frame(maxWidth: .infinity, minHeight: 54)
            .foregroundColor(selected ? MobileStyle.accent : MobileStyle.muted)
        }.buttonStyle(.plain).accessibilityIdentifier("navigation." + id)
            .accessibilityValue(selected ? "Selected" : "")
    }
}

private struct LibraryPhotoTile: View {
    let photo: LibraryPhoto
    let selecting: Bool
    let selected: Bool
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Color.clear
                .aspectRatio(1, contentMode: .fit)
                .overlay(
                    GeometryReader { geometry in
                        thumbnail
                            .frame(width: geometry.size.width, height: geometry.size.height)
                            .clipped()
                    }
                )
                .overlay(
                    Text(tag)
                        .font(.system(size: 9))
                        .foregroundColor(.white)
                        .lineLimit(1)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .background(Color.black.opacity(0.38))
                        .clipShape(RoundedRectangle(cornerRadius: 3))
                        .padding(5),
                    alignment: .bottomLeading
                )
                .overlay(selectionMark, alignment: .topTrailing)
                .clipShape(RoundedRectangle(cornerRadius: MobileStyle.photoRadius))
                .overlay(
                    RoundedRectangle(cornerRadius: MobileStyle.photoRadius)
                        .stroke(selected && selecting ? MobileStyle.accent : Color.clear, lineWidth: 2)
                )
        }.buttonStyle(.plain)
            .contentShape(Rectangle())
            .accessibilityLabel(photo.name)
            .accessibilityValue(selecting ? (selected ? "Selected" : "Not selected") : "Open photo")
            .accessibilityIdentifier("library.photo." + photo.name)
    }

    private var tag: String {
        URL(fileURLWithPath: photo.name).deletingPathExtension().lastPathComponent
    }

    @ViewBuilder private var selectionMark: some View {
        if selecting {
            Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                .font(.system(size: 18))
                .foregroundColor(selected ? MobileStyle.accent : .white)
                .background(Circle().fill(Color.black.opacity(selected ? 0.25 : 0.35)).frame(width: 24, height: 24))
                .padding(5)
        }
    }

    private var thumbnail: some View {
        // Only bounded thumbnails enter the grid. Original 45 MP files belong
        // to the engine, not to one full-resolution image per visible cell.
        Group {
            if let path = photo.thumbnail {
                #if os(iOS)
                if let image = UIImage(contentsOfFile: path) {
                    Image(uiImage: image).resizable().scaledToFill()
                } else { Image(systemName: "photo").font(.largeTitle) }
                #else
                Image(path).resizable().scaledToFill()
                #endif
            } else { Image(systemName: "photo").font(.largeTitle).foregroundColor(MobileStyle.muted) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.secondary.opacity(0.12))
    }
}

struct EditorFileActions: View {
    var status: String
    var open: () -> Void
    var photo: () -> Void
    var batch: () -> Void
    var save: () -> Void
    var export: () -> Void
    var close: () -> Void
    var fit: () -> Void
    var zoomIn: () -> Void
    var zoomOut: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("保存与导出")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(MobileStyle.ink)
                Spacer()
                Button("关闭", action: close)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(MobileStyle.accent)
                    .frame(minHeight: 40)
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)
            ScrollView {
                VStack(alignment: .leading, spacing: 6) {
                    action("打开…", symbol: "folder", run: open)
                    action("相册", symbol: "photo", run: photo)
                    action("选择照片", symbol: "rectangle.stack", run: batch)
                    HStack(spacing: 6) {
                        zoom("适配", action: fit)
                        zoom("2×", action: zoomIn)
                        zoom("½×", action: zoomOut)
                    }
                    .padding(.vertical, 4)
                    action("保存", symbol: "square.and.arrow.down", run: save, primary: true)
                    action("导出", symbol: "square.and.arrow.up", run: export)
                    Text("保存保留可编辑图层；导出生成独立图片。完成返回图库并保留当前编辑。")
                        .font(.system(size: 11))
                        .foregroundColor(MobileStyle.muted)
                        .padding(.top, 4)
                    if !status.isEmpty {
                        Text(status)
                            .font(.system(size: 11))
                            .foregroundColor(MobileStyle.muted)
                            .textSelection(.enabled)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
            }
        }
        .background(MobileStyle.warm)
    }

    private func action(_ label: String, symbol: String, run: @escaping () -> Void,
                        primary: Bool = false) -> some View {
        Button(action: run) {
            HStack(spacing: 9) {
                Image(systemName: symbol)
                    .font(.system(size: 14))
                    .foregroundColor(primary ? .white : MobileStyle.accent)
                    .frame(width: 24)
                Text(label)
                    .font(.system(size: 13, weight: primary ? .semibold : .regular))
                    .foregroundColor(primary ? .white : MobileStyle.ink)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 11)
            .frame(maxWidth: .infinity, minHeight: 42, alignment: .leading)
            .background(primary ? MobileStyle.accent : MobileStyle.card)
            .overlay(
                RoundedRectangle(cornerRadius: MobileStyle.controlRadius)
                    .stroke(primary ? Color.clear : MobileStyle.hairline, lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: MobileStyle.controlRadius))
        }
        .buttonStyle(.plain)
    }

    private func zoom(_ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label)
                .font(.system(size: 12, weight: .medium))
                .foregroundColor(MobileStyle.ink)
                .frame(maxWidth: .infinity, minHeight: 38)
                .background(MobileStyle.card)
                .overlay(
                    RoundedRectangle(cornerRadius: MobileStyle.controlRadius)
                        .stroke(MobileStyle.hairline, lineWidth: 1)
                )
                .clipShape(RoundedRectangle(cornerRadius: MobileStyle.controlRadius))
        }
        .buttonStyle(.plain)
    }
}
