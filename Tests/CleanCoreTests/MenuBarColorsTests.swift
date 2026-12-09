@testable import CleanCore
import CleanTestSupport
import Foundation
import Testing

@Suite("Menu-bar colours")
struct MenuBarColorsTests {
    @Test func standardIsTheMenuBarsOwnThenOrangeThenRed() {
        #expect(Settings().menuBarColors == .standard)
        #expect(MenuBarColors.standard[.normal] == .menuBar)
        #expect(MenuBarColors.standard[.low] == .named(.orange))
        #expect(MenuBarColors.standard[.veryLow] == .named(.red))
    }

    @Test func colourTextRoundTrips() {
        for color: MenuBarColor in [.menuBar, .named(.green), .custom("#1E90FF")] {
            #expect(MenuBarColor(text: color.text) == color)
        }
        #expect(MenuBarColor(text: "#1e90ff") == .custom("#1E90FF"), "hex is kept in upper case")
        for bad in ["", "sparkly", "#12345", "#1234567", "#GG0000", "1E90FF0"] {
            #expect(MenuBarColor(text: bad) == nil, "\(bad)")
        }
        #expect(MenuBarColor(red: 1, green: 0.5, blue: 0) == .custom("#FF8000"))
        let rgb = MenuBarColor.custom("#FF8000").rgb
        #expect(rgb?.red == 1 && rgb?.blue == 0)
        #expect(MenuBarColor.named(.orange).rgb == nil && MenuBarColor.Named.orange.title == "Orange")
    }

    @Test func savedAndReadAndAnUnknownColourKeepsItsStandard() throws {
        let folder = try TemporaryDirectory()
        defer { folder.remove() }
        let store = SettingsStore(directory: folder.url)
        let colors = MenuBarColors(normal: .custom("#22AA44"), low: .menuBar, veryLow: .named(.purple))
        try store.save(Settings(menuBarColors: colors))
        #expect(try store.load().menuBarColors == colors)
        let text = try String(contentsOf: store.fileURL, encoding: .utf8)
        #expect(text.contains(#""low" : "menuBar""#) && text.contains(##""normal" : "#22AA44""##))

        try Data(#"{"menuBarColors": {"low": "sparkly", "veryLow": "blue"}}"#.utf8).write(to: store.fileURL)
        #expect(try store.load().menuBarColors == MenuBarColors(veryLow: .named(.blue)),
                "an unknown colour and a missing level keep their standard colours")
    }
}
