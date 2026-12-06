import AVFoundation
import SwiftUI

/// The scan flow, shown over the Food screen: the camera with the tray gathering under it, then the tray review.
/// Logging the tray closes the flow.
struct ScanFlow: View {
    @Environment(\.dismiss) private var dismiss
    let day: Date
    @State private var meal: Meal
    @State private var tray = FoodTray()
    @State private var reviewing = false

    init(day: Date, meal: Meal) {
        self.day = day
        _meal = State(initialValue: meal)
    }

    var body: some View {
        NavigationStack {
            ScanScreen(tray: $tray, onReview: { reviewing = true }, onClose: { dismiss() })
                .toolbar(.hidden, for: .navigationBar)
                .navigationDestination(isPresented: $reviewing) {
                    TrayReview(tray: $tray, meal: $meal, day: day, onLogged: { dismiss() })
                        .toolbar(.hidden, for: .navigationBar)
                }
        }
    }
}

/// The camera screen of the scan flow (the "Quiet" take, Corners viewfinder): the world dimmed outside a clear
/// aiming zone held by four thin cream corner marks, which close in gold on a barcode when it is caught. Under the
/// zone, a hint or the last thing that happened, then the ways to add a food. The tray gathers on a cream sheet at
/// the foot, with the one maroon button.
struct ScanScreen: View {
    /// What the snapshot tests draw in place of the live camera.
    enum Preview: Equatable { case aiming, caught, label, noCamera }

    private enum Way: CaseIterable, Identifiable {
        case barcode, label, search, photo
        var id: Self { self }
        var title: String {
            switch self {
            case .barcode: "Barcode"
            case .label: "Label"
            case .search: "Search"
            case .photo: "Photo"
            }
        }
    }

    private enum CameraState { case starting, live, denied, unavailable }

