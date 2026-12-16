# M5 Tasks — Print setup

Design: [m5-design.md](m5-design.md) · Rules: [engineering-guidelines.md](../engineering-guidelines.md)

Each task is roughly one PR. Workflow per task: short plan → approval → implement → tests pass and `flutter analyze` clean → tick the box. Tasks are listed in dependency order; "Depends on" names the tasks that must be merged first.

## Before starting

Nothing to set up. For T4 and T5: a printer the Mac can print to, Letter or A4 paper, tape and a tape measure.

## Tasks

- [x] **T1 — Print layout and settings**
  - `lib/features/print/domain/`: `PrintLayout` (§4.1: page grid, each page's picture rectangle, auto orientation, limits), paper sizes, `PrintSettings` with JSON (including the optional overview page); `PrintSettingsStore` on `app_meta.print_paper` (§3.5).
  - *Done when:* unit tests cover the cases in §7 (layout math) and the settings' JSON, defaults and unknown values.
  - Depends on: —
  - *Result:* `lib/features/print/domain/`: `PaperSize` (Letter, Legal, Tabloid, A4, A3, in inches), `PrintSettings` (defaults by unit: Letter and 0.5 in, or A4 and 12 mm; margin and overlap clamped to their limits; JSON per §3.5 with `overview`), `PrintLayout` (columns and rows, each page's part of the picture, auto orientation with portrait on a tie, `fitToPage`, the 1 in minimum step, `maxPages` 100, sheet count with or without the overview; row labels go on past Z as AA). With the limits as chosen, the overlap never needs reducing; the guard stays for safety. `PrintSettingsStore` on `app_meta.print_paper`, with a damaged value reading as the defaults. HLD §7, §8.5 and §11 updated (Mac only; Include like Export). 23 new tests; 895 pass. Also: three `*.g.dart` provider hashes left stale by earlier changes were regenerated.

- [x] **T2 — PDF pages**
  - `PrintLayout` leaves out edges (§3.2, §4.1; added 2026-12-15). Add `pdf`. `PrintPdfBuilder` (§5.1): the optional overview page, tiled pages with labels, alignment ticks, neighbour arrows and the ruler (§4.2–4.4), the picture embedded once; built in an isolate.
  - *Done when:* unit tests check page count, page size and the single shared image; golden images of an overview, a middle page and a one-page print (macOS, §7).
  - Depends on: T1
  - *Result:* `PrintLayout` leaves out edges (`edge`, at most leaving 1 in printed; parts stay in the whole picture's coordinates). `PrintSheets` describes each sheet once as drawing instructions in inches: the picture part, the header ("B2" left; "Still life · Page 6 of 10" right), ticks where a neighbour's picture begins, arrow heads with neighbour labels, the 2 in / 5 cm ruler (tiles only with a margin ≥ 0.39 in), and the optional overview (what prints, edges left out, how to assemble, the picture with the page grid). `buildPrintPdf` draws them with `pdf` 3.13.1 in an isolate, the JPEG embedded once; `PrintSheetPainter` draws the same in Flutter for goldens and T3's preview. Goldens are of the painter, not the rasterised PDF (approved change, §7). 20 new tests and 3 goldens; 915 pass.

- [x] **T3 — Print setup screen**
  - Route and **Print…** in the photo menu (Mac only). Size modes and Leave out edges (§3.2), paper (§3.3), Include (§3.4), remembered settings, the preview (§3.6); **Print…** and **Save PDF…** call a `PrintService` (§6), faked until T4.
  - *Done when:* widget tests per §7; checked on the Mac by Brian for layout and feel. (No preview golden: approved T3 change, §7.)
  - *Result:* Print… and ⌘P open `PrintScreen` under the photo (Mac only). Size modes, Leave out edges for each side (`PrintEdges`; changed from one amount at Brian's request), the size line, paper settings (paper sizes shown in inches; remembered), Include, and the preview of every sheet drawn by `PrintSheetPainter` over the same full-size render the PDF uses. `PrintService` with `MacPrintService`: Save PDF… works (save dialog, export folder remembered); Print… waits for T4. True size snaps to the canvas when the photo's shape is within 0.2% (§3.2; found in Brian's check). 21 widget tests; 940 pass. Checked on the Mac by Brian.
  - Depends on: T1, T2

- [x] **T4 — Print and Save PDF on the Mac**
  - Add `printing`; `PrintingPrintService` (§5.2–5.4) with the print entitlement; progress and Cancel while the pages are built.
  - *Done when:* Print… opens the Mac's print dialog with the pages and Save PDF… writes the file; checked by Brian printing a one-page fit-to-page print and opening a saved PDF.
  - *Result:* `printing` 5.15.1 and `com.apple.security.print` (Debug and Release). `MacPrintService.printPdf` opens the Mac's print dialog with the paper in points, no margins, no re-layout; `canPrint` is gone. Cancel next to "Preparing pages…" drops the run. Separate messages when the print dialog or the file write fails. 4 new tests; 943 pass. Checked on the Mac by Brian.
  - Depends on: T3

- [x] **T5 — M5 flow and wrap-up**
  - M5 flow in `app_flow_test.dart` on macOS (§7); docs updated with what was built (HLD §8.5, §11).
  - *Done when:* all flows pass on the emulator and on macOS; Brian prints a tiled true-size print, tapes it and measures it (exit criteria).
  - Depends on: T4
  - *Result:* The M5 flow (macOS; skipped on Android) makes a 20 × 16 in project, adds a photo cropped by Find canvas, opens Print… from the photo menu, checks true size ("Prints 20 × 16 in · 6 pages, 2 × 3, plus the overview": the crop snaps to the canvas), and saves the PDF through the real render and build; the file has 7 Letter pages and one embedded picture. All flows pass on macOS (5) and on the emulator (4, M5 skipped); 943 unit tests pass. Docs: HLD §8.5 (printing as built), §11 M5 built; m5-design status and §7. Exit check passed 2026-12-15: Brian printed a true-size photo across several pages on the Mac, taped them and measured, and saved the PDF.

## Notes and later ideas

- Printing on Android and iOS (low priority) and in the browser (M10): the domain and the PDF builder are platform-neutral; each needs the menu entry and its platform's print call.
