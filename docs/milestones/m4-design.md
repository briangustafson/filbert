# M4 Detailed Design — Ask AI (hand-off)

Status: Implemented (2026-12-04); agreed 2026-12-02.
Parent docs: [high-level-design.md](../high-level-design.md) · [engineering-guidelines.md](../engineering-guidelines.md) · [m1-design.md](m1-design.md) · [m2-design.md](m2-design.md) · [m3-design.md](m3-design.md)

M4 lets the painter ask an AI about a photo: pick a built-in prompt or one of their own, choose what goes with it, and hand the photo and prompt to the Claude or ChatGPT app (or any other) through the share sheet. Filbert never talks to an AI itself; answers stay in the AI app. Android and macOS, in one phase.

**Exit criteria:** on the phone, from a progress photo, send a built-in prompt with the reference included to the Claude or ChatGPT app; save a prompt of your own, and see it on the Mac after sync; from the Mac, hand the same off through the share menu or the browser.

---

## 1. Scope

**In scope**

- **Ask AI…** on the photo screen, about the photo shown (§3).
- About six built-in prompts, and the user's own prompts, which are synced (§4).
- Include options: the reference photo, the project's start notes, its size or ratio (§3.2).
- Hand-off: the share sheet on Android, the share menu or the browser on the Mac, with the prompt always copied to the clipboard (§5).
- An `AiProvider` interface with one implementation, `HandoffAiProvider`, so an API-key mode can come later (§6).

**Out of scope**

- **Pasting the AI's answer back** into the project (HLD §8.3 step 4): dropped by Brian (2026-12-02); a later idea.
- **Viewing aids on the sent photos** (HLD §8.3's Include checklist): dropped by Brian (2026-12-02). Photos go as they are, with their crop.
- Hiding the built-in prompts; asking about several progress photos at once; an API-key mode (HLD §12); iOS and web (M9, M10).

---

## 2. Decisions

### Chosen by Brian (2026-12-02)

| Topic | Decision |
|---|---|
| Entry point | **Ask AI…** in the photo screen's menu, about the photo shown. |
| Prompts | About six **built-in** prompts (wording in §4.1, to be reviewed), not editable and not hidable; the user's **own prompts**, add, edit and delete, shared by all projects and **synced**. |
| Include | The **reference** (on by default unless the photo is the reference), **start notes** (on if any), the project's **size or ratio**. No viewing aids: photos go as they are, with their crop. |
| Hand-off | **Android:** share sheet with the photos and the text. **Mac:** the share menu, plus **Open Claude** / **Open ChatGPT**, which save the photos to a folder the user picks and open claude.ai or chatgpt.com. **Both:** the prompt is always copied to the clipboard too. `share_plus` (approved for M8 in M3) is added. |
| Answers | **Not brought back** in M4. |
| Shape | Android and macOS, one phase; `AiProvider` with the hand-off implementation only. |

### Proposed and approved by Brian (2026-12-02)

| # | Topic | Proposal | Why |
|---|---|---|---|
| 1 | The prompt text | Picking a prompt puts its text in an **editable box**; edits apply to this send only, and **Save as my prompt** keeps them. One box covers both "pick" and "write your own". | No separate "custom prompt" screen to learn; a built-in can be tweaked once without making a copy. |
| 2 | Managing own prompts | In the Ask AI sheet itself: **My prompts** in the same list as the built-ins; each has Edit and Delete (long press, or a ⋯ button on the Mac). No Settings page. | Prompts are found where they're used. |
| 3 | Photo size | The **2048 px preview** the photo screen already renders (m1-design §5), as JPEG. | AI apps scale images down to about this anyway (Claude to ~1568 px); a full-size original is slow to share and may hit upload limits. The preview is usually cached already. |
| 4 | Prompt sync conflicts | **Newest wins without a prompt**, like view prefs (m3-design §6.4). A prompt deleted on one device and edited on another stays deleted. | Rewording a prompt on two devices offline is rare and low-stakes; it isn't worth the Conflicts screen. |
| 5 | Order of photos | The photo asked about first, then the reference; the text names them ("The first image is…"). | AI apps keep attachment order, so the text can refer to them. |

### Deviations from the high-level design

1. **No Paste AI response** (HLD §8.3 step 4, §11 M4). (HLD updated.)
2. **No viewing aids** on the photos sent (HLD §8.3 step 1–2, §11 M4). (HLD updated.)
3. **No `ShareService`** yet (HLD §8.2): the hand-off uses `share_plus` directly inside `HandoffAiProvider`; a general share service comes with M6 when there is a second user.

---

## 3. Ask AI sheet

### 3.1 Layout

The photo screen's menu gains **Ask AI…** (after Export…). It opens a sheet (adaptive: bottom sheet on the phone, dialog on the Mac, as Export… does) with, top to bottom:

1. **Prompt list:** built-ins first, then **My prompts** (alphabetical), each a one-line title. Tapping one selects it and fills the text box. The first built-in is selected when the sheet opens.
2. **Text box:** the selected prompt's text, editable (multi-line, grows to ~6 lines, then scrolls). A **Save as my prompt** button appears once the text differs from the selected prompt; it asks for a title (prefilled from the selected prompt's) and adds a new own prompt.
3. **Include:** checkboxes for *Reference photo*, *Start notes*, *Size* (§3.2), each shown only when it applies.
4. **Send** (Android: **Share…**; Mac: **Share…**, **Open Claude**, **Open ChatGPT**). Under it, one line: "The prompt is also copied, in case the app leaves it out." (the Mac's line is in §5.3).

Editing an own prompt (proposal 2) opens a small dialog with Title and Text, Save and Delete. Deleting asks first (engineering guidelines).

Decided in T4:

- Each own prompt has an **edit icon** on both platforms (rather than a long press on Android, which is easy to miss).
- Picking another prompt **replaces the text box** without asking; edits are for one send, and Save as my prompt keeps them.
- Deleting the selected prompt selects the first built-in again.
- The prompt list, text box and Include scroll together; the send buttons stay pinned at the bottom.
- While the previews render, the buttons give way to "Getting the photos ready…"; a failure shows in the sheet, as in Export.

### 3.2 Include options

| Option | Shown when | Default | Adds |
|---|---|---|---|
| Reference photo | the project has a reference and it isn't the photo shown | on | the reference's preview as the second image |
| Start notes | the project has start notes | on | the notes, quoted (§4.2) |
| Size | the project has a size or ratio | on | "The painting is 16 × 20 in." or "…has a 4:5 ratio." |

The choices aren't remembered between sends (a later idea if they turn out to be changed often).

---

## 4. Prompts

### 4.1 Built-in prompts (draft wording, for Brian to edit)

Each has a title (shown in the list) and a text (sent). In `lib/features/ai/domain/builtin_prompts.dart`, with stable ids so they can be renamed later without breaking anything.

| Title | Text |
|---|---|
| Critique my painting | This is a photo of my oil painting in progress. Give me an honest critique: what's working, what isn't, and the two or three changes that would improve it most. |
| Check values | Compare the values (lights and darks) in my painting with the reference. Where are they off, and which areas should I make lighter or darker? |
| Check drawing | Compare the drawing and proportions in my painting with the reference. Point out shapes, angles, or placements that are off, and say where. |
| Check color | Compare the colors in my painting with the reference. Which areas are off in hue, saturation, or temperature, and how would you mix them closer in oils? |
| What next? | I'm partway through this painting. What should I work on next, and in what order? |
| Finishing touches | I think this painting is nearly done. What finishing touches would you suggest, and is there anything I should leave alone? |

The three that compare need the reference; when it isn't included, they're still offered (the user may attach one by hand), but a line under the text box says "This prompt compares with the reference."

### 4.2 The text sent

`AiPromptComposer` (pure Dart, unit-tested) builds it from the text box and the include options:

```
<text box>

The first image is my painting. The second image is the reference photo.
The painting is 16 × 20 in.
My notes on this painting: "<start notes>"
```

Only the lines that apply are added; with one image the line reads "The image is my painting." When the photo shown *is* the reference, it reads "The image is my reference photo." Nothing else (no app name, no ids) goes into the text.

### 4.3 Own prompts: data

New Drift table `prompts` (schema 4, migration and migration test):

| Column | Notes |
|---|---|
| `id` | UUIDv7 |
| `title` | Shown in the list; not empty |
| `body` | The prompt's text, sent; not empty (`body`, since Drift's column builder is named `text`) |
| `createdAt`, `updatedAt`, `updatedByDeviceId`, `deletedAt` | As every record (engineering guidelines, Data) |

