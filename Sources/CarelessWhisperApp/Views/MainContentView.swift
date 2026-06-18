import SwiftUI

#if os(macOS)
 import AppKit
#endif

// MARK: - Main Content View

/// Root shell containing the compact toolbar, record workspace, and modal destinations.
struct MainContentView: View {
 @ObservedObject var settings: SettingsStore
 @AppStorage("appViewMode") private var appViewModeRaw = AppViewMode.mini.rawValue
 @StateObject private var viewModel: AppViewModel
 @StateObject private var hudController: HudWindowController
 @State private var selectedTab: AppTab = .record
 @State private var presentedSheet: AppTab?

 init(settings: SettingsStore) {
  self._settings = ObservedObject(initialValue: settings)
  let vm = AppViewModel(settings: settings)
  self._viewModel = StateObject(wrappedValue: vm)
  self._hudController = StateObject(wrappedValue: HudWindowController(viewModel: vm))
 }

 var body: some View {
  GeometryReader { geometry in
   shellContent(for: geometry)
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(DesignTokens.backgroundLight)
    .sheet(
     item: $presentedSheet,
     onDismiss: {
      selectedTab = .record
     }
    ) { tab in
     NavigationStack {
      AppSheetContainer(title: tab.label) {
       sheetContent(for: tab)
        .environment(\.layoutMode, .compact)
      }
     }
     .frame(minWidth: min(geometry.size.width, 760), minHeight: min(geometry.size.height, 560))
    }
    .onAppear {
     resizeWindow(for: appViewMode, animated: false)
    }
    .onChange(of: appViewModeRaw) { _, _ in
     resizeWindow(for: appViewMode)
    }
  }
  .onChange(of: settings.asrModel) { _, _ in
   viewModel.prewarmSelectedASRModelIfNeeded()
  }
  .onChange(of: settings.enableExperimentalMultiEngine) { _, _ in
   viewModel.reconfigureRoutingRuntime()
   viewModel.refreshModelReadiness()
   viewModel.prewarmSelectedASRModelIfNeeded()
  }
  .onChange(of: settings.enableParakeetEnglishRoute) { _, _ in
   viewModel.reconfigureRoutingRuntime()
   viewModel.refreshModelReadiness()
   viewModel.prewarmSelectedASRModelIfNeeded()
  }
  .onChange(of: settings.enableQwenMultilingualRoute) { _, _ in
   viewModel.reconfigureRoutingRuntime()
   viewModel.refreshModelReadiness()
   viewModel.prewarmSelectedASRModelIfNeeded()
  }
  .onChange(of: settings.parakeetModel) { _, _ in
   viewModel.reconfigureRoutingRuntime()
   viewModel.refreshModelReadiness()
   viewModel.prewarmSelectedASRModelIfNeeded()
  }
  .onChange(of: settings.enableFluidAudioStreaming) { _, _ in
   viewModel.reconfigureRoutingRuntime()
  }
  .onChange(of: settings.qwenModel) { _, _ in
   viewModel.reconfigureRoutingRuntime()
   viewModel.refreshModelReadiness()
   viewModel.prewarmSelectedASRModelIfNeeded()
  }
  .onReceive(viewModel.$isHudVisible) { visible in
   if visible {
    hudController.present()
   } else {
    hudController.dismiss()
   }
  }
 }

 private var appViewMode: AppViewMode {
  get { AppViewMode(rawValue: appViewModeRaw) ?? .mini }
  nonmutating set { appViewModeRaw = newValue.rawValue }
 }

 @ViewBuilder
 private func shellContent(for geometry: GeometryProxy) -> some View {
  switch appViewMode {
  case .mini:
   MiniRecorderView(
    viewModel: viewModel,
    settings: settings,
    onOpenSettings: { openSheet(.settings) },
    onOpenConnect: { openSheet(.connect) },
    onOpenFullView: { setAppViewMode(.full) }
   )
   .environment(\.layoutMode, .mini)

  case .full:
   let layoutMode: LayoutMode =
    geometry.size.width < DesignTokens.compactBreakpoint ? .compact : .regular
   let showsCompactTabLabels = geometry.size.width >= DesignTokens.compactTabLabelBreakpoint

   VStack(spacing: 0) {
    CompactMainToolbar(
     viewModel: viewModel,
     settings: settings,
     layoutMode: layoutMode,
     appViewMode: .full,
     onOpenSettings: { openSheet(.settings) },
     onOpenConnect: { openSheet(.connect) },
     onToggleAppViewMode: { setAppViewMode(.mini) }
    )
    .environment(\.layoutMode, layoutMode)

    RecordTabView(
     viewModel: viewModel,
     settings: settings,
     onOpenSettings: { openSheet(.settings) }
    )
    .environment(\.layoutMode, layoutMode)
    .frame(maxWidth: .infinity, maxHeight: .infinity)

    CompactTabBar(
     selectedTab: Binding(
      get: { presentedSheet ?? .record },
      set: { handleTabSelection($0) }
     ),
     showsLabels: showsCompactTabLabels,
     onSelect: handleTabSelection
    )
   }
  }
 }

