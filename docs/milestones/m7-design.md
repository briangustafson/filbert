# M7 Detailed Design — Project status

Status: Implemented (2026-12-16); agreed 2026-12-16, To do added 2026-12-16.
Parent docs: [high-level-design.md](../high-level-design.md) · [engineering-guidelines.md](../engineering-guidelines.md) · [m1-design.md](m1-design.md) · [m3-design.md](m3-design.md)

M7 gives each project a status — **To do**, **In progress** or **Completed** — lets the painter pick which photo is the final painting, and on the Projects page show all projects or only those with one status. A new project starts as To do (Brian, 2026-12-16). Brian simplified the HLD's "Notebook" (2026-12-16): no separate final notes (the project's one Notes field serves), and search, labels and a timeline are left for later (§9).

**Exit criteria:** on Android, make a project (To do), set it to In progress from the status chip, then to Completed, and pick its final painting when asked; on the Mac after sync, the project shows under **Completed** with the final painting as its cover. Set a final painting on an in-progress project without completing it, and switch the filter between All, To do, In progress and Completed on both platforms.

---

## 1. Scope

**In scope**

- A project status, To do / In progress / Completed, set by hand from the project screen (§3.1); an optional pick of the final painting when completing (§3.2).
- **Set as final painting** / **Clear final painting** on any photo, whatever the project's status (§3.3).
- The final painting as the project's cover, and a check on a completed project's card (§3.4).
- A filter on the Projects page: **All / To do / In progress / Completed** (§3.5).
- Two new synced project fields, `status` and `finalImageId` (§4).

**Out of scope**

- Separate final notes: the existing Notes field is used throughout (HLD §4.1's `finalNotes` is dropped).
- Search, labels, sorting choices, a timeline view, a separate Notebook screen (§9).
- iOS (M9) and web (M10): nothing here is platform-specific, so they get it with their milestones.

---

## 2. Decisions

### Chosen by Brian (2026-12-16)

| # | Decision | Notes |
|---|---|---|
| 1 | Completion and final painting are separate | A final painting can be set without completing; completing offers to pick one if none is set, and that pick is optional. |
| 2 | No final notes | The project's Notes field (today's `startNotes`) is the one place for notes. |
| 3 | Filter on the Projects page | All, or any one status. |
| 4 | Search, labels and the rest later | Noted in §9. |
| 5 | Three statuses: To do, In progress, Completed | A new project starts as To do; the filter offers each (added after the first draft). |
| 6 | Status changes only by hand | Adding photos never changes it. |

### Proposed and approved by Brian (2026-12-16)

| # | Decision | Notes |
|---|---|---|
| 7 | Schema 5: `status` and `finalImageId` on projects | Synced like the other project fields; the record format goes to version 2 (§4.2). |
| 8 | Status chip next to the size chip | On the project screen, beside the canvas size; tapping it opens a menu of the three statuses (Brian, 2026-12-16). Every status stays fully editable. |
| 9 | Final painting from the photo screen's ⋮ menu | Next to **Set as reference**; the final photo carries a small "Final" badge in the grid and list. |
| 10 | Cover: the final painting first | Then the reference, then the latest photo, as today (m1-design §3.2). |
| 11 | Filter as a switch above the grid | Defaults to All; remembered on this device only (`app_meta`), not synced. Order unchanged (most recently updated first). |
| 12 | Existing projects become In progress | They were made before To do existed; most have photos. Version-1 records read the same way (§4.2). |
| 13 | Hash ignores the format version | So the format bump doesn't make every record look changed; only projects upload once (§4.2). |

### Deviations from the high-level design

- HLD §4.1's `finalNotes` field is not added; §11 M7's "browsable log" is cut down to the filter (Brian, 2026-12-16).
- `status` and `finalImageId` were planned in HLD §4.1 but never added; they arrive here, in schema 5.

---

## 3. UI

### 3.1 Status

- A new project is **To do**.
- The status changes only when the painter changes it (decision 6); adding photos doesn't move a To do project on.
- The project screen shows the status as a chip beside the canvas-size chip, under the name: an icon and the word ("To do", "In progress", "Completed"), tooltip "Status".
- Tapping it opens a menu anchored to the chip with **To do**, **In progress** and **Completed**, the current one checked; picking another changes it. Escape or tapping outside changes nothing.
- Choosing Completed when the project has photos and no live final painting opens the picker (§3.2) first; with no photos it completes at once.
- Everything stays editable in every status: photos, crops, notes, the final painting.
- Each change updates the project (its `updatedAt` moves, so it rises in the list, as any project edit does).

### 3.2 Picking the final painting while completing

- A dialog, "Choose the final painting", with the project's photos as thumbnails (the reference among them), newest first, and two buttons: **Skip** and **Cancel**.
- Tapping a photo sets it as the final painting and marks the project completed, in one write.
- **Skip** marks completed with no final painting. **Cancel** (or Escape, or tapping outside) changes nothing.

### 3.3 Final painting on a photo

