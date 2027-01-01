// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Finance.GeneralLedger.Reports;

#if not CLEAN30
using Microsoft.Finance.Core;
#endif
using Microsoft.Finance.GeneralLedger.Account;
using Microsoft.Finance.GeneralLedger.Journal;
using Microsoft.Finance.GeneralLedger.Ledger;
using Microsoft.Finance.GeneralLedger.Posting;
using Microsoft.Finance.RoleCenters;
#if not CLEAN30
using Microsoft.Finance.VAT.Reporting;
#endif
using Microsoft.Foundation.Company;
using Microsoft.RoleCenters;
using Microsoft.Utilities;
#if not CLEAN30
using System.Environment.Configuration;
#endif
using System.TestLibraries.Utilities;
#if not CLEAN30
using System.Upgrade;
#endif
using System.Utilities;

codeunit 148174 "FI G/L Register Reports"
{
    Subtype = Test;
    TestPermissions = Disabled;
    EventSubscriberInstance = Manual;

    trigger OnRun()
    begin
        // [FEATURE] [FI] [G/L Register] [Reports] [UI]
    end;

    var
        LibraryERM: Codeunit "Library - ERM";
        LibraryApplicationArea: Codeunit "Library - Application Area";
        LibraryLowerPermissions: Codeunit "Library - Lower Permissions";
        LibraryReportDataset: Codeunit "Library - Report Dataset";
        LibraryVariableStorage: Codeunit "Library - Variable Storage";
        Assert: Codeunit Assert;
        BlankAccountFixtureAccountNo: Code[20];
        BlankAccountFixtureEntryNo: Integer;

    [Test]
    procedure PostedEntriesAndCompanyHeaders()
    var
        GLEntry: Record "G/L Entry";
        GLAccount: Record "G/L Account";
        BalGLAccount: Record "G/L Account";
        GenJournalBatch: Record "Gen. Journal Batch";
        GenJournalLine: Record "Gen. Journal Line";
#if not CLEAN30
        FeatureHandler: Codeunit "FI GLRegister Feature Handler";
#endif
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 653660] Posted entries retain the legacy dataset and Finnish company headers.
        Initialize();

        // [GIVEN] A journal line is posted between two G/L accounts.
#if not CLEAN30
        BindFeature(FeatureHandler, true);
#endif
        LibraryERM.CreateGLAccount(GLAccount);
        LibraryERM.CreateGLAccount(BalGLAccount);
        LibraryERM.SelectGenJnlBatch(GenJournalBatch);
        LibraryERM.ClearGenJournalLines(GenJournalBatch);
        LibraryERM.CreateGeneralJnlLine(
            GenJournalLine, GenJournalBatch."Journal Template Name", GenJournalBatch.Name,
            GenJournalLine."Document Type"::" ", GenJournalLine."Account Type"::"G/L Account", GLAccount."No.", 123.45);
        GenJournalLine.Validate("Bal. Account Type", GenJournalLine."Bal. Account Type"::"G/L Account");
        GenJournalLine.Validate("Bal. Account No.", BalGLAccount."No.");
        GenJournalLine.Modify(true);
        LibraryERM.PostGeneralJnlLine(GenJournalLine);

        // [WHEN] The report scope selects the posted date, series, and document.
        GLEntry.SetRange("G/L Account No.", GLAccount."No.");
        GLEntry.FindFirst();
        GLEntry.SetRange("G/L Account No.");
        GLEntry.SetRange("Posting Date", GLEntry."Posting Date");
        GLEntry.SetRange("No. Series", GLEntry."No. Series");
        GLEntry.SetRange("Document No.", GLEntry."Document No.");

        // [THEN] Both reports preserve the two entries and Finnish company headers.
        VerifyBothReports(GLEntry, 2);
#if not CLEAN30
        UnbindSubscription(FeatureHandler);
#endif
    end;

    [Test]
    procedure ReportRunsWithFinanceReadPermissions()
    var
        GLEntry: Record "G/L Entry";
#if not CLEAN30
        FeatureHandler: Codeunit "FI GLRegister Feature Handler";
#endif
        TempBlob: Codeunit "Temp Blob";
        GLEntryRecordRef: RecordRef;
        ReportOutStream: OutStream;
        ReportInStream: InStream;
        BlankEntryNo: Integer;
        DocumentNo: Code[20];
        PermissionsChanged: Boolean;
        CanReadLedger: Boolean;
        CanWriteLedger: Boolean;
        ReportSucceeded: Boolean;
        ReportErrorText: Text;
        ReportParameters: Text;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 653660] A non-SUPER finance user can run the report without direct ledger write permissions.
        Initialize();

        // [GIVEN] Entries and company headers exist before permissions are lowered.
#if not CLEAN30
        BindFeature(FeatureHandler, true);
#endif
        CreateFixture(GLEntry, DocumentNo, BlankEntryNo);
        VerifyFixtureSelection(GLEntry, 6);
        GLEntryRecordRef.GetTable(GLEntry);
        TempBlob.CreateOutStream(ReportOutStream);
        ReportParameters := GetReportParameters(Report::"FI G/L Register", GLEntry);

        // [GIVEN] Only BASIC, read access and the existing financial reporting role are assigned.
        LibraryLowerPermissions.StartLoggingNAVPermissions();
        LibraryLowerPermissions.SetExactPermissionSet('D365 BASIC');
        LibraryLowerPermissions.AddPermissionSet('D365 READ');
        LibraryLowerPermissions.AddFinancialReporting();
        PermissionsChanged := LibraryLowerPermissions.HasChangedPermissions();
        CanReadLedger := GLEntry.ReadPermission();
        CanWriteLedger := GLEntry.WritePermission();

        // [WHEN] The report executes with the lowered permissions.
        ClearLastError();
        ReportSucceeded := TrySaveReportDataset(ReportParameters, ReportOutStream, GLEntryRecordRef);
        ReportErrorText := GetLastErrorText();
        LibraryLowerPermissions.StopLoggingNAVPermissions();
        GLEntryRecordRef.Close();