    @Environment(\.palette) private var palette
    @Environment(\.displayScale) private var displayScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.openURL) private var openURL
    @Binding var tray: FoodTray
    let onReview: () -> Void
    let onClose: () -> Void
    let preview: Preview?

    @State private var mode: ScanCamera.Mode
    @State private var camera: CameraState
    @State private var searching = false
    @State private var visible = true
    @State private var confirmingClose = false
    @State private var torch = false
    /// The aiming zone in window coordinates, where the scanner looks.
    @State private var zone: CGRect = .zero
    /// The last barcode caught, in window coordinates, while the marks hold it.
    @State private var caught: CGRect?
    /// When it was caught: once the marks close on it a gold thread sews each one. Nil with Reduce Motion, where
    /// the marks simply turn gold.
    @State private var sewing: Date?
    @State private var catches = 0
    @State private var note: ScanNote?
    @State private var notes = 0
    @State private var reading: NutritionLabel.Reading?
    @State private var gate = ScanGate()
    /// Barcodes already looked up, so a second pack adds without asking the network again.
    @State private var found: [String: TrayItem] = [:]
    @State private var pending: Set<String> = []

    init(tray: Binding<FoodTray>, onReview: @escaping () -> Void, onClose: @escaping () -> Void,
         preview: Preview? = nil) {
        _tray = tray
        self.onReview = onReview
        self.onClose = onClose
        self.preview = preview
        _mode = State(initialValue: preview == .label ? .label : .barcode)
        _camera = State(initialValue: preview == .noCamera ? .denied : preview == nil ? .starting : .live)
        _note = State(initialValue: preview == .caught ? .oneMore("Medjool dates") : nil)
        _reading = State(initialValue: preview == .label ? Self.sampleReading : nil)
    }

    private static let sampleReading = Per100g(kcal: 277, protein: 1.8, carbs: 75, fat: 0.2)
        .map { NutritionLabel.Reading(per100g: $0, servingGrams: 24) }

    /// The aiming zone on a screen `width` wide: wide and short for a barcode, near square for a label's table.
    nonisolated static func zoneSize(width: CGFloat, mode: ScanCamera.Mode) -> CGSize {
        switch mode {
        case .barcode:
            let zone = min(width - 114, 320)
            return CGSize(width: zone, height: (zone * 0.8).rounded())
        case .label:
            let zone = min(width - 64, 360)
            return CGSize(width: zone, height: (zone * 0.92).rounded())
        }
    }

    private var snap: Animation? { reduceMotion ? nil : .spring(duration: 0.32, bounce: 0.12) }

    var body: some View {
        GeometryReader { geo in
            let size = Self.zoneSize(width: geo.size.width, mode: mode)
            let band = palette.deepFill.alpha(0.75).color
            ZStack {
                backdrop.ignoresSafeArea()
                // Navy bands behind the head and the foot, so their text holds over a bright picture.
                LinearGradient(stops: [.init(color: band, location: 0), .init(color: band, location: 0.6),
                                       .init(color: band.opacity(0), location: 1)],
                               startPoint: .top, endPoint: .bottom)
                    .frame(height: geo.safeAreaInsets.top + 150)
                    .frame(maxHeight: .infinity, alignment: .top)
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
                VStack(spacing: 0) {
                    topBar.zIndex(1)
                    Spacer(minLength: 8)
                    finder(width: size.width, height: size.height)
                        .layoutPriority(1)
                    VStack(spacing: 0) {
                        message
                            .frame(height: Metrics.minTarget)
                            .padding(.top, 14)
                        wayRow
                            .padding(.top, 24)
                    }
                    .background(alignment: .top) {
                        LinearGradient(stops: [.init(color: band.opacity(0), location: 0),
                                               .init(color: band, location: 0.2), .init(color: band, location: 1)],
                                       startPoint: .top, endPoint: .bottom)
                            .padding(.bottom, -64)
                            .allowsHitTesting(false)
                    }
                    .zIndex(1)
                    Spacer(minLength: 8).frame(maxHeight: 22)
                    traySheet.zIndex(1)
                }
            }
        }
        .task { await prepareCamera() }
        .task(id: catches) { await release(after: .milliseconds(1200)) { caught = nil } }
        .task(id: notes) { await release(after: .milliseconds(2400)) { note = nil } }
        .onAppear { visible = true }
        .onDisappear {
            visible = false
            if torch {
                ScanCamera.setTorch(false)
                torch = false
            }
        }
        .sheet(isPresented: $searching) {
            FoodSearchSheet(onPick: {
                put($0)
                searching = false
            })
        }
        .confirmationDialog("Discard this tray?", isPresented: $confirmingClose, titleVisibility: .visible) {
            Button("Discard \(itemCount(tray.items.count))", role: .destructive) { onClose() }
            Button("Keep scanning", role: .cancel) {}
        } message: {
            Text("The foods on it won't be logged.")
        }
    }

    // MARK: Camera

    @ViewBuilder
    private var backdrop: some View {
        if let preview, preview != .noCamera {
            palette.deepFill.mixed(with: palette.hardware, 0.35).color
        } else if camera == .live {
            ScanCamera(mode: mode, isActive: visible && !searching && !confirmingClose,
                       regionOfInterest: zone.isEmpty ? nil : zone,
                       onBarcode: { scanned($0, at: $1) },
                       onText: { read($0) },
                       onUnavailable: { camera = .unavailable })
                .id(mode)
        } else {
            palette.deepFill.color
        }
    }

    private func prepareCamera() async {
        guard preview == nil else { return }
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            camera = ScanCamera.isAvailable ? .live : .unavailable
        case .notDetermined:
            let granted = await AVCaptureDevice.requestAccess(for: .video)
            camera = !granted ? .denied : ScanCamera.isAvailable ? .live : .unavailable
        case .denied, .restricted:
            camera = .denied
        @unknown default:
            camera = .unavailable
        }
    }

    /// Waits, then runs `action` with animation; a newer wait cancels this one, which then does nothing.
    private func release(after delay: Duration, _ action: @escaping () -> Void) async {
        guard preview == nil else { return }
        do {
            try await Task.sleep(for: delay)
        } catch {
            return
        }
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.25), action)
    }

    // MARK: Finder

    /// The aiming zone: clear, with the world around it dimmed and the four corner marks on it. When a barcode is
    /// caught the clear window and the marks close in on it.
    private func finder(width: CGFloat, height: CGFloat) -> some View {
        Color.clear
            .frame(width: width)
            .frame(minHeight: 140, maxHeight: height)
            .background {
                GeometryReader { geo in
                    let bounds = CGRect(origin: .zero, size: geo.size)
                    let origin = geo.frame(in: .global).origin
                    let target = caughtFrame(in: bounds, origin: origin)
                    let held = target != nil
                    let frame = target ?? bounds
                    // With no picture there is nothing to dim or aim at: the ground stays one plain navy.
                    if camera == .live || camera == .starting {
                        ZStack {
                            if let preview, preview != .noCamera { standIn(preview, in: bounds) }
                            FinderScrim(hole: frame)
                                .fill(palette.deepFill.alpha(camera == .live ? 0.42 : 0).color,
                                      style: FillStyle(eoFill: true))
                            let marks = CornerMarks(frame: frame, length: held ? 16 : 26, scale: displayScale)
                            let sewn = held ? sewing : nil
                            // A navy keyline under the marks, so cream and gold both hold over a pale pack.
                            marks.stroke(palette.deepFill.alpha(0.5).color, lineWidth: 1)
                            // While a thread sews them the marks stay cream beneath it; its gold covers them.
                            marks.fill((held && sewn == nil ? palette.hardware : palette.deepInk).color)
                            if let sewn, let target {
                                let snap = { (value: CGFloat) in (value * displayScale).rounded() / displayScale }
                                SewnCorners(box: CGRect(x: snap(target.minX), y: snap(target.minY),
                                                        width: snap(target.width), height: snap(target.height)),
                                            arm: snap(16), thickness: snap(3), start: sewn)
                            }
                        }
                        .accessibilityHidden(true)
                    }
                }
            }
            .overlay {
                if camera == .denied || camera == .unavailable { cameraOff }
            }
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { zone = $0 }
    }

    /// In place of the viewfinder when there is no picture: why, and that search still works.
    private var cameraOff: some View {
        VStack(spacing: 6) {
            Text(camera == .denied ? "Camera access is off" : "The camera isn't available")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(palette.deepInk.color)
            Text("Search still works.")
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(palette.deepInk.alpha(0.75).color)
            if camera == .denied {
                Button("Open Settings") {
                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                }
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(palette.deepFill.color)
                .padding(.horizontal, 18)
                .frame(minHeight: Metrics.minTarget)
                .background(Capsule().fill(palette.deepInk.color))
                .padding(.top, 10)
            }
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, 16)
    }

    /// Where the caught barcode sits in the zone's own space, padded so the marks clear its bars.
    private func caughtFrame(in bounds: CGRect, origin: CGPoint) -> CGRect? {
        if preview == .caught { return Self.standInBarcode(in: bounds).insetBy(dx: -8, dy: -8) }
        return caught.map { $0.offsetBy(dx: -origin.x, dy: -origin.y).insetBy(dx: -8, dy: -8) }
    }

    private static func standInBarcode(in bounds: CGRect) -> CGRect {
        CGRect(x: (bounds.midX - 60.5).rounded(), y: (bounds.midY - 22).rounded(), width: 121, height: 56)
    }

    /// A pack of dates, or a nutrition table, drawn where the camera's picture would be, for snapshots.
    @ViewBuilder
    private func standIn(_ preview: Preview, in bounds: CGRect) -> some View {
        let pale = palette.deepInk.mixed(with: palette.hardware, 0.15)
        let dark = palette.deepFill.mixed(with: palette.hardware, 0.3)
        if preview == .label {
            VStack(alignment: .leading, spacing: 9) {
                Text("Nutrition").font(.system(size: 17, weight: .heavy))
                Rectangle().fill(dark.color).frame(height: 2)
                ForEach(["Energy 1159 kJ / 277 kcal", "Fat 0.2 g", "Carbohydrate 75 g", "of which sugars 66 g",
                         "Protein 1.8 g", "Salt 0 g"], id: \.self) { line in
                    Text(line).font(.system(size: 13, weight: .semibold))
                    Rectangle().fill(dark.alpha(0.4).color).frame(height: 1)
                }
            }
            .foregroundStyle(dark.color)
            .padding(16)
            .frame(width: bounds.width - 40, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 4).fill(pale.color))
            .rotationEffect(.degrees(-2))
            .position(x: bounds.midX, y: bounds.midY + 8)
        } else {
            let code = Self.standInBarcode(in: bounds)
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 10)
                    .fill(palette.hardware.mixed(with: palette.deepFill, 0.45).color)
                    .frame(width: 183, height: 170)
                    .offset(x: bounds.midX - 91.5, y: bounds.midY - 100)
                Text("MEDJOOL")
                    .font(.system(size: 15, weight: .heavy))
                    .foregroundStyle(dark.color)
                    .frame(width: 155, height: 52)
                    .background(RoundedRectangle(cornerRadius: 6).fill(pale.color))
                    .offset(x: bounds.midX - 77.5, y: bounds.midY - 86)
                Canvas { context, size in
                    context.fill(Path(roundedRect: CGRect(origin: .zero, size: size), cornerRadius: 3),
                                 with: .color(pale.color))
                    var x: CGFloat = 7
                    let widths: [CGFloat] = [3, 1.5, 4, 2, 3, 1.5, 4, 2, 2.5, 1.5, 3, 4, 2, 1.5, 3]
                    var index = 0
                    while x < size.width - 9 {
                        context.fill(Path(CGRect(x: x, y: 6, width: widths[index % widths.count],
                                                 height: size.height - 12)), with: .color(palette.deepFill.color))
                        x += widths[index % widths.count] + 2.2
                        index += 1
                    }
                }
                .frame(width: code.width, height: code.height)
                .offset(x: code.minX, y: code.minY)
            }
            .frame(width: bounds.width, height: bounds.height, alignment: .topLeading)
        }
    }

    // MARK: Top bar

    private var topBar: some View {
        let showsTorch = preview.map { $0 != .noCamera } ?? (camera == .live && ScanCamera.hasTorch)
        return HStack {
            glassButton("xmark", label: "Close") {
                if tray.isEmpty { onClose() } else { confirmingClose = true }
            }
            Spacer(minLength: 8)
            VStack(spacing: 3) {
                Text(Lexicon.scan.english.uppercased())
                    .font(.display(12, weight: .semibold)).tracking(1.9)
                    .foregroundStyle(palette.deepInk.color)
                    .accessibilityAddTraits(.isHeader)
                Text(Lexicon.scan.arabic)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(palette.hardware.color)
                    .accessibilityHidden(true)
            }
            Spacer(minLength: 8)
            if showsTorch {
                glassButton(torch ? "flashlight.on.fill" : "flashlight.off.fill",
                            label: torch ? "Turn the torch off" : "Turn the torch on") {
                    if ScanCamera.setTorch(!torch) { torch.toggle() }
                }
            } else {
                Color.clear.frame(width: Metrics.minTarget, height: Metrics.minTarget)
            }
        }
        .padding(.horizontal, 12)
        .padding(.top, 4)
    }

    private func glassButton(_ symbol: String, label: String, action: @escaping () -> Void) -> some View {
        Button {
            action()
            Haptics.tick()
        } label: {
            Image(systemName: symbol)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(palette.deepInk.color)
                .frame(width: Metrics.minTarget, height: Metrics.minTarget)
                .background(Circle().fill(palette.deepInk.alpha(0.14).color))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    // MARK: Message

    /// One line under the zone: what just happened, the label read and ready to add, or what to do.
    @ViewBuilder
    private var message: some View {
        if let note {
            toast(note)
                .transition(.opacity.combined(with: .scale(scale: 0.96)))
        } else if mode == .label, camera == .live, let reading {
            addLabelButton(reading)
                .transition(.opacity)
        } else {
            hint
        }
    }

    private func toast(_ note: ScanNote) -> some View {
        // Navy glass, not cream: a status, so it must not look like the cream buttons.
        HStack(spacing: 8) {
            Rhombus()
                .fill((note.isGood ? palette.hardware : palette.deepInk.alpha(0.6)).color)
                .frame(width: 8, height: 8)
            (Text(note.lead).foregroundStyle(palette.deepInk.color)
             + Text(" · \(note.rest)").font(.system(size: 14, weight: .medium))
                .foregroundStyle(palette.deepInk.alpha(0.75).color))
                .lineLimit(1)
        }
        .font(.system(size: 14, weight: .semibold))
        .padding(.horizontal, 16)
        .frame(height: 32)
        .background(Capsule().fill(palette.deepFill.alpha(0.7).color))
        .padding(.horizontal, 24)
        .accessibilityElement(children: .combine)
    }

    private func addLabelButton(_ reading: NutritionLabel.Reading) -> some View {
        Button {
            put(TrayItem(label: reading))
            self.reading = nil
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "plus").font(.system(size: 13, weight: .bold))
                (Text("Add label")
                 + Text(" · \(Int(reading.per100g.kcal.rounded())) kcal per 100 g").font(.system(size: 14, weight: .medium))
                    .foregroundStyle(palette.deepFill.mixed(with: palette.deepInk, 0.35).color))
                    .lineLimit(1)
            }
            .font(.system(size: 14, weight: .semibold))
            .foregroundStyle(palette.deepFill.color)
            .padding(.horizontal, 18)
            .frame(minHeight: Metrics.minTarget)
            .background(Capsule().fill(palette.deepInk.color))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityHint("Puts this food on the tray")
    }

    /// What to do, while there is a picture; without one the zone itself says why.
    @ViewBuilder
    private var hint: some View {
        if camera == .live || camera == .starting {
            hintText(mode == .barcode ? "Point at a barcode" : "Point at the nutrition table")
        }
    }

    private func hintText(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 14, weight: .medium))
            .foregroundStyle(palette.deepInk.alpha(0.85).color)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 24)
    }

    // MARK: Ways

    private var wayRow: some View {
        let current: Way = searching ? .search : mode == .label ? .label : .barcode
        return HStack(spacing: 0) {
            ForEach(Way.allCases) { way in
                let selected = way == current
                Button { choose(way) } label: {
                    VStack(spacing: 5) {
                        HStack(spacing: 4) {
                            Text(way.title)
                            if way == .photo {
                                Text("PRO")
                                    .font(.system(size: 11, weight: .heavy)).tracking(0.7)
                                    .foregroundStyle(palette.hardware.color)
                            }
                        }
                        Rhombus()
                            .fill(palette.hardware.color)
                            .frame(width: 7, height: 7)
                            .opacity(selected ? 1 : 0)
                    }
                    .font(.system(size: 14, weight: selected ? .bold : .medium))
                    .foregroundStyle(palette.deepInk.alpha(selected ? 1 : 0.7).color)
                    .frame(maxWidth: .infinity, minHeight: Metrics.minTarget)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(way == .photo ? "Photo, Pro" : way.title)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(.horizontal, 20)
    }

    private func choose(_ way: Way) {
        Haptics.tick()
        switch way {
        case .barcode, .label:
            let next: ScanCamera.Mode = way == .barcode ? .barcode : .label
            guard next != mode else { return }
            withAnimation(snap) {
                mode = next
                reading = nil
                caught = nil
                note = nil
            }
            torch = false
        case .search:
            searching = true
        case .photo:
            show(.photoLater)
        }
    }

    // MARK: Scanning

    private func scanned(_ raw: String, at rect: CGRect) {
        guard mode == .barcode, let code = Barcode.normalized(raw), gate.admits(code, at: .now) else { return }
        withAnimation(snap) { caught = rect }
        sewing = reduceMotion ? nil : .now
        catches += 1
        Haptics.tick()
        if let item = found[code] {
            put(item)
        } else if pending.insert(code).inserted {
            Task { await lookUp(code) }
        }
    }

    private func lookUp(_ code: String) async {
        defer { pending.remove(code) }
        do throws(FoodLookup.Failure) {
            guard let item = try await FoodLookup().food(barcode: code) else {
                show(.notFound)
                return
            }
            found[code] = item
            put(item)
        } catch {
            show(error == .offline ? .offline : .failed)
        }
    }

    private func read(_ lines: [String]) {
        guard mode == .label, let next = NutritionLabel.read(lines), next != reading else { return }
        withAnimation(snap) { reading = next }
    }

    /// Puts a food on the tray and says so.
    private func put(_ item: TrayItem) {
        let before = tray.items.count
        let added = withAnimation(reduceMotion ? nil : .easeOut(duration: 0.2)) { tray.add(item) }
        guard added else {
            show(.trayFull)
            return
        }
        Haptics.done()
        if item.source == .label {
            show(.labelAdded)
        } else {
            show(tray.items.count > before ? .added(item.name) : .oneMore(item.name))
        }
    }

    private func show(_ next: ScanNote) {
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.2)) { note = next }
        notes += 1
        AccessibilityNotification.Announcement("\(next.lead), \(next.rest)").post()
    }

    // MARK: Tray

    private var traySheet: some View {
        let count = tray.items.count
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .lastTextBaseline) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(Lexicon.tray.english.uppercased())
                        .font(.display(11, weight: .bold)).tracking(1.8)
                        .foregroundStyle(palette.inkPrimary.color)
                        .accessibilityAddTraits(.isHeader)
                    Text(Lexicon.tray.arabic)
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(palette.hardwareInk.color)
                        .accessibilityHidden(true)
                }
                Spacer(minLength: 8)
                (Text(tray.kcal.formatted()).font(.display(24, weight: .bold).monospacedDigit())
                 + Text(" KCAL").font(.display(11, weight: .bold)).tracking(1.3))
                    .foregroundStyle(palette.inkPrimary.color)
                    .accessibilityLabel("\(tray.kcal) kilocalories")
            }
            SaduTeethRule(tone: palette.hardware)
                .padding(.top, 10)
                .padding(.bottom, 2)
            trayRows
                .frame(height: 92)
            Button(action: onReview) {
                Text(count == 0 ? "Review" : "Review \(itemCount(count))").frame(maxWidth: .infinity)
            }
            .buttonStyle(FlatPillStyle())
            .disabled(tray.isEmpty)
            .padding(.top, 10)
        }
        .padding(.horizontal, 22)
        .padding(.top, 18)
        .padding(.bottom, 8)
        .background {
            UnevenRoundedRectangle(topLeadingRadius: 26, topTrailingRadius: 26, style: .continuous)
                .fill(palette.canvas.color)
                .ignoresSafeArea(edges: .bottom)
        }
    }

    private func itemCount(_ count: Int) -> String { "\(count) \(count == 1 ? "item" : "items")" }

    /// The foods so far, two rows in view; past two the list scrolls, keeping the newest in sight.
    @ViewBuilder
    private var trayRows: some View {
        if tray.isEmpty {
            Text("Foods you scan gather here.")
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(palette.inkMuted.color)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        } else if tray.items.count <= 2 {
            VStack(spacing: 0) {
                ForEach(tray.items) { trayRow($0) }
                Spacer(minLength: 0)
            }
        } else {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(tray.items) { trayRow($0).id($0.id) }
                    }
                }
                .scrollIndicators(.hidden)
                .onChange(of: tray.items.count, initial: true) { _, _ in
                    if let last = tray.items.last?.id { proxy.scrollTo(last, anchor: .bottom) }
                }
            }
        }
    }

    private func trayRow(_ item: TrayItem) -> some View {
        let amount: String? = item.serving == nil ? "\(Fmt.weight(item.grams)) g"
            : item.count > 1 ? "× \(Fmt.weight(item.count))" : nil
        return HStack(spacing: 8) {
            HStack(spacing: 6) {
                Text(item.name.isEmpty ? "Unnamed food" : item.name)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(palette.inkPrimary.color)
                    .lineLimit(1)
                if let amount {
                    Text(amount)
                        .font(.system(size: 14, weight: .medium).monospacedDigit())
                        .foregroundStyle(palette.inkMuted.color)
                        .fixedSize()
                }
            }
            Spacer(minLength: 8)
            Text(item.draft.kcal.formatted())
                .font(.system(size: 15, weight: .semibold).monospacedDigit())
                .foregroundStyle(palette.inkPrimary.color)
            Button {
                withAnimation(reduceMotion ? nil : .easeOut(duration: 0.2)) { tray.remove(id: item.id) }
                Haptics.tick()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(palette.inkMuted.color)
                    .frame(width: Metrics.minTarget, height: Metrics.minTarget, alignment: .trailing)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Remove \(item.name.isEmpty ? "unnamed food" : item.name)")
        }
        .frame(height: 46)
        .overlay(alignment: .top) {
            if item.id != tray.items.first?.id { Hairline() }
        }
    }
}