- The photo screen's ⋮ menu gets **Set as final painting** on any photo that isn't the final one, and **Clear final painting** on the one that is. The project's status doesn't change.
- Setting another photo replaces the final painting; there's one per project.
- In the photo grid, the list and the reference slot, the final photo shows a small "Final" badge (bottom corner, like the share tick's place but not in select mode).
- Deleting the final photo works like deleting the reference (m1-design §3.3): the pointer stays, so a restore brings it back; while the photo is deleted the project has no final painting, and setting a new one meanwhile wins.

### 3.4 Project cards

- Cover: the final painting if it's set and live, else the reference, else the latest photo (`coverOf`, m1-design §3.2).
- A completed card shows a small check over the cover's top-left corner (placeholder included), read as "Completed" by screen readers; To do and In progress cards have no mark (Brian, 2026-12-16).

### 3.5 Filter on the Projects page

- A `SegmentedButton` above the grid: **All · To do · In progress · Completed**, shown once there's at least one project. On a narrow phone the labels stay one line (scrolling sideways if they must).
- The choice is kept in `app_meta` (`project_filter`), per device, and comes back at launch. Default **All**.
- An empty result reads "No projects to do.", "No projects in progress." or "No completed projects."; **New project** stays available. A new project is To do, so with another status chosen it doesn't appear until the filter is changed — creating a project opens it straight away, so this only shows on return.

---

## 4. Data and sync

### 4.1 Schema 5

| Table | Column | Type | Notes |
|---|---|---|---|
| `projects` | `status` | TEXT enum `ProjectStatus { todo, inProgress, completed }` | New projects `todo`; the migration fills `inProgress` |
| `projects` | `final_image_id` | TEXT, nullable | Same rules as `reference_image_id` (§3.3); declared, not enforced (m1-design §4) |

Migration `from4To5` adds the two columns; existing projects are in progress with no final painting.

### 4.2 Record format

- Project records gain `status` (`"todo"` / `"inProgress"` / `"completed"`) and `finalImageId` (string or null) in `RecordCodec.fieldsOf`. A status this app doesn't know reads as In progress.
- The record format goes from version 1 to 2. A version-1 project record is migrated on read (`status: "inProgress"`, `finalImageId: null`); image, view-prefs and prompt records are unchanged by the migration.
- Why bump rather than rely on "readers ignore unknown fields" (m3-design §5): an older app would ignore the new fields and, on its next edit of the project, push the record back without them, losing the status and final painting. With the bump, an older app holds version-2 records and asks to be updated ("Update Filbert to sync everything."), as m3-design §5 planned. Both of Brian's devices get M7 together, so this only matters if one lags.
- The hash (m3-design §6.3) is computed with `schemaVersion` fixed at 1, so the bump alone doesn't change any record's hash: images, view prefs and prompts aren't uploaded again, and only projects (which did gain fields) upload once (proposal 13).
- The engine still reads no project fields beyond those it reads today.

### 4.3 Conflicts

- The conflict card (m3-design §7.2) compares **Status** ("To do" / "In progress" / "Completed") as a text field, like Name and Notes.
- A different final painting is shown the way a different reference is: both photos' thumbnails, labelled "Final painting".
- Versions that differ only in these fields are real conflicts (they're shown on the card), so the look-alike rule (m3-design §6.4) doesn't hide them.

---

## 5. Services and providers

- `ProjectStatus { todo, inProgress, completed }` and two `Project` fields (`status`, `finalImageId`) in `lib/features/projects/domain/project.dart`.
- `ProjectRepository.setStatus(projectId, status, {String? finalImageId})`: one write; with `finalImageId`, also sets the final painting (§3.2).
- `ImageRepository.setAsFinal(projectId, String? imageId)`: like `setAsReference` (checks the image belongs to the project; null clears).
- `coverOf(images, referenceImageId, {finalImageId})` puts the final painting first.
- `ProjectFilter` enum in `AppSettings` (`projectFilter`, `SettingsStore.setProjectFilter`), stored as its name in `app_meta.project_filter`, like the photos grid/list choice; unknown or missing reads as All. The Projects list filters the watched projects in memory (the list is small; no new query).
- New UI in `lib/features/projects/ui/`: `status_chip.dart` (§3.1), `final_painting_picker.dart` (§3.2) and the filter switch; the badge in `lib/features/photos/ui/`.

---

## 6. Testing

- **Unit:** the migration 4 → 5 (drift's generated schema tests); the record codec round trip for version 2 and the 1 → 2 migration; `coverOf` with a final painting (live, deleted, also the reference); `setStatus` and `setAsFinal` (wrong project, clearing, restore after delete); the filter's persistence.
- **Widget:** the status chip and its menu, the current status checked; the picker's three outcomes; no picker when a final painting is set or there are no photos; the viewer's set/clear items; the badge; the completed card's check and cover; the filter's four views and empty messages; the conflict card's Status and Final painting.
- **Integration (`app_flow_test.dart`, both platforms):** one M7 flow with two devices sharing the fake Drive, as in M3. On the first: a new project reads To do; with two photos, In progress from the status chip; the older photo set as the final painting from the photo screen (still In progress, "Final" badge shown); a second project with one photo set to Completed, its photo picked in "Choose the final painting". On the Projects page: All / To do (empty, "No projects to do.") / In progress / Completed each show the right cards, only the completed card has the check, and each cover is its final painting. After sync the second device has both statuses and final paintings, its filter still All (not synced), and the same filter views, check and covers.
- **Sync:** a completed project with a final painting syncs to the other device with both fields (in the M7 flow above, with the fake Drive); checked between the emulator and the Mac at the exit check.

---

## 7. Packages

None new.

---

## 8. Platforms

Android and macOS, same UI. The status chip and size chip sit on one line, wrapping on a narrow phone if they must. The filter switch fits the phone's width with short labels; on the Mac the switch and menus follow the existing desktop layout. iOS and web come with M9 and M10.

---

## 9. Open items and later ideas

- Search by name and notes; labels or tags; sorting choices (Brian, 2026-12-16: later).
- A timeline view of a project's photos by date, and a separate Notebook screen (HLD §11 M7 as first written).
- Showing the final painting first in the photo screen's order (today the reference comes first).
- A reference-vs-final composite to share (m6-design §9), now that a final painting exists.
- Ask AI's "what next time" prompt choosing the final painting automatically.
