codeunit 161370 "Create Payment Terms Lines"
{

    trigger OnRun()
    begin
        Evaluate(DueDateCalculation, '<CM>');
        Evaluate(DiscountDateCalculation, '<0D>');
        InsertPaymentTermLine(XxCM, 10000, 100, DueDateCalculation, DiscountDateCalculation, 0);

        Evaluate(DueDateCalculation, '<0D>');
        InsertPaymentTermLine(XxCOD, 10000, 100, DueDateCalculation, DiscountDateCalculation, 0);

        Evaluate(DueDateCalculation, '<1M>');
        Evaluate(DiscountDateCalculation, '<8D>');
        InsertPaymentTermLine(Xx1MxI8DIx, 10000, 100, DueDateCalculation, DiscountDateCalculation, 2);

        Evaluate(DueDateCalculation, '<14D>');
        Evaluate(DiscountDateCalculation, '<0D>');
        InsertPaymentTermLine(X14Days, 10000, 100, DueDateCalculation, DiscountDateCalculation, 0);

        Evaluate(DueDateCalculation, '<21D>');
        InsertPaymentTermLine(X21Days, 10000, 100, DueDateCalculation, DiscountDateCalculation, 0);

        Evaluate(DueDateCalculation, '<30D>');
        InsertPaymentTermLine(Xx30X2, 10000, 50, DueDateCalculation, DiscountDateCalculation, 0);
        Evaluate(DueDateCalculation, '<60D>');
        InsertPaymentTermLine(Xx30X2, 20000, 50, DueDateCalculation, DiscountDateCalculation, 0);

        Evaluate(DueDateCalculation, '<30D+CM>');
        InsertPaymentTermLine(Xx30X3FM, 10000, 33.33, DueDateCalculation, DiscountDateCalculation, 0);
        Evaluate(DueDateCalculation, '<60D+CM>');
        InsertPaymentTermLine(Xx30X3FM, 20000, 33.33, DueDateCalculation, DiscountDateCalculation, 0);

        Evaluate(DueDateCalculation, '<90D+CM>');
        InsertPaymentTermLine(Xx30X3FM, 30000, 33.34, DueDateCalculation, DiscountDateCalculation, 0);

        Evaluate(DueDateCalculation, '<7D>');
        InsertPaymentTermLine(X7Days, 10000, 100, DueDateCalculation, DiscountDateCalculation, 0);
    end;

    var
        XxCM: Label 'CM';
        XxCOD: Label 'COD';
        Xx1MxI8DIx: Label '1M(8D)';
        X14Days: Label '14 DAYS';
        X21Days: Label '21 DAYS';
        Xx30X2: Label '30X2';
        Xx30X3FM: Label '30X3FM';
        X7Days: Label '7 DAYS';
#if not CLEAN30
        PaymentLines: Record "Payment Lines";
#endif
        DueDateCalculation: DateFormula;
        DiscountDateCalculation: DateFormula;

    local procedure InsertPaymentTermLine(PaymentTermsCode: Code[10]; LineNo: Integer; PaymentPercent: Decimal; DueDateCalculation: DateFormula; DiscountDateCalculation: DateFormula; DiscountPercent: Decimal)
#if CLEAN30
    var
        PaymentTermInstallment: Record "Payment Term Installment";
#endif
    begin
#if not CLEAN30
        InsertData(PaymentLines.Type::"Payment Terms", PaymentTermsCode, LineNo, PaymentPercent, DueDateCalculation,
                   DiscountDateCalculation, DiscountPercent, 0D, 0D, PaymentLines."Sales/Purchase"::" ", '', 0);
#else
        PaymentTermInstallment.Init();
        PaymentTermInstallment."Payment Terms Code" := PaymentTermsCode;
        PaymentTermInstallment."Line No." := LineNo;
        PaymentTermInstallment."Allocation Type" := PaymentTermInstallment."Allocation Type"::Percentage;
        PaymentTermInstallment."Payment %" := PaymentPercent;
        PaymentTermInstallment."Due Date Calculation" := DueDateCalculation;
        PaymentTermInstallment."Discount Date Calculation" := DiscountDateCalculation;
        PaymentTermInstallment."Discount %" := DiscountPercent;
        PaymentTermInstallment.Insert();
#endif
    end;

#if not CLEAN30
    [Obsolete('Replaced by global Payment Installments feature.', '30.0')]
    procedure InsertData(Type: Enum "Payment Lines Document Type"; "Code": Code[10]; "Line No.": Integer; "Payment %": Decimal; "Due Date Calculation": DateFormula; "Discount Date Calculation": DateFormula; "Discount %": Decimal; "Due Date": Date; "Pmt. Discount Date": Date; "Sales/Purchase": Option; "Journal Template Name": Code[10]; "Journal Line No.": Integer)
    begin
        PaymentLines.Init();
        PaymentLines.Type := Type;
        PaymentLines.Code := Code;
        PaymentLines."Line No." := "Line No.";
        PaymentLines."Payment %" := "Payment %";
        PaymentLines."Due Date Calculation" := "Due Date Calculation";
        PaymentLines."Discount Date Calculation" := "Discount Date Calculation";
        PaymentLines."Discount %" := "Discount %";
        PaymentLines."Due Date" := "Due Date";
        PaymentLines."Pmt. Discount Date" := "Pmt. Discount Date";
        PaymentLines."Sales/Purchase" := "Sales/Purchase";
        PaymentLines."Journal Template Name" := "Journal Template Name";
        PaymentLines."Journal Line No." := "Journal Line No.";
        PaymentLines.Insert();
    end;
#endif
}

