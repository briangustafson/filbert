# M4 Tasks — Ask AI (hand-off)

Design: [m4-design.md](m4-design.md) · Rules: [engineering-guidelines.md](../engineering-guidelines.md)

Each task is roughly one PR. Workflow per task: short plan → approval → implement → tests pass and `flutter analyze` clean → tick the box. Tasks are listed in dependency order; "Depends on" names the tasks that must be merged first.

## Before starting

Nothing to set up. For the manual checks in T5 and T6: the Claude and ChatGPT apps on your phone, and on the Mac if you use them there.

## Tasks

- [x] **T1 — Prompts and the composer**
  - `lib/features/ai/`: built-in prompts with stable ids (§4.1), `AiPromptComposer` (§4.2), `AiRequest`, the `AiProvider` interface (§6).
  - *Done when:* composer unit tests cover every include combination (§7).
  - Depends on: —
  - *Result:* `lib/features/ai/domain/`: `Prompt` (built-in flag, `comparesWithReference`), the six `builtInPrompts` with `builtin:` ids, `AiPromptComposer.compose` (size line from `sizeLabel`; notes trimmed and quoted, line breaks kept), `AiRequest`, and `AiProvider` with `targets` and `AiTarget` (share, Claude, ChatGPT). No provider yet: the sheet (T4) adds one with a fake, T5 the real one. 12 new tests; 793 pass.

