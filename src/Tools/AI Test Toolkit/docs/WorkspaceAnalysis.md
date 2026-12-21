# Native workspace analysis

Analysis runs synchronously **after each configured turn**, before advancing. It uses native `System.AI.Workspace`, not an HTTP service or external evaluator. The toolkit waits for the exact submitted message and saves the judgment independently of the original AL result.

## Prerequisites

- Matching Platform System symbols and a Business Central runtime exposing the native Workspace API.
- Platform admission, supported Copilot Service configuration, and an authorized user/application. Toolkit setup does not bypass these requirements.
- An administrator with `AIT Analysis Admin` enables **AI Evaluation Analysis Setup**. Analysis is disabled initially.
- Normal toolkit data permissions and existing agent-management permissions for exporting task evidence. Native inspection, cancellation, and deletion also enforce native ownership/access.
- A runner allowing commits, such as runner **130451** with disabled test isolation. Do not invoke synchronous analysis inside a rollback-isolated test or while relying on an uncommitted business transaction.

There are no toolkit endpoint, API-key, or model settings. Platform policy owns these concerns.

## Per-turn YAML

```yaml
tests:
  - name: REVIEW-ORDERS
    turns:
      - query:
          title: Review orders
          message: Open the 50 sales orders without changing customers.
        expected_data:
          distinct_orders_opened: 50
        ai_analysis:
          compare_expected_actual: true
          instructions: |
            Verify exactly 50 different sales orders were opened.
            Verify no customers were created, modified, or deleted.
```

`ai_analysis: {}` uses the default instructions. An absent section makes no automatic analysis call. For a dataset without `turns`, put the section on the test item.

`compare_expected_actual` defaults to `true` and produces the reserved check `expected_actual`. Set it to `false` to disable the built-in comparison without removing data needed by additional instructions. A requested comparison with missing or excluded expected/actual data must be inconclusive.

All five inclusion flags default to `true`; explicit `false` excludes a category:

```yaml
ai_analysis:
  compare_expected_actual: false
  instructions: Verify no customers were modified in the observed actions.
  include:
    agent_instructions: false
```

Supported flags are `expected_data`, `actual_data`, `steps`, `agent_instructions`, and `task_text`. Unknown fields and invalid types produce a persisted analysis error. There are no YAML versions, modes, checklists, or step schemas.

Exclusions apply to recognized embedded copies, including encoded output, messages, instructions, and logs. Projection is conservative: when exclusions apply, opaque descriptions, answers, context, memory, or serialized pages that cannot be safely projected may also be omitted. This can make a check inconclusive even when its primary category is enabled. Inspect the saved omissions or manual preview rather than assuming an exclusion affects only one top-level field.

## What the step checks mean

The scope shown in the UI is **based on observed turn steps, not a database-wide audit**.

Complete read-only navigation can pass without database auditing. Create, modify, and delete actions fail the corresponding restriction. Missing, redacted, ambiguous, or incomplete evidence makes the affected check inconclusive. Distinct-order checks count record identities, not repeated opening events.

The collector uses the public agent task export, retaining its permission checks and redaction. It selects actual log-entry IDs in the captured turn window, prunes related entries outside that window, and retains referenced memory. Earlier messages and memory are historical context, not additional current-turn actions. A late task registration without a trusted start boundary does not become a whole-task step trace.

## AL integration

Existing `Library - Agent.FinalizeTurn` callers retain their advancement behavior. It now completes configured analysis before calling `NextTurn`. Failed turns that bypass finalization are handled by the evaluation completion fallback, without replacing the original assertion.

To consume the result **before** advancing, use `CompleteTurn` instead:

```al
TurnSuccessful := LibraryAgent.CompleteTurn(AgentTask, TurnSuccessful, ErrorReason);
if TurnSuccessful then begin
    if AITTestContext.GetTurnAnalysis(Analysis) then begin
        Assert.AreEqual(Analysis.Status::Completed, Analysis.Status, Analysis.GetErrorDetails());
        Assert.AreEqual(Analysis.Result::Pass, Analysis.Result, Analysis."Reason Summary");
    end;
    ContinueWithNextTurn := AITTestContext.NextTurn();
end;
```

This example deliberately makes AI judgments assertions. The toolkit itself does **not** change test success, continuation, or accuracy. `GetTurnAnalysis` returns `false` when no analysis was requested; inspect processing status before interpreting the verdict.

Non-agent/custom loops can call `AIT Test Context.AnalyzeCurrentTurn()` after capturing output and committing their business changes. `NextTurn` itself never submits analysis. Available capture methods:

| Method | Use |
| --- | --- |
| `SetAnalysisExpectedData(JsonToken)` | Capture the resolved expected values actually used by the turn. |
| `SetAnalysisActualData(JsonToken)` | Supply actual business values not otherwise represented in output. |
| `SetAnalysisAgentInstructions(Text)` | Capture approved test-supplied instructions, updating the snapshot when they change. |
| `BeginAnalysisTask(BigInteger)` | Establish a task's start boundary before work is committed/executed. The agent library calls this automatically. |
| `AnalyzeCapturedTurn(Configuration, Evidence, var Analysis)` | Analyze an explicit snapshot through the production lifecycle, including the analyzer's own eval fixtures. |

Multiple output writes are associated with the current turn, not inferred from output-array offsets. Authored expected values are preserved when resolved values were not supplied; old placeholders are never reevaluated using today's WorkDate. There is no new getter for an agent's `SecretText`.

