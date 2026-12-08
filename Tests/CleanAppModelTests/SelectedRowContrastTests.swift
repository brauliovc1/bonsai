import CleanAppModel
import Testing

/// What keeps a selected row readable at WCAG AA (4.5:1 for words), in light and dark: on a selected row a chip or a
/// badge sits on an opaque pill (its tint over the opaque card colour), and quiet words off the selection use the
/// palette's secondary text. The selection's own colours are the system's (its accent selection, white words), so
/// they are measured in the app, not here.
@Suite("Selected rows: contrast of chips, badges and quiet words")
struct SelectedRowContrastTests {
    /// The tones a list or table row can show as a chip or badge. Red is for destructive buttons and very low space
    /// only, never a row's status.
    static let rowTones: [StatusTone] = [.green, .orange, .blue, .grey]

    @Test func theRatioIsWCAGs() {
        #expect(Contrast.ratio(0x000000, 0xFFFFFF) == 21)
        #expect(Contrast.ratio(0xFFFFFF, 0x000000) == 21)
        #expect(Contrast.ratio(0x777777, 0x777777) == 1)
        // The lightest grey that clears 4.5:1 on white.
        #expect(abs(Contrast.ratio(0x767676, 0xFFFFFF) - 4.54) < 0.01)
    }

    @Test func blendingLaysOneColourOverAnother() {
        #expect(Contrast.blend(0xFFFFFF, alpha: 0, over: 0x123456) == 0x123456)
        #expect(Contrast.blend(0xFFFFFF, alpha: 1, over: 0x123456) == 0xFFFFFF)
        #expect(Contrast.blend(0xFFFFFF, alpha: 0.5, over: 0x000000) == 0x808080)
    }

    @Test(arguments: rowTones)
    func aChipOrBadgeReadsOnItsPillInASelectedRow(_ tone: StatusTone) {
        for dark in [false, true] {
            let words = tone.words.value(dark: dark)
            let alpha = dark ? StatusTone.tintAlpha.dark : StatusTone.tintAlpha.light
            let pill = Contrast.blend(words, alpha: alpha, over: SurfaceColors.cardOpaque.value(dark: dark))
            let ratio = Contrast.ratio(words, pill)
            #expect(ratio >= 4.5, "\(tone) on its pill in \(dark ? "dark" : "light") mode: \(ratio)")
        }
    }

    @Test func aWorktreeKindBadgeReadsOnItsPill() {
        for dark in [false, true] {
            let words = SurfaceColors.secondaryText.value(dark: dark)
            let pill = Contrast.blend(words, alpha: SurfaceColors.neutralBadgeAlpha,
                                      over: SurfaceColors.cardOpaque.value(dark: dark))
            let ratio = Contrast.ratio(words, pill)
            #expect(ratio >= 4.5, "kind badge in \(dark ? "dark" : "light") mode: \(ratio)")
        }
    }

    @Test func quietWordsReadOnACard() {
        for dark in [false, true] {
            let ratio = Contrast.ratio(SurfaceColors.secondaryText.value(dark: dark), SurfaceColors.cardOpaque.value(dark: dark))
            #expect(ratio >= 4.5, "secondary text on a card in \(dark ? "dark" : "light") mode: \(ratio)")
        }
    }
}
