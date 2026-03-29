import Foundation

/// Persists all user settings via UserDefaults
struct Settings {
    private static let defaults = UserDefaults.standard

    private enum Key: String {
        case threshold
        case cooldown
        case delay
        case soundName
        case ringDuration
        case callerName
        case useRandomCaller
    }

    static var threshold: Double {
        get { defaults.object(forKey: Key.threshold.rawValue) as? Double ?? 0.15 }
        set { defaults.set(newValue, forKey: Key.threshold.rawValue) }
    }

    static var cooldown: Double {
        get { defaults.object(forKey: Key.cooldown.rawValue) as? Double ?? 0.3 }
        set { defaults.set(newValue, forKey: Key.cooldown.rawValue) }
    }

    static var delay: Double {
        get { defaults.object(forKey: Key.delay.rawValue) as? Double ?? 10 }
        set { defaults.set(newValue, forKey: Key.delay.rawValue) }
    }

    static var soundName: String {
        get { defaults.string(forKey: Key.soundName.rawValue) ?? "Tink" }
        set { defaults.set(newValue, forKey: Key.soundName.rawValue) }
    }

    static var ringDuration: Double {
        get { defaults.object(forKey: Key.ringDuration.rawValue) as? Double ?? 30 }
        set { defaults.set(newValue, forKey: Key.ringDuration.rawValue) }
    }

    static let availableSounds: [(name: String, label: String)] = [
        ("FaceTime", "FaceTime"),
        ("TeamsRing", "Microsoft Teams"),
    ]

    static var callerName: String {
        get { defaults.string(forKey: Key.callerName.rawValue) ?? "" }
        set { defaults.set(newValue, forKey: Key.callerName.rawValue) }
    }

    static var useRandomCaller: Bool {
        get { defaults.object(forKey: Key.useRandomCaller.rawValue) as? Bool ?? true }
        set { defaults.set(newValue, forKey: Key.useRandomCaller.rawValue) }
    }

    static let commonNames = [
        "James", "Robert", "John", "Michael", "David",
        "William", "Richard", "Joseph", "Thomas", "Christopher",
        "Charles", "Daniel", "Matthew", "Anthony", "Mark",
        "Donald", "Steven", "Paul", "Andrew", "Joshua",
        "Kenneth", "Kevin", "Brian", "George", "Timothy",
        "Mary", "Patricia", "Jennifer", "Linda", "Barbara",
        "Elizabeth", "Susan", "Jessica", "Sarah", "Karen",
        "Lisa", "Nancy", "Betty", "Margaret", "Sandra",
        "Ashley", "Dorothy", "Kimberly", "Emily", "Donna",
        "Michelle", "Carol", "Amanda", "Melissa", "Deborah",
    ]

    static func randomCallerName() -> String {
        let first = commonNames.randomElement() ?? "John"
        let lastInitial = String(UnicodeScalar(Int.random(in: 65...90))!)  // A-Z
        return "\(first) \(lastInitial)."
    }
}
