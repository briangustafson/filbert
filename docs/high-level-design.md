# Filbert Studio — High-Level Design

Status: Draft v1 (2026-11-12)
Source requirements: [paint-app-product-description.md](paint-app-product-description.md)
Rules for implementation: [engineering-guidelines.md](engineering-guidelines.md)

This document captures the architecture, technology choices, integration approach, and milestone plan for Filbert Studio ("Filbert" for short). Each milestone will get its own detailed design and implementation plan; those documents may refine anything here, but should call out deviations explicitly.

---

## 1. Goals and non-goals

**Goals**

- Help oil painters through prep, in-progress, and completion stages with simple, focused photo tools.
- Every feature is optional and usable on its own (e.g. someone who only wants auto-crop or print prep should find that path immediately).
- Run on Android first, then macOS, iOS, and web, from one codebase.
- Let a user move between devices mid-project, with data synced through storage the user already owns.
- Integrate with other apps (camera, Google Photos, AI assistants, Instagram, printers) without Filbert operating any server.

**Non-goals**

- No Filbert backend, accounts, or hosted service. ("App only, not a service.")
- No in-app LLM calls in the first release (hand-off only — see §8.3). The design keeps the door open for bring-your-own-API-key later.
- No general-purpose photo editor (exposure, retouching, layers). Edits are limited to what painters need: crop/perspective/rotate and viewing aids.
- No multi-user collaboration; sync is between one user's own devices.

---

## 2. Decision summary

