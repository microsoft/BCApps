# Non-Deductible VAT Consolidation - Requirements and Disposition

> Work package: WP01 of `PLAN.md`
> Status: Repository inventory complete; dispositions proposed, accounting and compatibility approvals open
> Reviewed baseline: `main`, commit `4e2fd308b7abe5cd7cb65871f08ba6a1c42bc527`
> Reviewed: 2026-12-18

## 1. Purpose and evidence limits

Classify the identified BE, NO, IT, ES, and CZ differences before deciding
which code to preserve. The agreed target is one W1 rate, split, and posting
implementation for new transactions, not one country app per legacy engine.

The tables distinguish observed source behavior from proposed requirements.
Existing code and tests establish behavior, not legal necessity. No statutory
interpretation, changed accounting result, field retirement, or production
cutover is approved by this inventory.

Evidence IDs refer to repository paths and baseline line ranges in section 8.
Ownership means a reviewing role, not an assignment to a named person.
Consumer lists identify the affected flows, not a claim that every reference
has already been changed. Customer extensions and external API clients are
not available in this repository; their compatibility review remains D11.
The branch was two commits behind its existing `origin/main` tracking ref;
this is an inventory of the stated checkout, not a claim about a newer head.

Expense Agent already calls W1 and is excluded from consolidation-specific
design, changes, and approval gates.

No AL source changes or runtime validation are part of WP01.

WP02's independent numeric examples, initial characterization methods, and
disabled-test limitations are tracked in [FIXTURES.md](FIXTURES.md).

## 2. Disposition rules

| Code | Disposition | Target and retention rule |
|---|---|---|
| W1 | Reusable business capability | Implement or reuse in shared setup, calculation, posting, or costing; no mandatory country algorithm |
| MIG | Migration-only mapping | Convert setup/open transactions at the company boundary; do not retain two independently editable percentages |
| HIST | Historical/API compatibility | Read original representations and retain required schema/wrappers for the approved window; do not reactivate old calculation for new corrections |
| STAT | Country reporting/integration | Keep justified local document, book, declaration, or submission semantics, consuming shared amounts |
| RET | Redundant forward implementation | Disable on the canonical route, then obsolete/remove after compatibility gates; not permission to delete historical data |

A row can have several dispositions: a business outcome can move to W1 while
its old fields remain HIST and its old forward calculation becomes RET.
All row dispositions are proposals. A referenced D-number is an unresolved
approval or contract dependency, detailed in section 6.

## 3. Requirements matrix

### 3.1 W1 baseline and shared contract

Review owners: shared VAT/accounting and platform compatibility maintainers.

| ID | Observed behavior and required business result | Proposed disposition / target | Affected consumers | Evidence | Approval dependencies |
|---|---|---|---|---|---|
| W01 | W1 selects a non-deductible share from VAT setup for eligible purchase tax types and Allow state. Keep one authoritative rate on each transaction, with current W1 defaults unchanged. | W1: existing facade/implementation and shared resolver | Purchase lines, direct/generated journals, setup validation | S01 | D02 |
| W02 | W1 computes non-deductible VAT/base, then subtracts them from full amounts. Preserve signed full = deductible + non-deductible identities independently in each currency; Full VAT must not gain an artificial base. | W1: canonical split contract and posting parameters | VAT entries, G/L posting, document totals, exports | S02, S03 | D01, D04 |
| W03 | W1 rejects different non-deductible rates for one VAT identifier; VAT Amount Line's key omits the rate. Support required mixed rates without collapsing splits or redistributing one rate's rounding to another. | W1: aggregation/remainder design before relaxing validation | VAT Amount Line `Get` callers, posting buffers, partial invoices, statistics | S04 | D03, D11 |
| W04 | W1 explicitly rejects non-deductible purchase prepayments and nonblank unrealized-VAT setup. Detect affected companies; do not describe activation as parity where a required legacy scenario remains unsupported. | W1 if scope approved; otherwise explicit rollout blocker | Prepayment posting, unrealized realization, migration preflight | S05 | D08 |
| W05 | Shared setup has separate item, fixed-asset, and project costing controls. Preserve approved cost destinations and supplier balances, without adding the same VAT in both local and shared layers. | W1: shared posting/costing and deferrals | Items/charges, FA, projects, G/L, discount adjustments | S06, S12, S19, S28 | D02, D05 |
| W06 | User-facing W1 activation is one-way and currently read-only in BE/NO/IT. Enable the canonical route only after country conversion and reconciliation are complete. | W1 + MIG: gated cutover contract | Setup pages, upgrades, country engine selection | S06, S17 | D07, D09 |

### 3.2 Belgium

Review owners: BE accounting/localization and shared VAT maintainers;
upgrade and compatibility maintainers for field retirement.

