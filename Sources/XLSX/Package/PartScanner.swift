// SPDX-License-Identifier: Apache-2.0

/// Walks through the XML of one part and turns failures into errors with their place.
struct PartScanner {
    private static let compatibility = "http://schemas.openxmlformats.org/markup-compatibility/2006"

    let part: String
    var sheet: String?
    var cell: XLSXCellReference?
    private var xml: XMLScanner

    init(_ bytes: [UInt8], part: String, limits: XLSXLimits) throws(XLSXError) {
        self.part = part
        do throws(XMLScanner.Failure) {
            xml = try XMLScanner(bytes, limits: .init(maxTextBytes: limits.maxTextBytes))
        } catch {
            throw XLSXError(.unsupported, error.message, part: part, line: error.line)
        }
    }

    mutating func root(_ local: String, in namespaces: [String]) throws(XLSXError) {
        guard case .start(let name) = try event(), name.local == local, namespaces.contains(name.namespace) else {
            throw invalid("the part does not start with \(local)")
        }
        // The writer says that a reader without these extensions must not open the part.
        if attribute("MustUnderstand", in: Self.compatibility) != nil {
            throw error(.unsupported, "the part requires an extension of the format")
        }
    }

    /// The next element inside the current one. Nil, after reading the end, if there is none.
    /// Text between elements must be white space.
    mutating func child() throws(XLSXError) -> XMLScanner.Name? {
        while true {
            switch try event() {
            case .start(let name): return name
            case .end, .endDocument: return nil
            case .text(let text):
                guard text.utf8.allSatisfy({ $0 <= 0x20 }) else { throw invalid("unexpected text between elements") }
            }
        }
    }

    /// Reads to the end of the part after its root element was closed.
    mutating func finish() throws(XLSXError) {
        guard case .endDocument = try event() else { throw invalid("unexpected content after the root element") }
    }

    mutating func text() throws(XLSXError) -> String {
        do throws(XMLScanner.Failure) { return try xml.elementText() } catch { throw convert(error) }
    }

    mutating func skip() throws(XLSXError) {
        do throws(XMLScanner.Failure) { try xml.skipElement() } catch { throw convert(error) }
    }

    func attribute(_ local: String, in namespace: String = "") -> String? { xml.attribute(local, in: namespace) }

    func required(_ local: String) throws(XLSXError) -> String {
        guard let value = attribute(local) else { throw invalid("the attribute \(local) is missing") }
        return value
    }

    func integer(_ local: String) throws(XLSXError) -> Int? {
        guard let text = attribute(local) else { return nil }
        guard text.utf8.allSatisfy({ (0x30...0x39).contains($0) }), let value = Int(text) else {
            throw invalid("the attribute \(local) is not a whole number")
        }
        return value
    }

    func boolean(_ local: String) throws(XLSXError) -> Bool? {
        switch attribute(local) {
        case nil: return nil
        case "1", "true": return true
        case "0", "false": return false
        default: throw invalid("the attribute \(local) is not a boolean")
        }
    }

    func invalid(_ message: String) -> XLSXError { error(.invalidStructure, message) }

    func error(_ code: XLSXError.Code, _ message: String) -> XLSXError {
        XLSXError(code, message, part: part, line: xml.malformed("").line, sheet: sheet, cell: cell)
    }

    private mutating func event() throws(XLSXError) -> XMLScanner.Event {
        do throws(XMLScanner.Failure) { return try xml.next() } catch { throw convert(error) }
    }

    private func convert(_ failure: XMLScanner.Failure) -> XLSXError {
        let code: XLSXError.Code =
            switch failure.reason {
            case .malformed: .malformedXML
            case .unsupported: .unsupported
            case .limit: .limitExceeded
            }
        return XLSXError(code, failure.message, part: part, line: failure.line, sheet: sheet, cell: cell)
    }
}
