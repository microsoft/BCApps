// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

codeunit 3354 "PA Source Discovery"
{
    Access = Internal;
    InherentEntitlements = X;
    InherentPermissions = X;
    Permissions = tabledata "PA Source Setup" = RM, tabledata "PA Waiting Item" = RIM;

    var
        CurrentRun: Codeunit "PA Source Run Management";
        Retrieval: Interface "PA Source Retrieval";
        Context: Codeunit "PA Find Items Context";
        NeedsReceipt: Boolean;
        OldestMailErr: Label 'Check the oldest matching email in Outlook, resolve the problem and use Retrieve now. %1', Comment = '%1 = retrieval failure';
        RetrievalFailedErr: Label 'The mailbox could not be retrieved.';

    trigger OnRun()
    var
        Source: Record "PA Source Setup";
        TempResult: Record "PA Source Result" temporary;
    begin
        CurrentRun.GetOwnedSource(Source, false);
        Retrieve(Context);
        CurrentRun.GetOwnedSource(Source, true);
        Context.CopyResults(TempResult);
        if TempResult.FindSet() then
            repeat
                SaveItem(Source, TempResult);
            until TempResult.Next() = 0;
        CurrentRun.CheckOwnership();
        if Source."Last Retrieval Error" <> '' then begin
            Clear(Source."Last Retrieval Error");
            Source.Modify(true);
        end;
    end;

    internal procedure GetRemainingItemLimit(SourceId: Guid; AtTime: DateTime): Integer
    var
        Waiting: Record "PA Waiting Item";
        EmailCount: Integer;
        AttachmentCount: Integer;
        Day: Duration;
    begin
        Day := 24 * 60 * 60 * 1000;
        Waiting.ReadIsolation := IsolationLevel::ReadCommitted;
        Waiting.SetRange("Source Id", SourceId);
        Waiting.SetFilter("First Intake At", '>%1&<=%2', AtTime - Day, AtTime);
        Waiting.SetLoadFields("Attachment Count");
        if Waiting.FindSet() then
            repeat
                EmailCount += 1;
                AttachmentCount += Waiting."Attachment Count";
                if (EmailCount >= 100) or (AttachmentCount >= 500) then
                    exit(0);
            until Waiting.Next() = 0;
        if EmailCount <= 50 then
            exit(50);
        exit(100 - EmailCount);
    end;

    internal procedure FindItems(RunManagement: Codeunit "PA Source Run Management"; Provider: Interface "PA Source")
    var
        Source: Record "PA Source Setup";
        Attempt: Codeunit "PA Source Discovery";
        AttemptContext: Codeunit "PA Find Items Context";
        Telemetry: Codeunit "PA Telemetry";
        AttemptNo: Integer;
        Limit: Integer;
        Failure: Text;
    begin
        if not (Provider is "PA Source Retrieval") then
            exit;
        RunManagement.GetOwnedSource(Source, false);
        Limit := GetRemainingItemLimit(Source.Id, CurrentDateTime());
        if Limit = 0 then
            exit;
        // Roll back connector writes before retrying. Storage and ownership errors must never shrink the batch.
        repeat
            AttemptNo += 1;
            Clear(Attempt);
            Clear(AttemptContext);
            AttemptContext.Initialize(Source.Id, Source."Start Date", Limit, RunManagement.IsManualRun());
            Attempt.Initialize(RunManagement, Provider, AttemptContext);
            ClearLastError();
            if Attempt.Run() then
                exit;
            Failure := GetLastErrorText();
            RunManagement.CheckOwnership();
            if Failure.Trim() = '' then
                Failure := RetrievalFailedErr;
            if not AttemptContext.IsReadingMailbox() or IsAccessOrThrottleFailure(Failure) then
                break;
            if Limit = 1 then begin
                Failure := StrSubstNo(OldestMailErr, Failure);
                break;
            end;
            case true of
                Limit > 10:
                    Limit := 10;
                Limit > 5:
                    Limit := 5;
                else
                    Limit := 1;
            end;
            Telemetry.LogSourceOperation('Discovery', 'ReducedBatch', AttemptNo, Limit);
        until false;
        RunManagement.GetOwnedSource(Source, true);
        Telemetry.LogSourceOperation('Discovery', 'Failed', AttemptNo, Limit);
        Source."Last Retrieval Error" := CopyStr(Failure, 1, MaxStrLen(Source."Last Retrieval Error"));
        Source.Modify(true);
        Commit();
    end;

    local procedure IsAccessOrThrottleFailure(Failure: Text): Boolean
    begin
        Failure := Failure.ToLower();
        exit(Failure.Contains('status code: 401') or Failure.Contains('status code: 403') or
             Failure.Contains('status code: 429') or Failure.Contains('aadsts') or
             Failure.Contains('authentication') or Failure.Contains('access token') or
             Failure.Contains('throttl') or Failure.Contains('too many requests') or Failure.Contains('permission'));
    end;

    internal procedure Initialize(RunManagement: Codeunit "PA Source Run Management"; Provider: Interface "PA Source"; AttemptContext: Codeunit "PA Find Items Context")
    begin
        CurrentRun := RunManagement;
        Context := AttemptContext;
        Retrieval := Provider as "PA Source Retrieval";
        NeedsReceipt := Provider is "PA Source Receipt";
    end;

    [CommitBehavior(CommitBehavior::Error)]
    local procedure Retrieve(Context: Codeunit "PA Find Items Context")
    begin
        Retrieval.FindItems(Context);
    end;

    local procedure SaveItem(Source: Record "PA Source Setup"; var TempResult: Record "PA Source Result" temporary)
    var
        Waiting: Record "PA Waiting Item";
        History: Record "Payables Agent Work Item";
    begin
        TempResult.TestField("Item Id");
        if Waiting.FindByItem(Source.Id, TempResult."Item Id") then begin
            if NeedsReceipt and (Waiting."Receipt State" <> "PA Receipt State"::Pending) then begin
                Waiting."Receipt State" := "PA Receipt State"::Pending;
                CurrentRun.CheckOwnership();
                Waiting.Modify();
            end;
            exit;
        end;

        Clear(Waiting);
        if FindHistory(Source.Id, TempResult."Item Id", History) then begin
            if not NeedsReceipt then
                exit;
            // The original intake has expired. Only the receipt needs to survive a restart.
            Waiting."Preparation State" := "PA Preparation State"::Done;
            Waiting."Completed At" := CurrentDateTime();
        end else begin
            Waiting."First Intake At" := CurrentDateTime();
            Waiting."Attachment Count" := TempResult."Attachment Count";
        end;
        Waiting."Source Id" := Source.Id;
        Waiting."Source Type" := Source.Type;
        Waiting."Source Name" := Source.Name;
        Waiting."Item Id" := TempResult."Item Id";
        Waiting."Linked Record" := TempResult."Linked Record";
        Waiting."Sender Address" := TempResult."Sender Address";
        Waiting."Sender Name" := TempResult."Sender Name";
        Waiting.Subject := TempResult.Subject;
        Waiting."Received At" := TempResult."Received At";
        if NeedsReceipt then
            Waiting."Receipt State" := "PA Receipt State"::Pending;
        CurrentRun.CheckOwnership();
        Waiting.Insert(true);
    end;

    local procedure FindHistory(SourceId: Guid; ItemId: Text[2048]; var History: Record "Payables Agent Work Item"): Boolean
    var
        Waiting: Record "PA Waiting Item";
    begin
        History.ReadIsolation := IsolationLevel::ReadCommitted;
        History.SetRange("Source Id", SourceId);
        History.SetRange("Item Id Prefix", CopyStr(ItemId, 1, MaxStrLen(History."Item Id Prefix")));
        History.SetLoadFields("Source Item Id");
        if History.FindSet() then
            repeat
                if Waiting.SameItemId(History."Source Item Id", ItemId) then
                    exit(true);
            until History.Next() = 0;
        exit(false);
    end;

}
