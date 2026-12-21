# Non-Deductible VAT - Canonical Rate Contract

> Work packages: WP03 implementation and WP04 grouping design of `PLAN.md`
> Design direction approved: 2026-12-18
> Implementation: fixed-rate foundation, opt-in lifecycle handoffs, read-only evidence inventory, paired purchase VAT groups and opt-in General-scope live editing; mixed-rate posting, persisted partial-scope editors, upgrades and broad activation pending
> Parent baseline: WP01/WP02, commit `cef7d1c2bd`

## 1. Scope and delivery boundary

Use the existing W1 Non-Deductible VAT facade and implementation. Do not
introduce a country rate resolver, a second VAT calculation engine, or a
second independently editable deductible percentage.

The first implementation slice provides the fixed-rate resolver, explicit
rate-state operations, optional G/L-account default fields, and focused
tests. The second slice adds persistent state and typed rate operations for
both journal sides. The third adds purchase-line state, recalculation and
context refresh, including currency-driven line recreation. The fourth
propagates captured purchase rates through invoice buffers into generated
journals as authoritative values, without refreshing defaults. The fifth
preserves posted-journal snapshots through ordinary copy-back. The sixth
uses the captured source rate for purchase and direct-journal deferrals,
without introducing another stored rate. The seventh defines ordinary
copying from unposted purchase documents, distinguishing snapshots from
deliberate destination-context recalculation. The eighth persists purchase
rate intent through posting/archiving and applies that ordinary-copy policy
to posted and archived sources. The ninth freezes captured receipt/shipment
rates during invoicing. The tenth adds a conservative read-only inventory
of open-line evidence and unsupported contexts. Existing
Uninitialized purchase lines and journal sides retain their legacy trigger
behavior; the new contract is opt-in through the typed APIs. No account
default is automatically applied by deployment, and no existing transaction
is reclassified.

This boundary is deliberate. Broad activation on purchase/journal lines
requires WP07's open-record conversion and the downstream rollout gates.
The implementation must not infer the intent of an old zero merely because
a new state field defaults to Uninitialized.
WP03 closes the fixed-rate opt-in contract, supported lifecycle handoffs and
initialization evidence policy; it does not deliver company conversion or
certify a country as consolidated. Package acceptance is defined in section
6.11 and is separate from permission to activate.

Work stays on the existing PR branch. No assistant-owned build, publishing,
container execution, PR update, or country activation is part of this slice.

## 2. Canonical field meanings

For canonical purchase input VAT entries, `VAT Entry.Base` and `Amount`
contain deductible amounts. Standard non-deductible fields contain the
complementary portions. Full base and VAT are the signed sums of those
parts; Full VAT must not acquire an artificial base. Reverse-charge output
liability remains full VAT, independently of the deductible input share.

Purchase-line amounts are in document currency. Journal non-deductible
fields distinguish transaction currency, LCY and ACY. VAT-entry ordinary
amounts are LCY; ACY fields are additional reporting currency, not an
interchangeable source-currency store.

Reuse the existing invoice/posting buffers and table 187 `VAT Posting
Parameters`. Table 187 currently carries VAT amounts and rate/account
parameters, not a complete set of base amounts. Do not invent duplicate
persistent full/deductible stores to make one universal result table.

Historical BE/NO/IT entries are not reinterpreted with these new-entry
identities. Representation-aware reporting and entry identification remain
WP06/WP07 responsibilities.

## 3. Rate state

The percentage alone cannot express initialization or override intent.

| State | Meaning | Ordinary amount recalculation | Explicit context refresh |
|---|---|---|---|
| Uninitialized | No rate has been resolved or supplied through the new contract | Initialize from defaults | Resolve defaults |
| Automatic | A default was resolved and captured | Preserve the captured rate | Resolve defaults again |
| Explicit | An authoritative rate was supplied, including zero | Preserve and validate | Preserve and validate |

This table describes the new contract's operations. For compatibility,
ordinary triggers do not implicitly initialize persisted Uninitialized
journal sides or purchase lines: they continue using their legacy paths
until a caller deliberately invokes a new typed operation.

Explicit includes user/API overrides and authoritative values passed from
source documents into posting journals. It does not mean only manual UI
entry. The same rules apply independently to the journal account and
balancing side; swapping sides must swap their states with their rates.

Reset-to-default is an explicit operation: replace the rate with the current
default and change its state to Automatic. Do not infer reset intent from
assigning zero or assigning a value equal to today's setup.

The scalar foundation exposes the state as a typed enum passed with the
percentage. Journal fields 6250 `Non-Ded. VAT Rate State` and 6251
`Bal. Non-Ded. VAT Rate State` persist each side independently. Their default
is Uninitialized and they are not editable UI controls. Purchase Line uses
field 6250 `Non-Ded. VAT Rate State` with the same enum and default.
Temporary Invoice Posting Buffer also uses field 6250 with the same enum.
These allocations avoid the Sustainability app's existing journal fields
6214-6222, purchase-line fields 6210-6242 and invoice-buffer fields 6210-6215.

### 3.1 Initialization policy and admissible evidence

Initialization is a deliberate operation, not a deployment side effect.
For a genuinely new transaction, a creation caller may invoke the typed
Initialize operation once the actual account and VAT context are available;
this resolves Automatic intent. An authoritative supplied rate uses the
typed SetExplicit operation, including zero. These opt-in calls do not
require a country percentage-replacement subscriber for fixed-rate choice.
They do not retire country amount/posting hooks or enable a company cutover.

A row being newly inserted, temporary, Uninitialized, or created after
deployment is not proof that its contents describe a new transaction.
Copy/import/generated-line callers must first apply the relevant source
handoff contract. They must not replace inherited authority with today's
defaults merely because they are constructing a new destination record.
There is no blanket OnInsert initialization or automatic legacy backfill.

Existing open records require the following evidence policy. The candidate
outcomes describe a future reviewed conversion under WP07, not behavior
implemented by the current read-only preflight.

| Evidence for the exact record and journal side | Permitted disposition |
|---|---|
| Valid persisted Automatic/Explicit metadata from the new contract | Retain its state and captured rate; do not resolve today's defaults |
| Proven final default-resolution operation and its original effective rate | Automatic at that captured rate, including zero; not a new default lookup |
| Proven final supplied override or authoritative source handoff | Explicit at the proven rate, including zero, subject to the applicable lifecycle policy |
| An Uninitialized side has an approved mapping proving it outside the applicable conversion scope | Leave Uninitialized and record the not-applicable disposition; do not manufacture Automatic zero |
| Missing, incomplete or contradictory evidence | Leave unchanged and Uninitialized where not already captured; report an unresolved blocker |

Evidence must establish intent as well as the effective percentage.
An original default-resolution record must also establish that a later
override did not supersede it. A known rate with unknown intent does not
become Explicit merely to make conversion pass. Current or historical
percentage equality, zero/nonzero amounts, document/posting dates, existing
enable flags and a setup/account percentage alone are insufficient.
Do not derive an original rate by dividing rounded split amounts.

Source recovery additionally requires a reliable source-to-target link and
the actual operation/options that determine the target's authority. Apply
sections 6.4 and 6.6-6.8: ordinary recalculated Automatic copying is not the
same as a frozen snapshot or receipt-invoicing handoff. A source number or
source Automatic state alone cannot establish the target state. A changed
open-order rate and a different posted receipt rate are not intrinsically
conflicting; the lifecycle contract determines which governs the handoff.
Posted-source evidence recovery is not implemented by the current preflight.

Treat journal main and balancing sides independently. Proof on one side
does not justify initializing both. Side exchange carries each side's state
with its rate; it must not manufacture missing intent. Country percentage
direction must be known before comparison or conversion; NO/IT inverse
percentages are normalized only by their approved migration mappings.
If applicable legacy and W1 evidence disagree after that normalization and
the lifecycle rules, preserve both, diagnose the conflict and block the
affected conversion/cutover. Invalid captured data is an error, not permission
to fall back to defaults or erase its recorded state.
A not-applicable disposition must not erase existing captured metadata.

A deliberate user/API decision to set an override or resolve/reset a default
on an existing unposted line remains possible through the typed operations.
It is a new forward-looking decision with normal validation/recalculation,
not proof of the old intent or an automatic migration shortcut. WP07 must
record such a decision when used to resolve a conversion ambiguity.

The WP07 evidence/disposition record must identify company, target record,
journal side, original field IDs/values and percentage direction, supporting
source/provenance and relevant lifecycle options, the proposed state/rate,
and the approved mapping or explicit review decision. It must retain the
original values and identify unresolved conflicts. Evidence admission does
not waive eligibility, amount/schedule reconciliation or partial-posting
checks; posted portions and historical records remain unchanged.
WP03 adds no conversion writes, audit schema or evidence-recovery mapper.

## 4. Fixed-rate default and validation rules

For an eligible transaction, precedence is:

1. Retain an Explicit rate.
2. Use a configured purchasing G/L-account default when resolving defaults.
3. Otherwise use VAT Posting Setup's standard non-deductible percentage.

Account defaults have both `Use Non-Ded. VAT Default` and
`Default Non-Deductible VAT %`. With the flag off, a stored zero or stale
percentage is ignored. With the flag on, zero is a configured default.
The flag defaults to false, preserving existing W1 behavior.

The supplied account must be the actual purchasing/expense account, or an
explicitly resolved fixed-asset posting account. Do not silently use a
vendor, bank, arbitrary balancing account, or inferred item posting account.
When the default is configured, require a nonblank account number and Posting
account type.

Eligibility is separate from precedence: W1 must be enabled, posting type
must be Purchase, VAT calculation type must be supported, and the setup
must allow non-deductible VAT. Non-applicable defaults resolve to zero.
A nonzero supplied/captured rate in an ineligible context raises an error,
rather than bypassing eligibility or silently replacing the rate.
Nonzero rates also retain the existing unrealized-VAT restriction, including
when the nonzero rate comes from an account rather than VAT setup. Callers
still run document/prepayment and other posting checks; rate validation is
not complete document validation.

