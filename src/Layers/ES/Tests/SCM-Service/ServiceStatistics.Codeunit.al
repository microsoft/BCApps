// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Service.Test;

using Microsoft.Finance.Currency;
using Microsoft.Finance.GeneralLedger.Setup;
using Microsoft.Finance.GeneralLedger.Account;
using Microsoft.Finance.GeneralLedger.Ledger;
using Microsoft.Finance.SalesTax;
using Microsoft.Finance.VAT.Calculation;
using Microsoft.Finance.VAT.Ledger;
using Microsoft.Finance.VAT.Setup;
using Microsoft.Inventory.Item;
using Microsoft.Sales.Customer;
using Microsoft.Sales.Pricing;
using Microsoft.Sales.Receivables;
using Microsoft.Sales.Setup;
using Microsoft.Service.Document;
using Microsoft.Service.History;
using Microsoft.Service.Pricing;
using Microsoft.Service.Posting;
using Microsoft.Service.Setup;
using System.Environment.Configuration;
using System.TestLibraries.Utilities;

codeunit 136130 "Service Statistics"
{
    Subtype = Test;
    TestPermissions = Disabled;
    EventSubscriberInstance = Manual;

    trigger OnRun()
    begin
        // [FEATURE] [Statistics] [Service]
        isInitialized := false;
    end;

    var
        LibrarySetupStorage: Codeunit "Library - Setup Storage";
        LibraryERM: Codeunit "Library - ERM";
        LibraryUtility: Codeunit "Library - Utility";
        LibraryInventory: Codeunit "Library - Inventory";
        LibraryResource: Codeunit "Library - Resource";
        LibraryRandom: Codeunit "Library - Random";
        LibrarySales: Codeunit "Library - Sales";
        LibraryService: Codeunit "Library - Service";
        Assert: Codeunit Assert;
        LibraryTestInitialize: Codeunit "Library - Test Initialize";
        LibraryERMCountryData: Codeunit "Library - ERM Country Data";
        LibraryVariableStorage: Codeunit "Library - Variable Storage";
        AmountErr: Label 'Amount %1 must be equal to %2.', Comment = '%1 and %2 are amounts.';
        VATAmountErr: Label 'VAT Amount %1 must be equal to %2.', Comment = '%1 and %2 are VAT amounts.';
        InvoiceDiscountAmountErr: Label 'Invoice Discount Amount %1 must be equal to %2.', Comment = '%1 and %2 are invoice discount amounts.';
        SalesLCYErr: Label 'Sales(LCY) %1 must be equal to %2.', Comment = '%1 and %2 are sales amounts.';
        VATBaseAmountErr: Label 'VAT Base Amount %1 must be equal to %2.', Comment = '%1 and %2 are amounts.';
        isInitialized: Boolean;
        Type2: Option " ",Item,Resource,Cost,"G/L Account";
        No2: Code[20];
        ItemNo: Code[20];
        GLAccountNo: Code[20];
        ResourceNo: Code[20];
        CostCode: Code[20];
        DocumentNo2: Code[20];
        DocumentType2: Enum "Service Document Type";
        CreditLimitLCY: Decimal;
        UpdateDiscountAmount: Boolean;
        UpdateTotalVAT: Boolean;
        IncorrectInvoiceDiscountAmountErr: Label 'Incorrect Invoice Discount Amount.';
        OrigProfitLCYErr: Label 'Original Profit (LCY) is incorrect for service order %1.', Comment = '%1 is a document number.';
        OrigProfitPctErr: Label 'Original Profit Percent  is incorrect for service order %1.', Comment = '%1 is a document number.';
        AdjProfitLCYErr: Label 'Adjusted Profit (LCY) is incorrect for service order %1.', Comment = '%1 is a document number.';
        AdjProfitPctErr: Label 'Adjusted Profit Percent  is incorrect for service order %1.', Comment = '%1 is a document number.';
        InvDiscountAmountErr: Label 'Posted Service Invoice Line should have the Invoice Discount Amount';
        ChangeDocumentTaxPrice: Boolean;

    [Test]
    [Scope('OnPrem')]
    procedure ServiceQuantityStatisticsUseWholeCAScopeWithoutChangingSource()
    var
        TaxArea: Record "Tax Area";
        TaxDetail: Record "Tax Detail";
        ServiceHeader: Record "Service Header";
        TempServiceLine: Record "Service Line" temporary;
        TempPreview: Record "Service Line" temporary;
        TempTaxLine: Record "Sales Tax Amount Line" temporary;
        ServiceTaxIntegration: Codeunit "Serv. Tax Document Integration";
        OriginalView: Text;
    begin
        if not TaxArea.IsDocumentTaxModeConfigurable() then
            exit;
        Initialize();
        CreateServiceDocumentTaxSetup(TaxArea, TaxDetail, TaxArea."Sales Tax Calculation Mode"::"CA Document");
        PreparePolicyServiceHeader(ServiceHeader, TaxArea.Code);
        CreatePolicyServiceLine(TempServiceLine, ServiceHeader, TaxDetail."Tax Group Code", 10000);
        TempServiceLine."Qty. to Invoice" := 1;
        TempServiceLine."Inv. Disc. Amount to Invoice" := 5;
        TempServiceLine.Modify();
        CreatePolicyServiceLine(TempServiceLine, ServiceHeader, TaxDetail."Tax Group Code", 20000);
        TempServiceLine."Qty. to Invoice" := 1;
        TempServiceLine."Inv. Disc. Amount to Invoice" := 5;
        TempServiceLine.Modify();
        TempServiceLine.SetRange("Line No.", 20000);
        OriginalView := TempServiceLine.GetView();

        Assert.IsTrue(
            ServiceTaxIntegration.PreviewServiceQuantity(ServiceHeader, TempServiceLine, 1, TempPreview, TempTaxLine),
            'Invoicing statistics must use shared tax.');

        Assert.AreEqual(OriginalView, TempServiceLine.GetView(), 'Preview must preserve filters.');
        TempServiceLine.TestField("Line Amount", 110);
        TempServiceLine.TestField("Inv. Discount Amount", 10);
        TempPreview.CalcSums(Amount, "Amount Including VAT");
        TempPreview.TestField(Amount, 100);
        TempPreview.TestField("Amount Including VAT", 110);
        TempTaxLine.FindFirst();
        TempTaxLine.TestField("Tax Base Amount", 100);
        TempTaxLine.TestField("Calculated Tax Amount", 10);
        TaxArea."Sales Tax Calculation Mode" := TaxArea."Sales Tax Calculation Mode"::Legacy;
        TaxArea.Modify();
        Assert.IsFalse(
            ServiceTaxIntegration.PreviewServiceQuantity(ServiceHeader, TempServiceLine, 1, TempPreview, TempTaxLine),
            'Legacy must retain the existing service calculation.');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ServiceStatisticsDiscountAndEditedTaxArePostedOnce()
    var
        TaxArea: Record "Tax Area";
        ServiceHeader: Record "Service Header";
        ServiceInvoiceHeader: Record "Service Invoice Header";
        ServiceLine: Record "Service Line";
        TempPreview: Record "Service Line" temporary;
        TempTaxLine: Record "Sales Tax Amount Line" temporary;
        TaxDifference: Record "Sales Tax Amount Difference";
        SalesSetup: Record "Sales & Receivables Setup";
        GLSetup: Record "General Ledger Setup";
        ServiceTaxIntegration: Codeunit "Serv. Tax Document Integration";
        TaxAccountNo: Code[20];
        SourceNo: Code[20];
    begin
        if not TaxArea.IsDocumentTaxModeConfigurable() then
            exit;
        Initialize();
        CreatePostingTaxServiceDocument(ServiceHeader, ServiceLine, TaxAccountNo, ServiceHeader."Document Type"::Invoice);
        SalesSetup.Get();
        SalesSetup."Allow VAT Difference" := true;
        SalesSetup.Modify();
        GLSetup.Get();
        GLSetup."Max. VAT Difference Allowed" := 1;
        GLSetup.Modify();
        ServiceTaxIntegration.UpdateServiceStatistics(ServiceHeader, TempTaxLine, 0, true, 40);
        Clear(ServiceLine);
        ServiceTaxIntegration.PreviewServiceQuantity(ServiceHeader, ServiceLine, 0, TempPreview, TempTaxLine);
        TempPreview.CalcSums(Amount, "Amount Including VAT");
        TempPreview.TestField(Amount, 360);
        TempPreview.TestField("Amount Including VAT", 422);
        TempTaxLine.FindFirst();
        TempTaxLine.Validate("Tax Amount", TempTaxLine."Tax Amount" + 0.02);
        TempTaxLine.Modified := true;
        TempTaxLine.Modify();
        ServiceTaxIntegration.UpdateServiceStatistics(ServiceHeader, TempTaxLine, 0, false, 0);
        SourceNo := ServiceHeader."No.";

        LibraryService.PostServiceOrder(ServiceHeader, true, false, true);

        VerifyPostedServiceDocumentTax(SourceNo, TaxAccountNo, 360, 62.02, 62.02, false);
        TaxDifference.SetRange("Document Product Area", TaxDifference."Document Product Area"::Service);
        TaxDifference.SetRange("Document No.", SourceNo);
        Assert.IsTrue(TaxDifference.IsEmpty(), 'Posting must consume the applied tax difference.');
        ServiceInvoiceHeader.SetRange("Pre-Assigned No.", SourceNo);
        ServiceInvoiceHeader.FindFirst();
        TaxDifference.SetRange("Document Product Area", TaxDifference."Document Product Area"::"Posted Service");
        TaxDifference.SetRange("Document No.", ServiceInvoiceHeader."No.");
        TaxDifference.FindFirst();
        TaxDifference.TestField("Document Type", TaxDifference."Document Type"::Invoice);
        TaxDifference.TestField("Tax Difference", 0.02);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ServicePartialInvoiceUsesFCYQuantityThreshold()
    var
        TaxArea: Record "Tax Area";
        ServiceHeader: Record "Service Header";
        ServiceLine: Record "Service Line";
        Currency: Record Currency;
        TaxAccountNo: Code[20];
        SourceNo: Code[20];
    begin
        if not TaxArea.IsDocumentTaxModeConfigurable() then
            exit;
        Initialize();
        CreatePostingTaxServiceDocument(ServiceHeader, ServiceLine, TaxAccountNo, ServiceHeader."Document Type"::Order);
        LibraryERM.CreateCurrency(Currency);
        LibraryERM.CreateExchangeRate(Currency.Code, WorkDate(), 2, 2);
        ServiceHeader."Currency Code" := Currency.Code;
        ServiceHeader."Currency Factor" := 2;
        ServiceHeader.Modify();
        Clear(ServiceLine);
        ServiceLine.SetRange("Document Type", ServiceHeader."Document Type");
        ServiceLine.SetRange("Document No.", ServiceHeader."No.");
        if ServiceLine.FindSet() then
            repeat
                ServiceLine."Currency Code" := Currency.Code;
                ServiceLine.Validate("Qty. to Ship", 5);
                ServiceLine.Validate("Qty. to Invoice", 5);
                ServiceLine.Modify(true);
            until ServiceLine.Next() = 0;
        SourceNo := ServiceHeader."No.";

        LibraryService.PostServiceOrder(ServiceHeader, true, false, true);

        VerifyPostedServiceDocumentTax(SourceNo, TaxAccountNo, 200, 20, 10, false);
        ServiceLine.FindFirst();
        ServiceLine.TestField("Quantity Invoiced", 5);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ServicePostingRejectsPriceChangedAfterTaxCalculation()
    var
        TaxArea: Record "Tax Area";
        ServiceHeader: Record "Service Header";
        ServiceLine: Record "Service Line";
        TaxAccountNo: Code[20];
    begin
        if not TaxArea.IsDocumentTaxModeConfigurable() then
            exit;
        Initialize();
        CreatePostingTaxServiceDocument(ServiceHeader, ServiceLine, TaxAccountNo, ServiceHeader."Document Type"::Order);
        ChangeDocumentTaxPrice := true;
        BindSubscription(this);

        asserterror LibraryService.PostServiceOrder(ServiceHeader, true, false, true);

        Assert.ExpectedError('have changed since sales tax was calculated');
        UnbindSubscription(this);
        ChangeDocumentTaxPrice := false;
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ServiceCreditMemoPostsDiscountedEditedTaxWithCreditSigns()
    var
        TaxArea: Record "Tax Area";
        ServiceHeader: Record "Service Header";
        ServiceLine: Record "Service Line";
        TempPreview: Record "Service Line" temporary;
        TempTaxLine: Record "Sales Tax Amount Line" temporary;
        TaxDifference: Record "Sales Tax Amount Difference";
        SalesSetup: Record "Sales & Receivables Setup";
        GLSetup: Record "General Ledger Setup";
        ServiceTaxIntegration: Codeunit "Serv. Tax Document Integration";
        TaxAccountNo: Code[20];
        SourceNo: Code[20];
        PostedDocumentNo: Code[20];
    begin
        // [SCENARIO] Credit memo tax is reversed once and edited differences follow the posted credit memo.
        if not TaxArea.IsDocumentTaxModeConfigurable() then
            exit;
        Initialize();
        CreatePostingTaxServiceDocument(ServiceHeader, ServiceLine, TaxAccountNo, ServiceHeader."Document Type"::"Credit Memo");
        SalesSetup.Get();
        SalesSetup."Allow VAT Difference" := true;
        SalesSetup.Modify();
        GLSetup.Get();
        GLSetup."Max. VAT Difference Allowed" := 1;
        GLSetup.Modify();
        ServiceTaxIntegration.UpdateServiceStatistics(ServiceHeader, TempTaxLine, 0, true, 40);
        Clear(ServiceLine);
        ServiceTaxIntegration.PreviewServiceQuantity(ServiceHeader, ServiceLine, 0, TempPreview, TempTaxLine);
        TempPreview.CalcSums(Amount, "Amount Including VAT");
        TempPreview.TestField(Amount, 360);
        TempPreview.TestField("Amount Including VAT", 422);
        TempTaxLine.FindFirst();
        TempTaxLine.Validate("Tax Amount", TempTaxLine."Tax Amount" + 0.02);
        TempTaxLine.Modified := true;
        TempTaxLine.Modify();
        ServiceTaxIntegration.UpdateServiceStatistics(ServiceHeader, TempTaxLine, 0, false, 0);
        SourceNo := ServiceHeader."No.";

        LibraryService.PostServiceOrder(ServiceHeader, true, false, true);

        PostedDocumentNo := VerifyPostedServiceDocumentTax(SourceNo, TaxAccountNo, 360, 62.02, 62.02, true);
        TaxDifference.SetRange("Document Product Area", TaxDifference."Document Product Area"::Service);
        TaxDifference.SetRange("Document No.", SourceNo);
        Assert.IsTrue(TaxDifference.IsEmpty(), 'The credit memo must consume its source tax difference.');
        TaxDifference.SetRange("Document Product Area", TaxDifference."Document Product Area"::"Posted Service");
        TaxDifference.SetRange("Document No.", PostedDocumentNo);
        TaxDifference.FindFirst();
        TaxDifference.TestField("Document Type", TaxDifference."Document Type"::"Credit Memo");
        TaxDifference.TestField("Tax Difference", 0.02);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ServiceCreditMemoPostsFCYExciseByQuantityWithRemainders()
    var
        TaxArea: Record "Tax Area";
        TaxAreaLine: Record "Tax Area Line";
        TaxDetail: Record "Tax Detail";
        ServiceHeader: Record "Service Header";
        ServiceLine: Record "Service Line";
        Currency: Record Currency;
        CustLedgerEntry: Record "Cust. Ledger Entry";
        TaxAccountNo: Code[20];
        SourceNo: Code[20];
        PostedDocumentNo: Code[20];
        LineQuantity: Integer;
    begin
        // [SCENARIO] FCY excise uses quantity times rate, carries fractional allocations, and credits the customer once.
        if not TaxArea.IsDocumentTaxModeConfigurable() then
            exit;
        Initialize();
        CreatePostingTaxServiceDocument(ServiceHeader, ServiceLine, TaxAccountNo, ServiceHeader."Document Type"::"Credit Memo");
        TaxArea.Get(ServiceHeader."Tax Area Code");
        TaxArea.Validate("Sales Tax Calculation Mode", TaxArea."Sales Tax Calculation Mode"::"US Document");
        TaxArea.Modify();
        TaxAreaLine.SetRange("Tax Area", TaxArea.Code);
        TaxAreaLine.FindFirst();
        TaxDetail.SetRange("Tax Jurisdiction Code", TaxAreaLine."Tax Jurisdiction Code");
        TaxDetail.SetRange("Tax Group Code", ServiceLine."Tax Group Code");
        TaxDetail.FindFirst();
        TaxDetail.Rename(
            TaxDetail."Tax Jurisdiction Code", TaxDetail."Tax Group Code", TaxDetail."Tax Type"::"Excise Tax", TaxDetail."Effective Date");
        TaxDetail."Maximum Amount/Qty." := 0;
        TaxDetail."Tax Below Maximum" := 0.335;
        TaxDetail.Modify();
        SetServiceDocumentTaxCurrency(ServiceHeader, ServiceLine, Currency);
        ServiceLine.FindSet();
        repeat
            LineQuantity += 1;
            ServiceLine.Validate(Quantity, LineQuantity);
            ServiceLine.Modify(true);
        until ServiceLine.Next() = 0;
        SourceNo := ServiceHeader."No.";

        LibraryService.PostServiceOrder(ServiceHeader, true, false, true);

        PostedDocumentNo := VerifyPostedServiceDocumentTax(SourceNo, TaxAccountNo, 60, 2.01, 1.01, true);
        CustLedgerEntry.SetRange("Document No.", PostedDocumentNo);
        CustLedgerEntry.FindFirst();
        CustLedgerEntry.CalcFields("Original Amt. (LCY)");
        CustLedgerEntry.TestField("Original Amt. (LCY)", -31.01);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ServiceInvoiceAndCreditMemoRoundingPreserveDocumentTax()
    var
        TaxArea: Record "Tax Area";
        ServiceHeader: Record "Service Header";
    begin
        // [SCENARIO] Upward/downward invoice rounding changes the payable, not the shared tax, for invoices and credits.
        if not TaxArea.IsDocumentTaxModeConfigurable() then
            exit;
        Initialize();
        VerifyServiceTaxRounding(ServiceHeader."Document Type"::Invoice, 10.003, 30.01, 230);
        VerifyServiceTaxRounding(ServiceHeader."Document Type"::Invoice, 10.023, 30.09, 231);
        VerifyServiceTaxRounding(ServiceHeader."Document Type"::"Credit Memo", 10.003, 30.01, 230);
        VerifyServiceTaxRounding(ServiceHeader."Document Type"::"Credit Memo", 10.023, 30.09, 231);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ServicePartialFCYInvoiceKeepsRoundingVATSeparateFromTax()
    var
        TaxArea: Record "Tax Area";
        ServiceHeader: Record "Service Header";
        ServiceInvoiceHeader: Record "Service Invoice Header";
        ServiceInvoiceLine: Record "Service Invoice Line";
        ServiceLine: Record "Service Line";
        Currency: Record Currency;
        VATPostingSetup: Record "VAT Posting Setup";
        VATProductPostingGroup: Record "VAT Product Posting Group";
        GLEntry: Record "G/L Entry";
        CustLedgerEntry: Record "Cust. Ledger Entry";
        TaxAccountNo: Code[20];
        RoundingAccountNo: Code[20];
        SourceNo: Code[20];
    begin
        // [SCENARIO] Normal VAT on an FCY partial invoice's rounding line is posted once and excluded from shared-tax reconciliation.
        if not TaxArea.IsDocumentTaxModeConfigurable() then
            exit;
        Initialize();
        CreatePostingTaxServiceDocument(ServiceHeader, ServiceLine, TaxAccountNo, ServiceHeader."Document Type"::Order);
        SetServiceDocumentTaxCurrency(ServiceHeader, ServiceLine, Currency);
        LibraryERM.CreateVATProductPostingGroup(VATProductPostingGroup);
        LibraryERM.CreateVATPostingSetup(VATPostingSetup, ServiceHeader."VAT Bus. Posting Group", VATProductPostingGroup.Code);
        VATPostingSetup.Validate("VAT Calculation Type", VATPostingSetup."VAT Calculation Type"::"Normal VAT");
        VATPostingSetup.Validate("VAT %", 25);
        VATPostingSetup."Sales VAT Account" := LibraryERM.CreateGLAccountNo();
        VATPostingSetup.Modify(true);
        RoundingAccountNo := CreateServiceTaxRoundingAccount(ServiceHeader, VATPostingSetup);
        ServiceLine.FindSet();
        repeat
            ServiceLine.Validate("Unit Price", 20.006);
            ServiceLine.Validate("Qty. to Ship", 5);
            ServiceLine.Validate("Qty. to Invoice", 5);
            ServiceLine.Modify(true);
        until ServiceLine.Next() = 0;
        SourceNo := ServiceHeader."No.";

        LibraryService.PostServiceOrder(ServiceHeader, true, false, true);

        ServiceInvoiceHeader.SetRange("Order No.", SourceNo);
        ServiceInvoiceHeader.FindFirst();
        ServiceInvoiceHeader.CalcFields(Amount, "Amount Including VAT");
        ServiceInvoiceHeader.TestField(Amount, 200);
        ServiceInvoiceHeader.TestField("Amount Including VAT", 220);
        VerifyServiceTaxEntries(ServiceInvoiceHeader."No.", TaxAccountNo, -10.01, -10);
        VerifyServiceTaxCustomerEntry(ServiceInvoiceHeader."No.", 220);
        CustLedgerEntry.SetRange("Document No.", ServiceInvoiceHeader."No.");
        CustLedgerEntry.FindFirst();
        CustLedgerEntry.CalcFields("Original Amt. (LCY)");
        CustLedgerEntry.TestField("Original Amt. (LCY)", 110);
        GLEntry.SetRange("Document No.", ServiceInvoiceHeader."No.");
        GLEntry.SetRange("G/L Account No.", VATPostingSetup."Sales VAT Account");
        GLEntry.CalcSums(Amount);
        GLEntry.TestField(Amount, 0.01);
        ServiceInvoiceLine.SetRange("Document No.", ServiceInvoiceHeader."No.");
        ServiceInvoiceLine.SetRange("No.", RoundingAccountNo);
        ServiceInvoiceLine.FindFirst();
        ServiceInvoiceLine.TestField(Amount, -0.06);
        ServiceInvoiceLine.TestField("Amount Including VAT", -0.07);
        ServiceInvoiceLine.TestField("Tax Liable", false);
        ServiceLine.FindFirst();
        ServiceLine.TestField("Quantity Invoiced", 5);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Serv-Amounts Mgt.", 'OnBeforeDivideAmount', '', false, false)]
    local procedure ChangeServicePostingTaxInput(var ServiceLine: Record "Service Line"; QtyType: Option General,Invoicing,Shipping)
    begin
        if ChangeDocumentTaxPrice and (QtyType = QtyType::Invoicing) then
            ServiceLine."Unit Price" += 1;
    end;

    local procedure CreatePostingTaxServiceDocument(
        var ServiceHeader: Record "Service Header"; var ServiceLine: Record "Service Line"; var TaxAccountNo: Code[20]; DocumentType: Enum "Service Document Type")
    var
        TaxArea: Record "Tax Area";
        TaxDetail: Record "Tax Detail";
        TaxJurisdiction: Record "Tax Jurisdiction";
        VATPostingSetup: Record "VAT Posting Setup";
        GLAccount: Record "G/L Account";
        SalesSetup: Record "Sales & Receivables Setup";
        LineIndex: Integer;
    begin
        CreateServiceDocumentTaxSetup(TaxArea, TaxDetail, TaxArea."Sales Tax Calculation Mode"::"CA Document");
        TaxJurisdiction.Get(TaxDetail."Tax Jurisdiction Code");
        TaxAccountNo := LibraryERM.CreateGLAccountNo();
        TaxJurisdiction."Tax Account (Sales)" := TaxAccountNo;
        TaxJurisdiction.Modify();
        SalesSetup.Get();
        SalesSetup."Calc. Inv. Discount" := false;
        SalesSetup."Invoice Rounding" := false;
        SalesSetup.Modify();
        LibraryERM.CreateVATPostingSetupWithAccounts(VATPostingSetup, VATPostingSetup."VAT Calculation Type"::"Sales Tax", 0);
        GLAccount.Get(LibraryERM.CreateGLAccountWithSalesSetup());
        GLAccount."VAT Prod. Posting Group" := VATPostingSetup."VAT Prod. Posting Group";
        GLAccount."Tax Group Code" := TaxDetail."Tax Group Code";
        GLAccount.Modify();
        LibraryService.CreateServiceHeader(ServiceHeader, DocumentType, CreateCustomer());
        ServiceHeader."VAT Bus. Posting Group" := VATPostingSetup."VAT Bus. Posting Group";
        ServiceHeader."Tax Area Code" := TaxArea.Code;
        ServiceHeader."Tax Liable" := true;
        ServiceHeader."Prices Including VAT" := false;
        ServiceHeader."VAT Base Discount %" := 0;
        ServiceHeader.Modify();
        for LineIndex := 1 to 2 do begin
            LibraryService.CreateServiceLineWithQuantity(ServiceLine, ServiceHeader, ServiceLine.Type::"G/L Account", GLAccount."No.", 10);
            ServiceLine.Validate("Unit Price", 20);
            ServiceLine.Modify(true);
        end;
    end;

    local procedure SetServiceDocumentTaxCurrency(var ServiceHeader: Record "Service Header"; var ServiceLine: Record "Service Line"; var Currency: Record Currency)
    begin
        LibraryERM.CreateCurrency(Currency);
        Currency."Amount Rounding Precision" := 0.01;
        Currency."Unit-Amount Rounding Precision" := 0.00001;
        Currency."Invoice Rounding Precision" := 1;
        Currency."Invoice Rounding Type" := Currency."Invoice Rounding Type"::Nearest;
        Currency.Modify();
        LibraryERM.CreateExchangeRate(Currency.Code, WorkDate(), 2, 2);
        ServiceHeader."Currency Code" := Currency.Code;
        ServiceHeader."Currency Factor" := 2;
        ServiceHeader.Modify();
        Clear(ServiceLine);
        ServiceLine.SetRange("Document Type", ServiceHeader."Document Type");
        ServiceLine.SetRange("Document No.", ServiceHeader."No.");
        if ServiceLine.FindSet() then
            repeat
                ServiceLine."Currency Code" := Currency.Code;
                ServiceLine.Modify();
            until ServiceLine.Next() = 0;
    end;

    local procedure CreateServiceTaxRoundingAccount(ServiceHeader: Record "Service Header"; VATPostingSetup: Record "VAT Posting Setup"): Code[20]
    var
        GLSetup: Record "General Ledger Setup";
        SalesSetup: Record "Sales & Receivables Setup";
        GLAccount: Record "G/L Account";
        CustomerPostingGroup: Record "Customer Posting Group";
    begin
        GLSetup.Get();
        GLSetup."Inv. Rounding Precision (LCY)" := 1;
        GLSetup."Inv. Rounding Type (LCY)" := GLSetup."Inv. Rounding Type (LCY)"::Nearest;
        GLSetup."Unit-Amount Rounding Precision" := 0.00001;
        GLSetup.Modify();
        SalesSetup.Get();
        SalesSetup."Invoice Rounding" := true;
        SalesSetup.Modify();
        GLAccount.Get(LibraryERM.CreateGLAccountWithSalesSetup());
        GLAccount."VAT Prod. Posting Group" := VATPostingSetup."VAT Prod. Posting Group";
        GLAccount.Modify();
        CustomerPostingGroup.Get(ServiceHeader."Customer Posting Group");
        CustomerPostingGroup."Invoice Rounding Account" := GLAccount."No.";
        CustomerPostingGroup.Modify();
        exit(GLAccount."No.");
    end;

    local procedure VerifyServiceTaxRounding(DocumentType: Enum "Service Document Type"; UnitPrice: Decimal; ExpectedTax: Decimal; ExpectedTotal: Decimal)
    var
        ServiceHeader: Record "Service Header";
        ServiceLine: Record "Service Line";
        VATPostingSetup: Record "VAT Posting Setup";
        TotalServiceLine: Record "Service Line";
        TotalServiceLineLCY: Record "Service Line";
        ServAmountsMgt: Codeunit "Serv-Amounts Mgt.";
        TaxAccountNo: Code[20];
        SourceNo: Code[20];
        VATAmount: Decimal;
        VATAmountText: Text[30];
        ProfitLCY: Decimal;
        ProfitPct: Decimal;
        TotalAdjustedCostLCY: Decimal;
    begin
        CreatePostingTaxServiceDocument(ServiceHeader, ServiceLine, TaxAccountNo, DocumentType);
        VATPostingSetup.Get(ServiceHeader."VAT Bus. Posting Group", ServiceLine."VAT Prod. Posting Group");
        CreateServiceTaxRoundingAccount(ServiceHeader, VATPostingSetup);
        Clear(ServiceLine);
        ServiceLine.SetRange("Document Type", ServiceHeader."Document Type");
        ServiceLine.SetRange("Document No.", ServiceHeader."No.");
        ServiceLine.FindSet();
        repeat
            ServiceLine.Validate("Unit Price", UnitPrice);
            ServiceLine.Modify(true);
        until ServiceLine.Next() = 0;
        ServAmountsMgt.SumServiceLines(
            ServiceHeader, 0, TotalServiceLine, TotalServiceLineLCY, VATAmount, VATAmountText, ProfitLCY, ProfitPct, TotalAdjustedCostLCY);
        TotalServiceLine.TestField("Amount Including VAT", ExpectedTotal);
        Assert.AreEqual(ExpectedTax, VATAmount, 'Invoice rounding must not change the shared sales tax.');
        SourceNo := ServiceHeader."No.";

        LibraryService.PostServiceOrder(ServiceHeader, true, false, true);

        VerifyPostedServiceDocumentTax(
            SourceNo, TaxAccountNo, ExpectedTotal - ExpectedTax, ExpectedTax, ExpectedTax, DocumentType = DocumentType::"Credit Memo");
    end;

    local procedure VerifyPostedServiceDocumentTax(
        SourceNo: Code[20]; TaxAccountNo: Code[20]; NetAmount: Decimal; TaxAmount: Decimal; TaxAmountLCY: Decimal; IsCreditDocument: Boolean) PostedDocumentNo: Code[20]
    var
        ServiceInvoiceHeader: Record "Service Invoice Header";
        ServiceCrMemoHeader: Record "Service Cr.Memo Header";
        TaxSign: Integer;
    begin
        TaxSign := -1;
        if IsCreditDocument then begin
            ServiceCrMemoHeader.SetRange("Pre-Assigned No.", SourceNo);
            ServiceCrMemoHeader.FindFirst();
            ServiceCrMemoHeader.CalcFields(Amount, "Amount Including VAT");
            ServiceCrMemoHeader.TestField(Amount, NetAmount);
            ServiceCrMemoHeader.TestField("Amount Including VAT", NetAmount + TaxAmount);
            PostedDocumentNo := ServiceCrMemoHeader."No.";
            TaxSign := 1;
        end else begin
            ServiceInvoiceHeader.SetRange("Pre-Assigned No.", SourceNo);
            if not ServiceInvoiceHeader.FindFirst() then begin
                ServiceInvoiceHeader.SetRange("Pre-Assigned No.");
                ServiceInvoiceHeader.SetRange("Order No.", SourceNo);
                ServiceInvoiceHeader.FindFirst();
            end;
            ServiceInvoiceHeader.CalcFields(Amount, "Amount Including VAT");
            ServiceInvoiceHeader.TestField(Amount, NetAmount);
            ServiceInvoiceHeader.TestField("Amount Including VAT", NetAmount + TaxAmount);
            PostedDocumentNo := ServiceInvoiceHeader."No.";
        end;
        VerifyServiceTaxEntries(PostedDocumentNo, TaxAccountNo, TaxSign * TaxAmountLCY, TaxSign * TaxAmountLCY);
        VerifyServiceTaxCustomerEntry(PostedDocumentNo, -TaxSign * (NetAmount + TaxAmount));
    end;

    local procedure VerifyServiceTaxEntries(DocumentNo: Code[20]; TaxAccountNo: Code[20]; ExpectedTaxAmountLCY: Decimal; ExpectedVATAmountLCY: Decimal)
    var
        GLEntry: Record "G/L Entry";
        VATEntry: Record "VAT Entry";
    begin
        GLEntry.SetRange("Document No.", DocumentNo);
        GLEntry.CalcSums(Amount);
        GLEntry.TestField(Amount, 0);
        GLEntry.SetRange("G/L Account No.", TaxAccountNo);
        GLEntry.CalcSums(Amount);
        GLEntry.TestField(Amount, ExpectedTaxAmountLCY);
        VATEntry.SetRange("Document No.", DocumentNo);
        VATEntry.CalcSums(Amount);
        VATEntry.TestField(Amount, ExpectedVATAmountLCY);
    end;

    local procedure VerifyServiceTaxCustomerEntry(DocumentNo: Code[20]; ExpectedAmount: Decimal)
    var
        CustLedgerEntry: Record "Cust. Ledger Entry";
    begin
        CustLedgerEntry.SetRange("Document No.", DocumentNo);
        CustLedgerEntry.FindFirst();
        CustLedgerEntry.CalcFields("Original Amount");
        CustLedgerEntry.TestField("Original Amount", ExpectedAmount);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ServiceDocumentReleaseUsesCAThresholdsAndStoredDifferences()
    var
        TaxArea: Record "Tax Area";
        SecondTaxArea: Record "Tax Area";
        TaxDetail: Record "Tax Detail";
        TaxAmountDifference: Record "Sales Tax Amount Difference";
        ServiceHeader: Record "Service Header";
        TempServiceLine: Record "Service Line" temporary;
        ReleaseServiceDocument: Codeunit "Release Service Document";
        OriginalView: Text;
    begin
        // [SCENARIO] Service release combines CA bases and stored differences without taxing exempt lines.
        if not TaxArea.IsDocumentTaxModeConfigurable() then
            exit;
        Initialize();
        CreateServiceDocumentTaxSetup(TaxArea, TaxDetail, TaxArea."Sales Tax Calculation Mode"::"CA Document");
        CreateServiceTaxArea(SecondTaxArea);
        SecondTaxArea.Validate("Sales Tax Calculation Mode", TaxArea."Sales Tax Calculation Mode");
        SecondTaxArea.Modify();
        CreateServiceTaxAreaLine(SecondTaxArea.Code, TaxDetail."Tax Jurisdiction Code", 1);
        PreparePolicyServiceHeader(ServiceHeader, TaxArea.Code);
        CreatePolicyServiceLine(TempServiceLine, ServiceHeader, TaxDetail."Tax Group Code", 10000);
        CreatePolicyServiceLine(TempServiceLine, ServiceHeader, TaxDetail."Tax Group Code", 20000);
        TempServiceLine."Tax Area Code" := SecondTaxArea.Code;
        TempServiceLine.Modify();
        CreatePolicyServiceLine(TempServiceLine, ServiceHeader, TaxDetail."Tax Group Code", 30000);
        TempServiceLine."Tax Liable" := false;
        TempServiceLine.Modify();
        CreatePolicyServiceLine(TempServiceLine, ServiceHeader, TaxDetail."Tax Group Code", 40000);
        TempServiceLine."Tax Liable" := false;
        TempServiceLine.Quantity := 0;
        TempServiceLine."Line Amount" := 10;
        TempServiceLine."Outstanding Amount" := 99;
        TempServiceLine."Shipped Not Invoiced" := 99;
        TempServiceLine.Modify();
        TaxAmountDifference."Document Product Area" := Enum::"Sales Tax Document Area"::Service;
        TaxAmountDifference."Document Type" := TaxAmountDifference."Document Type"::Invoice;
        TaxAmountDifference."Document No." := ServiceHeader."No.";
        TaxAmountDifference."Tax Jurisdiction Code" := TaxDetail."Tax Jurisdiction Code";
        TaxAmountDifference."Tax Group Code" := TaxDetail."Tax Group Code";
        TaxAmountDifference."Tax Difference" := 0.02;
        TaxAmountDifference.Insert();
        TempServiceLine.SetRange(Type, TempServiceLine.Type::Item);
        OriginalView := TempServiceLine.GetView();

        ReleaseServiceDocument.CalcAndUpdateVATOnLines(ServiceHeader, TempServiceLine);

        Assert.AreEqual(OriginalView, TempServiceLine.GetView(), 'Calculation must preserve the caller view.');
        TempServiceLine.Get(ServiceHeader."Document Type", ServiceHeader."No.", 10000);
        TempServiceLine.TestField("Amount Including VAT", 115.01);
        TempServiceLine.TestField("Outstanding Amount", 57.51);
        TempServiceLine.TestField("Shipped Not Invoiced", 57.51);
        TempServiceLine.Get(ServiceHeader."Document Type", ServiceHeader."No.", 20000);
        TempServiceLine.TestField("Amount Including VAT", 115.01);
        TempServiceLine.Get(ServiceHeader."Document Type", ServiceHeader."No.", 30000);
        TempServiceLine.TestField("Amount Including VAT", 100);
        TempServiceLine.TestField("VAT %", 0);
        TempServiceLine.TestField("Outstanding Amount", 50);
        TempServiceLine.Get(ServiceHeader."Document Type", ServiceHeader."No.", 40000);
        TempServiceLine.TestField("Outstanding Amount", 0);
        TempServiceLine.TestField("Shipped Not Invoiced", 0);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ServiceDocumentUSCalculationSeparatesAreasInFCY()
    var
        TaxArea: Record "Tax Area";
        SecondTaxArea: Record "Tax Area";
        TaxDetail: Record "Tax Detail";
        Currency: Record Currency;
        ServiceHeader: Record "Service Header";
        TempServiceLine: Record "Service Line" temporary;
    begin
        // [SCENARIO] The Service Line API uses US area thresholds and allocated FCY tax for remaining balances.
        if not TaxArea.IsDocumentTaxModeConfigurable() then
            exit;
        Initialize();
        CreateServiceDocumentTaxSetup(TaxArea, TaxDetail, TaxArea."Sales Tax Calculation Mode"::"US Document");
        CreateServiceTaxArea(SecondTaxArea);
        SecondTaxArea.Validate("Sales Tax Calculation Mode", TaxArea."Sales Tax Calculation Mode");
        SecondTaxArea.Modify();
        CreateServiceTaxAreaLine(SecondTaxArea.Code, TaxDetail."Tax Jurisdiction Code", 1);
        LibraryERM.CreateCurrency(Currency);
        Currency."Amount Rounding Precision" := 0.01;
        Currency.Modify();
        LibraryERM.CreateExchangeRate(Currency.Code, WorkDate(), 2, 2);
        PreparePolicyServiceHeader(ServiceHeader, TaxArea.Code);
        ServiceHeader."Currency Code" := Currency.Code;
        ServiceHeader."Currency Factor" := 2;
        CreatePolicyServiceLine(TempServiceLine, ServiceHeader, TaxDetail."Tax Group Code", 10000);
        TempServiceLine."Line Amount" := 210;
        TempServiceLine.Modify();
        CreatePolicyServiceLine(TempServiceLine, ServiceHeader, TaxDetail."Tax Group Code", 20000);
        TempServiceLine."Tax Area Code" := SecondTaxArea.Code;
        TempServiceLine."Line Amount" := 210;
        TempServiceLine.Modify();

        TempServiceLine.CalcServSalesTaxLines(ServiceHeader, TempServiceLine);

        TempServiceLine.Get(ServiceHeader."Document Type", ServiceHeader."No.", 10000);
        TempServiceLine.TestField(Amount, 200);
        TempServiceLine.TestField("Amount Including VAT", 220);
        TempServiceLine.TestField("Outstanding Amount", 110);
        TempServiceLine.TestField("Outstanding Amount (LCY)", 55);
        TempServiceLine.TestField("Shipped Not Invoiced", 110);
        TempServiceLine.TestField("Shipped Not Invoiced (LCY)", 55);
        TempServiceLine.Get(ServiceHeader."Document Type", ServiceHeader."No.", 20000);
        TempServiceLine.TestField("Amount Including VAT", 220);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ServiceDocumentPreservesLegacyAndRejectsMixedModes()
    var
        TaxArea: Record "Tax Area";
        SecondTaxArea: Record "Tax Area";
        TaxDetail: Record "Tax Detail";
        ServiceHeader: Record "Service Header";
        TempServiceLine: Record "Service Line" temporary;
        TempSalesTaxAmountLine: Record "Sales Tax Amount Line" temporary;
        ServTaxDocumentIntegration: Codeunit "Serv. Tax Document Integration";
    begin
        // [SCENARIO] Legacy is a no-op, and mixed modes are rejected before changing any source lines.
        if not TaxArea.IsDocumentTaxModeConfigurable() then
            exit;
        Initialize();
        CreateServiceDocumentTaxSetup(TaxArea, TaxDetail, TaxArea."Sales Tax Calculation Mode"::Legacy);
        PreparePolicyServiceHeader(ServiceHeader, TaxArea.Code);
        CreatePolicyServiceLine(TempServiceLine, ServiceHeader, TaxDetail."Tax Group Code", 10000);
        TempServiceLine."Amount Including VAT" := 123;
        TempServiceLine.Modify();
        TempSalesTaxAmountLine."Tax Amount" := 23;
        TempSalesTaxAmountLine.Insert();

        Assert.IsFalse(
            ServTaxDocumentIntegration.CalculateServiceDocumentTax(ServiceHeader, TempServiceLine, TempSalesTaxAmountLine),
            'Legacy must retain the existing service calculation.');
        TempSalesTaxAmountLine.FindFirst();
        TempSalesTaxAmountLine.TestField("Tax Amount", 23);
        TempServiceLine.Get(ServiceHeader."Document Type", ServiceHeader."No.", 10000);
        TempServiceLine.TestField("Amount Including VAT", 123);

        TaxArea.Validate("Sales Tax Calculation Mode", TaxArea."Sales Tax Calculation Mode"::"US Document");
        TaxArea.Modify();
        CreateServiceTaxArea(SecondTaxArea);
        CreatePolicyServiceLine(TempServiceLine, ServiceHeader, TaxDetail."Tax Group Code", 20000);
        TempServiceLine."Tax Area Code" := SecondTaxArea.Code;
        TempServiceLine.Modify();

        asserterror ServTaxDocumentIntegration.CalculateServiceDocumentTax(ServiceHeader, TempServiceLine, TempSalesTaxAmountLine);
        Assert.ExpectedError('must use the same document sales tax calculation mode');
        TempServiceLine.Get(ServiceHeader."Document Type", ServiceHeader."No.", 10000);
        TempServiceLine.TestField("Amount Including VAT", 123);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ServiceDocumentPreviewIncludesNewLineWithoutWritingSource()
    var
        TaxArea: Record "Tax Area";
        TaxDetail: Record "Tax Detail";
        ServiceHeader: Record "Service Header";
        TempServiceLine: Record "Service Line" temporary;
        TempPreviewServiceLine: Record "Service Line" temporary;
        TempSalesTaxAmountLine: Record "Sales Tax Amount Line" temporary;
        ServTaxDocumentIntegration: Codeunit "Serv. Tax Document Integration";
        OriginalView: Text;
    begin
        // [SCENARIO] A pending service line shares document thresholds without changing stored taxable or exempt lines.
        if not TaxArea.IsDocumentTaxModeConfigurable() then
            exit;
        Initialize();
        CreateServiceDocumentTaxSetup(TaxArea, TaxDetail, TaxArea."Sales Tax Calculation Mode"::"CA Document");
        PreparePolicyServiceHeader(ServiceHeader, TaxArea.Code);
        CreatePolicyServiceLine(TempServiceLine, ServiceHeader, TaxDetail."Tax Group Code", 10000);
        CreatePolicyServiceLine(TempServiceLine, ServiceHeader, TaxDetail."Tax Group Code", 20000);
        TempServiceLine."Tax Liable" := false;
        TempServiceLine.Modify();
        TempServiceLine.Get(ServiceHeader."Document Type", ServiceHeader."No.", 10000);
        TempServiceLine."Line No." := 30000;
        TempServiceLine.SetRange("Line No.", 30000);
        OriginalView := TempServiceLine.GetView();

        Assert.IsTrue(
            ServTaxDocumentIntegration.PreviewServiceDocumentTax(
                ServiceHeader, TempServiceLine, true, TempPreviewServiceLine, TempSalesTaxAmountLine),
            'Document tax policy must enable the service preview.');

        Assert.AreEqual(OriginalView, TempServiceLine.GetView(), 'Preview must preserve the caller view.');
        TempServiceLine.TestField("Amount Including VAT", 115);
        TempServiceLine.TestField("Outstanding Amount", 57.5);
        TempServiceLine.TestField("Shipped Not Invoiced", 57.5);
        Assert.IsTrue(TempServiceLine.IsEmpty(), 'The pending service line must not be inserted.');
        Assert.RecordCount(TempPreviewServiceLine, 3);
        TempPreviewServiceLine.Get(ServiceHeader."Document Type", ServiceHeader."No.", 10000);
        TempPreviewServiceLine.TestField("Amount Including VAT", 115);
        TempPreviewServiceLine.Get(ServiceHeader."Document Type", ServiceHeader."No.", 20000);
        TempPreviewServiceLine.TestField("Amount Including VAT", 100);
        TempPreviewServiceLine.TestField("VAT %", 0);
        TempServiceLine.Reset();
        Assert.RecordCount(TempServiceLine, 2);
        TempServiceLine.Get(ServiceHeader."Document Type", ServiceHeader."No.", 10000);
        TempServiceLine.TestField("Amount Including VAT", 0);
        ServiceHeader.TestField(Amount, 0);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ServiceInvoicePageSaveUsesDocumentTaxWithoutWritingSiblingLines()
    var
        TaxArea: Record "Tax Area";
        ServiceHeader: Record "Service Header";
        ServiceLine: Record "Service Line";
        ServiceInvoiceSubform: TestPage "Service Invoice Subform";
    begin
        // [SCENARIO] Saving an invoice line uses document thresholds but does not save calculated sibling lines.
        if not TaxArea.IsDocumentTaxModeConfigurable() then
            exit;
        Initialize();
        CreateServiceTaxPageDocument(ServiceHeader, ServiceLine, ServiceHeader."Document Type"::Invoice);

        ServiceInvoiceSubform.OpenEdit();
        ServiceInvoiceSubform.Filter.SetFilter("Document No.", ServiceHeader."No.");
        ServiceInvoiceSubform.GoToRecord(ServiceLine);
        ServiceInvoiceSubform.Description.SetValue('Document tax UI edit');
        ServiceInvoiceSubform.Close();

        ServiceLine.Get(ServiceHeader."Document Type", ServiceHeader."No.", 10000);
        ServiceLine.TestField("Amount Including VAT", 115);
        ServiceLine.TestField("Outstanding Amount", 57.5);
        ServiceLine.Get(ServiceHeader."Document Type", ServiceHeader."No.", 20000);
        ServiceLine.TestField("Amount Including VAT", 0);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ServiceCreditMemoPageSaveUsesDocumentTaxWithoutWritingSiblingLines()
    var
        TaxArea: Record "Tax Area";
        ServiceHeader: Record "Service Header";
        ServiceLine: Record "Service Line";
        ServiceCreditMemoSubform: TestPage "Service Credit Memo Subform";
    begin
        // [SCENARIO] The credit memo page applies the same gated document preview before saving the edited line.
        if not TaxArea.IsDocumentTaxModeConfigurable() then
            exit;
        Initialize();
        CreateServiceTaxPageDocument(ServiceHeader, ServiceLine, ServiceHeader."Document Type"::"Credit Memo");

        ServiceCreditMemoSubform.OpenEdit();
        ServiceCreditMemoSubform.Filter.SetFilter("Document No.", ServiceHeader."No.");
        ServiceCreditMemoSubform.GoToRecord(ServiceLine);
        ServiceCreditMemoSubform.Description.SetValue('Document tax UI edit');
        ServiceCreditMemoSubform.Close();

        ServiceLine.Get(ServiceHeader."Document Type", ServiceHeader."No.", 10000);
        ServiceLine.TestField("Amount Including VAT", 115);
        ServiceLine.TestField("Outstanding Amount", 57.5);
        ServiceLine.Get(ServiceHeader."Document Type", ServiceHeader."No.", 20000);
        ServiceLine.TestField("Amount Including VAT", 0);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ServicePageTaxPreviewDefersIncompleteLinesAndPreservesLegacy()
    var
        TaxArea: Record "Tax Area";
        TaxDetail: Record "Tax Detail";
        ServiceHeader: Record "Service Header";
        TempServiceLine: Record "Service Line" temporary;
        ServTaxDocumentIntegration: Codeunit "Serv. Tax Document Integration";
    begin
        // [SCENARIO] Incomplete UI rows and Legacy documents are not subjected to document-tax setup validation.
        if not TaxArea.IsDocumentTaxModeConfigurable() then
            exit;
        Initialize();
        CreateServiceDocumentTaxSetup(TaxArea, TaxDetail, TaxArea."Sales Tax Calculation Mode"::"US Document");
        PreparePolicyServiceHeader(ServiceHeader, TaxArea.Code);
        ServiceHeader."Prices Including VAT" := true;
        ServiceHeader.Insert();
        CreatePolicyServiceLine(TempServiceLine, ServiceHeader, TaxDetail."Tax Group Code", 10000);
        TempServiceLine."Amount Including VAT" := 123;

        Assert.IsFalse(
            ServTaxDocumentIntegration.PreviewServiceDocumentTax(TempServiceLine),
            'An unfinished line must not require document-tax setup yet.');
        TempServiceLine."No." := 'TEST';
        TempServiceLine.Type := TempServiceLine.Type::" ";
        Assert.IsFalse(
            ServTaxDocumentIntegration.PreviewServiceDocumentTax(TempServiceLine),
            'Comment lines must not trigger document tax calculation.');
        TempServiceLine.Type := TempServiceLine.Type::Item;
        TaxArea.Validate("Sales Tax Calculation Mode", TaxArea."Sales Tax Calculation Mode"::Legacy);
        TaxArea.Modify();
        Assert.IsFalse(
            ServTaxDocumentIntegration.PreviewServiceDocumentTax(TempServiceLine),
            'Legacy must retain the existing line amounts and validation behavior.');
        TempServiceLine.TestField("Amount Including VAT", 123);
    end;

    local procedure CreateServiceTaxPageDocument(var ServiceHeader: Record "Service Header"; var ServiceLine: Record "Service Line"; DocumentType: Enum "Service Document Type")
    var
        TaxArea: Record "Tax Area";
        TaxDetail: Record "Tax Detail";
        TempServiceLine: Record "Service Line" temporary;
        ServiceItemNo: Code[20];
    begin
        CreateServiceDocumentTaxSetup(TaxArea, TaxDetail, TaxArea."Sales Tax Calculation Mode"::"CA Document");
        LibraryService.CreateServiceHeader(ServiceHeader, DocumentType, CreateCustomer());
        ServiceHeader."Tax Area Code" := TaxArea.Code;
        ServiceHeader."Tax Liable" := true;
        ServiceHeader."Prices Including VAT" := false;
        ServiceHeader."VAT Base Discount %" := 0;
        ServiceHeader."Currency Code" := '';
        ServiceHeader."Currency Factor" := 0;
        ServiceHeader."Posting Date" := WorkDate();
        ServiceHeader.Modify();
        ServiceItemNo := LibraryInventory.CreateItemNo();
        CreatePolicyServiceLine(TempServiceLine, ServiceHeader, TaxDetail."Tax Group Code", 10000);
        TempServiceLine."No." := ServiceItemNo;
        ServiceLine := TempServiceLine;
        ServiceLine.Insert();
        CreatePolicyServiceLine(TempServiceLine, ServiceHeader, TaxDetail."Tax Group Code", 20000);
        TempServiceLine."No." := ServiceItemNo;
        ServiceLine := TempServiceLine;
        ServiceLine.Insert();
        ServiceLine.Get(ServiceHeader."Document Type", ServiceHeader."No.", 10000);
    end;

    local procedure CreateServiceDocumentTaxSetup(var TaxArea: Record "Tax Area"; var TaxDetail: Record "Tax Detail"; CalculationMode: Enum "Sales Tax Calculation Mode")
    var
        TaxJurisdiction: Record "Tax Jurisdiction";
        TaxGroup: Record "Tax Group";
    begin
        CreateServiceTaxSetup(TaxArea, TaxJurisdiction, TaxGroup);
        TaxArea.Validate("Sales Tax Calculation Mode", CalculationMode);
        TaxArea.Modify();
        TaxDetail.Init();
        TaxDetail."Tax Jurisdiction Code" := TaxJurisdiction.Code;
        TaxDetail."Tax Group Code" := TaxGroup.Code;
        TaxDetail."Effective Date" := WorkDate();
        TaxDetail."Maximum Amount/Qty." := 100;
        TaxDetail."Tax Below Maximum" := 10;
        TaxDetail."Tax Above Maximum" := 20;
        TaxDetail.Insert();
    end;

    local procedure PreparePolicyServiceHeader(var ServiceHeader: Record "Service Header"; TaxAreaCode: Code[20])
    begin
        ServiceHeader."Document Type" := ServiceHeader."Document Type"::Invoice;
        ServiceHeader."No." := LibraryUtility.GenerateRandomCode(ServiceHeader.FieldNo("No."), Database::"Service Header");
        ServiceHeader."Tax Area Code" := TaxAreaCode;
        ServiceHeader."Tax Liable" := true;
        ServiceHeader."Posting Date" := WorkDate();
    end;

    local procedure CreatePolicyServiceLine(var TempServiceLine: Record "Service Line" temporary; ServiceHeader: Record "Service Header"; TaxGroupCode: Code[20]; LineNo: Integer)
    begin
        CreateTemporaryServiceTaxLine(TempServiceLine, ServiceHeader, ServiceHeader."Tax Area Code", TaxGroupCode, LineNo, 110, 10, 2);
        TempServiceLine.Type := TempServiceLine.Type::Item;
        TempServiceLine."VAT Calculation Type" := TempServiceLine."VAT Calculation Type"::"Sales Tax";
        TempServiceLine."Currency Code" := ServiceHeader."Currency Code";
        TempServiceLine."Outstanding Quantity" := 1;
        TempServiceLine."Qty. Shipped Not Invoiced" := 1;
        TempServiceLine.Modify();
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ServiceTaxAccumulatesByCountryWithDiscountsAndFCY()
    var
        TaxArea: Record "Tax Area";
        SecondTaxArea: Record "Tax Area";
        TaxJurisdiction: Record "Tax Jurisdiction";
        TaxGroup: Record "Tax Group";
        ServiceLine: Record "Service Line";
        TempSalesTaxAmountLine: Record "Sales Tax Amount Line" temporary;
        ServTaxDocumentIntegration: Codeunit "Serv. Tax Document Integration";
    begin
        // [SCENARIO] CA combines a shared jurisdiction across areas; US separates areas, retaining discounted FCY bases.
        Initialize();
        CreateServiceTaxSetup(TaxArea, TaxJurisdiction, TaxGroup);
        CreateServiceTaxArea(SecondTaxArea);
        CreateServiceTaxAreaLine(SecondTaxArea.Code, TaxJurisdiction.Code, 1);
        ServiceLine."Tax Area Code" := TaxArea.Code;
        ServiceLine."Tax Group Code" := TaxGroup.Code;
        ServiceLine."Line Amount" := 100;
        ServiceLine."Inv. Discount Amount" := 10;
        ServiceLine."Quantity (Base)" := 2;
        ServiceLine."Tax Liable" := true;

        ServTaxDocumentIntegration.AccumulateServiceLine(
            TempSalesTaxAmountLine, ServiceLine, Enum::"Sales Tax Country"::CA, 2);
        ServiceLine."Tax Area Code" := SecondTaxArea.Code;
        ServiceLine."Line Amount" := 200;
        ServiceLine."Inv. Discount Amount" := 20;
        ServiceLine."Quantity (Base)" := 4;
        ServTaxDocumentIntegration.AccumulateServiceLine(
            TempSalesTaxAmountLine, ServiceLine, Enum::"Sales Tax Country"::CA, 2);

        TempSalesTaxAmountLine.Reset();
        Assert.RecordCount(TempSalesTaxAmountLine, 1);
        TempSalesTaxAmountLine.FindFirst();
        TempSalesTaxAmountLine.TestField("Tax Area Code for Key", '');
        TempSalesTaxAmountLine.TestField("Line Amount", 150);
        TempSalesTaxAmountLine.TestField("Tax Base Amount FCY", 270);
        TempSalesTaxAmountLine.TestField("Tax Base Amount", 135);
        TempSalesTaxAmountLine.TestField("Invoice Discount Amount", 30);
        TempSalesTaxAmountLine.TestField(Quantity, 6);

        TempSalesTaxAmountLine.DeleteAll();
        ServTaxDocumentIntegration.AccumulateServiceLine(
            TempSalesTaxAmountLine, ServiceLine, Enum::"Sales Tax Country"::US, 2);
        ServiceLine."Tax Area Code" := TaxArea.Code;
        ServTaxDocumentIntegration.AccumulateServiceLine(
            TempSalesTaxAmountLine, ServiceLine, Enum::"Sales Tax Country"::US, 2);
        TempSalesTaxAmountLine.Reset();
        Assert.RecordCount(TempSalesTaxAmountLine, 2);
        TempSalesTaxAmountLine.FindSet();
        repeat
            TempSalesTaxAmountLine.TestField("Is Report-to Jurisdiction", true);
        until TempSalesTaxAmountLine.Next() = 0;
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ServiceTaxAllocatesCAJurisdictionsAcrossAreas()
    var
        TaxArea: Record "Tax Area";
        SecondTaxArea: Record "Tax Area";
        TaxJurisdiction: Record "Tax Jurisdiction";
        SecondTaxJurisdiction: Record "Tax Jurisdiction";
        TaxGroup: Record "Tax Group";
        ServiceHeader: Record "Service Header";
        TempServiceLine: Record "Service Line" temporary;
        TempSalesTaxAmountLine: Record "Sales Tax Amount Line" temporary;
        ServTaxDocumentIntegration: Codeunit "Serv. Tax Document Integration";
        TotalTaxAmountRounding: Decimal;
    begin
        // [SCENARIO] CA allocation includes a shared jurisdiction on both areas and a second jurisdiction on its area only.
        Initialize();
        CreateServiceTaxSetup(TaxArea, TaxJurisdiction, TaxGroup);
        CreateServiceTaxArea(SecondTaxArea);
        CreateServiceTaxAreaLine(SecondTaxArea.Code, TaxJurisdiction.Code, 1);
        CreateServiceTaxJurisdiction(SecondTaxJurisdiction);
        CreateServiceTaxAreaLine(SecondTaxArea.Code, SecondTaxJurisdiction.Code, 2);
        ServiceHeader."Document Type" := ServiceHeader."Document Type"::Invoice;
        ServiceHeader."No." := 'SHARED-TAX';
        ServiceHeader."Tax Area Code" := TaxArea.Code;
        CreateTemporaryServiceTaxLine(TempServiceLine, ServiceHeader, TaxArea.Code, TaxGroup.Code, 10000, 110, 10, 1);
        CreateTemporaryServiceTaxLine(TempServiceLine, ServiceHeader, SecondTaxArea.Code, TaxGroup.Code, 20000, 110, 10, 1);
        InsertServiceTaxAmountLine(TempSalesTaxAmountLine, TaxArea.Code, TaxJurisdiction.Code, TaxGroup.Code, 200, 10);
        InsertServiceTaxAmountLine(TempSalesTaxAmountLine, SecondTaxArea.Code, SecondTaxJurisdiction.Code, TaxGroup.Code, 100, 5);
        TotalTaxAmountRounding := 0;

        ServTaxDocumentIntegration.AllocateServiceLines(
            TempSalesTaxAmountLine, TempServiceLine, ServiceHeader, Enum::"Sales Tax Country"::CA, true, 1, 0.01, TotalTaxAmountRounding);

        TempServiceLine.Get(ServiceHeader."Document Type", ServiceHeader."No.", 10000);
        TempServiceLine.TestField(Amount, 100);
        TempServiceLine.TestField("VAT Base Amount", 100);
        TempServiceLine.TestField("Amount Including VAT", 110);
        TempServiceLine.TestField("VAT %", 10);
        TempServiceLine.Get(ServiceHeader."Document Type", ServiceHeader."No.", 20000);
        TempServiceLine.TestField(Amount, 100);
        TempServiceLine.TestField("Amount Including VAT", 115);
        TempServiceLine.TestField("VAT %", 15);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ServiceTaxAllocatesSignedExciseWithFCYRemainders()
    var
        TaxArea: Record "Tax Area";
        TaxJurisdiction: Record "Tax Jurisdiction";
        TaxGroup: Record "Tax Group";
        ServiceHeader: Record "Service Header";
        TempServiceLine: Record "Service Line" temporary;
        TempSalesTaxAmountLine: Record "Sales Tax Amount Line" temporary;
        ServTaxDocumentIntegration: Codeunit "Serv. Tax Document Integration";
        TotalTaxAmountRounding: Decimal;
    begin
        // [SCENARIO] Credit excise tax converts to FCY and carries fractional allocation remainders between quantities.
        Initialize();
        CreateServiceTaxSetup(TaxArea, TaxJurisdiction, TaxGroup);
        ServiceHeader."Document Type" := ServiceHeader."Document Type"::"Credit Memo";
        ServiceHeader."No." := 'SHARED-TAX';
        ServiceHeader."Tax Area Code" := TaxArea.Code;
        CreateTemporaryServiceTaxLine(TempServiceLine, ServiceHeader, TaxArea.Code, TaxGroup.Code, 10000, -100, 0, -1);
        CreateTemporaryServiceTaxLine(TempServiceLine, ServiceHeader, TaxArea.Code, TaxGroup.Code, 20000, -200, 0, -2);
        TempSalesTaxAmountLine."Tax Area Code for Key" := TaxArea.Code;
        TempSalesTaxAmountLine."Tax Area Code" := TaxArea.Code;
        TempSalesTaxAmountLine."Tax Jurisdiction Code" := TaxJurisdiction.Code;
        TempSalesTaxAmountLine."Tax Group Code" := TaxGroup.Code;
        TempSalesTaxAmountLine."Tax Type" := TempSalesTaxAmountLine."Tax Type"::"Excise Tax";
        TempSalesTaxAmountLine.Quantity := -3;
        TempSalesTaxAmountLine."Tax Amount" := -1.01;
        TempSalesTaxAmountLine.Insert();
        TotalTaxAmountRounding := 0;

        ServTaxDocumentIntegration.AllocateServiceLines(
            TempSalesTaxAmountLine, TempServiceLine, ServiceHeader, Enum::"Sales Tax Country"::US, false, 2, 0.01, TotalTaxAmountRounding);

        TempServiceLine.Get(ServiceHeader."Document Type", ServiceHeader."No.", 10000);
        TempServiceLine.TestField("Amount Including VAT", -100.67);
        TempServiceLine.Get(ServiceHeader."Document Type", ServiceHeader."No.", 20000);
        TempServiceLine.TestField("Amount Including VAT", -201.35);
        Assert.AreNearlyEqual(0, TotalTaxAmountRounding, 0.00001, 'Excise allocation must not lose the FCY rounding remainder.');
    end;

    local procedure CreateServiceTaxSetup(var TaxArea: Record "Tax Area"; var TaxJurisdiction: Record "Tax Jurisdiction"; var TaxGroup: Record "Tax Group")
    begin
        CreateServiceTaxArea(TaxArea);
        CreateServiceTaxJurisdiction(TaxJurisdiction);
        CreateServiceTaxAreaLine(TaxArea.Code, TaxJurisdiction.Code, 1);
        TaxGroup.Init();
        TaxGroup.Code := LibraryUtility.GenerateRandomCode(TaxGroup.FieldNo(Code), Database::"Tax Group");
        TaxGroup.Insert();
    end;

    local procedure CreateServiceTaxArea(var TaxArea: Record "Tax Area")
    begin
        TaxArea.Init();
        TaxArea.Code := LibraryUtility.GenerateRandomCode(TaxArea.FieldNo(Code), Database::"Tax Area");
        TaxArea.Insert();
    end;

    local procedure CreateServiceTaxJurisdiction(var TaxJurisdiction: Record "Tax Jurisdiction")
    begin
        TaxJurisdiction.Init();
        TaxJurisdiction.Code := LibraryUtility.GenerateRandomCode(TaxJurisdiction.FieldNo(Code), Database::"Tax Jurisdiction");
        TaxJurisdiction."Report-to Jurisdiction" := TaxJurisdiction.Code;
        TaxJurisdiction.Insert();
    end;

    local procedure CreateServiceTaxAreaLine(TaxAreaCode: Code[20]; TaxJurisdictionCode: Code[10]; CalculationOrder: Integer)
    var
        TaxAreaLine: Record "Tax Area Line";
    begin
        TaxAreaLine."Tax Area" := TaxAreaCode;
        TaxAreaLine."Tax Jurisdiction Code" := TaxJurisdictionCode;
        TaxAreaLine."Calculation Order" := CalculationOrder;
        TaxAreaLine.Insert();
    end;

    local procedure CreateTemporaryServiceTaxLine(var TempServiceLine: Record "Service Line" temporary; ServiceHeader: Record "Service Header"; TaxAreaCode: Code[20]; TaxGroupCode: Code[20]; LineNo: Integer; LineAmount: Decimal; InvoiceDiscountAmount: Decimal; Quantity: Decimal)
    begin
        TempServiceLine.Init();
        TempServiceLine."Document Type" := ServiceHeader."Document Type";
        TempServiceLine."Document No." := ServiceHeader."No.";
        TempServiceLine."Line No." := LineNo;
        TempServiceLine."Tax Area Code" := TaxAreaCode;
        TempServiceLine."Tax Group Code" := TaxGroupCode;
        TempServiceLine."Tax Liable" := true;
        TempServiceLine."Line Amount" := LineAmount;
        TempServiceLine."Inv. Discount Amount" := InvoiceDiscountAmount;
        TempServiceLine.Amount := LineAmount - InvoiceDiscountAmount;
        TempServiceLine.Quantity := Quantity;
        TempServiceLine."Quantity (Base)" := Quantity;
        TempServiceLine.Insert();
    end;

    local procedure InsertServiceTaxAmountLine(var TempSalesTaxAmountLine: Record "Sales Tax Amount Line" temporary; TaxAreaCode: Code[20]; TaxJurisdictionCode: Code[10]; TaxGroupCode: Code[20]; TaxBaseAmount: Decimal; TaxPercent: Decimal)
    begin
        TempSalesTaxAmountLine.Init();
        TempSalesTaxAmountLine."Tax Area Code" := TaxAreaCode;
        TempSalesTaxAmountLine."Tax Jurisdiction Code" := TaxJurisdictionCode;
        TempSalesTaxAmountLine."Tax Group Code" := TaxGroupCode;
        TempSalesTaxAmountLine."Tax Base Amount" := TaxBaseAmount;
        TempSalesTaxAmountLine."Tax Base Amount FCY" := TaxBaseAmount;
        TempSalesTaxAmountLine."Tax %" := TaxPercent;
        TempSalesTaxAmountLine."Tax Amount" := TaxBaseAmount * TaxPercent / 100;
        TempSalesTaxAmountLine.Insert();
    end;

    [Test]
    [HandlerFunctions('DocumentItemPageHandlerNM')]
    [Scope('OnPrem')]
    procedure InvoiceStatisticsItemNM()
    var
        ServiceLine: Record "Service Line";
        ServiceInvoice: TestPage "Service Invoice";
    begin
        // Test creation of Service Invoice with Item and verify Statistics Page.

        // 1. Setup: Update Stockout Warning on Sales & Receivables Setup, Find VAT Posting Setup.
        Initialize();

        // 2. Exercise: Create Customer, Item, Service Invoice with Item and open Statistics Page.
        CreateServiceInvoiceHeader(ServiceInvoice, CreateCustomer());
        DocumentNo2 := CopyStr(ServiceInvoice."No.".Value(), 1, MaxStrLen(DocumentNo2));
        DocumentType2 := ServiceLine."Document Type"::Invoice;  // Assign global variable for page handler.
        CreateServiceInvoiceLine(ServiceInvoice, ServiceLine.Type::Item, LibraryInventory.CreateItemNo());
        ServiceInvoice.ServiceStatistics.Invoke();

        // 3. Verify: Verify Statistics Page with details on Page handler.
    end;

    [Test]
    [HandlerFunctions('DocumentResourcePageHandlerNM')]
    [Scope('OnPrem')]
    procedure InvoiceStatisticsResourceNM()
    var
        ServiceLine: Record "Service Line";
        ServiceInvoice: TestPage "Service Invoice";
    begin
        // Test creation of Service Invoice with Resource and verify Statistics Page.

        // 1. Setup: Find VAT Posting Setup.
        Initialize();

        // 2. Exercise: Create Customer, Resource, Service Invoice with Resource and open Statistics Page.
        CreateServiceInvoiceHeader(ServiceInvoice, CreateCustomer());
        DocumentNo2 := CopyStr(ServiceInvoice."No.".Value(), 1, MaxStrLen(DocumentNo2));
        DocumentType2 := ServiceLine."Document Type"::Invoice;  // Assign global variable for page handler.
        CreateServiceInvoiceLine(ServiceInvoice, ServiceLine.Type::Resource, LibraryResource.CreateResourceNo());
        ServiceInvoice.ServiceStatistics.Invoke();

        // 3. Verify: Verify Statistics Page with details on Page handler.
    end;

    [Test]
    [HandlerFunctions('DocumentGLAccountPageHandlerNM')]
    [Scope('OnPrem')]
    procedure InvoiceStatisticsGLAccountNM()
    var
        ServiceLine: Record "Service Line";
        ServiceInvoice: TestPage "Service Invoice";
    begin
        // Test creation of Service Invoice with G/L Account and verify Statistics Page.

        // 1. Setup: Find VAT Posting Setup.
        Initialize();

        // 2. Exercise: Create Customer, G/L Account, Create Service Invoice with G/L Account and open Statistics Page.
        CreateServiceInvoiceHeader(ServiceInvoice, CreateCustomer());
        DocumentNo2 := CopyStr(ServiceInvoice."No.".Value(), 1, MaxStrLen(DocumentNo2));
        DocumentType2 := ServiceLine."Document Type"::Invoice;  // Assign global variable for page handler.
        CreateServiceInvoiceLine(ServiceInvoice, ServiceLine.Type::"G/L Account", LibraryERM.CreateGLAccountWithSalesSetup());
        ServiceInvoice.ServiceStatistics.Invoke();

        // 3. Verify: Verify Statistics Page with details on Page handler.
    end;

    [Test]
    [HandlerFunctions('DocumentGLAccountPageHandlerNM')]
    [Scope('OnPrem')]
    procedure InvoiceStatisticsCostNM()
    var
        ServiceLine: Record "Service Line";
        ServiceCost: Record "Service Cost";
        ServiceInvoice: TestPage "Service Invoice";
    begin
        // Test creation of Service Invoice with Cost and verify Statistics Page.

        // 1. Setup: Find VAT Posting Setup and Service Cost.
        Initialize();
        LibraryService.FindServiceCost(ServiceCost);

        // 2. Exercise: Create Customer, Service Invoice with Cost and open Statistics Page.
        CreateServiceInvoiceHeader(ServiceInvoice, CreateCustomer());
        DocumentNo2 := CopyStr(ServiceInvoice."No.".Value(), 1, MaxStrLen(DocumentNo2));
        DocumentType2 := ServiceLine."Document Type"::Invoice;  // Assign global variable for page handler.
        CreateServiceInvoiceLine(ServiceInvoice, ServiceLine.Type::Cost, ServiceCost.Code);
        ServiceInvoice.ServiceStatistics.Invoke();

        // 3. Verify: Verify Statistics Page with details on Page handler.
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerTrue,DocumentDiscountPageHandlerNM')]
    [Scope('OnPrem')]
    procedure InvoiceWithInvoiceDiscountNM()
    var
        ServiceLine: Record "Service Line";
        ServiceCost: Record "Service Cost";
        ServiceInvoice: TestPage "Service Invoice";
        CustomerNo: Code[20];
    begin
        // Test creation of Service Invoice with multiple lines, Allow Invoice Discount and verify Statistics Page.

        // 1. Setup: Update Stockout Warning on Sales & Receivables Setup, Find VAT Posting Setup,Service Cost and
        // Create Customer, Customer Invoice Discount.
        Initialize();

        CustomerNo := CreateCustomer();
        CreateCustomerInvoiceDiscount(CustomerNo);
        LibraryService.FindServiceCost(ServiceCost);

        // 2. Exercise: Create Item, Resource, G/L Account, Service Invoice with multiple lines, Calculate Invoice Discount
        // and open Statistics Page.
        CreateServiceInvoiceHeader(ServiceInvoice, CustomerNo);
        DocumentNo2 := CopyStr(ServiceInvoice."No.".Value(), 1, MaxStrLen(DocumentNo2));
        DocumentType2 := ServiceLine."Document Type"::Invoice;  // Assign global variable for page handler.
        CreateServiceInvoiceLine(ServiceInvoice, ServiceLine.Type::Item, LibraryInventory.CreateItemNo());
        CreateServiceInvoiceLine(ServiceInvoice, ServiceLine.Type::Resource, LibraryResource.CreateResourceNo());
        CreateServiceInvoiceLine(ServiceInvoice, ServiceLine.Type::"G/L Account", LibraryERM.CreateGLAccountWithSalesSetup());
        CreateServiceInvoiceLine(ServiceInvoice, ServiceLine.Type::Cost, ServiceCost.Code);

        ServiceInvoice."Calculate Invoice Discount".Invoke();
        ServiceInvoice.ServiceStatistics.Invoke();

        // 3. Verify: Verify Statistics Page with details on Page handler.
    end;

    [Test]
    [HandlerFunctions('DocumentWithVATPageHandlerNM')]
    [Scope('OnPrem')]
    procedure InvoiceWithPriceIncludingVATNM()
    var
        ServiceLine: Record "Service Line";
        ServiceCost: Record "Service Cost";
        ServiceInvoice: TestPage "Service Invoice";
    begin
        // Test creation of Service Invoice with multiple lines, Price Including Vat and verify Statistics page.

        // 1. Setup: Update Stockout Warning on Sales & Receivables Setup, Find VAT Posting Setup and Service Cost.
        Initialize();

        LibraryService.FindServiceCost(ServiceCost);

        // 2. Exercise: Create Customer, Item, Resource,G/L Account, Service Invoice with Prices Including VAT as True,
        // multiple lines, in lines Allow Invoice Discount as False and open Statistics Page.
        CreateServiceInvoiceHeader(ServiceInvoice, CreateCustomer());
        ServiceInvoice."Prices Including VAT".SetValue(true);
        DocumentNo2 := CopyStr(ServiceInvoice."No.".Value(), 1, MaxStrLen(DocumentNo2));
        DocumentType2 := ServiceLine."Document Type"::Invoice;  // Assign global variable for page handler.
        CreateServiceInvoiceLine(ServiceInvoice, ServiceLine.Type::Item, LibraryInventory.CreateItemNo());
        CreateServiceInvoiceLine(ServiceInvoice, ServiceLine.Type::Resource, LibraryResource.CreateResourceNo());
        CreateServiceInvoiceLine(ServiceInvoice, ServiceLine.Type::"G/L Account", LibraryERM.CreateGLAccountWithSalesSetup());
        CreateServiceInvoiceLine(ServiceInvoice, ServiceLine.Type::Cost, ServiceCost.Code);

        LineWithoutAllowInvoiceDisc(ServiceLine."Document Type"::Invoice, CopyStr(ServiceInvoice."No.".Value(), 1, MaxStrLen(DocumentNo2)));
        ServiceInvoice.ServiceStatistics.Invoke();

        // 3. Verify: Verify Statistics Page with details on Page handler.
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerTrue,ChangeDiscountPageHandlerNM')]
    [Scope('OnPrem')]
    procedure ChangeDiscountAmountInvoiceNM()
    var
        ServiceLine: Record "Service Line";
        ServiceInvoice: TestPage "Service Invoice";
        CustomerNo: Code[20];
    begin
        // Test creation of Service Invoice with Allow Invoice Discount and change Invoice Discount Amount on Statistics Page.

        // 1. Setup: Update Stockout Warning on Sales & Receivables Setup, Find VAT Posting Setup, Create Customer and
        // Customer Invoice Discount.
        Initialize();

        CustomerNo := CreateCustomer();
        CreateCustomerInvoiceDiscount(CustomerNo);

        // 2. Exercise: Create Item, Service Invoice, Calculate Invoice Discount, open Statistics Page and change
        // Invoice Discount Amount and again open Statistics Page.
        CreateServiceInvoiceHeader(ServiceInvoice, CustomerNo);
        DocumentNo2 := CopyStr(ServiceInvoice."No.".Value(), 1, MaxStrLen(DocumentNo2));
        DocumentType2 := ServiceLine."Document Type"::Invoice;  // Assign global variable for page handler.
        CreateServiceInvoiceLine(ServiceInvoice, ServiceLine.Type::Item, LibraryInventory.CreateItemNo());
        ServiceInvoice."Calculate Invoice Discount".Invoke();
        ServiceInvoice.ServiceStatistics.Invoke();
        UpdateDiscountAmount := true;  // Assign global variable for page handler.
        ServiceInvoice.ServiceStatistics.Invoke();

        // 3. Verify: Verify Statistics Page with details on Page handler.
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerTrue,ChangeTotalVATPageHandlerNM')]
    [Scope('OnPrem')]
    procedure ChangeTotalVATInvoiceNM()
    var
        ServiceLine: Record "Service Line";
        ServiceInvoice: TestPage "Service Invoice";
        CustomerNo: Code[20];
    begin
        // Test creation of Service Invoice with Allow Invoice Discount and change Total Incl. VAT on Statistics Page.

        // 1. Setup: Update Stockout Warning on Sales & Receivables Setup, Find VAT Posting Setup, Create Customer and
        // Customer Invoice Discount.
        Initialize();
        CustomerNo := CreateCustomer();
        CreateCustomerInvoiceDiscount(CustomerNo);

        // 2. Exercise: Create Item, Service Invoice, Calculate Invoice Discount , open Statistics Page and change
        // Total Incl. VAT and again open Statistics Page.
        CreateServiceInvoiceHeader(ServiceInvoice, CustomerNo);
        DocumentNo2 := CopyStr(ServiceInvoice."No.".Value(), 1, MaxStrLen(DocumentNo2));
        DocumentType2 := ServiceLine."Document Type"::Invoice;  // Assign global variable for page handler.
        CreateServiceInvoiceLine(ServiceInvoice, ServiceLine.Type::Item, LibraryInventory.CreateItemNo());
        ServiceInvoice."Calculate Invoice Discount".Invoke();
        ServiceInvoice.ServiceStatistics.Invoke();
        UpdateTotalVAT := true;  // Assign global variable for page handler.
        ServiceInvoice.ServiceStatistics.Invoke();

        // 3. Verify: Verify Statistics Page with details on Page handler.
    end;

    [Test]
    [HandlerFunctions('DocumentCreditLimitPageHandlerNM')]
    [Scope('OnPrem')]
    procedure CreditLimitLCYOnInvoiceNM()
    var
        ServiceLine: Record "Service Line";
        Customer: Record Customer;
        ServiceInvoice: TestPage "Service Invoice";
    begin
        // Test creation of Service Invoice and verify Credit limit on Statistics Page.

        // 1. Setup: Create Customer with Credit Limit(LCY).
        Initialize();
        CreateCustomerWithCreditLimit(Customer);
        CreditLimitLCY := Customer."Credit Limit (LCY)";  // Assign global variable for page handler.

        // 2. Exercise: Create G/L Account, Service Invoice with G/L Account and open Statistics Page.
        CreateServiceInvoiceHeader(ServiceInvoice, Customer."No.");
        CreateServiceInvoiceLine(ServiceInvoice, ServiceLine.Type::"G/L Account", LibraryERM.CreateGLAccountWithSalesSetup());
        ServiceInvoice.ServiceStatistics.Invoke();

        // 3. Verify: Verify Credit Limit (LCY) in Statistics Page on Page handler.
    end;

    [Test]
    [HandlerFunctions('DocumentItemPageHandlerNM')]
    [Scope('OnPrem')]
    procedure CreditMemoStatisticsItemNM()
    var
        ServiceLine: Record "Service Line";
        ServiceCreditMemo: TestPage "Service Credit Memo";
    begin
        // Test creation of Service Credit Memo with Item and verify Statistics Page.

        // 1. Setup
        Initialize();

        // 2. Exercise: Create Customer, Item, Service Credit Memo with Item and open Statistics Page.
        CreateServiceCreditMemoHeader(ServiceCreditMemo, CreateCustomer());
        DocumentNo2 := CopyStr(ServiceCreditMemo."No.".Value(), 1, MaxStrLen(DocumentNo2));  // Assign global variable for page handler.
        DocumentType2 := ServiceLine."Document Type"::"Credit Memo";  // Assign global variable for page handler.
        CreateServiceCreditMemoLine(ServiceCreditMemo, ServiceLine.Type::Item, LibraryInventory.CreateItemNo());
        ServiceCreditMemo.ServiceStatistics.Invoke();

        // 3. Verify: Verify Statistics Page with details on Page handler.
    end;

    [Test]
    [HandlerFunctions('DocumentResourcePageHandlerNM')]
    [Scope('OnPrem')]
    procedure CreditMemoStatisticsResourceNM()
    var
        ServiceLine: Record "Service Line";
        ServiceCreditMemo: TestPage "Service Credit Memo";
    begin
        // Test creation of Service Credit Memo with Resource and verify Statistics Page.

        // 1. Setup
        Initialize();

        // 2. Exercise: Create Customer, Resource, Service Credit Memo with Resource and open Statistics Page.
        CreateServiceCreditMemoHeader(ServiceCreditMemo, CreateCustomer());
        DocumentNo2 := CopyStr(ServiceCreditMemo."No.".Value(), 1, MaxStrLen(DocumentNo2));  // Assign global variable for page handler.
        DocumentType2 := ServiceLine."Document Type"::"Credit Memo";  // Assign global variable for page handler.
        CreateServiceCreditMemoLine(ServiceCreditMemo, ServiceLine.Type::Resource, LibraryResource.CreateResourceNo());
        ServiceCreditMemo.ServiceStatistics.Invoke();

        // 3. Verify: Verify Statistics Page with details on Page handler.
    end;

    [Test]
    [HandlerFunctions('DocumentGLAccountPageHandlerNM')]
    [Scope('OnPrem')]
    procedure CreditMemoStatisticsGLAccountNM()
    var
        ServiceLine: Record "Service Line";
        ServiceCreditMemo: TestPage "Service Credit Memo";
    begin
        // Test creation of Service Credit Memo with G/L Account and verify Statistics Page.

        // 1. Setup
        Initialize();

        // 2. Exercise: Create Customer, G/L Account, Service Credit Memo with G/L Account and open Statistics Page.
        CreateServiceCreditMemoHeader(ServiceCreditMemo, CreateCustomer());
        DocumentNo2 := CopyStr(ServiceCreditMemo."No.".Value(), 1, MaxStrLen(DocumentNo2));  // Assign global variable for page handler.
        DocumentType2 := "Service Document Type"::"Credit Memo";  // Assign global variable for page handler.
        CreateServiceCreditMemoLine(ServiceCreditMemo, ServiceLine.Type::"G/L Account", LibraryERM.CreateGLAccountWithSalesSetup());
        ServiceCreditMemo.ServiceStatistics.Invoke();

        // 3. Verify: Verify Statistics Page with details on Page handler.
    end;

    [Test]
    [HandlerFunctions('DocumentGLAccountPageHandlerNM')]
    [Scope('OnPrem')]
    procedure CreditMemoStatisticsCostNM()
    var
        ServiceLine: Record "Service Line";
        ServiceCost: Record "Service Cost";
        ServiceCreditMemo: TestPage "Service Credit Memo";
    begin
        // Test creation of Service Credit Memo with Cost and verify Statistics Page.

        // 1. Setup: Find Service Cost.
        Initialize();
        LibraryService.FindServiceCost(ServiceCost);

        // 2. Exercise: Create Customer, Service Credit Memo with Cost and open Statistics Page.
        CreateServiceCreditMemoHeader(ServiceCreditMemo, CreateCustomer());
        DocumentNo2 := CopyStr(ServiceCreditMemo."No.".Value(), 1, MaxStrLen(DocumentNo2));  // Assign global variable for page handler.
        DocumentType2 := ServiceLine."Document Type"::"Credit Memo";  // Assign global variable for page handler.
        CreateServiceCreditMemoLine(ServiceCreditMemo, ServiceLine.Type::Cost, ServiceCost.Code);
        ServiceCreditMemo.ServiceStatistics.Invoke();

        // 3. Verify: Verify Statistics Page with details on Page handler.
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerTrue,DocumentDiscountPageHandlerNM')]
    [Scope('OnPrem')]
    procedure CreditMemoWithInvoiceDiscountNM()
    var
        ServiceLine: Record "Service Line";
        ServiceCost: Record "Service Cost";
        ServiceCreditMemo: TestPage "Service Credit Memo";
        CustomerNo: Code[20];
    begin
        // Test creation of Service Credit Memo with multiple lines, Allow Invoice Discount and verify Statistics Page.

        // 1. Setup: Find Service Cost and Create Customer, Customer Invoice Discount.
        Initialize();
        CustomerNo := CreateCustomer();
        CreateCustomerInvoiceDiscount(CustomerNo);
        LibraryService.FindServiceCost(ServiceCost);

        // 2. Exercise: Create Item, Resource, G/L Account, Service Credit Memo with multiple lines, Calculate Invoice Discount
        // and open Statistics Page.
        CreateServiceCreditMemoHeader(ServiceCreditMemo, CustomerNo);
        DocumentNo2 := CopyStr(ServiceCreditMemo."No.".Value(), 1, MaxStrLen(DocumentNo2));  // Assign global variable for page handler.
        DocumentType2 := ServiceLine."Document Type"::"Credit Memo";  // Assign global variable for page handler.
        CreateServiceCreditMemoLine(ServiceCreditMemo, ServiceLine.Type::Item, LibraryInventory.CreateItemNo());
        CreateServiceCreditMemoLine(ServiceCreditMemo, ServiceLine.Type::Resource, LibraryResource.CreateResourceNo());
        CreateServiceCreditMemoLine(ServiceCreditMemo, ServiceLine.Type::"G/L Account", LibraryERM.CreateGLAccountWithSalesSetup());
        CreateServiceCreditMemoLine(ServiceCreditMemo, ServiceLine.Type::Cost, ServiceCost.Code);
        ServiceCreditMemo."Calculate Invoice Discount".Invoke();
        ServiceCreditMemo.ServiceStatistics.Invoke();

        // 3. Verify: Verify Statistics Page with details on Page handler.
    end;

    [Test]
    [HandlerFunctions('DocumentWithVATPageHandlerNM')]
    [Scope('OnPrem')]
    procedure MemoWithPriceIncludingVATNM()
    var
        ServiceLine: Record "Service Line";
        ServiceCost: Record "Service Cost";
        ServiceCreditMemo: TestPage "Service Credit Memo";
    begin
        // Test creation of Service Credit Memo with multiple lines, Price Including Vat and verify Statistics page.

        // 1. Setup: Find Service Cost.
        Initialize();
        LibraryService.FindServiceCost(ServiceCost);

        // 2. Exercise: Create Customer, Item, Resource,G/L Account, Service Credit Memo with Prices Including VAT as True,
        // multiple lines, in lines Allow Invoice Discount as False and open Statistics Page.
        CreateServiceCreditMemoHeader(ServiceCreditMemo, CreateCustomer());
        ServiceCreditMemo."Prices Including VAT".SetValue(true);
        DocumentNo2 := CopyStr(ServiceCreditMemo."No.".Value(), 1, MaxStrLen(DocumentNo2));  // Assign global variable for page handler.
        DocumentType2 := ServiceLine."Document Type"::"Credit Memo";  // Assign global variable for page handler.
        CreateServiceCreditMemoLine(ServiceCreditMemo, ServiceLine.Type::Item, LibraryInventory.CreateItemNo());
        CreateServiceCreditMemoLine(ServiceCreditMemo, ServiceLine.Type::Resource, LibraryResource.CreateResourceNo());
        CreateServiceCreditMemoLine(
          ServiceCreditMemo, ServiceLine.Type::"G/L Account", LibraryERM.CreateGLAccountWithSalesSetup());
        CreateServiceCreditMemoLine(ServiceCreditMemo, ServiceLine.Type::Cost, ServiceCost.Code);

        LineWithoutAllowInvoiceDisc(ServiceLine."Document Type"::"Credit Memo", CopyStr(ServiceCreditMemo."No.".Value(), 1, MaxStrLen(DocumentNo2)));
        ServiceCreditMemo.ServiceStatistics.Invoke();

        // 3. Verify: Verify Statistics Page with details on Page handler.
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerTrue,ChangeDiscountPageHandlerNM')]
    [Scope('OnPrem')]
    procedure ChangeDiscountAmountCreditMemoNM()
    var
        ServiceLine: Record "Service Line";
        ServiceCreditMemo: TestPage "Service Credit Memo";
        CustomerNo: Code[20];
    begin
        // Test creation of Service Credit Memo with Allow Invoice Discount and change Invoice Discount Amount on Statistics Page.

        // 1. Setup: Find VAT Posting Setup, Create Customer and Customer Invoice Discount.
        Initialize();
        CustomerNo := CreateCustomer();
        CreateCustomerInvoiceDiscount(CustomerNo);

        // 2. Exercise: Create Item, Service Credit Memo, Calculate Invoice Discount, open Statistics Page and change
        // Invoice Discount Amount and again open Statistics Page.
        CreateServiceCreditMemoHeader(ServiceCreditMemo, CustomerNo);
        DocumentNo2 := CopyStr(ServiceCreditMemo."No.".Value(), 1, MaxStrLen(DocumentNo2));  // Assign global variable for page handler.
        DocumentType2 := ServiceLine."Document Type"::"Credit Memo";  // Assign global variable for page handler.
        CreateServiceCreditMemoLine(ServiceCreditMemo, ServiceLine.Type::Item, LibraryInventory.CreateItemNo());
        ServiceCreditMemo."Calculate Invoice Discount".Invoke();
        ServiceCreditMemo.ServiceStatistics.Invoke();
        UpdateDiscountAmount := true;  // Assign global variable for page handler.
        ServiceCreditMemo.ServiceStatistics.Invoke();

        // 3. Verify: Verify Statistics Page with details on Page handler.
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerTrue,ChangeTotalVATPageHandlerNM')]
    [Scope('OnPrem')]
    procedure ChangeTotalVATCreditMemoNM()
    var
        ServiceLine: Record "Service Line";
        ServiceCreditMemo: TestPage "Service Credit Memo";
        CustomerNo: Code[20];
    begin
        // Test creation of Service Credit Memo with Allow Invoice Discount and change Total Incl. VAT on Statistics Page.

        // 1. Setup: Find VAT Posting Setup, Create Customer and Customer Invoice Discount.
        Initialize();
        CustomerNo := CreateCustomer();
        CreateCustomerInvoiceDiscount(CustomerNo);

        // 2. Exercise: Create Item, Service Credit Memo, Calculate Invoice Discount , open Statistics Page and change
        // Total Incl. VAT and again open Statistics Page.
        CreateServiceCreditMemoHeader(ServiceCreditMemo, CustomerNo);
        DocumentNo2 := CopyStr(ServiceCreditMemo."No.".Value(), 1, MaxStrLen(DocumentNo2));  // Assign global variable for page handler.
        DocumentType2 := ServiceLine."Document Type"::"Credit Memo";  // Assign global variable for page handler.
        CreateServiceCreditMemoLine(ServiceCreditMemo, ServiceLine.Type::Item, LibraryInventory.CreateItemNo());
        ServiceCreditMemo."Calculate Invoice Discount".Invoke();
        ServiceCreditMemo.ServiceStatistics.Invoke();
        UpdateTotalVAT := true;  // Assign global variable for page handler.
        ServiceCreditMemo.ServiceStatistics.Invoke();

        // 3. Verify: Verify Statistics Page with details on Page handler.
    end;

    [Test]
    [HandlerFunctions('DocumentCreditLimitPageHandlerNM')]
    [Scope('OnPrem')]
    procedure CreditLimitLCYOnCreditMemoNM()
    var
        ServiceLine: Record "Service Line";
        Customer: Record Customer;
        ServiceCreditMemo: TestPage "Service Credit Memo";
    begin
        // Test creation of Service Credit Memo and verify Credit limit on Statistics Page.

        // 1. Setup: Create Customer with Credit Limit(LCY).
        Initialize();
        CreateCustomerWithCreditLimit(Customer);
        CreditLimitLCY := Customer."Credit Limit (LCY)";  // Assign global variable for page handler.

        // 2. Exercise: Create G/L Account, Service Credit Memo with G/L Account and open Statistics Page.
        CreateServiceCreditMemoHeader(ServiceCreditMemo, Customer."No.");
        CreateServiceCreditMemoLine(
          ServiceCreditMemo, ServiceLine.Type::"G/L Account", LibraryERM.CreateGLAccountWithSalesSetup());
        ServiceCreditMemo.ServiceStatistics.Invoke();

        // 3. Verify: Verify Credit Limit (LCY) in Statistics Page on Page handler.
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerTrue,ServiceLinesPageHandler,OrderItemPageHandlerNM,VATAmountLinesPageHandler')]
    [Scope('OnPrem')]
    procedure OrderStatisticsItemNM()
    var
        ServiceLine: Record "Service Line";
        ServiceOrder: TestPage "Service Order";
    begin
        // Test creation of Service Order with Item and verify Service Order Statistics Page.

        // 1. Setup: Update Stockout Warning on Sales & Receivables Setup and Create Item.
        Initialize();

        // Assign global variable for page handler.
        No2 := LibraryInventory.CreateItemNo();
        Type2 := Type2::Item;

        // 2. Exercise: Create Service Order with Item and open Service Order Statistics Page.
        CreateServiceOrderHeader(ServiceOrder, CreateCustomer());
        CreateServiceOrderItemLine(ServiceOrder);
        DocumentNo2 := CopyStr(ServiceOrder."No.".Value(), 1, MaxStrLen(DocumentNo2));  // Assign global variable for page handler.
        DocumentType2 := ServiceLine."Document Type"::Order;  // Assign global variable for page handler.
        Type2 := Type2::Item;  // Assign global variable for page handler.
        Commit();
        ServiceOrder.ServItemLines.First();
        ServiceOrder.ServItemLines."Service Lines".Invoke();
        ServiceOrder.ServiceOrderStatistics.Invoke();

        // 3. Verify: Verify Service Order Statistics Page with details on Page handler.
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerTrue,ServiceLinesPageHandler,OrderResourcePageHandlerNM,VATAmountLinesPageHandler')]
    [Scope('OnPrem')]
    procedure OrderStatisticsResourceNM()
    var
        ServiceLine: Record "Service Line";
        ServiceOrder: TestPage "Service Order";
    begin
        // Test creation of Service Order with Resource and verify Service Order Statistics Page.

        // 1. Setup: Create Resource.
        Initialize();

        // Assign global variable for page handler.
        No2 := LibraryResource.CreateResourceNo();
        Type2 := Type2::Resource;

        // 2. Exercise: Create Customer Service Order with Resource and open Service Order Statistics Page.
        CreateServiceOrderHeader(ServiceOrder, CreateCustomer());
        CreateServiceOrderItemLine(ServiceOrder);
        DocumentNo2 := CopyStr(ServiceOrder."No.".Value(), 1, MaxStrLen(DocumentNo2));  // Assign global variable for page handler.
        DocumentType2 := ServiceLine."Document Type"::Order;  // Assign global variable for page handler.
        Type2 := Type2::Resource;  // Assign global variable for page handler.
        Commit();
        ServiceOrder.ServItemLines.First();
        ServiceOrder.ServItemLines."Service Lines".Invoke();
        ServiceOrder.ServiceOrderStatistics.Invoke();

        // 3. Verify: Verify Service Order Statistics Page with details on Page Handler.
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerTrue,ServiceLinesPageHandler,OrderGLAccountPageHandlerNM,VATAmountLinesPageHandler')]
    [Scope('OnPrem')]
    procedure OrderStatisticsGLAccountNM()
    var
        ServiceLine: Record "Service Line";
        ServiceOrder: TestPage "Service Order";
    begin
        // Test creation of Service Order with G/L Account and verify Service Order Statistics Page.

        // 1. Setup: Create G/L Account.
        Initialize();

        // Assign global variable for page handler.
        No2 := LibraryERM.CreateGLAccountWithSalesSetup();
        Type2 := Type2::"G/L Account";

        // 2. Exercise: Create Customer, Service Order with G/L Account and open Service Order Statistics Page.
        CreateServiceOrderHeader(ServiceOrder, CreateCustomer());
        CreateServiceOrderItemLine(ServiceOrder);
        DocumentNo2 := CopyStr(ServiceOrder."No.".Value(), 1, MaxStrLen(DocumentNo2));  // Assign global variable for page handler.
        DocumentType2 := ServiceLine."Document Type"::Order;  // Assign global variable for page handler.
        Type2 := Type2::"G/L Account";  // Assign global variable for page handler.
        Commit();
        ServiceOrder.ServItemLines.First();
        ServiceOrder.ServItemLines."Service Lines".Invoke();
        ServiceOrder.ServiceOrderStatistics.Invoke();

        // 3. Verify: Verify Service Order Statistics Page with details on Page Handler.
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerTrue,ServiceLinesPageHandler,OrderGLAccountPageHandlerNM,VATAmountLinesPageHandler')]
    [Scope('OnPrem')]
    procedure OrderStatisticsCostNM()
    var
        ServiceLine: Record "Service Line";
        ServiceCost: Record "Service Cost";
        ServiceOrder: TestPage "Service Order";
    begin
        // Test creation of Service Order with Cost and verify Service Order Statistics Page.

        // 1. Setup: Find Service Cost.
        Initialize();
        LibraryService.FindServiceCost(ServiceCost);

        // Assign global variable for page handler.
        No2 := ServiceCost.Code;
        Type2 := Type2::Cost;

        // 2. Exercise: Create Customer, Service Order with Cost and open Service Order Statistics Page.
        CreateServiceOrderHeader(ServiceOrder, CreateCustomer());
        CreateServiceOrderItemLine(ServiceOrder);
        DocumentNo2 := CopyStr(ServiceOrder."No.".Value(), 1, MaxStrLen(DocumentNo2));  // Assign global variable for page handler.
        DocumentType2 := ServiceLine."Document Type"::Order;  // Assign global variable for page handler.
        Type2 := Type2::Cost;  // Assign global variable for page handler.
        Commit();
        ServiceOrder.ServItemLines.First();
        ServiceOrder.ServItemLines."Service Lines".Invoke();
        ServiceOrder.ServiceOrderStatistics.Invoke();

        // 3. Verify: Verify Service Order Statistics Page with details on Page handler.
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerTrue,ServiceLinesMultiPageHandler,OrderInvoiceDiscountHandlerNM,VATAmountLinesPageHandler')]
    [Scope('OnPrem')]
    procedure OrderWithInvoiceDiscountNM()
    var
        ServiceLine: Record "Service Line";
        ServiceCost: Record "Service Cost";
        ServiceOrder: TestPage "Service Order";
        CustomerNo: Code[20];
    begin
        // Test creation of Service Order with multiple lines, Allow Invoice Discount and verify Service Order Statistics Page.

        // 1. Setup: Update Stockout Warning on Sales & Receivables Setup and
        // Create Customer, Customer Invoice Discount ,Item, Resource and G/L Account.
        Initialize();
        LibraryService.FindServiceCost(ServiceCost);
        CustomerNo := CreateCustomer();
        CreateCustomerInvoiceDiscount(CustomerNo);

        // Assign global variable for page handler.
        ItemNo := LibraryInventory.CreateItemNo();
        ResourceNo := LibraryResource.CreateResourceNo();
        GLAccountNo := LibraryERM.CreateGLAccountWithSalesSetup();
        CostCode := ServiceCost.Code;

        // 2. Exercise: Create Service Order with multiple lines, Calculate Invoice Discount and open Service Order Statistics Page.
        CreateServiceOrderHeader(ServiceOrder, CustomerNo);
        CreateServiceOrderItemLine(ServiceOrder);
        DocumentNo2 := CopyStr(ServiceOrder."No.".Value(), 1, MaxStrLen(DocumentNo2));  // Assign global variable for page handler.
        DocumentType2 := ServiceLine."Document Type"::Order;  // Assign global variable for page handler.
        Commit();
        ServiceOrder.ServItemLines.First();
        ServiceOrder.ServItemLines."Service Lines".Invoke();
        ServiceOrder.ServiceOrderStatistics.Invoke();

        // 3. Verify: Verify Service Order Statistics Page with details on Page handler.
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerTrue,ServiceLinesMultiPageHandler,OrderWithVATPageHandlerNM,VATAmountLinesPageHandler')]
    [Scope('OnPrem')]
    procedure OrderWithPriceIncludingVATNM()
    var
        ServiceLine: Record "Service Line";
        ServiceCost: Record "Service Cost";
        ServiceOrder: TestPage "Service Order";
    begin
        // Test creation of Service Order with multiple lines, Price Including Vat and verify Service Order Statistics page.

        // 1. Setup: Update Stockout Warning on Sales & Receivables Setup, Find VAT Posting Setup, Service Cost and
        // Create Item, Resource and G/L Account.
        Initialize();
        LibraryService.FindServiceCost(ServiceCost);

        // Assign global variable for page handler.
        ItemNo := LibraryInventory.CreateItemNo();
        ResourceNo := LibraryResource.CreateResourceNo();
        GLAccountNo := LibraryERM.CreateGLAccountWithSalesSetup();
        CostCode := ServiceCost.Code;

        // 2. Exercise: Create Service Order with Prices Including VAT as True,multiple lines,
        // in lines Allow Invoice Discount as False and open Service Order Statistics Page.
        CreateServiceOrderHeader(ServiceOrder, CreateCustomer());
        ServiceOrder."Prices Including VAT".SetValue(true);
        CreateServiceOrderItemLine(ServiceOrder);
        DocumentNo2 := CopyStr(ServiceOrder."No.".Value(), 1, MaxStrLen(DocumentNo2));  // Assign global variable for page handler.
        DocumentType2 := ServiceLine."Document Type"::Order;  // Assign global variable for page handler.
        Commit();
        ServiceOrder.ServItemLines.First();
        ServiceOrder.ServItemLines."Service Lines".Invoke();
        LineWithoutAllowInvoiceDisc(ServiceLine."Document Type"::Order, CopyStr(ServiceOrder."No.".Value(), 1, MaxStrLen(DocumentNo2)));
        ServiceOrder.ServiceOrderStatistics.Invoke();

        // 3. Verify: Verify Service Order Statistics Page with details on Page handler.
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerTrue,ServiceLinesPageHandler,ChangeDiscountOrderPageHandlerNM,VATAmountLinesPageHandler')]
    [Scope('OnPrem')]
    procedure ChangeDiscountAmountOrderNM()
    var
        ServiceLine: Record "Service Line";
        ServiceOrder: TestPage "Service Order";
        CustomerNo: Code[20];
    begin
        // Test creation of Service Order with Allow Invoice Discount and change Invoice Discount Amount on Service Order Statistics Page.

        // 1. Setup: Update Stockout Warning on Sales & Receivables Setup, Find VAT Posting Setup, Create Customer,
        // Customer Invoice Discount and Item.
        Initialize();
        CustomerNo := CreateCustomer();
        CreateCustomerInvoiceDiscount(CustomerNo);

        // Assign global variable for page handler.
        No2 := LibraryInventory.CreateItemNo();
        Type2 := Type2::Item;

        // 2. Exercise: Create Service Order, Calculate Invoice Discount, open Service Order Statistics Page and change
        // Invoice Discount Amount and again open Service Order Statistics Page.
        CreateServiceOrderHeader(ServiceOrder, CustomerNo);
        CreateServiceOrderItemLine(ServiceOrder);
        DocumentNo2 := CopyStr(ServiceOrder."No.".Value(), 1, MaxStrLen(DocumentNo2));  // Assign global variable for page handler.
        DocumentType2 := ServiceLine."Document Type"::Order;  // Assign global variable for page handler.
        Commit();
        ServiceOrder.ServItemLines.First();
        ServiceOrder.ServItemLines."Service Lines".Invoke();
        ServiceOrder.ServiceOrderStatistics.Invoke();
        UpdateDiscountAmount := true;  // Assign global variable for page handler.
        ServiceOrder.ServiceOrderStatistics.Invoke();

        // 3. Verify: Verify Service Order Statistics Page with details on Page handler.
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerTrue,ServiceLinesPageHandler,ChangeTotalVATOrderPageHandlerNM,VATAmountLinesPageHandler')]
    [Scope('OnPrem')]
    procedure ChangeTotalVATOrderNM()
    var
        ServiceLine: Record "Service Line";
        ServiceOrder: TestPage "Service Order";
        CustomerNo: Code[20];
    begin
        // Test creation of Service Order with Allow Invoice Discount and change Total Incl. VAT on Service Order Statistics Page.

        // 1. Setup: Update Stockout Warning on Sales & Receivables Setup, Find VAT Posting Setup, Create Customer and
        // Customer Invoice Discount and Item.
        Initialize();
        CustomerNo := CreateCustomer();
        CreateCustomerInvoiceDiscount(CustomerNo);

        // Assign global variable for page handler.
        No2 := LibraryInventory.CreateItemNo();
        Type2 := Type2::Item;

        // 2. Exercise: Create Service Order, Calculate Invoice Discount , open Service Order Statistics Page and change
        // Total Incl. VAT and again open Service Order Statistics Page.
        CreateServiceOrderHeader(ServiceOrder, CustomerNo);
        CreateServiceOrderItemLine(ServiceOrder);
        DocumentNo2 := CopyStr(ServiceOrder."No.".Value(), 1, MaxStrLen(DocumentNo2));  // Assign global variable for page handler.
        DocumentType2 := ServiceLine."Document Type"::Order;  // Assign global variable for page handler.
        Commit();
        ServiceOrder.ServItemLines.First();
        ServiceOrder.ServItemLines."Service Lines".Invoke();
        ServiceOrder.ServiceOrderStatistics.Invoke();
        UpdateTotalVAT := true;  // Assign global variable for page handler.
        ServiceOrder.ServiceOrderStatistics.Invoke();

        // 3. Verify: Verify Service Order Statistics Page with details on Page handler.
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerTrue,ServiceLinesPageHandler,QuantityToShipPageHandlerNM,VATAmountLinesPageHandler')]
    [Scope('OnPrem')]
    procedure OrderWithQuantityToShipNM()
    var
        ServiceLine: Record "Service Line";
        ServiceOrder: TestPage "Service Order";
        CustomerNo: Code[20];
    begin
        // Test creation of Service Order, Update Quantity to Ship and verify Service Order Statistics Page.

        // 1. Setup: Update Stockout Warning on Sales & Receivables Setup, Find VAT Posting Setup, Create Customer,
        // Customer Invoice Discount and Item.
        Initialize();
        CustomerNo := CreateCustomer();
        CreateCustomerInvoiceDiscount(CustomerNo);

        // Assign global variable for page handler.
        No2 := LibraryInventory.CreateItemNo();
        Type2 := Type2::Item;

        // 2. Exercise: Create Service Order with Item, Update Quantity to Ship and open Service Order Statistics Page.
        CreateServiceOrderHeader(ServiceOrder, CustomerNo);
        CreateServiceOrderItemLine(ServiceOrder);
        DocumentNo2 := CopyStr(ServiceOrder."No.".Value(), 1, MaxStrLen(DocumentNo2));  // Assign global variable for page handler.
        DocumentType2 := ServiceLine."Document Type"::Order;  // Assign global variable for page handler.
        Commit();
        ServiceOrder.ServItemLines.First();
        ServiceOrder.ServItemLines."Service Lines".Invoke();
        UpdateQuantityToShipLine(DocumentNo2);
        ServiceOrder.ServiceOrderStatistics.Invoke();

        // 3. Verify: Verify Service Order Statistics Page with details on Page handler.
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerTrue,ServiceLinesPageHandler,QuantityToShipPageHandlerNM,ShipStrMenuHandler,VATAmountLinesPageHandler')]
    [Scope('OnPrem')]
    procedure OrderWithQuantityToShipPostNM()
    var
        ServiceLine: Record "Service Line";
        ServiceOrder: TestPage "Service Order";
        CustomerNo: Code[20];
    begin
        // Test creation of Service Order, Update Quantity to Ship, Post and verify Service Order Statistics Page.

        // 1. Setup: Update Stockout Warning on Sales & Receivables Setup, Find VAT Posting Setup and Create Customer,
        // Customer Invoice Discount, Item.
        Initialize();
        CustomerNo := CreateCustomer();
        CreateCustomerInvoiceDiscount(CustomerNo);

        // Assign global variable for page handler.
        No2 := LibraryInventory.CreateItemNo();
        Type2 := Type2::Item;

        // 2. Exercise: Create Service Order with Item, Update Quantity to Ship, Post and open Service Order Statistics Page.
        CreateServiceOrderHeader(ServiceOrder, CustomerNo);
        CreateServiceOrderItemLine(ServiceOrder);
        DocumentNo2 := CopyStr(ServiceOrder."No.".Value(), 1, MaxStrLen(DocumentNo2));  // Assign global variable for page handler.
        DocumentType2 := ServiceLine."Document Type"::Order;  // Assign global variable for page handler.
        Commit();
        ServiceOrder.ServItemLines.First();
        ServiceOrder.ServItemLines."Service Lines".Invoke();
        UpdateQuantityToShipLine(DocumentNo2);
        ServiceOrder.Post.Invoke();
        ServiceOrder.ServiceOrderStatistics.Invoke();

        // 3. Verify: Verify Service Order Statistics Page with details on Page handler.
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerTrue,ServiceLinesPageHandler,ChangeDiscountOrderShipHandlerNM,ShipStrMenuHandler,VATAmountLinesPageHandler')]
    [Scope('OnPrem')]
    procedure ChangeDiscountAmountOrderShipNM()
    var
        ServiceLine: Record "Service Line";
        ServiceOrder: TestPage "Service Order";
        CustomerNo: Code[20];
    begin
        // Test creation of Service Order, Update Quantity to Ship, Post, Update Invoice Discount Amount on Statistics Page and
        // verify Service Order Statistics Page.

        // 1. Setup: Update Stockout Warning on Sales & Receivables Setup, Find VAT Posting Setup and Create Customer,
        // Customer Invoice Discount, Item.
        Initialize();
        CustomerNo := CreateCustomer();
        CreateCustomerInvoiceDiscount(CustomerNo);

        // Assign global variable for page handler.
        No2 := LibraryInventory.CreateItemNo();
        Type2 := Type2::Item;

        // 2. Exercise: Create Service Order with Item, Update Quantity to Ship, Post, Open Service Order Statistics Page,
        // Change Invoice Discount Amount, and again open Service Order Statistics Page.
        CreateServiceOrderHeader(ServiceOrder, CustomerNo);
        CreateServiceOrderItemLine(ServiceOrder);
        DocumentNo2 := CopyStr(ServiceOrder."No.".Value(), 1, MaxStrLen(DocumentNo2));  // Assign global variable for page handler.
        DocumentType2 := ServiceLine."Document Type"::Order;  // Assign global variable for page handler.
        Commit();
        ServiceOrder.ServItemLines.First();
        ServiceOrder.ServItemLines."Service Lines".Invoke();
        UpdateQuantityToShipLine(DocumentNo2);
        ServiceOrder.Post.Invoke();
        ServiceOrder.ServiceOrderStatistics.Invoke();
        UpdateDiscountAmount := true;  // Assign global variable for page handler.
        ServiceOrder.ServiceOrderStatistics.Invoke();

        // 3. Verify: Verify Service Order Statistics Page with details on Page handler.
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerTrue,ServiceLinesPageHandler,ChangeDiscountOrderShipHandlerNM,ShipStrMenuHandler')]
    [Scope('OnPrem')]
    procedure InvoiceDiscountAmountOrderShipNM()
    var
        CustomerNo: Code[20];
        InvoiceDiscountAmount: Decimal;
    begin
        // [FEATURE] [Invoice Discount]
        // [SCENARIO 216154] Posted Service Line's Invoice Discount Amount after updating invoice discount amount on statistics page
        Initialize();

        // [GIVEN] Sales & Receivables Setup "Calc. Inv. Discount" = FALSE
        LibrarySales.SetCalcInvDiscount(false);
        // [GIVEN] Customer with Invoice Discount setup: "Minimum Amount" = 0, "Discount %" = 10
        CustomerNo := CreateCustomer();
        CreateCustomerInvoiceDiscount(CustomerNo);

        // [GIVEN] Service Order: "Service Item No." = "", "Item No." = "X"
        // [GIVEN] Servie Line for item "X": "Type" = Item, "No." = "X", "Unit Price" = 100, "Quantity" = 1
        // [GIVEN] Calculate Invoice Discount for Service Line
        // [GIVEN] Service Line's "Inv. Discount Amount" = 10
        // [GIVEN] Open Service Order's Statistics
        // [GIVEN] Change Invoice Discount = 20
        // [WHEN] Post Service Invoice
        No2 := LibraryInventory.CreateItemNo();
        Type2 := Type2::Item;
        CreateAndPostServiceOrderWithInvoiceDiscountAmountNM(CustomerNo, InvoiceDiscountAmount);

        // [THEN] Posted Service Line has "Inv. Discount Amount" = 20
        VerifyServiceLineInvoiceDiscountAmount(DocumentNo2, InvoiceDiscountAmount);
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerTrue,ServiceLinesPageHandler,ChangeTotalVATOrderShipHandlerNM,ShipStrMenuHandler,VATAmountLinesPageHandler')]
    [Scope('OnPrem')]
    procedure ChangeTotalVATAmountOrderShipNM()
    var
        ServiceLine: Record "Service Line";
        ServiceOrder: TestPage "Service Order";
        CustomerNo: Code[20];
    begin
        // Test creation of Service Order, Update Quantity to Ship, Post, Update Total Incl. VAT on Statistics Page and
        // verify Service Order Statistics Page.

        // 1. Setup: Update Stockout Warning on Sales & Receivables Setup, Find VAT Posting Setup and Create Customer,
        // Customer Invoice Discount, Item.
        Initialize();
        CustomerNo := CreateCustomer();
        CreateCustomerInvoiceDiscount(CustomerNo);

        // Assign global variable for page handler.
        No2 := LibraryInventory.CreateItemNo();
        Type2 := Type2::Item;

        // 2. Exercise: Create Service Order with Item, Update Quantity to Ship, Post, Open Service Order Statistics Page,
        // Change Total Incl. VAT , and again open Service Order Statistics Page.
        CreateServiceOrderHeader(ServiceOrder, CustomerNo);
        CreateServiceOrderItemLine(ServiceOrder);
        DocumentNo2 := CopyStr(ServiceOrder."No.".Value(), 1, MaxStrLen(DocumentNo2));  // Assign global variable for page handler.
        DocumentType2 := ServiceLine."Document Type"::Order;  // Assign global variable for page handler.
        Commit();
        ServiceOrder.ServItemLines.First();
        ServiceOrder.ServItemLines."Service Lines".Invoke();
        UpdateQuantityToShipLine(DocumentNo2);
        ServiceOrder.Post.Invoke();
        ServiceOrder.ServiceOrderStatistics.Invoke();
        UpdateTotalVAT := true;  // Assign global variable for page handler.
        ServiceOrder.ServiceOrderStatistics.Invoke();

        // 3. Verify: Verify Service Order Statistics Page with details on Page handler.
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerTrue,ServiceLinesPageHandler,QuantityToInvoicePageHandlerNM,VATAmountLinesPageHandler')]
    [Scope('OnPrem')]
    procedure OrderWithQuantityToInvoiceNM()
    var
        ServiceLine: Record "Service Line";
        ServiceOrder: TestPage "Service Order";
        CustomerNo: Code[20];
    begin
        // Test creation of Service Order with Item, Update Quantity to Invoice and verify Service Order Statistics Page.

        // 1. Setup: Update Stockout Warning on Sales & Receivables Setup, Find VAT Posting Setup and Create Customer,
        // Customer Invoice Discount, Item.
        Initialize();
        CustomerNo := CreateCustomer();
        CreateCustomerInvoiceDiscount(CustomerNo);

        // Assign global variable for page handler.
        No2 := LibraryInventory.CreateItemNo();
        Type2 := Type2::Item;

        // 2. Exercise: Create Service Order with Item, Update Quantity to Invoice and open Service Order Statistics Page.
        CreateServiceOrderHeader(ServiceOrder, CustomerNo);
        CreateServiceOrderItemLine(ServiceOrder);
        DocumentNo2 := CopyStr(ServiceOrder."No.".Value(), 1, MaxStrLen(DocumentNo2));  // Assign global variable for page handler.
        DocumentType2 := ServiceLine."Document Type"::Order;  // Assign global variable for page handler.
        Commit();
        ServiceOrder.ServItemLines.First();
        ServiceOrder.ServItemLines."Service Lines".Invoke();
        UpdateQuantityToInvoiceLine(DocumentNo2);
        ServiceOrder.ServiceOrderStatistics.Invoke();

        // 3. Verify: Verify Service Order Statistics Page with details on Page handler.
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerTrue,ServiceLinesPageHandler,QuantityToInvoicePageHandlerNM,ShipAndInvoiceStrMenuHandler,VATAmountLinesPageHandler')]
    [Scope('OnPrem')]
    procedure OrderWithQuantityToInvoicePostNM()
    var
        ServiceLine: Record "Service Line";
        ServiceOrder: TestPage "Service Order";
        CustomerNo: Code[20];
    begin
        // Test creation of Service Order with Item, Update Quantity to Invoice, Post and verify Service Order Statistics Page.

        // 1. Setup: Update Stockout Warning on Sales & Receivables Setup, Find VAT Posting Setup and Create Customer,
        // Customer Invoice Discount, Item.
        Initialize();
        CustomerNo := CreateCustomer();
        CreateCustomerInvoiceDiscount(CustomerNo);

        // Assign global variable for page handler.
        No2 := LibraryInventory.CreateItemNo();
        Type2 := Type2::Item;

        // 2. Exercise: Create Service Order with Item, Update Quantity to Invoice, Post and open Service Order Statistics Page.
        CreateServiceOrderHeader(ServiceOrder, CustomerNo);
        CreateServiceOrderItemLine(ServiceOrder);
        DocumentNo2 := CopyStr(ServiceOrder."No.".Value(), 1, MaxStrLen(DocumentNo2));  // Assign global variable for page handler.
        DocumentType2 := ServiceLine."Document Type"::Order;  // Assign global variable for page handler.
        Commit();
        ServiceOrder.ServItemLines.First();
        ServiceOrder.ServItemLines."Service Lines".Invoke();
        UpdateQuantityToShipLine(DocumentNo2);
        UpdateQuantityToInvoiceLine(DocumentNo2);
        ServiceOrder.Post.Invoke();
        ServiceOrder.ServiceOrderStatistics.Invoke();

        // 3. Verify: Verify Service Order Statistics Page with details on Page handler.
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerTrue,ServiceLinesPageHandler,ChangeDiscountOrderPostHandlerNM,ShipAndInvoiceStrMenuHandler,VATAmountLinesPageHandler')]
    [Scope('OnPrem')]
    procedure ChangeDiscountAmountOrderPostNM()
    var
        ServiceLine: Record "Service Line";
        ServiceOrder: TestPage "Service Order";
        CustomerNo: Code[20];
    begin
        // Test creation of Service Order with Item, Update Quantity to Invoice, Post, Update Invoice Discount Amount on Statistics Page and
        // verify Service Order Statistics Page.

        // 1. Setup: Update Stockout Warning on Sales & Receivables Setup, Find VAT Posting Setup and Create Customer,
        // Customer Invoice Discount, Item.
        Initialize();
        CustomerNo := CreateCustomer();
        CreateCustomerInvoiceDiscount(CustomerNo);

        // Assign global variable for page handler.
        No2 := LibraryInventory.CreateItemNo();
        Type2 := Type2::Item;

        // 2. Exercise: Create Service Order with Item, Update Quantity to Invoice, Post, Open Service Order Statistics Page,
        // Change Invoice Discount Amount, and again open Service Order Statistics Page.
        CreateServiceOrderHeader(ServiceOrder, CustomerNo);
        CreateServiceOrderItemLine(ServiceOrder);
        DocumentNo2 := CopyStr(ServiceOrder."No.".Value(), 1, MaxStrLen(DocumentNo2));  // Assign global variable for page handler.
        DocumentType2 := ServiceLine."Document Type"::Order;  // Assign global variable for page handler.
        Commit();
        ServiceOrder.ServItemLines.First();
        ServiceOrder.ServItemLines."Service Lines".Invoke();
        UpdateQuantityToShipLine(DocumentNo2);
        UpdateQuantityToInvoiceLine(DocumentNo2);
        ServiceOrder.Post.Invoke();
        ServiceOrder.ServiceOrderStatistics.Invoke();
        UpdateDiscountAmount := true;  // Assign global variable for page handler.
        ServiceOrder.ServiceOrderStatistics.Invoke();

        // 3. Verify: Verify Service Order Statistics Page with details on Page handler.
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerTrue,ServiceLinesPageHandler,ChangeTotalVATOrderPostHandlerNM,ShipAndInvoiceStrMenuHandler,VATAmountLinesPageHandler')]
    [Scope('OnPrem')]
    procedure ChangeTotalVATAmountOrderPostNM()
    var
        ServiceLine: Record "Service Line";
        ServiceOrder: TestPage "Service Order";
        CustomerNo: Code[20];
    begin
        // Test creation of Service Order, Update Quantity to Invoice, Post, Update Total Incl. VAT on Statistics Page and
        // verify Service Order Statistics Page.

        // 1. Setup: Update Stockout Warning on Sales & Receivables Setup, Find VAT Posting Setup and Create Customer,
        // Customer Invoice Discount, Item.
        Initialize();
        CustomerNo := CreateCustomer();
        CreateCustomerInvoiceDiscount(CustomerNo);

        // Assign global variable for page handler.
        No2 := LibraryInventory.CreateItemNo();
        Type2 := Type2::Item;

        // 2. Exercise: Create Service Order with Item, Update Quantity to Invoice, Post,
        // open Service Order Statistics Page, Change Total Incl. VAT, and again open Service Order Statistics Page.
        CreateServiceOrderHeader(ServiceOrder, CustomerNo);
        CreateServiceOrderItemLine(ServiceOrder);
        DocumentNo2 := CopyStr(ServiceOrder."No.".Value(), 1, MaxStrLen(DocumentNo2));  // Assign global variable for page handler.
        DocumentType2 := ServiceLine."Document Type"::Order;  // Assign global variable for page handler.
        Commit();
        ServiceOrder.ServItemLines.First();
        ServiceOrder.ServItemLines."Service Lines".Invoke();
        UpdateQuantityToShipLine(DocumentNo2);
        UpdateQuantityToInvoiceLine(DocumentNo2);
        ServiceOrder.Post.Invoke();
        ServiceOrder.ServiceOrderStatistics.Invoke();
        UpdateQuantityToShipLine(DocumentNo2);
        UpdateQuantityToInvoiceLine(DocumentNo2);
        UpdateTotalVAT := true;  // Assign global variable for page handler.
        ServiceOrder.ServiceOrderStatistics.Invoke();

        // 3. Verify: Verify Service Order Statistics Page with details on Page handler.
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerTrue,ServiceLinesPageHandler,CreditLimitLCYPageHandlerNM')]
    [Scope('OnPrem')]
    procedure CreditLimitLCYOnOrderNM()
    var
        Customer: Record Customer;
        ServiceOrder: TestPage "Service Order";
    begin
        // Test creation of Service Order and verify Credit limit on Service Order Statistics Page.

        // 1. Setup: Find VAT Posting Setup, Create Customer with Credit Limit(LCY) and G/L Account.
        Initialize();
        CreateCustomerWithCreditLimit(Customer);
        CreditLimitLCY := Customer."Credit Limit (LCY)";  // Assign global variable for page handler.

        // Assign global variable for page handler.
        No2 := LibraryERM.CreateGLAccountWithSalesSetup();
        Type2 := Type2::"G/L Account";

        // 2. Exercise: Create Service Order with G/L Account and open Service Order Statistics Page.
        CreateServiceOrderHeader(ServiceOrder, Customer."No.");
        CreateServiceOrderItemLine(ServiceOrder);
        Commit();
        ServiceOrder.ServItemLines.First();
        ServiceOrder.ServItemLines."Service Lines".Invoke();
        ServiceOrder.ServiceOrderStatistics.Invoke();

        // 3. Verify: Verify Credit Limit (LCY) in Service Order Statistics Page on Page handler.
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerTrue,QuoteLinesPageHandler,DocumentItemPageHandlerNM')]
    [Scope('OnPrem')]
    procedure QuoteStatisticsItemNM()
    var
        ServiceLine: Record "Service Line";
        ServiceQuote: TestPage "Service Quote";
    begin
        // Test creation of Service Quote with Item and verify Statistics Page.

        // 1. Setup: Find VAT Posting Setup and Create Item.
        Initialize();

        // Assign global variable for page handler.
        No2 := LibraryInventory.CreateItemNo();
        Type2 := Type2::Item;

        // 2. Exercise: Create Service Quote with Item and open Statistics Page.
        CreateServiceQuoteHeader(ServiceQuote, CreateCustomer());
        CreateServiceQuoteItemLine(ServiceQuote);
        DocumentNo2 := CopyStr(ServiceQuote."No.".Value(), 1, MaxStrLen(DocumentNo2));  // Assign global variable for page handler.
        DocumentType2 := ServiceLine."Document Type"::Quote;  // Assign global variable for page handler.
        Commit();
        ServiceQuote.ServItemLine.First();
        ServiceQuote.ServItemLine.ServiceLines.Invoke();
        ServiceQuote.ServiceStatistics.Invoke();

        // 3. Verify: Verify Service Statistics Page with details on Page handler.
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerTrue,QuoteLinesPageHandler,DocumentResourcePageHandlerNM')]
    [Scope('OnPrem')]
    procedure QuoteStatisticsResourceNM()
    var
        ServiceLine: Record "Service Line";
        ServiceQuote: TestPage "Service Quote";
    begin
        // Test creation of Service Quote with Resource and verify Statistics Page.

        // 1. Setup: Find VAT Posting Setup and Create Resource.
        Initialize();

        // Assign global variable for page handler.
        No2 := LibraryResource.CreateResourceNo();
        Type2 := Type2::Resource;

        // 2. Exercise: Create Customer Service Quote with Resource and open Statistics Page.
        CreateServiceQuoteHeader(ServiceQuote, CreateCustomer());
        CreateServiceQuoteItemLine(ServiceQuote);
        DocumentNo2 := CopyStr(ServiceQuote."No.".Value(), 1, MaxStrLen(DocumentNo2));  // Assign global variable for page handler.
        DocumentType2 := ServiceLine."Document Type"::Quote;  // Assign global variable for page handler.
        Commit();
        ServiceQuote.ServItemLine.First();
        ServiceQuote.ServItemLine.ServiceLines.Invoke();
        ServiceQuote.ServiceStatistics.Invoke();

        // 3. Verify: Verify Service Statistics Page with details on Page handler.
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerTrue,QuoteLinesPageHandler,DocumentGLAccountPageHandlerNM')]
    [Scope('OnPrem')]
    procedure QuoteStatisticsGLAccountNM()
    var
        ServiceLine: Record "Service Line";
        ServiceQuote: TestPage "Service Quote";
    begin
        // Test creation of Service Quote with G/L Account and verify Statistics Page.

        // 1. Setup: Find VAT Posting Setup and Create G/L Account.
        Initialize();

        // Assign global variable for page handler.
        No2 := LibraryERM.CreateGLAccountWithSalesSetup();
        Type2 := Type2::"G/L Account";

        // 2. Exercise: Create Customer, Service Quote with G/L Account and open Statistics Page.
        CreateServiceQuoteHeader(ServiceQuote, CreateCustomer());
        CreateServiceQuoteItemLine(ServiceQuote);
        DocumentNo2 := CopyStr(ServiceQuote."No.".Value(), 1, MaxStrLen(DocumentNo2));  // Assign global variable for page handler.
        DocumentType2 := ServiceLine."Document Type"::Quote;  // Assign global variable for page handler.
        Commit();
        ServiceQuote.ServItemLine.First();
        ServiceQuote.ServItemLine.ServiceLines.Invoke();
        ServiceQuote.ServiceStatistics.Invoke();

        // 3. Verify: Verify Service Statistics Page with details on Page handler.
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerTrue,QuoteLinesPageHandler,DocumentGLAccountPageHandlerNM')]
    [Scope('OnPrem')]
    procedure QuoteStatisticsCostNM()
    var
        ServiceLine: Record "Service Line";
        ServiceCost: Record "Service Cost";
        ServiceQuote: TestPage "Service Quote";
    begin
        // Test creation of Service Quote with Cost and verify Statistics Page.

        // 1. Setup: Find VAT Posting Setup and Service Cost.
        Initialize();
        LibraryService.FindServiceCost(ServiceCost);

        // Assign global variable for page handler.
        No2 := ServiceCost.Code;
        Type2 := Type2::Cost;

        // 2. Exercise: Create Customer, Service Quote with Cost and open Statistics Page.
        CreateServiceQuoteHeader(ServiceQuote, CreateCustomer());
        CreateServiceQuoteItemLine(ServiceQuote);
        DocumentNo2 := CopyStr(ServiceQuote."No.".Value(), 1, MaxStrLen(DocumentNo2));  // Assign global variable for page handler.
        DocumentType2 := ServiceLine."Document Type"::Quote;  // Assign global variable for page handler.
        Commit();
        ServiceQuote.ServItemLine.First();
        ServiceQuote.ServItemLine.ServiceLines.Invoke();
        ServiceQuote.ServiceStatistics.Invoke();

        // 3. Verify: Verify Service Statistics Page with details on Page handler.
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerTrue,QuoteLinesMultiplePageHandler,DocumentDiscountPageHandlerNM')]
    [Scope('OnPrem')]
    procedure QuoteWithInvoiceDiscountNM()
    var
        ServiceLine: Record "Service Line";
        ServiceCost: Record "Service Cost";
        ServiceQuote: TestPage "Service Quote";
        CustomerNo: Code[20];
    begin
        // Test creation of Service Quote with multiple lines, Allow Invoice Discount and verify Statistics Page.

        // 1. Setup: Find VAT Posting Setup,Service Cost, Create Customer, Customer Invoice Discount ,Item, Resource and G/L Account.
        Initialize();
        LibraryService.FindServiceCost(ServiceCost);
        CustomerNo := CreateCustomer();
        CreateCustomerInvoiceDiscount(CustomerNo);

        // Assign global variable for page handler.
        ItemNo := LibraryInventory.CreateItemNo();
        ResourceNo := LibraryResource.CreateResourceNo();
        GLAccountNo := LibraryERM.CreateGLAccountWithSalesSetup();
        CostCode := ServiceCost.Code;

        // 2. Exercise: Create Service Quote with multiple lines, Calculate Invoice Discount and open Statistics Page.
        CreateServiceQuoteHeader(ServiceQuote, CustomerNo);
        CreateServiceQuoteItemLine(ServiceQuote);
        DocumentNo2 := CopyStr(ServiceQuote."No.".Value(), 1, MaxStrLen(DocumentNo2));  // Assign global variable for page handler.
        DocumentType2 := ServiceLine."Document Type"::Quote;  // Assign global variable for page handler.
        Commit();
        ServiceQuote.ServItemLine.First();
        ServiceQuote.ServItemLine.ServiceLines.Invoke();
        ServiceQuote.ServiceStatistics.Invoke();

        // 3. Verify: Verify Service Statistics Page with details on Page handler.
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerTrue,QuoteLinesMultiplePageHandler,DocumentWithVATPageHandlerNM')]
    [Scope('OnPrem')]
    procedure QuoteWithPriceIncludingVATNM()
    var
        ServiceLine: Record "Service Line";
        ServiceCost: Record "Service Cost";
        ServiceQuote: TestPage "Service Quote";
    begin
        // Test creation of Service Quote with multiple lines, Price Including Vat and verify Statistics page.

        // 1. Setup: Find VAT Posting Setup, Service Cost, Create Item, Resource and G/L Account.
        Initialize();
        LibraryService.FindServiceCost(ServiceCost);

        // Assign global variable for page handler.
        ItemNo := LibraryInventory.CreateItemNo();
        ResourceNo := LibraryResource.CreateResourceNo();
        GLAccountNo := LibraryERM.CreateGLAccountWithSalesSetup();
        CostCode := ServiceCost.Code;

        // 2. Exercise: Create Service Quote with Prices Including VAT as True,multiple lines,
        // in lines Allow Invoice Discount as False and open Statistics Page.
        CreateServiceQuoteHeader(ServiceQuote, CreateCustomer());
        ServiceQuote."Prices Including VAT".SetValue(true);
        CreateServiceQuoteItemLine(ServiceQuote);
        DocumentNo2 := CopyStr(ServiceQuote."No.".Value(), 1, MaxStrLen(DocumentNo2));  // Assign global variable for page handler.
        DocumentType2 := ServiceLine."Document Type"::Quote;  // Assign global variable for page handler.
        Commit();
        ServiceQuote.ServItemLine.First();
        ServiceQuote.ServItemLine.ServiceLines.Invoke();
        LineWithoutAllowInvoiceDisc(ServiceLine."Document Type"::Quote, CopyStr(ServiceQuote."No.".Value(), 1, MaxStrLen(DocumentNo2)));
        ServiceQuote.ServiceStatistics.Invoke();

        // 3. Verify: Verify Service Statistics Page with details on Page handler.
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerTrue,QuoteLinesPageHandler,ChangeDiscountPageHandlerNM')]
    [Scope('OnPrem')]
    procedure ChangeDiscountAmountQuoteNM()
    var
        ServiceLine: Record "Service Line";
        ServiceQuote: TestPage "Service Quote";
        CustomerNo: Code[20];
    begin
        // Test creation of Service Quote with Allow Invoice Discount and change Invoice Discount Amount on Statistics Page.

        // 1. Setup: Find VAT Posting Setup, Create Customer, Customer Invoice Discount and Item.
        Initialize();
        CustomerNo := CreateCustomer();
        CreateCustomerInvoiceDiscount(CustomerNo);

        // Assign global variable for page handler.
        No2 := LibraryInventory.CreateItemNo();
        Type2 := Type2::Item;

        // 2. Exercise: Create Service Quote, Calculate Invoice Discount, open Statistics Page, change
        // Invoice Discount Amount and again open Statistics Page.
        CreateServiceQuoteHeader(ServiceQuote, CustomerNo);
        CreateServiceQuoteItemLine(ServiceQuote);
        DocumentNo2 := CopyStr(ServiceQuote."No.".Value(), 1, MaxStrLen(DocumentNo2));  // Assign global variable for page handler.
        DocumentType2 := ServiceLine."Document Type"::Quote;  // Assign global variable for page handler.
        Commit();
        ServiceQuote.ServItemLine.First();
        ServiceQuote.ServItemLine.ServiceLines.Invoke();
        ServiceQuote.ServiceStatistics.Invoke();
        UpdateDiscountAmount := true;  // Assign global variable for page handler.
        ServiceQuote.ServiceStatistics.Invoke();

        // 3. Verify: Verify Service Statistics Page with details on Page handler.
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerTrue,QuoteLinesPageHandler,ChangeTotalVATPageHandlerNM')]
    [Scope('OnPrem')]
    procedure ChangeTotalVATQuoteNM()
    var
        ServiceLine: Record "Service Line";
        ServiceQuote: TestPage "Service Quote";
        CustomerNo: Code[20];
    begin
        // Test creation of Service Quote with Allow Invoice Discount and change Total Incl. VAT on Statistics Page.

        // 1. Setup: Find VAT Posting Setup, Create Customer, Customer Invoice Discount and Item.
        Initialize();
        CustomerNo := CreateCustomer();
        CreateCustomerInvoiceDiscount(CustomerNo);

        // Assign global variable for page handler.
        No2 := LibraryInventory.CreateItemNo();
        Type2 := Type2::Item;

        // 2. Exercise: Create Service Quote, Calculate Invoice Discount , open Statistics Page, change
        // Total Incl. VAT and again open Statistics Page.
        CreateServiceQuoteHeader(ServiceQuote, CustomerNo);
        CreateServiceQuoteItemLine(ServiceQuote);
        DocumentNo2 := CopyStr(ServiceQuote."No.".Value(), 1, MaxStrLen(DocumentNo2));  // Assign global variable for page handler.
        DocumentType2 := ServiceLine."Document Type"::Quote;  // Assign global variable for page handler.
        Commit();
        ServiceQuote.ServItemLine.First();
        ServiceQuote.ServItemLine.ServiceLines.Invoke();
        ServiceQuote.ServiceStatistics.Invoke();
        UpdateTotalVAT := true;  // Assign global variable for page handler.
        ServiceQuote.ServiceStatistics.Invoke();

        // 3. Verify: Verify Service Order Statistics Page with details on Page handler.
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerTrue,QuoteLinesPageHandler,DocumentCreditLimitPageHandlerNM')]
    [Scope('OnPrem')]
    procedure CreditLimitLCYOnQuoteNM()
    var
        Customer: Record Customer;
        ServiceQuote: TestPage "Service Quote";
    begin
        // Test creation of Service Quote and verify Credit limit on Statistics Page.

        // 1. Setup: Find VAT Posting Setup, Create Customer with Credit Limit(LCY) and G/L Account.
        Initialize();
        CreateCustomerWithCreditLimit(Customer);
        CreditLimitLCY := Customer."Credit Limit (LCY)";  // Assign global variable for page handler.

        // Assign global variable for page handler.
        No2 := LibraryERM.CreateGLAccountWithSalesSetup();
        Type2 := Type2::"G/L Account";

        // 2. Exercise: Create Service Quote with G/L Account and open Statistics Page.
        CreateServiceQuoteHeader(ServiceQuote, Customer."No.");
        CreateServiceQuoteItemLine(ServiceQuote);
        Commit();
        ServiceQuote.ServItemLine.First();
        ServiceQuote.ServItemLine.ServiceLines.Invoke();
        ServiceQuote.ServiceStatistics.Invoke();

        // 3. Verify: Verify Credit Limit (LCY) in Service Statistics Page on Page handler.
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerTrue,ServiceLinesPageHandler,ShipAndInvoiceStrMenuHandler')]
    [Scope('OnPrem')]
    procedure ServiceShipmentStatisticsNM()
    var
        ServiceShipmentLine: Record "Service Shipment Line";
        ServiceOrder: TestPage "Service Order";
        PostedServiceShipment: TestPage "Posted Service Shipment";
        ServiceShipmentStatisticsTestPage: TestPage "Service Shipment Statistics";
        DocumentNo: Code[20];
    begin
        // Test creation of Service Order with Item, post Service Order and verify Service Shipment Statistics Page.

        // 1. Setup: Update Stockout Warning on Sales & Receivables Setup, Find VAT Posting Setup and Create Item.
        Initialize();

        // Assign global variable for page handler.
        No2 := LibraryInventory.CreateItemNo();
        Type2 := Type2::Item;

        // 2. Exercise: Create Customer, Service Order with Item, Post, Find Posted Service Shipment and open Statistics.
        CreateServiceOrderHeader(ServiceOrder, CreateCustomer());
        CreateServiceOrderItemLine(ServiceOrder);
        DocumentNo := CopyStr(ServiceOrder."No.".Value(), 1, MaxStrLen(DocumentNo));
        Commit();
        ServiceOrder.ServItemLines.First();
        ServiceOrder.ServItemLines."Service Lines".Invoke();
        LibrarySales.DisableConfirmOnPostingDoc();
        ServiceOrder.Post.Invoke();

        PostedServiceShipment.OpenView();
        PostedServiceShipment.FILTER.SetFilter("No.", FindServiceShipmentHeader(DocumentNo));
        ServiceShipmentStatisticsTestPage.Trap();
        PostedServiceShipment."ServiceS&tatistics".Invoke();

        // 3. Verify: Verify Quantity on Service Shipment Statistics Page.
        ServiceShipmentLine.SetRange("Document No.", PostedServiceShipment."No.".Value);
        ServiceShipmentLine.FindFirst();
        ServiceShipmentStatisticsTestPage.LineQty.AssertEquals(ServiceShipmentLine.Quantity);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure PostedInvoiceStatisticsNM()
    var
        ServiceLine: Record "Service Line";
        ServiceInvoiceLine: Record "Service Invoice Line";
        ServiceInvoice: TestPage "Service Invoice";
        PostedServiceInvoice: TestPage "Posted Service Invoice";
        ServiceInvoiceStatistics: TestPage "Service Invoice Statistics";
        DocumentNo: Code[20];
    begin
        // Test creation of Service Invoice with Item, post Service Invoice and verify Service Invoice Statistics Page.

        // 1. Setup: Update Stockout Warning on Sales & Receivables Setup and Find VAT Posting Setup.
        Initialize();

        // 2. Exercise: Create Customer, Item, Service Invoice with Item, Find Posted Service Invoice and  open Statistics Page.
        CreateServiceInvoiceHeader(ServiceInvoice, CreateCustomer());
        DocumentNo := CopyStr(ServiceInvoice."No.".Value(), 1, MaxStrLen(DocumentNo));
        CreateServiceInvoiceLine(ServiceInvoice, ServiceLine.Type::Item, LibraryInventory.CreateItemNo());
        PostServiceInvoice(ServiceInvoice);

        PostedServiceInvoice.OpenView();
        PostedServiceInvoice.FILTER.SetFilter("No.", FindServiceInvoiceHeader(DocumentNo));
        ServiceInvoiceStatistics.Trap();
        PostedServiceInvoice.ServiceStatistics.Invoke();

        // 3. Verify: Verify Service Invoice Statistics Page with details.
        ServiceInvoiceLine.SetRange("Document No.", PostedServiceInvoice."No.".Value);
        ServiceInvoiceLine.FindFirst();

        ServiceInvoiceStatistics.Amount.AssertEquals(ServiceInvoiceLine.Amount);
        ServiceInvoiceStatistics.VATAmount.AssertEquals(ServiceInvoiceLine."Amount Including VAT" - ServiceInvoiceLine.Amount);
        ServiceInvoiceStatistics.Subform.First();
        ServiceInvoiceStatistics.Subform."VAT Amount".AssertEquals(
          ServiceInvoiceLine."Amount Including VAT" - ServiceInvoiceLine.Amount);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure CreditLimitLCYOnPostedInvoiceNM()
    var
        ServiceLine: Record "Service Line";
        Customer: Record Customer;
        ServiceInvoice: TestPage "Service Invoice";
        PostedServiceInvoice: TestPage "Posted Service Invoice";
        ServiceInvoiceStatistics: TestPage "Service Invoice Statistics";
        DocumentNo: Code[20];
    begin
        // Test creation of Service Invoice, post Service Invoice and verify Credit limit on Service Invoice Statistics Page.

        // 1. Setup: Update Stockout Warning on Sales & Receivables Setup, Find VAT Posting Setup and Create Customer with Credit Limit.
        Initialize();
        CreateCustomerWithCreditLimit(Customer);

        // 2. Exercise: Create Service Invoice with Item, post,Find Posted Service Invoice and open Statistic Page.
        CreateServiceInvoiceHeader(ServiceInvoice, Customer."No.");
        DocumentNo := CopyStr(ServiceInvoice."No.".Value(), 1, MaxStrLen(DocumentNo));
        CreateServiceInvoiceLine(ServiceInvoice, ServiceLine.Type::Item, LibraryInventory.CreateItemNo());
        PostServiceInvoice(ServiceInvoice);

        PostedServiceInvoice.OpenView();
        PostedServiceInvoice.FILTER.SetFilter("No.", FindServiceInvoiceHeader(DocumentNo));
        ServiceInvoiceStatistics.Trap();
        PostedServiceInvoice.ServiceStatistics.Invoke();

        // 3. Verify: Verify Credit Limit (LCY) on Service Invoice Statistics Page.
        ServiceInvoiceStatistics.CreditLimitLCY.AssertEquals(Customer."Credit Limit (LCY)");
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerTrue')]
    [Scope('OnPrem')]
    procedure PostedCreditMemoStatisticsNM()
    var
        ServiceLine: Record "Service Line";
        ServiceCrMemoLine: Record "Service Cr.Memo Line";
        ServiceCreditMemo: TestPage "Service Credit Memo";
        PostedServiceCreditMemo: TestPage "Posted Service Credit Memo";
        ServiceCreditMemoStatistics: TestPage "Service Credit Memo Statistics";
        DocumentNo: Code[20];
    begin
        // Test creation of Service Credit Memo with Item, post Service Credit Memo and verify Service Credit Memo Statistics Page.

        // 1. Setup: Find VAT Posting Setup.
        Initialize();

        // 2. Exercise: Create Customer,Item,Service Credit Memo with Item, post, Find Posted Service Credit Memo and open Statistics Page.
        CreateServiceCreditMemoHeader(ServiceCreditMemo, CreateCustomer());
        DocumentNo := CopyStr(ServiceCreditMemo."No.".Value(), 1, MaxStrLen(DocumentNo));
        CreateServiceCreditMemoLine(ServiceCreditMemo, ServiceLine.Type::Item, LibraryInventory.CreateItemNo());
        LibrarySales.DisableConfirmOnPostingDoc();
        ServiceCreditMemo.Post.Invoke();

        PostedServiceCreditMemo.OpenView();
        PostedServiceCreditMemo.FILTER.SetFilter("No.", FindServiceCreditMemoHeader(DocumentNo));
        ServiceCreditMemoStatistics.Trap();
        PostedServiceCreditMemo.ServiceStatistics.Invoke();

        // 3. Verify: Verify Service Credit Memo Statistics Page with details.
        ServiceCrMemoLine.SetRange("Document No.", PostedServiceCreditMemo."No.".Value);
        ServiceCrMemoLine.FindFirst();
        ServiceCreditMemoStatistics.Amount.AssertEquals(ServiceCrMemoLine.Amount);
        ServiceCreditMemoStatistics.VATAmount.AssertEquals(ServiceCrMemoLine."Amount Including VAT" - ServiceCrMemoLine.Amount);
        ServiceCreditMemoStatistics.Subform.First();
        ServiceCreditMemoStatistics.Subform."VAT Amount".AssertEquals(
          ServiceCrMemoLine."Amount Including VAT" - ServiceCrMemoLine.Amount);
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerTrue')]
    [Scope('OnPrem')]
    procedure CreditLimitLCYOnPostedMemoNM()
    var
        ServiceLine: Record "Service Line";
        Customer: Record Customer;
        ServiceCreditMemo: TestPage "Service Credit Memo";
        PostedServiceCreditMemo: TestPage "Posted Service Credit Memo";
        ServiceCreditMemoStatistics: TestPage "Service Credit Memo Statistics";
        DocumentNo: Code[20];
    begin
        // Test creation of Service Credit Memo, post Service Credit Memo and verify Credit limit on Service Credit Memo Statistics Page.

        // 1. Setup: Find VAT Posting Setup and Create Customer with Credit Limit.
        Initialize();
        CreateCustomerWithCreditLimit(Customer);

        // 2. Exercise: Create Item, Service Credit Memo with Item, post,Find Posted Service Credit Memo and open Statistics Page.
        CreateServiceCreditMemoHeader(ServiceCreditMemo, Customer."No.");
        DocumentNo := CopyStr(ServiceCreditMemo."No.".Value(), 1, MaxStrLen(DocumentNo));
        CreateServiceCreditMemoLine(ServiceCreditMemo, ServiceLine.Type::Item, LibraryInventory.CreateItemNo());
        LibrarySales.DisableConfirmOnPostingDoc();
        ServiceCreditMemo.Post.Invoke();

        PostedServiceCreditMemo.OpenView();
        PostedServiceCreditMemo.FILTER.SetFilter("No.", FindServiceCreditMemoHeader(DocumentNo));
        ServiceCreditMemoStatistics.Trap();
        PostedServiceCreditMemo.ServiceStatistics.Invoke();

        // 3. Verify: Verify Credit Limit (LCY) on Service Credit Memo Statistics Page.
        ServiceCreditMemoStatistics.CreditLimitLCY.AssertEquals(Customer."Credit Limit (LCY)");
    end;

    [Test]
    [HandlerFunctions('ServiceOrderStatNegativeProfitPageHandlerNM')]
    [Scope('OnPrem')]
    procedure OrderStatisticsNegativeProfitNM()
    var
        ServiceLine: Record "Service Line";
        ServiceHeader: Record "Service Header";
        Item: Record Item;
        ServiceOrder: TestPage "Service Order";
        ProfitValue: Decimal;
        ProfitPct: Decimal;
        AmountRoundingPrecision: Decimal;
    begin
        // [FEATURE] [Service Order Statistics]
        // [SCENARIO 319397] Profit fields are filleed in correctly when Unit Price is less than Unit cost in Service Lines
        Initialize();

        // [GIVEN] Item "X" with Unit Cost = 100
        LibraryInventory.CreateItem(Item);
        Item.Validate("Unit Cost", LibraryRandom.RandDecInRange(10, 100, 2));
        Item.Modify(true);

        // [GIVEN] Service Order with Service Line for "X" priced at 10
        LibraryService.CreateServiceHeader(ServiceHeader, ServiceHeader."Document Type"::Order, CreateCustomer());
        LibraryService.CreateServiceLineWithQuantity(
          ServiceLine, ServiceHeader, ServiceLine.Type::Item, Item."No.", LibraryRandom.RandInt(10));
        ServiceLine.Validate("Unit Price", LibraryRandom.RandDec(10, 2));
        ServiceLine.Modify(true);

        // [WHEN] Open Service Order Statistics page
        ServiceOrder.OpenEdit();
        ServiceOrder.FILTER.SetFilter("No.", ServiceHeader."No.");
        ServiceOrder.ServiceOrderStatistics.Invoke();

        // [THEN] Validate Original Profit (LCY), Original Profit %, Adjusted Profit (LCY), Adjusted Profit %
        AmountRoundingPrecision := 10 * GetAmountRoundingPrecision();
        ProfitValue := ServiceLine.Amount - ServiceLine."Unit Cost (LCY)" * ServiceLine.Quantity;
        ProfitPct := Round(ProfitValue / ServiceLine.Amount * 100, AmountRoundingPrecision);

        Assert.AreNearlyEqual(ProfitValue, LibraryVariableStorage.DequeueDecimal(), AmountRoundingPrecision,
          StrSubstNo(OrigProfitLCYErr, ServiceLine."Document No."));
        Assert.AreNearlyEqual(ProfitPct, LibraryVariableStorage.DequeueDecimal(), AmountRoundingPrecision,
          StrSubstNo(OrigProfitPctErr, ServiceLine."Document No."));
        Assert.AreEqual(ProfitValue, LibraryVariableStorage.DequeueDecimal(), AdjProfitLCYErr);
        Assert.AreEqual(ProfitPct, LibraryVariableStorage.DequeueDecimal(), AdjProfitPctErr);
        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    [Scope('OnPrem')]
    procedure InvDiscAmtAppliedOnPostedServInvWhenCalcInvDiscEnabled()
    var
        Customer: Record Customer;
        CustInvoiceDisc: Record "Cust. Invoice Disc.";
        Item: Record Item;
        ServiceHeader: Record "Service Header";
        ServiceInvoiceLine: Record "Service Invoice Line";
        ServiceLine: Record "Service Line";
        ServiceMgtSetup: Record "Service Mgt. Setup";
        GenPostingSetup: Record "General Posting Setup";
        ServiceCalcDiscount: Codeunit "Service-Calc. Discount";
        NotificationLifecycleMgt: Codeunit "Notification Lifecycle Mgt.";
        ExpectedInvDiscountAmount: Decimal;
        PostedInvoiceNo: Code[20];
    begin
        // [FEATURE] [AI test]
        // [SCENARIO 626466] Invoice Discount Amount is calculated from Customer Invoice Discount setup and applied to Posted Service Invoice when Calc. Inv. Discount is enabled
        Initialize();

        // [GIVEN] Sales & Receivables Setup "Calc. Inv. Discount" = TRUE
        LibrarySales.SetCalcInvDiscount(true);

        // [GIVEN] Customer "C" with Cust. Invoice Disc. record "Discount %" = X
        LibrarySales.CreateCustomer(Customer);
        LibraryERM.CreateInvDiscForCustomer(CustInvoiceDisc, Customer."No.", '', 0);
        CustInvoiceDisc.Validate("Discount %", LibraryRandom.RandDecInRange(5, 15, 2));
        CustInvoiceDisc.Modify(true);

        // [GIVEN] Item "I"
        LibraryInventory.CreateItem(Item);

        // [GIVEN] Service Order "SO" with Service Line for Item "I"
        ServiceMgtSetup.Get();
        ServiceMgtSetup.Validate("Link Service to Service Item", false);
        ServiceMgtSetup.Modify(true);
        LibraryService.CreateServiceHeader(ServiceHeader, ServiceHeader."Document Type"::Order, Customer."No.");
        LibraryService.CreateServiceLineWithQuantity(
            ServiceLine, ServiceHeader, ServiceLine.Type::Item, Item."No.", LibraryRandom.RandIntInRange(5, 10));
        ServiceLine.Validate("Unit Price", LibraryRandom.RandDecInRange(100, 200, 2));
        ServiceLine.Modify(true);

        // [WHEN] Run Service-Calc. Discount (simulates closing Statistics page)
        ServiceCalcDiscount.Run(ServiceLine);
        ServiceLine.Get(ServiceLine."Document Type", ServiceLine."Document No.", ServiceLine."Line No.");
        ExpectedInvDiscountAmount := Round(ServiceLine."Line Amount" * CustInvoiceDisc."Discount %" / 100);

        // [GIVEN] Store the Service Order Amount Including VAT before posting
        ServiceHeader.CalcFields("Amount Including VAT");
        if GenPostingSetup.Get(ServiceLine."Gen. Bus. Posting Group", ServiceLine."Gen. Prod. Posting Group") then begin
            GenPostingSetup.Validate("Sales Inv. Disc. Account", LibraryERM.CreateGLAccountNo());
            GenPostingSetup.Modify(true);
        end;

        // [WHEN] Post Service Order (Ship and Invoice)
        LibraryService.PostServiceOrder(ServiceHeader, true, false, true);

        // [THEN] Posted Service Invoice Line has the Invoice Discount Amount
        PostedInvoiceNo := FindServiceInvoiceHeaderByOrderNo(ServiceHeader."No.");
        ServiceInvoiceLine.SetRange("Document No.", PostedInvoiceNo);
        ServiceInvoiceLine.FindFirst();
        Assert.AreEqual(
            ExpectedInvDiscountAmount,
            ServiceInvoiceLine."Inv. Discount Amount",
            InvDiscountAmountErr);
        NotificationLifecycleMgt.RecallAllNotifications();
    end;

    local procedure Initialize()
    begin
        LibraryTestInitialize.OnTestInitialize(CODEUNIT::"Service Statistics");
        InitVariables();
        LibrarySetupStorage.Restore();

        if isInitialized then
            exit;
        LibraryTestInitialize.OnBeforeTestSuiteInitialize(CODEUNIT::"Service Statistics");

        LibraryService.SetupServiceMgtNoSeries();
        LibraryERMCountryData.UpdateSalesReceivablesSetup();
        LibraryERMCountryData.UpdateGeneralPostingSetup();
        LibraryERMCountryData.UpdateGeneralLedgerSetup();
        LibrarySales.SetStockoutWarning(false);

        LibrarySetupStorage.Save(DATABASE::"Sales & Receivables Setup");

        isInitialized := true;
        Commit();
        LibraryTestInitialize.OnAfterTestSuiteInitialize(CODEUNIT::"Service Statistics");
    end;

    local procedure CreateCustomer(): Code[20]
    begin
        exit(LibrarySales.CreateCustomerNo());
    end;

    local procedure CreateCustomerInvoiceDiscount(CustomerNo: Code[20])
    var
        CustInvoiceDisc: Record "Cust. Invoice Disc.";
    begin
        LibraryERM.CreateInvDiscForCustomer(CustInvoiceDisc, CustomerNo, '', 0);  // Set Zero for Charge Amount.
        CustInvoiceDisc.Validate("Discount %", LibraryRandom.RandDec(50, 2));  // Take Random Discount.
        CustInvoiceDisc.Modify(true);
    end;

    local procedure CreateCustomerWithCreditLimit(var Customer: Record Customer)
    begin
        LibrarySales.CreateCustomer(Customer);
        Customer.Validate("Credit Limit (LCY)", LibraryRandom.RandDec(100, 2)); // Take Random Credit Limit (LCY).
        Customer.Modify(true);
    end;

    local procedure CreateServiceCreditMemoHeader(var ServiceCreditMemo: TestPage "Service Credit Memo"; CustomerNo: Code[20])
    var
        ServiceHeader: Record "Service Header";
        ServiceCreditMemoNo: Code[20];
    begin
        ServiceCreditMemoNo := LibraryService.CreateServiceCreditMemoHeaderUsingPage();
        Commit();

        Clear(ServiceCreditMemo);
        ServiceCreditMemo.OpenEdit();
        ServiceCreditMemo.FILTER.SetFilter("Document Type", Format(ServiceHeader."Document Type"::"Credit Memo"));
        ServiceCreditMemo.FILTER.SetFilter("No.", ServiceCreditMemoNo);
        ServiceCreditMemo."Customer No.".SetValue(CustomerNo);
    end;

    local procedure CreateServiceCreditMemoLine(var ServiceCreditMemo: TestPage "Service Credit Memo"; Type: Enum "Service Line Type"; No: Code[20])
    begin
        ServiceCreditMemo.ServLines.Type.SetValue(Type);
        ServiceCreditMemo.ServLines."No.".SetValue(No);

        // Take Random Quantity and Unit Price.
        ServiceCreditMemo.ServLines.Quantity.SetValue(LibraryRandom.RandDec(10, 2));
        ServiceCreditMemo.ServLines."Unit Price".SetValue(LibraryRandom.RandDec(100, 2));
        ServiceCreditMemo.ServLines.New();
    end;

    local procedure CreateServiceLine(var ServiceLines: TestPage "Service Lines"; Type: Option; No: Code[20])
    begin
        ServiceLines.Type.SetValue(Type);
        ServiceLines."No.".SetValue(No);

        // Take Random Quantity and Unit Price.
        ServiceLines.Quantity.SetValue(2 * LibraryRandom.RandDec(10, 2));
        ServiceLines."Unit Price".SetValue(LibraryRandom.RandDec(100, 2));
        ServiceLines.New();
    end;

    local procedure CreateServiceInvoiceHeader(var ServiceInvoice: TestPage "Service Invoice"; CustomerNo: Code[20])
    var
        ServiceHeader: Record "Service Header";
        ServiceInvoiceNo: Code[20];
    begin
        ServiceInvoice.OpenNew();
        ServiceInvoice."Customer No.".Activate();
        ServiceInvoiceNo := CopyStr(ServiceInvoice."No.".Value(), 1, MaxStrLen(ServiceInvoiceNo));
        ServiceInvoice.OK().Invoke();
        Commit();

        Clear(ServiceInvoice);
        ServiceInvoice.OpenEdit();
        ServiceInvoice.FILTER.SetFilter("Document Type", Format(ServiceHeader."Document Type"::Invoice));
        ServiceInvoice.FILTER.SetFilter("No.", ServiceInvoiceNo);
        ServiceInvoice."Customer No.".SetValue(CustomerNo);
    end;

    local procedure CreateServiceInvoiceLine(var ServiceInvoice: TestPage "Service Invoice"; Type: Enum "Service Line Type"; No: Code[20])
    begin
        ServiceInvoice.ServLines.Type.SetValue(Type);
        ServiceInvoice.ServLines."No.".SetValue(No);

        // Take Random Quantity and Unit Price.
        ServiceInvoice.ServLines.Quantity.SetValue(LibraryRandom.RandDec(10, 2));
        ServiceInvoice.ServLines."Unit Price".SetValue(LibraryRandom.RandDec(100, 2));
        ServiceInvoice.ServLines.New();
    end;

    local procedure CreateServiceOrderHeader(var ServiceOrder: TestPage "Service Order"; CustomerNo: Code[20])
    var
        ServiceHeader: Record "Service Header";
        ServiceOrderNo: Code[20];
    begin
        ServiceOrderNo := LibraryService.CreateServiceOrderHeaderUsingPage();
        Commit();

        Clear(ServiceOrder);
        ServiceOrder.OpenEdit();
        ServiceOrder.FILTER.SetFilter("Document Type", Format(ServiceHeader."Document Type"::Order));
        ServiceOrder.FILTER.SetFilter("No.", ServiceOrderNo);
        ServiceOrder."Customer No.".SetValue(CustomerNo);
    end;

    local procedure CreateServiceOrderItemLine(var ServiceOrder: TestPage "Service Order")
    begin
        ServiceOrder.ServItemLines.Description.SetValue(ServiceOrder."No.".Value);
        ServiceOrder.ServItemLines.New();
    end;

    local procedure CreateServiceQuoteHeader(var ServiceQuote: TestPage "Service Quote"; CustomerNo: Code[20])
    var
        ServiceHeader: Record "Service Header";
        ServiceQuoteNo: Code[20];
    begin
        ServiceQuote.OpenNew();
        ServiceQuote."Customer No.".Activate();
        ServiceQuoteNo := CopyStr(ServiceQuote."No.".Value(), 1, MaxStrLen(ServiceQuoteNo));
        ServiceQuote.OK().Invoke();
        Commit();

        Clear(ServiceQuote);
        ServiceQuote.OpenEdit();
        ServiceQuote.FILTER.SetFilter("Document Type", Format(ServiceHeader."Document Type"::Quote));
        ServiceQuote.FILTER.SetFilter("No.", ServiceQuoteNo);
        ServiceQuote."Customer No.".SetValue(CustomerNo);
    end;

    local procedure CreateServiceQuoteItemLine(var ServiceQuote: TestPage "Service Quote")
    begin
        ServiceQuote.ServItemLine.Description.SetValue(ServiceQuote."No.".Value);
        ServiceQuote.ServItemLine.New();
    end;

    local procedure CreateServiceQuoteLine(var ServiceQuoteLines: TestPage "Service Quote Lines"; Type: Option; No: Code[20])
    begin
        ServiceQuoteLines.Type.SetValue(Type);
        ServiceQuoteLines."No.".SetValue(No);

        // Take Random Quantity and Unit Price.
        ServiceQuoteLines.Quantity.SetValue(LibraryRandom.RandDec(10, 2));
        ServiceQuoteLines."Unit Price".SetValue(LibraryRandom.RandDec(100, 2));
        ServiceQuoteLines.New();
    end;

    local procedure CreateAndPostServiceOrderWithInvoiceDiscountAmountNM(CustomerNo: Code[20]; var InvoiceDiscountAmount: Decimal)
    var
        ServiceLine: Record "Service Line";
        ServiceOrder: TestPage "Service Order";
    begin
        CreateServiceOrderHeader(ServiceOrder, CustomerNo);
        CreateServiceOrderItemLine(ServiceOrder);
        DocumentNo2 := CopyStr(ServiceOrder."No.".Value(), 1, MaxStrLen(DocumentNo2));  // Assign global variable for page handler.
        DocumentType2 := ServiceLine."Document Type"::Order;  // Assign global variable for page handler.
        Commit();
        ServiceOrder.ServItemLines.First();
        ServiceOrder.ServItemLines."Service Lines".Invoke();
        ServiceOrder.ServiceOrderStatistics.Invoke();
        FindServiceLine(ServiceLine, DocumentType2, DocumentNo2);
        InvoiceDiscountAmount := ServiceLine."Inv. Discount Amount";
        ServiceOrder.Post.Invoke();
    end;

    local procedure FindServiceLine(var ServiceLine: Record "Service Line"; DocumentType: Enum "Service Document Type"; DocumentNo: Code[20])
    begin
        ServiceLine.SetRange("Document Type", DocumentType);
        ServiceLine.SetRange("Document No.", DocumentNo);
        ServiceLine.FindSet();
    end;

    local procedure FilterServiceLine(var ServiceLine: Record "Service Line"; DocumentType: Enum "Service Document Type"; DocumentNo: Code[20])
    begin
        ServiceLine.SetRange("Document Type", DocumentType);
        ServiceLine.SetRange("Document No.", DocumentNo);
    end;

    local procedure FindServiceCreditMemoHeader(PreAssignedNo: Code[20]): Code[20]
    var
        ServiceCrMemoHeader: Record "Service Cr.Memo Header";
    begin
        ServiceCrMemoHeader.SetRange("Pre-Assigned No.", PreAssignedNo);
        ServiceCrMemoHeader.FindFirst();
        exit(ServiceCrMemoHeader."No.");
    end;

    local procedure FindServiceShipmentHeader(OrderNo: Code[20]): Code[20]
    var
        ServiceShipmentHeader: Record "Service Shipment Header";
    begin
        ServiceShipmentHeader.SetRange("Order No.", OrderNo);
        ServiceShipmentHeader.FindFirst();
        exit(ServiceShipmentHeader."No.");
    end;

    local procedure FindServiceInvoiceHeader(PreAssignedNo: Code[20]): Code[20]
    var
        ServiceInvoiceHeader: Record "Service Invoice Header";
    begin
        if ServiceInvoiceHeader.FindSet() then
            repeat
                if ServiceInvoiceHeader."Pre-Assigned No." = PreAssignedNo then
                    exit(ServiceInvoiceHeader."No.");
            until ServiceInvoiceHeader.Next() = 0;
        exit('');
    end;

    local procedure GetAmountRoundingPrecision(): Decimal
    var
        GeneralLedgerSetup: Record "General Ledger Setup";
    begin
        GeneralLedgerSetup.Get();
        exit(GeneralLedgerSetup."Amount Rounding Precision");
    end;

    local procedure InitVariables()
    begin
        Clear(Type2);
        Clear(DocumentType2);
        No2 := '';
        ItemNo := '';
        GLAccountNo := '';
        ResourceNo := '';
        CostCode := '';
        DocumentNo2 := '';
        CreditLimitLCY := 0;
        UpdateDiscountAmount := false;
        UpdateTotalVAT := false;
    end;

    local procedure LineWithoutAllowInvoiceDisc(DocumentType: Enum "Service Document Type"; DocumentNo: Code[20])
    var
        ServiceLine: Record "Service Line";
    begin
        FindServiceLine(ServiceLine, DocumentType, DocumentNo);
        repeat
            ServiceLine.Validate("Allow Invoice Disc.", false);
            ServiceLine.Modify(true);
        until ServiceLine.Next() = 0;
    end;

    local procedure PostServiceInvoice(ServiceInvoice: TestPage "Service Invoice")
    var
        ServiceHeader: Record "Service Header";
        Ship: Boolean;
        Consume: Boolean;
        Invoice: Boolean;
    begin
        ServiceHeader.Get(ServiceHeader."Document Type"::Invoice, ServiceInvoice."No.".Value);
        Ship := false;
        Consume := false;
        Invoice := false;
        LibraryService.PostServiceOrder(ServiceHeader, Ship, Consume, Invoice);
    end;

    local procedure UpdateDiscountAmountOrder(ServiceOrderStatistics: TestPage "Service Order Statistics")
    var
        InvoiceDiscountAmount: Decimal;
    begin
        Evaluate(InvoiceDiscountAmount, ServiceOrderStatistics."Inv. Discount Amount_General".Value);

        // Take Random for Invoice Discount Amount.
        ServiceOrderStatistics."Inv. Discount Amount_General".SetValue(
          InvoiceDiscountAmount + LibraryRandom.RandDec(5, 2));
    end;

    local procedure UpdateDiscountAmountStatistics(ServiceStatistics: TestPage "Service Statistics")
    var
        InvoiceDiscountAmount: Decimal;
    begin
        Evaluate(InvoiceDiscountAmount, ServiceStatistics."Inv. Discount Amount_General".Value);

        // Take Random for Invoice Discount Amount.
        ServiceStatistics."Inv. Discount Amount_General".SetValue(
          InvoiceDiscountAmount + LibraryRandom.RandDec(5, 2));
    end;

    local procedure UpdateQuantityToShipLine(DocumentNo: Code[20])
    var
        ServiceLine: Record "Service Line";
    begin
        FindServiceLine(ServiceLine, ServiceLine."Document Type"::Order, DocumentNo);
        ServiceLine.Validate("Qty. to Ship", ServiceLine.Quantity / 2);  // Dividing by 2 to take partial Qty. to Ship.
        ServiceLine.Modify(true);
    end;

    local procedure UpdateQuantityToInvoiceLine(DocumentNo: Code[20])
    var
        ServiceLine: Record "Service Line";
    begin
        FindServiceLine(ServiceLine, ServiceLine."Document Type"::Order, DocumentNo);
        ServiceLine.Validate("Qty. to Invoice", ServiceLine.Quantity / 2);  // Dividing by 2 to take partial Qty. to Invoice.
        ServiceLine.Modify(true);
    end;

    local procedure UpdateTotalVATOrderStatistics(ServiceOrderStatistics: TestPage "Service Order Statistics")
    var
        TotalInclVAT: Decimal;
    begin
        Evaluate(TotalInclVAT, ServiceOrderStatistics."Total Incl. VAT_General".Value);

        // Take Random for Total Incl. VAT.
        ServiceOrderStatistics."Total Incl. VAT_General".SetValue(TotalInclVAT + LibraryRandom.RandDec(5, 2));
    end;

    local procedure UpdateTotalVATStatistics(ServiceStatistics: TestPage "Service Statistics")
    var
        TotalInclVAT: Decimal;
    begin
        Evaluate(TotalInclVAT, ServiceStatistics."Total Incl. VAT_General".Value);

        // Take Random for Total Incl. VAT.
        ServiceStatistics."Total Incl. VAT_General".SetValue(TotalInclVAT + LibraryRandom.RandDec(5, 2));
    end;

    local procedure VerifyOrderLineItems(ServiceOrderStatistics: TestPage "Service Order Statistics"; DocumentNo: Code[20])
    var
        ServiceLine: Record "Service Line";
        AmountItems: Decimal;
        VATAmountItems: Decimal;
        TotalInclVATItems: Decimal;
        SalesLCYItems: Decimal;
        InvDiscountAmountItems: Decimal;
        AmountRoundingPrecision: Decimal;
    begin
        AmountRoundingPrecision := 10 * GetAmountRoundingPrecision();  // Using multiplication of 10 for rounding.
        FilterServiceLine(ServiceLine, ServiceLine."Document Type"::Order, DocumentNo);
        ServiceLine.SetRange(Type, ServiceLine.Type::Item);
        ServiceLine.FindFirst();

        Evaluate(AmountItems, ServiceOrderStatistics.Amount_Items.Value);
        Evaluate(VATAmountItems, ServiceOrderStatistics."VAT Amount_Items".Value);
        Evaluate(TotalInclVATItems, ServiceOrderStatistics."Total Incl. VAT_Items".Value);
        Evaluate(SalesLCYItems, ServiceOrderStatistics."Sales (LCY)_Items".Value);
        Evaluate(InvDiscountAmountItems, ServiceOrderStatistics."Inv. Discount Amount_Items".Value);

        Assert.AreNearlyEqual(
          ServiceLine.Amount + ServiceLine."Inv. Discount Amount", AmountItems, AmountRoundingPrecision,
          StrSubstNo(AmountErr, AmountItems, ServiceLine.Amount + ServiceLine."Inv. Discount Amount"));
        Assert.AreNearlyEqual(
          ServiceLine."Amount Including VAT" - ServiceLine.Amount, VATAmountItems, AmountRoundingPrecision,
          StrSubstNo(VATAmountErr, VATAmountItems, ServiceLine."Amount Including VAT" - ServiceLine.Amount));
        Assert.AreNearlyEqual(
          ServiceLine."Amount Including VAT", TotalInclVATItems, AmountRoundingPrecision,
          StrSubstNo(AmountErr, TotalInclVATItems, ServiceLine."Amount Including VAT"));
        Assert.AreNearlyEqual(
          ServiceLine.Amount, SalesLCYItems, AmountRoundingPrecision,
          StrSubstNo(SalesLCYErr, SalesLCYItems, ServiceLine.Amount));
        Assert.AreNearlyEqual(
          ServiceLine."Inv. Discount Amount", InvDiscountAmountItems, AmountRoundingPrecision,
          StrSubstNo(InvoiceDiscountAmountErr, InvDiscountAmountItems, ServiceLine."Inv. Discount Amount"));
    end;

    local procedure VerifyOrderLineResources(ServiceOrderStatistics: TestPage "Service Order Statistics"; DocumentNo: Code[20])
    var
        ServiceLine: Record "Service Line";
        AmountResources: Decimal;
        VATAmountResources: Decimal;
        TotalInclVATResources: Decimal;
        SalesLCYResources: Decimal;
        InvDiscountAmountResources: Decimal;
        AmountRoundingPrecision: Decimal;
    begin
        AmountRoundingPrecision := 10 * GetAmountRoundingPrecision();  // Using multiplication of 10 for rounding.
        FilterServiceLine(ServiceLine, ServiceLine."Document Type"::Order, DocumentNo);
        ServiceLine.SetRange(Type, ServiceLine.Type::Resource);
        ServiceLine.FindFirst();

        Evaluate(AmountResources, ServiceOrderStatistics.Amount_Resources.Value);
        Evaluate(VATAmountResources, ServiceOrderStatistics."VAT Amount_Resources".Value);
        Evaluate(TotalInclVATResources, ServiceOrderStatistics."Total Incl. VAT_Resources".Value);
        Evaluate(SalesLCYResources, ServiceOrderStatistics."Sales (LCY)_Resources".Value);
        Evaluate(InvDiscountAmountResources, ServiceOrderStatistics."Inv. Discount Amount_Resources".Value);

        Assert.AreNearlyEqual(
          ServiceLine.Amount + ServiceLine."Inv. Discount Amount", AmountResources, AmountRoundingPrecision,
          StrSubstNo(AmountErr, AmountResources, ServiceLine.Amount + ServiceLine."Inv. Discount Amount"));
        Assert.AreNearlyEqual(
          ServiceLine."Amount Including VAT" - ServiceLine.Amount, VATAmountResources, AmountRoundingPrecision,
          StrSubstNo(VATAmountErr, VATAmountResources, ServiceLine."Amount Including VAT" - ServiceLine.Amount));
        Assert.AreNearlyEqual(
          ServiceLine."Amount Including VAT", TotalInclVATResources, AmountRoundingPrecision,
          StrSubstNo(AmountErr, TotalInclVATResources, ServiceLine."Amount Including VAT"));
        Assert.AreNearlyEqual(
          ServiceLine.Amount, SalesLCYResources, AmountRoundingPrecision,
          StrSubstNo(SalesLCYErr, SalesLCYResources, ServiceLine.Amount));
        Assert.AreNearlyEqual(
          ServiceLine."Inv. Discount Amount", InvDiscountAmountResources, AmountRoundingPrecision,
          StrSubstNo(InvoiceDiscountAmountErr, InvDiscountAmountResources, ServiceLine."Inv. Discount Amount"));
    end;

    local procedure VerifyOrderLineCostGLAccount(ServiceOrderStatistics: TestPage "Service Order Statistics"; DocumentNo: Code[20])
    var
        ServiceLine: Record "Service Line";
        AmountIncludingVAT: Decimal;
        Amount: Decimal;
        InvDiscountAmount: Decimal;
        AmountCosts: Decimal;
        VATAmountCosts: Decimal;
        TotalInclVATCosts: Decimal;
        SalesLCYCosts: Decimal;
        InvDiscountAmountCosts: Decimal;
        AmountRoundingPrecision: Decimal;
    begin
        AmountRoundingPrecision := 10 * GetAmountRoundingPrecision();  // Using multiplication of 10 for rounding.
        FilterServiceLine(ServiceLine, ServiceLine."Document Type"::Order, DocumentNo);
        ServiceLine.SetFilter(Type, '%1|%2', ServiceLine.Type::Cost, ServiceLine.Type::"G/L Account");
        ServiceLine.FindSet();
        repeat
            AmountIncludingVAT += ServiceLine."Amount Including VAT";
            Amount += ServiceLine.Amount;
            InvDiscountAmount += ServiceLine."Inv. Discount Amount";
        until ServiceLine.Next() = 0;

        Evaluate(AmountCosts, ServiceOrderStatistics.Amount_Costs.Value);
        Evaluate(VATAmountCosts, ServiceOrderStatistics."VAT Amount_Costs".Value);
        Evaluate(TotalInclVATCosts, ServiceOrderStatistics."Total Incl. VAT_Costs".Value);
        Evaluate(SalesLCYCosts, ServiceOrderStatistics."Sales (LCY)_Costs".Value);
        Evaluate(InvDiscountAmountCosts, ServiceOrderStatistics."Inv. Discount Amount_Costs".Value);

        Assert.AreNearlyEqual(
          Amount + InvDiscountAmount, AmountCosts, AmountRoundingPrecision,
          StrSubstNo(AmountErr, AmountCosts, Amount + InvDiscountAmount));
        Assert.AreNearlyEqual(
          AmountIncludingVAT - Amount, VATAmountCosts, AmountRoundingPrecision,
          StrSubstNo(VATAmountErr, VATAmountCosts, AmountIncludingVAT - Amount));
        Assert.AreNearlyEqual(
          AmountIncludingVAT, TotalInclVATCosts, AmountRoundingPrecision,
          StrSubstNo(AmountErr, TotalInclVATCosts, AmountIncludingVAT));
        Assert.AreNearlyEqual(Amount, SalesLCYCosts, AmountRoundingPrecision, StrSubstNo(SalesLCYErr, SalesLCYCosts, Amount));
        Assert.AreNearlyEqual(
          InvDiscountAmount, InvDiscountAmountCosts, AmountRoundingPrecision,
          StrSubstNo(InvoiceDiscountAmountErr, InvDiscountAmountCosts, InvDiscountAmount));
    end;

    local procedure VerifyOrderStatistics(ServiceOrderStatistics: TestPage "Service Order Statistics"; ServiceLine: Record "Service Line")
    var
        AmountGeneral: Decimal;
        VATAmountGeneral: Decimal;
        TotalInclVATGeneral: Decimal;
        SalesLCYGeneral: Decimal;
        AmountRoundingPrecision: Decimal;
    begin
        AmountRoundingPrecision := 10 * GetAmountRoundingPrecision();  // Using multiplication of 10 for rounding.
        Evaluate(AmountGeneral, ServiceOrderStatistics.Amount_General.Value);
        Evaluate(VATAmountGeneral, ServiceOrderStatistics."VAT Amount_General".Value);
        Evaluate(TotalInclVATGeneral, ServiceOrderStatistics."Total Incl. VAT_General".Value);
        Evaluate(SalesLCYGeneral, ServiceOrderStatistics."Sales (LCY)_General".Value);

        Assert.AreNearlyEqual(
          ServiceLine."Amount Including VAT", AmountGeneral, AmountRoundingPrecision,
          StrSubstNo(AmountErr, AmountGeneral, ServiceLine."Amount Including VAT"));
        Assert.AreNearlyEqual(
          ServiceLine."Amount Including VAT" - ServiceLine.Amount, VATAmountGeneral, AmountRoundingPrecision,
          StrSubstNo(VATAmountErr, VATAmountGeneral, ServiceLine."Amount Including VAT" - ServiceLine.Amount));
        Assert.AreNearlyEqual(
          ServiceLine.Amount, TotalInclVATGeneral, AmountRoundingPrecision,
          StrSubstNo(AmountErr, TotalInclVATGeneral, ServiceLine.Amount));
        Assert.AreNearlyEqual(
          ServiceLine.Amount, SalesLCYGeneral, AmountRoundingPrecision,
          StrSubstNo(SalesLCYErr, SalesLCYGeneral, ServiceLine.Amount));
    end;

    local procedure VerifyOrderStatisticsDetails(ServiceOrderStatistics: TestPage "Service Order Statistics"; ServiceLine: Record "Service Line")
    var
        AmountDetails: Decimal;
        VATAmountDetails: Decimal;
        TotalInclVATDetails: Decimal;
        SalesLCYDetails: Decimal;
        InvDiscountAmountDetails: Decimal;
        AmountRoundingPrecision: Decimal;
        Amount: Decimal;
        VATAmount: Decimal;
        AmountIncludingVAT: Decimal;
        SalesLCY: Decimal;
        InvoiceDiscountAmount: Decimal;
        QuantityPer: Decimal;
    begin
        AmountRoundingPrecision := 10 * GetAmountRoundingPrecision();  // Using multiplication of 10 for rounding.
        Evaluate(AmountDetails, ServiceOrderStatistics.Amount_Invoicing.Value);
        Evaluate(VATAmountDetails, ServiceOrderStatistics."VAT Amount_Invoicing".Value);
        Evaluate(TotalInclVATDetails, ServiceOrderStatistics."Total Incl. VAT_Invoicing".Value);
        Evaluate(SalesLCYDetails, ServiceOrderStatistics."Sales (LCY)_Invoicing".Value);
        Evaluate(InvDiscountAmountDetails, ServiceOrderStatistics."Inv. Discount Amount_Invoicing".Value);

        QuantityPer := ServiceLine."Qty. to Invoice" / ServiceLine.Quantity;
        Amount := Round((ServiceLine.Amount + ServiceLine."Inv. Discount Amount") * QuantityPer, AmountRoundingPrecision);
        VATAmount := Round((ServiceLine."Amount Including VAT" - ServiceLine.Amount) * QuantityPer, AmountRoundingPrecision);
        AmountIncludingVAT := Round(ServiceLine."Amount Including VAT" * QuantityPer, AmountRoundingPrecision);
        SalesLCY := Round(ServiceLine.Amount * QuantityPer, AmountRoundingPrecision);
        InvoiceDiscountAmount := Round(ServiceLine."Inv. Discount Amount" * QuantityPer, AmountRoundingPrecision);

        Assert.AreNearlyEqual(Amount, AmountDetails, AmountRoundingPrecision, StrSubstNo(AmountErr, AmountDetails, Amount));
        Assert.AreNearlyEqual(VATAmount, VATAmountDetails, AmountRoundingPrecision, StrSubstNo(VATAmountErr, VATAmountDetails, VATAmount));
        Assert.AreNearlyEqual(
          AmountIncludingVAT, TotalInclVATDetails, AmountRoundingPrecision,
          StrSubstNo(AmountErr, TotalInclVATDetails, AmountIncludingVAT));
        Assert.AreNearlyEqual(SalesLCY, SalesLCYDetails, AmountRoundingPrecision, StrSubstNo(SalesLCYErr, SalesLCYDetails, SalesLCY));
        Assert.AreNearlyEqual(
          InvoiceDiscountAmount, InvDiscountAmountDetails, AmountRoundingPrecision,
          StrSubstNo(InvoiceDiscountAmountErr, InvDiscountAmountDetails, InvoiceDiscountAmount));
        ServiceOrderStatistics.Quantity_Consuming.AssertEquals(ServiceLine."Qty. to Consume");
    end;

    local procedure VerifyOrderStatisticsGeneral(ServiceOrderStatistics: TestPage "Service Order Statistics"; ServiceLine: Record "Service Line")
    var
        AmountGeneral: Decimal;
        VATAmountGeneral: Decimal;
        TotalInclVATGeneral: Decimal;
        SalesLCYGeneral: Decimal;
        InvDiscountAmountGeneral: Decimal;
        AmountRoundingPrecision: Decimal;
    begin
        AmountRoundingPrecision := 10 * GetAmountRoundingPrecision();  // Using multiplication of 10 for rounding.
        Evaluate(AmountGeneral, ServiceOrderStatistics.Amount_General.Value);
        Evaluate(VATAmountGeneral, ServiceOrderStatistics."VAT Amount_General".Value);
        Evaluate(TotalInclVATGeneral, ServiceOrderStatistics."Total Incl. VAT_General".Value);
        Evaluate(SalesLCYGeneral, ServiceOrderStatistics."Sales (LCY)_General".Value);
        Evaluate(InvDiscountAmountGeneral, ServiceOrderStatistics."Inv. Discount Amount_General".Value);

        Assert.AreNearlyEqual(
          ServiceLine.Amount + ServiceLine."Inv. Discount Amount", AmountGeneral, AmountRoundingPrecision,
          StrSubstNo(AmountErr, AmountGeneral, ServiceLine.Amount + ServiceLine."Inv. Discount Amount"));
        Assert.AreNearlyEqual(
          ServiceLine."Amount Including VAT" - ServiceLine.Amount, VATAmountGeneral, AmountRoundingPrecision,
          StrSubstNo(VATAmountErr, VATAmountGeneral, ServiceLine."Amount Including VAT" - ServiceLine.Amount));
        Assert.AreNearlyEqual(
          ServiceLine."Amount Including VAT", TotalInclVATGeneral, AmountRoundingPrecision,
          StrSubstNo(AmountErr, TotalInclVATGeneral, ServiceLine."Amount Including VAT"));
        Assert.AreNearlyEqual(
          ServiceLine.Amount, SalesLCYGeneral, AmountRoundingPrecision,
          StrSubstNo(SalesLCYErr, SalesLCYGeneral, ServiceLine.Amount));
        Assert.AreNearlyEqual(
          ServiceLine."Inv. Discount Amount", InvDiscountAmountGeneral, AmountRoundingPrecision,
          StrSubstNo(InvoiceDiscountAmountErr, InvDiscountAmountGeneral, ServiceLine."Inv. Discount Amount"));
    end;

    local procedure VerifyOrderStatisticsProfit(ServiceOrderStatistics: TestPage "Service Order Statistics")
    begin
        LibraryVariableStorage.Enqueue(ServiceOrderStatistics.Original_ProfitLCY_Gen.Value);
        LibraryVariableStorage.Enqueue(ServiceOrderStatistics.Original_ProfitPct_Gen.Value);
        LibraryVariableStorage.Enqueue(ServiceOrderStatistics.Adj_ProfitLCY_Gen.Value);
        LibraryVariableStorage.Enqueue(ServiceOrderStatistics.Adj_ProfitPct_Gen.Value);
    end;

    local procedure VerifyOrderStatisticsShipping(ServiceOrderStatistics: TestPage "Service Order Statistics"; ServiceLine: Record "Service Line")
    var
        AmountShipping: Decimal;
        VATAmountShipping: Decimal;
        TotalInclVATShipping: Decimal;
        SalesLCYShipping: Decimal;
        InvDiscountAmountShipping: Decimal;
        AmountRoundingPrecision: Decimal;
        Amount: Decimal;
        VATAmount: Decimal;
        AmountIncludingVAT: Decimal;
        SalesLCY: Decimal;
        InvoiceDiscountAmount: Decimal;
        QuantityPer: Decimal;
    begin
        AmountRoundingPrecision := 10 * GetAmountRoundingPrecision();  // Using multiplication of 10 for rounding.
        Evaluate(AmountShipping, ServiceOrderStatistics.Amount_Shipping.Value);
        Evaluate(VATAmountShipping, ServiceOrderStatistics."VAT Amount_Shipping".Value);
        Evaluate(TotalInclVATShipping, ServiceOrderStatistics."Total Incl. VAT_Shipping".Value);
        Evaluate(SalesLCYShipping, ServiceOrderStatistics."Sales (LCY)_Shipping".Value);
        Evaluate(InvDiscountAmountShipping, ServiceOrderStatistics."Inv. Discount Amount_Shipping".Value);

        QuantityPer := ServiceLine."Qty. to Ship" / ServiceLine.Quantity;
        Amount := Round((ServiceLine.Amount + ServiceLine."Inv. Discount Amount") * QuantityPer, AmountRoundingPrecision);
        VATAmount := Round((ServiceLine."Amount Including VAT" - ServiceLine.Amount) * QuantityPer, AmountRoundingPrecision);
        AmountIncludingVAT := Round(ServiceLine."Amount Including VAT" * QuantityPer, AmountRoundingPrecision);
        SalesLCY := Round(ServiceLine.Amount * QuantityPer, AmountRoundingPrecision);
        InvoiceDiscountAmount := Round(ServiceLine."Inv. Discount Amount" * QuantityPer, AmountRoundingPrecision);

        Assert.AreNearlyEqual(Amount, AmountShipping, AmountRoundingPrecision, StrSubstNo(AmountErr, AmountShipping, Amount));
        Assert.AreNearlyEqual(
          VATAmount, VATAmountShipping, AmountRoundingPrecision, StrSubstNo(VATAmountErr, VATAmountShipping, VATAmount));
        Assert.AreNearlyEqual(
          AmountIncludingVAT, TotalInclVATShipping, AmountRoundingPrecision,
          StrSubstNo(AmountErr, TotalInclVATShipping, AmountIncludingVAT));
        Assert.AreNearlyEqual(SalesLCY, SalesLCYShipping, AmountRoundingPrecision, StrSubstNo(SalesLCYErr, SalesLCYShipping, SalesLCY));
        Assert.AreNearlyEqual(
          InvoiceDiscountAmount, InvDiscountAmountShipping, AmountRoundingPrecision,
          StrSubstNo(InvoiceDiscountAmountErr, InvDiscountAmountShipping, InvoiceDiscountAmount));
    end;

    local procedure VerifyServiceOrderVATLine(VATAmountLines: TestPage "VAT Amount Lines"; DocumentNo: Code[20])
    var
        ServiceLine: Record "Service Line";
        VATBase: Decimal;
        VATAmount: Decimal;
        AmountIncludingVAT: Decimal;
        VATBase2: Decimal;
        VATAmount2: Decimal;
        AmountIncludingVAT2: Decimal;
        VATBase3: Decimal;
        VATAmount3: Decimal;
        AmountIncludingVAT3: Decimal;
        QuantityPer: Decimal;
        AmountRoundingPrecision: Decimal;
    begin
        FindServiceLine(ServiceLine, ServiceLine."Document Type"::Order, DocumentNo);
        ServiceLine.CalcSums("Amount Including VAT", Amount, "VAT Base Amount");

        AmountRoundingPrecision := 10 * GetAmountRoundingPrecision();  // Using multiplication of 10 for rounding.
        VATAmountLines.First();
        repeat
            Evaluate(VATBase, VATAmountLines."VAT Base".Value);
            Evaluate(VATAmount, VATAmountLines."VAT Amount".Value);
            Evaluate(AmountIncludingVAT, VATAmountLines."Amount Including VAT".Value);
            VATBase2 += VATBase;
            VATAmount2 += VATAmount;
            AmountIncludingVAT2 += AmountIncludingVAT;
        until not VATAmountLines.Next();

        QuantityPer := ServiceLine."Qty. to Ship" / ServiceLine.Quantity;
        VATBase3 := Round(ServiceLine."VAT Base Amount" * QuantityPer, AmountRoundingPrecision);
        VATAmount3 := Round((ServiceLine."Amount Including VAT" - ServiceLine.Amount) * QuantityPer, AmountRoundingPrecision);
        AmountIncludingVAT3 := Round(ServiceLine."Amount Including VAT" * QuantityPer, AmountRoundingPrecision);

        Assert.AreNearlyEqual(VATBase3, VATBase2, AmountRoundingPrecision, StrSubstNo(VATBaseAmountErr, VATBase2, VATBase3));
        Assert.AreNearlyEqual(VATAmount3, VATAmount2, AmountRoundingPrecision, StrSubstNo(VATAmountErr, VATAmount2, VATAmount3));
        Assert.AreNearlyEqual(
          AmountIncludingVAT3, AmountIncludingVAT2, AmountRoundingPrecision,
          StrSubstNo(AmountErr, AmountIncludingVAT2, AmountIncludingVAT3));
    end;

    local procedure VerifyServiceLineItems(ServiceStatistics: TestPage "Service Statistics"; DocumentType: Enum "Service Document Type"; DocumentNo: Code[20])
    var
        ServiceLine: Record "Service Line";
        AmountItems: Decimal;
        VATAmountItems: Decimal;
        TotalInclVATItems: Decimal;
        SalesLCYItems: Decimal;
        InvDiscountAmountItems: Decimal;
        AmountRoundingPrecision: Decimal;
    begin
        AmountRoundingPrecision := 10 * GetAmountRoundingPrecision();  // Using multiplication of 10 for rounding.
        FilterServiceLine(ServiceLine, DocumentType, DocumentNo);
        ServiceLine.SetRange(Type, ServiceLine.Type::Item);
        ServiceLine.FindFirst();

        Evaluate(AmountItems, ServiceStatistics.Amount_Items.Value);
        Evaluate(VATAmountItems, ServiceStatistics."VAT Amount_Items".Value);
        Evaluate(TotalInclVATItems, ServiceStatistics."Total Incl. VAT_Items".Value);
        Evaluate(SalesLCYItems, ServiceStatistics."Sales (LCY)_Items".Value);
        Evaluate(InvDiscountAmountItems, ServiceStatistics."Inv. Discount Amount_Items".Value);

        Assert.AreNearlyEqual(
          ServiceLine.Amount + ServiceLine."Inv. Discount Amount", AmountItems, AmountRoundingPrecision,
          StrSubstNo(AmountErr, AmountItems, ServiceLine.Amount + ServiceLine."Inv. Discount Amount"));
        Assert.AreNearlyEqual(
          ServiceLine."Amount Including VAT" - ServiceLine.Amount, VATAmountItems, AmountRoundingPrecision,
          StrSubstNo(VATAmountErr, VATAmountItems, ServiceLine."Amount Including VAT" - ServiceLine.Amount));
        Assert.AreNearlyEqual(
          ServiceLine."Amount Including VAT", TotalInclVATItems, AmountRoundingPrecision,
          StrSubstNo(AmountErr, TotalInclVATItems, ServiceLine."Amount Including VAT"));
        Assert.AreNearlyEqual(
          ServiceLine.Amount, SalesLCYItems, AmountRoundingPrecision,
          StrSubstNo(SalesLCYErr, SalesLCYItems, ServiceLine.Amount));
        Assert.AreNearlyEqual(
          ServiceLine."Inv. Discount Amount", InvDiscountAmountItems, AmountRoundingPrecision,
          StrSubstNo(InvoiceDiscountAmountErr, InvDiscountAmountItems, ServiceLine."Inv. Discount Amount"));
    end;

    local procedure VerifyServiceLineResources(ServiceStatistics: TestPage "Service Statistics"; DocumentType: Enum "Service Document Type"; DocumentNo: Code[20])
    var
        ServiceLine: Record "Service Line";
        AmountResources: Decimal;
        VATAmountResources: Decimal;
        TotalInclVATResources: Decimal;
        SalesLCYResources: Decimal;
        InvDiscountAmountResources: Decimal;
        AmountRoundingPrecision: Decimal;
    begin
        AmountRoundingPrecision := 10 * GetAmountRoundingPrecision();  // Using multiplication of 10 for rounding.
        FilterServiceLine(ServiceLine, DocumentType, DocumentNo);
        ServiceLine.SetRange(Type, ServiceLine.Type::Resource);
        ServiceLine.FindFirst();

        Evaluate(AmountResources, ServiceStatistics.Amount_Resources.Value);
        Evaluate(VATAmountResources, ServiceStatistics."VAT Amount_Resources".Value);
        Evaluate(TotalInclVATResources, ServiceStatistics."Total Incl. VAT_Resources".Value);
        Evaluate(SalesLCYResources, ServiceStatistics."Sales (LCY)_Resources".Value);
        Evaluate(InvDiscountAmountResources, ServiceStatistics."Inv. Discount Amount_Resources".Value);

        Assert.AreNearlyEqual(
          ServiceLine.Amount + ServiceLine."Inv. Discount Amount", AmountResources, AmountRoundingPrecision,
          StrSubstNo(AmountErr, AmountResources, ServiceLine.Amount + ServiceLine."Inv. Discount Amount"));
        Assert.AreNearlyEqual(
          ServiceLine."Amount Including VAT" - ServiceLine.Amount, VATAmountResources, AmountRoundingPrecision,
          StrSubstNo(VATAmountErr, VATAmountResources, ServiceLine."Amount Including VAT" - ServiceLine.Amount));
        Assert.AreNearlyEqual(
          ServiceLine."Amount Including VAT", TotalInclVATResources, AmountRoundingPrecision,
          StrSubstNo(AmountErr, TotalInclVATResources, ServiceLine."Amount Including VAT"));
        Assert.AreNearlyEqual(
          ServiceLine.Amount, SalesLCYResources, AmountRoundingPrecision,
          StrSubstNo(SalesLCYErr, SalesLCYResources, ServiceLine.Amount));
        Assert.AreNearlyEqual(
          ServiceLine."Inv. Discount Amount", InvDiscountAmountResources, AmountRoundingPrecision,
          StrSubstNo(InvoiceDiscountAmountErr, InvDiscountAmountResources, ServiceLine."Inv. Discount Amount"));
    end;

    local procedure VerifyServiceLineCostGLAccount(ServiceStatistics: TestPage "Service Statistics"; DocumentType: Enum "Service Document Type"; DocumentNo: Code[20])
    var
        ServiceLine: Record "Service Line";
        AmountIncludingVAT: Decimal;
        Amount: Decimal;
        InvDiscountAmount: Decimal;
        AmountCosts: Decimal;
        VATAmountCosts: Decimal;
        TotalInclVATCosts: Decimal;
        SalesLCYCosts: Decimal;
        InvDiscountAmountCosts: Decimal;
        AmountRoundingPrecision: Decimal;
    begin
        AmountRoundingPrecision := 10 * GetAmountRoundingPrecision();  // Using multiplication of 10 for rounding.
        FilterServiceLine(ServiceLine, DocumentType, DocumentNo);
        ServiceLine.SetFilter(Type, '%1|%2', ServiceLine.Type::Cost, ServiceLine.Type::"G/L Account");
        ServiceLine.FindSet();
        repeat
            AmountIncludingVAT += ServiceLine."Amount Including VAT";
            Amount += ServiceLine.Amount;
            InvDiscountAmount += ServiceLine."Inv. Discount Amount";
        until ServiceLine.Next() = 0;

        Evaluate(AmountCosts, ServiceStatistics.Amount_Costs.Value);
        Evaluate(VATAmountCosts, ServiceStatistics."VAT Amount_Costs".Value);
        Evaluate(TotalInclVATCosts, ServiceStatistics."Total Incl. VAT_Costs".Value);
        Evaluate(SalesLCYCosts, ServiceStatistics."Sales (LCY)_Costs".Value);
        Evaluate(InvDiscountAmountCosts, ServiceStatistics."Inv. Discount Amount_Costs".Value);

        Assert.AreNearlyEqual(
          Amount + InvDiscountAmount, AmountCosts, AmountRoundingPrecision,
          StrSubstNo(AmountErr, AmountCosts, Amount + InvDiscountAmount));
        Assert.AreNearlyEqual(
          AmountIncludingVAT - Amount, VATAmountCosts, AmountRoundingPrecision,
          StrSubstNo(VATAmountErr, VATAmountCosts, AmountIncludingVAT - Amount));
        Assert.AreNearlyEqual(
          AmountIncludingVAT, TotalInclVATCosts, AmountRoundingPrecision,
          StrSubstNo(AmountErr, TotalInclVATCosts, AmountIncludingVAT));
        Assert.AreNearlyEqual(Amount, SalesLCYCosts, AmountRoundingPrecision, StrSubstNo(SalesLCYErr, SalesLCYCosts, Amount));
        Assert.AreNearlyEqual(
          InvDiscountAmount, InvDiscountAmountCosts, AmountRoundingPrecision,
          StrSubstNo(InvoiceDiscountAmountErr, InvDiscountAmountCosts, InvDiscountAmount));
    end;

    local procedure VerifyServiceStatistics(ServiceStatistics: TestPage "Service Statistics"; ServiceLine: Record "Service Line")
    var
        AmountGeneral: Decimal;
        VATAmountGeneral: Decimal;
        TotalInclVATGeneral: Decimal;
        SalesLCYGeneral: Decimal;
        AmountRoundingPrecision: Decimal;
    begin
        AmountRoundingPrecision := 10 * GetAmountRoundingPrecision();  // Using multiplication of 10 for rounding.
        Evaluate(AmountGeneral, ServiceStatistics.Amount_General.Value);
        Evaluate(VATAmountGeneral, ServiceStatistics."VAT Amount_General".Value);
        Evaluate(TotalInclVATGeneral, ServiceStatistics."Total Incl. VAT_General".Value);
        Evaluate(SalesLCYGeneral, ServiceStatistics."Sales (LCY)_General".Value);

        Assert.AreNearlyEqual(
          ServiceLine."Amount Including VAT", AmountGeneral, AmountRoundingPrecision,
          StrSubstNo(AmountErr, AmountGeneral, ServiceLine."Amount Including VAT"));
        Assert.AreNearlyEqual(
          ServiceLine."Amount Including VAT" - ServiceLine.Amount, VATAmountGeneral, AmountRoundingPrecision,
          StrSubstNo(VATAmountErr, VATAmountGeneral, ServiceLine."Amount Including VAT" - ServiceLine.Amount));
        Assert.AreNearlyEqual(
          ServiceLine.Amount, TotalInclVATGeneral, AmountRoundingPrecision,
          StrSubstNo(AmountErr, TotalInclVATGeneral, ServiceLine.Amount));
        Assert.AreNearlyEqual(
          ServiceLine.Amount, SalesLCYGeneral, AmountRoundingPrecision,
          StrSubstNo(SalesLCYErr, SalesLCYGeneral, ServiceLine.Amount));
    end;

    local procedure VerifyServiceStatisticsGeneral(ServiceStatistics: TestPage "Service Statistics"; ServiceLine: Record "Service Line")
    var
        AmountGeneral: Decimal;
        VATAmountGeneral: Decimal;
        TotalInclVATGeneral: Decimal;
        SalesLCYGeneral: Decimal;
        InvDiscountAmountGeneral: Decimal;
        AmountRoundingPrecision: Decimal;
    begin
        AmountRoundingPrecision := 10 * GetAmountRoundingPrecision();  // Using multiplication of 10 for rounding.
        Evaluate(AmountGeneral, ServiceStatistics.Amount_General.Value);
        Evaluate(VATAmountGeneral, ServiceStatistics."VAT Amount_General".Value);
        Evaluate(TotalInclVATGeneral, ServiceStatistics."Total Incl. VAT_General".Value);
        Evaluate(SalesLCYGeneral, ServiceStatistics."Sales (LCY)_General".Value);
        Evaluate(InvDiscountAmountGeneral, ServiceStatistics."Inv. Discount Amount_General".Value);

        Assert.AreNearlyEqual(
          ServiceLine.Amount + ServiceLine."Inv. Discount Amount", AmountGeneral, AmountRoundingPrecision,
          StrSubstNo(AmountErr, AmountGeneral, ServiceLine.Amount + ServiceLine."Inv. Discount Amount"));
        Assert.AreNearlyEqual(
          ServiceLine."Amount Including VAT" - ServiceLine.Amount, VATAmountGeneral, AmountRoundingPrecision,
          StrSubstNo(VATAmountErr, VATAmountGeneral, ServiceLine."Amount Including VAT" - ServiceLine.Amount));
        Assert.AreNearlyEqual(
          ServiceLine."Amount Including VAT", TotalInclVATGeneral, AmountRoundingPrecision,
          StrSubstNo(AmountErr, TotalInclVATGeneral, ServiceLine."Amount Including VAT"));
        Assert.AreNearlyEqual(
          ServiceLine.Amount, SalesLCYGeneral, AmountRoundingPrecision,
          StrSubstNo(SalesLCYErr, SalesLCYGeneral, ServiceLine.Amount));
        Assert.AreNearlyEqual(
          ServiceLine."Inv. Discount Amount", InvDiscountAmountGeneral, AmountRoundingPrecision,
          StrSubstNo(InvoiceDiscountAmountErr, InvDiscountAmountGeneral, ServiceLine."Inv. Discount Amount"));
    end;

    local procedure VerifyServiceStatisticsVATLine(ServiceStatistics: TestPage "Service Statistics"; ServiceLine: Record "Service Line")
    var
        StatisticsVATBase: Decimal;
        StatisticsVATAmount: Decimal;
        StatisticsAmountIncludingVAT: Decimal;
        StatisticsVATBase2: Decimal;
        StatisticsVATAmount2: Decimal;
        StatisticsAmountIncludingVAT2: Decimal;
        AmountRoundingPrecision: Decimal;
    begin
        AmountRoundingPrecision := 10 * GetAmountRoundingPrecision();  // Using multiplication of 10 for rounding.
        ServiceStatistics.SubForm.First();
        repeat
            Evaluate(StatisticsVATBase, ServiceStatistics.SubForm."VAT Base".Value);
            Evaluate(StatisticsVATAmount, ServiceStatistics.SubForm."VAT Amount".Value);
            Evaluate(StatisticsAmountIncludingVAT, ServiceStatistics.SubForm."Amount Including VAT".Value);
            StatisticsVATBase2 += StatisticsVATBase;
            StatisticsVATAmount2 += StatisticsVATAmount;
            StatisticsAmountIncludingVAT2 += StatisticsAmountIncludingVAT;
        until not ServiceStatistics.SubForm.Next();

        Assert.AreNearlyEqual(
          ServiceLine."VAT Base Amount", StatisticsVATBase2, AmountRoundingPrecision,
          StrSubstNo(VATBaseAmountErr, StatisticsVATBase2, ServiceLine."VAT Base Amount"));
        Assert.AreNearlyEqual(
          ServiceLine."Amount Including VAT" - ServiceLine.Amount, StatisticsVATAmount2, AmountRoundingPrecision,
          StrSubstNo(VATAmountErr, StatisticsVATAmount2, ServiceLine."Amount Including VAT" - ServiceLine.Amount));
        Assert.AreNearlyEqual(
          ServiceLine."Amount Including VAT", StatisticsAmountIncludingVAT2, AmountRoundingPrecision,
          StrSubstNo(AmountErr, StatisticsAmountIncludingVAT2, ServiceLine."Amount Including VAT"));
    end;

    local procedure VerifyServiceLineInvoiceDiscountAmount(DocumentNo: Code[20]; ExpectedInvoiceDiscountAmount: Decimal)
    var
        ServiceLine: Record "Service Line";
    begin
        FindServiceLine(ServiceLine, ServiceLine."Document Type"::Order, DocumentNo);
        Assert.RecordCount(ServiceLine, 1);
        Assert.AreEqual(ExpectedInvoiceDiscountAmount, ServiceLine."Inv. Discount Amount", IncorrectInvoiceDiscountAmountErr);
    end;

    local procedure FindServiceInvoiceHeaderByOrderNo(OrderNo: Code[20]): Code[20]
    var
        ServiceInvoiceHeader: Record "Service Invoice Header";
    begin
        ServiceInvoiceHeader.SetRange("Order No.", OrderNo);
        ServiceInvoiceHeader.FindFirst();
        exit(ServiceInvoiceHeader."No.");
    end;

    [ConfirmHandler]
    [Scope('OnPrem')]
    procedure ConfirmHandlerTrue(Question: Text[1024]; var Reply: Boolean)
    begin
        Reply := true;
    end;

    [PageHandler]
    [Scope('OnPrem')]
    procedure ChangeDiscountOrderPostHandlerNM(var ServiceOrderStatistics: TestPage "Service Order Statistics")
    var
        ServiceLine: Record "Service Line";
    begin
        if not UpdateDiscountAmount then begin
            UpdateDiscountAmountOrder(ServiceOrderStatistics);
            ServiceOrderStatistics.OK().Invoke();
            exit;
        end;

        FindServiceLine(ServiceLine, DocumentType2, DocumentNo2);
        VerifyOrderStatisticsDetails(ServiceOrderStatistics, ServiceLine);

        // Verify VAT Amount Line on Page handler.
        ServiceOrderStatistics."No. of VAT Lines_Shipping".DrillDown();
        ServiceOrderStatistics.OK().Invoke();
    end;

    [PageHandler]
    [Scope('OnPrem')]
    procedure ChangeDiscountOrderShipHandlerNM(var ServiceOrderStatistics: TestPage "Service Order Statistics")
    var
        ServiceLine: Record "Service Line";
    begin
        if not UpdateDiscountAmount then begin
            UpdateDiscountAmountOrder(ServiceOrderStatistics);
            ServiceOrderStatistics.OK().Invoke();
            exit;
        end;

        FindServiceLine(ServiceLine, DocumentType2, DocumentNo2);
        VerifyOrderStatisticsShipping(ServiceOrderStatistics, ServiceLine);

        // Verify VAT Amount Line on Page handler.
        ServiceOrderStatistics."No. of VAT Lines_Shipping".DrillDown();
        ServiceOrderStatistics.OK().Invoke();
    end;

    [PageHandler]
    [Scope('OnPrem')]
    procedure ChangeDiscountOrderPageHandlerNM(var ServiceOrderStatistics: TestPage "Service Order Statistics")
    var
        ServiceLine: Record "Service Line";
    begin
        if not UpdateDiscountAmount then begin
            UpdateDiscountAmountOrder(ServiceOrderStatistics);
            ServiceOrderStatistics.OK().Invoke();
            exit;
        end;

        FindServiceLine(ServiceLine, DocumentType2, DocumentNo2);
        VerifyOrderStatisticsGeneral(ServiceOrderStatistics, ServiceLine);
        VerifyOrderLineItems(ServiceOrderStatistics, DocumentNo2);

        // Verify VAT Amount Line on Page handler.
        ServiceOrderStatistics."No. of VAT Lines_General".DrillDown();
        ServiceOrderStatistics.OK().Invoke();
    end;

    [PageHandler]
    [Scope('OnPrem')]
    procedure ChangeDiscountPageHandlerNM(var ServiceStatistics: TestPage "Service Statistics")
    var
        ServiceLine: Record "Service Line";
    begin
        if not UpdateDiscountAmount then begin
            UpdateDiscountAmountStatistics(ServiceStatistics);
            ServiceStatistics.OK().Invoke();
            exit;
        end;

        FindServiceLine(ServiceLine, DocumentType2, DocumentNo2);
        VerifyServiceStatisticsGeneral(ServiceStatistics, ServiceLine);
        VerifyServiceStatisticsVATLine(ServiceStatistics, ServiceLine);
        VerifyServiceLineItems(ServiceStatistics, DocumentType2, DocumentNo2);
        ServiceStatistics.OK().Invoke();
    end;

    [PageHandler]
    [Scope('OnPrem')]
    procedure ChangeTotalVATOrderPageHandlerNM(var ServiceOrderStatistics: TestPage "Service Order Statistics")
    var
        ServiceLine: Record "Service Line";
    begin
        if not UpdateTotalVAT then begin
            UpdateTotalVATOrderStatistics(ServiceOrderStatistics);
            ServiceOrderStatistics.OK().Invoke();
            exit;
        end;

        FindServiceLine(ServiceLine, DocumentType2, DocumentNo2);
        VerifyOrderStatisticsGeneral(ServiceOrderStatistics, ServiceLine);
        VerifyOrderLineItems(ServiceOrderStatistics, DocumentNo2);

        // Verify VAT Amount Line on Page handler.
        ServiceOrderStatistics."No. of VAT Lines_General".DrillDown();
        ServiceOrderStatistics.OK().Invoke();
    end;

    [PageHandler]
    [Scope('OnPrem')]
    procedure ChangeTotalVATOrderShipHandlerNM(var ServiceOrderStatistics: TestPage "Service Order Statistics")
    var
        ServiceLine: Record "Service Line";
    begin
        if not UpdateTotalVAT then begin
            UpdateTotalVATOrderStatistics(ServiceOrderStatistics);
            ServiceOrderStatistics.OK().Invoke();
            exit;
        end;

        FindServiceLine(ServiceLine, DocumentType2, DocumentNo2);
        VerifyOrderStatisticsShipping(ServiceOrderStatistics, ServiceLine);

        // Verify VAT Amount Line on Page handler.
        ServiceOrderStatistics."No. of VAT Lines_Shipping".DrillDown();
        ServiceOrderStatistics.OK().Invoke();
    end;

    [PageHandler]
    [Scope('OnPrem')]
    procedure ChangeTotalVATOrderPostHandlerNM(var ServiceOrderStatistics: TestPage "Service Order Statistics")
    var
        ServiceLine: Record "Service Line";
    begin
        if not UpdateTotalVAT then begin
            UpdateTotalVATOrderStatistics(ServiceOrderStatistics);
            ServiceOrderStatistics.OK().Invoke();
            exit;
        end;

        FindServiceLine(ServiceLine, DocumentType2, DocumentNo2);
        VerifyOrderStatisticsDetails(ServiceOrderStatistics, ServiceLine);

        // Verify VAT Amount Line on Page handler.
        ServiceOrderStatistics."No. of VAT Lines_Shipping".DrillDown();
        ServiceOrderStatistics.OK().Invoke();
    end;

    [PageHandler]
    [Scope('OnPrem')]
    procedure ChangeTotalVATPageHandlerNM(var ServiceStatistics: TestPage "Service Statistics")
    var
        ServiceLine: Record "Service Line";
    begin
        if not UpdateTotalVAT then begin
            UpdateTotalVATStatistics(ServiceStatistics);
            ServiceStatistics.OK().Invoke();
            exit;
        end;

        FindServiceLine(ServiceLine, DocumentType2, DocumentNo2);
        VerifyServiceStatisticsGeneral(ServiceStatistics, ServiceLine);
        VerifyServiceStatisticsVATLine(ServiceStatistics, ServiceLine);
        VerifyServiceLineItems(ServiceStatistics, DocumentType2, DocumentNo2);
        ServiceStatistics.OK().Invoke();
    end;

    [PageHandler]
    [Scope('OnPrem')]
    procedure CreditLimitLCYPageHandlerNM(var ServiceOrderStatistics: TestPage "Service Order Statistics")
    begin
        ServiceOrderStatistics."Credit Limit (LCY)_Customer".AssertEquals(CreditLimitLCY);
        ServiceOrderStatistics.OK().Invoke();
    end;

    [PageHandler]
    [Scope('OnPrem')]
    procedure DocumentCreditLimitPageHandlerNM(var ServiceStatistics: TestPage "Service Statistics")
    begin
        ServiceStatistics."Credit Limit (LCY)".AssertEquals(CreditLimitLCY);
        ServiceStatistics.OK().Invoke();
    end;

    [PageHandler]
    [Scope('OnPrem')]
    procedure DocumentGLAccountPageHandlerNM(var ServiceStatistics: TestPage "Service Statistics")
    var
        ServiceLine: Record "Service Line";
    begin
        FindServiceLine(ServiceLine, DocumentType2, DocumentNo2);
        VerifyServiceStatisticsGeneral(ServiceStatistics, ServiceLine);
        VerifyServiceStatisticsVATLine(ServiceStatistics, ServiceLine);
        VerifyServiceLineCostGLAccount(ServiceStatistics, DocumentType2, DocumentNo2);
        ServiceStatistics.OK().Invoke();
    end;

    [PageHandler]
    [Scope('OnPrem')]
    procedure DocumentDiscountPageHandlerNM(var ServiceStatistics: TestPage "Service Statistics")
    var
        ServiceLine: Record "Service Line";
    begin
        FindServiceLine(ServiceLine, DocumentType2, DocumentNo2);
        ServiceLine.CalcSums("Amount Including VAT", Amount, "Inv. Discount Amount", "VAT Base Amount");
        VerifyServiceStatisticsGeneral(ServiceStatistics, ServiceLine);

        VerifyServiceStatisticsVATLine(ServiceStatistics, ServiceLine);
        VerifyServiceLineItems(ServiceStatistics, DocumentType2, DocumentNo2);
        VerifyServiceLineResources(ServiceStatistics, DocumentType2, DocumentNo2);
        VerifyServiceLineCostGLAccount(ServiceStatistics, DocumentType2, DocumentNo2);
        ServiceStatistics.OK().Invoke();
    end;

    [PageHandler]
    [Scope('OnPrem')]
    procedure DocumentItemPageHandlerNM(var ServiceStatistics: TestPage "Service Statistics")
    var
        ServiceLine: Record "Service Line";
    begin
        FindServiceLine(ServiceLine, DocumentType2, DocumentNo2);
        VerifyServiceStatisticsGeneral(ServiceStatistics, ServiceLine);
        VerifyServiceStatisticsVATLine(ServiceStatistics, ServiceLine);
        VerifyServiceLineItems(ServiceStatistics, DocumentType2, DocumentNo2);
        ServiceStatistics.OK().Invoke();
    end;

    [PageHandler]
    [Scope('OnPrem')]
    procedure DocumentResourcePageHandlerNM(var ServiceStatistics: TestPage "Service Statistics")
    var
        ServiceLine: Record "Service Line";
    begin
        FindServiceLine(ServiceLine, DocumentType2, DocumentNo2);
        VerifyServiceStatisticsGeneral(ServiceStatistics, ServiceLine);
        VerifyServiceStatisticsVATLine(ServiceStatistics, ServiceLine);
        VerifyServiceLineResources(ServiceStatistics, DocumentType2, DocumentNo2);
        ServiceStatistics.OK().Invoke();
    end;

    [PageHandler]
    [Scope('OnPrem')]
    procedure DocumentWithVATPageHandlerNM(var ServiceStatistics: TestPage "Service Statistics")
    var
        ServiceLine: Record "Service Line";
    begin
        FindServiceLine(ServiceLine, DocumentType2, DocumentNo2);
        ServiceLine.CalcSums("Amount Including VAT", Amount, "VAT Base Amount");
        VerifyServiceStatistics(ServiceStatistics, ServiceLine);
        VerifyServiceStatisticsVATLine(ServiceStatistics, ServiceLine);
        ServiceStatistics.OK().Invoke();
    end;

    [PageHandler]
    [Scope('OnPrem')]
    procedure OrderGLAccountPageHandlerNM(var ServiceOrderStatistics: TestPage "Service Order Statistics")
    var
        ServiceLine: Record "Service Line";
    begin
        FindServiceLine(ServiceLine, DocumentType2, DocumentNo2);
        VerifyOrderStatisticsGeneral(ServiceOrderStatistics, ServiceLine);
        VerifyOrderLineCostGLAccount(ServiceOrderStatistics, DocumentNo2);

        // Verify VAT Amount Line on Page handler.
        ServiceOrderStatistics."No. of VAT Lines_General".DrillDown();
        ServiceOrderStatistics.OK().Invoke();
    end;

    [PageHandler]
    [Scope('OnPrem')]
    procedure OrderItemPageHandlerNM(var ServiceOrderStatistics: TestPage "Service Order Statistics")
    var
        ServiceLine: Record "Service Line";
    begin
        FindServiceLine(ServiceLine, DocumentType2, DocumentNo2);
        VerifyOrderStatisticsGeneral(ServiceOrderStatistics, ServiceLine);
        VerifyOrderLineItems(ServiceOrderStatistics, DocumentNo2);

        // Verify VAT Amount Line on Page handler.
        ServiceOrderStatistics."No. of VAT Lines_General".DrillDown();
        ServiceOrderStatistics.OK().Invoke();
    end;

    [PageHandler]
    [Scope('OnPrem')]
    procedure OrderInvoiceDiscountHandlerNM(var ServiceOrderStatistics: TestPage "Service Order Statistics")
    var
        ServiceLine: Record "Service Line";
    begin
        FindServiceLine(ServiceLine, DocumentType2, DocumentNo2);
        ServiceLine.CalcSums("Amount Including VAT", Amount, "Inv. Discount Amount", "VAT Base Amount");
        VerifyOrderStatisticsGeneral(ServiceOrderStatistics, ServiceLine);
        VerifyOrderLineItems(ServiceOrderStatistics, DocumentNo2);
        VerifyOrderLineResources(ServiceOrderStatistics, DocumentNo2);
        VerifyOrderLineCostGLAccount(ServiceOrderStatistics, DocumentNo2);

        // Verify VAT Amount Line on Page handler.
        ServiceOrderStatistics."No. of VAT Lines_General".DrillDown();
        ServiceOrderStatistics.OK().Invoke();
    end;

    [PageHandler]
    [Scope('OnPrem')]
    procedure OrderResourcePageHandlerNM(var ServiceOrderStatistics: TestPage "Service Order Statistics")
    var
        ServiceLine: Record "Service Line";
    begin
        FindServiceLine(ServiceLine, DocumentType2, DocumentNo2);
        VerifyOrderStatisticsGeneral(ServiceOrderStatistics, ServiceLine);
        VerifyOrderLineResources(ServiceOrderStatistics, DocumentNo2);

        // Verify VAT Amount Line on Page handler.
        ServiceOrderStatistics."No. of VAT Lines_General".DrillDown();
        ServiceOrderStatistics.OK().Invoke();
    end;

    [PageHandler]
    [Scope('OnPrem')]
    procedure OrderWithVATPageHandlerNM(var ServiceOrderStatistics: TestPage "Service Order Statistics")
    var
        ServiceLine: Record "Service Line";
    begin
        FindServiceLine(ServiceLine, DocumentType2, DocumentNo2);
        ServiceLine.CalcSums("Amount Including VAT", Amount, "VAT Base Amount");
        VerifyOrderStatistics(ServiceOrderStatistics, ServiceLine);

        // Verify VAT Amount Line on Page handler.
        ServiceOrderStatistics."No. of VAT Lines_General".DrillDown();
        ServiceOrderStatistics.OK().Invoke();
    end;

    [PageHandler]
    [Scope('OnPrem')]
    procedure ServiceOrderStatNegativeProfitPageHandlerNM(var ServiceOrderStatistics: TestPage "Service Order Statistics")
    begin
        VerifyOrderStatisticsProfit(ServiceOrderStatistics);
    end;

    [PageHandler]
    [Scope('OnPrem')]
    procedure QuantityToInvoicePageHandlerNM(var ServiceOrderStatistics: TestPage "Service Order Statistics")
    var
        ServiceLine: Record "Service Line";
    begin
        FindServiceLine(ServiceLine, DocumentType2, DocumentNo2);
        VerifyOrderStatisticsDetails(ServiceOrderStatistics, ServiceLine);

        // Verify VAT Amount Line on Page handler.
        ServiceOrderStatistics."No. of VAT Lines_Shipping".DrillDown();
        ServiceOrderStatistics.OK().Invoke();
    end;

    [PageHandler]
    [Scope('OnPrem')]
    procedure QuantityToShipPageHandlerNM(var ServiceOrderStatistics: TestPage "Service Order Statistics")
    var
        ServiceLine: Record "Service Line";
    begin
        FindServiceLine(ServiceLine, DocumentType2, DocumentNo2);
        VerifyOrderStatisticsShipping(ServiceOrderStatistics, ServiceLine);

        // Verify VAT Amount Line on Page handler.
        ServiceOrderStatistics."No. of VAT Lines_Shipping".DrillDown();
        ServiceOrderStatistics.OK().Invoke();
    end;

    [ModalPageHandler]
    [Scope('OnPrem')]
    procedure QuoteLinesPageHandler(var ServiceQuoteLines: TestPage "Service Quote Lines")
    begin
        CreateServiceQuoteLine(ServiceQuoteLines, Type2, No2);
        ServiceQuoteLines.CalculateInvoiceDiscount.Invoke();
        ServiceQuoteLines.OK().Invoke();
    end;

    [ModalPageHandler]
    [Scope('OnPrem')]
    procedure QuoteLinesMultiplePageHandler(var ServiceQuoteLines: TestPage "Service Quote Lines")
    begin
        CreateServiceQuoteLine(ServiceQuoteLines, Type2::Item, ItemNo);
        CreateServiceQuoteLine(ServiceQuoteLines, Type2::"G/L Account", GLAccountNo);
        CreateServiceQuoteLine(ServiceQuoteLines, Type2::Resource, ResourceNo);
        CreateServiceQuoteLine(ServiceQuoteLines, Type2::Cost, CostCode);
        ServiceQuoteLines.CalculateInvoiceDiscount.Invoke();
        ServiceQuoteLines.OK().Invoke();
    end;

    [ModalPageHandler]
    [Scope('OnPrem')]
    procedure ServiceLinesPageHandler(var ServiceLines: TestPage "Service Lines")
    begin
        CreateServiceLine(ServiceLines, Type2, No2);
        ServiceLines."Calculate Invoice Discount".Invoke();
        ServiceLines.OK().Invoke();
    end;

    [ModalPageHandler]
    [Scope('OnPrem')]
    procedure ServiceLinesMultiPageHandler(var ServiceLines: TestPage "Service Lines")
    begin
        CreateServiceLine(ServiceLines, Type2::Item, ItemNo);
        CreateServiceLine(ServiceLines, Type2::"G/L Account", GLAccountNo);
        CreateServiceLine(ServiceLines, Type2::Resource, ResourceNo);
        CreateServiceLine(ServiceLines, Type2::Cost, CostCode);
        ServiceLines."Calculate Invoice Discount".Invoke();
        ServiceLines.OK().Invoke();
    end;

    [StrMenuHandler]
    [Scope('OnPrem')]
    procedure ShipAndInvoiceStrMenuHandler(Options: Text[1024]; var Choice: Integer; Instructions: Text[1024])
    begin
        Choice := 3;  // For Ship and Invoice.
    end;

    [StrMenuHandler]
    [Scope('OnPrem')]
    procedure ShipStrMenuHandler(Options: Text[1024]; var Choice: Integer; Instructions: Text[1024])
    begin
        Choice := 1;  // For Ship.
    end;

    [ModalPageHandler]
    [Scope('OnPrem')]
    procedure VATAmountLinesPageHandler(var VATAmountLines: TestPage "VAT Amount Lines")
    begin
        // Verify VAT Amount Line.

        VerifyServiceOrderVATLine(VATAmountLines, DocumentNo2);
        VATAmountLines.OK().Invoke();
    end;
}
