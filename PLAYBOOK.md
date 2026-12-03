# OneDrive Slideshow — private utility

Stage: Prototype & Validate. Scope: the owner’s Mac and existing OneDrive account. Public source hosting, an initial commit, and push are authorized. The app’s personal-use purpose and Microsoft non-affiliation notice are maintained in `README.md`; this is not an App Store launch.

| Role | Status | Deliverable |
|---|---|---|
| Product | Do | Four requested defaults captured in README; macOS confirmed by owner |
| Engineering | Do | Native bundle, recursive scanner, bounded rolling cache, automated and live checks |
| UX | Do | Folder selection, photo/video controls, fullscreen, buffering, error and empty states |
| Marketing | N/A | Public source hosting does not change the app’s personal, non-commercial purpose |
| Sales | N/A | No commercial launch or purchasing flow |

Validation targets: correct chronological order in known fixtures; recursive on/off behavior; mixed photo/video transitions and looping; bounded playback copies; originals preserved; readable native UI; app bundle below 10 MB. These are engineering acceptance targets, not market-demand evidence.

Current evidence and untested scenarios are maintained in `docs/verification.md`. The sample-media screenshot is in `docs/screenshots/playback.png`.

Accepted implementation boundaries: metadata fallbacks for cloud-only items avoid downloading the entire library; OneDrive’s separate provider cache remains under OneDrive/macOS control; no uninterrupted-playback guarantee during insufficient network throughput. These limits are visible in README and the app where relevant. Further commercial lifecycle gates are not claimed complete.