`PromptRepository` (`lib/features/ai/data/`): `watchAll()` (live ones, by title ignoring case), `create(title, text)`, `update(id, title, text)`, `delete(id)` (tombstone; no restore, since nothing offers Undo). Title and text are trimmed; blank ones are refused. Built-ins are not stored.

### 4.4 Own prompts: sync

A new record kind in `packages/sync_engine`: JSON `kind` `prompt`, file name `prompt-<id>.json` (m3-design §5, §6.2), fields `title` and `text` (the table's `body`). A prompt belongs to no project, so it never waits for one. `DriftLocalStore` reads and writes the table, and saving a prompt triggers a sync like any other change.

- **Conflicts** follow proposal 4: edited on two devices, the newer `updatedAt` wins with no conflict card, as for view prefs. Deleted on one and edited on the other, it **stays deleted**, even when the edit is newer (decided in T3).
- **Older builds** skip `prompt-` files, since they don't know the file name, and keep syncing everything else. They also move their changes token past them, so after updating they wouldn't see those prompts until each changed again. So the changes token is saved with the record kinds the pass knew (`changes_page_token_kinds` in `app_meta`); a build that knows a kind not in that list starts its next pass from a full listing, once (decided in T3). Files already synced are only listed, not read again.

---

## 5. Hand-off

### 5.1 Steps (both platforms)

1. Render (or reuse) each image's 2048 px preview (proposal 3) and copy it into a temp folder as `filbert-1.jpg`, `filbert-2.jpg` (painting, then reference), so the AI app sees plain names.
2. Compose the text (§4.2) and copy it to the clipboard.
3. Hand off (below). The sheet closes when the hand-off has been started; Filbert can't know what the user does in the other app. (On Android the share sheet reports back once an app is picked or it's dismissed, so the Ask AI sheet stays behind it until then.)
4. Temp files are cleared at the next launch. Each send gets its own folder, `ai-<time>/` under the exports folder, so an app still reading the last send isn't disturbed; they're cleared with the exports (m2-design §5.4) (decided in T5).

