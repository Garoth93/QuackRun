import Charts
import SwiftUI
import QuackCore

struct StatsView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        NavigationStack {
            let now = Date()
            let species = model.species
            let acts = model.data.sourceActivities
            let days = PetEngine.lastDays(7, activities: acts, feeds: species.feeds, now: now)
            let fed = acts.filter { species.feeds.contains($0.category) }
            List {
                if let m = model.data.settings.nextMilestone(now: now) {
                    Section { CountdownCard(milestone: m, now: now) }
                        .listRowInsets(EdgeInsets()).listRowBackground(Color.clear)
                } else if let past = model.data.settings.milestones.max(by: { $0.date < $1.date }) {
                    Section {
                        Label("\(past.name): fatto! 🏅", systemImage: "medal.fill").font(.headline)
                    }
                }

                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(alignment: .firstTextBaseline) {
                            Text("Ultimi 7 giorni").font(.headline)
                            Spacer()
                            Text(QuackFormat.km(days.reduce(0) { $0 + $1.km })).font(.system(.title3, design: .rounded, weight: .heavy))
                        }
                        Chart {
                            ForEach(days) { d in
                                ForEach(species.feeds.sorted { $0.rawValue < $1.rawValue }, id: \.self) { cat in
                                    BarMark(x: .value("Giorno", d.day, unit: .day), y: .value("km", d.byCategory[cat] ?? 0))
                                        .foregroundStyle(by: .value("Sport", cat.label))
                                        .cornerRadius(4)
                                }
                            }
                        }
                        .chartForegroundStyleScale(range: [Theme.orange, Color(hex: "#3A86FF"), Theme.grassDark, Theme.heart])
                        .chartXAxis {
                            AxisMarks(values: .stride(by: .day)) { v in
                                AxisValueLabel {
                                    if let d = v.as(Date.self) { Text(QuackFormat.weekdayShort(d).capitalized) }
                                }
                            }
                        }
                        .frame(height: 180)
                        Text("Contano solo \(species.feeds.map(\.label).sorted().joined(separator: " e ").lowercased()): è quello che mangia \(species.name.lowercased()).")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 6)
                }

                Section("Totali") {
                    LabeledContent("Chilometri", value: QuackFormat.km(fed.reduce(0) { $0 + $1.distanceKm }))
                    LabeledContent("Allenamenti", value: "\(fed.count)")
                    ForEach(species.feeds.sorted { $0.rawValue < $1.rawValue }, id: \.self) { cat in
                        let list = fed.filter { $0.category == cat }
                        LabeledContent(cat.label, value: "\(QuackFormat.km(list.reduce(0) { $0 + $1.distanceKm })) · \(list.count)")
                    }
                    LabeledContent("Serie attuale", value: "\(PetEngine.streak(activities: acts, feeds: species.feeds, now: now)) giorni")
                }

                Section("Ultimi pasti") {
                    if fed.isEmpty {
                        Text("Nessun allenamento ancora: collega Strava o Salute nelle impostazioni.").foregroundStyle(.secondary)
                    }
                    ForEach(fed.suffix(20).reversed()) { a in
                        HStack(spacing: 12) {
                            Image(systemName: a.category.symbol).frame(width: 28).foregroundStyle(Theme.orange)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(a.name.isEmpty ? a.category.label : a.name).lineLimit(1)
                                Text("\(QuackFormat.dayMonth(a.start)) · \(QuackFormat.time(a.start))").font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text(QuackFormat.km(a.distanceKm)).font(.system(.subheadline, design: .rounded, weight: .bold))
                        }
                    }
                }
            }
            .navigationTitle("Allenamenti")
            .refreshable { await model.refreshAll(force: true) }
        }
    }
}

struct CountdownCard: View {
    let milestone: Milestone
    let now: Date

    var body: some View {
        let days = milestone.daysLeft(now: now)
        HStack(spacing: 16) {
            VStack(spacing: 0) {
                Text(days == 0 ? "OGGI" : "\(days)")
                    .font(.system(size: days == 0 ? 30 : 44, weight: .heavy, design: .rounded))
                    .contentTransition(.numericText())
                if days > 0 { Text(days == 1 ? "giorno" : "giorni").font(.caption.weight(.semibold)) }
            }
            .foregroundStyle(.white)
            .frame(width: 96, height: 96)
            .background(Circle().fill(Theme.orange))
            VStack(alignment: .leading, spacing: 4) {
                Text(milestone.name).font(.headline)
                Text(QuackFormat.dayMonthYear(milestone.date)).font(.subheadline).foregroundStyle(.secondary)
                if let km = milestone.distanceKm {
                    Text("\(QuackFormat.km(km)) · ci vediamo al traguardo").font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 0)
        }
        .padding()
        .background(RoundedRectangle(cornerRadius: 24).fill(.white))
    }
}
