# Todo: Missing documentation of the expense agent module.

# Expense Agent consumption reporting

The `expenseCapabilities` API always advertises `ConsumptionV2` as enabled,
indicating support for `LogAIConsumptionV2` and `CanConsumeV2`.

`userConsumptions` exposes `LogAIConsumptionV2`. The request contains a `model`
object with model usage and a `v1` object with `usage` and `usageType`.
The action calls `Copilot Quota.IsV2ConsumptionActive()` and submits only the
active pipeline. When V2 is inactive, it uses the V1 usage and usage type.
When V2 is active, it uses only model usage; the V2 platform payload retains the
top-level `model` object and excludes the `v1` object.
The four model token counters must be present, whole, and non-negative:
`inputTokenCount`, `outputTokenCount`, `promptCacheReadTokenCount`, and
`promptCacheCreationTokenCount`.
Zero V1 usage, or all four V2 counters being zero, emits skip telemetry and
returns an empty GUID without creating a companion or reporting consumption.
The legacy V1-only action retains its V1 routing regardless of V2 activation.

The legacy `userConsumptions({id})/Microsoft.NAV.canConsume` action retains its
empty request body and evaluates quota using the integration session's principal.
The new `userConsumptions({id})/Microsoft.NAV.canConsumeV2` action requires an
`expenseUserEntraId` GUID in its request body. V2 quota checks and recording use
the API-supplied Entra ID, not the stored ID or the integration session's
principal. A missing or empty supplied ID returns an error. If a nonblank stored
Entra ID differs from the supplied ID, the action emits error-level telemetry
and continues recording with the supplied ID. A blank stored ID doesn't prevent
recording.
The System Application `Copilot Quota.CanConsume(Guid)` overload is scoped to
OnPrem and evaluates paid quota in the active pipeline. The parameterless
overload retains session-based identity resolution. Both overloads use V2 quota
when it is active and fall back to V1 only while V2 is inactive and V1 is still
supported. A legacy allowance can't override an active V2 denial.
`Copilot Quota.CanAgentConsume(Guid)` uses an agent's BC user security ID, not
an expense user's Entra principal ID. All three entry points share quota-result
evaluation, but their identity inputs aren't interchangeable.
The new production billing methods and the consumption API entry points are
marked `NonDebuggable`. Identity-mismatch telemetry remains publisher-only.

One environment consumption record identifies the event by source type, source
system ID, and operation. V1 uses its text consumption key; V2 uses its
`SystemId`. The record and its trial classification are committed before either
submission because V2 records consumption in a separate system transaction.
A surfaced submission error can leave a pending companion record. Repeating the
request reuses both IDs and the original trial classification. For V2, AL trusts
a normal recorder return as a completed handoff. The platform owns persistence,
deduplication, and downstream reporting; AL doesn't query the V2 ledger to
confirm recording. After any required trial-accounting call returns normally, the companion's
completion flag prevents further submission. V1 trials also complete without a
billing-ledger entry, and existing V1 entries prevent legacy replay.
If trial accounting fails after a V2 handoff, the pending event can be retried;
V2 retries reuse the same platform idempotency ID. Pending events use the
currently active pipeline without changing their identity or trial classification.

Only `PROCESS` consumes trial allowance, once per consumption ID.
V1 trial events update the trial counter without submitting normal V1
consumption; other V1 trial operations are completed without consuming allowance.
V2 trial events are submitted with `IsFeatureTrial = true`, then update the trial
counter when the recorder returns normally. A surfaced recorder error doesn't
consume trial allowance. Paid events use normal consumption reporting in the
selected pipeline.
Trial accounting is best-effort. Its Boolean result is intentionally ignored
because `false` can also mean the consumption ID was already counted. A normal
trial-report return completes the companion even when the result is `false`;
only a thrown error leaves it pending for retry.

The billing overview reads V2 details from `AI Consumption Log Entry` by
`SystemId`, or V1 details from `User AI Consumption Data` by the text key.
It doesn't combine credits from the two ledgers. Copilot Studio feature fields
are blank for V2 events. The expense user's name must be present to supply the
V2 consumption principal's display name.
V2 Actions stays empty. List rendering doesn't load description blobs from
either ledger. Description drilldown looks up the current V2 entry, or the V1
entry when no V2 entry exists, and loads the full text on demand.
The lookup reads the description while its ledger record is in scope and
returns text with message line separators.
Missing expense sources display "Deleted expense or invalid receipt".

The companion table's V1 lookup FlowFields are obsolete as of 30.0.
Use `GetBillingDetails` to read billing details from the active ledger.

Billing details and descriptions read each ledger only when the caller has read
permission. A readable V2 entry takes precedence; otherwise, readable V1 details
remain available. If neither ledger is readable, billing details stay empty.
The billing overview warns when V2 details aren't accessible. Expense Management
roles don't add ledger grants, and V2 recording doesn't require ledger read
permission.

