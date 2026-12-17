namespace Microsoft.SubscriptionBilling;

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
        UsageBasedBTestLibrary: Codeunit "Usage Based B. Test Library";
        i: Integer;
        j: Integer;

    #region Tests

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

    #endregion Procedures
}
