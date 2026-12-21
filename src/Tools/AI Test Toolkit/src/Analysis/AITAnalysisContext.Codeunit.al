// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.TestTools.AITestToolkit;

using System.Agents;
using System.TestTools.TestRunner;

codeunit 149040 "AIT Analysis Context"
{
    Access = Internal;
    SingleInstance = true;

    procedure Initialize(Input: JsonToken)
    begin
        ExecutionID := CreateGuid();
        Clear(RootInput);
        if Input.IsObject() then
            RootInput := Input.AsObject().Clone().AsObject();
        Clear(AgentInstructions);
        Clear(HasAgentInstructions);
        StartTurn(1);
    end;

    procedure StartTurn(TurnNo: Integer)
    var
        Turns: JsonToken;
        Turn: JsonToken;
    begin
        CurrentTurn := TurnNo;
        Clear(TurnInput);
        Clear(Outputs);
        Clear(TaskStarts);
        Clear(TaskIDs);
        Clear(ExpectedCaptured);
        Clear(ExpectedResolved);
        Clear(ActualCaptured);
        Clear(LastAnalysisID);
        Clear(CaptureFailure);
        Clear(ExecutionError);
        Clear(TurnWasUsed);
        if RootInput.Get('turns', Turns) then begin
            if not Turns.IsArray() then
                exit;
            if not Turns.AsArray().Get(TurnNo - 1, Turn) then
                exit;
            if Turn.IsObject() then
                TurnInput := Turn.AsObject().Clone().AsObject();
        end else
            TurnInput := RootInput.Clone().AsObject();
    end;

    procedure CaptureOutput(Output: Text)
    var
        Value: JsonToken;
    begin
        if not IsConfigured() then
            exit;
        TurnWasUsed := true;
        if not Value.ReadFrom(Output) then begin
            CaptureFailure := InvalidOutputErr;
            exit;
        end;
        Outputs.Add(Value);
    end;

    procedure CaptureExpected(Value: JsonToken; Resolved: Boolean)
    begin
        if ExpectedResolved then
            exit;
        Expected := Value.Clone();
        ExpectedCaptured := true;
        ExpectedResolved := Resolved;
    end;

    procedure CaptureActual(Value: JsonToken)
    begin
        TurnWasUsed := true;
        Actual := Value.Clone();
        ActualCaptured := true;
    end;

    procedure CaptureAgentInstructions(Instructions: Text)
    begin
        AgentInstructions := Instructions;
        HasAgentInstructions := true;
    end;

    procedure BeginTask(TaskID: BigInteger)
    var
        AgentTask: Record "Agent Task";
        ExistingStart: Integer;
    begin
        if not IsConfigured() or (TaskID = 0) then
            exit;
        if TaskStarts.Get(TaskID, ExistingStart) then
            if ExistingStart >= 0 then
                exit;
        TurnWasUsed := true;
        if not AgentTask.Get(TaskID) then begin
            CaptureFailure := TaskMissingErr;
            exit;
        end;
        if TaskStarts.ContainsKey(TaskID) then
            TaskStarts.Set(TaskID, AgentTask."Last Log Entry ID")
        else
            TaskStarts.Add(TaskID, AgentTask."Last Log Entry ID");
        if not TaskIDs.Contains(TaskID) then
            TaskIDs.Add(TaskID);
    end;

    procedure RegisterTask(TaskID: BigInteger)
    begin
        if not IsConfigured() or (TaskID = 0) or TaskStarts.ContainsKey(TaskID) then
            exit;
        TurnWasUsed := true;
        TaskStarts.Add(TaskID, -1);
        TaskIDs.Add(TaskID);
    end;

    procedure CompleteTurn()
    begin
        CompleteTurn(false);
    end;

    procedure CompleteFailedOrLastTurn(Failure: Text): Boolean
    var
        PreviousAnalysisID: Guid;
    begin
        PreviousAnalysisID := LastAnalysisID;
        ExecutionError := Failure;
        CompleteTurn(true);
        exit(IsNullGuid(PreviousAnalysisID) and not IsNullGuid(LastAnalysisID));
    end;

    procedure AnalyzeCapturedTurn(Configuration: JsonObject; Evidence: JsonObject; var Analysis: Record "AIT Turn Analysis")
    var
        Management: Codeunit "AIT Turn Analysis Mgt.";
    begin
        Management.Analyze(Configuration, Evidence, ExecutionID, CurrentTurn, Analysis);
        LastAnalysisID := Analysis.ID;
    end;

    procedure GetSnapshot(var Configuration: JsonObject; var Evidence: JsonObject)
    begin
        TryCollect(Configuration, Evidence);
    end;

    local procedure CompleteTurn(Fallback: Boolean)
    var
        Analysis: Record "AIT Turn Analysis";
        Suite: Record "AIT Test Suite";
        TestContext: Codeunit "AIT Test Context";
        Management: Codeunit "AIT Turn Analysis Mgt.";
        Configuration: JsonObject;
        Evidence: JsonObject;
        Failure: Text;
    begin
        if not IsConfigured() or not IsNullGuid(LastAnalysisID) then
            exit;
        if Fallback and not TurnWasUsed and (CurrentTurn > 1) then
            exit;
        ClearLastError();
        if not TryCollect(Configuration, Evidence) then begin
            Failure := GetLastErrorText();
            if Failure = '' then
                Failure := CaptureFailedErr;
        end;
        if Failure <> '' then
            Management.RecordFailure(ExecutionID, CurrentTurn, Failure, Analysis)
        else
            Management.Analyze(Configuration, Evidence, ExecutionID, CurrentTurn, Analysis);
        LastAnalysisID := Analysis.ID;
        TestContext.GetAITTestSuite(Suite);
        Analysis."Test Suite Code" := Suite.Code;
        Analysis."Run ID" := Suite.RunID;
        Analysis.Modify();
        Commit();
    end;

    procedure GetAnalysis(var Analysis: Record "AIT Turn Analysis"): Boolean
    begin
        if IsNullGuid(LastAnalysisID) then
            exit(false);
        exit(Analysis.Get(LastAnalysisID));
    end;

    procedure LinkLog(LogEntry: Record "AIT Log Entry")
    var
        Analysis: Record "AIT Turn Analysis";
        SuiteManagement: Codeunit "AIT AL Test Suite Mgt";
    begin
        if IsNullGuid(ExecutionID) or (LogEntry."Original Operation" <> SuiteManagement.GetDefaultRunProcedureOperationLbl()) then
            exit;
        Analysis.SetRange("Execution ID", ExecutionID);
        if Analysis.FindSet(true) then
            repeat
                Analysis.LinkLog(LogEntry);
                Analysis.Modify();
            until Analysis.Next() = 0;
    end;

    local procedure IsConfigured(): Boolean
    begin
        exit(not IsNullGuid(ExecutionID) and TurnInput.Contains('ai_analysis'));
    end;

    [TryFunction]
    local procedure TryCollect(var Configuration: JsonObject; var Evidence: JsonObject)
    var
        Contract: Codeunit "AIT Analysis Contract";
        Value: JsonToken;
        Limitations: JsonArray;
        Steps: JsonArray;
        TaskID: BigInteger;
    begin
        if CaptureFailure <> '' then
            Error(CaptureFailure);
        TurnInput.Get('ai_analysis', Value);
        Contract.RequireObject(Value, 'ai_analysis');
        Configuration := Contract.NormalizeConfiguration(Value.AsObject());
        Evidence := Contract.GetAuthoredEvidence(TurnInput, Configuration);
        if Contract.Includes(Configuration, 'expected_data') then begin
            if ExpectedCaptured then
                Contract.AddExpectedData(TurnInput, Expected, Evidence);
            if not ExpectedResolved then
                Limitations.Add('Expected data is an authored snapshot. Unresolved placeholders were not evaluated retrospectively.');
        end;
        if Contract.Includes(Configuration, 'actual_data') then
            if ActualCaptured then
                Evidence.Add('actual_data', Actual)
            else
                case Outputs.Count() of
                    0:
                        ;
                    1:
                        begin
                            Outputs.Get(0, Value);
                            Evidence.Add('actual_data', Value);
                        end;
                    else
                        Evidence.Add('actual_data', Outputs);
                end;
        if Contract.Includes(Configuration, 'agent_instructions') and HasAgentInstructions then
            Evidence.Add('agent_instructions', AgentInstructions);
        if Contract.Includes(Configuration, 'steps') then begin
            foreach TaskID in TaskIDs do
                Steps.Add(CaptureTask(TaskID, TaskStarts.Get(TaskID)));
            if TaskIDs.Count() > 0 then
                Evidence.Add('steps', Steps)
            else
                Limitations.Add('No task boundary was registered. Steps cannot be attributed to this turn.');
        end;
        Limitations.Add('Step checks cover observed actions only, not all database side effects.');
        Evidence.Add('limitations', Limitations);
        if ExecutionError <> '' then
            Evidence.Add('execution_error', ExecutionError);
    end;

    local procedure CaptureTask(TaskID: BigInteger; StartID: Integer) Snapshot: JsonObject
    var
        AgentTaskRecord: Record "Agent Task";
        AgentTask: Codeunit "Agent Task";
        Exported: JsonObject;
        NoSteps: JsonArray;
    begin
        if StartID < 0 then begin
            Snapshot.Add('task_id', Format(TaskID, 0, 9));
            Snapshot.Add('boundary_complete', false);
            Snapshot.Add('limitation', 'Task was registered without a before-execution boundary; no steps can be attributed reliably.');
            Snapshot.Add('logEntries', NoSteps);
            exit;
        end;
        AgentTaskRecord.Get(TaskID);
        Exported := AgentTask.GetTaskLogEntryDetails(TaskID);
        exit(FilterTaskExport(Exported, TaskID, StartID, AgentTaskRecord."Last Log Entry ID"));
    end;

    procedure FilterTaskExport(Exported: JsonObject; TaskID: BigInteger; StartID: Integer; EndID: Integer) Snapshot: JsonObject
    var
        Step: JsonObject;
        SelectedSteps: JsonArray;
        SelectedMemory: JsonArray;
        StepToken: JsonToken;
        MemoryToken: JsonToken;
        Related: JsonToken;
        MemoryIDs: List of [Integer];
        MemoryID: Integer;
    begin
        Snapshot.Add('task_id', Format(TaskID, 0, 9));
        foreach StepToken in FilterEntries(Exported.GetArray('logEntries'), StartID, EndID) do begin
            Step := StepToken.AsObject().Clone().AsObject();
            if Step.Get('relatedLogEntries', Related) then
                Step.Replace('relatedLogEntries', FilterEntries(Related.AsArray(), StartID, EndID));
            SelectedSteps.Add(Step);
            MemoryID := Step.GetInteger('memoryEntryId');
            if not MemoryIDs.Contains(MemoryID) then
                MemoryIDs.Add(MemoryID);
        end;
        if Exported.Get('memoryEntries', MemoryToken) then
            foreach StepToken in MemoryToken.AsArray() do
                if MemoryIDs.Contains(StepToken.AsObject().GetInteger('id')) then
                    SelectedMemory.Add(StepToken);
        Snapshot.Add('boundary_complete', true);
        Snapshot.Add('after_step_id', StartID);
        Snapshot.Add('through_step_id', EndID);
        Snapshot.Add('logEntries', SelectedSteps);
        Snapshot.Add('memoryEntries', SelectedMemory);
        Snapshot.Add('taskContext', Exported.GetObject('taskContext'));
    end;

    local procedure FilterEntries(Entries: JsonArray; StartID: Integer; EndID: Integer) Selected: JsonArray
    var
        Entry: JsonToken;
        EntryID: Integer;
    begin
        foreach Entry in Entries do begin
            EntryID := Entry.AsObject().GetInteger('id');
            if (EntryID > StartID) and (EntryID <= EndID) then
                Selected.Add(Entry);
        end;
    end;

    var
        RootInput: JsonObject;
        TurnInput: JsonObject;
        Outputs: JsonArray;
        Expected: JsonToken;
        Actual: JsonToken;
        TaskStarts: Dictionary of [BigInteger, Integer];
        TaskIDs: List of [BigInteger];
        ExecutionID: Guid;
        LastAnalysisID: Guid;
        CurrentTurn: Integer;
        ExpectedCaptured: Boolean;
        ExpectedResolved: Boolean;
        ActualCaptured: Boolean;
        HasAgentInstructions: Boolean;
        AgentInstructions: Text;
        CaptureFailure: Text;
        ExecutionError: Text;
        TurnWasUsed: Boolean;
        InvalidOutputErr: Label 'The captured turn output is not valid JSON.';
        TaskMissingErr: Label 'An agent task registered for turn analysis is unavailable.';
        CaptureFailedErr: Label 'Turn evidence capture failed without an error message.';
}