## Companion readback for integration tests

The Expense Agent test app publishes these actions on the existing
`ExpenseTestHandler` OData service. They don't record consumption or change
reporting state.

`POST ODataV4/ExpenseTestHandler_GetAIConsumptionV2Recording?company=<companyId>`
accepts:

```json
{
  "expenseUserId": "<expense-user-system-id>",
  "consumptionSourceSystemId": "<fresh-source-guid>",
  "consumptionSourceOperationName": "PROCESS"
}
```

The identifiers are GUIDs; the operation is `Code[50]`. Source type is fixed to
Expense. The action resolves the expense user in the routed company, then filters
the cross-company companion table by source company, expense user number, source
type, source GUID, and operation.

The OData `value` contains JSON text:

```json
{
  "companionFound": true,
  "companionSystemId": "<companion-system-id>",
  "consumptionReported": true
}
```

An unreported companion returns its ID and `consumptionReported: false`.
A missing companion returns both flags as `false` and omits `companionSystemId`.
Empty identifiers or operation, an unknown expense user, duplicate matches,
permission failures, and database errors remain errors.

Readback reads only the expense user and companion, not either consumption
ledger or billing-detail helpers. The reporting flag confirms a completed
handoff and any required trial accounting, not platform persistence, stored V2
quantities, or billing completion.
Use fresh source IDs, confirmed V2 activation, nonzero model tokens, zero legacy
usage, and zero autonomous-action usage to exclude legacy-path success.

`POST ODataV4/ExpenseTestHandler_IsAIConsumptionV2Active?company=<companyId>`
accepts `{}` and returns a Boolean OData `value` from
`Copilot Quota.IsV2ConsumptionActive()`. This checks the real platform state;
it doesn't enable V2. Provision activation through the disposable environment's
platform configuration before asserting it. A supported model identifier must
also come from that platform revision's configuration; mocked AL test model
names don't establish support.

The caller needs execute permission on `Expense Test Handler API` and read
permission on `Expense User` and `Expense Agent Env. Consumption`. Existing
`Expense Agent - Data` grants cover those table reads. These actions add no
permissions or platform-ledger access. The activation probe also requires
no additional execute grants because the quota codeunits have inherent execute
permissions.
Use the test app only in disposable infrastructure. Hosted consumption writes
require separate authorization and can survive the calling transaction.

# Expense Agent policy itemization capability

The `microsoft/expense/beta` API always returns the `expenseCapabilities` entry
`ITEMIZATIONFORPOLICIES` with `isEnabled: true`. Capability names use the
existing uppercase Code field format. It indicates support for itemization
driven by enabled category policies with nonblank policy text, except for
mileage and per diem expenses. It doesn't indicate whether a particular
expense requires itemization and doesn't depend on the **Evaluate Policies**
setting.

Rule validation reports missing itemization only when **Expense Detail Required**
is **Itemize**, not when itemization applies only because of a category policy.
Existing itemizations still undergo currency validation.

The `expenses` API exposes the read-only boolean `supportsItemization`. It's
true when the expense's detail requirement is **Itemize** or a category policy
makes itemization applicable. It's false for mileage, per diem, or an expense
without either condition. This indicates itemization applicability, not whether
the expense's current status permits editing. Other child-record validations,
such as requiring a subcategory for explicit **Itemize**, still apply.

# Expense Agent no-receipt API

The `microsoft/expense/beta` API exposes no-receipt support through the
`expenseCapabilities` entry `noReceipt` (capability ordinal 9). It is enabled
only when the current company's **Expense Agent Setup / Allow No Receipt**
setting is enabled.

## Fields and policy

`expenseCategories` exposes `amountLimitForNoReceipt` as a decimal in local
currency (LCY), alongside the existing `attachmentEnforcement` field.
An expense is automatically classified as **Receipt not needed** only when
no-receipt support is enabled and its `amountLCY` is strictly below the
category's threshold. Equality requires receipt proof. The **Not needed under
limit** enforcement policy requires an original receipt or a current declaration
at or above the limit.

`expenses` retains the existing read-only `amountLCY` field; `currencyLCY`
identifies that currency. There is no `amountInLocalCurrency` alias. Its
read-only no-receipt fields are:

- `noReceiptType`
- `noReceiptReason`
- `noReceiptDeclarationId`
- `noReceiptDeclarationCurrent`

Default-schema enum names use Business Central's XML name encoding:

| AL member | Ordinal | API enum name |
| --- | --- | --- |
| ` ` | 0 | `_x0020_` |
| `Lost Receipt` | 1 | `Lost_x0020_Receipt` |
| `Receipt not needed` | 2 | `Receipt_x0020_not_x0020_needed` |

