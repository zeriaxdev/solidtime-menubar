import SwiftUI

@main
struct SolidtimeMenuBarApp: App {
    @StateObject private var model = TimerModel()

    var body: some Scene {
        MenuBarExtra {
            MenuView(model: model)
        } label: {
            // A filled icon while running is the whole status indicator; the
            // clock next to it only appears when there is something to count.
            HStack(spacing: 3) {
                Image(systemName: model.status.running ? "timer.circle.fill" : "timer")
                if !model.menuBarTitle.isEmpty {
                    Text(model.menuBarTitle)
                }
            }
        }
        .menuBarExtraStyle(.window)
    }
}
