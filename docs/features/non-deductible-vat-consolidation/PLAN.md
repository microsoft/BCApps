# Non-Deductible VAT Consolidation - Implementation Plan

> Status: Architecture direction agreed; detailed design and accounting approvals pending
> Reviewed baseline: `main`, commit `4e2fd308b7`
> Last updated: 2026-12-21

WP01 repository inventory is complete in
[REQUIREMENTS.md](REQUIREMENTS.md), including proposed dispositions,
source evidence, regression gaps, and open approval decisions D01-D11.
Accounting and external compatibility sign-off is not complete.

WP02 fixture expectations in [FIXTURES.md](FIXTURES.md) were approved by the
user on 2026-12-18, including the W1 base split for new BE entries and W1
non-deductible-first rounding for new NO entries. Eight characterization
tests are prepared. AL validation and statutory/compatibility rollout gates
remain pending.

## 1. Objective

Provide one W1 Non-Deductible VAT solution for new transactions across BE,
NO, IT, ES, and CZ, without dedicated country Non-Deductible VAT apps or
country-specific calculation/posting algorithms.

Use one canonical percentage, amount model, and posting route. Move reusable
business capabilities into W1 rather than preserving country branches.
Retain only demonstrated statutory integration and historical compatibility.
Preserve accounting requirements, not legacy implementation details.

The preferred target is also one persisted VAT-base representation for new
entries. A different existing representation is not, by itself, evidence of
a statutory requirement. Any change to ledger values or public behavior
requires explicit accounting and compatibility approval.

This document supersedes the earlier, more conservative proposal to preserve
BE's stored-base model through a permanent country policy.

## 2. Scope

In scope:

- Shared calculation, rounding, journal posting, and purchase posting.
- Rate selection, purchase-line overrides, and mixed-rate documents.
- Assessment of effective-dated coefficients and coefficient settlement,
  with shared W1 capabilities required before claiming CZ consolidation.
- Deferrals, discounts, currencies, reverse charge, and VAT settlement.
- IT VAT-book and reverse-charge integration; ES SII and VAT/EC integration.
- Minimal statutory reporting adapters and historical-entry compatibility.
- Company-scoped migration of setup and unposted transactions.
- API and schema compatibility, regression coverage, and Miapp propagation.

Out of scope:

- Reposting or rewriting historical financial entries to fit a new model.
- Changing statutory reporting requirements or accounting policy.
- Unrelated prepayment or unrealized-VAT enhancements. If an existing country
  scenario requires them for consolidation, record that as a blocking scope
  decision rather than silently dropping the scenario.
- Removing unrelated country customizations.
- Expense Agent-specific design or changes; it already calls W1.

## 3. Current implementation

| Area | W1 | BE legacy | NO legacy |
|---|---|---|---|
| Rate source | VAT Posting Setup | G/L account default and editable purchase-line percentage | VAT Posting Setup |
| Percentage meaning | Non-deductible share | Non-deductible share | Deductible share |
| VAT-entry base | Deductible proportion of original base | Original base plus non-deductible VAT amount | Deductible proportion, with special zero-deduction handling |
| Non-deductible amounts | Standard fields | Separate local fields | Some reporting reconstructs amounts using setup |
| Mixed rates for one VAT identifier | Rejected by validation | Supported by existing purchase tests | Existing setup needs preflight assessment |
| W1 activation | Available through VAT Setup | Read-only in the country table/page | Read-only in the country table/page |

### Accounting example

For a normal purchase with original base 100, total VAT 20, and a
non-deductible share of 50%:

| Value | W1 | BE legacy | NO legacy, 50% deduction |
|---|---|---|---|
| Deductible VAT amount | 10 | 10 | 10 |
| Non-deductible VAT cost | 10 | 10 | 10 |
| VAT Entry.Base | 50 | 110 | 50 |

The BE base difference is intentional existing behavior, not a field-naming
issue. Standard W1 full-base reporting cannot be applied unchanged to that
historical representation. It does not follow that new BE entries must
continue using it.

### Additional country assessment

| Country | Verified distinction | Target treatment |
|---|---|---|
| IT | Deductible percentage and local account/amount fields; existing bridge into common VAT posting parameters | Convert percentage/account setup and use canonical fields; assess VAT books, reverse-charge sales entries and prepayments separately |
| ES | SII already consumes W1 split amounts; VAT and equivalence charge are integrated | Keep W1 calculation; preserve tax-component behavior and statutory XML mapping |
| CZ | Date-effective advance coefficients and subsequent settlement-coefficient corrections | Generalize required rate/correction capabilities in W1; keep only statutory presentation local |
| AT/DACH/DE reporting consumers | Read standard split fields for statements or submission | Include in shared-contract regression coverage; do not introduce a new engine |

Both NO and IT use an opposite percentage convention. Converting that
convention does not require a separate calculation engine.

### Additional rounding difference

NO calculates the deductible amount first. W1 calculates the non-deductible
amount first. Complementing the percentage does not guarantee identical
rounded results.

For total VAT 0.01 and 50% deduction, at precision 0.01 with half-up rounding:

- NO: deductible VAT rounds to 0.01, leaving non-deductible VAT of 0.
- W1: non-deductible VAT rounds to 0.01, leaving deductible VAT of 0.

Approved WP02 direction: new NO entries use W1 non-deductible-first rounding,
including the intentional half-cent difference. Do not add a generic
deductible-first option solely to preserve the old NO result. Historical
entries remain unchanged; verify signs, currencies and remainder allocation
before activation.

## 4. Required accounting invariants

- Deductible VAT plus non-deductible VAT equals total VAT in each currency.
- The same VAT portion must never be expensed or deducted twice.
- Reverse-charge output VAT remains the full liability, independent of the
  deductible input share.
- Supplier balances and document totals remain unchanged by consolidation.
- Cost allocation to G/L accounts, items, fixed assets, and projects follows
  the applicable existing behavior or an explicitly approved change.