#if not CLEAN30
        UnbindSubscription(FeatureHandler);
#endif

        // [THEN] Real report rows were generated without SUPER or direct ledger write access.
        Assert.IsTrue(PermissionsChanged, 'Permission mocking must be active for the report execution.');
        Assert.IsTrue(CanReadLedger, 'The finance user must have ledger read access.');
        Assert.IsFalse(CanWriteLedger, 'The finance user must not have direct ledger write access.');
        Assert.IsTrue(ReportSucceeded, 'The finance user must be able to run the report: ' + ReportErrorText);
        TempBlob.CreateInStream(ReportInStream, TextEncoding::UTF8);
        LibraryReportDataset.LoadFromInStream(ReportInStream);
        Assert.AreEqual(6, LibraryReportDataset.RowCount(), 'The finance user must receive all six nonblank-account rows.');
        LibraryReportDataset.AssertElementWithValueExists('CompanyInfoBusinessIdentityCode', '1234567-8');
    end;

    [Test]
    procedure ReportRendersPdf()
    var
        GLEntry: Record "G/L Entry";
#if not CLEAN30
        FeatureHandler: Codeunit "FI GLRegister Feature Handler";
#endif
        BlankEntryNo: Integer;
        DocumentNo: Code[20];
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 653660] The copied RDLC renders a nonempty PDF for controlled entries.
        Initialize();

        // [GIVEN] Entries and Finnish company headers are available to the enabled report.
#if not CLEAN30
        BindFeature(FeatureHandler, true);
#endif
        CreateFixture(GLEntry, DocumentNo, BlankEntryNo);

        // [WHEN] The RDLC renderer exports the report to an in-memory PDF.
        // [THEN] The output has a PDF signature and a real document payload.
        VerifyReportPdf(Report::"FI G/L Register", GLEntry);
#if not CLEAN30
#pragma warning disable AL0432
        VerifyReportPdf(Report::"G/L Register FI", GLEntry);
#pragma warning restore AL0432
        UnbindSubscription(FeatureHandler);
#endif
    end;

    [Test]
    procedure FiltersOrderingAndBlankAccounts()
    var
        GLEntry: Record "G/L Entry";
#if not CLEAN30
        FeatureHandler: Codeunit "FI GLRegister Feature Handler";
#endif
        BlankEntryNo: Integer;
        DocumentNo: Code[20];
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 653660] All three request filters and the sort order are preserved; blank accounts are excluded.
        Initialize();

        // [GIVEN] Posted entries span multiple dates, series, and documents, including one blank account.
#if not CLEAN30
        BindFeature(FeatureHandler, true);
#endif
        CreateFixture(GLEntry, DocumentNo, BlankEntryNo);

        // [WHEN] The date, series, and document filters progressively narrow the same selection.
        VerifyBothReports(GLEntry, 6);

        GLEntry.SetRange("Posting Date", WorkDate());
        VerifyBothReports(GLEntry, 5);
        GLEntry.SetRange("No. Series", GLEntry."No. Series");
        VerifyBothReports(GLEntry, 4);
        GLEntry.SetRange("Document No.", DocumentNo);

        // [THEN] Both reports retain the expected rows and ordering at each stage.
        VerifyBothReports(GLEntry, 2);
#if not CLEAN30
        UnbindSubscription(FeatureHandler);
#endif
    end;

    [Test]
    procedure EmptyAndBlankOnlyResults()
    var
        GLEntry: Record "G/L Entry";
#if not CLEAN30
        FeatureHandler: Codeunit "FI GLRegister Feature Handler";
#endif
        BlankEntryNo: Integer;
        DocumentNo: Code[20];
        EntryNoFilter: Text;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 653660] Empty filters and a blank-account-only selection behave like the legacy report.
        Initialize();

        // [GIVEN] The fixture includes a posted blank-account entry and no blank document numbers.
#if not CLEAN30
        BindFeature(FeatureHandler, true);
#endif
        CreateFixture(GLEntry, DocumentNo, BlankEntryNo);
        EntryNoFilter := GLEntry.GetFilter("Entry No.");

        // [WHEN] The report scope selects only the blank account or an absent document.
        GLEntry.SetRange("Entry No.", BlankEntryNo);
        VerifyEmptyReports(GLEntry);
        GLEntry.SetFilter("Entry No.", EntryNoFilter);
        GLEntry.SetRange("Document No.", '');

        // [THEN] Neither scope prints unrelated entries, and both reports handle empty output identically.
        VerifyEmptyReports(GLEntry);
#if not CLEAN30
        UnbindSubscription(FeatureHandler);
#endif
    end;

#if not CLEAN30
    [Test]
    procedure FeatureUpdateIsIdempotentAndPreservesData()
    var
        GLEntry: Record "G/L Entry";
        CompanyInformation: Record "Company Information";
        OriginalCompanyInformation: Record "Company Information";
        FeatureDataUpdateStatus: Record "Feature Data Update Status";
        FeatureManagementFacade: Codeunit "Feature Management Facade";
        FICoreFeatureManagement: Codeunit "FI Core Feature Management";
        FICoreUpgradeTags: Codeunit "FI Core Upgrade Tags";
        UpgradeTag: Codeunit "Upgrade Tag";
        FeatureDataUpdate: Interface "Feature Data Update";
        EntryCount: Integer;
        DebitAmount: Decimal;
        CreditAmount: Decimal;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 653660] The registered report-only feature update is repeatable and changes no business data.
        Initialize();

        // [GIVEN] Ledger totals, company fields, and the feature update implementation are captured.
        CompanyInformation.Get();
        OriginalCompanyInformation := CompanyInformation;
        EntryCount := GLEntry.Count();
        GLEntry.CalcSums("Debit Amount", "Credit Amount");
        DebitAmount := GLEntry."Debit Amount";
        CreditAmount := GLEntry."Credit Amount";
        FeatureDataUpdateStatus."Feature Key" := FICoreFeatureManagement.GetGLRegisterFeatureKey();
        Assert.IsTrue(FeatureManagementFacade.GetImplementation(FeatureDataUpdateStatus), 'Feature Management must resolve the G/L register update implementation.');
