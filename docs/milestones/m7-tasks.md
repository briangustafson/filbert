# M7 Tasks — Project status

Design: [m7-design.md](m7-design.md) · Rules: [engineering-guidelines.md](../engineering-guidelines.md)

Each task is roughly one PR. Workflow per task: short plan → approval → implement → tests pass and `flutter analyze` clean → tick the box. Tasks are listed in dependency order; "Depends on" names the tasks that must be merged first.

## Before starting

Nothing to set up. For the exit check (T4): sync signed in on the emulator (or Brian's phone) and the Mac, and a project with several photos.

## Tasks

- [x] **T1 — Schema 5 and sync**
  - `status` and `finalImageId` on projects (§4.1): the columns, migration 4 → 5 with `make-migrations`, the `Project` fields, `ProjectRepository.setStatus`, `ImageRepository.setAsFinal`, and `coverOf` with the final painting first (§3.4, §5). The record format version 2 with the 1 → 2 migration and the hash fixed at version 1 (§4.2), and the conflict card's Status and Final painting (§4.3).
  - *Done when:* unit tests for the migration, the codec, the repositories and the cover; widget test for the conflict card; existing sync tests pass.
  - Depends on: —
  - *Result:* `ProjectStatus { todo, inProgress, completed }` (`lib/core/projects/`, with labels and `fromWire`, unknown → In progress) and `Project.status` / `finalImageId`. Schema 5 adds `projects.status` (column default `inProgress`, so existing projects become In progress; `create` writes `todo`) and `final_image_id`. `ProjectRepository.setStatus(id, status, {finalImageId})` in one write, checking the photo is a live one of the project; `ImageRepository.setAsFinal`, sharing its check with `setAsReference`; covers put a live final painting first. Record format 2 (`RecordCodec.current`) with `standardMigrations` 1 → 2 for projects; both hashes use `schemaVersion` 1 (`hashedVersion`), so updating uploads only projects (m3-design §5 noted). The conflict card compares Status and shows both final paintings. Sync scenarios: status and final painting reach the other device; a new format alone pushes nothing (fails without the pin). 20 new app tests, 987 pass; sync_engine 64 pass.

- [x] **T2 — Final painting and status chip**
  - **Set as final painting** / **Clear final painting** in the photo screen's ⋮ menu (§3.3), the "Final" badge in the grid, list and reference slot, the status chip beside the size chip with its To do / In progress / Completed menu, and the picker when choosing Completed (§3.1, §3.2).
  - *Done when:* widget tests per §6; checked on the emulator.
  - Depends on: T1
  - *Result:* `StatusChip` beside the size chip (the two wrap together): icon and label, tooltip "Status", a `MenuAnchor` with To do / In progress / Completed and a check on the current one. Choosing Completed with photos and no live final painting opens "Choose the final painting" (`showFinalPaintingPicker`: thumbnails newest first, the reference included; a tap completes with that photo in one `setStatus` write, **Skip** completes without, **Cancel** / Escape / outside changes nothing). The photo screen's ⋮ menu has **Set as final painting**, or **Clear final painting** on the final one. A "Final" badge in the bottom-start corner of the final photo's grid tile and reference tile (select mode too), and after the date in the list (its row's label ends ", final painting"). Checked on emulator-5554: a new project shows "To do" beside "No size"; adding three photos left it To do; the menu showed the three statuses with To do ticked; Completed opened the picker with the three photos, and picking one set Completed and badged it; Set as final painting on another photo in the viewer moved the badge. 13 new tests; 1000 pass.

- [x] **T3 — Project cards and the filter**
  - The check on a completed card (§3.4) and the **All · To do · In progress · Completed** switch, remembered in `app_meta.project_filter`, with its empty messages (§3.5).
  - *Done when:* widget tests per §6; checked on the emulator and the Mac.
  - Depends on: T1
  - *Result:* Brian changed the card marks: only a completed card is marked, with a check in a circle at the cover's top-left (placeholder too; read as "Completed"); To do and In progress cards have none. `ProjectFilter` (All / To do / In progress / Completed) joined `AppSettings` with `SettingsStore.setProjectFilter`, stored by name in `app_meta.project_filter`; unknown or missing reads as All. The Projects page shows a `SegmentedButton` above the grid once there's a project (labels only, scrolls sideways if narrow), filters the watched list in memory, and shows "No projects to do." / "No projects in progress." / "No completed projects." with New project still there. Checked on emulator-5554: the four labels fit on one line; the completed project's card showed its check; To do showed its empty message; Completed was still chosen after a force-stop and relaunch. The macOS debug build runs, but I couldn't take screenshots of it (computer use lacks macOS permissions), so the Mac look is Brian's to confirm. 8 new tests; 1008 pass.

- [x] **T4 — M7 flow and wrap-up**
  - M7 flows in `app_flow_test.dart` on Android and macOS (§6); docs updated with what was built (HLD §4.1, §11).
  - *Done when:* all flows pass on the emulator and on macOS; Brian's exit check (m7-design, exit criteria), including a completed project syncing from Android to the Mac.
  - Depends on: T2, T3
  - *Result:* The M7 flow (Android and macOS) runs two devices on the fake Drive. On the first: a new project reads To do; with two photos it's set In progress from the status chip; the older photo is set as the final painting from the photo screen (status unchanged, "Final" badge shown); a second project is completed, its photo picked in the dialog. On the Projects page each filter shows the right cards (To do empty with its message), only the completed card has the check, and each cover is the final painting. After sync the second device has both statuses and final paintings, its own filter still All, and the same views. All flows pass on macOS (7) and on the emulator (6, M5 skipped). Docs: HLD §11 M7 built; m7-design status and §6. Brian's exit check passed (2026-12-17): a project taken from To do to In progress to Completed on Android, its final painting picked, showed under Completed on the Mac after sync with that painting as its cover; the filter worked on both.

## Notes and later ideas

- See m7-design §9: search, labels, sorting, a timeline view, a Notebook screen, the final painting first in the photo screen, a reference-vs-final composite, Ask AI using the final painting.