The existing attachment-enforcement members remain unchanged:
`_x0020_` (0), `Warning` (1), `Error` (2), and
`Not_x0020_needed_x0020_under_x0020_limit` (3). These identifiers are not
localized captions.

## Draft, edit, then declare

An Open expense may be saved before merchant, description, category, currency,
and amount are finalized. Existing expense-user scoping and number-series
configuration still apply. Creating or editing a draft does not attest or
generate a document.

For scoped insertion, POST to `expenseUsers({id})/expenses` without
`expenseUserNumber` or `expenseUserSystemId`. The Expenses API enables
`PopulateAllFields` so the navigation's single-value filter fills the non-key
**Expense User No.** field. `currencyCode: ""` selects LCY. The top-level
`expenses` endpoint continues to accept an explicit expense user.

Save the selected category and other core fields before checking
`noReceiptType`. The server recomputes the automatic exemption even when the
LCY amount has not changed, including category switches and threshold changes.
Date changes recalculate exchange rates; currency-only API edits also validate
the currency and recalculate LCY.

When proof is required and the original receipt is unavailable, obtain a
nonblank reason and explicit confirmation from the user, then POST:

```text
expenses({id})/Microsoft.NAV.createNoReceiptDeclaration
```

```json
{"reason": "The original receipt was lost.", "attestationConfirmed": true}
```

The bound action invokes **No Receipt Declaration Mgt. / CreateDeclaration**.
It requires an Open expense that is not associated with a report, the existing
expense prerequisites, company permission, a nonblank reason, and explicit
attestation. It rejects expenses with an original receipt. It creates a
system-generated PDF attachment and updates the declaration fields. It never
infers confirmation from saving an expense.

To cancel, POST `{}` to:

```text
expenses({id})/Microsoft.NAV.cancelNoReceiptDeclaration
```

Cancellation also requires an Open, unreported expense. It removes only the
generated declaration, clears its metadata, and recomputes the automatic
exemption. Both actions use the existing updated-entity action result.

Changing category, currency, date, amount, description, or reason makes a
declaration stale. If proof is still required, the **Lost Receipt** type and
old PDF remain until the user regenerates with fresh confirmation or cancels.
An edit that makes a nonzero expense exempt removes the obsolete generated
declaration and its attestation metadata and selects **Receipt not needed**.
A temporary zero amount during category validation does not discard an
existing declaration. Returning an exempt expense to the threshold or above
requires new proof; an old declaration is never restored automatically.

Release still rejects stale/missing declarations and the combination of an
original receipt and a lost-receipt declaration. Existing report approval
safeguards remain in force.

## Receipt requirement check

To learn whether an expense needs a receipt without saving it, POST to
`expenseUsers({id})/receiptRequirementChecks`:

```json
{"expenseCategory": "MEALS", "amount": 25, "currencyCode": "EUR", "expenseDate": "2027-11-03"}
```

The response returns the request values with `receiptRequired`. It is `false`
when **Allow No Receipt** is enabled and the amount in local currency is below
the category's **Amount Limit for No Receipt**, or when the category's
attachment enforcement is `Warning` or blank, because a missing receipt then
never blocks release. Otherwise it is `true`: the expense report can't be
released without a receipt or a current no receipt declaration. The amount is
converted to local currency with the exchange rate on `expenseDate`, or on the
work date when the date is blank. `expenseCategory` and a non-zero `amount` are
required. `currencyCode` and `expenseDate` can be
omitted for local currency amounts. As on `expenses`, a `currencyCode` equal to
the LCY code is treated as local currency, and the response returns the LCY
code for local currency amounts.

The check saves nothing and uses no number series. It uses the same procedures
(codeunit **EA Receipt Requirement**) that expenses and expense report lines
use to calculate the currency factor, the LCY amount and the no receipt type,
so its result matches a saved expense. It fails like expense validation: the
category must be filled in and active, the currency must exist and have an
exchange rate on the date. For a card expense report line, send the line's
category, amount, currency and date. The endpoint supports `$batch`. The
`ReceiptCompliance` capability (ordinal 16) reports that it's available; like
`NoReceipt`, it requires **Allow No Receipt**.

## Regression coverage

`Expense No Receipt API Test` covers top-level and scoped blank drafts, additive fields, default
enum serialization, currency-only PATCH, explicit-attestation action
parameters, and receipt requirement checks. `Expense No Rule Test` covers strict LCY thresholds, category and
setup changes, stale declarations, generation/regeneration/cancellation,
original-receipt and Open-only guards, and the automatic transition from lost
receipt to exemption. `Expense Capabilities API Test` verifies the company
setting in both states.

These AL tests require the existing Business Central test environment.

# Interim approval controls

