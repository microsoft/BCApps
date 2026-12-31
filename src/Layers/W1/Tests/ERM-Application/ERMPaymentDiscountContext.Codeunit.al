// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Finance.GeneralLedger.Setup.Test;

using Microsoft.Finance.Currency;
using Microsoft.Finance.GeneralLedger.Account;
using Microsoft.Finance.GeneralLedger.Journal;
using Microsoft.Finance.GeneralLedger.Setup;
using Microsoft.Finance.VAT.Calculation;
using Microsoft.Foundation.Enums;
using Microsoft.Purchases.Archive;
using Microsoft.Purchases.Document;
using Microsoft.Purchases.History;
using Microsoft.Purchases.Payables;
using Microsoft.Purchases.Posting;
using Microsoft.Purchases.Setup;
using Microsoft.Sales.Archive;
using Microsoft.Sales.Customer;
using Microsoft.Sales.Document;
using Microsoft.Sales.History;
using Microsoft.Sales.Posting;
using Microsoft.Sales.Receivables;
using Microsoft.Sales.Setup;
using Microsoft.Service.Archive;
using Microsoft.Service.Document;
using Microsoft.Service.History;
using Microsoft.Service.Posting;
using Microsoft.Service.Test;
using Microsoft.Utilities;
using System.Environment.Configuration;
using System.TestLibraries.Upgrade;
using System.Upgrade;

