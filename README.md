# DPRsnap — daily progress report app for construction sites

One form at the end of the shift: manpower by trade, equipment, work by block, materials
received, weather and geotagged photographs. Out comes a print-ready A4 page for the client.
The register is append-only and hash-chained, and a report written days after the day it
covers **says so on its own face**.

Explainer site: **[docs/index.html](docs/index.html)** ·
part of [Open MSME](https://sreenivas-sadhu-prabhakara.github.io/openmsme/).

## What it does

- **Captures one day.** Manpower by trade with a head count that reconciles, equipment with
  hours and idle reasons, work done per block against a scope item, materials received with
  the unit attached, weather, geotagged photographs, and site notes.
- **Keeps two dates apart.** The **report date** is the day the preparer says the report is
  about. The **recording time** comes from the device clock inside the save path at the
  moment of filing. Both are printed, both are labelled.
- **Marks a late report as late.** A report recorded on a later calendar day than its report
  date carries `FILED LATE: recorded n days after the report date` in a banner at the top of
  the printed page, and again in the findings. A report dated in the future is refused.
- **Never lets a blank read as a nil day.** Each section is `NOT RECORDED`, `NIL` (with a
  reason) or recorded, and says which in those words. An all-blank report is flagged as
  *recording nothing* — explicitly not a record that there was no work.
- **Append-only, with a real hash chain.** No edit, no delete. A correction is a new report
  naming the one it supersedes; both stay. Verify re-walks the `sha256` chain and names the
  entry that breaks and why.
- **Prints to PDF through the browser.** One self-contained HTML page laid out for A4, with
  no PDF library and no network access of any kind.
- **Fetches nothing, ever.** No weather service, no map, no geocoder, no server, no account,
  no analytics.

## Who it's for

Small builders, project management consultancies and project owners in India and the
Philippines who need a daily record that will still be worth something in a dispute — and
who today get a WhatsApp photograph, a half-filled printed form, or nothing at all.

It is built for a site engineer at the end of a shift: large tap targets, a form that can be
filled in two minutes, and warnings loud enough to read in sunlight.

## The rules it implements

The entry this tool was built from records *"supports delay/EOT contractual claims; no hard
statute"*. There is no statutory form, rate or deadline here to get wrong, and none has been
invented. What there is instead is the body of practice that makes a daily record usable as
evidence, implemented literally:

| Rule | How it is implemented | Where you see it |
| --- | --- | --- |
| A contemporaneous record is worth more than a reconstructed one | Recording time read from the device clock inside `RegisterStore.fileDpr`; `DprDraft` has no field for it, so no screen, import or test can supply one | Every report, app and print |
| A report cannot be about a day that has not happened | A report date later than the device's today is refused | On filing |
| A late report must declare itself | `daysLate` from the calendar day of the recording time; `FILED LATE` banner and finding | Banner at the top of the printed report |
| A register of evidence is not edited | Append-only: no update and no delete path exists for a filed report | Correction flow |
| A correction must name what it replaces | A second report for a day is refused unless it supersedes the one that stands, with a reason | On filing |
| Alteration of a filed record must be detectable | `sha256` chain over a version-tagged canonical form, photograph digests included; verify names the breaking entry | Home screen, settings, printed footer |
| Silence is not a nil return | `SectionStatus` of `notRecorded` / `nilOnSite` / `recorded`, printed in words | Every section |
| Work must be traceable to scope | Work carries a scope item id; work with none is flagged | Findings, printed report |
| A quantity without its unit cannot be reconciled | Integer thousandths with the unit attached; a missing unit prints as `(NO UNIT)` | Materials |
| A geotag is a device claim, not proof of place | Stated verbatim on the printed report, with the device's own accuracy figure | Photographs |

No section number, form number, rate or deadline is cited anywhere in this tool, because
none applies to it. If your contract prescribes a DPR format, this tool's layout is **its
own**, and the figures in it are yours to transcribe into the prescribed form.

## Install and run

Flutter 3.44 or newer with Dart 3.12. The repository builds for the web as it stands;
`flutter create --platforms=android,ios .` adds the phone targets.

```sh
git clone https://github.com/sreenivas-sadhu-prabhakara/dprsnap-daily-progress-report.git
cd dprsnap-daily-progress-report

flutter pub get
flutter run -d chrome          # or a connected phone

flutter test                   # 165 tests: the register, the chain, the printed report
flutter analyze
dart format --output=none --set-exit-if-changed .

flutter build web --release
```

The app asks for the camera the first time you add a photograph, and for the position the
first time it tries to geotag one. Refuse either and the app keeps working: photographs are
optional, and a photograph with no position is recorded as a photograph with no position,
with the reason shown.

## Getting the report to the client

The app writes one self-contained HTML page per report and hands it to the system share
sheet. Open it and use the browser's **Print → Save as PDF**. The page carries the A4 page
box, 14 mm margins, table rows that may not split across a page break, repeating table
headers, and photographs embedded as `data:` URIs, so it fetches nothing and prints the same
offline. Where a platform has no file share sheet — a desktop browser, usually — the page
goes to the clipboard instead and the app says exactly that, rather than letting a
half-finished share read as a sent report.

There is deliberately **no PDF package**: a second renderer is a second thing to keep in step
with the first, and the browser prints better than a bundled library.

## Where the register is stored, and who can read it

One JSON document under the key `dprsnap.register.v1`, photographs included, in this
device's own app storage:

| Platform | Where |
| --- | --- |
| Android | the app's private `shared_prefs` XML, under the app's own user id in `/data/data/dev.openmsme.dprsnap/` |
| iOS | `NSUserDefaults` inside the app's own container |
| Web | `localStorage` for the origin the app is served from, inside the browser profile |

**Who can read it:** anyone who can unlock this device and open this app can read all of it —
every photograph of every worker, every position the device recorded, every name typed into a
report — and so can anyone holding a full backup of the device. On a rooted or jailbroken
device, any process running as root. Nobody else: there is no account, no server, no sync and
no analytics, and the app makes no network calls at all.

**Identifiers never reach a filename.** An export is `dprsnap-register.csv`,
`dprsnap-backup.json` or `dprsnap-receipt.txt`; a printed report is `dprsnap-report-<n>.html`,
where `n` is its position in the register. No site, client, worker or date goes into a name
that will travel through a file picker, a chat preview or a backup index.

**There is no automatic backup.** If the device is lost, wiped or reset, the register goes
with it. Settings has a CSV summary and a full JSON backup, and you have to remember to take
them.

## How the code is laid out

```
lib/
  domain/   pure Dart: every rule, no Flutter imports, unit-tested
  data/     the local store, the save path, the camera and position wrapper
  ui/       screens and widgets
test/       165 tests: table-driven unit tests per rule + widget tests of the save gate
docs/       the explainer site published with GitHub Pages
```

A test enforces that `lib/domain/` imports no Flutter, no storage and no plugins, so every
rule runs and is tested without a device.

| File | What it owns |
| --- | --- |
| `domain/dates.dart` | `SiteDate` — a calendar day with no time, kept a different type from a clock instant so the two cannot be mixed |
| `domain/quantity.dart` | Integer thousandths with the unit attached, exact parsing, per-unit totals |
| `domain/dpr.dart` | The report, `SectionStatus`, `DprDraft` (which cannot carry a recording time), lateness, head-count reconciliation |
| `domain/register.dart` | The register, the scope list, the canonical form, `hashForDpr`, `verifyRegisterChain` |
| `domain/issues.dart` | Every finding a report carries, in the words a client reads |
| `domain/report_html.dart` | The printable A4 page and its print stylesheet |
| `domain/export.dart` | CSV, the JSON backup, and the register receipt |
| `data/register_store.dart` | The only door into the register: reads the clock, refuses, appends, hashes |

## The hash chain, honestly

Each report stores the `sha256` of the report before it and the `sha256` of its own canonical
form — a length-prefixed, escaped, **version-tagged** (`dprsnap-dpr-v1`) rendering of every
field, including a digest of every photograph, so the chain covers the pictures as well as the
words. Each entry is always re-hashed under the version it was filed with, so adding a field
in a later release will not make chains filed before it verify as broken. An entry under a
version this build does not know is reported as **unverifiable**, never as intact.

`verifyRegisterChain` re-walks the whole chain and names the first entry that fails, and says
whether it failed because its contents changed after filing or because a report was removed,
inserted or moved. A test proves it by mutating a *serialised* entry and reading it back —
including swapping one photograph for another, and the realistic attack of changing a report
and recomputing its own hash, which then breaks at the report after it.

**What it does not catch:**

- **Truncation.** Deleting reports from the *end* leaves a chain that verifies perfectly,
  because nothing inside the register records how long it should be. The defence lives
  outside the register: every printed report carries the head hash and entry count at the
  moment it was printed, and settings produces a one-page **register receipt** to send the
  client regularly. Once the client holds the count and the head, a shorter register is
  visibly a different register.
- **Authorship.** There is no key and no signature. Anyone with the app and the device could
  build a fresh register with a consistent chain. What they cannot do is quietly change one
  report the client already holds a hash of.
- **Truth.** An intact chain over a report that lies is an intact chain over a lie. It
  protects the record, not the facts.

## Dependencies, and why each one is here

| Dependency | Why |
| --- | --- |
| `flutter` | The SDK. |
| `crypto` | `sha256` for the chain. Pure Dart, so the chain is tested without a device. |
| `image_picker` | The only way to reach the platform camera and photo roll from Dart. |
| `geolocator` | The device's own position sensor, for the photograph geotag. **It asks the device, not a network service.** |
| `shared_preferences` | The smallest well-known local store that works on every platform this builds for. One JSON document; a database engine would be more moving parts for no gain. |
| `share_plus` | Opens the system share sheet so the user passes a report to *their own* apps. The app deliberately has no way to send anything itself. |
| `flutter_lints` | Lint rules, development only. |

No state-management, HTTP, date, i18n, PDF or analytics package. State is one `ChangeNotifier`
behind an `InheritedNotifier`; the printable report is a few hundred lines of tested string
building. The `cupertino_icons` package a new Flutter project ships with was removed.

**The font is bundled, not downloaded, and the interface is ASCII.** Flutter's web engine
quietly fetches a fallback font from `fonts.gstatic.com` for a glyph it decides the registered
font cannot draw. `fonts/` holds the SDK's own Roboto with its licence, registered in
`pubspec.yaml` — and because a sibling tool in this catalog measured in a real browser that the
em dash, the middle dot and the curly apostrophe each triggered a download *even though the
bundled font declares them*, the interface is written in ASCII and a test pins the allow-list
of non-ASCII characters at empty. `web/flutter_bootstrap.js` also points the rendering engine
at this app's own copy, because Flutter's default fetches several megabytes of CanvasKit from
Google's CDN. A browser check asserts zero external requests, for the app and for the printed
report.

## Scope and accuracy — what it does NOT do

- **It is not a measurement, a valuation, a certificate, or a determination of any claim**,
  and it does not make anyone compliant with any contract. It records what the preparer says
  happened. Whether a delay or extension-of-time claim succeeds is a matter for the contract
  and the people deciding it.
- **It prescribes no form.** The printed layout is this tool's own. If your contract
  prescribes a DPR format, check this against it before filing anything.
- **It fetches nothing** — which also means the recording time is only as right as the
  device's clock. There is no time server behind it. A device with a wrong clock produces a
  report with a wrong recording time, and the chain will faithfully protect it.
- **Weather is observed, not measured for you.** Every figure is one a person on site typed.
  A rainfall of `0 mm` means somebody wrote zero, not that it did not rain.
- **A geotag records where the device claimed to be.** It is not proof that the work in the
  photograph happened there, and a device can be wrong about its own position or be made to
  report a false one.
- **No cloud sync and no backend.** One register on one device. Two people cannot keep it at
  once, registers cannot be merged, and there is no automatic backup.
- **The findings are completeness checks, not an audit.** "No defects found" means this form
  was filled in, not that the work was done or that the figures are right.
- **Photographs are capped at eight per report** and downscaled to 1600 px, because the whole
  register including the pictures is one document in the device's key-value store and a month
  of reports has to stay quick to open.
- **English-only interface.**

MIT licensed.
