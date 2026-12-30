// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

page 3340 "Payables Agent Vendor Setup"
{
    PageType = List;
    Caption = 'Payables Agent Vendor Setup';
    SourceTable = "Payables Agent Vendor Setup";
    Extensible = false;
    ApplicationArea = All;
    InherentEntitlements = X;
    UsageCategory = Administration;
    DelayedInsert = true;

    layout
    {
        area(Content)
        {
            repeater(Vendors)
            {
                field(VendorNo; Rec."Vendor No.")
                {
                }
                field(VendorName; Rec."Vendor Name")
                {
                }
                field(ReviewExperience; Rec."Review Experience")
                {
                    trigger OnValidate()
                    begin
                        UpdateThreshold();
                    end;
                }
                field(AmountThreshold; Rec."Amount Threshold")
                {
                    Enabled = ThresholdEnabled;
                    AutoFormatType = 1;
                    AutoFormatExpression = '';
                }
            }
        }
    }

    actions
    {
        area(Navigation)
        {
            action(CompanySetup)
            {
                Caption = 'Payables Agent Company Setup';
                ToolTip = 'Opens the company review settings.';
                Visible = not FromSetupPage;
                Image = Setup;

                trigger OnAction()
                var
                    CompanyPage: Page "Payables Agent Company Setup";
                begin
                    CurrPage.SaveRecord();
                    CompanyPage.SetFromSetupPage();
                    CompanyPage.RunModal();
                    RefreshWarnings();
                end;
            }
            action(ConfigureAgent)
            {
                Caption = 'Configure Payables Agent';
                ToolTip = 'Opens the configuration for the Payables Agent in this company.';
                Visible = ShowConfiguration;
                Image = Setup;

                trigger OnAction()
                begin
                    CurrPage.SaveRecord();
                    PASetup.OpenConfiguration();
                    RefreshWarnings();
                end;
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

        CanEdit := Rec.WritePermission() and PASetup.CanConfigureAgent();
        if not CanEdit then
            CurrPage.Editable(false);
        ShowConfiguration := CanEdit and not FromSetupPage;
        RefreshWarnings();
    end;

    trigger OnAfterGetCurrRecord()
    begin
        UpdateThreshold();
    end;

    trigger OnNewRecord(BelowxRec: Boolean)
    begin
        UpdateThreshold();
    end;

    var
        PASetup: Codeunit "PA Setup";
        CanEdit: Boolean;
        ThresholdEnabled: Boolean;
        FromSetupPage: Boolean;
        ShowConfiguration: Boolean;

    internal procedure SetFromSetupPage()
    begin
        FromSetupPage := true;
    end;

    local procedure UpdateThreshold()
    begin
        ThresholdEnabled := Rec."Review Experience" = Rec."Review Experience"::"Continue automatically";
    end;

    local procedure RefreshWarnings()
    var
        ApprovalSafety: Codeunit "PA Approval Safety";
    begin
        if CanEdit then
            ApprovalSafety.ShowWarnings(ApprovalSafety.GetSender(''));
    end;
}
