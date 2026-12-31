// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.Test.Agents.PayablesAgent;

using Microsoft.Agent.PayablesAgent;
using System.Agents;
using System.Email;
using System.IO;
using System.Security;
using System.Text;
using System.Threading;
using System.Utilities;

codeunit 133736 "PA Fake Source" implements "PA Source", "PA Source Retrieval", "PA Source Receipt"
{
    Access = Internal;
    TableNo = "PA Source Session";
    EventSubscriberInstance = Manual;

    var
        WorkerRow: Record "PA Source Session";
        PreviousSetup: Record "Payables Agent Setup";
        FirstRequest: Record "PA Source Session";
        HadSetup: Boolean;
        CreatedAgentId: Guid;
        OwnedSources: Dictionary of [Guid, Guid];
        OwnedOriginals: List of [Guid];
        RestartSourceId: Guid;
        TrialBefore: Integer;
        TrialStartedByTest: Boolean;
        HadAggregate: Boolean;
        CompletedTok: Label 'Source test completed.', Locked = true;
        RediscoverConfirmed: Boolean;
        EndActivationId: Guid;
        EndActivationSource: Guid;
        WaitingFailureSource: Guid;
        ReceiptAttempts: Integer;
        OperationNo: Integer;
        FirstReceipt: Integer;
        LastFind: Integer;
        LastStart: DateTime;
        CheckDurability: Boolean;
        EarlyReceipts: Integer;
        Inbox: Dictionary of [Text, Boolean];
        Originals: Dictionary of [Text, RecordId];
        Confirmed: List of [Text];
        ReceiptFailures: Dictionary of [Text, Boolean];
        DocumentFailures: Dictionary of [Text, Boolean];
        SameFileName: Boolean;
        FailDiscovery: Boolean;
        SecondPdfFailureSource: Guid;
        FailureWriteSource: Guid;
        FailureWriteItemId: Text[2048];
        SilentFailureWrite: Boolean;
        SilentRejectionSource: Guid;
        SilentDocumentItemId: Text[2048];
        EmptyItemId: Text[2048];
        MixedItemId: Text[2048];
        FileRejectionItemId: Text[2048];
        DocumentCalls: Integer;

    trigger OnRun()
    var
        Source: Record "PA Source Setup";
        Setup: Record "Payables Agent Setup";
        Schedule: Record "PA Retrieval Schedule";
        Fixtures: Codeunit "PA Test Fixtures";
        Intake: Codeunit "PA Work Item Intake";
        WorkItem: Codeunit "PA Work Item";
        TempBlob: Codeunit "Temp Blob";
        Content: InStream;
    begin
        Rec.CheckHttpBlocked();
        if Rec.Operation = Rec.Operation::Observe then begin
            Rec.CaptureCommittedState();
            exit;
        end;
        if Rec.Operation = Rec.Operation::EndActivation then begin
            Schedule.Get(Rec."Activation Id");
            Schedule.TestField("Scheduled Task ID", Rec."Run Id");
            Schedule.Delete();
            exit;
        end;
        WorkerRow.Get(Rec."Run Id", Rec.Worker);
        case WorkerRow.Operation of
            WorkerRow.Operation::RegisterSender:
                RegisterSender();
            WorkerRow.Operation::ImportFirst, WorkerRow.Operation::SwitchFirst:
                CheckImportRace();
            WorkerRow.Operation::SaveLocation:
                SaveLocation();
            WorkerRow.Operation::HoldReservation:
                HoldReservation();
            WorkerRow.Operation::AdmitFirst, WorkerRow.Operation::ResumeAdmission:
                RunAdmissionWorker();
            WorkerRow.Operation::RollbackVersion, WorkerRow.Operation::RollbackAgent:
                begin
                    if WorkerRow.Operation = WorkerRow.Operation::RollbackVersion then
                        Fixtures.PrepareEvaluationVersion(1)
                    else begin
                        Setup.FindFirst();
                        Clear(Setup."User Security Id");
                        Setup.Modify();
                    end;
                    WorkerRow.Ready := true;
                    WorkerRow.Modify();
                    Sleep(2500);
                    Error('Roll back the pending eligibility change.');
                end;
            WorkerRow.Operation::Upload:
                begin
                    CreatePdf(TempBlob, WorkerRow.Worker);
                    TempBlob.CreateInStream(Content);
                    BindSubscription(this);
                    Intake.SaveUpload('first.pdf', Content, WorkItem);
                    UnbindSubscription(this);
                    WorkerRow."Work Item Id" := WorkItem.GetId();
                    WorkerRow."Source Id" := WorkItem.GetSourceId();
                    WorkerRow.Modify();
                end;
            WorkerRow.Operation::EditPolicy:
                begin
                    Source.Get(WorkerRow."Source Id");
                    Source.TestField(Name, Format(WorkerRow."Run Id"));
                    Source."Review Policy" := "PA Email Review Policy"::Never;
                    Source.Name := 'Uncommitted';
                    Source.Modify(true);
                    WorkerRow.Ready := true;
                    WorkerRow.Modify();
                    WorkerRow.WaitForReady(2);
                    Sleep(3000);
                    Error('Roll back the uncommitted Manual policy.');
                end;
        end;
    end;

    local procedure RegisterSender()
    var
        Sender: Record "PA Known Sender";
        WorkItem: Codeunit "PA Work Item";
    begin
        if not WorkItem.Load(WorkerRow."Work Item Id") or (WorkItem.GetSourceId() <> WorkerRow."Source Id") then
            Error('The test invoice was not found.');
        WorkerRow.Ready := true;
        WorkerRow.Modify();
        Commit();
        WorkerRow.WaitForReady(3 - WorkerRow.Worker);
        Sender.RecordIfNew(WorkItem);
        WorkerRow."Owner Session Id" := SessionId();
        WorkerRow.Modify();
    end;

    local procedure CheckImportRace()
    var
        Job: Record "Job Queue Entry";
    begin
        WorkerRow.InitializeImportJob(Job, 'AGENT');
        if WorkerRow.Operation = WorkerRow.Operation::SwitchFirst then
            WorkerRow.WaitForReady(2);
        // Use the committed dispatcher state without ever scheduling or invoking an importer.
        Job.Status := Job.Status::"In Process";
        Job.Insert(false);
        WorkerRow.Ready := true;
        WorkerRow.Modify();
        Commit();
        if WorkerRow.Operation = WorkerRow.Operation::ImportFirst then
            WorkerRow.WaitForReady(2);
        ClearLastError();
        if TryCheckStart(Job) then
            WorkerRow."Startup Result" := 'Started'
        else
            WorkerRow."Startup Result" := CopyStr(GetLastErrorText(), 1, MaxStrLen(WorkerRow."Startup Result"));
        WorkerRow.Modify();
        Job.Delete(false);
    end;

    [TryFunction]
    local procedure TryCheckStart(Job: Record "Job Queue Entry")
    var
        Store: Codeunit "PA Draft Based Setup Store";
    begin
        Store.CheckImportStart(Job);
    end;

    local procedure SaveLocation()
    var
        Location: Record "PA Outlook Setup";
    begin
        WorkerRow.Ready := true;
        WorkerRow.Modify();
        Commit();
        WorkerRow.WaitForReady(3 - WorkerRow.Worker);
        Location.Init();
        Location."Source Id" := WorkerRow."Source Id";
        Location."Email Account Id" := WorkerRow."Run Id";
        Location."Email Connector" := "Email Connector"::"Microsoft 365";
        Location."Folder Id" := WorkerRow."Item Id";
        Location."Inbox Folder Id" := 'localized-inbox-id';
        Location.Insert(true);
    end;

    local procedure HoldReservation()
    var
        RunManagement: Codeunit "PA Source Run Management";
        ActivationId: Guid;
    begin
        if not RunManagement.TryAcquireRun(WorkerRow."Source Id", ActivationId, true) then
            Error('Could not acquire the test source.');
        WorkerRow.Ready := true;
        WorkerRow.Modify();
        Commit();
        WorkerRow.WaitForReady(2);
        // End the session without releasing this test reservation.
    end;

    local procedure RunAdmissionWorker()
    var
        Source: Record "PA Source Setup";
        Dispatcher: Codeunit "PA Source Dispatcher";
        ActivationId: Guid;
    begin
        Source.Get(WorkerRow."Source Id");
        Source.TestField(Name, Format(WorkerRow."Run Id"));
        Source.TestField("Review Policy", "PA Email Review Policy"::Always);
        BindSubscription(this);
        if WorkerRow.Operation = WorkerRow.Operation::AdmitFirst then
            PrepareAndAdmitFirst(Source)
        else begin
            // The new session has no inbox. Both PDFs must come from committed work items.
            Dispatcher.SetRunContext(ActivationId, true);
            Dispatcher.RunSource(Source, this);
            if (LastFind = 0) or (DocumentCalls <> 0) or (ReceiptAttempts <> 0) then
                Error('Recovery must run discovery without fetching or preparing the email again.');
        end;
        UnbindSubscription(this);
        WorkerRow."Owner Session Id" := SessionId();
        WorkerRow.Ready := true;
        WorkerRow.Modify();
    end;

    local procedure PrepareAndAdmitFirst(Source: Record "PA Source Setup")
    var
        Item: Record "Payables Agent Work Item";
        RunManagement: Codeunit "PA Source Run Management";
        Attempt: Codeunit "PA Work Item Intake";
        ActivationId: Guid;
        Succeeded: Boolean;
        Failure: Text;
    begin
        AddItem('A', true);
        SetOriginal('A', WorkerRow."Linked Record");
        if not RunManagement.TryAcquireRun(Source.Id, ActivationId, true) then
            Error('The restart test could not claim its source.');
        ProcessThroughPreparation(RunManagement);
        Item.SetRange("Source Id", Source.Id);
        Item.FindFirst();
        Attempt.InitializeAdmission(Item.SystemId, RunManagement, '');
        Succeeded := Attempt.Run();
        if not Succeeded then
            Failure := GetLastErrorText();
        RunManagement.ReleaseRun();
        if not Succeeded then
            Error('First admission failed: %1', Failure);
    end;

    [EventSubscriber(ObjectType::Table, Database::"Payables Agent KPI", 'OnAfterInsertEvent', '', false, false)]
    local procedure TrackAdmissionKPI(var Rec: Record "Payables Agent KPI"; RunTrigger: Boolean)
    var
        Usage: Record "PA Source Session";
    begin
        if not (WorkerRow.Operation in [WorkerRow.Operation::AdmitFirst, WorkerRow.Operation::ResumeAdmission]) then
            exit;
        if Rec."Is Aggregate" or (Rec."KPI Scenario" <> "PA KPI Scenario"::"Agent Tasks Received") then
            exit;
        // Record the exact KPI detail in the admission transaction, including on an unexpected replay.
        Usage."Run Id" := WorkerRow."Run Id";
        Usage.Worker := -Rec.Id;
        Usage.Operation := Usage.Operation::AdmissionKPI;
        Usage."Source Id" := WorkerRow."Source Id";
        Usage."KPI Entry Id" := Rec.SystemId;
        Usage.Insert();
    end;

    [EventSubscriber(ObjectType::Table, Database::"PA Source Setup", 'OnBeforeInsertEvent', '', false, false)]
    local procedure WaitForOtherUpload(var Rec: Record "PA Source Setup"; RunTrigger: Boolean)
    begin
        if (Rec.Type <> "PA Source Type"::Upload) or IsNullGuid(WorkerRow."Run Id") then
            exit;
        Rec.Name := CopyStr(Format(WorkerRow."Run Id"), 1, MaxStrLen(Rec.Name));
        WorkerRow.Ready := true;
        WorkerRow.Modify();
        WorkerRow.WaitForReady(3 - WorkerRow.Worker);
    end;

    internal procedure PrepareCompany()
    var
        Agent: Record Agent;
        StoredSetup: Record "Payables Agent Setup";
        Setup: Codeunit "PA Setup";
        SetupUpdate: Codeunit "PA Setup Update";
        Fixtures: Codeunit "PA Test Fixtures";
        Version: Codeunit "PA V1V2 Flag";
        AlreadyActivated: Boolean;
    begin
        WorkerRow.CheckHttpBlocked();
        if Setup.TryFindAgent(Agent) then begin
            if not (Version.IsV2Active() and Setup.IsStoredAgentEnabled()) then
                Error('Use an isolated test company with an active V2 agent or no agent.');
            exit;
        end;
        HadSetup := StoredSetup.TryGetSetup();
        PreviousSetup := StoredSetup;
        Fixtures.PrepareEvaluationVersion(2);
        SetupUpdate.EnsureActivated(AlreadyActivated);
        if not AlreadyActivated then begin
            StoredSetup.FindFirst();
            CreatedAgentId := StoredSetup."User Security Id";
        end;
    end;

    // End the protected test body with a known error so both success and failure run the same cleanup.
    internal procedure CompleteScenario()
    begin
        Error(CompletedTok);
    end;

    internal procedure CleanupScenario() Failure: Text
    begin
        Failure := GetLastErrorText();
        if Failure = CompletedTok then
            Clear(Failure)
        else
            Failure += ' ' + GetLastErrorCallStack();
        RestoreCompany();
    end;

    internal procedure RestoreCompany()
    var
        Source: Record "PA Source Setup";
        Original: Record "Email Inbox";
        Setup: Record "Payables Agent Setup";
        Fixtures: Codeunit "PA Test Fixtures";
        OwnedId: Guid;
    begin
        foreach OwnedId in OwnedSources.Keys() do
            if Source.Get(OwnedId) then
                if Source.SystemId = OwnedSources.Get(OwnedId) then
                    CleanupSource(Source);
        Clear(OwnedSources);
        foreach OwnedId in OwnedOriginals do
            if Original.GetBySystemId(OwnedId) then
                Original.Delete();
        Clear(OwnedOriginals);
        if IsNullGuid(CreatedAgentId) then
            exit;
        if not Setup.TryGetSetup() or (Setup."User Security Id" <> CreatedAgentId) then
            exit;
        Fixtures.Reset();
        if HadSetup then
            PreviousSetup.Insert(false, true);
        Clear(CreatedAgentId);
    end;

    internal procedure CreateOriginal(): RecordId
    var
        Original: Record "Email Inbox";
    begin
        Original.Insert();
        OwnedOriginals.Add(Original.SystemId);
        exit(Original.RecordId());
    end;

    internal procedure CreateSource(var Source: Record "PA Source Setup")
    begin
        Clear(Source);
        Source.Id := CreateGuid();
        Source.Name := CopyStr(Format(Source.Id), 1, MaxStrLen(Source.Name));
        Source.Type := "PA Source Type"::Email;
        Source.Enabled := true;
        Source."Review Policy" := "PA Email Review Policy"::Always;
        Source."Retrieval Interval" := "PA Retrieval Interval"::EveryMinute;
        Source.Insert(true);
        OwnedSources.Add(Source.Id, Source.SystemId);
    end;

    // Tests that only need stored documents stop before task creation.
    internal procedure PrepareOnly(Source: Record "PA Source Setup")
    var
        RunManagement: Codeunit "PA Source Run Management";
        ActivationId: Guid;
    begin
        if not RunManagement.TryAcquireRun(Source.Id, ActivationId, true) then
            Error('The test source could not be claimed.');
        ProcessThroughPreparation(RunManagement);
        RunManagement.ReleaseRun();
    end;

    local procedure ProcessThroughPreparation(RunManagement: Codeunit "PA Source Run Management")
    var
        Receipts: Codeunit "PA Source Receipts";
        Discovery: Codeunit "PA Source Discovery";
        Preparation: Codeunit "PA Document Preparation";
    begin
        Receipts.RetryPending(RunManagement, this);
        Discovery.FindItems(RunManagement, this);
        Receipts.ConfirmNew(RunManagement, this);
        Preparation.ProcessPending(RunManagement, this);
    end;

    internal procedure PrepareRestart(Source: Record "PA Source Setup")
    var
        KPI: Record "Payables Agent KPI";
        Trial: Codeunit "PA Trial";
    begin
        Source.TestField(SystemId, OwnedSources.Get(Source.Id));
        Source.TestField("Review Policy", "PA Email Review Policy"::Always);
        TrialBefore := Trial.GetTrialInvoiceCount();
        if TrialBefore + 2 >= Trial.GetTrialInvoiceLimit() then
            Error('The restart test needs two trial invoices without exhausting the trial.');
        TrialStartedByTest := not Trial.CheckActiveAndEndIfExhausted();
        if TrialStartedByTest then
            Trial.StartTrial();
        if not Trial.CheckActiveAndEndIfExhausted() then
            Error('The restart test requires an available trial.');
        HadAggregate := KPI.GetAggregateKPI("PA KPI Scenario"::"Agent Tasks Received").Id <> 0;
        RestartSourceId := Source.Id;
    end;

    local procedure CleanupRestart(SourceId: Guid)
    var
        Sender: Record "PA Known Sender";
        Item: Record "Payables Agent Work Item";
        Task: Record "Agent Task";
        WorkItem: Codeunit "PA Work Item";
        TaskManagement: Codeunit "Agent Task";
    begin
        Sender.SetRange("Source Id", SourceId);
        Sender.SetRange(Email, 'supplier@example.com');
        Sender.DeleteAll();
        Item.SetRange("Source Id", SourceId);
        Item.SetFilter("Agent Task ID", '<>0');
        if Item.FindSet() then
            repeat
                WorkItem.Load(Item.SystemId);
                Task.Get(Item."Agent Task ID");
                Task.TestField("Company Name", CompanyName());
                Task.TestField("External ID", WorkItem.GetAgentTaskExternalId());
                Task.TestField("Created By", UserSecurityId());
                TaskManagement.StopTask(Task.ID, false);
                Item.Delete();
            until Item.Next() = 0;
        RestoreRestartUsage(SourceId);
    end;

    local procedure RestoreRestartUsage(SourceId: Guid)
    var
        Usage: Record "PA Source Session";
        Detail: Record "Payables Agent KPI";
        Aggregate: Record "Payables Agent KPI";
        Storage: Record "Isolated Storage";
        Trial: Codeunit "PA Trial";
        Added: Integer;
        Index: Integer;
    begin
        Usage.SetRange("Run Id", SourceId);
        Usage.SetRange(Operation, Usage.Operation::AdmissionKPI);
        if Usage.FindSet() then
            repeat
                Detail.GetBySystemId(Usage."KPI Entry Id");
                Detail.TestField("Is Aggregate", false);
                Detail.TestField("KPI Scenario", "PA KPI Scenario"::"Agent Tasks Received");
                Added += Detail.Count;
                Detail.Delete();
            until Usage.Next() = 0;

        // PA exposes reset/start/increment, but no decrement. Never reset another session's usage.
        Storage.LockTable();
        if Trial.GetTrialInvoiceCount() <> TrialBefore + Added then
            Error('Trial usage changed outside the restart test. The trial was not reset.');
        if TrialStartedByTest or (Added > 0) then begin
            Trial.ResetTrial();
            if not TrialStartedByTest then begin
                Trial.StartTrial();
                for Index := 1 to TrialBefore do
                    Trial.IncrementTrialInvoiceCount();
            end;
        end;
        if Added = 0 then
            exit;
        Aggregate.LockTable();
        Aggregate := Aggregate.GetAggregateKPI("PA KPI Scenario"::"Agent Tasks Received");
        Aggregate.Count -= Added;
        if (Aggregate.Count = 0) and not HadAggregate then
            Aggregate.Delete()
        else
            Aggregate.Modify();
    end;

    local procedure CleanupSource(Source: Record "PA Source Setup")
    var
        Job: Record "Job Queue Entry";
        Location: Record "PA Outlook Setup";
        Waiting: Record "PA Waiting Item";
        Observation: Record "PA Source Session";
        History: Record "Payables Agent Work Item";
        Schedule: Record "PA Retrieval Schedule";
        Entry: Record "PA Retention Entry";
    begin
        History.SetRange("Source Id", Source.Id);
        if History.FindSet() then
            repeat
                Entry.SetRange("Linked Record", History.RecordId());
                Entry.DeleteAll();
                if History."Linked Record".TableNo() = Database::"Email Inbox" then begin
                    Entry.SetRange("Linked Record", History."Linked Record");
                    Entry.DeleteAll();
                end;
            until History.Next() = 0;
        if Source.Id = RestartSourceId then
            CleanupRestart(Source.Id);
        if not IsNullGuid(EndActivationId) then
            if Schedule.Get(EndActivationId) then
                if Schedule."Scheduled Task ID" = Source.Id then
                    Schedule.Delete();
        History.SetRange("Source Id", Source.Id);
        History.SetRange("Agent Task ID", 0);
        History.DeleteAll();
        Waiting.SetRange("Source Id", Source.Id);
        Waiting.DeleteAll();
        Observation.SetRange("Source Id", Source.Id);
        Observation.SetFilter(Operation, '%1|%2', Observation.Operation::ImportFirst, Observation.Operation::SwitchFirst);
        if Observation.FindFirst() then
            if Job.Get(Observation."Run Id") then begin
                Job.TestField("Object ID to Run", 6147);
                Job.TestField(Status, Job.Status::"In Process");
                if IsNullGuid(Job."System Task ID") then
                    Job.Delete(false);
            end;
        Observation.SetRange(Operation);
        Observation.DeleteAll();
        if Location.Get(Source.Id) then
            Location.Delete();
        Source.Delete(false);
    end;

    internal procedure FailWaitingInsert(SourceId: Guid)
    begin
        WaitingFailureSource := SourceId;
    end;

    internal procedure EndActivationOnInsert(SourceId: Guid; ActivationId: Guid)
    begin
        EndActivationSource := SourceId;
        EndActivationId := ActivationId;
    end;

    internal procedure GetFirstRequest(): Record "PA Source Session"
    begin
        exit(FirstRequest);
    end;

    [EventSubscriber(ObjectType::Table, Database::"PA Waiting Item", 'OnAfterInsertEvent', '', false, false)]
    local procedure InterruptDiscovery(var Rec: Record "PA Waiting Item"; RunTrigger: Boolean)
    begin
        if Rec."Source Id" = WaitingFailureSource then
            Error('Simulated waiting insert failure.');
        if (Rec."Source Id" = EndActivationSource) and not IsNullGuid(EndActivationId) then begin
            Clear(EndActivationSource);
            EndActivation(Rec."Source Id");
        end;
    end;

    local procedure EndActivation(SourceId: Guid)
    var
        Worker: Record "PA Source Session";
        BackgroundSessions: Codeunit "Background Sessions Test Lib";
    begin
        Worker."Run Id" := SourceId;
        Worker."Activation Id" := EndActivationId;
        Worker.Operation := Worker.Operation::EndActivation;
        BackgroundSessions.WaitEnd(Worker.StartWorker(), true);
    end;

    internal procedure FailSecondPdf(SourceId: Guid)
    begin
        SecondPdfFailureSource := SourceId;
    end;

    internal procedure FailPreparationErrorWrite(SourceId: Guid; ItemId: Text[2048]; Silent: Boolean)
    begin
        FailureWriteSource := SourceId;
        FailureWriteItemId := ItemId;
        SilentFailureWrite := Silent;
    end;

    internal procedure EndActivationOnFailureWrite(SourceId: Guid; ItemId: Text[2048]; ActivationId: Guid)
    begin
        FailPreparationErrorWrite(SourceId, ItemId, false);
        EndActivationId := ActivationId;
    end;

    [EventSubscriber(ObjectType::Table, Database::"PA Waiting Item", 'OnAfterModifyEvent', '', false, false)]
    local procedure InterruptPreparationErrorWrite(var Rec: Record "PA Waiting Item"; var xRec: Record "PA Waiting Item"; RunTrigger: Boolean)
    begin
        if (Rec."Source Id" <> FailureWriteSource) or (Rec."Item Id" <> FailureWriteItemId) then
            exit;
        if (Rec.Attempts = 0) or (Rec."Last Error" = '') or (Rec."Preparation State" = "PA Preparation State"::Done) then
            exit;
        if not IsNullGuid(EndActivationId) then
            EndActivation(Rec."Source Id");
        if SilentFailureWrite then
            Error('');
        Error('Simulated failure writing the preparation error.');
    end;

    internal procedure FailRejectionSilently(SourceId: Guid)
    begin
        SilentRejectionSource := SourceId;
    end;

    [EventSubscriber(ObjectType::Table, Database::"Payables Agent Work Item", 'OnAfterInsertEvent', '', false, false)]
    local procedure InterruptWorkItemInsert(var Rec: Record "Payables Agent Work Item"; RunTrigger: Boolean)
    begin
        if (Rec."Source Id" = SilentRejectionSource) and (Rec."Admission Status" = "PA Work Item Admission Status"::Rejected) then
            Error('');
        if (Rec."Source Id" = SecondPdfFailureSource) and (Rec."File Name" = 'second.pdf') then
            Error('Simulated second PDF failure.');
    end;

    internal procedure SetDiscoveryFailure(Fail: Boolean)
    begin
        FailDiscovery := Fail;
    end;

    internal procedure SetInvalidItems(EmptyId: Text[2048]; MixedId: Text[2048])
    begin
        EmptyItemId := EmptyId;
        MixedItemId := MixedId;
    end;

    internal procedure IncludeFileRejection(ItemId: Text[2048])
    begin
        FileRejectionItemId := ItemId;
    end;

    internal procedure DocumentCount(): Integer
    begin
        exit(DocumentCalls);
    end;

    internal procedure ObserveReceipts()
    begin
        CheckDurability := true;
    end;

    internal procedure ReturnConfirmedItems()
    begin
        RediscoverConfirmed := true;
    end;

    internal procedure PrematureReceipts(): Integer
    begin
        exit(EarlyReceipts);
    end;

    internal procedure ReceiptCount(): Integer
    begin
        exit(ReceiptAttempts);
    end;

    internal procedure LastStartDate(): DateTime
    begin
        exit(LastStart);
    end;

    internal procedure ResetOrder()
    begin
        OperationNo := 0;
        FirstReceipt := 0;
        LastFind := 0;
    end;

    internal procedure FindPosition(): Integer
    begin
        exit(LastFind);
    end;

    internal procedure FirstReceiptPosition(): Integer
    begin
        exit(FirstReceipt);
    end;

    internal procedure AddItem(ItemId: Text[2048]; HasPdfs: Boolean)
    begin
        Inbox.Set(ItemId, HasPdfs);
        if Confirmed.Contains(ItemId) then
            Confirmed.Remove(ItemId);
    end;

    internal procedure SetOriginal(ItemId: Text[2048]; LinkedRecord: RecordId)
    begin
        Originals.Set(ItemId, LinkedRecord);
    end;

    internal procedure UseSameFileName(SameName: Boolean)
    begin
        SameFileName := SameName;
    end;

    internal procedure SetReceiptFailure(ItemId: Text[2048]; Fail: Boolean)
    begin
        ReceiptFailures.Set(ItemId, Fail);
    end;

    internal procedure SetDocumentFailure(ItemId: Text[2048]; Fail: Boolean)
    begin
        DocumentFailures.Set(ItemId, Fail);
    end;

    internal procedure FailDocumentsSilently(ItemId: Text[2048])
    begin
        SilentDocumentItemId := ItemId;
    end;

    procedure FindItems(Context: Codeunit "PA Find Items Context")
    var
        LinkedRecord: RecordId;
        ItemId: Text[2048];
        Remaining: Integer;
        AttachmentCount: Integer;
    begin
        OperationNo += 1;
        LastFind := OperationNo;
        LastStart := Context.GetStartDate();
        if FailDiscovery then
            Error('Simulated discovery failure.');
        if (WaitingFailureSource = Context.GetSourceId()) and not IsNullGuid(WaitingFailureSource) and IsNullGuid(FirstRequest."Run Id") then
            FirstRequest.Observe(Context.GetSourceId());
        Remaining := Context.GetRemainingItemLimit();
        foreach ItemId in Inbox.Keys() do begin
            if Remaining <= 0 then
                exit;
            if RediscoverConfirmed or not Confirmed.Contains(ItemId) then begin
                if not Originals.Get(ItemId, LinkedRecord) then
                    Clear(LinkedRecord);
                Context.AddItem(ItemId, LinkedRecord);
                if Inbox.Get(ItemId) then
                    AttachmentCount := 2
                else
                    AttachmentCount := 0;
                Context.SetMetadata('supplier@example.com', 'Supplier', ItemId, Context.GetStartDate(), AttachmentCount);
                Remaining -= 1;
            end;
        end;
    end;

    procedure MarkReceived(Source: Record "PA Source Setup"; ItemId: Text[2048])
    var
        Observation: Record "PA Source Session";
        Fail: Boolean;
    begin
        OperationNo += 1;
        ReceiptAttempts += 1;
        if FirstReceipt = 0 then
            FirstReceipt := OperationNo;
        if CheckDurability then begin
            Observation.Observe(Source.Id, ItemId);
            if Observation."Pending Count" <> 1 then
                EarlyReceipts += 1;
        end;
        if ReceiptFailures.Get(ItemId, Fail) and Fail then
            Error('Receipt failed for %1.', ItemId);
        if not Confirmed.Contains(ItemId) then
            Confirmed.Add(ItemId);
    end;

    procedure GetDocuments(Context: Codeunit "PA Get Documents Context")
    var
        TempBlob: Codeunit "Temp Blob";
        ItemId: Text[2048];
        Fail: Boolean;
    begin
        DocumentCalls += 1;
        ItemId := Context.GetItemId();
        if ItemId = SilentDocumentItemId then
            Error('');
        if DocumentFailures.Get(ItemId, Fail) and Fail then
            Error('Preparation failed for %1.', ItemId);
        if ItemId = EmptyItemId then
            exit;
        if not Inbox.Get(ItemId) then begin
            Context.Reject('No PDF attachment');
            exit;
        end;

        AddCheckedPdf(Context, TempBlob, 'first.pdf', 1);
        if ItemId = MixedItemId then begin
            Context.Reject('Whole rejection after a PDF');
            exit;
        end;
        if ItemId = FileRejectionItemId then
            Context.RejectFile('damaged.pdf', 'Damaged PDF');
        if SameFileName then
            AddCheckedPdf(Context, TempBlob, 'first.pdf', 2)
        else
            AddCheckedPdf(Context, TempBlob, 'second.pdf', 2);
    end;

    procedure OpenOriginal(WorkItem: Codeunit "PA Work Item")
    begin
        Error('The fake source has no original viewer.');
    end;

    local procedure AddCheckedPdf(Context: Codeunit "PA Get Documents Context"; var TempBlob: Codeunit "Temp Blob"; FileName: Text; PdfNo: Integer)
    var
        PdfDocument: Codeunit "PDF Document";
        Content: InStream;
    begin
        CreatePdf(TempBlob, PdfNo);
        TempBlob.CreateInStream(Content);
        if PdfDocument.GetPdfPageCount(Content) <> 1 then
            Error('Expected a single-page test PDF.');
        TempBlob.CreateInStream(Content);
        Context.AddPdf(FileName, Content);
    end;

    internal procedure CreatePdf(var TempBlob: Codeunit "Temp Blob"; PdfNo: Integer)
    var
        Base64Convert: Codeunit "Base64 Convert";
        Content: OutStream;
        Pdf: Text;
    begin
        // One blank page. Change the MediaBox height from 100 to 200 without moving the xref offsets.
        Pdf := 'JVBERi0xLjQKMSAwIG9iago8PCAvVHlwZSAvQ2F0YWxvZyAvUGFnZXMgMiAwIFIgPj4KZW5kb2JqCjIgMCBvYmoKPDwgL1R5cGUgL1BhZ2VzIC9LaWRzIFszIDAgUl0gL0NvdW50IDEgPj4K' +
            'ZW5kb2JqCjMgMCBvYmoKPDwgL1R5cGUgL1BhZ2UgL1BhcmVudCAyIDAgUiAvTWVkaWFCb3ggWzAgMCAxMDAgMTAwXSAvUmVzb3VyY2VzIDw8ID4+ID4+CmVuZG9iagp4cmVmCjAgNAow' +
            'MDAwMDAwMDAwIDY1NTM1IGYgCjAwMDAwMDAwMDkgMDAwMDAgbiAKMDAwMDAwMDA1OCAwMDAwMCBuIAowMDAwMDAwMTE1IDAwMDAwIG4gCnRyYWlsZXIKPDwgL1NpemUgNCAvUm9vdCAxIDAgUiA+PgpzdGFydHhyZWYKMjAzCiUlRU9GCg==';
        if PdfNo = 2 then
            Pdf := Pdf.Replace('MDAgMTAw', 'MDAgMjAw');
        TempBlob.CreateOutStream(Content);
        Base64Convert.FromBase64(Pdf, Content);
    end;
}
