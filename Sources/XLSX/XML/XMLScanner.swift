// SPDX-License-Identifier: Apache-2.0

/// A strict, bounded pull parser for namespaced XML 1.0 in UTF-8.
///
/// It knows nothing about workbooks. It accepts only what it fully understands: a document type declaration, an
/// undeclared entity, an unbound prefix or a document that ends early is an error, never a guess.
///
/// Names are checked for the ASCII rules of XML; every character above U+007F is accepted in a name.
struct XMLScanner {
    struct Limits: Sendable {
        var maxDepth = 64
        var maxAttributes = 256
        /// The bytes of one run of text or one attribute value, after references are resolved.
        var maxTextBytes = 1 << 20
    }

    struct Failure: Error {
        enum Reason { case malformed, unsupported, limit }
        let reason: Reason
        let message: String
        let line: Int
    }

    struct Name: Hashable {
        /// Empty for no namespace.
        let namespace: String
        let local: String
    }

    struct Attribute {
        let name: Name
        let value: String
    }

    enum Event {
        /// The attributes are in ``XMLScanner/attributes`` until the next call.
        case start(Name)
        case text(String)
        case end
        case endDocument
    }

    private struct Open {
        let rawName: Range<Int>
        let bindings: Int
    }

    private let bytes: [UInt8]
    private let limits: Limits
    private var position = 0
    private var open: [Open] = []
    private var bindings: [(prefix: String, uri: String)] = [("xml", "http://www.w3.org/XML/1998/namespace")]
    private var pendingEnd = false
    private var sawRoot = false
    private(set) var attributes: [Attribute] = []

    /// The number of open elements, the current one included.
    var depth: Int { open.count }

    init(_ bytes: [UInt8], limits: Limits = Limits()) throws(Failure) {
        self.bytes = bytes
        self.limits = limits
        if bytes.starts(with: [0xFE, 0xFF]) || bytes.starts(with: [0xFF, 0xFE]) || bytes.prefix(4).contains(0) {
            throw Failure(reason: .unsupported, message: "only UTF-8 is supported", line: 1)
        }
        if bytes.starts(with: [0xEF, 0xBB, 0xBF]) { position = 3 }
        if starts("<?xml"), position + 5 < bytes.count, Self.isSpace(bytes[position + 5]) { try declaration() }
    }

    /// An attribute without a namespace.
    func attribute(_ local: String) -> String? { attribute(local, in: "") }

    func attribute(_ local: String, in namespace: String) -> String? {
        for attribute in attributes where attribute.name.local == local && attribute.name.namespace == namespace {
            return attribute.value
        }
        return nil
    }

    mutating func next() throws(Failure) -> Event {
        if pendingEnd {
            pendingEnd = false
            attributes.removeAll(keepingCapacity: true)
            close()
            return .end
        }
        attributes.removeAll(keepingCapacity: true)
        while true {
            guard position < bytes.count else {
                guard open.isEmpty else { throw malformed("the document ends inside an element") }
                guard sawRoot else { throw malformed("the document has no root element") }
                return .endDocument
            }
            if bytes[position] != UInt8(ascii: "<") || starts("<![CDATA[") {
                let text = try text()
                if open.isEmpty {
                    guard text.utf8.allSatisfy(Self.isSpace) else { throw malformed("text outside the root element") }
                    continue
                }
                if text.isEmpty { continue }
                return .text(text)
            }
            if starts("<!--") {
                try comment()
                continue
            }
            if starts("<?") {
                try processingInstruction()
                continue
            }
            if starts("<!") { throw failure(.unsupported, "document type declarations are not accepted") }
            if starts("</") {
                try endTag()
                return .end
            }
            return .start(try startTag())
        }
    }

    /// Reads up to the end of the current element and drops its content.
    mutating func skipElement() throws(Failure) {
        let target = depth - 1
        while depth > target { _ = try next() }
    }

    /// The text of the current element, which must not contain elements. Reads its end.
    mutating func elementText() throws(Failure) -> String {
        var result = ""
        while true {
            switch try next() {
            case .text(let text):
                guard result.utf8.count + text.utf8.count <= limits.maxTextBytes else {
                    throw failure(.limit, "a text exceeds \(limits.maxTextBytes) bytes")
                }
                if result.isEmpty { result = text } else { result += text }
            case .end: return result
            case .start(let name): throw malformed("unexpected element \(name.local) in text")
            case .endDocument: throw malformed("the document ends inside an element")
            }
        }
    }