- Percentage and amount overrides survive migration and subsequent posting.
- Credit documents preserve signs and reverse the appropriate original split.
- Existing W1 companies retain their current behavior by default.
- New transactions use canonical W1 percentages and split amounts in every
  enabled country; no parallel local amount store drives posting.
- No country subscriber supplies a replacement split or posts the
  non-deductible portion a second time.
- Statutory statements and settlement work for legacy and new entries in
  the same reporting period.
- Reporting new entries does not recalculate historical amounts using
  current setup percentages.

These invariants need separate expectations for Normal VAT, Reverse Charge
VAT, and Full VAT; a Full VAT transaction must not acquire an artificial base.

## 5. Target design

### 5.1 Shared engine

Retain the W1 `"Non-Deductible VAT"` facade and `"Non-Ded. VAT Impl."` as
the calculation entry points. Reuse `"VAT Posting Parameters"` and the
existing posting buffers where practical.

Calculate an explicit split containing original, deductible, and
non-deductible bases and VAT amounts, with the required currency values.
Use canonical standard fields for new entries. Do not use the
country-specific historical `VAT Entry.Base` as a substitute for every one
of these concepts.

Prefer small extensions to the existing calculation flow over a second
engine, broad `IsHandled` replacements, or a new general strategy framework.
Preserve the current W1 defaults.

### 5.2 Rate resolution

Support VAT Posting Setup rates and generic account-derived defaults, while
preserving explicit purchase-line overrides. An override of 0% is valid and
must not be treated as an absent value. Specify how an explicit override is
distinguished from an uninitialized value before adding fields.

Define rate-source selection, precedence, and revalidation rules centrally
in W1. Existing events and the CZ subscriber pattern identify integration
points to consolidate, not a reason to require a permanent country resolver.
Include the VAT reporting date in the contract if needed for effective-dated
coefficients.

Persist the effective rate on the transaction. Changing an account or setup
afterward must not silently replace an existing transaction override.

For NO setup conversion:

```text
Calc. Prop. Deduction VAT = true:
    Allow Non-Deductible VAT = Allow
    Non-Deductible VAT % = 100 - Proportional Deduction VAT %

Calc. Prop. Deduction VAT = false:
    Allow Non-Deductible VAT = Do Not Allow
    Non-Deductible VAT % = 0
```

Validate the old rate range before conversion. Do not silently clamp invalid
values. Preserve the distinction between an enabled calculation at 100%
deduction and a disabled proportional-deduction setup.

For IT, convert `"Deductible %"` to `100 - "Deductible %"` and map the local
nondeductible account to the standard purchase non-deductible account.
Inventory transaction overrides and historical consumers before removing
the local fields. Do not keep both percentages as independent editable
sources for new transactions.

### 5.3 Mixed-rate documents

W1 currently enforces one non-deductible percentage per VAT identifier.
`"VAT Amount Line"` also groups records without the percentage in its key.

Before removing that restriction, design rate-aware calculation and
aggregation through document VAT lines, posting buffers, rounding remainders,
partial invoicing, and posted statistics.

Assess whether the percentage belongs in grouping identities or whether
explicit per-line split aggregation is sufficient. Include existing `Get`
calls and extension compatibility in that decision; do not assume changing
the VAT amount-line primary key is harmless.

### 5.4 Rounding and VAT-base treatment

Keep the existing W1 rounding default, including for new NO entries as
approved in WP02. Characterize rather than preserve NO's legacy boundary
results in the new forward route.
Cover signs, currency precision, aggregation, and residual allocation.

Use the W1 persisted base representation for new BE entries as approved in
WP02. Statutory presentation and external compatibility still require review.
Adapt presentation from canonical full/deductible/non-deductible amounts.

If a genuinely mandatory requirement cannot be expressed with this model,
record the required capability and implement the smallest generic W1
extension. Do not add a BE-specific base mode as a default escape hatch.

Historical readers must normalize old representations. In particular, do
not apply W1's `Base + Non-Deductible VAT Base` formula blindly to legacy BE
entries. Historical normalization must not alter their original balances.

### 5.5 Reporting and legacy compatibility

Keep only required statutory presentation and export mappings in country
adapters. Those adapters consume shared results; they do not supply a
replacement calculation or Non-Deductible VAT posting route.

- BE: preserve the meaning of `"Incl. Non Deductible VAT"`, base adjustments,
  statistics, and local VAT amount columns.
- NO: use stored split amounts for new entries; retain a legacy reader for
  old entries and its special 0%/100% settlement paths.
- IT: remap VAT-book/report consumers to canonical amounts while preserving
  required reverse-charge entry and grouping behavior.
- ES: retain SII full-base/full-VAT and deductible-VAT semantics, including
  VAT/EC cases; do not replace the existing W1 split with another engine.
- CZ: dated-rate selection and coefficient corrections belong in shared
  capabilities if required to meet the consolidation target.
- All: support mixed historical/new periods, ACY reporting, and outstanding
  entries that will be settled or reversed after cutover.

Define an unambiguous entry-format discriminator where existing metadata
cannot distinguish the representations. Do not classify entries solely by
posting date or zero-valued non-deductible fields: backdating and legitimate
0% rates make those tests unsafe.

Retain legacy fields and API wrappers during the supported compatibility
window. Different field IDs must not be treated as interchangeable merely
because their captions are similar.

Separate compatibility reads from forward posting. New corrective entries
must use the shared posting route with the appropriate original split
information, rather than restart the retired country calculation engine.

## 6. Decisions required before implementation

