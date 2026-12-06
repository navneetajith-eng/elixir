import Testing
@testable import curse

@Suite("Palette contrast")
struct PaletteTests {
    @Test(arguments: ThemeMode.allCases)
    func inkPrimaryIsAAA(_ mode: ThemeMode) {
        let p = mode.palette
        for surface in [p.canvas, p.tile, p.recessed] {
            #expect(RGBA.contrast(p.inkPrimary, surface) >= 7, "\(mode) ink on \(surface)")
        }
    }

    @Test(arguments: ThemeMode.allCases)
    func primaryButtonTextIsAAA(_ mode: ThemeMode) {
        let p = mode.palette
        #expect(RGBA.contrast(p.ctaInk, p.ctaFill) >= 7)
        #expect(RGBA.contrast(p.selectedInk, p.selectedFill) >= 7)
    }

    @Test(arguments: ThemeMode.allCases)
    func goldTextReadsOnTheCanvas(_ mode: ThemeMode) {
        let p = mode.palette
        #expect(RGBA.contrast(p.hardwareInk, p.canvas) >= 4.5, "\(mode) gold text")
        // The same gold, only deeper: still the logo's hue, not a new colour.
        #expect(p.hardwareInk.r > p.hardwareInk.g && p.hardwareInk.g > p.hardwareInk.b)
    }

    /// Bare warp is fine yarn laid over the ground, so its tone is judged as it shows: blended onto the canvas, or
    /// onto navy for the woven moment. Maroon holds at least 2:1 on either ground and stays maroon.
    @Test(arguments: ThemeMode.allCases)
    func maroonWarpShowsOnItsGround(_ mode: ThemeMode) {
        let p = mode.palette
        for (ground, onDark) in [(p.canvas, false), (p.deepFill, true)] {
            let tone = p.warpTone(.red, onDark: onDark)
            let shown = ground.mixed(with: tone.alpha(1), tone.a)
            #expect(RGBA.contrast(shown, ground) >= 2, "\(mode) maroon warp, onDark \(onDark)")
            #expect(shown.r > shown.g && shown.r > shown.b, "\(mode) maroon warp keeps its hue")
        }
    }

    @Test func mixingMovesPartWayToTheOtherColour() {
        let navy = RGBA(hex: 0x091721), ivory = RGBA(hex: 0xF4EDE2)
        let close = { (x: RGBA, y: RGBA) in [x.r - y.r, x.g - y.g, x.b - y.b, x.a - y.a].allSatisfy { abs($0) < 1e-9 } }
        #expect(close(navy.mixed(with: ivory, 0), navy))
        #expect(close(navy.mixed(with: ivory, 1), ivory))
        #expect(abs(navy.mixed(with: ivory, 0.5).r - (navy.r + ivory.r) / 2) < 1e-9)
        #expect(close(navy.mixed(with: ivory, 2), ivory))
    }

    @Test(arguments: ThemeMode.allCases)
    func focalControlsMeetNonTextContrast(_ mode: ThemeMode) {
        let p = mode.palette
        // Active thumbs and filled dots sit in recessed wells: WCAG 1.4.11 asks for 3:1.
        #expect(RGBA.contrast(p.activeThumb, p.recessed) >= 3)
        #expect(RGBA.contrast(p.dotFilled, p.recessed) >= 3)
    }

    @Test(arguments: ThemeMode.allCases)
    func leadSplitPigmentsReadOnTiles(_ mode: ThemeMode) {
        let p = mode.palette
        // Split pigments mark cadence stitches and list dots. The first split's pigment must hold 3:1 on the tile,
        // and every theme needs at least two pigments that do.
        #expect(RGBA.contrast(p.pigment(at: 0), p.tile) >= 3, "\(mode) lead pigment")
        #expect(p.pigments.filter { RGBA.contrast($0, p.tile) >= 3 }.count >= 2, "\(mode) readable pigments")
    }

    @Test(arguments: ThemeMode.allCases)
    func loadTonesReadOnTheirGrounds(_ mode: ThemeMode) {
        let p = mode.palette
        // Weekly load colours a body figure drawn on the canvas, and stitch bars and a legend on the tile.
        for tone in [p.loadHigh, p.loadLow] {
            #expect(RGBA.contrast(tone, p.tile) >= 3, "\(mode) load tone on tile")
            #expect(RGBA.contrast(tone, p.canvas) >= 3, "\(mode) load tone on canvas")
        }
    }

    /// Dark mode's load scale is greys and gold, so its two ends are told apart by brightness alone.
    @Test func darkLoadScaleSeparatesByBrightness() {
        let p = ThemeMode.dark.palette
        #expect(RGBA.contrast(p.loadHigh, p.loadLow) >= 3)
    }

