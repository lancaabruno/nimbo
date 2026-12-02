import AppKit
import Observation
import UniformTypeIdentifiers

struct ShelfFile: Identifiable {
    var id: URL { url }
    let url: URL
    let icon: NSImage
    var name: String { url.lastPathComponent }
}

@MainActor @Observable
final class FileShelf {
    private(set) var files: [ShelfFile] = []
    var message: String?
    var isChoosing = false
    private let limit = 24

    func add(_ urls: [URL]) {
        var missing = false
        var overflow = false
        for url in urls {
            guard url.isFileURL, FileManager.default.fileExists(atPath: url.path) else {
                missing = true
                continue
            }
            let normalized = url.standardizedFileURL
            guard !files.contains(where: { $0.url == normalized }) else { continue }
            guard files.count < limit else { overflow = true; continue }
            files.append(ShelfFile(url: normalized, icon: NSWorkspace.shared.icon(forFile: normalized.path)))
        }
        message = overflow ? "A bandeja comporta até 24 itens." : missing ? "Alguns arquivos não estão mais disponíveis." : nil
    }

    func remove(_ file: ShelfFile) { files.removeAll { $0.id == file.id } }
    func clear() { files.removeAll(); message = nil }

    func reveal(_ file: ShelfFile) {
        guard FileManager.default.fileExists(atPath: file.url.path) else {
            message = "Esse arquivo foi movido ou removido."
            return
        }
        NSWorkspace.shared.activateFileViewerSelecting([file.url])
    }

    func chooseFiles() {
        isChoosing = true
        NSApp.activate()
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = true
        panel.prompt = "Adicionar"
        panel.message = "Os arquivos permanecem na pasta original."
        panel.begin { [weak self] result in
            Task { @MainActor in
                if result == .OK { self?.add(panel.urls) }
                self?.isChoosing = false
            }
        }
    }

    func receive(_ providers: [NSItemProvider]) -> Bool {
        let valid = providers.filter { $0.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) }
        for provider in valid {
            provider.loadDataRepresentation(forTypeIdentifier: UTType.fileURL.identifier) { [weak self] data, _ in
                guard let data, let url = URL(dataRepresentation: data, relativeTo: nil) else { return }
                Task { @MainActor in self?.add([url]) }
            }
        }
        return !valid.isEmpty
    }
}
