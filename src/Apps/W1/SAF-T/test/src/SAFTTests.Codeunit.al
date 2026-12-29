#pragma warning disable AA0247
codeunit 139511 "SAF-T Tests"
#pragma warning restore AA0247
{
    Subtype = Test;
    TestType = Uncategorized;
    TestPermissions = Disabled;

    trigger OnRun()
    begin
        // [FEATURE] [Audit File Export] [SAF-T]
    end;

    var
        SAFTTestsHelper: Codeunit "SAF-T Tests Helper";
        XmlDataHandlingSAFTTest: Codeunit "Xml Data Handling SAF-T Test";
        LibraryERM: Codeunit "Library - ERM";
        LibraryRandom: Codeunit "Library - Random";
        LibrarySales: Codeunit "Library - Sales";
        LibraryPurchase: Codeunit "Library - Purchase";
        LibraryInventory: Codeunit "Library - Inventory";
        LibraryXPathXMLReader: Codeunit "Library - XPath XML Reader";
        LibraryUtility: Codeunit "Library - Utility";
        Assert: Codeunit Assert;
        IsInitialized: Boolean;
        SAFTFinancialFileNameLbl: Label 'SAF-T Financial_%1', Comment = '%1: VAT Registration No.';
        FileNameStartErrLbl: Label 'File name must start with %1', Comment = '%1: File name prefix';
        FileNameEndErrLbl: Label 'File name must end with %1', Comment = '%1: File name suffix';
        SAFTAppIdTxt: Label '4ce93371-6bd6-4027-a78f-021064ad250e', Locked = true;
        DataCheckFailedErr: Label 'Data check failed: %1', Comment = '%1 - error messages';

    [Test]
    procedure SAFTVisibilityIsSelectedThroughInterface()
    var
        AuditFileExportPageVisibility: Interface "Audit File Export Page Visibility";
        FieldVisibility: Dictionary of [Text, Boolean];
        ActionVisibility: Dictionary of [Text, Boolean];
    begin
        FieldVisibility.Set('Contact', true);
        FieldVisibility.Set('SplitByMonth', true);
        ActionVisibility.Set('DataCheck', true);
        AuditFileExportPageVisibility := "Audit File Export Format"::SAFT;

        AuditFileExportPageVisibility.GetUIVisibility(FieldVisibility, ActionVisibility);

        Assert.IsFalse(FieldVisibility.Get('Contact'), 'SAF-T must hide the contact through the selected format interface.');
        Assert.IsTrue(FieldVisibility.Get('SplitByMonth'), 'SAF-T must retain monthly splitting.');
        Assert.IsTrue(ActionVisibility.Get('DataCheck'), 'SAF-T must retain data check.');

        FieldVisibility.Set('Contact', true);
        AuditFileExportPageVisibility := "Audit File Export Format"::None;
        AuditFileExportPageVisibility.GetUIVisibility(FieldVisibility, ActionVisibility);
        Assert.IsTrue(FieldVisibility.Get('Contact'), 'SAF-T must not hide the contact for another format.');
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerYes,MessageHandler')]
    procedure ExportMasterFiles()
    var
        GLAccountMappingLine: Record "G/L Account Mapping Line";
        AuditFileExportHeader: Record "Audit File Export Header";
        CompanyInformation: Record "Company Information";
        SalesInvoiceLine: Record "Sales Invoice Line";
        PurchInvLine: Record "Purch. Inv. Line";
        Customer: Record Customer;
        Vendor: Record Vendor;
        TempBlob: Codeunit "Temp Blob";
        AuditFileNamesStart: Text;
        AuditFileNamesEnd: List of [Text];
    begin
        // [SCENARIO 452704] Export Master Files.
        Initialize();
        Customer.DeleteAll();
        Vendor.DeleteAll();
        ClearSourceCode();

        // [GIVEN] Audit File Export Format "SAF-T" set up.

        // [GIVEN] G/L Account Mapping which has all G/L Accounts mapped.
        SAFTTestsHelper.CreateGLAccMappingWithLine(GLAccountMappingLine);

        // [GIVEN] Posted sales and purchase order.
        CreateAndPostSalesOrder(SalesInvoiceLine);
        CreateAndPostPurchaseOrder(PurchInvLine);

        // [GIVEN] Audit File Export document with Archive to Zip not set.
        SAFTTestsHelper.CreateAuditFileExportDoc(AuditFileExportHeader, WorkDate(), WorkDate(), false);

        // [WHEN] Start export.
        SAFTTestsHelper.StartExport(AuditFileExportHeader);

        // [THEN] Three files were created - one for master data, one for G/L Entries and one for source documents.
        CompanyInformation.Get();
        AuditFileNamesStart := StrSubstNo(SAFTFinancialFileNameLbl, CompanyInformation."VAT Registration No.");
        AuditFileNamesEnd.AddRange('_1_3.xml', '_2_3.xml', '_3_3.xml');
        Commit();
        VerifyAuditFileCountAndNames(AuditFileExportHeader, AuditFileNamesStart, AuditFileNamesEnd);

        // [THEN] The first file contains Header, list of G/L Accounts, list of Customers, list of Suppliers, list of VAT Codes etc.
        GetAuditFileContent(AuditFileExportHeader.ID, 1, TempBlob);
        VerifyAuditFileWithMasterData(TempBlob, AuditFileExportHeader."Header Comment", SalesInvoiceLine."Sell-to Customer No.", PurchInvLine."Buy-from Vendor No.");
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerYes,MessageHandler')]
    procedure ProductsAreExportedWithoutEmptyProductWhenNoResourcesExist()
    var
        GLAccountMappingLine: Record "G/L Account Mapping Line";
        AuditFileExportHeader: Record "Audit File Export Header";
        Item: Record Item;
        Resource: Record Resource;
        AuditExportDataTypeSetup: Record "Audit Export Data Type Setup";
        TempBlob: Codeunit "Temp Blob";
    begin
        // [FEATURE] [Products]
        // [SCENARIO 650146] Only existing items are exported as products when there are no resources
        Initialize();
        ClearSourceCode();

        // [GIVEN] Export of products is enabled
        AuditExportDataTypeSetup.InsertRecord(
            Enum::"Audit File Export Format"::SAFT, Enum::"Audit File Export Data Type"::Products, Enum::"Audit File Export Data Class"::MasterData, true);

        // [GIVEN] Item "I" and no resources
        Resource.DeleteAll();
        LibraryInventory.CreateItem(Item);

        // [GIVEN] G/L Account Mapping which has all G/L Accounts mapped and Audit File Export document
        SAFTTestsHelper.CreateGLAccMappingWithLine(GLAccountMappingLine);
        SAFTTestsHelper.CreateAuditFileExportDoc(AuditFileExportHeader, WorkDate(), WorkDate(), false);
        VerifyDataCheckPassed(AuditFileExportHeader);

        // [WHEN] Start export
        SAFTTestsHelper.StartExport(AuditFileExportHeader);

        // [THEN] Every exported product has a product code, so no empty product is exported for the resources
        GetAuditFileContent(AuditFileExportHeader.ID, 1, TempBlob);
        InitializeXmlReader(TempBlob);
        LibraryXPathXMLReader.VerifyNodeCountByXPath('/AuditFile/MasterFiles/Products/Product', Item.Count());
        LibraryXPathXMLReader.VerifyNodeCountByXPath('/AuditFile/MasterFiles/Products/Product/ProductCode', Item.Count());
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerYes,MessageHandler')]
    procedure ProductOfServiceItemAfterInventoryItemHasNoValuationMethodOrBarcode()
    var
        GLAccountMappingLine: Record "G/L Account Mapping Line";
        AuditFileExportHeader: Record "Audit File Export Header";
        InventoryItem: Record Item;
        ServiceItem: Record Item;
        ItemReference: Record "Item Reference";
        AuditExportDataTypeSetup: Record "Audit Export Data Type Setup";
        TempBlob: Codeunit "Temp Blob";
        InventoryProductXPath: Text;
        ServiceProductXPath: Text;
    begin
        // [FEATURE] [Products]
        // [SCENARIO 663758] The valuation method and the barcode of a product are not taken over from the previous product
        Initialize();
        ClearSourceCode();

        // [GIVEN] Export of products is enabled
        AuditExportDataTypeSetup.InsertRecord(
            Enum::"Audit File Export Format"::SAFT, Enum::"Audit File Export Data Type"::Products, Enum::"Audit File Export Data Class"::MasterData, true);

        // [GIVEN] Inventory item "I" with a barcode, followed by service item "S" without a barcode
        LibraryInventory.CreateItem(InventoryItem);
        ItemReference.Init();
        ItemReference."Item No." := InventoryItem."No.";
        ItemReference."Reference Type" := ItemReference."Reference Type"::"Bar Code";
        ItemReference."Reference No." := LibraryUtility.GenerateGUID();
        ItemReference.Insert();
        LibraryInventory.CreateServiceTypeItem(ServiceItem);

        // [GIVEN] G/L Account Mapping which has all G/L Accounts mapped and Audit File Export document
        SAFTTestsHelper.CreateGLAccMappingWithLine(GLAccountMappingLine);
        SAFTTestsHelper.CreateAuditFileExportDoc(AuditFileExportHeader, WorkDate(), WorkDate(), false);
        VerifyDataCheckPassed(AuditFileExportHeader);

        // [WHEN] Start export
        SAFTTestsHelper.StartExport(AuditFileExportHeader);

        // [THEN] The product of "I" has its valuation method and barcode
        // The XPath reader adds its namespace prefix only to path steps, so the element in the predicate has the prefix "ns" of the reader
        GetAuditFileContent(AuditFileExportHeader.ID, 1, TempBlob);
        InitializeXmlReader(TempBlob);
        InventoryProductXPath := '/AuditFile/MasterFiles/Products/Product[ns:ProductCode="' + InventoryItem."No." + '"]';
        LibraryXPathXMLReader.VerifyNodeValueByXPath(InventoryProductXPath + '/ProductNumberCode', ItemReference."Reference No.");
        LibraryXPathXMLReader.VerifyNodeCountByXPath(InventoryProductXPath + '/ValuationMethod', 1);

        // [THEN] The product of "S" has no valuation method and no barcode
        ServiceProductXPath := '/AuditFile/MasterFiles/Products/Product[ns:ProductCode="' + ServiceItem."No." + '"]';
        LibraryXPathXMLReader.VerifyNodeCountByXPath(ServiceProductXPath, 1);
        LibraryXPathXMLReader.VerifyNodeCountByXPath(ServiceProductXPath + '/ValuationMethod', 0);
        LibraryXPathXMLReader.VerifyNodeCountByXPath(ServiceProductXPath + '/ProductNumberCode', 0);
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerYes,MessageHandler')]
    procedure AssetValuationsHaveDepreciationAndBookValueOfTheirDepreciationBookInPeriod()
    var
        GLAccountMappingLine: Record "G/L Account Mapping Line";
        AuditFileExportHeader: Record "Audit File Export Header";
        FixedAsset: Record "Fixed Asset";
        AuditExportDataTypeSetup: Record "Audit Export Data Type Setup";
        TempBlob: Codeunit "Temp Blob";
        DepreciationBookCode: Code[10];
        ValuationXPath: Text;
    begin
        // [FEATURE] [Assets]
        // [SCENARIO 663758] The valuation of an asset has the depreciation and the book value of its depreciation book in the export period
        Initialize();
        ClearSourceCode();

        // [GIVEN] Export of assets is enabled
        AuditExportDataTypeSetup.InsertRecord(
            Enum::"Audit File Export Format"::SAFT, Enum::"Audit File Export Data Type"::Assets, Enum::"Audit File Export Data Class"::MasterData, true);

        // [GIVEN] Asset "A" with acquisition cost 1000 before the period, depreciation -100 in the period and -50 after the period in depreciation book "D"
        // [GIVEN] The depreciations have no general posting type, as when they are posted in the fixed asset journal
        DepreciationBookCode := CreateFixedAssetWithDepreciationBook(FixedAsset);
        MockFALedgerEntry(FixedAsset."No.", DepreciationBookCode, Enum::"FA Ledger Entry FA Posting Type"::"Acquisition Cost", CalcDate('<-1Y>', WorkDate()), 1000, Enum::"General Posting Type"::Purchase);
        MockFALedgerEntry(FixedAsset."No.", DepreciationBookCode, Enum::"FA Ledger Entry FA Posting Type"::Depreciation, WorkDate(), -100, Enum::"General Posting Type"::" ");
        MockFALedgerEntry(FixedAsset."No.", DepreciationBookCode, Enum::"FA Ledger Entry FA Posting Type"::Depreciation, CalcDate('<1M>', WorkDate()), -50, Enum::"General Posting Type"::" ");

        // [GIVEN] Acquisition cost 500 of "A" in another depreciation book
        MockFALedgerEntry(FixedAsset."No.", CopyStr(LibraryUtility.GenerateGUID(), 1, 10), Enum::"FA Ledger Entry FA Posting Type"::"Acquisition Cost", CalcDate('<-1Y>', WorkDate()), 500, Enum::"General Posting Type"::Purchase);

        // [GIVEN] G/L Account Mapping which has all G/L Accounts mapped and Audit File Export document
        SAFTTestsHelper.CreateGLAccMappingWithLine(GLAccountMappingLine);
        SAFTTestsHelper.CreateAuditFileExportDoc(AuditFileExportHeader, WorkDate(), WorkDate(), false);
        VerifyDataCheckPassed(AuditFileExportHeader);

        // [WHEN] Start export
        SAFTTestsHelper.StartExport(AuditFileExportHeader);

        // [THEN] The valuation of "A" in "D" has the acquisition cost 1000, the depreciation -100 and the book values 1000 and 900
        GetAuditFileContent(AuditFileExportHeader.ID, 1, TempBlob);
        InitializeXmlReader(TempBlob);
        ValuationXPath := '/AuditFile/MasterFiles/Assets/Asset[ns:AssetID="' + FixedAsset."No." + '"]/Valuations/Valuation';
        LibraryXPathXMLReader.VerifyNodeCountByXPath(ValuationXPath, 1);
        LibraryXPathXMLReader.VerifyNodeValueByXPath(ValuationXPath + '/AcquisitionAndProductionCostsEnd', GetSAFTMonetaryDecimal(1000));
        LibraryXPathXMLReader.VerifyNodeValueByXPath(ValuationXPath + '/DepreciationForPeriod', GetSAFTMonetaryDecimal(-100));
        LibraryXPathXMLReader.VerifyNodeValueByXPath(ValuationXPath + '/AccumulatedDepreciation', GetSAFTMonetaryDecimal(-100));
        LibraryXPathXMLReader.VerifyNodeValueByXPath(ValuationXPath + '/BookValueBegin', GetSAFTMonetaryDecimal(1000));
        LibraryXPathXMLReader.VerifyNodeValueByXPath(ValuationXPath + '/BookValueEnd', GetSAFTMonetaryDecimal(900));
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerYes,MessageHandler')]
    procedure AssetWithoutAcquisitionDoesNotTakeOverAcquisitionOfPreviousAsset()
    var
        GLAccountMappingLine: Record "G/L Account Mapping Line";
        AuditFileExportHeader: Record "Audit File Export Header";
        AcquiredFixedAsset: Record "Fixed Asset";
        FixedAsset: Record "Fixed Asset";
        AuditExportDataTypeSetup: Record "Audit Export Data Type Setup";
        TempBlob: Codeunit "Temp Blob";
        DepreciationBookCode: Code[10];
        AssetXPath: Text;
    begin
        // [FEATURE] [Assets]
        // [SCENARIO 663758] An asset without acquisition is exported without the acquisition date of the previous asset
        Initialize();
        ClearSourceCode();

        // [GIVEN] Export of assets is enabled
        AuditExportDataTypeSetup.InsertRecord(
            Enum::"Audit File Export Format"::SAFT, Enum::"Audit File Export Data Type"::Assets, Enum::"Audit File Export Data Class"::MasterData, true);

        // [GIVEN] Asset "A" with acquisition cost, followed by asset "B" without acquisition cost
        DepreciationBookCode := CreateFixedAssetWithDepreciationBook(AcquiredFixedAsset);
        MockFALedgerEntry(AcquiredFixedAsset."No.", DepreciationBookCode, Enum::"FA Ledger Entry FA Posting Type"::"Acquisition Cost", WorkDate(), 1000, Enum::"General Posting Type"::Purchase);
        CreateFixedAssetWithDepreciationBook(FixedAsset);

        // [GIVEN] G/L Account Mapping which has all G/L Accounts mapped and Audit File Export document
        SAFTTestsHelper.CreateGLAccMappingWithLine(GLAccountMappingLine);
        SAFTTestsHelper.CreateAuditFileExportDoc(AuditFileExportHeader, WorkDate(), WorkDate(), false);
        VerifyDataCheckPassed(AuditFileExportHeader);

        // [WHEN] Start export
        SAFTTestsHelper.StartExport(AuditFileExportHeader);

        // [THEN] "A" has its acquisition date and "B" has no acquisition date
        GetAuditFileContent(AuditFileExportHeader.ID, 1, TempBlob);
        InitializeXmlReader(TempBlob);
        AssetXPath := '/AuditFile/MasterFiles/Assets/Asset[ns:AssetID="' + AcquiredFixedAsset."No." + '"]';
        LibraryXPathXMLReader.VerifyNodeValueByXPath(AssetXPath + '/DateOfAcquisition', Format(WorkDate(), 0, 9));
        AssetXPath := '/AuditFile/MasterFiles/Assets/Asset[ns:AssetID="' + FixedAsset."No." + '"]';
        LibraryXPathXMLReader.VerifyNodeCountByXPath(AssetXPath, 1);
        LibraryXPathXMLReader.VerifyNodeCountByXPath(AssetXPath + '/DateOfAcquisition', 0);
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerYes,MessageHandler')]
    procedure ExportGeneralLedgerEntries()
    var
        GLAccountMappingLine: Record "G/L Account Mapping Line";
        AuditFileExportHeader: Record "Audit File Export Header";
        GenJournalLine: Record "Gen. Journal Line";
        TempBlob: Codeunit "Temp Blob";
    begin
        // [SCENARIO 452704] Export General Ledger Entries.
        // [SCENARIO 495176] "TransactionID" xml node contains the concatenated value of the "Posting Date" and "Document No." fields of the G/L Entry
        Initialize();
        DeleteEntries();
        ClearSourceCode();

        // [GIVEN] Audit File Export Format "SAF-T" set up.

        // [GIVEN] G/L Account Mapping which has all G/L Accounts mapped.
        SAFTTestsHelper.CreateGLAccMappingWithLine(GLAccountMappingLine);

        // [GIVEN] Posted payment for mapped G/L Account.
        CreateAndPostGenJnlLine(
            GenJournalLine, "Gen. Journal Account Type"::"G/L Account", GLAccountMappingLine."G/L Account No.", LibraryRandom.RandDecInRange(100, 200, 2));

        // [GIVEN] Audit File Export document with Archive to Zip not set.
        SAFTTestsHelper.CreateAuditFileExportDoc(AuditFileExportHeader, WorkDate(), WorkDate(), false);

        // [WHEN] Start export.
        SAFTTestsHelper.StartExport(AuditFileExportHeader);

        // [THEN] Three files were created - one for master data, one for G/L Entries and one for source documents.
        // [THEN] The second file contains list of G/L Entries for mapped G/L Accounts.
        GetAuditFileContent(AuditFileExportHeader.ID, 2, TempBlob);
        VerifyAuditFileWithGLEntries(TempBlob, GenJournalLine);
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerYes,MessageHandler')]
    procedure ExportSourceDocuments()
    var
        GLAccountMappingLine: Record "G/L Account Mapping Line";
        AuditFileExportHeader: Record "Audit File Export Header";
        GenJournalLineCust: Record "Gen. Journal Line";
        GenJournalLineVend: Record "Gen. Journal Line";
        SalesInvoiceHeader: Record "Sales Invoice Header";
        PurchInvHeader: Record "Purch. Inv. Header";
        SalesInvoiceLine: Record "Sales Invoice Line";
        PurchInvLine: Record "Purch. Inv. Line";
        TempBlob: Codeunit "Temp Blob";
    begin
        // [SCENARIO 452704] Export General Ledger Entries.
        Initialize();
        DeleteEntries();
        SalesInvoiceHeader.DeleteAll();
        PurchInvHeader.DeleteAll();
        ClearSourceCode();

        // [GIVEN] Audit File Export Format "SAF-T" set up.

        // [GIVEN] G/L Account Mapping which has all G/L Accounts mapped.
        SAFTTestsHelper.CreateGLAccMappingWithLine(GLAccountMappingLine);

        // [GIVEN] Posted sales and purchase order.
        CreateAndPostSalesOrder(SalesInvoiceLine);
        CreateAndPostPurchaseOrder(PurchInvLine);

        // [GIVEN] Posted payment for customer and vendor.
        CreateAndPostGenJnlLine(
            GenJournalLineCust, "Gen. Journal Account Type"::Customer, LibrarySales.CreateCustomerNo(), -LibraryRandom.RandDecInRange(100, 200, 2));
        CreateAndPostGenJnlLine(
            GenJournalLineVend, "Gen. Journal Account Type"::Vendor, LibraryPurchase.CreateVendorNo(), LibraryRandom.RandDecInRange(100, 200, 2));

        // [GIVEN] Audit File Export document with Archive to Zip not set.
        SAFTTestsHelper.CreateAuditFileExportDoc(AuditFileExportHeader, WorkDate(), WorkDate(), false);

        // [WHEN] Start export.
        SAFTTestsHelper.StartExport(AuditFileExportHeader);

        // [THEN] Three files were created - one for master data, one for G/L Entries and one for source documents.
        // [THEN] The third file contains list of Sales Invoices, Purchase Invoices, Payments etc.
        GetAuditFileContent(AuditFileExportHeader.ID, 3, TempBlob);
        VerifyAuditFileWithSourceDocs(TempBlob, SalesInvoiceLine, PurchInvLine, GenJournalLineCust, GenJournalLineVend);
    end;


    [Test]
    [HandlerFunctions('ConfirmHandlerYes,MessageHandler')]
    procedure GLEntryTotalsContainValuesFromAllPeriods()
    var
        GLAccountMappingLine: Record "G/L Account Mapping Line";
        AuditFileExportHeader: Record "Audit File Export Header";
        TempBlob: Codeunit "Temp Blob";
        NamespacePrefix: Text;
        NamespaceUri: Text;
        Amount: array[2] of Decimal;
        FileNo: Integer;
    begin
        // [SCENARIO 485839] G/L Entry Totals xml nodes contain values from all periods when SAF-T file splitted to multiple periods
        Initialize();
        DeleteEntries();
        ClearSourceCode();

        SAFTTestsHelper.CreateGLAccMappingWithLine(GLAccountMappingLine);

        // [GIVEN] Audit File Export document with "Split By Month" option enabled, "Starting Date" = 01.01.2023, "Ending Date" = 01.02.2023
        SAFTTestsHelper.CreateAuditFileExportDoc(AuditFileExportHeader, WorkDate(), CalcDate('<1M>', WorkDate()), false);
        AuditFileExportHeader.Validate("Split By Month", true);
        AuditFileExportHeader.Modify(true);

        // [GIVEN] G/L Entry with "Transaction No." = 1, "Posting Date" = 01.01.2023 and Debit = 100
        Amount[1] := LibraryRandom.RandDec(100, 2);
        SAFTTestsHelper.MockGLEntry(
            AuditFileExportHeader."Starting Date", LibraryUtility.GenerateGUID(), '',
            1, 0, 0, '', '', 0, '', '', Amount[1], 0);
        // [GIVEN] G/L Entry with "Transaction No." = 2, "Posting Date" = 01.02.2023 and Credit Amount = 200
        Amount[2] := LibraryRandom.RandDec(100, 2);
        SAFTTestsHelper.MockGLEntry(
            AuditFileExportHeader."Ending Date", LibraryUtility.GenerateGUID(), '',
            2, 0, 0, '', '', 0, '', '', 0, Amount[2]);

        // [WHEN] Start export.
        SAFTTestsHelper.StartExport(AuditFileExportHeader);

        // [THEN] Two SAF-T Export Lines have been generated
        FileNo := 2; // Skip master file
        repeat
            GetAuditFileContent(AuditFileExportHeader.ID, FileNo, TempBlob);
            XmlDataHandlingSAFTTest.GetAuditFileNamespace(NamespacePrefix, NamespaceUri);
            LibraryXPathXMLReader.InitializeWithBlob(TempBlob, NamespaceUri);
            LibraryXPathXMLReader.VerifyNodeValueByXPath('/AuditFile/GeneralLedgerEntries/NumberOfEntries', Format(2));
            LibraryXPathXMLReader.VerifyNodeValueByXPath('/AuditFile/GeneralLedgerEntries/TotalDebit', GetSAFTMonetaryDecimal(Amount[1]));
            LibraryXPathXMLReader.VerifyNodeValueByXPath('/AuditFile/GeneralLedgerEntries/TotalCredit', GetSAFTMonetaryDecimal(Amount[2]));
            FileNo += 1;
        until FileNo = 4;
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerYes,MessageHandler')]
    procedure CreditBalanceForPurchInvoice()
    var
        GLAccountMappingLine: Record "G/L Account Mapping Line";
        AuditFileExportHeader: Record "Audit File Export Header";
        Vendor: Record Vendor;
        TempBlob: Codeunit "Temp Blob";
        NamespacePrefix: Text;
        NamespaceUri: Text;
        VendNo: Code[20];
        OpeningAmount: Decimal;
        AmountInPeriod: Decimal;
    begin
        // [SCENARIO 464814] Purchase invoice exports with credit opening and closing balance

        Initialize();
        Vendor.DeleteAll();
        DeleteEntries();
        ClearSourceCode();

        // [GIVEN] SAF-T Setup with "Starting Date" = 01.01.2023
        SAFTTestsHelper.CreateGLAccMappingWithLine(GLAccountMappingLine);

        // [GIVEN] Audit File Export document with "Split By Month" option enabled, "Starting Date" = 01.01.2023, "Ending Date" = 01.02.2023
        SAFTTestsHelper.CreateAuditFileExportDoc(AuditFileExportHeader, WorkDate(), WorkDate(), false);

        VendNo := LibraryPurchase.CreateVendorNo();
        OpeningAmount := LibraryRandom.RandIntInRange(100, 1000);
        // [GIVEN] Invoice Vendor Ledger Entry with "Starting Date" = 31.12.2022 and Amount = -100
        SAFTTestsHelper.MockVendLedgEntry(
            AuditFileExportHeader."Starting Date" - 1, VendNo, -OpeningAmount, -OpeningAmount, "Gen. Journal Document Type"::Invoice);
        AmountInPeriod := LibraryRandom.RandIntInRange(100, 1000);
        // [GIVEN] Invoice Vendor Ledger Entry with "Starting Date" = 01.01.2023 and Amount = -200
        SAFTTestsHelper.MockVendLedgEntry(
            AuditFileExportHeader."Starting Date", VendNo, -AmountInPeriod, -AmountInPeriod, "Gen. Journal Document Type"::Invoice);

        // [WHEN] Start export.
        SAFTTestsHelper.StartExport(AuditFileExportHeader);

        // [THEN] Master file contains the 'n1:SupplierID' node with 'OpeningCreditBalance' = 100 and 'ClosingCreditBalance' = 300
        GetAuditFileContent(AuditFileExportHeader.ID, 1, TempBlob);
        XmlDataHandlingSAFTTest.GetAuditFileNamespace(NamespacePrefix, NamespaceUri);
        LibraryXPathXMLReader.InitializeWithBlob(TempBlob, NamespaceUri);
        LibraryXPathXMLReader.VerifyNodeValueByXPath('/AuditFile/MasterFiles/Suppliers/Supplier/OpeningCreditBalance', GetSAFTMonetaryDecimal(OpeningAmount));
        LibraryXPathXMLReader.VerifyNodeValueByXPath('/AuditFile/MasterFiles/Suppliers/Supplier/ClosingCreditBalance', GetSAFTMonetaryDecimal(OpeningAmount + AmountInPeriod));
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerYes,MessageHandler')]
    procedure DebitBalanceForPurchCrMemo()
    var
        GLAccountMappingLine: Record "G/L Account Mapping Line";
        AuditFileExportHeader: Record "Audit File Export Header";
        Vendor: Record Vendor;
        TempBlob: Codeunit "Temp Blob";
        NamespacePrefix: Text;
        NamespaceUri: Text;
        VendNo: Code[20];
        OpeningAmount: Decimal;
        AmountInPeriod: Decimal;
    begin
        // [SCENARIO 464814] Purchase credit memo exports with debit ppening and closing balance
        Initialize();
        Vendor.DeleteAll();
        DeleteEntries();
        ClearSourceCode();

        // [GIVEN] SAF-T Setup with "Starting Date" = 01.01.2023
        SAFTTestsHelper.CreateGLAccMappingWithLine(GLAccountMappingLine);

        // [GIVEN] Audit File Export document with "Split By Month" option enabled, "Starting Date" = 01.01.2023, "Ending Date" = 01.02.2023
        SAFTTestsHelper.CreateAuditFileExportDoc(AuditFileExportHeader, WorkDate(), WorkDate(), false);

        VendNo := LibraryPurchase.CreateVendorNo();
        OpeningAmount := LibraryRandom.RandIntInRange(100, 1000);
        // [GIVEN] Credit Memo Vendor Ledger Entry with "Starting Date" = 31.12.2022 and Amount = -100
        SAFTTestsHelper.MockVendLedgEntry(
            AuditFileExportHeader."Starting Date" - 1, VendNo, OpeningAmount, OpeningAmount, "Gen. Journal Document Type"::"Credit Memo");
        AmountInPeriod := LibraryRandom.RandIntInRange(100, 1000);
        // [GIVEN] Credit Memo Vendor Ledger Entry with "Starting Date" = 01.01.2023 and Amount = -200
        SAFTTestsHelper.MockVendLedgEntry(
            AuditFileExportHeader."Starting Date", VendNo, AmountInPeriod, AmountInPeriod, "Gen. Journal Document Type"::"Credit Memo");

        // [WHEN] Start export.
        SAFTTestsHelper.StartExport(AuditFileExportHeader);

        // [THEN] Master file contains the 'n1:SupplierID' node with 'OpeningDebitBalance' = 100 and 'ClosingDebitBalance' = 300
        GetAuditFileContent(AuditFileExportHeader.ID, 1, TempBlob);
        XmlDataHandlingSAFTTest.GetAuditFileNamespace(NamespacePrefix, NamespaceUri);
        LibraryXPathXMLReader.InitializeWithBlob(TempBlob, NamespaceUri);
        LibraryXPathXMLReader.VerifyNodeValueByXPath('/AuditFile/MasterFiles/Suppliers/Supplier/OpeningDebitBalance', GetSAFTMonetaryDecimal(OpeningAmount));
        LibraryXPathXMLReader.VerifyNodeValueByXPath('/AuditFile/MasterFiles/Suppliers/Supplier/ClosingDebitBalance', GetSAFTMonetaryDecimal(OpeningAmount + AmountInPeriod));
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerYes,MessageHandler')]
    procedure GLEntriesGroupedByDocNoAndPostingDate()
    var
        GLAccountMappingLine: Record "G/L Account Mapping Line";
        AuditFileExportHeader: Record "Audit File Export Header";
        GenJournalLine: Record "Gen. Journal Line";
        GLEntry: Record "G/L Entry";
        TempBlob: Codeunit "Temp Blob";
        NamespacePrefix: Text;
        NamespaceUri: Text;
        DocNo: array[2] of Code[20];
        PostingDate: array[2] of Date;
        i: Integer;
        j: Integer;
        EntryNo: Integer;
    begin
        // [SCENARIO 49517] G/L Entries are grouped by Document No. and Posting Date in the SAF-T xml file
        Initialize();
        DeleteEntries();
        ClearSourceCode();

        // [GIVEN] Audit File Export Format "SAF-T" set up.

        // [GIVEN] G/L Account Mapping which has all G/L Accounts mapped.
        SAFTTestsHelper.CreateGLAccMappingWithLine(GLAccountMappingLine);

        // [GIVEN] Four documents posted. Each document has two G/L entries - for the primary and for the balanced G/L Account No.
        // [GIVEN] Posting Date = 01.01.2023, Doc No. = G001
        // [GIVEN] Posting Date = 01.01.2023, Doc No. = G002
        // [GIVEN] Posting Date = 01.02.2023, Doc No. = G001
        // [GIVEN] Posting Date = 01.02.2023, Doc No. = G002
        for i := 1 to ArrayLen(DocNo) do begin
            PostingDate[i] := CalcDate('<' + format(i) + 'M>', WorkDate());
            DocNo[i] := LibraryUtility.GenerateGUID();
        end;
        for i := 1 to ArrayLen(PostingDate) do
            for j := 1 to ArrayLen(DocNo) do
                CreateAndPostGenJnlLineWithPostingDateDocNo(
                    GenJournalLine, PostingDate[i], DocNo[j], "Gen. Journal Account Type"::"G/L Account", GLAccountMappingLine."G/L Account No.", LibraryRandom.RandDecInRange(100, 200, 2));

        // [GIVEN] Audit File Export document with "Split By Month" option enabled
        SAFTTestsHelper.CreateAuditFileExportDoc(AuditFileExportHeader, PostingDate[1], PostingDate[2], false);
        AuditFileExportHeader.Validate("Split By Month", true);
        AuditFileExportHeader.Modify(true);

        // [WHEN] Start export.
        SAFTTestsHelper.StartExport(AuditFileExportHeader);

        // [THEN] The second and third files contain G/L entries for the certain month
        // [THEN] Both file contain two TransactionID xml nodes:
        // [THEN] Second one - G00101012023 and G00201012023, third one - G00101022023 and G00201022023
        // [THEN] Each TransactionID node contains two RecordID xml nodes with the same value as Entry No. of the G/L Entry
        for i := 2 to ArrayLen(PostingDate) + 1 do begin
            Clear(TempBlob);
            GetAuditFileContent(AuditFileExportHeader.ID, i, TempBlob);
            XmlDataHandlingSAFTTest.GetAuditFileNamespace(NamespacePrefix, NamespaceUri);
            LibraryXPathXMLReader.InitializeWithBlob(TempBlob, NamespaceUri);
            EntryNo := 0;
            for j := 1 to ArrayLen(DocNo) do begin
                LibraryXPathXMLReader.VerifyNodeValueByXPathWithIndex(
                    '/AuditFile/GeneralLedgerEntries/Journal/Transaction/TransactionID',
                    DocNo[j] + Format(PostingDate[i - 1], 0, '<Day,2><Month,2><Year,2>'), j - 1);
                GLEntry.SetRange("Posting Date", PostingDate[i - 1]);
                GLEntry.SetRange("Document No.", DocNo[j]);
                GLEntry.FindSet();
                repeat
                    LibraryXPathXMLReader.VerifyNodeValueByXPathWithIndex(
                        '/AuditFile/GeneralLedgerEntries/Journal/Transaction/Line/RecordID',
                        Format(GLEntry."Entry No."), EntryNo);
                    EntryNo += 1;
                until GLEntry.Next() = 0;
            end;
        end;
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerYes,MessageHandler')]
    procedure DebitCreditAmountWhenPaymentReversed()
    var
        GLAccountMappingLine: Record "G/L Account Mapping Line";
        AuditFileExportHeader: Record "Audit File Export Header";
        GenJournalLine: Record "Gen. Journal Line";
        ReversalEntry: Record "Reversal Entry";
        TempBlob: Codeunit "Temp Blob";
        NamespacePrefix: Text;
        NamespaceUri: Text;
        DebitAmountXpath: Text;
        CreditAmountXpath: Text;
        PaymentAmount: Decimal;
    begin
        // [SCENARIO 537092] Export reversed payment.
        Initialize();
        DeleteEntries();
        ClearSourceCode();

        // [GIVEN] SAF-T Setup with "Starting Date" = 01.01.2025
        SAFTTestsHelper.CreateGLAccMappingWithLine(GLAccountMappingLine);

        // [GIVEN] Audit File Export document with "Split By Month" option enabled, "Starting Date" = 01.01.2025, "Ending Date" = 01.02.2025
        SAFTTestsHelper.CreateAuditFileExportDoc(AuditFileExportHeader, WorkDate(), WorkDate(), false);

        // [GIVEN] Posted payment for Customer with Amount -100.
        PaymentAmount := LibraryRandom.RandDecInRange(100, 200, 2);
        CreateAndPostGenJnlLine(
            GenJournalLine, "Gen. Journal Account Type"::Customer, LibrarySales.CreateCustomerNo(), -PaymentAmount);

        // [GIVEN] Reversal Entry for payment.
        ReversalEntry.SetHideDialog(true);
        ReversalEntry.ReverseTransaction(GetPostedDocTransactionNo(GenJournalLine."Document No."));

        // [WHEN] Start export.
        SAFTTestsHelper.StartExport(AuditFileExportHeader);

        // [THEN] Three files were created - one for master data, one for G/L Entries and one for source documents.
        // [THEN] The second file contains two "Transaction/Line/DebitAmount" and two "Transaction/Line/CreditAmount" nodes with Amount 100.
        GetAuditFileContent(AuditFileExportHeader.ID, 2, TempBlob);
        XmlDataHandlingSAFTTest.GetAuditFileNamespace(NamespacePrefix, NamespaceUri);
        LibraryXPathXMLReader.InitializeWithBlob(TempBlob, NamespaceUri);

        DebitAmountXpath := '/AuditFile/GeneralLedgerEntries/Journal/Transaction/Line/DebitAmount/Amount';
        LibraryXPathXMLReader.VerifyNodeCountByXPath(DebitAmountXpath, 2);
        LibraryXPathXMLReader.VerifyNodeValueByXPathWithIndex(DebitAmountXpath, GetSAFTMonetaryDecimal(PaymentAmount), 0);
        LibraryXPathXMLReader.VerifyNodeValueByXPathWithIndex(DebitAmountXpath, GetSAFTMonetaryDecimal(PaymentAmount), 1);

        CreditAmountXpath := '/AuditFile/GeneralLedgerEntries/Journal/Transaction/Line/CreditAmount/Amount';
        LibraryXPathXMLReader.VerifyNodeCountByXPath(CreditAmountXpath, 2);
        LibraryXPathXMLReader.VerifyNodeValueByXPathWithIndex(CreditAmountXpath, GetSAFTMonetaryDecimal(PaymentAmount), 0);
        LibraryXPathXMLReader.VerifyNodeValueByXPathWithIndex(CreditAmountXpath, GetSAFTMonetaryDecimal(PaymentAmount), 1);
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerYes,MessageHandler')]
    procedure CurrencyAmountForFCYPayment()
    var
        GLAccountMappingLine: Record "G/L Account Mapping Line";
        AuditFileExportHeader: Record "Audit File Export Header";
        GenJournalBatch: Record "Gen. Journal Batch";
        GenJournalLine: Record "Gen. Journal Line";
        TempBlob: Codeunit "Temp Blob";
        NamespacePrefix: Text;
        NamespaceUri: Text;
        DebitAmountXpath: Text;
        CreditAmountXpath: Text;
        CurrencyCode: Code[10];
        PaymentAmountFCY: Decimal;
        PaymentAmountLCY: Decimal;
        ExchangeRateAmount: Decimal;
    begin
        // [SCENARIO 537092] Export payment in FCY.
        Initialize();
        DeleteEntries();
        ClearSourceCode();

        // [GIVEN] SAF-T Setup with "Starting Date" = 01.01.2025
        SAFTTestsHelper.CreateGLAccMappingWithLine(GLAccountMappingLine);

        // [GIVEN] Audit File Export document with "Split By Month" option enabled, "Starting Date" = 01.01.2025, "Ending Date" = 01.02.2025
        SAFTTestsHelper.CreateAuditFileExportDoc(AuditFileExportHeader, WorkDate(), WorkDate(), false);

        // [GIVEN] Posted payment for Customer with Currency ABC, Amount -100, Amount(LCY) -500.
        PaymentAmountFCY := 100;
        ExchangeRateAmount := 0.2;
        PaymentAmountLCY := PaymentAmountFCY / ExchangeRateAmount;
        CurrencyCode := LibraryERM.CreateCurrencyWithExchangeRate(WorkDate(), ExchangeRateAmount, ExchangeRateAmount);
        CreateGenJnlBatch(GenJournalBatch);
        LibraryERM.CreateGeneralJnlLine(
            GenJournalLine, GenJournalBatch."Journal Template Name", GenJournalBatch.Name,
            "Gen. Journal Document Type"::Payment, "Gen. Journal Account Type"::Customer, LibrarySales.CreateCustomerNo(), -PaymentAmountFCY);
        GenJournalLine.Validate("Currency Code", CurrencyCode);
        GenJournalLine.Modify(true);
        LibraryERM.PostGeneralJnlLine(GenJournalLine);

        // [WHEN] Start export.
        SAFTTestsHelper.StartExport(AuditFileExportHeader);

        // [THEN] Three files were created - one for master data, one for G/L Entries and one for source documents.
        // [THEN] The second file contains G/L Entries data.
        GetAuditFileContent(AuditFileExportHeader.ID, 2, TempBlob);
        XmlDataHandlingSAFTTest.GetAuditFileNamespace(NamespacePrefix, NamespaceUri);
        LibraryXPathXMLReader.InitializeWithBlob(TempBlob, NamespaceUri);

        // [THEN] Node "Transaction/Line/DebitAmount" has child node Amount 500 and no currency nodes.
        DebitAmountXpath := '/AuditFile/GeneralLedgerEntries/Journal/Transaction/Line/DebitAmount';
        LibraryXPathXMLReader.VerifyNodeCountByXPath(DebitAmountXpath, 1);
        LibraryXPathXMLReader.VerifyNodeValueByXPath(DebitAmountXpath + '/Amount', GetSAFTMonetaryDecimal(PaymentAmountLCY));
        LibraryXPathXMLReader.VerifyNodeAbsence(CreditAmountXpath + '/CurrencyCode');
        LibraryXPathXMLReader.VerifyNodeAbsence(CreditAmountXpath + '/CurrencyAmount');
        LibraryXPathXMLReader.VerifyNodeAbsence(CreditAmountXpath + '/ExchangeRate');

        // [THEN] Node "Transaction/Line/CreditAmount" has 4 child nodes: Amount 500, CurrencyCode ABC, CurrencyAmount 100, ExchangeRate 5.
        CreditAmountXpath := '/AuditFile/GeneralLedgerEntries/Journal/Transaction/Line/CreditAmount';
        LibraryXPathXMLReader.VerifyNodeCountByXPath(CreditAmountXpath, 1);
        LibraryXPathXMLReader.VerifyNodeValueByXPath(CreditAmountXpath + '/Amount', GetSAFTMonetaryDecimal(PaymentAmountLCY));
        LibraryXPathXMLReader.VerifyNodeValueByXPath(CreditAmountXpath + '/CurrencyCode', CurrencyCode);
        LibraryXPathXMLReader.VerifyNodeValueByXPath(CreditAmountXpath + '/CurrencyAmount', GetSAFTMonetaryDecimal(PaymentAmountFCY));
        LibraryXPathXMLReader.VerifyNodeValueByXPath(CreditAmountXpath + '/ExchangeRate', GetSAFTMonetaryDecimal(1 / ExchangeRateAmount));
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerYes,MessageHandler')]
    procedure ExportGLAccountWithExtendedCategory()
    var
        GLAccountMappingLine: Record "G/L Account Mapping Line";
        StandardAccountCategory: Record "Standard Account Category";
        StandardAccount: Record "Standard Account";
        AuditFileExportHeader: Record "Audit File Export Header";
        TempBlob: Codeunit "Temp Blob";
        NamespacePrefix, NamespaceUri : Text;
        ExtendedCategoryValue: Text[256];
        GLAccountNo: Code[20];
        StandardAccountNo: Code[20];
    begin
        // [SCENARIO] Export G/L Account with extended category code exports the original long value in GroupingCategory XML node
        Initialize();

        SAFTTestsHelper.CreateGLAccMappingWithLine(GLAccountMappingLine);

        // [GIVEN] Standard Account Category with Extended No. containing a long category code
        ExtendedCategoryValue := 'This_Is_A_Very_Long_Category_Code_That_Exceeds_20_Characters';
        StandardAccountCategory.Init();
        StandardAccountCategory."Standard Account Type" := "Standard Account Type"::"Standard Account SAF-T";
        StandardAccountCategory."No." := 'CAT000001';
        StandardAccountCategory."Extended No." := ExtendedCategoryValue;
        StandardAccountCategory.Insert();

        // [GIVEN] Standard Account linked to the category
        StandardAccountNo := 'STDACC001';
        StandardAccount.Init();
        StandardAccount.Type := "Standard Account Type"::"Standard Account SAF-T";
        StandardAccount."Category No." := StandardAccountCategory."No.";
        StandardAccount."No." := StandardAccountNo;
        StandardAccount.Insert();

        // [GIVEN] G/L Account mapped to the standard account with category
        GLAccountNo := LibraryERM.CreateGLAccountNo();
        GLAccountMappingLine.Init();
        GLAccountMappingLine.Validate("G/L Account Mapping Code", GLAccountMappingLine."G/L Account Mapping Code");
        GLAccountMappingLine.Validate("G/L Account No.", GLAccountNo);
        GLAccountMappingLine.Validate("Standard Account Type", "Standard Account Type"::"Standard Account SAF-T");
        GLAccountMappingLine.Validate("Standard Account Category No.", StandardAccountCategory."No.");
        GLAccountMappingLine.Validate("Standard Account No.", StandardAccountNo);
        GLAccountMappingLine.Insert(true);

        // [GIVEN] Audit File Export document
        SAFTTestsHelper.CreateAuditFileExportDoc(AuditFileExportHeader, WorkDate(), WorkDate(), false);

        // [WHEN] Start export
        SAFTTestsHelper.StartExport(AuditFileExportHeader);

        // [THEN] The master file contains GroupingCategory with the extended value
        GetAuditFileContent(AuditFileExportHeader.ID, 1, TempBlob);
        XmlDataHandlingSAFTTest.GetAuditFileNamespace(NamespacePrefix, NamespaceUri);
        LibraryXPathXMLReader.InitializeWithBlob(TempBlob, NamespaceUri);
        LibraryXPathXMLReader.VerifyNodeValueByXPath(
            '/AuditFile/MasterFiles/GeneralLedgerAccounts/Account[ns:AccountID="' + GLAccountNo + '"]/GroupingCategory',
            ExtendedCategoryValue);
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerYes,MessageHandler')]
    procedure ExportGLAccountWithRegularCategory()
    var
        GLAccountMappingLine: Record "G/L Account Mapping Line";
        StandardAccountCategory: Record "Standard Account Category";
        StandardAccount: Record "Standard Account";
        AuditFileExportHeader: Record "Audit File Export Header";
        TempBlob: Codeunit "Temp Blob";
        NamespacePrefix, NamespaceUri : Text;
        CategoryCode: Code[20];
        GLAccountNo: Code[20];
        StandardAccountNo: Code[20];
    begin
        // [SCENARIO] Export G/L Account with regular category (<=20 chars) exports the No. value in GroupingCategory XML node
        Initialize();

        SAFTTestsHelper.CreateGLAccMappingWithLine(GLAccountMappingLine);

        // [GIVEN] Standard Account Category with regular No. (no Extended No.)
        CategoryCode := 'REGULARCAT001';
        StandardAccountCategory.Init();
        StandardAccountCategory."Standard Account Type" := "Standard Account Type"::"Standard Account SAF-T";
        StandardAccountCategory."No." := CategoryCode;
        StandardAccountCategory."Extended No." := '';
        if StandardAccountCategory.Insert() then;

        // [GIVEN] Standard Account linked to the category
        StandardAccountNo := 'STDACC002';
        StandardAccount.Init();
        StandardAccount.Type := "Standard Account Type"::"Standard Account SAF-T";
        StandardAccount."Category No." := CategoryCode;
        StandardAccount."No." := StandardAccountNo;
        if StandardAccount.Insert() then;

        // [GIVEN] G/L Account mapped to the standard account with category
        GLAccountNo := LibraryERM.CreateGLAccountNo();
        GLAccountMappingLine.Init();
        GLAccountMappingLine.Validate("G/L Account Mapping Code", GLAccountMappingLine."G/L Account Mapping Code");
        GLAccountMappingLine.Validate("G/L Account No.", GLAccountNo);
        GLAccountMappingLine.Validate("Standard Account Type", "Standard Account Type"::"Standard Account SAF-T");
        GLAccountMappingLine.Validate("Standard Account Category No.", CategoryCode);
        GLAccountMappingLine.Validate("Standard Account No.", StandardAccountNo);
        GLAccountMappingLine.Insert(true);

        // [GIVEN] Audit File Export document
        SAFTTestsHelper.CreateAuditFileExportDoc(AuditFileExportHeader, WorkDate(), WorkDate(), false);

        // [WHEN] Start export
        SAFTTestsHelper.StartExport(AuditFileExportHeader);

        // [THEN] The master file contains GroupingCategory with the regular category code
        GetAuditFileContent(AuditFileExportHeader.ID, 1, TempBlob);
        XmlDataHandlingSAFTTest.GetAuditFileNamespace(NamespacePrefix, NamespaceUri);
        LibraryXPathXMLReader.InitializeWithBlob(TempBlob, NamespaceUri);
        LibraryXPathXMLReader.VerifyNodeValueByXPath(
            '/AuditFile/MasterFiles/GeneralLedgerAccounts/Account[ns:AccountID="' + GLAccountNo + '"]/GroupingCategory',
            CategoryCode);
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerYes,MessageHandler')]
    procedure ExportGLAccountWithExtendedGroupingCode()
    var
        GLAccountMappingLine: Record "G/L Account Mapping Line";
        StandardAccountCategory: Record "Standard Account Category";
        StandardAccount: Record "Standard Account";
        AuditFileExportHeader: Record "Audit File Export Header";
        TempBlob: Codeunit "Temp Blob";
        NamespacePrefix, NamespaceUri : Text;
        ExtendedAccountNo: Text[500];
        CategoryCode: Code[20];
        GLAccountNo: Code[20];
        StandardAccountNo: Code[20];
    begin
        // [FEATURE] [AI test 0.3]
        // [SCENARIO 620827] Export G/L Account with extended grouping code exports the original long value in GroupingCode XML node
        Initialize();

        // [GIVEN] G/L Account Mapping with line
        SAFTTestsHelper.CreateGLAccMappingWithLine(GLAccountMappingLine);

        // [GIVEN] Standard Account Category "SC"
        CategoryCode := CopyStr(LibraryUtility.GenerateRandomAlphabeticText(20, 0), 1, MaxStrLen(CategoryCode));
        StandardAccountCategory.Init();
        StandardAccountCategory."Standard Account Type" := "Standard Account Type"::"Standard Account SAF-T";
        StandardAccountCategory."No." := CategoryCode;
        if StandardAccountCategory.Insert() then;

        // [GIVEN] Standard Account "SA" with Extended No. = "X"
        ExtendedAccountNo := CopyStr(LibraryUtility.GenerateRandomAlphabeticText(500, 0), 1, MaxStrLen(ExtendedAccountNo));
        StandardAccountNo := CopyStr(LibraryUtility.GenerateRandomAlphabeticText(20, 0), 1, MaxStrLen(StandardAccountNo));
        StandardAccount.Init();
        StandardAccount.Type := "Standard Account Type"::"Standard Account SAF-T";
        StandardAccount."Category No." := CategoryCode;
        StandardAccount."No." := StandardAccountNo;
        StandardAccount."Extended No." := ExtendedAccountNo;
        StandardAccount.Insert();

        // [GIVEN] G/L Account mapped to "SA" with category "SC"
        GLAccountNo := LibraryERM.CreateGLAccountNo();
        GLAccountMappingLine.Init();
        GLAccountMappingLine.Validate("G/L Account Mapping Code", GLAccountMappingLine."G/L Account Mapping Code");
        GLAccountMappingLine.Validate("G/L Account No.", GLAccountNo);
        GLAccountMappingLine.Validate("Standard Account Type", "Standard Account Type"::"Standard Account SAF-T");
        GLAccountMappingLine.Validate("Standard Account Category No.", CategoryCode);
        GLAccountMappingLine.Validate("Standard Account No.", StandardAccountNo);
        GLAccountMappingLine.Insert(true);

        // [GIVEN] Audit File Export document
        SAFTTestsHelper.CreateAuditFileExportDoc(AuditFileExportHeader, WorkDate(), WorkDate(), false);

        // [WHEN] Start export
        SAFTTestsHelper.StartExport(AuditFileExportHeader);

        // [THEN] GroupingCode XML node contains the extended value "X"
        GetAuditFileContent(AuditFileExportHeader.ID, 1, TempBlob);
        XmlDataHandlingSAFTTest.GetAuditFileNamespace(NamespacePrefix, NamespaceUri);
        LibraryXPathXMLReader.InitializeWithBlob(TempBlob, NamespaceUri);
        LibraryXPathXMLReader.VerifyNodeValueByXPath(
            '/AuditFile/MasterFiles/GeneralLedgerAccounts/Account[ns:AccountID="' + GLAccountNo + '"]/GroupingCode',
            ExtendedAccountNo);
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerYes,MessageHandler')]
    procedure ExportGLAccountWithRegularGroupingCode()
    var
        GLAccountMappingLine: Record "G/L Account Mapping Line";
        StandardAccountCategory: Record "Standard Account Category";
        StandardAccount: Record "Standard Account";
        AuditFileExportHeader: Record "Audit File Export Header";
        TempBlob: Codeunit "Temp Blob";
        NamespacePrefix, NamespaceUri : Text;
        CategoryCode: Code[20];
        GLAccountNo: Code[20];
        StandardAccountNo: Code[20];
    begin
        // [FEATURE] [AI test 0.3]
        // [SCENARIO 620827] Export G/L Account with regular grouping code exports the No. value in GroupingCode XML node
        Initialize();

        // [GIVEN] G/L Account Mapping with line
        SAFTTestsHelper.CreateGLAccMappingWithLine(GLAccountMappingLine);

        // [GIVEN] Standard Account Category "SC"
        CategoryCode := CopyStr(LibraryUtility.GenerateRandomAlphabeticText(20, 0), 1, MaxStrLen(CategoryCode));
        StandardAccountCategory.Init();
        StandardAccountCategory."Standard Account Type" := "Standard Account Type"::"Standard Account SAF-T";
        StandardAccountCategory."No." := CategoryCode;
        if StandardAccountCategory.Insert() then;

        // [GIVEN] Standard Account "SA" with blank Extended No.
        StandardAccountNo := CopyStr(LibraryUtility.GenerateRandomAlphabeticText(20, 0), 1, MaxStrLen(StandardAccountNo));
        StandardAccount.Init();
        StandardAccount.Type := "Standard Account Type"::"Standard Account SAF-T";
        StandardAccount."Category No." := CategoryCode;
        StandardAccount."No." := StandardAccountNo;
        StandardAccount."Extended No." := '';
        StandardAccount.Insert();

        // [GIVEN] G/L Account mapped to "SA" with category "SC"
        GLAccountNo := LibraryERM.CreateGLAccountNo();
        GLAccountMappingLine.Init();
        GLAccountMappingLine.Validate("G/L Account Mapping Code", GLAccountMappingLine."G/L Account Mapping Code");
        GLAccountMappingLine.Validate("G/L Account No.", GLAccountNo);
        GLAccountMappingLine.Validate("Standard Account Type", "Standard Account Type"::"Standard Account SAF-T");
        GLAccountMappingLine.Validate("Standard Account Category No.", CategoryCode);
        GLAccountMappingLine.Validate("Standard Account No.", StandardAccountNo);
        GLAccountMappingLine.Insert(true);

        // [GIVEN] Audit File Export document
        SAFTTestsHelper.CreateAuditFileExportDoc(AuditFileExportHeader, WorkDate(), WorkDate(), false);

        // [WHEN] Start export
        SAFTTestsHelper.StartExport(AuditFileExportHeader);

        // [THEN] GroupingCode XML node contains the regular account No.
        GetAuditFileContent(AuditFileExportHeader.ID, 1, TempBlob);
        XmlDataHandlingSAFTTest.GetAuditFileNamespace(NamespacePrefix, NamespaceUri);
        LibraryXPathXMLReader.InitializeWithBlob(TempBlob, NamespaceUri);
        LibraryXPathXMLReader.VerifyNodeValueByXPath(
            '/AuditFile/MasterFiles/GeneralLedgerAccounts/Account[ns:AccountID="' + GLAccountNo + '"]/GroupingCode',
            StandardAccountNo);
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerYes,MessageHandler')]
    procedure ExportWithDefaultExportOptionsKeepsFileContent()
    var
        GLAccountMappingLine: Record "G/L Account Mapping Line";
        AuditFileExportHeader: Record "Audit File Export Header";
        GenJournalLine: Record "Gen. Journal Line";
        ApplicationSystemConstants: Codeunit "Application System Constants";
        TempBlob: Codeunit "Temp Blob";
    begin
        // [FEATURE] [Export Options]
        // [SCENARIO 650146] Export options that are not enabled do not change the content of the xml files
        Initialize();
        DeleteEntries();
        ClearSourceCode();

        // [GIVEN] SAF-T modification which does not enable any export option
        // [GIVEN] Posted G/L entries for a mapped G/L Account
        SAFTTestsHelper.CreateGLAccMappingWithLine(GLAccountMappingLine);
        CreateAndPostGenJnlLine(
            GenJournalLine, "Gen. Journal Account Type"::"G/L Account", GLAccountMappingLine."G/L Account No.", LibraryRandom.RandDecInRange(100, 200, 2));
        SAFTTestsHelper.CreateAuditFileExportDoc(AuditFileExportHeader, WorkDate(), WorkDate(), false);

        // [WHEN] Start export
        SAFTTestsHelper.StartExport(AuditFileExportHeader);

        // [THEN] Master data file has audit file version 1.0, no selection dates and no general ledger entries
        GetAuditFileContent(AuditFileExportHeader.ID, 1, TempBlob);
        InitializeXmlReader(TempBlob);
        LibraryXPathXMLReader.VerifyNodeValueByXPath('/AuditFile/Header/AuditFileVersion', '1.0');
        LibraryXPathXMLReader.VerifyNodeValueByXPath('/AuditFile/Header/SoftwareVersion', ApplicationSystemConstants.ApplicationVersion());
        LibraryXPathXMLReader.VerifyNodeAbsence('/AuditFile/Header/SelectionCriteria/SelectionStartDate');
        LibraryXPathXMLReader.VerifyNodeAbsence('/AuditFile/GeneralLedgerEntries');

        // [THEN] G/L entries file has no master files, no SystemID and no currency information for amounts in local currency
        GetAuditFileContent(AuditFileExportHeader.ID, 2, TempBlob);
        InitializeXmlReader(TempBlob);
        LibraryXPathXMLReader.VerifyNodeAbsence('/AuditFile/MasterFiles');
        LibraryXPathXMLReader.VerifyNodeAbsence('/AuditFile/GeneralLedgerEntries/Journal/Transaction/SystemID');
        LibraryXPathXMLReader.VerifyNodeAbsence('/AuditFile/GeneralLedgerEntries/Journal/Transaction/Line/DebitAmount/CurrencyCode');
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerYes,MessageHandler')]
    procedure ExportWithAllExportOptionsMasterDataAndGLEntries()
    var
        GLAccountMappingLine: Record "G/L Account Mapping Line";
        AuditFileExportHeader: Record "Audit File Export Header";
        GenJournalLine: Record "Gen. Journal Line";
        GeneralLedgerSetup: Record "General Ledger Setup";
        TempBlob: Codeunit "Temp Blob";
    begin
        // [FEATURE] [Export Options]
        // [SCENARIO 650146] Every xml file contains master files and general ledger entries when the export options require it
        Initialize();
        DeleteEntries();
        ClearSourceCode();

        // [GIVEN] SAF-T modification which enables all export options with audit file version 2.1
        XmlDataHandlingSAFTTest.EnableAllExportOptions('2.1', 'AJ');

        // [GIVEN] Posted G/L entries for a mapped G/L Account
        SAFTTestsHelper.CreateGLAccMappingWithLine(GLAccountMappingLine);
        CreateAndPostGenJnlLine(
            GenJournalLine, "Gen. Journal Account Type"::"G/L Account", GLAccountMappingLine."G/L Account No.", LibraryRandom.RandDecInRange(100, 200, 2));
        SAFTTestsHelper.CreateAuditFileExportDoc(AuditFileExportHeader, WorkDate(), WorkDate(), false);

        // [WHEN] Start export
        SAFTTestsHelper.StartExport(AuditFileExportHeader);

        // [THEN] Master data file has audit file version 2.1, selection dates and general ledger entries with an empty journal
        GetAuditFileContent(AuditFileExportHeader.ID, 1, TempBlob);
        InitializeXmlReader(TempBlob);
        LibraryXPathXMLReader.VerifyNodeValueByXPath('/AuditFile/Header/AuditFileVersion', '2.1');
        LibraryXPathXMLReader.VerifyNodeValueByXPath('/AuditFile/Header/SoftwareVersion', GetMajorMinorSAFTAppVersion());
        LibraryXPathXMLReader.VerifyNodeValueByXPath('/AuditFile/Header/SelectionCriteria/SelectionStartDate', Format(WorkDate(), 0, 9));
        LibraryXPathXMLReader.VerifyNodeValueByXPath('/AuditFile/Header/SelectionCriteria/SelectionEndDate', Format(WorkDate(), 0, 9));
        LibraryXPathXMLReader.VerifyNodeValueByXPath('/AuditFile/GeneralLedgerEntries/NumberOfEntries', '0');
        LibraryXPathXMLReader.VerifyNodeValueByXPath('/AuditFile/GeneralLedgerEntries/Journal/JournalID', 'GL');
        LibraryXPathXMLReader.VerifyNodeValueByXPath('/AuditFile/GeneralLedgerEntries/Journal/Type', 'GL');
        LibraryXPathXMLReader.VerifyNodeAbsence('/AuditFile/GeneralLedgerEntries/Journal/Transaction');

        // [THEN] G/L entries file has the G/L accounts and the tax table in the master files
        GetAuditFileContent(AuditFileExportHeader.ID, 2, TempBlob);
        InitializeXmlReader(TempBlob);
        LibraryXPathXMLReader.VerifyNodeValueByXPath(
            '/AuditFile/MasterFiles/GeneralLedgerAccounts/Account[ns:AccountID="' + GLAccountMappingLine."G/L Account No." + '"]/AccountID',
            GLAccountMappingLine."G/L Account No.");
        LibraryXPathXMLReader.VerifyNodeValueByXPath('/AuditFile/MasterFiles/TaxTable/TaxTableEntry/TaxType', 'VAT');

        // [THEN] Transaction has SystemID with the transaction number
        LibraryXPathXMLReader.VerifyNodeValueByXPath(
            '/AuditFile/GeneralLedgerEntries/Journal/Transaction/SystemID', Format(GetPostedDocTransactionNo(GenJournalLine."Document No.")));

        // [THEN] Amounts in local currency have currency code, currency amount and exchange rate
        GeneralLedgerSetup.Get();
        LibraryXPathXMLReader.VerifyNodeValueByXPath(
            '/AuditFile/GeneralLedgerEntries/Journal/Transaction/Line/DebitAmount/CurrencyCode', GeneralLedgerSetup."LCY Code");
        LibraryXPathXMLReader.VerifyNodeValueByXPath(
            '/AuditFile/GeneralLedgerEntries/Journal/Transaction/Line/DebitAmount/CurrencyAmount', GetSAFTMonetaryDecimal(Abs(GenJournalLine."Amount (LCY)")));
        LibraryXPathXMLReader.VerifyNodeValueByXPath('/AuditFile/GeneralLedgerEntries/Journal/Transaction/Line/DebitAmount/ExchangeRate', '1');
        LibraryXPathXMLReader.VerifyNodeValueByXPath('/AuditFile/GeneralLedgerEntries/Journal/Transaction/Line/CreditAmount/ExchangeRate', '1');
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerYes,MessageHandler')]
    procedure ExportWithAllExportOptionsSourceDocuments()
    var
        GLAccountMappingLine: Record "G/L Account Mapping Line";
        AuditFileExportHeader: Record "Audit File Export Header";
        SalesInvoiceHeader: Record "Sales Invoice Header";
        PurchInvHeader: Record "Purch. Inv. Header";
        SalesInvoiceLine: Record "Sales Invoice Line";
        PurchInvLine: Record "Purch. Inv. Line";
        GeneralPostingSetup: Record "General Posting Setup";
        TempBlob: Codeunit "Temp Blob";
    begin
        // [FEATURE] [Export Options]
        // [SCENARIO 650146] Source documents file has invoice line accounts and the mandatory sections when the export options require it
        Initialize();
        DeleteEntries();
        SalesInvoiceHeader.DeleteAll();
        PurchInvHeader.DeleteAll();
        ClearSourceCode();

        // [GIVEN] SAF-T modification which enables all export options
        XmlDataHandlingSAFTTest.EnableAllExportOptions('2.1', 'AJ');

        // [GIVEN] Posted sales and purchase invoices
        SAFTTestsHelper.CreateGLAccMappingWithLine(GLAccountMappingLine);
        CreateAndPostSalesOrder(SalesInvoiceLine);
        CreateAndPostPurchaseOrder(PurchInvLine);
        SAFTTestsHelper.CreateAuditFileExportDoc(AuditFileExportHeader, WorkDate(), WorkDate(), false);

        // [WHEN] Start export
        SAFTTestsHelper.StartExport(AuditFileExportHeader);

        // [THEN] Source documents file has master files and general ledger entries with an empty journal
        GetAuditFileContent(AuditFileExportHeader.ID, 3, TempBlob);
        InitializeXmlReader(TempBlob);
        LibraryXPathXMLReader.VerifyNodeValueByXPath('/AuditFile/MasterFiles/TaxTable/TaxTableEntry/TaxType', 'VAT');
        LibraryXPathXMLReader.VerifyNodeValueByXPath('/AuditFile/GeneralLedgerEntries/NumberOfEntries', '0');
        LibraryXPathXMLReader.VerifyNodeValueByXPath('/AuditFile/GeneralLedgerEntries/Journal/JournalID', 'GL');

        // [THEN] Invoice lines have the G/L account from the posted G/L entries
        GeneralPostingSetup.Get(SalesInvoiceLine."Gen. Bus. Posting Group", SalesInvoiceLine."Gen. Prod. Posting Group");
        LibraryXPathXMLReader.VerifyNodeValueByXPath('/AuditFile/SourceDocuments/SalesInvoices/Invoice/Line/AccountID', GeneralPostingSetup."Sales Account");
        GeneralPostingSetup.Get(PurchInvLine."Gen. Bus. Posting Group", PurchInvLine."Gen. Prod. Posting Group");
        LibraryXPathXMLReader.VerifyNodeValueByXPath('/AuditFile/SourceDocuments/PurchaseInvoices/Invoice/Line/AccountID', GeneralPostingSetup."Purch. Account");

        // [THEN] Invoice line amounts in local currency have currency information
        LibraryXPathXMLReader.VerifyNodeValueByXPath(
            '/AuditFile/SourceDocuments/SalesInvoices/Invoice/Line/InvoiceLineAmount/CurrencyAmount', GetSAFTMonetaryDecimal(SalesInvoiceLine.Amount));
        LibraryXPathXMLReader.VerifyNodeValueByXPath('/AuditFile/SourceDocuments/SalesInvoices/Invoice/Line/InvoiceLineAmount/ExchangeRate', '1');
        LibraryXPathXMLReader.VerifyNodeValueByXPath('/AuditFile/SourceDocuments/SalesInvoices/Invoice/DocumentTotals/TaxInformationTotals/TaxAmount/ExchangeRate', '1');
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerYes,MessageHandler')]
    procedure InvoiceLineAccountIsTakenFromPostedGLEntries()
    var
        GLAccountMappingLine: Record "G/L Account Mapping Line";
        SalesInvoiceHeader: Record "Sales Invoice Header";
        SalesInvoiceLine: Record "Sales Invoice Line";
        GeneralPostingSetup: Record "General Posting Setup";
        SAFTDataMgt: Codeunit "SAF-T Data Mgt.";
        PostedSalesAccountNo: Code[20];
    begin
        // [FEATURE] [Export Options]
        // [SCENARIO 650146] Invoice line account is the account of the posted G/L entries when the posting setup was changed after posting
        Initialize();

        // [GIVEN] Posted sales invoice with the sales account "A" from the general posting setup
        SAFTTestsHelper.CreateGLAccMappingWithLine(GLAccountMappingLine);
        CreateAndPostSalesOrder(SalesInvoiceLine);
        SalesInvoiceHeader.Get(SalesInvoiceLine."Document No.");
        GeneralPostingSetup.Get(SalesInvoiceLine."Gen. Bus. Posting Group", SalesInvoiceLine."Gen. Prod. Posting Group");
        PostedSalesAccountNo := GeneralPostingSetup."Sales Account";

        // [GIVEN] Sales account in the general posting setup changed to "B" after posting
        GeneralPostingSetup.Validate("Sales Account", LibraryERM.CreateGLAccountNo());
        GeneralPostingSetup.Modify(true);

        // [WHEN] Get the account of the invoice line
        // [THEN] The account is "A"
        Assert.AreEqual(
            PostedSalesAccountNo, SAFTDataMgt.GetSalesInvoiceLineAccount(SalesInvoiceLine, SalesInvoiceHeader."Posting Date"),
            'Invoice line account must be taken from the posted G/L entries.');
    end;

    [Test]
    procedure JournalTypeDefaultsToSAFTSourceCode()
    var
        SAFTExportOptions: Codeunit "Xml Helper SAF-T Public";
    begin
        // [FEATURE] [Export Options]
        // [SCENARIO 650146] Journal type is the SAF-T source code unless a journal type is set for the source code
        // [GIVEN] Export options with default values
        // [THEN] Audit file version is 1.0 and the journal type of source code A is A
        Assert.AreEqual('1.0', SAFTExportOptions.GetAuditFileVersion(), 'Default audit file version must be 1.0.');
        Assert.AreEqual('A', SAFTExportOptions.GetJournalType('A'), 'Journal type must default to the SAF-T source code.');

        // [WHEN] Set journal type AJ for source code A
        SAFTExportOptions.SetJournalType('A', 'AJ');

        // [THEN] Journal type of source code A is AJ and journal type of source code GL is still GL
        Assert.AreEqual('AJ', SAFTExportOptions.GetJournalType('A'), 'Journal type must be taken from the export options.');
        Assert.AreEqual('GL', SAFTExportOptions.GetJournalType('GL'), 'Journal type of other source codes must not change.');
    end;

    local procedure GetMajorMinorSAFTAppVersion(): Text
    var
        SAFTAppInfo: ModuleInfo;
    begin
        NavApp.GetModuleInfo(SAFTAppIdTxt, SAFTAppInfo);
        exit(StrSubstNo('%1.%2', SAFTAppInfo.AppVersion.Major(), SAFTAppInfo.AppVersion.Minor()));
    end;

    local procedure CreateFixedAssetWithDepreciationBook(var FixedAsset: Record "Fixed Asset") DepreciationBookCode: Code[10]
    var
        FADepreciationBook: Record "FA Depreciation Book";
        LibraryFixedAsset: Codeunit "Library - Fixed Asset";
    begin
        LibraryFixedAsset.CreateFAWithPostingGroup(FixedAsset);
        DepreciationBookCode := LibraryFixedAsset.GetDefaultDeprBook();
        if not FADepreciationBook.Get(FixedAsset."No.", DepreciationBookCode) then
            LibraryFixedAsset.CreateFADepreciationBook(FADepreciationBook, FixedAsset."No.", DepreciationBookCode);
        FADepreciationBook."FA Posting Group" := FixedAsset."FA Posting Group";
        FADepreciationBook.Modify();
    end;

    local procedure MockFALedgerEntry(FANo: Code[20]; DepreciationBookCode: Code[10]; FAPostingType: Enum "FA Ledger Entry FA Posting Type"; PostingDate: Date; Amount: Decimal; GenPostingType: Enum "General Posting Type")
    var
        FALedgerEntry: Record "FA Ledger Entry";
        EntryNo: Integer;
    begin
        if FALedgerEntry.FindLast() then
            EntryNo := FALedgerEntry."Entry No.";
        FALedgerEntry.Init();
        FALedgerEntry."Entry No." := EntryNo + 1;
        FALedgerEntry."FA No." := FANo;
        FALedgerEntry."Depreciation Book Code" := DepreciationBookCode;
        FALedgerEntry."FA Posting Type" := FAPostingType;
        FALedgerEntry."Posting Date" := PostingDate;
        FALedgerEntry."FA Posting Date" := PostingDate;
        FALedgerEntry."Document Date" := PostingDate;
        FALedgerEntry."Document No." := LibraryUtility.GenerateGUID();
        FALedgerEntry.Amount := Amount;
        FALedgerEntry."Amount (LCY)" := Amount;
        FALedgerEntry."Gen. Posting Type" := GenPostingType;
        FALedgerEntry."Part of Book Value" := true;
        FALedgerEntry.Insert();
    end;

    local procedure InitializeXmlReader(var TempBlob: Codeunit "Temp Blob")
    var
        NamespacePrefix: Text;
        NamespaceUri: Text;
    begin
        XmlDataHandlingSAFTTest.GetAuditFileNamespace(NamespacePrefix, NamespaceUri);
        LibraryXPathXMLReader.InitializeWithBlob(TempBlob, NamespaceUri);
    end;

    local procedure Initialize()
    begin
        XmlDataHandlingSAFTTest.ResetExportOptions();
        if IsInitialized then
            exit;

        BindSubscription(SAFTTestsHelper);    // IsSIEFeatureEnabled returns true, see EnableSIEFeatureOnInitializeFeatureDataUpdateStatus
        SAFTTestsHelper.SetupSAFT();
        Commit();

        IsInitialized := true;
    end;

    local procedure CreateAndPostGenJnlLine(var GenJournalLine: Record "Gen. Journal Line"; AccountType: Enum "Gen. Journal Account Type"; AccountNo: Code[20]; Amount: Decimal)
    var
        GenJournalBatch: Record "Gen. Journal Batch";
    begin
        CreateGenJnlBatch(GenJournalBatch);
        LibraryERM.CreateGeneralJnlLine(
            GenJournalLine, GenJournalBatch."Journal Template Name", GenJournalBatch.Name,
            "Gen. Journal Document Type"::Payment, AccountType, AccountNo, Amount);
        LibraryERM.PostGeneralJnlLine(GenJournalLine);
    end;

    local procedure CreateAndPostGenJnlLineWithPostingDateDocNo(var GenJournalLine: Record "Gen. Journal Line"; PostingDate: Date; DocNo: Code[20]; AccountType: Enum "Gen. Journal Account Type"; AccountNo: Code[20]; Amount: Decimal)
    var
        GenJournalBatch: Record "Gen. Journal Batch";
    begin
        CreateGenJnlBatch(GenJournalBatch);
        LibraryERM.CreateGeneralJnlLine(
            GenJournalLine, GenJournalBatch."Journal Template Name", GenJournalBatch.Name,
            "Gen. Journal Document Type"::Payment, AccountType, AccountNo, Amount);
        GenJournalLine.Validate("Posting Date", PostingDate);
        GenJournalLine.Validate("Document No.", DocNo);
        GenJournalLine.Modify(true);
        LibraryERM.PostGeneralJnlLine(GenJournalLine);
    end;

    local procedure CreateGenJnlBatch(var GenJournalBatch: Record "Gen. Journal Batch")
    var
        GenJournalTemplate: Record "Gen. Journal Template";
        GLAccount: Record "G/L Account";
    begin
        LibraryERM.CreateGenJournalTemplate(GenJournalTemplate);
        LibraryERM.CreateGenJournalBatch(GenJournalBatch, GenJournalTemplate.Name);
        GenJournalBatch.Validate("Bal. Account Type", "Gen. Journal Account Type"::"Bank Account");
        // A new posting group with a G/L account is used so the test does not depend on the bank account posting groups in the demo data
        LibraryERM.CreateGLAccount(GLAccount);
        GenJournalBatch.Validate("Bal. Account No.", LibraryERM.CreateBankAccountNoWithNewPostingGroup(GLAccount));
        GenJournalBatch.Modify(true);
    end;

    local procedure CreateAndPostSalesOrder(var SalesInvoiceLine: Record "Sales Invoice Line")
    var
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        PostedDocNo: Code[20];
    begin
        LibrarySales.CreateSalesHeader(SalesHeader, "Sales Document Type"::Order, LibrarySales.CreateCustomerNo());
        LibrarySales.CreateSalesLine(SalesLine, SalesHeader, "Sales Line Type"::Item, LibraryInventory.CreateItemNo(), LibraryRandom.RandDecInRange(10, 20, 2));
        SalesLine.Validate("Unit Price", LibraryRandom.RandDecInRange(100, 200, 2));
        SalesLine.Modify(true);
        PostedDocNo := LibrarySales.PostSalesDocument(SalesHeader, true, true);
        SalesInvoiceLine.SetRange("Document No.", PostedDocNo);
        SalesInvoiceLine.FindFirst();
    end;

    local procedure CreateAndPostPurchaseOrder(var PurchInvLine: Record "Purch. Inv. Line")
    var
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        PostedDocNo: Code[20];
    begin
        LibraryPurchase.CreatePurchHeader(PurchaseHeader, "Purchase Document Type"::Order, LibraryPurchase.CreateVendorNo());
        LibraryPurchase.CreatePurchaseLine(PurchaseLine, PurchaseHeader, "Purchase Line Type"::Item, LibraryInventory.CreateItemNo(), LibraryRandom.RandDecInRange(10, 20, 2));
        PurchaseLine.Validate("Direct Unit Cost", LibraryRandom.RandDecInRange(100, 200, 2));
        PurchaseLine.Modify(true);
        PostedDocNo := LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, true);
        PurchInvLine.SetRange("Document No.", PostedDocNo);
        PurchInvLine.FindFirst();
    end;

    local procedure DeleteEntries()
    var
        GLEntry: Record "G/L Entry";
        VATEntry: Record "VAT Entry";
        ValueEntry: Record "Value Entry";
        CostEntry: Record "Cost Entry";
        CustLedgerEntry: Record "Cust. Ledger Entry";
        DetailedCustLedgEntry: Record "Detailed Cust. Ledg. Entry";
        VendorLedgerEntry: Record "Vendor Ledger Entry";
        DetailedVendorLedgEntry: Record "Detailed Vendor Ledg. Entry";
        BankAccLedgEntry: Record "Bank Account Ledger Entry";
        GLEntryVATEntryLink: Record "G/L Entry - VAT Entry Link";
    begin
        GLEntry.DeleteAll();
        VATEntry.DeleteAll();
        ValueEntry.DeleteAll();
        CostEntry.DeleteAll();
        CustLedgerEntry.DeleteAll();
        DetailedCustLedgEntry.DeleteAll();
        VendorLedgerEntry.DeleteAll();
        DetailedVendorLedgEntry.DeleteAll();
        BankAccLedgEntry.DeleteAll();
        GLEntryVATEntryLink.DeleteAll();
    end;

    local procedure GetPostedDocTransactionNo(DocumentNo: Code[20]): Integer
    var
        GLEntry: Record "G/L Entry";
    begin
        GLEntry.SetRange("Document No.", DocumentNo);
        GLEntry.FindLast();
        exit(GLEntry."Transaction No.");
    end;

    local procedure GetAuditFileContent(ExportID: Integer; FileNo: Integer; var TempBlob: Codeunit "Temp Blob")
    var
        AuditFile: Record "Audit File";
        FileInStream: InStream;
        BlobOutStream: OutStream;
    begin
        Clear(TempBlob);
        AuditFile.Get(ExportID, FileNo);
        AuditFile.CalcFields("File Content");
        AuditFile."File Content".CreateInStream(FileInStream);
        TempBlob.CreateOutStream(BlobOutStream);
        CopyStream(BlobOutStream, FileInStream);
    end;

    local procedure GetSAFTMonetaryDecimal(InputDecimal: Decimal): Text
    begin
        InputDecimal := Round(InputDecimal, 0.01);
        exit(Format(InputDecimal, 0, 9));
    end;

    local procedure VerifyAuditFileCountAndNames(AuditFileExportHeader: Record "Audit File Export Header"; AuditFileNamesStart: Text; AuditFileNamesEnd: List of [Text])
    var
        AuditFile: Record "Audit File";
        i: Integer;
    begin
        AuditFile.SetRange("Export ID", AuditFileExportHeader.ID);
        Assert.RecordCount(AuditFile, AuditFileNamesEnd.Count());

        for i := 1 to AuditFile.Count() do begin
            AuditFile.Get(AuditFileExportHeader.ID, i);
            Assert.IsTrue(AuditFile."File Name".StartsWith(AuditFileNamesStart), StrSubstNo(FileNameStartErrLbl, AuditFileNamesStart));
            Assert.IsTrue(AuditFile."File Name".EndsWith(AuditFileNamesEnd.Get(i)), StrSubstNo(FileNameEndErrLbl, AuditFileNamesEnd.Get(i)));
        end;
    end;

    local procedure VerifyAuditFileWithMasterData(var TempBlob: Codeunit "Temp Blob"; HeaderComment: Text[250]; CustomerNo: Code[20]; VendorNo: Code[20])
    var
        CompanyInformation: Record "Company Information";
        GLAccount: Record "G/L Account";
        Customer: Record Customer;
        Vendor: Record Vendor;
        VATPostingSetup: Record "VAT Posting Setup";
        NamespacePrefix: Text;
        NamespaceUri: Text;
    begin
        CompanyInformation.Get();
        GLAccount.SetRange("Account Type", "G/L Account Type"::Posting);
        GLAccount.FindFirst();
        Customer.Get(CustomerNo);
        Vendor.Get(VendorNo);
