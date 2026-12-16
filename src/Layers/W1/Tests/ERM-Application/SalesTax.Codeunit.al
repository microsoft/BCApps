codeunit 134064 "Sales Tax" implements "External Tax Engine"
{
    Subtype = Test;
    TestPermissions = NonRestrictive;
    EventSubscriberInstance = Manual;

    trigger OnRun()
    begin
        // [FEATURE] [Sales Tax] [Tax Detail]
        IsInitialized := false;
    end;

    var
        Assert: Codeunit Assert;
        LibraryERM: Codeunit "Library - ERM";
        LibraryInventory: Codeunit "Library - Inventory";
        LibraryUtility: Codeunit "Library - Utility";
        LibrarySales: Codeunit "Library - Sales";
        LibraryPurchase: Codeunit "Library - Purchase";
        LibraryRandom: Codeunit "Library - Random";
        LibraryTestInitialize: Codeunit "Library - Test Initialize";
        IsInitialized: Boolean;
        ExternalEngineInitializations: Integer;
        ExternalDocumentCalls: Integer;
        ExternalJournalCalls: Integer;
        ExternalDocumentFinalizations: Integer;
        ExternalJournalFinalizations: Integer;
        LastExternalDocumentTable: Integer;
        LastExternalDocumentType: Option Quote,"Order",Invoice,"Credit Memo","Blanket Order","Return Order";
        LastExternalDocumentNo: Code[20];
        LastExternalCalculationType: Option Normal,Reverse,Expense;
        ExternalTransactionID: Text[20];
        PostingTaxInputMutation: Option None,Quantity,Price,TaxType;
    [Test]
    [Scope('OnPrem')]
    procedure SalesDocumentReleaseUsesCAThresholdsAndStoredDifferences()
    var
        TaxArea: Record "Tax Area";
        SecondTaxArea: Record "Tax Area";
        TaxDetail: Record "Tax Detail";
        TaxAmountDifference: Record "Sales Tax Amount Difference";
        SalesHeader: Record "Sales Header";
        OtherSalesHeader: Record "Sales Header";
        TempSalesLine: Record "Sales Line" temporary;
        ReleaseSalesDocument: Codeunit "Release Sales Document";
        OriginalView: Text;
    begin
        // [SCENARIO] Release combines CA jurisdictions, applies stored differences, and excludes exempt lines from thresholds.
        if not TaxArea.IsDocumentTaxModeConfigurable() then
            exit;
        Initialize();
        CreatePolicySalesTaxSetup(TaxArea, TaxDetail, TaxArea."Sales Tax Calculation Mode"::"CA Document");
        SecondTaxArea.Get(CreateTaxArea());
        SecondTaxArea.Validate("Sales Tax Calculation Mode", TaxArea."Sales Tax Calculation Mode");
        SecondTaxArea.Modify();
        CreateTaxAreaLine(SecondTaxArea.Code, TaxDetail."Tax Jurisdiction Code");
        PreparePolicySalesHeader(SalesHeader, TaxArea.Code);
        CreatePolicySalesLine(TempSalesLine, SalesHeader, TaxDetail."Tax Group Code", 10000);
        CreatePolicySalesLine(TempSalesLine, SalesHeader, TaxDetail."Tax Group Code", 20000);
        TempSalesLine."Tax Area Code" := SecondTaxArea.Code;
        TempSalesLine.Modify();
        CreatePolicySalesLine(TempSalesLine, SalesHeader, TaxDetail."Tax Group Code", 30000);
        TempSalesLine."Tax Liable" := false;
        TempSalesLine.Modify();
        TaxAmountDifference."Document Product Area" := Enum::"Sales Tax Document Area"::Sales;
        TaxAmountDifference."Document Type" := TaxAmountDifference."Document Type"::Invoice;
        TaxAmountDifference."Document No." := SalesHeader."No.";
        TaxAmountDifference."Tax Jurisdiction Code" := TaxDetail."Tax Jurisdiction Code";
        TaxAmountDifference."Tax Group Code" := TaxDetail."Tax Group Code";
        TaxAmountDifference.Positive := true;
        TaxAmountDifference."Tax Difference" := 0.02;
        TaxAmountDifference.Insert();
        PreparePolicySalesHeader(OtherSalesHeader, TaxArea.Code);
        CreatePolicySalesLine(TempSalesLine, OtherSalesHeader, TaxDetail."Tax Group Code", 10000);
        TempSalesLine."Amount Including VAT" := 123;
        TempSalesLine.Modify();
        TempSalesLine.SetRange(Type, TempSalesLine.Type::Item);
        TempSalesLine.SetRange("Document No.", SalesHeader."No.");
        OriginalView := TempSalesLine.GetView();

        Assert.IsTrue(ReleaseSalesDocument.CalcAndUpdateVATOnLines(SalesHeader, TempSalesLine), 'Opted-in documents must use document tax calculation.');

        Assert.AreEqual(OriginalView, TempSalesLine.GetView(), 'Calculation must preserve the caller view.');
        TempSalesLine.Get(SalesHeader."Document Type", SalesHeader."No.", 10000);
        TempSalesLine.TestField("Amount Including VAT", 115.01);
        TempSalesLine.TestField("Outstanding Amount", 57.51);
        TempSalesLine.Get(SalesHeader."Document Type", SalesHeader."No.", 20000);
        TempSalesLine.TestField("Amount Including VAT", 115.01);
        TempSalesLine.Get(SalesHeader."Document Type", SalesHeader."No.", 30000);
        TempSalesLine.TestField("Amount Including VAT", 100);
        TempSalesLine.TestField("VAT %", 0);
        TempSalesLine.TestField("Outstanding Amount", 50);
        TempSalesLine.Get(OtherSalesHeader."Document Type", OtherSalesHeader."No.", 10000);
        TempSalesLine.TestField("Amount Including VAT", 123);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure SalesDocumentUSCalculationSeparatesAreasInFCY()
    var
        TaxArea: Record "Tax Area";
        SecondTaxArea: Record "Tax Area";
        TaxDetail: Record "Tax Detail";
        Currency: Record Currency;
        SalesHeader: Record "Sales Header";
        TempSalesLine: Record "Sales Line" temporary;
    begin
        // [SCENARIO] The Sales Line entry point applies US thresholds separately by area and allocates FCY outstanding amounts.
        if not TaxArea.IsDocumentTaxModeConfigurable() then
            exit;
        Initialize();
        CreatePolicySalesTaxSetup(TaxArea, TaxDetail, TaxArea."Sales Tax Calculation Mode"::"US Document");
        SecondTaxArea.Get(CreateTaxArea());
        SecondTaxArea.Validate("Sales Tax Calculation Mode", TaxArea."Sales Tax Calculation Mode");
        SecondTaxArea.Modify();
        CreateTaxAreaLine(SecondTaxArea.Code, TaxDetail."Tax Jurisdiction Code");
        LibraryERM.CreateCurrency(Currency);
        Currency."Amount Rounding Precision" := 0.01;
        Currency.Modify();
        LibraryERM.CreateExchangeRate(Currency.Code, WorkDate(), 2, 2);
        PreparePolicySalesHeader(SalesHeader, TaxArea.Code);
        SalesHeader."Currency Code" := Currency.Code;
        SalesHeader."Currency Factor" := 2;
        CreatePolicySalesLine(TempSalesLine, SalesHeader, TaxDetail."Tax Group Code", 10000);
        TempSalesLine."Line Amount" := 210;
        TempSalesLine.Modify();
        CreatePolicySalesLine(TempSalesLine, SalesHeader, TaxDetail."Tax Group Code", 20000);
        TempSalesLine."Tax Area Code" := SecondTaxArea.Code;
        TempSalesLine."Line Amount" := 210;
        TempSalesLine.Modify();

        TempSalesLine.CalcSalesTaxLines(SalesHeader, TempSalesLine);

        TempSalesLine.Get(SalesHeader."Document Type", SalesHeader."No.", 10000);
        TempSalesLine.TestField(Amount, 200);
        TempSalesLine.TestField("Amount Including VAT", 220);
        TempSalesLine.TestField("Outstanding Amount", 110);
        TempSalesLine.TestField("Outstanding Amount (LCY)", 55);
        TempSalesLine.Get(SalesHeader."Document Type", SalesHeader."No.", 20000);
        TempSalesLine.TestField("Amount Including VAT", 220);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure SalesDocumentLegacyPolicyLeavesLinesAndBuffersUntouched()
    var
        TaxArea: Record "Tax Area";
        SalesHeader: Record "Sales Header";
        TempSalesLine: Record "Sales Line" temporary;
        TempSalesTaxAmountLine: Record "Sales Tax Amount Line" temporary;
        SalesTaxCalculate: Codeunit "Sales Tax Calculate";
    begin
        // [SCENARIO] An unconfigured tax area falls through without clearing buffers or changing amounts.
        if not TaxArea.IsDocumentTaxModeConfigurable() then
            exit;
        Initialize();
        TaxArea.Get(CreateTaxArea());
        PreparePolicySalesHeader(SalesHeader, TaxArea.Code);
        CreatePolicySalesLine(TempSalesLine, SalesHeader, '', 10000);
        TempSalesLine."Amount Including VAT" := 123;
        TempSalesLine.Modify();
        TempSalesTaxAmountLine."Tax Amount" := 23;
        TempSalesTaxAmountLine.Insert();

        Assert.IsFalse(
            SalesTaxCalculate.CalculateSalesDocumentTax(SalesHeader, TempSalesLine, TempSalesTaxAmountLine),
            'Legacy must retain the existing VAT/scalar path.');

        TempSalesLine.Get(SalesHeader."Document Type", SalesHeader."No.", 10000);
        TempSalesLine.TestField("Amount Including VAT", 123);
        TempSalesTaxAmountLine.FindFirst();
        TempSalesTaxAmountLine.TestField("Tax Amount", 23);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure SalesDocumentRejectsMixedModesBeforeUpdatingLines()
    var
        TaxArea: Record "Tax Area";
        SecondTaxArea: Record "Tax Area";
        TaxDetail: Record "Tax Detail";
        SalesHeader: Record "Sales Header";
        TempSalesLine: Record "Sales Line" temporary;
        TempSalesTaxAmountLine: Record "Sales Tax Amount Line" temporary;
        SalesTaxCalculate: Codeunit "Sales Tax Calculate";
    begin
        // [SCENARIO] A document cannot silently combine US and CA calculation policies.
        if not TaxArea.IsDocumentTaxModeConfigurable() then
            exit;
        Initialize();
        CreatePolicySalesTaxSetup(TaxArea, TaxDetail, TaxArea."Sales Tax Calculation Mode"::"US Document");
        SecondTaxArea.Get(CreateTaxArea());
        SecondTaxArea.Validate("Sales Tax Calculation Mode", SecondTaxArea."Sales Tax Calculation Mode"::"CA Document");
        SecondTaxArea.Modify();
        PreparePolicySalesHeader(SalesHeader, TaxArea.Code);
        CreatePolicySalesLine(TempSalesLine, SalesHeader, TaxDetail."Tax Group Code", 10000);
        CreatePolicySalesLine(TempSalesLine, SalesHeader, TaxDetail."Tax Group Code", 20000);
        TempSalesLine."Tax Area Code" := SecondTaxArea.Code;
        TempSalesLine.Modify();

        asserterror SalesTaxCalculate.CalculateSalesDocumentTax(SalesHeader, TempSalesLine, TempSalesTaxAmountLine);
        Assert.ExpectedError('must use the same document sales tax calculation mode');

        TempSalesLine.Get(SalesHeader."Document Type", SalesHeader."No.", 10000);
        TempSalesLine.TestField(Amount, 100);
        TempSalesLine.TestField("Amount Including VAT", 0);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure PurchaseDocumentReleaseUsesCAThresholdsAndExpenseTax()
    var
        TaxArea: Record "Tax Area";
        SecondTaxArea: Record "Tax Area";
        TaxDetail: Record "Tax Detail";
        TaxAmountDifference: Record "Sales Tax Amount Difference";
        PurchaseHeader: Record "Purchase Header";
        TempPurchaseLine: Record "Purchase Line" temporary;
        ReleasePurchaseDocument: Codeunit "Release Purchase Document";
        OriginalView: Text;
    begin
        // [SCENARIO] Purchase release combines CA bases, separates use/exempt tax, and resets zero-amount balances.
        if not TaxArea.IsDocumentTaxModeConfigurable() then
            exit;
        Initialize();
        CreatePolicySalesTaxSetup(TaxArea, TaxDetail, TaxArea."Sales Tax Calculation Mode"::"CA Document");
        TaxDetail."Expense/Capitalize" := true;
        TaxDetail.Modify();
        SecondTaxArea.Get(CreateTaxArea());
        SecondTaxArea.Validate("Sales Tax Calculation Mode", TaxArea."Sales Tax Calculation Mode");
        SecondTaxArea.Modify();
        CreateTaxAreaLine(SecondTaxArea.Code, TaxDetail."Tax Jurisdiction Code");
        PreparePolicyPurchaseHeader(PurchaseHeader, TaxArea.Code);
        CreatePolicyPurchaseLine(TempPurchaseLine, PurchaseHeader, TaxDetail."Tax Group Code", 10000);
        CreatePolicyPurchaseLine(TempPurchaseLine, PurchaseHeader, TaxDetail."Tax Group Code", 20000);
        TempPurchaseLine."Tax Area Code" := SecondTaxArea.Code;
        TempPurchaseLine.Modify();
        CreatePolicyPurchaseLine(TempPurchaseLine, PurchaseHeader, TaxDetail."Tax Group Code", 30000);
        TempPurchaseLine."Use Tax" := true;
        TempPurchaseLine.Modify();
        CreatePolicyPurchaseLine(TempPurchaseLine, PurchaseHeader, TaxDetail."Tax Group Code", 40000);
        TempPurchaseLine."Tax Liable" := false;
        TempPurchaseLine."Use Tax" := true;
        TempPurchaseLine."Tax To Be Expensed" := 99;
        TempPurchaseLine.Modify();
        CreatePolicyPurchaseLine(TempPurchaseLine, PurchaseHeader, TaxDetail."Tax Group Code", 50000);
        TempPurchaseLine."Tax Liable" := false;
        TempPurchaseLine."Line Amount" := 10;
        TempPurchaseLine."Outstanding Amount" := 99;
        TempPurchaseLine.Modify();
        TaxAmountDifference."Document Product Area" := Enum::"Sales Tax Document Area"::Purchase;
        TaxAmountDifference."Document Type" := TaxAmountDifference."Document Type"::Invoice;
        TaxAmountDifference."Document No." := PurchaseHeader."No.";
        TaxAmountDifference."Tax Jurisdiction Code" := TaxDetail."Tax Jurisdiction Code";
        TaxAmountDifference."Tax Group Code" := TaxDetail."Tax Group Code";
        TaxAmountDifference."Expense/Capitalize" := true;
        TaxAmountDifference."Tax Difference" := 0.02;
        TaxAmountDifference.Insert();
        TempPurchaseLine.SetRange(Type, TempPurchaseLine.Type::Item);
        OriginalView := TempPurchaseLine.GetView();

        Assert.IsTrue(
            ReleasePurchaseDocument.CalcAndUpdateVATOnLines(PurchaseHeader, TempPurchaseLine),
            'Opted-in purchases must use document tax calculation.');

        Assert.AreEqual(OriginalView, TempPurchaseLine.GetView(), 'Calculation must preserve the caller view.');
        TempPurchaseLine.Get(PurchaseHeader."Document Type", PurchaseHeader."No.", 10000);
        TempPurchaseLine.TestField("Amount Including VAT", 115.01);
        TempPurchaseLine.TestField("Tax To Be Expensed", 15.01);
        TempPurchaseLine.TestField("Outstanding Amount", 57.51);
        TempPurchaseLine.Get(PurchaseHeader."Document Type", PurchaseHeader."No.", 20000);
        TempPurchaseLine.TestField("Amount Including VAT", 115.01);
        TempPurchaseLine.Get(PurchaseHeader."Document Type", PurchaseHeader."No.", 30000);
        TempPurchaseLine.TestField("Amount Including VAT", 100);
        TempPurchaseLine.TestField("Tax To Be Expensed", 10);
        TempPurchaseLine.Get(PurchaseHeader."Document Type", PurchaseHeader."No.", 40000);
        TempPurchaseLine.TestField("Amount Including VAT", 100);
        TempPurchaseLine.TestField("Tax To Be Expensed", 0);
        TempPurchaseLine.Get(PurchaseHeader."Document Type", PurchaseHeader."No.", 50000);
        TempPurchaseLine.TestField("Outstanding Amount", 0);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure PurchaseDocumentUSCalculationSeparatesAreasInFCY()
    var
        TaxArea: Record "Tax Area";
        SecondTaxArea: Record "Tax Area";
        TaxDetail: Record "Tax Detail";
        Currency: Record Currency;
        PurchaseHeader: Record "Purchase Header";
        TempPurchaseLine: Record "Purchase Line" temporary;
    begin
        // [SCENARIO] The Purchase Line API applies US thresholds per area and converts outstanding amounts to LCY.
        if not TaxArea.IsDocumentTaxModeConfigurable() then
            exit;
        Initialize();
        CreatePolicySalesTaxSetup(TaxArea, TaxDetail, TaxArea."Sales Tax Calculation Mode"::"US Document");
        SecondTaxArea.Get(CreateTaxArea());
        SecondTaxArea.Validate("Sales Tax Calculation Mode", TaxArea."Sales Tax Calculation Mode");
        SecondTaxArea.Modify();
        CreateTaxAreaLine(SecondTaxArea.Code, TaxDetail."Tax Jurisdiction Code");
        LibraryERM.CreateCurrency(Currency);
        Currency."Amount Rounding Precision" := 0.01;
        Currency.Modify();
        LibraryERM.CreateExchangeRate(Currency.Code, WorkDate(), 2, 2);
        PreparePolicyPurchaseHeader(PurchaseHeader, TaxArea.Code);
        PurchaseHeader."Currency Code" := Currency.Code;
        PurchaseHeader."Currency Factor" := 2;
        CreatePolicyPurchaseLine(TempPurchaseLine, PurchaseHeader, TaxDetail."Tax Group Code", 10000);
        TempPurchaseLine."Line Amount" := 210;
        TempPurchaseLine.Modify();
        CreatePolicyPurchaseLine(TempPurchaseLine, PurchaseHeader, TaxDetail."Tax Group Code", 20000);
        TempPurchaseLine."Tax Area Code" := SecondTaxArea.Code;
        TempPurchaseLine."Line Amount" := 210;
        TempPurchaseLine.Modify();

        TempPurchaseLine.CalcSalesTaxLines(PurchaseHeader, TempPurchaseLine);

        TempPurchaseLine.Get(PurchaseHeader."Document Type", PurchaseHeader."No.", 10000);
        TempPurchaseLine.TestField(Amount, 200);
        TempPurchaseLine.TestField("Amount Including VAT", 220);
        TempPurchaseLine.TestField("Outstanding Amount", 110);
        TempPurchaseLine.TestField("Outstanding Amount (LCY)", 55);
        TempPurchaseLine.Get(PurchaseHeader."Document Type", PurchaseHeader."No.", 20000);
        TempPurchaseLine.TestField("Amount Including VAT", 220);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure PurchaseDocumentPreservesLegacyAndRejectsMixedModes()
    var
        TaxArea: Record "Tax Area";
        SecondTaxArea: Record "Tax Area";
        TaxDetail: Record "Tax Detail";
        PurchaseHeader: Record "Purchase Header";
        TempPurchaseLine: Record "Purchase Line" temporary;
        TempSalesTaxAmountLine: Record "Sales Tax Amount Line" temporary;
        SalesTaxCalculate: Codeunit "Sales Tax Calculate";
    begin
        // [SCENARIO] Legacy is a no-op, and mixed modes are rejected before changing any source lines.
        if not TaxArea.IsDocumentTaxModeConfigurable() then
            exit;
        Initialize();
        CreatePolicySalesTaxSetup(TaxArea, TaxDetail, TaxArea."Sales Tax Calculation Mode"::Legacy);
        PreparePolicyPurchaseHeader(PurchaseHeader, TaxArea.Code);
        CreatePolicyPurchaseLine(TempPurchaseLine, PurchaseHeader, TaxDetail."Tax Group Code", 10000);
        TempPurchaseLine."Amount Including VAT" := 123;
        TempPurchaseLine.Modify();
        TempSalesTaxAmountLine."Tax Amount" := 23;
        TempSalesTaxAmountLine.Insert();

        Assert.IsFalse(
            SalesTaxCalculate.CalculatePurchaseDocumentTax(PurchaseHeader, TempPurchaseLine, TempSalesTaxAmountLine),
            'Legacy must retain the existing purchase calculation.');
        TempSalesTaxAmountLine.FindFirst();
        TempSalesTaxAmountLine.TestField("Tax Amount", 23);
        TempPurchaseLine.Get(PurchaseHeader."Document Type", PurchaseHeader."No.", 10000);
        TempPurchaseLine.TestField("Amount Including VAT", 123);

        TaxArea.Validate("Sales Tax Calculation Mode", TaxArea."Sales Tax Calculation Mode"::"US Document");
        TaxArea.Modify();
        SecondTaxArea.Get(CreateTaxArea());
        CreatePolicyPurchaseLine(TempPurchaseLine, PurchaseHeader, TaxDetail."Tax Group Code", 20000);
        TempPurchaseLine."Tax Area Code" := SecondTaxArea.Code;
        TempPurchaseLine.Modify();

        asserterror SalesTaxCalculate.CalculatePurchaseDocumentTax(PurchaseHeader, TempPurchaseLine, TempSalesTaxAmountLine);
        Assert.ExpectedError('must use the same document sales tax calculation mode');
        TempPurchaseLine.Get(PurchaseHeader."Document Type", PurchaseHeader."No.", 10000);
        TempPurchaseLine.TestField("Amount Including VAT", 123);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure SalesDocumentPreviewUsesPendingAmountsWithoutWritingLines()
    var
        TaxArea: Record "Tax Area";
        TaxDetail: Record "Tax Detail";
        SalesHeader: Record "Sales Header";
        OtherSalesHeader: Record "Sales Header";
        TempSalesLine: Record "Sales Line" temporary;
        TempPreviewSalesLine: Record "Sales Line" temporary;
        TempSalesTaxAmountLine: Record "Sales Tax Amount Line" temporary;
        SalesTaxCalculate: Codeunit "Sales Tax Calculate";
        OriginalView: Text;
    begin
        // [SCENARIO] A filtered pending edit uses the whole document for thresholds without saving any source lines.
        if not TaxArea.IsDocumentTaxModeConfigurable() then
            exit;
        Initialize();
        CreatePolicySalesTaxSetup(TaxArea, TaxDetail, TaxArea."Sales Tax Calculation Mode"::"CA Document");
        PreparePolicySalesHeader(SalesHeader, TaxArea.Code);
        CreatePolicySalesLine(TempSalesLine, SalesHeader, TaxDetail."Tax Group Code", 10000);
        CreatePolicySalesLine(TempSalesLine, SalesHeader, TaxDetail."Tax Group Code", 20000);
        PreparePolicySalesHeader(OtherSalesHeader, TaxArea.Code);
        CreatePolicySalesLine(TempSalesLine, OtherSalesHeader, TaxDetail."Tax Group Code", 10000);
        TempSalesLine.Get(SalesHeader."Document Type", SalesHeader."No.", 10000);
        TempSalesLine."Line Amount" := 210;
        TempSalesLine.SetRange("Line No.", 10000);
        OriginalView := TempSalesLine.GetView();

        Assert.IsTrue(
            SalesTaxCalculate.PreviewSalesDocumentTax(SalesHeader, TempSalesLine, true, TempPreviewSalesLine, TempSalesTaxAmountLine),
            'The explicit CA policy must enable a document preview.');

        Assert.AreEqual(OriginalView, TempSalesLine.GetView(), 'Preview must preserve the caller view.');
        TempSalesLine.TestField("Amount Including VAT", 233.33);
        SalesHeader.TestField(Amount, 0);
        Assert.RecordCount(TempPreviewSalesLine, 2);
        TempPreviewSalesLine.Get(SalesHeader."Document Type", SalesHeader."No.", 20000);
        TempPreviewSalesLine.TestField("Amount Including VAT", 116.67);
        TempSalesLine.Get(SalesHeader."Document Type", SalesHeader."No.", 10000);
        TempSalesLine.TestField("Line Amount", 110);
        TempSalesLine.TestField("Amount Including VAT", 0);
        TempSalesLine.Get(SalesHeader."Document Type", SalesHeader."No.", 20000);
        TempSalesLine.TestField("Amount Including VAT", 0);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure PurchaseDocumentDeferralsRefreshWhenOnlyExpenseTaxChanges()
    var
        TaxArea: Record "Tax Area";
        TaxDetail: Record "Tax Detail";
        DeferralTemplate: Record "Deferral Template";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
    begin
        // [SCENARIO] Expense/use tax is deferred with the net amount, even when only the tax treatment changes.
        if not TaxArea.IsDocumentTaxModeConfigurable() then
            exit;
        Initialize();
        CreatePolicySalesTaxSetup(TaxArea, TaxDetail, TaxArea."Sales Tax Calculation Mode"::"CA Document");
        TaxDetail."Expense/Capitalize" := true;
        TaxDetail.Modify();
        CreateDocumentTaxPurchaseOrder(PurchaseHeader, PurchaseLine, TaxArea.Code, TaxDetail."Tax Group Code");
        CreateTaxDeferralTemplate(DeferralTemplate, 50);
        PurchaseLine.Validate("Deferral Code", DeferralTemplate."Deferral Code");
        PurchaseLine.Modify(true);
        Assert.AreEqual(230, PurchaseLine.GetDeferralAmount(), 'The deferral base must include allocated expense tax.');
        VerifyTaxDeferral("Deferral Document Type"::Purchase, PurchaseHeader."Document Type".AsInteger(), PurchaseHeader."No.", PurchaseLine."Line No.", 115);

        TaxDetail."Expense/Capitalize" := false;
        TaxDetail.Modify();
        PurchaseLine.Validate("Tax Group Code", TaxDetail."Tax Group Code");
        PurchaseLine.TestField(Amount, 200);
        PurchaseLine.TestField("Amount Including VAT", 230);
        VerifyTaxDeferral("Deferral Document Type"::Purchase, PurchaseHeader."Document Type".AsInteger(), PurchaseHeader."No.", PurchaseLine."Line No.", 100);
        PurchaseLine.Validate("Use Tax", true);
        PurchaseLine.TestField("Amount Including VAT", 200);
        VerifyTaxDeferral("Deferral Document Type"::Purchase, PurchaseHeader."Document Type".AsInteger(), PurchaseHeader."No.", PurchaseLine."Line No.", 115);
        PurchaseLine.Validate("Tax Liable", false);
        PurchaseLine.TestField(Amount, 200);
        VerifyTaxDeferral("Deferral Document Type"::Purchase, PurchaseHeader."Document Type".AsInteger(), PurchaseHeader."No.", PurchaseLine."Line No.", 100);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure PurchaseDocumentDeferralsFollowStatisticsAndReleaseButNotPreview()
    var
        TaxArea: Record "Tax Area";
        TaxDetail: Record "Tax Detail";
        DeferralTemplate: Record "Deferral Template";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        SecondPurchaseLine: Record "Purchase Line";
        TempPreviewPurchaseLine: Record "Purchase Line" temporary;
        TempSalesTaxAmountLine: Record "Sales Tax Amount Line" temporary;
        TempEditedTaxLine: Record "Sales Tax Amount Line" temporary;
        SalesTaxCalculate: Codeunit "Sales Tax Calculate";
        ReleasePurchaseDocument: Codeunit "Release Purchase Document";
        LineNo: Integer;
    begin
        // [SCENARIO] Persisted document allocation refreshes deferrals; temporary previews leave stored schedules untouched.
        if not TaxArea.IsDocumentTaxModeConfigurable() then
            exit;
        Initialize();
        SetStatisticsEditingSetup();
        CreatePolicySalesTaxSetup(TaxArea, TaxDetail, TaxArea."Sales Tax Calculation Mode"::"CA Document");
        TaxDetail."Expense/Capitalize" := true;
        TaxDetail.Modify();
        CreateDocumentTaxPurchaseOrder(PurchaseHeader, PurchaseLine, TaxArea.Code, TaxDetail."Tax Group Code");
        LineNo := PurchaseLine."Line No.";
        CreateTaxDeferralTemplate(DeferralTemplate, 100);
        PurchaseLine.Validate("Deferral Code", DeferralTemplate."Deferral Code");
        PurchaseLine.Modify(true);
        LibraryPurchase.CreatePurchaseLine(SecondPurchaseLine, PurchaseHeader, PurchaseLine.Type, PurchaseLine."No.", 10);
        SecondPurchaseLine.Validate("Tax Group Code", TaxDetail."Tax Group Code");
        SecondPurchaseLine.Validate("Direct Unit Cost", 20);
        SecondPurchaseLine.Modify(true);

        Assert.IsTrue(
            SalesTaxCalculate.PreviewPurchaseDocumentTax(PurchaseHeader, PurchaseLine, false, TempPreviewPurchaseLine, TempSalesTaxAmountLine),
            'The document preview must use shared tax allocation.');
        TempPreviewPurchaseLine.Get(PurchaseHeader."Document Type", PurchaseHeader."No.", LineNo);
        TempPreviewPurchaseLine.TestField("Tax To Be Expensed", 35);
        VerifyTaxDeferral("Deferral Document Type"::Purchase, PurchaseHeader."Document Type".AsInteger(), PurchaseHeader."No.", LineNo, 230);

        Assert.IsTrue(
            SalesTaxCalculate.UpdatePurchaseDocumentStatistics(PurchaseHeader, TempEditedTaxLine, true, 40),
            'Statistics must update the opted-in document.');
        VerifyTaxDeferral("Deferral Document Type"::Purchase, PurchaseHeader."Document Type".AsInteger(), PurchaseHeader."No.", LineNo, 211);
        TaxDetail."Tax Above Maximum" := 30;
        TaxDetail.Modify();
        Assert.IsTrue(
            ReleasePurchaseDocument.CalcAndUpdateVATOnLines(PurchaseHeader, PurchaseLine),
            'Release must persist shared tax allocation.');
        PurchaseLine.Get(PurchaseHeader."Document Type", PurchaseHeader."No.", LineNo);
        PurchaseLine.TestField(Amount, 180);
        PurchaseLine.TestField("Tax To Be Expensed", 44);
        VerifyTaxDeferral("Deferral Document Type"::Purchase, PurchaseHeader."Document Type".AsInteger(), PurchaseHeader."No.", LineNo, 224);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure SalesDocumentDeferralsExcludeTaxAfterStatisticsDiscount()
    var
        TaxArea: Record "Tax Area";
        TaxDetail: Record "Tax Detail";
        DeferralTemplate: Record "Deferral Template";
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        TempEditedTaxLine: Record "Sales Tax Amount Line" temporary;
        SalesTaxCalculate: Codeunit "Sales Tax Calculate";
    begin
        // [SCENARIO] A statistics discount updates the sales deferral schedule without deferring sales tax.
        if not TaxArea.IsDocumentTaxModeConfigurable() then
            exit;
        Initialize();
        SetStatisticsEditingSetup();
        CreatePolicySalesTaxSetup(TaxArea, TaxDetail, TaxArea."Sales Tax Calculation Mode"::"CA Document");
        CreateDocumentTaxSalesOrder(SalesHeader, SalesLine, TaxArea.Code, TaxDetail."Tax Group Code");
        CreateTaxDeferralTemplate(DeferralTemplate, 100);
        SalesLine.Validate("Deferral Code", DeferralTemplate."Deferral Code");
        SalesLine.Modify(true);

        Assert.IsTrue(
            SalesTaxCalculate.UpdateSalesDocumentStatistics(SalesHeader, TempEditedTaxLine, true, 20),
            'Statistics must update the opted-in document.');

        SalesLine.Get(SalesLine."Document Type", SalesLine."Document No.", SalesLine."Line No.");
        SalesLine.TestField(Amount, 180);
        SalesLine.TestField("Amount Including VAT", 206);
        VerifyTaxDeferral("Deferral Document Type"::Sales, SalesHeader."Document Type".AsInteger(), SalesHeader."No.", SalesLine."Line No.", 180);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure PurchaseDocumentFullDeferralPostsUseTaxAsDeferredExpense()
    var
        TaxArea: Record "Tax Area";
        TaxDetail: Record "Tax Detail";
        TaxJurisdiction: Record "Tax Jurisdiction";
        DeferralTemplate: Record "Deferral Template";
        PurchaseSetup: Record "Purchases & Payables Setup";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        PurchaseInvoiceHeader: Record "Purch. Inv. Header";
        DocumentNo: Code[20];
        PostingDate: Date;
    begin
        // [SCENARIO] A full deferral posts the allocated use-tax expense exactly once and does not increase vendor payables.
        if not TaxArea.IsDocumentTaxModeConfigurable() then
            exit;
        Initialize();
        SetStatisticsEditingSetup();
        PurchaseSetup.Get();
        PurchaseSetup."Discount Posting" := PurchaseSetup."Discount Posting"::"No Discounts";
        PurchaseSetup.Modify();
        CreatePolicySalesTaxSetup(TaxArea, TaxDetail, TaxArea."Sales Tax Calculation Mode"::"CA Document");
        TaxJurisdiction.Get(TaxDetail."Tax Jurisdiction Code");
        TaxJurisdiction."Reverse Charge (Purchases)" := LibraryERM.CreateGLAccountNo();
        TaxJurisdiction.Modify();
        CreateDocumentTaxPurchaseOrder(PurchaseHeader, PurchaseLine, TaxArea.Code, TaxDetail."Tax Group Code");
        PurchaseLine.Validate("Use Tax", true);
        CreateTaxDeferralTemplate(DeferralTemplate, 100);
        PurchaseLine.Validate("Deferral Code", DeferralTemplate."Deferral Code");
        PurchaseLine.Modify(true);
        PostingDate := PurchaseHeader."Posting Date";

        DocumentNo := LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, true);

        VerifyPostedPurchaseTaxDeferral(DocumentNo, DeferralTemplate."Deferral Account", PostingDate, 230, 230);
        VerifyGLEntry(DocumentNo, TaxJurisdiction."Reverse Charge (Purchases)", -30);
        PurchaseInvoiceHeader.Get(DocumentNo);
        PurchaseInvoiceHeader.CalcFields("Amount Including VAT");
        PurchaseInvoiceHeader.TestField("Amount Including VAT", 200);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure PurchaseDocumentPartialDeferralsIncludeDiscountedUseTaxInFCY()
    var
        TaxArea: Record "Tax Area";
        TaxDetail: Record "Tax Detail";
        TaxJurisdiction: Record "Tax Jurisdiction";
        DeferralTemplate: Record "Deferral Template";
        Currency: Record Currency;
        VATPostingSetup: Record "VAT Posting Setup";
        GeneralPostingSetup: Record "General Posting Setup";
        PurchaseSetup: Record "Purchases & Payables Setup";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        PurchaseInvoiceHeader: Record "Purch. Inv. Header";
        DocumentNo: Code[20];
        OrderNo: Code[20];
        PostingDate: Date;
        InvoiceNo: Integer;
    begin
        // [SCENARIO] Two partial FCY invoices defer discounted net plus invoice-specific use tax, not a prorated whole-order tax.
        if not TaxArea.IsDocumentTaxModeConfigurable() then
            exit;
        Initialize();
        SetStatisticsEditingSetup();
        PurchaseSetup.Get();
        PurchaseSetup."Discount Posting" := PurchaseSetup."Discount Posting"::"All Discounts";
        PurchaseSetup.Modify();
        CreatePolicySalesTaxSetup(TaxArea, TaxDetail, TaxArea."Sales Tax Calculation Mode"::"CA Document");
        TaxJurisdiction.Get(TaxDetail."Tax Jurisdiction Code");
        TaxJurisdiction."Reverse Charge (Purchases)" := LibraryERM.CreateGLAccountNo();
        TaxJurisdiction.Modify();
        CreateStatisticsCurrency(Currency);
        LibraryPurchase.CreatePurchHeader(PurchaseHeader, PurchaseHeader."Document Type"::Order, CreateVendor(true, false));
        PurchaseHeader.Validate("Tax Area Code", TaxArea.Code);
        PurchaseHeader.Validate("Currency Code", Currency.Code);
        PurchaseHeader."Currency Factor" := 2;
        PurchaseHeader.Modify(true);
        CreateVATPostingSetup(VATPostingSetup, PurchaseHeader."VAT Bus. Posting Group");
        LibraryPurchase.CreatePurchaseLine(
            PurchaseLine, PurchaseHeader, PurchaseLine.Type::Item, CreateItem(VATPostingSetup."VAT Prod. Posting Group"), 10);
        PurchaseLine.Validate("Tax Group Code", TaxDetail."Tax Group Code");
        PurchaseLine.Validate("Direct Unit Cost", 40);
        PurchaseLine.Validate("Line Discount %", 10);
        PurchaseLine.Validate("Inv. Discount Amount", 40);
        PurchaseLine.Validate("Use Tax", true);
        PurchaseLine.Validate("Qty. to Receive", 5);
        PurchaseLine.Validate("Qty. to Invoice", 5);
        CreateTaxDeferralTemplate(DeferralTemplate, 50);
        PurchaseLine.Validate("Deferral Code", DeferralTemplate."Deferral Code");
        PurchaseLine.Modify(true);
        GeneralPostingSetup.Get(PurchaseLine."Gen. Bus. Posting Group", PurchaseLine."Gen. Prod. Posting Group");
        GeneralPostingSetup."Purch. Inv. Disc. Account" := LibraryERM.CreateGLAccountNo();
        GeneralPostingSetup."Purch. Line Disc. Account" := LibraryERM.CreateGLAccountNo();
        GeneralPostingSetup.Modify();
        PostingDate := PurchaseHeader."Posting Date";
        OrderNo := PurchaseHeader."No.";

        for InvoiceNo := 1 to 2 do begin
            PurchaseHeader.Get(PurchaseHeader."Document Type"::Order, OrderNo);
            PurchaseHeader."Vendor Invoice No." :=
                LibraryUtility.GenerateRandomCode(PurchaseHeader.FieldNo("Vendor Invoice No."), Database::"Purchase Header");
            PurchaseHeader.Modify(true);

            DocumentNo := LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, true);

            VerifyPostedPurchaseTaxDeferral(DocumentNo, DeferralTemplate."Deferral Account", PostingDate, 88, 44);
            VerifyGLEntry(DocumentNo, TaxJurisdiction."Reverse Charge (Purchases)", -8);
            PurchaseInvoiceHeader.Get(DocumentNo);
            PurchaseInvoiceHeader.CalcFields("Amount Including VAT");
            PurchaseInvoiceHeader.TestField("Amount Including VAT", 160);
        end;
    end;

    [Test]
    [Scope('OnPrem')]
    procedure SalesLineEntryRecalculatesPendingPriceQuantityAndDiscount()
    var
        TaxArea: Record "Tax Area";
        TaxDetail: Record "Tax Detail";
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        SecondSalesLine: Record "Sales Line";
        NegativeSalesLine: Record "Sales Line";
        StoredSalesLine: Record "Sales Line";
    begin
        // [SCENARIO] Line validation allocates document tax to the pending edit without saving it or changing sibling lines.
        if not TaxArea.IsDocumentTaxModeConfigurable() then
            exit;
        Initialize();
        CreatePolicySalesTaxSetup(TaxArea, TaxDetail, TaxArea."Sales Tax Calculation Mode"::"CA Document");
        CreateDocumentTaxSalesOrder(SalesHeader, SalesLine, TaxArea.Code, TaxDetail."Tax Group Code");
        LibrarySales.CreateSalesLine(SecondSalesLine, SalesHeader, SalesLine.Type, SalesLine."No.", 10);
        SecondSalesLine.Validate("Tax Group Code", TaxDetail."Tax Group Code");
        SecondSalesLine.Validate("Unit Price", 20);
        SecondSalesLine.Modify(true);
        LibrarySales.CreateSalesLine(NegativeSalesLine, SalesHeader, SalesLine.Type, SalesLine."No.", -1);
        NegativeSalesLine.Validate("Tax Group Code", TaxDetail."Tax Group Code");
        NegativeSalesLine.Validate("Unit Price", 20);
        NegativeSalesLine.Modify(true);
        SalesLine.Get(SalesLine."Document Type", SalesLine."Document No.", SalesLine."Line No.");
        StoredSalesLine := SalesLine;

        SalesLine.Validate("Unit Price", 30);
        SalesLine.TestField(Amount, 300);
        // The jurisdiction threshold applies to the net base, including the negative line.
        SalesLine.TestField("Amount Including VAT", 353.75);
        SalesLine.TestField("Outstanding Amount", 353.75);
        SalesLine.Validate(Quantity, 5);
        SalesLine.Validate("Unit Price", 20);
        SalesLine.TestField(Amount, 100);
        SalesLine.TestField("Amount Including VAT", 116.43);
        SalesLine.Validate("Line Discount %", 10);
        SalesLine.TestField(Amount, 90);
        SalesLine.TestField("Amount Including VAT", 104.67);
        SalesLine.Validate("Tax Liable", false);
        SalesLine.TestField("Amount Including VAT", 90);
        SalesLine.TestField("VAT %", 0);

        SalesLine.Get(StoredSalesLine."Document Type", StoredSalesLine."Document No.", StoredSalesLine."Line No.");
        SalesLine.TestField(Quantity, StoredSalesLine.Quantity);
        SalesLine.TestField("Unit Price", StoredSalesLine."Unit Price");
        SalesLine.TestField("Amount Including VAT", StoredSalesLine."Amount Including VAT");
        SecondSalesLine.Get(SecondSalesLine."Document Type", SecondSalesLine."Document No.", SecondSalesLine."Line No.");
        SecondSalesLine.TestField("Amount Including VAT", 235);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure PurchaseLineEntryRecalculatesPendingUseTaxAndExpense()
    var
        TaxArea: Record "Tax Area";
        TaxDetail: Record "Tax Detail";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        SecondPurchaseLine: Record "Purchase Line";
        StoredPurchaseLine: Record "Purchase Line";
    begin
        // [SCENARIO] Pending cost and use-tax changes retain expense tax while keeping use tax out of vendor amounts.
        if not TaxArea.IsDocumentTaxModeConfigurable() then
            exit;
        Initialize();
        CreatePolicySalesTaxSetup(TaxArea, TaxDetail, TaxArea."Sales Tax Calculation Mode"::"CA Document");
        TaxDetail."Expense/Capitalize" := true;
        TaxDetail.Modify();
        CreateDocumentTaxPurchaseOrder(PurchaseHeader, PurchaseLine, TaxArea.Code, TaxDetail."Tax Group Code");
        LibraryPurchase.CreatePurchaseLine(SecondPurchaseLine, PurchaseHeader, PurchaseLine.Type, PurchaseLine."No.", 10);
        SecondPurchaseLine.Validate("Tax Group Code", TaxDetail."Tax Group Code");
        SecondPurchaseLine.Validate("Direct Unit Cost", 20);
        SecondPurchaseLine.Modify(true);
        PurchaseLine.Get(PurchaseLine."Document Type", PurchaseLine."Document No.", PurchaseLine."Line No.");
        StoredPurchaseLine := PurchaseLine;

        PurchaseLine.Validate("Direct Unit Cost", 30);
        PurchaseLine.TestField(Amount, 300);
        PurchaseLine.TestField("Amount Including VAT", 354);
        PurchaseLine.TestField("Tax To Be Expensed", 54);
        PurchaseLine.Validate("Use Tax", true);
        PurchaseLine.TestField("Amount Including VAT", 300);
        PurchaseLine.TestField("Tax To Be Expensed", 50);
        PurchaseLine.Validate("Tax Liable", false);
        PurchaseLine.TestField("Amount Including VAT", 300);
        PurchaseLine.TestField("Tax To Be Expensed", 0);
        PurchaseLine.TestField("VAT %", 0);

        PurchaseLine.Get(StoredPurchaseLine."Document Type", StoredPurchaseLine."Document No.", StoredPurchaseLine."Line No.");
        PurchaseLine.TestField("Direct Unit Cost", StoredPurchaseLine."Direct Unit Cost");
        PurchaseLine.TestField("Use Tax", false);
        PurchaseLine.TestField("Amount Including VAT", StoredPurchaseLine."Amount Including VAT");
        PurchaseLine.TestField("Tax To Be Expensed", StoredPurchaseLine."Tax To Be Expensed");
        SecondPurchaseLine.Get(SecondPurchaseLine."Document Type", SecondPurchaseLine."Document No.", SecondPurchaseLine."Line No.");
        SecondPurchaseLine.TestField("Amount Including VAT", 235);
        SecondPurchaseLine.TestField("Tax To Be Expensed", 35);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure SalesLineEntryZeroQuantityDoesNotSavePendingEdit()
    var
        TaxArea: Record "Tax Area";
        TaxDetail: Record "Tax Detail";
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        StoredSalesLine: Record "Sales Line";
    begin
        // [SCENARIO] Reducing a document-tax line to zero must not invoke the legacy early Modify during field validation.
        if not TaxArea.IsDocumentTaxModeConfigurable() then
            exit;
        Initialize();
        CreatePolicySalesTaxSetup(TaxArea, TaxDetail, TaxArea."Sales Tax Calculation Mode"::"CA Document");
        CreateDocumentTaxSalesOrder(SalesHeader, SalesLine, TaxArea.Code, TaxDetail."Tax Group Code");
        SalesLine.Get(SalesLine."Document Type", SalesLine."Document No.", SalesLine."Line No.");
        StoredSalesLine := SalesLine;

        SalesLine.Validate(Quantity, 0);

        SalesLine.TestField(Amount, 0);
        SalesLine.TestField("VAT Base Amount", 0);
        SalesLine.TestField("Amount Including VAT", 0);
        SalesLine.TestField("Outstanding Amount", 0);
        StoredSalesLine.Get(StoredSalesLine."Document Type", StoredSalesLine."Document No.", StoredSalesLine."Line No.");
        StoredSalesLine.TestField(Quantity, 10);
        StoredSalesLine.TestField(Amount, 200);
        StoredSalesLine.TestField("Amount Including VAT", 230);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure PurchaseLineEntryZeroQuantityClearsPendingExpenseTax()
    var
        TaxArea: Record "Tax Area";
        TaxDetail: Record "Tax Detail";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        StoredPurchaseLine: Record "Purchase Line";
    begin
        // [SCENARIO] A zero-quantity use-tax edit clears its expense in memory without saving the edit.
        if not TaxArea.IsDocumentTaxModeConfigurable() then
            exit;
        Initialize();
        CreatePolicySalesTaxSetup(TaxArea, TaxDetail, TaxArea."Sales Tax Calculation Mode"::"CA Document");
        CreateDocumentTaxPurchaseOrder(PurchaseHeader, PurchaseLine, TaxArea.Code, TaxDetail."Tax Group Code");
        PurchaseLine.Validate("Use Tax", true);
        PurchaseLine.Modify(true);
        PurchaseLine.Get(PurchaseLine."Document Type", PurchaseLine."Document No.", PurchaseLine."Line No.");
        StoredPurchaseLine := PurchaseLine;

        PurchaseLine.Validate(Quantity, 0);

        PurchaseLine.TestField(Amount, 0);
        PurchaseLine.TestField("Amount Including VAT", 0);
        PurchaseLine.TestField("Tax To Be Expensed", 0);
        PurchaseLine.TestField("Outstanding Amount", 0);
        StoredPurchaseLine.Get(StoredPurchaseLine."Document Type", StoredPurchaseLine."Document No.", StoredPurchaseLine."Line No.");
        StoredPurchaseLine.TestField(Quantity, 10);
        StoredPurchaseLine.TestField(Amount, 200);
        StoredPurchaseLine.TestField("Tax To Be Expensed", 30);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure PurchaseLineEntryUsesWholeTemporaryDocumentInFCY()
    var
        TaxArea: Record "Tax Area";
        TaxDetail: Record "Tax Detail";
        Currency: Record Currency;
        PurchaseHeader: Record "Purchase Header";
        TempPurchaseLine: Record "Purchase Line" temporary;
        OriginalView: Text;
    begin
        // [SCENARIO] A filtered temporary line uses its document peers and pending amount for FCY threshold allocation.
        if not TaxArea.IsDocumentTaxModeConfigurable() then
            exit;
        Initialize();
        CreatePolicySalesTaxSetup(TaxArea, TaxDetail, TaxArea."Sales Tax Calculation Mode"::"CA Document");
        TaxDetail."Expense/Capitalize" := true;
        TaxDetail.Modify();
        CreateStatisticsCurrency(Currency);
        PreparePolicyPurchaseHeader(PurchaseHeader, TaxArea.Code);
        PurchaseHeader."Currency Code" := Currency.Code;
        PurchaseHeader."Currency Factor" := 2;
        PurchaseHeader.Insert();
        CreatePolicyPurchaseLine(TempPurchaseLine, PurchaseHeader, TaxDetail."Tax Group Code", 10000);
        CreatePolicyPurchaseLine(TempPurchaseLine, PurchaseHeader, TaxDetail."Tax Group Code", 20000);
        TempPurchaseLine.Get(PurchaseHeader."Document Type", PurchaseHeader."No.", 10000);
        TempPurchaseLine."Line Amount" := 310;
        TempPurchaseLine.SetRange("Line No.", 10000);
        OriginalView := TempPurchaseLine.GetView();
        TempPurchaseLine.SetPurchHeader(PurchaseHeader);

        TempPurchaseLine.UpdateVATAmounts();

        Assert.AreEqual(OriginalView, TempPurchaseLine.GetView(), 'Line entry must preserve the caller view.');
        TempPurchaseLine.TestField(Amount, 300);
        TempPurchaseLine.TestField("Amount Including VAT", 345);
        TempPurchaseLine.TestField("Tax To Be Expensed", 45);
        TempPurchaseLine.TestField("Outstanding Amount (LCY)", 86.25);
        TempPurchaseLine.Get(PurchaseHeader."Document Type", PurchaseHeader."No.", 10000);
        TempPurchaseLine.TestField("Line Amount", 110);
        TempPurchaseLine.TestField("Amount Including VAT", 0);
        TempPurchaseLine.Get(PurchaseHeader."Document Type", PurchaseHeader."No.", 20000);
        TempPurchaseLine.TestField("Amount Including VAT", 0);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure SalesDocumentTotalsPreviewPendingEditsAndStoredSubpageAmounts()
    var
        TaxArea: Record "Tax Area";
        TaxDetail: Record "Tax Detail";
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        OldSalesLine: Record "Sales Line";
        TotalSalesLine: Record "Sales Line";
        TempSalesLine: Record "Sales Line" temporary;
        DocumentTotals: Codeunit "Document Totals";
        VATAmount: Decimal;
        InvoiceDiscountAmount: Decimal;
        InvoiceDiscountPct: Decimal;
    begin
        // [SCENARIO] Page/delta totals include unsaved edits; subpage refresh uses stored lines without rewriting them.
        if not TaxArea.IsDocumentTaxModeConfigurable() then
            exit;
        Initialize();
        CreatePolicySalesTaxSetup(TaxArea, TaxDetail, TaxArea."Sales Tax Calculation Mode"::"CA Document");
        PreparePolicySalesHeader(SalesHeader, TaxArea.Code);
        SalesHeader.Insert();
        CreatePolicySalesLine(TempSalesLine, SalesHeader, TaxDetail."Tax Group Code", 10000);
        SalesLine := TempSalesLine;
        SalesLine.Insert();
        CreatePolicySalesLine(TempSalesLine, SalesHeader, TaxDetail."Tax Group Code", 20000);
        SalesLine := TempSalesLine;
        SalesLine.Insert();
        SalesLine.Get(SalesHeader."Document Type", SalesHeader."No.", 10000);
        OldSalesLine := SalesLine;
        SalesLine."Line Amount" := 210;
        InvoiceDiscountAmount := 20;

        DocumentTotals.SalesDeltaUpdateTotals(SalesLine, OldSalesLine, TotalSalesLine, VATAmount, InvoiceDiscountAmount, InvoiceDiscountPct);

        TotalSalesLine.TestField(Amount, 300);
        TotalSalesLine.TestField("Amount Including VAT", 350);
        SalesLine.TestField("Amount Including VAT", 233.33);
        Assert.AreEqual(50, VATAmount, 'Delta totals must include the changed CA document threshold.');
        DocumentTotals.CalculateSalesSubPageTotals(SalesHeader, TotalSalesLine, VATAmount, InvoiceDiscountAmount, InvoiceDiscountPct);
        TotalSalesLine.TestField(Amount, 200);
        TotalSalesLine.TestField("Amount Including VAT", 230);
        Assert.AreEqual(30, VATAmount, 'A stored-only refresh must not accidentally overlay the aggregate as a document line.');
        DocumentTotals.CalculateSalesPageTotals(TotalSalesLine, VATAmount, SalesLine);
        TotalSalesLine.TestField("Amount Including VAT", 350);
        SalesLine.Get(SalesHeader."Document Type", SalesHeader."No.", 10000);
        SalesLine.TestField("Line Amount", 110);
        SalesLine.TestField("Amount Including VAT", 0);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure PurchaseDocumentPreviewIncludesNewUseTaxLineInFCY()
    var
        TaxArea: Record "Tax Area";
        TaxDetail: Record "Tax Detail";
        Currency: Record Currency;
        PurchaseHeader: Record "Purchase Header";
        TempPurchaseLine: Record "Purchase Line" temporary;
        TempPreviewPurchaseLine: Record "Purchase Line" temporary;
        TempSalesTaxAmountLine: Record "Sales Tax Amount Line" temporary;
        SalesTaxCalculate: Codeunit "Sales Tax Calculate";
    begin
        // [SCENARIO] An uninserted use-tax line is previewed with FCY expense tax without appearing in source storage.
        if not TaxArea.IsDocumentTaxModeConfigurable() then
            exit;
        Initialize();
        CreatePolicySalesTaxSetup(TaxArea, TaxDetail, TaxArea."Sales Tax Calculation Mode"::"US Document");
        LibraryERM.CreateCurrency(Currency);
        Currency."Amount Rounding Precision" := 0.01;
        Currency.Modify();
        LibraryERM.CreateExchangeRate(Currency.Code, WorkDate(), 2, 2);
        PreparePolicyPurchaseHeader(PurchaseHeader, TaxArea.Code);
        PurchaseHeader."Currency Code" := Currency.Code;
        PurchaseHeader."Currency Factor" := 2;
        CreatePolicyPurchaseLine(TempPurchaseLine, PurchaseHeader, TaxDetail."Tax Group Code", 10000);
        TempPurchaseLine."Line Amount" := 210;
        TempPurchaseLine.Modify();
        TempPurchaseLine."Line No." := 20000;
        TempPurchaseLine."Use Tax" := true;
        TempPurchaseLine.SetRange("Line No.", 20000);

        Assert.IsTrue(
            SalesTaxCalculate.PreviewPurchaseDocumentTax(PurchaseHeader, TempPurchaseLine, true, TempPreviewPurchaseLine, TempSalesTaxAmountLine),
            'The explicit US policy must enable a document preview.');

        TempPurchaseLine.TestField("Amount Including VAT", 200);
        TempPurchaseLine.TestField("Tax To Be Expensed", 20);
        TempPurchaseLine.TestField("Outstanding Amount (LCY)", 50);
        Assert.IsTrue(TempPurchaseLine.IsEmpty(), 'The pending line must not be inserted into source storage.');
        Assert.RecordCount(TempPreviewPurchaseLine, 2);
        TempPreviewPurchaseLine.Get(PurchaseHeader."Document Type", PurchaseHeader."No.", 10000);
        TempPreviewPurchaseLine.TestField("Amount Including VAT", 220);
        TempPurchaseLine.Get(PurchaseHeader."Document Type", PurchaseHeader."No.", 10000);
        TempPurchaseLine.TestField("Amount Including VAT", 0);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure PurchaseDocumentTotalsKeepUseTaxOutOfVendorAmounts()
    var
        TaxArea: Record "Tax Area";
        TaxDetail: Record "Tax Detail";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        OldPurchaseLine: Record "Purchase Line";
        TotalPurchaseLine: Record "Purchase Line";
        TempPurchaseLine: Record "Purchase Line" temporary;
        DocumentTotals: Codeunit "Document Totals";
        VATAmount: Decimal;
        InvoiceDiscountAmount: Decimal;
        InvoiceDiscountPct: Decimal;
    begin
        // [SCENARIO] Preview totals expose expense tax without charging use tax to the vendor or applying legacy VAT grouping.
        if not TaxArea.IsDocumentTaxModeConfigurable() then
            exit;
        Initialize();
        CreatePolicySalesTaxSetup(TaxArea, TaxDetail, TaxArea."Sales Tax Calculation Mode"::"CA Document");
        TaxDetail."Expense/Capitalize" := true;
        TaxDetail.Modify();
        PreparePolicyPurchaseHeader(PurchaseHeader, TaxArea.Code);
        PurchaseHeader.Insert();
        CreatePolicyPurchaseLine(TempPurchaseLine, PurchaseHeader, TaxDetail."Tax Group Code", 10000);
        PurchaseLine := TempPurchaseLine;
        PurchaseLine.Insert();
        CreatePolicyPurchaseLine(TempPurchaseLine, PurchaseHeader, TaxDetail."Tax Group Code", 20000);
        TempPurchaseLine."Use Tax" := true;
        PurchaseLine := TempPurchaseLine;
        PurchaseLine.Insert();
        PurchaseLine.Get(PurchaseHeader."Document Type", PurchaseHeader."No.", 10000);
        OldPurchaseLine := PurchaseLine;
        PurchaseLine."Line Amount" := 210;
        InvoiceDiscountAmount := 20;

        DocumentTotals.PurchaseDeltaUpdateTotals(PurchaseLine, OldPurchaseLine, TotalPurchaseLine, VATAmount, InvoiceDiscountAmount, InvoiceDiscountPct);

        TotalPurchaseLine.TestField(Amount, 300);
        TotalPurchaseLine.TestField("Amount Including VAT", 330);
        TotalPurchaseLine.TestField("Tax To Be Expensed", 40);
        Assert.AreEqual(30, VATAmount, 'Vendor VAT must exclude use tax.');
        DocumentTotals.CalculatePurchaseSubPageTotals(PurchaseHeader, TotalPurchaseLine, VATAmount, InvoiceDiscountAmount, InvoiceDiscountPct);
        TotalPurchaseLine.TestField(Amount, 200);
        TotalPurchaseLine.TestField("Amount Including VAT", 210);
        TotalPurchaseLine.TestField("Tax To Be Expensed", 20);
        Assert.AreEqual(10, VATAmount, 'Legacy VAT grouping must not overwrite document tax.');
        DocumentTotals.CalculatePurchasePageTotals(TotalPurchaseLine, VATAmount, PurchaseLine);
        TotalPurchaseLine.TestField("Amount Including VAT", 330);
        PurchaseLine.Get(PurchaseHeader."Document Type", PurchaseHeader."No.", 10000);
        PurchaseLine.TestField("Line Amount", 110);
        PurchaseLine.TestField("Tax To Be Expensed", 0);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure DocumentTaxPreviewPreservesLegacyBuffers()
    var
        TaxArea: Record "Tax Area";
        SalesHeader: Record "Sales Header";
        TempSalesLine: Record "Sales Line" temporary;
        TempPreviewSalesLine: Record "Sales Line" temporary;
        TempSalesTaxAmountLine: Record "Sales Tax Amount Line" temporary;
        SalesTaxCalculate: Codeunit "Sales Tax Calculate";
    begin
        // [SCENARIO] Legacy must not clear preview buffers or apply unsupported-setup checks.
        if not TaxArea.IsDocumentTaxModeConfigurable() then
            exit;
        Initialize();
        TaxArea.Get(CreateTaxArea());
        PreparePolicySalesHeader(SalesHeader, TaxArea.Code);
        SalesHeader."Prices Including VAT" := true;
        CreatePolicySalesLine(TempSalesLine, SalesHeader, '', 10000);
        TempSalesLine."Amount Including VAT" := 123;
        TempPreviewSalesLine."Amount Including VAT" := 321;
        TempPreviewSalesLine.Insert();
        TempSalesTaxAmountLine."Tax Amount" := 23;
        TempSalesTaxAmountLine.Insert();

        Assert.IsFalse(
            SalesTaxCalculate.PreviewSalesDocumentTax(SalesHeader, TempSalesLine, true, TempPreviewSalesLine, TempSalesTaxAmountLine),
            'Legacy must retain the existing preview path.');

        TempSalesLine.TestField("Amount Including VAT", 123);
        TempPreviewSalesLine.FindFirst();
        TempPreviewSalesLine.TestField("Amount Including VAT", 321);
        TempSalesTaxAmountLine.FindFirst();
        TempSalesTaxAmountLine.TestField("Tax Amount", 23);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure DocumentTaxPreviewRestoresPendingLineOnValidationError()
    var
        TaxArea: Record "Tax Area";
        SecondTaxArea: Record "Tax Area";
        TaxDetail: Record "Tax Detail";
        SalesHeader: Record "Sales Header";
        TempSalesLine: Record "Sales Line" temporary;
        TempPreviewSalesLine: Record "Sales Line" temporary;
        TempSalesTaxAmountLine: Record "Sales Tax Amount Line" temporary;
        SalesTaxCalculate: Codeunit "Sales Tax Calculate";
        OriginalView: Text;
    begin
        // [SCENARIO] Invalid pending setup does not overwrite the source record/view or an existing preview result.
        if not TaxArea.IsDocumentTaxModeConfigurable() then
            exit;
        Initialize();
        CreatePolicySalesTaxSetup(TaxArea, TaxDetail, TaxArea."Sales Tax Calculation Mode"::"US Document");
        SecondTaxArea.Get(CreateTaxArea());
        PreparePolicySalesHeader(SalesHeader, TaxArea.Code);
        CreatePolicySalesLine(TempSalesLine, SalesHeader, TaxDetail."Tax Group Code", 10000);
        TempSalesLine."Tax Area Code" := SecondTaxArea.Code;
        TempSalesLine.SetRange("Line No.", 10000);
        OriginalView := TempSalesLine.GetView();
        TempPreviewSalesLine."Amount Including VAT" := 321;
        TempPreviewSalesLine.Insert();

        asserterror SalesTaxCalculate.PreviewSalesDocumentTax(SalesHeader, TempSalesLine, true, TempPreviewSalesLine, TempSalesTaxAmountLine);
        Assert.ExpectedError('must use the same document sales tax calculation mode');

        Assert.AreEqual(OriginalView, TempSalesLine.GetView(), 'An invalid preview must restore the source view.');
        TempSalesLine.TestField("Tax Area Code", SecondTaxArea.Code);
        TempSalesLine.Get(SalesHeader."Document Type", SalesHeader."No.", 10000);
        TempSalesLine.TestField("Tax Area Code", TaxArea.Code);
        TempSalesLine.TestField("Amount Including VAT", 0);
        TempPreviewSalesLine.FindFirst();
        TempPreviewSalesLine.TestField("Amount Including VAT", 321);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure SalesStatisticsPreviewRoundsDocumentTaxWithoutWritingSource()
    var
        TaxArea: Record "Tax Area";
        TaxDetail: Record "Tax Detail";
        Currency: Record Currency;
        VATPostingSetup: Record "VAT Posting Setup";
        CustomerPostingGroup: Record "Customer Posting Group";
        GLAccount: Record "G/L Account";
        SalesHeader: Record "Sales Header";
        TempSalesLine: Record "Sales Line" temporary;
        TempPreview: Record "Sales Line" temporary;
        TempTaxLine: Record "Sales Tax Amount Line" temporary;
        TotalSalesLine: Record "Sales Line";
        TotalSalesLineLCY: Record "Sales Line";
        SalesSetup: Record "Sales & Receivables Setup";
        SalesTaxCalculate: Codeunit "Sales Tax Calculate";
        AdjustedCost: Decimal;
        OriginalView: Text;
    begin
        // [SCENARIO] Statistics use document thresholds, FCY amounts and a taxed rounding account without changing source lines.
        if not TaxArea.IsDocumentTaxModeConfigurable() then
            exit;
        Initialize();
        CreatePolicySalesTaxSetup(TaxArea, TaxDetail, TaxArea."Sales Tax Calculation Mode"::"CA Document");
        CreateStatisticsCurrency(Currency);
        CreateStatisticsRoundingAccount(GLAccount, VATPostingSetup);
        LibrarySales.CreateCustomerPostingGroup(CustomerPostingGroup);
        CustomerPostingGroup."Invoice Rounding Account" := GLAccount."No.";
        CustomerPostingGroup.Modify();
        SalesSetup.Get();
        SalesSetup."Invoice Rounding" := true;
        SalesSetup.Modify();
        PreparePolicySalesHeader(SalesHeader, TaxArea.Code);
        SalesHeader."Currency Code" := Currency.Code;
        SalesHeader."Currency Factor" := 2;
        SalesHeader."Customer Posting Group" := CustomerPostingGroup.Code;
        SalesHeader."VAT Bus. Posting Group" := VATPostingSetup."VAT Bus. Posting Group";
        CreatePolicySalesLine(TempSalesLine, SalesHeader, TaxDetail."Tax Group Code", 10000);
        TempSalesLine."Line Amount" := 110.30;
        TempSalesLine.Modify();
        CreatePolicySalesLine(TempSalesLine, SalesHeader, TaxDetail."Tax Group Code", 20000);
        TempSalesLine."Line Amount" := 110.30;
        TempSalesLine.Modify();
        TempSalesLine.Init();
        TempSalesLine."Line No." := 30000;
        TempSalesLine.Type := TempSalesLine.Type::"G/L Account";
        TempSalesLine."No." := GLAccount."No.";
        TempSalesLine."System-Created Entry" := true;
        TempSalesLine."VAT Calculation Type" := TempSalesLine."VAT Calculation Type"::"Normal VAT";
        TempSalesLine."Amount Including VAT" := 42;
        TempSalesLine.Insert();
        TempSalesLine.SetRange("Line No.", 10000);
        TempSalesLine.FindFirst();
        OriginalView := TempSalesLine.GetView();

        Assert.IsTrue(SalesTaxCalculate.PreviewSalesDocumentStatistics(
            SalesHeader, TempSalesLine, TempPreview, TempTaxLine, TotalSalesLine, TotalSalesLineLCY, AdjustedCost), 'Document statistics must be handled.');

        Assert.AreEqual(OriginalView, TempSalesLine.GetView(), 'Statistics must preserve the source view.');
        TempSalesLine.TestField("Amount Including VAT", 0);
        Assert.AreEqual(3, TempPreview.Count(), 'The preview must include both document lines and one rounding line.');
        TotalSalesLine.TestField("Amount Including VAT", 221);
        TempPreview.FindLast();
        TempPreview.TestField("System-Created Entry", true);
        TempPreview.TestField("Amount Including VAT", 0.28);
        TempPreview.TestField(Amount, 0.22);
        TotalSalesLine.TestField(Amount, 200.82);
        TotalSalesLineLCY.TestField(Amount, 100.41);
        TempSalesLine.Get(SalesHeader."Document Type", SalesHeader."No.", 30000);
        TempSalesLine.TestField("Amount Including VAT", 42);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure PurchaseStatisticsKeepUseTaxAndExpenseSeparateInFCY()
    var
        TaxArea: Record "Tax Area";
        TaxDetail: Record "Tax Detail";
        Currency: Record Currency;
        PurchaseHeader: Record "Purchase Header";
        TempPurchaseLine: Record "Purchase Line" temporary;
        TempPreview: Record "Purchase Line" temporary;
        TempTaxLine: Record "Sales Tax Amount Line" temporary;
        TotalPurchaseLine: Record "Purchase Line";
        TotalPurchaseLineLCY: Record "Purchase Line";
        PurchaseSetup: Record "Purchases & Payables Setup";
        SalesTaxCalculate: Codeunit "Sales Tax Calculate";
    begin
        // [SCENARIO] Use tax contributes to expensed tax, not the vendor balance, including in the full statistics totals.
        if not TaxArea.IsDocumentTaxModeConfigurable() then
            exit;
        Initialize();
        CreatePolicySalesTaxSetup(TaxArea, TaxDetail, TaxArea."Sales Tax Calculation Mode"::"CA Document");
        TaxDetail."Expense/Capitalize" := true;
        TaxDetail.Modify();
        CreateStatisticsCurrency(Currency);
        PurchaseSetup.Get();
        PurchaseSetup."Invoice Rounding" := false;
        PurchaseSetup.Modify();
        PreparePolicyPurchaseHeader(PurchaseHeader, TaxArea.Code);
        PurchaseHeader."Currency Code" := Currency.Code;
        PurchaseHeader."Currency Factor" := 2;
        CreatePolicyPurchaseLine(TempPurchaseLine, PurchaseHeader, TaxDetail."Tax Group Code", 10000);
        TempPurchaseLine."Line Amount" := 210;
        TempPurchaseLine."Use Tax" := true;
        TempPurchaseLine.Modify();
        CreatePolicyPurchaseLine(TempPurchaseLine, PurchaseHeader, TaxDetail."Tax Group Code", 20000);
        TempPurchaseLine."Line Amount" := 210;
        TempPurchaseLine.Modify();

        SalesTaxCalculate.PreviewPurchaseDocumentStatistics(
            PurchaseHeader, TempPurchaseLine, TempPreview, TempTaxLine, TotalPurchaseLine, TotalPurchaseLineLCY);

        TotalPurchaseLine.TestField(Amount, 400);
        TotalPurchaseLine.TestField("Amount Including VAT", 420);
        TotalPurchaseLine.TestField("Tax To Be Expensed", 40);
        TotalPurchaseLineLCY.TestField(Amount, 200);
        TotalPurchaseLineLCY.TestField("Tax To Be Expensed", 20);
        TempPurchaseLine.Get(PurchaseHeader."Document Type", PurchaseHeader."No.", 10000);
        TempPurchaseLine.TestField("Amount Including VAT", 0);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure SalesStatisticsDiscountAndTaxEditsUseDocumentCalculation()
    var
        TaxArea: Record "Tax Area";
        TaxDetail: Record "Tax Detail";
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        TempPreview: Record "Sales Line" temporary;
        TempTaxLine: Record "Sales Tax Amount Line" temporary;
        TotalSalesLine: Record "Sales Line";
        TotalSalesLineLCY: Record "Sales Line";
        TaxDifference: Record "Sales Tax Amount Difference";
        SalesTaxCalculate: Codeunit "Sales Tax Calculate";
        AdjustedCost: Decimal;
    begin
        // [SCENARIO] A manual jurisdiction adjustment survives invoice-discount redistribution and can be removed again.
        if not TaxArea.IsDocumentTaxModeConfigurable() then
            exit;
        Initialize();
        SetStatisticsEditingSetup();
        CreatePolicySalesTaxSetup(TaxArea, TaxDetail, TaxArea."Sales Tax Calculation Mode"::"CA Document");
        CreateSalesStatisticsDocument(SalesHeader, SalesLine, TaxArea.Code, TaxDetail."Tax Group Code");
        SalesTaxCalculate.PreviewSalesDocumentStatistics(
            SalesHeader, SalesLine, TempPreview, TempTaxLine, TotalSalesLine, TotalSalesLineLCY, AdjustedCost);
        TempTaxLine.FindFirst();
        TempTaxLine.Validate("Tax Amount", TempTaxLine."Tax Amount" + 0.02);
        TempTaxLine.Modified := true;
        TempTaxLine.Modify();

        SalesTaxCalculate.UpdateSalesDocumentStatistics(SalesHeader, TempTaxLine, true, 40);

        SalesLine.Get(SalesHeader."Document Type", SalesHeader."No.", 10000);
        SalesLine.TestField("Inv. Discount Amount", 20);
        SalesLine.TestField(Amount, 90);
        SalesLine.TestField("Amount Including VAT", 103.01);
        SalesLine.Get(SalesHeader."Document Type", SalesHeader."No.", 20000);
        SalesLine.TestField("Amount Including VAT", 103.01);
        SalesHeader.TestField("Invoice Discount Value", 40);
        TaxDifference.SetRange("Document Product Area", TaxDifference."Document Product Area"::Sales);
        TaxDifference.SetRange("Document No.", SalesHeader."No.");
        TaxDifference.FindFirst();
        TaxDifference.TestField("Tax Difference", 0.02);
        SalesTaxCalculate.PreviewSalesDocumentStatistics(
            SalesHeader, SalesLine, TempPreview, TempTaxLine, TotalSalesLine, TotalSalesLineLCY, AdjustedCost);
        Commit();

        asserterror SalesTaxCalculate.UpdateSalesDocumentStatistics(SalesHeader, TempTaxLine, true, 220);

        Assert.ExpectedError('before reducing its tax base to zero');
        SalesLine.Get(SalesHeader."Document Type", SalesHeader."No.", 10000);
        SalesLine.TestField("Inv. Discount Amount", 20);
        SalesLine.TestField("Amount Including VAT", 103.01);
        SalesTaxCalculate.PreviewSalesDocumentStatistics(
            SalesHeader, SalesLine, TempPreview, TempTaxLine, TotalSalesLine, TotalSalesLineLCY, AdjustedCost);
        TempTaxLine.FindFirst();
        TempTaxLine.Validate("Tax Amount", TempTaxLine."Tax Amount" - TempTaxLine."Tax Difference");
        TempTaxLine.Modified := true;
        TempTaxLine.Modify();
        SalesTaxCalculate.UpdateSalesDocumentStatistics(SalesHeader, TempTaxLine, false, 0);
        Assert.IsTrue(TaxDifference.IsEmpty(), 'Clearing the adjustment must delete the stored difference.');
        SalesLine.Get(SalesHeader."Document Type", SalesHeader."No.", 10000);
        SalesLine.TestField("Amount Including VAT", 103);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure PurchaseStatisticsDiscountRecalculatesUseTax()
    var
        TaxArea: Record "Tax Area";
        TaxDetail: Record "Tax Detail";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        TempPurchaseLine: Record "Purchase Line" temporary;
        TempPreview: Record "Purchase Line" temporary;
        TempTaxLine: Record "Sales Tax Amount Line" temporary;
        TotalPurchaseLine: Record "Purchase Line";
        TotalPurchaseLineLCY: Record "Purchase Line";
        SalesTaxCalculate: Codeunit "Sales Tax Calculate";
    begin
        // [SCENARIO] Editing purchase statistics discounts keeps use tax out of vendor amounts and saves the jurisdiction difference.
        if not TaxArea.IsDocumentTaxModeConfigurable() then
            exit;
        Initialize();
        SetStatisticsEditingSetup();
        CreatePolicySalesTaxSetup(TaxArea, TaxDetail, TaxArea."Sales Tax Calculation Mode"::"CA Document");
        PreparePolicyPurchaseHeader(PurchaseHeader, TaxArea.Code);
        PurchaseHeader.Insert();
        CreatePolicyPurchaseLine(TempPurchaseLine, PurchaseHeader, TaxDetail."Tax Group Code", 10000);
        TempPurchaseLine."Allow Invoice Disc." := true;
        TempPurchaseLine."Use Tax" := true;
        PurchaseLine := TempPurchaseLine;
        PurchaseLine.Insert();
        CreatePolicyPurchaseLine(TempPurchaseLine, PurchaseHeader, TaxDetail."Tax Group Code", 20000);
        TempPurchaseLine."Allow Invoice Disc." := true;
        TempPurchaseLine."Use Tax" := true;
        PurchaseLine := TempPurchaseLine;
        PurchaseLine.Insert();
        SalesTaxCalculate.PreviewPurchaseDocumentStatistics(
            PurchaseHeader, PurchaseLine, TempPreview, TempTaxLine, TotalPurchaseLine, TotalPurchaseLineLCY);
        TempTaxLine.FindFirst();
        TempTaxLine.Validate("Tax Amount", TempTaxLine."Tax Amount" + 0.02);
        TempTaxLine.Modified := true;
        TempTaxLine.Modify();

        SalesTaxCalculate.UpdatePurchaseDocumentStatistics(PurchaseHeader, TempTaxLine, true, 40);

        PurchaseLine.Get(PurchaseHeader."Document Type", PurchaseHeader."No.", 10000);
        PurchaseLine.TestField("Inv. Discount Amount", 20);
        PurchaseLine.TestField(Amount, 90);
        PurchaseLine.TestField("Amount Including VAT", 90);
        PurchaseLine.TestField("Tax To Be Expensed", 13.01);
        PurchaseLine.Get(PurchaseHeader."Document Type", PurchaseHeader."No.", 20000);
        PurchaseLine.TestField("Tax To Be Expensed", 13.01);
        SalesTaxCalculate.PreviewPurchaseDocumentStatistics(
            PurchaseHeader, PurchaseLine, TempPreview, TempTaxLine, TotalPurchaseLine, TotalPurchaseLineLCY);
        Commit();

        asserterror SalesTaxCalculate.UpdatePurchaseDocumentStatistics(PurchaseHeader, TempTaxLine, true, 220);

        Assert.ExpectedError('before reducing its tax base to zero');
        PurchaseLine.Get(PurchaseHeader."Document Type", PurchaseHeader."No.", 10000);
        PurchaseLine.TestField("Inv. Discount Amount", 20);
        PurchaseLine.TestField("Tax To Be Expensed", 13.01);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure SalesStatisticsRejectStaleTaxDifferences()
    var
        TaxArea: Record "Tax Area";
        TaxDetail: Record "Tax Detail";
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        SavedSalesLine: Record "Sales Line";
        TempPreview: Record "Sales Line" temporary;
        TempTaxLine: Record "Sales Tax Amount Line" temporary;
        TotalSalesLine: Record "Sales Line";
        TotalSalesLineLCY: Record "Sales Line";
        SalesTaxCalculate: Codeunit "Sales Tax Calculate";
        AdjustedCost: Decimal;
    begin
        // [SCENARIO] A tax edit based on an outdated document is rejected rather than overwriting another edit.
        if not TaxArea.IsDocumentTaxModeConfigurable() then
            exit;
        Initialize();
        SetStatisticsEditingSetup();
        CreatePolicySalesTaxSetup(TaxArea, TaxDetail, TaxArea."Sales Tax Calculation Mode"::"CA Document");
        CreateSalesStatisticsDocument(SalesHeader, SalesLine, TaxArea.Code, TaxDetail."Tax Group Code");
        SalesTaxCalculate.PreviewSalesDocumentStatistics(
            SalesHeader, SalesLine, TempPreview, TempTaxLine, TotalSalesLine, TotalSalesLineLCY, AdjustedCost);
        TempTaxLine.FindFirst();
        TempTaxLine.Validate("Tax Amount", TempTaxLine."Tax Amount" + 0.02);
        TempTaxLine.Modified := true;
        TempTaxLine.Modify();
        SalesLine."Line Amount" += 10;
        SalesLine.Modify();
        SalesLine.Get(SalesLine."Document Type", SalesLine."Document No.", SalesLine."Line No.");
        SavedSalesLine := SalesLine;
        Commit();

        asserterror SalesTaxCalculate.UpdateSalesDocumentStatistics(SalesHeader, TempTaxLine, false, 0);

        Assert.ExpectedError('The document has changed since the tax details were calculated.');
        SalesLine.Get(SalesHeader."Document Type", SalesHeader."No.", SalesLine."Line No.");
        SalesLine.TestField("Amount Including VAT", SavedSalesLine."Amount Including VAT");
    end;

    [Test]
    [Scope('OnPrem')]
    procedure SalesStatisticsLegacyPreviewPreservesOutputs()
    var
        TaxArea: Record "Tax Area";
        SalesHeader: Record "Sales Header";
        TempSalesLine: Record "Sales Line" temporary;
        TempPreview: Record "Sales Line" temporary;
        TempTaxLine: Record "Sales Tax Amount Line" temporary;
        TotalSalesLine: Record "Sales Line";
        TotalSalesLineLCY: Record "Sales Line";
        SalesTaxCalculate: Codeunit "Sales Tax Calculate";
        AdjustedCost: Decimal;
    begin
        // [SCENARIO] Legacy/NA callers retain their totals and buffers when the document adapter declines.
        Initialize();
        TaxArea.Get(CreateTaxArea());
        PreparePolicySalesHeader(SalesHeader, TaxArea.Code);
        TotalSalesLine.Amount := 123;
        TotalSalesLineLCY.Amount := 456;
        AdjustedCost := 789;
        TempPreview.Insert();

        Assert.IsFalse(SalesTaxCalculate.PreviewSalesDocumentStatistics(
            SalesHeader, TempSalesLine, TempPreview, TempTaxLine, TotalSalesLine, TotalSalesLineLCY, AdjustedCost), 'Legacy policy must not be handled.');

        TotalSalesLine.TestField(Amount, 123);
        TotalSalesLineLCY.TestField(Amount, 456);
        Assert.AreEqual(789, AdjustedCost, 'Legacy adjusted costs must not be changed.');
        Assert.AreEqual(1, TempPreview.Count(), 'Legacy preview storage must not be cleared.');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure SalesStatisticsPageSavesDiscountAndJurisdictionAdjustment()
    var
        TaxArea: Record "Tax Area";
        TaxDetail: Record "Tax Detail";
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        SalesStatistics: TestPage "Sales Statistics";
    begin
        // [SCENARIO] Statistics subpage edits and the parent invoice-discount editor use the same document-tax calculation.
        if not TaxArea.IsDocumentTaxModeConfigurable() then
            exit;
        Initialize();
        SetStatisticsEditingSetup();
        CreatePolicySalesTaxSetup(TaxArea, TaxDetail, TaxArea."Sales Tax Calculation Mode"::"CA Document");
        CreateSalesStatisticsDocument(SalesHeader, SalesLine, TaxArea.Code, TaxDetail."Tax Group Code");

        SalesStatistics.Trap();
        Page.Run(Page::"Sales Statistics", SalesHeader);
        SalesStatistics.DocumentTaxLines.First();
        SalesStatistics.DocumentTaxLines."Tax Amount".SetValue(30.02);
        SalesStatistics.TotalAmount2.AssertEquals(230.02);
        SalesStatistics.InvDiscountAmount.SetValue(40);
        SalesStatistics.TotalAmount2.AssertEquals(206.02);
        SalesStatistics.Close();

        SalesLine.Get(SalesHeader."Document Type", SalesHeader."No.", 10000);
        SalesLine.TestField("Amount Including VAT", 103.01);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure SalesStatisticsRejectTaxDifferencesAboveCurrencyLimit()
    var
        TaxArea: Record "Tax Area";
        TaxDetail: Record "Tax Detail";
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        TempPreview: Record "Sales Line" temporary;
        TempTaxLine: Record "Sales Tax Amount Line" temporary;
        TotalSalesLine: Record "Sales Line";
        TotalSalesLineLCY: Record "Sales Line";
        SalesTaxCalculate: Codeunit "Sales Tax Calculate";
        AdjustedCost: Decimal;
    begin
        // [SCENARIO] The persistence boundary enforces the maximum even when a caller bypasses page validation.
        if not TaxArea.IsDocumentTaxModeConfigurable() then
            exit;
        Initialize();
        SetStatisticsEditingSetup();
        CreatePolicySalesTaxSetup(TaxArea, TaxDetail, TaxArea."Sales Tax Calculation Mode"::"CA Document");
        CreateSalesStatisticsDocument(SalesHeader, SalesLine, TaxArea.Code, TaxDetail."Tax Group Code");
        SalesTaxCalculate.PreviewSalesDocumentStatistics(
            SalesHeader, SalesLine, TempPreview, TempTaxLine, TotalSalesLine, TotalSalesLineLCY, AdjustedCost);
        TempTaxLine.FindFirst();
        TempTaxLine.Validate("Tax Amount", TempTaxLine."Tax Amount" + 1.01);
        TempTaxLine.Modified := true;
        TempTaxLine.Modify();
        Commit();

        asserterror SalesTaxCalculate.UpdateSalesDocumentStatistics(SalesHeader, TempTaxLine, false, 0);

        Assert.ExpectedError('The total tax difference must not exceed');
        SalesLine.Get(SalesHeader."Document Type", SalesHeader."No.", SalesLine."Line No.");
        SalesLine.TestField("Amount Including VAT", 0);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure SalesOrderQuantityStatisticsRecalculateThresholdsWithoutSourceWrites()
    var
        TaxArea: Record "Tax Area";
        TaxDetail: Record "Tax Detail";
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        SavedSalesLine: Record "Sales Line";
        TempPreview: Record "Sales Line" temporary;
        TempTaxLine: Record "Sales Tax Amount Line" temporary;
        TotalSalesLine: Record "Sales Line";
        TotalSalesLineLCY: Record "Sales Line";
        SalesTaxCalculate: Codeunit "Sales Tax Calculate";
        AdjustedCost: Decimal;
        OriginalView: Text;
    begin
        // [SCENARIO] Whole-order, invoice and shipment scopes calculate their own thresholds and preserve the source.
        if not TaxArea.IsDocumentTaxModeConfigurable() then
            exit;
        Initialize();
        SetStatisticsEditingSetup();
        CreatePolicySalesTaxSetup(TaxArea, TaxDetail, TaxArea."Sales Tax Calculation Mode"::"CA Document");
        CreateDocumentTaxSalesOrder(SalesHeader, SalesLine, TaxArea.Code, TaxDetail."Tax Group Code");
        SalesLine."Quantity Shipped" := 2;
        SalesLine."Qty. Shipped (Base)" := 2;
        SalesLine.Validate("Qty. to Ship", 3);
        SalesLine.Validate("Qty. to Invoice", 5);
        SalesLine.Modify(true);
        SavedSalesLine := SalesLine;
        SalesLine.SetRange("Line No.", SalesLine."Line No.");
        OriginalView := SalesLine.GetView();

        SalesTaxCalculate.PreviewSalesDocumentStatistics(
            SalesHeader, SalesLine, TempPreview, TempTaxLine, TotalSalesLine, TotalSalesLineLCY, AdjustedCost, 0);
        TotalSalesLine.TestField(Amount, 200);
        TotalSalesLine.TestField("Amount Including VAT", 230);
        SalesTaxCalculate.PreviewSalesDocumentStatistics(
            SalesHeader, SalesLine, TempPreview, TempTaxLine, TotalSalesLine, TotalSalesLineLCY, AdjustedCost, 1);
        TotalSalesLine.TestField(Amount, 100);
        TotalSalesLine.TestField("Amount Including VAT", 110);
        TempPreview.FindFirst();
        TempPreview.TestField(Quantity, 5);
        TempPreview.TestField("Quantity (Base)", 5);
        SalesTaxCalculate.PreviewSalesDocumentStatistics(
            SalesHeader, SalesLine, TempPreview, TempTaxLine, TotalSalesLine, TotalSalesLineLCY, AdjustedCost, 2);
        TotalSalesLine.TestField(Amount, 60);
        TotalSalesLine.TestField("Amount Including VAT", 66);
        Assert.AreEqual(OriginalView, SalesLine.GetView(), 'Quantity previews must preserve source filters.');
        SalesLine.Get(SavedSalesLine."Document Type", SavedSalesLine."Document No.", SavedSalesLine."Line No.");
        SalesLine.TestField(Quantity, SavedSalesLine.Quantity);
        SalesLine.TestField("Line Amount", SavedSalesLine."Line Amount");
        SalesLine.TestField("Amount Including VAT", SavedSalesLine."Amount Including VAT");
    end;

    [Test]
    [HandlerFunctions('ConfirmCurrencyChange')]
    [Scope('OnPrem')]
    procedure PurchaseOrderQuantityStatisticsKeepUseTaxExpenseInFCY()
    var
        TaxArea: Record "Tax Area";
        TaxDetail: Record "Tax Detail";
        Currency: Record Currency;
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        TempPreview: Record "Purchase Line" temporary;
        TempTaxLine: Record "Sales Tax Amount Line" temporary;
        TotalPurchaseLine: Record "Purchase Line";
        TotalPurchaseLineLCY: Record "Purchase Line";
        SalesTaxCalculate: Codeunit "Sales Tax Calculate";
    begin
        // [SCENARIO] Each purchase scope calculates use tax separately without adding it to the vendor balance.
        if not TaxArea.IsDocumentTaxModeConfigurable() then
            exit;
        Initialize();
        SetStatisticsEditingSetup();
        CreatePolicySalesTaxSetup(TaxArea, TaxDetail, TaxArea."Sales Tax Calculation Mode"::"CA Document");
        CreateStatisticsCurrency(Currency);
        CreateDocumentTaxPurchaseOrder(PurchaseHeader, PurchaseLine, TaxArea.Code, TaxDetail."Tax Group Code");
        PurchaseHeader.Validate("Currency Code", Currency.Code);
        PurchaseHeader."Currency Factor" := 2;
        PurchaseHeader.Modify(true);
        PurchaseLine.Get(PurchaseLine."Document Type", PurchaseLine."Document No.", PurchaseLine."Line No.");
        PurchaseLine.Validate("Tax Group Code", TaxDetail."Tax Group Code");
        PurchaseLine.Validate("Direct Unit Cost", 40);
        PurchaseLine.Validate("Use Tax", true);
        PurchaseLine."Quantity Received" := 2;
        PurchaseLine."Qty. Received (Base)" := 2;
        PurchaseLine.Validate("Qty. to Receive", 3);
        PurchaseLine.Validate("Qty. to Invoice", 5);
        PurchaseLine.Modify(true);

        SalesTaxCalculate.PreviewPurchaseDocumentStatistics(
            PurchaseHeader, PurchaseLine, TempPreview, TempTaxLine, TotalPurchaseLine, TotalPurchaseLineLCY, 0);
        TotalPurchaseLine.TestField("Amount Including VAT", 400);
        TotalPurchaseLine.TestField("Tax To Be Expensed", 60);
        SalesTaxCalculate.PreviewPurchaseDocumentStatistics(
            PurchaseHeader, PurchaseLine, TempPreview, TempTaxLine, TotalPurchaseLine, TotalPurchaseLineLCY, 1);
        TotalPurchaseLine.TestField("Amount Including VAT", 200);
        TotalPurchaseLine.TestField("Tax To Be Expensed", 20);
        TotalPurchaseLineLCY.TestField("Tax To Be Expensed", 10);
        SalesTaxCalculate.PreviewPurchaseDocumentStatistics(
            PurchaseHeader, PurchaseLine, TempPreview, TempTaxLine, TotalPurchaseLine, TotalPurchaseLineLCY, 2);
        TotalPurchaseLine.TestField("Amount Including VAT", 120);
        TotalPurchaseLine.TestField("Tax To Be Expensed", 12);
        PurchaseLine.TestField(Quantity, 10);
    end;

    [ConfirmHandler]
    procedure ConfirmCurrencyChange(Question: Text[1024]; var Reply: Boolean)
    begin
        Assert.IsTrue(StrPos(Question, 'Currency Code') > 0, 'Only the currency-change confirmation is expected.');
        Reply := true;
    end;

    [Test]
    [Scope('OnPrem')]
    procedure SalesPartialInvoicesConsumeJurisdictionDifferenceOnce()
    var
        TaxArea: Record "Tax Area";
        TaxDetail: Record "Tax Detail";
        TaxJurisdiction: Record "Tax Jurisdiction";
        TaxDifference: Record "Sales Tax Amount Difference";
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        SalesInvoiceHeader: Record "Sales Invoice Header";
        VATEntry: Record "VAT Entry";
        TempPreview: Record "Sales Line" temporary;
        TempTaxLine: Record "Sales Tax Amount Line" temporary;
        TotalSalesLine: Record "Sales Line";
        TotalSalesLineLCY: Record "Sales Line";
        SalesTaxCalculate: Codeunit "Sales Tax Calculate";
        AdjustedCost: Decimal;
        OrderNo: Code[20];
        DocumentNo: Code[20];
    begin
        // [SCENARIO] Partial posting agrees with statistics and consumes a manual adjustment before the second invoice.
        if not TaxArea.IsDocumentTaxModeConfigurable() then
            exit;
        Initialize();
        SetStatisticsEditingSetup();
        CreatePolicySalesTaxSetup(TaxArea, TaxDetail, TaxArea."Sales Tax Calculation Mode"::"CA Document");
        CreateDocumentTaxSalesOrder(SalesHeader, SalesLine, TaxArea.Code, TaxDetail."Tax Group Code");
        OrderNo := SalesHeader."No.";
        InsertOrderTaxDifference(TaxDifference, TaxDifference."Document Product Area"::Sales, OrderNo, TaxDetail, 0.02);
        SalesLine.Validate("Qty. to Ship", 5);
        SalesLine.Validate("Qty. to Invoice", 5);
        SalesLine.Modify(true);
        SalesTaxCalculate.PreviewSalesDocumentStatistics(
            SalesHeader, SalesLine, TempPreview, TempTaxLine, TotalSalesLine, TotalSalesLineLCY, AdjustedCost, 1);
        TotalSalesLine.TestField("Amount Including VAT", 110.02);

        DocumentNo := LibrarySales.PostSalesDocument(SalesHeader, true, true);

        SalesInvoiceHeader.Get(DocumentNo);
        SalesInvoiceHeader.CalcFields("Amount Including VAT");
        SalesInvoiceHeader.TestField("Amount Including VAT", 110.02);
        TaxJurisdiction.Get(TaxDetail."Tax Jurisdiction Code");
        VerifyGLEntry(DocumentNo, TaxJurisdiction."Tax Account (Sales)", -10.02);
        VATEntry.SetRange("Document No.", DocumentNo);
        VATEntry.SetRange("Tax Jurisdiction Code", TaxJurisdiction.Code);
        VATEntry.FindFirst();
        VATEntry.TestField(Amount, -10.02);
        TaxDifference.SetRange("Document Product Area", TaxDifference."Document Product Area"::Sales);
        TaxDifference.SetRange("Document No.", OrderNo);
        Assert.IsTrue(TaxDifference.IsEmpty(), 'The first invoice must consume the order adjustment.');
        SalesHeader.Get(SalesHeader."Document Type"::Order, OrderNo);
        DocumentNo := LibrarySales.PostSalesDocument(SalesHeader, true, true);
        VerifyGLEntry(DocumentNo, TaxJurisdiction."Tax Account (Sales)", -10);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure PurchasePartialInvoicesConsumeJurisdictionDifferenceOnce()
    var
        TaxArea: Record "Tax Area";
        TaxDetail: Record "Tax Detail";
        TaxJurisdiction: Record "Tax Jurisdiction";
        TaxDifference: Record "Sales Tax Amount Difference";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        PurchaseInvoiceHeader: Record "Purch. Inv. Header";
        VATEntry: Record "VAT Entry";
        OrderNo: Code[20];
        DocumentNo: Code[20];
    begin
        // [SCENARIO] Purchase tax is posted per selected invoice, not prorated from the entire order.
        if not TaxArea.IsDocumentTaxModeConfigurable() then
            exit;
        Initialize();
        SetStatisticsEditingSetup();
        CreatePolicySalesTaxSetup(TaxArea, TaxDetail, TaxArea."Sales Tax Calculation Mode"::"CA Document");
        CreateDocumentTaxPurchaseOrder(PurchaseHeader, PurchaseLine, TaxArea.Code, TaxDetail."Tax Group Code");
        OrderNo := PurchaseHeader."No.";
        InsertOrderTaxDifference(TaxDifference, TaxDifference."Document Product Area"::Purchase, OrderNo, TaxDetail, 0.02);
        PurchaseLine.Validate("Qty. to Receive", 5);
        PurchaseLine.Validate("Qty. to Invoice", 5);
        PurchaseLine.Modify(true);

        DocumentNo := LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, true);

        PurchaseInvoiceHeader.Get(DocumentNo);
        PurchaseInvoiceHeader.CalcFields("Amount Including VAT");
        PurchaseInvoiceHeader.TestField("Amount Including VAT", 110.02);
        TaxJurisdiction.Get(TaxDetail."Tax Jurisdiction Code");
        VerifyGLEntry(DocumentNo, TaxJurisdiction."Tax Account (Purchases)", 10.02);
        VATEntry.SetRange("Document No.", DocumentNo);
        VATEntry.SetRange("Tax Jurisdiction Code", TaxJurisdiction.Code);
        VATEntry.FindFirst();
        VATEntry.TestField(Amount, 10.02);
        TaxDifference.SetRange("Document Product Area", TaxDifference."Document Product Area"::Purchase);
        TaxDifference.SetRange("Document No.", OrderNo);
        Assert.IsTrue(TaxDifference.IsEmpty(), 'The first purchase invoice must consume the order adjustment.');
        PurchaseHeader.Get(PurchaseHeader."Document Type"::Order, OrderNo);
        PurchaseHeader."Vendor Invoice No." :=
            LibraryUtility.GenerateRandomCode(PurchaseHeader.FieldNo("Vendor Invoice No."), Database::"Purchase Header");
        PurchaseHeader.Modify(true);
        DocumentNo := LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, true);
        VerifyGLEntry(DocumentNo, TaxJurisdiction."Tax Account (Purchases)", 10);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ShipmentRetainsDifferenceForInvoiceOnlyPosting()
    var
        TaxArea: Record "Tax Area";
        TaxDetail: Record "Tax Detail";
        TaxJurisdiction: Record "Tax Jurisdiction";
        TaxDifference: Record "Sales Tax Amount Difference";
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        TempPreview: Record "Sales Line" temporary;
        TempTaxLine: Record "Sales Tax Amount Line" temporary;
        SalesTaxCalculate: Codeunit "Sales Tax Calculate";
        OrderNo: Code[20];
        DocumentNo: Code[20];
    begin
        // [SCENARIO] Shipping does not consume adjustments; invoice-only posting uses shipped, uninvoiced quantities.
        if not TaxArea.IsDocumentTaxModeConfigurable() then
            exit;
        Initialize();
        SetStatisticsEditingSetup();
        CreatePolicySalesTaxSetup(TaxArea, TaxDetail, TaxArea."Sales Tax Calculation Mode"::"CA Document");
        CreateDocumentTaxSalesOrder(SalesHeader, SalesLine, TaxArea.Code, TaxDetail."Tax Group Code");
        OrderNo := SalesHeader."No.";
        InsertOrderTaxDifference(TaxDifference, TaxDifference."Document Product Area"::Sales, OrderNo, TaxDetail, 0.02);
        SalesLine.Validate("Qty. to Ship", 5);
        SalesLine.Modify(true);

        LibrarySales.PostSalesDocument(SalesHeader, true, false);

        TaxDifference.Get(
            TaxDifference."Document Product Area"::Sales, TaxDifference."Document Type"::Order, OrderNo, '',
            TaxDetail."Tax Jurisdiction Code", 0, TaxDetail."Tax Group Code", false, TaxDifference."Tax Type"::"Sales and Use Tax", false);
        TaxDifference.TestField("Tax Difference", 0.02);
        SalesHeader.Get(SalesHeader."Document Type"::Order, OrderNo);
        SalesHeader.Ship := false;
        SalesHeader.Invoice := true;
        SalesTaxCalculate.PreviewSalesDocumentQuantity(
            SalesHeader, SalesLine, 1, true, true, TempPreview, TempTaxLine);
        TempPreview.FindFirst();
        TempPreview.TestField(Quantity, 5);
        TempPreview.TestField("Amount Including VAT", 110.02);
        DocumentNo := LibrarySales.PostSalesDocument(SalesHeader, false, true);
        TaxJurisdiction.Get(TaxDetail."Tax Jurisdiction Code");
        VerifyGLEntry(DocumentNo, TaxJurisdiction."Tax Account (Sales)", -10.02);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure PurchaseDocumentUseTaxPostsLiabilityAndInventoryCost()
    var
        TaxArea: Record "Tax Area";
        TaxDetail: Record "Tax Detail";
        TaxJurisdiction: Record "Tax Jurisdiction";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        PurchaseInvoiceHeader: Record "Purch. Inv. Header";
        VATEntry: Record "VAT Entry";
        ValueEntry: Record "Value Entry";
        DocumentNo: Code[20];
    begin
        // [SCENARIO] Use tax increases inventory cost and the tax liability, but not the amount payable to the vendor.
        if not TaxArea.IsDocumentTaxModeConfigurable() then
            exit;
        Initialize();
        SetStatisticsEditingSetup();
        CreatePolicySalesTaxSetup(TaxArea, TaxDetail, TaxArea."Sales Tax Calculation Mode"::"CA Document");
        TaxJurisdiction.Get(TaxDetail."Tax Jurisdiction Code");
        TaxJurisdiction."Reverse Charge (Purchases)" := LibraryERM.CreateGLAccountNo();
        TaxJurisdiction.Modify();
        CreateDocumentTaxPurchaseOrder(PurchaseHeader, PurchaseLine, TaxArea.Code, TaxDetail."Tax Group Code");
        PurchaseLine.Validate("Use Tax", true);
        PurchaseLine.Validate("Qty. to Receive", 5);
        PurchaseLine.Validate("Qty. to Invoice", 5);
        PurchaseLine.Modify(true);

        DocumentNo := LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, true);

        PurchaseInvoiceHeader.Get(DocumentNo);
        PurchaseInvoiceHeader.CalcFields("Amount Including VAT");
        PurchaseInvoiceHeader.TestField("Amount Including VAT", 100);
        VerifyGLEntry(DocumentNo, TaxJurisdiction."Reverse Charge (Purchases)", -10);
        VATEntry.SetRange("Document No.", DocumentNo);
        VATEntry.SetRange("Tax Jurisdiction Code", TaxJurisdiction.Code);
        VATEntry.FindFirst();
        VATEntry.TestField("Use Tax", true);
        VATEntry.TestField(Amount, 10);
        VATEntry.TestField(Base, 100);
        ValueEntry.SetRange("Document No.", DocumentNo);
        ValueEntry.SetRange("Item No.", PurchaseLine."No.");
        ValueEntry.CalcSums("Cost Amount (Actual)");
        ValueEntry.TestField("Cost Amount (Actual)", 110);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure InvoicingDiscountDoesNotReplaceWholeOrderDiscount()
    var
        TaxArea: Record "Tax Area";
        TaxDetail: Record "Tax Detail";
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        TempPreview: Record "Sales Line" temporary;
        TempTaxLine: Record "Sales Tax Amount Line" temporary;
        TotalSalesLine: Record "Sales Line";
        TotalSalesLineLCY: Record "Sales Line";
        SalesTaxCalculate: Codeunit "Sales Tax Calculate";
        SalesTaxIntegration: Codeunit "Sales Tax Document Integration";
        AdjustedCost: Decimal;
    begin
        // [SCENARIO] An invoice-scope discount changes only the amount to invoice and rejects an orphaned adjustment.
        if not TaxArea.IsDocumentTaxModeConfigurable() then
            exit;
        Initialize();
        SetStatisticsEditingSetup();
        CreatePolicySalesTaxSetup(TaxArea, TaxDetail, TaxArea."Sales Tax Calculation Mode"::"CA Document");
        CreateDocumentTaxSalesOrder(SalesHeader, SalesLine, TaxArea.Code, TaxDetail."Tax Group Code");
        SalesLine.Validate("Qty. to Ship", 5);
        SalesLine.Validate("Qty. to Invoice", 5);
        SalesLine.Modify(true);
        SalesTaxCalculate.PreviewSalesDocumentStatistics(
            SalesHeader, SalesLine, TempPreview, TempTaxLine, TotalSalesLine, TotalSalesLineLCY, AdjustedCost, 1);
        TempTaxLine.FindFirst();
        TempTaxLine.Validate("Tax Amount", TempTaxLine."Tax Amount" + 0.02);
        TempTaxLine.Modified := true;
        TempTaxLine.Modify();

        SalesTaxIntegration.UpdateSalesInvoicingStatistics(SalesHeader, TempTaxLine, true, 10);

        SalesLine.Get(SalesLine."Document Type", SalesLine."Document No.", SalesLine."Line No.");
        SalesLine.TestField("Inv. Discount Amount", 0);
        SalesLine.TestField("Inv. Disc. Amount to Invoice", 10);
        SalesTaxCalculate.PreviewSalesDocumentStatistics(
            SalesHeader, SalesLine, TempPreview, TempTaxLine, TotalSalesLine, TotalSalesLineLCY, AdjustedCost, 1);
        TotalSalesLine.TestField(Amount, 90);
        TotalSalesLine.TestField("Amount Including VAT", 99.02);
        Commit();
        asserterror SalesTaxIntegration.UpdateSalesInvoicingStatistics(SalesHeader, TempTaxLine, true, 100);
        Assert.ExpectedError('before reducing its tax base to zero');
        SalesLine.Get(SalesLine."Document Type", SalesLine."Document No.", SalesLine."Line No.");
        SalesLine.TestField("Inv. Disc. Amount to Invoice", 10);
        SalesTaxCalculate.PreviewSalesDocumentStatistics(
            SalesHeader, SalesLine, TempPreview, TempTaxLine, TotalSalesLine, TotalSalesLineLCY, AdjustedCost, 1);
        TempTaxLine.FindFirst();
        TempTaxLine.Validate("Tax Amount", TempTaxLine."Tax Amount" - TempTaxLine."Tax Difference");
        TempTaxLine.Modified := true;
        TempTaxLine.Modify();

        SalesTaxIntegration.UpdateSalesInvoicingStatistics(SalesHeader, TempTaxLine, true, 100);

        SalesLine.Get(SalesLine."Document Type", SalesLine."Document No.", SalesLine."Line No.");
        SalesLine.TestField("Inv. Discount Amount", 0);
        SalesLine.TestField("Inv. Disc. Amount to Invoice", 100);
        SalesTaxCalculate.PreviewSalesDocumentStatistics(
            SalesHeader, SalesLine, TempPreview, TempTaxLine, TotalSalesLine, TotalSalesLineLCY, AdjustedCost, 1);
        TotalSalesLine.TestField(Amount, 0);
        TotalSalesLine.TestField("Amount Including VAT", 0);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure PurchaseInvoicingDiscountRejectsOrphanedTaxDifference()
    var
        TaxArea: Record "Tax Area";
        TaxDetail: Record "Tax Detail";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        TempPreview: Record "Purchase Line" temporary;
        TempTaxLine: Record "Sales Tax Amount Line" temporary;
        TotalPurchaseLine: Record "Purchase Line";
        TotalPurchaseLineLCY: Record "Purchase Line";
        SalesTaxCalculate: Codeunit "Sales Tax Calculate";
        SalesTaxIntegration: Codeunit "Sales Tax Document Integration";
    begin
        // [SCENARIO] An invoice-scope discount cannot orphan a purchase tax adjustment until the adjustment is cleared.
        if not TaxArea.IsDocumentTaxModeConfigurable() then
            exit;
        Initialize();
        SetStatisticsEditingSetup();
        CreatePolicySalesTaxSetup(TaxArea, TaxDetail, TaxArea."Sales Tax Calculation Mode"::"CA Document");
        CreateDocumentTaxPurchaseOrder(PurchaseHeader, PurchaseLine, TaxArea.Code, TaxDetail."Tax Group Code");
        PurchaseLine.Validate("Qty. to Receive", 5);
        PurchaseLine.Validate("Qty. to Invoice", 5);
        PurchaseLine.Modify(true);
        SalesTaxCalculate.PreviewPurchaseDocumentStatistics(
            PurchaseHeader, PurchaseLine, TempPreview, TempTaxLine, TotalPurchaseLine, TotalPurchaseLineLCY, 1);
        TempTaxLine.FindFirst();
        TempTaxLine.Validate("Tax Amount", TempTaxLine."Tax Amount" + 0.02);
        TempTaxLine.Modified := true;
        TempTaxLine.Modify();
        SalesTaxIntegration.UpdatePurchaseInvoicingStatistics(PurchaseHeader, TempTaxLine, true, 10);
        PurchaseLine.Get(PurchaseLine."Document Type", PurchaseLine."Document No.", PurchaseLine."Line No.");
        PurchaseLine.TestField("Inv. Discount Amount", 0);
        PurchaseLine.TestField("Inv. Disc. Amount to Invoice", 10);
        SalesTaxCalculate.PreviewPurchaseDocumentStatistics(
            PurchaseHeader, PurchaseLine, TempPreview, TempTaxLine, TotalPurchaseLine, TotalPurchaseLineLCY, 1);
        TotalPurchaseLine.TestField(Amount, 90);
        TotalPurchaseLine.TestField("Amount Including VAT", 99.02);
        Commit();

        asserterror SalesTaxIntegration.UpdatePurchaseInvoicingStatistics(PurchaseHeader, TempTaxLine, true, 100);

        Assert.ExpectedError('before reducing its tax base to zero');
        PurchaseLine.Get(PurchaseLine."Document Type", PurchaseLine."Document No.", PurchaseLine."Line No.");
        PurchaseLine.TestField("Inv. Disc. Amount to Invoice", 10);
        SalesTaxCalculate.PreviewPurchaseDocumentStatistics(
            PurchaseHeader, PurchaseLine, TempPreview, TempTaxLine, TotalPurchaseLine, TotalPurchaseLineLCY, 1);
        TempTaxLine.FindFirst();
        TempTaxLine.Validate("Tax Amount", TempTaxLine."Tax Amount" - TempTaxLine."Tax Difference");
        TempTaxLine.Modified := true;
        TempTaxLine.Modify();

        SalesTaxIntegration.UpdatePurchaseInvoicingStatistics(PurchaseHeader, TempTaxLine, true, 100);

        PurchaseLine.Get(PurchaseLine."Document Type", PurchaseLine."Document No.", PurchaseLine."Line No.");
        PurchaseLine.TestField("Inv. Discount Amount", 0);
        PurchaseLine.TestField("Inv. Disc. Amount to Invoice", 100);
        SalesTaxCalculate.PreviewPurchaseDocumentStatistics(
            PurchaseHeader, PurchaseLine, TempPreview, TempTaxLine, TotalPurchaseLine, TotalPurchaseLineLCY, 1);
        TotalPurchaseLine.TestField(Amount, 0);
        TotalPurchaseLine.TestField("Amount Including VAT", 0);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure SalesDocumentPostingKeepsNormalVATInvoiceRounding()
    begin
        VerifyDocumentSalesInvoiceRounding(false);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure SalesDocumentPostingIncludesIsolatedJurisdictionInvoiceRounding()
    begin
        VerifyDocumentSalesInvoiceRounding(true);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure SalesDocumentPostingRejectsQuantityRemovedAfterTaxCalculation()
    begin
        VerifyChangedPostingTaxInput(PostingTaxInputMutation::Quantity);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure SalesDocumentPostingRejectsPriceChangedAfterTaxCalculation()
    begin
        VerifyChangedPostingTaxInput(PostingTaxInputMutation::Price);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure SalesDocumentPostingRejectsTaxTypeChangedAfterTaxCalculation()
    begin
        VerifyChangedPostingTaxInput(PostingTaxInputMutation::TaxType);
    end;

    local procedure VerifyChangedPostingTaxInput(Mutation: Option None,Quantity,Price,TaxType)
    var
        TaxArea: Record "Tax Area";
        TaxDetail: Record "Tax Detail";
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
    begin
        if not TaxArea.IsDocumentTaxModeConfigurable() then
            exit;
        Initialize();
        SetStatisticsEditingSetup();
        CreatePolicySalesTaxSetup(TaxArea, TaxDetail, TaxArea."Sales Tax Calculation Mode"::"CA Document");
        CreateDocumentTaxSalesOrder(SalesHeader, SalesLine, TaxArea.Code, TaxDetail."Tax Group Code");
        SalesLine.Validate("Qty. to Ship", 5);
        SalesLine.Validate("Qty. to Invoice", 5);
        SalesLine.Modify(true);
        PostingTaxInputMutation := Mutation;
        BindSubscription(this);

        asserterror LibrarySales.PostSalesDocument(SalesHeader, true, true);

        Assert.ExpectedError('have changed since sales tax was calculated');
        UnbindSubscription(this);
        PostingTaxInputMutation := PostingTaxInputMutation::None;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Sales-Post", 'OnBeforePostSalesLines', '', false, false)]
    local procedure ChangePostingTaxInput(var TempSalesLineGlobal: Record "Sales Line" temporary)
    begin
        if PostingTaxInputMutation = PostingTaxInputMutation::None then
            exit;
        TempSalesLineGlobal.FindFirst();
        case PostingTaxInputMutation of
            PostingTaxInputMutation::Quantity:
                begin
                    TempSalesLineGlobal."Qty. to Invoice" := 0;
                    TempSalesLineGlobal."Qty. to Invoice (Base)" := 0;
                end;
            PostingTaxInputMutation::Price:
                TempSalesLineGlobal."Unit Price" += 1;
            PostingTaxInputMutation::TaxType:
                TempSalesLineGlobal."VAT Calculation Type" := TempSalesLineGlobal."VAT Calculation Type"::"Normal VAT";
        end;
        TempSalesLineGlobal.Modify();
    end;

    local procedure VerifyDocumentSalesInvoiceRounding(SalesTaxRounding: Boolean)
    var
        TaxArea: Record "Tax Area";
        TaxDetail: Record "Tax Detail";
        TaxJurisdiction: Record "Tax Jurisdiction";
        GLSetup: Record "General Ledger Setup";
        SalesSetup: Record "Sales & Receivables Setup";
        VATPostingSetup: Record "VAT Posting Setup";
        GLAccount: Record "G/L Account";
        CustomerPostingGroup: Record "Customer Posting Group";
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        SalesInvoiceHeader: Record "Sales Invoice Header";
        GLEntry: Record "G/L Entry";
        TempPreview: Record "Sales Line" temporary;
        TempTaxLine: Record "Sales Tax Amount Line" temporary;
        TotalSalesLine: Record "Sales Line";
        TotalSalesLineLCY: Record "Sales Line";
        SalesTaxCalculate: Codeunit "Sales Tax Calculate";
        AdjustedCost: Decimal;
        DocumentNo: Code[20];
    begin
        if not TaxArea.IsDocumentTaxModeConfigurable() then
            exit;
        Initialize();
        SetStatisticsEditingSetup();
        CreatePolicySalesTaxSetup(TaxArea, TaxDetail, TaxArea."Sales Tax Calculation Mode"::"CA Document");
        CreateDocumentTaxSalesOrder(SalesHeader, SalesLine, TaxArea.Code, TaxDetail."Tax Group Code");
        SalesLine.Validate("Unit Price", 20.06);
        SalesLine.Validate("Qty. to Ship", 5);
        SalesLine.Validate("Qty. to Invoice", 5);
        SalesLine.Modify(true);
        GLSetup.Get();
        GLSetup."Inv. Rounding Precision (LCY)" := 1;
        GLSetup."Inv. Rounding Type (LCY)" := GLSetup."Inv. Rounding Type (LCY)"::Nearest;
        GLSetup.Modify();
        SalesSetup.Get();
        SalesSetup."Invoice Rounding" := true;
        SalesSetup.Modify();
        CreateVATPostingSetup(VATPostingSetup, SalesHeader."VAT Bus. Posting Group");
        if not SalesTaxRounding then begin
            VATPostingSetup."VAT Calculation Type" := VATPostingSetup."VAT Calculation Type"::"Normal VAT";
            VATPostingSetup."VAT %" := 25;
            VATPostingSetup."Sales VAT Account" := LibraryERM.CreateGLAccountNo();
            VATPostingSetup.Modify();
        end;
        GLAccount.Get(LibraryERM.CreateGLAccountWithSalesSetup());
        GLAccount."VAT Prod. Posting Group" := VATPostingSetup."VAT Prod. Posting Group";
        GLAccount."Tax Group Code" := TaxDetail."Tax Group Code";
        GLAccount.Modify();
        CustomerPostingGroup.Get(SalesHeader."Customer Posting Group");
        CustomerPostingGroup."Invoice Rounding Account" := GLAccount."No.";
        CustomerPostingGroup.Modify();
        SalesTaxCalculate.PreviewSalesDocumentStatistics(
            SalesHeader, SalesLine, TempPreview, TempTaxLine, TotalSalesLine, TotalSalesLineLCY, AdjustedCost, 1);
        TotalSalesLine.TestField("Amount Including VAT", 110);

        DocumentNo := LibrarySales.PostSalesDocument(SalesHeader, true, true);

        SalesInvoiceHeader.Get(DocumentNo);
        SalesInvoiceHeader.CalcFields("Amount Including VAT");
        SalesInvoiceHeader.TestField("Amount Including VAT", 110);
        TaxJurisdiction.Get(TaxDetail."Tax Jurisdiction Code");
        GLEntry.SetRange("Document No.", DocumentNo);
        GLEntry.SetRange("G/L Account No.", TaxJurisdiction."Tax Account (Sales)");
        GLEntry.CalcSums(Amount);
        if SalesTaxRounding then
            GLEntry.TestField(Amount, -10.03)
        else
            GLEntry.TestField(Amount, -10.06);
    end;

    local procedure CreateTaxDeferralTemplate(var DeferralTemplate: Record "Deferral Template"; DeferralPercentage: Decimal)
    begin
        LibraryERM.CreateDeferralTemplate(
            DeferralTemplate, DeferralTemplate."Calc. Method"::"Equal per Period",
            DeferralTemplate."Start Date"::"Beginning of Next Period", 2);
        DeferralTemplate."Deferral %" := DeferralPercentage;
        DeferralTemplate.Modify();
    end;

    local procedure VerifyTaxDeferral(DocumentArea: Enum "Deferral Document Type"; DocumentType: Integer; DocumentNo: Code[20]; LineNo: Integer; ExpectedAmount: Decimal)
    var
        DeferralHeader: Record "Deferral Header";
    begin
        DeferralHeader.Get(DocumentArea, '', '', DocumentType, DocumentNo, LineNo);
        DeferralHeader.TestField("Amount to Defer", ExpectedAmount);
        DeferralHeader.CalcFields("Schedule Line Total");
        DeferralHeader.TestField("Schedule Line Total", ExpectedAmount);
    end;

    local procedure VerifyPostedPurchaseTaxDeferral(DocumentNo: Code[20]; DeferralAccount: Code[20]; PostingDate: Date; ExpectedAmount: Decimal; ExpectedAmountLCY: Decimal)
    var
        PostedDeferralHeader: Record "Posted Deferral Header";
        PostedDeferralLine: Record "Posted Deferral Line";
        GLEntry: Record "G/L Entry";
    begin
        PostedDeferralHeader.SetRange("Deferral Doc. Type", PostedDeferralHeader."Deferral Doc. Type"::Purchase);
        PostedDeferralHeader.SetRange("Document No.", DocumentNo);
        PostedDeferralHeader.FindFirst();
        PostedDeferralHeader.TestField("Amount to Defer", ExpectedAmount);
        PostedDeferralHeader.TestField("Amount to Defer (LCY)", ExpectedAmountLCY);
        PostedDeferralLine.SetRange("Deferral Doc. Type", PostedDeferralLine."Deferral Doc. Type"::Purchase);
        PostedDeferralLine.SetRange("Document No.", DocumentNo);
        PostedDeferralLine.CalcSums(Amount, "Amount (LCY)");
        PostedDeferralLine.TestField(Amount, ExpectedAmount);
        PostedDeferralLine.TestField("Amount (LCY)", ExpectedAmountLCY);
        GLEntry.SetRange("Document No.", DocumentNo);
        GLEntry.SetRange("G/L Account No.", DeferralAccount);
        GLEntry.SetRange("Posting Date", PostingDate);
        GLEntry.CalcSums(Amount);
        GLEntry.TestField(Amount, ExpectedAmountLCY);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure RecordedPrepaymentTaxDoesNotMergeWithNegativeGoods()
    var
        TempAllocation: Record "Sales Tax Prepayment Buffer" temporary;
        TempTaxLine: Record "Sales Tax Amount Line" temporary;
        PrepaymentTax: Codeunit "Sales Tax Prepayment Mgt.";
    begin
        Initialize();
        TempTaxLine."Tax Area Code" := 'AREA';
        TempTaxLine."Tax Area Code for Key" := '@PREPAY2';
        TempTaxLine."Tax Jurisdiction Code" := 'JUR';
        TempTaxLine."Tax Group Code" := 'GROUP';
        TempTaxLine."Tax %" := 15;
        TempTaxLine."Tax Base Amount" := -20;
        TempTaxLine."Tax Amount" := -3;
        TempTaxLine.Insert();
        TempAllocation."Document Area" := "Sales Tax Document Area"::Sales;
        TempAllocation."Order No." := 'ORDER';
        TempAllocation."Order Line No." := 10000;
        TempAllocation."Tax Area Code" := TempTaxLine."Tax Area Code";
        TempAllocation."Tax Area Code for Key" := TempTaxLine."Tax Area Code for Key";
        TempAllocation."Tax Jurisdiction Code" := TempTaxLine."Tax Jurisdiction Code";
        TempAllocation."Tax Group Code" := TempTaxLine."Tax Group Code";
        TempAllocation."Tax %" := TempTaxLine."Tax %";
        TempAllocation."Tax Base Amount" := 50;
        TempAllocation."Tax Base Amount FCY" := 100;
        TempAllocation."Tax Amount" := 7.5;
        TempAllocation."Tax Amount FCY" := 15;
        TempAllocation.Insert();
        TempAllocation."Order Line No." := 20000;
        TempAllocation.Insert();

        PrepaymentTax.CopyTaxLines(TempAllocation, TempTaxLine, -1);

        Assert.AreEqual(3, TempTaxLine.Count(), 'Recorded deductions must remain separate from goods and from each other.');
        TempTaxLine.Get('@PREPAY2', 'JUR', 15, 'GROUP', false, TempTaxLine."Tax Type"::"Sales and Use Tax", false, false);
        TempTaxLine.TestField("Tax Allocation Entry No.", 0);
        TempTaxLine.TestField("Tax Amount", -3);
        TempTaxLine.TestField("Tax Base Amount", -20);
        TempTaxLine.TestField("Tax Amounts Specified", false);
        TempTaxLine.SetFilter("Tax Allocation Entry No.", '<>%1', 0);
        TempTaxLine.SetRange("Recorded Tax Area Key", '@PREPAY2');
        Assert.AreEqual(2, TempTaxLine.Count(), 'Both deductions must retain their original tax area key.');
        TempTaxLine.CalcSums("Tax Amount", "Tax Amount FCY", "Tax Base Amount", "Tax Base Amount FCY");
        TempTaxLine.TestField("Tax Amount", -15);
        TempTaxLine.TestField("Tax Amount FCY", -30);
        TempTaxLine.TestField("Tax Base Amount", -100);
        TempTaxLine.TestField("Tax Base Amount FCY", -200);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure RecordedTaxSnapshotPreservesSeparatePostingAccounts()
    var
        TaxLine: Record "Sales Tax Amount Line";
        TempTaxLine: Record "Sales Tax Amount Line" temporary;
        TempSnapshot: Record "Sales Tax Document Snapshot" temporary;
        Old1Count: Integer;
        Old2Count: Integer;
    begin
        Initialize();
        TaxLine."Tax Area Code" := 'AREA';
        TaxLine."Tax Jurisdiction Code" := 'JUR';
        TaxLine."Tax Group Code" := 'GROUP';
        TaxLine."Tax %" := 15;
        TaxLine."Tax Base Amount" := -50;
        TaxLine."Tax Amount" := -7.5;
        TaxLine."Tax Amount FCY" := -15;
        TaxLine."Tax Amounts Specified" := true;
        TaxLine."Posting Account No." := 'OLD1';
        TempTaxLine.InsertRecordedTaxLine(TaxLine);
        TempSnapshot.TransferFields(TempTaxLine, false);
        TempSnapshot.Insert();
        TaxLine."Posting Account No." := 'OLD2';
        TempTaxLine.InsertRecordedTaxLine(TaxLine);
        TaxLine.Init();
        TaxLine.TransferFields(TempSnapshot);

        TempTaxLine.InsertRecordedTaxLine(TaxLine);

        Assert.AreEqual(3, TempTaxLine.Count(), 'Reloading recorded tax must allocate a new temporary key.');
        TempTaxLine.Reset();
        if TempTaxLine.FindSet() then
            repeat
                case TempTaxLine."Posting Account No." of
                    'OLD1':
                        Old1Count += 1;
                    'OLD2':
                        Old2Count += 1;
                end;
                TempTaxLine.TestField("Recorded Tax Area Key", '');
                TempTaxLine.TestField("Tax Area Code", 'AREA');
                TempTaxLine.TestField("Tax Amount", -7.5);
                TempTaxLine.TestField("Tax Amount FCY", -15);
                TempTaxLine.TestField("Tax Amounts Specified", true);
            until TempTaxLine.Next() = 0;
        Assert.AreEqual(2, Old1Count, 'Snapshot tax must retain its historical posting account.');
        Assert.AreEqual(1, Old2Count, 'A different historical posting account must remain separate.');
        asserterror TaxLine.InsertRecordedTaxLine(TaxLine);
        Assert.ExpectedError('Recorded tax lines can only be inserted into a temporary tax buffer.');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure PrepaymentStatisticsUseWholeOrderWithoutSavingAllocations()
    var
        TaxArea: Record "Tax Area";
        TaxDetail: Record "Tax Detail";
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        SecondSalesLine: Record "Sales Line";
        StoredSalesLine: Record "Sales Line";
        TempVATAmountLine: Record "VAT Amount Line" temporary;
        Allocation: Record "Sales Tax Prepayment Buffer";
        PrepaymentPost: Codeunit "Sales-Post Prepayments";
    begin
        if not TaxArea.IsDocumentTaxModeConfigurable() then
            exit;
        Initialize();
        SetStatisticsEditingSetup();
        CreatePolicySalesTaxSetup(TaxArea, TaxDetail, TaxArea."Sales Tax Calculation Mode"::"CA Document");
        CreateDocumentTaxSalesOrder(SalesHeader, SalesLine, TaxArea.Code, TaxDetail."Tax Group Code");
        LibrarySales.CreateSalesLine(SecondSalesLine, SalesHeader, SalesLine.Type, SalesLine."No.", 10);
        SecondSalesLine.Validate("Tax Group Code", TaxDetail."Tax Group Code");
        SecondSalesLine.Validate("Unit Price", 20);
        SecondSalesLine.Modify(true);
        SalesLine.Get(SalesLine."Document Type", SalesLine."Document No.", SalesLine."Line No.");
        PrepareSalesTaxPrepayment(SalesHeader, SalesLine);
        StoredSalesLine := SalesLine;

        PrepaymentPost.CalcVATAmountLines(SalesHeader, SalesLine, TempVATAmountLine, 2);

        TempVATAmountLine.CalcSums("VAT Base", "VAT Amount");
        TempVATAmountLine.TestField("VAT Base", 100);
        TempVATAmountLine.TestField("VAT Amount", 17.5);
        SalesLine.Get(StoredSalesLine."Document Type", StoredSalesLine."Document No.", StoredSalesLine."Line No.");
        SalesLine.TestField("Prepmt. Amt. Incl. VAT", StoredSalesLine."Prepmt. Amt. Incl. VAT");
        SalesLine.TestField("Amount Including VAT", StoredSalesLine."Amount Including VAT");
        Allocation.SetRange("Document Area", "Sales Tax Document Area"::Sales);
        Allocation.SetRange("Order No.", SalesHeader."No.");
        Assert.IsTrue(Allocation.IsEmpty(), 'Statistics must not save a posted prepayment allocation.');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure SalesPrepaymentAllocatesOrderTaxAndDefersExcise()
    var
        TaxArea: Record "Tax Area";
        TaxDetail: Record "Tax Detail";
        ExciseTaxDetail: Record "Tax Detail";
        TaxJurisdiction: Record "Tax Jurisdiction";
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        InvoiceHeader: Record "Sales Invoice Header";
        CreditHeader: Record "Sales Cr.Memo Header";
        TaxDifference: Record "Sales Tax Amount Difference";
        DocumentNo: Code[20];
    begin
        if not TaxArea.IsDocumentTaxModeConfigurable() then
            exit;
        Initialize();
        SetStatisticsEditingSetup();
        CreatePolicySalesTaxSetup(TaxArea, TaxDetail, TaxArea."Sales Tax Calculation Mode"::"CA Document");
        CreateTaxDetail(ExciseTaxDetail, TaxDetail."Tax Jurisdiction Code", TaxDetail."Tax Group Code", 1, WorkDate(), false);
        ExciseTaxDetail."Tax Below Maximum" := 1;
        ExciseTaxDetail.Modify();
        TaxJurisdiction.Get(TaxDetail."Tax Jurisdiction Code");
        CreateDocumentTaxSalesOrder(SalesHeader, SalesLine, TaxArea.Code, TaxDetail."Tax Group Code");
        PrepareSalesTaxPrepayment(SalesHeader, SalesLine);
        InsertOrderTaxDifference(TaxDifference, "Sales Tax Document Area"::Sales, SalesHeader."No.", TaxDetail, 0.02);

        DocumentNo := LibrarySales.PostSalesPrepaymentInvoice(SalesHeader);
        InvoiceHeader.Get(DocumentNo);
        InvoiceHeader.CalcFields("Amount Including VAT");
        InvoiceHeader.TestField("Amount Including VAT", 115.01);
        VerifyPrepaymentTaxGL(DocumentNo, TaxJurisdiction."Tax Account (Sales)", -15.01);
        Assert.IsFalse(TaxDifference.IsEmpty(), 'A prepayment must not consume the order tax difference.');
        DocumentNo := LibrarySales.PostSalesPrepaymentCreditMemo(SalesHeader);
        CreditHeader.Get(DocumentNo);
        CreditHeader.CalcFields("Amount Including VAT");
        CreditHeader.TestField("Amount Including VAT", 115.01);
        VerifyPrepaymentTaxGL(DocumentNo, TaxJurisdiction."Tax Account (Sales)", 15.01);

        LibrarySales.PostSalesPrepaymentInvoice(SalesHeader);
        DocumentNo := LibrarySales.PostSalesDocument(SalesHeader, true, true);
        InvoiceHeader.Get(DocumentNo);
        InvoiceHeader.CalcFields("Amount Including VAT");
        InvoiceHeader.TestField("Amount Including VAT", 125.01);
        VerifyPrepaymentTaxGL(DocumentNo, TaxJurisdiction."Tax Account (Sales)", -25.01);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure SalesPrepaymentRoundingUsesIsolatedTaxAndDefersExcise()
    var
        TaxArea: Record "Tax Area";
        TaxDetail: Record "Tax Detail";
        ExciseTaxDetail: Record "Tax Detail";
        TaxJurisdiction: Record "Tax Jurisdiction";
        GLSetup: Record "General Ledger Setup";
        SalesSetup: Record "Sales & Receivables Setup";
        GLAccount: Record "G/L Account";
        CustomerPostingGroup: Record "Customer Posting Group";
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        InvoiceHeader: Record "Sales Invoice Header";
        CreditHeader: Record "Sales Cr.Memo Header";
        DocumentNo: Code[20];
    begin
        if not TaxArea.IsDocumentTaxModeConfigurable() then
            exit;
        Initialize();
        SetStatisticsEditingSetup();
        CreatePolicySalesTaxSetup(TaxArea, TaxDetail, TaxArea."Sales Tax Calculation Mode"::"CA Document");
        CreateTaxDetail(ExciseTaxDetail, TaxDetail."Tax Jurisdiction Code", TaxDetail."Tax Group Code", 1, WorkDate(), false);
        ExciseTaxDetail."Tax Below Maximum" := 1;
        ExciseTaxDetail.Modify();
        TaxJurisdiction.Get(TaxDetail."Tax Jurisdiction Code");
        CreateDocumentTaxSalesOrder(SalesHeader, SalesLine, TaxArea.Code, TaxDetail."Tax Group Code");
        SalesLine.Validate("Unit Price", 20.1);
        SalesLine.Modify(true);
        PrepareSalesTaxPrepayment(SalesHeader, SalesLine);
        GLSetup.Get();
        GLSetup."Inv. Rounding Precision (LCY)" := 1;
        GLSetup."Inv. Rounding Type (LCY)" := GLSetup."Inv. Rounding Type (LCY)"::Nearest;
        GLSetup.Modify();
        SalesSetup.Get();
        SalesSetup."Invoice Rounding" := true;
        SalesSetup.Modify();
        GLAccount.Get(LibraryERM.CreateGLAccountWithSalesSetup());
        GLAccount."VAT Prod. Posting Group" := SalesLine."VAT Prod. Posting Group";
        GLAccount."Tax Group Code" := TaxDetail."Tax Group Code";
        GLAccount.Modify();
        CustomerPostingGroup.Get(SalesHeader."Customer Posting Group");
        CustomerPostingGroup."Invoice Rounding Account" := GLAccount."No.";
        CustomerPostingGroup.Modify();

        DocumentNo := LibrarySales.PostSalesPrepaymentInvoice(SalesHeader);
        InvoiceHeader.Get(DocumentNo);
        InvoiceHeader.CalcFields("Amount Including VAT");
        InvoiceHeader.TestField("Amount Including VAT", 116);
        VerifyPrepaymentTaxGL(DocumentNo, TaxJurisdiction."Tax Account (Sales)", -15.14);
        VerifyPrepaymentTaxGL(DocumentNo, GLAccount."No.", -0.36);

        DocumentNo := LibrarySales.PostSalesPrepaymentCreditMemo(SalesHeader);
        CreditHeader.Get(DocumentNo);
        CreditHeader.CalcFields("Amount Including VAT");
        CreditHeader.TestField("Amount Including VAT", 116);
        VerifyPrepaymentTaxGL(DocumentNo, TaxJurisdiction."Tax Account (Sales)", 15.14);
        VerifyPrepaymentTaxGL(DocumentNo, GLAccount."No.", 0.36);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure SalesPrepaymentFCYPartialInvoicesDeductRecordedTax()
    var
        TaxArea: Record "Tax Area";
        TaxDetail: Record "Tax Detail";
        Currency: Record Currency;
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        InvoiceHeader: Record "Sales Invoice Header";
        CustomerEntry: Record "Cust. Ledger Entry";
        VATPostingSetup: Record "VAT Posting Setup";
        DocumentNo: Code[20];
        Index: Integer;
    begin
        if not TaxArea.IsDocumentTaxModeConfigurable() then
            exit;
        Initialize();
        SetStatisticsEditingSetup();
        CreatePolicySalesTaxSetup(TaxArea, TaxDetail, TaxArea."Sales Tax Calculation Mode"::"CA Document");
        CreateStatisticsCurrency(Currency);
        LibrarySales.CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::Order, CreateCustomer(true, false));
        SalesHeader.Validate("Tax Area Code", TaxArea.Code);
        SalesHeader.Validate("Currency Code", Currency.Code);
        SalesHeader.Validate("Currency Factor", 2);
        SalesHeader.Modify(true);
        CreateVATPostingSetup(VATPostingSetup, SalesHeader."VAT Bus. Posting Group");
        LibrarySales.CreateSalesLine(
            SalesLine, SalesHeader, SalesLine.Type::Item, CreateItem(VATPostingSetup."VAT Prod. Posting Group"), 10);
        SalesLine.Validate("Tax Group Code", TaxDetail."Tax Group Code");
        SalesLine.Validate("Unit Price", 20);
        SalesLine.Modify(true);
        PrepareSalesTaxPrepayment(SalesHeader, SalesLine);
        DocumentNo := LibrarySales.PostSalesPrepaymentInvoice(SalesHeader);
        InvoiceHeader.Get(DocumentNo);
        InvoiceHeader.CalcFields("Amount Including VAT");
        InvoiceHeader.TestField("Amount Including VAT", 110);

        for Index := 1 to 2 do begin
            SalesLine.Get(SalesLine."Document Type", SalesLine."Document No.", SalesLine."Line No.");
            SalesLine.Validate("Qty. to Ship", 5);
            SalesLine.Validate("Qty. to Invoice", 5);
            SalesLine.Modify(true);
            DocumentNo := LibrarySales.PostSalesDocument(SalesHeader, true, true);
            InvoiceHeader.Get(DocumentNo);
            InvoiceHeader.CalcFields("Amount Including VAT");
            InvoiceHeader.TestField("Amount Including VAT", 55);
            CustomerEntry.SetRange("Document Type", CustomerEntry."Document Type"::Invoice);
            CustomerEntry.SetRange("Document No.", DocumentNo);
            CustomerEntry.FindFirst();
            CustomerEntry.CalcFields("Amount (LCY)");
            CustomerEntry.TestField("Amount (LCY)", 27.5);
        end;
    end;

    [Test]
    [Scope('OnPrem')]
    procedure PrepaymentExpenseDoesNotCrossCompressedProjectBuffers()
    var
        TempAllocation: Record "Sales Tax Prepayment Buffer" temporary;
        PrepmtBuffer: Record "Prepayment Inv. Line Buffer";
        PrepaymentMgt: Codeunit "Sales Tax Prepayment Mgt.";
    begin
        Initialize();
        TempAllocation."Document Area" := "Sales Tax Document Area"::Purchase;
        TempAllocation."Order Line No." := 10000;
        TempAllocation."Job No." := 'PROJECT1';
        TempAllocation."Expense/Capitalize" := true;
        TempAllocation."Tax Amount" := 15;
        TempAllocation."Tax Amount FCY" := 30;
        TempAllocation.Insert();
        TempAllocation."Order Line No." := 20000;
        TempAllocation."Job No." := 'PROJECT2';
        TempAllocation."Tax Amount" := 20;
        TempAllocation."Tax Amount FCY" := 40;
        TempAllocation.Insert();

        PrepmtBuffer."Job No." := 'PROJECT1';
        Assert.AreEqual(15, PrepaymentMgt.GetBufferExpense(TempAllocation, PrepmtBuffer, false), 'Expense tax must belong only to the project of the compressed posting buffer.');
        PrepmtBuffer."Job No." := 'PROJECT2';
        Assert.AreEqual(40, PrepaymentMgt.GetBufferExpense(TempAllocation, PrepmtBuffer, true), 'Foreign-currency expense tax must not be added again for another project.');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure PurchasePrepaymentUseTaxReversesExpenseAndNotVendorTax()
    begin
        VerifyPurchaseTaxPrepayment(true);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure PurchasePrepaymentExpenseTaxIsDeductedOnce()
    begin
        VerifyPurchaseTaxPrepayment(false);
    end;

    local procedure VerifyPurchaseTaxPrepayment(UseTax: Boolean)
    var
        TaxArea: Record "Tax Area";
        TaxDetail: Record "Tax Detail";
        TaxJurisdiction: Record "Tax Jurisdiction";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        InvoiceHeader: Record "Purch. Inv. Header";
        CreditHeader: Record "Purch. Cr. Memo Hdr.";
        DocumentNo: Code[20];
        PrepmtAccount: Code[20];
        ExpectedPayable: Decimal;
    begin
        if not TaxArea.IsDocumentTaxModeConfigurable() then
            exit;
        Initialize();
        SetStatisticsEditingSetup();
        CreatePolicySalesTaxSetup(TaxArea, TaxDetail, TaxArea."Sales Tax Calculation Mode"::"CA Document");
        TaxDetail."Expense/Capitalize" := true;
        TaxDetail.Modify();
        TaxJurisdiction.Get(TaxDetail."Tax Jurisdiction Code");
        TaxJurisdiction."Reverse Charge (Purchases)" := LibraryERM.CreateGLAccountNo();
        TaxJurisdiction.Modify();
        CreateDocumentTaxPurchaseOrder(PurchaseHeader, PurchaseLine, TaxArea.Code, TaxDetail."Tax Group Code");
        PrepmtAccount := CreateTaxPrepaymentAccount(
            PurchaseLine."Gen. Bus. Posting Group", PurchaseLine."Gen. Prod. Posting Group",
            PurchaseLine."VAT Bus. Posting Group", PurchaseLine."VAT Prod. Posting Group", PurchaseLine."Tax Group Code", true);
        PurchaseHeader."Prepayment No. Series" := LibraryUtility.GetGlobalNoSeriesCode();
        PurchaseHeader."Prepmt. Cr. Memo No. Series" := LibraryUtility.GetGlobalNoSeriesCode();
        PurchaseHeader."Vendor Cr. Memo No." := LibraryUtility.GenerateGUID();
        PurchaseHeader.Modify();
        PurchaseLine.Validate("Use Tax", UseTax);
        PurchaseLine.Validate("Prepayment %", 50);
        PurchaseLine.Modify(true);
        ExpectedPayable := 115;
        if UseTax then
            ExpectedPayable := 100;

        DocumentNo := LibraryPurchase.PostPurchasePrepaymentInvoice(PurchaseHeader);
        InvoiceHeader.Get(DocumentNo);
        InvoiceHeader.CalcFields("Amount Including VAT");
        InvoiceHeader.TestField("Amount Including VAT", ExpectedPayable);
        VerifyPrepaymentTaxGL(DocumentNo, PrepmtAccount, 115);
        DocumentNo := LibraryPurchase.PostPurchasePrepaymentCreditMemo(PurchaseHeader);
        CreditHeader.Get(DocumentNo);
        CreditHeader.CalcFields("Amount Including VAT");
        CreditHeader.TestField("Amount Including VAT", ExpectedPayable);
        VerifyPrepaymentTaxGL(DocumentNo, PrepmtAccount, -115);

        PurchaseHeader."Vendor Invoice No." := LibraryUtility.GenerateGUID();
        PurchaseHeader.Modify();
        LibraryPurchase.PostPurchasePrepaymentInvoice(PurchaseHeader);
        PurchaseHeader."Vendor Invoice No." := LibraryUtility.GenerateGUID();
        PurchaseHeader.Modify();
        DocumentNo := LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, true);
        InvoiceHeader.Get(DocumentNo);
        InvoiceHeader.CalcFields("Amount Including VAT");
        InvoiceHeader.TestField("Amount Including VAT", ExpectedPayable);
        VerifyPrepaymentTaxGL(DocumentNo, PrepmtAccount, -115);
        if UseTax then
            VerifyPrepaymentTaxGL(DocumentNo, TaxJurisdiction."Reverse Charge (Purchases)", -15);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure SalesCorrectionReversesRecordedFCYTaxAndPostingAccount()
    var
        TaxArea: Record "Tax Area";
        TaxDetail: Record "Tax Detail";
        TaxJurisdiction: Record "Tax Jurisdiction";
        Currency: Record Currency;
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        CreditHeader: Record "Sales Header";
        InvoiceHeader: Record "Sales Invoice Header";
        PostedCreditHeader: Record "Sales Cr.Memo Header";
        InvoiceVAT: Record "VAT Entry";
        CreditVAT: Record "VAT Entry";
        GLEntry: Record "G/L Entry";
        CopyDocument: Codeunit "Copy Document Mgt.";
        OriginalAccount: Code[20];
        CreditNo: Code[20];
    begin
        if not TaxArea.IsDocumentTaxModeConfigurable() then
            exit;
        Initialize();
        SetStatisticsEditingSetup();
        CreatePolicySalesTaxSetup(TaxArea, TaxDetail, TaxArea."Sales Tax Calculation Mode"::"CA Document");
        CreateDocumentTaxSalesOrder(SalesHeader, SalesLine, TaxArea.Code, TaxDetail."Tax Group Code");
        CreateStatisticsCurrency(Currency);
        SalesHeader."Currency Code" := Currency.Code;
        SalesHeader."Currency Factor" := 2;
        SalesHeader.Modify();
        InvoiceHeader.Get(LibrarySales.PostSalesDocument(SalesHeader, true, true));
        InvoiceHeader.CalcFields("Amount Including VAT");
        InvoiceVAT.SetRange("Document No.", InvoiceHeader."No.");
        InvoiceVAT.CalcSums(Amount, Base, "Source Currency VAT Amount", "Source Currency VAT Base");
        Assert.AreNotEqual(0, InvoiceVAT.Amount, 'The original invoice must contain tax.');
        TaxJurisdiction.Get(TaxDetail."Tax Jurisdiction Code");
        OriginalAccount := TaxJurisdiction."Tax Account (Sales)";
        TaxJurisdiction."Tax Account (Sales)" := LibraryERM.CreateGLAccountNo();
        TaxJurisdiction.Modify();
        TaxDetail."Tax Below Maximum" := 99;
        TaxDetail."Tax Above Maximum" := 99;
        TaxDetail.Modify();
        LibrarySales.CreateSalesHeader(CreditHeader, CreditHeader."Document Type"::"Credit Memo", InvoiceHeader."Sell-to Customer No.");
        CopyDocument.SetPropertiesForCorrectiveCreditMemo(true);
        CopyDocument.CopySalesDocForInvoiceCancelling(InvoiceHeader."No.", CreditHeader);

        CreditNo := LibrarySales.PostSalesDocument(CreditHeader, true, true);

        PostedCreditHeader.Get(CreditNo);
        PostedCreditHeader.CalcFields("Amount Including VAT");
        PostedCreditHeader.TestField("Amount Including VAT", InvoiceHeader."Amount Including VAT");
        CreditVAT.SetRange("Document No.", CreditNo);
        CreditVAT.CalcSums(Amount, Base, "Source Currency VAT Amount", "Source Currency VAT Base");
        CreditVAT.TestField(Amount, -InvoiceVAT.Amount);
        CreditVAT.TestField(Base, -InvoiceVAT.Base);
        CreditVAT.TestField("Source Currency VAT Amount", -InvoiceVAT."Source Currency VAT Amount");
        CreditVAT.TestField("Source Currency VAT Base", -InvoiceVAT."Source Currency VAT Base");
        VerifyPrepaymentTaxGL(CreditNo, OriginalAccount, -InvoiceVAT.Amount);
        GLEntry.SetRange("Document No.", CreditNo);
        GLEntry.SetRange("G/L Account No.", TaxJurisdiction."Tax Account (Sales)");
        Assert.IsTrue(GLEntry.IsEmpty(), 'Correction must not use a newly configured tax account.');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure PurchaseCorrectionPreservesRecordedExpenseTax()
    begin
        VerifyPurchaseCorrectionExpense(false, false);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure PurchaseCorrectionPreservesRecordedUseTax()
    begin
        VerifyPurchaseCorrectionExpense(true, false);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure PurchaseCorrectionPreservesRecordedFCYExpenseTax()
    begin
        VerifyPurchaseCorrectionExpense(false, true);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure PurchaseCorrectionPreservesRecordedFCYUseTax()
    begin
        VerifyPurchaseCorrectionExpense(true, true);
    end;

    local procedure VerifyPurchaseCorrectionExpense(UseTax: Boolean; ForeignCurrency: Boolean)
    var
        TaxArea: Record "Tax Area";
        TaxDetail: Record "Tax Detail";
        TaxJurisdiction: Record "Tax Jurisdiction";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        CreditHeader: Record "Purchase Header";
        CreditLine: Record "Purchase Line";
        InvoiceHeader: Record "Purch. Inv. Header";
        PostedCreditHeader: Record "Purch. Cr. Memo Hdr.";
        Currency: Record Currency;
        CopyDocument: Codeunit "Copy Document Mgt.";
        CreditNo: Code[20];
        ExpectedExpenseFCY: Decimal;
        ExpectedTaxLCY: Decimal;
    begin
        if not TaxArea.IsDocumentTaxModeConfigurable() then
            exit;
        Initialize();
        SetStatisticsEditingSetup();
        CreatePolicySalesTaxSetup(TaxArea, TaxDetail, TaxArea."Sales Tax Calculation Mode"::"CA Document");
        TaxDetail."Expense/Capitalize" := true;
        TaxDetail.Modify();
        TaxJurisdiction.Get(TaxDetail."Tax Jurisdiction Code");
        TaxJurisdiction."Reverse Charge (Purchases)" := LibraryERM.CreateGLAccountNo();
        TaxJurisdiction.Modify();
        CreateDocumentTaxPurchaseOrder(PurchaseHeader, PurchaseLine, TaxArea.Code, TaxDetail."Tax Group Code");
        ExpectedExpenseFCY := 30;
        ExpectedTaxLCY := 30;
        if ForeignCurrency then begin
            CreateStatisticsCurrency(Currency);
            PurchaseHeader."Currency Code" := Currency.Code;
            PurchaseHeader."Currency Factor" := 2;
            PurchaseHeader.Modify();
            ExpectedExpenseFCY := 20;
            ExpectedTaxLCY := 10;
        end;
        PurchaseLine.Validate("Use Tax", UseTax);
        PurchaseLine.Modify(true);
        InvoiceHeader.Get(LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, true));
        InvoiceHeader.CalcFields("Amount Including VAT");
        TaxDetail."Tax Below Maximum" := 99;
        TaxDetail."Tax Above Maximum" := 99;
        TaxDetail."Expense/Capitalize" := false;
        TaxDetail.Modify();
        LibraryPurchase.CreatePurchHeader(CreditHeader, CreditHeader."Document Type"::"Credit Memo", InvoiceHeader."Buy-from Vendor No.");
        CopyDocument.SetPropertiesForCorrectiveCreditMemo(true);
        CopyDocument.CopyPurchaseDocForInvoiceCancelling(InvoiceHeader."No.", CreditHeader);
        CreditHeader."Vendor Cr. Memo No." := LibraryUtility.GenerateGUID();
        CreditHeader.Modify();
        CreditLine.SetRange("Document Type", CreditHeader."Document Type");
        CreditLine.SetRange("Document No.", CreditHeader."No.");
        CreditLine.SetRange(Type, CreditLine.Type::Item);
        CreditLine.FindFirst();
        CreditLine.TestField("Tax To Be Expensed", ExpectedExpenseFCY);

        CreditNo := LibraryPurchase.PostPurchaseDocument(CreditHeader, true, true);

        PostedCreditHeader.Get(CreditNo);
        PostedCreditHeader.CalcFields("Amount Including VAT");
        PostedCreditHeader.TestField("Amount Including VAT", InvoiceHeader."Amount Including VAT");
        if UseTax then
            VerifyPrepaymentTaxGL(CreditNo, TaxJurisdiction."Reverse Charge (Purchases)", ExpectedTaxLCY);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure CorrectiveSalesMemoRejectsChangedNetAmounts()
    var
        TaxArea: Record "Tax Area";
        TaxDetail: Record "Tax Detail";
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        CreditHeader: Record "Sales Header";
        InvoiceHeader: Record "Sales Invoice Header";
        TempPreviewLine: Record "Sales Line" temporary;
        TempTaxLine: Record "Sales Tax Amount Line" temporary;
        CopyDocument: Codeunit "Copy Document Mgt.";
        CorrectionTax: Codeunit "Sales Tax Correction Mgt.";
    begin
        if not TaxArea.IsDocumentTaxModeConfigurable() then
            exit;
        Initialize();
        SetStatisticsEditingSetup();
        CreatePolicySalesTaxSetup(TaxArea, TaxDetail, TaxArea."Sales Tax Calculation Mode"::"CA Document");
        CreateDocumentTaxSalesOrder(SalesHeader, SalesLine, TaxArea.Code, TaxDetail."Tax Group Code");
        InvoiceHeader.Get(LibrarySales.PostSalesDocument(SalesHeader, true, true));
        LibrarySales.CreateSalesHeader(CreditHeader, CreditHeader."Document Type"::"Credit Memo", InvoiceHeader."Sell-to Customer No.");
        CopyDocument.SetPropertiesForCorrectiveCreditMemo(true);
        CopyDocument.CopySalesDocForInvoiceCancelling(InvoiceHeader."No.", CreditHeader);
        SalesLine.SetRange("Document Type", CreditHeader."Document Type");
        SalesLine.SetRange("Document No.", CreditHeader."No.");
        SalesLine.SetRange(Type, SalesLine.Type::Item);
        SalesLine.FindFirst();
        TempPreviewLine := SalesLine;
        TempPreviewLine."Line Amount" += 1;
        TempPreviewLine.Insert();

        asserterror CorrectionTax.CalculateSales(CreditHeader, TempPreviewLine, TempTaxLine);

        Assert.ExpectedError('A corrective credit memo must reverse the original quantities, net amounts, and tax context without changes.');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure CorrectiveSalesMemoRejectsPartialPosting()
    var
        TaxArea: Record "Tax Area";
        TaxDetail: Record "Tax Detail";
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        CreditHeader: Record "Sales Header";
        InvoiceHeader: Record "Sales Invoice Header";
        TempPreviewLine: Record "Sales Line" temporary;
        TempTaxLine: Record "Sales Tax Amount Line" temporary;
        CopyDocument: Codeunit "Copy Document Mgt.";
        CorrectionTax: Codeunit "Sales Tax Correction Mgt.";
    begin
        if not TaxArea.IsDocumentTaxModeConfigurable() then
            exit;
        Initialize();
        SetStatisticsEditingSetup();
        CreatePolicySalesTaxSetup(TaxArea, TaxDetail, TaxArea."Sales Tax Calculation Mode"::"CA Document");
        CreateDocumentTaxSalesOrder(SalesHeader, SalesLine, TaxArea.Code, TaxDetail."Tax Group Code");
        InvoiceHeader.Get(LibrarySales.PostSalesDocument(SalesHeader, true, true));
        LibrarySales.CreateSalesHeader(CreditHeader, CreditHeader."Document Type"::"Credit Memo", InvoiceHeader."Sell-to Customer No.");
        CopyDocument.SetPropertiesForCorrectiveCreditMemo(true);
        CopyDocument.CopySalesDocForInvoiceCancelling(InvoiceHeader."No.", CreditHeader);
        SalesLine.SetRange("Document Type", CreditHeader."Document Type");
        SalesLine.SetRange("Document No.", CreditHeader."No.");
        SalesLine.SetRange(Type, SalesLine.Type::Item);
        SalesLine.FindFirst();
        SalesLine."Qty. to Invoice" := 1;
        SalesLine.Modify();

        asserterror CorrectionTax.PreviewSales(CreditHeader, SalesLine, TempPreviewLine, TempTaxLine, true);

        Assert.ExpectedError('A corrective credit memo must reverse the original quantities, net amounts, and tax context without changes.');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure SalesCorrectionRestoresPartialOrderPrepayments()
    begin
        VerifySalesCorrectionPrepayments(true, false);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure SalesCorrectionRestoresDeletedOrderPrepayments()
    begin
        VerifySalesCorrectionPrepayments(false, false);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure SalesCorrectionRestoresHistoricalPrepaymentExchangeRate()
    begin
        VerifySalesCorrectionPrepayments(false, true);
    end;

    local procedure VerifySalesCorrectionPrepayments(PartialInvoice: Boolean; ForeignCurrency: Boolean)
    var
        TaxArea: Record "Tax Area";
        TaxDetail: Record "Tax Detail";
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        CreditHeader: Record "Sales Header";
        ReplacementHeader: Record "Sales Header";
        InvoiceHeader: Record "Sales Invoice Header";
        ReplacementInvoice: Record "Sales Invoice Header";
        Allocation: Record "Sales Tax Prepayment Buffer";
        Snapshot: Record "Sales Tax Document Snapshot";
        Currency: Record Currency;
        GeneralPostingSetup: Record "General Posting Setup";
        CopyDocument: Codeunit "Copy Document Mgt.";
        PrepaymentTax: Codeunit "Sales Tax Prepayment Mgt.";
        OrderNo: Code[20];
        OrderLineNo: Integer;
        CreditNo: Code[20];
        PrepmtAccount: Code[20];
    begin
        if not TaxArea.IsDocumentTaxModeConfigurable() then
            exit;
        Initialize();
        SetStatisticsEditingSetup();
        CreatePolicySalesTaxSetup(TaxArea, TaxDetail, TaxArea."Sales Tax Calculation Mode"::"CA Document");
        CreateDocumentTaxSalesOrder(SalesHeader, SalesLine, TaxArea.Code, TaxDetail."Tax Group Code");
        if ForeignCurrency then begin
            CreateStatisticsCurrency(Currency);
            SalesHeader."Currency Code" := Currency.Code;
            SalesHeader."Currency Factor" := 1;
            SalesHeader.Modify();
        end;
        PrepareSalesTaxPrepayment(SalesHeader, SalesLine);
        GeneralPostingSetup.Get(SalesLine."Gen. Bus. Posting Group", SalesLine."Gen. Prod. Posting Group");
        PrepmtAccount := GeneralPostingSetup.GetSalesPrepmtAccount();
        LibrarySales.PostSalesPrepaymentInvoice(SalesHeader);
        if ForeignCurrency then begin
            SalesHeader."Currency Factor" := 2;
            SalesHeader.Modify();
        end;
        OrderNo := SalesHeader."No.";
        OrderLineNo := SalesLine."Line No.";
        if PartialInvoice then begin
            SalesLine.Get(SalesLine."Document Type", OrderNo, OrderLineNo);
            SalesLine.Validate("Qty. to Ship", 5);
            SalesLine.Validate("Qty. to Invoice", 5);
            SalesLine.Modify(true);
        end;
        InvoiceHeader.Get(LibrarySales.PostSalesDocument(SalesHeader, true, true));
        LibrarySales.CreateSalesHeader(CreditHeader, CreditHeader."Document Type"::"Credit Memo", InvoiceHeader."Sell-to Customer No.");
        CopyDocument.SetPropertiesForCorrectiveCreditMemo(true);
        CopyDocument.CopySalesDocForInvoiceCancelling(InvoiceHeader."No.", CreditHeader);
        VerifySalesPrepaymentTempLineRefresh(CreditHeader);
        CreditNo := LibrarySales.PostSalesDocument(CreditHeader, true, true);
        if not PartialInvoice then begin
            VerifyPrepaymentTaxGL(InvoiceHeader."No.", PrepmtAccount, 100);
            VerifyPrepaymentTaxGL(CreditNo, PrepmtAccount, -100);
        end;
        Snapshot.Get(true, "Sales Tax Document Area"::Sales, 2, InvoiceHeader."No.", Snapshot."Entry Type"::Document, 0);
        Snapshot.TestField("Reversed By Doc. No.", CreditNo);
        Assert.AreEqual(15, PrepaymentTax.GetRecordedTax("Sales Tax Document Area"::Sales, OrderNo, OrderLineNo, true, false), 'Cancellation must restore the consumed historical tax.');
        if PartialInvoice then begin
            SalesLine.Get(SalesLine."Document Type"::Order, OrderNo, OrderLineNo);
            SalesLine.TestField("Prepmt Amt Deducted", 0);
            SalesLine.TestField("Prepmt. Amount Inv. (LCY)", 100);
        end else
            Assert.IsFalse(SalesLine.Get(SalesLine."Document Type"::Order, OrderNo, OrderLineNo), 'The fully invoiced order must have been deleted.');
        TaxDetail."Tax Below Maximum" := 30;
        TaxDetail."Tax Above Maximum" := 30;
        TaxDetail.Modify();
        LibrarySales.CreateSalesHeader(ReplacementHeader, ReplacementHeader."Document Type"::Invoice, InvoiceHeader."Sell-to Customer No.");
        CopyDocument.SetPropertiesForInvoiceCorrection(true);
        CopyDocument.CopySalesDocForInvoiceCancelling(InvoiceHeader."No.", ReplacementHeader);
        VerifySalesPrepaymentTempLineRefresh(ReplacementHeader);

        ReplacementInvoice.Get(LibrarySales.PostSalesDocument(ReplacementHeader, true, true));

        ReplacementInvoice.CalcFields("Amount Including VAT");
        if not PartialInvoice then
            VerifyPrepaymentTaxGL(ReplacementInvoice."No.", PrepmtAccount, 100);
        if PartialInvoice then
            ReplacementInvoice.TestField("Amount Including VAT", 72.5)
        else
            ReplacementInvoice.TestField("Amount Including VAT", 145);
        Allocation.SetRange("Document Area", "Sales Tax Document Area"::Sales);
        Allocation.SetRange("Order No.", OrderNo);
        Allocation.SetRange("Order Line No.", OrderLineNo);
        Allocation.CalcSums("Deducted Tax Amount");
        if PartialInvoice then
            Allocation.TestField("Deducted Tax Amount", 7.5)
        else
            Allocation.TestField("Deducted Tax Amount", 15);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure PurchaseCorrectionReusesRecordedPrepaymentUseTax()
    var
        TaxArea: Record "Tax Area";
        TaxDetail: Record "Tax Detail";
        TaxJurisdiction: Record "Tax Jurisdiction";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        CreditHeader: Record "Purchase Header";
        ReplacementHeader: Record "Purchase Header";
        InvoiceHeader: Record "Purch. Inv. Header";
        ReplacementInvoice: Record "Purch. Inv. Header";
        Allocation: Record "Sales Tax Prepayment Buffer";
        CopyDocument: Codeunit "Copy Document Mgt.";
        OrderNo: Code[20];
        CreditNo: Code[20];
        PrepmtAccount: Code[20];
    begin
        if not TaxArea.IsDocumentTaxModeConfigurable() then
            exit;
        Initialize();
        SetStatisticsEditingSetup();
        CreatePolicySalesTaxSetup(TaxArea, TaxDetail, TaxArea."Sales Tax Calculation Mode"::"CA Document");
        TaxDetail."Expense/Capitalize" := true;
        TaxDetail.Modify();
        TaxJurisdiction.Get(TaxDetail."Tax Jurisdiction Code");
        TaxJurisdiction."Reverse Charge (Purchases)" := LibraryERM.CreateGLAccountNo();
        TaxJurisdiction.Modify();
        CreateDocumentTaxPurchaseOrder(PurchaseHeader, PurchaseLine, TaxArea.Code, TaxDetail."Tax Group Code");
        PrepmtAccount := CreateTaxPrepaymentAccount(
            PurchaseLine."Gen. Bus. Posting Group", PurchaseLine."Gen. Prod. Posting Group",
            PurchaseLine."VAT Bus. Posting Group", PurchaseLine."VAT Prod. Posting Group", PurchaseLine."Tax Group Code", true);
        PurchaseHeader."Prepayment No. Series" := LibraryUtility.GetGlobalNoSeriesCode();
        PurchaseHeader.Modify();
        PurchaseLine.Validate("Use Tax", true);
        PurchaseLine.Validate("Prepayment %", 50);
        PurchaseLine.Modify(true);
        OrderNo := PurchaseHeader."No.";
        LibraryPurchase.PostPurchasePrepaymentInvoice(PurchaseHeader);
        PurchaseHeader."Vendor Invoice No." := LibraryUtility.GenerateGUID();
        PurchaseHeader.Modify();
        InvoiceHeader.Get(LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, true));
        LibraryPurchase.CreatePurchHeader(CreditHeader, CreditHeader."Document Type"::"Credit Memo", InvoiceHeader."Buy-from Vendor No.");
        CopyDocument.SetPropertiesForCorrectiveCreditMemo(true);
        CopyDocument.CopyPurchaseDocForInvoiceCancelling(InvoiceHeader."No.", CreditHeader);
        VerifyPurchasePrepaymentTempLineRefresh(CreditHeader);
        CreditHeader."Vendor Cr. Memo No." := LibraryUtility.GenerateGUID();
        CreditHeader.Modify();
        CreditNo := LibraryPurchase.PostPurchaseDocument(CreditHeader, true, true);
        VerifyPrepaymentTaxGL(CreditNo, PrepmtAccount, 115);
        VerifyPrepaymentTaxGL(CreditNo, TaxJurisdiction."Reverse Charge (Purchases)", 15);
        TaxDetail."Tax Below Maximum" := 30;
        TaxDetail."Tax Above Maximum" := 30;
        TaxDetail.Modify();
        LibraryPurchase.CreatePurchHeader(ReplacementHeader, ReplacementHeader."Document Type"::Invoice, InvoiceHeader."Buy-from Vendor No.");
        CopyDocument.SetPropertiesForInvoiceCorrection(true);
        CopyDocument.CopyPurchaseDocForInvoiceCancelling(InvoiceHeader."No.", ReplacementHeader);
        VerifyPurchasePrepaymentTempLineRefresh(ReplacementHeader);
        ReplacementHeader."Vendor Invoice No." := LibraryUtility.GenerateGUID();
        ReplacementHeader.Modify();

        ReplacementInvoice.Get(LibraryPurchase.PostPurchaseDocument(ReplacementHeader, true, true));

        ReplacementInvoice.CalcFields("Amount Including VAT");
        ReplacementInvoice.TestField("Amount Including VAT", 100);
        VerifyPrepaymentTaxGL(ReplacementInvoice."No.", PrepmtAccount, -115);
        VerifyPrepaymentTaxGL(ReplacementInvoice."No.", TaxJurisdiction."Reverse Charge (Purchases)", -45);
        Allocation.SetRange("Document Area", "Sales Tax Document Area"::Purchase);
        Allocation.SetRange("Order No.", OrderNo);
        Allocation.CalcSums("Tax Amount", "Deducted Tax Amount");
        Allocation.TestField("Tax Amount", 15);
        Allocation.TestField("Deducted Tax Amount", 15);
    end;

    local procedure VerifySalesPrepaymentTempLineRefresh(SalesHeader: Record "Sales Header")
    var
        SalesLine: Record "Sales Line";
        TempSalesLine: Record "Sales Line" temporary;
        SalesPost: Codeunit "Sales-Post";
        ExpectedLineCount: Integer;
    begin
        SalesLine.SetRange("Document Type", SalesHeader."Document Type");
        SalesLine.SetRange("Document No.", SalesHeader."No.");
        ExpectedLineCount := SalesLine.Count();
        SalesLine.SetRange("Prepayment Line", true);
        SalesLine.SetRange(Type, SalesLine.Type::"G/L Account");
        SalesLine.FindFirst();
        SalesPost.CopyToTempLines(SalesHeader, TempSalesLine);
        TempSalesLine.Get(SalesLine."Document Type", SalesLine."Document No.", SalesLine."Line No.");
        TempSalesLine.Description := 'Stale prepayment cache';
        TempSalesLine.Modify();

        SalesPost.RefreshTempLines(SalesHeader, TempSalesLine);
        SalesPost.RefreshTempLines(SalesHeader, TempSalesLine);

        Assert.RecordCount(TempSalesLine, ExpectedLineCount);
        TempSalesLine.Get(SalesLine."Document Type", SalesLine."Document No.", SalesLine."Line No.");
        TempSalesLine.TestField(Description, SalesLine.Description);
        TempSalesLine.TestField(Quantity, SalesLine.Quantity);
        TempSalesLine.TestField(Amount, SalesLine.Amount);
    end;

    local procedure VerifyPurchasePrepaymentTempLineRefresh(PurchaseHeader: Record "Purchase Header")
    var
        PurchaseLine: Record "Purchase Line";
        TempPurchaseLine: Record "Purchase Line" temporary;
        PurchasePost: Codeunit "Purch.-Post";
        ExpectedLineCount: Integer;
    begin
        PurchaseLine.SetRange("Document Type", PurchaseHeader."Document Type");
        PurchaseLine.SetRange("Document No.", PurchaseHeader."No.");
        ExpectedLineCount := PurchaseLine.Count();
        PurchaseLine.SetRange("Prepayment Line", true);
        PurchaseLine.SetRange(Type, PurchaseLine.Type::"G/L Account");
        PurchaseLine.FindFirst();
        PurchasePost.CopyToTempLines(PurchaseHeader, TempPurchaseLine);
        TempPurchaseLine.Get(PurchaseLine."Document Type", PurchaseLine."Document No.", PurchaseLine."Line No.");
        TempPurchaseLine.Description := 'Stale prepayment cache';
        TempPurchaseLine.Modify();

        PurchasePost.RefreshTempLines(PurchaseHeader, TempPurchaseLine);
        PurchasePost.RefreshTempLines(PurchaseHeader, TempPurchaseLine);

        Assert.RecordCount(TempPurchaseLine, ExpectedLineCount);
        TempPurchaseLine.Get(PurchaseLine."Document Type", PurchaseLine."Document No.", PurchaseLine."Line No.");
        TempPurchaseLine.TestField(Description, PurchaseLine.Description);
        TempPurchaseLine.TestField(Quantity, PurchaseLine.Quantity);
        TempPurchaseLine.TestField(Amount, PurchaseLine.Amount);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure CorrectivePostingRollbackPreservesHistoryAndAllocations()
    var
        TaxArea: Record "Tax Area";
        TaxDetail: Record "Tax Detail";
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        CreditHeader: Record "Sales Header";
        InvoiceHeader: Record "Sales Invoice Header";
        Snapshot: Record "Sales Tax Document Snapshot";
        CopyDocument: Codeunit "Copy Document Mgt.";
        SalesPost: Codeunit "Sales-Post";
        SalesPostYesNo: Codeunit "Sales-Post (Yes/No)";
        PostingPreview: Codeunit "Gen. Jnl.-Post Preview";
        PrepaymentTax: Codeunit "Sales Tax Prepayment Mgt.";
        OrderNo: Code[20];
        OrderLineNo: Integer;
        CreditNo: Code[20];
    begin
        if not TaxArea.IsDocumentTaxModeConfigurable() then
            exit;
        Initialize();
        SetStatisticsEditingSetup();
        CreatePolicySalesTaxSetup(TaxArea, TaxDetail, TaxArea."Sales Tax Calculation Mode"::"CA Document");
        CreateDocumentTaxSalesOrder(SalesHeader, SalesLine, TaxArea.Code, TaxDetail."Tax Group Code");
        PrepareSalesTaxPrepayment(SalesHeader, SalesLine);
        LibrarySales.PostSalesPrepaymentInvoice(SalesHeader);
        OrderNo := SalesHeader."No.";
        OrderLineNo := SalesLine."Line No.";
        InvoiceHeader.Get(LibrarySales.PostSalesDocument(SalesHeader, true, true));
        LibrarySales.CreateSalesHeader(CreditHeader, CreditHeader."Document Type"::"Credit Memo", InvoiceHeader."Sell-to Customer No.");
        CopyDocument.SetPropertiesForCorrectiveCreditMemo(true);
        CopyDocument.CopySalesDocForInvoiceCancelling(InvoiceHeader."No.", CreditHeader);
        CreditNo := CreditHeader."No.";
        Commit();
        BindSubscription(SalesPostYesNo);
        PostingPreview.SetContext(SalesPostYesNo, CreditHeader);

        Assert.IsFalse(PostingPreview.Run(), 'Preview must roll back its posting transaction.');

        Assert.IsTrue(PostingPreview.IsSuccess(), 'Corrective posting preview must succeed.');
        UnbindSubscription(SalesPostYesNo);
        Snapshot.Get(true, "Sales Tax Document Area"::Sales, 2, InvoiceHeader."No.", Snapshot."Entry Type"::Document, 0);
        Snapshot.TestField("Reversed By Doc. No.", '');
        Assert.AreEqual(0, PrepaymentTax.GetRecordedTax("Sales Tax Document Area"::Sales, OrderNo, OrderLineNo, true, false), 'Preview must not restore an allocation.');
        CreditHeader.Get(CreditHeader."Document Type"::"Credit Memo", CreditNo);
        SalesPost.SetSuppressCommit(true);

        SalesPost.Run(CreditHeader);
        asserterror Error('Roll back the corrective posting.');

        Assert.ExpectedError('Roll back the corrective posting.');
        Snapshot.Get(true, "Sales Tax Document Area"::Sales, 2, InvoiceHeader."No.", Snapshot."Entry Type"::Document, 0);
        Snapshot.TestField("Reversed By Doc. No.", '');
        Assert.AreEqual(0, PrepaymentTax.GetRecordedTax("Sales Tax Document Area"::Sales, OrderNo, OrderLineNo, true, false), 'Rolled-back posting must not restore an allocation.');
        Snapshot.SetRange(Posted, true);
        Snapshot.SetRange("Document Area", "Sales Tax Document Area"::Sales);
        Snapshot.SetRange("Document Type", 3);
        Snapshot.SetRange("Source Invoice No.", InvoiceHeader."No.");
        Assert.IsTrue(Snapshot.IsEmpty(), 'Rolled-back posting must not retain a posted credit-memo snapshot.');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure OrdinaryCopiedCreditMemoContinuesToUseCurrentTax()
    var
        TaxArea: Record "Tax Area";
        TaxDetail: Record "Tax Detail";
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        CreditHeader: Record "Sales Header";
        InvoiceHeader: Record "Sales Invoice Header";
        TempTaxLine: Record "Sales Tax Amount Line" temporary;
        CopyDocument: Codeunit "Copy Document Mgt.";
        SalesTaxCalculate: Codeunit "Sales Tax Calculate";
        CorrectionTax: Codeunit "Sales Tax Correction Mgt.";
    begin
        if not TaxArea.IsDocumentTaxModeConfigurable() then
            exit;
        Initialize();
        SetStatisticsEditingSetup();
        CreatePolicySalesTaxSetup(TaxArea, TaxDetail, TaxArea."Sales Tax Calculation Mode"::"CA Document");
        CreateDocumentTaxSalesOrder(SalesHeader, SalesLine, TaxArea.Code, TaxDetail."Tax Group Code");
        InvoiceHeader.Get(LibrarySales.PostSalesDocument(SalesHeader, true, true));
        TaxDetail."Tax Below Maximum" := 99;
        TaxDetail."Tax Above Maximum" := 99;
        TaxDetail.Modify();
        LibrarySales.CreateSalesHeader(CreditHeader, CreditHeader."Document Type"::"Credit Memo", InvoiceHeader."Sell-to Customer No.");
        CopyDocument.SetPropertiesForCorrectiveCreditMemo(true);
        CopyDocument.CopySalesDoc("Sales Document Type From"::"Posted Invoice", InvoiceHeader."No.", CreditHeader);

        SalesTaxCalculate.CalculateSalesDocumentTax(CreditHeader, SalesLine, TempTaxLine);

        Assert.IsFalse(CorrectionTax.IsCorrection("Sales Tax Document Area"::Sales, 3, CreditHeader."No."), 'An ordinary copy must not acquire corrective linkage.');
        SalesLine.SetRange("Document Type", CreditHeader."Document Type");
        SalesLine.SetRange("Document No.", CreditHeader."No.");
        SalesLine.SetRange(Type, SalesLine.Type::Item);
        SalesLine.FindFirst();
        SalesLine.TestField("Amount Including VAT", 398);
    end;

    local procedure PrepareSalesTaxPrepayment(var SalesHeader: Record "Sales Header"; var SalesLine: Record "Sales Line")
    begin
        CreateTaxPrepaymentAccount(
            SalesLine."Gen. Bus. Posting Group", SalesLine."Gen. Prod. Posting Group",
            SalesLine."VAT Bus. Posting Group", SalesLine."VAT Prod. Posting Group", SalesLine."Tax Group Code", false);
        SalesHeader."Prepayment No. Series" := LibraryUtility.GetGlobalNoSeriesCode();
        SalesHeader."Prepmt. Cr. Memo No. Series" := LibraryUtility.GetGlobalNoSeriesCode();
        SalesHeader."Prepayment Due Date" := SalesHeader."Posting Date";
        SalesHeader.Modify();
        SalesLine.Validate("Prepayment %", 50);
        SalesLine.Modify(true);
    end;

    local procedure CreateTaxPrepaymentAccount(
        GenBusPostingGroup: Code[20]; GenProdPostingGroup: Code[20]; VATBusPostingGroup: Code[20];
        VATProdPostingGroup: Code[20]; TaxGroupCode: Code[20]; Purchase: Boolean): Code[20]
    var
        GLAccount: Record "G/L Account";
        GeneralPostingSetup: Record "General Posting Setup";
    begin
        LibraryERM.CreateGLAccount(GLAccount);
        GLAccount."Gen. Bus. Posting Group" := GenBusPostingGroup;
        GLAccount."Gen. Prod. Posting Group" := GenProdPostingGroup;
        GLAccount."VAT Bus. Posting Group" := VATBusPostingGroup;
        GLAccount."VAT Prod. Posting Group" := VATProdPostingGroup;
        GLAccount."Tax Group Code" := TaxGroupCode;
        GLAccount.Modify();
        GeneralPostingSetup.Get(GenBusPostingGroup, GenProdPostingGroup);
        if Purchase then
            GeneralPostingSetup."Purch. Prepayments Account" := GLAccount."No."
        else
            GeneralPostingSetup."Sales Prepayments Account" := GLAccount."No.";
        GeneralPostingSetup.Modify();
        exit(GLAccount."No.");
    end;

    local procedure VerifyPrepaymentTaxGL(DocumentNo: Code[20]; AccountNo: Code[20]; ExpectedAmount: Decimal)
    var
        GLEntry: Record "G/L Entry";
    begin
        GLEntry.SetRange("Document No.", DocumentNo);
        GLEntry.SetRange("G/L Account No.", AccountNo);
        Assert.IsFalse(GLEntry.IsEmpty(), 'The prepayment tax posting must create the expected G/L entry.');
        GLEntry.CalcSums(Amount);
        Assert.AreEqual(ExpectedAmount, GLEntry.Amount, 'Prepayment and final-invoice tax must not be posted twice.');
    end;

    local procedure CreateDocumentTaxSalesOrder(
        var SalesHeader: Record "Sales Header"; var SalesLine: Record "Sales Line"; TaxAreaCode: Code[20]; TaxGroupCode: Code[20])
    var
        VATPostingSetup: Record "VAT Posting Setup";
    begin
        LibrarySales.CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::Order, CreateCustomer(true, false));
        SalesHeader.Validate("Tax Area Code", TaxAreaCode);
        SalesHeader.Modify(true);
        CreateVATPostingSetup(VATPostingSetup, SalesHeader."VAT Bus. Posting Group");
        LibrarySales.CreateSalesLine(
            SalesLine, SalesHeader, SalesLine.Type::Item, CreateItem(VATPostingSetup."VAT Prod. Posting Group"), 10);
        SalesLine.Validate("Tax Group Code", TaxGroupCode);
        SalesLine.Validate("Unit Price", 20);
        SalesLine.Modify(true);
    end;

    local procedure CreateDocumentTaxPurchaseOrder(
        var PurchaseHeader: Record "Purchase Header"; var PurchaseLine: Record "Purchase Line"; TaxAreaCode: Code[20]; TaxGroupCode: Code[20])
    var
        VATPostingSetup: Record "VAT Posting Setup";
    begin
        LibraryPurchase.CreatePurchHeader(PurchaseHeader, PurchaseHeader."Document Type"::Order, CreateVendor(true, false));
        PurchaseHeader.Validate("Tax Area Code", TaxAreaCode);
        PurchaseHeader."Vendor Invoice No." :=
            LibraryUtility.GenerateRandomCode(PurchaseHeader.FieldNo("Vendor Invoice No."), Database::"Purchase Header");
        PurchaseHeader.Modify(true);
        CreateVATPostingSetup(VATPostingSetup, PurchaseHeader."VAT Bus. Posting Group");
        LibraryPurchase.CreatePurchaseLine(
            PurchaseLine, PurchaseHeader, PurchaseLine.Type::Item, CreateItem(VATPostingSetup."VAT Prod. Posting Group"), 10);
        PurchaseLine.Validate("Tax Group Code", TaxGroupCode);
        PurchaseLine.Validate("Direct Unit Cost", 20);
        PurchaseLine.Modify(true);
    end;

    local procedure InsertOrderTaxDifference(
        var TaxDifference: Record "Sales Tax Amount Difference"; DocumentArea: Enum "Sales Tax Document Area";
        DocumentNo: Code[20]; TaxDetail: Record "Tax Detail"; Difference: Decimal)
    begin
        TaxDifference.Init();
        TaxDifference."Document Product Area" := DocumentArea;
        TaxDifference."Document Type" := TaxDifference."Document Type"::Order;
        TaxDifference."Document No." := DocumentNo;
        TaxDifference."Tax Jurisdiction Code" := TaxDetail."Tax Jurisdiction Code";
        TaxDifference."Tax Group Code" := TaxDetail."Tax Group Code";
        TaxDifference.Positive := DocumentArea = DocumentArea::Sales;
        TaxDifference."Tax Difference" := Difference;
        TaxDifference.Insert();
    end;

    local procedure SetStatisticsEditingSetup()
    var
        GLSetup: Record "General Ledger Setup";
        SalesSetup: Record "Sales & Receivables Setup";
        PurchaseSetup: Record "Purchases & Payables Setup";
    begin
        GLSetup.Get();
        GLSetup."Max. VAT Difference Allowed" := 1;
        GLSetup.Modify();
        SalesSetup.Get();
        SalesSetup."Allow VAT Difference" := true;
        SalesSetup."Invoice Rounding" := false;
        SalesSetup."Calc. Inv. Discount" := false;
        SalesSetup.Modify();
        PurchaseSetup.Get();
        PurchaseSetup."Allow VAT Difference" := true;
        PurchaseSetup."Invoice Rounding" := false;
        PurchaseSetup."Calc. Inv. Discount" := false;
        PurchaseSetup.Modify();
    end;

    local procedure CreateStatisticsCurrency(var Currency: Record Currency)
    begin
        LibraryERM.CreateCurrency(Currency);
        LibraryERM.SetCurrencyGainLossAccounts(Currency);
        Currency."Amount Rounding Precision" := 0.01;
        Currency."Invoice Rounding Precision" := 1;
        Currency."Invoice Rounding Type" := Currency."Invoice Rounding Type"::Nearest;
        Currency.Modify();
        LibraryERM.CreateExchangeRate(Currency.Code, WorkDate(), 2, 2);
    end;

    local procedure CreateStatisticsRoundingAccount(var GLAccount: Record "G/L Account"; var VATPostingSetup: Record "VAT Posting Setup")
    var
        VATBusinessPostingGroup: Record "VAT Business Posting Group";
    begin
        LibraryERM.CreateVATBusinessPostingGroup(VATBusinessPostingGroup);
        CreateVATPostingSetup(VATPostingSetup, VATBusinessPostingGroup.Code);
        VATPostingSetup."VAT Calculation Type" := VATPostingSetup."VAT Calculation Type"::"Normal VAT";
        VATPostingSetup."VAT %" := 25;
        VATPostingSetup.Modify();
        GLAccount.Get(LibraryERM.CreateGLAccountWithSalesSetup());
        GLAccount."VAT Prod. Posting Group" := VATPostingSetup."VAT Prod. Posting Group";
        GLAccount.Modify();
    end;

    local procedure CreateSalesStatisticsDocument(var SalesHeader: Record "Sales Header"; var SalesLine: Record "Sales Line"; TaxAreaCode: Code[20]; TaxGroupCode: Code[20])
    var
        TempSalesLine: Record "Sales Line" temporary;
    begin
        PreparePolicySalesHeader(SalesHeader, TaxAreaCode);
        SalesHeader.Insert();
        CreatePolicySalesLine(TempSalesLine, SalesHeader, TaxGroupCode, 10000);
        TempSalesLine."Allow Invoice Disc." := true;
        SalesLine := TempSalesLine;
        SalesLine.Insert();
        CreatePolicySalesLine(TempSalesLine, SalesHeader, TaxGroupCode, 20000);
        TempSalesLine."Allow Invoice Disc." := true;
        SalesLine := TempSalesLine;
        SalesLine.Insert();
    end;

    local procedure PreparePolicyPurchaseHeader(var PurchaseHeader: Record "Purchase Header"; TaxAreaCode: Code[20])
    begin
        PurchaseHeader."Document Type" := PurchaseHeader."Document Type"::Invoice;
        PurchaseHeader."No." := LibraryUtility.GenerateRandomCode(PurchaseHeader.FieldNo("No."), Database::"Purchase Header");
        PurchaseHeader."Tax Area Code" := TaxAreaCode;
        PurchaseHeader."Tax Liable" := true;
        PurchaseHeader."Posting Date" := WorkDate();
    end;

    local procedure CreatePolicyPurchaseLine(var TempPurchaseLine: Record "Purchase Line" temporary; PurchaseHeader: Record "Purchase Header"; TaxGroupCode: Code[20]; LineNo: Integer)
    begin
        TempPurchaseLine.Init();
        TempPurchaseLine."Document Type" := PurchaseHeader."Document Type";
        TempPurchaseLine."Document No." := PurchaseHeader."No.";
        TempPurchaseLine."Line No." := LineNo;
        TempPurchaseLine.Type := TempPurchaseLine.Type::Item;
        TempPurchaseLine."VAT Calculation Type" := TempPurchaseLine."VAT Calculation Type"::"Sales Tax";
        TempPurchaseLine."Currency Code" := PurchaseHeader."Currency Code";
        TempPurchaseLine."Tax Area Code" := PurchaseHeader."Tax Area Code";
        TempPurchaseLine."Tax Group Code" := TaxGroupCode;
        TempPurchaseLine."Tax Liable" := true;
        TempPurchaseLine."Line Amount" := 110;
        TempPurchaseLine."Inv. Discount Amount" := 10;
        TempPurchaseLine.Amount := 100;
        TempPurchaseLine.Quantity := 2;
        TempPurchaseLine."Quantity (Base)" := 2;
        TempPurchaseLine."Outstanding Quantity" := 1;
        TempPurchaseLine.Insert();
    end;

    local procedure CreatePolicySalesTaxSetup(var TaxArea: Record "Tax Area"; var TaxDetail: Record "Tax Detail"; CalculationMode: Enum "Sales Tax Calculation Mode")
    var
        TaxJurisdiction: Record "Tax Jurisdiction";
    begin
        TaxArea.Get(CreateTaxArea());
        TaxArea.Validate("Sales Tax Calculation Mode", CalculationMode);
        TaxArea.Modify();
        CreateTaxJurisdiction(TaxJurisdiction);
        CreateTaxAreaLine(TaxArea.Code, TaxJurisdiction.Code);
        CreateTaxDetail(TaxDetail, TaxJurisdiction.Code, CreateTaxGroup(), 0, WorkDate(), false);
        TaxDetail."Maximum Amount/Qty." := 100;
        TaxDetail."Tax Below Maximum" := 10;
        TaxDetail."Tax Above Maximum" := 20;
        TaxDetail.Modify();
    end;

    local procedure PreparePolicySalesHeader(var SalesHeader: Record "Sales Header"; TaxAreaCode: Code[20])
    begin
        SalesHeader."Document Type" := SalesHeader."Document Type"::Invoice;
        SalesHeader."No." := LibraryUtility.GenerateRandomCode(SalesHeader.FieldNo("No."), Database::"Sales Header");
        SalesHeader."Tax Area Code" := TaxAreaCode;
        SalesHeader."Tax Liable" := true;
        SalesHeader."Posting Date" := WorkDate();
    end;

    local procedure CreatePolicySalesLine(var TempSalesLine: Record "Sales Line" temporary; SalesHeader: Record "Sales Header"; TaxGroupCode: Code[20]; LineNo: Integer)
    begin
        CreateTemporarySalesTaxLine(TempSalesLine, SalesHeader, TaxGroupCode, LineNo);
        TempSalesLine.Type := TempSalesLine.Type::Item;
        TempSalesLine."VAT Calculation Type" := TempSalesLine."VAT Calculation Type"::"Sales Tax";
        TempSalesLine."Currency Code" := SalesHeader."Currency Code";
        TempSalesLine.Modify();
    end;

    [Test]
    [Scope('OnPrem')]
    procedure TaxAreaDocumentModeDefaultsToLegacy()
    var
        TaxArea: Record "Tax Area";
    begin
        // [SCENARIO] Existing tax areas do not implicitly become US document-tax areas.
        if not TaxArea.IsDocumentTaxModeConfigurable() then
            exit;

        TaxArea.Init();
        Assert.AreEqual(
            TaxArea."Sales Tax Calculation Mode"::Legacy, TaxArea.GetSalesTaxCalculationMode(),
            'The default calculation policy must preserve legacy behavior.');
        asserterror TaxArea.GetDocumentTaxCountry();
        Assert.ExpectedError('Select a US or CA document sales tax calculation mode');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure TaxAreaDocumentModesAreExplicitAndIndependent()
    var
        TempTaxArea: Record "Tax Area" temporary;
    begin
        // [SCENARIO] Each tax area selects its own country without changing an unconfigured area.
        if not TempTaxArea.IsDocumentTaxModeConfigurable() then
            exit;

        TempTaxArea.Code := 'US-AREA';
        TempTaxArea.Validate("Sales Tax Calculation Mode", TempTaxArea."Sales Tax Calculation Mode"::"US Document");
        TempTaxArea.Insert();
        TempTaxArea.Init();
        TempTaxArea.Code := 'CA-AREA';
        TempTaxArea.Insert();
        TempTaxArea.Get('US-AREA');
        Assert.AreEqual(Enum::"Sales Tax Country"::US, TempTaxArea.GetDocumentTaxCountry(), 'The US area must use US document tax.');
        TempTaxArea.Get('CA-AREA');
        Assert.AreEqual(
            TempTaxArea."Sales Tax Calculation Mode"::Legacy, TempTaxArea.GetSalesTaxCalculationMode(),
            'Configuring another area must not change this area.');
        TempTaxArea.Validate("Sales Tax Calculation Mode", TempTaxArea."Sales Tax Calculation Mode"::"CA Document");
        TempTaxArea.Modify();
        TempTaxArea.Get('CA-AREA');
        Assert.AreEqual(Enum::"Sales Tax Country"::CA, TempTaxArea.GetDocumentTaxCountry(), 'The CA area must use CA document tax.');
        TempTaxArea.Get('US-AREA');
        Assert.AreEqual(Enum::"Sales Tax Country"::US, TempTaxArea.GetDocumentTaxCountry(), 'The US area must remain unchanged.');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ExternalTaxEngineDispatchPreservesInstanceLifecycle()
    var
        GenJnlLine: Record "Gen. Journal Line";
        GLEntry: Record "G/L Entry";
        SalesTaxCalculate: Codeunit "Sales Tax Calculate";
        SecondSalesTaxCalculate: Codeunit "Sales Tax Calculate";
        CalculationType: Option Normal,Reverse,Expense;
    begin
        // [SCENARIO] One provider instance handles calculation and finalization until explicitly reinitialized or cleared.
        ResetExternalTaxEngine();
        BindSubscription(this);
        Assert.AreEqual(
            ExternalTransactionID, SalesTaxCalculate.CallExternalTaxEngineForDoc(Database::"Sales Header", 2, 'EXT-SALES'),
            'The provider transaction ID must be returned.');
        Assert.AreEqual(Database::"Sales Header", LastExternalDocumentTable, 'The document table must reach the provider.');
        Assert.AreEqual(LastExternalDocumentType::Invoice, LastExternalDocumentType, 'The document type must reach the provider.');
        Assert.AreEqual('EXT-SALES', LastExternalDocumentNo, 'The document number must reach the provider.');
        Assert.AreEqual(
            12.34, SalesTaxCalculate.CallExternalTaxEngineForJnl(GenJnlLine, CalculationType::Expense),
            'The provider journal tax amount must be returned.');
        GenJnlLine.TestField(Description, 'EXTERNAL TAX');
        Assert.AreEqual(LastExternalCalculationType::Expense, LastExternalCalculationType, 'The calculation type must reach the provider.');
        SalesTaxCalculate.FinalizeExternalTaxCalcForDoc(Database::"Sales Invoice Header", 'EXT-POSTED');
        Assert.AreEqual(Database::"Sales Invoice Header", LastExternalDocumentTable, 'Finalization must retain the document table.');
        Assert.AreEqual('EXT-POSTED', LastExternalDocumentNo, 'Finalization must retain the document number.');
        SalesTaxCalculate.FinalizeExternalTaxCalcForJnl(GLEntry);
        GLEntry.TestField(Description, 'FINALIZED');
        Assert.AreEqual(1, ExternalEngineInitializations, 'Calculation and finalization must share the initialized provider.');
        Assert.AreEqual(1, ExternalDocumentCalls, 'The document must be calculated once.');
        Assert.AreEqual(1, ExternalJournalCalls, 'The journal must be calculated once.');
        Assert.AreEqual(1, ExternalDocumentFinalizations, 'The document must be finalized once.');
        Assert.AreEqual(1, ExternalJournalFinalizations, 'The journal must be finalized once.');

        SecondSalesTaxCalculate.FinalizeExternalTaxCalcForJnl(GLEntry);
        Assert.AreEqual(2, ExternalEngineInitializations, 'A separate calculator must initialize its own provider.');
        SalesTaxCalculate.InitializeExternalTaxEngine();
        Assert.AreEqual(3, ExternalEngineInitializations, 'Explicit initialization must reselect the provider.');
        Clear(SalesTaxCalculate);
        SalesTaxCalculate.FinalizeExternalTaxCalcForDoc(Database::"Sales Header", 'EXT-CLEARED');
        UnbindSubscription(this);
        Assert.AreEqual(4, ExternalEngineInitializations, 'Clearing the calculator must reset lazy initialization.');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ExternalTaxEngineHeaderUpdatesOnlyPersistChangedIDsWhenRequested()
    var
        TempSalesHeader: Record "Sales Header" temporary;
        TempStoredSalesHeader: Record "Sales Header" temporary;
        TempPurchaseHeader: Record "Purchase Header" temporary;
        TempStoredPurchaseHeader: Record "Purchase Header" temporary;
        SalesTaxCalculate: Codeunit "Sales Tax Calculate";
    begin
        // [SCENARIO] Header wrappers update their record variable but only persist changed transaction IDs when requested.
        ResetExternalTaxEngine();
        TempSalesHeader."Document Type" := TempSalesHeader."Document Type"::Invoice;
        TempSalesHeader."No." := 'EXT-SALES';
        TempSalesHeader."STE Transaction ID" := 'ORIGINAL';
        TempSalesHeader.Insert();
        TempStoredSalesHeader.Copy(TempSalesHeader, true);
        TempPurchaseHeader."Document Type" := TempPurchaseHeader."Document Type"::"Credit Memo";
        TempPurchaseHeader."No." := 'EXT-PURCHASE';
        TempPurchaseHeader."STE Transaction ID" := 'ORIGINAL';
        TempPurchaseHeader.Insert();
        TempStoredPurchaseHeader.Copy(TempPurchaseHeader, true);
        BindSubscription(this);

        Assert.IsTrue(SalesTaxCalculate.CallExternalTaxEngineForSales(TempSalesHeader, false), 'A changed sales transaction ID must be reported.');
        TempSalesHeader.TestField("STE Transaction ID", ExternalTransactionID);
        TempStoredSalesHeader.Get(TempSalesHeader."Document Type", TempSalesHeader."No.");
        TempStoredSalesHeader.TestField("STE Transaction ID", 'ORIGINAL');
        Assert.IsFalse(SalesTaxCalculate.CallExternalTaxEngineForSales(TempSalesHeader, true), 'An unchanged sales transaction ID must not be persisted.');
        TempStoredSalesHeader.Get(TempSalesHeader."Document Type", TempSalesHeader."No.");
        TempStoredSalesHeader.TestField("STE Transaction ID", 'ORIGINAL');
        ExternalTransactionID := 'SECOND-ID';
        Assert.IsTrue(SalesTaxCalculate.CallExternalTaxEngineForSales(TempSalesHeader, true), 'A changed sales transaction ID must be persisted when requested.');
        TempStoredSalesHeader.Get(TempSalesHeader."Document Type", TempSalesHeader."No.");
        TempStoredSalesHeader.TestField("STE Transaction ID", ExternalTransactionID);
        Assert.AreEqual(Database::"Sales Header", LastExternalDocumentTable, 'The sales wrapper must dispatch the sales table.');
        Assert.AreEqual(LastExternalDocumentType::Invoice, LastExternalDocumentType, 'The sales wrapper must retain the document type.');
        Assert.AreEqual(TempSalesHeader."No.", LastExternalDocumentNo, 'The sales wrapper must retain the document number.');

        Assert.IsTrue(SalesTaxCalculate.CallExternalTaxEngineForPurch(TempPurchaseHeader, false), 'A changed purchase transaction ID must be reported.');
        TempPurchaseHeader.TestField("STE Transaction ID", ExternalTransactionID);
        TempStoredPurchaseHeader.Get(TempPurchaseHeader."Document Type", TempPurchaseHeader."No.");
        TempStoredPurchaseHeader.TestField("STE Transaction ID", 'ORIGINAL');
        Assert.IsFalse(SalesTaxCalculate.CallExternalTaxEngineForPurch(TempPurchaseHeader, true), 'An unchanged purchase transaction ID must not be persisted.');
        TempStoredPurchaseHeader.Get(TempPurchaseHeader."Document Type", TempPurchaseHeader."No.");
        TempStoredPurchaseHeader.TestField("STE Transaction ID", 'ORIGINAL');
        ExternalTransactionID := 'THIRD-ID';
        Assert.IsTrue(SalesTaxCalculate.CallExternalTaxEngineForPurch(TempPurchaseHeader, true), 'A changed purchase transaction ID must be persisted when requested.');
        TempStoredPurchaseHeader.Get(TempPurchaseHeader."Document Type", TempPurchaseHeader."No.");
        TempStoredPurchaseHeader.TestField("STE Transaction ID", ExternalTransactionID);
        UnbindSubscription(this);
        Assert.AreEqual(Database::"Purchase Header", LastExternalDocumentTable, 'The purchase wrapper must dispatch the purchase table.');
        Assert.AreEqual(LastExternalDocumentType::"Credit Memo", LastExternalDocumentType, 'The purchase wrapper must retain the document type.');
        Assert.AreEqual(TempPurchaseHeader."No.", LastExternalDocumentNo, 'The purchase wrapper must retain the document number.');
        Assert.AreEqual(1, ExternalEngineInitializations, 'Both wrappers must use the same provider instance.');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ExternalTaxEngineDefaultRejectsUnconfiguredCalls()
    var
        GenJnlLine: Record "Gen. Journal Line";
        GLEntry: Record "G/L Entry";
        SalesTaxCalculate: Codeunit "Sales Tax Calculate";
        CalculationType: Option Normal,Reverse,Expense;
    begin
        // [SCENARIO] An explicit external-engine call without a provider must fail rather than return an empty result.
        asserterror SalesTaxCalculate.CallExternalTaxEngineForDoc(Database::"Sales Header", 2, 'EXT-SALES');
        Assert.ExpectedError('Invalid function call. External tax engine not implemented.');
        Clear(SalesTaxCalculate);
        asserterror SalesTaxCalculate.CallExternalTaxEngineForJnl(GenJnlLine, CalculationType::Normal);
        Assert.ExpectedError('Invalid function call. External tax engine not implemented.');
        Clear(SalesTaxCalculate);
        asserterror SalesTaxCalculate.FinalizeExternalTaxCalcForDoc(Database::"Sales Header", 'EXT-SALES');
        Assert.ExpectedError('Invalid function call. External tax engine not implemented.');
        Clear(SalesTaxCalculate);
        asserterror SalesTaxCalculate.FinalizeExternalTaxCalcForJnl(GLEntry);
        Assert.ExpectedError('Invalid function call. External tax engine not implemented.');
    end;

    local procedure ResetExternalTaxEngine()
    begin
        ExternalEngineInitializations := 0;
        ExternalDocumentCalls := 0;
        ExternalJournalCalls := 0;
        ExternalDocumentFinalizations := 0;
        ExternalJournalFinalizations := 0;
        ExternalTransactionID := 'EXTERNAL-TAX';
    end;

    procedure CallExternalTaxEngineForDoc(DocTable: Integer; DocType: Option Quote,"Order",Invoice,"Credit Memo","Blanket Order","Return Order"; DocNo: Code[20]) STETransactionID: Text[20]
    begin
        ExternalDocumentCalls += 1;
        LastExternalDocumentTable := DocTable;
        LastExternalDocumentType := DocType;
        LastExternalDocumentNo := DocNo;
        exit(ExternalTransactionID);
    end;

    procedure CallExternalTaxEngineForJnl(var GenJnlLine: Record "Gen. Journal Line"; CalculationType: Option Normal,Reverse,Expense): Decimal
    begin
        ExternalJournalCalls += 1;
        LastExternalCalculationType := CalculationType;
        GenJnlLine.Description := 'EXTERNAL TAX';
        exit(12.34);
    end;

    procedure FinalizeExternalTaxCalcForDoc(DocTable: Integer; DocNo: Code[20])
    begin
        ExternalDocumentFinalizations += 1;
        LastExternalDocumentTable := DocTable;
        LastExternalDocumentNo := DocNo;
    end;

    procedure FinalizeExternalTaxCalcForJnl(var GLEntry: Record "G/L Entry")
    begin
        ExternalJournalFinalizations += 1;
        GLEntry.Description := 'FINALIZED';
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Sales Tax Calculate", 'OnAfterInitializeExternalTaxEngine', '', false, false)]
    local procedure OnAfterInitializeExternalTaxEngine(var ExternalTaxEngineImplementation: Interface "External Tax Engine")
    begin
        ExternalEngineInitializations += 1;
        ExternalTaxEngineImplementation := this;
    end;

    [Test]
    [Scope('OnPrem')]
    procedure TaxDetailCalculatesSignedPercentageThresholds()
    var
        TaxDetail: Record "Tax Detail";
    begin
        // [SCENARIO] Percentage tax uses the signed amount and applies both rates across the maximum.
        TaxDetail."Tax Below Maximum" := 7.125;
        TaxDetail."Tax Above Maximum" := 2.5;

        Assert.AreEqual(10.6875, TaxDetail.CalculateTaxAmount(150, 3), 'An unlimited rate must use the amount, not the quantity.');

        TaxDetail."Maximum Amount/Qty." := 100;
        Assert.AreEqual(3.5625, TaxDetail.CalculateTaxAmount(50, 3), 'The below-maximum rate must apply below the threshold.');
        Assert.AreEqual(7.125, TaxDetail.CalculateTaxAmount(100, 3), 'The below-maximum rate must apply at the threshold.');
        Assert.AreEqual(8.375, TaxDetail.CalculateTaxAmount(150, 3), 'Both rates must apply above the threshold.');
        Assert.AreEqual(-8.375, TaxDetail.CalculateTaxAmount(-150, 3), 'A credit must retain the sign of its taxable amount.');
        Assert.AreEqual(0, TaxDetail.CalculateTaxAmount(0, 3), 'A zero amount must not produce percentage tax.');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure TaxDetailCalculatesSignedExciseThresholds()
    var
        TaxDetail: Record "Tax Detail";
    begin
        // [SCENARIO] Excise tax uses the signed quantity without interpreting rates as percentages.
        TaxDetail."Tax Type" := TaxDetail."Tax Type"::"Excise Tax";
        TaxDetail."Tax Below Maximum" := 2.5;
        TaxDetail."Tax Above Maximum" := 1.25;

        Assert.AreEqual(37.5, TaxDetail.CalculateTaxAmount(999, 15), 'An unlimited excise rate must use quantity.');

        TaxDetail."Maximum Amount/Qty." := 10;
        Assert.AreEqual(12.5, TaxDetail.CalculateTaxAmount(999, 5), 'The below-maximum rate must apply below the quantity threshold.');
        Assert.AreEqual(25, TaxDetail.CalculateTaxAmount(999, 10), 'The below-maximum rate must apply at the quantity threshold.');
        Assert.AreEqual(31.25, TaxDetail.CalculateTaxAmount(999, 15), 'Both rates must apply above the quantity threshold.');
        Assert.AreEqual(-31.25, TaxDetail.CalculateTaxAmount(999, -15), 'Excise tax must retain the sign of its quantity.');
        Assert.AreEqual(0, TaxDetail.CalculateTaxAmount(999, 0), 'A zero quantity must not produce excise tax.');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure TaxDetailPreservesUnroundedFourDecimalRates()
    var
        TaxDetail: Record "Tax Detail";
    begin
        // [SCENARIO] Shared arithmetic preserves rate precision and leaves rounding to the caller.
        TaxDetail."Tax Below Maximum" := 7.1234;
        TaxDetail."Tax Above Maximum" := 1.2345;
        TaxDetail."Maximum Amount/Qty." := 10;

        Assert.AreEqual(0.8730719, TaxDetail.CalculateTaxAmount(23.02, 0), 'Percentage tax must not be rounded during rate calculation.');
        TaxDetail."Tax Type" := TaxDetail."Tax Type"::"Excise Tax";
        Assert.AreEqual(87.30719, TaxDetail.CalculateTaxAmount(0, 23.02), 'Excise tax must preserve four-decimal rates.');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure TaxCalculationFiltersRespectDateAndGroup()
    var
        TempTaxDetail: Record "Tax Detail" temporary;
    begin
        // [SCENARIO] Calculation lookup includes blank-group fallback but excludes other groups and future rates.
        TempTaxDetail."Tax Jurisdiction Code" := 'JURIS';
        TempTaxDetail."Effective Date" := 20250101D;
        TempTaxDetail.Insert();
        TempTaxDetail."Tax Group Code" := 'GROUP';
        TempTaxDetail.Insert();
        TempTaxDetail."Effective Date" := 20250102D;
        TempTaxDetail.Insert();
        TempTaxDetail."Tax Group Code" := 'OTHER';
        TempTaxDetail."Effective Date" := 20250101D;
        TempTaxDetail.Insert();

        TempTaxDetail.SetTaxCalculationFilters('JURIS', 'GROUP', 20250101D);
        Assert.RecordCount(TempTaxDetail, 2);
        TempTaxDetail.FindLast();
        Assert.AreEqual('GROUP', TempTaxDetail."Tax Group Code", 'The requested tax group must take precedence over the blank group.');
        Assert.AreEqual(20250101D, TempTaxDetail."Effective Date", 'A future rate must not be selected.');

        TempTaxDetail.SetTaxCalculationFilters('JURIS', '', 20250101D);
        Assert.RecordCount(TempTaxDetail, 1);
        TempTaxDetail.FindFirst();
        Assert.AreEqual('', TempTaxDetail."Tax Group Code", 'A blank group must not match other groups.');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure DocumentTaxDifferencesCopyAndClearByDocument()
    var
        SourceTaxDifference: Record "Sales Tax Amount Difference";
        PurchaseTaxDifference: Record "Sales Tax Amount Difference";
        PostedTaxDifference: Record "Sales Tax Amount Difference";
        PostedDocumentNo: Code[20];
    begin
        // [SCENARIO] Posting preserves adjustment dimensions, and clearing a sales document leaves other documents intact.
        SourceTaxDifference."Document Product Area" := Enum::"Sales Tax Document Area"::Sales;
        SourceTaxDifference."Document Type" := SourceTaxDifference."Document Type"::Order;
        SourceTaxDifference."Document No." := CopyStr(LibraryUtility.GenerateGUID(), 1, MaxStrLen(SourceTaxDifference."Document No."));
        SourceTaxDifference."Tax Area Code" := 'AREA';
        SourceTaxDifference."Tax Jurisdiction Code" := 'JURIS';
        SourceTaxDifference."Tax Group Code" := 'GROUP';
        SourceTaxDifference."Tax %" := 7.125;
        SourceTaxDifference."Tax Type" := SourceTaxDifference."Tax Type"::"Use Tax Only";
        SourceTaxDifference."Expense/Capitalize" := true;
        SourceTaxDifference."Use Tax" := true;
        SourceTaxDifference."Tax Difference" := -0.01;
        SourceTaxDifference.Positive := false;
        SourceTaxDifference.Insert();

        PurchaseTaxDifference := SourceTaxDifference;
        PurchaseTaxDifference."Document Product Area" := Enum::"Sales Tax Document Area"::Purchase;
        PurchaseTaxDifference.Insert();

        PostedDocumentNo := CopyStr(LibraryUtility.GenerateGUID(), 1, MaxStrLen(PostedDocumentNo));
        SourceTaxDifference.CopyTaxDifferenceRecords(
            SourceTaxDifference."Document Product Area", SourceTaxDifference."Document Type", SourceTaxDifference."Document No.",
            Enum::"Sales Tax Document Area"::"Posted Sale", PostedTaxDifference."Document Type"::Invoice, PostedDocumentNo);

        PostedTaxDifference.SetRange("Document Product Area", Enum::"Sales Tax Document Area"::"Posted Sale");
        PostedTaxDifference.SetRange("Document Type", PostedTaxDifference."Document Type"::Invoice);
        PostedTaxDifference.SetRange("Document No.", PostedDocumentNo);
        Assert.RecordCount(PostedTaxDifference, 1);
        PostedTaxDifference.FindFirst();
        PostedTaxDifference.TestField("Tax Area Code", SourceTaxDifference."Tax Area Code");
        PostedTaxDifference.TestField("Tax Jurisdiction Code", SourceTaxDifference."Tax Jurisdiction Code");
        PostedTaxDifference.TestField("Tax Group Code", SourceTaxDifference."Tax Group Code");
        PostedTaxDifference.TestField("Tax %", SourceTaxDifference."Tax %");
        PostedTaxDifference.TestField("Tax Type", SourceTaxDifference."Tax Type");
        PostedTaxDifference.TestField("Expense/Capitalize", true);
        PostedTaxDifference.TestField("Use Tax", true);
        PostedTaxDifference.TestField("Tax Difference", SourceTaxDifference."Tax Difference");
        PostedTaxDifference.TestField(Positive, false);

        SourceTaxDifference.ClearDocDifference(
            SourceTaxDifference."Document Product Area".AsInteger(), SourceTaxDifference."Document Type", SourceTaxDifference."Document No.");
        Assert.IsFalse(
            SourceTaxDifference.AnyTaxDifferenceRecords(
                SourceTaxDifference."Document Product Area".AsInteger(), SourceTaxDifference."Document Type", SourceTaxDifference."Document No."),
            'Clearing sales tax differences must remove the source sales adjustment.');
        Assert.IsTrue(
            PurchaseTaxDifference.AnyTaxDifferenceRecords(
                PurchaseTaxDifference."Document Product Area".AsInteger(), PurchaseTaxDifference."Document Type", PurchaseTaxDifference."Document No."),
            'Clearing sales tax differences must preserve purchase adjustments with the same document number.');
        Assert.RecordCount(PostedTaxDifference, 1);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure DocumentTaxAmountLineAccumulatesManualDifferences()
    var
        TempSalesTaxAmountLine: Record "Sales Tax Amount Line" temporary;
    begin
        // [SCENARIO] Repeated manual tax edits retain the cumulative difference from the calculated amount.
        TempSalesTaxAmountLine."Tax %" := 5;
        TempSalesTaxAmountLine."Tax Base Amount" := 100;
        TempSalesTaxAmountLine."Tax Amount" := 5;
        TempSalesTaxAmountLine.Insert();

        TempSalesTaxAmountLine.Validate("Tax Amount", 5.01);
        TempSalesTaxAmountLine.Modify();
        TempSalesTaxAmountLine.Validate("Tax Amount", 5.02);
        TempSalesTaxAmountLine.Modify();

        Assert.AreEqual(0.02, TempSalesTaxAmountLine."Tax Difference", 'Manual tax edits must accumulate without losing earlier adjustments.');
        asserterror TempSalesTaxAmountLine.Validate("Tax Amount", -5);
        Assert.ExpectedError(TempSalesTaxAmountLine.FieldCaption("Tax Amount"));
    end;

    [Test]
    [Scope('OnPrem')]
    procedure DocumentTaxAccumulatesByCountryAndPreservesFCY()
    var
        TaxJurisdiction: Record "Tax Jurisdiction";
        TempSalesTaxAmountLine: Record "Sales Tax Amount Line" temporary;
        SalesTaxCalculate: Codeunit "Sales Tax Calculate";
        FirstTaxAreaCode: Code[20];
        SecondTaxAreaCode: Code[20];
    begin
        // [SCENARIO] US keeps tax areas separate, while CA combines a shared jurisdiction without losing FCY amounts.
        Initialize();
        CreateTaxJurisdiction(TaxJurisdiction);
        FirstTaxAreaCode := CreateTaxArea();
        SecondTaxAreaCode := CreateTaxArea();
        CreateTaxAreaLine(FirstTaxAreaCode, TaxJurisdiction.Code);
        CreateTaxAreaLine(SecondTaxAreaCode, TaxJurisdiction.Code);

        SalesTaxCalculate.AccumulateDocumentTaxLine(
            TempSalesTaxAmountLine, Enum::"Sales Tax Country"::US, 2, FirstTaxAreaCode, '', 1, 100, 100, 1, WorkDate(), true, false,
            Enum::"Sales Tax Document Area"::"Posted Sale");
        SalesTaxCalculate.AccumulateDocumentTaxLine(
            TempSalesTaxAmountLine, Enum::"Sales Tax Country"::US, 2, SecondTaxAreaCode, '', 1, 200, 200, 2, WorkDate(), true, false,
            Enum::"Sales Tax Document Area"::"Posted Sale");
        TempSalesTaxAmountLine.Reset();
        Assert.RecordCount(TempSalesTaxAmountLine, 2);

        TempSalesTaxAmountLine.DeleteAll();
        SalesTaxCalculate.AccumulateDocumentTaxLine(
            TempSalesTaxAmountLine, Enum::"Sales Tax Country"::CA, 2, FirstTaxAreaCode, '', 1, 100, 100, 1, WorkDate(), true, false,
            Enum::"Sales Tax Document Area"::"Posted Sale");
        SalesTaxCalculate.AccumulateDocumentTaxLine(
            TempSalesTaxAmountLine, Enum::"Sales Tax Country"::CA, 2, SecondTaxAreaCode, '', 1, 200, 200, 2, WorkDate(), true, false,
            Enum::"Sales Tax Document Area"::"Posted Sale");
        TempSalesTaxAmountLine.Reset();
        Assert.RecordCount(TempSalesTaxAmountLine, 1);
        TempSalesTaxAmountLine.FindFirst();
        TempSalesTaxAmountLine.TestField("Tax Area Code for Key", '');
        TempSalesTaxAmountLine.TestField("Tax Base Amount FCY", 300);
        TempSalesTaxAmountLine.TestField("Tax Base Amount", 150);
        TempSalesTaxAmountLine.TestField(Quantity, 3);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure DocumentTaxCalculatesSignedThresholdsExciseAndDifferences()
    var
        TaxDetail: Record "Tax Detail";
        TempSalesTaxAmountLine: Record "Sales Tax Amount Line" temporary;
        TempTaxAmountDifference: Record "Sales Tax Amount Difference" temporary;
        SalesTaxCalculate: Codeunit "Sales Tax Calculate";
    begin
        // [SCENARIO] Credit calculations retain signed percentage and excise thresholds and persisted manual differences.
        Initialize();
        CreateDocumentTaxLine(TaxDetail, TempSalesTaxAmountLine, -150, -15);
        TaxDetail."Tax Below Maximum" := 7.125;
        TaxDetail."Tax Above Maximum" := 2.5;
        TaxDetail."Maximum Amount/Qty." := 100;
        TaxDetail.Modify();
        TaxDetail."Tax Type" := TaxDetail."Tax Type"::"Excise Tax";
        TaxDetail."Tax Below Maximum" := 2.5;
        TaxDetail."Tax Above Maximum" := 1.25;
        TaxDetail."Maximum Amount/Qty." := 10;
        TaxDetail.Insert();
        TempTaxAmountDifference."Tax Area Code" := TempSalesTaxAmountLine."Tax Area Code for Key";
        TempTaxAmountDifference."Tax Jurisdiction Code" := TempSalesTaxAmountLine."Tax Jurisdiction Code";
        TempTaxAmountDifference."Tax Group Code" := TempSalesTaxAmountLine."Tax Group Code";
        TempTaxAmountDifference."Tax Difference" := -0.025;
        TempTaxAmountDifference.Insert();

        SalesTaxCalculate.CalculateDocumentTax(TempSalesTaxAmountLine, TempTaxAmountDifference, WorkDate(), 0.01, 1);

        TempSalesTaxAmountLine.Reset();
        Assert.RecordCount(TempSalesTaxAmountLine, 2);
        TempSalesTaxAmountLine.SetRange("Tax Type", TempSalesTaxAmountLine."Tax Type"::"Sales and Use Tax");
        TempSalesTaxAmountLine.FindFirst();
        TempSalesTaxAmountLine.TestField("Tax Amount", -8.4);
        TempSalesTaxAmountLine.TestField("Tax Difference", -0.025);
        TempSalesTaxAmountLine.SetRange("Tax Type", TempSalesTaxAmountLine."Tax Type"::"Excise Tax");
        TempSalesTaxAmountLine.FindFirst();
        TempSalesTaxAmountLine.TestField("Tax Amount", -31.25);
        TempSalesTaxAmountLine.TestField("Tax %", 0);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure DocumentTaxRoundsInFCYBeforeConversion()
    var
        TaxDetail: Record "Tax Detail";
        TempSalesTaxAmountLine: Record "Sales Tax Amount Line" temporary;
        TempTaxAmountDifference: Record "Sales Tax Amount Difference" temporary;
        SalesTaxCalculate: Codeunit "Sales Tax Calculate";
    begin
        // [SCENARIO] Foreign-currency tax is rounded in document currency before conversion to LCY.
        Initialize();
        CreateDocumentTaxLine(TaxDetail, TempSalesTaxAmountLine, 100.03, 1);
        TaxDetail."Tax Below Maximum" := 7.125;
        TaxDetail."Maximum Amount/Qty." := 0;
        TaxDetail.Modify();
        TempSalesTaxAmountLine."Tax Base Amount" := 50.015;
        TempSalesTaxAmountLine.Modify();

        SalesTaxCalculate.CalculateDocumentTax(TempSalesTaxAmountLine, TempTaxAmountDifference, WorkDate(), 0.01, 2);

        TempSalesTaxAmountLine.FindFirst();
        TempSalesTaxAmountLine.TestField("Tax Amount", 3.565);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure DocumentTaxCalculatesTaxOnTaxInReverseOrder()
    var
        TaxDetail: Record "Tax Detail";
        SecondTaxDetail: Record "Tax Detail";
        TempSalesTaxAmountLine: Record "Sales Tax Amount Line" temporary;
        TempTaxAmountDifference: Record "Sales Tax Amount Difference" temporary;
        SalesTaxCalculate: Codeunit "Sales Tax Calculate";
    begin
        // [SCENARIO] The lower calculation order includes tax calculated for the higher order.
        Initialize();
        CreateDocumentTaxLine(TaxDetail, TempSalesTaxAmountLine, 100, 1);
        TaxDetail."Tax Below Maximum" := 10;
        TaxDetail."Maximum Amount/Qty." := 0;
        TaxDetail."Calculate Tax on Tax" := true;
        TaxDetail.Modify();
        CreateDocumentTaxLine(SecondTaxDetail, TempSalesTaxAmountLine, 100, 1);
        SecondTaxDetail.Delete();
        SecondTaxDetail."Tax Group Code" := TaxDetail."Tax Group Code";
        SecondTaxDetail."Tax Below Maximum" := 10;
        SecondTaxDetail."Maximum Amount/Qty." := 0;
        SecondTaxDetail.Insert();
        TempSalesTaxAmountLine.Delete();
        TempSalesTaxAmountLine."Tax Group Code" := TaxDetail."Tax Group Code";
        TempSalesTaxAmountLine."Calculation Order" := 2;
        TempSalesTaxAmountLine.Insert();

        SalesTaxCalculate.CalculateDocumentTax(TempSalesTaxAmountLine, TempTaxAmountDifference, WorkDate(), 0.01, 1);

        TempSalesTaxAmountLine.Reset();
        TempSalesTaxAmountLine.SetRange("Tax Jurisdiction Code", TaxDetail."Tax Jurisdiction Code");
        TempSalesTaxAmountLine.FindFirst();
        TempSalesTaxAmountLine.TestField("Tax Amount", 11);
        TempSalesTaxAmountLine.SetRange("Tax Jurisdiction Code", SecondTaxDetail."Tax Jurisdiction Code");
        TempSalesTaxAmountLine.FindFirst();
        TempSalesTaxAmountLine.TestField("Tax Amount", 10);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure DocumentTaxRoundingAdjustsOnlyReportToJurisdiction()
    var
        TempSalesTaxAmountLine: Record "Sales Tax Amount Line" temporary;
        SalesTaxCalculate: Codeunit "Sales Tax Calculate";
    begin
        // [SCENARIO] Area rounding changes only the report-to jurisdiction and recalculates its effective rate.
        TempSalesTaxAmountLine."Tax Area Code for Key" := 'AREA';
        TempSalesTaxAmountLine."Tax Group Code" := 'GROUP';
        TempSalesTaxAmountLine."Tax Jurisdiction Code" := 'REPORT';
        TempSalesTaxAmountLine."Is Report-to Jurisdiction" := true;
        TempSalesTaxAmountLine."Tax Base Amount" := 100;
        TempSalesTaxAmountLine."Tax Amount" := 1;
        TempSalesTaxAmountLine.Insert();
        TempSalesTaxAmountLine."Tax Jurisdiction Code" := 'OTHER';
        TempSalesTaxAmountLine."Is Report-to Jurisdiction" := false;
        TempSalesTaxAmountLine."Tax Amount" := 0.234;
        TempSalesTaxAmountLine.Insert();

        SalesTaxCalculate.RoundDocumentTax(TempSalesTaxAmountLine, TempSalesTaxAmountLine."Round Tax"::Up, 1.234, 'AREA', 'GROUP');

        TempSalesTaxAmountLine.TestField("Tax Jurisdiction Code", 'REPORT');
        TempSalesTaxAmountLine.TestField("Tax Amount", 1.006);
        TempSalesTaxAmountLine.TestField("Tax %", 1.006);
        TempSalesTaxAmountLine.TestField("Amount Including Tax", 101.006);
        TempSalesTaxAmountLine.Reset();
        TempSalesTaxAmountLine.SetRange("Tax Jurisdiction Code", 'OTHER');
        TempSalesTaxAmountLine.FindFirst();
        TempSalesTaxAmountLine.TestField("Tax Amount", 0.234);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure DocumentTaxSummaryUsesCountryRoundingPolicy()
    var
        TaxDetail: Record "Tax Detail";
        TempSalesTaxAmountLine: Record "Sales Tax Amount Line" temporary;
        TempSummarizedSalesTaxAmountLine: Record "Sales Tax Amount Line" temporary;
        SalesTaxCalculate: Codeunit "Sales Tax Calculate";
    begin
        // [SCENARIO] US carries rounding residuals across areas; CA rounds each jurisdiction independently.
        Initialize();
        CreateDocumentTaxLine(TaxDetail, TempSalesTaxAmountLine, 1, 1);
        TempSalesTaxAmountLine.Delete();
        TempSalesTaxAmountLine."Tax Area Code for Key" := CreateTaxArea();
        TempSalesTaxAmountLine."Tax %" := 0.6;
        TempSalesTaxAmountLine.Insert();
        Clear(TaxDetail);
        CreateDocumentTaxLine(TaxDetail, TempSalesTaxAmountLine, 1, 1);
        TempSalesTaxAmountLine.Delete();
        TempSalesTaxAmountLine."Tax Area Code for Key" := CreateTaxArea();
        TempSalesTaxAmountLine."Tax %" := 0.6;
        TempSalesTaxAmountLine.Insert();

        SalesTaxCalculate.SummarizeDocumentTax(
            TempSalesTaxAmountLine, TempSummarizedSalesTaxAmountLine, Enum::"Sales Tax Country"::US, false, 0.01);

        Assert.RecordCount(TempSummarizedSalesTaxAmountLine, 1);
        TempSummarizedSalesTaxAmountLine.FindFirst();
        TempSummarizedSalesTaxAmountLine.TestField("Tax Amount", 0.01);

        SalesTaxCalculate.SummarizeDocumentTax(
            TempSalesTaxAmountLine, TempSummarizedSalesTaxAmountLine, Enum::"Sales Tax Country"::CA, true, 0.01);

        Assert.RecordCount(TempSummarizedSalesTaxAmountLine, 2);
        TempSummarizedSalesTaxAmountLine.FindSet();
        repeat
            TempSummarizedSalesTaxAmountLine.TestField("Tax Amount", 0.01);
        until TempSummarizedSalesTaxAmountLine.Next() = 0;
    end;

    [Test]
    [Scope('OnPrem')]
    procedure SalesDocumentTaxGroupsCreditsOnlyForMaximumRates()
    var
        TaxDetail: Record "Tax Detail";
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        TempSalesTaxAmountLine: Record "Sales Tax Amount Line" temporary;
        SalesTaxCalculate: Codeunit "Sales Tax Calculate";
    begin
        // [SCENARIO] A capped rate nets credit lines against the document sign and applies invoice discounts before FCY conversion.
        Initialize();
        CreateDocumentTaxLine(TaxDetail, TempSalesTaxAmountLine, 0, 0);
        TempSalesTaxAmountLine.DeleteAll();
        TaxDetail."Maximum Amount/Qty." := 100;
        TaxDetail.Modify();
        SalesHeader."Tax Area Code" := CreateTaxArea();
        SalesHeader."Posting Date" := WorkDate();
        SalesHeader.Amount := 80;
        CreateTaxAreaLine(SalesHeader."Tax Area Code", TaxDetail."Tax Jurisdiction Code");
        SalesLine."Tax Area Code" := SalesHeader."Tax Area Code";
        SalesLine."Tax Group Code" := TaxDetail."Tax Group Code";
        SalesLine."Line Amount" := 100;
        SalesLine."Inv. Discount Amount" := 10;
        SalesLine."Quantity (Base)" := 2;
        SalesLine."Tax Liable" := true;

        SalesTaxCalculate.AccumulateSalesDocumentLine(
            TempSalesTaxAmountLine, SalesLine, SalesHeader, Enum::"Sales Tax Country"::CA, 2);
        SalesLine."Line Amount" := -20;
        SalesLine."Inv. Discount Amount" := 0;
        SalesLine."Quantity (Base)" := -1;
        SalesTaxCalculate.AccumulateSalesDocumentLine(
            TempSalesTaxAmountLine, SalesLine, SalesHeader, Enum::"Sales Tax Country"::CA, 2);

        TempSalesTaxAmountLine.Reset();
        Assert.RecordCount(TempSalesTaxAmountLine, 1);
        TempSalesTaxAmountLine.FindFirst();
        TempSalesTaxAmountLine.TestField(Positive, true);
        TempSalesTaxAmountLine.TestField("Line Amount", 40);
        TempSalesTaxAmountLine.TestField("Tax Base Amount FCY", 70);
        TempSalesTaxAmountLine.TestField("Tax Base Amount", 35);
        TempSalesTaxAmountLine.TestField("Invoice Discount Amount", 10);
        TempSalesTaxAmountLine.TestField(Quantity, 1);

        TempSalesTaxAmountLine.DeleteAll();
        TaxDetail."Maximum Amount/Qty." := 0;
        TaxDetail.Modify();
        SalesTaxCalculate.AccumulateSalesDocumentLine(
            TempSalesTaxAmountLine, SalesLine, SalesHeader, Enum::"Sales Tax Country"::CA, 2);
        SalesLine."Line Amount" := 100;
        SalesTaxCalculate.AccumulateSalesDocumentLine(
            TempSalesTaxAmountLine, SalesLine, SalesHeader, Enum::"Sales Tax Country"::CA, 2);
        TempSalesTaxAmountLine.Reset();
        Assert.RecordCount(TempSalesTaxAmountLine, 2);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure SalesDocumentTaxAllocatesManualDifferenceAndRemainder()
    var
        TaxDetail: Record "Tax Detail";
        SalesHeader: Record "Sales Header";
        TempSalesLine: Record "Sales Line" temporary;
        TempSalesTaxAmountLine: Record "Sales Tax Amount Line" temporary;
        SalesTaxCalculate: Codeunit "Sales Tax Calculate";
        TotalTaxAmountRounding: Decimal;
    begin
        // [SCENARIO] A manual document difference is allocated once, with rounding carried across lines and partial outstanding amounts retained.
        Initialize();
        CreateDocumentTaxLine(TaxDetail, TempSalesTaxAmountLine, 200, 4);
        TaxDetail."Maximum Amount/Qty." := 0;
        TaxDetail.Modify();
        SalesHeader."Document Type" := SalesHeader."Document Type"::Invoice;
        SalesHeader."No." := 'TAX-ALLOCATION';
        SalesHeader."Posting Date" := WorkDate();
        SalesHeader."Tax Area Code" := CreateTaxArea();
        CreateTaxAreaLine(SalesHeader."Tax Area Code", TaxDetail."Tax Jurisdiction Code");
        TempSalesTaxAmountLine."Tax Area Code" := SalesHeader."Tax Area Code";
        TempSalesTaxAmountLine."Tax Amount" := 10.01;
        TempSalesTaxAmountLine."Tax Difference" := 0.01;
        TempSalesTaxAmountLine.Modify();
        TempSalesTaxAmountLine.Rename(
            TempSalesTaxAmountLine."Tax Area Code for Key", TempSalesTaxAmountLine."Tax Jurisdiction Code", 5.005,
            TempSalesTaxAmountLine."Tax Group Code", TempSalesTaxAmountLine."Expense/Capitalize",
            TempSalesTaxAmountLine."Tax Type", TempSalesTaxAmountLine."Use Tax", TempSalesTaxAmountLine.Positive);
        CreateTemporarySalesTaxLine(TempSalesLine, SalesHeader, TaxDetail."Tax Group Code", 10000);
        CreateTemporarySalesTaxLine(TempSalesLine, SalesHeader, TaxDetail."Tax Group Code", 20000);
        TempSalesLine.SetSalesHeader(SalesHeader);
        TotalTaxAmountRounding := 0;

        SalesTaxCalculate.AllocateSalesDocumentTax(
            TempSalesTaxAmountLine, TempSalesLine, SalesHeader, Enum::"Sales Tax Country"::CA, true, 1, 0.01, TotalTaxAmountRounding);

        TempSalesLine.Get(SalesHeader."Document Type", SalesHeader."No.", 10000);
        TempSalesLine.TestField(Amount, 100);
        TempSalesLine.TestField("VAT Base Amount", 100);
        TempSalesLine.TestField("Amount Including VAT", 105.01);
        TempSalesLine.TestField("Outstanding Amount", 52.51);
        TempSalesLine.Get(SalesHeader."Document Type", SalesHeader."No.", 20000);
        TempSalesLine.TestField(Amount, 100);
        TempSalesLine.TestField("Amount Including VAT", 105);
        TempSalesLine.TestField("Outstanding Amount", 52.5);
        Assert.AreEqual(0, TotalTaxAmountRounding, 'The allocated manual difference must not leave a rounding remainder.');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure PurchaseDocumentTaxSeparatesUseTaxAndExpenseAllocation()
    var
        TaxDetail: Record "Tax Detail";
        PurchaseHeader: Record "Purchase Header";
        TempPurchaseLine: Record "Purchase Line" temporary;
        TempSalesTaxAmountLine: Record "Sales Tax Amount Line" temporary;
        TempTaxAmountDifference: Record "Sales Tax Amount Difference" temporary;
        SalesTaxCalculate: Codeunit "Sales Tax Calculate";
        TotalTaxAmountRounding: Decimal;
    begin
        // [SCENARIO] Expense tax is retained per line, while use tax does not increase the vendor's invoice amount.
        Initialize();
        CreateDocumentTaxLine(TaxDetail, TempSalesTaxAmountLine, 0, 0);
        TempSalesTaxAmountLine.DeleteAll();
        TaxDetail."Tax Below Maximum" := 10;
        TaxDetail."Maximum Amount/Qty." := 0;
        TaxDetail."Expense/Capitalize" := true;
        TaxDetail.Modify();
        PurchaseHeader."Document Type" := PurchaseHeader."Document Type"::Invoice;
        PurchaseHeader."No." := 'TAX-ALLOCATION';
        PurchaseHeader."Posting Date" := WorkDate();
        PurchaseHeader."Tax Area Code" := CreateTaxArea();
        CreateTaxAreaLine(PurchaseHeader."Tax Area Code", TaxDetail."Tax Jurisdiction Code");
        TempPurchaseLine."Document Type" := PurchaseHeader."Document Type";
        TempPurchaseLine."Document No." := PurchaseHeader."No.";
        TempPurchaseLine."Line No." := 10000;
        TempPurchaseLine."Tax Area Code" := PurchaseHeader."Tax Area Code";
        TempPurchaseLine."Tax Group Code" := TaxDetail."Tax Group Code";
        TempPurchaseLine."Tax Liable" := true;
        TempPurchaseLine."Use Tax" := true;
        TempPurchaseLine."Line Amount" := 110;
        TempPurchaseLine."Inv. Discount Amount" := 10;
        TempPurchaseLine.Amount := 100;
        TempPurchaseLine.Quantity := 2;
        TempPurchaseLine."Quantity (Base)" := 2;
        TempPurchaseLine."Outstanding Quantity" := 2;
        TempPurchaseLine.Insert();
        SalesTaxCalculate.AccumulatePurchaseDocumentLine(
            TempSalesTaxAmountLine, TempPurchaseLine, PurchaseHeader, Enum::"Sales Tax Country"::CA, 1);
        TempPurchaseLine."Line No." := 20000;
        TempPurchaseLine."Use Tax" := false;
        TempPurchaseLine.Insert();
        SalesTaxCalculate.AccumulatePurchaseDocumentLine(
            TempSalesTaxAmountLine, TempPurchaseLine, PurchaseHeader, Enum::"Sales Tax Country"::CA, 1);
        TempSalesTaxAmountLine.Reset();
        Assert.RecordCount(TempSalesTaxAmountLine, 2);
        SalesTaxCalculate.CalculateDocumentTax(TempSalesTaxAmountLine, TempTaxAmountDifference, WorkDate(), 0.01, 1);
        TotalTaxAmountRounding := 0;

        SalesTaxCalculate.AllocatePurchaseDocumentTax(
            TempSalesTaxAmountLine, TempPurchaseLine, PurchaseHeader, Enum::"Sales Tax Country"::CA, true, 1, 0.01, TotalTaxAmountRounding);

        TempPurchaseLine.Get(PurchaseHeader."Document Type", PurchaseHeader."No.", 10000);
        TempPurchaseLine.TestField(Amount, 100);
        TempPurchaseLine.TestField("VAT Base Amount", 100);
        TempPurchaseLine.TestField("Amount Including VAT", 100);
        TempPurchaseLine.TestField("Tax To Be Expensed", 10);
        TempPurchaseLine.TestField("Outstanding Amount", 100);
        TempPurchaseLine.Get(PurchaseHeader."Document Type", PurchaseHeader."No.", 20000);
        TempPurchaseLine.TestField(Amount, 100);
        TempPurchaseLine.TestField("Amount Including VAT", 110);
        TempPurchaseLine.TestField("Tax To Be Expensed", 10);
        TempPurchaseLine.TestField("Outstanding Amount", 110);
    end;

    local procedure CreateTemporarySalesTaxLine(var TempSalesLine: Record "Sales Line" temporary; SalesHeader: Record "Sales Header"; TaxGroupCode: Code[20]; LineNo: Integer)
    begin
        TempSalesLine.Init();
        TempSalesLine."Document Type" := SalesHeader."Document Type";
        TempSalesLine."Document No." := SalesHeader."No.";
        TempSalesLine."Line No." := LineNo;
        TempSalesLine."Tax Area Code" := SalesHeader."Tax Area Code";
        TempSalesLine."Tax Group Code" := TaxGroupCode;
        TempSalesLine."Tax Liable" := true;
        TempSalesLine."Line Amount" := 110;
        TempSalesLine."Inv. Discount Amount" := 10;
        TempSalesLine.Amount := 100;
        TempSalesLine.Quantity := 2;
        TempSalesLine."Quantity (Base)" := 2;
        TempSalesLine."Outstanding Quantity" := 1;
        TempSalesLine.Insert();
    end;

    local procedure CreateDocumentTaxLine(var TaxDetail: Record "Tax Detail"; var TempSalesTaxAmountLine: Record "Sales Tax Amount Line" temporary; Amount: Decimal; Quantity: Decimal)
    var
        TaxJurisdiction: Record "Tax Jurisdiction";
    begin
        CreateTaxJurisdiction(TaxJurisdiction);
        CreateTaxDetail(TaxDetail, TaxJurisdiction.Code, CreateTaxGroup(), TaxDetail."Tax Type", WorkDate(), false);
        TempSalesTaxAmountLine.Reset();
        TempSalesTaxAmountLine.Init();
        TempSalesTaxAmountLine."Tax Jurisdiction Code" := TaxDetail."Tax Jurisdiction Code";
        TempSalesTaxAmountLine."Tax Group Code" := TaxDetail."Tax Group Code";
        TempSalesTaxAmountLine."Tax Base Amount" := Amount;
        TempSalesTaxAmountLine."Tax Base Amount FCY" := Amount;
        TempSalesTaxAmountLine.Quantity := Quantity;
        TempSalesTaxAmountLine."Tax Liable" := true;
        TempSalesTaxAmountLine.Positive := Amount > 0;
        TempSalesTaxAmountLine."Calculation Order" := 1;
        TempSalesTaxAmountLine.Insert();
    end;

    [Test]
    [Scope('OnPrem')]
    procedure SalesInvoiceSalesTaxBelow()
    var
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        TaxDetail: Record "Tax Detail";
        TaxJurisdiction: Record "Tax Jurisdiction";
        DocumentNo: Code[20];
    begin
        // Create Sales Invoice.
        Initialize();
        CreateSalesDoc(SalesHeader, SalesLine, false);

        // Create Posting Setup for Sales Tax.
        SetupSalesTax(
              TaxDetail, TaxJurisdiction, SalesLine."Tax Area Code", SalesLine."Tax Group Code", TaxDetail."Tax Type"::"Sales Tax",
              SalesLine."Line Amount" + LibraryRandom.RandDec(1, 2));

        // Post Sales Invoice.
        DocumentNo := LibrarySales.PostSalesDocument(SalesHeader, true, true);

        // Verify G/L Entry.
        VerifyGLEntry(
          DocumentNo, TaxJurisdiction."Tax Account (Sales)", -Round(SalesLine."Line Amount" * TaxDetail."Tax Below Maximum" / 100));
    end;

    [Test]
    [Scope('OnPrem')]
    procedure SalesInvoiceSalesTaxAbove()
    var
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        TaxDetail: Record "Tax Detail";
        TaxJurisdiction: Record "Tax Jurisdiction";
        DocumentNo: Code[20];
    begin
        // Create Sales Invoice.
        Initialize();
        CreateSalesDoc(SalesHeader, SalesLine, false);

        // Create Posting Setup for Sales Tax.
        SetupSalesTax(
              TaxDetail, TaxJurisdiction, SalesLine."Tax Area Code", SalesLine."Tax Group Code", TaxDetail."Tax Type"::"Sales Tax",
              SalesLine."Line Amount" - LibraryRandom.RandDec(1, 2));

        // Post Sales Invoice.
        DocumentNo := LibrarySales.PostSalesDocument(SalesHeader, true, true);

        // Verify G/L Entry.
        VerifyGLEntry(
          DocumentNo, TaxJurisdiction."Tax Account (Sales)", -Round(TaxDetail."Maximum Amount/Qty." * TaxDetail."Tax Below Maximum" / 100 +
            (SalesLine."Line Amount" - TaxDetail."Maximum Amount/Qty.") * TaxDetail."Tax Above Maximum" / 100));
    end;

    [Test]
    [Scope('OnPrem')]
    procedure SalesInvoiceExciseTaxBelow()
    var
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        TaxDetail: Record "Tax Detail";
        TaxJurisdiction: Record "Tax Jurisdiction";
        DocumentNo: Code[20];
    begin
        // Create Sales Invoice.
        Initialize();
        CreateSalesDoc(SalesHeader, SalesLine, false);

        // Create Posting Setup for Sales Tax.
        SetupSalesTax(
              TaxDetail, TaxJurisdiction, SalesLine."Tax Area Code", SalesLine."Tax Group Code", TaxDetail."Tax Type"::"Excise Tax",
              SalesLine.Quantity + LibraryRandom.RandInt(5));

        // Post Sales Invoice.
        DocumentNo := LibrarySales.PostSalesDocument(SalesHeader, true, true);

        // Verify G/L Entry.
        VerifyGLEntry(DocumentNo, TaxJurisdiction."Tax Account (Sales)", -Round(SalesLine.Quantity * TaxDetail."Tax Below Maximum"));
    end;

    [Test]
    [Scope('OnPrem')]
    procedure SalesInvoiceExciseTaxAbove()
    var
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        TaxDetail: Record "Tax Detail";
        TaxJurisdiction: Record "Tax Jurisdiction";
        DocumentNo: Code[20];
    begin
        // Create Sales Invoice.
        Initialize();
        CreateSalesDoc(SalesHeader, SalesLine, false);

        // Create Posting Setup for Sales Tax.
        SetupSalesTax(
              TaxDetail, TaxJurisdiction, SalesLine."Tax Area Code", SalesLine."Tax Group Code", TaxDetail."Tax Type"::"Excise Tax",
              SalesLine.Quantity - LibraryRandom.RandInt(SalesLine.Quantity));

        // Post Sales Invoice.
        DocumentNo := LibrarySales.PostSalesDocument(SalesHeader, true, true);

        // Verify G/L Entry.
        VerifyGLEntry(
          DocumentNo, TaxJurisdiction."Tax Account (Sales)", -Round(TaxDetail."Maximum Amount/Qty." * TaxDetail."Tax Below Maximum" +
            (SalesLine.Quantity - TaxDetail."Maximum Amount/Qty.") * TaxDetail."Tax Above Maximum"));
    end;

    [Test]
    [Scope('OnPrem')]
    procedure SalesInvoiceSalesTaxBelowReverse()
    var
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        TaxDetail: Record "Tax Detail";
        TaxJurisdiction: Record "Tax Jurisdiction";
        DocumentNo: Code[20];
    begin
        // Create Sales Invoice.
        Initialize();
        CreateSalesDoc(SalesHeader, SalesLine, true);

        // Create Posting Setup for Sales Tax.
        SetupSalesTax(TaxDetail, TaxJurisdiction, SalesLine."Tax Area Code", SalesLine."Tax Group Code", TaxDetail."Tax Type"::"Sales Tax", 2 * SalesLine."Line Amount");

        // Post Sales Invoice.
        DocumentNo := LibrarySales.PostSalesDocument(SalesHeader, true, true);

        // Verify G/L Entry.
        VerifyGLEntry(
          DocumentNo, TaxJurisdiction."Tax Account (Sales)",
          -Round(SalesLine."Line Amount" * TaxDetail."Tax Below Maximum" / (100 + TaxDetail."Tax Below Maximum")));
    end;

    [Test]
    [Scope('OnPrem')]
    procedure SalesInvoiceSalesTaxNoMaxReverse()
    var
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        TaxDetail: Record "Tax Detail";
        TaxJurisdiction: Record "Tax Jurisdiction";
        DocumentNo: Code[20];
    begin
        // Create Sales Invoice.
        Initialize();
        CreateSalesDoc(SalesHeader, SalesLine, true);

        // Create Posting Setup for Sales Tax.
        SetupSalesTax(TaxDetail, TaxJurisdiction, SalesLine."Tax Area Code", SalesLine."Tax Group Code", TaxDetail."Tax Type"::"Sales Tax", 0);

        // Post Sales Invoice.
        DocumentNo := LibrarySales.PostSalesDocument(SalesHeader, true, true);

        // Verify G/L Entry.
        VerifyGLEntry(
          DocumentNo, TaxJurisdiction."Tax Account (Sales)",
          -Round(SalesLine."Line Amount" * TaxDetail."Tax Below Maximum" / (100 + TaxDetail."Tax Below Maximum")));
    end;

    [Test]
    [Scope('OnPrem')]
    procedure SalesInvoiceSalesTaxAboveReverse()
    var
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        TaxDetail: Record "Tax Detail";
        TaxJurisdiction: Record "Tax Jurisdiction";
        DocumentNo: Code[20];
    begin
        // Create Sales Invoice.
        Initialize();
        CreateSalesDoc(SalesHeader, SalesLine, true);

        // Create Posting Setup for Sales Tax.
        SetupSalesTax(
              TaxDetail, TaxJurisdiction, SalesLine."Tax Area Code", SalesLine."Tax Group Code", TaxDetail."Tax Type"::"Sales Tax", 0.5 * SalesLine."Line Amount");

        // Post Sales Invoice.
        DocumentNo := LibrarySales.PostSalesDocument(SalesHeader, true, true);

        // Verify G/L Entry.
        VerifyGLEntry(DocumentNo, TaxJurisdiction."Tax Account (Sales)", -Round(
            (SalesLine."Line Amount" *
             TaxDetail."Tax Above Maximum" -
             TaxDetail."Maximum Amount/Qty." * (TaxDetail."Tax Above Maximum" - TaxDetail."Tax Below Maximum")) /
            (100 + TaxDetail."Tax Above Maximum")));
    end;

    [Test]
    [Scope('OnPrem')]
    procedure PurchInvoicePurchTaxBelow()
    var
        PurchHeader: Record "Purchase Header";
        PurchLine: Record "Purchase Line";
        TaxDetail: Record "Tax Detail";
        TaxJurisdiction: Record "Tax Jurisdiction";
        DocumentNo: Code[20];
    begin
        // Create Purch Invoice.
        Initialize();
        CreatePurchDoc(PurchHeader, PurchLine, false);

        // Create Posting Setup for Purch Tax.
        SetupSalesTax(
              TaxDetail, TaxJurisdiction, PurchLine."Tax Area Code", PurchLine."Tax Group Code", TaxDetail."Tax Type"::"Sales Tax",
              PurchLine."Line Amount" + LibraryRandom.RandDec(1, 2));

        // Post Purch Invoice.
        DocumentNo := LibraryPurchase.PostPurchaseDocument(PurchHeader, true, true);

        // Verify G/L Entry.
        VerifyGLEntry(
          DocumentNo, TaxJurisdiction."Tax Account (Purchases)", Round(PurchLine."Line Amount" * TaxDetail."Tax Below Maximum" / 100));
    end;

    [Test]
    [Scope('OnPrem')]
    procedure PurchInvoicePurchTaxAbove()
    var
        PurchHeader: Record "Purchase Header";
        PurchLine: Record "Purchase Line";
        TaxDetail: Record "Tax Detail";
        TaxJurisdiction: Record "Tax Jurisdiction";
        DocumentNo: Code[20];
    begin
        // Create Purch Invoice.
        Initialize();
        CreatePurchDoc(PurchHeader, PurchLine, false);

        // Create Posting Setup for Purch Tax.
        SetupSalesTax(
              TaxDetail, TaxJurisdiction, PurchLine."Tax Area Code", PurchLine."Tax Group Code", TaxDetail."Tax Type"::"Sales Tax",
              PurchLine."Line Amount" - LibraryRandom.RandDec(1, 2));

        // Post Purch Invoice.
        DocumentNo := LibraryPurchase.PostPurchaseDocument(PurchHeader, true, true);

        // Verify G/L Entry.
        VerifyGLEntry(
          DocumentNo, TaxJurisdiction."Tax Account (Purchases)",
          Round(TaxDetail."Maximum Amount/Qty." * TaxDetail."Tax Below Maximum" / 100 +
            (PurchLine."Line Amount" - TaxDetail."Maximum Amount/Qty.") * TaxDetail."Tax Above Maximum" / 100));
    end;

    [Test]
    [Scope('OnPrem')]
    procedure PurchInvoiceExciseTaxBelow()
    var
        PurchHeader: Record "Purchase Header";
        PurchLine: Record "Purchase Line";
        TaxDetail: Record "Tax Detail";
        TaxJurisdiction: Record "Tax Jurisdiction";
        DocumentNo: Code[20];
    begin
        // Create Purch Invoice.
        Initialize();
        CreatePurchDoc(PurchHeader, PurchLine, false);

        // Create Posting Setup for Purch Tax.
        SetupSalesTax(
              TaxDetail, TaxJurisdiction, PurchLine."Tax Area Code", PurchLine."Tax Group Code", TaxDetail."Tax Type"::"Excise Tax",
              PurchLine.Quantity + LibraryRandom.RandInt(5));

        // Post Purch Invoice.
        DocumentNo := LibraryPurchase.PostPurchaseDocument(PurchHeader, true, true);

        // Verify G/L Entry.
        VerifyGLEntry(DocumentNo, TaxJurisdiction."Tax Account (Purchases)", Round(PurchLine.Quantity * TaxDetail."Tax Below Maximum"));
    end;

    [Test]
    [Scope('OnPrem')]
    procedure PurchInvoiceExciseTaxAbove()
    var
        PurchHeader: Record "Purchase Header";
        PurchLine: Record "Purchase Line";
        TaxDetail: Record "Tax Detail";
        TaxJurisdiction: Record "Tax Jurisdiction";
        DocumentNo: Code[20];
    begin
        // Create Purch Invoice.
        Initialize();
        CreatePurchDoc(PurchHeader, PurchLine, false);

        // Create Posting Setup for Purch Tax.
        SetupSalesTax(
              TaxDetail, TaxJurisdiction, PurchLine."Tax Area Code", PurchLine."Tax Group Code", TaxDetail."Tax Type"::"Excise Tax",
              PurchLine.Quantity - LibraryRandom.RandInt(PurchLine.Quantity));

        // Post Purch Invoice.
        DocumentNo := LibraryPurchase.PostPurchaseDocument(PurchHeader, true, true);

        // Verify G/L Entry.
        VerifyGLEntry(
          DocumentNo, TaxJurisdiction."Tax Account (Purchases)", Round(TaxDetail."Maximum Amount/Qty." * TaxDetail."Tax Below Maximum" +
            (PurchLine.Quantity - TaxDetail."Maximum Amount/Qty.") * TaxDetail."Tax Above Maximum"));
    end;

    [Test]
    [Scope('OnPrem')]
    procedure PurchInvoiceSalesTaxBelowReverse()
    var
        PurchHeader: Record "Purchase Header";
        PurchLine: Record "Purchase Line";
        TaxDetail: Record "Tax Detail";
        TaxJurisdiction: Record "Tax Jurisdiction";
        DocumentNo: Code[20];
    begin
        // Create Sales Invoice.
        Initialize();
        CreatePurchDoc(PurchHeader, PurchLine, true);

        // Create Posting Setup for Sales Tax.
        SetupSalesTax(TaxDetail, TaxJurisdiction, PurchLine."Tax Area Code", PurchLine."Tax Group Code", TaxDetail."Tax Type"::"Sales Tax", 2 * PurchLine."Line Amount");

        // Post Sales Invoice.
        DocumentNo := LibraryPurchase.PostPurchaseDocument(PurchHeader, true, true);

        // Verify G/L Entry.
        VerifyGLEntry(
          DocumentNo, TaxJurisdiction."Tax Account (Purchases)",
          Round(PurchLine."Line Amount" * TaxDetail."Tax Below Maximum" / (100 + TaxDetail."Tax Below Maximum")));
    end;

    [Test]
    [Scope('OnPrem')]
    procedure PurchInvoiceSalesTaxNoMaxReverse()
    var
        PurchHeader: Record "Purchase Header";
        PurchLine: Record "Purchase Line";
        TaxDetail: Record "Tax Detail";
        TaxJurisdiction: Record "Tax Jurisdiction";
        DocumentNo: Code[20];
    begin
        // Create Sales Invoice.
        Initialize();
        CreatePurchDoc(PurchHeader, PurchLine, true);

        // Create Posting Setup for Sales Tax.
        SetupSalesTax(TaxDetail, TaxJurisdiction, PurchLine."Tax Area Code", PurchLine."Tax Group Code", TaxDetail."Tax Type"::"Sales Tax", 0);

        // Post Sales Invoice.
        DocumentNo := LibraryPurchase.PostPurchaseDocument(PurchHeader, true, true);

        // Verify G/L Entry.
        VerifyGLEntry(
          DocumentNo, TaxJurisdiction."Tax Account (Purchases)",
          Round(PurchLine."Line Amount" * TaxDetail."Tax Below Maximum" / (100 + TaxDetail."Tax Below Maximum")));
    end;

    [Test]
    [Scope('OnPrem')]
    procedure PurchInvoiceSalesTaxAboveReverse()
    var
        PurchHeader: Record "Purchase Header";
        PurchLine: Record "Purchase Line";
        TaxDetail: Record "Tax Detail";
        TaxJurisdiction: Record "Tax Jurisdiction";
        DocumentNo: Code[20];
    begin
        // Create Sales Invoice.
        Initialize();
        CreatePurchDoc(PurchHeader, PurchLine, true);

        // Create Posting Setup for Sales Tax.
        SetupSalesTax(
              TaxDetail, TaxJurisdiction, PurchLine."Tax Area Code", PurchLine."Tax Group Code", TaxDetail."Tax Type"::"Sales Tax", 0.5 * PurchLine."Line Amount");

        // Post Sales Invoice.
        DocumentNo := LibraryPurchase.PostPurchaseDocument(PurchHeader, true, true);

        // Verify G/L Entry.
        VerifyGLEntry(
          DocumentNo, TaxJurisdiction."Tax Account (Purchases)",
          Round(
            (PurchLine."Line Amount" *
             TaxDetail."Tax Above Maximum" -
             TaxDetail."Maximum Amount/Qty." * (TaxDetail."Tax Above Maximum" - TaxDetail."Tax Below Maximum")) /
            (100 + TaxDetail."Tax Above Maximum")));
    end;

    [Test]
    [Scope('OnPrem')]
    procedure DefaultAccountsAreSetOnJurisdictionCreation()
    var
        TaxSetup: Record "Tax Setup";
        TaxJurisdiction: Record "Tax Jurisdiction";
    begin
        // [GIVEN] System is set up to use default accounts on jurisdiction creation
        TaxSetup.Get();
        TaxSetup."Tax Account (Sales)" := LibraryERM.CreateGLAccountNo();
        TaxSetup.Modify();

        // [WHEN] A Jurisdiction is created
        TaxJurisdiction.Init();
        TaxJurisdiction.Validate(Code, LibraryUtility.GenerateRandomCode(TaxJurisdiction.FieldNo(Code), DATABASE::"Tax Jurisdiction"));
        TaxJurisdiction.Insert(true);

        // [THEN] The default account is set
        Assert.AreEqual(TaxSetup."Tax Account (Sales)", TaxJurisdiction."Tax Account (Sales)", 'Default Account not set.');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure DefaultTaxDetailLinesAreCreatedOnJurisdictionCreation()
    var
        TaxSetup: Record "Tax Setup";
        TaxJurisdiction: Record "Tax Jurisdiction";
        TaxDetail: Record "Tax Detail";
    begin
        // [GIVEN] System is set up to create default tax detail lines on jurisdiction creation
        TaxSetup.Get();
        TaxSetup."Auto. Create Tax Details" := true;
        TaxSetup."Non-Taxable Tax Group Code" := CreateTaxGroup();
        TaxSetup.Modify();

        // [WHEN] A Jurisdiction is created
        CreateTaxJurisdiction(TaxJurisdiction);

        // [THEN] Two Tax Details are created for that jurisdiction
        TaxDetail.SetRange("Tax Jurisdiction Code", TaxJurisdiction.Code);
        Assert.RecordCount(TaxDetail, 2);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure DefaultTaxDetailLinesAreNotCreatedByDefault()
    var
        TaxSetup: Record "Tax Setup";
        TaxJurisdiction: Record "Tax Jurisdiction";
        TaxDetail: Record "Tax Detail";
    begin
        // [GIVEN] System is not set up to create default tax detail lines on jurisdiction creation
        TaxSetup.Get();
        TaxSetup."Auto. Create Tax Details" := false;
        TaxSetup.Modify();

        // [WHEN] A Jurisdiction is created
        CreateTaxJurisdiction(TaxJurisdiction);

        // [THEN] No Tax Details are created for that jurisdiction
        TaxDetail.SetRange("Tax Jurisdiction Code", TaxJurisdiction.Code);
        Assert.RecordCount(TaxDetail, 0);
    end;

    local procedure Initialize()
    var
        LibraryERMCountryData: Codeunit "Library - ERM Country Data";
    begin
        LibraryTestInitialize.OnTestInitialize(CODEUNIT::"Sales Tax");
        if IsInitialized then
            exit;
        LibraryTestInitialize.OnBeforeTestSuiteInitialize(CODEUNIT::"Sales Tax");
        LibraryERMCountryData.UpdateGeneralPostingSetup();
        LibraryERMCountryData.UpdatePurchasesPayablesSetup();
        IsInitialized := true;
        Commit();
        LibraryTestInitialize.OnAfterTestSuiteInitialize(CODEUNIT::"Sales Tax");
    end;

    local procedure CreateCustomer(TaxLiable: Boolean; InclVAT: Boolean): Code[20]
    var
        Customer: Record Customer;
    begin
        LibrarySales.CreateCustomer(Customer);
        Customer.Validate("Tax Area Code", CreateTaxArea());
        Customer.Validate("Tax Liable", TaxLiable);
        Customer.Validate("Prices Including VAT", InclVAT);
        Customer.Modify(true);
        exit(Customer."No.");
    end;

    local procedure CreateItem(VATProdPostingGroup: Code[20]): Code[20]
    var
        Item: Record Item;
    begin
        LibraryInventory.CreateItem(Item);
        Item.Validate("VAT Prod. Posting Group", VATProdPostingGroup);
        Item.Validate("Tax Group Code", CreateTaxGroup());
        Item.Modify(true);
        exit(Item."No.");
    end;

    local procedure CreatePurchDoc(var PurchHeader: Record "Purchase Header"; var PurchLine: Record "Purchase Line"; InclVAT: Boolean)
    var
        VATPostingSetup: Record "VAT Posting Setup";
    begin
        LibraryPurchase.CreatePurchHeader(PurchHeader, PurchHeader."Document Type"::Invoice, CreateVendor(true, InclVAT));
        CreateVATPostingSetup(VATPostingSetup, PurchHeader."VAT Bus. Posting Group");
        LibraryPurchase.CreatePurchaseLine(
          PurchLine, PurchHeader, PurchLine.Type::Item, CreateItem(VATPostingSetup."VAT Prod. Posting Group"),
          10 + LibraryRandom.RandInt(10));
        PurchLine.Validate("Direct Unit Cost", LibraryRandom.RandDec(100, 2));
        PurchLine.Modify(true);
    end;

    local procedure CreateSalesDoc(var SalesHeader: Record "Sales Header"; var SalesLine: Record "Sales Line"; InclVAT: Boolean)
    var
        VATPostingSetup: Record "VAT Posting Setup";
    begin
        LibrarySales.CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::Invoice, CreateCustomer(true, InclVAT));
        CreateVATPostingSetup(VATPostingSetup, SalesHeader."VAT Bus. Posting Group");
        LibrarySales.CreateSalesLine(
          SalesLine, SalesHeader, SalesLine.Type::Item, CreateItem(VATPostingSetup."VAT Prod. Posting Group"),
          10 + LibraryRandom.RandInt(10));
        SalesLine.Validate("Unit Price", LibraryRandom.RandDec(100, 2));
        SalesLine.Modify(true);
    end;

    local procedure CreateTaxArea(): Code[20]
    var
        TaxArea: Record "Tax Area";
    begin
        TaxArea.Init();
        TaxArea.Validate(Code, LibraryUtility.GenerateRandomCode(TaxArea.FieldNo(Code), DATABASE::"Tax Area"));
        TaxArea.Insert(true);
        exit(TaxArea.Code);
    end;

    local procedure CreateTaxAreaLine(TaxArea: Code[20]; TaxJurisdiction: Code[10])
    var
        TaxAreaLine: Record "Tax Area Line";
    begin
        TaxAreaLine.Init();
        TaxAreaLine.Validate("Tax Area", TaxArea);
        TaxAreaLine.Validate("Tax Jurisdiction Code", TaxJurisdiction);
        TaxAreaLine.Insert(true);
        TaxAreaLine.Validate("Calculation Order", GetNextCalcOrdTaxAreaLine(TaxArea));
        TaxAreaLine.Modify(true);
    end;

    local procedure CreateTaxDetail(var TaxDetail: Record "Tax Detail"; TaxJurisdictionCode: Code[10]; TaxGroupCode: Code[20]; TaxType: Option; EffectiveDate: Date; CalcTaxonTax: Boolean)
    begin
        TaxDetail.Init();
        TaxDetail.Validate("Tax Jurisdiction Code", TaxJurisdictionCode);
        TaxDetail.Validate("Tax Group Code", TaxGroupCode);
        TaxDetail.Validate("Tax Type", TaxType);
        TaxDetail.Validate("Effective Date", EffectiveDate);
        TaxDetail.Insert(true);
        TaxDetail.Validate("Maximum Amount/Qty.", 100 * LibraryRandom.RandDec(100, 2));
        TaxDetail.Validate("Tax Below Maximum", LibraryRandom.RandInt(5));
        TaxDetail.Validate("Tax Above Maximum", LibraryRandom.RandIntInRange(TaxDetail."Tax Below Maximum", 10));
        TaxDetail.Validate("Calculate Tax on Tax", CalcTaxonTax);
        TaxDetail.Modify(true);
    end;

    local procedure CreateTaxGroup(): Code[10]
    var
        TaxGroup: Record "Tax Group";
    begin
        TaxGroup.Init();
        TaxGroup.Validate(Code, LibraryUtility.GenerateRandomCode(TaxGroup.FieldNo(Code), DATABASE::"Tax Group"));
        TaxGroup.Insert(true);
        exit(TaxGroup.Code);
    end;

    local procedure CreateTaxJurisdiction(var TaxJurisdiction: Record "Tax Jurisdiction")
    var
        GLAccount: Record "G/L Account";
    begin
        LibraryERM.CreateGLAccount(GLAccount);
        GLAccount."Income/Balance" := GLAccount."Income/Balance"::"Balance Sheet";
        GLAccount.Modify();
        TaxJurisdiction.Init();
        TaxJurisdiction.Validate(Code, LibraryUtility.GenerateRandomCode(TaxJurisdiction.FieldNo(Code), DATABASE::"Tax Jurisdiction"));
        TaxJurisdiction.Insert(true);
        TaxJurisdiction.Validate("Tax Account (Sales)", GLAccount."No.");
        TaxJurisdiction.Validate("Tax Account (Purchases)", GLAccount."No.");
        TaxJurisdiction.Modify(true);
    end;

    local procedure CreateVATPostingSetup(var VATPostingSetup: Record "VAT Posting Setup"; VATBusPostingGroup: Code[20])
    var
        VATProdPostingGroup: Record "VAT Product Posting Group";
    begin
        LibraryERM.CreateVATProductPostingGroup(VATProdPostingGroup);
        LibraryERM.CreateVATPostingSetup(VATPostingSetup, VATBusPostingGroup, VATProdPostingGroup.Code);
        VATPostingSetup.Validate("VAT Calculation Type", VATPostingSetup."VAT Calculation Type"::"Sales Tax");
        VATPostingSetup.Modify(true);
    end;

    local procedure CreateVendor(TaxLiable: Boolean; InclVAT: Boolean): Code[20]
    var
        Vendor: Record Vendor;
    begin
        LibraryPurchase.CreateVendor(Vendor);
        Vendor.Validate("Tax Area Code", CreateTaxArea());
        Vendor.Validate("Tax Liable", TaxLiable);
        Vendor.Validate("Prices Including VAT", InclVAT);
        Vendor.Modify(true);
        exit(Vendor."No.");
    end;

    local procedure GetNextCalcOrdTaxAreaLine(TaxArea: Code[20]): Integer
    var
        TaxAreaLine: Record "Tax Area Line";
    begin
        TaxAreaLine.SetFilter("Tax Area", TaxArea);
        TaxAreaLine.SetCurrentKey("Tax Area", "Calculation Order");
        TaxAreaLine.FindLast();
        exit(TaxAreaLine."Calculation Order" + 1);
    end;

    local procedure SetupSalesTax(var TaxDetail: Record "Tax Detail"; var TaxJurisdiction: Record "Tax Jurisdiction"; TaxAreaCode: Code[20]; TaxGroupCode: Code[20]; TaxType: Option; MaxAmountQty: Decimal)
    begin
        CreateTaxJurisdiction(TaxJurisdiction);
        CreateTaxAreaLine(TaxAreaCode, TaxJurisdiction.Code);
        CreateTaxDetail(TaxDetail, TaxJurisdiction.Code, TaxGroupCode, TaxType, WorkDate(), false);
        TaxDetail.Validate("Maximum Amount/Qty.", MaxAmountQty);
        if MaxAmountQty = 0 then
            TaxDetail.Validate("Tax Above Maximum", 0);
        TaxDetail.Modify(true);
    end;

    local procedure VerifyGLEntry(DocumentNo: Code[20]; GLAccountNo: Code[20]; Amount: Decimal)
    var
        GLEntry: Record "G/L Entry";
    begin
        GLEntry.SetRange("Document No.", DocumentNo);
        GLEntry.SetRange("G/L Account No.", GLAccountNo);
        GLEntry.FindFirst();
        GLEntry.CalcSums(Amount);
        GLEntry.TestField(Amount, Amount);
    end;
}

