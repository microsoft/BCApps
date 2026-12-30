// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

using System.Automation;
using System.Security.AccessControl;
using System.Security.User;

page 3342 "Payables Agent Company Setup"
{
    PageType = Card;
    Caption = 'Payables Agent Company Setup';
    SourceTable = "Payables Agent Company Setup";
    SourceTableTemporary = true;
    Extensible = false;
    ApplicationArea = All;
    InherentEntitlements = X;
    Permissions = tabledata Workflow = r;
    InsertAllowed = false;
    DeleteAllowed = false;
    UsageCategory = Administration;

    layout
    {
        area(Content)
        {
            group(PurchaseDocumentApproval)
            {
                Caption = 'Purchase document approval';
                InstructionalText = 'A business skill can override this setup when more specific instructions apply.';
                field(ReviewExperience; Rec."Review Experience")
                {
                    Editable = CanEdit;

                    trigger OnValidate()
                    begin
                        UpdateThreshold();
                    end;
                }
                field(AmountThreshold; Rec."Amount Threshold")
                {
                    Editable = CanEdit;
                    Enabled = ThresholdEnabled;
                    AutoFormatType = 1;
                    AutoFormatExpression = '';
                }
                field(ApprovalWorkflows; WorkflowText)
                {
                    Caption = 'Approval workflows';
                    ToolTip = 'Opens applicable purchase approval workflows or the guide to set up purchase invoice approval.';
                    Editable = false;
                    Visible = CanEdit;

                    trigger OnDrillDown()
                    var
                        TempWizard: Record "Approval Workflow Wizard" temporary;
                    begin
                        if ApprovalSafety.CollectWorkflows(Workflows) = 0 then begin
                            TempWizard."Purch Invoice App. Workflow" := true;
                            TempWizard."Use Exist. Approval User Setup" := true;
                            TempWizard.Insert();
                            Page.RunModal(Page::"Approval Workflow Setup Wizard", TempWizard);
                        end else
                            OpenMarkedWorkflows();
                        RefreshLinks();
                    end;
                }
                field(RejectionHint; RejectionHintLbl)
                {
                    ShowCaption = false;
                    Editable = false;
                    MultiLine = true;
                    ToolTip = 'Explains how to notify a person when an approval request is rejected.';
                }
                field(VendorSetup; VendorCount)
                {
                    Caption = 'Payables Agent Vendor Setup';
                    ToolTip = 'Opens the review settings for individual vendors.';
                    Editable = false;
                    Visible = not FromSetupPage;

                    trigger OnDrillDown()
                    var
                        VendorPage: Page "Payables Agent Vendor Setup";
                    begin
                        CurrPage.SaveRecord();
                        VendorPage.SetFromSetupPage();
                        VendorPage.RunModal();
                        RefreshLinks();
                    end;
                }
                field(ConfigureAgent; ConfigureAgentLbl)
                {
                    ShowCaption = false;
                    ToolTip = 'Opens the configuration for the Payables Agent in this company.';
                    Editable = false;
                    Visible = ShowConfiguration;

                    trigger OnDrillDown()
                    begin
                        CurrPage.SaveRecord();
                        PASetup.OpenConfiguration();
                        StoredSetup.GetOrDefault();
                        Rec := StoredSetup;
                        Rec.Modify();
                        UpdateThreshold();
                        RefreshLinks();
                    end;
                }
            }
        }
    }

    trigger OnOpenPage()
    var
        PAV1V2Flag: Codeunit "PA V1V2 Flag";
        IsV2: Boolean;
        V2OnlyErr: Label 'This page is only available for Payables Agent V2.';
    begin
        IsV2 := PAV1V2Flag.IsV2Active();
        if not IsV2 then
            Error(V2OnlyErr);

        CanEdit := CanSaveSetup() and PASetup.CanConfigureAgent();
        ShowConfiguration := CanEdit and not FromSetupPage;
        StoredSetup.GetOrDefault();
        Rec := StoredSetup;
        Rec.Insert();
        UpdateThreshold();
        RefreshLinks();
    end;

    trigger OnModifyRecord(): Boolean
    begin
        if not CanEdit or not PASetup.CanConfigureAgent() then
            exit(false);
        StoredSetup."Review Experience" := Rec."Review Experience";
        StoredSetup."Amount Threshold" := Rec."Amount Threshold";
        if IsNullGuid(StoredSetup.SystemId) then
            StoredSetup.Insert(true)
        else
            StoredSetup.Modify(true);
        exit(true);
    end;

    var
        StoredSetup: Record "Payables Agent Company Setup";
        Workflows: Record Workflow;
        PASetup: Codeunit "PA Setup";
        ApprovalSafety: Codeunit "PA Approval Safety";
        CanEdit: Boolean;
        FromSetupPage: Boolean;
        ShowConfiguration: Boolean;
        ThresholdEnabled: Boolean;
        VendorCount: Integer;
        WorkflowText: Text;
        WorkflowCountLbl: Label '%1 approval workflows are available', Comment = '%1 = number of workflows';
        CreateWorkflowLbl: Label 'Set up purchase invoice approval';
        RejectionHintLbl: Label 'Rejections go to the agent. Set Notification User ID on the workflow''s rejection response.';
        ConfigureAgentLbl: Label 'Configure Payables Agent';

    internal procedure SetFromSetupPage()
    begin
        FromSetupPage := true;
    end;

    local procedure CanSaveSetup(): Boolean
    var
        TempPermission: Record "Expanded Permission" temporary;
        UserPermissions: Codeunit "User Permissions";
    begin
        TempPermission := UserPermissions.GetEffectivePermission(TempPermission."Object Type"::"Table Data", Database::"Payables Agent Company Setup");
        exit((TempPermission."Insert Permission" = TempPermission."Insert Permission"::Yes) and
            (TempPermission."Modify Permission" = TempPermission."Modify Permission"::Yes));
    end;

    local procedure UpdateThreshold()
    begin
        ThresholdEnabled := Rec."Review Experience" = Rec."Review Experience"::"Continue automatically";
    end;

    local procedure OpenMarkedWorkflows()
    var
        TempWorkflowBuffer: Record "Workflow Buffer" temporary;
        WorkflowList: Page Workflows;
        WorkflowFilter: Text;
        CategoryFilter: Text;
    begin
        // The standard Workflows page uses a temporary buffer, not the Workflow table.
        if Workflows.FindSet() then
            repeat
                TempWorkflowBuffer.SetRange("Workflow Code", Workflows.Code);
                TempWorkflowBuffer.SetRange("Category Code", Workflows.Category);
                if WorkflowFilter <> '' then begin
                    WorkflowFilter += '|';
                    CategoryFilter += '|';
                end;
                WorkflowFilter += TempWorkflowBuffer.GetFilter("Workflow Code");
                CategoryFilter += TempWorkflowBuffer.GetFilter("Category Code");
            until Workflows.Next() = 0;
        if WorkflowFilter = '' then
            exit;
        TempWorkflowBuffer.SetFilter("Workflow Code", WorkflowFilter);
        TempWorkflowBuffer.SetFilter("Category Code", CategoryFilter);
        WorkflowList.SetWorkflowBufferRec(TempWorkflowBuffer);
        WorkflowList.RunModal();
    end;

    local procedure RefreshLinks()
    var
        VendorSetup: Record "Payables Agent Vendor Setup";
        WorkflowCount: Integer;
    begin
        VendorCount := VendorSetup.Count();
        if not CanEdit then
            exit;
        WorkflowCount := ApprovalSafety.CollectWorkflows(Workflows);
        if WorkflowCount = 0 then
            WorkflowText := CreateWorkflowLbl
        else
            WorkflowText := StrSubstNo(WorkflowCountLbl, WorkflowCount);
        ApprovalSafety.ShowWarnings(ApprovalSafety.GetSender(''));
    end;
}
