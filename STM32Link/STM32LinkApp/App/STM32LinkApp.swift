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
                        Label("Sạc PV", systemImage: "sun.max.fill")
                    }
                    .tag(0)

                StatusView(client: client)
                    .tabItem {
                        Label("Bảo vệ & PLC", systemImage: "shield.lefthalf.filled")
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
