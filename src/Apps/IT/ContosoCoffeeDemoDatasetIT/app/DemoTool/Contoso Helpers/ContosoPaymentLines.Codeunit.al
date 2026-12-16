// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.DemoTool.Helpers;

using Microsoft.Foundation.PaymentTerms;

codeunit 12223 "Contoso Payment Lines"
{
    InherentEntitlements = X;
    InherentPermissions = X;
    Permissions =
#if not CLEAN30
        tabledata "Payment Lines" = rim;
#else
        tabledata "Payment Term Installment" = rim;
#endif

    procedure SetOverwriteData(Overwrite: Boolean)
    begin
        OverwriteData := Overwrite;
    end;

#if not CLEAN30
    [Obsolete('Replaced by InsertPaymentTermInstallment.', '30.0')]
    procedure InsertPaymentLines(Type: Enum "Payment Lines Document Type"; Code: Code[10]; LineNo: Integer; PaymentPerc: Decimal; DueDateCalculation: DateFormula; DiscountDateCalculation: DateFormula; DiscountPerc: Decimal; SalesPurchase: Option; JournalTemplateName: Code[10]; JournalLineNo: Integer)
    var
        PaymentLines: Record "Payment Lines";
        Exists: Boolean;
    begin
        if PaymentLines.Get(SalesPurchase, Type, Code, JournalTemplateName, JournalLineNo, LineNo) then begin
            Exists := true;

            if not OverwriteData then
                exit;
        end;

        PaymentLines.Validate(Type, Type);
        PaymentLines.Validate(Code, Code);
        PaymentLines.Validate("Line No.", LineNo);
        PaymentLines.Validate("Payment %", PaymentPerc);
        PaymentLines.Validate("Due Date Calculation", DueDateCalculation);
        PaymentLines.Validate("Discount Date Calculation", DiscountDateCalculation);
        PaymentLines.Validate("Discount %", DiscountPerc);
        PaymentLines.Validate("Sales/Purchase", SalesPurchase);
        PaymentLines.Validate("Journal Template Name", JournalTemplateName);
        PaymentLines.Validate("Journal Line No.", JournalLineNo);

        if Exists then
            PaymentLines.Modify(true)
        else
            PaymentLines.Insert(true);
    end;
#else
    procedure InsertPaymentTermInstallment(PaymentTermsCode: Code[10]; LineNo: Integer; PaymentPerc: Decimal; DueDateCalculation: Text[30])
    var
        PaymentTermInstallment: Record "Payment Term Installment";
        Exists: Boolean;
    begin
        if PaymentTermInstallment.Get(PaymentTermsCode, LineNo) then begin
            Exists := true;

            if not OverwriteData then
                exit;
        end;

        PaymentTermInstallment.Validate("Payment Terms Code", PaymentTermsCode);
        PaymentTermInstallment.Validate("Line No.", LineNo);
        PaymentTermInstallment.Validate("Allocation Type", PaymentTermInstallment."Allocation Type"::Percentage);
        PaymentTermInstallment.Validate("Payment %", PaymentPerc);
        Evaluate(PaymentTermInstallment."Due Date Calculation", DueDateCalculation);
        Evaluate(PaymentTermInstallment."Discount Date Calculation", '<0D>');
        PaymentTermInstallment.Validate("Discount %", 0);

        if Exists then
            PaymentTermInstallment.Modify(true)
        else
            PaymentTermInstallment.Insert(true);
    end;
#endif

    var
        OverwriteData: Boolean;
}
