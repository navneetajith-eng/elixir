import Foundation
import Testing
@testable import curse

@Suite("Food scan")
struct FoodScanTests {
    private let yogurt = Per100g(kcal: 94, protein: 10, carbs: 3.5, fat: 4.7)!

    @Test func per100gRejectsImpossibleFood() {
        #expect(Per100g(kcal: 901, protein: 0, carbs: 0, fat: 100) == nil)
        #expect(Per100g(kcal: 400, protein: 60, carbs: 30, fat: 20) == nil)
        #expect(Per100g(kcal: -1, protein: 0, carbs: 0, fat: 0) == nil)
        #expect(Per100g(kcal: .nan, protein: 0, carbs: 0, fat: 0) == nil)
        let scaled = Per100g(kcal: 160, protein: 17, carbs: 6, fat: 8, perGrams: 170)
        #expect(scaled.map { abs($0.kcal - 94.1) < 0.1 } == true)
        #expect(Per100g(kcal: 160, protein: 17, carbs: 6, fat: 8, perGrams: 0) == nil)
    }

    @Test func trayItemsCountServingsOrGrams() {
        var pot = TrayItem(name: "Greek yogurt", source: .barcode, per100g: yogurt, serving: Serving(grams: 170, name: "pot"))
        #expect(pot.grams == 170)
        #expect(pot.draft.kcal == 160)
        pot.step(up: false)
        #expect(pot.count == 1)
        pot.step(up: true)
        #expect(pot.grams == 340 && pot.draft.kcal == 320)

        var loose = TrayItem(name: "Rice", source: .label, per100g: yogurt, serving: nil)
        #expect(loose.grams == 100)
        loose.step(up: false)
        #expect(loose.grams == 90)
        #expect(TrayItem(name: "Rice", source: .label, per100g: yogurt, serving: nil, count: 2).grams == TrayItem.gramStep)
    }

    @Test func trayAddsUpAndMergesRepeatScans() {
        var tray = FoodTray()
        let serving = Serving(grams: 170, name: "pot")
        let first = tray.add(TrayItem(name: "Greek yogurt", source: .barcode, per100g: yogurt, serving: serving))
        let again = tray.add(TrayItem(name: "greek yogurt", source: .barcode, per100g: yogurt, serving: serving))
        #expect(first && again)
        #expect(tray.items.count == 1 && tray.items[0].count == 2)
        let dates = Per100g(kcal: 277, protein: 1.8, carbs: 75, fat: 0.2)!
        tray.add(TrayItem(name: "Medjool dates", source: .barcode, per100g: dates, serving: Serving(grams: 24, name: "date"),
                          count: 3))
        #expect(tray.kcal == 320 + 199)
        tray.remove(id: tray.items[0].id)
        #expect(tray.items.map(\.name) == ["Medjool dates"])
        tray.step(id: tray.items[0].id, up: false)
        #expect(tray.items[0].count == 2)
    }

    @Test func trayStopsWhenFull() {
        var tray = FoodTray()
        for index in 0..<FoodTray.maxItems {
            tray.add(TrayItem(name: "Food \(index)", source: .search, per100g: yogurt, serving: nil))
        }
        #expect(tray.isFull)
        let added = tray.add(TrayItem(name: "One more", source: .search, per100g: yogurt, serving: nil))
        #expect(!added)
    }

    @Test func barcodesNeedTheRightCheckDigit() {
        #expect(Barcode.normalized("5000159484695") == "5000159484695")
        #expect(Barcode.normalized("5000159484696") == nil)
        #expect(Barcode.normalized("036000291452") == "036000291452")
        #expect(Barcode.normalized("96385074") == "96385074")
        #expect(Barcode.normalized(" 4006381 333931 ") == "4006381333931")
        #expect(Barcode.normalized("12345") == nil)
        #expect(Barcode.normalized("50001594846a5") == nil)
        #expect(Barcode.normalized("٥٠٠٠١٥٩٤٨٤٦٩٥") == nil)
    }