Validate every used rate in 0..100. Do not clamp invalid values. The new
fixed-rate API rejects unsupported application modes instead of treating a
country enum extension as an ordinary fixed setup.

The caller supplies an already-retrieved VAT setup and, where applicable,
the resolved G/L account. This is not a missing-record lookup API. Validation
finishes before percentage/state outputs change.

## 5. Foundation API

New methods on codeunit 6200 delegate to codeunit 6201:

| Operation | Contract |
|---|---|
| InitializeNonDeductibleVATRate | Resolve only Uninitialized state; validate and preserve Automatic/Explicit rates |
| RefreshNonDeductibleVATRate | Resolve defaults for Uninitialized/Automatic; validate and preserve Explicit |
| SetExplicitNonDeductibleVATRate | Validate a supplied percentage, then set the percentage and Explicit state |
| ResetNonDeductibleVATRate | Resolve the current default, then set the percentage and Automatic state |

Initialization, refresh and reset receive VAT Posting Setup, general posting
type and a default G/L account. Explicit assignment needs no default account.
Percentage and state are separate `var` outputs.

Existing facade signatures/events retain their legacy behavior for
Uninitialized sides. The scalar fixed-rate operations do not invoke legacy
country replacement events. Typed journal operations reuse existing amount
calculation; this is not a claim that country amount subscribers or posting
customizations can already be retired.

## 6. Transaction integration

### 6.1 Implemented: opt-in journal sides

The four facade methods have journal overloads accepting `var GenJournalLine`
and a Boolean selecting the balancing side. Explicit assignment additionally
takes the new percentage. They update the record buffer and recalculate that
side; callers remain responsible for inserting or modifying database records.
For Purchase they retrieve the side's VAT Posting Setup, failing explicitly
if it is missing. Other posting types resolve to a non-applicable zero context.

Only the selected side's actual G/L account supplies a journal account default.
No vendor/bank account is inferred, and the shared `FA G/L Account No.` is not
assumed to identify a specific journal side. Proven side-specific FA account
resolution remains a later integration task; scalar callers can already pass
an explicitly resolved account.

For initialized sides:

- Amount, VAT-amount and currency revalidation preserve and validate the
  captured rate instead of looking it up from current defaults.
- Direct percentage validation records Explicit intent, including zero;
  internal application of a default restores Automatic state.
- Account and VAT-posting-context validation refresh Automatic rates and
  retain/validate Explicit overrides. Refresh precedes dependent amount
  recalculation so a newly ineligible default can become zero.
- Removing an account explicitly resets that side to Automatic zero; the
  opposite side's intent is retained.
- A zero rate clears that side's existing split, including main-side ACY and
  VAT difference fields, even when legacy calculation would exit early.
- Journal-side exchange carries state with percentages and existing splits.

Existing supported amount-calculation boundaries remain: Normal/Reverse
Charge VAT on both sides, plus Full VAT on the main side. Nonzero balancing
Full VAT is rejected by the new contract rather than silently retaining stale
amounts; adding that capability is not part of this slice.

Captured Normal/Reverse Charge VAT journals support deferrals, including
explicit zero and opting in an existing deferral line. Deferral posting
consumes the main side's captured rate; the standard main-side-only schedule
ownership is unchanged. See section 6.5. Nonzero captured Full VAT deferrals
remain blocked; their VAT-only allocation needs a separate design.

### 6.2 Implemented: opt-in purchase lines

The four facade methods also have purchase-line overloads accepting
`var PurchaseLine`; explicit assignment additionally takes the percentage.
They update the record buffer and recalculate amounts, leaving database
insertion/modification to the caller. A configured nonblank transactional
line must have its VAT Posting Setup. Blank/comment lines resolve to a
non-applicable zero context rather than looking up an unrelated setup.

Only a G/L Account line supplies its actual account as a default source.
Item, resource, charge and FA lines do not infer an expense or acquisition
account. Their eligible default remains VAT Posting Setup until a proven
account-resolution integration is supplied.

For initialized lines:

- Quantity, direct-cost, line/invoice-discount and VAT amount recalculation
  retain and validate the captured rate. They do not re-read a changed
  setup/account percentage as a new default.
- VAT-business/product-group validation refreshes Automatic defaults and
  preserves/validates Explicit rates. Direct percentage validation records
  Explicit intent, including a zero equal to the current default.
- No. validation carries state through the existing `Init()` and applies
  the new account/VAT context. FA selection preserves state before its
  earlier VAT-group validation. Clearing No. or Type resets the erased
  line's intent to Automatic zero; selecting a number again resolves defaults.
- Zero clears non-deductible base, amount, difference and stale prepayment
  non-deductible amounts. Changing the rate invalidates its old VAT difference.
- Purchase Header line recreation carries rate and intent. A currency-only
  recreation protects captured Automatic rates from the No./VAT-context
  validation performed while rebuilding lines, then restores Automatic
  state. Explicit overrides are retained; other header-context recreations
  refresh Automatic defaults.

Existing same-VAT-identifier mixed-rate checks and unsupported
prepayment/unrealized-VAT restrictions remain in force. Initialized purchase
lines support Normal/Reverse Charge VAT deferrals, including explicit zero,
under section 6.5. Nonzero captured Full VAT deferrals remain blocked.
No new UI activation, open-record classification or posted-copy semantics
is implied by the purchase-line APIs.

### 6.3 Implemented: authoritative purchase posting propagation

The existing purchase-to-buffer and buffer-to-journal `Copy` operations are
the integration points. No parallel posting engine or new posting event is
introduced.

- A captured purchase rate, whether Automatic or Explicit, becomes Explicit
  in the posting buffer and generated journal. The source purchase line's
  state is unchanged. Explicit now denotes source authority, not a fresh
  manual override.
- Source preparation and buffer-to-journal transfer validate eligibility
  without refreshing a setup/account default. Copied nonzero LCY/ACY splits
  and VAT difference retain the existing rounding; copying does not call
  percentage validation or amount recalculation. Captured zero clears stale
  non-deductible amounts/difference at both transfer boundaries.
- Existing discount and reverse-charge preparation carries the buffer field
  through the normal record operations. Discount amounts use its captured
  percentage, not a discount account's current default.
- Captured groups have a bounded state/rate suffix in their buffer key
  (section 6.15); Uninitialized
  keys remain unchanged. This minimum ownership partition prevents a legacy
  line from acquiring captured intent (or a captured line from losing it).
  Equal Automatic/Explicit source rates can combine because both become
  Explicit in the buffer. Different captured percentages now have distinct
  keys; a forged collision still errors before amount aggregation. Complete
  mixed-rate posting and rounding remain WP04 work.
- Copying an Uninitialized source clears stale target rate-state metadata.
  Its existing numeric copying and legacy journal validation remain intact.
  No sales/service source is implicitly initialized.

Nonzero captured Full VAT deferral guards remain in force, including callers
that assign a deferral code without field validation.
Posted-journal/document copying and historical corrections are not activated
by this transfer contract.

### 6.4 Implemented: posted-journal snapshot round trip

`Posted Gen. Journal Line.InsertFromGenJournalLine` archives each captured
journal side as Explicit, retaining its percentage (including zero) and
the existing rounded numeric values. The source journal's intent is unchanged.
Matching field IDs carry state (`6250`/`6251`) and balancing percentage,
transaction-currency and LCY splits (`6209`-`6213`) through `TransferFields`.
The existing main-side ACY and VAT-difference fields remain unchanged.

The archive gate is per side. Uninitialized main-side fields retain their
existing projection; Uninitialized balancing sides leave the five new
numeric archive fields zero, as those fields were not previously stored.
Existing posted records remain Uninitialized; no upgrade infers intent from
their percentages or classifies historical zero values.

The standard posted-journal copy path freezes either captured state as
Explicit immediately after transfer, before posting-date or reverse-sign
validation. An unchanged copy retains the numeric snapshots. Date/sign
options keep standard amount/currency recalculation using the captured
percentage, not today's setup/account default. Copied Explicit rates remain
authoritative during subsequent VAT-context validation.

This is the ordinary posted-journal copy contract, not exact historical
ledger reversal. It does not restore old exchange rates or blindly reapply
old LCY splits after changing the posting date. Historical corrections remain
separate work; ordinary purchase-document copying is covered in section 6.7.

### 6.5 Implemented: captured-rate deferral posting

The existing purchase deferral buffers are owned by the generated journal's
`Deferral Line No.`. Invoice-buffer grouping already separates captured and
legacy intent and rejects different captured rates within a group. That
ownership carries the authoritative rate without adding fields to deferral
headers, lines or posting buffers.

- A new read-only facade overload, `GetNonDeductibleVATPct(GenJournalLine,
  DeferralDocType)`, validates and returns a captured main-side rate without
  resolving defaults, recalculating amounts or changing source intent.
  Uninitialized journals delegate to the original document-type-based
  resolver, retaining its events and behavior.
- `PostDeferral` and `PostDeferralPostBuffer` use captured rates, including
  zero, instead of current setup/account percentages. Captured intent takes
  precedence over the existing percentage callbacks; those callbacks retain
  their legacy behavior for Uninitialized sources.
- Captured direct-journal purchase deferrals use the configured non-deductible
  purchase VAT expense account, falling back to the source posting account
  when blank. They do not inherit a default from the deferral account.
- Existing signed period allocation, LCY calculation and separate rounding
  remainders remain in place. Normal and Reverse Charge VAT are supported.
  Nonzero captured Full VAT deferrals are explicitly rejected in purchase,
  journal and posting-buffer checks rather than applying a base-times-rate
  calculation to a VAT-only source.

The prior blanket guards are removed only for these supported paths. This
does not enable prepayments, unsupported unrealized VAT, broad activation,
dated-coefficient refresh or historical correction.

### 6.6 Implemented: copying unposted purchase documents