// MARK: - Viewfinder shapes

/// The Corners viewfinder's four marks: two thin arms at each corner of `frame`, cut square at their ends, the
/// arms snapped to whole pixels.
struct CornerMarks: Shape {
    var frame: CGRect
    var length: CGFloat
    var thickness: CGFloat = 3
    var scale: CGFloat = 3

    nonisolated var animatableData: AnimatablePair<RectData, CGFloat> {
        get { AnimatablePair(frame.animatable, length) }
        set {
            frame = CGRect(animatable: newValue.first)
            length = newValue.second
        }
    }

    nonisolated func path(in _: CGRect) -> Path {
        Self.marks(around: frame, length: length, thickness: thickness, scale: scale)
    }

    nonisolated static func marks(around frame: CGRect, length: CGFloat, thickness: CGFloat, scale: CGFloat) -> Path {
        let snap = { (value: CGFloat) in (value * scale).rounded() / scale }
        let box = CGRect(x: snap(frame.minX), y: snap(frame.minY), width: snap(frame.width), height: snap(frame.height))
        let arm = snap(min(length, box.width / 2, box.height / 2)), t = snap(thickness)
        let corners: [(x: CGFloat, y: CGFloat, dx: CGFloat, dy: CGFloat)] = [
            (box.minX, box.minY, 1, 1), (box.maxX, box.minY, -1, 1),
            (box.minX, box.maxY, 1, -1), (box.maxX, box.maxY, -1, -1),
        ]
        var path = Path()
        for corner in corners {
            let (x, y, dx, dy) = corner
            path.move(to: CGPoint(x: x, y: y + dy * arm))
            path.addLine(to: CGPoint(x: x, y: y))
            path.addLine(to: CGPoint(x: x + dx * arm, y: y))
            path.addLine(to: CGPoint(x: x + dx * arm, y: y + dy * t))
            path.addLine(to: CGPoint(x: x + dx * t, y: y + dy * t))
            path.addLine(to: CGPoint(x: x + dx * t, y: y + dy * arm))
            path.closeSubpath()
        }
        return path
    }
}

