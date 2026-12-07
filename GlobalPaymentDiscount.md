# Global Payment Discount Consolidation

## Status and purpose

This document proposes an implementation plan for consolidating W1, Belgian
(BE), and Spanish (ES) payment-discount functionality into configurable W1
capabilities. It is a design document, not a description of completed functionality.

The starting point is [PR #14004](https://github.com/microsoft/BCApps/pull/14004),
which introduces discount-posting abstractions and a payment-discount policy.
That PR is a compatibility refactor, not the complete globalization. It depends
on the ES extraction in
[PR #13976](https://github.com/microsoft/BCApps/pull/13976).
Resolve the dependency and refresh the comparison baseline before extending it.

Object names, field names, enum values, and API shapes below are proposed unless
explicitly identified as existing. Allocate object and field IDs during implementation.

### First implementation slice

The successor branch `feature/global-payment-discount-baseline` starts from
PR #14004's head. It adds characterization tests only; production calculation,
setup, and migration behavior are unchanged.

| Coverage | Boundary protected |
| --- | --- |
| Existing W1 policy and application tests | Default formulas, ledger bases, remainders, and payment application |
| New BE sales/purchase posting tests | A net amount of 100 with 20% VAT and a 2% discount remains payable as 119.60, with a conditional discount of 2 and a VAT base of 98 |
| New ES sales/purchase posting tests | The same inputs produce a payable amount of 117.60 after immediate deduction, with no remaining settlement discount |
| New ES VAT-buffer combination test | Four formulas plus the legacy blank invoice-discount base, for both signs |
| New ES VAT-buffer rounding test | Currency precision of 0.05 and remainder carry/reset across VAT identifiers, for both signs |

These are source-level additions, not passing runtime evidence. Compilation and
container-backed execution remain pending with the author. The broader Stage 1
acceptance matrix, especially service, mixed VAT, prepayments, and application
reversals, is not declared complete by this first slice.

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

Whether users may explicitly change an existing document's method is an open UX
decision. Any supported change must be deliberate, validated, and recalculate all
affected amounts consistently; implicit changes are not allowed.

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

No AL compilation, publishing, or container-backed tests were performed for this
initial implementation slice. Runtime validation remains to be executed by the
author; source review and propagation checks are not substitutes for that evidence.

## Decisions to close before implementation

| Decision | Required outcome |
| --- | --- |
| Exact BE allocation contract | Characterize grouping, rounding resets, VAT interactions, and ledger transfer |
| Complete legacy ES mapping | Specify behavior for every supported option/Boolean combination |
| Blank combination | Preserve legacy behavior without inventing an implicit invoice-line formula |
| Rounding precision | Preserve current results; treat any harmonization as a separate behavior change |
| Document context | Define fields, API, transfer rules, and open-document upgrade strategy |
| Existing-document edits | Define whether and how an explicit method change is permitted |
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
