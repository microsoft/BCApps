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
    Permissions = tabledata "Shpfy Registered Store New" = rim;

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
        TokenAcquireTransientErr: Label 'A Shopify access token for store "%1" could not be obtained because of a temporary problem contacting Shopify. Please try again later.', Comment = '%1 = Store';
        TokenAcquireRejectedErr: Label 'Shopify rejected the application-only token request for store "%1" (HTTP %2). Contact your administrator.', Comment = '%1 = Store, %2 = HTTP status';
        TokenResponseInvalidErr: Label 'Shopify returned an invalid application-only token response for store "%1". Contact your administrator.', Comment = '%1 = Store';
        MissingScopesErr: Label 'The Shopify app is missing required permissions for store "%1". Choose Reconnect to approve the required permissions.', Comment = '%1 = Store';
        TokenAcquireCooldownErr: Label 'The Shopify access token for store "%1" was rejected after a recent token acquisition attempt. Please try again later.', Comment = '%1 = Store';
        // CredentialsMissingErr: Label 'The Shopify application credentials are not configured. Contact your administrator.';
        ReconnectActionLbl: Label 'Reconnect';
        StoreDimensionTok: Label 'Store', Locked = true;
        TokenAcquiredTxt: Label 'Acquired a Shopify application-only access token.', Locked = true;
        TokenAcquireTransientTxt: Label 'A transient application-only token acquisition failure occurred. The existing valid token is retained.', Locked = true;
        ReconnectRequiredTitleLbl: Label 'Shopify permissions required';
        TokenExchangeFailedErr: Label 'Could not obtain an access token from Shopify for store "%1". Please try connecting the store again.', Comment = '%1 = Store';
        GrantOptionsTok: Label 'value', Locked = true;
        InstallUrlTok: Label 'https://%1/admin/oauth/authorize?scope=%2&redirect_uri=%3&state=%4&grant_options[]=%5', Comment = '%1 = Store, %2 = Scope, %3 = Redirect URL, %4 = State, %5 = Grant options', Locked = true;
        ClientIdParamTok: Label '%1&client_id=%2', Comment = '%1 = Authorization URL, %2 = Client ID', Locked = true;
        NotMatchingStateErr: Label 'The state parameter value does not match.';
        StoreMismatchLbl: Label 'The store URL returned from Shopify differs from the URL you entered. You can find your store''s internal URL in Shopify Admin under Domains settings. Do you want to update the store URL to match?';
        StoreApprovalRequiredTitleLbl: Label 'Shopify connection approval required';
        StoreApprovalRequiredErr: Label 'This Business Central company is not approved to connect to Shopify store "%1". Choose Reconnect to approve the connection.', Comment = '%1 = Store';
        StoreApprovalContextErr: Label 'The Business Central connection identity is unavailable. Contact your administrator.';
        LegacyApprovalTransientErr: Label 'Existing access to Shopify store "%1" could not be verified because of a temporary communication problem. Try again later.', Comment = '%1 = Store';
        LegacyApprovalUpgradeOnlyErr: Label 'Legacy Shopify access can only be staged during the upgrade from offline authentication.';
        LegacyApprovalContextMismatchTxt: Label 'Copied or inconsistent Shopify migration state was rejected. The connection requires merchant approval.', Locked = true;
        StoreApprovalKeyTok: Label 'StoreApproval(%1)', Comment = '%1 = Registered-store SystemId', Locked = true;
        StoreMigrationContextKeyTok: Label 'StoreApprovalMigrationContext(%1)', Comment = '%1 = Registered-store SystemId', Locked = true;
        StoreMigrationTokenKeyTok: Label 'StoreApprovalMigrationToken(%1)', Comment = '%1 = Registered-store SystemId', Locked = true;
        StoreMigrationEpochKeyTok: Label 'StoreApprovalMigrationEpoch', Locked = true;
        LegacyApprovalUrlTok: Label 'https://%1/admin/api/%2/graphql.json', Comment = '%1 = Store, %2 = API version', Locked = true;
        LegacyApprovalQueryTok: Label '{"query":"{app{apiKey} shop{myshopifyDomain}}"}', Locked = true;
        [NonDebuggable]
        PendingApprovalState: Text;
        [NonDebuggable]
        PendingApprovalStore: Text;
        [NonDebuggable]
        PendingApprovalContext: Text;
        AccessTokenUrlTok: Label 'https://%1/admin/oauth/access_token', Comment = '%1 = Store', Locked = true;
        ShopUrlPatternTok: Label '^(https)\:\/\/[a-zA-Z0-9][a-zA-Z0-9\-]*\.myshopify\.com[\/]*$', Locked = true;
        HostNamePatternTok: Label '^[a-zA-Z0-9][a-zA-Z0-9\-]*\.myshopify\.com$', Locked = true;

    [NonDebuggable]
    local procedure GetClientId(): Text
    var
        AzureKeyVault: Codeunit "Azure Key Vault";
        EnvironmentInformation: Codeunit "Environment Information";
        ClientId: Text;
    begin
        if not EnvironmentInformation.IsSaaS() then
            Error(NotSupportedOnPremErr);

        if not AzureKeyVault.GetAzureKeyVaultSecret(ShopifyAPIKeyAKVSecretNameLbl, ClientId) then begin
            Session.LogMessage('0000HCA', MissingAPIKeyTelemetryTxt, Verbosity::Error, DataClassification::SystemMetadata, TelemetryScope::ExtensionPublisher, 'Category', CategoryTok);
            Error(CredentialsMissingErr);
        end;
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

        if not AzureKeyVault.GetAzureKeyVaultSecret(ShopifyAPISecretAKVSecretNameLbl, ClientSecret) then begin
            Session.LogMessage('0000HCB', MissingAPISecretTelemetryTxt, Verbosity::Error, DataClassification::SystemMetadata, TelemetryScope::ExtensionPublisher, 'Category', CategoryTok);
            Error(CredentialsMissingErr);
        end;
        exit(ClientSecret);
    end;

    [NonDebuggable]
    internal procedure InstallShopifyApp(InstallToStore: Text; var Shop: Record "Shpfy Shop")
    var
        OAuth2: Codeunit "OAuth2";
        ShopifyAuthentication: Page "Shpfy Authentication";
        State: Text;
        FullUrl: Text;
        Url: Text;
        RedirectUrl: Text;
        Store: Text;
        AuthorizationCode: SecretText;
    begin
        if not IsValidHostName(InstallToStore) then
            Error(InvalidShopUrlErr);

        OAuth2.GetDefaultRedirectURL(RedirectUrl);
        State := BeginStoreApproval(InstallToStore);
        Url := StrSubstNo(InstallUrlTok, InstallToStore, GetScope(), RedirectUrl, State, GrantOptionsTok);
        FullUrl := StrSubstNo(ClientIdParamTok, Url, GetClientId());
        ShopifyAuthentication.SetOAuth2Properties(FullUrl);
        Commit();
        ShopifyAuthentication.RunModal();
        Store := ShopifyAuthentication.Store();
        if not IsValidHostName(Store) then
            Error(InvalidShopUrlErr);
        if State <> ShopifyAuthentication.State() then
            Error(NotMatchingStateErr);
        if PendingApprovalContext <> BuildStoreApprovalContext(PendingApprovalStore) then
            Error(NotMatchingStateErr);
        if Store <> InstallToStore then
            if Confirm(StoreMismatchLbl) then begin
                Shop.SetStoreName(Store);
                PendingApprovalStore := Store.ToLower();
                PendingApprovalContext := BuildStoreApprovalContext(PendingApprovalStore);
            end
            else
                Error('');

        AuthorizationCode := ShopifyAuthentication.GetAuthorizationCode();
        if AuthorizationCode.IsEmpty() then
            if ShopifyAuthentication.GetAuthError() <> '' then
                Error(ShopifyAuthentication.GetAuthError())
            else
                Error(NoCallbackErr);
        CompleteStoreApproval(Store, State, AuthorizationCode);
    end;

    [NonDebuggable]
    internal procedure BeginStoreApproval(Store: Text): Text
    begin
        if not IsValidHostName(Store) then
            Error(InvalidShopUrlErr);
        InitializeStoreApprovalMigration();
        PendingApprovalStore := Store.ToLower();
        PendingApprovalContext := BuildStoreApprovalContext(PendingApprovalStore);
        PendingApprovalState := Format(CreateGuid(), 0, 4);
        exit(PendingApprovalState);
    end;

    [NonDebuggable]
    internal procedure CompleteStoreApproval(Store: Text; State: Text; AuthorizationCode: SecretText)
    var
        RegisteredStore: Record "Shpfy Registered Store New";
    begin
        RegisterStoreApproval(Store, State, AuthorizationCode);
        Store := Store.ToLower();
        RegisteredStore.LockTable();
        if not RegisteredStore.Get(Store) then
            Error(CreateStoreApprovalErrorInfo(Store));
        AcquireAccessToken(Store, RegisteredStore, false);
        Commit();
    end;

    [NonDebuggable]
    internal procedure RegisterStoreApproval(Store: Text; State: Text; AuthorizationCode: SecretText)
    begin
        if AuthorizationCode.IsEmpty() then
            Error(NoCallbackErr);
        Store := Store.ToLower();
        if (PendingApprovalState = '') or (State <> PendingApprovalState) or
            (Store <> PendingApprovalStore) or
            (PendingApprovalContext <> BuildStoreApprovalContext(Store))
        then
            Error(NotMatchingStateErr);
        Clear(PendingApprovalState);
        Clear(PendingApprovalStore);
        Clear(PendingApprovalContext);
        GetToken(Store, AuthorizationCode);
    end;

    [NonDebuggable]
    local procedure GetToken(Store: Text; AuthorizationCode: SecretText)
    var
        RegisteredStoreNew: Record "Shpfy Registered Store New";
        RequestBody: JsonObject;
        Credentials: Dictionary of [Text, SecretText];
        ResponseBody: Text;
        StatusCode: Integer;
        AccessToken: SecretText;
        ActualScope: Text;
        ExpiresAt: DateTime;
        RenewAt: DateTime;
    begin
        RequestBody.Add('client_id', GetClientId());
        RequestBody.Add('client_secret', '');
        RequestBody.Add('code', '');
        RequestBody.Add('expiring', 1);
        Credentials.Add('$.client_secret', GetClientSecret());
        Credentials.Add('$.code', AuthorizationCode);

        StatusCode := ExecuteTokenRequest(Store, RequestBody, Credentials, ResponseBody);
        if not IsSuccessStatusCode(StatusCode) then
            Error(TokenExchangeFailedErr, Store);
        if not TryReadTokenResponse(ResponseBody, CurrentDateTime(), AccessToken, ActualScope, ExpiresAt, RenewAt) then
            Error(TokenExchangeFailedErr, Store);
        if not HasRequiredScopes(ActualScope) then
            Error(CreateScopeErrorInfo(Store));

        RegisteredStoreNew.LockTable();
        if not RegisteredStoreNew.Get(Store) then begin
            RegisteredStoreNew.Init();
            RegisteredStoreNew.Store := CopyStr(Store, 1, MaxStrLen(RegisteredStoreNew.Store));
            RegisteredStoreNew.Insert();
        end;
        SaveStoreApproval(RegisteredStoreNew);
        // The authorization-code exchange proves approval; its offline pair is not cached.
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
        HttpRequestBlockedErrorInfo: ErrorInfo;
    begin
        if not IsValidHostName(Store) then
            Error(InvalidShopUrlErr);

        RequestBody.WriteWithSecretsTo(Credentials, SecretBody);

        Url := StrSubstNo(AccessTokenUrlTok, Store);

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

    [TryFunction]
    [NonDebuggable]
    local procedure TryReadTokenResponse(ResponseBody: Text; RequestedAt: DateTime; var AccessToken: SecretText; var ActualScope: Text; var ExpiresAt: DateTime; var RenewAt: DateTime)
    var
        Response: JsonObject;
        Value: JsonToken;
        ExpiresInSeconds: BigInteger;
        RenewBeforeSeconds: BigInteger;
    begin
        Response.ReadFrom(ResponseBody);
        Response.Get('access_token', Value);
        AccessToken := Value.AsValue().AsText();
        if AccessToken.IsEmpty() then
            Error('');
        Response.Get('scope', Value);
        ActualScope := Value.AsValue().AsText();
        Response.Get('expires_in', Value);
        ExpiresInSeconds := Value.AsValue().AsBigInteger();
        if ExpiresInSeconds <= 0 then
            Error('');
        ExpiresAt := AddSeconds(RequestedAt, ExpiresInSeconds);
        if ExpiresAt <= CurrentDateTime() then
            Error('');
        RenewBeforeSeconds := 5 * 60;
        if ExpiresInSeconds < 2 * RenewBeforeSeconds then
            RenewBeforeSeconds := ExpiresInSeconds div 2;
        RenewAt := AddSeconds(ExpiresAt, -RenewBeforeSeconds);
    end;

    internal procedure EnsureValidAccessToken(Store: Text)
    var
        RegisteredStoreNew: Record "Shpfy Registered Store New";
    begin
        Store := Store.ToLower();
        if not RegisteredStoreNew.Get(Store) then
            exit;
        RequireStoreApproval(RegisteredStoreNew);
        if not TokenNeedsRefresh(RegisteredStoreNew) then
            exit;

        RegisteredStoreNew.LockTable();
        if not RegisteredStoreNew.Get(Store) then
            exit;
        RequireStoreApproval(RegisteredStoreNew);
        if TokenNeedsRefresh(RegisteredStoreNew) then
            AcquireAccessToken(Store, RegisteredStoreNew, true);

        Commit();
    end;

    internal procedure ReacquireAccessToken(Store: Text; UsedTokenGeneration: Guid): Boolean
    var
        RegisteredStoreNew: Record "Shpfy Registered Store New";
        AcquireAllowed: Boolean;
    begin
        Store := Store.ToLower();
        if not RegisteredStoreNew.Get(Store) then
            exit(false);
        RequireStoreApproval(RegisteredStoreNew);

        RegisteredStoreNew.LockTable();
        if not RegisteredStoreNew.Get(Store) then
            exit(false);
        if (RegisteredStoreNew."Token Generation" <> UsedTokenGeneration) and HasUsableToken(RegisteredStoreNew) then begin
            Commit();
            exit(true);
        end;

        AcquireAllowed := ShouldForceRefresh(RegisteredStoreNew);
        RegisteredStoreNew."Token Expires At" := 0DT;
        RegisteredStoreNew."Token Renew At" := 0DT;
        if AcquireAllowed then
            RegisteredStoreNew."Last Force Refresh At" := CurrentDateTime();
        RegisteredStoreNew.Modify();
        // A rejected generation must stay invalid if signing or acquisition fails.
        Commit();
        if not AcquireAllowed then
            Error(TokenAcquireCooldownErr, Store);
        EnsureValidAccessToken(Store);
        exit(true);
    end;

    internal procedure InvalidateAccessToken(Store: Text; UsedTokenGeneration: Guid)
    var
        RegisteredStore: Record "Shpfy Registered Store New";
    begin
        RegisteredStore.LockTable();
        if RegisteredStore.Get(Store.ToLower()) then
            if RegisteredStore."Token Generation" = UsedTokenGeneration then begin
                RegisteredStore."Token Expires At" := 0DT;
                RegisteredStore."Token Renew At" := 0DT;
                RegisteredStore.Modify();
            end;
        Commit();
    end;

    local procedure ShouldForceRefresh(RegisteredStoreNew: Record "Shpfy Registered Store New"): Boolean
    begin
        if RegisteredStoreNew."Last Force Refresh At" = 0DT then
            exit(true);
        exit(CurrentDateTime() - RegisteredStoreNew."Last Force Refresh At" >= GetForceRefreshCooldown());
    end;

    local procedure GetForceRefreshCooldown(): Duration
    begin
        exit(60 * 1000);
    end;

    [NonDebuggable]
    local procedure AcquireAccessToken(Store: Text; var RegisteredStoreNew: Record "Shpfy Registered Store New"; AllowCachedToken: Boolean)
    var
        AppOnlyAuth: Codeunit "Shpfy App-Only Auth";
        AccessToken: SecretText;
        ActualScope: Text;
        ExpiresAt: DateTime;
        RenewAt: DateTime;
        RequestedAt: DateTime;
        ResponseBody: Text;
        StatusCode: Integer;
        Attempt: Integer;
    begin
        RequireStoreApproval(RegisteredStoreNew);
        for Attempt := 1 to 3 do begin
            StatusCode := AppOnlyAuth.RequestToken(Store, GetClientId(), ResponseBody, RequestedAt);
            if IsSuccessStatusCode(StatusCode) then begin
                if not TryReadTokenResponse(ResponseBody, RequestedAt, AccessToken, ActualScope, ExpiresAt, RenewAt) then
                    Error(TokenResponseInvalidErr, Store);
                if StrLen(ActualScope) > MaxStrLen(RegisteredStoreNew."Actual Scope") then
                    Error(TokenResponseInvalidErr, Store);
                if not HasRequiredScopes(ActualScope) then
                    Error(CreateScopeErrorInfo(Store));
                RegisteredStoreNew."Requested Scope" := GetScope();
                RegisteredStoreNew."Actual Scope" := CopyStr(ActualScope, 1, MaxStrLen(RegisteredStoreNew."Actual Scope"));
                RegisteredStoreNew."Token Expires At" := ExpiresAt;
                RegisteredStoreNew."Token Renew At" := RenewAt;
                RegisteredStoreNew."Token Generation" := CreateGuid();
                RegisteredStoreNew.SetAccessToken(AccessToken);
                RegisteredStoreNew.Modify();
                Session.LogMessage('ShpfyAppTokenAcquired', TokenAcquiredTxt, Verbosity::Normal, DataClassification::SystemMetadata, TelemetryScope::ExtensionPublisher, 'Category', CategoryTok);
                exit;
            end;
            if not (StatusCode in [0, 429, 500 .. 599]) then
                Error(TokenAcquireRejectedErr, Store, StatusCode);
            if Attempt < 3 then
                Sleep(1000 * Attempt);
        end;
        if AllowCachedToken and HasUsableToken(RegisteredStoreNew) then begin
            Session.LogMessage('ShpfyAppTokenTransient', TokenAcquireTransientTxt, Verbosity::Warning, DataClassification::SystemMetadata, TelemetryScope::ExtensionPublisher, 'Category', CategoryTok);
            exit;
        end;
        Error(TokenAcquireTransientErr, Store);
    end;

    local procedure TokenNeedsRefresh(RegisteredStoreNew: Record "Shpfy Registered Store New"): Boolean
    begin
        exit(not HasUsableToken(RegisteredStoreNew) or
            (RegisteredStoreNew."Token Renew At" = 0DT) or
            (CurrentDateTime() >= RegisteredStoreNew."Token Renew At"));
    end;

    local procedure HasUsableToken(RegisteredStoreNew: Record "Shpfy Registered Store New"): Boolean
    begin
        exit(not IsNullGuid(RegisteredStoreNew."Token Generation") and
            (RegisteredStoreNew."Token Expires At" > CurrentDateTime()) and
            HasRequiredScopes(RegisteredStoreNew."Actual Scope") and
            not RegisteredStoreNew.GetAccessToken().IsEmpty());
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
    internal procedure AccessTokenExist(Store: Text): Boolean
    var
        RegisteredStoreNew: Record "Shpfy Registered Store New";
    begin
        if RegisteredStoreNew.Get(Store.ToLower()) then
            exit(HasMatchingStoreApproval(RegisteredStoreNew) and HasUsableToken(RegisteredStoreNew));
    end;

    local procedure BuildStoreApprovalContext(Store: Text) Context: Text
    var
        Value: JsonObject;
        CurrentCompanyId: Guid;
        RuntimeTenantId: Text;
    begin
        CurrentCompanyId := CompanyProperty.Id();
        RuntimeTenantId := TenantId();
        if IsNullGuid(CurrentCompanyId) or (RuntimeTenantId = '') then
            Error(StoreApprovalContextErr);
        Value.Add('version', 1);
        Value.Add('store', Store.ToLower());
        Value.Add('tenantDatabase', RuntimeTenantId);
        Value.Add('company', Format(CurrentCompanyId, 0, 4));
        Value.WriteTo(Context);
    end;

    local procedure StoreStorageKey(KeyPattern: Text; RegisteredStore: Record "Shpfy Registered Store New"): Text
    begin
        exit(StrSubstNo(KeyPattern, Format(RegisteredStore.SystemId, 0, 4)));
    end;

    local procedure HasMatchingStoreApproval(RegisteredStore: Record "Shpfy Registered Store New"): Boolean
    var
        Approval: Text;
    begin
        if not IsolatedStorage.Get(StoreStorageKey(StoreApprovalKeyTok, RegisteredStore), DataScope::Company, Approval) then
            exit(false);
        exit(Approval = BuildStoreApprovalContext(RegisteredStore.Store));
    end;

    local procedure SaveStoreApproval(RegisteredStore: Record "Shpfy Registered Store New")
    begin
        IsolatedStorage.Set(StoreStorageKey(StoreApprovalKeyTok, RegisteredStore),
            BuildStoreApprovalContext(RegisteredStore.Store), DataScope::Company);
        ClearStoreMigration(RegisteredStore);
    end;

    internal procedure ClearStoreApproval(RegisteredStore: Record "Shpfy Registered Store New")
    var
        Key: Text;
    begin
        Key := StoreStorageKey(StoreApprovalKeyTok, RegisteredStore);
        if IsolatedStorage.Contains(Key, DataScope::Company) then
            IsolatedStorage.Delete(Key, DataScope::Company);
        ClearStoreMigration(RegisteredStore);
    end;

    local procedure ClearStoreMigration(RegisteredStore: Record "Shpfy Registered Store New")
    var
        Key: Text;
    begin
        Key := StoreStorageKey(StoreMigrationContextKeyTok, RegisteredStore);
        if IsolatedStorage.Contains(Key, DataScope::Company) then
            IsolatedStorage.Delete(Key, DataScope::Company);
        Key := StoreStorageKey(StoreMigrationTokenKeyTok, RegisteredStore);
        if IsolatedStorage.Contains(Key, DataScope::Company) then
            IsolatedStorage.Delete(Key, DataScope::Company);
    end;

    [Scope('OnPrem')]
    [NonDebuggable]
    internal procedure StageLegacyStoreApproval(RegisteredStore: Record "Shpfy Registered Store New")
    var
        CurrentRegisteredStore: Record "Shpfy Registered Store New";
        LegacyToken: SecretText;
        ExistingContext: Text;
        ExpectedContext: Text;
        TokenKey: Text;
    begin
        if not IsLegacyStoreApprovalUpgrade() then
            Error(LegacyApprovalUpgradeOnlyErr);
        SaveStoreMigrationEpoch(true);
        if not IsLegacyStoreApprovalUpgrade() then
            Error(LegacyApprovalUpgradeOnlyErr);
        if not CurrentRegisteredStore.Get(RegisteredStore.Store) then
            Error(LegacyApprovalUpgradeOnlyErr);
        if CurrentRegisteredStore.SystemId <> RegisteredStore.SystemId then
            Error(LegacyApprovalUpgradeOnlyErr);
        if IsolatedStorage.Contains(StoreStorageKey(StoreApprovalKeyTok, CurrentRegisteredStore), DataScope::Company) then
            exit;
        ExpectedContext := BuildStoreApprovalContext(CurrentRegisteredStore.Store);
        TokenKey := StoreStorageKey(StoreMigrationTokenKeyTok, CurrentRegisteredStore);
        if IsolatedStorage.Get(StoreStorageKey(StoreMigrationContextKeyTok, CurrentRegisteredStore), DataScope::Company, ExistingContext) then begin
            if ExistingContext <> ExpectedContext then begin
                LogRejectedMigrationContext();
                exit;
            end;
            if IsolatedStorage.Contains(TokenKey, DataScope::Company) then
                exit;
        end else
            if IsolatedStorage.Contains(TokenKey, DataScope::Company) then begin
                LogRejectedMigrationContext();
                exit;
            end;
        LegacyToken := CurrentRegisteredStore.GetAccessToken();
        if LegacyToken.IsEmpty() then
            exit;
        IsolatedStorage.Set(StoreStorageKey(StoreMigrationContextKeyTok, CurrentRegisteredStore),
            ExpectedContext, DataScope::Company);
        if EncryptionEnabled() then
            IsolatedStorage.SetEncrypted(StoreStorageKey(StoreMigrationTokenKeyTok, CurrentRegisteredStore), LegacyToken, DataScope::Company)
        else
            IsolatedStorage.Set(StoreStorageKey(StoreMigrationTokenKeyTok, CurrentRegisteredStore), LegacyToken, DataScope::Company);
    end;

    local procedure LogRejectedMigrationContext()
    begin
        Session.LogMessage('ShpfyStoreMigrationContextMismatch', LegacyApprovalContextMismatchTxt,
            Verbosity::Warning, DataClassification::SystemMetadata, TelemetryScope::ExtensionPublisher, 'Category', CategoryTok);
    end;

    internal procedure PrepareStoreApprovalUpgrade()
    begin
        if GetExecutionContext() <> ExecutionContext::Upgrade then
            Error(LegacyApprovalUpgradeOnlyErr);
        SaveStoreMigrationEpoch(IsLegacyStoreApprovalUpgrade());
    end;

    internal procedure InitializeStoreApprovalMigration()
    begin
        if not IsolatedStorage.Contains(StoreMigrationEpochKeyTok, DataScope::Module) then
            SaveStoreMigrationEpoch(false);
    end;

    internal procedure IsLegacyStoreApprovalUpgrade(): Boolean
    var
        CurrentModule: ModuleInfo;
        Epoch: Text;
    begin
        NavApp.GetCurrentModuleInfo(CurrentModule);
        if (GetExecutionContext() <> ExecutionContext::Upgrade) or
            (CurrentModule.DataVersion.Major() = 0) or
            not IsEarlierVersion(CurrentModule.DataVersion, CurrentModule.AppVersion)
        then
            exit(false);
        if not IsolatedStorage.Get(StoreMigrationEpochKeyTok, DataScope::Module, Epoch) then
            exit(true);
        exit(TryReadStoreMigrationEpoch(Epoch, Format(CurrentModule.AppVersion)));
    end;

    local procedure SaveStoreMigrationEpoch(AllowLegacy: Boolean)
    var
        CurrentModule: ModuleInfo;
        Value: JsonObject;
        Epoch: Text;
    begin
        if IsolatedStorage.Contains(StoreMigrationEpochKeyTok, DataScope::Module) then
            exit;
        NavApp.GetCurrentModuleInfo(CurrentModule);
        Value.Add('tenantDatabase', TenantId());
        Value.Add('targetVersion', Format(CurrentModule.AppVersion));
        Value.Add('legacy', AllowLegacy);
        Value.WriteTo(Epoch);
        IsolatedStorage.Set(StoreMigrationEpochKeyTok, Epoch, DataScope::Module);
    end;

    [TryFunction]
    local procedure TryReadStoreMigrationEpoch(Epoch: Text; TargetVersion: Text)
    var
        Value: JsonObject;
        Property: JsonToken;
    begin
        Value.ReadFrom(Epoch);
        Value.Get('tenantDatabase', Property);
        if Property.AsValue().AsText() <> TenantId() then
            Error('');
        Value.Get('targetVersion', Property);
        if Property.AsValue().AsText() <> TargetVersion then
            Error('');
        Value.Get('legacy', Property);
        if not Property.AsValue().AsBoolean() then
            Error('');
    end;

    local procedure IsEarlierVersion(CurrentVersion: Version; TargetVersion: Version): Boolean
    begin
        if CurrentVersion.Major() <> TargetVersion.Major() then
            exit(CurrentVersion.Major() < TargetVersion.Major());
        if CurrentVersion.Minor() <> TargetVersion.Minor() then
            exit(CurrentVersion.Minor() < TargetVersion.Minor());
        if CurrentVersion.Build() <> TargetVersion.Build() then
            exit(CurrentVersion.Build() < TargetVersion.Build());
        exit(CurrentVersion.Revision() < TargetVersion.Revision());
    end;

    [NonDebuggable]
    local procedure RequireStoreApproval(RegisteredStore: Record "Shpfy Registered Store New")
    var
        Context: Text;
        ExpectedContext: Text;
        LegacyToken: SecretText;
    begin
        ExpectedContext := BuildStoreApprovalContext(RegisteredStore.Store);
        if IsolatedStorage.Get(StoreStorageKey(StoreApprovalKeyTok, RegisteredStore), DataScope::Company, Context) then begin
            if Context = ExpectedContext then
                exit;
            Error(CreateStoreApprovalErrorInfo(RegisteredStore.Store));
        end;
        if not IsolatedStorage.Get(StoreStorageKey(StoreMigrationContextKeyTok, RegisteredStore), DataScope::Company, Context) then
            Error(CreateStoreApprovalErrorInfo(RegisteredStore.Store));
        if Context <> ExpectedContext then
            Error(CreateStoreApprovalErrorInfo(RegisteredStore.Store));
        if not IsolatedStorage.Get(StoreStorageKey(StoreMigrationTokenKeyTok, RegisteredStore), DataScope::Company, LegacyToken) then
            Error(CreateStoreApprovalErrorInfo(RegisteredStore.Store));
        if LegacyToken.IsEmpty() then
            Error(CreateStoreApprovalErrorInfo(RegisteredStore.Store));
        if not ValidateLegacyStoreAccess(RegisteredStore.Store, LegacyToken) then begin
            ClearStoreMigration(RegisteredStore);
            Commit();
            Error(CreateStoreApprovalErrorInfo(RegisteredStore.Store));
        end;
        SaveStoreApproval(RegisteredStore);
        Commit();
    end;

    [NonDebuggable]
    internal procedure ValidateLegacyStoreAccess(Store: Text; LegacyToken: SecretText): Boolean
    var
        CommunicationMgt: Codeunit "Shpfy Communication Mgt.";
        Client: HttpClient;
        Content: HttpContent;
        Headers: HttpHeaders;
        Response: HttpResponseMessage;
        BlockedError: ErrorInfo;
        ResponseBody: Text;
        ClientId: Text;
        Status: Integer;
        Attempt: Integer;
    begin
        AssertValidShopUrl('https://' + Store);
        if LegacyToken.IsEmpty() then
            exit(false);
        ClientId := GetClientId();
        for Attempt := 1 to 3 do begin
            Clear(Client);
            Clear(Content);
            Clear(Response);
            Clear(ResponseBody);
            Client.Timeout(10000);
            Client.DefaultRequestHeaders().Add('X-Shopify-Access-Token', LegacyToken);
            Content.WriteFrom(LegacyApprovalQueryTok);
            Content.GetHeaders(Headers);
            Headers.Clear();
            Headers.Add('Content-Type', 'application/json');
            Status := 0;
            if Client.Post(StrSubstNo(LegacyApprovalUrlTok, Store, CommunicationMgt.GetApiVersion()), Content, Response) then begin
                Status := Response.HttpStatusCode();
                if IsSuccessStatusCode(Status) then begin
                    Response.Content().ReadAs(ResponseBody);
                    if TryReadLegacyApprovalResponse(ResponseBody, Store, ClientId) then
                        exit(true);
                    if not ResponseBody.Contains('"THROTTLED"') then
                        exit(false);
                    Status := 429;
                end;
            end else
                if Response.IsBlockedByEnvironment() then begin
                    BlockedError.DataClassification := BlockedError.DataClassification::SystemMetadata;
                    BlockedError.ErrorType := BlockedError.ErrorType::Client;
                    BlockedError.Verbosity := BlockedError.Verbosity::Error;
                    BlockedError.Message := HttpRequestBlockedErr;
                    BlockedError.AddAction(EnableHttpRequestActionLbl, Codeunit::"Shpfy Authentication Mgt.", 'EnableHttpRequestForShopifyConnector');
                    Error(BlockedError);
                end;
            if not (Status in [0, 429, 500 .. 599]) then
                exit(false);
            if Attempt < 3 then
                Sleep(1000 * Attempt);
        end;
        Error(LegacyApprovalTransientErr, Store);
    end;

    [TryFunction]
    [NonDebuggable]
    local procedure TryReadLegacyApprovalResponse(ResponseBody: Text; Store: Text; ClientId: Text)
    var
        Response: JsonObject;
        Value: JsonToken;
    begin
        Response.ReadFrom(ResponseBody);
        if Response.Contains('errors') then
            Error('');
        Response.SelectToken('data.app.apiKey', Value);
        if Value.AsValue().AsText() <> ClientId then
            Error('');
        Response.SelectToken('data.shop.myshopifyDomain', Value);
        if Value.AsValue().AsText().ToLower() <> Store.ToLower() then
            Error('');
    end;

    local procedure CreateStoreApprovalErrorInfo(Store: Text) ReconnectError: ErrorInfo
    begin
        ReconnectError.DataClassification := ReconnectError.DataClassification::CustomerContent;
        ReconnectError.ErrorType := ReconnectError.ErrorType::Client;
        ReconnectError.Verbosity := ReconnectError.Verbosity::Error;
        ReconnectError.Title := StoreApprovalRequiredTitleLbl;
        ReconnectError.Message := StrSubstNo(StoreApprovalRequiredErr, Store);
        ReconnectError.CustomDimensions.Add(StoreDimensionTok, Store);
        ReconnectError.AddAction(ReconnectActionLbl, Codeunit::"Shpfy Authentication Mgt.", 'ReconnectFromError');
    end;

    local procedure CreateScopeErrorInfo(Store: Text) ReconnectError: ErrorInfo
    begin
        ReconnectError.DataClassification := ReconnectError.DataClassification::CustomerContent;
        ReconnectError.ErrorType := ReconnectError.ErrorType::Client;
        ReconnectError.Verbosity := ReconnectError.Verbosity::Error;
        ReconnectError.Title := ReconnectRequiredTitleLbl;
        ReconnectError.Message := StrSubstNo(MissingScopesErr, Store);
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
    begin
        if not URI.IsValidURIPattern(ShopUrl, ShopUrlPatternTok) then
            Error(InvalidShopUrlErr);
    end;

    procedure IsValidHostName(Hostname: Text): Boolean
    var
        URI: Codeunit Uri;
    begin
        exit(URI.IsValidURIPattern(Hostname, HostNamePatternTok));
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
    begin
        if not RegisteredStoreNew.Get(Shop.GetStoreName()) then
            exit(false);
        exit(not HasRequiredScopes(RegisteredStoreNew."Actual Scope"));
    end;

    internal procedure HasRequiredScopes(ActualScope: Text): Boolean
    var
        ActualScopes: List of [Text];
        RequestedScopes: List of [Text];
        Scope: Text;
    begin
        foreach Scope in ActualScope.ToLower().Split(',') do
            ActualScopes.Add(Scope.Trim());
        RequestedScopes := GetScope().Split(',');
        foreach Scope in RequestedScopes do
            if not ActualScopes.Contains(Scope) then
                if not Scope.StartsWith('read_') then
                    exit(false)
                else
                    if not ActualScopes.Contains('write_' + Scope.Substring(6)) then
                        exit(false);
        exit(true);
    end;

    internal procedure GetScope(): Text[1024]
    begin
        exit(ScopeTxt);
    end;
}
