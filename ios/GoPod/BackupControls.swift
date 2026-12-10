import SwiftUI
import UniformTypeIdentifiers

private struct GoPodBackupDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    var data: Data

    init(data: Data) {
        self.data = data
    }

    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else {
            throw CocoaError(.fileReadCorruptFile)
        }
        self.data = data
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

struct GoPodBackupControls: View {
    @ObservedObject var library: PodcastLibrary
    let player: EpisodePlayer

    @State private var isImporting = false
    @State private var isExporting = false
    @State private var confirmImport = false
    @State private var pendingBackup: Data?
    @State private var exportDocument = GoPodBackupDocument(data: Data())
    @State private var notice: String?
    @State private var isError = false

    private let surface = Color(red: 19 / 255, green: 25 / 255, blue: 34 / 255)
    private let border = Color(red: 42 / 255, green: 53 / 255, blue: 72 / 255)
    private let accent = Color(red: 216 / 255, green: 102 / 255, blue: 1)

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 5) {
                    Text("BACKUP")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(accent)
                    Text("Local data")
                        .font(.headline.weight(.bold))
                }
                Spacer(minLength: 0)
                Button("Export", action: beginExport)
                Button("Import") { isImporting = true }
            }
            .buttonStyle(BackupButtonStyle(border: border))
            .padding(14)
            .background(surface, in: RoundedRectangle(cornerRadius: 20))
            .overlay(RoundedRectangle(cornerRadius: 20).stroke(border))

            if let notice {
                Text(notice)
                    .font(.callout)
                    .foregroundStyle(isError ? Color.red : Color.green)
                    .accessibilityLabel(notice)
            }
        }
        .fileImporter(isPresented: $isImporting, allowedContentTypes: [.json]) { result in
            readImport(result)
        }
        .fileExporter(
            isPresented: $isExporting,
            document: exportDocument,
            contentType: .json,
            defaultFilename: "gopod-backup-\(Self.dateString()).json"
        ) { result in
            if case .failure(let error) = result {
                showError(error)
            }
        }
        .confirmationDialog("Import this backup and replace local podcast data?", isPresented: $confirmImport, titleVisibility: .visible) {
            Button("Replace local data", role: .destructive) { commitImport() }
            Button("Cancel", role: .cancel) { pendingBackup = nil }
        }
    }

    private func beginExport() {
        do {
            player.saveCurrentProgress()
            exportDocument = GoPodBackupDocument(data: try library.exportData())
            notice = nil
            isExporting = true
        } catch {
            showError(error)
        }
    }

    private func readImport(_ result: Result<URL, Error>) {
        do {
            let url = try result.get()
            let accessGranted = url.startAccessingSecurityScopedResource()
            defer {
                if accessGranted { url.stopAccessingSecurityScopedResource() }
            }
            let data = try Data(contentsOf: url)
            pendingBackup = data
            notice = nil
            if !library.feeds.isEmpty || !library.cache.isEmpty || !library.playback.isEmpty || library.persistenceError != nil {
                confirmImport = true
            } else {
                commitImport()
            }
        } catch {
            showError(error)
        }
    }

    private func commitImport() {
        guard let data = pendingBackup else { return }
        defer { pendingBackup = nil }
        do {
            try library.importData(data, beforeCommit: { player.stop() })
            isError = false
            notice = "Imported \(library.feeds.count) saved feeds."
        } catch {
            showError(error)
        }
    }

    private func showError(_ error: Error) {
        isError = true
        notice = error.localizedDescription
    }

    private static func dateString() -> String {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: Date())
    }
}

private struct BackupButtonStyle: ButtonStyle {
    var border: Color

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.bold))
            .foregroundStyle(.white)
            .padding(.horizontal, 14)
            .frame(minHeight: 44)
            .background(Color.white.opacity(configuration.isPressed ? 0.08 : 0))
            .clipShape(RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(border))
    }
}
