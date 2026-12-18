# Non-Deductible VAT - Canonical Rate Contract

> Work package: WP03 of `PLAN.md`
> Design direction approved: 2026-12-18
> Implementation: fixed-rate foundation; transaction integration and upgrades pending
> Parent baseline: WP01/WP02, commit `cef7d1c2bd`

## 1. Scope and delivery boundary

Use the existing W1 Non-Deductible VAT facade and implementation. Do not
introduce a country rate resolver, a second VAT calculation engine, or a
second independently editable deductible percentage.

The first implementation slice provides the fixed-rate resolver, explicit
rate-state operations, optional G/L-account default fields, and focused
tests. It is additive: existing transaction triggers and posting callers
continue using their existing APIs. No account default is automatically
applied by deployment, and no existing transaction is reclassified.

This boundary is deliberate. Persisting and activating the new state on
purchase/journal lines requires the open-record upgrade and copy/generated-
journal rules below. The foundation must not interpret an old zero as
uninitialized merely because a new state field would default to zero.

WP02's CI baseline stays on its existing branch. No build, publishing,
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

Explicit includes user/API overrides and authoritative values passed from
source documents into posting journals. It does not mean only manual UI
entry. The same rules apply independently to the journal account and
balancing side; swapping sides must swap their states with their rates.

Reset-to-default is an explicit operation: replace the rate with the current
default and change its state to Automatic. Do not infer reset intent from
assigning zero or assigning a value equal to today's setup.

The foundation exposes the state as a typed enum passed with the percentage.
Persistent transaction state, UI controls and propagation through copy/posting
buffers are not implemented by this slice.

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

Existing facade signatures/events retain their behavior. The new fixed-rate
operations do not invoke legacy country replacement events. They are not yet
wired into ordinary transaction creation or posting, so this is not a claim
that country subscribers can already be retired.

## 6. Transaction integration to implement next

Current journal amount/VAT validation calls
`ValidateNonDedVATPctInGenJnlLine`, which validates the percentage from setup
again. Purchase VAT-product-group validation calls `SetNonDeductiblePct`.
Do not treat both operations as unconditional default initialization.

Before switching those callers:

- Add persistent state separately to purchase lines and both journal sides.
- Route direct percentage validation through explicit assignment, including
  zero; internal default application must leave Automatic state.
- Recalculate quantity, amount and currency changes using the captured rate.
- Refresh Automatic rates on relevant account/posting-group changes; retain
  and validate Explicit rates. Define reporting-date refresh with dated mode.
- Transfer authoritative rates and state through invoice buffers, generated
  journals and journal-side exchange without rerunning current defaults.
- Preserve original splits for historical correction/reversal. Define
  ordinary new-document copying separately from historical correction.
- Classify existing open W1 records as well as BE/NO/IT/CZ records before
  activation. Use proven source/initialization evidence; do not infer intent
  from zero or equality with today's setup. Ambiguous cases need diagnostics.

Keep the current mixed-rate restriction until WP04 establishes safe grouping.
Do not bypass it just to make a new account default pass document validation.
Existing unsupported prepayment/unrealized combinations remain blocked.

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

WP03 is not complete until transaction integration, safe upgrade behavior,
focused integration coverage, propagation and user-owned AL validation are
complete. This foundation alone is not permission to activate a country.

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
AL compilation, analyzers and execution remain user-owned and have not run
for this implementation slice. Keep all WP03 edits uncommitted and unpushed
on the existing PR branch while the WP02 baseline is being validated.