    func malformed(_ message: String) -> Failure { failure(.malformed, message) }

    func failure(_ reason: Failure.Reason, _ message: String) -> Failure {
        var line = 1
        for byte in bytes[..<min(position, bytes.count)] where byte == 0x0A { line += 1 }
        return Failure(reason: reason, message: message, line: line)
    }

    // MARK: Markup

    private mutating func startTag() throws(Failure) -> Name {
        guard !(open.isEmpty && sawRoot) else { throw malformed("more than one root element") }
        guard open.count < limits.maxDepth else {
            throw failure(.limit, "elements are nested deeper than \(limits.maxDepth)")
        }
        sawRoot = true
        position += 1
        let rawName = try name()
        let outerBindings = bindings.count
        var raw: [(name: Range<Int>, value: String)] = []
        while true {
            let hadSpace = skipSpace()
            guard position < bytes.count else { throw malformed("the document ends inside a tag") }
            if bytes[position] == UInt8(ascii: ">") {
                position += 1
                break
            }
            if starts("/>") {
                position += 2
                pendingEnd = true
                break
            }
            guard hadSpace else { throw malformed("attributes must be separated by white space") }
            guard raw.count < limits.maxAttributes else {
                throw failure(.limit, "an element has more than \(limits.maxAttributes) attributes")
            }
            let attributeName = try name()
            skipSpace()
            guard position < bytes.count, bytes[position] == UInt8(ascii: "=") else {
                throw malformed("an attribute has no value")
            }
            position += 1
            skipSpace()
            let value = try attributeValue()
            if let prefix = declaredPrefix(attributeName) {
                try bind(prefix, to: value, since: outerBindings)
            } else {
                raw.append((attributeName, value))
            }
        }
        for item in raw {
            let (prefix, local) = split(item.name)
            let resolved = Name(namespace: prefix.isEmpty ? "" : try resolve(prefix), local: local)
            guard !attributes.contains(where: { $0.name == resolved }) else {
                throw malformed("the attribute \(local) appears twice")
            }
            attributes.append(Attribute(name: resolved, value: item.value))
        }
        open.append(Open(rawName: rawName, bindings: outerBindings))
        let (prefix, local) = split(rawName)
        return Name(namespace: try resolve(prefix), local: local)
    }

    private mutating func endTag() throws(Failure) {
        position += 2
        let rawName = try name()
        skipSpace()
        guard position < bytes.count, bytes[position] == UInt8(ascii: ">") else {
            throw malformed("an end tag is not closed")
        }
        position += 1
        guard let element = open.last, bytes[element.rawName].elementsEqual(bytes[rawName]) else {
            throw malformed("an end tag does not match its start tag")
        }
        close()
    }

    private mutating func close() {
        if let element = open.popLast() { bindings.removeSubrange(element.bindings...) }
    }

    private mutating func declaration() throws(Failure) {
        let start = position
        guard let end = find("?>", from: position) else { throw malformed("the XML declaration is not closed") }
        let text = String(decoding: bytes[start..<end], as: UTF8.self).lowercased()
        position = end + 2
        if let range = text.firstRange(of: "encoding") {
            let value = text[range.upperBound...].drop { " \t\r\n=\"'".contains($0) }.prefix { !"\"'".contains($0) }
            guard value == "utf-8" || value == "utf8" || value == "us-ascii" else {
                throw failure(.unsupported, "only UTF-8 is supported")
            }
        }
    }

    private mutating func comment() throws(Failure) {
        guard let end = find("--", from: position + 4) else { throw malformed("a comment is not closed") }
        guard end + 2 < bytes.count, bytes[end + 2] == UInt8(ascii: ">") else {
            throw malformed("a comment contains \"--\"")
        }
        position = end + 3
    }

    private mutating func processingInstruction() throws(Failure) {
        position += 2
        let target = try name()
        guard String(decoding: bytes[target], as: UTF8.self).lowercased() != "xml" else {
            throw malformed("the XML declaration is not at the start")
        }
        guard let end = find("?>", from: position) else { throw malformed("a processing instruction is not closed") }
        position = end + 2
    }

    // MARK: Names and namespaces