    @MainActor @Test func trayLogsAllOrNothing() {
        let dir = FileManager.default.temporaryDirectory.appending(path: "curse-test-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = AppStore(directory: dir, calendar: Fixtures.utc)
        let now = Fixtures.wednesday
        var tray = FoodTray()
        tray.add(TrayItem(name: "Greek yogurt", source: .barcode, per100g: yogurt, serving: Serving(grams: 170, name: "pot")))
        tray.add(TrayItem(name: "  ", source: .label, per100g: yogurt, serving: nil))
        #expect(!store.logTray(tray, meal: .snacks, on: now, now: now))
        #expect(store.foodEntries(on: now).isEmpty)

        tray.rename(id: tray.items[1].id, to: "Labneh")
        #expect(store.logTray(tray, meal: .snacks, on: now, now: now))
        let logged = store.foodEntries(on: now)
        #expect(logged.map(\.name) == ["Greek yogurt", "Labneh"])
        #expect(logged.map(\.source) == [.barcode, .label])
        #expect(logged.allSatisfy { $0.meal == .snacks })
        #expect(!store.logTray(FoodTray(), meal: .snacks, on: now, now: now))
    }
}

@Suite("Nutrition label")
struct NutritionLabelTests {
    @Test func readsAEuropeanTablePer100g() throws {
        let reading = try #require(NutritionLabel.read([
            "NUTRITION", "Typical values per 100 g", "Energy 394 kJ / 94 kcal", "Fat 4,7 g", "of which saturates 3,0 g",
            "Carbohydrate 3,5 g", "of which sugars 3,5 g", "Protein 10 g", "Salt 0,1 g",
        ]))
        #expect(reading.per100g == Per100g(kcal: 94, protein: 10, carbs: 3.5, fat: 4.7))
        #expect(reading.servingGrams == nil)
    }

    @Test func readsTheFirstColumnAndTheServing() throws {
        let reading = try #require(NutritionLabel.read([
            "Per 100g   Per pot (170g)", "Energy 394kJ/94kcal 670kJ/160kcal", "Fat 4.7g 8.0g", "Carbohydrate 3.5g 6.0g",
            "Protein 10g 17g",
        ]))
        #expect(reading.per100g.kcal == 94)
        #expect(reading.per100g.protein == 10)
        #expect(reading.servingGrams == 170)
    }

    @Test func scalesAnAmericanLabelFromItsServing() throws {
        let reading = try #require(NutritionLabel.read([
            "Nutrition Facts", "Serving size 1 cup (228g)", "Calories 250", "Total Fat 12g 18%", "Saturated Fat 3g 15%",
            "Trans Fat 3g", "Cholesterol 30mg 10%", "Sodium 470mg 20%", "Total Carbohydrate 31g 10%",
            "Dietary Fiber 0g 0%", "Total Sugars 5g", "Protein 5g",
        ]))
        #expect(reading.servingGrams == 228)
        #expect(abs(reading.per100g.kcal - 109.6) < 0.1)
        #expect(abs(reading.per100g.fat - 5.26) < 0.01)
        #expect(abs(reading.per100g.carbs - 13.6) < 0.1)
        #expect(abs(reading.per100g.protein - 2.19) < 0.01)
    }

    @Test func convertsKilojoulesAndThousands() throws {
        let reading = try #require(NutritionLabel.read(["Average quantity per 100 g", "Energy 1,046 kJ", "Protein 6.1 g",
                                                        "Fat, total 2.3 g", "Carbohydrate 45.2 g"]))
        #expect(abs(reading.per100g.kcal - 250) < 0.1)
        #expect(reading.per100g.fat == 2.3)
    }

    @Test func refusesTextWithoutEnergyOrWithImpossibleFigures() {
        #expect(NutritionLabel.read(["Ingredients: milk, live cultures"]) == nil)
        #expect(NutritionLabel.read(["per 100g", "Energy 94 kcal", "Protein 80 g", "Carbohydrate 60 g"]) == nil)
    }
}

