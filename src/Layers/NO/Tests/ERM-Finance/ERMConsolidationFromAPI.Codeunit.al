codeunit 134105 "ERM Consolidation from API"
{
    Subtype = Test;
    TestPermissions = Disabled;
    EventSubscriberInstance = Manual;

    var
        LibrarySetupStorage: Codeunit "Library - Setup Storage";
        LibraryERM: Codeunit "Library - ERM";
        LibraryERMCountryData: Codeunit "Library - ERM Country Data";
        Assert: Codeunit Assert;
        MockScenario: Option Simple,EntryAtClosingDate;
        Initialized: Boolean;
        EntryNo: Integer;
        BCApiUrlExpectedValidErr: Label 'The Business Central API URL should be accepted.';
        BCApiUrlExpectedRejectedErr: Label 'The URL should be rejected because it does not point to the Business Central API.';
        StoredTokenExpectedNotUsedErr: Label 'The stored token should not be used for this business unit.';
        StoredTokenExpectedUsedErr: Label 'The stored token should be used for this business unit.';
        UrlNotBCApiErr: Label 'The URL must use HTTPS and point to the %1 API (%2).', Comment = '%1 - Product name, %2 - Host name of the API';
        BusinessUnitUrlNotBCApiErr: Label 'The %1 of business unit %2 must use HTTPS and point to the %3 API (%4).', Comment = '%1 - Caption of the API URL field, %2 - Business unit code, %3 - Product name, %4 - Host name of the API';
        BusinessCentralApiHostTok: Label 'api.businesscentral.dynamics.com', Locked = true;

    trigger OnRun()
    begin
    end;

    [Test]
    procedure EntriesConsolidatedFromOneCompany()
    var
        ConsolidationProcess: Record "Consolidation Process";
        BusinessUnit: Record "Business Unit";
        BusUnitConsolidationData: Record "Bus. Unit Consolidation Data";
        SettledVATPeriod: Record "Settled VAT Period";
        ERMConsolidationFromAPI: Codeunit "ERM Consolidation from API";
        ImportConsolidationFromAPI: Codeunit "Import Consolidation from API";
        Consolidate: Codeunit Consolidate;
    begin
        // [SCENARIO] A consolidation company with a business unit B01 imports from API it's data. It should be properly consolidated by aggregating each account to an entry.
        Initialize();
        SettledVATPeriod.ModifyAll(Closed, false);
        // [GIVEN] The consolidation company has the same GL Accounts as the business unit
        InsertMockGLAccounts();
        // [GIVEN] Business unit with three entries: 2 for a credit account and 1 for a debit account (balancing out).
        ERMConsolidationFromAPI.SetSimpleScenarioMocks();
        BindSubscription(ERMConsolidationFromAPI);
        // [GIVEN] A Consolidation Process is created
        ConsolidationProcess."Document No." := 'CNS01';
        ConsolidationProcess."Starting Date" := 20230105D;
        ConsolidationProcess."Ending Date" := 20230315D;
        ConsolidationProcess.Status := ConsolidationProcess.Status::NotStarted;
        ConsolidationProcess.Insert();
        BusinessUnit."Consolidation %" := 100;
        BusinessUnit.Code := 'BU01';
        BusinessUnit."Default Data Import Method" := BusinessUnit."Default Data Import Method"::API;
        BusinessUnit."BC API URL" := 'https://api.fakebc.dynamics.com/';
        BusinessUnit."External Company Name" := 'SampleCompany';
        BusinessUnit."External Company Id" := 'fe51fd61-5b9e-4a42-a6b0-e61af5469daa';
        BusinessUnit.Insert();
        // [WHEN] Running the consolidation
        ImportConsolidationFromAPI.ImportConsolidationDataForBusinessUnit(ConsolidationProcess, BusinessUnit, BusUnitConsolidationData);
        BusUnitConsolidationData.GetConsolidate(Consolidate);
        Consolidate.Run(BusinessUnit);
        // [THEN] The consolidation entries for both accounts should have the totals
        VerifyConsolidatedGLEntries();
        UnbindSubscription(ERMConsolidationFromAPI);
    end;

    [Test]
    procedure EntriesPostedAtClosingDatesFail()
    var
        ConsolidationProcess: Record "Consolidation Process";
        BusinessUnit: Record "Business Unit";
        BusUnitConsolidationData: Record "Bus. Unit Consolidation Data";
        ERMConsolidationFromAPI: Codeunit "ERM Consolidation from API";
        ImportConsolidationFromAPI: Codeunit "Import Consolidation from API";
    begin
        // [SCENARIO] A consolidation company with a business unit B01 imports from API it's data.
        // The other company has a GL entry posted at a closing date of an account period of that company.
        Initialize();
        // [GIVEN] The consolidation company has the same GL Accounts as the business unit
        InsertMockGLAccounts();
        // [GIVEN] The business unit has a GL entry posted at a closing date of an account period
        ERMConsolidationFromAPI.SetEntryAtClosingDateScenarioMocks();
        BindSubscription(ERMConsolidationFromAPI);
        // [GIVEN] A Consolidation Process is created
        ConsolidationProcess."Document No." := 'CNS01';
        ConsolidationProcess."Starting Date" := 20230105D;
        ConsolidationProcess."Ending Date" := 20230315D;
        ConsolidationProcess.Status := ConsolidationProcess.Status::NotStarted;
        ConsolidationProcess.Insert();
        BusinessUnit."Consolidation %" := 100;
        BusinessUnit.Code := 'BU01';
        BusinessUnit."Default Data Import Method" := BusinessUnit."Default Data Import Method"::API;
        BusinessUnit."BC API URL" := 'https://api.fakebc.dynamics.com/';
        BusinessUnit."External Company Name" := 'SampleCompany';
        BusinessUnit."External Company Id" := 'fe51fd61-5b9e-4a42-a6b0-e61af5469daa';
        BusinessUnit.Insert();
        // [WHEN]  Running the consolidation
        // [THEN] It should fail with an error
        asserterror ImportConsolidationFromAPI.ImportConsolidationDataForBusinessUnit(ConsolidationProcess, BusinessUnit, BusUnitConsolidationData);
        UnbindSubscription(ERMConsolidationFromAPI);
    end;

    [Test]
    procedure ValidateBCUrlAcceptsBusinessCentralApiUrl()
    var
        ImportConsolidationFromAPI: Codeunit "Import Consolidation from API";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 666911] A URL that points to the Business Central API host over HTTPS is accepted
        Initialize();

        // [WHEN] Validating a Business Central API URL "U"
        // [THEN] "U" is accepted
        Assert.IsTrue(ImportConsolidationFromAPI.ValidateBCUrl(BCApiUrlForTenant(CreateGuid())), BCApiUrlExpectedValidErr);
    end;

    [Test]
    procedure ValidateBCUrlRejectsNonBusinessCentralHost()
    var
        ImportConsolidationFromAPI: Codeunit "Import Consolidation from API";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 666911] A URL whose host is not the Business Central API host is rejected without asking the user
        Initialize();

        // [WHEN] Validating a URL "U" on another host
        // [THEN] "U" is rejected and no confirmation is shown
        Assert.IsFalse(ImportConsolidationFromAPI.ValidateBCUrl('https://contoso.example/v2.0/' + TenantIdText(CreateGuid()) + '/Production/'), BCApiUrlExpectedRejectedErr);
    end;

    [Test]
    procedure ValidateBCUrlRejectsBusinessCentralDomainOutsideHost()
    var
        ImportConsolidationFromAPI: Codeunit "Import Consolidation from API";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 666911] A URL that only mentions the Business Central domain outside of its host is rejected
        Initialize();

        // [WHEN] Validating a URL "U" on another host with the Business Central domain in the query
        // [THEN] "U" is rejected
        Assert.IsFalse(ImportConsolidationFromAPI.ValidateBCUrl('https://contoso.example/v2.0/' + TenantIdText(CreateGuid()) + '/?ref=api.businesscentral.dynamics.com'), BCApiUrlExpectedRejectedErr);
    end;

    [Test]
    procedure ValidateBCUrlRejectsHostStartingWithBusinessCentralDomain()
    var
        ImportConsolidationFromAPI: Codeunit "Import Consolidation from API";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 666911] A URL whose host only starts with the Business Central API host is rejected
        Initialize();

        // [WHEN] Validating a URL "U" on a host that extends the Business Central API host
        // [THEN] "U" is rejected
        Assert.IsFalse(ImportConsolidationFromAPI.ValidateBCUrl('https://api.businesscentral.dynamics.com.contoso.example/v2.0/' + TenantIdText(CreateGuid()) + '/Production/'), BCApiUrlExpectedRejectedErr);
    end;

    [Test]
    [HandlerFunctions('StoredTokenAcceptedHttpClientHandler')]
    procedure StoredTokenNotSentToNonBusinessCentralUrl()
    var
        BusinessUnit: Record "Business Unit";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 666911] The stored token is not sent when the business unit URL does not point to the Business Central API
        Initialize();

        // [GIVEN] Business unit "B" with a stored token accepted by the Business Central API
        CreateBusinessUnitWithStoredToken(BusinessUnit, CreateGuid());
        VerifyStoredTokenUsed(BusinessUnit);

        // [GIVEN] The URL of "B" points to another host
        BusinessUnit."BC API URL" := 'https://contoso.example/v2.0/' + TenantIdText(BusinessUnit."AAD Tenant ID") + '/Production/';

        // [WHEN] Checking whether the stored token of "B" is valid
        // [THEN] The token is reported as not valid
        VerifyStoredTokenNotUsed(BusinessUnit);
    end;

    [Test]
    [HandlerFunctions('StoredTokenAcceptedHttpClientHandler')]
    procedure StoredTokenRemovedWhenBCApiUrlChanges()
    var
        BusinessUnit: Record "Business Unit";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 666911] The stored token is removed when the business unit URL changes
        Initialize();

        // [GIVEN] Business unit "B" with a stored token accepted by the Business Central API
        CreateBusinessUnitWithStoredToken(BusinessUnit, CreateGuid());
        VerifyStoredTokenUsed(BusinessUnit);

        // [WHEN] The BC API URL of "B" is changed
        BusinessUnit.Validate("BC API URL", BCApiUrlForTenant(BusinessUnit."AAD Tenant ID") + 'Sandbox/');

        // [THEN] The stored token is no longer used (the mocked endpoint would accept it)
        VerifyStoredTokenNotUsed(BusinessUnit);
    end;

    [Test]
    [HandlerFunctions('StoredTokenAcceptedHttpClientHandler')]
    procedure StoredTokenRemovedWhenAADTenantIdChanges()
    var
        BusinessUnit: Record "Business Unit";
        OriginalTenantId: Guid;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 666911] The stored token of the previous tenant is removed when the business unit tenant changes
        Initialize();

        // [GIVEN] Business unit "B" with a stored token for tenant "T1" accepted by the Business Central API
        OriginalTenantId := CreateGuid();
        CreateBusinessUnitWithStoredToken(BusinessUnit, OriginalTenantId);
        VerifyStoredTokenUsed(BusinessUnit);

        // [WHEN] The Microsoft Entra tenant ID of "B" is changed to "T2"
        BusinessUnit.Validate("AAD Tenant ID", CreateGuid());

        // [THEN] The stored token for "T1" is no longer used (the mocked endpoint would accept it)
        VerifyStoredTokenNotUsedForTenant(BusinessUnit, OriginalTenantId);
    end;

    [Test]
    procedure GetCurrencyFactorFailsForNonBusinessCentralUrl()
    var
        BusinessUnit: Record "Business Unit";
        ImportConsolidationFromAPI: Codeunit "Import Consolidation from API";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 666911] Getting the currency factor fails with a URL error when the business unit URL does not point to the Business Central API
        Initialize();

        // [GIVEN] Business unit "B" imported by API with a URL on another host
        CreateBusinessUnitWithNonBusinessCentralUrl(BusinessUnit);

        // [WHEN] Getting the currency factor from "B"
        asserterror ImportConsolidationFromAPI.GetCurrencyFactorFromBusinessUnit(BusinessUnit);

        // [THEN] An error says that the URL of "B" must point to the Business Central API
        VerifyBusinessUnitUrlRejectedError(BusinessUnit);
    end;

    [Test]
    procedure ValidateBusinessUnitsToConsolidateFailsForNonBusinessCentralUrl()
    var
        BusinessUnit: Record "Business Unit";
        TempBusinessUnit: Record "Business Unit" temporary;
        ConsolidateBusinessUnits: Codeunit "Consolidate Business Units";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 666911] Starting a consolidation fails with a URL error instead of a missing access error when the business unit URL does not point to the Business Central API
        Initialize();

        // [GIVEN] Business unit "B" imported by API with a URL on another host, selected for consolidation
        CreateBusinessUnitWithNonBusinessCentralUrl(BusinessUnit);
        TempBusinessUnit := BusinessUnit;
        TempBusinessUnit.Consolidate := true;
        TempBusinessUnit.Insert();

        // [WHEN] Validating the business units to consolidate
        asserterror ConsolidateBusinessUnits.ValidateBusinessUnitsToConsolidate(TempBusinessUnit, false);

        // [THEN] An error says that the URL of "B" must point to the Business Central API
        VerifyBusinessUnitUrlRejectedError(BusinessUnit);
    end;

    [Test]
    procedure ImportFailsForNonBusinessCentralUrl()
    var
        ConsolidationProcess: Record "Consolidation Process";
        BusinessUnit: Record "Business Unit";
        TempBusUnitConsolidationData: Record "Bus. Unit Consolidation Data";
        ImportConsolidationFromAPI: Codeunit "Import Consolidation from API";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 666911] Importing consolidation data fails before any request is sent when the business unit URL does not point to the Business Central API
        Initialize();

        // [GIVEN] Business unit "B" imported by API with a URL on another host
        CreateBusinessUnitWithNonBusinessCentralUrl(BusinessUnit);

        // [GIVEN] A consolidation process
        CreateConsolidationProcess(ConsolidationProcess);

        // [WHEN] Importing consolidation data for "B"
        asserterror ImportConsolidationFromAPI.ImportConsolidationDataForBusinessUnit(ConsolidationProcess, BusinessUnit, TempBusUnitConsolidationData);

        // [THEN] An error says that the URL must point to the Business Central API
        VerifyUrlRejectedError();
    end;

    local procedure Initialize()
    var
        ConsolidationProcess: Record "Consolidation Process";
        BusUnitInConsProcess: Record "Bus. Unit In Cons. Process";
        GLAccount: Record "G/L Account";
        GLEntry: Record "G/L Entry";
        BusinessUnit: Record "Business Unit";
        Field: Record Field;
        GLBookEntryRecordRef: RecordRef;
        EnvironmentInformation: Codeunit "Environment Information";
    begin
        LibrarySetupStorage.Restore();
        BusUnitInConsProcess.DeleteAll();
        ConsolidationProcess.DeleteAll();
        GLAccount.DeleteAll();
        GLEntry.DeleteAll();
        BusinessUnit.DeleteAll();
        if EnvironmentInformation.GetApplicationFamily() = 'IT' then
            if Field.Get(12144, 1) then begin // "GL Book Entry"
                GLBookEntryRecordRef.Open(12144);
                GLBookEntryRecordRef.DeleteAll();
            end;

        if Initialized then
            exit;

        LibraryERMCountryData.UpdateGeneralLedgerSetup();
        LibraryERMCountryData.UpdateJournalTemplMandatory(false);
        LibrarySetupStorage.SaveGeneralLedgerSetup();
        Initialized := true;
    end;

    local procedure CreateBusinessUnitWithStoredToken(var BusinessUnit: Record "Business Unit"; TenantId: Guid)
    var
        ImportConsolidationFromAPI: Codeunit "Import Consolidation from API";
    begin
        LibraryERM.CreateBusinessUnit(BusinessUnit);
        BusinessUnit."Default Data Import Method" := BusinessUnit."Default Data Import Method"::API;
        BusinessUnit."AAD Tenant ID" := TenantId;
        BusinessUnit."BC API URL" := CopyStr(BCApiUrlForTenant(TenantId), 1, MaxStrLen(BusinessUnit."BC API URL"));
        BusinessUnit.Modify();
        ImportConsolidationFromAPI.AcquireTokenAndStoreInIsolatedStorage(BusinessUnit);
    end;

    local procedure CreateBusinessUnitWithNonBusinessCentralUrl(var BusinessUnit: Record "Business Unit")
    begin
        LibraryERM.CreateBusinessUnit(BusinessUnit);
        BusinessUnit."Default Data Import Method" := BusinessUnit."Default Data Import Method"::API;
        BusinessUnit."AAD Tenant ID" := CreateGuid();
        BusinessUnit."BC API URL" := CopyStr(NonBusinessCentralApiUrlForTenant(BusinessUnit."AAD Tenant ID"), 1, MaxStrLen(BusinessUnit."BC API URL"));
        BusinessUnit."External Company Id" := CreateGuid();
        BusinessUnit.Modify();
    end;

    local procedure CreateConsolidationProcess(var ConsolidationProcess: Record "Consolidation Process")
    begin
        ConsolidationProcess."Document No." := 'CNS01';
        ConsolidationProcess."Starting Date" := 20230105D;
        ConsolidationProcess."Ending Date" := 20230315D;
        ConsolidationProcess.Status := ConsolidationProcess.Status::NotStarted;
        ConsolidationProcess.Insert();
    end;

    local procedure InsertMockGLAccounts()
    var
        GLAccount: Record "G/L Account";
    begin
        GLAccount."No." := '1000';
        GLAccount.Insert();
        GLAccount."No." := '2000';
        GLAccount.Insert();
    end;

    local procedure GLEntryJSON(AccountNo: Text; CreditAmount: Decimal; DebitAmount: Decimal): Text
    begin
        EntryNo += 1;
        exit('{"entryNumber": ' + Format(EntryNo) + ' , "postingDate": "2023-01-15", "accountNumber": "' + AccountNo + '", "creditAmount": ' + Format(CreditAmount) + ', "debitAmount": ' + Format(DebitAmount) + ', "additionalCurrencyCreditAmount": 0, "additionalCurrencyDebitAmount": 0, "dimensionSetLines": []}');
    end;

    local procedure GLAccountJSON(AccountNo: Text): Text
    begin
        exit('{"number": "' + AccountNo + '", "consolidationTranslationMethod": "Average Rate (Manual)", "consolidationDebitAccount": "", "consolidationCreditAccount": ""}');
    end;

    local procedure BCApiUrlForTenant(TenantId: Guid): Text
    begin
        exit('https://api.businesscentral.dynamics.com/v2.0/' + TenantIdText(TenantId) + '/Production/');
    end;

    local procedure TenantIdText(TenantId: Guid): Text
    begin
        exit(LowerCase(Format(TenantId, 0, 4)));
    end;

    local procedure NonBusinessCentralApiUrlForTenant(TenantId: Guid): Text
    begin
        exit('https://contoso.example/v2.0/' + TenantIdText(TenantId) + '/Production/');
    end;

    internal procedure SetSimpleScenarioMocks()
    begin
        MockScenario := MockScenario::Simple;
    end;

    internal procedure SetEntryAtClosingDateScenarioMocks()
    begin
        MockScenario := MockScenario::EntryAtClosingDate;
    end;

    local procedure VerifyConsolidatedGLEntries()
    var
        GLEntry: Record "G/L Entry";
    begin
        GLEntry.SetRange("G/L Account No.", '1000');
        GLEntry.FindFirst();
        Assert.AreEqual(100, GLEntry."Credit Amount", 'Expected 100 in Credit Amount for G/L Account 1000');
        GLEntry.SetRange("G/L Account No.", '2000');
        GLEntry.FindFirst();
        Assert.AreEqual(100, GLEntry."Debit Amount", 'Expected 100 in Debit Amount for G/L Account 2000');
    end;

    local procedure VerifyStoredTokenNotUsed(BusinessUnit: Record "Business Unit")
    var
        ImportConsolidationFromAPI: Codeunit "Import Consolidation from API";
    begin
        Assert.IsFalse(ImportConsolidationFromAPI.IsStoredTokenValidForBusinessUnit(BusinessUnit), StoredTokenExpectedNotUsedErr);
    end;

    local procedure VerifyStoredTokenNotUsedForTenant(BusinessUnit: Record "Business Unit"; TenantId: Guid)
    begin
        BusinessUnit."AAD Tenant ID" := TenantId;
        VerifyStoredTokenNotUsed(BusinessUnit);
    end;

    local procedure VerifyStoredTokenUsed(BusinessUnit: Record "Business Unit")
    var
        ImportConsolidationFromAPI: Codeunit "Import Consolidation from API";
    begin
        Assert.IsTrue(ImportConsolidationFromAPI.IsStoredTokenValidForBusinessUnit(BusinessUnit), StoredTokenExpectedUsedErr);
    end;

    local procedure VerifyBusinessUnitUrlRejectedError(BusinessUnit: Record "Business Unit")
    begin
        Assert.ExpectedError(StrSubstNo(BusinessUnitUrlNotBCApiErr, BusinessUnit.FieldCaption("BC API URL"), BusinessUnit.Code, ProductName.Short(), BusinessCentralApiHostTok));
    end;

    local procedure VerifyUrlRejectedError()
    begin
        Assert.ExpectedError(StrSubstNo(UrlNotBCApiErr, ProductName.Short(), BusinessCentralApiHostTok));
    end;

    [HttpClientHandler]
    procedure StoredTokenAcceptedHttpClientHandler(Request: TestHttpRequestMessage; var Response: TestHttpResponseMessage): Boolean
    begin
        Response.HttpStatusCode := 200;
        exit(false);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Import Consolidation from API", 'OnBeforeGetGLSetup', '', false, false)]
    local procedure OnBeforeGetGLSetup(var IsHandled: Boolean; var Response: Text)
    begin
        case MockScenario of
            MockScenario::Simple, MockScenario::EntryAtClosingDate:
                Response := '{"value": [{"additionalReportingCurrency": "", "localCurrencyCode": "GBP", "allowQueryFromConsolidation": true}]}';
        end;
        IsHandled := true;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Import Consolidation from API", 'OnBeforeGetCurrencyExchangeRates', '', false, false)]
    local procedure OnBeforeGetCurrencyExchangeRates(CurrencyFilter: Text; EndingDate: Date; var IsHandled: Boolean; var Response: Text)
    begin
        case MockScenario of
            MockScenario::Simple, MockScenario::EntryAtClosingDate:
                Response := '{"value": []}';
        end;
        IsHandled := true;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Import Consolidation from API", 'OnBeforeGetGLEntries', '', false, false)]
    local procedure OnBeforeGetGLEntries(DateFilter: Text; AccountNoFilter: Text; var IsHandled: Boolean; var Response: Text)
    begin
        case MockScenario of
            MockScenario::Simple, MockScenario::EntryAtClosingDate:
                Response := '{"value": [' + GLEntryJSON('1000', 50, 0) + ', ' + GLEntryJSON('1000', 50, 0) + ', ' + GLEntryJSON('2000', 0, 100) + ']}';
        end;
        IsHandled := true;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Import Consolidation from API", 'OnBeforeGetDimensions', '', false, false)]
    local procedure OnBeforeGetDimensions(DimensionFilter: Text; var IsHandled: Boolean; var Response: Text)
    begin
        case MockScenario of
            MockScenario::Simple, MockScenario::EntryAtClosingDate:
                Response := '{"value": []}';
        end;
        IsHandled := true;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Import Consolidation from API", 'OnBeforeGetGLEntriesCountAtDate', '', false, false)]
    local procedure OnBeforeGetGLEntriesCountAtDate(GLAccountNo: Code[20]; ClosingDate: Date; var IsHandled: Boolean; var Response: Text)
    begin
        case MockScenario of
            MockScenario::Simple:
                Response := '{"@odata.count": 0}';
            MockScenario::EntryAtClosingDate:
                Response := '{"@odata.count": 1}';
        end;
        IsHandled := true;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Import Consolidation from API", 'OnBeforeGetAccountingPeriods', '', false, false)]
    local procedure OnBeforeGetAccountingPeriods(StartingDate: Date; EndingDate: Date; var IsHandled: Boolean; var Response: Text)
    begin
        case MockScenario of
            MockScenario::Simple:
                Response := '{"value": []}';
            MockScenario::EntryAtClosingDate:
                Response := '{"value": [{"startingDate": "2023-01-01", "newFiscalYear": false}]}';
        end;
        IsHandled := true;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Import Consolidation from API", 'OnBeforeGetPostingGLAccounts', '', false, false)]
    local procedure OnBeforeGetPostingGLAccounts(var IsHandled: Boolean; var Response: Text)
    begin
        case MockScenario of
            MockScenario::Simple, MockScenario::EntryAtClosingDate:
                Response := '{"value": [' + GLAccountJSON('1000') + ', ' + GLAccountJSON('2000') + ']}';
        end;
        IsHandled := true;
    end;
}
