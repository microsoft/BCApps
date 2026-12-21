# Workspace analyzer evals

This app runs the **production** turn analyzer against 18 synthetic, labeled cases using real native Workspaces. It is not a mocked provider and must be run separately from deterministic regression tests.

## Provision and run

1. Provision matching native Workspace symbols/runtime, platform admission, and supported Copilot Service access in the approved validation environment.
2. Install the updated **AI Test Toolkit**, **Library Assert**, and **AI Test Toolkit Evals** apps. Build groups mark the eval app publish-only; publication alone does not install/register the suite.
3. Assign the normal toolkit permissions and, where needed, `AIT Analysis Evals`. An administrator enables **AI Evaluation Analysis Setup** with `AIT Analysis Admin`.
4. On initial per-company installation, the app imports `.resources\AnalysisCases.yaml` and `.resources\configuration\AnalysisEvals.xml`. This creates manual suite **AITANALYZE**, codeunit **149070**, runner **130451**, and feature **Workspace**.
5. Open **AI Eval Suite**, select **AITANALYZE**, and run it. Use the existing **Run batch** action for repeated baselines.

An upgrade does not rerun the install trigger. When updating fixtures in an existing environment, use the normal dataset/suite import APIs (`AIT AL Test Suite Mgt.ImportTestInputs` and `ImportAITestSuite`) or the toolkit import UI with those files. Review existing suite ownership/settings before replacing imported definitions.

Once the app, dataset, suite, setup, and native prerequisites are provisioned in the NAV gate environment, its existing AI-eval command can target this suite:

```powershell
Submit-NavAIEvalsJob -TestSuites @("AITANALYZE") -MaxLinesPerBucketRatio 1 -DisableFailFast
```

This is a NAV-environment command, not a standalone BCApps build command. Live evals are excluded from ordinary country CI test discovery and do not run automatically merely because the project is registered.

## Cases and grading

The cases cover expected/actual match and mismatch, legacy answer wrappers with copied ground truth, missing/excluded comparison inputs, disabled comparison with included mismatching data, 50 distinct orders versus 50 openings of 47 orders, multipart versions of both counts, read-only navigation, customer create/modify/delete, missing boundaries, redacted actions, prior-turn context, and commands embedded in evidence.

Each YAML entry separates `analysis_case` from the outer `expected_data` grading oracle. Only `analysis_case` is supplied to production analysis. The oracle marker is checked against the persisted request. There is no top-level `ai_analysis` section, so the harness does not recursively analyze itself.

Navigation traces are generated in the same export-shaped JSON used by the collector. Multipart cases add bounded synthetic whitespace fields so the request exceeds one context file; all 50 action identities remain meaningful evidence. The two multipart outcomes help detect omission of later pieces.

The deterministic grader requires completed processing, the labeled overall verdict, reserved comparison verdicts when applicable, known offending-step references, and a recommendation on the clear fixable example. The production parser checks schema, references, and overall consistency. Arbitrary generated check names and exact prose are not graded.

Normal eval output records the analysis/workspace/message IDs, contract/prompt versions, duration, processing status, raw response/error, verdict agreement, and false-pass flag. Execution errors are not scored as successful quality judgments. Full persisted requests retain the exact prompt for comparison between runs; no unsupported model/token/cost metadata is invented.

Acceptance requires all labeled verdicts, valid referenced evidence, and no false passes on explicit modification/count violations. Recommendation usefulness still requires human review; a nonempty string alone does not establish a good fix. Inspect recommendations for relevance to the cited action and absence of invented code locations.

## Execution status

The fixtures and harness are provided for execution in the Workspace-enabled validation environment. No live analyzer baseline is claimed by this implementation; AL compilation, regression execution, and these real model calls have not been performed locally.
