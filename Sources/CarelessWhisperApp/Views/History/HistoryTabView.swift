import SwiftUI

struct HistoryTabView: View {
    @ObservedObject var viewModel: AppViewModel
    @State private var searchText: String = ""
    @State private var searchDebounceTask: Task<Void, Never>?

    var body: some View {
        Group {
            if viewModel.historySessions.isEmpty {
                emptyState
            } else {
                listContent
            }
        }
        .background(DesignTokens.backgroundLight)
        .searchable(text: $searchText, prompt: "Search titles, summaries, or transcript text")
        .navigationDestination(for: UUID.self) { sessionID in
            SessionDetailView(viewModel: viewModel, sessionID: sessionID)
        }
        .onAppear {
            searchText = viewModel.historySearchQuery
            viewModel.refreshSessionHistory(searchQuery: searchText)
        }
        .onChange(of: searchText) { _, newValue in
            searchDebounceTask?.cancel()
            searchDebounceTask = Task {
                try? await Task.sleep(for: .milliseconds(300))
                guard !Task.isCancelled else { return }
                viewModel.refreshSessionHistory(searchQuery: newValue)
            }
        }
    }

    private var listContent: some View {
        List {
            overviewSection

            Section {
                ForEach(viewModel.historySessions) { session in
                    NavigationLink(value: session.id) {
                        HistorySessionRow(session: session)
                    }
                    .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                        Button(role: .destructive) {
                            viewModel.deleteHistorySession(id: session.id)
                        } label: {
                            Label("Delete", systemImage: "trash")
                        }
                    }
                    .contextMenu {
                        Button {
                            viewModel.deleteHistorySession(id: session.id)
                        } label: {
                            Label("Delete Session", systemImage: "trash")
                        }
                    }
                }
            } header: {
                Text("Saved Sessions")
            }
        }
        .listStyle(.inset)
    }

    private var overviewSection: some View {
        Section {
            SectionCard(background: DesignTokens.heroSurface, spacing: 18) {
                HStack(alignment: .top, spacing: 16) {
                    VStack(alignment: .leading, spacing: 8) {
                        FieldLabel(text: "Session History")

                        Text("Browse finalized meetings")
                            .font(.system(size: 28, weight: .bold, design: .rounded))
                            .foregroundStyle(DesignTokens.primaryText)

                        Text("History is now persisted locally with searchable transcripts, summaries, and one-click re-export.")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(DesignTokens.secondaryText)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    Spacer(minLength: 12)

                    VStack(alignment: .trailing, spacing: 10) {
                        StatusBadge(
                            text: "\(viewModel.historySessions.count) saved",
                            tone: viewModel.historySessions.isEmpty ? .neutral : .accent,
                            systemImage: "clock.arrow.circlepath"
                        )

                        if !viewModel.historyStatusMessage.isEmpty {
                            StatusBadge(
                                text: viewModel.historyStatusMessage,
                                tone: .neutral,
                                systemImage: "text.badge.checkmark"
                            )
                        }
                    }
                }
            }
            .listRowInsets(EdgeInsets())
            .listRowBackground(Color.clear)
        }
    }

    private var emptyState: some View {
        ScrollView {
            VStack {
                Spacer(minLength: 40)

                SectionCard(background: DesignTokens.heroSurface, alignment: .center, spacing: 12) {
                    Image(systemName: "clock.arrow.circlepath")
                        .font(.system(size: 44))
                        .foregroundStyle(DesignTokens.primaryBrand)

                    Text(searchText.isEmpty ? "No saved meetings yet" : "No matching sessions")
                        .font(.system(size: 20, weight: .bold, design: .rounded))
                        .foregroundStyle(DesignTokens.primaryText)

                    Text(
                        searchText.isEmpty
                            ? "Finish a meeting and it will appear here with its transcript and summary."
                            : "Try a different search term or clear the filter to see the full history."
                    )
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(DesignTokens.secondaryText)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 520)

                    if !viewModel.historyStatusMessage.isEmpty {
                        StatusBadge(text: viewModel.historyStatusMessage, tone: .neutral, systemImage: "info.circle")
                    }
                }
                .frame(maxWidth: 720)

                Spacer(minLength: 40)
            }
            .frame(maxWidth: .infinity)
            .padding(DesignTokens.standardPadding)
        }
    }
}

private struct HistorySessionRow: View {
    let session: SessionHistorySummary

    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter
    }()

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(session.title)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(DesignTokens.primaryText)
                        .lineLimit(1)

                    Text(Self.dateFormatter.string(from: session.date))
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(DesignTokens.secondaryText)
                }

                Spacer(minLength: 8)

                StatusBadge(text: session.durationText, tone: .accent, systemImage: "timer")
            }

            if !session.summaryContent.isEmpty {
                Text(session.summaryContent)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(DesignTokens.secondaryText)
                    .lineLimit(3)
            } else if !session.transcriptPreview.isEmpty {
                Text(session.transcriptPreview)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(DesignTokens.secondaryText)
                    .lineLimit(3)
            }

            HStack(spacing: 8) {
                StatusBadge(text: session.language.uppercased(), tone: .neutral, systemImage: "globe")
                StatusBadge(text: session.asrModel, tone: .neutral, systemImage: "cpu")
                StatusBadge(text: "\(session.segmentCount) segment\(session.segmentCount == 1 ? "" : "s")", tone: .neutral, systemImage: "text.bubble")
            }
        }
        .padding(.vertical, 6)
    }
}
