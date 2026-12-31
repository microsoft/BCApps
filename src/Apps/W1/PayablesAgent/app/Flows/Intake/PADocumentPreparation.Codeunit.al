// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

codeunit 3356 "PA Document Preparation"
{
    Access = Internal;
    InherentEntitlements = X;
    InherentPermissions = X;
    Permissions = tabledata "PA Waiting Item" = RM, tabledata "PA Source Setup" = RM;

    var
        CurrentRun: Codeunit "PA Source Run Management";
        Documents: Codeunit "PA Get Documents Context";
        CurrentProvider: Interface "PA Source";
        CurrentEntryNo: BigInteger;
        ExpectedState: Enum "PA Preparation State";
        RejectionReason: Text;
        RecordingFailure: Boolean;
        FailureText: Text;
        NoLongerPausedErr: Label 'The item no longer needs attention. Refresh the list.';
        SourceUnavailableErr: Label 'The source is not available for processing.';
        ReasonRequiredErr: Label 'Enter a reason for rejecting the item.';
        PreparationFailedErr: Label 'The source item could not be prepared.';
        RejectionFailedErr: Label 'The source item could not be rejected.';
        FailureWriteErr: Label 'The preparation error could not be saved for waiting item %1. %2', Comment = '%1 = waiting entry number, %2 = error details';
        SupervisorRequiredErr: Label 'You must be able to supervise the active payables agent to retry or reject this item.';

    trigger OnRun()
    begin
        if RecordingFailure then
            RecordFailure()
        else
            Prepare();
    end;

    internal procedure ProcessPending(RunManagement: Codeunit "PA Source Run Management"; Provider: Interface "PA Source")
    var
        Waiting: Record "PA Waiting Item";
        Entries: List of [BigInteger];
        EntryNo: BigInteger;
        Failure: Text;
        BatchError: Text;
    begin
        RunManagement.CheckOwnership();
        Waiting.ReadIsolation := IsolationLevel::ReadCommitted;
        Waiting.SetRange("Source Id", RunManagement.GetSourceId());
        Waiting.SetRange("Preparation State", "PA Preparation State"::New);
        Waiting.SetLoadFields("Entry No.");
        if Waiting.FindSet() then
            repeat
                Entries.Add(Waiting."Entry No.");
            until Waiting.Next() = 0;

        foreach EntryNo in Entries do
            if not TryPrepareItem(EntryNo, RunManagement, Provider, false, Failure) then begin
                RunManagement.CheckOwnership();
                if BatchError = '' then
                    BatchError := Failure;
            end;
        SaveBatchError(RunManagement, BatchError);
    end;

    local procedure SaveBatchError(RunManagement: Codeunit "PA Source Run Management"; BatchError: Text)
    var
        Source: Record "PA Source Setup";
        NewError: Text[250];
    begin
        NewError := CopyStr(BatchError, 1, MaxStrLen(NewError));
        RunManagement.GetOwnedSource(Source, false);
        if Source."Last Preparation Error" = NewError then
            exit;
        RunManagement.GetOwnedSource(Source, true);
        Source."Last Preparation Error" := NewError;
        Source.Modify(true);
        Commit();
    end;

    internal procedure PrepareItem(EntryNo: BigInteger; RunManagement: Codeunit "PA Source Run Management"; Provider: Interface "PA Source")
    var
        Failure: Text;
    begin
        if not TryPrepareItem(EntryNo, RunManagement, Provider, false, Failure) then
            Error(Failure);
    end;

    internal procedure RetryProcessing(EntryNo: BigInteger)
    var
        Waiting: Record "PA Waiting Item";
    begin
        Waiting.ReadIsolation := IsolationLevel::ReadCommitted;
        if not Waiting.Get(EntryNo) then
            Error(NoLongerPausedErr);
        RetryProcessing(EntryNo, Waiting."Source Type");
    end;

    internal procedure RetryProcessing(EntryNo: BigInteger; Provider: Interface "PA Source")
    var
        RunManagement: Codeunit "PA Source Run Management";
        Failure: Text;
        Succeeded: Boolean;
    begin
        AcquireRecovery(EntryNo, RunManagement);
        Succeeded := TryPrepareItem(EntryNo, RunManagement, Provider, true, Failure);
        RunManagement.ReleaseRun();
        if not Succeeded then
            Error(Failure);
    end;

    internal procedure RejectItem(EntryNo: BigInteger; Reason: Text)
    var
        RunManagement: Codeunit "PA Source Run Management";
        Attempt: Codeunit "PA Document Preparation";
        Context: Codeunit "PA Get Documents Context";
        Failure: Text;
        Succeeded: Boolean;
    begin
        if Reason.Trim() = '' then
            Error(ReasonRequiredErr);
        AcquireRecovery(EntryNo, RunManagement);
        Attempt.Initialize(EntryNo, RunManagement, Context, true);
        Attempt.SetRejection(Reason);
        ClearLastError();
        Succeeded := Attempt.Run();
        if not Succeeded then
            Failure := LastErrorOr(RejectionFailedErr);
        RunManagement.ReleaseRun();
        if not Succeeded then
            Error(Failure);
    end;

    local procedure AcquireRecovery(EntryNo: BigInteger; var RunManagement: Codeunit "PA Source Run Management")
    var
        Waiting: Record "PA Waiting Item";
        AgentAccess: Codeunit "PA Agent Access";
        ActivationId: Guid;
    begin
        if not AgentAccess.CanShowAgentActions() then
            Error(SupervisorRequiredErr);
        Waiting.ReadIsolation := IsolationLevel::ReadCommitted;
        if not Waiting.Get(EntryNo) or (Waiting."Preparation State" <> "PA Preparation State"::NeedsAttention) then
            Error(NoLongerPausedErr);
        if not RunManagement.TryAcquireRun(Waiting."Source Id", ActivationId, true) then
            Error(SourceUnavailableErr);
    end;

    local procedure TryPrepareItem(EntryNo: BigInteger; RunManagement: Codeunit "PA Source Run Management"; Provider: Interface "PA Source"; Recovery: Boolean; var Failure: Text): Boolean
    var
        Attempt: Codeunit "PA Document Preparation";
        FailureWriter: Codeunit "PA Document Preparation";
        Context: Codeunit "PA Get Documents Context";
        PreparationError: Text;
    begin
        Attempt.Initialize(EntryNo, RunManagement, Context, Recovery);
        Attempt.SetProvider(Provider);
        ClearLastError();
        if Attempt.Run() then
            exit(true);
        PreparationError := LastErrorOr(PreparationFailedErr);

        // A recorded failure is a handled outcome. Only a failed second transaction needs escalation.
        FailureWriter.Initialize(EntryNo, RunManagement, Context, Recovery);
        FailureWriter.SetFailure(PreparationError);
        ClearLastError();
        if FailureWriter.Run() then
            exit(true);
        Failure := StrSubstNo(FailureWriteErr, EntryNo, (GetLastErrorText() + ' ' + PreparationError).Trim());
        exit(false);
    end;

    local procedure LastErrorOr(Fallback: Text) MessageText: Text
    begin
        MessageText := GetLastErrorText();
        if MessageText.Trim() = '' then
            exit(Fallback);
    end;

    internal procedure Initialize(EntryNo: BigInteger; RunManagement: Codeunit "PA Source Run Management"; Context: Codeunit "PA Get Documents Context"; Recovery: Boolean)
    begin
        CurrentEntryNo := EntryNo;
        CurrentRun := RunManagement;
        Documents := Context;
        if Recovery then
            ExpectedState := "PA Preparation State"::NeedsAttention
        else
            ExpectedState := "PA Preparation State"::New;
    end;

    internal procedure SetProvider(Provider: Interface "PA Source")
    begin
        CurrentProvider := Provider;
    end;

    internal procedure SetRejection(Reason: Text)
    begin
        RejectionReason := Reason;
    end;

    internal procedure SetFailure(Reason: Text)
    begin
        RecordingFailure := true;
        FailureText := Reason;
    end;

    [CommitBehavior(CommitBehavior::Error)]
    local procedure Prepare()
    var
        Source: Record "PA Source Setup";
        Waiting: Record "PA Waiting Item";
        FirstWorkItem: Codeunit "PA Work Item";
        Intake: Codeunit "PA Work Item Intake";
        Receipts: Codeunit "PA Source Receipts";
    begin
        CurrentRun.CheckOwnership();
        if not LoadItem(Waiting, false) then
            exit;
        Documents.Initialize(Waiting."Source Id", Waiting."Item Id", Waiting."Linked Record");
        if RejectionReason = '' then
            CurrentProvider.GetDocuments(Documents)
        else
            Documents.Reject(RejectionReason);

        CurrentRun.GetOwnedSource(Source, true);
        if not LoadItem(Waiting, true) then
            exit;
        Intake.SaveResults(Source, Documents, FirstWorkItem, Waiting, CurrentRun);
        CurrentRun.CheckOwnership();
        if RejectionReason = '' then
            Waiting.Attempts += 1;
        Waiting.MarkPrepared();
        if FirstWorkItem.GetAdmissionStatus() = "PA Work Item Admission Status"::Rejected then
            Receipts.CheckRejectedCleanup(Waiting."Linked Record");
    end;

    local procedure RecordFailure()
    var
        Source: Record "PA Source Setup";
        Waiting: Record "PA Waiting Item";
        Telemetry: Codeunit "PA Telemetry";
    begin
        CurrentRun.GetOwnedSource(Source, true);
        if not LoadItem(Waiting, true) then
            exit;
        CurrentRun.CheckOwnership();
        Waiting.RecordFailure(FailureText, Documents.HasInvalidResult());
        if Waiting."Preparation State" = "PA Preparation State"::NeedsAttention then
            Telemetry.LogSourceOperation('Preparation', 'Paused', Waiting.Attempts, 0);
    end;

    local procedure LoadItem(var Waiting: Record "PA Waiting Item"; ForUpdate: Boolean): Boolean
    begin
        if ForUpdate then
            Waiting.ReadIsolation := IsolationLevel::UpdLock
        else
            Waiting.ReadIsolation := IsolationLevel::ReadCommitted;
        if Waiting.Get(CurrentEntryNo) then
            if (Waiting."Source Id" = CurrentRun.GetSourceId()) and (Waiting."Preparation State" = ExpectedState) then
                exit(true);
        if ExpectedState = "PA Preparation State"::NeedsAttention then
            Error(NoLongerPausedErr);
        exit(false);
    end;
}