| ID | Observed behavior and required business result | Proposed disposition / target | Affected consumers | Evidence | Approval dependencies |
|---|---|---|---|---|---|
| BE01 | G/L account field 11300 supplies the default; purchase-line field 11305 can override it, including a legitimate zero. Preserve the effective line rate, not just VAT Posting Setup. | W1: generic account default/override contract; MIG: local fields; RET: local resolver | Account card, purchase lines, programmatic creation | S07 | D02 |
| BE02 | Existing purchase tests post different line percentages under a shared VAT setup. Preserve this document capability, not a country-only VAT buffer. | W1: rate-safe calculation/grouping; RET: duplicate grouping logic | VAT amount lines, discounts, partial posting, totals | S04, S08 | D03, D04 |
| BE03 | Legacy normal-purchase VAT Entry.Base includes original base plus non-deductible VAT, unlike W1's deductible base. The user approved W1 for new entries; old entries must remain interpretable. | W1 for new entries; HIST for old base semantics; RET local base mutation; reporting/API sign-off remains open | VAT entries, reports, settlement, integrations reading Base | S09 | D01, D07, D11 |
| BE04 | Local invoice buffers and journals carry separate local non-deductible amounts; posting already selects W1 versus legacy initialization. Only the canonical split may drive new posting. | W1: standard buffers/fields; MIG: open values; HIST: schema; RET: local forward adjustments | Purch.-Post Invoice, invoice buffers, journals, posted journals | S09, S10 | D07, D09, D11 |
| BE05 | Statement option `Incl. Non Deductible VAT` adds local VAT to amount, but subtracts it from legacy stored Base for base presentation. Preserve the intended report totals through representation-aware reads. | STAT + HIST: statement mapping; not a second split engine | VAT statements, LCY/ACY columns, mixed-period reports | S11 | D01, D07, D10 |
| BE06 | Document totals and pre-/post-posting statistics recompute/accumulate local non-deductible VAT. Statistics disable VAT differences when their local non-deductible total is nonzero; an existing test requires non-editability. Preserve totals and explicitly decide this restriction. | W1: totals and VAT-difference policy; HIST: posted statistics; RET: duplicate formulas | Document Totals, purchase statistics, posted invoice/credit statistics | S13, S14 | D02, D03, D10 |
| BE07 | Project transfer adds legacy VAT to unit cost alongside shared costing hooks. Deferral and VAT-base-discount scenarios also have local tests. Preserve approved cost/discount results and prevent simultaneous legacy/shared additions. | W1: costing/deferral allocation; RET: local additions on canonical route | Job Transfer Line, project entries, purchase deferrals, discounts | S12, S15 | D02, D04 |
| BE08 | Reverse-charge settlement adds both standard and local VAT fields to output liability. Retain full liability for old and new representations without double counting. | W1: shared liability; HIST + STAT: legacy settlement reader | Calc. and Post VAT Settlement, ACY settlement | S16 | D01, D07 |
| BE09 | W1 activation is read-only in BE. Tests named WithUnrealVAT toggle General Ledger Setup.Unrealized VAT; that does not prove support for a nonblank VAT Posting Setup.Unrealized VAT Type. | MIG: gated activation; W1 gap assessment, not assumed compatibility | VAT Setup table/page, unsupported-combination preflight | S17, S18, S05 | D08, D09 |

### 3.3 Norway

Review owners: NO accounting/localization, shared VAT, and electronic VAT
submission maintainers.

| ID | Observed behavior and required business result | Proposed disposition / target | Affected consumers | Evidence | Approval dependencies |
|---|---|---|---|---|---|
| NO01 | Setup fields 10604/10605 mean calculation enabled and deductible percentage. Enabled maps to Allow plus `100 - old %`; disabled maps to Do Not Allow and zero, ignoring stale local percentages. Enabled at 100% deduction is not the same setup state as disabled. | MIG: setup conversion; W1: canonical rate; RET: opposite editable source | VAT Posting Setup, cards/lists, existing open transactions | S20, S21 | D02, D09 |
| NO02 | Norwegian VAT Tools rounds the deductible amount first. At VAT 0.01 and 50%, complementing the rate changes which share receives the cent under W1. The user approved W1 non-deductible-first rounding for new NO entries. | W1: existing rounding contract; HIST: old amounts unchanged; RET local split without a deductible-first compatibility policy | G/L/VAT posting, FCY/ACY, credits, line remainders | S21, S02 | D04 |
| NO03 | Local posting adjusts G/L amounts, VAT amounts and VAT base, with boundary handling. Replace those forward adjustments rather than running them after W1. | W1: canonical posting; HIST: old representation reader; RET local posting formulas | Gen. Jnl.-Post Line, reverse charge, journals without vendor ledger entries | S22, S25 | D04, D07 |
| NO04 | Purchase and journal deferrals apply proportional-deduction calculations. Preserve the approved deferred cost and VAT once, including ACY. | W1: shared deferrals/costing; RET local proportional formulas | Purchase Line, Gen. Journal Line, deferral schedules | S19, S25 | D02, D04 |
| NO05 | Statements reconstruct full/non-deductible values using setup, and VAT return generation fills separate non-deductible columns. New-entry reporting must use stored splits; old entries need explicitly justified reconstruction. | W1 + HIST: normalized read contract; STAT: report presentation; RET setup inference for new entries | VAT Statement, VAT Report Request Page, reports after setup changes | S23 | D07, D10 |
| NO06 | Settlement has explicit 0% and 100% deduction branches and uses Base Before Pmt. Disc. for other cases. Preserve liability and settlement, not a current-rate inference for new entries. | W1: shared settlement inputs; HIST: original NO interpretation; RET legacy forward logic | VAT settlement, two setups, ACY, no-vendor-ledger scenarios | S24, S25 | D04, D07 |
| NO07 | Electronic submission chooses deductible-only or recombined full amounts according to reporting code. Preserve this XML contract; it does not require a separate calculation engine. W1 activation is currently read-only in NO. | STAT: existing NO submission; MIG: gated activation | ElectronicVATSubmission, VAT return generation, VAT Setup | S17, S26 | D07, D09, D10 |

### 3.4 Italy

Review owners: IT accounting/VAT-book/e-document and shared VAT maintainers;
compatibility maintainers for sales/service and public field consumers.

