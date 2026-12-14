# Work Status — ConCopy

Note November 24, 2026 — multi-image batch paste resolved on branch `fix/batch-paste-multi-images`:
1. **Multi-Image Batch Paste**: In `PasteInjector.copyBatchToPasteboard`, when all selected clips are of type `.image`, instead of concatenating OCR text (`clip.plainText`), images are exported temporarily via `FilePasteExporter` and registered as native `NSURL` file objects (`writeObjects`) onto the system pasteboard.
2. **Compatibility**: Enables simultaneous multi-image pasting into Finder, chat apps (Telegram, Slack, Messages), Keynote, Pages, Word, etc. Text concatenation is preserved when the selection contains text or mixed types.
3. **Verification & Tests**: Added unit test `testBatchPasteMultipleImagesWritesFileObjects` in `Phase4Tests`. Verifications: `swift build` ok, `swift build -c release` ok (zero warnings), `swift test` 228 tests / 1 skipped / 0 failures.

Updated on **November 27, 2026**. This file summarizes the verified working tree state for developers continuing development. Architectural constraints remain in [AGENTS.md](AGENTS.md); version history is maintained in [CHANGELOG.md](CHANGELOG.md).

Note November 30, 2026 — keyboard arrow navigation in the Move-to-List sheet (`MoveToListSheetView`):
1. **Arrow keys (↑/↓, keyCodes 126/125)**: move a keyboard highlight through the options (All, Favorites, Snippet, up to 7 lists).
2. **Return/Enter (keyCodes 36/76)**: activate the highlighted option; maps to `assignMovingClipToAll()` (row 0), `assignMovingClip(toOptionIndex: 1)` (Favorites), or `assignMovingClip(toOptionIndex: highlightedIndex)` (Snippet / lists).
3. **Visual focus**: `ConCopyTheme.Rows.selectedBorder` overlay on the highlighted row, distinct from the existing `selectedBackground` (current clip state).
4. Existing ⌘/⌘⌥ `A` and `1..9` shortcuts and `ESC` remain unchanged. Handled in the existing `NSEvent.addLocalMonitorForEvents` in `onAppear`.
5. **Verification**: `swift build`, `swift build -c release`, and `swift build -Xswiftc -strict-concurrency=complete -Xswiftc -warnings-as-errors` all pass with zero warnings; `swift test` 254 tests / 1 skipped / 0 failures.
6. **Unrelated test fix**: `Tests/ConCopyCoreTests/DeepAuditProbeTests.swift:22` called `SnippetVariableResolver.resolve("{DATE}")` without the `template:` label after the `resolve` signature gained named params; added the label to restore test compilation.

---

## Current Status

| Item | Status |
| --- | --- |
| Active Branch | `FIX_performance_and_align` |
| Git Base | `3db04e6`. |
| Working Tree | Existing consolidation changes and audit corrections remain uncommitted. |
| Functional Work | Full Sprint 1–4 capabilities implemented (quick filters, developer text transforms, Vision OCR & color swatches, paste stack & queue, dynamic snippet variables, privacy shield masking, contextual panel positioning, quick actions & rich link previews, multi-image batch paste). |
| Keyboard Shortcuts | Default mapping uses ⌘⌥ for quick paste and ⌘ for navigation; ⌥Enter retains plain text paste, and ⌘A returns to All Clips. Swap option available in Settings. |
| Licensing | GPLv3 text in `LICENSE`, `CONTRIBUTING.md` CLA established, references updated. |
| Cleanup | Verification logs retained under `/tmp/concopy-fix-*.log`; full regression suite retained. |
| Publication | No release, commit, or push performed during the audit corrections. |

Verify repository state with `git status --short` and `git log -1 --oneline --decorate` before starting work.

---

## Module Boundaries & Stack

| Area | Implementation |
| --- | --- |
| Verified Runtime | macOS 14+ deployment target; verified with Swift 6.4.2 arm64. Swift 5.9 is the declared minimum, not verified in this run. |
| Manifest | Swift Package Manager, `swift-tools-version: 5.9`. |
| Dependencies | GRDB 7.5.0 with Swift 6+ (GRDB 6.29.3 on Swift 5.9); KeyboardShortcuts in `ConCopyUI`. |
| `ConCopyCore` | Pasteboard monitoring, SQLite/FTS5, blobs, importers, backup, screenshots, synthetic paste events, and iCloud Drive sync. No SwiftUI or AppKit view imports. |
| `ConCopyUI` | AppKit/SwiftUI; `@MainActor ClipboardViewModel`, non-activating HUD panel, and previews. |
| `ConCopyApp` | Menubar app with `LSUIElement`, service orchestration and lifecycle. |
| Storage | `DatabasePool` on disk, `DatabaseQueue` for in-memory tests; FTS5 external-content table `clips_fts`. |
| Blobs | Inlined up to 4,096 bytes; files over 4 KiB stored as `<sha256>.blob`, verified on open and repaired atomically on write. |
| Verification | XCTest and SPM commands. Packaging scripts remain decoupled from native host builds. |

Production storage paths:

```text
~/Library/Application Support/ConCopy/concopy.sqlite
~/Library/Application Support/ConCopy/blobs/
~/Library/Mobile Documents/com~apple~CloudDocs/ConCopy/devices/<device-id>.json
```

---

## Audit Corrections & Preserved Invariants

Audit results summarize verified cases from previous review passes. Historic passes do not guarantee absence of new issues.

| Cycle | Scope |
| --- | --- |
| Cycle 1 | 37 items addressed; A30 deferred. |
| Cycle 2 | B01–B20 resolved; 24 regression tests added. |
| Cycle 3 | C01–C11 resolved; 17 regression tests added. |
| Production Audit | D01–D10 resolved; 25 regression tests added (concurrency, Unicode, fallback, transactions, cloud recovery, badges). |
| Consolidation Audit | Privacy, OCR expiration, per-device sync, blob recovery, sorting, concurrency, and release-script corrections; eight additional Swift regression tests and shell regression checks. |

### Key Invariants to Preserve

- **C01 / Migration**: Recalculating a binary identity does not constitute a user edit. Preserve existing metadata revisions, deletions, and aliases.
- **C02 / Metadata**: Favorite status, custom name, list membership, and manual order have clocks decoupled from content revisions. Distinguish default values of a re-copied clip from explicit user removals, even across offline aliases.
- **C03 / Usage Counters**: Legacy counter components preserve the original archive ID after deduplication; repeated imports must not double-count usage.
- **C04 / Snippets**: Use persistent origin and stable identity to identify previously restored snippets. A shortcut ending in `~restored` does not by itself imply a duplicate.
- **C05–C06 / Blobs**: Verify SHA-256 digests, repair corrupted files from valid data, and purge only unreferenced blobs after transaction commit. Rollbacks must keep original blobs intact.
- **C07 / Batch Paste**: Capture target PID before processing and initial delay; re-verify target PID and accessibility permissions before each event, including Tab.
- **C08–C09 / Paste Dispatch**: Separate event failures from usage statistic persistence errors. Snippet paste failures must be surfaced while keeping clipboard content ready for manual paste.
- **C10 / Import Limits**: Enforce SQLite limits in bytes before materializing payloads, including multi-byte Unicode strings.
- **C11 / Screenshots**: Do not capture on raw PNG headers alone; require complete chunks and decodable image pixels.
- **Keyboard Handling**: Respect configured ⌘/⌘⌥ shortcut swap; allow `Option` for text/accent typing and preserve `⌥Enter`. Badges must share shortcut resolvers.
- **D01–D02 / Paste Serialization**: Maintain a shared queue per pasteboard across `await` points; re-evaluate frozen target PID, permissions, and `changeCount` before dispatching synthetic events.
- **Row Content Display**: Display copied plain text or URL directly without synthetic titles. Web title scraping is disabled; legacy custom names remain searchable and preserved for sync/backup.

Regression tests are located in `Tests/ConCopyCoreTests/` under `Audit*Tests.swift`, `Reaudit*Tests.swift`, `ThirdAudit*Tests.swift`, and `ProductionAuditRegressionTests.swift`.

