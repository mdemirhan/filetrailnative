// The seven colors' names a test gives in place of the Mac's, so what it expects doesn't hang on the Mac's language

/// The names of the seven colors' tags by Finder's numbers (gray 1, green 2, purple 3, blue 4, yellow 5, red 6,
/// orange 7), as macOS would give them.
public enum TestTagColorNames {
    /// On a Mac in English, no color renamed.
    public static let english: [Int: String] = [
        1: "Gray", 2: "Green", 3: "Purple", 4: "Blue", 5: "Yellow", 6: "Red", 7: "Orange",
    ]

    /// On a Mac in German, where orange keeps its English name.
    public static let german: [Int: String] = [
        1: "Grau", 2: "Grün", 3: "Lila", 4: "Blau", 5: "Gelb", 6: "Rot", 7: "Orange",
    ]
}
