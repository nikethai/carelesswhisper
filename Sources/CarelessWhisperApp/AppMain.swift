import SwiftUI
#if os(macOS)
import AppKit
#endif

@main
struct CarelessWhisperAppMain: App {
    @StateObject private var settingsStore = SettingsStore()

    private static var shouldForceForegroundActivation: Bool {
        let env = ProcessInfo.processInfo.environment
        return env["TERM"] != nil || env["TERM_PROGRAM"] != nil
    }

    init() {
        #if os(macOS)
        Self.configureFluidAudioCacheHomeIfNeeded()

        // `swift run` launches the binary from a terminal process, so explicitly
        // promote it to a regular foreground app to allow keyboard focus.
        if Self.shouldForceForegroundActivation {
            NSApplication.shared.setActivationPolicy(.regular)
        }
        #endif
    }

    #if os(macOS)
    private static func configureFluidAudioCacheHomeIfNeeded() {
        let env = ProcessInfo.processInfo.environment
        if let existing = env["XDG_CACHE_HOME"], !existing.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return
        }

        guard let appSupport = try? FileManager.default.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        ) else {
            return
        }

        let cacheRoot = appSupport
            .appendingPathComponent("carelesswhisper", isDirectory: true)
            .appendingPathComponent("cache", isDirectory: true)

        do {
            try FileManager.default.createDirectory(at: cacheRoot, withIntermediateDirectories: true)
            setenv("XDG_CACHE_HOME", cacheRoot.path, 1)
        } catch {
            // Best-effort only: runtime can still proceed with default cache location.
        }
    }
    #endif

    var body: some Scene {
        WindowGroup {
            MainContentView(settings: settingsStore)
                .onAppear {
                    #if os(macOS)
                    if Self.shouldForceForegroundActivation {
                        NSApplication.shared.activate(ignoringOtherApps: true)
                    }
                    #endif
                }
        }
        .defaultSize(width: DesignTokens.miniDefaultWidth, height: DesignTokens.miniDefaultHeight)
    }
}
