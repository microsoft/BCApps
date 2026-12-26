# Global Payment Discount Consolidation

## Status and purpose

This document proposes an implementation plan for consolidating W1, Belgian
(BE), and Spanish (ES) payment-discount functionality into configurable W1
capabilities. It is a design document, not a description of completed functionality.

The branch is based on `main`, not on
[PR #14004](https://github.com/microsoft/BCApps/pull/14004). Useful
discount-policy consolidation changes from that PR were brought into this
branch independently. The policy refactor is not the complete globalization.

Object names, field names, enum values, and API shapes below are proposed unless
explicitly identified as existing. Allocate object and field IDs during implementation.

### First implementation slice

The initial slice of `feature/global-payment-discount-baseline` added
characterization tests only. Subsequent increments added production context
and posting changes, described below.

| Coverage | Boundary protected |
| --- | --- |
| Existing W1 policy and application tests | Default formulas, ledger bases, remainders, and payment application |
| New BE sales/purchase posting tests | A net amount of 100 with 20% VAT and a 2% discount remains payable as 119.60, with a conditional discount of 2 and a VAT base of 98 |
| New ES sales/purchase posting tests | The same inputs produce a payable amount of 117.60 after immediate deduction, with no remaining settlement discount |
| New ES VAT-buffer combination test | Four formulas plus the legacy blank invoice-discount base, for both signs |
| New ES VAT-buffer rounding test | Currency precision of 0.05 and remainder carry/reset across VAT identifiers, for both signs |

On 2026-12-08, the author confirmed that the initial ES and BE tests were
verified. This is author-reported validation, not an agent-run result or evidence
that every test in both codeunits passed. The broader Stage 1 acceptance matrix,
especially W1, service, mixed VAT, prepayments, and application reversals, is not
declared complete by this first slice.

### Stage 2 foundation increment

The next source increment introduces internal context primitives only:

| Object | Purpose |
| --- | --- |
| Enum 350 `Payment Discount Method` | Distinguish conditional ledger, conditional document/VAT-group, and immediate invoice-line methods |
| Enum 351 `Discount Combination` | Represent the four formulas and preserve an explicit legacy blank |
| Table 358 `Payment Discount Context` | Persist the selected method, combination, and captured global VAT-related discount inputs |
| Codeunit 354 `Payment Discount Context Mgt.` | Create immutable snapshots and apply their global discount inputs to an in-memory setup buffer |

The caller supplies the effective method and combination; the factory does not
infer them from country or silently migrate legacy ES settings. It rejects a
blank combination for invoice-line deduction. Missing context is an explicit
initialization/migration error, and persisted contexts cannot be modified or
renamed, including through `Modify(false)`.

Foundation UI grants read and indirect insert access to the context table; the
management codeunit supplies the insert permission. No modify or delete access
is added.

Six focused tests in codeunit 134936 `ERM Payment Discount Context`
(`ERMPaymentDiscountContext.Codeunit.al`) cover snapshot
persistence, independence, modification and rename rejection, missing context,
and the required invoice-line combination. A separate W1 codeunit lets BE and ES
inherit these country-neutral tests without enabling the W1 financial application
suite excluded from ES. They are source additions, not reported runtime results.

Validation of this foundation increment:

- W1 Base Application and Tests-ERM-Application compile successfully with the
  configured analyzers and the 29.2.58843.0 compatibility baseline. Both have zero
  errors; the four new production objects and the new test codeunit have zero
  diagnostics. Existing app-wide warnings are not claimed resolved.
- Matching W1 Application, Application Test Library, and Tests-TestLibraries
  dependencies also compile successfully.
- Scoped Miapp propagation, object ID uniqueness, preservation of the existing
  W1/IT application suites, and staged/unstaged whitespace checks pass.
- The six new tests have **not** been executed at runtime. No applications were
  published and no running services were changed for this increment.

The foundation increment does **not** add company setup fields or controls, attach contexts
to documents, migrate existing records, select policies, or change financial
calculations. Only the existing global discount inputs are captured so far;
localized compatibility inputs and lifecycle transfer are still pending. The
new methods are therefore not exposed. Stage 2 remains incomplete until
document integration, upgrade, and the setup-change invariants are implemented.

### Stage 2 explicit document-attachment increment

The next bounded source increment adds an opt-in attachment/preparation contract,
not automatic document creation or calculation routing:

- Field 211 `Payment Discount Context ID` on sales, purchase, and service headers
  is the explicit initialization marker. A null GUID is never an initialized
  default method.
- `InitializeSalesHeader`, `InitializePurchaseHeader`, and
  `InitializeServiceHeader` attach a snapshot once. Callers must supply the
  **effective** legacy setup buffer, method, and combination before calculation
  and persist the header in the same transaction. These APIs do not infer a
  method from country or read live company setup themselves.
- `ApplySalesHeaderToSetup`, `ApplyPurchaseHeaderToSetup`, and
  `ApplyServiceHeaderToSetup` prepare a caller-owned setup buffer for subsequent
  legacy calculations. Missing initialization is an error, not lazy capture.
  Initialization and application leave document `Payment Discount %` and
  `VAT Base Discount %` untouched.
- Reinitialization preserves an existing or explicitly transferred snapshot,
  even before the target's first insert. There are deliberately no initialization
  calls in `InitRecord`, insert triggers, or existing calculation consumers.
- Central table-event guards reject replacement or clearing of a persisted
  reference, including `Modify(false)` and stale record buffers. Field validation
  also rejects changes; non-null references must identify an existing context.
  Snapshot deletion is now rejected, as well as modification and renaming.
- ES extends the immutable snapshot with its original `Payment Discount Type`
  and `Discount Calculation` options and an explicit capture marker. Additive
  capture/application events preserve those options independently of the global
  Booleans, including the legacy blank. Application does not call setup field
  validation or normalize contradictory settings. BE's existing global VAT
  inputs are already captured; no BE allocation algorithm is changed or selected.

Eight additional tests in `ERM Payment Discount Context` cover all three
document families, initialization independence from later supplied settings,
preservation of document percentages and transferred context, persisted-reference
locking, stale buffers, explicit missing-context errors, and snapshot deletion.
Three additional ES tests replay captured options through the unchanged ES
policy, including the blank combination, and reject a snapshot without original
ES options. These are source additions, not runtime results.

This increment intentionally has **no production callers of the new initialization
or document-aware application APIs**. Existing legacy financial consumers still
use their existing paths; neither calculation results nor company setup choices
are intentionally changed. Consumers must not be switched merely because the
attachment API exists.

Gates recorded for that increment (subsequent updates below):

1. Establish effective legacy method/combination mapping for each document family
   and supported BE/ES configuration, including contradictory settings.
2. Decide ordinary Copy Document semantics for a differing locked target.
   This increment does not choose between preserving, rejecting, or recalculating
   copied amounts, and does not change Copy Document.
3. Implement posting, partial invoicing, archive/restore, conversion, prepayment,
   correction/cancellation, and historical-source context transfer. A same-table
   `TransferFields` test is not evidence that these lifecycle paths are complete.
4. Implement company-scoped, upgrade-tagged, idempotent open-document migration
   before setup changes are enabled. Do not initialize historical records from
   current setup and present the result as their original context.
5. Route all affected financial consumers through the captured context, retain
   extension compatibility, and verify financial equivalence before exposure.

Validation of this increment is source-only. Compilation, publishing, container
tests, and service changes are explicitly outside this increment's requested
validation:

- Scoped `Invoke-Miapp -SkipSync -SkipResolve -FileNameFilter
  '(SalesHeader\.Table\.al|PurchaseHeader\.Table\.al|ServiceHeader\.Table\.al|PaymentDiscountContextMgt\.Codeunit\.al|ERMPaymentDiscountContext\.Codeunit\.al)$'`
  propagated the W1 changes without merging or changing branches. Three
  end-of-file integration conflicts were resolved by preserving existing ES
  sales/purchase and IT sales events.
- Source comparisons confirm identical attachment fields in all 30 existing
  header copies, with all earlier header source preserved apart from the ES
  purchase header's final newline. The service header has no country copy.
- W1/ES overlay object-ID uniqueness, focused-test counts, changed-source brace
  balance, absence of conflict markers, `git diff --check`, and
  `git diff --cached --check` pass. Miapp scratch files were repository-local
  and have been removed.
- No AL tests were executed. Existing compilation evidence above belongs only
  to the preceding foundation increment, not to this document-attachment change.

Stage 2 remains incomplete.

### Stage 2 legacy setup resolution increment

On 2026-12-09, the author reported that the preceding document-attachment
increment compiled. This is author-reported compilation, not a runtime test
result, and does not validate the source changes in this increment.

`CreateLegacyContext` now resolves the built-in legacy method and combination
from the supplied setup buffer before using the existing immutable factory:

| Existing runtime path | Captured method | Captured combination |
| --- | --- | --- |
| W1 ledger calculation | Conditional Ledger | Legacy blank |
| BE sales, purchase, and service document/VAT-group allocation | Conditional Document | Legacy blank |
| ES Full Amount, Pmt. Disc. Excl. VAT, or Adjust for Payment Disc. | Conditional Ledger | Original Discount Calculation, including blank |
| ES Calc. Pmt. Disc. on Lines | Deduct on Invoice Lines | Original nonblank Discount Calculation |

The W1 default is adjusted by additive BE/ES resolution subscribers, not by a
country-code lookup or a replacement of the existing policy interface or
policy-selection event. BE's mapping includes its service allocation subscriber;
the existing allocation and rounding algorithms remain unchanged.

ES maps each named option explicitly rather than casting option ordinals to
enums. Unknown option values produce field errors. Invoice-line mode with a
blank combination produces the existing actionable initialization error.
Option/Boolean combinations changed without field validation are captured
independently, without calling setup validation or normalizing their original
values. A conditional ES method does not discard a nonblank combination: its
invoice-discount formula can still use that option. Capturing such a configuration
is not approval to expose it as a new global setup choice; rollout validation
and remediation for contradictory configurations remain required.

Two-argument `InitializeSalesHeader`, `InitializePurchaseHeader`, and
`InitializeServiceHeader` overloads use this resolver only for an uninitialized
document. Existing/transferred contexts and persisted-reference guards take
precedence over resolving later setup, including later invalid setup. Callers
still supply the effective setup buffer and persist the header themselves.
The existing explicit-method initialization APIs remain available.

Focused source tests cover initialization of all three document families,
stale-buffer rejection, BE conditional document allocation, all four ES formula
combinations, the three ES conditional options, independent legacy inputs,
unknown options, blank invoice-line combination rejection, and reinitialization
after setup becomes invalid. They have not been executed.

There are still **no production creation/calculation callers** of these APIs.
This increment supplies the built-in legacy mapping prerequisite; it does not
enable company setup changes, migrate documents, infer historical contexts,
decide differing-context Copy Document behavior, or complete lifecycle transfer
and financial-consumer integration. The remaining gates listed above continue
to apply, with built-in legacy mapping now implemented as source.

Source-only checks for this increment: scoped `Invoke-Miapp -SkipSync
-SkipResolve -FileNameFilter
'(PaymentDiscountContextMgt\.Codeunit\.al|ERMPaymentDiscountContext\.Codeunit\.al)$'`
completed, and `Invoke-MiSnapApp -Files` over the seven changed/new files reported
no missing dependent paths. The BE codeunit ID/name is unique across `src`,
changed files have no conflict markers, and staged/unstaged `git diff --check`
passes. No compilation, publishing, or runtime tests were performed for this
increment.

### Stage 2 ordinary Copy Document increment

**Confirmed decision (2026-12-09):** copying must retain the target document's
locked context. Incompatible contexts require an explicitly selected
`Recalculate Lines` path that can honor the target context; copying must never
overwrite that context or silently reinterpret source amounts.

The ordinary `CopySalesDoc` and `CopyPurchDoc` entry points now enforce this
decision before their target-line deletion/commit and header-copy paths:

- Compatibility compares method, combination, captured global VAT inputs, and
  original ES options, not GUID identity. Independently created equivalent
  snapshots can be copied without recalculation.
- Different captured inputs require `Recalculate Lines`. Header `TransferFields`
  from an open document restores the target's original reference immediately,
  before subsequent header validation.
- Both-null contexts retain the legacy copy path. Once either side is
  context-aware, both snapshots must be known and valid. This does not initialize
  the target implicitly or stamp current setup onto a historical source.
- Legacy copy/calculation consumers still read current company setup. Until they
  are routed through captured setup, **all context-aware copying** requires that
  the target's captured inputs and resolved method/combination match current
  effective legacy setup. Drift is an explicit unsupported-path error, never a
  reason to refresh the target or recalculate from newer setup.
- Recalculation with incompatible contexts also rejects non-comment
  system-created source lines before target deletion. Existing copy routines
  deliberately bypass full recalculation for those lines; selecting the checkbox
  alone must not make that path appear safe.
- Setup comparison has an additive extension event. ES uses it to compare both
  original options independently of the global fields. Existing policy selection
  and calculation interfaces remain unchanged.

At this increment, posted and archived headers were unknown sources and could
not be copied into an initialized target, even with recalculation selected.
The increments below add known archive sources and sales posted-header
persistence; posted-source copying remains gated. Lower-level line-copy APIs, service document
conversions, posting, and open-document migration are not declared integrated
by these ordinary-copy entry-point guards.

Nine additional source tests cover actual sales/purchase copies with equivalent
but distinct snapshots, mismatch rejection and explicit recalculation, retention
of existing target data on rejection, method/combination changes, the
system-created-line gate, current-setup drift, missing snapshots, and original ES
option compatibility. Compilation and runtime execution of this increment remain
for author validation; no applications were published or services changed.

Scoped `Invoke-Miapp -SkipSync -SkipResolve` propagated the copy changes to all
six existing W1/ES/IT/NA/NL/RU copies. Two identical end-of-file event conflicts
were resolved without dropping declarations; ES/NA final newlines were
normalized. Source comparison confirms the same 37 added lines in each copy.
`Invoke-MiSnapApp -Files` over the current 13 changed files reports no missing
dependent paths, staged/unstaged `git diff --check` passes, and there are no
unresolved git entries or conflict markers. Miapp scratch files were removed.

### Stage 2 archive and restore increment

The next bounded source increment preserves existing references through the
native archive lifecycle without initializing historical documents:

- Field 211 `Payment Discount Context ID` on sales, purchase, and service archive
  headers carries the source header's exact reference through `TransferFields`.
  Storage checks the source against its persisted header and verifies that the
  archive reference still matches after the existing before-insert events.
- Archive references cannot be replaced or cleared, including through
  `Modify(false)` or rename. Unlike open-header initialization, a persisted blank
  archive reference cannot be filled later from current setup. Other archive
  metadata and ordinary archive deletion remain available.
- Native sales and service restore validate compatibility before confirmation
  or deletion, and retain the current document's exact locked reference both
  before recreating the header and immediately after archive `TransferFields`.
  Equivalent but distinct snapshots are compatible; incompatible snapshots
  cannot be substituted through restore.
- Both-null restore keeps legacy behavior. Otherwise both snapshots must exist.
  Until restore validations consume captured setup, the current document's
  captured inputs must also match effective current legacy setup. Setup drift
  is rejected, not used to refresh the snapshot or reinterpret archived amounts.
- Ordinary sales/purchase Copy Document now recognizes quote, order, blanket
  order, and return-order archive snapshots and preserves the target reference.
  Its existing explicit-recalculation and current-setup gates still apply.
  Incompatible copies inspect the selected archive version's lines, rejecting
  financial system-created lines that bypass complete recalculation.
- There is no native purchase restore procedure in `ArchiveManagement`;
  purchase archive reuse is covered through Copy Document.

Eight additional source tests cover sales/purchase archive storage and copying,
explicit recalculation and system-created-line rejection, actual sales/service
restore, immutable historical references, rejection before destructive restore,
unknown historical context, and current-setup drift. Existing copy helpers are
reused for archived sources and still assert target context and copied amounts.
Compilation and runtime execution remain for author validation; no compilation,
publishing, container tests, or service changes were performed for this increment.

Scoped `Invoke-Miapp -SkipSync -SkipResolve` propagated identical source changes
to all eight sales archive headers, eight purchase archive headers, three
`ArchiveManagement` copies, and six `Copy Document Mgt.` copies. Five copy-file
conflicts were resolved by retaining the updated shared guards and preserving
NA's sales-tax declarations. `Invoke-MiSnapApp -Files` over the 30 changed paths
reports no missing dependencies. Staged/unstaged whitespace checks pass, and
there are no unresolved git entries or conflict markers. Scratch files were removed.

Gates recorded for this increment (sales posting update below): posted headers,
journals/ledgers, partial invoicing,
conversions, prepayments, corrections/cancellation, upgrade-tagged open-document
migration, automatic initialization, and financial-consumer snapshot routing
remain separate integration gates. New setup choices stay unavailable.

### Stage 2 sales posted-header increment

The next bounded source increment preserves existing references through ordinary
sales posting in codeunit 80 `Sales-Post`, without changing financial formulas:

- Field 211 `Payment Discount Context ID` on sales shipment, invoice, credit memo,
  and return receipt headers receives the source's exact reference through the
  existing native `TransferFields` paths. No snapshot is created during posting.
- Sales posting validates the source against its persisted header before date
  validation and calculations. Immediately before each native posted-header
  insert, after the existing before-insert events, it verifies the exact source
  reference again. Equivalent but distinct GUIDs cannot be substituted during
  posting.
- Partial shipment/receipt and invoicing retain the same source reference for
  subsequent posting. Separate shipment and later invoicing from the same sales
  order also preserve it. This does not claim integration of Get Shipment Lines
  or other cross-document consolidation paths.
- Legacy posting consumers still read current setup. Until they are routed
  through captured inputs, initialized sales documents can post only when their
  captured inputs and resolved method/combination match effective current
  legacy setup. Drift is rejected before native posting calculations; it does
  not refresh the context or recalculate from newer setup. A null source
  reference retains the legacy posting path and produces no invented snapshot.
- Posted references cannot be replaced, cleared, or backfilled from blank,
  including through `Modify(false)` and rename. Non-null references must exist.
  Other posted metadata updates and normal record deletion remain available.
- Posted-source Copy Document is not integrated by this increment. An explicit
  entry guard rejects a posted sales source carrying a context before target
  deletion, even for an uninitialized target. This prevents the newly matching
  field ID from implicitly initializing that target through `TransferFields`.
  Existing both-null legacy copies remain unchanged.

Nine additional source tests cover direct invoice/credit-memo posting, two
successive partial order and return-order postings, separate shipment/invoicing,
actual setup drift rejection, exact-reference enforcement, legacy null handling,
all four posted-header locks and missing references, and the posted-source copy
gate. Posting cases assert captured references and unchanged net amounts of 100.
These are source additions: compilation and runtime execution remain for author
validation. No compilation, publishing, container tests, or service changes were
performed for this increment.

Scoped `Invoke-Miapp -SkipSync -SkipResolve` propagated the fields to all 31
existing posted-header copies, the posting checks to all 12 `Sales-Post` copies,
and the copy gate to all six `Copy Document Mgt.` copies. Merge conflicts were
resolved while preserving committed country-specific event and tax declarations;
source comparison confirms identical requested deltas in every copy. Miapp's
French header final-newline changes were removed. `Invoke-MiSnapApp -Files` over
the 52 changed paths reports no missing dependencies. Staged/unstaged whitespace
checks pass; there are no unresolved git entries or conflict markers. Scratch
files were removed.

Stage 2 remains incomplete. Purchase/service posting, journal/ledger transfer,
cross-document consolidation and posted-source copying, prepayments,
corrections/cancellation, conversions, upgrade-tagged open-document migration,
automatic initialization, and financial-consumer snapshot routing remain
separate gates. The presence of matching fields in other legacy `TransferFields`
callers is not evidence that those paths are integrated. New setup choices stay
unavailable.

### Stage 2 purchase posted-header increment

The sales posted-header increment is committed. The next bounded source
increment applies the same preservation contract to ordinary purchase posting
in codeunit 90 `Purch.-Post`, without changing financial formulas:

- Field 211 `Payment Discount Context ID` on purchase receipt, invoice, credit
  memo, and return shipment headers receives the exact source reference through
  the existing native `TransferFields` paths. Posting does not initialize or
  replace a snapshot.
- Purchase posting checks the source against its persisted header before date
  validation and calculations. Immediately before each native posted-header
  insert, after the before-insert events, it checks the exact transferred
  reference again. Equivalent but distinct contexts cannot be substituted.
- Partial receipt/return shipment and invoicing retain the source reference for
  subsequent posting. Separate receipt and later invoicing from the same
  purchase order also retain it. Get Receipt Lines and other cross-document
  consolidation paths are not integrated by this increment.
- Initialized purchase documents reject current-setup drift until financial
  consumers can use captured inputs. A stale posting buffer cannot clear or
  replace the persisted context. Legacy null-context posting stays unchanged
  and does not invent a historical snapshot.
- Posted purchase references cannot be replaced, cleared, or backfilled from
  blank, including through `Modify(false)` and rename. Non-null references must
  exist. Unrelated posted metadata updates and normal deletion remain allowed.
- Posted-source Copy Document explicitly rejects a purchase source carrying a
  context before target deletion or header copy, including when the target is
  uninitialized. This prevents the newly matching field from implicitly
  initializing a legacy target. Both-null legacy copies remain unchanged.

Ten additional source tests cover direct invoice/credit-memo posting, two
successive partial order and return-order postings, separate receipt/invoicing,
actual setup drift rejection, exact-reference enforcement, stale buffers,
legacy null handling, the four posted-header locks and missing references,
and the posted-source copy gate. Posting cases assert references and unchanged
net amounts of 100. Successive partial postings use distinct vendor document
numbers. These tests have not been compiled or executed; author validation
remains required. No publishing, container tests, or service changes are part
of this increment.

Scoped `Invoke-Miapp -SkipSync -SkipResolve` propagated the fields to all 31
existing posted purchase header copies, the posting checks to all 10
`Purch.-Post` copies, and the copy gate to all six `Copy Document Mgt.` copies.
The 59 conflict regions in 14 country files were resolved without unrelated
country changes, preserving localized events, NA tax declarations, and IT
prepayment calculations. Unrelated existing W1 documentation pulled in by the
merge was excluded. Source comparison confirms identical requested deltas in
every copy. `Invoke-MiSnapApp -Files` over the 50 changed paths reports no missing
dependencies. Staged/unstaged whitespace checks and source integrity checks
pass; no conflict markers or unmerged entries remain.

Stage 2 remains incomplete. Service posting, journal/ledger transfer,
cross-document consolidation and posted-source copying, drop shipments,
prepayments, corrections/cancellation, conversions, upgrade-tagged
open-document migration, automatic initialization, and financial-consumer
snapshot routing remain separate gates. Matching fields in other legacy
`TransferFields` callers do not prove integration. New setup choices stay
unavailable.

### Stage 2 service posted-header increment

On 2026-12-10, the author reported that the purchase increment compiled
successfully. It is committed. This is author-reported compilation, not a
runtime test result or validation of the service changes below.

The next bounded source increment preserves existing references through
ordinary service posting, without changing financial formulas:

- Field 211 `Payment Discount Context ID` on service shipment, invoice, and
  credit memo headers receives the exact source reference through native
  `TransferFields` and temporary-to-persistent `Copy` paths. Posting does not
  initialize or replace snapshots.
- `Service-Post.PostWithLines` validates the source against persistence and
  effective current legacy setup before date validation, initialization,
  number allocation/commit, and calculations. `Serv-Documents Mgt.` also checks
  its initialization boundary.
- Service posting stages posted headers in temporary tables. Exact-reference
  checks run after the before-insert events both when preparing temporary
  headers and immediately before inserting the three persistent history
  headers. The posting guard deliberately checks through a nontemporary source
  buffer, so modifying both temporary source and posted GUIDs cannot bypass
  the persisted source lock.
- Partial shipment/invoicing and separate shipment followed by invoicing from
  the same service order retain the original reference. Partial consumption
  preserves it on the remaining order and resulting shipment; this does not
  implement context fields or financial routing on service ledger entries.
- Initialized documents reject current-setup drift until financial consumers
  can use captured inputs. Legacy null-context posting remains unchanged and
  does not invent a historical snapshot.
- Posted references cannot be replaced, cleared, or backfilled from blank,
  including through `Modify(false)` and rename. Non-null references must exist.
  Unrelated posted metadata updates and normal deletion remain allowed.

Ten focused source tests cover direct invoice/credit-memo posting, two
successive partial order postings, separate shipment/invoicing, partial
consumption, setup drift rejection, exact-reference enforcement, stale buffers,
temporary-source mutation, legacy null handling, and all three posted-header
locks and missing references. Invoice and credit memo cases assert unchanged
net amounts of 100. Compilation and runtime execution remain for author
validation; no publishing, container tests, or service changes are performed.

There is no ordinary posted-service Copy Document entry point analogous to
sales/purchases in the inspected source: report `Copy Service Document` copies
service contracts, not posted invoices or shipments, and is unchanged. Get
Service Shipment Lines and cross-document consolidation remain separate gates;
matching header fields do not establish that those paths are integrated.

Scoped `Invoke-Miapp -SkipSync -SkipResolve` completed without conflicts.
Source comparison confirms identical requested deltas in all four existing
posted-header copies and all three copies of each posting codeunit, preserving
country-specific source. `Invoke-MiSnapApp -Files` over the 13 changed paths
reports no missing dependencies. Source checks confirm the six temporary/final
insert guards in each `Serv-Documents Mgt.` copy, the early posting guards,
unique field IDs, ten added tests with unique procedure names, and all nine
historical table-event subscriptions. Staged/unstaged whitespace checks pass;
no conflict markers or unmerged entries remain.

Stage 2 remains incomplete. Journal/ledger transfer, cross-document
consolidation and historical-source reuse, drop shipments, prepayments,
corrections/cancellation, document-deletion placeholders, conversions,
upgrade-tagged open-document migration, automatic initialization, and
financial-consumer snapshot routing remain separate gates. New setup choices
stay unavailable.

### Stage 2 journal/ledger source increment

The current source increment restores the W1 context foundation, its tests,
the Foundation UI permission, and ES capture/replay policy subscribers that
were lost while incorporating PR #14004. It also restores ES/NA context-aware
Copy Document guards without replacing their country-specific logic.

Field 211 `Payment Discount Context ID` carries the document reference to
sales, purchase, and service journal lines and then to customer/vendor ledger
entries. W1 and country posting paths use an in-memory copy of setup with
captured discount inputs for the initial payment-discount base calculation;
unrelated setup, including the grace period, remains live. ES and IT keep
their distinct calculation paths. Null-context journal lines continue to use
legacy setup. Focused source tests check ledger-reference transfer and
captured-versus-live journal discount bases.

This is not a completed financial-consumer migration. Settlement/application,
VAT adjustment, other document calculations, prepayments, historical-source
reuse, and open-document migration still need captured-input routing and
runtime validation. Initialized documents continue to reject setup drift;
the new setup choices remain unavailable. Compilation and runtime tests for
this increment are left to the author; source-level checks alone cannot
establish posting behavior.

### Stage 2 captured-consumer source increment

The next source increment routes the identified payment-discount consumers
through the context of the document or applied entry that owns the calculation:

- Sales, purchase, and service discount validation uses the captured VAT
  tolerance. Sales/purchase VAT-line updates use a document-specific setup
  buffer rather than changing the shared setup record.
- BE sales/purchase allocation uses captured VAT-adjustment settings while
  retaining its document/VAT-group arithmetic.
- ES sales, purchase, and service discount calculations, VAT buffers, and
  prepayment option decisions use the source header's captured ES options.
  ES item journal lines carry the source context into item-charge cost
  calculation. The VAT buffer stores its own context, including across
  filtered temporary rows, rather than relying on a global current document.
- Application evaluates VAT adjustment for each applied invoice's ledger
  context, not the payment's context. Application and payment-void journal
  lines retain the source ledger reference; unapplication recognizes the
  historically posted VAT adjustment even after a setup change. Null contexts
  continue to use live legacy setup.

Focused source tests cover captured-versus-live journal and document inputs,
ES formulas and VAT-buffer attribution, and application with different invoice
contexts. Compilation and runtime execution of this increment remain for
author validation. Posting, Copy Document, and archive guards still reject
setup drift where other lifecycle paths are not yet integrated; routing a
consumer does not by itself enable the new setup methods or migrate open
documents. Cross-document consolidation, historical posted-source reuse,
corrections, and upgrade-tagged migration remained separate gates at that
increment; the lifecycle work below addresses supported copy and correction
paths.

### Stage 2 lifecycle source increment

The lifecycle increment extends the captured-context contract without enabling
new setup methods. It supersedes the posted-source copy restrictions recorded
in earlier increment notes:

- Sales/purchase quote and blanket-order conversion and service quote conversion
  preserve the source context before inserting the new order. Sales/purchase
  corrective credit memos and credit-memo cancellation likewise preserve the
  historical source reference instead of capturing today's settings.
- Posted sales/purchase shipment, receipt, invoice, return, and credit-memo copy
  paths retain the target's locked context. Equivalent snapshots can be copied
  without recalculation; incompatible snapshots require Recalculate Lines.
  Legacy posted sources without a snapshot can be copied into an initialized
  target only through explicit target-context recalculation. This does not
  initialize or rewrite historical headers.
- Invoice/credit-memo copies reject nonblank system-created lines when their
  amounts cannot be recalculated for the target context. Full-document preflight
  runs before changing the target; direct posted-line copy APIs also check the
  selected source contexts before inserting target lines.
- Sales/purchase prepayment posting checks context compatibility before posting
  work starts. Prepayment invoices and credit memos retain the order context,
  and customer/vendor and balancing journal entries carry it into settlement.

Focused source tests cover conversion, correction/cancellation, posted-copy
compatibility and rejected copies, and prepayment invoice/credit-memo context
and amounts. Copy Document changes are propagated to IT, NA, RU, and ES while
preserving localized logic. Compilation and runtime execution remain for
author validation.

This is not completion of all lifecycle and rollout gates. Automatic
initialization of newly created documents and upgrade-tagged open-document
migration are not implemented. Cross-document consolidation and broader
financial/localization scenarios remain open. Copy, conversion, correction,
prepayment, posting, and restore operations still reject setup drift where live
setup consumers have not been fully integrated; new setup choices remain
unavailable.

### Feature-gated initialization and migration source increment

**Agreed activation:** one `GlobalPaymentDiscount` Feature Key, disabled by
default in W1, BE, and ES. The AL side is now connected to the standard
`Feature Data Update` interface through `Feature To Update - BaseApp`.
The platform-provided key must be provisioned with `Enabled = None` and
`Data Update Required = true`; this repository does not define or insert
records into the read-only system Feature Key table. Do not assign an automatic
enablement date before the financial and lifecycle gates pass.

`Feature - Payment Discount` requires both `Feature Management Facade.IsEnabled`
and a company migration tag before automatic capture is active. Activation
validates effective legacy settings, backfills only missing sales, purchase,
and service header contexts, and retains existing snapshots. It changes no
lines, amounts, posted headers, or archives. The update forbids intermediate
commits and writes its completion tag only after all three document families
have been processed. Rerunning does not replace snapshots or modify already
initialized documents; later reactivation also backfills legacy documents
created while the feature was disabled.

Normal persistent header insertion captures a context before insert-trigger
initialization. Repeated `InitRecord` calls do not refresh it, and transferred
references are retained. Temporary buffers are not initialized. Triggerless
insertion of an uninitialized persistent header is rejected once capture is
active. Missing contexts on persisted documents then produce an explicit
initialization/migration error rather than silently reading live setup.
Incomplete company feature status is locked through legacy header insertion
so activation cannot miss an in-flight document; creation during an updating
status is rejected. Concurrency and performance require author validation.

Switching the feature off affects automatic initialization, not the meaning
of existing captured documents. Legacy calculation dispatch remains unchanged
while disabled. This increment does not expose new global calculation methods
or replace BE/ES policy dispatch.

There is an explicit active-feature boundary for legacy historical correction
and cancellation: a missing original snapshot is rejected, not replaced with
today's setup. Ordinary historical copying retains the approved explicit
target-context recalculation path. Historical correction adapters and full
financial/localization validation remain release gates.

Focused source regressions cover disabled creation, migration-gated capture,
retained inputs after disabling, preservation of amounts and history,
idempotent reruns, rollback of partial updates and the completion tag, and
creation during migration. Compilation and runtime execution remain for
author validation. This increment supersedes the preceding notes that
automatic initialization and migration were not implemented.

### Shared discount formulas and VAT-buffer source increment

The next app-only increment moves the four ES invoice/payment-discount formulas
into internal overloads of the shared `Payment Discount Policy`. ES retains its
public policy implementation, selection subscriber, validation rules, and
option-to-enum adapter, but delegates the arithmetic to W1. The same adapter
resolves snapshot combinations and calculation combinations. Conditional modes
still leave payment discounts on lines and their remainders untouched. Legacy
blank remains valid for invoice discounts and invalid for invoice-line deduction.
Invoice discounts retain supplied currency precision; payment discounts retain
rounding to `0.01`, signed amounts, and caller-owned remainders.

`VAT Amount Line.SetInvoiceDiscountPercent` now calls the existing policy entry
point instead of keeping a separate ES formula switch. The shared routine applies
the buffer's captured context, preserves per-VAT-identifier remainder resets,
and compensates for an invoice-discount amount changed by field validation.
Context compatibility is checked across the entire selected buffer before any
amounts change; mixed legacy/captured or incompatible captured groups fail
explicitly. Equivalent snapshots need not share an identifier.

The existing ES temporary-buffer fields `Line Discount Amount` (10703) and
`Payment Discount Context ID` (10707), and `SetPaymentDiscountContext`, are now
available in W1 without changing their ES identities. Shared context-management
subscribers transfer sales, purchase, and service context IDs after VAT-group
calculation. The former ES subscriber object remains as a compatibility shell.
All seven physical country copies of `VAT Amount Line` retain their tax fields,
keys, and localized recalculation, including BE lowered bases and ES EC resets.

Five shared regression test sources cover all four signed formulas, distinct
rounding scopes, zero/blank behavior, mixed-context preflight, and actual VAT
buffer creation for all three document families. Two ES regression sources cover
captured-formula calculation after setup drift and explicit rejection of an
unknown formula without changing buffer amounts. Existing ES document, cost,
settlement-discount, combination, and grouped-rounding tests remain unchanged.

The author will provision the default-off platform Feature Key in a separate PR.
This increment does not expose global setup choices or change built-in company
policy selection. At this increment, shared BE allocation/ledger integration, authoritative setup
and compatibility adapters, safe legacy historical correction, and the full
financial/lifecycle validation matrix remain unfinished. Changes are unstaged;
no compilation, publishing, or runtime tests are performed by the assistant.

### Shared BE allocation and ledger source increment

The internal `Payment Discount Allocation` codeunit now owns cumulative and
VAT-group-proportional lowered bases and conditional document discounts. Sales
and purchase lines and posting routines use these helpers, including partial
quantities, signed amounts, group remainders, cumulative FCY conversion, reversal,
invoice-rounding lines, and totals. The existing BE lowered-base field (11301) is
available in W1 with its original identity. BE reverse-charge and non-deductible
VAT behavior and its purchase calculation override events are retained.

Selection uses the captured method without consulting current feature enablement.
For uncaptured sources, an additive BE subscriber retains legacy document
allocation; W1's legacy default is unchanged. Sales and purchase conditional
discounts retain the VAT-inclusive base only when VAT adjustment is enabled.
Service retains its original VAT-base-only discount calculation. Its shared
posting path no longer treats an existing conditional discount as an immediate
invoice deduction. Service VAT-base remainders are carried after the line base
has been rounded, including VAT-inclusive prices, rather than from the former
BE subscriber's premature VAT-exclusive callback. The former BE subscriber
object remains as a compatibility shell, preventing duplicate calculations.

Sales prepayment buffers use the existing BE payment-percentage reduction;
purchase prepayments retain the shared behavior BE already inherited. The shared
journal posting callback transfers original and remaining document discount
amounts for system-created entries, including original LCY rounding. Manual
journals still calculate the possible discount normally. Native application,
unapplication, and reversal continue consuming the stored ledger discount amounts
and the previously integrated context provenance; their arithmetic is unchanged.

Seven shared regression sources cover captured-method selection and missing
contexts, signed group rounding, currency and zero-group boundaries, system-created
versus manual journal posting, service conditional discounts with VAT adjustment,
and VAT-inclusive service remainder propagation. The existing BE financial,
prepayment, FCY, application, and reversal suites remain the runtime regression
gate. All 61 affected physical country copies are integrated, preserving country
tax, EC, Full GST, and additional-currency logic.

This is a source integration, not an enablement or financial-validation sign-off.
Global setup controls and authoritative method selection and safe legacy-history
adapters remain unfinished. Existing posting setup-compatibility guards remain:
explicitly constructing a document-method context alone does not enable a new W1
document posting mode. The platform key and runtime validation remain author-owned.
Changes are unstaged; no compilation, publishing, or runtime tests are performed
by the assistant.

### Captured calculation policy source increment

General Ledger Setup now has additive document-context overloads for invoice
discounts, line payment discounts, and line amounts used for VAT. A nonnull
context selects the shared policy from its immutable method and combination,
independently of current feature enablement or the legacy ES selector. The
policy instance is local to the call; calculation remainders remain caller-owned.
Missing snapshots fail explicitly. Null contexts continue through the original
country policy selector.

The VAT-buffer invoice-discount setter and the sales and purchase VAT line
updates use these explicit context overloads. This removes their remaining
dependence on live country selection without adding temporary projection fields
to the persisted General Ledger Setup table or changing the public policy
interface. Existing public signatures and the legacy selection event remain
unchanged. Extensions can select additional captured behavior through
`OnAfterGetContextPaymentDiscountPolicy`, which receives the projected captured
setup and context ID; the legacy event remains the selector for null contexts.

Four shared regression sources cover captured formula selection, interleaved
rounding remainders, conditional versus immediate invoice deduction, missing
snapshots, null-context compatibility, and extension selection with captured
settings without mutating the caller's setup. This increment does not expose new
company setup controls or relax the posting and historical compatibility guards.
Global configuration, remaining shared ES posting consumers, and author-owned
runtime validation remain delivery gates.

### Shared invoice-line discount preparation source increment

Sales, purchase, and service discount calculators now prepare immediate payment
discounts through shared, explicit context-aware paths. They preserve the ES
invoice-discount preparation precisions (`0.00001` for sales/service and `0.01`
for purchases), caller-owned document remainders, G/L-account exclusions,
quantity eligibility, and the existing charge/prepayment validation boundaries.
Payment discount calculation does not require an invoice-discount record or
invoice-discount eligibility.

An additive captured-context overload also selects whether payment discounts
are calculated on lines. Sales and purchase confirmation prompts use that
selection, including after feature disablement, while retaining the original
localized labels. Null contexts still select the legacy country policy.

ES retains thin adapters for its legacy line-preparation path and existing
`Ignore Discounts` account setting. The shared selector does not allow that
legacy adapter to clear conditional document discounts. The former ES service
discount-preparation subscriber is removed; its other EC and document subscribers
are unchanged. Sales/purchase ES helpers match the shared implementations while
retaining native charge-item eligibility, vendor-discount discovery, VAT/EC sums,
and surrounding public hooks. All 17 affected physical country copies are
integrated.

Five shared regression sources cover each document family's captured calculation
without invoice-discount setup, repeated calculation, separate invoice eligibility,
conditional-document selection, missing snapshots, and excluded-account handling.
This increment prepares line discounts; it does not complete the remaining shared
VAT/posting/ledger consumers or expose global setup controls. Default-off rollout
and existing posting/historical guards remain unchanged. Compilation and financial
runtime validation remain author-owned.

### Shared VAT/posting/ledger and global setup source increment

The app source now routes VAT recalculation, sales/purchase/service posting,
invoice payment-discount accounts, item-charge value entries, and ledger
discount initialization through the document's captured method. Zero net VAT
groups are guarded, and temporary VAT recalculation rejects incompatible
contexts before changing amounts. Existing Full VAT/Sales Tax distinctions,
ES EC and legacy ledger rules, BE non-deductible VAT handling, and native
country rounding/ACY/prepayment branches are retained. Native IT installment
posting keeps its legacy ledger calculation and allocates explicitly global
document/already-taken discounts across payment terms without duplicating totals.
All affected physical country copies are integrated.

General Ledger Setup now stores the selected method/combination and separate
company-initialized and explicitly-configured markers. Company migration
initializes defaults from the effective legacy policy without enabling a new
calculation method. A feature-gated, atomic Configure Payment Discount dialog
changes the method and combination together after company migration. Immediate
deduction requires a nonblank combination, no payment-discount VAT adjustment,
and zero VAT tolerance. ES native options are synchronized only after explicit
global configuration.

Only newly initialized documents capture configured choices. Existing
documents, archives, posted records, and compatible copies retain their immutable
snapshots after setup changes or feature disablement. An additional immutable
profile marker distinguishes new global accounting behavior from legacy ES
purchase/service reporting. No current setup is stamped onto legacy history.

Ten focused regression sources cover configuration readiness/validation,
idempotent legacy initialization, new-document-only capture, VAT recalculation
and mixed-context rejection, sales/purchase VAT groups and immediate ledger
posting, and zero-net service posting. The copy/setup-drift regression now
accepts compatible captured contexts independently of live setup.

This is source implementation, not release or financial-runtime acceptance.
Compilation and runtime validation remain author-owned. The default-off platform
`GlobalPaymentDiscount` key is supplied in a separate PR; the app does not insert
it. Automatic correction/cancellation of legacy history without a snapshot
continues to fail explicitly, pending a separately validated historical adapter.

## Goals and boundaries

- Make the existing W1, BE, and ES calculation behaviors available through
  country-neutral configuration.
- Preserve existing financial results and supported setup combinations on upgrade.
- Use shared calculation and allocation logic across sales, purchases, and service.
- Preserve extension compatibility and country-specific tax/reporting requirements.
- Remove localized arithmetic only after its shared replacement has equivalent coverage.

This work must not redesign payment terms, replace existing VAT setup, change
rounding rules incidentally, or move country-specific reporting presentation into
the generic calculation engine.

## Financial invariants

Three concepts must remain separate:

1. **Conditional settlement discount:** the discount is earned when payment meets
   the applicable terms; it is not deducted from invoice totals immediately.
2. **Upfront VAT-base reduction:** VAT can be reduced before payment without
   turning the conditional discount into an unconditional invoice deduction.
3. **Immediate invoice-line deduction:** the discount reduces invoice amounts
   during document calculation and must not also generate a second settlement discount.

In particular, BE's conditional discount must not become ES's invoice-line
deduction. An implementation is incorrect if it changes the payable amount or
payment-application behavior merely because both methods reduce a VAT base.

Additional invariants:

- Document totals, VAT buffers, posted entries, and inventory costs must reconcile.
- Preserve signed amounts, credit-memo behavior, rounding order, and remainder scope.
- Company setup changes must not silently reinterpret existing documents.
- Posted history must not be recalculated from current company setup.
- Unsupported configurations must produce actionable errors, not silent fallback behavior.

## Existing behavior and abstraction

| Area | W1 | BE | ES |
| --- | --- | --- | --- |
| Conditional discount | Calculated for customer/vendor ledger entries | Includes document/VAT-group calculation and allocation | Supported outside invoice-line mode |
| Upfront VAT reduction | Existing VAT Tolerance % and document VAT Base Discount % mechanisms | Uses these mechanisms with localized allocation and rounding | Separate from invoice-line deduction |
| Immediate invoice deduction | No equivalent standard mode in the reviewed baseline | Not the normal conditional-discount behavior | Calc. Pmt. Disc. on Lines |
| Discount combinations | Standard sequential calculation | Primarily standard calculation | Four additive/sequential combinations |

This is the working baseline from the earlier analysis, not an exhaustive audit of
every country branch. Characterization tests must establish the exact supported
setup combinations and posting results before code is moved.

### What PR #14004 provides

The proposed `Payment Discount Policy` interface separates:

- VAT-adjustment validation from payment-discount-posting validation.
- Whether VAT adjustment or invoice-line discount calculation applies.
- The amount used for VAT calculation.
- Invoice-discount and line-payment-discount formulas.
- The payment-discount base used during ledger posting.

Its calculation remainders belong to callers and must survive between the
appropriate document lines. The ES implementation is selected through
`OnAfterGetPaymentDiscountPolicy`.

The policy does not by itself consolidate every VAT allocation, service,
prepayment, inventory-cost, or reporting path. Those consumers are explicit scope
for this plan.

## Proposed global configuration

Add two enum fields to General Ledger Setup:

| Field | Values | Purpose |
| --- | --- | --- |
| Payment Discount Calculation Method | Conditional - ledger; Conditional - document/VAT-group; Deduct on invoice lines | Select calculation timing and allocation behavior |
| Discount Combination | The four combinations below | Select formula bases for invoice-line deduction |

Keep the existing `Pmt. Disc. Excl. VAT`, `Adjust for Payment Disc.`, and
`VAT Tolerance %` fields. Document how they interact with the new method and
validate supported combinations centrally. Do not add replacement Booleans for
capabilities those fields already express.

The combination field is intended to be applicable to invoice-line deduction.
Before enforcing that restriction on upgraded companies, verify legacy ES
configurations, including records changed without field validation.

Do not introduce a separate "Belgian rounding" switch initially. Put the existing
allocation behavior in the document/VAT-group method. Add another setting only
if characterization establishes an independently useful behavior.

New-company defaults should preserve existing localization behavior. Existing
companies must be migrated from effective runtime behavior, not country alone.

### Discount-combination formulas

Let:

- `G` be the eligible amount before line discount.
- `L` be the line discount amount.
- `N = G - L` be the amount after line discount.
- `I` be the calculated invoice discount.
- `i` and `p` be invoice- and payment-discount percentages.

The formulas below describe bases before the existing rounding and allocation
rules are applied. Eligibility, VAT treatment, and sign handling remain part of
the document calculation.

| Existing ES combination | Invoice-discount base | Payment-discount base |
| --- | --- | --- |
| Line + Invoice + Payment | `G` | `G` |
| Line + Invoice * Payment | `G` | `N - I` |
| Line * Invoice + Payment | `N` | `G` |
| Line * Invoice * Payment | `N` | `N - I` |

Thus `I = invoice base * i / 100`, and the line payment discount is based on
`payment base * p / 100`, with existing remainder and rounding behavior preserved.
The captions must not substitute for these explicit formula definitions.

### Legacy ES details

- `Discount Calculation` also has a blank option. The reviewed policy treats blank
  as the sequential invoice-discount base but requires a nonblank value when
  calculating a payment discount on lines. Preserve that distinction.
- The reviewed ES line-payment formula rounds to `0.01`; invoice discounts use
  the supplied currency rounding precision. Preserve this initially rather than
  silently applying currency precision to both.
- VAT-adjustment validation uses the ES option, while some ledger decisions use
  the existing global Booleans. Migration must evaluate both.
- Do not collapse `CheckVATPaymentDiscountAdjustment` and
  `CheckPaymentDiscountPosting` into one validation.

## Target architecture

### Shared policy and allocation

Select built-in W1 behavior from global configuration rather than an unconditional
ES subscriber. Retain the extension point for genuinely additional behavior.

Reuse shared formulas for document lines and VAT buffers. In particular,
`VAT Amount Line.SetInvoiceDiscountPercent` must not retain an independent ES
combination switch after consolidation.

Keep arithmetic separate from allocation state. Callers own remainders; explicitly
define when those remainders reset, including document and VAT-group boundaries.
Avoid a mutable singleton or shared state that could leak across documents.

Preserve existing public methods and events. If document context requires a new
contract, introduce an additive entry point or versioned interface rather than
adding required members to an interface already implemented by extensions.

### Document calculation context

Resolve the persistence design before connecting new methods to posting.
Capture the effective calculation method, applicable combination, and any mutable
setup inputs needed to reproduce the document's calculation.

Cover sales, purchase, and service documents, including:

- Creation, copying, archiving/restoring where supported, and posting.
- Partial shipment/invoicing and the remaining uninvoiced quantity.
- Prepayments, credit memos, corrections, and cancellation flows.
- Posted-document data required by subsequent application or reversal.

The current policy accepts `GLSetup`. Posting must not therefore resolve all
calculation behavior afresh from live company setup. Define an explicit
document-aware context while preserving existing callers.

Establish context for existing open documents before users can change the new
setup. Prefer upgrade backfill where feasible; if scale requires deferred
initialization, define a mechanism that cannot use a later, changed setup.
Do not recalculate posted amounts.

**Confirmed decision (2026-12-08):** lock the captured method and combination.
Users cannot change them on an existing document, even while the document is
open or after reopening it. Changing company setup applies only to newly
initialized documents; it must not refresh existing snapshots.

The lock does not make the entire document read-only. Existing operations on
payment terms, discount percentages, quantities, and dates remain available
under their existing validation rules. They must use the document's captured
calculation context rather than silently selecting a different method.

#### Stage 2 implementation contract

Implement Stage 2 in reviewable increments. The following lifecycle rules apply
to the persistence implementation; they are not claims of implemented behavior.

- Use an explicit initialization marker. A default enum value must not be
  mistaken for an initialized snapshot or trigger a fallback to current setup.
- Capture the effective method, combination, and required setup inputs before
  the first discount calculation. Preserve the existing document-level
  `Payment Discount %` and `VAT Base Discount %`; do not replace them with
  company defaults.
- Initialize a genuinely new document once. Do not refresh its context from
  generic `InitRecord` calls: sales, purchase, and service headers can invoke
  those procedures again while initializing customer, vendor, or contact data.
- Preserve the captured context through posting, partial invoicing, archive and
  restore, and document conversions that continue an existing transaction.
  Initialization during those flows must not overwrite transferred context.
- Reject method or combination changes centrally, not only through page
  `Editable` properties. Cover validated field changes and record modifications;
  internal initialization, upgrade, and supported transfer paths need explicit
  handling rather than a general bypass.
- Keep the existing policy interface and extension-selection event compatible.
  Add document-aware entry points instead of requiring new interface members,
  and do not remove the ES subscriber before its replacement is complete.
- Migrate existing open documents before allowing company setup changes.
  Migration must be company-scoped, upgrade-tagged, and idempotent. Persist the
  effective legacy settings without recalculating amounts. An absent context
  after migration is an explicit error, not permission to read newer setup.
- Do not stamp current setup onto historical posted documents or archives and
  represent it as their original context. Copying or correcting legacy history
  without a reliable context needs an explicit compatibility rule before the
  affected method is exposed.
- Preserve legacy ES blank-combination semantics separately from an
  uninitialized context. Do not normalize blank into one of the four formulas
  when line-discount calculation would have rejected it.
- Keep new setup choices unavailable until their calculation, posting, transfer,
  and migration paths are complete. Persisting metadata alone is not a rollout
  gate passing.

**Confirmed Copy Document rule (2026-12-09):** retain the target's locked context.
An incompatible source requires explicit recalculation through a supported
target-context-aware path; otherwise reject the operation. Equivalent snapshots
need not share a GUID. The ordinary-copy and archive increments above implement
guarded legacy-compatible paths; posted historical sources and setup-drift
recalculation still require lifecycle/consumer integration before exposure.

Initial source inspection identifies these integration points:

| Area | Source and integration concern |
| --- | --- |
| Sales creation | `Sales\Document\SalesHeader.Table.al`: `OnInsert`, `InitInsert`, and repeated `InitRecord` paths |
| Purchase creation | `Purchases\Document\PurchaseHeader.Table.al`: the same paths, including `SkipInitialization` |
| Service creation | `Service\Document\ServiceHeader.Table.al`: initialization and cached General Ledger Setup |
| Sales/purchase archive | `Utilities\ArchiveManagement.Codeunit.al`: header `TransferFields`, insert, and restore validation ordering |
| Service archive | `Service\Archive\ServiceDocumentArchiveMgmt.Codeunit.al`: storage and restore reference preservation |
| Copy and corrections | `Utilities\CopyDocumentMgt.Codeunit.al`: include-header/recalculate options and existing-target preservation |
| Service upgrade pattern | `Service\Upgrade\ServUpgradeBaseApp.Codeunit.al`: per-company upgrade, preconditions, and upgrade tags |

These paths are relative to `src\Layers\W1\BaseApp`. Service copy/conversion,
prepayments, posted-header and journal transfer, and financial-consumer routing
must also be traced before their implementation is declared complete. The
legacy ES mapping and guarded archive paths are described in the increments above.

### Posting and downstream consumers

| Consumer | Required behavior |
| --- | --- |
| Sales, purchase, and service lines | Apply one shared formula definition and document context |
| VAT amount lines and posting buffers | Reconcile discount bases, VAT amounts, and grouped rounding |
| BE document allocation | Preserve conditional discounts, reduced-base remainders, and grouping |
| Customer/vendor ledger posting | Preserve document-calculated conditional discount amounts |
| Invoice-line deduction | Prevent a second settlement discount on the same deduction |
| Prepayments and partial invoices | Allocate only the applicable amounts without cumulative drift |
| Item charges and value entries | Reflect invoice-line discounts consistently in costs |
| Application/unapplication | Preserve eligibility and reverse/reapply the original posting behavior |
| Statistics, reports, and electronic documents | Consume amounts consistent with posting |

Include zero-rated, reverse-charge, and non-deductible VAT scenarios when defining
allocation boundaries. Preserve country-specific tax adapters where appropriate.
For example, BE PEPPOL compensation-line presentation should remain in PeppolBE,
consuming shared calculated amounts.

## Migration and compatibility

| Existing effective behavior | Target method |
| --- | --- |
| W1 ledger calculation | Conditional - ledger |
| BE document/VAT-group allocation | Conditional - document/VAT-group |
| ES conditional behavior | Conditional method established by characterization |
| ES Calc. Pmt. Disc. on Lines | Deduct on invoice lines, preserving its combination |

Migration requirements:

1. Inventory effective ES option/Boolean combinations and identify contradictions.
2. Define actionable remediation for contradictory configurations before rollout.
   Do not silently normalize them or select a convenient default.
3. Use repository-standard, idempotent company upgrade mechanisms.
4. Preserve open-document behavior through the context migration.
5. Keep legacy fields as compatibility adapters during a defined transition.
6. Establish one authoritative configuration source and prevent synchronization loops.
7. Retain existing option ordinals, field IDs, public events, and extension-facing
   APIs during the compatibility phase.
8. Obsolete adapters only after their consumers and upgrade dependencies are removed
   according to the repository's supported compatibility lifecycle.

Do not remove the ES policy subscriber until configuration, migration, and shared
consumer coverage are ready together.

## Delivery plan

### Stage 1: Compatibility baseline

- Refresh PR #14004 and its extraction dependency.
- Establish characterization coverage for W1, BE, and ES.
- Preserve all existing validation, formulas, posting results, and rounding.

**Exit:** the abstraction is financially behavior-preserving.

### Stage 2: Global setup and document context

- Add enums, setup fields, page controls, tooltips, and central validation.
- Define built-in policy selection and extension compatibility.
- Implement document-context persistence, transfer, and open-document migration.
- Keep newly exposed methods unavailable until their complete posting path is ready.

**Exit:** setup selection is deterministic and later setup edits cannot reinterpret
existing documents.

### Stage 3: Shared ES calculations

- Move the four formula combinations into shared implementations.
- Route line and VAT-buffer calculations through them.
- Include service and dependent inventory-cost consumers.
- Preserve blank-option and rounding compatibility.

**Exit:** shared invoice-line deduction matches legacy ES results.

### Stage 4: Shared BE allocation and ledger integration

- Move document/VAT-group allocation and remainder handling.
- Preserve upfront VAT reduction without immediate invoice deduction.
- Integrate conditional discount amounts with ledger posting.
- Complete prepayment, partial-invoicing, and application/reversal paths.

**Exit:** BE-equivalent allocation reconciles end to end, and immediate deductions
never generate a duplicate settlement discount.

### Stage 5: Migration and controlled exposure

- Complete company migration and legacy-field adapters.
- Enable supported methods only after their validation gates pass.
- Verify new-company defaults and upgraded-company behavior.
- Remove unconditional local dispatch only when shared paths are complete.

**Exit:** upgrades preserve financial behavior and rerunning migration changes nothing.

### Stage 6: Local cleanup

- Remove redundant localized arithmetic incrementally.
- Retain tax/reporting adapters and necessary compatibility APIs.
- Document support boundaries and eventual obsoletion of legacy setup.

**Exit:** shared logic owns the consolidated calculations without country-specific
duplication.

Use reviewable PRs for these stages; do not combine all financial and migration
changes into one unreviewable diff. Each W1 layer change with country copies must
include propagation through `Invoke-Miapp` and review of integration conflicts.

## Validation and release gates

Start with existing tests:

- `src\Layers\BE\Tests\Local\PaymentDiscount.Codeunit.al`
- `src\Layers\ES\Tests\Local\ERMPaymentDiscount.Codeunit.al`
- `src\Layers\W1\Tests\ERM-Application\ERMVATWithPaymentDiscount.Codeunit.al`
- `src\Layers\W1\Tests\ERM-Application\ERMPaymentDiscApplication.Codeunit.al`
- `src\Layers\W1\Tests\ERM-Purchase\ERMPmtDiscforCustVendor.Codeunit.al`
- `src\Apps\BE\PeppolBE\Test\src\PEPPOL30BEPmtDiscountTests.Codeunit.al`

Confirm paths and test availability against the implementation branch. Extend
existing suites where practical; do not test only isolated policy return values.

| Dimension | Required scenarios |
| --- | --- |
| Methods | W1 conditional ledger, BE-style conditional allocation, immediate deduction |
| Documents | Sales, purchases, service; invoices and credit memos |
| Combinations | All four formulas, legacy blank, invalid configurations |
| VAT | Prices including/excluding VAT, mixed rates, zero rates, reverse charge, non-deductible VAT |
| Rounding | LCY/foreign currency, non-0.01 precision, signed amounts, accumulated remainders |
| Lifecycle | Prepayments, partial invoicing, copy/correct/cancel, setup change after creation |
| Ledger | Full/partial payment, inside/outside discount dates, application/unapplication |
| Costs | Item charges and item/value-entry amounts affected by invoice-line deduction |
| Upgrade | W1/BE/ES defaults, effective ES combinations, contradictions, open documents, rerun |
| Presentation | Statistics, posted reports, electronic-document adapters |

Use deterministic examples with independently calculated expected amounts. Include
cases where the methods intentionally differ so accidental convergence cannot pass.

Release requires:

- Equivalent existing-company document and posting results.
- Correct newly enabled methods across all supported document families.
- Reconciliation of invoice, VAT, ledger, and cost amounts.
- No duplicate settlement discount.
- Stable existing documents after setup changes.
- Idempotent migration with explicit contradictory-configuration handling.
- Compatible extension contracts and complete country propagation.
- Successful affected-app compilation without new warnings and relevant runtime
  tests, performed through the agreed build/test process.

The author has reported the initial ES and BE tests verified. Broader validation
remains subject to the matrix above; source review and propagation checks are not
substitutes for compilation and runtime evidence for subsequent changes.

## Decisions to close before implementation

| Decision | Required outcome |
| --- | --- |
| Exact BE allocation contract | Characterize grouping, rounding resets, VAT interactions, and ledger transfer |
| Complete legacy ES mapping | Specify behavior for every supported option/Boolean combination |
| Blank combination | Preserve legacy behavior without inventing an implicit invoice-line formula |
| Rounding precision | Preserve current results; treat any harmonization as a separate behavior change |
| Document context | Define fields, API, transfer rules, and open-document upgrade strategy |
| Existing-document edits | Resolved: the captured method and combination are locked; existing payment-term and amount edits retain their normal validation |
| Legacy posted-source reuse | Resolved: require explicit target-context recalculation into an initialized target; do not infer or stamp historical settings |
| Contradictory setup | Define diagnostics and supported remediation without silent normalization |
| Rollout | Define availability gating and the compatibility-adapter lifecycle |

These are implementation gates, not permission to guess financial behavior.

## Source map

Paths are relative to the repository root. Policy files listed here are from the
reviewed PR branch and may not yet exist on the implementation baseline.

| Source | Relevance |
| --- | --- |
| `src\Layers\W1\BaseApp\Finance\GeneralLedger\Setup\PaymentDiscountPolicy.Interface.al` | Proposed policy contract and caller-owned remainders |
| `src\Layers\W1\BaseApp\Finance\GeneralLedger\Setup\PaymentDiscountPolicy.Codeunit.al` | W1 validation, formula, and ledger-base behavior |
| `src\Layers\ES\BaseApp\Local\Finance\GeneralLedger\Setup\PaymentDiscountPolicyES.Codeunit.al` | ES policy formulas, blank handling, rounding, and subscriber |
| `src\Layers\ES\BaseApp\Finance\GeneralLedger\Setup\GeneralLedgerSetup.Table.al` | Legacy ES options and setup validation before extraction |
| `src\Layers\ES\BaseApp\Finance\VAT\Calculation\VATAmountLine.Table.al` | Combination-dependent invoice-discount calculation |
| `src\Layers\BE\BaseApp\Finance\VAT\Calculation\VATAmountLine.Table.al` | BE VAT-buffer comparison point |
| `build\scripts\Miapp\README.md` | Country-layer propagation procedure |
| `.github\actions\VerifyMiappSync\action.ps1` | CI propagation check entry point |
