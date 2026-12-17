// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

codeunit 134619 "Composite Layout Tests"
{
    Subtype = Test;
    TestPermissions = Disabled;
    EventSubscriberInstance = Manual;

    trigger OnRun()
    begin
        // [FEATURE] [Report Layout] [Composite Layout]
    end;

    var
        Assert: Codeunit Assert;
        LookupHelper: Codeunit "Composite Layout Lookup Helper";
        LibraryVariableStorage: Codeunit "Library - Variable Storage";
        NoneTok: Label 'None', Locked = true;
        ThisLayoutSourceTok: Label 'This layout', Locked = true;
        ReportDefaultSourceTok: Label 'Report default', Locked = true;
        CompanySourceTok: Label 'Company', Locked = true;
        GlobalDefaultSourceTok: Label 'Global default', Locked = true;
        DocumentReportExperienceTok: Label 'DocumentReportExperience', Locked = true;
        ExtensionLayoutTok: Label 'MYLAYOUT', Locked = true;
        ActingCompanyTok: Label 'Layout Status Test Co', Locked = true;
        MissingCompanyTok: Label 'Removed Test Company', Locked = true;
        TestReportID: Integer;
        BodyReportID: Integer;
        PartsReportID: Integer;
        DocReportExpWasEnabled: Boolean;
        CleanupSubscriber: Codeunit "Composite Layout Tests";
        CleanupSubscriberBound: Boolean;
        TestLayoutDescriptionTok: Label 'Composite Layout Tests - owned fixture', Locked = true;

    [Test]
    [Scope('OnPrem')]
    procedure NoConfigurationResolvesToNone()
    var
        HeaderDisplay, HeaderSource, ThemeDisplay, ThemeSource : Text;
    begin
        // [SCENARIO] With no Tenant Report Layout Cfg rows, both parts resolve to None with a blank source.
        Initialize();

        // [WHEN] Resolving the parts for a report layout with no configuration.
        LookupHelper.GetResolvedPartDisplays(BodyReportID, CreateLayoutOnReport(BodyReportID, 'NoCfgBody', Enum::"Report Layout Subtype"::Body), HeaderDisplay, HeaderSource, ThemeDisplay, ThemeSource);

        // [THEN] Both display None and carry no source.
        Assert.AreEqual(NoneTok, HeaderDisplay, 'Header should resolve to None.');
        Assert.AreEqual(NoneTok, ThemeDisplay, 'Theme should resolve to None.');
        Assert.AreEqual('', HeaderSource, 'Header source should be blank.');
        Assert.AreEqual('', ThemeSource, 'Theme source should be blank.');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure EncodeCompositeNameLowercasesGuid()
    var
        AppId: Guid;
        Composite: Text;
    begin
        // [SCENARIO] The composite reference uses the lowercase dashed GUID so it matches the value the platform stores.
        Evaluate(AppId, '{A1B2C3D4-E5F6-7890-ABCD-EF1234567890}');

        // [WHEN] Encoding a part reference.
        Composite := LookupHelper.EncodeCompositeName(AppId, 'My Layout');

        // [THEN] The GUID is lowercased and separated from the name by '::'.
        Assert.AreEqual('a1b2c3d4-e5f6-7890-abcd-ef1234567890::My Layout', Composite, 'Composite should use the lowercase dashed GUID.');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure DecodeLayoutNameReturnsNameAfterSeparator()
    var
        AppId: Guid;
        LayoutName: Text;
    begin
        // [SCENARIO] Decoding an encoded reference returns the plain layout name (round-trip with the encoder).
        Evaluate(AppId, '{A1B2C3D4-E5F6-7890-ABCD-EF1234567890}');

        // [WHEN] Decoding the encoded composite reference.
        LayoutName := LookupHelper.DecodeLayoutName(LookupHelper.EncodeCompositeName(AppId, 'My Layout'));

        // [THEN] The plain layout name is returned.
        Assert.AreEqual('My Layout', LayoutName, 'Decoded name should match the original.');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure DecodeLayoutNameWithoutSeparatorReturnsInput()
    var
        LayoutName: Text;
    begin
        // [SCENARIO] A value without a '::' separator is returned unchanged so legacy or hand-edited values still display.
        // [WHEN] Decoding a value that has no '::' separator.
        LayoutName := LookupHelper.DecodeLayoutName('Plain Layout Name');

        // [THEN] The input is returned unchanged.
        Assert.AreEqual('Plain Layout Name', LayoutName, 'Value without a separator should be returned unchanged.');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure LayoutLevelAssignmentResolvesAsThisLayout()
    var
        HeaderDisplay, HeaderSource, ThemeDisplay, ThemeSource : Text;
        BodyKey: Text;
    begin
        // [SCENARIO] Parts assigned at the report+layout level resolve with source 'This layout'.
        Initialize();

        // [GIVEN] Both parts assigned to one body layout of a report, keyed by the composite reference to that layout.
        BodyKey := CreateLayoutOnReport(BodyReportID, 'ResolveBody', Enum::"Report Layout Subtype"::Body);
        InsertCfg(BodyReportID, BodyKey, '', CreatePart('MyHF', Enum::"Report Layout Subtype"::HeaderFooter), CreatePart('MyTheme', Enum::"Report Layout Subtype"::Theme));

        // [WHEN] Resolving the parts for that layout.
        LookupHelper.GetResolvedPartDisplays(BodyReportID, BodyKey, HeaderDisplay, HeaderSource, ThemeDisplay, ThemeSource);

        // [THEN] The decoded part names and the 'This layout' source are returned.
        Assert.AreEqual('MyHF', HeaderDisplay, 'Header part name.');
        Assert.AreEqual(ThisLayoutSourceTok, HeaderSource, 'Header source.');
        Assert.AreEqual('MyTheme', ThemeDisplay, 'Theme part name.');
        Assert.AreEqual(ThisLayoutSourceTok, ThemeSource, 'Theme source.');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ReportDefaultResolvesAsReportDefault()
    var
        HeaderDisplay, HeaderSource, ThemeDisplay, ThemeSource : Text;
    begin
        // [SCENARIO] A report-level default (empty layout, empty company) resolves with source 'Report default'.
        Initialize();
        InsertCfg(BodyReportID, '', '', CreatePart('RepHF', Enum::"Report Layout Subtype"::HeaderFooter), CreatePart('RepTheme', Enum::"Report Layout Subtype"::Theme));

        // [WHEN] Resolving the parts for any layout of that report.
        LookupHelper.GetResolvedPartDisplays(BodyReportID, CreateLayoutOnReport(BodyReportID, 'ReportCfgBody', Enum::"Report Layout Subtype"::Body), HeaderDisplay, HeaderSource, ThemeDisplay, ThemeSource);

        // [THEN] The report default applies.
        Assert.AreEqual('RepHF', HeaderDisplay, 'Header part name.');
        Assert.AreEqual(ReportDefaultSourceTok, HeaderSource, 'Header source.');
        Assert.AreEqual('RepTheme', ThemeDisplay, 'Theme part name.');
        Assert.AreEqual(ReportDefaultSourceTok, ThemeSource, 'Theme source.');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure CompanyDefaultResolvesAsCompany()
    var
        HeaderDisplay, HeaderSource, ThemeDisplay, ThemeSource : Text;
    begin
        // [SCENARIO] A company default (report 0, empty layout, current company) resolves with source 'Company'.
        Initialize();
        InsertCfg(0, '', CopyStr(CompanyName(), 1, 30), CreatePart('CoHF', Enum::"Report Layout Subtype"::HeaderFooter), CreatePart('CoTheme', Enum::"Report Layout Subtype"::Theme));

        // [WHEN] Resolving the parts for a report with no more specific configuration.
        LookupHelper.GetResolvedPartDisplays(BodyReportID, CreateLayoutOnReport(BodyReportID, 'CompanyCfgBody', Enum::"Report Layout Subtype"::Body), HeaderDisplay, HeaderSource, ThemeDisplay, ThemeSource);

        // [THEN] The company default applies.
        Assert.AreEqual('CoHF', HeaderDisplay, 'Header part name.');
        Assert.AreEqual(CompanySourceTok, HeaderSource, 'Header source.');
        Assert.AreEqual('CoTheme', ThemeDisplay, 'Theme part name.');
        Assert.AreEqual(CompanySourceTok, ThemeSource, 'Theme source.');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure GlobalDefaultResolvesAsGlobalDefault()
    var
        HeaderDisplay, HeaderSource, ThemeDisplay, ThemeSource : Text;
    begin
        // [SCENARIO] A global default (report 0, empty layout, empty company) resolves with source 'Global default'.
        Initialize();
        InsertCfg(0, '', '', CreatePart('GlobHF', Enum::"Report Layout Subtype"::HeaderFooter), CreatePart('GlobTheme', Enum::"Report Layout Subtype"::Theme));

        // [WHEN] Resolving the parts for a report with no more specific configuration.
        LookupHelper.GetResolvedPartDisplays(BodyReportID, CreateLayoutOnReport(BodyReportID, 'GlobalCfgBody', Enum::"Report Layout Subtype"::Body), HeaderDisplay, HeaderSource, ThemeDisplay, ThemeSource);

        // [THEN] The global default applies.
        Assert.AreEqual('GlobHF', HeaderDisplay, 'Header part name.');
        Assert.AreEqual(GlobalDefaultSourceTok, HeaderSource, 'Header source.');
        Assert.AreEqual('GlobTheme', ThemeDisplay, 'Theme part name.');
        Assert.AreEqual(GlobalDefaultSourceTok, ThemeSource, 'Theme source.');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure HeaderAndThemeResolveIndependently()
    var
        HeaderDisplay, HeaderSource, ThemeDisplay, ThemeSource : Text;
        BodyKey: Text;
    begin
        // [SCENARIO] The header and theme are resolved independently, so each can come from a different level.
        Initialize();

        // [GIVEN] The header assigned only to one body layout of a report; the theme assigned only globally.
        BodyKey := CreateLayoutOnReport(BodyReportID, 'IndependentBody', Enum::"Report Layout Subtype"::Body);
        InsertCfg(BodyReportID, BodyKey, '', CreatePart('LayoutHF', Enum::"Report Layout Subtype"::HeaderFooter), '');
        InsertCfg(0, '', '', '', CreatePart('GlobalTheme', Enum::"Report Layout Subtype"::Theme));

        // [WHEN] Resolving the parts.
        LookupHelper.GetResolvedPartDisplays(BodyReportID, BodyKey, HeaderDisplay, HeaderSource, ThemeDisplay, ThemeSource);

        // [THEN] The header resolves from the layout level and the theme from the global level.
        Assert.AreEqual('LayoutHF', HeaderDisplay, 'Header part name.');
        Assert.AreEqual(ThisLayoutSourceTok, HeaderSource, 'Header source.');
        Assert.AreEqual('GlobalTheme', ThemeDisplay, 'Theme part name.');
        Assert.AreEqual(GlobalDefaultSourceTok, ThemeSource, 'Theme source.');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure MoreSpecificLevelWinsOverGlobal()
    var
        HeaderDisplay, HeaderSource, ThemeDisplay, ThemeSource : Text;
        BodyKey: Text;
    begin
        // [SCENARIO] When a part is configured at both the layout level and globally, the layout level wins.
        Initialize();

        // [GIVEN] One header/footer part assigned globally and another to one body layout of a report.
        BodyKey := CreateLayoutOnReport(BodyReportID, 'SpecificBody', Enum::"Report Layout Subtype"::Body);
        InsertCfg(0, '', '', CreatePart('GlobalHF', Enum::"Report Layout Subtype"::HeaderFooter), '');
        InsertCfg(BodyReportID, BodyKey, '', CreatePart('LayoutHF', Enum::"Report Layout Subtype"::HeaderFooter), '');

        // [WHEN] Resolving the parts.
        LookupHelper.GetResolvedPartDisplays(BodyReportID, BodyKey, HeaderDisplay, HeaderSource, ThemeDisplay, ThemeSource);

        // [THEN] The more specific (layout) configuration is used.
        Assert.AreEqual('LayoutHF', HeaderDisplay, 'The layout-level part should win over the global default.');
        Assert.AreEqual(ThisLayoutSourceTok, HeaderSource, 'Header source should be the layout level.');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure PageShowsDecodedPartNamesNotComposite()
    var
        TenantReportLayoutCfgPage: TestPage "Tenant Report Layout Cfg";
        HeaderComposite: Text;
        BodyKey: Text;
    begin
        // [SCENARIO 645022] The Tenant Report Layout Configuration page displays the plain header/footer and theme part
        // names, not the raw <guid>::<name> composite reference stored in the Header/Theme Part Name columns.
        Initialize();
        EnableDocumentReportExperience();

        // [GIVEN] A layout-scoped configuration row whose parts are stored as composite references (<guid>::<name>).
        BodyKey := CreateLayoutOnReport(BodyReportID, 'PageBody', Enum::"Report Layout Subtype"::Body);
        HeaderComposite := CreatePart('PageHF', Enum::"Report Layout Subtype"::HeaderFooter);
        InsertCfg(BodyReportID, BodyKey, '', HeaderComposite, CreatePart('PageTheme', Enum::"Report Layout Subtype"::Theme));

        // [WHEN] Opening the page on that row.
        TenantReportLayoutCfgPage.OpenView();
        TenantReportLayoutCfgPage.Filter.SetFilter("Report ID", Format(BodyReportID));
        Assert.IsTrue(TenantReportLayoutCfgPage.First(), 'The configured row should be shown on the page.');

        // [THEN] The columns show the decoded part names, not the stored composite value.
        Assert.AreEqual('PageHF', TenantReportLayoutCfgPage.HeaderPartDisplay.Value(), 'Header column should show the decoded part name.');
        Assert.AreEqual('PageTheme', TenantReportLayoutCfgPage.ThemePartDisplay.Value(), 'Theme column should show the decoded part name.');

        // [THEN] The stored value is still the composite reference, but the displayed value must not carry the '::' separator.
        Assert.IsTrue(StrPos(HeaderComposite, '::') > 0, 'The stored value should be a composite reference.');
        Assert.AreEqual(0, StrPos(TenantReportLayoutCfgPage.HeaderPartDisplay.Value(), '::'), 'The displayed value should not contain the composite separator.');

        TenantReportLayoutCfgPage.Close();
        RestoreDocumentReportExperience();
    end;

    [Test]
    [Scope('OnPrem')]
    procedure PartDescriptionShowsOnThemeHeaderFooterList()
    var
        ReportThemePage: TestPage "Report Theme and Header/Footer";
        PartName: Text;
    begin
        // [SCENARIO 645022] Report themes and header-footer setup shows the part's description in the list.
        Initialize();
        EnableDocumentReportExperience();

        // [GIVEN] A tenant part with a description distinct from its name.
        PartName := 'HFWithDesc';
        CreatePart(PartName, Enum::"Report Layout Subtype"::HeaderFooter);

        // [WHEN] Opening the page on that part.
        ReportThemePage.OpenView();
        ReportThemePage.Filter.SetFilter(Name, PartName);
        Assert.IsTrue(ReportThemePage.First(), 'The created part should be shown on the page.');

        // [THEN] The Description column shows the part's description.
        Assert.AreEqual(TestLayoutDescriptionTok, ReportThemePage.Description.Value(), 'The Description column should show the part description.');

        ReportThemePage.Close();
        RestoreDocumentReportExperience();
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ExportHeaderFooterArtifactUsesDocxExtension()
    var
        ReportLayoutsTest: Codeunit "Report Layouts Test";
        OriginalBlob: Codeunit "Temp Blob";
        ReportThemePage: TestPage "Report Theme and Header/Footer";
        OriginalMediaID: Guid;
    begin
        // [SCENARIO] Exporting a header/footer part appends the .docx extension.
        // [GIVEN] A header/footer part whose name has no extension.
        PrepareArtifactExport('ExportHeaderFooter', Enum::"Report Layout Subtype"::HeaderFooter, ReportLayoutsTest, OriginalBlob, OriginalMediaID, ReportThemePage);

        // [WHEN] Exporting the part from the page.
        ReportThemePage.ExportArtifact.Invoke();
        ReportThemePage.Close();
        UnbindSubscription(ReportLayoutsTest);

        // [THEN] The export appends .docx and preserves the stored layout.
        AssertArtifactExport('ExportHeaderFooter', 'ExportHeaderFooter.docx', ReportLayoutsTest, OriginalBlob, OriginalMediaID);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ExportHeaderFooterArtifactPreservesDocxExtension()
    var
        ReportLayoutsTest: Codeunit "Report Layouts Test";
        OriginalBlob: Codeunit "Temp Blob";
        ReportThemePage: TestPage "Report Theme and Header/Footer";
        OriginalMediaID: Guid;
    begin
        // [SCENARIO] Exporting a header/footer part named with .docx does not duplicate its extension.
        // [GIVEN] A header/footer part whose name already ends in .docx.
        PrepareArtifactExport('ExportHeaderFooter.docx', Enum::"Report Layout Subtype"::HeaderFooter, ReportLayoutsTest, OriginalBlob, OriginalMediaID, ReportThemePage);

        // [WHEN] Exporting the part from the page.
        ReportThemePage.ExportArtifact.Invoke();
        ReportThemePage.Close();
        UnbindSubscription(ReportLayoutsTest);

        // [THEN] The export preserves the existing extension and stored layout.
        AssertArtifactExport('ExportHeaderFooter.docx', 'ExportHeaderFooter.docx', ReportLayoutsTest, OriginalBlob, OriginalMediaID);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ExportThemeArtifactUsesDotxExtension()
    var
        ReportLayoutsTest: Codeunit "Report Layouts Test";
        OriginalBlob: Codeunit "Temp Blob";
        ReportThemePage: TestPage "Report Theme and Header/Footer";
        OriginalMediaID: Guid;
    begin
        // [SCENARIO] Exporting a theme part appends the .dotx extension.
        // [GIVEN] A theme part whose name has no extension.
        PrepareArtifactExport('ExportTheme', Enum::"Report Layout Subtype"::Theme, ReportLayoutsTest, OriginalBlob, OriginalMediaID, ReportThemePage);

        // [WHEN] Exporting the part from the page.
        ReportThemePage.ExportArtifact.Invoke();
        ReportThemePage.Close();
        UnbindSubscription(ReportLayoutsTest);

        // [THEN] The export appends .dotx and preserves the stored layout.
        AssertArtifactExport('ExportTheme', 'ExportTheme.dotx', ReportLayoutsTest, OriginalBlob, OriginalMediaID);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ExportThemeArtifactPreservesDotxExtension()
    var
        ReportLayoutsTest: Codeunit "Report Layouts Test";
        OriginalBlob: Codeunit "Temp Blob";
        ReportThemePage: TestPage "Report Theme and Header/Footer";
        OriginalMediaID: Guid;
    begin
        // [SCENARIO] Exporting a theme part named with .dotx does not duplicate its extension.
        // [GIVEN] A theme part whose name already ends in .dotx.
        PrepareArtifactExport('ExportTheme.dotx', Enum::"Report Layout Subtype"::Theme, ReportLayoutsTest, OriginalBlob, OriginalMediaID, ReportThemePage);

        // [WHEN] Exporting the part from the page.
        ReportThemePage.ExportArtifact.Invoke();
        ReportThemePage.Close();
        UnbindSubscription(ReportLayoutsTest);

        // [THEN] The export preserves the existing extension and stored layout.
        AssertArtifactExport('ExportTheme.dotx', 'ExportTheme.dotx', ReportLayoutsTest, OriginalBlob, OriginalMediaID);
    end;

    local procedure PrepareArtifactExport(PartName: Text; Subtype: Enum "Report Layout Subtype"; var ReportLayoutsTest: Codeunit "Report Layouts Test"; var OriginalBlob: Codeunit "Temp Blob"; var OriginalMediaID: Guid; var ReportThemePage: TestPage "Report Theme and Header/Footer")
    var
        TenantReportLayout: Record "Tenant Report Layout";
        ReportLayoutList: Record "Report Layout List";
        EmptyGuid: Guid;
    begin
        Initialize();
        EnableDocumentReportExperience();
        CreatePart(PartName, Subtype);
        TenantReportLayout.Get(PartsReportID, PartName, EmptyGuid);
        // Native Word parts derive their extension from the subtype, not from a custom layout MIME override.
        TenantReportLayout."MIME Type" := '';
        TenantReportLayout.Modify(true);
        OriginalMediaID := TenantReportLayout.Layout.MediaId();
        TenantReportLayout.Layout.ExportStream(OriginalBlob.CreateOutStream());
        FindLayout(PartsReportID, PartName, ReportLayoutList);
        BindSubscription(ReportLayoutsTest);
        ReportLayoutsTest.EnableExportCapture();

        ReportThemePage.OpenView();
        ReportThemePage.GoToRecord(ReportLayoutList);
    end;

    local procedure AssertArtifactExport(PartName: Text; ExpectedFileName: Text; ReportLayoutsTest: Codeunit "Report Layouts Test"; OriginalBlob: Codeunit "Temp Blob"; OriginalMediaID: Guid)
    var
        TenantReportLayout: Record "Tenant Report Layout";
        ExportedBlob: Codeunit "Temp Blob";
        Base64Convert: Codeunit "Base64 Convert";
        ExportedFileName: Text;
        WithEncoding: Boolean;
        EmptyGuid: Guid;
    begin
        ReportLayoutsTest.GetExportedLayout(ExportedBlob, ExportedFileName, WithEncoding);
        RestoreDocumentReportExperience();

        Assert.AreEqual(ExpectedFileName, ExportedFileName, 'The exported Word part must use the extension for its subtype without duplicating it.');
        Assert.IsFalse(WithEncoding, 'ExportArtifact must export the original layout without updating it.');
        Assert.AreEqual(OriginalBlob.Length(), ExportedBlob.Length(), 'The exported part length must match the original.');
        Assert.AreEqual(
            Base64Convert.ToBase64(OriginalBlob.CreateInStream()),
            Base64Convert.ToBase64(ExportedBlob.CreateInStream()),
            'ExportArtifact must preserve the complete part contents.');
        TenantReportLayout.Get(PartsReportID, PartName, EmptyGuid);
        Assert.AreEqual(OriginalMediaID, TenantReportLayout.Layout.MediaId(), 'ExportArtifact must not replace the stored layout.');
        TenantReportLayout.Delete(true);
    end;

    [Test]
    [HandlerFunctions('PartInfoMessageHandler')]
    [Scope('OnPrem')]
    procedure ShowInfoReportsPartDetailsAndUsage()
    var
        ReportThemePage: TestPage "Report Theme and Header/Footer";
        Composite: Text;
        ActualMessage: Text;
        BodyKey: Text;
    begin
        // [SCENARIO 645022] Show info reports the part details and how many report configurations use it.
        Initialize();
        EnableDocumentReportExperience();

        // [GIVEN] A tenant theme part assigned in exactly one report configuration, scoped to one body layout.
        Composite := CreatePart('ThemeInfo', Enum::"Report Layout Subtype"::Theme);
        BodyKey := CreateLayoutOnReport(BodyReportID, 'InfoBody', Enum::"Report Layout Subtype"::Body);
        InsertCfg(BodyReportID, BodyKey, '', '', Composite);

        // [WHEN] Invoking Show info on that part.
        ReportThemePage.OpenView();
        ReportThemePage.Filter.SetFilter(Name, 'ThemeInfo');
        Assert.IsTrue(ReportThemePage.First(), 'The created part should be shown on the page.');
        ReportThemePage.ShowInfo.Invoke();
        ReportThemePage.Close();

        // [THEN] Exactly one info message fired, naming the part, its type, and the used-in count.
        ActualMessage := LibraryVariableStorage.DequeueText();
        Assert.ExpectedMessage('ThemeInfo', ActualMessage);
        Assert.ExpectedMessage('Theme', ActualMessage);
        Assert.ExpectedMessage('Used in 1 report assignment', ActualMessage);
        LibraryVariableStorage.AssertEmpty();
        RestoreDocumentReportExperience();
    end;

    [Test]
    [Scope('OnPrem')]
    procedure CompositeLayoutKeyUsesTheOwningApplicationId()
    var
        TenantLayout: Record "Report Layout List";
        AppOwnedLayout: Record "Report Layout List";
        EmptyGuid: Guid;
    begin
        // [SCENARIO] The configuration key is built from the Application ID of the layout it refers to, so an
        // app-owned layout is not keyed as if it were tenant-defined. Keying it with the empty GUID is what makes
        // the platform reject the configuration row as not referencing a Body-subtype layout.
        Initialize();

        // [GIVEN] A tenant-defined layout and a layout shipped by an extension.
        CreatePart('KeyTenantPart', Enum::"Report Layout Subtype"::HeaderFooter);
        FindLayout(PartsReportID, 'KeyTenantPart', TenantLayout);
        Assert.IsTrue(FindAppOwnedWordLayout(AppOwnedLayout), 'The container should ship at least one app-owned Word layout.');

        // [THEN] Each key carries the Application ID of its own layout.
        Assert.AreEqual(
            LookupHelper.EncodeCompositeName(EmptyGuid, TenantLayout.Name),
            LookupHelper.CompositeLayoutKey(TenantLayout),
            'A tenant-defined layout should be keyed with the empty GUID.');
        Assert.AreEqual(
            LookupHelper.EncodeCompositeName(AppOwnedLayout."Application ID", AppOwnedLayout.Name),
            LookupHelper.CompositeLayoutKey(AppOwnedLayout),
            'An app-owned layout should be keyed with the Application ID of the owning extension.');

        // [THEN] The app-owned layout is not keyed as tenant-defined.
        Assert.AreNotEqual(
            LookupHelper.EncodeCompositeName(EmptyGuid, AppOwnedLayout.Name),
            LookupHelper.CompositeLayoutKey(AppOwnedLayout),
            'An app-owned layout must not be keyed with the empty GUID.');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure IsBodyLayoutAcceptsOnlyTheBodySubtype()
    var
        BodyKey: Text;
        DefaultKey: Text;
    begin
        // [SCENARIO] Only a Word layout with the Body subtype can carry a theme and header/footer, so the guard
        // accepts a body layout of the report and rejects everything else.
        Initialize();

        // [GIVEN] One body layout and one default layout on the same report.
        BodyKey := CreateLayoutOnReport(BodyReportID, 'GuardBody', Enum::"Report Layout Subtype"::Body);
        DefaultKey := CreateLayoutOnReport(BodyReportID, 'GuardDefault', Enum::"Report Layout Subtype"::Default);

        // [THEN] The body layout is accepted, by composite key and by plain name.
        Assert.IsTrue(LookupHelper.IsBodyLayout(BodyReportID, BodyKey), 'A body layout referenced by its composite key should be accepted.');
        Assert.IsTrue(LookupHelper.IsBodyLayout(BodyReportID, 'GuardBody'), 'A body layout referenced by its plain name should be accepted.');

        // [THEN] A layout of the report that is not a body layout is rejected.
        Assert.IsFalse(LookupHelper.IsBodyLayout(BodyReportID, DefaultKey), 'A default-subtype layout should not be accepted as a body layout.');

        // [THEN] A body layout belonging to a different report is rejected.
        Assert.IsFalse(LookupHelper.IsBodyLayout(PartsReportID, BodyKey), 'A body layout of another report should not be accepted.');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ChangingReportIdIsRejectedWhenTheLayoutDoesNotBelong()
    var
        TenantReportLayoutCfgPage: TestPage "Tenant Report Layout Cfg";
        BodyKey: Text;
    begin
        // [SCENARIO] Typing a different report on a layout-scoped row would leave the layout name of the previous
        // report behind. The page rejects the change instead of letting the row reach the platform unresolvable.
        Initialize();
        EnableDocumentReportExperience();

        // [GIVEN] A configuration row scoped to one body layout of a report.
        BodyKey := CreateLayoutOnReport(BodyReportID, 'ScopedBody', Enum::"Report Layout Subtype"::Body);
        InsertCfg(BodyReportID, BodyKey, '', CreatePart('ScopedHF', Enum::"Report Layout Subtype"::HeaderFooter), '');

        TenantReportLayoutCfgPage.OpenEdit();
        TenantReportLayoutCfgPage.Filter.SetFilter("Report ID", Format(BodyReportID));
        Assert.IsTrue(TenantReportLayoutCfgPage.First(), 'The configured row should be shown on the page.');

        // [WHEN] Pointing the row at a report the layout does not belong to.
        asserterror TenantReportLayoutCfgPage."Report ID".SetValue(PartsReportID);

        // [THEN] The change is refused and names the layout that does not fit.
        Assert.ExpectedError('is not a body layout of');

        RestoreDocumentReportExperience();
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ClearPartAssignmentsClearsEveryReferencingRow()
    var
        PartLayout: Record "Report Layout List";
        TenantReportLayoutCfg: Record "Tenant Report Layout Cfg";
        HeaderComposite: Text;
        BodyKey: Text;
    begin
        // [SCENARIO] Deleting a part first clears it from every configuration row that references it, at any level,
        // and leaves those rows in place.
        Initialize();

        // [GIVEN] One header/footer part assigned both at the report level and at the layout level.
        HeaderComposite := CreatePart('SharedHF', Enum::"Report Layout Subtype"::HeaderFooter);
        BodyKey := CreateLayoutOnReport(BodyReportID, 'AssignedBody', Enum::"Report Layout Subtype"::Body);
        InsertCfg(BodyReportID, '', '', HeaderComposite, '');
        InsertCfg(BodyReportID, BodyKey, '', HeaderComposite, '');
        FindLayout(PartsReportID, 'SharedHF', PartLayout);

        // [THEN] Both rows are counted as assignments.
        Assert.AreEqual(2, LookupHelper.CountPartAssignments(PartLayout), 'Both configuration rows should count as assignments.');

        // [WHEN] Clearing the assignments of that part.
        Assert.AreEqual(2, LookupHelper.ClearPartAssignments(PartLayout), 'Both configuration rows should be reported as cleared.');

        // [THEN] Nothing references the part any more.
        Assert.AreEqual(0, LookupHelper.CountPartAssignments(PartLayout), 'No assignment should remain after clearing.');

        // [THEN] The configuration rows still exist, with the reference removed rather than the row.
        Assert.IsTrue(TenantReportLayoutCfg.Get(BodyReportID, '', ''), 'The report-level row should still exist.');
        Assert.AreEqual('', TenantReportLayoutCfg."Header Part Name", 'The report-level reference should be cleared.');
        Assert.IsTrue(TenantReportLayoutCfg.Get(BodyReportID, CopyStr(BodyKey, 1, MaxStrLen(TenantReportLayoutCfg."Layout Name")), ''), 'The layout-level row should still exist.');
        Assert.AreEqual('', TenantReportLayoutCfg."Header Part Name", 'The layout-level reference should be cleared.');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure AssignmentActionIsEnabledOnlyForBodyLayouts()
    var
        ReportLayoutList: Record "Report Layout List";
        ReportLayoutsPage: TestPage "Report Layouts";
    begin
        // [SCENARIO] A theme and header/footer can only be set on a body layout, so the action is enabled there and
        // disabled on any other layout of the same report.
        Initialize();
        EnableDocumentReportExperience();

        // [GIVEN] One body layout and one default layout on the same report.
        CreateLayoutOnReport(BodyReportID, 'GateBody', Enum::"Report Layout Subtype"::Body);
        CreateLayoutOnReport(BodyReportID, 'GateDefault', Enum::"Report Layout Subtype"::Default);

        ReportLayoutsPage.OpenView();

        // [WHEN] The body layout is selected.
        FindLayout(BodyReportID, 'GateBody', ReportLayoutList);
        ReportLayoutsPage.GoToRecord(ReportLayoutList);

        // [THEN] The assignment action is available.
        Assert.IsTrue(ReportLayoutsPage.AssignReportDefaults.Enabled(), 'Setting a theme and header-footer should be enabled on a body layout.');

        // [WHEN] A layout that is not a body layout is selected.
        FindLayout(BodyReportID, 'GateDefault', ReportLayoutList);
        ReportLayoutsPage.GoToRecord(ReportLayoutList);

        // [THEN] The assignment action is not available.
        Assert.IsFalse(ReportLayoutsPage.AssignReportDefaults.Enabled(), 'Setting a theme and header-footer should be disabled on a layout that is not a body layout.');

        ReportLayoutsPage.Close();
        RestoreDocumentReportExperience();
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ReportLayoutsExcludesThemeAndHeaderFooterParts()
    var
        ReportLayoutsPage: TestPage "Report Layouts";
    begin
        // [SCENARIO] Themes and header/footer parts are not report layouts a user picks or prints, so they are kept
        // out of the report layout list and managed on their own page.
        Initialize();
        EnableDocumentReportExperience();

        // [GIVEN] A header/footer part, a theme part, and a body layout.
        CreatePart('HiddenHF', Enum::"Report Layout Subtype"::HeaderFooter);
        CreatePart('HiddenTheme', Enum::"Report Layout Subtype"::Theme);
        CreateLayoutOnReport(BodyReportID, 'ListedBody', Enum::"Report Layout Subtype"::Body);

        ReportLayoutsPage.OpenView();

        // [THEN] Neither part is listed.
        ReportLayoutsPage.Filter.SetFilter(Name, 'HiddenHF');
        Assert.IsFalse(ReportLayoutsPage.First(), 'A header/footer part should not be listed among report layouts.');
        ReportLayoutsPage.Filter.SetFilter(Name, 'HiddenTheme');
        Assert.IsFalse(ReportLayoutsPage.First(), 'A theme part should not be listed among report layouts.');

        // [THEN] A body layout is still listed, so the filter excludes the parts and nothing more.
        ReportLayoutsPage.Filter.SetFilter(Name, 'ListedBody');
        Assert.IsTrue(ReportLayoutsPage.First(), 'A body layout should be listed among report layouts.');

        ReportLayoutsPage.Close();
        RestoreDocumentReportExperience();
    end;

    [Test]
    [HandlerFunctions('AssignmentDialogCaptureAndCancel')]
    [Scope('OnPrem')]
    procedure CompanyOverrideNoticeIsShownOnTheAssignmentDialog()
    var
        Notice: Text;
    begin
        // [SCENARIO] When a company sets its own theme and header/footer for a layout, the assignment dialog says so,
        // because the company setting is more specific and keeps applying whatever is chosen for all companies.
        Initialize();
        EnableDocumentReportExperience();

        // [GIVEN] A body layout with a tenant-wide setting and a company-scoped override.
        SeedOverriddenLayout();

        // [WHEN] Opening the assignment dialog on that layout.
        OpenAssignmentDialog();

        // [THEN] The notice is shown and names the company and both of the parts it sets.
        Assert.IsTrue(LibraryVariableStorage.DequeueBoolean(), 'The company override notice should be shown when a company sets its own parts.');
        Notice := LibraryVariableStorage.DequeueText();
        Assert.ExpectedMessage(CompanyName(), Notice);
        Assert.ExpectedMessage('OverrideHF', Notice);
        Assert.ExpectedMessage('OverrideTheme', Notice);

        // [THEN] The dialog names the layout plainly and stages the tenant-wide part, not the company override.
        Assert.AreEqual('OverriddenBody', LibraryVariableStorage.DequeueText(), 'The dialog should name the layout without the composite prefix.');
        Assert.AreEqual('TenantWideHF', LibraryVariableStorage.DequeueText(), 'The dialog should stage the tenant-wide part, not the company override.');

        // [THEN] Nothing else was shown: exactly one dialog and no confirmation on the cancel path.
        LibraryVariableStorage.AssertEmpty();

        RestoreDocumentReportExperience();
    end;

    [Test]
    [HandlerFunctions('AssignmentDialogClearHeader,ConfirmFromQueueHandler')]
    [Scope('OnPrem')]
    procedure ConfirmingTheOverrideWarningSavesTheTenantWideChange()
    var
        TenantReportLayoutCfg: Record "Tenant Report Layout Cfg";
        BodyKey: Text;
    begin
        // [SCENARIO] Accepting the warning applies the change to all other companies. Clearing both parts removes the
        // tenant-wide row rather than leaving an empty one behind.
        Initialize();
        EnableDocumentReportExperience();

        // [GIVEN] A body layout with a tenant-wide setting and a company-scoped override.
        BodyKey := SeedOverriddenLayout();

        // [WHEN] Clearing the header/footer and confirming the warning, which closes the dialog.
        LibraryVariableStorage.Enqueue(false);
        LibraryVariableStorage.Enqueue(true);
        OpenAssignmentDialog();

        // [THEN] The warning was asked once, and still explains that the company setting keeps applying.
        Assert.ExpectedMessage('keeps applying there', LibraryVariableStorage.DequeueText());
        LibraryVariableStorage.AssertEmpty();

        // [THEN] The tenant-wide row is gone.
        Assert.IsFalse(
            TenantReportLayoutCfg.Get(BodyReportID, CopyStr(BodyKey, 1, MaxStrLen(TenantReportLayoutCfg."Layout Name")), ''),
            'Clearing both parts should remove the tenant-wide row instead of leaving it empty.');

        // [THEN] The company override is untouched, since the warning said it keeps applying.
        Assert.IsTrue(
            TenantReportLayoutCfg.Get(BodyReportID, CopyStr(BodyKey, 1, MaxStrLen(TenantReportLayoutCfg."Layout Name")), CopyStr(CompanyName(), 1, MaxStrLen(TenantReportLayoutCfg."Company Name"))),
            'The company override should survive a tenant-wide change.');
        Assert.AreEqual('OverrideHF', LookupHelper.DecodeLayoutName(TenantReportLayoutCfg."Header Part Name"), 'The company override should keep its header/footer part.');

        RestoreDocumentReportExperience();
    end;

    [Test]
    [HandlerFunctions('AssignmentDialogClearHeader,ConfirmFromQueueHandler')]
    [Scope('OnPrem')]
    procedure DecliningTheOverrideWarningLeavesTheTenantWideSettingUnchanged()
    var
        TenantReportLayoutCfg: Record "Tenant Report Layout Cfg";
        BodyKey: Text;
    begin
        // [SCENARIO] Declining the warning writes nothing, so the tenant-wide setting is left exactly as it was.
        Initialize();
        EnableDocumentReportExperience();

        // [GIVEN] A body layout with a tenant-wide setting and a company-scoped override.
        BodyKey := SeedOverriddenLayout();

        // [WHEN] Clearing the header/footer and declining the warning, which refuses the close.
        LibraryVariableStorage.Enqueue(true);
        LibraryVariableStorage.Enqueue(false);
        OpenAssignmentDialog();

        // [THEN] The warning was asked once, and still explains that the company setting keeps applying.
        Assert.ExpectedMessage('keeps applying there', LibraryVariableStorage.DequeueText());
        LibraryVariableStorage.AssertEmpty();

        // [THEN] The tenant-wide row still carries the part it started with.
        Assert.IsTrue(
            TenantReportLayoutCfg.Get(BodyReportID, CopyStr(BodyKey, 1, MaxStrLen(TenantReportLayoutCfg."Layout Name")), ''),
            'Declining the warning should leave the tenant-wide row in place.');
        Assert.AreEqual('TenantWideHF', LookupHelper.DecodeLayoutName(TenantReportLayoutCfg."Header Part Name"), 'Declining the warning should not clear the tenant-wide header/footer part.');

        RestoreDocumentReportExperience();
    end;

    [Test]
    [Scope('OnPrem')]
    procedure AddGlobalDefaultCreatesTheWildcardRowAndIsIdempotent()
    var
        TenantReportLayoutCfg: Record "Tenant Report Layout Cfg";
        TenantReportLayoutCfgPage: TestPage "Tenant Report Layout Cfg";
    begin
        // [SCENARIO] The global default is the row that applies when nothing more specific is set. The action creates it,
        // and goes to it when it is already there, so it can be used twice without a duplicate key.
        Initialize();
        EnableDocumentReportExperience();

        TenantReportLayoutCfgPage.OpenEdit();

        // [WHEN] Adding the global default.
        TenantReportLayoutCfgPage.SetForAllReports.Invoke();

        // [THEN] The wildcard row exists.
        Assert.IsTrue(TenantReportLayoutCfg.Get(0, '', ''), 'Add global default should create the row that covers every report.');

        // [WHEN] Adding it again.
        TenantReportLayoutCfgPage.SetForAllReports.Invoke();
        TenantReportLayoutCfgPage.Close();

        // [THEN] There is still exactly one.
        TenantReportLayoutCfg.Reset();
        TenantReportLayoutCfg.SetRange("Report ID", 0);
        TenantReportLayoutCfg.SetRange("Layout Name", '');
        TenantReportLayoutCfg.SetRange("Company Name", '');
        Assert.AreEqual(1, TenantReportLayoutCfg.Count(), 'Add global default should go to the existing row, not add a second one.');

        RestoreDocumentReportExperience();
    end;

    [Test]
    [HandlerFunctions('PickBodyLayoutHandler')]
    [Scope('OnPrem')]
    procedure SetForOneReportCoversEveryLayoutOfThatReport()
    var
        TenantReportLayoutCfg: Record "Tenant Report Layout Cfg";
        TenantReportLayoutCfgPage: TestPage "Tenant Report Layout Cfg";
    begin
        // [SCENARIO] The user picks a body layout to identify the report, and the row that covers all of that report's
        // layouts is created - an empty Layout Name, not the layout that was picked.
        Initialize();
        EnableDocumentReportExperience();
        CreateLayoutOnReport(BodyReportID, 'ScopeReportBody', Enum::"Report Layout Subtype"::Body);

        // [WHEN] Setting defaults for one report.
        LibraryVariableStorage.Enqueue('ScopeReportBody');
        TenantReportLayoutCfgPage.OpenEdit();
        TenantReportLayoutCfgPage.SetForOneReport.Invoke();
        TenantReportLayoutCfgPage.Close();

        // [THEN] The report-level row exists and names no layout.
        Assert.IsTrue(TenantReportLayoutCfg.Get(BodyReportID, '', ''), 'Set for one report should create the row covering every layout of the report.');
        LibraryVariableStorage.AssertEmpty();

        RestoreDocumentReportExperience();
    end;

    [Test]
    [HandlerFunctions('PickBodyLayoutHandler')]
    [Scope('OnPrem')]
    procedure SetForOneLayoutCoversOnlyThatLayout()
    var
        TenantReportLayoutCfg: Record "Tenant Report Layout Cfg";
        TenantReportLayoutCfgPage: TestPage "Tenant Report Layout Cfg";
        BodyKey: Text;
    begin
        // [SCENARIO] Setting defaults for one layout keys the row to that layout's composite reference.
        Initialize();
        EnableDocumentReportExperience();
        BodyKey := CreateLayoutOnReport(BodyReportID, 'ScopeLayoutBody', Enum::"Report Layout Subtype"::Body);

        // [WHEN] Setting defaults for one layout.
        LibraryVariableStorage.Enqueue('ScopeLayoutBody');
        TenantReportLayoutCfgPage.OpenEdit();
        TenantReportLayoutCfgPage.SetForOneLayout.Invoke();
        TenantReportLayoutCfgPage.Close();

        // [THEN] The row is keyed to that layout, and the report-wide row was not created instead.
        Assert.IsTrue(
            TenantReportLayoutCfg.Get(BodyReportID, CopyStr(BodyKey, 1, MaxStrLen(TenantReportLayoutCfg."Layout Name")), ''),
            'Set for one layout should create the row keyed to the picked layout.');
        Assert.IsFalse(TenantReportLayoutCfg.Get(BodyReportID, '', ''), 'Set for one layout should not create the report-wide row.');
        LibraryVariableStorage.AssertEmpty();

        RestoreDocumentReportExperience();
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ApplyToAllLayoutsWidensTheRowAndKeepsItsParts()
    var
        TenantReportLayoutCfg: Record "Tenant Report Layout Cfg";
        TenantReportLayoutCfgPage: TestPage "Tenant Report Layout Cfg";
        HeaderComposite: Text;
        BodyKey: Text;
    begin
        // [SCENARIO] Widening a layout-scoped row makes it cover every layout of the report, carrying its parts across
        // rather than starting a new row.
        Initialize();
        EnableDocumentReportExperience();
        BodyKey := CreateLayoutOnReport(BodyReportID, 'WidenBody', Enum::"Report Layout Subtype"::Body);
        HeaderComposite := CreatePart('WidenHF', Enum::"Report Layout Subtype"::HeaderFooter);
        InsertCfg(BodyReportID, BodyKey, '', HeaderComposite, '');

        // [WHEN] Applying the row to all layouts.
        TenantReportLayoutCfg.Get(BodyReportID, CopyStr(BodyKey, 1, MaxStrLen(TenantReportLayoutCfg."Layout Name")), '');
        TenantReportLayoutCfgPage.OpenEdit();
        TenantReportLayoutCfgPage.GoToRecord(TenantReportLayoutCfg);
        TenantReportLayoutCfgPage.WidenToAllLayouts.Invoke();
        TenantReportLayoutCfgPage.Close();

        // [THEN] The layout-scoped row is gone and the report-wide row carries the same part.
        Assert.IsFalse(
            TenantReportLayoutCfg.Get(BodyReportID, CopyStr(BodyKey, 1, MaxStrLen(TenantReportLayoutCfg."Layout Name")), ''),
            'The layout-scoped row should have been renamed, not left behind.');
        Assert.IsTrue(TenantReportLayoutCfg.Get(BodyReportID, '', ''), 'The row should now cover every layout of the report.');
        Assert.AreEqual('WidenHF', LookupHelper.DecodeLayoutName(TenantReportLayoutCfg."Header Part Name"), 'Widening the row should carry its parts across.');

        RestoreDocumentReportExperience();
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ApplyToAllLayoutsIsRefusedWhenTheWiderRowAlreadyExists()
    var
        TenantReportLayoutCfg: Record "Tenant Report Layout Cfg";
        TenantReportLayoutCfgPage: TestPage "Tenant Report Layout Cfg";
        BodyKey: Text;
    begin
        // [SCENARIO] Widening onto a scope that another row already owns is refused, naming the row that owns it,
        // instead of failing on a duplicate key.
        Initialize();
        EnableDocumentReportExperience();
        BodyKey := CreateLayoutOnReport(BodyReportID, 'ClashBody', Enum::"Report Layout Subtype"::Body);
        InsertCfg(BodyReportID, BodyKey, '', CreatePart('ClashLayoutHF', Enum::"Report Layout Subtype"::HeaderFooter), '');
        InsertCfg(BodyReportID, '', '', CreatePart('ClashReportHF', Enum::"Report Layout Subtype"::HeaderFooter), '');

        TenantReportLayoutCfg.Get(BodyReportID, CopyStr(BodyKey, 1, MaxStrLen(TenantReportLayoutCfg."Layout Name")), '');
        TenantReportLayoutCfgPage.OpenEdit();
        TenantReportLayoutCfgPage.GoToRecord(TenantReportLayoutCfg);

        // [WHEN] Applying the row to all layouts, where that scope is taken.
        asserterror TenantReportLayoutCfgPage.WidenToAllLayouts.Invoke();

        // [THEN] The clash is reported, naming the scope that is already taken rather than failing on a duplicate key.
        Assert.ExpectedError('already exists');
        Assert.ExpectedError('All layouts of');

        RestoreDocumentReportExperience();
    end;

    [Test]
    [HandlerFunctions('NewLayoutSubtypeDialogHandler')]
    [Scope('OnPrem')]
    procedure NewWordLayoutDefaultsToTheBodySubtype()
    var
        ReportLayoutList: Record "Report Layout List";
        ReportLayoutsPage: TestPage "Report Layouts";
    begin
        // [SCENARIO] A theme and header/footer are merged onto a body layout, so a new Word layout is offered as Body.
        Initialize();
        EnableDocumentReportExperience();

        // [WHEN] Creating a Word layout without touching the subtype.
        LibraryVariableStorage.Enqueue('SubtypeLeftAsOffered');
        LibraryVariableStorage.Enqueue('Word');
        LibraryVariableStorage.Enqueue('');
        ReportLayoutsPage.OpenView();
        ReportLayoutsPage.NewLayout.Invoke();
        ReportLayoutsPage.Close();

        // [THEN] It is created as a body layout.
        FindLayout(BodyReportID, 'SubtypeLeftAsOffered', ReportLayoutList);
        Assert.AreEqual(
            ReportLayoutList."Layout Subtype"::Body, ReportLayoutList."Layout Subtype",
            'A new Word layout should be created as a body layout.');
        LibraryVariableStorage.AssertEmpty();

        RestoreDocumentReportExperience();
    end;

    [Test]
    [HandlerFunctions('NewLayoutSubtypeDialogHandler')]
    [Scope('OnPrem')]
    procedure NewWordLayoutCanBeCreatedAsDefaultSubtype()
    var
        ReportLayoutList: Record "Report Layout List";
        ReportLayoutsPage: TestPage "Report Layouts";
    begin
        // [SCENARIO] Body is only the offer, not the only option: a Word layout can still be a stand-alone one.
        Initialize();
        EnableDocumentReportExperience();

        // [WHEN] Creating a Word layout and choosing Default.
        LibraryVariableStorage.Enqueue('SubtypeChosenDefault');
        LibraryVariableStorage.Enqueue('Word');
        LibraryVariableStorage.Enqueue('Default');
        ReportLayoutsPage.OpenView();
        ReportLayoutsPage.NewLayout.Invoke();
        ReportLayoutsPage.Close();

        // [THEN] It is created as a default layout.
        FindLayout(BodyReportID, 'SubtypeChosenDefault', ReportLayoutList);
        Assert.AreEqual(
            ReportLayoutList."Layout Subtype"::Default, ReportLayoutList."Layout Subtype",
            'Choosing Default should create a stand-alone layout, not a body layout.');
        LibraryVariableStorage.AssertEmpty();

        RestoreDocumentReportExperience();
    end;

    [Test]
    [HandlerFunctions('NewLayoutBodyOnNonWordHandler')]
    [Scope('OnPrem')]
    procedure BodySubtypeIsRefusedForANonWordFormat()
    begin
        // [SCENARIO] Only a Word document can carry a merged theme and header/footer, so Body is refused for any other
        // format, naming Word.
        Initialize();
        EnableDocumentReportExperience();

        // [WHEN] Choosing Body for an RDLC layout.
        ReportLayoutsNewLayout();

        // [THEN] The choice is refused and explains that it applies to Word only.
        Assert.ExpectedMessage('Only a Word layout can be a body layout', LibraryVariableStorage.DequeueText());
        LibraryVariableStorage.AssertEmpty();

        // [THEN] Nothing was created.
        Assert.IsFalse(TenantLayoutExists(BodyReportID, 'SubtypeGuard'), 'A refused subtype should not leave a layout behind.');

        RestoreDocumentReportExperience();
    end;

    [Test]
    [HandlerFunctions('ConfirmFromQueueHandler')]
    [Scope('OnPrem')]
    procedure DeletingAnAssignedPartClearsItsAssignments()
    var
        TenantReportLayoutCfg: Record "Tenant Report Layout Cfg";
        PartLayout: Record "Report Layout List";
        ReportThemePage: TestPage "Report Theme and Header/Footer";
    begin
        // [SCENARIO] Deleting a part that reports still reference warns about those assignments, then clears them so no
        // configuration row is left pointing at a part that no longer exists.
        Initialize();
        EnableDocumentReportExperience();
        InsertCfg(BodyReportID, '', '', CreatePart('DeleteAssignedHF', Enum::"Report Layout Subtype"::HeaderFooter), '');
        FindLayout(PartsReportID, 'DeleteAssignedHF', PartLayout);

        // [WHEN] Deleting the part and confirming.
        LibraryVariableStorage.Enqueue(true);
        ReportThemePage.OpenView();
        ReportThemePage.GoToRecord(PartLayout);
        ReportThemePage.DeleteArtifact.Invoke();
        ReportThemePage.Close();

        // [THEN] The question asked was the one that warns about existing assignments, not the plain delete question.
        Assert.ExpectedMessage('Deleting it will clear those assignments', LibraryVariableStorage.DequeueText());
        LibraryVariableStorage.AssertEmpty();

        // [THEN] The part is gone and the configuration row survives with the reference cleared.
        Assert.IsFalse(TenantLayoutExists(PartsReportID, 'DeleteAssignedHF'), 'The part should have been deleted.');
        Assert.IsTrue(TenantReportLayoutCfg.Get(BodyReportID, '', ''), 'The configuration row should survive the deletion.');
        Assert.AreEqual('', TenantReportLayoutCfg."Header Part Name", 'Deleting the part should clear the assignment.');

        RestoreDocumentReportExperience();
    end;

    [Test]
    [HandlerFunctions('ConfirmFromQueueHandler')]
    [Scope('OnPrem')]
    procedure DecliningTheDeleteKeepsThePart()
    var
        PartLayout: Record "Report Layout List";
        ReportThemePage: TestPage "Report Theme and Header/Footer";
    begin
        // [SCENARIO] An unassigned part is confirmed with the plain question, and declining it deletes nothing.
        Initialize();
        EnableDocumentReportExperience();
        CreatePart('DeleteDeclinedHF', Enum::"Report Layout Subtype"::HeaderFooter);
        FindLayout(PartsReportID, 'DeleteDeclinedHF', PartLayout);

        // [WHEN] Deleting the part and declining.
        LibraryVariableStorage.Enqueue(false);
        ReportThemePage.OpenView();
        ReportThemePage.GoToRecord(PartLayout);
        ReportThemePage.DeleteArtifact.Invoke();
        ReportThemePage.Close();

        // [THEN] An unassigned part is asked about plainly, with no mention of configurations.
        Assert.ExpectedMessage('Delete the artifact', LibraryVariableStorage.DequeueText());
        LibraryVariableStorage.AssertEmpty();

        // [THEN] The part is still there.
        Assert.IsTrue(TenantLayoutExists(PartsReportID, 'DeleteDeclinedHF'), 'Declining the confirmation should keep the part.');

        RestoreDocumentReportExperience();
    end;

    [Test]
    [HandlerFunctions('PartInfoMessageHandler')]
    [Scope('OnPrem')]
    procedure ShowLayoutPartsReportsAReportDefaultAssignment()
    var
        ActualMessage: Text;
    begin
        // [SCENARIO 648842] Show layout parts on the Report Layout Selection page reports a report-level assignment
        // with the 'Report default' source, resolved through the layout the report actually uses.
        Initialize();
        EnableDocumentReportExperience();
        CreateLayoutOnReport(BodyReportID, 'ReportDefaultBody', Enum::"Report Layout Subtype"::Body);
        SetDefaultLayout(BodyReportID, 'ReportDefaultBody');

        // [GIVEN] A report-level assignment (this report, all layouts) and no layout-scoped assignment.
        InsertCfg(BodyReportID, '', '', CreatePart('SelectionRepHF', Enum::"Report Layout Subtype"::HeaderFooter), CreatePart('SelectionRepTheme', Enum::"Report Layout Subtype"::Theme));

        // [WHEN] Invoking Show layout parts for that report.
        InvokeShowLayoutParts(BodyReportID);

        // [THEN] Both parts are reported as coming from the report default.
        ActualMessage := LibraryVariableStorage.DequeueText();
        Assert.ExpectedMessage('SelectionRepHF (from ' + ReportDefaultSourceTok + ')', ActualMessage);
        Assert.ExpectedMessage('SelectionRepTheme (from ' + ReportDefaultSourceTok + ')', ActualMessage);
        LibraryVariableStorage.AssertEmpty();

        RestoreDocumentReportExperience();
    end;

    [Test]
    [HandlerFunctions('PartInfoMessageHandler')]
    [Scope('OnPrem')]
    procedure ShowLayoutPartsPrefersTheAssignmentOnTheDefaultLayout()
    var
        ActualMessage: Text;
        BodyKey: Text;
    begin
        // [SCENARIO 648842] When the default layout of the report carries its own header/footer assignment, Show
        // layout parts reports that assignment - not the report-level one it would otherwise fall back to. Before
        // the fix the action always resolved with an empty layout name, so the layout-scoped row was never seen.
        Initialize();
        EnableDocumentReportExperience();

        // [GIVEN] A layout that is the default for the report, with a header assigned on the layout itself, and a
        // different header assigned at the report level.
        BodyKey := CreateLayoutOnReport(BodyReportID, 'SelectionBody', Enum::"Report Layout Subtype"::Body);
        SetDefaultLayout(BodyReportID, 'SelectionBody');
        InsertCfg(BodyReportID, '', '', CreatePart('LosingRepHF', Enum::"Report Layout Subtype"::HeaderFooter), '');
        InsertCfg(BodyReportID, BodyKey, '', CreatePart('WinningLayoutHF', Enum::"Report Layout Subtype"::HeaderFooter), '');

        // [WHEN] Invoking Show layout parts for that report.
        InvokeShowLayoutParts(BodyReportID);

        // [THEN] The assignment on the default layout wins and is reported as 'This layout'.
        ActualMessage := LibraryVariableStorage.DequeueText();
        Assert.ExpectedMessage('WinningLayoutHF (from ' + ThisLayoutSourceTok + ')', ActualMessage);
        Assert.AreEqual(0, StrPos(ActualMessage, 'LosingRepHF'), 'The report-level assignment must not win over the one on the default layout.');
        LibraryVariableStorage.AssertEmpty();

        RestoreDocumentReportExperience();
    end;

    [Test]
    [Scope('OnPrem')]
    procedure StatusOfTheDefaultLayoutCannotBeChanged()
    begin
        // [SCENARIO 649379] A layout that is the default for the report in this company cannot be moved out of
        // Approved, because that would leave the report with an unapproved default.
        Initialize();

        // [GIVEN] An approved layout that is the default for the report in this company.
        CreateLayoutOnReport(BodyReportID, 'CurrentDefaultBody', Enum::"Report Layout Subtype"::Body);
        SetLayoutStatusTo(BodyReportID, 'CurrentDefaultBody', Enum::"Report Layout Status"::Approved);
        SetDefaultLayout(BodyReportID, 'CurrentDefaultBody');

        // [WHEN] Setting its status to Draft.
        asserterror SetLayoutStatusBatchAs(ThisCompany(), BodyReportID, 'CurrentDefaultBody', Enum::"Report Layout Status"::Draft);

        // [THEN] The status change is refused and the message names the layout.
        Assert.ExpectedError('while it is the default layout');
        Assert.ExpectedError('CurrentDefaultBody');

        ClearDefaultLayoutSelections();
    end;

    [Test]
    [Scope('OnPrem')]
    procedure StatusChangeIgnoresADefaultLeftBehindByADeletedCompany()
    var
        UpdateCount: Integer;
    begin
        // [SCENARIO 649379] A selection row can outlive the company it names. Treating one as a blocker would
        // strand the layout, with an error telling the user to choose another default in a company they cannot open.
        Initialize();

        // [GIVEN] An approved global layout recorded as the default for a company that does not exist.
        CreateLayoutOnReport(BodyReportID, 'StaleDefaultBody', Enum::"Report Layout Subtype"::Body);
        SetLayoutStatusTo(BodyReportID, 'StaleDefaultBody', Enum::"Report Layout Status"::Approved);
        SelectDefaultLayoutInCompany(BodyReportID, 'StaleDefaultBody', MissingCompanyTok);

        // [WHEN] Setting its status to Draft.
        UpdateCount := SetLayoutStatusBatchAs(ThisCompany(), BodyReportID, 'StaleDefaultBody', Enum::"Report Layout Status"::Draft);

        // [THEN] The stale row is ignored and the status change goes through.
        Assert.AreEqual(1, UpdateCount, 'A default left behind by a deleted company should not block the change.');

        ClearDefaultLayoutSelections();
    end;

    [Test]
    [Scope('OnPrem')]
    procedure StatusOfADefaultThatIsAlreadyUnapprovedCanStillChange()
    var
        UpdateCount: Integer;
    begin
        // [SCENARIO 649379] The guard protects an approved default. One that is already unapproved loses nothing
        // by moving between the other statuses, so the approval flow must stay open to it.
        Initialize();

        // [GIVEN] A draft layout that is the default for the report.
        CreateLayoutOnReport(BodyReportID, 'DraftDefaultBody', Enum::"Report Layout Subtype"::Body);
        SetLayoutStatusTo(BodyReportID, 'DraftDefaultBody', Enum::"Report Layout Status"::Draft);
        SetDefaultLayout(BodyReportID, 'DraftDefaultBody');

        // [WHEN] Moving it on to Pending Approval.
        UpdateCount := SetLayoutStatusBatchAs(ThisCompany(), BodyReportID, 'DraftDefaultBody', Enum::"Report Layout Status"::"Pending Approval");

        // [THEN] The status change goes through.
        Assert.AreEqual(1, UpdateCount, 'An already unapproved default should still be able to change status.');

        ClearDefaultLayoutSelections();
    end;

    [Test]
    [Scope('OnPrem')]
    procedure StatusOfALayoutThatIsDefaultInAnotherCompanyCannotBeChanged()
    begin
        // [SCENARIO 649379] The status of a global layout is written once for every company, so a default selected
        // in another company has to be checked too - otherwise that company is left with exactly the unapproved
        // default this guard exists to prevent.
        Initialize();

        // [GIVEN] An approved global layout that is the default in this company.
        CreateLayoutOnReport(BodyReportID, 'OtherCompanyDefaultBody', Enum::"Report Layout Subtype"::Body);
        SetLayoutStatusTo(BodyReportID, 'OtherCompanyDefaultBody', Enum::"Report Layout Status"::Approved);
        SelectDefaultLayoutInCompany(BodyReportID, 'OtherCompanyDefaultBody', ThisCompany());

        // [WHEN] Setting its status to Draft while the action runs as a different company.
        // The roles are the way round they are so the test does not depend on how many companies the test database
        // has: the action runs as a company that holds no default, which leaves this company - a real one, which is
        // what the guard requires before it treats a company as affected - playing the other company.
        asserterror SetLayoutStatusBatchAs(ActingCompanyTok, BodyReportID, 'OtherCompanyDefaultBody', Enum::"Report Layout Status"::Draft);

        // [THEN] The status change is refused and the message names the company that would lose its default.
        Assert.ExpectedError('the status applies to all companies');
        Assert.ExpectedError(CompanyName());

        ClearDefaultLayoutSelections();
    end;

    [Test]
    [HandlerFunctions('FallbackNotificationHandler')]
    [Scope('OnPrem')]
    procedure CompanyScopedStatusChangeIgnoresADefaultInAnotherCompany()
    var
        UpdateCount: Integer;
    begin
        // [SCENARIO 649379] A layout whose status is overridden per company changes in this company only, so a
        // default selected in another company is untouched by it and must not block the change.
        Initialize();

        // [GIVEN] An extension-installed layout whose status is overridden for the company the action runs as,
        // and which is the default in another company.
        SeedCompanyScopedStatusOverride(BodyReportID, ExtensionLayoutTok, ActingCompanyTok);
        SelectDefaultLayoutInCompany(BodyReportID, ExtensionLayoutTok, ThisCompany());

        // [WHEN] Setting its status to Draft.
        UpdateCount := SetLayoutStatusBatchAs(ActingCompanyTok, BodyReportID, ExtensionLayoutTok, Enum::"Report Layout Status"::Draft);

        // [THEN] The change goes through, because it only applies to this company.
        Assert.AreEqual(1, UpdateCount, 'The company-scoped status change should be applied.');

        // [THEN] This company is told that the report now falls back to a layout that is no longer approved.
        Assert.ExpectedMessage(ExtensionLayoutTok, LibraryVariableStorage.DequeueText());
        LibraryVariableStorage.AssertEmpty();

        ClearDefaultLayoutSelections();
    end;

    [Test]
    [HandlerFunctions('FallbackNotificationHandler')]
    [Scope('OnPrem')]
    procedure StatusChangeIsAllowedWhenTheOtherCompanyKeepsItsOwnStatus()
    var
        UpdateCount: Integer;
    begin
        // [SCENARIO 649379] A company that keeps its own status for the layout is not reached by a global status
        // write, so its default must not block the change either.
        Initialize();

        // [GIVEN] An extension-installed layout that another company has as its default and overrides the status of.
        SeedCompanyScopedStatusOverride(BodyReportID, ExtensionLayoutTok, ThisCompany());
        SelectDefaultLayoutInCompany(BodyReportID, ExtensionLayoutTok, ThisCompany());

        // [WHEN] Setting its status to Draft, acting as a company that keeps no status of its own, so the change
        // applies to all companies.
        UpdateCount := SetLayoutStatusBatchAs(ActingCompanyTok, BodyReportID, ExtensionLayoutTok, Enum::"Report Layout Status"::Draft);

        // [THEN] The change goes through, and this company is told about the fallback.
        Assert.AreEqual(1, UpdateCount, 'The global status change should be applied.');
        Assert.ExpectedMessage(ExtensionLayoutTok, LibraryVariableStorage.DequeueText());
        LibraryVariableStorage.AssertEmpty();

        ClearDefaultLayoutSelections();
    end;

    local procedure ReportLayoutsNewLayout()
    var
        ReportLayoutsPage: TestPage "Report Layouts";
    begin
        ReportLayoutsPage.OpenView();
        ReportLayoutsPage.NewLayout.Invoke();
        ReportLayoutsPage.Close();
    end;

    [ModalPageHandler]
    procedure PickBodyLayoutHandler(var ReportLayouts: TestPage "Report Layouts")
    var
        ReportLayoutList: Record "Report Layout List";
    begin
        FindLayout(BodyReportID, LibraryVariableStorage.DequeueText(), ReportLayoutList);
        ReportLayouts.GoToRecord(ReportLayoutList);
        ReportLayouts.OK().Invoke();
    end;

    [ModalPageHandler]
    procedure NewLayoutSubtypeDialogHandler(var ReportLayoutNewDialog: TestPage "Report Layout New Dialog")
    var
        LayoutName: Text;
        SubtypeChoice: Text;
    begin
        LayoutName := LibraryVariableStorage.DequeueText();
        ReportLayoutNewDialog.ReportID.SetValue(BodyReportID);
        ReportLayoutNewDialog.LayoutName.SetValue(LayoutName);
        ReportLayoutNewDialog.Description.SetValue(LayoutName);
        ReportLayoutNewDialog."Format Options".SetValue(LibraryVariableStorage.DequeueText());
        ReportLayoutNewDialog.CreateEmptyLayout.SetValue(true);

        SubtypeChoice := LibraryVariableStorage.DequeueText();
        if SubtypeChoice <> '' then
            ReportLayoutNewDialog.BodySubtype.SetValue(SubtypeChoice);

        ReportLayoutNewDialog.OK().Invoke();
    end;

    [ModalPageHandler]
    procedure NewLayoutBodyOnNonWordHandler(var ReportLayoutNewDialog: TestPage "Report Layout New Dialog")
    begin
        ReportLayoutNewDialog.ReportID.SetValue(BodyReportID);
        ReportLayoutNewDialog.LayoutName.SetValue('SubtypeGuard');
        ReportLayoutNewDialog.Description.SetValue('SubtypeGuard');
        ReportLayoutNewDialog."Format Options".SetValue('RDLC');

        asserterror ReportLayoutNewDialog.BodySubtype.SetValue('Body');
        LibraryVariableStorage.Enqueue(GetLastErrorText());

        ReportLayoutNewDialog.Cancel().Invoke();
    end;

    local procedure SeedOverriddenLayout() BodyKey: Text
    begin
        BodyKey := CreateLayoutOnReport(BodyReportID, 'OverriddenBody', Enum::"Report Layout Subtype"::Body);
        InsertCfg(BodyReportID, BodyKey, '', CreatePart('TenantWideHF', Enum::"Report Layout Subtype"::HeaderFooter), '');
        InsertCfg(BodyReportID, BodyKey, CopyStr(CompanyName(), 1, 30), CreatePart('OverrideHF', Enum::"Report Layout Subtype"::HeaderFooter), CreatePart('OverrideTheme', Enum::"Report Layout Subtype"::Theme));
    end;

    local procedure OpenAssignmentDialog()
    var
        ReportLayoutList: Record "Report Layout List";
        ReportLayoutsPage: TestPage "Report Layouts";
    begin
        ReportLayoutsPage.OpenView();
        FindLayout(BodyReportID, 'OverriddenBody', ReportLayoutList);
        ReportLayoutsPage.GoToRecord(ReportLayoutList);
        ReportLayoutsPage.AssignReportDefaults.Invoke();
        ReportLayoutsPage.Close();
    end;

    [ModalPageHandler]
    procedure AssignmentDialogCaptureAndCancel(var HeaderFooterThemeAssignment: TestPage "Header/Footer Theme Assignment")
    begin
        LibraryVariableStorage.Enqueue(HeaderFooterThemeAssignment.CompanyOverrideDisplay.Visible());
        LibraryVariableStorage.Enqueue(HeaderFooterThemeAssignment.CompanyOverrideDisplay.Value());
        LibraryVariableStorage.Enqueue(HeaderFooterThemeAssignment.LayoutNameDisplay.Value());
        LibraryVariableStorage.Enqueue(HeaderFooterThemeAssignment.HeaderPartDisplay.Value());
        HeaderFooterThemeAssignment.Cancel().Invoke();
    end;

    [ModalPageHandler]
    procedure AssignmentDialogClearHeader(var HeaderFooterThemeAssignment: TestPage "Header/Footer Theme Assignment")
    var
        CloseIsRefused: Boolean;
    begin
        CloseIsRefused := LibraryVariableStorage.DequeueBoolean();

        HeaderFooterThemeAssignment.HeaderPartDisplay.SetValue('');
        HeaderFooterThemeAssignment.OK().Invoke();

        if CloseIsRefused then
            HeaderFooterThemeAssignment.Cancel().Invoke();
    end;

    [ConfirmHandler]
    procedure ConfirmFromQueueHandler(Question: Text[1024]; var Reply: Boolean)
    begin
        Reply := LibraryVariableStorage.DequeueBoolean();
        LibraryVariableStorage.Enqueue(Question);
    end;

    [MessageHandler]
    procedure PartInfoMessageHandler(Message: Text[1024])
    begin
        LibraryVariableStorage.Enqueue(Message);
    end;

    [SendNotificationHandler]
    procedure FallbackNotificationHandler(var FallbackNotification: Notification): Boolean
    begin
        LibraryVariableStorage.Enqueue(FallbackNotification.Message);
    end;

    [Test]
    [HandlerFunctions('PartChoiceHandler')]
    [Scope('OnPrem')]
    procedure PickerDistinguishesNoneInheritAndCancel()
    var
        Composite: Text;
        EmptyAppId: Guid;
    begin
        Initialize();
        Composite := LookupHelper.EncodeCompositeName(EmptyAppId, 'None');
        LibraryVariableStorage.Enqueue(0);
        Assert.IsFalse(LookupHelper.LookupCompositePart(Enum::"Report Layout Subtype"::Theme, Composite), 'Cancel must not assign.');
        Assert.AreEqual(LookupHelper.EncodeCompositeName(EmptyAppId, 'None'), Composite, 'Cancel must preserve the reference.');

        LibraryVariableStorage.Enqueue(2);
        Assert.IsTrue(LookupHelper.LookupCompositePart(Enum::"Report Layout Subtype"::Theme, Composite), 'None is an explicit choice.');
        Assert.AreEqual('::none', Composite, 'None must use the exact platform sentinel.');
        Assert.AreEqual(NoneTok, LookupHelper.DecodeLayoutName(Composite), 'The sentinel must display as None.');

        LibraryVariableStorage.Enqueue(1);
        Assert.IsTrue(LookupHelper.LookupCompositePart(Enum::"Report Layout Subtype"::Theme, Composite), 'Inheritance is an explicit choice.');
        Assert.AreEqual('', Composite, 'Inheritance must clear the reference.');
        Assert.AreEqual('Inherit', LookupHelper.PartAssignmentDisplay(Composite), 'Inheritance must have an explicit display.');
        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    [Scope('OnPrem')]
    procedure PartReferenceUsesExactReportAndTenantOwner()
    var
        Part: Record "Report Layout List";
        EmptyAppId: Guid;
        WrongAppId: Guid;
        Composite: Text;
    begin
        Initialize();
        Composite := CreateLayoutOnReport(BodyReportID, 'LocalScopeTheme', Enum::"Report Layout Subtype"::Theme);
        Assert.IsTrue(LookupHelper.FindPartReference(BodyReportID, Composite, Enum::"Report Layout Subtype"::Theme, Part), 'The owning report can use a local part.');
        Assert.AreEqual(EmptyAppId, Part."Application ID", 'Tenant ownership must be matched exactly.');
        Assert.IsFalse(LookupHelper.FindPartReference(0, Composite, Enum::"Report Layout Subtype"::Theme, Part), 'Company/global defaults cannot use a report-local part.');
        Assert.IsFalse(LookupHelper.FindPartReference(Report::"Notification Email", Composite, Enum::"Report Layout Subtype"::Theme, Part), 'Another report cannot use the local part.');
        WrongAppId := CreateGuid();
        Assert.IsFalse(LookupHelper.FindPartReference(BodyReportID, LookupHelper.EncodeCompositeName(WrongAppId, 'LocalScopeTheme'), Enum::"Report Layout Subtype"::Theme, Part), 'Another application cannot match a tenant part.');
        Assert.IsFalse(LookupHelper.FindPartReference(BodyReportID, '::none', Enum::"Report Layout Subtype"::Theme, Part), 'None is not a layout.');
        Composite := CreatePart('None', Enum::"Report Layout Subtype"::Theme);
        Assert.IsTrue(LookupHelper.FindPartReference(BodyReportID, Composite, Enum::"Report Layout Subtype"::Theme, Part), 'A real part named None must remain selectable.');
    end;

    [Test]
    [HandlerFunctions('PartChoiceHandler')]
    [Scope('OnPrem')]
    procedure CompanyPickerStoresNoneAndClearsInheritance()
    var
        Cfg: Record "Tenant Report Layout Cfg";
        Display: Text;
    begin
        Initialize();
        LibraryVariableStorage.Enqueue(2);
        Assert.IsTrue(LookupHelper.AssignCompanyDefaultPart(Enum::"Report Layout Subtype"::Theme, Display), 'The company None choice must be accepted.');
        Cfg.Get(0, '', CompanyName());
        Assert.AreEqual('::none', Cfg."Theme Part Name", 'Company None must persist the platform sentinel.');
        Assert.AreEqual(NoneTok, Display, 'Company None must display a localized value.');

        LibraryVariableStorage.Enqueue(1);
        Assert.IsTrue(LookupHelper.AssignCompanyDefaultPart(Enum::"Report Layout Subtype"::Theme, Display), 'The company inheritance choice must be accepted.');
        Assert.IsFalse(Cfg.Get(0, '', CompanyName()), 'Inheritance must remove an otherwise empty company configuration.');
        Assert.AreEqual('Inherit', Display, 'Company inheritance must remain distinguishable from None.');
        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    [Scope('OnPrem')]
    procedure TenantReferenceCannotBindToAnExtensionPart()
    var
        Part: Record "Report Layout List";
        EmptyAppId: Guid;
        Composite: Text;
    begin
        Initialize();
        Part.SetRange("Report ID", PartsReportID);
        Part.SetRange("Layout Subtype", Enum::"Report Layout Subtype"::Theme);
        Part.SetFilter("Application ID", '<>%1', EmptyAppId);
        Part.FindFirst();
        Composite := LookupHelper.EncodeCompositeName(EmptyAppId, Part.Name);
        Assert.IsFalse(LookupHelper.FindPartReference(BodyReportID, Composite, Enum::"Report Layout Subtype"::Theme, Part), 'An empty application ID must not fall back to an extension-owned part with the same name.');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ClearingSharedPartPreservesReportWideLocalPartAssignments()
    var
        SharedPart: Record "Report Layout List";
        Cfg: Record "Tenant Report Layout Cfg";
        Composite: Text;
    begin
        Initialize();
        CreatePart('ScopedSharedTheme', Enum::"Report Layout Subtype"::Theme);
        Composite := CreateLayoutOnReport(BodyReportID, 'ScopedLocalTheme', Enum::"Report Layout Subtype"::Theme);
        InsertCfg(BodyReportID, '', '', '', Composite);
        FindLayout(PartsReportID, 'ScopedSharedTheme', SharedPart);
        InsertCfg(0, '', '', '', LookupHelper.CompositeLayoutKey(SharedPart));

        Assert.AreEqual(1, LookupHelper.CountPartAssignments(SharedPart), 'The report-local part must not count as a reference to the shared part.');
        Assert.AreEqual(1, LookupHelper.ClearPartAssignments(SharedPart), 'Only references to the shared part must be cleared.');
        Cfg.Get(BodyReportID, '', '');
        Assert.AreEqual(Composite, Cfg."Theme Part Name", 'A report-wide local part must keep its assignment.');
        Assert.IsTrue(LookupHelper.FindPartReference(BodyReportID, '', Composite, Enum::"Report Layout Subtype"::Theme, SharedPart), 'Report-wide validation must find the local part.');
        FindLayout(BodyReportID, 'ScopedLocalTheme', SharedPart);
        Assert.AreEqual(1, LookupHelper.CountPartAssignments(SharedPart), 'Report-wide assignments must count toward local-part deletion impact.');
        Assert.AreEqual(1, LookupHelper.ClearPartAssignments(SharedPart), 'Report-wide local assignments must be cleared.');
        Cfg.Get(BodyReportID, '', '');
        Assert.AreEqual('', Cfg."Theme Part Name", 'Local-part deletion must clear the report-wide reference.');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure SharedAndLocalTenantPartIdentityCollisionIsRejected()
    begin
        Initialize();
        CreatePart('CollidingScopeTheme', Enum::"Report Layout Subtype"::Theme);
        asserterror CreateLayoutOnReport(BodyReportID, 'CollidingScopeTheme', Enum::"Report Layout Subtype"::Theme);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure PartLookupProtectsReportAndAssignmentCompanyScope()
    var
        Part: Record "Report Layout List";
        TenantLayout: Record "Tenant Report Layout";
        EmptyAppId: Guid;
    begin
        Initialize();
        CreatePart('AllCompanyScopeTheme', Enum::"Report Layout Subtype"::Theme);
        CreateLayoutOnReport(BodyReportID, 'CompanyPrivateTheme', Enum::"Report Layout Subtype"::Theme);
        TenantLayout.Get(BodyReportID, 'CompanyPrivateTheme', EmptyAppId);
        TenantLayout."Company Name" := CopyStr(CompanyName(), 1, MaxStrLen(TenantLayout."Company Name"));
        TenantLayout.Modify(true);
        FindLayout(BodyReportID, 'CompanyPrivateTheme', Part);
        Assert.IsTrue(LookupHelper.IsPartInScope(Part, BodyReportID, CompanyName(), Enum::"Report Layout Subtype"::Theme), 'A company row can select its own private part.');
        Assert.IsFalse(LookupHelper.IsPartInScope(Part, BodyReportID, '', Enum::"Report Layout Subtype"::Theme), 'An all-company row cannot select a company-private part.');
        Assert.IsFalse(LookupHelper.IsPartInScope(Part, BodyReportID, ActingCompanyTok, Enum::"Report Layout Subtype"::Theme), 'Another company cannot select the editing company''s private part.');
        Assert.IsFalse(LookupHelper.IsPartInScope(Part, 0, CompanyName(), Enum::"Report Layout Subtype"::Theme), 'A global row cannot select a local part.');
        Assert.IsFalse(LookupHelper.IsPartInScope(Part, BodyReportID, CompanyName(), Enum::"Report Layout Subtype"::HeaderFooter), 'A theme cannot be selected as a header/footer part.');

        Part.Reset();
        LookupHelper.SetPartLookupScope(Part, BodyReportID, '', Enum::"Report Layout Subtype"::Theme);
        Part.FilterGroup(0);
        Part.SetRange("Report ID");
        Part.SetRange("Layout Subtype");
        Part.SetRange(Name, 'CompanyPrivateTheme');
        Assert.IsTrue(Part.IsEmpty(), 'Clearing user filters cannot expose a part outside the assignment company.');
        Part.SetRange(Name, 'AllCompanyScopeTheme');
        Assert.IsFalse(Part.IsEmpty(), 'All-company shared parts remain available.');
        Part.SetRange(Name);
        Part.SetRange("Report ID", TestReportID);
        Assert.IsTrue(Part.IsEmpty(), 'User filters cannot widen the protected report scope.');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure PartLookupRefreshPreservesEligibilityOutsideUserFilters()
    var
        Part: Record "Report Layout List";
    begin
        Initialize();
        CreatePart('FilteredScopeTheme', Enum::"Report Layout Subtype"::Theme);
        CreatePart('OtherScopeTheme', Enum::"Report Layout Subtype"::Theme);
        LookupHelper.SetPartLookupScope(Part, BodyReportID, '', Enum::"Report Layout Subtype"::Theme);
        Part.SetRange(Name, 'FilteredScopeTheme');
        LookupHelper.SetPartLookupScope(Part, BodyReportID, '', Enum::"Report Layout Subtype"::Theme);
        Assert.AreEqual('FilteredScopeTheme', Part.GetFilter(Name), 'Refreshing eligibility must preserve the user view.');
        Part.SetRange(Name, 'OtherScopeTheme');
        Assert.IsFalse(Part.IsEmpty(), 'Removing a user filter must reveal other eligible parts after a refresh.');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ResolutionFailureIsDisplayedWithoutPoisoningTheNextRow()
    var
        HeaderDisplay, HeaderSource, ThemeDisplay, ThemeSource: Text;
    begin
        Initialize();
        LookupHelper.GetResolvedPartDisplays(-1, '', HeaderDisplay, HeaderSource, ThemeDisplay, ThemeSource);
        Assert.IsTrue(StrPos(HeaderDisplay, 'Unable to resolve layout parts:') > 0, 'Resolution errors must be shown rather than breaking the page.');
        Assert.AreEqual(HeaderDisplay, ThemeDisplay, 'A failed resolution must not display partial or stale values.');
        Assert.AreEqual('', HeaderSource, 'An error has no resolved source.');
        LookupHelper.GetResolvedPartDisplays(BodyReportID, CreateLayoutOnReport(BodyReportID, 'AfterFailureBody', Enum::"Report Layout Subtype"::Body), HeaderDisplay, HeaderSource, ThemeDisplay, ThemeSource);
        Assert.AreEqual(NoneTok, HeaderDisplay, 'The next valid row must resolve normally.');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ShowLayoutPartsRequiresTheCurrentCompany()
    var
        SelectionPage: TestPage "Report Layout Selection";
    begin
        Initialize();
        EnableDocumentReportExperience();
        SelectionPage.OpenEdit();
        SelectionPage.Filter.SetFilter("Report ID", Format(BodyReportID));
        Assert.IsTrue(SelectionPage.First(), 'The test report must be listed.');
        SelectionPage.SelectedCompany.SetValue('');
        asserterror SelectionPage.ShowLayoutParts.Invoke();
        Assert.ExpectedError('Select the current company');
        SelectionPage.Close();
        RestoreDocumentReportExperience();
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ExplicitNoneStopsFallbackAndInheritRestoresIt()
    var
        HeaderDisplay, HeaderSource, ThemeDisplay, ThemeSource : Text;
        BodyKey: Text;
    begin
        Initialize();
        BodyKey := CreateLayoutOnReport(BodyReportID, 'NoneBody', Enum::"Report Layout Subtype"::Body);
        InsertCfg(0, '', '', '', CreatePart('InheritedTheme', Enum::"Report Layout Subtype"::Theme));
        InsertCfg(BodyReportID, BodyKey, '', '', '::none');
        LookupHelper.GetResolvedPartDisplays(BodyReportID, BodyKey, HeaderDisplay, HeaderSource, ThemeDisplay, ThemeSource);
        Assert.AreEqual(NoneTok, ThemeDisplay, 'An explicit None must stop fallback.');
        Assert.AreEqual(ThisLayoutSourceTok, ThemeSource, 'An explicit None retains its source.');

        InsertCfg(BodyReportID, BodyKey, '', '', '');
        LookupHelper.GetResolvedPartDisplays(BodyReportID, BodyKey, HeaderDisplay, HeaderSource, ThemeDisplay, ThemeSource);
        Assert.AreEqual('InheritedTheme', ThemeDisplay, 'An empty reference inherits again.');
        Assert.AreEqual(GlobalDefaultSourceTok, ThemeSource, 'The platform fallback source must be displayed.');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure StandaloneDefaultLayoutDoesNotResolveCompositeParts()
    var
        ReportLayoutParts: Codeunit "Report Layout Parts";
        HeaderPart, ThemePart, LayoutKey: Text;
        HeaderSource, ThemeSource: Enum "Composite Part Source";
    begin
        Initialize();
        LayoutKey := CreateLayoutOnReport(BodyReportID, 'StandaloneDefault', Enum::"Report Layout Subtype"::Default);
        InsertCfg(0, '', '', CreatePart('StandaloneGlobalHF', Enum::"Report Layout Subtype"::HeaderFooter), CreatePart('StandaloneGlobalTheme', Enum::"Report Layout Subtype"::Theme));
        ReportLayoutParts.Resolve(BodyReportID, LayoutKey, HeaderPart, ThemePart, HeaderSource, ThemeSource);
        Assert.AreEqual('', HeaderPart, 'A standalone Default layout must not resolve header/footer parts.');
        Assert.AreEqual('', ThemePart, 'A standalone Default layout must not resolve themes.');
        Assert.AreEqual(HeaderSource::None, HeaderSource, 'There must be no header/footer source.');
        Assert.AreEqual(ThemeSource::None, ThemeSource, 'There must be no theme source.');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure SelectionAssignmentsAreCountedClearedAndDisplayed()
    var
        Selection: Record "Tenant Report Layout Selection";
        Part: Record "Report Layout List";
        ReportLayoutParts: Codeunit "Report Layout Parts";
        HeaderDisplay, HeaderSource, ThemeDisplay, ThemeSource : Text;
        HeaderPart, ThemePart, Composite: Text;
        PlatformHeaderSource, PlatformThemeSource: Enum "Composite Part Source";
    begin
        Initialize();
        CreateLayoutOnReport(BodyReportID, 'SelectedBody', Enum::"Report Layout Subtype"::Body);
        SetDefaultLayout(BodyReportID, 'SelectedBody');
        Composite := CreatePart('SelectionTheme', Enum::"Report Layout Subtype"::Theme);
        FindLayout(PartsReportID, 'SelectionTheme', Part);
        Selection.SetRange("Report ID", BodyReportID);
        Selection.FindFirst();
        Selection."Theme Part Name" := CopyStr(Composite, 1, MaxStrLen(Selection."Theme Part Name"));
        Selection.Modify(true);

        Assert.AreEqual(1, LookupHelper.CountPartAssignments(Part), 'Selection references must be counted.');
        ReportLayoutParts.Resolve(BodyReportID, '', HeaderPart, ThemePart, PlatformHeaderSource, PlatformThemeSource);
        Assert.AreEqual(Composite, ThemePart, 'The selected theme must be effective.');
        Assert.AreEqual(PlatformThemeSource::Selection, PlatformThemeSource, 'The platform must report selection as the source.');
        LookupHelper.GetReportLevelPartDisplays(BodyReportID, HeaderDisplay, HeaderSource, ThemeDisplay, ThemeSource);
        Assert.AreEqual('SelectionTheme', ThemeDisplay, 'Display must use the effective selection.');
        Assert.AreEqual(LookupHelper.PartSourceDisplay(PlatformThemeSource), ThemeSource, 'Display source must align with the platform.');
        Assert.AreEqual(1, LookupHelper.ClearPartAssignments(Part), 'Selection references must be cleared.');
        Selection.FindFirst();
        Assert.AreEqual('', Selection."Theme Part Name", 'Deleting a part must not leave a selected reference.');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure LabelReportDefaultsProtectTenantBodyLayouts()
    begin
        Initialize();
        InsertCfg(0, '', '', CreatePart('LabelGlobalHF', Enum::"Report Layout Subtype"::HeaderFooter), CreatePart('LabelGlobalTheme', Enum::"Report Layout Subtype"::Theme));
        AssertLabelBodyOptsOut(Report::"Item GTIN Label");
        AssertLabelBodyOptsOut(Report::"Reference No Label");
        AssertLabelBodyOptsOut(Report::"SN Label");
        AssertLabelBodyOptsOut(Report::"Lot No Label");
        AssertLabelBodyOptsOut(Report::"Output Item Label");
    end;

    [Test]
    [Scope('OnPrem')]
    procedure SharedPartCleanupClearsOwnedFixtureAssignments()
    var
        Part: Record "Report Layout List";
        Composite: Text;
    begin
        Initialize();
        Composite := CreatePart('CleanupAssignedHF', Enum::"Report Layout Subtype"::HeaderFooter);
        FindLayout(PartsReportID, 'CleanupAssignedHF', Part);
        InsertCfg(0, '', '', Composite, '');
        InsertCfg(0, '', ThisCompany(), Composite, '');
        Assert.AreEqual(2, LookupHelper.CountPartAssignments(Part), 'Both fixture assignments must exist before cleanup.');
        ClearSharedTestParts();
        Assert.AreEqual(0, LookupHelper.CountPartAssignments(Part), 'Cleanup must not leave assignments to deleted fixtures.');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure NotificationEmailBodyUsesSharedDefaultTheme()
    var
        BodyLayout: Record "Report Layout List";
        ThemeLayout: Record "Report Layout List";
        ReportLayoutParts: Codeunit "Report Layout Parts";
        HeaderPart, ThemePart: Text;
        HeaderSource, ThemeSource: Enum "Composite Part Source";
        BaseAppId: Guid;
    begin
        Initialize();
        Evaluate(BaseAppId, '437dbf0e-84ff-417a-965d-ed2bb9650972');
        BodyLayout.SetRange("Report ID", Report::"Notification Email");
        BodyLayout.SetRange(Name, 'WordBody');
        BodyLayout.SetRange("Application ID", BaseAppId);
        BodyLayout.FindFirst();
        Assert.AreEqual(BodyLayout."Layout Subtype"::Body, BodyLayout."Layout Subtype", 'Notification email must ship a genuine Body layout.');
        ThemeLayout.SetRange("Report ID", PartsReportID);
        ThemeLayout.SetRange(Name, 'DefaultTheme');
        ThemeLayout.SetRange("Application ID", BaseAppId);
        ThemeLayout.FindFirst();
        InsertCfg(0, '', '', CreatePart('EmailInheritedHF', Enum::"Report Layout Subtype"::HeaderFooter), '');
        InsertCfg(0, '', ThisCompany(), CreatePart('EmailCompanyHF', Enum::"Report Layout Subtype"::HeaderFooter), '');

        ReportLayoutParts.Resolve(Report::"Notification Email", LookupHelper.CompositeLayoutKey(BodyLayout), HeaderPart, ThemePart, HeaderSource, ThemeSource);
        Assert.AreEqual('::none', HeaderPart, 'Notification emails must not inherit tenant or company header/footer parts.');
        Assert.AreEqual(HeaderSource::ReportAL, HeaderSource, 'The email header/footer opt-out must come from the report declaration.');
        Assert.AreEqual(LookupHelper.CompositeLayoutKey(ThemeLayout), ThemePart, 'Notification email must use the shared default theme.');
        Assert.AreEqual(ThemeSource::ReportAL, ThemeSource, 'The notification theme must come from the report declaration.');
    end;

    local procedure AssertLabelBodyOptsOut(ReportID: Integer)
    var
        TenantReportLayout: Record "Tenant Report Layout";
        ReportLayoutsImpl: Codeunit "Report Layouts Impl.";
        ReportLayoutParts: Codeunit "Report Layout Parts";
        HeaderPart, ThemePart, BodyKey: Text;
        HeaderSource, ThemeSource: Enum "Composite Part Source";
        EmptyAppId: Guid;
    begin
        BodyKey := CreateLayoutOnReport(ReportID, 'OptOutBody', Enum::"Report Layout Subtype"::Body);
        ReportLayoutParts.Resolve(ReportID, BodyKey, HeaderPart, ThemePart, HeaderSource, ThemeSource);
        Assert.AreEqual('::none', HeaderPart, 'Label reports must opt out of inherited header/footer parts.');
        Assert.AreEqual('::none', ThemePart, 'Label reports must opt out of inherited themes.');
        Assert.AreEqual(HeaderSource::ReportAL, HeaderSource, 'Header opt-out must come from the report declaration.');
        Assert.AreEqual(ThemeSource::ReportAL, ThemeSource, 'Theme opt-out must come from the report declaration.');
        TenantReportLayout.Get(ReportID, 'OptOutBody', EmptyAppId);
        ReportLayoutsImpl.DeleteReportLayout(TenantReportLayout);
    end;

    [StrMenuHandler]
    procedure PartChoiceHandler(Options: Text[1024]; var Choice: Integer; Instruction: Text[1024])
    begin
        Choice := LibraryVariableStorage.DequeueInteger();
    end;

    local procedure Initialize()
    var
        TenantReportLayoutCfg: Record "Tenant Report Layout Cfg";
    begin
        if not CleanupSubscriberBound then begin
            BindSubscription(CleanupSubscriber);
            CleanupSubscriberBound := true;
        end;
        LibraryVariableStorage.Clear();
        TestReportID := 50000;
        BodyReportID := Report::TestReportLayoutsReport;
        PartsReportID := 2000000001;

        // These tests run in a non-isolated (Legacy) bucket against a shared company, so rows are not rolled back
        // between test methods. Clear every configuration row this suite can create before each test. Without this,
        // the report-level rows the assignment tests leave on the body-layout report resolve as 'Report default' for
        // the layout-scoped resolution tests on that same report - ApplyToAllLayoutsWidensTheRowAndKeepsItsParts
        // widens its row to cover every layout, and ApplyToAllLayoutsIsRefusedWhenTheWiderRowAlreadyExists keeps the
        // wider row it set up - and the report-0 wildcard rows leak out as global/company defaults that affect other
        // tests sharing the company.
        TenantReportLayoutCfg.SetRange("Report ID", TestReportID);
        TenantReportLayoutCfg.DeleteAll(true);
        TenantReportLayoutCfg.SetRange("Report ID", BodyReportID);
        TenantReportLayoutCfg.DeleteAll(true);
        ClearDefaultLayoutSelections();
        ClearTestReportLayouts();
        ClearWildcardCfg('');                                                                     // global default: report 0, all companies
        ClearWildcardCfg(CopyStr(CompanyName(), 1, MaxStrLen(TenantReportLayoutCfg."Company Name"))); // company default: report 0, this company
        ClearSharedTestParts();
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Test Proxy", 'OnAfterTestFunctionRun', '', false, false)]
    local procedure CleanupSharedPartsAfterTest(CodeunitID: Integer)
    begin
        if CodeunitID = Codeunit::"Composite Layout Tests" then
            ClearSharedTestParts();
    end;

    local procedure ClearSharedTestParts()
    var
        TenantLayout: Record "Tenant Report Layout";
        Part: Record "Report Layout List";
        ReportLayoutsImpl: Codeunit "Report Layouts Impl.";
    begin
        TenantLayout.SetRange("Report ID", 2000000001);
        TenantLayout.SetRange(Description, TestLayoutDescriptionTok);
        while TenantLayout.FindFirst() do begin
            Part.Init();
            Part."Report ID" := TenantLayout."Report ID";
            Part.Name := TenantLayout.Name;
            Part."Layout Subtype" := TenantLayout."Layout Subtype";
            LookupHelper.ClearPartAssignments(Part);
            ReportLayoutsImpl.DeleteReportLayout(TenantLayout);
        end;
    end;

    local procedure ClearTestReportLayouts()
    var
        TenantReportLayout: Record "Tenant Report Layout";
        TempLayoutsToDelete: Record "Tenant Report Layout" temporary;
        ReportLayoutsImpl: Codeunit "Report Layouts Impl.";
        EmptyGuid: Guid;
    begin
        TenantReportLayout.SetRange("Report ID", BodyReportID);
        if TenantReportLayout.FindSet() then
            repeat
                TempLayoutsToDelete.Init();
                TempLayoutsToDelete."Report ID" := TenantReportLayout."Report ID";
                TempLayoutsToDelete.Name := TenantReportLayout.Name;
                TempLayoutsToDelete.Insert();
            until TenantReportLayout.Next() = 0;

        if TempLayoutsToDelete.FindSet() then
            repeat
                if TenantReportLayout.Get(TempLayoutsToDelete."Report ID", TempLayoutsToDelete.Name, EmptyGuid) then
                    ReportLayoutsImpl.DeleteReportLayout(TenantReportLayout);
            until TempLayoutsToDelete.Next() = 0;
    end;

    local procedure TenantLayoutExists(ReportID: Integer; LayoutName: Text): Boolean
    var
        TenantReportLayout: Record "Tenant Report Layout";
    begin
        TenantReportLayout.SetRange("Report ID", ReportID);
        TenantReportLayout.SetRange(Name, CopyStr(LayoutName, 1, 250));
        exit(not TenantReportLayout.IsEmpty());
    end;

    local procedure ClearWildcardCfg(CompanyFilter: Text)
    var
        TenantReportLayoutCfg: Record "Tenant Report Layout Cfg";
    begin
        // Report 0 with an empty layout name is the wildcard key the company/global-default tests use; remove only
        // that exact key so the suite cleans up after itself without touching any unrelated configuration.
        if TenantReportLayoutCfg.Get(0, '', CopyStr(CompanyFilter, 1, MaxStrLen(TenantReportLayoutCfg."Company Name"))) then
            TenantReportLayoutCfg.Delete(true);
    end;

    local procedure EnableDocumentReportExperience()
    var
        FeatureKey: Record "Feature Key";
    begin
        // Page 9663 gates its OnOpenPage on the Document Report Experience preview; enable it so the page can be opened.
        // Capture the original state so RestoreDocumentReportExperience can put it back and not contaminate other tests.
        if FeatureKey.Get(DocumentReportExperienceTok) then begin
            DocReportExpWasEnabled := FeatureKey.Enabled = FeatureKey.Enabled::"All Users";
            FeatureKey.Enabled := FeatureKey.Enabled::"All Users";
            FeatureKey.Modify();
        end;
    end;

    local procedure RestoreDocumentReportExperience()
    var
        FeatureKey: Record "Feature Key";
    begin
        // Restore the feature key to its pre-test state (the suite runs in a non-isolated bucket).
        if not FeatureKey.Get(DocumentReportExperienceTok) then
            exit;
        if DocReportExpWasEnabled then
            FeatureKey.Enabled := FeatureKey.Enabled::"All Users"
        else
            FeatureKey.Enabled := FeatureKey.Enabled::None;
        FeatureKey.Modify();
    end;

    local procedure InvokeShowLayoutParts(ReportID: Integer)
    var
        ReportLayoutSelectionPage: TestPage "Report Layout Selection";
    begin
        ReportLayoutSelectionPage.OpenEdit();
        ReportLayoutSelectionPage.Filter.SetFilter("Report ID", Format(ReportID));
        Assert.IsTrue(ReportLayoutSelectionPage.First(), 'The report should be listed on the Report Layout Selection page.');
        ReportLayoutSelectionPage.ShowLayoutParts.Invoke();
        ReportLayoutSelectionPage.Close();
    end;

    local procedure SetLayoutStatusTo(ReportID: Integer; LayoutName: Text; NewStatus: Enum "Report Layout Status")
    var
        ReportLayoutList: Record "Report Layout List";
        ReportLayoutsImpl: Codeunit "Report Layouts Impl.";
    begin
        FindLayout(ReportID, LayoutName, ReportLayoutList);
        ReportLayoutsImpl.SetSelectedCompany(CompanyName());
        ReportLayoutsImpl.SetLayoutStatus(ReportLayoutList, NewStatus);
    end;

    local procedure SetLayoutStatusBatchAs(ActingCompany: Text[30]; ReportID: Integer; LayoutName: Text; NewStatus: Enum "Report Layout Status"): Integer
    var
        ReportLayoutList: Record "Report Layout List";
        ReportLayoutsImpl: Codeunit "Report Layouts Impl.";
    begin
        // SetSelectedCompany is what decides the company the status change runs in, the same way the pages set it.
        ReportLayoutList.SetRange("Report ID", ReportID);
        ReportLayoutList.SetRange(Name, CopyStr(LayoutName, 1, 250));
        ReportLayoutsImpl.SetSelectedCompany(ActingCompany);
        exit(ReportLayoutsImpl.SetLayoutStatusBatch(ReportLayoutList, NewStatus));
    end;

    local procedure ThisCompany(): Text[30]
    begin
        exit(CopyStr(CompanyName(), 1, 30));
    end;

    local procedure SetDefaultLayout(ReportID: Integer; LayoutName: Text)
    var
        ReportLayoutList: Record "Report Layout List";
        ReportLayoutsImpl: Codeunit "Report Layouts Impl.";
    begin
        FindLayout(ReportID, LayoutName, ReportLayoutList);
        ReportLayoutsImpl.SetSelectedCompany(CompanyName());
        ReportLayoutsImpl.SetDefaultReportLayoutSelection(ReportLayoutList, false);
    end;

    local procedure SelectDefaultLayoutInCompany(ReportID: Integer; LayoutName: Text; CompanyToSelectIn: Text[30])
    var
        ReportLayoutList: Record "Report Layout List";
        TenantReportLayoutSelection: Record "Tenant Report Layout Selection";
        EmptyGuid: Guid;
    begin
        // Writes the same row the Report Layout Selection page writes when a default is picked, but for another
        // company. The guard reads this table, so no second company has to be created for it to be exercised.
        FindLayout(ReportID, LayoutName, ReportLayoutList);

        TenantReportLayoutSelection."Report ID" := ReportID;
        TenantReportLayoutSelection."Company Name" := CompanyToSelectIn;
        TenantReportLayoutSelection."User ID" := EmptyGuid;
        TenantReportLayoutSelection."Layout Name" := ReportLayoutList.Name;
        TenantReportLayoutSelection."App ID" := ReportLayoutList."Application ID";
        if not TenantReportLayoutSelection.Insert(true) then
            TenantReportLayoutSelection.Modify(true);
    end;

    local procedure SeedCompanyScopedStatusOverride(ReportID: Integer; LayoutName: Text; OverrideCompanyName: Text[30])
    var
        ReportLayoutList: Record "Report Layout List";
        TenantReportLayoutOverride: Record "Tenant Report Layout Override";
    begin
        // An "Override Layout Status" row is what makes the status of an extension-installed layout company-scoped;
        // the UI no longer writes one, so the test seeds it the way an older version or a vendor install codeunit would.
        FindLayout(ReportID, LayoutName, ReportLayoutList);

        if not TenantReportLayoutOverride.Get(ReportID, ReportLayoutList.Name, ReportLayoutList."Runtime Package ID", OverrideCompanyName) then begin
            TenantReportLayoutOverride.Init();
            TenantReportLayoutOverride."Report ID" := ReportID;
            TenantReportLayoutOverride.Name := ReportLayoutList.Name;
            TenantReportLayoutOverride."Runtime Package ID" := ReportLayoutList."Runtime Package ID";
            TenantReportLayoutOverride."Company Name" := OverrideCompanyName;
            TenantReportLayoutOverride.Insert(true);
        end;

        TenantReportLayoutOverride."Layout Status" := Enum::"Report Layout Status"::Approved;
        TenantReportLayoutOverride."Override Layout Status" := true;
        TenantReportLayoutOverride.Modify(true);
    end;

    local procedure ClearDefaultLayoutSelections()
    var
        ReportLayoutSelection: Record "Report Layout Selection";
        TenantReportLayoutSelection: Record "Tenant Report Layout Selection";
        TenantReportLayoutOverride: Record "Tenant Report Layout Override";
    begin
        // Default selections and status overrides are keyed by company, so clear every company's rows for the test
        // report - the suite runs in a non-isolated bucket and the cross-company tests write rows for other companies.
        TenantReportLayoutSelection.SetRange("Report ID", BodyReportID);
        TenantReportLayoutSelection.DeleteAll();

        TenantReportLayoutOverride.SetRange("Report ID", BodyReportID);
        TenantReportLayoutOverride.DeleteAll();

        ReportLayoutSelection.SetRange("Report ID", BodyReportID);
        ReportLayoutSelection.DeleteAll();
    end;

    local procedure CreatePart(PartName: Text; Subtype: Enum "Report Layout Subtype"): Text
    begin
        exit(CreateLayoutOnReport(PartsReportID, PartName, Subtype));
    end;

    local procedure CreateLayoutOnReport(ReportID: Integer; LayoutName: Text; Subtype: Enum "Report Layout Subtype"): Text
    var
        ReportLayoutList: Record "Report Layout List";
        TenantReportLayout: Record "Tenant Report Layout";
        ReportLayoutsImpl: Codeunit "Report Layouts Impl.";
        ExcelSheetConfiguration: Enum "Excel Sheet Configuration";
        ReturnReportID: Integer;
        ReturnLayoutName: Text;
        EmptyAppId: Guid;
    begin
        // Remove only this specific layout if a previous run left it behind, then create it fresh. The name is unique
        // per test, so (Report ID, Name) identifies exactly this layout. CreateEmptyLayout generates a valid empty Word
        // document, so the result is a real layout that the Tenant Report Layout Cfg validation accepts when it is
        // referenced.
        TenantReportLayout.SetRange("Report ID", ReportID);
        TenantReportLayout.SetRange("Name", CopyStr(LayoutName, 1, 250));
        if TenantReportLayout.FindFirst() then
            ReportLayoutsImpl.DeleteReportLayout(TenantReportLayout);

        ReportLayoutsImpl.InsertNewLayout(ReportID, CopyStr(LayoutName, 1, 250), CopyStr(LayoutName, 1, 250), ReportLayoutList."Layout Format"::Word, true, true, ExcelSheetConfiguration::Default, Subtype, ReturnReportID, ReturnLayoutName);
        if ReportID = PartsReportID then begin
            TenantReportLayout.Get(ReturnReportID, ReturnLayoutName, EmptyAppId);
            TenantReportLayout.Description := TestLayoutDescriptionTok;
            TenantReportLayout.Modify(true);
        end;

        ReportLayoutList.SetRange("Report ID", ReportID);
        ReportLayoutList.SetRange("Name", CopyStr(LayoutName, 1, 250));
        ReportLayoutList.SetRange("Layout Subtype", Subtype);
        ReportLayoutList.SetRange("Application ID", EmptyAppId);
        ReportLayoutList.FindFirst();
        exit(LookupHelper.EncodeCompositeName(ReportLayoutList."Application ID", ReportLayoutList.Name));
    end;

    local procedure FindLayout(ReportID: Integer; LayoutName: Text; var FoundLayout: Record "Report Layout List")
    begin
        FoundLayout.Reset();
        FoundLayout.SetRange("Report ID", ReportID);
        FoundLayout.SetRange("Name", CopyStr(LayoutName, 1, 250));
        FoundLayout.FindFirst();
    end;

    local procedure FindAppOwnedWordLayout(var AppOwnedLayout: Record "Report Layout List"): Boolean
    var
        EmptyGuid: Guid;
    begin
        AppOwnedLayout.Reset();
        AppOwnedLayout.SetRange("Layout Format", AppOwnedLayout."Layout Format"::Word);
        AppOwnedLayout.SetRange("User Defined", false);
        AppOwnedLayout.SetFilter("Application ID", '<>%1', EmptyGuid);
        exit(AppOwnedLayout.FindFirst());
    end;

    local procedure InsertCfg(ReportID: Integer; LayoutName: Text; CompanyFilter: Text; HeaderComposite: Text; ThemeComposite: Text)
    var
        TenantReportLayoutCfg: Record "Tenant Report Layout Cfg";
    begin
        // Replace only this exact configuration key if it already exists, so the test owns the row without touching
        // any other tenant configuration.
        if TenantReportLayoutCfg.Get(ReportID, CopyStr(LayoutName, 1, MaxStrLen(TenantReportLayoutCfg."Layout Name")), CopyStr(CompanyFilter, 1, MaxStrLen(TenantReportLayoutCfg."Company Name"))) then
            TenantReportLayoutCfg.Delete();

        TenantReportLayoutCfg.Init();
        TenantReportLayoutCfg."Report ID" := ReportID;
        TenantReportLayoutCfg."Layout Name" := CopyStr(LayoutName, 1, MaxStrLen(TenantReportLayoutCfg."Layout Name"));
        TenantReportLayoutCfg."Company Name" := CopyStr(CompanyFilter, 1, MaxStrLen(TenantReportLayoutCfg."Company Name"));
        TenantReportLayoutCfg."Header Part Name" := CopyStr(HeaderComposite, 1, MaxStrLen(TenantReportLayoutCfg."Header Part Name"));
        TenantReportLayoutCfg."Theme Part Name" := CopyStr(ThemeComposite, 1, MaxStrLen(TenantReportLayoutCfg."Theme Part Name"));
        TenantReportLayoutCfg.Insert(true);
    end;
}
