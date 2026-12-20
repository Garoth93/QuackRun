import AuthenticationServices
import SwiftUI
import QuackCore

struct HomeView: View {
    @Environment(AppModel.self) private var model
    @State private var phraseOffset = 0
    @State private var showStrava = false
    @State private var celebrate: String?

    var body: some View {
        NavigationStack {
            TimelineView(.periodic(from: .now, by: 60)) { ctx in
                let status = model.status(at: ctx.date, phraseOffset: phraseOffset)
                ScrollView {
                    VStack(spacing: 16) {
                        PetStage(status: status, speciesID: model.species.id, date: ctx.date, reaction: model.reaction,
                                 onTap: { model.cuddle() })
                        header(status)
                        SpeechBubble(text: status.phrase)
                            .onTapGesture { withAnimation(.snappy) { phraseOffset += 1 } }
                        actions
                        if needsConnection { connectCard }
                        progressCard(status)
                        infoRow(status, now: ctx.date)
                        if let p = model.syncProgress {
                            HStack(spacing: 8) { ProgressView(); Text(p).font(.footnote).foregroundStyle(.secondary) }
                        }
                    }
                    .padding(.horizontal)
                    .padding(.bottom, 24)
                }
                .onAppear { checkLevelUp(status) }
                .onChange(of: status.level) { _, _ in checkLevelUp(status) }
            }
            .background(Theme.cream.ignoresSafeArea())
            .refreshable { await model.refreshAll(force: true) }
            .navigationTitle(model.status().petName)
            .navigationBarTitleDisplayMode(.inline)
            .sheet(isPresented: $showStrava) { NavigationStack { StravaSettingsView() } }
            .overlay {
                if let c = celebrate {
                    LevelUpOverlay(title: c) { withAnimation { celebrate = nil } }
                        .transition(.opacity.combined(with: .scale))
                }
            }
        }
    }

    private var needsConnection: Bool {
        switch model.data.settings.source {
        case .strava: return !model.data.strava.connected
        case .health: return !model.data.health.authorized
        }
    }

    private func checkLevelUp(_ status: PetStatus) {
        guard let st = model.activeState, status.level > st.celebratedLevel, st.manualLevel == nil else { return }
        model.markCelebrated(status.level)
        withAnimation(.spring) { celebrate = "\(status.petName) è diventata \(status.levelName)!" }
    }

    private func header(_ s: PetStatus) -> some View {
        VStack(spacing: 6) {
            HStack(spacing: 8) {
                Text(s.petName).font(.system(.title, design: .rounded, weight: .heavy))
                Text(s.levelName)
                    .font(.system(.subheadline, design: .rounded, weight: .bold))
                    .padding(.horizontal, 10).padding(.vertical, 4)
                    .background(Capsule().fill(Theme.accent(model.species).opacity(0.3)))
            }
            .foregroundStyle(Theme.ink)
            HStack(spacing: 10) {
                HeartsView(hearts: s.hearts, maxHearts: s.maxHearts, size: 22)
                Text(s.moodName).font(.system(.headline, design: .rounded)).foregroundStyle(Theme.ink.opacity(0.75))
            }
            .animation(.spring, value: s.hearts)
        }
    }

    private var actions: some View {
        HStack(spacing: 12) {
            Button { model.feed() } label: {
                Label("Mangia", systemImage: "fork.knife").frame(maxWidth: .infinity)
            }
            Button { model.cuddle() } label: {
                Label("Coccola", systemImage: "hand.raised.fill").frame(maxWidth: .infinity)
            }
        }
        .font(.system(.headline, design: .rounded))
        .buttonStyle(.borderedProminent)
        .buttonBorderShape(.capsule)
        .controlSize(.large)
        .tint(Theme.orange)
        .sensoryFeedback(.success, trigger: model.reaction)
    }