@Suite("Open Food Facts")
struct FoodLookupTests {
    @Test func readsAProduct() throws {
        let json = """
        {"status":1,"product":{"product_name":"Greek Style Yogurt","brands":"Fage, Total","serving_quantity":"170",
         "nutriments":{"energy-kcal_100g":94,"proteins_100g":"10","carbohydrates_100g":3.5,"fat_100g":4.7}}}
        """
        let item = try #require(try FoodLookup.food(from: Data(json.utf8)))
        #expect(item.name == "Greek Style Yogurt, Fage")
        #expect(item.source == .barcode)
        #expect(item.per100g == Per100g(kcal: 94, protein: 10, carbs: 3.5, fat: 4.7))
        #expect(item.serving?.grams == 170)
        #expect(item.draft.kcal == 160)
    }

    @Test func fallsBackToKilojoulesAndSkipsEmptyProducts() throws {
        let kj = #"{"status":1,"product":{"product_name":"Dates","nutriments":{"energy_100g":1159,"carbohydrates_100g":75}}}"#
        let item = try #require(try FoodLookup.food(from: Data(kj.utf8)))
        #expect(abs(item.per100g.kcal - 277) < 0.1)
        #expect(item.serving == nil)
        #expect(try FoodLookup.food(from: Data(#"{"status":0}"#.utf8)) == nil)
        #expect(try FoodLookup.food(from: Data(#"{"status":1,"product":{"product_name":"Water","nutriments":{}}}"#.utf8)) == nil)
        #expect(throws: FoodLookup.Failure.unreadable) { try FoodLookup.food(from: Data("<html>".utf8)) }
    }

    @Test func rejectsABadBarcodeBeforeAskingTheNetwork() async {
        await #expect(throws: FoodLookup.Failure.badBarcode) { try await FoodLookup().food(barcode: "123") }
    }
}

@Suite("Tray review")
struct TrayReviewTests {
    private let yogurt = Per100g(kcal: 94, protein: 10, carbs: 3.5, fat: 4.7)!

    @MainActor @Test func describesEachFoodByServingOrWeight() {
        let pot = TrayItem(name: "Greek yogurt", source: .barcode, per100g: yogurt, serving: Serving(grams: 170, name: "pot"))
        #expect(TrayReview.detail(pot) == "1 pot · 170 g · 160 kcal")
        let dates = TrayItem(name: "Dates", source: .barcode, per100g: yogurt, serving: Serving(grams: 24, name: "date"),
                             count: 3)
        #expect(TrayReview.detail(dates) == "3 dates · 72 g · 68 kcal")
        let loose = TrayItem(name: "Rice", source: .label, per100g: yogurt, serving: nil)
        #expect(TrayReview.detail(loose) == "100 g · 94 kcal")
    }

    @Test func stepsDownOnlyAboveTheLeast() {
        var pot = TrayItem(name: "Greek yogurt", source: .barcode, per100g: yogurt, serving: Serving(grams: 170, name: "pot"))
        #expect(!pot.canStepDown)
        pot.step(up: true)
        #expect(pot.canStepDown)
        let loose = TrayItem(name: "Rice", source: .label, per100g: yogurt, serving: nil, count: TrayItem.gramStep)
        #expect(!loose.canStepDown)
    }

    @Test func macroThreadFloatsOverThreePicksOnTheDiagonal() {
        let row = (0..<12).map { MacroThread.showsTone(end: 0, pick: $0) }
        #expect(row == [true, true, true, false, false, false, true, true, true, false, false, false])
        // Each end starts its float one pick later than the end above it.
        for end in 1..<MacroThread.ends {
            for pick in 0..<12 {
                #expect(MacroThread.showsTone(end: end, pick: pick) == MacroThread.showsTone(end: end - 1, pick: pick + 1))
            }
        }
    }
}

