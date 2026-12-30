# Non-Deductible VAT Consolidation - Accounting Fixtures

> Work package: WP02 of `PLAN.md`
> Status: WP02 fixture expectations approved on 2026-12-18; eight characterization tests added; AL validation pending
> Baseline: `main`, commit `4e2fd308b7abe5cd7cb65871f08ba6a1c42bc527`
> Updated: 2026-12-18

## 1. Interpretation and approval boundaries

These are independent accounting examples, not values obtained by calling
the implementation under test. Expected amounts in the new AL tests are
literals. Existing random-data tests remain unchanged.

Separate three kinds of expectation:

- **Current**: characterization of an existing route, not a requirement to
  retain that representation or algorithm for new country transactions.
- **Canonical target**: shared behavior approved as a WP02 fixture expectation;
  implementation and rollout remain subject to the linked decisions in
  `REQUIREMENTS.md`.
- **Blocked**: a required business/reporting rule is not established, or
  shared support does not yet exist. Do not invent a passing expectation.

The eight new methods exercise current behavior only. They do not activate
consolidation, relax validation, or implement migration. Numeric fixtures
for future capabilities are not represented as executable passing tests.
Expense Agent is out of scope.

The user approved the WP02 fixtures on 2026-12-18, including the W1 base split
for new BE entries (D01) and W1 non-deductible-first rounding for new NO
entries (D04). Historical entries remain unchanged. Approval covers the
specified expectations and documented blocked cases; it does not supply
missing business rules or close statutory, compatibility and runtime gates.

Unless stated otherwise, amounts use precision 0.01, there are no discounts
or tax components beyond VAT, and non-deductible VAT is an economic cost.
Credit signs are the opposite of invoice signs. Supplier delta is negative
for an invoice payable and positive for a credit. Cost is a total, not a
claim that every configuration posts it to one G/L account.

## 2. Canonical arithmetic and ledger fixtures

### F01-F06 - Basic tax types, percentages and signs

These are approved canonical targets for countries being migrated. They describe
the existing W1 model, not an instruction to rewrite old BE/NO/IT entries.
Full base equals deductible base plus non-deductible base; full VAT equals
deductible VAT plus non-deductible VAT.

| ID | Input: net / full VAT / ND % | Deductible base | ND base | Deductible VAT | ND VAT | Total cost | Supplier delta |
|---|---|---|---|---|---|---|---|
| F01 Normal invoice | 100 / 20 / 50 | 50 | 50 | 10 | 10 | 110 | -120 |
| F02 Normal credit | -100 / -20 / 50 | -50 | -50 | -10 | -10 | -110 | 120 |
| F03 Zero ND | 100 / 20 / 0 | 100 | 0 | 20 | 0 | 100 | -120 |
| F04 Full ND | 100 / 20 / 100 | 0 | 100 | 0 | 20 | 120 | -120 |
| F05 Reverse-charge invoice | 100 / 20 / 50 | 50 | 50 | 10 | 10 | 110 | -100 |
| F06 Full VAT journal | 0 / 20 / 100 | 0 | 0 | 0 | 20 | 20 | Not a supplier transaction |

F05 additionally posts full output VAT liability of -20. Its ledger
identity is `110 + 10 - 20 - 100 = 0`, not a reduced output liability of -10.
F06 has a balancing G/L amount of -20 and must not manufacture a VAT base.
Normal invoices balance cost plus deductible input VAT against supplier.
Repeat F05 with ND 0 and 100: full output liability stays -20; cost/input
VAT are respectively 100/20 and 120/0.

Coverage: existing W1 posting/journal/reversal suites. The new BE test
characterizes the deliberately different historical representation in F10;
it does not assert that F01 is already enabled in BE.
Dependencies: D01, D02, D04, D05 for country parity and cost destinations.

### F07 - Single half-cent split

Use full VAT 0.01 and a 50% share, with no carried remainder.

