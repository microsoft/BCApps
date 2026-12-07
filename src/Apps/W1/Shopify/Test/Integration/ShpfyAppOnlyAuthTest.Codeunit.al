// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Integration.Shopify.Test;

using Microsoft.Integration.Shopify;
using System.Security.Encryption;
using System.Test.Library;
using System.TestLibraries.Azure.KeyVault;
using System.TestLibraries.Environment;
using System.TestLibraries.Upgrade;
using System.TestLibraries.Utilities;
using System.Text;
using System.Upgrade;
using System.Utilities;

codeunit 139627 "Shpfy App-Only Auth Test"
{
    Subtype = Test;
    TestType = IntegrationTest;
    TestPermissions = Disabled;
    TestHttpRequestPolicy = BlockOutboundRequests;

    var
        AuthenticationMgt: Codeunit "Shpfy Authentication Mgt.";
        AzureKeyVaultLibrary: Codeunit "Azure Key Vault Test Library";
        EnvironmentLibrary: Codeunit "Environment Info Test Library";
        LibraryAssert: Codeunit "Library Assert";
        PrivateKey: SecretText;
        TokenRequests: Integer;
        ApiRequests: Integer;
        TransientFailures: Integer;
        ApiFailures: Integer;
        InitialApiTransientFailure: Boolean;
        LegacyValidationMode: Boolean;
        LegacyValidationStatus: Integer;
        LegacyValidationStore: Text;
        LegacyValidationClientId: Text;
        LegacyValidationRequests: Integer;
        TokenStatus: Integer;
        ExpiresIn: Integer;
        GrantedScope: Text;
        StoreTok: Label 'shpfyapplicationtokentest.myshopify.com', Locked = true;
        ClientIdTok: Label 'shopify-test-client', Locked = true;
        KeyIdTok: Label 'shopify-test-key', Locked = true;
        AcquiredTokenTok: Label 'test-application-only-token', Locked = true;
        CachedTokenTok: Label 'test-cached-token', Locked = true;
        UpgradeRollbackTok: Label 'Roll back the token upgrade verification.', Locked = true;
        OtherStoreTok: Label 'shpfyotherapplicationtokentest.myshopify.com', Locked = true;
        AuthorizationCodeTok: Label 'test-shopify-authorization-code', Locked = true;

    [Test]
    [HandlerFunctions('HttpHandler')]
    [NonDebuggable]
    procedure AssertionIsSignedForTheStoreAndHasUniqueNonce()
    var
        AppOnlyAuth: Codeunit "Shpfy App-Only Auth";
        FirstAssertion: Text;
        SecondAssertion: Text;
        FirstClaims: JsonObject;
        SecondClaims: JsonObject;
        Value: JsonToken;
        FirstNonce: Text;
        Parts: List of [Text];
        IssuedAt: BigInteger;
        ExpiresAt: BigInteger;
    begin
        Initialize();
        FirstAssertion := AppOnlyAuth.CreateClientAssertion(StoreTok, ClientIdTok).Unwrap();
        SecondAssertion := AppOnlyAuth.CreateClientAssertion(StoreTok, ClientIdTok).Unwrap();
        VerifySignature(FirstAssertion);
        VerifySignature(SecondAssertion);
        Parts := FirstAssertion.Split('.');
        FirstClaims.ReadFrom(DecodeBase64Url(Parts.Get(2)));
        Parts := SecondAssertion.Split('.');
        SecondClaims.ReadFrom(DecodeBase64Url(Parts.Get(2)));
        FirstClaims.Get('aud', Value);
        LibraryAssert.AreEqual('https://' + StoreTok + '/admin/oauth/access_token', Value.AsValue().AsText(), 'The assertion must target this store.');
        FirstClaims.Get('iss', Value);
        LibraryAssert.AreEqual(ClientIdTok, Value.AsValue().AsText(), 'The issuer must be the Shopify client ID.');
        FirstClaims.Get('sub', Value);
        LibraryAssert.AreEqual(ClientIdTok, Value.AsValue().AsText(), 'The subject must be the Shopify client ID.');
        FirstClaims.Get('iat', Value);
        IssuedAt := Value.AsValue().AsBigInteger();
        FirstClaims.Get('exp', Value);
        ExpiresAt := Value.AsValue().AsBigInteger();
        LibraryAssert.IsTrue((IssuedAt > 0) and (ExpiresAt > IssuedAt) and (ExpiresAt - IssuedAt <= 300), 'The assertion needs a positive lifetime within Shopify''s five-minute limit.');
        FirstClaims.Get('jti', Value);
        FirstNonce := Value.AsValue().AsText();
        SecondClaims.Get('jti', Value);
        LibraryAssert.AreNotEqual(FirstNonce, Value.AsValue().AsText(), 'Each assertion needs a new nonce.');
        Cleanup();
    end;

    [Test]
    [HandlerFunctions('HttpHandler')]
    procedure FirstAcquisitionIsCached()
    var
        RegisteredStore: Record "Shpfy Registered Store New";
    begin
        Initialize();
        AuthenticationMgt.EnsureValidAccessToken(StoreTok);
        AuthenticationMgt.EnsureValidAccessToken(StoreTok);
        RegisteredStore.Get(StoreTok);
        LibraryAssert.AreEqual(1, TokenRequests, 'The second request must reuse the cache.');
        LibraryAssert.IsFalse(IsNullGuid(RegisteredStore."Token Generation"), 'Acquisition must establish a new generation.');
        LibraryAssert.IsTrue(RegisteredStore."Token Renew At" < RegisteredStore."Token Expires At", 'Renewal must precede expiry.');
        Cleanup();
    end;

    [Test]
    [HandlerFunctions('HttpHandler')]
    procedure OldOfflineCacheIsNotUsedWhenAcquisitionFails()
    var
        RegisteredStore: Record "Shpfy Registered Store New";
    begin
        Initialize();
        RegisteredStore.Get(StoreTok);
        RegisteredStore."Actual Scope" := AuthenticationMgt.GetScope();
        RegisteredStore."Token Expires At" := CurrentDateTime() + 3600000;
        RegisteredStore."Token Renew At" := CurrentDateTime() + 3000000;
        RegisteredStore.SetAccessToken(Format(CachedTokenTok));
        RegisteredStore.Modify();
        Commit();
        TransientFailures := -1;

        asserterror AuthenticationMgt.EnsureValidAccessToken(StoreTok);

        LibraryAssert.ExpectedError('temporary problem');
        LibraryAssert.AreEqual(3, TokenRequests, 'Only application-only acquisition should be retried.');
        Cleanup();
    end;

    [Test]
    [HandlerFunctions('HttpHandler')]
    procedure TransientFailureIsRetried()
    begin
        Initialize();
        TransientFailures := 1;
        AuthenticationMgt.EnsureValidAccessToken(StoreTok);
        LibraryAssert.AreEqual(2, TokenRequests, 'A temporary failure must be retried.');
        Cleanup();
    end;

    [Test]
    [HandlerFunctions('HttpHandler')]
    [NonDebuggable]
    procedure TransientRenewalFailureRetainsAnAcceptedToken()
    var
        RegisteredStore: Record "Shpfy Registered Store New";
    begin
        Initialize();
        SeedAcceptedToken();
        RegisteredStore.Get(StoreTok);
        RegisteredStore."Token Renew At" := 0DT;
        RegisteredStore.Modify();
        TransientFailures := -1;
        AuthenticationMgt.EnsureValidAccessToken(StoreTok);
        RegisteredStore.Get(StoreTok);
        LibraryAssert.AreEqual(CachedTokenTok, RegisteredStore.GetAccessToken().Unwrap(), 'A still-valid application token can survive a temporary renewal failure.');
        LibraryAssert.AreEqual(3, TokenRequests, 'Acquisition attempts must be bounded.');
        Cleanup();
    end;

    [Test]
    [HandlerFunctions('HttpHandler')]
    procedure RejectedAcquisitionIsNotRetried()
    begin
        Initialize();
        TokenStatus := 401;
        asserterror AuthenticationMgt.EnsureValidAccessToken(StoreTok);
        LibraryAssert.ExpectedError('HTTP 401');
        LibraryAssert.AreEqual(1, TokenRequests, 'A rejected assertion must not be retried blindly.');
        Cleanup();
    end;

    [Test]
    [HandlerFunctions('HttpHandler')]
    procedure AdditionalGrantedScopesAreAccepted()
    begin
        Initialize();
        GrantedScope += ',read_content';
        AuthenticationMgt.EnsureValidAccessToken(StoreTok);
        LibraryAssert.IsTrue(AuthenticationMgt.HasRequiredScopes(GrantedScope.Replace('read_locations', 'write_locations')), 'A write grant covers its corresponding read permission.');
        LibraryAssert.AreEqual(1, TokenRequests, 'Extra granted scopes must not require another acquisition.');
        Cleanup();
    end;

    [Test]
    [HandlerFunctions('HttpHandler')]
    procedure CachedGrantedScopesDoNotRequireRequestedScopeEquality()
    var
        RegisteredStore: Record "Shpfy Registered Store New";
    begin
        Initialize();
        SeedAcceptedToken();
        RegisteredStore.Get(StoreTok);
        RegisteredStore."Requested Scope" := 'write_products';
        RegisteredStore."Actual Scope" := CopyStr(GrantedScope + ',read_content', 1, MaxStrLen(RegisteredStore."Actual Scope"));
        RegisteredStore.Modify();
        ExecuteApi(0);
        LibraryAssert.AreEqual(0, TokenRequests, 'Sufficient granted permissions must not require another acquisition.');
        LibraryAssert.AreEqual(1, ApiRequests, 'The communication path must accept sufficient grants from an earlier scope request.');
        Cleanup();
    end;

    [Test]
    [HandlerFunctions('HttpHandler')]
    procedure MissingRequiredScopesAreReported()
    var
        RegisteredStore: Record "Shpfy Registered Store New";
    begin
        Initialize();
        GrantedScope := 'read_products';
        asserterror AuthenticationMgt.EnsureValidAccessToken(StoreTok);
        LibraryAssert.ExpectedError('missing required permissions');
        RegisteredStore.Get(StoreTok);
        LibraryAssert.IsTrue(RegisteredStore.GetAccessToken().IsEmpty(), 'An insufficient grant must not become the active cache.');
        Cleanup();
    end;

    [Test]
    [HandlerFunctions('HttpHandler')]
    procedure InvalidExpiryDoesNotCreateACache()
    var
        RegisteredStore: Record "Shpfy Registered Store New";
    begin
        Initialize();
        ExpiresIn := 0;
        asserterror AuthenticationMgt.EnsureValidAccessToken(StoreTok);
        LibraryAssert.ExpectedError('invalid application-only token response');
        RegisteredStore.Get(StoreTok);
        LibraryAssert.IsTrue(IsNullGuid(RegisteredStore."Token Generation"), 'Malformed responses must not create a cache generation.');
        Cleanup();
    end;

    [Test]
    [HandlerFunctions('HttpHandler')]
    procedure StaleUnauthorizedResponseDoesNotInvalidateANewerToken()
    var
        RegisteredStore: Record "Shpfy Registered Store New";
        UsedGeneration: Guid;
        CurrentGeneration: Guid;
    begin
        Initialize();
        SeedAcceptedToken();
        UsedGeneration := CreateGuid();
        RegisteredStore.Get(StoreTok);
        CurrentGeneration := RegisteredStore."Token Generation";
        LibraryAssert.IsTrue(AuthenticationMgt.ReacquireAccessToken(StoreTok, UsedGeneration), 'The caller can retry with the token already acquired by another session.');
        RegisteredStore.Get(StoreTok);
        LibraryAssert.AreEqual(CurrentGeneration, RegisteredStore."Token Generation", 'A stale 401 must not invalidate the current generation.');
        Cleanup();
    end;

    [Test]
    [HandlerFunctions('HttpHandler')]
    procedure ApiUnauthorizedReacquiresAndRetriesOnce()
    begin
        Initialize();
        SeedAcceptedToken();
        ApiFailures := 1;
        ExecuteApi(0);
        LibraryAssert.AreEqual(1, TokenRequests, 'A rejected API token needs one replacement.');
        LibraryAssert.AreEqual(2, ApiRequests, 'The API call must be retried once.');
        Cleanup();
    end;

    [Test]
    [HandlerFunctions('HttpHandler')]
    procedure SecondUnauthorizedResponseStopsTheRequest()
    var
        RegisteredStore: Record "Shpfy Registered Store New";
    begin
        Initialize();
        SeedAcceptedToken();
        ApiFailures := -1;
        asserterror ExecuteApi(0);
        LibraryAssert.ExpectedError('after token acquisition');
        LibraryAssert.AreEqual(1, TokenRequests, 'A persistent API rejection must not cause another token acquisition.');
        LibraryAssert.AreEqual(2, ApiRequests, 'The API retry must be bounded.');
        RegisteredStore.Get(StoreTok);
        LibraryAssert.AreEqual(0DT, RegisteredStore."Token Expires At", 'The rejected replacement must not remain a usable cache.');
        Cleanup();
    end;

    [Test]
    [HandlerFunctions('HttpHandler')]
    procedure UnauthorizedResponseAfterServerRetryReacquiresOnce()
    begin
        Initialize();
        SeedAcceptedToken();
        InitialApiTransientFailure := true;
        ApiFailures := 2;
        ExecuteApi(1);
        LibraryAssert.AreEqual(1, TokenRequests, 'A 401 after a server retry must still acquire a replacement.');
        LibraryAssert.AreEqual(3, ApiRequests, 'The server retry and authentication retry must both be bounded.');
        Cleanup();
    end;

    [Test]
    [HandlerFunctions('HttpHandler')]
    procedure FailedForcedAcquisitionDoesNotReuseTheRejectedToken()
    var
        RegisteredStore: Record "Shpfy Registered Store New";
    begin
        Initialize();
        SeedAcceptedToken();
        RegisteredStore.Get(StoreTok);
        TransientFailures := -1;
        asserterror AuthenticationMgt.ReacquireAccessToken(StoreTok, RegisteredStore."Token Generation");
        LibraryAssert.ExpectedError('temporary problem');
        RegisteredStore.Get(StoreTok);
        LibraryAssert.AreEqual(0DT, RegisteredStore."Token Expires At", 'Invalidation must survive the acquisition error.');
        Cleanup();
    end;

    [Test]
    [HandlerFunctions('HttpHandler')]
    procedure UpgradeInvalidatesExistingCredentialsOnlyOnce()
    begin
        Initialize();
        SeedAcceptedToken();
        asserterror VerifyUpgradeAndRollback();
        LibraryAssert.ExpectedError(UpgradeRollbackTok);
        Cleanup();
    end;

    [Test]
    [HandlerFunctions('HttpHandler')]
    procedure FabricatedRegistrationDoesNotAcquireAToken()
    var
        RegisteredStore: Record "Shpfy Registered Store New";
    begin
        Initialize();
        RegisteredStore.Get(StoreTok);
        RegisteredStore.ClearTokens();
        RegisteredStore."Actual Scope" := AuthenticationMgt.GetScope();
        RegisteredStore."Token Expires At" := CurrentDateTime() + 3600000;
        RegisteredStore."Token Generation" := CreateGuid();
        RegisteredStore.Modify();
        Commit();
        asserterror ExecuteApi(0);
        LibraryAssert.ExpectedError('not approved to connect');
        LibraryAssert.AreEqual(0, TokenRequests, 'Editable registration metadata must not authorize token issuance.');
        LibraryAssert.AreEqual(0, ApiRequests, 'An unapproved connection must not call Shopify.');
        Cleanup();
    end;

    [Test]
    [HandlerFunctions('HttpHandler')]
    procedure CachedTokenWithoutApprovalIsNotUsed()
    var
        RegisteredStore: Record "Shpfy Registered Store New";
    begin
        Initialize();
        RegisteredStore.Get(StoreTok);
        RegisteredStore.ClearTokens();
        SeedAcceptedToken();
        LibraryAssert.IsFalse(AuthenticationMgt.AccessTokenExist(StoreTok), 'A cached token is not company authorization.');
        asserterror ExecuteApi(0);
        LibraryAssert.ExpectedError('not approved to connect');
        LibraryAssert.AreEqual(0, TokenRequests, 'A copied cache must not authorize replacement tokens.');
        LibraryAssert.AreEqual(0, ApiRequests, 'A copied cache must not bypass approval.');
        Cleanup();
    end;

    [Test]
    [HandlerFunctions('HttpHandler')]
    procedure RenamedRegistrationCannotReuseApproval()
    var
        RegisteredStore: Record "Shpfy Registered Store New";
    begin
        Initialize();
        RegisteredStore.Get(StoreTok);
        RegisteredStore.Rename(OtherStoreTok);
        asserterror AuthenticationMgt.EnsureValidAccessToken(OtherStoreTok);
        LibraryAssert.ExpectedError('not approved to connect');
        LibraryAssert.AreEqual(0, TokenRequests, 'Approval must bind the store, not only the row SystemId.');
        RegisteredStore.Rename(StoreTok);
        Cleanup();
    end;

    [Test]
    [HandlerFunctions('HttpHandler')]
    procedure LegacyValidationRequiresMatchingStoreAndApp()
    var
        RegisteredStore: Record "Shpfy Registered Store New";
    begin
        Initialize();
        RegisteredStore.Get(StoreTok);
        RegisteredStore.ClearTokens();
        SeedAcceptedToken();
        RegisteredStore.Get(StoreTok);
        LegacyValidationMode := true;
        LegacyValidationStore := OtherStoreTok;
        LibraryAssert.IsFalse(AuthenticationMgt.ValidateLegacyStoreAccess(StoreTok, RegisteredStore.GetAccessToken()), 'The returned permanent store must match.');
        LegacyValidationStore := StoreTok;
        LegacyValidationClientId := 'another-shopify-app';
        LibraryAssert.IsFalse(AuthenticationMgt.ValidateLegacyStoreAccess(StoreTok, RegisteredStore.GetAccessToken()), 'The credential must belong to the connector app.');
        LegacyValidationClientId := ClientIdTok;
        LibraryAssert.IsTrue(AuthenticationMgt.ValidateLegacyStoreAccess(StoreTok, RegisteredStore.GetAccessToken()), 'Matching legacy access can be validated.');
        LibraryAssert.IsFalse(AuthenticationMgt.AccessTokenExist(StoreTok), 'Read-only validation alone must not grant approval.');
        LibraryAssert.AreEqual(0, TokenRequests, 'Legacy validation must not mint tokens.');
        Cleanup();
    end;

    [Test]
    [HandlerFunctions('HttpHandler')]
    procedure RejectedLegacyAccessDoesNotUseRefresh()
    var
        RegisteredStore: Record "Shpfy Registered Store New";
    begin
        Initialize();
        SeedAcceptedToken();
        RegisteredStore.Get(StoreTok);
        LegacyValidationMode := true;
        LegacyValidationStatus := 401;
        LibraryAssert.IsFalse(AuthenticationMgt.ValidateLegacyStoreAccess(StoreTok, RegisteredStore.GetAccessToken()), 'Expired or rejected access requires approval.');
        LibraryAssert.AreEqual(1, LegacyValidationRequests, 'A rejected legacy credential must not be retried.');
        LibraryAssert.AreEqual(0, TokenRequests, 'Migration must never refresh the offline chain.');
        Cleanup();
    end;

    [Test]
    [HandlerFunctions('HttpHandler')]
    procedure MigrationCannotBeStagedOutsideUpgrade()
    var
        RegisteredStore: Record "Shpfy Registered Store New";
    begin
        Initialize();
        SeedAcceptedToken();
        RegisteredStore.Get(StoreTok);
        asserterror AuthenticationMgt.StageLegacyStoreApproval(RegisteredStore);
        LibraryAssert.ExpectedError('only be staged during the upgrade');
        LibraryAssert.AreEqual(0, TokenRequests, 'Ordinary callers must not create migration eligibility.');
        Cleanup();
    end;

    [Test]
    [HandlerFunctions('HttpHandler')]
    procedure ApprovalCompletionRequiresMatchingState()
    var
        RegisteredStore: Record "Shpfy Registered Store New";
        AuthorizationCode: SecretText;
        CodeText: Text;
    begin
        Initialize();
        RegisteredStore.Get(StoreTok);
        RegisteredStore.ClearTokens();
        AuthenticationMgt.BeginStoreApproval(StoreTok);
        CodeText := AuthorizationCodeTok;
        AuthorizationCode := CodeText;
        asserterror AuthenticationMgt.CompleteStoreApproval(StoreTok, Format(CreateGuid(), 0, 4), AuthorizationCode);
        LibraryAssert.ExpectedError('state parameter value does not match');
        LibraryAssert.AreEqual(0, TokenRequests, 'Invalid correlation must fail before exchanging the code.');
        LibraryAssert.IsFalse(AuthenticationMgt.AccessTokenExist(StoreTok), 'Invalid state must not create approval.');
        Cleanup();
    end;

    [NonDebuggable]
    local procedure Initialize()
    var
        RegisteredStore: Record "Shpfy Registered Store New";
        RSA: Codeunit RSA;
        MockKeyVault: DotNet MockAzureKeyVaultSecretProvider;
        State: Text;
        CodeText: Text;
        AuthorizationCode: SecretText;
    begin
        if RegisteredStore.Get(StoreTok) then begin
            RegisteredStore.ClearTokens();
            RegisteredStore.Delete();
        end;
        RegisteredStore.Init();
        RegisteredStore.Store := StoreTok;
        RegisteredStore.Insert();
        EnvironmentLibrary.SetTestabilitySoftwareAsAService(true);
        RSA.InitializeRSA(2048);
        PrivateKey := RSA.ToSecretXmlString(true);
        MockKeyVault := MockKeyVault.MockAzureKeyVaultSecretProvider();
        MockKeyVault.AddSecretMapping('ShopifyApiKey', ClientIdTok);
        MockKeyVault.AddSecretMapping('ShopifyApiSecret', 'test-shopify-client-secret');
        MockKeyVault.AddSecretMapping('ShopifySigningKeyId', KeyIdTok);
        MockKeyVault.AddSecretMapping('ShopifySigningKey', PrivateKey.Unwrap());
        AzureKeyVaultLibrary.SetAzureKeyVaultSecretProvider(MockKeyVault);
        TokenRequests := 0;
        ApiRequests := 0;
        TransientFailures := 0;
        ApiFailures := 0;
        InitialApiTransientFailure := false;
        LegacyValidationMode := false;
        LegacyValidationStatus := 200;
        LegacyValidationStore := StoreTok;
        LegacyValidationClientId := ClientIdTok;
        LegacyValidationRequests := 0;
        TokenStatus := 200;
        ExpiresIn := 3600;
        GrantedScope := AuthenticationMgt.GetScope();
        Commit();
        State := AuthenticationMgt.BeginStoreApproval(StoreTok);
        CodeText := AuthorizationCodeTok;
        AuthorizationCode := CodeText;
        AuthenticationMgt.CompleteStoreApproval(StoreTok, State, AuthorizationCode);
        RegisteredStore.Get(StoreTok);
        RegisteredStore.ClearTokenCache();
        Commit();
        TokenRequests := 0;
        ApiRequests := 0;
    end;

    local procedure Cleanup()
    var
        RegisteredStore: Record "Shpfy Registered Store New";
    begin
        AzureKeyVaultLibrary.ClearSecrets();
        EnvironmentLibrary.SetTestabilitySoftwareAsAService(false);
        if RegisteredStore.Get(StoreTok) then begin
            RegisteredStore.ClearTokens();
            RegisteredStore.Delete();
        end;
        Commit();
    end;

    local procedure SeedAcceptedToken()
    var
        RegisteredStore: Record "Shpfy Registered Store New";
    begin
        RegisteredStore.Get(StoreTok);
        RegisteredStore."Requested Scope" := AuthenticationMgt.GetScope();
        RegisteredStore."Actual Scope" := AuthenticationMgt.GetScope();
        RegisteredStore."Token Expires At" := CurrentDateTime() + 3600000;
        RegisteredStore."Token Renew At" := CurrentDateTime() + 3000000;
        RegisteredStore."Token Generation" := CreateGuid();
        RegisteredStore.SetAccessToken(Format(CachedTokenTok));
        RegisteredStore.Modify();
        Commit();
    end;

    local procedure ExecuteApi(MaxRetries: Integer)
    var
        Shop: Record "Shpfy Shop";
        CommunicationMgt: Codeunit "Shpfy Communication Mgt.";
        ResponseHeaders: HttpHeaders;
    begin
        Shop.Code := 'TOKEN-TEST';
        Shop."Shopify URL" := CopyStr('https://' + StoreTok, 1, MaxStrLen(Shop."Shopify URL"));
        Shop.Enabled := true;
        CommunicationMgt.SetShop(Shop);
        CommunicationMgt.ExecuteWebRequest('https://' + StoreTok + '/admin/api/2026-07/graphql.json', 'POST', '{"query":"{ shop { id } }"}', ResponseHeaders, MaxRetries, false);
    end;

    local procedure VerifyUpgradeAndRollback()
    var
        RegisteredStore: Record "Shpfy Registered Store New";
        UpgradeMgt: Codeunit "Shpfy Upgrade Mgt.";
        UpgradeTag: Codeunit "Upgrade Tag";
        UpgradeTagLibrary: Codeunit "Upgrade Tag Library";
    begin
        if UpgradeTag.HasUpgradeTag(UpgradeMgt.GetApplicationOnlyTokensUpgradeTag()) then
            UpgradeTagLibrary.DeleteUpgradeTag(UpgradeMgt.GetApplicationOnlyTokensUpgradeTag(), CopyStr(CompanyName(), 1, 30));
        UpgradeMgt.ApplicationOnlyTokensUpgrade();
        RegisteredStore.Get(StoreTok);
        LibraryAssert.IsTrue(RegisteredStore.GetAccessToken().IsEmpty(), 'Upgrade must discard the offline cache.');
        LibraryAssert.AreEqual(0DT, RegisteredStore."Token Expires At", 'Upgrade must discard old expiry metadata.');
        RegisteredStore.SetAccessToken(Format(AcquiredTokenTok));
        UpgradeMgt.ApplicationOnlyTokensUpgrade();
        LibraryAssert.IsFalse(RegisteredStore.GetAccessToken().IsEmpty(), 'An already-completed upgrade must not clear tokens again.');
        Error(UpgradeRollbackTok);
    end;

    [NonDebuggable]
    local procedure VerifySignature(Assertion: Text)
    var
        Base64Convert: Codeunit "Base64 Convert";
        DataBlob: Codeunit "Temp Blob";
        SignatureBlob: Codeunit "Temp Blob";
        RSA: Codeunit RSA;
        Parts: List of [Text];
        DataOutStream: OutStream;
        SignatureOutStream: OutStream;
        DataInStream: InStream;
        SignatureInStream: InStream;
        Header: JsonObject;
        Value: JsonToken;
    begin
        Parts := Assertion.Split('.');
        LibraryAssert.AreEqual(3, Parts.Count(), 'The assertion must be a signed JWT.');
        Header.ReadFrom(DecodeBase64Url(Parts.Get(1)));
        Header.Get('alg', Value);
        LibraryAssert.AreEqual('RS256', Value.AsValue().AsText(), 'The signature algorithm must match the public key.');
        Header.Get('kid', Value);
        LibraryAssert.AreEqual(KeyIdTok, Value.AsValue().AsText(), 'The assertion must identify the provisioned key.');
        DataBlob.CreateOutStream(DataOutStream);
        DataOutStream.WriteText(Parts.Get(1) + '.' + Parts.Get(2));
        DataBlob.CreateInStream(DataInStream);
        SignatureBlob.CreateOutStream(SignatureOutStream);
        Base64Convert.FromBase64(ToBase64(Parts.Get(3)), SignatureOutStream);
        SignatureBlob.CreateInStream(SignatureInStream);
        LibraryAssert.IsTrue(RSA.VerifyData(PrivateKey, DataInStream, Enum::"Hash Algorithm"::SHA256, Enum::"RSA Signature Padding"::Pkcs1, SignatureInStream), 'Shopify must be able to verify the assertion signature.');
    end;

    local procedure DecodeBase64Url(Value: Text): Text
    var
        Base64Convert: Codeunit "Base64 Convert";
    begin
        exit(Base64Convert.FromBase64(ToBase64(Value)));
    end;

    local procedure ToBase64(Value: Text): Text
    begin
        Value := Value.Replace('-', '+').Replace('_', '/');
        if StrLen(Value) mod 4 <> 0 then
            Value := PadStr(Value, StrLen(Value) + 4 - StrLen(Value) mod 4, '=');
        exit(Value);
    end;

    [HttpClientHandler]
    internal procedure HttpHandler(Request: TestHttpRequestMessage; var Response: TestHttpResponseMessage): Boolean
    var
        Body: JsonObject;
    begin
        if Request.Path = 'https://' + StoreTok + '/admin/oauth/access_token' then begin
            TokenRequests += 1;
            Response.HttpStatusCode(TokenStatus);
            if (TransientFailures = -1) or (TokenRequests <= TransientFailures) then
                Response.HttpStatusCode(503);
            Body.Add('access_token', AcquiredTokenTok);
            Body.Add('scope', GrantedScope);
            Body.Add('expires_in', ExpiresIn);
            Response.Content.WriteFrom(Format(Body));
            exit(false);
        end;
        if Request.Path = 'https://' + StoreTok + '/admin/api/2026-07/graphql.json' then begin
            if LegacyValidationMode then begin
                LegacyValidationRequests += 1;
                Response.HttpStatusCode(LegacyValidationStatus);
                Response.Content.WriteFrom(StrSubstNo('{"data":{"app":{"apiKey":"%1"},"shop":{"myshopifyDomain":"%2"}}}', LegacyValidationClientId, LegacyValidationStore));
                exit(false);
            end;
            ApiRequests += 1;
            if InitialApiTransientFailure and (ApiRequests = 1) then
                Response.HttpStatusCode(503)
            else
                if (ApiFailures = -1) or (ApiRequests <= ApiFailures) then
                    Response.HttpStatusCode(401)
                else
                    Response.HttpStatusCode(200);
            Response.Content.WriteFrom('{"data":{"shop":{"id":"gid://shopify/Shop/1"}}}');
            exit(false);
        end;
        exit(true);
    end;
}
