# OneDrive Slideshow

A native macOS 14+ slideshow utility for folders synced by the owner’s existing OneDrive installation. The owner has authorized public source hosting under `evanca/onedrive-slideshow`, an initial commit, and push. The app remains a personal-use utility; follow the purpose and Microsoft non-affiliation notice in `README.md`. No App Store release, accounts, marketing, analytics, or monetization is in scope.

- Swift Package Manager, SwiftUI/AppKit, AVFoundation, and ImageIO. No third-party dependencies.
- `Sources/OneDriveSlideshow`: small modules for folder resolution, capture dates, scanning, cache planning/copying, playback, and views.
- `Tests/OneDriveSlideshowTests`: filesystem and media behavior tests. Run `./scripts/check.sh`.
- `./scripts/build.sh` produces `dist/OneDrive Slideshow.app`; build products and temporary test media stay ignored.
- Read `README.md` for current behavior and limitations. `PLAYBOOK.md` tracks validation status.
- Never delete, pin/unpin, change timestamps, or write inside the user’s selected media folder. Only delete app-owned cache files.
- Do not inspect cloud-only EXIF during a scan: that hydrates the whole library. Keep date fallback behavior explicit.
- Preserve cache limits across concurrent fetches, cancellation, folder switching, and repeated navigation. Keep the displayed frame until its replacement is ready.
- No private photos in screenshots or repository fixtures. Final approval screenshots belong in `docs/screenshots`.
- macOS blocks terminal reads of the owner’s OneDrive folder on this machine. The native folder picker works. Never change privacy permissions or claim cloud-only/offline validation without evidence.

See `docs/verification.md` for completed checks and remaining validation limits. OneDrive’s separately managed cache is not controlled by the app; see the authoritative README explanation. Public source hosting does not imply a notarized app release. No project Discord channel is configured; do not send approval screenshots to an unrelated channel.
