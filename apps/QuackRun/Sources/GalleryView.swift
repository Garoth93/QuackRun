import SwiftUI
import QuackCore

/// All the species: unlocked ones can be made active; the locked ones and
/// the creatures still to come show the milestone that unlocks them.
struct GalleryView: View {
    @Environment(AppModel.self) private var model
    @State private var detail: Species?

    private let columns = [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)]

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVGrid(columns: columns, spacing: 14) {
                    ForEach(SpeciesCatalog.all) { sp in
                        Button { detail = sp } label: { card(sp) }.buttonStyle(.plain)
                    }
                    ForEach(Array(SpeciesCatalog.upcomingSlots.enumerated()), id: \.offset) { _, rule in
                        lockedSlot(rule)
                    }
                }
                .padding()
            }
            .background(Theme.cream.ignoresSafeArea())
            .navigationTitle("Galleria")
            .sheet(item: $detail) { sp in SpeciesDetailView(species: sp) }
        }
    }

    private func isUnlocked(_ sp: Species) -> Bool {
        model.data.species[sp.id] != nil || PetEngine.isUnlocked(sp.unlock, data: model.data, now: Date())
    }

    private func card(_ sp: Species) -> some View {
        let unlocked = isUnlocked(sp)
        let state = model.data.species[sp.id]
        let level = state.map { PetEngine.level(species: sp, state: $0) } ?? 0
        let active = sp.id == model.data.activeSpeciesID
        return VStack(spacing: 8) {
            ZStack {
                if unlocked {
                    CreatureView(speciesID: sp.id, pose: CreaturePose(level: level, mood: .happy, accessories: []), size: 120)
                } else {
                    CreatureView(speciesID: sp.id, pose: CreaturePose(level: 0, mood: .calm, accessories: []), size: 120)
                        .colorMultiply(.black).opacity(0.25)
                }
            }
            Text(state?.petName ?? sp.name).font(.system(.headline, design: .rounded))
            if active {
                Text("Attiva").font(.caption.weight(.bold)).foregroundStyle(.white)
                    .padding(.horizontal, 10).padding(.vertical, 3).background(Capsule().fill(Theme.orange))
            } else if unlocked {
                Text(sp.levelName(level)).font(.caption).foregroundStyle(.secondary)
            } else {
                unlockInfo(sp.unlock)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, minHeight: 220)
        .background(RoundedRectangle(cornerRadius: 24).fill(.white))
        .overlay(RoundedRectangle(cornerRadius: 24).stroke(active ? Theme.orange : .clear, lineWidth: 3))
    }

    private func lockedSlot(_ rule: UnlockRule) -> some View {
        VStack(spacing: 8) {
            MysteryEgg().frame(width: 200, height: 200).scaleEffect(0.6).frame(width: 120, height: 120)
            Text("In arrivo").font(.system(.headline, design: .rounded)).foregroundStyle(.secondary)
            unlockInfo(rule)
        }
        .padding(12)
        .frame(maxWidth: .infinity, minHeight: 220)
        .background(RoundedRectangle(cornerRadius: 24).fill(.white.opacity(0.6)))
        .overlay(RoundedRectangle(cornerRadius: 24).strokeBorder(style: StrokeStyle(lineWidth: 1.5, dash: [6])).foregroundStyle(.secondary.opacity(0.5)))
    }

    private func unlockInfo(_ rule: UnlockRule) -> some View {
        let p = PetEngine.progress(rule, data: model.data, now: Date())
        return VStack(spacing: 4) {
            Label(PetEngine.describe(rule, settings: model.data.settings), systemImage: "lock.fill")
                .font(.caption2).foregroundStyle(.secondary).multilineTextAlignment(.center).lineLimit(3)
            if p > 0 && p < 1 {
                ProgressView(value: p).tint(Theme.orange)
            }
        }
    }
}

/// One species: levels, accessories, what it eats; "make active".
struct SpeciesDetailView: View {
    let species: Species
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let state = model.data.species[species.id]
        let unlocked = state != nil || PetEngine.isUnlocked(species.unlock, data: model.data, now: Date())
        let reached = state.map { PetEngine.level(species: species, state: $0) } ?? -1
        NavigationStack {
            List {
                Section {
                    Text(species.blurb)
                    LabeledContent("Mangia", value: species.feeds.map(\.label).sorted().joined(separator: ", "))
                    if !unlocked {
                        LabeledContent("Si sblocca", value: PetEngine.describe(species.unlock, settings: model.data.settings))
                    }
                }
                Section("Livelli") {
                    ForEach(Array(species.levels.enumerated()), id: \.offset) { i, l in
                        HStack(spacing: 12) {
                            CreatureView(speciesID: species.id, pose: CreaturePose(level: i, mood: .happy, accessories: []), size: 64)
                                .opacity(i <= reached ? 1 : 0.35)
                            VStack(alignment: .leading) {
                                Text(l.name).font(.headline)
                                Text(l.minKm == 0 ? "Dall'inizio" : "Da \(QuackFormat.km(l.minKm))").font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            if i <= reached { Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.grassDark) }
                        }
                    }
                }
                Section("Accessori") {
                    ForEach(species.accessories, id: \.id) { a in
                        HStack(spacing: 12) {
                            CreatureView(speciesID: species.id, pose: CreaturePose(level: max(reached, 2), mood: .happy, accessories: [a.id]), size: 56)
                            VStack(alignment: .leading) {
                                Text(a.name).font(.subheadline.weight(.semibold))
                                Text(describe(a.condition)).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                Section("Umori") {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 10) {
                            ForEach(Mood.allCases, id: \.self) { m in
                                VStack {
                                    CreatureView(speciesID: species.id, pose: CreaturePose(level: max(reached, 2), mood: m, accessories: []), size: 70)
                                    Text(species.moodName(m)).font(.caption2)
                                }
                            }
                        }
                    }
                }
                if unlocked && species.id != model.data.activeSpeciesID {
                    Section {
                        Button("Rendila la creatura attiva") {
                            model.setActiveSpecies(species.id)
                            dismiss()
                        }
                    }
                }
            }
            .navigationTitle(species.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Fine") { dismiss() } } }
        }
    }

    private func describe(_ c: Condition) -> String {
        switch c {
        case .always: return "Sempre"
        case .raining: return "Quando piove"
        case .temperatureAtLeast(let t): return "Con \(Int(t))° o più"
        case .temperatureAtMost(let t): return "Con \(Int(t))° o meno"
        case .months(let m):
            let names = ["", "gen", "feb", "mar", "apr", "mag", "giu", "lug", "ago", "set", "ott", "nov", "dic"]
            let order = m.sorted { ($0 >= 9 ? $0 - 12 : $0) < ($1 >= 9 ? $1 - 12 : $1) }
            return "Mesi: " + order.map { names[$0] }.joined(separator: ", ")
        case .weekday(let d):
            let names = ["", "domenica", "lunedì", "martedì", "mercoledì", "giovedì", "venerdì", "sabato"]
            return "Di \(names[max(1, min(d, 7))])"
        case .afterMilestone(let id):
            return model.data.settings.milestone(id).map { "Dopo \($0.name)" } ?? "Dopo un traguardo"
        case .all(let l): return l.map(describe).joined(separator: " e ")
        case .any(let l): return l.map(describe).joined(separator: " o ")
        }
    }
}
