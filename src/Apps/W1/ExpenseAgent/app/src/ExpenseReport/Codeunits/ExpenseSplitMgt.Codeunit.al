// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.ExpenseAgent;

using Microsoft.Finance.Currency;
using Microsoft.Foundation.Attachment;
using Microsoft.Projects.Project.Job;

codeunit 7455 "Expense Split Mgt."
{
    Access = Internal;
    InherentEntitlements = X;
    InherentPermissions = X;

    var
        SourceCategoryNotSplittableErr: Label 'You cannot split expense report %1, line %2 because its expense category %3 requires itemization or per diem.', Comment = '%1 = Expense Report No., %2 = Line No., %3 = Expense Category Code';
        DestinationCategoryNotAllowedErr: Label 'You cannot split an expense to expense category %1 because it requires itemization, per diem, or mileage.', Comment = '%1 = Expense Category Code';
        SplitValueMustBePositiveErr: Label '%1 must be greater than 0.', Comment = '%1 = Field Caption';
        PercentageMustBeLessThan100Err: Label 'The total percentage of the allocation lines cannot exceed 100.';
        AmountMustBeLessThanLineErr: Label 'The total amount of the allocation lines cannot exceed the amount of the original line, which is %1.', Comment = '%1 = Amount of the original line';
        LineAmountMustBePositiveErr: Label 'You can only split an expense report line that has an amount greater than 0.';
        SplitAmountRoundsToZeroErr: Label 'The percentage is too small to give an amount greater than 0 in the expense currency.';
        NonRefundableExceedsRemainingErr: Label 'After the split, the amount of the original line would be %1, which is less than its non-refundable amount of %2. Reduce the non-refundable amount first.', Comment = '%1 = Remaining amount, %2 = Non-Refundable Amount';
        JobTaskRequiredErr: Label 'You must select a project task when you select a project.';
        JobTaskMustBePostingErr: Label 'Project task %1 must be of type Posting.', Comment = '%1 = Project Task No.';
        NoRoomForNewLinesErr: Label 'There are not enough free line numbers directly below line %1 of expense report %2 for the new lines. Move or delete the lines below it and try again.', Comment = '%1 = Line No., %2 = Expense Report No.';
        NoAllocationLinesErr: Label 'You must enter at least one allocation line.';
        CategoryRequiredErr: Label 'You must select an expense category on every allocation line.';
        HasVATSpecificationErr: Label 'You cannot split expense report %1, line %2 because it has a VAT specification. Delete the VAT specification lines first.', Comment = '%1 = Expense Report No., %2 = Line No.';

    internal procedure SplitWithDialog(var ExpenseReportLine: Record "Expense Report Line"): Boolean
    var
        TempSplitLine: Record "Expense Split Line" temporary;
        ExpenseSplit: Page "Expense Split";
        SplitMethod: Enum "Expense Split Method";
    begin
        CheckCanSplit(ExpenseReportLine);

        ExpenseSplit.SetSourceLine(ExpenseReportLine);
        if ExpenseSplit.RunModal() <> Action::OK then
            exit(false);

        ExpenseSplit.GetSplit(SplitMethod, TempSplitLine);
        SplitLines(ExpenseReportLine, SplitMethod, TempSplitLine);
        exit(true);
    end;

    internal procedure CheckCanSplit(ExpenseReportLine: Record "Expense Report Line")
    var
        ExpenseCategory: Record "Expense Category";
        VATSpec: Record "Expense Report Line VAT Spec.";
    begin
        ExpenseReportLine.TestField("Document No.");
        ExpenseReportLine.TestField("Line No.");
        ExpenseReportLine.TestStatusOpen();

        VATSpec.SetRange("Document No.", ExpenseReportLine."Document No.");
        VATSpec.SetRange("Document Line No.", ExpenseReportLine."Line No.");
        if not VATSpec.IsEmpty() then
            Error(HasVATSpecificationErr, ExpenseReportLine."Document No.", ExpenseReportLine."Line No.");

        if (ExpenseReportLine."Expense Detail Required" in [ExpenseReportLine."Expense Detail Required"::Itemize, ExpenseReportLine."Expense Detail Required"::"Per Diem"]) then
            Error(SourceCategoryNotSplittableErr, ExpenseReportLine."Document No.", ExpenseReportLine."Line No.", ExpenseReportLine."Expense Category");

        if ExpenseCategory.Get(ExpenseReportLine."Expense Category") then
            if ExpenseCategory."Expense Detail Required" in [ExpenseCategory."Expense Detail Required"::Itemize, ExpenseCategory."Expense Detail Required"::"Per Diem"] then
                Error(SourceCategoryNotSplittableErr, ExpenseReportLine."Document No.", ExpenseReportLine."Line No.", ExpenseReportLine."Expense Category");
    end;

    internal procedure ResolveAmounts(ExpenseReportLine: Record "Expense Report Line"; SplitMethod: Enum "Expense Split Method"; var TempSplitLine: Record "Expense Split Line" temporary)
    begin
        if not TempSplitLine.FindSet() then
            exit;

        repeat
            if SplitMethod = SplitMethod::Percentage then
                TempSplitLine.Amount := GetSplitAmount(ExpenseReportLine, SplitMethod, TempSplitLine.Percentage)
            else
                TempSplitLine.Percentage := GetSplitPercentage(ExpenseReportLine, TempSplitLine.Amount);
            TempSplitLine.Modify();
        until TempSplitLine.Next() = 0;
    end;

    internal procedure ValidateSplit(ExpenseReportLine: Record "Expense Report Line"; SplitMethod: Enum "Expense Split Method"; var TempSplitLine: Record "Expense Split Line" temporary)
    var
        ExpenseCategory: Record "Expense Category";
        JobTask: Record "Job Task";
        TotalAmount: Decimal;
        TotalPercentage: Decimal;
    begin
        CheckCanSplit(ExpenseReportLine);

        if ExpenseReportLine.Amount <= 0 then
            Error(LineAmountMustBePositiveErr);

        TempSplitLine.Reset();
        if TempSplitLine.IsEmpty() then
            Error(NoAllocationLinesErr);

        ResolveAmounts(ExpenseReportLine, SplitMethod, TempSplitLine);

        TempSplitLine.FindSet();
        repeat
            if TempSplitLine."Expense Category" = '' then
                Error(CategoryRequiredErr);
            ExpenseCategory.Get(TempSplitLine."Expense Category");
            ExpenseCategory.TestField(Inactive, false);
            if ExpenseCategory."Expense Detail Required" in [ExpenseCategory."Expense Detail Required"::Itemize, ExpenseCategory."Expense Detail Required"::"Per Diem", ExpenseCategory."Expense Detail Required"::Mileage] then
                Error(DestinationCategoryNotAllowedErr, TempSplitLine."Expense Category");

            if SplitMethod = SplitMethod::Percentage then begin
                if TempSplitLine.Percentage <= 0 then
                    Error(SplitValueMustBePositiveErr, TempSplitLine.FieldCaption(Percentage));
            end else
                if TempSplitLine.Amount <= 0 then
                    Error(SplitValueMustBePositiveErr, TempSplitLine.FieldCaption(Amount));
            if TempSplitLine.Amount <= 0 then
                Error(SplitAmountRoundsToZeroErr);

            if TempSplitLine."Job No." <> '' then begin
                if TempSplitLine."Job Task No." = '' then
                    Error(JobTaskRequiredErr);
                JobTask.Get(TempSplitLine."Job No.", TempSplitLine."Job Task No.");
                if JobTask."Job Task Type" <> JobTask."Job Task Type"::Posting then
                    Error(JobTaskMustBePostingErr, TempSplitLine."Job Task No.");
            end;

            TotalAmount += TempSplitLine.Amount;
            TotalPercentage += TempSplitLine.Percentage;
        until TempSplitLine.Next() = 0;

        if (SplitMethod = SplitMethod::Percentage) and (TotalPercentage + GetSplitPercentageDone(ExpenseReportLine) > 100) then
            Error(PercentageMustBeLessThan100Err);
        if TotalAmount > ExpenseReportLine.Amount then
            Error(AmountMustBeLessThanLineErr, ExpenseReportLine.Amount);
        if ExpenseReportLine.Amount - TotalAmount < ExpenseReportLine."Non-Refundable Amount" then
            Error(NonRefundableExceedsRemainingErr, ExpenseReportLine.Amount - TotalAmount, ExpenseReportLine."Non-Refundable Amount");
    end;

    internal procedure SplitLines(var ExpenseReportLine: Record "Expense Report Line"; SplitMethod: Enum "Expense Split Method"; var TempSplitLine: Record "Expense Split Line" temporary)
    var
        NewLine: Record "Expense Report Line";
        OriginalAmount: Decimal;
        TotalAmount: Decimal;
        LineNoStep: Integer;
        Index: Integer;
    begin
        ValidateSplit(ExpenseReportLine, SplitMethod, TempSplitLine);

        TempSplitLine.CalcSums(Amount);
        TotalAmount := TempSplitLine.Amount;
        LineNoStep := GetLineNoStep(ExpenseReportLine, TempSplitLine.Count());
        OriginalAmount := GetOriginalAmount(ExpenseReportLine);

        ExpenseReportLine.Validate(Amount, ExpenseReportLine.Amount - TotalAmount);
        ExpenseReportLine.Modify(true);

        TempSplitLine.FindSet();
        repeat
            Index += 1;
            InsertNewLine(
                NewLine, ExpenseReportLine, ExpenseReportLine."Line No." + LineNoStep * Index,
                TempSplitLine.Amount, TempSplitLine."Expense Category", TempSplitLine."Job No.", TempSplitLine."Job Task No.");
            InsertSplitLine(ExpenseReportLine, NewLine, TempSplitLine, OriginalAmount);
        until TempSplitLine.Next() = 0;
    end;

    local procedure GetOriginalAmount(ExpenseReportLine: Record "Expense Report Line"): Decimal
    var
        ExpenseSplitLine: Record "Expense Split Line";
    begin
        ExpenseSplitLine.SetRange("Expense Report No.", ExpenseReportLine."Document No.");
        ExpenseSplitLine.SetRange("Expense Report Line No.", ExpenseReportLine."Line No.");
        if ExpenseSplitLine.FindFirst() then
            exit(ExpenseSplitLine."Original Amount");

        exit(ExpenseReportLine.Amount);
    end;

    local procedure InsertSplitLine(SourceLine: Record "Expense Report Line"; NewLine: Record "Expense Report Line"; TempSplitLine: Record "Expense Split Line" temporary; OriginalAmount: Decimal)
    var
        ExpenseSplitLine: Record "Expense Split Line";
        NextLineNo: Integer;
    begin
        ExpenseSplitLine.SetRange("Expense Report No.", SourceLine."Document No.");
        ExpenseSplitLine.SetRange("Expense Report Line No.", SourceLine."Line No.");
        if ExpenseSplitLine.FindLast() then
            NextLineNo := ExpenseSplitLine."Line No.";
        NextLineNo += 1;

        ExpenseSplitLine.Init();
        ExpenseSplitLine."Expense Report No." := SourceLine."Document No.";
        ExpenseSplitLine."Expense Report Line No." := SourceLine."Line No.";
        ExpenseSplitLine."Line No." := NextLineNo;
        ExpenseSplitLine."Expense Category" := TempSplitLine."Expense Category";
        ExpenseSplitLine.Amount := TempSplitLine.Amount;
        if OriginalAmount <> 0 then
            ExpenseSplitLine.Percentage := Round(TempSplitLine.Amount / OriginalAmount * 100, 0.00001);
        ExpenseSplitLine."Job No." := TempSplitLine."Job No.";
        ExpenseSplitLine."Job Task No." := TempSplitLine."Job Task No.";
        ExpenseSplitLine."Original Amount" := OriginalAmount;
        ExpenseSplitLine."Expense Currency Code" := SourceLine."Expense Currency Code";
        ExpenseSplitLine."New Expense Report No." := NewLine."Document No.";
        ExpenseSplitLine."New Expense Report Line No." := NewLine."Line No.";
        ExpenseSplitLine.Insert();
    end;

    local procedure InsertNewLine(var NewLine: Record "Expense Report Line"; SourceLine: Record "Expense Report Line"; NewLineNo: Integer; SplitAmount: Decimal; ExpenseCategoryCode: Code[20]; JobNo: Code[20]; JobTaskNo: Code[20])
    begin
        NewLine.Init();
        NewLine."Document No." := SourceLine."Document No.";
        NewLine."Line No." := NewLineNo;
        NewLine."Split Expense Report No." := SourceLine."Document No.";
        NewLine."Split Expense Report Line No." := SourceLine."Line No.";

        // The rules are applied once at the end, when the line is complete.
        NewLine.SetSkipRuleApplication(true);
        NewLine.SetHideValidationDialog(true);
        NewLine.Insert(true);

        NewLine.Validate("Expense Category", ExpenseCategoryCode);

        // Setting the category resets the currency and the date, so copy them after it.
        NewLine.Validate("Expense Currency Code", SourceLine."Expense Currency Code");
        NewLine.Validate("Expense Date", SourceLine."Expense Date");
        NewLine."Expense Time" := SourceLine."Expense Time";
        NewLine."Merchant Name" := SourceLine."Merchant Name";
        NewLine."Merchant Registration No." := SourceLine."Merchant Registration No.";
        NewLine."Merchant VAT Registration No." := SourceLine."Merchant VAT Registration No.";
        NewLine."Expense Ext. Doc. No." := SourceLine."Expense Ext. Doc. No.";
        NewLine.Justification := SourceLine.Justification;
        NewLine."Additional Information" := SourceLine."Additional Information";

        // The expense was paid in one way, regardless of the category it is allocated to.
        NewLine."Payment Method Code" := SourceLine."Payment Method Code";
        NewLine."Reimbursement Type" := SourceLine."Reimbursement Type";
        NewLine."Corporate Card Id" := SourceLine."Corporate Card Id";

        if JobNo <> '' then begin
            NewLine.Validate("Job No.", JobNo);
            NewLine.Validate("Job Task No.", JobTaskNo);
        end;

        CopyReceiptProof(SourceLine, NewLine);

        NewLine.SetSkipRuleApplication(false);
        NewLine.Validate(Amount, SplitAmount);
        NewLine.Modify(true);
    end;

    local procedure CopyReceiptProof(SourceLine: Record "Expense Report Line"; var NewLine: Record "Expense Report Line")
    var
        DocumentAttachment: Record "Document Attachment";
        ExpenseReport: Codeunit "Expense Report";
    begin
        ExpenseReport.CopyReportLineAttachments(SourceLine."Document No.", SourceLine."Line No.", NewLine."Document No.", NewLine."Line No.");

        NewLine."Receipt Attached" := SourceLine."Receipt Attached";
        NewLine."Receipt Entry" := SourceLine."Receipt Entry";
        NewLine."No Receipt Type" := SourceLine."No Receipt Type";
        NewLine."No Receipt Reason" := SourceLine."No Receipt Reason";
        NewLine."Compliance Status" := SourceLine."Compliance Status";
        NewLine."No Receipt Generated At" := SourceLine."No Receipt Generated At";
        NewLine."No Receipt Generated By" := SourceLine."No Receipt Generated By";

        if IsNullGuid(SourceLine."No Receipt Declaration ID") then
            exit;

        // The declaration is identified by the system id of its attachment, which is new on the copy.
        DocumentAttachment.SetRange("Table ID", Database::"Expense Report Line");
        DocumentAttachment.SetRange("No.", NewLine."Document No.");
        DocumentAttachment.SetRange("Line No.", NewLine."Line No.");
        DocumentAttachment.SetRange("No Receipt Declaration", true);
        DocumentAttachment.SetRange("System Generated", true);
        if DocumentAttachment.FindFirst() then
            NewLine."No Receipt Declaration ID" := DocumentAttachment.SystemId;
    end;

    internal procedure GetSplitAmount(ExpenseReportLine: Record "Expense Report Line"; SplitMethod: Enum "Expense Split Method"; SplitValue: Decimal): Decimal
    var
        Currency: Record Currency;
    begin
        if SplitMethod = SplitMethod::Amount then
            exit(SplitValue);

        Currency.Initialize(ExpenseReportLine."Expense Currency Code");
        exit(Round(GetOriginalAmount(ExpenseReportLine) * SplitValue / 100, Currency."Amount Rounding Precision"));
    end;

    internal procedure GetSplitPercentage(ExpenseReportLine: Record "Expense Report Line"; SplitAmount: Decimal): Decimal
    var
        OriginalAmount: Decimal;
    begin
        OriginalAmount := GetOriginalAmount(ExpenseReportLine);
        if OriginalAmount = 0 then
            exit(0);

        exit(Round(SplitAmount / OriginalAmount * 100, 0.00001));
    end;

    local procedure GetSplitPercentageDone(ExpenseReportLine: Record "Expense Report Line"): Decimal
    var
        ExpenseSplitLine: Record "Expense Split Line";
    begin
        ExpenseSplitLine.SetRange("Expense Report No.", ExpenseReportLine."Document No.");
        ExpenseSplitLine.SetRange("Expense Report Line No.", ExpenseReportLine."Line No.");
        ExpenseSplitLine.CalcSums(Percentage);
        exit(ExpenseSplitLine.Percentage);
    end;

    local procedure GetLineNoStep(ExpenseReportLine: Record "Expense Report Line"; NewLineCount: Integer): Integer
    var
        NextLine: Record "Expense Report Line";
        Step: Integer;
    begin
        NextLine.SetRange("Document No.", ExpenseReportLine."Document No.");
        NextLine.SetFilter("Line No.", '>%1', ExpenseReportLine."Line No.");
        if not NextLine.FindFirst() then
            exit(10000);

        Step := (NextLine."Line No." - ExpenseReportLine."Line No.") div (NewLineCount + 1);
        if Step < 1 then
            Error(NoRoomForNewLinesErr, ExpenseReportLine."Line No.", ExpenseReportLine."Document No.");

        exit(Step);
    end;
}
