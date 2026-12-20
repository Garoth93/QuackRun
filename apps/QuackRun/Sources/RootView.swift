import SwiftUI
import QuackCore

struct RootView: View {
    @Environment(AppModel.self) private var model
    @Environment(CloudBackupService.self) private var cloud

    var body: some View {
        @Bindable var model = model
        @Bindable var cloud = cloud
        TabView(selection: $model.selectedTab) {
            Tab("Casa", systemImage: "house.fill", value: AppModel.AppTab.home) { HomeView() }
            Tab("Allenamenti", systemImage: "chart.bar.fill", value: AppModel.AppTab.stats) { StatsView() }
            Tab("Galleria", systemImage: "square.grid.2x2.fill", value: AppModel.AppTab.gallery) { GalleryView() }
            Tab("Impostazioni", systemImage: "gearshape.fill", value: AppModel.AppTab.settings) { SettingsView() }
        }
        .tint(Theme.orange)
        .overlay(alignment: .top) {
            if let t = model.toast {
                Text(t)
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 16).padding(.vertical, 10)
                    .background(.thinMaterial, in: Capsule())
                    .padding(.top, 8)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .animation(.spring(duration: 0.35), value: model.toast)
        .alert("Ops", isPresented: Binding(get: { model.errorMessage != nil }, set: { if !$0 { model.errorMessage = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(model.errorMessage ?? "")
        }
        .sheet(isPresented: $cloud.offerRestore) { CloudRestoreView(firstLaunch: true) }
        .task { await cloud.offerRestoreIfNeeded() }
    }
}
