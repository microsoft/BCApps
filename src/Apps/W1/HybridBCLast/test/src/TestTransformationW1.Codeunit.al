using Microsoft.DataMigration;
using System.Environment;
using System.TestLibraries.Upgrade;
using System.Upgrade;

codeunit 139666 "Test Transformation W1"
{
    Subtype = Test;
    TestType = IntegrationTest;
    TestPermissions = Disabled;

    var
        Assert: Codeunit Assert;
        LibraryHybridBCLast: Codeunit "Library - Hybrid BC Last";
        CountryCodeTxt: Label 'W1', Locked = true;
        ProductIdTxt: Label 'DynamicsBCLast', Locked = true;

    [Test]
    procedure VerifyMappedTablesStaged()
    var
        SourceTableMapping: Record "Source Table Mapping";
    begin
        // [SCENARIO] W1 extension maps tables that need to be staged
        LibraryHybridBCLast.InitializeMapping(14.5);

        // [WHEN] The extension is installed
        // [THEN] The Source Table Mapping table is populated with staged tables
        SourceTableMapping.SetRange("Country Code", CountryCodeTxt);
        SourceTableMapping.SetRange(Staged, true);
        Assert.AreEqual(0, SourceTableMapping.Count(), 'Unexpected number of mapped, staged tables.');
    end;

    [Test]
    procedure VerifyMappedTablesUnstaged()
    var
        SourceTableMapping: Record "Source Table Mapping";
    begin
        // [SCENARIO] W1 extension maps tables that are not staged
        LibraryHybridBCLast.InitializeMapping(14.5);

        // [WHEN] The extension is installed
        // [THEN] The Source Table Mapping table is populated with the unstages tables
        SourceTableMapping.SetRange("Country Code", CountryCodeTxt);
        SourceTableMapping.SetRange(Staged, false);
        Assert.AreEqual(0, SourceTableMapping.Count(), 'Unexpected number of mapped, unstaged tables.');
    end;

    /// <summary>
    /// This test is meant to catch issues with the mapping code that populates the "Table Mappings" and "Table Field Mappings" tables wrt to obsoleted tables and fields.
    /// Historical replication sources may have been deleted from the target schema.
    /// If fields are osboleted (pending or removed), the tst will fail.
    /// In case the test fails, the mapping code needs CLEAN and CLEANSCHEMA preprocessor symbols. The test will have to manually exclude the fields that are 'handled' with preprocessor symbols.
    /// </summary>
    [Test]
    procedure VerifyMappedFieldsExist()
    var
        TableMappings: Record "Table Mappings";
        TableFieldMappings: Record "Table Field Mappings";
        Field: Record Field;
        IntelligentCloudSetup: Record "Intelligent Cloud Setup";
        HybridCloudManagement: Codeunit "Hybrid Cloud Management";
        MissingTablesAndFields: List of [Text];
    begin
        // [SCENARIO] All mapped tables and fields exist]
        // [WHEN] The mapping tables are initialized
        LibraryHybridBCLast.InitializeMapping(14.5);
        IntelligentCloudSetup.Get();
        IntelligentCloudSetup."Product ID" := ProductIdTxt;
        IntelligentCloudSetup.Modify();
        HybridCloudManagement.RestoreDefaultMigrationTableMappings(true);


        // [THEN] it only contains tables and fields that exist in the database
        assert.RecordIsNotEmpty(TableMappings, 'Table Mappings should not be empty.');
        assert.RecordIsNotEmpty(TableFieldMappings, 'Table Field Mappings should not be empty.');

        TableMappings.FindSet();
        repeat
            Field.SetRange(TableName, TableMappings."From Table Name");
            Field.SetRange(ObsoleteState, Field.ObsoleteState::No);
            if Field.Isempty() and not IsHistoricalBankingPaymentsFISource(TableMappings."From APP ID", TableMappings."To APP ID") then
                MissingTablesAndFields.Add(TableMappings."From Table Name");

            Field.SetRange(TableName, TableMappings."To Table Name");
            if Field.Isempty() then
                MissingTablesAndFields.Add(TableMappings."To Table Name");
        until TableMappings.Next() = 0;

        TableFieldMappings.FindSet();
        repeat
            Field.SetRange(TableName, TableFieldMappings."From Table Name");
            Field.SetRange(FieldName, TableFieldMappings."From Table Field Name");
            Field.SetRange(ObsoleteState, Field.ObsoleteState::No);
            if Field.IsEmpty
               and not IsHistoricalBankingPaymentsFISource(TableFieldMappings."From APP ID", TableFieldMappings."To APP ID")
#if not CLEANSCHEMA33
               and not IsExpectedObsoleteFieldMapping(TableFieldMappings."From Table Name", TableFieldMappings."From Table Field Name")
#endif
            then
                MissingTablesAndFields.Add(TableFieldMappings."From Table Name" + '' + TableFieldMappings."From Table Field Name");

            Field.SetRange(TableName, TableFieldMappings."To Table Name");
            Field.SetRange(FieldName, TableFieldMappings."To Table Field Name");
            Field.SetRange(ObsoleteState, Field.ObsoleteState::No);
            if Field.IsEmpty
#if not CLEANSCHEMA33
               and not IsExpectedObsoleteFieldMapping(TableFieldMappings."To Table Name", TableFieldMappings."To Table Field Name")
#endif
            then
                MissingTablesAndFields.Add(TableFieldMappings."To Table Name" + '' + TableFieldMappings."To Table Field Name");
        until TableFieldMappings.Next() = 0;

        // Assert that there are no missing tables or fields
        if MissingTablesAndFields.Count() > 0 then
            // if/when we have moved and obsoleted fields, this assert will need to be updated. see comment above
            error('Missing tables and/or fields: %1', MissingTablesAndFields)
    end;

    [Test]
    procedure VerifyBankingPaymentsMappingsGatedAndIdempotent()
    var
        TableMappings: Record "Table Mappings";
        TableFieldMappings: Record "Table Field Mappings";
        SourceTableMapping: Record "Source Table Mapping";
        InstalledApp: Record "NAV App Installed App";
        IntelligentCloudSetup: Record "Intelligent Cloud Setup";
        EnvironmentInformation: Codeunit "Environment Information";
        HybridCloudManagement: Codeunit "Hybrid Cloud Management";
        BankingPaymentsFIAppId: Guid;
        TableMappingCount: Integer;
        FieldMappingCount: Integer;
    begin
        // [GIVEN] No legacy upgrade-version callbacks run for a BC30 source, with actual country and installed apps.
        LibraryHybridBCLast.InitializeMapping(30);
        Assert.RecordIsEmpty(SourceTableMapping, 'BC30 must not require legacy upgrade table mappings.');
        IntelligentCloudSetup.Get();
        IntelligentCloudSetup."Product ID" := ProductIdTxt;
        IntelligentCloudSetup.Modify();
        BankingPaymentsFIAppId := '7899cd5a-e428-4835-a1cc-261472c5dcdf';
        TableMappings.SetRange("To APP ID", BankingPaymentsFIAppId);
        TableFieldMappings.SetRange("To APP ID", BankingPaymentsFIAppId);

        // [WHEN] Default replication mappings are restored independently of legacy upgrade-version callbacks.
        HybridCloudManagement.RestoreDefaultMigrationTableMappings(true);

        // [THEN] Banking mappings exist only for FI with the actual banking application installed.
        if (EnvironmentInformation.GetApplicationFamily() = 'FI') and InstalledApp.Get(BankingPaymentsFIAppId) then begin
            Assert.RecordIsNotEmpty(TableMappings, 'FI banking table mappings should exist.');
            Assert.RecordIsNotEmpty(TableFieldMappings, 'FI banking field mappings should exist.');
        end else begin
            Assert.RecordIsEmpty(TableMappings, 'FI banking table mappings must be gated by country and installed app.');
            Assert.RecordIsEmpty(TableFieldMappings, 'FI banking field mappings must be gated by country and installed app.');
        end;

        // [WHEN] The mappings are added again without deleting existing mappings.
        TableMappingCount := TableMappings.Count();
        FieldMappingCount := TableFieldMappings.Count();
        HybridCloudManagement.RestoreDefaultMigrationTableMappings(false);

        // [THEN] No duplicate banking mappings are inserted.
        Assert.AreEqual(TableMappingCount, TableMappings.Count(), 'Restoring defaults duplicated FI banking table mappings.');
        Assert.AreEqual(FieldMappingCount, TableFieldMappings.Count(), 'Restoring defaults duplicated FI banking field mappings.');
    end;

    [Test]
    procedure VerifyCloudSourceContextRequiresKnownBCLastVersion()
    var
        IntelligentCloud: Record "Intelligent Cloud";
        IntelligentCloudSetup: Record "Intelligent Cloud Setup";
        EnvironmentInformation: Codeunit "Environment Information";
        HybridDeployment: Codeunit "Hybrid Deployment";
        UpgradeTagManagement: Codeunit "Upgrade Tag";
        SourceVersion: Decimal;
        SourceTagNotInTargetBackup: Boolean;
        Handled: Boolean;
    begin
        // [GIVEN] Cloud migration from BC30 with a target tag but without its pre-migration backup.
        LibraryHybridBCLast.InitializeMapping(30);
        IntelligentCloudSetup.Get();
        IntelligentCloudSetup."Product ID" := ProductIdTxt;
        IntelligentCloudSetup."Upgrade Tag Backup ID" := 0;
        IntelligentCloudSetup.Modify();
        if not IntelligentCloud.Get() then begin
            IntelligentCloud.Init();
            IntelligentCloud.Insert();
        end;
        IntelligentCloud.Enabled := true;
        IntelligentCloud.Modify();
        if not UpgradeTagManagement.HasUpgradeTag('HybridBCLast-Source-Context-Test') then
            UpgradeTagManagement.SetUpgradeTag('HybridBCLast-Source-Context-Test');

        // [WHEN] The BaseApp API requests source context without a Hybrid dependency in the caller.
        Handled := HybridDeployment.GetCloudMigrationSourceContext('HybridBCLast-Source-Context-Test', SourceVersion, SourceTagNotInTargetBackup);

        // [THEN] Only FI provides the known version; a missing backup never establishes source-tag provenance.
        Assert.AreEqual(EnvironmentInformation.GetApplicationFamily() = 'FI', Handled, 'Source context must be limited to FI.');
        if Handled then
            Assert.AreEqual(30, SourceVersion, 'The persisted source version must be returned.')
        else
            Assert.AreEqual(0, SourceVersion, 'Unhandled source context must remain unknown.');
        Assert.IsFalse(SourceTagNotInTargetBackup, 'A missing target backup cannot establish source-tag provenance.');

        // [WHEN] The source version is unknown.
        IntelligentCloudSetup."Source BC Version" := 0;
        IntelligentCloudSetup.Modify();

        // [THEN] No source context is claimed.
        Assert.IsFalse(HybridDeployment.GetCloudMigrationSourceContext('HybridBCLast-Source-Context-Test', SourceVersion, SourceTagNotInTargetBackup), 'A missing source version must remain unhandled.');
        Assert.AreEqual(0, SourceVersion, 'A missing source version must remain unknown.');
        Assert.IsFalse(SourceTagNotInTargetBackup, 'Unknown sources cannot establish source-tag provenance.');

        // [WHEN] Another migration product has a known source version.
        IntelligentCloudSetup."Source BC Version" := 30;
        IntelligentCloudSetup."Product ID" := 'OtherMigrationProduct';
        IntelligentCloudSetup.Modify();

        // [THEN] This provider does not handle another product.
        Assert.IsFalse(HybridDeployment.GetCloudMigrationSourceContext('HybridBCLast-Source-Context-Test', SourceVersion, SourceTagNotInTargetBackup), 'Source context must be limited to the BCLast product.');
    end;

    [Test]
    procedure VerifyCloudSourceContextIdentifiesIncomingTag()
    var
        IntelligentCloud: Record "Intelligent Cloud";
        IntelligentCloudSetup: Record "Intelligent Cloud Setup";
        EnvironmentInformation: Codeunit "Environment Information";
        HybridDeployment: Codeunit "Hybrid Deployment";
        UpgradeTagManagement: Codeunit "Upgrade Tag";
        UpgradeTagLibrary: Codeunit "Upgrade Tag Library";
        Tag: Code[250];
        SourceVersion: Decimal;
        SourceTagNotInTargetBackup: Boolean;
    begin
        if EnvironmentInformation.GetApplicationFamily() <> 'FI' then
            exit;

        // [GIVEN] FI cloud migration from BC30 with a target tag saved before replication.
        LibraryHybridBCLast.InitializeMapping(30);
        IntelligentCloudSetup.Get();
        IntelligentCloudSetup."Product ID" := ProductIdTxt;
        if not IntelligentCloud.Get() then begin
            IntelligentCloud.Init();
            IntelligentCloud.Insert();
        end;
        IntelligentCloud.Enabled := true;
        IntelligentCloud.Modify();
        Tag := Format(CreateGuid());
        UpgradeTagManagement.SetUpgradeTag(Tag);
        IntelligentCloudSetup."Upgrade Tag Backup ID" := UpgradeTagManagement.BackupUpgradeTags();
        IntelligentCloudSetup.Modify();

        // [GIVEN] An incoming non-skipped tag replaces the target tag with a different identity.
        UpgradeTagLibrary.DeleteUpgradeTag(Tag, CopyStr(CompanyName(), 1, 30));
        UpgradeTagManagement.SetUpgradeTag(Tag);

        // [WHEN] The BaseApp API requests source provenance through the BCLast provider.
        // [THEN] The persisted source version and independent incoming tag are returned.
        Assert.IsTrue(HybridDeployment.GetCloudMigrationSourceContext(Tag, SourceVersion, SourceTagNotInTargetBackup), 'The FI BCLast provider must handle the source context.');
        Assert.AreEqual(30, SourceVersion, 'The persisted BC30 source version must be returned.');
        Assert.IsTrue(SourceTagNotInTargetBackup, 'The incoming company tag must be distinguished from the pre-replication target backup.');
    end;

    local procedure IsHistoricalBankingPaymentsFISource(FromAppId: Guid; ToAppId: Guid): Boolean
    var
        BaseAppId: Guid;
        BankingPaymentsFIAppId: Guid;
    begin
        BaseAppId := '437dbf0e-84ff-417a-965d-ed2bb9650972';
        BankingPaymentsFIAppId := '7899cd5a-e428-4835-a1cc-261472c5dcdf';
        exit((FromAppId = BaseAppId) and (ToAppId = BankingPaymentsFIAppId));
    end;

#if not CLEANSCHEMA33
    local procedure IsExpectedObsoleteFieldMapping(TableName: Text; FieldName: Text): Boolean
    var
        Field: Record Field;
        EnvironmentInformation: Codeunit "Environment Information";
    begin
        if EnvironmentInformation.GetApplicationFamily() = 'FI' then begin
            Field.Get(Database::"Source Code Setup", 13400);
            exit((TableName = Field.TableName) and (FieldName = Field.FieldName));
        end;
    end;
#endif
}