| Current calculation | Deductible VAT | ND VAT |
|---|---|---|
| W1, ND-first | 0 | 0.01 |
| NO, deductible-first | 0.01 | 0 |
| W1 credit, full VAT -0.01 | 0 | -0.01 |
| NO credit, full VAT -0.01 | -0.01 | 0 |

For a full taxable base of 0.05, W1's independent ND-base rounding gives
ND base 0.03 and deductible base 0.02. Do not infer the raw historical NO
base from those W1 fields: its posting has separate nonzero/boundary logic.

The approved D04 direction uses the W1 result for new NO entries. A shared
implementation cannot preserve both existing rounded VAT results just by
complementing a rate; no deductible-first compatibility option is required.
The new NO helper test checks both signs. A full posting fixture must also
check cost, supplier, liability and currency values; helper coverage alone
does not establish that result.

### F08 - W1 carried remainder

Call the existing shared amount helper twice for full amounts of 0.01,
ND 50%, precision 0.01, starting remainder zero.

| Call | ND result | Remainder after call |
|---|---|---|
| First positive | 0.01 | -0.005 |
| Second positive | 0 | 0 |
| First negative, fresh remainder | -0.01 | 0.005 |
| Second negative | 0 | 0 |

Two positive calls allocate a total of 0.01, not 0.02. Two negative calls
allocate -0.01. The positive and negative sequences are separate tests.
This is a current helper contract, not evidence that every document path
shares the same remainder state. Grouping and partial-invoice fixtures
must establish which amounts are processed together in WP04.

### F09 - IT inverse percentage and remainder

Use the legacy IT helper with **deductible 25%**, hence ND 75%, twice on
full VAT 0.02, precision 0.01, starting remainder zero.

| Call | ND result | Deductible remainder of full VAT | Rounding remainder |
|---|---|---|---|
| First | 0.02 | 0 | -0.005 |
| Second | 0.01 | 0.01 | 0 |

The total ND amount is 0.03 and deductible VAT is 0.01. A deductible-first
calculation would produce a different first result. Using an asymmetric
percentage also catches accidentally treating the legacy parameter as ND%.
The new IT test checks this current helper, not the entire IT posting path.

### F10 - BE historical base and mixed-period normalization

For F01's invoice, preserve these distinct interpretations:

| Value | Current BE legacy | Approved canonical-new target |
|---|---|---|
| Stored VAT Entry.Base | 110 | 50 |
| Stored VAT Entry.Amount | 10 | 10 |
| Local Non Ded. VAT Amount | 10 | Not an authoritative forward source |
| Standard ND base / VAT | Not the legacy split source | 50 / 10 |
| Economic full taxable base / VAT | 100 / 20 | 100 / 20 |
| Total cost / supplier delta | 110 / -120 | 110 / -120 |

The new BE test explicitly selects the legacy route and checks Base=110,
VAT=10, local ND VAT=10, purchase-account cost=110 and supplier=-120.
Changing it to expect Base=50 would erase the characterization distinction.

A period containing one known legacy invoice and one canonical invoice
has normalized full base 200, full VAT 40, deductible VAT 20 and ND VAT 20.
Blindly summing stored Base plus standard ND base gives 210, which is wrong.
Original values must come from proven entry/source interpretation; do not
silently reconstruct missing historical fields from today's setup.

For the old BE statement, including local ND VAT adds 10 to amount and
subtracts 10 from stored base. Preserve that old result. Define each
new-entry statement option separately under D01/D10 rather than assuming
the same arithmetic can read both formats.

### F11 - Mixed rates under one VAT identifier

Two normal purchase lines each have net 100 and full VAT 20. Line A has
an explicit ND override of 0%; line B has ND 50%. They share one identifier.

Expected canonical totals: full base 200, deductible base 150, ND base 50,
full VAT 40, deductible VAT 30, ND VAT 10, cost 210 and supplier=-240.
Preserve the per-line rates through partial invoicing and posted statistics.

