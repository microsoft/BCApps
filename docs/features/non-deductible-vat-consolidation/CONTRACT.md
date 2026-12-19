# Non-Deductible VAT - Canonical Rate Contract

> Work package: WP03 of `PLAN.md`
> Design direction approved: 2026-12-18
> Implementation: fixed-rate foundation, opt-in lines, purchase posting/copying, deferrals, receipt-invoicing handoffs and read-only evidence inventory; upgrades and broad activation pending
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
- Captured groups have a state suffix in their buffer key; Uninitialized
  keys remain unchanged. This minimum ownership partition prevents a legacy
  line from acquiring captured intent (or a captured line from losing it).
  Equal Automatic/Explicit source rates can combine because both become
  Explicit in the buffer. Combining different captured percentages within
  a group errors before amount aggregation; general mixed-rate grouping is
  still WP04 work.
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
of legacy/captured groups with equal captured rates combining; rejection of
different captured percentages; reused legacy targets losing stale captured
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
