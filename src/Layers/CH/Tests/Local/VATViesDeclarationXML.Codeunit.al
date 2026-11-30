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
        XMLDOMManagement: Codeunit "XML DOM Management";
        XmlDoc: DotNet XmlDocument;
        XMLHasElementErr: Label 'XML file contains unexpected value: %1 %2.';
        InvalidCompanyNameTok: Label 'Name - LabÔÇÜ';
        ValidCompanyNameTok: Label 'Name - Labe';
        CustomerXmlNodeTok: Label 'KUNDENINFO', Comment = 'KUNDENINFO';
        NormalNoSeriesCodeTok: Label '000000001';
        ZMCountErr: Label 'Each UID must be exported in exactly one ZM entry.';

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
    procedure ExportConsolidatesUIDPostedWithDifferentCountries()
    var
        Customer: Record Customer;
        VATBusinessPostingGroup: Record "VAT Business Posting Group";
        ReportingType: Option "Normal transmission","Recall of an earlier report";
        ExportedFileName: Text;
        FirstVATRegNo: Text[20];
        SecondVATRegNo: Text[20];
        ReportingDate: Date;
    begin
        // [SCENARIO 659857] One ZM entry per UID is exported when the UID is posted with countries that are not adjacent in the country sorting
        Initialize();

        // [GIVEN] VAT entries: UID "X" with country "DE" and base 100, UID "Y" with country "FR" and base 50, UID "X" with country "IT" and base 200
        FindCustomer(Customer);
        LibraryERM.CreateVATBusinessPostingGroup(VATBusinessPostingGroup);
        ReportingDate := LibraryRandom.RandDate(9);
        FirstVATRegNo := LibraryUtility.GenerateGUID();
        SecondVATRegNo := LibraryUtility.GenerateGUID();
        CreateVATEntryWithUID(Customer, ReportingDate, VATBusinessPostingGroup.Code, 'DE', FirstVATRegNo, -100);
        CreateVATEntryWithUID(Customer, ReportingDate, VATBusinessPostingGroup.Code, 'FR', SecondVATRegNo, -50);
        CreateVATEntryWithUID(Customer, ReportingDate, VATBusinessPostingGroup.Code, 'IT', FirstVATRegNo, -200);

        // [WHEN] Export VAT - VIES Declaration XML
        ExportedFileName := FileMgt.ServerTempFileName('xml');
        RunReportVATVIESDeclarationXML(
          ReportingType::"Normal transmission", ExportedFileName, ReportingDate, VATBusinessPostingGroup.Code, NormalNoSeriesCodeTok);

        // [THEN] Two ZM entries are exported: "X" with 300 and "Y" with 50
        XMLDOMManagement.LoadXMLDocumentFromFile(ExportedFileName, XmlDoc);
        Assert.AreEqual(2, XmlDoc.GetElementsByTagName('ZM').Count(), ZMCountErr);
        VerifyZMEntry(FirstVATRegNo, '300');
        VerifyZMEntry(SecondVATRegNo, '50');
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

    local procedure RunReportVATVIESDeclarationXML(ReportingType: Option; XMLFileName: Text; ReportingDate: Date; VATBusPostingGroup: Code[20]; NoSeriesCode: Code[20])
    var
        VATVIESDeclarationXML: Report "VAT - VIES Declaration XML";
    begin
        // Enqueue Required inside VATVIESDeclarationXMLRequestPageHandler.
        LibraryVariableStorage.Enqueue(ReportingType);
        LibraryVariableStorage.Enqueue(ReportingDate);
        LibraryVariableStorage.Enqueue(CreateNoSeries(NoSeriesCode));
        LibraryVariableStorage.Enqueue(VATBusPostingGroup);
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
        EntryNo: Integer;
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

    local procedure CreateVATEntryWithUID(Customer: Record Customer; PostingDate: Date; VATBusPostingGroup: Code[20]; CountryRegionCode: Code[10]; VATRegistrationNo: Text[20]; BaseAmount: Decimal)
    var
        VATEntry: Record "VAT Entry";
    begin
        CreateVATEntry(Customer, PostingDate, false, false);
        VATEntry.FindLast();
        VATEntry."VAT Bus. Posting Group" := VATBusPostingGroup;
        VATEntry."Country/Region Code" := CountryRegionCode;
        VATEntry."VAT Registration No." := VATRegistrationNo;
        VATEntry.Base := BaseAmount;
        VATEntry.Modify();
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
          NoSeriesCode);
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

    local procedure VerifyZMEntry(VATRegistrationNo: Text; ExpectedAmount: Text)
    var
        XmlNode: DotNet XmlNode;
    begin
        XmlNode := XmlDoc.SelectSingleNode(StrSubstNo('//ZM[UID_MS=''%1'']/SUM_BGL', VATRegistrationNo));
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
        VATVIESDeclarationXML.SaveAsXml(FileMgt.ServerTempFileName('xml'), FileMgt.ServerTempFileName('xml'));
    end;
}