#pragma warning disable AL0432
        FeatureDataUpdate := Enum::"Feature To Update"::FIGLRegister;
#pragma warning restore AL0432
        Assert.AreEqual(
            not UpgradeTag.HasUpgradeTag(FICoreUpgradeTags.GetGLRegisterUpgradeTag()),
            FeatureDataUpdate.IsDataUpdateRequired(), 'Only a missing upgrade tag requires the report feature update.');

        // [WHEN] The same report-only update is reviewed and applied twice.
        FeatureDataUpdate.ReviewData();
        FeatureDataUpdate.UpdateData(FeatureDataUpdateStatus);
        FeatureDataUpdate.AfterUpdate(FeatureDataUpdateStatus);
        FeatureDataUpdate.UpdateData(FeatureDataUpdateStatus);
        FeatureDataUpdate.AfterUpdate(FeatureDataUpdateStatus);

        // [THEN] The upgrade tag is idempotent and all captured business data remains unchanged.
        Assert.IsTrue(UpgradeTag.HasUpgradeTag(FICoreUpgradeTags.GetGLRegisterUpgradeTag()), 'The feature update must record its upgrade tag.');
        Assert.IsFalse(FeatureDataUpdate.IsDataUpdateRequired(), 'A completed feature update must not be required again.');
        Assert.AreEqual(EntryCount, GLEntry.Count(), 'The report feature update must not add or delete ledger entries.');
        GLEntry.CalcSums("Debit Amount", "Credit Amount");
        Assert.AreEqual(DebitAmount, GLEntry."Debit Amount", 'The report feature update must preserve ledger debits.');
        Assert.AreEqual(CreditAmount, GLEntry."Credit Amount", 'The report feature update must preserve ledger credits.');
        CompanyInformation.Get();
        Assert.AreEqual(OriginalCompanyInformation.GetRegistrationNumber(), CompanyInformation.GetRegistrationNumber(), 'The report feature update must preserve the business identity code.');
        Assert.AreEqual(GetRegisteredHomeCity(OriginalCompanyInformation), GetRegisteredHomeCity(CompanyInformation), 'The report feature update must preserve the registered home city.');
    end;

    [Test]
    procedure FeatureOverridesRemainIndependent()
    var
        FeatureHandler: Codeunit "FI GLRegister Feature Handler";
        FICoreFeatureManagement: Codeunit "FI Core Feature Management";
        VIESFeature: Codeunit "FICore VIES Decl. Feature";
        VIESFeatureHandler: Codeunit "FI VIES Feature Handler";
        VIESPlatformEnabled: Boolean;
        OriginalVIESEnabled: Boolean;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 653660] Shared feature management isolates G/L overrides and preserves the existing VIES event.
        Initialize();

        // [GIVEN] The original VIES platform and override states are captured.
        VIESPlatformEnabled := FICoreFeatureManagement.IsVIESDeclarationEnabled();
        OriginalVIESEnabled := VIESFeature.IsEnabled();
        // [WHEN] The G/L override is changed independently of the VIES override.
        BindFeature(FeatureHandler, not VIESPlatformEnabled);

        // [THEN] Changing either feature leaves the other feature unchanged.
        Assert.AreEqual(not VIESPlatformEnabled, FICoreFeatureManagement.IsGLRegisterEnabled(), 'The G/L override must apply to the G/L feature.');
        Assert.AreEqual(VIESPlatformEnabled, FICoreFeatureManagement.IsVIESDeclarationEnabled(), 'The G/L override must not change the VIES feature.');

        VIESFeatureHandler.SetEnabled(true);
        Assert.IsTrue(VIESFeature.IsEnabled(), 'The existing VIES event must still enable its feature.');
        Assert.AreEqual(not VIESPlatformEnabled, FICoreFeatureManagement.IsGLRegisterEnabled(), 'Enabling VIES must not change the G/L override.');

        VIESFeatureHandler.SetEnabled(false);
        Assert.IsFalse(VIESFeature.IsEnabled(), 'The existing VIES event must still disable its feature.');
        Assert.AreEqual(not VIESPlatformEnabled, FICoreFeatureManagement.IsGLRegisterEnabled(), 'Disabling VIES must not change the G/L override.');

        UnbindSubscription(FeatureHandler);
        VIESFeatureHandler.SetEnabled(OriginalVIESEnabled);
    end;

    [Test]
    procedure DisabledDirectReportIsRejected()
    var
        GLEntry: Record "G/L Entry";
        FeatureHandler: Codeunit "FI GLRegister Feature Handler";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Direct invocation is rejected with navigation to Feature Management when the feature is disabled.
        Initialize();

        // [GIVEN] The Finnish G/L register feature is disabled.
        BindFeature(FeatureHandler, false);

        // [WHEN] The replacement report is invoked directly.
        asserterror LibraryReportDataset.RunReportAndLoad(Report::"FI G/L Register", GLEntry, '');

        // [THEN] The error retains the feature guard and directs the user to Feature Management.
        VerifyFeatureDisabledError();
        UnbindSubscription(FeatureHandler);
    end;
#endif

    [Test]
    [HandlerFunctions('NewReportRequestPageHandler')]
    procedure EnabledRoleCenterActionsRouteNewReport()
    var
#if not CLEAN30
        FeatureHandler: Codeunit "FI GLRegister Feature Handler";
#endif
        AccountingManagerRoleCenter: TestPage "Accounting Manager Role Center";
        BookkeeperRoleCenter: TestPage "Bookkeeper Role Center";
        CEOAndPresidentRoleCenter: TestPage "CEO and President Role Center";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 653660] Enabled Role Center actions and the Finance Manager launcher route to the replacement report.
        Initialize();

        // [GIVEN] The basic application area and the replacement report are enabled.
        LibraryApplicationArea.EnableBasicSetup();
#if not CLEAN30
        BindFeature(FeatureHandler, true);