The existing `Copy Document Mgt.` purchase-line path applies the approved
policy to Quote, Blanket Order, Order, Invoice, Return Order and Credit Memo
sources. It neither activates legacy lines nor modifies source intent.

| Source state | Recalculate Lines off | Recalculate Lines on |
|---|---|---|
| Uninitialized | Existing legacy copying | Existing legacy recalculation; remains Uninitialized |
| Automatic | Preserve captured rate as Explicit | Resolve destination setup/actual G/L-account default; remain Automatic |
| Explicit | Preserve rate as Explicit | Preserve and validate rate as Explicit |

Zero is authoritative in either captured state when copying a snapshot,
and in Explicit state when recalculating. Recalculation deliberately
refreshes an Automatic zero like any other Automatic rate.

Snapshot intent is frozen before currency/discount validation. Rebuilt lines
receive rate intent after Type validation (which resets line fields), before
No./VAT-context and amount validation. Automatic destination resolution
therefore uses the standard typed line-context refresh; Explicit overrides
never acquire a destination default. Existing system-created lines bypassing
line rebuilding use the snapshot policy even when Recalculate Lines is on.

Captured destination lines are checked before insertion for eligibility,
unsupported posting contexts and the existing same-VAT-identifier rate
restriction. Normal copy amount, currency, discount and deferral behavior
is retained; snapshot copying does not introduce a separate amount
recalculation or promise exact historical LCY reversal.

The same policy extends to newly captured posted and archived purchase
sources under section 6.7. No state is inferred from old percentages, zeros
or current setup.

### 6.7 Implemented: posted/archive purchase snapshots and ordinary copying

Purchase posting retains the original line's rate state on Purch. Inv. Line,
Purch. Cr. Memo Line, Purch. Rcpt. Line and Return Shipment Line. Archiving
retains it on Purchase Line Archive. Both Automatic and Explicit are stored
without changing source intent or refreshing a default; zero is retained.
Unlike posted journals, these document snapshots retain the original state
so Recalculate Lines can distinguish an old default from an override.

The state uses field 6250 except on Purch. Inv. Line, where Sustainability
already owns 6250 (`CBAM Reported`). Invoice state uses 6251 and is assigned
explicitly in `InitFromPurchLine` and both invoice-to-purchase copy transfers.
Other state transfers use their matching field IDs. Receipt and return
shipment lines additionally store percentage field 6200, matching Purchase
Line. No new base/amount stores are introduced: invoices, credit memos and
archives keep their existing numeric projections; receipts/shipments carry
the rate needed for standard copy recalculation.

The existing posted-document buffers and archive-copy path apply section
6.6's policy, including freezing captured intent before snapshot validations
and carrying it past the Type reset when rebuilding lines. Automatic rates
refresh only on deliberate line rebuilding; Explicit rates, including zero,
remain authoritative. Captured destinations are checked before insertion
for eligibility and existing unsupported-context/mixed-rate restrictions.
The persisted posted/archive source remains unchanged by copying.

Existing records default to Uninitialized. Legacy sources continue through
their existing copy/recalculation behavior and are not opted in because a
percentage is zero, nonzero or equal to today's setup. This slice performs
no migration, broad activation or reinterpretation of historical amounts.
Ordinary currency/discount/sign handling is unchanged; exact historical
correction/reversal remains separate work. Receipt/return-shipment invoicing
uses the distinct handoff in section 6.8 rather than ordinary-copy refresh.

### 6.8 Implemented: receipt/return-shipment invoicing

Get Receipt Lines and Get Return Shipment Lines take captured rate authority
from the posted receipt or return shipment, not the current open order.
Automatic and Explicit sources both produce Explicit invoice/credit-memo
lines at the posted percentage, including zero. Changed order rates and
current setup/account defaults cannot replace that snapshot.

The handoff seeds rate metadata after destination identity/quantity resets,
before normal quantity, cost, discount and deferral validation. It uses the
existing read-only eligibility/mixed-rate check rather than invoking a typed
setter that would recalculate an uninserted line prematurely. Standard
quantity and amount recalculation remains in charge: current order costs and
discounts are retained, and partial invoicing consumes only the selected
quantity. This is a captured-rate handoff, not exact historical amount copying.

An Uninitialized posted source leaves the destination Uninitialized and keeps
the legacy numeric order-line flow, even if the order was opted in after the
receipt/shipment. No captured state is inferred from that later opt-in or from
the posted numeric percentage. Neither source snapshot nor open-order intent
is reclassified by the handoff.

Captured destinations still require an eligible VAT context and satisfy
existing prepayment, unsupported-calculation and same-VAT-identifier rate
restrictions. No grouping relaxation or activation is introduced.

### 6.9 Implemented: conservative read-only open-line preflight

VAT Setup exposes **Non-Deductible VAT Preflight**. Codeunit
`Non-Ded. VAT Preflight` also exposes filtered `CheckPurchaseLines` and
`CheckGenJournalLines` APIs for bounded inventories in the current company.
Inputs switched to another company are rejected. Output uses temporary Error
Message records with source record/field links
and company/key details; persistent output buffers are rejected.

The approved first-slice policy is deliberately conservative:

- Every Uninitialized transactional line/side is reported as requiring
  evidence review, including zero and equality with current defaults.
  No new initialization candidate is inferred.
- Automatic/Explicit metadata is reported as captured intent, not as
  eligibility or activation approval. The scan does not refresh it.
- All unposted transactional purchase lines with a number are included,
  regardless of header status or partially posted quantities. Comment and
  unfinished blank-number lines are outside this inventory.
- Journal main and balancing sides are independent. Populated account
  sides are inventoried even outside Purchase posting type; an otherwise
  empty side is included only when it has a Purchase context, recorded
  state, percentage or standard non-deductible split/difference data.

The scan collects record-specific errors without stopping at the first
invalid line. It reuses scalar rate validation and shared calculation guards
for range/state, missing VAT setup, unsupported mode/context, unrealized VAT,
purchase prepayments, balancing Full VAT and Full VAT deferrals. Purchase
mixed-rate checks cover the whole document even when the input selects only
one line. Captured intent and errors can therefore coexist for a record.

Only temporary diagnostics are written. No transaction, setup, posted record,
deferral schedule or activation flag is modified; no validation trigger or
typed setter is run on a transaction. For legacy numeric validation only,
a local scalar state is treated as Explicit so today's defaults are not read
as initialization evidence. This does not classify the source record.
Current enablement still applies: when W1 is disabled, nonzero rates can fail
current-context eligibility. The UI warns that this is not simulated cutover.

This is not WP07's complete company preflight or a readiness certificate.
Country-specific legacy evidence/mappings, posted-source evidence recovery,
setup/account inventory, amount/schedule reconciliation and actual conversion
remain separate. No migration or activation is authorized by an empty error
list or by captured-state information.

### 6.10 Downstream ownership and activation gates

| Work outside WP03's fixed-rate opt-in acceptance | Owning package |
|---|---|
| General mixed-rate identities, grouping, remainders and grouping-dependent VAT-difference behavior | WP04; BE-specific statistics/UI policy also requires BE rollout sign-off |
| Complete shared forward posting/costing and exclusion of duplicate country adjustments | WP05 |
| Exact original-split recovery for historical corrections/reversals and representation-aware historical readers | WP06, completed against WP05 |
| Evidence recovery/mappings, full company preflight, open-record conversion, reconciliation and guarded cutover | WP07; country mappings/rollout in WP08-WP10 and WP12 |
| Statutory and standard-field consumer compatibility across cutover | WP11 and the applicable country rollout |
| Dated modes, VAT Reporting Date refresh, coefficient corrections and CZ capability/rollout | WP12 |

WP07 must apply section 3.1 to existing W1 and BE/NO/IT/CZ records.
The current inventory diagnoses uncertainty; it does not implement that
classification or provide a conversion-ready company assessment. NO/IT
percentage complementation belongs to migration, not fixed-rate resolution.
Completion of WP03 does not waive any downstream accounting, statutory,
compatibility or unsupported-scenario approval.

Keep the current mixed-rate restriction until WP04 establishes safe grouping.
Do not bypass it just to make a new account default pass document validation.
Existing unsupported prepayment/unrealized combinations remain blocked.

### 6.11 WP03 acceptance and handoff

WP03's deliverable is the fixed-rate opt-in implementation and canonical
contract, including the supported posting/copy/deferral/receipt handoffs,
the evidence policy in section 3.1 and the conservative read-only inventory.
Its exit criteria are:

- Supported opt-in callers resolve fixed rates through the shared APIs,
  preserve authoritative overrides/zero and refresh only as specified.
- Uninitialized persisted data retains legacy behavior until a deliberate
  operation; deployment and preflight do not initialize or convert it.
- The implemented lifecycle handoffs preserve the contracted rate/state
  authority and ordinary amount/quantity behavior, with existing unsupported
  contexts and mixed-rate restrictions still enforced.
- User-owned AL compilation, applicable analyzers/propagation checks and
  focused runtime validation pass for the WP03 changes, and acceptance
  evidence is recorded. Source fixtures or a commit alone are not a pass.

The fixed-rate initialization/evidence policy and package ownership are
defined by this contract. The latest preflight AL/runtime acceptance has not
been reported here, so WP03 is not marked fully accepted. No additional
conversion, dated-rate engine or exact historical reversal implementation
is required to close WP03. WP04 follows its acceptance; company activation
still requires the downstream gates in section 6.10.

### 6.12 WP04 first slice: grouping trace and logical identity proposal

This slice is a source trace and design proposal, not mixed-rate support.
No table key, aggregation, rounding implementation or validation is changed.
The existing purchase and preflight mixed-rate restrictions remain in force.

The following evidence is from `src\Layers\W1\BaseApp`; line references are
to the source at the start of this slice. Country/application/extension
consumers are not an exhaustive compatibility audit.

