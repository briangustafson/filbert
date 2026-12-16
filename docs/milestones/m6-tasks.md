# M6 Tasks — Share photos

Design: [m6-design.md](m6-design.md) · Rules: [engineering-guidelines.md](../engineering-guidelines.md)

Each task is roughly one PR. Workflow per task: short plan → approval → implement → tests pass and `flutter analyze` clean → tick the box. Tasks are listed in dependency order; "Depends on" names the tasks that must be merged first.

## Before starting

Nothing to set up. For the exit check (T3): the Instagram app signed in on Brian's own phone, and a project with several photos.

## Tasks

- [x] **T1 — Select mode**
  - `lib/features/share/domain/`: `ShareSelection` (§5) and the file names (§4.2), with `galleryFileName`'s name cleaning moved to a shared helper. Select mode on the project screen (§3): the menu item per platform, the app bar, tick circles with numbers on grid tiles and list rows, taps that tick, swipe-delete and the Delete key off. The action button calls a `PhotoSharer` faked until T2.
  - *Done when:* unit tests for the selection and names; widget tests for select mode per §6.
  - Depends on: —
  - *Result:* Select mode on the project screen: **Share photos…** (Android) or **Save photos to folder…** (Mac) in the ⋮ menu when the project has photos; an app bar with Cancel, "Select photos" / "N selected" and **Share** / **Save…**; Escape leaves select mode first. Grid tiles, the reference tile and list rows tick instead of opening, with a numbered circle and a tint; the reference's menu, swipe-delete and the Delete key are off; a deleted photo drops out. `ShareSelection` and `shareFileNames` in `lib/features/share/domain/`; `galleryFileName`'s cleaning is now `safeFileStem`, shared. Beyond the plan: `SystemPhotoSharer` is real rather than faked (the share sheet through `share_plus`; the folder dialog in the last export folder, else Pictures; ordered names that never overwrite; the folder remembered), and **Share** / **Save…** already renders the photos in order and sends them, with one failure message. After Brian's Mac check: the folder dialog offers New Folder (Ask AI's too), and after saving Finder opens on the folder with the saved photos selected (`filbert/finder` channel). T2 adds progress and the per-photo messages. 20 new tests; 963 pass.

- [x] **T2 — Progress, messages and share names**
  - The progress line while the picked photos render (§2, §4.3; no Cancel, Brian 2026-12-16), the share sheet's files named in order in a fresh folder (§4.1), and the failure messages of §4.4 on both platforms. (Folds in the old T3, "Save to folder on the Mac", whose folder dialog, names and Finder came with T1.)
  - *Done when:* widget tests for the progress line and each failure; checked on the emulator that the share sheet opens with the photos in order; the progress line checked on the Mac by Brian.
  - Depends on: T1
  - *Result:* "Preparing photos… N of M" (or "Preparing photo…") and a bar under the select-mode app bar (`PhotoSendProgress`, `SendProgressBar`); ✕, Share / Save…, Escape and ticking wait while it shows. The share sheet gets copies named `<project> 1.jpg`… in a new `share-<time>` folder in the exports cache. Messages: "Couldn't prepare photo N.", "Couldn't open the share sheet.", "Couldn't save the photos."; select mode stays on after each. Checked on emulator-5554: 2 of 3 photos ticked out of grid order, progress shown, the share sheet showed "Sharing 2 images" in the ticked order (files `2026-12-16 1.jpg`, `2.jpg`), and select mode ended when it closed. Progress line checked on the Mac by Brian. 4 new tests; 967 pass.

- [x] **T3 — M6 flow and wrap-up**
  - M6 flows in `app_flow_test.dart` on Android and macOS (§6); docs updated with what was built (HLD §8.4, §11).
  - *Done when:* all flows pass on the emulator and on macOS; Brian posts a carousel to Instagram from Android and saves a folder on the Mac (exit criteria).
  - Depends on: T2
  - *Result:* The M6 flow (Android and macOS) adds three photos, crops the first with Find canvas, ticks the third then the first, and sends them through the real `SystemPhotoSharer` (share sheet, folder dialog and Finder recorded or answered): `<name> 1.jpg` (1600 × 1200) and `<name> 2.jpg` (909 × 719, cropped), in the ticked order, each at its photo's edited full size; on the Mac Finder is asked to show both. All flows pass on macOS (6) and on the emulator (5, M5 skipped); 967 unit tests pass. Docs: HLD §8.4 and §11 M6 built; m6-design status and §6. Brian's exit check passed (2026-12-16): a carousel posted to Instagram from his phone in tick order, and photos saved to a folder on the Mac in order with their crops.

## Notes and later ideas

- See m6-design §9: padding photos to one Instagram shape, a reference-vs-final image (after M7), long-press to start select mode, viewing aids on shared photos.
