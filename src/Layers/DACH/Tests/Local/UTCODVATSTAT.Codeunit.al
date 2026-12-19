codeunit 142067 "UT COD VATSTAT"
{
    EventSubscriberInstance = Manual;
    Subtype = Test;
    TestPermissions = Disabled;

    trigger OnRun()
    begin
    end;

    var
        LibraryUTUtility: Codeunit "Library UT Utility";
        Assert: Codeunit Assert;
        SameValueMsg: Label 'Value must be same.';

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [Scope('OnPrem')]
    procedure ServiceDeclarationReportTypeUpgradePreservesConfiguration()
    var
        TempVATReportsConfiguration: Record "VAT Reports Configuration" temporary;
        TempRecordLink: Record "Record Link" temporary;
        UpgLocalFunctionality: Codeunit "Upg Local Functionality";
        OriginalSystemId: Guid;
    begin
        // [SCENARIO] The Service Declaration upgrade preserves configuration data and identity without changing common report types.
        // [GIVEN] A legacy Service Declaration configuration and an unrelated VAT Return configuration.
        TempVATReportsConfiguration.Validate("VAT Report Type", 3);
        TempVATReportsConfiguration."VAT Report Version" := 'LEGACY';
        TempVATReportsConfiguration."VAT Statement Name" := 'ORIGINAL';
        TempVATReportsConfiguration.Insert();
        OriginalSystemId := TempVATReportsConfiguration.SystemId;
        TempVATReportsConfiguration.Init();
        TempVATReportsConfiguration.Validate("VAT Report Type", 1);
        TempVATReportsConfiguration."VAT Report Version" := 'COMMON';
        TempVATReportsConfiguration.Insert();

        // [WHEN] The report type migration runs.
        UpgLocalFunctionality.MigrateTemporaryServiceDeclarationConfigurations(TempVATReportsConfiguration, TempRecordLink);

        // [THEN] The configuration retains its data and identity under the report type supported by the build.
#if not CLEANSCHEMA33
        TempVATReportsConfiguration.Get(3, 'LEGACY');
#else
        TempVATReportsConfiguration.Get(5010, 'LEGACY');
#endif
        TempVATReportsConfiguration.TestField("VAT Statement Name", 'ORIGINAL');
        Assert.AreEqual(OriginalSystemId, TempVATReportsConfiguration.SystemId, 'The configuration identity must be preserved.');
        TempVATReportsConfiguration.Reset();
        Assert.RecordCount(TempVATReportsConfiguration, 2);
        TempVATReportsConfiguration.Get(1, 'COMMON');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [Scope('OnPrem')]
    procedure ServiceDeclarationReportTypeUpgradeIsRepeatSafe()
    var
        TempVATReportsConfiguration: Record "VAT Reports Configuration" temporary;
        TempRecordLink: Record "Record Link" temporary;
        UpgLocalFunctionality: Codeunit "Upg Local Functionality";
        OriginalSystemId: Guid;
    begin
        // [SCENARIO] Repeating the Service Declaration upgrade preserves the migrated and unrelated configurations.
        // [GIVEN] A Service Declaration configuration and an unrelated VAT Return configuration after the first migration.
        TempVATReportsConfiguration.Validate("VAT Report Type", 3);
        TempVATReportsConfiguration."VAT Report Version" := 'LEGACY';
        TempVATReportsConfiguration.Insert();
        TempVATReportsConfiguration.Init();
        TempVATReportsConfiguration.Validate("VAT Report Type", 1);
        TempVATReportsConfiguration."VAT Report Version" := 'COMMON';
        TempVATReportsConfiguration.Insert();
        UpgLocalFunctionality.MigrateTemporaryServiceDeclarationConfigurations(TempVATReportsConfiguration, TempRecordLink);
#if not CLEANSCHEMA33
        TempVATReportsConfiguration.Get(3, 'LEGACY');
#else
        TempVATReportsConfiguration.Get(5010, 'LEGACY');
#endif
        OriginalSystemId := TempVATReportsConfiguration.SystemId;
        TempVATReportsConfiguration.Reset();

        // [WHEN] The migration runs again.
        UpgLocalFunctionality.MigrateTemporaryServiceDeclarationConfigurations(TempVATReportsConfiguration, TempRecordLink);

        // [THEN] No configurations are added, removed, or replaced.
        TempVATReportsConfiguration.Reset();
        Assert.RecordCount(TempVATReportsConfiguration, 2);
#if not CLEANSCHEMA33
        TempVATReportsConfiguration.Get(3, 'LEGACY');
#else
        TempVATReportsConfiguration.Get(5010, 'LEGACY');
#endif
        Assert.AreEqual(OriginalSystemId, TempVATReportsConfiguration.SystemId, 'A repeated upgrade must not replace the record.');
        TempVATReportsConfiguration.Get(1, 'COMMON');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [Scope('OnPrem')]
    procedure ServiceDeclarationTemporaryMigrationRejectsPersistentRecords()
    var
        VATReportsConfiguration: Record "VAT Reports Configuration";
        RecordLink: Record "Record Link";
        TempVATReportsConfiguration: Record "VAT Reports Configuration" temporary;
        TempRecordLink: Record "Record Link" temporary;
        UpgLocalFunctionality: Codeunit "Upg Local Functionality";
    begin
        // [SCENARIO] The temporary migration entry point cannot modify either persisted migration table.
        // [GIVEN] Persistent and temporary instances of configurations and Record Links.
        // [WHEN] Each persisted record is supplied among otherwise temporary records.
        // [THEN] Every call is rejected before migration starts.
        asserterror UpgLocalFunctionality.MigrateTemporaryServiceDeclarationConfigurations(VATReportsConfiguration, TempRecordLink);
        Assert.ExpectedError('An error has occurred. If the error persists, please contact your system administrator.');
        asserterror UpgLocalFunctionality.MigrateTemporaryServiceDeclarationConfigurations(TempVATReportsConfiguration, RecordLink);
        Assert.ExpectedError('An error has occurred. If the error persists, please contact your system administrator.');
    end;

#if CLEANSCHEMA33
    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [Scope('OnPrem')]
    procedure ServiceDeclarationUpgradeRejectsOrdinaryExecution()
    var
        VATReportsConfiguration: Record "VAT Reports Configuration";
        UpgLocalFunctionality: Codeunit "Upg Local Functionality";
        UpgradeTag: Codeunit "Upgrade Tag";
        UpgradeTagDefCountry: Codeunit "Upgrade Tag Def - Country";
        Version: Code[10];
        HadUpgradeTag: Boolean;
    begin
        // [SCENARIO] Ordinary callers cannot migrate persisted Service Declaration configurations or mark the upgrade complete.
        // [GIVEN] A persisted legacy configuration outside the Base Application upgrade.
        Version := LibraryUTUtility.GetNewCode10();
        VATReportsConfiguration.Validate("VAT Report Type", 3);
        VATReportsConfiguration."VAT Report Version" := Version;
        VATReportsConfiguration.Insert();
        HadUpgradeTag := UpgradeTag.HasUpgradeTag(UpgradeTagDefCountry.GetServiceDeclarationReportTypeTag());

        // [WHEN] An ordinary caller invokes the production migration.
        asserterror UpgLocalFunctionality.UpgradeServiceDeclarationReportType();

        // [THEN] The call is rejected, the legacy configuration is retained, and the upgrade tag is unchanged.
        Assert.ExpectedError('An error has occurred. If the error persists, please contact your system administrator.');
        VATReportsConfiguration.Get(3, Version);
        Assert.AreEqual(HadUpgradeTag, UpgradeTag.HasUpgradeTag(UpgradeTagDefCountry.GetServiceDeclarationReportTypeTag()), 'Rejected execution must not change the upgrade tag.');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [Scope('OnPrem')]
    procedure ServiceDeclarationUpgradeRejectsCallerSetUpgradeFlag()
    var
        VATReportsConfiguration: Record "VAT Reports Configuration";
        DataUpgradeMgt: Codeunit "Data Upgrade Mgt.";
        UpgLocalFunctionality: Codeunit "Upg Local Functionality";
        Version: Code[10];
    begin
        // [SCENARIO] A caller-set upgrade flag cannot authorize migrating persisted Service Declaration configurations.
        // [GIVEN] A persisted legacy configuration and an application upgrade flag set by the caller.
        Version := LibraryUTUtility.GetNewCode10();
        VATReportsConfiguration.Validate("VAT Report Type", 3);
        VATReportsConfiguration."VAT Report Version" := Version;
        VATReportsConfiguration.Insert();
        DataUpgradeMgt.SetUpgradeInProgress();

        // [WHEN] The caller invokes the production migration.
        asserterror UpgLocalFunctionality.UpgradeServiceDeclarationReportType();

        // [THEN] The call is rejected and the legacy configuration is retained.
        Assert.ExpectedError('An error has occurred. If the error persists, please contact your system administrator.');
        VATReportsConfiguration.Get(3, Version);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [Scope('OnPrem')]
    procedure ServiceDeclarationReportTypeUpgradePreservesRecordLink()
    var
        TempVATReportsConfiguration: Record "VAT Reports Configuration" temporary;
        TempRecordLink: Record "Record Link" temporary;
        UpgLocalFunctionality: Codeunit "Upg Local Functionality";
        OldRecordId: RecordId;
        OriginalSystemId: Guid;
        Version: Code[10];
    begin
        // [SCENARIO] Record Links follow a Service Declaration configuration when its report type is migrated.
        // [GIVEN] A temporary legacy configuration and a temporary Record Link.
        Version := LibraryUTUtility.GetNewCode10();
        TempVATReportsConfiguration.Validate("VAT Report Type", 3);
        TempVATReportsConfiguration."VAT Report Version" := Version;
        TempVATReportsConfiguration.Insert();
        OldRecordId := TempVATReportsConfiguration.RecordId();
        OriginalSystemId := TempVATReportsConfiguration.SystemId;
        TempRecordLink."Link ID" := 1;
        TempRecordLink."Record ID" := OldRecordId;
        TempRecordLink.Company := CompanyName();
        TempRecordLink.Insert();

        // [WHEN] The configuration is migrated to the canonical Service Declaration report type.
        UpgLocalFunctionality.MigrateTemporaryServiceDeclarationConfigurations(TempVATReportsConfiguration, TempRecordLink);

        // [THEN] The configuration keeps its identity and its link follows the new key without leaving an orphaned reference.
        TempVATReportsConfiguration.Get(5010, Version);
        Assert.AreEqual(OriginalSystemId, TempVATReportsConfiguration.SystemId, 'The configuration identity must be preserved.');
        TempRecordLink.Get(1);
        Assert.AreEqual(TempVATReportsConfiguration.RecordId(), TempRecordLink."Record ID", 'Links must follow the migrated configuration key.');
        Assert.IsFalse(TempVATReportsConfiguration.Get(3, Version), 'The legacy configuration key must no longer exist.');
        TempRecordLink.SetRange("Record ID", OldRecordId);
        TempRecordLink.SetFilter(Company, '%1|%2', CompanyName(), '');
        Assert.RecordIsEmpty(TempRecordLink);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [Scope('OnPrem')]
    procedure ServiceDeclarationReportTypeUpgradeRejectsCollision()
    var
        TempVATReportsConfiguration: Record "VAT Reports Configuration" temporary;
        TempRecordLink: Record "Record Link" temporary;
        UpgLocalFunctionality: Codeunit "Upg Local Functionality";
    begin
        // [SCENARIO] The Service Declaration upgrade rejects a destination configuration collision instead of overwriting data.
        // [GIVEN] Legacy and canonical Service Declaration configurations with the same version.
        TempVATReportsConfiguration.Validate("VAT Report Type", 3);
        TempVATReportsConfiguration."VAT Report Version" := 'LEGACY';
        TempVATReportsConfiguration.Insert();
        TempVATReportsConfiguration.Validate("VAT Report Type", 5010);
        Clear(TempVATReportsConfiguration.SystemId);
        TempVATReportsConfiguration.Insert();

        // [WHEN] The report type migration runs.
        asserterror UpgLocalFunctionality.MigrateTemporaryServiceDeclarationConfigurations(TempVATReportsConfiguration, TempRecordLink);

        // [THEN] The upgrade reports the conflicting canonical configuration.
        Assert.ExpectedError('report type 5010 already has that version');
    end;
#else
    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [Scope('OnPrem')]
    procedure ServiceDeclarationReportTypeUpgradeDoesNotMarkLegacyBuild()
    var
        UpgLocalFunctionality: Codeunit "Upg Local Functionality";
        UpgradeTag: Codeunit "Upgrade Tag";
        UpgradeTagDefCountry: Codeunit "Upgrade Tag Def - Country";
        HadUpgradeTag: Boolean;
    begin
        // [SCENARIO] A legacy Option-backed build must not mark the future Service Declaration migration as completed.
        // [GIVEN] The upgrade tag's state before running the legacy build's upgrade.
        HadUpgradeTag := UpgradeTag.HasUpgradeTag(UpgradeTagDefCountry.GetServiceDeclarationReportTypeTag());

        // [WHEN] The Service Declaration report type upgrade runs.
        UpgLocalFunctionality.UpgradeServiceDeclarationReportType();

        // [THEN] The upgrade tag remains unchanged.
        Assert.AreEqual(HadUpgradeTag, UpgradeTag.HasUpgradeTag(UpgradeTagDefCountry.GetServiceDeclarationReportTypeTag()), 'An Option-backed build must not complete the migration.');
    end;
#endif

    [Test]
    [HandlerFunctions('GLVATReconciliationRequestPageHandler')]
    [TransactionModel(TransactionModel::AutoRollback)]
    [Scope('OnPrem')]
    procedure PrintGLVATReconciliationDocumentPrint()
    var
        VATStatementName: Record "VAT Statement Name";
        ReportSelections: Record "Report Selections";
        DocumentPrint: Codeunit "Document-Print";
    begin
        // Purpose of the test is to validate Method PrintGLVATReconciliation for Codeunit 229 - Document-Print.
        // Setup.
        CreateReportSelections(ReportSelections.Usage::"Sales VAT Acc. Proof", REPORT::"G/L - VAT Reconciliation");

        // Exercise and Verify: Print G/L - VAT Reconciliation. Added Request Page Handler - GLVATReconciliationRequestPageHandler.
        DocumentPrint.PrintSalesVATAdvNotAccProof(VATStatementName);
    end;

    [Test]
    [HandlerFunctions('VATStatementScheduleRequestPageHandler')]
    [TransactionModel(TransactionModel::AutoRollback)]
    [Scope('OnPrem')]
    procedure PrintVATStatementScheduleDocumentPrint()
    var
        VATStatementName: Record "VAT Statement Name";
        ReportSelections: Record "Report Selections";
        DocumentPrint: Codeunit "Document-Print";
    begin
        // Purpose of the test is to validate Method PrintVATStatementSchedule for Codeunit 229 - Document-Print.
        // Setup.
        CreateReportSelections(ReportSelections.Usage::"VAT Statement Schedule", REPORT::"VAT Statement Schedule");

        // Exercise and Verify: Print VAT Statement Schedule. Added Request Page Handler - VATStatementScheduleRequestPageHandler.
        DocumentPrint.PrintVATStatementSchedule(VATStatementName);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [Scope('OnPrem')]
    procedure TaxOfficeFormatAddress()
    var
        CompanyInformation: Record "Company Information";
        FormatAddress: Codeunit "Format Address";
        AddrArray: array[8] of Text[100];
    begin
        // Purpose of the test is to validate Method TaxOffice for Codeunit 365 - Format Address.
        // Setup.
        CompanyInformation.Get();

        // Exercise.
        FormatAddress.TaxOffice(AddrArray, CompanyInformation);

        // Verify.
        Assert.AreEqual(AddrArray[1], CompanyInformation."Tax Office Name", SameValueMsg);
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerFalse')]
    [TransactionModel(TransactionModel::AutoRollback)]
    [Scope('OnPrem')]
    procedure UpdateVATStatementWithoutTemplateError()
    var
        VATStatementTemplate: Record "VAT Statement Template";
        UpdateVATAT: Codeunit "Update VAT-AT";
    begin
        // Purpose of the test is to validate Method UpdateVATStatementTemplate for Codeunit 11110 - Update VAT-AT.
        // Setup.
        VATStatementTemplate.DeleteAll();

        // Exercise.
        asserterror UpdateVATAT.UpdateVATStatementTemplate(VATStatementTemplate.Name, VATStatementTemplate.Description, '');

        // Verify: Verify Expected Code, Actual error message: No VAT Statement Template has been created or updated.
        Assert.ExpectedErrorCode('Dialog');
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerFalse')]
    [TransactionModel(TransactionModel::AutoRollback)]
    [Scope('OnPrem')]
    procedure UpdateVATStatementWithTemplateError()
    var
        VATStatementTemplate: Record "VAT Statement Template";
        UpdateVATAT: Codeunit "Update VAT-AT";
    begin
        // Purpose of the test is to validate Method UpdateVATStatementTemplate for Codeunit 11110 - Update VAT-AT.
        // Setup.
        CreateVATStatementTemplate(VATStatementTemplate);

        // Exercise.
        asserterror UpdateVATAT.UpdateVATStatementTemplate(VATStatementTemplate.Name, VATStatementTemplate.Description, '');

        // Verify: Verify Expected Code, Actual error message: No VAT Statement Template has been created or updated.
        Assert.ExpectedErrorCode('Dialog');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure UpdateVATStatementNameAndLine()
    var
        VATStatementTemplate: Record "VAT Statement Template";
        VATStatementName: Record "VAT Statement Name";
        UpdateVATAT: Codeunit "Update VAT-AT";
    begin
        // Purpose of the test is to validate Method Update for Codeunit 11110 - Update VAT-AT.

        // Setup: Transaction Model is AutoCommit required as Commit is called explicitly from Function Update in Codeunit 11110 - Update VAT-AT.
        CreateVATStatementTemplate(VATStatementTemplate);

        // Exercise.
        UpdateVATAT.Update(VATStatementTemplate.Name, VATStatementTemplate.Description, '');

        // Verify: Verify new created VAT Statement Name and VAT Statement Line.
        VATStatementName.SetRange("Statement Template Name", VATStatementTemplate.Name);
        Assert.AreEqual(1, VATStatementName.Count, SameValueMsg);  // Number of Records in VAT Statement Name is equal to 1.
        VerifyVATStatementLine(VATStatementTemplate.Name);
    end;

    local procedure CreateReportSelections(Usage: Enum "Report Selection Usage"; ReportID: Integer)
    var
        ReportSelections: Record "Report Selections";
    begin
        ReportSelections.Usage := Usage;
        ReportSelections.Sequence := LibraryUTUtility.GetNewCode10();
        ReportSelections."Report ID" := ReportID;
        ReportSelections.Insert();
    end;

    local procedure CreateVATStatementTemplate(var VATStatementTemplate: Record "VAT Statement Template")
    begin
        VATStatementTemplate.Name := LibraryUTUtility.GetNewCode10();
        VATStatementTemplate.Insert();
    end;

    local procedure VerifyVATStatementLine(StatementTemplateName: Code[10])
    var
        VATStatementLine: Record "VAT Statement Line";
    begin
        VATStatementLine.SetRange("Statement Template Name", StatementTemplateName);
        VATStatementLine.FindFirst();
        VATStatementLine.TestField(Type);
    end;

    [RequestPageHandler]
    [Scope('OnPrem')]
    procedure GLVATReconciliationRequestPageHandler(var GLVATReconciliation: TestRequestPage "G/L - VAT Reconciliation")
    begin
    end;

    [RequestPageHandler]
    [Scope('OnPrem')]
    procedure VATStatementScheduleRequestPageHandler(var VATStatementSchedule: TestRequestPage "VAT Statement Schedule")
    begin
    end;

    [ConfirmHandler]
    [Scope('OnPrem')]
    procedure ConfirmHandlerFalse(Question: Text[1024]; var Reply: Boolean)
    begin
        Reply := false;
    end;
}