| Source / procedure | Current identity or ownership | Required follow-through |
|---|---|---|
| `Finance\VAT\Calculation\VATAmountLine.Table.al:323,396` / key, `InsertLine` | Identifier, calculation type, tax group, use tax and Positive; `Find` merges rows without captured intent/rate identity | Live and posted purchase producers must supply the same logical identity before insert/lookup |
| `Finance\VAT\Calculation\VATAmountLine.Table.al:840` / `UpdateLines` | Previous-row full-VAT residue follows the tax tuple, deliberately across negative/positive rows; ND amounts are calculated from each grouped row | Keep the full-tax rounding envelope distinct from rate-specific ND allocation |
| `Purchases\Document\PurchaseLine.Table.al:5730` / `UpdateVATAmounts` | Other-line sums filter the document, VAT identifier, tax group and tax area, not ND state/rate | Audit live editing as well as temporary-table calculation; do not partition full VAT blindly |
| `Purchases\Document\PurchaseLine.Table.al:7191,7430,7535,7546` / redistribution, calculation, finder, insertion | Old five-field lookup for totals/remainders; remainder rows are copied then initialized | Use one source-aware identity in both buffers and preserve it through `Init` |
| `Purchases\Document\PurchaseLine.Table.al:7605` / `GetVATAmountLineOfMaxAmt` | Compares the first negative and positive row under the old tax filters | Select the document correction owner over all eligible rows, not the first rate group |
| `Purchases\Posting\PurchPost.Codeunit.al:3328,3355` / `DivideAmount` | Positional five-argument `Get`; remainder uses copied record, `Find`, `Init` | Replace ambiguous source lookups coherently with purchase calculation/redistribution |
| `Finance\VAT\Calculation\NonDedVATImpl.Codeunit.al:506,534,650` / purchase update/divide/difference helpers | Allocate from the row/remainder supplied by the caller | Correct caller identity is mandatory; helpers cannot recover an already merged rate group |
| `Finance\ReceivablesPayables\InvoicePostingBuffer.Table.al:685,729` / `Update`, `BuildPrimaryKey` | Text Group ID contains business/account/tax/dimension/deferral/extension grouping and a captured-state suffix, but no rate; unequal captured rates fail `TestField` | Add a collision-safe captured-rate discriminator without changing legacy keys or losing extension grouping |
| `Finance\ReceivablesPayables\InvoicePostingBuffer.Table.al:794,811` / rounding adjustment/final posting | A record-level accumulator removes LCY-only residues and later applies them to an eligible posting row | Prevent ND residue from being consumed by a different rate/account group; preserve standard full-amount behavior |
| `Purchases\Posting\PurchPostInvoice.Codeunit.al:318,510,887,930,966` / shadow insertion, update, reverse-charge calculation | Reverse-charge shadow uses the same Group ID; full VAT has LCY/ACY scalar residues and ND update receives one shared remainder record | Keep shadow identity aligned and partition ND residue explicitly; do not reduce full output liability by the ND rate |
| `Finance\VAT\Calculation\NonDedVATImpl.Codeunit.al:1090,1482,1525` / buffer split and final rounding | Separate base/VAT and LCY/ACY fields, but callers/accumulators do not provide a rate-aware remainder lookup | Identify remainder ownership and final eligible recipient; never transfer captured ND residue into legacy/zero groups |
| `Finance\VAT\Calculation\VATAmountLine.Table.al:1009,1038` and `NonDedVATImpl.Codeunit.al:742,767` / posted purchase copying | Copy numeric rate/splits, then posted lines aggregate through `InsertLine`; no captured-state discriminator in table 290 | Carry posted source authority without reading current defaults or reclassifying legacy snapshots |
| `Sales\Document\SalesLine.Table.al:7655,7771`; `Service\Posting\ServAmountsMgt.Codeunit.al:86` | Shared old-key filters/max selection and positional `Get` | Preserve sales/service behavior and include these callers in the physical-key compatibility decision |

**Recommended logical identity.** Retain the existing tax tuple and Positive
for VAT amount rows, then distinguish Legacy from Captured and, only for
Captured, the authoritative ND percentage. Captured Automatic and Explicit
at the same rate may share an aggregate; aggregation must not change the
source line's state. Posting handoffs already normalize known authority to
Explicit. Captured zero must remain distinct from legacy zero. A legacy
group retains its old behavior, not a new rate inferred from its numeric
percentage. Never encode the rate by rewriting VAT Identifier.

For invoice posting buffers, retain the complete existing business grouping
and add captured identity/rate; do not discard account, dimension, deferral,
additional identifier or event-supplied grouping. Sign is not currently a
posting-buffer key component and must not be added unconditionally. Document,
currency and posting operation scope the buffers; LCY and ACY are separate
amount/remainder components of the same source group, not different rates.

**Physical representation selected.** Section 6.13 records the approved
internal rate-group side buffer. Table 290's public five-field key stays
unchanged. Appending a canonical Legacy/zero suffix is rejected for this
implementation: old five-argument `Get` would address only default suffix
values and filtered `FindFirst` could silently select one captured rate.
The side-buffer choice avoids that key break; it does not by itself solve
API transport, mixed-rate editing or external consumer compatibility.

The Group ID rate encoding must be deterministic and locale-independent,
preserve the supported decimal precision, and use unambiguous boundaries.
Reserve space for the complete discriminator within Text[1000]. Existing
`CopyStr` truncation and both grouping events must not remove it or collide
different rates; reject unrepresentable captured identities explicitly.
Increasing the field length or replacing the existing extension contract
is not authorized by this proposal.

**Rounding ownership.** First establish the existing signed full-tax total
under its tax envelope, including prices-including-VAT, invoice/base discounts
and document correction. Then allocate that full amount to rate groups and
calculate/redistribute their ND parts with independent remainders. Splitting
rows and rounding every group independently can change the full VAT total.
Adding rate to the `PrevVATAmountLine` reset comparison, or merely changing
key traversal order, is not a sufficient algorithm.

Rate-specific remainders must also distinguish the relevant sign, tax
component and calculation/posting scope. Base, VAT, VAT difference and ND
difference are not interchangeable; document currency, LCY and ACY residues
must not mix. Preserve existing negative-to-positive full-tax carry where
required, without allowing one rate's ND residue to fund another. Partial
invoicing consumes only its selected source group/quantity. Reverse-charge
full-output rounding and deductible-input splitting need separate ownership.
Final posting must consume every applicable residue in an identified eligible
group or report an error, not donate it to the next unrelated nonzero row.

**Implementation sequence and gates.** Follow section 6.13's selected
representation. Implement purchase live calculation, VAT amount producers,
finders, totals/remainders and document correction as one coherent path.
Then align posting-buffer keys, discount/account/deferral paths, reverse-charge
shadow and final LCY/ACY rounding. Complete posted statistics, reports and
editable VAT/ND-difference redistribution using the selected row's full
identity, with visible rates distinguishing multiple rows. Preserve legacy,
sales/service and supported prepayment behavior; nonzero ND prepayments stay
unsupported. Review country copies and external consumers under D11, including
BE statistics policy, before claiming compatibility.

F11 plus signed half-cent, partial-posting, discount/difference and currency
fixtures must pass user-owned AL/runtime validation with unchanged default W1
totals. Only after these paths are safe may the purchase restriction and its
preflight diagnostic be relaxed together. WP04 remains pending implementation
and acceptance; this design does not authorize country activation.

### 6.13 WP04 second slice: selected internal rate-group representation

The user selected **preserve the public key with an internal rate-group
buffer**. This closed the table-290 physical representation choice before
production changes. Section 6.14 records the subsequent internal purchase
implementation; mixed-rate posting and runtime acceptance remain separate.

**Storage and identity.** Use a new internal `TableType = Temporary` rate-group
table; no persistent split, upgrade classification or second editable source
percentage is introduced. Its primary key is the existing VAT amount tuple
(`VAT Identifier`, `VAT Calculation Type`, `Tax Group Code`, `Use Tax`,
`Positive`) followed by a Captured Boolean and a Decimal captured rate.
Use typed fields, not a formatted compound text key. Automatic and Explicit
both map to Captured=true without changing source metadata. Legacy maps to
Captured=false and key rate zero; any existing legacy numeric rate remains
payload handled by the old route, never initialization evidence.

Group payload contains only the transient inputs/results needed for quantity,
line and discount bases/amounts, full base/VAT, ND base/VAT and their calculated
amounts/differences. Rates are copied from source authority, not editable in
the group buffer and not resolved from destination accounts. Source-line
intent remains on the source record. One instance represents exactly one
company, document, filtered source set and quantity/calculation operation.
Separate temporary instances hold group totals and allocation remainders;
all identity fields are explicitly restored after initialization.

Table 290 remains the signed **full-tax envelope**, one row per existing key.
It owns existing full-VAT rounding and document correction. The side table
owns rate-specific results and ND allocation, not another full-tax engine.
When more than one logical group exists, the envelope cannot represent their
authority through its single `Non-Deductible VAT %` field. Never invent a
weighted percentage, treat zero as a mixed-rate authority or pick the first
group's rate. Known internal consumers may use the envelope for full totals
only; scalar-rate calculations and edits use the side table.

**Explicit transport, not hidden state.** Add internal paired-buffer
calculation/redistribution entry points for purchase callers. Pass the
envelope, group totals and operation-local group remainders explicitly where
required. Do not attach a hidden codeunit-global buffer to a VAT Amount Line
variable, use SingleInstance/session caches or derive ownership from temporary
SystemId. Record assignment, `Copy`, `Copy(..., true)` and `Clear(PurchPost)`
do not provide a side-buffer lifetime/transport contract.

The owner clears/rebuilds both outputs at the beginning of calculation,
preserves the caller's source filters and cannot reuse a group buffer for a
different document, currency, company or quantity scope. Posting owns its
pair through the complete operation; General/Invoicing/Shipping statistics
own independent pairs. Redistribution consumes the exact calculated pair,
including any accepted group edits, rather than recalculating it from changed
source lines and losing edits. Missing/mismatched groups are explicit errors.

