// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.ExpenseAgent;

using Microsoft.Finance.Dimension;
using Microsoft.Foundation.Attachment;

page 6989 Expenses
{
    Caption = 'Expenses';
    PageType = List;
    ApplicationArea = Basic, Suite;
    CardPageID = Expense;
    UsageCategory = Lists;
    RefreshOnActivate = true;
    SourceTable = Expense;
    Editable = false;

    AboutTitle = 'About expenses';
    AboutText = 'Record and submit expenses incurred by employees by entering categories, amounts, dates, and required information to ensure compliance with company policies.';
    AdditionalSearchTerms = 'Receipt, Spend, Cost Item, Claim Item';

    layout
    {
        area(Content)
        {
            repeater(Group)
            {
                field("No."; Rec."No.")
                {
                    ToolTip = 'Specifies a unique number that identifies the expense.';
                }
                field("Expense User No."; Rec."Expense User No.")
                {
                }
                field("Expense Date"; Rec."Expense Date")
                {
                }
                field(Status; Rec.Status)
                {
                    StyleExpr = StatusStyleTxt;
                }
                field("Expense Category"; Rec."Expense Category")
                {
                }
                field("Merchant Name"; Rec."Merchant Name")
                {
                }
                field(CurrencyCode; Rec."Currency Code")
                {
                }
                field(Amount; Rec.Amount)
                {
                }
                field(AmountLCY; Rec."Amount (LCY)")
                {
                }
                field(CorporateCard; CorporateCardDisplay)
                {
                    Caption = 'Corporate Card';
                    Editable = false;
                    Visible = CorporateCardsEnabled;
                    ToolTip = 'Specifies the provider short name and configured card identification digits selected for this expense.';
                }
                field("Credit Card Feed No."; Rec."Credit Card Feed No.")
                {
                    Editable = false;
                    Visible = CorporateCardsEnabled;
                }
                field("No Receipt Type"; Rec."No Receipt Type")
                {
                    Style = Unfavorable;
                    StyleExpr = Rec."No Receipt Type" = Rec."No Receipt Type"::"Lost Receipt";
                }
                field("Compliance Status"; Rec."Compliance Status")
                {
                    Style = Unfavorable;
                    StyleExpr = Rec."Compliance Status" = Rec."Compliance Status"::"Non-Compliant";
                }
            }
        }
        area(factboxes)
        {
            part(Statistics; "Expense Statistics")
            {
                ApplicationArea = Basic, Suite;
                Caption = 'Expense Statistics';
                UpdatePropagation = Both;
                SubPageLink = "No." = field("No.");
            }
            part("Attached Documents List"; "Doc. Attachment List Factbox")
            {
                ApplicationArea = All;
                Caption = 'Documents';
                UpdatePropagation = Both;
                SubPageLink = "Document Type" = const(Expense), "Table ID" = const(Database::"Expense"), "No." = field("No.");
            }
            part("Expense Picture"; "Expense Picture")
            {
                ApplicationArea = Basic, Suite;
                Caption = 'Preview';
                SubPageLink = "Document Type" = const(Expense), "Table ID" = const(Database::"Expense"), "No." = field("No."), "File Type" = const("Document Attachment File Type"::PDF);
                ShowFilter = false;
            }
            systempart(Links; Links)
            {
                ApplicationArea = RecordLinks;
            }
            systempart(Notes; Notes)
            {
                ApplicationArea = Notes;
            }
        }
    }

    actions
    {
        area(Processing)
        {
            action("Show My Expenses")
            {
                Caption = 'Show My Expenses';
                Image = UseFilters;
                ToolTip = 'Filters the list to your expenses.';
                trigger OnAction()
                begin
                    Rec.FilterByCurrentUser();
                    if Rec.FindSet() then;
                end;
            }
            group("Functions")
            {
                Caption = 'Functions';
                Image = "Action";
                action("Create Expense Report")
                {
                    Caption = 'Create Expense Report';
                    Image = NewDocument;
                    ToolTip = 'Create a report with the selected expenses. Available if selected expenses are released.';
                    Enabled = Rec.Status = Rec.Status::Released;

                    trigger OnAction()
                    var
                        Expenses: Record Expense;
                        CreateExpenseReport: Codeunit "Create Expense Report";
                    begin
                        CurrPage.SetSelectionFilter(Expenses);
                        CreateExpenseReport.AddExpensesToReport(Expenses);
                    end;
                }
                action("No Receipt")
                {
                    ApplicationArea = Basic, Suite;
                    Caption = 'Lost Receipt';
                    Image = Document;
                    Enabled = AllowNoReceipt and (Rec.Status = Rec.Status::Open) and (Rec."Expense Report No." = '');
                    Visible = AllowNoReceipt;
                    ToolTip = 'Create and attach a non-compliant replacement proof document when the original receipt is unavailable.';

                    trigger OnAction()
                    begin
                        Page.Run(Page::Expense, Rec);
                    end;
                }
            }
            group(Action12)
            {
                Caption = 'Release';
                Image = ReleaseDoc;
                action(Release)
                {
                    ApplicationArea = Basic, Suite;
                    Caption = 'Release';
                    Image = ReleaseDoc;
                    ShortCutKey = 'Ctrl+F9';
                    ToolTip = 'Release the selected expenses and lock editing. Reopen to edit.';

                    trigger OnAction()
                    var
                        Expense: Record Expense;
                    begin
                        CurrPage.SetSelectionFilter(Expense);
                        Rec.PerformManualRelease(Expense);
                    end;
                }
                action(Reopen)
                {
                    ApplicationArea = Basic, Suite;
                    Caption = 'Reopen';
                    Image = ReOpen;
                    ToolTip = 'Reopen the selected expenses to allow edits.';

                    trigger OnAction()
                    var
                        Expense: Record Expense;
                    begin
                        CurrPage.SetSelectionFilter(Expense);
                        Rec.PerformManualReopen(Expense);
                    end;
                }
            }
        }
        area(Navigation)
        {
            action(Dimensions)
            {
                AccessByPermission = TableData Dimension = R;
                ApplicationArea = Dimensions;
                Caption = 'Dimensions';
                Enabled = Rec."No." <> '';
                Image = Dimensions;
                ShortCutKey = 'Alt+D';
                ToolTip = 'View or edit dimensions, such as area, project, or department, that you can assign to sales and purchase documents to distribute costs and analyze transaction history.';
                trigger OnAction()
                begin
                    Rec.ShowDocDim();
                    CurrPage.SaveRecord();
                end;
            }
            action("VAT Specification")
            {
                Image = VATPostingSetup;
                ApplicationArea = Basic, Suite;
                Caption = 'VAT Specification';
                RunObject = Page "Expense VAT Specification";
                RunPageLink = "Expense No." = field("No.");
                Enabled = Rec."No." <> '';
                ToolTip = 'View or edit the per-rate VAT specification captured from the original invoice for the selected expense.';
            }
            action("Expense Report")
            {
                Image = Document;
                ApplicationArea = Basic, Suite;
                Caption = 'Expense Report';
                RunObject = Page "Expense Report";
                RunPageLink = "No." = field("Expense Report No.");
                Enabled = (Rec."Expense Report No." <> '') and (Rec."Posted Expense Report No." = '');
                ToolTip = 'View the details of the expense report associated with this expense.';
            }
            action("Posted Expense Report")
            {
                Image = Document;
                ApplicationArea = Basic, Suite;
                Caption = 'Posted Expense Report';
                RunObject = Page "Posted Expense Report";
                RunPageLink = "No." = field("Posted Expense Report No.");
                Enabled = Rec."Posted Expense Report No." <> '';
                ToolTip = 'View the details of the posted expense report associated with this expense.';
            }
        }
        area(Promoted)
        {
            group(Category_Process)
            {
                Caption = 'Home';

                actionref(CreateExpenseReport_Promoted; "Create Expense Report")
                {
                }
            }
            group(Category_Release)
            {
                Caption = 'Release';
                ShowAs = SplitButton;

                actionref(Release_Promoted; Release)
                {
                }
                actionref(Reopen_Promoted; Reopen)
                {
                }
            }
            group(Category_Expense)
            {
                Caption = 'Expense';

                actionref(Dimensions_Promoted; Dimensions)
                {
                }
                actionref(VATSpecification_Promoted; "VAT Specification")
                {
                }
                actionref(ExpenseReport_Promoted; "Expense Report")
                {
                }
                actionref(PostedExpenseReport_Promoted; "Posted Expense Report")
                {
                }
            }
        }
    }

    trigger OnAfterGetRecord()
    begin
        StatusStyleTxt := Rec.GetStatusStyleText();
        Clear(CorporateCardDisplay);
        if CorporateCardsEnabled then
            CorporateCardDisplay := CorpCardSelectionMgt.GetCardDisplay(Rec."Corporate Card Id", CardDisplays);
    end;

    trigger OnFindRecord(Which: Text): Boolean
    begin
        Clear(CardDisplays);
        exit(Rec.Find(Which));
    end;

    trigger OnOpenPage()
    begin
        ExpenseAgentSetup.GetRecordOnce();
        AllowNoReceipt := ExpenseAgentSetup."Allow No Receipt";
        CorporateCardsEnabled := ExpenseAgentSetup."Require Corporate Card";
    end;

    var
        ExpenseAgentSetup: Record "Expense Agent Setup";
        CorpCardSelectionMgt: Codeunit "EA Corp Card Selection Mgt";
        CardDisplays: Dictionary of [Code[50], Text[150]];
        StatusStyleTxt: Text;
        CorporateCardDisplay: Text[150];
        AllowNoReceipt: Boolean;
        CorporateCardsEnabled: Boolean;
}