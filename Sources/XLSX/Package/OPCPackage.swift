// SPDX-License-Identifier: Apache-2.0
import Foundation
import ZIPDeflate
import ZIPFormat

/// The parts of an Office file and the relationships between them.
struct OPCPackage {
    struct Relationship {
        /// The last word of the type, such as `worksheet`.
        let type: String
        /// The path of the part. Nil if the target is outside the file.
        let part: String?
    }

    private static let relationshipNamespace = "http://schemas.openxmlformats.org/package/2006/relationships"
    private static let contentTypeNamespace = "http://schemas.openxmlformats.org/package/2006/content-types"
    /// The type names of ordinary and of strict files.
    private static let typePrefixes = [
        "http://schemas.openxmlformats.org/officeDocument/2006/relationships/",
        "http://purl.oclc.org/ooxml/officeDocument/relationships/",
    ]

    private let reader: ZIPReader
    /// Part names ignore the case of ASCII letters. The archive reader has refused names that differ only in case.
    private let entries: [String: ZIPEntry]
    private let limits: XLSXLimits
    private var typesByPart: [String: String] = [:]
    private var typesByExtension: [String: String] = [:]

    init(_ bytes: [UInt8], limits: XLSXLimits) throws(XLSXError) {
        guard bytes.count <= limits.maxInputBytes else {
            throw XLSXError(.limitExceeded, "the file has more than \(limits.maxInputBytes) bytes")
        }
        if bytes.starts(with: [0xD0, 0xCF, 0x11, 0xE0, 0xA1, 0xB1, 0x1A, 0xE1]) {
            throw XLSXError(.encryptedOrLegacyFile, "the file is protected with a password or an old .xls workbook")
        }
        let zipLimits = ZIPLimits(
            maximumEntries: limits.maxEntries, maximumEntryBytes: UInt64(limits.maxPartBytes),
            maximumTotalBytes: UInt64(limits.maxTotalBytes), maximumRatio: UInt64(limits.maxCompressionRatio))
        do {
            // Apple Numbers writes ZIP64 records even for small files. The limits apply to them too.
            let profile = ZIPReadProfile(limits: zipLimits, zip64: true).withDeflate()
            reader = try ZIPReader(data: Data(bytes), profile: profile)
        } catch {
            throw Self.convert(error, part: nil)
        }
        var entries: [String: ZIPEntry] = [:]
        for entry in reader.entries where entry.kind == .file { entries[Self.key(entry.path)] = entry }
        self.entries = entries
        self.limits = limits
        try readContentTypes()
    }

    func contentType(of part: String) -> String? {
        if let type = typesByPart[Self.key(part)] { return type }
        guard let name = part.split(separator: "/").last, let dot = name.lastIndex(of: ".") else { return nil }
        return typesByExtension[Self.key(String(name[name.index(after: dot)...]))]
    }

    func contains(_ part: String) -> Bool { entries[Self.key(part)] != nil }

    func bytes(of part: String) throws(XLSXError) -> [UInt8] {
        guard let entry = entries[Self.key(part)] else {
            throw XLSXError(.missingPart, "a part of the workbook is missing", part: part)
        }
        var sink = ByteSink(capacity: Int(entry.size))
        do { try reader.extract(entry, to: &sink) } catch { throw Self.convert(error, part: part) }
        return sink.bytes
    }

    func scanner(for part: String) throws(XLSXError) -> PartScanner {
        try PartScanner(bytes(of: part), part: part, limits: limits)
    }

    /// The relationships of a part by ID, or those of the package for an empty name.
    func relationships(of part: String) throws(XLSXError) -> [String: Relationship] {
        var folders = part.split(separator: "/").map(String.init)
        let name = folders.popLast() ?? ""
        let source = (folders + ["_rels", "\(name).rels"]).joined(separator: "/")
        guard contains(source) else { return [:] }
        var scanner = try scanner(for: source)
        try scanner.root("Relationships", in: [Self.relationshipNamespace])
        var result: [String: Relationship] = [:]
        while let element = try scanner.child() {
            guard element.namespace == Self.relationshipNamespace, element.local == "Relationship" else {
                throw scanner.invalid("unexpected element \(element.local)")
            }
            let id = try scanner.required("Id")
            let target = try scanner.required("Target")
            let type = try scanner.required("Type")
            let isExternal = scanner.attribute("TargetMode") == "External"
            guard result[id] == nil else { throw scanner.invalid("a relationship ID appears twice") }
            let prefix = Self.typePrefixes.first { type.hasPrefix($0) }
            var path: String?
            if !isExternal {
                path = Self.resolve(target, from: folders)
                if path == nil { throw scanner.invalid("a relationship has a target outside the file") }
            }
            result[id] = Relationship(type: prefix.map { String(type.dropFirst($0.count)) } ?? type, part: path)
            try scanner.skip()
        }
        try scanner.finish()
        return result
    }

    private mutating func readContentTypes() throws(XLSXError) {
        let part = "[Content_Types].xml"
        guard contains(part) else { throw XLSXError(.notAWorkbook, "the archive is not an Office file") }
        var scanner = try scanner(for: part)
        try scanner.root("Types", in: [Self.contentTypeNamespace])
        while let element = try scanner.child() {
            let type = try scanner.required("ContentType")
            switch element.local {
            case "Default": typesByExtension[Self.key(try scanner.required("Extension"))] = type
            case "Override":
                let name = try scanner.required("PartName")
                typesByPart[Self.key(name.hasPrefix("/") ? String(name.dropFirst()) : name)] = type
            default: throw scanner.invalid("unexpected element \(element.local)")
            }
            try scanner.skip()
        }
        try scanner.finish()
    }

    /// A target is relative to the folder of its source, or to the package if it starts with `/`.
    private static func resolve(_ target: String, from folders: [String]) -> String? {
        guard let target = target.removingPercentEncoding, !target.isEmpty else { return nil }
        var result = target.hasPrefix("/") ? [] : folders
        // A fragment names a place inside the part.
        for component in target.prefix(while: { $0 != "#" }).split(separator: "/") {
            switch component {
            case ".": continue
            case "..": if result.popLast() == nil { return nil }
            default: result.append(String(component))
            }
        }
        return result.joined(separator: "/")
    }

    private static func key(_ name: String) -> String {
        String(decoding: name.utf8.map { (0x41...0x5A).contains($0) ? $0 + 0x20 : $0 }, as: UTF8.self)
    }

    private static func convert(_ error: any Error, part: String?) -> XLSXError {
        if error is CancellationError { return XLSXError(.cancelled, "reading was cancelled") }
        guard let error = error as? ZIPError else {
            return XLSXError(.invalidArchive, "the archive cannot be read", part: part)
        }
        let code: XLSXError.Code =
            switch error.kind {
            case .limitExceeded: .limitExceeded
            case .unsupported: .unsupported
            default: .invalidArchive
            }
        return XLSXError(code, error.detail, part: part ?? error.path)
    }

    private struct ByteSink: ZIPEntrySink {
        var bytes: [UInt8] = []
        // The archive states the size, so it is only trusted up to a point.
        init(capacity: Int) { bytes.reserveCapacity(min(capacity, 16 << 20)) }
        mutating func write(_ piece: UnsafeRawBufferPointer) throws { bytes.append(contentsOf: piece) }
        mutating func abort() { bytes = [] }
    }
}