#endif
        AccountingManagerRoleCenter.OpenView();
        BookkeeperRoleCenter.OpenView();
        CEOAndPresidentRoleCenter.OpenView();
        Commit();

        // [WHEN] Each accessible Role Center action and the Finance Manager launcher runs.
        RunRoleCenterActionsAndLauncher(AccountingManagerRoleCenter, BookkeeperRoleCenter, CEOAndPresidentRoleCenter);

        // [THEN] All four routes open the replacement report and retain the standard actions.
        VerifyReportRoutes(Report::"FI G/L Register", 4);
        VerifyRoleCenterActions(AccountingManagerRoleCenter, BookkeeperRoleCenter, CEOAndPresidentRoleCenter);
        AccountingManagerRoleCenter.Close();
        BookkeeperRoleCenter.Close();
        CEOAndPresidentRoleCenter.Close();
#if not CLEAN30
        UnbindSubscription(FeatureHandler);
#endif
        LibraryApplicationArea.DisableApplicationAreaSetup();
        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    [HandlerFunctions('NewReportRequestPageHandler')]
    procedure EnabledLauncherOpensNewRequestPage()
    var
#if not CLEAN30
        FeatureHandler: Codeunit "FI GLRegister Feature Handler";
#endif
        FIGLRegisterLauncher: Codeunit "FI G/L Register Launcher";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 653660] The enabled launcher opens the replacement report request page.
        Initialize();

        // [GIVEN] The replacement Finnish report is enabled.
#if not CLEAN30
        BindFeature(FeatureHandler, true);
#endif
        Commit();

        // [WHEN] The report launcher runs.
        FIGLRegisterLauncher.Run();

        // [THEN] Only the replacement report request page opens.
        VerifyReportRoutes(Report::"FI G/L Register", 1);
#if not CLEAN30
        UnbindSubscription(FeatureHandler);
#endif
        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    procedure EnabledAccountCardKeepsStandardReport()
    var
        GLAccount: Record "G/L Account";
#if not CLEAN30
        FeatureHandler: Codeunit "FI GLRegister Feature Handler";
#endif
        GLAccountCard: TestPage "G/L Account Card";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 653660] The enabled Finnish account-card action does not replace the standard report.
        Initialize();

        // [GIVEN] G/L account A exists and the replacement Finnish report is enabled.
#if not CLEAN30
        BindFeature(FeatureHandler, true);
#endif
        LibraryERM.CreateGLAccount(GLAccount);

        // [WHEN] The G/L Account Card opens for A.
        GLAccountCard.OpenEdit();
        GLAccountCard.GoToRecord(GLAccount);

        // [THEN] The replacement Finnish and standard actions remain visible, without a duplicate legacy action.
        VerifyAccountCardActions(GLAccountCard, true);
        GLAccountCard.Close();
#if not CLEAN30
        UnbindSubscription(FeatureHandler);
#endif
        LibraryVariableStorage.AssertEmpty();
    end;

#if not CLEAN30
    [Test]
    [HandlerFunctions('LegacyReportRequestPageHandler')]
    procedure DisabledRoleCenterActionsRouteLegacyReport()
    var
        FeatureHandler: Codeunit "FI GLRegister Feature Handler";
        AccountingManagerRoleCenter: TestPage "Accounting Manager Role Center";
        BookkeeperRoleCenter: TestPage "Bookkeeper Role Center";
        CEOAndPresidentRoleCenter: TestPage "CEO and President Role Center";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 653660] Disabled Role Center actions and the Finance Manager launcher retain the legacy report.
        Initialize();

        // [GIVEN] The basic application area is enabled and the Finnish feature is disabled.
        LibraryApplicationArea.EnableBasicSetup();
        BindFeature(FeatureHandler, false);
        AccountingManagerRoleCenter.OpenView();
        BookkeeperRoleCenter.OpenView();
        CEOAndPresidentRoleCenter.OpenView();
        Commit();

        // [WHEN] Each accessible Role Center action and the Finance Manager launcher runs.
        RunRoleCenterActionsAndLauncher(AccountingManagerRoleCenter, BookkeeperRoleCenter, CEOAndPresidentRoleCenter);

        // [THEN] All four routes open the legacy report without duplicate actions.
#pragma warning disable AL0432
        VerifyReportRoutes(Report::"G/L Register FI", 4);
#pragma warning restore AL0432
        VerifyRoleCenterActions(AccountingManagerRoleCenter, BookkeeperRoleCenter, CEOAndPresidentRoleCenter);
        AccountingManagerRoleCenter.Close();
        BookkeeperRoleCenter.Close();
        CEOAndPresidentRoleCenter.Close();
        UnbindSubscription(FeatureHandler);
        LibraryApplicationArea.DisableApplicationAreaSetup();
        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    procedure DisabledAccountCardKeepsLegacyReport()
    var
        GLAccount: Record "G/L Account";
        FeatureHandler: Codeunit "FI GLRegister Feature Handler";
        GLAccountCard: TestPage "G/L Account Card";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 653660] The disabled account card retains both legacy Finnish and standard reports.
        Initialize();

        // [GIVEN] G/L account A exists and the Finnish feature is disabled.
        BindFeature(FeatureHandler, false);
        LibraryERM.CreateGLAccount(GLAccount);

        // [WHEN] The G/L Account Card opens for A.
        GLAccountCard.OpenEdit();
        GLAccountCard.GoToRecord(GLAccount);

        // [THEN] The legacy Finnish and standard actions remain visible, while the replacement is hidden.
        VerifyAccountCardActions(GLAccountCard, false);
        GLAccountCard.Close();
        UnbindSubscription(FeatureHandler);
        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    [HandlerFunctions('LegacyReportRequestPageHandler')]
    procedure DisabledLauncherOpensLegacyRequestPage()
    var
        FeatureHandler: Codeunit "FI GLRegister Feature Handler";
        FIGLRegisterLauncher: Codeunit "FI G/L Register Launcher";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 653660] The disabled launcher retains the legacy report request page.
        Initialize();

        // [GIVEN] The Finnish feature is disabled.
        BindFeature(FeatureHandler, false);
        Commit();

        // [WHEN] The report launcher runs.
        FIGLRegisterLauncher.Run();

        // [THEN] Only the legacy report request page opens.
