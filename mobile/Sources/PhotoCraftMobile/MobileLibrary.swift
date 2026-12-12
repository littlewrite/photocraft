import Foundation
import SwiftUI

/// The library records app-owned source files. It never enumerates the system
/// photo library or stores a document, pixels, or temporary picker grants.
struct LibraryPhoto: Codable, Identifiable {
    var path: String
    var thumbnail: String?
    var name: String
    var id: String { path }
}

/// A saved project's card. Metadata is recorded when the editor saves; older
/// entries fall back to the file name and its modification date.
struct LibraryProject: Codable, Identifiable, Equatable {
    var path: String
    var width: Int?
    var height: Int?
    var layers: Int?
    var savedAt: Date?
    var id: String { path }

    var isAutoNamed: Bool {
        URL(fileURLWithPath: path).deletingPathExtension().lastPathComponent.hasPrefix("Project-")
    }

    var title: String {
        let name = URL(fileURLWithPath: path).deletingPathExtension().lastPathComponent
        // Auto-saved names are "Project-<uuid>": show the save date instead.
        return isAutoNamed ? "项目 · \(dateText)" : name
    }

    var detail: String {
        var parts: [String] = []
        if let layers { parts.append("\(layers) 个图层") }
        if let width, let height { parts.append("\(width) × \(height)") }
        return parts.joined(separator: " · ")
    }

    var dateText: String {
        let date = savedAt ?? ((try? FileManager.default.attributesOfItem(atPath: path))?[.modificationDate] as? Date)
        guard let date else { return "" }
        let calendar = Calendar.current
        let time = date.formatted(date: .omitted, time: .shortened)
        if calendar.isDateInToday(date) { return "今天 \(time)" }
        if calendar.isDateInYesterday(date) { return "昨天 \(time)" }
        return date.formatted(.dateTime.month().day())
    }
}

@MainActor
final class MobileLibrary: ObservableObject {
    @Published private(set) var photos: [LibraryPhoto] = []
    @Published private(set) var projects: [LibraryProject] = []
    @Published var selected: Set<String> = []
    @Published var selecting = false
    @Published var importing = false
    @Published var error = ""
    let root: URL
    private var index: URL { root.appendingPathComponent("library.json") }

    private struct Index: Codable {
        var photos: [LibraryPhoto]
        var projects: [LibraryProject]

        init(photos: [LibraryPhoto], projects: [LibraryProject]) {
            self.photos = photos
            self.projects = projects
        }

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            photos = try container.decode([LibraryPhoto].self, forKey: .photos)
            // Earlier files stored bare paths; keep them readable.
            if let records = try? container.decode([LibraryProject].self, forKey: .projects) {
                projects = records
            } else {
                projects = try container.decode([String].self, forKey: .projects).map { LibraryProject(path: $0) }
            }
        }
    }

    init(root: URL) {
        self.root = root
        guard FileManager.default.fileExists(atPath: index.path) else { return }
        do {
            let saved = try JSONDecoder().decode(Index.self, from: Data(contentsOf: index))
            photos = saved.photos
                .filter { FileManager.default.fileExists(atPath: $0.path) }
                // A thumbnail is a file next to the photo, not a field the
                // record has to carry: entries written before thumbnails
                // existed (or by a host that only started writing them later)
                // found one on disk but kept decoding nil and showed the
                // placeholder forever. Resolve it from the path on every load.
                .map { photo in
                    var resolved = photo
                    if resolved.thumbnail == nil {
                        let candidate = photo.path + ".thumb.jpg"
                        if FileManager.default.fileExists(atPath: candidate) {
                            resolved.thumbnail = candidate
                        }
                    }
                    return resolved
                }
            projects = saved.projects.filter { FileManager.default.fileExists(atPath: $0.path) }
        } catch { self.error = "Cannot read the photo library: \(error.localizedDescription)" }
    }

    func add(_ paths: [String]) {
        var known = Set(photos.map(\.path))
        let additions = paths.filter { FileManager.default.fileExists(atPath: $0) && known.insert($0).inserted }
        photos.insert(contentsOf: additions.map { path in
            let thumbnail = path + ".thumb.jpg"
            return LibraryPhoto(path: path,
                                thumbnail: FileManager.default.fileExists(atPath: thumbnail) ? thumbnail : nil,
                                name: URL(fileURLWithPath: path).lastPathComponent)
        }, at: 0)
        persist()
    }

    func recordProject(_ path: String, width: Int? = nil, height: Int? = nil,
                       layers: Int? = nil, savedAt: Date = Date()) {
        guard FileManager.default.fileExists(atPath: path) else { return }
        projects.removeAll { $0.path == path }
        projects.insert(LibraryProject(path: path, width: width, height: height,
                                       layers: layers, savedAt: savedAt), at: 0)
        persist()
    }

    func toggle(_ path: String) {
        if selected.contains(path) { selected.remove(path) }
        else if selected.count < 256 { selected.insert(path) }
    }

    func endSelection() {
        selecting = false
        selected.removeAll()
    }

    var selectedPaths: [String] { photos.map(\.path).filter { selected.contains($0) } }

    private func persist() {
        do {
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
            let data = try JSONEncoder().encode(Index(photos: photos, projects: projects))
            try data.write(to: index, options: .atomic)
        } catch { self.error = "Cannot save the photo library: \(error.localizedDescription)" }
    }
}

/// Window and document state outlive individual pages. Returning to the library
/// keeps the current editing session; opening another file is a separate action.
@MainActor
final class MobileNavigation: ObservableObject {
    @Published var editing: Bool
    @Published var hasSession = false
    @Published var projectPath: String?

    init(editing: Bool = false) {
        self.editing = editing
    }
}

/// All document-replacing entry points share the same confirmation policy.
enum MobileOpenRequest {
    case document(String)
    case files
    case photo
}
