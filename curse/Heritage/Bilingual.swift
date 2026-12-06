import SwiftUI

/// Every English ↔ Arabic pairing the interface uses, in Modern Standard Arabic. English carries every function;
/// Arabic is a secondary pairing and is never shown alone.
enum Lexicon: String, CaseIterable, Sendable {
    case brand, home, workout, settings
    case goodMorning, goodEvening, thisWeek, todaysWorkout, sessionInProgress, startSession
    case volume, muscleVolume, streak, cadence, trainingLoad, dailyChecklist, history
    case session, rest, restTimer, nextSet, sessionLoad
    case weight, reps, sets, rir
    case appearance, units, exerciseLibrary
    case clockIn, todaysMuscles, exercises, pulley, endSession, logSet
    case body, muscleLoad, weeklyVolume, high, moderate, low, notTrained, bodyWeight, front, back
    case week, sessions
    case progress, strength
    case presets, quickCustom, yourPlan, mode, complete
    case food, calories, macros, protein, carbs, fat, breakfast, lunch, snacks, dinner
    case scan, tray, yourTray

    var english: String {
        switch self {
        case .brand: "Elixir"
        case .home: "Home"
        case .workout: "Workout"
        case .settings: "Settings"
        case .goodMorning: "Good Morning"
        case .goodEvening: "Good Evening"
        case .thisWeek: "This Week"
        case .todaysWorkout: "Today's Workout"
        case .sessionInProgress: "Session in Progress"
        case .startSession: "Start Session"
        case .volume: "Volume"
        case .muscleVolume: "Muscle Volume"
        case .streak: "Streak"
        case .cadence: "Cadence"
        case .trainingLoad: "Training Load"
        case .dailyChecklist: "Daily Checklist"
        case .history: "History"
        case .session: "Session"
        case .rest: "Rest"
        case .restTimer: "Rest Timer"
        case .nextSet: "Next Set"
        case .sessionLoad: "Session Load"
        case .weight: "Weight"
        case .reps: "Reps"
        case .sets: "Sets"
        case .rir: "RIR"
        case .appearance: "Appearance"
        case .units: "Units"
        case .exerciseLibrary: "Exercise Library"
        case .clockIn: "Clock In"
        case .todaysMuscles: "Today's Muscles"
        case .exercises: "Exercises"
        case .pulley: "Pulley"
        case .endSession: "End Session"
        case .logSet: "Log Set"
        case .body: "Body"
        case .muscleLoad: "Muscle Load"
        case .weeklyVolume: "Weekly Volume"
        case .high: "High"
        case .moderate: "Moderate"
        case .low: "Low"
        case .notTrained: "Not Trained"
        case .bodyWeight: "Body Weight"
        case .front: "Front"
        case .back: "Back"
        case .week: "Week"
        case .sessions: "Sessions"
        case .progress: "Progress"
        case .strength: "Strength"
        case .presets: "Presets"
        case .quickCustom: "Quick Custom"
        case .yourPlan: "Your Plan"
        case .mode: "Mode"
        case .complete: "Complete"
        case .food: "Food"
        case .calories: "Calories"
        case .macros: "Macros"
        case .protein: "Protein"
        case .carbs: "Carbs"
        case .fat: "Fat"
        case .breakfast: "Breakfast"
        case .lunch: "Lunch"
        case .snacks: "Snacks"
        case .dinner: "Dinner"
        case .scan: "Scan"
        case .tray: "Tray"
        case .yourTray: "Your Tray"
        }
    }