| ID | Decision | Direction / status | Blocks |
|---|---|---|---|
| D01 | BE VAT-entry base | User approved W1 split for new entries; historical entries unchanged. Statement/API compatibility sign-off remains open | BE posting and reporting |
| D02 | Rate precedence and overrides | Fixed-rate/state and initialization evidence policy defined in CONTRACT.md sections 3.1/6.11; opt-in integration implemented pending user validation. WP07 evidence mappings/conversion and BE VAT-difference policy remain open | WP03 validation; WP04/BE rollout policy and WP07 mappings |
| D03 | Mixed-rate grouping | Design safe grouping before relaxing validation | BE cutover and potentially NO setup migration |
| D04 | NO rounding | User approved W1 non-deductible-first rounding for new entries; signed/currency/remainder validation remains open | NO cutover validation |
| D05 | IT integration | Canonical fields plus required VAT-book and reverse-charge integration; assess prepayments | IT rollout |
| D06 | CZ capabilities | Effective-dated coefficients and correction posting in W1 where required | CZ rollout |
| D07 | Entry-format and cutover identification | Explicit discriminator unless existing metadata proves sufficient; preserve legacy/new entry interpretation across cutover | Mixed-period reporting and settlement |
| D08 | Unsupported combinations | Preflight and actionable remediation; no silent feature loss | Company activation |
| D09 | Activation and retirement release | Define target release, supported upgrade paths, and obsoletion window | Production rollout |
| D10 | Reporting contracts | Confirm required full/deductible totals, tax components and report applicability, including ES model 340 | WP06/WP11 and country activation |
| D11 | External API/schema compatibility | Review field IDs, buffer keys, events and external consumers before changing or retiring them | Public contract changes and physical retirement |

Accounting and localization owners must approve any departure from existing
ledger values or statutory totals. The baseline comparisons above are not
evidence that every legacy prepayment or unrealized-VAT scenario is supported.

## 7. Actionable implementation backlog

Each package is a bounded implementation/review unit, not necessarily one
commit. Deliver packages behind existing activation controls until all
prerequisites for a company cutover are ready. Keep data migration separate
from enabling the posting route.

### Dependency map

| Package | Deliverable | Prerequisites |
|---|---|---|
| WP01 | Cross-country requirements and disposition matrix | None |
| WP02 | Approved accounting fixtures and characterization coverage | WP01 |
| WP03 | Fixed-rate opt-in contract/resolution, lifecycle handoffs and initialization evidence policy | WP02 |
| WP04 | Mixed-rate grouping and rounding | WP03 |
| WP05 | Shared posting and costing route | WP04 |
| WP06 | Reporting normalization and historical readers | WP03; complete against WP05 |
| WP07 | Preflight, conversion and cutover infrastructure | WP03, WP06; activate only with WP05 and WP11 |
| WP08 | NO migration and rollout | WP05, WP06, WP07, WP11 |
| WP09 | BE migration and rollout | WP05, WP06, WP07, WP11; BE base decision approved |
| WP10 | IT migration and rollout | WP05, WP06, WP07, WP11; IT scenario gaps resolved |
| WP11 | ES and other standard-field consumer alignment | WP05, WP06 |
| WP12 | Shared dated coefficients/corrections and CZ rollout | WP05, WP06, WP07, WP11; coefficient contract approved |
| WP13 | Legacy retirement and final architecture audit | Applicable country rollouts and compatibility approvals |

WP08, WP09, and WP10 need not depend on one another. Prefer NO as the first
controlled activation, but do not defer IT/ES/CZ design assessment until
after shared contracts are frozen. WP12 can be split into shared capability
work and country migration; missing capability blocks CZ completion.
WP11 is a rollout gate, not a task postponed until after NO/BE/IT activation.
Run relevant existing-consumer regressions with each shared change, including
any later shared coefficient work.

### WP01 - Classify requirements before preserving code

Research deliverable: complete in [REQUIREMENTS.md](REQUIREMENTS.md).
Dispositions remain proposed; decisions D01-D11 identify the required
accounting, localization, upgrade, consumer and compatibility approvals.

- Inventory setup fields, defaults, overrides, validation, calculation,
  posting, costing, reports, exports, upgrades, and external API consumers
  for BE, NO, IT, ES, and CZ.
- Trace shared subscribers and standard-field consumers in other countries.
- Classify each difference as reusable W1 capability, migration-only mapping,
  historical compatibility, statutory presentation, or redundant legacy.
- For BE base semantics, NO rounding, IT reverse-charge/VAT-book behavior,
  and CZ coefficient settlement, record the required business result and
  whether existing behavior may change.

Deliverable: a matrix with source location, business requirement, target
owner/layer, disposition, affected consumers, and approval status.
Exit: no unexplained country calculation is assumed mandatory just because
it exists today.

### WP02 - Establish independent expected results

Fixture expectations approved on 2026-12-18:
[FIXTURES.md](FIXTURES.md) defines F01-F20 and maps every WP01
requirement to a fixture family. Eight deterministic methods were added to
existing W1/BE/NO/IT/ES/CZ suites. These characterize current behavior and do
not activate country cutovers. WP02's AL validation remains pending;
statutory/compatibility rollout gates remain open. Existing disabled methods
are not counted as active coverage.

- Extend existing suites with a small deterministic fixture set covering
  each classified behavior, including the half-cent rounding example.
- Record full/deductible/non-deductible bases and VAT, expense/asset amounts,
  supplier balances, currency values, and statutory totals.
- Separate historical-representation assertions from canonical-new-entry
  expectations. Existing tests that encode legacy storage are not automatic
  acceptance criteria for new entries.
- Identify every required prepayment/unrealized-VAT gap. Either include
  shared support explicitly or block the affected rollout.

Deliverable: approved scenario matrix and executable regression fixtures.
Exit: reviewers can distinguish a regression from an approved representation
change without relying on calculations from the new implementation.

### WP03 - Implement the canonical contract and rate resolution

