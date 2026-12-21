// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.TestTools.AITestToolkit.Tests;

using System.TestLibraries.Utilities;
using System.TestTools.AITestToolkit;
using System.Utilities;

codeunit 149062 "AIT Analysis Lifecycle Tests"
{
    Subtype = Test;
    TestPermissions = Disabled;
    RequiredTestIsolation = Disabled;

    [Test]
    procedure UnconfiguredTurnDoesNotCallWorkspace()
    var
        Analysis: Record "AIT Turn Analysis";
        Context: Codeunit "AIT Analysis Context";
        Fake: Codeunit "AIT Analysis Fake Workspace";
        Input: JsonToken;
        HasAnalysis: Boolean;
    begin
        Input.ReadFrom('{"expected_data":1}');
        Context.Initialize(Input);
        BindSubscription(Fake);
        Context.CaptureOutput('not JSON, but analysis is disabled');
        Context.CompleteTurn();
        HasAnalysis := Context.GetAnalysis(Analysis);
        UnbindSubscription(Fake);
        Clear(Input);
        Context.Initialize(Input);
        Assert.AreEqual(0, Fake.GetCallCount(), 'Absent configuration must not invoke the provider.');
        Assert.IsFalse(HasAnalysis, 'Do not persist an analysis for an unconfigured turn.');
    end;

    [Test]
    [HandlerFunctions('AnalysisNotification')]
    procedure ReanalysisKeepsEarlierCompletedJudgment()
    var
        First: Record "AIT Turn Analysis";
        Second: Record "AIT Turn Analysis";
        Analysis: Record "AIT Turn Analysis";
        Finding: Record "AIT Analysis Finding";
        Management: Codeunit "AIT Turn Analysis Mgt.";
        Fake: Codeunit "AIT Analysis Fake Workspace";
        Configuration: JsonObject;
        Evidence: JsonObject;
        Response: JsonObject;
        ExecutionID: Guid;
        CountBeforeCleanup: Integer;
        FindingCount: Integer;
    begin
        ExecutionID := CreateGuid();
        Evidence.ReadFrom('{"expected_data":{"count":50},"actual_data":{"count":47}}');
        Response.ReadFrom('{"result":"fail","reason":"Count mismatch.","checks":[{"name":"expected_actual","result":"fail","reason":"47 instead of 50.","evidence":[{"source":"actual_data","path":"$.count"}],"recommendation":null}]}');
        Fake.SetResponse(Response);
        BindSubscription(Fake);
        Management.Analyze(Configuration, Evidence, ExecutionID, 1, First);
        Clear(Response);
        Fake.SetResponse(Response);
        Management.Reanalyze(First, Second);
        UnbindSubscription(Fake);
        First.Get(First.ID);
        First.CalcFields("Latest Attempt", "Latest Completed Attempt");
        Second.Get(Second.ID);
        Finding.SetRange("Analysis ID", First.ID);
        FindingCount := Finding.Count();
        Analysis.SetRange("Execution ID", ExecutionID);
        CountBeforeCleanup := Analysis.Count();
        Analysis.DeleteAll(true);
        Commit();
        Assert.AreEqual(2, CountBeforeCleanup, 'Reanalysis creates a new history entry.');
        Assert.AreEqual(1, FindingCount, 'Findings are independently persisted.');
        Assert.AreEqual(First.Status::Completed, First.Status, 'A failed judgment is still completed processing.');
        Assert.AreEqual(First.Result::Fail, First.Result, 'Do not overwrite the first judgment.');
        Assert.AreEqual(2, Second."Attempt No.", 'Attempts are explicitly sequenced.');
        Assert.AreEqual(Second.Status::Error, Second.Status, 'A failed reanalysis must not erase the first judgment.');
        Assert.AreEqual(2, First."Latest Attempt", 'The latest attempt includes processing errors.');
        Assert.AreEqual(1, First."Latest Completed Attempt", 'Keep the earlier completed result discoverable.');
        Assert.IsTrue(Finding.IsEmpty(), 'Deleting an attempt removes its findings.');
    end;

    [Test]
    procedure FailedTurnIsAnalyzedOnceAndLinkedToItsFinalLog()
    var
        Analysis: Record "AIT Turn Analysis";
        LogEntry: Record "AIT Log Entry" temporary;
        Context: Codeunit "AIT Analysis Context";
        SuiteManagement: Codeunit "AIT AL Test Suite Mgt";
        Fake: Codeunit "AIT Analysis Fake Workspace";
        Input: JsonToken;
        Response: JsonObject;
        Request: JsonObject;
        DidAnalyze: Boolean;
        DidAnalyzeAgain: Boolean;
    begin
        Input.ReadFrom('{"expected_data":{"count":50},"ai_analysis":{}}');
        Response.ReadFrom('{"result":"fail","reason":"Mismatch.","checks":[{"name":"expected_actual","result":"fail","reason":"47 instead of 50.","evidence":[{"source":"actual_data","path":"$.count"}],"recommendation":null}]}');
        Fake.SetResponse(Response);
        BindSubscription(Fake);
        Context.Initialize(Input);
        Context.CaptureOutput('{"count":47}');
        DidAnalyze := Context.CompleteFailedOrLastTurn('Original AL assertion');
        DidAnalyzeAgain := Context.CompleteFailedOrLastTurn('Original AL assertion');
        Context.GetAnalysis(Analysis);
        LogEntry."Entry No." := -1;
        LogEntry."Original Operation" := SuiteManagement.GetDefaultRunProcedureOperationLbl();
        LogEntry.Version := 7;
        LogEntry.Tag := 'historical';
        Context.LinkLog(LogEntry);
        UnbindSubscription(Fake);
        Clear(Input);
        Context.Initialize(Input);
        Analysis.Get(Analysis.ID);
        Request := Analysis.GetRequest();
        Analysis.Delete(true);
        Commit();
        Assert.IsTrue(DidAnalyze, 'Analyze an exceptional turn after output capture.');
        Assert.IsFalse(DidAnalyzeAgain, 'The completion fallback must not submit twice.');
        Assert.AreEqual(1, Fake.GetCallCount(), 'Invoke the provider once.');
        Assert.AreEqual('Original AL assertion', Request.GetText('execution_error'), 'Preserve the original failure as evidence.');
        Assert.AreEqual(-1, Analysis."Log Entry No.", 'Link to the eventual evaluation log.');
        Assert.AreEqual(7, Analysis.Version, 'Retain the historical version for UI filtering.');
    end;

    [Test]
    [HandlerFunctions('AnalysisNotification')]
    procedure InvalidResponsePersistsAnErrorNotAQualityFailure()
    var
        Analysis: Record "AIT Turn Analysis";
        Management: Codeunit "AIT Turn Analysis Mgt.";
        Fake: Codeunit "AIT Analysis Fake Workspace";
        Configuration: JsonObject;
        Evidence: JsonObject;
        InvalidResponse: JsonObject;
        ErrorText: Text;
    begin
        Fake.SetResponse(InvalidResponse);
        BindSubscription(Fake);
        Management.Analyze(Configuration, Evidence, CreateGuid(), 1, Analysis);
        UnbindSubscription(Fake);
        Analysis.Get(Analysis.ID);
        ErrorText := Analysis.GetErrorDetails();
        Analysis.Delete(true);
        Commit();
        Assert.AreEqual(Analysis.Status::Error, Analysis.Status, 'Persist parser failure.');
        Assert.AreEqual(Analysis.Result::"Not Analyzed", Analysis.Result, 'A parser error is not a failing AI judgment.');
        Assert.IsTrue(ErrorText <> '', 'Keep diagnostics after the failing execution has rolled back.');
    end;

    [Test]
    [HandlerFunctions('AnalysisNotification')]
    procedure EmptyAlErrorStillCompletesAsProcessingError()
    var
        Analysis: Record "AIT Turn Analysis";
        Management: Codeunit "AIT Turn Analysis Mgt.";
        Fake: Codeunit "AIT Analysis Fake Workspace";
        Configuration: JsonObject;
        Evidence: JsonObject;
        ErrorText: Text;
    begin
        Fake.SetFailureWithoutMessage();
        BindSubscription(Fake);
        Management.Analyze(Configuration, Evidence, CreateGuid(), 1, Analysis);
        UnbindSubscription(Fake);
        ErrorText := Analysis.GetErrorDetails();
        Analysis.Delete(true);
        Commit();
        Assert.AreEqual(Analysis.Status::Error, Analysis.Status, 'A silent AL termination must not leave a running attempt.');
        Assert.IsTrue(ErrorText <> '', 'Supply an explicit diagnostic when AL does not return one.');
    end;

    [Test]
    procedure MalformedResponseIsRetainedWithoutParsing()
    var
        Analysis: Record "AIT Turn Analysis" temporary;
        TempBlob: Codeunit "Temp Blob";
        Destination: OutStream;
        Source: InStream;
    begin
        Analysis.ID := CreateGuid();
        Analysis.Insert();
        TempBlob.CreateOutStream(Destination, TextEncoding::UTF8);
        Destination.WriteText('not valid JSON');
        TempBlob.CreateInStream(Source, TextEncoding::UTF8);
        Analysis.SetRawResponse(Source);
        Analysis.Modify();
        Assert.AreEqual('not valid JSON', Analysis.GetRawResponse(), 'Diagnostics must remain readable even when JSON parsing fails.');
        asserterror Analysis.GetResponse();
    end;

    [Test]
    [HandlerFunctions('AnalysisNotification')]
    procedure InvalidConfigurationPersistsErrorWithoutCallingProvider()
    var
        Analysis: Record "AIT Turn Analysis";
        Finding: Record "AIT Analysis Finding";
        Management: Codeunit "AIT Turn Analysis Mgt.";
        Fake: Codeunit "AIT Analysis Fake Workspace";
        Configuration: JsonObject;
        Evidence: JsonObject;
        ErrorText: Text;
        FindingCount: Integer;
    begin
        Configuration.ReadFrom('{"include":{"steps":1}}');
        BindSubscription(Fake);
        Management.Analyze(Configuration, Evidence, CreateGuid(), 1, Analysis);
        UnbindSubscription(Fake);
        Analysis.Get(Analysis.ID);
        ErrorText := Analysis.GetErrorDetails();
        Finding.SetRange("Analysis ID", Analysis.ID);
        FindingCount := Finding.Count();
        CleanupExecution(Analysis."Execution ID");
        Assert.AreEqual(0, Fake.GetCallCount(), 'Validate configuration before invoking the provider.');
        Assert.AreEqual(Analysis.Status::Error, Analysis.Status, 'Persist configuration errors for UI diagnosis.');
        Assert.AreEqual(Analysis.Result::"Not Analyzed", Analysis.Result, 'Configuration errors are not quality failures.');
        Assert.IsTrue(ErrorText.Contains('ai_analysis.include.steps'), 'Keep the offending configuration path.');
        Assert.AreEqual(0, FindingCount, 'Do not invent findings for an invalid request.');
    end;

    [Test]
    [HandlerFunctions('AnalysisNotification')]
    procedure CaptureFailureIsPersistedOnceWithoutCallingProvider()
    var
        Analysis: Record "AIT Turn Analysis";
        Context: Codeunit "AIT Analysis Context";
        Fake: Codeunit "AIT Analysis Fake Workspace";
        Input: JsonToken;
        HasAnalysis: Boolean;
        DidAnalyzeAgain: Boolean;
        ErrorText: Text;
    begin
        Input.ReadFrom('{"expected_data":{"count":50},"ai_analysis":{}}');
        Context.Initialize(Input);
        BindSubscription(Fake);
        Context.CaptureOutput('not JSON');
        Context.CompleteTurn();
        HasAnalysis := Context.GetAnalysis(Analysis);
        DidAnalyzeAgain := Context.CompleteFailedOrLastTurn('Original AL failure');
        UnbindSubscription(Fake);
        Clear(Input);
        Context.Initialize(Input);
        Assert.IsTrue(HasAnalysis, 'A capture failure still needs a persisted analysis attempt.');
        Analysis.Get(Analysis.ID);
        ErrorText := Analysis.GetErrorDetails();
        CleanupExecution(Analysis."Execution ID");
        Assert.AreEqual(0, Fake.GetCallCount(), 'Malformed captured output must not reach the provider.');
        Assert.IsFalse(DidAnalyzeAgain, 'Finalization must not repeatedly submit a broken snapshot.');
        Assert.AreEqual(Analysis.Status::Error, Analysis.Status, 'Keep capture errors distinct from judgments.');
        Assert.IsTrue(ErrorText.Contains('captured turn output is not valid JSON'), 'Retain the original capture error.');
    end;

    [Test]
    procedure EachConfiguredTurnCompletesOnceWithItsOwnAttemptSequence()
    var
        First: Record "AIT Turn Analysis";
        Second: Record "AIT Turn Analysis";
        Context: Codeunit "AIT Analysis Context";
        Fake: Codeunit "AIT Analysis Fake Workspace";
        Input: JsonToken;
        FirstRequest: JsonObject;
        SecondRequest: JsonObject;
        HasPreviousTurnAnalysis: Boolean;
    begin
        Input.ReadFrom('{"turns":[{"expected_data":{"count":50},"ai_analysis":{}},{"expected_data":{"count":50},"ai_analysis":{}}]}');
        Context.Initialize(Input);
        Fake.SetResponse(ComparisonResponse('fail'));
        BindSubscription(Fake);
        Context.CaptureOutput('{"count":47}');
        Context.CompleteTurn();
        Context.CompleteTurn();
        Context.GetAnalysis(First);
        Context.StartTurn(2);
        HasPreviousTurnAnalysis := Context.GetAnalysis(Second);
        Context.CaptureOutput('{"count":48}');
        Context.CompleteTurn();
        Context.CompleteTurn();
        Context.GetAnalysis(Second);
        UnbindSubscription(Fake);
        Clear(Input);
        Context.Initialize(Input);
        FirstRequest := First.GetRequest();
        SecondRequest := Second.GetRequest();
        CleanupExecution(First."Execution ID");
        Assert.IsFalse(HasPreviousTurnAnalysis, 'A new turn must not expose the previous turn''s judgment.');
        Assert.AreEqual(2, Fake.GetCallCount(), 'Repeated completion must not duplicate either turn.');
        Assert.AreEqual(First."Execution ID", Second."Execution ID", 'Keep both turns in the same execution.');
        Assert.AreEqual(1, First."Turn No.", 'Persist the first turn identity.');
        Assert.AreEqual(2, Second."Turn No.", 'Persist the second turn identity.');
        Assert.AreEqual(1, First."Attempt No.", 'Start the first turn at attempt one.');
        Assert.AreEqual(1, Second."Attempt No.", 'Sequence attempts per turn, not per execution.');
        Assert.AreEqual(47, FirstRequest.GetObject('actual_data').GetInteger('count'), 'Retain the first turn''s captured output.');
        Assert.AreEqual(48, SecondRequest.GetObject('actual_data').GetInteger('count'), 'Do not reuse the previous turn''s output.');
    end;

    [Test]
    procedure CompletionFallbackDoesNotAnalyzeAnUnusedNextTurn()
    var
        First: Record "AIT Turn Analysis";
        Second: Record "AIT Turn Analysis";
        Context: Codeunit "AIT Analysis Context";
        Fake: Codeunit "AIT Analysis Fake Workspace";
        Input: JsonToken;
        DidAnalyze: Boolean;
        HasAnalysis: Boolean;
    begin
        Input.ReadFrom('{"turns":[{"expected_data":{"count":50},"ai_analysis":{}},{"expected_data":{"count":50},"ai_analysis":{}}]}');
        Context.Initialize(Input);
        Fake.SetResponse(ComparisonResponse('fail'));
        BindSubscription(Fake);
        Context.CaptureOutput('{"count":47}');
        Context.CompleteTurn();
        Context.GetAnalysis(First);
        Context.StartTurn(2);
        DidAnalyze := Context.CompleteFailedOrLastTurn('Failure after advancing from the completed turn');
        HasAnalysis := Context.GetAnalysis(Second);
        UnbindSubscription(Fake);
        Clear(Input);
        Context.Initialize(Input);
        CleanupExecution(First."Execution ID");
        Assert.AreEqual(1, Fake.GetCallCount(), 'Do not analyze a turn that never executed.');
        Assert.IsFalse(DidAnalyze, 'The completion fallback must not manufacture work for the unused next turn.');
        Assert.IsFalse(HasAnalysis, 'No attempt belongs to the unused turn.');
    end;

    [Test]
    procedure SuccessfulReanalysisUsesFrozenSnapshotAndFreshRequestIds()
    var
        First: Record "AIT Turn Analysis";
        Second: Record "AIT Turn Analysis";
        Management: Codeunit "AIT Turn Analysis Mgt.";
        Fake: Codeunit "AIT Analysis Fake Workspace";
        Configuration: JsonObject;
        Evidence: JsonObject;
        Request: JsonObject;
        OriginalRequest: Text;
        ReanalysisRequest: Text;
    begin
        Configuration.ReadFrom('{"instructions":"Check the captured count.","include":{"task_text":false}}');
        Evidence.ReadFrom('{"expected_data":{"count":50},"actual_data":{"count":47},"task_text":"EXCLUDED-TASK"}');
        Fake.SetResponse(ComparisonResponse('inconclusive'));
        BindSubscription(Fake);
        Management.Analyze(Configuration, Evidence, CreateGuid(), 1, First);
        First.Version := 7;
        First.Tag := 'historical';
        First."Test Method Line No." := 20000;
        First.Sensitive := false;
        First.Modify();
        Commit();
        Request := First.GetRequest();
        Request.WriteTo(OriginalRequest);
        Configuration.Replace('instructions', 'Changed instructions must not rewrite history.');
        Evidence.ReadFrom('{"expected_data":{"count":99},"actual_data":{"count":99},"task_text":"LATER-TASK"}');
        Fake.SetResponse(ComparisonResponse('fail'));
        Management.Reanalyze(First, Second);
        UnbindSubscription(Fake);
        First.Get(First.ID);
        First.CalcFields("Latest Attempt", "Latest Completed Attempt");
        Second.Get(Second.ID);
        Request := Second.GetRequest();
        Request.WriteTo(ReanalysisRequest);
        CleanupExecution(First."Execution ID");
        Assert.AreEqual(OriginalRequest, ReanalysisRequest, 'Reanalysis must use the exact projected snapshot and trusted prompt.');
        Assert.IsFalse(ReanalysisRequest.Contains('EXCLUDED-TASK'), 'Reanalysis must not restore an excluded category.');
        Assert.AreEqual(2, Fake.GetCallCount(), 'Explicit reanalysis executes a new invocation.');
        Assert.AreEqual(First.Result::Inconclusive, First.Result, 'Keep the original completed judgment.');
        Assert.AreEqual(Second.Status::Completed, Second.Status, 'A failing quality judgment can be a successful invocation.');
        Assert.AreEqual(Second.Result::Fail, Second.Result, 'Persist the new quality judgment independently.');
        Assert.AreEqual(2, First."Latest Attempt", 'The latest attempt includes the new invocation.');
        Assert.AreEqual(2, First."Latest Completed Attempt", 'Advance the latest completed result on successful reanalysis.');
        Assert.IsTrue(First."Materialization Request ID" <> Second."Materialization Request ID", 'A new attempt must not reuse materialization identity.');
        Assert.IsTrue(First."Message Request ID" <> Second."Message Request ID", 'A new attempt must not reuse message identity.');
        Assert.AreEqual(First.Version, Second.Version, 'Retain historical version metadata.');
        Assert.AreEqual(First.Tag, Second.Tag, 'Retain historical tag metadata.');
        Assert.AreEqual(First."Test Method Line No.", Second."Test Method Line No.", 'Retain the original method line.');
        Assert.AreEqual(First.Sensitive, Second.Sensitive, 'Preserve snapshot sensitivity.');
    end;

    [Test]
    procedure RunningAndUncertainAttemptsRejectDuplicateSubmission()
    var
        First: Record "AIT Turn Analysis";
        Second: Record "AIT Turn Analysis";
        Attempts: Record "AIT Turn Analysis";
        Management: Codeunit "AIT Turn Analysis Mgt.";
        Fake: Codeunit "AIT Analysis Fake Workspace";
        Configuration: JsonObject;
        Evidence: JsonObject;
        RunningError: Text;
        UncertainError: Text;
        AttemptCount: Integer;
    begin
        Evidence.ReadFrom('{"expected_data":{"count":50},"actual_data":{"count":47}}');
        Fake.SetResponse(ComparisonResponse('fail'));
        BindSubscription(Fake);
        Management.Analyze(Configuration, Evidence, CreateGuid(), 1, First);
        First.Status := First.Status::Running;
        First.Modify();
        Commit();
        asserterror Management.Reanalyze(First, Second);
        RunningError := GetLastErrorText();
        First.Get(First.ID);
        First.Status := First.Status::Error;
        First."Workspace May Be Running" := true;
        First.Modify();
        Commit();
        asserterror Management.Analyze(Configuration, Evidence, First."Execution ID", 1, Second);
        UncertainError := GetLastErrorText();
        UnbindSubscription(Fake);
        Attempts.SetRange("Execution ID", First."Execution ID");
        AttemptCount := Attempts.Count();
        First.Get(First.ID);
        First."Workspace May Be Running" := false;
        First.Modify();
        CleanupExecution(First."Execution ID");
        Assert.IsTrue(RunningError.Contains('already has a running analysis'), 'Reject a duplicate while an attempt is running.');
        Assert.IsTrue(UncertainError.Contains('already has a running analysis'), 'An error is not proof native processing stopped.');
        Assert.AreEqual(1, AttemptCount, 'Do not allocate duplicate attempts when the prior submission is unresolved.');
        Assert.AreEqual(1, Fake.GetCallCount(), 'Neither rejected submission may invoke the provider.');
    end;

    [Test]
    procedure RunningAndUncertainAttemptsRetainDiagnosticsUntilSettled()
    var
        Analysis: Record "AIT Turn Analysis";
        Finding: Record "AIT Analysis Finding";
        Management: Codeunit "AIT Turn Analysis Mgt.";
        Fake: Codeunit "AIT Analysis Fake Workspace";
        Configuration: JsonObject;
        Evidence: JsonObject;
        RunningError: Text;
        UncertainError: Text;
        FindingCount: Integer;
    begin
        Evidence.ReadFrom('{"expected_data":{"count":50},"actual_data":{"count":47}}');
        Fake.SetResponse(ComparisonResponse('fail'));
        BindSubscription(Fake);
        Management.Analyze(Configuration, Evidence, CreateGuid(), 1, Analysis);
        UnbindSubscription(Fake);
        Analysis.Status := Analysis.Status::Running;
        Analysis.Modify();
        Commit();
        asserterror Analysis.Delete(true);
        RunningError := GetLastErrorText();
        Analysis.Get(Analysis.ID);
        Analysis.Status := Analysis.Status::Error;
        Analysis."Workspace May Be Running" := true;
        Analysis.Modify();
        Commit();
        asserterror Analysis.Delete(true);
        UncertainError := GetLastErrorText();
        Analysis.Get(Analysis.ID);
        Finding.SetRange("Analysis ID", Analysis.ID);
        FindingCount := Finding.Count();
        Analysis."Workspace May Be Running" := false;
        Analysis.Modify();
        CleanupExecution(Analysis."Execution ID");
        Assert.IsTrue(RunningError.Contains('before deleting its diagnostics'), 'Prevent deleting a running attempt.');
        Assert.IsTrue(UncertainError.Contains('before deleting its diagnostics'), 'Prevent losing reconciliation details while processing may still be active.');
        Assert.AreEqual(1, FindingCount, 'Blocked deletion must not cascade into findings.');
        Assert.IsTrue(Finding.IsEmpty(), 'Once settled, deletion must remove the associated findings.');
    end;

    [Test]
    [HandlerFunctions('AnalysisNotification')]
    procedure InvalidLaterCheckKeepsRawResponseWithoutPartialFindings()
    var
        First: Record "AIT Turn Analysis";
        Second: Record "AIT Turn Analysis";
        Finding: Record "AIT Analysis Finding";
        Management: Codeunit "AIT Turn Analysis Mgt.";
        Fake: Codeunit "AIT Analysis Fake Workspace";
        Configuration: JsonObject;
        Evidence: JsonObject;
        Response: JsonObject;
        BadCheck: JsonObject;
        Checks: JsonArray;
        References: JsonArray;
        CheckToken: JsonToken;
        ExpectedRawResponse: Text;
        ActualRawResponse: Text;
        FirstRawResponse: Text;
        PreservedFirstResponse: Text;
        FirstFindingCount: Integer;
        SecondFindingCount: Integer;
    begin
        Evidence.ReadFrom('{"expected_data":{"count":50},"actual_data":{"count":47}}');
        Response := ComparisonResponse('fail');
        Fake.SetResponse(Response);
        BindSubscription(Fake);
        Management.Analyze(Configuration, Evidence, CreateGuid(), 1, First);
        FirstRawResponse := First.GetRawResponse();
        Checks := Response.GetArray('checks');
        Checks.Get(0, CheckToken);
        BadCheck := CheckToken.AsObject().Clone().AsObject();
        BadCheck.Replace('name', 'additional_check');
        References.ReadFrom('[{"source":"actual_data","path":"$.unavailable_field"}]');
        BadCheck.Replace('evidence', References);
        Checks.Add(BadCheck);
        Response.Replace('checks', Checks);
        Response.WriteTo(ExpectedRawResponse);
        Fake.SetResponse(Response);
        Management.Reanalyze(First, Second);
        UnbindSubscription(Fake);
        First.Get(First.ID);
        First.CalcFields("Latest Completed Attempt");
        Second.Get(Second.ID);
        ActualRawResponse := Second.GetRawResponse();
        PreservedFirstResponse := First.GetRawResponse();
        Finding.SetRange("Analysis ID", First.ID);
        FirstFindingCount := Finding.Count();
        Finding.SetRange("Analysis ID", Second.ID);
        SecondFindingCount := Finding.Count();
        CleanupExecution(First."Execution ID");
        Assert.AreEqual(Second.Status::Error, Second.Status, 'Reject the complete judgment when any check is invalid.');
        Assert.AreEqual(Second.Result::"Not Analyzed", Second.Result, 'Do not expose a partially validated quality result.');
        Assert.AreEqual(ExpectedRawResponse, ActualRawResponse, 'Retain the full invalid response for diagnosis.');
        Assert.AreEqual(FirstRawResponse, PreservedFirstResponse, 'Do not overwrite earlier valid response artifacts.');
        Assert.AreEqual(1, FirstFindingCount, 'Preserve the previous completed findings.');
        Assert.AreEqual(0, SecondFindingCount, 'Do not persist findings from the valid prefix of an invalid response.');
        Assert.AreEqual(1, First."Latest Completed Attempt", 'Do not promote the invalid invocation to the latest completed judgment.');
    end;

    local procedure ComparisonResponse(Result: Text) Response: JsonObject
    var
        Check: JsonObject;
        Checks: JsonArray;
    begin
        Check.ReadFrom('{"name":"expected_actual","result":"fail","reason":"Review of the captured counts.","evidence":[{"source":"actual_data","path":"$.count"}],"recommendation":null}');
        Check.Replace('result', Result);
        Checks.Add(Check);
        Response.Add('result', Result);
        Response.Add('reason', 'Review of the captured counts.');
        Response.Add('checks', Checks);
    end;

    local procedure CleanupExecution(ExecutionID: Guid)
    var
        Analysis: Record "AIT Turn Analysis";
    begin
        Analysis.SetRange("Execution ID", ExecutionID);
        Analysis.DeleteAll(true);
        Commit();
    end;

    [SendNotificationHandler]
    procedure AnalysisNotification(var Notification: Notification): Boolean
    begin
        exit(true);
    end;

    var
        Assert: Codeunit "Library Assert";
}