---

## Schema & Compatibility

| Migration | Purpose |
| --- | --- |
| v1–v3 | Initial schema, list ordering, and snippets. |
| v4 | Sync change journal. |
| v5 | Device-independent usage counter components. |
| v6 | Binary identity consolidation and migration. |
| v7 | Independent metadata revision clocks. |
| v8 | Restored snippet provenance and orphaned blob cleanup queue. |
| v9 | Sensitive clip detection flag (`isSensitive`) and auto-expiration TTL (`expiresAt`). |

Sync writes format **v2** using per-device files under `devices/<device-id>.json` and reads legacy v1/v2 states for migrations. Fields `usage`, `metadataRevisions`, and `snippetOrigins` are optional during decoding; all syncing Macs should run updated builds to maintain these fields. Legacy v1/v2 backups remain readable.

---

## External Importer Contract

Maccy and Copy ’Em importers are integrated in Settings:

- `ExternalClipboardImporter` is `Sendable` and exposes synchronous `importClips(into:progress:) throws -> ImportResult`. The UI runs this via `Task.detached` off the main thread.
- `ImportResult` tracks imported items, merged duplicates, created lists, and errors (up to 100 details). `isSuccess` requires `errorsCount == 0`.
- `SourceDatabase` safely resolves files, copies database and WAL/SHM sidecars to a temporary sandbox, and opens the clone without applying ConCopy migrations.
- Importers reuse `CapturedClip.computeContentHash()`. Duplicate merging is conservative for local metadata and avoids touching `updatedAt`.
- Limits: **50 MiB per payload**, **500 MiB total per import**, **50,000 items**.
- UI refreshes both clips and lists after an import completes.

---

## 4-Phase Consolidation Status

Consolidation program completed:
- **Phase 1**: Copy 'Em `.cep` native importer hardening, per-device iCloud sync engine (`CloudDriveSyncEngine`), database schema v9 for sensitive clip TTL and periodic runtime cleanup.
- **Phase 2**: Decomposed monolithic `ClipboardViewModel` into specialized coordinators (`BatchSelectionManager`, `PasteQueueManager`, `SearchCoordinator`) and modularized SwiftUI list views into `Sources/ConCopyUI/Views/List/`.
- **Phase 3**: Structured logging via `ConCopyLogger`, missing blob resilience (`BlobStorageError.missingBlob`), context menu shortcut hints, nested sheet `ESC` focus transitions, and multi-peer sync chaos tests.
- **Phase 4**: Automated GitHub Actions CI workflow (`.github/workflows/ci.yml`), draft release workflow with Universal DMG and ZIP artifacts (`.github/workflows/release.yml`), documentation alignment, and repository hygiene.

---

## Verification Checklist

Run before committing any changes:

```bash
swift build
swift build -c release
swift test
```

Release compilation must pass with **zero warnings**. The test suite currently contains **260 XCTest tests** (including one optional test) and **8 Swift Testing tests**.

Latest verification run (December 1, 2026):

| Check | Result |
| --- | --- |
| `swift build` | Passed, zero warnings. |
| `swift build -c release` | Passed, zero warnings. |
| `swift test` | XCTest: 259 passed, 1 skipped; Swift Testing: 8 passed; 0 failures. |
| `swift build -Xswiftc -strict-concurrency=complete -Xswiftc -warnings-as-errors` | Passed. |
| Shell syntax checks and `bash scripts/tests/release-scripts-tests.sh` | Passed. |

The optional test `ExternalImportTests.testRealUserExportIfPresent` requires `CONCOPY_TEST_CEP_PATH` set to a valid Copy ’Em `.cep` export file. Skipping this test is expected in environments without local fixtures.

Release audit fixes: reject non-finite color components and safely normalize public RGBA inputs; honor copy-only mode for snippets, including variable substitution; preserve paste queue items on failure and consume a single item only after a successful operation. Five regression tests in `ReleaseAuditRegressionTests` cover these paths, including repeated queue commands and trusted paste behavior.

---

## Pending Verifications

1. **Real Copy ’Em Export Fixture**: Run optional test with `CONCOPY_TEST_CEP_PATH` when real-world sample archives are available. Current suite validates synthetic fixtures.
2. **Multi-Mac iCloud Sync**: Validate offline changes, concurrent edits, and convergence across physical Macs.
3. **Distribution signing and notarization**: Packaging verified on December 1, 2026: universal app (arm64/x86_64), macOS 14 minimum, valid bundle and ad-hoc resource seal; DMG checksums valid, embedded app identical, Applications link correct. Gatekeeper rejects both artifacts: app uses ad-hoc signing without entitlements/hardened runtime; DMG is unsigned; neither has a stapled notarization ticket. Developer ID signing and notarization remain required for Gatekeeper-accepted distribution. Only an Apple Development identity is available locally. Universal packaging also emits an x86_64 deprecation warning from the host toolchain. See `build/packaging-audit/verification.md`.

---

## Routing Matrix — Deep Audit (report-only, Dec 4 2026)

| Area | Specialist | Gate |
| --- | --- | --- |
| Architecture / Concurrency / Memory / UI-keyboard | `architect` | required |
| Security / Privacy | `security-reviewer` | required |
| DB / Storage (GRDB, FTS5, blobs, migrations) | `db-expert` | required |
| Packaging / CI / Signing | `devops` | required |
| Final synthesis QA | `reviewer` | optional |
| Tester / Linter / Commit-message | — | N/A (report-only, no code change) |

Git-state note: actual repo is `main` @ `v1.4.1` (`d0b7aba`), clean tree. The `Current Status` table above is stale (branch `FIX_performance_and_align`, uncommitted changes) — do not trust it for this task.

## Acceptance Criteria — Deep Audit

1. Read-only: zero source/script/workflow changes. Only `WORKFLOW_STATE.md` may be edited.
2. Deliverable: severity-ranked findings (Critical / High / Medium / Low / Info), each with `file:line` evidence, root cause, concrete recommendation, and risk impact.
3. Coverage: security/privacy, concurrency/memory, DB/storage, packaging/CI, and AppKit UI (focus stealing, `sendEvent` keyboard interception, type-to-search, accessibility).
4. No guessing: evidence from source (Serena symbol navigation). Flag stale graphify (built `d255cbc0`, HEAD `d0b7aba`).
5. Preserve known invariants (C01–C11, D01–D02, keyboard handling rules in AGENTS.md) as regression references, not as "already fixed".

## Security Review

Deep read-only security & privacy audit. No source changes made. Evidence is `file:line` from the working tree (`main` @ `v1.4.1`, `d0b7aba`). Findings grouped and severity-ranked. Conformant surfaces (pasteboard filters, loopback, SQL safety, importers, logging) are listed as "verified" at the end.

### Findings

**HIGH — H1: Update supply chain has no integrity anchor (no checksum/signature/notarization verification).**
- Evidence: `Sources/ConCopyCore/Updates/UpdateDownloader.swift:44-53` (validates only HTTPS scheme, HTTP 2xx, `expectedContentLength`, and the 4-byte `koly` trailer magic); `Sources/ConCopyUI/Services/UpdateChecker.swift:141-151` (DMG URL taken directly from GitHub API `browser_download_url`); `Sources/ConCopyUI/Services/UpdateDownloadController.swift:31-40` (downloads then `NSWorkspace.shared.open(file)`).
- Description: A downloaded update is accepted solely on TLS + DMG trailer magic. No pinned SHA-256, no code-signature check, no notarization-staple validation. A compromised GitHub org/account, a tampered release asset, or a MITM'd API response (corporate proxy with trusted root) yields arbitrary code execution at install time.
- Root cause: no trusted integrity channel; URL is attacker-influenceable (`release.assets[].browser_download_url`).
- Recommendation: pin expected SHA-256 per release (committed or distributed over a second signed channel); verify the asset `name` matches `ConCopy-<version>.dmg`; restrict origin to `github.com`/`objects.githubusercontent.com`; validate code signature and notarization ticket before opening.
- Risk: remote code execution with user-level privileges; maximum impact for a tool that sees all clipboard secrets.