Current W1 rejects this combination. Existing BE behavior allows it.
Do not add an unconditional passing W1 posting test before rate-safe grouping
is integrated. WP03 defines override intent; D03/WP04 must still establish
rate-safe grouping. The first partial invoice must not consume the other
rate's remainder.

WP04 first-slice trace and proposed identity are in CONTRACT section 6.12.
Section 6.13 selects an internal side buffer with the public key unchanged.
Section 6.14 implements the internal purchase calculation/redistribution
foundation and twelve focused source cases, not ordinary mixed-rate posting.
AL/runtime acceptance and downstream integration are still pending.
Section 6.15 adds captured-rate table-55 keys, seven focused key/event source
cases, and separate valid 50%/25% buffer aggregation. These do not exercise
ordinary mixed-rate posting or rate-specific posting remainders.
Section 6.16 adds internal paired Purch.-Post/DivideAmount transport and
rate/sign posting remainders, with thirteen source cases. Standalone division
covers prospective zero/50 temporary sources, partial discounted quantities,
signed half-cent and VAT-inclusive net-base rounding, and trailing
zero-amount quantities. Real paired posting still rejects mixed rates; its
checked invoice case uses a single captured rate. Section 6.17 adds explicit
paired invoice capability, all-row shadows, scope guards, reverse-charge
full-output envelopes and exact-identity final invoice-buffer rounding.
Twelve source cases cover F05 rates 0/50/100, signed carry, distinct LCY/source
currency precisions, discounted half-cent bases, sign/overflow identity,
stranded residues, shadow/scope errors, handled envelope replacement and
checked reverse-charge posting.
Here buffer ACY is source document currency, not additional reporting currency.
Section 6.18 adds operation-owned source/rate/sign ND splitting from actual
converted LCY full components, preserving full document conversion and
supplier balancing. Ten source cases cover rate/account/sign and authority
isolation, zero-full components, discounted bases, scope/totals/hook guards
and checked FCY invoice posting. Unsupported country key dimensions/components
and statistics/editing remain gates. Section 6.19 adds internal read-only
purchase statistics entry points and a dedicated rate-group detail page.
Fourteen source cases cover invoice/order modal views, independent original
General/Invoicing/Shipping quantities, mixed-rate totals, source/filter and
copy isolation, missing/edited/mismatched buffers, empty selections and
consecutive documents. Ordinary statistics callers/editors, posted reports
and mixed-rate activation remain gated. These source cases have not been executed.
Section 6.20 adds explicit internal VAT/ND amount and invoice-discount
edit-and-apply operations, with fifteen source cases covering group-local
differences, full-envelope rounding, signed/currency/partial-quantity
conservation and fail-before-write guards. These backend cases have not been
executed.

Section 6.21 adds explicit General-scope live statistics editing and header
discount coordination, with eight focused modal/coordinator source cases.
Distinct group discounts survive header total updates, and all requested
quantity views are refreshed while Invoicing/Shipping stay read-only. Default
read-only entry points and ordinary callers are unchanged. AL/runtime
execution, persisted partial-scope editors and posted report transport
remain pending.
Sections 6.22/6.23 add fifteen further source cases for stored posted
transport, posted/live provenance, persisted partial editing and bounded
scalar API compatibility. Invoicing is now editable in the explicit live
editor; Shipping stays read-only. Report datasets are opt-in, not new printed
layouts. Ordinary mixed-source statistics route to paired detail before
legacy preparation; ordinary scalar mixed-source calculation/editing fails
explicitly. None of these source cases has been executed here.

Concrete partial-edit acceptance: on a quantity-four, invoice-quantity-one
line with full discount 20, invoice discount 5 and 50% ND, changing the
invoice discount to 10 must produce full discount 25, full ND 7.50 and
invoice ND 1.50. Changing it again to 15 produces full discount 30, full ND
7 and invoice ND 1, while the other quantities retain discount 15.
A VAT/ND-only edit under a calculated policy must not add the calculated
invoice discount a second time when the stored partial field initially
contains zero. Full cost/deferral schedules use full-line values, and an
invoice difference stays on an invoicing line even when another line has
the same rate but no invoice quantity.

