// SPDX-License-Identifier: Apache-2.0
import Testing

@testable import XLSX

@Suite struct XMLScannerTests {
    /// A compact form of all events, or the reason of the failure.
    private func events(_ text: String, limits: XMLScanner.Limits = .init()) -> String {
        do throws(XMLScanner.Failure) {
            var scanner = try XMLScanner(Array(text.utf8), limits: limits)
            var result = ""
            while true {
                switch try scanner.next() {
                case .start(let name):
                    let attributes = scanner.attributes.map { " {\($0.name.namespace)}\($0.name.local)=\($0.value)" }
                    result += "<{\(name.namespace)}\(name.local)\(attributes.joined())>"
                case .text(let text): result += text
                case .end: result += "</>"
                case .endDocument: return result
                }
            }
        } catch { return "\(error.reason)" }
    }

    @Test func namespacesAreResolved() {
        #expect(
            events("<a xmlns='u' xmlns:p='v' b='1' p:b='2'><p:c/><d xmlns=''/></a>")
                == "<{u}a {}b=1 {v}b=2><{v}c></><{}d></></>")
        #expect(events("<p:a xmlns:p='1'><p:b xmlns:p='2'/><p:c/></p:a>") == "<{1}a><{2}b></><{1}c></></>")
    }

    @Test func textIsResolvedAndNormalized() {
        #expect(events("<a>&lt;&#65;&#x1F600;\r\nx\ry<![CDATA[<&]]>z</a>") == "<{}a><A😀\nx\ny<&z</>")
        #expect(events("<a b='x\n&#10;y'/>") == "<{}a {}b=x \ny></>")
        #expect(events("\u{FEFF}<?xml version='1.0' encoding='utf-8'?><!-- c --><a><?pi x?></a> \n") == "<{}a></>")
    }

    @Test(arguments: [
        "", " ", "<a>", "<a></b>", "<a/><b/>", "<a/>x", "x<a/>", "<a", "<a b/>", "<a b=c/>", "<a b='1'c='2'/>",
        "<a b='<'/>",
        "<a b='1' b='2'/>", "<a xmlns:p='u' xmlns:q='u' p:b='1' q:b='2'/>", "<p:a/>", "<a p:b='1'/>", "<a>&x;</a>",
        "<a>&amp</a>",
        "<a>&#0;</a>", "<a>&#xD800;</a>", "<a>&#+65;</a>", "<a>]]></a>", "<a>\u{1}</a>", "<a>\u{FFFF}</a>",
        "<a><!-- -- --></a>",
        "<a><![CDATA[</a>", "<1a/>", "<a:/>", "<a:b:c/>", " <?xml version='1.0'?><a/>", "<a xmlns:p=''/>",
        "<a xmlns:xml='u'/>",
        "<![CDATA[x]]><a/>", "<a></a", "</a>",
    ])
    func malformedDocumentsAreRefused(text: String) { #expect(events(text) == "malformed") }

    @Test func whatIsNotExpandedIsRefused() {
        #expect(events("<!DOCTYPE a [<!ENTITY e 'x'>]><a>&e;</a>") == "unsupported")
        #expect(events("<?xml version='1.0' encoding='ISO-8859-1'?><a/>") == "unsupported")
        #expect(events("<\0a\0/\0>\0") == "unsupported")
    }

    @Test func invalidUTF8IsRefused() throws {
        var scanner = try XMLScanner(Array("<a>".utf8) + [0xC3, 0x28] + Array("</a>".utf8))
        _ = try scanner.next()
        #expect(throws: XMLScanner.Failure.self) { try scanner.next() }
    }

    @Test func boundsHold() {
        let limits = XMLScanner.Limits(maxDepth: 3, maxAttributes: 2, maxTextBytes: 4)
        #expect(events("<a><a><a>1234</a></a></a>", limits: limits) == "<{}a><{}a><{}a>1234</></></>")
        #expect(events("<a><a><a><a/></a></a></a>", limits: limits) == "limit")
        #expect(events("<a b='1' c='2' d='3'/>", limits: limits) == "limit")
        #expect(events("<a>12345</a>", limits: limits) == "limit")
        #expect(events("<a>12&#51;<![CDATA[45]]></a>", limits: limits) == "limit")
    }

    @Test func failuresNameTheLine() throws {
        var scanner = try XMLScanner(Array("<a>\n\n<b></c></a>".utf8))
        do throws(XMLScanner.Failure) { while true { _ = try scanner.next() } } catch { #expect(error.line == 3) }
    }
}
