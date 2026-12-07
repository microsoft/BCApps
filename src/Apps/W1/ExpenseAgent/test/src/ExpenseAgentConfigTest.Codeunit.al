// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Test.ExpenseAgent;

using Microsoft.ExpenseAgent;
using System.Agents;
using System.Environment.Configuration;
using System.Security.AccessControl;
using System.TestLibraries.Security.AccessControl;

codeunit 148361 "Expense Agent Config. Test"
{
    Subtype = Test;
    TestType = UnitTest;
    TestPermissions = Disabled;
    Permissions =
        tabledata "AAD Application" = rm,
        tabledata "Access Control" = rid,
        tabledata "User Personalization" = rm;

    var
        Assert: Codeunit Assert;
        LibraryTestInitialize: Codeunit "Library - Test Initialize";
        UserPermissionsLibrary: Codeunit "User Permissions Library";
        ExpenseAgentAppIdTok: Label '66efe10c-8033-403b-a86d-77c0887178ba', Locked = true;
        ExpenseAgentPermissionSetTok: Label 'Expense Agent', Locked = true;
        UnrelatedPermissionSetTok: Label 'D365 BASIC', Locked = true;
        JsonPropertyMissingErr: Label 'The %1 property is missing.', Comment = '%1 = JSON property name';

    [Test]
    procedure StoredAgentWithoutCurrentCompanyAccessIsNotReused()
    var
        ExpenseAgentSetup: Record "Expense Agent Setup";
        AgentUserSecurityID: Guid;
    begin
        // [SCENARIO 656430] A stored agent that cannot access the current company, such as one from a deleted company, is not reused
        Initialize();

        // [GIVEN] An Expense Agent set up in the current company without access to it, referenced by the setup
        AgentUserSecurityID := CreateExpenseAgent(GetCurrentCompanyName(), false);
        SetSetupAgent(ExpenseAgentSetup, AgentUserSecurityID);

        // [WHEN] Resolving the current-company agent
        // [THEN] The inaccessible agent is not returned
        Assert.AreNotEqual(AgentUserSecurityID, ExpenseAgentSetup.GetCurrentCompanyAgentUserSecurityID(), 'An agent without access to the current company must not be reused.');
    end;

    [Test]
    procedure AgentFromCurrentCompanyWithAccessIsRecovered()
    var
        ExpenseAgentSetup: Record "Expense Agent Setup";
        AgentUserSecurityID: Guid;
        NullGuid: Guid;
    begin
        // [SCENARIO 656430] A lost setup reference is recovered from the agent that was set up in, and can access, the current company
        Initialize();

        // [GIVEN] An Expense Agent set up in the current company with access to it, and no other Expense Agent with access
        AgentUserSecurityID := CreateExpenseAgent(GetCurrentCompanyName(), true);
        RemoveCurrentCompanyAccessFromOtherExpenseAgents(AgentUserSecurityID);

        // [GIVEN] The setup does not reference an agent
        SetSetupAgent(ExpenseAgentSetup, NullGuid);

        // [WHEN] Resolving the current-company agent
        // [THEN] The agent is recovered
        Assert.AreEqual(AgentUserSecurityID, ExpenseAgentSetup.GetCurrentCompanyAgentUserSecurityID(), 'The current-company agent must be recovered.');
    end;

    [Test]
    procedure AgentFromAnotherCompanyWithAccessIsNotAdopted()
    var
        ExpenseAgentSetup: Record "Expense Agent Setup";
        AgentUserSecurityID: Guid;
        NullGuid: Guid;
    begin
        // [SCENARIO 656430] An agent set up in another company is not adopted even when it was also granted access to the current company
        Initialize();

        // [GIVEN] An Expense Agent set up in company "B" that also has access to the current company
        AgentUserSecurityID := CreateExpenseAgent(GetOtherCompanyName(), true);

        // [GIVEN] The setup does not reference an agent
        SetSetupAgent(ExpenseAgentSetup, NullGuid);

        // [WHEN] Resolving the current-company agent
        // [THEN] The other company's agent is not adopted
        Assert.AreNotEqual(AgentUserSecurityID, ExpenseAgentSetup.GetCurrentCompanyAgentUserSecurityID(), 'An agent set up in another company must not be adopted.');
    end;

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

    local procedure CreateExpenseAgent(OriginCompanyName: Text[30]; WithCurrentCompanyAccess: Boolean) AgentUserSecurityID: Guid
    var
        AccessControl: Record "Access Control";
        AggregatePermissionSet: Record "Aggregate Permission Set";
        UserPersonalization: Record "User Personalization";
        TempAgentAccessControl: Record "Agent Access Control" temporary;
        Agent: Codeunit Agent;
        UserName: Code[50];
    begin
        UserName := CopyStr('EA TEST ' + DelChr(Format(CreateGuid()), '=', '{}-'), 1, MaxStrLen(UserName));
        AgentUserSecurityID := Agent.Create("Agent Metadata Provider"::"Expense Agent", UserName, 'Expense Agent', TempAgentAccessControl);

        // Control the agent's company access and originating company explicitly.
        AccessControl.SetRange("User Security ID", AgentUserSecurityID);
        AccessControl.DeleteAll();
        if WithCurrentCompanyAccess then begin
            GetExpenseAgentPermissionSet(AggregatePermissionSet);
            AccessControl.Init();
            AccessControl."User Security ID" := AgentUserSecurityID;
            AccessControl."Role ID" := AggregatePermissionSet."Role ID";
            AccessControl."Company Name" := GetCurrentCompanyName();
            AccessControl.Scope := AggregatePermissionSet.Scope;
            AccessControl."App ID" := AggregatePermissionSet."App ID";
            AccessControl.Insert();
        end;

        UserPersonalization.Get(AgentUserSecurityID);
        UserPersonalization.Company := OriginCompanyName;
        UserPersonalization.Modify();
    end;

    local procedure RemoveCurrentCompanyAccessFromOtherExpenseAgents(KeepAgentUserSecurityID: Guid)
    var
        AgentRecord: Record Agent;
        AccessControl: Record "Access Control";
    begin
        AgentRecord.SetRange("Agent Metadata Provider", "Agent Metadata Provider"::"Expense Agent");
        if AgentRecord.FindSet() then
            repeat
                if AgentRecord."User Security ID" <> KeepAgentUserSecurityID then begin
                    AccessControl.SetRange("User Security ID", AgentRecord."User Security ID");
                    AccessControl.SetFilter("Company Name", '%1|%2', GetCurrentCompanyName(), '');
                    AccessControl.DeleteAll();
                end;
            until AgentRecord.Next() = 0;
    end;

    local procedure SetSetupAgent(var ExpenseAgentSetup: Record "Expense Agent Setup"; AgentUserSecurityID: Guid)
    begin
        ExpenseAgentSetup.InitRecord();
        ExpenseAgentSetup.Get();
        ExpenseAgentSetup."User Security ID" := AgentUserSecurityID;
        ExpenseAgentSetup.Modify();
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
