// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.TestTools.AITestToolkit;

using System.AI.Workspace;
using System.TestTools.TestRunner;
using System.Utilities;

codeunit 149038 "AIT Turn Analysis Mgt."
{
    TableNo = "AIT Turn Analysis";

    trigger OnRun()
    var
        Setup: Record "AIT Analysis Setup";
        Contract: Codeunit "AIT Analysis Contract";
        Request: JsonObject;
        Response: JsonObject;
        Handled: Boolean;
        Deadline: DateTime;
    begin
        Request := Rec.GetRequest();
        OnExecuteWorkspace(Request, Response, Handled);
        if not Handled then begin
            if not Setup.Get() then
                Error(NotEnabledErr);
            if not Setup.Enabled then
                Error(NotEnabledErr);
            Setup.TestField("Timeout (ms)");
            ExecuteWorkspace(Rec, Setup, Request, Response, Deadline);
        end else begin
            Rec.SetResponse(Response);
            Rec.Modify();
            Commit();
        end;
        Rec.Result := Contract.ValidateResult(Response, Request);
        SaveFindings(Rec, Response);
        if not Handled then
            if CurrentDateTime() > Deadline then
                Error(TimeoutErr, Rec."Workspace ID", Rec."Message ID");
        Rec."Reason Summary" := CopyStr(Response.GetText('reason'), 1, MaxStrLen(Rec."Reason Summary"));
        Rec.Status := Rec.Status::Completed;
        Rec."Workspace May Be Running" := false;
        Rec."Completed At" := CurrentDateTime();
        Rec."Duration (ms)" := Rec."Completed At" - Rec."Started At";
        Rec.Modify();
    end;

    /// <summary>
    /// Analyzes caller-supplied captured evidence synchronously without changing the AL test result.
    /// Native workspace handles remain owned by this app.
    /// </summary>
    procedure Analyze(Configuration: JsonObject; Evidence: JsonObject; ExecutionID: Guid; TurnNo: Integer; var Analysis: Record "AIT Turn Analysis")
    var
        LogEntry: Record "AIT Log Entry";
    begin
        Analyze(Configuration, Evidence, ExecutionID, TurnNo, LogEntry, Analysis);
    end;

    internal procedure Analyze(Configuration: JsonObject; Evidence: JsonObject; ExecutionID: Guid; TurnNo: Integer; LogEntry: Record "AIT Log Entry"; var Analysis: Record "AIT Turn Analysis")
    var
        Request: JsonObject;
        Failure: Text;
    begin
        ClearLastError();
        if not TryBuildRequest(Configuration, Evidence, Request) then begin
            Failure := GetLastErrorText();
            if Failure = '' then
                Failure := NoErrorDetailsErr;
        end;
        CreateAttempt(ExecutionID, TurnNo, Request, Analysis);
        if LogEntry."Entry No." <> 0 then begin
            Analysis.LinkLog(LogEntry);
            Analysis.Modify();
            Commit();
        end;
        if Failure <> '' then begin
            SaveFailure(Analysis, Failure);
            exit;
        end;
        RunAttempt(Analysis);
    end;

    internal procedure PrepareLogAnalysis(LogEntry: Record "AIT Log Entry"; TurnNo: Integer; var Configuration: JsonObject; var Evidence: JsonObject; var ExecutionID: Guid)
    var
        Previous: Record "AIT Turn Analysis";
        Contract: Codeunit "AIT Analysis Contract";
        Input: JsonObject;
        Value: JsonToken;
        Turn: JsonToken;
        Limitations: JsonArray;
        InputText: Text;
        OutputText: Text;
        SingleTurn: Boolean;
    begin
        LogEntry.TestField("Entry No.");
        if TurnNo < 1 then
            Error(HistoricalTurnErr);
        Clear(Configuration);
        Clear(Evidence);
        Previous.SetCurrentKey("Log Entry No.", "Turn No.", "Attempt No.");
        Previous.SetRange("Log Entry No.", LogEntry."Entry No.");
        Previous.SetRange("Turn No.", TurnNo);
        if Previous.FindLast() then begin
            Evidence := Previous.GetRequest();
            if Evidence.Contains('configuration') then begin
                Configuration := Evidence.GetObject('configuration');
                if Evidence.Get('capture_limitations', Value) then
                    Limitations := Value.AsArray();
                foreach Value in Evidence.GetArray('omissions') do
                    Limitations.Add(Value);
                Evidence.Add('limitations', Limitations);
                ExecutionID := Previous."Execution ID";
                exit;
            end;
        end;
        Previous.SetRange("Turn No.");
        if Previous.FindFirst() then
            ExecutionID := Previous."Execution ID"
        else
            ExecutionID := CreateGuid();

        InputText := LogEntry.GetInputBlob();
        if InputText <> '' then
            Input.ReadFrom(InputText);
        SingleTurn := true;
        if Input.Get('turns', Value) then begin
            SingleTurn := Value.AsArray().Count() = 1;
            if not Value.AsArray().Get(TurnNo - 1, Turn) then
                Error(HistoricalTurnErr);
            Input := Turn.AsObject();
        end else
            if TurnNo <> 1 then
                Error(HistoricalTurnErr);
        if Input.Get('ai_analysis', Value) then begin
            Contract.RequireObject(Value, 'ai_analysis');
            Configuration := Value.AsObject();
        end;
        Configuration := Contract.NormalizeConfiguration(Configuration);
        Evidence := Contract.GetAuthoredEvidence(Input, Configuration);
        Limitations.Add('Historical authored input; no resolved placeholder or agent-instruction snapshot was captured.');
        Limitations.Add('No historical step boundaries were captured. Whole-task exports are not attributed to this turn.');
        if SingleTurn then begin
            OutputText := LogEntry.GetOutputBlob();
            if OutputText <> '' then begin
                Value.ReadFrom(OutputText);
                Evidence.Add('actual_data', Value);
            end;
            if LogEntry.Status = LogEntry.Status::Error then
                Evidence.Add('execution_error', LogEntry.GetMessage());
        end else
            Limitations.Add('Historical multi-turn output has no reliable per-turn association and was omitted.');
        Evidence.Add('limitations', Limitations);
    end;

    internal procedure RecordFailure(ExecutionID: Guid; TurnNo: Integer; Failure: Text; var Analysis: Record "AIT Turn Analysis")
    var
        EmptyRequest: JsonObject;
    begin
        CreateAttempt(ExecutionID, TurnNo, EmptyRequest, Analysis);
        SaveFailure(Analysis, Failure);
    end;

    procedure Reanalyze(Previous: Record "AIT Turn Analysis"; var Analysis: Record "AIT Turn Analysis")
    var
        Request: JsonObject;
    begin
        Request := Previous.GetRequest();
        if not Request.Contains('configuration') or not Request.Contains('analyzer_instructions') then
            Error(NoSnapshotErr);
        CreateAttempt(Previous."Execution ID", Previous."Turn No.", Request, Analysis);
        Analysis."Log Entry No." := Previous."Log Entry No.";
        Analysis."Test Suite Code" := Previous."Test Suite Code";
        Analysis."Run ID" := Previous."Run ID";
        Analysis.Version := Previous.Version;
        Analysis.Tag := Previous.Tag;
        Analysis."Test Method Line No." := Previous."Test Method Line No.";
        Analysis."Contract Version" := Previous."Contract Version";
        Analysis."Prompt Version" := Previous."Prompt Version";
        Analysis.Sensitive := Previous.Sensitive;
        Analysis.Modify();
        Commit();
        RunAttempt(Analysis);
    end;

    procedure Retrieve(AnalysisID: Guid)
    var
        Analysis: Record "AIT Turn Analysis";
        Request: JsonObject;
    begin
        Analysis.Get(AnalysisID);
        if Analysis.Status = Analysis.Status::Completed then
            exit;
        if Analysis."Requested By" <> UserSecurityId() then
            Error(OwnerErr);
        Request := Analysis.GetRequest();
        if not Request.Contains('configuration') or not Request.Contains('analyzer_instructions') then
            Error(NoSnapshotErr);
        Analysis.Status := Analysis.Status::Running;
        Analysis.SetErrorDetails('');
        Analysis.Modify();
        Commit();
        // Reconcile the original request when acceptance failed before IDs were returned.
        RunAttempt(Analysis);
    end;

    procedure Inspect(WorkspaceID: Guid)
    var
        Workspace: Codeunit "Workspace";
    begin
        Workspace.Inspect(WorkspaceID);
    end;

    procedure Cancel(AnalysisID: Guid)
    var
        Analysis: Record "AIT Turn Analysis";
        Workspace: Codeunit "Workspace";
        IsTerminal: Boolean;
    begin
        Analysis.Get(AnalysisID);
        Analysis.TestField("Workspace ID");
        if Analysis.Status = Analysis.Status::Completed then
            Error(AlreadyCompletedErr);
        Workspace := Workspace.Load(Analysis."Workspace ID");
        Workspace.CancelProcessing(Analysis."Message ID");
        Commit();
        WaitForCancellation(Workspace, Analysis."Message ID", CurrentDateTime() + 5000, IsTerminal);
        Analysis."Workspace May Be Running" := not IsTerminal;
        SaveFailure(Analysis, CancelledErr);
    end;

    procedure DeleteWorkspace(AnalysisID: Guid)
    var
        Analysis: Record "AIT Turn Analysis";
        Workspace: Codeunit "Workspace";
    begin
        Analysis.Get(AnalysisID);
        if (Analysis.Status = Analysis.Status::Running) or Analysis."Workspace May Be Running" then
            Error(ActiveAttemptErr);
        Analysis.TestField("Workspace ID");
        Workspace := Workspace.Load(Analysis."Workspace ID");
        Workspace.Delete();
        Analysis."Workspace Deleted" := true;
        Analysis."Workspace May Be Running" := false;
        Analysis.Modify();
        Commit();
    end;

    internal procedure GetLogAnalyses(LogEntryNo: Integer) Results: JsonArray
    var
        Analysis: Record "AIT Turn Analysis";
        Item: JsonObject;
    begin
        Analysis.SetCurrentKey("Log Entry No.", "Turn No.", "Attempt No.");
        Analysis.SetRange("Log Entry No.", LogEntryNo);
        if Analysis.FindSet() then
            repeat
                Clear(Item);
                Item.Add('id', Analysis.ID);
                Item.Add('turn', Analysis."Turn No.");
                Item.Add('attempt', Analysis."Attempt No.");
                Item.Add('processing_status', Format(Analysis.Status, 0, 9));
                Item.Add('workspace_id', Analysis."Workspace ID");
                Item.Add('message_id', Analysis."Message ID");
                Item.Add('duration_ms', Analysis."Duration (ms)");
                Item.Add('contract_version', Analysis."Contract Version");
                Item.Add('prompt_version', Analysis."Prompt Version");
                Item.Add('workspace_may_be_running', Analysis."Workspace May Be Running");
                Item.Add('workspace_deleted', Analysis."Workspace Deleted");
                Item.Add('sensitive', Analysis.Sensitive);
                Item.Add('captured_request', Analysis.GetRequest());
                if Analysis.Status = Analysis.Status::Completed then
                    Item.Add('judgment', Analysis.GetResponse())
                else begin
                    Item.Add('error', Analysis.GetErrorDetails());
                    Item.Add('raw_response', Analysis.GetRawResponse());
                end;
                Results.Add(Item);
            until Analysis.Next() = 0;
    end;

    internal procedure GetCoverage(LogEntry: Record "AIT Log Entry"): Text
    var
        Analysis: Record "AIT Turn Analysis";
    begin
        Analysis.SetRange("Log Entry No.", LogEntry."Entry No.");
        exit(GetCoverage(Analysis, LogEntry."No. of Turns"));
    end;

    internal procedure GetHistoryCoverage(SuiteCode: Code[100]; Version: Integer; Tag: Text[20]; LineNo: Integer; ByTag: Boolean): Text
    var
        Analysis: Record "AIT Turn Analysis";
        LogEntry: Record "AIT Log Entry";
        SuiteManagement: Codeunit "AIT AL Test Suite Mgt";
        TotalTurns: Integer;
    begin
        LogEntry.SetRange("Test Suite Code", SuiteCode);
        LogEntry.SetRange("Original Operation", SuiteManagement.GetDefaultRunProcedureOperationLbl());
        Analysis.SetRange("Test Suite Code", SuiteCode);
        Analysis.SetFilter("Log Entry No.", '<>0');
        if ByTag then begin
            LogEntry.SetRange(Tag, Tag);
            Analysis.SetRange(Tag, Tag);
        end else begin
            LogEntry.SetRange(Version, Version);
            Analysis.SetRange(Version, Version);
        end;
        if LineNo <> 0 then begin
            LogEntry.SetRange("Test Method Line No.", LineNo);
            Analysis.SetRange("Test Method Line No.", LineNo);
        end;
        if LogEntry.FindSet() then
            repeat
                TotalTurns += LogEntry."No. of Turns";
            until LogEntry.Next() = 0;
        exit(GetCoverage(Analysis, TotalTurns));
    end;

    local procedure GetCoverage(Analysis: Record "AIT Turn Analysis"; TotalTurns: Integer): Text
    var
        PreviousExecution: Guid;
        PreviousTurn: Integer;
        AnalyzedTurns: Integer;
        Passed: Integer;
        Failed: Integer;
        Inconclusive: Integer;
        Errors: Integer;
    begin
        Analysis.SetCurrentKey("Execution ID", "Turn No.", "Attempt No.");
        Analysis.Ascending(false);
        if Analysis.FindSet() then
            repeat
                if (PreviousExecution <> Analysis."Execution ID") or (PreviousTurn <> Analysis."Turn No.") then begin
                    PreviousExecution := Analysis."Execution ID";
                    PreviousTurn := Analysis."Turn No.";
                    AnalyzedTurns += 1;
                    if Analysis.Status <> Analysis.Status::Completed then
                        Errors += 1
                    else
                        case Analysis.Result of
                            Analysis.Result::Pass:
                                Passed += 1;
                            Analysis.Result::Fail:
                                Failed += 1;
                            Analysis.Result::Inconclusive:
                                Inconclusive += 1;
                        end;
                end;
            until Analysis.Next() = 0;
        exit(StrSubstNo(CoverageLbl, AnalyzedTurns, TotalTurns, Passed, Failed, Inconclusive, Errors));
    end;

    [TryFunction]
    local procedure TryBuildRequest(Configuration: JsonObject; Evidence: JsonObject; var Request: JsonObject)
    var
        Contract: Codeunit "AIT Analysis Contract";
    begin
        Request := Contract.BuildRequest(Configuration, Evidence);
        Request.Add('analyzer_instructions', NavApp.GetResourceAsText('Analysis/Instructions.txt', TextEncoding::UTF8));
    end;

    local procedure CreateAttempt(ExecutionID: Guid; TurnNo: Integer; Request: JsonObject; var Analysis: Record "AIT Turn Analysis")
    var
        Previous: Record "AIT Turn Analysis";
        Suite: Record "AIT Test Suite";
        Iteration: Codeunit "AIT Test Run Iteration";
        AttemptNo: Integer;
    begin
        if IsNullGuid(ExecutionID) or (TurnNo < 1) then
            Error(IdentityErr);
        Previous.LockTable();
        Previous.SetCurrentKey("Execution ID", "Turn No.", "Attempt No.");
        Previous.SetRange("Execution ID", ExecutionID);
        Previous.SetRange("Turn No.", TurnNo);
        Previous.SetRange(Status, Previous.Status::Running);
        if not Previous.IsEmpty() then
            Error(ActiveAttemptErr);
        Previous.SetRange(Status);
        Previous.SetRange("Workspace May Be Running", true);
        if not Previous.IsEmpty() then
            Error(ActiveAttemptErr);
        Previous.SetRange("Workspace May Be Running");
        if Previous.FindLast() then
            AttemptNo := Previous."Attempt No.";
        Clear(Analysis);
        Analysis.Init();
        Analysis.ID := CreateGuid();
        Analysis."Execution ID" := ExecutionID;
        Analysis."Turn No." := TurnNo;
        Analysis."Attempt No." := AttemptNo + 1;
        Analysis."Started At" := CurrentDateTime();
        Analysis."Requested By" := UserSecurityId();
        Analysis."Materialization Request ID" := CreateGuid();
        Analysis."Message Request ID" := CreateGuid();
        Analysis."Contract Version" := 1;
        Analysis."Prompt Version" := 1;
        Iteration.GetAITTestSuite(Suite);
        Analysis."Test Suite Code" := Suite.Code;
        Analysis."Run ID" := Suite.RunID;
        Analysis.SetRequest(Request);
        Analysis.Insert();
        Commit();
    end;

    local procedure RunAttempt(var Analysis: Record "AIT Turn Analysis")
    var
        AnalysisID: Guid;
        Failure: Text;
    begin
        AnalysisID := Analysis.ID;
        ClearLastError();
        if not Codeunit.Run(Codeunit::"AIT Turn Analysis Mgt.", Analysis) then begin
            Failure := GetLastErrorText();
            if Failure = '' then
                Failure := NoErrorDetailsErr;
        end;
        Analysis.Get(AnalysisID);
        if Failure <> '' then
            SaveFailure(Analysis, Failure);
    end;

    local procedure SaveFailure(var Analysis: Record "AIT Turn Analysis"; Failure: Text)
    var
        FailureNotification: Notification;
        Dimensions: Dictionary of [Text, Text];
    begin
        Analysis.Status := Analysis.Status::Error;
        Analysis.Result := Analysis.Result::"Not Analyzed";
        Analysis.SetErrorDetails(Failure);
        Analysis."Completed At" := CurrentDateTime();
        Analysis."Duration (ms)" := Analysis."Completed At" - Analysis."Started At";
        Analysis.Modify();
        Commit();
        Dimensions.Add('AnalysisId', Format(Analysis.ID, 0, 4));
        Session.LogMessage('AITAN001', AnalysisFailedMsg, Verbosity::Error, DataClassification::SystemMetadata, TelemetryScope::ExtensionPublisher, Dimensions);
        if GuiAllowed() then begin
            FailureNotification.Message(AnalysisFailedMsg);
            FailureNotification.Send();
        end;
    end;

    local procedure ExecuteWorkspace(var Analysis: Record "AIT Turn Analysis"; Setup: Record "AIT Analysis Setup"; Request: JsonObject; var Response: JsonObject; var Deadline: DateTime)
    var
        Definition: Codeunit "Workspace Definition";
        Workspace: Codeunit "Workspace";
        Processing: Codeunit "Workspace Processing Info";
        WorkingFile: Codeunit "Workspace Working File";
        Content: InStream;
        WorkDeadline: DateTime;
        IsTerminal: Boolean;
        TimedOut: Boolean;
    begin
        Deadline := CurrentDateTime() + Setup."Timeout (ms)";
        WorkDeadline := Deadline - 5000;
        if IsNullGuid(Analysis."Workspace ID") then begin
            BuildDefinition(Analysis, Setup, Request, Definition);
            Workspace := Workspace.Create(Definition, Analysis."Materialization Request ID");
            Analysis."Message ID" := Workspace.SendMessage(SubmitPromptLbl, Analysis."Message Request ID");
            Analysis."Workspace ID" := Workspace.GetId();
            Analysis."Workspace May Be Running" := true;
            Analysis.Modify();
            Commit();
        end else
            Workspace := Workspace.Load(Analysis."Workspace ID");

        repeat
            Workspace.GetMessageProcessingInfo(Analysis."Message ID", Processing);
            IsTerminal := Processing.GetStatus() in ["Workspace Processing Status"::Completed,
                "Workspace Processing Status"::Failed, "Workspace Processing Status"::Cancelled,
                "Workspace Processing Status"::Interrupted];
            if IsTerminal then
                TimedOut := CurrentDateTime() > Deadline;
            if not IsTerminal then begin
                Commit();
                if CurrentDateTime() >= WorkDeadline then begin
                    TimedOut := true;
                    Workspace.CancelProcessing(Analysis."Message ID");
                    Commit();
                    WaitForCancellation(Workspace, Analysis."Message ID", Deadline, IsTerminal);
                    break;
                end;
                Sleep(250);
            end;
        until IsTerminal;

        Analysis."Workspace May Be Running" := not IsTerminal;
        Analysis.Modify();
        Commit();
        if TimedOut then
            Error(TimeoutErr, Analysis."Workspace ID", Analysis."Message ID");
        if Processing.GetStatus() <> "Workspace Processing Status"::Completed then
            Error(ProcessingErr, Processing.GetStatus(), Processing.GetReason());
        Workspace.GetWorkingFile('analysis-result.json', WorkingFile);
        WorkingFile.CreateInStream(Content);
        Analysis.SetRawResponse(Content);
        Analysis.Modify();
        Commit();
        Response := Analysis.GetResponse();
    end;

    local procedure BuildDefinition(Analysis: Record "AIT Turn Analysis"; Setup: Record "AIT Analysis Setup"; Request: JsonObject; var Definition: Codeunit "Workspace Definition")
    var
        TempBlob: Codeunit "Temp Blob";
        AnalysisFiles: Codeunit "AIT Analysis Files";
        Destination: OutStream;
        Source: InStream;
        Files: Dictionary of [Text, Text];
        Name: Text;
        Instructions: Text;
    begin
        Instructions := Request.GetText('analyzer_instructions');
        Request := Request.Clone().AsObject();
        Request.Remove('analyzer_instructions');
        Definition.Initialize('eval-analysis-' + Format(Analysis.ID, 0, 4));
        Definition.SetInteractionMode("Workspace Interaction Mode"::Headless);
        Definition.SetAllowQuestions(false);
        Definition.SetAllowWorkingFileCreation(false);
        Definition.SetInstructions(Instructions);
        if Setup."Workspace Retention Days" > 0 then
            Definition.SetRetentionDays(Setup."Workspace Retention Days");
        Files := AnalysisFiles.Prepare(Request);
        foreach Name in Files.Keys() do begin
            Clear(TempBlob);
            TempBlob.CreateOutStream(Destination, TextEncoding::UTF8);
            Destination.WriteText(Files.Get(Name));
            TempBlob.CreateInStream(Source, TextEncoding::UTF8);
            Definition.AddContextFile(Name, 'application/json', Source);
        end;
        Clear(TempBlob);
        TempBlob.CreateOutStream(Destination, TextEncoding::UTF8);
        Destination.WriteText('{}');
        TempBlob.CreateInStream(Source, TextEncoding::UTF8);
        Definition.AddWorkingFile('analysis-result.json', 'application/json', Source);
    end;

    local procedure WaitForCancellation(Workspace: Codeunit "Workspace"; MessageID: Guid; Deadline: DateTime; var IsTerminal: Boolean)
    var
        Processing: Codeunit "Workspace Processing Info";
    begin
        while CurrentDateTime() < Deadline do begin
            Workspace.GetMessageProcessingInfo(MessageID, Processing);
            IsTerminal := Processing.GetStatus() in ["Workspace Processing Status"::Completed,
                "Workspace Processing Status"::Failed, "Workspace Processing Status"::Cancelled,
                "Workspace Processing Status"::Interrupted];
            if IsTerminal then
                exit;
            Commit();
            Sleep(250);
        end;
    end;

    local procedure SaveFindings(Analysis: Record "AIT Turn Analysis"; Response: JsonObject)
    var
        Finding: Record "AIT Analysis Finding";
        Contract: Codeunit "AIT Analysis Contract";
        CheckToken: JsonToken;
        Check: JsonObject;
        LineNo: Integer;
    begin
        foreach CheckToken in Response.GetArray('checks') do begin
            Check := CheckToken.AsObject();
            LineNo += 1;
            Finding.Init();
            Finding."Analysis ID" := Analysis.ID;
            Finding."Line No." := LineNo;
            if StrLen(Check.GetText('name')) > MaxStrLen(Finding.Name) then
                Error(CheckNameTooLongErr);
            Finding.Name := CopyStr(Check.GetText('name'), 1, MaxStrLen(Finding.Name));
            Finding.Result := Contract.ParseResult(Contract.GetRequired(Check, 'result', 'check'));
            Finding.SetDetails(Check);
            Finding.Insert();
        end;
    end;

    [IntegrationEvent(false, false)]
    internal procedure OnExecuteWorkspace(Request: JsonObject; var Response: JsonObject; var Handled: Boolean)
    begin
    end;

    [EventSubscriber(ObjectType::Table, Database::"AIT Log Entry", OnAfterDeleteEvent, '', false, false)]
    local procedure DeleteLogAnalyses(var Rec: Record "AIT Log Entry"; RunTrigger: Boolean)
    var
        Analysis: Record "AIT Turn Analysis";
    begin
        if Rec.IsTemporary() then
            exit;
        Analysis.SetRange("Log Entry No.", Rec."Entry No.");
        Analysis.DeleteAll(true);
    end;

    [EventSubscriber(ObjectType::Table, Database::"AIT Test Suite", OnAfterDeleteEvent, '', false, false)]
    local procedure DeleteOrphanAnalyses(var Rec: Record "AIT Test Suite"; RunTrigger: Boolean)
    var
        Analysis: Record "AIT Turn Analysis";
    begin
        if Rec.IsTemporary() then
            exit;
        Analysis.SetRange("Test Suite Code", Rec.Code);
        Analysis.DeleteAll(true);
    end;

    var
        NotEnabledErr: Label 'Enable AI evaluation analysis in AI Evaluation Analysis Setup before analyzing a turn. Native Workspace must also be enabled in the environment.';
        IdentityErr: Label 'Analysis requires an evaluation execution ID and a positive turn number.';
        ActiveAttemptErr: Label 'This turn already has a running analysis. Retrieve its result before starting another attempt.';
        OwnerErr: Label 'Only the user who requested this analysis can reconcile its workspace. Reanalysis requires the previous attempt to be settled.';
        AlreadyCompletedErr: Label 'This analysis has already completed. Its judgment has not been changed.';
        CancelledErr: Label 'Cancellation was requested. Check Workspace May Still Be Running; cancellation is not proof that native processing has stopped.';
        NoSnapshotErr: Label 'No usable evidence snapshot was captured. Run the evaluation again with valid analysis configuration.';
        HistoricalTurnErr: Label 'This turn is not present in the saved evaluation input.';
        NoErrorDetailsErr: Label 'AI analysis stopped without returning a result or an error message.';
        AnalysisFailedMsg: Label 'AI turn analysis did not complete. Open AI Turn Analyses to view the persisted error. The original AL evaluation result has not been changed.';
        SubmitPromptLbl: Label 'Analyze the captured turn in analysis-input.json and write the required judgment to analysis-result.json.', Locked = true;
        TimeoutErr: Label 'AI analysis timed out. Workspace %1, message %2. Inspect the analysis record to see whether processing may still be running.', Comment = '%1 = Workspace ID, %2 = Message ID';
        ProcessingErr: Label 'Workspace processing ended with %1: %2', Comment = '%1 = Processing status, %2 = Processing reason';
        CheckNameTooLongErr: Label 'An analysis check name exceeds 250 characters.';
        CoverageLbl: Label '%1/%2 turns; %3 pass, %4 fail, %5 inconclusive, %6 incomplete/error', Comment = '%1 = analyzed turns, %2 = total turns, %3 = passes, %4 = failures, %5 = inconclusive, %6 = incomplete or failed invocations';
}
