# M2 Detailed Design — Viewing aids and compare (Android)

Status: Implemented (M2 done 2026-11-18; exit criteria confirmed on a Pixel 11)
Parent docs: [high-level-design.md](../high-level-design.md) · [engineering-guidelines.md](../engineering-guidelines.md) · [m1-design.md](m1-design.md)

M2 lets a painter check a photo at the easel — gridlines, grayscale, limited values, limited colors, and an overlay comparing any two project photos — and export what they see, to the device gallery or as a new photo in the project. Everything stays local; sync is M3.

**Exit criteria** (HLD §11): a painter can check values and compare progress to the reference at the easel, and export what they see.

---

## 1. Scope

**In scope**

- Viewing aids on the photo screen, shown live: **grid**, **grayscale**, **limited values** (value bands), **limited colors** (palette), **compare** (overlay with adjustable opacity).
- Aid settings remembered per project (grid, band count, color count, compare photo, opacity).
- `RenderService`: full-resolution export of a photo with its edits and any selected aids.
- **Export** sheet: choose which aids to include, then **Save to gallery** or **Save as new image**.
- Fix the dartcv4 temporary-size hazard (m1-design §7) before adding more OpenCV calls.

**Out of scope (later milestones)**

Sync of aid settings and derived images (M3; the data is sync-ready) · sharing to other apps (M6) · print (M5) · AI (M4) · aids on the project screen's thumbnails.

---

## 2. Decisions made for M2

Agreed with Brian on 2026-11-17.

| Topic | Decision |
|---|---|
| Limited values | **Equal steps of perceived lightness** (CIELAB L\*), 2–9 bands, default 5. Each band is shown as the gray at its middle L\*. |
| Limited colors | **Palette by k-means** in CIELAB, 2–16 colors, default 8, with the palette shown as swatches. Computed once per (photo, edits, count) and cached; mapping pixels to it is live. |
| Aid controls | A **bottom toolbar** shown with the chrome: Grid · Gray · Values · Colors · Compare. Tap toggles; the active aid's settings sit in a small panel above the bar. |
| Compare | **Overlay only**: the other photo drawn over this one, stretched to the same frame, with an opacity slider. Default photo: the reference. |
| What's remembered | Aid **settings** per project (synced from M3), **including which aids are on** (changed 2026-11-18, after M2: they stay on until turned off, rather than resetting when leaving the photo screen). Which panel is open is per visit. |
| Grid | **Divisions** (rows × columns, square by default) for any project, or **spacing** (e.g. every 2 in) when the project has a physical size. Optional diagonals. Color white / black / gray / red (default gray); width thin / medium / thick. |
| Gallery | Android: the camera's folder, DCIM/Camera, through MediaStore (a channel in `MainActivity.kt`), so exports show in the photo timeline like the camera's photos; package **`gal`** kept for iOS. (Was `gal` into a "Filbert" album under Pictures until 2026-12-05.) |
| Export | One **Export…** menu item: an Include checklist preset to what's on screen, then Save to gallery or Save as new image. |
| Live rendering | GPU fragment shader over the preview (HLD §5.2); export recomputes the same math on the CPU with OpenCV (§5.3). |

### Deviations from the high-level design

1. **Aid settings get their own table**, not a `Project.viewPrefs` field (HLD §4.1). Changing a grid shouldn't reorder the project list (sorted by `updated_at`, m1-design §4.3a) or conflict in M3 with an edit to the project's name or notes on another device. (HLD §4.1 updated.)
2. **Grayscale is a lightness view, not a color matrix.** HLD §5.2 mentioned color-matrix filters; a matrix on gamma-encoded RGB misjudges value (saturated blues and yellows most). The shader computes L\* instead (§5.1). (HLD §5.2 updated.)

---

## 3. User experience

### 3.1 Photo screen toolbar

