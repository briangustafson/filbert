# M6 Detailed Design — Share photos

Status: Implemented (2026-12-16); agreed 2026-12-16.
Parent docs: [high-level-design.md](../high-level-design.md) · [engineering-guidelines.md](../engineering-guidelines.md) · [m2-design.md](m2-design.md) · [m3-design.md](m3-design.md) · [m4-design.md](m4-design.md)

M6 lets the painter pick several of a project's photos, in order, and send them out together: on Android to any app through the share sheet (Instagram, Facebook, email…), on the Mac into a folder, from which they can be posted on instagram.com or facebook.com or attached to an email. Export (m2-design §3.5) stays the way to send one photo, with or without viewing aids.

**Exit criteria:** on Android, post a carousel of several photos from one project to Instagram through the share sheet, in the order picked. On the Mac, save several photos to a folder and check their order and crops.

---

## 1. Scope

**In scope**

- A **select mode** on the project screen's photos: tick photos, in the order they'll be sent (§3).
- **Share photos…** on Android: the system share sheet with the picked photos, and no text (§4.1).
- **Save photos to folder…** on the Mac: the picked photos written into a folder the user picks, named in order (§4.2).
- Each photo is its edited view (crop, rotation, perspective) at full resolution, with no viewing aids, written as Export writes it (JPEG, EXIF as a camera photo) (§4.3).

**Out of scope**

