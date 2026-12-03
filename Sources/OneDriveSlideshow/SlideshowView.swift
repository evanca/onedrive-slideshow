import SwiftUI
import AVKit

struct SlideshowView: View {
    @ObservedObject var model: SlideshowModel
    @State private var showSettings = true

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider().overlay(Color.white.opacity(0.06))
            HStack(spacing: 0) {
                if showSettings { FolderSidebar(model: model).frame(width: 272) }
                VStack(spacing: 0) {
                    stage.padding(24)
                    playbackBar.padding(.horizontal, 28).padding(.bottom, 24)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(Color(red: 0.075, green: 0.085, blue: 0.10))
        .preferredColorScheme(.dark)
        .frame(minWidth: 820, minHeight: 540)
    }

    private var header: some View {
        HStack(spacing: 12) {
            Image(systemName: "play.rectangle.on.rectangle").font(.title2).foregroundStyle(Color.accentColor)
            VStack(alignment: .leading, spacing: 3) {
                Text("OneDrive Slideshow").font(.system(size: 15, weight: .semibold))
                Text(model.folder?.lastPathComponent ?? "A folder. A lifetime of moments.")
                    .font(.system(size: 12)).foregroundStyle(.secondary)
            }
            Spacer()
            if !model.items.isEmpty {
                Label("\(model.items.count) items", systemImage: "photo.stack").font(.callout).foregroundStyle(.secondary)
                Divider().frame(height: 18).padding(.horizontal, 8)
            }
            Button { showSettings.toggle() } label: { Image(systemName: "sidebar.left") }
                .buttonStyle(.borderless).help("Show or hide folder settings").accessibilityLabel("Toggle settings")
            Button { model.fullScreen() } label: { Image(systemName: "arrow.up.left.and.arrow.down.right") }
                .buttonStyle(.borderless).padding(.leading, 10).help("Full screen (⌘F)")
                .accessibilityLabel("Full screen").keyboardShortcut("f", modifiers: .command)
        }
        .padding(.horizontal, 24).padding(.vertical, 18)
    }

    private var stage: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 12).fill(Color.black.opacity(0.6))
            if let player = model.player {
                MovieSurface(player: player).clipShape(RoundedRectangle(cornerRadius: 12))
            } else if let image = model.image {
                Image(nsImage: image).resizable().aspectRatio(contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: 8)).padding(1)
            } else {
                VStack(spacing: 18) {
                    Image(systemName: "photo.on.rectangle.angled")
                        .font(.system(size: 44, weight: .ultraLight)).foregroundStyle(Color.accentColor.opacity(0.8))
                    Text(model.items.isEmpty && model.folder != nil && !model.isScanning ? "No photos or videos found" : "Your memories, in motion.")
                        .font(.system(size: 26, weight: .medium, design: .rounded))
                    Text(model.folder == nil ? "Choose a OneDrive folder to start your slideshow.\nPhotos and videos play together, in date order." : model.status)
                        .font(.system(size: 14)).foregroundStyle(.secondary).multilineTextAlignment(.center)
                    if model.folder == nil {
                        Button("Choose folder…") { model.chooseFolder() }
                            .buttonStyle(.borderedProminent).controlSize(.large).padding(.top, 4)
                    }
                }.padding(40)
            }
            if model.isBuffering || model.isScanning {
                VStack { Spacer(); HStack(spacing: 10) {
                    ProgressView().controlSize(.small)
                    Text(model.status).font(.callout).lineLimit(1)
                    Spacer(minLength: 0)
                    Button("Cancel") { model.stop() }.buttonStyle(.bordered)
                }.padding(14).background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 10)).padding(16) }
            }
            if let error = model.error {
                VStack(spacing: 14) {
                    Image(systemName: "exclamationmark.triangle").font(.title2).foregroundStyle(.orange)
                    Text(error).font(.callout).multilineTextAlignment(.center).textSelection(.enabled)
                    HStack {
                        Button("Choose folder…") { model.chooseFolder() }
                        if !model.items.isEmpty {
                            Button("Retry") { model.show(model.index, play: true) }
                            Button("Skip") { model.show(model.index + 1, play: true) }.buttonStyle(.borderedProminent)
                        }
                    }
                }.padding(24).frame(maxWidth: 440).background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14)).padding(24)
            }
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var playbackBar: some View {
        HStack(spacing: 18) {
            VStack(alignment: .leading, spacing: 5) {
                Text(model.displayed?.name ?? "Ready when you are").font(.system(size: 13, weight: .medium)).lineLimit(1)
                if let item = model.displayed {
                    Text(item.date.formatted(date: .abbreviated, time: .shortened))
                        .font(.system(size: 12)).foregroundStyle(.secondary).help(item.dateSource.rawValue)
                } else { Text("Photos + videos · Oldest first").font(.system(size: 12)).foregroundStyle(.secondary) }
            }.frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: 20) {
                Button { model.show(model.index - 1) } label: { Image(systemName: "backward.end.fill") }
                    .accessibilityLabel("Previous slide").keyboardShortcut(.leftArrow, modifiers: [])
                Button { model.togglePlayback() } label: {
                    Image(systemName: model.isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 19)).frame(width: 48, height: 48)
                        .background(Color.accentColor, in: Circle()).foregroundStyle(Color.black)
                }.accessibilityLabel(model.isPlaying ? "Pause slideshow" : "Play slideshow")
                    .keyboardShortcut(.space, modifiers: [])
                Button { model.show(model.index + 1) } label: { Image(systemName: "forward.end.fill") }
                    .accessibilityLabel("Next slide").keyboardShortcut(.rightArrow, modifiers: [])
            }.buttonStyle(.plain).disabled(model.items.isEmpty || model.isScanning)
            VStack(alignment: .trailing, spacing: 5) {
                Text(model.items.isEmpty ? "— / —" : "\(model.index + 1) / \(model.items.count)").monospacedDigit().font(.callout)
                Text(model.isBuffering ? "Buffering…" : "\(model.bufferCount) buffered")
                    .font(.system(size: 12)).foregroundStyle(.secondary)
            }.frame(maxWidth: .infinity, alignment: .trailing)
        }
    }
}

private struct MovieSurface: NSViewRepresentable {
    let player: AVPlayer
    func makeNSView(context: Context) -> AVPlayerView {
        let view = AVPlayerView()
        view.controlsStyle = .none; view.videoGravity = .resizeAspect
        view.player = player
        return view
    }
    func updateNSView(_ view: AVPlayerView, context: Context) { view.player = player }
}