- With the chrome (tap to show; m1-design §3.5), a bottom bar appears: **Grid · Gray · Values · Colors · Compare**, icons with short labels.
- **Gray, Values and Colors are one choice**: turning one on turns the others off (they are alternative ways to show tone). Grid and Compare combine with any of them.
- Tapping an aid that is off turns it on and opens its panel; tapping it again while its panel is open turns it off. Tapping an aid that is on but whose panel is closed opens its panel (it stays on). Gray has no panel, so it just toggles; turning any aid on closes another aid's open panel. Tapping elsewhere on the photo closes the panel and hides the chrome, as now; Android Back with a panel open closes the panel instead of leaving the screen.
- While a panel is open the chrome doesn't auto-hide. With the chrome hidden, the aids stay on.
- Aids stay on while swiping between photos, and apply to whichever photo is shown. Grid and the tone aid (Gray, Values or Colors) are saved per project (`ViewPrefs.on`, §4.2), so they are on again the next time any photo of the project opens, until turned off; panels start closed. **Compare is not saved**: it stays on while swiping (and through Crop and Export, which open over the photo screen) but is off once you leave the photo screen (changed in M3: a remembered overlay was confusing on the next visit). (Until 2026-11-18, leaving the photo screen turned all aids off.)
- **Press and hold** still shows the original, without aids (the plain unedited photo).
- When zoomed, aids zoom with the photo; grid lines stay the same on-screen width.

### 3.2 Panels