| ID | Observed behavior and required business result | Proposed disposition / target | Affected consumers | Evidence | Approval dependencies |
|---|---|---|---|---|---|
| IT01 | Setup deductible percentage defaults to 100 and has a local nondeductible account. The common VAT Posting Parameters already maps the inverse percentage/account when W1 is off. Reuse that shared contract rather than inventing an IT engine. | MIG: `100 - Deductible %` and account; W1: standard parameters; RET: dual editable setup | VAT Posting Setup, VAT Posting Parameters, G/L creation | S27 | D02, D09 |
| IT02 | Local journal/VAT-line calculations store Nondeductible Base/Amount and ACY values alongside standard fields. The local helper uses the inverse percentage with remainder rounding; opposite naming is not proof of deductible-first rounding. | W1: one split and rounding contract; HIST: legacy fields; RET local calculations | Gen. Jnl.-Post Line, VAT Amount Line, VAT Entry, currencies | S28, S29 | D04, D07 |
| IT03 | Programmatic journal posting replaces a local deductible value of zero with setup. This conflates absent and explicit zero. New creation, account defaults, line overrides and balancing-account rates need an explicit initialization contract. | W1: rate initialization/precedence; MIG + HIST: local journal fields; RET sentinel-based fallback on canonical route | Direct journals, allocations, posted journals | S30, S31 | D02, D11 |
| IT04 | Reverse-charge purchase posting creates an additional Sale VAT entry with full base/VAT, reverse-sales marker, numbering and book integration. Preserve justified accounting/book outcomes without calculating the input split a second time. | W1: split/liability; STAT: justified IT entry/book integration; HIST old fields | Reverse-charge entries, VAT books, numbering, reporting | S32 | D05 |
| IT05 | VAT-book FlowFields filter/group by local deductible percentage and read local amounts; register/Fattura readers depend on that grouping. Remap new entries while preserving old books and required presentation groups. | STAT + HIST: book/report grouping and normalization; RET duplicate amount source | VAT Book Entry, VAT Register Print/Grouped, Fattura helper | S33, S34 | D03, D05, D07, D11 |
| IT06 | VAT Statement chooses local or standard non-deductible fields using the current company feature flag. That choice cannot by itself support mixed historical/new periods. | STAT + HIST: entry-aware reads instead of company-wide reinterpretation | VAT Statement, annual VAT reporting, ACY | S35 | D05, D07 |
| IT07 | Prepayment buffers/posting carry deductible metadata into journals and posted purchase lines; sales, archives and service extensions also persist it. Service VAT-line creation already switches local versus inverse standard percentage. Do not delete these dependencies as purchase-only legacy. | W1: shared transaction contract; MIG + HIST: metadata; STAT where justified; RET duplicate rate translation | Purchase/sales prepayments, sales/service documents, posted/archive lines | S36, S37 | D02, D05, D08, D11 |
| IT08 | Existing IT tests assert project costing, FA accounts, reverse-charge accounts, and deferral behavior with/without a separate nondeductible account. Preserve the approved destinations, signs and amounts. | W1: costing, account selection and deferrals; RET duplicate additions | Projects, FA, G/L, item costs, deferrals | S38, S28 | D02, D04, D05 |
| IT09 | W1 activation is read-only. Legacy and standard fields coexist; a setup conversion alone does not establish that open transactions, books and historical operations are compatible. | MIG: preflight/open-data conversion; HIST: original amounts and APIs; RET legacy forward route after gates | VAT Setup, posted documents, journals, reversals, books | S17, S29, S31, S36 | D07, D08, D09, D11 |

### 3.5 Spain

Review owners: ES SII/VAT reporting and shared VAT maintainers.

| ID | Observed behavior and required business result | Proposed disposition / target | Affected consumers | Evidence | Approval dependencies |
|---|---|---|---|---|---|
| ES01 | SII already reads standard non-deductible fields: full base includes deductible, unrealized and non-deductible base; deductible VAT is retained before adding non-deductible VAT for full VAT. Preserve these XML values for invoices and corrections. | W1: retain calculation; STAT: SII mapping, not a new ES engine | SII XML, invoices, credit/replacement corrections | S39 | D03, D10 |
| ES02 | VAT+EC, VAT and equivalence-charge rates are separate local concepts; reverse-charge purchase calculation uses VAT+EC. Preserve tax-component identities and allocation rather than interpreting every ES VAT customization as non-deductible legacy. | W1: split contract covering approved tax components; STAT: local VAT/EC integration | VAT Posting Setup, reverse charge, SII/books, cash-regime interactions | S40 | D04, D08, D10 |
| ES03 | Purchase books and telematic VAT declarations expose standard split fields; model 349 reconstructs full base. Preserve each consumer's full/deductible/non-deductible interpretation, including ACY. | STAT: existing standard-field consumers; W1: normalized contract | Purchase Invoice Book, Telematic VAT Declaration, Make 349 Declaration | S41 | D03, D10 |
| ES04 | Model 340 retains a product-posting-group selection for non-deductible VAT. Its VAT-buffer helpers accumulate Base/Amount and unrealized values without the standard non-deductible additions used by SII. Applicability and expected output need owner confirmation; this is not proof of a posting-engine requirement or a diagnosed report defect. | STAT pending report-scope approval; HIST if historical-only; RET only if retirement approved | Make 340 Declaration, report selection/configuration, totals | S42 | D10 |

### 3.6 Czechia

Review owners: CZ tax/core localization, advance-payment and cash-desk
maintainers, shared VAT/accounting, and upgrade maintainers.

| ID | Observed behavior and required business result | Proposed disposition / target | Affected consumers | Evidence | Approval dependencies |
|---|---|---|---|---|---|
| CZ01 | CZ requires W1 plus the CZ enable flag. Facade subscribers replace rate selection using purchase/journal VAT Reporting Date. Provide the required dated-rate behavior without a mandatory country resolver. | W1: dated shared resolver; MIG: activation/configuration; RET CZ replacement subscriber after parity | Purchase/journal lines, revalidation, shared facade events | S47, S48 | D02, D06, D09 |
| CZ02 | Effective intervals have advance and settlement coefficients, precision 0.1, range 0..100; lookup selects the last matching From Date. Define date, overlap/missing-period, precision and override policy explicitly. | W1: dated coefficient capability; MIG: local intervals | Rate selection, deferrals, corrections, setup pages | S49, S48 | D02, D06 |
| CZ03 | Allow enum values map to zero, dated coefficient, or 100% for `Do not apply CZL`. CZ validation disallows a nonzero fixed setup percentage when enabled; activation maps existing percentages into these states and clears the fixed percentage. Preserve the meanings, not the label or a naive fixed-rate copy. | W1: generic rate/application mode; MIG: semantic mapping; HIST API/enum compatibility | VAT Posting Setup, enum extension, activation, imported setup | S48, S50 | D02, D06, D09, D11 |
| CZ04 | Correction report compares the last linked percentage with settlement coefficient, computes deltas against original VAT, posts G/L and inserts linked VAT entries. This is calculation/posting, not merely report presentation. | W1: auditable coefficient correction lifecycle; HIST: original links; RET local delta/posting algorithm | VAT Coeff. Correction, original/last entry links, closed periods, repeat corrections | S51, S52 | D06, D07 |
| CZ05 | VAT entries persist original LCY/ACY amounts and an original-entry link. Install/upgrade code already populates originals and sets CZ activation using upgrade tags. Consolidation must preserve and interoperate with those migrations. | MIG + HIST: original split/link migration and idempotent upgrades | VAT Entry CZL, Install/Upgrade Application, correction history | S53, S54 | D06, D07, D09 |
| CZ06 | Advance payments have an extra Use For Advances gate, a separate local split helper, and a two-leg non-deductible posting flow; reverse-charge manual VAT uses that helper. Replace non-deductible algorithms with shared capabilities while retaining the advance-document integration. | W1: shared split/posting support; MIG: configuration; STAT: document orchestration only; RET local split/posting algorithm | Non-Deductible VAT CZZ, Purch. Adv. Letter Post, advance buffers | S55, S56 | D06, D08 |
| CZ07 | Advance-payment report extension optionally includes advances in coefficient correction and updates advance-entry percentages afterward. Generalize the correction result; keep only document-state integration local. | W1: correction contract; STAT + HIST: advance ledger integration | VAT Coeff. Correction CZZ, purchase advance entries | S57 | D06, D07, D08 |
| CZ08 | Cash-desk lines already initialize a journal and call W1 to validate/calculate, then copy standard split fields into posting. Preserve the shared route; no cash-desk-specific split engine is needed. Deferrals still select dated rates through local subscribers. | W1: shared split and dated deferral rate; STAT: cash-document integration; RET local rate replacement after parity | Cash Document Line/Post CZP, deferral posting buffers | S58, S59 | D02, D06 |