/// Everything outside the clear window `hole`, to be filled even-odd as the dim around the viewfinder. It runs far
/// past its own frame, so it covers the whole screen from wherever it sits.
struct FinderScrim: Shape {
    var hole: CGRect
    var radius: CGFloat = 0

    nonisolated var animatableData: RectData {
        get { hole.animatable }
        set { hole = CGRect(animatable: newValue) }
    }

    nonisolated func path(in rect: CGRect) -> Path {
        var path = Path(rect.insetBy(dx: -2400, dy: -2400))
        path.addRoundedRect(in: hole, cornerSize: CGSize(width: radius, height: radius), style: .continuous)
        return path
    }
}

typealias RectData = AnimatablePair<AnimatablePair<CGFloat, CGFloat>, AnimatablePair<CGFloat, CGFloat>>

private extension CGRect {
    var animatable: RectData {
        AnimatablePair(AnimatablePair(minX, minY), AnimatablePair(width, height))
    }

    init(animatable data: RectData) {
        self.init(x: data.first.first, y: data.first.second, width: data.second.first, height: data.second.second)
    }
}

/// A small upright diamond: the gold mark under the chosen way, and the bullet of a toast.
private struct Rhombus: Shape {
    nonisolated func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.midX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.midY))
        path.closeSubpath()
        return path
    }
}

