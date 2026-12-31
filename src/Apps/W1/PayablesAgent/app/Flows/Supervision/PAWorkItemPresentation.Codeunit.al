// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

using Microsoft.Utilities;
using System.Agents;
using System.Agents.TaskPane;
using System.Utilities;

// Rebuilds scoped task/source projections and owns human navigation and formatting.
codeunit 3330 "PA Work Item Presentation"
{
    Access = Internal;
    InherentEntitlements = X;
    InherentPermissions = X;
    Permissions = tabledata "Agent Task" = R, tabledata "Agent Task Message" = R, tabledata "PA Source Setup" = R;

    var
        WorkItemNameTxt: Label 'Work item %1', Comment = '%1 = list row number';
        RejectedWorkItemNameTxt: Label 'Rejected work item %1', Comment = '%1 = list row number';
        WaitingNameTxt: Label 'Email %1', Comment = '%1 = waiting entry number';
        ManualRetryTxt: Label 'Use Retrieve now on the source to retry.';
        ScheduledRetryTxt: Label 'The agent will retry on the next retrieval.';
        PausedTxt: Label 'Retry processing or reject this email.';
        ConflictTxt: Label 'Check the conflicting task and work item. Automatic retries are blocked.';
        DisabledSourceTxt: Label 'Enable the source to resume processing.';
        InactiveAgentTxt: Label 'Activate the Payables Agent to resume processing.';
        InactiveAgentErr: Label 'The Payables Agent is not active.';
        EmailSourceTxt: Label 'Email from %1: %2', Comment = '%1 = sender, %2 = subject';
        PdfSourceTxt: Label 'PDF file %1', Comment = '%1 = file name';
        PurchaseDocumentTxt: Label 'Purchase %1 %2', Comment = '%1 = document type, %2 = number';
        PostedInvoiceTxt: Label 'Posted purchase invoice %1', Comment = '%1 = document number';
        PostedCreditMemoTxt: Label 'Posted purchase credit memo %1', Comment = '%1 = document number';
        NoOutcomeErr: Label 'The outcome is no longer available.';
        SourceNotAvailableErr: Label 'The source of this work item is no longer available.';
        AgentTaskNotFoundErr: Label 'The agent task is no longer available.';
        OutlookWebLinkTok: Label 'https://outlook.office365.com/owa/?ItemID=%1&exvsurl=1&viewmodel=ReadMessageItem', Locked = true;
        SourceWarnings: Dictionary of [Guid, Text];

    internal procedure RefreshSourceWarnings(): Boolean
    var
        Source: Record "PA Source Setup";
        Scheduler: Codeunit "PA Source Scheduler";
        Warning: Notification;
        CurrentWarnings: Dictionary of [Guid, Text];
        SourceId: Guid;
        ScheduledUser: Text;
        PreviousMessage: Text;
        ViewSourceLbl: Label 'View source';
    begin
        Source.FilterNeedingAttention();
        if Source.FindSet() then begin
            ScheduledUser := Scheduler.RunsAs();
            repeat
                Clear(Warning);
                Warning.Id := Source.Id;
                Warning.Scope := NotificationScope::LocalScope;
                Warning.Message := SourceWarningText(Source, ScheduledUser);
                CurrentWarnings.Add(Source.Id, Warning.Message);
                if not SourceWarnings.Get(Source.Id, PreviousMessage) or (PreviousMessage <> Warning.Message) then begin
                    Warning.AddAction(ViewSourceLbl, Codeunit::"PA Work Item Presentation", 'ViewSource');
                    Warning.Send();
                end;
            until Source.Next() = 0;
        end;
        foreach SourceId in SourceWarnings.Keys() do
            if not CurrentWarnings.ContainsKey(SourceId) then begin
                Clear(Warning);
                Warning.Id := SourceId;
                Warning.Recall();
            end;
        SourceWarnings := CurrentWarnings;
        exit(SourceWarnings.Count() > 0);
    end;

    internal procedure ViewSource(Warning: Notification)
    var
        Source: Record "PA Source Setup";
    begin
        Source.CheckPageAccess();
        if not Source.Get(Warning.Id) then
            Error(SourceNotAvailableErr);
        Source.SetRecFilter();
        Page.Run(Page::"PA Sources", Source);
    end;

    local procedure SourceWarningText(Source: Record "PA Source Setup"; ScheduledUser: Text): Text
    var
        WarningText: Text;
        WarningLbl: Label '%1 needs attention. Newer invoices may be delayed while processing of saved work continues.', Comment = '%1 = source name';
        ReceiptLbl: Label 'Pending receipts: %1. Last tagging attempt: %2.', Comment = '%1 = number of emails, %2 = attempt date and time';
        ManualLbl: Label 'Check the source before retrying manually.';
        NextRetryLbl: Label 'Runs as %1. Next retrieval due: %2.', Comment = '%1 = scheduled user, %2 = next attempt date and time';
    begin
        WarningText := StrSubstNo(WarningLbl, Source.Name);
        if Source."Receipt Warning" then
            WarningText += ' ' + StrSubstNo(ReceiptLbl, Source.PendingReceiptCount(), Source."Last Receipt Attempt");
        if not Source.Enabled then
            exit(WarningText + ' ' + DisabledSourceTxt);
        if (ScheduledUser = '') or (Source.NextScheduledAttempt() = 0DT) then
            exit(WarningText + ' ' + ManualLbl);
        exit(WarningText + ' ' + StrSubstNo(NextRetryLbl, ScheduledUser, Source.NextScheduledAttempt()));
    end;

    internal procedure LoadAllRows(var TempRows: Record "PA Work Item List Row" temporary)
    var
        WorkItems: Codeunit "PA Work Item Collection";
    begin
        TempRows.Reset();
        TempRows.DeleteAll();
        WorkItems.OpenAll();
        InsertCollectionRows(TempRows, WorkItems);
    end;

    internal procedure LoadRowsByState(State: Enum "PA Work Item State"; var TempRows: Record "PA Work Item List Row" temporary)
    var
        WorkItems: Codeunit "PA Work Item Collection";
    begin
        TempRows.Reset();
        TempRows.DeleteAll();
        WorkItems.OpenByState(State);
        InsertCollectionRows(TempRows, WorkItems);
    end;

    internal procedure PopulateRow(var TempRow: Record "PA Work Item List Row" temporary; WorkItem: Codeunit "PA Work Item")
    var
        AgentAccess: Codeunit "PA Agent Access";
        Version: Codeunit "PA V1V2 Flag";
    begin
        ClearWorkItemRow(TempRow);
        TempRow."Work Item ID" := WorkItem.GetId();
        TempRow."Created At" := WorkItem.GetCreatedAt();
        TempRow."Updated At" := WorkItem.GetUpdatedAt();
        TempRow."Source Type" := WorkItem.GetSourceType();
        TempRow."Conflicting Task ID" := WorkItem.GetConflictingTaskId();
        TempRow."Last Error" := WorkItem.GetAdmissionError();
        if not (AgentAccess.IsAgentView() and Version.IsV2Active()) then begin
            TempRow."Source Name" := WorkItem.GetSourceName();
            TempRow."Email From" := CopyStr(WorkItem.GetEmailFrom(), 1, MaxStrLen(TempRow."Email From"));
            TempRow."Email Subject" := CopyStr(WorkItem.GetEmailSubject(), 1, MaxStrLen(TempRow."Email Subject"));
            TempRow."File Name" := CopyStr(WorkItem.GetFileName(), 1, MaxStrLen(TempRow."File Name"));
            TempRow."Has Pdf" := WorkItem.HasPdf();
            TempRow."Sender Name" := CopyStr(WorkItem.GetSenderName(), 1, MaxStrLen(TempRow."Sender Name"));
            TempRow."Email Received At" := WorkItem.GetEmailReceivedAt();
            TempRow."Email External Id" := CopyStr(WorkItem.GetEmailExternalId(), 1, MaxStrLen(TempRow."Email External Id"));
        end;
        TempRow."Agent Task ID" := WorkItem.GetAgentTaskId();
        TempRow."Has Agent Task" := WorkItem.HasAgentTask();
        TempRow.Outcome := WorkItem.GetOutcome();
        TempRow.State := WorkItem.GetState();
        TempRow."Admission Status" := WorkItem.GetAdmissionStatus();
        TempRow."Rejection Reason" := CopyStr(WorkItem.GetRejectionReason(), 1, MaxStrLen(TempRow."Rejection Reason"));
        TempRow."Can Extract Text" := WorkItem.CanExtractText();
        TempRow."Can Register Outcome" := WorkItem.CanRegisterOutcome();
        if WorkItem.HasAgentTask() then
            TempRow."Agent Task Status" := WorkItem.GetAgentTaskStatus();
        if not WorkItem.HasAgentTask() and (TempRow."Admission Status" = "PA Work Item Admission Status"::Received) then begin
            TempRow.Attempts := WorkItem.GetAdmissionAttempts();
            if WorkItem.IsAdmissionBlocked() then
                TempRow."Next Step" := ConflictTxt
            else
                if TempRow."Source Type" <> "PA Source Type"::Upload then
                    SetRetryGuidance(TempRow, WorkItem.GetSourceId());
        end;
        TempRow.Name := CopyStr(StrSubstNo(WorkItemNameTxt, TempRow."Entry No."), 1, MaxStrLen(TempRow.Name));
        if TempRow.State = "PA Work Item State"::Rejected then
            TempRow.Name := CopyStr(StrSubstNo(RejectedWorkItemNameTxt, TempRow."Entry No."), 1, MaxStrLen(TempRow.Name));
        if WorkItem.GetTitle() <> '' then
            TempRow.Name := CopyStr(WorkItem.GetTitle(), 1, MaxStrLen(TempRow.Name));
        PopulateDescriptions(TempRow);
    end;

    internal procedure DrillDownByState(State: Enum "PA Work Item State")
    var
        TasksPage: Page "Payables Agent Work Items";
    begin
        TasksPage.OpenByState(State);
        TasksPage.Run();
    end;

    internal procedure GetMessagePageId(MessageId: Guid): Integer
    var
        Message: Record "Agent Task Message";
        WorkItem: Codeunit "PA Work Item";
    begin
        Message.SetRange(ID, MessageId);
        if not Message.FindFirst() then
            exit(0);
        if not WorkItem.LoadByAgentTaskId(Message."Task ID") then
            exit(0);
        if WorkItem.GetSourceType() = "PA Source Type"::Email then
            exit(Page::"PA Agent Email Task");
        if (WorkItem.GetSourceType() = "PA Source Type"::Upload) or WorkItem.HasPdf() then
            exit(Page::"PA Agent Upload Task");
        exit(0);
    end;

    internal procedure OpenOriginal(WorkItem: Codeunit "PA Work Item")
    var
        Provider: Interface "PA Source";
        AgentAccess: Codeunit "PA Agent Access";
    begin
        if AgentAccess.IsAgentView() then
            Error(SourceNotAvailableErr);
        Provider := WorkItem.GetSourceType();
        Provider.OpenOriginal(WorkItem);
    end;

    internal procedure OpenSource(WorkItem: Codeunit "PA Work Item")
    begin
        if WorkItem.GetSourceType() = "PA Source Type"::Email then
            OpenSourceEmail(WorkItem)
        else
            OpenSourcePdf(WorkItem);
    end;

    internal procedure OpenSourceEmail(WorkItem: Codeunit "PA Work Item")
    var
        EmailPage: Page "PA Email Review";
    begin
        if WorkItem.GetSourceType() <> "PA Source Type"::Email then
            Error(SourceNotAvailableErr);
        EmailPage.SetWorkItem(WorkItem);
        EmailPage.Run();
    end;

    internal procedure OpenSourcePdf(WorkItem: Codeunit "PA Work Item")
    begin
        if not WorkItem.HasPdf() then
            Error(SourceNotAvailableErr);
        ViewSourcePdf(WorkItem);
    end;

    internal procedure ViewSourcePdf(WorkItem: Codeunit "PA Work Item")
    var
        Blob: Codeunit "Temp Blob";
        Stream: InStream;
        FileName: Text;
    begin
        if not WorkItem.GetSourcePdf(Blob, FileName) then
            Error(SourceNotAvailableErr);
        Blob.CreateInStream(Stream);
        if File.ViewFromStream(Stream, FileName, true) then
            exit;
        DownloadSourcePdf(WorkItem);
    end;

    internal procedure DownloadSourcePdf(WorkItem: Codeunit "PA Work Item")
    var
        Blob: Codeunit "Temp Blob";
        Stream: InStream;
        FileName: Text;
    begin
        if not WorkItem.GetSourcePdf(Blob, FileName) then
            Error(SourceNotAvailableErr);
        Blob.CreateInStream(Stream);
        DownloadFromStream(Stream, '', '', '', FileName);
    end;

    internal procedure GetEmailWebLink(WorkItem: Codeunit "PA Work Item"): Text
    var
        ExternalId: Text;
    begin
        ExternalId := WorkItem.GetEmailExternalId();
        if ExternalId = '' then
            exit('');
        exit(StrSubstNo(OutlookWebLinkTok, ExternalId));
    end;

    internal procedure OpenAgentTask(AgentTaskId: BigInteger)
    var
        AgentTask: Record "Agent Task";
        AgentTaskManagement: Codeunit "Agent Task";
        TaskPane: Codeunit "Task Pane";
    begin
        if AgentTaskId = 0 then
            exit;
        if not AgentTask.Get(AgentTaskId) then
            Error(AgentTaskNotFoundErr);
        if AgentTask."Agent Substate" = AgentTask."Agent Substate"::Archived then
            AgentTaskManagement.OpenAgentTaskLogEntries(AgentTaskId)
        else
            TaskPane.ShowTask(AgentTaskId);
    end;

    internal procedure OpenOutcome(WorkItem: Codeunit "PA Work Item")
    var
        PageManagement: Codeunit "Page Management";
        Outcome: RecordId;
        OutcomeRef: RecordRef;
    begin
        Outcome := WorkItem.GetOutcome();
        if Outcome.TableNo = 0 then
            Error(NoOutcomeErr);
        if not OutcomeRef.Get(Outcome) then
            Error(NoOutcomeErr);
        PageManagement.PageRun(OutcomeRef);
    end;

    local procedure InsertCollectionRows(var TempRows: Record "PA Work Item List Row" temporary; var WorkItems: Codeunit "PA Work Item Collection")
    var
        Waiting: Record "PA Waiting Item";
        WorkItem: Codeunit "PA Work Item";
        RowNo: BigInteger;
    begin
        while WorkItems.Next(WorkItem) do begin
            RowNo += 1;
            TempRows.Init();
            TempRows."Entry No." := RowNo;
            PopulateRow(TempRows, WorkItem);
            TempRows.Insert();
        end;
        while WorkItems.NextWaiting(Waiting) do begin
            RowNo += 1;
            TempRows.Init();
            TempRows."Entry No." := RowNo;
            TempRows."Waiting Entry No." := Waiting."Entry No.";
            TempRows.Name := CopyStr(StrSubstNo(WaitingNameTxt, Waiting."Entry No."), 1, MaxStrLen(TempRows.Name));
            TempRows."Source Name" := Waiting."Source Name";
            TempRows."Source Type" := Waiting."Source Type";
            TempRows."Email From" := Waiting."Sender Address";
            TempRows."Email Subject" := Waiting.Subject;
            TempRows."Sender Name" := Waiting."Sender Name";
            TempRows."Email Received At" := Waiting."Received At";
            TempRows."Created At" := Waiting."First Intake At";
            TempRows."Updated At" := Waiting.SystemModifiedAt;
            TempRows.Attempts := Waiting.Attempts;
            TempRows."Last Error" := Waiting."Last Error";
            TempRows.State := WorkItems.WaitingState(Waiting);
            if TempRows.State = "PA Work Item State"::"Needs Attention" then
                TempRows."Next Step" := PausedTxt
            else
                SetRetryGuidance(TempRows, Waiting."Source Id");
            PopulateDescriptions(TempRows);
            TempRows.Insert();
        end;
    end;

    local procedure SetRetryGuidance(var TempRow: Record "PA Work Item List Row" temporary; SourceId: Guid)
    var
        Source: Record "PA Source Setup";
        Setup: Codeunit "PA Setup";
    begin
        Source.ReadIsolation := IsolationLevel::ReadCommitted;
        if not Source.Get(SourceId) or not Source.Enabled then begin
            TempRow."Next Step" := DisabledSourceTxt;
            exit;
        end;
        if not Setup.CanProcessSources() then begin
            if TempRow."Last Error" = '' then
                TempRow."Last Error" := InactiveAgentErr;
            TempRow."Next Step" := InactiveAgentTxt;
            exit;
        end;
        if Source."Retrieval Interval" = "PA Retrieval Interval"::Manual then
            TempRow."Next Step" := ManualRetryTxt
        else
            TempRow."Next Step" := ScheduledRetryTxt;
    end;

    local procedure ClearWorkItemRow(var TempRow: Record "PA Work Item List Row" temporary)
    var
        RowNo: BigInteger;
    begin
        RowNo := TempRow."Entry No.";
        Clear(TempRow);
        TempRow."Entry No." := RowNo;
    end;

    local procedure PopulateDescriptions(var TempRow: Record "PA Work Item List Row" temporary)
    var
        TempFacts: Record "PA Purchase Outcome Facts" temporary;
        PurchaseOutcomes: Codeunit "PA Purchase Outcomes";
    begin
        TempRow."Source Description" := CopyStr(DescribeSource(TempRow), 1, MaxStrLen(TempRow."Source Description"));
        if PurchaseOutcomes.TryGetFacts(TempRow.Outcome, TempFacts) then begin
            TempRow."Vendor No." := TempFacts."Vendor No.";
            TempRow."Result Description" := CopyStr(DescribeOutcome(TempFacts), 1, MaxStrLen(TempRow."Result Description"));
        end else
            if TempRow.Outcome.TableNo <> 0 then
                TempRow."Result Description" := CopyStr(Format(TempRow.Outcome), 1, MaxStrLen(TempRow."Result Description"));
    end;

    local procedure DescribeSource(Data: Record "PA Work Item List Row"): Text
    begin
        if Data."Source Type" = "PA Source Type"::Email then
            exit(StrSubstNo(EmailSourceTxt, Data."Email From", Data."Email Subject"));
        if Data."Has Pdf" then
            exit(StrSubstNo(PdfSourceTxt, Data."File Name"));
        exit('');
    end;

    local procedure DescribeOutcome(TempFacts: Record "PA Purchase Outcome Facts" temporary): Text
    begin
        if not TempFacts.Posted then
            exit(StrSubstNo(PurchaseDocumentTxt, TempFacts."Document Type", TempFacts."Document No."));
        if TempFacts."Document Type" = TempFacts."Document Type"::"Credit Memo" then
            exit(StrSubstNo(PostedCreditMemoTxt, TempFacts."Document No."));
        exit(StrSubstNo(PostedInvoiceTxt, TempFacts."Document No."));
    end;
}