Approved design: [CONTRACT.md](CONTRACT.md). The fixed-rate foundation is
implemented; the user reported compiling and publishing its Base App.
Opt-in journal-side and purchase-line state, captured-rate recalculation,
context refresh and focused integration cases are implemented. Purchase
currency recreation retains captured rates and their original intent.
The existing purchase-to-buffer and buffer-to-journal copy operations now
carry captured rates as authoritative Explicit values, retaining zero and
rounded splits without refreshing defaults. A minimum captured/legacy buffer
partition prevents loss of intent; different captured rates cannot merge.
This does not implement WP04's general mixed-rate grouping.
Posted-journal archiving and ordinary copy-back now retain both captured
sides as Explicit snapshots, including zero and balancing numeric splits.
Date/sign copy options retain standard recalculation at the captured rate;
this is not exact historical ledger reversal. Six focused archive/post/copy
cases are added for user-owned validation.
Uninitialized transactions retain legacy behavior. Safe open-record upgrades,
historical corrections and broad activation are downstream rollout gates,
not prerequisites for accepting this opt-in package. User-owned AL validation
remains part of WP03 acceptance.
Normal/Reverse Charge VAT deferrals now consume captured source rates,
including zero, through the existing journal and buffer ownership.
Direct-journal deferrals route non-deductible amounts to the configured
expense account. Uninitialized behavior and existing rounding remain intact;
nonzero captured Full VAT deferrals remain explicitly blocked. Focused
lookup/validation and purchase/journal posting cases await user validation.
Ordinary unposted purchase copying preserves captured snapshots as Explicit
when lines are not rebuilt. Recalculate Lines refreshes Automatic rates
from the destination context and retains Explicit overrides, including zero.
Uninitialized sources remain on their legacy paths; source intent is unchanged.
Twelve focused unposted-copy cases await user validation. Purchase posting
and archiving now persist the original rate/state, including zero; ordinary
posted/archive copying applies the same snapshot/recalculation policy.
Nineteen additional cases cover all four posted source tables and archived
orders. Existing historical records remain Uninitialized; no classification
or historical amount reinterpretation is performed.
Get Receipt Lines/Get Return Shipment Lines now freeze the posted source's
captured rate as Explicit, including zero, independently of later order or
default changes. Standard quantity, current order cost and discount
recalculation remains intact; legacy sources leave destinations Uninitialized
even when the open order was subsequently opted in. Twelve additional cases
cover both handoffs, partial invoicing, final posting and eligibility rejection
for user-owned validation. Exact historical correction remains separate work.
The conservative open-line preflight now inventories transactional purchase
lines and journal sides without changing records. Uninitialized data requires
evidence review even at zero or today's default; captured intent is reported
separately from current-context errors. Filtered APIs and a VAT Setup action
return temporary, record-specific diagnostics. Thirteen focused cases await
user validation. Country evidence recovery, conversion, reconciliation and
activation readiness are not implemented by this inventory.

- Specify meanings of the existing standard fields, signed split amounts,
  source-currency/LCY/ACY values, and original base.
- Reuse existing buffers; add fields or helpers only for a demonstrated gap.
- Define rate precedence for setup defaults, account defaults, and explicit
  transaction overrides, including programmatically created journal lines.
- Define when normal revalidation may refresh defaults and when an existing
  override must remain authoritative.
- Implement generic account defaults and an unambiguous explicit-zero
  override contract. Define initialization evidence requirements; leave
  NO/IT percentage normalization and actual conversion to WP07/country work.
- Specify the effective-date input needed by coefficient-based rate selection,
  even if its implementation lands in WP12.

Deliverable: one W1 fixed-rate opt-in implementation and canonical contract,
including the supported lifecycle handoffs, initialization evidence policy
and read-only open-line inventory. CONTRACT sections 3.1 and 6.11 define the
policy and acceptance gate; section 6.10 assigns downstream ownership.
New creation callers deliberately initialize once their context is known;
copy/import/generated lines follow their source handoff instead. Existing
Uninitialized values are never classified from zero or today's defaults.
Reviewed recovery of original intent and conversion writes belong to WP07.

Exit: supported opt-in fixed-rate callers do not require a country subscriber
to choose a rate or translate its percentage direction; lifecycle authority
and unchanged legacy behavior pass user-owned AL/runtime validation. This
does not claim country amount/posting hooks have been retired.
The policy/package boundary is closed; latest preflight compilation/runtime
acceptance remains unreported. WP03 is not yet marked fully accepted.
Exact historical operations (WP06), conversion/cutover (WP07), broad country
activation and dated coefficients (WP12) do not block this bounded acceptance
or become implicitly delivered by it. WP04 follows WP03 acceptance.

### WP04 - Make grouping and rounding safe

- Trace all VAT-line and posting-buffer grouping identities and `Get` calls.
- Implement rate-aware aggregation without merging incompatible splits.
- Preserve separate rounding remainders where rate, sign, currency, or tax
  component requires it.
- Test mixed-rate invoices, credit memos, partial invoicing, prices including
  VAT, discounts, VAT differences, and document statistics.
- Resolve NO rounding through the approved generic behavior, then relax the
  matching-percentage validation only when grouping is safe.

Deliverable: shared mixed-rate calculation and approved rounding behavior.
Exit: mixed rates produce correct totals without changing default W1 results
or introducing incompatible key/API changes unintentionally.

First slice completed: W1 grouping/lookups and remainder ownership are traced
in CONTRACT section 6.12, with a proposed Legacy/Captured + captured-rate
logical identity. This is documentation only; aggregation and mixed-rate
validation are unchanged.

Second slice completed: the user selected an internal temporary rate-group
side buffer, retaining table 290's public five-field key. CONTRACT section
6.13 defines its typed identity, explicit operation-local transport and
bounded legacy API behavior. No hidden state follows record copies, and
an old scalar-rate API is not silently promoted to mixed-rate support.
This is a representation decision, not production implementation.

Third slice implemented: internal paired purchase calculation and
redistribution (CONTRACT section 6.14), with temporary rate groups,
tax-envelope-first allocation, operation-local remainders and source/scope
guards. Twelve focused source cases are added for user-owned AL/runtime
validation. Existing public APIs and ordinary posting/statistics callers
remain on their old route; mixed-rate restrictions are unchanged.