- [x] **T2 — Own prompts: schema 4**
  - Drift schema 4 with `prompts` (§4.3); migration and migration test v3 → v4; `PromptRepository` and its provider.
  - *Done when:* repository tests on an in-memory database; the app upgrades on the emulator.
  - Depends on: —
  - *Result:* `prompts` table (`title`, `body`: `text` is Drift's builder) and schema 4, with `drift_schema_v4.json` and a v3 → v4 data test. `DriftPromptRepository` and `promptRepositoryProvider` in `lib/features/ai/data/`: by title ignoring case, trimmed, blanks refused, tombstone delete, no restore. Not yet a sync trigger (T3). 805 tests pass. Checked: the emulator's schema-3 database upgraded to 4 with its project kept.

- [x] **T3 — Sync own prompts**
  - The `prompt` record kind in `packages/sync_engine` (`RecordCodec`, file names, newest-wins rule, proposal 4); `DriftLocalStore` reads and writes `prompts` (§4.4).
  - *Done when:* round-trip tests; new shared scenarios (created on one device, edited on both offline, deleted vs edited) pass in the package and against Drift.
  - Depends on: T2
  - *Result:* `RecordKind.prompt` (`prompt-<id>.json`, `title` and `text`), with `hasProject` (prompts don't wait for a project) and `newestWins` (view prefs and prompts). A deleted prompt stays deleted against a newer edit. The changes token is saved with the kinds the pass knew; a build that knows more starts from a full listing once, so prompts an older build skipped are found (§4.4). `DriftLocalStore` maps `prompts` (`body` ↔ `text`); prompt writes trigger sync; the Conflicts screen skips prompts. Six new shared scenarios, run in the package and on Drift. 815 app tests and 59 package tests pass.

- [x] **T4 — Ask AI sheet**
  - **Ask AI…** in the photo screen menu; the sheet (§3): prompt list, editable text, Save as my prompt, edit and delete own prompts, include options; Send calls `AiProvider` (a fake until T5).
  - *Done when:* widget tests (§7) on phone and desktop sizes.
  - Depends on: T1, T2
  - *Result:* `lib/features/ai/ui/`: `AskAiSheet` (built-ins, My prompts with an edit icon, the text box with Save as my prompt and the compare hint, Include, one button per `AiProvider` target, pinned) and `prompt_dialogs.dart` (title; edit with Delete, which asks). Images are the cached 2048 px previews, painting first. `aiProviderProvider` is `ClipboardOnlyAiProvider` (copies the text) until T5; `ownPromptsProvider`. Ask AI… after Export… in the photo menu. 17 widget tests at phone and desktop sizes (`FakeAiProvider`, `FakePromptRepository`); 832 pass. Checked on the emulator: the sheet opens and Share… copies the prompt.

- [x] **T5 — Hand-off on Android**
  - Add `share_plus`; `HandoffAiProvider` (§5.1–5.2): previews to temp files, clipboard, share sheet; temp files cleared at launch.
  - *Done when:* provider tests with the platform calls faked; checked by you on your phone with the Claude and ChatGPT apps.
  - Depends on: T4
  - *Result:* `share_plus` 13.3.1. `HandoffAiProvider` (`lib/features/ai/data/handoff_ai_provider.dart`) behind `AiHandoffPlatform` (clipboard, `SharePlus`): copies the previews to `exports/ai-<time>/filbert-N.jpg`, copies the text, shares images and text. Cleared at launch with the exports. Replaces T4's clipboard-only stand-in; the Mac offers Share… only until T6. 5 provider tests; 837 pass. Checked on the emulator: the share sheet shows the photo and the full prompt. Checked by Brian on his phone: the Claude app receives the photos but not the text, which is pasted from the clipboard.

- [x] **T6 — Hand-off on the Mac**
  - Share… through the share menu; Open Claude / Open ChatGPT with the folder dialog and the browser (§5.3); record whether the AI apps appear in the share menu (§9).
  - *Done when:* tests with the platform calls faked; checked by you in the Mac app.
  - Depends on: T5
  - *Result:* On the Mac, `HandoffAiProvider` offers Share…, Open Claude and Open ChatGPT. Share… opens the share menu at the button (`send` gains `anchor`); the Claude Mac app doesn't appear in it (§9). Open Claude puts the photos on the clipboard as files (native `filbert/clipboard` channel in `MainFlutterWindow.swift`) and opens `claude.ai/new?q=<prompt>`, which waits; one ⌘V attaches the photos. Tried first: photos and text on the clipboard together, but the browser drops the text. Open ChatGPT's `?q=` sends at once, so it saves the photos to a folder picked each time (starting in the last, app_meta `ai_handoff_folder`, or Downloads), over the last hand-off's, and copies the prompt; cancelling keeps the sheet open (`send` returns false). The Mac's line under the buttons says to press ⌘V on claude.ai. 846 tests pass. Checked by Brian in the Mac app: Share…, Open Claude and Open ChatGPT all work.

- [x] **T7 — M4 flow and wrap-up**
  - M4 flow in `app_flow_test.dart` (§7); exit criteria checked by you on the phone and the Mac; docs updated with what was built.
  - *Done when:* all flows pass on the emulator and on macOS; the exit criteria hold.
  - Depends on: T3, T6
  - *Result:* The M4 flow runs two devices on a fake Drive with the real `HandoffAiProvider` and its platform calls recorded. The phone sets a reference, asks about the painting with an edited *Check values* saved as "Values check", and shares the composed text with `filbert-1.jpg` (painting) and `filbert-2.jpg` (reference), byte for byte the previews. After sync, the Mac finds "Values check" and sends it. Found on the way: `router.go` from one photo to another keeps the photo screen on its first page, so the flow goes through the project screen, as a user does. All four flows pass on the emulator and on macOS; 846 unit tests pass. Docs: HLD §8.3 (hand-off as built), §11 M4 built, §12 adds "remember the include choices"; m4-design status, §7 and §9. Checked by Brian with real Drive: a prompt saved on his phone appears in Ask AI on the Mac after sync, and sends from there.

## Fixes after M4

- [x] **Exports like camera photos** (2026-12-05; Brian asked after M4)
  - *Result:* Save to gallery on Android saves to DCIM/Camera through MediaStore (`filbert/gallery` channel in `MainActivity.kt`; Android 7–9 copy and scan, with storage permission through `gal`), so exports show in Google Photos' timeline and are backed up; was `gal` into Pictures/Filbert. Exports are full resolution (8192 px limit; were read at ≤ 4096 px and stretched to 6000), JPEG quality 95 (was 92), with the original's capture time, camera, lens and exposure in their EXIF, upright, without GPS or the original's thumbnail (`exif_writer.dart`, `export_exif.dart`). m2-design §3.5, §5.4 (new benchmark: a 48 MP export peaks at ≈ 660 MB, 5–12 s on the emulator), §5.5. 864 unit tests pass; all four flows pass on the emulator and macOS; the M2 flow checks the export's EXIF. Checked on the emulator (Android 15): saved to DCIM/Camera with the date taken from the EXIF, a repeated name numbered. Brian checked on his Pixel (2026-12-06): an export shows in the Google Photos timeline at the original's date. Android 7–9 not run.
- [x] **Square grid, Notes, photo list** (2026-12-06; Brian asked after M4)
  - *Result:* The grid defaults to gray and to **Square**: 4 cells (3 lines) across the photo's shorter side and the count closest to square along the longer (`GridLayout.squareDivisions`); a Square pill in the panel, the steppers show the worked-out counts and changing one fixes both; grids saved at the old white 4 × 4 defaults take the new ones (m2-design §3.2, §3.3, §4.2). "Start notes" is "Notes" on the project screen and in Ask AI (m1-design §3.3, m4-design, HLD). A grid/list button in the Photos heading shows the photos as a list, remembered on the device (`photos_view`): thumbnail and "Jan 5, 2026 5:13 PM" (or "Added …"), most recently taken first; swipe left to delete after the usual question (m1-design §3.3, §3.9). 871 unit tests pass; all four flows pass on the emulator and macOS. Checked by Brian on his Pixel (2026-12-06).
- [x] **Crop ratio chip follows the choice** (2026-12-06; Brian asked after M4)
  - *Result:* The ratio chip you tap stays selected while the crop has its ratio, though another chip has the same (3:4 on a 3:4 photo showed Original), and through a portrait/landscape flip (`CropEditor.aspectChoice`); Original matches only in the photo's own orientation, so a landscape crop of a portrait photo no longer shows Original (m1-design §3.7). 872 unit tests pass. Checked by Brian on his Pixel (2026-12-06).

## Notes and later ideas

(Add ideas that come up during M4 but belong to a later milestone here, rather than building them now.)

- From the M4 design (§9): paste the AI's answer into the project; viewing aids on sent photos; remember the include choices; several progress photos in one ask; an API-key mode.