    private mutating func name() throws(Failure) -> Range<Int> {
        let start = position
        var colons = 0
        while position < bytes.count {
            let byte = bytes[position]
            if byte == UInt8(ascii: ":") {
                colons += 1
            } else if !Self.isNameByte(byte) {
                break
            }
            position += 1
        }
        let range = start..<position
        guard let first = range.first, Self.isNameStart(bytes[first]), colons <= 1,
            bytes[position - 1] != UInt8(ascii: ":")
        else { throw malformed("a name is not valid") }
        if colons == 1, let colon = bytes[range].firstIndex(of: UInt8(ascii: ":")), !Self.isNameStart(bytes[colon + 1])
        {
            throw malformed("a name is not valid")
        }
        guard String(validating: bytes[range], as: UTF8.self) != nil else {
            throw malformed("a name is not valid UTF-8")
        }
        return range
    }

    private func split(_ range: Range<Int>) -> (prefix: String, local: String) {
        guard let colon = bytes[range].firstIndex(of: UInt8(ascii: ":")) else {
            return ("", String(decoding: bytes[range], as: UTF8.self))
        }
        return (
            String(decoding: bytes[range.lowerBound..<colon], as: UTF8.self),
            String(decoding: bytes[(colon + 1)..<range.upperBound], as: UTF8.self)
        )
    }

    /// The prefix that a namespace declaration binds, empty for the default one. Nil for any other attribute.
    private func declaredPrefix(_ range: Range<Int>) -> String? {
        guard bytes[range.lowerBound] == UInt8(ascii: "x") else { return nil }
        let (prefix, local) = split(range)
        if prefix.isEmpty { return local == "xmlns" ? "" : nil }
        return prefix == "xmlns" ? local : nil
    }

    private mutating func bind(_ prefix: String, to uri: String, since start: Int) throws(Failure) {
        guard prefix != "xml", prefix != "xmlns", prefix.isEmpty || !uri.isEmpty else {
            throw malformed("a namespace declaration is not valid")
        }
        guard !bindings[start...].contains(where: { $0.prefix == prefix }) else {
            throw malformed("a namespace prefix is declared twice")
        }
        bindings.append((prefix, uri))
    }

    private func resolve(_ prefix: String) throws(Failure) -> String {
        for binding in bindings.reversed() where binding.prefix == prefix { return binding.uri }
        guard prefix.isEmpty else { throw malformed("the prefix \(prefix) is not declared") }
        return ""
    }

    // MARK: Text

    /// Character data and CDATA sections up to the next other markup.
    private mutating func text() throws(Failure) -> String {
        var result = ""
        while position < bytes.count {
            if starts("<![CDATA[") {
                guard !open.isEmpty else { throw malformed("text outside the root element") }
                let start = position + 9
                guard let end = find("]]>", from: start) else { throw malformed("a CDATA section is not closed") }
                try append(start..<end, to: &result)
                position = end + 3
            } else if bytes[position] == UInt8(ascii: "<") {
                break
            } else if bytes[position] == UInt8(ascii: "&") {
                result.unicodeScalars.append(try reference())
            } else {
                let start = position
                while position < bytes.count, bytes[position] != UInt8(ascii: "<"), bytes[position] != UInt8(ascii: "&")
                {
                    if bytes[position] == UInt8(ascii: "]"), starts("]]>") {
                        throw malformed("\"]]>\" is not allowed in text")
                    }
                    position += 1
                }
                try append(start..<position, to: &result)
            }
            guard result.utf8.count <= limits.maxTextBytes else {
                throw failure(.limit, "a text exceeds \(limits.maxTextBytes) bytes")
            }
        }
        return result
    }

    private mutating func attributeValue() throws(Failure) -> String {
        guard position < bytes.count, bytes[position] == UInt8(ascii: "\"") || bytes[position] == UInt8(ascii: "'")
        else {
            throw malformed("an attribute value is not quoted")
        }
        let quote = bytes[position]
        position += 1
        var result = ""
        while true {
            let start = position
            while position < bytes.count, bytes[position] != quote, bytes[position] != UInt8(ascii: "&") {
                guard bytes[position] != UInt8(ascii: "<") else {
                    throw malformed("\"<\" is not allowed in an attribute")
                }
                position += 1
            }
            guard position < bytes.count else { throw malformed("the document ends inside a tag") }
            if start < position { try append(start..<position, to: &result, inAttribute: true) }
            guard result.utf8.count <= limits.maxTextBytes else {
                throw failure(.limit, "an attribute exceeds \(limits.maxTextBytes) bytes")
            }
            if bytes[position] == quote {
                position += 1
                return result
            }
            result.unicodeScalars.append(try reference())
        }
    }

