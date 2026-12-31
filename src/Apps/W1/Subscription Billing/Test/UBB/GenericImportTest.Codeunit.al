namespace Microsoft.SubscriptionBilling;

using Microsoft.Sales.Customer;
using System.IO;

codeunit 139888 "Generic Import Test"
{
    Subtype = Test;
    TestType = Uncategorized;
    TestPermissions = Disabled;
    Access = Internal;

    var
        GenericImportSettings: Record "Generic Import Settings";
        UsageDataBilling: Record "Usage Data Billing";
        UsageDataBlob: Record "Usage Data Blob";
        UsageDataGenericImport: Record "Usage Data Generic Import";
        UsageDataImport: Record "Usage Data Import";
        UsageDataSupplier: Record "Usage Data Supplier";
        Assert: Codeunit Assert;
        LibraryPaymentFormat: Codeunit "Library - Payment Format";
        LibraryRandom: Codeunit "Library - Random";
        LibrarySales: Codeunit "Library - Sales";
        UsageBasedBTestLibrary: Codeunit "Usage Based B. Test Library";
        i: Integer;
        j: Integer;

    #region Tests

    [Test]
    procedure BlankCustomerIdStaysBlankWhenImportedLineIsModified()
    var
        FirstCustomerName: Text[100];
        FirstSupplierReference: Text[80];
        SecondCustomerName: Text[100];
        SecondSupplierReference: Text[80];
    begin
        // [SCENARIO] Modifying an imported line without a Customer ID does not assign the Customer ID of another usage data customer
        Initialize();

        // [GIVEN] Two usage data customers for the same supplier
        CreateTwoUsageDataCustomers(FirstSupplierReference, FirstCustomerName, SecondSupplierReference, SecondCustomerName);

        // [GIVEN] A usage data customer for the same supplier without a Supplier Reference
        CreateUsageDataCustomer(UsageDataSupplier."No.", '');

        // [GIVEN] An imported line with a blank Customer ID
        UsageBasedBTestLibrary.CreateUsageDataImport(UsageDataImport, UsageDataSupplier."No.");
        CreateUsageDataGenericImportForCustomer('');

        // [WHEN] The imported line is modified
        UsageDataGenericImport.Validate(Quantity, LibraryRandom.RandDecInRange(1, 100, 2));
        UsageDataGenericImport.Modify(true);

        // [THEN] Customer ID and Customer Name stay blank
        UsageDataGenericImport.Get(UsageDataGenericImport."Entry No.");
        UsageDataGenericImport.TestField("Customer ID", '');
        UsageDataGenericImport.TestField("Customer Name", '');
    end;

    [Test]
    procedure CustomerNameIsTakenFromMatchingUsageDataCustomerWhenImportedLineIsModified()
    var
        FirstCustomerName: Text[100];
        FirstSupplierReference: Text[80];
        SecondCustomerName: Text[100];
        SecondSupplierReference: Text[80];
    begin
        // [SCENARIO] Modifying an imported line fills the Customer Name of the usage data customer that matches the line's Customer ID
        Initialize();

        // [GIVEN] Two usage data customers for the same supplier
        CreateTwoUsageDataCustomers(FirstSupplierReference, FirstCustomerName, SecondSupplierReference, SecondCustomerName);

        // [GIVEN] An imported line with the Customer ID of the second usage data customer and a blank Customer Name
        UsageBasedBTestLibrary.CreateUsageDataImport(UsageDataImport, UsageDataSupplier."No.");
        CreateUsageDataGenericImportForCustomer(SecondSupplierReference);

        // [WHEN] The imported line is modified
        UsageDataGenericImport.Validate(Quantity, LibraryRandom.RandDecInRange(1, 100, 2));
        UsageDataGenericImport.Modify(true);

        // [THEN] Customer ID is unchanged and Customer Name is the name of the second customer
        UsageDataGenericImport.Get(UsageDataGenericImport."Entry No.");
        UsageDataGenericImport.TestField("Customer ID", SecondSupplierReference);
        UsageDataGenericImport.TestField("Customer Name", SecondCustomerName);
    end;

    [Test]
    procedure CustomerNameIsTakenFromMatchingUsageDataCustomerWhenValidatingCustomerId()
    var
        FirstCustomerName: Text[100];
        FirstSupplierReference: Text[80];
        SecondCustomerName: Text[100];
        SecondSupplierReference: Text[80];
    begin
        // [SCENARIO] Validating the Customer ID of an imported line fills the Customer Name of the matching usage data customer
        Initialize();

        // [GIVEN] Two usage data customers for the same supplier
        CreateTwoUsageDataCustomers(FirstSupplierReference, FirstCustomerName, SecondSupplierReference, SecondCustomerName);

        // [GIVEN] An imported line without Customer ID
        UsageBasedBTestLibrary.CreateUsageDataImport(UsageDataImport, UsageDataSupplier."No.");
        CreateUsageDataGenericImportForCustomer('');

        // [WHEN] Customer ID is validated with the reference of the second usage data customer
        UsageDataGenericImport.Validate("Customer ID", SecondSupplierReference);

        // [THEN] Customer Name is the name of the second customer
        UsageDataGenericImport.TestField("Customer Name", SecondCustomerName);
    end;

    [Test]
    procedure CustomerNameIsTakenFromUsageDataCustomerOfImportSupplierWhenValidatingCustomerId()
    var
        OtherUsageDataSupplier: Record "Usage Data Supplier";
        CustomerName: Text[100];
        SupplierReference: Text[80];
    begin
        // [SCENARIO] Validating the Customer ID takes the Customer Name from the usage data customer of the import's supplier, not from another supplier's customer with the same reference
        Initialize();

        // [GIVEN] A usage data customer of another supplier and a usage data customer of the import's supplier with the same Supplier Reference
        UsageBasedBTestLibrary.CreateUsageDataSupplier(OtherUsageDataSupplier, Enum::"Usage Data Supplier Type"::Generic, false, Enum::"Vendor Invoice Per"::Import);
        SupplierReference := GetRandomSupplierReference();
        CreateUsageDataCustomer(OtherUsageDataSupplier."No.", SupplierReference);
        CustomerName := CreateUsageDataCustomer(UsageDataSupplier."No.", SupplierReference);

        // [GIVEN] An imported line without Customer ID
        UsageBasedBTestLibrary.CreateUsageDataImport(UsageDataImport, UsageDataSupplier."No.");
        CreateUsageDataGenericImportForCustomer('');

        // [WHEN] Customer ID is validated with that Supplier Reference
        UsageDataGenericImport.Validate("Customer ID", SupplierReference);

        // [THEN] Customer Name is the name of the customer of the import's supplier
        UsageDataGenericImport.TestField("Customer Name", CustomerName);
    end;

    [Test]
    procedure ExpectErrorWhenDataExchangeDefinitionIsNotGenericImportForGenericImportSettings()
    var
        DataExchDef: Record "Data Exch. Def";
        SupplierNo: Code[20];
        DataExchDefType: Enum "Data Exchange Definition Type";
        Ordinal: Integer;
        ListOfOrdinals: List of [Integer];
    begin
        // [GIVEN] Error for validating "Data Exchange Definition" for "Data Exchange Definition Type" different than "Generic Import"
        Initialize();
        SupplierNo := CopyStr(LibraryRandom.RandText(20), 1, MaxStrLen(SupplierNo));
        CreateGenericImportSettings(SupplierNo);

        ListOfOrdinals := "Data Exchange Definition Type".Ordinals();
        foreach Ordinal in ListOfOrdinals do begin
            DataExchDefType := "Data Exchange Definition Type".FromInteger(Ordinal);
            CreateDataExchangeDef(DataExchDef, DataExchDefType);
            if DataExchDefType = "Data Exchange Definition Type"::"Generic Import" then
                GenericImportSettings.Validate("Data Exchange Definition", DataExchDef.Code)
            else
                asserterror GenericImportSettings.Validate("Data Exchange Definition", DataExchDef.Code);
        end;
    end;

    [Test]
    procedure ImportedCustomerNameIsKeptWhenImportedLineIsModified()
    var
        ImportedCustomerName: Text[250];
        SupplierReference: Text[80];
    begin
        // [SCENARIO] Modifying an imported line keeps a Customer Name that was already imported
        Initialize();

        // [GIVEN] A usage data customer for the supplier
        SupplierReference := GetRandomSupplierReference();
        CreateUsageDataCustomer(UsageDataSupplier."No.", SupplierReference);

        // [GIVEN] An imported line with the Customer ID of that usage data customer and a different imported Customer Name
        UsageBasedBTestLibrary.CreateUsageDataImport(UsageDataImport, UsageDataSupplier."No.");
        CreateUsageDataGenericImportForCustomer(SupplierReference);
        ImportedCustomerName := CopyStr(LibraryRandom.RandText(MaxStrLen(ImportedCustomerName)), 1, MaxStrLen(ImportedCustomerName));
        UsageDataGenericImport."Customer Name" := ImportedCustomerName;
        UsageDataGenericImport.Modify(false);

        // [WHEN] The imported line is modified
        UsageDataGenericImport.Validate(Quantity, LibraryRandom.RandDecInRange(1, 100, 2));
        UsageDataGenericImport.Modify(true);

        // [THEN] The imported Customer Name is kept
        UsageDataGenericImport.Get(UsageDataGenericImport."Entry No.");
        UsageDataGenericImport.TestField("Customer Name", ImportedCustomerName);
    end;

    [Test]
    procedure ImportFillsBlankCustomerNameFromMatchingUsageDataCustomer()
    var
        FirstCustomerName: Text[100];
        FirstSupplierReference: Text[80];
        SecondCustomerName: Text[100];
        SecondSupplierReference: Text[80];
    begin
        // [SCENARIO] Importing a line without a Customer Name fills the name of the usage data customer that matches the Customer ID of the file
        Initialize();

        // [GIVEN] Two usage data customers for the same supplier
        CreateTwoUsageDataCustomers(FirstSupplierReference, FirstCustomerName, SecondSupplierReference, SecondCustomerName);

        // [WHEN] A file with the Customer ID of the second usage data customer and a blank Customer Name is imported
        ImportFileWithCustomer(SecondSupplierReference, '');

        // [THEN] The imported line has the Customer ID of the file and the name of the second customer
        VerifyImportedCustomer(SecondSupplierReference, SecondCustomerName);
    end;

    [Test]
    procedure ImportKeepsBlankCustomerIdWhenCustomerNameMatchesUsageDataCustomer()
    var
        CustomerNameInFile: Text[250];
        FirstCustomerName: Text[100];
        FirstSupplierReference: Text[80];
        SecondCustomerName: Text[100];
        SecondSupplierReference: Text[80];
    begin
        // [SCENARIO] Importing a line without a Customer ID does not assign a usage data customer whose name starts with the Customer Name of the file
        Initialize();

        // [GIVEN] Two usage data customers for the same supplier
        CreateTwoUsageDataCustomers(FirstSupplierReference, FirstCustomerName, SecondSupplierReference, SecondCustomerName);

        // [WHEN] A file with a blank Customer ID and the beginning of the second customer's name is imported
        CustomerNameInFile := GetBeginningOfName(SecondCustomerName);
        ImportFileWithCustomer('', CustomerNameInFile);

        // [THEN] Customer ID stays blank and Customer Name is the one of the file
        VerifyImportedCustomer('', CustomerNameInFile);
    end;

    [Test]
    procedure ImportKeepsCustomerIdWhenCustomerNameMatchesUsageDataCustomerWithoutSupplierReference()
    var
        CustomerIdInFile: Text[80];
        CustomerNameInFile: Text[250];
    begin
        // [SCENARIO] Importing a line keeps the Customer ID of the file when the Customer Name matches a usage data customer without a Supplier Reference
        Initialize();

        // [GIVEN] A usage data customer without a Supplier Reference
        CustomerNameInFile := GetBeginningOfName(CreateUsageDataCustomer(UsageDataSupplier."No.", ''));

        // [WHEN] A file with a Customer ID and the beginning of that customer's name is imported
        CustomerIdInFile := GetRandomSupplierReference();
        ImportFileWithCustomer(CustomerIdInFile, CustomerNameInFile);

        // [THEN] Customer ID and Customer Name are the ones of the file
        VerifyImportedCustomer(CustomerIdInFile, CustomerNameInFile);
    end;

    [Test]
    procedure ImportKeepsCustomerNameWhenCustomerIdMatchesUsageDataCustomer()
    var
        CustomerNameInFile: Text[250];
        FirstCustomerName: Text[100];
        FirstSupplierReference: Text[80];
        SecondCustomerName: Text[100];
        SecondSupplierReference: Text[80];
    begin
        // [SCENARIO] Importing a line with Customer ID and Customer Name does not combine the name of the file with the name of the matching usage data customer
        Initialize();

        // [GIVEN] Two usage data customers for the same supplier
        CreateTwoUsageDataCustomers(FirstSupplierReference, FirstCustomerName, SecondSupplierReference, SecondCustomerName);

        // [WHEN] A file with the Customer ID and the beginning of the name of the second customer is imported
        CustomerNameInFile := GetBeginningOfName(SecondCustomerName);
        ImportFileWithCustomer(SecondSupplierReference, CustomerNameInFile);

        // [THEN] Customer ID and Customer Name are the ones of the file
        VerifyImportedCustomer(SecondSupplierReference, CustomerNameInFile);
    end;

    [Test]
    procedure TestIfRelatedDataIsDeletedOnActionDeleteUsageDataBillingLines()
    begin
        Initialize();
        UsageBasedBTestLibrary.CreateUsageDataImport(UsageDataImport, UsageDataSupplier."No.");
        CreateSimpleUsageDataGenericImport();
        CreateSimpleUsageDataBilling();

        UsageDataBilling.Reset();
        UsageDataBilling.SetRange("Usage Data Import Entry No.", UsageDataImport."Entry No.");
        UsageDataBilling.FindFirst();
        UsageDataGenericImport.Reset();
        UsageDataGenericImport.SetRange("Usage Data Import Entry No.", UsageDataImport."Entry No.");
        UsageDataImport.DeleteUsageDataBillingLines();

        asserterror UsageDataBilling.FindFirst();
        asserterror UsageDataGenericImport.FindFirst();
    end;

    [Test]
    procedure TestIfRelatedDataIsDeletedOnDeleteUsageDataImport()
    begin
        Initialize();
        j := LibraryRandom.RandIntInRange(2, 10);
        for i := 1 to j do begin
            UsageBasedBTestLibrary.CreateUsageDataImport(UsageDataImport, UsageDataSupplier."No.");
            CreateSimpleUsageDataBlob();
            CreateSimpleUsageDataGenericImport();
        end;

        UsageDataImport.Reset();
        UsageDataImport.FindSet();
        repeat
            UsageDataBlob.Reset();
            UsageDataBlob.SetRange("Usage Data Import Entry No.", UsageDataImport."Entry No.");
            UsageDataBlob.FindFirst();
            UsageDataGenericImport.Reset();
            UsageDataGenericImport.SetRange("Usage Data Import Entry No.", UsageDataImport."Entry No.");
            UsageDataGenericImport.FindFirst();
            UsageDataImport.Delete(true);
            // Commit before asserterror to keep data
            Commit();
            asserterror UsageDataBlob.FindFirst();
            asserterror UsageDataGenericImport.FindFirst();
        until UsageDataImport.Next() = 0;
    end;

    [Test]
    procedure TextViewerEncodesHtmlInContent()
    var
        TextViewer: Page "Text Viewer";
        TextAreaHtml: Text;
        HtmlContentTxt: Label '</textarea><b>Bold</b> & "quoted"', Locked = true;
        EncodedHtmlContentTxt: Label '&lt;/textarea&gt;&lt;b&gt;Bold&lt;/b&gt; &amp; &quot;quoted&quot;', Locked = true;
    begin
        // [SCENARIO] Text Viewer shows HTML markup in an error reason as text
        // [GIVEN] Text Viewer content with HTML markup that closes the textarea
        TextViewer.SetContent(HtmlContentTxt);

        // [WHEN] The HTML for the Web Page Viewer is built
        TextAreaHtml := TextViewer.GetTextAreaHtml();

        // [THEN] The content is HTML-encoded inside the textarea and no HTML element is added
        Assert.IsTrue(TextAreaHtml.Contains('>' + EncodedHtmlContentTxt + '</textarea>'), 'The content must be HTML-encoded inside the textarea.');
        Assert.IsFalse(TextAreaHtml.Contains('<b>'), 'The content must not add HTML elements.');
        // [THEN] The content kept by the page is not changed
        Assert.AreEqual(HtmlContentTxt, TextViewer.GetContent(), 'The content of the page must not be changed.');
    end;

    #endregion Tests

    #region Procedures

    local procedure Initialize()
    begin
        ClearAll();
        UsageBasedBTestLibrary.DeleteAllUsageBasedRecords();
        UsageBasedBTestLibrary.CreateUsageDataSupplier(UsageDataSupplier, Enum::"Usage Data Supplier Type"::Generic, false, Enum::"Vendor Invoice Per"::Import);
    end;

    local procedure CreateGenericImportSettings(SupplierNo: Code[20])
    begin
        GenericImportSettings.Init();
        GenericImportSettings."Usage Data Supplier No." := SupplierNo;
        GenericImportSettings.Insert(true);
    end;

    local procedure CreateDataExchangeDef(var DataExchDef: Record "Data Exch. Def"; DataExchDefType: Enum "Data Exchange Definition Type")
    begin
        LibraryPaymentFormat.CreateDataExchDef(DataExchDef, 0, 0, 0, 0, 0, 0);
        DataExchDef.Validate(Type, DataExchDefType);
        DataExchDef.Modify(false);
    end;

    local procedure CreateSimpleUsageDataBlob()
    begin
        j := LibraryRandom.RandIntInRange(1, 10);
        for i := 0 to j do begin
            UsageDataBlob.Init();
            UsageDataBlob."Entry No." := 0;
            UsageDataBlob."Usage Data Import Entry No." := UsageDataImport."Entry No.";
            UsageDataBlob.Insert(true);
        end;
    end;

    local procedure CreateSimpleUsageDataGenericImport()
    begin
        j := LibraryRandom.RandIntInRange(1, 10);
        for i := 0 to j do begin
            UsageDataGenericImport.Init();
            UsageDataGenericImport."Entry No." := 0;
            UsageDataGenericImport."Usage Data Import Entry No." := UsageDataImport."Entry No.";
            UsageDataGenericImport.Insert(true);
        end;
    end;

    local procedure CreateTwoUsageDataCustomers(var FirstSupplierReference: Text[80]; var FirstCustomerName: Text[100]; var SecondSupplierReference: Text[80]; var SecondCustomerName: Text[100])
    begin
        FirstSupplierReference := GetRandomSupplierReference();
        FirstCustomerName := CreateUsageDataCustomer(UsageDataSupplier."No.", FirstSupplierReference);
        SecondSupplierReference := GetRandomSupplierReference();
        SecondCustomerName := CreateUsageDataCustomer(UsageDataSupplier."No.", SecondSupplierReference);
    end;

    local procedure CreateUsageDataCustomer(SupplierNo: Code[20]; SupplierReference: Text[80]): Text[100]
    var
        Customer: Record Customer;
        UsageDataSuppCustomer: Record "Usage Data Supp. Customer";
    begin
        LibrarySales.CreateCustomer(Customer);
        Customer.Name := CopyStr(LibraryRandom.RandText(MaxStrLen(Customer.Name)), 1, MaxStrLen(Customer.Name));
        Customer.Modify(false);

        UsageDataSuppCustomer.Init();
        UsageDataSuppCustomer."Entry No." := 0;
        UsageDataSuppCustomer."Supplier No." := SupplierNo;
        UsageDataSuppCustomer."Supplier Reference" := SupplierReference;
        UsageDataSuppCustomer."Customer No." := Customer."No.";
        UsageDataSuppCustomer.Insert(false);
        exit(Customer.Name);
    end;

    local procedure CreateUsageDataGenericImportForCustomer(CustomerId: Text[80])
    begin
        UsageDataGenericImport.Init();
        UsageDataGenericImport."Entry No." := 0;
        UsageDataGenericImport."Usage Data Import Entry No." := UsageDataImport."Entry No.";
        UsageDataGenericImport."Customer ID" := CustomerId;
        UsageDataGenericImport.Insert(false);
    end;

    local procedure GetBeginningOfName(CustomerName: Text[100]): Text[250]
    begin
        exit(CopyStr(CustomerName, 1, 30));
    end;

    local procedure GetRandomSupplierReference(): Text[80]
    var
        SupplierReference: Text[80];
    begin
        SupplierReference := CopyStr(LibraryRandom.RandText(MaxStrLen(SupplierReference)), 1, MaxStrLen(SupplierReference));
        exit(SupplierReference);
    end;

    local procedure CreateSimpleUsageDataBilling()
    begin
        j := LibraryRandom.RandIntInRange(1, 10);
        for i := 0 to j do begin
            UsageDataBilling.Init();
            UsageDataBilling."Entry No." := 0;
            UsageDataBilling."Usage Data Import Entry No." := UsageDataImport."Entry No.";
            UsageDataBilling.Insert(true);
        end;
    end;

    local procedure ImportFileWithCustomer(CustomerId: Text[80]; CustomerName: Text[250])
    var
        DataExchDef: Record "Data Exch. Def";
        OutStr: OutStream;
    begin
        CreateDataExchDefForCustomerColumns(DataExchDef);
        UsageBasedBTestLibrary.CreateGenericImportSettings(GenericImportSettings, UsageDataSupplier."No.", false, false);
        UsageBasedBTestLibrary.ConnectDataExchDefinitionToUsageDataGenericSettings(DataExchDef.Code, GenericImportSettings);
        UsageBasedBTestLibrary.CreateUsageDataImport(UsageDataImport, UsageDataSupplier."No.");

        UsageDataBlob.Init();
        UsageDataBlob."Entry No." := 0;
        UsageDataBlob."Usage Data Import Entry No." := UsageDataImport."Entry No.";
        UsageDataBlob."Import Status" := Enum::"Processing Status"::Ok;
        UsageDataBlob.Data.CreateOutStream(OutStr, TextEncoding::UTF8);
        OutStr.WriteText('Customer ID;Customer Name;Product ID');
        OutStr.WriteText();
        OutStr.WriteText(StrSubstNo('%1;%2;%3', CustomerId, CustomerName, LibraryRandom.RandText(20)));
        OutStr.WriteText();
        UsageDataBlob.Insert(false);

        UsageDataImport."Processing Step" := Enum::"Processing Step"::"Create Imported Lines";
        UsageDataImport.Modify(false);
        Codeunit.Run(Codeunit::"Import And Process Usage Data", UsageDataImport);
    end;

    local procedure CreateDataExchDefForCustomerColumns(var DataExchDef: Record "Data Exch. Def")
    var
        DataExchLineDef: Record "Data Exch. Line Def";
        DataExchMapping: Record "Data Exch. Mapping";
        RecRef: RecordRef;
        ColumnSeparator: Option " ",Tab,Semicolon,Comma,Space,Custom;
        FileEncoding: Option "MS-DOS","UTF-8","UTF-16",WINDOWS;
        FileType: Option Xml,"Variable Text","Fixed Text",Json;
    begin
        RecRef.GetTable(UsageDataGenericImport);
        UsageBasedBTestLibrary.CreateDataExchDefinition(DataExchDef, FileType::"Variable Text", Enum::"Data Exchange Definition Type"::"Generic Import", FileEncoding::"UTF-8", ColumnSeparator::Semicolon, '', 1);
        UsageBasedBTestLibrary.CreateDataExchDefinitionLine(DataExchLineDef, DataExchDef.Code, RecRef);
        UsageBasedBTestLibrary.CreateDataExchangeMapping(DataExchMapping, DataExchDef.Code, DataExchLineDef.Code, RecRef);
        CreateDataExchTextColumn(DataExchLineDef, 1, UsageDataGenericImport.FieldNo("Customer ID"));
        CreateDataExchTextColumn(DataExchLineDef, 2, UsageDataGenericImport.FieldNo("Customer Name"));
        CreateDataExchTextColumn(DataExchLineDef, 3, UsageDataGenericImport.FieldNo("Product ID"));
    end;

    local procedure CreateDataExchTextColumn(DataExchLineDef: Record "Data Exch. Line Def"; ColumnNo: Integer; FieldNo: Integer)
    var
        DataExchColumnDef: Record "Data Exch. Column Def";
        DataExchFieldMapping: Record "Data Exch. Field Mapping";
    begin
        DataExchColumnDef.InsertRecordForImport(DataExchLineDef."Data Exch. Def Code", DataExchLineDef.Code, ColumnNo, Format(ColumnNo), '', true, DataExchColumnDef."Data Type"::Text, '', '');
        DataExchFieldMapping.InsertRec(DataExchLineDef."Data Exch. Def Code", DataExchLineDef.Code, Database::"Usage Data Generic Import", ColumnNo, FieldNo, true, 1);
    end;

    local procedure VerifyImportedCustomer(ExpectedCustomerId: Text[80]; ExpectedCustomerName: Text[250])
    begin
        UsageDataGenericImport.Reset();
        UsageDataGenericImport.SetRange("Usage Data Import Entry No.", UsageDataImport."Entry No.");
        UsageDataGenericImport.FindFirst();
        UsageDataGenericImport.TestField("Customer ID", ExpectedCustomerId);
        UsageDataGenericImport.TestField("Customer Name", ExpectedCustomerName);
    end;

    #endregion Procedures
}
