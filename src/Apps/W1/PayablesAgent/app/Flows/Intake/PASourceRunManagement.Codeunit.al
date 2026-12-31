// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

using System.Environment;

codeunit 3357 "PA Source Run Management"
{
    Access = Internal;
    InherentEntitlements = X;
    InherentPermissions = X;
    Permissions = tabledata "PA Source Setup" = RM,
                  tabledata "PA Retrieval Schedule" = R,
                  tabledata "Active Session" = R;

    var
        CurrentSourceId: Guid;
        CurrentRunId: Guid;
        CurrentActivationId: Guid;
        Manual: Boolean;
        RunProvider: Interface "PA Source";
        OwnershipLostErr: Label 'The source run is no longer active.';
        BusyErr: Label 'Retrieval is already running for %1.', Comment = '%1 = source name';

    trigger OnRun()
    var
        Dispatcher: Codeunit "PA Source Dispatcher";
    begin
        Dispatcher.ProcessRun(this, RunProvider);
    end;

    internal procedure TryAcquireRun(SourceId: Guid; ActivationId: Guid; ManualRun: Boolean): Boolean
    var
        Source: Record "PA Source Setup";
        ActiveSession: Record "Active Session";
    begin
        CurrentActivationId := ActivationId;
        Manual := ManualRun;
        Source.ReadIsolation := IsolationLevel::UpdLock;
        if not Source.Get(SourceId) or not CanRun(Source) then begin
            Commit();
            exit(false);
        end;
        if not IsNullGuid(Source."Run ID") then begin
            Commit();
            if Manual then
                Error(BusyErr, Source.Name);
            exit(false);
        end;

        if not Manual and not Source.IsDue(CurrentDateTime()) then begin
            Commit();
            exit(false);
        end;
        ActiveSession.Get(ServiceInstanceId(), SessionId());
        CurrentSourceId := Source.Id;
        CurrentRunId := CreateGuid();
        Source."Run ID" := CurrentRunId;
        Source."Server Instance ID" := ActiveSession."Server Instance ID";
        Source."Session ID" := ActiveSession."Session ID";
        Source."Session Unique ID" := ActiveSession."Session Unique ID";
        Source."Run Started At" := CurrentDateTime();
        Source."Run User Id" := UserSecurityId();
        if not Manual then
            Source."Last Scheduled Attempt" := Source."Run Started At";
        if Source."Start Date" = 0DT then
            Source."Start Date" := CurrentDateTime();
        Source.Modify(true);
        Commit();
        exit(true);
    end;

    internal procedure Execute(Provider: Interface "PA Source")
    var
        Attempt: Codeunit "PA Source Run Management";
        Failure: Text;
    begin
        RunProvider := Provider;
        Attempt := this;
        ClearLastError();
        if not Attempt.Run() then
            Failure := GetLastErrorText();
        ReleaseRun();
        if Failure <> '' then
            Error(Failure);
    end;

    internal procedure GetSourceId(): Guid
    begin
        exit(CurrentSourceId);
    end;

    internal procedure IsManualRun(): Boolean
    begin
        exit(Manual);
    end;

    internal procedure CheckOwnership()
    var
        Source: Record "PA Source Setup";
    begin
        GetOwnedSource(Source, false);
    end;

    internal procedure GetOwnedSource(var Source: Record "PA Source Setup"; ForUpdate: Boolean)
    begin
        if ForUpdate then
            Source.ReadIsolation := IsolationLevel::UpdLock
        else
            Source.ReadIsolation := IsolationLevel::ReadCommitted;
        if IsNullGuid(CurrentRunId) or not Source.Get(CurrentSourceId) then
            Error(OwnershipLostErr);
        if (Source."Run ID" <> CurrentRunId) or not CanRun(Source) then
            Error(OwnershipLostErr);
    end;

    internal procedure IsOwnerSessionActive(Source: Record "PA Source Setup"): Boolean
    var
        ActiveSession: Record "Active Session";
    begin
        Source.TestField("Run ID");
        Source.TestField("Server Instance ID");
        Source.TestField("Session ID");
        Source.TestField("Session Unique ID");
        if not ActiveSession.Get(Source."Server Instance ID", Source."Session ID") then
            exit(false);
        exit(ActiveSession."Session Unique ID" = Source."Session Unique ID");
    end;

    internal procedure RecoverEndedRun(SourceId: Guid; ExpectedRunId: Guid; ActivationId: Guid)
    var
        Source: Record "PA Source Setup";
        Scheduler: Codeunit "PA Source Scheduler";
    begin
        if IsNullGuid(ExpectedRunId) or not Scheduler.IsCurrent(ActivationId) then
            exit;
        Source.ReadIsolation := IsolationLevel::UpdLock;
        if not Source.Get(SourceId) or (Source."Run ID" <> ExpectedRunId) or not Source.Enabled then
            exit;
        if IsOwnerSessionActive(Source) or not Scheduler.IsCurrent(ActivationId) then
            exit;
        Clear(Source."Last Scheduled Attempt");
        ClearReservation(Source);
    end;

    internal procedure ReleaseRun()
    var
        Source: Record "PA Source Setup";
    begin
        if IsNullGuid(CurrentRunId) then
            exit;
        Source.ReadIsolation := IsolationLevel::UpdLock;
        if Source.Get(CurrentSourceId) then
            if Source."Run ID" = CurrentRunId then
                ClearReservation(Source);
        Commit();
        Clear(CurrentRunId);
    end;

    local procedure ClearReservation(var Source: Record "PA Source Setup")
    begin
        Clear(Source."Run ID");
        Clear(Source."Server Instance ID");
        Clear(Source."Session ID");
        Clear(Source."Session Unique ID");
        Clear(Source."Run Started At");
        Clear(Source."Run User Id");
        Source.Modify(true);
    end;

    local procedure CanRun(Source: Record "PA Source Setup"): Boolean
    var
        Schedule: Record "PA Retrieval Schedule";
        Setup: Codeunit "PA Setup";
    begin
        if not Source.Enabled or (Source.Type = "PA Source Type"::Upload) then
            exit(false);
        if not Setup.CanProcessSources() then
            exit(false);
        if Manual then
            exit(true);
        if IsNullGuid(CurrentActivationId) or (Source."Retrieval Interval" = "PA Retrieval Interval"::Manual) then
            exit(false);
        Schedule.ReadIsolation := IsolationLevel::ReadCommitted;
        exit(Schedule.Get(CurrentActivationId));
    end;
}