Fourth slice implemented: table-55 captured-rate identity (CONTRACT section
6.15), preserving legacy/business/extension grouping with invariant decimal
serialization, explicit overflow errors and grouping/before-update event
guards. Seven new source cases and an updated different-rate buffer case
are prepared for user-owned validation. All country copies are propagated.
This does not enable ordinary mixed-rate posting.

Fifth slice implemented: an explicit internal paired Purch.-Post entry point
and source-aware `DivideAmount` overload (CONTRACT section 6.16).
Operation-local rate/sign remainders retain scope and targets, allocate ND
from actual rounded full components and verify complete consumption.
VAT-inclusive bases and trailing zero-amount quantities have focused guards.
Thirteen source cases, including a checked single-rate invoice posting case,
are prepared for user-owned AL/runtime validation. All ten posting copies
retain their legacy workers. Ordinary callers and the mixed posting gate
remain unchanged; unsupported key dimensions/components require adapters.

Sixth slice implemented: paired reverse-charge full-output envelopes and
identity-local final invoice-buffer rounding (CONTRACT section 6.17).
An explicit internal invoice capability carries intent; preparation owns
all finalized-row shadows and header scope. Final rounding cannot donate
to another rate/account/sign, and reverse-charge input splits use each
currency's allocated full components without reducing output liability.
Twelve source cases are prepared for user-owned AL/runtime validation;
ordinary workers and mixed-rate/setup/preflight gates remain unchanged.

Seventh slice implemented: paired document-to-LCY ND splitting
(CONTRACT section 6.18). Operation-owned source/rate/sign currency groups
split actual converted full components, retain source-currency amounts and
reconcile emitted ND to LCY totals. Ordinary full-amount conversion and
supplier balancing are unchanged. Ten focused source cases are prepared
for user-owned AL/runtime validation; country legacy workers remain intact.

Eighth slice implemented: opt-in read-only purchase rate-group statistics
(CONTRACT section 6.19). Internal invoice/order entry points calculate from
original source snapshots and explicitly hand full-envelope/rate-group
pairs to a dedicated read-only detail page. General/Invoicing/Shipping own
independent pairs; copying or clearing another codeunit cannot supply hidden
group state. Fourteen source cases, including modal invoice/order views,
are prepared for user-owned AL/runtime validation. Ordinary statistics
triggers/actions, legacy header totals/editors and activation gates remain
unchanged.

Ninth slice implemented: explicit internal purchase rate-group VAT/ND amount
and invoice-discount edit-and-apply operations (CONTRACT section 6.20).
The backend stages paired buffers, validates original/calculated source
amounts and full-document absolute difference limits, and persists
group-local differences and invoicing ND amounts. Applied pairs retain their
ownership and can be copied or edited again. Fifteen focused source cases
are prepared for user-owned AL/runtime validation. The detail page remains
read-only; raw buffer editing, prepayments, extra document-rounding corrections
and mismatched invoice quantities remain gated. Persisted Invoicing edits
remain blocked pending full-line cost/deferral coordination; temporary-source
Invoicing discount edits require existing manual Amount mode; header discount coordination is not
silently introduced.

Tenth slice implemented: explicit General-scope live statistics editors
(CONTRACT section 6.21). Separate internal invoice/order entry points enable
the existing group detail page's VAT/ND amount and invoice-discount controls.
A staged full-document coordinator checks header freshness, records the
actual header discount total and clears recalc flags without redistributing
distinct group discounts. All requested quantity-scope pairs are rebuilt
after an edit; Invoicing/Shipping remain read-only. Eight focused source cases
are prepared for user-owned AL/runtime validation. Existing read-only entry
points and all ordinary actions remain unchanged.

Eleventh slice implemented: stored invoice/credit statistics and opt-in
invoice/credit/self-billing report datasets, with explicit posted/live
provenance (CONTRACT section 6.22). Persisted Invoicing editing now preserves
other-quantity discounts, recalculates full-line cost/deferral dependencies
and retains invoice-line difference ownership. Calculated partial discounts
are normalized without being added twice; first manual discount edits
coordinate the header policy. Fifteen additional focused source cases and
an updated full-line preservation case await user-owned AL/runtime execution.

Twelfth slice implemented: bounded ordinary statistics routing and scalar
API compatibility guards (CONTRACT section 6.23). Mixed captured sources use
paired live/posted statistics before legacy preparation, and legacy close-time
scalar writeback is bypassed. Existing public signatures, default single-rate
behavior and local workers remain intact. Changes are propagated through
country copies; custom/handled grouping still requires an explicit adapter
rather than a silent fallback. Report transport remains opt-in and existing
printed layouts are unchanged.

WP04 remains open for user-owned AL compilation/runtime acceptance, country
and extension-hook acceptance, and coordinated removal of matching-rate,
preflight and mixed-posting gates after approval. F11/F12 define that evidence.
In particular, exercise modal routing, persisted partial edits/costs/deferrals
and report datasets/default layouts; source checks are not runtime evidence.
The current posting guard still rejects mixed rates, so mixed-rate posting
cannot yet be reported as accepted. Full-tax rounding remains separate from
rate-specific ND allocation. WP05 country activation is not part of this slice.

### WP05 - Route forward posting through W1 only

- Use the canonical split for purchase posting, direct journals, balancing
  accounts, invoice posting buffers, and generated journal lines.
- Consolidate non-deductible cost allocation for G/L accounts, items/charges,
  fixed assets, projects, and deferrals.
- Reconcile reverse-charge full liability and deductible input VAT separately.
- Remove or disable duplicate local adjustments on the activated route,
  including downstream deferral and cost calculations.
- Inventory IT sales/service/prepayment propagation of deductible metadata;
  retain statutory integration without retaining a second split algorithm.
