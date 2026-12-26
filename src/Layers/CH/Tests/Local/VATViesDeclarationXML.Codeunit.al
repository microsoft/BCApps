codeunit 142077 "VAT - Vies Declaration XML"
{
    // 
    // Test cases for RFH 350070.
    // 
    // 1. Verify exported XML file via 'VAT - Vies Declaration XML' when there are sales, 3rd party sales ans service sales in exported period.
    // 2. Company Name retreived from VAT Report Setup if it is set there
    // 2. Company Name retreived from Company Information if it is not set in VAT Report Setup
    // 
    // Covers Test cases:
    // -----------------------------------------------------------------
    // Test Function Name                                       TFS ID
    // -----------------------------------------------------------------
    // ExportSalesEU3PartyEUServicesVATVIESDeclaration          350070
    // CompanyNameFromVATReportSetup                            118195
    // CompanyNameEmptyVATReportSetup                           118195

    Subtype = Test;
    TestPermissions = Disabled;

    trigger OnRun()
    begin
    end;

    var
        FileMgt: Codeunit "File Management";
        LibraryUtility: Codeunit "Library - Utility";
        LibraryVariableStorage: Codeunit "Library - Variable Storage";
        Assert: Codeunit Assert;
        XMLErr: Label 'XML file does not contains expected value: %1 %2.';
        LibraryRandom: Codeunit "Library - Random";
        LibraryERM: Codeunit "Library - ERM";
        LibrarySales: Codeunit "Library - Sales";
        XMLDOMManagement: Codeunit "XML DOM Management";
        XmlDoc: DotNet XmlDocument;
        XMLHasElementErr: Label 'XML file contains unexpected value: %1 %2.';
        InvalidCompanyNameTok: Label 'Name - LabÔÇÜ';
        ValidCompanyNameTok: Label 'Name - Labe';
        CustomerXmlNodeTok: Label 'KUNDENINFO', Comment = 'KUNDENINFO';
        NormalNoSeriesCodeTok: Label '000000001';
        ZMCountErr: Label 'Each UID must be exported in exactly one ZM entry per type.';
        ZMGoodsXPathTok: Label '//ZM[UID_MS=''%1'' and not(DREIECK) and not(SOLEI)]/SUM_BGL', Locked = true;
        ZM3PartyTradeXPathTok: Label '//ZM[UID_MS=''%1'' and DREIECK]/SUM_BGL', Locked = true;
        ZMServiceXPathTok: Label '//ZM[UID_MS=''%1'' and SOLEI]/SUM_BGL', Locked = true;

    [Test]
    [HandlerFunctions('VATVIESDeclarationXMLRequestPageHandler')]
    [Scope('OnPrem')]
    procedure ExportSalesEU3PartyEUServicesVATVIESDeclaration()
    var
        ExportedFileName: Text;
    begin
        // Purpose of the test is to validate OnPreReport of Report ID 11108 VAT - VIES Declaration XML.

        // Setup.
        Initialize();

        // Exercise.
        ExportSalesEU3PartyVATVIES(NormalNoSeriesCodeTok, ExportedFileName);

        // Verify.
        XMLDOMManagement.LoadXMLDocumentFromFile(ExportedFileName, XmlDoc);
        // TFS ID 340090: DREIECK node should not be exported blank
        Assert.IsTrue(VerifyElementDoesNotExistInXMLDoc('DREIECK', ''), StrSubstNo(XMLHasElementErr, 'DREIECK', ''));
        Assert.IsTrue(VerifyElementInXMLDoc('DREIECK', '1'), StrSubstNo(XMLErr, 'DREIECK', '1'));
        Assert.IsTrue(VerifyElementInXMLDoc('SOLEI', 'J'), StrSubstNo(XMLErr, 'SOLEI', 'J'));
    end;

    [Test]
    [HandlerFunctions('VATVIESDeclarationXMLRequestPageHandler')]
    [Scope('OnPrem')]
    procedure ExportConsolidatesUIDPerTypeAcrossCountriesInLCY()
    begin
        // [SCENARIO 659857] One ZM entry per UID and type with LCY totals when the UID is posted with countries that are not adjacent in the country sorting
        ExportConsolidatesUIDPerTypeAcrossCountries(false);
    end;

    [Test]
    [HandlerFunctions('VATVIESDeclarationXMLRequestPageHandler')]
    [Scope('OnPrem')]
    procedure ExportConsolidatesUIDPerTypeAcrossCountriesInACY()
    begin
        // [SCENARIO 659857] One ZM entry per UID and type with additional reporting currency totals when the UID is posted with countries that are not adjacent in the country sorting
        ExportConsolidatesUIDPerTypeAcrossCountries(true);
    end;

    [Test]
    [HandlerFunctions('VATVIESDeclarationXMLRequestPageHandler')]
    [Scope('OnPrem')]
    procedure ExportRecallWhenUIDTotalsCancelAcrossCountries()
    var
        Customer: Record Customer;
        VATBusinessPostingGroup: Record "VAT Business Posting Group";
        ReportingType: Option "Normal transmission","Recall of an earlier report";
        ExportedFileName: Text;
        VATRegNo: Text[20];
        ReportingDate: Date;
    begin
        // [SCENARIO 659857] The recall marker is exported even when all UID totals cancel out across countries
        Initialize();

        // [GIVEN] UID "X" posted with country "DE" and base 100, and with country "IT" and base -100
        LibrarySales.CreateCustomer(Customer);
        LibraryERM.CreateVATBusinessPostingGroup(VATBusinessPostingGroup);
        ReportingDate := LibraryRandom.RandDate(9);
        VATRegNo := LibraryUtility.GenerateGUID();
        CreateVATEntryWithUID(Customer, ReportingDate, VATBusinessPostingGroup.Code, 'DE', VATRegNo, false, false, -100, -100);
        CreateVATEntryWithUID(Customer, ReportingDate, VATBusinessPostingGroup.Code, 'IT', VATRegNo, false, false, 100, 100);

        // [WHEN] Export VAT - VIES Declaration XML as a recall of an earlier report
        ExportedFileName := FileMgt.ServerTempFileName('xml');
        RunReportVATVIESDeclarationXML(
          ReportingType::"Recall of an earlier report", ExportedFileName, ReportingDate, VATBusinessPostingGroup.Code, NormalNoSeriesCodeTok, false);

        // [THEN] The XML contains the recall marker GESAMTRUECK = "J"
        XMLDOMManagement.LoadXMLDocumentFromFile(ExportedFileName, XmlDoc);
        Assert.IsTrue(VerifyElementInXMLDoc('GESAMTRUECK', 'J'), StrSubstNo(XMLErr, 'GESAMTRUECK', 'J'));
    end;

    [Test]
    [HandlerFunctions('VATVIESDeclarationXMLRequestPageHandler')]
    [Scope('OnPrem')]
    procedure CompanyNameFromVATReportSetup()
    var
        ExportedFileName: Text;
        OldCompanyName: Text[100];
    begin
        // [SCENARIO] Company Name from VAT Report Setup is used in VAT VIES Declaration when it is non-empty
        Initialize();
        // [GIVEN] Invalid Company Name in Company Information
        OldCompanyName := UpdateCompanyInformation(InvalidCompanyNameTok);
        // [GIVEN] Valid Company Name in VAT Report Setup
        UpdateVATReportSetup(ValidCompanyNameTok);
        // [WHEN] XML File generated by VAT VIES Declaration XML report
        ExportSalesEU3PartyVATVIES(NormalNoSeriesCodeTok, ExportedFileName);
        // [THEN] Company name from VAT Report Setup must present in xml file.
        XMLDOMManagement.LoadXMLDocumentFromFile(ExportedFileName, XmlDoc);
        Assert.IsTrue(
          VerifyElementInXMLDoc(CustomerXmlNodeTok, ValidCompanyNameTok),
          StrSubstNo(XMLErr, CustomerXmlNodeTok, ValidCompanyNameTok));

        // Tear down
        UpdateCompanyInformation(OldCompanyName)
    end;

    [Test]
    [HandlerFunctions('VATVIESDeclarationXMLRequestPageHandler')]
    [Scope('OnPrem')]
    procedure CompanyNameEmptyVATReportSetup()
    var
        ExportedFileName: Text;
        OldCompanyName: Text[100];
    begin
        // [SCENARIO] Company Name from Company Information is used in VAT VIES Declaration when it is empty in VAT Report Setup
        Initialize();
        // [GIVEN] Valid Company Name in Company Information
        OldCompanyName := UpdateCompanyInformation(ValidCompanyNameTok);
        // [GIVEN] Empty Company Name in VAT Report Setup
        UpdateVATReportSetup('');
        // [WHEN] XML File generated by VAT VIES Declaration XML report
        ExportSalesEU3PartyVATVIES(NormalNoSeriesCodeTok, ExportedFileName);
        // [THEN] Company name from VAT Report Setup must present in xml file.
        XMLDOMManagement.LoadXMLDocumentFromFile(ExportedFileName, XmlDoc);
        Assert.IsTrue(
          VerifyElementInXMLDoc(CustomerXmlNodeTok, ValidCompanyNameTok),
          StrSubstNo(XMLErr, CustomerXmlNodeTok, ValidCompanyNameTok));

        // Tear down
        UpdateCompanyInformation(OldCompanyName)
    end;

    [Test]
    [HandlerFunctions('VATVIESDeclarationXMLRequestPageHandler')]
    [Scope('OnPrem')]
    procedure ExportSalesEU3PartyVATVIESShortNoSeries()
    var
        ExportedFileName: Text;
    begin
        // Purpose of the test is to validate OnPreReport of Report ID 11108 VAT - VIES Declaration XML.

        // Setup.
        Initialize();

        // Exercise.
        asserterror ExportSalesEU3PartyVATVIES('0000001', ExportedFileName);

        // Validate.
        Assert.ExpectedError('9');
    end;

    [Test]
    [HandlerFunctions('VATVIESDeclarationXMLRequestPageHandler')]
    [Scope('OnPrem')]
    procedure ExportSalesEU3PartyVATVIESInvalidNoSeries()
    var
        ExportedFileName: Text;
    begin
        // Purpose of the test is to validate OnPreReport of Report ID 11108 VAT - VIES Declaration XML.

        // Setup.
        Initialize();

        // Exercise.
        asserterror ExportSalesEU3PartyVATVIES('Z00000001', ExportedFileName);

        // Validate.
        Assert.IsTrue(StrPos(GetLastErrorText, '9') = 0, 'The error message is not the expected one');
    end;

    local procedure RunReportVATVIESDeclarationXML(ReportingType: Option "Normal transmission","Recall of an earlier report"; XMLFileName: Text; ReportingDate: Date; VATBusPostingGroup: Code[20]; NoSeriesCode: Code[20]; AmountsInReportCurrency: Boolean)
    var
        VATVIESDeclarationXML: Report "VAT - VIES Declaration XML";
        RecallReportingDate: Date;
    begin
        if ReportingType = ReportingType::"Recall of an earlier report" then
            RecallReportingDate := ReportingDate;

        // Enqueue Required inside VATVIESDeclarationXMLRequestPageHandler.
        LibraryVariableStorage.Enqueue(ReportingType);
        LibraryVariableStorage.Enqueue(ReportingDate);
        LibraryVariableStorage.Enqueue(CreateNoSeries(NoSeriesCode));
        LibraryVariableStorage.Enqueue(VATBusPostingGroup);
        LibraryVariableStorage.Enqueue(RecallReportingDate);
        LibraryVariableStorage.Enqueue(AmountsInReportCurrency);
        Commit();

        VATVIESDeclarationXML.SetFileName(XMLFileName);
        VATVIESDeclarationXML.Run();
    end;

    local procedure Initialize()
    begin
        LibraryVariableStorage.Clear();
    end;

    local procedure CreateCustomerVATEntries(var Customer: Record Customer; var ReportingDate: Date)
    begin
        FindCustomer(Customer);
        ReportingDate := LibraryRandom.RandDate(9);
        CreateVATEntry(Customer, ReportingDate, false, false);
        CreateVATEntry(Customer, ReportingDate, false, true);
        CreateVATEntry(Customer, ReportingDate, true, false);
    end;

    local procedure CreateVATEntry(Customer: Record Customer; PostingDate: Date; EU3Party: Boolean; EUService: Boolean)
    var
        VATEntry: Record "VAT Entry";
        EntryNo: BigInteger;
    begin
        VATEntry.FindLast();
        EntryNo := VATEntry."Entry No.";
        VATEntry.Init();
        VATEntry."Entry No." := EntryNo + 1;
        VATEntry."Posting Date" := PostingDate;
        VATEntry."VAT Reporting Date" := PostingDate;
        VATEntry."Document No." := Format(VATEntry."Entry No.");
        VATEntry."Document Type" := VATEntry."Document Type"::Invoice;
        VATEntry.Type := VATEntry.Type::Sale;
        VATEntry.Validate("Bill-to/Pay-to No.", Customer."No.");
        VATEntry."VAT Bus. Posting Group" := Customer."VAT Bus. Posting Group";
        VATEntry."EU 3-Party Trade" := EU3Party;
        VATEntry."EU Service" := EUService;
        VATEntry.Amount := -LibraryRandom.RandDecInRange(10, 1000, 2);
        VATEntry.Base := -LibraryRandom.RandDecInRange(10, 1000, 2);
        VATEntry.Insert();
    end;

    local procedure CreateVATEntryWithUID(Customer: Record Customer; PostingDate: Date; VATBusPostingGroup: Code[20]; CountryRegionCode: Code[10]; VATRegistrationNo: Text[20]; EU3Party: Boolean; EUService: Boolean; BaseAmount: Decimal; ACYBaseAmount: Decimal)
    var
        VATEntry: Record "VAT Entry";
    begin
        CreateVATEntry(Customer, PostingDate, EU3Party, EUService);
        VATEntry.FindLast();
        VATEntry."VAT Bus. Posting Group" := VATBusPostingGroup;
        VATEntry."Country/Region Code" := CountryRegionCode;
        VATEntry."VAT Registration No." := VATRegistrationNo;
        VATEntry.Base := BaseAmount;
        VATEntry."Additional-Currency Base" := ACYBaseAmount;
        VATEntry.Modify();
    end;

    local procedure ExportConsolidatesUIDPerTypeAcrossCountries(AmountsInReportCurrency: Boolean)
    var
        Customer: Record Customer;
        VATBusinessPostingGroup: Record "VAT Business Posting Group";
        ReportingType: Option "Normal transmission","Recall of an earlier report";
        ExportedFileName: Text;
        FirstVATRegNo: Text[20];
        SecondVATRegNo: Text[20];
        ReportingDate: Date;
    begin
        Initialize();

        // [GIVEN] UID "X" posted with countries "DE" and "IT" as goods (100 + 200), triangular trade (30 + 40) and services (60 + 70); additional reporting currency bases are ten times higher
        LibrarySales.CreateCustomer(Customer);
        LibraryERM.CreateVATBusinessPostingGroup(VATBusinessPostingGroup);
        ReportingDate := LibraryRandom.RandDate(9);
        FirstVATRegNo := LibraryUtility.GenerateGUID();
        SecondVATRegNo := LibraryUtility.GenerateGUID();
        CreateVATEntryWithUID(Customer, ReportingDate, VATBusinessPostingGroup.Code, 'DE', FirstVATRegNo, false, false, -100, -1000);
        CreateVATEntryWithUID(Customer, ReportingDate, VATBusinessPostingGroup.Code, 'IT', FirstVATRegNo, false, false, -200, -2000);
        CreateVATEntryWithUID(Customer, ReportingDate, VATBusinessPostingGroup.Code, 'DE', FirstVATRegNo, true, false, -30, -300);
        CreateVATEntryWithUID(Customer, ReportingDate, VATBusinessPostingGroup.Code, 'IT', FirstVATRegNo, true, false, -40, -400);
        CreateVATEntryWithUID(Customer, ReportingDate, VATBusinessPostingGroup.Code, 'DE', FirstVATRegNo, false, true, -60, -600);
        CreateVATEntryWithUID(Customer, ReportingDate, VATBusinessPostingGroup.Code, 'IT', FirstVATRegNo, false, true, -70, -700);
        // [GIVEN] UID "Y" posted with country "FR", which lies between "DE" and "IT" in the country sorting
        CreateVATEntryWithUID(Customer, ReportingDate, VATBusinessPostingGroup.Code, 'FR', SecondVATRegNo, false, false, -50, -500);
        // [GIVEN] UID "X" posted in another VAT Bus. Posting Group, which is excluded by the report filter
        CreateVATEntryWithUID(Customer, ReportingDate, Customer."VAT Bus. Posting Group", 'DE', FirstVATRegNo, false, false, -900, -9000);

        // [WHEN] Export VAT - VIES Declaration XML for the new VAT Bus. Posting Group
        ExportedFileName := FileMgt.ServerTempFileName('xml');
        RunReportVATVIESDeclarationXML(
          ReportingType::"Normal transmission", ExportedFileName, ReportingDate, VATBusinessPostingGroup.Code, NormalNoSeriesCodeTok, AmountsInReportCurrency);

        // [THEN] Four ZM entries: "X" goods 300, "X" triangular trade 70, "X" services 130 and "Y" goods 50 (ten times higher in additional reporting currency)
        XMLDOMManagement.LoadXMLDocumentFromFile(ExportedFileName, XmlDoc);
        Assert.AreEqual(4, XmlDoc.GetElementsByTagName('ZM').Count(), ZMCountErr);
        if AmountsInReportCurrency then begin
            VerifyZMEntry(ZMGoodsXPathTok, FirstVATRegNo, '3000');
            VerifyZMEntry(ZM3PartyTradeXPathTok, FirstVATRegNo, '700');
            VerifyZMEntry(ZMServiceXPathTok, FirstVATRegNo, '1300');
            VerifyZMEntry(ZMGoodsXPathTok, SecondVATRegNo, '500');
        end else begin
            VerifyZMEntry(ZMGoodsXPathTok, FirstVATRegNo, '300');
            VerifyZMEntry(ZM3PartyTradeXPathTok, FirstVATRegNo, '70');
            VerifyZMEntry(ZMServiceXPathTok, FirstVATRegNo, '130');
            VerifyZMEntry(ZMGoodsXPathTok, SecondVATRegNo, '50');
        end;
    end;

    local procedure CreateNoSeries(StartingNo: Code[20]): Code[20]
    var
        NoSeries: Record "No. Series";
        NoSeriesLine: Record "No. Series Line";
    begin
        NoSeries.Code :=
          LibraryUtility.GenerateRandomCode(NoSeries.FieldNo(Code), DATABASE::"No. Series");
        NoSeries.Insert();
        NoSeriesLine."Series Code" := NoSeries.Code;
        NoSeriesLine."Starting No." := StartingNo;
        NoSeriesLine.Insert();
        exit(NoSeriesLine."Series Code");
    end;

    local procedure ExportSalesEU3PartyVATVIES(NoSeriesCode: Code[20]; var ExportedFileName: Text)
    var
        Customer: Record Customer;
        ReportingType: Option "Normal transmission","Recall of an earlier report";
        ReportingDate: Date;
    begin
        CreateCustomerVATEntries(Customer, ReportingDate);
        ExportedFileName := FileMgt.ServerTempFileName('xml');
        RunReportVATVIESDeclarationXML(
          ReportingType::"Normal transmission", ExportedFileName,
          ReportingDate, Customer."VAT Bus. Posting Group",
          NoSeriesCode, false);
    end;

    local procedure FindCustomer(var Customer: Record Customer)
    begin
        Customer.SetFilter("VAT Bus. Posting Group", '<>%1', '');
        Customer.SetFilter("VAT Registration No.", '<>%1', '');
        Customer.FindFirst();
    end;

    local procedure UpdateCompanyInformation(CompanyName: Text[100]) OldCompanyName: Text[100]
    var
        CompanyInformation: Record "Company Information";
    begin
        CompanyInformation.Get();
        OldCompanyName := CompanyInformation.Name;
        CompanyInformation.Validate(Name, CompanyName);
        CompanyInformation.Modify();
    end;

    local procedure UpdateVATReportSetup(CompanyName: Text[100])
    var
        VATReportSetup: Record "VAT Report Setup";
    begin
        VATReportSetup.Get();
        VATReportSetup.Validate("Company Name", CompanyName);
        VATReportSetup.Modify();
    end;

    local procedure VerifyZMEntry(XPathTemplate: Text; VATRegistrationNo: Text; ExpectedAmount: Text)
    var
        XmlNode: DotNet XmlNode;
    begin
        XmlNode := XmlDoc.SelectSingleNode(StrSubstNo(XPathTemplate, VATRegistrationNo));
        Assert.IsFalse(IsNull(XmlNode), StrSubstNo(XMLErr, 'UID_MS', VATRegistrationNo));
        Assert.AreEqual(ExpectedAmount, XmlNode.InnerText, StrSubstNo(XMLErr, 'SUM_BGL', ExpectedAmount));
    end;

    local procedure VerifyElementInXMLDoc(ElementName: Text; ExpectedValue: Text): Boolean
    begin
        exit(VerifyElementExistanceInXMLDoc(ElementName, ExpectedValue, true));
    end;

    local procedure VerifyElementDoesNotExistInXMLDoc(ElementName: Text; ExpectedValue: Text): Boolean
    begin
        exit(VerifyElementExistanceInXMLDoc(ElementName, ExpectedValue, false));
    end;

    local procedure VerifyElementExistanceInXMLDoc(ElementName: Text; ExpectedValue: Text; Exists: Boolean): Boolean
    var
        XmlNodeList: DotNet XmlNodeList;
        XmlNode: DotNet XmlNode;
        ElementText: Text;
        ListCount: Integer;
        Counter: Integer;
    begin
        XmlNodeList := XmlDoc.GetElementsByTagName(ElementName);
        ListCount := XmlNodeList.Count();
        for Counter := 0 to ListCount - 1 do begin
            XmlNode := XmlNodeList.Item(Counter);
            ElementText := XmlNode.InnerText;
            if ElementText = ExpectedValue then
                exit(Exists);
        end;
        exit(not Exists);
    end;

    [RequestPageHandler]
    [Scope('OnPrem')]
    procedure VATVIESDeclarationXMLRequestPageHandler(var VATVIESDeclarationXML: TestRequestPage "VAT - VIES Declaration XML")
    var
        ReportingTypeVar: Variant;
        ReportingDateVar: Variant;
        NoSeriesVar: Variant;
        VATBusPostingGroupVar: Variant;
    begin
        LibraryVariableStorage.Dequeue(ReportingTypeVar);
        LibraryVariableStorage.Dequeue(ReportingDateVar);
        LibraryVariableStorage.Dequeue(NoSeriesVar);
        LibraryVariableStorage.Dequeue(VATBusPostingGroupVar);
        VATVIESDeclarationXML.ReportingType.SetValue(ReportingTypeVar);
        VATVIESDeclarationXML.RepPeriodFrom.SetValue(ReportingDateVar);
        // Starting Date
        VATVIESDeclarationXML.RepPeriodTo.SetValue(ReportingDateVar);
        // Ending Date
        VATVIESDeclarationXML.NoSeries.SetValue(NoSeriesVar);
        VATVIESDeclarationXML."VAT Entry".SetFilter("VAT Bus. Posting Group", VATBusPostingGroupVar);
        VATVIESDeclarationXML.ReportingDate.SetValue(LibraryVariableStorage.DequeueDate());
        VATVIESDeclarationXML.AmountsInReportCurrency.SetValue(LibraryVariableStorage.DequeueBoolean());
        VATVIESDeclarationXML.SaveAsXml(FileMgt.ServerTempFileName('xml'), FileMgt.ServerTempFileName('xml'));
    end;
}

