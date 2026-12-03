import Foundation

enum FolderResolver {
    static var roots: [URL] {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let cloud = home.appendingPathComponent("Library/CloudStorage")
        let folders = (try? FileManager.default.contentsOfDirectory(at: cloud, includingPropertiesForKeys: nil)) ?? []
        var candidates = folders.filter { $0.lastPathComponent.hasPrefix("OneDrive-") }
        candidates.append(home.appendingPathComponent("OneDrive"))
        var seen = Set<String>()
        return candidates.map { $0.resolvingSymlinksInPath() }.filter {
            FileManager.default.fileExists(atPath: $0.path) && seen.insert($0.path).inserted
        }
    }

    static func resolve(_ input: String, roots: [URL] = roots) throws -> URL {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { throw SlideshowError.message("Choose a folder or paste its OneDrive link.") }
        if !text.contains("://") {
            return try directory(URL(fileURLWithPath: (text as NSString).expandingTildeInPath))
        }
        guard let components = URLComponents(string: text) else {
            throw SlideshowError.message("That folder link is not valid.")
        }
        if components.scheme == "file", let url = components.url { return try directory(url) }
        guard components.scheme == "https", components.host?.lowercased() == "onedrive.live.com",
              let path = components.queryItems?.first(where: { $0.name == "id" })?.value else {
            throw SlideshowError.message("Use a personal OneDrive folder link, or choose its local folder. Shared links are not needed.")
        }
        var parts = path.split(separator: "/").map(String.init)
        guard parts.count >= 3, parts[0] == "personal", parts[2] == "Documents",
              !parts.contains(".."), !parts.contains(".") else {
            throw SlideshowError.message("This link does not contain a local folder path. Use Choose folder instead.")
        }
        parts.removeFirst(3) // The web Documents library is the local OneDrive root.
        let matches = roots.compactMap { root -> URL? in
            let candidate = parts.reduce(root) { $0.appendingPathComponent($1) }
            return try? directory(candidate)
        }
        guard matches.count == 1, let match = matches.first else {
            throw SlideshowError.message(matches.isEmpty
                ? "The folder is not available locally. Enable it in OneDrive’s Choose folders, then choose it here."
                : "More than one local OneDrive folder matches. Choose the folder for your account.")
        }
        return match
    }

    private static func directory(_ url: URL) throws -> URL {
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory), isDirectory.boolValue else {
            throw SlideshowError.message("That folder could not be found. Choose an existing local folder.")
        }
        return url.resolvingSymlinksInPath()
    }
}
