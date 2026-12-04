# Image preview performance

Run `python3 scripts/image-performance.py` on the reference Mac to compare against
`image-preview-baseline.json`. Use `--record` only to explicitly accept a reviewed
new baseline. The runner uses an optimized release build and fails on recognition
errors, missing measurements, changed fixture hashes or a different OS/CPU count.

The corpus contains actual PNG raster files rendered from representative document
and screenshot content, with known text. These are reproducible synthetic inputs,
plus the real screenshot supplied in this chat (`real-screenshot.png`). No photographs
are included yet. Regenerate the two synthetic fixtures with
`swift scripts/generate-performance-fixtures.swift Tests/ConCopyCoreTests/Fixtures/ImagePerformance`.
The benchmark measures disk read plus bitmap decode, the existing Vision OCR,
and production Live Text view construction through completed image analysis.
It also checks overlay alignment at four zoom levels. This is not a measurement
of human selection gestures, GPU presentation latency or peak memory.

Each image runs six times: first-use timing is reported separately, then five
warm samples form the regression gate. A median exceeding baseline × 1.30 + 5 ms
fails. First-use numbers are diagnostic because framework/model startup varies;
these are not controlled cold disk-cache measurements. Run on an idle Mac with
the same power mode. The gate detects sustained regressions, not individual spikes.
Hardware changes require a reviewed baseline even if CPU counts happen to match.

`python3 -m unittest discover -s scripts -p test_image_performance.py` verifies
the comparison gate. Ordinary `swift test` skips this opt-in benchmark, so CI must
invoke the runner explicitly on a Mac supporting Live Text to enforce the gate.

Native overlay construction is also opt-in, including the zoom/alignment regression
test. In the command-line XCTest process, initializing VisionKit interaction services
can produce asynchronous Contacts/CoreData diagnostics about the system AddressBook
XPC store. ConCopy does not open that store. Ordinary tests exercise geometry, keyboard
routing and clipboard safety without initializing the native overlay; the runner above
retains native overlay and OCR integration coverage. Native runs may still emit those
macOS service diagnostics; they are not suppressed and are separate from test failures.
