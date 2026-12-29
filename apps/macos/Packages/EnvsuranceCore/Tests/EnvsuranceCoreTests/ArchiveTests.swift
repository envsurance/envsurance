// apps/macos/Packages/EnvsuranceCore/Tests/EnvsuranceCoreTests/ArchiveTests.swift (envsurance)
import Foundation
import Testing

@testable import EnvsuranceCore

/// The archive and its compression, read back by the tar and gzip that come with macOS, the way a user
/// restores without the app.
@Suite("Archive and compression")
struct ArchiveTests {
    private let modified = Date(timeIntervalSince1970: 1_800_000_000)

    private var entries: [TarEntry] {
        let deep = "Developer/" + String(repeating: "deep/", count: 30) + "service.env"
        let unsplittable = "Developer/" + String(repeating: "x", count: 120) + ".env"
        return [
            TarEntry(name: "Developer/app/.env", mode: 0o600, modified: modified, contents: Data("A=1\n".utf8)),
            TarEntry(name: deep, mode: 0o640, modified: modified, contents: Data("DEEP=1\n".utf8)),
            TarEntry(name: unsplittable, mode: 0o644, modified: modified, contents: Data(repeating: 0x41, count: 513)),
            TarEntry(
                name: "D\u{E9}veloppement/caf\u{E9}/.env",
                mode: 0o600,
                modified: modified,
                contents: Data("CAF\u{C9}=1\n".utf8)
            ),
            TarEntry(name: "_outside_home/Volumes/Work/.env", mode: 0o600, modified: modified, contents: Data()),
        ]
    }

    @Test("tar lists and extracts every entry, with its name, contents, permissions and time")
    func tarReadsTheArchive() async throws {
        let base = try TemporaryFolder()
        defer { base.remove() }
        let archive = try base.write(TarArchive.make(entries), to: "snapshot.tar")
        let listing = try await Shell.run("/usr/bin/tar", ["-tf", archive.path(percentEncoded: false)])
        #expect(listing.status == 0, "\(listing.errors)")
        #expect(Set(listing.text.split(separator: "\n").map(String.init)) == Set(entries.map(\.name)))

        let out = try base.folder("out")
        let extract = try await Shell.run(
            "/usr/bin/tar",
            ["-xpf", archive.path(percentEncoded: false), "-C", out.path(percentEncoded: false)]
        )
        #expect(extract.status == 0, "\(extract.errors)")
        for entry in entries {
            let file = out.appending(path: entry.name, directoryHint: .notDirectory)
            #expect(try Data(contentsOf: file) == entry.contents, "\(entry.name)")
            let attributes = try FileManager.default.attributesOfItem(atPath: file.path(percentEncoded: false))
            #expect((attributes[.posixPermissions] as? Int).map { $0 & 0o777 } == entry.mode, "\(entry.name)")
            #expect(attributes[.modificationDate] as? Date == modified, "\(entry.name)")
        }
    }

    @Test("Names go into ustar fields where they fit, and into a pax header where they do not")
    func nameFields() throws {
        #expect(TarArchive.ustarFields(for: "Developer/app/.env")?.name == "Developer/app/.env")
        let deep = "Developer/" + String(repeating: "deep/", count: 30) + "service.env"
        let split = try #require(TarArchive.ustarFields(for: deep))
        #expect(split.prefix + "/" + split.name == deep)
        #expect(split.name.utf8.count <= 100)
        #expect(split.prefix.utf8.count <= 155)
        #expect(TarArchive.ustarFields(for: "caf\u{E9}/.env") == nil)
        #expect(TarArchive.ustarFields(for: String(repeating: "y", count: 101)) == nil)
        let record = TarArchive.paxRecord(key: "path", value: String(repeating: "z", count: 90))
        let text = String(decoding: record, as: UTF8.self)
        #expect(text.hasPrefix("\(record.count) path="))
        #expect(text.hasSuffix("\n"))
    }

    @Test("gzip checks the compressed archive, and it opens to exactly the archive")
    func gzipReadsTheCompression() async throws {
        let base = try TemporaryFolder()
        defer { base.remove() }
        let archive = TarArchive.make(entries)
        let compressed = try base.write(Gzip.compress(archive), to: "snapshot.tar.gz")
        let check = try await Shell.run("/usr/bin/gzip", ["-t", compressed.path(percentEncoded: false)])
        #expect(check.status == 0, "\(check.errors)")
        let opened = try await Shell.run("/usr/bin/gzip", ["-dc", compressed.path(percentEncoded: false)])
        #expect(opened.output == archive)
        let listing = try await Shell.run("/usr/bin/tar", ["-tzf", compressed.path(percentEncoded: false)])
        #expect(listing.status == 0, "\(listing.errors)")
    }

    @Test("Data that does not compress, and no data at all, still make valid gzip")
    func gzipEdges() async throws {
        let base = try TemporaryFolder()
        defer { base.remove() }
        var generator = SystemRandomNumberGenerator()
        let noise = Data((0..<2_000_000).map { _ in UInt8.random(in: 0...255, using: &generator) })
        for (name, data) in [("noise.gz", noise), ("empty.gz", Data())] {
            let file = try base.write(Gzip.compress(data), to: name)
            let opened = try await Shell.run("/usr/bin/gzip", ["-dc", file.path(percentEncoded: false)])
            #expect(opened.status == 0, "\(name): \(opened.errors)")
            #expect(opened.output == data, "\(name)")
        }
    }

    @Test("CRC-32 gives the standard check value")
    func crc() {
        #expect(CRC32.checksum(Data("123456789".utf8)) == 0xCBF4_3926)
        #expect(CRC32.checksum(Data()) == 0)
    }

    @Test("The fingerprint follows names, permissions and contents, and nothing else")
    func fingerprint() {
        let one = TarEntry(name: "a/.env", mode: 0o600, modified: modified, contents: Data("A=1".utf8))
        let two = TarEntry(name: "b/.env", mode: 0o600, modified: modified, contents: Data("B=1".utf8))
        let reference = Fingerprint.of([one, two])
        #expect(reference.count == 64)
        #expect(Fingerprint.of([two, one]) == reference)
        let touched = TarEntry(name: "a/.env", mode: 0o600, modified: Date(), contents: Data("A=1".utf8))
        #expect(Fingerprint.of([touched, two]) == reference)
        let opened = TarEntry(name: "a/.env", mode: 0o644, modified: modified, contents: Data("A=1".utf8))
        #expect(Fingerprint.of([opened, two]) != reference)
        let changed = TarEntry(name: "a/.env", mode: 0o600, modified: modified, contents: Data("A=2".utf8))
        #expect(Fingerprint.of([changed, two]) != reference)
        let moved = TarEntry(name: "c/.env", mode: 0o600, modified: modified, contents: Data("A=1".utf8))
        #expect(Fingerprint.of([moved, two]) != reference)
    }
}