### 3.7 Other consumers and migration

Review owners: shared VAT, affected application/report maintainers, and
upgrade/platform compatibility maintainers.

| ID | Observed behavior and required business result | Proposed disposition / target | Affected consumers | Evidence | Approval dependencies |
|---|---|---|---|---|---|
| X02 | SAF-T exports standard non-deductible/deductible amounts; TransactionStorage explicitly exports standard rate/base/amount/difference fields. Preserve these data contracts; local fields alone are insufficient for new entries. | W1: canonical persistence; STAT + HIST: export interpretation | SAF-T Deductibles, TransactionStorage export | S45 | D07, D10, D11 |
| X03 | AT statements, DACH Germany statements and DE Elster consume standard full/non-deductible amounts and bases. Preserve existing behavior during shared key/rate changes. | STAT: existing consumers; W1: backward-compatible standard contract | VAT Statement AT, VAT Statement Germany, Sales VAT Advance Notification | S46 | D03, D10, D11 |
| X04 | CZ is the repository subscriber found for the shared Non-Deductible VAT facade's rate events. Other country code also intercepts transaction/posting events or edits layer objects directly; facade-subscriber removal alone is not consolidation. | RET: replacing subscribers/direct formulas on new route; STAT/HIST only for justified remaining references | CZ handler, IT service subscriber, BE/NO/IT layer copies | S48, S37, S09, S22, S28 | D02, D06, D11 |
| M01 | Legacy and W1 field families coexist, with distinct IDs and possible prepopulated values. Preserve open-line overrides and partial posting history; reject conflicts rather than overwrite or infer zero as absence. | MIG: company-scoped, repeat-safe conversion; HIST: original posted data | Setup, accounts, open orders/journals, prepayments, deferrals, already-used W1 fields | S07, S10, S20, S29, S31, S36 | D02, D07, D09 |
| M02 | No new company cutover/consolidation migration is implemented by this inventory. Existing CZ tags and read-only BE/NO/IT activation are not evidence that conversion can be skipped. Define release paths, recovery and atomic retirement of duplicate adjustments. | MIG: explicit prepare/convert/reconcile/activate phases; HIST: supported schema/API window | Upgrade entry points, posting exclusion, retries, country activation | S17, S54, S06 | D07, D09, D11 |

## 4. Field and data mapping boundaries

These are semantic mappings, not instructions to rewrite posted ledger
entries. Exact conversion code, all dependent field IDs, validation ordering,
and release-specific obsoletion changes belong to WP03/WP07.

| Source family | Proposed canonical mapping | Required protection |
|---|---|---|
| BE G/L Account 11300 and purchase line 11305 | Shared account default and standard line non-deductible percentage | Preserve explicit overrides, including zero; do not replace all lines with setup rate |
| BE invoice buffers 11303/11304; journal/VAT entry 11311/11312 | Standard non-deductible amounts in the appropriate currency for new entries | Currency meaning is not interchangeable by caption; retain original posted values and legacy-base reader |
| NO setup 10604/10605 | Enabled: Allow and inverse percentage; disabled: Do Not Allow and zero | Validate range; distinguish disabled from enabled/full deduction; reconcile rounding before activation |
| IT setup 12103/12104 | Inverse percentage and standard non-deductible purchase account | Reconcile existing standard setup rather than overwrite; account destination needs approval |
| IT purchase line 12101/12102, journal 12102/12103, allocations and buffers | Canonical transaction/balancing rate; explicit prepayment contract where supported | Preserve manual and balancing-side rates; never infer initialization from zero |
| IT VAT entry 12101/12102/12104/12109/12110 | Standard rate/base/amount and ACY values for new entries; historic normalization for old entries | VAT-book FlowFields/grouping, annual reports, archives and external clients must remain usable |
| IT sales/service and posted/archive deductible fields | Shared metadata where required; compatibility views/wrappers where not an active rate source | Presence on a sales/service object does not establish a new purchase-deduction requirement |
| ES standard split fields and VAT/EC metadata | Keep standard split; retain separate required VAT/EC/report semantics | Do not merge tax components or assume model 340 has SII's reporting basis |
| CZ dated setup and Allow enum extension | Shared effective-dated rate/application mode and settlement coefficient | Preserve precision/date semantics; confirm handling of missing/overlapping periods and zero/100% modes |
| CZ original VAT fields/links and advance/cash-document split fields | Shared correction/original-split contract and existing document integrations | Preserve links and prior upgrade effects; no historical ledger rewrite merely to unify representation |

Field evidence: S07, S10, S20, S27, S29, S31, S36, S37, S40, S49,
S50, S53, S55, S58.

## 5. Existing regression anchors and WP02 gaps

These are identified source suites/methods, not executed results or proof
that a country scenario is fully covered. Confirm runner discovery and
disabled-test configuration before relying on them as a gate.