#pragma warning disable AL0432
        VerifyReportRoutes(Report::"G/L Register FI", 1);
#pragma warning restore AL0432
        UnbindSubscription(FeatureHandler);
        LibraryVariableStorage.AssertEmpty();
    end;
#endif

    local procedure Initialize()
    var
        CompanyInformation: Record "Company Information";
        InstructionMgt: Codeunit "Instruction Mgt.";
        LibraryNotificationMgt: Codeunit "Library - Notification Mgt.";
    begin
        LibraryVariableStorage.Clear();
        LibraryReportDataset.Reset();
        LibraryNotificationMgt.DisableMyNotification(InstructionMgt.GetPostingAfterWorkingDateNotificationId());
        CompanyInformation.Get();
        CompanyInformation.SetRegistrationInformation('1234567-8', 'Helsinki');
        CompanyInformation.Modify();
    end;

#if not CLEAN30
    local procedure GetRegisteredHomeCity(CompanyInformation: Record "Company Information"): Text
    var
        CompanyInformationRef: RecordRef;
        CityField: FieldRef;
    begin
        CompanyInformationRef.GetTable(CompanyInformation);
        CityField := CompanyInformationRef.Field(13402);
        exit(Format(CityField.Value));
    end;

    local procedure BindFeature(var FeatureHandler: Codeunit "FI GLRegister Feature Handler"; Enabled: Boolean)
    begin
        FeatureHandler.SetEnabled(Enabled);
        BindSubscription(FeatureHandler);
    end;

    local procedure VerifyFeatureDisabledError()
    var
        FICoreFeatureManagement: Codeunit "FI Core Feature Management";
        FeatureDisabledErrorInfo: ErrorInfo;
    begin
        Assert.ExpectedError('Enable the Finnish G/L register feature on the Feature Management page before running this report.');
        Assert.ExpectedErrorCode('Dialog');
        FeatureDisabledErrorInfo := FICoreFeatureManagement.GetGLRegisterDisabledErrorInfo();
        Assert.AreEqual(Page::"Feature Management", FeatureDisabledErrorInfo.PageNo, 'The error must navigate to Feature Management.');
        Assert.IsFalse(FeatureDisabledErrorInfo.Collectible, 'The feature-disabled error must stop the report even when the caller collects errors.');
    end;
#endif

    local procedure VerifyReportPdf(ReportId: Integer; var GLEntry: Record "G/L Entry")
    var
        TempBlob: Codeunit "Temp Blob";
        GLEntryRecordRef: RecordRef;
        PdfOutStream: OutStream;
        PdfInStream: InStream;
        PdfSignature: Text;
    begin
        GLEntryRecordRef.GetTable(GLEntry);
        TempBlob.CreateOutStream(PdfOutStream);
        Report.SaveAs(ReportId, GetReportParameters(ReportId, GLEntry), ReportFormat::Pdf, PdfOutStream, GLEntryRecordRef);
        Assert.IsTrue(TempBlob.Length() > 1024, 'Rendering must produce a PDF document, not an empty payload or just a signature.');
        TempBlob.CreateInStream(PdfInStream);
        PdfInStream.ReadText(PdfSignature, 5);
        Assert.AreEqual('%PDF-', PdfSignature, 'The renderer must produce an actual PDF.');
        GLEntryRecordRef.Close();
    end;

    [TryFunction]
    local procedure TrySaveReportDataset(ReportParameters: Text; var ReportOutStream: OutStream; var GLEntryRecordRef: RecordRef)
    begin
        Report.SaveAs(Report::"FI G/L Register", ReportParameters, ReportFormat::Xml, ReportOutStream, GLEntryRecordRef);
    end;

    local procedure GetReportParameters(ReportId: Integer; var GLEntry: Record "G/L Entry") ReportParameters: Text
    var
        ReportGLEntry: Record "G/L Entry";
        ParametersDocument: XmlDocument;
        ParametersElement: XmlElement;
        DataItemsElement: XmlElement;
        DataItemElement: XmlElement;
        ReportName: Text;
    begin
        ReportName := 'FI G/L Register';
#if not CLEAN30
#pragma warning disable AL0432
        if ReportId = Report::"G/L Register FI" then
            ReportName := 'G/L Register FI';