    @Test(arguments: ThemeMode.allCases)
    func mutedLabelsMeetAAOnRaisedSurfaces(_ mode: ThemeMode) {
        let p = mode.palette
        #expect(RGBA.contrast(p.inkMuted, p.canvas) >= 4.5, "\(mode) muted on canvas")
        #expect(RGBA.contrast(p.inkMuted, p.tile) >= 4.5, "\(mode) muted on tile")
    }

    /// A brass knob must read 3:1 in its track on its own, or else carry a frame-coloured rim that does.
    @Test(arguments: ThemeMode.allCases)
    func brassHardwareHoldsNonTextContrast(_ mode: ThemeMode) {
        let p = mode.palette
        if RGBA.contrast(p.hardware, p.recessed) < 3 {
            #expect(RGBA.contrast(p.frame, p.hardware) >= 3, "\(mode) rim against knob")
            #expect(RGBA.contrast(p.frame, p.recessed) >= 3, "\(mode) rim against track")
        }
        #expect(RGBA.contrast(p.hardware, p.frameSoft) >= 3, "\(mode) knob on an on-track")
    }
}

@Suite("Logo tokens")
struct SandTokenTests {
    /// The logo's cream and saffron gold, as drawn. Neither mode uses them at full strength.
    private let logoCream = RGBA(hex: 0xFAECE2), logoGold = RGBA(hex: 0xD58805)

    /// Light mode is ivory. The logo's maroon and navy appear in it as drawn; its gold is the antique gold.
    @Test func lightTokensAreTheLogoColoursOnIvory() {
        let p = ThemeMode.light.palette
        #expect(p.canvas == RGBA(hex: 0xF4EDE2))
        #expect(p.inkPrimary == RGBA(hex: 0x091721))
        #expect(p.ctaFill == RGBA(hex: 0x690404))
        #expect(p.pigments == [RGBA(hex: 0x690404), RGBA(hex: 0x091721), RGBA(hex: 0xB98B45)])
        #expect(p.hardware == RGBA(hex: 0xB98B45))
        #expect(p.barFill == p.tile)
        #expect(p.barRim == RGBA(hex: 0x690404))
    }

    /// Dark mode is charcoal. The logo's maroon and navy appear in it exactly as they do in light; its cream and
    /// gold are softened to parchment and antique gold.
    @Test func darkTokensAreTheLogoColoursSoftened() {
        let p = ThemeMode.dark.palette, light = ThemeMode.light.palette
        #expect(p.canvas == RGBA(hex: 0x1C1B1A))
        #expect(p.ctaFill == light.ctaFill)
        #expect(p.barFill == RGBA(hex: 0x091721))
        #expect(p.inkPrimary == RGBA(hex: 0xE4D8CC))
        #expect(p.hardware == RGBA(hex: 0xB98B45))
        #expect(p.accent == p.hardware)
        #expect(p.pigments.count == 3)
    }

    /// The softened cream and gold must be quieter than the logo's own, never brighter.
    @Test func darkInkAndGoldAreNoBrighterThanTheLogo() {
        let p = ThemeMode.dark.palette
        #expect(RGBA.contrast(p.inkPrimary, p.canvas) < RGBA.contrast(logoCream, p.canvas))
        #expect(RGBA.contrast(p.hardware, p.canvas) < RGBA.contrast(logoGold, p.canvas))
    }

    /// One gold across both modes, and a light ground that is less pink than the logo's cream.
    @Test func lightGroundAndGoldAreSoftenedToMatchDark() {
        let p = ThemeMode.light.palette
        #expect(p.hardware == ThemeMode.dark.palette.hardware)
        #expect(p.canvas.r - p.canvas.b < logoCream.r - logoCream.b)
    }

    /// Titles and Arabic captions are set in the accent; it must read as text on the ground and on tiles.
    @Test(arguments: ThemeMode.allCases)
    func accentReadsAsText(_ mode: ThemeMode) {
        let p = mode.palette
        #expect(RGBA.contrast(p.accent, p.canvas) >= 4.5, "\(mode) accent on canvas")
        #expect(RGBA.contrast(p.accent, p.tile) >= 4.5, "\(mode) accent on tile")
    }

    @Test(arguments: ThemeMode.allCases)
    func tabBarIconsReadOnTheBar(_ mode: ThemeMode) {
        let p = mode.palette
        #expect(RGBA.contrast(p.barInk, p.barFill) >= 7)
        #expect(RGBA.contrast(p.barSelectedInk, p.barSelectedFill) >= 4.5)
        #expect(RGBA.contrast(p.barSelectedFill, p.barFill) >= 3)
    }

