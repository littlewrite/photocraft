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

@MainActor
final class MobileLibrary: ObservableObject {
    @Published private(set) var photos: [LibraryPhoto] = []
    @Published private(set) var projects: [String] = []
    @Published var selected: Set<String> = []
    @Published var selecting = false
    @Published var importing = false
    @Published var error = ""
    let root: URL
    private var index: URL { root.appendingPathComponent("library.json") }

    private struct Index: Codable {
        var photos: [LibraryPhoto]
        var projects: [String]
    }

    init(root: URL) {
        self.root = root
        guard FileManager.default.fileExists(atPath: index.path) else { return }
        do {
            let saved = try JSONDecoder().decode(Index.self, from: Data(contentsOf: index))
            photos = saved.photos.filter { FileManager.default.fileExists(atPath: $0.path) }
            projects = saved.projects.filter { FileManager.default.fileExists(atPath: $0) }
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

    func recordProject(_ path: String) {
        guard FileManager.default.fileExists(atPath: path) else { return }
        projects.removeAll { $0 == path }
        projects.insert(path, at: 0)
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
