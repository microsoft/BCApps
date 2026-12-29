#pragma warning disable AA0247
codeunit 139932 "MDM Cross-Env Consumer Tests"
{
    Subtype = Test;
    TestType = IntegrationTest;
    TestPermissions = Disabled;
    EventSubscriberInstance = Manual;

    var
        Assert: Codeunit Assert;
        LibrarySalesLib: Codeunit "Library - Sales";
        WizardPrivacyNoticeOpenCount: Integer;
        ConfirmQuestions: List of [Text];
        InvalidSourceHostErr: Label 'not a valid Business Central endpoint', Locked = true;
        InvalidSourceEnvironmentNameErr: Label 'An environment name has up to 30 characters', Locked = true;
        // Test certificates are generated at run time, so no certificate, private key, or password is checked in.
        [NonDebuggable]
        TestCertificatePfxBase64: Text;
        TestCertificatePublicBase64: Text;
        TestCertificateThumbprint: Text;
        TestCertificatePassword: SecretText;

    [Test]
    procedure CrossEnvGetBySystemIdRoundTripsSourceRecord()
    var
        Customer: Record Customer;
        LibraryMasterDataMgt: Codeunit "Library - Master Data Mgt.";
        InProcessTransport: Codeunit "MDM In-Process Transport";
        SourceRecordRef: RecordRef;
        MaterializedModifiedAt: DateTime;
        Found: Boolean;
    begin
        // [FEATURE] [AI test 0.4] [Master Data Management] [Cross-Environment]
        // [SCENARIO] The cross-env data source fetches a record over the transport and materializes it (fields included).
        Initialize();
        LibrarySalesLib.CreateCustomer(Customer);
        Customer.Name := CopyStr(LibraryRandomText(), 1, MaxStrLen(Customer.Name));
        Customer.Modify();

        // [GIVEN] a subsidiary configured for cross-env with the in-process (pass-through) transport
        LibraryMasterDataMgt.SetSourceEnvironmentName('PROD');
        InProcessTransport.Activate();

        // [WHEN] the record is fetched by SystemId
        Found := LibraryMasterDataMgt.DataSourceGetBySystemId(Database::Customer, Customer.SystemId, SourceRecordRef);

        // [THEN] the materialized record carries the same SystemId and field values, and the source SystemModifiedAt
        // watermark survives materialization (the sync loop reads it via the side cache, not the temp row)
        Assert.IsTrue(Found, 'Cross-env GetBySystemId should find the source record');
        Assert.AreEqual(Customer.SystemId, SourceRecordRef.Field(SourceRecordRef.SystemIdNo()).Value(), 'Wrong SystemId materialized');
        Assert.AreEqual(Customer.Name, Format(SourceRecordRef.Field(Customer.FieldNo(Name)).Value()), 'Name should round-trip through the wire');
        Assert.IsTrue(LibraryMasterDataMgt.TryGetSourceWatermark(Customer.SystemId, MaterializedModifiedAt), 'Source watermark should be cached during materialization');
        Assert.AreEqual(Customer.SystemModifiedAt, MaterializedModifiedAt, 'Source SystemModifiedAt should survive materialization');

        CleanUp();
    end;

    [Test]
    procedure HttpTransportRejectsNonBusinessCentralHosts()
    var
        LibraryMasterDataMgt: Codeunit "Library - Master Data Mgt.";
    begin
        // [FEATURE] [Master Data Management] [Cross-Environment] [Security]
        // [SCENARIO] The source-host allow-list accepts only the exact HTTPS Business Central API hosts (SSRF guard).
        Initialize();

        // [GIVEN] the exact Business Central API hosts (production and TIE) over HTTPS [THEN] validation passes
        LibraryMasterDataMgt.ValidateHttpTransportSourceHost('https://api.businesscentral.dynamics.com/v2.0/CRONUS/Production');
        LibraryMasterDataMgt.ValidateHttpTransportSourceHost('https://api.businesscentral.dynamics-tie.com/v2.0/CRONUS/Sandbox');

        // [GIVEN] a non-HTTPS scheme [THEN] validation is rejected
        asserterror LibraryMasterDataMgt.ValidateHttpTransportSourceHost('http://api.businesscentral.dynamics.com/v2.0/CRONUS/Production');
        Assert.ExpectedError(InvalidSourceHostErr);

        // [GIVEN] any non-standard dynamics.com host (e.g. an Embed/ISV per-cluster hostname) [THEN] validation is rejected
        asserterror LibraryMasterDataMgt.ValidateHttpTransportSourceHost('https://myenv.api.bc.dynamics.com');
        Assert.ExpectedError(InvalidSourceHostErr);

        // [GIVEN] a subdomain of the allowed host [THEN] validation is rejected (exact host only)
        asserterror LibraryMasterDataMgt.ValidateHttpTransportSourceHost('https://sub.api.businesscentral.dynamics.com');
        Assert.ExpectedError(InvalidSourceHostErr);

        // [GIVEN] a host outside the allow-list [THEN] validation is rejected
        asserterror LibraryMasterDataMgt.ValidateHttpTransportSourceHost('https://evil.example.com');
        Assert.ExpectedError(InvalidSourceHostErr);

        // [GIVEN] a look-alike host that only embeds the allowed host as a non-final label [THEN] validation is rejected
        asserterror LibraryMasterDataMgt.ValidateHttpTransportSourceHost('https://api.businesscentral.dynamics.com.evil.example.com');
        Assert.ExpectedError(InvalidSourceHostErr);

        CleanUp();
    end;

    [Test]
    procedure HttpTransportBuildsSourceUrlFromOwnTenant()
    var
        MasterDataManagementSetup: Record "Master Data Management Setup";
        LibraryMasterDataMgt: Codeunit "Library - Master Data Mgt.";
        AzureADTenant: Codeunit "Azure AD Tenant";
        SourceApiBaseUrl: Text;
    begin
        // [FEATURE] [Master Data Management] [Cross-Environment] [Security]
        // [SCENARIO 660386] The request URL is rebuilt for every request from this environment's tenant and the source
        //                   environment name, so a changed stored URL can't send the token to another tenant.
        Initialize();
        // [GIVEN] a cross-environment setup
        MasterDataManagementSetup.Get();
        MasterDataManagementSetup.Validate("Source Environment Name", 'CONTOSO-PROD');
#if not CLEAN30
        // [GIVEN] the stored (obsolete) source URL was changed to point to another tenant's environment
#pragma warning disable AL0432
        MasterDataManagementSetup."Source Environment URL" := 'https://api.businesscentral.dynamics.com/v2.0/00000000-0000-0000-0000-0000000000aa/OTHER-PROD';
#pragma warning restore AL0432
#endif
        MasterDataManagementSetup.Modify(false);

        // [WHEN] the transport builds the source URL
        SourceApiBaseUrl := LibraryMasterDataMgt.GetHttpTransportSourceApiBaseUrl();

        // [THEN] it targets this environment's tenant and the configured source environment, never the stored URL
        Assert.IsTrue(StrPos(SourceApiBaseUrl, '/v2.0/' + AzureADTenant.GetAadTenantId() + '/CONTOSO-PROD') > 0, 'The URL should use this tenant and the source environment name');
        Assert.AreEqual(0, StrPos(SourceApiBaseUrl, 'OTHER-PROD'), 'The stored URL must not be used');
        Assert.AreEqual(0, StrPos(SourceApiBaseUrl, '00000000-0000-0000-0000-0000000000aa'), 'Another tenant must never be addressed');

        CleanUp();
    end;

    [Test]
    procedure SourceEnvironmentNameMustBeAPlainEnvironmentName()
    var
        MasterDataManagementSetup: Record "Master Data Management Setup";
        EnteredSetup: Record "Master Data Management Setup";
        LibraryMasterDataMgt: Codeunit "Library - Master Data Mgt.";
    begin
        // [FEATURE] [Master Data Management] [Cross-Environment] [Security]
        // [SCENARIO 660386] The source environment name becomes a path segment of the request URL, so only a plain
        //                   environment name is accepted; a name that would change the URL path is rejected.
        // Each expected error rolls back to the last commit, so the entered names are validated on a record that isn't
        // inserted, and the stored setup is created right before the scenario that reads it.
        Initialize();
        EnteredSetup.Init();

        // [WHEN] a name with URL path characters is entered [THEN] it is rejected
        asserterror EnteredSetup.Validate("Source Environment Name", 'PROD/../../00000000-0000-0000-0000-0000000000aa/OTHER');
        Assert.ExpectedError(InvalidSourceEnvironmentNameErr);
        asserterror EnteredSetup.Validate("Source Environment Name", 'PROD?company=x');
        Assert.ExpectedError(InvalidSourceEnvironmentNameErr);
        // [WHEN] a name that doesn't start with a letter or is longer than 30 characters is entered [THEN] it is rejected
        asserterror EnteredSetup.Validate("Source Environment Name", '1PROD');
        Assert.ExpectedError(InvalidSourceEnvironmentNameErr);
        asserterror EnteredSetup.Validate("Source Environment Name", PadStr('PROD', 31, 'X'));
        Assert.ExpectedError(InvalidSourceEnvironmentNameErr);

        // [WHEN] a valid environment name is entered [THEN] it is accepted
        EnteredSetup.Validate("Source Environment Name", 'Contoso_Prod-2');

        // [GIVEN] an invalid name stored without validation, for example by a configuration package
        if not MasterDataManagementSetup.Get() then begin
            MasterDataManagementSetup.Init();
            MasterDataManagementSetup.Insert();
        end;
        MasterDataManagementSetup."Source Environment Name" := 'PROD/../../OTHER';
        MasterDataManagementSetup.Modify(false);

        // [WHEN] the transport builds the source URL [THEN] it refuses
        asserterror LibraryMasterDataMgt.GetHttpTransportSourceApiBaseUrl();
        Assert.ExpectedError('not a valid environment name');

        CleanUp();
    end;

    [Test]
    procedure HttpTransportAuditDimensionsNameTheAppAndCredentialType()
    var
        MasterDataManagementSetup: Record "Master Data Management Setup";
        LibraryMasterDataMgt: Codeunit "Library - Master Data Mgt.";
        Dimensions: Dictionary of [Text, Text];
        EmptyGuid: Guid;
    begin
        // [FEATURE] [Master Data Management] [Cross-Environment] [Security]
        // [SCENARIO 660388] Cross-environment audit entries and telemetry name the Microsoft Entra application (client) ID
        //                   and whether it authenticated with a client secret or a certificate.
        Initialize();
        // [GIVEN] a cross-environment connection that uses a client secret
        SetCrossEnvConnectionDetails();
        MasterDataManagementSetup.Get();
        MasterDataManagementSetup."Source Client Secret Key" := CreateGuid(); // simulate a stored secret
        MasterDataManagementSetup.Modify(false);

        // [WHEN] the transport builds the audit and telemetry dimensions [THEN] they carry the client ID and credential type
        Dimensions := LibraryMasterDataMgt.GetHttpTransportConnectionDimensions();
        Assert.AreEqual('11111111-2222-3333-4444-555555555555', Dimensions.Get('ClientId'), 'The client ID should be logged');
        Assert.AreEqual('ClientSecret', Dimensions.Get('CredentialType'), 'The client secret credential type should be logged');

        // [GIVEN] the connection uses a certificate instead
        MasterDataManagementSetup."Source Client Secret Key" := EmptyGuid;
        MasterDataManagementSetup."Source Client Certificate Key" := CreateGuid(); // simulate a stored certificate
        MasterDataManagementSetup.Modify(false);

        // [THEN] the certificate credential type is logged
        Dimensions := LibraryMasterDataMgt.GetHttpTransportConnectionDimensions();
        Assert.AreEqual('11111111-2222-3333-4444-555555555555', Dimensions.Get('ClientId'), 'The client ID should be logged');
        Assert.AreEqual('Certificate', Dimensions.Get('CredentialType'), 'The certificate credential type should be logged');

        CleanUp();
    end;

    [Test]
    procedure CrossEnvTransferBlockedUntilPrivacyNoticeApproved()
    var
        LibraryMasterDataMgt: Codeunit "Library - Master Data Mgt.";
        PrivacyNotice: Codeunit "Privacy Notice";
    begin
        // [FEATURE] [AI test 0.4] [Master Data Management] [Cross-Environment] [Privacy]
        // [SCENARIO] Cross-env data transfer is gated on the privacy notice: blocked until approved, allowed after.
        Initialize();

        // [GIVEN] the cross-environment privacy notice is not approved
        PrivacyNotice.SetApprovalState(LibraryMasterDataMgt.PrivacyNoticeId(), "Privacy Notice Approval State"::Disagreed);

        // [THEN] the gate reports not approved and the transport check fails closed
        Assert.IsFalse(LibraryMasterDataMgt.PrivacyNoticeIsApproved(), 'Gate should report not approved before consent');
        asserterror LibraryMasterDataMgt.PrivacyNoticeCheckApproved();
        Assert.ExpectedError('privacy notice to be approved');

        // [WHEN] the admin approves the notice
        PrivacyNotice.SetApprovalState(LibraryMasterDataMgt.PrivacyNoticeId(), "Privacy Notice Approval State"::Agreed);

        // [THEN] the gate reports approved and the transport check passes
        Assert.IsTrue(LibraryMasterDataMgt.PrivacyNoticeIsApproved(), 'Gate should report approved after consent');
        LibraryMasterDataMgt.PrivacyNoticeCheckApproved();

        // reset approval so it does not leak into later tests
        PrivacyNotice.SetApprovalState(LibraryMasterDataMgt.PrivacyNoticeId(), "Privacy Notice Approval State"::Disagreed);
        CleanUp();
    end;

    [Test]
    procedure CrossEnvSyncSurfacesSourceConsentRequired()
    var
        Customer: Record Customer;
        LibraryMasterDataMgt: Codeunit "Library - Master Data Mgt.";
        InProcessTransport: Codeunit "MDM In-Process Transport";
        SourceRecordRef: RecordRef;
    begin
        // [FEATURE] [Master Data Management] [Cross-Environment] [Privacy]
        // [SCENARIO] When the source hasn't approved sharing, the subsidiary sync surfaces a clear, actionable error
        //            (pointing at the source admin) rather than a raw transport failure.
        Initialize();
        LibrarySalesLib.CreateCustomer(Customer);
        LibraryMasterDataMgt.SetSourceEnvironmentName('PROD');
        InProcessTransport.Activate();
        LibraryMasterDataMgt.PrivacyNoticeResetApproval(); // the (in-process) source has not consented

        asserterror LibraryMasterDataMgt.DataSourceGetBySystemId(Database::Customer, Customer.SystemId, SourceRecordRef);
        Assert.ExpectedError('has not approved sharing its master data');

        CleanUp();
    end;

    [Test]
    [HandlerFunctions('PrivacyNoticeModalHandler')]
    procedure WizardConsentOpensPrivacyNotice()
    var
        LibraryMasterDataMgt: Codeunit "Library - Master Data Mgt.";
        ConnectionWizard: TestPage "MDM Connection Details";
    begin
        // [FEATURE] [AI test 0.4] [Master Data Management] [Cross-Environment] [Privacy]
        // [SCENARIO] Choosing Next on the Welcome step opens the platform privacy notice - a regression guard that the
        // wizard actually calls ConfirmApproval (the handler below fires only if the notice dialog is shown).
        Initialize();

        // [GIVEN] the privacy notice has no recorded decision, so continuing past Welcome must prompt it
        LibraryMasterDataMgt.PrivacyNoticeResetApproval();
        WizardPrivacyNoticeOpenCount := 0;

        // [WHEN] the admin chooses Next on the Welcome step
        ConnectionWizard.OpenEdit();
        ConnectionWizard.ActionNext.Invoke();
        ConnectionWizard.Close();

        // [THEN] the privacy-notice dialog was shown exactly once - proving the wizard invoked ConfirmApproval
        Assert.AreEqual(1, WizardPrivacyNoticeOpenCount, 'Choosing Next on the Welcome step should open the privacy notice exactly once (call ConfirmApproval)');

        LibraryMasterDataMgt.PrivacyNoticeResetApproval();
        CleanUp();
    end;

    [Test]
    procedure CrossEnvGetByUidFilterAndGetByIdMaterializeSourceRecords()
    var
        Customer1: Record Customer;
        Customer2: Record Customer;
        IntegrationTableMapping: Record "Integration Table Mapping";
        LibraryMasterDataMgt: Codeunit "Library - Master Data Mgt.";
        InProcessTransport: Codeunit "MDM In-Process Transport";
        SourceRecordRef: RecordRef;
        UidFilter: Text;
    begin
        // [FEATURE] [Master Data Management] [Cross-Environment]
        // [SCENARIO] Cross-env GetByUidFilter (pipe-split selector) and GetById (variant->SystemId) fetch source records.
        Initialize();
        LibrarySalesLib.CreateCustomer(Customer1);
        LibrarySalesLib.CreateCustomer(Customer2);
        CreateMinimalCustomerMapping(IntegrationTableMapping);
        LibraryMasterDataMgt.SetSourceEnvironmentName('PROD');
        InProcessTransport.Activate();

        // [GIVEN] a pipe-delimited UID filter of two source SystemIds
        UidFilter := Format(Customer1.SystemId) + '|' + Format(Customer2.SystemId);

        // [WHEN] fetched via the cross-env UID filter [THEN] both records materialize (exercises ParseSystemIds pipe-split)
        Assert.IsTrue(LibraryMasterDataMgt.DataSourceGetByUidFilter(IntegrationTableMapping, UidFilter, SourceRecordRef), 'GetByUidFilter should return records');
        Assert.IsTrue(ContainsSystemId(SourceRecordRef, Customer1.SystemId), 'UID filter should include the first customer');
        Assert.IsTrue(ContainsSystemId(SourceRecordRef, Customer2.SystemId), 'UID filter should include the second customer');

        // [WHEN] fetched via GetById with a text SystemId [THEN] the record materializes (exercises the variant->SystemId conversion)
        Assert.IsTrue(LibraryMasterDataMgt.DataSourceGetById(IntegrationTableMapping, Format(Customer1.SystemId), SourceRecordRef), 'GetById should return the record');
        Assert.AreEqual(1, SourceRecordRef.Count(), 'GetById should return exactly one record');
        Assert.IsTrue(ContainsSystemId(SourceRecordRef, Customer1.SystemId), 'GetById should include the requested customer');

        CleanUp();
    end;

    [Test]
    procedure CrossEnvGetRecordsByFilterMaterializesContactBusinessRelation()
    var
        ContactBusinessRelation: Record "Contact Business Relation";
        FilterContactBusinessRelation: Record "Contact Business Relation";
        SourceContact: Record Contact;
        OtherContact: Record Contact;
        LibraryMasterDataMgt: Codeunit "Library - Master Data Mgt.";
        InProcessTransport: Codeunit "MDM In-Process Transport";
        SourceRecordRef: RecordRef;
        RelationNo: Code[20];
        OtherRelationNo: Code[20];
    begin
        // [FEATURE] [AI test 0.4] [Master Data Management] [Cross-Environment]
        // [SCENARIO] The over-the-wire filtered read resolves a source Contact Business Relation (used to align
        //            auto-created contact numbers), which is not replicated locally cross-environment, and the row
        //            filter narrows the result to the requested link server-side.
        Initialize();

        // [GIVEN] two source contact business relations under distinct customer numbers, each linked to its own source
        //         contact; synthetic numbers keep a customer's own auto-created relation from matching the filter
        RelationNo := UniqueCode();
        OtherRelationNo := UniqueCode();
        SourceContact := SeedContactRelation(RelationNo);
        OtherContact := SeedContactRelation(OtherRelationNo);

        // [GIVEN] a subsidiary configured for cross-env with the in-process (pass-through) transport
        LibraryMasterDataMgt.SetSourceEnvironmentName('PROD');
        InProcessTransport.Activate();

        // [WHEN] the relation is read over the wire by a row filter on (Link to Table, No.) of the first relation
        FilterContactBusinessRelation.SetRange("Link to Table", FilterContactBusinessRelation."Link to Table"::Customer);
        FilterContactBusinessRelation.SetRange("No.", RelationNo);

        // [THEN] exactly the matching relation materializes with the source contact number preserved (the other is filtered out)
        Assert.IsTrue(
            LibraryMasterDataMgt.DataSourceGetRecordsByFilter(Database::"Contact Business Relation", FilterContactBusinessRelation.GetView(), SourceRecordRef),
            'The filtered read should return the source contact business relation');
        Assert.AreEqual(1, SourceRecordRef.Count(), 'The row filter should narrow the result to the one requested relation');
        Assert.IsTrue(SourceRecordRef.FindFirst(), 'The materialized relation should be positioned');
        Assert.AreEqual(
            SourceContact."No.",
            Format(SourceRecordRef.Field(ContactBusinessRelation.FieldNo("Contact No.")).Value()),
            'The source Contact No. should round-trip through the wire');

        // seeded contacts/relations live outside the MDMXENV artifact set, so remove them explicitly
        ContactBusinessRelation.SetRange("Link to Table", ContactBusinessRelation."Link to Table"::Customer);
        ContactBusinessRelation.SetFilter("No.", '%1|%2', RelationNo, OtherRelationNo);
        ContactBusinessRelation.DeleteAll();
        SourceContact.Delete();
        OtherContact.Delete();
        CleanUp();
    end;

    [Test]
    procedure HttpTransportUnwrapsODataValueEnvelope()
    var
        LibraryMasterDataMgt: Codeunit "Library - Master Data Mgt.";
    begin
        // [FEATURE] [Master Data Management] [Cross-Environment]
        // [SCENARIO] The HTTP transport unwraps the ODataV4 { value: <inner> } envelope and passes other bodies through.
        Initialize();

        // [GIVEN] an OData action envelope [THEN] the inner value is returned
        Assert.AreEqual('{"records":[]}', LibraryMasterDataMgt.UnwrapHttpTransportODataValue('{"@odata.context":"x","value":"{\"records\":[]}"}'), 'Envelope value should be unwrapped');

        // [GIVEN] a body that is not a value-envelope [THEN] it is returned unchanged
        Assert.AreEqual('{"records":[]}', LibraryMasterDataMgt.UnwrapHttpTransportODataValue('{"records":[]}'), 'A non-envelope body should pass through unchanged');

        CleanUp();
    end;

    [ModalPageHandler]
    procedure PrivacyNoticeModalHandler(var PrivacyNoticePage: TestPage "Privacy Notice")
    begin
        // Reached only if the wizard actually opened the notice.
        WizardPrivacyNoticeOpenCount += 1;
    end;

    [Test]
    procedure CrossEnvGetModifiedSetMaterializesSourceChange()
    var
        Customer: Record Customer;
        IntegrationTableMapping: Record "Integration Table Mapping";
        LibraryMasterDataMgt: Codeunit "Library - Master Data Mgt.";
        InProcessTransport: Codeunit "MDM In-Process Transport";
        SourceRecordRef: RecordRef;
        Found: Boolean;
    begin
        // [FEATURE] [AI test 0.4]
        // [SCENARIO] Cross-env GetModifiedSet pages the source feed over the transport and materializes the changes.
        Initialize();
        LibrarySalesLib.CreateCustomer(Customer);
        CreateMinimalCustomerMapping(IntegrationTableMapping);

        LibraryMasterDataMgt.SetSourceEnvironmentName('PROD');
        InProcessTransport.Activate();

        Found := LibraryMasterDataMgt.DataSourceGetModifiedSet(IntegrationTableMapping, '', SourceRecordRef);

        Assert.IsTrue(Found, 'Cross-env GetModifiedSet should return source records');
        Assert.IsTrue(ContainsSystemId(SourceRecordRef, Customer.SystemId), 'Materialized set should contain the seeded customer');

        CleanUp();
    end;

    [Test]
    procedure CrossEnvErrorsWhenSourceTableUnavailable()
    var
        Customer: Record Customer;
        LibraryMasterDataMgt: Codeunit "Library - Master Data Mgt.";
        InProcessTransport: Codeunit "MDM In-Process Transport";
        SourceRecordRef: RecordRef;
    begin
        // [FEATURE] [AI test 0.4]
        // [SCENARIO] A tableAvailable:false response surfaces as a clear synchronization error.
        Initialize();
        LibrarySalesLib.CreateCustomer(Customer);
        LibraryMasterDataMgt.SetSourceEnvironmentName('PROD');
        InProcessTransport.Activate();
        InProcessTransport.SetCannedResponse('{"tableId":18,"tableAvailable":false,"records":[],"hasMore":false}');

        asserterror LibraryMasterDataMgt.DataSourceGetBySystemId(Database::Customer, Customer.SystemId, SourceRecordRef);
        Assert.ExpectedError('not available on the source environment');

        CleanUp();
    end;

    [Test]
    procedure CrossEnvErrorsWhenSourceTableNotIndexed()
    var
        Customer: Record Customer;
        LibraryMasterDataMgt: Codeunit "Library - Master Data Mgt.";
        InProcessTransport: Codeunit "MDM In-Process Transport";
        SourceRecordRef: RecordRef;
    begin
        // [FEATURE] [AI test 0.4]
        // [SCENARIO] An indexed:false response (too-large unindexed table) asks for the composite key.
        Initialize();
        LibrarySalesLib.CreateCustomer(Customer);
        LibraryMasterDataMgt.SetSourceEnvironmentName('PROD');
        InProcessTransport.Activate();
        InProcessTransport.SetCannedResponse('{"tableId":18,"tableAvailable":true,"indexed":false,"records":[],"hasMore":false}');

        asserterror LibraryMasterDataMgt.DataSourceGetBySystemId(Database::Customer, Customer.SystemId, SourceRecordRef);
        Assert.ExpectedError('Add a key on SystemModifiedAt and SystemId');

        CleanUp();
    end;

    [Test]
    procedure CrossEnvErrorsWhenFieldsUnavailable()
    var
        Customer: Record Customer;
        LibraryMasterDataMgt: Codeunit "Library - Master Data Mgt.";
        InProcessTransport: Codeunit "MDM In-Process Transport";
        SourceRecordRef: RecordRef;
    begin
        // [FEATURE] [AI test 0.4]
        // [SCENARIO] An unavailableFields response halts the table with a clear synchronization error.
        Initialize();
        LibrarySalesLib.CreateCustomer(Customer);
        LibraryMasterDataMgt.SetSourceEnvironmentName('PROD');
        InProcessTransport.Activate();
        InProcessTransport.SetCannedResponse('{"tableId":18,"tableAvailable":true,"unavailableFields":[5],"records":[],"hasMore":false}');

        asserterror LibraryMasterDataMgt.DataSourceGetBySystemId(Database::Customer, Customer.SystemId, SourceRecordRef);
        Assert.ExpectedError('do not exist on table');

        CleanUp();
    end;

    [Test]
    procedure CrossEnvErrorsWhenSourceCannotReadTable()
    var
        Customer: Record Customer;
        LibraryMasterDataMgt: Codeunit "Library - Master Data Mgt.";
        InProcessTransport: Codeunit "MDM In-Process Transport";
        SourceRecordRef: RecordRef;
    begin
        // [FEATURE] [Master Data Management] [Cross-Environment] [Permissions]
        // [SCENARIO 656413] When the source's registered app can't read the table, the sync stops with an error that
        //                   tells the source admin to grant read permission, instead of failing without a usable message.
        Initialize();
        // [GIVEN] a cross-environment setup whose source reports that its app can't read the Customer table
        LibrarySalesLib.CreateCustomer(Customer);
        LibraryMasterDataMgt.SetSourceEnvironmentName('PROD');
        InProcessTransport.Activate();
        InProcessTransport.SetCannedResponse('{"tableId":18,"tableAvailable":false,"readPermission":false,"records":[],"hasMore":false}');

        // [WHEN] the subsidiary reads a customer from the source
        asserterror LibraryMasterDataMgt.DataSourceGetBySystemId(Database::Customer, Customer.SystemId, SourceRecordRef);

        // [THEN] the error tells the source admin to grant read permission, not that the table is unavailable
        Assert.ExpectedError('grant the application direct read permission (R) to this table');

        CleanUp();
    end;

    [Test]
    procedure CrossEnvFullSynchReviewErrorsWhenSourceCannotReadTable()
    var
        IntegrationTableMapping: Record "Integration Table Mapping";
        LibraryMasterDataMgt: Codeunit "Library - Master Data Mgt.";
        InProcessTransport: Codeunit "MDM In-Process Transport";
    begin
        // [FEATURE] [Master Data Management] [Cross-Environment] [Permissions]
        // [SCENARIO 656413] The full-synch review doesn't treat an unreadable source table as empty (which would skip it).
        Initialize();
        // [GIVEN] a Customer mapping whose source reports that its app can't read the table
        CreateMinimalCustomerMapping(IntegrationTableMapping);
        LibraryMasterDataMgt.SetSourceEnvironmentName('PROD');
        InProcessTransport.Activate();
        InProcessTransport.SetCannedResponse('{"tables":[{"tableId":18,"tableAvailable":true,"readPermission":false}]}');

        // [WHEN] the full-synch review checks whether the source table has records
        asserterror LibraryMasterDataMgt.GetIntegrationRecRefCount(IntegrationTableMapping);

        // [THEN] it stops with the read-permission error instead of reporting an empty table
        Assert.ExpectedError('grant the application direct read permission (R) to this table');

        CleanUp();
    end;

    [Test]
    procedure HttpTransportExplainsFailedResponses()
    var
        LibraryMasterDataMgt: Codeunit "Library - Master Data Mgt.";
        FailureReason: Text;
        FailureMessage: Text;
    begin
        // [FEATURE] [Master Data Management] [Cross-Environment]
        // [SCENARIO 660237] A failed source response is explained by its cause, telling the 404s apart by the OData error code.
        Initialize();
        SetCrossEnvConnectionDetails();

        // [GIVEN] a 404 for a company that doesn't exist [THEN] the message names the company to check
        FailureMessage := LibraryMasterDataMgt.DescribeHttpTransportFailure(404, ODataErrorBody('Internal_DataNotFoundFilter'), FailureReason);
        Assert.AreEqual('CompanyNotFound', FailureReason, 'Wrong reason for an unknown company');
        Assert.IsTrue(StrPos(FailureMessage, 'The company ''CRONUS'' does not exist') > 0, 'Unexpected message: ' + FailureMessage);

        // [GIVEN] a 404 for the service segment [THEN] the source is missing the MDM service
        LibraryMasterDataMgt.DescribeHttpTransportFailure(404, ODataErrorBody('BadRequest_NotFound'), FailureReason);
        Assert.AreEqual('SourceApiNotFound', FailureReason, 'Wrong reason for a missing service');

        // [GIVEN] a 404 without an OData error body [THEN] the environment wasn't found
        FailureMessage := LibraryMasterDataMgt.DescribeHttpTransportFailure(404, '', FailureReason);
        Assert.AreEqual('EnvironmentNotFound', FailureReason, 'Wrong reason for an unknown environment');
        Assert.IsTrue(StrPos(FailureMessage, 'CONTOSO-PROD was not found') > 0, 'Unexpected message: ' + FailureMessage);

        // [GIVEN] a 404 whose error code isn't a platform code [THEN] it is ignored rather than trusted
        LibraryMasterDataMgt.DescribeHttpTransportFailure(404, ODataErrorBody('not a code'), FailureReason);
        Assert.AreEqual('EnvironmentNotFound', FailureReason, 'A malformed error code should be ignored');

        // [GIVEN] a 401 [THEN] the message points at the app registration on the source
        FailureMessage := LibraryMasterDataMgt.DescribeHttpTransportFailure(401, '', FailureReason);
        Assert.AreEqual('NotAuthenticated', FailureReason, 'Wrong reason for HTTP 401');
        Assert.IsTrue(StrPos(FailureMessage, '11111111-2222-3333-4444-555555555555') > 0, 'The message should name the client ID: ' + FailureMessage);

        // [GIVEN] a 403 [THEN] the message points at the permission set
        FailureMessage := LibraryMasterDataMgt.DescribeHttpTransportFailure(403, '', FailureReason);
        Assert.AreEqual('AccessDenied', FailureReason, 'Wrong reason for HTTP 403');
        Assert.IsTrue(StrPos(FailureMessage, 'Master Data Mgt. - Cross Environment') > 0, 'The message should name the permission set: ' + FailureMessage);

        // [GIVEN] any other status [THEN] the generic message with the status code
        FailureMessage := LibraryMasterDataMgt.DescribeHttpTransportFailure(500, '', FailureReason);
        Assert.AreEqual('HttpError', FailureReason, 'Wrong reason for HTTP 500');
        Assert.AreEqual('The source environment returned HTTP 500.', FailureMessage, 'Unexpected message for HTTP 500');

        CleanUp();
    end;

    [Test]
    [HandlerFunctions('RecordingConfirmHandlerNo')]
    procedure ConnectionDetailsWizardFinishAsksWhenConnectionFails()
    var
        PrivacyNotice: Codeunit "Privacy Notice";
        LibraryMasterDataMgt: Codeunit "Library - Master Data Mgt.";
        InProcessTransport: Codeunit "MDM In-Process Transport";
        ConnectionDetails: TestPage "MDM Connection Details";
    begin
        // [FEATURE] [Master Data Management] [Cross-Environment]
        // [SCENARIO 660237] Finish checks the connection; when it fails, the user can go back and correct the details.
        Initialize();
        PrivacyNotice.SetApprovalState(LibraryMasterDataMgt.PrivacyNoticeId(), "Privacy Notice Approval State"::Agreed);
        Clear(ConfirmQuestions);
        // [GIVEN] a source that can't be reached
        InProcessTransport.Activate();
        InProcessTransport.SetCannedCapabilities('not a capabilities response');

        // [WHEN] the user completes the wizard and chooses not to finish anyway
        ConnectionDetails.OpenEdit();
        ConnectionDetails.ActionNext.Invoke();
        ConnectionDetails.SourceEnvironmentName.SetValue('CONTOSO-PROD');
        ConnectionDetails.SourceCompanyName.SetValue('CRONUS');
        ConnectionDetails.OAuth2ClientId.SetValue('11111111-2222-3333-4444-555555555555');
        ConnectionDetails.OAuth2ClientSecret.SetValue('super-secret');
        ConnectionDetails.ActionNext.Invoke();
        ConnectionDetails.ActionNext.Invoke();
        ConnectionDetails.ActionFinish.Invoke();

        // [THEN] the user is told why, and is not asked to enable synchronization; the wizard stays open on Finish
        Assert.AreEqual(1, ConfirmQuestions.Count(), 'Only the failed-connection question should be asked');
        Assert.IsTrue(StrPos(ConfirmQuestions.Get(1), 'could not be verified') > 0, 'Unexpected question: ' + ConfirmQuestions.Get(1));
        Assert.IsTrue(StrPos(ConfirmQuestions.Get(1), 'Could not connect to the source environment') > 0, 'The question should include the reason: ' + ConfirmQuestions.Get(1));
        Assert.IsTrue(ConnectionDetails.ActionFinish.Enabled(), 'The wizard should stay open so the details can be corrected');
        ConnectionDetails.Close();

        LibraryMasterDataMgt.PrivacyNoticeResetApproval();
        CleanUp();
    end;

    [Test]
    [HandlerFunctions('RecordingConfirmHandlerNo')]
    procedure ConnectionDetailsWizardFinishReportsSourceConsentRequired()
    var
        PrivacyNotice: Codeunit "Privacy Notice";
        LibraryMasterDataMgt: Codeunit "Library - Master Data Mgt.";
        InProcessTransport: Codeunit "MDM In-Process Transport";
        ConnectionDetails: TestPage "MDM Connection Details";
    begin
        // [FEATURE] [Master Data Management] [Cross-Environment] [Privacy]
        // [SCENARIO] Finish tells the user when the source hasn't approved sharing, instead of leaving it to the first sync.
        Initialize();
        PrivacyNotice.SetApprovalState(LibraryMasterDataMgt.PrivacyNoticeId(), "Privacy Notice Approval State"::Agreed);
        Clear(ConfirmQuestions);
        // [GIVEN] a reachable source that hasn't approved the privacy notice
        InProcessTransport.Activate();
        InProcessTransport.SetCannedCapabilities('{"version":1,"features":["records","lastModifiedPerTable"],"consentRequired":true}');

        // [WHEN] the user completes the wizard
        ConnectionDetails.OpenEdit();
        ConnectionDetails.ActionNext.Invoke();
        ConnectionDetails.SourceEnvironmentName.SetValue('CONTOSO-PROD');
        ConnectionDetails.SourceCompanyName.SetValue('CRONUS');
        ConnectionDetails.OAuth2ClientId.SetValue('11111111-2222-3333-4444-555555555555');
        ConnectionDetails.OAuth2ClientSecret.SetValue('super-secret');
        ConnectionDetails.ActionNext.Invoke();
        ConnectionDetails.ActionNext.Invoke();
        ConnectionDetails.ActionFinish.Invoke();

        // [THEN] the question names the missing approval on the source
        Assert.AreEqual(1, ConfirmQuestions.Count(), 'Only the failed-connection question should be asked');
        Assert.IsTrue(StrPos(ConfirmQuestions.Get(1), 'has not approved sharing its master data') > 0, 'The question should name the missing approval: ' + ConfirmQuestions.Get(1));
        ConnectionDetails.Close();

        LibraryMasterDataMgt.PrivacyNoticeResetApproval();
        CleanUp();
    end;

    [Test]
    [HandlerFunctions('RecordingConfirmHandlerNo')]
    procedure ConnectionDetailsWizardFinishRejectsCapabilitiesWithoutVersion()
    var
        PrivacyNotice: Codeunit "Privacy Notice";
        LibraryMasterDataMgt: Codeunit "Library - Master Data Mgt.";
        InProcessTransport: Codeunit "MDM In-Process Transport";
        ConnectionDetails: TestPage "MDM Connection Details";
    begin
        // [FEATURE] [Master Data Management] [Cross-Environment]
        // [SCENARIO] A JSON response without the contract version isn't from the source API, so Finish doesn't treat it as a connection.
        Initialize();
        PrivacyNotice.SetApprovalState(LibraryMasterDataMgt.PrivacyNoticeId(), "Privacy Notice Approval State"::Agreed);
        Clear(ConfirmQuestions);
        // [GIVEN] a source that answers GetCapabilities with a JSON object that has no version
        InProcessTransport.Activate();
        InProcessTransport.SetCannedCapabilities('{"features":["records","lastModifiedPerTable"]}');

        // [WHEN] the user completes the wizard
        ConnectionDetails.OpenEdit();
        ConnectionDetails.ActionNext.Invoke();
        ConnectionDetails.SourceEnvironmentName.SetValue('CONTOSO-PROD');
        ConnectionDetails.SourceCompanyName.SetValue('CRONUS');
        ConnectionDetails.OAuth2ClientId.SetValue('11111111-2222-3333-4444-555555555555');
        ConnectionDetails.OAuth2ClientSecret.SetValue('super-secret');
        ConnectionDetails.ActionNext.Invoke();
        ConnectionDetails.ActionNext.Invoke();
        ConnectionDetails.ActionFinish.Invoke();

        // [THEN] the connection is reported as failed rather than verified
        Assert.AreEqual(1, ConfirmQuestions.Count(), 'Only the failed-connection question should be asked');
        Assert.IsTrue(StrPos(ConfirmQuestions.Get(1), 'Could not connect to the source environment') > 0, 'The question should report the failed connection: ' + ConfirmQuestions.Get(1));
        ConnectionDetails.Close();

        LibraryMasterDataMgt.PrivacyNoticeResetApproval();
        CleanUp();
    end;

    local procedure ODataErrorBody(ErrorCode: Text) Body: Text
    var
        ErrorObject: JsonObject;
        Envelope: JsonObject;
    begin
        ErrorObject.Add('code', ErrorCode);
        ErrorObject.Add('message', 'The source''s own message, which must never be used.');
        Envelope.Add('error', ErrorObject);
        Envelope.WriteTo(Body);
    end;

    [Test]
    procedure CrossEnvIntegrationRecRefCountReportsExistence()
    var
        Customer: Record Customer;
        IntegrationTableMapping: Record "Integration Table Mapping";
        LibraryMasterDataMgt: Codeunit "Library - Master Data Mgt.";
        InProcessTransport: Codeunit "MDM In-Process Transport";
    begin
        // [FEATURE] [AI test 0.4]
        // [SCENARIO] The full-synch review existence probe reports records for a non-empty cross-env source table.
        Initialize();
        LibrarySalesLib.CreateCustomer(Customer);
        CreateMinimalCustomerMapping(IntegrationTableMapping);
        LibraryMasterDataMgt.SetSourceEnvironmentName('PROD');
        InProcessTransport.Activate();

        Assert.AreEqual(1, LibraryMasterDataMgt.GetIntegrationRecRefCount(IntegrationTableMapping), 'A non-empty source table should report records to the full-synch review');

        CleanUp();
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerNo')]
    procedure ConnectionDetailsWizardSavesConfiguration()
    var
        MasterDataManagementSetup: Record "Master Data Management Setup";
        PrivacyNotice: Codeunit "Privacy Notice";
        LibraryMasterDataMgt: Codeunit "Library - Master Data Mgt.";
        InProcessTransport: Codeunit "MDM In-Process Transport";
        AzureADTenant: Codeunit "Azure AD Tenant";
        ConnectionDetails: TestPage "MDM Connection Details";
        SourceApiBaseUrl: Text;
    begin
        // [FEATURE] [AI test 0.4]
        // [SCENARIO] The Connection Details wizard collects the source connection details and saves them (secret to Isolated Storage).
        Initialize();
        // Pre-approve so ticking consent doesn't open the notice dialog in this configuration-focused test.
        PrivacyNotice.SetApprovalState(LibraryMasterDataMgt.PrivacyNoticeId(), "Privacy Notice Approval State"::Agreed);
        InProcessTransport.Activate(); // a reachable source, so Finish's connection check passes

        ConnectionDetails.OpenEdit();
        // Welcome step: consent is pre-approved above, so Next advances without prompting.
        ConnectionDetails.ActionNext.Invoke();
        // Connection step: provide the source environment and credentials (the URL is derived from the environment name).
        ConnectionDetails.SourceEnvironmentName.SetValue('CONTOSO-PROD');
        ConnectionDetails.SourceCompanyName.SetValue('CRONUS');
        ConnectionDetails.OAuth2ClientId.SetValue('11111111-2222-3333-4444-555555555555');
        ConnectionDetails.OAuth2ClientSecret.SetValue('super-secret');
        ConnectionDetails.ActionNext.Invoke(); // -> Test Connection step
        ConnectionDetails.ActionNext.Invoke(); // -> Finish step (optional test skipped)
        ConnectionDetails.ActionFinish.Invoke();

        // [THEN] the setup holds the connection and a stored client secret
        MasterDataManagementSetup.Get();
        Assert.AreEqual('CONTOSO-PROD', MasterDataManagementSetup."Source Environment Name", 'Source environment not saved');
        // The request URL is constructed at runtime from the current tenant, ring host, and source environment name.
        SourceApiBaseUrl := LibraryMasterDataMgt.GetHttpTransportSourceApiBaseUrl();
        Assert.IsTrue(
            StrPos(SourceApiBaseUrl, '/v2.0/' + AzureADTenant.GetAadTenantId() + '/CONTOSO-PROD') > 0,
            'Source URL should embed the tenant id and source environment name');
        Assert.IsTrue(
            StrPos(LowerCase(SourceApiBaseUrl), 'https://api.businesscentral.dynamics') = 1,
            'Source URL should target the Business Central API host');
        Assert.AreEqual('CRONUS', MasterDataManagementSetup."Source Company Name", 'Source company not saved');
        Assert.AreEqual('11111111-2222-3333-4444-555555555555', MasterDataManagementSetup."Source OAuth Client Id", 'Source client id not saved');
        Assert.IsFalse(IsNullGuid(MasterDataManagementSetup."Source Client Secret Key"), 'Client secret should be stored');

        // Restore privacy state so this configuration test doesn't leak consent into later privacy-notice scenarios.
        LibraryMasterDataMgt.PrivacyNoticeResetApproval();
        CleanUp();
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerYes,ReopenedSetupPageShowsSameEnvHandler')]
    procedure ClearCrossEnvSetupRevertsToSameEnvironment()
    var
        MasterDataManagementSetup: Record "Master Data Management Setup";
        SetupPage: TestPage "Master Data Management Setup";
    begin
        // [FEATURE] [AI test 0.4]
        // [SCENARIO] Clear Cross-Environment Setup removes the source environment, company, client id, and the stored
        //            secret, reverting the setup to same-environment synchronization.
        Initialize();
        // [GIVEN] a configured cross-environment connection with a stored secret
        MasterDataManagementSetup.Get();
        MasterDataManagementSetup.Validate("Source Environment Name", 'CONTOSO-PROD');
        MasterDataManagementSetup."Source Company Name" := 'CRONUS';
        MasterDataManagementSetup."Source OAuth Client Id" := '11111111-2222-3333-4444-555555555555';
        MasterDataManagementSetup."Source Client Secret Key" := CreateGuid(); // simulate a stored secret key
        MasterDataManagementSetup.Modify(true);
        Assert.AreNotEqual('', MasterDataManagementSetup."Source Environment Name", 'Precondition: setup should be cross-environment');

        // [WHEN] the user runs Clear Cross-Environment Setup and confirms
        SetupPage.OpenEdit();
        SetupPage.ClearCrossEnvSetup.Invoke(); // reopens the setup page (trapped by ReopenedSetupPageShowsSameEnvHandler) and closes this instance

        // [THEN] every cross-environment field and the stored secret are cleared
        MasterDataManagementSetup.Get();
        Assert.AreEqual('', MasterDataManagementSetup."Source Environment Name", 'Source environment should be cleared');
        Assert.AreEqual('', MasterDataManagementSetup."Source Company Name", 'Source company should be cleared');
        Assert.AreEqual('', MasterDataManagementSetup."Source OAuth Client Id", 'Source client id should be cleared');
        Assert.IsTrue(IsNullGuid(MasterDataManagementSetup."Source Client Secret Key"), 'Secret key should be cleared'); // empty Source Environment Name (asserted above) means same-environment again

        CleanUp();
    end;

    [Test]
    procedure ClearCrossEnvSetupDisabledWhileSynchronizationEnabled()
    var
        MasterDataManagementSetup: Record "Master Data Management Setup";
        SetupPage: TestPage "Master Data Management Setup";
    begin
        // [FEATURE] [AI test 0.4]
        // [SCENARIO] Clear Cross-Environment Setup is disabled while synchronization is enabled, so the user must
        //            disable synchronization before the connection can be cleared.
        Initialize();
        // [GIVEN] a cross-environment setup with synchronization enabled
        MasterDataManagementSetup.Get();
        MasterDataManagementSetup.Validate("Source Environment Name", 'CONTOSO-PROD');
        MasterDataManagementSetup."Is Enabled" := true; // set directly to skip the enable side effects; the action's Enabled binding is what we assert
        MasterDataManagementSetup.Modify(false);

        // [THEN] the Clear Cross-Environment Setup action is disabled on the setup page
        SetupPage.OpenEdit();
        Assert.IsFalse(SetupPage.ClearCrossEnvSetup.Enabled(), 'Clear action should be disabled while synchronization is enabled');
        SetupPage.Close();

        // reset the enabled flag so it does not leak into later tests
        MasterDataManagementSetup.Get();
        MasterDataManagementSetup."Is Enabled" := false;
        MasterDataManagementSetup.Modify(false);
        CleanUp();
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerNo')]
    procedure EnvironmentCopyClearsSourceSecretAndDisablesCrossEnvSync()
    var
        MasterDataManagementSetup: Record "Master Data Management Setup";
        IntegrationTableMapping: Record "Integration Table Mapping";
        JobQueueEntry: Record "Job Queue Entry";
        PrivacyNotice: Codeunit "Privacy Notice";
        LibraryMasterDataMgt: Codeunit "Library - Master Data Mgt.";
        InProcessTransport: Codeunit "MDM In-Process Transport";
        EnvironmentTriggers: Codeunit "Environment Triggers";
        EmptyRecordId: RecordId;
        ConnectionDetails: TestPage "MDM Connection Details";
        SynchJobId: Guid;
        DetectorJobId: Guid;
    begin
        // [FEATURE] [Master Data Management] [Cross-Environment] [Security]
        // [SCENARIO] Copying an environment (e.g. production to sandbox) removes the stored source client secret and
        //            disables cross-environment synchronization, keeping the rest of the connection for re-entry.
        Initialize();
        PrivacyNotice.SetApprovalState(LibraryMasterDataMgt.PrivacyNoticeId(), "Privacy Notice Approval State"::Agreed);
        InProcessTransport.Activate(); // a reachable source, so Finish's connection check passes

        // [GIVEN] a cross-environment connection saved through the wizard, so the secret is really in Isolated Storage
        ConnectionDetails.OpenEdit();
        ConnectionDetails.ActionNext.Invoke();
        ConnectionDetails.SourceEnvironmentName.SetValue('CONTOSO-PROD');
        ConnectionDetails.SourceCompanyName.SetValue('CRONUS');
        ConnectionDetails.OAuth2ClientId.SetValue('11111111-2222-3333-4444-555555555555');
        ConnectionDetails.OAuth2ClientSecret.SetValue('super-secret');
        ConnectionDetails.ActionNext.Invoke();
        ConnectionDetails.ActionNext.Invoke();
        ConnectionDetails.ActionFinish.Invoke(); // declines "enable now" (ConfirmHandlerNo); enabled directly below

        // [GIVEN] synchronization is enabled
        MasterDataManagementSetup.Get();
        Assert.IsFalse(IsNullGuid(MasterDataManagementSetup."Source Client Secret Key"), 'Precondition: client secret should be stored');
        MasterDataManagementSetup."Is Enabled" := true; // set directly to skip the enable side effects; the cleanup is what we assert
        MasterDataManagementSetup.Modify(false);

        // [GIVEN] an active synchronization job and the change detector job. The synchronization job is non-recurring so
        //         that only the MDM cleanup (not the Base App's put-recurring-jobs-on-hold cleanup) can put it on hold.
        CreateMinimalCustomerMapping(IntegrationTableMapping);
        IntegrationTableMapping."Synch. Codeunit ID" := Codeunit::"Integration Master Data Synch.";
        IntegrationTableMapping.Modify();
        SynchJobId := InsertReadyJobQueueEntry(Codeunit::"Integration Synch. Job Runner", IntegrationTableMapping.RecordId(), false);
        DetectorJobId := InsertReadyJobQueueEntry(LibraryMasterDataMgt.ChangeDetectorCodeunitId(), EmptyRecordId, true);

        // [WHEN] the environment is copied from production to a sandbox
        EnvironmentTriggers.OnAfterCopyEnvironmentPerCompany(0, 'PRODUCTION', 1, 'SANDBOX');

        // [THEN] the secret key is cleared and synchronization is disabled
        MasterDataManagementSetup.Get();
        Assert.IsTrue(IsNullGuid(MasterDataManagementSetup."Source Client Secret Key"), 'Client secret should be removed on environment copy');
        Assert.IsFalse(MasterDataManagementSetup."Is Enabled", 'Cross-environment synchronization should be disabled on environment copy');
        // [THEN] background synchronization is stopped: the synchronization job is on hold and the change detector job is removed
        JobQueueEntry.Get(SynchJobId);
        Assert.AreEqual(JobQueueEntry.Status::"On Hold", JobQueueEntry.Status, 'Synchronization job should be on hold after environment copy');
        Assert.IsFalse(JobQueueEntry.Get(DetectorJobId), 'Change detector job should be removed on environment copy');
        // [THEN] the rest of the connection is kept, so an admin only re-enters the secret
        Assert.AreEqual('CONTOSO-PROD', MasterDataManagementSetup."Source Environment Name", 'Source environment should be kept');
        Assert.AreEqual('CRONUS', MasterDataManagementSetup."Source Company Name", 'Source company should be kept');
        Assert.AreEqual('11111111-2222-3333-4444-555555555555', MasterDataManagementSetup."Source OAuth Client Id", 'Source client id should be kept');

        if JobQueueEntry.Get(SynchJobId) then
            JobQueueEntry.Delete();
        LibraryMasterDataMgt.PrivacyNoticeResetApproval();
        CleanUp();
    end;

    [Test]
    procedure EnvironmentCopyKeepsSameEnvironmentSyncEnabled()
    var
        MasterDataManagementSetup: Record "Master Data Management Setup";
        EnvironmentTriggers: Codeunit "Environment Triggers";
    begin
        // [FEATURE] [Master Data Management] [Security]
        // [SCENARIO] Copying an environment leaves a same-environment setup (no stored credential) untouched.
        Initialize();
        // [GIVEN] an enabled same-environment setup
        MasterDataManagementSetup.Get();
        MasterDataManagementSetup."Is Enabled" := true; // set directly to skip the enable side effects
        MasterDataManagementSetup.Modify(false);

        // [WHEN] the environment is copied from production to a sandbox
        EnvironmentTriggers.OnAfterCopyEnvironmentPerCompany(0, 'PRODUCTION', 1, 'SANDBOX');

        // [THEN] synchronization stays enabled
        MasterDataManagementSetup.Get();
        Assert.IsTrue(MasterDataManagementSetup."Is Enabled", 'Same-environment synchronization should not be disabled on environment copy');

        MasterDataManagementSetup."Is Enabled" := false;
        MasterDataManagementSetup.Modify(false);
        CleanUp();
    end;

    [Test]
    procedure SourceClientCertificateIsStoredAndReplacesClientSecret()
    var
        MasterDataManagementSetup: Record "Master Data Management Setup";
        LibraryMasterDataMgt: Codeunit "Library - Master Data Mgt.";
        ClientSecretKey: Guid;
    begin
        // [FEATURE] [Master Data Management] [Cross-Environment] [Certificate]
        // [SCENARIO] Storing a client certificate keeps the certificate and its password in Isolated Storage, records the
        //            thumbprint and expiration date, and removes a previously stored client secret.
        Initialize();
        // [GIVEN] a cross-environment connection that authenticates with a client secret
        SetCrossEnvConnectionDetails();
        LibraryMasterDataMgt.SetSourceClientSecret(SecretStrSubstNo('super-secret'));
        MasterDataManagementSetup.Get();
        ClientSecretKey := MasterDataManagementSetup."Source Client Secret Key";
        Assert.IsTrue(LibraryMasterDataMgt.IsSourceCredentialStored(ClientSecretKey), 'Precondition: client secret should be stored');

        // [WHEN] a password-protected certificate with a private key is stored
        LibraryMasterDataMgt.SetSourceClientCertificate(GetTestCertificateBase64(), GetTestCertificatePassword());

        // [THEN] the certificate and password are stored, the client secret is removed, and the connection is configured
        MasterDataManagementSetup.Get();
        Assert.IsTrue(LibraryMasterDataMgt.IsSourceCredentialStored(MasterDataManagementSetup."Source Client Certificate Key"), 'Certificate should be stored');
        Assert.IsTrue(LibraryMasterDataMgt.IsSourceCredentialStored(MasterDataManagementSetup."Source Cert. Password Key"), 'Certificate password should be stored');
        Assert.IsTrue(IsNullGuid(MasterDataManagementSetup."Source Client Secret Key"), 'Client secret key should be cleared when a certificate is stored');
        Assert.IsFalse(LibraryMasterDataMgt.IsSourceCredentialStored(ClientSecretKey), 'Client secret should be removed from Isolated Storage when a certificate is stored');
        Assert.AreEqual(GetTestCertificateThumbprint(), MasterDataManagementSetup."Source Cert. Thumbprint", 'Certificate thumbprint not saved');
        Assert.IsTrue(MasterDataManagementSetup."Source Cert. Expiration Date" > CurrentDateTime(), 'Certificate expiration date not saved');
        Assert.IsTrue(LibraryMasterDataMgt.UsesSourceClientCertificate(), 'Connection should authenticate with the certificate');
        Assert.IsTrue(LibraryMasterDataMgt.IsCrossEnvConnectionConfigured(), 'A certificate should complete the cross-environment connection');

        CleanUp();
    end;

    [Test]
    procedure DeletingSetupRemovesStoredSourceCredentials()
    var
        MasterDataManagementSetup: Record "Master Data Management Setup";
        LibraryMasterDataMgt: Codeunit "Library - Master Data Mgt.";
        ClientSecretKey: Guid;
        CertificateKey: Guid;
        CertificatePasswordKey: Guid;
    begin
        // [FEATURE] [Master Data Management] [Cross-Environment] [Security]
        // [SCENARIO] Deleting the setup removes the stored client secret, certificate, and certificate password from
        //            Isolated Storage, so no credential is left behind without a record that references it.
        Initialize();
        // [GIVEN] a client secret that a certificate later replaces, and the resulting certificate connection
        SetCrossEnvConnectionDetails();
        LibraryMasterDataMgt.SetSourceClientSecret(SecretStrSubstNo('super-secret'));
        LibraryMasterDataMgt.SetSourceClientCertificate(GetTestCertificateBase64(), GetTestCertificatePassword());
        MasterDataManagementSetup.Get();
        CertificateKey := MasterDataManagementSetup."Source Client Certificate Key";
        CertificatePasswordKey := MasterDataManagementSetup."Source Cert. Password Key";
        Assert.IsTrue(LibraryMasterDataMgt.IsSourceCredentialStored(CertificateKey), 'Precondition: certificate should be stored');
        Assert.IsTrue(LibraryMasterDataMgt.IsSourceCredentialStored(CertificatePasswordKey), 'Precondition: certificate password should be stored');

        // [WHEN] the setup is deleted
        MasterDataManagementSetup.Delete(true);

        // [THEN] the certificate and its password are removed from Isolated Storage
        Assert.IsFalse(LibraryMasterDataMgt.IsSourceCredentialStored(CertificateKey), 'Certificate should be removed from Isolated Storage when the setup is deleted');
        Assert.IsFalse(LibraryMasterDataMgt.IsSourceCredentialStored(CertificatePasswordKey), 'Certificate password should be removed from Isolated Storage when the setup is deleted');

        // [GIVEN] a new setup that authenticates with a client secret
        MasterDataManagementSetup.Init();
        MasterDataManagementSetup.Insert(true);
        SetCrossEnvConnectionDetails();
        LibraryMasterDataMgt.SetSourceClientSecret(SecretStrSubstNo('super-secret'));
        MasterDataManagementSetup.Get();
        ClientSecretKey := MasterDataManagementSetup."Source Client Secret Key";
        Assert.IsTrue(LibraryMasterDataMgt.IsSourceCredentialStored(ClientSecretKey), 'Precondition: client secret should be stored');

        // [WHEN] the setup is deleted
        MasterDataManagementSetup.Delete(true);

        // [THEN] the client secret is removed from Isolated Storage
        Assert.IsFalse(LibraryMasterDataMgt.IsSourceCredentialStored(ClientSecretKey), 'Client secret should be removed from Isolated Storage when the setup is deleted');

        // Recreate the setup that the other tests and CleanUp expect.
        MasterDataManagementSetup.Init();
        MasterDataManagementSetup.Insert(true);
        CleanUp();
    end;

    [Test]
    procedure SourceClientSecretReplacesClientCertificate()
    var
        MasterDataManagementSetup: Record "Master Data Management Setup";
        LibraryMasterDataMgt: Codeunit "Library - Master Data Mgt.";
        CertificateKey: Guid;
        CertificatePasswordKey: Guid;
    begin
        // [FEATURE] [Master Data Management] [Cross-Environment] [Certificate]
        // [SCENARIO] Storing a client secret removes a previously stored certificate, its password, and its details.
        Initialize();
        // [GIVEN] a cross-environment connection that authenticates with a certificate
        SetCrossEnvConnectionDetails();
        LibraryMasterDataMgt.SetSourceClientCertificate(GetTestCertificateBase64(), GetTestCertificatePassword());
        MasterDataManagementSetup.Get();
        CertificateKey := MasterDataManagementSetup."Source Client Certificate Key";
        CertificatePasswordKey := MasterDataManagementSetup."Source Cert. Password Key";
        Assert.IsTrue(LibraryMasterDataMgt.IsSourcePublicCertificateStored(CertificateKey), 'Precondition: the public part of the certificate should be stored');

        // [WHEN] a client secret is stored
        LibraryMasterDataMgt.SetSourceClientSecret(SecretStrSubstNo('super-secret'));

        // [THEN] the certificate is removed and the connection authenticates with the client secret
        MasterDataManagementSetup.Get();
        Assert.IsTrue(LibraryMasterDataMgt.IsSourceCredentialStored(MasterDataManagementSetup."Source Client Secret Key"), 'Client secret should be stored');
        Assert.IsTrue(IsNullGuid(MasterDataManagementSetup."Source Client Certificate Key"), 'Certificate key should be cleared when a client secret is stored');
        Assert.IsTrue(IsNullGuid(MasterDataManagementSetup."Source Cert. Password Key"), 'Certificate password key should be cleared when a client secret is stored');
        Assert.IsFalse(LibraryMasterDataMgt.IsSourceCredentialStored(CertificateKey), 'Certificate should be removed from Isolated Storage when a client secret is stored');
        Assert.IsFalse(LibraryMasterDataMgt.IsSourceCredentialStored(CertificatePasswordKey), 'Certificate password should be removed from Isolated Storage when a client secret is stored');
        Assert.AreEqual('', MasterDataManagementSetup."Source Cert. Thumbprint", 'Certificate thumbprint should be cleared');
        Assert.AreEqual(0DT, MasterDataManagementSetup."Source Cert. Expiration Date", 'Certificate expiration date should be cleared');
        Assert.AreEqual('', LibraryMasterDataMgt.GetSourcePublicCertificate(), 'The public part of the certificate should be removed when a client secret is stored');
        Assert.IsFalse(LibraryMasterDataMgt.IsSourcePublicCertificateStored(CertificateKey), 'The public part of the certificate should be removed from Isolated Storage when a client secret is stored');
        Assert.IsFalse(LibraryMasterDataMgt.UsesSourceClientCertificate(), 'Connection should authenticate with the client secret');
        Assert.IsTrue(LibraryMasterDataMgt.IsCrossEnvConnectionConfigured(), 'A client secret should complete the cross-environment connection');

        CleanUp();
    end;

    [Test]
    procedure SourceClientCertificateWithWrongPasswordIsRejected()
    var
        LibraryMasterDataMgt: Codeunit "Library - Master Data Mgt.";
    begin
        // [FEATURE] [Master Data Management] [Cross-Environment] [Certificate]
        // [SCENARIO] A certificate that cannot be read with the given password is not stored.
        Initialize();
        SetCrossEnvConnectionDetails();

        // [WHEN] the certificate is stored with a wrong password
        asserterror LibraryMasterDataMgt.SetSourceClientCertificate(GetTestCertificateBase64(), SecretStrSubstNo('wrong-password'));

        // [THEN] an actionable error is raised and no credential is stored
        Assert.ExpectedError('The certificate could not be read');
        Assert.IsFalse(LibraryMasterDataMgt.UsesSourceClientCertificate(), 'A certificate that cannot be read should not be stored');

        CleanUp();
    end;

    [Test]
    procedure SourceClientCertificateWithoutPasswordIsRejected()
    var
        LibraryMasterDataMgt: Codeunit "Library - Master Data Mgt.";
        NoPassword: SecretText;
    begin
        // [FEATURE] [Master Data Management] [Cross-Environment] [Certificate]
        // [SCENARIO] A password-protected certificate cannot be stored without its password.
        Initialize();
        SetCrossEnvConnectionDetails();

        // [WHEN] the password-protected certificate is stored with an empty password
        asserterror LibraryMasterDataMgt.SetSourceClientCertificate(GetTestCertificateBase64(), NoPassword);

        // [THEN] an actionable error is raised and no credential is stored
        Assert.ExpectedError('The certificate could not be read');
        Assert.IsFalse(LibraryMasterDataMgt.UsesSourceClientCertificate(), 'A password-protected certificate should not be stored without its password');

        CleanUp();
    end;

    [Test]
    procedure SourceClientCertificateWithoutPrivateKeyIsRejected()
    var
        LibraryMasterDataMgt: Codeunit "Library - Master Data Mgt.";
    begin
        // [FEATURE] [Master Data Management] [Cross-Environment] [Certificate]
        // [SCENARIO] A certificate without the private key cannot sign the token request, so it is not stored.
        Initialize();
        SetCrossEnvConnectionDetails();

        // [WHEN] the public part of the certificate (no private key) is stored
        asserterror LibraryMasterDataMgt.SetSourceClientCertificate(GetTestPublicCertificateBase64(), SecretStrSubstNo(''));

        // [THEN] an actionable error is raised and no credential is stored
        Assert.ExpectedError('The certificate does not contain a private key');
        Assert.IsFalse(LibraryMasterDataMgt.UsesSourceClientCertificate(), 'A certificate without a private key should not be stored');

        CleanUp();
    end;

    [Test]
    procedure SourceClientCertificateExpiredIsRejected()
    var
        LibraryMasterDataMgt: Codeunit "Library - Master Data Mgt.";
    begin
        // [FEATURE] [Master Data Management] [Cross-Environment] [Certificate]
        // [SCENARIO] An expired certificate is not stored.
        Initialize();
        SetCrossEnvConnectionDetails();

        // [WHEN] an expired certificate is stored
        asserterror LibraryMasterDataMgt.SetSourceClientCertificate(GetTestExpiredCertificateBase64(), GetTestCertificatePassword());

        // [THEN] an actionable error is raised and no credential is stored
        Assert.ExpectedError('The certificate expired on');
        Assert.IsFalse(LibraryMasterDataMgt.UsesSourceClientCertificate(), 'An expired certificate should not be stored');

        CleanUp();
    end;

    [Test]
    procedure ConnectionDetailsWizardRequiresCertificateWhenCertificateSelected()
    var
        PrivacyNotice: Codeunit "Privacy Notice";
        LibraryMasterDataMgt: Codeunit "Library - Master Data Mgt.";
        ConnectionDetails: TestPage "MDM Connection Details";
    begin
        // [FEATURE] [Master Data Management] [Cross-Environment] [Certificate]
        // [SCENARIO] Choosing certificate authentication in the wizard replaces the client secret field with the
        //            certificate fields, and the wizard cannot continue until a certificate is provided.
        Initialize();
        PrivacyNotice.SetApprovalState(LibraryMasterDataMgt.PrivacyNoticeId(), "Privacy Notice Approval State"::Agreed);

        // [GIVEN] the connection step with the source environment, company, and client ID filled in
        ConnectionDetails.OpenEdit();
        ConnectionDetails.ActionNext.Invoke();
        ConnectionDetails.SourceEnvironmentName.SetValue('CONTOSO-PROD');
        ConnectionDetails.SourceCompanyName.SetValue('CRONUS');
        ConnectionDetails.OAuth2ClientId.SetValue('11111111-2222-3333-4444-555555555555');

        // [WHEN] certificate authentication is chosen
        ConnectionDetails.AuthenticationType.SetValue('Certificate');

        // [THEN] the certificate fields replace the client secret, and Next stays disabled without a certificate
        Assert.IsFalse(ConnectionDetails.OAuth2ClientSecret.Visible(), 'Client secret should be hidden for certificate authentication');
        Assert.IsTrue(ConnectionDetails.ClientCertificate.Visible(), 'Certificate should be shown for certificate authentication');
        Assert.IsTrue(ConnectionDetails.CertificatePassword.Visible(), 'Certificate password should be shown for certificate authentication');
        Assert.IsFalse(ConnectionDetails.ActionNext.Enabled(), 'Next should be disabled until a certificate is uploaded');

        // [WHEN] the user switches back to client secret authentication and enters a secret
        ConnectionDetails.AuthenticationType.SetValue('Client Secret');
        ConnectionDetails.OAuth2ClientSecret.SetValue('super-secret');

        // [THEN] the certificate fields are hidden and Next is enabled
        Assert.IsFalse(ConnectionDetails.ClientCertificate.Visible(), 'Certificate should be hidden for client secret authentication');
        Assert.IsTrue(ConnectionDetails.ActionNext.Enabled(), 'Next should be enabled once the client secret is entered');
        ConnectionDetails.Close();

        LibraryMasterDataMgt.PrivacyNoticeResetApproval();
        CleanUp();
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerNo')]
    procedure ConnectionDetailsWizardKeepsStoredCertificate()
    var
        MasterDataManagementSetup: Record "Master Data Management Setup";
        PrivacyNotice: Codeunit "Privacy Notice";
        LibraryMasterDataMgt: Codeunit "Library - Master Data Mgt.";
        InProcessTransport: Codeunit "MDM In-Process Transport";
        ConnectionDetails: TestPage "MDM Connection Details";
    begin
        // [FEATURE] [Master Data Management] [Cross-Environment] [Certificate]
        // [SCENARIO] Reopening the wizard for a connection that uses a certificate shows the stored certificate details
        //            and lets the user finish without uploading the certificate again.
        Initialize();
        PrivacyNotice.SetApprovalState(LibraryMasterDataMgt.PrivacyNoticeId(), "Privacy Notice Approval State"::Agreed);
        InProcessTransport.Activate(); // a reachable source, so Finish's connection check passes
        // [GIVEN] a cross-environment connection that authenticates with a certificate
        SetCrossEnvConnectionDetails();
        LibraryMasterDataMgt.SetSourceClientCertificate(GetTestCertificateBase64(), GetTestCertificatePassword());

        // [WHEN] the wizard is opened and the connection step is shown
        ConnectionDetails.OpenEdit();
        ConnectionDetails.ActionNext.Invoke();

        // [THEN] certificate authentication and the stored certificate's thumbprint are shown, and Next is enabled
        Assert.AreEqual('Certificate', ConnectionDetails.AuthenticationType.Value(), 'Certificate authentication should be selected');
        Assert.AreEqual(GetTestCertificateThumbprint(), ConnectionDetails.CertificateThumbprint.Value(), 'Stored certificate thumbprint should be shown');
        Assert.IsTrue(ConnectionDetails.ActionNext.Enabled(), 'Next should be enabled with a stored certificate');

        // [WHEN] the wizard is finished without uploading a new certificate
        ConnectionDetails.ActionNext.Invoke();
        ConnectionDetails.ActionNext.Invoke();
        ConnectionDetails.ActionFinish.Invoke();

        // [THEN] the stored certificate is kept
        MasterDataManagementSetup.Get();
        Assert.IsFalse(IsNullGuid(MasterDataManagementSetup."Source Client Certificate Key"), 'Stored certificate should be kept');
        Assert.AreEqual(GetTestCertificateThumbprint(), MasterDataManagementSetup."Source Cert. Thumbprint", 'Stored certificate thumbprint should be kept');

        LibraryMasterDataMgt.PrivacyNoticeResetApproval();
        CleanUp();
    end;

    [Test]
    [HandlerFunctions('ConnectionTestedMessageHandler')]
    procedure ConnectionDetailsWizardRequiresNewCertificateAfterSecretReplacesIt()
    var
        PrivacyNotice: Codeunit "Privacy Notice";
        LibraryMasterDataMgt: Codeunit "Library - Master Data Mgt.";
        InProcessTransport: Codeunit "MDM In-Process Transport";
        ConnectionDetails: TestPage "MDM Connection Details";
    begin
        // [FEATURE] [Master Data Management] [Cross-Environment] [Certificate]
        // [SCENARIO] After the wizard saves a client secret in place of a stored certificate, switching back to certificate
        //            authentication no longer shows the deleted certificate and requires a new one before Next.
        Initialize();
        PrivacyNotice.SetApprovalState(LibraryMasterDataMgt.PrivacyNoticeId(), "Privacy Notice Approval State"::Agreed);
        InProcessTransport.Activate();
        // [GIVEN] a cross-environment connection that authenticates with a certificate
        SetCrossEnvConnectionDetails();
        LibraryMasterDataMgt.SetSourceClientCertificate(GetTestCertificateBase64(), GetTestCertificatePassword());

        // [GIVEN] in the wizard, the user switches to client secret authentication and tests the connection, which saves the secret
        ConnectionDetails.OpenEdit();
        ConnectionDetails.ActionNext.Invoke();
        ConnectionDetails.AuthenticationType.SetValue('Client Secret');
        ConnectionDetails.OAuth2ClientSecret.SetValue('super-secret');
        ConnectionDetails.ActionNext.Invoke();
        ConnectionDetails.TestConnection.Invoke();
        Assert.IsFalse(LibraryMasterDataMgt.UsesSourceClientCertificate(), 'Precondition: the client secret should replace the stored certificate');

        // [WHEN] the user goes back and switches to certificate authentication again
        ConnectionDetails.ActionBack.Invoke();
        ConnectionDetails.AuthenticationType.SetValue('Certificate');

        // [THEN] the deleted certificate is no longer shown and Next stays disabled until a new certificate is uploaded
        Assert.IsFalse(ConnectionDetails.CertificateThumbprint.Visible(), 'The thumbprint of the replaced certificate should no longer be shown');
        Assert.IsFalse(ConnectionDetails.ActionNext.Enabled(), 'Next should be disabled until a new certificate is uploaded');
        ConnectionDetails.Close();

        InProcessTransport.Deactivate();
        LibraryMasterDataMgt.PrivacyNoticeResetApproval();
        CleanUp();
    end;

    [Test]
    procedure SourceClientCertificateNotPasswordProtectedIsRejected()
    var
        LibraryMasterDataMgt: Codeunit "Library - Master Data Mgt.";
        NoPassword: SecretText;
    begin
        // [FEATURE] [Master Data Management] [Cross-Environment] [Certificate]
        // [SCENARIO] A certificate file whose private key can be read without a password is not stored, because Isolated
        //            Storage would then keep the private key unencrypted.
        Initialize();
        SetCrossEnvConnectionDetails();

        // [WHEN] a certificate that is not password protected is stored
        asserterror LibraryMasterDataMgt.SetSourceClientCertificate(CreateCertificateWithoutPassword(), NoPassword);

        // [THEN] an actionable error is raised and no credential is stored
        Assert.ExpectedError('The certificate file is not password protected');
        Assert.IsFalse(LibraryMasterDataMgt.UsesSourceClientCertificate(), 'A certificate that is not password protected should not be stored');

        CleanUp();
    end;

    [Test]
    procedure SourceClientCertificateNotPasswordProtectedIsRejectedWithAnyPassword()
    var
        LibraryMasterDataMgt: Codeunit "Library - Master Data Mgt.";
    begin
        // [FEATURE] [Master Data Management] [Cross-Environment] [Certificate]
        // [SCENARIO] Entering a password for a certificate file that is not password protected doesn't protect its private
        //            key, so the file is still rejected.
        Initialize();
        SetCrossEnvConnectionDetails();

        // [WHEN] a certificate that is not password protected is stored with a password
        asserterror LibraryMasterDataMgt.SetSourceClientCertificate(CreateCertificateWithoutPassword(), SecretStrSubstNo('any-password'));

        // [THEN] an actionable error is raised and no credential is stored
        Assert.ExpectedError('The certificate file is not password protected');
        Assert.IsFalse(LibraryMasterDataMgt.UsesSourceClientCertificate(), 'A certificate that is not password protected should not be stored');

        CleanUp();
    end;

    [Test]
    procedure CreatedSourceClientCertificateIsPasswordProtectedAndStored()
    var
        MasterDataManagementSetup: Record "Master Data Management Setup";
        LibraryMasterDataMgt: Codeunit "Library - Master Data Mgt.";
        CertificateBase64: Text;
        CertificatePassword: SecretText;
        PublicCertificateBase64: Text;
        Thumbprint: Text;
    begin
        // [FEATURE] [Master Data Management] [Cross-Environment] [Certificate]
        // [SCENARIO] A certificate that Business Central creates is password protected, valid for one year, and can be
        //            stored; its public part is kept so it can be downloaded again.
        Initialize();
        SetCrossEnvConnectionDetails();

        // [WHEN] a certificate is created
        LibraryMasterDataMgt.CreateSourceClientCertificate(CertificateBase64, CertificatePassword, PublicCertificateBase64, Thumbprint);

        // [THEN] its private key cannot be read without the generated password
        Assert.AreNotEqual('', Thumbprint, 'The created certificate should have a thumbprint');
        Assert.AreNotEqual('', PublicCertificateBase64, 'The public part of the created certificate should be returned');
        Assert.IsFalse(TryReadPrivateKeyWithoutPassword(CertificateBase64), 'The created certificate should be password protected');

        // [WHEN] the created certificate is stored
        LibraryMasterDataMgt.SetSourceClientCertificate(CertificateBase64, CertificatePassword);

        // [THEN] the certificate, its password, thumbprint, one-year expiration date, and public part are stored
        MasterDataManagementSetup.Get();
        Assert.IsTrue(LibraryMasterDataMgt.IsSourceCredentialStored(MasterDataManagementSetup."Source Client Certificate Key"), 'Certificate should be stored');
        Assert.IsTrue(LibraryMasterDataMgt.IsSourceCredentialStored(MasterDataManagementSetup."Source Cert. Password Key"), 'Certificate password should be stored');
        Assert.AreEqual(Thumbprint, MasterDataManagementSetup."Source Cert. Thumbprint", 'Certificate thumbprint not saved');
        Assert.IsTrue(DT2Date(MasterDataManagementSetup."Source Cert. Expiration Date") >= CalcDate('<+1Y-2D>', Today()), 'The created certificate should be valid for one year');
        Assert.IsTrue(DT2Date(MasterDataManagementSetup."Source Cert. Expiration Date") <= CalcDate('<+1Y+1D>', Today()), 'The created certificate should be valid for one year');
        Assert.AreEqual(PublicCertificateBase64, LibraryMasterDataMgt.GetSourcePublicCertificate(), 'The public part of the certificate should be stored');

        CleanUp();
    end;

    [Test]
    [HandlerFunctions('CertificateCreatedMessageHandler,ConfirmHandlerNo')]
    procedure ConnectionDetailsWizardCreatesCertificate()
    var
        MasterDataManagementSetup: Record "Master Data Management Setup";
        PrivacyNotice: Codeunit "Privacy Notice";
        LibraryMasterDataMgt: Codeunit "Library - Master Data Mgt.";
        InProcessTransport: Codeunit "MDM In-Process Transport";
        TestConfig: Codeunit "MDM Test Paging Config";
        ConnectionDetails: TestPage "MDM Connection Details";
        Thumbprint: Text;
    begin
        // [FEATURE] [Master Data Management] [Cross-Environment] [Certificate]
        // [SCENARIO] The wizard creates a certificate, downloads only its public part, and stores the certificate on Finish.
        Initialize();
        PrivacyNotice.SetApprovalState(LibraryMasterDataMgt.PrivacyNoticeId(), "Privacy Notice Approval State"::Agreed);
        InProcessTransport.Activate(); // a reachable source, so Finish's connection check passes
        TestConfig.SetRecommendCertificate(false);
        TestConfig.CaptureDownloads();

        // [GIVEN] the connection step with certificate authentication chosen
        ConnectionDetails.OpenEdit();
        ConnectionDetails.ActionNext.Invoke();
        ConnectionDetails.SourceEnvironmentName.SetValue('CONTOSO-PROD');
        ConnectionDetails.SourceCompanyName.SetValue('CRONUS');
        ConnectionDetails.OAuth2ClientId.SetValue('11111111-2222-3333-4444-555555555555');
        ConnectionDetails.AuthenticationType.SetValue('Certificate');

        // [WHEN] the user lets Business Central create a certificate
        ConnectionDetails.CreateCertificate.Drilldown();

        // [THEN] the certificate is shown without a password, its public part is downloaded, and Next is enabled
        Thumbprint := ConnectionDetails.CertificateThumbprint.Value();
        Assert.AreNotEqual('', Thumbprint, 'The thumbprint of the created certificate should be shown');
        Assert.IsFalse(ConnectionDetails.CertificatePassword.Visible(), 'The generated password should not be shown');
        Assert.IsTrue(ConnectionDetails.DownloadPublicCertificate.Visible(), 'The public certificate should be available for download');
        Assert.AreEqual(1, TestConfig.GetDownloadCount(), 'The public certificate should be downloaded once');
        Assert.IsTrue(StrPos(TestConfig.GetDownloadedFileName(), Thumbprint) > 0, 'The downloaded file should be named after the thumbprint');
        Assert.AreEqual(Thumbprint, GetPublicCertificateThumbprint(TestConfig.GetDownloadedPublicCertificate()), 'The downloaded file should be the public part of the created certificate');
        Assert.IsTrue(ConnectionDetails.ActionNext.Enabled(), 'Next should be enabled with a created certificate');

        // [WHEN] the wizard is finished
        ConnectionDetails.ActionNext.Invoke();
        ConnectionDetails.ActionNext.Invoke();
        ConnectionDetails.ActionFinish.Invoke();

        // [THEN] the created certificate and its public part are stored
        MasterDataManagementSetup.Get();
        Assert.IsTrue(LibraryMasterDataMgt.UsesSourceClientCertificate(), 'The created certificate should be stored');
        Assert.AreEqual(Thumbprint, MasterDataManagementSetup."Source Cert. Thumbprint", 'The thumbprint of the created certificate should be stored');
        Assert.AreEqual(TestConfig.GetDownloadedPublicCertificate(), LibraryMasterDataMgt.GetSourcePublicCertificate(), 'The public part of the created certificate should be stored');

        LibraryMasterDataMgt.PrivacyNoticeResetApproval();
        CleanUp();
    end;

    [Test]
    [HandlerFunctions('AcceptCertificateRecommendationConfirmHandler,CertificateCreatedMessageHandler')]
    procedure ConnectionDetailsWizardInProductionReplacesClientSecretWithCreatedCertificate()
    var
        MasterDataManagementSetup: Record "Master Data Management Setup";
        PrivacyNotice: Codeunit "Privacy Notice";
        LibraryMasterDataMgt: Codeunit "Library - Master Data Mgt.";
        InProcessTransport: Codeunit "MDM In-Process Transport";
        TestConfig: Codeunit "MDM Test Paging Config";
        ConnectionDetails: TestPage "MDM Connection Details";
        Thumbprint: Text;
    begin
        // [FEATURE] [Master Data Management] [Cross-Environment] [Certificate]
        // [SCENARIO] In production, continuing with a client secret recommends a certificate. Accepting creates one in place
        //            of the client secret, which is never saved.
        Initialize();
        Clear(ConfirmQuestions);
        PrivacyNotice.SetApprovalState(LibraryMasterDataMgt.PrivacyNoticeId(), "Privacy Notice Approval State"::Agreed);
        InProcessTransport.Activate(); // a reachable source, so Finish's connection check passes
        TestConfig.SetRecommendCertificate(true);
        TestConfig.CaptureDownloads();

        // [GIVEN] the connection step with a client secret entered
        ConnectionDetails.OpenEdit();
        ConnectionDetails.ActionNext.Invoke();
        ConnectionDetails.SourceEnvironmentName.SetValue('CONTOSO-PROD');
        ConnectionDetails.SourceCompanyName.SetValue('CRONUS');
        ConnectionDetails.OAuth2ClientId.SetValue('11111111-2222-3333-4444-555555555555');
        ConnectionDetails.OAuth2ClientSecret.SetValue('super-secret');

        // [WHEN] the user chooses Next and accepts the certificate recommendation
        ConnectionDetails.ActionNext.Invoke();

        // [THEN] the wizard stays on the connection step with a created certificate in place of the client secret
        Assert.IsTrue(StrPos(ConfirmQuestions.Get(1), 'Microsoft recommends using a certificate in production environments') = 1, 'Unexpected question: ' + ConfirmQuestions.Get(1));
        Assert.AreEqual('Certificate', ConnectionDetails.AuthenticationType.Value(), 'Certificate authentication should be selected');
        Assert.IsTrue(ConnectionDetails.ClientCertificate.Visible(), 'The wizard should stay on the connection step to show the certificate');
        Assert.IsFalse(ConnectionDetails.OAuth2ClientSecret.Visible(), 'The client secret should be replaced by the certificate');
        Thumbprint := ConnectionDetails.CertificateThumbprint.Value();
        Assert.AreNotEqual('', Thumbprint, 'The thumbprint of the created certificate should be shown');
        Assert.AreEqual(1, TestConfig.GetDownloadCount(), 'The public certificate should be downloaded');

        // [WHEN] the wizard is finished
        ConnectionDetails.ActionNext.Invoke();
        ConnectionDetails.ActionNext.Invoke();
        ConnectionDetails.ActionFinish.Invoke();

        // [THEN] the created certificate is stored and the client secret is not
        MasterDataManagementSetup.Get();
        Assert.IsTrue(LibraryMasterDataMgt.UsesSourceClientCertificate(), 'The created certificate should be stored');
        Assert.AreEqual(Thumbprint, MasterDataManagementSetup."Source Cert. Thumbprint", 'The thumbprint of the created certificate should be stored');
        Assert.IsTrue(IsNullGuid(MasterDataManagementSetup."Source Client Secret Key"), 'The client secret should not be stored');

        LibraryMasterDataMgt.PrivacyNoticeResetApproval();
        CleanUp();
    end;

    [Test]
    [HandlerFunctions('RecordingConfirmHandlerNo')]
    procedure ConnectionDetailsWizardInProductionKeepsClientSecretWhenCertificateDeclined()
    var
        MasterDataManagementSetup: Record "Master Data Management Setup";
        PrivacyNotice: Codeunit "Privacy Notice";
        LibraryMasterDataMgt: Codeunit "Library - Master Data Mgt.";
        InProcessTransport: Codeunit "MDM In-Process Transport";
        TestConfig: Codeunit "MDM Test Paging Config";
        ConnectionDetails: TestPage "MDM Connection Details";
    begin
        // [FEATURE] [Master Data Management] [Cross-Environment] [Certificate]
        // [SCENARIO] In production, declining the certificate recommendation continues with the client secret.
        Initialize();
        Clear(ConfirmQuestions);
        PrivacyNotice.SetApprovalState(LibraryMasterDataMgt.PrivacyNoticeId(), "Privacy Notice Approval State"::Agreed);
        InProcessTransport.Activate(); // a reachable source, so Finish's connection check passes
        TestConfig.SetRecommendCertificate(true);
        TestConfig.CaptureDownloads();

        // [GIVEN] the connection step with a client secret entered
        ConnectionDetails.OpenEdit();
        ConnectionDetails.ActionNext.Invoke();
        ConnectionDetails.SourceEnvironmentName.SetValue('CONTOSO-PROD');
        ConnectionDetails.SourceCompanyName.SetValue('CRONUS');
        ConnectionDetails.OAuth2ClientId.SetValue('11111111-2222-3333-4444-555555555555');
        ConnectionDetails.OAuth2ClientSecret.SetValue('super-secret');

        // [WHEN] the user chooses Next and declines the certificate recommendation
        ConnectionDetails.ActionNext.Invoke();

        // [THEN] the wizard continues to the connection test without creating a certificate
        Assert.IsTrue(StrPos(ConfirmQuestions.Get(1), 'Microsoft recommends using a certificate in production environments') = 1, 'Unexpected question: ' + ConfirmQuestions.Get(1));
        Assert.IsTrue(ConnectionDetails.TestConnection.Visible(), 'The wizard should continue to the connection test');
        Assert.AreEqual(0, TestConfig.GetDownloadCount(), 'No certificate should be created');

        // [WHEN] the wizard is finished
        ConnectionDetails.ActionNext.Invoke();
        ConnectionDetails.ActionFinish.Invoke();

        // [THEN] the client secret is stored
        MasterDataManagementSetup.Get();
        Assert.IsFalse(IsNullGuid(MasterDataManagementSetup."Source Client Secret Key"), 'The client secret should be stored');
        Assert.IsFalse(LibraryMasterDataMgt.UsesSourceClientCertificate(), 'No certificate should be stored');

        LibraryMasterDataMgt.PrivacyNoticeResetApproval();
        CleanUp();
    end;

    [Test]
    procedure ConnectionDetailsWizardOutsideProductionDoesNotRecommendCertificate()
    var
        PrivacyNotice: Codeunit "Privacy Notice";
        LibraryMasterDataMgt: Codeunit "Library - Master Data Mgt.";
        TestConfig: Codeunit "MDM Test Paging Config";
        ConnectionDetails: TestPage "MDM Connection Details";
    begin
        // [FEATURE] [Master Data Management] [Cross-Environment] [Certificate]
        // [SCENARIO] Outside production, a client secret is used without recommending a certificate. The test has no
        //            confirm handler, so a recommendation would fail it.
        Initialize();
        PrivacyNotice.SetApprovalState(LibraryMasterDataMgt.PrivacyNoticeId(), "Privacy Notice Approval State"::Agreed);
        TestConfig.SetRecommendCertificate(false);

        // [GIVEN] the connection step with a client secret entered
        ConnectionDetails.OpenEdit();
        ConnectionDetails.ActionNext.Invoke();
        ConnectionDetails.SourceEnvironmentName.SetValue('CONTOSO-PROD');
        ConnectionDetails.SourceCompanyName.SetValue('CRONUS');
        ConnectionDetails.OAuth2ClientId.SetValue('11111111-2222-3333-4444-555555555555');
        ConnectionDetails.OAuth2ClientSecret.SetValue('super-secret');

        // [WHEN] the user chooses Next
        ConnectionDetails.ActionNext.Invoke();

        // [THEN] the wizard continues to the connection test without a question
        Assert.IsTrue(ConnectionDetails.TestConnection.Visible(), 'The wizard should continue to the connection test');
        ConnectionDetails.Close();

        LibraryMasterDataMgt.PrivacyNoticeResetApproval();
        CleanUp();
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerYes')]
    procedure SetupPageDownloadsPublicCertificate()
    var
        MasterDataManagementSetup: Record "Master Data Management Setup";
        LibraryMasterDataMgt: Codeunit "Library - Master Data Mgt.";
        TestConfig: Codeunit "MDM Test Paging Config";
        SetupPage: TestPage "Master Data Management Setup";
    begin
        // [FEATURE] [Master Data Management] [Cross-Environment] [Certificate]
        // [SCENARIO] The setup page downloads the public part of the stored certificate for the app registration.
        Initialize();
        TestConfig.CaptureDownloads();
        // [GIVEN] a cross-environment connection that authenticates with a certificate
        SetCrossEnvConnectionDetails();
        LibraryMasterDataMgt.SetSourceClientCertificate(GetTestCertificateBase64(), GetTestCertificatePassword());
        MasterDataManagementSetup.Get();

        // [WHEN] the user downloads the public certificate from the setup page
        SetupPage.OpenEdit();
        Assert.IsTrue(SetupPage.DownloadPublicCertificate.Visible(), 'Download public certificate should be available for a certificate connection');
        SetupPage.DownloadPublicCertificate.Invoke();
        SetupPage.Close();

        // [THEN] the public part of the stored certificate is downloaded
        Assert.AreEqual(1, TestConfig.GetDownloadCount(), 'The public certificate should be downloaded once');
        Assert.AreEqual(GetTestCertificateThumbprint(), GetPublicCertificateThumbprint(TestConfig.GetDownloadedPublicCertificate()), 'The downloaded file should be the public part of the stored certificate');
        Assert.IsTrue(StrPos(TestConfig.GetDownloadedFileName(), MasterDataManagementSetup."Source Cert. Thumbprint") > 0, 'The downloaded file should be named after the thumbprint');

        CleanUp();
    end;

    [Test]
    procedure EnvironmentCopyClearsSourceCertificateAndDisablesCrossEnvSync()
    var
        MasterDataManagementSetup: Record "Master Data Management Setup";
        LibraryMasterDataMgt: Codeunit "Library - Master Data Mgt.";
        EnvironmentTriggers: Codeunit "Environment Triggers";
    begin
        // [FEATURE] [Master Data Management] [Cross-Environment] [Certificate] [Security]
        // [SCENARIO] Copying an environment removes the stored certificate and its password and disables
        //            cross-environment synchronization, keeping the rest of the connection for re-entry.
        Initialize();
        // [GIVEN] an enabled cross-environment connection that authenticates with a certificate
        SetCrossEnvConnectionDetails();
        LibraryMasterDataMgt.SetSourceClientCertificate(GetTestCertificateBase64(), GetTestCertificatePassword());
        MasterDataManagementSetup.Get();
        MasterDataManagementSetup."Is Enabled" := true; // set directly to skip the enable side effects; the cleanup is what we assert
        MasterDataManagementSetup.Modify(false);

        // [WHEN] the environment is copied from production to a sandbox
        EnvironmentTriggers.OnAfterCopyEnvironmentPerCompany(0, 'PRODUCTION', 1, 'SANDBOX');

        // [THEN] the certificate, its password, and its details are cleared and synchronization is disabled
        MasterDataManagementSetup.Get();
        Assert.IsTrue(IsNullGuid(MasterDataManagementSetup."Source Client Certificate Key"), 'Certificate should be removed on environment copy');
        Assert.IsTrue(IsNullGuid(MasterDataManagementSetup."Source Cert. Password Key"), 'Certificate password should be removed on environment copy');
        Assert.AreEqual('', MasterDataManagementSetup."Source Cert. Thumbprint", 'Certificate thumbprint should be cleared on environment copy');
        Assert.IsFalse(MasterDataManagementSetup."Is Enabled", 'Cross-environment synchronization should be disabled on environment copy');
        // [THEN] the rest of the connection is kept, so an admin only re-uploads the certificate
        Assert.AreEqual('CONTOSO-PROD', MasterDataManagementSetup."Source Environment Name", 'Source environment should be kept');
        Assert.AreEqual('11111111-2222-3333-4444-555555555555', MasterDataManagementSetup."Source OAuth Client Id", 'Source client id should be kept');

        CleanUp();
    end;

    [Test]
    procedure CrossEnvGetByFilterReturnsRecordsPastTheWatermark()
    var
        Customer: Record Customer;
        IntegrationTableMapping: Record "Integration Table Mapping";
        LibraryMasterDataMgt: Codeunit "Library - Master Data Mgt.";
        InProcessTransport: Codeunit "MDM In-Process Transport";
        FilterSourceRef: RecordRef;
        ModifiedSetSourceRef: RecordRef;
    begin
        // [FEATURE] [AI test 0.4]
        // [SCENARIO] GetByFilter returns the whole filtered set (used by coupling/uncoupling), ignoring the mapping's
        //            watermark, unlike GetModifiedSet which only returns changes after the watermark.
        Initialize();
        LibrarySalesLib.CreateCustomer(Customer);
        CreateMinimalCustomerMapping(IntegrationTableMapping);
        // [GIVEN] a watermark far in the future, so the seeded customer is not "modified since"
        IntegrationTableMapping."Synch. Modified On Filter" := CreateDateTime(DMY2Date(1, 1, 2099), 0T);
        IntegrationTableMapping.Modify();

        LibraryMasterDataMgt.SetSourceEnvironmentName('PROD');
        InProcessTransport.Activate();

        // [THEN] the watermark-based read excludes it, but the full filtered read includes it
        Assert.IsFalse(
            LibraryMasterDataMgt.DataSourceGetModifiedSet(IntegrationTableMapping, '', ModifiedSetSourceRef) and ContainsSystemId(ModifiedSetSourceRef, Customer.SystemId),
            'GetModifiedSet should not return records at or before the watermark');
        Assert.IsTrue(LibraryMasterDataMgt.DataSourceGetByFilter(IntegrationTableMapping, '', FilterSourceRef), 'GetByFilter should return records');
        Assert.IsTrue(ContainsSystemId(FilterSourceRef, Customer.SystemId), 'GetByFilter should return the seeded customer regardless of the watermark');

        CleanUp();
    end;

    [Test]
    procedure CrossEnvErrorsWhenSourceLacksRecordsCapability()
    var
        Customer: Record Customer;
        LibraryMasterDataMgt: Codeunit "Library - Master Data Mgt.";
        InProcessTransport: Codeunit "MDM In-Process Transport";
        SourceRecordRef: RecordRef;
    begin
        // [FEATURE] [AI test 0.4]
        // [SCENARIO] The subsidiary negotiates capabilities first and fails clearly if the source doesn't advertise 'records'.
        Initialize();
        LibrarySalesLib.CreateCustomer(Customer);
        LibraryMasterDataMgt.SetSourceEnvironmentName('PROD');
        InProcessTransport.Activate();
        InProcessTransport.SetCannedCapabilities('{"version":1,"features":["lastModifiedPerTable"]}');

        asserterror LibraryMasterDataMgt.DataSourceGetBySystemId(Database::Customer, Customer.SystemId, SourceRecordRef);
        Assert.ExpectedError('does not support the required');

        CleanUp();
    end;

    [Test]
    procedure CrossEnvGetModifiedBatchResumesAcrossRuns()
    var
        Customer: Record Customer;
        IntegrationTableMapping: Record "Integration Table Mapping";
        LibraryMasterDataMgt: Codeunit "Library - Master Data Mgt.";
        InProcessTransport: Codeunit "MDM In-Process Transport";
        PagingConfig: Codeunit "MDM Test Paging Config";
        SourceRecordRef: RecordRef;
        SeededSystemId: Guid;
        SeededSystemIds: List of [Guid];
        CollectedSystemIds: List of [Guid];
        PerRunCounts: List of [Integer];
        Watermark: DateTime;
        Cursor: Text;
        EndCursor: Text;
        PreviousCursor: Text;
        Index: Integer;
        Runs: Integer;
        HasMore: Boolean;
    begin
        // [FEATURE] [AI test 0.4]
        // [SCENARIO] A page-capped batch (MaxPages=1) drains a multi-page change set across several runs, resuming
        //            from the returned cursor each time, and covers every source record exactly once.
        Initialize();

        // [GIVEN] five source customers created strictly after a captured watermark (so only they are in the feed)
        Watermark := CurrentDateTime();
        Sleep(100);
        for Index := 1 to 5 do begin
            LibrarySalesLib.CreateCustomer(Customer);
            SeededSystemIds.Add(Customer.SystemId);
        end;
        CreateMinimalCustomerMapping(IntegrationTableMapping);
        IntegrationTableMapping."Synch. Modified On Filter" := Watermark;
        IntegrationTableMapping.Modify();

        LibraryMasterDataMgt.SetSourceEnvironmentName('PROD');
        InProcessTransport.Activate();
        PagingConfig.Activate(2); // two records per page

        // [WHEN] the batch is drained one page per run, resuming from the returned cursor
        Cursor := '';
        repeat
            PreviousCursor := Cursor;
            LibraryMasterDataMgt.DataSourceGetModifiedBatch(IntegrationTableMapping, '', Cursor, 1, SourceRecordRef, EndCursor, HasMore);
            // Each resumed run must advance from the cursor it was given - never restart from the start or stall.
            Assert.AreNotEqual(PreviousCursor, EndCursor, 'Each resumed run must advance the cursor');
            PerRunCounts.Add(SourceRecordRef.Count());
            CollectSystemIds(SourceRecordRef, CollectedSystemIds);
            Cursor := EndCursor;
            Runs += 1;
        until not HasMore;

        // [THEN] the set drained in a stable 2 + 2 + 1 sequence across exactly three resumed runs
        Assert.AreEqual(3, Runs, 'A 5-record set at 2/page and 1 page/run must take exactly three runs');
        Assert.AreEqual(2, PerRunCounts.Get(1), 'First run should return a full page of two records');
        Assert.AreEqual(2, PerRunCounts.Get(2), 'Second run should return a full page of two records');
        Assert.AreEqual(1, PerRunCounts.Get(3), 'Final run should return the remaining single record');
        // [THEN] every seeded record was returned exactly once (no overlap, no gaps)
        Assert.AreEqual(5, CollectedSystemIds.Count(), 'Every seeded record should be returned exactly once across runs');
        foreach SeededSystemId in SeededSystemIds do
            Assert.IsTrue(CollectedSystemIds.Contains(SeededSystemId), 'Every seeded record should be covered by the resumed batches');

        PagingConfig.Deactivate();
        CleanUp();
    end;

    [Test]
    procedure CrossEnvBlobFieldRoundTrips()
    var
        TestTableA: Record "MDM Test Table A";
        LibraryMasterDataMgt: Codeunit "Library - Master Data Mgt.";
        InProcessTransport: Codeunit "MDM In-Process Transport";
        TempBlob: Codeunit "Temp Blob";
        SourceRecordRef: RecordRef;
        BlobField: FieldRef;
        BlobInStream: InStream;
        BlobText: Text;
    begin
        // [FEATURE] [AI test 0.4] [Master Data Management] [Cross-Environment]
        // [SCENARIO] A Blob field is projected inline (base64) and materialized back onto the temp source record.
        Initialize();
        CreateTestTableAWithBlob(TestTableA, 'the quick brown fox');

        LibraryMasterDataMgt.SetSourceEnvironmentName('PROD');
        InProcessTransport.Activate();

        Assert.IsTrue(LibraryMasterDataMgt.DataSourceGetBySystemId(Database::"MDM Test Table A", TestTableA.SystemId, SourceRecordRef), 'Record should be materialized');
        BlobField := SourceRecordRef.Field(TestTableA.FieldNo("Test Blob"));
        TempBlob.FromFieldRef(BlobField);
        Assert.IsTrue(TempBlob.HasValue(), 'Blob should round-trip onto the materialized record');
        TempBlob.CreateInStream(BlobInStream, TextEncoding::UTF8);
        BlobInStream.ReadText(BlobText);
        Assert.AreEqual('the quick brown fox', BlobText, 'Blob content should round-trip through the wire');

        CleanUp();
    end;

    [Test]
    procedure CrossEnvOversizeBlobIsSkipped()
    var
        TestTableA: Record "MDM Test Table A";
        LibraryMasterDataMgt: Codeunit "Library - Master Data Mgt.";
        InProcessTransport: Codeunit "MDM In-Process Transport";
        TempBlob: Codeunit "Temp Blob";
        SourceRecordRef: RecordRef;
        BlobField: FieldRef;
    begin
        // [FEATURE] [AI test 0.4]
        // [SCENARIO] A Blob over the 512 KB inline cap is skipped: the record materializes without the blob.
        Initialize();
        CreateTestTableAWithBlob(TestTableA, PadStr('', 600000, 'A')); // > 512 KB raw

        LibraryMasterDataMgt.SetSourceEnvironmentName('PROD');
        InProcessTransport.Activate();

        Assert.IsTrue(LibraryMasterDataMgt.DataSourceGetBySystemId(Database::"MDM Test Table A", TestTableA.SystemId, SourceRecordRef), 'Record should still materialize');
        BlobField := SourceRecordRef.Field(TestTableA.FieldNo("Test Blob"));
        TempBlob.FromFieldRef(BlobField);
        Assert.IsFalse(TempBlob.HasValue(), 'Over-cap blob must be skipped, not synchronized');

        CleanUp();
    end;

    [Test]
    procedure CrossEnvMediaFieldIsCachedForApply()
    var
        TestTableA: Record "MDM Test Table A";
        LibraryMasterDataMgt: Codeunit "Library - Master Data Mgt.";
        InProcessTransport: Codeunit "MDM In-Process Transport";
        SourceRecordRef: RecordRef;
    begin
        // [FEATURE] [AI test 0.4]
        // [SCENARIO] A Media field's bytes are cached (keyed by SystemId+fieldNo) for the transfer-time apply.
        Initialize();
        CreateTestTableAWithImage(TestTableA, 'small picture bytes');

        LibraryMasterDataMgt.SetSourceEnvironmentName('PROD');
        InProcessTransport.Activate();

        Assert.IsTrue(LibraryMasterDataMgt.DataSourceGetBySystemId(Database::"MDM Test Table A", TestTableA.SystemId, SourceRecordRef), 'Record should be materialized');
        Assert.IsTrue(
            LibraryMasterDataMgt.InlineMediaCacheContains(TestTableA.SystemId, TestTableA.FieldNo("Test Image")),
            'Inline media bytes should be cached for the transfer-time apply');

        CleanUp();
    end;

    [Test]
    procedure CrossEnvEmptyMediaFieldMarksDestinationCleared()
    var
        TestTableA: Record "MDM Test Table A";
        LibraryMasterDataMgt: Codeunit "Library - Master Data Mgt.";
        InProcessTransport: Codeunit "MDM In-Process Transport";
        SourceRecordRef: RecordRef;
    begin
        // [FEATURE] [Master Data Management] [Cross-Environment]
        // [SCENARIO] A source record whose Media field is empty is marked cleared so the destination picture is
        // removed during transfer (mirroring a source deletion), instead of leaving a stale image behind.
        Initialize();
        Clear(TestTableA);
        TestTableA."Primary Key" := CopyStr('M' + Format(LibraryRandomInt()), 1, MaxStrLen(TestTableA."Primary Key"));
        TestTableA.Insert(); // no Test Image: the source serializes the media field as empty

        LibraryMasterDataMgt.SetSourceEnvironmentName('PROD');
        InProcessTransport.Activate();

        Assert.IsTrue(LibraryMasterDataMgt.DataSourceGetBySystemId(Database::"MDM Test Table A", TestTableA.SystemId, SourceRecordRef), 'Record should be materialized');
        Assert.IsTrue(
            LibraryMasterDataMgt.InlineMediaIsCleared(TestTableA.SystemId, TestTableA.FieldNo("Test Image")),
            'An empty source media field must be marked cleared so the destination picture is removed');
        Assert.IsFalse(
            LibraryMasterDataMgt.InlineMediaCacheContains(TestTableA.SystemId, TestTableA.FieldNo("Test Image")),
            'An empty source media field must not cache any bytes');

        CleanUp();
    end;

    [Test]
    procedure CrossEnvOversizeMediaIsSkipped()
    var
        TestTableA: Record "MDM Test Table A";
        LibraryMasterDataMgt: Codeunit "Library - Master Data Mgt.";
        InProcessTransport: Codeunit "MDM In-Process Transport";
        SourceRecordRef: RecordRef;
    begin
        // [FEATURE] [AI test 0.4]
        // [SCENARIO] A Media over the 512 KB cap is skipped: no bytes are cached (telemetry-only warning).
        Initialize();
        CreateTestTableAWithImage(TestTableA, PadStr('', 600000, 'A')); // > 512 KB raw

        LibraryMasterDataMgt.SetSourceEnvironmentName('PROD');
        InProcessTransport.Activate();

        Assert.IsTrue(LibraryMasterDataMgt.DataSourceGetBySystemId(Database::"MDM Test Table A", TestTableA.SystemId, SourceRecordRef), 'Record should still materialize');
        Assert.IsFalse(
            LibraryMasterDataMgt.InlineMediaCacheContains(TestTableA.SystemId, TestTableA.FieldNo("Test Image")),
            'Over-cap media must not be cached (skipped, telemetry only)');

        CleanUp();
    end;

    [Test]
    procedure CrossEnvPageStopsAtInlineByteBudget()
    var
        TestTableA: Record "MDM Test Table A";
        IntegrationTableMapping: Record "Integration Table Mapping";
        LibraryMasterDataMgt: Codeunit "Library - Master Data Mgt.";
        InProcessTransport: Codeunit "MDM In-Process Transport";
        PagingConfig: Codeunit "MDM Test Paging Config";
        SourceRecordRef: RecordRef;
        Watermark: DateTime;
        EndCursor: Text;
        HasMore: Boolean;
        Index: Integer;
        Count: Integer;
    begin
        // [FEATURE] [AI test 0.4]
        // [SCENARIO] A page stops at the inline-byte budget: media-heavy records page out even under the record count cap.
        Initialize();

        // [GIVEN] three media records created after a captured watermark, and a byte budget so small any one media fills it
        Watermark := CurrentDateTime();
        Sleep(100);
        for Index := 1 to 3 do
            CreateTestTableAWithImage(TestTableA, 'picture bytes');
        CreateTestTableAMapping(IntegrationTableMapping);
        IntegrationTableMapping."Synch. Modified On Filter" := Watermark;
        IntegrationTableMapping.Modify();

        LibraryMasterDataMgt.SetSourceEnvironmentName('PROD');
        InProcessTransport.Activate();
        PagingConfig.ActivateInlineBytes(1); // 1-byte budget: the first inlined media ends the page

        // [WHEN] a single page is fetched
        LibraryMasterDataMgt.DataSourceGetModifiedBatch(IntegrationTableMapping, '', '', 1, SourceRecordRef, EndCursor, HasMore);
        if SourceRecordRef.FindSet() then
            repeat
                Count += 1;
            until SourceRecordRef.Next() = 0;

        // [THEN] the byte budget capped the page to one record, with more remaining
        Assert.AreEqual(1, Count, 'The inline-byte budget should stop the page after the first media record');
        Assert.IsTrue(HasMore, 'More records should remain past the byte-budget cap');

        PagingConfig.Deactivate();
        CleanUp();
    end;

    [Test]
    procedure DuplicateCouplingInsertIsIdempotent()
    var
        LocalRecord: Record "MDM Test Table A";
        MasterDataMgtCoupling: Record "Master Data Mgt. Coupling";
        LibraryMasterDataMgt: Codeunit "Library - Master Data Mgt.";
        IntegrationSystemId: Guid;
    begin
        // [FEATURE] [AI test 0.4]
        // [SCENARIO] Re-creating an existing coupling (as when a concurrent customer/vendor run already coupled the
        // auto-created company contact) is a no-op instead of failing the record on a duplicate key.
        Initialize();

        // [GIVEN] a local record already coupled to a source record
        Clear(LocalRecord);
        LocalRecord."Primary Key" := CopyStr('K' + Format(LibraryRandomInt()), 1, MaxStrLen(LocalRecord."Primary Key"));
        LocalRecord.Insert();
        IntegrationSystemId := CreateGuid();
        LibraryMasterDataMgt.InsertCoupling(IntegrationSystemId, LocalRecord.SystemId, Database::"MDM Test Table A");

        // [WHEN] the same coupling is created again (concurrent/re-entrant coupling)
        LibraryMasterDataMgt.InsertCoupling(IntegrationSystemId, LocalRecord.SystemId, Database::"MDM Test Table A");

        // [THEN] no error, and exactly one coupling row exists
        MasterDataMgtCoupling.SetRange("Integration System ID", IntegrationSystemId);
        MasterDataMgtCoupling.SetRange("Local System ID", LocalRecord.SystemId);
        Assert.AreEqual(1, MasterDataMgtCoupling.Count(), 'A duplicate coupling insert must be a no-op, not a second row or a duplicate-key error');

        MasterDataMgtCoupling.DeleteAll(); // couplings are outside DeleteTestArtifacts' cleanup
        CleanUp();
    end;

    [Test]
    procedure CrossEnvInlineMediaSurvivesAncillaryReFetch()
    var
        FirstRecord, SecondRecord : Record "MDM Test Table A";
        IntegrationTableMapping: Record "Integration Table Mapping";
        LibraryMasterDataMgt: Codeunit "Library - Master Data Mgt.";
        InProcessTransport: Codeunit "MDM In-Process Transport";
        SourceRecordRef: RecordRef;
        Watermark: DateTime;
    begin
        // [FEATURE] [AI test 0.4]
        // [SCENARIO] A batch caches every record's picture; a per-record re-fetch (GetBySystemId, as the write loop
        // does for coupling/conflict checks) must NOT drop the OTHER records' cached pictures. Regression guard for
        // the bug where only the first record kept its image.
        Initialize();

        // [GIVEN] two source records with pictures, materialized as one batch (both pictures cached)
        Watermark := CurrentDateTime();
        Sleep(100);
        CreateTestTableAWithImage(FirstRecord, 'first picture bytes');
        CreateTestTableAWithImage(SecondRecord, 'second picture bytes');
        CreateTestTableAMapping(IntegrationTableMapping);
        IntegrationTableMapping."Synch. Modified On Filter" := Watermark;
        IntegrationTableMapping.Modify();

        LibraryMasterDataMgt.SetSourceEnvironmentName('PROD');
        InProcessTransport.Activate();

        LibraryMasterDataMgt.DataSourceGetModifiedSet(IntegrationTableMapping, '', SourceRecordRef);
        Assert.IsTrue(LibraryMasterDataMgt.InlineMediaCacheContains(FirstRecord.SystemId, FirstRecord.FieldNo("Test Image")), 'Precondition: first record picture should be cached');
        Assert.IsTrue(LibraryMasterDataMgt.InlineMediaCacheContains(SecondRecord.SystemId, SecondRecord.FieldNo("Test Image")), 'Precondition: second record picture should be cached');

        // [WHEN] the write loop re-fetches one record by SystemId (coupling/conflict lookup)
        LibraryMasterDataMgt.DataSourceGetBySystemId(Database::"MDM Test Table A", FirstRecord.SystemId, SourceRecordRef);

        // [THEN] the other record's cached picture is still there for the transfer-time apply
        Assert.IsTrue(LibraryMasterDataMgt.InlineMediaCacheContains(SecondRecord.SystemId, SecondRecord.FieldNo("Test Image")), 'A per-record re-fetch must not drop the batch''s other cached pictures');

        CleanUp();
    end;

    [Test]
    procedure CrossEnvSourceWatermarkSurvivesAncillaryReFetch()
    var
        FirstRecord, SecondRecord : Record "MDM Test Table A";
        IntegrationTableMapping: Record "Integration Table Mapping";
        LibraryMasterDataMgt: Codeunit "Library - Master Data Mgt.";
        InProcessTransport: Codeunit "MDM In-Process Transport";
        SourceRecordRef: RecordRef;
        Watermark, CachedModifiedAt : DateTime;
    begin
        // [FEATURE] [AI test 0.4]
        // [SCENARIO] The per-batch source watermark cache (read by GetRowLastModifiedOn during the write loop) must
        // survive a per-record re-fetch, so conflict detection keeps each record's real source timestamp.
        Initialize();

        Watermark := CurrentDateTime();
        Sleep(100);
        CreateTestTableAWithImage(FirstRecord, 'first picture bytes');
        CreateTestTableAWithImage(SecondRecord, 'second picture bytes');
        CreateTestTableAMapping(IntegrationTableMapping);
        IntegrationTableMapping."Synch. Modified On Filter" := Watermark;
        IntegrationTableMapping.Modify();

        LibraryMasterDataMgt.SetSourceEnvironmentName('PROD');
        InProcessTransport.Activate();

        LibraryMasterDataMgt.DataSourceGetModifiedSet(IntegrationTableMapping, '', SourceRecordRef);
        Assert.IsTrue(LibraryMasterDataMgt.TryGetSourceWatermark(SecondRecord.SystemId, CachedModifiedAt), 'Precondition: second record source watermark should be cached');

        // [WHEN] the write loop re-fetches the first record by SystemId
        LibraryMasterDataMgt.DataSourceGetBySystemId(Database::"MDM Test Table A", FirstRecord.SystemId, SourceRecordRef);

        // [THEN] the other record's source watermark is still cached for conflict detection
        Assert.IsTrue(LibraryMasterDataMgt.TryGetSourceWatermark(SecondRecord.SystemId, CachedModifiedAt), 'A per-record re-fetch must not drop the batch''s other source watermarks');

        CleanUp();
    end;

    [Test]
    procedure CrossEnvInlineMediaSurvivesRelatedTableRead()
    var
        FirstRecord, SecondRecord : Record "MDM Test Table A";
        IntegrationTableMapping: Record "Integration Table Mapping";
        LibraryMasterDataMgt: Codeunit "Library - Master Data Mgt.";
        InProcessTransport: Codeunit "MDM In-Process Transport";
        SourceRecordRef: RecordRef;
        Watermark: DateTime;
    begin
        // [FEATURE] [AI test 0.4]
        // [SCENARIO] Resolving a related table (contact business relations) during the write loop must NOT drop the
        // batch's cached pictures. Regression guard for the contact-side variant of the "only one picture" bug.
        Initialize();

        Watermark := CurrentDateTime();
        Sleep(100);
        CreateTestTableAWithImage(FirstRecord, 'first picture bytes');
        CreateTestTableAWithImage(SecondRecord, 'second picture bytes');
        CreateTestTableAMapping(IntegrationTableMapping);
        IntegrationTableMapping."Synch. Modified On Filter" := Watermark;
        IntegrationTableMapping.Modify();

        LibraryMasterDataMgt.SetSourceEnvironmentName('PROD');
        InProcessTransport.Activate();

        LibraryMasterDataMgt.DataSourceGetModifiedSet(IntegrationTableMapping, '', SourceRecordRef);
        Assert.IsTrue(LibraryMasterDataMgt.InlineMediaCacheContains(FirstRecord.SystemId, FirstRecord.FieldNo("Test Image")), 'Precondition: first record picture should be cached');

        // [WHEN] a related-table read runs during the write loop (contact business relation resolution)
        LibraryMasterDataMgt.DataSourceGetRecordsByFilter(Database::"Contact Business Relation", '', SourceRecordRef);

        // [THEN] the batch's cached pictures are still there for the transfer-time apply
        Assert.IsTrue(LibraryMasterDataMgt.InlineMediaCacheContains(FirstRecord.SystemId, FirstRecord.FieldNo("Test Image")), 'A related-table read must not drop the batch''s cached pictures');
        Assert.IsTrue(LibraryMasterDataMgt.InlineMediaCacheContains(SecondRecord.SystemId, SecondRecord.FieldNo("Test Image")), 'A related-table read must not drop the batch''s cached pictures');

        CleanUp();
    end;

    [Test]
    procedure CrossEnvOversizeBlobMarksSkipForApply()
    var
        TestTableA: Record "MDM Test Table A";
        LibraryMasterDataMgt: Codeunit "Library - Master Data Mgt.";
        InProcessTransport: Codeunit "MDM In-Process Transport";
        SourceRecordRef: RecordRef;
    begin
        // [FEATURE] [AI test 0.4] [Master Data Management] [Cross-Environment]
        // [SCENARIO] An over-cap Blob is skipped AND marked so the field transfer keeps the destination blob (blobs
        // travel in-band on the temp record, so without the marker the empty temp value would clear the destination).
        Initialize();
        CreateTestTableAWithBlob(TestTableA, PadStr('', 600000, 'A')); // > 512 KB raw

        LibraryMasterDataMgt.SetSourceEnvironmentName('PROD');
        InProcessTransport.Activate();

        Assert.IsTrue(LibraryMasterDataMgt.DataSourceGetBySystemId(Database::"MDM Test Table A", TestTableA.SystemId, SourceRecordRef), 'Record should still materialize');
        Assert.IsTrue(
            LibraryMasterDataMgt.InlineBlobIsSkipped(TestTableA.SystemId, TestTableA.FieldNo("Test Blob")),
            'An over-cap blob must be marked skipped so the transfer preserves the destination blob');

        CleanUp();
    end;

    [Test]
    procedure CrossEnvSkippedBlobPreservesDestinationBlob()
    var
        SourceRecord: Record "MDM Test Table A";
        DestinationRecord: Record "MDM Test Table A";
        LibraryMasterDataMgt: Codeunit "Library - Master Data Mgt.";
        SourceRecordRef: RecordRef;
        DestinationRecordRef: RecordRef;
        SourceFieldRef: FieldRef;
        DestinationFieldRef: FieldRef;
        BlobOutStream: OutStream;
        NewValue: Variant;
        IsValueFound: Boolean;
        NeedsConversion: Boolean;
    begin
        // [FEATURE] [AI test 0.4] [Master Data Management] [Cross-Environment]
        // [SCENARIO] An over-cap source Blob is skipped (not sent inline), so the temp source blob is empty. The field
        // transfer must keep the existing destination blob instead of clearing it. Regression guard for blob data loss.
        Initialize();
        EnableCrossEnvForTransfer('PROD');

        // [GIVEN] a destination record with an existing blob (seeded like the engine's SetTextValue, i.e. Write, so the
        // read round-trips), and a source record whose (over-cap) blob was skipped
        Clear(DestinationRecord);
        DestinationRecord."Primary Key" := CopyStr('D' + Format(LibraryRandomInt()), 1, MaxStrLen(DestinationRecord."Primary Key"));
        DestinationRecord."Test Blob".CreateOutStream(BlobOutStream, TextEncoding::UTF8);
        BlobOutStream.Write('existing destination blob');
        DestinationRecord.Insert();
        Clear(SourceRecord);
        SourceRecord."Primary Key" := CopyStr('S' + Format(LibraryRandomInt()), 1, MaxStrLen(SourceRecord."Primary Key"));
        SourceRecord.Insert(); // empty (skipped) blob; carries a real SystemId
        LibraryMasterDataMgt.InlineBlobPutSkipped(SourceRecord.SystemId, SourceRecord.FieldNo("Test Blob"));

        SourceRecordRef.GetTable(SourceRecord);
        DestinationRecordRef.GetTable(DestinationRecord);
        SourceFieldRef := SourceRecordRef.Field(SourceRecord.FieldNo("Test Blob"));
        DestinationFieldRef := DestinationRecordRef.Field(DestinationRecord.FieldNo("Test Blob"));

        // [WHEN] the field-transfer subscriber resolves the blob value
        LibraryMasterDataMgt.HandleOnTransferFieldData(SourceFieldRef, DestinationFieldRef, NewValue, IsValueFound, NeedsConversion);

        // [THEN] the resolved value is the destination's own content. The engine writes a resolved Blob via
        // SetTextValue(dest, Format(NewValue)), so asserting Format(NewValue) mirrors the production write and proves
        // the destination blob is preserved unchanged (not cleared by the empty source value).
        Assert.IsTrue(IsValueFound, 'A skipped cross-env blob must be resolved so the destination is not cleared');
        Assert.AreEqual(false, NeedsConversion, '');
        Assert.AreEqual('existing destination blob', Format(NewValue), 'The skipped blob must resolve to the destination''s current content, unchanged');

        CleanUp();
    end;

    [Test]
    procedure CrossEnvSkippedBlobPreservesDestinationBlobWhenKeyRenamed()
    var
        SourceRecord: Record "MDM Test Table A";
        DestinationRecord: Record "MDM Test Table A";
        RenamedDestination: Record "MDM Test Table A";
        LibraryMasterDataMgt: Codeunit "Library - Master Data Mgt.";
        SourceRecordRef: RecordRef;
        DestinationRecordRef: RecordRef;
        SourceFieldRef: FieldRef;
        DestinationFieldRef: FieldRef;
        BlobOutStream: OutStream;
        NewValue: Variant;
        IsValueFound: Boolean;
        NeedsConversion: Boolean;
    begin
        // [FEATURE] [AI test 0.4] [Master Data Management] [Cross-Environment]
        // [SCENARIO] A key mapping renames the destination buffer before the Blob mapping runs, so the buffer's key no
        // longer matches the stored row. The skipped-blob transfer must still resolve the stored content by SystemId
        // (not the renamed key) so the destination blob is preserved rather than cleared or the sync failing.
        Initialize();
        EnableCrossEnvForTransfer('PROD');

        // [GIVEN] a destination record with an existing blob and a source record whose over-cap blob was skipped
        Clear(DestinationRecord);
        DestinationRecord."Primary Key" := CopyStr('D' + Format(LibraryRandomInt()), 1, MaxStrLen(DestinationRecord."Primary Key"));
        DestinationRecord."Test Blob".CreateOutStream(BlobOutStream, TextEncoding::UTF8);
        BlobOutStream.Write('existing destination blob');
        DestinationRecord.Insert();
        Clear(SourceRecord);
        SourceRecord."Primary Key" := CopyStr('S' + Format(LibraryRandomInt()), 1, MaxStrLen(SourceRecord."Primary Key"));
        SourceRecord.Insert();
        LibraryMasterDataMgt.InlineBlobPutSkipped(SourceRecord.SystemId, SourceRecord.FieldNo("Test Blob"));

        SourceRecordRef.GetTable(SourceRecord);
        DestinationRecordRef.GetTable(DestinationRecord);
        SourceFieldRef := SourceRecordRef.Field(SourceRecord.FieldNo("Test Blob"));
        DestinationFieldRef := DestinationRecordRef.Field(DestinationRecord.FieldNo("Test Blob"));

        // [GIVEN] the stored row is renamed, so the in-flight buffer's key no longer matches the database row
        RenamedDestination.Get(DestinationRecord."Primary Key");
        RenamedDestination.Rename(CopyStr('R' + Format(LibraryRandomInt()), 1, MaxStrLen(RenamedDestination."Primary Key")));

        // [WHEN] the field-transfer subscriber resolves the blob value against the stale-key buffer
        LibraryMasterDataMgt.HandleOnTransferFieldData(SourceFieldRef, DestinationFieldRef, NewValue, IsValueFound, NeedsConversion);

        // [THEN] the value resolves to the stored content via SystemId, so the destination blob is preserved unchanged
        Assert.IsTrue(IsValueFound, 'A skipped cross-env blob must resolve even when the buffer key was renamed');
        Assert.AreEqual('existing destination blob', Format(NewValue), 'The skipped blob must resolve to the stored content via SystemId, not the renamed key');

        CleanUp();
    end;

    [Test]
    procedure CrossEnvSkippedBlobReportedUnmodifiedBeforeCompare()
    var
        SourceRecord: Record "MDM Test Table A";
        LibraryMasterDataMgt: Codeunit "Library - Master Data Mgt.";
        SourceRecordRef: RecordRef;
        SourceFieldRef: FieldRef;
        Result: Boolean;
        IsHandled: Boolean;
    begin
        // [FEATURE] [AI test 0.4] [Master Data Management] [Cross-Environment]
        // [SCENARIO] A skipped over-cap source Blob is reported as unchanged before the engine's field comparison, so
        // the engine leaves the destination Blob untouched (no key-based read, no clear) regardless of mapping order.
        Initialize();
        EnableCrossEnvForTransfer('PROD');

        Clear(SourceRecord);
        SourceRecord."Primary Key" := CopyStr('S' + Format(LibraryRandomInt()), 1, MaxStrLen(SourceRecord."Primary Key"));
        SourceRecord.Insert();
        LibraryMasterDataMgt.InlineBlobPutSkipped(SourceRecord.SystemId, SourceRecord.FieldNo("Test Blob"));

        SourceRecordRef.GetTable(SourceRecord);
        SourceFieldRef := SourceRecordRef.Field(SourceRecord.FieldNo("Test Blob"));

        // [WHEN] the engine asks whether the skipped blob field is modified
        Result := true;
        IsHandled := false;
        LibraryMasterDataMgt.HandleOnBeforeIsFieldModified(SourceFieldRef, Result, IsHandled);

        // [THEN] it is reported handled and unchanged, so the engine skips the destination blob entirely
        Assert.IsTrue(IsHandled, 'A skipped cross-env blob must short-circuit the engine field comparison');
        Assert.IsFalse(Result, 'A skipped cross-env blob must be reported as unchanged');

        CleanUp();
    end;

    [Test]
    procedure CrossEnvNonSkippedBlobNotShortCircuited()
    var
        SourceRecord: Record "MDM Test Table A";
        LibraryMasterDataMgt: Codeunit "Library - Master Data Mgt.";
        SourceRecordRef: RecordRef;
        SourceFieldRef: FieldRef;
        Result: Boolean;
        IsHandled: Boolean;
    begin
        // [FEATURE] [AI test 0.4] [Master Data Management] [Cross-Environment]
        // [SCENARIO] A blob with no skip marker is left to the engine's normal comparison (not short-circuited).
        Initialize();
        EnableCrossEnvForTransfer('PROD');

        Clear(SourceRecord);
        SourceRecord."Primary Key" := CopyStr('S' + Format(LibraryRandomInt()), 1, MaxStrLen(SourceRecord."Primary Key"));
        SourceRecord.Insert();

        SourceRecordRef.GetTable(SourceRecord);
        SourceFieldRef := SourceRecordRef.Field(SourceRecord.FieldNo("Test Blob"));

        // [WHEN] the engine asks whether an ordinary (not skipped) blob field is modified
        Result := false;
        IsHandled := false;
        LibraryMasterDataMgt.HandleOnBeforeIsFieldModified(SourceFieldRef, Result, IsHandled);

        // [THEN] the subscriber leaves the decision to the engine
        Assert.IsFalse(IsHandled, 'A blob without a skip marker must not short-circuit the engine comparison');

        CleanUp();
    end;

    [Test]
    procedure InlineMediaContentSupersedesEarlierClearForSameKey()
    var
        LibraryMasterDataMgt: Codeunit "Library - Master Data Mgt.";
        SystemId: Guid;
    begin
        // [FEATURE] [AI test 0.4] [Master Data Management] [Cross-Environment]
        // [SCENARIO] The same (SystemId, field) can arrive twice in one batch (re-modified between pages): cleared,
        // then content. The newest state must win, so storing content drops the stale cleared marker.
        Initialize();
        LibraryMasterDataMgt.InlineMediaReset();
        SystemId := CreateGuid();

        LibraryMasterDataMgt.InlineMediaPutCleared(SystemId, 5);
        LibraryMasterDataMgt.InlineMediaPut(SystemId, 5, 'pic.bin', 'application/octet-stream', 'QUJD');

        Assert.IsTrue(LibraryMasterDataMgt.InlineMediaCacheContains(SystemId, 5), 'The newest content must win over an earlier cleared marker');
        Assert.IsFalse(LibraryMasterDataMgt.InlineMediaIsCleared(SystemId, 5), 'A stale cleared marker must not survive newer content');

        LibraryMasterDataMgt.InlineMediaReset();
        CleanUp();
    end;

    [Test]
    procedure InlineMediaClearSupersedesEarlierContentForSameKey()
    var
        LibraryMasterDataMgt: Codeunit "Library - Master Data Mgt.";
        SystemId: Guid;
    begin
        // [FEATURE] [AI test 0.4] [Master Data Management] [Cross-Environment]
        // [SCENARIO] Reverse of the above: content then cleared for the same key. The newest cleared state must win so
        // the transfer removes the destination picture rather than re-applying stale bytes.
        Initialize();
        LibraryMasterDataMgt.InlineMediaReset();
        SystemId := CreateGuid();

        LibraryMasterDataMgt.InlineMediaPut(SystemId, 5, 'pic.bin', 'application/octet-stream', 'QUJD');
        LibraryMasterDataMgt.InlineMediaPutCleared(SystemId, 5);

        Assert.IsTrue(LibraryMasterDataMgt.InlineMediaIsCleared(SystemId, 5), 'The newest cleared marker must win over earlier content');
        Assert.IsFalse(LibraryMasterDataMgt.InlineMediaCacheContains(SystemId, 5), 'Stale content must not survive a newer cleared marker');

        LibraryMasterDataMgt.InlineMediaReset();
        CleanUp();
    end;

    [Test]
    procedure InlineMediaSkipSupersedesEarlierContentForSameKey()
    var
        LibraryMasterDataMgt: Codeunit "Library - Master Data Mgt.";
        SystemId: Guid;
    begin
        // [FEATURE] [AI test 0.4] [Master Data Management] [Cross-Environment]
        // [SCENARIO] The newest duplicate has over-cap (skipped) media; earlier cached content must be dropped so the
        // transfer leaves the destination unchanged instead of re-applying stale bytes.
        Initialize();
        LibraryMasterDataMgt.InlineMediaReset();
        SystemId := CreateGuid();

        LibraryMasterDataMgt.InlineMediaPut(SystemId, 5, 'pic.bin', 'application/octet-stream', 'QUJD');
        LibraryMasterDataMgt.InlineMediaClearMediaState(SystemId, 5); // newest duplicate is over-cap (skipped)

        Assert.IsFalse(LibraryMasterDataMgt.InlineMediaCacheContains(SystemId, 5), 'A skipped newest state must drop earlier cached content');
        Assert.IsFalse(LibraryMasterDataMgt.InlineMediaIsCleared(SystemId, 5), 'A skipped newest state must not leave a cleared marker');

        LibraryMasterDataMgt.InlineMediaReset();
        CleanUp();
    end;

    [Test]
    procedure InlineMediaSkipSupersedesEarlierClearForSameKey()
    var
        LibraryMasterDataMgt: Codeunit "Library - Master Data Mgt.";
        SystemId: Guid;
    begin
        // [FEATURE] [AI test 0.4] [Master Data Management] [Cross-Environment]
        // [SCENARIO] The newest duplicate has over-cap (skipped) media; an earlier cleared marker must be dropped so
        // the transfer leaves the destination unchanged instead of clearing it.
        Initialize();
        LibraryMasterDataMgt.InlineMediaReset();
        SystemId := CreateGuid();

        LibraryMasterDataMgt.InlineMediaPutCleared(SystemId, 5);
        LibraryMasterDataMgt.InlineMediaClearMediaState(SystemId, 5); // newest duplicate is over-cap (skipped)

        Assert.IsFalse(LibraryMasterDataMgt.InlineMediaIsCleared(SystemId, 5), 'A skipped newest state must drop an earlier cleared marker');
        Assert.IsFalse(LibraryMasterDataMgt.InlineMediaCacheContains(SystemId, 5), 'A skipped newest state must not leave cached content');

        LibraryMasterDataMgt.InlineMediaReset();
        CleanUp();
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure CrossEnvSkippedBlobPreservedThroughSynchEngine()
    var
        SourceRecord: Record "MDM Test Table A";
        DestinationRecord: Record "MDM Test Table A";
        TempIntegrationFieldMapping: Record "Temp Integration Field Mapping" temporary;
        LibraryMasterDataMgt: Codeunit "Library - Master Data Mgt.";
        IntegrationRecordSynch: Codeunit "Integration Record Synch.";
        TempBlob: Codeunit "Temp Blob";
        SourceRecordRef: RecordRef;
        DestinationRecordRef: RecordRef;
        DestBlobField: FieldRef;
        BlobOutStream: OutStream;
        BlobInStream: InStream;
        PreservedText: Text;
    begin
        // [FEATURE] [AI test 0.4] [Master Data Management] [Cross-Environment]
        // [SCENARIO] End-to-end through the real synch engine: an over-cap (skipped) source blob must leave the
        // destination blob unchanged after Integration Record Synch. transfers the mapped blob field.
        Initialize();
        EnableCrossEnvForTransfer('PROD');

        // [GIVEN] a destination record with an existing blob (seeded the way the engine stores blobs, i.e. Write)
        Clear(DestinationRecord);
        DestinationRecord."Primary Key" := CopyStr('D' + Format(LibraryRandomInt()), 1, MaxStrLen(DestinationRecord."Primary Key"));
        DestinationRecord."Test Blob".CreateOutStream(BlobOutStream, TextEncoding::UTF8);
        BlobOutStream.Write('existing destination blob');
        DestinationRecord.Insert();

        // [GIVEN] a source record whose over-cap blob was skipped (empty temp blob + skip marker)
        Clear(SourceRecord);
        SourceRecord."Primary Key" := CopyStr('S' + Format(LibraryRandomInt()), 1, MaxStrLen(SourceRecord."Primary Key"));
        SourceRecord.Insert();
        LibraryMasterDataMgt.InlineBlobPutSkipped(SourceRecord.SystemId, SourceRecord.FieldNo("Test Blob"));

        SourceRecordRef.GetTable(SourceRecord);
        DestinationRecordRef.GetTable(DestinationRecord);

        // [GIVEN] a field mapping for the blob field (source -> destination)
        TempIntegrationFieldMapping.Init();
        TempIntegrationFieldMapping."No." := 1;
        TempIntegrationFieldMapping."Source Field No." := SourceRecord.FieldNo("Test Blob");
        TempIntegrationFieldMapping."Destination Field No." := DestinationRecord.FieldNo("Test Blob");
        TempIntegrationFieldMapping."Validate Destination Field" := false;
        TempIntegrationFieldMapping.Bidirectional := false;
        TempIntegrationFieldMapping.Insert();

        // [WHEN] the real synch engine transfers the mapped fields
        IntegrationRecordSynch.SetFieldMapping(TempIntegrationFieldMapping);
        IntegrationRecordSynch.SetParameters(SourceRecordRef, DestinationRecordRef, false);
        Commit(); // Integration Record Synch. runs via Codeunit.Run
        Assert.IsTrue(IntegrationRecordSynch.Run(), 'The field transfer should succeed');

        // [THEN] the destination blob is unchanged (not cleared by the empty skipped source)
        DestBlobField := DestinationRecordRef.Field(DestinationRecord.FieldNo("Test Blob"));
        TempBlob.FromFieldRef(DestBlobField);
        Assert.IsTrue(TempBlob.HasValue(), 'The destination blob must be preserved (not cleared) through the transfer');
        TempBlob.CreateInStream(BlobInStream, TextEncoding::UTF8);
        BlobInStream.Read(PreservedText);
        Assert.AreEqual('existing destination blob', PreservedText, 'The skipped blob must leave the destination content unchanged through the engine');

        CleanUp();
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure CrossEnvSkippedBlobSurvivesEngineWhenKeyMappedBeforeBlob()
    var
        SourceRecord: Record "MDM Test Table A";
        DestinationRecord: Record "MDM Test Table A";
        TempIntegrationFieldMapping: Record "Temp Integration Field Mapping" temporary;
        LibraryMasterDataMgt: Codeunit "Library - Master Data Mgt.";
        IntegrationRecordSynch: Codeunit "Integration Record Synch.";
        TempBlob: Codeunit "Temp Blob";
        SourceRecordRef: RecordRef;
        DestinationRecordRef: RecordRef;
        DestBlobFieldRef: FieldRef;
        BlobOutStream: OutStream;
        BlobInStream: InStream;
        PreservedText: Text;
    begin
        // [FEATURE] [AI test 0.4] [Master Data Management] [Cross-Environment]
        // [SCENARIO] The real synch engine processes the key mapping before the Blob mapping (No. 1 vs No. 2), so the
        // destination buffer's primary key is already the new source key by the time the skipped over-cap Blob field is
        // reached. Under only-modified (update) semantics the transfer must not read the destination Blob by the stale
        // key and must not fail, leaving the transferred destination buffer's Blob untouched (S3/S5, key-before-Blob).
        Initialize();
        EnableCrossEnvForTransfer('PROD');

        // [GIVEN] a destination record (old key) with an existing blob
        Clear(DestinationRecord);
        DestinationRecord."Primary Key" := CopyStr('D' + Format(LibraryRandomInt()), 1, MaxStrLen(DestinationRecord."Primary Key"));
        DestinationRecord."Test Blob".CreateOutStream(BlobOutStream, TextEncoding::UTF8);
        BlobOutStream.Write('existing destination blob');
        DestinationRecord.Insert();

        // [GIVEN] a source record with a DIFFERENT (renamed) key whose over-cap blob was skipped
        Clear(SourceRecord);
        SourceRecord."Primary Key" := CopyStr('S' + Format(LibraryRandomInt()), 1, MaxStrLen(SourceRecord."Primary Key"));
        SourceRecord.Insert();
        LibraryMasterDataMgt.InlineBlobPutSkipped(SourceRecord.SystemId, SourceRecord.FieldNo("Test Blob"));

        SourceRecordRef.GetTable(SourceRecord);
        DestinationRecordRef.GetTable(DestinationRecord);
        // load the existing bytes into the buffer up front, so a transfer that cleared the blob would be visible on it
        DestBlobFieldRef := DestinationRecordRef.Field(DestinationRecord.FieldNo("Test Blob"));
        DestBlobFieldRef.CalcField();

        // [GIVEN] the key mapping is ordered (No. 1) before the blob mapping (No. 2), so the engine renames the
        // destination buffer key first and reaches the skipped blob with a key that no longer matches the stored row
        TempIntegrationFieldMapping.Init();
        TempIntegrationFieldMapping."No." := 1;
        TempIntegrationFieldMapping."Source Field No." := SourceRecord.FieldNo("Primary Key");
        TempIntegrationFieldMapping."Destination Field No." := DestinationRecord.FieldNo("Primary Key");
        TempIntegrationFieldMapping."Validate Destination Field" := false;
        TempIntegrationFieldMapping.Bidirectional := false;
        TempIntegrationFieldMapping.Insert();
        TempIntegrationFieldMapping.Init();
        TempIntegrationFieldMapping."No." := 2;
        TempIntegrationFieldMapping."Source Field No." := SourceRecord.FieldNo("Test Blob");
        TempIntegrationFieldMapping."Destination Field No." := DestinationRecord.FieldNo("Test Blob");
        TempIntegrationFieldMapping."Validate Destination Field" := false;
        TempIntegrationFieldMapping.Bidirectional := false;
        TempIntegrationFieldMapping.Insert();

        // [WHEN] the real engine transfers the mapped fields with only-modified (update) semantics
        IntegrationRecordSynch.SetFieldMapping(TempIntegrationFieldMapping);
        IntegrationRecordSynch.SetParameters(SourceRecordRef, DestinationRecordRef, true);
        Commit();

        // [THEN] the transfer succeeds - the skipped blob is never read by the renamed key ...
        Assert.IsTrue(IntegrationRecordSynch.Run(), 'The transfer must succeed with the key mapped before the skipped blob');
        // [THEN] ... the key mapping was actually processed (precondition held) ...
        Assert.IsTrue(IntegrationRecordSynch.GetWasModified(), 'The key mapping must have been processed before the blob');

        // [THEN] ... and the blob on the transferred buffer is left unchanged (a clear would empty it here)
        DestBlobFieldRef := DestinationRecordRef.Field(DestinationRecord.FieldNo("Test Blob"));
        TempBlob.FromFieldRef(DestBlobFieldRef);
        Assert.IsTrue(TempBlob.HasValue(), 'The transferred destination buffer blob must not be cleared by the skipped source');
        TempBlob.CreateInStream(BlobInStream, TextEncoding::UTF8);
        BlobInStream.Read(PreservedText);
        Assert.AreEqual('existing destination blob', PreservedText, 'The skipped blob must leave the transferred destination buffer content unchanged');

        CleanUp();
    end;

    [Test]
    procedure CrossEnvSkippedBlobPreservesBinaryDestinationThroughOnAfter()
    var
        SourceRecord: Record "MDM Test Table A";
        DestinationRecord: Record "MDM Test Table A";
        LibraryMasterDataMgt: Codeunit "Library - Master Data Mgt.";
        TempBlob: Codeunit "Temp Blob";
        Base64Convert: Codeunit "Base64 Convert";
        SourceRecordRef: RecordRef;
        DestinationRecordRef: RecordRef;
        DestBlobFieldRef: FieldRef;
        BlobOutStream: OutStream;
        BlobInStream: InStream;
        OriginalBase64: Text;
        PreservedBase64: Text;
    begin
        // [FEATURE] [AI test 0.4] [Master Data Management] [Cross-Environment]
        // [SCENARIO] Binary (non-UTF-8) destination blob bytes survive a skipped over-cap source blob byte-exact via
        // the OnAfterTransferRecordFields restore, which the text round-trip alone could not guarantee.
        Initialize();
        EnableCrossEnvForTransfer('PROD');

        OriginalBase64 := '//7+/QABAgP/'; // arbitrary non-UTF-8 bytes (0xFF 0xFE ...) that would not survive a UTF-8 round-trip

        // [GIVEN] a destination record whose blob holds non-UTF-8 binary content
        Clear(DestinationRecord);
        DestinationRecord."Primary Key" := CopyStr('D' + Format(LibraryRandomInt()), 1, MaxStrLen(DestinationRecord."Primary Key"));
        DestinationRecord."Test Blob".CreateOutStream(BlobOutStream);
        Base64Convert.FromBase64(OriginalBase64, BlobOutStream);
        DestinationRecord.Insert();

        // [GIVEN] a source record whose over-cap blob was skipped
        Clear(SourceRecord);
        SourceRecord."Primary Key" := CopyStr('S' + Format(LibraryRandomInt()), 1, MaxStrLen(SourceRecord."Primary Key"));
        SourceRecord.Insert();
        LibraryMasterDataMgt.InlineBlobPutSkipped(SourceRecord.SystemId, SourceRecord.FieldNo("Test Blob"));

        // [GIVEN] a destination buffer whose blob was cleared by the field transfer (the database still holds the original)
        DestinationRecordRef.GetTable(DestinationRecord);
        DestBlobFieldRef := DestinationRecordRef.Field(DestinationRecord.FieldNo("Test Blob"));
        Clear(TempBlob);
        TempBlob.ToFieldRef(DestBlobFieldRef);
        SourceRecordRef.GetTable(SourceRecord);

        // [WHEN] the after-transfer restore runs
        LibraryMasterDataMgt.HandleOnAfterTransferRecordFields(SourceRecordRef, DestinationRecordRef);

        // [THEN] the destination buffer blob is byte-exact to the original (restored from the database, not text-decoded)
        Clear(TempBlob);
        DestBlobFieldRef := DestinationRecordRef.Field(DestinationRecord.FieldNo("Test Blob"));
        TempBlob.FromFieldRef(DestBlobFieldRef);
        Assert.IsTrue(TempBlob.HasValue(), 'The binary destination blob must be restored');
        TempBlob.CreateInStream(BlobInStream);
        PreservedBase64 := Base64Convert.ToBase64(BlobInStream);
        Assert.AreEqual(OriginalBase64, PreservedBase64, 'Non-UTF-8 destination blob bytes must be preserved byte-exact');

        CleanUp();
    end;

    [Test]
    procedure CrossEnvSkippedBlobPreservedWhenPrimaryKeyRenamed()
    var
        SourceRecord: Record "MDM Test Table A";
        DestinationRecord: Record "MDM Test Table A";
        RenamedDestination: Record "MDM Test Table A";
        LibraryMasterDataMgt: Codeunit "Library - Master Data Mgt.";
        TempBlob: Codeunit "Temp Blob";
        Base64Convert: Codeunit "Base64 Convert";
        SourceRecordRef: RecordRef;
        DestinationRecordRef: RecordRef;
        DestBlobFieldRef: FieldRef;
        BlobOutStream: OutStream;
        BlobInStream: InStream;
        OriginalBase64: Text;
        PreservedBase64: Text;
    begin
        // [FEATURE] [AI test 0.4] [Master Data Management] [Cross-Environment]
        // [SCENARIO] A source rename changes the destination primary key, so the in-flight buffer's RecordId no
        // longer matches the database row. The after-transfer restore must reload the original blob by the stable
        // SystemId (not the stale primary key) so a skipped over-cap blob still leaves the destination bytes unchanged.
        Initialize();
        EnableCrossEnvForTransfer('PROD');

        OriginalBase64 := '//7+/QABAgP/';

        // [GIVEN] a destination record whose blob holds non-UTF-8 binary content
        Clear(DestinationRecord);
        DestinationRecord."Primary Key" := CopyStr('D' + Format(LibraryRandomInt()), 1, MaxStrLen(DestinationRecord."Primary Key"));
        DestinationRecord."Test Blob".CreateOutStream(BlobOutStream);
        Base64Convert.FromBase64(OriginalBase64, BlobOutStream);
        DestinationRecord.Insert();

        // [GIVEN] a source record whose over-cap blob was skipped
        Clear(SourceRecord);
        SourceRecord."Primary Key" := CopyStr('S' + Format(LibraryRandomInt()), 1, MaxStrLen(SourceRecord."Primary Key"));
        SourceRecord.Insert();
        LibraryMasterDataMgt.InlineBlobPutSkipped(SourceRecord.SystemId, SourceRecord.FieldNo("Test Blob"));

        // [GIVEN] the in-flight destination buffer, captured with the blob cleared by the field transfer
        DestinationRecordRef.GetTable(DestinationRecord);
        DestBlobFieldRef := DestinationRecordRef.Field(DestinationRecord.FieldNo("Test Blob"));
        Clear(TempBlob);
        TempBlob.ToFieldRef(DestBlobFieldRef);
        SourceRecordRef.GetTable(SourceRecord);

        // [GIVEN] the database row is renamed (as OnBeforeModifyRecord does), so the buffer's RecordId is now stale
        // while the row keeps the same SystemId
        RenamedDestination.Get(DestinationRecord."Primary Key");
        RenamedDestination.Rename(CopyStr('R' + Format(LibraryRandomInt()), 1, MaxStrLen(RenamedDestination."Primary Key")));

        // [WHEN] the after-transfer restore runs against the stale-key buffer
        LibraryMasterDataMgt.HandleOnAfterTransferRecordFields(SourceRecordRef, DestinationRecordRef);

        // [THEN] the blob is still restored byte-exact, reloaded via the stable SystemId rather than the renamed key
        Clear(TempBlob);
        DestBlobFieldRef := DestinationRecordRef.Field(DestinationRecord.FieldNo("Test Blob"));
        TempBlob.FromFieldRef(DestBlobFieldRef);
        Assert.IsTrue(TempBlob.HasValue(), 'The blob must be restored even when the primary key was renamed');
        TempBlob.CreateInStream(BlobInStream);
        PreservedBase64 := Base64Convert.ToBase64(BlobInStream);
        Assert.AreEqual(OriginalBase64, PreservedBase64, 'A renamed key must still preserve the destination blob byte-exact');

        CleanUp();
    end;

    local procedure EnableCrossEnvForTransfer(EnvironmentName: Text)
    var
        MasterDataManagementSetup: Record "Master Data Management Setup";
    begin
        if not MasterDataManagementSetup.Get() then begin
            MasterDataManagementSetup.Init();
            MasterDataManagementSetup.Insert();
        end;
        MasterDataManagementSetup."Source Environment Name" := CopyStr(EnvironmentName, 1, MaxStrLen(MasterDataManagementSetup."Source Environment Name"));
        MasterDataManagementSetup."Is Enabled" := true;
        MasterDataManagementSetup.Modify(false);
    end;

    local procedure CreateTestTableAMapping(var IntegrationTableMapping: Record "Integration Table Mapping")
    var
        IntegrationFieldMapping: Record "Integration Field Mapping";
    begin
        IntegrationTableMapping.Init();
        IntegrationTableMapping.Name := CopyStr('MDMXENV' + Format(LibraryRandomInt()), 1, MaxStrLen(IntegrationTableMapping.Name));
        IntegrationTableMapping.Type := IntegrationTableMapping.Type::"Master Data Management";
        IntegrationTableMapping."Table ID" := Database::"MDM Test Table A";
        IntegrationTableMapping."Integration Table ID" := Database::"MDM Test Table A";
        IntegrationTableMapping."Integration Table UID Fld. No." := 2000000000; // SystemId
        IntegrationTableMapping."Int. Tbl. Modified On Fld. No." := 2000000003; // SystemModifiedAt
        IntegrationTableMapping."Delete After Synchronization" := false;
        IntegrationTableMapping.Insert();
        // map the Media field (5) so the batch requests it and the page carries inline bytes
        IntegrationFieldMapping.Init();
        IntegrationFieldMapping."Integration Table Mapping Name" := IntegrationTableMapping.Name;
        IntegrationFieldMapping."Field No." := 5;
        IntegrationFieldMapping."Integration Table Field No." := 5;
        IntegrationFieldMapping.Insert(true);
    end;

    local procedure CreateTestTableAWithBlob(var TestTableA: Record "MDM Test Table A"; Content: Text)
    var
        BlobOutStream: OutStream;
    begin
        Clear(TestTableA);
        TestTableA."Primary Key" := CopyStr('B' + Format(LibraryRandomInt()), 1, MaxStrLen(TestTableA."Primary Key"));
        TestTableA."Test Blob".CreateOutStream(BlobOutStream, TextEncoding::UTF8);
        BlobOutStream.WriteText(Content);
        TestTableA.Insert();
    end;

    local procedure CreateTestTableAWithImage(var TestTableA: Record "MDM Test Table A"; Content: Text)
    var
        TempBlob: Codeunit "Temp Blob";
        MediaInStream: InStream;
        MediaOutStream: OutStream;
    begin
        Clear(TestTableA);
        TestTableA."Primary Key" := CopyStr('M' + Format(LibraryRandomInt()), 1, MaxStrLen(TestTableA."Primary Key"));
        TestTableA.Insert();
        TempBlob.CreateOutStream(MediaOutStream, TextEncoding::UTF8);
        MediaOutStream.WriteText(Content);
        TempBlob.CreateInStream(MediaInStream, TextEncoding::UTF8);
        TestTableA."Test Image".ImportStream(MediaInStream, 'pic.bin', 'application/octet-stream');
        TestTableA.Modify();
    end;

    local procedure SeedContactRelation(RelationNo: Code[20]) SourceContact: Record Contact
    var
        ContactBusinessRelation: Record "Contact Business Relation";
    begin
        SourceContact.Init();
        SourceContact."No." := UniqueCode();
        SourceContact.Insert();
        ContactBusinessRelation.Init();
        ContactBusinessRelation."Contact No." := SourceContact."No.";
        ContactBusinessRelation."Business Relation Code" := 'MDMTEST';
        ContactBusinessRelation."Link to Table" := ContactBusinessRelation."Link to Table"::Customer;
        ContactBusinessRelation."No." := RelationNo;
        ContactBusinessRelation.Insert();
    end;

    local procedure UniqueCode(): Code[20]
    begin
        exit(CopyStr(DelChr(Format(CreateGuid()), '=', '{}-'), 1, 20));
    end;

    local procedure Initialize()
    var
        MasterDataManagementSetup: Record "Master Data Management Setup";
        ExperienceTierSetup: Record "Experience Tier Setup";
        InProcessTransport: Codeunit "MDM In-Process Transport";
        LibraryMasterDataMgt: Codeunit "Library - Master Data Mgt.";
        PagingConfig: Codeunit "MDM Test Paging Config";
        ApplicationAreaMgmtFacade: Codeunit "Application Area Mgmt. Facade";
    begin
        // MDM pages are ApplicationArea = Suite; the NAV CI harness defaults to Basic, hiding them, so force Essential.
        ApplicationAreaMgmtFacade.SaveExperienceTierCurrentCompany(ExperienceTierSetup.FieldCaption(Essential));
        InProcessTransport.Deactivate();
        PagingConfig.Deactivate(); // a paging test that failed before its CleanUp must not leak its forced page cap into later tests
        LibraryMasterDataMgt.ApproveCrossEnvPrivacyNotice(); // the source API is consent-gated; approve for the gated paths
        // SetSourceEnvironmentName validates the setup, which schedules the detector job and commits, so a mapping
        // created earlier in a test survives AutoRollback; clear leftovers to keep tests independent.
        DeleteTestArtifacts();
        if not MasterDataManagementSetup.Get() then begin
            MasterDataManagementSetup.Init();
            MasterDataManagementSetup.Insert();
        end;
        MasterDataManagementSetup."Source Environment Name" := '';
        MasterDataManagementSetup.Modify(false);
        // Setup commits survive AutoRollback, so remove a connection and credentials left by an earlier test through the
        // setup's own cleanup, which also deletes them from Isolated Storage; otherwise the wizard opens in certificate
        // mode for tests that enter a client secret.
        LibraryMasterDataMgt.ClearCrossEnvConnection();
    end;

    [ConfirmHandler]
    procedure ConfirmHandlerYes(Question: Text; var Reply: Boolean)
    begin
        Reply := true;
    end;

    [ConfirmHandler]
    procedure ConfirmHandlerNo(Question: Text; var Reply: Boolean)
    begin
        Reply := false;
    end;

    [ConfirmHandler]
    procedure RecordingConfirmHandlerNo(Question: Text; var Reply: Boolean)
    begin
        ConfirmQuestions.Add(Question);
        Reply := false;
    end;

    [MessageHandler]
    procedure ConnectionTestedMessageHandler(Message: Text[1024])
    begin
        Assert.IsTrue(StrPos(Message, 'Successfully connected to the source environment') = 1, 'Unexpected message: ' + Message);
    end;

    [MessageHandler]
    procedure CertificateCreatedMessageHandler(Message: Text[1024])
    begin
        Assert.IsTrue(StrPos(Message, 'Business Central created a certificate') = 1, 'Unexpected message: ' + Message);
    end;

    [ConfirmHandler]
    procedure AcceptCertificateRecommendationConfirmHandler(Question: Text; var Reply: Boolean)
    begin
        ConfirmQuestions.Add(Question);
        Reply := StrPos(Question, 'Microsoft recommends using a certificate') = 1;
    end;

    [PageHandler]
    procedure ReopenedSetupPageShowsSameEnvHandler(var SetupPage: TestPage "Master Data Management Setup")
    begin
        // The Clear Cross-Environment Setup action reopens the setup page to reapply field visibility. The reopened page
        // must show the same-environment source company field and hide the cross-environment source fields.
        Assert.IsTrue(SetupPage."Company Name".Visible(), 'Same-environment source company field should be visible after clearing cross-environment setup');
        Assert.IsFalse(SetupPage."Source Company Name".Visible(), 'Cross-environment source company field should be hidden after clearing cross-environment setup');
    end;

    local procedure CleanUp()
    var
        MasterDataManagementSetup: Record "Master Data Management Setup";
        InProcessTransport: Codeunit "MDM In-Process Transport";
        LibraryMasterDataMgt: Codeunit "Library - Master Data Mgt.";
        PagingConfig: Codeunit "MDM Test Paging Config";
    begin
        InProcessTransport.Deactivate();
        PagingConfig.Deactivate(); // also resets the certificate hooks
        // A test's last expected error can roll back a setup row that Initialize inserted, so there may be nothing to reset.
        if MasterDataManagementSetup.Get() then begin
            MasterDataManagementSetup."Source Environment Name" := '';
            MasterDataManagementSetup.Modify(false);
        end;
        LibraryMasterDataMgt.ClearCrossEnvConnection(); // removes stored credentials from Isolated Storage, not just their keys
        DeleteTestArtifacts();
    end;

    local procedure DeleteTestArtifacts()
    var
        IntegrationTableMapping: Record "Integration Table Mapping";
        IntegrationFieldMapping: Record "Integration Field Mapping";
        TestTableA: Record "MDM Test Table A";
    begin
        IntegrationFieldMapping.SetFilter("Integration Table Mapping Name", 'MDMXENV*');
        IntegrationFieldMapping.DeleteAll();
        IntegrationTableMapping.SetFilter(Name, 'MDMXENV*');
        IntegrationTableMapping.DeleteAll();
        TestTableA.DeleteAll(); // deterministic LibraryRandom keys collide across tests; the setup commit survives rollback
    end;

    local procedure CreateMinimalCustomerMapping(var IntegrationTableMapping: Record "Integration Table Mapping")
    begin
        IntegrationTableMapping.Init();
        IntegrationTableMapping.Name := CopyStr('MDMXENV' + Format(LibraryRandomInt()), 1, MaxStrLen(IntegrationTableMapping.Name));
        IntegrationTableMapping.Type := IntegrationTableMapping.Type::"Master Data Management";
        IntegrationTableMapping."Table ID" := Database::Customer;
        IntegrationTableMapping."Integration Table ID" := Database::Customer;
        IntegrationTableMapping."Integration Table UID Fld. No." := 2000000000; // SystemId
        IntegrationTableMapping."Int. Tbl. Modified On Fld. No." := 2000000003; // SystemModifiedAt
        IntegrationTableMapping."Delete After Synchronization" := false;
        IntegrationTableMapping.Insert();
    end;

    // Insert-only (no scheduling): the test lab can't schedule background jobs.
    local procedure InsertReadyJobQueueEntry(ObjectIdToRun: Integer; RecordIdToProcess: RecordId; RecurringJob: Boolean): Guid
    var
        JobQueueEntry: Record "Job Queue Entry";
    begin
        JobQueueEntry.Init();
        JobQueueEntry.ID := CreateGuid();
        JobQueueEntry."Object Type to Run" := JobQueueEntry."Object Type to Run"::Codeunit;
        JobQueueEntry."Object ID to Run" := ObjectIdToRun;
        JobQueueEntry."Record ID to Process" := RecordIdToProcess;
        JobQueueEntry."Recurring Job" := RecurringJob;
        JobQueueEntry.Status := JobQueueEntry.Status::Ready;
        JobQueueEntry.Insert(false);
        exit(JobQueueEntry.ID);
    end;

    local procedure ContainsSystemId(var SourceRecordRef: RecordRef; SystemIdValue: Guid): Boolean
    begin
        if SourceRecordRef.FindSet() then
            repeat
                if Format(SourceRecordRef.Field(SourceRecordRef.SystemIdNo()).Value()) = Format(SystemIdValue) then
                    exit(true);
            until SourceRecordRef.Next() = 0;
        exit(false);
    end;

    local procedure CollectSystemIds(var SourceRecordRef: RecordRef; var CollectedSystemIds: List of [Guid])
    var
        SystemIdValue: Guid;
    begin
        // Record every occurrence (no de-dup) so a record returned on two pages makes the count exceed the seeded set.
        if SourceRecordRef.FindSet() then
            repeat
                SystemIdValue := SourceRecordRef.Field(SourceRecordRef.SystemIdNo()).Value();
                CollectedSystemIds.Add(SystemIdValue);
            until SourceRecordRef.Next() = 0;
    end;

    local procedure LibraryRandomText(): Text
    var
        LibraryRandomCu: Codeunit "Library - Random";
    begin
        exit(LibraryRandomCu.RandText(20));
    end;

    local procedure LibraryRandomInt(): Integer
    var
        LibraryRandomCu: Codeunit "Library - Random";
    begin
        exit(LibraryRandomCu.RandIntInRange(1, 999999));
    end;

    local procedure SetCrossEnvConnectionDetails()
    var
        MasterDataManagementSetup: Record "Master Data Management Setup";
    begin
        MasterDataManagementSetup.Get();
        MasterDataManagementSetup.Validate("Source Environment Name", 'CONTOSO-PROD');
        MasterDataManagementSetup."Source Company Name" := 'CRONUS';
        MasterDataManagementSetup."Source OAuth Client Id" := '11111111-2222-3333-4444-555555555555';
        MasterDataManagementSetup.Modify(false);
    end;

    // A self-signed certificate is generated on first use, so no certificate, private key, or password is checked in.
    local procedure GetTestCertificateBase64(): Text
    begin
        EnsureTestCertificate();
        exit(TestCertificatePfxBase64);
    end;

    // The public part of the GetTestCertificateBase64 certificate, without the private key.
    local procedure GetTestPublicCertificateBase64(): Text
    begin
        EnsureTestCertificate();
        exit(TestCertificatePublicBase64);
    end;

    local procedure GetTestCertificatePassword(): SecretText
    begin
        EnsureTestCertificate();
        exit(TestCertificatePassword);
    end;

    local procedure GetTestCertificateThumbprint(): Text
    begin
        EnsureTestCertificate();
        exit(TestCertificateThumbprint);
    end;

    local procedure GetTestExpiredCertificateBase64(): Text
    var
        PublicCertificateBase64: Text;
    begin
        EnsureTestCertificate();
        exit(CreateSelfSignedCertificate(CreateDateTime(CalcDate('<-2Y>', Today()), 0T), CreateDateTime(CalcDate('<-1Y>', Today()), 0T), PublicCertificateBase64));
    end;

    local procedure EnsureTestCertificate()
    var
        X509Certificate2: Codeunit X509Certificate2;
        NoPassword: SecretText;
    begin
        if TestCertificatePfxBase64 <> '' then
            exit;
        TestCertificatePassword := SecretStrSubstNo(DelChr(Format(CreateGuid()), '=', '{}-'));
        TestCertificatePfxBase64 := CreateSelfSignedCertificate(CreateDateTime(CalcDate('<-1D>', Today()), 0T), CreateDateTime(CalcDate('<+1Y>', Today()), 0T), TestCertificatePublicBase64);
        X509Certificate2.GetCertificateThumbprint(TestCertificatePublicBase64, NoPassword, TestCertificateThumbprint);
    end;

    // Returns a password-protected PKCS#12 (.pfx) with a fresh RSA private key; PublicCertificateBase64 receives the
    // DER-encoded public part.
    [NonDebuggable]
    local procedure CreateSelfSignedCertificate(NotBefore: DateTime; NotAfter: DateTime; var PublicCertificateBase64: Text): Text
    var
        CertificateRequest: Codeunit CertificateRequest;
        X509Certificate2: Codeunit X509Certificate2;
        PrivateKeyXml: SecretText;
    begin
        CertificateRequest.InitializeRSA(2048, true, PrivateKeyXml);
        CertificateRequest.InitializeCertificateRequestUsingRSA('CN=MDM Cross-Environment Test', Enum::"Hash Algorithm"::SHA256, Enum::"RSA Signature Padding"::Pkcs1);
        CertificateRequest.CreateSelfSigned(NotBefore, NotAfter, Enum::"X509 Content Type"::Cert, PublicCertificateBase64);
        exit(X509Certificate2.CreateFromPemAndExportAsBase64(PublicCertificateBase64, PrivateKeyXml, TestCertificatePassword));
    end;

    // Returns a PKCS#12 (.pfx) whose private key can be read without a password: the test certificate exported again
    // without its password.
    [NonDebuggable]
    local procedure CreateCertificateWithoutPassword() CertificateBase64: Text
    var
        X509Certificate2: Codeunit X509Certificate2;
    begin
        CertificateBase64 := GetTestCertificateBase64();
        X509Certificate2.VerifyCertificate(CertificateBase64, GetTestCertificatePassword(), Enum::"X509 Content Type"::Pkcs12);
    end;

    [TryFunction]
    [NonDebuggable]
    local procedure TryReadPrivateKeyWithoutPassword(CertificateBase64: Text)
    var
        X509Certificate2: Codeunit X509Certificate2;
        NoPassword: SecretText;
    begin
        X509Certificate2.HasPrivateKey(CertificateBase64, NoPassword);
    end;

    local procedure GetPublicCertificateThumbprint(PublicCertificateBase64: Text) Thumbprint: Text
    var
        X509Certificate2: Codeunit X509Certificate2;
        NoPassword: SecretText;
    begin
        X509Certificate2.GetCertificateThumbprint(PublicCertificateBase64, NoPassword, Thumbprint);
    end;
}