// MARK: - Search

/// The Food screen's Search: find a food by name, then set its amount and meal on the tray review and log it. A food
/// the database doesn't have is typed in by hand instead.
struct FoodSearchFlow: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.palette) private var palette
    let day: Date
    @State private var meal: Meal
    @State private var tray = FoodTray()
    @State private var reviewing = false
    /// The form to type a food in, carrying the words searched; an item, so the sheet is built with them.
    @State private var typing: TypeIn?

    private struct TypeIn: Identifiable {
        let id = UUID()
        let name: String
    }

    init(day: Date, meal: Meal) {
        self.day = day
        _meal = State(initialValue: meal)
    }

    var body: some View {
        NavigationStack {
            FoodSearchSheet(pick: .opensReview, onPick: { item in
                // One food at a time: picking another after going back replaces it.
                tray = FoodTray()
                tray.add(item)
                reviewing = true
            }, onTypeIn: { typing = TypeIn(name: $0) })
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(isPresented: $reviewing) {
                TrayReview(tray: $tray, meal: $meal, day: day, onLogged: { dismiss() }, backTo: "search")
                    .toolbar(.hidden, for: .navigationBar)
            }
        }
        .presentationDetents([.large])
        .presentationBackground(palette.canvas.color)
        .sheet(item: $typing) { typeIn in
            AddFoodSheet(meal: meal, day: day, source: .manual, name: typeIn.name, onLogged: { dismiss() })
        }
    }
}

