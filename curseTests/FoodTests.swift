import Foundation
import Testing
@testable import curse

@Suite("Sadu band")
struct SaduBandTests {
    private let picks = 0..<(SaduBand.diamondPicks * 4)

    @Test func bandIsTheSameFromEitherEdge() {
        for pick in picks {
            for end in 0..<SaduBand.ends {
                #expect(SaduBand.thread(end: end, pick: pick) == SaduBand.thread(end: SaduBand.ends - 1 - end, pick: pick),
                        "end \(end) pick \(pick)")
            }
        }
    }

    @Test func selvedgesAreDarkWithAGoldRuleInside() {
        for pick in picks {
            #expect(SaduBand.thread(end: 0, pick: pick) == .dark)
            #expect(SaduBand.thread(end: 1, pick: pick) == .gold)
            #expect(SaduBand.thread(end: 2, pick: pick) == .dark)
        }
    }

    @Test func teethStandOnTheSelvedgeAndStepInward() {
        // Picks of one tooth each teeth end is dark for, from the selvedge side inward.
        let darkPicks = (3..<3 + SaduBand.teethEnds).map { end in
            (0..<SaduBand.toothPicks).filter { SaduBand.thread(end: end, pick: $0) == .dark }.count
        }
        #expect(darkPicks == [6, 4, 2])
    }

    @Test func diamondsAreSymmetricalAndRepeat() {
        let panel = (SaduBand.ends - SaduBand.panelEnds) / 2 ..< (SaduBand.ends + SaduBand.panelEnds) / 2
        for end in panel {
            for pick in 0..<SaduBand.diamondPicks {
                let here = SaduBand.thread(end: end, pick: pick)
                #expect(here == SaduBand.thread(end: end, pick: SaduBand.diamondPicks - 1 - pick), "end \(end) pick \(pick)")
                #expect(here == SaduBand.thread(end: end, pick: pick + SaduBand.diamondPicks * 3))
            }
        }
        // Each diamond has a gold eye at its centre and is outlined in pale.
        let centre = SaduBand.ends / 2
        #expect(SaduBand.thread(end: centre, pick: SaduBand.diamondPicks / 2) == .gold)
        #expect(SaduBand.thread(end: centre, pick: 0) == .pale)
        #expect(SaduBand.thread(end: panel.lowerBound, pick: SaduBand.diamondPicks / 2) == .pale)
    }

    @Test func bandOpensOnAWholeToothAndDiamond() {
        let start = SaduBand.firstPick
        // Every teeth end is dark on the first pick: no pale tooth is cut in half.
        for end in 3..<3 + SaduBand.teethEnds {
            #expect(SaduBand.thread(end: end, pick: start) == .dark, "end \(end)")
        }
        // The panel's second row from each edge turns pale on the first pick, after a dark pick before it: a
        // diamond's leading point, not its middle.
        let firstPanelEnd = (SaduBand.ends - SaduBand.panelEnds) / 2
        for end in [firstPanelEnd + 1, firstPanelEnd + SaduBand.panelEnds - 2] {
            #expect(SaduBand.thread(end: end, pick: start) == .pale, "end \(end)")
            #expect(SaduBand.thread(end: end, pick: start - 1) == .dark, "end \(end)")
        }
    }

    @Test func bareWarpFollowsTheLanes() {
        #expect(SaduBand.ends == 22)
        #expect(SaduBand.warp(end: 1) == .gold)
        #expect(SaduBand.warp(end: SaduBand.ends / 2) == .red)
    }
}

@Suite("Food")
struct FoodTests {
    @Test func draftsNeedANameAndSensibleNumbers() {
        #expect(FoodDraft(name: "  Greek   yogurt ", kcal: 160).cleanName == "Greek yogurt")
        #expect(FoodDraft(name: "Greek yogurt", kcal: 160, protein: 17).problem == nil)
        #expect(FoodDraft(name: "   ", kcal: 160).problem != nil)
        #expect(FoodDraft(name: String(repeating: "a", count: 61), kcal: 1).problem != nil)
        #expect(FoodDraft(name: "Oats", kcal: -1).problem != nil)
        #expect(FoodDraft(name: "Oats", kcal: 5001).problem != nil)
        #expect(FoodDraft(name: "Oats", kcal: 300, fat: .nan).problem != nil)
        #expect(FoodDraft(name: "Oats", kcal: 300, carbs: 501).problem != nil)
    }

    @Test func goalSplitsIntoMacrosAndStaysInRange() {
        let goal = NutritionGoal(kcal: 2100)
        #expect((goal.protein, goal.carbs, goal.fat) == (158, 210, 70))
        #expect(NutritionGoal(kcal: 200).kcal == NutritionGoal.kcalRange.lowerBound)
        #expect(NutritionGoal(kcal: 90_000).kcal == NutritionGoal.kcalRange.upperBound)
    }

    @Test func mealsFollowTheClock() {
        #expect(Meal.suggested(forHour: 7) == .breakfast)
        #expect(Meal.suggested(forHour: 13) == .lunch)
        #expect(Meal.suggested(forHour: 16) == .snacks)
        #expect(Meal.suggested(forHour: 20) == .dinner)
        #expect(Meal.suggested(forHour: 2) == .snacks)
    }

    @Test func dayTotalsAddUpByMeal() {
        let entries = [
            entry("a", .breakfast, 420, protein: 15, carbs: 60, fat: 10),
            entry("b", .lunch, 610, protein: 45, carbs: 50, fat: 22),
            entry("c", .breakfast, 80, protein: 1, carbs: 20, fat: 0),
        ]
        let day = FoodDay(entries: entries)
        #expect(day.kcal == 1110)
        #expect(day.protein == 61)
        #expect(day.byMeal == [.breakfast: 500, .lunch: 610])
    }

