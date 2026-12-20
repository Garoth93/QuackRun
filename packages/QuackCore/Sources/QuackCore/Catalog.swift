import Foundation

/// The list of species. To add one: write its definition in `Species/`
/// and append it here; draw it in the app (`CreatureArt`) or give it images.
public enum SpeciesCatalog {
    public static let all: [Species] = [
        .duck
    ]

    public static let defaultID = Species.duck.id

    public static func species(_ id: String) -> Species {
        all.first { $0.id == id } ?? all[0]
    }

    public static func contains(_ id: String) -> Bool { all.contains { $0.id == id } }

    /// Locked slots shown in the gallery for creatures still to come: only
    /// the milestone that will unlock them, no animal yet. When a species
    /// with the same rule is added, its slot disappears from here.
    public static let upcoming: [UnlockRule] = [
        .afterMilestone(Milestone.copenhagenID),
        .totalKm([.ride], 1000)
    ]

    public static var upcomingSlots: [UnlockRule] {
        upcoming.filter { rule in !all.contains { $0.unlock == rule } }
    }
}
