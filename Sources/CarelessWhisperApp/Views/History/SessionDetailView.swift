import SwiftUI

struct SessionDetailView: View {
    @ObservedObject var viewModel: AppViewModel
    let sessionID: UUID

    @Environment(\.dismiss) private var dismiss
    @State private var detail: SessionHistoryDetail?
    @State private var isLoading = true
    @State private var errorMessage: String = ""
    @State private var isDeleteConfirmationPresented = false

    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter
    }()

    var body: some View {
        ScrollView {
            if isLoading {
                ProgressView("Loading session...")
                    .frame(maxWidth: .infinity, minHeight: 240)
            } else if let detail {
                VStack(alignment: .leading, spacing: DesignTokens.sectionSpacing) {
                    headerCard(detail: detail)
                    summaryCard(detail: detail)
                    transcriptCard(detail: detail)
                }
                .frame(maxWidth: DesignTokens.contentMaxWidth, alignment: .leading)
                .padding(DesignTokens.standardPadding)
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                RecorderEmptyState(
                    title: "Session unavailable",
                    message: errorMessage.isEmpty ? "This session could not be loaded." : errorMessage,
                    systemImage: "exclamationmark.triangle",
                    minHeight: 240,
                    maxMessageWidth: 380
                )
            }
        }
        .background(DesignTokens.backgroundLight)
        .navigationTitle(detail?.session.title ?? "Session")
        .task(id: sessionID) {
            await loadDetail()
        }
    }

    private func headerCard(detail: SessionHistoryDetail) -> some View {
        SectionCard(background: DesignTokens.heroSurface, spacing: 16) {
            HStack(alignment: .top, spacing: 16) {
                VStack(alignment: .leading, spacing: 8) {
                    FieldLabel(text: "Saved Session")

                    Text(detail.session.title)
                        .font(.system(size: 28, weight: .bold, design: .rounded))
                        .foregroundStyle(DesignTokens.primaryText)

                    Text(Self.dateFormatter.string(from: detail.session.date))
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(DesignTokens.secondaryText)
                }

                Spacer(minLength: 8)

                VStack(alignment: .trailing, spacing: 10) {
                    StatusBadge(text: detail.session.durationText, tone: .accent, systemImage: "timer")
                    StatusBadge(text: detail.session.asrModel, tone: .neutral, systemImage: "cpu")
                    StatusBadge(text: detail.session.language.uppercased(), tone: .neutral, systemImage: "globe")
                }
            }

            HStack(spacing: 10) {
                Button {
                    Task {
                        await viewModel.reexportHistorySession(id: detail.id)
                    }
                } label: {
                    Label("Re-export", systemImage: "square.and.arrow.up")
                }
                .buttonStyle(SecondaryButtonStyle())

                Button(role: .destructive) {
                    isDeleteConfirmationPresented = true
                } label: {
                    Label("Delete", systemImage: "trash")
                }
                .buttonStyle(SmallSecondaryButtonStyle())
                .confirmationDialog(
                    "Delete this session?",
                    isPresented: $isDeleteConfirmationPresented,
                    titleVisibility: .visible
                ) {
                    Button("Delete Session", role: .destructive) {
                        viewModel.deleteHistorySession(id: detail.id)
                        dismiss()
                    }
                } message: {
                    Text("This will permanently remove the transcript, summary, and all associated data. This action cannot be undone.")
                }

                Spacer(minLength: 0)

                if !viewModel.integrationStatus.isEmpty {
                    StatusBadge(text: viewModel.integrationStatus, tone: .neutral, systemImage: "point.3.connected.trianglepath.dotted")
                }
            }
        }
    }

    private func summaryCard(detail: SessionHistoryDetail) -> some View {
        SectionCard(spacing: 14) {
            SectionHeader(
                title: "Summary",
                subtitle: "The finalized summary stored for this meeting.",
                systemImage: "doc.text",
                titleSize: 17,
                subtitleSize: 13
            )

            Text(detail.renderedSummary.isEmpty ? "No summary saved." : detail.renderedSummary)
                .textSelection(.enabled)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(DesignTokens.primaryText)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func transcriptCard(detail: SessionHistoryDetail) -> some View {
        SectionCard(spacing: 14) {
            SectionHeader(
                title: "Transcript",
                subtitle: "Read-only session transcript in chronological order.",
                systemImage: "text.bubble",
                titleSize: 17,
                subtitleSize: 13
            )

            Text(detail.transcriptText.isEmpty ? "No transcript saved." : detail.transcriptText)
                .textSelection(.enabled)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(DesignTokens.primaryText)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    @MainActor
    private func loadDetail() async {
        isLoading = true
        errorMessage = ""

        do {
            detail = try await viewModel.loadHistorySessionDetail(id: sessionID)
            if detail == nil {
                errorMessage = "The saved record no longer exists."
            }
        } catch {
            detail = nil
            errorMessage = error.localizedDescription
        }

        isLoading = false
    }
}
