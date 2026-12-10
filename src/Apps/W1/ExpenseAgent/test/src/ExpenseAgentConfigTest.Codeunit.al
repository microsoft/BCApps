// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Test.ExpenseAgent;

using Microsoft.ExpenseAgent;
using System.Agents;
using System.Environment.Configuration;
using System.Security.AccessControl;
using System.TestLibraries.Azure.KeyVault;
using System.TestLibraries.Security.AccessControl;

codeunit 148361 "Expense Agent Config. Test"
{
    Subtype = Test;
    TestType = UnitTest;
    TestPermissions = Disabled;
    Permissions =
        tabledata "AAD Application" = rm,
        tabledata "Access Control" = rid;

    var
        Assert: Codeunit Assert;
        LibraryTestInitialize: Codeunit "Library - Test Initialize";
        UserPermissionsLibrary: Codeunit "User Permissions Library";
        ExpenseAgentAppIdTok: Label '66efe10c-8033-403b-a86d-77c0887178ba', Locked = true;
        ExpenseAgentPermissionSetTok: Label 'Expense Agent', Locked = true;
        UnrelatedPermissionSetTok: Label 'D365 BASIC', Locked = true;
        JsonPropertyMissingErr: Label 'The %1 property is missing.', Comment = '%1 = JSON property name';
        ErpRegistrationFailedErr: Label 'We couldn''t register this environment with the Expense Agent service. Try again, and if the problem continues, contact your administrator or Microsoft support.';
        ErpUnregistrationFailedErr: Label 'We couldn''t unregister this environment from the Expense Agent service. Try again, and if the problem continues, contact your administrator or Microsoft support.';
        SignInFailedErr: Label 'We couldn''t sign in to the Expense Agent service. Try again, and if the problem continues, contact your administrator.';
        ServiceUnreachableErr: Label 'We couldn''t connect to the Expense Agent service. Try again, and if the problem continues, contact your administrator.';
        CanConfigureRequiredErr: Label 'You don''t have permission to set up Expense Agent. Ask an administrator to turn on Can Configure Agent for you in Agent Access Control in Expense Management Setup.';
        AccessDeniedErr: Label 'You don''t have access to set up Expense Agent. Contact your administrator.';
        UserNotFoundErr: Label 'You don''t have permission to set up Expense Agent. Ask an administrator to add you to Agent Access Control in Expense Management Setup with Can Configure Agent turned on, and to make sure that the authentication email of your user matches the account you sign in with.';
        TenantMismatchErr: Label 'You can''t enable or disable Expense Agent because the Microsoft Entra organization you''re signed in with doesn''t match the organization of this Business Central environment. Sign in with an account from this organization. Guest users and external administrators can''t set up Expense Agent.';
        TemporarilyUnavailableErr: Label 'The Expense Agent service couldn''t complete the request right now. Try again later.';
        AppPermissionDeniedErr: Label 'The Expense Agent application doesn''t have the permissions it needs. Ask your administrator to add the missing permissions to the Expense Agent application in Microsoft Entra Applications, or contact the developer of the extension that needs them.';
        AppPermissionDeniedDetailErr: Label 'The Expense Agent application doesn''t have %1 permission on %2 %3 "%4". Ask your administrator to add this permission to the Expense Agent application in Microsoft Entra Applications, or contact the developer of the extension that needs it.', Comment = '%1 = permission; %2 = object type; %3 = object number; %4 = object name';
        AppPermissionOtherExtensionTxt: Label 'The missing permission can also be needed by another extension, for example by code that runs when a company is opened. In that case, the developer of that extension can add the permission to the extension or change its code.';
        AppEntitlementRequiredErr: Label 'One of your installed apps doesn''t grant the necessary entitlements to the Expense Agent application. If a marketplace or custom extension needs this access, for example in code that runs when a company is opened, contact the developer of that extension. Otherwise, contact your administrator or Microsoft support. This can''t be fixed by manually assigning permission sets.';
        AppEntitlementRequiredDetailErr: Label 'One of your installed apps doesn''t grant the necessary entitlements to the Expense Agent application (%1 permission on %2 %3 "%4"). If a marketplace or custom extension needs this access, for example in code that runs when a company is opened, contact the developer of that extension. Otherwise, contact your administrator or Microsoft support. This can''t be fixed by manually assigning permission sets.', Comment = '%1 = permission; %2 = object type; %3 = object number; %4 = object name';
        AppDenialBodyTok: Label '{"status":403,"detail":"Sample service text","retryable":false,"errorCode":"%1","params":{"objectType":"%2","objectId":"%3","objectName":"%4","permission":"%5"}}', Locked = true, Comment = '%1 = service error code; %2 = object type; %3 = object ID; %4 = object name; %5 = permission';
        MockServiceBaseUrlTok: Label 'https://expense-agent.test', Locked = true;
        ErpConfigPathTok: Label '/api/v1.0/erp/config', Locked = true;
        MockResponseStatusCode: Integer;
        MockResponseBody: Text;
        MockRequestCount: Integer;
        MockRequestPath: Text;
        MockRequestType: HttpRequestType;

    [Test]
    procedure ClearingCopiedCompanyStateRemovesAgentAccessControl()
    var
        ExpenseAgentSetup: Record "Expense Agent Setup";
        ExpenseAgentAccessControl: Record "Expense Agent Access Control";
        InstallExpenseAgentSetup: Codeunit "Install Expense Agent Setup";
    begin
        // [SCENARIO 656430] Copy Company cleanup removes the copied agent access list together with the agent link
        Initialize();

        // [GIVEN] The setup is linked to an enabled agent and has an owner who can work on behalf of others and another user
        ExpenseAgentSetup.InitRecord();
        ExpenseAgentSetup.Get();
        ExpenseAgentSetup."User Security ID" := CreateGuid();
        ExpenseAgentSetup."Enable Agent" := true;
        ExpenseAgentSetup.Modify();
        InsertAccessControl(ExpenseAgentSetup, true, true);
        InsertAccessControl(ExpenseAgentSetup, false, false);

        // [WHEN] Clearing the per-company agent state, as done for a copied company
        InstallExpenseAgentSetup.ClearPerCompanyAgentState('');

        // [THEN] No access control rows remain and the agent link is cleared
        Assert.IsTrue(ExpenseAgentAccessControl.IsEmpty(), 'Copied Expense Agent access control must be removed.');
        ExpenseAgentSetup.Get();
        Assert.IsTrue(IsNullGuid(ExpenseAgentSetup."User Security ID"), 'The agent link must be cleared.');
        Assert.IsFalse(ExpenseAgentSetup."Enable Agent", 'The agent must be disabled.');
    end;

    [Test]
    procedure ActivatingWithOtherCompanyPermissionAddsCurrentCompanyPermission()
    var
        AadApplication: Record "AAD Application";
        ExpenseAgentEntraApp: Codeunit "Expense Agent Entra App Mgt.";
        OtherCompanyName: Text[30];
    begin
        // [SCENARIO 640454] Activating with another company permission adds the current company permission
        Initialize();

        // [GIVEN] Enabled Entra app "EA" has the Expense Agent permission only for company "B"
        PrepareAadApplication(AadApplication, AadApplication.State::Enabled);
        OtherCompanyName := GetOtherCompanyName();
        AssignPermission(AadApplication, ExpenseAgentPermissionSetTok, OtherCompanyName);

        // [WHEN] Activating the Expense Agent for the current company
        ExpenseAgentEntraApp.EnableAadApplicationForCurrentCompany();

        // [THEN] "EA" remains enabled and has Expense Agent permissions for both companies
        VerifyAadApplicationState(AadApplication.State::Enabled);
        VerifyPermissionExists(AadApplication, ExpenseAgentPermissionSetTok, GetCurrentCompanyName());
        VerifyPermissionExists(AadApplication, ExpenseAgentPermissionSetTok, OtherCompanyName);
    end;

    [Test]
    procedure ActivatingDisabledAppWithCurrentPermissionDoesNotDuplicatePermission()
    var
        AadApplication: Record "AAD Application";
        ExpenseAgentEntraApp: Codeunit "Expense Agent Entra App Mgt.";
    begin
        // [SCENARIO 640454] Activating a disabled Entra app preserves its existing current company permission
        Initialize();

        // [GIVEN] Disabled Entra app "EA" already has the Expense Agent permission for the current company
        PrepareAadApplication(AadApplication, AadApplication.State::Disabled);
        ExpenseAgentEntraApp.EnableAadApplicationForCurrentCompany();
        SetAadApplicationState(AadApplication.State::Disabled);

        // [WHEN] Activating the Expense Agent for the current company
        ExpenseAgentEntraApp.EnableAadApplicationForCurrentCompany();

        // [THEN] "EA" is enabled with one current company permission
        VerifyAadApplicationState(AadApplication.State::Enabled);
        VerifyPermissionCount(AadApplication, ExpenseAgentPermissionSetTok, GetCurrentCompanyName(), 1);
    end;

    [Test]
    procedure ActivatingWithUnrelatedPermissionPreservesPermission()
    var
        AadApplication: Record "AAD Application";
        ExpenseAgentEntraApp: Codeunit "Expense Agent Entra App Mgt.";
    begin
        // [SCENARIO 640454] Activating preserves an unrelated permission assigned to the Entra app user
        Initialize();

        // [GIVEN] Enabled Entra app "EA" has an unrelated permission but no Expense Agent permission
        PrepareAadApplication(AadApplication, AadApplication.State::Enabled);
        AssignPermission(AadApplication, UnrelatedPermissionSetTok, GetCurrentCompanyName());

        // [WHEN] Activating the Expense Agent for the current company
        ExpenseAgentEntraApp.EnableAadApplicationForCurrentCompany();

        // [THEN] "EA" remains enabled with both the unrelated and current Expense Agent permissions
        VerifyAadApplicationState(AadApplication.State::Enabled);
        VerifyPermissionExists(AadApplication, UnrelatedPermissionSetTok, GetCurrentCompanyName());
        VerifyPermissionExists(AadApplication, ExpenseAgentPermissionSetTok, GetCurrentCompanyName());
    end;

    [Test]
    procedure ActivatingWithGlobalPermissionAddsCurrentCompanyPermission()
    var
        AadApplication: Record "AAD Application";
        ExpenseAgentEntraApp: Codeunit "Expense Agent Entra App Mgt.";
    begin
        // [SCENARIO 640454] Activating with a global Expense Agent permission adds the current company permission
        Initialize();

        // [GIVEN] Enabled Entra app "EA" has a global Expense Agent permission
        PrepareAadApplication(AadApplication, AadApplication.State::Enabled);
        ExpenseAgentEntraApp.EnableAadApplicationForCurrentCompany();
        MakeCurrentExpenseAgentPermissionGlobal(AadApplication);

        // [WHEN] Activating the Expense Agent for the current company
        ExpenseAgentEntraApp.EnableAadApplicationForCurrentCompany();

        // [THEN] The global grant remains and an explicit current-company grant is added
        VerifyAadApplicationState(AadApplication.State::Enabled);
        VerifyPermissionExists(AadApplication, ExpenseAgentPermissionSetTok, '');
        VerifyPermissionExists(AadApplication, ExpenseAgentPermissionSetTok, GetCurrentCompanyName());
    end;

    [Test]
    procedure DeactivatingPreservesOtherCompanyPermission()
    var
        AadApplication: Record "AAD Application";
        ExpenseAgentEntraApp: Codeunit "Expense Agent Entra App Mgt.";
        OtherCompanyName: Text[30];
    begin
        // [SCENARIO 640454] Deactivating preserves another company permission
        Initialize();

        // [GIVEN] Enabled Entra app "EA" has Expense Agent permissions for the current company and company "B"
        PrepareAadApplication(AadApplication, AadApplication.State::Enabled);
        OtherCompanyName := GetOtherCompanyName();
        ExpenseAgentEntraApp.EnableAadApplicationForCurrentCompany();
        AssignPermission(AadApplication, ExpenseAgentPermissionSetTok, OtherCompanyName);
        VerifyPermissionExists(AadApplication, ExpenseAgentPermissionSetTok, OtherCompanyName);

        // [WHEN] Deactivating the Expense Agent for the current company
        ExpenseAgentEntraApp.DisableAadApplicationForCurrentCompany();

        // [THEN] The current permission is removed and company "B" is preserved
        VerifyPermissionDoesNotExist(AadApplication, ExpenseAgentPermissionSetTok, GetCurrentCompanyName());
        VerifyPermissionExists(AadApplication, ExpenseAgentPermissionSetTok, OtherCompanyName);
    end;

    [Test]
    procedure DeactivatingRemovesCurrentCompanyPermission()
    var
        AadApplication: Record "AAD Application";
        ExpenseAgentEntraApp: Codeunit "Expense Agent Entra App Mgt.";
    begin
        // [SCENARIO 640454] Deactivating removes the current-company Expense Agent permission
        Initialize();

        // [GIVEN] Enabled Entra app "EA" has the Expense Agent permission only for the current company
        PrepareAadApplication(AadApplication, AadApplication.State::Enabled);
        ExpenseAgentEntraApp.EnableAadApplicationForCurrentCompany();

        // [WHEN] Deactivating the Expense Agent for the current company
        ExpenseAgentEntraApp.DisableAadApplicationForCurrentCompany();

        // [THEN] The current-company Expense Agent permission is removed and "EA" is disabled
        VerifyAadApplicationState(AadApplication.State::Disabled);
        VerifyPermissionDoesNotExist(AadApplication, ExpenseAgentPermissionSetTok, GetCurrentCompanyName());
    end;

    [Test]
    procedure DeactivatingPreservesUnrelatedPermission()
    var
        AadApplication: Record "AAD Application";
        ExpenseAgentEntraApp: Codeunit "Expense Agent Entra App Mgt.";
    begin
        // [SCENARIO 640454] Deactivating preserves unrelated permissions
        Initialize();

        // [GIVEN] Enabled Entra app "EA" has current Expense Agent and unrelated permissions
        PrepareAadApplication(AadApplication, AadApplication.State::Enabled);
        AssignPermission(AadApplication, UnrelatedPermissionSetTok, GetCurrentCompanyName());
        ExpenseAgentEntraApp.EnableAadApplicationForCurrentCompany();

        // [WHEN] Deactivating the Expense Agent for the current company
        ExpenseAgentEntraApp.DisableAadApplicationForCurrentCompany();

        // [THEN] The Expense Agent permission is removed and the unrelated permission remains
        VerifyPermissionDoesNotExist(AadApplication, ExpenseAgentPermissionSetTok, GetCurrentCompanyName());
        VerifyPermissionExists(AadApplication, UnrelatedPermissionSetTok, GetCurrentCompanyName());
    end;

    [Test]
    procedure DeactivatingWithoutExpensePermissionPreservesUnrelatedPermission()
    var
        AadApplication: Record "AAD Application";
        ExpenseAgentEntraApp: Codeunit "Expense Agent Entra App Mgt.";
    begin
        // [SCENARIO 640454] Deactivating without a current grant preserves unrelated permissions
        Initialize();

        // [GIVEN] Enabled Entra app "EA" has only an unrelated permission
        PrepareAadApplication(AadApplication, AadApplication.State::Enabled);
        AssignPermission(AadApplication, UnrelatedPermissionSetTok, GetCurrentCompanyName());

        // [WHEN] Deactivating the Expense Agent for the current company
        ExpenseAgentEntraApp.DisableAadApplicationForCurrentCompany();

        // [THEN] The unrelated permission remains
        VerifyPermissionDoesNotExist(AadApplication, ExpenseAgentPermissionSetTok, GetCurrentCompanyName());
        VerifyPermissionExists(AadApplication, UnrelatedPermissionSetTok, GetCurrentCompanyName());
    end;

    [Test]
    procedure DeactivatingWithGlobalPermissionDisablesApplication()
    var
        AadApplication: Record "AAD Application";
        ExpenseAgentEntraApp: Codeunit "Expense Agent Entra App Mgt.";
    begin
        // [SCENARIO 640454] A global grant does not keep the Entra app enabled after the last company is deactivated
        Initialize();

        // [GIVEN] Enabled Entra app "EA" has global and current-company Expense Agent permissions
        PrepareAadApplication(AadApplication, AadApplication.State::Enabled);
        ExpenseAgentEntraApp.EnableAadApplicationForCurrentCompany();
        MakeCurrentExpenseAgentPermissionGlobal(AadApplication);
        ExpenseAgentEntraApp.EnableAadApplicationForCurrentCompany();

        // [WHEN] Deactivating the Expense Agent for the current company
        ExpenseAgentEntraApp.DisableAadApplicationForCurrentCompany();

        // [THEN] "EA" is disabled, the current grant is removed, and the global grant remains
        VerifyAadApplicationState(AadApplication.State::Disabled);
        VerifyPermissionExists(AadApplication, ExpenseAgentPermissionSetTok, '');
        VerifyPermissionDoesNotExist(AadApplication, ExpenseAgentPermissionSetTok, GetCurrentCompanyName());
    end;

    [Test]
    procedure ServiceIdentityIsExpenseAgentApplicationUser()
    var
        AadApplication: Record "AAD Application";
        User: Record User;
        ExpenseTestHandlerAPI: Codeunit "Expense Test Handler API";
        IdentityManagement: Codeunit "Identity Management";
        ServiceIdentity: JsonObject;
    begin
        // [SCENARIO] The E2E service identity is the Expense Agent Entra application user with only the current company permission
        Initialize();

        // [GIVEN] Disabled Entra app "EA" without permissions
        PrepareAadApplication(AadApplication, AadApplication.State::Disabled);

        // [WHEN] Enabling "EA" as activating the agent does, and getting the service identity for E2E tests
        ExpenseTestHandlerAPI.EnableEntraApplication();
        ExpenseTestHandlerAPI.GetServiceIdentity(ServiceIdentity);

        // [THEN] "EA" is enabled with one current company Expense Agent permission
        VerifyAadApplicationState(AadApplication.State::Enabled);
        VerifyPermissionCount(AadApplication, ExpenseAgentPermissionSetTok, GetCurrentCompanyName(), 1);

        // [THEN] The identity is the application user of "EA" with its current web service access key, which does not expire
        AadApplication.Get(AadApplication."Client Id");
        User.Get(AadApplication."User ID");
        Assert.AreEqual(User."User Name", GetJsonText(ServiceIdentity, 'userName'), 'The service user name is incorrect.');
        Assert.AreNotEqual('', GetJsonText(ServiceIdentity, 'webServicesKey'), 'The web service access key must be returned.');
        Assert.AreEqual(
            IdentityManagement.GetWebServicesKey(AadApplication."User ID"),
            GetJsonText(ServiceIdentity, 'webServicesKey'),
            'The returned key must be the key of the application user.');
        Assert.AreEqual(0DT, IdentityManagement.GetWebServiceExpiryDate(AadApplication."User ID"), 'The web service access key must not expire.');
    end;

    [Test]
    procedure ServiceIdentityReusesKeyWithoutExpiry()
    var
        AadApplication: Record "AAD Application";
        ExpenseTestHandlerAPI: Codeunit "Expense Test Handler API";
        FirstServiceIdentity: JsonObject;
        SecondServiceIdentity: JsonObject;
    begin
        // [SCENARIO] Getting the E2E service identity again keeps the key that running services already use
        Initialize();

        // [GIVEN] Enabled Entra app "EA" whose service identity was already requested
        PrepareAadApplication(AadApplication, AadApplication.State::Enabled);
        ExpenseTestHandlerAPI.EnableEntraApplication();
        ExpenseTestHandlerAPI.GetServiceIdentity(FirstServiceIdentity);

        // [WHEN] Enabling "EA" and getting the service identity again, as a repeated Configure does
        ExpenseTestHandlerAPI.EnableEntraApplication();
        ExpenseTestHandlerAPI.GetServiceIdentity(SecondServiceIdentity);

        // [THEN] The same key is returned and "EA" keeps one current company Expense Agent permission
        Assert.AreEqual(
            GetJsonText(FirstServiceIdentity, 'webServicesKey'),
            GetJsonText(SecondServiceIdentity, 'webServicesKey'),
            'A web service access key without expiry must be reused.');
        VerifyPermissionCount(AadApplication, ExpenseAgentPermissionSetTok, GetCurrentCompanyName(), 1);
    end;

    [Test]
    procedure ServiceIdentityRepairsEnabledApplicationWithoutUser()
    var
        AadApplication: Record "AAD Application";
        User: Record User;
        ExpenseTestHandlerAPI: Codeunit "Expense Test Handler API";
        ServiceIdentity: JsonObject;
    begin
        // [SCENARIO] Enabling an Entra app whose user ID does not exist, as in a prepared container database, repairs its user
        Initialize();

        // [GIVEN] Enabled Entra app "EA" whose user ID does not refer to a user
        PrepareAadApplication(AadApplication, AadApplication.State::Enabled);
        AadApplication."User ID" := CreateGuid();
        AadApplication.Modify();

        // [WHEN] Enabling "EA" and getting the service identity for E2E tests
        ExpenseTestHandlerAPI.EnableEntraApplication();
        ExpenseTestHandlerAPI.GetServiceIdentity(ServiceIdentity);

        // [THEN] "EA" is enabled for an existing application user, which is the returned identity
        VerifyAadApplicationState(AadApplication.State::Enabled);
        AadApplication.Get(AadApplication."Client Id");
        User.Get(AadApplication."User ID");
        Assert.AreEqual(User."User Name", GetJsonText(ServiceIdentity, 'userName'), 'The service user name is incorrect.');
        VerifyPermissionCount(AadApplication, ExpenseAgentPermissionSetTok, GetCurrentCompanyName(), 1);
    end;

    [Test]
    procedure CompanyScopeIdMatchesKnownValue()
    var
        EAHttpClient: Codeunit "EA Http Client";
        ActualScopeId: Text;
    begin
        // [SCENARIO] The company scope is a version 5 UUID over the length-prefixed identity
        // [GIVEN] A tenant, environment, and company identity
        // [WHEN] The company scope is calculated
        ActualScopeId := EAHttpClient.CalculateCompanyScopeId('72f988bf-86f1-41af-91ab-2d7cd011db47', 'production', '11111111-2222-3333-4444-555555555555');
        // [THEN] The known version 5 UUID is returned
        Assert.AreEqual(
            '2433efa5-0404-5e0a-ab5e-77a8083344e9',
            ActualScopeId,
            'The company scope is incorrect.');
    end;

    [Test]
    procedure CompanyScopeIdNormalizesWhitespaceCaseAndCompanyGuidFormat()
    var
        EAHttpClient: Codeunit "EA Http Client";
        ExpectedScopeId: Text;
        ScopeIdWithWhitespaceAndCase: Text;
        ScopeIdWithAsciiWhitespace: Text;
        ScopeIdWithBraces: Text;
        ScopeIdWithUrn: Text;
        ScopeIdWithRepeatedSeparators: Text;
        ScopeIdWithoutHyphens: Text;
        ScopeIdWithInternalWhitespace: Text;
        Whitespace: Text;
        WhitespaceCharacter: Char;
    begin
        // [SCENARIO] Equivalent identity formats produce the same scope while internal whitespace is preserved
        // [GIVEN] Identity values with surrounding whitespace, case variations, and GUID format variations
        ExpectedScopeId := '2433efa5-0404-5e0a-ab5e-77a8083344e9';
        WhitespaceCharacter := 13;
        Whitespace := Format(WhitespaceCharacter);
        WhitespaceCharacter := 10;
        Whitespace += Format(WhitespaceCharacter) + Tab() + ' ';

        // [WHEN] The company scopes are calculated for each identity variation
        ScopeIdWithWhitespaceAndCase := EAHttpClient.CalculateCompanyScopeId('  72F988BF-86F1-41AF-91AB-2D7CD011DB47' + Tab(), '  ProDuction ', ' 11111111-2222-3333-4444-555555555555 ');
        ScopeIdWithAsciiWhitespace := EAHttpClient.CalculateCompanyScopeId(Whitespace + '72F988BF-86F1-41AF-91AB-2D7CD011DB47' + Whitespace, Whitespace + 'ProDuction' + Whitespace, Whitespace + '11111111-2222-3333-4444-555555555555' + Whitespace);
        ScopeIdWithBraces := EAHttpClient.CalculateCompanyScopeId('72f988bf-86f1-41af-91ab-2d7cd011db47', 'production', '{11111111-2222-3333-4444-555555555555}');
        ScopeIdWithUrn := EAHttpClient.CalculateCompanyScopeId('72f988bf-86f1-41af-91ab-2d7cd011db47', 'production', 'urn:uuid:11111111-2222-3333-4444-555555555555');
        ScopeIdWithRepeatedSeparators := EAHttpClient.CalculateCompanyScopeId('72f988bf-86f1-41af-91ab-2d7cd011db47', 'production', 'urn:uuid:{{11111111--2222-3333-4444-555555555555}}');
        ScopeIdWithoutHyphens := EAHttpClient.CalculateCompanyScopeId('72f988bf-86f1-41af-91ab-2d7cd011db47', 'production', '11111111222233334444555555555555');
        ScopeIdWithInternalWhitespace := EAHttpClient.CalculateCompanyScopeId('tenant', 'ab' + Tab() + 'c', 'company');

        // [THEN] Equivalent forms match the known scope, and internal whitespace remains significant
        Assert.AreEqual(ExpectedScopeId, ScopeIdWithWhitespaceAndCase, 'Whitespace and case must be ignored.');
        Assert.AreEqual(ExpectedScopeId, ScopeIdWithAsciiWhitespace, 'Only leading and trailing ASCII whitespace must be ignored.');
        Assert.AreEqual(ExpectedScopeId, ScopeIdWithBraces, 'Braces must be ignored.');
        Assert.AreEqual(ExpectedScopeId, ScopeIdWithUrn, 'The URN prefix must be ignored.');
        Assert.AreEqual(ExpectedScopeId, ScopeIdWithRepeatedSeparators, 'Repeated braces and hyphens must be ignored.');
        Assert.AreEqual(ExpectedScopeId, ScopeIdWithoutHyphens, 'Missing hyphens must be ignored.');
        Assert.AreEqual('cd72c104-3374-51c3-a84d-d76055db8f83', ScopeIdWithInternalWhitespace, 'Whitespace inside a value must be preserved.');
    end;

    [Test]
    procedure CompanyScopeIdKeepsNonAsciiCharacters()
    var
        EAHttpClient: Codeunit "EA Http Client";
        TurkishScopeId: Text;
        UnicodeScopeId: Text;
        DelimiterScopeId: Text;
    begin
        // [SCENARIO] Only ASCII letters are lowercased and non-ASCII values are hashed as UTF-8
        // [GIVEN] Identity values containing Turkish, CJK, and supplementary Unicode characters
        // [WHEN] The company scopes are calculated
        TurkishScopeId := EAHttpClient.CalculateCompanyScopeId('TENANT', 'İstanbul', 'LEGACY-ŞİRKET');
        UnicodeScopeId := EAHttpClient.CalculateCompanyScopeId('CONTOSO', 'Ünïcode-ENV', 'company-Ä-😀');
        DelimiterScopeId := EAHttpClient.CalculateCompanyScopeId('TENANT', '€|漢', 'company-😀');
        // [THEN] UTF-8 encoding and ASCII-only case normalization produce the known UUIDs
        Assert.AreEqual(
            '06c05990-a88c-5374-baee-dac1d706964d',
            TurkishScopeId,
            'The company scope of non-ASCII values is incorrect.');
        Assert.AreEqual(
            '4da78c66-53e1-559d-88a8-9a5137589dd3',
            UnicodeScopeId,
            'The company scope of non-ASCII values is incorrect.');
        Assert.AreEqual(
            'b32bbbb8-5d85-5628-a755-96517fc38039',
            DelimiterScopeId,
            'The company scope must use the UTF-8 byte length without a byte-order mark.');
    end;

    [Test]
    procedure CompanyScopeIdPreservesNonAsciiWhitespace()
    var
        EAHttpClient: Codeunit "EA Http Client";
        NonBreakingSpace: Char;
        EnvironmentName: Text;
        ActualScopeId: Text;
    begin
        // [SCENARIO] Non-ASCII whitespace is part of the scope identity
        // [GIVEN] An environment name surrounded by non-breaking spaces
        NonBreakingSpace := 160;
        EnvironmentName := Format(NonBreakingSpace) + 'ENV' + Format(NonBreakingSpace);
        // [WHEN] The company scope is calculated
        ActualScopeId := EAHttpClient.CalculateCompanyScopeId('TENANT', EnvironmentName, 'company');
        // [THEN] The non-breaking spaces remain part of the identity
        Assert.AreEqual('c02a7c41-5664-5e30-b920-5b066f4269e1', ActualScopeId, 'Non-ASCII whitespace must not be trimmed.');
    end;

    [Test]
    procedure CompanyScopeIdRejectsInvalidUnicode()
    var
        EAHttpClient: Codeunit "EA Http Client";
        InvalidText: Text[2];
    begin
        // [SCENARIO] Unpaired UTF-16 surrogates must not be silently replaced during UTF-8 conversion
        // [GIVEN] A high surrogate without a low surrogate
        InvalidText := 'a';
        InvalidText[1] := 55296;
        // [WHEN] The company scope is calculated
        asserterror EAHttpClient.CalculateCompanyScopeId('tenant', InvalidText, 'company');
        // [THEN] The invalid identity is rejected
        Assert.ExpectedError('invalid characters');

        // [GIVEN] A high surrogate followed by a non-surrogate character
        InvalidText := 'ab';
        InvalidText[1] := 55296;
        // [WHEN] The company scope is calculated
        asserterror EAHttpClient.CalculateCompanyScopeId('tenant', InvalidText, 'company');
        // [THEN] The invalid identity is rejected
        Assert.ExpectedError('invalid characters');

        // [GIVEN] A low surrogate without a high surrogate
        InvalidText := 'a';
        InvalidText[1] := 56320;
        // [WHEN] The company scope is calculated
        asserterror EAHttpClient.CalculateCompanyScopeId('tenant', InvalidText, 'company');
        // [THEN] The invalid identity is rejected
        Assert.ExpectedError('invalid characters');
    end;

    [Test]
    procedure CompanyScopeIdLengthPrefixPreventsDelimiterCollision()
    var
        EAHttpClient: Codeunit "EA Http Client";
        FirstScopeId: Text;
        SecondScopeId: Text;
    begin
        // [SCENARIO] Values containing the delimiter do not collide
        // [GIVEN] Two distinct identities that would collide without length-prefixing
        // [WHEN] The company scopes are calculated
        FirstScopeId := EAHttpClient.CalculateCompanyScopeId('contoso', 'a|b', 'c');
        SecondScopeId := EAHttpClient.CalculateCompanyScopeId('contoso', 'a', 'b|c');
        // [THEN] Each identity has its own known scope
        Assert.AreEqual('ea555b32-5add-5fa6-9b41-f89ec8e71190', FirstScopeId, 'The company scope is incorrect.');
        Assert.AreEqual('2e93100f-eb78-5916-bfd7-096409a680fc', SecondScopeId, 'The company scope is incorrect.');
    end;

    [Test]
    procedure CompanyScopeIdFailsForMissingIdentity()
    var
        EAHttpClient: Codeunit "EA Http Client";
    begin
        // [SCENARIO] A blank identity value blocks the scope calculation and names the value
        // [GIVEN] The tenant identity is blank
        // [WHEN] The company scope is calculated
        asserterror EAHttpClient.CalculateCompanyScopeId(' ', 'sandbox', 'company');
        // [THEN] The error names the missing tenant identity
        Assert.ExpectedError('tenant_id');

        // [GIVEN] The environment identity contains only whitespace
        // [WHEN] The company scope is calculated
        asserterror EAHttpClient.CalculateCompanyScopeId('contoso', Tab(), 'company');
        // [THEN] The error names the missing environment identity
        Assert.ExpectedError('environment_name');

        // [GIVEN] The company identity is blank
        // [WHEN] The company scope is calculated
        asserterror EAHttpClient.CalculateCompanyScopeId('contoso', 'sandbox', '');
        // [THEN] The error names the missing company identity
        Assert.ExpectedError('company_id');
    end;

    local procedure Tab(): Text[1]
    var
        TabChar: Char;
    begin
        TabChar := 9;
        exit(Format(TabChar));
    end;

    local procedure GetJsonText(JsonObject: JsonObject; PropertyName: Text): Text
    var
        JsonToken: JsonToken;
    begin
        Assert.IsTrue(JsonObject.Get(PropertyName, JsonToken), StrSubstNo(JsonPropertyMissingErr, PropertyName));
        exit(JsonToken.AsValue().AsText());
    end;

    [Test]
    procedure ErpConfigCanConfigureCodeShowsGuidance()
    var
        AgentSystemPermissions: Codeunit "Agent System Permissions";
        EAHttpClient: Codeunit "EA Http Client";
        FailureErrorInfo: ErrorInfo;
        CorrelationId: Guid;
    begin
        // [SCENARIO 659672] A 403 carrying the Can Configure Agent error code tells the user how to get the permission
        // [GIVEN] The service rejects registration with HTTP 403 and errorCode ERP_CONFIGURE_PERMISSION_REQUIRED
        CorrelationId := CreateGuid();
        // [WHEN] The registration failure error is built
        FailureErrorInfo := EAHttpClient.GetErpConfigFailureErrorInfo('POST', true, 403, '{"status":403,"detail":"x","retryable":false,"errorCode":"ERP_CONFIGURE_PERMISSION_REQUIRED"}', CorrelationId);
        // [THEN] The message points to Can Configure Agent in Agent Access Control, any action opens Expense Management Setup, and the details carry the support context
        Assert.ExpectedMessage(CanConfigureRequiredErr, FailureErrorInfo.Message);
        if AgentSystemPermissions.CurrentUserHasCanManageAllAgentsPermission() then
            Assert.AreEqual(Page::"Expense Agent Setup", FailureErrorInfo.PageNo, 'A user who can manage agents must get the action that opens Expense Management Setup.')
        else
            Assert.AreEqual(0, FailureErrorInfo.PageNo, 'A user who can''t manage agents must not get an action to a page they can''t open.');
        Assert.IsSubstring(FailureErrorInfo.DetailedMessage, '403');
        Assert.IsSubstring(FailureErrorInfo.DetailedMessage, LowerCase(Format(CorrelationId, 0, 4)));
    end;

    [Test]
    procedure ErpConfigAccessControlCodesShowSpecificMessages()
    begin
        // [SCENARIO 659672] Each access-control error code maps to its own message
        // [GIVEN] The service rejects registration with HTTP 403 and a specific error code
        // [WHEN] The registration failure errors are built
        // [THEN] A missing access entry, a tenant mismatch and a failed sign-in get their own messages
        Assert.ExpectedMessage(UserNotFoundErr, GetErpConfigFailureMessage('POST', true, 403, '{"errorCode":"ERP_CONFIGURE_USER_NOT_FOUND","detail":"Sample service text"}'));
        Assert.ExpectedMessage(TenantMismatchErr, GetErpConfigFailureMessage('POST', true, 403, '{"errorCode":"ERP_CONFIGURE_TENANT_MISMATCH","detail":"Sample service text"}'));
        Assert.ExpectedMessage(SignInFailedErr, GetErpConfigFailureMessage('DELETE', true, 403, '{"errorCode":"AUTH_FAILED","detail":"Sample service text"}'));
    end;

    [Test]
    procedure ErpConfigOtherForbiddenShowsGenericAccessDenied()
    var
        EAHttpClient: Codeunit "EA Http Client";
        FailureErrorInfo: ErrorInfo;
    begin
        // [SCENARIO 659672] A 403 without an error code is not reported as a missing Can Configure Agent permission
        // [GIVEN] The service rejects registration with HTTP 403 and only a detail text
        // [WHEN] The registration failure error is built
        FailureErrorInfo := EAHttpClient.GetErpConfigFailureErrorInfo('POST', true, 403, '{"detail":"Sample service text"}', CreateGuid());
        // [THEN] A generic access message without a recovery action is shown and the service text is not repeated
        Assert.ExpectedMessage(AccessDeniedErr, FailureErrorInfo.Message);
        Assert.AreEqual(0, FailureErrorInfo.PageNo, 'No recovery action is expected for an unclassified 403.');
    end;

    [Test]
    procedure ErpConfigUnknownForbiddenCodeShowsGenericAccessDenied()
    begin
        // [SCENARIO 659672] A 403 with an error code that BC doesn't map shows the generic access message
        // [GIVEN] The service rejects registration with HTTP 403 and another error code
        // [WHEN] The registration failure error is built
        // [THEN] The generic access message is shown
        Assert.ExpectedMessage(AccessDeniedErr, GetErpConfigFailureMessage('POST', true, 403, '{"errorCode":"SOME_OTHER_CODE","detail":"Sample service text"}'));
    end;

    [Test]
    procedure ErpConfigAppPermissionDeniedShowsMissingPermission()
    var
        AadApplication: Record "AAD Application";
        EAHttpClient: Codeunit "EA Http Client";
        FailureErrorInfo: ErrorInfo;
    begin
        // [SCENARIO 659672] When Business Central denies the Expense Agent application a permission, the admin sees which one
        // [GIVEN] The service rejects registration with HTTP 403, errorCode ERP_CONFIGURE_APP_PERMISSION_DENIED and the denied table permission
        // [WHEN] The registration failure error is built
        FailureErrorInfo := EAHttpClient.GetErpConfigFailureErrorInfo('POST', true, 403, StrSubstNo(AppDenialBodyTok, 'ERP_CONFIGURE_APP_PERMISSION_DENIED', 'TableData', '6995', 'Expense Agent Access Control', 'Read'), CreateGuid());
        // [THEN] The message names the permission and the table, the details explain that another extension can need it, and users who can change the application get an action that opens it
        Assert.ExpectedMessage(StrSubstNo(AppPermissionDeniedDetailErr, 'Read', 'TableData', '6995', 'Expense Agent Access Control'), FailureErrorInfo.Message);
        Assert.IsTrue(FailureErrorInfo.DetailedMessage.StartsWith(AppPermissionOtherExtensionTxt), 'The details must explain that another extension can need the permission.');
        Assert.IsSubstring(FailureErrorInfo.DetailedMessage, '403');
        if CanOpenExpenseAgentApplication(AadApplication) then begin
            Assert.AreEqual(Page::"AAD Application Card", FailureErrorInfo.PageNo, 'A user who can change the Expense Agent application must get the action that opens it.');
            Assert.AreEqual(AadApplication.RecordId(), FailureErrorInfo.RecordId, 'The action must open the Expense Agent application.');
        end else
            Assert.AreEqual(0, FailureErrorInfo.PageNo, 'Without access to the Expense Agent application, no action is expected.');
    end;

    local procedure CanOpenExpenseAgentApplication(var AadApplication: Record "AAD Application"): Boolean
    var
        ExpenseAgentEntraApp: Codeunit "Expense Agent Entra App Mgt.";
    begin
        if not (AadApplication.ReadPermission() and AadApplication.WritePermission()) then
            exit(false);
        exit(AadApplication.Get(ExpenseAgentEntraApp.GetAadAppId()));
    end;

    [Test]
    procedure ErpConfigAppEntitlementRequiredShowsMissingPermission()
    var
        EAHttpClient: Codeunit "EA Http Client";
        FailureErrorInfo: ErrorInfo;
    begin
        // [SCENARIO 659672] When the entitlements of the Expense Agent application don't cover a permission, the message says so
        // [GIVEN] The service rejects unregistration with HTTP 403, errorCode ERP_CONFIGURE_APP_ENTITLEMENT_REQUIRED and the denied table permission
        // [WHEN] The unregistration failure error is built
        FailureErrorInfo := EAHttpClient.GetErpConfigFailureErrorInfo('DELETE', true, 403, StrSubstNo(AppDenialBodyTok, 'ERP_CONFIGURE_APP_ENTITLEMENT_REQUIRED', 'TableData', '6995', 'Expense Agent Access Control', 'IndirectRead'), CreateGuid());
        // [THEN] The message names the permission and the table, and no permission-set action is offered
        Assert.ExpectedMessage(StrSubstNo(AppEntitlementRequiredDetailErr, 'IndirectRead', 'TableData', '6995', 'Expense Agent Access Control'), FailureErrorInfo.Message);
        Assert.AreEqual(0, FailureErrorInfo.PageNo, 'Permission sets can''t fix missing entitlements, so no action is expected.');
    end;

    [Test]
    procedure ErpConfigAppDenialOnOtherObjectTypeShowsObjectType()
    begin
        // [SCENARIO 659672] A denied permission on an object other than a table is reported with its object type
        // [GIVEN] The service rejects registration because the Expense Agent application lacks Execute permission on a codeunit
        // [WHEN] The registration failure errors are built
        // [THEN] The messages name the permission, the object type, number and name
        Assert.ExpectedMessage(StrSubstNo(AppPermissionDeniedDetailErr, 'Execute', 'Codeunit', '50100', 'Partner Company Open Handler'), GetErpConfigFailureMessage('POST', true, 403, StrSubstNo(AppDenialBodyTok, 'ERP_CONFIGURE_APP_PERMISSION_DENIED', 'Codeunit', '50100', 'Partner Company Open Handler', 'Execute')));
        Assert.ExpectedMessage(StrSubstNo(AppEntitlementRequiredDetailErr, 'Execute', 'Report', '50101', 'Partner Report'), GetErpConfigFailureMessage('DELETE', true, 403, StrSubstNo(AppDenialBodyTok, 'ERP_CONFIGURE_APP_ENTITLEMENT_REQUIRED', 'Report', '50101', 'Partner Report', 'Execute')));
    end;

    [Test]
    procedure ErpConfigAppDenialWithoutValidParamsShowsGenericMessage()
    begin
        // [SCENARIO 659672] Missing or malformed details of a denied permission are never shown
        // [GIVEN] The service rejects registration with an application denial code but without valid details
        // [WHEN] The registration failure errors are built
        // [THEN] The generic message for the code is shown
        Assert.ExpectedMessage(AppPermissionDeniedErr, GetErpConfigFailureMessage('POST', true, 403, '{"errorCode":"ERP_CONFIGURE_APP_PERMISSION_DENIED","detail":"Sample service text"}'));
        Assert.ExpectedMessage(AppEntitlementRequiredErr, GetErpConfigFailureMessage('POST', true, 403, '{"errorCode":"ERP_CONFIGURE_APP_ENTITLEMENT_REQUIRED","params":"Sample service text"}'));
        Assert.ExpectedMessage(AppPermissionDeniedErr, GetErpConfigFailureMessage('POST', true, 403, StrSubstNo(AppDenialBodyTok, 'ERP_CONFIGURE_APP_PERMISSION_DENIED', 'Workflow', '6995', 'Expense Agent Access Control', 'Read')));
        Assert.ExpectedMessage(AppPermissionDeniedErr, GetErpConfigFailureMessage('POST', true, 403, StrSubstNo(AppDenialBodyTok, 'ERP_CONFIGURE_APP_PERMISSION_DENIED', 'TableData', '69x5', 'Expense Agent Access Control', 'Read')));
        Assert.ExpectedMessage(AppPermissionDeniedErr, GetErpConfigFailureMessage('POST', true, 403, StrSubstNo(AppDenialBodyTok, 'ERP_CONFIGURE_APP_PERMISSION_DENIED', 'TableData', '6995', 'Expense Agent Access Control', 'All')));
        Assert.ExpectedMessage(AppEntitlementRequiredErr, GetErpConfigFailureMessage('POST', true, 403, StrSubstNo(AppDenialBodyTok, 'ERP_CONFIGURE_APP_ENTITLEMENT_REQUIRED', 'TableData', '6995', 'Contact <script>', 'Read')));
        Assert.ExpectedMessage(AppEntitlementRequiredErr, GetErpConfigFailureMessage('POST', true, 403, StrSubstNo(AppDenialBodyTok, 'ERP_CONFIGURE_APP_ENTITLEMENT_REQUIRED', 'TableData', '6995', 'Expense\nAgent', 'Read')));
    end;

    [Test]
    procedure ErpConfigStatusCodesMapToGenericMessages()
    begin
        // [SCENARIO 659672] Authentication, availability and transport failures get their own generic messages
        // [GIVEN] Failed registration responses
        // [WHEN] The registration failure errors are built
        // [THEN] Each status maps to its message
        Assert.ExpectedMessage(SignInFailedErr, GetErpConfigFailureMessage('POST', true, 401, '{"detail":"Sample service text"}'));
        Assert.ExpectedMessage(TemporarilyUnavailableErr, GetErpConfigFailureMessage('POST', true, 503, '{"detail":"Sample service text"}'));
        Assert.ExpectedMessage(TemporarilyUnavailableErr, GetErpConfigFailureMessage('DELETE', true, 429, ''));
        Assert.ExpectedMessage(ServiceUnreachableErr, GetErpConfigFailureMessage('POST', false, 0, ''));
    end;

    [Test]
    procedure ErpConfigUnexpectedResponsesKeepFailureMessage()
    begin
        // [SCENARIO 659672] Unexpected or malformed responses fall back to the registration or unregistration failure message
        // [GIVEN] Failed responses with server errors, non-JSON, empty, array-valued detail and malformed errorCode bodies
        // [WHEN] The failure errors are built
        // [THEN] Parsing never fails and the generic message of the operation is used
        Assert.ExpectedMessage(ErpRegistrationFailedErr, GetErpConfigFailureMessage('POST', true, 500, '{"detail":"Sample service text"}'));
        Assert.ExpectedMessage(ErpRegistrationFailedErr, GetErpConfigFailureMessage('POST', true, 422, '{"detail":[{"field":"a","message":"b"}]}'));
        Assert.ExpectedMessage(ErpRegistrationFailedErr, GetErpConfigFailureMessage('POST', true, 502, '<html>Bad gateway</html>'));
        Assert.ExpectedMessage(AccessDeniedErr, GetErpConfigFailureMessage('POST', true, 403, '{"errorCode":{"value":"ERP_CONFIGURE_PERMISSION_REQUIRED"}}'));
        Assert.ExpectedMessage(ErpUnregistrationFailedErr, GetErpConfigFailureMessage('DELETE', true, 500, ''));
    end;

    [Test]
    [HandlerFunctions('ErpConfigServiceHttpHandler')]
    procedure RegisterErpConfigurationRaisesMappedErrorFromServiceResponse()
    var
        EAHttpClient: Codeunit "EA Http Client";
    begin
        // [SCENARIO 659672] Registration sends the request to the service and raises the message mapped from its error response
        Initialize();
        // [GIVEN] The service address is configured and the service rejects registration with HTTP 403 and ERP_CONFIGURE_USER_NOT_FOUND
        SetMockServiceBaseUrl();
        SetMockServiceResponse(403, '{"status":403,"detail":"Sample service text","retryable":false,"errorCode":"ERP_CONFIGURE_USER_NOT_FOUND"}');
        // [WHEN] The environment is registered
        asserterror EAHttpClient.RegisterErpConfiguration(false);
        // [THEN] One POST reached the ERP configuration endpoint and the missing access entry message is raised, not the service text
        Assert.AreEqual(1, MockRequestCount, 'Exactly one request must be sent to the service.');
        Assert.IsTrue(MockRequestType = HttpRequestType::POST, 'Registration must use POST.');
        Assert.IsSubstring(MockRequestPath, ErpConfigPathTok);
        Assert.ExpectedError(UserNotFoundErr);
        ClearMockServiceBaseUrl();
    end;

    [Test]
    [HandlerFunctions('ErpConfigServiceHttpHandler')]
    procedure UnregisterErpConfigurationRaisesRetryMessageForUnavailableService()
    var
        EAHttpClient: Codeunit "EA Http Client";
    begin
        // [SCENARIO 659672] Unregistration raises the retry message when the service is temporarily unavailable
        Initialize();
        // [GIVEN] The service address is configured and the service answers HTTP 503
        SetMockServiceBaseUrl();
        SetMockServiceResponse(503, '{"status":503,"detail":"Sample service text","retryable":true,"errorCode":"SERVICE_UNAVAILABLE"}');
        // [WHEN] The environment is unregistered
        asserterror EAHttpClient.UnregisterErpConfiguration(false);
        // [THEN] One DELETE reached the service and the retry message is raised
        Assert.AreEqual(1, MockRequestCount, 'Exactly one request must be sent to the service.');
        Assert.IsTrue(MockRequestType = HttpRequestType::DELETE, 'Unregistration must use DELETE.');
        Assert.ExpectedError(TemporarilyUnavailableErr);
        ClearMockServiceBaseUrl();
    end;

    [Test]
    [HandlerFunctions('ErpConfigServiceHttpHandler')]
    procedure RegisterErpConfigurationSucceedsForSuccessfulResponse()
    var
        EAHttpClient: Codeunit "EA Http Client";
    begin
        // [SCENARIO 659672] A successful service response still completes registration without an error
        Initialize();
        // [GIVEN] The service address is configured and the service answers HTTP 201
        SetMockServiceBaseUrl();
        SetMockServiceResponse(201, '{"success":true}');
        // [WHEN] The environment is registered
        // [THEN] Registration succeeds after one request
        Assert.IsTrue(EAHttpClient.RegisterErpConfiguration(false), 'Registration must succeed for a successful response.');
        Assert.AreEqual(1, MockRequestCount, 'Exactly one request must be sent to the service.');
        ClearMockServiceBaseUrl();
    end;

    [Test]
    procedure RegisterErpConfigurationWithoutServiceAddressSendsNoRequest()
    var
        LibraryAzureKVMockMgmt: Codeunit "Library - Azure KV Mock Mgmt.";
        EAHttpClient: Codeunit "EA Http Client";
    begin
        // [SCENARIO 659672] Without a configured service address, registration fails with the registration message and sends nothing
        Initialize();
        // [GIVEN] The secret store has no service address
        LibraryAzureKVMockMgmt.InitMockAzureKeyvaultSecretProvider();
        LibraryAzureKVMockMgmt.UseAzureKeyvaultSecretProvider();
        MockRequestCount := 0;
        // [WHEN] The environment is registered
        asserterror EAHttpClient.RegisterErpConfiguration(false);
        // [THEN] The registration failure message is raised and no request is sent
        Assert.ExpectedError(ErpRegistrationFailedErr);
        Assert.AreEqual(0, MockRequestCount, 'No request may be sent without a service address.');
        ClearMockServiceBaseUrl();
    end;

    [HttpClientHandler]
    procedure ErpConfigServiceHttpHandler(Request: TestHttpRequestMessage; var Response: TestHttpResponseMessage): Boolean
    begin
        MockRequestCount += 1;
        MockRequestPath := Request.Path;
        MockRequestType := Request.RequestType;
        Response.HttpStatusCode := MockResponseStatusCode;
        Response.Content.WriteFrom(MockResponseBody);
        exit(false);
    end;

    local procedure SetMockServiceBaseUrl()
    var
        LibraryAzureKVMockMgmt: Codeunit "Library - Azure KV Mock Mgmt.";
    begin
        LibraryAzureKVMockMgmt.InitMockAzureKeyvaultSecretProvider();
        LibraryAzureKVMockMgmt.AddMockAzureKeyvaultSecretProviderMapping('EABaseUrl', MockServiceBaseUrlTok);
        LibraryAzureKVMockMgmt.UseAzureKeyvaultSecretProvider();
    end;

    local procedure ClearMockServiceBaseUrl()
    var
        AzureKeyVaultTestLibrary: Codeunit "Azure Key Vault Test Library";
    begin
        AzureKeyVaultTestLibrary.ClearSecrets();
    end;

    local procedure SetMockServiceResponse(StatusCode: Integer; Body: Text)
    begin
        MockResponseStatusCode := StatusCode;
        MockResponseBody := Body;
        MockRequestCount := 0;
        MockRequestPath := '';
    end;

    local procedure GetErpConfigFailureMessage(HttpMethod: Text; ResponseReceived: Boolean; HttpStatusCode: Integer; ResponseBody: Text): Text
    var
        EAHttpClient: Codeunit "EA Http Client";
        FailureErrorInfo: ErrorInfo;
    begin
        FailureErrorInfo := EAHttpClient.GetErpConfigFailureErrorInfo(HttpMethod, ResponseReceived, HttpStatusCode, ResponseBody, CreateGuid());
        exit(FailureErrorInfo.Message);
    end;

    local procedure Initialize()
    begin
        LibraryTestInitialize.OnTestInitialize(Codeunit::"Expense Agent Config. Test");
    end;

    local procedure PrepareAadApplication(var AadApplication: Record "AAD Application"; State: Option)
    var
        AccessControl: Record "Access Control";
        ExpenseAgentEntraApp: Codeunit "Expense Agent Entra App Mgt.";
    begin
        AadApplication.Get(ExpenseAgentEntraApp.GetAadAppId());
        if AadApplication.State <> State then begin
            AadApplication.Validate(State, State);
            AadApplication.Modify(true);
        end;

        AccessControl.SetRange("User Security ID", AadApplication."User ID");
        AccessControl.DeleteAll(true);
    end;

    local procedure AssignPermission(AadApplication: Record "AAD Application"; PermissionSetId: Code[20]; CompanyNameValue: Text[30])
    var
        AggregatePermissionSet: Record "Aggregate Permission Set";
    begin
        if PermissionSetId = ExpenseAgentPermissionSetTok then begin
            GetExpenseAgentPermissionSet(AggregatePermissionSet);
            AssignPermission(AadApplication, AggregatePermissionSet, CompanyNameValue);
            exit;
        end;

        UserPermissionsLibrary.AssignPermissionSetToUser(AadApplication."User ID", PermissionSetId, CompanyNameValue);
    end;

    local procedure AssignPermission(AadApplication: Record "AAD Application"; AggregatePermissionSet: Record "Aggregate Permission Set"; CompanyNameValue: Text[30])
    var
        AccessControl: Record "Access Control";
    begin
        AadApplication.Get(AadApplication."Client Id");
        AccessControl.Init();
        AccessControl."User Security ID" := AadApplication."User ID";
        AccessControl."Role ID" := AggregatePermissionSet."Role ID";
        AccessControl."Company Name" := CompanyNameValue;
        AccessControl.Scope := AggregatePermissionSet.Scope;
        AccessControl."App ID" := AggregatePermissionSet."App ID";
        AccessControl.Insert(true);
    end;

    local procedure GetOtherCompanyName(): Text[30]
    begin
        exit(CopyStr(Format(CreateGuid()), 1, 30));
    end;

    local procedure InsertAccessControl(ExpenseAgentSetup: Record "Expense Agent Setup"; CanConfigureAgent: Boolean; CanWorkOnBehalf: Boolean)
    var
        ExpenseAgentAccessControl: Record "Expense Agent Access Control";
    begin
        ExpenseAgentAccessControl."Setup System ID" := ExpenseAgentSetup.SystemId;
        ExpenseAgentAccessControl."User Security ID" := CreateGuid();
        ExpenseAgentAccessControl."Can Configure Agent" := CanConfigureAgent;
        ExpenseAgentAccessControl."Can Work on Behalf" := CanWorkOnBehalf;
        ExpenseAgentAccessControl.Insert();
    end;

    local procedure GetCurrentCompanyName(): Text[30]
    begin
        exit(CopyStr(CompanyName(), 1, 30));
    end;

    local procedure VerifyAadApplicationState(ExpectedState: Option)
    var
        AadApplication: Record "AAD Application";
        ExpenseAgentEntraApp: Codeunit "Expense Agent Entra App Mgt.";
    begin
        AadApplication.Get(ExpenseAgentEntraApp.GetAadAppId());
        Assert.AreEqual(ExpectedState, AadApplication.State, 'The Entra application state is incorrect.');
    end;

    local procedure SetAadApplicationState(State: Option)
    var
        AadApplication: Record "AAD Application";
        ExpenseAgentEntraApp: Codeunit "Expense Agent Entra App Mgt.";
    begin
        AadApplication.Get(ExpenseAgentEntraApp.GetAadAppId());
        AadApplication.Validate(State, State);
        AadApplication.Modify(true);
    end;

    local procedure VerifyPermissionExists(AadApplication: Record "AAD Application"; PermissionSetId: Code[20]; CompanyNameValue: Text[30])
    begin
        VerifyPermissionCount(AadApplication, PermissionSetId, CompanyNameValue, 1);
    end;

    local procedure VerifyPermissionDoesNotExist(AadApplication: Record "AAD Application"; PermissionSetId: Code[20]; CompanyNameValue: Text[30])
    begin
        VerifyPermissionCount(AadApplication, PermissionSetId, CompanyNameValue, 0);
    end;

    local procedure VerifyPermissionCount(AadApplication: Record "AAD Application"; PermissionSetId: Code[20]; CompanyNameValue: Text[30]; ExpectedCount: Integer)
    var
        AccessControl: Record "Access Control";
        AggregatePermissionSet: Record "Aggregate Permission Set";
    begin
        AadApplication.Get(AadApplication."Client Id");
        AccessControl.SetRange("User Security ID", AadApplication."User ID");
        if PermissionSetId = ExpenseAgentPermissionSetTok then begin
            GetExpenseAgentPermissionSet(AggregatePermissionSet);
            AccessControl.SetRange(Scope, AggregatePermissionSet.Scope);
            AccessControl.SetRange("App ID", AggregatePermissionSet."App ID");
        end;
        AccessControl.SetRange("Role ID", PermissionSetId);
        AccessControl.SetRange("Company Name", CompanyNameValue);
        Assert.AreEqual(ExpectedCount, AccessControl.Count(), 'The number of matching Entra app permissions is incorrect.');
    end;

    local procedure GetExpenseAgentPermissionSet(var AggregatePermissionSet: Record "Aggregate Permission Set")
    begin
        GetPermissionSet(AggregatePermissionSet, ExpenseAgentPermissionSetTok);
    end;

    local procedure GetPermissionSet(var AggregatePermissionSet: Record "Aggregate Permission Set"; PermissionSetId: Code[20])
    var
        ExpenseAgentAppId: Guid;
    begin
        Evaluate(ExpenseAgentAppId, ExpenseAgentAppIdTok);
        AggregatePermissionSet.SetRange("App ID", ExpenseAgentAppId);
        AggregatePermissionSet.SetRange("Role ID", PermissionSetId);
        AggregatePermissionSet.FindFirst();
    end;

    local procedure MakeCurrentExpenseAgentPermissionGlobal(AadApplication: Record "AAD Application")
    var
        AccessControl: Record "Access Control";
        AggregatePermissionSet: Record "Aggregate Permission Set";
    begin
        GetExpenseAgentPermissionSet(AggregatePermissionSet);
        AccessControl.Get(
            AadApplication."User ID",
            AggregatePermissionSet."Role ID",
            GetCurrentCompanyName(),
            AggregatePermissionSet.Scope,
            AggregatePermissionSet."App ID");
        AccessControl.Rename(
            AadApplication."User ID",
            AggregatePermissionSet."Role ID",
            '',
            AggregatePermissionSet.Scope,
            AggregatePermissionSet."App ID");
    end;
}