 private func handleTabSelection(_ tab: AppTab) {
  guard tab.isEnabled else {
   return
  }

  guard tab != .record else {
   selectedTab = .record
   presentedSheet = nil
   return
  }

  openSheet(tab)
 }

 private func openSheet(_ tab: AppTab) {
  selectedTab = tab
  presentedSheet = tab
 }

 private func setAppViewMode(_ mode: AppViewMode) {
  guard appViewMode != mode else {
   return
  }

  if mode == .mini {
   selectedTab = .record
   presentedSheet = nil
  }

  appViewMode = mode
 }

 @ViewBuilder
 private func sheetContent(for tab: AppTab) -> some View {
  switch tab {
  case .record:
   RecordTabView(viewModel: viewModel, settings: settings, onOpenSettings: { openSheet(.settings) })
  case .history:
   HistoryTabView(viewModel: viewModel)
  case .connect:
   ConnectTabView(viewModel: viewModel, settings: settings)
  case .settings:
   SettingsTabView(viewModel: viewModel, settings: settings)
  }
 }

 private func resizeWindow(for mode: AppViewMode, animated: Bool = true) {
  #if os(macOS)
   DispatchQueue.main.async {
    let window =
     NSApplication.shared.keyWindow
     ?? NSApplication.shared.mainWindow
     ?? NSApplication.shared.windows.first

    guard let window else {
     return
    }

    let targetSize: NSSize
    let minimumSize: NSSize

    switch mode {
    case .mini:
     targetSize = NSSize(
      width: DesignTokens.miniDefaultWidth, height: DesignTokens.miniDefaultHeight)
     minimumSize = targetSize
    case .full:
     targetSize = NSSize(
      width: DesignTokens.fullDefaultWidth, height: DesignTokens.fullDefaultHeight)
     minimumSize = NSSize(
      width: DesignTokens.fullMinimumWidth, height: DesignTokens.fullMinimumHeight)
    }

    window.minSize = minimumSize

    if animated {
     NSAnimationContext.runAnimationGroup { context in
      context.duration = 0.18
      window.animator().setContentSize(targetSize)
     }
    } else {
     window.setContentSize(targetSize)
    }
   }
  #endif
 }
}

private struct AppSheetContainer<Content: View>: View {
 let title: String
 let content: Content

 @Environment(\.dismiss) private var dismiss

 init(title: String, @ViewBuilder content: () -> Content) {
  self.title = title
  self.content = content()
 }

 var body: some View {
  VStack(spacing: 0) {
   HStack(spacing: 12) {
    Text(title)
     .font(.system(size: 16, weight: .semibold))
     .foregroundStyle(DesignTokens.primaryText)

    Spacer(minLength: 0)

    Button {
     dismiss()
    } label: {
     Image(systemName: "xmark")
      .font(.system(size: 11, weight: .bold))
      .foregroundStyle(DesignTokens.secondaryText)
      .frame(width: 28, height: 28)
      .background(DesignTokens.mutedSurface)
      .clipShape(Circle())
    }
    .buttonStyle(.plain)
    .keyboardShortcut("w", modifiers: .command)
    .help("Close")
   }
   .padding(.horizontal, 16)
   .padding(.vertical, 12)
   .background(DesignTokens.surface)
   .overlay(alignment: .bottom) {
    Rectangle()
     .fill(DesignTokens.divider)
     .frame(height: 1)
   }

   content
  }
  .background(DesignTokens.backgroundLight)
 }
}

// MARK: - Toolbar