**Legacy API boundary.** Keep existing public signatures and five-field
lookups usable for their existing supported single-rate/legacy inputs.
Existing public APIs that have no group parameter must not become an
alternative mixed-rate calculation/editing route after validation relaxation.
Require an explicit unsupported-mixed-input error at those boundaries;
do not silently return a first-rate projection or recreate groups from an
edited envelope. Existing mixed-rate rejection is therefore not removed
indiscriminately: updated internal callers become group-aware, while old
callers retain a bounded capability. A future external group-aware API is
additive work under D11, not exposure of the internal table by accident.

**Calculation integration.** Gather the old-key tax envelope and source-aware
groups in the same purchase traversal, preserving selected quantities,
discounts and event-adjusted source inputs. Reuse/refactor the existing
full-VAT calculation worker so the new route does not first calculate ND
amounts at a fictitious envelope rate. The existing public single-rate route
and its events retain their behavior. Calculate the envelope and document
correction once, allocate its full results to eligible groups, then calculate
and redistribute ND results per group. Aggregate only completed group results
for totals; never recalculate their sum with one scalar percentage.

The precise full-result allocation and tie-breaking must be implemented and
characterized against F07/F08/F11 before enabling mixed rates. Discount bases,
VAT/ND differences, prices including VAT and zero-denominator groups need
explicit rules; the storage choice alone does not approve proportional
allocation of every component. Group sums must reconcile to their envelope
and the selected source quantities without cross-rate ND remainder transfers.

**Statistics and copying.** Existing VAT Specification Subform and VAT Amount
Lines pages copy only table-290 records. Purchase Statistics passes that
projection back to `UpdateVATOnLines`; Purchase Order Statistics holds three
sets and clears Purch.-Post during refresh. These paths require explicit
paired setters/getters or a dedicated internal rate-group detail page, not
reuse of the old setters to carry hidden state. Retain the old tax-envelope
view for existing callers; updated mixed-rate purchase UI shows distinct
group rates and edits the selected group's discount/difference only.
Posted purchase statistics/reports must build groups from stored source
authority and amounts; they must not refresh defaults or recalculate history.

**Posting identity remains separate.** Table 55 keeps its Text[1000] Group ID
key; section 6.15 implements the captured-rate suffix described in section 6.12.
The side-table key is not a replacement for business/account grouping.
Use invariant decimal serialization (the existing AL `Format(Value, 0, 9)`
pattern), an unambiguous bounded suffix and explicit length/extension-event
collision checks. Preserve legacy Group IDs. Reverse-charge shadow and
rate/account-specific posting remainders use the same finalized identity.
Neither field length changes nor silent truncation are approved.

### 6.14 Implemented: internal paired purchase calculation/redistribution

Table 6266 `Non-Ded. VAT Group` and codeunit 6267 `Non-Ded. VAT Group Mgt.`
provide the temporary internal representation. Purchase Line has internal
paired-buffer overloads of `CalcVATAmountLines` and `UpdateVATOnLines`.
The existing public signatures still use their old route; table 290's key,
sales/service callers and ordinary posting/statistics entry points are
unchanged. No mixed-rate purchase/preflight/setup restriction is removed.

The paired calculation gathers group inputs in the existing purchase
traversal, retaining selected quantities, discounts and source authority.
Captured Automatic/Explicit at the same rate share a group; legacy and
captured zero do not. The table uses a separate captured-rate key field so
legacy numeric percentages remain payload, not inferred captured identity.
Outputs are reset/rebuilt completely, including previously filtered buffers.
Company, document, quantity scope, currency, date, tax context and source
filters travel with every group. Captured contexts reuse scalar eligibility
and calculation guards; nonzero prepayments remain blocked.

Table 290's existing full-VAT worker is reused with its ND stage disabled,
so a mixed envelope is never split at a fictitious scalar percentage.
Its existing signed carry, tax rounding and document correction run first.
Group allocation uses cumulative absolute net-line weights, with the largest
group last to close the envelope and primary-key order breaking ties.
VAT differences stay with their source groups rather than becoming weights.
VAT-inclusive bases retain gross-minus-VAT behavior without a base discount;
with a base discount their difference-free base is allocated separately.
The group also carries its adjusted **Taxable Base**: cumulative base-discount
rounding closes this component independently of table 290's unadjusted base.
F13's net 100 / taxable 98 therefore splits base 98, not 100. Deductible plus
ND base reconciles to that taxable component; consumers must not equate it
with the legacy tax-envelope base when a base discount applies.
Full VAT retains zero base. ND amounts are calculated once per completed
rate group, with explicit-zero cleanup and signed split/conservation checks.
The envelope's scalar ND percentage is not authority for mixed groups.

Redistribution validates the complete pair before writes. A fresh internal
calculation checks source group membership, quantities, raw line amounts,
rates, prepayment context and original discount/difference snapshots without
replacing the supplied results. This detects stale source data while keeping
the buffers explicitly owned by their caller. A reserved, initially empty
filter group isolates each rate/sign group without overwriting caller filters.
Existing purchase redistribution handles full amounts, discounts and ND VAT
inside that group; a separate operation-local pass allocates ND base and
checks that both ND components reconcile. No rate is refreshed or source
intent reclassified. Shipping retains the existing no-redistribution behavior.

Direct General-scope edits to VAT/ND differences after calculation remain
rejected. Section 6.20 adds explicit internal edit-and-apply operations;
it does not enable existing statistics editors. Existing source differences
captured before calculation are supported.
Extension-handled calculation without groups, mismatched scopes, missing
groups, impossible zero-denominator allocations and invalid splits are
errors, not first-group or zero fallbacks. The new route does not certify
external/country event compatibility.

Twelve new `Non-Deductible UT` source cases cover the isolated internal path:
F11 zero/50 totals; equal-rate authority normalization and legacy separation;
half-cent conservation/source-order independence; signed full-tax carry;
redistribution and filters; discounts/differences; adjusted taxable bases;
partial invoice quantities;
wrong scope/stale sources; gated general difference editing; reused filtered
outputs; and signed VAT-inclusive amounts. These are not ordinary mixed-rate
posting tests and no AL/runtime pass is claimed.

W1 deltas are propagated while retaining country-specific legacy calculation
logic. Section 6.15 adds table-55 rate identity and section 6.16 adds internal
paired purchase posting/division. The next slices still need
reverse-charge shadow/final posting, statistics/report/editing transport,
live-editor alignment and coordinated validation/preflight relaxation.
LCY/ACY posting allocation and country activation are not delivered here.

### 6.15 Implemented: captured-rate invoice posting identity

Table 55 keeps its Text[1000] primary key and all existing business, account,
tax, dimension, job, deferral and additional/extension grouping. Uninitialized
keys, including their legacy truncation behavior, are unchanged. Captured
keys retain the ten-character state discriminator and append
`|NDV:<invariant rate>|`. The percentage is serialized with
`Format(Value, 0, 9)` and fractional trailing zeroes are removed without
rounding. Captured zero remains distinct from legacy zero, equal rates
combine, and different supported fractional rates cannot collide.
Purchase preparation still normalizes Automatic/Explicit authority to
Explicit; direct buffer state grouping is not relaxed.

The complete captured prefix and suffix must fit before assigning the key;
overflow is an explicit error rather than truncation. Both grouping events
remain available. The before-build event may supply additional grouping and
the after-build event may customize the prefix, but the latter must retain
the complete suffix and captured authority. The before-update event is
checked against the finalized identity before any buffer insert or amount
aggregation. Existing state/rate checks still reject forged collisions with
legacy or other captured rows. Direct captured rates outside 0..100 are
rejected; legacy numeric payload is not reclassified or range-checked here.

Seven new `Non-Deductible UT` cases cover legacy/explicit-zero keys,
fractional precision and equivalent decimal values, invalid rates and 100%,
exact length/overflow boundaries, permitted extension prefix customization,
lost suffixes, and rate replacement after build/before update. The previous
different-rate rejection case now verifies separate valid 50%/25% buffers
and their amounts. Manual subscribers are bound only inside the relevant
cases. These are source cases for user-owned AL/runtime validation.

Miapp propagation preserves all six country copies' existing fields and
logic. This slice does not switch purchase callers to paired groups, partition
posting/LCY/ACY remainders, complete reverse-charge shadow handling, or enable
mixed-rate documents. Those integrations and statistics/editing remain
prerequisites for coordinated validation/preflight relaxation.

### 6.16 Implemented: internal paired Purch.-Post and DivideAmount

An additive internal `RunWithCheck(Header, UseNonDedVATGroups)` overload
explicitly selects paired purchase calculation and division. The existing
one-argument overload passes false; ordinary posting and `SumPurchLines2`
retain their existing route. The Boolean travels through the commit-control
wrappers and line processing, not a hidden global buffer. Line processing
owns the temporary envelope, groups and group remainders for its operation.
After the existing calculation event, posting validates the pair and current
source inputs before processing lines.

An internal paired `DivideAmount` overload selects the exact captured-rate,
legacy and sign identity. It projects that group's inputs and remainder into
isolated one-row VAT Amount Line buffers, then reuses the existing full-tax,
discount and deferral worker. The public six-argument signature retains its
legacy behavior. Clause/category metadata travels explicitly; scope and
original group targets remain on the side buffer when fractional remainders
are copied back.

The taxable-base component is allocated cumulatively from the actual rounded
net amounts. Without a base discount, a VAT-inclusive line's taxable base
therefore remains its net amount rather than rounding the gross-weight split
a second time. ND base follows the allocated taxable-base component, and ND
VAT follows the allocated full VAT component. A zero component receives no
ND amount and cannot consume another line's carried residue. Signed splits
must stay within their full components. A group closes only after both its
gross line amount and selected quantity are consumed; final checks reconcile
all financial targets, quantities and rounded residuals.