#pragma warning restore AL0432
#endif
        Assert.AreNotEqual('', GLEntry.GetFilters(), 'Report fixture filters must be set before export.');
        ReportGLEntry.Copy(GLEntry);
        ReportGLEntry.SetCurrentKey("Posting Date", "No. Series", "Document No.");
        ParametersDocument := XmlDocument.Create();
        ParametersElement := XmlElement.Create('ReportParameters');
        ParametersElement.SetAttribute('name', ReportName);
        ParametersElement.SetAttribute('id', Format(ReportId, 0, 9));
        ParametersElement.Add(XmlElement.Create('Options'));
        DataItemsElement := XmlElement.Create('DataItems');
        DataItemElement := XmlElement.Create('DataItem');
        DataItemElement.SetAttribute('name', 'G/L Entry');
        DataItemElement.Add(XmlText.Create(ReportGLEntry.GetView(false)));
        DataItemsElement.Add(DataItemElement);
        ParametersElement.Add(DataItemsElement);
        ParametersDocument.Add(ParametersElement);
        ParametersDocument.WriteTo(ReportParameters);
    end;

    procedure SetBlankAccountFixture(AccountNo: Code[20])
    begin
        BlankAccountFixtureAccountNo := AccountNo;
        BlankAccountFixtureEntryNo := 0;
    end;

    procedure GetBlankAccountFixtureEntryNo(): Integer
    begin
        exit(BlankAccountFixtureEntryNo);
    end;

    local procedure CreateFixture(var GLEntry: Record "G/L Entry"; var DocumentNo: Code[20]; var BlankEntryNo: Integer)
    var
        GLAccount: Record "G/L Account";
        BalGLAccount: Record "G/L Account";
        OffsetGLAccount: Record "G/L Account";
        GenJournalBatch: Record "Gen. Journal Batch";
        EntryNos: List of [Integer];
        FirstNoSeries: Code[20];
        SecondNoSeries: Code[20];
        EntryNo: Integer;
        EntryNoFilter: Text;
    begin
        LibraryERM.CreateGLAccount(GLAccount);
        LibraryERM.CreateGLAccount(BalGLAccount);
        LibraryERM.CreateGLAccount(OffsetGLAccount);
        LibraryERM.CreateGenJournalBatch(GenJournalBatch, LibraryERM.SelectGenJnlTemplate());
        FirstNoSeries := LibraryERM.CreateNoSeriesCode();
        SecondNoSeries := LibraryERM.CreateNoSeriesCode();

        PostFixtureEntries(GenJournalBatch, GLAccount."No.", OffsetGLAccount."No.", CalcDate('<1D>', WorkDate()), FirstNoSeries, 30, false, EntryNos);
        PostFixtureEntries(GenJournalBatch, GLAccount."No.", OffsetGLAccount."No.", WorkDate(), SecondNoSeries, 20, false, EntryNos);
        DocumentNo := PostFixtureEntries(GenJournalBatch, GLAccount."No.", BalGLAccount."No.", WorkDate(), FirstNoSeries, 50, true, EntryNos);
        PostFixtureEntries(GenJournalBatch, BalGLAccount."No.", GLAccount."No.", WorkDate(), FirstNoSeries, 40, true, EntryNos);
        BlankEntryNo := PostBlankAccountFixture(GenJournalBatch, GLAccount."No.", OffsetGLAccount."No.", FirstNoSeries);
        EntryNos.Add(BlankEntryNo);

        foreach EntryNo in EntryNos do begin
            if EntryNoFilter <> '' then
                EntryNoFilter += '|';
            EntryNoFilter += Format(EntryNo, 0, 9);
        end;
        GLEntry.SetFilter("Entry No.", EntryNoFilter);
        GLEntry.FindFirst();
    end;

    local procedure PostFixtureEntries(var GenJournalBatch: Record "Gen. Journal Batch"; AccountNo: Code[20]; BalAccountNo: Code[20]; PostingDate: Date; NoSeries: Code[20]; Amount: Decimal; IncludeBalancingEntry: Boolean; var EntryNos: List of [Integer]) DocumentNo: Code[20]
    var
        GLEntry: Record "G/L Entry";
        LastEntryNo: Integer;
    begin
        if GLEntry.FindLast() then
            LastEntryNo := GLEntry."Entry No.";
        PostFixtureJournalLine(GenJournalBatch, AccountNo, BalAccountNo, PostingDate, NoSeries, Amount);

        GLEntry.SetFilter("Entry No.", '>%1', LastEntryNo);
        GLEntry.SetRange("Posting Date", PostingDate);
        GLEntry.SetRange("No. Series", NoSeries);
        GLEntry.SetRange("G/L Account No.", AccountNo);
        GLEntry.FindFirst();
        EntryNos.Add(GLEntry."Entry No.");
        DocumentNo := GLEntry."Document No.";
        if IncludeBalancingEntry then begin
            GLEntry.SetRange("G/L Account No.", BalAccountNo);
            GLEntry.FindFirst();
            EntryNos.Add(GLEntry."Entry No.");
        end;
    end;

    local procedure PostFixtureJournalLine(var GenJournalBatch: Record "Gen. Journal Batch"; AccountNo: Code[20]; BalAccountNo: Code[20]; PostingDate: Date; NoSeries: Code[20]; Amount: Decimal)
    var
        GenJournalLine: Record "Gen. Journal Line";
    begin
        GenJournalBatch.Validate("Posting No. Series", NoSeries);
        GenJournalBatch.Modify(true);
        LibraryERM.CreateGeneralJnlLineWithBalAcc(
            GenJournalLine, GenJournalBatch."Journal Template Name", GenJournalBatch.Name,
            GenJournalLine."Document Type"::" ", GenJournalLine."Account Type"::"G/L Account", AccountNo,
            GenJournalLine."Bal. Account Type"::"G/L Account", BalAccountNo, Amount);
        GenJournalLine.Validate("Posting Date", PostingDate);
        GenJournalLine.Validate("VAT Reporting Date", PostingDate);
        GenJournalLine.Validate("Posting No. Series", NoSeries);
        GenJournalLine.Modify(true);
        LibraryERM.PostGeneralJnlLine(GenJournalLine);
    end;

    local procedure PostBlankAccountFixture(var GenJournalBatch: Record "Gen. Journal Batch"; AccountNo: Code[20]; BalAccountNo: Code[20]; NoSeries: Code[20]) EntryNo: Integer
    var
        GLEntry: Record "G/L Entry";
        FIGLRegisterReports: Codeunit "FI G/L Register Reports";
    begin
        // Only this malformed-data case clears the account through a bound posting subscriber.
        FIGLRegisterReports.SetBlankAccountFixture(AccountNo);
        BindSubscription(FIGLRegisterReports);
        PostFixtureJournalLine(GenJournalBatch, AccountNo, BalAccountNo, WorkDate(), NoSeries, 99);
        UnbindSubscription(FIGLRegisterReports);
        EntryNo := FIGLRegisterReports.GetBlankAccountFixtureEntryNo();
        Assert.AreNotEqual(0, EntryNo, 'The negative fixture must include an entry created by the posting subscriber.');
        GLEntry.Get(EntryNo);
        Assert.AreEqual('', GLEntry."G/L Account No.", 'The negative fixture must have a blank account.');
    end;

    local procedure VerifyBothReports(var GLEntry: Record "G/L Entry"; ExpectedRows: Integer)
    begin
        VerifyReport(Report::"FI G/L Register", GLEntry, ExpectedRows);
#if not CLEAN30
#pragma warning disable AL0432
        VerifyReport(Report::"G/L Register FI", GLEntry, ExpectedRows);
