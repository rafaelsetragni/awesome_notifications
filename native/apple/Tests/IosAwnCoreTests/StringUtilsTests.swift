import XCTest
@testable import IosAwnCore

final class StringUtilsTests: XCTestCase {

    private let stringUtils = StringUtils.shared

    func testPlainTextReadsTheHtmlAsShown() {
        XCTAssertEqual(stringUtils.plainText(fromHtml: "<b>Bold</b> and <i>italic</i>"), "Bold and italic")
        XCTAssertEqual(stringUtils.plainText(fromHtml: "one<br>two<BR/>three<br />four"), "one\ntwo\nthree\nfour")
        XCTAssertEqual(stringUtils.plainText(fromHtml: "<p>first</p><p>second</P>"), "first\nsecond\n")
        XCTAssertEqual(stringUtils.plainText(fromHtml: "Tom &amp; Jerry &lt;3 &quot;hi&quot; &#39;x&apos;&nbsp;!"), "Tom & Jerry <3 \"hi\" 'x' !")
        XCTAssertEqual(stringUtils.plainText(fromHtml: "&amp;lt; stays"), "&lt; stays")
        XCTAssertEqual(stringUtils.plainText(fromHtml: "2 < 3 and 5 > 4"), "2 < 3 and 5 > 4")
        XCTAssertEqual(stringUtils.plainText(fromHtml: "open <b never closes"), "open <b never closes")
        XCTAssertEqual(stringUtils.plainText(fromHtml: "<!-- note -->text &unknown;"), "text &unknown;")
        XCTAssertEqual(stringUtils.plainText(fromHtml: "no tags"), "no tags")
    }

    func testNilIsEmpty() {
        XCTAssertTrue(stringUtils.isNullOrEmpty(nil))
    }

    func testEmptyStringIsEmpty() {
        XCTAssertTrue(stringUtils.isNullOrEmpty(""))
    }

    func testWhitespaceOnlyIsEmpty() {
        XCTAssertTrue(stringUtils.isNullOrEmpty("   "))
        XCTAssertTrue(stringUtils.isNullOrEmpty("\n\t "))
    }

    func testNonEmptyIsNotEmpty() {
        XCTAssertFalse(stringUtils.isNullOrEmpty("hello"))
        XCTAssertFalse(stringUtils.isNullOrEmpty("  x  "))
    }
}