/// Finds a food by name on Open Food Facts and hands back the one chosen. The words typed are sent there; the sheet
/// says so before the first search.
struct FoodSearchSheet: View {
    private enum Phase: Equatable {
        case idle, searching, found([TrayItem]), none(String), failed(FoodLookup.Failure)
    }

    /// What tapping a result does, so its row shows the right mark.
    enum Pick: Equatable {
        /// Puts it on the scan screen's tray, alongside what's there: a "+".
        case addsToTray
        /// Opens it on its own in the tray review: a chevron.
        case opensReview
    }

    @Environment(\.palette) private var palette
    @Environment(\.dismiss) private var dismiss
    let pick: Pick
    let onPick: (TrayItem) -> Void
    /// Opens the form to type a food in by hand, with the words searched so far; nil leaves the way out.
    let onTypeIn: ((String) -> Void)?
    @State private var query = ""
    @State private var submitted = ""
    @State private var searches = 0
    @State private var phase = Phase.idle
    @FocusState private var focused: Bool

    init(pick: Pick = .addsToTray, onPick: @escaping (TrayItem) -> Void, onTypeIn: ((String) -> Void)? = nil) {
        self.pick = pick
        self.onPick = onPick
        self.onTypeIn = onTypeIn
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            header
            field
            results
        }
        .padding(.horizontal, 16)
        .padding(.top, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(palette.canvas.color.ignoresSafeArea())
        .presentationDetents([.large])
        .presentationBackground(palette.canvas.color)
        .task(id: searches) { await search() }
        .onAppear { focused = true }
    }