Posted acceptance must retain stored 100 net / 98 taxable base and signed
49/49 deductible/ND bases without using current rounding/defaults. Changing
feature settings after posting must not rewrite history. A posted pair must
fail live transport even when the document number matches. Exercise report
XML datasets explicitly with group mode and unchanged default layouts.

Complete F11's user-owned acceptance coverage before removing the restriction:

- Automatic and Explicit sources at the same captured rate aggregate without
  changing source intent; captured zero and legacy zero remain separate.
- Partial invoice/credit quantities retain their rate-specific ND base, VAT
  and difference residues; a subsequent posting cannot consume another rate's.
- Positive and negative half-cent cases, including prices including VAT,
  preserve the existing full-tax envelope total. Changing line insertion/rate
  order must not change total full/deductible/ND amounts; document correction
  has a deterministic eligible owner rather than the first rate row.
- Line/invoice discounts, edited VAT and ND differences, and posted/live
  statistics preserve each group's identity and reconcile to document totals.
- LCY/ACY and reverse-charge cases conserve each currency/component separately.
  Final LCY-only residue cannot move to a different rate/account group, and
  full reverse-charge output liability is independent of the input ND share.
- Feature-off/legacy, sales/service and supported prepayment callers retain
  their existing results; nonzero ND prepayments remain blocked.
- Group-aware calculation and redistribution carry the same explicit pair
  through posting and statistics edits. Three order-statistics quantity
  scopes and consecutive documents cannot leak groups/remainders into each
  other; clearing a codeunit or copying a tax envelope cannot lose or recover
  hidden grouping state.
- Old public single-rate APIs retain their supported results and reject mixed
  inputs explicitly. A table-290-only editor cannot overwrite or recalculate
  mixed groups using one scalar rate; updated group detail retains edits.

Use F07/F08 and F12 for rounding/currency inputs rather than inventing a second
rounding convention. These are acceptance requirements, not passing test or
runtime evidence. BE statistics/difference behavior still needs rollout sign-off.

### F12 - Currency conservation without rounding ambiguity

Use F01 in document currency, with exact conversion factors
1 document unit = 1.25 LCY and 1 document unit = 2 ACY.

| Currency | Full base / VAT | Deductible base / VAT | ND base / VAT | Cost | Supplier delta |
|---|---|---|---|---|---|
| Document | 100 / 20 | 50 / 10 | 50 / 10 | 110 | -120 |
| LCY | 125 / 25 | 62.50 / 12.50 | 62.50 / 12.50 | 137.50 | -150 |
| ACY | 200 / 40 | 100 / 20 | 100 / 20 | 220 | -240 |

Test document currency equal to and different from ACY. Do not exchange
the meanings of BE source-currency fields and standard ACY fields by name.
Use F07/F08 separately for rounding-sensitive conversion validation under D04;
the exact factors above deliberately isolate field/currency mapping.

### F13 - Discounts and adjusted VAT base

Normal case: net 100, line discount 10%, then invoice discount 10% of the
remaining 90. Final net is 81, full VAT at 20% is 16.20, ND at 50% is
8.10, deductible VAT is 8.10, deductible/ND bases are 40.50 each,
cost is 89.10 and supplier=-97.20.

Separate VAT-base-adjustment input: final net 100 and final taxable base 98,
VAT 19.60, ND 50%. Canonical deductible/ND bases are 49 each; VAT portions
are 9.80 each, total cost is 109.80 and supplier=-119.60.
Posting tests must establish the applicable VAT-base-discount rules that
produce that input, not treat it as another invoice discount.

Legacy BE's raw stored base for the second input is 107.80, not canonical
49. Both still represent taxable base 98 and the same VAT/cost/supplier.
Boundary rounding and historical payment-discount adjustments remain D04/D07.

### F14 - Cost destinations and deferral

