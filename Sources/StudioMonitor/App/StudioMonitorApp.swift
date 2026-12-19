import StudioCore
import SwiftUI

enum WindowID {
    static let dashboard = "dashboard"
}

/// Phiên bản đọc từ Info.plist (script build ghi vào từ file VERSION — một nguồn duy nhất).
enum AppInfo {
    static var versionString: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "dev"
        let build = info?["CFBundleVersion"] as? String ?? "0"
        return "\(version) (\(build))"
    }
}

@main
struct StudioMonitorApp: App {
    @StateObject private var model = AppModel()

    var body: some Scene {
        MenuBarExtra {
            MenuPanelView().environmentObject(model)
        } label: {
            MenuBarLabel(snapshot: model.snapshot, showTemperature: model.settings.showTemperatureInMenuBar)
        }
        .menuBarExtraStyle(.window)

        Window("Studio Monitor", id: WindowID.dashboard) {
            DashboardView().environmentObject(model)
        }
        .defaultSize(width: 960, height: 720)
    }
}
