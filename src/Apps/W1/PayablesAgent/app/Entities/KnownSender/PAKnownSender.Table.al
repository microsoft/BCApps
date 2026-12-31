// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

table 3308 "PA Known Sender"
{
    Extensible = false;
    Access = Internal;
    Caption = 'Payables Agent Known Sender', Comment = 'Payables Agent is a term, and should not be translated.';
    InherentEntitlements = RIMDX;
    ReplicateData = false;

    fields
    {
        field(1; Id; BigInteger)
        {
            DataClassification = SystemMetadata;
            AutoIncrement = true;
        }
        field(2; Email; Text[250])
        {
            DataClassification = EndUserIdentifiableInformation;
            Caption = 'Email';
            ToolTip = 'Specifies the email address of a sender whose emails have been processed by the Payables Agent.';
        }
        field(3; "Sender Policy"; Enum "PA Sender Policy")
        {
            DataClassification = CustomerContent;
            Caption = 'Review policy';
            ToolTip = 'Specifies how an incoming email from this sender is handled. ''Ask'' requests human review. ''Approve'' processes without review (effective when overall email review is ''Manage per sender''). ''Reject'' ignores the email.';
        }
        field(4; "Source Id"; Guid)
        {
            Caption = 'Source ID';
            DataClassification = SystemMetadata;
        }
    }
    keys
    {
        key(PK; Id)
        {
            Clustered = true;
        }
        key(Key1; Email)
        {
        }
        key(BySource; "Source Id", Email) { }
    }

    trigger OnInsert()
    begin
        LogSenderAdded();
        if Rec."Sender Policy" = Rec."Sender Policy"::Approve then
            LogSenderApproved();
    end;

    trigger OnModify()
    begin
        if (Rec."Sender Policy" = Rec."Sender Policy"::Approve) and (xRec."Sender Policy" <> Rec."Sender Policy"::Approve) then
            LogSenderApproved();
    end;

    var
        SenderAddedAuditLbl: Label 'Added Payables Agent known sender %1.', Locked = true;
        SenderApprovedAuditLbl: Label 'Payables Agent known sender %1 was set to Approve, allowing its emails to be processed without review.', Locked = true;

    internal procedure RecordIfNew(WorkItem: Codeunit "PA Work Item")
    var
        Source: Record "PA Source Setup";
        Stored: Record "Payables Agent Work Item";
        Setup: Codeunit "PA Setup";
        Policy: Enum "PA Email Review Policy";
    begin
        if WorkItem.GetSourceType() <> "PA Source Type"::Email then
            exit;
        if IsNullGuid(WorkItem.GetSourceId()) then begin
            Setup.LoadOrCreateSetup();
            Policy := Setup.GetEmailReviewPolicy();
        end else begin
            if not WorkItem.HasAgentTask() or not WorkItem.IsAccepted() then
                exit;
            // Serialize first actions on the same source, then re-read the admitted snapshot.
            Source.ReadIsolation := IsolationLevel::UpdLock;
            if not Source.Get(WorkItem.GetSourceId()) then
                exit;
            Stored.ReadIsolation := IsolationLevel::ReadCommitted;
            if not Stored.GetBySystemId(WorkItem.GetId()) or (Stored."Source Id" <> Source.Id) or
               (Stored."Agent Task ID" <> WorkItem.GetAgentTaskId()) or
               (Stored."Admission Status" <> "PA Work Item Admission Status"::Accepted)
            then
                exit;
            Policy := Stored."Review Policy at Admission";
        end;
        InsertSenderIfNew(WorkItem.GetSourceId(), WorkItem.GetSenderAddress(), Policy);
    end;

    local procedure InsertSenderIfNew(SourceId: Guid; SenderEmail: Text[250]; Policy: Enum "PA Email Review Policy")
    var
        Existing: Record "PA Known Sender";
    begin
        if SenderEmail = '' then
            exit;
        Existing.ReadIsolation := IsolationLevel::ReadCommitted;
        Existing.SetRange("Source Id", SourceId);
        Existing.SetRange(Email, SenderEmail);
        if not Existing.IsEmpty() then
            exit;
        Rec.Init();
        Rec.Id := 0;
        Rec."Source Id" := SourceId;
        Rec.Email := SenderEmail;
        if Policy = "PA Email Review Policy"::OnlyIfUntrusted then
            Rec."Sender Policy" := "PA Sender Policy"::Approve
        else
            Rec."Sender Policy" := "PA Sender Policy"::Ask;
        Rec.Insert(true);
    end;

    internal procedure GetForWorkItem(WorkItem: Codeunit "PA Work Item"; var KnownSender: Record "PA Known Sender"): Boolean
    begin
        KnownSender.SetRange("Source Id", WorkItem.GetSourceId());
        exit(GetForSender(WorkItem.GetSenderAddress(), KnownSender));
    end;

    local procedure GetForSender(SenderEmail: Text[250]; var KnownSender: Record "PA Known Sender"): Boolean
    begin
        if SenderEmail = '' then
            exit(false);
        KnownSender.SetRange(Email, SenderEmail);
        exit(KnownSender.FindFirst());
    end;

    // Logs every path that adds a known sender, and separately every path that results in a sender
    // marked Approve (which lets its emails be processed without human review).
    local procedure LogSenderAdded()
    begin
        Session.LogSecurityAudit(Rec.TableName(), SecurityOperationResult::Success, StrSubstNo(SenderAddedAuditLbl, Rec.Email), AuditCategory::PolicyManagement);
    end;

    local procedure LogSenderApproved()
    begin
        Session.LogSecurityAudit(Rec.TableName(), SecurityOperationResult::Success, StrSubstNo(SenderApprovedAuditLbl, Rec.Email), AuditCategory::PolicyManagement);
    end;
}
