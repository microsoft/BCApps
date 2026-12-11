// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Finance.GeneralLedger.Setup.Test;

using Microsoft.Finance.GeneralLedger.Setup;
using Microsoft.Finance.GeneralLedger.Journal;
using Microsoft.Purchases.Archive;
using Microsoft.Purchases.Document;
using Microsoft.Purchases.History;
using Microsoft.Purchases.Payables;
using Microsoft.Sales.Archive;
using Microsoft.Sales.Document;
using Microsoft.Sales.History;
using Microsoft.Sales.Receivables;
using Microsoft.Service.Archive;
using Microsoft.Service.Document;
using Microsoft.Service.History;
using Microsoft.Service.Posting;
using Microsoft.Utilities;

codeunit 134936 "ERM Payment Discount Context"
{
    Subtype = Test;
    TestPermissions = NonRestrictive;

    var
        Assert: Codeunit Assert;
        LibraryERM: Codeunit "Library - ERM";
        LibraryJournals: Codeunit "Library - Journals";
        LibrarySales: Codeunit "Library - Sales";
        LibraryPurchase: Codeunit "Library - Purchase";
        LibraryService: Codeunit "Library - Service";

    [Test]
    procedure PaymentDiscountContextRetainsCapturedSetup()
    var
        GLSetup: Record "General Ledger Setup";
        PaymentDiscountContext: Record "Payment Discount Context";
        PaymentDiscountContextMgt: Codeunit "Payment Discount Context Mgt.";
        ContextID: Guid;
    begin
        GLSetup."Pmt. Disc. Excl. VAT" := true;
        GLSetup."VAT Tolerance %" := 2;
        ContextID := PaymentDiscountContextMgt.CreateContext(
            GLSetup, PaymentDiscountContext.Method::"Conditional Document", PaymentDiscountContext.Combination::" ");

        GLSetup."Pmt. Disc. Excl. VAT" := false;
        GLSetup."Adjust for Payment Disc." := true;
        GLSetup."VAT Tolerance %" := 0;
        GLSetup."LCY Code" := 'EUR';
        PaymentDiscountContextMgt.ApplyToSetup(ContextID, GLSetup);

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
        GLSetup.Get();
        GLSetup."Pmt. Disc. Excl. VAT" := false;
        GLSetup.Modify(true);
        CapturedGLSetup := GLSetup;
        CapturedGLSetup."Pmt. Disc. Excl. VAT" := true;
        ContextID := PaymentDiscountContextMgt.CreateLegacyContext(CapturedGLSetup);

        PostCustomerJournalAndCheckDiscount(ContextID, 10);
        PostCustomerJournalAndCheckDiscount(BlankContextID, 12);
    end;

    local procedure PostCustomerJournalAndCheckDiscount(ContextID: Guid; ExpectedDiscount: Decimal)
    var
        GenJournalLine: Record "Gen. Journal Line";
        CustLedgerEntry: Record "Cust. Ledger Entry";
        DocumentNo: Code[20];
    begin
        LibraryJournals.CreateGenJournalLineWithBatch(
            GenJournalLine, GenJournalLine."Document Type"::Invoice,
            GenJournalLine."Account Type"::Customer, LibrarySales.CreateCustomerNo(), 120);
        GenJournalLine.Validate("Bal. Account Type", GenJournalLine."Bal. Account Type"::"G/L Account");
        GenJournalLine.Validate("Bal. Account No.", LibraryERM.CreateGLAccountNo());
        GenJournalLine."Sales/Purch. (LCY)" := 100;
        GenJournalLine."Payment Discount %" := 10;
        GenJournalLine."Pmt. Discount Date" := WorkDate();
        GenJournalLine."Payment Discount Context ID" := ContextID;
        GenJournalLine.Modify(true);
        DocumentNo := GenJournalLine."Document No.";

        LibraryERM.PostGeneralJnlLine(GenJournalLine);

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
        SalesHeader.Validate("Payment Discount %", 10);
        PurchaseHeader.Validate("Payment Discount %", 10);
        ServiceHeader.Validate("Payment Discount %", 10);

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
        FirstContextID := PaymentDiscountContextMgt.CreateContext(
            GLSetup, PaymentDiscountContext.Method::"Conditional Ledger", PaymentDiscountContext.Combination::" ");

        GLSetup."Pmt. Disc. Excl. VAT" := true;
        SecondContextID := PaymentDiscountContextMgt.CreateContext(
            GLSetup, PaymentDiscountContext.Method::"Deduct on Invoice Lines", PaymentDiscountContext.Combination::"Line * Invoice * Payment");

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
        ContextID := PaymentDiscountContextMgt.CreateContext(
            GLSetup, PaymentDiscountContext.Method::"Conditional Ledger", PaymentDiscountContext.Combination::" ");
        Commit();

        PaymentDiscountContext.Get(ContextID);
        PaymentDiscountContext.Method := PaymentDiscountContext.Method::"Conditional Document";
        asserterror PaymentDiscountContext.Modify(false);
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
        ContextID := PaymentDiscountContextMgt.CreateContext(
            GLSetup, PaymentDiscountContext.Method::"Conditional Ledger", PaymentDiscountContext.Combination::" ");
        NewContextID := CreateGuid();
        Commit();

        PaymentDiscountContext.Get(ContextID);
        asserterror PaymentDiscountContext.Rename(NewContextID);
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
        asserterror PaymentDiscountContextMgt.ApplyToSetup(CreateGuid(), GLSetup);
        Assert.ExpectedError('Complete the document context initialization or migration');
    end;

    [Test]
    procedure InvoiceLineDiscountContextRequiresCombination()
    var
        GLSetup: Record "General Ledger Setup";
        PaymentDiscountContext: Record "Payment Discount Context";
        PaymentDiscountContextMgt: Codeunit "Payment Discount Context Mgt.";
    begin
        asserterror PaymentDiscountContextMgt.CreateContext(
            GLSetup, PaymentDiscountContext.Method::"Deduct on Invoice Lines", PaymentDiscountContext.Combination::" ");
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
        PaymentDiscountContextMgt.InitializeSalesHeader(SalesHeader, GLSetup);
        PaymentDiscountContextMgt.InitializePurchaseHeader(PurchaseHeader, GLSetup);
        PaymentDiscountContextMgt.InitializeServiceHeader(ServiceHeader, GLSetup);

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
        SalesHeader."Payment Discount %" := 3;
        SalesHeader."VAT Base Discount %" := 1;
        GLSetup."VAT Tolerance %" := 2;
        PaymentDiscountContextMgt.InitializeSalesHeader(
            SalesHeader, GLSetup, "Payment Discount Method"::"Conditional Ledger", "Discount Combination"::" ");
        ContextID := SalesHeader."Payment Discount Context ID";

        GLSetup."VAT Tolerance %" := 5;
        PaymentDiscountContextMgt.InitializeSalesHeader(
            SalesHeader, GLSetup, "Payment Discount Method"::"Deduct on Invoice Lines", "Discount Combination"::"Line + Invoice + Payment");
        PaymentDiscountContextMgt.ApplySalesHeaderToSetup(SalesHeader, GLSetup);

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
        PurchaseHeader."Payment Discount %" := 3;
        PurchaseHeader."VAT Base Discount %" := 1;
        GLSetup."VAT Tolerance %" := 2;
        PaymentDiscountContextMgt.InitializePurchaseHeader(
            PurchaseHeader, GLSetup, "Payment Discount Method"::"Conditional Document", "Discount Combination"::" ");
        ContextID := PurchaseHeader."Payment Discount Context ID";

        GLSetup."VAT Tolerance %" := 5;
        PaymentDiscountContextMgt.InitializePurchaseHeader(
            PurchaseHeader, GLSetup, "Payment Discount Method"::"Conditional Ledger", "Discount Combination"::"Line + Invoice + Payment");
        PaymentDiscountContextMgt.ApplyPurchaseHeaderToSetup(PurchaseHeader, GLSetup);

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
        ServiceHeader."Payment Discount %" := 3;
        ServiceHeader."VAT Base Discount %" := 1;
        GLSetup."VAT Tolerance %" := 2;
        PaymentDiscountContextMgt.InitializeServiceHeader(
            ServiceHeader, GLSetup, "Payment Discount Method"::"Conditional Ledger", "Discount Combination"::" ");
        ContextID := ServiceHeader."Payment Discount Context ID";

        GLSetup."VAT Tolerance %" := 5;
        PaymentDiscountContextMgt.InitializeServiceHeader(
            ServiceHeader, GLSetup, "Payment Discount Method"::"Conditional Document", "Discount Combination"::"Line + Invoice + Payment");
        PaymentDiscountContextMgt.ApplyServiceHeaderToSetup(ServiceHeader, GLSetup);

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
        GLSetup."VAT Tolerance %" := 2;
        PaymentDiscountContextMgt.InitializeSalesHeader(
            SalesHeader, GLSetup, "Payment Discount Method"::"Conditional Ledger", "Discount Combination"::" ");
        TransferredSalesHeader.TransferFields(SalesHeader);
        TransferredSalesHeader."No." := NewDocumentNo();
        GLSetup."VAT Tolerance %" := 5;
        PaymentDiscountContextMgt.InitializeSalesHeader(
            TransferredSalesHeader, GLSetup, "Payment Discount Method"::"Conditional Document", "Discount Combination"::" ");
        TransferredSalesHeader.Insert(false);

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
        SalesHeader."No." := NewDocumentNo();
        PurchaseHeader."No." := NewDocumentNo();
        ServiceHeader."No." := NewDocumentNo();
        PaymentDiscountContextMgt.InitializeSalesHeader(
            SalesHeader, GLSetup, "Payment Discount Method"::"Conditional Ledger", "Discount Combination"::" ");
        PaymentDiscountContextMgt.InitializePurchaseHeader(
            PurchaseHeader, GLSetup, "Payment Discount Method"::"Conditional Ledger", "Discount Combination"::" ");
        PaymentDiscountContextMgt.InitializeServiceHeader(
            ServiceHeader, GLSetup, "Payment Discount Method"::"Conditional Ledger", "Discount Combination"::" ");
        ReplacementContextID := PaymentDiscountContextMgt.CreateContext(
            GLSetup, "Payment Discount Method"::"Conditional Document", "Discount Combination"::" ");
        SalesHeader.Insert(false);
        PurchaseHeader.Insert(false);
        ServiceHeader.Insert(false);
        Commit();

        SalesHeader.Get(SalesHeader."Document Type", SalesHeader."No.");
        asserterror SalesHeader.Validate("Payment Discount Context ID", ReplacementContextID);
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
        SalesHeader."No." := NewDocumentNo();
        SalesHeader.Insert(false);
        StaleSalesHeader := SalesHeader;
        PaymentDiscountContextMgt.InitializeSalesHeader(
            SalesHeader, GLSetup, "Payment Discount Method"::"Conditional Ledger", "Discount Combination"::" ");
        SalesHeader.Modify(false);
        Commit();

        asserterror StaleSalesHeader.Modify(false);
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
        asserterror PaymentDiscountContextMgt.ApplySalesHeaderToSetup(SalesHeader, GLSetup);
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
        ContextID := PaymentDiscountContextMgt.CreateContext(
            GLSetup, "Payment Discount Method"::"Conditional Ledger", "Discount Combination"::" ");
        Commit();

        PaymentDiscountContext.Get(ContextID);
        asserterror PaymentDiscountContext.Delete(false);
        Assert.ExpectedError('cannot be changed');
        Assert.IsTrue(PaymentDiscountContext.Get(ContextID), 'A captured context must remain available to every document referencing it.');
    end;

    [Test]
    procedure SalesCopyPreservesEquivalentTargetContext()
    begin
        VerifySalesCopyContext(false, false, false);
    end;

    [Test]
    procedure PurchaseCopyPreservesEquivalentTargetContext()
    begin
        VerifyPurchaseCopyContext(false, false, false);
    end;

    [Test]
    procedure SalesCopyContextMismatchRequiresExplicitRecalculation()
    begin
        VerifySalesCopyContext(true, false, false);
    end;

    [Test]
    procedure PurchaseCopyContextMismatchRequiresExplicitRecalculation()
    begin
        VerifyPurchaseCopyContext(true, false, false);
    end;

    [Test]
    procedure CopyContextMismatchRejectsSystemCreatedLines()
    begin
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

        asserterror PaymentDiscountContextMgt.CheckCopyContext(DifferentMethodContextID, TargetContext.ID, false);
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
        GLSetup.Get();
        ChangeVATTolerance(GLSetup);
        ContextID := PaymentDiscountContextMgt.CreateLegacyContext(GLSetup);
        Commit();

        asserterror PaymentDiscountContextMgt.CheckCopyContext(ContextID, ContextID, true);
        Assert.ExpectedError('current payment discount setup differs');
        asserterror PaymentDiscountContextMgt.CheckCopyContext(ContextID, ContextID, false);
        Assert.ExpectedError('current payment discount setup differs');
    end;

    [Test]
    procedure CopyRequiresKnownSourceAndTargetContexts()
    var
        GLSetup: Record "General Ledger Setup";
        PaymentDiscountContextMgt: Codeunit "Payment Discount Context Mgt.";
        ContextID: Guid;
        EmptyContextID: Guid;
    begin
        GLSetup.Get();
        ContextID := PaymentDiscountContextMgt.CreateLegacyContext(GLSetup);
        Commit();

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
        VerifySalesCopyContext(false, false, true);
        VerifyPurchaseCopyContext(false, false, true);
    end;

    [Test]
    procedure ArchiveCopyRequiresExplicitContextRecalculation()
    begin
        VerifySalesCopyContext(true, false, true);
        VerifyPurchaseCopyContext(true, false, true);
    end;

    [Test]
    procedure ArchiveCopyRejectsUnrecalculatedSystemCreatedLines()
    begin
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

        ArchiveManagement.RestoreSalesDocument(SalesHeaderArchive);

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

        ServiceDocumentArchiveMgmt.RestoreServiceDocument(ServiceHeaderArchive);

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
    begin
        GLSetup.Get();
        ContextID := PaymentDiscountContextMgt.CreateLegacyContext(GLSetup);
        OtherContextID := PaymentDiscountContextMgt.CreateLegacyContext(GLSetup);
        SalesHeaderArchive."No." := NewDocumentNo();
        SalesHeaderArchive."Payment Discount Context ID" := ContextID;
        SalesHeaderArchive.Insert(false);
        PurchaseHeaderArchive."No." := NewDocumentNo();
        PurchaseHeaderArchive."Payment Discount Context ID" := ContextID;
        PurchaseHeaderArchive.Insert(false);
        ServiceHeaderArchive."No." := NewDocumentNo();
        ServiceHeaderArchive."Payment Discount Context ID" := ContextID;
        ServiceHeaderArchive.Insert(false);
        LegacySalesHeaderArchive."No." := NewDocumentNo();
        LegacySalesHeaderArchive.Insert(false);
        LegacyPurchaseHeaderArchive."No." := NewDocumentNo();
        LegacyPurchaseHeaderArchive.Insert(false);
        LegacyServiceHeaderArchive."No." := NewDocumentNo();
        LegacyServiceHeaderArchive.Insert(false);
        Commit();

        asserterror SalesHeaderArchive.Validate("Payment Discount Context ID", OtherContextID);
        Assert.ExpectedError('cannot be changed');
        SalesHeaderArchive."Payment Discount Context ID" := OtherContextID;
        asserterror SalesHeaderArchive.Rename(SalesHeaderArchive."Document Type", SalesHeaderArchive."No.", SalesHeaderArchive."Doc. No. Occurrence", 1);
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

        SalesHeaderArchive.Get(SalesHeaderArchive."Document Type", SalesHeaderArchive."No.", SalesHeaderArchive."Doc. No. Occurrence", 0);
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
    begin
        GLSetup.Get();
        SalesHeader."No." := NewDocumentNo();
        SalesHeader."Posting Description" := 'Existing target';
        PaymentDiscountContextMgt.InitializeSalesHeader(SalesHeader, GLSetup);
        ContextID := SalesHeader."Payment Discount Context ID";
        SalesHeader.Insert(false);
        SalesHeaderArchive."No." := SalesHeader."No.";
        SalesHeaderArchive."Version No." := 1;
        ChangeVATTolerance(GLSetup);
        SalesHeaderArchive."Payment Discount Context ID" := PaymentDiscountContextMgt.CreateLegacyContext(GLSetup);
        SalesHeaderArchive.Insert(false);
        SalesHeaderArchive."Version No." := 2;
        Clear(SalesHeaderArchive."Payment Discount Context ID");
        SalesHeaderArchive.Insert(false);
        Commit();

        asserterror ArchiveManagement.RestoreSalesDocument(SalesHeaderArchive);
        Assert.ExpectedError('Complete the document context initialization or migration');
        SalesHeaderArchive.Get(SalesHeader."Document Type", SalesHeader."No.", 0, 1);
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
        PaymentDiscountContextMgt.CheckRestoreContext(EmptyContextID, EmptyContextID);
        GLSetup.Get();
        ContextID := PaymentDiscountContextMgt.CreateLegacyContext(GLSetup);
        OtherContextID := PaymentDiscountContextMgt.CreateLegacyContext(GLSetup);
        PaymentDiscountContextMgt.CheckRestoreContext(ContextID, OtherContextID);
        ChangeVATTolerance(GLSetup);
        ContextID := PaymentDiscountContextMgt.CreateLegacyContext(GLSetup);
        Commit();

        asserterror PaymentDiscountContextMgt.CheckRestoreContext(ContextID, ContextID);
        Assert.ExpectedError('current payment discount setup differs');
    end;

    [Test]
    procedure DirectSalesPostingPreservesCapturedContext()
    begin
        VerifySalesPostingContext("Sales Document Type"::Invoice);
        VerifySalesPostingContext("Sales Document Type"::"Credit Memo");
    end;

    [Test]
    procedure PartialSalesOrderPostingRetainsOriginalContext()
    begin
        VerifySalesPostingContext("Sales Document Type"::Order);
    end;

    [Test]
    procedure PartialSalesReturnPostingRetainsOriginalContext()
    begin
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
        CreateSalesPostingDocument(SalesHeader, SalesLine, SalesHeader."Document Type"::Order, 2);
        GLSetup.Get();
        PaymentDiscountContextMgt.InitializeSalesHeader(SalesHeader, GLSetup);
        ContextID := SalesHeader."Payment Discount Context ID";
        SalesHeader.Modify(true);
        SalesLine.Validate("Qty. to Ship", 1);
        SalesLine.Modify(true);

        ShipmentNo := LibrarySales.PostSalesDocument(SalesHeader, true, false);

        SalesHeader.Get(SalesHeader."Document Type", SalesHeader."No.");
        SalesHeader.TestField("Payment Discount Context ID", ContextID);
        SalesLine.Get(SalesHeader."Document Type", SalesHeader."No.", SalesLine."Line No.");
        SalesLine.Validate("Qty. to Invoice", 1);
        SalesLine.Modify(true);
        InvoiceNo := LibrarySales.PostSalesDocument(SalesHeader, false, true);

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
        CreateSalesPostingDocument(SalesHeader, SalesLine, SalesHeader."Document Type"::Invoice, 1);
        GLSetup.Get();
        PaymentDiscountContextMgt.InitializeSalesHeader(SalesHeader, GLSetup);
        ContextID := SalesHeader."Payment Discount Context ID";
        SalesHeader.Modify(true);
        Commit();
        ChangeVATTolerance(GLSetup);
        GLSetup.Modify(true);

        asserterror LibrarySales.PostSalesDocument(SalesHeader, true, true);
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
        SalesHeader."Document Type" := SalesHeader."Document Type"::Invoice;
        SalesHeader."No." := NewDocumentNo();
        GLSetup.Get();
        PaymentDiscountContextMgt.InitializeSalesHeader(SalesHeader, GLSetup);
        SalesHeader.Insert(false);
        OtherContextID := PaymentDiscountContextMgt.CreateLegacyContext(GLSetup);
        Commit();

        asserterror PaymentDiscountContextMgt.CheckSalesPostingContext(SalesHeader, OtherContextID);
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
        CreateSalesPostingDocument(SalesHeader, SalesLine, SalesHeader."Document Type"::Invoice, 1);

        PostedDocumentNo := LibrarySales.PostSalesDocument(SalesHeader, true, true);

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
    begin
        GLSetup.Get();
        ContextID := PaymentDiscountContextMgt.CreateLegacyContext(GLSetup);
        OtherContextID := PaymentDiscountContextMgt.CreateLegacyContext(GLSetup);
        SalesInvoiceHeader."No." := NewDocumentNo();
        SalesInvoiceHeader."Payment Discount Context ID" := ContextID;
        SalesInvoiceHeader.Insert(false);
        SalesShipmentHeader."No." := NewDocumentNo();
        SalesShipmentHeader."Payment Discount Context ID" := ContextID;
        SalesShipmentHeader.Insert(false);
        SalesCrMemoHeader."No." := NewDocumentNo();
        SalesCrMemoHeader."Payment Discount Context ID" := ContextID;
        SalesCrMemoHeader.Insert(false);
        ReturnReceiptHeader."No." := NewDocumentNo();
        ReturnReceiptHeader."Payment Discount Context ID" := ContextID;
        ReturnReceiptHeader.Insert(false);
        LegacySalesInvoiceHeader."No." := NewDocumentNo();
        LegacySalesInvoiceHeader.Insert(false);
        LegacySalesShipmentHeader."No." := NewDocumentNo();
        LegacySalesShipmentHeader.Insert(false);
        LegacySalesCrMemoHeader."No." := NewDocumentNo();
        LegacySalesCrMemoHeader.Insert(false);
        LegacyReturnReceiptHeader."No." := NewDocumentNo();
        LegacyReturnReceiptHeader.Insert(false);
        Commit();

        asserterror SalesInvoiceHeader.Validate("Payment Discount Context ID", OtherContextID);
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
        CreateSalesPostingDocument(SalesHeader, SalesLine, SalesHeader."Document Type"::Invoice, 1);
        GLSetup.Get();
        PaymentDiscountContextMgt.InitializeSalesHeader(SalesHeader, GLSetup);
        SalesHeader.Modify(true);
        PostedDocumentNo := LibrarySales.PostSalesDocument(SalesHeader, true, true);
        LibrarySales.CreateSalesHeader(ToSalesHeader, ToSalesHeader."Document Type"::Invoice, SalesHeader."Sell-to Customer No.");
        ToSalesLine."Document Type" := ToSalesHeader."Document Type";
        ToSalesLine."Document No." := ToSalesHeader."No.";
        ToSalesLine."Line No." := 10000;
        ToSalesLine.Description := 'Existing target line';
        ToSalesLine.Insert(false);
        Commit();

        CopyDocumentMgt.SetProperties(true, true, false, false, true, false, false);
        asserterror CopyDocumentMgt.CopySalesDoc("Sales Document Type From"::"Posted Invoice", PostedDocumentNo, ToSalesHeader);
        Assert.ExpectedError('historical-source calculation path is integrated');

        ToSalesHeader.Get(ToSalesHeader."Document Type", ToSalesHeader."No.");
        Assert.IsTrue(IsNullGuid(ToSalesHeader."Payment Discount Context ID"), 'Copying must not initialize a legacy target implicitly.');
        ToSalesLine.Get(ToSalesHeader."Document Type", ToSalesHeader."No.", 10000);
        ToSalesLine.TestField(Description, 'Existing target line');
    end;

    [Test]
    procedure DirectPurchasePostingPreservesCapturedContext()
    begin
        VerifyPurchasePostingContext("Purchase Document Type"::Invoice);
        VerifyPurchasePostingContext("Purchase Document Type"::"Credit Memo");
    end;

    [Test]
    procedure PartialPurchaseOrderPostingRetainsOriginalContext()
    begin
        VerifyPurchasePostingContext("Purchase Document Type"::Order);
    end;

    [Test]
    procedure PartialPurchaseReturnPostingRetainsOriginalContext()
    begin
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
        CreatePurchasePostingDocument(PurchaseHeader, PurchaseLine, PurchaseHeader."Document Type"::Order, 2);
        GLSetup.Get();
        PaymentDiscountContextMgt.InitializePurchaseHeader(PurchaseHeader, GLSetup);
        ContextID := PurchaseHeader."Payment Discount Context ID";
        PurchaseHeader.Modify(true);
        PurchaseLine.Validate("Qty. to Receive", 1);
        PurchaseLine.Modify(true);

        ReceiptNo := LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, false);

        PurchaseHeader.Get(PurchaseHeader."Document Type", PurchaseHeader."No.");
        PurchaseHeader.TestField("Payment Discount Context ID", ContextID);
        PurchaseLine.Get(PurchaseHeader."Document Type", PurchaseHeader."No.", PurchaseLine."Line No.");
        PurchaseLine.Validate("Qty. to Invoice", 1);
        PurchaseLine.Modify(true);
        InvoiceNo := LibraryPurchase.PostPurchaseDocument(PurchaseHeader, false, true);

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
        CreatePurchasePostingDocument(PurchaseHeader, PurchaseLine, PurchaseHeader."Document Type"::Invoice, 1);
        GLSetup.Get();
        PaymentDiscountContextMgt.InitializePurchaseHeader(PurchaseHeader, GLSetup);
        ContextID := PurchaseHeader."Payment Discount Context ID";
        PurchaseHeader.Modify(true);
        Commit();
        ChangeVATTolerance(GLSetup);
        GLSetup.Modify(true);

        asserterror LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, true);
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
        PurchaseHeader."Document Type" := PurchaseHeader."Document Type"::Invoice;
        PurchaseHeader."No." := NewDocumentNo();
        GLSetup.Get();
        PaymentDiscountContextMgt.InitializePurchaseHeader(PurchaseHeader, GLSetup);
        PurchaseHeader.Insert(false);
        OtherContextID := PaymentDiscountContextMgt.CreateLegacyContext(GLSetup);
        Commit();

        asserterror PaymentDiscountContextMgt.CheckPurchasePostingContext(PurchaseHeader, OtherContextID);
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
        CreatePurchasePostingDocument(PurchaseHeader, PurchaseLine, PurchaseHeader."Document Type"::Invoice, 1);
        StalePurchaseHeader := PurchaseHeader;
        GLSetup.Get();
        PaymentDiscountContextMgt.InitializePurchaseHeader(PurchaseHeader, GLSetup);
        ContextID := PurchaseHeader."Payment Discount Context ID";
        PurchaseHeader.Modify(true);
        Commit();

        asserterror LibraryPurchase.PostPurchaseDocument(StalePurchaseHeader, true, true);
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
        CreatePurchasePostingDocument(PurchaseHeader, PurchaseLine, PurchaseHeader."Document Type"::Invoice, 1);

        PostedDocumentNo := LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, true);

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
    begin
        GLSetup.Get();
        ContextID := PaymentDiscountContextMgt.CreateLegacyContext(GLSetup);
        OtherContextID := PaymentDiscountContextMgt.CreateLegacyContext(GLSetup);
        PurchInvHeader."No." := NewDocumentNo();
        PurchInvHeader."Payment Discount Context ID" := ContextID;
        PurchInvHeader.Insert(false);
        PurchRcptHeader."No." := NewDocumentNo();
        PurchRcptHeader."Payment Discount Context ID" := ContextID;
        PurchRcptHeader.Insert(false);
        PurchCrMemoHeader."No." := NewDocumentNo();
        PurchCrMemoHeader."Payment Discount Context ID" := ContextID;
        PurchCrMemoHeader.Insert(false);
        ReturnShipmentHeader."No." := NewDocumentNo();
        ReturnShipmentHeader."Payment Discount Context ID" := ContextID;
        ReturnShipmentHeader.Insert(false);
        LegacyPurchInvHeader."No." := NewDocumentNo();
        LegacyPurchInvHeader.Insert(false);
        LegacyPurchRcptHeader."No." := NewDocumentNo();
        LegacyPurchRcptHeader.Insert(false);
        LegacyPurchCrMemoHeader."No." := NewDocumentNo();
        LegacyPurchCrMemoHeader.Insert(false);
        LegacyReturnShipmentHeader."No." := NewDocumentNo();
        LegacyReturnShipmentHeader.Insert(false);
        Commit();

        asserterror PurchInvHeader.Validate("Payment Discount Context ID", OtherContextID);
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
        CreatePurchasePostingDocument(PurchaseHeader, PurchaseLine, PurchaseHeader."Document Type"::Invoice, 1);
        GLSetup.Get();
        PaymentDiscountContextMgt.InitializePurchaseHeader(PurchaseHeader, GLSetup);
        PurchaseHeader.Modify(true);
        PostedDocumentNo := LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, true);
        LibraryPurchase.CreatePurchHeader(ToPurchaseHeader, ToPurchaseHeader."Document Type"::Invoice, PurchaseHeader."Buy-from Vendor No.");
        ToPurchaseLine."Document Type" := ToPurchaseHeader."Document Type";
        ToPurchaseLine."Document No." := ToPurchaseHeader."No.";
        ToPurchaseLine."Line No." := 10000;
        ToPurchaseLine.Description := 'Existing target line';
        ToPurchaseLine.Insert(false);
        Commit();

        CopyDocumentMgt.SetProperties(true, true, false, false, true, false, false);
        asserterror CopyDocumentMgt.CopyPurchDoc("Purchase Document Type From"::"Posted Invoice", PostedDocumentNo, ToPurchaseHeader);
        Assert.ExpectedError('historical-source calculation path is integrated');

        ToPurchaseHeader.Get(ToPurchaseHeader."Document Type", ToPurchaseHeader."No.");
        Assert.IsTrue(IsNullGuid(ToPurchaseHeader."Payment Discount Context ID"), 'Copying must not initialize a legacy target implicitly.');
        ToPurchaseLine.Get(ToPurchaseHeader."Document Type", ToPurchaseHeader."No.", 10000);
        ToPurchaseLine.TestField(Description, 'Existing target line');
    end;

    [Test]
    procedure DirectServicePostingPreservesCapturedContext()
    begin
        VerifyServicePostingContext("Service Document Type"::Invoice);
        VerifyServicePostingContext("Service Document Type"::"Credit Memo");
    end;

    [Test]
    procedure PartialServiceOrderPostingRetainsOriginalContext()
    begin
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
        CreateServicePostingDocument(ServiceHeader, ServiceLine, ServiceHeader."Document Type"::Order, 2);
        GLSetup.Get();
        PaymentDiscountContextMgt.InitializeServiceHeader(ServiceHeader, GLSetup);
        ContextID := ServiceHeader."Payment Discount Context ID";
        ServiceHeader.Modify(true);
        ServiceLine.Validate("Qty. to Ship", 1);
        ServiceLine.Modify(true);

        LibraryService.PostServiceOrder(ServiceHeader, true, false, false);
        ShipmentNo := ServiceHeader."Last Shipping No.";

        ServiceHeader.Get(ServiceHeader."Document Type", ServiceHeader."No.");
        ServiceHeader.TestField("Payment Discount Context ID", ContextID);
        ServiceLine.Get(ServiceHeader."Document Type", ServiceHeader."No.", ServiceLine."Line No.");
        ServiceLine.Validate("Qty. to Invoice", 1);
        ServiceLine.Modify(true);
        LibraryService.PostServiceOrder(ServiceHeader, false, false, true);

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
        CreateServicePostingDocument(ServiceHeader, ServiceLine, ServiceHeader."Document Type"::Order, 2);
        GLSetup.Get();
        PaymentDiscountContextMgt.InitializeServiceHeader(ServiceHeader, GLSetup);
        ContextID := ServiceHeader."Payment Discount Context ID";
        ServiceHeader.Modify(true);
        ServiceLine.Validate("Qty. to Ship", 1);
        ServiceLine.Validate("Qty. to Consume", 1);
        ServiceLine.Modify(true);

        LibraryService.PostServiceOrder(ServiceHeader, true, true, false);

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
        CreateServicePostingDocument(ServiceHeader, ServiceLine, ServiceHeader."Document Type"::Invoice, 1);
        GLSetup.Get();
        PaymentDiscountContextMgt.InitializeServiceHeader(ServiceHeader, GLSetup);
        ContextID := ServiceHeader."Payment Discount Context ID";
        ServiceHeader.Modify(true);
        Commit();
        ChangeVATTolerance(GLSetup);
        GLSetup.Modify(true);

        asserterror LibraryService.PostServiceOrder(ServiceHeader, true, false, true);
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
        ServiceHeader."Document Type" := ServiceHeader."Document Type"::Invoice;
        ServiceHeader."No." := NewDocumentNo();
        GLSetup.Get();
        PaymentDiscountContextMgt.InitializeServiceHeader(ServiceHeader, GLSetup);
        ServiceHeader.Insert(false);
        OtherContextID := PaymentDiscountContextMgt.CreateLegacyContext(GLSetup);
        Commit();

        asserterror PaymentDiscountContextMgt.CheckServicePostingContext(ServiceHeader, OtherContextID);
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
        CreateServicePostingDocument(ServiceHeader, ServiceLine, ServiceHeader."Document Type"::Invoice, 1);
        StaleServiceHeader := ServiceHeader;
        GLSetup.Get();
        PaymentDiscountContextMgt.InitializeServiceHeader(ServiceHeader, GLSetup);
        ContextID := ServiceHeader."Payment Discount Context ID";
        ServiceHeader.Modify(true);
        Commit();
        Ship := true;
        Invoice := true;

        asserterror ServicePost.PostWithLines(StaleServiceHeader, TempServiceLine, Ship, Consume, Invoice);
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
        ServiceHeader."Document Type" := ServiceHeader."Document Type"::Invoice;
        ServiceHeader."No." := NewDocumentNo();
        GLSetup.Get();
        PaymentDiscountContextMgt.InitializeServiceHeader(ServiceHeader, GLSetup);
        ServiceHeader.Insert(false);
        OtherContextID := PaymentDiscountContextMgt.CreateLegacyContext(GLSetup);
        TempServiceHeader := ServiceHeader;
        PaymentDiscountContextMgt.CheckServicePostingContext(TempServiceHeader, ServiceHeader."Payment Discount Context ID");
        Commit();

        TempServiceHeader."Payment Discount Context ID" := OtherContextID;
        asserterror PaymentDiscountContextMgt.CheckServicePostingContext(TempServiceHeader, OtherContextID);
        Assert.ExpectedError('cannot be changed');
    end;

    [Test]
    procedure ServicePostingDoesNotInitializeLegacyContext()
    var
        ServiceHeader: Record "Service Header";
        ServiceLine: Record "Service Line";
        ServiceInvoiceHeader: Record "Service Invoice Header";
    begin
        CreateServicePostingDocument(ServiceHeader, ServiceLine, ServiceHeader."Document Type"::Invoice, 1);

        LibraryService.PostServiceOrder(ServiceHeader, true, false, true);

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
    begin
        GLSetup.Get();
        ContextID := PaymentDiscountContextMgt.CreateLegacyContext(GLSetup);
        OtherContextID := PaymentDiscountContextMgt.CreateLegacyContext(GLSetup);
        ServiceInvoiceHeader."No." := NewDocumentNo();
        ServiceInvoiceHeader."Payment Discount Context ID" := ContextID;
        ServiceInvoiceHeader.Insert(false);
        ServiceShipmentHeader."No." := NewDocumentNo();
        ServiceShipmentHeader."Payment Discount Context ID" := ContextID;
        ServiceShipmentHeader.Insert(false);
        ServiceCrMemoHeader."No." := NewDocumentNo();
        ServiceCrMemoHeader."Payment Discount Context ID" := ContextID;
        ServiceCrMemoHeader.Insert(false);
        LegacyServiceInvoiceHeader."No." := NewDocumentNo();
        LegacyServiceInvoiceHeader.Insert(false);
        LegacyServiceShipmentHeader."No." := NewDocumentNo();
        LegacyServiceShipmentHeader.Insert(false);
        LegacyServiceCrMemoHeader."No." := NewDocumentNo();
        LegacyServiceCrMemoHeader.Insert(false);
        Commit();

        asserterror ServiceInvoiceHeader.Validate("Payment Discount Context ID", OtherContextID);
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

        LibraryService.PostServiceOrder(ServiceHeader, true, false, true);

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

        LibraryService.PostServiceOrder(ServiceHeader, true, false, true);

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

        PostedDocumentNo := LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, true);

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

        SecondPostedDocumentNo := LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, true);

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

        PostedDocumentNo := LibrarySales.PostSalesDocument(SalesHeader, true, true);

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

        SecondPostedDocumentNo := LibrarySales.PostSalesDocument(SalesHeader, true, true);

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
            ToSalesLine."Document Type" := ToSalesHeader."Document Type";
            ToSalesLine."Document No." := ToSalesHeader."No.";
            ToSalesLine."Line No." := 10000;
            ToSalesLine.Description := 'Existing target line';
            ToSalesLine.Insert(false);
        end;
        Commit();

        CopyDocumentMgt.SetProperties(true, false, false, false, true, false, false);
        if DifferentContext then begin
            asserterror CopyDocumentMgt.CopySalesDoc(FromDocType, FromSalesHeader."No.", ToSalesHeader);
            Assert.ExpectedError('incompatible payment discount contexts');
            ToSalesHeader.Get(ToSalesHeader."Document Type", ToSalesHeader."No.");
            ToSalesHeader.TestField("Payment Discount Context ID", ContextID);
            ToSalesLine.Get(ToSalesHeader."Document Type", ToSalesHeader."No.", 10000);
            ToSalesLine.TestField(Description, 'Existing target line');
            ToSalesLine.Delete(false);
            CopyDocumentMgt.SetProperties(true, true, false, false, true, false, false);
        end;

        if SystemCreatedLine then begin
            asserterror CopyDocumentMgt.CopySalesDoc(FromDocType, FromSalesHeader."No.", ToSalesHeader);
            Assert.ExpectedError('system-created lines that cannot be recalculated');
            exit;
        end;

        CopyDocumentMgt.CopySalesDoc(FromDocType, FromSalesHeader."No.", ToSalesHeader);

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
            ToPurchaseLine."Document Type" := ToPurchaseHeader."Document Type";
            ToPurchaseLine."Document No." := ToPurchaseHeader."No.";
            ToPurchaseLine."Line No." := 10000;
            ToPurchaseLine.Description := 'Existing target line';
            ToPurchaseLine.Insert(false);
        end;
        Commit();

        CopyDocumentMgt.SetProperties(true, false, false, false, true, false, false);
        if DifferentContext then begin
            asserterror CopyDocumentMgt.CopyPurchDoc(FromDocType, FromPurchaseHeader."No.", ToPurchaseHeader);
            Assert.ExpectedError('incompatible payment discount contexts');
            ToPurchaseHeader.Get(ToPurchaseHeader."Document Type", ToPurchaseHeader."No.");
            ToPurchaseHeader.TestField("Payment Discount Context ID", ContextID);
            ToPurchaseLine.Get(ToPurchaseHeader."Document Type", ToPurchaseHeader."No.", 10000);
            ToPurchaseLine.TestField(Description, 'Existing target line');
            ToPurchaseLine.Delete(false);
            CopyDocumentMgt.SetProperties(true, true, false, false, true, false, false);
        end;

        if SystemCreatedLine then begin
            asserterror CopyDocumentMgt.CopyPurchDoc(FromDocType, FromPurchaseHeader."No.", ToPurchaseHeader);
            Assert.ExpectedError('system-created lines that cannot be recalculated');
            exit;
        end;

        CopyDocumentMgt.CopyPurchDoc(FromDocType, FromPurchaseHeader."No.", ToPurchaseHeader);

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