- iOS (M9; the share sheet path will be the same as Android's) and web (M10).
- The Mac's share menu (Mail, Messages, AirDrop…): left out at Brian's request; the folder covers posting on websites and attaching to email.
- Text with the photos (a caption or the project's notes): photos only.
- Reshaping photos for Instagram (padding to one shape): sent as they are for now; Brian checks whether Instagram's carousel crop is acceptable (§2).
- A reference-vs-final composite (HLD's optional item): not in M6 (§9).
- Marking a photo as final (M7).

---

## 2. Decisions

### Chosen by Brian (2026-12-16)

| Topic | Decision |
|---|---|
| What M6 is | A general **Share photos** for any app, not an Instagram-only share. Photos only, no text. (Replaces HLD §8.4's Instagram plan.) |
| Platforms | **Android and the Mac.** iOS with M9, web with M10. |
| Android | The **system share sheet** through `share_plus` (already used by Ask AI); no Instagram-specific intent or native code. Instagram appears there as Feed, Story and Messages targets; several photos to Feed make a carousel. |
| Mac | **Save photos to folder…** only; no share menu. |
| Where it starts | At the **project level**: the photos are picked from the project's own photo grid or list. Single photos still use Export. |
| Instagram's shape | Photos are sent **as they are**. Instagram trims a carousel to the first photo's shape (between 4:5 and 1.91:1); Brian checks whether that's acceptable, and padding can be added later (§9). |

### Proposed and approved by Brian (2026-12-16)

| Topic | Proposal |
|---|---|
| Order | The order of ticking. Unticking a photo closes the gap; each tick shows its number. No drag to reorder (§3.2). |
| How select mode starts | From the project screen's menu: **Share photos…** (Android) or **Save photos to folder…** (Mac). Nothing is ticked at the start. |
| Which photos can be picked | All of the project's photos, the reference included. No limit in Filbert (Instagram takes up to 20). |
| Mac file names | `<project name> 1.jpg`, `<project name> 2.jpg`… in the picked order; a name already in the folder gets ` (2)`, ` (3)`… so nothing is overwritten (§4.2). |
| Mac folder | Chosen in the system folder dialog, opening in the folder of the last export or save (`app_meta.export_folder`, shared with Export), else Pictures; the chosen folder becomes the new default. |
| Progress | "Preparing photos… 2 of 5" and a bar under the app bar while the photos render; ✕, the action and ticking wait until it's done. **No Cancel** (Brian, 2026-12-16): a plain photo renders in about 0.5 s on a Pixel 11 (m2-design §5.4), so even 10 photos take a few seconds. |

### Deviations from the high-level design

- HLD §8.4 and §11 M6 ("Share to Instagram": a targeted Instagram intent, the Mac opening instagram.com, a share screen, an optional composite) are replaced by this design. Both are updated in the change that adds this doc.
- HLD §12's open question on Instagram intent behaviour is closed: the share sheet leaves the feed/story choice to Instagram.

---

## 3. Select mode

### 3.1 Starting and ending

- The project screen's **⋮** menu gets **Share photos…** on Android and **Save photos to folder…** on the Mac, above Delete project. It is shown only when the project has at least one photo.
- Select mode replaces the app bar: a close button (✕, and Escape on the Mac), the title "Select photos" or "N selected", and the action button: **Share** (Android) or **Save…** (Mac), disabled while nothing is ticked.
- Select mode ends on ✕ or Escape, after a successful share or save, and when leaving the screen. Nothing is remembered.
- The name, size and notes above the photos stay as they are; the Add photo button is hidden while selecting.

### 3.2 Ticking

- Tapping a photo (the reference tile included) ticks it instead of opening it; tapping it again unticks it. On the Mac, Space toggles the focused tile.
- A ticked photo shows a filled circle with its number (1, 2, 3…) in its top corner, and a tint; an unticked one shows an empty circle.
- Unticking photo *k* renumbers those after it (*k + 1* becomes *k*).
- In the list view (dates), the circle sits at the row's start; swipe-to-delete is off while selecting. In the grid, the Delete key is off while selecting.
- Drops (adding photos by drag, m3-design §3.4) still work; new photos arrive unticked.

---

## 4. Output

### 4.1 Share photos… (Android)

1. Render the ticked photos in order (§4.3), with progress.
2. Open the share sheet with the files, `image/jpeg`, and no text or subject.
3. Whatever the user does in the sheet (share or dismiss), select mode ends once the sheet closes. `share_plus` reports a dismissal, but there is nothing to tell the user either way.

The files are named as on the Mac (§4.2), in a fresh folder under the exports cache for each share, so the receiving app sees plain, ordered names.

### 4.2 Save photos to folder… (Mac)

1. Ask for the folder first (§2), so a cancelled dialog costs no rendering.
2. Render the ticked photos in order (§4.3), with progress.
3. Write each into the folder as `<project name> N.jpg`; if that name exists, `<project name> N (2).jpg`, then `(3)`… The project name is cleaned as Export cleans it (`galleryFileName`'s rules: characters not allowed in file names dropped, shortened, "Filbert" if empty), shared through one helper.
4. Remember the folder; end select mode; open a Finder window on the folder with the saved photos selected (added 2026-12-16 at Brian's request), so the new ones stand out in a busy folder. No message: Finder shows the result, and if it won't open the photos are saved anyway.

The folder dialog offers **New Folder** (`canCreateDirectories`; the Mac's panel hides it otherwise; Ask AI's Open ChatGPT folder dialog gets the same, 2026-12-16). The sandbox allows writing inside a folder the user picked in it (the `user-selected.read-write` entitlement, already present).

### 4.3 The photos

- Each photo is rendered by `RenderService.export(image, const ExportOptions())`: the edited view at full resolution (long edge up to 8192 px), JPEG quality 95, EXIF as for Export (m2-design §3.5), no aids.
- Photos render one after another (each at full size is large); a photo already rendered this run is reused by `RenderService`.
- A photo whose original is missing (not yet downloaded by sync, m3-design) can't be rendered: see §4.4.

### 4.4 Failures

Each in a dialog with OK (`showMessage`):

- A photo can't be rendered: "Couldn't prepare photo N." Nothing is shared or saved.
- The share sheet can't open: "Couldn't open the share sheet."
- A file can't be written: "Couldn't save the photos." Files already written stay; select mode stays on so the user can try again.

---

## 5. Services and providers (new)

```
lib/features/share/
  domain/share_selection.dart     ordered picks: toggle, numbering, clear (pure Dart)
  domain/share_file_names.dart    "<name> N.jpg", the " (2)" rule, shared name cleaning
  data/photo_sharer.dart          PhotoSharer interface + providers
  ui/select_mode.dart             ShareKind, the select-mode state, tick circles and tint
  ui/send_photos.dart             folder first (Mac), render in order, share or save
```

- `PhotoSharer` (interface, provider-overridable):
  - `Future<String?> chooseFolder()` — the Mac's folder dialog, with New Folder; null if cancelled.
  - `Future<void> share(List<File> files, String projectName)` — copies the files into a new `share-<time>` folder in the exports cache, named as in §4.2, then opens the share sheet.
  - `Future<List<String>> saveToFolder(List<File> files, String folder, String projectName)` — writes with the names of §4.2; returns the paths.
  - `Future<void> revealInFinder(List<String> paths)` — the Mac runner's `filbert/finder` channel (`NSWorkspace.activateFileViewerSelecting`).
- `SystemPhotoSharer`: `share_plus`, `file_selector`'s `getDirectoryPath`, the settings store's export folder, and the exports cache (cleared at launch).
- `PhotoSendProgress` (per project, while the screen watches it): `{done, total}` while preparing, else null.
- `galleryFileName`'s name cleaning moves into a shared helper used by both Export and M6.
- No schema change; no new `app_meta` key.

---

## 6. Testing

- **Unit:** `ShareSelection` (tick order, untick renumbering, clear, ticks of deleted photos dropped); file names (order, cleaning, the ` (2)` rule against existing files in a temp folder).
- **Widget** (fakes for `PhotoSharer` and `RenderService`): the menu item per platform and its absence without photos; entering and leaving select mode (✕, Escape, after success); numbering on tiles and list rows; taps tick instead of opening; swipe-delete and the Delete key off while selecting; the progress line, and ✕, the action and ticks waiting while it shows; a cancelled folder dialog renders nothing; each failure message.
- **Integration** (`app_flow_test.dart`):
  - One M6 flow on both platforms: a project with three photos, the first cropped by Find canvas; select mode from the menu; the third and then the first ticked; Share / Save…. The real `SystemPhotoSharer`, with the share sheet, the folder dialog and Finder recorded or answered (a test can't drive them). Checks: `<name> 1.jpg` and `<name> 2.jpg` in the ticked order, each JPEG at its photo's edited full-resolution size (the cropped one smaller than its original), select mode ended, and on the Mac Finder asked to show those two files.
- **By Brian:** the exit check (an Instagram carousel from Android; a folder on the Mac).

---

## 7. Packages

None new: `share_plus`, `file_selector` and `path_provider` are already used.

---

## 8. Platforms

| | Android | macOS | iOS (M9) | Web (M10) |
|---|---|---|---|---|
| Menu item | Share photos… | Save photos to folder… | Share photos… (same path as Android) | to decide in M10 |

---

## 9. Open items and later ideas

- Whether Instagram's carousel crop is acceptable (Brian's check); if not, an option to pad every photo to one shape (4:5, 1:1 or 1.91:1) with a white or black border.
- A reference-vs-final side-by-side image (HLD's optional M6 item), once M7 can mark the final photo.
- Long-press on a photo to start select mode on Android.
- Viewing aids on shared photos (as Export offers for one photo).
- Cancel while preparing, if large shares turn out slow on mid-range phones.