    private var connectCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Collega i tuoi allenamenti", systemImage: "figure.run").font(.headline)
            Text("La creatura si nutre dei chilometri di Strava. Alla prima lettura parte dal livello giusto in base al tuo storico.")
                .font(.subheadline).foregroundStyle(.secondary)
            HStack {
                Button("Collega Strava") { showStrava = true }.buttonStyle(.borderedProminent).tint(Color(hex: "#FC4C02"))
                Button("Usa Salute") { Task { await model.connectHealth() } }.buttonStyle(.bordered)
            }
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 22).fill(.white))
    }

    private func progressCard(_ s: PetStatus) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Chilometri mangiati").font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                Spacer()
                Text(QuackFormat.km(s.totalKm)).font(.system(.title3, design: .rounded, weight: .heavy))
            }
            ProgressView(value: s.progress).tint(Theme.accent(model.species))
            if let next = s.nextLevelKm, let name = s.nextLevelName {
                Text("Mancano \(QuackFormat.km(max(0, next - s.totalKm))) per diventare \(name)")
                    .font(.footnote).foregroundStyle(.secondary)
            } else {
                Text("Livello massimo raggiunto 🏁").font(.footnote).foregroundStyle(.secondary)
            }
        }
        .padding()
        .background(RoundedRectangle(cornerRadius: 22).fill(.white))
    }

    private func infoRow(_ s: PetStatus, now: Date) -> some View {
        let feeds = model.species.feeds
        let streak = PetEngine.streak(activities: model.data.sourceActivities, feeds: feeds, now: now)
        return HStack(spacing: 12) {
            InfoTile(symbol: "fork.knife", title: "Ultimo pasto", value: QuackFormat.ago(s.lastMeal, now: now))
            InfoTile(symbol: "flame.fill", title: "Serie", value: streak == 1 ? "1 giorno" : "\(streak) giorni")
            if let w = s.weather {
                InfoTile(symbol: w.symbol, title: "Meteo", value: "\(Int(w.temperature.rounded()))°")
            }
        }
    }
}

struct InfoTile: View {
    let symbol: String
    let title: String
    let value: String

    var body: some View {
        VStack(spacing: 4) {
            Image(systemName: symbol).symbolRenderingMode(.multicolor).foregroundStyle(Theme.orange)
            Text(value).font(.system(.subheadline, design: .rounded, weight: .bold)).lineLimit(1).minimumScaleFactor(0.7)
            Text(title).font(.caption2).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .background(RoundedRectangle(cornerRadius: 18).fill(.white))
    }
}

struct SpeechBubble: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(.body, design: .rounded, weight: .medium))
            .multilineTextAlignment(.center)
            .foregroundStyle(Theme.ink)
            .padding(.horizontal, 18).padding(.vertical, 12)
            .frame(maxWidth: .infinity)
            .background(RoundedRectangle(cornerRadius: 20).fill(.white))
            .overlay(alignment: .top) {
                Triangle().fill(.white).frame(width: 18, height: 10).offset(y: -9)
            }
            .contentTransition(.opacity)
            .id(text)
            .transition(.opacity)
    }
}

struct Triangle: Shape {
    func path(in r: CGRect) -> Path {
        Path { p in
            p.move(to: CGPoint(x: r.midX, y: r.minY))
            p.addLine(to: CGPoint(x: r.maxX, y: r.maxY))
            p.addLine(to: CGPoint(x: r.minX, y: r.maxY))
            p.closeSubpath()
        }
    }
}

// MARK: - Stage with the animated creature

struct PetStage: View {
    let status: PetStatus
    let speciesID: String
    let date: Date
    let reaction: AppModel.Reaction?
    let onTap: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hop = false
    @State private var eating = false
    @State private var floaters: [Floater] = []

    struct Floater: Identifiable {
        let id = UUID()
        let symbol: String
        let x: CGFloat
    }