Use F01 with G/L expense, item, fixed-asset and project destinations in
separate cases. Economic cost remains 110; approved setup determines
which ledger receives it.

- With a separate ND account, verify net cost 100 and ND cost 10 separately.
- With the relevant cost-inclusion option enabled, verify acquisition/project
  cost 110 and no additional second posting of ND cost 10.
- With a two-period, equal straight-line deferral of all cost, recognize
  55 per period. If base and ND cost use separate accounts, recognize
  50 and 5 per period respectively; total deferred cost is still 110.

These are approved destination/schedule fixtures, not a decision to turn on
all cost-inclusion options or change existing W1 defaults. Confirm separate
account, item-charge, standard-cost and reverse-charge interactions through
existing suites. Several IT deferral anchors are disabled (section 4).

## 3. Country lifecycle and cutover fixtures

### F15 - ES statutory consumers

Normal invoice: net 1000, VAT 25%=250, ND 30%. Expected standard fields are
deductible base 700, ND base 300, deductible VAT 175 and ND VAT 75.
SII must report full base 1000, full supported VAT 250 and deductible
VAT 175. The new deterministic ES test checks those literal ledger/XML
values. Existing credit/replacement tests remain additional anchors;
the corresponding signed numeric credit fixture is -1000/-250/-175.

For VAT/EC, use net 100, VAT component 21 and EC component 5.20.
Full charge is 26.20 and normal supplier payable is 126.20. The deductible
allocation of each component and SII treatment require D10; this fixture
does not declare that EC follows the same deduction rule as VAT.
Model 340 applicability and full/deductible totals also remain blocked by
D10, rather than being copied from SII's expected result.

### F16 - CZ effective dates and application modes

Use these two disjoint inclusive periods:

| Period | Advance coefficient | Settlement coefficient |
|---|---|---|
| 2026-01-01 through 2026-06-30 | 20 | 30 |
| 2026-07-01 through 2026-12-31 | 40 | 50 |

Lookup on June 30 selects 20/30; July 1 selects 40/50. Dates before
January 1 or after December 31 find no row. The new CZ test uses temporary
records, fixed dates and the existing lookup; it does not change setup.

Current application modes resolve Do Not Allow to 0%, Allow to the dated
advance coefficient, and Do not apply CZL to 100%. A shared resolver needs
explicit expectations for a missing period, overlapping periods, an explicit
override, and deferral/reporting dates under D02/D06. The lookup test does
not imply those contracts or the correction lifecycle are covered.

### F17 - CZ auditable settlement-coefficient correction

Input: full base 1000, full VAT 200, initial ND coefficient 20%, later
settlement coefficient 30%, with original entry/link information retained.

| State | Deductible base / VAT | ND base / VAT | Total cost | Supplier balance |
|---|---|---|---|---|
| Initial | 800 / 160 | 200 / 40 | 1040 | -1200 |
| Aggregate after correction | 700 / 140 | 300 / 60 | 1060 | -1200 |
| Correction delta | -100 / -20 | 100 / 20 | 20 | 0 change |

A rerun without another coefficient change posts nothing. If settlement
coefficient then becomes 25%, post the delta from the last corrected state:
deductible VAT +10, ND VAT -10, cost -10, with unchanged supplier.
Do not post the whole original-to-25% correction again.

Repeat with credits, currencies, backdated/closed-period dates, and advance
inclusion off/on. Only linked auditable deltas are new entries; do not
rewrite original financial entries. The currently local report also updates
advance-document state when advances are included. Shared correction support
and executable lifecycle tests remain D06/D08 work, not covered by F16.

### F18 - Defaults, opposite percentages and unsupported combinations