Wrong document/company/currency/date/quantity scope, stale remainders, missing
groups and overconsumed financial inputs are errors. Before/lookup hooks
cannot replace paired division through the old handled route. Late division
events cannot replace captured authority, selected quantity or the checked
document/tax context. General VAT/ND-difference and invoice-discount edits
remain gated against their original snapshots.

This is not mixed-rate activation. Real paired posting retains the
matching-percentage restriction, including legacy sources collapsed under
one legacy identity. Standalone internal division can exercise prospective
mixed temporary sources; ordinary posting, statistics and setup/preflight
restrictions are unchanged. Paired prepayment posting and receipt-only or
shipment-only Order/Return Order posting are unsupported.

Extra financial components are not silently projected to zero: non-default
unmapped input or output/remainder fields cause an explicit error. Posting
also requires the complete standard five-field VAT Amount Line key. APAC's
Full GST key dimension and NA's Tax Area key dimension require adapters
before this internal posting path can run there. ACY/EC and other country
components remain subject to their explicit capability checks. All ten
Purch.-Post copies retain their legacy workers and receive the new scaffold;
this does not certify country activation or external/event compatibility.

Thirteen focused `Non-Deductible UT` source cases cover zero/50 separation,
partial discounted taxable bases, positive/negative half-cent residues,
zero-full-VAT lines, signed VAT-inclusive net bases, trailing zero-amount
quantities, wrong scope, stale remainders, metadata/unsupported components,
the retained mixed posting gate, actual checked single-rate invoice posting
and late rate/zero-quantity amount replacement. These are prepared for user-owned AL/runtime
validation, not executed acceptance evidence.

Section 6.17 extends this route with reverse-charge full-output calculation
and identity-local final invoice-buffer rounding. Document-to-LCY conversion,
statistics/report/editing transport, compatibility review and AL/runtime
acceptance still precede ordinary caller switching and coordinated
validation/preflight relaxation.

### 6.17 Implemented: paired reverse-charge and final invoice-buffer rounding

The internal `"Non-Ded. VAT Invoice Posting"` capability explicitly carries
paired intent from Purch.-Post to invoice preparation and posting. The
ordinary `"Invoice Posting"` interface and its false-mode workers retain
their existing behavior. An implementation without the internal capability
cannot silently fall back when the paired route is requested.

Preparation owns temporary finalized-source, rounding and header-scope
buffers. Every updated posting row is captured, including discount and
fixed-asset contributions, rather than only the last reverse-charge row.
The scope includes company, document, vendor, currency/factor, dates,
prices-including-VAT, base discount and tax context. Missing/changed scope,
mixed legacy/paired buffer ownership, changed or missing source rows and
legacy handled replacements fail before invoice ledger posting. ClearBuffers
also clears this operation's scope and temporary data.

Paired table-55 keys add an explicit sign marker before the captured
authority suffix; source-currency sign remains distinguishable when LCY
rounds to zero. Business/account/dimension/extension grouping remains part
of the identity. Both legacy and captured paired keys reject overflow.
Final LCY residues have an explicitly transported pool keyed by that exact
final identity, not the ordinary document-wide pool. A residue can only be
restored to an eligible nonzero component of its own group; an orphaned
residue errors rather than being donated to another rate, account or sign.

Codeunit 6268 builds full reverse-charge envelopes by the unchanged public
VAT tuple/sign, independently of ND rate and posting account. It reuses
table 290's full-tax worker and signed envelope carry, allocates each
currency's full rounded base/VAT to the finalized rows, then calculates
each row's ND input split from its actual allocated full components.
Envelope inputs and expected full-tax rounding are checked after calculation;
legacy handled hooks cannot silently erase or replace full liability.
Envelope targets, consumed weights and emitted amounts must reconcile.
The header base discount is applied once; supplier/net amounts do not
change. Full output liability is never reduced by the input ND percentage.

In purchase invoice buffers, fields named ACY contain **source document
currency**, not additional reporting currency: CopyToGenJnlLine maps them
to Source Currency Amount/Source Curr. VAT Amount. LCY and source currency
therefore use their own amount precision. This is not a change to actual
additional-reporting-currency ledger conversion.

Twelve focused source cases cover full liability at ND 0/50/100, signed
envelope carry, different currency precisions, base discounts and half-cent
closure, sign/length identity, stranded final residues, shadow/scope errors,
handled envelope replacement and checked reverse-charge invoice posting
with net supplier balance.
These cases are prepared for user-owned AL/runtime validation, not executed
acceptance evidence. Country copies receive the opt-in scaffold while
retaining their ordinary workers; country adapters and event compatibility
remain activation gates.

Section 6.18 isolates the earlier document-to-LCY ND split. Statistics/editing,
country compatibility and AL/runtime acceptance remain pending. Ordinary
callers, the mixed-rate restriction and preflight/setup gates are unchanged.

### 6.18 Implemented: paired document-to-LCY ND split

Paired posting explicitly transports an operation-owned temporary currency
group buffer and purchase-header scope through ProcessPostingLines,
PostPurchLine and RoundAmount. The ordinary RoundAmount wrapper still selects
false, including statistics callers. No global mode flag, inferred record
lifetime or shared document-wide ND rounding pool is introduced.

Full amounts retain the existing cumulative document-to-LCY conversion and
supplier balancing. Only the paired ND conversion changes: after full LCY
amounts are assigned, ND base is split from the actual converted taxable base,
and ND VAT from actual converted gross minus net. The old document-wide
conversion of already-rounded ND source amounts is skipped. At 100%, the
input VAT component is not gross minus discounted taxable base.

Currency groups include source type/account or item number, posting groups,
tax context, dimensions, job, deferral, captured authority, numeric rate and
source sign. Grouping by source number is deliberately stricter than final
invoice-account aggregation: an item/account cannot donate its ND residue
to another source that later happens to share a posting account. Final
discount/FA invoice-buffer grouping remains section 6.17's separate concern.
Captured and legacy authority remain separate. Keys reject overflow.

Each group's cumulative converted full base/VAT determines its rounded ND
target; each line receives the target less previously emitted ND. A zero
full component receives zero ND and does not consume a residue. Splits stay
within the current signed full component. End-of-line-processing checks
reconcile each group's full/split totals and all emitted ND to document LCY
ND totals. The source-currency line copy remains unchanged; LCY documents
retain their already-calculated source split.

Header company/document/currency/factor/date/tax scope is checked before and
after conversion. Source and finalized financial/tax/rate identity is
checked around conversion hooks; handled replacement and late split changes
fail before costing or invoice posting. Country-specific ordinary conversion
workers remain intact. The standard-key and unmapped-component gates still
apply; this does not certify country or additional-reporting-currency activation.

Ten focused source cases cover zero/fifty, source-account/sign isolation,
zero-full VAT, 100% with discounted bases, legacy/captured separation, changed
scope and document totals, late hook replacement, and checked FCY invoice
posting. These are prepared for user-owned AL/runtime validation, not executed
acceptance evidence.

Section 6.19 adds opt-in read-only statistics transport. Report/editing
transport and live-editor behavior remain pending.
Ordinary caller switching, mixed-rate activation and coordinated
validation/preflight relaxation remain blocked on those integrations,
compatibility review and user-owned AL/runtime acceptance.

### 6.19 Implemented: opt-in read-only purchase rate-group statistics

Purchase Statistics and Purchase Order Statistics expose internal
`GetNonDedVATStatistics` and `RunWithNonDedVATGroups` entry points. They do
not replace ordinary page triggers, actions, header totals, posting sums or
the existing table-290-only editors. The explicit run entry points open a
dedicated read-only `Non-Ded. VAT Statistics` page. No ordinary caller is
switched and no mixed-rate/setup/preflight restriction is relaxed.

Codeunit 6267 snapshots the selected original purchase lines before calling
the paired calculation for General, Invoicing or Shipping. It does not feed
already-divided `GetPurchLines` results back into another quantity division.
The source record, its filters and its stored ND values are not redistributed
or updated. Existing full-tax calculation and rate-group splitting remain
the only calculation engine; this slice introduces no scalar-rate summation,
new VAT rounding or document-to-LCY statistics conversion.

The detail page owns independent full-envelope/rate-group pairs for the
three order quantity scopes. Invoice statistics supplies General only.
Internal paired setters/getters deep-copy both buffers, stage copies before
clearing destinations (including in-place copies), and reset output filters.
Clearing a posting codeunit or deleting a returned copy cannot lose or mutate
the page-owned pair. The displayed rows are another copy, not a shared
rate-group table. Switching the order view selects the corresponding stored
pair; invoice quantity-scope selection is disabled.

Every handoff checks company/document/currency/factor/date/tax/quantity
scope, captured authority and envelope/group reconciliation. A missing side
buffer, unavailable quantity scope or changed page document/header scope
errors explicitly. A new document requires a fresh page instance. Empty
selections clear both outputs and are valid supplied empty scopes. Standard
five-field tax-envelope keys and existing unmapped-component guards remain
required; this is not country adapter certification.

Rows show full base/VAT and deductible/ND amounts with separate captured
authority and group rate. There is no weighted or first-rate mixed-document
percentage. Modification is disabled, no close handler writes purchase lines,
and buffers marked/changed by a difference or invoice-discount editor are
rejected. Legacy VAT Specification Subform/VAT Amount Lines editing and
ordinary statistics opening behavior remain unchanged. Posted statistics,
reports, group-aware difference/discount editing and live-editor integration
are separate work; section 6.20 implements the internal editing backend,
not the page/editor integration.

Fourteen focused source cases cover both modal detail views, independent
order quantities, mixed zero/fifty totals, source/filter preservation, empty
and filtered output rebuilding, lost/mismatched pairs, unavailable scopes,
changed currency scope, edited buffers, detached/in-place copies and
consecutive documents. They are prepared for user-owned AL/runtime
validation, not executed acceptance evidence.

