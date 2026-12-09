# FI Finnish G/L Register - Delocalization Inventory

## Metadata

- **Country Code:** FI
- **Feature:** Finnish G/L register
- **Work Item:** 653660
- **Generated:** 2026-12-08
- **Source Baseline:** 3137cb2fe35d2727cecca03c7e78744613e115b4
- **Astred DB:** Not used. The user explicitly approved source-based inventory after confirming that the Astred binary and source project are unavailable.
- **Approval:** The user approved this nine-file scope and proceeding to CLEAN30 tagging.
- **Destination:** Existing FI Core application.
- **CLEAN Version:** 30
- **CLEANSCHEMA Version:** 33; no fields are moved by this feature.

Paths are relative to the BCApps repository root. Locations refer to the unmodified source baseline.

## Core Objects

### Tables

| Object Name | ID | File | Fields |
|---|---|---|---|

### Codeunits

| Object Name | ID | File | Key Procedures |
|---|---|---|---|

### Reports

| Object Name | ID | File | Purpose |
|---|---|---|---|
| "G/L Register FI" | 13400 | `src\Layers\FI\BaseApp\Local\FinancialMgt\GeneralLedger\Reports\GLRegisterFI.Report.al` | Report G/L entries ordered by Posting Date, No. Series and Document No.; exclude blank accounts; show account names, debit/credit amounts and Finnish company identity. |

The report's RDLC layout is `src\Layers\FI\BaseApp\Local\FinancialMgt\GeneralLedger\Reports\GLRegisterFI.rdlc`. Preserve it while the legacy report exists and copy it to FI Core when implementing the replacement. Do not modify its expressions during CLEAN tagging.

### Pages

| Object Name | ID | File | Purpose |
|---|---|---|---|

## Extension Symbols

### Fields on Standard Objects

| Host Object | Field Name | Field ID | Type | Purpose |
|---|---|---|---|---|

No persisted fields belong to this move. The report consumes existing Company Information fields "Business Identity Code" (13401, Code[20]) and "Registered Home City" (13402, Text[50]). These are external FI localization dependencies: preserve them and do not tag, rename, migrate, or obsolete them in this feature.

### Detailed Code Modifications

#### "G/L Entry" (Table 17) - `src\Layers\FI\BaseApp\Finance\GeneralLedger\Ledger\GLEntry.Table.al`

| Procedure | Lines | Classification | What Was Added |
|---|---|---|---|
| keys / Key8 | 821-824 | BLOCK | FI-specific key over "Posting Date", "No. Series", "Document No." with Debit Amount and Credit Amount SumIndexFields. Wrap only this key in `#if not CLEAN30`. The replacement table extension will provide an equivalent distinctly named key. |

**Variables added:** None.

### Extension Objects (TableExt, PageExt, Codeunits)

| Object | File | Purpose |
|---|---|---|

### Pages/Controls Referencing Core Objects

| Host Page | What | Purpose |
|---|---|---|
| "G/L Account Card" (17), `src\Layers\FI\BaseApp\Finance\GeneralLedger\Account\GLAccountCard.Page.al:537-546` | Action "G/L Register FI" | Launch report 13400 alongside standard G/L Register. Tag only this action; preserve the standard report action. |
| "Accounting Manager Role Center" (9001), `src\Layers\FI\BaseApp\Finance\RoleCenters\AccountingManagerRoleCenter.Page.al:202-209` | Action "G/L &Register FI" | Launch report 13400 from the Role Center. |
| "Bookkeeper Role Center" (9004), `src\Layers\FI\BaseApp\Finance\RoleCenters\BookkeeperRoleCenter.Page.al:177-184` | Action "G/L Register FI" | Launch report 13400 from the Role Center. |
| "CEO and President Role Center" (9019), `src\Layers\FI\BaseApp\RoleCenters\CEOandPresidentRoleCenter.Page.al:129-136` | Action "G/L &Register FI" | Launch report 13400 from the Role Center. |
| "Finance Manager Role Center" (8901), `src\Layers\FI\BaseApp\Finance\RoleCenters\FinanceManagerRoleCenter.Page.al:405-410` | Action "G/L Register 2" | Launch report 13400; retain the adjacent standard G/L Register action. |

## Permissions

| Permission Set | Core Objects Referenced |
|---|---|

The tracked source reference search found no feature-specific explicit permission entry. Repeat the reference sweep during tagging; record any additional entry before changing scope.

## Tests

| Test Codeunit (ID) | File | Covers |
|---|---|---|
| "G/L Register FI Reports" (144019) | `src\Layers\FI\Tests\Local\GLRegisterFIReports.Codeunit.al` | Posts a general journal line and checks report posting date, number series, and document number. Whole codeunit belongs to the feature; wrap it in CLEAN30 and obsolete it. |

## Demo Data

### DemoTool

| Codeunit | File | Purpose |
|---|---|---|

### ContosoCoffee

| Codeunit | File | Purpose |
|---|---|---|

No feature-specific demo reference was found in the tracked source search. Repeat the sweep during tagging.

## Summary Statistics

| Category | Count |
|---|---|
| Core Tables | 0 |
| Core Codeunits | 0 |
| Core Reports | 1 |
| Core Pages | 0 |
| Fields on Standard Objects | 0 |
| Modified Standard Objects | 6 |
| Page Actions | 5 |
| Supporting Keys | 1 |
| Test Codeunits | 1 |
| Demo Data Codeunits | 0 |
| Production AL Files | 7 |
| Layout Files | 1 |
| Test AL Files | 1 |

## Implementation Constraints

- Preserve the report's current dataset, layout, grouping, filters, totals and company identity values.
- No runtime feature guards or extension implementation belong to the initial CLEAN-tagging phase.
- Keep namespaces, using statements and copyright headers outside whole-object CLEAN guards.
- Use pending obsolete version 30.0; temporary reasons may remain "To be determined" until the approved obsoleting phase.
- The user approved production candidate IDs 13511-13529 and test candidate IDs 148172-148179 after a tracked-source collision scan. Exact per-object assignments belong to the subsequent design review.
- Preserve unrelated shared-checkout changes. Modify only this isolated feature worktree.