| Input/state | Characterization or approved target result |
|---|---|
| BE account default 60%, explicit line override 0% | Preserve zero on the line; do not infer missing initialization |
| IT deductible 25%, explicit journal/balancing override | Canonical ND 75% for that source; preserve separate balancing-side intent |
| NO enabled, deductible 40% | Canonical Allow and ND 60% |
| NO enabled, deductible 100% | Canonical Allow and ND 0%, not disabled |
| NO disabled, stale deductible 40% | Canonical Do Not Allow and ND 0%; current helper leaves full VAT 20 unchanged |
| NO enabled, deductible 0% | Canonical Allow and ND 100% |
| ND purchase with prepayment or nonblank unrealized type | Current W1 rejects the nonzero-ND combination; shared support or explicit affected-rollout block |

The new NO disabled-state test checks actual calculation with stale setup.
It is not a migration test. IT's current zero-as-uninitialized fallback
is a characterization concern, not the accepted future override rule.
CZ advances must not be declared equivalent to supported W1 purchase
prepayments merely because both involve an advance.

### F19 - Historical operations, reporting and settlement

Use F10's mixed BE period and F05's reverse-charge liability, then exercise
settlement, payment adjustments, reversal, and copying/correction after
cutover. New corrective entries use the approved shared route with the
original split; old balances and links are unchanged.

For NO reverse charge at net 100/VAT 20, test enabled deductible percentages
0, 50 and 100. Input VAT is respectively 0, 10 and 20; full output liability
is always 20. Legacy 0%-deductible base handling must remain readable:
the legacy base-adjustment guard depends on nonzero VAT amount, unlike a
canonical 100%-ND split. A report reader must not infer the new shape.

Change today's setup percentage after posting. New-entry normalized totals
must not change. Historical reconstruction must use approved original
evidence or explicitly reject an ambiguous case, not silently use today's
percentage. Include NO return generation through XML reporting-code mapping,
IT books/extra reverse-sale links, AT/DACH/Elster, SAF-T and TransactionStorage.
Dependencies: D01, D05, D07, D10, D11.

### F20 - Migration and compatibility state

Characterize no data writes from preflight; reject conflicting local/W1
setup, invalid rates, unsupported combinations and unresolvable source
formats with record-specific diagnostics.

Apply CONTRACT section 3.1 to future WP07 recovery/conversion fixtures.
Without provenance, an Uninitialized zero or a rate matching today's default
remains ambiguous.
Proven final default resolution at an original zero remains Automatic zero
even if today's default is 80%; a proven final zero override is Explicit.
Proof on only one journal side does not classify the other. Insufficient
source links/options or conflicting normalized evidence leave data unchanged
and block the affected conversion/cutover. A reviewed new forward-looking
choice is recorded as such, not presented as recovered historical intent.
A proven not-applicable side with no captured state remains Uninitialized.
These are migration acceptance requirements, not additional recovery
capabilities claimed for WP03's current read-only inventory.

Prepare, convert, reconcile and activate separately. A failure before
activation leaves the company non-active; retry does not convert an inverse
percentage twice or apply ND cost twice. For a two-quantity order with one
quantity already invoiced, preserve that historical posting and convert
only the remaining transaction state. Reconcile one unit of cost 110 and
supplier 120 per invoice under F01's inputs.

Empty/already-converted companies remain unchanged; companies are isolated.
Retain required fields/events/keys through the approved compatibility window
and respect existing CZ upgrade tags/original links. Cutover state must
disable duplicate forward adjustments atomically. These tests require
WP07's implementation and D09/D11; there is no migration engine to execute
in WP02.

## 4. Executable characterization added

All methods below are new `[Test]` methods in existing suites. AL compilation,
analyzers and execution have not been performed; the user validates those
in the established environment. They are not listed in current BCApps
disabled-test entries for their named codeunits.