@Suite("Scan screen")
struct ScanScreenTests {
    @Test func searchReadsEachHitAndItsPlainBrand() throws {
        let json = """
        {"hits":[
         {"product_name":"Greek Yogurt","brands":["xx:Chobani"],"serving_quantity":160,
          "nutriments":{"energy-kcal_100g":86.04,"proteins_100g":8.6,"carbohydrates_100g":3.9,"fat_100g":4}},
         {"product_name":"Mystery tub","nutriments":{}},
         {"product_name":"Labneh","brands":"Al Rawabi, Dubai",
          "nutriments":{"energy-kcal_100g":"160","proteins_100g":6,"carbohydrates_100g":4,"fat_100g":13}}],
         "page":1,"count":3}
        """
        let items = try FoodLookup.foods(fromSearch: Data(json.utf8))
        #expect(items.map(\.name) == ["Greek Yogurt, Chobani", "Labneh, Al Rawabi"])
        #expect(items.allSatisfy { $0.source == .search })
        #expect(items.first?.serving?.grams == 160)
        #expect(items.last?.serving == nil)
        #expect(throws: FoodLookup.Failure.unreadable) { try FoodLookup.foods(fromSearch: Data("<html>".utf8)) }
    }

    @Test func searchSendsNothingForASingleLetter() async throws {
        #expect(try await FoodLookup().search(" a ").isEmpty)
    }

    @Test func gateLetsEachShowingThroughOnce() {
        var gate = ScanGate()
        let start = Date(timeIntervalSinceReferenceDate: 0)
        let scans: [(String, TimeInterval)] = [("5000112637922", 0), ("5000112637922", 1), ("96385074", 1.2),
                                               ("5000112637922", 1.4), ("5000112637922", 1.4 + ScanGate.interval)]
        let admitted = scans.map { gate.admits($0.0, at: start.addingTimeInterval($0.1)) }
        // Held still, the same pack is one scan; a different pack in between ends the showing.
        #expect(admitted == [true, false, true, true, true])
    }

    @Test func notesSayWhatHappened() {
        #expect(ScanNote.oneMore("Medjool dates").lead == "Medjool dates")
        #expect(ScanNote.oneMore("Medjool dates").rest == "one more")
        #expect(ScanNote.added("").lead == "Unnamed food")
        #expect(ScanNote.notFound.rest == "read the label")
        #expect(ScanNote.labelAdded.isGood && !ScanNote.offline.isGood && !ScanNote.photoLater.isGood)
    }

    @Test func aLabelArrivesUnnamedWithItsServing() throws {
        let per100g = try #require(Per100g(kcal: 277, protein: 1.8, carbs: 75, fat: 0.2))
        let item = TrayItem(label: NutritionLabel.Reading(per100g: per100g, servingGrams: 24))
        #expect(item.name.isEmpty && item.source == .label)
        #expect(item.serving == Serving(grams: 24, name: "serving"))
        #expect(item.draft.kcal == 66)
        #expect(TrayItem(label: NutritionLabel.Reading(per100g: per100g, servingGrams: nil)).grams == 100)
    }

    @Test func cornerMarksHugTheFrameOnWholePixels() {
        let frame = CGRect(x: 10.2, y: 20.1, width: 100.3, height: 40)
        let marks = CornerMarks.marks(around: frame, length: 26, thickness: 3, scale: 3)
        let box = marks.boundingRect
        #expect(abs(box.minX - 31 / 3) < 0.001 && abs(box.minY - 20) < 0.001)
        #expect(abs(box.width - 301 / 3) < 0.001 && abs(box.height - 40) < 0.001)
        // Arms stop at half the short side, so marks on a small frame never cross.
        #expect(!marks.contains(CGPoint(x: box.midX, y: box.minY + 1)))
        #expect(marks.contains(CGPoint(x: box.minX + 1, y: box.midY - 1)))
    }

    @Test func zoneFitsTheScreenForEachMode() {
        #expect(ScanScreen.zoneSize(width: 402, mode: .barcode) == CGSize(width: 288, height: 230))
        #expect(ScanScreen.zoneSize(width: 402, mode: .label) == CGSize(width: 338, height: 311))
        #expect(ScanScreen.zoneSize(width: 320, mode: .barcode) == CGSize(width: 206, height: 165))
        #expect(ScanScreen.zoneSize(width: 1024, mode: .barcode).width == 320)
    }

    @Test func teethRunEvenlyToBothEnds() throws {
        let teeth = SaduTeethRule.teeth(width: 313)
        #expect(teeth.count == 39)
        let first = try #require(teeth.first), last = try #require(teeth.last)
        #expect(abs(first.lowerBound - (313 - last.upperBound)) < 0.001)
    }
}
