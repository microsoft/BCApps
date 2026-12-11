// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Integration.Shopify.Test;

using Microsoft.Integration.Shopify;
using System.Environment;
using System.Test.Library;
using System.TestLibraries.Azure.KeyVault;
using System.TestLibraries.Environment;
using System.TestLibraries.Upgrade;
using System.TestLibraries.Utilities;
using System.Upgrade;

codeunit 139627 "Shpfy Token Refresh Test"
{
    Subtype = Test;
    TestType = IntegrationTest;
    TestPermissions = Disabled;
    TestHttpRequestPolicy = BlockOutboundRequests;

    var
        LibraryAssert: Codeunit "Library Assert";
        Any: Codeunit Any;
        TokenRequests: Integer;
        GraphQLRequests: Integer;
        RejectFirstGraphQLRequest: Boolean;
        WasSaaS: Boolean;
        ShopQueryTok: Label '{"query":"query { shop { name } }"}', Locked = true;
        ShopResponseTok: Label '{"data":{"shop":{"name":"Test"}}}', Locked = true;
        UnauthorizedResponseTok: Label '{"errors":"[API] Invalid API key or access token (unrecognized login or wrong password)"}', Locked = true;

    [Test]
    procedure RefreshTokenRoundTrips()
    var
        StoreAuthentication: Record "Shpfy Store Authentication";
    begin
        // [SCENARIO] A refresh token stored for a store can be retrieved.
        // [GIVEN] A store with a stored refresh token.
        SetupStore(StoreAuthentication, true, DaysFromNow(1));

        // [THEN] The refresh token is present.
        LibraryAssert.IsTrue(StoreAuthentication.HasRefreshToken(), 'Refresh token should be stored.');
        LibraryAssert.IsFalse(StoreAuthentication.GetRefreshToken().IsEmpty(), 'Refresh token should not be empty.');
    end;

    [Test]
    procedure IsRefreshTokenExpiredFalseWhenNoRefreshToken()
    var
        StoreAuthentication: Record "Shpfy Store Authentication";
        AuthenticationMgt: Codeunit "Shpfy Authentication Mgt.";
    begin
        // [SCENARIO] A legacy non-expiring token (no refresh token) is never reported as expired.
        // [GIVEN] A store without a refresh token, even with a past refresh expiry.
        SetupStore(StoreAuthentication, false, DaysFromNow(-1));

        // [THEN] The refresh token is not considered expired.
        LibraryAssert.IsFalse(AuthenticationMgt.IsRefreshTokenExpired(StoreAuthentication.Store), 'A store without a refresh token must not be reported as expired.');
    end;

    [Test]
    procedure IsRefreshTokenExpiredTrueWhenExpired()
    var
        StoreAuthentication: Record "Shpfy Store Authentication";
        AuthenticationMgt: Codeunit "Shpfy Authentication Mgt.";
    begin
        // [SCENARIO] An expiring token whose refresh token lifetime has passed is reported as expired.
        // [GIVEN] A store with a refresh token and a refresh expiry in the past.
        SetupStore(StoreAuthentication, true, DaysFromNow(-1));

        // [THEN] The refresh token is considered expired.
        LibraryAssert.IsTrue(AuthenticationMgt.IsRefreshTokenExpired(StoreAuthentication.Store), 'An expired refresh token must be reported as expired.');
    end;

    [Test]
    procedure IsRefreshTokenExpiredFalseWhenValid()
    var
        StoreAuthentication: Record "Shpfy Store Authentication";
        AuthenticationMgt: Codeunit "Shpfy Authentication Mgt.";
    begin
        // [SCENARIO] An expiring token whose refresh token is still within its lifetime is not expired.
        // [GIVEN] A store with a refresh token and a refresh expiry in the future.
        SetupStore(StoreAuthentication, true, DaysFromNow(30));

        // [THEN] The refresh token is not considered expired.
        LibraryAssert.IsFalse(AuthenticationMgt.IsRefreshTokenExpired(StoreAuthentication.Store), 'A valid refresh token must not be reported as expired.');
    end;

    [Test]
    procedure IsRefreshTokenExpiredFalseWhenExpiryUnknown()
    var
        StoreAuthentication: Record "Shpfy Store Authentication";
        AuthenticationMgt: Codeunit "Shpfy Authentication Mgt.";
    begin
        // [SCENARIO] A refresh token with no recorded expiry is not reported as expired.
        // [GIVEN] A store with a refresh token but a blank refresh expiry.
        SetupStore(StoreAuthentication, true, 0DT);

        // [THEN] The refresh token is not considered expired.
        LibraryAssert.IsFalse(AuthenticationMgt.IsRefreshTokenExpired(StoreAuthentication.Store), 'A refresh token with no recorded expiry must not be reported as expired.');
    end;

    [Test]
    procedure ForceTokenRefreshRetriesWhenTokenWasReplaced()
    var
        StoreAuthentication: Record "Shpfy Store Authentication";
        AuthenticationMgt: Codeunit "Shpfy Authentication Mgt.";
        RejectedGeneration: Guid;
    begin
        // [SCENARIO] A request rejected because another company already replaced the token is retried with the new token.
        // [GIVEN] A store whose token was replaced after the rejected request was sent.
        SetupStore(StoreAuthentication, true, DaysFromNow(30));
        RejectedGeneration := CreateGuid();
        StoreAuthentication."Token Generation" := CreateGuid();
        StoreAuthentication.Modify();

        // [WHEN] The rejected token is reported.
        // [THEN] The caller may retry without a refresh; outbound requests are blocked, so a refresh would fail the test.
        LibraryAssert.IsTrue(AuthenticationMgt.ForceTokenRefresh(StoreAuthentication.Store, RejectedGeneration), 'The request must be retried with the newer token.');
        StoreAuthentication.Get(StoreAuthentication.Store);
        LibraryAssert.AreEqual(0DT, StoreAuthentication."Last Force Refresh At", 'No refresh must be attempted for a token that was already replaced.');
    end;

    [Test]
    procedure ForceTokenRefreshIsThrottledForCurrentToken()
    var
        StoreAuthentication: Record "Shpfy Store Authentication";
        AuthenticationMgt: Codeunit "Shpfy Authentication Mgt.";
    begin
        // [SCENARIO] A rejected current token still respects the shared refresh cooldown.
        // [GIVEN] A store whose current token was force-refreshed moments ago.
        SetupStore(StoreAuthentication, true, DaysFromNow(30));
        StoreAuthentication."Token Generation" := CreateGuid();
        StoreAuthentication."Last Force Refresh At" := CurrentDateTime();
        StoreAuthentication.Modify();

        // [WHEN] The current token is reported as rejected.
        // [THEN] The caller must not retry.
        LibraryAssert.IsFalse(AuthenticationMgt.ForceTokenRefresh(StoreAuthentication.Store, StoreAuthentication."Token Generation"), 'A rejected current token must respect the refresh cooldown.');
    end;

    [Test]
    [HandlerFunctions('ShopifyHttpHandler')]
    procedure UnauthorizedRequestRefreshesSharedTokenAndRetries()
    var
        Shop: Record "Shpfy Shop";
        StoreAuthentication: Record "Shpfy Store Authentication";
        CommunicationMgt: Codeunit "Shpfy Communication Mgt.";
        RejectedGeneration: Guid;
    begin
        // [SCENARIO] A request rejected with 401 refreshes the shared token once and is sent again with the new token.
        // [GIVEN] A connected shop whose current token Shopify rejects once.
        Initialize();
        CreateConnectedShop(Shop);
        StoreAuthentication.Get(Shop.GetStoreName());
        RejectedGeneration := StoreAuthentication."Token Generation";
        RejectFirstGraphQLRequest := true;
        EnableTokenRequests();

        // [WHEN] A GraphQL request is sent.
        CommunicationMgt.SetShop(Shop);
        CommunicationMgt.ExecuteGraphQL(ShopQueryTok);
        RestoreTokenRequests();

        // [THEN] The token was refreshed once and the request was retried.
        LibraryAssert.AreEqual(1, TokenRequests, 'The rejected token must be refreshed once.');
        LibraryAssert.AreEqual(2, GraphQLRequests, 'The request must be sent again after the refresh.');
        // [THEN] The shared row holds the new token.
        StoreAuthentication.Get(Shop.GetStoreName());
        LibraryAssert.AreNotEqual(RejectedGeneration, StoreAuthentication."Token Generation", 'The shared token must be replaced.');
        LibraryAssert.IsTrue(StoreAuthentication."Token Expires At" > CurrentDateTime(), 'The expiry of the new token must be stored.');
    end;

    [Test]
    [HandlerFunctions('ShopifyHttpHandler')]
    procedure DueTokenIsRefreshedOnce()
    var
        StoreAuthentication: Record "Shpfy Store Authentication";
        AuthenticationMgt: Codeunit "Shpfy Authentication Mgt.";
        OriginalGeneration: Guid;
        Store: Text;
    begin
        // [SCENARIO] A token close to expiry is refreshed once in the shared row, and later callers use the new token.
        // [GIVEN] A connected store whose shared token expires within the refresh buffer.
        Initialize();
        Store := ConnectStore();
        StoreAuthentication.Get(Store);
        StoreAuthentication."Token Expires At" := CurrentDateTime() + 60000;
        StoreAuthentication.Modify();
        OriginalGeneration := StoreAuthentication."Token Generation";
        EnableTokenRequests();

        // [WHEN] Two callers make sure the token is valid.
        AuthenticationMgt.EnsureValidAccessToken(Store);
        AuthenticationMgt.EnsureValidAccessToken(Store);
        RestoreTokenRequests();

        // [THEN] Only the first caller refreshed the shared token.
        LibraryAssert.AreEqual(1, TokenRequests, 'The second caller must use the refreshed token.');
        StoreAuthentication.Get(Store);
        LibraryAssert.AreNotEqual(OriginalGeneration, StoreAuthentication."Token Generation", 'The shared token must be replaced.');
    end;

    [Test]
    procedure UpgradeSharesTheMostRecentToken()
    var
        NewStoreAuthentication: Record "Shpfy Store Authentication";
        NewerStoreAuthentication: Record "Shpfy Store Authentication";
        OlderStoreAuthentication: Record "Shpfy Store Authentication";
        NewerRegisteredStore: Record "Shpfy Registered Store New";
        OlderRegisteredStore: Record "Shpfy Registered Store New";
        AuthenticationMgt: Codeunit "Shpfy Authentication Mgt.";
        UpgradeMgt: Codeunit "Shpfy Upgrade Mgt.";
        UpgradeTag: Codeunit "Upgrade Tag";
        UnsharedStore: Text;
    begin
        // [SCENARIO] The upgrade shares the most recently issued token, because each new token revokes the previous one.
        // [GIVEN] A store that is not shared yet.
        UnsharedStore := CreateRegisteredStore(DaysFromNow(30));
        // [GIVEN] A store whose token in this company is newer than the one already shared by another company.
        NewerRegisteredStore.Get(CreateRegisteredStore(DaysFromNow(30)));
        CreateStoreAuthentication(NewerRegisteredStore.Store, DaysFromNow(10));
        // [GIVEN] A store whose token in this company is older than the one already shared by another company.
        OlderRegisteredStore.Get(CreateRegisteredStore(DaysFromNow(30)));
        CreateStoreAuthentication(OlderRegisteredStore.Store, DaysFromNow(60));

        // [WHEN] The upgrade runs.
        RunStoreAuthenticationUpgrade();

        // [THEN] The store that was not shared gets this company's token, and the company keeps its access.
        NewStoreAuthentication.Get(UnsharedStore);
        LibraryAssert.IsTrue(NewStoreAuthentication.HasRefreshToken(), 'The refresh token must be shared.');
        LibraryAssert.IsTrue(AuthenticationMgt.AccessTokenExist(UnsharedStore), 'A company that had its own token must keep its access.');
        // [THEN] Only the newer token replaces the token shared by another company.
        NewerStoreAuthentication.Get(NewerRegisteredStore.Store);
        LibraryAssert.AreEqual(NewerRegisteredStore."Refresh Token Expires At", NewerStoreAuthentication."Refresh Token Expires At", 'The newer token must replace the shared token.');
        LibraryAssert.IsFalse(IsNullGuid(NewerStoreAuthentication."Token Generation"), 'Replacing the shared token must change its generation.');
        OlderStoreAuthentication.Get(OlderRegisteredStore.Store);
        LibraryAssert.IsTrue(OlderStoreAuthentication."Refresh Token Expires At" > OlderRegisteredStore."Refresh Token Expires At", 'The older token must not replace the shared token.');
        LibraryAssert.IsTrue(IsNullGuid(OlderStoreAuthentication."Token Generation"), 'The shared token must be kept.');
        LibraryAssert.IsTrue(UpgradeTag.HasUpgradeTag(UpgradeMgt.GetStoreAuthenticationUpgradeTag()), 'The upgrade must record its upgrade tag.');
    end;

    [Test]
    procedure RegistrationWithoutRequestAccessCannotUseSharedToken()
    var
        RegisteredStoreNew: Record "Shpfy Registered Store New";
        AuthenticationMgt: Codeunit "Shpfy Authentication Mgt.";
        TokenGeneration: Guid;
        Store: Text;
    begin
        // [SCENARIO] A registration written directly to the table does not grant access to a token shared by another company.
        // [GIVEN] A token shared by another company.
        Store := NewStore();
        CreateStoreAuthentication(Store, DaysFromNow(30));
        // [GIVEN] A registration for the store inserted in this company without requesting access.
        RegisteredStoreNew.Store := CopyStr(Store, 1, MaxStrLen(RegisteredStoreNew.Store));
        RegisteredStoreNew."Requested Scope" := AuthenticationMgt.GetScope();
        RegisteredStoreNew.Insert();

        // [WHEN] The upgrade runs.
        RunStoreAuthenticationUpgrade();

        // [THEN] The company cannot use the shared token.
        LibraryAssert.IsFalse(AuthenticationMgt.AccessTokenExist(Store), 'The company must request access before using the shared token.');
        LibraryAssert.IsTrue(AuthenticationMgt.GetAccessToken(Store, TokenGeneration).IsEmpty(), 'The shared token must not be returned.');
    end;

    local procedure Initialize()
    begin
        // Globals keep their values between the tests of this codeunit.
        TokenRequests := 0;
        GraphQLRequests := 0;
        RejectFirstGraphQLRequest := false;
    end;

    local procedure RunStoreAuthenticationUpgrade()
    var
        UpgradeMgt: Codeunit "Shpfy Upgrade Mgt.";
        UpgradeTag: Codeunit "Upgrade Tag";
        UpgradeTagLibrary: Codeunit "Upgrade Tag Library";
    begin
        if UpgradeTag.HasUpgradeTag(UpgradeMgt.GetStoreAuthenticationUpgradeTag()) then
            UpgradeTagLibrary.DeleteUpgradeTag(UpgradeMgt.GetStoreAuthenticationUpgradeTag(), CopyStr(CompanyName(), 1, 30));
        UpgradeMgt.StoreAuthenticationUpgrade();
    end;

    local procedure NewStore(): Text
    begin
        // Test data is kept between the tests of this codeunit, so every store must be unique.
        exit('shpfy' + DelChr(Format(CreateGuid()), '=', '{}-').ToLower() + '.myshopify.com');
    end;

    local procedure ConnectStore() Store: Text
    var
        InitializeTest: Codeunit "Shpfy Initialize Test";
        AccessToken: SecretText;
    begin
        Store := NewStore();
        AccessToken := Any.AlphanumericText(20);
        InitializeTest.RegisterAccessTokenForShop(Store, AccessToken);
    end;

    local procedure CreateConnectedShop(var Shop: Record "Shpfy Shop")
    begin
        Shop.Init();
        Shop.Code := CopyStr(DelChr(Format(CreateGuid()), '=', '{}-'), 1, MaxStrLen(Shop.Code));
        Shop."Shopify URL" := CopyStr('https://' + ConnectStore(), 1, MaxStrLen(Shop."Shopify URL"));
        Shop.Enabled := true;
        Shop.Insert();
    end;

    local procedure EnableTokenRequests()
    var
        AzureKeyVaultTestLibrary: Codeunit "Azure Key Vault Test Library";
        EnvironmentInfoTestLibrary: Codeunit "Environment Info Test Library";
        EnvironmentInformation: Codeunit "Environment Information";
        CommunicationMgt: Codeunit "Shpfy Communication Mgt.";
        MockAzureKeyVaultSecretProvider: DotNet MockAzureKeyVaultSecretProvider;
    begin
        // The app credentials for token requests come from Key Vault, which is only used in SaaS.
        WasSaaS := EnvironmentInformation.IsSaaS();
        MockAzureKeyVaultSecretProvider := MockAzureKeyVaultSecretProvider.MockAzureKeyVaultSecretProvider();
        MockAzureKeyVaultSecretProvider.AddSecretMapping('ShopifyApiKey', Any.AlphanumericText(32));
        MockAzureKeyVaultSecretProvider.AddSecretMapping('ShopifyApiSecret', Any.AlphanumericText(32));
        MockAzureKeyVaultSecretProvider.AddSecretMapping('ShopifyApiVersionExpiryDate', '{"' + CommunicationMgt.GetApiVersion() + '": "' + Format(CalcDate('<+1Y>', Today()), 0, 9) + '"}');
        AzureKeyVaultTestLibrary.SetAzureKeyVaultSecretProvider(MockAzureKeyVaultSecretProvider);
        EnvironmentInfoTestLibrary.SetTestabilitySoftwareAsAService(true);
    end;

    local procedure RestoreTokenRequests()
    var
        AzureKeyVaultTestLibrary: Codeunit "Azure Key Vault Test Library";
        EnvironmentInfoTestLibrary: Codeunit "Environment Info Test Library";
    begin
        AzureKeyVaultTestLibrary.ClearSecrets();
        EnvironmentInfoTestLibrary.SetTestabilitySoftwareAsAService(WasSaaS);
    end;

    [HttpClientHandler]
    internal procedure ShopifyHttpHandler(Request: TestHttpRequestMessage; var Response: TestHttpResponseMessage): Boolean
    var
        AuthenticationMgt: Codeunit "Shpfy Authentication Mgt.";
        Body: JsonObject;
    begin
        if Request.Path.EndsWith('/admin/oauth/access_token') then begin
            TokenRequests += 1;
            Body.Add('access_token', Any.AlphanumericText(20));
            Body.Add('refresh_token', Any.AlphanumericText(20));
            Body.Add('scope', AuthenticationMgt.GetScope());
            Body.Add('expires_in', 3600);
            Body.Add('refresh_token_expires_in', 7776000);
            Response.HttpStatusCode := 200;
            Response.Content.WriteFrom(Format(Body));
            exit(false);
        end;
        if Request.Path.EndsWith('/graphql.json') then begin
            GraphQLRequests += 1;
            if RejectFirstGraphQLRequest and (GraphQLRequests = 1) then begin
                Response.HttpStatusCode := 401;
                Response.Content.WriteFrom(UnauthorizedResponseTok);
            end else begin
                Response.HttpStatusCode := 200;
                Response.Content.WriteFrom(ShopResponseTok);
            end;
            exit(false);
        end;
        exit(true);
    end;

    local procedure SetupStore(var StoreAuthentication: Record "Shpfy Store Authentication"; SetRefresh: Boolean; RefreshExpiresAt: DateTime)
    var
        RefreshToken: SecretText;
    begin
        StoreAuthentication.Init();
        StoreAuthentication.Store := CopyStr(NewStore(), 1, MaxStrLen(StoreAuthentication.Store));
        StoreAuthentication."Refresh Token Expires At" := RefreshExpiresAt;
        StoreAuthentication.Insert();
        if SetRefresh then begin
            RefreshToken := Any.AlphanumericText(20);
            StoreAuthentication.SetRefreshToken(RefreshToken);
        end;
    end;

    local procedure CreateRegisteredStore(RefreshExpiresAt: DateTime): Text
    var
        RegisteredStoreNew: Record "Shpfy Registered Store New";
        AuthenticationMgt: Codeunit "Shpfy Authentication Mgt.";
        AccessToken: SecretText;
        RefreshToken: SecretText;
    begin
        RegisteredStoreNew.Store := CopyStr(NewStore(), 1, MaxStrLen(RegisteredStoreNew.Store));
        RegisteredStoreNew."Requested Scope" := AuthenticationMgt.GetScope();
        RegisteredStoreNew."Refresh Token Expires At" := RefreshExpiresAt;
        RegisteredStoreNew.Insert();
        AccessToken := Any.AlphanumericText(20);
        RegisteredStoreNew.SetAccessToken(AccessToken);
        RefreshToken := Any.AlphanumericText(20);
        RegisteredStoreNew.SetRefreshToken(RefreshToken);
        exit(RegisteredStoreNew.Store);
    end;

    local procedure CreateStoreAuthentication(Store: Text; RefreshExpiresAt: DateTime)
    var
        StoreAuthentication: Record "Shpfy Store Authentication";
        AccessToken: SecretText;
    begin
        StoreAuthentication.Store := CopyStr(Store, 1, MaxStrLen(StoreAuthentication.Store));
        StoreAuthentication."Refresh Token Expires At" := RefreshExpiresAt;
        StoreAuthentication.Insert();
        AccessToken := Any.AlphanumericText(20);
        StoreAuthentication.SetAccessToken(AccessToken);
    end;

    local procedure DaysFromNow(Days: Integer): DateTime
    var
        Milliseconds: BigInteger;
        Offset: Duration;
    begin
        Milliseconds := Days;
        Milliseconds := Milliseconds * 24 * 60 * 60 * 1000;
        Offset := Milliseconds;
        exit(CurrentDateTime() + Offset);
    end;
}
