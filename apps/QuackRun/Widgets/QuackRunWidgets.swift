import AppIntents
import SwiftUI
import WidgetKit
import QuackCore

// Home (small, medium) and Lock Screen (circular, rectangular, inline)
// widgets of the active creature. The widget doesn't know which species it
// is: it reads the status from `PetEngine` and draws with `CreatureView`.

struct PetEntry: TimelineEntry {
    let date: Date
    let status: PetStatus
    let species: Species
    let hasData: Bool
}

struct PetProvider: TimelineProvider {
    func placeholder(in context: Context) -> PetEntry { Self.sample(Date()) }

    func getSnapshot(in context: Context, completion: @escaping (PetEntry) -> Void) {
        completion(context.isPreview ? Self.sample(Date()) : Self.entry(SharedStore.load(), at: Date()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<PetEntry>) -> Void) {
        let now = Date()
        let data = SharedStore.load()
        let entries = PetEngine.timelineDates(data: data, now: now).map { Self.entry(data, at: $0) }
        completion(Timeline(entries: entries, policy: .atEnd))
    }

    static func entry(_ data: AppData, at date: Date) -> PetEntry {
        PetEntry(date: date, status: PetEngine.status(data: data, now: date), species: data.activeSpecies,
                 hasData: !data.species.isEmpty)
    }

    static func sample(_ date: Date) -> PetEntry {
        var data = AppData()
        PetEngine.recompute(&data, now: date.addingTimeInterval(-3600))
        data.species[data.activeSpeciesID]?.levelReached = 2
        data.species[data.activeSpeciesID]?.totalKm = 320
        return entry(data, at: date)
    }
}

struct PetWidgetView: View {
    @Environment(\.widgetFamily) private var family
    @Environment(\.widgetRenderingMode) private var renderingMode
    let entry: PetEntry

    private var pose: CreaturePose {
        CreaturePose(level: entry.status.level, mood: entry.status.mood, accessories: entry.status.accessories)
    }

    private var accent: Color { Theme.accent(entry.species) }

    var body: some View {
        switch family {
        case .accessoryCircular: circular
        case .accessoryRectangular: rectangular
        case .accessoryInline: inline
        case .systemMedium: medium
        default: small
        }
    }

    // MARK: Home screen

    private var small: some View {
        VStack(spacing: 4) {
            HStack(alignment: .top) {
                Text(entry.status.moodName)
                    .font(.system(size: 12, weight: .heavy, design: .rounded))
                    .foregroundStyle(Theme.ink)
                Spacer(minLength: 0)
                if let w = entry.status.weather {
                    Image(systemName: w.symbol).font(.system(size: 12)).symbolRenderingMode(.multicolor)
                }
            }
            CreatureView(speciesID: entry.species.id, pose: pose, size: 78)
            HeartsView(hearts: entry.status.hearts, maxHearts: entry.status.maxHearts, size: 11)
            HStack(spacing: 6) {
                Button(intent: FeedPetIntent()) { buttonLabel("fork.knife") }
                Button(intent: CuddlePetIntent()) { buttonLabel("hand.raised.fill") }
            }
            .buttonStyle(.plain)
        }
        .widgetURL(URL(string: "quackrun://home"))
    }

    private var medium: some View {
        HStack(spacing: 10) {
            CreatureView(speciesID: entry.species.id, pose: pose, size: 128)
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 4) {
                    Text(entry.status.petName).font(.system(size: 15, weight: .heavy, design: .rounded)).lineLimit(1)
                    Text("· \(entry.status.levelName)").font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundStyle(Theme.ink.opacity(0.6)).lineLimit(1)
                }
                .foregroundStyle(Theme.ink)
                HStack(spacing: 6) {
                    HeartsView(hearts: entry.status.hearts, maxHearts: entry.status.maxHearts, size: 13)
                    Text(entry.status.moodName).font(.system(size: 11, weight: .bold, design: .rounded)).foregroundStyle(Theme.ink.opacity(0.7))
                }
                Text(entry.hasData ? entry.status.phrase : "Apri l'app per collegare gli allenamenti.")
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundStyle(Theme.ink.opacity(0.85))
                    .lineLimit(3)
                    .minimumScaleFactor(0.85)
                Spacer(minLength: 0)
                HStack(spacing: 8) {
                    Button(intent: FeedPetIntent()) { pill("Mangia", "fork.knife") }
                    Button(intent: CuddlePetIntent()) { pill("Coccola", "hand.raised.fill") }
                }
                .buttonStyle(.plain)
            }
        }
        .widgetURL(URL(string: "quackrun://home"))
    }

    private func buttonLabel(_ symbol: String) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 13, weight: .bold))
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .frame(height: 24)
            .background(Capsule().fill(Theme.orange))
    }

    private func pill(_ title: String, _ symbol: String) -> some View {
        Label(title, systemImage: symbol)
            .font(.system(size: 12, weight: .bold, design: .rounded))
            .foregroundStyle(.white)
            .padding(.horizontal, 10)
            .frame(height: 26)
            .background(Capsule().fill(Theme.orange))
    }

    // MARK: Lock screen

    private var circular: some View {
        ZStack {
            AccessoryWidgetBackground()
            VStack(spacing: 0) {
                CreatureView(speciesID: entry.species.id, pose: pose, size: 40, faceOnly: true)
                HeartsView(hearts: entry.status.hearts, maxHearts: entry.status.maxHearts, size: 7, tint: .primary)
            }
        }
        .widgetAccentable()
    }

    private var rectangular: some View {
        HStack(spacing: 6) {
            CreatureView(speciesID: entry.species.id, pose: pose, size: 50, faceOnly: true)
            VStack(alignment: .leading, spacing: 2) {
                Text(entry.status.petName).font(.headline).lineLimit(1).widgetAccentable()
                Text(entry.status.moodName).font(.caption).lineLimit(1)
                HeartsView(hearts: entry.status.hearts, maxHearts: entry.status.maxHearts, size: 10, tint: .primary)
            }
            Spacer(minLength: 0)
        }
    }

    private var inline: some View {
        let full = String(repeating: "♥", count: entry.status.hearts)
        let empty = String(repeating: "♡", count: max(0, entry.status.maxHearts - entry.status.hearts))
        return Text("\(entry.status.petName) \(full)\(empty)")
    }
}

struct PetWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: PetActions.widgetKind, provider: PetProvider()) { entry in
            PetWidgetView(entry: entry)
                .containerBackground(for: .widget) { WidgetBackground(entry: entry) }
        }
        .configurationDisplayName("La tua creatura")
        .description("Umore e cuori della creatura, con i pulsanti per darle da mangiare e coccolarla.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

struct WidgetBackground: View {
    @Environment(\.widgetFamily) private var family
    let entry: PetEntry

    var body: some View {
        switch family {
        case .systemSmall, .systemMedium:
            let hour = Calendar.current.component(.hour, from: entry.date)
            let raining = entry.status.weather?.isRaining ?? false
            ZStack(alignment: .bottom) {
                LinearGradient(colors: Theme.sky(hour: max(9, min(hour, 17)), raining: raining).map { $0.opacity(0.55) },
                               startPoint: .top, endPoint: .bottom)
                Ellipse().fill(Theme.grass.opacity(0.6)).frame(height: 60).offset(y: 34).padding(.horizontal, -30)
            }
            .background(Theme.cream)
        default:
            Color.clear
        }
    }
}

@main
struct QuackRunWidgetBundle: WidgetBundle {
    var body: some Widget {
        PetWidget()
    }
}
