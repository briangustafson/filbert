# M6 Tasks — Share photos

Design: [m6-design.md](m6-design.md) · Rules: [engineering-guidelines.md](../engineering-guidelines.md)

Each task is roughly one PR. Workflow per task: short plan → approval → implement → tests pass and `flutter analyze` clean → tick the box. Tasks are listed in dependency order; "Depends on" names the tasks that must be merged first.

## Before starting

Nothing to set up. For the exit check (T4): the Instagram app signed in on Brian's own phone, and a project with several photos.

## Tasks

- [x] **T1 — Select mode**
  - `lib/features/share/domain/`: `ShareSelection` (§5) and the file names (§4.2), with `galleryFileName`'s name cleaning moved to a shared helper. Select mode on the project screen (§3): the menu item per platform, the app bar, tick circles with numbers on grid tiles and list rows, taps that tick, swipe-delete and the Delete key off. The action button calls a `PhotoSharer` faked until T2.
  - *Done when:* unit tests for the selection and names; widget tests for select mode per §6.
  - Depends on: —
  - *Result:* Select mode on the project screen: **Share photos…** (Android) or **Save photos to folder…** (Mac) in the ⋮ menu when the project has photos; an app bar with Cancel, "Select photos" / "N selected" and **Share** / **Save…**; Escape leaves select mode first. Grid tiles, the reference tile and list rows tick instead of opening, with a numbered circle and a tint; the reference's menu, swipe-delete and the Delete key are off; a deleted photo drops out. `ShareSelection` and `shareFileNames` in `lib/features/share/domain/`; `galleryFileName`'s cleaning is now `safeFileStem`, shared. Beyond the plan: `SystemPhotoSharer` is real rather than faked (the share sheet through `share_plus`; the folder dialog in the last export folder, else Pictures; ordered names that never overwrite; the folder remembered), and **Share** / **Save…** already renders the photos in order and sends them, with one failure message. After Brian's Mac check: the folder dialog offers New Folder (Ask AI's too), and after saving Finder opens on the folder with the saved photos selected (`filbert/finder` channel). T2 adds progress, Cancel and the per-photo messages. 20 new tests; 963 pass.

- [ ] **T2 — Share on Android**
  - Progress and Cancel while the picked photos render (§4.3), the share sheet's files named in order in a fresh folder (§4.1), and the failure messages of §4.4. (`PhotoSharer`, the share sheet call and rendering in order came with T1.)
  - *Done when:* widget tests for progress, Cancel and failures; checked on the emulator that the share sheet opens with the photos in order.
  - Depends on: T1

- [ ] **T3 — Save to folder on the Mac**
  - The Mac's side of T2's progress and messages; a write failure keeps the files already written and select mode on (§4.4). (The folder dialog, remembered folder and ordered names came with T1.)
  - *Done when:* tests for a failed write; checked on the Mac by Brian.
  - Depends on: T2

- [ ] **T4 — M6 flow and wrap-up**
  - M6 flows in `app_flow_test.dart` on Android and macOS (§6); docs updated with what was built (HLD §8.4, §11).
  - *Done when:* all flows pass on the emulator and on macOS; Brian posts a carousel to Instagram from Android and saves a folder on the Mac (exit criteria).
  - Depends on: T3

## Notes and later ideas

- See m6-design §9: padding photos to one Instagram shape, a reference-vs-final image (after M7), long-press to start select mode, viewing aids on shared photos.