### 6.20 Implemented: explicit purchase rate-group editing backend

Codeunit 6267 exposes internal `UpdateVATAmount`,
`UpdateNonDeductibleVATAmount` and `UpdateInvoiceDiscountAmount` operations.
The current row in the supplied rate-group buffer identifies the selected
group. Each operation takes the explicit envelope/group pair and the original
purchase source selection. It applies the edit to source lines and returns
a detached, reconciled statistics pair; there is no hidden pending-edit state.
The dedicated detail page remains read-only by default; section 6.21 adds
an explicit General-scope editor. No ordinary caller is switched.

The backend accepts General and temporary-source Invoicing, not Shipping.
Persisted Invoicing edits remain gated: replacing full-line ND amounts with
partial-scope amounts could also replace full-line cost/deferral schedules.
Full-document editor coordination must be implemented before that gate moves.
The backend locks/reloads a persisted header, requires an open document,
preserves caller source filters,
and stages both output buffers before changing their inputs. Existing scope,
source-authority and reconciliation checks run before source redistribution.
For edits, a fresh calculation also checks the supplied calculated amounts,
discount bases and split components, not just original source snapshots.
Rejected inputs do not replace the caller-owned pair.

A VAT amount edit records the difference against that group's calculated
full VAT and splits the edited VAT at the captured rate using the actual
currency amount precision. An ND amount edit changes only that group's ND
difference. Captured zero cannot acquire ND amounts or differences. Signed
splits stay within their full components, and VAT-inclusive edits retain
gross amounts while adjusting the selected group's base. VAT/ND edits
require purchase setup to allow VAT differences; quotes and blanket orders
are excluded.

Invoice-discount edits reuse table 290's discount-base validation, clear the
selected group's VAT and ND differences as the existing discount editor does,
and rebuild the full-tax envelope once before rate-specific allocation.
They do not run a separate full-tax calculation per rate. Other groups keep
their differences; full-tax rounding can change their allocated full amounts
when the envelope's weights change. Automatic vendor invoice-discount
configuration blocks manual group discounts. Invoicing-scope discount edits
require the header to be in manual Amount mode already; the backend does not
silently convert discount policy or update header discount metadata. The
future live editor owns that document-level coordination.

Both difference limits use the sum of absolute differences across the full
document's rate/sign groups in the selected quantity scope, including groups
outside the caller's source filters. Opposing groups therefore cannot cancel
or conceal an over-limit edit. Currency precision, prepayment groups,
unmapped envelope components and additional document-rounding corrections
are checked before writes. The latter contexts remain unsupported rather
than losing their corrections during envelope recalculation. Invoicing
redistribution also rejects raw invoice quantities that exceed the calculated
receipt-limited group scope before changing any group.

The existing group-local redistribution worker remains in use. The explicit
editing route additionally persists General-scope VAT and ND differences,
refreshes Invoicing-scope ND amounts and their dependent costs/deferrals, and
verifies each group's discount/difference/ND totals.
For General, cumulative ND allocation uses actual rounded source VAT rather
than independent net weights; a zero-VAT source cannot receive another
source's ND amount, and changed ND amounts refresh dependent costs/deferrals.
Applied source snapshots are rebased only after reconciliation; the returned
pair has Modified=false and can be copied to the read-only page or used for
another explicit edit.
Directly altering buffers does not gain access to this private editing route.
Other quantity-scope pairs must be recalculated after source changes.

Fifteen focused source cases cover sequential VAT/ND edits, signed
VAT-inclusive conservation, selected-group discount resets, half-cent
full-envelope rounding, three-decimal currency precision, partial invoicing,
manual invoice-scope discounts, disabled/Shipping rejection, captured-zero
and out-of-range splits, full-document limits outside filters, stale sources
and excess discounts, persisted multi-line remainder allocation, bounded
zero-VAT source allocation, receipt-limited quantity rejection and protection
of persisted full-line amounts against partial-scope edits. These are
prepared for user-owned AL/runtime validation, not executed acceptance evidence.

Section 6.21 adds General-scope live editing and header discount coordination.
Persisted partial-scope editors, posted statistics/report transport,
country/extension compatibility, mixed-rate posting acceptance and coordinated
validation/preflight relaxation remain separate work.

### 6.21 Implemented: opt-in General-scope live statistics editor

Purchase Statistics and Purchase Order Statistics add internal
`RunWithEditableNonDedVATGroups` entry points. They initialize the detail
page through `SetEditableDocument`, separately from the existing read-only
buffer setters and run entry points. No ordinary document action or statistics
trigger is redirected.

The explicit editor permits General-scope VAT amount, ND amount and invoice
discount amount changes. Group identity, captured authority/rate, full and
split bases, and deductible results remain calculated/read-only. Captured
zero has no ND amount editor. Purchase setup, document type, prepayment
context and vendor-driven automatic discounts determine editability; the
backend still validates the operation independently of the page controls.
The discount column is hidden in the default read-only view.

The page does not write its displayed group row as authority. It selects the
original row in a detached copy of its owned General pair and calls internal
`UpdateStatisticsAmount`. That coordinator requires a stored current-company
header and a full-document General pair. It locks/reloads the header and
compares SystemRowVersion with the displayed snapshot before any edit.
Changed header metadata therefore cannot be silently overwritten. Unsupported
fields, filtered pairs and temporary headers fail explicitly; the original
backend's source/scope/precision/difference guards remain in force.

For a changed invoice discount, the coordinator records manual Amount mode
and the actual full-document sum of source invoice discounts on the header.
It resets source recalculate-discount flags with the established
`Purch - Calc Disc. By Type` helper, without invoking its scalar discount
redistribution path. Distinct group discounts therefore remain distinct,
rather than redistributing their total proportionally. Other VAT/ND edits do
not convert the header's discount policy. Returned header state is reloaded
for subsequent edits and output pairs are copied back only after coordination.

After an accepted edit, the page calculates fresh General/Invoicing/Shipping
pairs, staging every requested scope before replacing its owned buffers.
It restores the selected group and refreshes the display. The order's
Invoicing and Shipping views remain read-only, but immediately reflect the
new source discounts/differences; full-line ND amounts and cost/deferral
schedules are never replaced by a persisted partial-scope edit. Opening the
editor alone does not apply discounts, reset recalculate flags or change the
header. Source edits apply during field validation, not a close-time scalar
buffer projection.

Eight focused source cases cover modal invoice editing, repeated order edits
and quantity-scope refresh, distinct group/header discount totals and recalc
flags, stale headers, filtered pairs, unsupported fields/temporary headers,
non-writing initialization and automatic-discount controls/backend rejection.
The existing read-only modal case also verifies VAT amounts stay non-editable.
These cases are prepared for user-owned AL/runtime validation; no execution
or country compatibility pass is claimed.

Sections 6.22 and 6.23 extend this slice with persisted Invoicing editing,
posted transport and bounded ordinary caller integration. Shipping remains
read-only. Mixed-rate posting activation still requires the acceptance below.

### 6.22 Implemented: stored statistics and persisted Invoicing editing

Posted invoice and credit-memo adapters build detached General-scope pairs
from stored amounts, without resolving today's defaults, recalculating tax
or consulting today's feature setting. Stored taxable base is distinct from
net amount; signed deductible/ND amounts and differences are preserved.
The posted invoice rate-state field has a different field ID from Purchase
Line and is copied explicitly. Captured/legacy zero remain distinct.
Heterogeneous legacy percentages with no captured group identity fail
explicitly rather than acquiring a first or weighted percentage.

Each group carries source-table provenance: zero for live purchase lines,
the posted invoice/credit line table ID for historical transport. Validation,
page ownership and detached copies preserve it. Historical pairs cannot be
used by live editors or posting/division operations. Posted page setters
remain read-only and General-only, including when document numbers coincide
with a live document.

Purchase Invoice, Purchase Credit Memo and Self-Billing Invoice add an
explicit internal `SetNonDedVATGroups` report mode. Its dataset carries the
full five-field envelope identity, captured authority/rate, net and taxable
bases, full VAT, deductible/ND components, discounts and differences.
The report owns its buffers and rebuilds them for the current posted header.
Existing layouts and default report execution are unchanged; this is opt-in
dataset transport, not a new printed rate-group layout or ordinary report
activation.

The explicit live editor now permits General and Invoicing edits. Persisted
Invoicing redistribution requires an unfiltered full-document source and
matching invoice quantities. It updates invoice-only discount/difference
fields first, then recalculates full-line amounts, costs and deferral
dependencies through a fresh General pair. Partial ND bases or amounts are
never written into full-line financial fields, including ordinary paired
redistribution without a new edit.

A partial discount changes the full-line discount by the difference between
new and original invoice allocations; quantities outside the invoice retain
their discount budget. Under a calculated discount policy, the original
allocation is the calculated quantity projection, not a possibly uninitialized
stored invoice-discount-to-invoice field. Normalizing that field therefore
does not add the same discount again. An explicit first invoice-discount
edit may establish manual Amount mode through the live coordinator; direct
backend discount edits still require that mode. VAT/ND-only edits do not
change the header's policy.

After General recalculation, invoice-only discount/recalculate fields and
per-line VAT/ND differences are restored. An invoice difference cannot move
to a same-rate line with zero invoice quantity. Cost/dependency updates
continue to see full-line amounts. The coordinator records actual full-line
header discount totals, reloads header ownership and returns detached pairs.
Raw edited differences or invoice discounts remain rejected outside the
explicit editing operations in every quantity scope.

Fifteen additional source cases cover stored amounts and precision,
legacy/captured zero, signed credit taxable bases, posted/live provenance,
filtered/detached history, repeated partial discount budgets, initial manual
policy, scalar mixed-source rejection, supported scalar single-rate behavior,
filtered persistent-source rejection, full deferrals, invoice-line difference
ownership, calculated discount normalization and whole-document difference
limits including non-invoiced quantities. The previous persistent
partial rejection case now checks preservation of full-line amounts.
These are source cases for user-owned execution, not passing runtime evidence.

