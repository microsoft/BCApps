# AI Test Toolkit regression tests

The suite contains **49 regression tests**, exercising configuration, projection, judgment validation, turn isolation, UTF-8 context packing, and persistence without model calls. Selected tests also run matrices of input variations.

| Codeunit | Tests | Purpose |
| --- | --- | --- |
| 149060 `AIT Analysis Contract Tests` | 35 | YAML defaults/exclusions, strict judgments and references, historical snapshots, turn/related-step slicing, and multipart evidence limits. |
| 149061 `AIT Analysis Fake Workspace` | - | Manually bound fake for the toolkit's internal workspace boundary; not a test codeunit. |
| 149062 `AIT Analysis Lifecycle Tests` | 14 | Disabled-turn isolation, error diagnostics, once-only failure finalization, final-log association, and immutable attempt history. |

Variation coverage includes:

- Native and YAML-encoded Boolean flags for every category; malformed sections, unknown properties, and invalid flag types.
- Embedded actual-data aliases, system/developer messages, opaque diagnostics, labeled ground truth, and preservation of included structured data.
- All mixed pass/fail/inconclusive orderings; missing/duplicate comparison checks; invalid recommendations, data paths, and typed task/step references.
- Explicit actual-data overrides, instruction lifetime, duplicate/late task registration, empty step windows, shared memory, and related-entry boundaries.
- Multipart array indexes and JSON types, aggregate evidence limits, oversized instruction manifests, and packing after an error.
- Per-turn once-only execution, unused next turns, capture/configuration failures, successful and failed reanalysis, frozen snapshots, fresh request identities, duplicate/deletion guards, and atomic finding persistence.

Build/install the toolkit, this test app, and its normal dependencies in the approved BCApps validation environment. Run codeunits **149060** and **149062** through **AL Test Tool**, using runner **130451** (disabled isolation). Lifecycle tests intentionally commit diagnostics and clean up their own records. No native Workspace enablement is required for these mocked tests.

The app is registered in build metadata and ordinary country test discovery. The separate live-eval app is intentionally excluded from those test folders.

Metadata-only validation from the repository root:

```powershell
.\build\scripts\Update-CountryProjectSettings.ps1 -Validate
git --no-pager diff --check
```

AL compilation and execution must be performed in the user-owned BCApps validation environment; metadata checks are not a substitute for them. Do not use the mocked suite as evidence of real model quality.
