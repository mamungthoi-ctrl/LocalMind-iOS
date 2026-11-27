import SwiftUI

struct ConversationListView: View {
    @ObservedObject var store: ConversationStore
    @Environment(\.dismiss) private var dismiss
    @State private var searchText = ""

    private var filteredConversations: [Conversation] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        if query.isEmpty {
            return store.conversations
        }
        return store.conversations.filter { conv in
            conv.title.localizedCaseInsensitiveContains(query) ||
            conv.messages.contains { $0.content.localizedCaseInsensitiveContains(query) }
        }
    }

    var body: some View {
        NavigationStack {
            List {
                ForEach(filteredConversations) { conv in
                    Button {
                        store.selectConversation(conv.id)
                        dismiss()
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(conv.title)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundColor(.primary)
                                    .lineLimit(1)
                                HStack(spacing: 6) {
                                    Text("\(conv.messages.count) tin nhắn")
                                    Text("•")
                                    Text(conv.updatedAt, style: .relative)
                                }
                                .font(.caption)
                                .foregroundColor(.secondary)
                            }
                            Spacer()
                            if conv.id == store.activeConversationID {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundColor(.accentColor)
                            }
                        }
                        .padding(.vertical, 2)
                    }
                    .swipeActions(edge: .trailing) {
                        Button(role: .destructive) {
                            store.deleteConversation(id: conv.id)
                        } label: {
                            Label("Xóa", systemImage: "trash")
                        }
                    }
                }
            }
            .searchable(text: $searchText, prompt: "Tìm trong lịch sử chat")
            .navigationTitle("Lịch sử trò chuyện")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button {
                        store.createNewConversation()
                        dismiss()
                    } label: {
                        Label("Mới", systemImage: "square.and.pencil")
                    }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Đóng") { dismiss() }
                        .fontWeight(.semibold)
                }
            }
        }
    }
}
