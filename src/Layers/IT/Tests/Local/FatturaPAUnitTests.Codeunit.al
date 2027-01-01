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
        InvalidCompanyContactMsg: Label 'The %1 in Company Information must contain 5 to 12 Basic Latin characters after removing hyphens. The value will be omitted from the FatturaPA electronic invoice unless corrected.', Comment = '%1 = Company Information field caption';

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
    procedure ValidCompanyContactsDoNotLogWarnings()
    begin
        // [FEATURE] [FatturaPA] [Validation]
        // [SCENARIO] Valid and normalized company contact values do not produce warnings.
        VerifyCompanyContactWarnings('12345', '123-456-789-012', false, false);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure BlankCompanyContactsDoNotLogWarnings()
    begin
        // [FEATURE] [FatturaPA] [Validation]
        // [SCENARIO] Optional blank company contact values do not produce warnings.
        VerifyCompanyContactWarnings('', '', false, false);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure InvalidCompanyContactLengthsLogWarnings()
    begin
        // [FEATURE] [FatturaPA] [Validation]
        // [SCENARIO] Invalid contact lengths produce two field-specific warnings without errors.
        VerifyCompanyContactWarnings('1234', '1234567890123', true, true);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure InvalidNormalizedCompanyContactsLogWarnings()
    begin
        // [FEATURE] [FatturaPA] [Validation]
        // [SCENARIO] Hyphen-only and non-Basic-Latin contact values produce field-specific warnings.
        VerifyCompanyContactWarnings('-----', '12345é', true, true);
    end;

    [Test]
    [HandlerFunctions('CompanyContactWarningsPageHandler')]
    [Scope('OnPrem')]
    procedure SalesInvoicePostsWithCompanyContactWarnings()
    var
        SalesHeader: Record "Sales Header";
        SalesInvoiceHeader: Record "Sales Invoice Header";
    begin
        // [FEATURE] [Sales] [Invoice] [FatturaPA]
        // [SCENARIO] Invalid optional contact details are shown as warnings and do not prevent sales invoice posting.
        Initialize();

        // [GIVEN] Enabled posting validation and invalid company contacts on an otherwise valid sales invoice.
        LibraryITLocalization.SetValidateDocumentOnPostingSales(true, FatturaPATxt);
        SetCompanyContacts('1234', '1234567890123');
        CreateContactTestSalesInvoice(SalesHeader);

        // [WHEN] Post the invoice.
        SalesInvoiceHeader.Get(LibrarySales.PostSalesDocument(SalesHeader, true, true));

        // [THEN] The invoice is posted and the handler verifies both warning messages.
        Assert.AreEqual(SalesHeader."Sell-to Customer No.", SalesInvoiceHeader."Sell-to Customer No.", SalesInvoiceHeader.FieldCaption("Sell-to Customer No."));
    end;

    [Test]
    [HandlerFunctions('CompanyContactWarningsPageHandler')]
    [Scope('OnPrem')]
    procedure ServiceInvoicePostsWithCompanyContactWarnings()
    var
        ServiceHeader: Record "Service Header";
        ServiceInvoiceHeader: Record "Service Invoice Header";
    begin
        // [FEATURE] [Service] [Invoice] [FatturaPA]
        // [SCENARIO] Invalid optional contact details are shown as warnings and do not prevent service invoice posting.
        Initialize();

        // [GIVEN] Enabled posting validation and invalid company contacts on an otherwise valid service invoice.
        LibraryITLocalization.SetValidateDocumentOnPostingService(true, FatturaPATxt);
        SetCompanyContacts('1234', '1234567890123');
        CreateContactTestServiceInvoice(ServiceHeader);

        // [WHEN] Post the invoice.
        LibraryService.PostServiceOrder(ServiceHeader, true, false, true);

        // [THEN] The invoice is posted and the handler verifies both warning messages.
        ServiceInvoiceHeader.SetRange("Customer No.", ServiceHeader."Customer No.");
        ServiceInvoiceHeader.SetRange("Pre-Assigned No.", ServiceHeader."No.");
        Assert.RecordIsNotEmpty(ServiceInvoiceHeader);
    end;

    [Test]
    [HandlerFunctions('CompanyContactWarningsAndCAPErrorPageHandler')]
    [Scope('OnPrem')]
    procedure SalesInvoiceRejectsCAPErrorDespiteContactWarnings()
    var
        CompanyInformation: Record "Company Information";
        SalesHeader: Record "Sales Header";
    begin
        // [FEATURE] [Sales] [Invoice] [FatturaPA]
        // [SCENARIO] Warning presentation does not weaken existing blocking validation errors.
        Initialize();

        // [GIVEN] Enabled posting validation and invalid contacts plus a malformed company CAP.
        LibraryITLocalization.SetValidateDocumentOnPostingSales(true, FatturaPATxt);
        SetCompanyContacts('1234', '1234567890123');
        CompanyInformation.Get();
        CompanyInformation."Post Code" := '1234';
        CompanyInformation.Modify();
        CreateContactTestSalesInvoice(SalesHeader);

        // [WHEN] Attempt to post the invoice.
        asserterror LibrarySales.PostSalesDocument(SalesHeader, true, true);

        // [THEN] Posting is blocked and the handler verifies the CAP error and both warnings.
        Assert.ExpectedError('');
        Assert.ExpectedErrorCode('Dialog');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure SalesInvoicePostsWithoutContactWarningsWhenValidationDisabled()
    var
        SalesHeader: Record "Sales Header";
        SalesInvoiceHeader: Record "Sales Invoice Header";
    begin
        // [FEATURE] [Sales] [Invoice] [FatturaPA]
        // [SCENARIO] Contact warnings respect the existing posting validation setting.
        Initialize();

        // [GIVEN] Disabled posting validation and invalid optional company contact values.
        LibraryITLocalization.SetValidateDocumentOnPostingSales(false, FatturaPATxt);
        SetCompanyContacts('1234', '1234567890123');
        CreateContactTestSalesInvoice(SalesHeader);

        // [WHEN] Post the invoice.
        SalesInvoiceHeader.Get(LibrarySales.PostSalesDocument(SalesHeader, true, true));

        // [THEN] Posting succeeds without invoking a warning page handler.
        Assert.AreEqual(SalesHeader."Sell-to Customer No.", SalesInvoiceHeader."Sell-to Customer No.", SalesInvoiceHeader.FieldCaption("Sell-to Customer No."));
    end;

    local procedure VerifyCompanyContactWarnings(PhoneNo: Text[30]; FaxNo: Text[30]; ExpectPhoneWarning: Boolean; ExpectFaxWarning: Boolean)
    var
        CompanyInformation: Record "Company Information";
        SalesHeader: Record "Sales Header";
        TempErrorMessage: Record "Error Message" temporary;
        FatturaDocHelper: Codeunit "Fattura Doc. Helper";
        HeaderRecRef: RecordRef;
        ExpectedWarningCount: Integer;
    begin
        Initialize();

        // [GIVEN] A valid sales header and explicitly configured company contacts.
        SetCompanyContacts(PhoneNo, FaxNo);
        CreateFatturaSalesHeader(SalesHeader, SalesHeader."Document Type"::Invoice, CreateCustomerNo());
        CompanyInformation.Get();

        // [WHEN] Run the shared FatturaPA validation.
        HeaderRecRef.GetTable(SalesHeader);
        FatturaDocHelper.CheckMandatoryFields(HeaderRecRef, TempErrorMessage);

        // [THEN] Only the expected field-specific warnings are logged, and there are no blocking errors.
        Assert.IsFalse(TempErrorMessage.HasErrors(false), 'Optional contact details must not cause blocking errors.');
        if ExpectPhoneWarning then
            ExpectedWarningCount += 1;
        if ExpectFaxWarning then
            ExpectedWarningCount += 1;
        Assert.AreEqual(ExpectedWarningCount, TempErrorMessage.ErrorMessageCount(TempErrorMessage."Message Type"::Warning), 'Unexpected FatturaPA warning count.');
        Assert.AreEqual(ExpectPhoneWarning, TempErrorMessage.FindRecord(
            CompanyInformation.RecordId(), CompanyInformation.FieldNo("Phone No."), TempErrorMessage."Message Type"::Warning,
            StrSubstNo(InvalidCompanyContactMsg, CompanyInformation.FieldCaption("Phone No."))) <> 0, 'Unexpected company telephone warning.');
        Assert.AreEqual(ExpectFaxWarning, TempErrorMessage.FindRecord(
            CompanyInformation.RecordId(), CompanyInformation.FieldNo("Fax No."), TempErrorMessage."Message Type"::Warning,
            StrSubstNo(InvalidCompanyContactMsg, CompanyInformation.FieldCaption("Fax No."))) <> 0, 'Unexpected company fax warning.');
    end;

    local procedure SetCompanyContacts(PhoneNo: Text[30]; FaxNo: Text[30])
    var
        CompanyInformation: Record "Company Information";
    begin
        CompanyInformation.Get();
        CompanyInformation."Phone No." := PhoneNo;
        CompanyInformation."Fax No." := FaxNo;
        CompanyInformation.Modify();
    end;

    local procedure CreateContactTestSalesInvoice(var SalesHeader: Record "Sales Header")
    var
        SalesLine: Record "Sales Line";
    begin
        CreateFatturaSalesHeader(SalesHeader, SalesHeader."Document Type"::Invoice, CreateCustomerNo());
        LibrarySales.CreateSalesLine(SalesLine, SalesHeader, SalesLine.Type::"G/L Account", LibraryERM.CreateGLAccountWithSalesSetup(), 1);
        SalesLine.Validate("Unit Price", LibraryRandom.RandDecInRange(1000, 2000, 2));
        SalesLine.Modify(true);
    end;

    local procedure CreateContactTestServiceInvoice(var ServiceHeader: Record "Service Header")
    var
        ServiceLine: Record "Service Line";
    begin
        LibraryService.CreateServiceHeader(ServiceHeader, ServiceHeader."Document Type"::Invoice, CreateCustomerNo());
        ServiceHeader.Validate("Payment Method Code", LibraryITLocalization.CreateFatturaPaymentMethodCode());
        ServiceHeader.Validate("Payment Terms Code", LibraryITLocalization.CreateFatturaPaymentTermsCode());
        ServiceHeader.Modify(true);
        LibraryService.CreateServiceLineWithQuantity(
            ServiceLine, ServiceHeader, ServiceLine.Type::"G/L Account", LibraryERM.CreateGLAccountWithSalesSetup(), 1);
        ServiceLine.Validate("Unit Price", LibraryRandom.RandDecInRange(1000, 2000, 2));
        ServiceLine.Modify(true);
    end;

    [PageHandler]
    [Scope('OnPrem')]
    procedure CompanyContactWarningsPageHandler(var ErrorMessages: TestPage "Error Messages")
    begin
        VerifyContactMessagesPage(ErrorMessages, false);
    end;

    [PageHandler]
    [Scope('OnPrem')]
    procedure CompanyContactWarningsAndCAPErrorPageHandler(var ErrorMessages: TestPage "Error Messages")
    begin
        VerifyContactMessagesPage(ErrorMessages, true);
    end;

    local procedure VerifyContactMessagesPage(var ErrorMessages: TestPage "Error Messages"; ExpectCAPError: Boolean)
    var
        CompanyInformation: Record "Company Information";
        PhoneWarningFound: Boolean;
        FaxWarningFound: Boolean;
        CAPErrorFound: Boolean;
    begin
        if ErrorMessages.First() then
            repeat
                case ErrorMessages.Description.Value of
                    StrSubstNo(InvalidCompanyContactMsg, CompanyInformation.FieldCaption("Phone No.")):
                        PhoneWarningFound := true;
                    StrSubstNo(InvalidCompanyContactMsg, CompanyInformation.FieldCaption("Fax No.")):
                        FaxWarningFound := true;
                    'The Post Code must contain exactly five numeric characters for FatturaPA.':
                        CAPErrorFound := true;
                end;
            until not ErrorMessages.Next();

        Assert.IsTrue(PhoneWarningFound, 'The company telephone warning was not shown.');
        Assert.IsTrue(FaxWarningFound, 'The company fax warning was not shown.');
        Assert.AreEqual(ExpectCAPError, CAPErrorFound, 'Unexpected company CAP validation error.');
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

