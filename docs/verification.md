# Verification

Build: native macOS 14+ Apple Silicon bundle, ad-hoc signed locally, 964 KiB on disk. No external runtime or package dependency.

`./scripts/check.sh`: 12 tests passed. `./scripts/build.sh`: release build passed without source warnings. SwiftPM reports unavailable global cache directories inside the Codex sandbox; both scripts use a workspace-local compiler module cache.

Observed in the running release app:

- JPEG and HEIC rendering; video renders and advances automatically on completion.
- Pause, previous/next, wraparound, and rapid navigation remain responsive.
- Recursive off reduces the sample library from 3 items to 2; on restores all 3.
- Capture dates remain 1, 2, 3 January 2025 despite the test files being copied later.
- Fullscreen and sidebar visibility work; portrait media retains its aspect ratio.
- Normal app exit removes the playback session’s cached files.
- Native folder selection opens a personal OneDrive test library with 2,440 supported media items.
- Photos and a MOV video from that library buffer successfully; playback starts without an app error.

Screenshot `screenshots/playback.png` shows only sample media. Temporary sample files were removed after verification.

Not verified: forcibly interrupted OneDrive downloads, offline/slow-network behavior against live File Provider, exact capture order for files missing metadata, Intel builds, and public notarized distribution. OneDrive’s provider-owned cache remains outside the app’s byte budget. See README for the implemented behavior and limits.