    @Test func workoutBurnNeedsABodyWeight() {
        let cal = Fixtures.utc
        let sessions = [Fixtures.session("s", "2026-12-02T18:00:00Z", [])]
        let weight = BodyEntry(id: "w", dateISO: "2026-12-01T07:00:00Z", weight: 80, unit: .kg)
        // 5 MET × 80 kg × 1 h.
        #expect(FoodMath.workoutBurn(sessions: sessions, bodyEntries: [weight], on: Fixtures.wednesday, calendar: cal) == 400)
        #expect(FoodMath.workoutBurn(sessions: sessions, bodyEntries: [], on: Fixtures.wednesday, calendar: cal) == 0)
        let later = BodyEntry(id: "w", dateISO: "2026-12-05T07:00:00Z", weight: 80, unit: .kg)
        #expect(FoodMath.workoutBurn(sessions: sessions, bodyEntries: [later], on: Fixtures.wednesday, calendar: cal) == 0)
        let pounds = BodyEntry(id: "w", dateISO: "2026-12-01T07:00:00Z", weight: 176.4, unit: .lb)
        #expect(FoodMath.workoutBurn(sessions: sessions, bodyEntries: [pounds], on: Fixtures.wednesday, calendar: cal) == 400)
        let otherDay = ISODate.parse("2026-12-03T12:00:00Z")!
        #expect(FoodMath.workoutBurn(sessions: sessions, bodyEntries: [weight], on: otherDay, calendar: cal) == 0)
    }

    @Test func bandLeavesRoomPastTheGoal() {
        let empty = FoodMath.band(eaten: 0, budget: 2000)
        #expect(empty.eaten == 0)
        #expect(abs(empty.goal - 1 / 1.1) < 0.0001)
        let over = FoodMath.band(eaten: 3000, budget: 2000)
        #expect(over.eaten < 1 && over.eaten > over.goal)
    }

    @MainActor @Test func storeLogsListsAndRemovesFood() async {
        let dir = FileManager.default.temporaryDirectory.appending(path: "curse-test-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = AppStore(directory: dir, calendar: Fixtures.utc)
        let now = Fixtures.wednesday
        let yesterday = now.addingTimeInterval(-86_400)

        #expect(store.logFood(FoodDraft(name: "Oats", kcal: 300, protein: 10.04), meal: .breakfast, on: now, now: now))
        #expect(store.logFood(FoodDraft(name: "oats", kcal: 310), meal: .breakfast, on: yesterday, now: now))
        #expect(store.logFood(FoodDraft(name: "Shawarma bowl", kcal: 610), meal: .lunch, on: now, now: now.addingTimeInterval(60)))
        #expect(!store.logFood(FoodDraft(name: "", kcal: 10), meal: .lunch, on: now, now: now))

        #expect(store.foodEntries(on: now).map(\.name) == ["Oats", "Shawarma bowl"])
        #expect(store.foodEntries(on: now).first?.protein == 10)
        #expect(store.foodEntries(on: yesterday).first?.dateISO == "2026-12-01T12:00:00Z")
        #expect(store.recentFoods().map(\.name) == ["Shawarma bowl", "Oats"])

        await store.flush()
        let reopened = AppStore(directory: dir, calendar: Fixtures.utc)
        #expect(reopened.data.foodEntries.count == 3)
        reopened.deleteFood(id: reopened.foodEntries(on: now)[0].id)
        #expect(reopened.foodEntries(on: now).map(\.name) == ["Shawarma bowl"])
        #expect(DataValidator.validate(reopened.data).isEmpty)
    }

    @Test func validatorChecksEveryFood() {
        var data = Fixtures.sampleData
        data.foodEntries = [
            entry("f1", .lunch, 500),
            entry("f1", .lunch, 500),
            FoodEntry(id: "f3", dateISO: "nope", meal: .dinner, name: " Rice", kcal: 9000, protein: -1, carbs: 0, fat: 0,
                      source: .manual),
        ]
        let paths = DataValidator.validate(data).map(\.path)
        #expect(paths == ["foodEntries[1].id", "foodEntries[2].dateISO", "foodEntries[2].name", "foodEntries[2].kcal",
                          "foodEntries[2].protein"])
    }

    @Test func version2FilesUpgradeWithoutFood() throws {
        let current = try Interchange.encodeJSON(Fixtures.sampleData)
        var object = try #require(try JSONSerialization.jsonObject(with: current) as? [String: Any])
        object["schemaVersion"] = 2
        object["foodEntries"] = nil
        let decoded = try Interchange.decodeJSON(try JSONSerialization.data(withJSONObject: object))
        #expect(decoded.schemaVersion == AppData.currentSchemaVersion)
        #expect(decoded.foodEntries.isEmpty)
    }

    @Test func mergeAddsNewFoodOnly() {
        var base = Fixtures.sampleData
        base.foodEntries = [entry("a", .lunch, 500)]
        var incoming = Fixtures.sampleData
        incoming.foodEntries = [entry("a", .lunch, 999), entry("b", .dinner, 700, at: "2026-12-01T19:00:00Z")]
        let merged = Interchange.merge(base, with: incoming).0
        #expect(merged.foodEntries.map(\.id) == ["b", "a"])
        #expect(merged.foodEntries.last?.kcal == 500)
    }

    private func entry(_ id: String, _ meal: Meal, _ kcal: Int, protein: Double = 0, carbs: Double = 0, fat: Double = 0,
                       at iso: String = "2026-12-02T12:00:00Z") -> FoodEntry {
        FoodEntry(id: id, dateISO: iso, meal: meal, name: "Food \(id)", kcal: kcal, protein: protein, carbs: carbs, fat: fat,
                  source: .manual)
    }
}