| Area | Decision |
|---|---|
| App framework | **Flutter** (Dart), single codebase for Android, macOS, iOS, web |
| State management / DI | **Riverpod** (with `riverpod_generator`) |
| Local metadata store | **SQLite via Drift**; image files on disk (OPFS on web) |
| Edit model | Non-destructive: originals immutable, edits stored as parameters, rendered on demand |
| Identity | **UUIDv7** for every record (projects, images, prompts); names are plain mutable fields |
| Sync | User's **Google Drive `appDataFolder`**; per-record JSON + immutable image blobs; incremental via Drive Changes API |
| Conflicts | Images merged as a union; deletions as tombstones; same-record conflicts prompt the user, preselecting the newest |
| Sign-in | Google Sign-In, requested only when the user enables sync or Google Photos import |
| Google Photos | **Google Photos Picker API** (the Library API no longer allows reading a user's library) |
| Auto-crop | **OpenCV** (FFI via `dartcv4`, the pure-Dart core of `opencv_dart`; OpenCV.js on web) + own corner-adjust UI + perspective correction |
| Live viewing aids | GPU: Flutter color filters / fragment shaders |
| Export rendering | `image` package + OpenCV, full resolution, to temp JPEG/PNG/PDF |
| Ask AI | **Hand-off** via share sheet (+ clipboard/URL fallback), behind an `AiProvider` interface for a future API-key mode |
| Share photos | Several photos at once: share sheet on mobile; save to a folder on macOS (m6-design) |
| Print | `printing` + `pdf` packages: true-size PDF with tiling, overlap, alignment marks, scale-check ruler |
| CI | GitHub Actions: analyze, unit, widget, and golden tests |

---

## 3. Architecture

### 3.1 Layers

```
┌──────────────────────────────────────────────────────────────────┐
│ UI (Flutter widgets)                                             │
│  Project list · Project screen · Photo screen · Crop · Compare   │
│  Ask AI · Print setup · Share · Notebook · Settings · Conflicts  │
├──────────────────────────────────────────────────────────────────┤
│ State (Riverpod providers / notifiers)                           │
│  watch DB streams, expose AsyncValue to UI, hold view state      │
├──────────────────────────────────────────────────────────────────┤
│ Domain services (pure Dart, interface-first, fakeable in tests)  │
│  ProjectRepository · ImageRepository · RenderService             │
│  CanvasDetector · SyncEngine · AiProvider · ShareService         │
│  PrintService · PhotoSource                                      │
├──────────────────────────────────────────────────────────────────┤
│ Infrastructure                                                   │
│  Drift/SQLite · FileStore · Google Drive client · Photos Picker  │
│  OpenCV (FFI / JS) · camera · share_plus · printing · platform   │
│  channels (Android intents, macOS/iOS share sheet)               │
└──────────────────────────────────────────────────────────────────┘
```

Rules:

- UI talks only to providers; providers talk only to domain services; only infrastructure touches plugins, files, or the network.
- Every domain service is an interface delivered by a Riverpod provider, so tests and future alternatives (e.g. an API-key `AiProvider`, a Dropbox `SyncBackend`) swap in by overriding one provider.
- The DB is the single source of truth for the UI. Sync writes to the DB; Drift's reactive queries push changes to the screen automatically.

### 3.2 Code layout (proposed)

```
lib/
  app/              routing (go_router), theme, app shell
  core/
    db/             Drift schema, DAOs, migrations
    files/          FileStore (originals, renders cache, thumbnails)
    ids/            UUIDv7 generation
    imaging/        edit model, RenderService, shaders
  features/
    projects/  photo_viewer/  crop/  autocrop/  view_aids/  compare/
    ai/  print/  share/  notebook/  sync/  settings/
packages/
  sync_engine/      pure-Dart sync logic (no Flutter dependency; created in M3)
  canvas_detect/    detector interface + OpenCV implementations
```

The sync engine and canvas detector are separate packages so they can be tested heavily in isolation.

### 3.3 Key packages (to be validated per milestone)

`flutter_riverpod`, `riverpod_generator`, `drift`, `drift_flutter`, `go_router`, `camera` / `image_picker`, `file_picker`, `desktop_drop` (macOS), `google_sign_in`, `googleapis` (Drive v3), `http` (Photos Picker REST), `share_plus`, `gal` (save to gallery on iOS; Android saves to DCIM/Camera through MediaStore, m2-design §5.5), `printing`, `pdf`, `dartcv4`, `image`, `path_provider`, `workmanager` (Android background sync), `uuid`.

---

## 4. Data model

All records carry `id` (UUIDv7), `createdAt`, `updatedAt`, `updatedByDeviceId`, and `deletedAt` (tombstone; null when live). Local-only sync bookkeeping (last-synced remote revision and record hash, from which local changes are detected; no dirty flag) lives in separate local tables that are never uploaded. See [milestones/m3-design.md](milestones/m3-design.md) §4.

### 4.1 Entities

**Project**

| Field | Notes |
|---|---|
| `name` | Mutable display name |
| `nameIsDefault` | True while the name is the auto-generated date name (used for duplicate-name handling, §6.6) |
| `sizeSpec` | Either an aspect ratio (`w:h`) or a physical size (`w`, `h`, `unit` = in/cm) |
| `startNotes` | Notes (goals, focus, style, and after finishing); optionally included in AI prompts. No separate final notes (M7, Brian 2026-12-16) |
| `status` | `todo` / `inProgress` / `completed` (M7, schema 5); new projects start as `todo` |
| `referenceImageId` | Optional. The only record of which image is the reference (images carry no role field, so there's one source of truth after sync) |
| `finalImageId` | Optional (M7, schema 5); the final painting, same approach as `referenceImageId`. See [milestones/m7-design.md](milestones/m7-design.md) §4 |

**ViewPrefs** (M2) — per-project viewing-aid settings (grid, value bands, color count, compare photo and opacity) as their own record keyed by project, so changing them neither reorders the project list nor conflicts with project edits during sync. See [milestones/m2-design.md](milestones/m2-design.md) §4.1.

**Image** (metadata; the pixels live in a blob)

| Field | Notes |
|---|---|
| `projectId` | Owning project |
| `blobId` | Points at the immutable original file |
| `width`, `height`, `capturedAt`, `source` | Source = camera / device / googlePhotos / derived |
| `edits` | Current edit state (§5.1) |
| `derivedFrom` | For "Save as new image" copies: source image id + edit snapshot |

**Prompt** (M4) — user's custom AI prompts (built-in prompts ship as app assets).

**Device** (local) — this device's id and display name, used to label conflict choices.

### 4.2 Why images are separate records

Images are stored as their own records (not a list inside the project record) so that adding photos on two devices never conflicts: each new photo is a brand-new record and the sync result is simply the union. Only edits to the *same* image or the *same* project fields can conflict.

---

## 5. Image pipeline

### 5.1 Non-destructive edits

- Originals are written once and never modified.
- An image's `edits` field holds parameters:
  - `crop`: four corner points in normalized original coordinates, plus an optional output aspect ratio. One quad covers rectangular crops, straightened (fine-rotated) crops, and perspective-corrected auto-crops.
  - `quarterTurns`: 90° rotations applied to the output.
- **Undo**: each change pushes the previous edit state onto a per-image history (capped at 50 entries), stored locally and **never synced**. **Revert to original** is always available because the original is retained. The current edit state always syncs.

See [milestones/m1-design.md](milestones/m1-design.md) §4.2 for the exact format.

### 5.2 Permanent edits vs. viewing aids

| Kind | Examples | Stored where | Applied when |
|---|---|---|---|
| Permanent edits | crop, perspective, rotation | `Image.edits` | Always (display + export) |
| Viewing aids | grayscale, limited colors/values, gridlines, compare overlay | `ViewPrefs` (settings, and which aids are on) | On screen when toggled; on export only if selected |

Viewing aids render live on the GPU (a fragment shader over the cropped image; grayscale is computed as perceived lightness, not a color matrix), so toggling and adjusting is instant even on large photos. Display uses a downsampled decode sized to the screen; thumbnails are cached.

"Limited values" are equal steps of perceived lightness (CIELAB L\*); "limited colors" is a k-means palette in CIELAB. See [milestones/m2-design.md](milestones/m2-design.md) §5.

### 5.3 Rendering for export

Anything leaving the app (share, print, AI, save to gallery, "Save as new image") goes through one `RenderService`:

```
original blob + edits + selected viewing aids ──▶ full-res render ──▶ temp JPEG/PNG (or PDF) ──▶ destination
```

- Each destination screen shows an **Include** checklist (grid, grayscale, limited colors) preset with sensible defaults: Print = what's on screen, like Export (m5-design §3.4); AI = no aids (m4-design). Share photos has no checklist: no aids (m6-design).
- Renders are cached locally per (image, edits, aids) key, so repeated exports are instant. Renders are **never synced**; each device renders for itself, which keeps Drive usage small.
- **Save as new image** persists a render as a new `derived` image record with its own blob, which then syncs like any photo.

### 5.4 Auto-crop

- `CanvasDetector` interface → OpenCV implementation (FFI on Android/macOS/iOS via `dartcv4`; OpenCV.js on web).
- Pipeline (initial): downscale → blur → edge detection + contour/line finding → choose the best convex quadrilateral (scored by area, rectangularity, and match to the project's aspect ratio when known) → return four corners plus a confidence score.
- UI: show detected corners as draggable handles with a magnifier loupe; user confirms; result is stored as the `crop` quad. Perspective correction happens at render time.
- Works on any image in a project (new camera shots or imported photos), not just at capture time.
- Quality is tracked with a test set of real painting photos (easel, wall, angled shots, busy studios) and expected corners; accuracy is reported in CI. If OpenCV heuristics prove insufficient, a small ML model can be added later behind the same interface.

---

## 6. Sync between devices

### 6.1 Approach

- Storage: the user's own Google Drive, in the hidden **`appDataFolder`** (scope `drive.appdata`). It doesn't clutter their Drive, costs Filbert nothing, and counts against the user's own quota.
- Sync is opt-in. With sync off, the app is fully functional offline with no sign-in.
- The local SQLite DB is always the source of truth for the UI; sync is a background process reconciling it with Drive.

### 6.2 Remote layout (logical)

```
appDataFolder/                  flat: no folders (M3)
  manifest.json                 schemaVersion, created-by app version
  project-<uuid>.json           project record
  image-<uuid>.json             image metadata record (incl. edits)
  viewprefs-<uuid>.json         viewing-aid settings (M2)
  blob-<blob-uuid>.<ext>        original image files (immutable)
  thumb-<blob-uuid>.jpg         512 px thumbnail of the unedited original
  prompt-<uuid>.json            custom AI prompts (M4)
```

Every JSON record includes `schemaVersion` so devices running different app versions can read each other's data (older apps ignore unknown fields; breaking changes bump the version and newer apps migrate on read). Files are flat, with `appProperties` `{kind, id}`: two offline devices creating the same folder would make duplicate folders (M3 decision; [milestones/m3-design.md](milestones/m3-design.md) §6.2).

### 6.3 Export/import

Records are converted by the sync engine's own codec (stable camelCase JSON, not Drift's generated `toJson()`, so a Dart rename can't change the format). The same code powers **Export project** and **Import project** (a `.zip` of JSON + originals; imports always as a new copy), giving users a readable, restorable backup independent of sync (M8; the record format is [milestones/m3-design.md](milestones/m3-design.md) §5).

### 6.4 Sync algorithm (outline)

1. **Trigger**: app open, app resume, after local changes (debounced), app going to the background, and a manual **Sync now**. Periodic background sync (Android `WorkManager`; best-effort on iOS) was dropped from M3 (m3-design §6.6) and may come later.
2. **Push**: for each locally changed record — upload any new blobs **first**, then the record JSON (so a record never references a missing blob). Use the remote revision we last saw as a precondition; if the remote changed since, treat as a potential conflict instead of overwriting.
3. **Pull**: fetch remote changes since the stored page token using the **Drive Changes API** (`spaces=appDataFolder`). Apply each changed record to the DB in a transaction. Blobs download lazily (thumbnail first; originals on open or eagerly on Wi-Fi, per a setting).
4. **Reconcile**:
   - Remote record we don't have → insert.
   - Changed remotely, not locally → overwrite local.
   - Changed locally, not remotely → keep local (pushed in step 2).
   - Changed on both → **conflict** (§6.5).
5. Store the new page token.

### 6.5 Conflict handling

- **New images on both devices**: no conflict; the union is kept.
- **Same record edited on both** (e.g. project renamed on both, notes edited on both, same image re-cropped on both): the user is shown both versions with device name and time, and the **most recently updated one is preselected**. Conflicts are resolved per record, and pending conflicts are surfaced unobtrusively (badge) rather than blocking work.
- **Deleted on one, edited on the other**: also prompted; the more recent action is preselected.
- **Deletions** are tombstones (`deletedAt`) so deleted items don't reappear from another device. Blobs of tombstoned images are purged from Drive after a grace period.
- "Most recent" uses device clocks; since it is only a suggestion to the user, modest clock skew is acceptable.

### 6.6 Duplicate project names

Two devices offline can each create a project with the default name (e.g. "2026-11-12"). They have different UUIDs, so both survive sync. Then:

- If **both** names are still auto-generated defaults (`nameIsDefault`), the newer one is renumbered ("2026-11-12 (2)") — the same rule used on a single device.
- If the user typed either name, nothing is renamed; the list distinguishes them by thumbnail and date.

A **Merge projects** action (move images from one project into another) is a possible future addition, not scheduled.

### 6.7 Authentication

- Google Sign-In, asking only for the scopes needed: `drive.appdata` when sync is enabled, the Photos Picker scope when Google Photos import is first used on a platform that needs it (incremental authorization).
- Tokens are stored by the platform sign-in SDK / secure storage, never in the DB or synced data.
- Before public release, the Google Cloud OAuth consent screen needs verification for the requested scopes; `drive.appdata` is non-sensitive (basic brand verification only; confirmed in M3 T7), and the Photos Picker scope needs Google's OAuth verification review (m3-design §6.7).

---

## 7. Platforms

| Concern | Android (M1) | macOS (M3) | iOS (M9) | Web (M10) |
|---|---|---|---|---|
| Camera | `camera` / `image_picker` | Import from files / Photos picker (no camera flow) | `camera` / `image_picker` | File input with `capture` |
| Device photos | System photo picker (also lists Google Photos) | File picker + drag-and-drop | PHPicker | File picker |
| Local DB | Drift (native SQLite) | Drift (native) | Drift (native) | Drift (SQLite WASM + OPFS) |
| Image files | App documents dir | App container | App documents dir | OPFS |
| Auto-crop | OpenCV FFI | OpenCV FFI | OpenCV FFI | OpenCV.js |
| Background sync | While running (WorkManager later, m3-design §6.6) | While running | BGTaskScheduler (best-effort) | While open |
| Share | Android intents | NSSharingServicePicker | UIActivityViewController | Web Share API (where supported) + download fallback |
| Print | Android print framework | macOS print dialog | AirPrint | Browser print |
| Distribution | Google Play | Mac App Store or notarized DMG (TBD) | App Store | Static hosting (TBD) |

Desktop layouts (macOS, web on large screens) use the extra space — e.g. side panel for tools, keyboard shortcuts — but share the same feature code.

Web is still "app only": it is served as static files with no backend. Hosting choice (e.g. GitHub Pages) and the OAuth web client origin are M10 decisions.

---

## 8. Integrations with other apps

### 8.1 Photo sources

- **Device / camera**: platform pickers and camera plugin (table above). Imported photos are copied into Filbert's file store so the project doesn't depend on the original staying in the gallery.
- **Google Photos (M3, macOS)**: on Android the system photo picker already lists Google Photos and downloads what's picked, so the API is only used where there is no such picker (macOS in M3). Via the **Photos Picker API**. Since March 2025, third-party apps can no longer browse a user's library through the Library API; the Picker is the supported path. Flow: create a picker session → open the session's `pickerUri` (in a browser / custom tab) → poll the session until the user finishes → list the picked media items → download each at full resolution using the auth token → copy into the project.

### 8.2 Sharing out (general)

`ShareService` wraps per-platform sharing of one or more rendered files plus optional text. It always prepares files via `RenderService` (§5.3), so sharing never mutates originals.

### 8.3 Ask AI (M4) — hand-off mode

1. User picks a built-in prompt or writes their own; optionally includes the reference photo, the project notes and its size. (No viewing aids: the photos go as they are, with their crop; m4-design §1.)
2. Filbert renders the image(s) and composes the prompt text.
3. Hand-off:
   - **Android / iOS**: share sheet with images + text, so the user picks the Claude or ChatGPT app (or any other). The prompt is also copied, since some apps drop the text (the Claude Android app does).
   - **macOS**: **Share…** opens the share menu (the Claude Mac app isn't in it); **Open Claude** copies the photos and opens `claude.ai/new` with the prompt filled in, so one paste attaches them; **Open ChatGPT** saves the photos to a folder the user picks, copies the prompt and opens `chatgpt.com`, whose link would send before the photos are added (m4-design §5.3).
   - **Web** (M10): Web Share where available, else as on the Mac.
4. Answers stay in the AI app. A **Paste AI response** action was planned here; it was dropped from M4 (m4-design §1) and is a later idea.

**Future API-key mode**: `AiProvider` is an interface with a `HandoffAiProvider` implementation now. A later `ApiKeyAiProvider` (user-supplied Claude/OpenAI key stored in secure storage, called directly from the device — still no Filbert server) would return responses in-app and save them to the notebook. The prompt-building and image-selection code is shared by both.

### 8.4 Share photos (M6)

Changed 2026-12-16 from an Instagram-only share to a general one (m6-design §2).

- The user ticks several of a project's photos on the project screen, in the order they'll be sent. Each goes as its edited view at full resolution, with no viewing aids and no text.
- **Android / iOS**: the system share sheet, so any app can take them: Instagram (Feed, Story, Messages; several photos make a carousel), Facebook, email…
- **macOS**: **Save photos to folder…**, named in order, for posting on instagram.com or facebook.com or attaching to email.
- **Web** (M10): to decide then.
- Detailed design: [m6-design.md](milestones/m6-design.md). Built 2026-12-16.

### 8.5 Printing (M5)

- **macOS only** in M5 (m5-design); the web gets it with M10; Android and iOS possibly later, low priority.
- **Print setup** is its own screen, opened with Print… (⌘P) from a photo: options on the left, every page previewed on the right as it will print.
- Output is a PDF built with the `pdf` package: **Print…** hands it to the Mac's print dialog (`printing`); **Save PDF…** saves it for a print shop. The picture is the full-size render, embedded once.
- Modes: **true size** (the project's physical size; a photo within 0.2% of the canvas's shape prints at exactly that size), **custom size**, or **fit to page**. **Leave out edges** (true and custom size): an amount for each side that isn't printed, keeping the rest in place.
- **Tiling** when the print is larger than the paper: paper size (Letter, Legal, Tabloid, A4, A3, shown in inches), orientation, margins and overlap, remembered on the Mac. Each page gets a label (A1, B2, …), ticks where its neighbours' pictures begin and arrows naming them; an optional overview page shows the layout and how to assemble it.
- A **scale-check ruler** (2 in / 5 cm) is printed on each page whose margin has room for it, and on the overview; the screen reminds users to print at 100%.
- Viewing aids that are on (grid, Gray, Values, Colors, Compare) can be included via the Include checklist, as for Export; a spacing grid in physical units matches the canvas.

---

## 9. Privacy and security

- No Filbert servers; no analytics in v1 (any future crash reporting would be opt-in).
- User data lives only on their devices and in their own Drive `appDataFolder`.
- OAuth tokens and any future API keys live in platform secure storage only.
- Minimal, incremental Google scopes, requested at the moment the related feature is first used.

---

## 10. Testing strategy

- **Unit tests**: repositories, edit model, render parameter math, prompt building, print tiling math.
- **Sync engine**: pure-Dart tests against a fake Drive backend covering offline edits on multiple simulated devices, conflicts, tombstones, interrupted uploads, schema-version mismatches, and duplicate default names.
- **Golden tests**: rendered output of crop/perspective, grayscale, limited colors, grid, and print pages.
- **Auto-crop evaluation**: a curated photo set with expected corners; CI reports detection accuracy so regressions are visible.
- **Widget / integration tests**: key flows on an Android emulator (create project → add photo → auto-crop → undo).
- **CI**: GitHub Actions running `flutter analyze` and the test suites on each push; platform builds added as each platform lands.

---

## 11. Milestones

Each milestone ends with a usable, shippable app on its platforms. Detailed design and implementation docs will be written per milestone.

### M1 — Core projects, photos, and cropping (Android)

- App skeleton: Flutter project, Riverpod, Drift, routing, theme, CI.
- Sync-ready data model from day one: UUIDv7 ids, timestamps, tombstones, `schemaVersion`, device id (sync itself comes in M3).
- Project list; create, rename, and delete projects.
- Project setup: name (date default with numbering), size or aspect ratio (common presets + custom), notes.
- Select a reference photo (device or camera, or none); add more photos to a project; delete photos.
- Full-screen photo screen with minimal UI and a menu.
- Manual crop/rotate: defaults to the project's aspect ratio; common ratios and freeform.
- Auto-crop: OpenCV canvas detection, corner adjustment, perspective correction.
- Non-destructive edits: originals retained, undo, revert to original.

**Exit criteria**: a user can run a full project on an Android phone — create, add reference and progress photos, auto-crop them — and all edits are undoable.

### M2 — Viewing aids and compare (Android)

- Gridlines (by count or physical spacing tied to canvas size; color/width).
- Grayscale view.
- Limited values / limited colors.
- Compare: overlay any two project photos with adjustable transparency.
- `RenderService` export pipeline; **Save as new image**; save render to device gallery.

**Exit criteria**: a painter can check values and compare progress to the reference at the easel, and export what they see.

### M3 — macOS and sync

- macOS app: desktop layout, file picker and drag-and-drop import, keyboard shortcuts.
- Google Sign-In (incremental scopes); settings to enable/disable sync.
- Sync engine over Drive `appDataFolder`: push/pull, Changes API, eager blob downloads, thumbnails first (m3-design §2); sync while the app is in use (background sync on Android dropped, m3-design §6.6).
- Conflict UI; duplicate-name handling.
- Google Photos import via the Photos Picker API on macOS (Android's system picker already includes Google Photos).

**Exit criteria**: create a project on the Mac, continue on the phone, and see changes on both; conflicts are resolved through the prompt; nothing is lost when both devices edit offline.

### M4 — Ask AI (hand-off)

- Built-in prompt library + custom prompts (synced).
- Include reference / notes / size options (no viewing aids).
- Hand-off via share sheet with clipboard and URL fallbacks per platform (§8.3).
- `AiProvider` interface in place for future API-key mode.
- Detailed design: [m4-design.md](milestones/m4-design.md). Paste AI response and viewing aids on sent photos were dropped (2026-12-02). Built 2026-12-04.

### M5 — Print setup

- **macOS only** (2026-12-15); web with M10; Android and iOS possibly later, low priority.
- True-size, custom-size, and fit-to-page modes.
- Tiling across paper sizes with overlap, labels, alignment marks, an optional overview page, scale-check ruler.
- PDF export for print shops; the Mac's print dialog.
- Leave out edges per side (added 2026-12-15).
- Detailed design: [m5-design.md](milestones/m5-design.md). Built 2026-12-15.

### M6 — Share photos

- Pick several of a project's photos, in order, and send them out together (changed 2026-12-16 from "Share to Instagram").
- Android: the share sheet (Instagram, Facebook, email…); macOS: save them to a folder. iOS with M9, web with M10.
- Detailed design: [m6-design.md](milestones/m6-design.md). Built 2026-12-16.

### M7 — Project status

- Each project is To do, In progress or Completed; new projects start as To do. Mark a project completed, optionally picking its final painting then; set a photo as the final painting at any time.
- The project's one Notes field serves after finishing too (no separate final notes).
- Projects page filter: All / To do / In progress / Completed; the final painting becomes the cover.
- Simplified 2026-12-16 from "Notebook": search, labels and a timeline view are later ideas.
- A status chip beside the size chip on the project screen; **Set as final painting** in the photo screen's menu, with a "Final" badge on that photo; a check on completed projects' cards; the filter remembered per device.
- Detailed design: [m7-design.md](milestones/m7-design.md). Built 2026-12-16.

### M8 — Project backup

- Export project: a `.zip` of the records' JSON and the original photos, saved or shared per platform.
- Import project: restores a backup as a new copy (new ids), with edits and viewing-aid settings.
- Moved out of M3 (2026-11-18): sync already covers moving projects between one's own devices, so backup is for people who don't sync and for an independent copy.

**Exit criteria**: a project exported on one device and imported on another (or after a reinstall) comes back with its photos, edits, and settings, without sync.

### M9 — iOS

- iOS build: camera, PHPicker, share sheet, AirPrint, best-effort background sync.
- App Store packaging.

### M10 — Web

- Drift on SQLite WASM + OPFS; OPFS image storage.
- OpenCV.js canvas detector.
- Web Share API with download/clipboard fallbacks; browser printing.
- Google Sign-In for web; static hosting.

---

## 12. Open questions and future work

| Item | When to decide |
|---|---|
| Does per-image undo history sync, or stay local? | M1 design |
| ~~Physical Drive layout; eager vs. lazy original downloads~~ Flat files; eager downloads (m3-design §2) | — |
| ~~Google OAuth scope classification and verification requirements~~ `drive.appdata` non-sensitive; Photos needs the verification review (m3-design §6.7) | — |
| macOS distribution: Mac App Store vs. notarized DMG (M3 builds a sandboxed app, keeping both open) | First public release |
| ~~Exact Instagram intent behavior (feed vs. stories, multi-image)~~ The share sheet leaves it to Instagram (m6-design §2) | — |
| Web hosting and OAuth origin | M10 |
| Future: bring-your-own-API-key AI mode | After M4 |
| Future (from M4, m4-design §9): paste the AI's answer into the project; viewing aids on sent photos; remember the include choices; several progress photos in one ask | Unscheduled |
| Future: Merge projects action | Unscheduled |
| Future (from M3, m3-design §14): periodic background sync on Android; the Photos Picker API on Android if the system picker's Google Photos support proves patchy; remember the Mac window size; a cellular-data setting for original downloads | Unscheduled |
| Future: additional sync backends (Dropbox, iCloud, WebDAV) behind a `SyncBackend` interface | Unscheduled |
| Future: ML-based canvas detection if OpenCV accuracy is insufficient | Based on M1 evaluation |
