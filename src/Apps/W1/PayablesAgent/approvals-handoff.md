# Payables Agent V2 approvals: implementation handoff

30 December 2026 | `features/624070-pa-v2-review-approval` | AL checkpoint `3eb793599f`

**Resume at Task 4.** The agent cannot reopen its registered purchase invoice.
Fix that regression before changing the prompt or running a suite. This branch
is a development checkpoint, not a release candidate.

## Start a fresh session

1. In the parent checkout, check both working trees and the branch inside
   `App\BCApps`. Preserve unrelated work. The parent gitlink may still point
   to an older revision. The paths linked below are relative to this document.
2. Read the approved `2026-12-29-payables-agent-v2-approvals.md` and
   `2026-12-21-payables-agent-approvals-design.md` attached to work item
   624070. The plan also lives in `docs\superpowers\plans` in the original
   parent checkout, not in this submodule. The plan takes precedence. Keep
   both documents and the work item unchanged.
3. Work on V2 only, test first, and request independent review per task.
   Keep product code and unit tests here. Leave BaseApp, V1 and draft
   resources unchanged. AI evaluations belong in the parent checkout's
   `App\Internal\Apps\PayablesAgent\test`, not in BCApps.

## First blocker: Open outcome closes the invoice

**Observed:** The single en-US `PA-V2M` smoke case `PA-INV-V002-010` ran once.
The input and expected result each contained one G/L line (50100, quantity 78,
unit price 13). The agent saved the header and registered it as the outcome.
The header's `PA Task ID` matched the task. The next **Open outcome** action
failed. Task log entry 25 and the matching NST permission event reported:

> TableData 2000000260 Agent Read: System Application
>
> Page Purchase Invoice has to close.

Entry 26 was a runtime-generated `Permission` request. The task paused before
the line was entered. The existing evaluator accepts `Assistance` or
`ReviewRecord`, not `Permission`. It found the matching header with zero
lines. The recorded result was `COMPLETED` / `FAILED`; the task itself did
not complete. Do not treat this as a missing line in the input or fix it by
changing evaluator behavior.

**Likely cause, not proven by an AL stack:** After registration, the nonzero
task ID activates the new `OnAfterGetCurrRecord` check in
[PA Invoice Task](app/Flows/Supervision/PAInvoiceTask.PageExt.al) and
[PA Credit Task](app/Flows/Supervision/PACreditTask.PageExt.al).
[PA Work Item Presentation](app/Flows/Supervision/PAWorkItemPresentation.Codeunit.al)
calls `CanOpenDocumentTask` -> `CanOpenTask` -> `Agent System Permissions.CurrentUserCanUseAgent`.
The last method calls `Agent.Get` for non-admin users. This is a human
navigation check on the agent's own document-open path. Only the invoice
failure has been observed; the credit memo shares the code path.

### Next change and verification

1. Add regression coverage for opening registered invoices and credit memos.
   Use a real agent context for permission evidence. A test with permissions
   disabled or a human assigned the Run role does not prove agent access.
2. Test an early return for `PA Agent Access.IsAgentView()` in the shared
   navigation check, before it reads agent records. Keep the action hidden
   in agent sessions. See [the existing feedback guard](app/Capabilities/Feedback/PAPurchaseDocFeedback.Codeunit.al)
   in `IsAgentDocument`. Preserve human access checks, the posting and send
   guards, and early outcome registration. Do not grant broad Agent table read.
3. Verify the agent can reopen its own outcome and enter lines without a
   permission pause. Authorized people must still be able to open the correct
   task; unauthorized people must not gain task access. If the denial persists,
   capture the failing AL call path before changing permissions.
4. With fresh approval, rerun only `PA-INV-V002-010` from
   `TestScenarios\GranularMetrics\en-US\PA-TS-Metrics-00-en-US.yaml`
   under the internal test app's `.resources` folder. Specify the dataset:
   the `01-W1` copy has the same case name. Check the saved line, task state
   and evaluation separately. Do not retry automatically or expand scope.

## Implementation state