    var body: some View {
        let hour = Calendar.current.component(.hour, from: date)
        let raining = status.weather?.isRaining ?? false
        ZStack {
            LinearGradient(colors: Theme.sky(hour: hour, raining: raining), startPoint: .top, endPoint: .bottom)
            if raining && !reduceMotion { RainView() }
            VStack {
                Spacer()
                Ellipse().fill(Theme.grass).frame(height: 90).offset(y: 40).padding(.horizontal, -40)
            }
            TimelineView(.animation(minimumInterval: 1 / 30, paused: reduceMotion)) { ctx in
                let t = ctx.date.timeIntervalSinceReferenceDate
                let bob = reduceMotion ? 0 : sin(t * 2.2) * 4
                let blink = !reduceMotion && t.truncatingRemainder(dividingBy: 4.3) < 0.13
                let pose = CreaturePose(level: status.level, mood: status.mood, accessories: status.accessories,
                                        blink: blink, eating: eating)
                CreatureView(speciesID: speciesID, pose: pose, size: 230)
                    .scaleEffect(x: 1, y: 1 + (reduceMotion ? 0 : sin(t * 2.2 + 1) * 0.015), anchor: .bottom)
                    .offset(y: bob + (hop ? -28 : 0))
            }
            .padding(.top, 20)
            ForEach(floaters) { f in FloatingSymbol(symbol: f.symbol, x: f.x) }
            if let w = status.weather {
                Label("\(Int(w.temperature.rounded()))°", systemImage: w.symbol)
                    .font(.system(.subheadline, design: .rounded, weight: .bold))
                    .symbolRenderingMode(.multicolor)
                    .padding(.horizontal, 10).padding(.vertical, 6)
                    .background(.thinMaterial, in: Capsule())
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                    .padding(12)
            }
        }
        .frame(height: 300)
        .clipShape(RoundedRectangle(cornerRadius: 30))
        .contentShape(RoundedRectangle(cornerRadius: 30))
        .onTapGesture { onTap() }
        .onChange(of: reaction) { _, r in
            guard let r else { return }
            react(r.kind)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(status.petName), \(status.levelName), \(status.moodName)")
        .accessibilityAddTraits(.isButton)
        .accessibilityHint("Tocca per coccolarla")
    }

    private func react(_ kind: AppModel.Reaction.Kind) {
        withAnimation(.spring(response: 0.25, dampingFraction: 0.45)) { hop = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
            withAnimation(.spring(response: 0.35, dampingFraction: 0.55)) { hop = false }
        }
        let symbol = kind == .feed ? "fork.knife" : "heart.fill"
        if kind == .feed {
            eating = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) { eating = false }
        }
        for i in 0..<(kind == .cuddle ? 5 : 3) {
            DispatchQueue.main.asyncAfter(deadline: .now() + Double(i) * 0.12) {
                floaters.append(Floater(symbol: symbol, x: CGFloat.random(in: -70...70)))
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.2) { floaters.removeAll() }
    }
}

struct FloatingSymbol: View {
    let symbol: String
    let x: CGFloat
    @State private var up = false

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: 26, weight: .bold))
            .foregroundStyle(symbol == "heart.fill" ? Theme.heart : Theme.orange)
            .offset(x: x, y: up ? -120 : 10)
            .opacity(up ? 0 : 1)
            .scaleEffect(up ? 1.3 : 0.6)
            .onAppear { withAnimation(.easeOut(duration: 1.4)) { up = true } }
            .allowsHitTesting(false)
    }
}

struct RainView: View {
    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 20)) { ctx in
            Canvas { gc, size in
                let t = ctx.date.timeIntervalSinceReferenceDate
                for i in 0..<40 {
                    let seed = Double(i) * 37.13
                    let x = (seed * 13).truncatingRemainder(dividingBy: Double(size.width))
                    let speed = 180 + (seed * 7).truncatingRemainder(dividingBy: 120)
                    let y = (t * speed + seed * 31).truncatingRemainder(dividingBy: Double(size.height + 20)) - 20
                    var p = Path()
                    p.move(to: CGPoint(x: x, y: y))
                    p.addLine(to: CGPoint(x: x - 2, y: y + 10))
                    gc.stroke(p, with: .color(.white.opacity(0.7)), lineWidth: 1.5)
                }
            }
        }
        .allowsHitTesting(false)
    }
}

struct LevelUpOverlay: View {
    let title: String
    let dismiss: () -> Void
    @State private var spin = false

    var body: some View {
        ZStack {
            Color.black.opacity(0.35).ignoresSafeArea().onTapGesture(perform: dismiss)
            VStack(spacing: 14) {
                Image(systemName: "sparkles").font(.system(size: 54)).foregroundStyle(Theme.orange)
                    .rotationEffect(.degrees(spin ? 12 : -12))
                    .animation(.easeInOut(duration: 0.6).repeatForever(autoreverses: true), value: spin)
                Text("Evoluzione!").font(.system(.title, design: .rounded, weight: .heavy))
                Text(title).font(.system(.headline, design: .rounded)).multilineTextAlignment(.center)
                Button("Evviva!", action: dismiss).buttonStyle(.borderedProminent).tint(Theme.orange)
            }
            .padding(28)
            .background(RoundedRectangle(cornerRadius: 28).fill(Theme.cream))
            .padding(40)
        }
        .onAppear { spin = true }
    }
}
