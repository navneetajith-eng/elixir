import SwiftUI

/// Settings tab: appearance (system / light / dark), weight units, the daily checklist and the exercise library.
struct SettingsView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.palette) private var palette
    @State private var newItem = ""
    /// Why the last add was refused; cleared as soon as the name changes.
    @State private var itemProblem: String?
    /// The new-item field has the keyboard. The tab bar steps aside while it does, so every way out of typing puts
    /// the keyboard away.
    @FocusState private var addingItem: Bool
    @AppStorage("appearance") private var appearance: Appearance = .standard
    @AppStorage("unit") private var unit: WeightUnit = .kg
    @Binding var path: [Route]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                BiLabel(.settings, style: .title, size: 26, alignment: .center)
                    .frame(maxWidth: .infinity)
                ScriptDivider()
                VStack(alignment: .leading, spacing: 14) {
                    BiLabel(.appearance, showsArabic: false)
                    HStack(spacing: 8) {
                        ForEach(Appearance.allCases, id: \.self) { option in
                            Button(option.displayName) { appearance = option; Haptics.tick() }
                                .buttonStyle(SoftPillStyle(selected: appearance == option, compact: true))
                                .accessibilityAddTraits(appearance == option ? .isSelected : [])
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .lettered(Lexicon.appearance.headWord, palette: palette, size: 42, rise: 0.2)
                .hemmedTile(palette, accent: .net, clearance: 8)
                VStack(alignment: .leading, spacing: 14) {
                    BiLabel(.units, showsArabic: false)
                    HStack(spacing: 8) {
                        ForEach(WeightUnit.allCases, id: \.self) { option in
                            Button(option.rawValue) { unit = option; Haptics.tick() }
                                .buttonStyle(SoftPillStyle(selected: unit == option, compact: true))
                                .accessibilityAddTraits(unit == option ? .isSelected : [])
                        }
                    }
                    Text("New sessions log in this unit. Past sets keep the unit they were logged in.")
                        .font(.system(size: 13)).foregroundStyle(palette.inkMuted.color)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .lettered(Lexicon.units.headWord, palette: palette, size: 48, rise: 0.2)
                .framedTile(palette)
                checklistEditor
                    .hemmedTile(palette, accent: .teeth, clearance: 8)
                Button { path.append(.library) } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(Lexicon.exerciseLibrary.english.uppercased())
                                .font(.display(13, weight: .semibold)).tracking(13 * 0.08)
                                .foregroundStyle(palette.deepInk.color)
                            Text(Lexicon.exerciseLibrary.arabic)
                                .font(.system(size: 12, weight: .regular))
                                .foregroundStyle(palette.hardware.color)
                        }
                        Spacer()
                        Image(systemName: "chevron.right").font(.system(size: 14, weight: .bold))
                            .foregroundStyle(palette.hardware.color)
                    }
                    .frame(minHeight: Metrics.minTarget)
                    .netHemmedDeepCard(palette, padding: Metrics.tilePadding + 2)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Exercise library")
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 12)
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .background(palette.canvas.color.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
    }

    // MARK: Daily checklist

    private var checklistEditor: some View {
        let items = store.data.checklistItems
        let full = items.count >= ChecklistRules.maxItems
        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top) {
                BiLabel(.dailyChecklist)
                Spacer()
                Text("\(items.count) / \(ChecklistRules.maxItems)")
                    .font(.display(12, weight: .semibold).monospacedDigit())
                    .foregroundStyle(palette.inkMuted.color)
                    .accessibilityLabel("\(items.count) of \(ChecklistRules.maxItems) items")
            }
            Text(items.count > ChecklistRules.inlineRows
                 ? "Ticked off beside the greeting on Home. The top one shows there; the rest open in a list."
                 : "Ticked off beside the greeting on Home.")
                .font(.system(size: 13)).foregroundStyle(palette.inkMuted.color)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(Array(items.enumerated()), id: \.element) { index, item in
                HStack(spacing: 4) {
                    Text(item).font(.system(size: 15, weight: .semibold)).foregroundStyle(palette.inkPrimary.color)
                        .lineLimit(1).minimumScaleFactor(0.8)
                    Spacer(minLength: 8)
                    if index > 0 {
                        rowButton("arrow.up", label: "Move \(item) up") { store.raiseChecklistItem(item) }
                    }
                    rowButton("xmark", label: "Remove \(item)") { store.removeChecklistItem(item); itemProblem = nil }
                }
                .frame(minHeight: Metrics.minTarget)
            }
            HStack(spacing: 8) {
                TextField("New checklist item", text: $newItem,
                          prompt: Text(full ? "List is full" : "Add an item").foregroundStyle(palette.inkPrimary.alpha(0.66).color))
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(palette.inkPrimary.color)
                    .textInputAutocapitalization(.sentences)
                    .submitLabel(.done)
                    .focused($addingItem)
                    .onSubmit(addItem)
                    .onChange(of: newItem) { _, _ in itemProblem = nil }
                    .padding(.horizontal, 12)
                    .frame(minHeight: Metrics.minTarget)
                    .background {
                        KhoosPlait(tone: palette.inkMuted.alpha(0.06))
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .recessed(RoundedRectangle(cornerRadius: 12, style: .continuous), palette: palette)
                    .disabled(full)
                    .accessibilityLabel("New checklist item")
                Button("Add", action: addItem)
                    .buttonStyle(SoftPillStyle())
                    .disabled(full || ChecklistRules.clean(newItem).isEmpty)
                    .opacity(full || ChecklistRules.clean(newItem).isEmpty ? 0.5 : 1)
                    .accessibilityLabel("Add checklist item")
            }
            if let itemProblem {
                Text(itemProblem).font(.system(size: 13, weight: .semibold)).foregroundStyle(palette.accent.color)
            }
        }
    }

    private func addItem() {
        // Nothing typed: the keyboard's Done key just closes it.
        guard !ChecklistRules.clean(newItem).isEmpty else {
            addingItem = false
            return
        }
        itemProblem = store.addChecklistItem(newItem)
        if itemProblem == nil {
            newItem = ""
            // Added: typing is done, so the keyboard goes and the tab bar comes back. A refused name keeps it, to fix.
            addingItem = false
            Haptics.tick()
        }
    }

    private func rowButton(_ symbol: String, label: String, action: @escaping () -> Void) -> some View {
        Button { action(); Haptics.tick() } label: {
            Image(systemName: symbol).font(.system(size: 13, weight: .bold))
                .foregroundStyle(palette.inkMuted.color)
                .frame(width: Metrics.minTarget, height: Metrics.minTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}