    /// The tab capsule floating over the canvas, and the slider bead on its track, are each bounded by their fill or
    /// by their rim, whichever the mode makes the stronger edge.
    @Test(arguments: ThemeMode.allCases)
    func capsuleAndBeadHaveAVisibleEdge(_ mode: ThemeMode) {
        let p = mode.palette
        #expect(max(RGBA.contrast(p.barFill, p.canvas), RGBA.contrast(p.barRim, p.canvas)) >= 3, "\(mode) capsule")
        #expect(max(RGBA.contrast(p.ctaFill, p.recessed), RGBA.contrast(p.hardware, p.recessed)) >= 3, "\(mode) bead")
        #expect(RGBA.contrast(p.ctaInk, p.ctaFill) >= 4.5, "\(mode) bead diamond")
    }

    /// Stat cards: cream and gold on the navy card, navy on the gold card.
    @Test(arguments: ThemeMode.allCases)
    func statCardsReadOnTheirGrounds(_ mode: ThemeMode) {
        let p = mode.palette
        #expect(RGBA.contrast(p.deepInk, p.deepFill) >= 7, "\(mode) value on navy")
        #expect(RGBA.contrast(p.hardware, p.deepFill) >= 3, "\(mode) motif on navy")
        #expect(RGBA.contrast(p.deepFill, p.hardware) >= 4.5, "\(mode) value on gold")
    }

    /// The sadu runner: its dark and maroon yarns read against the pale one, and its gold against the dark.
    @Test(arguments: ThemeMode.allCases)
    func saduYarnsReadAgainstEachOther(_ mode: ThemeMode) {
        let p = mode.palette
        #expect(RGBA.contrast(p.yarn(.dark), p.yarn(.pale)) >= 7, "\(mode) motif on panel")
        #expect(RGBA.contrast(p.yarn(.red), p.yarn(.pale)) >= 4.5, "\(mode) maroon stripe")
        #expect(RGBA.contrast(p.yarn(.gold), p.yarn(.dark)) >= 3, "\(mode) gold beside dark")
    }

    @Test(arguments: ThemeMode.allCases)
    func raisedShadowRadius(_ mode: ThemeMode) {
        #expect(mode.palette.shadowRadius == 6)
    }

    @Test func appearanceResolvesAgainstTheSystem() {
        #expect(Appearance.system.resolve(system: .dark) == .dark)
        #expect(Appearance.system.resolve(system: .light) == .light)
        #expect(Appearance.light.resolve(system: .dark) == .light)
        #expect(Appearance.dark.resolve(system: .light) == .dark)
    }
}

@Suite("Bilingual dictionary")
struct LexiconTests {
    @Test func usesOnlyTheVerifiedPairings() {
        #expect(Lexicon.brand.arabic == "الإكسير")
        #expect(Lexicon.startSession.arabic == "ابدأ الجلسة")
        #expect(Lexicon.restTimer.arabic == "مؤقت الراحة")
        #expect(Lexicon.rir.arabic == "التكرارات الاحتياطية")
        #expect(Lexicon.sets.arabic == "المجموعات")
        #expect(Lexicon.history.arabic == "السجل")
        #expect(Lexicon.goodEvening.arabic == "مساء الخير")
        #expect(Lexicon.sessionInProgress.arabic == "جلسة جارية")
        #expect(Lexicon.clockIn.arabic == "تسجيل الحضور")
        #expect(Lexicon.muscleLoad.arabic == "حمل العضلات")
        #expect(Lexicon.weeklyVolume.arabic == "حجم الأسبوع")
        #expect(Lexicon.notTrained.arabic == "غير مُدرَّب")
        #expect(Lexicon.bodyWeight.arabic == "وزن الجسم")
        #expect(Lexicon.food.arabic == "الطعام")
        #expect(Lexicon.calories.arabic == "السعرات الحرارية")
        #expect(Lexicon.macros.arabic == "العناصر الغذائية")
        #expect(Lexicon.protein.arabic == "البروتين")
        #expect(Lexicon.carbs.arabic == "الكربوهيدرات")
        #expect(Lexicon.fat.arabic == "الدهون")
        #expect(Lexicon.breakfast.arabic == "الفطور")
        #expect(Lexicon.lunch.arabic == "الغداء")
        #expect(Lexicon.snacks.arabic == "الوجبات الخفيفة")
        #expect(Lexicon.dinner.arabic == "العشاء")
        #expect(Lexicon.scan.arabic == "مسح ضوئي")
        #expect(Lexicon.tray.arabic == "الصينية")
        #expect(Lexicon.yourTray.arabic == "صينيتك")
        #expect(Lexicon.allCases.count == 67)
    }

    @Test(arguments: Lexicon.allCases)
    func everyTermHasEnglishAndArabicScript(_ term: Lexicon) {
        #expect(!term.english.isEmpty)
        #expect(term.arabic.unicodeScalars.contains { (0x0600...0x06FF).contains($0.value) })
    }
}