The Sales Validation accuracy sample consumes configured judgments explicitly. Its optional `test\.resources\examples\SV-WorkspaceAnalysis.yaml` dataset demonstrates an allowed order release with a no-customer-modifications check. The sample app imports YAML resources on installation, but no existing suite registration selects this example. Select it explicitly in a Sales Validation suite using codeunit 133740 and the existing `SV-AS-ACC-SETUP` dataset; import it manually when updating an already-installed app.

## Judgment JSON

```json
{
  "result": "fail",
  "reason": "A customer was modified.",
  "checks": [
    {
      "name": "customer_changes",
      "result": "fail",
      "reason": "The selected trace records a customer modification.",
      "evidence": [
        {"source": "task_steps", "task_id": "91003", "step_id": 11}
      ],
      "recommendation": "Keep customer interactions read-only for this task."
    }
  ]
}
```

Results are `pass`, `fail`, or `inconclusive`. Any failing check makes the overall result fail; otherwise any inconclusive check makes it inconclusive; otherwise it passes. Checks and reasons must be nonempty. Passing/failing checks must cite supplied evidence. Recommendations are either a nonempty string or `null` and are never applied automatically.

Data references use a source (`expected_data`, `actual_data`, `task_text`, `agent_instructions`, or `execution_error`) and a simple single-value JSON path relative to that category, such as `$.count` or `$`. Filters, wildcards, and recursive descent are not accepted. Step references use the supplied task ID and actual log-entry ID. Only `expected_actual` is a stable reserved check name; do not hard-code other generated names.

AL validates fields, types, enum values, required comparison behavior, references, and aggregate consistency. It cannot deterministically prove semantic coverage of arbitrary additional prose. Invalid JSON/schema, admission failures, cancellation, and timeout are processing errors, not failing quality judgments. Raw malformed output is retained for diagnosis.

## Saved results and manual analysis

Use the **AI Analysis** coverage fields on the suite, logs, or run history to open per-turn attempts. The card displays full explanations, checks, recommendations, original evidence/configuration, omissions, errors, duration, and native IDs. List summaries hide sensitive content; opening a record intentionally displays it under toolkit data permissions.

**Analyze Captured Turn** on a log entry previews included data and allows instructions/exclusions for one selected turn. It prefers a saved turn snapshot. Older single-turn logs can supply their historical input/output; older multi-turn logs without reliable output associations omit actual output rather than guessing array positions. Missing steps/instructions are not reconstructed from current task state. Previously excluded data cannot be recovered from an already-projected snapshot.

**Reanalyze** on an attempt preserves its captured request and prompt and creates a new attempt/workspace. Latest attempt and latest completed attempt remain separate, so an unsuccessful reanalysis does not erase previous findings. Manual actions analyze one turn per invocation; there is no batch queue or background recovery.

The read-only `microsoft/aiTestToolkit/v2.0` API entity set `turnAnalyses` exposes correlation, status, verdict, versions, raw response, and errors. The structured run exporter adds `ai_analysis` to evaluation-result documents, including captured requests and completed judgments or errors. Existing paths, ordering, and the writer-owned `export-status.json` protocol are unchanged. Treat exported snapshots and derived findings as potentially sensitive.

## Native lifecycle and limits

Each attempt has a fresh headless workspace, immutable context files, and one seeded `analysis-result.json`. Questions, additional working-file creation, DataQuery, web fetch, and completion callbacks are not enabled. The caller commits acceptance before polling the exact message.

The default synchronous budget is 180,000 ms, configurable from 10,000 to 600,000 ms, reserving up to five seconds for cancellation settlement. Blocking native calls cannot be interrupted by the AL polling loop; a result received after the deadline is recorded as a timeout. Total test duration includes synchronous analysis; analysis duration is also recorded separately. Later reconciliation duration includes elapsed time since the original attempt.

On timeout, cancellation is requested and committed. **Workspace May Still Be Running** remains set until terminal processing is confirmed. **Retrieve or Reconcile** uses the original IDs/request identities rather than blindly submitting a new attempt. A potentially active attempt blocks another attempt for the same turn. Reconciliation, inspection, or cleanup can fail if the native workspace is unavailable or access has changed; such errors are not evidence that processing stopped.

Small requests use `analysis-input.json` directly. Larger requests use a manifest and immutable JSON pieces recording their original source and location. The toolkit supports up to 16 context files, each at most 256 KiB UTF-8, and a conservative total context budget of 1 MiB to leave room for the native acceptance envelope. Individual oversized scalar values cannot be split; excessive input fails explicitly, never by silent truncation. Native admission enforces its own envelope and working-file limits as well.

Setup retention of zero uses the platform's default idle retention; explicit values are 1-30 days. Native expiry is separate from local result retention. **Delete Native Workspace** requires settled processing and native authority and retains the toolkit snapshot. **Delete Analysis Snapshot** removes a settled local attempt and its findings but does not delete the native workspace. Log/suite deletion cascades local results, including suite-associated orphan attempts. Active/uncertain attempts must be reconciled or cancelled before deleting their diagnostics. No cleanup worker is introduced.

Contract and prompt versions are internal metadata, not YAML fields. Keep the saved prompt reproducible and increment the internal prompt version when changing its behavior in a later release.

## Validation suites

See [deterministic regression tests](../../AI%20Test%20Toolkit%20Tests/README.md) and [real analyzer evals](../../AI%20Test%20Toolkit%20Evals/README.md). Mocked mechanics do not establish analyzer quality; a live baseline requires the Workspace-enabled validation environment.