| Area | Existing anchor | Required independent expectations / uncovered decision |
|---|---|---|
| W1 | `src\Layers\W1\Tests\VAT\NonDeductibleUT.Codeunit.al`, `NonDeductiblePurchPosting.Codeunit.al`, `NonDeductibleVATJournal.Codeunit.al`, currency/payment-discount/statistics/report suites | Preserve default W1; add approved mixed-rate/remainder and explicit-zero/generated-journal cases |
| BE | `NonDeductibleVATTests`: mixed-rate cases at 293-399; statistics 993-1214; settlement/statement 1422-1850; discounts/deferrals 1872-1925 and 2349 onward (S08, S14, S15) | Separate old Base=original+ND-VAT assertions from canonical-new Base assertions; no assumed statutory requirement |
| NO | `ProportionalVATTest`: purchase/journal ACY, credits, deferrals, reverse charge; settlement 0%, 100%, two setups, no vendor ledger entry (S25) | Half-cent and negative rounding, changed setup after posting, mixed old/new settlement |
| NO reports/XML | `VATToolsTest` methods at 672-1089; `ElecVATSubmissionXMLTests` non-deductible code cases at 186-515 (S26) | Reconcile full/deductible and ND columns from posting through report generation into XML, not isolated synthetic report lines only |
| IT | `ITNonDedVAT`, `NonDedVATPostBasicIT`, `NonDedVATMiscIT`, `NonDedVATCurrencyIT`, `ITNonDedVATAnnualVAT` (S38) | VAT-book/reverse-sale linkage, explicit-zero versus uninitialized journals, sales/service propagation, legacy/new annual reports; prepayment/unrealized parity remains unproven |
| ES | `SIINonDeductibleVATTests` invoices/credit/replacement cases (S39) | Add only missing VAT/EC/grouping/currency coverage; establish model 340 applicability and full reporting basis independently |
| CZ | At the WP01 baseline, no dedicated matching methods were identified in the Core/AdvancePayments/CashDesk app test trees. WP02 adds a temporary-record coefficient lookup test; CZ layer `NonDeductiblePurchPosting` remains ordinary shared purchase coverage. | Correction-lifecycle gap remains: overlaps/missing-date policy, repeat deltas, original links/ACY, advance inclusion, cash-desk and deferral integration |
| Exports and other countries | SAF-T, TransactionStorage, AT/DACH/Elster consumers (S45, S46) | Reconcile actual exported fields/totals and compatibility after grouping/representation changes |
| Migration/history | Existing CZ install/upgrade handlers (S54), not a new consolidation migration suite | Empty/already-populated/conflicting companies, interrupted retry, open/partly posted documents, historical reversals and mixed-period settlement |

## 6. Decisions and approval register

The user approved two WP02 design choices: W1's base split for new BE entries
(D01) and W1 non-deductible-first rounding for new NO entries (D04).
Historical entries remain unchanged. This is not blanket accounting,
statutory or external compatibility sign-off. Other contracts and the
remaining D01/D04 review/validation gates below remain open.

The subsequent WP03 fixed-rate design was approved in
[CONTRACT.md](CONTRACT.md): explicit overrides, optional account defaults,
three-state rate handling and deliberate refresh/reset. Subsequent opt-in
transaction integration is implemented, and CONTRACT sections 3.1/6.11
define the initialization evidence policy and bounded WP03 acceptance.
User-owned AL/runtime acceptance remains required. Country evidence mappings,
actual conversion and BE VAT-difference policy are separate outstanding
gates, not implicitly delivered by the fixed-rate foundation.

| ID | Decision and direction/status | Required approving roles | Blocks |
|---|---|---|---|
| D01 | Design approved: W1 persisted base split for new BE entries; historical bases untouched. Exact statement presentation and external API compatibility approval remain open. | BE accounting/localization, shared VAT, compatibility | BE posting/reporting sign-off |
| D02 | Fixed-rate/state and initialization evidence policy defined in CONTRACT.md sections 3.1/6.11. Opt-in purchase and independent journal-side integration is implemented pending user validation; no legacy intent is inferred from zero/default equality. WP07 must implement evidence recovery/mappings and conversion. BE VAT-difference/statistics policy remains open for grouping and BE rollout sign-off. | Shared VAT/accounting, BE/NO/IT/CZ maintainers | WP03 validation; WP04/BE rollout policy and WP07 migration mappings |
| D03 | Mixed-rate identity and aggregation: choose rate-safe grouping/remainders without an unapproved public key change. | Shared VAT, posting and platform compatibility | BE mixed rates and shared aggregation |
| D04 | Design approved: existing W1 non-deductible-first rounding for new NO entries; no deductible-first compatibility policy. Signed/currency/remainder and full-posting validation remain open. | Shared accounting, NO/IT/ES maintainers | NO cutover and shared rounding validation |
| D05 | IT required VAT-book grouping, extra reverse-sale entries, numbering, account destinations and service/sales metadata. Confirm required results independently of local field storage. | IT accounting/VAT books/e-document, shared posting | IT fixtures, remapping and rollout |
| D06 | Shared dated-rate/correction lifecycle: effective date, precision, modes, missing/overlapping periods, override policy, repeat corrections and original links. Do not approve only ordinary invoice parity and declare CZ done. | CZ accounting/core/advances/cash desk, shared VAT | CZ capability design and rollout |
| D07 | Entry-format identification and company cutover state: prove existing metadata sufficient or add an explicit discriminator for legacy/new entries. Do not infer representation solely from posting date or zero-valued fields. | Shared VAT, upgrade/history maintainers, country owners | Historical readers, mixed periods, activation |
| D08 | Required unsupported combinations: establish actual prepayment/unrealized use, including IT metadata and CZ advances. Approve shared scope expansion or explicitly defer affected rollout; do not silently drop capability. | Country accounting owners, shared posting/product owners | Affected country rollout |
| D09 | Release, supported upgrades, prepopulated W1 conflicts, CZ tag interoperability, conversion/recovery and schema-retention window. No dates/releases are invented here. | Upgrade/release, platform compatibility, country maintainers | Production conversion and retirement |
| D10 | Consumer reporting bases and statutory applicability: confirm ES model 340, VAT/EC and SII/books; BE/NO report options; shared exports. Retain only justified local integration, not duplicate split computation. | Affected reporting/tax/export owners and accounting | WP06/WP11; all country activations |
| D11 | Public API/schema dependencies outside the repository: field IDs, buffer keys, event signatures, direct consumers of local Base/amount fields. Approve compatibility/obsoletion plan before removal. | Platform/app compatibility and affected integration owners | Key/schema changes and physical retirement |

