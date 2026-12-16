# M5 Detailed Design — Print setup

Status: Implemented (2026-12-15); agreed 2026-12-15.
Parent docs: [high-level-design.md](../high-level-design.md) · [engineering-guidelines.md](../engineering-guidelines.md) · [m1-design.md](m1-design.md) · [m2-design.md](m2-design.md) · [m3-design.md](m3-design.md)

M5 lets the painter print a photo at the painting's real size, or any other, on a home printer or through a print shop. A painting larger than the paper is split across pages, with overlap, labels and marks for taping them together, and a ruler to check the printer kept the scale. **macOS only** for now; the web version gets it with M10, and Android and iOS maybe later (low priority).

**Exit criteria:** on the Mac, from a project with a physical size, print a photo at true size across several Letter or A4 pages on a home printer, tape the pages together, and measure the painting's size; save the same as a PDF for a print shop.

---

## 1. Scope

**In scope**

- **Print…** in the photo screen's menu on the Mac, opening a full-window **Print setup** screen for the photo shown (§3).
- Size modes: **true size**, **custom size**, **fit to page** (§3.2).
- Tiling across paper sizes with margins and overlap; page labels, alignment marks, an overview page, and a scale-check ruler on every page (§4).
- The **Include** checklist of Export (grid, Gray/Values/Colors, Compare), preset to what's on screen (§3.4).
- **Print…** through the Mac's print dialog, and **Save PDF…** for a print shop (§5).
- Paper size, margins and overlap remembered on the Mac (§3.5).

**Out of scope**

- Android and iOS printing (maybe later, low priority); web (M10). The code is platform-neutral, so adding them is the entry point and the platform's print call.
- Printing several photos at once (e.g. reference and painting on one sheet).
- Borderless printing, poster printers and roll paper.

---

## 2. Decisions

### Chosen by Brian (2026-12-15)

