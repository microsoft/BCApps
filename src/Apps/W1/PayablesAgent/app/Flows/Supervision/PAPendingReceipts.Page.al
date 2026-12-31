// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

page 3320 "PA Pending Receipts"
{
    Caption = 'Pending Receipts';
    PageType = List;
    SourceTable = "PA Waiting Item";
    SourceTableView = where("Receipt State" = const(Pending));
    ApplicationArea = All;
    UsageCategory = None;
    InsertAllowed = false;
    DeleteAllowed = false;
    Extensible = false;
    InherentEntitlements = X;
    InherentPermissions = X;
    Permissions = tabledata "PA Waiting Item" = R;

    layout
    {
        area(Content)
        {
            repeater(Receipts)
            {
                Editable = false;
                field("Source Name"; Rec."Source Name") { ToolTip = 'Specifies the source at intake.'; }
                field(Subject; Rec.Subject) { ToolTip = 'Specifies the subject of the email.'; }
                field("Received At"; Rec."Received At") { ToolTip = 'Specifies when the email was received.'; }
                field("Last Receipt Error"; Rec."Last Receipt Error") { ToolTip = 'Specifies why Outlook tagging failed.'; }
            }
            field(ResolutionReason; Reason)
            {
                Caption = 'Reason to stop retrying';
                ToolTip = 'Specify why this receipt can no longer be confirmed. The reason is saved in the audit history.';
                Visible = CanResolve;
            }
        }
    }

    actions
    {
        area(Processing)
        {
            action(StopRetrying)
            {
                Caption = 'Stop retrying receipt';
                ToolTip = 'Record a manual resolution without tagging or marking this email as read.';
                Image = Stop;
                Visible = CanResolve;

                trigger OnAction()
                var
                    SourceReceipts: Codeunit "PA Source Receipts";
                begin
                    SourceReceipts.ResolveReceipt(Rec."Entry No.", Reason);
                    Clear(Reason);
                    CurrPage.Update(false);
                end;
            }
        }
    }

    trigger OnOpenPage()
    var
        Source: Record "PA Source Setup";
        Resolution: Record "PA Receipt Resolution";
    begin
        Source.CheckPageAccess();
        CanResolve := Resolution.WritePermission();
    end;

    var
        Reason: Text[250];
        CanResolve: Boolean;
}