| Task | Checkpoint | Remaining verification |
| --- | --- | --- |
| 1 | `03781c5126` Workflow discovery, activation warnings, sender and self-route guards | Recheck with the actual V2 sender after review and with explicit self-routing. |
| 2, 2a | `bbafe02f0f`, `d67a23993c`, `da259d203d` Independent company/vendor setup, vendor lifecycle, standard merge safeguards, navigation tests | Verify live V2 read-only access and inheritance. |
| 3 | `7b2d254a73` Live request classification and posting/send protection | Verify both actions during and after real review, help and permission pauses, including ordinary posting users. |
| 4 | `3eb793599f` Task ID association, upgrade, calculated waiting views and card navigation | Resolve the permission failure and the two issues below. |
| 5 | `3f307fd915` Setup access on the V2 role center and read-only document facts | Verify the real V2 profile and native Send action on both cards. |
| 5a, 6, 7 | Not implemented | Baselines, isolated approval suite, prompt, telemetry, rejection delivery and acceptance. |

Two Task 4 issues remain separate from the invoice-open failure:

- **Ownership:** One task can have only one Present step, but multiple work
  items can reference one document. [PA Work Item](app/Entities/WorkItem/PAWorkItem.Codeunit.al)
  checks all matches in `LoadWaitingOutcome`, while `RefreshDocumentAssociation`
  and `LoadByOutcome` select the last match. Enforce one active owner. Cover
  existing duplicates, reassignment, copying, deletion and upgrade. A newer
  completed task must not hide an older waiting request. Views, navigation and
  guards must agree without storing a copy of the attention state.
- **Posting users:** Platform task access checks are separate from table
  permissions. Verify a supported way to enforce the guard without exposing
  task contents. Missing access is not proof that no request exists. Verify
  the restriction clears when the request closes.

## Verification and environment notes

- Last W1 unit run: **80 passed, 0 failed, 0 skipped** across 133703, 133722,
  133723, 133735, 133736, 133737, 133738 and 133739. These results do not
  establish live agent behavior. [Approval facts](app/Flows/Execution/AgentWorkspace/PAApprovalFacts.Page.al)
  copies lines before discounting and calls `SumPurchLines2` and
  `SumPurchLinesTemp`. Calling `GetPurchLines` directly changed an item-charge
  row and rounded before discounting. Keep both regression tests.
- Use the Agents checkout's verified dispatch session and `/bc-al-mcp` for
  W1. Build the app, restart AL to refresh symbols, publish the built app,
  then build and publish the tests before running them. The previous local
  server had a higher app version and additional Business Skills schema.
  Verification used a local-only compatibility build, not a clean install of
  this branch. Inspect installed versions before publishing. Keep unrelated
  changes out of commits; do not force a destructive schema sync.
- Use `/bc-ai-tests` for AI evaluations only. Obtain approval for the exact
  scope, shared credits and an exclusive disposable company before a run.
  Keep NAV and NAV2 untouched. Use automated checks, not manual web testing
  or assertions on exact AI-generated wording.
- The prior full PA-V2M run was interrupted and recovered, **not a baseline**.
  The later smoke run cleaned up its temporary line and inputs. On the original
  machine, find the case in `TestResults\LocalAI\run-*.history.json` and
  inspect the matching `run-*.json`. The archive is local, not in Git.
  Do not assume a new session has access to it or that the failed task resumed.
- Before changing the internal harness or prompt, capture comparable existing
  suite results. The installed harness differed from the parent checkout.
  Preserve existing scoring, inputs and schedules. Named selection for
  `PA-TINY` and `PA-V2A` appended `.yaml` to names already ending in `.yaml`;
  resolve this without editing the original suites or broadening a named run.

## Release boundary

Keep review and send decisions in the V2 prompt. Use the Buy-from vendor.
A blank vendor experience inherits **both** current company values. An
explicit automatic setting with zero has no cap. Only an amount strictly
above a positive cap triggers review; use the document's own net LCY
magnitude. Never approve, post or pay. Ship sending and rejection handling
together only after the approved acceptance checks. Report Passed, Failed
and Incomplete separately; missing evidence never counts as a pass.
