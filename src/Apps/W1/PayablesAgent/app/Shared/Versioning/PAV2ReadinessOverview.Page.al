// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

page 3314 "PA V2 Readiness Overview"
{
    PageType = List;
    ApplicationArea = All;
    UsageCategory = Administration;
    Caption = 'Payables Agent V2 readiness';
    SourceTable = "PA V2 Company Readiness";
    SourceTableTemporary = true;
    Editable = false;
    InsertAllowed = false;
    ModifyAllowed = false;
    DeleteAllowed = false;
    Extensible = false;
    AccessByPermission = system "Configure All Agents" = X;
    InherentEntitlements = X;
    InherentPermissions = X;

    layout
    {
        area(Content)
        {
            repeater(Companies)
            {
                field("Company Name"; Rec."Company Name")
                {
                    ToolTip = 'Specifies the name of the company.';
                }
                field("Open Tasks"; Rec."Open Tasks")
                {
                    ToolTip = 'Specifies the number of open Payables Agent tasks in the company.';
                }
                field("Awaiting Attention"; Rec."Awaiting Attention")
                {
                    ToolTip = 'Specifies how many open Payables Agent tasks need user attention.';
                }
                field("Active Agents"; Rec."Active Agents")
                {
                    ToolTip = 'Specifies the number of active Payables Agent identities linked to the company setup.';
                }
            }
        }
    }

    actions
    {
        area(Processing)
        {
            action(Refresh)
            {
                Caption = 'Refresh';
                ToolTip = 'Recalculate the Payables Agent V2 readiness for all companies.';
                Image = Refresh;

                trigger OnAction()
                begin
                    Reload();
                end;
            }
        }
        area(Promoted)
        {
            group(Category_Process)
            {
                Caption = 'Process';

                actionref(Refresh_Promoted; Refresh) { }
            }
        }
    }

    trigger OnOpenPage()
    begin
        Reload();
    end;

    local procedure Reload()
    var
        Readiness: Codeunit "PA V2 Readiness";
    begin
        Readiness.Refresh(Rec);
        CurrPage.Update(false);
    end;
}
