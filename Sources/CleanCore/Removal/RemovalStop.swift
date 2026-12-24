/// Why auto clean of a category stopped before its next item. What was already cleaned stays cleaned; nothing else is
/// touched.
public enum RemovalStop: String, Sendable, Codable, Hashable {
    /// Its auto clean was turned off during the run.
    case turnedOff
    /// The rules the run started with changed: the idle threshold, or the report-only week (turned off and on again).
    case rulesChanged
    /// The app is quitting: it finishes the item in progress, then stops.
    case quitting

    public var sentence: String {
        switch self {
        case .turnedOff: "Auto clean was turned off, so the run stopped."
        case .rulesChanged: "The rules changed, so the run stopped."
        case .quitting: "The app quit, so the run stopped."
        }
    }
}
