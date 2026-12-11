codeunit 144208 "FatturaPA Unit Tests"
{
    Subtype = Test;
    TestPermissions = NonRestrictive;

    trigger OnRun()
    begin
        // [FEATURE] [FatturaPA] [UT]
    end;

    var
        Assert: Codeunit Assert;
        LibrarySales: Codeunit "Library - Sales";
        LibraryService: Codeunit "Library - Service";
        LibraryERM: Codeunit "Library - ERM";
        LibraryInventory: Codeunit "Library - Inventory";
        LibraryRandom: Codeunit "Library - Random";
        LibraryUtility: Codeunit "Library - Utility";
        LibrarySetupStorage: Codeunit "Library - Setup Storage";
        LibraryITLocalization: Codeunit "Library - IT Localization";
        IsInitialized: Boolean;
        FatturaPATxt: Label 'FATTURAPA', Locked = true;

    [Test]
    procedure FCYConvertsToLCYWhenPrepareDocumentToExport()
    var
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempFatturaHeader: Record "Fattura Header" temporary;
        TempFatturaLine: Record "Fattura Line" temporary;
        FatturaDocHelper: Codeunit "Fattura Doc. Helper";
        RecRef: RecordRef;
    begin
        // [FEAUTURE] [Sales] [FCY]
        // [SCENARIO 308849] All the FCY amounts of the document converts to LCY when runnning CollectDocumentInformation of "Fattura Doc. Helper" codeunit again posted sales invoice

        Initialize();
        CreateSalesInvoiceFCY(SalesHeader, SalesLine);
        SalesInvoiceHeader.Get(LibrarySales.PostSalesDocument(SalesHeader, true, true));
        RecRef.GetTable(SalesInvoiceHeader);
        FatturaDocHelper.InitializeErrorLog(SalesInvoiceHeader);
        FatturaDocHelper.CollectDocumentInformation(TempFatturaHeader, TempFatturaLine, RecRef);
        TempFatturaLine.FindFirst();
        Assert.AreEqual(ExchangeToLCYAmount(SalesHeader, SalesLine."Unit Price"), TempFatturaLine."Unit Price", '');
        Assert.AreEqual(ExchangeToLCYAmount(SalesHeader, SalesLine.Amount), TempFatturaLine.Amount, '');
        Assert.AreEqual(ExchangeToLCYAmount(SalesHeader, SalesLine."Amount Including VAT"), TempFatturaHeader."Total Amount", '');
    end;

    [Test]
    procedure FatturaFileNameGotFiveCharsFromProgressiveNo()
    var
        CompanyInformation: Record "Company Information";
        FatturaDocHelper: Codeunit "Fattura Doc. Helper";
        ProgressiveNo: Code[20];
        BaseString: Text;
        FileNamePrefix: Text;
    begin
        // [SCENARIO 660677] The progressive part of the FatturaPA file name has a maximum of 5 characters

        Initialize();
        CompanyInformation.Get();
        FileNamePrefix := CompanyInformation."Country/Region Code" + CompanyInformation."Fiscal Code" + '_';

        // [WHEN] "Progressive No." has exactly 5 chars
        // [THEN] It is used as is
        ProgressiveNo := CopyStr(LibraryUtility.GenerateRandomNumericText(5), 1, MaxStrLen(ProgressiveNo));
        Assert.AreEqual(FileNamePrefix + ProgressiveNo, FatturaDocHelper.GetFileName(ProgressiveNo), '');

        // [WHEN] "Progressive No." is shorter than 5 chars
        // [THEN] It is left-padded with zeros to 5 chars
        ProgressiveNo := CopyStr(LibraryUtility.GenerateRandomNumericText(LibraryRandom.RandIntInRange(1, 4)), 1, MaxStrLen(ProgressiveNo));
        Assert.AreEqual(
          FileNamePrefix + PadStr('', 5 - StrLen(ProgressiveNo), '0') + ProgressiveNo,
          FatturaDocHelper.GetFileName(ProgressiveNo), '');

        // [WHEN] "Progressive No." is longer than 5 chars
        // [THEN] The last 5 chars are used
        ProgressiveNo := CopyStr(LibraryUtility.GenerateRandomNumericText(LibraryRandom.RandIntInRange(6, 10)), 1, MaxStrLen(ProgressiveNo));
        Assert.AreEqual(
          FileNamePrefix + CopyStr(ProgressiveNo, StrLen(ProgressiveNo) - 4, 5),
          FatturaDocHelper.GetFileName(ProgressiveNo), '');

        // [WHEN] "Progressive No." contains separator chars
        // [THEN] Separators are removed before taking the last 5 chars
        BaseString := CopyStr(ProgressiveNo, StrLen(ProgressiveNo) - 4, 5);
        ProgressiveNo := CopyStr(InsStr(ProgressiveNo, ',?;.:/-_ ', StrLen(ProgressiveNo) - 2), 1, MaxStrLen(ProgressiveNo));
        Assert.AreEqual(FileNamePrefix + BaseString, FatturaDocHelper.GetFileName(ProgressiveNo), '');
    end;

    [Test]
    procedure FatturaFileNameUsesVATRegistrationNoWhenFiscalCodeIsBlank()
    var
        CompanyInformation: Record "Company Information";
        FatturaDocHelper: Codeunit "Fattura Doc. Helper";
        ProgressiveNo: Code[10];
        ExpectedFileName: Text;
    begin
        // [SCENARIO] FatturaPA file name uses VAT Registration No. when company Fiscal Code is blank

        Initialize();

        // [GIVEN] Company Information with blank Fiscal Code and a VAT Registration No.
        CompanyInformation.Get();
        CompanyInformation."Fiscal Code" := '';
        CompanyInformation."VAT Registration No." := CopyStr(LibraryUtility.GenerateRandomNumericText(11), 1, MaxStrLen(CompanyInformation."VAT Registration No."));
        CompanyInformation.Modify();

        // [GIVEN] A FatturaPA progressive number
        ProgressiveNo := CopyStr(LibraryUtility.GenerateRandomNumericText(5), 1, MaxStrLen(ProgressiveNo));

        // [WHEN] The FatturaPA file name is generated
        ExpectedFileName :=
          CompanyInformation."Country/Region Code" + CompanyInformation."VAT Registration No." + '_' + ProgressiveNo;

        // [THEN] VAT Registration No. is used as the transmitter identifier
        Assert.AreEqual(ExpectedFileName, FatturaDocHelper.GetFileName(ProgressiveNo), '');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure MultipleExtendedTextFattuesLines()
    var
        SalesHeader: Record "Sales Header";
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempFatturaHeader: Record "Fattura Header" temporary;
        TempFatturaLine: Record "Fattura Line" temporary;
        FatturaDocHelper: Codeunit "Fattura Doc. Helper";
        RecRef: RecordRef;
    begin
        // [SCENARIO X] Multiple Fattura Line records with "Line Type" = "Extended Text" can be generated

        Initialize();
        CreateSalesDocInvWithMultipleExtTexts(SalesHeader);
        SalesInvoiceHeader.Get(LibrarySales.PostSalesDocument(SalesHeader, true, true));
        RecRef.GetTable(SalesInvoiceHeader);

        FatturaDocHelper.InitializeErrorLog(SalesInvoiceHeader);
        FatturaDocHelper.CollectDocumentInformation(TempFatturaHeader, TempFatturaLine, RecRef);

        TempFatturaLine.SetRange("Line Type", TempFatturaLine."Line Type"::"Extended Text");
        Assert.RecordCount(TempFatturaLine, 2);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure FatturaLineDescriptionGetsResetCorrectly()
    var
        VATPostingSetup: array[2] of Record "VAT Posting Setup";
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        DummyGLAccount: Record "G/L Account";
        TempFatturaLine: Record "Fattura Line" temporary;
        TempFatturaHeader: Record "Fattura Header" temporary;
        SalesInvoiceHeader: Record "Sales Invoice Header";
        Customer: Record Customer;
        FatturaDocHelper: Codeunit "Fattura Doc. Helper";
        RecRef: RecordRef;
        VATRate: array[2] of Decimal;
    begin
        // [SCENARIO 319765] When collecting VAT Fattura Lines for export description gets reset between lines and is blank when expected
        Initialize();

        // [GIVEN] Customer with VAT Business Posting Group
        Customer.Get(CreateCustomerNo());

        // [GIVEN] 2 VAT Posting Setups with the Same VAT Business Posting Group. Different Product Posting Groups: VAT Rate 1 = "10", VAT Rate 2 = "0"
        VATRate[1] := LibraryRandom.RandDec(10, 2);
        CreateTwoVATPostingSetupsWithSameBusPostingGroup(VATPostingSetup, VATRate, Customer."VAT Bus. Posting Group");

        // [GIVEN] Sales Invoice For Customer with 2 lines, 1 line for each Product Posting Group
        CreateFatturaSalesHeader(SalesHeader, SalesHeader."Document Type"::Invoice, Customer."No.");
        LibrarySales.CreateSalesLine(SalesLine, SalesHeader, SalesLine.Type::"G/L Account",
          LibraryERM.CreateGLAccountWithVATPostingSetup(VATPostingSetup[1],
            DummyGLAccount."Gen. Posting Type"::Sale), LibraryRandom.RandInt(10));
        LibrarySales.CreateSalesLine(SalesLine, SalesHeader, SalesLine.Type::"G/L Account",
          LibraryERM.CreateGLAccountWithVATPostingSetup(VATPostingSetup[2],
            DummyGLAccount."Gen. Posting Type"::Sale), LibraryRandom.RandInt(10));

        // [GIVEN] Sales Invoice was posted
        SalesInvoiceHeader.Get(LibrarySales.PostSalesDocument(SalesHeader, true, true));
        RecRef.GetTable(SalesInvoiceHeader);

        // [WHEN] Run CollectDocumentInformation on this invoice
        FatturaDocHelper.InitializeErrorLog(SalesInvoiceHeader);
        FatturaDocHelper.CollectDocumentInformation(TempFatturaHeader, TempFatturaLine, RecRef);

        // [THEN] Fattura VAT Line for VAT Rate 1 has description = "I"
        VerifyVATLineDescription(TempFatturaLine, VATRate[1], 'I');

        // [THEN] Fattura VAT Line for VAT Rate 2 has description Blank
        VerifyVATLineDescription(TempFatturaLine, VATRate[2], '');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure FatturaLineGetItemFunction_NotItem()
    var
        FatturaLine: Record "Fattura Line";
        SalesLine: Record "Sales Line";
        Item: Record Item;
    begin
        // [SCENARIO 406393] Function GetItem of Fattura Line table returns false if Type is not item

        Initialize();
        FatturaLine.Type := Format(SalesLine.Type::"G/L Account");
        Assert.IsFalse(FatturaLine.GetItem(Item), '');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure FatturaLineGetItemFunction_ItemNotFound()
    var
        FatturaLine: Record "Fattura Line";
        SalesLine: Record "Sales Line";
        Item: Record Item;
    begin
        // [SCENARIO 406393] Function GetItem of Fattura Line table returns false if Item is not found

        Initialize();
        FatturaLine.Type := Format(SalesLine.Type::Item);
        Assert.IsFalse(FatturaLine.GetItem(Item), '');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure FatturaLineGetItemFunction_ItemHasBlankGTIN()
    var
        FatturaLine: Record "Fattura Line";
        SalesLine: Record "Sales Line";
        Item: Record Item;
    begin
        // [SCENARIO 406393] Function GetItem of Fattura Line table returns false if Item has blank GTIN

        Initialize();
        LibraryInventory.CreateItem(Item);
        FatturaLine.Type := Format(SalesLine.Type::Item);
        FatturaLine."No." := Item."No.";
        Assert.IsFalse(FatturaLine.GetItem(Item), '');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure FatturaLineGetItemFunction_ItemExistsWithGTIN()
    var
        FatturaLine: Record "Fattura Line";
        SalesLine: Record "Sales Line";
        Item: Record Item;
        LineItem: Record Item;
    begin
        // [SCENARIO 406393] Function GetItem of Fattura Line table returns true if Item has GTIN

        Initialize();
        LibraryInventory.CreateItem(Item);
        Item.GTIN := LibraryUtility.GenerateGUID();
        Item.Modify();
        FatturaLine.Type := Format(SalesLine.Type::Item);
        FatturaLine."No." := Item."No.";
        Assert.IsTrue(FatturaLine.GetItem(LineItem), '');
        LineItem.TestField("No.", Item."No.");
    end;

    [Test]
    [Scope('OnPrem')]
    procedure SalesOrder_EnabledValidate_BlankedPACode_BlankedPmtMethod_ShipOnly()
    var
        SalesHeader: Record "Sales Header";
        SalesShipmentHeader: Record "Sales Shipment Header";
        SalesLine: Record "Sales Line";
    begin
        // [FEATURE] [Sales] [Order]
        // [SCENARIO] FatturaPA validation does not block shipment-only posting
        Initialize();

        // [GIVEN] Sales Setup "Validate Document On Posting" = TRUE
        LibraryITLocalization.SetValidateDocumentOnPostingSales(true, FatturaPATxt);

        // [GIVEN] Sales order with blanked PA Code and blanked Payment Method
        LibrarySales.CreateSalesHeader(
          SalesHeader, SalesHeader."Document Type"::Order, LibraryITLocalization.CreateFatturaCustomerNo(''));
        SalesHeader.Validate("Payment Method Code", '');
        SalesHeader.Validate("Payment Terms Code", LibraryITLocalization.CreateFatturaPaymentTermsCode());
        SalesHeader.Modify(true);
        LibrarySales.CreateSalesLine(
          SalesLine, SalesHeader, SalesLine.Type::Item, LibraryInventory.CreateItemNo(), 1);

        // [WHEN] Post shipment only
        LibrarySales.PostSalesDocument(SalesHeader, true, false);

        // [THEN] Shipment is posted without invoice-only FatturaPA validation
        SalesShipmentHeader.SetRange("Order No.", SalesHeader."No.");
        Assert.RecordIsNotEmpty(SalesShipmentHeader);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ServiceOrder_EnabledValidate_BlankedPACode_BlankedPmtMethod_ShipOnly()
    var
        ServiceHeader: Record "Service Header";
        ServiceItem: Record "Service Item";
        ServiceItemLine: Record "Service Item Line";
        ServiceLine: Record "Service Line";
        ServiceShipmentHeader: Record "Service Shipment Header";
    begin
        // [FEATURE] [Service] [Order]
        // [SCENARIO] FatturaPA validation does not block service shipment-only posting
        Initialize();

        // [GIVEN] Service Setup "Validate Document On Posting" = TRUE
        LibraryITLocalization.SetValidateDocumentOnPostingService(true, FatturaPATxt);

        // [GIVEN] Service order with blanked PA Code and blanked Payment Method
        LibraryService.CreateServiceHeader(
          ServiceHeader, ServiceHeader."Document Type"::Order, LibraryITLocalization.CreateFatturaCustomerNo(''));
        ServiceHeader.Validate("Payment Method Code", '');
        ServiceHeader.Validate("Payment Terms Code", LibraryITLocalization.CreateFatturaPaymentTermsCode());
        ServiceHeader.Modify(true);
        LibraryService.CreateServiceItem(ServiceItem, ServiceHeader."Customer No.");
        LibraryService.CreateServiceItemLine(ServiceItemLine, ServiceHeader, ServiceItem."No.");
        LibraryService.CreateServiceLineWithQuantity(
          ServiceLine, ServiceHeader, ServiceLine.Type::Item, LibraryInventory.CreateItemNo(), 1);
        ServiceLine.Validate("Service Item Line No.", ServiceItemLine."Line No.");
        ServiceLine.Modify(true);

        // [WHEN] Post shipment only
        LibraryService.PostServiceOrder(ServiceHeader, true, false, false);

        // [THEN] Shipment is posted without invoice-only FatturaPA validation
        ServiceShipmentHeader.SetRange("Order No.", ServiceHeader."No.");
        Assert.RecordIsNotEmpty(ServiceShipmentHeader);
    end;

    [Test]
    [HandlerFunctions('MissingServicePaymentMethodErrorMessagesPageHandler')]
    [Scope('OnPrem')]
    procedure ServiceInvoice_EnabledValidate_RejectsMissingPaymentMethod()
    var
        ServiceHeader: Record "Service Header";
    begin
        // [FEATURE] [Service] [Invoice] [FatturaPA]
        // [SCENARIO] The invoice posting flag is not initialized yet when FatturaPA validation runs
        Initialize();
        LibraryITLocalization.SetValidateDocumentOnPostingService(true, FatturaPATxt);
        CreateServiceDocument(ServiceHeader, ServiceHeader."Document Type"::Invoice, LibraryITLocalization.CreateFatturaCustomerNo('1234567'), '');

        // [WHEN] A standalone service invoice is posted without a payment method
        // Pass Invoice = false to exercise standalone document-type validation before Service-Post normalizes the flag.
        asserterror LibraryService.PostServiceOrder(ServiceHeader, true, false, false);

        // [THEN] FatturaPA rejects posting and displays the payment-method diagnostic
        Assert.ExpectedError('');
        Assert.ExpectedErrorCode('Dialog');
    end;

    [Test]
    [HandlerFunctions('MissingServicePaymentMethodErrorMessagesPageHandler')]
    [Scope('OnPrem')]
    procedure ServiceCrMemo_EnabledValidate_RejectsMissingPaymentMethod()
    var
        ServiceHeader: Record "Service Header";
    begin
        // [FEATURE] [Service] [Credit Memo] [FatturaPA]
        // [SCENARIO] Standalone credit memos must be validated before posting
        Initialize();
        LibraryITLocalization.SetValidateDocumentOnPostingService(true, FatturaPATxt);
        CreateServiceDocument(ServiceHeader, ServiceHeader."Document Type"::"Credit Memo", LibraryITLocalization.CreateFatturaCustomerNo('1234567'), '');

        // [WHEN] A standalone service credit memo is posted without a payment method
        // Pass Invoice = false to exercise standalone document-type validation before Service-Post normalizes the flag.
        asserterror LibraryService.PostServiceOrder(ServiceHeader, true, false, false);

        // [THEN] FatturaPA rejects posting and displays the payment-method diagnostic
        Assert.ExpectedError('');
        Assert.ExpectedErrorCode('Dialog');
    end;

    [Test]
    [HandlerFunctions('MissingServicePaymentMethodErrorMessagesPageHandler')]
    [Scope('OnPrem')]
    procedure ServiceOrder_EnabledValidate_InvoiceRejectsMissingPaymentMethod()
    var
        ServiceHeader: Record "Service Header";
        ServiceItem: Record "Service Item";
        ServiceItemLine: Record "Service Item Line";
        ServiceLine: Record "Service Line";
    begin
        // [FEATURE] [Service] [Order] [Invoice] [FatturaPA]
        // [SCENARIO] Order invoicing is validated, unlike shipment-only posting
        Initialize();
        LibraryITLocalization.SetValidateDocumentOnPostingService(true, FatturaPATxt);
        LibraryService.CreateServiceHeader(
          ServiceHeader, ServiceHeader."Document Type"::Order, LibraryITLocalization.CreateFatturaCustomerNo('1234567'));
        ServiceHeader.Validate("Payment Method Code", '');
        ServiceHeader.Validate("Payment Terms Code", LibraryITLocalization.CreateFatturaPaymentTermsCode());
        ServiceHeader.Modify(true);
        LibraryService.CreateServiceItem(ServiceItem, ServiceHeader."Customer No.");
        LibraryService.CreateServiceItemLine(ServiceItemLine, ServiceHeader, ServiceItem."No.");
        LibraryService.CreateServiceLineWithQuantity(
          ServiceLine, ServiceHeader, ServiceLine.Type::Item, LibraryInventory.CreateItemNo(), 1);
        ServiceLine.Validate("Service Item Line No.", ServiceItemLine."Line No.");
        ServiceLine.Modify(true);

        // [WHEN] Service order invoice posting is requested with blank payment method
        asserterror LibraryService.PostServiceOrder(ServiceHeader, true, false, true);

        // [THEN] The invoice is rejected by FatturaPA validation
        Assert.ExpectedError('');
        Assert.ExpectedErrorCode('Dialog');
    end;

    local procedure Initialize()
    begin
        LibrarySetupStorage.Restore();
        if IsInitialized then
            exit;

        LibraryITLocalization.SetupFatturaPA();
        LibrarySetupStorage.Save(DATABASE::"Company Information");
        LibrarySetupStorage.Save(DATABASE::"Sales & Receivables Setup");
        LibrarySetupStorage.Save(DATABASE::"Service Mgt. Setup");
        IsInitialized := true;
    end;

    local procedure CreateServiceDocument(var ServiceHeader: Record "Service Header"; DocumentType: Enum "Service Document Type"; CustomerNo: Code[20]; PaymentMethodCode: Code[10])
    var
        ServiceLine: Record "Service Line";
    begin
        LibraryService.CreateServiceHeader(ServiceHeader, DocumentType, CustomerNo);
        ServiceHeader.Validate("Payment Method Code", PaymentMethodCode);
        ServiceHeader.Validate("Payment Terms Code", LibraryITLocalization.CreateFatturaPaymentTermsCode());
        ServiceHeader.Modify(true);

        LibraryService.CreateServiceLineWithQuantity(
          ServiceLine, ServiceHeader, ServiceLine.Type::"G/L Account", LibraryERM.CreateGLAccountWithSalesSetup(), 1);
        ServiceLine.Validate("Unit Price", LibraryRandom.RandDecInRange(1000, 2000, 2));
        ServiceLine.Modify(true);
    end;

    [PageHandler]
    [Scope('OnPrem')]
    procedure MissingServicePaymentMethodErrorMessagesPageHandler(var ErrorMessages: TestPage "Error Messages")
    var
        ServiceHeader: Record "Service Header";
        PaymentMethodErrorFound: Boolean;
    begin
        if ErrorMessages.First() then
            repeat
                if StrPos(ErrorMessages.Description.Value, ServiceHeader.FieldCaption("Payment Method Code")) > 0 then
                    PaymentMethodErrorFound := true;
            until not ErrorMessages.Next();

        Assert.IsTrue(PaymentMethodErrorFound, 'The FatturaPA payment-method validation message was not shown.');
    end;

    local procedure CreateSalesInvoiceFCY(var SalesHeader: Record "Sales Header"; var SalesLine: Record "Sales Line")
    var
        CustNo: Code[20];
    begin
        CustNo := CreateCustomerNo();
        LibrarySales.CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::Invoice, CustNo);
        SalesHeader.Validate(
          "Payment Terms Code", LibraryITLocalization.CreateFatturaPaymentTermsCode());
        SalesHeader.Validate(
          "Payment Method Code", LibraryITLocalization.CreateFatturaPaymentMethodCode());
        SalesHeader.Validate("Currency Code", LibraryERM.CreateCurrencyWithRandomExchRates());
        SalesHeader.Modify(true);
        LibrarySales.CreateSalesLine(
          SalesLine, SalesHeader, SalesLine.Type::Item, LibraryInventory.CreateItemNo(), LibraryRandom.RandInt(100));
        SalesLine.Validate("Unit Price", LibraryRandom.RandDec(100, 2));
        SalesLine.Modify(true);
    end;

    local procedure CreateSalesDocInvWithMultipleExtTexts(var SalesHeader: Record "Sales Header")
    var
        SalesLine: Record "Sales Line";
        TransferExtendedText: Codeunit "Transfer Extended Text";
        i: Integer;
    begin
        CreateFatturaSalesHeader(SalesHeader, SalesHeader."Document Type"::Invoice, CreateCustomerNo());
        for i := 1 to 2 do begin
            LibrarySales.CreateSalesLine(SalesLine, SalesHeader, SalesLine.Type::Item, CreateItemWithExtendedText(), LibraryRandom.RandInt(100));
            SalesLine.Validate("Unit Price", LibraryRandom.RandDec(100, 2));
            SalesLine.Modify(true);
            TransferExtendedText.SalesCheckIfAnyExtText(SalesLine, true);
            TransferExtendedText.InsertSalesExtText(SalesLine);
        end;
    end;

    local procedure CreateFatturaSalesHeader(var SalesHeader: Record "Sales Header"; DocumentType: Enum "Sales Document Type"; CustomerNo: Code[20])
    begin
        LibrarySales.CreateSalesHeader(SalesHeader, DocumentType, CustomerNo);
        SalesHeader.Validate("Payment Terms Code", LibraryITLocalization.CreateFatturaPaymentTermsCode());
        SalesHeader.Validate("Payment Method Code", LibraryITLocalization.CreateFatturaPaymentMethodCode());
        SalesHeader.Modify(true);
    end;

    local procedure CreateCustomerNo(): Code[20]
    var
        Customer: Record Customer;
    begin
        exit(
          LibraryITLocalization.CreateFatturaCustomerNo(
            CopyStr(LibraryUtility.GenerateRandomCode(Customer.FieldNo("PA Code"), DATABASE::Customer), 1, 6)));
    end;

    local procedure CreateTwoVATPostingSetupsWithSameBusPostingGroup(var VATPostingSetup: array[2] of Record "VAT Posting Setup"; VATRate: array[2] of Decimal; VATBusinessPostingGroup: Code[20])
    var
        i: Integer;
    begin
        for i := 1 to ArrayLen(VATPostingSetup) do begin
            LibraryERM.CreateVATPostingSetupWithAccounts(
              VATPostingSetup[i], VATPostingSetup[i]."VAT Calculation Type"::"Normal VAT", VATRate[i]);
            VATPostingSetup[i].Validate("VAT Bus. Posting Group", VATBusinessPostingGroup);
            VATPostingSetup[i].Insert(true);
        end;
    end;

    local procedure CreateItemWithExtendedText(): Code[20]
    var
        Item: Record Item;
        ExtendedTextHeader: Record "Extended Text Header";
        ExtendedTextLine: Record "Extended Text Line";
    begin
        LibraryInventory.CreateItem(Item);
        Item.Rename(PadStr(Item."No.", MaxStrLen(Item."No."), 'X'));
        LibraryInventory.CreateExtendedTextHeaderItem(ExtendedTextHeader, Item."No.");
        ExtendedTextHeader.Validate("Starting Date", WorkDate());
        ExtendedTextHeader.Validate("Ending Date", WorkDate());
        ExtendedTextHeader.Validate("Sales Invoice", true);
        ExtendedTextHeader.Validate("Sales Credit Memo", true);
        ExtendedTextHeader.Validate("Service Invoice", true);
        ExtendedTextHeader.Validate("Service Credit Memo", true);
        ExtendedTextHeader.Modify(true);
        LibraryInventory.CreateExtendedTextLineItem(ExtendedTextLine, ExtendedTextHeader);
        ExtendedTextLine.Validate(Text, CopyStr(LibraryUtility.GenerateGUID(), 1, MaxStrLen(ExtendedTextLine.Text)));
        ExtendedTextLine.Modify(true);
        exit(Item."No.");
    end;

    local procedure ExchangeToLCYAmount(SalesHeader: Record "Sales Header"; Amount: Decimal): Decimal
    var
        Currency: Record Currency;
        CurrExchRate: Record "Currency Exchange Rate";
    begin
        Currency.Get(SalesHeader."Currency Code");
        Currency.InitRoundingPrecision();
        exit(
          Round(
            CurrExchRate.ExchangeAmtFCYToLCY(
              SalesHeader."Posting Date", SalesHeader."Currency Code",
              Amount, SalesHeader."Currency Factor"),
            Currency."Amount Rounding Precision"));
    end;

    local procedure VerifyVATLineDescription(var TempFatturaLine: Record "Fattura Line" temporary; VATRate: Decimal; DescriptionText: Text[250])
    begin
        TempFatturaLine.SetRange("Line Type", TempFatturaLine."Line Type"::VAT);
        TempFatturaLine.SetRange("VAT %", VATRate);
        TempFatturaLine.FindFirst();
        TempFatturaLine.TestField(Description, DescriptionText);
    end;
}

