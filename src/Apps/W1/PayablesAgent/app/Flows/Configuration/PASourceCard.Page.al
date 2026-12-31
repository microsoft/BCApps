// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

page 3317 "PA Source Card"
{
    Caption = 'Payables Agent Source';
    PageType = Card;
    SourceTable = "PA Source Setup";
    ApplicationArea = All;
    UsageCategory = None;
    Extensible = false;
    InherentEntitlements = X;
    InherentPermissions = X;
    DelayedInsert = true;
    DataCaptionFields = Name;

    layout
    {
        area(Content)
        {
            group(General)
            {
                Caption = 'General';
                field(Name; Rec.Name) { ToolTip = 'Specifies the name shown on new work items.'; }
                field(Source; Rec.Type) { Editable = false; ToolTip = 'Specifies where invoices come from.'; }
                field(Enabled; SourceEnabled)
                {
                    Caption = 'Enabled';
                    Editable = Configurable;
                    ToolTip = 'Specifies whether the source is enabled.';

                    trigger OnValidate()
                    var
                        Enable: Boolean;
                    begin
                        Enable := SourceEnabled;
                        CurrPage.SaveRecord();
                        Rec.SetEnabled(Enable);
                        CurrPage.Update(false);
                    end;
                }
                field("Retrieval Interval"; Rec."Retrieval Interval")
                {
                    Editable = CanRetrieve;
                    ToolTip = 'Specifies how often the agent checks this source.';
                }
                field("Review Policy"; Rec."Review Policy")
                {
                    ToolTip = 'Specifies whether to request review before processing an invoice.';
                    ShowMandatory = true;

                    trigger OnValidate()
                    begin
                        if not CanReviewSenders and (Rec."Review Policy" = "PA Email Review Policy"::OnlyIfUntrusted) then
                            Error(SenderReviewUnavailableErr);
                    end;
                }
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
                Image = Setup;
                ToolTip = 'Select a mailbox, folder and monitoring preferences.';
                Visible = Configurable;

                trigger OnAction()
                begin
                    CurrPage.SaveRecord();
                    Rec.OpenConfiguration();
                end;
            }
            action(KnownSenders)
            {
                Caption = 'Known senders';
                ToolTip = 'Manage sender policies for this source only.';
                Image = ContactPerson;
                Visible = CanReviewSenders;

                trigger OnAction()
                var
                    Senders: Page "PA Known Senders";
                begin
                    Rec.CheckAdministrator();
                    CurrPage.SaveRecord();
                    Senders.SetSource(Rec);
                    Senders.Run();
                end;
            }
        }
    }

    trigger OnOpenPage()
    begin
        Rec.CheckPageAccess();
    end;

    trigger OnNewRecord(BelowxRec: Boolean)
    begin
        Rec.CheckAdministrator();
        Rec.Id := CreateGuid();
        Rec.Type := "PA Source Type"::Email;
        SetCapabilities();
    end;

    trigger OnAfterGetCurrRecord()
    begin
        SetCapabilities();
    end;

    var
        Configurable: Boolean;
        SourceEnabled: Boolean;
        CanReviewSenders: Boolean;
        CanRetrieve: Boolean;
        SenderReviewUnavailableErr: Label 'Choose Always or Never for this source.';

    local procedure SetCapabilities()
    var
        Provider: Interface "PA Source";
    begin
        Provider := Rec.Type;
        SourceEnabled := Rec.Enabled;
        Configurable := Provider is "PA Source Configuration";
        CanReviewSenders := Provider is "PA Sender Review";
        CanRetrieve := Provider is "PA Source Retrieval";
    end;
}