- Keep current W1 feature-off behavior unchanged.

Deliverable: one forward-posting path using standard amounts.
Exit: none of the activated country paths can calculate or post the
non-deductible portion a second time.

### WP06 - Normalize reports and historical operations

- Make BE statement options derive their required presentation from canonical
  amounts for new entries, while reading old bases correctly.
- Replace NO reconstruction from current setup for new entries with stored
  W1 split amounts.
- Remap IT VAT-book totals/grouping and required reverse-charge entries;
  preserve ES SII full and deductible amounts, including VAT/EC interaction.
- Define how settlement, payment adjustments, reversals, corrections, and
  copied legacy documents obtain the original split after cutover.
- Add an entry-format discriminator only if existing metadata cannot provide
  unambiguous interpretation; never guess from posting date or a zero amount.

Deliverable: standard-field consumers and isolated historical adapters.
Exit: one reporting period can contain old and new representations without
double counting or re-running a retired country calculation engine.

### WP07 - Build repeat-safe migration and activation

An initial evidence-only open purchase/journal inventory is available under
WP03 (CONTRACT section 6.9). It does not complete this package: country
legacy/W1 conflict mappings, setup/account and historical inventories,
conversion checkpoints, reconciliation and activation gates remain pending.

- Implement read-only preflight with record-specific conflict diagnostics.
- Define mappings for setup, accounts, line overrides, open journals/orders,
  partially invoiced documents, deferrals, and extension-facing fields.
- Apply CONTRACT section 3.1's evidence policy per record and journal side.
  Recover original intent only from sufficient provenance, retain ambiguous
  or conflicting data unchanged, and record approved not-applicable or new
  forward-looking review decisions rather than inferring intent from rates.
- Implement conversion checkpoints, reconciliation, and posting exclusion
  suitable for company size; preserve original values needed for recovery.
- Separate prepared, converted, reconciled, and activated states where
  necessary. Completion tags must not hide an incomplete phase.
- Build guarded upgrade entry points and tests for interruption, retry,
  company isolation, and already-populated W1 configuration.
- Make the final engine selection and retirement of duplicate adjustments
  atomic. Activation must not occur merely because code was deployed.

Deliverable: reusable cutover mechanics plus country field mappings.
Exit: failed conversion cannot leave posting enabled against mixed setup or
partly converted transactions.

### WP08-WP10 - Roll out NO, BE, and IT

For each country, complete its mapping, reporting integration, historical
operations, and cutover regression cases before enabling W1.

- NO: migrate only enabled proportional setups with the opposite-percentage
  mapping; retire legacy proportional adjustments and setup-based inference
  for new postings.
- BE: migrate account defaults and line overrides; use canonical new-entry
  bases once approved; retire old buffer/amount calculations.
- IT: map opposite percentages and the nondeductible account; replace local
  amount stores as the forward-posting source; preserve required VAT books,
  reverse-charge integration, and approved prepayment behavior.

Deliverable per country: migration, activation, remaining-code inventory, and
reconciliation evidence. Exit: only classified statutory/historical code
remains, with no country rate resolver or replacement split/posting routine.

### WP11 - Validate ES and existing W1 consumers

- Keep ES on the W1 split; align any assumptions exposed by grouping changes.
- Cover SII invoices, credits, replacement corrections, full base/VAT,
  deductible amount, and VAT/EC integration.
- Check AT/DACH/Elster and shared consumers such as SAF-T
  for dependencies on fields, keys, amounts, and validation order.

Deliverable: consumer updates only where required and focused regressions.
Exit: consolidation does not create a new ES algorithm or regress existing
standard-field consumers.

### WP12 - Generalize dated coefficients and correction posting

- Specify effective-date selection, missing/overlapping periods, coefficient
  precision, and interaction with explicit transaction overrides.
- Implement required effective-dated rate selection as a W1 capability.
- Implement coefficient reconciliation against original posted split amounts
  and post auditable delta entries through shared posting.
- Cover repeated corrections, no-change reruns, credit signs, currencies,
  closed periods, and links to original entries.
- Migrate CZ coefficient configuration and retain only statutory presentation
  or integrations that do not replace calculation/posting.

Deliverable: shared coefficient lifecycle and CZ migration.
Exit: no CZ-specific algorithm is necessary to calculate the rate/split or
post a coefficient correction. If this is deferred, CZ consolidation remains
explicitly incomplete.

### WP13 - Retire legacy code and audit the result

- Search all activated routes for legacy percentage reads, local amount
  calculations, posting adjustments, and mandatory subscriber overrides.
- Assign every remaining reference a justified statutory, historical, or
  temporary compatibility purpose.
- Remove obsolete forward paths once supported callers have migrated; retain
  deprecated wrappers only for the required compatibility window.
- Do not defer disabling duplicate posting until physical schema removal.
- Confirm setup and help text expose one authoritative percentage/model.
- Complete Miapp propagation, release guidance, and recovery documentation.

Deliverable: removal/obsoletion changes and a reviewed remaining-reference
inventory. Exit: no dedicated country Non-Deductible VAT app or algorithm is
required for new transactions in a country declared consolidated.

## 8. Company migration and activation

### 8.1 Preflight

Inventory setup, open documents, journals, deferral schedules, outstanding
historical entries, and any already-populated W1 fields.

Detect conflicting legacy/W1 configuration, invalid rates, multiple rates
sharing a VAT identifier, and unsupported combinations. W1 currently rejects
non-deductible VAT with prepayments and with nonblank unrealized-VAT setup;
assess actual customer usage before choosing remediation.

Produce actionable diagnostics identifying the affected company and setup
or document. Do not silently overwrite conflicting values or report success
when the company remains partly migrated.

### 8.2 Conversion

- Implement company-scoped, repeat-safe migration using repository-standard
  upgrade tags and actual upgrade execution-context guards where applicable.
