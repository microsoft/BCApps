// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

using System.Agents;

codeunit 3345 "PA Work Item Intake"
{
    Access = Internal;
    InherentEntitlements = X;
    InherentPermissions = X;
    Permissions = tabledata Agent = R, tabledata "Agent Task" = R, tabledata "PA Known Sender" = R, tabledata "PA Source Setup" = R;

    var
        CurrentRun: Codeunit "PA Source Run Management";
        AdmissionItemId: Guid;
        AdmissionFailure: Text;
        AgentNotActiveErr: Label 'The Payables Agent is not active.', Comment = 'Payables Agent is a term, and should not be translated.';
        WorkItemNotCreatedErr: Label 'The invoice work item could not be created.';
        SenderRejectedReasonTxt: Label 'The sender policy rejected this source.';
        PdfMimeTypeTok: Label 'application/pdf', Locked = true;
        AdmissionFailedErr: Label 'The agent task could not be created. Admission will be retried.';
        TaskConflictErr: Label 'Task %1 already uses the external ID for work item %2 but is not linked to it. Check the task and work item before continuing.', Comment = '%1 = task ID, %2 = work item ID';
        SourceUnavailableErr: Label 'The source is not enabled for admission.';

    trigger OnRun()
    var
        Source: Record "PA Source Setup";
        Stored: Record "Payables Agent Work Item";
        WorkItem: Codeunit "PA Work Item";
    begin
        CurrentRun.GetOwnedSource(Source, true);
        Stored.ReadIsolation := IsolationLevel::UpdLock;
        if not Stored.GetBySystemId(AdmissionItemId) then
            exit;
        if (Stored."Source Id" <> Source.Id) or (Stored."Source Type" = "PA Source Type"::Upload) or
           (Stored."Admission Status" <> "PA Work Item Admission Status"::Received) or
           (Stored."Agent Task ID" <> 0) or Stored."Admission Blocked"
        then
            exit;
        if not WorkItem.Load(AdmissionItemId) then
            exit;
        if AdmissionFailure <> '' then
            WorkItem.RecordAdmissionFailure(AdmissionFailure, 0)
        else
            AdmitForDispatch(WorkItem);
        CurrentRun.CheckOwnership();
    end;

    internal procedure ReceivePdf(FileName: Text; PdfInStream: InStream): Guid
    var
        WorkItem: Codeunit "PA Work Item";
        DraftIntake: Codeunit "PA Draft Work Item Intake";
    begin
        if not WorkItem.CreateFromPdf(FileName, PdfInStream) then
            Error(WorkItemNotCreatedErr);
        if DraftIntake.TryProcessIncomingWorkItem(WorkItem.GetId()) then begin
            WorkItem.Refresh();
            exit(WorkItem.GetId());
        end;

        if not Admit(WorkItem) then
            Error(AgentNotActiveErr);
        exit(WorkItem.GetId());
    end;

    internal procedure ReceivePdf(FileName: Text; PdfInStream: InStream; var WorkItem: Codeunit "PA Work Item"): Boolean
    var
        DraftIntake: Codeunit "PA Draft Work Item Intake";
    begin
        Clear(WorkItem);
        if not WorkItem.CreateFromPdf(FileName, PdfInStream) then
            exit(false);
        if DraftIntake.TryProcessIncomingWorkItem(WorkItem.GetId()) then begin
            WorkItem.Refresh();
            exit(WorkItem.HasAgentTask());
        end;
        exit(Admit(WorkItem));
    end;

    internal procedure SaveUpload(FileName: Text; PdfInStream: InStream; var WorkItem: Codeunit "PA Work Item")
    var
        Source: Record "PA Source Setup";
        Context: Codeunit "PA Get Documents Context";
        LinkedRecord: RecordId;
        Provider: Interface "PA Source";
    begin
        Source.ReadIsolation := IsolationLevel::ReadCommitted;
        Source.Get(Source.EnsureManual());
        Context.Initialize(Source.Id, Format(CreateGuid(), 0, 4), LinkedRecord);
        Context.SetUpload(FileName, PdfInStream);
        Provider := Source.Type;
        Provider.GetDocuments(Context);
        SaveResults(Source, Context, WorkItem);
    end;

    internal procedure SaveResults(Source: Record "PA Source Setup"; Context: Codeunit "PA Get Documents Context"; var FirstWorkItem: Codeunit "PA Work Item")
    var
        Waiting: Record "PA Waiting Item";
        RunManagement: Codeunit "PA Source Run Management";
    begin
        Source.TestField(Type, "PA Source Type"::Upload);
        SaveResults(Source, Context, FirstWorkItem, Waiting, RunManagement);
    end;

    internal procedure SaveResults(Source: Record "PA Source Setup"; Context: Codeunit "PA Get Documents Context"; var FirstWorkItem: Codeunit "PA Work Item"; Waiting: Record "PA Waiting Item"; RunManagement: Codeunit "PA Source Run Management")
    var
        TempResult: Record "PA Source Result" temporary;
        Stored: Record "Payables Agent Work Item";
        Retention: Codeunit "PA Retention";
        PdfStream: InStream;
        FirstId: Guid;
        ItemMismatchErr: Label 'The documents do not belong to the waiting item.';
    begin
        Source.TestField(Id, Context.GetSourceId());
        if Source.Type <> "PA Source Type"::Upload then begin
            Source.TestField(Id, RunManagement.GetSourceId());
            Waiting.TestField("Source Id", Source.Id);
            if not Waiting.SameItemId(Waiting."Item Id", Context.GetItemId()) then
                Error(ItemMismatchErr);
        end;
        Context.CopyResults(TempResult);
        TempResult.FindSet();
        repeat
            Clear(Stored);
            if Source.Type = "PA Source Type"::Upload then begin
                Stored."Source Id" := Source.Id;
                Stored."Source Type" := Source.Type;
                Stored."Source Name" := Source.Name;
                Stored."Source Item Id" := Context.GetItemId();
            end else
                Waiting.CopySnapshotTo(Stored);
            Stored."Work Kind" := "PA Work Kind"::Create;
            Stored."File Name" := TempResult."File Name";
            if TempResult."Rejection Reason" = '' then begin
                TempResult.GetPdfStream(PdfStream);
                Stored."File Content".ImportStream(PdfStream, Stored."File Name", PdfMimeTypeTok);
                Stored."Content Type" := "PA Content Type"::PDF;
                Stored."Admission Status" := "PA Work Item Admission Status"::Received;
            end else begin
                Stored."Admission Status" := "PA Work Item Admission Status"::Rejected;
                Stored."Rejection Reason" := TempResult."Rejection Reason";
            end;
            if Source.Type <> "PA Source Type"::Upload then
                RunManagement.CheckOwnership();
            Stored.Insert(true);
            if Stored."Content Type" = "PA Content Type"::PDF then
                Retention.TrackDocument(Stored.SystemId);
            if IsNullGuid(FirstId) then
                FirstId := Stored.SystemId;
        until TempResult.Next() = 0;

        if not FirstWorkItem.Load(FirstId) then
            Error(WorkItemNotCreatedErr);
    end;

    internal procedure Admit(var WorkItem: Codeunit "PA Work Item"): Boolean
    begin
        exit(Admit(WorkItem, false, false, false) = "PA Admission Result"::Accepted);
    end;

    internal procedure AdmitUploadedPdf(var WorkItem: Codeunit "PA Work Item"; RequestReview: Boolean): Boolean
    begin
        if WorkItem.GetSourceType() <> "PA Source Type"::Upload then
            exit(false);
        exit(Admit(WorkItem, true, RequestReview, false) = "PA Admission Result"::Accepted);
    end;

    internal procedure AdmitPending(RunManagement: Codeunit "PA Source Run Management")
    var
        Stored: Record "Payables Agent Work Item";
        Pending: List of [Guid];
        ItemId: Guid;
        SaveError: Text;
    begin
        RunManagement.CheckOwnership();
        Stored.ReadIsolation := IsolationLevel::ReadCommitted;
        Stored.SetCurrentKey("Source Id", "Admission Status", "Admission Blocked", "Agent Task ID", "Entry No.");
        Stored.SetRange("Source Id", RunManagement.GetSourceId());
        Stored.SetRange("Admission Status", "PA Work Item Admission Status"::Received);
        Stored.SetRange("Admission Blocked", false);
        Stored.SetRange("Agent Task ID", 0);
        Stored.SetFilter("Source Type", '<>%1', "PA Source Type"::Upload);
        Stored.SetLoadFields(SystemId);
        if Stored.FindSet() then
            repeat
                Pending.Add(Stored.SystemId);
            until Stored.Next() = 0;
        foreach ItemId in Pending do
            AdmitOne(ItemId, RunManagement, SaveError);
        if SaveError <> '' then
            Error(SaveError);
    end;

    local procedure AdmitOne(ItemId: Guid; RunManagement: Codeunit "PA Source Run Management"; var SaveError: Text)
    var
        Attempt: Codeunit "PA Work Item Intake";
        FailureWriter: Codeunit "PA Work Item Intake";
        Failure: Text;
        SaveFailureErr: Label 'Could not save the admission error for work item %1. %2', Comment = '%1 = work item ID, %2 = error details';
    begin
        Attempt.InitializeAdmission(ItemId, RunManagement, '');
        ClearLastError();
        if Attempt.Run() then
            exit;
        Failure := GetLastErrorText();
        if Failure.Trim() = '' then
            Failure := AdmissionFailedErr;
        RunManagement.CheckOwnership();
        FailureWriter.InitializeAdmission(ItemId, RunManagement, Failure);
        ClearLastError();
        if not FailureWriter.Run() then begin
            SaveError := StrSubstNo(SaveFailureErr, ItemId, (GetLastErrorText() + ' ' + Failure).Trim());
            RunManagement.CheckOwnership();
        end;
    end;

    internal procedure InitializeAdmission(ItemId: Guid; RunManagement: Codeunit "PA Source Run Management"; Failure: Text)
    begin
        AdmissionItemId := ItemId;
        CurrentRun := RunManagement;
        AdmissionFailure := Failure;
    end;

    [CommitBehavior(CommitBehavior::Error)]
    internal procedure AdmitForDispatch(var WorkItem: Codeunit "PA Work Item"): Enum "PA Admission Result"
    begin
        WorkItem.LockForAdmission();
        if WorkItem.GetSourceType() = "PA Source Type"::Upload then
            Error(SourceUnavailableErr);
        exit(Admit(WorkItem, false, false, true));
    end;

    local procedure Admit(var WorkItem: Codeunit "PA Work Item"; OverrideReview: Boolean; RequestReview: Boolean; ForDispatch: Boolean): Enum "PA Admission Result"
    var
        Agent: Record Agent;
        AgentTask: Record "Agent Task";
        KnownSender: Record "PA Known Sender";
        Source: Record "PA Source Setup";
        KPI: Record "Payables Agent KPI";
        Setup: Codeunit "PA Setup";
        Instructions: Codeunit "PA Agent Instructions";
        Telemetry: Codeunit "PA Telemetry";
        Trial: Codeunit "PA Trial";
        KnownSenders: Codeunit "PA Known Senders";
        Receipts: Codeunit "PA Source Receipts";
        DraftIntake: Codeunit "PA Draft Work Item Intake";
        TaskBuilder: Codeunit "Agent Task Builder";
        MessageBuilder: Codeunit "Agent Task Message Builder";
        ReviewPolicy: Enum "PA Email Review Policy";
        ExternalId: Text[2048];
        TaskTitle: Text[150];
        MessageFrom: Text[250];
        Message: Text;
        RequiresReview: Boolean;
        ExcludeBilling: Boolean;
        UploadTitleLbl: Label 'Uploaded document %1', Comment = '%1 = file name';
        EmailTitleLbl: Label 'Document from %1', Comment = '%1 = sender';
        V2MessageLbl: Label 'A new document has been received. Your task is to create a Purchase Invoice in Business Central.', Locked = true;
    begin
        if not ForDispatch then
            WorkItem.Refresh();
        if WorkItem.GetAdmissionStatus() = "PA Work Item Admission Status"::Rejected then
            exit("PA Admission Result"::Rejected);
        if WorkItem.IsAdmissionBlocked() then
            exit("PA Admission Result"::NeedsAttention);
        if WorkItem.GetAgentTaskId() <> 0 then
            exit("PA Admission Result"::AlreadyAdmitted);
        if ForDispatch then begin
            if not Setup.TryGetSourceAgent(Agent) then begin
                WorkItem.RecordAdmissionFailure(AgentNotActiveErr, 0);
                exit("PA Admission Result"::RetryLater);
            end;
            Source.ReadIsolation := IsolationLevel::ReadCommitted;
            if not Source.Get(WorkItem.GetSourceId()) or not Source.Enabled then begin
                WorkItem.RecordAdmissionFailure(SourceUnavailableErr, 0);
                exit("PA Admission Result"::RetryLater);
            end;
            ReviewPolicy := Source."Review Policy";
        end else begin
            if not Setup.FindAgentAndReconcileSetup(Agent) then
                exit("PA Admission Result"::RetryLater);
            if (Agent."Agent Metadata Provider" <> "Agent Metadata Provider"::"Payables Agent") or (Agent.State = Agent.State::Disabled) then
                exit("PA Admission Result"::RetryLater);
        end;
        ExternalId := WorkItem.GetAgentTaskExternalId();
        AgentTask.ReadIsolation := IsolationLevel::ReadCommitted;
        AgentTask.SetRange("Company Name", CompanyName());
        AgentTask.SetRange("Agent User Security ID", Agent."User Security ID");
        AgentTask.SetRange("External ID", ExternalId);
        if AgentTask.FindFirst() then begin
            if ForDispatch then
                WorkItem.RecordAdmissionFailure(StrSubstNo(TaskConflictErr, AgentTask.ID, WorkItem.GetId()), AgentTask.ID);
            exit("PA Admission Result"::NeedsAttention);
        end;

        KnownSender.ReadIsolation := IsolationLevel::ReadCommitted;
        if WorkItem.GetSourceType() = "PA Source Type"::Email then
            if KnownSender.GetForWorkItem(WorkItem, KnownSender) then
                if KnownSender."Sender Policy" = "PA Sender Policy"::Reject then begin
                    WorkItem.MarkRejected(SenderRejectedReasonTxt);
                    if ForDispatch then
                        Receipts.CheckRejectedCleanup(WorkItem.GetLinkedRecord());
                    Telemetry.LogWorkItemRejected(WorkItem);
                    exit("PA Admission Result"::Rejected);
                end;

        Instructions.EnsureAgentInstructionsMatchConfiguration(Agent."User Security ID");
        case true of
            ForDispatch:
                RequiresReview := KnownSenders.ShouldRequestReview(WorkItem, ReviewPolicy);
            OverrideReview:
                RequiresReview := RequestReview;
            (WorkItem.GetSourceType() = "PA Source Type"::Upload) and not IsNullGuid(WorkItem.GetSourceId()):
                begin
                    Source.ReadIsolation := IsolationLevel::ReadCommitted;
                    Source.Get(WorkItem.GetSourceId());
                    RequiresReview := Source."Review Policy" = "PA Email Review Policy"::Always;
                end;
            else
                RequiresReview := KnownSenders.ShouldRequestReview(WorkItem);
        end;
        ExcludeBilling := false;
        if Trial.CheckActiveAndEndIfExhausted() then begin
            Trial.IncrementTrialInvoiceCount();
            Telemetry.LogTrialTaskCreated(Trial.GetTrialInvoiceCount(), Trial.GetTrialInvoiceLimit());
            ExcludeBilling := true;
        end;

        MessageFrom := CopyStr(WorkItem.GetFileName(), 1, 250);
        TaskTitle := CopyStr(StrSubstNo(UploadTitleLbl, MessageFrom), 1, 150);
        if WorkItem.GetSourceType() = "PA Source Type"::Email then begin
            MessageFrom := CopyStr(WorkItem.GetEmailFrom(), 1, 250);
            TaskTitle := CopyStr(StrSubstNo(EmailTitleLbl, MessageFrom), 1, 150);
        end;
        if not DraftIntake.TryGetAgentTaskMessage(WorkItem.GetId(), Message) then
            Message := V2MessageLbl;
        MessageBuilder
            .Initialize(MessageFrom, Message)
            .SetRequiresReview(RequiresReview)
            .SetMessageExternalID(ExternalId);
        AgentTask := TaskBuilder
            .Initialize(Agent."User Security ID", TaskTitle)
            .SetExternalId(ExternalId)
            .AddTaskMessage(MessageBuilder)
            .SetBillingContext(ExcludeBilling ? Enum::"Agent Task Billing Context"::Excluded : Enum::"Agent Task Billing Context"::Default)
            .Create();
        WorkItem.AssociateAgentTask(AgentTask.ID, ReviewPolicy);

        Telemetry.LogWorkItemAdmitted(WorkItem, RequiresReview);
        KPI.InsertKPIEntry("PA KPI Scenario"::"Agent Tasks Received");
        exit("PA Admission Result"::Accepted);
    end;
}