#pragma warning restore AL0432
#endif
    end;

    local procedure VerifyReport(ReportId: Integer; var GLEntry: Record "G/L Entry"; ExpectedRows: Integer)
    var
        ActualEntry: Record "G/L Entry";
        PreviousEntry: Record "G/L Entry";
        GLAccount: Record "G/L Account";
        EntryNoValue: Variant;
        DateValue: Variant;
        PostingDate: Date;
        EntryNo: Integer;
        RowIndex: Integer;
        SeenEntries: List of [Integer];
        UnreadableNativeDateErr: Label 'Exported native Date "%1" must be readable using the session date settings.', Comment = '%1 = Exported native date value';
    begin
        VerifyFixtureSelection(GLEntry, ExpectedRows);
        LoadReportDataset(ReportId, GLEntry);
        Assert.AreEqual(ExpectedRows, LibraryReportDataset.RowCount(), 'Unexpected number of report rows.');
        while LibraryReportDataset.GetNextRow() do begin
            RowIndex += 1;
            LibraryReportDataset.FindCurrentRowValue('EntryNo_GLEntry', EntryNoValue);
            Evaluate(EntryNo, Format(EntryNoValue), 9);
            Assert.IsFalse(SeenEntries.Contains(EntryNo), 'An entry must not be printed twice.');
            SeenEntries.Add(EntryNo);
            ActualEntry.CopyFilters(GLEntry);
            ActualEntry.SetRange("Entry No.", EntryNo);
            Assert.IsTrue(ActualEntry.FindFirst(), 'The report must respect every requested filter.');
            Assert.AreNotEqual('', ActualEntry."G/L Account No.", 'Blank accounts must not be printed.');
            GLAccount.Get(ActualEntry."G/L Account No.");
            LibraryReportDataset.FindCurrentRowValue('PostingDate_GLEntry', DateValue);
            Assert.IsTrue(
                Evaluate(PostingDate, Format(DateValue)),
                StrSubstNo(UnreadableNativeDateErr, DateValue));
            Assert.AreEqual(ActualEntry."Posting Date", PostingDate, 'Posting date must use the ledger date.');
            LibraryReportDataset.AssertCurrentRowValueEquals('NoSeries_GLEntry', ActualEntry."No. Series");
            LibraryReportDataset.AssertCurrentRowValueEquals('DocNo_GLEntry', ActualEntry."Document No.");
            LibraryReportDataset.AssertCurrentRowValueEquals('GLAccNo_GLEntry', ActualEntry."G/L Account No.");
            LibraryReportDataset.AssertCurrentRowValueEquals('GLAccountName', GLAccount.Name);
            LibraryReportDataset.AssertCurrentRowValueEquals('Description_GLEntry', ActualEntry.Description);
            LibraryReportDataset.AssertCurrentRowValueEquals('DebitAmt_GLEntry', ActualEntry."Debit Amount");
            LibraryReportDataset.AssertCurrentRowValueEquals('CreditAmt_GLEntry', ActualEntry."Credit Amount");
            LibraryReportDataset.AssertCurrentRowValueEquals('CompanyName', CompanyProperty.DisplayName());
            LibraryReportDataset.AssertCurrentRowValueEquals('CompanyInfoRegisteredHomeCity', 'Helsinki');
            LibraryReportDataset.AssertCurrentRowValueEquals('CompanyInfoBusinessIdentityCode', '1234567-8');
            LibraryReportDataset.AssertCurrentRowValueEquals('Counter', 0);
            if RowIndex > 1 then
                VerifyOrder(PreviousEntry, ActualEntry);
            PreviousEntry := ActualEntry;
        end;
    end;

    local procedure VerifyOrder(PreviousEntry: Record "G/L Entry"; ActualEntry: Record "G/L Entry")
    begin
        Assert.IsTrue(ActualEntry."Posting Date" >= PreviousEntry."Posting Date", 'Entries must be ordered by posting date.');
        if ActualEntry."Posting Date" <> PreviousEntry."Posting Date" then
            exit;
        Assert.IsTrue(ActualEntry."No. Series" >= PreviousEntry."No. Series", 'Entries on the same date must be ordered by number series.');
        if ActualEntry."No. Series" <> PreviousEntry."No. Series" then
            exit;
        Assert.IsTrue(ActualEntry."Document No." >= PreviousEntry."Document No.", 'Entries in the same series and date must be ordered by document.');
    end;

    local procedure VerifyEmptyReports(var GLEntry: Record "G/L Entry")
    var
        NewSucceeded: Boolean;
        NewErrorText: Text;
#if not CLEAN30
        LegacySucceeded: Boolean;
#endif
    begin
        VerifyFixtureSelection(GLEntry, 0);
        ClearLastError();
        NewSucceeded := TryLoadReport(Report::"FI G/L Register", GLEntry);
        NewErrorText := GetLastErrorText();
        if NewSucceeded then
            Assert.AreEqual(0, LibraryReportDataset.RowCount(), 'The replacement report must not include blank or unrelated accounts.')
        else
            Assert.IsTrue(StrPos(LowerCase(NewErrorText), 'empty') > 0, 'Only the standard empty report error is expected.');
#if not CLEAN30
        ClearLastError();
#pragma warning disable AL0432
        LegacySucceeded := TryLoadReport(Report::"G/L Register FI", GLEntry);
#pragma warning restore AL0432
        Assert.AreEqual(LegacySucceeded, NewSucceeded, 'Empty report generation must behave like the legacy report.');
        if LegacySucceeded then
            Assert.AreEqual(0, LibraryReportDataset.RowCount(), 'The legacy report must also have no rows.')
        else
            Assert.AreEqual(GetLastErrorText(), NewErrorText, 'Both reports must produce the same empty report error.');
