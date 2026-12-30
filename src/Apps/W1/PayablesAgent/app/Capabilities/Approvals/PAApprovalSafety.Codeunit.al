// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

using Microsoft.Purchases.Document;
using System.Agents;
using System.Automation;
using System.Security.User;

codeunit 3303 "PA Approval Safety"
{
    Access = Internal;
    InherentEntitlements = X;
    InherentPermissions = X;
    Permissions = tabledata "User Setup" = r,
                  tabledata Workflow = r,
                  tabledata "Workflow Step" = r,
                  tabledata "Workflow Step Argument" = r;

    var
        MissingSetupMsg: Label 'Add the agent to Approval User Setup with an approver. Otherwise its approval requests will fail.';
        UnsafeSenderErr: Label 'The agent could approve its own invoice. Remove its purchase approval limit, unlimited purchase approval, and purchaser code in Approval User Setup.';
        SelfApprovalErr: Label 'The agent cannot approve its own purchase document. Choose a different approver in the approval workflow.';
        ApprovalUserSetupLbl: Label 'Approval User Setup';

    internal procedure CollectWorkflows(var Workflows: Record Workflow): Integer
    var
        WorkflowStep: Record "Workflow Step";
        WorkflowEventHandling: Codeunit "Workflow Event Handling";
    begin
        Workflows.Reset();
        Workflows.SetRange(Enabled, true);
        Workflows.SetRange(Template, false);
        WorkflowStep.SetRange(Type, WorkflowStep.Type::"Event");
        WorkflowStep.SetRange("Entry Point", true);
        WorkflowStep.SetRange("Function Name", WorkflowEventHandling.RunWorkflowOnSendPurchaseDocForApprovalCode());
        if Workflows.FindSet() then
            repeat
                WorkflowStep.SetRange("Workflow Code", Workflows.Code);
                if AppliesToPurchaseDocument(WorkflowStep) then
                    Workflows.Mark(true);
            until Workflows.Next() = 0;
        Workflows.MarkedOnly(true);
        exit(Workflows.Count());
    end;

    local procedure AppliesToPurchaseDocument(var WorkflowStep: Record "Workflow Step"): Boolean
    var
        FilteredHeader: Record "Purchase Header";
        TempProbe: Record "Purchase Header" temporary;
        HeaderRef: RecordRef;
    begin
        if not WorkflowStep.FindSet() then
            exit(false);
        TempProbe."Document Type" := TempProbe."Document Type"::Invoice;
        TempProbe.Insert();
        TempProbe."Document Type" := TempProbe."Document Type"::"Credit Memo";
        TempProbe.Insert();
        repeat
            // Vendor, status and amount conditions restrict individual documents, not workflow discovery.
            HeaderRef.Open(Database::"Purchase Header");
            WorkflowStep.ConvertEventConditionsToFilters(HeaderRef);
            HeaderRef.SetTable(FilteredHeader);
            HeaderRef.Close();
            FilteredHeader.CopyFilter("Document Type", TempProbe."Document Type");
            if not TempProbe.IsEmpty() then
                exit(true);
        until WorkflowStep.Next() = 0;
    end;

    internal procedure GetSender(ProposedUserName: Code[50]): Code[50]
    var
        StoredAgent: Record Agent;
        Agent: Codeunit Agent;
        PASetup: Codeunit "PA Setup";
    begin
        if PASetup.TryFindAgent(StoredAgent) then
            exit(Agent.GetUserName(StoredAgent."User Security ID"));
        if ProposedUserName <> '' then
            exit(ProposedUserName);
        exit(PASetup.AgentUserName());
    end;

    internal procedure IsUnsafe(Sender: Code[50]): Boolean
    var
        UserSetup: Record "User Setup";
    begin
        if not UserSetup.Get(Sender) then
            exit(false);
        exit((UserSetup."Purchase Amount Approval Limit" <> 0) or UserSetup."Unlimited Purchase Approval" or
            (UserSetup."Salespers./Purch. Code" <> ''));
    end;

    internal procedure CheckAutomatic(Sender: Code[50])
    begin
        if IsUnsafe(Sender) then
            Error(UnsafeSenderErr);
    end;

    internal procedure CheckSender(Sender: Code[50]; Approver: Code[50])
    begin
        CheckAutomatic(Sender);
        if (Approver <> '') and (Approver = Sender) then
            Error(SelfApprovalErr);
    end;

    internal procedure ShowWarnings(Sender: Code[50])
    var
        UserSetup: Record "User Setup";
        Workflows: Record Workflow;
        Version: Codeunit "PA V1V2 Flag";
        MissingSetup: Boolean;
    begin
        if not Version.IsV2Active() then
            exit;
        if not UserSetup.Get(Sender) then
            MissingSetup := CollectWorkflows(Workflows) > 0;
        UpdateWarning('fdbf58f8-4247-4cde-9014-3850afc6c25a', MissingSetup, MissingSetupMsg);
        UpdateWarning('d794843a-510a-4657-98cd-4d055352dd20', IsUnsafe(Sender), UnsafeSenderErr);
    end;

    local procedure UpdateWarning(Id: Guid; ShowWarning: Boolean; WarningText: Text)
    var
        Warning: Notification;
    begin
        Warning.Id := Id;
        Warning.Scope := NotificationScope::LocalScope;
        if not ShowWarning then begin
            Warning.Recall();
            exit;
        end;
        Warning.Message := WarningText;
        Warning.AddAction(ApprovalUserSetupLbl, Codeunit::"PA Approval Safety", 'OpenApprovalUserSetup');
        Warning.Send();
    end;

    procedure OpenApprovalUserSetup(Warning: Notification)
    begin
        Page.RunModal(Page::"Approval User Setup");
        ShowWarnings(GetSender(''));
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Approvals Mgmt.", OnAfterCheckPurchaseApprovalPossible, '', false, false)]
    local procedure AfterCheckPurchaseApprovalPossible(var PurchaseHeader: Record "Purchase Header")
    begin
        CheckPurchaseSender(PurchaseHeader);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Approvals Mgmt.", OnSendPurchaseDocForApproval, '', false, false)]
    local procedure OnSendPurchaseDocForApproval(var PurchaseHeader: Record "Purchase Header")
    begin
        CheckPurchaseSender(PurchaseHeader);
    end;

    local procedure CheckPurchaseSender(PurchaseHeader: Record "Purchase Header")
    begin
        if not (PurchaseHeader."Document Type" in [PurchaseHeader."Document Type"::Invoice, PurchaseHeader."Document Type"::"Credit Memo"]) then
            exit;
        if IsV2Runtime() then
            CheckSender(CopyStr(UserId(), 1, 50), '');
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Approvals Mgmt.", OnBeforeApprovalEntryInsert, '', false, false)]
    local procedure BeforeApprovalEntryInsert(var ApprovalEntry: Record "Approval Entry")
    begin
        if ApprovalEntry."Table ID" <> Database::"Purchase Header" then
            exit;
        if not (ApprovalEntry."Document Type" in [ApprovalEntry."Document Type"::Invoice, ApprovalEntry."Document Type"::"Credit Memo"]) then
            exit;
        if (ApprovalEntry."Sender ID" = UserId()) and IsV2Runtime() then
            CheckSender(ApprovalEntry."Sender ID", ApprovalEntry."Approver ID");
    end;

    internal procedure IsV2Runtime(): Boolean
    var
        AgentAccess: Codeunit "PA Agent Access";
        Version: Codeunit "PA V1V2 Flag";
        WorkItem: Codeunit "PA Work Item";
        TaskId: BigInteger;
    begin
        if not AgentAccess.TryGetRuntimeAgentTaskId(TaskId) then
            exit(false);
        if WorkItem.LoadByAgentTaskId(TaskId) then
            exit(WorkItem.CanRegisterOutcome());
        exit(Version.IsV2Active());
    end;
}