| Topic | Decision |
|---|---|
| Platforms | **macOS only** for now. Web with M10; Android and iOS possibly later, low priority. |
| Entry point | **Print…** in the photo screen's menu opens its own full-window **Print setup** screen: options on the left, a live preview of the pages on the right with the page count. |
| Viewing aids | The **Include** checklist of Export…, preset to what's on screen. A spacing grid prints at its physical size. |
| Output | **Print…** (the Mac's print dialog) and **Save PDF…** (for a print shop). |
| Remembered | **Paper size, margins and overlap** on this Mac, for every project (`app_meta`, not synced). The size always starts from the project: true size if it has a physical size, else fit to page. |
| Leave out edges (added 2026-12-15) | A **Leave out edges** amount for each of the four sides (changed in T3 at Brian's request; first one amount for all sides), that isn't printed; the rest prints at the same scale and in the same place relative to the canvas (§3.2). True size and custom size only; starts at 0 each time, not remembered. |

### Proposed and approved by Brian (2026-12-15)

| # | Topic | Proposal | Why |
|---|---|---|---|
| 1 | Paper sizes | Letter, Legal, Tabloid (11 × 17 in), A4, A3. Default Letter where the length unit is inches (m1-design §3.4), else A4. | The sizes home printers and copy shops take. |
| 2 | Orientation | **Auto**: whichever of portrait and landscape needs fewer pages (portrait on a tie), with Portrait and Landscape to override. | Fewer pages means less taping; the painter rarely cares which way the paper runs. |
| 3 | Margins | One value for all four sides. Default **0.5 in / 12 mm**, from 0.25 in / 6 mm to 2 in / 50 mm. | Most home printers can't print the outer 0.2 in or so; labels, marks and the ruler sit in the margin and need about 0.4 in. |
| 4 | Overlap | Default **0.5 in / 12 mm**, from 0 to 2 in / 50 mm; shown only when the print takes more than one page. | Enough to tape over and to hide a slightly crooked trim. |
| 5 | Page furniture | In the margins of every page: a label (**A1**: row letter, column number), "Page 3 of 12", the project's name, alignment ticks and neighbour arrows (§4.3), and the **ruler** (§4.4). | Pages can be laid out without the overview, and a mis-scaled print is caught before taping. |
| 6 | Overview page | **Optional** (Brian, 2026-12-15): an **Overview page** checkbox, on by default, remembered with the paper settings. When on, the first page of a tiled print: the whole picture with the page grid and labels over it, the print size, paper and page count, and how to assemble. Never for a one-page print. | Shows where each page goes; can be left off to save a sheet. |
| 7 | Resolution | The picture is rendered once by `RenderService`, at full resolution (8192 px limit, m2-design §5.4), embedded once in the PDF, and each page shows its part of it. No upscaling: a 16 × 20 in true-size print of a 12 MP photo is about 200 ppi. | Full quality with a PDF no bigger than the JPEG; the pages share one image. |
| 8 | Preview | Drawn by Filbert from the same layout as the PDF, with the photo's preview image (m1-design §5), so it changes as options change. Not the `printing` package's PDF preview. | Rasterising a large PDF on every change is slow; the PDF is built only for Print and Save. |
| 9 | Grid in a print | The grid is part of the picture (m2-design §3.3), so its squares scale with the print: a 2 in spacing grid is 2 in at true size. Line width follows the export rule (m2-design §3.3). | Matches what Export does; no second grid code path. |
| 10 | PDF file name | "&lt;project name&gt; print.pdf", in the folder the Mac's save dialog last used (`exportFolder`, m3-design §3.5). | Same as Save to file. |

### Deviations from the high-level design

1. **macOS only** in M5 (HLD §11 M5 said "print dialog on each platform"). (HLD updated.)
2. **Include checklist preset**: HLD §7 said Print = "grid on if it's currently shown"; M5 presets every aid that's on, like Export. (HLD updated.)

---

## 3. Print setup screen

### 3.1 Layout

- Route `/projects/:projectId/images/:imageId/print` (a page under the photo, like Crop, so the photo screen's aids and Compare stay as they were), opened from the photo screen's menu (**Print…**, between Export… and Ask AI…) or with **⌘P**; Mac only (`isDesktop`). Back returns to the photo.
- Left: an options column (340 dp). Right: the preview (§3.6). Bottom of the options: **Save PDF…** and **Print…** (filled).
- A window narrower than 720 dp puts the preview above the options.

### 3.2 Size

- **True size** (only when the project has a physical size): the picture's longer side is the canvas's longer side, as the spacing grid does (m2-design §3.3), in the project's unit. When the photo's proportions are within 0.2% of the canvas's, it prints at exactly the canvas's size (stretched by under a pixel): a crop to the canvas's shape is rounded to whole pixels, so 4:3 comes out as, say, 1378 × 1034, which would otherwise print 16 × 12.01 in and could spill onto another page (found by Brian in T3). If the photo's proportions differ from the canvas's by more than 2%, the note "Crop to the project's size for an exact fit." (the picture keeps its own proportions; the longer side matches).
- **Custom size**: width and height fields in the project's unit (or the app's, m1-design §3.9, for a project without one); they're linked to the photo's proportions, so changing one changes the other. Starts at the true size, or 8 in / 20 cm on the longer side.
- **Fit to page**: as large as fits on one page inside the margins, in whichever orientation is larger (§2 proposal 2 applies only when tiling). The resulting size is shown ("Prints at 7.5 × 10 in").
- **Leave out edges** (true size and custom size): an amount for each side (Top, Bottom, Left, Right steppers), from 0 (the default, each time the screen opens) to 2 in / 5 cm in steps of 0.125 in / 2 mm, keeping at least 1 in of picture each way (a side's stepper stops there, given the opposite side; `PrintEdges.fit` shrinks opposite sides in proportion if they'd take more). The rest prints at the same scale: for a 12 in tall picture at true size, 0.5 in leaves out the top and bottom half inch and prints 11 in. Everything printed stays where it is relative to the canvas, so the grid still matches it. Hidden for fit to page, which sets its own scale. Not remembered: it depends on the photo, not the paper.
- Sizes are shown in the project's unit, or the app's for a project without one; fit to page in the paper settings' unit.
- The printed size is shown under the choice in all modes, with the page count ("Prints 16 × 12 in · 4 pages, 2 × 2, plus the overview"; "· 1 page"); with edges left out, "Prints 7.5 × 9.5 in of 8 × 10 in (0.25 in left out on each side)", or when the sides differ "(left out: top 0.5 in, right 0.25 in)". The overview page says the same ("Left out of the picture: top 0.5 in, right 0.25 in."). The preview and the overview page show only the printed part.

### 3.3 Paper

- Paper size (§2 proposal 1; the menu gives each one's size in inches, e.g. "Letter (8.5 × 11 in)", "A4 (8.27 × 11.69 in)"), orientation (Auto / Portrait / Landscape), margins, overlap and **Overview page** (both only with more than one page). Steppers in the settings' own unit (§3.5; the app's Units setting until first saved): margins and overlap in steps of 0.125 in / 2 mm. When no page has room for the ruler: "Margins too small for the ruler."

### 3.4 Include

- The same checklist as Export… (m2-design §3.5): Grid · Gray, Values or Colors · Compare, each shown only if on, preset to checked. `ExportOptions` are reused as they are.

### 3.5 Remembered

- `app_meta.print_paper` as JSON: `{"paper": "letter", "orientation": "auto", "margin": 0.5, "overlap": 0.5, "unit": "in", "overview": true}`. Read when the screen opens; written on each change. Missing or unknown values read as the defaults (§2).

### 3.6 Preview

- The pages laid out as they will be assembled, at the scale that fits the preview area (at most 360 dp a page), each drawn by `PrintSheetPainter` exactly as it will print (§5). The overview page, when on, is shown first, apart; the assembly note below the pages. Recomputed on every change.
- The picture is the same full-size render the PDF uses (`RenderService.export` with the Include choices), decoded at 1600 px wide: rendered when the screen opens and when Include changes; the plain photo's preview stands in until it's ready. Print and Save PDF reuse it (the render service caches it).
- Above the preview: "Print at 100% (Actual size). Check the ruler on the first page."

### 3.7 Output

- **Save PDF…** and **Print…** build the PDF (`buildPrintPdf`) and hand it to `PrintService`. Save PDF… asks where first (a save dialog in the last export folder, else Documents, named "<project name> print.pdf"; the folder is remembered as Export's is), so a cancelled dialog builds nothing.
- More than 100 sheets asks first: "This print needs N pages. Save anyway?" (Print anyway?).
- While building: "Preparing pages…" with a progress bar. A failure: "Couldn't prepare the pages." Both buttons wait for a downloading original, as Export does (m3-design §6.5).
- Print… opens the Mac's print dialog once the pages are ready (§5.2).

---

## 4. Tiling

### 4.1 Layout math (`PrintLayout`, pure Dart)

- Inputs: picture size *W* × *H* (inches internally; centimetres converted), the edges left out *e*t, *e*r, *e*b, *e*l (§3.2; 0 for none), paper *P*w × *P*h, margin *m*, overlap *o*, orientation.
- With edges left out, the tiling below uses the printed part, *W* − *e*l − *e*r by *H* − *e*t − *e*b; each page's part of the picture is given in the whole picture's coordinates, starting at (*e*l, *e*t), so the PDF and the preview place the image the same way with or without it.
- Printable area *A*w = *P*w − 2*m*, *A*h = *P*h − 2*m*. Step *S*w = *A*w − *o*, *S*h = *A*h − *o*.
- Columns = 1 if *W* ≤ *A*w, else ⌈(*W* − *o*) ÷ *S*w⌉; rows likewise. Page (*r*, *c*) shows the picture from *x* = *c*·*S*w to *c*·*S*w + *A*w (clipped to *W*), and likewise down.
- The picture starts at the top-left of the first page's printable area. Last column and row may be partly blank.
- **Auto** orientation tries both and keeps the one with fewer pages; on a tie, portrait.
- Guards: overlap must leave at least 1 in / 25 mm of step; the margin must leave a printable area. The UI keeps values inside those limits. At most 100 pages: larger asks "This print needs 144 pages. Print anyway?".

### 4.2 Labels

- Rows A, B, C… (then AA, AB…); columns 1, 2, 3…; a page is "B3". In the top margin: the label (bold) on the left; "Still life · Page 5 of 12" (the project's name and the page number) on the right. The overview page, when printed, is page 1 of the count and labelled "Overview".

### 4.3 Alignment

- On a page with a neighbour to the right, short ticks in the top and bottom margins mark where the neighbour's picture begins (*o* from the right edge of the printable area); likewise for the neighbour below, in the left and right margins.
- Assembly: trim the left and top margins of each page that has a neighbour there, lay it over that neighbour so its picture edge meets the ticks, and tape. The overview page, when printed, says so in two lines (no sketch: the page grid over the picture shows the layout); the screen says it too, under the preview.
- A small arrow head with the neighbour's label ("B4") in the margin on each side that has one; the labels on the left and right read upwards. (Arrows are drawn, not text: PDF's built-in Helvetica has no arrow characters.)

### 4.4 Scale-check ruler

- In the bottom margin of every page, including a one-page print: a ruler 2 in long in eighths (inches) or 5 cm in millimetres (centimetres), with "This bar should measure 2 in. If not, print at 100%."
- With a margin below 0.4 in / 10 mm there is no room: the ruler then goes on the overview page only, if it's printed; otherwise the screen notes "Margins too small for the ruler."

---

## 5. Output

### 5.1 PDF (`PrintPdfBuilder`, `pdf` package)

- What goes on each sheet is described once, in `PrintSheets` (`lib/features/print/domain/print_sheets.dart`, built in T2): drawing instructions in inches (part of the picture, lines, rectangles, arrow heads, text). The PDF builder draws them into the PDF; `PrintSheetPainter` draws the same on screen for the preview (§3.6) and the goldens (§7), so the preview can't drift from the print.
- One `PdfDocument`; page format the paper in its orientation, in points (72 per inch). The picture is one JPEG (`RenderService`, §2 proposal 7) as one `pw.MemoryImage`, which the `pdf` package embeds once and reuses on every page; each page clips it to its printable area at the picture's offset.
- Labels, ticks and the ruler are vector drawing (Helvetica, built into PDF readers).
- Built in an isolate; a 48 MP picture is ≈ 10–20 MB of JPEG, so the PDF is about that.

### 5.2 Print…

- `Printing.layoutPdf` with the PDF and the paper in the layout's orientation, in points and without margins (they're drawn on the pages), `dynamicLayout: false` (the pages aren't laid out again if the paper is changed in the dialog); the Mac's print dialog opens with its own preview. Needs the `com.apple.security.print` entitlement (Debug and Release).
- While the PDF is built: "Preparing pages…" with a progress bar and **Cancel**. Cancel returns to the screen at once; the render and the build (in an isolate, which can't be stopped part way) finish in the background and are dropped.

### 5.3 Save PDF…

- The Mac's save dialog (`getSaveLocation`, as Save to file, m3-design §3.5), file name per §2 proposal 10.

### 5.4 Failures

- Rendering or building fails: "Couldn't prepare the pages." (OK). The print dialog fails to open: "Couldn't open the print dialog."; writing the file fails: "Couldn't save the PDF.". The print dialog cancelled: nothing said.

---

## 6. Services and providers (new)

| Piece | Role |
|---|---|
| `PrintLayout` (`lib/features/print/domain/`) | Pure tiling math (§4.1): page grid, each page's picture rectangle, orientation choice. |
| `PrintSettings` | Paper, orientation, margin, overlap, unit; JSON for `app_meta` (§3.5). |
| `PrintSettingsStore` | Reads and writes `print_paper` (`app_meta`). |
| `PrintSheets` | Layout → each sheet's drawing instructions: picture part, header, ticks, arrows, ruler, overview (§4.2–4.4, §5.1). |
| `buildPrintPdf` (`print_pdf_builder.dart`) | Sheets + the picture's JPEG → PDF bytes, in an isolate (§5.1). |
| `PrintSheetPainter` | Draws a sheet on a Flutter canvas: the preview and the goldens. |
| `PrintService` (interface) | `printPdf(bytes, name, paper size)`, `choosePdfLocation(name)`, `savePdf(bytes, location)`. `MacPrintService` prints with `printing` (T4) and saves with `file_selector`'s save dialog (T3); both dialogs can be replaced in tests. The screen's tests use a fake. |

---

## 7. Testing

| Area | Test |
|---|---|
| Layout math | Unit tests: one page, exact fit, partial last pages, overlap, auto orientation and ties, margins and overlap limits, inches and centimetres. |
| PDF | Unit tests on the built document: page count (with and without the overview) and size in points, one image object shared by all pages, and every line of text inside the sheet in Helvetica's widths. **Golden tests** of sheets (overview, a middle page, a one-page print with edges left out) drawn by `PrintSheetPainter` from the same `PrintSheets` as the PDF, without their text; they run in `flutter test` and CI. (Text left out after T4, approved by Brian: hosts draw letters differently even in the test font, so goldens made on the Mac failed on CI's Linux; what the text says and that it fits are unit-tested.) (Changed in T2, approved by Brian: rasterising the PDF with `Printing.raster` works only inside the Mac app, which is sandboxed from the goldens and isn't run by CI.) The real PDF is checked by eye in T4. |
| Preview | Golden test of the preview painter for a 2 × 2 tiling. |
| Screen | Widget tests: Print… and ⌘P on the Mac only; true size only with a physical size; custom size linked to the proportions; Leave out edges and the size line; Overlap and Overview only when tiled; Include presets; settings remembered; where the preview places the pages; Save, Print, a cancelled dialog, a failure and the 100-page question with a fake service and PDF build. No preview golden: the sheets' goldens (above) cover how pages look (changed in T3, approved by Brian). |
| Flow | **M5 flow** in `app_flow_test.dart` (macOS; skipped elsewhere): a 20 × 16 in project, a photo cropped by Find canvas, Print… from the photo menu, true size across Letter pages, Save PDF… (the save dialog answers a temp file; the render, the PDF and the write are real); the saved PDF has one Letter page per tile plus the overview, and the picture embedded once. The print dialog can't be driven by a test: Brian's print covers it. Android flows unchanged (no Print… there). |
| Manual | Brian prints a tiled true-size print on his printer, tapes it, and measures; and opens the saved PDF in Preview. |

---

## 8. Packages

| Package | Version | Use |
|---|---|---|
| `pdf` | 3.13.1 | Building the PDF (added in T2). Listed in HLD §3. |
| `printing` | 5.15.1 | The Mac's print dialog (T4). Listed in HLD §3. |

---

## 9. Open items

| Item | When |
|---|---|
| Print on Android and iOS (the system print dialog; `printing` supports both) | Low priority, unscheduled |
| Browser printing on the web | M10 |
| Several photos on one sheet; borderless and roll paper | Unscheduled |