    /// Appends checked characters. Line ends become LF; in an attribute, white space becomes spaces.
    private func append(_ range: Range<Int>, to result: inout String, inAttribute: Bool = false) throws(Failure) {
        var rewrite = false
        for index in range {
            let byte = bytes[index]
            if byte < 0x20 {
                guard byte == 0x09 || byte == 0x0A || byte == 0x0D else {
                    throw malformed("a control character in text")
                }
                if byte == 0x0D || inAttribute { rewrite = true }
            } else if byte == 0xEF, index + 2 < range.upperBound, bytes[index + 1] == 0xBF, bytes[index + 2] >= 0xBE {
                throw malformed("a character that XML does not allow")
            }
        }
        let piece: String?
        if rewrite {
            var copy: [UInt8] = []
            copy.reserveCapacity(range.count)
            for index in range {
                let byte = bytes[index]
                if byte == 0x0A, index > range.lowerBound, bytes[index - 1] == 0x0D { continue }
                copy.append(byte < 0x20 ? (inAttribute ? 0x20 : (byte == 0x0D ? 0x0A : byte)) : byte)
            }
            piece = String(validating: copy, as: UTF8.self)
        } else {
            piece = String(validating: bytes[range], as: UTF8.self)
        }
        guard let piece else { throw malformed("the text is not valid UTF-8") }
        if result.isEmpty { result = piece } else { result += piece }
    }

    private mutating func reference() throws(Failure) -> Unicode.Scalar {
        // The longest reference with a meaning is `&#x10FFFF;`; leading zeros get some room.
        let window = bytes[position..<min(position + 24, bytes.count)]
        guard let end = window.firstIndex(of: UInt8(ascii: ";")) else { throw malformed("a reference is not closed") }
        let body = bytes[(position + 1)..<end]
        let scalar: Unicode.Scalar?
        switch String(decoding: body, as: UTF8.self) {
        case "amp": scalar = "&"
        case "lt": scalar = "<"
        case "gt": scalar = ">"
        case "quot": scalar = "\""
        case "apos": scalar = "'"
        default:
            guard body.first == UInt8(ascii: "#") else { throw malformed("an entity is not declared") }
            let isHex = body.dropFirst().first == UInt8(ascii: "x")
            let digits = body.dropFirst(isHex ? 2 : 1)
            guard digits.first != UInt8(ascii: "+"), digits.first != UInt8(ascii: "-") else {
                throw malformed("a character reference is not valid")
            }
            scalar = UInt32(String(decoding: digits, as: UTF8.self), radix: isHex ? 16 : 10).flatMap(
                Unicode.Scalar.init)
        }
        guard let scalar, scalar.value >= 0x20 || [0x09, 0x0A, 0x0D].contains(scalar.value),
            scalar.value != 0xFFFE, scalar.value != 0xFFFF
        else { throw malformed("a character reference is not valid") }
        position = end + 1
        return scalar
    }

    // MARK: Bytes

    private func starts(_ text: StaticString) -> Bool { matches(text, at: position) }

    private func matches(_ text: StaticString, at start: Int) -> Bool {
        let count = text.utf8CodeUnitCount
        guard start + count <= bytes.count else { return false }
        for offset in 0..<count where bytes[start + offset] != text.utf8Start[offset] { return false }
        return true
    }

    private func find(_ text: StaticString, from start: Int) -> Int? {
        var index = start
        while index < bytes.count {
            if matches(text, at: index) { return index }
            index += 1
        }
        return nil
    }

    @discardableResult
    private mutating func skipSpace() -> Bool {
        let start = position
        while position < bytes.count, Self.isSpace(bytes[position]) { position += 1 }
        return position > start
    }

    private static func isSpace(_ byte: UInt8) -> Bool { byte == 0x20 || byte == 0x0A || byte == 0x0D || byte == 0x09 }

    private static func isNameStart(_ byte: UInt8) -> Bool {
        (0x61...0x7A).contains(byte) || (0x41...0x5A).contains(byte) || byte == 0x5F || byte >= 0x80
    }

    private static func isNameByte(_ byte: UInt8) -> Bool {
        isNameStart(byte) || (0x30...0x39).contains(byte) || byte == 0x2D || byte == 0x2E
    }
}