### 6.23 Caller compatibility and WP04 acceptance boundary

Live and posted statistics expose a Non-Deductible VAT Groups action.
Metadata-only mixed-source detection runs before legacy statistics preparation.
Supported mixed captured rates or authority redirect to the paired view;
open live documents use the explicit editor, other live documents and
posted documents use read-only views. The parent closes without running
legacy scalar close-time writeback or resetting discount flags. Default
legacy/single-rate statistics retain their existing calculation and controls.
Opening a group view does not itself persist edits.

Public scalar purchase calculation and redistribution signatures are
unchanged. They explicitly reject mixed captured sources before legacy
events/workers can project a scalar percentage. Group-isolated workers remain
usable by paired redistribution. Pure legacy sources retain their prior
country behavior; capturing one rate does not force the mixed route.
The public table-290 key is unchanged, and the new transport remains internal:
there is no implicit external paired capability or hidden codeunit state.

Source integration is propagated through the country hierarchy, preserving
local workers and hooks. This is not country activation or proof that a
handled/custom grouping subscriber supports the paired capability. Existing
handled calculation, unsupported key/component and posting guards continue
to fail explicitly rather than silently bypassing local behavior.

WP04 is **not accepted or activated** by these source changes. The remaining
exit work is user-owned AL compilation and runtime acceptance of F11/F12,
including actual modal redirect/close behavior, repeated partial edits,
cost/deferral schedules, report datasets/default layouts and relevant country
or extension hooks. Existing mixed-rate posting, matching-percentage and
preflight gates remain intact. Remove the corresponding gates together only
after the integration/rounding evidence is approved; do not claim a passing
mixed-rate posting matrix while the production posting guard still rejects it.
Country activation and retirement of duplicate local posting hooks remain WP05.

## 7. Dated rates and rollout boundaries

The full resolver context includes VAT Reporting Date: from the purchase
header for purchase lines and from the journal line for direct journals.
Do not substitute Work Date or implicitly equate it with Posting Date.

The fixed-rate foundation does not take an unused date parameter. Introduce
the dated overload when the dated capability consumes it. D06 still defines
precedence against account defaults/explicit rates, missing or overlapping
periods, precision, application modes and correction dates. No permanent
country-code switch is part of that contract.

NO/IT percentage complementation is migration work, not runtime resolution.
Approved new BE base semantics and NO W1 rounding remain unchanged.

The VAT Reporting Date input contract is specified for WP03; consuming it
through dated overloads and refresh is WP12 work. WP03 acceptance follows
section 6.11 and does not depend on downstream conversion or country
activation. The opt-in posting integration is not permission to activate a
country.

## 8. Foundation characterization

Eight new methods in the existing W1 `Non-Deductible UT` suite cover:

- Explicit zero surviving initialization and refresh.
- Configured account zero versus no account default, including captured
  Automatic zero and ignoring an unconfigured stale account percentage.
- Captured Automatic rates changing only on explicit refresh.
- Resetting Explicit state to the current default.
- Rejecting nonzero rates for disallowed, sales and Sales Tax contexts.
- Rejecting invalid supplied/setup/account percentages without changing the
  previously captured percentage or state.
- Rejecting account defaults that would enable unsupported unrealized VAT.
- Ignoring defaults when W1 is disabled and rejecting a nonzero override.

These are new foundation tests, not the eight WP02 tests already in CI.

## 9. Journal integration characterization

Twelve new methods in `Non-Deductible UT` exercise journal integration:
explicit zero through amount/VAT/foreign-currency validation; captured
Automatic rates versus posting-context refresh; configured account zero,
direct override and reset; account changes including ineligible context;
independent balancing intent; side exchange; unchanged Uninitialized behavior;
zero split cleanup; rejection of an ineligible Explicit rate; account
removal without losing the opposite side's override; rejection of an
unsupported nonzero balancing Full VAT rate; and deferral-code validation
preserving an initialized journal's explicit zero.

## 10. Purchase-line integration characterization

Thirteen new methods in `Non-Deductible UT` cover actual purchase editing:
explicit zero through quantity/cost/line and invoice discounts; Automatic
snapshots versus VAT-context refresh; configured account zero, direct override
and reset; No. changes; explicit-zero currency recreation; multiple Automatic
snapshots through currency recreation; unchanged Uninitialized behavior;
zero split/difference/prepayment cleanup; ineligible Explicit rates; line
clearing; the retained mixed-rate restriction; captured-zero deferral
validation; and a
nonzero explicit rate through item quantity/cost/discount recalculation.

## 11. Posting propagation characterization

Eleven new methods in `Non-Deductible UT` exercise the public purchase
buffer-preparation, grouping, discount-calculation and journal-copy paths:
explicit zero through subsequent journal context validation; Automatic
snapshots despite changed setup/account defaults; preservation of rounded
LCY/ACY splits and VAT difference; captured-rate discount amounts; separation
of legacy/captured groups with equal captured rates combining; separate
different-rate buffers (updated in section 6.15); reused legacy targets losing stale captured
intent; ineligible buffer context; captured-zero deferral transfer; zero-residue
cleanup at both boundaries; and captured-zero deferral preparation.

These are source integration cases, not a claim that full document posting
or container tests have run. The user owns compilation, publication and
runtime validation. The buffer field is on a Temporary table; that slice
introduces no posted storage or upgrade classification. No AL build,
analyzer or runtime result is claimed here.

## 12. Posted-journal round-trip characterization

Six new methods in `ERM Posted Gen. Journal Line` cover authoritative
archiving of both sides with retained LCY/ACY splits and VAT difference;
captured balancing zero beside an Uninitialized main side; the unchanged
legacy archive projection; public posting/copy-back of main zero and a
balancing Automatic snapshot despite changed setup/account defaults;
freezing supplied Automatic snapshots before date replacement and sign
reversal, including balancing zero; and legacy copying/revalidation without
acquiring captured intent.

Three cases exercise the archive API directly; three use real general-journal
posting and the public copy path with the existing modal-page infrastructure.
These cases are added source, not executed results. The user owns compilation,
publication and runtime validation.

## 13. Deferral characterization

Four previous blanket-guard cases now verify captured-zero validation and
transfer. Six new `Non-Deductible UT` cases cover read-only Automatic/zero
lookup, unchanged legacy resolution, rejection of an ineligible captured
rate and the retained nonzero Full VAT deferral guards at all three boundaries.

Ten new `Non Ded. VAT Misc.` cases exercise real purchase/journal posting:
captured zero, Automatic snapshots, changed setup/source/deferral-account
defaults, configured versus blank non-deductible accounts, Normal/Reverse
Charge VAT, foreign currency, credit signs, partial deferrals and six-period
rounding. They verify the initial allocation, complete deferral-account
clearance and the original-versus-period expense allocations.

No AL compilation, analyzer or runtime execution is claimed. These cases
remain for user-owned validation.

## 14. Unposted purchase-copy characterization

Twelve new `Non-Deductible UT` cases use the ordinary purchase-document
copy entry point. They cover Automatic/Explicit snapshot copying, including
zero; destination account defaults and a changed destination VAT context
for Automatic recalculation, including refresh of captured Automatic zero;
preserved Explicit nonzero/zero in the changed
context; both legacy paths remaining Uninitialized; and rejection of an
ineligible captured nonzero rate. Positive cases verify the resulting
split amounts and that the source rate, state and split remain unchanged.

These are source fixtures for user-owned AL validation; no compilation,
analyzer or runtime execution is claimed.

## 15. Posted/archive purchase-copy characterization

Nineteen additional `Non-Deductible UT` cases use actual purchase posting
or `ArchiveManagement.StorePurchDocument` followed by ordinary Copy Document.
Thirteen cover all four posted source tables, retained Automatic intent,
snapshot versus destination-default recalculation, Explicit nonzero/zero
and legacy Uninitialized behavior. Six cover archived-order snapshots,
Automatic recalculation, captured zero, Explicit overrides and legacy lines.
They assert destination rate/state and amounts, and re-read persisted
sources after copying to check that their captured intent is unchanged.

The existing unposted-copy cases share the same capture/assertion helpers.
The posting fixture temporarily disables document-total entry checks, with
Purchases & Payables Setup included in suite setup restoration.
These cases remain for user-owned compilation and runtime validation.

## 16. Receipt/return-shipment invoicing characterization

Twelve additional `Non-Deductible UT` cases use actual partial receipt/return
shipment posting followed by the standard Get Receipt Lines/Get Return
Shipment Lines codeunit entry points. Both directions cover captured
Automatic/Explicit rates, Automatic/Explicit zero, legacy sources whose order
was subsequently opted in, and rejection of an ineligible captured rate.

Positive cases change setup/account defaults and the open-order rate after
posting the source. They verify frozen destination authority while retaining
changed order costs, line discounts and the uninvoiced quantity. They then
reduce the invoice quantity, post it, and check signed non-deductible VAT,
the final invoice/credit snapshot, the remaining receipt/shipment quantity,
and unchanged source snapshot/open-order intent.

These are source fixtures for user-owned compilation and runtime validation;
no AL compilation, analyzer or runtime execution is claimed.

## 17. Read-only preflight characterization

Thirteen additional `Non-Deductible UT` cases cover ambiguous legacy zero and
matching defaults, captured Automatic and Explicit zero without refresh,
accumulated invalid/missing contexts, purchase prepayment/unrealized/deferral
restrictions, purchase mixed rates outside the selected-line filter,
independent journal-side zero intent, non-Purchase populated journal sides,
unsupported journal sides, disabled
feature preservation, persistent-output rejection and partially received
orders. Record/field-linked diagnostics include company context.

Focused helpers compare all normal source/setup fields before and after the
scan, including recorded state and amounts, and check caller-filter
preservation. The partial-order case also checks its header and posted receipt.
These cases remain for user-owned AL compilation and runtime validation.
