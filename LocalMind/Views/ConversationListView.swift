import SwiftUI

/// Slide-out Left Sidebar Drawer matching the video (00:06 - 00:08 & 00:32):
/// - Header: "LocalMind" title + circular gear button for Settings
/// - Quick Studio shortcut + "Gần đây" (Recent conversations)
/// - Bottom bar: circular Search button + circular New Chat button
struct SidebarDrawerView: View {
    @ObservedObject var store: ConversationStore
    var onSelectConversation: () -> Void
    var onOpenSettings: () -> Void
    var onOpenImageStudio: () -> Void

    @State private var isSearching = false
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
        VStack(alignment: .leading, spacing: 0) {
            // Top Header: App Name + Circular Settings Gear
            HStack {
                Text("LocalMind")
                    .font(.system(size: 26, weight: .bold))
                    .foregroundColor(.white)

                Spacer()

                Button(action: onOpenSettings) {
                    Image(systemName: "gearshape")
                        .font(.system(size: 18, weight: .medium))
                        .foregroundColor(.white.opacity(0.85))
                        .frame(width: 40, height: 40)
                        .background(Color.white.opacity(0.08))
                        .clipShape(Circle())
                        .overlay(
                            Circle()
                                .stroke(Color.white.opacity(0.14), lineWidth: 0.8)
                        )
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 20)
            .padding(.top, 14)
            .padding(.bottom, 16)

            // Expandable Search Bar when bottom magnifying glass is tapped
            if isSearching {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .foregroundColor(.white.opacity(0.5))
                        .font(.system(size: 14))
                    TextField("Tìm cuộc trò chuyện...", text: $searchText)
                        .font(.system(size: 14))
                        .foregroundColor(.white)
                    if !searchText.isEmpty {
                        Button {
                            searchText = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundColor(.white.opacity(0.5))
                        }
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .background(Color.white.opacity(0.08))
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .padding(.horizontal, 18)
                .padding(.bottom, 12)
            }

            // Quick AI Image Studio Entry Card
            Button(action: onOpenImageStudio) {
                HStack(spacing: 10) {
                    ZStack {
                        Circle()
                            .fill(LinearGradient(
                                colors: [.purple, .pink],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ))
                            .frame(width: 30, height: 30)
                        Image(systemName: "wand.and.stars")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundColor(.white)
                    }
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Phòng tranh AI (Studio)")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(.white)
                        Text("Tạo ảnh & Thư viện tranh AI")
                            .font(.system(size: 11))
                            .foregroundColor(.white.opacity(0.55))
                    }
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(.white.opacity(0.4))
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(Color.purple.opacity(0.15))
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(Color.purple.opacity(0.35), lineWidth: 0.8)
                )
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 18)
            .padding(.bottom, 18)

            // Section Title: "Gần đây" ("最近")
            Text("Gần đây")
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(.white.opacity(0.45))
                .padding(.horizontal, 20)
                .padding(.bottom, 8)

            // Conversation History List
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 4) {
                    ForEach(filteredConversations) { conv in
                        let isSelected = conv.id == store.activeConversationID
                        Button {
                            store.selectConversation(conv.id)
                            onSelectConversation()
                        } label: {
                            HStack(spacing: 10) {
                                Text(conv.title)
                                    .font(.system(size: 16, weight: isSelected ? .semibold : .regular))
                                    .foregroundColor(isSelected ? .white : .white.opacity(0.82))
                                    .lineLimit(1)
                                Spacer()
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 11)
                            .background(
                                isSelected
                                    ? Color.white.opacity(0.10)
                                    : Color.clear
                            )
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        }
                        .buttonStyle(.plain)
                        .contextMenu {
                            Button(role: .destructive) {
                                store.deleteConversation(id: conv.id)
                            } label: {
                                Label("Xóa cuộc trò chuyện", systemImage: "trash")
                            }
                        }
                    }
                }
                .padding(.horizontal, 10)
            }

            Spacer()

            // Bottom Action Bar: Left Search Circle + Right New Chat Circle (matching video 00:07)
            HStack {
                Button {
                    withAnimation(.spring(response: 0.25, dampingFraction: 0.85)) {
                        isSearching.toggle()
                        if !isSearching { searchText = "" }
                    }
                } label: {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 17, weight: .medium))
                        .foregroundColor(isSearching ? .purple : .white.opacity(0.85))
                        .frame(width: 44, height: 44)
                        .background(Color.white.opacity(0.08))
                        .clipShape(Circle())
                        .overlay(
                            Circle()
                                .stroke(Color.white.opacity(0.14), lineWidth: 0.8)
                        )
                }
                .buttonStyle(.plain)

                Spacer()

                Button {
                    store.createNewConversation()
                    onSelectConversation()
                } label: {
                    Image(systemName: "square.and.pencil")
                        .font(.system(size: 17, weight: .medium))
                        .foregroundColor(.white.opacity(0.85))
                        .frame(width: 44, height: 44)
                        .background(Color.white.opacity(0.08))
                        .clipShape(Circle())
                        .overlay(
                            Circle()
                                .stroke(Color.white.opacity(0.14), lineWidth: 0.8)
                        )
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 14)
        }
        .background(Color(red: 0.04, green: 0.04, blue: 0.05))
        .overlay(
            Rectangle()
                .fill(Color.white.opacity(0.08))
                .frame(width: 0.6),
            alignment: .trailing
        )
    }
}
