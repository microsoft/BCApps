// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

using Microsoft.Purchases.Document;
using Microsoft.Purchases.Posting;
using System.Automation;

codeunit 3304 "PA Document Guard"
{
    Access = Internal;
    InherentEntitlements = X;
    InherentPermissions = X;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Purch.-Post", OnBeforePostPurchaseDoc, '', false, false)]
    local procedure CheckBeforePosting(var PurchaseHeader: Record "Purchase Header"; PreviewMode: Boolean)
    var
        ApprovalSafety: Codeunit "PA Approval Safety";
        CannotPostErr: Label 'Payables Agent cannot post purchase documents.';
    begin
        if PreviewMode or PurchaseHeader.IsTemporary() then
            exit;
        if ApprovalSafety.IsV2Runtime() then
            Error(CannotPostErr);
        CheckDocument(PurchaseHeader);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Approvals Mgmt.", OnBeforeCheckPurchaseApprovalPossible, '', false, false)]
    local procedure BeforeCheckPurchaseApprovalPossible(var PurchaseHeader: Record "Purchase Header")
    begin
        CheckDocument(PurchaseHeader);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Approvals Mgmt.", OnSendPurchaseDocForApproval, '', false, false)]
    local procedure OnSendPurchaseDocForApproval(var PurchaseHeader: Record "Purchase Header")
    begin
        CheckDocument(PurchaseHeader);
    end;

    [EventSubscriber(ObjectType::Table, Database::"Purchase Header", OnAfterDeleteEvent, '', false, false)]
    local procedure ClearDeletedOutcome(var Rec: Record "Purchase Header"; RunTrigger: Boolean)
    var
        StoredWorkItem: Record "Payables Agent Work Item";
        EmptyOutcome: RecordId;
    begin
        // Posting deletes without triggers and moves the outcome to the posted record before commit.
        if not RunTrigger or Rec.IsTemporary() then
            exit;
        if not (Rec."Document Type" in [Rec."Document Type"::Invoice, Rec."Document Type"::"Credit Memo"]) then
            exit;
        StoredWorkItem.ChangeCompany(Rec.CurrentCompany());
        StoredWorkItem.SetRange(Outcome, Rec.RecordId());
        if not StoredWorkItem.IsEmpty() then
            StoredWorkItem.ModifyAll(Outcome, EmptyOutcome);
    end;

    internal procedure CheckDocument(Header: Record "Purchase Header")
    var
        WorkItem: Codeunit "PA Work Item";
        RequestKind: Enum "PA Request Kind";
        WaitingError: ErrorInfo;
        WaitingErr: Label 'Payables Agent is waiting for %1 on %2 %3. Handle the request before posting or sending for approval.', Comment = '%1 = review, help or permission, %2 = purchase document type, %3 = document number';
        OpenRequestLbl: Label 'Open request';
    begin
        if Header.IsTemporary() or not (Header."Document Type" in [Header."Document Type"::Invoice, Header."Document Type"::"Credit Memo"]) then
            exit;
        if not WorkItem.LoadWaitingOutcome(Header.RecordId(), 0, RequestKind) then
            exit;
        WaitingError.Message(StrSubstNo(WaitingErr, RequestKind, Header."Document Type", Header."No."));
        WaitingError.RecordId(Header.RecordId());
        WaitingError.SystemId(Header.SystemId);
        if GuiAllowed() then begin
            WaitingError.CustomDimensions.Add('PATaskId', Format(WorkItem.GetAgentTaskId(), 0, 9));
            WaitingError.AddAction(OpenRequestLbl, Codeunit::"PA Work Item Presentation", 'OpenRequest');
        end;
        Error(WaitingError);
    end;
}