- Convert NO setup only according to the enabled flag and approved rounding
  policy; convert BE defaults without losing per-line rates or explicit zeroes.
- Convert IT opposite percentages and account mappings; migrate CZ dated
  coefficients only after the shared rate/correction lifecycle is ready.
- Recalculate open amounts and dependent deferral schedules through supported
  validation paths, preserving document totals and discount behavior.
- Admit state/rate changes only under CONTRACT section 3.1's evidence and
  disposition rules; record company/record/side provenance, original values,
  percentage direction and the approved mapping/review decision. Current
  preflight output alone is not conversion authority.
- Handle partially received/invoiced orders explicitly: posted portions retain
  their interpretation and remaining quantities must not receive VAT twice.
- Preserve historical entries; do not backfill inferred amounts unless exact
  reconstruction, currency treatment, and auditability have been approved.

For large companies, prepare a bounded conversion strategy and posting
exclusion/resume mechanism. Do not require an unbounded transaction or permit
posting against partly converted data.

### 8.3 Activation and failure behavior

Deploy compatible report readers before activating the shared posting route.
Activate only after conversion and reconciliation complete. The final state
change must atomically select the W1 engine and disable legacy adjustments.

An upgrade tag is completion evidence, not permission to skip incomplete
conversion. Failure must leave a retryable, explicitly non-active state.
After activation, retain compatibility for settlement, application,
unapplication, reversals, corrections, and copied legacy documents.

User-facing W1 activation is one-way. Do not present toggling the feature off
or reverting application code as a safe rollback after new financial entries exist.
Document pre-activation recovery and post-activation forward-remediation
procedures separately.

## 9. Expected code areas

Paths are relative to the repository root.

| Area | Principal objects |
|---|---|
| W1 engine | `src\Layers\W1\BaseApp\Finance\VAT\Calculation\NonDeductibleVAT.Codeunit.al`, `NonDedVATImpl.Codeunit.al`, `VATPostingParameters.Table.al`, `VATAmountLine.Table.al` |
| Shared setup | W1 `VAT Setup`, `VAT Posting Setup`, and affected setup pages |
| Shared transaction flow | W1 purchase/journal lines, invoice posting buffers, purchase posting, general journal posting, deferral and cost integrations |
| BE integration | `src\Layers\BE\BaseApp\Finance\GeneralLedger\Account\GLAccount.Table.al`; BE purchase lines, posting codeunits, ledger fields, statistics, VAT statements and settlement |
| NO integration | `src\Layers\NO\BaseApp\Local\Finance\VAT\NorwegianVATTools.Codeunit.al`; NO setup, posting codeunit, purchase/journal deferrals, VAT statements, report generation and settlement |
| IT integration | `src\Layers\IT\BaseApp\Finance\VAT\Calculation\VATPostingParameters.Table.al`; local deductible fields, journal/purchase posting, VAT books, reverse-charge entries, service/prepayment consumers |
| ES integration | `src\Layers\ES\BaseApp\Local\SII\EServices\EDocument\SIIXMLCreator.Codeunit.al`; VAT/EC calculation and purchase-report consumers |
| CZ integration | `src\Apps\CZ\CoreLocalizationPack\app\Src\Codeunits\NonDeductibleVATCZL.Codeunit.al`; dated setup, coefficient correction, related advance-payment and cash-desk integrations |
| Migration | Country upgrade entry points and upgrade tags; shared helpers only where behavior is genuinely common |
| Propagation | Existing country copies of changed W1 objects, integrated with `Invoke-Miapp` |

Do not limit propagation to the first activated country. Integrate changes
through all affected country copies and recheck existing subscribers.

## 10. Validation plan

Use the existing test libraries and suites. Add focused regression cases for
the new contracts and migration, rather than a separate test framework.
Runtime validation belongs in the established AL build/test environments.

| Scenario group | Required coverage |
|---|---|
| Existing W1 | Feature off/on; setup restrictions; Normal, Reverse Charge and Full VAT; unchanged default posting |
| Rate selection | Account defaults, manual overrides including 0%, programmatic journals, changing posting groups/accounts, NO/IT opposite percentages |
| Mixed rates | One VAT identifier with different rates; aggregation and rounding; prices including/excluding VAT |
| Boundary rounding | 0%/100%, fractional rates, half-cent amounts, negative amounts, multiple lines, residual distribution |
| Documents | Invoices, credit memos, partial receipt/invoicing, copy/correct/reverse of legacy posted documents |
| Discounts and deferrals | Line/invoice discounts, VAT-base discounts, VAT differences, purchase and journal schedules |
| Costing | G/L, items and charges, fixed assets, projects; no duplicate non-deductible cost |
| Currencies | LCY, FCY, ACY, source currency equal/different from ACY, currency-specific precision |
| Reporting and settlement | BE statements; NO report split columns; IT VAT books/reverse-charge entries; ES SII/VAT-EC; legacy/new entries in one period |
| Coefficients | Effective dates, missing/overlapping periods, advance/settlement coefficients, auditable delta postings, repeat-safe corrections |
| Historical operations | Settlement, application/unapplication, payment-discount adjustments, reversals after cutover |
| Migration | Empty/already-migrated companies, conflicts, unsupported combinations, interrupted retry, company isolation, no premature activation |

Start with:

- W1 `NonDeductibleVATPostBasic`, `NonDeductibleVATJournal`,
  `NonDeductibleVATPmtDisc`, `NonDedVATCurrency`, `NonDedVATMisc`,
  `NonDeductibleVATStatistics`, and `NonDeductibleVATReports`.
- BE `NonDeductibleVATTests` and relevant VAT statement/report tests.
- NO `ProportionalVATTest` and relevant VAT tools/report tests.
- IT `ITNonDedVAT`, `NonDedVATPostBasicIT`, `NonDedVATMiscIT`,
  `NonDedVATCurrencyIT`, `ITNonDedVATAnnualVAT`, and VAT-book/report tests.