    /// The scan flow's quiet header, as on the scan screen and the tray review: close, then a small centred title.
    private var header: some View {
        HStack {
            Button { dismiss() } label: {
                Image(systemName: "xmark").font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(palette.inkPrimary.color)
                    .frame(width: Metrics.minTarget, height: Metrics.minTarget, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Close")
            Spacer(minLength: 8)
            VStack(spacing: 3) {
                Text("SEARCH FOODS")
                    .font(.display(12, weight: .semibold)).tracking(1.9)
                    .foregroundStyle(palette.inkPrimary.color)
                    .accessibilityLabel("Search foods")
                    .accessibilityAddTraits(.isHeader)
                Text(Lexicon.food.arabic)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(palette.hardwareInk.color)
                    .accessibilityHidden(true)
            }
            Spacer(minLength: 8)
            Color.clear.frame(width: Metrics.minTarget, height: Metrics.minTarget)
        }
    }

    private var field: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(palette.inkMuted.color)
                .accessibilityHidden(true)
            TextField("Food name", text: $query,
                      prompt: Text("Greek yogurt").foregroundStyle(palette.inkMuted.color))
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(palette.inkPrimary.color)
                .submitLabel(.search)
                .autocorrectionDisabled()
                .focused($focused)
                .accessibilityLabel("Food name")
                .onSubmit {
                    submitted = query.trimmingCharacters(in: .whitespacesAndNewlines)
                    searches += 1
                }
        }
        .padding(.horizontal, 14)
        .frame(minHeight: 48)
        .recessed(RoundedRectangle(cornerRadius: 12, style: .continuous), palette: palette)
    }