// [FEATURE] [Payment Discount] [Context]
codeunit 134936 "ERM Payment Discount Context"
{
    Subtype = Test;
    EventSubscriberInstance = Manual;
    TestPermissions = NonRestrictive;

    var
        Assert: Codeunit Assert;
        LibraryERM: Codeunit "Library - ERM";
        LibraryJournals: Codeunit "Library - Journals";
        LibrarySales: Codeunit "Library - Sales";
        LibraryPurchase: Codeunit "Library - Purchase";
        LibraryService: Codeunit "Library - Service";
        ExpectedPolicyContextID: Guid;
        ExcludedDiscountAccountNo: Code[20];
        FeatureEnabledForTest: Boolean;
        FailMigrationForTest: Boolean;
        VerifyCapturedPolicyForTest: Boolean;
        MigrationFailureErr: Label 'Forced payment discount migration failure.', Locked = true;

    [Test]
    procedure GlobalConfigurationRequiresCompanyInitialization()
    var
        GLSetup: Record "General Ledger Setup";
    begin
        GLSetup.Get();
        GLSetup."Global Discount Initialized" := false;
        asserterror GLSetup.ConfigureGlobalPaymentDiscount(
            "Payment Discount Method"::"Deduct on Invoice Lines", "Discount Combination"::"Line + Invoice + Payment");
        Assert.ExpectedError('complete the company data update');
    end;

    [Test]
    procedure GlobalMigrationPreservesLegacySelectionUntilConfigured()
    var
        GLSetup: Record "General Ledger Setup";
        SalesHeader: Record "Sales Header" temporary;
        PaymentDiscountContext: Record "Payment Discount Context";
        PaymentDiscountContextMgt: Codeunit "Payment Discount Context Mgt.";
        FeaturePaymentDiscount: Codeunit "Feature - Payment Discount";
        Subscribers: Codeunit "ERM Payment Discount Context";
        ContextID: Guid;
    begin
        EnableGlobalConfigurationForTest(GLSetup, Subscribers);
        GLSetup.TestField("Global Discount Initialized", true);
        GLSetup.TestField("Global Discount Configured", false);
        PaymentDiscountContextMgt.InitializeSalesHeader(SalesHeader, GLSetup);
        ContextID := SalesHeader."Payment Discount Context ID";
        PaymentDiscountContext.Get(ContextID);
        PaymentDiscountContext.TestField("Global Calculation Selected", false);
        PaymentDiscountContext.TestField(Method, GLSetup."Payment Discount Method");
        PaymentDiscountContext.TestField(Combination, GLSetup."Discount Combination");
        FeaturePaymentDiscount.MigrateOpenDocuments();
        PaymentDiscountContextMgt.InitializeSalesHeader(SalesHeader, GLSetup);
        SalesHeader.TestField("Payment Discount Context ID", ContextID);
        UnbindSubscription(Subscribers);
    end;

    [Test]
    procedure GlobalConfigurationIsCapturedOnlyByNewDocuments()
    var
        GLSetup: Record "General Ledger Setup";
        LegacySalesHeader: Record "Sales Header" temporary;
        SalesHeader: Record "Sales Header" temporary;
        PurchaseHeader: Record "Purchase Header" temporary;
        ServiceHeader: Record "Service Header" temporary;
        PaymentDiscountContext: Record "Payment Discount Context";
        PaymentDiscountContextMgt: Codeunit "Payment Discount Context Mgt.";
        Subscribers: Codeunit "ERM Payment Discount Context";
        LegacyContextID: Guid;
        SalesContextID: Guid;
        PurchaseContextID: Guid;
        ServiceContextID: Guid;
    begin
        EnableGlobalConfigurationForTest(GLSetup, Subscribers);
        PaymentDiscountContextMgt.InitializeSalesHeader(LegacySalesHeader, GLSetup);
        LegacyContextID := LegacySalesHeader."Payment Discount Context ID";
        GLSetup.ConfigureGlobalPaymentDiscount(
            "Payment Discount Method"::"Deduct on Invoice Lines", "Discount Combination"::"Line + Invoice + Payment");
        GLSetup.Modify(true);
        PaymentDiscountContextMgt.InitializeSalesHeader(SalesHeader, GLSetup);
        PaymentDiscountContextMgt.InitializePurchaseHeader(PurchaseHeader, GLSetup);
        PaymentDiscountContextMgt.InitializeServiceHeader(ServiceHeader, GLSetup);
        SalesContextID := SalesHeader."Payment Discount Context ID";
        PurchaseContextID := PurchaseHeader."Payment Discount Context ID";
        ServiceContextID := ServiceHeader."Payment Discount Context ID";
        PaymentDiscountContext.Get(SalesContextID);
        PaymentDiscountContext.TestField("Global Calculation Selected", true);
        PaymentDiscountContext.TestField(Method, "Payment Discount Method"::"Deduct on Invoice Lines");
        PaymentDiscountContext.Get(PurchaseContextID);
        PaymentDiscountContext.TestField("Global Calculation Selected", true);
        PaymentDiscountContext.Get(ServiceContextID);
        PaymentDiscountContext.TestField("Global Calculation Selected", true);

        GLSetup.ConfigureGlobalPaymentDiscount("Payment Discount Method"::"Conditional Ledger", "Discount Combination"::" ");
        GLSetup.Modify(true);
        PaymentDiscountContextMgt.InitializeSalesHeader(LegacySalesHeader, GLSetup);
        PaymentDiscountContextMgt.InitializeSalesHeader(SalesHeader, GLSetup);
        PaymentDiscountContextMgt.InitializePurchaseHeader(PurchaseHeader, GLSetup);
        PaymentDiscountContextMgt.InitializeServiceHeader(ServiceHeader, GLSetup);
        LegacySalesHeader.TestField("Payment Discount Context ID", LegacyContextID);
        SalesHeader.TestField("Payment Discount Context ID", SalesContextID);
        PurchaseHeader.TestField("Payment Discount Context ID", PurchaseContextID);
        ServiceHeader.TestField("Payment Discount Context ID", ServiceContextID);
        PaymentDiscountContextMgt.CheckSalesPostingContext(SalesHeader);
        PaymentDiscountContextMgt.CheckPurchasePostingContext(PurchaseHeader);
        PaymentDiscountContextMgt.CheckServicePostingContext(ServiceHeader);
        Assert.AreEqual(95, GLSetup.CalculateLineAmountForVAT(SalesContextID, 100, 5), 'Sales must retain the captured method.');
        Assert.AreEqual(95, GLSetup.CalculateLineAmountForVAT(PurchaseContextID, 100, 5), 'Purchase must retain the captured method.');
        Assert.AreEqual(95, GLSetup.CalculateLineAmountForVAT(ServiceContextID, 100, 5), 'Service must retain the captured method.');
        UnbindSubscription(Subscribers);
    end;

    [Test]
    procedure GlobalConfigurationRejectsInvalidImmediateSetup()
    var
        GLSetup: Record "General Ledger Setup";
        SalesHeader: Record "Sales Header" temporary;
        PaymentDiscountContextMgt: Codeunit "Payment Discount Context Mgt.";
        Subscribers: Codeunit "ERM Payment Discount Context";
    begin
        EnableGlobalConfigurationForTest(GLSetup, Subscribers);
        Commit();
        asserterror GLSetup.ConfigureGlobalPaymentDiscount("Payment Discount Method"::"Deduct on Invoice Lines", "Discount Combination"::" ");
        Assert.ExpectedError('Choose a discount combination');
        GLSetup.Get();
        GLSetup.TestField("Global Discount Configured", false);
        GLSetup."Adjust for Payment Disc." := true;
        asserterror GLSetup.ConfigureGlobalPaymentDiscount(
            "Payment Discount Method"::"Deduct on Invoice Lines", "Discount Combination"::"Line + Invoice + Payment");
        Assert.ExpectedError('Adjust for Payment Disc.');
        GLSetup.Get();
        GLSetup."VAT Tolerance %" := 1;
        asserterror GLSetup.ConfigureGlobalPaymentDiscount(
            "Payment Discount Method"::"Deduct on Invoice Lines", "Discount Combination"::"Line + Invoice + Payment");
        Assert.ExpectedError('VAT Tolerance %');
        GLSetup.Get();
        GLSetup.ConfigureGlobalPaymentDiscount(
            "Payment Discount Method"::"Deduct on Invoice Lines", "Discount Combination"::"Line + Invoice + Payment");
        GLSetup.Modify(true);
        GLSetup."Adjust for Payment Disc." := true;
        GLSetup.Modify();
        asserterror PaymentDiscountContextMgt.InitializeSalesHeader(SalesHeader, GLSetup);
        Assert.ExpectedError('Adjust for Payment Disc.');
        UnbindSubscription(Subscribers);
    end;

    [Test]
    procedure VATRecalculationUsesCapturedImmediateDiscount()
    var
        GLSetup: Record "General Ledger Setup";
        TempVATAmountLine: Record "VAT Amount Line" temporary;
        Currency: Record Currency;
        PaymentDiscountContextMgt: Codeunit "Payment Discount Context Mgt.";
        TotalVATAmount: Decimal;
    begin
        GLSetup.Get();
        TempVATAmountLine."Payment Discount Context ID" := PaymentDiscountContextMgt.CreateContext(
            GLSetup, "Payment Discount Method"::"Deduct on Invoice Lines", "Discount Combination"::"Line + Invoice + Payment");
        TempVATAmountLine."VAT Identifier" := 'VAT20';
        TempVATAmountLine."VAT Calculation Type" := TempVATAmountLine."VAT Calculation Type"::"Normal VAT";
        TempVATAmountLine."VAT %" := 20;
        TempVATAmountLine."Line Amount" := 100;
        TempVATAmountLine."Pmt. Discount Amount" := 5;
        TempVATAmountLine.Insert();
        Currency.Initialize('');
        TempVATAmountLine.UpdateLines(TotalVATAmount, Currency, 1, false, 0, '', false, WorkDate());
        TempVATAmountLine.TestField("VAT Base", 95);
        TempVATAmountLine.TestField("VAT Amount", 19);
        TempVATAmountLine.TestField("Amount Including VAT", 114);

        TempVATAmountLine."Pmt. Discount Amount" := 100;
        TempVATAmountLine.Modify();
        TotalVATAmount := 0;
        TempVATAmountLine.UpdateLines(TotalVATAmount, Currency, 1, false, 0, '', false, WorkDate());
        TempVATAmountLine.TestField("VAT Base", 0);
        TempVATAmountLine.TestField("VAT Amount", 0);
        TempVATAmountLine.TestField("Amount Including VAT", 0);
    end;

    [Test]
    procedure VATRecalculationRejectsMixedCapturedMethods()
    var
        GLSetup: Record "General Ledger Setup";
        TempVATAmountLine: Record "VAT Amount Line" temporary;
        Currency: Record Currency;
        PaymentDiscountContextMgt: Codeunit "Payment Discount Context Mgt.";
        TotalVATAmount: Decimal;
    begin
        GLSetup.Get();
        TempVATAmountLine."VAT Identifier" := 'VAT20';
        TempVATAmountLine."VAT Calculation Type" := TempVATAmountLine."VAT Calculation Type"::"Normal VAT";
        TempVATAmountLine."VAT %" := 20;
        TempVATAmountLine."Line Amount" := 100;
        TempVATAmountLine."Pmt. Discount Amount" := 5;
        TempVATAmountLine."Payment Discount Context ID" := PaymentDiscountContextMgt.CreateContext(
            GLSetup, "Payment Discount Method"::"Deduct on Invoice Lines", "Discount Combination"::"Line + Invoice + Payment");
        TempVATAmountLine.Insert();
        TempVATAmountLine."VAT Identifier" := 'VAT10';
        TempVATAmountLine."VAT %" := 10;
        TempVATAmountLine."Payment Discount Context ID" := PaymentDiscountContextMgt.CreateContext(
            GLSetup, "Payment Discount Method"::"Conditional Ledger", "Discount Combination"::" ");
        TempVATAmountLine.Insert();
        Currency.Initialize('');
        asserterror TempVATAmountLine.UpdateLines(TotalVATAmount, Currency, 1, false, 0, '', false, WorkDate());
        Assert.ExpectedError('incompatible payment discount contexts');
        TempVATAmountLine.FindFirst();
        TempVATAmountLine.TestField("VAT Base", 0);
        TempVATAmountLine.TestField("VAT Amount", 0);
        TempVATAmountLine.TestField("Line Amount", 100);
    end;

    [Test]
    procedure SalesAndPurchaseVATGroupsIncludeImmediateDiscount()
    var
        GLSetup: Record "General Ledger Setup";
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        TempVATAmountLine: Record "VAT Amount Line" temporary;
        PaymentDiscountContextMgt: Codeunit "Payment Discount Context Mgt.";
    begin
        GLSetup.Get();
        CreateSalesPostingDocument(SalesHeader, SalesLine, SalesHeader."Document Type"::Invoice, 1);
        PaymentDiscountContextMgt.InitializeSalesHeader(
            SalesHeader, GLSetup, "Payment Discount Method"::"Deduct on Invoice Lines", "Discount Combination"::"Line + Invoice + Payment");
        SalesHeader.Modify();
        SalesLine."Pmt. Discount Amount" := 5;
        SalesLine.Modify();
        SalesLine.CalcVATAmountLines(0, SalesHeader, SalesLine, TempVATAmountLine);
        TempVATAmountLine.FindFirst();
        TempVATAmountLine.TestField("Pmt. Discount Amount", 5);
        TempVATAmountLine.DeleteAll();
        CreatePurchasePostingDocument(PurchaseHeader, PurchaseLine, PurchaseHeader."Document Type"::Invoice, 1);
        PaymentDiscountContextMgt.InitializePurchaseHeader(
            PurchaseHeader, GLSetup, "Payment Discount Method"::"Deduct on Invoice Lines", "Discount Combination"::"Line + Invoice + Payment");
        PurchaseHeader.Modify();
        PurchaseLine."Pmt. Discount Amount" := 5;
        PurchaseLine.Modify();
        PurchaseLine.CalcVATAmountLines(0, PurchaseHeader, PurchaseLine, TempVATAmountLine);
        TempVATAmountLine.FindFirst();
        TempVATAmountLine.TestField("Pmt. Discount Amount", 5);
    end;

    [Test]
    procedure GlobalImmediateSalesPostingDoesNotOfferSettlementDiscount()
    var
        GLSetup: Record "General Ledger Setup";
        SalesSetup: Record "Sales & Receivables Setup";
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        CustLedgerEntry: Record "Cust. Ledger Entry";
        Subscribers: Codeunit "ERM Payment Discount Context";
        PostedDocumentNo: Code[20];
    begin
        EnableGlobalConfigurationForTest(GLSetup, Subscribers);
        GLSetup.ConfigureGlobalPaymentDiscount(
            "Payment Discount Method"::"Deduct on Invoice Lines", "Discount Combination"::"Line + Invoice + Payment");
        GLSetup.Modify(true);
        SalesSetup.Get();
        SalesSetup."Discount Posting" := SalesSetup."Discount Posting"::"No Discounts";
        SalesSetup.Modify();
        CreateSalesPostingDocument(SalesHeader, SalesLine, SalesHeader."Document Type"::Invoice, 1);
        SalesHeader."Payment Discount %" := 5;
        SalesHeader.Modify(true);
        Codeunit.Run(Codeunit::"Sales-Calc. Discount", SalesLine);
        PostedDocumentNo := LibrarySales.PostSalesDocument(SalesHeader, true, true);
        CustLedgerEntry.SetRange("Document No.", PostedDocumentNo);
        CustLedgerEntry.SetRange("Document Type", CustLedgerEntry."Document Type"::Invoice);
        CustLedgerEntry.FindFirst();
        CustLedgerEntry.TestField("Original Pmt. Disc. Possible", 0);
        CustLedgerEntry.TestField("Remaining Pmt. Disc. Possible", 0);
        CustLedgerEntry.TestField("Pmt. Disc. Given (LCY)", 5);
        UnbindSubscription(Subscribers);
    end;

    [Test]
    procedure GlobalImmediatePurchasePostingDoesNotOfferSettlementDiscount()
    var
        GLSetup: Record "General Ledger Setup";
        PurchSetup: Record "Purchases & Payables Setup";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        VendorLedgerEntry: Record "Vendor Ledger Entry";
        Subscribers: Codeunit "ERM Payment Discount Context";
        PostedDocumentNo: Code[20];
    begin
        EnableGlobalConfigurationForTest(GLSetup, Subscribers);
        GLSetup.ConfigureGlobalPaymentDiscount(
            "Payment Discount Method"::"Deduct on Invoice Lines", "Discount Combination"::"Line + Invoice + Payment");
        GLSetup.Modify(true);
        PurchSetup.Get();
        PurchSetup."Discount Posting" := PurchSetup."Discount Posting"::"No Discounts";
        PurchSetup.Modify();
        CreatePurchasePostingDocument(PurchaseHeader, PurchaseLine, PurchaseHeader."Document Type"::Invoice, 1);
        PurchaseHeader."Payment Discount %" := 5;
        PurchaseHeader.Modify(true);
        Codeunit.Run(Codeunit::"Purch.-Calc.Discount", PurchaseLine);
        PostedDocumentNo := LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, true);
        VendorLedgerEntry.SetRange("Document No.", PostedDocumentNo);
        VendorLedgerEntry.SetRange("Document Type", VendorLedgerEntry."Document Type"::Invoice);
        VendorLedgerEntry.FindFirst();
        VendorLedgerEntry.TestField("Original Pmt. Disc. Possible", 0);
        VendorLedgerEntry.TestField("Remaining Pmt. Disc. Possible", 0);
        VendorLedgerEntry.TestField("Pmt. Disc. Rcd.(LCY)", -5);
        UnbindSubscription(Subscribers);
    end;

    [Test]
    procedure ImmediateServicePostingHandlesZeroNetVATGroup()
    var
        GLSetup: Record "General Ledger Setup";
        ServiceHeader: Record "Service Header";
        ServiceLine: Record "Service Line";
        TempVATAmountLine: Record "VAT Amount Line" temporary;
        TempRemainder: Record "VAT Amount Line" temporary;
        PaymentDiscountContextMgt: Codeunit "Payment Discount Context Mgt.";
        ServAmountsMgt: Codeunit "Serv-Amounts Mgt.";
    begin
        GLSetup.Get();
        CreateServicePostingDocument(ServiceHeader, ServiceLine, ServiceHeader."Document Type"::Invoice, 1);
        PaymentDiscountContextMgt.InitializeServiceHeader(
            ServiceHeader, GLSetup, "Payment Discount Method"::"Deduct on Invoice Lines", "Discount Combination"::"Line + Invoice + Payment");
        ServiceHeader."Prices Including VAT" := false;
        ServiceHeader.Modify();
        ServiceLine."Unit Price" := 100;
        ServiceLine."Line Amount" := 100;
        ServiceLine."Line Discount Amount" := 0;
        ServiceLine."Inv. Discount Amount" := 0;
        ServiceLine."Pmt. Discount Amount" := 100;
        ServiceLine."VAT Calculation Type" := ServiceLine."VAT Calculation Type"::"Normal VAT";
        TempVATAmountLine."VAT Identifier" := ServiceLine."VAT Identifier";
        TempVATAmountLine."VAT Calculation Type" := ServiceLine."VAT Calculation Type";
        TempVATAmountLine."Tax Group Code" := ServiceLine."Tax Group Code";
        TempVATAmountLine.Positive := true;
        TempVATAmountLine."Line Amount" := 100;
        TempVATAmountLine."Pmt. Discount Amount" := 100;
        TempVATAmountLine."Payment Discount Context ID" := ServiceHeader."Payment Discount Context ID";
        TempVATAmountLine.Insert();
        ServAmountsMgt.Initialize('');
        ServAmountsMgt.DivideAmount(0, 1, ServiceHeader, ServiceLine, TempVATAmountLine, TempRemainder);
        ServiceLine.TestField(Amount, 0);
        ServiceLine.TestField("Amount Including VAT", 0);
        ServiceHeader."Prices Including VAT" := true;
        ServAmountsMgt.DivideAmount(0, 1, ServiceHeader, ServiceLine, TempVATAmountLine, TempRemainder);
        ServiceLine.TestField(Amount, 0);
        ServiceLine.TestField("Amount Including VAT", 0);
    end;

    local procedure EnableGlobalConfigurationForTest(var GLSetup: Record "General Ledger Setup"; var Subscribers: Codeunit "ERM Payment Discount Context")
    var
        FeaturePaymentDiscount: Codeunit "Feature - Payment Discount";
    begin
        GLSetup.Get();
        GLSetup."Global Discount Initialized" := false;
        GLSetup."Global Discount Configured" := false;
        GLSetup."Adjust for Payment Disc." := false;
        GLSetup."VAT Tolerance %" := 0;
        GLSetup.Modify();
        Subscribers.SetFeatureEnabledForTest(true);
        BindSubscription(Subscribers);
        FeaturePaymentDiscount.MigrateOpenDocuments();
        GLSetup.Get();
    end;

    [Test]
    procedure SalesLineDiscountCalculationUsesSnapshotWithoutInvoiceSetup()
    var
        GLSetup: Record "General Ledger Setup";
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        PaymentDiscountContextMgt: Codeunit "Payment Discount Context Mgt.";
    begin
        CreateSalesPostingDocument(SalesHeader, SalesLine, SalesHeader."Document Type"::Invoice, 1);
        GLSetup.Get();
        PaymentDiscountContextMgt.InitializeSalesHeader(
            SalesHeader, GLSetup, "Payment Discount Method"::"Deduct on Invoice Lines", "Discount Combination"::"Line + Invoice + Payment");
        SalesHeader."Payment Discount %" := 5;
        SalesHeader."Invoice Disc. Code" := NewDocumentNo();
        SalesHeader.Modify(true);
        SalesLine.Validate("Line Discount %", 20);
        SalesLine.Validate("Allow Invoice Disc.", false);
        SalesLine.Modify(true);

        Codeunit.Run(Codeunit::"Sales-Calc. Discount", SalesLine);
        SalesLine.Get(SalesLine."Document Type", SalesLine."Document No.", SalesLine."Line No.");
        SalesLine.TestField("Pmt. Discount Amount", 5);
        SalesLine.TestField("Inv. Discount Amount", 0);
        Codeunit.Run(Codeunit::"Sales-Calc. Discount", SalesLine);
        SalesLine.Get(SalesLine."Document Type", SalesLine."Document No.", SalesLine."Line No.");
        SalesLine.TestField("Pmt. Discount Amount", 5);
    end;

    [Test]
    procedure PurchaseLineDiscountCalculationUsesSnapshotWithoutInvoiceSetup()
    var
        GLSetup: Record "General Ledger Setup";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        PaymentDiscountContextMgt: Codeunit "Payment Discount Context Mgt.";
    begin
        CreatePurchasePostingDocument(PurchaseHeader, PurchaseLine, PurchaseHeader."Document Type"::Invoice, 1);
        GLSetup.Get();
        PaymentDiscountContextMgt.InitializePurchaseHeader(
            PurchaseHeader, GLSetup, "Payment Discount Method"::"Deduct on Invoice Lines", "Discount Combination"::"Line + Invoice + Payment");
        PurchaseHeader."Payment Discount %" := 5;
        PurchaseHeader."Invoice Disc. Code" := NewDocumentNo();
        PurchaseHeader.Modify(true);
        PurchaseLine.Validate("Line Discount %", 20);
        PurchaseLine.Validate("Allow Invoice Disc.", false);
        PurchaseLine.Modify(true);

        Codeunit.Run(Codeunit::"Purch.-Calc.Discount", PurchaseLine);
        PurchaseLine.Get(PurchaseLine."Document Type", PurchaseLine."Document No.", PurchaseLine."Line No.");
        PurchaseLine.TestField("Pmt. Discount Amount", 5);
        PurchaseLine.TestField("Inv. Discount Amount", 0);
        Codeunit.Run(Codeunit::"Purch.-Calc.Discount", PurchaseLine);
        PurchaseLine.Get(PurchaseLine."Document Type", PurchaseLine."Document No.", PurchaseLine."Line No.");
        PurchaseLine.TestField("Pmt. Discount Amount", 5);
    end;

    [Test]
    procedure ServiceLineDiscountCalculationUsesSnapshotWithoutInvoiceSetup()
    var
        GLSetup: Record "General Ledger Setup";
        ServiceHeader: Record "Service Header";
        ServiceLine: Record "Service Line";
        CustomerPostingGroup: Record "Customer Posting Group";
        PaymentDiscountContextMgt: Codeunit "Payment Discount Context Mgt.";
    begin
        CreateServicePostingDocument(ServiceHeader, ServiceLine, ServiceHeader."Document Type"::Invoice, 1);
        CustomerPostingGroup.Get(ServiceHeader."Customer Posting Group");
        CustomerPostingGroup."Service Charge Acc." := LibraryERM.CreateGLAccountWithSalesSetup();
        CustomerPostingGroup.Modify(true);
        GLSetup.Get();
        PaymentDiscountContextMgt.InitializeServiceHeader(
            ServiceHeader, GLSetup, "Payment Discount Method"::"Deduct on Invoice Lines", "Discount Combination"::"Line + Invoice + Payment");
        ServiceHeader."Payment Discount %" := 5;
        ServiceHeader."Invoice Disc. Code" := NewDocumentNo();
        ServiceHeader.Modify(true);
        ServiceLine.Validate("Line Discount %", 20);
        ServiceLine.Validate("Allow Invoice Disc.", false);
        ServiceLine.Modify(true);

        Codeunit.Run(Codeunit::"Service-Calc. Discount", ServiceLine);
        ServiceLine.Get(ServiceLine."Document Type", ServiceLine."Document No.", ServiceLine."Line No.");
        ServiceLine.TestField("Pmt. Discount Amount", 5);
        ServiceLine.TestField("Inv. Discount Amount", 0);
        Codeunit.Run(Codeunit::"Service-Calc. Discount", ServiceLine);
        ServiceLine.Get(ServiceLine."Document Type", ServiceLine."Document No.", ServiceLine."Line No.");
        ServiceLine.TestField("Pmt. Discount Amount", 5);
    end;

    [Test]
    procedure InvoiceLinePreparationKeepsConditionalDocumentAllocation()
    var
        GLSetup: Record "General Ledger Setup";
        PaymentDiscountContextMgt: Codeunit "Payment Discount Context Mgt.";
        PaymentDiscountPolicy: Codeunit "Payment Discount Policy";
        DocumentContextID: Guid;
        DeductionContextID: Guid;
    begin
        DocumentContextID := PaymentDiscountContextMgt.CreateContext(
            GLSetup, "Payment Discount Method"::"Conditional Document", "Discount Combination"::" ");
        DeductionContextID := PaymentDiscountContextMgt.CreateContext(
            GLSetup, "Payment Discount Method"::"Deduct on Invoice Lines", "Discount Combination"::"Line + Invoice + Payment");
        Assert.IsFalse(GLSetup.ShouldCalculatePaymentDiscountOnLines(DocumentContextID),
            'Conditional document allocation must not select immediate invoice deduction.');
        Assert.IsFalse(PaymentDiscountPolicy.UseInvoiceLineDiscountCalculation(DocumentContextID, GLSetup),
            'The legacy ES preparation adapter must not clear conditional document discounts.');
        Assert.IsTrue(GLSetup.ShouldCalculatePaymentDiscountOnLines(DeductionContextID),
            'The captured invoice-line method must be selected without live feature enablement.');
        Assert.IsTrue(PaymentDiscountPolicy.UseInvoiceLineDiscountCalculation(DeductionContextID, GLSetup),
            'Captured invoice deduction must prepare lines in every country.');
        asserterror GLSetup.ShouldCalculatePaymentDiscountOnLines(CreateGuid());
        Assert.ExpectedError('does not exist');
    end;

    [Test]
    procedure InvoiceLinePreparationKeepsExcludedAccountDiscount()
    var
        GLSetup: Record "General Ledger Setup";
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        PaymentDiscountContextMgt: Codeunit "Payment Discount Context Mgt.";
    begin
        CreateSalesPostingDocument(SalesHeader, SalesLine, SalesHeader."Document Type"::Invoice, 1);
        GLSetup.Get();
        PaymentDiscountContextMgt.InitializeSalesHeader(
            SalesHeader, GLSetup, "Payment Discount Method"::"Deduct on Invoice Lines", "Discount Combination"::"Line + Invoice + Payment");
        SalesHeader."Payment Discount %" := 5;
        SalesHeader."Invoice Disc. Code" := NewDocumentNo();
        SalesHeader.Modify(true);
        SalesLine."Pmt. Discount Amount" := 7;
        SalesLine.Modify();
        ExcludedDiscountAccountNo := SalesLine."No.";
        BindSubscription(this);

        Codeunit.Run(Codeunit::"Sales-Calc. Discount", SalesLine);
        SalesLine.Get(SalesLine."Document Type", SalesLine."Document No.", SalesLine."Line No.");
        SalesLine.TestField("Pmt. Discount Amount", 7);

        Clear(ExcludedDiscountAccountNo);
        UnbindSubscription(this);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Payment Discount Policy", 'OnResolveAccountDiscountExclusion', '', false, false)]
    local procedure ExcludeDiscountAccount(AccountNo: Code[20]; var Excluded: Boolean)
    begin
        if (ExcludedDiscountAccountNo <> '') and (AccountNo = ExcludedDiscountAccountNo) then
            Excluded := true;
    end;

    [Test]
    procedure CapturedPolicyKeepsInvoiceCombinationWithoutEnablement()
    var
        GLSetup: Record "General Ledger Setup";
        PaymentDiscountContextMgt: Codeunit "Payment Discount Context Mgt.";
        AdditiveContextID: Guid;
        SequentialContextID: Guid;
        AdditiveRemainder: Decimal;
        SequentialRemainder: Decimal;
    begin
        AdditiveContextID := PaymentDiscountContextMgt.CreateContext(
            GLSetup, "Payment Discount Method"::"Conditional Ledger", "Discount Combination"::"Line + Invoice + Payment");
        SequentialContextID := PaymentDiscountContextMgt.CreateContext(
            GLSetup, "Payment Discount Method"::"Conditional Ledger", "Discount Combination"::"Line * Invoice * Payment");

        Assert.AreEqual(9, GLSetup.CalculateInvoiceDiscount(AdditiveContextID, 100.03, 20, 7.5, 0.01, AdditiveRemainder),
            'The invoice discount must use the captured additive base without feature enablement.');
        Assert.AreEqual(7.5, GLSetup.CalculateInvoiceDiscount(SequentialContextID, 100.03, 20, 7.5, 0.01, SequentialRemainder),
            'Interleaved documents must select their own captured combination.');
        Assert.AreEqual(0.00225, AdditiveRemainder, 'The additive remainder must remain caller-owned.');
        Assert.AreEqual(0.00225, SequentialRemainder, 'The sequential remainder must remain caller-owned.');
        Assert.AreEqual(9, GLSetup.CalculateInvoiceDiscount(AdditiveContextID, 100.03, 20, 7.5, 0.01, AdditiveRemainder),
            'A later call must retain its own accumulated rounding remainder.');
        Assert.AreEqual(9.01, GLSetup.CalculateInvoiceDiscount(AdditiveContextID, 100.03, 20, 7.5, 0.01, AdditiveRemainder),
            'The accumulated remainder must eventually carry into the rounded discount.');
    end;

    [Test]
    procedure CapturedPolicyDeductsOnlyInvoiceLineMethod()
    var
        GLSetup: Record "General Ledger Setup";
        PaymentDiscountContextMgt: Codeunit "Payment Discount Context Mgt.";
        LedgerContextID: Guid;
        DocumentContextID: Guid;
        DeductionContextID: Guid;
        Remainder: Decimal;
    begin
        LedgerContextID := PaymentDiscountContextMgt.CreateContext(
            GLSetup, "Payment Discount Method"::"Conditional Ledger", "Discount Combination"::" ");
        DocumentContextID := PaymentDiscountContextMgt.CreateContext(
            GLSetup, "Payment Discount Method"::"Conditional Document", "Discount Combination"::" ");
        DeductionContextID := PaymentDiscountContextMgt.CreateContext(
            GLSetup, "Payment Discount Method"::"Deduct on Invoice Lines", "Discount Combination"::"Line + Invoice + Payment");

        Assert.AreEqual(100, GLSetup.CalculateLineAmountForVAT(LedgerContextID, 100, 6),
            'A conditional ledger discount must not reduce the invoice amount.');
        Assert.AreEqual(100, GLSetup.CalculateLineAmountForVAT(DocumentContextID, 100, 6),
            'A conditional document discount must not reduce the invoice amount.');
        Assert.AreEqual(94, GLSetup.CalculateLineAmountForVAT(DeductionContextID, 100, 6),
            'The captured invoice-line method must deduct the supplied discount.');
        Assert.AreEqual(6, GLSetup.CalculateLinePaymentDiscount(DeductionContextID, 100, 20, 10, 5, Remainder),
            'The line payment discount must use the captured combination.');
        Assert.AreEqual(0, GLSetup.CalculateLinePaymentDiscount(DocumentContextID, 100, 20, 10, 5, Remainder),
            'A preceding invoice-line calculation must not leak into document allocation.');
    end;

    [Test]
    procedure ContextPolicyRejectsMissingSnapshotAndKeepsLegacyFallback()
    var
        GLSetup: Record "General Ledger Setup";
        BlankContextID: Guid;
        LegacyRemainder: Decimal;
        ContextRemainder: Decimal;
    begin
        asserterror GLSetup.CalculateLineAmountForVAT(CreateGuid(), 100, 6);
        Assert.ExpectedError('does not exist');
        Assert.AreEqual(GLSetup.CalculateLineAmountForVAT(100, 6),
            GLSetup.CalculateLineAmountForVAT(BlankContextID, 100, 6),
            'A null context must preserve the existing country policy.');
        Assert.AreEqual(GLSetup.CalculateInvoiceDiscount(100, 20, 7.5, 0.01, LegacyRemainder),
            GLSetup.CalculateInvoiceDiscount(BlankContextID, 100, 20, 7.5, 0.01, ContextRemainder),
            'A null context must preserve the existing country invoice formula.');
        Assert.AreEqual(LegacyRemainder, ContextRemainder, 'Legacy rounding behavior must remain unchanged.');
    end;

    [Test]
    procedure CapturedPolicyExtensionReceivesSnapshotWithoutMutatingSetup()
    var
        GLSetup: Record "General Ledger Setup";
        PaymentDiscountContextMgt: Codeunit "Payment Discount Context Mgt.";
        Remainder: Decimal;
    begin
        GLSetup."Pmt. Disc. Excl. VAT" := true;
        ExpectedPolicyContextID := PaymentDiscountContextMgt.CreateContext(
            GLSetup, "Payment Discount Method"::"Conditional Ledger", "Discount Combination"::"Line + Invoice + Payment");
        GLSetup."Pmt. Disc. Excl. VAT" := false;
        BindSubscription(this);
        VerifyCapturedPolicyForTest := true;

        Assert.AreEqual(7.5, GLSetup.CalculateInvoiceDiscount(ExpectedPolicyContextID, 100, 20, 7.5, 0.01, Remainder),
            'The additive captured extension point must be able to select a different policy.');
        Assert.IsFalse(GLSetup."Pmt. Disc. Excl. VAT", 'Projection must not mutate the caller''s setup record.');

        VerifyCapturedPolicyForTest := false;
        UnbindSubscription(this);
    end;

    [EventSubscriber(ObjectType::Table, Database::"General Ledger Setup", 'OnAfterGetContextPaymentDiscountPolicy', '', false, false)]
    local procedure VerifyCapturedPolicySetup(GLSetup: Record "General Ledger Setup"; ContextID: Guid; var PaymentDiscountPolicy: Interface "Payment Discount Policy")
    var
        DefaultPaymentDiscountPolicy: Codeunit "Payment Discount Policy";
    begin
        if not VerifyCapturedPolicyForTest then
            exit;
        Assert.AreEqual(ExpectedPolicyContextID, ContextID, 'Extensions must receive the selected context ID.');
        Assert.IsTrue(GLSetup."Pmt. Disc. Excl. VAT", 'Extensions must receive the captured VAT settings, not live setup.');
        PaymentDiscountPolicy := DefaultPaymentDiscountPolicy;
    end;

    [Test]
    procedure DocumentAllocationUsesCapturedMethodWithoutEnablement()
    var
        GLSetup: Record "General Ledger Setup";
        PaymentDiscountAllocation: Codeunit "Payment Discount Allocation";
        PaymentDiscountContextMgt: Codeunit "Payment Discount Context Mgt.";
    begin
        Assert.IsTrue(PaymentDiscountAllocation.UseDocumentAllocation(
            PaymentDiscountContextMgt.CreateContext(GLSetup, "Payment Discount Method"::"Conditional Document", "Discount Combination"::" ")),
            'Captured document allocation must not depend on live feature enablement.');
        Assert.IsFalse(PaymentDiscountAllocation.UseDocumentAllocation(
            PaymentDiscountContextMgt.CreateContext(GLSetup, "Payment Discount Method"::"Conditional Ledger", "Discount Combination"::" ")),
            'A captured ledger method must not select document allocation, including in BE.');
        asserterror PaymentDiscountAllocation.UseDocumentAllocation(CreateGuid());
        Assert.ExpectedError('does not exist');
    end;

    [Test]
    procedure DocumentAllocationReconcilesSignedGroupRemainders()
    var
        TempVATAmountLine: Record "VAT Amount Line" temporary;
        TempRemainder: Record "VAT Amount Line" temporary;
        PaymentDiscountAllocation: Codeunit "Payment Discount Allocation";
        Sign: Integer;
    begin
        for Sign := -1 to 1 do
            if Sign <> 0 then begin
                Clear(TempVATAmountLine);
                Clear(TempRemainder);
                TempVATAmountLine."Line Amount" := Sign * 0.5;
                TempVATAmountLine."VAT Base" := Sign * 0.5;
                TempVATAmountLine."Amount Including VAT" := Sign * 0.6;
                Assert.AreEqual(Sign * 0.25,
                    PaymentDiscountAllocation.AllocateVATBase(TempVATAmountLine, Sign * 0.25, Sign * 0.25, 20, 2, 0.01, TempRemainder),
                    'The first VAT base must retain its rounding remainder.');
                Assert.AreEqual(Sign * 0.24,
                    PaymentDiscountAllocation.AllocateVATBase(TempVATAmountLine, Sign * 0.25, Sign * 0.25, 20, 2, 0.01, TempRemainder),
                    'VAT bases must reconcile to the group base, not independently rounded line bases.');
                Assert.AreEqual(0, TempRemainder."VAT Base (Lowered)", 'The VAT base remainder must reconcile.');
                Assert.AreEqual(Sign * 0.01,
                    PaymentDiscountAllocation.AllocatePaymentDiscount(TempVATAmountLine, Sign * 0.25, 2, false, 0.01, TempRemainder),
                    'The first conditional discount must retain its rounding remainder.');
                Assert.AreEqual(0,
                    PaymentDiscountAllocation.AllocatePaymentDiscount(TempVATAmountLine, Sign * 0.25, 2, false, 0.01, TempRemainder),
                    'Conditional discounts must reconcile to the group discount.');
                Assert.AreEqual(0, TempRemainder."Pmt. Discount Amount", 'The payment discount remainder must reconcile.');
                Assert.AreEqual(Sign * 0.25,
                    PaymentDiscountAllocation.CalculateCumulativeVATBase(Sign * 0.25, 0, 0, 20, 2, 0.01),
                    'The first cumulative VAT base must use currency rounding.');
                Assert.AreEqual(Sign * 0.24,
                    PaymentDiscountAllocation.CalculateCumulativeVATBase(Sign * 0.25, Sign * 0.25, Sign * 0.25, 20, 2, 0.01),
                    'Cumulative VAT bases must consume earlier rounding.');
            end;
    end;

    [Test]
    procedure DocumentAllocationKeepsCurrencyAndZeroGroupBoundaries()
    var
        TempVATAmountLine: Record "VAT Amount Line" temporary;
        TempRemainder: Record "VAT Amount Line" temporary;
        PaymentDiscountAllocation: Codeunit "Payment Discount Allocation";
        Remainder: Decimal;
    begin
        TempVATAmountLine."Line Amount" := 100;
        TempVATAmountLine."VAT Base" := 100;
        TempVATAmountLine."Amount Including VAT" := 120;
        Assert.AreEqual(2.4,
            PaymentDiscountAllocation.AllocatePaymentDiscount(TempVATAmountLine, 100, 2, true, 0.01, TempRemainder),
            'VAT adjustment must use the VAT-inclusive sales/purchase discount base.');
        Assert.AreEqual(0.05, PaymentDiscountAllocation.AllocatePaymentDiscountAmount(2.5, 1.25, 2.5, 2, 0.05, Remainder),
            'Document discounts must use currency precision rather than the invoice-line formula precision.');
        Assert.AreEqual(0, PaymentDiscountAllocation.AllocatePaymentDiscountAmount(2.5, 1.25, 2.5, 2, 0.05, Remainder),
            'The second allocation must consume the currency rounding remainder.');
        Assert.AreEqual(0, Remainder, 'Currency rounding must reconcile.');
        Remainder := 0.003;
        Assert.AreEqual(0, PaymentDiscountAllocation.AllocatePaymentDiscountAmount(100, 0, 0, 2, 0.01, Remainder),
            'An empty group must not allocate a discount.');
        Assert.AreEqual(0.003, Remainder, 'An empty group must not consume a different allocation remainder.');
        TempVATAmountLine."Line Amount" := 0;
        TempRemainder."VAT Base (Lowered)" := 0.003;
        Assert.AreEqual(10, PaymentDiscountAllocation.AllocateVATBase(TempVATAmountLine, 0, 10, 20, 2, 0.01, TempRemainder),
            'An empty VAT group must use the line amount without dividing by zero.');
        Assert.AreEqual(10, PaymentDiscountAllocation.AllocateVATBase(TempVATAmountLine, 10, 10, 0, 2, 0.01, TempRemainder),
            'Zero-rate VAT must not lower the line base.');
        Assert.AreEqual(0.003, TempRemainder."VAT Base (Lowered)", 'Fallbacks must retain the VAT base remainder.');
    end;

    [Test]
    procedure SystemCreatedJournalRetainsDocumentDiscount()
    var
        GLSetup: Record "General Ledger Setup";
        PaymentDiscountContextMgt: Codeunit "Payment Discount Context Mgt.";
    begin
        PostCustomerJournalAndCheckDiscount(
            PaymentDiscountContextMgt.CreateContext(GLSetup, "Payment Discount Method"::"Conditional Document", "Discount Combination"::" "), 10, true);
    end;

    [Test]
    procedure ManualJournalStillCalculatesConditionalDiscount()
    var
        GLSetup: Record "General Ledger Setup";
        PaymentDiscountContextMgt: Codeunit "Payment Discount Context Mgt.";
    begin
        PostCustomerJournalAndCheckDiscount(
            PaymentDiscountContextMgt.CreateContext(GLSetup, "Payment Discount Method"::"Conditional Document", "Discount Combination"::" "), 12, false);
    end;

    [Test]
    procedure ServiceDocumentAllocationKeepsDiscountConditional()
    var
        GLSetup: Record "General Ledger Setup";
        ServiceHeader: Record "Service Header";
        ServiceLine: Record "Service Line";
        ServiceLineToPost: Record "Service Line";
        TempVATAmountLine: Record "VAT Amount Line" temporary;
        TempRemainder: Record "VAT Amount Line" temporary;
        PaymentDiscountContextMgt: Codeunit "Payment Discount Context Mgt.";
        ServAmountsMgt: Codeunit "Serv-Amounts Mgt.";
        TotalVATBase: Decimal;
        TotalDiscount: Decimal;
        LineIndex: Integer;
        AllocationIndex: Integer;
        PricesIncludingVAT: Boolean;
    begin
        for LineIndex := 0 to 1 do begin
            PricesIncludingVAT := LineIndex = 1;
            CreateServicePostingDocument(ServiceHeader, ServiceLine, ServiceHeader."Document Type"::Invoice, 1);
            GLSetup."Adjust for Payment Disc." := true;
            PaymentDiscountContextMgt.InitializeServiceHeader(ServiceHeader, GLSetup, "Payment Discount Method"::"Conditional Document", "Discount Combination"::" ");
            ServiceHeader."Prices Including VAT" := PricesIncludingVAT;
            ServiceHeader."Payment Discount %" := 2;
            ServiceHeader."VAT Base Discount %" := 2;
            ServiceHeader.Modify(true);
            ServiceLine."VAT %" := 20;
            ServiceLine."VAT Calculation Type" := ServiceLine."VAT Calculation Type"::"Normal VAT";
            ServiceLine."Unit Price" := 0.25;
            if PricesIncludingVAT then
                ServiceLine."Unit Price" := 0.3;
            ServiceLine."Line Amount" := ServiceLine."Unit Price";
            ServiceLine."Line Discount Amount" := 0;
            ServiceLine."Inv. Discount Amount" := 0;
            ServiceLine."Pmt. Discount Amount" := 0.1;
            TempVATAmountLine.DeleteAll();
            Clear(TempVATAmountLine);
            TempVATAmountLine."VAT Identifier" := ServiceLine."VAT Identifier";
            TempVATAmountLine."VAT Calculation Type" := ServiceLine."VAT Calculation Type";
            TempVATAmountLine."Tax Group Code" := ServiceLine."Tax Group Code";
            TempVATAmountLine.Positive := true;
            TempVATAmountLine."VAT %" := 20;
            TempVATAmountLine."Line Amount" := 2 * ServiceLine."Line Amount";
            TempVATAmountLine."VAT Base" := 0.5;
            TempVATAmountLine."VAT Amount" := 0.1;
            TempVATAmountLine."Amount Including VAT" := 0.6;
            TempVATAmountLine."Pmt. Discount Amount" := 0.01;
            TempVATAmountLine."Payment Discount Context ID" := ServiceHeader."Payment Discount Context ID";
            TempVATAmountLine.Insert();
            TempRemainder.DeleteAll();
            TotalVATBase := 0;
            TotalDiscount := 0;
            ServAmountsMgt.Initialize('');
            for AllocationIndex := 1 to 2 do begin
                ServiceLineToPost := ServiceLine;
                ServAmountsMgt.DivideAmount(0, 1, ServiceHeader, ServiceLineToPost, TempVATAmountLine, TempRemainder);
                ServiceLineToPost.TestField(Amount, 0.25);
                ServiceLineToPost.TestField("Amount Including VAT", 0.3);
                TotalVATBase += ServiceLineToPost."VAT Base Amount";
                TotalDiscount += ServiceLineToPost."Pmt. Discount Amount";
            end;
            Assert.AreEqual(0.49, TotalVATBase, 'Service posting VAT bases must reconcile to the lowered group base.');
            Assert.AreEqual(0.01, TotalDiscount, 'Service discounts must retain the VAT-exclusive base even with VAT adjustment.');
            TempVATAmountLine.DeleteAll();
            TempVATAmountLine."Line Amount" := 100;
            ServiceLine."Unit Price" := 100;
            if PricesIncludingVAT then begin
                TempVATAmountLine."Line Amount" := 119.6;
                ServiceLine."Unit Price" := 119.6;
            end;
            ServiceLine."Line Amount" := ServiceLine."Unit Price";
            TempVATAmountLine."VAT Base" := 100;
            TempVATAmountLine."VAT Amount" := 19.6;
            TempVATAmountLine."Amount Including VAT" := 119.6;
            TempVATAmountLine.Insert();
            TempRemainder.DeleteAll();
            ServAmountsMgt.DivideAmount(0, 1, ServiceHeader, ServiceLine, TempVATAmountLine, TempRemainder);
            ServiceLine.TestField(Amount, 100);
            ServiceLine.TestField("VAT Base Amount", 98);
            ServiceLine.TestField("Amount Including VAT", 119.6);
            ServiceLine.TestField("Pmt. Discount Amount", 2);
            ServAmountsMgt.Finalize();
        end;
    end;

    [Test]
    procedure ServiceVATIncludingPricesCarryLoweredBaseRemainder()
    var
        GLSetup: Record "General Ledger Setup";
        ServiceHeader: Record "Service Header";
        ServiceLine: Record "Service Line";
        SecondServiceLine: Record "Service Line";
        TempVATAmountLine: Record "VAT Amount Line" temporary;
        PaymentDiscountContextMgt: Codeunit "Payment Discount Context Mgt.";
    begin
        CreateServicePostingDocument(ServiceHeader, ServiceLine, ServiceHeader."Document Type"::Invoice, 1);
        PaymentDiscountContextMgt.InitializeServiceHeader(ServiceHeader, GLSetup, "Payment Discount Method"::"Conditional Document", "Discount Combination"::" ");
        ServiceHeader."Prices Including VAT" := true;
        ServiceHeader."VAT Base Discount %" := 2;
        ServiceHeader.Modify(true);
        ServiceLine.Validate("Unit Price", 0.3);
        ServiceLine."VAT %" := 20;
        ServiceLine."VAT Calculation Type" := ServiceLine."VAT Calculation Type"::"Normal VAT";
        ServiceLine.Modify();
        LibraryService.CreateServiceLineWithQuantity(
            SecondServiceLine, ServiceHeader, ServiceLine.Type, ServiceLine."No.", 1);
        SecondServiceLine.Validate("Unit Price", 0.3);
        SecondServiceLine."VAT %" := 20;
        SecondServiceLine."VAT Calculation Type" := SecondServiceLine."VAT Calculation Type"::"Normal VAT";
        SecondServiceLine.Modify();
        TempVATAmountLine."VAT Identifier" := ServiceLine."VAT Identifier";
        TempVATAmountLine."VAT Calculation Type" := ServiceLine."VAT Calculation Type";
        TempVATAmountLine."Tax Group Code" := ServiceLine."Tax Group Code";
        TempVATAmountLine.Positive := true;
        TempVATAmountLine."VAT %" := 20;
        TempVATAmountLine."Line Amount" := 0.6;
        TempVATAmountLine."VAT Base" := 0.5;
        TempVATAmountLine."VAT Amount" := 0.1;
        TempVATAmountLine."Amount Including VAT" := 0.6;
        TempVATAmountLine."Payment Discount Context ID" := ServiceHeader."Payment Discount Context ID";
        TempVATAmountLine.Modified := true;
        TempVATAmountLine.Insert();

        ServiceLine.UpdateVATOnLines(0, ServiceHeader, ServiceLine, TempVATAmountLine);

        ServiceLine.Get(ServiceLine."Document Type", ServiceLine."Document No.", ServiceLine."Line No.");
        SecondServiceLine.Get(SecondServiceLine."Document Type", SecondServiceLine."Document No.", SecondServiceLine."Line No.");
        Assert.AreEqual(0.49, ServiceLine."VAT Base Amount" + SecondServiceLine."VAT Base Amount",
            'VAT-inclusive service lines must carry the remainder after rounding, not before setting the line base.');
    end;

    [Test]
    procedure SharedDiscountFormulasPreserveBothSigns()
    begin
        VerifySharedDiscountFormula("Discount Combination"::"Line + Invoice + Payment", 12, 6);
        VerifySharedDiscountFormula("Discount Combination"::"Line + Invoice * Payment", 12, 4.4);
        VerifySharedDiscountFormula("Discount Combination"::"Line * Invoice + Payment", 10, 6);
        VerifySharedDiscountFormula("Discount Combination"::"Line * Invoice * Payment", 10, 4.5);
    end;

    local procedure VerifySharedDiscountFormula(Combination: Enum "Discount Combination"; ExpectedInvoiceDiscount: Decimal; ExpectedPaymentDiscount: Decimal)
    var
        PaymentDiscountPolicy: Codeunit "Payment Discount Policy";
        InvoiceDiscount: Decimal;
        InvoiceRemainder: Decimal;
        PaymentRemainder: Decimal;
        Sign: Integer;
    begin
        for Sign := -1 to 1 do
            if Sign <> 0 then begin
                InvoiceRemainder := 0;
                PaymentRemainder := 0;
                InvoiceDiscount := PaymentDiscountPolicy.CalculateInvoiceDiscount(Combination, Sign * 100, Sign * 20, 10, 0.00001, InvoiceRemainder);
                Assert.AreEqual(Sign * ExpectedInvoiceDiscount, InvoiceDiscount, 'The shared invoice discount must retain its formula base.');
                Assert.AreEqual(Sign * ExpectedPaymentDiscount,
                    PaymentDiscountPolicy.CalculateLinePaymentDiscount(Combination, Sign * 100, Sign * 20, InvoiceDiscount, 5, PaymentRemainder),
                    'The shared payment discount must retain its formula base.');
                Assert.AreEqual(0, InvoiceRemainder, 'The exact invoice formula must not leave a remainder.');
                Assert.AreEqual(0, PaymentRemainder, 'The exact payment formula must not leave a remainder.');
            end;
    end;

    [Test]
    procedure SharedDiscountRemaindersKeepSeparateRoundingScopes()
    var
        PaymentDiscountPolicy: Codeunit "Payment Discount Policy";
        Remainder: Decimal;
        Sign: Integer;
    begin
        for Sign := -1 to 1 do
            if Sign <> 0 then begin
                Remainder := 0;
                Assert.AreEqual(Sign * 0.05,
                    PaymentDiscountPolicy.CalculateInvoiceDiscount("Discount Combination"::" ", Sign * 1.25, 0, 2, 0.05, Remainder),
                    'Invoice discounts must use currency rounding.');
                Assert.AreEqual(-Sign * 0.025, Remainder, 'The invoice rounding remainder must carry to the next group.');
                Assert.AreEqual(0,
                    PaymentDiscountPolicy.CalculateInvoiceDiscount("Discount Combination"::" ", Sign * 1.25, 0, 2, 0.05, Remainder),
                    'The next group must consume the invoice remainder.');
                Assert.AreEqual(0, Remainder, 'The invoice remainder must reconcile.');
                Assert.AreEqual(Sign * 0.01,
                    PaymentDiscountPolicy.CalculateLinePaymentDiscount("Discount Combination"::"Line * Invoice * Payment", Sign * 0.05, 0, 0, 10, Remainder),
                    'Payment discounts must retain rounding to 0.01.');
                Assert.AreEqual(-Sign * 0.005, Remainder, 'The payment rounding remainder must carry to the next line.');
                Assert.AreEqual(0,
                    PaymentDiscountPolicy.CalculateLinePaymentDiscount("Discount Combination"::"Line * Invoice * Payment", Sign * 0.05, 0, 0, 10, Remainder),
                    'The next line must consume the payment remainder.');
                Assert.AreEqual(0, Remainder, 'The payment remainder must reconcile.');
                Remainder := Sign * 0.003;
                Assert.AreEqual(0,
                    PaymentDiscountPolicy.CalculateLinePaymentDiscount("Discount Combination"::"Line + Invoice + Payment", 0, Sign * 20, Sign * 10, 5, Remainder),
                    'A zero line must not generate a payment discount.');
                Assert.AreEqual(Sign * 0.003, Remainder, 'A zero line must retain the payment remainder.');
            end;
    end;

    [Test]
    procedure SharedLineDiscountRejectsBlankBeforeZeroAmount()
    var
        PaymentDiscountPolicy: Codeunit "Payment Discount Policy";
        Remainder: Decimal;
    begin
        asserterror PaymentDiscountPolicy.CalculateLinePaymentDiscount("Discount Combination"::" ", 0, 0, 0, 5, Remainder);
        Assert.ExpectedError('Choose a discount combination');
    end;

    [Test]
    procedure VATBufferRejectsMixedContextsBeforeChangingAmounts()
    var
        GLSetup: Record "General Ledger Setup";
        TempVATAmountLine: Record "VAT Amount Line" temporary;
        PaymentDiscountContextMgt: Codeunit "Payment Discount Context Mgt.";
        FirstContextID: Guid;
        SecondContextID: Guid;
    begin
        FirstContextID := PaymentDiscountContextMgt.CreateContext(
            GLSetup, "Payment Discount Method"::"Conditional Ledger", "Discount Combination"::" ");
        GLSetup."VAT Tolerance %" := 1;
        SecondContextID := PaymentDiscountContextMgt.CreateContext(
            GLSetup, "Payment Discount Method"::"Conditional Ledger", "Discount Combination"::" ");
        TempVATAmountLine."VAT Identifier" := 'A';
        TempVATAmountLine."Line Amount" := 100;
        TempVATAmountLine."Inv. Disc. Base Amount" := 100;
        TempVATAmountLine."Payment Discount Context ID" := FirstContextID;
        TempVATAmountLine.Insert();
        TempVATAmountLine."VAT Identifier" := 'B';
        TempVATAmountLine."Payment Discount Context ID" := SecondContextID;
        TempVATAmountLine.Insert();
        Commit();

        asserterror TempVATAmountLine.SetInvoiceDiscountPercent(10, '', false, false, 0);

        Assert.ExpectedError('incompatible payment discount contexts');
        TempVATAmountLine.FindSet();
        repeat
            TempVATAmountLine.TestField("Invoice Discount Amount", 0);
            TempVATAmountLine.TestField("VAT Base", 0);
        until TempVATAmountLine.Next() = 0;
    end;

    [Test]
    procedure VATBuffersRetainSalesPurchaseAndServiceContexts()
    var
        GLSetup: Record "General Ledger Setup";
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        ServiceHeader: Record "Service Header";
        ServiceLine: Record "Service Line";
        TempVATAmountLine: Record "VAT Amount Line" temporary;
        PaymentDiscountContextMgt: Codeunit "Payment Discount Context Mgt.";
        Subscribers: Codeunit "ERM Payment Discount Context";
    begin
        Subscribers.SetFeatureEnabledForTest(false);
        BindSubscription(Subscribers);
        GLSetup.Get();
        CreateSalesPostingDocument(SalesHeader, SalesLine, SalesHeader."Document Type"::Invoice, 1);
        PaymentDiscountContextMgt.InitializeSalesHeader(SalesHeader, GLSetup);
        SalesHeader.Modify();
        SalesLine.CalcVATAmountLines(0, SalesHeader, SalesLine, TempVATAmountLine);
        VerifyVATBufferContext(TempVATAmountLine, SalesHeader."Payment Discount Context ID");

        CreatePurchasePostingDocument(PurchaseHeader, PurchaseLine, PurchaseHeader."Document Type"::Invoice, 1);
        PaymentDiscountContextMgt.InitializePurchaseHeader(PurchaseHeader, GLSetup);
        PurchaseHeader.Modify();
        PurchaseLine.CalcVATAmountLines(0, PurchaseHeader, PurchaseLine, TempVATAmountLine);
        VerifyVATBufferContext(TempVATAmountLine, PurchaseHeader."Payment Discount Context ID");

        CreateServicePostingDocument(ServiceHeader, ServiceLine, ServiceHeader."Document Type"::Invoice, 1);
        PaymentDiscountContextMgt.InitializeServiceHeader(ServiceHeader, GLSetup);
        ServiceHeader.Modify();
        ServiceLine.CalcVATAmountLines(0, ServiceHeader, ServiceLine, TempVATAmountLine, false);
        VerifyVATBufferContext(TempVATAmountLine, ServiceHeader."Payment Discount Context ID");
        UnbindSubscription(Subscribers);
    end;

    local procedure VerifyVATBufferContext(var TempVATAmountLine: Record "VAT Amount Line" temporary; ContextID: Guid)
    begin
        Assert.IsFalse(TempVATAmountLine.IsEmpty(), 'Document calculation must produce VAT groups.');
        if TempVATAmountLine.FindSet() then
            repeat
                TempVATAmountLine.TestField("Payment Discount Context ID", ContextID);
            until TempVATAmountLine.Next() = 0;
    end;

    [Test]
    procedure DisabledFeatureLeavesNewDocumentsLegacy()
    var
        SalesHeader: Record "Sales Header";
        PurchaseHeader: Record "Purchase Header";
        ServiceHeader: Record "Service Header";
        Subscribers: Codeunit "ERM Payment Discount Context";
    begin
        Subscribers.SetFeatureEnabledForTest(false);
        BindSubscription(Subscribers);

        LibrarySales.CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::Invoice, LibrarySales.CreateCustomerNo());
        LibraryPurchase.CreatePurchHeader(PurchaseHeader, PurchaseHeader."Document Type"::Invoice, LibraryPurchase.CreateVendorNo());
        LibraryService.CreateServiceHeader(ServiceHeader, ServiceHeader."Document Type"::Invoice, LibrarySales.CreateCustomerNo());

        Assert.IsTrue(IsNullGuid(SalesHeader."Payment Discount Context ID"), 'Disabled sales creation must retain legacy behavior.');
        Assert.IsTrue(IsNullGuid(PurchaseHeader."Payment Discount Context ID"), 'Disabled purchase creation must retain legacy behavior.');
        Assert.IsTrue(IsNullGuid(ServiceHeader."Payment Discount Context ID"), 'Disabled service creation must retain legacy behavior.');
        UnbindSubscription(Subscribers);
    end;

    [Test]
    procedure FeatureCapturesNewDocumentsOnlyAfterMigration()
    var
        GLSetup: Record "General Ledger Setup";
        CapturedGLSetup: Record "General Ledger Setup";
        SalesHeader: Record "Sales Header";
        PurchaseHeader: Record "Purchase Header";
        ServiceHeader: Record "Service Header";
        FeaturePaymentDiscount: Codeunit "Feature - Payment Discount";
        PaymentDiscountContextMgt: Codeunit "Payment Discount Context Mgt.";
        Subscribers: Codeunit "ERM Payment Discount Context";
        SalesContextID: Guid;
        PurchaseContextID: Guid;
        ServiceContextID: Guid;
        CapturedTolerance: Decimal;
    begin
        ResetPaymentDiscountMigrationTag();
        Subscribers.SetFeatureEnabledForTest(true);
        BindSubscription(Subscribers);
        Assert.IsFalse(FeaturePaymentDiscount.IsEnabled(), 'A feature switch alone must not bypass company migration.');

        FeaturePaymentDiscount.MigrateOpenDocuments();
        Assert.IsTrue(FeaturePaymentDiscount.IsEnabled(), 'Completed migration permits the enabled feature.');
        LibrarySales.CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::Invoice, LibrarySales.CreateCustomerNo());
        LibraryPurchase.CreatePurchHeader(PurchaseHeader, PurchaseHeader."Document Type"::Invoice, LibraryPurchase.CreateVendorNo());
        LibraryService.CreateServiceHeader(ServiceHeader, ServiceHeader."Document Type"::Invoice, LibrarySales.CreateCustomerNo());
        SalesContextID := SalesHeader."Payment Discount Context ID";
        PurchaseContextID := PurchaseHeader."Payment Discount Context ID";
        ServiceContextID := ServiceHeader."Payment Discount Context ID";
        Assert.IsFalse(IsNullGuid(SalesContextID), 'Sales creation must capture its context.');
        Assert.IsFalse(IsNullGuid(PurchaseContextID), 'Purchase creation must capture its context.');
        Assert.IsFalse(IsNullGuid(ServiceContextID), 'Service creation must capture its context.');
        VerifySalesConversionContext(false, false);
        VerifyPurchaseConversionContext(false, false);
        VerifyServiceConversionContext(false);
        GLSetup.Get();
        CapturedTolerance := GLSetup."VAT Tolerance %";
        ChangeVATTolerance(GLSetup);
        GLSetup.Modify();

        Subscribers.SetFeatureEnabledForTest(false);
        SalesHeader.InitRecord();
        PurchaseHeader.InitRecord();
        ServiceHeader.InitRecord();
        CapturedGLSetup := PaymentDiscountContextMgt.GetSalesDiscountSetup(SalesHeader);
        Assert.AreEqual(CapturedTolerance, CapturedGLSetup."VAT Tolerance %", 'Disabling must not reinterpret captured sales documents.');
        CapturedGLSetup := PaymentDiscountContextMgt.GetPurchaseDiscountSetup(PurchaseHeader);
        Assert.AreEqual(CapturedTolerance, CapturedGLSetup."VAT Tolerance %", 'Disabling must not reinterpret captured purchase documents.');
        CapturedGLSetup := PaymentDiscountContextMgt.GetServiceDiscountSetup(ServiceHeader);
        Assert.AreEqual(CapturedTolerance, CapturedGLSetup."VAT Tolerance %", 'Disabling must not reinterpret captured service documents.');
        SalesHeader.TestField("Payment Discount Context ID", SalesContextID);
        PurchaseHeader.TestField("Payment Discount Context ID", PurchaseContextID);
        ServiceHeader.TestField("Payment Discount Context ID", ServiceContextID);
        UnbindSubscription(Subscribers);
    end;

    [Test]
    procedure MigrationPreservesAmountsSnapshotsAndHistoryOnRerun()
    var
        GLSetup: Record "General Ledger Setup";
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        ServiceHeader: Record "Service Header";
        SalesInvoiceHeader: Record "Sales Invoice Header";
        SalesHeaderArchive: Record "Sales Header Archive";
        PaymentDiscountContext: Record "Payment Discount Context";
        FeaturePaymentDiscount: Codeunit "Feature - Payment Discount";
        PaymentDiscountContextMgt: Codeunit "Payment Discount Context Mgt.";
        Subscribers: Codeunit "ERM Payment Discount Context";
        ServiceContextID: Guid;
        SalesContextID: Guid;
        ModifiedAt: DateTime;
        ContextCount: Integer;
        PostedDocumentNo: Code[20];
    begin
        ResetPaymentDiscountMigrationTag();
        Subscribers.SetFeatureEnabledForTest(false);
        BindSubscription(Subscribers);
        CreateSalesPostingDocument(SalesHeader, SalesLine, SalesHeader."Document Type"::Invoice, 1);
        PostedDocumentNo := LibrarySales.PostSalesDocument(SalesHeader, true, true);
        CreateSalesPostingDocument(SalesHeader, SalesLine, SalesHeader."Document Type"::Order, 1);
        CreatePurchasePostingDocument(PurchaseHeader, PurchaseLine, PurchaseHeader."Document Type"::Order, 1);
        LibraryService.CreateServiceHeader(ServiceHeader, ServiceHeader."Document Type"::Quote, LibrarySales.CreateCustomerNo());
        GLSetup.Get();
        PaymentDiscountContextMgt.InitializeServiceHeader(ServiceHeader, GLSetup);
        ServiceContextID := ServiceHeader."Payment Discount Context ID";
        ServiceHeader.Modify();
        SalesHeaderArchive."Document Type" := SalesHeader."Document Type";
        SalesHeaderArchive."No." := SalesHeader."No.";
        SalesHeaderArchive."Doc. No. Occurrence" := 1;
        SalesHeaderArchive."Version No." := 1;
        SalesHeaderArchive.Insert();

        FeaturePaymentDiscount.MigrateOpenDocuments();

        SalesHeader.Get(SalesHeader."Document Type", SalesHeader."No.");
        PurchaseHeader.Get(PurchaseHeader."Document Type", PurchaseHeader."No.");
        ServiceHeader.Get(ServiceHeader."Document Type", ServiceHeader."No.");
        SalesContextID := SalesHeader."Payment Discount Context ID";
        Assert.IsFalse(IsNullGuid(SalesContextID), 'Existing legacy sales documents must be backfilled.');
        PurchaseHeader.TestField("Payment Discount Context ID", SalesContextID);
        ServiceHeader.TestField("Payment Discount Context ID", ServiceContextID);
        SalesLine.Get(SalesLine."Document Type", SalesLine."Document No.", SalesLine."Line No.");
        PurchaseLine.Get(PurchaseLine."Document Type", PurchaseLine."Document No.", PurchaseLine."Line No.");
        SalesLine.TestField(Amount, 100);
        PurchaseLine.TestField(Amount, 100);
        SalesInvoiceHeader.Get(PostedDocumentNo);
        Assert.IsTrue(IsNullGuid(SalesInvoiceHeader."Payment Discount Context ID"), 'Migration must not stamp posted history.');
        SalesHeaderArchive.Get(SalesHeaderArchive."Document Type", SalesHeaderArchive."No.", 1, 1);
        Assert.IsTrue(IsNullGuid(SalesHeaderArchive."Payment Discount Context ID"), 'Migration must not stamp archives.');
        ModifiedAt := SalesHeader.SystemModifiedAt;
        ContextCount := PaymentDiscountContext.Count();
        ChangeVATTolerance(GLSetup);
        GLSetup.Modify();

        FeaturePaymentDiscount.MigrateOpenDocuments();

        SalesHeader.Get(SalesHeader."Document Type", SalesHeader."No.");
        SalesHeader.TestField("Payment Discount Context ID", SalesContextID);
        Assert.AreEqual(ModifiedAt, SalesHeader.SystemModifiedAt, 'Rerunning must not modify initialized documents.');
        Assert.AreEqual(ContextCount, PaymentDiscountContext.Count(), 'Rerunning must not create replacement snapshots.');
        UnbindSubscription(Subscribers);
    end;

    [Test]
    procedure FailedMigrationRollsBackEarlierDocumentsAndCompletionTag()
    var
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        PaymentDiscountContext: Record "Payment Discount Context";
        FeaturePaymentDiscount: Codeunit "Feature - Payment Discount";
        UpgradeTag: Codeunit "Upgrade Tag";
        Subscribers: Codeunit "ERM Payment Discount Context";
        ContextCount: Integer;
    begin
        ResetPaymentDiscountMigrationTag();
        CreateSalesPostingDocument(SalesHeader, SalesLine, SalesHeader."Document Type"::Order, 1);
        CreatePurchasePostingDocument(PurchaseHeader, PurchaseLine, PurchaseHeader."Document Type"::Order, 1);
        ContextCount := PaymentDiscountContext.Count();
        Commit();
        Subscribers.SetMigrationFailureForTest();
        BindSubscription(Subscribers);

        asserterror FeaturePaymentDiscount.MigrateOpenDocuments();

        Assert.ExpectedError(MigrationFailureErr);
        SalesHeader.Get(SalesHeader."Document Type", SalesHeader."No.");
        PurchaseHeader.Get(PurchaseHeader."Document Type", PurchaseHeader."No.");
        Assert.IsTrue(IsNullGuid(SalesHeader."Payment Discount Context ID"), 'Earlier sales updates must roll back.');
        Assert.IsTrue(IsNullGuid(PurchaseHeader."Payment Discount Context ID"), 'Failed purchase updates must roll back.');
        Assert.AreEqual(ContextCount, PaymentDiscountContext.Count(), 'The failed migration snapshot must roll back.');
        Assert.IsFalse(UpgradeTag.HasUpgradeTag(FeaturePaymentDiscount.GetMigrationTag()), 'Failure must not mark migration complete.');
        UnbindSubscription(Subscribers);
    end;

    [Test]
    procedure UpdatingFeatureBlocksPersistentButNotTemporaryCreation()
    var
        FeatureDataUpdateStatus: Record "Feature Data Update Status";
        SalesHeader: Record "Sales Header";
        TempSalesHeader: Record "Sales Header" temporary;
        FeaturePaymentDiscount: Codeunit "Feature - Payment Discount";
        OriginalStatus: Enum "Feature Status";
        CreatedStatus: Boolean;
    begin
        if not FeatureDataUpdateStatus.Get(FeaturePaymentDiscount.GetFeatureKey(), CompanyName()) then begin
            FeatureDataUpdateStatus."Feature Key" := FeaturePaymentDiscount.GetFeatureKey();
            FeatureDataUpdateStatus."Company Name" := CompanyName();
            FeatureDataUpdateStatus.Insert();
            CreatedStatus := true;
        end;
        OriginalStatus := FeatureDataUpdateStatus."Feature Status";
        FeatureDataUpdateStatus."Feature Status" := FeatureDataUpdateStatus."Feature Status"::Updating;
        FeatureDataUpdateStatus.Modify();
        SalesHeader."Document Type" := SalesHeader."Document Type"::Invoice;
        SalesHeader."No." := NewDocumentNo();
        Commit();

        asserterror SalesHeader.Insert(true);

        Assert.ExpectedError('data update is running');
        SalesHeader.SetRange("Document Type", SalesHeader."Document Type");
        SalesHeader.SetRange("No.", SalesHeader."No.");
        Assert.RecordIsEmpty(SalesHeader);
        TempSalesHeader."Document Type" := TempSalesHeader."Document Type"::Invoice;
        TempSalesHeader."No." := NewDocumentNo();
        TempSalesHeader.Insert(false);
        Assert.IsTrue(IsNullGuid(TempSalesHeader."Payment Discount Context ID"), 'Temporary buffers must not acquire snapshots.');
        if CreatedStatus then
            FeatureDataUpdateStatus.Delete()
        else begin
            FeatureDataUpdateStatus."Feature Status" := OriginalStatus;
            FeatureDataUpdateStatus.Modify();
        end;
        Commit();
    end;

    [Test]
    procedure ActiveFeatureRejectsLegacySalesCorrectionWithoutStampingHistory()
    var
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        SalesInvoiceHeader: Record "Sales Invoice Header";
        CorrectSalesInvoice: Codeunit "Correct Posted Sales Invoice";
        FeaturePaymentDiscount: Codeunit "Feature - Payment Discount";
        Subscribers: Codeunit "ERM Payment Discount Context";
        PostedDocumentNo: Code[20];
    begin
        ResetPaymentDiscountMigrationTag();
        BindSubscription(Subscribers);
        CreateSalesPostingDocument(SalesHeader, SalesLine, SalesHeader."Document Type"::Invoice, 1);
        PostedDocumentNo := LibrarySales.PostSalesDocument(SalesHeader, true, true);
        SalesInvoiceHeader.Get(PostedDocumentNo);
        FeaturePaymentDiscount.MigrateOpenDocuments();
        Subscribers.SetFeatureEnabledForTest(true);
        Commit();

        asserterror CorrectSalesInvoice.CreateCreditMemoCopyDocument(SalesInvoiceHeader, SalesHeader);

        Assert.ExpectedError('Automatic correction or cancellation is not supported');
        SalesInvoiceHeader.Get(PostedDocumentNo);
        Assert.IsTrue(IsNullGuid(SalesInvoiceHeader."Payment Discount Context ID"), 'Rejected correction must not invent historical settings.');
        SalesInvoiceHeader.CalcFields(Amount);
        SalesInvoiceHeader.TestField(Amount, 100);
        UnbindSubscription(Subscribers);
    end;

    [Test]
    procedure ActiveFeatureRejectsLegacyPurchaseCorrectionWithoutStampingHistory()
    var
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        PurchInvHeader: Record "Purch. Inv. Header";
        CorrectPurchaseInvoice: Codeunit "Correct Posted Purch. Invoice";
        FeaturePaymentDiscount: Codeunit "Feature - Payment Discount";
        Subscribers: Codeunit "ERM Payment Discount Context";
        PostedDocumentNo: Code[20];
    begin
        ResetPaymentDiscountMigrationTag();
        BindSubscription(Subscribers);
        CreatePurchasePostingDocument(PurchaseHeader, PurchaseLine, PurchaseHeader."Document Type"::Invoice, 1);
        PostedDocumentNo := LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, true);
        PurchInvHeader.Get(PostedDocumentNo);
        FeaturePaymentDiscount.MigrateOpenDocuments();
        Subscribers.SetFeatureEnabledForTest(true);
        Commit();

        asserterror CorrectPurchaseInvoice.CreateCreditMemoCopyDocument(PurchInvHeader, PurchaseHeader);

        Assert.ExpectedError('Automatic correction or cancellation is not supported');
        PurchInvHeader.Get(PostedDocumentNo);
        Assert.IsTrue(IsNullGuid(PurchInvHeader."Payment Discount Context ID"), 'Rejected correction must not invent historical settings.');
        PurchInvHeader.CalcFields(Amount);
        PurchInvHeader.TestField(Amount, 100);
        UnbindSubscription(Subscribers);
    end;

    procedure SetFeatureEnabledForTest(Enabled: Boolean)
    begin
        FeatureEnabledForTest := Enabled;
    end;

    procedure SetMigrationFailureForTest()
    begin
        FailMigrationForTest := true;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Feature - Payment Discount", 'OnAfterIsFeatureEnabled', '', false, false)]
    local procedure OverrideFeatureEnabledForTest(var FeatureEnabled: Boolean)
    begin
        FeatureEnabled := FeatureEnabledForTest;
    end;

    [EventSubscriber(ObjectType::Table, Database::"Purchase Header", 'OnBeforeModifyEvent', '', false, false)]
    local procedure FailPurchaseMigrationForTest(var Rec: Record "Purchase Header")
    begin
        if FailMigrationForTest and not IsNullGuid(Rec."Payment Discount Context ID") then
            Error(MigrationFailureErr);
    end;

    local procedure ResetPaymentDiscountMigrationTag()
    var
        FeaturePaymentDiscount: Codeunit "Feature - Payment Discount";
        UpgradeTag: Codeunit "Upgrade Tag";
        UpgradeTagLibrary: Codeunit "Upgrade Tag Library";
    begin
        if UpgradeTag.HasUpgradeTag(FeaturePaymentDiscount.GetMigrationTag()) then
            UpgradeTagLibrary.DeleteUpgradeTag(FeaturePaymentDiscount.GetMigrationTag(), CopyStr(CompanyName(), 1, 30));
    end;

    [Test]
    procedure PaymentDiscountContextRetainsCapturedSetup()
    var
        GLSetup: Record "General Ledger Setup";
        PaymentDiscountContext: Record "Payment Discount Context";
        PaymentDiscountContextMgt: Codeunit "Payment Discount Context Mgt.";
        ContextID: Guid;
    begin
        // [SCENARIO] Applying a captured context restores discount settings without overwriting unrelated setup.
        // [GIVEN] A conditional-document context captured with VAT exclusion and a two-percent VAT tolerance.
        GLSetup."Pmt. Disc. Excl. VAT" := true;
        GLSetup."VAT Tolerance %" := 2;
        ContextID := PaymentDiscountContextMgt.CreateContext(
            GLSetup, PaymentDiscountContext.Method::"Conditional Document", PaymentDiscountContext.Combination::" ");

        GLSetup."Pmt. Disc. Excl. VAT" := false;
        GLSetup."Adjust for Payment Disc." := true;
        GLSetup."VAT Tolerance %" := 0;
        GLSetup."LCY Code" := 'EUR';

        // [WHEN] The captured context is applied after the setup values have changed.
        PaymentDiscountContextMgt.ApplyToSetup(ContextID, GLSetup);

        // [THEN] The captured settings and method are restored, but the current local currency is preserved.
        PaymentDiscountContext.Get(ContextID);
        Assert.AreEqual(PaymentDiscountContext.Method::"Conditional Document", PaymentDiscountContext.Method, 'The captured method must be persisted.');
        Assert.AreEqual(PaymentDiscountContext.Combination::" ", PaymentDiscountContext.Combination, 'A legacy blank combination must remain distinct.');
        Assert.IsTrue(GLSetup."Pmt. Disc. Excl. VAT", 'Later setup changes must not change the captured VAT exclusion.');
        Assert.IsFalse(GLSetup."Adjust for Payment Disc.", 'Later setup changes must not change captured VAT adjustment.');
        Assert.AreEqual(2, GLSetup."VAT Tolerance %", 'Later setup changes must not change the captured VAT tolerance.');
        Assert.AreEqual('EUR', GLSetup."LCY Code", 'Applying discount context must preserve unrelated setup fields.');
    end;

    [Test]
    procedure JournalPaymentDiscountUsesCapturedBaseWithoutChangingLegacyJournals()
    var
        GLSetup: Record "General Ledger Setup";
        CapturedGLSetup: Record "General Ledger Setup";
        PaymentDiscountContextMgt: Codeunit "Payment Discount Context Mgt.";
        ContextID: Guid;
        BlankContextID: Guid;
    begin
        // [SCENARIO] Journal posting uses captured VAT exclusion while journals without context retain the live setup.
        // [GIVEN] Live setup includes VAT in the discount base, but a captured context excludes VAT.
        GLSetup.Get();
        GLSetup."Pmt. Disc. Excl. VAT" := false;
        GLSetup.Modify(true);
        CapturedGLSetup := GLSetup;
        CapturedGLSetup."Pmt. Disc. Excl. VAT" := true;
        ContextID := PaymentDiscountContextMgt.CreateLegacyContext(CapturedGLSetup);

        // [WHEN] Equivalent customer invoices are posted with and without the captured context.
        // [THEN] The captured-context discount is 10, while the legacy discount remains 12.
        PostCustomerJournalAndCheckDiscount(ContextID, 10);
        PostCustomerJournalAndCheckDiscount(BlankContextID, 12);
    end;

    local procedure PostCustomerJournalAndCheckDiscount(ContextID: Guid; ExpectedDiscount: Decimal)
    begin
        PostCustomerJournalAndCheckDiscount(ContextID, ExpectedDiscount, false);
    end;

    local procedure PostCustomerJournalAndCheckDiscount(ContextID: Guid; ExpectedDiscount: Decimal; SystemCreatedEntry: Boolean)
    var
        GenJournalLine: Record "Gen. Journal Line";
        CustLedgerEntry: Record "Cust. Ledger Entry";
        DocumentNo: Code[20];
    begin
        // [GIVEN] A customer journal invoice for 120 has a base amount of 100 and a ten-percent payment discount.
        LibraryJournals.CreateGenJournalLineWithBatch(
            GenJournalLine, GenJournalLine."Document Type"::Invoice,
            GenJournalLine."Account Type"::Customer, LibrarySales.CreateCustomerNo(), 120);
        GenJournalLine.Validate("Bal. Account Type", GenJournalLine."Bal. Account Type"::"G/L Account");
        GenJournalLine.Validate("Bal. Account No.", LibraryERM.CreateGLAccountNo());
        GenJournalLine."Sales/Purch. (LCY)" := 100;
        GenJournalLine."Payment Discount %" := 10;
        GenJournalLine."Pmt. Discount Date" := WorkDate();
        GenJournalLine."Payment Discount Context ID" := ContextID;
        GenJournalLine."System-Created Entry" := SystemCreatedEntry;
        GenJournalLine."Orig. Pmt. Disc. Possible" := 10;
        GenJournalLine."Orig. Pmt. Disc. Possible(LCY)" := 10;
        GenJournalLine.Modify(true);
        DocumentNo := GenJournalLine."Document No.";

        // [WHEN] The journal is posted with the requested context.
        LibraryERM.PostGeneralJnlLine(GenJournalLine);

        // [THEN] The customer ledger entry retains the context and the expected possible payment discount.
        CustLedgerEntry.SetRange("Document No.", DocumentNo);
        CustLedgerEntry.FindFirst();
        CustLedgerEntry.TestField("Payment Discount Context ID", ContextID);
        CustLedgerEntry.TestField("Original Pmt. Disc. Possible", ExpectedDiscount);
    end;

    [Test]
    procedure DocumentDiscountValidationRetainsCapturedVATTolerance()
    var
        GLSetup: Record "General Ledger Setup";
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        ServiceHeader: Record "Service Header";
        ServiceLine: Record "Service Line";
        PaymentDiscountContextMgt: Codeunit "Payment Discount Context Mgt.";
    begin
        // [SCENARIO] Discount validation uses captured VAT tolerance, while newly created documents use current setup.
        // [GIVEN] Sales, purchase and service documents captured a two-percent VAT tolerance before setup changed.
        GLSetup.Get();
        GLSetup."VAT Tolerance %" := 2;
        GLSetup.Modify(true);
        CreateSalesPostingDocument(SalesHeader, SalesLine, SalesHeader."Document Type"::Invoice, 1);
        CreatePurchasePostingDocument(PurchaseHeader, PurchaseLine, PurchaseHeader."Document Type"::Invoice, 1);
        CreateServicePostingDocument(ServiceHeader, ServiceLine, ServiceHeader."Document Type"::Invoice, 1);
        PaymentDiscountContextMgt.InitializeSalesHeader(SalesHeader, GLSetup);
        PaymentDiscountContextMgt.InitializePurchaseHeader(PurchaseHeader, GLSetup);
        PaymentDiscountContextMgt.InitializeServiceHeader(ServiceHeader, GLSetup);
        SalesHeader.Modify(true);
        PurchaseHeader.Modify(true);
        ServiceHeader.Modify(true);

        GLSetup."VAT Tolerance %" := 5;
        GLSetup.Modify(true);

        // [WHEN] Payment discounts are validated on the existing documents and on new documents.
        SalesHeader.Validate("Payment Discount %", 10);
        PurchaseHeader.Validate("Payment Discount %", 10);
        ServiceHeader.Validate("Payment Discount %", 10);

        // [THEN] Existing documents retain two percent, while new documents below use five percent.
        SalesHeader.TestField("VAT Base Discount %", 2);
        PurchaseHeader.TestField("VAT Base Discount %", 2);
        ServiceHeader.TestField("VAT Base Discount %", 2);

        CreateSalesPostingDocument(SalesHeader, SalesLine, SalesHeader."Document Type"::Invoice, 1);
        CreatePurchasePostingDocument(PurchaseHeader, PurchaseLine, PurchaseHeader."Document Type"::Invoice, 1);
        CreateServicePostingDocument(ServiceHeader, ServiceLine, ServiceHeader."Document Type"::Invoice, 1);
        SalesHeader.Validate("Payment Discount %", 10);
        PurchaseHeader.Validate("Payment Discount %", 10);
        ServiceHeader.Validate("Payment Discount %", 10);
        SalesHeader.TestField("VAT Base Discount %", 5);
        PurchaseHeader.TestField("VAT Base Discount %", 5);
        ServiceHeader.TestField("VAT Base Discount %", 5);
    end;

    [Test]
    procedure PaymentDiscountContextsRemainIndependent()
    var
        GLSetup: Record "General Ledger Setup";
        PaymentDiscountContext: Record "Payment Discount Context";
        PaymentDiscountContextMgt: Codeunit "Payment Discount Context Mgt.";
        FirstContextID: Guid;
        SecondContextID: Guid;
    begin
        // [SCENARIO] Creating another payment discount context does not alter an earlier snapshot.
        // [GIVEN] A conditional-ledger context was captured without VAT exclusion.
        FirstContextID := PaymentDiscountContextMgt.CreateContext(
            GLSetup, PaymentDiscountContext.Method::"Conditional Ledger", PaymentDiscountContext.Combination::" ");

        GLSetup."Pmt. Disc. Excl. VAT" := true;

        // [WHEN] A second context captures an invoice-line method, a discount combination and VAT exclusion.
        SecondContextID := PaymentDiscountContextMgt.CreateContext(
            GLSetup, PaymentDiscountContext.Method::"Deduct on Invoice Lines", PaymentDiscountContext.Combination::"Line * Invoice * Payment");

        // [THEN] The contexts have distinct identities and retain their own method, combination and VAT settings.
        Assert.AreNotEqual(FirstContextID, SecondContextID, 'Creating a context must not reuse an existing snapshot.');
        PaymentDiscountContext.Get(FirstContextID);
        Assert.AreEqual(PaymentDiscountContext.Method::"Conditional Ledger", PaymentDiscountContext.Method, 'Creating another context must not change the original method.');
        Assert.IsFalse(PaymentDiscountContext."Pmt. Disc. Excl. VAT", 'Creating another context must not change the original VAT settings.');
        PaymentDiscountContext.Get(SecondContextID);
        Assert.AreEqual(PaymentDiscountContext.Method::"Deduct on Invoice Lines", PaymentDiscountContext.Method, 'A new context must capture the requested method.');
        Assert.AreEqual(PaymentDiscountContext.Combination::"Line * Invoice * Payment", PaymentDiscountContext.Combination, 'A new context must capture the requested combination.');
        Assert.IsTrue(PaymentDiscountContext."Pmt. Disc. Excl. VAT", 'A new context must capture its own VAT settings.');
    end;

    [Test]
    procedure PaymentDiscountContextCannotBeModified()
    var
        GLSetup: Record "General Ledger Setup";
        PaymentDiscountContext: Record "Payment Discount Context";
        PaymentDiscountContextMgt: Codeunit "Payment Discount Context Mgt.";
        ContextID: Guid;
    begin
        // [SCENARIO] A captured context is immutable even when table triggers are bypassed.
        // [GIVEN] A committed conditional-ledger context has a blank combination and zero VAT tolerance.
        ContextID := PaymentDiscountContextMgt.CreateContext(
            GLSetup, PaymentDiscountContext.Method::"Conditional Ledger", PaymentDiscountContext.Combination::" ");
        Commit();

        // [WHEN] Changes to the method, combination and VAT tolerance are attempted with and without triggers.
        PaymentDiscountContext.Get(ContextID);
        PaymentDiscountContext.Method := PaymentDiscountContext.Method::"Conditional Document";
        asserterror PaymentDiscountContext.Modify(false);

        // [THEN] Every change is rejected and the captured values remain unchanged.
        Assert.ExpectedError('cannot be changed');

        PaymentDiscountContext.Get(ContextID);
        PaymentDiscountContext.Combination := PaymentDiscountContext.Combination::"Line + Invoice + Payment";
        asserterror PaymentDiscountContext.Modify(true);
        Assert.ExpectedError('cannot be changed');

        PaymentDiscountContext.Get(ContextID);
        PaymentDiscountContext."VAT Tolerance %" := 5;
        asserterror PaymentDiscountContext.Modify(false);
        Assert.ExpectedError('cannot be changed');

        PaymentDiscountContext.Get(ContextID);
        Assert.AreEqual(PaymentDiscountContext.Method::"Conditional Ledger", PaymentDiscountContext.Method, 'A failed modification must preserve the captured method.');
        Assert.AreEqual(PaymentDiscountContext.Combination::" ", PaymentDiscountContext.Combination, 'A failed modification must preserve the captured combination.');
        Assert.AreEqual(0, PaymentDiscountContext."VAT Tolerance %", 'A failed modification must preserve the captured VAT settings.');
    end;

    [Test]
    procedure PaymentDiscountContextCannotBeRenamed()
    var
        GLSetup: Record "General Ledger Setup";
        PaymentDiscountContext: Record "Payment Discount Context";
        PaymentDiscountContextMgt: Codeunit "Payment Discount Context Mgt.";
        ContextID: Guid;
        NewContextID: Guid;
    begin
        // [SCENARIO] A captured context cannot be moved to another identity.
        // [GIVEN] A committed context and an unused replacement identity.
        ContextID := PaymentDiscountContextMgt.CreateContext(
            GLSetup, PaymentDiscountContext.Method::"Conditional Ledger", PaymentDiscountContext.Combination::" ");
        NewContextID := CreateGuid();
        Commit();

        PaymentDiscountContext.Get(ContextID);

        // [WHEN] The captured context is renamed.
        asserterror PaymentDiscountContext.Rename(NewContextID);

        // [THEN] The rename is rejected and only the original context exists.
        Assert.ExpectedError('cannot be changed');

        Assert.IsTrue(PaymentDiscountContext.Get(ContextID), 'A failed rename must preserve the captured context.');
        Assert.IsFalse(PaymentDiscountContext.Get(NewContextID), 'A failed rename must not create another context.');
    end;

    [Test]
    procedure MissingPaymentDiscountContextFailsExplicitly()
    var
        GLSetup: Record "General Ledger Setup";
        PaymentDiscountContextMgt: Codeunit "Payment Discount Context Mgt.";
    begin
        // [SCENARIO] An unknown context fails with initialization guidance rather than using current setup.
        // [GIVEN] A context identity that has not been captured.
        // [WHEN] The unknown context is applied to general ledger setup.
        asserterror PaymentDiscountContextMgt.ApplyToSetup(CreateGuid(), GLSetup);

        // [THEN] The error requests explicit context initialization or migration.
        Assert.ExpectedError('Complete the document context initialization or migration');
    end;

    [Test]
    procedure InvoiceLineDiscountContextRequiresCombination()
    var
        GLSetup: Record "General Ledger Setup";
        PaymentDiscountContext: Record "Payment Discount Context";
        PaymentDiscountContextMgt: Codeunit "Payment Discount Context Mgt.";
    begin
        // [SCENARIO] Invoice-line discount deduction requires an explicit discount combination.
        // [GIVEN] The invoice-line method is requested with a blank combination.
        // [WHEN] A payment discount context is created with those settings.
        asserterror PaymentDiscountContextMgt.CreateContext(
            GLSetup, PaymentDiscountContext.Method::"Deduct on Invoice Lines", PaymentDiscountContext.Combination::" ");

        // [THEN] The error asks the user to choose a combination.
        Assert.ExpectedError('Choose a discount combination');
    end;

    [Test]
    procedure LegacyHeaderInitializationRetainsFirstSetup()
    var
        GLSetup: Record "General Ledger Setup";
        SalesHeader: Record "Sales Header";
        PurchaseHeader: Record "Purchase Header";
        ServiceHeader: Record "Service Header";
        PaymentDiscountContextMgt: Codeunit "Payment Discount Context Mgt.";
        SalesContextID: Guid;
        PurchaseContextID: Guid;
        ServiceContextID: Guid;
    begin
        // [SCENARIO] Reinitializing legacy document headers preserves the first snapshot and document discounts.
        // [GIVEN] Sales, purchase and service headers have distinct discounts and contexts captured from the same setup.
        GLSetup."Pmt. Disc. Excl. VAT" := true;
        GLSetup."VAT Tolerance %" := 2;
        SalesHeader."Payment Discount %" := 3;
        PurchaseHeader."Payment Discount %" := 4;
        ServiceHeader."Payment Discount %" := 5;
        PaymentDiscountContextMgt.InitializeSalesHeader(SalesHeader, GLSetup);
        PaymentDiscountContextMgt.InitializePurchaseHeader(PurchaseHeader, GLSetup);
        PaymentDiscountContextMgt.InitializeServiceHeader(ServiceHeader, GLSetup);
        SalesContextID := SalesHeader."Payment Discount Context ID";
        PurchaseContextID := PurchaseHeader."Payment Discount Context ID";
        ServiceContextID := ServiceHeader."Payment Discount Context ID";

        GLSetup."Pmt. Disc. Excl. VAT" := false;
        GLSetup."Adjust for Payment Disc." := true;
        GLSetup."VAT Tolerance %" := 5;

        // [WHEN] All three headers are initialized again after discount-related setup changes.
        PaymentDiscountContextMgt.InitializeSalesHeader(SalesHeader, GLSetup);
        PaymentDiscountContextMgt.InitializePurchaseHeader(PurchaseHeader, GLSetup);
        PaymentDiscountContextMgt.InitializeServiceHeader(ServiceHeader, GLSetup);

        // [THEN] Context identities, captured settings and each document's payment discount remain unchanged.
        Assert.AreEqual(SalesContextID, SalesHeader."Payment Discount Context ID", 'Legacy sales initialization must not refresh an existing context.');
        Assert.AreEqual(PurchaseContextID, PurchaseHeader."Payment Discount Context ID", 'Legacy purchase initialization must not refresh an existing context.');
        Assert.AreEqual(ServiceContextID, ServiceHeader."Payment Discount Context ID", 'Legacy service initialization must not refresh an existing context.');
        PaymentDiscountContextMgt.ApplySalesHeaderToSetup(SalesHeader, GLSetup);
        GLSetup.TestField("Pmt. Disc. Excl. VAT", true);
        GLSetup.TestField("Adjust for Payment Disc.", false);
        GLSetup.TestField("VAT Tolerance %", 2);
        Clear(GLSetup);
        PaymentDiscountContextMgt.ApplyPurchaseHeaderToSetup(PurchaseHeader, GLSetup);
        GLSetup.TestField("Pmt. Disc. Excl. VAT", true);
        GLSetup.TestField("VAT Tolerance %", 2);
        Clear(GLSetup);
        PaymentDiscountContextMgt.ApplyServiceHeaderToSetup(ServiceHeader, GLSetup);
        GLSetup.TestField("Pmt. Disc. Excl. VAT", true);
        GLSetup.TestField("VAT Tolerance %", 2);
        SalesHeader.TestField("Payment Discount %", 3);
        PurchaseHeader.TestField("Payment Discount %", 4);
        ServiceHeader.TestField("Payment Discount %", 5);
    end;

    [Test]
    procedure SalesContextIsInitializedOnceWithoutChangingDocumentDiscounts()
    var
        GLSetup: Record "General Ledger Setup";
        SalesHeader: Record "Sales Header";
        PaymentDiscountContextMgt: Codeunit "Payment Discount Context Mgt.";
        ContextID: Guid;
    begin
        // [SCENARIO] Explicit sales initialization cannot replace an existing context or recalculate document discounts.
        // [GIVEN] A sales header has discounts and a conditional-ledger context captured at two-percent VAT tolerance.
        SalesHeader."Payment Discount %" := 3;
        SalesHeader."VAT Base Discount %" := 1;
        GLSetup."VAT Tolerance %" := 2;
        PaymentDiscountContextMgt.InitializeSalesHeader(
            SalesHeader, GLSetup, "Payment Discount Method"::"Conditional Ledger", "Discount Combination"::" ");
        ContextID := SalesHeader."Payment Discount Context ID";

        GLSetup."VAT Tolerance %" := 5;

        // [WHEN] Initialization requests another method and combination, then the header context is applied.
        PaymentDiscountContextMgt.InitializeSalesHeader(
            SalesHeader, GLSetup, "Payment Discount Method"::"Deduct on Invoice Lines", "Discount Combination"::"Line + Invoice + Payment");
        PaymentDiscountContextMgt.ApplySalesHeaderToSetup(SalesHeader, GLSetup);

        // [THEN] The original context, VAT tolerance, method and document discount percentages are preserved.
        Assert.AreEqual(ContextID, SalesHeader."Payment Discount Context ID", 'Repeated initialization must not replace the sales context.');
        Assert.AreEqual(2, GLSetup."VAT Tolerance %", 'Sales preparation must apply the original setup, not current setup.');
        SalesHeader.TestField("Payment Discount %", 3);
        SalesHeader.TestField("VAT Base Discount %", 1);
        VerifyContextMethod(ContextID, "Payment Discount Method"::"Conditional Ledger");
    end;

    [Test]
    procedure PurchaseContextIsInitializedOnceWithoutChangingDocumentDiscounts()
    var
        GLSetup: Record "General Ledger Setup";
        PurchaseHeader: Record "Purchase Header";
        PaymentDiscountContextMgt: Codeunit "Payment Discount Context Mgt.";
        ContextID: Guid;
    begin
        // [SCENARIO] Explicit purchase initialization cannot replace an existing context or recalculate document discounts.
        // [GIVEN] A purchase header has discounts and a conditional-document context captured at two-percent VAT tolerance.
        PurchaseHeader."Payment Discount %" := 3;
        PurchaseHeader."VAT Base Discount %" := 1;
        GLSetup."VAT Tolerance %" := 2;
        PaymentDiscountContextMgt.InitializePurchaseHeader(
            PurchaseHeader, GLSetup, "Payment Discount Method"::"Conditional Document", "Discount Combination"::" ");
        ContextID := PurchaseHeader."Payment Discount Context ID";

        GLSetup."VAT Tolerance %" := 5;

        // [WHEN] Initialization requests another method and combination, then the header context is applied.
        PaymentDiscountContextMgt.InitializePurchaseHeader(
            PurchaseHeader, GLSetup, "Payment Discount Method"::"Conditional Ledger", "Discount Combination"::"Line + Invoice + Payment");
        PaymentDiscountContextMgt.ApplyPurchaseHeaderToSetup(PurchaseHeader, GLSetup);

        // [THEN] The original context, VAT tolerance, method and document discount percentages are preserved.
        Assert.AreEqual(ContextID, PurchaseHeader."Payment Discount Context ID", 'Repeated initialization must not replace the purchase context.');
        Assert.AreEqual(2, GLSetup."VAT Tolerance %", 'Purchase preparation must apply the original setup, not current setup.');
        PurchaseHeader.TestField("Payment Discount %", 3);
        PurchaseHeader.TestField("VAT Base Discount %", 1);
        VerifyContextMethod(ContextID, "Payment Discount Method"::"Conditional Document");
    end;

    [Test]
    procedure ServiceContextIsInitializedOnceWithoutChangingDocumentDiscounts()
    var
        GLSetup: Record "General Ledger Setup";
        ServiceHeader: Record "Service Header";
        PaymentDiscountContextMgt: Codeunit "Payment Discount Context Mgt.";
        ContextID: Guid;
    begin
        // [SCENARIO] Explicit service initialization cannot replace an existing context or recalculate document discounts.
        // [GIVEN] A service header has discounts and a conditional-ledger context captured at two-percent VAT tolerance.
        ServiceHeader."Payment Discount %" := 3;
        ServiceHeader."VAT Base Discount %" := 1;
        GLSetup."VAT Tolerance %" := 2;
        PaymentDiscountContextMgt.InitializeServiceHeader(
            ServiceHeader, GLSetup, "Payment Discount Method"::"Conditional Ledger", "Discount Combination"::" ");
        ContextID := ServiceHeader."Payment Discount Context ID";

        GLSetup."VAT Tolerance %" := 5;

        // [WHEN] Initialization requests another method and combination, then the header context is applied.
        PaymentDiscountContextMgt.InitializeServiceHeader(
            ServiceHeader, GLSetup, "Payment Discount Method"::"Conditional Document", "Discount Combination"::"Line + Invoice + Payment");
        PaymentDiscountContextMgt.ApplyServiceHeaderToSetup(ServiceHeader, GLSetup);

        // [THEN] The original context, VAT tolerance, method and document discount percentages are preserved.
        Assert.AreEqual(ContextID, ServiceHeader."Payment Discount Context ID", 'Repeated initialization must not replace the service context.');
        Assert.AreEqual(2, GLSetup."VAT Tolerance %", 'Service preparation must apply the original setup, not current setup.');
        ServiceHeader.TestField("Payment Discount %", 3);
        ServiceHeader.TestField("VAT Base Discount %", 1);
        VerifyContextMethod(ContextID, "Payment Discount Method"::"Conditional Ledger");
    end;

    [Test]
    procedure TransferredContextIsPreservedBeforeFirstInsert()
    var
        GLSetup: Record "General Ledger Setup";
        SalesHeader: Record "Sales Header";
        TransferredSalesHeader: Record "Sales Header";
        PaymentDiscountContextMgt: Codeunit "Payment Discount Context Mgt.";
    begin
        // [SCENARIO] A context explicitly transferred to an unsaved sales header survives initialization and insertion.
        // [GIVEN] A new header receives a context captured before the VAT tolerance changes.
        LibrarySales.CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::Order, '');
        GLSetup."VAT Tolerance %" := 2;
        PaymentDiscountContextMgt.InitializeSalesHeader(
            SalesHeader, GLSetup, "Payment Discount Method"::"Conditional Ledger", "Discount Combination"::" ");
        SalesHeader.Modify(true);
        TransferredSalesHeader.TransferFields(SalesHeader);
        TransferredSalesHeader."No." := NewDocumentNo();
        GLSetup."VAT Tolerance %" := 5;

        // [WHEN] The transferred header is initialized with different settings and inserted for the first time.
        PaymentDiscountContextMgt.InitializeSalesHeader(
            TransferredSalesHeader, GLSetup, "Payment Discount Method"::"Conditional Document", "Discount Combination"::" ");
        TransferredSalesHeader.Insert(false);

        // [THEN] The saved header retains the transferred identity and original two-percent VAT tolerance.
        TransferredSalesHeader.Get(TransferredSalesHeader."Document Type", TransferredSalesHeader."No.");
        Assert.AreEqual(SalesHeader."Payment Discount Context ID", TransferredSalesHeader."Payment Discount Context ID", 'Initialization and insertion must preserve an explicitly transferred context.');
        PaymentDiscountContextMgt.ApplySalesHeaderToSetup(TransferredSalesHeader, GLSetup);
        Assert.AreEqual(2, GLSetup."VAT Tolerance %", 'A transferred context must retain the original setup.');
    end;

    [Test]
    procedure PersistedDocumentContextReferencesCannotBeChanged()
    var
        GLSetup: Record "General Ledger Setup";
        SalesHeader: Record "Sales Header";
        PurchaseHeader: Record "Purchase Header";
        ServiceHeader: Record "Service Header";
        PaymentDiscountContextMgt: Codeunit "Payment Discount Context Mgt.";
        ReplacementContextID: Guid;
    begin
        // [SCENARIO] Persisted sales, purchase and service headers cannot replace or clear their captured contexts.
        // [GIVEN] Committed headers have captured contexts and another valid context is available.
        LibrarySales.CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::Order, '');
        LibraryPurchase.CreatePurchHeader(PurchaseHeader, PurchaseHeader."Document Type"::Order, '');
        LibraryService.CreateServiceHeader(ServiceHeader, ServiceHeader."Document Type"::Order, '');
        PaymentDiscountContextMgt.InitializeSalesHeader(
            SalesHeader, GLSetup, "Payment Discount Method"::"Conditional Ledger", "Discount Combination"::" ");
        PaymentDiscountContextMgt.InitializePurchaseHeader(
            PurchaseHeader, GLSetup, "Payment Discount Method"::"Conditional Ledger", "Discount Combination"::" ");
        PaymentDiscountContextMgt.InitializeServiceHeader(
            ServiceHeader, GLSetup, "Payment Discount Method"::"Conditional Ledger", "Discount Combination"::" ");
        ReplacementContextID := PaymentDiscountContextMgt.CreateContext(
            GLSetup, "Payment Discount Method"::"Conditional Document", "Discount Combination"::" ");
        SalesHeader.Modify(true);
        PurchaseHeader.Modify(true);
        ServiceHeader.Modify(true);
        Commit();

        // [WHEN] Validation and direct modification attempt to replace or clear the saved context references.
        SalesHeader.Get(SalesHeader."Document Type", SalesHeader."No.");
        asserterror SalesHeader.Validate("Payment Discount Context ID", ReplacementContextID);

        // [THEN] Every attempt is rejected, including modifications that bypass table triggers.
        Assert.ExpectedError('cannot be changed');
        PurchaseHeader.Get(PurchaseHeader."Document Type", PurchaseHeader."No.");
        asserterror PurchaseHeader.Validate("Payment Discount Context ID", ReplacementContextID);
        Assert.ExpectedError('cannot be changed');
        ServiceHeader.Get(ServiceHeader."Document Type", ServiceHeader."No.");
        asserterror ServiceHeader.Validate("Payment Discount Context ID", ReplacementContextID);
        Assert.ExpectedError('cannot be changed');

        SalesHeader.Get(SalesHeader."Document Type", SalesHeader."No.");
        SalesHeader."Payment Discount Context ID" := ReplacementContextID;
        asserterror SalesHeader.Modify(false);
        Assert.ExpectedError('cannot be changed');
        PurchaseHeader.Get(PurchaseHeader."Document Type", PurchaseHeader."No.");
        Clear(PurchaseHeader."Payment Discount Context ID");
        asserterror PurchaseHeader.Modify(false);
        Assert.ExpectedError('cannot be changed');
        ServiceHeader.Get(ServiceHeader."Document Type", ServiceHeader."No.");
        ServiceHeader."Payment Discount Context ID" := ReplacementContextID;
        asserterror ServiceHeader.Modify(true);
        Assert.ExpectedError('cannot be changed');
    end;

    [Test]
    procedure StaleHeaderCannotReplaceOrReinitializePersistedContext()
    var
        GLSetup: Record "General Ledger Setup";
        SalesHeader: Record "Sales Header";
        StaleSalesHeader: Record "Sales Header";
        PaymentDiscountContextMgt: Codeunit "Payment Discount Context Mgt.";
    begin
        // [SCENARIO] A stale sales buffer cannot overwrite or reinitialize a context saved by another buffer.
        // [GIVEN] A stale header has no context, but its persisted counterpart has since been initialized.
        LibrarySales.CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::Order, '');
        StaleSalesHeader := SalesHeader;
        PaymentDiscountContextMgt.InitializeSalesHeader(
            SalesHeader, GLSetup, "Payment Discount Method"::"Conditional Ledger", "Discount Combination"::" ");
        SalesHeader.Modify(true);
        Commit();

        // [WHEN] The stale buffer is saved or passed to either context initialization overload.
        asserterror StaleSalesHeader.Modify(false);

        // [THEN] Each path rejects the stale context instead of replacing the persisted snapshot.
        Assert.ExpectedError('cannot be changed');
        asserterror PaymentDiscountContextMgt.InitializeSalesHeader(
            StaleSalesHeader, GLSetup, "Payment Discount Method"::"Conditional Document", "Discount Combination"::" ");
        Assert.ExpectedError('cannot be changed');
        asserterror PaymentDiscountContextMgt.InitializeSalesHeader(StaleSalesHeader, GLSetup);
        Assert.ExpectedError('cannot be changed');
    end;

    [Test]
    procedure DocumentPreparationRequiresExplicitInitialization()
    var
        GLSetup: Record "General Ledger Setup";
        SalesHeader: Record "Sales Header";
        PurchaseHeader: Record "Purchase Header";
        ServiceHeader: Record "Service Header";
        PaymentDiscountContextMgt: Codeunit "Payment Discount Context Mgt.";
    begin
        // [SCENARIO] Document preparation never silently creates or substitutes a missing payment discount context.
        // [GIVEN] Sales, purchase and service headers have no captured context.
        // [WHEN] Preparation is requested, or sales initialization receives an unknown context identity.
        asserterror PaymentDiscountContextMgt.ApplySalesHeaderToSetup(SalesHeader, GLSetup);

        // [THEN] Every path requests explicit initialization or migration.
        Assert.ExpectedError('Complete the document context initialization or migration');
        asserterror PaymentDiscountContextMgt.ApplyPurchaseHeaderToSetup(PurchaseHeader, GLSetup);
        Assert.ExpectedError('Complete the document context initialization or migration');
        asserterror PaymentDiscountContextMgt.ApplyServiceHeaderToSetup(ServiceHeader, GLSetup);
        Assert.ExpectedError('Complete the document context initialization or migration');

        SalesHeader."Payment Discount Context ID" := CreateGuid();
        asserterror PaymentDiscountContextMgt.InitializeSalesHeader(
            SalesHeader, GLSetup, "Payment Discount Method"::"Conditional Ledger", "Discount Combination"::" ");
        Assert.ExpectedError('Complete the document context initialization or migration');
    end;

    [Test]
    procedure PaymentDiscountContextCannotBeDeleted()
    var
        GLSetup: Record "General Ledger Setup";
        PaymentDiscountContext: Record "Payment Discount Context";
        PaymentDiscountContextMgt: Codeunit "Payment Discount Context Mgt.";
        ContextID: Guid;
    begin
        // [SCENARIO] Captured contexts remain available to documents even when deletion bypasses table triggers.
        // [GIVEN] A committed payment discount context.
        ContextID := PaymentDiscountContextMgt.CreateContext(
            GLSetup, "Payment Discount Method"::"Conditional Ledger", "Discount Combination"::" ");
        Commit();

        PaymentDiscountContext.Get(ContextID);

        // [WHEN] The context is deleted without running its table trigger.
        asserterror PaymentDiscountContext.Delete(false);

        // [THEN] Deletion is rejected and the original context still exists.
        Assert.ExpectedError('cannot be changed');
        Assert.IsTrue(PaymentDiscountContext.Get(ContextID), 'A captured context must remain available to every document referencing it.');
    end;

    [Test]
    procedure SalesCopyPreservesEquivalentTargetContext()
    begin
        // [SCENARIO] Copying a sales document with equivalent settings retains the target snapshot identity.
        // [GIVEN] Source and target have different context identities but equivalent captured settings.
        // [WHEN] The source document is copied without recalculating lines.
        // [THEN] Source line amounts are copied and the target keeps its own context.
        VerifySalesCopyContext(false, false, false);
    end;

    [Test]
    procedure PurchaseCopyPreservesEquivalentTargetContext()
    begin
        // [SCENARIO] Copying a purchase document with equivalent settings retains the target snapshot identity.
        // [GIVEN] Source and target have different context identities but equivalent captured settings.
        // [WHEN] The source document is copied without recalculating lines.
        // [THEN] Source line amounts are copied and the target keeps its own context.
        VerifyPurchaseCopyContext(false, false, false);
    end;

    [Test]
    procedure SalesCopyContextMismatchRequiresExplicitRecalculation()
    begin
        // [SCENARIO] Copying sales lines between incompatible contexts requires explicit recalculation.
        // [GIVEN] Source and target have different captured VAT tolerances.
        // [WHEN] Copying is attempted without recalculation and retried with recalculation enabled.
        // [THEN] The first attempt preserves the target, and the retry copies lines without replacing its context.
        VerifySalesCopyContext(true, false, false);
    end;

    [Test]
    procedure PurchaseCopyContextMismatchRequiresExplicitRecalculation()
    begin
        // [SCENARIO] Copying purchase lines between incompatible contexts requires explicit recalculation.
        // [GIVEN] Source and target have different captured VAT tolerances.
        // [WHEN] Copying is attempted without recalculation and retried with recalculation enabled.
        // [THEN] The first attempt preserves the target, and the retry copies lines without replacing its context.
        VerifyPurchaseCopyContext(true, false, false);
    end;

    [Test]
    procedure CopyContextMismatchRejectsSystemCreatedLines()
    begin
        // [SCENARIO] Recalculation cannot bypass context incompatibility for system-created document lines.
        // [GIVEN] Sales and purchase sources contain system-created lines and incompatible captured settings.
        // [WHEN] Each source is copied first without recalculation and then with recalculation enabled.
        // [THEN] Both copy paths reject the source rather than copying lines that cannot be recalculated.
        VerifySalesCopyContext(true, true, false);
        VerifyPurchaseCopyContext(true, true, false);
    end;

    [Test]
    procedure CopyMethodAndCombinationChangesRequireRecalculation()
    var
        GLSetup: Record "General Ledger Setup";
        TargetContext: Record "Payment Discount Context";
        PaymentDiscountContextMgt: Codeunit "Payment Discount Context Mgt.";
        DifferentMethod: Enum "Payment Discount Method";
        DifferentCombination: Enum "Discount Combination";
        DifferentMethodContextID: Guid;
        DifferentCombinationContextID: Guid;
    begin
        // [SCENARIO] A different payment discount method or combination requires explicit copy recalculation.
        // [GIVEN] Source contexts differ from the target by method or combination, but not by captured setup.
        GLSetup.Get();
        TargetContext.Get(PaymentDiscountContextMgt.CreateLegacyContext(GLSetup));
        if TargetContext.Method = TargetContext.Method::"Conditional Ledger" then
            DifferentMethod := DifferentMethod::"Conditional Document"
        else
            DifferentMethod := DifferentMethod::"Conditional Ledger";
        if TargetContext.Combination = TargetContext.Combination::"Line + Invoice + Payment" then
            DifferentCombination := DifferentCombination::"Line * Invoice * Payment"
        else
            DifferentCombination := DifferentCombination::"Line + Invoice + Payment";
        DifferentMethodContextID := PaymentDiscountContextMgt.CreateContext(GLSetup, DifferentMethod, TargetContext.Combination);
        DifferentCombinationContextID := PaymentDiscountContextMgt.CreateContext(GLSetup, TargetContext.Method, DifferentCombination);
        Commit();

        // [WHEN] Compatibility is checked without recalculation and then with recalculation enabled.
        asserterror PaymentDiscountContextMgt.CheckCopyContext(DifferentMethodContextID, TargetContext.ID, false);

        // [THEN] Both differences are rejected without recalculation and accepted through the explicit recalculation path.
        Assert.ExpectedError('incompatible payment discount contexts');
        asserterror PaymentDiscountContextMgt.CheckCopyContext(DifferentCombinationContextID, TargetContext.ID, false);
        Assert.ExpectedError('incompatible payment discount contexts');
        Assert.IsTrue(PaymentDiscountContextMgt.CheckCopyContext(DifferentMethodContextID, TargetContext.ID, true), 'Changing methods requires the explicit recalculation path.');
        Assert.IsTrue(PaymentDiscountContextMgt.CheckCopyContext(DifferentCombinationContextID, TargetContext.ID, true), 'Changing combinations requires the explicit recalculation path.');
    end;

    [Test]
    procedure CopyDoesNotUseLiveSetupInsteadOfCapturedSetup()
    var
        GLSetup: Record "General Ledger Setup";
        PaymentDiscountContextMgt: Codeunit "Payment Discount Context Mgt.";
        ContextID: Guid;
    begin
        // [SCENARIO] Matching contexts permit copying after company setup changes without changing the captured settings.
        // [GIVEN] A context captures a VAT tolerance different from the persisted general ledger setup.
        GLSetup.Get();
        ChangeVATTolerance(GLSetup);
        ContextID := PaymentDiscountContextMgt.CreateLegacyContext(GLSetup);
        Commit();

        // [WHEN] Copy compatibility is checked with and without recalculation.
        Assert.IsFalse(PaymentDiscountContextMgt.CheckCopyContext(ContextID, ContextID, true), 'Matching contexts must not require recalculation after setup changes.');
        Assert.IsFalse(PaymentDiscountContextMgt.CheckCopyContext(ContextID, ContextID, false), 'Copying must retain the captured context instead of requiring live setup.');
    end;

    [Test]
    procedure CopyRequiresKnownSourceAndTargetContexts()
    var
        GLSetup: Record "General Ledger Setup";
        PaymentDiscountContextMgt: Codeunit "Payment Discount Context Mgt.";
        ContextID: Guid;
        EmptyContextID: Guid;
    begin
        // [SCENARIO] Legacy-to-legacy copying is allowed, but context-aware copying requires known contexts at both ends.
        // [GIVEN] One captured context and empty or unknown context identities.
        GLSetup.Get();
        ContextID := PaymentDiscountContextMgt.CreateLegacyContext(GLSetup);
        Commit();

        // [WHEN] Copy compatibility is checked for the legacy pair and for each missing-context combination.
        // [THEN] Only the legacy pair retains the old path; every incomplete context-aware pair requests initialization.
        Assert.IsFalse(PaymentDiscountContextMgt.CheckCopyContext(EmptyContextID, EmptyContextID, false), 'Legacy documents without context must retain the existing copy path.');
        asserterror PaymentDiscountContextMgt.CheckCopyContext(EmptyContextID, ContextID, true);
        Assert.ExpectedError('Complete the document context initialization or migration');
        asserterror PaymentDiscountContextMgt.CheckCopyContext(ContextID, EmptyContextID, true);
        Assert.ExpectedError('Complete the document context initialization or migration');
        asserterror PaymentDiscountContextMgt.CheckCopyContext(CreateGuid(), ContextID, true);
        Assert.ExpectedError('Complete the document context initialization or migration');
    end;

    [Test]
    procedure ArchiveCopyPreservesEquivalentTargetContexts()
    begin
        // [SCENARIO] Copying archived sales and purchase documents preserves an equivalent target context.
        // [GIVEN] Archived sources and current targets have distinct context identities with equivalent settings.
        // [WHEN] Archived document lines are copied without recalculation.
        // [THEN] Line amounts are copied while each target keeps its own snapshot identity.
        VerifySalesCopyContext(false, false, true);
        VerifyPurchaseCopyContext(false, false, true);
    end;

    [Test]
    procedure ArchiveCopyRequiresExplicitContextRecalculation()
    begin
        // [SCENARIO] Incompatible archived contexts require explicit line recalculation before copying.
        // [GIVEN] Archived sales and purchase sources have different captured VAT tolerances from their targets.
        // [WHEN] Copying is attempted without recalculation and retried with recalculation enabled.
        // [THEN] The first attempts preserve the targets, and the retries copy lines while retaining target contexts.
        VerifySalesCopyContext(true, false, true);
        VerifyPurchaseCopyContext(true, false, true);
    end;

    [Test]
    procedure ArchiveCopyRejectsUnrecalculatedSystemCreatedLines()
    begin
        // [SCENARIO] Archived system-created lines cannot bypass the recalculation requirement for incompatible contexts.
        // [GIVEN] Archived sales and purchase sources have system-created lines and incompatible captured settings.
        // [WHEN] Copying is attempted without recalculation and retried with recalculation enabled.
        // [THEN] Both attempts fail rather than copying lines that cannot be recalculated.
        VerifySalesCopyContext(true, true, true);
        VerifyPurchaseCopyContext(true, true, true);
    end;

    [Test]
    [HandlerFunctions('ConfirmRestoreHandler,RestoreMessageHandler')]
    procedure SalesArchiveRestorePreservesContextAndAmounts()
    var
        GLSetup: Record "General Ledger Setup";
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        SalesHeaderArchive: Record "Sales Header Archive";
        ArchiveManagement: Codeunit ArchiveManagement;
        PaymentDiscountContextMgt: Codeunit "Payment Discount Context Mgt.";
        ContextID: Guid;
    begin
        // [SCENARIO] Restoring a sales archive preserves its captured context and restores archived line amounts.
        // [GIVEN] A context-aware sales order was archived at amount 100 before its line price changed to 200.
        LibrarySales.CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::Order, LibrarySales.CreateCustomerNo());
        SalesHeader.Validate("Prices Including VAT", false);
        SalesHeader.Validate("Payment Discount %", 0);
        GLSetup.Get();
        PaymentDiscountContextMgt.InitializeSalesHeader(SalesHeader, GLSetup);
        ContextID := SalesHeader."Payment Discount Context ID";
        SalesHeader.Modify(true);
        LibrarySales.CreateSalesLine(SalesLine, SalesHeader, SalesLine.Type::"G/L Account", LibraryERM.CreateGLAccountWithSalesSetup(), 1);
        SalesLine.Validate("Unit Price", 100);
        SalesLine.Modify(true);
        ArchiveManagement.StoreSalesDocument(SalesHeader, false);
        SalesHeaderArchive.SetRange("Document Type", SalesHeader."Document Type");
        SalesHeaderArchive.SetRange("No.", SalesHeader."No.");
        SalesHeaderArchive.FindLast();
        SalesHeaderArchive.TestField("Payment Discount Context ID", ContextID);
        SalesLine.Validate("Unit Price", 200);
        SalesLine.Modify(true);

        // [WHEN] The archived version is restored.
        ArchiveManagement.RestoreSalesDocument(SalesHeaderArchive);

        // [THEN] The order retains the captured context and its line amount returns to 100.
        SalesHeader.Get(SalesHeader."Document Type", SalesHeader."No.");
        SalesHeader.TestField("Payment Discount Context ID", ContextID);
        SalesLine.Get(SalesHeader."Document Type", SalesHeader."No.", SalesLine."Line No.");
        SalesLine.TestField(Amount, 100);
    end;

    [Test]
    [HandlerFunctions('ConfirmRestoreHandler,RestoreMessageHandler')]
    procedure ServiceArchiveRestorePreservesCapturedContext()
    var
        GLSetup: Record "General Ledger Setup";
        ServiceHeader: Record "Service Header";
        ServiceHeaderArchive: Record "Service Header Archive";
        ServiceDocumentArchiveMgmt: Codeunit "Service Document Archive Mgmt.";
        PaymentDiscountContextMgt: Codeunit "Payment Discount Context Mgt.";
        ContextID: Guid;
    begin
        // [SCENARIO] Restoring a service archive retains its captured context and restores document discount values.
        // [GIVEN] A context-aware service order was archived before its payment discount changed from zero to one percent.
        LibraryService.CreateServiceHeader(ServiceHeader, ServiceHeader."Document Type"::Order, LibrarySales.CreateCustomerNo());
        ServiceHeader.Validate("Payment Discount %", 0);
        GLSetup.Get();
        PaymentDiscountContextMgt.InitializeServiceHeader(ServiceHeader, GLSetup);
        ContextID := ServiceHeader."Payment Discount Context ID";
        ServiceHeader.Modify(true);
        ServiceDocumentArchiveMgmt.ArchServiceDocumentNoConfirm(ServiceHeader);
        ServiceHeaderArchive.SetRange("Document Type", ServiceHeader."Document Type");
        ServiceHeaderArchive.SetRange("No.", ServiceHeader."No.");
        ServiceHeaderArchive.FindLast();
        ServiceHeaderArchive.TestField("Payment Discount Context ID", ContextID);
        ServiceHeader.Validate("Payment Discount %", 1);
        ServiceHeader.Modify(true);

        // [WHEN] The archived version is restored.
        ServiceDocumentArchiveMgmt.RestoreServiceDocument(ServiceHeaderArchive);

        // [THEN] The order retains the archived context and its payment discount returns to zero.
        ServiceHeader.Get(ServiceHeader."Document Type", ServiceHeader."No.");
        ServiceHeader.TestField("Payment Discount Context ID", ContextID);
        ServiceHeader.TestField("Payment Discount %", 0);
    end;

    [Test]
    procedure ArchiveReferencesCannotBeReplacedOrStampedLater()
    var
        GLSetup: Record "General Ledger Setup";
        SalesHeaderArchive: Record "Sales Header Archive";
        PurchaseHeaderArchive: Record "Purchase Header Archive";
        ServiceHeaderArchive: Record "Service Header Archive";
        LegacySalesHeaderArchive: Record "Sales Header Archive";
        LegacyPurchaseHeaderArchive: Record "Purchase Header Archive";
        LegacyServiceHeaderArchive: Record "Service Header Archive";
        PaymentDiscountContextMgt: Codeunit "Payment Discount Context Mgt.";
        ContextID: Guid;
        OtherContextID: Guid;
        EmptyContextID: Guid;
    begin
        // [SCENARIO] Archived context references are immutable and legacy archives cannot be backfilled.
        // [GIVEN] Sales, purchase and service archives exist both with and without captured contexts.
        GLSetup.Get();
        ContextID := PaymentDiscountContextMgt.CreateLegacyContext(GLSetup);
        OtherContextID := PaymentDiscountContextMgt.CreateLegacyContext(GLSetup);
        CreateSalesArchive(SalesHeaderArchive, ContextID);
        CreatePurchaseArchive(PurchaseHeaderArchive, ContextID);
        CreateServiceArchive(ServiceHeaderArchive, ContextID);
        CreateSalesArchive(LegacySalesHeaderArchive, EmptyContextID);
        CreatePurchaseArchive(LegacyPurchaseHeaderArchive, EmptyContextID);
        CreateServiceArchive(LegacyServiceHeaderArchive, EmptyContextID);
        Commit();

        // [WHEN] Contexts are replaced, cleared or backfilled through validation, renaming or direct modification.
        asserterror SalesHeaderArchive.Validate("Payment Discount Context ID", OtherContextID);

        // [THEN] All context changes are rejected, but unrelated archive maintenance remains allowed.
        Assert.ExpectedError('cannot be changed');
        SalesHeaderArchive."Payment Discount Context ID" := OtherContextID;
        asserterror SalesHeaderArchive.Rename(SalesHeaderArchive."Document Type", SalesHeaderArchive."No.", SalesHeaderArchive."Doc. No. Occurrence", SalesHeaderArchive."Version No." + 1);
        Assert.ExpectedError('cannot be changed');
        PurchaseHeaderArchive."Payment Discount Context ID" := OtherContextID;
        asserterror PurchaseHeaderArchive.Modify(false);
        Assert.ExpectedError('cannot be changed');
        Clear(ServiceHeaderArchive."Payment Discount Context ID");
        asserterror ServiceHeaderArchive.Modify(false);
        Assert.ExpectedError('cannot be changed');
        LegacySalesHeaderArchive."Payment Discount Context ID" := ContextID;
        asserterror LegacySalesHeaderArchive.Modify(false);
        Assert.ExpectedError('cannot be changed');
        LegacyPurchaseHeaderArchive."Payment Discount Context ID" := ContextID;
        asserterror LegacyPurchaseHeaderArchive.Modify(false);
        Assert.ExpectedError('cannot be changed');
        LegacyServiceHeaderArchive."Payment Discount Context ID" := ContextID;
        asserterror LegacyServiceHeaderArchive.Modify(false);
        Assert.ExpectedError('cannot be changed');

        SalesHeaderArchive.FindFirst();
        SalesHeaderArchive."Interaction Exist" := true;
        SalesHeaderArchive.Modify(false);
        SalesHeaderArchive.Delete(false);
    end;

    [Test]
    procedure SalesRestoreRejectsUnknownAndIncompatibleArchivesBeforeChanges()
    var
        GLSetup: Record "General Ledger Setup";
        SalesHeader: Record "Sales Header";
        SalesHeaderArchive: Record "Sales Header Archive";
        ArchiveManagement: Codeunit ArchiveManagement;
        PaymentDiscountContextMgt: Codeunit "Payment Discount Context Mgt.";
        ContextID: Guid;
        IncompatibleArchiveVersionNo: Integer;
    begin
        // [SCENARIO] Invalid archive contexts are rejected before modifying the current sales document.
        // [GIVEN] An existing target has one archive with incompatible settings and another with no context.
        GLSetup.Get();
        LibrarySales.CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::Order, '');
        SalesHeader."Posting Description" := 'Existing target';
        PaymentDiscountContextMgt.InitializeSalesHeader(SalesHeader, GLSetup);
        ContextID := SalesHeader."Payment Discount Context ID";
        SalesHeader.Modify(true);
        ArchiveManagement.StoreSalesDocument(SalesHeader, false);
        SalesHeaderArchive.SetRange("Document Type", SalesHeader."Document Type");
        SalesHeaderArchive.SetRange("No.", SalesHeader."No.");
        SalesHeaderArchive.SetRange("Doc. No. Occurrence", SalesHeader."Doc. No. Occurrence");
        SalesHeaderArchive.FindLast();

        // Clone a complete archive to deliberately introduce historical contexts that normal archiving would reject.
        SalesHeaderArchive."Version No." += 1;
        IncompatibleArchiveVersionNo := SalesHeaderArchive."Version No.";
        ChangeVATTolerance(GLSetup);
        SalesHeaderArchive."Payment Discount Context ID" := PaymentDiscountContextMgt.CreateLegacyContext(GLSetup);
        SalesHeaderArchive.Insert(false);
        SalesHeaderArchive."Version No." += 1;
        Clear(SalesHeaderArchive."Payment Discount Context ID");
        SalesHeaderArchive.Insert(false);
        Commit();

        // [WHEN] Restoration is attempted from each invalid archive.
        asserterror ArchiveManagement.RestoreSalesDocument(SalesHeaderArchive);

        // [THEN] Both restores fail and the target retains its posting description and original context.
        Assert.ExpectedError('Complete the document context initialization or migration');
        SalesHeaderArchive.Get(SalesHeader."Document Type", SalesHeader."No.", SalesHeader."Doc. No. Occurrence", IncompatibleArchiveVersionNo);
        asserterror ArchiveManagement.RestoreSalesDocument(SalesHeaderArchive);
        Assert.ExpectedError('incompatible payment discount contexts');

        SalesHeader.Get(SalesHeader."Document Type", SalesHeader."No.");
        SalesHeader.TestField("Posting Description", 'Existing target');
        SalesHeader.TestField("Payment Discount Context ID", ContextID);
    end;

    [Test]
    procedure RestoreRejectsSetupDriftAndAllowsLegacyDocuments()
    var
        GLSetup: Record "General Ledger Setup";
        PaymentDiscountContextMgt: Codeunit "Payment Discount Context Mgt.";
        ContextID: Guid;
        OtherContextID: Guid;
        EmptyContextID: Guid;
    begin
        // [SCENARIO] Restore accepts legacy and equivalent contexts but rejects captured settings that differ from live setup.
        // [GIVEN] Legacy blank references and contexts created from equivalent or changed setup.
        // [WHEN] Restore compatibility is checked for each combination.
        PaymentDiscountContextMgt.CheckRestoreContext(EmptyContextID, EmptyContextID);
        GLSetup.Get();
        ContextID := PaymentDiscountContextMgt.CreateLegacyContext(GLSetup);
        OtherContextID := PaymentDiscountContextMgt.CreateLegacyContext(GLSetup);
        PaymentDiscountContextMgt.CheckRestoreContext(ContextID, OtherContextID);
        ChangeVATTolerance(GLSetup);
        ContextID := PaymentDiscountContextMgt.CreateLegacyContext(GLSetup);
        Commit();

        asserterror PaymentDiscountContextMgt.CheckRestoreContext(ContextID, ContextID);

        // [THEN] The legacy and equivalent checks succeed, while setup drift raises an explicit error.
        Assert.ExpectedError('current payment discount setup differs');
    end;

    [Test]
    procedure DirectSalesPostingPreservesCapturedContext()
    begin
        // [SCENARIO] Direct sales invoice and credit memo posting propagate captured contexts without changing amounts.
        // [GIVEN] Each sales document has a captured context and a line amount of 100.
        // [WHEN] The invoice and credit memo are posted.
        // [THEN] Posted documents and customer ledger entries retain the source context and document amounts remain 100.
        VerifySalesPostingContext("Sales Document Type"::Invoice);
        VerifySalesPostingContext("Sales Document Type"::"Credit Memo");
    end;

    [Test]
    procedure PartialSalesOrderPostingRetainsOriginalContext()
    begin
        // [SCENARIO] Successive partial sales order postings retain the original captured context.
        // [GIVEN] A two-unit order has a captured context and only one unit is initially selected for posting.
        // [WHEN] Both portions are posted with an intervening initialization attempt using changed setup values.
        // [THEN] Separate posted documents retain the original context and each invoice amount is 100.
        VerifySalesPostingContext("Sales Document Type"::Order);
    end;

    [Test]
    procedure PartialSalesReturnPostingRetainsOriginalContext()
    begin
        // [SCENARIO] Successive partial sales return postings retain the original captured context.
        // [GIVEN] A two-unit return order has a captured context and only one unit is initially selected for posting.
        // [WHEN] Both portions are posted with an intervening initialization attempt using changed setup values.
        // [THEN] Separate posted returns retain the original context and each credit memo amount is 100.
        VerifySalesPostingContext("Sales Document Type"::"Return Order");
    end;

    [Test]
    procedure SeparateSalesShipmentAndInvoiceRetainContext()
    var
        GLSetup: Record "General Ledger Setup";
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        SalesShipmentHeader: Record "Sales Shipment Header";
        SalesInvoiceHeader: Record "Sales Invoice Header";
        PaymentDiscountContextMgt: Codeunit "Payment Discount Context Mgt.";
        ContextID: Guid;
        ShipmentNo: Code[20];
        InvoiceNo: Code[20];
    begin
        // [SCENARIO] Separately shipping and invoicing a sales order preserves the same captured context.
        // [GIVEN] A two-unit order has a captured context and one unit is selected for shipment.
        CreateSalesPostingDocument(SalesHeader, SalesLine, SalesHeader."Document Type"::Order, 2);
        GLSetup.Get();
        PaymentDiscountContextMgt.InitializeSalesHeader(SalesHeader, GLSetup);
        ContextID := SalesHeader."Payment Discount Context ID";
        SalesHeader.Modify(true);
        SalesLine.Validate("Qty. to Ship", 1);
        SalesLine.Modify(true);

        // [WHEN] One unit is shipped and then invoiced in a separate posting.
        ShipmentNo := LibrarySales.PostSalesDocument(SalesHeader, true, false);

        SalesHeader.Get(SalesHeader."Document Type", SalesHeader."No.");
        SalesHeader.TestField("Payment Discount Context ID", ContextID);
        SalesLine.Get(SalesHeader."Document Type", SalesHeader."No.", SalesLine."Line No.");
        SalesLine.Validate("Qty. to Invoice", 1);
        SalesLine.Modify(true);
        InvoiceNo := LibrarySales.PostSalesDocument(SalesHeader, false, true);

        // [THEN] Shipment, invoice and remaining order retain the original context, and the invoice amount is 100.
        SalesShipmentHeader.Get(ShipmentNo);
        SalesShipmentHeader.TestField("Payment Discount Context ID", ContextID);
        SalesInvoiceHeader.Get(InvoiceNo);
        SalesInvoiceHeader.TestField("Payment Discount Context ID", ContextID);
        SalesInvoiceHeader.CalcFields(Amount);
        SalesInvoiceHeader.TestField(Amount, 100);
        SalesHeader.Get(SalesHeader."Document Type", SalesHeader."No.");
        SalesHeader.TestField("Payment Discount Context ID", ContextID);
    end;

    [Test]
    procedure SalesPostingRejectsSetupDriftBeforeChanges()
    var
        GLSetup: Record "General Ledger Setup";
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        SalesInvoiceHeader: Record "Sales Invoice Header";
        PaymentDiscountContextMgt: Codeunit "Payment Discount Context Mgt.";
        ContextID: Guid;
    begin
        // [SCENARIO] Sales posting rejects changed discount setup before allocating posting numbers or invoicing lines.
        // [GIVEN] An invoice has a captured context and amount 100, but the persisted VAT tolerance has since changed.
        CreateSalesPostingDocument(SalesHeader, SalesLine, SalesHeader."Document Type"::Invoice, 1);
        GLSetup.Get();
        PaymentDiscountContextMgt.InitializeSalesHeader(SalesHeader, GLSetup);
        ContextID := SalesHeader."Payment Discount Context ID";
        SalesHeader.Modify(true);
        Commit();
        ChangeVATTolerance(GLSetup);
        GLSetup.Modify(true);

        // [WHEN] The invoice is posted with captured settings that differ from live setup.
        asserterror LibrarySales.PostSalesDocument(SalesHeader, true, true);

        // [THEN] Posting reports setup drift and leaves the source context, number, quantity and amount unchanged.
        Assert.ExpectedError('current payment discount setup differs');

        SalesHeader.Get(SalesHeader."Document Type", SalesHeader."No.");
        SalesHeader.TestField("Payment Discount Context ID", ContextID);
        SalesHeader.TestField("Posting No.", '');
        SalesLine.Get(SalesHeader."Document Type", SalesHeader."No.", SalesLine."Line No.");
        SalesLine.TestField("Quantity Invoiced", 0);
        SalesLine.TestField(Amount, 100);
        SalesInvoiceHeader.SetRange("Pre-Assigned No.", SalesHeader."No.");
        Assert.IsTrue(SalesInvoiceHeader.IsEmpty(), 'Rejected posting must not create a posted invoice.');
    end;

    [Test]
    procedure SalesPostingRequiresExactTransferredContext()
    var
        GLSetup: Record "General Ledger Setup";
        SalesHeader: Record "Sales Header";
        PaymentDiscountContextMgt: Codeunit "Payment Discount Context Mgt.";
        OtherContextID: Guid;
        EmptyContextID: Guid;
    begin
        // [SCENARIO] Sales posting must receive the exact persisted context identity, not merely equivalent settings.
        // [GIVEN] A saved invoice has a captured context and another context has equivalent settings.
        LibrarySales.CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::Invoice, '');
        GLSetup.Get();
        PaymentDiscountContextMgt.InitializeSalesHeader(SalesHeader, GLSetup);
        SalesHeader.Modify(true);
        OtherContextID := PaymentDiscountContextMgt.CreateLegacyContext(GLSetup);
        Commit();

        // [WHEN] The posting check receives an equivalent replacement identity or an empty identity.
        asserterror PaymentDiscountContextMgt.CheckSalesPostingContext(SalesHeader, OtherContextID);

        // [THEN] Both mismatches are rejected as attempts to change the captured context.
        Assert.ExpectedError('cannot be changed');
        asserterror PaymentDiscountContextMgt.CheckSalesPostingContext(SalesHeader, EmptyContextID);
        Assert.ExpectedError('cannot be changed');
    end;

    [Test]
    procedure SalesPostingDoesNotInitializeLegacyContext()
    var
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        SalesInvoiceHeader: Record "Sales Invoice Header";
        PostedDocumentNo: Code[20];
    begin
        // [SCENARIO] Posting a legacy sales invoice does not fabricate a historical context from current setup.
        // [GIVEN] A sales invoice has no captured context.
        CreateSalesPostingDocument(SalesHeader, SalesLine, SalesHeader."Document Type"::Invoice, 1);

        // [WHEN] The legacy invoice is posted.
        PostedDocumentNo := LibrarySales.PostSalesDocument(SalesHeader, true, true);

        // [THEN] The posted invoice still has no context.
        SalesInvoiceHeader.Get(PostedDocumentNo);
        Assert.IsTrue(IsNullGuid(SalesInvoiceHeader."Payment Discount Context ID"), 'Legacy posting must not invent a historical context from current setup.');
    end;

    [Test]
    procedure PostedSalesContextsCannotBeChangedOrBackfilled()
    var
        GLSetup: Record "General Ledger Setup";
        SalesInvoiceHeader: Record "Sales Invoice Header";
        SalesShipmentHeader: Record "Sales Shipment Header";
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        ReturnReceiptHeader: Record "Return Receipt Header";
        LegacySalesInvoiceHeader: Record "Sales Invoice Header";
        LegacySalesShipmentHeader: Record "Sales Shipment Header";
        LegacySalesCrMemoHeader: Record "Sales Cr.Memo Header";
        LegacyReturnReceiptHeader: Record "Return Receipt Header";
        PaymentDiscountContextMgt: Codeunit "Payment Discount Context Mgt.";
        ContextID: Guid;
        OtherContextID: Guid;
        EmptyContextID: Guid;
    begin
        // [SCENARIO] Posted sales contexts are immutable and legacy posted documents cannot be backfilled.
        // [GIVEN] Posted invoices, shipments, credit memos and return receipts exist with captured or blank contexts.
        GLSetup.Get();
        ContextID := PaymentDiscountContextMgt.CreateLegacyContext(GLSetup);
        OtherContextID := PaymentDiscountContextMgt.CreateLegacyContext(GLSetup);
        CreatePostedSalesHeaders(SalesInvoiceHeader, SalesShipmentHeader, SalesCrMemoHeader, ReturnReceiptHeader, ContextID);
        CreatePostedSalesHeaders(LegacySalesInvoiceHeader, LegacySalesShipmentHeader, LegacySalesCrMemoHeader, LegacyReturnReceiptHeader, EmptyContextID);
        Commit();

        // [WHEN] Context references are replaced, cleared, backfilled or inserted with an unknown identity.
        asserterror SalesInvoiceHeader.Validate("Payment Discount Context ID", OtherContextID);

        // [THEN] All invalid context changes fail, while unrelated print-count changes and deletion remain possible.
        Assert.ExpectedError('cannot be changed');
        SalesInvoiceHeader."Payment Discount Context ID" := OtherContextID;
        asserterror SalesInvoiceHeader.Rename(NewDocumentNo());
        Assert.ExpectedError('cannot be changed');
        SalesShipmentHeader."Payment Discount Context ID" := OtherContextID;
        asserterror SalesShipmentHeader.Modify(false);
        Assert.ExpectedError('cannot be changed');
        Clear(SalesCrMemoHeader."Payment Discount Context ID");
        asserterror SalesCrMemoHeader.Modify(false);
        Assert.ExpectedError('cannot be changed');
        ReturnReceiptHeader."Payment Discount Context ID" := OtherContextID;
        asserterror ReturnReceiptHeader.Modify(false);
        Assert.ExpectedError('cannot be changed');
        LegacySalesInvoiceHeader."Payment Discount Context ID" := ContextID;
        asserterror LegacySalesInvoiceHeader.Modify(false);
        Assert.ExpectedError('cannot be changed');
        LegacySalesShipmentHeader."Payment Discount Context ID" := ContextID;
        asserterror LegacySalesShipmentHeader.Modify(false);
        Assert.ExpectedError('cannot be changed');
        LegacySalesCrMemoHeader."Payment Discount Context ID" := ContextID;
        asserterror LegacySalesCrMemoHeader.Modify(false);
        Assert.ExpectedError('cannot be changed');
        LegacyReturnReceiptHeader."Payment Discount Context ID" := ContextID;
        asserterror LegacyReturnReceiptHeader.Modify(false);
        Assert.ExpectedError('cannot be changed');
        LegacySalesInvoiceHeader."No." := NewDocumentNo();
        LegacySalesInvoiceHeader."Payment Discount Context ID" := CreateGuid();
        asserterror LegacySalesInvoiceHeader.Insert(false);
        Assert.ExpectedError('Complete the document context initialization or migration');

        ReturnReceiptHeader.Get(ReturnReceiptHeader."No.");
        ReturnReceiptHeader."No. Printed" := 1;
        ReturnReceiptHeader.Modify(false);
        ReturnReceiptHeader.Delete(false);
    end;

    [Test]
    procedure PostedSalesCopyCannotInitializeLegacyTarget()
    var
        GLSetup: Record "General Ledger Setup";
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        ToSalesHeader: Record "Sales Header";
        ToSalesLine: Record "Sales Line";
        PaymentDiscountContextMgt: Codeunit "Payment Discount Context Mgt.";
        CopyDocumentMgt: Codeunit "Copy Document Mgt.";
        PostedDocumentNo: Code[20];
    begin
        // [SCENARIO] Copying a posted sales invoice cannot silently initialize a legacy target.
        // [GIVEN] A context-aware posted invoice and a legacy target invoice with an existing line.
        CreateSalesPostingDocument(SalesHeader, SalesLine, SalesHeader."Document Type"::Invoice, 1);
        GLSetup.Get();
        PaymentDiscountContextMgt.InitializeSalesHeader(SalesHeader, GLSetup);
        SalesHeader.Modify(true);
        PostedDocumentNo := LibrarySales.PostSalesDocument(SalesHeader, true, true);
        LibrarySales.CreateSalesHeader(ToSalesHeader, ToSalesHeader."Document Type"::Invoice, SalesHeader."Sell-to Customer No.");
        LibrarySales.CreateSalesLine(ToSalesLine, ToSalesHeader, ToSalesLine.Type::" ", '', 0);
        ToSalesLine.Description := 'Existing target line';
        ToSalesLine.Modify(true);
        Commit();

        // [WHEN] The posted invoice is copied with recalculation enabled.
        CopyDocumentMgt.SetProperties(true, true, false, false, true, false, false);
        asserterror CopyDocumentMgt.CopySalesDoc("Sales Document Type From"::"Posted Invoice", PostedDocumentNo, ToSalesHeader);

        // [THEN] The missing target context is rejected without initializing or clearing the target.
        Assert.ExpectedError('Complete the document context initialization or migration');

        ToSalesHeader.Get(ToSalesHeader."Document Type", ToSalesHeader."No.");
        Assert.IsTrue(IsNullGuid(ToSalesHeader."Payment Discount Context ID"), 'Copying must not initialize a legacy target implicitly.');
        ToSalesLine.Get(ToSalesHeader."Document Type", ToSalesHeader."No.", ToSalesLine."Line No.");
        ToSalesLine.TestField(Description, 'Existing target line');
    end;

    [Test]
    procedure DirectPurchasePostingPreservesCapturedContext()
    begin
        // [SCENARIO] Direct purchase invoice and credit memo posting propagate captured contexts without changing amounts.
        // [GIVEN] Each purchase document has a captured context and a line amount of 100.
        // [WHEN] The invoice and credit memo are posted.
        // [THEN] Posted documents and vendor ledger entries retain the source context and document amounts remain 100.
        VerifyPurchasePostingContext("Purchase Document Type"::Invoice);
        VerifyPurchasePostingContext("Purchase Document Type"::"Credit Memo");
    end;

    [Test]
    procedure PartialPurchaseOrderPostingRetainsOriginalContext()
    begin
        // [SCENARIO] Successive partial purchase order postings retain the original captured context.
        // [GIVEN] A two-unit order has a captured context and only one unit is initially selected for posting.
        // [WHEN] Both portions are posted with an intervening initialization attempt using changed setup values.
        // [THEN] Separate receipts and invoices retain the original context and each invoice amount is 100.
        VerifyPurchasePostingContext("Purchase Document Type"::Order);
    end;

    [Test]
    procedure PartialPurchaseReturnPostingRetainsOriginalContext()
    begin
        // [SCENARIO] Successive partial purchase return postings retain the original captured context.
        // [GIVEN] A two-unit return order has a captured context and only one unit is initially selected for posting.
        // [WHEN] Both portions are posted with an intervening initialization attempt using changed setup values.
        // [THEN] Separate return shipments and credit memos retain the original context and each credit memo amount is 100.
        VerifyPurchasePostingContext("Purchase Document Type"::"Return Order");
    end;

    [Test]
    procedure SeparatePurchaseReceiptAndInvoiceRetainContext()
    var
        GLSetup: Record "General Ledger Setup";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        PurchRcptHeader: Record "Purch. Rcpt. Header";
        PurchInvHeader: Record "Purch. Inv. Header";
        PaymentDiscountContextMgt: Codeunit "Payment Discount Context Mgt.";
        ContextID: Guid;
        ReceiptNo: Code[20];
        InvoiceNo: Code[20];
    begin
        // [SCENARIO] Separately receiving and invoicing a purchase order preserves the same captured context.
        // [GIVEN] A two-unit order has a captured context and one unit is selected for receipt.
        CreatePurchasePostingDocument(PurchaseHeader, PurchaseLine, PurchaseHeader."Document Type"::Order, 2);
        GLSetup.Get();
        PaymentDiscountContextMgt.InitializePurchaseHeader(PurchaseHeader, GLSetup);
        ContextID := PurchaseHeader."Payment Discount Context ID";
        PurchaseHeader.Modify(true);
        PurchaseLine.Validate("Qty. to Receive", 1);
        PurchaseLine.Modify(true);

        // [WHEN] One unit is received and then invoiced in a separate posting.
        ReceiptNo := LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, false);

        PurchaseHeader.Get(PurchaseHeader."Document Type", PurchaseHeader."No.");
        PurchaseHeader.TestField("Payment Discount Context ID", ContextID);
        PurchaseLine.Get(PurchaseHeader."Document Type", PurchaseHeader."No.", PurchaseLine."Line No.");
        PurchaseLine.Validate("Qty. to Invoice", 1);
        PurchaseLine.Modify(true);
        InvoiceNo := LibraryPurchase.PostPurchaseDocument(PurchaseHeader, false, true);

        // [THEN] Receipt, invoice and remaining order retain the original context, and the invoice amount is 100.
        PurchRcptHeader.Get(ReceiptNo);
        PurchRcptHeader.TestField("Payment Discount Context ID", ContextID);
        PurchInvHeader.Get(InvoiceNo);
        PurchInvHeader.TestField("Payment Discount Context ID", ContextID);
        PurchInvHeader.CalcFields(Amount);
        PurchInvHeader.TestField(Amount, 100);
        PurchaseHeader.Get(PurchaseHeader."Document Type", PurchaseHeader."No.");
        PurchaseHeader.TestField("Payment Discount Context ID", ContextID);
    end;

    [Test]
    procedure PurchasePostingRejectsSetupDriftBeforeChanges()
    var
        GLSetup: Record "General Ledger Setup";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        PurchInvHeader: Record "Purch. Inv. Header";
        PaymentDiscountContextMgt: Codeunit "Payment Discount Context Mgt.";
        ContextID: Guid;
    begin
        // [SCENARIO] Purchase posting rejects changed discount setup before allocating posting numbers or invoicing lines.
        // [GIVEN] An invoice has a captured context and amount 100, but the persisted VAT tolerance has since changed.
        CreatePurchasePostingDocument(PurchaseHeader, PurchaseLine, PurchaseHeader."Document Type"::Invoice, 1);
        GLSetup.Get();
        PaymentDiscountContextMgt.InitializePurchaseHeader(PurchaseHeader, GLSetup);
        ContextID := PurchaseHeader."Payment Discount Context ID";
        PurchaseHeader.Modify(true);
        Commit();
        ChangeVATTolerance(GLSetup);
        GLSetup.Modify(true);

        // [WHEN] The invoice is posted with captured settings that differ from live setup.
        asserterror LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, true);

        // [THEN] Posting reports setup drift and leaves the source context, number, quantity and amount unchanged.
        Assert.ExpectedError('current payment discount setup differs');

        PurchaseHeader.Get(PurchaseHeader."Document Type", PurchaseHeader."No.");
        PurchaseHeader.TestField("Payment Discount Context ID", ContextID);
        PurchaseHeader.TestField("Posting No.", '');
        PurchaseLine.Get(PurchaseHeader."Document Type", PurchaseHeader."No.", PurchaseLine."Line No.");
        PurchaseLine.TestField("Quantity Invoiced", 0);
        PurchaseLine.TestField(Amount, 100);
        PurchInvHeader.SetRange("Pre-Assigned No.", PurchaseHeader."No.");
        Assert.IsTrue(PurchInvHeader.IsEmpty(), 'Rejected posting must not create a posted invoice.');
    end;

    [Test]
    procedure PurchasePostingRequiresExactTransferredContext()
    var
        GLSetup: Record "General Ledger Setup";
        PurchaseHeader: Record "Purchase Header";
        PaymentDiscountContextMgt: Codeunit "Payment Discount Context Mgt.";
        OtherContextID: Guid;
        EmptyContextID: Guid;
    begin
        // [SCENARIO] Purchase posting must receive the exact persisted context identity, not merely equivalent settings.
        // [GIVEN] A saved invoice has a captured context and another context has equivalent settings.
        LibraryPurchase.CreatePurchHeader(PurchaseHeader, PurchaseHeader."Document Type"::Invoice, '');
        GLSetup.Get();
        PaymentDiscountContextMgt.InitializePurchaseHeader(PurchaseHeader, GLSetup);
        PurchaseHeader.Modify(true);
        OtherContextID := PaymentDiscountContextMgt.CreateLegacyContext(GLSetup);
        Commit();

        // [WHEN] The posting check receives an equivalent replacement identity or an empty identity.
        asserterror PaymentDiscountContextMgt.CheckPurchasePostingContext(PurchaseHeader, OtherContextID);

        // [THEN] Both mismatches are rejected as attempts to change the captured context.
        Assert.ExpectedError('cannot be changed');
        asserterror PaymentDiscountContextMgt.CheckPurchasePostingContext(PurchaseHeader, EmptyContextID);
        Assert.ExpectedError('cannot be changed');
    end;

    [Test]
    procedure PurchasePostingRejectsStaleContextBeforeChanges()
    var
        GLSetup: Record "General Ledger Setup";
        PurchaseHeader: Record "Purchase Header";
        StalePurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        PaymentDiscountContextMgt: Codeunit "Payment Discount Context Mgt.";
        ContextID: Guid;
    begin
        // [SCENARIO] A stale purchase header cannot bypass a context saved after the buffer was read.
        // [GIVEN] A stale invoice buffer has no context, while its persisted header has since captured one.
        CreatePurchasePostingDocument(PurchaseHeader, PurchaseLine, PurchaseHeader."Document Type"::Invoice, 1);
        StalePurchaseHeader := PurchaseHeader;
        GLSetup.Get();
        PaymentDiscountContextMgt.InitializePurchaseHeader(PurchaseHeader, GLSetup);
        ContextID := PurchaseHeader."Payment Discount Context ID";
        PurchaseHeader.Modify(true);
        Commit();

        // [WHEN] The stale invoice buffer is posted.
        asserterror LibraryPurchase.PostPurchaseDocument(StalePurchaseHeader, true, true);

        // [THEN] The mismatch is rejected without changing the saved context, posting number or invoiced quantity.
        Assert.ExpectedError('cannot be changed');

        PurchaseHeader.Get(PurchaseHeader."Document Type", PurchaseHeader."No.");
        PurchaseHeader.TestField("Payment Discount Context ID", ContextID);
        PurchaseHeader.TestField("Posting No.", '');
        PurchaseLine.Get(PurchaseHeader."Document Type", PurchaseHeader."No.", PurchaseLine."Line No.");
        PurchaseLine.TestField("Quantity Invoiced", 0);
    end;

    [Test]
    procedure PurchasePostingDoesNotInitializeLegacyContext()
    var
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        PurchInvHeader: Record "Purch. Inv. Header";
        PostedDocumentNo: Code[20];
    begin
        // [SCENARIO] Posting a legacy purchase invoice does not fabricate a historical context from current setup.
        // [GIVEN] A purchase invoice has no captured context.
        CreatePurchasePostingDocument(PurchaseHeader, PurchaseLine, PurchaseHeader."Document Type"::Invoice, 1);

        // [WHEN] The legacy invoice is posted.
        PostedDocumentNo := LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, true);

        // [THEN] The posted invoice still has no context.
        PurchInvHeader.Get(PostedDocumentNo);
        Assert.IsTrue(IsNullGuid(PurchInvHeader."Payment Discount Context ID"), 'Legacy posting must not invent a historical context from current setup.');
    end;

    [Test]
    procedure PostedPurchaseContextsCannotBeChangedOrBackfilled()
    var
        GLSetup: Record "General Ledger Setup";
        PurchInvHeader: Record "Purch. Inv. Header";
        PurchRcptHeader: Record "Purch. Rcpt. Header";
        PurchCrMemoHeader: Record "Purch. Cr. Memo Hdr.";
        ReturnShipmentHeader: Record "Return Shipment Header";
        LegacyPurchInvHeader: Record "Purch. Inv. Header";
        LegacyPurchRcptHeader: Record "Purch. Rcpt. Header";
        LegacyPurchCrMemoHeader: Record "Purch. Cr. Memo Hdr.";
        LegacyReturnShipmentHeader: Record "Return Shipment Header";
        PaymentDiscountContextMgt: Codeunit "Payment Discount Context Mgt.";
        ContextID: Guid;
        OtherContextID: Guid;
        EmptyContextID: Guid;
    begin
        // [SCENARIO] Posted purchase contexts are immutable and legacy posted documents cannot be backfilled.
        // [GIVEN] Posted invoices, receipts, credit memos and return shipments exist with captured or blank contexts.
        GLSetup.Get();
        ContextID := PaymentDiscountContextMgt.CreateLegacyContext(GLSetup);
        OtherContextID := PaymentDiscountContextMgt.CreateLegacyContext(GLSetup);
        CreatePostedPurchaseHeaders(PurchInvHeader, PurchRcptHeader, PurchCrMemoHeader, ReturnShipmentHeader, ContextID);
        CreatePostedPurchaseHeaders(LegacyPurchInvHeader, LegacyPurchRcptHeader, LegacyPurchCrMemoHeader, LegacyReturnShipmentHeader, EmptyContextID);
        Commit();

        // [WHEN] Context references are replaced, cleared, backfilled or inserted with an unknown identity.
        asserterror PurchInvHeader.Validate("Payment Discount Context ID", OtherContextID);

        // [THEN] All invalid context changes fail, while unrelated print-count changes and deletion remain possible.
        Assert.ExpectedError('cannot be changed');
        PurchInvHeader."Payment Discount Context ID" := OtherContextID;
        asserterror PurchInvHeader.Rename(NewDocumentNo());
        Assert.ExpectedError('cannot be changed');
        PurchRcptHeader."Payment Discount Context ID" := OtherContextID;
        asserterror PurchRcptHeader.Modify(false);
        Assert.ExpectedError('cannot be changed');
        Clear(PurchCrMemoHeader."Payment Discount Context ID");
        asserterror PurchCrMemoHeader.Modify(false);
        Assert.ExpectedError('cannot be changed');
        ReturnShipmentHeader."Payment Discount Context ID" := OtherContextID;
        asserterror ReturnShipmentHeader.Modify(false);
        Assert.ExpectedError('cannot be changed');
        LegacyPurchInvHeader."Payment Discount Context ID" := ContextID;
        asserterror LegacyPurchInvHeader.Modify(false);
        Assert.ExpectedError('cannot be changed');
        LegacyPurchRcptHeader."Payment Discount Context ID" := ContextID;
        asserterror LegacyPurchRcptHeader.Modify(false);
        Assert.ExpectedError('cannot be changed');
        LegacyPurchCrMemoHeader."Payment Discount Context ID" := ContextID;
        asserterror LegacyPurchCrMemoHeader.Modify(false);
        Assert.ExpectedError('cannot be changed');
        LegacyReturnShipmentHeader."Payment Discount Context ID" := ContextID;
        asserterror LegacyReturnShipmentHeader.Modify(false);
        Assert.ExpectedError('cannot be changed');
        LegacyPurchInvHeader."No." := NewDocumentNo();
        LegacyPurchInvHeader."Payment Discount Context ID" := CreateGuid();
        asserterror LegacyPurchInvHeader.Insert(false);
        Assert.ExpectedError('Complete the document context initialization or migration');

        ReturnShipmentHeader.Get(ReturnShipmentHeader."No.");
        ReturnShipmentHeader."No. Printed" := 1;
        ReturnShipmentHeader.Modify(false);
        ReturnShipmentHeader.Delete(false);
    end;

    [Test]
    procedure PostedPurchaseCopyCannotInitializeLegacyTarget()
    var
        GLSetup: Record "General Ledger Setup";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        ToPurchaseHeader: Record "Purchase Header";
        ToPurchaseLine: Record "Purchase Line";
        PaymentDiscountContextMgt: Codeunit "Payment Discount Context Mgt.";
        CopyDocumentMgt: Codeunit "Copy Document Mgt.";
        PostedDocumentNo: Code[20];
    begin
        // [SCENARIO] Copying a posted purchase invoice cannot silently initialize a legacy target.
        // [GIVEN] A context-aware posted invoice and a legacy target invoice with an existing line.
        CreatePurchasePostingDocument(PurchaseHeader, PurchaseLine, PurchaseHeader."Document Type"::Invoice, 1);
        GLSetup.Get();
        PaymentDiscountContextMgt.InitializePurchaseHeader(PurchaseHeader, GLSetup);
        PurchaseHeader.Modify(true);
        PostedDocumentNo := LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, true);
        LibraryPurchase.CreatePurchHeader(ToPurchaseHeader, ToPurchaseHeader."Document Type"::Invoice, PurchaseHeader."Buy-from Vendor No.");
        LibraryPurchase.CreatePurchaseLine(ToPurchaseLine, ToPurchaseHeader, ToPurchaseLine.Type::" ", '', 0);
        ToPurchaseLine.Description := 'Existing target line';
        ToPurchaseLine.Modify(true);
        Commit();

        // [WHEN] The posted invoice is copied with recalculation enabled.
        CopyDocumentMgt.SetProperties(true, true, false, false, true, false, false);
        asserterror CopyDocumentMgt.CopyPurchDoc("Purchase Document Type From"::"Posted Invoice", PostedDocumentNo, ToPurchaseHeader);

        // [THEN] The missing target context is rejected without initializing or clearing the target.
        Assert.ExpectedError('Complete the document context initialization or migration');

        ToPurchaseHeader.Get(ToPurchaseHeader."Document Type", ToPurchaseHeader."No.");
        Assert.IsTrue(IsNullGuid(ToPurchaseHeader."Payment Discount Context ID"), 'Copying must not initialize a legacy target implicitly.');
        ToPurchaseLine.Get(ToPurchaseHeader."Document Type", ToPurchaseHeader."No.", ToPurchaseLine."Line No.");
        ToPurchaseLine.TestField(Description, 'Existing target line');
    end;

    [Test]
    procedure DirectServicePostingPreservesCapturedContext()
    begin
        // [SCENARIO] Direct service invoice and credit memo posting propagate captured contexts without changing amounts.
        // [GIVEN] Each service document has a captured context and a line amount of 100.
        // [WHEN] The invoice and credit memo are posted.
        // [THEN] Posted documents and customer ledger entries retain the source context and document amounts remain 100.
        VerifyServicePostingContext("Service Document Type"::Invoice);
        VerifyServicePostingContext("Service Document Type"::"Credit Memo");
    end;

    [Test]
    procedure PartialServiceOrderPostingRetainsOriginalContext()
    begin
        // [SCENARIO] Successive partial service order postings retain the original captured context.
        // [GIVEN] A two-unit order has a captured context and only one unit is initially selected for posting.
        // [WHEN] Both portions are posted with an intervening initialization attempt using changed setup values.
        // [THEN] Separate shipments and invoices retain the original context and each invoice amount is 100.
        VerifyServicePostingContext("Service Document Type"::Order);
    end;

    [Test]
    procedure SeparateServiceShipmentAndInvoiceRetainContext()
    var
        GLSetup: Record "General Ledger Setup";
        ServiceHeader: Record "Service Header";
        ServiceLine: Record "Service Line";
        ServiceShipmentHeader: Record "Service Shipment Header";
        ServiceInvoiceHeader: Record "Service Invoice Header";
        PaymentDiscountContextMgt: Codeunit "Payment Discount Context Mgt.";
        ContextID: Guid;
        ShipmentNo: Code[20];
    begin
        // [SCENARIO] Separately shipping and invoicing a service order preserves the same captured context.
        // [GIVEN] A two-unit service order has a captured context and one unit is selected for shipment.
        CreateServicePostingDocument(ServiceHeader, ServiceLine, ServiceHeader."Document Type"::Order, 2);
        GLSetup.Get();
        PaymentDiscountContextMgt.InitializeServiceHeader(ServiceHeader, GLSetup);
        ContextID := ServiceHeader."Payment Discount Context ID";
        ServiceHeader.Modify(true);
        ServiceLine.Validate("Qty. to Ship", 1);
        ServiceLine.Modify(true);

        // [WHEN] One unit is shipped and then invoiced in a separate posting.
        LibraryService.PostServiceOrder(ServiceHeader, true, false, false);
        ShipmentNo := ServiceHeader."Last Shipping No.";

        ServiceHeader.Get(ServiceHeader."Document Type", ServiceHeader."No.");
        ServiceHeader.TestField("Payment Discount Context ID", ContextID);
        ServiceLine.Get(ServiceHeader."Document Type", ServiceHeader."No.", ServiceLine."Line No.");
        ServiceLine.Validate("Qty. to Invoice", 1);
        ServiceLine.Modify(true);
        LibraryService.PostServiceOrder(ServiceHeader, false, false, true);

        // [THEN] Shipment, invoice and remaining order retain the original context, and the invoice amount is 100.
        ServiceShipmentHeader.Get(ShipmentNo);
        ServiceShipmentHeader.TestField("Payment Discount Context ID", ContextID);
        ServiceInvoiceHeader.Get(ServiceHeader."Last Posting No.");
        ServiceInvoiceHeader.TestField("Payment Discount Context ID", ContextID);
        ServiceInvoiceHeader.CalcFields(Amount);
        ServiceInvoiceHeader.TestField(Amount, 100);
        ServiceHeader.Get(ServiceHeader."Document Type", ServiceHeader."No.");
        ServiceHeader.TestField("Payment Discount Context ID", ContextID);
    end;

    [Test]
    procedure PartialServiceConsumptionRetainsOriginalContext()
    var
        GLSetup: Record "General Ledger Setup";
        ServiceHeader: Record "Service Header";
        ServiceLine: Record "Service Line";
        ServiceShipmentHeader: Record "Service Shipment Header";
        PaymentDiscountContextMgt: Codeunit "Payment Discount Context Mgt.";
        ContextID: Guid;
    begin
        // [SCENARIO] Partial service consumption preserves the captured context without invoicing consumed quantities.
        // [GIVEN] A two-unit service order has a captured context and one unit is selected for shipment and consumption.
        CreateServicePostingDocument(ServiceHeader, ServiceLine, ServiceHeader."Document Type"::Order, 2);
        GLSetup.Get();
        PaymentDiscountContextMgt.InitializeServiceHeader(ServiceHeader, GLSetup);
        ContextID := ServiceHeader."Payment Discount Context ID";
        ServiceHeader.Modify(true);
        ServiceLine.Validate("Qty. to Ship", 1);
        ServiceLine.Validate("Qty. to Consume", 1);
        ServiceLine.Modify(true);

        // [WHEN] One unit is shipped and consumed without invoicing.
        LibraryService.PostServiceOrder(ServiceHeader, true, true, false);

        // [THEN] Shipment and order retain the context, with one unit consumed and none invoiced.
        ServiceShipmentHeader.Get(ServiceHeader."Last Shipping No.");
        ServiceShipmentHeader.TestField("Payment Discount Context ID", ContextID);
        ServiceHeader.Get(ServiceHeader."Document Type", ServiceHeader."No.");
        ServiceHeader.TestField("Payment Discount Context ID", ContextID);
        ServiceLine.Get(ServiceHeader."Document Type", ServiceHeader."No.", ServiceLine."Line No.");
        ServiceLine.TestField("Quantity Consumed", 1);
        ServiceLine.TestField("Quantity Invoiced", 0);
    end;

    [Test]
    procedure ServicePostingRejectsSetupDriftBeforeChanges()
    var
        GLSetup: Record "General Ledger Setup";
        ServiceHeader: Record "Service Header";
        ServiceLine: Record "Service Line";
        ServiceInvoiceHeader: Record "Service Invoice Header";
        PaymentDiscountContextMgt: Codeunit "Payment Discount Context Mgt.";
        ContextID: Guid;
    begin
        // [SCENARIO] Service posting rejects changed discount setup before allocating document numbers or invoicing lines.
        // [GIVEN] An invoice has a captured context and amount 100, but the persisted VAT tolerance has since changed.
        CreateServicePostingDocument(ServiceHeader, ServiceLine, ServiceHeader."Document Type"::Invoice, 1);
        GLSetup.Get();
        PaymentDiscountContextMgt.InitializeServiceHeader(ServiceHeader, GLSetup);
        ContextID := ServiceHeader."Payment Discount Context ID";
        ServiceHeader.Modify(true);
        Commit();
        ChangeVATTolerance(GLSetup);
        GLSetup.Modify(true);

        // [WHEN] The service invoice is posted with captured settings that differ from live setup.
        asserterror LibraryService.PostServiceOrder(ServiceHeader, true, false, true);

        // [THEN] Posting reports setup drift and leaves the source context, numbers, quantity and amount unchanged.
        Assert.ExpectedError('current payment discount setup differs');

        ServiceHeader.Get(ServiceHeader."Document Type", ServiceHeader."No.");
        ServiceHeader.TestField("Payment Discount Context ID", ContextID);
        ServiceHeader.TestField("Posting No.", '');
        ServiceHeader.TestField("Shipping No.", '');
        ServiceLine.Get(ServiceHeader."Document Type", ServiceHeader."No.", ServiceLine."Line No.");
        ServiceLine.TestField("Quantity Invoiced", 0);
        ServiceLine.TestField(Amount, 100);
        ServiceInvoiceHeader.SetRange("Pre-Assigned No.", ServiceHeader."No.");
        Assert.IsTrue(ServiceInvoiceHeader.IsEmpty(), 'Rejected posting must not create a posted invoice.');
    end;

    [Test]
    procedure ServicePostingRequiresExactTransferredContext()
    var
        GLSetup: Record "General Ledger Setup";
        ServiceHeader: Record "Service Header";
        PaymentDiscountContextMgt: Codeunit "Payment Discount Context Mgt.";
        OtherContextID: Guid;
        EmptyContextID: Guid;
    begin
        // [SCENARIO] Service posting must receive the exact persisted context identity, not merely equivalent settings.
        // [GIVEN] A saved service invoice has a captured context and another context has equivalent settings.
        LibraryService.CreateServiceHeader(ServiceHeader, ServiceHeader."Document Type"::Invoice, '');
        GLSetup.Get();
        PaymentDiscountContextMgt.InitializeServiceHeader(ServiceHeader, GLSetup);
        ServiceHeader.Modify(true);
        OtherContextID := PaymentDiscountContextMgt.CreateLegacyContext(GLSetup);
        Commit();

        // [WHEN] The posting check receives an equivalent replacement identity or an empty identity.
        asserterror PaymentDiscountContextMgt.CheckServicePostingContext(ServiceHeader, OtherContextID);

        // [THEN] Both mismatches are rejected as attempts to change the captured context.
        Assert.ExpectedError('cannot be changed');
        asserterror PaymentDiscountContextMgt.CheckServicePostingContext(ServiceHeader, EmptyContextID);
        Assert.ExpectedError('cannot be changed');
    end;

    [Test]
    procedure ServicePostingRejectsStaleContextBeforeChanges()
    var
        GLSetup: Record "General Ledger Setup";
        ServiceHeader: Record "Service Header";
        StaleServiceHeader: Record "Service Header";
        ServiceLine: Record "Service Line";
        TempServiceLine: Record "Service Line" temporary;
        PaymentDiscountContextMgt: Codeunit "Payment Discount Context Mgt.";
        ServicePost: Codeunit "Service-Post";
        ContextID: Guid;
        Ship: Boolean;
        Consume: Boolean;
        Invoice: Boolean;
    begin
        // [SCENARIO] Service posting with explicit lines rejects a stale header context before modifying the document.
        // [GIVEN] A stale invoice buffer has no context, while its persisted header has since captured one.
        CreateServicePostingDocument(ServiceHeader, ServiceLine, ServiceHeader."Document Type"::Invoice, 1);
        StaleServiceHeader := ServiceHeader;
        GLSetup.Get();
        PaymentDiscountContextMgt.InitializeServiceHeader(ServiceHeader, GLSetup);
        ContextID := ServiceHeader."Payment Discount Context ID";
        ServiceHeader.Modify(true);
        Commit();
        Ship := true;
        Invoice := true;

        // [WHEN] The stale header is posted through the explicit-lines entry point.
        asserterror ServicePost.PostWithLines(StaleServiceHeader, TempServiceLine, Ship, Consume, Invoice);

        // [THEN] The mismatch is rejected without changing the saved context, posting number or invoiced quantity.
        Assert.ExpectedError('cannot be changed');

        ServiceHeader.Get(ServiceHeader."Document Type", ServiceHeader."No.");
        ServiceHeader.TestField("Payment Discount Context ID", ContextID);
        ServiceHeader.TestField("Posting No.", '');
        ServiceLine.Get(ServiceHeader."Document Type", ServiceHeader."No.", ServiceLine."Line No.");
        ServiceLine.TestField("Quantity Invoiced", 0);
    end;

    [Test]
    procedure ServicePostingChecksTemporarySourceAgainstPersistence()
    var
        GLSetup: Record "General Ledger Setup";
        ServiceHeader: Record "Service Header";
        TempServiceHeader: Record "Service Header" temporary;
        PaymentDiscountContextMgt: Codeunit "Payment Discount Context Mgt.";
        OtherContextID: Guid;
    begin
        // [SCENARIO] A temporary service header cannot hide a mismatch with the persisted document context.
        // [GIVEN] A temporary buffer matches a saved invoice, and another context has equivalent settings.
        LibraryService.CreateServiceHeader(ServiceHeader, ServiceHeader."Document Type"::Invoice, '');
        GLSetup.Get();
        PaymentDiscountContextMgt.InitializeServiceHeader(ServiceHeader, GLSetup);
        ServiceHeader.Modify(true);
        OtherContextID := PaymentDiscountContextMgt.CreateLegacyContext(GLSetup);
        TempServiceHeader := ServiceHeader;
        PaymentDiscountContextMgt.CheckServicePostingContext(TempServiceHeader, ServiceHeader."Payment Discount Context ID");
        Commit();

        // [WHEN] Both the temporary buffer and transferred identity are changed to the other context.
        TempServiceHeader."Payment Discount Context ID" := OtherContextID;
        asserterror PaymentDiscountContextMgt.CheckServicePostingContext(TempServiceHeader, OtherContextID);

        // [THEN] The check rejects the mismatch against persistence despite the temporary values agreeing.
        Assert.ExpectedError('cannot be changed');
    end;

    [Test]
    procedure ServicePostingDoesNotInitializeLegacyContext()
    var
        ServiceHeader: Record "Service Header";
        ServiceLine: Record "Service Line";
        ServiceInvoiceHeader: Record "Service Invoice Header";
    begin
        // [SCENARIO] Posting a legacy service invoice does not fabricate a historical context from current setup.
        // [GIVEN] A service invoice has no captured context.
        CreateServicePostingDocument(ServiceHeader, ServiceLine, ServiceHeader."Document Type"::Invoice, 1);

        // [WHEN] The legacy invoice is posted.
        LibraryService.PostServiceOrder(ServiceHeader, true, false, true);

        // [THEN] The posted service invoice still has no context.
        ServiceInvoiceHeader.SetRange("Pre-Assigned No.", ServiceHeader."No.");
        ServiceInvoiceHeader.FindFirst();
        Assert.IsTrue(IsNullGuid(ServiceInvoiceHeader."Payment Discount Context ID"), 'Legacy posting must not invent a historical context from current setup.');
    end;

    [Test]
    procedure PostedServiceContextsCannotBeChangedOrBackfilled()
    var
        GLSetup: Record "General Ledger Setup";
        ServiceInvoiceHeader: Record "Service Invoice Header";
        ServiceShipmentHeader: Record "Service Shipment Header";
        ServiceCrMemoHeader: Record "Service Cr.Memo Header";
        LegacyServiceInvoiceHeader: Record "Service Invoice Header";
        LegacyServiceShipmentHeader: Record "Service Shipment Header";
        LegacyServiceCrMemoHeader: Record "Service Cr.Memo Header";
        PaymentDiscountContextMgt: Codeunit "Payment Discount Context Mgt.";
        ContextID: Guid;
        OtherContextID: Guid;
        EmptyContextID: Guid;
    begin
        // [SCENARIO] Posted service contexts are immutable and legacy posted documents cannot be backfilled.
        // [GIVEN] Posted service invoices, shipments and credit memos exist with captured or blank contexts.
        GLSetup.Get();
        ContextID := PaymentDiscountContextMgt.CreateLegacyContext(GLSetup);
        OtherContextID := PaymentDiscountContextMgt.CreateLegacyContext(GLSetup);
        CreatePostedServiceHeaders(ServiceInvoiceHeader, ServiceShipmentHeader, ServiceCrMemoHeader, ContextID);
        CreatePostedServiceHeaders(LegacyServiceInvoiceHeader, LegacyServiceShipmentHeader, LegacyServiceCrMemoHeader, EmptyContextID);
        Commit();

        // [WHEN] Context references are replaced, cleared, backfilled or inserted with an unknown identity.
        asserterror ServiceInvoiceHeader.Validate("Payment Discount Context ID", OtherContextID);

        // [THEN] All invalid context changes fail, while unrelated print-count changes and deletion remain possible.
        Assert.ExpectedError('cannot be changed');
        ServiceInvoiceHeader."Payment Discount Context ID" := OtherContextID;
        asserterror ServiceInvoiceHeader.Rename(NewDocumentNo());
        Assert.ExpectedError('cannot be changed');
        ServiceShipmentHeader."Payment Discount Context ID" := OtherContextID;
        asserterror ServiceShipmentHeader.Modify(false);
        Assert.ExpectedError('cannot be changed');
        Clear(ServiceCrMemoHeader."Payment Discount Context ID");
        asserterror ServiceCrMemoHeader.Modify(false);
        Assert.ExpectedError('cannot be changed');
        LegacyServiceInvoiceHeader."Payment Discount Context ID" := ContextID;
        asserterror LegacyServiceInvoiceHeader.Modify(false);
        Assert.ExpectedError('cannot be changed');
        LegacyServiceShipmentHeader."Payment Discount Context ID" := ContextID;
        asserterror LegacyServiceShipmentHeader.Modify(false);
        Assert.ExpectedError('cannot be changed');
        LegacyServiceCrMemoHeader."Payment Discount Context ID" := ContextID;
        asserterror LegacyServiceCrMemoHeader.Modify(false);
        Assert.ExpectedError('cannot be changed');
        LegacyServiceInvoiceHeader."No." := NewDocumentNo();
        LegacyServiceInvoiceHeader."Payment Discount Context ID" := CreateGuid();
        asserterror LegacyServiceInvoiceHeader.Insert(false);
        Assert.ExpectedError('Complete the document context initialization or migration');

        ServiceCrMemoHeader.Get(ServiceCrMemoHeader."No.");
        ServiceCrMemoHeader."No. Printed" := 1;
        ServiceCrMemoHeader.Modify(false);
        ServiceCrMemoHeader.Delete(false);
    end;

    local procedure CreateSalesArchive(var SalesHeaderArchive: Record "Sales Header Archive"; ContextID: Guid)
    var
        SalesHeader: Record "Sales Header";
        ArchiveManagement: Codeunit ArchiveManagement;
    begin
        LibrarySales.CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::Order, '');
        SalesHeader."Payment Discount Context ID" := ContextID;
        SalesHeader.Modify(true);
        ArchiveManagement.StoreSalesDocument(SalesHeader, false);
        SalesHeaderArchive.SetRange("Document Type", SalesHeader."Document Type");
        SalesHeaderArchive.SetRange("No.", SalesHeader."No.");
        SalesHeaderArchive.SetRange("Doc. No. Occurrence", SalesHeader."Doc. No. Occurrence");
        SalesHeaderArchive.FindLast();
        SalesHeaderArchive.TestField("Payment Discount Context ID", ContextID);
    end;

    local procedure CreatePurchaseArchive(var PurchaseHeaderArchive: Record "Purchase Header Archive"; ContextID: Guid)
    var
        PurchaseHeader: Record "Purchase Header";
        ArchiveManagement: Codeunit ArchiveManagement;
    begin
        LibraryPurchase.CreatePurchHeader(PurchaseHeader, PurchaseHeader."Document Type"::Order, '');
        PurchaseHeader."Payment Discount Context ID" := ContextID;
        PurchaseHeader.Modify(true);
        ArchiveManagement.StorePurchDocument(PurchaseHeader, false);
        PurchaseHeaderArchive.SetRange("Document Type", PurchaseHeader."Document Type");
        PurchaseHeaderArchive.SetRange("No.", PurchaseHeader."No.");
        PurchaseHeaderArchive.SetRange("Doc. No. Occurrence", PurchaseHeader."Doc. No. Occurrence");
        PurchaseHeaderArchive.FindLast();
        PurchaseHeaderArchive.TestField("Payment Discount Context ID", ContextID);
    end;

    local procedure CreateServiceArchive(var ServiceHeaderArchive: Record "Service Header Archive"; ContextID: Guid)
    var
        ServiceHeader: Record "Service Header";
        ServiceDocumentArchiveMgmt: Codeunit "Service Document Archive Mgmt.";
    begin
        LibraryService.CreateServiceHeader(ServiceHeader, ServiceHeader."Document Type"::Order, '');
        ServiceHeader."Payment Discount Context ID" := ContextID;
        ServiceHeader.Modify(true);
        ServiceDocumentArchiveMgmt.ArchServiceDocumentNoConfirm(ServiceHeader);
        ServiceHeaderArchive.SetRange("Document Type", ServiceHeader."Document Type");
        ServiceHeaderArchive.SetRange("No.", ServiceHeader."No.");
        ServiceHeaderArchive.SetRange("Doc. No. Occurrence", ServiceHeader."Doc. No. Occurrence");
        ServiceHeaderArchive.FindLast();
        ServiceHeaderArchive.TestField("Payment Discount Context ID", ContextID);
    end;

    local procedure CreatePostedServiceHeaders(var ServiceInvoiceHeader: Record "Service Invoice Header"; var ServiceShipmentHeader: Record "Service Shipment Header"; var ServiceCrMemoHeader: Record "Service Cr.Memo Header"; ContextID: Guid)
    var
        ServiceHeader: Record "Service Header";
        ServiceLine: Record "Service Line";
    begin
        CreateServicePostingDocument(ServiceHeader, ServiceLine, ServiceHeader."Document Type"::Order, 1);
        ServiceHeader."Payment Discount Context ID" := ContextID;
        ServiceHeader.Modify(true);
        LibraryService.PostServiceOrder(ServiceHeader, true, false, true);
        ServiceInvoiceHeader.Get(ServiceHeader."Last Posting No.");
        ServiceShipmentHeader.Get(ServiceHeader."Last Shipping No.");
        ServiceInvoiceHeader.TestField("Payment Discount Context ID", ContextID);
        ServiceShipmentHeader.TestField("Payment Discount Context ID", ContextID);

        Clear(ServiceHeader);
        Clear(ServiceLine);
        CreateServicePostingDocument(ServiceHeader, ServiceLine, ServiceHeader."Document Type"::"Credit Memo", 1);
        ServiceHeader."Payment Discount Context ID" := ContextID;
        ServiceHeader.Modify(true);
        LibraryService.PostServiceOrder(ServiceHeader, true, false, true);
        ServiceCrMemoHeader.SetRange("Pre-Assigned No.", ServiceHeader."No.");
        ServiceCrMemoHeader.FindFirst();
        ServiceCrMemoHeader.TestField("Payment Discount Context ID", ContextID);
    end;

    local procedure CreateServicePostingDocument(var ServiceHeader: Record "Service Header"; var ServiceLine: Record "Service Line"; DocumentType: Enum "Service Document Type"; Quantity: Decimal)
    var
        ServiceItemLine: Record "Service Item Line";
    begin
        LibraryService.CreateServiceHeader(ServiceHeader, DocumentType, LibrarySales.CreateCustomerNo());
        ServiceHeader.Validate("Prices Including VAT", false);
        ServiceHeader.Validate("Payment Discount %", 0);
        ServiceHeader.Validate("External Document No.", NewDocumentNo());
        ServiceHeader.Modify(true);
        if DocumentType = DocumentType::Order then
            LibraryService.CreateServiceItemLine(ServiceItemLine, ServiceHeader, '');
        LibraryService.CreateServiceLineWithQuantity(
            ServiceLine, ServiceHeader, ServiceLine.Type::"G/L Account", LibraryERM.CreateGLAccountWithSalesSetup(), Quantity);
        if DocumentType = DocumentType::Order then
            ServiceLine.Validate("Service Item Line No.", ServiceItemLine."Line No.");
        ServiceLine.Validate("Unit Price", 100);
        ServiceLine.Modify(true);
    end;

    local procedure VerifyServicePostingContext(DocumentType: Enum "Service Document Type")
    var
        GLSetup: Record "General Ledger Setup";
        ServiceHeader: Record "Service Header";
        ServiceLine: Record "Service Line";
        PaymentDiscountContextMgt: Codeunit "Payment Discount Context Mgt.";
        ContextID: Guid;
        PostedDocumentNo: Code[20];
        SecondPostedDocumentNo: Code[20];
        Quantity: Decimal;
    begin
        // [GIVEN] A service document has a captured context, with two units for the partial-order posting flow.
        Quantity := 1;
        if DocumentType = DocumentType::Order then
            Quantity := 2;
        CreateServicePostingDocument(ServiceHeader, ServiceLine, DocumentType, Quantity);
        GLSetup.Get();
        PaymentDiscountContextMgt.InitializeServiceHeader(ServiceHeader, GLSetup);
        ContextID := ServiceHeader."Payment Discount Context ID";
        ServiceHeader.Modify(true);
        if DocumentType = DocumentType::Order then begin
            ServiceLine.Validate("Qty. to Ship", 1);
            ServiceLine.Validate("Qty. to Invoice", 1);
            ServiceLine.Modify(true);
        end;

        // [WHEN] The selected quantity is shipped and invoiced.
        LibraryService.PostServiceOrder(ServiceHeader, true, false, true);

        // [THEN] Posted documents and ledger entries retain the context and amount for the posted unit.
        PostedDocumentNo := VerifyPostedServiceContext(ServiceHeader, ContextID);
        if DocumentType <> DocumentType::Order then
            exit;

        ServiceHeader.Get(DocumentType, ServiceHeader."No.");
        ServiceHeader.TestField("Payment Discount Context ID", ContextID);
        ServiceLine.Get(DocumentType, ServiceHeader."No.", ServiceLine."Line No.");
        ServiceLine.TestField("Quantity Invoiced", 1);
        ServiceLine.Validate("Qty. to Ship", 1);
        ServiceLine.Validate("Qty. to Invoice", 1);
        ServiceLine.Modify(true);
        ChangeVATTolerance(GLSetup);
        PaymentDiscountContextMgt.InitializeServiceHeader(ServiceHeader, GLSetup);
        ServiceHeader.TestField("Payment Discount Context ID", ContextID);

        // [WHEN] The remaining unit is posted after changed setup values are supplied to initialization.
        LibraryService.PostServiceOrder(ServiceHeader, true, false, true);

        // [THEN] A separate invoice retains the original snapshot and the same per-unit amount.
        SecondPostedDocumentNo := VerifyPostedServiceContext(ServiceHeader, ContextID);
        Assert.AreNotEqual(PostedDocumentNo, SecondPostedDocumentNo, 'Partial posting must create separate posted documents using the same snapshot.');
    end;

    local procedure VerifyPostedServiceContext(ServiceHeader: Record "Service Header"; ContextID: Guid): Code[20]
    var
        ServiceInvoiceHeader: Record "Service Invoice Header";
        ServiceCrMemoHeader: Record "Service Cr.Memo Header";
        ServiceShipmentHeader: Record "Service Shipment Header";
    begin
        if ServiceHeader."Document Type" = ServiceHeader."Document Type"::"Credit Memo" then begin
            ServiceCrMemoHeader.SetRange("Pre-Assigned No.", ServiceHeader."No.");
            ServiceCrMemoHeader.FindFirst();
            ServiceCrMemoHeader.TestField("Payment Discount Context ID", ContextID);
            ServiceCrMemoHeader.CalcFields(Amount);
            ServiceCrMemoHeader.TestField(Amount, 100);
            VerifyCustomerLedgerContext(ServiceCrMemoHeader."No.", ContextID);
            exit(ServiceCrMemoHeader."No.");
        end;
        if ServiceHeader."Document Type" = ServiceHeader."Document Type"::Order then
            ServiceInvoiceHeader.Get(ServiceHeader."Last Posting No.")
        else begin
            ServiceInvoiceHeader.SetRange("Pre-Assigned No.", ServiceHeader."No.");
            ServiceInvoiceHeader.FindFirst();
        end;
        ServiceInvoiceHeader.TestField("Payment Discount Context ID", ContextID);
        ServiceInvoiceHeader.CalcFields(Amount);
        ServiceInvoiceHeader.TestField(Amount, 100);
        if ServiceHeader."Document Type" = ServiceHeader."Document Type"::Order then begin
            ServiceShipmentHeader.Get(ServiceHeader."Last Shipping No.");
            ServiceShipmentHeader.TestField("Payment Discount Context ID", ContextID);
        end;
        VerifyCustomerLedgerContext(ServiceInvoiceHeader."No.", ContextID);
        exit(ServiceInvoiceHeader."No.");
    end;

    local procedure CreatePostedPurchaseHeaders(var PurchInvHeader: Record "Purch. Inv. Header"; var PurchRcptHeader: Record "Purch. Rcpt. Header"; var PurchCrMemoHeader: Record "Purch. Cr. Memo Hdr."; var ReturnShipmentHeader: Record "Return Shipment Header"; ContextID: Guid)
    var
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
    begin
        CreatePurchasePostingDocument(PurchaseHeader, PurchaseLine, PurchaseHeader."Document Type"::Order, 1);
        PurchaseHeader."Payment Discount Context ID" := ContextID;
        PurchaseHeader.Modify(true);
        PurchInvHeader.Get(LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, true));
        PurchRcptHeader.SetRange("Order No.", PurchaseHeader."No.");
        PurchRcptHeader.FindLast();
        PurchInvHeader.TestField("Payment Discount Context ID", ContextID);
        PurchRcptHeader.TestField("Payment Discount Context ID", ContextID);

        CreatePurchasePostingDocument(PurchaseHeader, PurchaseLine, PurchaseHeader."Document Type"::"Return Order", 1);
        PurchaseHeader."Payment Discount Context ID" := ContextID;
        PurchaseHeader.Modify(true);
        PurchCrMemoHeader.Get(LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, true));
        ReturnShipmentHeader.SetRange("Return Order No.", PurchaseHeader."No.");
        ReturnShipmentHeader.FindLast();
        PurchCrMemoHeader.TestField("Payment Discount Context ID", ContextID);
        ReturnShipmentHeader.TestField("Payment Discount Context ID", ContextID);
    end;

    local procedure CreatePurchasePostingDocument(var PurchaseHeader: Record "Purchase Header"; var PurchaseLine: Record "Purchase Line"; DocumentType: Enum "Purchase Document Type"; Quantity: Decimal)
    begin
        LibraryPurchase.CreatePurchHeader(PurchaseHeader, DocumentType, LibraryPurchase.CreateVendorNo());
        PurchaseHeader.Validate("Prices Including VAT", false);
        PurchaseHeader.Validate("Payment Discount %", 0);
        PurchaseHeader.Modify(true);
        LibraryPurchase.CreatePurchaseLine(PurchaseLine, PurchaseHeader, PurchaseLine.Type::"G/L Account", LibraryERM.CreateGLAccountWithPurchSetup(), Quantity);
        PurchaseLine.Validate("Direct Unit Cost", 100);
        PurchaseLine.Modify(true);
    end;

    local procedure VerifyPurchasePostingContext(DocumentType: Enum "Purchase Document Type")
    var
        GLSetup: Record "General Ledger Setup";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        PaymentDiscountContextMgt: Codeunit "Payment Discount Context Mgt.";
        ContextID: Guid;
        PostedDocumentNo: Code[20];
        SecondPostedDocumentNo: Code[20];
        Quantity: Decimal;
        PartialPosting: Boolean;
    begin
        // [GIVEN] A purchase document has a captured context, with two units for partial order or return posting.
        PartialPosting := DocumentType in [DocumentType::Order, DocumentType::"Return Order"];
        Quantity := 1;
        if PartialPosting then
            Quantity := 2;
        CreatePurchasePostingDocument(PurchaseHeader, PurchaseLine, DocumentType, Quantity);
        GLSetup.Get();
        PaymentDiscountContextMgt.InitializePurchaseHeader(PurchaseHeader, GLSetup);
        ContextID := PurchaseHeader."Payment Discount Context ID";
        PurchaseHeader.Modify(true);
        if PartialPosting then begin
            if DocumentType = DocumentType::Order then
                PurchaseLine.Validate("Qty. to Receive", 1)
            else
                PurchaseLine.Validate("Return Qty. to Ship", 1);
            PurchaseLine.Validate("Qty. to Invoice", 1);
            PurchaseLine.Modify(true);
        end;

        // [WHEN] The selected quantity is received or returned and invoiced.
        PostedDocumentNo := LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, true);

        // [THEN] Posted documents and vendor ledger entries retain the context and amount for the posted unit.
        VerifyPostedPurchaseContext(PurchaseHeader, PostedDocumentNo, ContextID);
        if not PartialPosting then
            exit;

        PurchaseHeader.Get(DocumentType, PurchaseHeader."No.");
        PurchaseHeader.TestField("Payment Discount Context ID", ContextID);
        PurchaseLine.Get(DocumentType, PurchaseHeader."No.", PurchaseLine."Line No.");
        PurchaseLine.TestField("Quantity Invoiced", 1);
        if DocumentType = DocumentType::Order then
            PurchaseLine.Validate("Qty. to Receive", 1)
        else
            PurchaseLine.Validate("Return Qty. to Ship", 1);
        PurchaseLine.Validate("Qty. to Invoice", 1);
        PurchaseLine.Modify(true);
        ChangeVATTolerance(GLSetup);
        PaymentDiscountContextMgt.InitializePurchaseHeader(PurchaseHeader, GLSetup);
        PurchaseHeader.TestField("Payment Discount Context ID", ContextID);
        if DocumentType = DocumentType::Order then
            PurchaseHeader.Validate("Vendor Invoice No.", NewDocumentNo())
        else
            PurchaseHeader.Validate("Vendor Cr. Memo No.", NewDocumentNo());
        PurchaseHeader.Modify(true);

        // [WHEN] The remaining unit is posted after changed setup values are supplied to initialization.
        SecondPostedDocumentNo := LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, true);

        // [THEN] Separate posted documents retain the original snapshot and the same per-unit amount.
        Assert.AreNotEqual(PostedDocumentNo, SecondPostedDocumentNo, 'Partial posting must create separate posted documents using the same snapshot.');
        VerifyPostedPurchaseContext(PurchaseHeader, SecondPostedDocumentNo, ContextID);
    end;

    local procedure VerifyPostedPurchaseContext(PurchaseHeader: Record "Purchase Header"; PostedDocumentNo: Code[20]; ContextID: Guid)
    var
        PurchInvHeader: Record "Purch. Inv. Header";
        PurchCrMemoHeader: Record "Purch. Cr. Memo Hdr.";
        PurchRcptHeader: Record "Purch. Rcpt. Header";
        ReturnShipmentHeader: Record "Return Shipment Header";
        VendorLedgerEntry: Record "Vendor Ledger Entry";
    begin
        case PurchaseHeader."Document Type" of
            PurchaseHeader."Document Type"::Invoice, PurchaseHeader."Document Type"::Order:
                begin
                    PurchInvHeader.Get(PostedDocumentNo);
                    PurchInvHeader.TestField("Payment Discount Context ID", ContextID);
                    PurchInvHeader.CalcFields(Amount);
                    PurchInvHeader.TestField(Amount, 100);
                end;
            PurchaseHeader."Document Type"::"Credit Memo", PurchaseHeader."Document Type"::"Return Order":
                begin
                    PurchCrMemoHeader.Get(PostedDocumentNo);
                    PurchCrMemoHeader.TestField("Payment Discount Context ID", ContextID);
                    PurchCrMemoHeader.CalcFields(Amount);
                    PurchCrMemoHeader.TestField(Amount, 100);
                end;
        end;
        if PurchaseHeader."Document Type" = PurchaseHeader."Document Type"::Order then begin
            PurchRcptHeader.SetRange("Order No.", PurchaseHeader."No.");
            PurchRcptHeader.FindLast();
            PurchRcptHeader.TestField("Payment Discount Context ID", ContextID);
        end;
        if PurchaseHeader."Document Type" = PurchaseHeader."Document Type"::"Return Order" then begin
            ReturnShipmentHeader.SetRange("Return Order No.", PurchaseHeader."No.");
            ReturnShipmentHeader.FindLast();
            ReturnShipmentHeader.TestField("Payment Discount Context ID", ContextID);
        end;
        VendorLedgerEntry.SetRange("Document No.", PostedDocumentNo);
        VendorLedgerEntry.FindFirst();
        VendorLedgerEntry.TestField("Payment Discount Context ID", ContextID);
    end;

    local procedure CreatePostedSalesHeaders(var SalesInvoiceHeader: Record "Sales Invoice Header"; var SalesShipmentHeader: Record "Sales Shipment Header"; var SalesCrMemoHeader: Record "Sales Cr.Memo Header"; var ReturnReceiptHeader: Record "Return Receipt Header"; ContextID: Guid)
    var
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
    begin
        CreateSalesPostingDocument(SalesHeader, SalesLine, SalesHeader."Document Type"::Order, 1);
        SalesHeader."Payment Discount Context ID" := ContextID;
        SalesHeader.Modify(true);
        SalesInvoiceHeader.Get(LibrarySales.PostSalesDocument(SalesHeader, true, true));
        SalesShipmentHeader.SetRange("Order No.", SalesHeader."No.");
        SalesShipmentHeader.FindLast();
        SalesInvoiceHeader.TestField("Payment Discount Context ID", ContextID);
        SalesShipmentHeader.TestField("Payment Discount Context ID", ContextID);

        CreateSalesPostingDocument(SalesHeader, SalesLine, SalesHeader."Document Type"::"Return Order", 1);
        SalesHeader."Payment Discount Context ID" := ContextID;
        SalesHeader.Modify(true);
        SalesCrMemoHeader.Get(LibrarySales.PostSalesDocument(SalesHeader, true, true));
        ReturnReceiptHeader.SetRange("Return Order No.", SalesHeader."No.");
        ReturnReceiptHeader.FindLast();
        SalesCrMemoHeader.TestField("Payment Discount Context ID", ContextID);
        ReturnReceiptHeader.TestField("Payment Discount Context ID", ContextID);
    end;

    local procedure CreateSalesPostingDocument(var SalesHeader: Record "Sales Header"; var SalesLine: Record "Sales Line"; DocumentType: Enum "Sales Document Type"; Quantity: Decimal)
    begin
        LibrarySales.CreateSalesHeader(SalesHeader, DocumentType, LibrarySales.CreateCustomerNo());
        SalesHeader.Validate("Prices Including VAT", false);
        SalesHeader.Validate("Payment Discount %", 0);
        SalesHeader.Validate("External Document No.", NewDocumentNo());
        SalesHeader.Modify(true);
        LibrarySales.CreateSalesLine(SalesLine, SalesHeader, SalesLine.Type::"G/L Account", LibraryERM.CreateGLAccountWithSalesSetup(), Quantity);
        SalesLine.Validate("Unit Price", 100);
        SalesLine.Modify(true);
    end;

    local procedure VerifySalesPostingContext(DocumentType: Enum "Sales Document Type")
    var
        GLSetup: Record "General Ledger Setup";
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        PaymentDiscountContextMgt: Codeunit "Payment Discount Context Mgt.";
        ContextID: Guid;
        PostedDocumentNo: Code[20];
        SecondPostedDocumentNo: Code[20];
        Quantity: Decimal;
        PartialPosting: Boolean;
    begin
        // [GIVEN] A sales document has a captured context, with two units for partial order or return posting.
        PartialPosting := DocumentType in [DocumentType::Order, DocumentType::"Return Order"];
        Quantity := 1;
        if PartialPosting then
            Quantity := 2;
        CreateSalesPostingDocument(SalesHeader, SalesLine, DocumentType, Quantity);
        GLSetup.Get();
        PaymentDiscountContextMgt.InitializeSalesHeader(SalesHeader, GLSetup);
        ContextID := SalesHeader."Payment Discount Context ID";
        SalesHeader.Modify(true);
        if PartialPosting then begin
            if DocumentType = DocumentType::Order then
                SalesLine.Validate("Qty. to Ship", 1)
            else
                SalesLine.Validate("Return Qty. to Receive", 1);
            SalesLine.Validate("Qty. to Invoice", 1);
            SalesLine.Modify(true);
        end;

        // [WHEN] The selected quantity is shipped or received as a return and invoiced.
        PostedDocumentNo := LibrarySales.PostSalesDocument(SalesHeader, true, true);

        // [THEN] Posted documents and customer ledger entries retain the context and amount for the posted unit.
        VerifyPostedSalesContext(SalesHeader, PostedDocumentNo, ContextID);
        if not PartialPosting then
            exit;

        SalesHeader.Get(DocumentType, SalesHeader."No.");
        SalesHeader.TestField("Payment Discount Context ID", ContextID);
        SalesLine.Get(DocumentType, SalesHeader."No.", SalesLine."Line No.");
        SalesLine.TestField("Quantity Invoiced", 1);
        ChangeVATTolerance(GLSetup);
        PaymentDiscountContextMgt.InitializeSalesHeader(SalesHeader, GLSetup);
        SalesHeader.TestField("Payment Discount Context ID", ContextID);

        // [WHEN] The remaining unit is posted after changed setup values are supplied to initialization.
        SecondPostedDocumentNo := LibrarySales.PostSalesDocument(SalesHeader, true, true);

        // [THEN] Separate posted documents retain the original snapshot and the same per-unit amount.
        Assert.AreNotEqual(PostedDocumentNo, SecondPostedDocumentNo, 'Partial posting must create separate posted documents using the same snapshot.');
        VerifyPostedSalesContext(SalesHeader, SecondPostedDocumentNo, ContextID);
    end;

    local procedure VerifyPostedSalesContext(SalesHeader: Record "Sales Header"; PostedDocumentNo: Code[20]; ContextID: Guid)
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        SalesShipmentHeader: Record "Sales Shipment Header";
        ReturnReceiptHeader: Record "Return Receipt Header";
    begin
        case SalesHeader."Document Type" of
            SalesHeader."Document Type"::Invoice, SalesHeader."Document Type"::Order:
                begin
                    SalesInvoiceHeader.Get(PostedDocumentNo);
                    SalesInvoiceHeader.TestField("Payment Discount Context ID", ContextID);
                    SalesInvoiceHeader.CalcFields(Amount);
                    SalesInvoiceHeader.TestField(Amount, 100);
                end;
            SalesHeader."Document Type"::"Credit Memo", SalesHeader."Document Type"::"Return Order":
                begin
                    SalesCrMemoHeader.Get(PostedDocumentNo);
                    SalesCrMemoHeader.TestField("Payment Discount Context ID", ContextID);
                    SalesCrMemoHeader.CalcFields(Amount);
                    SalesCrMemoHeader.TestField(Amount, 100);
                end;
        end;
        if SalesHeader."Document Type" = SalesHeader."Document Type"::Order then begin
            SalesShipmentHeader.SetRange("Order No.", SalesHeader."No.");
            SalesShipmentHeader.FindLast();
            SalesShipmentHeader.TestField("Payment Discount Context ID", ContextID);
        end;
        if SalesHeader."Document Type" = SalesHeader."Document Type"::"Return Order" then begin
            ReturnReceiptHeader.SetRange("Return Order No.", SalesHeader."No.");
            ReturnReceiptHeader.FindLast();
            ReturnReceiptHeader.TestField("Payment Discount Context ID", ContextID);
        end;
        VerifyCustomerLedgerContext(PostedDocumentNo, ContextID);
    end;

    local procedure VerifyCustomerLedgerContext(PostedDocumentNo: Code[20]; ContextID: Guid)
    var
        CustLedgerEntry: Record "Cust. Ledger Entry";
    begin
        CustLedgerEntry.SetRange("Document No.", PostedDocumentNo);
        CustLedgerEntry.FindFirst();
        CustLedgerEntry.TestField("Payment Discount Context ID", ContextID);
    end;

    [ConfirmHandler]
    procedure ConfirmRestoreHandler(Question: Text[1024]; var Reply: Boolean)
    begin
        Reply := true;
    end;

    [MessageHandler]
    procedure RestoreMessageHandler(Message: Text[1024])
    begin
    end;

    [Test]
    procedure PostedSalesCopyRetainsEquivalentAndRecalculatedTargetContexts()
    begin
        VerifyPostedSalesCopyContext(false, false, false);
        VerifyPostedSalesCopyContext(false, true, false);
    end;

    [Test]
    procedure SalesQuoteAndBlanketConversionRetainCapturedContext()
    begin
        VerifySalesConversionContext(false, false);
        VerifySalesConversionContext(true, false);
    end;

    [Test]
    procedure SalesQuoteAndBlanketConversionRejectSetupDrift()
    begin
        VerifySalesConversionContext(false, true);
        VerifySalesConversionContext(true, true);
    end;

    [Test]
    procedure PurchaseQuoteAndBlanketConversionRetainCapturedContext()
    begin
        VerifyPurchaseConversionContext(false, false);
        VerifyPurchaseConversionContext(true, false);
    end;

    [Test]
    procedure PurchaseQuoteAndBlanketConversionRejectSetupDrift()
    begin
        VerifyPurchaseConversionContext(false, true);
        VerifyPurchaseConversionContext(true, true);
    end;

    [Test]
    procedure ServiceQuoteConversionRetainsCapturedContext()
    begin
        VerifyServiceConversionContext(false);
    end;

    [Test]
    procedure ServiceQuoteConversionRejectsSetupDrift()
    begin
        VerifyServiceConversionContext(true);
    end;

    local procedure VerifyServiceConversionContext(SetupDrift: Boolean)
    var
        GLSetup: Record "General Ledger Setup";
        ServiceHeader: Record "Service Header";
        ServiceOrderHeader: Record "Service Header";
        ServiceQuoteToOrder: Codeunit "Service-Quote to Order";
        PaymentDiscountContextMgt: Codeunit "Payment Discount Context Mgt.";
        ContextID: Guid;
    begin
        LibraryService.CreateServiceHeader(ServiceHeader, ServiceHeader."Document Type"::Quote, LibrarySales.CreateCustomerNo());
        GLSetup.Get();
        PaymentDiscountContextMgt.InitializeServiceHeader(ServiceHeader, GLSetup);
        ContextID := ServiceHeader."Payment Discount Context ID";
        ServiceHeader.Modify(true);

        if SetupDrift then begin
            ChangeVATTolerance(GLSetup);
            GLSetup.Modify();
            Commit();

            asserterror ServiceQuoteToOrder.Run(ServiceHeader);

            Assert.ExpectedError('differs from the document''s captured context');
            ServiceHeader.Get(ServiceHeader."Document Type", ServiceHeader."No.");
            ServiceHeader.TestField("Payment Discount Context ID", ContextID);
            exit;
        end;

        ServiceQuoteToOrder.Run(ServiceHeader);

        ServiceOrderHeader.Get(ServiceOrderHeader."Document Type"::Order, ServiceQuoteToOrder.ReturnOrderNo());
        ServiceOrderHeader.TestField("Payment Discount Context ID", ContextID);
    end;

    local procedure VerifySalesConversionContext(BlanketOrder: Boolean; SetupDrift: Boolean)
    var
        GLSetup: Record "General Ledger Setup";
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        SalesOrderHeader: Record "Sales Header";
        SalesOrderLine: Record "Sales Line";
        SalesSetup: Record "Sales & Receivables Setup";
        SalesQuoteToOrder: Codeunit "Sales-Quote to Order";
        BlanketSalesOrderToOrder: Codeunit "Blanket Sales Order to Order";
        PaymentDiscountContextMgt: Codeunit "Payment Discount Context Mgt.";
        ContextID: Guid;
    begin
        SalesHeader."Document Type" := SalesHeader."Document Type"::Quote;
        if BlanketOrder then
            SalesHeader."Document Type" := SalesHeader."Document Type"::"Blanket Order";
        CreateSalesPostingDocument(SalesHeader, SalesLine, SalesHeader."Document Type", 1);
        GLSetup.Get();
        PaymentDiscountContextMgt.InitializeSalesHeader(SalesHeader, GLSetup);
        ContextID := SalesHeader."Payment Discount Context ID";
        SalesHeader.Modify(true);
        SalesLine.Validate("Qty. to Ship", 1);
        SalesLine.Modify(true);
        SalesSetup.Get();
        SalesSetup."Archive Quotes" := SalesSetup."Archive Quotes"::Never;
        SalesSetup.Modify();

        if SetupDrift then begin
            ChangeVATTolerance(GLSetup);
            GLSetup.Modify();
            Commit();
            if BlanketOrder then begin
                BlanketSalesOrderToOrder.SetHideValidationDialog(true);
                asserterror BlanketSalesOrderToOrder.Run(SalesHeader);
            end else begin
                SalesQuoteToOrder.SetHideValidationDialog(true);
                asserterror SalesQuoteToOrder.Run(SalesHeader);
            end;
            Assert.ExpectedError('differs from the document''s captured context');
            SalesHeader.Get(SalesHeader."Document Type", SalesHeader."No.");
            SalesHeader.TestField("Payment Discount Context ID", ContextID);
            exit;
        end;

        if BlanketOrder then begin
            BlanketSalesOrderToOrder.SetHideValidationDialog(true);
            BlanketSalesOrderToOrder.Run(SalesHeader);
            BlanketSalesOrderToOrder.GetSalesOrderHeader(SalesOrderHeader);
        end else begin
            SalesQuoteToOrder.SetHideValidationDialog(true);
            SalesQuoteToOrder.Run(SalesHeader);
            SalesQuoteToOrder.GetSalesOrderHeader(SalesOrderHeader);
        end;

        SalesOrderHeader.TestField("Payment Discount Context ID", ContextID);
        SalesOrderLine.SetRange("Document Type", SalesOrderHeader."Document Type");
        SalesOrderLine.SetRange("Document No.", SalesOrderHeader."No.");
        SalesOrderLine.SetRange(Type, SalesOrderLine.Type::"G/L Account");
        SalesOrderLine.FindFirst();
        SalesOrderLine.TestField("No.", SalesLine."No.");
        SalesOrderLine.TestField(Amount, 100);
    end;

    local procedure VerifyPurchaseConversionContext(BlanketOrder: Boolean; SetupDrift: Boolean)
    var
        GLSetup: Record "General Ledger Setup";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        PurchaseOrderHeader: Record "Purchase Header";
        PurchaseOrderLine: Record "Purchase Line";
        PurchasesSetup: Record "Purchases & Payables Setup";
        PurchaseQuoteToOrder: Codeunit "Purch.-Quote to Order";
        BlanketPurchaseOrderToOrder: Codeunit "Blanket Purch. Order to Order";
        PaymentDiscountContextMgt: Codeunit "Payment Discount Context Mgt.";
        ContextID: Guid;
    begin
        PurchaseHeader."Document Type" := PurchaseHeader."Document Type"::Quote;
        if BlanketOrder then
            PurchaseHeader."Document Type" := PurchaseHeader."Document Type"::"Blanket Order";
        CreatePurchasePostingDocument(PurchaseHeader, PurchaseLine, PurchaseHeader."Document Type", 1);
        GLSetup.Get();
        PaymentDiscountContextMgt.InitializePurchaseHeader(PurchaseHeader, GLSetup);
        ContextID := PurchaseHeader."Payment Discount Context ID";
        PurchaseHeader.Modify(true);
        PurchaseLine.Validate("Qty. to Receive", 1);
        PurchaseLine.Modify(true);
        PurchasesSetup.Get();
        PurchasesSetup."Archive Quotes" := PurchasesSetup."Archive Quotes"::Never;
        PurchasesSetup.Modify();

        if SetupDrift then begin
            ChangeVATTolerance(GLSetup);
            GLSetup.Modify();
            Commit();
            if BlanketOrder then
                asserterror BlanketPurchaseOrderToOrder.Run(PurchaseHeader)
            else
                asserterror PurchaseQuoteToOrder.Run(PurchaseHeader);
            Assert.ExpectedError('differs from the document''s captured context');
            PurchaseHeader.Get(PurchaseHeader."Document Type", PurchaseHeader."No.");
            PurchaseHeader.TestField("Payment Discount Context ID", ContextID);
            exit;
        end;

        if BlanketOrder then begin
            BlanketPurchaseOrderToOrder.Run(PurchaseHeader);
            BlanketPurchaseOrderToOrder.GetPurchOrderHeader(PurchaseOrderHeader);
        end else begin
            PurchaseQuoteToOrder.Run(PurchaseHeader);
            PurchaseQuoteToOrder.GetPurchOrderHeader(PurchaseOrderHeader);
        end;

        PurchaseOrderHeader.TestField("Payment Discount Context ID", ContextID);
        PurchaseOrderLine.SetRange("Document Type", PurchaseOrderHeader."Document Type");
        PurchaseOrderLine.SetRange("Document No.", PurchaseOrderHeader."No.");
        PurchaseOrderLine.SetRange(Type, PurchaseOrderLine.Type::"G/L Account");
        PurchaseOrderLine.FindFirst();
        PurchaseOrderLine.TestField("No.", PurchaseLine."No.");
        PurchaseOrderLine.TestField(Amount, 100);
    end;

    [Test]
    procedure SalesCorrectionAndCancellationRetainHistoricalContext()
    var
        GLSetup: Record "General Ledger Setup";
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        SalesInvoiceHeader: Record "Sales Invoice Header";
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        CorrectSalesInvoice: Codeunit "Correct Posted Sales Invoice";
        CancelSalesCrMemo: Codeunit "Cancel Posted Sales Cr. Memo";
        PaymentDiscountContextMgt: Codeunit "Payment Discount Context Mgt.";
        ContextID: Guid;
        PostedDocumentNo: Code[20];
    begin
        CreateSalesPostingDocument(SalesHeader, SalesLine, SalesHeader."Document Type"::Invoice, 1);
        GLSetup.Get();
        PaymentDiscountContextMgt.InitializeSalesHeader(SalesHeader, GLSetup);
        ContextID := SalesHeader."Payment Discount Context ID";
        SalesHeader.Modify(true);
        PostedDocumentNo := LibrarySales.PostSalesDocument(SalesHeader, true, true);
        SalesInvoiceHeader.Get(PostedDocumentNo);

        Assert.IsTrue(CorrectSalesInvoice.CreateCreditMemoCopyDocument(SalesInvoiceHeader, SalesHeader), 'An open invoice must produce a corrective credit memo.');
        SalesHeader.TestField("Payment Discount Context ID", ContextID);
        PostedDocumentNo := LibrarySales.PostSalesDocument(SalesHeader, true, true);
        SalesCrMemoHeader.Get(PostedDocumentNo);
        SalesCrMemoHeader.TestField("Payment Discount Context ID", ContextID);
        CancelSalesCrMemo.Run(SalesCrMemoHeader);

        SalesInvoiceHeader.Reset();
        SalesInvoiceHeader.SetRange("Applies-to Doc. No.", PostedDocumentNo);
        SalesInvoiceHeader.FindLast();
        SalesInvoiceHeader.TestField("Payment Discount Context ID", ContextID);
        SalesInvoiceHeader.CalcFields(Amount);
        SalesInvoiceHeader.TestField(Amount, 100);
    end;

    [Test]
    procedure PurchaseCorrectionAndCancellationRetainHistoricalContext()
    var
        GLSetup: Record "General Ledger Setup";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        PurchInvHeader: Record "Purch. Inv. Header";
        PurchCrMemoHeader: Record "Purch. Cr. Memo Hdr.";
        CorrectPurchaseInvoice: Codeunit "Correct Posted Purch. Invoice";
        CancelPurchaseCrMemo: Codeunit "Cancel Posted Purch. Cr. Memo";
        PaymentDiscountContextMgt: Codeunit "Payment Discount Context Mgt.";
        ContextID: Guid;
        PostedDocumentNo: Code[20];
    begin
        CreatePurchasePostingDocument(PurchaseHeader, PurchaseLine, PurchaseHeader."Document Type"::Invoice, 1);
        GLSetup.Get();
        PaymentDiscountContextMgt.InitializePurchaseHeader(PurchaseHeader, GLSetup);
        ContextID := PurchaseHeader."Payment Discount Context ID";
        PurchaseHeader.Modify(true);
        PostedDocumentNo := LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, true);
        PurchInvHeader.Get(PostedDocumentNo);

        Assert.IsTrue(CorrectPurchaseInvoice.CreateCreditMemoCopyDocument(PurchInvHeader, PurchaseHeader), 'An open invoice must produce a corrective credit memo.');
        PurchaseHeader.TestField("Payment Discount Context ID", ContextID);
        PostedDocumentNo := LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, true);
        PurchCrMemoHeader.Get(PostedDocumentNo);
        PurchCrMemoHeader.TestField("Payment Discount Context ID", ContextID);
        CancelPurchaseCrMemo.Run(PurchCrMemoHeader);

        PurchInvHeader.Reset();
        PurchInvHeader.SetRange("Applies-to Doc. No.", PostedDocumentNo);
        PurchInvHeader.FindLast();
        PurchInvHeader.TestField("Payment Discount Context ID", ContextID);
        PurchInvHeader.CalcFields(Amount);
        PurchInvHeader.TestField(Amount, 100);
    end;

    [Test]
    procedure SalesPrepaymentInvoiceAndCreditMemoRetainContext()
    var
        GLAccount: Record "G/L Account";
        GLSetup: Record "General Ledger Setup";
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        SalesInvoiceHeader: Record "Sales Invoice Header";
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        CustLedgerEntry: Record "Cust. Ledger Entry";
        PaymentDiscountContextMgt: Codeunit "Payment Discount Context Mgt.";
        ContextID: Guid;
        PostedDocumentNo: Code[20];
    begin
        LibrarySales.CreatePrepaymentVATSetup(GLAccount, "Tax Calculation Type"::"Normal VAT");
        LibrarySales.CreateSalesHeader(
            SalesHeader, SalesHeader."Document Type"::Order,
            LibrarySales.CreateCustomerWithBusPostingGroups(GLAccount."Gen. Bus. Posting Group", GLAccount."VAT Bus. Posting Group"));
        SalesHeader.Validate("Prepayment %", 50);
        SalesHeader.Validate("Payment Discount %", 0);
        SalesHeader.Validate("Prepmt. Payment Discount %", 0);
        SalesHeader.Validate("Prices Including VAT", false);
        GLSetup.Get();
        PaymentDiscountContextMgt.InitializeSalesHeader(SalesHeader, GLSetup);
        ContextID := SalesHeader."Payment Discount Context ID";
        SalesHeader.Modify(true);
        LibrarySales.CreateSalesLine(SalesLine, SalesHeader, SalesLine.Type::"G/L Account", GLAccount."No.", 1);
        SalesLine.Validate("Unit Price", 100);
        SalesLine.Modify(true);

        PostedDocumentNo := LibrarySales.PostSalesPrepaymentInvoice(SalesHeader);

        SalesInvoiceHeader.Get(PostedDocumentNo);
        SalesInvoiceHeader.TestField("Payment Discount Context ID", ContextID);
        SalesInvoiceHeader.CalcFields(Amount);
        SalesInvoiceHeader.TestField(Amount, 50);
        CustLedgerEntry.SetRange("Document Type", CustLedgerEntry."Document Type"::Invoice);
        CustLedgerEntry.SetRange("Document No.", PostedDocumentNo);
        CustLedgerEntry.FindFirst();
        CustLedgerEntry.TestField("Payment Discount Context ID", ContextID);

        PostedDocumentNo := LibrarySales.PostSalesPrepaymentCreditMemo(SalesHeader);

        SalesCrMemoHeader.Get(PostedDocumentNo);
        SalesCrMemoHeader.TestField("Payment Discount Context ID", ContextID);
        SalesCrMemoHeader.CalcFields(Amount);
        SalesCrMemoHeader.TestField(Amount, 50);
        CustLedgerEntry.SetRange("Document Type", CustLedgerEntry."Document Type"::"Credit Memo");
        CustLedgerEntry.SetRange("Document No.", PostedDocumentNo);
        CustLedgerEntry.FindFirst();
        CustLedgerEntry.TestField("Payment Discount Context ID", ContextID);
        SalesHeader.Get(SalesHeader."Document Type", SalesHeader."No.");
        SalesHeader.TestField("Payment Discount Context ID", ContextID);
    end;

    [Test]
    procedure PurchasePrepaymentInvoiceAndCreditMemoRetainContext()
    var
        GLAccount: Record "G/L Account";
        GLSetup: Record "General Ledger Setup";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        PurchInvHeader: Record "Purch. Inv. Header";
        PurchCrMemoHeader: Record "Purch. Cr. Memo Hdr.";
        VendorLedgerEntry: Record "Vendor Ledger Entry";
        PaymentDiscountContextMgt: Codeunit "Payment Discount Context Mgt.";
        ContextID: Guid;
        PostedDocumentNo: Code[20];
    begin
        LibraryPurchase.CreatePrepaymentVATSetup(GLAccount, "Tax Calculation Type"::"Normal VAT");
        LibraryPurchase.CreatePurchHeader(
            PurchaseHeader, PurchaseHeader."Document Type"::Order,
            LibraryPurchase.CreateVendorWithBusPostingGroups(GLAccount."Gen. Bus. Posting Group", GLAccount."VAT Bus. Posting Group"));
        PurchaseHeader.Validate("Prepayment %", 50);
        PurchaseHeader.Validate("Payment Discount %", 0);
        PurchaseHeader.Validate("Prepmt. Payment Discount %", 0);
        PurchaseHeader.Validate("Prices Including VAT", false);
        PurchaseHeader.Validate("Vendor Cr. Memo No.", PurchaseHeader."No.");
        GLSetup.Get();
        PaymentDiscountContextMgt.InitializePurchaseHeader(PurchaseHeader, GLSetup);
        ContextID := PurchaseHeader."Payment Discount Context ID";
        PurchaseHeader.Modify(true);
        LibraryPurchase.CreatePurchaseLine(PurchaseLine, PurchaseHeader, PurchaseLine.Type::"G/L Account", GLAccount."No.", 1);
        PurchaseLine.Validate("Direct Unit Cost", 100);
        PurchaseLine.Modify(true);

        PostedDocumentNo := LibraryPurchase.PostPurchasePrepaymentInvoice(PurchaseHeader);

        PurchInvHeader.Get(PostedDocumentNo);
        PurchInvHeader.TestField("Payment Discount Context ID", ContextID);
        PurchInvHeader.CalcFields(Amount);
        PurchInvHeader.TestField(Amount, 50);
        VendorLedgerEntry.SetRange("Document Type", VendorLedgerEntry."Document Type"::Invoice);
        VendorLedgerEntry.SetRange("Document No.", PostedDocumentNo);
        VendorLedgerEntry.FindFirst();
        VendorLedgerEntry.TestField("Payment Discount Context ID", ContextID);

        PostedDocumentNo := LibraryPurchase.PostPurchasePrepaymentCreditMemo(PurchaseHeader);

        PurchCrMemoHeader.Get(PostedDocumentNo);
        PurchCrMemoHeader.TestField("Payment Discount Context ID", ContextID);
        PurchCrMemoHeader.CalcFields(Amount);
        PurchCrMemoHeader.TestField(Amount, 50);
        VendorLedgerEntry.SetRange("Document Type", VendorLedgerEntry."Document Type"::"Credit Memo");
        VendorLedgerEntry.SetRange("Document No.", PostedDocumentNo);
        VendorLedgerEntry.FindFirst();
        VendorLedgerEntry.TestField("Payment Discount Context ID", ContextID);
        PurchaseHeader.Get(PurchaseHeader."Document Type", PurchaseHeader."No.");
        PurchaseHeader.TestField("Payment Discount Context ID", ContextID);
    end;

    [Test]
    procedure SalesPrepaymentRejectsSetupDriftBeforePosting()
    var
        GLSetup: Record "General Ledger Setup";
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        SalesInvoiceHeader: Record "Sales Invoice Header";
        SalesPostPrepayments: Codeunit "Sales-Post Prepayments";
        PaymentDiscountContextMgt: Codeunit "Payment Discount Context Mgt.";
        ContextID: Guid;
    begin
        CreateSalesPostingDocument(SalesHeader, SalesLine, SalesHeader."Document Type"::Order, 1);
        GLSetup.Get();
        PaymentDiscountContextMgt.InitializeSalesHeader(SalesHeader, GLSetup);
        ContextID := SalesHeader."Payment Discount Context ID";
        SalesHeader.Modify(true);
        ChangeVATTolerance(GLSetup);
        GLSetup.Modify();
        Commit();

        asserterror SalesPostPrepayments.Invoice(SalesHeader);

        Assert.ExpectedError('differs from the document''s captured context');
        SalesHeader.Get(SalesHeader."Document Type", SalesHeader."No.");
        SalesHeader.TestField("Payment Discount Context ID", ContextID);
        SalesInvoiceHeader.SetRange("Prepayment Order No.", SalesHeader."No.");
        Assert.RecordIsEmpty(SalesInvoiceHeader);
    end;

    [Test]
    procedure PurchasePrepaymentRejectsSetupDriftBeforePosting()
    var
        GLSetup: Record "General Ledger Setup";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        PurchInvHeader: Record "Purch. Inv. Header";
        PurchasePostPrepayments: Codeunit "Purchase-Post Prepayments";
        PaymentDiscountContextMgt: Codeunit "Payment Discount Context Mgt.";
        ContextID: Guid;
    begin
        CreatePurchasePostingDocument(PurchaseHeader, PurchaseLine, PurchaseHeader."Document Type"::Order, 1);
        GLSetup.Get();
        PaymentDiscountContextMgt.InitializePurchaseHeader(PurchaseHeader, GLSetup);
        ContextID := PurchaseHeader."Payment Discount Context ID";
        PurchaseHeader.Modify(true);
        ChangeVATTolerance(GLSetup);
        GLSetup.Modify();
        Commit();

        asserterror PurchasePostPrepayments.Invoice(PurchaseHeader);

        Assert.ExpectedError('differs from the document''s captured context');
        PurchaseHeader.Get(PurchaseHeader."Document Type", PurchaseHeader."No.");
        PurchaseHeader.TestField("Payment Discount Context ID", ContextID);
        PurchInvHeader.SetRange("Prepayment Order No.", PurchaseHeader."No.");
        Assert.RecordIsEmpty(PurchInvHeader);
    end;

    [Test]
    procedure PostedPurchaseCopyRetainsEquivalentAndRecalculatedTargetContexts()
    begin
        VerifyPostedPurchaseCopyContext(false, false, false);
        VerifyPostedPurchaseCopyContext(false, true, false);
    end;

    [Test]
    procedure PostedSalesCopyRequiresExplicitLegacyRecalculation()
    begin
        VerifyPostedSalesCopyContext(true, false, false);
    end;

    [Test]
    procedure PostedPurchaseCopyRequiresExplicitLegacyRecalculation()
    begin
        VerifyPostedPurchaseCopyContext(true, false, false);
    end;

    [Test]
    procedure PostedSalesCopyRejectsUnrecalculableLegacyLines()
    begin
        VerifyPostedSalesCopyContext(true, false, true);
    end;

    [Test]
    procedure PostedPurchaseCopyRejectsUnrecalculableLegacyLines()
    begin
        VerifyPostedPurchaseCopyContext(true, false, true);
    end;

    local procedure VerifyPostedSalesCopyContext(LegacySource: Boolean; DifferentContext: Boolean; SystemCreatedLine: Boolean)
    var
        GLSetup: Record "General Ledger Setup";
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        SalesInvoiceHeader: Record "Sales Invoice Header";
        SalesInvoiceLine: Record "Sales Invoice Line";
        ToSalesHeader: Record "Sales Header";
        ToSalesLine: Record "Sales Line";
        CopyDocumentMgt: Codeunit "Copy Document Mgt.";
        PaymentDiscountContextMgt: Codeunit "Payment Discount Context Mgt.";
        PostedDocumentNo: Code[20];
        SourceContextID: Guid;
        TargetContextID: Guid;
    begin
        CreateSalesPostingDocument(SalesHeader, SalesLine, SalesHeader."Document Type"::Invoice, 1);
        GLSetup.Get();
        if not LegacySource then
            PaymentDiscountContextMgt.InitializeSalesHeader(SalesHeader, GLSetup);
        SourceContextID := SalesHeader."Payment Discount Context ID";
        SalesHeader.Modify(true);
        PostedDocumentNo := LibrarySales.PostSalesDocument(SalesHeader, true, true);
        if SystemCreatedLine then begin
            SalesInvoiceLine.Get(PostedDocumentNo, SalesLine."Line No.");
            SalesInvoiceLine."System-Created Entry" := true;
            SalesInvoiceLine.Modify();
        end;
        LibrarySales.CreateSalesHeader(ToSalesHeader, ToSalesHeader."Document Type"::Invoice, SalesHeader."Sell-to Customer No.");
        if DifferentContext then begin
            ChangeVATTolerance(GLSetup);
            GLSetup.Modify();
        end;
        PaymentDiscountContextMgt.InitializeSalesHeader(ToSalesHeader, GLSetup);
        TargetContextID := ToSalesHeader."Payment Discount Context ID";
        ToSalesHeader.Modify(true);
        LibrarySales.CreateSalesLine(ToSalesLine, ToSalesHeader, ToSalesLine.Type::" ", '', 0);
        ToSalesLine.Description := 'Existing target line';
        ToSalesLine.Modify(true);
        Commit();

        CopyDocumentMgt.SetProperties(true, false, false, false, true, false, false);
        if LegacySource or DifferentContext then begin
            asserterror CopyDocumentMgt.CopySalesDoc("Sales Document Type From"::"Posted Invoice", PostedDocumentNo, ToSalesHeader);
            Assert.ExpectedError('incompatible payment discount contexts');
            ToSalesHeader.Get(ToSalesHeader."Document Type", ToSalesHeader."No.");
            ToSalesHeader.TestField("Payment Discount Context ID", TargetContextID);
            ToSalesLine.Get(ToSalesHeader."Document Type", ToSalesHeader."No.", ToSalesLine."Line No.");
            ToSalesLine.TestField(Description, 'Existing target line');
            CopyDocumentMgt.SetProperties(true, true, false, false, true, false, false);
        end;
        if SystemCreatedLine then begin
            asserterror CopyDocumentMgt.CopySalesDoc("Sales Document Type From"::"Posted Invoice", PostedDocumentNo, ToSalesHeader);
            Assert.ExpectedError('system-created lines that cannot be recalculated');
            ToSalesLine.Get(ToSalesHeader."Document Type", ToSalesHeader."No.", ToSalesLine."Line No.");
            ToSalesLine.TestField(Description, 'Existing target line');
        end else begin
            CopyDocumentMgt.CopySalesDoc("Sales Document Type From"::"Posted Invoice", PostedDocumentNo, ToSalesHeader);
            ToSalesLine.Reset();
            ToSalesLine.SetRange("Document Type", ToSalesHeader."Document Type");
            ToSalesLine.SetRange("Document No.", ToSalesHeader."No.");
            ToSalesLine.SetRange(Type, ToSalesLine.Type::"G/L Account");
            ToSalesLine.FindFirst();
            ToSalesLine.TestField("No.", SalesLine."No.");
            ToSalesLine.TestField(Amount, 100);
        end;
        ToSalesHeader.Get(ToSalesHeader."Document Type", ToSalesHeader."No.");
        ToSalesHeader.TestField("Payment Discount Context ID", TargetContextID);
        SalesInvoiceHeader.Get(PostedDocumentNo);
        Assert.AreEqual(SourceContextID, SalesInvoiceHeader."Payment Discount Context ID", 'Copying must not stamp or replace the historical context.');
    end;

    local procedure VerifyPostedPurchaseCopyContext(LegacySource: Boolean; DifferentContext: Boolean; SystemCreatedLine: Boolean)
    var
        GLSetup: Record "General Ledger Setup";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        PurchInvHeader: Record "Purch. Inv. Header";
        PurchInvLine: Record "Purch. Inv. Line";
        ToPurchaseHeader: Record "Purchase Header";
        ToPurchaseLine: Record "Purchase Line";
        CopyDocumentMgt: Codeunit "Copy Document Mgt.";
        PaymentDiscountContextMgt: Codeunit "Payment Discount Context Mgt.";
        PostedDocumentNo: Code[20];
        SourceContextID: Guid;
        TargetContextID: Guid;
    begin
        CreatePurchasePostingDocument(PurchaseHeader, PurchaseLine, PurchaseHeader."Document Type"::Invoice, 1);
        GLSetup.Get();
        if not LegacySource then
            PaymentDiscountContextMgt.InitializePurchaseHeader(PurchaseHeader, GLSetup);
        SourceContextID := PurchaseHeader."Payment Discount Context ID";
        PurchaseHeader.Modify(true);
        PostedDocumentNo := LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, true);
        if SystemCreatedLine then begin
            PurchInvLine.Get(PostedDocumentNo, PurchaseLine."Line No.");
            PurchInvLine."System-Created Entry" := true;
            PurchInvLine.Modify();
        end;
        LibraryPurchase.CreatePurchHeader(ToPurchaseHeader, ToPurchaseHeader."Document Type"::Invoice, PurchaseHeader."Buy-from Vendor No.");
        if DifferentContext then begin
            ChangeVATTolerance(GLSetup);
            GLSetup.Modify();
        end;
        PaymentDiscountContextMgt.InitializePurchaseHeader(ToPurchaseHeader, GLSetup);
        TargetContextID := ToPurchaseHeader."Payment Discount Context ID";
        ToPurchaseHeader.Modify(true);
        LibraryPurchase.CreatePurchaseLine(ToPurchaseLine, ToPurchaseHeader, ToPurchaseLine.Type::" ", '', 0);
        ToPurchaseLine.Description := 'Existing target line';
        ToPurchaseLine.Modify(true);
        Commit();

        CopyDocumentMgt.SetProperties(true, false, false, false, true, false, false);
        if LegacySource or DifferentContext then begin
            asserterror CopyDocumentMgt.CopyPurchDoc("Purchase Document Type From"::"Posted Invoice", PostedDocumentNo, ToPurchaseHeader);
            Assert.ExpectedError('incompatible payment discount contexts');
            ToPurchaseHeader.Get(ToPurchaseHeader."Document Type", ToPurchaseHeader."No.");
            ToPurchaseHeader.TestField("Payment Discount Context ID", TargetContextID);
            ToPurchaseLine.Get(ToPurchaseHeader."Document Type", ToPurchaseHeader."No.", ToPurchaseLine."Line No.");
            ToPurchaseLine.TestField(Description, 'Existing target line');
            CopyDocumentMgt.SetProperties(true, true, false, false, true, false, false);
        end;
        if SystemCreatedLine then begin
            asserterror CopyDocumentMgt.CopyPurchDoc("Purchase Document Type From"::"Posted Invoice", PostedDocumentNo, ToPurchaseHeader);
            Assert.ExpectedError('system-created lines that cannot be recalculated');
            ToPurchaseLine.Get(ToPurchaseHeader."Document Type", ToPurchaseHeader."No.", ToPurchaseLine."Line No.");
            ToPurchaseLine.TestField(Description, 'Existing target line');
        end else begin
            CopyDocumentMgt.CopyPurchDoc("Purchase Document Type From"::"Posted Invoice", PostedDocumentNo, ToPurchaseHeader);
            ToPurchaseLine.Reset();
            ToPurchaseLine.SetRange("Document Type", ToPurchaseHeader."Document Type");
            ToPurchaseLine.SetRange("Document No.", ToPurchaseHeader."No.");
            ToPurchaseLine.SetRange(Type, ToPurchaseLine.Type::"G/L Account");
            ToPurchaseLine.FindFirst();
            ToPurchaseLine.TestField("No.", PurchaseLine."No.");
            ToPurchaseLine.TestField(Amount, 100);
        end;
        ToPurchaseHeader.Get(ToPurchaseHeader."Document Type", ToPurchaseHeader."No.");
        ToPurchaseHeader.TestField("Payment Discount Context ID", TargetContextID);
        PurchInvHeader.Get(PostedDocumentNo);
        Assert.AreEqual(SourceContextID, PurchInvHeader."Payment Discount Context ID", 'Copying must not stamp or replace the historical context.');
    end;

    local procedure VerifySalesCopyContext(DifferentContext: Boolean; SystemCreatedLine: Boolean; FromArchive: Boolean)
    var
        GLSetup: Record "General Ledger Setup";
        FromSalesHeader: Record "Sales Header";
        ToSalesHeader: Record "Sales Header";
        FromSalesLine: Record "Sales Line";
        ToSalesLine: Record "Sales Line";
        SalesHeaderArchive: Record "Sales Header Archive";
        ArchiveManagement: Codeunit ArchiveManagement;
        CopyDocumentMgt: Codeunit "Copy Document Mgt.";
        PaymentDiscountContextMgt: Codeunit "Payment Discount Context Mgt.";
        FromDocType: Enum "Sales Document Type From";
        ContextID: Guid;
    begin
        // [GIVEN] Sales source and target contexts are equivalent or incompatible, with optional archived and system-created lines.
        FromDocType := FromDocType::Invoice;
        FromSalesHeader."Document Type" := FromSalesHeader."Document Type"::Invoice;
        if FromArchive then begin
            FromDocType := FromDocType::"Arch. Order";
            FromSalesHeader."Document Type" := FromSalesHeader."Document Type"::Order;
        end;
        LibrarySales.CreateSalesHeader(FromSalesHeader, FromSalesHeader."Document Type", LibrarySales.CreateCustomerNo());
        LibrarySales.CreateSalesHeader(ToSalesHeader, ToSalesHeader."Document Type"::Invoice, FromSalesHeader."Sell-to Customer No.");
        FromSalesHeader.Validate("Prices Including VAT", false);
        FromSalesHeader.Validate("Payment Discount %", 0);
        GLSetup.Get();
        PaymentDiscountContextMgt.InitializeSalesHeader(ToSalesHeader, GLSetup);
        ContextID := ToSalesHeader."Payment Discount Context ID";
        if DifferentContext then
            ChangeVATTolerance(GLSetup);
        PaymentDiscountContextMgt.InitializeSalesHeader(FromSalesHeader, GLSetup);
        FromSalesHeader.Modify(true);
        ToSalesHeader.Modify(true);
        LibrarySales.CreateSalesLine(FromSalesLine, FromSalesHeader, FromSalesLine.Type::"G/L Account", LibraryERM.CreateGLAccountWithSalesSetup(), 1);
        FromSalesLine.Validate("Unit Price", 100);
        FromSalesLine."System-Created Entry" := SystemCreatedLine;
        FromSalesLine.Modify(true);
        if FromArchive then begin
            ArchiveManagement.StoreSalesDocument(FromSalesHeader, false);
            SalesHeaderArchive.SetRange("Document Type", FromSalesHeader."Document Type");
            SalesHeaderArchive.SetRange("No.", FromSalesHeader."No.");
            SalesHeaderArchive.FindLast();
            SalesHeaderArchive.TestField("Payment Discount Context ID", FromSalesHeader."Payment Discount Context ID");
            CopyDocumentMgt.SetArchDocVal(SalesHeaderArchive."Doc. No. Occurrence", SalesHeaderArchive."Version No.");
        end;
        if DifferentContext then begin
            LibrarySales.CreateSalesLine(ToSalesLine, ToSalesHeader, ToSalesLine.Type::" ", '', 0);
            ToSalesLine.Description := 'Existing target line';
            ToSalesLine.Modify(true);
        end;
        Commit();

        // [WHEN] Copying is configured without line recalculation.
        CopyDocumentMgt.SetProperties(true, false, false, false, true, false, false);
        if DifferentContext then begin
            asserterror CopyDocumentMgt.CopySalesDoc(FromDocType, FromSalesHeader."No.", ToSalesHeader);

            // [THEN] An incompatible source is rejected without changing the target context or its existing line.
            Assert.ExpectedError('incompatible payment discount contexts');
            ToSalesHeader.Get(ToSalesHeader."Document Type", ToSalesHeader."No.");
            ToSalesHeader.TestField("Payment Discount Context ID", ContextID);
            ToSalesLine.Get(ToSalesHeader."Document Type", ToSalesHeader."No.", ToSalesLine."Line No.");
            ToSalesLine.TestField(Description, 'Existing target line');
            ToSalesLine.Delete(false);
            CopyDocumentMgt.SetProperties(true, true, false, false, true, false, false);
        end;

        if SystemCreatedLine then begin
            // [WHEN] Recalculation is enabled for incompatible system-created lines.
            asserterror CopyDocumentMgt.CopySalesDoc(FromDocType, FromSalesHeader."No.", ToSalesHeader);

            // [THEN] Copying is still rejected because those lines cannot be recalculated.
            Assert.ExpectedError('system-created lines that cannot be recalculated');
            exit;
        end;

        // [WHEN] Recalculable lines are copied using the required recalculation setting.
        CopyDocumentMgt.CopySalesDoc(FromDocType, FromSalesHeader."No.", ToSalesHeader);

        // [THEN] The target retains its snapshot identity and receives the source account and amount.
        ToSalesHeader.Get(ToSalesHeader."Document Type", ToSalesHeader."No.");
        ToSalesHeader.TestField("Payment Discount Context ID", ContextID);
        Assert.AreNotEqual(FromSalesHeader."Payment Discount Context ID", ContextID, 'Copying must retain the target snapshot rather than the source GUID.');
        ToSalesLine.Reset();
        ToSalesLine.SetRange("Document Type", ToSalesHeader."Document Type");
        ToSalesLine.SetRange("Document No.", ToSalesHeader."No.");
        ToSalesLine.SetRange(Type, ToSalesLine.Type::"G/L Account");
        ToSalesLine.FindFirst();
        ToSalesLine.TestField("No.", FromSalesLine."No.");
        ToSalesLine.TestField(Amount, 100);
    end;

    local procedure VerifyPurchaseCopyContext(DifferentContext: Boolean; SystemCreatedLine: Boolean; FromArchive: Boolean)
    var
        GLSetup: Record "General Ledger Setup";
        FromPurchaseHeader: Record "Purchase Header";
        ToPurchaseHeader: Record "Purchase Header";
        FromPurchaseLine: Record "Purchase Line";
        ToPurchaseLine: Record "Purchase Line";
        PurchaseHeaderArchive: Record "Purchase Header Archive";
        ArchiveManagement: Codeunit ArchiveManagement;
        CopyDocumentMgt: Codeunit "Copy Document Mgt.";
        PaymentDiscountContextMgt: Codeunit "Payment Discount Context Mgt.";
        FromDocType: Enum "Purchase Document Type From";
        ContextID: Guid;
    begin
        // [GIVEN] Purchase source and target contexts are equivalent or incompatible, with optional archived and system-created lines.
        FromDocType := FromDocType::Invoice;
        FromPurchaseHeader."Document Type" := FromPurchaseHeader."Document Type"::Invoice;
        if FromArchive then begin
            FromDocType := FromDocType::"Arch. Order";
            FromPurchaseHeader."Document Type" := FromPurchaseHeader."Document Type"::Order;
        end;
        LibraryPurchase.CreatePurchHeader(FromPurchaseHeader, FromPurchaseHeader."Document Type", LibraryPurchase.CreateVendorNo());
        LibraryPurchase.CreatePurchHeader(ToPurchaseHeader, ToPurchaseHeader."Document Type"::Invoice, FromPurchaseHeader."Buy-from Vendor No.");
        FromPurchaseHeader.Validate("Prices Including VAT", false);
        FromPurchaseHeader.Validate("Payment Discount %", 0);
        GLSetup.Get();
        PaymentDiscountContextMgt.InitializePurchaseHeader(ToPurchaseHeader, GLSetup);
        ContextID := ToPurchaseHeader."Payment Discount Context ID";
        if DifferentContext then
            ChangeVATTolerance(GLSetup);
        PaymentDiscountContextMgt.InitializePurchaseHeader(FromPurchaseHeader, GLSetup);
        FromPurchaseHeader.Modify(true);
        ToPurchaseHeader.Modify(true);
        LibraryPurchase.CreatePurchaseLine(FromPurchaseLine, FromPurchaseHeader, FromPurchaseLine.Type::"G/L Account", LibraryERM.CreateGLAccountWithPurchSetup(), 1);
        FromPurchaseLine.Validate("Direct Unit Cost", 100);
        FromPurchaseLine."System-Created Entry" := SystemCreatedLine;
        FromPurchaseLine.Modify(true);
        if FromArchive then begin
            ArchiveManagement.StorePurchDocument(FromPurchaseHeader, false);
            PurchaseHeaderArchive.SetRange("Document Type", FromPurchaseHeader."Document Type");
            PurchaseHeaderArchive.SetRange("No.", FromPurchaseHeader."No.");
            PurchaseHeaderArchive.FindLast();
            PurchaseHeaderArchive.TestField("Payment Discount Context ID", FromPurchaseHeader."Payment Discount Context ID");
            CopyDocumentMgt.SetArchDocVal(PurchaseHeaderArchive."Doc. No. Occurrence", PurchaseHeaderArchive."Version No.");
        end;
        if DifferentContext then begin
            LibraryPurchase.CreatePurchaseLine(ToPurchaseLine, ToPurchaseHeader, ToPurchaseLine.Type::" ", '', 0);
            ToPurchaseLine.Description := 'Existing target line';
            ToPurchaseLine.Modify(true);
        end;
        Commit();

        // [WHEN] Copying is configured without line recalculation.
        CopyDocumentMgt.SetProperties(true, false, false, false, true, false, false);
        if DifferentContext then begin
            asserterror CopyDocumentMgt.CopyPurchDoc(FromDocType, FromPurchaseHeader."No.", ToPurchaseHeader);

            // [THEN] An incompatible source is rejected without changing the target context or its existing line.
            Assert.ExpectedError('incompatible payment discount contexts');
            ToPurchaseHeader.Get(ToPurchaseHeader."Document Type", ToPurchaseHeader."No.");
            ToPurchaseHeader.TestField("Payment Discount Context ID", ContextID);
            ToPurchaseLine.Get(ToPurchaseHeader."Document Type", ToPurchaseHeader."No.", ToPurchaseLine."Line No.");
            ToPurchaseLine.TestField(Description, 'Existing target line');
            ToPurchaseLine.Delete(false);
            CopyDocumentMgt.SetProperties(true, true, false, false, true, false, false);
        end;

        if SystemCreatedLine then begin
            // [WHEN] Recalculation is enabled for incompatible system-created lines.
            asserterror CopyDocumentMgt.CopyPurchDoc(FromDocType, FromPurchaseHeader."No.", ToPurchaseHeader);

            // [THEN] Copying is still rejected because those lines cannot be recalculated.
            Assert.ExpectedError('system-created lines that cannot be recalculated');
            exit;
        end;

        // [WHEN] Recalculable lines are copied using the required recalculation setting.
        CopyDocumentMgt.CopyPurchDoc(FromDocType, FromPurchaseHeader."No.", ToPurchaseHeader);

        // [THEN] The target retains its snapshot identity and receives the source account and amount.
        ToPurchaseHeader.Get(ToPurchaseHeader."Document Type", ToPurchaseHeader."No.");
        ToPurchaseHeader.TestField("Payment Discount Context ID", ContextID);
        Assert.AreNotEqual(FromPurchaseHeader."Payment Discount Context ID", ContextID, 'Copying must retain the target snapshot rather than the source GUID.');
        ToPurchaseLine.Reset();
        ToPurchaseLine.SetRange("Document Type", ToPurchaseHeader."Document Type");
        ToPurchaseLine.SetRange("Document No.", ToPurchaseHeader."No.");
        ToPurchaseLine.SetRange(Type, ToPurchaseLine.Type::"G/L Account");
        ToPurchaseLine.FindFirst();
        ToPurchaseLine.TestField("No.", FromPurchaseLine."No.");
        ToPurchaseLine.TestField(Amount, 100);
    end;

    local procedure ChangeVATTolerance(var GLSetup: Record "General Ledger Setup")
    begin
        if GLSetup."VAT Tolerance %" = 0 then
            GLSetup."VAT Tolerance %" := 1
        else
            GLSetup."VAT Tolerance %" := 0;
    end;

    local procedure VerifyContextMethod(ContextID: Guid; ExpectedMethod: Enum "Payment Discount Method")
    var
        PaymentDiscountContext: Record "Payment Discount Context";
    begin
        PaymentDiscountContext.Get(ContextID);
        PaymentDiscountContext.TestField(Method, ExpectedMethod);
        PaymentDiscountContext.TestField(Combination, "Discount Combination"::" ");
    end;

    local procedure NewDocumentNo(): Code[20]
    begin
        exit(CopyStr(DelChr(Format(CreateGuid()), '=', '{}-'), 1, 20));
    end;
}
