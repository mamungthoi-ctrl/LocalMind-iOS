import SwiftUI

@main
struct LocalMindApp: App {
    @StateObject private var store: ConversationStore
    @StateObject private var modelManager: ModelManager
    @StateObject private var chatViewModel: ChatViewModel

    init() {
        let store = ConversationStore()
        let modelManager = ModelManager()
        let chatVM = ChatViewModel(store: store, modelManager: modelManager)
        _store = StateObject(wrappedValue: store)
        _modelManager = StateObject(wrappedValue: modelManager)
        _chatViewModel = StateObject(wrappedValue: chatVM)
    }

    var body: some Scene {
        WindowGroup {
            ChatView(
                viewModel: chatViewModel,
                store: store,
                modelManager: modelManager
            )
        }
    }
}
