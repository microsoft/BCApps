// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

using System.Environment;

codeunit 3353 "PA Source Scheduler"
{
    Access = Internal;
    InherentEntitlements = X;
    InherentPermissions = X;
    Permissions = tabledata "Payables Agent Setup" = R,
                  tabledata "PA Retrieval Schedule" = RIMD,
                  tabledata "Scheduled Task" = R;

    var
        CannotScheduleErr: Label 'You do not have permission to schedule Payables Agent retrieval.';

    internal procedure Activate()
    var
        Schedule: Record "PA Retrieval Schedule";
        Setup: Codeunit "PA Setup";
    begin
        LockCompanySetup();
        Schedule.ReadIsolation := IsolationLevel::UpdLock;
        if not Schedule.IsEmpty() or not Setup.CanProcessSources() then
            exit;
        if not TaskScheduler.CanCreateTask() then
            Error(CannotScheduleErr);
        Schedule."Activation ID" := CreateGuid();
        Schedule.Insert(true);
        Schedule."Scheduled Task ID" := CreateDispatcher(Schedule);
        Schedule."Recovery Task ID" := CreateRecovery(Schedule);
        Schedule.Modify(true);
    end;

    internal procedure Deactivate()
    var
        Schedule: Record "PA Retrieval Schedule";
    begin
        LockCompanySetup();
        Schedule.ReadIsolation := IsolationLevel::UpdLock;
        if not Schedule.FindFirst() then
            exit;
        Schedule.Delete(true);
        CancelPending(Schedule, Schedule."Scheduled Task ID", Codeunit::"PA Source Dispatcher");
        CancelPending(Schedule, Schedule."Recovery Task ID", Codeunit::"PA Source Recovery");
    end;

    internal procedure IsCurrent(ActivationId: Guid): Boolean
    var
        Schedule: Record "PA Retrieval Schedule";
        Setup: Codeunit "PA Setup";
    begin
        Schedule.ReadIsolation := IsolationLevel::ReadCommitted;
        exit(not IsNullGuid(ActivationId) and Schedule.Get(ActivationId) and Setup.CanProcessSources());
    end;

    internal procedure Reschedule(ActivationId: Guid)
    var
        Schedule: Record "PA Retrieval Schedule";
    begin
        if not LockCurrent(ActivationId, Schedule) then
            exit;
        Schedule."Scheduled Task ID" := CreateDispatcher(Schedule);
        Schedule.Modify(true);
    end;

    internal procedure Recover(ActivationId: Guid)
    var
        Schedule: Record "PA Retrieval Schedule";
    begin
        if not LockCurrent(ActivationId, Schedule) then
            exit;
        if not TaskScheduler.TaskExists(Schedule."Scheduled Task ID") then
            Schedule."Scheduled Task ID" := CreateDispatcher(Schedule);
        Schedule."Recovery Task ID" := CreateRecovery(Schedule);
        Schedule.Modify(true);
    end;

    internal procedure RunsAs(): Text
    var
        Schedule: Record "PA Retrieval Schedule";
        ScheduledTask: Record "Scheduled Task";
    begin
        Schedule.ReadIsolation := IsolationLevel::ReadCommitted;
        if Schedule.FindFirst() then
            if ScheduledTask.Get(Schedule."Scheduled Task ID") then
                if (ScheduledTask.Company = CompanyName()) and (ScheduledTask.Record = Schedule.RecordId()) then
                    exit(ScheduledTask."User Name");
        exit('');
    end;

    local procedure LockCompanySetup()
    var
        Setup: Record "Payables Agent Setup";
    begin
        Setup.ReadIsolation := IsolationLevel::UpdLock;
        Setup.FindFirst();
    end;

    local procedure LockCurrent(ActivationId: Guid; var Schedule: Record "PA Retrieval Schedule"): Boolean
    begin
        if not IsCurrent(ActivationId) then
            exit(false);
        LockCompanySetup();
        Schedule.ReadIsolation := IsolationLevel::UpdLock;
        exit(Schedule.Get(ActivationId) and IsCurrent(ActivationId));
    end;

    local procedure CreateDispatcher(Schedule: Record "PA Retrieval Schedule"): Guid
    begin
        exit(TaskScheduler.CreateTask(Codeunit::"PA Source Dispatcher", 0, true, CompanyName(), CurrentDateTime() + 60000, Schedule.RecordId()));
    end;

    local procedure CreateRecovery(Schedule: Record "PA Retrieval Schedule"): Guid
    begin
        exit(TaskScheduler.CreateTask(Codeunit::"PA Source Recovery", 0, true, CompanyName(), CurrentDateTime() + 300000, Schedule.RecordId()));
    end;

    local procedure CancelPending(Schedule: Record "PA Retrieval Schedule"; TaskId: Guid; CodeunitId: Integer)
    var
        ScheduledTask: Record "Scheduled Task";
    begin
        if not ScheduledTask.Get(TaskId) then
            exit;
        if (ScheduledTask.Company = CompanyName()) and (ScheduledTask.Record = Schedule.RecordId()) and
           (ScheduledTask."Run Codeunit" = CodeunitId)
        then
            TaskScheduler.CancelTask(TaskId);
    end;
}