**HIGH — H2: Automatic outbound fetch (client-side SSRF) of arbitrary clipboard URLs on list render.**
- Evidence: `Sources/ConCopyUI/ViewModels/ClipboardViewModel.swift:1383-1398` (`linkMetadata(for:)` calls `WebMetadataFetcher.shared.fetchMetadata`); `Sources/ConCopyUI/Views/ClipboardListView.swift:125` (invoked synchronously in view body for any `.url` clip); `Sources/ConCopyCore/Metadata/WebMetadataFetcher.swift:25-66` (GET of user URL, scheme limited to http/https only).
- Description: Displaying a URL clip silently issues a GET to that URL. No host allowlist, no private/loopback/link-local/metadata filtering, no redirect policy (default `URLSession` follows redirects, including cross-host and private-IP targets). This lets any party that can influence the clipboard trigger requests from the user's machine to `127.0.0.1`, `192.168.x.x`, `169.254.169.254`, router admin pages, or local dev servers. Full response body is buffered before `prefix(65536)` (line 54), so a huge response can OOM. Also leaks the user's presence/IP to the fetched host.
- Contradiction: `WORKFLOW_STATE.md:86` states "Web title scraping is disabled" — stale; scraping is live.
- Root cause: trust-boundary fetch of untrusted URLs with no network-policy guard.
- Recommendation: block private/loopback/link-local/multicast/0.0.0.0/unspecified ranges; set `URLSession` redirect delegate to reject cross-host and private-redirect; cap response via `Content-Length` pre-check or streaming; make metadata fetch opt-in/off by default.
- Risk: SSRF against local network/services, information disclosure, memory exhaustion (OOM).

**MEDIUM — M1: Sensitive detection is plainText-only; image/screenshot blobs carrying secrets are never classified.**
- Evidence: `Sources/ConCopyCore/Storage/DatabaseManager.swift:304` (`isSensitive = SensitiveDataDetector.isSensitive(captured.plainText)`); `Sources/ConCopyCore/Privacy/SensitiveDataDetector.swift:13-30` (regexes over a single String); `Sources/ConCopyCore/Clipboard/CapturedClip.swift:23-33` (OCR only appends text; image `representations` unchanged); `Sources/ConCopyCore/Sync/CloudDriveSyncWorker.swift:284,297` (sync exclusion keyed on `isSensitive` flag only).
- Description: The `excludeSensitiveFromSync` safeguard (default true) and auto-expiration both depend on `isSensitive`, which is computed only from `plainText`. A screenshot of a password manager, a 2FA QR, a photo of a credit card, or any image whose OCR yields no recognized secret keeps `isSensitive == false`. Its PNG/TIFF payload is then base64-encoded and written to iCloud Drive (`devices/<id>.json`) and backups in plaintext.
- Root cause: secret classification covers text only; no image-level heuristic and no user-facing "mark as sensitive" applied to the flag before sync.
- Recommendation: classify image clips conservatively (e.g., treat screenshots/OCR-empty images as sensitive by default when sync is on), or require explicit confirmation before syncing/backing up image content; surface a per-clip sensitive toggle that gates sync.
- Risk: sensitive visual data exfiltrated to iCloud Drive unencrypted.

**MEDIUM — M2: Sensitive-clip auto-expiration disabled by default.**
- Evidence: `Sources/ConCopyCore/Settings/AppSettingsManager.swift:217` (`sensitiveClipExpirationMinutes = userDefaults.integer(...)` → 0 when unset); `Sources/ConCopyCore/Storage/DatabaseManager.swift:305-307` (TTL only when `expirationMinutes > 0`); `Sources/ConCopyCore/Storage/DatabaseManager.swift:898-910` (`cleanupExpiredClips`).
- Description: Unless the user sets a non-zero TTL, sensitive clips (`isSensitive == true`) are stored indefinitely, only masked in the UI. They remain searchable and persist in DB, blobs, backups, and (if sync exclusion is disabled) iCloud.
- Root cause: opt-out TTL default of 0.
- Recommendation: default to a modest TTL (e.g., 30–60 min) for sensitive clips, or make the "sensitive" classification default to auto-expire with a clear setting.
- Risk: credential lifetime extended beyond user intent.

**MEDIUM — M3: `SensitiveDataDetector` coverage gaps.**
- Evidence: `Sources/ConCopyCore/Privacy/SensitiveDataDetector.swift:6-11`.
- Description: Standalone secrets without a recognized label (raw JWT, DB connection strings, `.env` `FOO=...` where `FOO` not in the keyword list, Bitcoin/seed phrases, generic 32–64 hex/base64 tokens) are missed by `isSensitive`. Credit-card pattern matches only four BIN prefixes (Visa/MC/Amex/Discover) with no Luhn check, so other card networks pass undetected. Masking (`maskSensitiveText`, lines 32-90) inherits the same gaps.
- Root cause: closed-set regexes.
- Recommendation: add high-signal token patterns (JWT header, `key=value` for any key with high-entropy value, Ethereum/private-seed formats) with entropy scoring; keep false-positive tolerance conservative for masking only.
- Risk: credentials stored/synced unclassified.

**LOW — L1: Backup/archive export is unencrypted, includes sensitive clips, and sets no restrictive permissions.**
- Evidence: `Sources/ConCopyCore/Backup/ArchiveManager.swift:147-153` (`exportArchive` → `JSONEncoder` with base64 payloads, `.atomic` write); `DatabaseManager.makeArchive` at `ArchiveManager.swift:348-386` (includes `isSensitive`/`expiresAt`/plaintext `plainText` and all payloads).
- Description: User-initiated export produces a plaintext JSON with full clipboard history (including sensitive content). No encryption, no `0600`/FileProtection, no warning. Acceptable for a manual export, but it is an easy mass-exfil path if the chosen location is synced/shared.
- Recommendation: warn on export of sensitive clips, offer encrypted output, and set restrictive file permissions.
- Risk: bulk plaintext credential disclosure if exported file leaks.

**LOW — L2: Blob storage is plaintext with default permissions; `loadBlob` follows symlinks.**
- Evidence: `Sources/ConCopyCore/Storage/BlobStorageManager.swift:33-34` (directory created with default perms), `44` (`.atomic` write, default perms), `57` (`Data(contentsOf: fileURL, options: .mappedIfSafe)` follows symlinks).
- Description: `<sha256>.blob` files hold >4 KiB payloads in plaintext at `~/Library/Application Support/ConCopy/blobs/`. No explicit 0700/0600 hardening and no symlink check on read. Same-user local attacker could plant a symlink to make a read target an arbitrary file whose contents match the expected hash (unlikely but the read path is not confined).
- Root cause: reliance on default `~/Library` perms (drwx------) without defense-in-depth.
- Recommendation: set `blobs/` and files to owner-only permissions; reject symlinks before read.
- Risk: local same-user information disclosure; low.

**LOW — L3: Ignored-type detection depends on deprecated `pasteboard.pasteboardItems`; password-manager coverage relies on bundle-id blacklist.**
- Evidence: `Sources/ConCopyCore/Clipboard/ClipboardMonitor.swift:263-271` (`pasteboard.pasteboardItems` deprecated); `36-42` (fixed type set); `Sources/ConCopyCore/Settings/AppSettingsManager.swift:26-29` (default blacklist only `com.agilebits.onepassword`, `com.apple.keychainaccess`).
- Description: The four mandatory marker types and the internal-paste marker are correctly enforced (verified). Other password managers (Bitwarden, KeePassXC, etc.) are not covered by a pasteboard type, so they depend entirely on the bundle-id blacklist, which is user-maintainable and defaults to only two entries.
- Root cause: coverage gap beyond the AGENTS.md-mandated set.
- Recommendation: extend default blacklist for common password managers; replace deprecated `pasteboardItems` with `NSPasteboardItem` iteration via `pasteboard.pasteboardItems` alternatives where available.
- Risk: transient clipboard secrets from non-listed managers could be ingested. AGENTS.md §5.1 is technically satisfied.