private struct CompactMainToolbar: View {
 @ObservedObject var viewModel: AppViewModel
 @ObservedObject var settings: SettingsStore
 let layoutMode: LayoutMode
 let appViewMode: AppViewMode
 let onOpenSettings: () -> Void
 let onOpenConnect: () -> Void
 let onToggleAppViewMode: () -> Void

 private var statusText: String {
  if viewModel.isFinalizing { return "Finalizing" }
  if viewModel.isRecording { return "REC" }
  return "Ready"
 }

 private var statusTone: BadgeTone {
  if viewModel.isFinalizing { return .accent }
  return viewModel.isRecording ? .error : .success
 }

 private var statusSystemImage: String {
  if viewModel.isFinalizing { return "hourglass" }
  return viewModel.isRecording ? "record.circle.fill" : "checkmark.circle.fill"
 }

 @ViewBuilder
 private var enginePillMenu: some View {
  Menu {
   switch RecorderViewSupport.asrModelField(for: viewModel, settings: settings) {
   case .whisper(let options, _):
    Picker("Whisper Model", selection: $settings.asrModel) {
     ForEach(options, id: \.self) { model in
      Text(model).tag(model)
     }
    }
   case .parakeet(let options, _):
    Picker("Parakeet Model", selection: $settings.parakeetModel) {
     ForEach(options, id: \.self) { model in
      Text(model).tag(model)
     }
    }
   case .qwen(let options, _):
    Picker("Qwen Model", selection: $settings.qwenModel) {
     ForEach(options, id: \.self) { model in
      Text(model).tag(model)
     }
    }
   case .multiEngine:
    Button("Multi-engine") {}.disabled(true)
    Divider()
    Button("Manage in Settings →") { onOpenSettings() }
   }
  } label: {
   toolbarMenuLabel(
    title: RecorderViewSupport.shortASREngineLabel(for: settings),
    systemImage: "cpu"
   )
  }
  .menuStyle(.borderlessButton)
 }

 var body: some View {
  HStack(spacing: 10) {
   HamburgerMenu(
    appViewMode: appViewMode,
    onOpenSettings: onOpenSettings,
    onOpenConnect: onOpenConnect,
    onToggleViewMode: onToggleAppViewMode
   )

   Text(settings.meetingTitle)
    .font(.system(size: layoutMode == .compact ? 14 : 16, weight: .semibold))
    .foregroundStyle(DesignTokens.primaryText)
    .lineLimit(1)
    .truncationMode(.tail)
    .help(settings.meetingTitle)

   Spacer(minLength: 6)

   StatusBadge(
    text: statusText,
    tone: statusTone,
    systemImage: statusSystemImage
   )

   enginePillMenu

   Button(action: { viewModel.toggleHud() }) {
    Image(systemName: viewModel.isHudVisible ? "captions.bubble.fill" : "captions.bubble")
     .font(.system(size: 12, weight: .semibold))
     .foregroundStyle(viewModel.isHudVisible ? DesignTokens.primaryBrand : DesignTokens.primaryText)
     .frame(width: 28, height: 28)
     .background(DesignTokens.mutedSurface)
     .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
   }
   .buttonStyle(.plain)
   .help(viewModel.isHudVisible ? "Hide live captions" : "Show live captions")
  }
  .padding(.horizontal, 12)
  .padding(.vertical, layoutMode == .compact ? 8 : 10)
  .frame(
   maxWidth: .infinity,
   minHeight: layoutMode == .compact
    ? DesignTokens.compactToolbarHeight : DesignTokens.toolbarHeight, alignment: .leading
  )
  .background(DesignTokens.surface)
  .overlay(alignment: .bottom) {
   Rectangle()
    .fill(DesignTokens.divider)
    .frame(height: 1)
  }
 }

 private func toolbarMenuLabel(title: String, systemImage: String) -> some View {
  HStack(spacing: 6) {
   Image(systemName: systemImage)
    .font(.system(size: 12, weight: .semibold))

   Text(title)
    .font(.system(size: 12, weight: .semibold))
    .lineLimit(1)

   Image(systemName: "chevron.down")
    .font(.system(size: 9, weight: .bold))
  }
  .foregroundStyle(DesignTokens.primaryText)
  .padding(.horizontal, 10)
  .padding(.vertical, 8)
  .background(DesignTokens.mutedSurface)
  .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
 }
}

// MARK: - History Placeholder (REMOVED — now using HistoryTabView)