## Available approvers

Use `GET expenseUsers({id})/availableApprovers` to list expense users with
`canApprove: true` and an employee link. The parent expense user is included
if they meet these conditions. The collection is read-only and supports standard OData
filtering, paging, and `$expand=availableApprovers`.

Each entry exposes the same scalar fields as `expenseUsers`: `id`, `number`,
`employeeNumber`, `name`, `eMail`, `jobTitle`, `canApprove`, `employeeStatus`,
`approvalLimitLCY`, and `unlimitedApproval`. Caller filters can't override
the approval or employee-link constraints.

This is a company-wide lookup, not a report-specific eligibility check.
It doesn't filter by report amount, final approver, or alternate coverage,
and it isn't gated by **Allow Interim Approvers**. Assignment and submission
continue to enforce their existing validation.

The top-level `availableApprovers` collection returns the same approver list.
`Expense Users API Test` covers nested navigation, conflicting caller
filters, and parent inclusion when expanding multiple expense users.

## Assignment setting

**Configure Expense Agent / Allow Interim Approvers** controls new interim
approver assignments. It's enabled by default for new and upgraded setups.
The `expenseCapabilities` entry `interimApprover` uses capability ordinal 12
and reports this setting.

When assignment is blocked, authorized agent administrators can open
**Configure Expense Agent** from the error. Other users receive the same
validation message without navigation. The action doesn't enable the setting.

Assignments are allowed while a report is Released or Pending Approval.
`submitAndAssignInterimApprover` releases the report, assigns the selected
interim approver, and then submits in one transaction. Submission routes
directly to the interim approver or their active alternate.
Disabling the setting preserves existing approvals and alternate coverage.
Resubmitting a report while the setting is disabled clears stale interim
assignments.

## Approval action outcomes

Use these additive bound actions when the caller needs the approval result:

- `Microsoft.NAV.approvedExpenseReportWithOutcome`, with `approverExpenseUserNo`.
- `Microsoft.NAV.approvedExpenseReportWithPolicyOverrideAndOutcome`, with
  `approverExpenseUserNo` and `skipPolicyValidation`.

Before calling either action, query `expenseCapabilities` and check that
`ApprovalsWithOutcome` is present with `isEnabled: true`. This capability
always reports true when the outcome actions are supported, independently
of the **Allow Interim Approvers** setting. If it's absent or false, use the
existing actions without an outcome; don't infer completion from a later 404.

`InterimApprover` remains tied to **Allow Interim Approvers** and controls
new interim assignments, not whether outcome actions are available. Compare
capability names case-insensitively because they're stored as BC Code values.

POST the action under `expenseReports({reportId})` using the existing
`microsoft/expense/beta` API. The existing actions without an outcome remain
unchanged. The new actions use the same approval permissions, active-approver
checks, and policy validation. Only the explicit override can skip policy
validation.

The AL action returns JSON text as an OData scalar with HTTP 200. Read the
response's `value` string and parse it as JSON:

```json
{
  "reportId": "00000000-0000-0000-0000-000000000001",
  "bcStatus": "Interim_x0020_Approved",
  "approvalComplete": false,
  "nextApproverExpenseUserNo": "APPROVER-002"
}
```

Full approval returns `bcStatus: "Approved"`, `approvalComplete: true`, and
`nextApproverExpenseUserNo: null`. The outcome is captured from the updated
report in the action, not from a later GET. It identifies the active next
approver, including alternate coverage.

An interim-approved report is still awaiting approval. Keep it pending in
the caller's public model, notify the returned next approver, and send a
completion email only when `approvalComplete` is true. Callers must deduplicate
notifications for the same approval attempt.

The acting approver's report navigation can stop returning the report after
either a handoff or full approval. Don't interpret a 404 as an approval
outcome or broaden that view's filter. Errors from approval are propagated
instead of returning a success-shaped outcome.

An unexpected post-approval status raises an internal error. BC retains the
diagnostic status in telemetry rather than exposing it as a client error.
Approval may already be committed when this error occurs; don't assume
failure means the report is unchanged or retry without reconciling its state.

`Expense Reports API Test` covers the OData scalar response, handoff through
the approver view, final and single-stage approval, active final alternates,
policy override, and rejection of inactive approvers. These tests require
the existing Business Central test environment.

# Reserved codeunit IDs

Do not use codeunit IDs 6913-6921 or 6977 in the Expense Agent apps. They belong to the
deprecated `Expense Agent (<country>)` apps in `src/Apps/<country>/ExpenseAgent_<country>`,
which are no longer built but can still be installed on tenants. Reusing one of these IDs
makes installs, upgrades and hotfixes fail with "The application object of type 'CodeUnit'
with the ID '<id>' is defined in multiple apps". The compiler does not catch this.
