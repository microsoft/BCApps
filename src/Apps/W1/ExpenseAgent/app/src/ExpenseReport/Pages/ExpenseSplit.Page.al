// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.ExpenseAgent;

using System.Utilities;

page 7454 "Expense Split"
{
    Caption = 'Split Expense';
    PageType = StandardDialog;
    ApplicationArea = Basic, Suite;
    Extensible = false;
    InherentEntitlements = X;
    InherentPermissions = X;

    layout
    {
        area(Content)
        {
            group(Source)
            {
                Caption = 'Expense';

                field(SourceAmount; SourceLine.Amount)
                {
                    ApplicationArea = Basic, Suite;
                    AutoFormatExpression = SourceLine."Expense Currency Code";
                    AutoFormatType = 1;
                    Caption = 'Amount';
                    Editable = false;
                    ToolTip = 'Specifies the amount of the expense report line that you are splitting.';
                }
                field(SplitMethod; SplitMethod)
                {
                    ApplicationArea = Basic, Suite;
                    Caption = 'Split by';
                    ToolTip = 'Specifies whether you enter the allocation lines as a percentage or as an amount.';

                    trigger OnValidate()
                    begin
                        CurrPage.AllocationPart.Page.SetSplitMethod(SplitMethod);
                        CurrPage.Update(false);
                    end;
                }
            }
            group(Allocation)
            {
                Caption = 'Allocation';

                part(AllocationPart; "Expense Split Subform")
                {
                    ApplicationArea = Basic, Suite;
                    ShowFilter = false;
                }
            }
        }
    }

    trigger OnOpenPage()
    begin
        CurrPage.AllocationPart.Page.SetSource(SourceLine, SplitMethod);
    end;

    trigger OnQueryClosePage(CloseAction: Action): Boolean
    var
        ConfirmManagement: Codeunit "Confirm Management";
        ExpenseSplitMgt: Codeunit "Expense Split Mgt.";
    begin
        if CloseAction = Action::Cancel then
            exit(ConfirmManagement.GetResponseOrDefault(CancelSplitQst, true));

        if CloseAction <> Action::OK then
            exit(true);

        CurrPage.AllocationPart.Page.GetLines(TempSplitLine);
        ExpenseSplitMgt.ValidateSplit(SourceLine, SplitMethod, TempSplitLine);
        exit(true);
    end;

    var
        SourceLine: Record "Expense Report Line";
        TempSplitLine: Record "Expense Split Line" temporary;
        SplitMethod: Enum "Expense Split Method";
        CancelSplitQst: Label 'Do you want to cancel splitting the expense?\\The allocation lines you entered will be discarded and the expense         will not be changed.';

    internal procedure SetSourceLine(ExpenseReportLine: Record "Expense Report Line")
    begin
        SourceLine := ExpenseReportLine;
    end;

    internal procedure GetSplit(var NewSplitMethod: Enum "Expense Split Method"; var NewTempSplitLine: Record "Expense Split Line" temporary)
    begin
        NewSplitMethod := SplitMethod;

        NewTempSplitLine.Reset();
        NewTempSplitLine.DeleteAll();
        if TempSplitLine.FindSet() then
            repeat
                NewTempSplitLine := TempSplitLine;
                NewTempSplitLine.Insert();
            until TempSplitLine.Next() = 0;
    end;
}