**INFO — I1: Loopback prevention verified, one minor hardening note.**
- Evidence: `PasteInjector.swift:81` (marker type), `116,130,241-243,261,352,392,438` (marker set/​re-set); `ClipboardMonitor.swift:41,132,255-273` (marker ignored).
- Description: `PasteInjector` sets `com.local.ConCopy.internalPaste` before every write; `ClipboardMonitor` ignores it. Marker is re-set after `writeObjects` (which can clobber items), but not after plain `setString` paths (e.g., `pasteBatch` sequential form fields, `pasteText`) — currently safe because `setString` preserves the marker item, and regression tests pass. No infinite-duplicate path found.
- Recommendation: re-set the marker after every `setString`/`writeObjects` for defense-in-depth against AppKit behavior changes.

**INFO — I2: Logging does not leak clipboard content.**
- Evidence: `ConCopyLogger.swift:4-11` (os.Logger, category-scoped); `CloudDriveSyncWorker.swift:262,275` and `AppDelegate.swift:35,36,102,131,183` (all use `privacy: .private` or log error descriptions); `PasteInjector.swift:182` and `DatabaseManager.swift:36,49` (print error descriptions only).
- Description: No clipboard text, OCR text, URLs, or payload bytes are written to logs. The `.public` at `ClipboardViewModel.swift:1139` logs a clip UUID only. No hardcoded secrets/API keys/`.env` in production source (only test fixtures under `Tests/`).

**INFO — I3: SQL/literal search safety verified.**
- Evidence: `DatabaseManager.swift:12-18` (registered `DatabaseFunction`), `435-466` (`fetchLiteralMatches` parameterizes query; `%`/`_`/backslash remain literal after Unicode folding), `485-514` (FTS5 path quotes each word token; `"` cannot reach FTS because it is a symbol → literal branch).
- Description: `concopy_literal_contains` uses a custom SQL function doing canonical-fold + literal `contains`; no `LIKE` wildcard interpretation anywhere. No SQL injection via search.

**INFO — I4: Importers & external input verified.**
- Evidence: `MaccyImporter.swift:46,123-133,166-169` (identifier regex `^[A-Za-z_][A-Za-z0-9_]*$` before interpolation); `CopyEmImporter.swift:336-343` (`NSKeyedUnarchiver` secure decoding with explicit `allowedClasses`, `.setErrorAndReturn`); `CopyEmImporter.swift:393-415` (`safeReadFile` symlink-resolving prefix confinement + 100 MB cap); `ClipBatchImporter.swift:14-16,93-106` (50 MiB/payload, 500 MiB total, 50k items enforced in bytes, including multi-byte UTF-8); `SourceDatabase.swift:8-34` (copies DB+WAL/SHM to temp sandbox, foreign keys off, readonly-unsafe but isolated).
- Description: No unsafe deserialization (`NSCoder.decodeObject(of:)` with class allowlist), no SQL injection via identifiers, path traversal confined for external-asset reads, import size limits enforced before materialization. Residual: `SourceDatabase` opens the clone writable (`readonly = false`, line 32) — harmless because it is a temp copy, but a hardening opportunity.
- Risk: none identified beyond hardening.

### Top risks summary
1. Update installer lacks any cryptographic integrity check (H1) — most severe, remote code execution.
2. Automatic URL fetch of untrusted clipboard content (SSRF/OOM) is live and contradicts the "scraping disabled" note (H2).
3. Sensitive classification is text-only, so image/screenshot secrets sync to iCloud in plaintext (M1).
4. Sensitive auto-expiration off by default (M2); detector coverage gaps (M3).
5. Verified safe: pasteboard filters, loopback marker, search SQL, importers, logging.

## Architecture Notes

Deep read-only architecture / concurrency / memory / AppKit UI-keyboard audit. No source changes. Evidence `file:line` from `main` @ `d0b7aba`. Serena active (Swift LSP); Graphify stale (`d255cbc0` vs HEAD) so not used; Context7 not needed (no version-specific framework behavior in scope).

### Findings

**MEDIUM — A1: Move-to-List sheet numeric shortcuts misroute (digit mapping inversion).**
- Evidence: `MoveToListSheetView.swift:252-255` resolves digits with `GlobalShortcutsManager.digitIndex(forKeyCode:)` (raw 0-based: "1"→0 … "0"→9) but passes the result to `ClipboardViewModel.assignMovingClip(toOptionIndex:)` (`ClipboardViewModel.swift:1165-1178`), which expects the list-shortcut convention (1=Favorites, 2=Snippet, 3=list[0], 0=list[7]). Offset by one ⇒ ⌘1→list[7], ⌘2→Favorites, ⌘3→Snippet, etc.
- The panel's own `handleSheetKeyDown` uses the correct resolver `matchedListDigit` (`FloatingPanel.swift:237`), so this is an inconsistency introduced when the sheet was modularized. Sheet key events go to the sheet window (standard `NSWindow`), not `FloatingPanel.sendEvent`, so the sheet's local monitor is authoritative.
- Contradicts AGENTS.md §3.4 (routing must use shared resolvers).
- Recommendation: use `matchedListDigit(for:)` in the sheet monitor + regression tests for ⌘1/2/3/0.
- Risk: user presses a numbered shortcut and the clip is silently moved to the wrong list or converted to a snippet.

**LOW — A2: `appIcon(for:)` does synchronous `NSWorkspace.icon(forFile:)` on the main thread in every row.**
- Evidence: `ClipboardListView.swift:124` → `ClipboardViewModel.swift:1379-1381` → `AppIconProvider.swift:53-57` (sync, `@MainActor`, on NSCache miss). Inconsistent with `fileIcon(for:)` (`ClipboardViewModel.swift:1358-1377`) which offloads to `Task.detached`. First render with many distinct source apps hitches.

**LOW — A3: Space swallowed when search field focused with empty query.**
- Evidence: `FloatingPanel.swift:275` (`keyCode 49 && isUnmodified && (!isSearchFocused || searchQuery.isEmpty)` → QuickLook). A query cannot begin with/consist of a space. Undermines AGENTS.md §3.1 type-to-search.

**LOW — A4: `performUIAction` transient self-retain cycle via `[self]` captures.**
- Evidence: `ClipboardViewModel.swift:221-227` (Task in `pendingActions`, `[weak self]` on Task) vs `[self]` at call sites (`253, 285, 453, 486, 703, 1074`). Cycle persists until the operation completes; `deinit` (203-208) cancels. Latent (VM is app-lifetime).

**LOW — A5: batch-paste / paste-as-file tasks untracked and not cancelled on deinit.**
- Evidence: `ClipboardViewModel.swift:827, 848, 1047` use raw `Task { @MainActor [weak self] }` instead of `performUIAction`; `deinit` (203-208) and `waitForPendingLoads` (229) can't cancel/await them.

**LOW — A6: Raw pasteboard image bytes snapshotted on the main actor.**
- Evidence: `ClipboardMonitor.swift:144-173` (`captureCurrentClip()` `@MainActor` reads `pasteboard.data(forType:)` for PNG/TIFF) from a 250 ms timer (`85`). Decode/OCR are off-main, but byte snapshot is on-main.

**LOW — A7: temp paste-export files never cleaned.**
- Evidence: `FilePasteExporter.swift:52-90` writes plaintext to `temporaryDirectory/ConCopyExports` with UUID names; no deletion in `PasteInjector.swift:218-233, 336-347`.

**LOW — A8: leftover `print()` bypass structured logging.**
- Evidence: `ScreenshotWatcher.swift:72`, `DatabaseManager.swift:36,49`, `PasteInjector.swift:182` (no secrets leaked).

**LOW — A9: total DB-open failure leaves an invisible LSUIElement with no UI/recovery.**
- Evidence: `DatabaseStartup.swift:9-19` (in-memory fallback can throw) → `AppDelegate.swift:31-37` (catch logs only; `configure` never runs ⇒ no panel/status-item/ViewModel).

**INFO — A10: `ConCopyApp` imports `KeyboardShortcuts` without declaring it as a target dependency.**
- Evidence: `Package.swift:42-49` (deps = ConCopyCore, ConCopyUI only) vs `AppDelegate.swift:6,75,79`. Compiles only via transitive visibility through `ConCopyUI` (`Package.swift:36-39`).