## 7. WP01 outcome and handoff

The source inventory supports one shared forward engine. It does not justify
retaining BE, NO or IT split algorithms merely for field naming, percentage
direction, or legacy storage. ES is primarily a consumer-compatibility task.
CZ adds a real dated-rate/correction lifecycle and advance integration that
must be generalized before it can be declared consolidated.

Concrete WP02 inputs are the requirement IDs, evidence, approval register,
and regression gaps above. The highest-risk fixtures are BE base/report
normalization, NO rounding and boundary settlement, IT books/reverse-sale
entries, CZ repeated/advance coefficient corrections, and mixed legacy/new
entry formats.

WP01's repository research deliverable is complete. Accounting, statutory
and external compatibility sign-off remains open, not assumed. No country
activation, retirement, or AL implementation is authorized by this status.

## 8. Source evidence index

Paths are relative to the repository root; line numbers refer to the
reviewed baseline. A source may substantiate more than one requirement.

- **S01** - W1 rate lookup and eligibility:
  `src\Layers\W1\BaseApp\Finance\VAT\Calculation\NonDedVATImpl.Codeunit.al:81-105,1152-1199`.
- **S02** - W1 persisted VAT/base adjustment and non-deductible-first split:
  `src\Layers\W1\BaseApp\Finance\VAT\Calculation\NonDedVATImpl.Codeunit.al:999-1041,1127-1137`.
- **S03** - Shared posting contract:
  `src\Layers\W1\BaseApp\Finance\VAT\Calculation\VATPostingParameters.Table.al:1-165`.
- **S04** - Rate restriction and VAT-line grouping:
  `src\Layers\W1\BaseApp\Finance\VAT\Calculation\NonDedVATImpl.Codeunit.al:519-548`;
  `src\Layers\W1\BaseApp\Finance\VAT\Calculation\VATAmountLine.Table.al:323-327`.
- **S05** - W1 prepayment/unrealized restrictions:
  `src\Layers\W1\BaseApp\Finance\VAT\Calculation\NonDedVATImpl.Codeunit.al:491-518`.
- **S06** - Activation latch and independent costing controls:
  `src\Layers\W1\BaseApp\Finance\VAT\Setup\VATSetup.Table.al:38-104`.
- **S07** - BE default and override:
  `src\Layers\BE\BaseApp\Finance\GeneralLedger\Account\GLAccount.Table.al:1079-1084`;
  `src\Layers\BE\BaseApp\Purchases\Document\PurchaseLine.Table.al:3929-3942,4826,6030`.
- **S08** - BE mixed-rate posting tests:
  `src\Layers\BE\Tests\Local\NonDeductibleVATTests.Codeunit.al:293-399`.
- **S09** - BE engine selection, local base initialization and journal transfer:
  `src\Layers\BE\BaseApp\Purchases\Posting\PurchPostInvoice.Codeunit.al:149-156,475-486,605-607`.
- **S10** - BE local buffer/journal/ledger fields:
  `src\Layers\BE\BaseApp\Finance\ReceivablesPayables\InvoicePostingBuffer.Table.al:464-476`;
  `src\Layers\BE\BaseApp\Finance\ReceivablesPayables\InvoicePostBuffer.Table.al:493-505`;
  `src\Layers\BE\BaseApp\Finance\GeneralLedger\Journal\GenJournalLine.Table.al:3890-3901`;
  `src\Layers\BE\BaseApp\Finance\GeneralLedger\Journal\PostedGenJournalLine.Table.al:1814-1825`;
  `src\Layers\BE\BaseApp\Finance\VAT\Ledger\VATEntry.Table.al:857-869`.
- **S11** - BE statement amount/base option:
  `src\Layers\BE\BaseApp\Finance\VAT\Reporting\VATStatement.Report.al:430-477`.
- **S12** - BE legacy and shared project-cost additions:
  `src\Layers\BE\BaseApp\Projects\Project\Journal\JobTransferLine.Codeunit.al:658-690`.
- **S13** - BE local totals:
  `src\Layers\BE\BaseApp\Utilities\DocumentTotals.Codeunit.al:748-756,819-848,1061-1068`.
- **S14** - BE statistics calculation and VAT-difference restriction:
  `src\Layers\BE\BaseApp\Purchases\Document\PurchaseStatistics.Page.al:387-390,423-461`;
  `src\Layers\BE\BaseApp\Purchases\History\PurchaseInvoiceStatistics.Page.al:224-256`;
  `src\Layers\BE\Tests\Local\NonDeductibleVATTests.Codeunit.al:993-1214`.
- **S15** - BE statement, deferral and discount regression anchors:
  `src\Layers\BE\Tests\Local\NonDeductibleVATTests.Codeunit.al:1422-1925,2349-2415,2688-2728`.
- **S16** - BE settlement combines standard and legacy fields:
  `src\Layers\BE\BaseApp\Finance\VAT\Reporting\CalcandPostVATSettlement.Report.al:951-974`.
- **S17** - Read-only activation in the three legacy country tables:
  `src\Layers\BE\BaseApp\Finance\VAT\Setup\VATSetup.Table.al:43-47`;
  `src\Layers\NO\BaseApp\Finance\VAT\Setup\VATSetup.Table.al:43-47`;
  `src\Layers\IT\BaseApp\Finance\VAT\Setup\VATSetup.Table.al:43-47`.
- **S18** - BE unrealized-named tests and actual setup helper:
  `src\Layers\BE\Tests\Local\NonDeductibleVATTests.Codeunit.al:49-107,2989-2999`.
- **S19** - NO purchase/journal proportional deferrals:
  `src\Layers\NO\BaseApp\Purchases\Document\PurchaseLine.Table.al:9214-9237`;
  `src\Layers\NO\BaseApp\Finance\GeneralLedger\Journal\GenJournalLine.Table.al:7857-7879`.
