import Foundation
import Testing
@testable import curse

@Suite("Daily checklist")
struct ChecklistTests {
    @MainActor private func makeStore() -> (AppStore, URL) {
        let dir = FileManager.default.temporaryDirectory.appending(path: "curse-test-\(UUID().uuidString)")
        return (AppStore(directory: dir, calendar: Fixtures.utc), dir)
    }

    @Test func namesAreCleanedAndChecked() {
        #expect(ChecklistRules.clean("  Fish   oil \n") == "Fish oil")
        #expect(ChecklistRules.problem(adding: "Water", to: ["Creatine"]) == nil)
        #expect(ChecklistRules.problem(adding: "   ", to: []) != nil)
        #expect(ChecklistRules.problem(adding: " creatine ", to: ["Creatine"]) != nil)
        #expect(ChecklistRules.problem(adding: String(repeating: "a", count: ChecklistRules.maxNameLength), to: []) == nil)
        #expect(ChecklistRules.problem(adding: String(repeating: "a", count: ChecklistRules.maxNameLength + 1), to: []) != nil)
        let full = (1...ChecklistRules.maxItems).map { "Item \($0)" }
        #expect(ChecklistRules.problem(adding: "One more", to: full) != nil)
        #expect(ChecklistRules.problem(adding: "Last", to: Array(full.dropLast())) == nil)
    }

    @Test func greetingShowsAllThatFitThenFoldsTheRest() {
        #expect(ChecklistRules.inline([]) == [])
        #expect(ChecklistRules.inline(["A"]) == ["A"])
        #expect(ChecklistRules.inline(["A", "B"]) == ["A", "B"])
        // A third item takes the second row for the "all items" button.
        #expect(ChecklistRules.inline(["A", "B", "C"]) == ["A"])
        #expect(ChecklistRules.inline((1...8).map(String.init)) == ["1"])
    }

    @MainActor @Test func newInstallTracksCreatineOnly() {
        let (store, dir) = makeStore()
        defer { try? FileManager.default.removeItem(at: dir) }
        #expect(store.data.checklistItems == ["Creatine"])
        #expect(store.checklist(for: Fixtures.wednesday).done.isEmpty)
    }

    @MainActor @Test func itemsAreAddedOrderedRemovedAndSaved() async {
        let (store, dir) = makeStore()
        defer { try? FileManager.default.removeItem(at: dir) }
        #expect(store.addChecklistItem("  Water ") == nil)
        #expect(store.addChecklistItem("Stretch") == nil)
        #expect(store.addChecklistItem("water") != nil)
        #expect(store.addChecklistItem("") != nil)
        #expect(store.data.checklistItems == ["Creatine", "Water", "Stretch"])

        store.raiseChecklistItem("Stretch")
        store.raiseChecklistItem("Stretch")
        store.raiseChecklistItem("Stretch")
        #expect(store.data.checklistItems == ["Stretch", "Creatine", "Water"])

        store.removeChecklistItem("Creatine")
        store.removeChecklistItem("Not there")
        #expect(store.data.checklistItems == ["Stretch", "Water"])
        await store.flush()
        #expect(AppStore(directory: dir, calendar: Fixtures.utc).data.checklistItems == ["Stretch", "Water"])

        // The list stops at the cap.
        for n in 0..<ChecklistRules.maxItems { store.addChecklistItem("Extra \(n)") }
        #expect(store.data.checklistItems.count == ChecklistRules.maxItems)
        #expect(DataValidator.validate(store.data).isEmpty)
    }

    @MainActor @Test func ticksArePerDayAndOnlyForListedItems() async {
        let (store, dir) = makeStore()
        defer { try? FileManager.default.removeItem(at: dir) }
        let nextDay = Fixtures.wednesday.addingTimeInterval(86_400)
        store.toggle("Creatine", on: Fixtures.wednesday)
        store.toggle("Hydration", on: Fixtures.wednesday)
        #expect(store.checklist(for: Fixtures.wednesday).done == ["Creatine"])
        #expect(store.checklist(for: nextDay).done.isEmpty)
        await store.flush()
        #expect(AppStore(directory: dir, calendar: Fixtures.utc).checklist(for: Fixtures.wednesday).done == ["Creatine"])

        store.toggle("Creatine", on: Fixtures.wednesday)
        #expect(store.checklist(for: Fixtures.wednesday).done.isEmpty)

        // Removing an item keeps the days it was ticked on.
        store.toggle("Creatine", on: nextDay)
        store.removeChecklistItem("Creatine")
        #expect(store.checklist(for: nextDay).done == ["Creatine"])
    }

    @Test func documentsFromBeforeEditableChecklistsStillDecode() throws {
        let day = try JSONDecoder().decode(DailyChecklist.self, from: Data(
            #"{"dayKey":"2026-12-02","creatine":true,"hydration":false,"mobility":true}"#.utf8))
        #expect(day.done == ["Creatine", "Mobility"])

        let old = Data("""
            {"schemaVersion":2,"exercises":[],"sessions":[],"splits":[],"bodyEntries":[],
             "checklists":[{"dayKey":"2026-12-02","creatine":true,"hydration":true,"mobility":false}]}
            """.utf8)
        let data = try JSONDecoder().decode(AppData.self, from: old)
        #expect(data.checklistItems == ["Creatine"])
        #expect(data.checklists.first?.done == ["Creatine", "Hydration"])
        #expect(DataValidator.validate(data).isEmpty)

        // What is written back is the new shape, and it reads the same.
        let again = try JSONDecoder().decode(AppData.self, from: JSONEncoder().encode(data))
        #expect(again == data)
    }

    @Test func validatorRefusesBadChecklistItems() {
        var data = AppData.empty
        data.checklistItems = ["Creatine", "creatine"]
        #expect(!DataValidator.validate(data).isEmpty)
        data.checklistItems = [" Padded "]
        #expect(!DataValidator.validate(data).isEmpty)
        data.checklistItems = (0...ChecklistRules.maxItems).map { "Item \($0)" }
        #expect(!DataValidator.validate(data).isEmpty)
        data.checklistItems = []
        #expect(DataValidator.validate(data).isEmpty)
    }
}
