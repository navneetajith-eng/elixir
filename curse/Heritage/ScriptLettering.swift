import SwiftUI

// Script lettering (DESIGN_LANGUAGE.md, section 5): a box sets its own Arabic term large and tone-on-tone behind its
// content. The term is never shortened: it is the head word, whole or running off the box's edge, or that word's
// first letter.

extension Lexicon {
    /// The first word of the Arabic term, as written.
    var headWord: String {
        arabic.split(separator: " ").first.map(String.init) ?? arabic
    }

    /// The first letter of the head word, the definite article and vowel marks skipped. A letter set alone takes
    /// its isolated form.
    var initial: String {
        let letters = headWord.precomposedStringWithCanonicalMapping.unicodeScalars
            .filter { $0.properties.generalCategory != .nonspacingMark }
        let article = Array("ال".unicodeScalars)
        let hasArticle = letters.count > article.count + 1 && Array(letters.prefix(article.count)) == article
        let first = hasArticle ? letters.dropFirst(article.count).first : letters.first
        return first.map { String($0) } ?? ""
    }
}

/// Arabic lettering behind a box's content, in the system Arabic face. It keeps its own size: a word wider than its
/// box runs off the edge, so the caller pins it to the trailing side, where an Arabic word starts.
struct ScriptLettering: View {
    let text: String
    var size: CGFloat
    let tone: RGBA

    var body: some View {
        Text(text)
            .font(.system(size: size, weight: .bold))
            .foregroundStyle(tone.color)
            .lineLimit(1)
            .fixedSize()
            .accessibilityHidden(true)
    }
}
