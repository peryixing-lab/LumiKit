<p align="center">
  <img src="./docs/banner.png" alt="LumiKit" width="100%" />
</p>

<h1 align="center">LumiKit (集萤)</h1>

<p align="center">
  <strong>HarmonyOS Native, Local-First Personal Tool Workbench · PDF / Compression / Table Analytics / Material Packs / Ecosystem Sync</strong>
</p>

<p align="center">
  <a href="./README.md">简体中文</a> · <strong>English</strong>
</p>

<p align="center">
  <a href="https://appgallery.huawei.com/app/detail?id=com.lovexjy.LumiKit&channelId=SHARE&source=appshare"><img src="https://img.shields.io/badge/AppGallery-Huawei%20AppGallery-CF0A2C?style=flat-square" alt="Huawei AppGallery" /></a>
  <a href="https://github.com/peryixing-lab/LumiKit/releases/latest"><img src="https://img.shields.io/github/v/release/peryixing-lab/LumiKit?style=flat-square&label=Release&color=2563EB" alt="Latest Release" /></a>
  <img src="https://img.shields.io/badge/HarmonyOS-API%2026%20%C2%B7%20Zero%20Network-111111?style=flat-square" alt="HarmonyOS API 26 Zero Network" />
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-MITNC--1.0-blue.svg?style=flat-square" alt="MITNC-1.0" /></a>
</p>

<p align="center">
  <a href="https://appgallery.huawei.com/app/detail?id=com.lovexjy.LumiKit&channelId=SHARE&source=appshare"><strong>Download on Huawei AppGallery</strong></a> ·
  <a href="#ui-preview">UI Preview</a> ·
  <a href="#what-can-this-workbench-do">Core Features</a> ·
  <a href="#installation-and-usage">Installation</a> ·
  <a href="#building-and-testing-from-source">Build from Source</a> ·
  <a href="#project-structure">Project Structure</a> ·
  <a href="#license">License</a>
</p>

---

> A HarmonyOS native, local-first personal tool workbench—bringing PDF tools, image compression & transcoding, table analytics, item inventory, local forms, developer converters, and "Material Packs" onto your phone, tablet, and 2in1 device with zero network permissions and zero clutter.

Handling everyday temporary files, images, spreadsheets, and quick developer snippets often means bouncing between seven or eight different apps and websites:

- Combining screenshots into a PDF, shrinking photos to fit upload size limits, or cleaning CSV / XLSX sheets into charts makes you worry about leaking sensitive files to third-party web tools;
- Tracking item warranties, collecting local form responses, or assembling document checklists for applications often lacks an offline tool that checks missing items and exports cleanly named files in bulk;
- Developers checking JSON, computing SHA-256 hashes, diffing text line by line, or encoding Base64 just want an instant, native on-device utility.

