// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

page 3314 "PA Sources"
{
    Caption = 'Payables Agent Sources';
    PageType = List;
    SourceTable = "PA Source Setup";
    CardPageId = "PA Source Card";
    ApplicationArea = All;
    UsageCategory = None;
    Extensible = false;
    Editable = false;
    InherentEntitlements = X;
    InherentPermissions = X;
    RefreshOnActivate = true;

    layout
    {
        area(Content)
        {
            repeater(Sources)
            {
                field(Enabled; Rec.Enabled) { ToolTip = 'Specifies whether the source is enabled.'; }
                field(Name; Rec.Name) { ToolTip = 'Specifies the name of the source.'; }
                field(Source; Rec.Type) { ToolTip = 'Specifies where invoices come from.'; }
                field(Retrieve; Rec."Retrieval Interval") { ToolTip = 'Specifies how often to retrieve invoices.'; }
                field(Review; Rec."Review Policy") { ToolTip = 'Specifies when a person reviews each invoice.'; }
                field(RunsAs; ScheduledUser)
                {
                    Caption = 'Runs as';
                    ToolTip = 'Specifies the user who scheduled automatic retrieval. To change the user, deactivate and reactivate the agent.';
                }
                field(NextAttempt; NextAttemptAt)
                {
                    Caption = 'Next retrieval';
                    ToolTip = 'Specifies when the enabled source is next due for automatic retrieval. Manual sources wait for an explicit request.';
                }
                field("Last Retrieval Error"; Rec."Last Retrieval Error") { ToolTip = 'Specifies why retrieval failed.'; }
                field("Last Preparation Error"; Rec."Last Preparation Error") { ToolTip = 'Specifies the last error saving preparation results.'; }
                field("Last Receipt Error"; Rec."Last Receipt Error") { ToolTip = 'Specifies why the email could not be tagged.'; }
                field("Last Receipt Attempt"; Rec."Last Receipt Attempt") { ToolTip = 'Specifies when the agent last tried to tag an email.'; }
                field(PendingReceipts; PendingCount) { Caption = 'Pending receipts'; ToolTip = 'Specifies how many emails still need to be tagged.'; }
            }
        }
    }
    actions
    {
        area(Processing)
        {
            action(AdditionalConfiguration)
            {
                Caption = 'Additional configuration';
                ToolTip = 'Open the settings for this source.';
                Image = Setup;
                Enabled = Configurable;

                trigger OnAction()
                begin
                    Rec.OpenConfiguration();
                end;
            }
            action(ShowPendingReceipts)
            {
                Caption = 'Pending receipts';
                ToolTip = 'Inspect emails that have not been tagged in Outlook.';
                Image = View;
                RunObject = page "PA Pending Receipts";
                RunPageLink = "Source Id" = field(Id);
            }
        }
    }

    trigger OnOpenPage()
    var
        Scheduler: Codeunit "PA Source Scheduler";
    begin
        Rec.CheckPageAccess();
        Rec.EnsureManual();
        ScheduledUser := Scheduler.RunsAs();
    end;

    trigger OnAfterGetRecord()
    begin
        PendingCount := Rec.PendingReceiptCount();
        Clear(NextAttemptAt);
        if ScheduledUser <> '' then
            NextAttemptAt := Rec.NextScheduledAttempt();
    end;

    trigger OnAfterGetCurrRecord()
    var
        Provider: Interface "PA Source";
    begin
        Provider := Rec.Type;
        Configurable := Provider is "PA Source Configuration";
    end;

    var
        PendingCount: Integer;
        ScheduledUser: Text;
        NextAttemptAt: DateTime;
        Configurable: Boolean;
}
