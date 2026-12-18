// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.ExpenseAgent;

page 7433 "EA Corp Card Trans List"
{
    ApplicationArea = Basic, Suite;
    Caption = 'Corporate Card Transactions';
    Editable = false;
    PageType = List;
    UsageCategory = Lists;
    SourceTable = "EA Corp Card Trans";
    SourceTableView = sorting("Entry No.") order(descending);

    layout
    {
        area(Content)
        {
            repeater(General)
            {
                field("Entry No."; Rec."Entry No.")
                {
                    ApplicationArea = Basic, Suite;
                    ToolTip = 'Specifies the transaction entry number.';
                }
                field("Statement Entry No."; Rec."Statement Entry No.")
                {
                    ApplicationArea = Basic, Suite;
                    ToolTip = 'Specifies the statement that contains this transaction.';
                }
                field("Provider Code"; Rec."Provider Code")
                {
                    ApplicationArea = Basic, Suite;
                    ToolTip = 'Specifies the provider code for this transaction.';
                }
                field("Card Id"; Rec."Card Id")
                {
                    ApplicationArea = Basic, Suite;
                    Editable = false;
                    ToolTip = 'Specifies the internal corporate card identifier resolved in Business Central, not the card identification digits supplied by the provider.';
                }
                field("Expense User Full Name"; ExpenseUserFullName)
                {
                    ApplicationArea = Basic, Suite;
                    Caption = 'Expense User Full Name';
                    ToolTip = 'Specifies the full name of the expense user associated with the card.';
                }
                field("Expense User No."; ExpenseUserNo)
                {
                    ApplicationArea = Basic, Suite;
                    Caption = 'Expense User No.';
                    ToolTip = 'Specifies the number of the expense user associated with the card, to distinguish users with the same name.';
                }
                field("Card Last 4"; Rec."Card Last 4")
                {
                    ApplicationArea = Basic, Suite;
                    Visible = false;
                }
                field("Card Identification Digits"; Rec.GetIdentificationDigits())
                {
                    ApplicationArea = Basic, Suite;
                    Caption = 'Card Identification Digits';
                    ToolTip = 'Specifies the card identification digits supplied by the provider, using the length configured on that provider. The internal card identifier is resolved in Business Central.';
                }
                field("Provider Trans Id"; Rec."Provider Trans Id")
                {
                    ApplicationArea = Basic, Suite;
                    ToolTip = 'Specifies the provider transaction identifier.';
                }
                field("Trans Date"; Rec."Trans Date")
                {
                    ApplicationArea = Basic, Suite;
                    ToolTip = 'Specifies the transaction date.';
                }
                field(Amount; Rec.Amount)
                {
                    ApplicationArea = Basic, Suite;
                    ToolTip = 'Specifies the transaction amount.';
                }
                field("Currency Code"; Rec."Currency Code")
                {
                    ApplicationArea = Basic, Suite;
                    ToolTip = 'Specifies the transaction currency code.';
                }
                field("Amount (LCY)"; Rec."Amount (LCY)")
                {
                    ApplicationArea = Basic, Suite;
                    ToolTip = 'Specifies the transaction amount posted to the corporate card liability in the local currency.';
                }
                field(MCC; Rec.MCC)
                {
                    ApplicationArea = Basic, Suite;
                    ToolTip = 'Specifies the merchant category code for this transaction.';
                }
                field(Status; Rec.Status)
                {
                    ApplicationArea = Basic, Suite;
                    ToolTip = 'Specifies the processing status for this transaction.';
                }
                field("Expense No."; Rec."Expense No.")
                {
                    ApplicationArea = Basic, Suite;
                    ToolTip = 'Specifies the linked expense number if created.';
                }
                field("Posted Expense Report No."; Rec."Posted Expense Report No.")
                {
                    ApplicationArea = Basic, Suite;
                    ToolTip = 'Specifies the posted expense report linked to this transaction.';
                }
                field("Liability Bank Entry No."; Rec."Liability Bank Entry No.")
                {
                    ApplicationArea = Basic, Suite;
                    ToolTip = 'Specifies the bank ledger entry created by transferring an already-posted manual expense liability.';
                }
                field("Liability Reversal Trans. No."; Rec."Liability Reversal Trans. No.")
                {
                    ApplicationArea = Basic, Suite;
                    ToolTip = 'Specifies the transaction that reversed the manual expense liability transfer.';
                }
                field("Provider Statement No."; Rec."Provider Statement No.")
                {
                    ApplicationArea = Basic, Suite;
                    ToolTip = 'Specifies the corporate card provider statement linked to this transaction.';
                }
            }
        }
    }

    actions
    {
        area(Processing)
        {
            action(TransferCardLiability)
            {
                ApplicationArea = Basic, Suite;
                Caption = 'Transfer card liability';
                Image = TransferToGeneralJournal;
                AccessByPermission = codeunit "EA Corp Card Liability Mgt" = X;
                Enabled = (Rec.Status = Rec.Status::Posted) and (Rec."Liability Transaction No." = 0);
                ToolTip = 'Transfers the original manual expense liability from its card-payable G/L account to the provider bank account, without posting expense or VAT again.';

                trigger OnAction()
                var
                    CorpCardLiabilityMgt: Codeunit "EA Corp Card Liability Mgt";
                    LiabilityTransfer: Page "EA Card Liability Transfer";
                begin
                    if LiabilityTransfer.RunModal() <> Action::OK then
                        exit;
                    CorpCardLiabilityMgt.TransferLiability(Rec, LiabilityTransfer.GetPostingDate());
                    CurrPage.Update(false);
                end;
            }
            action(ReverseCardLiability)
            {
                ApplicationArea = Basic, Suite;
                Caption = 'Reverse card liability transfer';
                Image = ReverseRegister;
                AccessByPermission = codeunit "EA Corp Card Liability Mgt" = X;
                Enabled = (Rec."Liability Transaction No." <> 0) and (Rec."Liability Reversal Trans. No." = 0);
                ToolTip = 'Reverses the liability transfer and invalidates statement reconciliation. Expense and VAT amounts are not posted again.';

                trigger OnAction()
                var
                    CorpCardLiabilityMgt: Codeunit "EA Corp Card Liability Mgt";
                begin
                    if not Confirm(ReverseCardLiabilityQst, false) then
                        exit;
                    CorpCardLiabilityMgt.ReverseLiability(Rec);
                    CurrPage.Update(false);
                end;
            }
            action(OpenMatchedExpense)
            {
                Caption = 'Open matched expense';
                ApplicationArea = Basic, Suite;
                Image = Navigate;
                Enabled = Rec."Expense No." <> '';
                ToolTip = 'Opens the linked expense card for the selected transaction.';

                trigger OnAction()
                var
                    Expense: Record Expense;
                begin
                    if Rec."Expense No." = '' then
                        Error(NoLinkedExpenseErr);

                    Expense.Get(Rec."Expense No.");
                    Page.RunModal(Page::Expense, Expense);
                end;
            }
            action(OpenLevel3Details)
            {
                Caption = 'Transaction Details';
                ApplicationArea = Basic, Suite;
                Image = ViewDetails;
                ToolTip = 'View merchant-provided line items, quantities, prices, and tax amounts for the selected corporate card transaction.';

                trigger OnAction()
                var
                    CorpCardTransDetail: Record "EA Corp Card Trans Detail";
                begin
                    CorpCardTransDetail.SetRange("Trans Entry No.", Rec."Entry No.");
                    Page.RunModal(Page::"EA Corp Card Details", CorpCardTransDetail);
                end;
            }
            action(OpenProviderStatement)
            {
                Caption = 'Provider Statement';
                ApplicationArea = Basic, Suite;
                Image = Document;
                ToolTip = 'Opens the corporate card provider statement linked to the selected transaction.';

                trigger OnAction()
                var
                    CorpCardStatement: Record "EA Corp Card Statement";
                begin
                    if Rec."Statement Entry No." = 0 then
                        Error(NoLinkedStatementErr);

                    CorpCardStatement.Get(Rec."Statement Entry No.");
                    Page.RunModal(Page::"EA Corp Card Statement", CorpCardStatement);
                end;
            }
        }
        area(Promoted)
        {
            group(Category_Process)
            {
                Caption = 'Process';

                actionref(TransferCardLiability_Promoted; TransferCardLiability)
                {
                }
                actionref(ReverseCardLiability_Promoted; ReverseCardLiability)
                {
                }
            }
            group(Category_Transaction)
            {
                Caption = 'Transaction';

                actionref(OpenMatchedExpense_Promoted; OpenMatchedExpense)
                {
                }
                actionref(OpenProviderStatement_Promoted; OpenProviderStatement)
                {
                }
                actionref(OpenLevel3Details_Promoted; OpenLevel3Details)
                {
                }
            }
        }
    }

    trigger OnAfterGetRecord()
    begin
        CorpCardSelectionMgt.GetCardExpenseUser(Rec."Card Id", ExpenseUserNo, ExpenseUserFullName, CardExpenseUserNos, CardExpenseUserNames);
    end;

    trigger OnFindRecord(Which: Text): Boolean
    begin
        Clear(CardExpenseUserNos);
        Clear(CardExpenseUserNames);
        exit(Rec.Find(Which));
    end;

    var
        CorpCardSelectionMgt: Codeunit "EA Corp Card Selection Mgt";
        CardExpenseUserNos: Dictionary of [Code[50], Code[20]];
        CardExpenseUserNames: Dictionary of [Code[50], Text[100]];
        ExpenseUserNo: Code[20];
        ExpenseUserFullName: Text[100];
        NoLinkedExpenseErr: Label 'No linked expense exists for the selected transaction.';
        NoLinkedStatementErr: Label 'No provider statement is linked to the selected transaction.';
        ReverseCardLiabilityQst: Label 'Do you want to reverse this card liability transfer? Statement reconciliation will need to be reviewed.';
}