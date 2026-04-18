#if canImport(Foundation)
import Foundation

final class AppStateStore {
    private let fileURL: URL
    private let fileManager: FileManager
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder

    init(
        fileURL: URL,
        fileManager: FileManager = .default,
        encoder: JSONEncoder = JSONEncoder(),
        decoder: JSONDecoder = JSONDecoder()
    ) {
        self.fileURL = fileURL
        self.fileManager = fileManager
        self.encoder = encoder
        self.decoder = decoder
    }

    func load() -> PlannerAppStateSnapshot {
        guard fileManager.fileExists(atPath: fileURL.path) else {
            return PlannerAppStateSnapshot()
        }

        do {
            let data = try Data(contentsOf: fileURL)
            return try decoder.decode(PlannerAppStateSnapshot.self, from: data)
        } catch {
            return PlannerAppStateSnapshot()
        }
    }

    func save(_ snapshot: PlannerAppStateSnapshot) {
        do {
            let parent = fileURL.deletingLastPathComponent()
            try fileManager.createDirectory(at: parent, withIntermediateDirectories: true)

            let data = try encoder.encode(snapshot)
            let tempURL = parent.appendingPathComponent(".planner_app_state_\(UUID().uuidString).tmp")
            try data.write(to: tempURL)

            if fileManager.fileExists(atPath: fileURL.path) {
                _ = try fileManager.replaceItemAt(fileURL, withItemAt: tempURL)
            } else {
                try fileManager.moveItem(at: tempURL, to: fileURL)
            }
        } catch {
            return
        }
    }
}
#endif
