// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

codeunit 3315 "PA Source Dispatcher"
{
    Access = Internal;
    TableNo = "PA Retrieval Schedule";
    InherentEntitlements = X;
    InherentPermissions = X;
    Permissions = tabledata "PA Source Setup" = R;

    trigger OnRun()
    var
        Source: Record "PA Source Setup";
        Scheduler: Codeunit "PA Source Scheduler";
        DueSources: List of [Guid];
        SourceId: Guid;
    begin
        if not Scheduler.IsCurrent(Rec."Activation ID") then
            exit;
        SetRunContext(Rec."Activation ID", false);
        Source.ReadIsolation := IsolationLevel::ReadCommitted;
        Source.SetRange(Enabled, true);
        if Source.FindSet() then
            repeat
                if Source.IsDue(CurrentDateTime()) then
                    DueSources.Add(Source.Id);
            until Source.Next() = 0;
        foreach SourceId in DueSources do begin
            if not Scheduler.IsCurrent(CurrentActivationId) then
                exit;
            if Source.Get(SourceId) then
                RunSource(Source);
        end;
        Scheduler.Reschedule(CurrentActivationId);
    end;

    var
        CurrentActivationId: Guid;
        IsManualRun: Boolean;

    internal procedure SetRunContext(ActivationId: Guid; ManualRun: Boolean)
    begin
        CurrentActivationId := ActivationId;
        IsManualRun := ManualRun;
    end;

    internal procedure RetrieveNow(SourceId: Guid)
    var
        Source: Record "PA Source Setup";
        Access: Codeunit "PA Agent Access";
        Provider: Interface "PA Source";
        EmptyId: Guid;
        UnavailableErr: Label 'You cannot retrieve from this source. Check the source and your access to the active agent.';
    begin
        Source.CheckPageAccess();
        Source.ReadIsolation := IsolationLevel::ReadCommitted;
        if not Access.CanShowAgentActions() or not Source.Get(SourceId) or not Source.Enabled then
            Error(UnavailableErr);
        Provider := Source.Type;
        if not (Provider is "PA Source Retrieval") then
            Error(UnavailableErr);
        SetRunContext(EmptyId, true);
        RunSource(Source, Provider);
    end;

    internal procedure RunSource(Source: Record "PA Source Setup")
    begin
        Source.ReadIsolation := IsolationLevel::ReadCommitted;
        if Source.Get(Source.Id) then
            RunSource(Source, Source.Type);
    end;

    internal procedure RunSource(Source: Record "PA Source Setup"; Provider: Interface "PA Source")
    var
        RunManagement: Codeunit "PA Source Run Management";
    begin
        if not (Provider is "PA Source Retrieval") then
            exit;
        if RunManagement.TryAcquireRun(Source.Id, CurrentActivationId, IsManualRun) then
            RunManagement.Execute(Provider);
    end;

    internal procedure ProcessRun(RunManagement: Codeunit "PA Source Run Management"; Provider: Interface "PA Source")
    var
        Discovery: Codeunit "PA Source Discovery";
        Receipts: Codeunit "PA Source Receipts";
        Preparation: Codeunit "PA Document Preparation";
        Intake: Codeunit "PA Work Item Intake";
        WaitingListCleanup: Codeunit "PA Waiting List Cleanup";
    begin
        Receipts.RetryPending(RunManagement, Provider);
        Discovery.FindItems(RunManagement, Provider);
        Receipts.ConfirmNew(RunManagement, Provider);
        Preparation.ProcessPending(RunManagement, Provider);
        Intake.AdmitPending(RunManagement);
        WaitingListCleanup.RemoveCompleted(RunManagement, CurrentDateTime());
    end;
}