| Aid | Panel |
|---|---|
| Grid | Mode: **Divisions** (**Square**, the default: square cells fitted to the photo, §3.3; or rows, columns: 1–20 each) or **Spacing** (only when the project has a physical size: a length in the project's unit, default 2 in / 5 cm). Diagonals on/off. Color (white, black, gray, red; default gray, white until 2026-12-06). Width (thin, medium, thick; default thin). |
| Gray | No panel (nothing to adjust). |
| Values | Bands: stepper 2–9, default 5; a strip showing the band grays. |
| Colors | Colors: stepper 2–16, default 8; the palette as swatches, ordered dark to light. A spinner on the swatches while the palette computes (≈ 0.1–0.3 s). |
| Compare | A row of thumbnails of the project's other photos, reference first (the compared one outlined); the row scrolls sideways, since a project can have many photos. Opacity slider 0–100 % in whole percent, default 50 %. |

Panels are compact (one or two rows) so most of the photo stays visible; on a narrow phone they wrap rather than scroll sideways. A panel's stepper keeps its place at the bottom left while the swatches beside it wrap upwards, so repeated taps on − / + stay on the buttons.

### 3.3 Grid

- Drawn over the edited photo, which is assumed to be the canvas (crop or auto-crop first).
- **Divisions**: rows × columns of equal cells.
  - **Square** (default since 2026-12-06; was 4 × 4): 4 cells (3 lines) across the photo's shorter side, and along the longer side the count that comes closest to square cells (4 × short ÷ long side, rounded; at most 20). So the counts follow each photo's shape: 4 × 5 on a 3:4 photo, 4 × 6 on 2:3, 4 × 7 on 16:9. The panel's **Square** pill turns it on and off; the Rows and Columns steppers show the counts it worked out, and changing one fixes both at what is shown, with that change. Exports use the same layout.
  - A grid saved before 2026-12-06 that was still at the old defaults (white 4 × 4 divisions, thin, no diagonals) reads as the new defaults; a grid someone had set keeps its rows, columns and color.
- **Spacing**: square cells of the given length, computed from the project's physical width (cell px = photo width px × spacing ÷ canvas width). The canvas's longer side goes with the photo's longer side, so a portrait canvas photographed in landscape still gets cells of the right size (T6). Lines start at the top-left corner; the last row and column may be partial. If the photo's proportions differ from the canvas's by more than 2% (not cropped to the project's size), the squares still use the width, and the panel says "Crop to the project's size for an exact grid." A project without a physical size shows a saved spacing grid as divisions.
- **Spacing steps** (panel): half inches or whole centimetres, from one step up to the canvas's shorter side.
- **Diagonals**: both diagonals of every cell.
- **Width** on screen: thin 1 dp, medium 2 dp, thick 3 dp, regardless of zoom (the grid is painted outside the zoom transform, at the photo's zoomed position). Colors: white, black, mid-gray (#808080), red (#E53935). Holding the photo hides the grid with the other aids. In exports, the line is the same fraction of the image as on a phone screen: width px = dp × long edge ÷ 800.

### 3.4 Compare

- Turning Compare on overlays the project's compare photo (default: the reference; if this photo is the reference, the most recent other photo). With no other photo, the Compare button isn't shown.
- The overlay is the other photo's edited view **stretched to this photo's frame**: both are crops of the same canvas, so stretching lines them up even if their pixel sizes differ.
- Opacity 0 % shows only this photo, 100 % only the other. The two are mixed as displayed (sRGB), like a layer's opacity in a photo editor; the export does the same (T7).
- Tapping a thumbnail saves that photo as the compare photo. A saved photo that is deleted falls back to the default without clearing the setting, so restoring it brings it back. Without a reference, the default is the most recent photo other than the one shown. (`CompareTarget` in `lib/features/view_aids/domain/compare_target.dart`.)
- Swiping keeps the same compare photo, so every progress photo can be checked against the reference in turn. When the shown photo is the compare photo itself, the overlay is hidden and the panel says "This is the photo you're comparing with."
- Gray / Values / Colors are applied to **each photo before blending**, so value maps of both photos overlap. (Colors uses each photo's own palette.)

### 3.5 Export

- Photo menu → **Export…** opens a bottom sheet:
  - **Include**: Grid · Gray, Values or Colors (whichever is on; one line) · Compare overlay. Each item appears only if that aid is on, preset to checked. With no aids on, the sheet shows no checklist.
  - **Save to gallery**: renders and saves to the camera's folder (DCIM/Camera, §5.5), so it shows in Google Photos' timeline and is backed up like a photo the camera took; the sheet closing says it's done (a snackbar "Saved to the gallery." until 2026-12).
  - **Save as new image**: renders and adds the result to the project as a new photo; as the newest photo it appears first in the grid (after the reference). The photo screen then shows it (a snackbar with **Open** until 2026-12).
- Rendering shows a progress indicator in the sheet (full-resolution renders take about a second); the sheet can't be dismissed mid-render (tapping outside and Back are refused; drag-to-close is off), and errors show in the sheet, with the buttons back to try again. A refused gallery permission adds a **Settings** button (T9).
- The Compare item appears only when there is an overlay (not on the compare photo itself). Unchecking an item leaves it out (`ExportOptions.without`). With no aids on, the export is the plain edited photo at full size (`lib/features/export/ui/export_sheet.dart`).
- Output (revised 2026-12-05; was quality 92, capped at 6000 px, no metadata): JPEG at quality 95, at the original's full resolution (or the crop's, within it), up to a 12000 px safety limit (§5.4). Gallery file name: `<project name>-<yyyyMMdd-HHmmss>.jpg`, the name stripped of characters not allowed in file names.
- Metadata (EXIF, `lib/features/export/domain/export_exif.dart`), so a photo app treats the export like a camera photo: the original's capture time with its time zone (else the export time), camera make and model, lens, exposure time, aperture, ISO and focal length; Orientation upright (the pixels are already turned); the export's pixel size; Software "Filbert"; DateTime is when it was made. Left out: location (GPS, since exports are for sharing), the original's thumbnail (it would show the unedited photo) and maker notes. Save as new image gets the same file, but its record still has no capture time (§4.3).

### 3.6 Menu

Photo menu after M2: Crop/rotate · Auto-crop (folded into Crop in M3) · Undo · Redo · Revert to original · **Export…** · Set as reference · Delete. Undo, Redo and Revert concern edits only; aids are not part of undo history.

---

## 4. Data model

Drift schema version **2**, with a migration and a migration test (engineering guidelines; m1-design §4.1).

### 4.1 `view_prefs` (new, synced from M3)

One row per project that has changed an aid setting. Common columns (`id` UUIDv7, `created_at`, `updated_at`, `updated_by_device_id`, `deleted_at`) plus:

| Column | Type | Notes |
|---|---|---|
| `project_id` | TEXT | Unique among live rows (partial unique index `WHERE deleted_at IS NULL`) |
| `prefs_json` | TEXT | §4.2 |

- No row means defaults. The row is created on the first change.
- Changes stamp the row only, not the project, so the project list order is unaffected.
- If sync (M3) delivers two rows for one project, the newer `updated_at` wins; M3 decides details.

### 4.2 `prefs_json`

```json
{
  "v": 1,
  "grid": { "mode": "divisions", "square": true, "rows": 4, "cols": 4,
            "spacing": 2.0, "diagonals": false, "color": "gray", "width": "thin" },
  "values": { "bands": 5 },
  "colors": { "count": 8 },
  "compare": { "imageId": "0193…", "opacity": 0.5 },
  "on": { "grid": true, "tone": "values", "compare": false }
}
```

- `on`: which aids are on; `tone` is `none`, `gray`, `values` or `colors`. Rows without it (written before 2026-11-18) mean all off. `on.compare` is no longer read and is written as `false` (Compare isn't saved, §3.1); older rows may still have `true`.
- Every field is optional; missing fields take defaults, unknown fields are ignored (forward-compatible), and an unknown `v` falls back to defaults rather than erroring (settings are not worth blocking on).
- `spacing` is in the project's unit. `compare.imageId` that no longer points at a live photo in the project falls back to the default.
- Writes are debounced (≈ 500 ms) so dragging the opacity slider doesn't write on every frame. `ViewPrefsRepository.watch` shows a change at once, before it's written; pending writes are flushed when the app is hidden, since Android may then kill it.

### 4.3 Derived images

- `images.source` gains `derived` (enum `ImageOrigin.derived`).
- New nullable column `derived_from_json`:

  ```json
  { "v": 1, "imageId": "0193…", "edits": { … }, "aids": { "tone": "values", "bands": 5, "grid": { … }, "compareImageId": "0193…", "opacity": 0.5 } }
  ```

  It records where the image came from; the app doesn't re-render from it.
- A derived image is an ordinary photo: its blob is the rendered JPEG, its edits start empty, it can be cropped, deleted, set as the reference, and compared. `captured_at` is null; `created_at` is the save time.

---

## 5. Rendering

### 5.1 Shared math

One pure-Dart reference (`lib/core/imaging/tone.dart`) defines the tone math; the shader and the CPU export implement the same formulas, and unit tests pin them:

- **sRGB → L\***: decode sRGB to linear, Y = 0.2126 R + 0.7152 G + 0.0722 B, L\* = CIE formula (0–100).
- **Gray**: output the sRGB gray with the same Y (so its L\* is unchanged).
- **Values, N bands**: band k = min(N − 1, ⌊L\* · N / 100⌋); shown as the gray whose L\* is the band's middle, (k + 0.5) · 100 / N.
- **Colors**: palette from k-means (§5.2); each pixel becomes the palette color nearest in CIELAB (ΔE76, i.e. Euclidean distance in Lab).

### 5.2 Palette

- Computed in an isolate from the cached preview, decoded with OpenCV and downscaled to 256 px on the long edge (area averaging), by k-means in CIELAB written in Dart (`lib/core/imaging/palette.dart`, decided in T3): identical pixels are grouped and weighted; k-means++ starting points from a fixed seed, using our own xorshift32 generator so the sequence can't change with the Dart SDK; 3 attempts, keeping the tightest; each stops after 20 rounds or once no color moves more than 0.1 ΔE. So the same photo always gives the same palette. OpenCV's `kmeans` wasn't used because dartcv4 can't seed the generator it draws from, and the Dart version also runs on web. An image with fewer distinct colors than asked gives fewer swatches.
- Time (T3, emulator-5554, profile build, a noisy 12 MP synthetic photo, so a worst case): median 120 ms for 8 colors, 140 ms for 16, including the isolate start and the preview decode.
- Cached in memory per (image id, edits hash, count) and on disk next to previews (`previews/<imageId>-<editsHash>-palette-<n>.json`), so export and later visits reuse it.
- Swatches are ordered by L\*.

### 5.3 Live view (GPU)

- One fragment shader (`shaders/view_aids.frag`, declared under `flutter: shaders:`) draws the photo with the tone mode, and for compare a second photo blended at the opacity: sample both, apply tone to each, mix.
- Inputs: the preview image(s) as samplers, mode, band count, palette (up to 16 colors as uniforms), opacity.
- The photo page draws through the shader only while a tone aid or compare is on; otherwise it keeps M1's plain image path. Zoom and the detail render (m1-design §3.5) work the same with the shader.
- The grid is a `CustomPainter` (`GridPainter`) above the zoomable photo, placing lines through the zoom transform so their width stays constant. Its geometry (`GridLayout`, `lib/features/view_aids/domain/grid_layout.dart`) is pure Dart, shared with the export.
- **How it draws (T5).** `ShadedImage` (`lib/features/view_aids/ui/`) decodes the shown file through Flutter's image cache (the same key as the plain `Image.file`, so switching aids reuses the decode) and paints it with a `CustomPainter` whose paint has the shader, inside the same zoom transform. Flutter's simpler `ImageFiltered` + `ImageFilter.shader` was rejected: it needs Impeller, and `flutter test` runs on Skia, where it throws. While a new file decodes, the previous image stays (like `gaplessPlayback`). Colors shows the plain photo until the palette is ready, then keeps the last palette while a new count computes. Holding shows the plain original, even for an unedited photo.
- **Uniforms**: size, mode (gray, values, colors, or plain for Compare alone), bands, palette count, then the palette as `vec4` arrays (Lab for the nearest match, sRGB to draw); then compare on/off, opacity, and the compare photo's own palette the same way. Set by index in `tone_shader.dart` (`AidParams`).
- **Compare (T7).** The compare photo's preview is the second sampler, decoded at the same width as the shown photo and sampled at the same coordinates, so it stretches to this photo's frame. Zoomed in, the overlay stays at preview resolution (no detail render for it). Until it has decoded, the photo is drawn without the blend.
- **Testing (resolved in T5)**: `flutter test` runs fragment shaders on the host (drawn into an image with `PictureRecorder`), so the shader is tested directly against `tone.dart` (§7). Checked on the Mac test host; CI's Linux host runs the same test.

### 5.4 `RenderService` (export, CPU)

```
original + edits ─▶ full-size render (existing pipeline, original resolution) ─▶ tone (gray / values / palette) ─▶ compare blend ─▶ grid ─▶ JPEG
```

- Interface `RenderService.export(image, ExportOptions) → File` (JPEG, quality 95, with EXIF, §3.5), behind a provider; `OpenCvRenderService` (`lib/features/export/data/`) reuses M1's decode and warp at full size, in isolates. `ExportOptions.fromAids` builds the options from the aids that are on; `without(...)` drops what the export sheet unchecks (T9).
- Order (T8): the compare photo is decoded, warped, stretched and toned in one isolate first, and comes back as BGR bytes; then this photo is decoded, warped and toned, the two mixed, the grid drawn and the JPEG encoded in a second. So only one decoded original is in memory at a time.
- Tone on the CPU (`lib/core/imaging/tone_map.dart`): tables built from `tone.dart` instead of a `pow` per pixel. Luminance is a sum of three lookups; Gray and Values compare it with precomputed luminance thresholds; Colors keeps a 16 MB table of the nearest palette color per 24-bit color, filled as colors are met. Values and Colors equal `tone.dart` exactly, Gray within rounding (tested on every gray, a cube walk and random colors). Colors uses the live view's palette (`PaletteService`, same cache).
- Compare: the other photo rendered at the same output size (stretched), tone applied (its own palette for Colors), then mixed in sRGB at the opacity, as the live view does (§3.4).
- Grid: OpenCV antialiased lines (`cv.line`, `LINE_AA`, sub-pixel positions) at the export width (§3.3), rounded to whole pixels.
- Cached as `<appCache>/exports/<imageId>-<editsHash>-<optionsHash>.jpg` while the app runs (the options hash covers only the settings in use, and the compare photo's edits); cleared at the next launch, from `main.dart` (exports are one-off).
- Memory: a 6000 × 4500 RGBA frame is ≈ 108 MB; with the order above, compare adds one BGR frame (≈ 81 MB) rather than a second original. At full resolution (2026-12-05) an 8000 × 6000 frame is ≈ 192 MB, and the decoded pixels are copied on their way into the isolate, so a 48 MP export peaks at about three such frames.
- **Measured (T8)** with `tool/render_benchmark.dart` (profile build, synthetic noisy photos, no crop, so the full 6000 px; median of 3 runs; memory is the process's resident set above its level before the export, sampled every 10 ms, so short spikes may be missed). Emulator-5554 (arm64, Apple-silicon Mac):

  | Original | Plain | Gray | Values | Colors (16) | Values + Compare + grid |
  |---|---|---|---|---|---|
  | 12 MP | 1.3 s, +135 MB | 2.0 s, +95 MB | 1.5 s, +96 MB | 1.1 s, +97 MB | 2.6 s, +101 MB |
  | 48 MP | 1.9 s, +182 MB | 3.7 s, +120 MB | 2.4 s, +119 MB | 2.3 s, +203 MB | 5.5 s, +142 MB |

  Pixel 11 (a high-end phone; Brian's run, T8):

  | Original | Plain | Gray | Values | Colors (16) | Values + Compare + grid |
  |---|---|---|---|---|---|
  | 12 MP | 0.42 s, +160 MB | 0.68 s, +64 MB | 0.46 s, +65 MB | 0.36 s, +65 MB | 0.85 s, +183 MB |
  | 48 MP | 0.60 s, +183 MB | 0.98 s, +108 MB | 0.71 s, +111 MB | 0.68 s, +110 MB | 1.4 s, +252 MB |

  The process peaked at 658 MB on the emulator and 637 MB on the Pixel 11 over the whole benchmark (which also renders previews and runs detection). **Decision (T8): the 6000 px cap stays**: the worst case is 1.4 s and about 250 MB on the Pixel 11. A mid-range phone is not measured (as in M1). Gray is the slowest tone (a search over 255 thresholds per pixel); a 16-bit luminance table would make it faster if needed.

  **Revised 2026-12-05: full resolution.** Exports are now the original's size, decoded at full size (they were read at no more than 4096 px and stretched to 6000, so 48 MP exports were softer than the original). The limit is **8192 px**: Flutter's decoder gives no more than 8192 a side (seen on the emulator, asked for 12000 × 9000), so photos over about 50 MP export at 8192. Measured again on emulator-5554 (the 108 MP photo is reduced to 8192 × 6144):

  | Original | Plain | Gray | Values | Colors (16) | Values + Compare + grid |
  |---|---|---|---|---|---|
  | 12 MP | 1.2 s, +137 MB | 2.2 s, +97 MB | 1.4 s, +101 MB | 0.4 s, +99 MB | 2.8 s, +95 MB |
  | 48 MP | 4.9 s, +657 MB | 8.4 s, +469 MB | 5.4 s, +391 MB | 5.5 s, +388 MB | 12.0 s, +391 MB |
  | 108 MP | 5.7 s, +564 MB | 7.9 s, +440 MB | 7.2 s, +440 MB | 5.4 s, +439 MB | 15.4 s, +437 MB |

  The process peaked at 1239 MB over the whole run. 12 MP (most phones' default) is unchanged; 48 MP costs about three times the memory and time of the 6000 px cap. The Pixel 11 ran about 3× faster than the emulator in T8, so expect about 4 s there for the worst case. If memory proves a problem on smaller phones, the copies on the way into the isolate can be avoided.

### 5.5 Destinations

- **`GallerySaver`** (interface, `lib/features/export/data/gallery_saver.dart`): `save(File, {fileName})`.
  - Android (revised 2026-12-05): `CameraFolderGallerySaver` calls the runner's `filbert/gallery` channel (`saveToCamera`, in `MainActivity.kt`). Android 10+: a MediaStore insert with `RELATIVE_PATH` DCIM/Camera, written while pending, so it appears complete; MediaStore numbers a taken name and reads the date taken from the EXIF. Android 7–9: the file copied into DCIM/Camera and scanned, which needs storage permission (`WRITE_EXTERNAL_STORAGE`, `maxSdkVersion="28"`), asked for through `gal`; a refusal shows "Filbert needs permission to save to the gallery" with a Settings button. Errors come back as `permission`, `no_space` or `failed`. Checked on the emulator (Android 15); 7–9 not run.
  - iOS (M7): `GalGallerySaver` (`gal` 3.0.1, a "Filbert" album). On Android `gal` can only save under Pictures, which Google Photos keeps out of the timeline until backup is turned on for the folder; that's why Android has its own channel.
- **Settings button**: `SystemSettings.open()` (`lib/core/platform/system_settings.dart`), a method channel in `MainActivity.kt` that opens the app's page in Android's settings; no package needed (T9).
- **Save as new image**: `ImageRepository.importDerived(projectId, file, derivedFromJson:)`, the M1 import path (blob, thumbnail, preview) with `source = derived`, no capture time, and `derived_from_json` from `ExportOptions.derivedFromJson`. The export file stays in the exports cache.

---

## 6. Services and providers (new or changed)

| Service | Responsibility |
|---|---|
| `ViewPrefsRepository` | `watch(projectId)`, `update(projectId, prefs)`; defaults when there's no row |
| `PaletteService` | `palette(image, count)` → cached k-means palette (§5.2) |
| `RenderService` | Full-resolution export with aids (§5.4) |
| `GallerySaver` | Saves a file to the device gallery (§5.5) |
| `ImageRepository` | + `importDerived` |
| View-aids state | A notifier per photo-screen visit: which aids are on (read from and saved to `ViewPrefs.on`) and which panel is open (per visit, not saved) |

---

## 7. Testing

| What | How |
|---|---|
| Tone math | Unit tests on `tone.dart`: L\* of known colors, band edges, palette nearest-color |
| Palette | Unit tests: deterministic for a fixed image; recovers the colors of a synthetic image made of N flat colors |
| Export | Golden tests of `RenderService` output for each aid and compare, on the synthetic test pattern (m1-design §5.1 approach) |
| Shader | `tone_shader_test.dart`: a 32 × 32 image of colors spread over the sRGB cube drawn through the shader in each mode; every pixel within 2/255 of `tone.dart` |
| Grid geometry | Unit tests: divisions, spacing with partial cells, aspect mismatch, export widths |
| View prefs | Repository tests: defaults, debounce, unknown fields; migration test for schema 2 |
| UI | Widget tests: toolbar exclusivity (Gray/Values/Colors), panels, compare default photo and hidden-on-self, export sheet presets; narrow phone (400 dp, as in M1) |
| Gallery | Fake `GallerySaver` in widget tests; manual check on the emulator (Android 15) |
| Integration | `integration_test/app_flow_test.dart` (renamed from `m1_flow_test.dart` in T10; one file so CI builds once): the M1 flow, then new project → add reference and photo → Values and Compare (real shader) → Export → Save as new image (real `RenderService`) → the new photo is derived, records the aids, is all grays (Values on both photos mixed), and Open shows it |

---

## 8. Packages

| Package | Use | Status |
|---|---|---|
| `gal` | Save to gallery | **3.0.1**, pinned exactly (T9): 3.0.0 fixes saves never completing on Android 7–10 when the permission dialog is cancelled, which 2.3.3 has; its requirements (Flutter 3.41, Android API 24) fit |

No other new packages: k-means is plain Dart, drawing uses `dartcv4`, and shaders are built into Flutter.

---

## 9. Open items to resolve during implementation

| Item | When |
|---|---|
| ~~dartcv4 temporary-size hazard (m1-design §7, §9)~~ Fixed in T1: call such functions through `package:canvas_detect/safe_cv.dart`, which includes `kmeans` | — |
| ~~Seeding OpenCV `kmeans`~~ Resolved in T3: k-means is written in Dart with its own seeded generator (§5.2) | — |
| ~~Can `flutter test` run fragment shaders on the host?~~ Yes (T5), §5.3 | — |
| ~~Export memory and time at 48 MP with compare~~ Measured in T8 (§5.4): 1.4 s and ≈ 250 MB on the Pixel 11; the 6000 px cap stayed until 2026-12-05, when exports went to full resolution (8192 px limit; ≈ 660 MB at 48 MP on the emulator) | — |
| ~~`gal` 3.0.1 vs 2.3.3~~ 3.0.1 (§8) | — |
| Later ideas (not M2): centered grid origin; tap a swatch to highlight its areas; wipe / side-by-side compare; aids on thumbnails. Carried forward in m2-tasks' notes (T10) | Later milestone |