#endif
    end;

    [TryFunction]
    local procedure TryLoadReport(ReportId: Integer; var GLEntry: Record "G/L Entry")
    begin
        LoadReportDataset(ReportId, GLEntry);
    end;

    local procedure LoadReportDataset(ReportId: Integer; var GLEntry: Record "G/L Entry")
    var
        TempBlob: Codeunit "Temp Blob";
        GLEntryRecordRef: RecordRef;
        ReportOutStream: OutStream;
        ReportInStream: InStream;
        ReportParameters: Text;
    begin
        GLEntryRecordRef.GetTable(GLEntry);
        TempBlob.CreateOutStream(ReportOutStream);
        ReportParameters := GetReportParameters(ReportId, GLEntry);
        Report.SaveAs(ReportId, ReportParameters, ReportFormat::Xml, ReportOutStream, GLEntryRecordRef);
        GLEntryRecordRef.Close();
        TempBlob.CreateInStream(ReportInStream, TextEncoding::UTF8);
        LibraryReportDataset.LoadFromInStream(ReportInStream);
    end;

    local procedure VerifyFixtureSelection(var GLEntry: Record "G/L Entry"; ExpectedRows: Integer)
    var
        SelectedGLEntry: Record "G/L Entry";
    begin
        Assert.AreNotEqual('', GLEntry.GetFilters(), 'Report fixture filters must be set before export.');
        SelectedGLEntry.Copy(GLEntry);
        SelectedGLEntry.SetFilter("G/L Account No.", '<>%1', '');
        Assert.AreEqual(ExpectedRows, SelectedGLEntry.Count(), 'The filtered fixture must contain the expected nonblank-account entries before export.');
    end;

    local procedure RunRoleCenterActionsAndLauncher(var AccountingManagerRoleCenter: TestPage "Accounting Manager Role Center"; var BookkeeperRoleCenter: TestPage "Bookkeeper Role Center"; var CEOAndPresidentRoleCenter: TestPage "CEO and President Role Center")
    var
        FIGLRegisterLauncher: Codeunit "FI G/L Register Launcher";
    begin
        AccountingManagerRoleCenter.FIGLRegister.Invoke();
        BookkeeperRoleCenter.FIGLRegister.Invoke();
        CEOAndPresidentRoleCenter.FIGLRegister.Invoke();
        // TestPage cannot expose Finance Manager Sections actions; coverage uses the verified codeunit binding.
        FIGLRegisterLauncher.Run();
    end;

    local procedure VerifyReportRoutes(ReportId: Integer; ExpectedCount: Integer)
    var
        RouteIndex: Integer;
    begin
        for RouteIndex := 1 to ExpectedCount do
            Assert.AreEqual(ReportId, LibraryVariableStorage.DequeueInteger(), 'Each route must open the report selected by the feature state.');
    end;

    local procedure VerifyRoleCenterActions(var AccountingManagerRoleCenter: TestPage "Accounting Manager Role Center"; var BookkeeperRoleCenter: TestPage "Bookkeeper Role Center"; var CEOAndPresidentRoleCenter: TestPage "CEO and President Role Center")
    begin
        Assert.IsTrue(AccountingManagerRoleCenter.FIGLRegister.Visible(), 'Accounting Manager must show the replacement Finnish action.');
        Assert.IsTrue(AccountingManagerRoleCenter."Balance Comp. - Prev. Y&ear".Visible(), 'Accounting Manager must retain its standard balance report.');
        Assert.IsTrue(BookkeeperRoleCenter.FIGLRegister.Visible(), 'Bookkeeper must show the replacement Finnish action.');
        Assert.IsTrue(BookkeeperRoleCenter."Balance C&omp. . Prev. Year".Visible(), 'Bookkeeper must retain its standard balance report.');
        Assert.IsTrue(CEOAndPresidentRoleCenter.FIGLRegister.Visible(), 'CEO and President must show the replacement Finnish action.');
        Assert.IsTrue(CEOAndPresidentRoleCenter."&Fiscal Year Balance".Visible(), 'CEO and President must retain its standard balance report.');
#if not CLEAN30
#pragma warning disable AL0432
        Assert.IsFalse(AccountingManagerRoleCenter."G/L &Register FI".Visible(), 'Accounting Manager must hide the legacy Finnish action.');
        Assert.IsFalse(BookkeeperRoleCenter."G/L Register FI".Visible(), 'Bookkeeper must hide the legacy Finnish action.');
        Assert.IsFalse(CEOAndPresidentRoleCenter."G/L &Register FI".Visible(), 'CEO and President must hide the legacy Finnish action.');
#pragma warning restore AL0432
#endif
    end;

    local procedure VerifyAccountCardActions(var GLAccountCard: TestPage "G/L Account Card"; FeatureEnabled: Boolean)
    begin
        Assert.AreEqual(FeatureEnabled, GLAccountCard.FIGLRegister.Visible(), 'The replacement Finnish action must follow the feature state.');
        Assert.IsTrue(GLAccountCard.Action1900210206.Visible(), 'The standard G/L Register action must remain visible.');
#if not CLEAN30
#pragma warning disable AL0432
        Assert.AreEqual(not FeatureEnabled, GLAccountCard."G/L Register FI".Visible(), 'The legacy Finnish action must have complementary visibility.');
#pragma warning restore AL0432
#endif
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Gen. Jnl.-Post Line", OnBeforeInsertGlobalGLEntry, '', false, false)]
    local procedure ClearFixtureAccountBeforeInsert(var GlobalGLEntry: Record "G/L Entry")
    begin
        if (BlankAccountFixtureAccountNo = '') or (GlobalGLEntry."G/L Account No." <> BlankAccountFixtureAccountNo) then
            exit;

        GlobalGLEntry."G/L Account No." := '';
        BlankAccountFixtureEntryNo := GlobalGLEntry."Entry No.";
    end;

    [RequestPageHandler]
    procedure NewReportRequestPageHandler(var FIGLRegister: TestRequestPage "FI G/L Register")
    begin
        LibraryVariableStorage.Enqueue(Report::"FI G/L Register");
        FIGLRegister.Cancel().Invoke();
    end;

#if not CLEAN30
#pragma warning disable AL0432
    [RequestPageHandler]
    procedure LegacyReportRequestPageHandler(var GLRegisterFI: TestRequestPage "G/L Register FI")
    begin
        LibraryVariableStorage.Enqueue(Report::"G/L Register FI");
        GLRegisterFI.Cancel().Invoke();
    end;
#pragma warning restore AL0432
#endif
}
