import SwiftUI

enum Route: Hashable {
    case library
}

/// The tabs. Clocking in has no tab of its own: it opens from the card on Home, and a running session is resumed
/// from there too.
enum AppTab: Hashable, CaseIterable {
    case home, food, body, history, settings

    var term: Lexicon {
        switch self {
        case .home: .home
        case .food: .food
        case .body: .progress
        case .history: .history
        case .settings: .settings
        }
    }

    var motif: Motif {
        switch self {
        case .home: .domedHouse
        case .food: .dallah
        case .body: .branch
        case .history: .ledger
        case .settings: .rosette
        }
    }
}

struct RootView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.colorScheme) private var systemScheme
    @AppStorage("appearance") private var appearance: Appearance = .standard
    @State private var tab: AppTab = .home
    @State private var settingsPath: [Route] = []
    /// True while clock-in or the session in progress is on screen, in place of the tabs.
    @State private var inWorkout = false
    /// The tab bar steps aside while the on-screen keyboard is up, so it doesn't ride on top of it.
    @State private var keyboardUp = false
    /// The finished session whose woven moment has been seen; its summary follows.
    @State private var wovenSession: String?
    /// False until the lifter has been offered a plan once: ready-made presets, their own, or neither.
    @AppStorage("planOffered") private var planOffered = false
    /// The opening splash for this cold launch; nil once it has handed off (or when there is none).
    @State private var splash = SplashPlan.forLaunch(seen: UserDefaults.standard.bool(forKey: SplashPlan.seenKey),
                                                     reduceMotion: UIAccessibility.isReduceMotionEnabled,
                                                     arguments: ProcessInfo.processInfo.arguments)
    /// Where Home's header sits, for the splash to land on.
    @State private var handoff = SplashHandoff()

    /// The first-launch plan screen stands in for the tabs, but never over a session in progress.
    private var offeringPlan: Bool { !planOffered && store.active == nil }

    /// The tab bar steps aside for the session summary, the first-launch plan screen, clock-in and the session in
    /// progress, and the keyboard.
    private var showsTabBar: Bool { store.justFinished == nil && !offeringPlan && !inWorkout && !keyboardUp }

    var body: some View {
        let mode = appearance.resolve(system: systemScheme)
        let palette = mode.palette
        Group {
            // The finish screens replace the tabs until the lifter taps Done: first the session woven, then its
            // summary.
            if let finished = store.justFinished {
                if wovenSession == finished.id {
                    SessionSummary(session: finished)
                        .transition(.opacity)
                } else {
                    WovenMoment(session: finished) {
                        withAnimation(.easeInOut(duration: 0.3)) { wovenSession = finished.id }
                    }
                    .transition(.opacity)
                }
            } else if offeringPlan {
                PlanOnboarding { built in
                    planOffered = true
                    if built { inWorkout = true }
                }
            } else if inWorkout {
                if store.active != nil {
                    WorkoutDeck(onLeave: { inWorkout = false; tab = .home })
                } else {
                    CheckInView(onLeave: { inWorkout = false })
                }
            } else {
                // Neither the tab view nor a NavigationStack hands the tab bar's safe-area inset on to the screens
                // inside, so each screen is given it here.
                let barInset = showsTabBar ? CurseTabBar.height : 0
                KeptTabs(selection: $tab) { shown in
                    switch shown {
                    case .home:
                        HomeDeck(onOpenWorkout: { inWorkout = true }).safeAreaPadding(.bottom, barInset)
                    case .food:
                        FoodView().safeAreaPadding(.bottom, barInset)
                    case .body:
                        BodyView().safeAreaPadding(.bottom, barInset)
                    case .history:
                        HistoryLedger().safeAreaPadding(.bottom, barInset)
                    case .settings:
                        NavigationStack(path: $settingsPath) {
                            SettingsView(path: $settingsPath)
                                .safeAreaPadding(.bottom, barInset)
                                .navigationDestination(for: Route.self) { route in
                                    switch route {
                                    case .library: ExerciseLibrary().safeAreaPadding(.bottom, barInset)
                                    }
                                }
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityHidden(splash != nil)
        .background(palette.canvas.color.ignoresSafeArea())
        // Scrolled content would otherwise show through behind the clock and battery. The woven moment fills the
        // screen in navy and hides the status bar, so it goes without.
        .overlay(alignment: .top) {
            if store.justFinished.map({ $0.id == wovenSession }) ?? true {
                palette.canvas.color.ignoresSafeArea(edges: .top).frame(height: 0).allowsHitTesting(false)
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if showsTabBar {
                CurseTabBar(selection: $tab, sessionActive: store.active != nil)
            }
        }
        .overlay {
            if let splash {
                SplashScreen(plan: splash, handoff: handoff) {
                    // The clock and battery ease back in with the app.
                    withAnimation(.easeOut(duration: 0.25)) { self.splash = nil }
                }
            }
        }
        .environment(handoff)
        .environment(\.splashCovering, splash != nil)
        // The splash is a full-screen wallpaper: the clock and battery wait until it has handed off.
        .statusBarHidden(splash != nil)
        .tint(palette.accent.color)
        .environment(\.palette, palette)
        .preferredColorScheme(appearance == .system ? nil : mode.colorScheme)
        .onChange(of: store.active == nil) { _, ended in
            inWorkout = !ended
            if ended { tab = .home }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in keyboardUp = true }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in keyboardUp = false }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active {
                store.saveActive()
                // Don't leave a change waiting on the save delay while the app may be suspended.
                Task { await store.flush() }
            }
        }
        .noticeSheet("Elixir", message: Binding(get: { store.notice }, set: { store.notice = $0 }))
    }
}

/// The tabs, kept once opened: switching back is instant and finds the tab as it was left, scrolled to the same
/// place. A system tab view with its own bar hidden does the keeping, since it takes the tabs not in front out of
/// the window; tabs merely made transparent come back with their scroll view's top inset doubled. Coming back to the
/// app on a new day builds them afresh, since they work out "today" as they draw.
private struct KeptTabs<Content: View>: View {
    @Environment(\.scenePhase) private var scenePhase
    @Binding var selection: AppTab
    @ViewBuilder let content: (AppTab) -> Content
    @State private var day = DayKey.string(Date(), calendar: .training)

    var body: some View {
        TabView(selection: $selection) {
            ForEach(AppTab.allCases, id: \.self) { tab in
                content(tab)
                    .toolbarVisibility(.hidden, for: .tabBar)
                    .tag(tab)
            }
        }
        .id(day)
        .onChange(of: scenePhase) { _, phase in
            let today = DayKey.string(Date(), calendar: .training)
            if phase == .active, today != day { day = today }
        }
    }
}

/// Bottom tab bar: five icon tabs in a floating capsule worked with the logo border's stitches: maroon thread on
/// cream in light mode, gold on navy in dark. The selected tab sits in a solid tile; the Home tab, where a session is
/// resumed, carries a dot in the same colour while one is running.
struct CurseTabBar: View {
    @Environment(\.palette) private var palette
    @Binding var selection: AppTab
    let sessionActive: Bool

    /// Height of a tab's row.
    private static let row: CGFloat = 52
    /// Room above and below the capsule.
    private static let above: CGFloat = 6, below: CGFloat = 2
    /// The whole bar's height: what it takes from the bottom safe area.
    static let height = above + row + below

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                ForEach(AppTab.allCases, id: \.self) { tab in
                    let selected = tab == selection
                    Button {
                        selection = tab
                        Haptics.tick()
                    } label: {
                        MotifIcon(motif: tab.motif, size: 26)
                            .foregroundStyle((selected ? palette.barSelectedInk : palette.barInk).color)
                            .frame(width: 54, height: 44)
                            .background {
                                if selected {
                                    Capsule().fill(palette.barSelectedFill.color)
                                }
                            }
                            .overlay(alignment: .topTrailing) {
                                if tab == .home && sessionActive && !selected {
                                    Circle().fill(palette.barSelectedFill.color).frame(width: 8, height: 8).offset(x: -10, y: 6)
                                }
                            }
                            .frame(maxWidth: .infinity, minHeight: Self.row)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(tab.term.english + (tab == .home && sessionActive ? ", session running" : ""))
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
            .padding(.horizontal, 4)
            .background {
                Capsule().fill(palette.barFill.color)
                    .overlay { StitchField(tone: palette.barStitch).clipShape(Capsule()) }
                    .overlay { Capsule().strokeBorder(palette.barRim.color, lineWidth: 1.25) }
                    .shadow(color: palette.shadow.color, radius: 5, x: 0, y: 2)
            }
            .padding(.horizontal, 14)
            .padding(.top, Self.above)
            .padding(.bottom, Self.below)
            // Nothing solid behind the capsule: scrolled content fades out under it.
            .background {
                LinearGradient(colors: [palette.canvas.alpha(0).color, palette.canvas.color],
                               startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 0.5))
                    .ignoresSafeArea(edges: .bottom)
                    .allowsHitTesting(false)
            }
        }
    }
}
