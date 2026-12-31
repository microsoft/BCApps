// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

using Microsoft.eServices.EDocument;
using Microsoft.eServices.EDocument.Integration;
using Microsoft.eServices.EDocument.Processing.Import;
using Microsoft.EServices.EDocumentConnector.Microsoft365;
using System.Agents;
using System.Email;
using System.Threading;

// Owns the editable legacy mailbox proposal and its persisted monitoring configuration, without UI or commits.
codeunit 3338 "PA Draft Based Setup Store"
{
    Access = Internal;
    InherentEntitlements = X;
    InherentPermissions = X;
    Permissions = tabledata "Outlook Setup" = RIM,
                  tabledata "Payables Agent Setup" = R,
                  tabledata "Job Queue Entry" = R;

    var
        OutlookSetup: Record "Outlook Setup";
        OutlookSetupExists: Boolean;
        PayablesAgentEDocServiceTok: Label 'AGENT', Locked = true;
        ImportRunningErr: Label 'An email import is running. Wait for it to finish and try switching again.';
        ImportDisabledErr: Label 'This mailbox is managed by Payables Agent version 2. The earlier import cannot start.';

    internal procedure CheckImportStart(JobQueueEntry: Record "Job Queue Entry")
    var
        Setup: Record "Payables Agent Setup";
        Version: Codeunit "PA V1V2 Flag";
    begin
        if (JobQueueEntry."Object Type to Run" <> JobQueueEntry."Object Type to Run"::Codeunit) or
           (JobQueueEntry."Object ID to Run" <> Codeunit::"E-Document Import Job") or
           (JobQueueEntry."Record ID to Process" <> AgentServiceId())
        then
            exit;
        Setup.ReadIsolation := IsolationLevel::UpdLock;
        if Setup.TryGetSetup() then
            if Version.IsV2Active(Setup) then
                Error(ImportDisabledErr);
    end;

    internal procedure CheckImportIdle()
    var
        Setup: Record "Payables Agent Setup";
        Job: Record "Job Queue Entry";
    begin
        // The dispatcher commits In Process before the startup check. Foreground copies have a new job ID.
        Setup.ReadIsolation := IsolationLevel::UpdLock;
        Setup.FindFirst();
        Job.ReadIsolation := IsolationLevel::ReadCommitted;
        Job.SetRange("Object Type to Run", Job."Object Type to Run"::Codeunit);
        Job.SetRange("Object ID to Run", Codeunit::"E-Document Import Job");
        Job.SetRange("Record ID to Process", AgentServiceId());
        Job.SetRange(Status, Job.Status::"In Process");
        if not Job.IsEmpty() then
            Error(ImportRunningErr);
    end;

    local procedure AgentServiceId(): RecordId
    var
        Service: Record "E-Document Service";
    begin
        Service.Code := PayablesAgentEDocServiceTok;
        exit(Service.RecordId());
    end;

    [CommitBehavior(CommitBehavior::Error)]
    internal procedure HandoverToV2(var Setup: Record "Payables Agent Setup")
    var
        Previous: Record "Payables Agent Setup";
        Source: Record "PA Source Setup";
        Location: Record "PA Outlook Setup";
        LegacySender: Record "PA Known Sender";
        CopiedSender: Record "PA Known Sender";
        Agent: Record Agent;
        AgentManagement: Codeunit Agent;
        Version: Codeunit "PA V1V2 Flag";
        EmptySourceId: Guid;
        StaleSetupErr: Label 'The Payables Agent settings changed. Refresh the page before switching.';
        CopiedSourceLbl: Label 'Outlook from version 1';
    begin
        Source.CheckAdministrator();
        CheckImportIdle();
        Previous.ReadIsolation := IsolationLevel::UpdLock;
        Previous.Get(Setup.Id);
        if Version.IsV2Active(Previous) or not Version.IsV2Active(Setup) or (Previous.SystemRowVersion <> Setup.SystemRowVersion) then
            Error(StaleSetupErr);

        OutlookSetup.ReadIsolation := IsolationLevel::UpdLock;
        OutlookSetupExists := OutlookSetup.FindFirst();
        LegacySender.ReadIsolation := IsolationLevel::UpdLock;
        LegacySender.SetRange("Source Id", EmptySourceId);
        if OutlookSetupExists and not IsNullGuid(OutlookSetup."Email Account ID") then begin
            Source.Id := CreateGuid();
            Source.Name := CopiedSourceLbl;
            Source.Type := "PA Source Type"::Email;
            Source."Retrieval Interval" := "PA Retrieval Interval"::EveryMinute;
            Source."Review Policy" := "PA Email Review Policy"::Unset;
            Source."First Enable After Handover" := true;
            Source.Enabled := false;
            Source.Insert(true);
            Location.Init();
            Location."Source Id" := Source.Id;
            Location."Email Account Id" := OutlookSetup."Email Account ID";
            Location."Email Connector" := OutlookSetup."Email Connector";
            Location."Folder Id" := OutlookSetup."Email Folder Id";
            Location."Folder Name" := OutlookSetup."Email Folder";
            Location."Monitoring Consent" := OutlookSetup."Consent Received";
            Location.Insert(true);
            if LegacySender.FindSet() then
                repeat
                    Clear(CopiedSender);
                    CopiedSender."Source Id" := Source.Id;
                    CopiedSender.Email := LegacySender.Email;
                    CopiedSender."Sender Policy" := LegacySender."Sender Policy";
                    CopiedSender.Insert(true);
                until LegacySender.Next() = 0;
        end;

        DisableMonitoring();
        if not IsNullGuid(Previous."User Security Id") then
            if Agent.Get(Previous."User Security Id") then begin
                Agent.TestField("Agent Metadata Provider", "Agent Metadata Provider"::"Payables Agent");
                AgentManagement.Deactivate(Previous."User Security Id");
            end;
        Setup."Monitor Outlook" := false;
        Setup."V2 Switch At" := CurrentDateTime();
        if not IsNullGuid(Source.Id) then begin
            Source."Start Date" := Setup."V2 Switch At";
            Source.Modify(true);
        end;
        Source.EnsureManual();
    end;

    internal procedure LoadStored()
    begin
        Clear(OutlookSetup);
        OutlookSetupExists := OutlookSetup.FindFirst();
    end;

    internal procedure ResetProposal()
    begin
        Clear(OutlookSetup);
        OutlookSetupExists := true;
    end;

    internal procedure HasMailboxProposal(): Boolean
    begin
        exit(OutlookSetupExists);
    end;

    internal procedure SetMailboxSelection(AccountId: Guid; FolderName: Text[2048]; FolderId: Text[2048])
    begin
        OutlookSetup."Email Account ID" := AccountId;
        OutlookSetup."Email Folder" := FolderName;
        OutlookSetup."Email Folder Id" := FolderId;
        OutlookSetupExists := true;
    end;

    internal procedure GetEmailAccountId(): Guid
    begin
        exit(OutlookSetup."Email Account ID");
    end;

    internal procedure GetEmailFolder(): Text[2048]
    begin
        exit(OutlookSetup."Email Folder");
    end;

    internal procedure GetEmailFolderId(): Text[2048]
    begin
        exit(OutlookSetup."Email Folder Id");
    end;

    internal procedure GetEmailMonitoringConsent(): Boolean
    begin
        exit(OutlookSetup."Consent Received");
    end;

    internal procedure SetEmailMonitoringConsent(Value: Boolean)
    begin
        OutlookSetup."Consent Received" := Value;
    end;

    internal procedure GetLastSyncAt(): DateTime
    begin
        exit(OutlookSetup."Last Sync At");
    end;

    internal procedure GetOrCreateService() EDocumentService: Record "E-Document Service"
    var
        EDocServiceSupportedType: Record "E-Doc. Service Supported Type";
    begin
        if not EDocumentService.Get(PayablesAgentEDocServiceTok) then begin
            EDocumentService.Code := PayablesAgentEDocServiceTok;
            EDocumentService.Insert(true);
        end;
        EDocServiceSupportedType.InsertDefaultIfMissing(EDocumentService.Code, "E-Document Type"::"Purchase Invoice", "E-Doc. Supp. Type Direction"::Incoming);
        EDocServiceSupportedType.InsertDefaultIfMissing(EDocumentService.Code, "E-Document Type"::"Purchase Credit Memo", "E-Doc. Supp. Type Direction"::Incoming);
    end;

    internal procedure AllowCreditMemos()
    var
        EDocumentService: Record "E-Document Service";
        EDocServiceSupportedType: Record "E-Doc. Service Supported Type";
    begin
        if EDocumentService.Get(PayablesAgentEDocServiceTok) then
            EDocServiceSupportedType.InsertDefaultIfMissing(EDocumentService.Code, "E-Document Type"::"Purchase Credit Memo", "E-Doc. Supp. Type Direction"::Incoming);
    end;

    internal procedure Synchronize(Enabling: Boolean; Monitoring: Boolean; AccountId: Guid; FolderName: Text[2048]; FolderId: Text[2048]; Consent: Boolean)
    var
        StoredOutlookSetup: Record "Outlook Setup";
        OutlookSetupExistedPreviously: Boolean;
        EmailAccountChanged: Boolean;
    begin
        OutlookSetupExistedPreviously := StoredOutlookSetup.FindFirst();
        EmailAccountChanged := StoredOutlookSetup."Email Account ID" <> AccountId;
        StoredOutlookSetup."Email Account ID" := AccountId;
        StoredOutlookSetup."Email Connector" := "Email Connector"::"Microsoft 365";
        StoredOutlookSetup."Email Folder" := FolderName;
        StoredOutlookSetup."Email Folder Id" := FolderId;
        StoredOutlookSetup."Consent Received" := Consent;
        if EmailAccountChanged then
            StoredOutlookSetup."Last Sync At" := 0DT;
        if OutlookSetupExistedPreviously then
            StoredOutlookSetup.Modify()
        else
            StoredOutlookSetup.Insert();

        OutlookSetup := StoredOutlookSetup;
        OutlookSetupExists := true;
        SynchronizeService(Enabling, EmailAccountChanged, Monitoring);
    end;

    internal procedure DisableMonitoring()
    var
        EDocumentService: Record "E-Document Service";
    begin
        if EDocumentService.Get(PayablesAgentEDocServiceTok) then begin
            EDocumentService.Validate("Auto Import", false);
            EDocumentService.Modify();
        end;
    end;

    local procedure SynchronizeService(Enabling: Boolean; ReactivateAutoImport: Boolean; Monitoring: Boolean)
    var
        EDocumentService: Record "E-Document Service";
        StoredOutlookSetup: Record "Outlook Setup";
        SupportedType: Record "E-Doc. Service Supported Type";
    begin
        if not Enabling then begin
            DisableMonitoring();
            exit;
        end;
        if not EDocumentService.Get(PayablesAgentEDocServiceTok) then begin
            EDocumentService.Code := PayablesAgentEDocServiceTok;
            EDocumentService.Insert(true);
        end;
        SupportedType.InsertDefaultIfMissing(EDocumentService.Code, "E-Document Type"::"Purchase Invoice", "E-Doc. Supp. Type Direction"::Incoming);
        SupportedType.InsertDefaultIfMissing(EDocumentService.Code, "E-Document Type"::"Purchase Credit Memo", "E-Doc. Supp. Type Direction"::Incoming);
        EDocumentService.Validate("Automatic Import Processing", "E-Doc. Automatic Processing"::No);
        EDocumentService.Validate("Import Process", "E-Document Import Process"::"Version 2.0");
        Clear(EDocumentService."Import Start Time");
        EDocumentService."Import Minutes between runs" := 1;
        EDocumentService."Verify Purch. Total Amounts" := true;
        EDocumentService.Modify();
        if ReactivateAutoImport then
            EDocumentService.Validate("Auto Import", false);
        if Monitoring then begin
            EDocumentService.Validate("Service Integration V2", "Service Integration"::Outlook);
            EDocumentService.Validate("Auto Import", true);
            StoredOutlookSetup.FindFirst();
            StoredOutlookSetup.Validate(Enabled, true);
            StoredOutlookSetup.Modify();
        end else
            EDocumentService.Validate("Auto Import", false);
        EDocumentService.Modify();
    end;
}