### 5.2 Android

`share_plus`'s `SharePlus.instance.share(ShareParams(files: …, text: …))`: the system share sheet, where the user picks the Claude or ChatGPT app or any other. Some apps take only the images; the clipboard copy covers that. The Claude Android app is one of them (checked in T5): the photos arrive, and the prompt is pasted.

### 5.3 macOS

- **Share…** opens the system share menu (`share_plus`, `NSSharingServicePicker`) with the images and text, anchored to the button. What it lists depends on the apps installed. Checked in T6: with the Claude Mac app installed, it does not appear in the menu (AirDrop, Mail, Messages, Photos, Reminders did), so on the Mac the AI hand-off is Open Claude / Open ChatGPT.
- **Open Claude**: the photos go on the clipboard as files (the Mac runner's `filbert/clipboard` channel, `NSPasteboard`) and `url_launcher` opens `https://claude.ai/new?q=<prompt>`, which fills in the prompt without sending it; the user presses ⌘V to attach the photos, then Send. The line under the buttons says so. Tried in T6: one paste attaches both photos on claude.ai and chatgpt.com, but text on the clipboard with them is dropped, hence the link.
- **Open ChatGPT**: chatgpt.com's `?q=` sends at once, before the photos could be added, so a folder dialog (`file_selector`'s `getDirectoryPath`) picks where the photos are saved, every time: the sandbox only lets Filbert write to a folder picked in this session, and keeping it across launches would need security-scoped bookmarks. It starts in the last folder used (app_meta `ai_handoff_folder`), or Downloads. The photos are saved as `filbert-1.jpg`, `filbert-2.jpg` over the last hand-off's (a higher number left by a bigger one is removed), the prompt is copied, and `https://chatgpt.com/` opens; the Finder is not opened. Cancelling the dialog sends nothing and leaves the sheet open.
- On the Mac the line under the buttons reads "Open Claude fills in the prompt: press ⌘V there to add the photos. Share… and Open ChatGPT copy the prompt." (decided in T6).

---

## 6. Services and providers (new)

| Service | Responsibility |
|---|---|
| `PromptRepository` | Own prompts (§4.3) |
| `AiPromptComposer` | The text sent (§4.2); pure |
| `AiRequest` | Text plus image files, in order |
| `AiProvider` / `HandoffAiProvider` | `targets` (the platform's: share on Android; share, Claude, ChatGPT on the Mac) and `send(AiRequest, {target, anchor})`: copies the text and shares (the Mac's menu points at the button's `anchor`), or on the Mac copies the photos and opens claude.ai with the prompt, or saves them to a folder and opens chatgpt.com (§5.3); false if the user cancelled the folder dialog. A later `ApiKeyAiProvider` would return an answer instead (HLD §8.3) |

All behind providers, overridden by fakes in widget tests (engineering guidelines, Testing).

---

## 7. Testing

| What | How |
|---|---|
| Composer | Unit tests for every include combination, the reference-is-the-photo case, quoting of notes |
| Prompts | Repository tests on an in-memory database; migration test v3 → v4 |
| Sync | Round trip of the `prompt` kind in `RecordCodec`; the shared multi-device scenarios gain prompt cases (created on one device, edited on both offline → newest wins, deleted vs edited) |
| Sheet | Widget tests with a fake `AiProvider`: defaults, include visibility, editing and saving a prompt, edit and delete, what `send` receives |
| Hand-off | `HandoffAiProvider` with the share and URL calls behind a small platform interface, faked; a manual check on Brian's phone with the Claude and ChatGPT apps (the emulator has neither), and on the Mac |
| Integration | `app_flow_test.dart` gains an M4 flow: open a photo, Ask AI with the reference, check what the hand-off got; a prompt saved on one device reaches the other through the fake remote. Built as one two-device flow with the real `HandoffAiProvider` and its platform calls recorded, so it checks the files and text that leave Filbert (T7) |

---

## 8. Packages

| Package | Use | Task |
|---|---|---|
| `share_plus` | Share sheet (Android) and share menu (Mac); version checked in the task | T5 |

`file_selector` and `url_launcher` are already in the app.

---

## 9. Open items

| Item | When |
|---|---|
| ~~Do the Claude and ChatGPT Mac apps appear in the macOS share menu?~~ The Claude app doesn't (§5.3) | T6 |
| ~~Later ideas~~ Carried to HLD §12: paste the AI's answer into the project (with M7's notebook); viewing aids on sent photos; remember the include choices; several progress photos in one ask; an API-key mode | After M4 |