    @ViewBuilder
    private var results: some View {
        switch phase {
        case .idle:
            VStack(alignment: .leading, spacing: 2) {
                note("Searches Open Food Facts, the free food database. What you type is sent there to search.")
                typeInLink()
            }
        case .searching:
            ProgressView()
                .tint(palette.inkMuted.color)
                .frame(maxWidth: .infinity)
                .padding(.top, 24)
        case .none(let text):
            VStack(alignment: .leading, spacing: 2) {
                note("Nothing found for “\(text)”. Try fewer words.")
                typeInLink()
            }
        case .failed(let failure):
            VStack(alignment: .leading, spacing: 2) {
                note(failure == .offline ? "No connection. Search again when you're online."
                     : "The food database didn't answer. Try again.")
                typeInLink()
            }
        case .found(let items):
            ScrollView {
                LazyVStack(spacing: 0) {
                    // Above the list, so the way out isn't two screens down.
                    if onTypeIn != nil {
                        typeInLink("Not listed? Type it in yourself")
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Hairline()
                    }
                    ForEach(items) { item in
                        if item.id != items.first?.id { Hairline() }
                        resultRow(item)
                    }
                    Hairline()
                    Text("Data from Open Food Facts")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(palette.inkMuted.color)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.vertical, 16)
                }
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.immediately)
        }
    }

    /// The way to a food the database doesn't have, where the sheet was opened with one. Ink, not maroon: it's the
    /// fallback, and maroon is kept for the main action.
    @ViewBuilder
    private func typeInLink(_ title: String = "Type it in yourself") -> some View {
        if let onTypeIn {
            Button {
                onTypeIn(query.trimmingCharacters(in: .whitespacesAndNewlines))
            } label: {
                HStack(spacing: 6) {
                    Text(title)
                        .font(.system(size: 14, weight: .semibold))
                    Image(systemName: "arrow.right")
                        .font(.system(size: 11, weight: .semibold))
                        .accessibilityHidden(true)
                }
                .foregroundStyle(palette.inkPrimary.color)
                .frame(minHeight: Metrics.minTarget)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint("Opens a form for the food's name and calories")
        }
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 14, weight: .medium))
            .foregroundStyle(palette.inkMuted.color)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func resultRow(_ item: TrayItem) -> some View {
        let kcal = Int(item.per100g.kcal.rounded())
        let serving = item.serving.map { " · \(Fmt.weight($0.grams)) g serving" } ?? ""
        return Button {
            onPick(item)
            Haptics.tick()
        } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.name)
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(palette.inkPrimary.color)
                        .lineLimit(2)
                    // The calories are what's compared down the list, so they lead in ink.
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text("\(kcal) kcal")
                            .font(.system(size: 13, weight: .semibold).monospacedDigit())
                            .foregroundStyle(palette.inkPrimary.color)
                        Text("per 100 g\(serving)")
                            .font(.system(size: 12, weight: .medium).monospacedDigit())
                            .foregroundStyle(palette.inkMuted.color)
                    }
                    .lineLimit(1)
                }
                Spacer(minLength: 8)
                switch pick {
                case .addsToTray:
                    Image(systemName: "plus")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(palette.inkPrimary.color)
                        .frame(width: 36, height: 36)
                        .background(Circle().fill((palette.logoNeedsEdge ? palette.tile : palette.recessed).color))
                case .opensReview:
                    Image(systemName: "chevron.right")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(palette.inkMuted.color)
                }
            }
            .frame(minHeight: 62)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(item.name), \(kcal) kilocalories per 100 grams")
        .accessibilityHint(pick == .addsToTray ? "Puts it on the tray" : "Opens it to set the amount and log it")
    }

    private func search() async {
        let text = submitted
        guard searches > 0, text.count >= 2 else { return }
        phase = .searching
        do throws(FoodLookup.Failure) {
            let items = try await FoodLookup().search(text)
            guard !Task.isCancelled else { return }
            phase = items.isEmpty ? .none(text) : .found(items)
        } catch {
            guard !Task.isCancelled else { return }
            phase = .failed(error)
        }
    }
}
