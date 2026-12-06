import SwiftUI
import Testing
@testable import curse

/// Renders the Food screen to PNG for design review. Runs only when SNAPSHOT_DIR is set.
@Suite("Food snapshot")
struct FoodSnapshotRender {
    @MainActor @Test func renderFoodScreen() throws {
        guard let out = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"] else { return }
        let dir = FileManager.default.temporaryDirectory.appending(path: "curse-snap-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let now = Date()
        let at = { (hoursAgo: Double) in ISODate.string(now.addingTimeInterval(-hoursAgo * 3600)) }
        var data = Fixtures.sampleData
        data.sessions.append(WorkoutSession(id: "today", dateISO: at(1), splitName: "Push", durationSec: 2880,
                                            contextTag: .normal, exercises: data.sessions[0].exercises))
        data.bodyEntries = [BodyEntry(id: "w", dateISO: at(5), weight: 80, unit: .kg)]
        data.foodEntries = [
            FoodEntry(id: "f1", dateISO: at(4), meal: .breakfast, name: "Oats, banana, flat white", kcal: 420,
                      protein: 15, carbs: 62, fat: 11, source: .manual),
            FoodEntry(id: "f2", dateISO: at(3), meal: .lunch, name: "Chicken shawarma bowl", kcal: 610, protein: 52,
                      carbs: 48, fat: 22, source: .manual),
            FoodEntry(id: "f3", dateISO: at(2), meal: .snacks, name: "Greek yogurt, dates", kcal: 210, protein: 17,
                      carbs: 20, fat: 8, source: .barcode),
        ]
        try Interchange.encodeJSON(data).write(to: dir.appending(path: "data.json"))
        let store = AppStore(directory: dir, calendar: .training)
        for mode in ThemeMode.allCases {
            let palette = mode.palette
            let screen = VStack(spacing: 0) {
                FoodView(scrolls: false)
                CurseTabBar(selection: .constant(.food), sessionActive: false)
            }
            .frame(width: 402)
            .padding(.top, 16)
            .background(palette.canvas.color)
            .environment(store)
            .environment(\.palette, palette)
            .environment(\.colorScheme, mode.colorScheme)
            let renderer = ImageRenderer(content: screen)
            renderer.scale = 3
            let png = try #require(renderer.uiImage?.pngData())
            try png.write(to: URL(filePath: out).appending(path: "food-\(mode.rawValue).png"))
        }
    }

    @MainActor @Test func renderTrayReview() throws {
        guard let out = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"] else { return }
        let dir = FileManager.default.temporaryDirectory.appending(path: "curse-snap-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let now = Date()
        var data = Fixtures.sampleData
        data.foodEntries = [
            FoodEntry(id: "f1", dateISO: ISODate.string(now.addingTimeInterval(-4 * 3600)), meal: .breakfast,
                      name: "Oats, banana, flat white", kcal: 620, protein: 40, carbs: 120, fat: 25, source: .manual),
            FoodEntry(id: "f2", dateISO: ISODate.string(now.addingTimeInterval(-3 * 3600)), meal: .lunch,
                      name: "Chicken shawarma bowl", kcal: 620, protein: 47, carbs: 64, fat: 18, source: .manual),
        ]
        try Interchange.encodeJSON(data).write(to: dir.appending(path: "data.json"))
        let store = AppStore(directory: dir, calendar: .training)
        var tray = FoodTray()
        let yogurt = try #require(Per100g(kcal: 94, protein: 10, carbs: 3.5, fat: 4.7))
        let dates = try #require(Per100g(kcal: 277, protein: 1.8, carbs: 75, fat: 0.2))
        tray.add(TrayItem(name: "Greek yogurt, plain", source: .barcode, per100g: yogurt,
                          serving: Serving(grams: 170, name: "pot")))
        tray.add(TrayItem(name: "Medjool dates", source: .barcode, per100g: dates,
                          serving: Serving(grams: 24, name: "date"), count: 3))
        for mode in ThemeMode.allCases {
            let palette = mode.palette
            let screen = TrayReview(tray: .constant(tray), meal: .constant(.snacks), day: now, onLogged: {},
                                    scrolls: false)
                .frame(width: 402, height: 820)
                .padding(.top, 16)
                .background(palette.canvas.color)
                .environment(store)
                .environment(\.palette, palette)
                .environment(\.colorScheme, mode.colorScheme)
            let renderer = ImageRenderer(content: screen)
            renderer.scale = 3
            let png = try #require(renderer.uiImage?.pngData())
            try png.write(to: URL(filePath: out).appending(path: "tray-\(mode.rawValue).png"))
        }
    }

    @MainActor @Test func renderScanScreen() throws {
        guard let out = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"] else { return }
        let yogurt = try #require(Per100g(kcal: 94, protein: 10, carbs: 3.5, fat: 4.7))
        let dates = try #require(Per100g(kcal: 277, protein: 1.8, carbs: 75, fat: 0.2))
        let tray = { (count: Double) in
            var tray = FoodTray()
            tray.add(TrayItem(name: "Greek yogurt, plain", source: .barcode, per100g: yogurt,
                              serving: Serving(grams: 170, name: "pot")))
            tray.add(TrayItem(name: "Medjool dates", source: .barcode, per100g: dates,
                              serving: Serving(grams: 24, name: "date"), count: count))
            return tray
        }
        let shots: [(String, ScanScreen.Preview, FoodTray, ThemeMode)] = [
            ("aim", .aiming, tray(3), .light), ("caught", .caught, tray(4), .light),
            ("caught", .caught, tray(4), .dark), ("label", .label, tray(3), .light),
            ("nocamera", .noCamera, FoodTray(), .light),
        ]
        for (name, preview, tray, mode) in shots {
            let palette = mode.palette
            let screen = ScanScreen(tray: .constant(tray), onReview: {}, onClose: {}, preview: preview)
                .safeAreaPadding(.top, 54)
                .safeAreaPadding(.bottom, 34)
                .frame(width: 402, height: 874)
                .environment(\.palette, palette)
                .environment(\.colorScheme, mode.colorScheme)
            let renderer = ImageRenderer(content: screen)
            renderer.scale = 3
            let png = try #require(renderer.uiImage?.pngData())
            try png.write(to: URL(filePath: out).appending(path: "scan-\(name)-\(mode.rawValue).png"))
        }
    }
}
