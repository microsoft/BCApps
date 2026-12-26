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
        FICoreAppIdTok: Label '8038abf4-6fc9-4212-ac03-1137b06ca8ca', Locked = true;

    [Test]
    procedure VerifyCompanyIdentityMappingPolicy()
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 653661] Finnish mappings are registered only in the supported country, schema mode, and installed-app context.
        InitializeCompanyIdentityMappings();

        // [GIVEN] Default mappings are initialized for the current environment.
        // [WHEN] Finnish company identity endpoints are inspected.
        // [THEN] Their registration follows the country and ownership lifecycle.
        VerifyCompanyIdentityMappings();
    end;

    [Test]
    procedure VerifyCompanyIdentityMappingRegistrationIsIdempotent()
    var
        HybridCloudManagement: Codeunit "Hybrid Cloud Management";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 653661] Registering mappings twice does not duplicate Finnish identity fields.
        InitializeCompanyIdentityMappings();

        // [GIVEN] Default mappings have already been registered.
        // [WHEN] Registration is repeated without resetting mappings.
        HybridCloudManagement.RestoreDefaultMigrationTableMappings(false);

        // [THEN] Each supported field still has exactly one mapping.
        VerifyCompanyIdentityMappings();
    end;

    [Test]
    procedure VerifyCompanyIdentityMappingsAreRestoredAfterReset()
    var
        TableFieldMappings: Record "Table Field Mappings";
        HybridCloudManagement: Codeunit "Hybrid Cloud Management";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 653661] Resetting mappings restores the Finnish endpoints when applicable.
        InitializeCompanyIdentityMappings();

        // [GIVEN] Finnish mappings have been removed.
        TableFieldMappings.SetRange("To APP ID", FICoreAppIdTok);
        TableFieldMappings.DeleteAll();

        // [WHEN] Default mappings are reset.
        HybridCloudManagement.RestoreDefaultMigrationTableMappings(true);

        // [THEN] The supported endpoints are restored exactly once.
        VerifyCompanyIdentityMappings();
    end;

    [Test]
    procedure VerifyCompanyIdentityMappingsAreNotAddedForOtherProducts()
    var
        TableFieldMappings: Record "Table Field Mappings";
        IntelligentCloudSetup: Record "Intelligent Cloud Setup";
        HybridCloudManagement: Codeunit "Hybrid Cloud Management";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 653661] An unrelated migration product does not register Finnish company identity mappings.
        InitializeCompanyIdentityMappings();

        // [GIVEN] No Finnish mappings remain and a different migration product is selected.
        TableFieldMappings.SetRange("To APP ID", FICoreAppIdTok);
        TableFieldMappings.DeleteAll();
        IntelligentCloudSetup.Get();
        IntelligentCloudSetup."Product ID" := '';
        IntelligentCloudSetup.Modify();

        // [WHEN] Default mappings are registered.
        HybridCloudManagement.RestoreDefaultMigrationTableMappings(false);

        // [THEN] No Finnish mappings are added for the other product.
        Assert.RecordIsEmpty(TableFieldMappings, 'Finnish mappings leaked into another migration product.');
    end;

    local procedure InitializeCompanyIdentityMappings()
    var
        IntelligentCloudSetup: Record "Intelligent Cloud Setup";
        HybridCloudManagement: Codeunit "Hybrid Cloud Management";
    begin
        LibraryHybridBCLast.InitializeMapping(14.5);
        IntelligentCloudSetup.Get();
        IntelligentCloudSetup."Product ID" := ProductIdTxt;
        IntelligentCloudSetup.Modify();
        HybridCloudManagement.RestoreDefaultMigrationTableMappings(true);
    end;

    local procedure VerifyCompanyIdentityMappings()
    var
        TableFieldMappings: Record "Table Field Mappings";
    begin
        TableFieldMappings.SetRange("To APP ID", FICoreAppIdTok);
        Assert.AreEqual(GetExpectedCompanyIdentityMappingCount(), TableFieldMappings.Count(), 'Incorrect country/app mapping scope.');
        if GetExpectedCompanyIdentityMappingCount() = 0 then
            exit;

        VerifyCompanyIdentityFieldMapping('Business Identity Code');
        VerifyCompanyIdentityFieldMapping('Registered Home City');
    end;

    local procedure VerifyCompanyIdentityFieldMapping(FieldName: Text[150])
    var
        TableFieldMappings: Record "Table Field Mappings";
        BaseAppId: Guid;
    begin
        TableFieldMappings.SetRange("To APP ID", FICoreAppIdTok);
        TableFieldMappings.SetRange("To Table Field Name", FieldName);
        Assert.AreEqual(1, TableFieldMappings.Count(), 'Missing or duplicated Finnish field mapping.');
        TableFieldMappings.FindFirst();
        BaseAppId := '437dbf0e-84ff-417a-965d-ed2bb9650972';
        Assert.AreEqual(BaseAppId, TableFieldMappings."From APP ID", 'Incorrect historical owner.');
        Assert.AreEqual('Company Information', TableFieldMappings."From Table Name", 'Incorrect historical table.');
        Assert.AreEqual(FieldName, TableFieldMappings."From Table Field Name", 'Incorrect historical field.');
        Assert.IsFalse(TableFieldMappings."From Is Extension Table", 'Historical field was not a BaseApp table field.');
        Assert.IsTrue(TableFieldMappings."To Is Extension Table", 'Destination must be an extension field.');
        Assert.AreEqual('Company Information', TableFieldMappings."To Base Table Name", 'Incorrect destination base table.');
        Assert.AreEqual(30, TableFieldMappings."Applies From BC Major Release", 'Incorrect ownership-transfer release.');
        Assert.IsTrue(TableFieldMappings."Per Company", 'Company-specific identity lost its company scope.');
    end;

    local procedure GetExpectedCompanyIdentityMappingCount(): Integer
#if CLEAN30
    var
        EnvironmentInformation: Codeunit "Environment Information";
        InstalledApp: Record "NAV App Installed App";
#endif
    begin
#if CLEAN30
        if (EnvironmentInformation.GetApplicationFamily() = 'FI') and InstalledApp.Get(FICoreAppIdTok) then
            exit(2);
#endif
        exit(0);
    end;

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
    /// If fields are deleted from the schema, the code to populate the "Table Mappings" and "Table Field Mappings" tables will fail.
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
            if Field.Isempty() then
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