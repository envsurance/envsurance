// apps/macos/Packages/EnvsuranceCore/Sources/EnvsuranceCore/SettingsStore.swift (envsurance)
import Foundation

/// Reads and writes the settings file. A write goes to a new file that then takes the old one's place, so a
/// crash never leaves half a file behind.
public struct SettingsStore: Sendable {
    /// The settings file.
    public let file: URL

    /// A store for this file.
    public init(file: URL) {
        self.file = file
    }

    /// The store the app uses: `Envsurance/settings.json` in the Application Support folder of its container.
    public static func inApplicationSupport() throws -> SettingsStore {
        let support: URL
        do {
            support = try FileManager.default.url(
                for: .applicationSupportDirectory,
                in: .userDomainMask,
                appropriateFor: nil,
                create: true
            )
        } catch {
            throw SettingsError.notSaved(error.localizedDescription)
        }
        let folder = support.appending(path: "Envsurance", directoryHint: .isDirectory)
        return SettingsStore(file: folder.appending(path: "settings.json", directoryHint: .notDirectory))
    }

    /// The saved settings, or nil when none were saved yet.
    public func load() throws -> Settings? {
        guard FileManager.default.fileExists(atPath: file.path(percentEncoded: false)) else {
            return nil
        }
        let data: Data
        do {
            data = try Data(contentsOf: file)
        } catch {
            throw SettingsError.unreadable(error.localizedDescription)
        }
        let decoder = SettingsStore.decoder()
        let version: Int
        do {
            version = try decoder.decode(VersionOnly.self, from: data).version
        } catch {
            throw SettingsError.unreadable(String(describing: error))
        }
        guard version <= Settings.currentVersion else {
            throw SettingsError.newerVersion(version)
        }
        do {
            var settings = try decoder.decode(Settings.self, from: data)
            settings.schedule = settings.schedule.normalized
            return settings
        } catch {
            throw SettingsError.unreadable(String(describing: error))
        }
    }

    /// Saves `settings`, in place of what was saved before.
    public func save(_ settings: Settings) throws {
        do {
            try FileManager.default.createDirectory(
                at: file.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            encoder.dateEncodingStrategy = .iso8601
            try encoder.encode(settings).write(to: file, options: [.atomic])
        } catch {
            throw SettingsError.notSaved(error.localizedDescription)
        }
    }

    /// Moves an unreadable settings file aside under a dated name, so setup can start again without losing it.
    /// Returns where it went.
    public func moveAside(now: Date = Date()) throws -> URL {
        let stamp = SnapshotName.stamp(for: now, timeZone: .current)
        let aside = file.deletingLastPathComponent()
            .appending(path: "settings-unreadable-\(stamp).json", directoryHint: .notDirectory)
        do {
            try FileManager.default.moveItem(at: file, to: aside)
        } catch {
            throw SettingsError.notSaved(error.localizedDescription)
        }
        return aside
    }

    private static func decoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }

    /// The one field read before the rest, so a later layout is recognized before it is misread.
    private struct VersionOnly: Decodable {
        let version: Int
    }
}