- ES `SIINonDeductibleVATTests` and relevant VAT/EC/report tests.
- CZ: WP01 did not identify dedicated non-deductible/coefficient methods in
  the Core/AdvancePayments/CashDesk app test trees. WP02 adds date-lookup
  characterization; correction-lifecycle coverage remains open. Ordinary
  invoice coverage does not prove these flows.

Compare actual ledger, document, deferral, and report values. For rounding
and migration cases, expectations must be independently specified, not
calculated by calling the new implementation under test.

Each implementation phase must also satisfy relevant AL analyzers, introduce
no new warnings, and pass propagation checks for changed shared objects.

## 11. Completion criteria

- [ ] Accounting compatibility decisions are approved and recorded.
- [ ] Existing W1 behavior remains unchanged by default.
- [x] BE, NO, IT, ES, and CZ have a recorded proposed disposition for every identified
  requirement; deferred capabilities explicitly block the affected rollout.
- [ ] Every country declared consolidated uses W1 rate resolution,
  calculation, and posting for new transactions without a dedicated country
  Non-Deductible VAT app or mandatory algorithm-replacing subscriber.
- [ ] New entries use canonical standard percentages and amounts; no
  independently editable opposite-percentage field drives posting.
- [ ] Mixed-rate, rounding, and VAT-base behavior matches the approved contract.
- [ ] Legacy adjustments cannot run alongside the new posting route.
- [ ] Company migration is guarded, repeat-safe, and preserves open transactions.
- [ ] Historical entries remain usable without rewriting financial history.
- [ ] Country statements and settlement reconcile across the cutover.
- [ ] All remaining country references are classified as statutory integration,
  historical compatibility, or time-bounded API/schema compatibility.
- [ ] No permanent country-specific calculation mode was introduced solely
  to preserve a legacy implementation detail.
- [ ] Field/API compatibility and retirement timing are documented.
- [ ] Relevant runtime suites, analyzers, and Miapp checks pass.
- [ ] Operational recovery and forward-remediation guidance is available.

## 12. Source evidence

Line references describe the reviewed baseline and may move during implementation.

- W1 rate selection and restrictions:
  `src\Layers\W1\BaseApp\Finance\VAT\Calculation\NonDedVATImpl.Codeunit.al:81-105,491-548`.
- W1 split calculation and base adjustment:
  `src\Layers\W1\BaseApp\Finance\VAT\Calculation\NonDedVATImpl.Codeunit.al:999-1041,1127-1137`.
- VAT-line grouping:
  `src\Layers\W1\BaseApp\Finance\VAT\Calculation\VATAmountLine.Table.al:323`.
- BE account rate and line override:
  `src\Layers\BE\BaseApp\Finance\GeneralLedger\Account\GLAccount.Table.al:1079-1084`;
  `src\Layers\BE\BaseApp\Purchases\Document\PurchaseLine.Table.al:3929-3942,4826`.
- BE posting-base semantics and mixed-rate coverage:
  `src\Layers\BE\BaseApp\Purchases\Posting\PurchPostInvoice.Codeunit.al:475-486`;
  `src\Layers\BE\Tests\Local\NonDeductibleVATTests.Codeunit.al:293-399`.
- BE statement semantics:
  `src\Layers\BE\BaseApp\Finance\VAT\Reporting\VATStatement.Report.al:430-477`.
- NO deductible-first calculation:
  `src\Layers\NO\BaseApp\Local\Finance\VAT\NorwegianVATTools.Codeunit.al:105-147`.
- NO legacy adjustments and deferrals:
  `src\Layers\NO\BaseApp\Finance\GeneralLedger\Posting\GenJnlPostLine.Codeunit.al:1291-1294,8076-8126`;
  `src\Layers\NO\BaseApp\Purchases\Document\PurchaseLine.Table.al:9214-9237`;
  `src\Layers\NO\BaseApp\Finance\GeneralLedger\Journal\GenJournalLine.Table.al:7857-7879`.
- NO reporting and settlement:
  `src\Layers\NO\BaseApp\Finance\VAT\Reporting\VATStatement.Report.al:724-751`;
  `src\Layers\NO\BaseApp\Finance\VAT\Reporting\VATReportRequestPage.Report.al:64-84`;
  `src\Layers\NO\Tests\Local\ProportionalVATTest.Codeunit.al:307-390`.
- Existing localization rate-resolution pattern:
  `src\Apps\CZ\CoreLocalizationPack\app\Src\Codeunits\NonDeductibleVATHandlerCZL.Codeunit.al:12-38`.
- IT opposite-percentage bridge and legacy amount helper:
  `src\Layers\IT\BaseApp\Finance\VAT\Calculation\VATPostingParameters.Table.al:156-161`;
  `src\Layers\IT\BaseApp\Finance\GeneralLedger\Posting\GenJnlPostLine.Codeunit.al:8355-8380`.
- IT reverse-charge entry and VAT-book dependencies:
  `src\Layers\IT\BaseApp\Finance\GeneralLedger\Posting\GenJnlPostLine.Codeunit.al:1063-1104`;
  `src\Layers\IT\BaseApp\Local\Finance\VAT\Ledger\VATBookEntry.Table.al:38-100`.
- ES canonical split reporting and existing regressions:
  `src\Layers\ES\BaseApp\Local\SII\EServices\EDocument\SIIXMLCreator.Codeunit.al:1225-1240`;
  `src\Layers\ES\Tests\Local\SIINonDeductibleVATTests.Codeunit.al:25-120`.
- CZ dated coefficients and correction lifecycle:
  `src\Apps\CZ\CoreLocalizationPack\app\Src\Tables\NonDeductibleVATSetupCZL.Table.al:16-71`;
  `src\Apps\CZ\CoreLocalizationPack\app\Src\Reports\VATCoeffCorrectionCZL.Report.al:30-74`.