#pragma warning disable AA0210
        VATPostingSetup.SetFilter("Sales VAT Account", '<>%1', '');
#pragma warning restore AA0210
        VATPostingSetup.FindFirst();

        XmlDataHandlingSAFTTest.GetAuditFileNamespace(NamespacePrefix, NamespaceUri);
        LibraryXPathXMLReader.InitializeWithBlob(TempBlob, NamespaceUri);
        LibraryXPathXMLReader.VerifyNodeValueByXPath('/AuditFile/Header/Company/Name', CompanyInformation.Name);
        LibraryXPathXMLReader.VerifyNodeValueByXPath('/AuditFile/Header/HeaderComment', HeaderComment);
        LibraryXPathXMLReader.VerifyNodeValueByXPath('/AuditFile/MasterFiles/GeneralLedgerAccounts/Account/AccountID', GLAccount."No.");
        LibraryXPathXMLReader.VerifyNodeValueByXPath('/AuditFile/MasterFiles/Customers/Customer/Name', Customer.Name);
        LibraryXPathXMLReader.VerifyNodeValueByXPath('/AuditFile/MasterFiles/Suppliers/Supplier/Name', Vendor.Name);
        LibraryXPathXMLReader.VerifyNodeValueByXPath('/AuditFile/MasterFiles/TaxTable/TaxTableEntry/TaxCodeDetails/Description', VATPostingSetup.Description);
    end;

    local procedure VerifyAuditFileWithGLEntries(var TempBlob: Codeunit "Temp Blob"; GenJournalLine: Record "Gen. Journal Line")
    var
        NamespacePrefix: Text;
        NamespaceUri: Text;
    begin
        XmlDataHandlingSAFTTest.GetAuditFileNamespace(NamespacePrefix, NamespaceUri);
        LibraryXPathXMLReader.InitializeWithBlob(TempBlob, NamespaceUri);
        LibraryXPathXMLReader.VerifyNodeValueByXPath(
            '/AuditFile/GeneralLedgerEntries/Journal/Transaction/TransactionID',
            GenJournalLine."Document No." + Format(GenJournalLine."Posting Date", 0, '<Day,2><Month,2><Year,2>'));
        LibraryXPathXMLReader.VerifyNodeValueByXPath('/AuditFile/GeneralLedgerEntries/Journal/Transaction/TransactionDate', Format(GenJournalLine."Document Date", 0, 9));
        LibraryXPathXMLReader.VerifyNodeValueByXPath('/AuditFile/GeneralLedgerEntries/Journal/Transaction/TransactionType', Format(GenJournalLine."Document Type"));
        LibraryXPathXMLReader.VerifyNodeValueByXPath('/AuditFile/GeneralLedgerEntries/Journal/Transaction/Line/DebitAmount/Amount', GetSAFTMonetaryDecimal(Abs(GenJournalLine."Amount (LCY)")));
        LibraryXPathXMLReader.VerifyNodeValueByXPath('/AuditFile/GeneralLedgerEntries/Journal/Transaction/Line/CreditAmount/Amount', GetSAFTMonetaryDecimal(Abs(GenJournalLine."Amount (LCY)")));
    end;

    local procedure VerifyAuditFileWithSourceDocs(var TempBlob: Codeunit "Temp Blob"; SalesInvoiceLine: Record "Sales Invoice Line"; PurchInvLine: Record "Purch. Inv. Line"; GenJournalLineCust: Record "Gen. Journal Line"; GenJournalLineVend: Record "Gen. Journal Line")
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        PurchInvHeader: Record "Purch. Inv. Header";
        NamespacePrefix: Text;
        NamespaceUri: Text;
    begin
        XmlDataHandlingSAFTTest.GetAuditFileNamespace(NamespacePrefix, NamespaceUri);
        LibraryXPathXMLReader.InitializeWithBlob(TempBlob, NamespaceUri);

        SalesInvoiceHeader.Get(SalesInvoiceLine."Document No.");
        SalesInvoiceHeader.CalcFields(Amount, "Amount Including VAT");
        LibraryXPathXMLReader.VerifyNodeValueByXPath('/AuditFile/SourceDocuments/SalesInvoices/Invoice/InvoiceNo', SalesInvoiceLine."Document No.");
        LibraryXPathXMLReader.VerifyNodeValueByXPath('/AuditFile/SourceDocuments/SalesInvoices/Invoice/InvoiceDate', Format(SalesInvoiceHeader."Document Date", 0, 9));
        LibraryXPathXMLReader.VerifyNodeValueByXPath(
            '/AuditFile/SourceDocuments/SalesInvoices/Invoice/TransactionID',
            SalesInvoiceHeader."No." + Format(SalesInvoiceHeader."Posting Date", 0, '<Day,2><Month,2><Year,2>'));
        LibraryXPathXMLReader.VerifyNodeValueByXPath('/AuditFile/SourceDocuments/SalesInvoices/Invoice/Line/ProductCode', SalesInvoiceLine."No.");
        LibraryXPathXMLReader.VerifyNodeValueByXPath('/AuditFile/SourceDocuments/SalesInvoices/Invoice/Line/Quantity', Format(SalesInvoiceLine.Quantity, 0, 9));
        LibraryXPathXMLReader.VerifyNodeValueByXPath('/AuditFile/SourceDocuments/SalesInvoices/Invoice/Line/UnitPrice', GetSAFTMonetaryDecimal(SalesInvoiceLine."Unit Price"));
        LibraryXPathXMLReader.VerifyNodeValueByXPath('/AuditFile/SourceDocuments/SalesInvoices/Invoice/Line/InvoiceLineAmount/Amount', GetSAFTMonetaryDecimal(SalesInvoiceLine.Amount));
        LibraryXPathXMLReader.VerifyNodeValueByXPath('/AuditFile/SourceDocuments/SalesInvoices/Invoice/DocumentTotals/NetTotal', GetSAFTMonetaryDecimal(SalesInvoiceHeader.Amount));
        LibraryXPathXMLReader.VerifyNodeValueByXPath('/AuditFile/SourceDocuments/SalesInvoices/Invoice/DocumentTotals/GrossTotal', GetSAFTMonetaryDecimal(SalesInvoiceHeader."Amount Including VAT"));

        PurchInvHeader.Get(PurchInvLine."Document No.");
        PurchInvHeader.CalcFields(Amount, "Amount Including VAT");
        LibraryXPathXMLReader.VerifyNodeValueByXPath('/AuditFile/SourceDocuments/PurchaseInvoices/Invoice/InvoiceNo', PurchInvLine."Document No.");
        LibraryXPathXMLReader.VerifyNodeValueByXPath('/AuditFile/SourceDocuments/PurchaseInvoices/Invoice/InvoiceDate', Format(PurchInvHeader."Document Date", 0, 9));
        LibraryXPathXMLReader.VerifyNodeValueByXPath(
            '/AuditFile/SourceDocuments/PurchaseInvoices/Invoice/TransactionID',
            PurchInvHeader."No." + Format(PurchInvHeader."Posting Date", 0, '<Day,2><Month,2><Year,2>'));
        LibraryXPathXMLReader.VerifyNodeValueByXPath('/AuditFile/SourceDocuments/PurchaseInvoices/Invoice/Line/ProductCode', PurchInvLine."No.");
        LibraryXPathXMLReader.VerifyNodeValueByXPath('/AuditFile/SourceDocuments/PurchaseInvoices/Invoice/Line/Quantity', Format(PurchInvLine.Quantity, 0, 9));
        LibraryXPathXMLReader.VerifyNodeValueByXPath('/AuditFile/SourceDocuments/PurchaseInvoices/Invoice/Line/UnitPrice', GetSAFTMonetaryDecimal(PurchInvLine."Direct Unit Cost"));
        LibraryXPathXMLReader.VerifyNodeValueByXPath('/AuditFile/SourceDocuments/PurchaseInvoices/Invoice/Line/InvoiceLineAmount/Amount', GetSAFTMonetaryDecimal(PurchInvLine.Amount));
        LibraryXPathXMLReader.VerifyNodeValueByXPath('/AuditFile/SourceDocuments/PurchaseInvoices/Invoice/DocumentTotals/NetTotal', GetSAFTMonetaryDecimal(PurchInvHeader.Amount));
        LibraryXPathXMLReader.VerifyNodeValueByXPath('/AuditFile/SourceDocuments/PurchaseInvoices/Invoice/DocumentTotals/GrossTotal', GetSAFTMonetaryDecimal(PurchInvHeader."Amount Including VAT"));

        LibraryXPathXMLReader.VerifyNodeValueByXPathWithIndex('/AuditFile/SourceDocuments/Payments/Payment/PaymentRefNo', GenJournalLineCust."Document No.", 0);
        LibraryXPathXMLReader.VerifyNodeValueByXPathWithIndex('/AuditFile/SourceDocuments/Payments/Payment/TransactionDate', Format(GenJournalLineCust."Document Date", 0, 9), 0);
        LibraryXPathXMLReader.VerifyNodeValueByXPathWithIndex('/AuditFile/SourceDocuments/Payments/Payment/Line/CustomerID', GenJournalLineCust."Account No.", 0);
        LibraryXPathXMLReader.VerifyNodeValueByXPathWithIndex('/AuditFile/SourceDocuments/Payments/Payment/Line/PaymentLineAmount/Amount', GetSAFTMonetaryDecimal(GenJournalLineCust.Amount), 0);
        LibraryXPathXMLReader.VerifyNodeValueByXPathWithIndex('/AuditFile/SourceDocuments/Payments/Payment/DocumentTotals/GrossTotal', GetSAFTMonetaryDecimal(GenJournalLineCust.Amount), 0);

        LibraryXPathXMLReader.VerifyNodeValueByXPathWithIndex('/AuditFile/SourceDocuments/Payments/Payment/PaymentRefNo', GenJournalLineVend."Document No.", 1);
        LibraryXPathXMLReader.VerifyNodeValueByXPathWithIndex('/AuditFile/SourceDocuments/Payments/Payment/TransactionDate', Format(GenJournalLineVend."Document Date", 0, 9), 1);
        LibraryXPathXMLReader.VerifyNodeValueByXPathWithIndex('/AuditFile/SourceDocuments/Payments/Payment/Line/SupplierID', GenJournalLineVend."Account No.", 0);
        LibraryXPathXMLReader.VerifyNodeValueByXPathWithIndex('/AuditFile/SourceDocuments/Payments/Payment/Line/PaymentLineAmount/Amount', GetSAFTMonetaryDecimal(GenJournalLineVend.Amount), 1);
        LibraryXPathXMLReader.VerifyNodeValueByXPathWithIndex('/AuditFile/SourceDocuments/Payments/Payment/DocumentTotals/GrossTotal', GetSAFTMonetaryDecimal(GenJournalLineVend.Amount), 1);
    end;

    local procedure VerifyDataCheckPassed(var AuditFileExportHeader: Record "Audit File Export Header")
    var
        TempErrorMessage: Record "Error Message" temporary;
        ErrorMessageHandler: Codeunit "Error Message Handler";
        ErrorMessageManagement: Codeunit "Error Message Management";
        IAuditFileExportDataCheck: Interface "Audit File Export Data Check";
        Errors: Text;
    begin
        // Reports the data check errors in the test result instead of opening the Error Messages page during the export
        ErrorMessageManagement.Activate(ErrorMessageHandler);
        IAuditFileExportDataCheck := AuditFileExportHeader."Audit File Export Format";
        IAuditFileExportDataCheck.CheckAuditDocReadyToExport(AuditFileExportHeader);
        if not ErrorMessageHandler.HasErrors() then
            exit;

        ErrorMessageHandler.AppendTo(TempErrorMessage);
        TempErrorMessage.FindSet();
        repeat
            Errors += TempErrorMessage."Message" + ' ';
        until TempErrorMessage.Next() = 0;
        Assert.Fail(StrSubstNo(DataCheckFailedErr, Errors));
    end;

    local procedure ClearSourceCode()
    var
        SourceCode: Record "Source Code";
    begin
        SourceCode.SetRange("Source Code SAF-T", '');
        SourceCode.DeleteAll();
    end;

    [ConfirmHandler]
    procedure ConfirmHandlerYes(Question: Text[1024]; var Reply: Boolean)
    begin
        Reply := true;
    end;

    [MessageHandler]
    procedure MessageHandler(Message: Text[1024])
    begin
    end;
}
