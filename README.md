# OneDrive Slideshow

I made this private app for my own personal use. I’m sharing the source publicly, but the app is not intended for any commercial purpose. It is an independent personal project and is **not affiliated with, endorsed by, or sponsored by Microsoft**. Microsoft and OneDrive are trademarks of Microsoft Corporation.

A small native macOS app that plays photos and videos from your own local OneDrive folder. No Microsoft API registration, additional login, sharing link, server, or bundled browser. Requires macOS 14 or later and the OneDrive sync app for cloud-only files.

![OneDrive Slideshow displaying sample media](docs/screenshots/playback.png)

## Run

[Build the app](#build-and-verify), then open **dist/OneDrive Slideshow.app**. Click **Choose folder…** and select a folder inside OneDrive. macOS may ask to allow access to files managed by OneDrive. The folder must be enabled in OneDrive’s **Choose folders** settings so that its placeholders exist locally. Generated app bundles and build caches are not committed to this repository.

You can also paste a personal `https://onedrive.live.com/my?id=/personal/…/Documents/…` folder link or an absolute local path. Links resolve against local OneDrive folders; they do not fetch web pages or grant access to another account. If a link is ambiguous or has no usable path, use the folder picker. Use the picker if pasted paths do not have macOS file access.

- Subfolders are included by default. Symbolic links, hidden files, and packages are skipped.
- Photos use a configurable 2–30 second duration; videos play to the end. Playback loops.
- Space pauses/resumes; arrow keys move between items; ⌘F toggles full screen; ⌘O opens a folder; ⌘R rescans.
- Hide the settings sidebar for a larger picture. Videos can be muted.
- JPEG, HEIC/HEIF, PNG, TIFF, GIF (first frame), BMP, WebP, MOV, MP4, and M4V are recognized. Actual video codec support comes from macOS/AVFoundation; unsupported or corrupt media presents Retry and Skip.

## Dates

Oldest first, using this priority:

1. Embedded EXIF original capture date (including timezone when present), or video creation metadata, for already-downloaded files.
2. Recognized camera filename timestamp, such as `20250102_123456` or `2025-01-02 12.34.56`.
3. Spotlight’s indexed content creation date.
4. Filesystem creation date, then modification date.

Files with identical timestamps use their full paths as a deterministic tie breaker. The UI reports how many items fell back to filesystem dates, and the date label’s tooltip identifies its source. Dates without timezone metadata use the Mac’s current timezone.

Cloud-only placeholders are **not opened just to inspect EXIF**. This prevents a scan from downloading the whole library, but exact capture ordering cannot be guaranteed when an online-only file has no indexed date or recognizable camera filename. Order stays fixed during playback; Reload Folder rescans current metadata. No file dates or source files are modified.

## Buffering and storage

The app copies complete upcoming files into a private playback cache, using OneDrive’s existing File Provider integration to download placeholders. A video starts only after the whole copy is available, so playback does not read video data from the network mid-clip. Initial playback prepares up to three files. The rolling lookahead then targets two minutes of photos, capped at 24 mixed items and a configurable 1–16 GiB disk budget (2 GiB by default).

The current file stays protected during transitions. Passed copies outside the lookahead are removed as playback advances. Small libraries that fit entirely in the lookahead remain cached for smooth looping. Closing or changing folders clears the session cache; a later launch removes abandoned cache sessions whose owning process has exited. Source files are never removed, rewritten, pinned, or unpinned.

The cache budget includes active copy reservations. Files or transitions larger than the budget pause with a message to increase the limit. Downloads have a three-minute timeout and cancellation kills only the app’s copy subprocess. A low-space check leaves 64 MiB free before starting a copy. Photos decode to at most 3840 pixels on their longest edge to keep display memory bounded.

**OneDrive has a separate cache.** Reading an online-only file may leave a downloaded copy managed by OneDrive/macOS. This app’s limit does not bound that separate storage. Microsoft’s documented Mac pin/unpin commands require quitting the OneDrive sync app, so the slideshow does not invoke them. Use Finder’s OneDrive **Free Up Space** action when needed. See [Microsoft’s Files On-Demand guidance](https://support.microsoft.com/en-us/onedrive/save-disk-space-with-onedrive-files-on-demand-for-mac) and [Mac pin-state commands](https://learn.microsoft.com/en-gb/sharepoint/files-on-demand-mac).

No finite buffer guarantees seamless transitions when downloads are slower than playback or the network disconnects. The app keeps the previous image/frame visible while waiting, and offers Retry/Skip on failure. Already buffered files can play offline.

## Build and verify

Xcode or Command Line Tools with Swift 5.9+ are required to build; there are no external packages.

```sh
./scripts/check.sh
./scripts/build.sh
open 'dist/OneDrive Slideshow.app'
```

The bundle is signed locally with an ad-hoc signature, intended for this Mac. It is not notarized for public distribution. A release built on Apple Silicon targets Apple Silicon; build on an Intel Mac to obtain an Intel binary.

The automated tests exercise date precedence, recursive discovery, unsupported inputs, personal-link decoding, ambiguous-account rejection, byte budgets, concurrent copy reuse, cache cleanup, source preservation, and photo decoding. See [verification results and untested scenarios](docs/verification.md) for the automated and live playback checks.

The screenshot uses an existing macOS wallpaper as sample media. No private OneDrive photos are included.

Sources are split into folder resolution, scanning/dates, cache planning/copying, media decoding, playback state, and native SwiftUI views under `Sources/OneDriveSlideshow`.