**INFO — A11: `CloudDriveSyncWorker.performSync` runs heavy synchronous work on the actor executor.**
- Evidence: `CloudDriveSyncWorker.swift:218-331` (`Data(contentsOf:)` 232/258/270; `NSFileCoordinator.coordinate` 246 wraps merge+apply+GRDB write). Non-preemptible; not main-thread, but ties a cooperative thread.

**INFO — A12: reduced-motion covers list scroll only.**
- Evidence: `ClipboardListView.swift:187-189` (`.transaction disablesAnimations`) vs `withAnimation` at 164/171.

### Verified (conformant)

- Module boundary isolation: ConCopyCore has zero SwiftUI/`NSView`/`NSWindow`/`NSViewController`/`NSPanel`; AppKit imports confined to `NSPasteboard`, `CGEvent`, `NSBitmapImageRep`, `NSURL`, `NSWorkspace` (non-view). ConCopyUI → Core + KeyboardShortcuts; ConCopyApp → Core + UI.
- SHA-256 + OCR off-main (`AppDelegate.swift:91-93, 120-122`; `DatabaseManager.swift:297-299` autoreleasepool-wrapped).
- Shared paste queue per pasteboard across `await` (`PasteOperationCoordinator.swift:14-51`; `PasteInjector.swift:140,194,306,331,374,433`); `validateDestination` + `changeCount` re-checks preserve D01/D02.
- Event-vs-usage separation (`PasteInjector.swift:174-185`; `PasteResult`; `ClipboardViewModel.swift:1067-1071`) — C08/C09.
- `autoreleasepool` coverage: GRDB cursor+base64 (`ArchiveManager.swift:352-374`), blobs (`BlobStorageManager.swift:43,56`), screenshot decode (`ScreenshotWatcher.swift:194`), thumbnail decode (`ClipboardViewModel.swift:1329`), search (`DatabaseManager.swift:371`), migrations (`DatabaseManager.swift:284`).
- FD lifecycle: `ScreenshotWatcher.swift:87-94` `close(fd)` in cancel handler + `fileDescriptor=-1` under lock; `stop()` (101-115) handles cancel+direct-close.
- Stable identity: `ClipboardListView.swift:109,138` `.id(clip.id)`; `ClipRowView.swift:79-86` Equatable (reactive props + `ObjectIdentifier` for NSImage, closures excluded).
- Zero focus stealing: `FloatingPanel.swift:5,17,22-24,158-164`; orderOut on resignKey/didResignKey/didResignActive/didActivateApplication (101-131).
- Keyboard mapping (⌘/⌘⌥ digit swap, `digitIndex(forKeyCode:)` 18-29/82-92, ⌥Return plain-text, Option/Shift accent passthrough, type-to-search auto-focus, sheet local monitor, Escape chain) — conforms to AGENTS.md §3 except A1.

### Top risks summary (architecture)

1. A1 — Move-to-List sheet numeric shortcuts misroute (the one user-facing functional bug found in the keyboard path).
2. A2/A6 — synchronous app-icon lookup + raw image snapshot on the main thread.
3. A3 — Space hijack in the search field.
4. A4/A5 — `performUIAction` retain cycle + untracked paste tasks (latent).
5. A7/A8/A9 — temp-file accumulation, `print()` remnants, silent DB-open failure.
6. A10 — undeclared transitive `KeyboardShortcuts` dependency in `ConCopyApp`.

## Database Notes

Deep read-only DB/storage audit (GRDB + SQLite + FTS5 + blob layer). No source changes. Evidence `file:line` from `main` @ `d0b7aba`. GRDB version-specific behavior verified via Context7: each migration runs in its own transaction (rollback on error, FK checks deferred to migration end); unknown applied migrations are recorded but skipped on reopen; `DatabasePool` enables WAL + `synchronous=NORMAL` by default; default Date storage is TEXT `YYYY-MM-DD HH:MM.SSS` UTC (millisecond precision) — lexicographic order equals chronological order, so `index_clips_on_updatedAt DESC` + `ORDER BY updatedAt DESC` are consistent.

Schema note: the live chain is v1–v10; **v10 `v10_classify_historical_secrets`** (DatabaseManager.swift:283-291) exists beyond the v1–v9 documented in `Schema & Compatibility` above — that table is stale.

### Findings

**No Critical findings.** No destructive migrations, no SQL injection path, no confirmed data-loss mechanism under normal operation.