- **S20** - NO local setup fields:
  `src\Layers\NO\BaseApp\Finance\VAT\Setup\VATPostingSetup.Table.al:356-369`.
- **S21** - NO deductible-first calculation and enabled-state handling:
  `src\Layers\NO\BaseApp\Local\Finance\VAT\NorwegianVATTools.Codeunit.al:105-147`.
- **S22** - NO proportional G/L/VAT/base adjustments:
  `src\Layers\NO\BaseApp\Finance\GeneralLedger\Posting\GenJnlPostLine.Codeunit.al:1291-1294,8076-8143`.
- **S23** - NO statement reconstruction and VAT return columns:
  `src\Layers\NO\BaseApp\Finance\VAT\Reporting\VATStatement.Report.al:724-751`;
  `src\Layers\NO\BaseApp\Finance\VAT\Reporting\VATReportRequestPage.Report.al:64-84`.
- **S24** - NO reverse-charge settlement and reconstruction helper:
  `src\Layers\NO\BaseApp\Finance\VAT\Reporting\CalcandPostVATSettlement.Report.al:330-395,983-995`.
- **S25** - NO posting/deferral/settlement scenarios:
  `src\Layers\NO\Tests\Local\ProportionalVATTest.Codeunit.al:27-491`.
- **S26** - NO report generation and submission contracts:
  `src\Layers\NO\Tests\Local\VATToolsTest.Codeunit.al:672-1089`;
  `src\Apps\NO\ElectronicVATSubmission\app\src\VAT Return Management\ElecVATCreateContent.Codeunit.al:283-299`;
  `src\Apps\NO\ElectronicVATSubmission\test\src\ElecVATSubmissionXMLTests.Codeunit.al:186-515`.
- **S27** - IT setup and existing common-parameter bridge:
  `src\Layers\IT\BaseApp\Finance\VAT\Setup\VATPostingSetup.Table.al:368-391`;
  `src\Layers\IT\BaseApp\Finance\VAT\Calculation\VATPostingParameters.Table.al:139-161`.
- **S28** - IT shared/local split calls and legacy helper:
  `src\Layers\IT\BaseApp\Finance\GeneralLedger\Posting\GenJnlPostLine.Codeunit.al:953-1015,8355-8380`.
- **S29** - IT persisted local split/ACY fields:
  `src\Layers\IT\BaseApp\Finance\VAT\Ledger\VATEntry.Table.al:865-903`;
  `src\Layers\IT\BaseApp\Finance\VAT\Calculation\VATAmountLine.Table.al:320-342`.
- **S30** - IT programmatic-journal zero fallback:
  `src\Layers\IT\BaseApp\Finance\GeneralLedger\Posting\GenJnlPostLine.Codeunit.al:883-890`.
- **S31** - IT transaction/balancing/posted/allocation rate fields:
  `src\Layers\IT\BaseApp\Purchases\Document\PurchaseLine.Table.al:3994-4021`;
  `src\Layers\IT\BaseApp\Finance\GeneralLedger\Journal\GenJournalLine.Table.al:3952-3967`;
  `src\Layers\IT\BaseApp\Finance\GeneralLedger\Journal\PostedGenJournalLine.Table.al:1823-1838`;
  `src\Layers\IT\BaseApp\Finance\GeneralLedger\Journal\GenJnlAllocation.Table.al:404-413`.
- **S32** - IT reverse-charge extra sales entry:
  `src\Layers\IT\BaseApp\Finance\GeneralLedger\Posting\GenJnlPostLine.Codeunit.al:1063-1104`.
- **S33** - IT VAT-book local FlowFields and grouping:
  `src\Layers\IT\BaseApp\Local\Finance\VAT\Ledger\VATBookEntry.Table.al:38-100,179-212,247-274`.
- **S34** - IT register and Fattura consumers:
  `src\Layers\IT\BaseApp\Local\Finance\VAT\Reporting\VATRegisterPrint.Report.al:409-427,1438-1464`;
  `src\Layers\IT\BaseApp\Local\Finance\VAT\Reporting\VATRegisterGrouped.Report.al:115-152,231-232`;
  `src\Layers\IT\BaseApp\Local\EServices\EDocument\FatturaDocHelper.Codeunit.al:270-275`.
- **S35** - IT company-flag-based statement interpretation:
  `src\Layers\IT\BaseApp\Finance\VAT\Reporting\VATStatement.Report.al:415-470`.
- **S36** - IT prepayment propagation and sales/archive metadata:
  `src\Layers\IT\BaseApp\Finance\ReceivablesPayables\PrepaymentInvLineBuffer.Table.al:323-329,490,516`;
  `src\Layers\IT\BaseApp\Purchases\Posting\PurchasePostPrepayments.Codeunit.al:1052,1406,1447,1779,1827`;
  `src\Layers\IT\BaseApp\Sales\Document\SalesLine.Table.al:4192-4214`;
  `src\Layers\IT\BaseApp\Purchases\Archive\PurchaseLineArchive.Table.al:1101-1120`;
  `src\Layers\IT\BaseApp\Sales\Archive\SalesLineArchive.Table.al:1527-1546`.
- **S37** - IT service bridge and schema:
  `src\Layers\IT\BaseApp\Service\Local\Document\ServDocumentMgtIT.Codeunit.al:346-355`;
  `src\Layers\IT\BaseApp\Service\Local\Document\ServiceLineIT.TableExt.al:15-25`;
  `src\Layers\IT\BaseApp\Service\Local\Archive\ServiceLineArchiveIT.TableExt.al:19-29`;
  `src\Layers\IT\BaseApp\Service\Local\History\ServiceInvoiceLineIT.TableExt.al:13-23`;
  `src\Layers\IT\BaseApp\Service\Local\History\ServiceCrMemoLineIT.TableExt.al:13-23`.
- **S38** - IT costing/deferral test expectations:
  `src\Layers\IT\Tests\Local\ITNonDedVAT.Codeunit.al:23-305,465-544`;
  additional suites: `src\Layers\IT\Tests\Local\NonDedVATPostBasicIT.Codeunit.al`,
  `src\Layers\IT\Tests\Local\NonDedVATMiscIT.Codeunit.al`,
  `src\Layers\IT\Tests\Local\NonDedVATCurrencyIT.Codeunit.al`,
  `src\Layers\IT\Tests\Local\ITNonDedVATAnnualVAT.Codeunit.al`.
