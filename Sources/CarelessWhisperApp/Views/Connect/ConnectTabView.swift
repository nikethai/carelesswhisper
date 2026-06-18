import SwiftUI
#if os(macOS)
import AppKit
#endif

// MARK: - Connect Tab View

/// Connect tab containing integration settings (Obsidian, Webhook, Notion)
struct ConnectTabView: View {
    @ObservedObject var viewModel: AppViewModel
    @ObservedObject var settings: SettingsStore
    @Environment(\.layoutMode) private var layoutMode

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DesignTokens.sectionSpacing) {
                overviewCard
                integrationContent
            }
            .frame(maxWidth: DesignTokens.contentMaxWidth, alignment: .leading)
            .padding(DesignTokens.standardPadding)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(DesignTokens.backgroundLight)
    }

    @ViewBuilder
    private var integrationContent: some View {
        if layoutMode == .compact {
            VStack(alignment: .leading, spacing: DesignTokens.sectionSpacing) {
                obsidianCard
                folderCard
                webhookCard
                notionCard
                deliveryHealthCard
            }
        } else {
            VStack(alignment: .leading, spacing: DesignTokens.sectionSpacing) {
                HStack(alignment: .top, spacing: DesignTokens.sectionSpacing) {
                    obsidianCard
                    folderCard
                }

                HStack(alignment: .top, spacing: DesignTokens.sectionSpacing) {
                    webhookCard
                    notionCard
                }

                deliveryHealthCard
            }
        }
    }

    private var overviewCard: some View {
        SectionCard(background: DesignTokens.heroSurface, spacing: 18) {
            HStack(alignment: .top, spacing: 16) {
                VStack(alignment: .leading, spacing: 8) {
                    FieldLabel(text: "Export Overview")

                    Text("Send meeting outputs where your team already works")
                        .font(.system(size: 28, weight: .bold, design: .rounded))
                        .foregroundStyle(DesignTokens.primaryText)

                    Text("Choose which destinations should receive transcripts and summaries after a meeting is finalized. Each connector stays optional and can be configured independently.")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(DesignTokens.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 12)

                VStack(alignment: .trailing, spacing: 10) {
                    StatusBadge(text: "\(enabledIntegrationCount) destinations enabled", tone: enabledIntegrationCount > 0 ? .accent : .neutral, systemImage: "point.3.connected.trianglepath.dotted")
                    StatusBadge(text: viewModel.deadLetterCount == 0 ? "Delivery healthy" : "\(viewModel.deadLetterCount) failed delivery(s)", tone: viewModel.deadLetterCount == 0 ? .success : .warning, systemImage: viewModel.deadLetterCount == 0 ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                }
            }
        }
    }

    private var obsidianCard: some View {
        integrationCard(
            title: "Obsidian",
            subtitle: "Write completed meetings into a local vault for personal knowledge capture.",
            systemImage: "books.vertical",
            isEnabled: settings.exportToObsidian,
            binding: $settings.exportToObsidian,
            enabledText: "Vault export enabled"
        ) {
            FormFieldGroup(label: "Vault Path", spacing: 8) {
                TextField("/Users/you/Notes", text: $settings.obsidianVaultPath)
                    .textFieldStyle(.plain)
                    .inputFieldStyle()
            }

            FormFieldGroup(label: "Folder", spacing: 8) {
                TextField("Meetings", text: $settings.obsidianFolder)
                    .textFieldStyle(.plain)
                    .inputFieldStyle()
            }
        }
    }

    private var webhookCard: some View {
        integrationCard(
            title: "Webhook",
            subtitle: "Forward meeting payloads to automation tools like Make, n8n, Zapier, or your own endpoint.",
            systemImage: "paperplane",
            isEnabled: settings.exportToWebhook,
            binding: $settings.exportToWebhook,
            enabledText: "Webhook delivery enabled"
        ) {
            FormFieldGroup(label: "Webhook URL", spacing: 8) {
                TextField("https://example.com/hooks/meeting", text: $settings.webhookURL)
                    .textFieldStyle(.plain)
                    .inputFieldStyle()
            }

            FormFieldGroup(label: "Bearer Token", spacing: 8) {
                SecureField("Optional", text: $settings.webhookBearerToken)
                    .textFieldStyle(.plain)
                    .inputFieldStyle()
            }
        }
    }

    private var folderCard: some View {
        integrationCard(
            title: "Folder / UpNote",
            subtitle: "Write markdown files into a local folder for UpNote imports or any watched notes directory.",
            systemImage: "folder",
            isEnabled: settings.exportToFolder,
            binding: $settings.exportToFolder,
            enabledText: "Folder export enabled"
        ) {
            FormFieldGroup(label: "Export Path", spacing: 8) {
                HStack(spacing: 10) {
                    TextField("/Users/you/Exports", text: $settings.folderExportPath)
                        .textFieldStyle(.plain)
                        .inputFieldStyle()

                    Button("Choose…") {
                        chooseFolder()
                    }
                    .buttonStyle(SecondaryButtonStyle())
                }
            }

            FormFieldGroup(label: "Subfolder", spacing: 8) {
                TextField("Meetings", text: $settings.folderExportSubfolder)
                    .textFieldStyle(.plain)
                    .inputFieldStyle()
            }

            FormFieldGroup(label: "Frontmatter Tags", spacing: 8) {
                TextField("meetings, carelesswhisper", text: $settings.folderExportTags)
                    .textFieldStyle(.plain)
                    .inputFieldStyle()
            }
        }
    }

    private var notionCard: some View {
        integrationCard(
            title: "Notion",
            subtitle: "Create structured meeting records in a Notion database for searchable team docs.",
            systemImage: "doc.text",
            isEnabled: settings.exportToNotion,
            binding: $settings.exportToNotion,
            enabledText: "Notion sync enabled"
        ) {
            FormFieldGroup(label: "Integration Token", spacing: 8) {
                SecureField("secret_…", text: $settings.notionToken)
                    .textFieldStyle(.plain)
                    .inputFieldStyle()
            }

            FormFieldGroup(label: "Database ID", spacing: 8) {
                TextField("32-character database ID", text: $settings.notionDatabaseId)
                    .textFieldStyle(.plain)
                    .inputFieldStyle()
            }
        }
    }

    private var deliveryHealthCard: some View {
        SectionCard(spacing: 16) {
            SectionHeader(
                title: "Delivery Health",
                subtitle: "Track connector failures so export problems do not disappear silently.",
                systemImage: "stethoscope",
                titleSize: 17,
                subtitleSize: 13
            )

            if viewModel.deadLetterCount > 0 {
                StatusBadge(text: "\(viewModel.deadLetterCount) delivery(s) failed", tone: .warning, systemImage: "exclamationmark.triangle.fill")

                Text("Retry failed deliveries after verifying the target destination is reachable and credentials are still valid.")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(DesignTokens.secondaryText)

                Button("Retry Deliveries") {
                    viewModel.retryDeadLetters()
                }
                .buttonStyle(SecondaryButtonStyle())
            } else {
                StatusBadge(text: "All exports are healthy", tone: .success, systemImage: "checkmark.circle.fill")

                Text("No failed connector jobs are waiting for retry. When a delivery error happens, it will surface here so it can be handled intentionally.")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(DesignTokens.secondaryText)
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }

    private func integrationCard<Content: View>(
        title: String,
        subtitle: String,
        systemImage: String,
        isEnabled: Bool,
        binding: Binding<Bool>,
        enabledText: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        SectionCard(spacing: 16) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 8) {
                        Image(systemName: systemImage)
                            .foregroundStyle(DesignTokens.primaryBrand)

                        Text(title)
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(DesignTokens.primaryText)
                    }

                    Text(subtitle)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(DesignTokens.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 8)

                Toggle("", isOn: binding)
                    .labelsHidden()
                    .toggleStyle(SwitchToggleStyle(tint: DesignTokens.primaryBrand))
            }

            StatusBadge(
                text: isEnabled ? enabledText : "Disabled",
                tone: isEnabled ? .accent : .neutral,
                systemImage: isEnabled ? "checkmark.circle.fill" : "minus.circle"
            )

            if isEnabled {
                VStack(alignment: .leading, spacing: 14) {
                    content()
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }

    private var enabledIntegrationCount: Int {
        [
            settings.exportToObsidian,
            settings.exportToFolder,
            settings.exportToWebhook,
            settings.exportToNotion
        ]
        .filter { $0 }
        .count
    }

    private func chooseFolder() {
        #if os(macOS)
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false
        panel.prompt = "Choose"

        if panel.runModal() == .OK {
            settings.folderExportPath = panel.url?.path ?? settings.folderExportPath
        }
        #endif
    }
}
