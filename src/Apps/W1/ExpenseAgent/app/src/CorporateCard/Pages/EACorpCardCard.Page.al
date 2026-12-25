// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.ExpenseAgent;

using Microsoft.Foundation.NoSeries;

page 7453 "EA Corp Card Card"
{
    ApplicationArea = Basic, Suite;
    Caption = 'Corporate Card';
    DelayedInsert = true;
    PageType = Card;
    PopulateAllFields = true;
    SourceTable = "EA Corp Card";

    layout
    {
        area(Content)
        {
            group(General)
            {
                Caption = 'General';

                field("Card Id"; Rec."Card Id")
                {
                    ApplicationArea = Basic, Suite;

                    trigger OnAssistEdit()
                    begin
                        AssistEditCardId();
                    end;
                }
                field(Description; Rec.Description)
                {
                    ApplicationArea = Basic, Suite;
                }
                field("Provider Code"; Rec."Provider Code")
                {
                    ApplicationArea = Basic, Suite;
                    ShowMandatory = true;

                    trigger OnValidate()
                    begin
                        Rec.CalcFields("Provider Short Name");
                        InitializeNewCardId();
                    end;
                }
                field("Masked Card No."; Rec."Masked Card No.")
                {
                    ApplicationArea = Basic, Suite;
                    ShowMandatory = true;
                }
                field(CorporateCard; CorpCardSelectionMgt.GetCardDisplay(Rec, Rec."Provider Short Name"))
                {
                    ApplicationArea = Basic, Suite;
                    Caption = 'Corporate Card';
                    Editable = false;
                    ToolTip = 'Specifies the provider short name followed by the configured identification digits of the corporate card.';
                }
                field(Blocked; Rec.Blocked)
                {
                    ApplicationArea = Basic, Suite;
                }
                field("No. Series"; Rec."No. Series")
                {
                    ApplicationArea = Basic, Suite;
                    Importance = Additional;
                }
            }
            group(CardDetails)
            {
                Caption = 'Card Details';

                field("External Card Ref"; Rec."External Card Ref")
                {
                    ApplicationArea = Basic, Suite;
                }
                field("Currency Code"; Rec."Currency Code")
                {
                    ApplicationArea = Basic, Suite;
                }
                field("Valid From"; Rec."Valid From")
                {
                    ApplicationArea = Basic, Suite;
                }
                field("Valid To"; Rec."Valid To")
                {
                    ApplicationArea = Basic, Suite;
                }
            }
            group(ExpenseUser)
            {
                Caption = 'Expense User';

                field("Expense User No."; Rec."Expense User No.")
                {
                    ApplicationArea = Basic, Suite;

                    trigger OnValidate()
                    begin
                        Rec.CalcFields("Expense User Full Name");
                    end;
                }
                field("Expense User Full Name"; Rec."Expense User Full Name")
                {
                    ApplicationArea = Basic, Suite;
                    Editable = false;
                }
            }
        }
    }

    actions
    {
        area(Navigation)
        {
            action(Transactions)
            {
                ApplicationArea = Basic, Suite;
                Caption = 'Transactions';
                Image = Ledger;
                ToolTip = 'Shows imported transactions for the selected corporate card.';

                trigger OnAction()
                var
                    CorpCardTrans: Record "EA Corp Card Trans";
                begin
                    CorpCardTrans.SetRange("Provider Code", Rec."Provider Code");
                    CorpCardTrans.SetRange("Card Id", Rec."Card Id");
                    Page.RunModal(Page::"EA Corp Card Trans List", CorpCardTrans);
                end;
            }
        }
        area(Promoted)
        {
            group(Category_Card)
            {
                Caption = 'Corporate Card';

                actionref(Transactions_Promoted; Transactions)
                {
                }
            }
        }
    }

    trigger OnOpenPage()
    begin
        Rec.SetAutoCalcFields("Provider Short Name", "Expense User Full Name");
    end;

    trigger OnNewRecord(BelowxRec: Boolean)
    var
        ExpenseAgentSetup: Record "Expense Agent Setup";
    begin
        if (Rec."Provider Code" = '') and ExpenseAgentSetup.Get() then
            if ExpenseAgentSetup."Corp Card Default Provider" <> '' then begin
                Rec.Validate("Provider Code", ExpenseAgentSetup."Corp Card Default Provider");
                Rec.CalcFields("Provider Short Name");
            end;

        InitializeNewCardId();
    end;

    local procedure AssistEditCardId()
    var
        CorpCardProvider: Record "EA Corp Card Provider";
        CorpCardProviders: Page "EA Corp Card Providers";
    begin
        if Rec."Provider Code" = '' then begin
            CorpCardProviders.LookupMode(true);
            if CorpCardProviders.RunModal() <> Action::LookupOK then
                exit;
            CorpCardProviders.GetRecord(CorpCardProvider);
            Rec.Validate("Provider Code", CorpCardProvider.Code);
            Rec.CalcFields("Provider Short Name");
        end;

        if Rec.AssistEdit() then
            CurrPage.Update(false);
    end;

    local procedure InitializeNewCardId()
    var
        CorpCardProvider: Record "EA Corp Card Provider";
        NoSeries: Codeunit "No. Series";
    begin
        if not IsNullGuid(Rec.SystemId) or (Rec."Card Id" <> '') or (Rec."Provider Code" = '') then
            exit;

        CorpCardProvider.Get(Rec."Provider Code");
        CorpCardProvider.TestField("Corp Card ID No. Series");
        if NoSeries.IsAutomatic(CorpCardProvider."Corp Card ID No. Series") then
            Rec.InitializeCardId();
    end;

    var
        CorpCardSelectionMgt: Codeunit "EA Corp Card Selection Mgt";
}
