import SwiftUI

@main struct OneDriveSlideshowApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @StateObject private var model = SlideshowModel()

    var body: some Scene {
        WindowGroup("OneDrive Slideshow") {
            SlideshowView(model: model)
                .tint(Color(red: 0.66, green: 0.80, blue: 0.96))
                .onAppear {
                    delegate.model = model
                    guard !delegate.didStart else { return }
                    delegate.didStart = true
                    let args = ProcessInfo.processInfo.arguments
                    if let i = args.firstIndex(of: "--photo-seconds"), args.indices.contains(i + 1), let seconds = Double(args[i + 1]) {
                        model.photoSeconds = max(1, min(30, seconds))
                    }
                    if let i = args.firstIndex(of: "--folder"), args.indices.contains(i + 1) {
                        model.open(URL(fileURLWithPath: args[i + 1]))
                    }
                    NSApp.activate(ignoringOtherApps: true)
                }
        }
        .defaultSize(width: 1180, height: 760)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("Open Folder…") { model.chooseFolder() }.keyboardShortcut("o")
                Button("Reload Folder") { model.reload() }.keyboardShortcut("r")
            }
        }
    }
}

@MainActor final class AppDelegate: NSObject, NSApplicationDelegate {
    weak var model: SlideshowModel?
    var didStart = false
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        Task { await model?.shutdown(); sender.reply(toApplicationShouldTerminate: true) }
        return .terminateLater
    }
}