| Fixture | File | New method |
|---|---|---|
| F08 | `src\Layers\W1\Tests\VAT\NonDeductibleUT.Codeunit.al` | `NonDeductibleHalfCentRemainderIsCarried` |
| F08 | Same W1 suite | `NegativeNonDeductibleHalfCentRemainderIsCarried` |
| F07 | `src\Layers\NO\Tests\Local\ProportionalVATTest.Codeunit.al` | `ProportionalDeductionRoundsDeductibleHalfCentFirst` |
| F18 | Same NO suite | `DisabledProportionalDeductionIgnoresStoredPercentage` |
| F10 | `src\Layers\BE\Tests\Local\NonDeductibleVATTests.Codeunit.al` | `LegacyNonDeductibleVATPreservesGrossStoredBase` |
| F09 | `src\Layers\IT\Tests\Local\ITNonDedVAT.Codeunit.al` | `LegacyInversePercentageCarriesHalfCentRemainder` |
| F15 | `src\Layers\ES\Tests\Local\SIINonDeductibleVATTests.Codeunit.al` | `PurchInvReportsLiteralFullAndDeductibleVATAmounts` |
| F16 | `src\Apps\CZ\CoreLocalizationPack\test\Src\VATFieldsCZL.Codeunit.al` | `NonDeductibleCoefficientLookupUsesInclusivePeriods` |

Do not count every existing source method as an active BCApps gate.
The current disabled-test files contain 19 methods for BE's Non-Deductible
VAT Tests, 17 for IT - Non Ded. VAT, two for Non-Deductible UT, and eight
for VAT Fields CZL. This is not a reason to re-enable them without diagnosis.
Examples include BE's mixed-line normal posting and IT's invoice,
reverse-charge invoice and deferral anchors.

Evidence: `src\DisabledTests\Tests-Local\Tests-Local.DisabledTest.json`,
`src\DisabledTests\Tests-VAT\Tests-VAT.DisabledTest.json`,
and `src\DisabledTests\Core_Localization_Pack_for_Czech_Tests\Core_Localization_Pack_for_Czech_Tests.DisabledTest.json`.
Filtering and scope handling are in
`build\scripts\ParallelTestExecution.psm1:12-51`.
Codeunit IDs alone are insufficient when identifying country tests;
the disabled files reuse IDs with different codeunit names.

## 5. Requirement traceability and remaining gates

Each WP01 requirement has a fixture family below. A mapping means specified
coverage, not a claim that the whole family is executable or rollout-ready.

| Requirements | Fixture families |
|---|---|
| W01, W02 | F01-F09, F18 |
| W03 | F08, F11 |
| W04 | F18, F20 |
| W05 | F12-F14 |
| W06 | F20 |
| BE01, BE02 | F11, F18 |
| BE03, BE04, BE05 | F10, F19, F20 |
| BE06, BE07 | F11, F13, F14 |
| BE08, BE09 | F05, F18-F20 |
| NO01, NO02, NO03 | F07, F12, F18-F20 |
| NO04 | F14 |
| NO05, NO06, NO07 | F05, F19 |
| IT01, IT02, IT03 | F09, F12, F18, F20 |
| IT04, IT05, IT06 | F05, F19 |
| IT07, IT08, IT09 | F14, F18-F20 |
| ES01, ES02, ES03, ES04 | F12, F15, F19 |
| CZ01, CZ02, CZ03 | F16, F18 |
| CZ04, CZ05, CZ06, CZ07 | F17-F20 |
| CZ08 | F14, F16-F18 |
| X02, X03, X04 | F19, F20 |
| M01, M02 | F18-F20 |

WP02 fixture expectations are approved. AL validation remains pending, so
this is not a claim of completed runtime verification. Before dependent
behavior changes, validate the new methods and implement any missing focused
characterization needed for the chosen route. In particular:

- D01's W1 base split is approved for new BE entries without changing F10's
  historical oracle; statement/API compatibility still needs sign-off.
- D04's W1 rounding is approved for new NO entries without changing F07's
  legacy oracle; signed/currency/remainder and posting validation remain.
- D05/D06 establish IT book/reverse-entry and CZ correction expectations.
- D08/D10 explicitly block unsupported prepayment/unrealized and unresolved
  reporting combinations rather than fabricating compatible outcomes.

No production VAT implementation, migration, key/schema changes, feature
activation, or Expense Agent changes are included in this work package.
