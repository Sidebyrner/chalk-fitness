import Foundation

/// Sports as Chalk names them, and the families deduplication compares.
/// Mirrors server/src/sports.ts.
public enum Sports {
    public static let all = ["run", "ride", "walk", "hike", "swim", "snowboard", "ski", "climb", "strength", "yoga", "cardio", "other"]

    public static func family(_ sport: String) -> String {
        switch sport {
        case "run": "run"
        case "ride": "ride"
        case "walk", "hike": "foot"
        case "swim": "swim"
        case "snowboard", "ski": "snow"
        case "climb": "climb"
        case "strength", "yoga", "cardio": "gym"
        default: "other"
        }
    }

    public static func label(_ sport: String) -> String {
        switch sport {
        case "run": "Run"
        case "ride": "Ride"
        case "walk": "Walk"
        case "hike": "Hike"
        case "swim": "Swim"
        case "snowboard": "Snowboarding"
        case "ski": "Skiing"
        case "climb": "Climbing"
        case "strength": "Strength"
        case "yoga": "Yoga"
        case "cardio": "Cardio"
        default: "Activity"
        }
    }
}
