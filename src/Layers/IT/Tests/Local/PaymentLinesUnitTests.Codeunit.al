// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Foundation.PaymentTerms.Test;

using Microsoft.Foundation.PaymentTerms;
using Microsoft.Sales.Document;

codeunit 144209 "Payment Lines Unit Tests"
{
    Subtype = Test;
    TestPermissions = NonRestrictive;

    var
        Assert: Codeunit Assert;
        LibraryERM: Codeunit "Library - ERM";
        LibrarySales: Codeunit "Library - Sales";

    [Test]
    procedure MonthEndInstallmentsNonLeapYearJanuary()
    var
        SalesHeader: Record "Sales Header";
        PaymentTermsCode: Code[10];
    begin
        // [FEATURE] [Payment Lines] [Payment Terms]
        // [SCENARIO] Three installments fall at the next three calendar month ends for January month end in a non-leap year.

        // [GIVEN] A sales invoice and payment terms with three calendar month-end installments.
        PaymentTermsCode := CreateMonthEndPaymentTerms(33.33);
        LibrarySales.CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::Invoice, LibrarySales.CreateCustomerNo());
        SalesHeader."Document Date" := 20260131D;

        // [WHEN] Assign the payment terms to the invoice.
        SalesHeader.Validate("Payment Terms Code", PaymentTermsCode);

        // [THEN] The three generated payment lines have the expected due dates and percentages.
        VerifyMonthEndPaymentLines(SalesHeader."No.", 20260228D, 20260331D, 20260430D, 33.33);
    end;

    [Test]
    procedure MonthEndInstallmentsLeapYearJanuary()
    var
        SalesHeader: Record "Sales Header";
        PaymentTermsCode: Code[10];
    begin
        // [FEATURE] [Payment Lines] [Payment Terms]
        // [SCENARIO] Three installments fall at the next three calendar month ends for January month end in a leap year.

        // [GIVEN] A sales invoice and payment terms with three calendar month-end installments.
        PaymentTermsCode := CreateMonthEndPaymentTerms(33.33);
        LibrarySales.CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::Invoice, LibrarySales.CreateCustomerNo());
        SalesHeader."Document Date" := 20240131D;

        // [WHEN] Assign the payment terms to the invoice.
        SalesHeader.Validate("Payment Terms Code", PaymentTermsCode);

        // [THEN] The three generated payment lines have the expected due dates and percentages.
        VerifyMonthEndPaymentLines(SalesHeader."No.", 20240229D, 20240331D, 20240430D, 33.33);
    end;

    [Test]
    procedure MonthEndInstallmentsMarchMonthEnd()
    var
        SalesHeader: Record "Sales Header";
        PaymentTermsCode: Code[10];
    begin
        // [FEATURE] [Payment Lines] [Payment Terms]
        // [SCENARIO] Three installments fall at the next three calendar month ends for March month end.

        // [GIVEN] A sales invoice and payment terms with three calendar month-end installments.
        PaymentTermsCode := CreateMonthEndPaymentTerms(33.33);
        LibrarySales.CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::Invoice, LibrarySales.CreateCustomerNo());
        SalesHeader."Document Date" := 20260331D;

        // [WHEN] Assign the payment terms to the invoice.
        SalesHeader.Validate("Payment Terms Code", PaymentTermsCode);

        // [THEN] The three generated payment lines have the expected due dates and percentages.
        VerifyMonthEndPaymentLines(SalesHeader."No.", 20260430D, 20260531D, 20260630D, 33.33);
    end;

    [Test]
    procedure MonthEndInstallmentsAugustMonthEnd()
    var
        SalesHeader: Record "Sales Header";
        PaymentTermsCode: Code[10];
    begin
        // [FEATURE] [Payment Lines] [Payment Terms]
        // [SCENARIO] Three installments fall at the next three calendar month ends for August month end.

        // [GIVEN] A sales invoice and payment terms with three calendar month-end installments.
        PaymentTermsCode := CreateMonthEndPaymentTerms(33.33);
        LibrarySales.CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::Invoice, LibrarySales.CreateCustomerNo());
        SalesHeader."Document Date" := 20260831D;

        // [WHEN] Assign the payment terms to the invoice.
        SalesHeader.Validate("Payment Terms Code", PaymentTermsCode);

        // [THEN] The three generated payment lines have the expected due dates and percentages.
        VerifyMonthEndPaymentLines(SalesHeader."No.", 20260930D, 20261031D, 20261130D, 33.33);
    end;

    [Test]
    procedure MonthEndInstallmentsYearBoundary()
    var
        SalesHeader: Record "Sales Header";
        PaymentTermsCode: Code[10];
    begin
        // [FEATURE] [Payment Lines] [Payment Terms]
        // [SCENARIO] Three installments fall at the next three calendar month ends for December month end across the year boundary.

        // [GIVEN] A sales invoice and payment terms with three calendar month-end installments.
        PaymentTermsCode := CreateMonthEndPaymentTerms(33.33);
        LibrarySales.CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::Invoice, LibrarySales.CreateCustomerNo());
        SalesHeader."Document Date" := 20261231D;

        // [WHEN] Assign the payment terms to the invoice.
        SalesHeader.Validate("Payment Terms Code", PaymentTermsCode);

        // [THEN] The three generated payment lines have the expected due dates and percentages.
        VerifyMonthEndPaymentLines(SalesHeader."No.", 20270131D, 20270228D, 20270331D, 33.33);
    end;

    [Test]
    procedure MonthEndInstallmentsMidMonth()
    var
        SalesHeader: Record "Sales Header";
        PaymentTermsCode: Code[10];
    begin
        // [FEATURE] [Payment Lines] [Payment Terms]
        // [SCENARIO] Three installments fall at the next three calendar month ends for a document dated mid-month.

        // [GIVEN] A sales invoice and payment terms with three calendar month-end installments.
        PaymentTermsCode := CreateMonthEndPaymentTerms(33.33);
        LibrarySales.CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::Invoice, LibrarySales.CreateCustomerNo());
        SalesHeader."Document Date" := 20260115D;

        // [WHEN] Assign the payment terms to the invoice.
        SalesHeader.Validate("Payment Terms Code", PaymentTermsCode);

        // [THEN] The three generated payment lines have the expected due dates and percentages.
        VerifyMonthEndPaymentLines(SalesHeader."No.", 20260228D, 20260331D, 20260430D, 33.33);
    end;

    [Test]
    procedure MonthEndInstallmentsWholePercentInstallments()
    var
        SalesHeader: Record "Sales Header";
        PaymentTermsCode: Code[10];
    begin
        // [FEATURE] [Payment Lines] [Payment Terms]
        // [SCENARIO] Three installments fall at the next three calendar month ends for the whole-percent installment split used by 306090.

        // [GIVEN] A sales invoice and payment terms with three calendar month-end installments.
        PaymentTermsCode := CreateMonthEndPaymentTerms(33);
        LibrarySales.CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::Invoice, LibrarySales.CreateCustomerNo());
        SalesHeader."Document Date" := 20260131D;

        // [WHEN] Assign the payment terms to the invoice.
        SalesHeader.Validate("Payment Terms Code", PaymentTermsCode);

        // [THEN] The three generated payment lines have the expected due dates and percentages.
        VerifyMonthEndPaymentLines(SalesHeader."No.", 20260228D, 20260331D, 20260430D, 33);
    end;

    local procedure CreateMonthEndPaymentTerms(PaymentPct: Decimal): Code[10]
    var
        PaymentTerms: Record "Payment Terms";
    begin
        LibraryERM.CreatePaymentTermsIT(PaymentTerms);
        CreatePaymentTermLine(PaymentTerms.Code, '<CM+1M+CM>', PaymentPct);
        CreatePaymentTermLine(PaymentTerms.Code, '<CM+2M+CM>', PaymentPct);
        CreatePaymentTermLine(PaymentTerms.Code, '<CM+3M+CM>', 100 - 2 * PaymentPct);
        exit(PaymentTerms.Code);
    end;

    local procedure CreatePaymentTermLine(PaymentTermsCode: Code[10]; DueDateFormula: Text; PaymentPct: Decimal)
    var
        PaymentLines: Record "Payment Lines";
    begin
        LibraryERM.CreatePaymentLines(PaymentLines, PaymentLines."Sales/Purchase"::" ", PaymentLines.Type::"Payment Terms", PaymentTermsCode, '', 0);
        Evaluate(PaymentLines."Due Date Calculation", DueDateFormula);
        Evaluate(PaymentLines."Discount Date Calculation", '<0D>');
        PaymentLines.Validate("Payment %", PaymentPct);
        PaymentLines.Modify(true);
    end;

    local procedure VerifyMonthEndPaymentLines(DocumentNo: Code[20]; FirstDueDate: Date; SecondDueDate: Date; ThirdDueDate: Date; PaymentPct: Decimal)
    var
        PaymentLines: Record "Payment Lines";
    begin
        PaymentLines.SetRange("Sales/Purchase", PaymentLines."Sales/Purchase"::Sales);
        PaymentLines.SetRange(Type, PaymentLines.Type::Invoice);
        PaymentLines.SetRange(Code, DocumentNo);
        Assert.RecordCount(PaymentLines, 3);

        PaymentLines.Get(PaymentLines."Sales/Purchase"::Sales, PaymentLines.Type::Invoice, DocumentNo, '', 0, 10000);
        Assert.AreEqual(FirstDueDate, PaymentLines."Due Date", PaymentLines.FieldCaption("Due Date"));
        Assert.AreEqual(PaymentPct, PaymentLines."Payment %", PaymentLines.FieldCaption("Payment %"));

        PaymentLines.Get(PaymentLines."Sales/Purchase"::Sales, PaymentLines.Type::Invoice, DocumentNo, '', 0, 20000);
        Assert.AreEqual(SecondDueDate, PaymentLines."Due Date", PaymentLines.FieldCaption("Due Date"));
        Assert.AreEqual(PaymentPct, PaymentLines."Payment %", PaymentLines.FieldCaption("Payment %"));

        PaymentLines.Get(PaymentLines."Sales/Purchase"::Sales, PaymentLines.Type::Invoice, DocumentNo, '', 0, 30000);
        Assert.AreEqual(ThirdDueDate, PaymentLines."Due Date", PaymentLines.FieldCaption("Due Date"));
        Assert.AreEqual(100 - 2 * PaymentPct, PaymentLines."Payment %", PaymentLines.FieldCaption("Payment %"));
    end;
}
