// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Integration.Shopify;

using System.Apps;
using System.Azure.KeyVault;
using System.Environment;
using System.Security.Authentication;
using System.Utilities;

/// <summary>
/// Codeunit Shpfy Authentication Mgt. (ID 30199).
/// </summary>
codeunit 30199 "Shpfy Authentication Mgt."
{
    Access = Internal;
    Permissions = tabledata "Shpfy Store Authentication" = rim;

    var
        // https://shopify.dev/api/usage/access-scopes
        ScopeTxt: Label 'write_orders,read_all_orders,write_assigned_fulfillment_orders,read_checkouts,write_customers,read_discounts,write_files,write_merchant_managed_fulfillment_orders,write_fulfillments,write_inventory,read_locations,write_products,write_shipping,read_shopify_payments_disputes,read_shopify_payments_payouts,write_returns,write_translations,write_third_party_fulfillment_orders,write_order_edits,write_publications,write_payment_terms,write_draft_orders,read_locales,read_shopify_payments_accounts,read_users,read_markets', Locked = true;
        ShopifyAPIKeyAKVSecretNameLbl: Label 'ShopifyApiKey', Locked = true;
        ShopifyAPISecretAKVSecretNameLbl: Label 'ShopifyApiSecret', Locked = true;
        MissingAPIKeyTelemetryTxt: Label 'The api key has not been initialized.', Locked = true;
        MissingAPISecretTelemetryTxt: Label 'The api secret has not been initialized.', Locked = true;
        CategoryTok: Label 'Shopify Integration', Locked = true;
        NoCallbackErr: Label 'No callback was received from Shopify. Make sure that you haven''t closed the page that says "Waiting for a response - do not close this page", and then try again.';
        HttpRequestBlockedErr: Label 'Shopify connector is not allowed to make HTTP requests when running in a non-production environment.';
        EnableHttpRequestActionLbl: Label 'Allow HTTP requests';
        InvalidShopUrlErr: Label 'The URL must refer to the internal shop location at myshopify.com. It must not be the public URL that customers use, such as myshop.com.';
        NotSupportedOnPremErr: Label 'Shopify connector is only supported in SaaS environments.';
        RefreshTokenExpiredErr: Label 'The Shopify access token for store "%1" has expired and could not be refreshed automatically. Open the Shopify Shop card and reconnect the store to continue.', Comment = '%1 = Store';
        TokenRefreshTransientErr: Label 'The Shopify access token for store "%1" could not be refreshed because of a temporary problem contacting Shopify. Please try again later.', Comment = '%1 = Store';
        ReconnectActionLbl: Label 'Reconnect';
        StoreDimensionTok: Label 'Store', Locked = true;
        TokenExchangeGrantTypeTok: Label 'urn:ietf:params:oauth:grant-type:token-exchange', Locked = true;
        RefreshTokenGrantTypeTok: Label 'refresh_token', Locked = true;
        OfflineAccessTokenTypeTok: Label 'urn:shopify:params:oauth:token-type:offline-access-token', Locked = true;
        TokenMigratedTxt: Label 'Migrated Shopify store to an expiring offline access token.', Locked = true;
        TokenMigrationFailedTxt: Label 'Failed to migrate Shopify store to an expiring offline access token. The existing token is kept.', Locked = true;
        TokenRefreshedTxt: Label 'Refreshed the Shopify expiring offline access token.', Locked = true;
        TokenRefreshTransientTxt: Label 'A transient error occurred while refreshing the Shopify access token. The existing token is still valid and will be retried later.', Locked = true;
        TokenRefreshExpiredTxt: Label 'The Shopify refresh token has expired. The store must be reconnected.', Locked = true;
        TokenAlreadyReplacedTxt: Label 'A rejected Shopify access token was already replaced by another session or company. The request is retried with the new token.', Locked = true;
        SharedTokenReplacedTxt: Label 'Request Access replaced the Shopify access token shared by the companies connected to the store.', Locked = true;
        AccessNotRequestedTxt: Label 'The Shopify store has a shared access token, but this company has not requested access to it.', Locked = true;
        ReconnectRequiredTitleLbl: Label 'Shopify reconnection required';
        ReconnectDetailedLbl: Label 'The stored access token could not be refreshed automatically. This usually means the 90-day refresh window lapsed or access was revoked in Shopify. Choose Reconnect to sign in to Shopify again and restore synchronization.';
        TokenExchangeFailedErr: Label 'Could not obtain an access token from Shopify for store "%1". Please try connecting the store again.', Comment = '%1 = Store';
        AccessRequestedKeyTok: Label 'AccessRequested(%1)', Comment = '%1 = Store', Locked = true;

    [NonDebuggable]
    local procedure GetClientId(): Text
    var
        AzureKeyVault: Codeunit "Azure Key Vault";
        EnvironmentInformation: Codeunit "Environment Information";
        ClientId: Text;
    begin
        if not EnvironmentInformation.IsSaaS() then
            Error(NotSupportedOnPremErr);

        if not AzureKeyVault.GetAzureKeyVaultSecret(ShopifyAPIKeyAKVSecretNameLbl, ClientId) then
            Session.LogMessage('0000HCA', MissingAPIKeyTelemetryTxt, Verbosity::Error, DataClassification::SystemMetadata, TelemetryScope::ExtensionPublisher, 'Category', CategoryTok)
        else
            exit(ClientId);
    end;

    [NonDebuggable]
    local procedure GetClientSecret(): SecretText
    var
        AzureKeyVault: Codeunit "Azure Key Vault";
        EnvironmentInformation: Codeunit "Environment Information";
        ClientSecret: SecretText;
    begin
        if not EnvironmentInformation.IsSaaS() then
            Error(NotSupportedOnPremErr);

        if not AzureKeyVault.GetAzureKeyVaultSecret(ShopifyAPISecretAKVSecretNameLbl, ClientSecret) then
            Session.LogMessage('0000HCB', MissingAPISecretTelemetryTxt, Verbosity::Error, DataClassification::SystemMetadata, TelemetryScope::ExtensionPublisher, 'Category', CategoryTok)
        else
            exit(ClientSecret);
    end;

    [NonDebuggable]
    internal procedure InstallShopifyApp(InstallToStore: Text; var Shop: Record "Shpfy Shop")
    var
        OAuth2: Codeunit "OAuth2";
        ShopifyAuthentication: Page "Shpfy Authentication";
        State: Integer;
        GrandOptionsTxt: Label 'value', Locked = true;
        FullUrl: Text;
        Url: Text;
        RedirectUrl: Text;
        Store: Text;
        AuthorizationCode: SecretText;
        InstallURLTxt: Label 'https://%1/admin/oauth/authorize?scope=%2&redirect_uri=%3&state=%4&grant_options[]=%5', Comment = '%1 = Store, %2 = Scope, %3 = RedirectUrl, %4 = State, %5 = GrantOptions', Locked = true;
        InstallURLWithClientIdParamTok: Label '%1&client_id=%2', Comment = '%1 = InstallURLTxt, %2 = ClientId', Locked = true;
        NotMatchingStateErr: Label 'The state parameter value does not match.';
        StoreMismatchLbl: Label 'The store URL returned from Shopify differs from the URL you entered. You can find your store''s internal URL in Shopify Admin under Domains settings. Do you want to update the store URL to match?';
    begin
        if not IsValidHostName(InstallToStore) then
            Error(InvalidShopUrlErr);

        OAuth2.GetDefaultRedirectURL(RedirectUrl);
        State := Random(999);
        Url := StrSubstNo(InstallURLTxt, InstallToStore, GetScope(), RedirectUrl, State, GrandOptionsTxt);
        FullUrl := StrSubstNo(InstallURLWithClientIdParamTok, Url, GetClientId());
        ShopifyAuthentication.SetOAuth2Properties(FullUrl);
        Commit();
        ShopifyAuthentication.RunModal();
        Store := ShopifyAuthentication.Store();
        if not IsValidHostName(Store) then
            Error(InvalidShopUrlErr);

        if Store <> InstallToStore then
            if Confirm(StoreMismatchLbl) then
                Shop.SetStoreName(Store)
            else
                Error('');

        AuthorizationCode := ShopifyAuthentication.GetAuthorizationCode();
        if AuthorizationCode.IsEmpty() then
            if ShopifyAuthentication.GetAuthError() <> '' then
                Error(ShopifyAuthentication.GetAuthError())
            else
                Error(NoCallbackErr);
        if State <> ShopifyAuthentication.State() then
            Error(NotMatchingStateErr);
        GetToken(Store, AuthorizationCode);
    end;

    [NonDebuggable]
    local procedure GetToken(Store: Text; AuthorizationCode: SecretText)
    var
        StoreAuthentication: Record "Shpfy Store Authentication";
        RequestBody: JsonObject;
        Credentials: Dictionary of [Text, SecretText];
        ResponseBody: Text;
        StatusCode: Integer;
    begin
        RequestBody.Add('client_id', GetClientId());
        RequestBody.Add('client_secret', '');
        RequestBody.Add('code', '');
        RequestBody.Add('expiring', 1);
        Credentials.Add('$.client_secret', GetClientSecret());
        Credentials.Add('$.code', AuthorizationCode);

        // Lock before the exchange: the new token revokes the old one, so another company must not refresh meanwhile.
        LockStoreAuthentication(Store.ToLower(), StoreAuthentication);
        StatusCode := ExecuteTokenRequest(Store, RequestBody, Credentials, ResponseBody);
        if not IsSuccessStatusCode(StatusCode) then
            Error(TokenExchangeFailedErr, Store);
        if not ResponseHasAccessToken(ResponseBody) then
            Error(TokenExchangeFailedErr, Store);

        SaveInstalledToken(Store, StoreAuthentication, ResponseBody);
        // Shopify already revoked the previous token, so a later error must not roll back the new one.
        Commit();
    end;

    [NonDebuggable]
    local procedure ExecuteTokenRequest(Store: Text; RequestBody: JsonObject; Credentials: Dictionary of [Text, SecretText]; var ResponseBody: Text): Integer
    var
        SecretBody: SecretText;
        Url: Text;
        HttpClient: HttpClient;
        RequestHeaders: HttpHeaders;
        RequestHttpContent: HttpContent;
        HttpResponseMessage: HttpResponseMessage;
        AccessTokenURLTxt: Label 'https://%1/admin/oauth/access_token', Comment = '%1 = Store', Locked = true;
        HttpRequestBlockedErrorInfo: ErrorInfo;
    begin
        if not IsValidHostName(Store) then
            Error(InvalidShopUrlErr);

        RequestBody.WriteWithSecretsTo(Credentials, SecretBody);

        Url := StrSubstNo(AccessTokenURLTxt, Store);

        RequestHttpContent.WriteFrom(SecretBody);
        RequestHttpContent.GetHeaders(RequestHeaders);
        RequestHeaders.Clear();
        RequestHeaders.Add('Content-Type', 'application/json');

        if not HttpClient.Post(Url, RequestHttpContent, HttpResponseMessage) then
            if HttpResponseMessage.IsBlockedByEnvironment() then begin
                HttpRequestBlockedErrorInfo.DataClassification := HttpRequestBlockedErrorInfo.DataClassification::SystemMetadata;
                HttpRequestBlockedErrorInfo.ErrorType := HttpRequestBlockedErrorInfo.ErrorType::Client;
                HttpRequestBlockedErrorInfo.Verbosity := HttpRequestBlockedErrorInfo.Verbosity::Error;
                HttpRequestBlockedErrorInfo.Message := HttpRequestBlockedErr;
                HttpRequestBlockedErrorInfo.AddAction(EnableHttpRequestActionLbl, Codeunit::"Shpfy Authentication Mgt.", 'EnableHttpRequestForShopifyConnector');
                Error(HttpRequestBlockedErrorInfo);
            end else
                exit(0);

        Clear(ResponseBody);
        HttpResponseMessage.Content().ReadAs(ResponseBody);
        exit(HttpResponseMessage.HttpStatusCode());
    end;

    [NonDebuggable]
    local procedure SaveInstalledToken(Store: Text; var StoreAuthentication: Record "Shpfy Store Authentication"; ResponseBody: Text)
    var
        RegisteredStoreNew: Record "Shpfy Registered Store New";
    begin
        Store := Store.ToLower();
        if not StoreAuthentication.GetAccessToken().IsEmpty() then
            Session.LogMessage('0000X6X', SharedTokenReplacedTxt, Verbosity::Normal, DataClassification::SystemMetadata, TelemetryScope::ExtensionPublisher, 'Category', CategoryTok, 'CompanyHadAccess', Format(IsAccessRequested(Store), 0, 9));
        SaveTokenResponse(StoreAuthentication, ResponseBody);
        SetAccessRequested(Store);
        if not RegisteredStoreNew.Get(Store) then begin
            RegisteredStoreNew.Init();
            RegisteredStoreNew.Store := CopyStr(Store, 1, MaxStrLen(RegisteredStoreNew.Store));
            RegisteredStoreNew.Insert();
        end;
        RegisteredStoreNew."Requested Scope" := GetScope();
        RegisteredStoreNew."Actual Scope" := StoreAuthentication."Actual Scope";
        RegisteredStoreNew.Modify();
    end;

    local procedure LockStoreAuthentication(Store: Text; var StoreAuthentication: Record "Shpfy Store Authentication")
    begin
        StoreAuthentication.LockTable();
        if StoreAuthentication.Get(Store) then
            exit;
        StoreAuthentication.Init();
        StoreAuthentication.Store := CopyStr(Store, 1, MaxStrLen(StoreAuthentication.Store));
        StoreAuthentication.Insert();
    end;

    [NonDebuggable]
    local procedure SaveTokenResponse(var StoreAuthentication: Record "Shpfy Store Authentication"; ResponseBody: Text)
    var
        JObject: JsonObject;
        JToken: JsonToken;
        JValue: JsonValue;
        AccessToken: SecretText;
        RefreshToken: SecretText;
        AccessTokenText: Text;
        RefreshTokenText: Text;
        ActualScope: Text;
        ExpiresInSeconds: BigInteger;
        RefreshExpiresInSeconds: BigInteger;
    begin
        if not JObject.ReadFrom(ResponseBody) then
            exit;

        if JObject.Get('access_token', JToken) and JToken.IsValue then begin
            JValue := JToken.AsValue();
            if not (JValue.IsNull or JValue.IsUndefined) then
                AccessTokenText := JValue.AsText();
        end;
        if AccessTokenText = '' then
            exit;
        AccessToken := AccessTokenText;

        if JObject.Get('scope', JToken) and JToken.IsValue then begin
            JValue := JToken.AsValue();
            if not (JValue.IsNull or JValue.IsUndefined) then
                ActualScope := JValue.AsText();
        end;
        if ActualScope <> '' then
            StoreAuthentication."Actual Scope" := CopyStr(ActualScope, 1, MaxStrLen(StoreAuthentication."Actual Scope"));

        if JObject.Get('expires_in', JToken) and JToken.IsValue then begin
            JValue := JToken.AsValue();
            if not (JValue.IsNull or JValue.IsUndefined) then
                ExpiresInSeconds := JValue.AsBigInteger();
        end;
        if ExpiresInSeconds > 0 then
            StoreAuthentication."Token Expires At" := AddSeconds(CurrentDateTime(), ExpiresInSeconds)
        else
            StoreAuthentication."Token Expires At" := 0DT;

        if JObject.Get('refresh_token_expires_in', JToken) and JToken.IsValue then begin
            JValue := JToken.AsValue();
            if not (JValue.IsNull or JValue.IsUndefined) then
                RefreshExpiresInSeconds := JValue.AsBigInteger();
        end;
        if RefreshExpiresInSeconds > 0 then
            StoreAuthentication."Refresh Token Expires At" := AddSeconds(CurrentDateTime(), RefreshExpiresInSeconds)
        else
            StoreAuthentication."Refresh Token Expires At" := 0DT;

        StoreAuthentication."Token Generation" := CreateGuid();
        StoreAuthentication.Modify();

        StoreAuthentication.SetAccessToken(AccessToken);

        if JObject.Get('refresh_token', JToken) and JToken.IsValue then begin
            JValue := JToken.AsValue();
            if not (JValue.IsNull or JValue.IsUndefined) then
                RefreshTokenText := JValue.AsText();
        end;
        if RefreshTokenText <> '' then begin
            RefreshToken := RefreshTokenText;
            StoreAuthentication.SetRefreshToken(RefreshToken);
        end;
    end;

    /// <summary>
    /// Ensures the store has a valid, non-expired offline access token before use: legacy
    /// non-expiring tokens are migrated on first use, expiring tokens refreshed near expiry.
    /// Uses double-checked locking; the row lock is held across the token request so concurrent
    /// sessions cannot retire each other's refresh token. The row is shared by all companies,
    /// so the lock also serializes refreshes across companies connected to the same store.
    /// </summary>
    /// <param name="Store">The store URL.</param>
    internal procedure EnsureValidAccessToken(Store: Text)
    var
        StoreAuthentication: Record "Shpfy Store Authentication";
    begin
        Store := Store.ToLower();
        if not IsAccessRequested(Store) then
            exit;
        if not StoreAuthentication.Get(Store) then
            exit;

        if StoreAuthentication.HasRefreshToken() then begin
            if not TokenNeedsRefresh(StoreAuthentication) then
                exit;
        end else
            if not ShouldAttemptMigration(StoreAuthentication) then
                exit;

        StoreAuthentication.LockTable();
        if not StoreAuthentication.Get(Store) then
            exit;

        if StoreAuthentication.HasRefreshToken() then begin
            if TokenNeedsRefresh(StoreAuthentication) then
                RefreshAccessToken(Store, StoreAuthentication, 1);
        end else
            TryMigrate(Store, StoreAuthentication);

        Commit();
    end;

    /// <summary>
    /// Forces a token refresh (or migration) on an unexpected 401, throttled to at most once per
    /// minute per store. Returns true if the caller may retry: either a refresh was attempted, or the
    /// rejected token was already replaced by another session or company. Returns false if throttled.
    /// </summary>
    /// <param name="Store">The store URL.</param>
    /// <param name="RejectedGeneration">The token generation that Shopify rejected.</param>
    internal procedure ForceTokenRefresh(Store: Text; RejectedGeneration: Guid): Boolean
    var
        StoreAuthentication: Record "Shpfy Store Authentication";
    begin
        Store := Store.ToLower();
        if not StoreAuthentication.Get(Store) then
            exit(false);

        if StoreAuthentication."Token Generation" <> RejectedGeneration then begin
            LogTokenAlreadyReplaced();
            exit(true);
        end;
        if not ShouldForceRefresh(StoreAuthentication) then
            exit(false);

        StoreAuthentication.LockTable();
        if not StoreAuthentication.Get(Store) then
            exit(false);
        if StoreAuthentication."Token Generation" <> RejectedGeneration then begin
            LogTokenAlreadyReplaced();
            exit(true);
        end;
        if not ShouldForceRefresh(StoreAuthentication) then
            exit(false);

        StoreAuthentication."Last Force Refresh At" := CurrentDateTime();
        StoreAuthentication.Modify();
        // Persist the cooldown before the refresh so a terminal-failure rollback can't discard it.
        Commit();

        // The commit released the lock, so another session or company may have replaced the token meanwhile.
        StoreAuthentication.LockTable();
        if not StoreAuthentication.Get(Store) then
            exit(false);
        if StoreAuthentication."Token Generation" <> RejectedGeneration then begin
            Commit();
            LogTokenAlreadyReplaced();
            exit(true);
        end;
        if StoreAuthentication.HasRefreshToken() then
            RefreshAccessToken(Store, StoreAuthentication, 3)
        else
            TryMigrate(Store, StoreAuthentication);

        Commit();
        exit(true);
    end;

    local procedure LogTokenAlreadyReplaced()
    begin
        Session.LogMessage('0000X6Y', TokenAlreadyReplacedTxt, Verbosity::Normal, DataClassification::SystemMetadata, TelemetryScope::ExtensionPublisher, 'Category', CategoryTok);
    end;

    local procedure ShouldForceRefresh(StoreAuthentication: Record "Shpfy Store Authentication"): Boolean
    begin
        if StoreAuthentication."Last Force Refresh At" = 0DT then
            exit(true);
        exit(CurrentDateTime() - StoreAuthentication."Last Force Refresh At" >= GetForceRefreshCooldown());
    end;

    local procedure GetForceRefreshCooldown(): Duration
    begin
        exit(60 * 1000); // Force a reactive refresh for a store at most once per minute.
    end;

    local procedure TryMigrate(Store: Text; var StoreAuthentication: Record "Shpfy Store Authentication")
    begin
        // Throttle migration attempts: a legacy store has no refresh token, so without this guard
        // every API call in a sync loop would re-attempt a failing migration (lock + HTTP + commit).
        if not ShouldAttemptMigration(StoreAuthentication) then
            exit;
        StoreAuthentication."Last Migration Attempt" := CurrentDateTime();
        StoreAuthentication.Modify();
        if not StoreAuthentication.GetAccessToken().IsEmpty() then
            MigrateToExpiringToken(Store, StoreAuthentication);
    end;

    local procedure ShouldAttemptMigration(StoreAuthentication: Record "Shpfy Store Authentication"): Boolean
    begin
        if StoreAuthentication."Last Migration Attempt" = 0DT then
            exit(true);
        exit(CurrentDateTime() - StoreAuthentication."Last Migration Attempt" >= GetMigrationCooldown());
    end;

    local procedure GetMigrationCooldown(): Duration
    begin
        exit(60 * 60 * 1000); // Retry a failed migration at most once per hour.
    end;

    [NonDebuggable]
    local procedure MigrateToExpiringToken(Store: Text; var StoreAuthentication: Record "Shpfy Store Authentication")
    var
        RequestBody: JsonObject;
        Credentials: Dictionary of [Text, SecretText];
        ResponseBody: Text;
        StatusCode: Integer;
    begin
        RequestBody.Add('client_id', GetClientId());
        RequestBody.Add('client_secret', '');
        RequestBody.Add('grant_type', TokenExchangeGrantTypeTok);
        RequestBody.Add('subject_token', '');
        RequestBody.Add('subject_token_type', OfflineAccessTokenTypeTok);
        RequestBody.Add('requested_token_type', OfflineAccessTokenTypeTok);
        RequestBody.Add('expiring', 1);
        Credentials.Add('$.client_secret', GetClientSecret());
        Credentials.Add('$.subject_token', StoreAuthentication.GetAccessToken());

        StatusCode := ExecuteTokenRequest(Store, RequestBody, Credentials, ResponseBody);

        // Migration is best-effort: the non-expiring token still works until January 1, 2027,
        // so a transient failure must not break the connector. On success the old token is revoked.
        if IsSuccessStatusCode(StatusCode) and ResponseHasAccessToken(ResponseBody) then begin
            SaveTokenResponse(StoreAuthentication, ResponseBody);
            Session.LogMessage('0000UIW', TokenMigratedTxt, Verbosity::Normal, DataClassification::SystemMetadata, TelemetryScope::ExtensionPublisher, 'Category', CategoryTok);
        end else
            Session.LogMessage('0000UIX', TokenMigrationFailedTxt, Verbosity::Warning, DataClassification::SystemMetadata, TelemetryScope::ExtensionPublisher, 'Category', CategoryTok);
    end;

    [NonDebuggable]
    local procedure RefreshAccessToken(Store: Text; var StoreAuthentication: Record "Shpfy Store Authentication"; MaxAttempts: Integer)
    var
        RequestBody: JsonObject;
        Credentials: Dictionary of [Text, SecretText];
        ResponseBody: Text;
        StatusCode: Integer;
        Attempt: Integer;
    begin
        if RefreshTokenExpired(StoreAuthentication) then begin
            Session.LogMessage('0000UIY', TokenRefreshExpiredTxt, Verbosity::Warning, DataClassification::SystemMetadata, TelemetryScope::ExtensionPublisher, 'Category', CategoryTok);
            Error(CreateReconnectErrorInfo(Store));
        end;

        for Attempt := 1 to MaxAttempts do begin
            Clear(RequestBody);
            Clear(Credentials);
            RequestBody.Add('client_id', GetClientId());
            RequestBody.Add('client_secret', '');
            RequestBody.Add('grant_type', RefreshTokenGrantTypeTok);
            RequestBody.Add('refresh_token', '');
            Credentials.Add('$.client_secret', GetClientSecret());
            // Retry reuses the SAME refresh token: Shopify returns the same response for up to 1 hour.
            Credentials.Add('$.refresh_token', StoreAuthentication.GetRefreshToken());

            StatusCode := ExecuteTokenRequest(Store, RequestBody, Credentials, ResponseBody);

            if IsSuccessStatusCode(StatusCode) and ResponseHasAccessToken(ResponseBody) then begin
                SaveTokenResponse(StoreAuthentication, ResponseBody);
                Session.LogMessage('0000UIZ', TokenRefreshedTxt, Verbosity::Normal, DataClassification::SystemMetadata, TelemetryScope::ExtensionPublisher, 'Category', CategoryTok);
                exit;
            end;

            // A 401 with an inactive refresh token is terminal: the merchant must reconnect.
            if StatusCode = 401 then begin
                Session.LogMessage('0000UJ0', TokenRefreshExpiredTxt, Verbosity::Warning, DataClassification::SystemMetadata, TelemetryScope::ExtensionPublisher, 'Category', CategoryTok);
                Error(CreateReconnectErrorInfo(Store));
            end;

            if Attempt < MaxAttempts then
                Sleep(1000 * Attempt);
        end;

        // Transient failures only (refresh token still valid, no 401): temporary Shopify/network
        // problem, not a reconnect. Error only if the current token is already expired.
        if TokenExpired(StoreAuthentication) then
            Error(TokenRefreshTransientErr, Store);
        Session.LogMessage('0000UJ1', TokenRefreshTransientTxt, Verbosity::Warning, DataClassification::SystemMetadata, TelemetryScope::ExtensionPublisher, 'Category', CategoryTok);
    end;

    local procedure TokenNeedsRefresh(StoreAuthentication: Record "Shpfy Store Authentication"): Boolean
    begin
        // A non-expiring token (no expiry recorded) never needs refreshing.
        if StoreAuthentication."Token Expires At" = 0DT then
            exit(false);
        exit(CurrentDateTime() + GetRefreshBufferMs() >= StoreAuthentication."Token Expires At");
    end;

    local procedure TokenExpired(StoreAuthentication: Record "Shpfy Store Authentication"): Boolean
    begin
        exit((StoreAuthentication."Token Expires At" <> 0DT) and (CurrentDateTime() >= StoreAuthentication."Token Expires At"));
    end;

    local procedure RefreshTokenExpired(StoreAuthentication: Record "Shpfy Store Authentication"): Boolean
    begin
        exit((StoreAuthentication."Refresh Token Expires At" <> 0DT) and (CurrentDateTime() >= StoreAuthentication."Refresh Token Expires At"));
    end;

    local procedure GetRefreshBufferMs(): Duration
    begin
        exit(5 * 60 * 1000); // Refresh 5 minutes before the access token expires.
    end;

    local procedure AddSeconds(StartDateTime: DateTime; Seconds: BigInteger): DateTime
    var
        Lifetime: Duration;
    begin
        Lifetime := Seconds * 1000;
        exit(StartDateTime + Lifetime);
    end;

    local procedure IsSuccessStatusCode(StatusCode: Integer): Boolean
    begin
        exit((StatusCode >= 200) and (StatusCode < 300));
    end;

    [NonDebuggable]
    local procedure ResponseHasAccessToken(ResponseBody: Text): Boolean
    var
        JObject: JsonObject;
        JToken: JsonToken;
        JValue: JsonValue;
    begin
        if not JObject.ReadFrom(ResponseBody) then
            exit(false);
        if not JObject.Get('access_token', JToken) or not JToken.IsValue then
            exit(false);
        JValue := JToken.AsValue();
        if JValue.IsNull or JValue.IsUndefined then
            exit(false);
        exit(JValue.AsText() <> '');
    end;

    [NonDebuggable]
    internal procedure AccessTokenExist(Store: Text): Boolean
    var
        RegisteredStoreNew: Record "Shpfy Registered Store New";
        StoreAuthentication: Record "Shpfy Store Authentication";
    begin
        if not IsAccessRequested(Store) then
            exit(false);
        if RegisteredStoreNew.Get(Store) then
            if RegisteredStoreNew."Requested Scope" = GetScope() then
                if StoreAuthentication.Get(Store) then
                    exit(not StoreAuthentication.GetAccessToken().IsEmpty());
    end;

    /// <summary>
    /// Returns the access token shared by all companies connected to the store, and its generation.
    /// Returns an empty token if the current company has not requested access to the store.
    /// </summary>
    /// <param name="Store">The store URL.</param>
    /// <param name="TokenGeneration">Identifies the returned token; pass it to ForceTokenRefresh if Shopify rejects it.</param>
    [NonDebuggable]
    internal procedure GetAccessToken(Store: Text; var TokenGeneration: Guid) AccessToken: SecretText
    var
        StoreAuthentication: Record "Shpfy Store Authentication";
    begin
        if not IsAccessRequested(Store) then begin
            if StoreAuthentication.Get(Store.ToLower()) then
                if not StoreAuthentication.GetAccessToken().IsEmpty() then
                    Session.LogMessage('0000X6Z', AccessNotRequestedTxt, Verbosity::Warning, DataClassification::SystemMetadata, TelemetryScope::ExtensionPublisher, 'Category', CategoryTok);
            exit;
        end;
        if not StoreAuthentication.Get(Store.ToLower()) then
            exit;
        TokenGeneration := StoreAuthentication."Token Generation";
        AccessToken := StoreAuthentication.GetAccessToken();
    end;

    /// <summary>
    /// Marks that the current company requested access through Shopify and may use the shared token.
    /// Kept in app-private company storage, so writing to the registration tables cannot fake it.
    /// </summary>
    /// <param name="Store">The store URL.</param>
    internal procedure SetAccessRequested(Store: Text)
    begin
        IsolatedStorage.Set(StrSubstNo(AccessRequestedKeyTok, Store.ToLower()), Store.ToLower(), DataScope::Company);
    end;

    local procedure IsAccessRequested(Store: Text): Boolean
    begin
        exit(IsolatedStorage.Contains(StrSubstNo(AccessRequestedKeyTok, Store.ToLower()), DataScope::Company));
    end;

    /// <summary>
    /// Returns whether the store uses an expiring offline token whose refresh token has expired,
    /// meaning the merchant must reconnect the store before the connector can be used again.
    /// </summary>
    /// <param name="Store">The store URL.</param>
    internal procedure IsRefreshTokenExpired(Store: Text): Boolean
    var
        StoreAuthentication: Record "Shpfy Store Authentication";
    begin
        Store := Store.ToLower();
        if not StoreAuthentication.Get(Store) then
            exit(false);
        if not StoreAuthentication.HasRefreshToken() then
            exit(false);
        exit(RefreshTokenExpired(StoreAuthentication));
    end;

    internal procedure ReconnectFromNotification(ReconnectNotification: Notification)
    var
        Shop: Record "Shpfy Shop";
        ShopCode: Code[20];
    begin
        if Evaluate(ShopCode, ReconnectNotification.GetData('ShopCode')) then
            if Shop.Get(ShopCode) then begin
                Shop.RequestAccessToken();
                Shop.GetShopSettings();
                Shop.Modify();
            end;
    end;

    local procedure CreateReconnectErrorInfo(Store: Text) ReconnectError: ErrorInfo
    begin
        ReconnectError.DataClassification := ReconnectError.DataClassification::CustomerContent;
        ReconnectError.ErrorType := ReconnectError.ErrorType::Client;
        ReconnectError.Verbosity := ReconnectError.Verbosity::Error;
        ReconnectError.Title := ReconnectRequiredTitleLbl;
        ReconnectError.Message := StrSubstNo(RefreshTokenExpiredErr, Store);
        ReconnectError.DetailedMessage := ReconnectDetailedLbl;
        ReconnectError.CustomDimensions.Add(StoreDimensionTok, Store);
        ReconnectError.AddAction(ReconnectActionLbl, Codeunit::"Shpfy Authentication Mgt.", 'ReconnectFromError');
    end;

    internal procedure ReconnectFromError(ErrorInfo: ErrorInfo)
    var
        Shop: Record "Shpfy Shop";
        Store: Text;
    begin
        if not ErrorInfo.CustomDimensions.ContainsKey(StoreDimensionTok) then
            exit;
        Store := ErrorInfo.CustomDimensions.Get(StoreDimensionTok).ToLower();
        Shop.SetRange(Enabled, true);
        if Shop.FindSet() then
            repeat
                if Shop.GetStoreName() = Store then begin
                    Shop.RequestAccessToken();
                    Shop.GetShopSettings();
                    Shop.Modify();
                    exit;
                end;
            until Shop.Next() = 0;
    end;

    internal procedure AssertValidShopUrl(ShopUrl: Text)
    var
        URI: Codeunit Uri;
        PatternLbl: Label '^(https)\:\/\/[a-zA-Z0-9][a-zA-Z0-9\-]*\.myshopify\.com[\/]*$', Locked = true;
    begin
        if not URI.IsValidURIPattern(ShopUrl, PatternLbl) then
            Error(InvalidShopUrlErr);
    end;

    procedure IsValidHostName(Hostname: Text): Boolean
    var
        URI: Codeunit Uri;
        PatternLbl: Label '^[a-zA-Z0-9][a-zA-Z0-9\-]*\.myshopify\.com$', Locked = true;
    begin
        exit(URI.IsValidURIPattern(Hostname, PatternLbl));
    end;

    procedure CorrectShopUrl(var ShopUrl: Text[250])
    begin
        if not ShopUrl.ToLower().StartsWith('https://') then
            ShopUrl := CopyStr('https://' + ShopUrl, 1, MaxStrLen(ShopUrl));

        if ShopUrl.ToLower().StartsWith('https://admin.shopify.com/store/') then begin
            ShopUrl := CopyStr(ShopUrl.TrimEnd('?'), 1, MaxStrLen(ShopUrl));
            ShopUrl := CopyStr('https://' + ShopUrl.Replace('https://admin.shopify.com/store/', '').Split('/').Get(1) + '.myshopify.com', 1, MaxStrLen(ShopUrl));
        end;
    end;

    internal procedure EnableHttpRequestForShopifyConnector(ErrorInfo: ErrorInfo)
    var
        ExtensionManagement: Codeunit "Extension Management";
        CallerModuleInfo: ModuleInfo;
    begin
        NavApp.GetCurrentModuleInfo(CallerModuleInfo);
        ExtensionManagement.ConfigureExtensionHttpClientRequestsAllowance(CallerModuleInfo.PackageId(), true);
    end;

    internal procedure CheckScopeChange(Shop: Record "Shpfy Shop"): Boolean
    var
        RegisteredStoreNew: Record "Shpfy Registered Store New";
        ActualScopes: List of [Text];
        RequestedScopes: List of [Text];
        Scope: Text;
    begin
        if not RegisteredStoreNew.Get(Shop.GetStoreName()) then
            exit(false);

        ActualScopes := RegisteredStoreNew."Actual Scope".Split(',');
        RequestedScopes := GetScope().Split(',');

        if ActualScopes.Count() <> RequestedScopes.Count() then
            exit(true);

        foreach Scope in RequestedScopes do
            if not ActualScopes.Contains(Scope) then
                exit(true);

        exit(false);
    end;

    internal procedure GetScope(): Text[1024]
    begin
        exit(ScopeTxt);
    end;
}