- **S39** - ES SII full/deductible amounts and existing regressions:
  `src\Layers\ES\BaseApp\Local\SII\EServices\EDocument\SIIXMLCreator.Codeunit.al:320-326,1225-1240,1879-1880`;
  `src\Layers\ES\Tests\Local\SIINonDeductibleVATTests.Codeunit.al:25-120`.
- **S40** - ES tax-component setup and reverse-charge purchase use:
  `src\Layers\ES\BaseApp\Finance\VAT\Setup\VATPostingSetup.Table.al:71-83,365-404`;
  `src\Layers\ES\BaseApp\Finance\GeneralLedger\Posting\GenJnlPostLine.Codeunit.al:617-635`.
- **S41** - ES books/telematic/349 standard-field consumers:
  `src\Layers\ES\BaseApp\Local\Purchases\Reports\PurchasesInvoiceBook.Report.al:349-373,579-614,774`;
  `src\Layers\ES\BaseApp\Local\Finance\VAT\Reporting\TelematicVATDeclaration.Report.al:368-379`;
  `src\Layers\ES\BaseApp\Local\Finance\VAT\Reporting\Make349Declaration.Report.al:279-281,571-573`.
- **S42** - ES model 340 setup and buffer arithmetic:
  `src\Layers\ES\BaseApp\Local\Finance\VAT\Reporting\Make340Declaration.Report.al:426-437,1076-1084,1295-1321`.
- **S45** - Shared exports:
  `src\Apps\W1\SAF-T\app\src\ExportEngineSAFT\GenerateFileSAFT.Codeunit.al:1536-1541,1593-1601`;
  `src\Apps\W1\TransactionStorage\App\src\TransactStorageExportData.Codeunit.al:920-926`.
- **S46** - Other-country standard split consumers:
  `src\Layers\AT\BaseApp\Finance\VAT\Reporting\VATStatement.Report.al:428-455`;
  `src\Layers\DACH\BaseApp\Local\Finance\VAT\VATStatementGermany.Report.al:448-474`;
  `src\Apps\DE\Elster\app\src\Tables\SalesVATAdvanceNotif.Table.al:594-611`.
- **S47** - CZ enablement and date-aware facade subscribers:
  `src\Apps\CZ\CoreLocalizationPack\app\Src\Codeunits\NonDeductibleVATCZL.Codeunit.al:25-32,148-207`;
  `src\Apps\CZ\CoreLocalizationPack\app\Src\Codeunits\NonDeductibleVATHandlerCZL.Codeunit.al:12-38`.
- **S48** - CZ eligibility and application modes:
  `src\Apps\CZ\CoreLocalizationPack\app\Src\Codeunits\NonDeductibleVATCZL.Codeunit.al:91-118,160-207`;
  `src\Apps\CZ\CoreLocalizationPack\app\Src\Codeunits\NonDeductibleVATHandlerCZL.Codeunit.al:12-38`.
- **S49** - CZ effective intervals, coefficient precision and lookup:
  `src\Apps\CZ\CoreLocalizationPack\app\Src\Tables\NonDeductibleVATSetupCZL.Table.al:16-71`.
- **S50** - CZ fixed-rate validation and activation mapping:
  `src\Apps\CZ\CoreLocalizationPack\app\Src\TableExtensions\VATPostingSetupCZL.TableExt.al:16-29,184-215`;
  `src\Apps\CZ\CoreLocalizationPack\app\Src\TableExtensions\VATSetupCZL.TableExt.al:6-21`.
- **S51** - CZ coefficient delta calculation:
  `src\Apps\CZ\CoreLocalizationPack\app\Src\Reports\VATCoeffCorrectionCZL.Report.al:30-78`.
- **S52** - CZ coefficient G/L and VAT-entry posting:
  `src\Apps\CZ\CoreLocalizationPack\app\Src\Reports\VATCoeffCorrectionCZL.Report.al:280-335`.
- **S53** - CZ original VAT amount/base/ACY fields and link:
  `src\Apps\CZ\CoreLocalizationPack\app\Src\TableExtensions\VATEntryCZL.TableExt.al:44-78,147-151`;
  `src\Apps\CZ\CoreLocalizationPack\app\Src\Codeunits\GenJnlPostLineHandlerCZL.Codeunit.al:318-322`.
- **S54** - CZ existing install/upgrade/tag behavior:
  `src\Apps\CZ\CoreLocalizationPack\app\Src\Codeunits\InstallApplicationCZL.Codeunit.al:476-494`;
  `src\Apps\CZ\CoreLocalizationPack\app\Src\Codeunits\UpgradeApplicationCZL.Codeunit.al:652-665,685-702,754-768`;
  `src\Apps\CZ\CoreLocalizationPack\app\Src\Codeunits\UpgradeTagDefinitionsCZL.Codeunit.al:188-203`.
- **S55** - CZ advance feature gate, local split and journal copy:
  `src\Apps\CZ\AdvancePaymentsLocalization\app\Src\Codeunits\NonDeductibleVATCZZ.Codeunit.al:18-79`.
- **S56** - CZ advance non-deductible posting orchestration:
  `src\Apps\CZ\AdvancePaymentsLocalization\app\Src\Codeunits\PurchAdvLetterPostCZZ.Codeunit.al:1858-1927`.
- **S57** - CZ advance coefficient correction integration:
  `src\Apps\CZ\AdvancePaymentsLocalization\app\Src\ReportExtensions\VATCoeffCorrectionCZZ.ReportExt.al:7-63`.
- **S58** - CZ cash desk already delegates calculation to shared journals:
  `src\Apps\CZ\CashDeskLocalization\app\Src\Tables\CashDocumentLineCZP.Table.al:987-1055,1997-2047`;
  `src\Apps\CZ\CashDeskLocalization\app\Src\Codeunits\CashDocumentPostCZP.Codeunit.al:274-284`.
- **S59** - CZ dated deferral rate subscribers:
  `src\Apps\CZ\CoreLocalizationPack\app\Src\Codeunits\GenJnlPostLineHandlerCZL.Codeunit.al:405-426`.
