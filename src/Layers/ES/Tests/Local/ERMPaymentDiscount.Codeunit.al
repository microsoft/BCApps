codeunit 144076 "ERM Payment Discount"
{
    // // [FEATURE] [Discount]
    //
    // 1. Test to verify Payment Discount Amount on Sales Document - Test report on Sales Order.
    // 2. Test to verify Payment Discount Amount on Sales Invoice Statistics Page.
    // 3. Test to verify Payment Discount Amount on Sales Document - Test report on Sales Invoice.
    // 4. Test to verify Purchase Amount (Actual) on Item Ledger Entry after posting Purchase Order without Payment Discount.
    // 5. Test to verify Purchase Amount (Actual) on Item Ledger Entry after posting Purchase Order without Invoice Discount.
    // 6. Test to verify Purchase Amount (Actual) on Item Ledger Entry after posting Purchase Order with Invoice Discount and Payment Discount.
    // 7. Test to verify Purchase Amount (Actual) on Item Ledger Entry after posting Purchase Order With Line Discount.
    // 8. Test to verify Purchase Amount (Actual) on Value Entry after posting Purchase Order With Payment Discount.
    // 9. Test to verify Purchase Amount (Actual) on Item Ledger Entry after posting Purchase Return Order.
    // 10. Test to verify Purchase Amount (Actual) on Value Entry after posting Purchase Credit Memo.
    // 11. Test to verify Purchase Amount (Actual) on Item Ledger Entry after posting Purchase Order.
    // 12. Test to verify Purchase Amount (Actual) on Value Entry after posting Purchase Invoice.
    // 13. Test to verify Payment Discount Amount on Sales Document - Test report on Sales Credit Memo.
    // 14. Test to verify Payment Discount Amount on Purchase Document - Test report on Purchase Invoice.
    // 15. Test to verify Payment Discount Amount on Purchase Document - Test report on Purchase Credit Memo.
    // 16. Test to verify Payment Discount Amount on Service Statistics Page.
    // 17. Test to verify Payment Discount Amount on Service Credit Memo Statistics Page.
    //
    // Covers Test Cases for WI - 351154.
    // -----------------------------------------------------------
    // Test Function Name                                  TFS ID
    // -----------------------------------------------------------
    // PaymentDiscountOnSalesOrderTestReport                152938
    // PaymentDiscountOnSalesInvoiceStatistics       152939,206395
    // PaymentDiscountOnSalesInvoiceTestReport       154763,206395
    // PurchaseAmountActualOnILEWithoutPaymentDiscount      155431
    // PurchaseAmountActualOnILEWithoutInvoiceDiscount      155432
    // PurchaseAmountActualOnILEWithInvoiceDiscount         155433
    // PurchaseAmountActualOnILEWithLineDiscount            155434
    // PurchaseAmountActualOnValeEntryWithPmtDiscount       155435
    //
    // Covers Test Cases for WI - 351155.
    // -----------------------------------------------------------
    // Test Function Name                                  TFS ID
    // -----------------------------------------------------------
    // PurchaseAmountActualOnILEPostedReturnOrder           169349
    // PurchaseAmountActualOnValueEntryPostedCreditMemo     169350
    // PurchaseAmountActualOnILEPostedPurchaseOrder         169351
    // PurchaseAmountActualOnValueEntryPostedPurchInv       169353
    // PaymentDiscountOnSalesCreditMemoTestReport           206396
    // PaymentDiscountOnPurchaseInvoiceTestReport           206393
    // PaymentDiscountOnPurchaseCreditMemoTestReport        206394
    // PaymentDiscountOnServiceInvoiceStatistics            206397
    // PaymentDiscountOnServiceCreditMemoStatistics         206398

    Subtype = Test;
    TestPermissions = Disabled;

    trigger OnRun()
    begin
    end;

    var
        Assert: Codeunit Assert;
        LibraryERM: Codeunit "Library - ERM";
        LibraryInventory: Codeunit "Library - Inventory";
        LibraryPurchase: Codeunit "Library - Purchase";
        LibraryReportDataset: Codeunit "Library - Report Dataset";
        LibrarySales: Codeunit "Library - Sales";
        LibraryService: Codeunit "Library - Service";
        LibraryUtility: Codeunit "Library - Utility";
        LibraryVariableStorage: Codeunit "Library - Variable Storage";
        LibrarySetupStorage: Codeunit "Library - Setup Storage";
        LibraryRandom: Codeunit "Library - Random";
        LibraryPriceCalculation: Codeunit "Library - Price Calculation";
        AmountMustMatchMsg: Label 'Amount must match.';
        SalesLinePmtDiscGivenAmountCap: Label 'SalesLine__Pmt__Disc__Given_Amount_';
        SumPmtDiscRcdAmountCap: Label 'SumPmtDiscRcdAmount';
        IsInitialize: Boolean;

    [Test]
    procedure CopyContextCompatibilityIncludesOriginalESOptions()
    var
        GLSetup: Record "General Ledger Setup";
        PaymentDiscountContextMgt: Codeunit "Payment Discount Context Mgt.";
        TargetContextID: Guid;
        DifferentTypeContextID: Guid;
        DifferentFormulaContextID: Guid;
    begin
        // [SCENARIO] Copy compatibility includes the original Spanish discount type and formula, not just the shared method.
        // [GIVEN] Source contexts differ from the target only in the captured Spanish discount type or calculation formula.
        GLSetup."Payment Discount Type" := GLSetup."Payment Discount Type"::"Full Amount";
        TargetContextID := PaymentDiscountContextMgt.CreateContext(
            GLSetup, "Payment Discount Method"::"Conditional Ledger", "Discount Combination"::" ");
        GLSetup."Payment Discount Type" := GLSetup."Payment Discount Type"::"Pmt. Disc. Excl. VAT";
        DifferentTypeContextID := PaymentDiscountContextMgt.CreateContext(
            GLSetup, "Payment Discount Method"::"Conditional Ledger", "Discount Combination"::" ");
        GLSetup."Payment Discount Type" := GLSetup."Payment Discount Type"::"Full Amount";
        GLSetup."Discount Calculation" := GLSetup."Discount Calculation"::"Line Disc. + Inv. Disc. * Payment Disc.";
        DifferentFormulaContextID := PaymentDiscountContextMgt.CreateContext(
            GLSetup, "Payment Discount Method"::"Conditional Ledger", "Discount Combination"::" ");
        Commit();

        // [WHEN] Copy compatibility is checked without recalculation for each differing Spanish option.
        asserterror PaymentDiscountContextMgt.CheckCopyContext(DifferentTypeContextID, TargetContextID, false);

        // [THEN] Both differences are rejected as incompatible payment discount contexts.
        Assert.ExpectedError('incompatible payment discount contexts');
        asserterror PaymentDiscountContextMgt.CheckCopyContext(DifferentFormulaContextID, TargetContextID, false);
        Assert.ExpectedError('incompatible payment discount contexts');
    end;

    [Test]
    procedure LegacyESConditionalContextsPreserveIndependentSetup()
    var
        GLSetup: Record "General Ledger Setup";
    begin
        // [SCENARIO] Legacy Spanish conditional modes retain their original options independently of the shared VAT flags.
        // [GIVEN] VAT exclusion and adjustment are both enabled, with full-amount, VAT-exclusive and adjustment modes.
        GLSetup."Pmt. Disc. Excl. VAT" := true;
        GLSetup."Adjust for Payment Disc." := true;
        GLSetup."VAT Tolerance %" := 2;
        GLSetup."Discount Calculation" := GLSetup."Discount Calculation"::"Line Disc. + Inv. Disc. * Payment Disc.";
        GLSetup."Payment Discount Type" := GLSetup."Payment Discount Type"::"Full Amount";

        // [WHEN] Each legacy setup is captured through document initialization and applied back to setup.
        // [THEN] Conditional-ledger contexts preserve the original Spanish formula and independent VAT settings.
        VerifyLegacyESContext(GLSetup, "Payment Discount Method"::"Conditional Ledger", "Discount Combination"::"Line + Invoice * Payment");
        GLSetup."Payment Discount Type" := GLSetup."Payment Discount Type"::"Pmt. Disc. Excl. VAT";
        VerifyLegacyESContext(GLSetup, "Payment Discount Method"::"Conditional Ledger", "Discount Combination"::"Line + Invoice * Payment");
        GLSetup."Payment Discount Type" := GLSetup."Payment Discount Type"::"Adjust for Payment Disc.";
        GLSetup."Discount Calculation" := GLSetup."Discount Calculation"::" ";
        VerifyLegacyESContext(GLSetup, "Payment Discount Method"::"Conditional Ledger", "Discount Combination"::" ");
    end;

    [Test]
    procedure LegacyESLineContextsMapEachCombination()
    var
        GLSetup: Record "General Ledger Setup";
    begin
        // [SCENARIO] Every Spanish invoice-line discount formula maps to its corresponding shared discount combination.
        // [GIVEN] Invoice-line payment discounts are enabled with each of the four Spanish formulas.
        GLSetup."Payment Discount Type" := GLSetup."Payment Discount Type"::"Calc. Pmt. Disc. on Lines";
        GLSetup."Discount Calculation" := GLSetup."Discount Calculation"::"Line Disc. + Inv. Disc. + Payment Disc.";

        // [WHEN] Each legacy setup is captured through document initialization and applied back to setup.
        // [THEN] The shared method deducts on invoice lines and the mapped combination preserves the original formula.
        VerifyLegacyESContext(GLSetup, "Payment Discount Method"::"Deduct on Invoice Lines", "Discount Combination"::"Line + Invoice + Payment");
        GLSetup."Discount Calculation" := GLSetup."Discount Calculation"::"Line Disc. + Inv. Disc. * Payment Disc.";
        VerifyLegacyESContext(GLSetup, "Payment Discount Method"::"Deduct on Invoice Lines", "Discount Combination"::"Line + Invoice * Payment");
        GLSetup."Discount Calculation" := GLSetup."Discount Calculation"::"Line Disc. * Inv. Disc. + Payment Disc.";
        VerifyLegacyESContext(GLSetup, "Payment Discount Method"::"Deduct on Invoice Lines", "Discount Combination"::"Line * Invoice + Payment");
        GLSetup."Discount Calculation" := GLSetup."Discount Calculation"::"Line Disc. * Inv. Disc. * Payment Disc.";
        VerifyLegacyESContext(GLSetup, "Payment Discount Method"::"Deduct on Invoice Lines", "Discount Combination"::"Line * Invoice * Payment");
    end;

    [Test]
    procedure LegacyESLineInitializationRejectsBlankCombination()
    var
        GLSetup: Record "General Ledger Setup";
        SalesHeader: Record "Sales Header";
        PaymentDiscountContextMgt: Codeunit "Payment Discount Context Mgt.";
    begin
        // [SCENARIO] Legacy Spanish invoice-line initialization requires an explicit discount combination.
        // [GIVEN] Invoice-line payment discounts are enabled with a blank calculation formula.
        GLSetup."Payment Discount Type" := GLSetup."Payment Discount Type"::"Calc. Pmt. Disc. on Lines";

        // [WHEN] The sales header is initialized from that setup.
        asserterror PaymentDiscountContextMgt.InitializeSalesHeader(SalesHeader, GLSetup);

        // [THEN] Initialization requests a combination and leaves the header without a context.
        Assert.ExpectedError('Choose a discount combination');
        Assert.IsTrue(IsNullGuid(SalesHeader."Payment Discount Context ID"), 'Failed legacy initialization must not mark the document as initialized.');
    end;

    [Test]
    procedure LegacyESReinitializationDoesNotResolveChangedSetup()
    var
        GLSetup: Record "General Ledger Setup";
        ServiceHeader: Record "Service Header";
        PaymentDiscountContext: Record "Payment Discount Context";
        PaymentDiscountContextMgt: Codeunit "Payment Discount Context Mgt.";
        ContextID: Guid;
    begin
        // [SCENARIO] Reinitialization preserves a valid Spanish snapshot even if later setup is incomplete.
        // [GIVEN] A service header captured an invoice-line formula before the setup formula was cleared.
        GLSetup."Payment Discount Type" := GLSetup."Payment Discount Type"::"Calc. Pmt. Disc. on Lines";
        GLSetup."Discount Calculation" := GLSetup."Discount Calculation"::"Line Disc. + Inv. Disc. * Payment Disc.";
        PaymentDiscountContextMgt.InitializeServiceHeader(ServiceHeader, GLSetup);
        ContextID := ServiceHeader."Payment Discount Context ID";
        GLSetup."Discount Calculation" := GLSetup."Discount Calculation"::" ";

        // [WHEN] The already-initialized header is initialized again with the incomplete setup.
        PaymentDiscountContextMgt.InitializeServiceHeader(ServiceHeader, GLSetup);

        // [THEN] Its identity, method, combination and original discount calculations remain unchanged.
        Assert.AreEqual(ContextID, ServiceHeader."Payment Discount Context ID", 'Invalid later setup must not replace or re-resolve an initialized context.');
        PaymentDiscountContext.Get(ContextID);
        PaymentDiscountContext.TestField(Method, PaymentDiscountContext.Method::"Deduct on Invoice Lines");
        PaymentDiscountContext.TestField(Combination, PaymentDiscountContext.Combination::"Line + Invoice * Payment");
        PaymentDiscountContextMgt.ApplyServiceHeaderToSetup(ServiceHeader, GLSetup);
        VerifyESDiscountFormula(GLSetup, 12, 4.4);
    end;

    [Test]
    procedure LegacyESContextRejectsUnknownOptions()
    var
        GLSetup: Record "General Ledger Setup";
        PaymentDiscountContextMgt: Codeunit "Payment Discount Context Mgt.";
    begin
        // [SCENARIO] Legacy Spanish context creation rejects unsupported discount type and formula values.
        // [GIVEN] A discount type or calculation formula contains an unknown option value.
        GLSetup."Payment Discount Type" := 99;

        // [WHEN] A legacy context is created for each unsupported option.
        asserterror PaymentDiscountContextMgt.CreateLegacyContext(GLSetup);

        // [THEN] Each failure identifies the unsupported setup field.
        Assert.ExpectedError(GLSetup.FieldCaption("Payment Discount Type"));

        GLSetup."Payment Discount Type" := GLSetup."Payment Discount Type"::"Full Amount";
        GLSetup."Discount Calculation" := 99;
        asserterror PaymentDiscountContextMgt.CreateLegacyContext(GLSetup);
        Assert.ExpectedError(GLSetup.FieldCaption("Discount Calculation"));
    end;

    local procedure VerifyLegacyESContext(OriginalGLSetup: Record "General Ledger Setup"; ExpectedMethod: Enum "Payment Discount Method"; ExpectedCombination: Enum "Discount Combination")
    var
        GLSetup: Record "General Ledger Setup";
        SalesHeader: Record "Sales Header";
        PaymentDiscountContext: Record "Payment Discount Context";
        PaymentDiscountContextMgt: Codeunit "Payment Discount Context Mgt.";
    begin
        // [WHEN] A sales header captures the legacy Spanish setup.
        PaymentDiscountContextMgt.InitializeSalesHeader(SalesHeader, OriginalGLSetup);

        // [THEN] The context has the expected shared mapping and restores every original Spanish and VAT option.
        PaymentDiscountContext.Get(SalesHeader."Payment Discount Context ID");
        PaymentDiscountContext.TestField(Method, ExpectedMethod);
        PaymentDiscountContext.TestField(Combination, ExpectedCombination);
        PaymentDiscountContextMgt.ApplySalesHeaderToSetup(SalesHeader, GLSetup);
        GLSetup.TestField("Payment Discount Type", OriginalGLSetup."Payment Discount Type");
        GLSetup.TestField("Discount Calculation", OriginalGLSetup."Discount Calculation");
        GLSetup.TestField("Pmt. Disc. Excl. VAT", OriginalGLSetup."Pmt. Disc. Excl. VAT");
        GLSetup.TestField("Adjust for Payment Disc.", OriginalGLSetup."Adjust for Payment Disc.");
        GLSetup.TestField("VAT Tolerance %", OriginalGLSetup."VAT Tolerance %");
    end;

    [Test]
    procedure SalesContextRetainsLegacyESCalculationInputs()
    var
        GLSetup: Record "General Ledger Setup";
        SalesHeader: Record "Sales Header";
        PaymentDiscountContextMgt: Codeunit "Payment Discount Context Mgt.";
    begin
        // [SCENARIO] Applying a sales context restores the original Spanish calculation inputs after setup changes.
        // [GIVEN] An invoice-line context captured a Spanish formula and the independent VAT-exclusion flag.
        GLSetup."Payment Discount Type" := GLSetup."Payment Discount Type"::"Calc. Pmt. Disc. on Lines";
        GLSetup."Discount Calculation" := GLSetup."Discount Calculation"::"Line Disc. + Inv. Disc. * Payment Disc.";
        GLSetup."Pmt. Disc. Excl. VAT" := true;
        PaymentDiscountContextMgt.InitializeSalesHeader(
            SalesHeader, GLSetup, "Payment Discount Method"::"Deduct on Invoice Lines", "Discount Combination"::"Line + Invoice * Payment");

        GLSetup."Payment Discount Type" := GLSetup."Payment Discount Type"::"Full Amount";
        GLSetup."Discount Calculation" := GLSetup."Discount Calculation"::" ";
        GLSetup."Pmt. Disc. Excl. VAT" := false;

        // [WHEN] The captured sales context is applied over the changed setup.
        PaymentDiscountContextMgt.ApplySalesHeaderToSetup(SalesHeader, GLSetup);

        // [THEN] The original type, formula, VAT flag and resulting invoice and payment discounts are restored.
        GLSetup.TestField("Payment Discount Type", GLSetup."Payment Discount Type"::"Calc. Pmt. Disc. on Lines");
        GLSetup.TestField("Discount Calculation", GLSetup."Discount Calculation"::"Line Disc. + Inv. Disc. * Payment Disc.");
        Assert.IsTrue(GLSetup."Pmt. Disc. Excl. VAT", 'The ES option must not normalize the separately captured legacy Boolean.');
        VerifyESDiscountFormula(GLSetup, 12, 4.4);
    end;

    [Test]
    procedure PurchaseContextRetainsLegacyESBlankCombination()
    var
        GLSetup: Record "General Ledger Setup";
        PurchaseHeader: Record "Purchase Header";
        PaymentDiscountContextMgt: Codeunit "Payment Discount Context Mgt.";
        Remainder: Decimal;
    begin
        // [SCENARIO] A captured legacy blank formula keeps conditional Spanish purchase discounts distinct from invoice-line deductions.
        // [GIVEN] A purchase context captured VAT adjustment mode and a blank formula before setup changed to invoice-line mode.
        GLSetup."Payment Discount Type" := GLSetup."Payment Discount Type"::"Adjust for Payment Disc.";
        GLSetup."Discount Calculation" := GLSetup."Discount Calculation"::" ";
        PaymentDiscountContextMgt.InitializePurchaseHeader(
            PurchaseHeader, GLSetup, "Payment Discount Method"::"Conditional Ledger", "Discount Combination"::" ");

        GLSetup."Payment Discount Type" := GLSetup."Payment Discount Type"::"Calc. Pmt. Disc. on Lines";
        GLSetup."Discount Calculation" := GLSetup."Discount Calculation"::"Line Disc. + Inv. Disc. + Payment Disc.";

        // [WHEN] The captured purchase context is applied over the changed setup.
        PaymentDiscountContextMgt.ApplyPurchaseHeaderToSetup(PurchaseHeader, GLSetup);

        // [THEN] VAT adjustment remains valid, the blank formula yields invoice discount 10, and no line payment discount is deducted.
        GLSetup.CheckVATPaymentDiscountAdjustment();
        GLSetup.TestField("Discount Calculation", GLSetup."Discount Calculation"::" ");
        Assert.AreEqual(10, GLSetup.CalculateInvoiceDiscount(100, 20, 10, 0.01, Remainder), 'A captured legacy blank must retain the sequential invoice-discount base.');
        Assert.AreEqual(0, GLSetup.CalculateLinePaymentDiscount(100, 20, 10, 5, Remainder), 'Conditional mode must not become an immediate deduction after setup changes.');
    end;

    [Test]
    procedure VATInvoiceDiscountUsesCapturedDocumentContext()
    var
        GLSetup: Record "General Ledger Setup";
        TempVATAmountLine: Record "VAT Amount Line" temporary;
        Currency: Record Currency;
        PaymentDiscountContextMgt: Codeunit "Payment Discount Context Mgt.";
        ContextID: Guid;
    begin
        // [SCENARIO] VAT buffers use their captured Spanish formula, while legacy buffers use live setup and unknown contexts fail.
        // [GIVEN] A captured invoice-line formula is assigned across VAT groups before live setup changes to full-amount mode.
        Initialize();
        LibraryERM.CreateCurrency(Currency);
        GLSetup."Payment Discount Type" := GLSetup."Payment Discount Type"::"Calc. Pmt. Disc. on Lines";
        GLSetup."Discount Calculation" := GLSetup."Discount Calculation"::"Line Disc. + Inv. Disc. + Payment Disc.";
        ContextID := PaymentDiscountContextMgt.CreateLegacyContext(GLSetup);
        CreateDiscountVATAmountLine(TempVATAmountLine, 'A', 100, 20);
        CreateDiscountVATAmountLine(TempVATAmountLine, 'B', 100, 20);
        TempVATAmountLine.SetRange("VAT Identifier", 'A');
        TempVATAmountLine.SetPaymentDiscountContext(ContextID);
        TempVATAmountLine.SetRange("VAT Identifier", 'B');
        TempVATAmountLine.FindFirst();
        TempVATAmountLine.TestField("Payment Discount Context ID", ContextID);
        TempVATAmountLine.Reset();
        RollBackGeneralLedgerSetup(GLSetup."Payment Discount Type"::"Full Amount", GLSetup."Discount Calculation"::" ");

        // [WHEN] Invoice discounts are calculated for captured, legacy and unknown-context VAT buffers.
        TempVATAmountLine.SetInvoiceDiscountPercent(10, Currency.Code, false, false, 0);

        // [THEN] The captured discount is 12, the legacy discount is 10, and an unknown context raises an error.
        TempVATAmountLine.FindFirst();
        TempVATAmountLine.TestField("Invoice Discount Amount", 12);

        TempVATAmountLine.DeleteAll();
        CreateDiscountVATAmountLine(TempVATAmountLine, 'A', 100, 20);
        TempVATAmountLine.SetInvoiceDiscountPercent(10, Currency.Code, false, false, 0);
        TempVATAmountLine.FindFirst();
        TempVATAmountLine.TestField("Invoice Discount Amount", 10);

        TempVATAmountLine.SetPaymentDiscountContext(CreateGuid());
        asserterror TempVATAmountLine.SetInvoiceDiscountPercent(10, Currency.Code, false, false, 0);
        Assert.ExpectedError('does not exist');
    end;

    [Test]
    procedure SalesDocumentDiscountUsesCapturedContextAfterSetupChange()
    var
        GLSetup: Record "General Ledger Setup";
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        TempVATAmountLine: Record "VAT Amount Line" temporary;
        ItemJnlLine: Record "Item Journal Line";
        PaymentDiscountContextMgt: Codeunit "Payment Discount Context Mgt.";
    begin
        // [SCENARIO] Sales discount calculation retains captured invoice-line behavior after live Spanish setup changes.
        // [GIVEN] A sales invoice captured invoice-line calculation with a five-percent discount on an item priced at 100.
        Initialize();
        SetupPaymentDiscountOnLines();
        GLSetup.Get();
        LibrarySales.CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::Invoice, LibrarySales.CreateCustomerNo());
        PaymentDiscountContextMgt.InitializeSalesHeader(SalesHeader, GLSetup);
        SalesHeader.Validate("Payment Discount %", 5);
        SalesHeader.Modify(true);
        LibrarySales.CreateSalesLine(SalesLine, SalesHeader, SalesLine.Type::Item, LibraryInventory.CreateItemNo(), 1);
        SalesLine.Validate("Unit Price", 100);
        SalesLine.Modify(true);
        ItemJnlLine.CopyFromSalesHeader(SalesHeader);
        ItemJnlLine.TestField("Payment Discount Context ID", SalesHeader."Payment Discount Context ID");

        // [WHEN] Discount calculation runs after live setup changes to full-amount mode.
        RollBackGeneralLedgerSetup(GLSetup."Payment Discount Type"::"Full Amount", GLSetup."Discount Calculation"::" ");
        CODEUNIT.Run(CODEUNIT::"Sales-Calc. Discount", SalesLine);

        // [THEN] The payment discount remains 5 and both item journal and VAT buffers carry the document context.
        SalesLine.Get(SalesLine."Document Type", SalesLine."Document No.", SalesLine."Line No.");
        SalesLine.TestField("Pmt. Discount Amount", 5);
        SalesLine.CalcVATAmountLines(0, SalesHeader, SalesLine, TempVATAmountLine);
        TempVATAmountLine.FindFirst();
        TempVATAmountLine.TestField("Payment Discount Context ID", SalesHeader."Payment Discount Context ID");
    end;

    [Test]
    procedure PurchaseDocumentDiscountUsesCapturedContextAfterSetupChange()
    var
        GLSetup: Record "General Ledger Setup";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        TempVATAmountLine: Record "VAT Amount Line" temporary;
        ItemJnlLine: Record "Item Journal Line";
        PaymentDiscountContextMgt: Codeunit "Payment Discount Context Mgt.";
    begin
        // [SCENARIO] Purchase discount calculation retains captured invoice-line behavior after live Spanish setup changes.
        // [GIVEN] A purchase invoice captured invoice-line calculation with a five-percent discount on an item costing 100.
        Initialize();
        SetupPaymentDiscountOnLines();
        GLSetup.Get();
        LibraryPurchase.CreatePurchHeader(PurchaseHeader, PurchaseHeader."Document Type"::Invoice, LibraryPurchase.CreateVendorNo());
        PaymentDiscountContextMgt.InitializePurchaseHeader(PurchaseHeader, GLSetup);
        PurchaseHeader.Validate("Payment Discount %", 5);
        PurchaseHeader.Modify(true);
        LibraryPurchase.CreatePurchaseLine(PurchaseLine, PurchaseHeader, PurchaseLine.Type::Item, LibraryInventory.CreateItemNo(), 1);
        PurchaseLine.Validate("Direct Unit Cost", 100);
        PurchaseLine.Modify(true);
        ItemJnlLine.CopyFromPurchHeader(PurchaseHeader);
        ItemJnlLine.TestField("Payment Discount Context ID", PurchaseHeader."Payment Discount Context ID");

        // [WHEN] Discount calculation runs after live setup changes to full-amount mode.
        RollBackGeneralLedgerSetup(GLSetup."Payment Discount Type"::"Full Amount", GLSetup."Discount Calculation"::" ");
        CODEUNIT.Run(CODEUNIT::"Purch.-Calc.Discount", PurchaseLine);

        // [THEN] The payment discount remains 5 and both item journal and VAT buffers carry the document context.
        PurchaseLine.Get(PurchaseLine."Document Type", PurchaseLine."Document No.", PurchaseLine."Line No.");
        PurchaseLine.TestField("Pmt. Discount Amount", 5);
        PurchaseLine.CalcVATAmountLines(0, PurchaseHeader, PurchaseLine, TempVATAmountLine);
        TempVATAmountLine.FindFirst();
        TempVATAmountLine.TestField("Payment Discount Context ID", PurchaseHeader."Payment Discount Context ID");
    end;

    [Test]
    procedure ServiceDocumentDiscountUsesCapturedContextAfterSetupChange()
    var
        GLSetup: Record "General Ledger Setup";
        ServiceHeader: Record "Service Header";
        ServiceLine: Record "Service Line";
        TempVATAmountLine: Record "VAT Amount Line" temporary;
        PaymentDiscountContextMgt: Codeunit "Payment Discount Context Mgt.";
    begin
        // [SCENARIO] Service discount calculation retains captured invoice-line behavior after live Spanish setup changes.
        // [GIVEN] A service invoice captured invoice-line calculation with a five-percent discount on an item priced at 100.
        Initialize();
        SetupPaymentDiscountOnLines();
        GLSetup.Get();
        LibraryService.CreateServiceHeader(ServiceHeader, ServiceHeader."Document Type"::Invoice, LibrarySales.CreateCustomerNo());
        PaymentDiscountContextMgt.InitializeServiceHeader(ServiceHeader, GLSetup);
        ServiceHeader.Validate("Payment Discount %", 5);
        ServiceHeader.Modify(true);
        LibraryService.CreateServiceLine(ServiceLine, ServiceHeader, ServiceLine.Type::Item, LibraryInventory.CreateItemNo());
        ServiceLine.Validate(Quantity, 1);
        ServiceLine.Validate("Unit Price", 100);
        ServiceLine.Modify(true);

        // [WHEN] Discount calculation runs after live setup changes to full-amount mode.
        RollBackGeneralLedgerSetup(GLSetup."Payment Discount Type"::"Full Amount", GLSetup."Discount Calculation"::" ");
        CODEUNIT.Run(CODEUNIT::"Service-Calc. Discount", ServiceLine);

        // [THEN] The payment discount remains 5 and the VAT buffer carries the document context.
        ServiceLine.Get(ServiceLine."Document Type", ServiceLine."Document No.", ServiceLine."Line No.");
        ServiceLine.TestField("Pmt. Discount Amount", 5);
        ServiceLine.CalcVATAmountLines(0, ServiceHeader, ServiceLine, TempVATAmountLine, false);
        TempVATAmountLine.FindFirst();
        TempVATAmountLine.TestField("Payment Discount Context ID", ServiceHeader."Payment Discount Context ID");
    end;

    [Test]
    procedure ESContextWithoutCapturedLegacyOptionsFailsExplicitly()
    var
        GLSetup: Record "General Ledger Setup";
        PaymentDiscountContext: Record "Payment Discount Context";
        PaymentDiscountContextMgt: Codeunit "Payment Discount Context Mgt.";
    begin
        // [SCENARIO] A context without original Spanish options cannot silently reconstruct them from current setup.
        // [GIVEN] A context record exists without captured Spanish discount settings.
        PaymentDiscountContext.ID := CreateGuid();
        PaymentDiscountContext.Insert(false);

        // [WHEN] The incomplete context is applied to general ledger setup.
        asserterror PaymentDiscountContextMgt.ApplyToSetup(PaymentDiscountContext.ID, GLSetup);

        // [THEN] The error explicitly identifies the missing original Spanish setup.
        Assert.ExpectedError('does not contain the original Spanish discount setup');
    end;

    [Test]
    procedure PaymentDiscountPolicyUsesESValidation()
    var
        GLSetup: Record "General Ledger Setup";
    begin
        // [SCENARIO] Spanish validation follows the local discount mode while VAT-adjustment decisions retain the independent legacy flags.
        // [GIVEN] VAT-adjustment and invoice-line modes are evaluated with VAT adjustment enabled and disabled.
        GLSetup."Payment Discount Type" := GLSetup."Payment Discount Type"::"Adjust for Payment Disc.";

        // [WHEN] Posting validation, VAT-adjustment validation and adjustment decisions are evaluated for each setup.
        GLSetup.CheckVATPaymentDiscountAdjustment();
        asserterror GLSetup.CheckPaymentDiscountPosting();

        // [THEN] Each mode accepts only its matching validation, and VAT adjustment also requires the Boolean flags.
        Assert.ExpectedError(GLSetup.FieldCaption("Payment Discount Type"));

        GLSetup."Payment Discount Type" := GLSetup."Payment Discount Type"::"Calc. Pmt. Disc. on Lines";
        GLSetup.CheckPaymentDiscountPosting();
        asserterror GLSetup.CheckVATPaymentDiscountAdjustment();
        Assert.ExpectedError(GLSetup.FieldCaption("Payment Discount Type"));
        Assert.IsFalse(GLSetup.ShouldAdjustVATForPaymentDiscount(), 'The ES calculation mode must not replace the legacy VAT adjustment flags.');
        GLSetup."Adjust for Payment Disc." := true;
        Assert.IsTrue(GLSetup.ShouldAdjustVATForPaymentDiscount(), 'ES must retain the legacy VAT-inclusive adjustment check.');
        GLSetup."Pmt. Disc. Excl. VAT" := true;
        Assert.IsFalse(GLSetup.ShouldAdjustVATForPaymentDiscount(), 'VAT-exclusive payment discounts must not adjust VAT.');
    end;

    [Test]
    procedure PaymentDiscountPolicyUsesESFormulas()
    var
        GLSetup: Record "General Ledger Setup";
    begin
        // [SCENARIO] The Spanish policy preserves each supported combination of line, invoice and payment discounts.
        // [GIVEN] Invoice-line payment discounts are enabled with each of the four Spanish calculation formulas.
        GLSetup."Payment Discount Type" := GLSetup."Payment Discount Type"::"Calc. Pmt. Disc. on Lines";
        GLSetup."Discount Calculation" := GLSetup."Discount Calculation"::"Line Disc. + Inv. Disc. + Payment Disc.";

        // [WHEN] Invoice and payment discounts are calculated for each formula.
        // [THEN] Invoice discounts are 12 or 10 and payment discounts are 6, 4.4, 6 or 4.5 as defined by each combination.
        VerifyESDiscountFormula(GLSetup, 12, 6);
        GLSetup."Discount Calculation" := GLSetup."Discount Calculation"::"Line Disc. + Inv. Disc. * Payment Disc.";
        VerifyESDiscountFormula(GLSetup, 12, 4.4);
        GLSetup."Discount Calculation" := GLSetup."Discount Calculation"::"Line Disc. * Inv. Disc. + Payment Disc.";
        VerifyESDiscountFormula(GLSetup, 10, 6);
        GLSetup."Discount Calculation" := GLSetup."Discount Calculation"::"Line Disc. * Inv. Disc. * Payment Disc.";
        VerifyESDiscountFormula(GLSetup, 10, 4.5);
    end;

    local procedure VerifyESDiscountFormula(GLSetup: Record "General Ledger Setup"; ExpectedInvoiceDiscount: Decimal; ExpectedPaymentDiscount: Decimal)
    var
        InvoiceDiscount: Decimal;
        Remainder: Decimal;
    begin
        // [WHEN] The captured formula calculates invoice and payment discounts on amount 100 with line discount 20.
        InvoiceDiscount := GLSetup.CalculateInvoiceDiscount(100, 20, 10, 0.00001, Remainder);

        // [THEN] The results match the formula-specific amounts without leaving rounding remainders.
        Assert.AreEqual(ExpectedInvoiceDiscount, InvoiceDiscount, 'Unexpected ES invoice discount formula.');
        Assert.AreEqual(0, Remainder, 'The invoice discount must not leave a remainder for these amounts.');
        Assert.AreEqual(ExpectedPaymentDiscount, GLSetup.CalculateLinePaymentDiscount(100, 20, InvoiceDiscount, 5, Remainder), 'Unexpected ES payment discount formula.');
        Assert.AreEqual(0, Remainder, 'The payment discount must not leave a remainder for these amounts.');
    end;

    [Test]
    procedure PaymentDiscountPolicyPreservesESAmounts()
    var
        GLSetup: Record "General Ledger Setup";
        GenJournalLine: Record "Gen. Journal Line";
        Remainder: Decimal;
    begin
        // [SCENARIO] Spanish payment discount amounts retain sign, currency conversion and local fallback behavior.
        // [GIVEN] Positive and negative lines, a foreign-currency journal and a preexisting rounding remainder.
        // [WHEN] Line amounts, journal discount bases and inactive or incomplete line-discount calculations are evaluated.
        // [THEN] Discounts reduce signed line amounts, missing sales/purchase bases stay zero, and inactive calculation preserves the remainder.
        Assert.AreEqual(98, GLSetup.CalculateLineAmountForVAT(100, 2), 'ES must deduct the invoice-line payment discount.');
        Assert.AreEqual(-98, GLSetup.CalculateLineAmountForVAT(-100, -2), 'ES must preserve the sign on credit lines.');
        GenJournalLine.Amount := 120;
        GenJournalLine."Amount (LCY)" := 240;
        GenJournalLine."Sales/Purch. (LCY)" := 200;
        Assert.AreEqual(120, GLSetup.CalculatePaymentDiscountBase(GenJournalLine, -40), 'The VAT-inclusive base must use the journal amount.');
        GLSetup."Pmt. Disc. Excl. VAT" := true;
        Assert.AreEqual(100, GLSetup.CalculatePaymentDiscountBase(GenJournalLine, -40), 'ES must retain currency conversion.');
        GenJournalLine."Sales/Purch. (LCY)" := 0;
        Assert.AreEqual(0, GLSetup.CalculatePaymentDiscountBase(GenJournalLine, -40), 'ES must not introduce the W1 journal VAT fallback.');

        Remainder := 0.003;
        Assert.AreEqual(0, GLSetup.CalculateLinePaymentDiscount(100, 20, 10, 5, Remainder), 'Payment discounts must not be calculated on lines in Full Amount mode.');
        Assert.AreEqual(0.003, Remainder, 'An inactive line-payment calculation must preserve the remainder.');
        GLSetup."Payment Discount Type" := GLSetup."Payment Discount Type"::"Calc. Pmt. Disc. on Lines";
        asserterror GLSetup.CalculateLinePaymentDiscount(0, 0, 0, 5, Remainder);
        Assert.ExpectedError(GLSetup.FieldCaption("Discount Calculation"));
    end;

    [Test]
    procedure PaymentDiscountPolicyPreservesESRemainders()
    var
        GLSetup: Record "General Ledger Setup";
        Remainder: Decimal;
        Sign: Integer;
    begin
        // [SCENARIO] Spanish invoice and payment discount rounding carries remainders across positive and negative lines.
        // [GIVEN] Invoice-line mode uses the additive formula and successive line amounts of 0.05.
        GLSetup."Payment Discount Type" := GLSetup."Payment Discount Type"::"Calc. Pmt. Disc. on Lines";
        GLSetup."Discount Calculation" := GLSetup."Discount Calculation"::"Line Disc. + Inv. Disc. + Payment Disc.";

        // [WHEN] Invoice and payment discounts are calculated across successive lines and a zero-amount line.
        // [THEN] Successive lines consume rounding remainders, while zero-amount lines leave the remainder untouched.
        for Sign := -1 to 1 do
            if Sign <> 0 then begin
                Remainder := 0;
                Assert.AreEqual(Sign * 0.01, GLSetup.CalculateLinePaymentDiscount(Sign * 0.05, 0, 0, 10, Remainder), 'The first line must retain payment discount rounding.');
                Assert.AreEqual(-Sign * 0.005, Remainder, 'The first line must retain its rounding remainder.');
                Assert.AreEqual(0, GLSetup.CalculateLinePaymentDiscount(Sign * 0.05, 0, 0, 10, Remainder), 'The second line must consume the previous rounding remainder.');
                Assert.AreEqual(0, Remainder, 'No rounding remainder should remain.');
                Assert.AreEqual(Sign * 0.01, GLSetup.CalculateInvoiceDiscount(Sign * 0.05, 0, 10, 0.01, Remainder), 'Purchases must retain invoice discount rounding to 0.01.');
                Assert.AreEqual(-Sign * 0.005, Remainder, 'The invoice discount must retain its rounding remainder.');
                Assert.AreEqual(0, GLSetup.CalculateInvoiceDiscount(Sign * 0.05, 0, 10, 0.01, Remainder), 'The next invoice line must consume the rounding remainder.');
                Assert.AreEqual(0, Remainder, 'No invoice discount remainder should remain.');
                Remainder := Sign * 0.003;
                Assert.AreEqual(0, GLSetup.CalculateLinePaymentDiscount(0, 20, 10, 5, Remainder), 'A zero line amount must not produce a payment discount.');
                Assert.AreEqual(Sign * 0.003, Remainder, 'A zero line amount must retain the payment discount remainder.');
            end;
    end;

    [Test]
    procedure VATInvoiceDiscountPreservesESCombinations()
    var
        GLSetup: Record "General Ledger Setup";
        TempVATAmountLine: Record "VAT Amount Line" temporary;
        Currency: Record Currency;
        DiscountCalculation: Integer;
        Sign: Integer;
        ExpectedInvoiceDiscount: Decimal;
    begin
        // [SCENARIO] VAT buffers preserve all ES invoice-discount bases, including the legacy blank combination.
        // [GIVEN] Each Spanish formula is tested with both document signs and currency rounding precision of 0.01.
        Initialize();
        LibraryERM.CreateCurrency(Currency);
        Currency.Validate("Amount Rounding Precision", 0.01);
        Currency.Modify(true);
        for DiscountCalculation := GLSetup."Discount Calculation"::" " to GLSetup."Discount Calculation"::"Line Disc. * Inv. Disc. * Payment Disc." do begin
            UpdateGeneralLedgerSetup(GLSetup."Payment Discount Type"::"Calc. Pmt. Disc. on Lines", DiscountCalculation);
            ExpectedInvoiceDiscount := 10;
            if DiscountCalculation in [
                GLSetup."Discount Calculation"::"Line Disc. + Inv. Disc. + Payment Disc.",
                GLSetup."Discount Calculation"::"Line Disc. + Inv. Disc. * Payment Disc."]
            then
                ExpectedInvoiceDiscount := 12;

            for Sign := -1 to 1 do
                if Sign <> 0 then begin
                    TempVATAmountLine.DeleteAll();
                    CreateDiscountVATAmountLine(TempVATAmountLine, 'A', Sign * 100, Sign * 20);

                    // [WHEN] A ten-percent invoice discount is applied to the VAT buffer.
                    TempVATAmountLine.SetInvoiceDiscountPercent(10, Currency.Code, false, false, 0);

                    // [THEN] Discount, VAT base, VAT amount and gross amount reflect the formula's expected base.
                    TempVATAmountLine.FindFirst();
                    TempVATAmountLine.TestField("Invoice Discount Amount", Sign * ExpectedInvoiceDiscount);
                    TempVATAmountLine.TestField("VAT Base", Sign * (100 - ExpectedInvoiceDiscount));
                    TempVATAmountLine.TestField("VAT Amount", Sign * (20 - ExpectedInvoiceDiscount * 0.2));
                    TempVATAmountLine.TestField("Amount Including VAT", Sign * (120 - ExpectedInvoiceDiscount * 1.2));
                end;
        end;
    end;

    [Test]
    procedure VATInvoiceDiscountUsesCapturedFormulaAfterSetupChange()
    var
        GLSetup: Record "General Ledger Setup";
        TempVATAmountLine: Record "VAT Amount Line" temporary;
        Currency: Record Currency;
        PaymentDiscountContextMgt: Codeunit "Payment Discount Context Mgt.";
        ContextID: Guid;
    begin
        Initialize();
        UpdateGeneralLedgerSetup(GLSetup."Payment Discount Type"::"Calc. Pmt. Disc. on Lines", GLSetup."Discount Calculation"::"Line Disc. + Inv. Disc. + Payment Disc.");
        GLSetup.Get();
        ContextID := PaymentDiscountContextMgt.CreateLegacyContext(GLSetup);
        LibraryERM.CreateCurrency(Currency);
        Currency.Validate("Amount Rounding Precision", 0.01);
        Currency.Modify(true);
        CreateDiscountVATAmountLine(TempVATAmountLine, 'A', 100, 20);
        TempVATAmountLine.SetPaymentDiscountContext(ContextID);
        UpdateGeneralLedgerSetup(GLSetup."Payment Discount Type"::"Full Amount", GLSetup."Discount Calculation"::"Line Disc. * Inv. Disc. * Payment Disc.");

        TempVATAmountLine.SetInvoiceDiscountPercent(10, Currency.Code, false, false, 0);

        TempVATAmountLine.FindFirst();
        TempVATAmountLine.TestField("Invoice Discount Amount", 12);
        TempVATAmountLine.TestField("VAT Base", 88);
        TempVATAmountLine.TestField("VAT Amount", 17.6);
        TempVATAmountLine.TestField("Amount Including VAT", 105.6);
    end;

    [Test]
    procedure VATInvoiceDiscountRejectsUnknownFormula()
    var
        GLSetup: Record "General Ledger Setup";
        OriginalGLSetup: Record "General Ledger Setup";
        TempVATAmountLine: Record "VAT Amount Line" temporary;
        Currency: Record Currency;
    begin
        Initialize();
        GLSetup.Get();
        OriginalGLSetup := GLSetup;
        GLSetup."Discount Calculation" := 99;
        GLSetup.Modify();
        LibraryERM.CreateCurrency(Currency);
        Currency.Validate("Amount Rounding Precision", 0.01);
        Currency.Modify(true);
        CreateDiscountVATAmountLine(TempVATAmountLine, 'A', 100, 20);
        Commit();

        asserterror TempVATAmountLine.SetInvoiceDiscountPercent(10, Currency.Code, false, false, 0);

        Assert.ExpectedError(GLSetup.FieldCaption("Discount Calculation"));
        TempVATAmountLine.FindFirst();
        TempVATAmountLine.TestField("Invoice Discount Amount", 0);
        GLSetup.Get();
        GLSetup."Discount Calculation" := OriginalGLSetup."Discount Calculation";
        GLSetup.Modify();
        Commit();
    end;

    [Test]
    procedure VATInvoiceDiscountPreservesCurrencyAndGroupRounding()
    var
        GLSetup: Record "General Ledger Setup";
        TempVATAmountLine: Record "VAT Amount Line" temporary;
        Currency: Record Currency;
        PerVATIdentifier: Integer;
        Sign: Integer;
    begin
        // [SCENARIO] Currency rounding remainders cross VAT groups only when discount calculation permits it.
        // [GIVEN] Two VAT groups each have amount 1.25, with both document signs and currency rounding precision of 0.05.
        Initialize();
        RollBackGeneralLedgerSetup(GLSetup."Payment Discount Type"::"Full Amount", GLSetup."Discount Calculation"::" ");
        LibraryERM.CreateCurrency(Currency);
        Currency.Validate("Amount Rounding Precision", 0.05);
        Currency.Modify(true);
        for PerVATIdentifier := 0 to 1 do
            for Sign := -1 to 1 do
                if Sign <> 0 then begin
                    TempVATAmountLine.DeleteAll();
                    CreateDiscountVATAmountLine(TempVATAmountLine, 'A', Sign * 1.25, 0);
                    CreateDiscountVATAmountLine(TempVATAmountLine, 'B', Sign * 1.25, 0);

                    // [WHEN] A two-percent invoice discount is calculated globally or separately per VAT identifier.
                    TempVATAmountLine.SetInvoiceDiscountPercent(2, Currency.Code, false, PerVATIdentifier = 1, 0);

                    // [THEN] Only per-identifier calculation rounds both groups to 0.05; global calculation carries the remainder.
                    TempVATAmountLine.FindFirst();
                    TempVATAmountLine.TestField("Invoice Discount Amount", Sign * 0.05);
                    TempVATAmountLine.Next();
                    TempVATAmountLine.TestField("Invoice Discount Amount", Sign * PerVATIdentifier * 0.05);
                end;
    end;

    local procedure CreateDiscountVATAmountLine(var TempVATAmountLine: Record "VAT Amount Line" temporary; VATIdentifier: Code[20]; LineAmount: Decimal; LineDiscountAmount: Decimal)
    begin
        TempVATAmountLine.Init();
        TempVATAmountLine."VAT Identifier" := VATIdentifier;
        TempVATAmountLine."VAT Calculation Type" := TempVATAmountLine."VAT Calculation Type"::"Normal VAT";
        TempVATAmountLine.Positive := LineAmount > 0;
        TempVATAmountLine."VAT %" := 20;
        TempVATAmountLine."Line Amount" := LineAmount;
        TempVATAmountLine."Line Discount Amount" := LineDiscountAmount;
        TempVATAmountLine."Inv. Disc. Base Amount" := LineAmount;
        TempVATAmountLine.Insert();
    end;

    [Test]
    procedure SalesInvoiceLineDiscountDoesNotRemainAvailableOnPayment()
    var
        VATPostingSetup: Record "VAT Posting Setup";
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        SalesInvoiceLine: Record "Sales Invoice Line";
        CustLedgerEntry: Record "Cust. Ledger Entry";
        InvoiceNo: Code[20];
    begin
        // [SCENARIO] An invoice-line payment discount reduces the posted payable amount without a second settlement discount.
        // [GIVEN] A sales invoice has a two-percent payment discount deducted from a line priced at 100 with twenty-percent VAT.
        Initialize();
        LibraryERM.CreateVATPostingSetupWithAccounts(VATPostingSetup, VATPostingSetup."VAT Calculation Type"::"Normal VAT", 20);
        SetupPaymentDiscountOnLines();
        LibrarySales.CreateSalesHeader(
          SalesHeader, SalesHeader."Document Type"::Invoice,
          LibrarySales.CreateCustomerWithVATBusPostingGroup(VATPostingSetup."VAT Bus. Posting Group"));
        SalesHeader.Validate("Prices Including VAT", false);
        SalesHeader.Validate("Payment Discount %", 2);
        SalesHeader.Modify(true);
        LibrarySales.CreateSalesLine(
          SalesLine, SalesHeader, SalesLine.Type::"G/L Account",
          LibraryERM.CreateGLAccountWithVATPostingSetup(VATPostingSetup, "General Posting Type"::Sale), 1);
        SalesLine.Validate("Unit Price", 100);
        SalesLine.Modify(true);
        CODEUNIT.Run(CODEUNIT::"Sales-Calc. Discount", SalesLine);

        // [WHEN] The invoice is posted with its payment discount already deducted on the line.
        InvoiceNo := LibrarySales.PostSalesDocument(SalesHeader, true, true);

        // [THEN] Net and gross amounts are 98 and 117.6, and no further payment discount remains on the customer entry.
        SalesInvoiceLine.SetRange("Document No.", InvoiceNo);
        SalesInvoiceLine.SetRange("No.", SalesLine."No.");
        SalesInvoiceLine.FindFirst();
        SalesInvoiceLine.TestField("Pmt. Discount Amount", 2);
        SalesInvoiceLine.TestField(Amount, 98);
        SalesInvoiceLine.TestField("VAT Base Amount", 98);
        SalesInvoiceLine.TestField("Amount Including VAT", 117.6);
        LibraryERM.FindCustomerLedgerEntry(CustLedgerEntry, CustLedgerEntry."Document Type"::Invoice, InvoiceNo);
        CustLedgerEntry.CalcFields(Amount, "Remaining Amount");
        CustLedgerEntry.TestField(Amount, 117.6);
        CustLedgerEntry.TestField("Remaining Amount", 117.6);
        CustLedgerEntry.TestField("Original Pmt. Disc. Possible", 0);
        CustLedgerEntry.TestField("Remaining Pmt. Disc. Possible", 0);
    end;

    [Test]
    procedure PurchInvoiceLineDiscountDoesNotRemainAvailableOnPayment()
    var
        VATPostingSetup: Record "VAT Posting Setup";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        PurchaseInvoiceLine: Record "Purch. Inv. Line";
        VendorLedgerEntry: Record "Vendor Ledger Entry";
        InvoiceNo: Code[20];
    begin
        // [SCENARIO] An invoice-line payment discount reduces the posted purchase payable without a second settlement discount.
        // [GIVEN] A purchase invoice has a two-percent payment discount deducted from a line costing 100 with twenty-percent VAT.
        Initialize();
        LibraryERM.CreateVATPostingSetupWithAccounts(VATPostingSetup, VATPostingSetup."VAT Calculation Type"::"Normal VAT", 20);
        SetupPaymentDiscountOnLines();
        LibraryPurchase.CreatePurchHeader(
          PurchaseHeader, PurchaseHeader."Document Type"::Invoice,
          LibraryPurchase.CreateVendorWithVATBusPostingGroup(VATPostingSetup."VAT Bus. Posting Group"));
        PurchaseHeader.Validate("Prices Including VAT", false);
        PurchaseHeader.Validate("Payment Discount %", 2);
        PurchaseHeader.Modify(true);
        LibraryPurchase.CreatePurchaseLine(
          PurchaseLine, PurchaseHeader, PurchaseLine.Type::"G/L Account",
          LibraryERM.CreateGLAccountWithVATPostingSetup(VATPostingSetup, "General Posting Type"::Purchase), 1);
        PurchaseLine.Validate("Direct Unit Cost", 100);
        PurchaseLine.Modify(true);
        CODEUNIT.Run(CODEUNIT::"Purch.-Calc.Discount", PurchaseLine);

        // [WHEN] The invoice is posted with its payment discount already deducted on the line.
        InvoiceNo := LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, true);

        // [THEN] Net and gross amounts are 98 and 117.6, and no further payment discount remains on the vendor entry.
        PurchaseInvoiceLine.SetRange("Document No.", InvoiceNo);
        PurchaseInvoiceLine.SetRange("No.", PurchaseLine."No.");
        PurchaseInvoiceLine.FindFirst();
        PurchaseInvoiceLine.TestField("Pmt. Discount Amount", 2);
        PurchaseInvoiceLine.TestField(Amount, 98);
        PurchaseInvoiceLine.TestField("VAT Base Amount", 98);
        PurchaseInvoiceLine.TestField("Amount Including VAT", 117.6);
        LibraryERM.FindVendorLedgerEntry(VendorLedgerEntry, VendorLedgerEntry."Document Type"::Invoice, InvoiceNo);
        VendorLedgerEntry.CalcFields(Amount, "Remaining Amount");
        VendorLedgerEntry.TestField(Amount, -117.6);
        VendorLedgerEntry.TestField("Remaining Amount", -117.6);
        VendorLedgerEntry.TestField("Original Pmt. Disc. Possible", 0);
        VendorLedgerEntry.TestField("Remaining Pmt. Disc. Possible", 0);
    end;

    [Test]
    procedure SalesDiscountPostingUsesLocalFields()
    var
        SalesSetup: Record "Sales & Receivables Setup";
        DiscountPosting: Integer;
        DiscountFlags: Integer;
    begin
        // [SCENARIO] Spanish sales discount posting uses the three local flags independently of the shared posting option.
        // [GIVEN] Every shared discount posting option is combined with every combination of local posting flags.
        for DiscountPosting := SalesSetup."Discount Posting"::"No Discounts" to SalesSetup."Discount Posting"::"All Discounts" do begin
            SalesSetup."Discount Posting" := DiscountPosting;
            for DiscountFlags := 0 to 7 do begin
                SalesSetup."Post Invoice Discount" := (DiscountFlags mod 2) = 1;
                SalesSetup."Post Line Discount" := ((DiscountFlags div 2) mod 2) = 1;
                SalesSetup."Post Payment Discount" := (DiscountFlags div 4) = 1;

                // [WHEN] Invoice, line and payment discount posting decisions are evaluated.
                // [THEN] Each decision matches its Spanish setup flag rather than the shared option.
                Assert.AreEqual(SalesSetup."Post Invoice Discount", SalesSetup.ShouldPostInvoiceDiscount(), 'Invoice discount posting must use the current ES setup record.');
                Assert.AreEqual(SalesSetup."Post Line Discount", SalesSetup.ShouldPostLineDiscount(), 'Line discount posting must use the current ES setup record.');
                Assert.AreEqual(SalesSetup."Post Payment Discount", SalesSetup.ShouldPostPaymentDiscount(), 'Payment discount posting must use the current ES setup record.');
            end;
        end;
    end;

    [Test]
    procedure PurchaseDiscountPostingUsesLocalFields()
    var
        PurchSetup: Record "Purchases & Payables Setup";
        DiscountPosting: Integer;
        DiscountFlags: Integer;
    begin
        // [SCENARIO] Spanish purchase discount posting uses the three local flags independently of the shared posting option.
        // [GIVEN] Every shared discount posting option is combined with every combination of local posting flags.
        for DiscountPosting := PurchSetup."Discount Posting"::"No Discounts" to PurchSetup."Discount Posting"::"All Discounts" do begin
            PurchSetup."Discount Posting" := DiscountPosting;
            for DiscountFlags := 0 to 7 do begin
                PurchSetup."Post Invoice Discount" := (DiscountFlags mod 2) = 1;
                PurchSetup."Post Line Discount" := ((DiscountFlags div 2) mod 2) = 1;
                PurchSetup."Post Payment Discount" := (DiscountFlags div 4) = 1;

                // [WHEN] Invoice, line and payment discount posting decisions are evaluated.
                // [THEN] Each decision matches its Spanish setup flag rather than the shared option.
                Assert.AreEqual(PurchSetup."Post Invoice Discount", PurchSetup.ShouldPostInvoiceDiscount(), 'Invoice discount posting must use the current ES setup record.');
                Assert.AreEqual(PurchSetup."Post Line Discount", PurchSetup.ShouldPostLineDiscount(), 'Line discount posting must use the current ES setup record.');
                Assert.AreEqual(PurchSetup."Post Payment Discount", PurchSetup.ShouldPostPaymentDiscount(), 'Payment discount posting must use the current ES setup record.');
            end;
        end;
    end;

    [Test]
    [HandlerFunctions('ConfirmHandler,SalesDocumentTestRequestPageHandler')]
    [Scope('OnPrem')]
    procedure PaymentDiscountOnSalesOrderTestReport()
    var
        Customer: Record Customer;
        GeneralLedgerSetup: Record "General Ledger Setup";
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
    begin
        // Test to verify Payment Discount Amount on Sales Document - Test report on Sales Order.

        // Setup: Create Customer,Update General Ledger Setup,Create Sales Order and open Sales Order page.
        Initialize();
        LibrarySales.CreateCustomer(Customer);
        GeneralLedgerSetup.Get();
        UpdateGeneralLedgerSetup(
          GeneralLedgerSetup."Payment Discount Type"::"Calc. Pmt. Disc. on Lines",
          GeneralLedgerSetup."Discount Calculation"::"Line Disc. * Inv. Disc. * Payment Disc.");
        CreateSalesDocument(SalesLine, SalesHeader."Document Type"::Order, Customer."No.", LibraryRandom.RandDec(10, 2));  // Random for Payment Discount %.
        SalesHeader.Get(SalesLine."Document Type", SalesLine."Document No.");
        OpenSalesOrderToCalculatePaymentDiscount(SalesHeader."No.");
        LibraryVariableStorage.Enqueue(Customer."No.");  // Enqueue for SalesDocumentTestRequestPageHandler.
        Commit();  // Commit requires to run report.

        // Exercise.
        REPORT.Run(REPORT::"Sales Document - Test");  // Opens SalesDocumentTestRequestPageHandler.

        // Verify: Verify Payment Discount Amount on Sales Document - Test report.
        VerifyValuesOnReport(
          SalesLinePmtDiscGivenAmountCap, Round(SalesLine."Line Amount" * SalesHeader."Payment Discount %" / 100));

        // TearDown.
        RollBackGeneralLedgerSetup(GeneralLedgerSetup."Payment Discount Type", GeneralLedgerSetup."Discount Calculation");
    end;

    [Test]
    [HandlerFunctions('ConfirmHandler,SalesStatisticsPageHandler')]
    [Scope('OnPrem')]
    procedure PaymentDiscountOnSalesInvoiceSalesStatistics()
    var
        Customer: Record Customer;
        GeneralLedgerSetup: Record "General Ledger Setup";
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        SalesLine2: Record "Sales Line";
        PaymentDiscountAmount: Decimal;
    begin
        // Test to verify Payment Discount Amount on Sales Invoice Statistics Page.

        // Setup: Create Customer,Update General Ledger Setup,Create Sales Order.
        Initialize();
        LibrarySales.CreateCustomer(Customer);
        GeneralLedgerSetup.Get();
        UpdateGeneralLedgerSetup(
          GeneralLedgerSetup."Payment Discount Type"::"Calc. Pmt. Disc. on Lines",
          GeneralLedgerSetup."Discount Calculation"::"Line Disc. * Inv. Disc. * Payment Disc.");
        CreateSalesDocument(SalesLine, SalesHeader."Document Type"::Invoice, Customer."No.", LibraryRandom.RandDec(10, 2));  // Random for Payment Discount %.
        SalesHeader.Get(SalesLine."Document Type", SalesLine."Document No.");
        CreateSalesLine(SalesLine2, SalesHeader);
        PaymentDiscountAmount := (SalesLine.Amount + SalesLine2.Amount) * SalesHeader."Payment Discount %" / 100;
        LibraryVariableStorage.Enqueue(PaymentDiscountAmount);  // Enqueue for SalesStatisticsPageHandler.

        // Exercise.
        OpenSalesInvoiceSalesStatistics(SalesHeader."No.");

        // Verify: verification done in SalesStatisticsPageHandler.

        // TearDown.
        RollBackGeneralLedgerSetup(GeneralLedgerSetup."Payment Discount Type", GeneralLedgerSetup."Discount Calculation");
    end;

    [Test]
    [HandlerFunctions('ConfirmHandler,SalesDocumentTestRequestPageHandler')]
    [Scope('OnPrem')]
    procedure PaymentDiscountOnSalesInvoiceTestReport()
    var
        Customer: Record Customer;
        GeneralLedgerSetup: Record "General Ledger Setup";
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
    begin
        // Test to verify Payment Discount Amount on Sales Document - Test report on Sales Invoice.

        // Setup: Create Customer,Update General Ledger Setup,Create Sales Invoice and open Sales Invoice page.
        Initialize();
        LibrarySales.CreateCustomer(Customer);
        GeneralLedgerSetup.Get();
        UpdateGeneralLedgerSetup(
          GeneralLedgerSetup."Payment Discount Type"::"Calc. Pmt. Disc. on Lines",
          GeneralLedgerSetup."Discount Calculation"::"Line Disc. * Inv. Disc. * Payment Disc.");
        CreateSalesDocument(SalesLine, SalesHeader."Document Type"::Invoice, Customer."No.", LibraryRandom.RandDec(10, 2));  // Random for Payment Discount %.
        SalesHeader.Get(SalesLine."Document Type", SalesLine."Document No.");
        OpenSalesInvoiceToCalculatePaymentDiscount(SalesHeader."No.");
        LibraryVariableStorage.Enqueue(Customer."No.");  // Enqueue for SalesDocumentTestRequestPageHandler.
        Commit();  // Commit requires to run report.

        // Exercise.
        REPORT.Run(REPORT::"Sales Document - Test");  // Opens SalesDocumentTestRequestPageHandler.

        // Verify: Verify Payment Discount Amount on Sales Document - Test report.
        VerifyValuesOnReport(
          SalesLinePmtDiscGivenAmountCap, Round(SalesLine."Line Amount" * SalesHeader."Payment Discount %" / 100));

        // TearDown.
        RollBackGeneralLedgerSetup(GeneralLedgerSetup."Payment Discount Type", GeneralLedgerSetup."Discount Calculation");
    end;

    [Test]
    [HandlerFunctions('ConfirmHandler')]
    [Scope('OnPrem')]
    procedure PurchaseAmountActualOnILEWithoutPaymentDiscount()
    begin
        // Test to verify Purchase Amount (Actual) on Item Ledger Entry after posting Purchase Order without Payment Discount.

        // Setup.
        Initialize();
        PurchaseAmountActualOnItemLedgerEntry(0, LibraryRandom.RandDec(10, 2), 0);  // 0 for Payment Discount. % and Line Discount %, Random for Invoice Discount %.
    end;

    [Test]
    [HandlerFunctions('ConfirmHandler')]
    [Scope('OnPrem')]
    procedure PurchaseAmountActualOnILEWithoutInvoiceDiscount()
    begin
        // Test to verify Purchase Amount (Actual) on Item Ledger Entry after posting Purchase Order without Invoice Discount.

        // Setup.
        Initialize();
        PurchaseAmountActualOnItemLedgerEntry(LibraryRandom.RandDec(10, 2), 0, 0);  // Random for Payment Discount %, 0 for Invoice Discount. % and Line Discount %.
    end;

    [Test]
    [HandlerFunctions('ConfirmHandler')]
    [Scope('OnPrem')]
    procedure PurchaseAmountActualOnILEWithInvoiceDiscount()
    begin
        // Test to verify Purchase Amount (Actual) on Item Ledger Entry after posting Purchase Order with Invoice Discount and Payment Discount.

        // Setup.
        Initialize();
        PurchaseAmountActualOnItemLedgerEntry(LibraryRandom.RandDec(10, 2), LibraryRandom.RandDec(10, 2), 0);  // Random for Payment Discount % and Invoice Discount. %, 0 for Line Discount %.
    end;

    [Test]
    [HandlerFunctions('ConfirmHandler')]
    [Scope('OnPrem')]
    procedure PurchaseAmountActualOnILEWithLineDiscount()
    var
        DiscountPercentage: Decimal;
    begin
        // Test to verify Purchase Amount (Actual) on Item Ledger Entry after posting Purchase Order With Line Discount.

        // Setup.
        Initialize();
        DiscountPercentage := LibraryRandom.RandDec(10, 2);
        PurchaseAmountActualOnItemLedgerEntry(DiscountPercentage, DiscountPercentage, DiscountPercentage);
    end;

    local procedure PurchaseAmountActualOnItemLedgerEntry(PaymentDiscountPct: Decimal; InvoiceDiscountPct: Decimal; LineDiscountPct: Decimal)
    var
        GeneralLedgerSetup: Record "General Ledger Setup";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        Vendor: Record Vendor;
        DocumentNo: Code[20];
        PurchaseAmountActual: Decimal;
    begin
        LibraryPurchase.CreateVendor(Vendor);
        GeneralLedgerSetup.Get();
        UpdateGeneralLedgerSetup(
          GeneralLedgerSetup."Payment Discount Type"::"Calc. Pmt. Disc. on Lines",
          GeneralLedgerSetup."Discount Calculation"::"Line Disc. * Inv. Disc. * Payment Disc.");
        CreatePurchaseOrderWithItemCharge(PurchaseLine, Vendor."No.", PaymentDiscountPct, InvoiceDiscountPct, LineDiscountPct);
        PurchaseHeader.Get(PurchaseLine."Document Type", PurchaseLine."Document No.");
        OpenPurchaseOrderToCalculatePaymentDiscount(PurchaseHeader."No.");
        PurchaseAmountActual :=
          Round(PurchaseLine."Line Amount" - (PurchaseLine."Line Amount" * (PaymentDiscountPct) / 100));
        if InvoiceDiscountPct <> 0 then
            PurchaseAmountActual := PurchaseAmountActual - (PurchaseAmountActual * (InvoiceDiscountPct) / 100);
        DocumentNo := GetPostedDocumentNo(PurchaseHeader."Receiving No. Series");

        // Exercise.
        LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, true);  // True for receive and invoice.

        // Verify.
        VerifyItemLedgerEntry(DocumentNo, PurchaseAmountActual);

        // TearDown.
        RollBackGeneralLedgerSetup(GeneralLedgerSetup."Payment Discount Type", GeneralLedgerSetup."Discount Calculation");
    end;

    [Test]
    [HandlerFunctions('ConfirmHandler')]
    [Scope('OnPrem')]
    procedure PurchaseAmountActualOnValeEntryWithPmtDiscount()
    var
        GeneralLedgerSetup: Record "General Ledger Setup";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        Vendor: Record Vendor;
        DocumentNo: Code[20];
        PurchaseAmountActual: Decimal;
    begin
        // Test to verify Purchase Amount (Actual) on Value Entry after posting Purchase Order With Payment Discount.

        // Setup: Create Vendor,Update General Ledger Setup,Create Purchase Order and open Purchase Order page.
        Initialize();
        LibraryPurchase.CreateVendor(Vendor);
        GeneralLedgerSetup.Get();
        UpdateGeneralLedgerSetup(
          GeneralLedgerSetup."Payment Discount Type"::"Calc. Pmt. Disc. on Lines",
          GeneralLedgerSetup."Discount Calculation"::"Line Disc. + Inv. Disc. + Payment Disc.");
        CreatePurchaseOrderWithItemCharge(PurchaseLine, Vendor."No.", LibraryRandom.RandDec(10, 2), 0, 0);  // Random for Payment Discount. % and 0 for Invoice Discount % , Line Discount %.
        PurchaseHeader.Get(PurchaseLine."Document Type", PurchaseLine."Document No.");
        OpenPurchaseOrderToCalculatePaymentDiscount(PurchaseHeader."No.");
        PurchaseAmountActual :=
          Round(PurchaseLine."Line Amount" - (PurchaseLine."Line Amount" * PurchaseHeader."Payment Discount %" / 100));

        // Exercise.
        DocumentNo := LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, true);  // True for receive and invoice.

        // Verify.
        VerifyValueEntry(DocumentNo, PurchaseAmountActual);

        // TearDown.
        RollBackGeneralLedgerSetup(GeneralLedgerSetup."Payment Discount Type", GeneralLedgerSetup."Discount Calculation");
    end;

    [Test]
    [HandlerFunctions('ConfirmHandler')]
    [Scope('OnPrem')]
    procedure PurchaseAmountActualOnILEPostedReturnOrder()
    var
        GeneralLedgerSetup: Record "General Ledger Setup";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        Vendor: Record Vendor;
        DocumentNo: Code[20];
        DocumentNo2: Code[20];
        PurchaseAmountActual: Decimal;
    begin
        // Test to verify Purchase Amount (Actual) on Item Ledger Entry after posting Purchase Return Order.

        // Setup: Create Vendor,Update General Ledger Setup,Create Purchase Return Order and open Purchase Return Order page.
        Initialize();
        LibraryPurchase.CreateVendor(Vendor);
        GeneralLedgerSetup.Get();
        UpdateGeneralLedgerSetup(
          GeneralLedgerSetup."Payment Discount Type"::"Calc. Pmt. Disc. on Lines",
          GeneralLedgerSetup."Discount Calculation"::"Line Disc. * Inv. Disc. * Payment Disc.");
        CreatePurchaseDocument(PurchaseLine, PurchaseLine."Document Type"::"Return Order", Vendor."No.");
        PurchaseHeader.Get(PurchaseLine."Document Type", PurchaseLine."Document No.");
        OpenPurchaseReturnOrderToCalculatePaymentDiscount(PurchaseHeader."No.");
        PurchaseAmountActual :=
          Round(PurchaseLine."Line Amount" - (PurchaseLine."Line Amount" * PurchaseHeader."Payment Discount %" / 100));
        DocumentNo := GetPostedDocumentNo(PurchaseHeader."Return Shipment No. Series");

        // Exercise.
        DocumentNo2 := LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, true);  // True for receive and invoice.

        // Verify.
        VerifyItemLedgerEntry(DocumentNo, -PurchaseAmountActual);
        VerifyValueEntry(DocumentNo2, -PurchaseAmountActual);

        // TearDown.
        RollBackGeneralLedgerSetup(GeneralLedgerSetup."Payment Discount Type", GeneralLedgerSetup."Discount Calculation");
    end;

    [Test]
    [HandlerFunctions('ConfirmHandler')]
    [Scope('OnPrem')]
    procedure PurchaseAmountActualOnValueEntryPostedCreditMemo()
    var
        GeneralLedgerSetup: Record "General Ledger Setup";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        Vendor: Record Vendor;
        DocumentNo: Code[20];
        PurchaseAmountActual: Decimal;
    begin
        // Test to verify Purchase Amount (Actual) on Value Entry after posting Purchase Credit Memo.

        // Setup: Create Vendor,Update General Ledger Setup,Create Purchase Credit Memo and open Purchase Credit Memo page.
        Initialize();
        LibraryPurchase.CreateVendor(Vendor);
        GeneralLedgerSetup.Get();
        UpdateGeneralLedgerSetup(
          GeneralLedgerSetup."Payment Discount Type"::"Calc. Pmt. Disc. on Lines",
          GeneralLedgerSetup."Discount Calculation"::"Line Disc. * Inv. Disc. * Payment Disc.");
        CreatePurchaseDocument(PurchaseLine, PurchaseLine."Document Type"::"Credit Memo", Vendor."No.");
        PurchaseHeader.Get(PurchaseLine."Document Type", PurchaseLine."Document No.");
        OpenPurchaseCreditMemoToCalculatePaymentDiscount(PurchaseHeader."No.");
        PurchaseAmountActual :=
          Round(PurchaseLine."Line Amount" - (PurchaseLine."Line Amount" * PurchaseHeader."Payment Discount %" / 100));

        // Exercise.
        DocumentNo := LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, true);  // True for receive and invoice.

        // Verify.
        VerifyValueEntry(DocumentNo, -PurchaseAmountActual);

        // TearDown.
        RollBackGeneralLedgerSetup(GeneralLedgerSetup."Payment Discount Type", GeneralLedgerSetup."Discount Calculation");
    end;

    [Test]
    [HandlerFunctions('ConfirmHandler')]
    [Scope('OnPrem')]
    procedure PurchaseAmountActualOnILEPostedPurchaseOrder()
    var
        GeneralLedgerSetup: Record "General Ledger Setup";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        Vendor: Record Vendor;
        DocumentNo: Code[20];
        DocumentNo2: Code[20];
        PurchaseAmountActual: Decimal;
    begin
        // Test to verify Purchase Amount (Actual) on Item Ledger Entry after posting Purchase Order.

        // Setup: Create Vendor,Update General Ledger Setup,Create Purchase Order and open Purchase Order page.
        Initialize();
        LibraryPurchase.CreateVendor(Vendor);
        GeneralLedgerSetup.Get();
        UpdateGeneralLedgerSetup(
          GeneralLedgerSetup."Payment Discount Type"::"Calc. Pmt. Disc. on Lines",
          GeneralLedgerSetup."Discount Calculation"::"Line Disc. * Inv. Disc. * Payment Disc.");
        CreatePurchaseDocument(PurchaseLine, PurchaseLine."Document Type"::Order, Vendor."No.");
        PurchaseHeader.Get(PurchaseLine."Document Type", PurchaseLine."Document No.");
        OpenPurchaseOrderToCalculatePaymentDiscount(PurchaseHeader."No.");
        PurchaseAmountActual :=
          Round(PurchaseLine."Line Amount" - (PurchaseLine."Line Amount" * PurchaseHeader."Payment Discount %" / 100));
        DocumentNo := GetPostedDocumentNo(PurchaseHeader."Receiving No. Series");

        // Exercise.
        DocumentNo2 := LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, true);  // True for receive and invoice.

        // Verify.
        VerifyItemLedgerEntry(DocumentNo, PurchaseAmountActual);
        VerifyValueEntry(DocumentNo2, PurchaseAmountActual);

        // TearDown.
        RollBackGeneralLedgerSetup(GeneralLedgerSetup."Payment Discount Type", GeneralLedgerSetup."Discount Calculation");
    end;

    [Test]
    [HandlerFunctions('ConfirmHandler')]
    [Scope('OnPrem')]
    procedure PurchaseAmountActualOnValueEntryPostedPurchInv()
    var
        GeneralLedgerSetup: Record "General Ledger Setup";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        Vendor: Record Vendor;
        DocumentNo: Code[20];
        PurchaseAmountActual: Decimal;
    begin
        // Test to verify Purchase Amount (Actual) on Value Entry after posting Purchase Invoice.

        // Setup: Create Vendor,Update General Ledger Setup,Create Purchase Invoice and open Purchase Invoice page.
        Initialize();
        LibraryPurchase.CreateVendor(Vendor);
        GeneralLedgerSetup.Get();
        UpdateGeneralLedgerSetup(
          GeneralLedgerSetup."Payment Discount Type"::"Calc. Pmt. Disc. on Lines",
          GeneralLedgerSetup."Discount Calculation"::"Line Disc. * Inv. Disc. * Payment Disc.");
        CreatePurchaseDocument(PurchaseLine, PurchaseLine."Document Type"::Invoice, Vendor."No.");
        PurchaseHeader.Get(PurchaseLine."Document Type", PurchaseLine."Document No.");
        OpenPurchaseInvoiceToCalculatePaymentDiscount(PurchaseHeader."No.");
        PurchaseAmountActual :=
          Round(PurchaseLine."Line Amount" - (PurchaseLine."Line Amount" * PurchaseHeader."Payment Discount %" / 100));

        // Exercise.
        DocumentNo := LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, true);  // True for receive and invoice.

        // Verify.
        VerifyValueEntry(DocumentNo, PurchaseAmountActual);

        // TearDown.
        RollBackGeneralLedgerSetup(GeneralLedgerSetup."Payment Discount Type", GeneralLedgerSetup."Discount Calculation");
    end;

    [Test]
    [HandlerFunctions('ConfirmHandler,PurchaseDocumentTestRequestPageHandler')]
    [Scope('OnPrem')]
    procedure PaymentDiscountOnPurchaseInvoiceTestReport()
    var
        GeneralLedgerSetup: Record "General Ledger Setup";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        Vendor: Record Vendor;
    begin
        // Test to verify Payment Discount Amount on Purchase Document - Test report on Purchase Invoice.

        // Setup: Create Vendor,Update General Ledger Setup,Create Purchase Invoice and open Purchase Invoice page.
        Initialize();
        LibraryPurchase.CreateVendor(Vendor);
        GeneralLedgerSetup.Get();
        UpdateGeneralLedgerSetup(
          GeneralLedgerSetup."Payment Discount Type"::"Calc. Pmt. Disc. on Lines",
          GeneralLedgerSetup."Discount Calculation"::"Line Disc. * Inv. Disc. * Payment Disc.");
        CreatePurchaseDocument(PurchaseLine, PurchaseLine."Document Type"::Invoice, Vendor."No.");
        PurchaseHeader.Get(PurchaseLine."Document Type", PurchaseLine."Document No.");
        OpenPurchaseInvoiceToCalculatePaymentDiscount(PurchaseHeader."No.");
        LibraryVariableStorage.Enqueue(Vendor."No.");  // Enqueue for PurchaseDocumentTestRequestPageHandler.
        Commit();  // Commit requires to run report.

        // Exercise.
        REPORT.Run(REPORT::"Purchase Document - Test");  // Opens PurchaseDocumentTestRequestPageHandler.

        // Verify: Verify Payment Discount Amount on Purchase Document - Test report.
        VerifyValuesOnReport(
          SumPmtDiscRcdAmountCap, Round(PurchaseLine."Line Amount" * PurchaseHeader."Payment Discount %" / 100));

        // TearDown.
        RollBackGeneralLedgerSetup(GeneralLedgerSetup."Payment Discount Type", GeneralLedgerSetup."Discount Calculation");
    end;

    [Test]
    [HandlerFunctions('ConfirmHandler,PurchaseDocumentTestRequestPageHandler')]
    [Scope('OnPrem')]
    procedure PaymentDiscountOnPurchaseCreditMemoTestReport()
    var
        GeneralLedgerSetup: Record "General Ledger Setup";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        Vendor: Record Vendor;
    begin
        // Test to verify Payment Discount Amount on Purchase Document - Test report on Purchase Credit Memo.

        // Setup: Create Vendor,Update General Ledger Setup,Create Purchase Credit Memo and open Purchase Credit Memo page.
        Initialize();
        LibraryPurchase.CreateVendor(Vendor);
        GeneralLedgerSetup.Get();
        UpdateGeneralLedgerSetup(
          GeneralLedgerSetup."Payment Discount Type"::"Calc. Pmt. Disc. on Lines",
          GeneralLedgerSetup."Discount Calculation"::"Line Disc. * Inv. Disc. * Payment Disc.");
        CreatePurchaseDocument(PurchaseLine, PurchaseLine."Document Type"::"Credit Memo", Vendor."No.");
        PurchaseHeader.Get(PurchaseLine."Document Type", PurchaseLine."Document No.");
        OpenPurchaseCreditMemoToCalculatePaymentDiscount(PurchaseHeader."No.");
        LibraryVariableStorage.Enqueue(Vendor."No.");  // Enqueue for PurchaseDocumentTestRequestPageHandler.
        Commit();  // Commit requires to run report.

        // Exercise.
        REPORT.Run(REPORT::"Purchase Document - Test");  // Opens PurchaseDocumentTestRequestPageHandler.

        // Verify: Verify Payment Discount Amount on Purchase Document - Test report.
        VerifyValuesOnReport(
          SumPmtDiscRcdAmountCap, Round(PurchaseLine."Line Amount" * PurchaseHeader."Payment Discount %" / 100));

        // TearDown.
        RollBackGeneralLedgerSetup(GeneralLedgerSetup."Payment Discount Type", GeneralLedgerSetup."Discount Calculation");
    end;

    [Test]
    [HandlerFunctions('ConfirmHandler,SalesDocumentTestRequestPageHandler')]
    [Scope('OnPrem')]
    procedure PaymentDiscountOnSalesCreditMemoTestReport()
    var
        Customer: Record Customer;
        GeneralLedgerSetup: Record "General Ledger Setup";
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
    begin
        // Test to verify Payment Discount Amount on Sales Document - Test report on Sales Credit Memo.

        // Setup: Create Customer,Update General Ledger Setup,Create Sales Credit Memo and open Sales Credit Memo page.
        Initialize();
        LibrarySales.CreateCustomer(Customer);
        GeneralLedgerSetup.Get();
        UpdateGeneralLedgerSetup(
          GeneralLedgerSetup."Payment Discount Type"::"Calc. Pmt. Disc. on Lines",
          GeneralLedgerSetup."Discount Calculation"::"Line Disc. * Inv. Disc. * Payment Disc.");
        CreateSalesDocument(SalesLine, SalesHeader."Document Type"::"Credit Memo", Customer."No.", LibraryRandom.RandDec(10, 2));  // Random for Payment Discount %.
        SalesHeader.Get(SalesLine."Document Type", SalesLine."Document No.");
        OpenSalesCreditMemoToCalculatePaymentDiscount(SalesHeader."No.");
        LibraryVariableStorage.Enqueue(Customer."No.");  // Enqueue for SalesDocumentTestRequestPageHandler.
        Commit();  // Commit requires to run report.

        // Exercise.
        REPORT.Run(REPORT::"Sales Document - Test");  // Opens SalesDocumentTestRequestPageHandler.

        // Verify: Verify Payment Discount Amount on Sales Document - Test report.
        VerifyValuesOnReport(
          SalesLinePmtDiscGivenAmountCap, Round(SalesLine."Line Amount" * SalesHeader."Payment Discount %" / 100));

        // TearDown.
        RollBackGeneralLedgerSetup(GeneralLedgerSetup."Payment Discount Type", GeneralLedgerSetup."Discount Calculation");
    end;

    [Test]
    [HandlerFunctions('ConfirmHandler,ServiceStatisticsPageHandler')]
    [Scope('OnPrem')]
    procedure PaymentDiscountOnServiceInvoiceStatisticsNM()
    var
        Customer: Record Customer;
        GeneralLedgerSetup: Record "General Ledger Setup";
        ServiceHeader: Record "Service Header";
    begin
        // Test to verify Payment Discount Amount on Service Statistics Page.

        // Setup: Create Customer,Update General Ledger Setup,Create Service Invoice and open Service Invoice page.
        Initialize();
        LibrarySales.CreateCustomer(Customer);
        GeneralLedgerSetup.Get();
        UpdateGeneralLedgerSetup(
          GeneralLedgerSetup."Payment Discount Type"::"Calc. Pmt. Disc. on Lines",
          GeneralLedgerSetup."Discount Calculation"::"Line Disc. * Inv. Disc. + Payment Disc.");
        CreateServiceDocumentAndCalculatePmtDiscount(ServiceHeader, ServiceHeader."Document Type"::Invoice, Customer."No.");

        // Exercise.
        OpenServiceInvoiceStatisticsNM(ServiceHeader."No.");

        // Verify: Verification done in ServiceStatisticsPageHandler.

        // TearDown.
        RollBackGeneralLedgerSetup(GeneralLedgerSetup."Payment Discount Type", GeneralLedgerSetup."Discount Calculation");
    end;

    [Test]
    [HandlerFunctions('ConfirmHandler,ServiceStatisticsPageHandler')]
    [Scope('OnPrem')]
    procedure PaymentDiscountOnServiceCreditMemoStatisticsNM()
    var
        Customer: Record Customer;
        GeneralLedgerSetup: Record "General Ledger Setup";
        ServiceHeader: Record "Service Header";
    begin
        // Test to verify Payment Discount Amount on Service Credit Memo Statistics Page.

        // Setup: Create Customer,Update General Ledger Setup,Create Service Credit Memo and open Service Credit Memo page.
        Initialize();
        LibrarySales.CreateCustomer(Customer);
        GeneralLedgerSetup.Get();
        UpdateGeneralLedgerSetup(
          GeneralLedgerSetup."Payment Discount Type"::"Calc. Pmt. Disc. on Lines",
          GeneralLedgerSetup."Discount Calculation"::"Line Disc. * Inv. Disc. + Payment Disc.");
        CreateServiceDocumentAndCalculatePmtDiscount(ServiceHeader, ServiceHeader."Document Type"::"Credit Memo", Customer."No.");

        // Exercise.
        OpenServiceCreditMemoStatisticsNM(ServiceHeader."No.");

        // Verify: Verification done in ServiceStatisticsPageHandler.

        // TearDown.
        RollBackGeneralLedgerSetup(GeneralLedgerSetup."Payment Discount Type", GeneralLedgerSetup."Discount Calculation");
    end;

    [Test]
    [Scope('OnPrem')]
    procedure RecalculateInvoiceDiscAfterReleaseSalesDocument()
    var
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
    begin
        // [FEATURE] [Sales][Invoice Discount]
        // [SCENARIO 376123] Field "Recalculate Invoice Disc." of "Sales Header" should be FALSE after releasing document
        Initialize();

        // [GIVEN] Sales order with sales line
        LibrarySales.CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::Order, LibrarySales.CreateCustomerNo());
        LibrarySales.CreateSalesLine(
          SalesLine, SalesHeader, SalesLine.Type::Item, LibraryInventory.CreateItemNo(), LibraryRandom.RandInt(100));

        LibrarySales.SetCalcInvDiscount(true);

        // [WHEN] Release sales document
        LibrarySales.ReleaseSalesDocument(SalesHeader);

        // [THEN] "Recalculate Invoice Disc." = FALSE
        SalesHeader.CalcFields("Recalculate Invoice Disc.");
        SalesHeader.TestField("Recalculate Invoice Disc.", false);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure RecalculateInvoiceDiscAfterReleasePurchaseDocument()
    var
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
    begin
        // [FEATURE] [Purchase][Invoice Discount]
        // [SCENARIO 376123] Field "Recalculate Invoice Disc." of "Purchase Header" should be FALSE after releasing document
        Initialize();

        // [GIVEN] Purchase order with purchase line
        LibraryPurchase.CreatePurchHeader(PurchaseHeader, PurchaseHeader."Document Type"::Order, LibraryPurchase.CreateVendorNo());
        LibraryPurchase.CreatePurchaseLine(
          PurchaseLine, PurchaseHeader, PurchaseLine.Type::Item, LibraryInventory.CreateItemNo(), LibraryRandom.RandInt(100));

        LibraryPurchase.SetCalcInvDiscount(true);

        // [WHEN] Release purchase document
        LibraryPurchase.ReleasePurchaseDocument(PurchaseHeader);

        // [THEN] "Recalculate Invoice Disc." = FALSE
        PurchaseHeader.CalcFields("Recalculate Invoice Disc.");
        PurchaseHeader.TestField("Recalculate Invoice Disc.", false);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure SalesOrderFromSalesQuotePaymentDiscount()
    var
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        SalesReceivablesSetup: Record "Sales & Receivables Setup";
        SalesQuoteLineAmount: Decimal;
    begin
        // [FEATURE] [Sales] [Quote]
        // [SCENARIO 256684] The Payment Discount is taken into account when a Sales Order is created from a Sales Quote.
        Initialize();
        UpdateSalesReceivablesSetup(false, SalesReceivablesSetup."Credit Warnings"::"No Warning");

        // [GIVEN] Sales Quote "Q" for Customer with Payment Discount with Sales Line.
        LibrarySales.CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::Quote, CreateCustomerWithPaymentTermsWithDiscount());
        LibrarySales.CreateSalesLine(SalesLine, SalesHeader, SalesLine.Type::Item, CreateItem(), LibraryRandom.RandInt(10));

        // [GIVEN] Sales Line has Amount "A" after the Payment Discount is taken into account.
        ModifyGLSetupForPaymentDiscount();
        LibrarySales.CalcSalesDiscount(SalesHeader);
        SalesLine.Get(SalesLine."Document Type", SalesLine."Document No.", SalesLine."Line No.");
        SalesQuoteLineAmount := SalesLine.Amount;

        // [WHEN] Create Sales Order "O" form "Q".
        CODEUNIT.Run(CODEUNIT::"Sales-Quote to Order", SalesHeader);

        // [THEN] "O" has SalesLine where Amount = "A".
        FindSalesLineCreatedFromQuote(SalesLine, SalesHeader."No.");
        SalesLine.TestField(Amount, SalesQuoteLineAmount);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure PurchOrderFromPurchQuotePaymentDiscount()
    var
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        PurchaseQuoteLineAmount: Decimal;
    begin
        // [FEATURE] [Purchase] [Quote]
        // [SCENARIO 256684] The Payment Discount is taken into account when a Purchase Order is created from a Purchase Quote.
        Initialize();
        UpdatePurchasesPayablesSetup();

        // [GIVEN] Purchase Quote "Q" for Vendor with Payment Discount with Purchase Line.
        LibraryPurchase.CreatePurchHeader(PurchaseHeader, PurchaseHeader."Document Type"::Quote, CreateVendorWithPaymentTermsWithDiscount());
        LibraryPurchase.CreatePurchaseLine(PurchaseLine, PurchaseHeader, PurchaseLine.Type::Item, CreateItem(), LibraryRandom.RandInt(10));

        // [GIVEN] Purchase Line has Amount "A" after the Payment Discount is taken into account.
        ModifyGLSetupForPaymentDiscount();
        LibraryPurchase.CalcPurchaseDiscount(PurchaseHeader);
        PurchaseLine.Get(PurchaseLine."Document Type", PurchaseLine."Document No.", PurchaseLine."Line No.");
        PurchaseQuoteLineAmount := PurchaseLine.Amount;

        // [WHEN] Create Sales Order "O" form "Q".
        CODEUNIT.Run(CODEUNIT::"Purch.-Quote to Order", PurchaseHeader);

        // [THEN] "O" has SalesLine where Amount = "A".
        FindPurchLineCreatedFromQuote(PurchaseLine, PurchaseHeader."No.");
        PurchaseLine.TestField(Amount, PurchaseQuoteLineAmount);
    end;

    [Test]
    [HandlerFunctions('ConfirmHandler')]
    procedure PurchOrderWithDistributedItemChargeAndPaymentDiscount()
    var
        Item: array[2] of Record Item;
        ItemCharge: Record "Item Charge";
        PurchaseHeaderOrder: Record "Purchase Header";
        PurchaseLineOrder: Record "Purchase Line";
        PurchaseHeaderInvoice: Record "Purchase Header";
        PurchaseLineInvoice: Record "Purchase Line";
        PurchRcptLine: Record "Purch. Rcpt. Line";
        ItemChargeAssignmentPurch: Record "Item Charge Assignment (Purch)";
        ValueEntry: Record "Value Entry";
        ReceiptNo: Code[20];
        i: Integer;
    begin
        // [FEATURE] [Purchase] [Item Charge]
        // [SCENARIO 418830] Payment discount amount for item charge is distributed among several purchase receipt lines.
        Initialize();

        // [GIVEN] Enable discounts.
        UpdatePurchasesPayablesSetup();

        // [GIVEN] Purchase order with two lines - items "I1" and "I2".
        // [GIVEN] Post the order as Receive.
        LibraryPurchase.CreatePurchHeader(PurchaseHeaderOrder, PurchaseHeaderOrder."Document Type"::Order, '');
        for i := 1 to ArrayLen(Item) do begin
            LibraryInventory.CreateItem(Item[i]);
            LibraryPurchase.CreatePurchaseLine(PurchaseLineOrder, PurchaseHeaderOrder, PurchaseLineOrder.Type::Item, Item[i]."No.", 1);
        end;
        ReceiptNo := LibraryPurchase.PostPurchaseDocument(PurchaseHeaderOrder, true, false);

        // [GIVEN] Purchase invoice with 10% payment discount.
        // [GIVEN] Create a line for item charge, quantity = 1, amount = 1000.
        CreatePurchaseHeader(PurchaseHeaderInvoice, PurchaseHeaderInvoice."Document Type"::Invoice, '', 10);
        LibraryInventory.CreateItemCharge(ItemCharge);
        LibraryPurchase.CreatePurchaseLine(
          PurchaseLineInvoice, PurchaseHeaderInvoice, PurchaseLineInvoice.Type::"Charge (Item)", ItemCharge."No.", 1);
        PurchaseLineInvoice.Validate("Direct Unit Cost", 1000);
        PurchaseLineInvoice.Modify(true);

        // [GIVEN] Distribute the item charge equally among purchase receipt lines "I1" and "I2", 0.5 to each.
        for i := 1 to ArrayLen(Item) do begin
            PurchRcptLine.SetRange("Document No.", ReceiptNo);
            PurchRcptLine.SetRange("No.", Item[i]."No.");
            PurchRcptLine.FindFirst();
            LibraryPurchase.CreateItemChargeAssignment(
              ItemChargeAssignmentPurch, PurchaseLineInvoice, ItemCharge,
              ItemChargeAssignmentPurch."Applies-to Doc. Type"::Receipt, PurchRcptLine."Document No.", PurchRcptLine."Line No.",
              PurchRcptLine."No.", 0.5, PurchaseLineInvoice."Direct Unit Cost");
            ItemChargeAssignmentPurch.Insert(true);
        end;

        // [GIVEN] Calculate payment discounts.
        ModifyGLSetupForPaymentDiscount();
        OpenPurchaseInvoiceToCalculatePaymentDiscount(PurchaseHeaderInvoice."No.");

        // [WHEN] Post the purchase invoice.
        PurchaseHeaderInvoice.Find();
        LibraryPurchase.PostPurchaseDocument(PurchaseHeaderInvoice, true, true);

        // [THEN] The amount of 900 (1000 - 10%) is equally assigned to both "I1" and "I2", 450 to each.
        for i := 1 to ArrayLen(Item) do begin
            ValueEntry.SetRange("Item No.", Item[i]."No.");
            ValueEntry.CalcSums("Cost Amount (Actual)");
            ValueEntry.TestField("Cost Amount (Actual)", 450);
        end;
    end;

    [Test]
    [HandlerFunctions('SalesPaymentDiscountStatisticsPageHandler')]
    [Scope('OnPrem')]
    procedure SalesPaymentDiscountWithPricesIncludingVAT()
    begin
        VerifySalesPaymentDiscountTotals(true);
    end;

    [Test]
    [HandlerFunctions('SalesPaymentDiscountStatisticsPageHandler')]
    [Scope('OnPrem')]
    procedure SalesPaymentDiscountWithPricesExcludingVAT()
    begin
        VerifySalesPaymentDiscountTotals(false);
    end;

    [Test]
    [HandlerFunctions('PurchasePaymentDiscountStatisticsPageHandler')]
    [Scope('OnPrem')]
    procedure PurchasePaymentDiscountWithPricesIncludingVAT()
    begin
        VerifyPurchasePaymentDiscountTotals(true);
    end;

    [Test]
    [HandlerFunctions('PurchasePaymentDiscountStatisticsPageHandler')]
    [Scope('OnPrem')]
    procedure PurchasePaymentDiscountWithPricesExcludingVAT()
    begin
        VerifyPurchasePaymentDiscountTotals(false);
    end;

    local procedure VerifySalesPaymentDiscountTotals(PricesIncludingVAT: Boolean)
    var
        VATPostingSetup: Record "VAT Posting Setup";
        Item: Record Item;
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        CustomerNo: Code[20];
        UnitPrice: Decimal;
        CalculationNo: Integer;
    begin
        // [SCENARIO 656928] Payment discount reduces VAT-inclusive sales totals and statistics.
        Initialize();
        SetupVATPostingSetupAndItem(VATPostingSetup, Item);
        CustomerNo := LibrarySales.CreateCustomerWithVATBusPostingGroup(VATPostingSetup."VAT Bus. Posting Group");
        SetupPaymentDiscountOnLines();
        LibrarySales.CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::Invoice, CustomerNo);
        SalesHeader.Validate("Prices Including VAT", PricesIncludingVAT);
        SalesHeader.Validate("Payment Discount %", 20);
        SalesHeader.Modify(true);
        LibrarySales.CreateSalesLine(SalesLine, SalesHeader, SalesLine.Type::Item, Item."No.", 1);
        UnitPrice := 1000;
        if PricesIncludingVAT then
            UnitPrice := 1200;
        SalesLine.Validate("Unit Price", UnitPrice);
        SalesLine.Modify(true);

        for CalculationNo := 1 to 2 do begin
            CODEUNIT.Run(CODEUNIT::"Sales-Calc. Discount", SalesLine);
            SalesLine.Find();
            SalesLine.TestField("Pmt. Discount Amount", UnitPrice * 0.2);
            SalesLine.TestField(Amount, 800);
            SalesLine.TestField("VAT Base Amount", 800);
            SalesLine.TestField("Amount Including VAT", 960);
        end;

        EnqueuePaymentDiscountStatistics(PricesIncludingVAT, UnitPrice);
        PAGE.Run(PAGE::"Sales Statistics", SalesHeader);
        LibraryVariableStorage.AssertEmpty();
    end;

    local procedure VerifyPurchasePaymentDiscountTotals(PricesIncludingVAT: Boolean)
    var
        VATPostingSetup: Record "VAT Posting Setup";
        Item: Record Item;
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        VendorNo: Code[20];
        UnitCost: Decimal;
        CalculationNo: Integer;
    begin
        // [SCENARIO 656928] Payment discount reduces VAT-inclusive purchase totals and statistics.
        Initialize();
        SetupVATPostingSetupAndItem(VATPostingSetup, Item);
        VendorNo := LibraryPurchase.CreateVendorWithVATBusPostingGroup(VATPostingSetup."VAT Bus. Posting Group");
        SetupPaymentDiscountOnLines();
        LibraryPurchase.CreatePurchHeader(PurchaseHeader, PurchaseHeader."Document Type"::Invoice, VendorNo);
        PurchaseHeader.Validate("Prices Including VAT", PricesIncludingVAT);
        PurchaseHeader.Validate("Payment Discount %", 20);
        PurchaseHeader.Modify(true);
        LibraryPurchase.CreatePurchaseLine(PurchaseLine, PurchaseHeader, PurchaseLine.Type::Item, Item."No.", 1);
        UnitCost := 1000;
        if PricesIncludingVAT then
            UnitCost := 1200;
        PurchaseLine.Validate("Direct Unit Cost", UnitCost);
        PurchaseLine.Modify(true);

        for CalculationNo := 1 to 2 do begin
            CODEUNIT.Run(CODEUNIT::"Purch.-Calc.Discount", PurchaseLine);
            PurchaseLine.Find();
            PurchaseLine.TestField("Pmt. Discount Amount", UnitCost * 0.2);
            PurchaseLine.TestField(Amount, 800);
            PurchaseLine.TestField("VAT Base Amount", 800);
            PurchaseLine.TestField("Amount Including VAT", 960);
        end;

        EnqueuePaymentDiscountStatistics(PricesIncludingVAT, UnitCost);
        PAGE.Run(PAGE::"Purchase Statistics", PurchaseHeader);
        LibraryVariableStorage.AssertEmpty();
    end;

    local procedure SetupVATPostingSetupAndItem(var VATPostingSetup: Record "VAT Posting Setup"; var Item: Record Item)
    begin
        LibraryERM.CreateVATPostingSetupWithAccounts(VATPostingSetup, VATPostingSetup."VAT Calculation Type"::"Normal VAT", 20);
        LibraryInventory.CreateItem(Item);
        Item.Validate("VAT Prod. Posting Group", VATPostingSetup."VAT Prod. Posting Group");
        Item.Modify(true);
    end;

    local procedure SetupPaymentDiscountOnLines()
    var
        GeneralLedgerSetup: Record "General Ledger Setup";
    begin
        UpdateGeneralLedgerSetup(
          GeneralLedgerSetup."Payment Discount Type"::"Calc. Pmt. Disc. on Lines",
          GeneralLedgerSetup."Discount Calculation"::"Line Disc. * Inv. Disc. * Payment Disc.");
    end;

    local procedure EnqueuePaymentDiscountStatistics(PricesIncludingVAT: Boolean; LineAmount: Decimal)
    begin
        LibraryVariableStorage.Enqueue(LineAmount);
        LibraryVariableStorage.Enqueue(LineAmount * 0.2);
        if PricesIncludingVAT then begin
            LibraryVariableStorage.Enqueue(960);
            LibraryVariableStorage.Enqueue(800);
        end else begin
            LibraryVariableStorage.Enqueue(800);
            LibraryVariableStorage.Enqueue(960);
        end;
    end;

    local procedure Initialize()
    begin
        LibrarySetupStorage.Restore();

        LibraryVariableStorage.Clear();
        if IsInitialize then
            exit;

        LibrarySetupStorage.Save(DATABASE::"Sales & Receivables Setup");
        LibrarySetupStorage.Save(DATABASE::"Purchases & Payables Setup");
        LibrarySetupStorage.Save(DATABASE::"General Ledger Setup");

        IsInitialize := true;
    end;

    local procedure CreatePurchaseDocument(var PurchaseLine: Record "Purchase Line"; DocumentType: Enum "Purchase Document Type"; VendorNo: Code[20])
    var
        Item: Record Item;
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine2: Record "Purchase Line";
    begin
        CreatePurchaseHeader(
          PurchaseHeader, DocumentType, VendorNo, LibraryRandom.RandDec(10, 2));  // Random for Payment Discount %.
        PurchaseHeader.Validate("Vendor Cr. Memo No.", LibraryUtility.GenerateGUID());
        PurchaseHeader.Modify(true);
        CreatePurchaseLine(PurchaseLine, PurchaseHeader, PurchaseLine.Type::Item, LibraryInventory.CreateItem(Item));
        CreatePurchaseLine(PurchaseLine2, PurchaseHeader, PurchaseLine.Type::Item, LibraryInventory.CreateItem(Item));
    end;

    local procedure CreatePurchaseHeader(var PurchaseHeader: Record "Purchase Header"; DocumentType: Enum "Purchase Document Type"; VendorNo: Code[20]; PaymentDiscountPct: Decimal)
    begin
        LibraryPurchase.CreatePurchHeader(PurchaseHeader, DocumentType, VendorNo);
        PurchaseHeader.Validate("Payment Discount %", PaymentDiscountPct);
        PurchaseHeader.Modify(true);
    end;

    local procedure CreatePurchaseLine(var PurchaseLine: Record "Purchase Line"; PurchaseHeader: Record "Purchase Header"; Type: Enum "Purchase Line Type"; No: Code[20])
    begin
        LibraryPurchase.CreatePurchaseLine(PurchaseLine, PurchaseHeader, Type, No, LibraryRandom.RandDec(10, 2));  // Random for Quantity.
        PurchaseLine.Validate("Direct Unit Cost", LibraryRandom.RandDec(100, 2));
        PurchaseLine.Modify(true);
    end;

    local procedure CreatePurchaseLineDiscount(Item: Record Item; VendorNo: Code[20]; LineDiscountPct: Decimal)
    var
        PriceListLine: Record "Price List Line";
    begin
        LibraryPriceCalculation.CreatePurchDiscountLine(
            PriceListLine, '', "Price Source Type"::Vendor, VendorNo, "Price Asset Type"::Item, Item."No.");
        PriceListLine.Validate("Starting Date", WorkDate());
        PriceListLine.Validate("Unit of Measure Code", Item."Base Unit of Measure");
        PriceListLine.Validate("Line Discount %", LineDiscountPct);
        PriceListLine.Status := "Price Status"::Active;
        PriceListLine.Modify(true);
    end;

    local procedure CreatePurchaseOrderWithItemCharge(var PurchaseLine: Record "Purchase Line"; VendorNo: Code[20]; PaymentDiscountPct: Decimal; DiscountPct: Decimal; LineDiscountPct: Decimal)
    var
        Item: Record Item;
        ItemCharge: Record "Item Charge";
        ItemChargeAssignmentPurch: Record "Item Charge Assignment (Purch)";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine2: Record "Purchase Line";
    begin
        LibraryInventory.CreateItem(Item);
        LibraryInventory.CreateItemCharge(ItemCharge);
        CreateVendorInvoiceDisc(VendorNo, DiscountPct);
        CreatePurchaseLineDiscount(Item, VendorNo, LineDiscountPct);
        CreatePurchaseHeader(PurchaseHeader, PurchaseHeader."Document Type"::Order, VendorNo, PaymentDiscountPct);
        CreatePurchaseLine(PurchaseLine, PurchaseHeader, PurchaseLine.Type::Item, Item."No.");
        CreatePurchaseLine(PurchaseLine2, PurchaseHeader, PurchaseLine2.Type::"Charge (Item)", ItemCharge."No.");
        LibraryInventory.CreateItemChargeAssignPurchase(
          ItemChargeAssignmentPurch, PurchaseLine2, PurchaseLine2."Document Type",
          PurchaseLine2."Document No.", PurchaseLine2."Line No.", ItemCharge."No.");
    end;

    local procedure CreateSalesDocument(var SalesLine: Record "Sales Line"; DocumentType: Enum "Sales Document Type"; CustomerNo: Code[20]; PaymentDiscountPct: Decimal)
    var
        SalesHeader: Record "Sales Header";
    begin
        LibrarySales.CreateSalesHeader(SalesHeader, DocumentType, CustomerNo);
        SalesHeader.Validate("Payment Discount %", PaymentDiscountPct);
        SalesHeader.Modify(true);
        CreateSalesLine(SalesLine, SalesHeader);
    end;

    local procedure CreateSalesLine(var SalesLine: Record "Sales Line"; SalesHeader: Record "Sales Header")
    var
        Item: Record Item;
    begin
        LibrarySales.CreateSalesLine(
          SalesLine, SalesHeader, SalesLine.Type::Item,
          LibraryInventory.CreateItem(Item), LibraryRandom.RandDec(10, 2));  // Random for Quantity.
        SalesLine.Validate("Unit Price", LibraryRandom.RandDec(100, 2));
        SalesLine.Modify(true);
    end;

    local procedure CreateServiceDocument(var ServiceLine: Record "Service Line"; ServiceHeader: Record "Service Header"; DocumentType: Enum "Service Document Type"; CustomerNo: Code[20])
    begin
        LibraryService.CreateServiceHeader(ServiceHeader, DocumentType, CustomerNo);
        ServiceHeader.Validate("Payment Discount %", LibraryRandom.RandDec(10, 2));
        ServiceHeader.Modify(true);
        CreateServiceLine(ServiceLine, ServiceHeader);
    end;

    local procedure CreateServiceDocumentAndCalculatePmtDiscount(var ServiceHeader: Record "Service Header"; DocumentType: Enum "Service Document Type"; CustomerNo: Code[20])
    var
        ServiceLine: Record "Service Line";
        ServiceLine2: Record "Service Line";
        PaymentDiscountAmount: Decimal;
    begin
        CreateServiceDocument(ServiceLine, ServiceHeader, DocumentType, CustomerNo);
        ServiceHeader.Get(ServiceLine."Document Type", ServiceLine."Document No.");
        CreateServiceLine(ServiceLine2, ServiceHeader);
        PaymentDiscountAmount := (ServiceLine.Amount + ServiceLine2.Amount) * ServiceHeader."Payment Discount %" / 100;
        LibraryVariableStorage.Enqueue(PaymentDiscountAmount);  // Enqueue for ServiceStatisticsModalPageHandler.
    end;

    local procedure CreateServiceLine(var ServiceLine: Record "Service Line"; ServiceHeader: Record "Service Header")
    var
        Item: Record Item;
    begin
        LibraryService.CreateServiceLine(ServiceLine, ServiceHeader, ServiceLine.Type::Item, LibraryInventory.CreateItem(Item));
        ServiceLine.Validate(Quantity, LibraryRandom.RandDec(10, 2));
        ServiceLine.Validate("Unit Price", LibraryRandom.RandDec(100, 2));
        ServiceLine.Modify(true);
    end;

    local procedure CreateVendorInvoiceDisc(VendorNo: Code[20]; DiscountPct: Decimal)
    var
        VendorInvoiceDisc: Record "Vendor Invoice Disc.";
    begin
        LibraryERM.CreateInvDiscForVendor(VendorInvoiceDisc, VendorNo, '', 0);  // Blank for currency, 0 for minimum amount.
        VendorInvoiceDisc.Validate("Discount %", DiscountPct);
        VendorInvoiceDisc.Modify(true);
    end;

    local procedure CreateCustomerWithPaymentTermsWithDiscount(): Code[20]
    var
        Customer: Record Customer;
    begin
        LibrarySales.CreateCustomer(Customer);
        Customer.Validate("Payment Terms Code", CreatePaymentTermsWithDiscount());
        Customer.Modify(true);
        exit(Customer."No.");
    end;

    local procedure CreateVendorWithPaymentTermsWithDiscount(): Code[20]
    var
        Vendor: Record Vendor;
    begin
        LibraryPurchase.CreateVendor(Vendor);
        Vendor.Validate("Payment Terms Code", CreatePaymentTermsWithDiscount());
        Vendor.Modify(true);
        exit(Vendor."No.");
    end;

    local procedure CreatePaymentTermsWithDiscount(): Code[10]
    var
        PaymentTerms: Record "Payment Terms";
    begin
        LibraryERM.FindPaymentTerms(PaymentTerms);
        PaymentTerms.Validate("Discount %", LibraryRandom.RandDec(99, 2));
        PaymentTerms.Modify(true);
        exit(PaymentTerms.Code);
    end;

    local procedure CreateItem(): Code[20]
    var
        Item: Record Item;
    begin
        LibraryInventory.CreateItem(Item);
        Item.Validate("Last Direct Cost", LibraryRandom.RandInt(100));  // Using RANDOM value for Unit Price.
        Item.Validate("Unit Price", LibraryRandom.RandDec(100, 2));
        Item.Modify(true);
        exit(Item."No.");
    end;

    local procedure GetPostedDocumentNo(NoSeriesCode: Code[20]): Code[20]
    var
        NoSeries: Codeunit "No. Series";
    begin
        exit(NoSeries.PeekNextNo(NoSeriesCode));
    end;

    local procedure FindSalesLineCreatedFromQuote(var SalesLine: Record "Sales Line"; QuoteNo: Code[20])
    var
        SalesHeader: Record "Sales Header";
    begin
        SalesHeader.SetRange("Quote No.", QuoteNo);
        SalesHeader.FindFirst();
        SalesLine.SetRange("Document Type", SalesLine."Document Type"::Order);
        SalesLine.SetRange("Document No.", SalesHeader."No.");
        SalesLine.FindFirst();
    end;

    local procedure FindPurchLineCreatedFromQuote(var PurchaseLine: Record "Purchase Line"; QuoteNo: Code[20])
    var
        PurchaseHeader: Record "Purchase Header";
    begin
        PurchaseHeader.SetRange("Quote No.", QuoteNo);
        PurchaseHeader.FindFirst();
        PurchaseLine.SetRange("Document Type", PurchaseLine."Document Type"::Order);
        PurchaseLine.SetRange("Document No.", PurchaseHeader."No.");
        PurchaseLine.FindFirst();
    end;

    local procedure OpenPurchaseCreditMemoToCalculatePaymentDiscount(No: Code[20])
    var
        PurchaseCreditMemo: TestPage "Purchase Credit Memo";
    begin
        PurchaseCreditMemo.OpenEdit();
        PurchaseCreditMemo.FILTER.SetFilter("No.", No);
        PurchaseCreditMemo.CalculateInvoiceDiscount.Invoke();
        PurchaseCreditMemo.Close();
    end;

    local procedure OpenPurchaseInvoiceToCalculatePaymentDiscount(No: Code[20])
    var
        PurchaseInvoice: TestPage "Purchase Invoice";
    begin
        PurchaseInvoice.OpenEdit();
        PurchaseInvoice.FILTER.SetFilter("No.", No);
        PurchaseInvoice.CalculateInvoiceDiscount.Invoke();
        PurchaseInvoice.Close();
    end;

    local procedure OpenPurchaseOrderToCalculatePaymentDiscount(No: Code[20])
    var
        PurchaseOrder: TestPage "Purchase Order";
    begin
        PurchaseOrder.OpenEdit();
        PurchaseOrder.FILTER.SetFilter("No.", No);
        PurchaseOrder.CalculateInvoiceDiscount.Invoke();
        PurchaseOrder.Close();
    end;

    local procedure OpenPurchaseReturnOrderToCalculatePaymentDiscount(No: Code[20])
    var
        PurchaseReturnOrder: TestPage "Purchase Return Order";
    begin
        PurchaseReturnOrder.OpenEdit();
        PurchaseReturnOrder.FILTER.SetFilter("No.", No);
        PurchaseReturnOrder.CalculateInvoiceDiscount.Invoke();
        PurchaseReturnOrder.Close();
    end;

    local procedure OpenSalesCreditMemoToCalculatePaymentDiscount(No: Code[20])
    var
        SalesCreditMemo: TestPage "Sales Credit Memo";
    begin
        SalesCreditMemo.OpenEdit();
        SalesCreditMemo.FILTER.SetFilter("No.", No);
        SalesCreditMemo.CalculateInvoiceDiscount.Invoke();
        SalesCreditMemo.Close();
    end;

    local procedure OpenSalesInvoiceSalesStatistics(No: Code[20])
    var
        SalesInvoice: TestPage "Sales Invoice";
    begin
        SalesInvoice.OpenEdit();
        SalesInvoice.FILTER.SetFilter("No.", No);
        SalesInvoice.CalculateInvoiceDiscount.Invoke();
        SalesInvoice.SalesStatistics.Invoke();  // Opens SalesStatisticsPageHandler.
        SalesInvoice.Close();
    end;

    local procedure OpenSalesInvoiceToCalculatePaymentDiscount(No: Code[20])
    var
        SalesInvoice: TestPage "Sales Invoice";
    begin
        SalesInvoice.OpenEdit();
        SalesInvoice.FILTER.SetFilter("No.", No);
        SalesInvoice.CalculateInvoiceDiscount.Invoke();
        SalesInvoice.Close();
    end;

    local procedure OpenSalesOrderToCalculatePaymentDiscount(No: Code[20])
    var
        SalesOrder: TestPage "Sales Order";
    begin
        SalesOrder.OpenEdit();
        SalesOrder.FILTER.SetFilter("No.", No);
        SalesOrder.CalculateInvoiceDiscount.Invoke();
        SalesOrder.Close();
    end;

    local procedure OpenServiceCreditMemoStatisticsNM(No: Code[20])
    var
        ServiceCreditMemo: TestPage "Service Credit Memo";
    begin
        ServiceCreditMemo.OpenEdit();
        ServiceCreditMemo.FILTER.SetFilter("No.", No);
        ServiceCreditMemo."Calculate Invoice Discount".Invoke();
        ServiceCreditMemo.ServiceStatistics.Invoke();  // Opens ServiceStatisticsModalPageHandler.
        ServiceCreditMemo.Close();
    end;

    local procedure OpenServiceInvoiceStatisticsNM(No: Code[20])
    var
        ServiceInvoice: TestPage "Service Invoice";
    begin
        ServiceInvoice.OpenEdit();
        ServiceInvoice.FILTER.SetFilter("No.", No);
        ServiceInvoice."Calculate Invoice Discount".Invoke();
        ServiceInvoice.ServiceStatistics.Invoke();  // Opens ServiceStatisticsModalPageHandler.
        ServiceInvoice.Close();
    end;

    local procedure UpdateSalesReceivablesSetup(NewStockOutWarning: Boolean; CreditWarning: Option)
    begin
        LibrarySales.SetStockoutWarning(NewStockOutWarning);
        LibrarySales.SetCreditWarnings(CreditWarning);
        LibrarySales.SetCalcInvDiscount(true);
    end;

    local procedure UpdatePurchasesPayablesSetup()
    begin
        LibraryPurchase.SetCalcInvDiscount(true);
    end;

    local procedure RollBackDiscountCalculationOnGeneralLedgerSetup()
    var
        GeneralLedgerSetup: Record "General Ledger Setup";
    begin
        GeneralLedgerSetup.Get();
        GeneralLedgerSetup.Validate("Discount Calculation", GeneralLedgerSetup."Discount Calculation"::" ");
        GeneralLedgerSetup.Modify(true);
    end;

    local procedure RollBackGeneralLedgerSetup(PaymentDiscountType: Option; DiscountCalculation: Option)
    begin
        RollBackDiscountCalculationOnGeneralLedgerSetup();
        UpdateGeneralLedgerSetup(PaymentDiscountType, DiscountCalculation);
    end;

    local procedure UpdateGeneralLedgerSetup(PaymentDiscountType: Option; DiscountCalculation: Option)
    var
        GeneralLedgerSetup: Record "General Ledger Setup";
    begin
        GeneralLedgerSetup.Get();
        GeneralLedgerSetup.Validate("Payment Discount Type", PaymentDiscountType);
        GeneralLedgerSetup.Validate("Discount Calculation", DiscountCalculation);
        GeneralLedgerSetup.Modify(true);
    end;

    local procedure ModifyGLSetupForPaymentDiscount()
    var
        GeneralLedgerSetup: Record "General Ledger Setup";
    begin
        UpdateGeneralLedgerSetup(
          GeneralLedgerSetup."Payment Discount Type"::"Calc. Pmt. Disc. on Lines",
          GeneralLedgerSetup."Discount Calculation"::"Line Disc. * Inv. Disc. * Payment Disc.")
    end;

    local procedure VerifyItemLedgerEntry(DocumentNo: Code[20]; PurchaseAmountActual: Decimal)
    var
        ItemLedgerEntry: Record "Item Ledger Entry";
    begin
        ItemLedgerEntry.SetRange("Document No.", DocumentNo);
        ItemLedgerEntry.FindFirst();
        ItemLedgerEntry.CalcFields("Purchase Amount (Actual)");
        Assert.AreNearlyEqual(
          PurchaseAmountActual, ItemLedgerEntry."Purchase Amount (Actual)", LibraryERM.GetAmountRoundingPrecision(), AmountMustMatchMsg);
    end;

    local procedure VerifyValueEntry(DocumentNo: Code[20]; PurchaseAmountActual: Decimal)
    var
        ValueEntry: Record "Value Entry";
    begin
        ValueEntry.SetRange("Document No.", DocumentNo);
        ValueEntry.FindFirst();
        Assert.AreNearlyEqual(
          PurchaseAmountActual, ValueEntry."Purchase Amount (Actual)", LibraryERM.GetAmountRoundingPrecision(), AmountMustMatchMsg);
    end;

    local procedure VerifyValuesOnReport(Caption: Text[50]; Value: Variant)
    begin
        LibraryReportDataset.LoadDataSetFile();
        LibraryReportDataset.AssertElementWithValueExists(Caption, Value);
    end;

    [ConfirmHandler]
    [Scope('OnPrem')]
    procedure ConfirmHandler(Question: Text; var Reply: Boolean)
    begin
        Reply := true;
    end;

    [RequestPageHandler]
    [Scope('OnPrem')]
    procedure PurchaseDocumentTestRequestPageHandler(var PurchaseDocumentTest: TestRequestPage "Purchase Document - Test")
    var
        BuyFromVendorNo: Variant;
    begin
        LibraryVariableStorage.Dequeue(BuyFromVendorNo);
        PurchaseDocumentTest."Purchase Header".SetFilter("Buy-from Vendor No.", BuyFromVendorNo);
        PurchaseDocumentTest.SaveAsXml(LibraryReportDataset.GetParametersFileName(), LibraryReportDataset.GetFileName());
    end;

    [RequestPageHandler]
    [Scope('OnPrem')]
    procedure SalesDocumentTestRequestPageHandler(var SalesDocumentTest: TestRequestPage "Sales Document - Test")
    var
        SellToCustomerNo: Variant;
    begin
        LibraryVariableStorage.Dequeue(SellToCustomerNo);
        SalesDocumentTest."Sales Header".SetFilter("Sell-to Customer No.", SellToCustomerNo);
        SalesDocumentTest.SaveAsXml(LibraryReportDataset.GetParametersFileName(), LibraryReportDataset.GetFileName());
    end;

    [PageHandler]
    [Scope('OnPrem')]
    procedure SalesStatisticsPageHandler(var SalesStatistics: TestPage "Sales Statistics")
    var
        PmtDiscGivenAmount: Decimal;
        ExpectedPmtDiscGivenAmount: Decimal;
    begin
        ExpectedPmtDiscGivenAmount := Round(LibraryVariableStorage.DequeueDecimal());
        PmtDiscGivenAmount := SalesStatistics.PmtDiscGivenAmount.AsDecimal();
        SalesStatistics.OK().Invoke();
        Assert.AreEqual(ExpectedPmtDiscGivenAmount, PmtDiscGivenAmount, '');
    end;

    [PageHandler]
    [Scope('OnPrem')]
    procedure SalesPaymentDiscountStatisticsPageHandler(var SalesStatistics: TestPage "Sales Statistics")
    begin
        SalesStatistics.Amount.AssertEquals(LibraryVariableStorage.DequeueDecimal());
        SalesStatistics.PmtDiscGivenAmount.AssertEquals(LibraryVariableStorage.DequeueDecimal());
        SalesStatistics.TotalAmount1.AssertEquals(LibraryVariableStorage.DequeueDecimal());
        SalesStatistics.TotalAmount2.AssertEquals(LibraryVariableStorage.DequeueDecimal());
        SalesStatistics.VATAmount.AssertEquals(160);
        SalesStatistics.OK().Invoke();
    end;

    [PageHandler]
    [Scope('OnPrem')]
    procedure PurchasePaymentDiscountStatisticsPageHandler(var PurchaseStatistics: TestPage "Purchase Statistics")
    begin
        PurchaseStatistics.Amount.AssertEquals(LibraryVariableStorage.DequeueDecimal());
        PurchaseStatistics."TotalPurchLine.""Pmt. Discount Amount""".AssertEquals(LibraryVariableStorage.DequeueDecimal());
        PurchaseStatistics.TotalAmount1.AssertEquals(LibraryVariableStorage.DequeueDecimal());
        PurchaseStatistics.TotalAmount2.AssertEquals(LibraryVariableStorage.DequeueDecimal());
        PurchaseStatistics.VATAmount.AssertEquals(160);
        PurchaseStatistics.OK().Invoke();
    end;

    [PageHandler]
    [Scope('OnPrem')]
    procedure ServiceStatisticsPageHandler(var ServiceStatistics: TestPage "Service Statistics")
    var
        PmtDiscGivenAmount: Decimal;
        ExpectedPmtDiscGivenAmount: Decimal;
    begin
        ExpectedPmtDiscGivenAmount := Round(LibraryVariableStorage.DequeueDecimal());
        PmtDiscGivenAmount := ServiceStatistics.PmtDiscGivenAmount.AsDecimal();
        ServiceStatistics.OK().Invoke();
        Assert.AreEqual(ExpectedPmtDiscGivenAmount, PmtDiscGivenAmount, '');
    end;
}