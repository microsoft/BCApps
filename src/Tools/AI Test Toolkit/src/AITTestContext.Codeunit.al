// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.TestTools.AITestToolkit;
using System.TestTools.TestRunner;

/// <summary>
/// Exposes functions that can be used by the AI evals.
/// </summary>
codeunit 149044 "AIT Test Context"
{
    /// <summary>
    /// Sets to next turn.
    /// </summary>
    /// <returns>True if another turn exists</returns>
    procedure NextTurn(): Boolean
    begin
        exit(AITTestContextImpl.NextTurn());
    end;

    /// <summary>
    /// Gets the current turn. Turns start from turn 0.
    /// </summary>
    /// <returns>The current turn number.</returns>
    procedure GetCurrentTurn(): Integer
    begin
        exit(AITTestContextImpl.GetCurrentTurn());
    end;

    /// <summary>
    /// Returns the Test Input value as Test Input Json Codeunit from the input dataset for the current iteration.
    /// </summary>
    /// <returns>Test Input Json for the current eval.</returns>
    procedure GetInput(): Codeunit "Test Input Json"
    begin
        exit(AITTestContextImpl.GetInput());
    end;

    /// <summary>
    /// Get the turn setup from the input dataset for the current iteration.
    /// </summary>
    /// <returns>A Test Input Json codeunit for the turn_setup element.</returns>
    procedure GetTurnSetup(): Codeunit "Test Input Json"
    begin
        exit(AITTestContextImpl.GetTurnSetup());
    end;

    /// <summary>
    /// Tries to get the turn setup from the input dataset for the current iteration.
    /// </summary>
    /// <param name="TurnSetup">Returns the turn_setup Test Input Json codeunit when the element exists.</param>
    /// <returns>True if the turn_setup element exists for the current turn; false otherwise.</returns>
    procedure GetTurnSetup(var TurnSetup: Codeunit "Test Input Json"): Boolean
    begin
        exit(AITTestContextImpl.GetTurnSetup(TurnSetup));
    end;

    /// <summary>
    /// Get the Test Setup from the input dataset for the current iteration using the legacy 'test_setup' element.
    /// Retained for backward compatibility with datasets that have not migrated to 'turn_setup' — new code should use <see cref="GetTurnSetup"/>.
    /// </summary>
    /// <returns>A Test Input Json codeunit for the test_setup element.</returns>
    procedure GetTestSetup(): Codeunit "Test Input Json"
    begin
        exit(AITTestContextImpl.GetTestSetup());
    end;

    /// <summary>
    /// Get the Context from the input dataset for the current iteration.
    /// </summary>
    /// <returns>A Test Input Json codeunit for the context element.</returns>
    procedure GetContext(): Codeunit "Test Input Json"
    begin
        exit(AITTestContextImpl.GetContext());
    end;

    /// <summary>
    /// Get the Query from the input dataset for the current iteration.
    /// The query represents the input to the AI agent or evaluation.
    /// The 'question' element is also supported for backward compatibility, the 'query' syntax is recommended.
    /// </summary>
    /// <returns>A Test Input Json codeunit for the query element.</returns>
    procedure GetQuery(): Codeunit "Test Input Json"
    begin
        exit(AITTestContextImpl.GetQuery());
    end;

#if not CLEAN29
    /// <summary>
    /// Get the Question from the input dataset for the current iteration.
    /// </summary>
    /// <returns>A Test Input Json codeunit for the question/query element.</returns>
    [Obsolete('Use GetQuery() instead.', '29.0')]
    procedure GetQuestion(): Codeunit "Test Input Json"
    begin
        exit(AITTestContextImpl.GetQuery());
    end;
#endif

    /// <summary>
    /// Get the Ground Truth from the input dataset for the current iteration.
    /// </summary>
    /// <returns>A Test Input Json codeunit for the ground_truth element.</returns>
    procedure GetGroundTruth(): Codeunit "Test Input Json"
    begin
        exit(AITTestContextImpl.GetGroundTruth());
    end;

    /// <summary>
    /// Get the Expected Data value as text from the input dataset for the current iteration.
    /// Expected data is used for internal validation if the eval was successful.
    /// </summary>
    /// <returns>Test Input Json for the expected data</returns>
    procedure GetExpectedData(): Codeunit "Test Input Json"
    begin
        exit(AITTestContextImpl.GetExpectedData());
    end;

    /// <summary>
    /// Gets the continue on failure flag for the current turn.
    /// If the flag is not set in the test input, it defaults to false.
    /// </summary>
    /// <returns>True if the eval should continue on failure, false otherwise.</returns>
    procedure GetCanContinueOnFailure(): Boolean
    begin
        exit(AITTestContextImpl.GetCanContinueOnFailure());
    end;

    /// <summary>
    /// Sets the answer for a question and answer evaluation.
    /// This will also copy the context, question and ground truth to the output dataset.
    /// </summary>
    /// <param name="Answer">The answer as text.</param>
    procedure SetAnswerForQnAEvaluation(Answer: Text)
    begin
        AITTestContextImpl.SetAnswerForQnAEvaluation(Answer);
    end;

    /// <summary>
    /// Sets the query and respone for a single-turn evaluation.
    /// Optionally, a context can be provided.
    /// </summary>
    /// <param name="Query">The query as text.</param>
    /// <param name="Response">The response as text.</param>
    /// <param name="Context">The context as text.</param>
    procedure SetQueryResponse(Query: Text; Response: Text; Context: Text)
    begin
        AITTestContextImpl.SetQueryResponse(Query, Response, Context);
    end;

    /// <summary>
    /// Sets the query and response for a single-turn evaluation.
    /// </summary>
    /// <param name="Query">The query as text.</param>
    /// <param name="Response">The response as text.</param>
    procedure SetQueryResponse(Query: Text; Response: Text)
    begin
        AITTestContextImpl.SetQueryResponse(Query, Response, '');
    end;

    /// <summary>
    /// Adds a message to the current eval iteration.
    /// This is used for multi-turn evals to add messages to the output.
    /// </summary>
    /// <param name="Content">The content of the message.</param>
    /// <param name="Role">The role of the message (e.g., 'user', 'assistant').</param>
    /// <param name="Context">The context of the message.</param>
    procedure AddMessage(Content: Text; Role: Text; Context: Text)
    begin
        AITTestContextImpl.AddMessage(Content, Role, Context);
    end;

    /// <summary>
    /// Adds a message to the current eval iteration.
    /// This is used for multi-turn evals to add messages to the output.
    /// </summary>
    /// <param name="Content">The content of the message.</param>
    /// <param name="Role">The role of the message (e.g., 'user', 'assistant').</param>
    procedure AddMessage(Content: Text; Role: Text)
    begin
        AITTestContextImpl.AddMessage(Content, Role, '');
    end;

    /// <summary>
    /// Sets the test output for the current iteration.
    /// </summary>
    /// <param name="TestOutputJson">The test output.</param>
    procedure SetTestOutput(TestOutputJson: Codeunit "Test Output Json")
    begin
        AITTestContextImpl.SetTestOutput(TestOutputJson);
    end;

    /// <summary>
    /// Sets the test output for the current iteration.
    /// </summary>
    /// <param name="TestOutputText">The test output as text.</param>
    procedure SetTestOutput(TestOutputText: Text)
    begin
        AITTestContextImpl.SetTestOutput(TestOutputText);
    end;

    /// <summary>
    /// Sets the test output for the current iteration.
    /// </summary>
    /// <param name="Context">The context as text.</param>
    /// <param name="Question">The question as text.</param>
    /// <param name="Answer">The answer as text.</param>
    procedure SetTestOutput(Context: Text; Question: Text; Answer: Text)
    begin
        AITTestContextImpl.SetTestOutput(Context, Question, Answer);
    end;

    /// <summary>
    /// Sets the test metric for the output dataset.
    /// </summary>
    /// <param name="TestMetric">The test metric as text.</param>
    procedure SetTestMetric(TestMetric: Text)
    begin
        AITTestContextImpl.SetTestMetric(TestMetric);
    end;

    /// <summary>
    /// Sets the accuracy of the eval.
    /// </summary>
    /// <param name="Accuracy">The accuracy as a decimal between 0 and 1.</param>
    procedure SetAccuracy(Accuracy: Decimal)
    begin
        AITTestContextImpl.SetAccuracy(Accuracy);
    end;

    /// <summary>
    /// Sets a named quality score for the current eval. The score is stored with the eval's log entry, shown in the toolkit and exported with the results.
    /// Scores are kept even if the eval fails afterwards, so set them before asserting.
    /// </summary>
    /// <param name="Name">The name of the score, for example 'Precision'. Setting the same name again replaces the value.</param>
    /// <param name="Value">The score as a decimal between 0 and 1.</param>
    procedure SetScore(Name: Text; Value: Decimal)
    begin
        AITTestContextImpl.SetScore(Name, Value);
    end;

    /// <summary>
    /// Sets the main quality score of the current eval. It works like SetScore and also marks the score as the core score, which the toolkit averages per eval line.
    /// An eval has at most one core score; setting another one replaces the mark.
    /// </summary>
    /// <param name="Name">The name of the score, for example 'MatchRate'.</param>
    /// <param name="Value">The score as a decimal between 0 and 1.</param>
    procedure SetCoreScore(Name: Text; Value: Decimal)
    begin
        AITTestContextImpl.SetCoreScore(Name, Value);
    end;

    /// <summary>
    /// Sets a named numeric metric for the current eval, such as a count or a duration. Metrics have no fixed range.
    /// </summary>
    /// <param name="Name">The name of the metric. Setting the same name again replaces the value.</param>
    /// <param name="Value">The value of the metric.</param>
    procedure SetMetric(Name: Text; Value: Decimal)
    begin
        AITTestContextImpl.SetMetric(Name, Value);
    end;

    /// <summary>
    /// Sets a named tag for the current eval, so results can be segmented, for example by document type.
    /// </summary>
    /// <param name="Name">The name of the tag. Setting the same name again replaces the value.</param>
    /// <param name="Value">The value of the tag.</param>
    procedure SetTag(Name: Text; Value: Text)
    begin
        AITTestContextImpl.SetTag(Name, Value);
    end;

    /// <summary>
    /// Gets the AITTestSuite associated with the run.
    /// </summary>
    /// <param name="AITTestSuite">AITTestSuite associated with the run.</param>
    procedure GetAITTestSuite(var AITTestSuite: Record "AIT Test Suite")
    begin
        AITTestContextImpl.GetAITTestSuite(AITTestSuite);
    end;

    /// <summary>
    /// Sets the token consumption for the method line run. Useful if external calls are made outside of AI toolkit.
    /// </summary>
    /// <param name="TokensUsed">Number of tokens used externally.</param>
    procedure SetTokenConsumption(TokensUsed: Integer)
    begin
        AITTestContextImpl.SetTokenConsumption(TokensUsed);
    end;

    /// <summary>
    /// Gets the per-suite setup data as a Test Input Json.
    /// The consuming test app must have imported a YAML file with the suite_setup token.
    /// </summary>
    /// <returns>Test Input Json containing the suite setup data.</returns>
    procedure GetEvalSuiteSetupDataInput(): Codeunit "Test Input Json"
    begin
        exit(AITTestContextImpl.GetEvalSuiteSetupDataInput());
    end;

    /// <summary>
    /// Marks the per-suite setup as completed on the test suite record.
    /// Call this after your suite setup logic has finished successfully.
    /// </summary>
    procedure SetEvalSuiteSetupCompleted()
    begin
        AITTestContextImpl.SetEvalSuiteSetupCompleted();
    end;

    /// <summary>
    /// Checks if the per-suite setup has been marked as done on the test suite record.
    /// </summary>
    /// <returns>True if suite setup has been executed.</returns>
    procedure IsSuiteSetupDone(): Boolean
    begin
        exit(AITTestContextImpl.IsSuiteSetupDone());
    end;

    /// <summary>
    /// Integration event that is raised after an eval run is completed.
    /// </summary>
    /// <param name="Code">The code of the eval run.</param>
    /// <param name="Version">The version of the eval run.</param>
    /// <param name="Tag">The tag of the eval run.</param>
    [IntegrationEvent(false, false)]
    internal procedure OnAfterRunComplete(Code: Code[10]; Version: Integer; Tag: Text[20])
    begin
    end;

    var
        AITTestContextImpl: Codeunit "AIT Test Context Impl.";
}