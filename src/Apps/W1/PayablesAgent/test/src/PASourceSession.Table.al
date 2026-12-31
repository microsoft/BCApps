// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.Test.Agents.PayablesAgent;

using Microsoft.Agent.PayablesAgent;
using System.Environment.Configuration;
using System.Threading;

table 133736 "PA Source Session"
{
    Access = Internal;
    InherentEntitlements = RIMDX;
    InherentPermissions = RIMDX;
    Extensible = false;
    DataClassification = SystemMetadata;
    ReplicateData = false;

    fields
    {
        field(1; "Run Id"; Guid) { }
        field(2; Worker; Integer) { }
        field(3; Operation; Option)
        {
            OptionMembers = Upload,EditPolicy,Observe,RollbackVersion,RollbackAgent,EndActivation,AdmitFirst,ResumeAdmission,AdmissionKPI,SaveLocation,HoldReservation,ImportFirst,SwitchFirst,RegisterSender;
        }
        field(4; Ready; Boolean) { }
        field(5; "Work Item Id"; Guid) { }
        field(6; "Source Id"; Guid) { }
        field(7; "Start Date"; DateTime) { }
        field(8; "Waiting Count"; Integer) { }
        field(9; "Waiting Id"; Guid) { }
        field(10; "Receipt State"; Enum "PA Receipt State") { }
        field(11; "Preparation State"; Enum "PA Preparation State") { }
        field(12; "Pending Count"; Integer) { }
        field(13; "Item Id"; Text[2048]) { DataClassification = CustomerContent; }
        field(14; "Owner Run Id"; Guid) { }
        field(15; "Owner Session Id"; Integer) { }
        field(16; "Owner Server Id"; Integer) { }
        field(17; "Owner Session Unique Id"; Guid) { }
        field(18; "Activation Id"; Guid) { }
        field(19; "Linked Record"; RecordId) { DataClassification = CustomerContent; }
        field(20; "KPI Entry Id"; Guid) { }
        field(21; "Recurring Import"; Boolean) { }
        field(22; "Startup Result"; Text[250]) { }
    }

    keys
    {
        key(PK; "Run Id", Worker) { Clustered = true; }
    }

    internal procedure InitializeImportJob(var Job: Record "Job Queue Entry"; ServiceCode: Code[20])
    var
        Service: RecordRef;
    begin
        // The test app has no direct E-Document dependency. Mirror the existing dispatcher payload.
        Service.Open(6103, true);
        Service.Field(1).Value := ServiceCode;
        Clear(Job);
        Job.ID := Rec."Run Id";
        Job."Object Type to Run" := Job."Object Type to Run"::Codeunit;
        Job."Object ID to Run" := 6147;
        Job."Recurring Job" := Rec."Recurring Import";
        Job."Record ID to Process" := Service.RecordId();
    end;

    internal procedure CheckHttpBlocked()
    var
        AppSetting: Record "NAV App Setting";
        TestModule: ModuleInfo;
        PayablesModule: ModuleInfo;
    begin
        NavApp.GetCurrentModuleInfo(TestModule);
        NavApp.GetModuleInfo('14aa1237-2f69-4c25-9a68-fa7d54e08613', PayablesModule);
        if AppSetting.Get(TestModule.Id) then
            AppSetting.TestField("Allow HttpClient Requests", false);
        if AppSetting.Get(PayablesModule.Id) then
            AppSetting.TestField("Allow HttpClient Requests", false);
    end;

    internal procedure StartWorker(): Integer
    var
        WorkerSessionId: Integer;
    begin
        CheckHttpBlocked();
        if not StartSession(WorkerSessionId, Codeunit::"PA Fake Source", CompanyName(), Rec) then
            Error('Could not start the source test session.');
        exit(WorkerSessionId);
    end;

    internal procedure WaitForReady(WorkerNo: Integer)
    var
        Peer: Record "PA Source Session";
        Deadline: DateTime;
    begin
        // Only the barrier uses dirty reads. The workers must overlap before either insert commits.
        Peer.ReadIsolation := IsolationLevel::ReadUncommitted;
        Deadline := CurrentDateTime() + 15000;
        repeat
            SelectLatestVersion();
            Peer.Get(Rec."Run Id", WorkerNo);
            if Peer.Ready then
                exit;
            Sleep(25);
        until CurrentDateTime() >= Deadline;
        Error('Worker %1 did not reach the source test barrier.', WorkerNo);
    end;

    internal procedure RunAdmissionWorker(SourceId: Guid; Original: RecordId; WorkerNo: Integer): Integer
    var
        BackgroundSessions: Codeunit "Background Sessions Test Lib";
        WorkerSessionId: Integer;
    begin
        Rec.Init();
        Rec."Run Id" := SourceId;
        Rec.Worker := WorkerNo;
        Rec."Source Id" := SourceId;
        Rec."Linked Record" := Original;
        if WorkerNo = 1 then
            Rec.Operation := Rec.Operation::AdmitFirst
        else
            Rec.Operation := Rec.Operation::ResumeAdmission;
        Rec.Insert();
        Commit();
        WorkerSessionId := StartWorker();
        BackgroundSessions.WaitEnd(WorkerSessionId, true);
        SelectLatestVersion();
        Rec.Get(SourceId, WorkerNo);
        Rec.TestField(Ready, true);
        Rec.TestField("Owner Session Id", WorkerSessionId);
        exit(WorkerSessionId);
    end;

    internal procedure Observe(SourceId: Guid)
    begin
        Observe(SourceId, '');
    end;

    internal procedure Observe(SourceId: Guid; ItemId: Text[2048])
    var
        BackgroundSessions: Codeunit "Background Sessions Test Lib";
        ObservationId: Guid;
    begin
        ObservationId := CreateGuid();
        Rec.Init();
        Rec."Run Id" := ObservationId;
        Rec.Worker := 0;
        Rec.Operation := Rec.Operation::Observe;
        Rec."Source Id" := SourceId;
        Rec."Item Id" := ItemId;
        BackgroundSessions.WaitEnd(StartWorker(), true);
        SelectLatestVersion();
        Rec.Get(ObservationId, 0);
    end;

    internal procedure CaptureCommittedState()
    var
        Source: Record "PA Source Setup";
        Waiting: Record "PA Waiting Item";
    begin
        Source.ReadIsolation := IsolationLevel::ReadCommitted;
        Source.Get(Rec."Source Id");
        Rec."Start Date" := Source."Start Date";
        Rec."Owner Run Id" := Source."Run ID";
        Rec."Owner Session Id" := Source."Session ID";
        Rec."Owner Server Id" := Source."Server Instance ID";
        Rec."Owner Session Unique Id" := Source."Session Unique ID";
        Waiting.ReadIsolation := IsolationLevel::ReadCommitted;
        Waiting.SetRange("Source Id", Source.Id);
        if Rec."Item Id" <> '' then
            Waiting.SetRange("Item Id", Rec."Item Id");
        Rec."Waiting Count" := Waiting.Count();
        if Waiting.FindFirst() then begin
            Rec."Waiting Id" := Waiting.SystemId;
            Rec."Receipt State" := Waiting."Receipt State";
            Rec."Preparation State" := Waiting."Preparation State";
        end;
        Waiting.SetRange("Receipt State", "PA Receipt State"::Pending);
        Rec."Pending Count" := Waiting.Count();
        Rec.Insert();
    end;

    internal procedure RemoveRun()
    var
        Entry: Record "PA Retention Entry";
        WorkerRow: Record "PA Source Session";
        Stored: Record "Payables Agent Work Item";
        Source: Record "PA Source Setup";
    begin
        WorkerRow.SetRange("Run Id", Rec."Run Id");
        if WorkerRow.FindSet() then
            repeat
                if not IsNullGuid(WorkerRow."Work Item Id") then begin
                    Stored.GetBySystemId(WorkerRow."Work Item Id");
                    Stored.TestField("Source Id", WorkerRow."Source Id");
                    Stored.TestField("Agent Task ID", 0);
                    Entry.SetRange("Linked Record", Stored.RecordId());
                    Entry.DeleteAll();
                    Stored.Delete();
                end;
                if not IsNullGuid(WorkerRow."Source Id") then
                    if Source.Get(WorkerRow."Source Id") then
                        if Source.Name = Format(Rec."Run Id") then
                            Source.Delete(false);
            until WorkerRow.Next() = 0;
        WorkerRow.DeleteAll();
    end;
}
