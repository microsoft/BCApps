// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

codeunit 3355 "PA Source Receipts"
{
    Access = Internal;
    InherentEntitlements = X;
    InherentPermissions = X;
    Permissions = tabledata "PA Waiting Item" = RM, tabledata "PA Source Setup" = RM, tabledata "Payables Agent Work Item" = R;

    var
        CurrentRun: Codeunit "PA Source Run Management";
        Telemetry: Codeunit "PA Telemetry";
        Receipt: Interface "PA Source Receipt";
        CurrentEntryNo: BigInteger;
        UpdateReadStatus: Boolean;
        FailedThisRun: Dictionary of [BigInteger, Boolean];
        AdminRequiredErr: Label 'Only a Payables Agent administrator can stop retrying a receipt.';
        ReasonRequiredErr: Label 'Enter a reason for stopping receipt retries.';
        NotPendingErr: Label 'This receipt is no longer pending. Refresh the list.';
        BusyErr: Label 'Wait for the current retrieval to finish before resolving this receipt.';
        ResolveQst: Label 'Stop retrying this receipt? This does not tag the email in Outlook. Untagged messages can prevent newer invoices from being retrieved.';

    trigger OnRun()
    var
        Source: Record "PA Source Setup";
        Waiting: Record "PA Waiting Item";
        Outlook: Codeunit "PA Outlook Source";
    begin
        CurrentRun.GetOwnedSource(Source, false);
        Waiting.ReadIsolation := IsolationLevel::ReadCommitted;
        if UpdateReadStatus then begin
            Waiting.Get(CurrentEntryNo);
            Waiting.TestField("Source Id", Source.Id);
            Waiting.TestField("Receipt State", "PA Receipt State"::Confirmed);
            Outlook.MarkReadAfterConfirmation(Source.Id, Waiting."Item Id");
            CurrentRun.CheckOwnership();
            exit;
        end;
        if not GetPending(Waiting, Source.Id, CurrentEntryNo) then
            exit;
        MarkReceived(Source, Waiting."Item Id");
        SaveReceipt(CurrentRun, CurrentEntryNo, true, '');
    end;

    internal procedure ResolveReceipt(EntryNo: BigInteger; Reason: Text)
    var
        Source: Record "PA Source Setup";
        Waiting: Record "PA Waiting Item";
        Resolution: Record "PA Receipt Resolution";
        Version: Codeunit "PA V1V2 Flag";
        AgentAccess: Codeunit "PA Agent Access";
    begin
        if not Version.IsV2Active() or AgentAccess.IsAgentView() or not Resolution.WritePermission() then
            Error(AdminRequiredErr);
        if Reason.Trim() = '' then
            Error(ReasonRequiredErr);
        Waiting.ReadIsolation := IsolationLevel::ReadCommitted;
        if not Waiting.Get(EntryNo) or (Waiting."Receipt State" <> "PA Receipt State"::Pending) then
            Error(NotPendingErr);
        if not Confirm(ResolveQst, false) then
            exit;
        Source.ReadIsolation := IsolationLevel::UpdLock;
        Source.Get(Waiting."Source Id");
        if not IsNullGuid(Source."Run ID") then
            Error(BusyErr);
        Waiting.ReadIsolation := IsolationLevel::UpdLock;
        if not GetPending(Waiting, Source.Id, EntryNo) then
            Error(NotPendingErr);
        Resolution."Source Id" := Source.Id;
        Resolution."Item Id" := Waiting."Item Id";
        Resolution."Resolved By" := UserSecurityId();
        Resolution."Resolved At" := CurrentDateTime();
        Resolution.Reason := Reason.Trim();
        Resolution.Insert(true);
        Waiting."Receipt State" := "PA Receipt State"::ManuallyResolved;
        Waiting."Last Receipt Error" := '';
        Waiting.Modify();
        ClearSettledWarning(Source);
        CheckRejectedCleanup(Waiting."Linked Record");
        Telemetry.LogSourceOperation('Receipt', 'ManuallyResolved', 0, 0);
    end;

    internal procedure CheckRejectedCleanup(LinkedRecord: RecordId)
    var
        Waiting: Record "PA Waiting Item";
        Stored: Record "Payables Agent Work Item";
        WorkItem: Codeunit "PA Work Item";
        Provider: Interface "PA Source";
        StoredData: Interface "PA Source Stored Data";
    begin
        if LinkedRecord.TableNo() = 0 then
            exit;
        Waiting.ReadIsolation := IsolationLevel::UpdLock;
        Waiting.SetRange("Linked Record", LinkedRecord);
        if not Waiting.FindSet() then
            exit;
        repeat
            if (Waiting."Preparation State" <> "PA Preparation State"::Done) or
               not (Waiting."Receipt State" in ["PA Receipt State"::Confirmed, "PA Receipt State"::ManuallyResolved])
            then
                exit;
        until Waiting.Next() = 0;
        Stored.ReadIsolation := IsolationLevel::UpdLock;
        Stored.SetRange("Linked Record", LinkedRecord);
        if not Stored.FindSet() then
            exit;
        repeat
            if (Stored."Admission Status" <> "PA Work Item Admission Status"::Rejected) or (Stored."Agent Task ID" <> 0) then
                exit;
        until Stored.Next() = 0;
        Provider := Stored."Source Type";
        if not (Provider is "PA Source Stored Data") then
            exit;
        if WorkItem.Load(Stored.SystemId) then begin
            StoredData := Provider as "PA Source Stored Data";
            StoredData.DeleteStoredData(WorkItem);
        end;
    end;

    internal procedure RetryPending(RunManagement: Codeunit "PA Source Run Management"; Provider: Interface "PA Source")
    begin
        Clear(FailedThisRun);
        ProcessPending(RunManagement, Provider);
    end;

    internal procedure ConfirmNew(RunManagement: Codeunit "PA Source Run Management"; Provider: Interface "PA Source")
    begin
        ProcessPending(RunManagement, Provider);
    end;

    local procedure ProcessPending(RunManagement: Codeunit "PA Source Run Management"; Provider: Interface "PA Source")
    var
        Waiting: Record "PA Waiting Item";
        Entries: List of [BigInteger];
        EntryNo: BigInteger;
    begin
        if not (Provider is "PA Source Receipt") then
            exit;
        RunManagement.CheckOwnership();
        Waiting.ReadIsolation := IsolationLevel::ReadCommitted;
        Waiting.SetRange("Source Id", RunManagement.GetSourceId());
        Waiting.SetRange("Receipt State", "PA Receipt State"::Pending);
        Waiting.SetLoadFields("Entry No.");
        if Waiting.FindSet() then
            repeat
                if not FailedThisRun.ContainsKey(Waiting."Entry No.") then
                    Entries.Add(Waiting."Entry No.");
            until Waiting.Next() = 0;

        foreach EntryNo in Entries do
            TryReceipt(RunManagement, Provider as "PA Source Receipt", EntryNo);
    end;

    local procedure TryReceipt(RunManagement: Codeunit "PA Source Run Management"; ReceiptProvider: Interface "PA Source Receipt"; EntryNo: BigInteger)
    var
        Settings: Record "PA Outlook Setup";
        Attempt: Codeunit "PA Source Receipts";
        ReadAttempt: Codeunit "PA Source Receipts";
        Failure: Text;
    begin
        Attempt.Initialize(RunManagement, ReceiptProvider, EntryNo);
        ClearLastError();
        if Attempt.Run() then begin
            // Confirmation is committed. Read status is best effort and never reopens a receipt.
            Settings.ReadIsolation := IsolationLevel::ReadCommitted;
            if Settings.Get(RunManagement.GetSourceId()) and Settings."Mark Email as Read" then begin
                RunManagement.CheckOwnership();
                ReadAttempt.InitializeRead(RunManagement, EntryNo);
                if not ReadAttempt.Run() then begin
                    RunManagement.CheckOwnership();
                    Telemetry.LogSourceOperation('MarkRead', 'Failed', 1, 0);
                end;
            end;
            exit;
        end;
        Failure := GetLastErrorText();
        FailedThisRun.Add(EntryNo, true);
        SaveReceipt(RunManagement, EntryNo, false, Failure);
        Telemetry.LogSourceOperation('Receipt', 'Failed', 1, 0);
        Commit();
    end;

    internal procedure InitializeRead(RunManagement: Codeunit "PA Source Run Management"; EntryNo: BigInteger)
    begin
        CurrentRun := RunManagement;
        CurrentEntryNo := EntryNo;
        UpdateReadStatus := true;
    end;

    internal procedure Initialize(RunManagement: Codeunit "PA Source Run Management"; ReceiptProvider: Interface "PA Source Receipt"; EntryNo: BigInteger)
    begin
        CurrentRun := RunManagement;
        Receipt := ReceiptProvider;
        CurrentEntryNo := EntryNo;
    end;

    [CommitBehavior(CommitBehavior::Error)]
    local procedure MarkReceived(Source: Record "PA Source Setup"; ItemId: Text[2048])
    begin
        Receipt.MarkReceived(Source, ItemId);
    end;

    local procedure SaveReceipt(RunManagement: Codeunit "PA Source Run Management"; EntryNo: BigInteger; Confirmed: Boolean; Failure: Text)
    var
        Source: Record "PA Source Setup";
        Waiting: Record "PA Waiting Item";
    begin
        RunManagement.GetOwnedSource(Source, true);
        Waiting.ReadIsolation := IsolationLevel::UpdLock;
        if not GetPending(Waiting, Source.Id, EntryNo) then
            exit;
        if Confirmed then
            Waiting."Receipt State" := "PA Receipt State"::Confirmed;
        Waiting."Last Receipt Error" := CopyStr(Failure, 1, MaxStrLen(Waiting."Last Receipt Error"));
        RunManagement.CheckOwnership();
        Waiting.Modify();
        Source."Last Receipt Attempt" := CurrentDateTime();
        if Confirmed then begin
            ClearSettledWarning(Source);
            CheckRejectedCleanup(Waiting."Linked Record");
        end else begin
            if Source."Failed Receipt Run" <> Source."Run ID" then begin
                Source."Receipt Warning" := not IsNullGuid(Source."Failed Receipt Run");
                Source."Failed Receipt Run" := Source."Run ID";
                Source."Last Receipt Error" := Waiting."Last Receipt Error";
            end;
            if FailedThisRun.Count() >= 50 then
                Source."Receipt Warning" := true;
            Source.Modify(true);
        end;
    end;

    local procedure ClearSettledWarning(var Source: Record "PA Source Setup")
    begin
        if Source.PendingReceiptCount() = 0 then begin
            Source."Receipt Warning" := false;
            Clear(Source."Failed Receipt Run");
            Clear(Source."Last Receipt Error");
        end;
        Source.Modify(true);
    end;

    local procedure GetPending(var Waiting: Record "PA Waiting Item"; SourceId: Guid; EntryNo: BigInteger): Boolean
    begin
        if not Waiting.Get(EntryNo) then
            exit(false);
        exit((Waiting."Source Id" = SourceId) and (Waiting."Receipt State" = "PA Receipt State"::Pending));
    end;
}
