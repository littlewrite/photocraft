import SwiftUI
#if os(iOS)
import UIKit
#endif

struct MobileHome: View {
    @Environment(\.colorScheme) private var colorScheme
    @ObservedObject var library: MobileLibrary
    var hasSession: Bool
    var resume: () -> Void
    var importPhotos: () -> Void
    var openPhoto: (String) -> Void
    var batch: () -> Void
    var camera: () -> Void
    var openProject: () -> Void
    var newProject: () -> Void
    @State private var showsProjects = false

    var body: some View {
        VStack(spacing: 0) {
            header
            if showsProjects { projectList }
            else { photoLibrary }
            if library.selecting && !showsProjects { selectionBar }
            navigation
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(MobileStyle.surface(colorScheme))
    }

    private var header: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 4) {
                Text(showsProjects ? "Projects" : "Library").font(.title).fontWeight(.bold)
                Text(showsProjects ? "Editable PhotoCraft documents" : "Your photos, ready to edit")
                    .font(.caption).foregroundColor(.secondary)
            }
            Spacer(minLength: 0)
            if !showsProjects && !library.photos.isEmpty {
                Button(library.selecting ? "Cancel" : "Select") {
                    if library.selecting { library.endSelection() }
                    else { library.selecting = true }
                }
                .frame(minWidth: MobileStyle.touchTarget, minHeight: MobileStyle.touchTarget)
                .buttonStyle(.plain)
                .foregroundColor(.primary)
                .accessibilityIdentifier("library.select")
                .disabled(library.importing)
            }
        }.padding(16)
    }

    private var photoLibrary: some View {
        VStack(spacing: 12) {
            Button(action: importPhotos) {
                HStack(spacing: 12) {
                    Image(systemName: "plus")
                        .font(.title3)
                        .frame(width: 40, height: 40)
                        .background(MobileStyle.surface(colorScheme))
                        .cornerRadius(10)
                    Text(library.importing ? "Importing…" : "Import photos")
                        .font(.subheadline).fontWeight(.semibold)
                    Spacer(minLength: 0)
                    Text("\(library.photos.count) photos").font(.caption).foregroundColor(.secondary)
                }
                .padding(12)
                .frame(maxWidth: .infinity, minHeight: MobileStyle.touchTarget, alignment: .leading)
                .background(MobileStyle.insetSurface(colorScheme))
                .cornerRadius(MobileStyle.cornerRadius)
            }
            .buttonStyle(.plain)
            .foregroundColor(.primary)
            .disabled(library.importing)
            .padding(.horizontal, MobileStyle.pageInset)
            .accessibilityIdentifier("library.import")
            if hasSession {
                Button(action: resume) {
                    Label("Continue editing", systemImage: "arrow.uturn.backward")
                        .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
                }.buttonStyle(.plain).foregroundColor(.primary)
                    .padding(.horizontal, MobileStyle.pageInset).accessibilityIdentifier("library.resume")
            }
            if !library.error.isEmpty {
                Text(library.error).font(.caption).foregroundColor(.red).padding(.horizontal, 16)
            }
            if library.photos.isEmpty {
                emptyLibrary
            } else {
                ScrollView {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 144), spacing: 12)], spacing: 16) {
                        ForEach(library.photos) { photo in
                            LibraryPhotoTile(photo: photo, selecting: library.selecting,
                                             selected: library.selected.contains(photo.path)) {
                                if library.selecting { library.toggle(photo.path) }
                                else { openPhoto(photo.path) }
                            }
                        }
                    }.padding(16)
                }
            }
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var emptyLibrary: some View {
        VStack(spacing: 16) {
            Spacer()
            Image(systemName: "photo").font(.largeTitle).foregroundColor(.secondary)
            Text("Start with your photos").font(.headline)
            Text("Import photos to edit one at a time, or select several and apply the same adjustments.")
                .font(.subheadline).foregroundColor(.secondary).multilineTextAlignment(.center)
            Text("Imported originals stay unchanged.").font(.caption).foregroundColor(.secondary)
            Spacer()
        }.padding(32)
    }

    private var selectionBar: some View {
        HStack(spacing: 12) {
            Text("\(library.selected.count) selected").font(.subheadline).monospacedDigit()
                .accessibilityIdentifier("library.selectionCount")
            Spacer(minLength: 0)
            Button("Select all") { library.selected = Set(library.photos.prefix(256).map(\.path)) }
                .frame(minHeight: 48)
            Button("Batch adjust", action: batch)
                .frame(minHeight: 48)
                .disabled(library.selected.isEmpty || library.importing)
                .accessibilityIdentifier("library.batch")
        }.font(.footnote).buttonStyle(.plain).foregroundColor(.primary)
            .padding(.horizontal, MobileStyle.pageInset)
            .background(MobileStyle.insetSurface(colorScheme))
    }

    private var projectList: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Button(action: newProject) {
                    Label("New project", systemImage: "plus").frame(minHeight: 48)
                }.accessibilityIdentifier("projects.new")
                Button(action: openProject) {
                    Label("Open project or document", systemImage: "folder").frame(minHeight: 48)
                }
                if hasSession {
                    Button("Continue editing", action: resume).frame(minHeight: 48)
                }
                if library.projects.isEmpty {
                    Text("Save an editable project from the editor to find it here.")
                        .font(.subheadline).foregroundColor(.secondary).padding(.vertical, 20)
                }
                ForEach(library.projects, id: \.self) { path in
                    Button { openPhoto(path) } label: {
                        HStack {
                            Image(systemName: "doc")
                            Text(URL(fileURLWithPath: path).lastPathComponent).lineLimit(1)
                            Spacer()
                            Image(systemName: "chevron.right")
                        }.frame(minHeight: 56)
                    }.accessibilityIdentifier("project." + URL(fileURLWithPath: path).lastPathComponent)
                }
                if !library.error.isEmpty { Text(library.error).font(.caption).foregroundColor(.red) }
            }.padding(MobileStyle.pageInset).frame(maxWidth: .infinity, alignment: .leading)
                .buttonStyle(.plain).foregroundColor(.primary)
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var navigation: some View {
        HStack(spacing: 0) {
            tab("Library", symbol: "photo", selected: !showsProjects) {
                showsProjects = false
            }
            tab("Camera", symbol: "camera", selected: false, action: camera)
            tab("Projects", symbol: "rectangle.stack", selected: showsProjects) {
                showsProjects = true
            }
        }.padding(.top, 6).background(MobileStyle.insetSurface(colorScheme))
    }

    private func tab(_ title: String, symbol: String, selected: Bool,
                     action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: symbol).font(.title3)
                Text(title).font(.caption).fontWeight(selected ? .semibold : .regular)
            }
            .frame(maxWidth: .infinity, minHeight: 56)
            .foregroundColor(selected ? Color.primary : Color.secondary)
        }.buttonStyle(.plain).accessibilityIdentifier("navigation." + title.lowercased())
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
            VStack(alignment: .leading, spacing: 8) {
                ZStack(alignment: .topTrailing) {
                    GeometryReader { geometry in
                        // Constrain both axes before clipping so a wide photo
                        // cannot enlarge its grid cell or the button hit area.
                        thumbnail
                            .frame(width: geometry.size.width, height: 168)
                            .clipped().background(Color.secondary.opacity(0.12))
                            .cornerRadius(10)
                    }.frame(height: 168)
                    if selecting {
                        Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                            .font(.title2).foregroundColor(.white)
                            .padding(8).background(Color.black.opacity(0.5)).cornerRadius(8)
                    }
                }
                Text(photo.name).font(.caption).lineLimit(1).foregroundColor(.primary)
            }.padding(4)
                .background(selected && selecting ? Color.secondary.opacity(0.2) : Color.clear)
                .cornerRadius(12)
        }.buttonStyle(.plain)
            .contentShape(Rectangle())
            .accessibilityLabel(photo.name)
            .accessibilityValue(selecting ? (selected ? "Selected" : "Not selected") : "Open photo")
            .accessibilityIdentifier("library.photo." + photo.name)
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
            } else { Image(systemName: "photo").font(.largeTitle).foregroundColor(.secondary) }
        }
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
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("Files and output").font(.headline)
                Spacer()
                Button("Close", action: close).frame(minHeight: 48)
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    action("打开…", symbol: "folder", run: open)
                    action("相册", symbol: "photo", run: photo)
                    action("Select photos", symbol: "rectangle.stack", run: batch)
                    Divider()
                    HStack(spacing: 16) {
                        Button("Fit", action: fit).frame(minWidth: 48, minHeight: 48)
                        Button("2×", action: zoomIn).frame(minWidth: 48, minHeight: 48)
                        Button("½×", action: zoomOut).frame(minWidth: 48, minHeight: 48)
                    }
                    Divider()
                    action("保存", symbol: "square.and.arrow.down", run: save)
                    action("导出", symbol: "square.and.arrow.up", run: export)
                    Text("Save keeps editable layers. Export creates an image copy. Done returns to the library and keeps the current edit open.")
                        .font(.caption).foregroundColor(.secondary)
                    if !status.isEmpty { Text(status).font(.caption).textSelection(.enabled) }
                }
            }
        }.padding(16)
    }

    private func action(_ label: String, symbol: String, run: @escaping () -> Void) -> some View {
        Button(action: run) {
            Label(label, systemImage: symbol).frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
        }
    }
}
