import SwiftUI

struct FolderSidebar: View {
    @ObservedObject var model: SlideshowModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                VStack(alignment: .leading, spacing: 12) {
                    heading("YOUR FOLDER")
                    Button { model.chooseFolder() } label: {
                        Label("Choose folder…", systemImage: "folder").frame(maxWidth: .infinity)
                    }.controlSize(.large)
                    Text("Or paste a OneDrive folder link or local path.")
                        .font(.system(size: 12)).foregroundStyle(.secondary)
                    TextField("Folder link or path", text: $model.sourceText, axis: .vertical)
                        .lineLimit(2...3).textFieldStyle(.roundedBorder).font(.system(size: 12))
                        .accessibilityLabel("Folder link or path")
                    Button("Open folder") { model.openSource() }
                        .disabled(model.sourceText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    Toggle("Include subfolders", isOn: $model.recursive)
                        .onChange(of: model.recursive) { model.reload() }
                }
                Divider()
                VStack(alignment: .leading, spacing: 14) {
                    heading("PLAYBACK")
                    HStack {
                        Text("Photo duration")
                        Spacer()
                        Text("\(Int(model.photoSeconds)) sec").foregroundStyle(.secondary).monospacedDigit()
                    }
                    Slider(value: $model.photoSeconds, in: 2...30, step: 1)
                        .accessibilityLabel("Photo duration")
                        .onChange(of: model.photoSeconds) { model.changeTiming() }
                    Text("Videos play to the end. The slideshow loops automatically.")
                        .font(.system(size: 12)).foregroundStyle(.secondary)
                    Toggle("Mute videos", isOn: $model.muted)
                    Label("Date taken · Oldest first", systemImage: "calendar")
                        .font(.system(size: 12)).foregroundStyle(.secondary)
                    if model.fallbackCount > 0 {
                        Text("\(model.fallbackCount) items use file dates because capture dates aren’t available.")
                            .font(.system(size: 11)).foregroundStyle(.secondary)
                    }
                }
                Divider()
                VStack(alignment: .leading, spacing: 12) {
                    heading("ROLLING BUFFER")
                    Picker("Cache limit", selection: $model.cacheGiB) {
                        ForEach([1, 2, 4, 8, 16], id: \.self) { Text("\($0) GB").tag($0) }
                    }.onChange(of: model.cacheGiB) { model.reload() }
                    HStack {
                        Circle().fill(model.bufferCount > 1 ? Color.green : Color.secondary).frame(width: 6, height: 6)
                        Text("\(model.bufferCount) files · \(ByteCountFormatter.string(fromByteCount: model.bufferBytes, countStyle: .file))")
                            .font(.system(size: 12)).foregroundStyle(.secondary)
                    }
                    Text("Upcoming files download ahead. Passed files leave the app’s cache automatically.")
                        .font(.system(size: 12)).foregroundStyle(.secondary)
                    Text("OneDrive manages its own downloaded copies.")
                        .font(.system(size: 11)).foregroundStyle(.secondary)
                }
                if !model.warnings.isEmpty {
                    Label("\(model.warnings.count) folders or files could not be read", systemImage: "exclamationmark.triangle")
                        .font(.caption).foregroundStyle(.orange).help(model.warnings.joined(separator: "\n"))
                }
                Spacer(minLength: 0)
                VStack(alignment: .leading, spacing: 6) {
                    Label("Plays from your Mac", systemImage: "desktopcomputer").font(.system(size: 12, weight: .medium))
                    Text("Your existing OneDrive sign-in.\nNo sharing or extra account.")
                        .font(.system(size: 11)).foregroundStyle(.secondary)
                }.padding(.top, 6)
            }.font(.system(size: 13)).padding(22)
        }.background(Color.white.opacity(0.025))
    }

    private func heading(_ title: String) -> some View {
        Text(title).font(.system(size: 10, weight: .semibold)).tracking(1.6).foregroundStyle(.secondary)
    }
}