**HIGH — DB1: Sync holds the single writer lock across full-archive snapshot, merge, apply, and an iCloud file write.**
- Evidence: `CloudDriveSyncWorker.swift:281-315` (`databaseManager.dbWriter.write { snapshot → merge → apply → atomicWrite }`); `CloudDriveSyncWorker.swift:397` (`makeArchive(in: db)` inside that txn); `ArchiveManager.swift:348-385` (reads every clip row + every payload byte, base64-encodes and SHA-256-hashes each payload); `CloudDriveSyncWorker.swift:311` (`atomicWrite` → `replaceItemAt` into the iCloud Drive ubiquity directory inside the txn, `333-345`); publish path called from debounce/polling every ~3–5 s when anything changed (`CloudDriveSyncCoordinator.swift:56-67, 93-105`).
- Description: Every ingestion (`ingestCapturedClip`), paste-usage counter, favorite toggle, rename, reorder, delete, cleanup, and import queues behind a transaction whose duration and memory are O(total database content, including all blobs). With a few hundred MB of history, one sync cycle can block the clipboard capture pipeline for seconds; a crash during `atomicWrite` is survivable (the file write is outside the SQL txn and re-derives from a merged state), but writer starvation is structural.
- Root cause: snapshot+merge+apply+publish were co-located in one write transaction to make sync atomic against local edits (the comment at `CloudDriveSyncWorker.swift:280`), with no incremental snapshotting.
- Recommendation: split into (a) short write txn that applies a previously computed merged state, (b) read-only snapshot outside the writer (a pool reader suffices — makeArchive's writer requirement at `ArchiveManager.swift:347-348` exists only to protect blob lifetime, which a stable read snapshot plus deferred `removeUnreferencedBlobs` also gives), (c) publish outside any txn. Persist the pending merged state between steps if crash-atomicity of publication is needed.
- Risk: UI freezes, dropped captures under burst load, watchdog/kernel pressure, multi-second clipboard ingestion latency that grows with history size.

**HIGH — DB2: Blob files written inside write transactions are not crash-GC'd; orphans accumulate forever.**
- Evidence: `DatabaseManager.swift:594-610` (`replacePayloads` calls `blobStorage.storeBlob` inside the caller's txn); `CloudDriveSyncWorker.swift:700-704` and `ClipBatchImporter.swift:151-176` (same, inside txns); error paths clean only on thrown errors (`DatabaseManager.swift:354-356`, `ClipBatchImporter.swift:192-194`, `CloudDriveSyncWorker.swift:324-329`); `blob_gc_candidates` is populated only by migrations v6/v8 (`IdentityMigration.swift:15, 61-63`; `DatabaseManager.swift:257-273`) and drained once per launch via `collectMigrationBlobs` (`DatabaseManager.swift:36, 49`; `IdentityMigration.swift:123-131`).
- Description: If the process crashes (or power is lost) after `storeBlob` wrote `<sha256>.blob` but before the SQL transaction commits, the row never exists, the filename was never queued into `blob_gc_candidates`, and no code path ever compares the blobs directory against referenced payloads again. Orphan blobs (potentially sensitive image payloads) persist on disk indefinitely and consume space. The v8 directory scan (`DatabaseManager.swift:266-272`) ran once at migration time only.
- Root cause: two-phase commit mismatch — filesystem writes are not transactional with SQLite; the GC queue was designed for migration-time churn, not runtime crashes.
- Recommendation: at startup, run a bounded sweep: list `blobs/`, diff against `SELECT blobFilename FROM clip_payloads WHERE blobFilename IS NOT NULL`, delete unreferenced files older than process start (or queue them into `blob_gc_candidates` and reuse `collectMigrationBlobs`). Alternatively, insert into `blob_gc_candidates` *before* `storeBlob` within the same txn so a crash always leaves a drainable queue.
- Risk: unbounded disk growth; deleted sensitive payloads remain on disk forever (privacy).

**HIGH — DB3: FTS5 index has no `prefix=` option while every word search is a prefix query.**
- Evidence: `DatabaseManager.swift:128-133` (`CREATE VIRTUAL TABLE clips_fts USING fts5(... tokenize='unicode61 remove_diacritics 2')` — no `prefix` option); `DatabaseManager.swift:485` (`words.map { "\"\($0)\"*" }` — all MATCH queries are prefix queries); SearchCoordinator debounces at only 40 ms (`SearchCoordinator.swift:55`) and re-runs per keystroke.
- Description: FTS5 answers `"tok"*` without a prefix index by walking the entire term dictionary per query token. Cost grows with distinct-token count, so search latency degrades linearly with vocabulary size, exactly on the hot type-to-search path.
- Root cause: v1 schema omitted `prefix='2 3 4'`.
- Recommendation: add a v11 migration that rebuilds `clips_fts` with `prefix='2 3 4'`, then `INSERT INTO clips_fts(clips_fts) VALUES('rebuild')` (external-content table allows it). Also add an occasional `integrity-check` command — no path currently validates `clips_fts` vs `clips` content (all writes go through the v1 triggers — drift not found, `DatabaseManager.swift:135-146` — but there is no verification either).
- Risk: type-to-search stalls on large histories; silent FTS drift would go undetected.

**MEDIUM — DB4: `clips_au` re-indexes FTS and the v4–v7 metadata triggers fire on every UPDATE regardless of what changed.**
- Evidence: `DatabaseManager.swift:143-146` (`CREATE TRIGGER clips_au AFTER UPDATE ON clips BEGIN ... END;` — no WHEN clause); `DatabaseManager.swift:834-861` (`recordPasteUsage` runs a full `clip.update(db)` per paste → FTS delete+insert); `DatabaseManager.swift:769-779` (favorite toggle → same); `CloudDriveSyncWorker.swift:686-705` (apply re-saves every surviving clip whose record differs → re-index storm per sync); `DatabaseManager.swift:283-291` (v10 migration re-indexes every classified clip row).
- Description: The paste hot path rewrites the FTS postings row on each paste even though `plainText`/`customName` never change. FTS5 writes dominate ingest/paste cost for long text clips.
- Root cause: update trigger predates the WHEN-clause pattern later used for `sync_clips_UPDATE` (`DatabaseManager.swift:223-228`, `68-76`).
- Recommendation: add `WHEN old.plainText IS NOT new.plainText OR old.customName IS NOT new.customName` to `clips_au` in a new migration (drop/recreate trigger; safe because external-content FTS is rebuilt on demand). Sync apply can also compare only the text columns before calling `save`.
- Risk: measurable paste and sync latency on text-heavy histories.

**MEDIUM — DB5: `sync_changes` journal is never compacted; its full-table `group_concat` is recomputed on every write and every observation tick.**
- Evidence: `CloudDriveSyncWorker.swift:128-136` (fingerprint = full `group_concat` over `sync_changes`, computed twice per cycle — `239` and `314`); `CloudDriveSyncCoordinator.swift:50-59` (ValueObservation tracks the identical aggregate — evaluated on every write transaction); `CloudDriveSyncWorker.swift:735-759` (apply rewrites journal from merged revisions, which are the union of all devices' clocks — monotonic accumulation, tombstones kept by design `merge:434-441`).
- Description: Journal rows are one per (kind, entity) per device, surviving deletions as tombstones forever. The fingerprinting/observation design makes an O(rows × payload) string aggregation run inside the write path on every paste, capture, and sync tick. Cost grows with lifetime corpus across all synced Macs, not current history size.
- Root cause: change-detection was built as a content hash of the whole journal for simplicity; no watermark or compaction horizon exists.
- Recommendation: track a monotonic journal high-watermark instead (e.g., `MAX(rowid)`-equivalent via a counter table bumped in triggers), or prune rows whose `modifiedAt` is older than the max peer offline horizon. Bound tombstone retention to a configurable window (e.g., 180 days) if the long-offline guarantee can tolerate it.
- Risk: steady sync slowdown over months, WAL churn, larger crash-recovery windows.

**MEDIUM — DB6: v6 identity consolidation silently depends on GRDB building `UPDATE ... WHERE id = ?` from the mutated primary key.**
- Evidence: `IdentityMigration.swift:75-87` (`winner.id = canonical.id` … `try winner.update(db)` while the canonical row still exists — GRDB encodes the *current* `id` into both SET and WHERE, so this rewrites the canonical row in place; the winner's original row is removed separately at `IdentityMigration.swift:94-99`).
- Description: The algorithm is correct today (payload moves at `88-93`, blob GC queueing at `60-65`, usage merge with max-per-device at `66-70, 106-109`, alias insertion at `102-103`, clock preservation and tombstone carry-over at `47-57`, journal rebuild at `111-116` — C01/C03 invariants hold). But a refactor to "update by fetched id" or a GRDB persistence-semantics change would turn it into a PK collision or silent row loss inside a one-shot migration.
- Root cause: undocumented reliance on mutation of a record's PK before `update`.
- Recommendation: add an explicit comment and a regression test that asserts final rows/ids after v6 on a fixture with winner ≠ canonical; or rewrite as: update canonical row fields via SQL, delete winner row, then move payload rows.
- Risk: future regression corrupts binary-clip identities across devices (no re-run: grdb_migrations records v6 as applied).

**MEDIUM — DB7: `updateTextContent` fails with a raw UNIQUE constraint error when edited text duplicates an existing clip.**
- Evidence: `DatabaseManager.swift:522-536` (recomputes `contentHash` at `524` and calls `clip.update(db)` at `536` with no dedup check against `clips.contentHash UNIQUE` from `DatabaseManager.swift:98`); user-visible effect: "Failed to save text" toast (`ClipboardViewModel.swift:284-298`).
- Description: Editing clip A to be byte-identical to stored clip B throws `SQLITE_CONSTRAINT_UNIQUE` (rollback intact — the catch at `543-548` cleans candidate blobs correctly because `removeUnreferencedBlobs` re-checks references at `612-621`). Ingestion handles this case via merge; the edit path does not.
- Root cause: dedup logic exists only in `ingestCapturedClip` (`312-327`).
- Recommendation: in `updateTextContent`, if another clip holds `newHash`, merge (reuse ingestion dedup: move metadata, delete A) or surface a specific error; never expose constraint text.
- Risk: edit failures on legitimate user content; user thinks the app is broken.

**MEDIUM — DB8: `DatabaseManager.makeFallback()` levels 2–4 create databases with no schema at all.**
- Evidence: `DatabaseManager.swift:52-75` — the `dbWriter:blobStorage:` initializer (`77-80`) never runs `migrator`; levels 2 (`59-60`), 3 (`63-65`) and 4 (`67-69`) return a DatabaseManager whose tables don't exist; level-4 error recurses unbounded (`70-71`). Sole production caller: `FloatingPanel.swift:153-156`.
- Description: If the migrated in-memory pool fails (e.g., FTS5 build issue), the app silently gets an empty schema: every record query throws, the panel renders empty, and `recordPasteUsage` throws (swallowed at `PasteInjector.swift:177`). The user sees a working UI backed by nothing. Note `DatabaseStartup.open` (`DatabaseStartup.swift:9-20`) does not use `makeFallback`; it propagates the failure and AppDelegate logs it, leaving `databaseManager == nil` (`AppDelegate.swift:31-37`) — that path at least fails honestly.
- Recommendation: run `Self.migrator(...)` after constructing any fallback pool/queue (wrap in `try?`), and add a recursion depth guard or a single final `.noLeak` crash with a clear message.
- Risk: unrecoverable silent "empty history" state that looks like data loss.

**MEDIUM — DB9: external imports bypass sensitive classification; `ClipBatchImporter` inserts rows with `isSensitive = false` always.**
- Evidence: `ClipBatchImporter.swift:134-147` (no `SensitiveDataDetector`, no TTL; `isSensitive` defaults false per `ClipRecord.swift:41`); contrast archive restore which re-runs the detector (`ArchiveManager.swift:190, 206-210`) and ingestion (`DatabaseManager.swift:304-307`).
- Description: Maccy/Copy ’Em histories containing tokens/passwords land unclassified, so they are searchable, persisted indefinitely (TTL absent) and, when sync is enabled, exported to iCloud — the exact gap security audit M1 describes for images, now proven also for imports of text.
- Root cause: importer predates v9 and was not updated with the classification hook.
- Recommendation: compute `SensitiveDataDetector.isSensitive(plainText)` per item in `ClipBatchImporter.run` and set `expiresAt` from the current TTL setting; or post-run a `v10_classify_historical_secrets`-style pass.
- Risk: bulk plaintext credential ingestion + cloud exfiltration path through a feature users choose for migration.

**LOW — DB10: Redundant indexes duplicate UNIQUE constraints (write amplification).**
- Evidence: `DatabaseManager.swift:98` (`contentHash TEXT NOT NULL UNIQUE`) + explicit `index_clips_on_contentHash` at `110`; `DatabaseManager.swift:164` (`shortcut ... UNIQUE`) + `index_snippets_on_shortcut` at `170`. SQLite already creates autoindexes for both constraints.
- Recommendation: future migration can `DROP INDEX index_clips_on_contentHash` and `index_snippets_on_shortcut` (non-destructive, reversible).
- Risk: doubled index maintenance per insert — minor.

**LOW — DB11: Missing composite indexes on the hot filtered-list paths.**
- Evidence: default UI query filters `listId = ?` (or `primaryType IN (...)`, `sourceAppBundleId = ?`, `isFavorite = 1`) then orders by `updatedAt DESC, createdAt DESC, rowid DESC` (`DatabaseManager.swift:394, 403-432`); single-column indexes exist (`110-114`, `155`, `279`); `index_clips_on_manualSortIndex` (`155`) alone never matches the actual manual-order query, which filters `listId` first (`DatabaseManager.swift:400, 427-429`).
- Recommendation: add `(listId, updatedAt DESC)` and `(listId, manualSortIndex)`; consider dropping the standalone manualSortIndex index. With `maxHistoryCount` default 1000 (`AppSettingsManager.swift:166-167`) the current cost is acceptable — fix matters for favorite/list-heavy users (favorites/lists are exempt from the prune cap: `DatabaseManager.swift:871-875`).
- Risk: sort-with-filter scans as unbounded saved content grows.

**LOW — DB12: Runtime cleanup loops load entire tables into Swift every 120 s.**
- Evidence: `DatabaseManager.swift:898-910` (`cleanupExpiredClips` = `ClipRecord.fetchAll` of every row, filter in Swift — `index_clips_on_expiresAt` at `279` is never used by SQL); `DatabaseManager.swift:864-895` (`pruneClips` fetches all non-favorites with full `plainText`); scheduled by `AppDelegate.swift:165-168, 177-184` on every capture + timer tick (debounced 500 ms).
- Recommendation: `SELECT id FROM clips WHERE expiresAt IS NOT NULL AND expiresAt <= ?` (indexed), and in `pruneClips` fetch only `(id, createdAt)` columns.
- Risk: periodic latency spikes and memory churn proportional to history; WAL checkpoint pressure.

**LOW — DB13: v10 migration materializes all clips in memory inside one transaction.**
- Evidence: `DatabaseManager.swift:283-291` (`ClipRecord.filter(...).fetchAll(db)`) vs the cursor+autoreleasepool pattern used by v7 (`ClipMetadata.swift:79-89`).
- Recommendation: use a cursor; collect ids then update in batches.
- Risk: first launch after upgrade stalls with a large history (one-shot).

**LOW — DB14: Downgrade hazards (documented, but worth recording).**
- Evidence: v4 normalizes `typeof(id)='blob'` snippet ids once (`DatabaseManager.swift:176-180`); GRDB 6 default UUID encoding is a 16-byte blob (`ClipRecord.swift:6-8` comment confirms awareness). If a pre-v4 build reopens the migrated database (GRDB skips unknown applied migrations — Context7: "unknown migration identifiers… are simply left untouched"), its writes reintroduce blob-typed ids with no future renormalization, producing type-mixed PKs invisible to the new string-keyed filters (`DatabaseManager.swift:624, 629`, etc.). Old builds also never set `isSensitive/expiresAt` (defaults apply, benign) and skip v10 classification.
- Recommendation: none required for forward flow; document downgrade as unsupported and, if a rollback path is ever offered, re-run the v4 normalization UPDATE idempotently.
- Risk: legacy-downgrade databases develop duplicate-looking/ghost records after re-upgrade.

**LOW — DB15: `BackupClipItem` decoding is stricter than its accepted version range.**
- Evidence: `ArchiveManager.swift:161` accepts versions 1–2, but the custom decoder requires `manualSortIndex`, `pasteCount`, `isFavorite` unconditionally (`ArchiveManager.swift:77-80`) while `ClipRecord` tolerates missing optional-era fields (`ClipRecord.swift:71, 74-75`). A genuine pre-v2 archive missing `manualSortIndex` fails restore with a decoding error.
- Recommendation: `decodeIfPresent ?? 0` for post-v1 fields (same as `ClipRecord.swift:71`); add a fixture test with a hand-written v1 archive.
- Risk: legacy backup restore failure; no data corruption.

### Verified (conformant areas)

- **Migration chain v1–v10**: correct ordering; each migration atomic (per-migration transaction, GRDB-verified); no `DROP TABLE/COLUMN` anywhere; `DROP TRIGGER sync_clips_UPDATE` (v5 `DatabaseManager.swift:222`, v7 `ClipMetadata.swift:68`) is safe because the chain guarantees existence; missing `IF NOT EXISTS` on v1/v4/v7/v8 DDL is fine under grdb_migrations tracking. `foreignKeysEnabled` on (`DatabaseManager.swift:29, 42`) plus GRDB's deferred FK checks in migrations match v6's manual child cleanup (`IdentityMigration.swift:96-99`).
- **FTS5 external-content integrity**: correct 'delete'-command pattern with old values (`DatabaseManager.swift:135-146`); all `clips` writes (records and raw SQL at `287, 736, 808`, `ArchiveManager.swift:273`) pass through triggers; v6 PK-preserving updates don't change rowids; no drift path found (but no periodic `integrity-check` — see DB3).
- **Literal search**: `concopy_literal_contains` registered on the executing reader (`DatabaseManager.swift:438`), fully parameterized (`442-465`), no `LIKE` anywhere in ConCopyCore (grep-verified), `%`/`_`/backslash remain literal; Unicode: NFC precompose → case-fold (en_US_POSIX) → precompose (`6-10`) — canonical equivalence and non-ASCII case-insensitivity satisfied; FTS path quotes each token (`485`) so MATCH syntax cannot be injected; symbol queries (including `"`/`~`/`++`) route to the literal branch (`470-476`).
- **Blob integrity (C05)**: inline ≤4 KiB vs `<sha256>.blob` split consistent (`DatabaseManager.swift:302, 600`, `ClipBatchImporter.swift:154`); digest verified on every read (`BlobStorageManager.swift:58`); corrupt-or-missing file rewritten atomically on store (`42-46`); purge only after commit (`DatabaseManager.swift:352, 542, 653, 741, 754, 893, 908`; `CloudDriveSyncWorker.swift:321`) with reference re-check inside a write txn (`612-621`); rollback keeps referenced blobs (`CloudDriveSyncWorker.swift:698-705, 324-329`); per-database blob dirs enforced (`DatabaseStartup.swift:8-16`, `DatabaseManager.swift:39-40`, test-wide per-manager blob directories).
- **Concurrency (C01–C03, C10)**: writer serialized by `DatabasePool`; no nested `write`-inside-`write` found (all `removeUnreferencedBlobs` call sites are outside txns); select-then-delete re-checks favorite/list inside the same transaction (`DatabaseManager.swift:657-676`); usage dedup idempotent via `legacy:` + `<device>:` components with overflow guards (`834-861`, `ArchiveManager.swift:261-274`, `CloudDriveSyncWorker.swift:515-520`); metadata clocks monotonic per field (`ClipMetadata.swift:90-112`) and sync restores them after triggers (`CloudDriveSyncWorker.swift:727-734`); import byte-limits enforced in SQL before materialization (`MaccyImporter.swift:171-180`, `CopyEmImporter.swift:599-615`, `ClipBatchImporter.swift:93-106`).
- **Records**: `Sendable` throughout, UUID lowercase-string strategy shim correct for GRDB 6 (property) and GRDB 7 (per-column function) — GRDB 7 form confirmed via Context7; `ClipRecord.encode` writes all v9 columns (`ClipRecord.swift:78-95`); dead `@TaskLocal omitV9ColumnsDuringLegacyInsert` (`ClipRecord.swift:10-11`) never set in Sources — vestigial, candidate for removal.
- **Tests**: schema, dedup, blob recovery, and multi-peer sync chaos are exercised per-test with isolated blob dirs (`Tests/ConCopyCoreTests/` — `StorageTests`, `AuditDataIntegrityTests`, `Phase3ReliabilityAndChaosTests`, `ProductionAuditRegressionTests`, etc.).

### Top risks summary (DB)

1. Sync cycle = one giant write transaction over the whole corpus, including an iCloud file write (DB1) — worst system-wide latency driver.
2. Crash-window blob leaks with no runtime GC (DB2) — disk + privacy (deleted sensitive payloads never disappear).
3. FTS lacks prefix indexes while all search is prefix-based, and every paste re-indexes the FTS row (DB3/DB4) — the two hot paths (type-to-search, paste) are the two unindexed/over-triggered ones.
4. `sync_changes` full-journal hashing per write grows forever (DB5).
5. Silent-failure edges: schema-less `makeFallback` levels 2–4 (DB8), edit-to-duplicate UNIQUE failure (DB7), imports bypassing sensitive classification (DB9).
6. Fragile-but-correct: v6 PK-mutation dependency (DB6) — needs a test anchor before any refactor.

## Tool Usage

- **Serena**: used — `get_symbols_overview` (`ClipboardMonitor.swift`) and `find_symbol` (`PasteInjector`, depth 1) to confirm symbol locations; line numbers cross-checked against direct reads.
- **Graphify**: not invoked. `graphify-out/` graph is stale (`d255cbc0` vs HEAD `d0b7aba`, per acceptance criteria) and this audit was file-scoped; direct reads + `grep` provided authoritative `file:line` evidence.
- **Context7**: not invoked — no framework-version-specific behavior was needed for a read-only security review; AppKit/GRDB usage was assessed from the code as written.
- **grep/read**: primary evidence collection across all security surfaces listed in the task.
- **db-expert pass (Dec 4)**: Serena `get_symbols_overview` used (`DatabaseManager.swift`); line-exact evidence collected via full-file reads + grep (Serena symbol search not needed beyond overview — files are small). **Context7** used and authoritative for: per-migration transaction wrapping + deferred FK checks (GRDB Migrations doc), GRDB 6 vs 7 `databaseUUIDEncodingStrategy` property→function change (GRDB7MigrationGuide), unknown-applied-migration skip behavior on downgrade (DatabaseMigrator source), `DatabasePool` WAL + `synchronous=NORMAL` defaults (Database.swift source), default Date TEXT format `YYYY-MM-DD HH:MM:SS.SSS` UTC millisecond (README). Graphify not used (stale graph, file-scoped audit).

## Planner

- Task: deep read-only audit of ConCopy (Swift/macOS clipboard manager, 3 SPM targets).
- Strategy: parallel independent specialist reviews → planner synthesizes consolidated report.
- Required: `architect`, `security-reviewer`, `db-expert`, `devops`.
- Optional: `reviewer` (final synthesis QA).
- Phase gates: Planner (complete) → four specialist gates (parallel) → synthesis.

## Phase Gates

- [x] Planner — scope, routing, acceptance criteria
- [x] architect — architecture, concurrency, memory, AppKit UI/keyboard
- [x] security-reviewer — privacy, sensitive data, secrets, external input
- [x] db-expert — schema, migrations, FTS5, blobs, transactions
- [x] devops — packaging, signing/notarization, CI, release scripts
- [x] reviewer — optional synthesis QA


## DevOps Notes (packaging / CI / signing)

Deep read-only audit. No source changes. Evidence `file:line`. From `main` @ `v1.4.1` (`d0b7aba`).

**CRITICAL — C1: no Developer ID signing / notarization / hardened runtime; Gatekeeper rejects every artifact.**
- `scripts/build-app.sh:118` (`codesign --force --deep --sign -` ad-hoc), `scripts/build-dmg.sh:27` (unsigned DMG), no `.entitlements` in tree, no `notarytool`/`stapler`/`--options runtime`. Confirmed `build/packaging-audit/verification.md:9-11,17-18`.
- Public distribution impossible. Requires Developer ID cert + notarytool creds (account approval).

**HIGH — H1: updater installs downloaded DMG with no checksum/signature/host verification.**
- `UpdateDownloader.swift:8,13,44-53`, `UpdateDownloadController.swift:38`, `UpdateChecker.swift:141-142`. Only HTTPS scheme + `koly` UDIF magic + length. No SHA-256, no signature/notarization check, no host pinning → RCE via tampered release.

**HIGH — H2: release published as `latest` (non-draft) immediately, artifact unsigned.**
- `.github/workflows/release.yml:92-99` (`gh release create --latest`). Updater reads `releases/latest` (`UpdateChecker.swift:35`); Gatekeeper-rejected build becomes auto-update target.

**MEDIUM**: M1 four diverging bundle IDs (`build-app.sh:93` `com.bicsurf.concopy` vs `project.yml:3,37`/`Info.plist` `com.concopy.ConCopyApp` vs updater org `bicsurf`). M2 Swift 5.9 minimum unverified — `ci.yml:19` runs `macos-15` only, `Package.resolved` pins GRDB 7.5.0 (Swift 6 only), 5.9 path breaks. M3 no SPM cache in CI. M4 `codesign --deep` deprecated.

**LOW**: L1 `SemanticVersion.swift:19-25` silently mis-parses malformed versions (`1.x.3`→`1.3.0`). L2 `resolve-version.sh:26` hardcoded `1.2.0` fallback. L3 release tag glob `'v*.*.*'` (`release.yml:6`) vs validator `^v[0-9]+\.[0-9]+\.[0-9]+$`. L4 `resolve-version.sh` lacks `set -euo pipefail`.

**INFO**: `.gitignore` ignores `*.sqlite-shm/wal` but not `*.sqlite`; no `.env` ignore. Only tracked binary `assets/AppIcon.png`; no committed artifacts. `Package.resolved` KeyboardShortcuts `1.17.0` vs `Package.swift` `from: 1.11.0`; `project.yml` GRDB `from: 6.24.0` — divergent manifests. `release.yml` `permissions: contents: write` broad; no SLSA/provenance. Actions unpinned (`@v6`).

**Top risks**: C1+H2 (unsigned artifact auto-published → updater distributes rejected build); H1 (updater RCE); M2 (5.9 claim false-green). Needs Apple Developer ID cert + notarytool creds (owner approval).

## Final Status (Dec 4 2026)

- Report-only audit complete across all four required specialists. No source/script/workflow changes; only `WORKFLOW_STATE.md` modified.
- Consolidated findings: **1 Critical** (packaging C1), **6 High** (updater RCE H1×2 cross-area, URL-fetch SSRF H2, sync giant-write-txn DB1, crash blob GC DB2, missing FTS prefix index DB3), plus Medium/Low/Info across architecture, security, DB, DevOps.
- `reviewer` optional gate completed via planner synthesis (no independent reviewer run).

## Next agent

none — all required gates complete. Next step: user reviews consolidated report; remediation (report + fixes) is a separate, approval-gated job (Developer ID cert, notarytool creds, and dependency/secret approval required for several HIGH items).