    var arabic: String {
        switch self {
        case .brand: "الإكسير"                           // al-iksīr: the Arabic word English borrowed as "elixir"
        case .home: "الرئيسية"                           // home (screen)
        case .workout: "التمرين"                         // the workout
        case .settings: "الإعدادات"                      // settings
        case .goodMorning: "صباح الخير"                  // good morning
        case .goodEvening: "مساء الخير"                  // good afternoon / evening
        case .thisWeek: "هذا الأسبوع"                    // this week
        case .todaysWorkout: "تمرين اليوم"               // today's workout
        case .sessionInProgress: "جلسة جارية"          // an ongoing session
        case .startSession: "ابدأ الجلسة"                // start the session
        case .volume: "الحجم التدريبي"                   // training volume
        case .muscleVolume: "الحجم التدريبي للعضلات"     // training volume per muscle
        case .streak: "أسابيع متتالية"                   // consecutive weeks
        case .cadence: "وتيرة التمرين"                   // training frequency / pace
        case .trainingLoad: "الحمل التدريبي"             // training load
        case .dailyChecklist: "قائمة المهام اليومية"     // daily task list
        case .history: "السجل"                           // the log / record
        case .session: "الجلسة"                          // the session
        case .rest: "راحة"                               // rest
        case .restTimer: "مؤقت الراحة"                   // rest timer
        case .nextSet: "المجموعة التالية"                // the next set
        case .sessionLoad: "حمل الجلسة"                  // session load
        case .weight: "الوزن"                            // weight
        case .reps: "التكرارات"                          // repetitions
        case .sets: "المجموعات"                          // sets (gym usage)
        case .rir: "التكرارات الاحتياطية"                // reps in reserve
        case .appearance: "المظهر"                       // appearance
        case .units: "الوحدات"                           // units
        case .exerciseLibrary: "مكتبة التمارين"          // exercise library
        case .clockIn: "تسجيل الحضور"                    // registering attendance
        case .todaysMuscles: "عضلات اليوم"              // today's muscles
        case .exercises: "التمارين"                      // the exercises
        case .pulley: "البكرة"                           // the pulley
        case .endSession: "إنهاء الجلسة"                 // ending the session
        case .logSet: "تسجيل المجموعة"                   // recording the set
        case .body: "الجسم"                              // the body
        case .muscleLoad: "حمل العضلات"                 // load of the muscles
        case .weeklyVolume: "حجم الأسبوع"               // the week's volume
        case .high: "مرتفع"                              // high
        case .moderate: "متوسط"                          // medium
        case .low: "منخفض"                               // low
        case .notTrained: "غير مُدرَّب"                    // not trained
        case .bodyWeight: "وزن الجسم"                    // body weight
        case .front: "الأمام"                            // the front
        case .back: "الخلف"                              // the back
        case .week: "الأسبوع"                            // the week
        case .sessions: "الجلسات"                        // the sessions
        case .progress: "التقدّم"                         // progress
        case .strength: "القوة"                          // strength
        case .presets: "البرامج"                         // the programmes
        case .quickCustom: "تمرين سريع"                  // a quick workout
        case .yourPlan: "خطتك"                           // your plan
        case .mode: "وضع التمرين"                        // the workout mode
        case .complete: "إتمام التمرين"                  // completing the exercise
        case .food: "الطعام"                              // food
        case .calories: "السعرات الحرارية"               // calories (lit. heat calories)
        case .macros: "العناصر الغذائية"                 // nutrients
        case .protein: "البروتين"                        // protein
        case .carbs: "الكربوهيدرات"                      // carbohydrates
        case .fat: "الدهون"                              // fats
        case .breakfast: "الفطور"                        // breakfast
        case .lunch: "الغداء"                            // lunch
        case .snacks: "الوجبات الخفيفة"                  // light meals, snacks
        case .dinner: "العشاء"                           // dinner
        case .scan: "مسح ضوئي"                           // optical scan (مسح alone also means wipe)
        case .tray: "الصينية"                            // the serving tray
        case .yourTray: "صينيتك"                         // your tray
        }
    }
}

extension Font {
    /// Wide geometric display face (SF Pro Expanded) used for caps titles and labels.
    static func display(_ size: CGFloat, weight: Font.Weight = .bold) -> Font {
        .system(size: size, weight: weight).width(.expanded)
    }
}

/// English-primary label with its Arabic pairing beneath.
/// `.title`: wide-tracked caps screen titles in the logo's maroon, Arabic beneath (between gold dashes when centred).
/// `.section`: small wide caps labels in ink with the Arabic in the accent. Arabic uses the system Arabic face and is hidden from VoiceOver so the spoken label stays English.
struct BiLabel: View {
    enum Style { case title, section }

    @Environment(\.palette) private var palette
    let term: Lexicon
    var style: Style = .section
    var size: CGFloat
    var alignment: HorizontalAlignment = .leading
    var isHeader = true
    /// Overrides the English text (for example a count suffix); the Arabic stays the term's pairing.
    var englishOverride: String?
    var lines = 1
    /// False on a card that already sets the term large behind its content with `lettered`, so the same word is
    /// not read twice.
    var showsArabic = true

    init(_ term: Lexicon, style: Style = .section, size: CGFloat? = nil, alignment: HorizontalAlignment = .leading,
         isHeader: Bool = true, english: String? = nil, lines: Int = 1, showsArabic: Bool = true) {
        self.term = term
        self.style = style
        self.size = size ?? (style == .title ? 28 : 13)
        self.alignment = alignment
        self.isHeader = isHeader
        self.englishOverride = english
        self.lines = lines
        self.showsArabic = showsArabic
    }

    /// Centred titles carry the logo's gold dashes either side of the Arabic.
    private var flanked: Bool { style == .title && alignment == .center }

    private var dash: some View {
        Rectangle().fill(palette.hardware.color).frame(width: (size * 0.9).rounded(), height: 1.5)
    }

    var body: some View {
        VStack(alignment: alignment, spacing: style == .title ? 2 : 1) {
            Text((englishOverride ?? term.english).uppercased())
                .font(.display(size, weight: style == .title ? .heavy : .semibold))
                .tracking(style == .title ? size * 0.14 : size * 0.08)
                .foregroundStyle((style == .title ? palette.title : palette.inkPrimary).color)
                .lineLimit(lines)
                .multilineTextAlignment(alignment == .center ? .center : .leading)
                .minimumScaleFactor(0.7)
                .accessibilityLabel(englishOverride ?? term.english)
                .accessibilityAddTraits(isHeader ? .isHeader : [])
            if showsArabic {
                HStack(spacing: 10) {
                    if flanked { dash }
                    Text(term.arabic)
                        .font(.system(size: (size * (style == .title ? 0.72 : 0.95)).rounded(), weight: style == .title ? .semibold : .regular))
                        .foregroundStyle(palette.accent.color)
                        .lineLimit(1)
                    if flanked { dash }
                }
                .accessibilityHidden(true)
            }
        }
    }
}