**`LumiKit`** is built natively for **HarmonyOS (SDK `26.0.1`)**, requests no network, broad storage, or background clipboard permissions, and supports local on-device workflow integration with [LexiNote](https://github.com/peryixing-lab/LexiNote) (`1.2.0+`) and [LexiGlow](https://github.com/peryixing-lab/LexiGlow) (`1.3.0+`).

---

## UI Preview

<p align="center">
  <img src="docs/screenshots/phone-home.jpg" width="210" alt="LumiKit Home" />
  <img src="docs/screenshots/phone-tools.jpg" width="210" alt="LumiKit Tools" />
  <img src="docs/screenshots/phone-profile.jpg" width="210" alt="LumiKit Settings" />
</p>

---

## What Can This Workbench Do?

| Module | Core Capabilities |
| :--- | :--- |
| **App Shell & Navigation** | Four main tabs (Home / Tools / History / Me), search across `28` tools plus unified search for files, items, and forms; adaptive phone bottom bar and tablet/2in1 top bar; gradual-blur title bar and `ImmersiveMaterial` floating dock; Light/Dark/System themes & Reduce Motion; built-in "User Guide" on Tools page and `9` searchable categories under "Me → User Manual" |
| **PDF Tools** | Native PDF Kit preview, structural merge, page-by-page split, specific-page extraction, export to PNG, images to A4 PDF, image-based compression with target size control, thumbnail reorder/rotate/delete, text watermarks, handwritten signatures, password protection, and cancellation |
| **Image & Format Conversion** | Independent compression for up to `20` static images (JPEG / WebP, quality/max-width/target-size, preserves originals); batch image resize/quality transcoding; CSV ↔ JSON, TXT ↔ Markdown (plain text) |
| **Material Packs & Shared Workspace** | Create personal document checklists, verify format & size per item, and save unbound checklist templates; one-tap export of renamed copies, system share, ZIP packaging, or image/PDF merge; workspace supports multi-select, tag/collection organization, trash recovery, and filtering by "Original / Intermediate / Final Deliverable" |
| **Item Inventory** | Full CRUD, custom categories, brand & model, price, purchase & warranty dates, loan/return tracking, archiving, attachment reuse, camera/OCR receipt scanning to autofill fields, and local warranty/return calendar reminders |
| **Local Forms** | `9` field types (required flag, default value, help text, drag/button reordering), `3` template types, auto-drafts, separate design and submission modes, plus export to JSON Schema / CSV templates / CSV & JSON responses / blank & filled PDFs |
| **Developer Utilities** | JSON validate/format/minify, UTF-8 Base64, URL encode/decode, sec/ms timestamps, SHA-256, UUID, HEX / RGB / HSL, line-by-line Diff, regex matching, and native Markdown preview, using system-secure `PasteButton` for explicit paste |
| **Table Analytics** | Background CSV / XLSX parsing, paginated preview, sorting & filtering, null/duplicate cleanup, numeric stats & grouping, `4` chart types with `1200 × 900` PNG export, cleaned/grouped export, and saved analysis projects |
| **Ecosystem Integration** | Local integration with LexiNote & LexiGlow: turn OCR text into bidirectional notes or send to Reading Companion; organize data analyses, item records, and form responses into LexiNote notes with jump-back links to LumiKit |
| **Local Storage & Full Backup** | Serial atomic commits via HarmonyOS RDB and Preferences with interrupt recovery; `.lumibak` full backup covers workspace file entities, material packs, checklist templates, collections, workflow presets, and trash with CRC32 verification |

> **Privacy Boundary**: The app requests no network, broad storage, or passive clipboard permissions; all data stays on-device by default, developer text drafts are off by default, and activity logs can be disabled at any time.

---

## Release History

- **[2.0.0](docs/releases/2.0.0.md)** adds document scanning, PDF watermarks, handwritten signatures, password protection, automatic file conversion for Material Packs, home screen widgets, and shortcuts. LexiNote 2.1 can insert scans and OCR results into the current note. Send scans in batches of up to eight attachments. Repeated syncs preserve annotations outside the sync markers.

- **`1.3.0 · Materials Ready, Delivered in One Go`**: Adds integration with LexiNote (`1.2.0+`) / LexiGlow (`1.3.0+`), adds "Material Packs" and unbound checklist templates, supports batch file export/system share (temp cache can be cleared via "Me → Clear Temp Cache") and ZIP packaging, workspace batch filtering and deliverable role classification, global file search across tags & collections, and full backup inclusion for material packs and templates. See [1.3.0 Release Notes](docs/releases/1.3.0.md) (planned `1.3.1` batch OCR and full-text search are not included in this version).
- **`1.2.0 · Small Tasks, Done in One Go`**: Adds standalone "Image Compression", home-screen "Submit Materials" and "Screenshots to PDF" quick workflows with preset reuse, rename mapping, delete protection, and receipt OCR entry assistance. See [1.2.0 Release Notes](docs/releases/1.2.0.md).

<details>
<summary>Expand: Full 1.3.0 & 1.2.0 Changelog and Key Technical Boundaries</summary>

### Detailed Release Changes

- **1.3.0**:
  - Integration with LexiNote & LexiGlow: OCR text can generate bidirectional notes or be sent to Reading Companion; data analytics, item inventories, and form responses can be organized as LexiNote notes with return links to LumiKit.
  - Material Packs & Delivery: Item-by-item file association with missing-item/format/size checks; batch export, system share, ZIP packaging, or image/PDF merge creates copies named after checklist items while preserving originals; auto-numbering for duplicate names; supports long-press multi-select, select-all in current filter, batch tagging/collections, trash recovery, and Original/Intermediate/Final Deliverable filtering; sharing into LumiKit from other apps lets you pick the processing goal first; full backup shows local generation and export status separately, allowing continued export of the generated backup even after cancelling.
- **1.2.0**:
  - Standalone "Image Compression" processes up to 20 static images and skips images that cannot be reduced further; file tools retain non-sensitive parameters and page-order drafts (passwords, recognized text, and pasted text are excluded from resume history; text conversions require re-entering text).
  - Guided workflows progress along "Select → Generate → Organize → Size Check → Share" (outputs failing size targets are not marked as Final Deliverable); trash requires permanent deletion to reclaim space; receipt OCR only fills empty fields after user verification and does not infer warranty periods.

### Key Technical Boundaries (1.3.0)

- **Material Packs & Batch Limits**: Up to 30 material packs, 20 items per pack, and 30 checklist templates (checks only validate user-entered format/size rules; templates store no file paths; unbinding or deleting a checklist never deletes original files); up to 100 files per batch and `500 MB` total per export/share/archive; partial failures report success counts and reasons while keeping originals, and switching workspace filters clears current selection; shared renamed copies reside in temporary cache for asynchronous reading by system receivers.
- **PDF Capabilities**: Merging uses native structural insertion; because the SDK does not copy links or annotations, source files containing annotations are rejected to prevent silent loss; splitting/extracting preserves selected page structure. PDF image compression supports up to 200 pages and up to 4 quality/dimension passes, outputs a static unencrypted copy, and rejects output if size does not decrease; page organizer supports up to 200 pages.
- **Image, Table & Text Limits**: Image decoding and HEIC support depend on device capabilities; WebP/JPEG encoding uses system Image Kit. Import limit is `100 MB`, text `4 MB`, CSV `20,000 rows / 100 columns`; CSV preserves strings and leading zeros, JSON-to-CSV accepts only flat object arrays (nested structures rejected), and form CSV exports prepend a safe prefix to potential formula cells. XLSX raw file limit is `20 MB` (`12 MB` per internal entry / `32 MB` total uncompressed / up to `30` sheets), extracted via fixed-buffer decompression and CRC verification without expanding file paths, reading cached formula values without evaluating formulas; XLS, Office-to-PDF, XML → JSON, and PDF text editing are not supported.
- **OCR, Item Reminders & Forms**: Image OCR relies on Core Vision Kit (emulator service exceptions are not counted as successes); item warranty/return system reminders schedule only at 9:00 AM on future dates and stay synced with edits, returns, archiving, and deletions; forms are local-only (no cloud surveys or online collection), retain the most recent unfinished draft, and form PDF exports support up to `150` fields / `30,000` characters / `40` pages.
- **Full Backup (`.lumibak`)**: File entities capped at `1 GB` (metadata capped at `4 MB`, backward-compatible with legacy JSON backups), verified entry-by-entry via CRC32, prompting repair on missing attachments; restore replaces the modules covered by the backup and automatically saves a pre-restore snapshot; developer drafts, system reminder IDs, and task states are excluded from backups.
- **Device Verification Note**: Picker authorization, system sharing, reboot persistence, PDF / Image Kit behavior, external keyboards, foldables, freeform windows, and long-term memory behavior require physical-device verification; unit tests do not substitute for real-device testing.

</details>

---

## Installation and Usage

- **Huawei AppGallery (Recommended)**: Download the official signed release directly from [Huawei AppGallery · LumiKit](https://appgallery.huawei.com/app/detail?id=com.lovexjy.LumiKit&channelId=SHARE&source=appshare).
- **GitHub Releases**: You can also visit [Releases](https://github.com/peryixing-lab/LumiKit/releases/latest) for release notes and archives.
- **Ecosystem Integration**: Install alongside [LexiNote](https://github.com/peryixing-lab/LexiNote) (`1.2.0+`) and [LexiGlow](https://github.com/peryixing-lab/LexiGlow) (`1.3.0+`) to enable local cross-app workflows on your device.

---

## Building and Testing from Source

Open the repository root in **DevEco Studio**, wait for sync to complete, and run `entry` (targets HarmonyOS SDK **`26.0.1`** and supports **`26.0.0`**; public configs contain no personal signing info—configure your personal debug signing under **Project Structure → Signing Configs** before building, and never commit certificates or local paths):

```sh
./scripts/build.sh
./scripts/test.sh
```

- **Build Artifacts**: Output to `entry/build/default/outputs/default/` (`entry-default-signed.hap` when signing is configured, otherwise `entry-default-unsigned.hap`); defaults to `/Applications/DevEco-Studio.app` (overridable via `DEVECO_APP_PATH`), and the test script accepts `LUMI_NODE_BIN` to specify Node.js.
- **Automated Test Coverage**: `./scripts/test.sh` uses SDK stubs to verify developer utilities, CSV handling, item forms, PDF layout, RDB transactions and write-queue recovery, workbench flows, image compression, material packs, metadata search, batch delivery, renamed copies, cancellation, and backup export boundaries.

---

## Project Structure

| Path | Description |
| :--- | :--- |
| [`entry/src/main/ets/pages/Index.ets`](entry/src/main/ets/pages/Index.ets) | Four main tab shells, navigation, and feature wiring |
| [`components`](entry/src/main/ets/components) | Unified icon system and system-material navigation components with graceful fallback |
| [`core`](entry/src/main/ets/core) | Tool registry, RDB / Preferences storage, file manager, and import/export |
| [`features`](entry/src/main/ets/features) | `workbench` / `developer` / `files` / `inventory` / `forms` / `analytics` feature modules |
| [`resources/base`](entry/src/main/resources/base) · [`resources/dark`](entry/src/main/resources/dark) | Blue-white and deep-blue theme visual resources |
| [`docs/brand/LumiKit-1024.png`](docs/brand/LumiKit-1024.png) | `1024 × 1024` app icon (editable SVG included in media resources) |
| [`scripts/`](scripts/) | `build.sh` and `test.sh` build and verification scripts |

---

## License

This project is licensed under [MITNC-1.0](LICENSE). Original licenses of third-party dependencies and system components remain unaffected.

The license excludes Anthropic and the other parties defined in Section 2. Redistributors must retain the copyright and permission notices and Section 2.
