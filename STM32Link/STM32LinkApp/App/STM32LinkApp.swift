import SwiftUI

@main
struct STM32LinkApp: App {
    @StateObject private var client = STM32Client()
    @State private var selectedTab: Int = 0

    var body: some Scene {
        WindowGroup {
            TabView(selection: $selectedTab) {
                DashboardView(client: client, selectedTab: $selectedTab)
                    .tabItem {
                        Label("Dashboard", systemImage: "gauge.with.dots.needle.67percent")
                    }
                    .tag(0)

                ControlsView(client: client)
                    .tabItem {
                        Label("Điều khiển", systemImage: "switch.2")
                    }
                    .tag(1)

                TerminalView(client: client)
                    .tabItem {
                        Label("Terminal", systemImage: "terminal.fill")
                    }
                    .tag(2)

                ConnectionView(client: client)
                    .tabItem {
                        Label("Kết nối", systemImage: "personalhotspot")
                    }
                    .tag(3)
            }
        }
    }
}
