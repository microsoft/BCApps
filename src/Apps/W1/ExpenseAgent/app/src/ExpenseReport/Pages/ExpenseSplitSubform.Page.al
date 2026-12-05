// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.ExpenseAgent;

page 7458 "Expense Split Subform"
{
    Caption = 'Allocation';
    PageType = ListPart;
    ApplicationArea = Basic, Suite;
    SourceTable = "Expense Split Line";
    SourceTableTemporary = true;
    DelayedInsert = true;
    Extensible = false;
    InherentEntitlements = X;
    InherentPermissions = X;

    layout
    {
        area(Content)
        {
            repeater(Lines)
            {
                field("Expense Category"; Rec."Expense Category")
                {
                    ApplicationArea = Basic, Suite;
                    Editable = IsNewLine;
                    ShowMandatory = true;
                    Style = Subordinate;
                    StyleExpr = not IsNewLine;
                    ToolTip = 'Specifies the expense category of the new line. Categories that require itemization, per diem, or mileage cannot be used. Lines that were created by an earlier split cannot be changed.';
                }
                field(Percentage; Rec.Percentage)
                {
                    ApplicationArea = Basic, Suite;
                    Editable = IsPercentageEditable;
                    Enabled = IsPercentageEditable;
                    Style = Subordinate;
                    StyleExpr = not IsNewLine;
                    ToolTip = 'Specifies the part of the amount of the original line, as a percentage, that is moved to the new line. The total of all lines cannot exceed 100 percent.';

                    trigger OnValidate()
                    var
                        OtherAmount: Decimal;
                        OtherPercentage: Decimal;
                        OtherNewAmount: Decimal;
                    begin
                        GetOtherLineTotals(OtherAmount, OtherPercentage, OtherNewAmount);
                        if Rec.Percentage + OtherPercentage > 100 then
                            Error(PercentageExceedsErr, 100 - OtherPercentage);

                        Rec.Amount := ExpenseSplitMgt.GetSplitAmount(SourceLine, "Expense Split Method"::Percentage, Rec.Percentage);
                        if Rec.Amount + OtherNewAmount > SourceLine.Amount then
                            Rec.Amount := SourceLine.Amount - OtherNewAmount;
                        CalcTotals();
                    end;
                }
                field(Amount; Rec.Amount)
                {
                    ApplicationArea = Basic, Suite;
                    AutoFormatExpression = SourceLine."Expense Currency Code";
                    AutoFormatType = 1;
                    Editable = IsAmountEditable;
                    Enabled = IsAmountEditable;
                    Style = Subordinate;
                    StyleExpr = not IsNewLine;
                    ToolTip = 'Specifies the part of the amount of the original line that is moved to the new line. The total of all lines cannot exceed the amount of the original line.';

                    trigger OnValidate()
                    var
                        OtherAmount: Decimal;
                        OtherPercentage: Decimal;
                        OtherNewAmount: Decimal;
                    begin
                        GetOtherLineTotals(OtherAmount, OtherPercentage, OtherNewAmount);
                        if Rec.Amount + OtherNewAmount > SourceLine.Amount then
                            Error(AmountExceedsErr, SourceLine.Amount - OtherNewAmount);

                        Rec.Percentage := ExpenseSplitMgt.GetSplitPercentage(SourceLine, Rec.Amount);
                        CalcTotals();
                    end;
                }
                field("Job No."; Rec."Job No.")
                {
                    ApplicationArea = Basic, Suite;
                    Editable = IsNewLine;
                    Style = Subordinate;
                    StyleExpr = not IsNewLine;
                    ToolTip = 'Specifies the project that the new line is charged to.';
                }
                field("Job Task No."; Rec."Job Task No.")
                {
                    ApplicationArea = Basic, Suite;
                    Editable = IsNewLine;
                    Style = Subordinate;
                    StyleExpr = not IsNewLine;
                    ToolTip = 'Specifies the project task that the new line is charged to.';
                }
                field("New Expense Report Line No."; Rec."New Expense Report Line No.")
                {
                    ApplicationArea = Basic, Suite;
                    BlankZero = true;
                    Editable = false;
                    Style = Subordinate;
                    StyleExpr = not IsNewLine;
                    ToolTip = 'Specifies the line number of the expense report line that was created from this line when the expense was split.';
                }
            }
            group(Totals)
            {
                ShowCaption = false;

                field(TotalPercentage; TotalPercentage)
                {
                    ApplicationArea = Basic, Suite;
                    AutoFormatType = 0;
                    Caption = 'Total Percentage';
                    DecimalPlaces = 0 : 5;
                    Editable = false;
                    ToolTip = 'Specifies the total percentage of the original amount that is moved to new lines, including earlier splits.';
                }
                field(TotalAmount; TotalAmount)
                {
                    ApplicationArea = Basic, Suite;
                    AutoFormatExpression = SourceLine."Expense Currency Code";
                    AutoFormatType = 1;
                    Caption = 'Total Amount';
                    Editable = false;
                    ToolTip = 'Specifies the total amount that is moved to new lines, including earlier splits.';
                }
                field(RemainingAmount; SourceLine.Amount - NewLinesAmount)
                {
                    ApplicationArea = Basic, Suite;
                    AutoFormatExpression = SourceLine."Expense Currency Code";
                    AutoFormatType = 1;
                    Caption = 'Remaining Amount';
                    Editable = false;
                    ToolTip = 'Specifies the amount that stays on the original line after the split.';
                }
            }
        }
    }

    trigger OnNewRecord(BelowxRec: Boolean)
    begin
        LastLineNo += 1;
        Rec."Line No." := LastLineNo;
        UpdateEditable();
    end;

    trigger OnAfterGetRecord()
    begin
        UpdateEditable();
    end;

    trigger OnAfterGetCurrRecord()
    begin
        UpdateEditable();
        CalcTotals();
    end;

    trigger OnDeleteRecord(): Boolean
    begin
        if IsSplitDone() then
            Error(CannotDeleteSplitLineErr);
    end;

    var
        SourceLine: Record "Expense Report Line";
        ExpenseSplitMgt: Codeunit "Expense Split Mgt.";
        SplitByPercentage: Boolean;
        IsNewLine: Boolean;
        IsPercentageEditable: Boolean;
        IsAmountEditable: Boolean;
        TotalAmount: Decimal;
        TotalPercentage: Decimal;
        NewLinesAmount: Decimal;
        LastLineNo: Integer;
        PercentageExceedsErr: Label 'The total percentage of the lines cannot exceed 100. The most you can enter on this line is %1.', Comment = '%1 = Maximum percentage for the line';
        AmountExceedsErr: Label 'The total amount of the lines cannot exceed the amount of the expense. The most you can enter on this line is %1.', Comment = '%1 = Maximum amount for the line';
        CannotDeleteSplitLineErr: Label 'You cannot delete a line that was created by an earlier split.';

    internal procedure SetSource(ExpenseReportLine: Record "Expense Report Line"; SplitMethod: Enum "Expense Split Method")
    var
        ExpenseSplitLine: Record "Expense Split Line";
    begin
        SourceLine := ExpenseReportLine;
        SetSplitMethod(SplitMethod);

        Rec.Reset();
        Rec.DeleteAll();
        LastLineNo := 0;
        ExpenseSplitLine.SetRange("Expense Report No.", ExpenseReportLine."Document No.");
        ExpenseSplitLine.SetRange("Expense Report Line No.", ExpenseReportLine."Line No.");
        if ExpenseSplitLine.FindSet() then
            repeat
                Rec := ExpenseSplitLine;
                Rec.Insert();
                LastLineNo := ExpenseSplitLine."Line No.";
            until ExpenseSplitLine.Next() = 0;
    end;

    internal procedure SetSplitMethod(SplitMethod: Enum "Expense Split Method")
    begin
        SplitByPercentage := SplitMethod = SplitMethod::Percentage;
        UpdateEditable();
    end;

    internal procedure GetLines(var TempSplitLine: Record "Expense Split Line" temporary)
    var
        TempAllLines: Record "Expense Split Line" temporary;
    begin
        TempSplitLine.Reset();
        TempSplitLine.DeleteAll();

        TempAllLines.Copy(Rec, true);
        TempAllLines.Reset();
        TempAllLines.SetRange("Expense Report No.", '');
        if TempAllLines.FindSet() then
            repeat
                TempSplitLine := TempAllLines;
                TempSplitLine.Insert();
            until TempAllLines.Next() = 0;
    end;

    local procedure IsSplitDone(): Boolean
    begin
        exit(Rec."Expense Report No." <> '');
    end;

    local procedure UpdateEditable()
    begin
        IsNewLine := not IsSplitDone();
        IsPercentageEditable := IsNewLine and SplitByPercentage;
        IsAmountEditable := IsNewLine and not SplitByPercentage;
    end;

    // The record being edited is not stored in the table yet, so its values are added separately.
    local procedure CalcTotals()
    var
        OtherAmount: Decimal;
        OtherPercentage: Decimal;
        OtherNewAmount: Decimal;
    begin
        GetOtherLineTotals(OtherAmount, OtherPercentage, OtherNewAmount);

        TotalAmount := OtherAmount + Rec.Amount;
        TotalPercentage := OtherPercentage + Rec.Percentage;
        NewLinesAmount := OtherNewAmount;
        if not IsSplitDone() then
            NewLinesAmount += Rec.Amount;
    end;

    local procedure GetOtherLineTotals(var OtherAmount: Decimal; var OtherPercentage: Decimal; var OtherNewAmount: Decimal)
    var
        TempOtherLines: Record "Expense Split Line" temporary;
    begin
        TempOtherLines.Copy(Rec, true);
        TempOtherLines.Reset();
        TempOtherLines.SetFilter("Line No.", '<>%1', Rec."Line No.");
        TempOtherLines.CalcSums(Amount, Percentage);
        OtherAmount := TempOtherLines.Amount;
        OtherPercentage := TempOtherLines.Percentage;

        TempOtherLines.SetRange("Expense Report No.", '');
        TempOtherLines.CalcSums(Amount);
        OtherNewAmount := TempOtherLines.Amount;
    end;
}
