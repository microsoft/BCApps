// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Integration.Shopify;

using System.Azure.KeyVault;
using System.DateTime;
using System.Environment;
using System.Security.Encryption;
using System.Text;
using System.Utilities;

codeunit 30100 "Shpfy App-Only Auth"
{
    Access = Internal;

    var
        SigningKeySecretNameTok: Label 'ShopifySigningKey', Locked = true;
        SigningKeyIdSecretNameTok: Label 'ShopifySigningKeyId', Locked = true;
        ClientAssertionTypeTok: Label 'urn:ietf:params:oauth:client-assertion-type:jwt-bearer', Locked = true;
        TokenUrlTok: Label 'https://%1/admin/oauth/access_token', Comment = '%1 = Store', Locked = true;
        TokenRequestBodyTok: Label 'grant_type=client_credentials&client_id=%1&client_assertion_type=%2&client_assertion=%3', Comment = '%1 = Client ID, %2 = Assertion type, %3 = Signed assertion', Locked = true;
        MissingSigningKeyErr: Label 'The Shopify application signing key is not configured. Contact your administrator.';
        SigningFailedErr: Label 'The Shopify application assertion could not be signed. Contact your administrator.';
        MissingClientIdErr: Label 'The Shopify application client ID is not configured. Contact your administrator.';
        NotSupportedOnPremErr: Label 'Shopify connector is only supported in SaaS environments.';
        HttpRequestBlockedErr: Label 'Shopify connector is not allowed to make HTTP requests when running in a non-production environment.';
        EnableHttpRequestActionLbl: Label 'Allow HTTP requests';

    [NonDebuggable]
    internal procedure RequestToken(Store: Text; ClientId: Text; var ResponseBody: Text; var RequestedAt: DateTime): Integer
    var
        AuthenticationMgt: Codeunit "Shpfy Authentication Mgt.";
        Uri: Codeunit Uri;
        ClientAssertion: SecretText;
        RequestBody: SecretText;
        Client: HttpClient;
        Content: HttpContent;
        Headers: HttpHeaders;
        Response: HttpResponseMessage;
        BlockedError: ErrorInfo;
    begin
        AuthenticationMgt.AssertValidShopUrl('https://' + Store);
        ClientAssertion := CreateClientAssertion(Store, ClientId);
        RequestBody := SecretStrSubstNo(TokenRequestBodyTok, Uri.EscapeDataString(ClientId), Uri.EscapeDataString(ClientAssertionTypeTok), ClientAssertion);
        Content.WriteFrom(RequestBody);
        Content.GetHeaders(Headers);
        Headers.Clear();
        Headers.Add('Content-Type', 'application/x-www-form-urlencoded');
        Client.DefaultRequestHeaders().Add('Accept', 'application/json');
        Client.Timeout(10000);
        Clear(ResponseBody);
        RequestedAt := CurrentDateTime();
        if not Client.Post(StrSubstNo(TokenUrlTok, Store), Content, Response) then
            if Response.IsBlockedByEnvironment() then begin
                BlockedError.DataClassification := BlockedError.DataClassification::SystemMetadata;
                BlockedError.ErrorType := BlockedError.ErrorType::Client;
                BlockedError.Verbosity := BlockedError.Verbosity::Error;
                BlockedError.Message := HttpRequestBlockedErr;
                BlockedError.AddAction(EnableHttpRequestActionLbl, Codeunit::"Shpfy Authentication Mgt.", 'EnableHttpRequestForShopifyConnector');
                Error(BlockedError);
            end else
                exit(0);

        Response.Content().ReadAs(ResponseBody);
        exit(Response.HttpStatusCode());
    end;

    [NonDebuggable]
    internal procedure CreateClientAssertion(Store: Text; ClientId: Text): SecretText
    var
        AuthenticationMgt: Codeunit "Shpfy Authentication Mgt.";
        AzureKeyVault: Codeunit "Azure Key Vault";
        Base64Convert: Codeunit "Base64 Convert";
        EnvironmentInformation: Codeunit "Environment Information";
        UnixTimestamp: Codeunit "Unix Timestamp";
        DataBlob: Codeunit "Temp Blob";
        SignatureBlob: Codeunit "Temp Blob";
        Header: JsonObject;
        Claims: JsonObject;
        PrivateKey: SecretText;
        KeyId: Text;
        HeaderText: Text;
        ClaimsText: Text;
        SigningInput: Text;
        IssuedAt: BigInteger;
        DataOutStream: OutStream;
        SignatureOutStream: OutStream;
        DataInStream: InStream;
        SignatureInStream: InStream;
    begin
        if not EnvironmentInformation.IsSaaS() then
            Error(NotSupportedOnPremErr);
        AuthenticationMgt.AssertValidShopUrl('https://' + Store);
        if ClientId = '' then
            Error(MissingClientIdErr);
        if not AzureKeyVault.GetAzureKeyVaultSecret(SigningKeySecretNameTok, PrivateKey) then
            Error(MissingSigningKeyErr);
        if not AzureKeyVault.GetAzureKeyVaultSecret(SigningKeyIdSecretNameTok, KeyId) then
            Error(MissingSigningKeyErr);
        if PrivateKey.IsEmpty() or (KeyId = '') then
            Error(MissingSigningKeyErr);

        IssuedAt := UnixTimestamp.CreateTimestampSeconds();
        Header.Add('alg', 'RS256');
        Header.Add('kid', KeyId);
        Claims.Add('iss', ClientId);
        Claims.Add('sub', ClientId);
        Claims.Add('aud', StrSubstNo(TokenUrlTok, Store));
        Claims.Add('iat', IssuedAt);
        Claims.Add('exp', IssuedAt + 60);
        Claims.Add('jti', Format(CreateGuid(), 0, 4));
        Header.WriteTo(HeaderText);
        Claims.WriteTo(ClaimsText);
        SigningInput := Base64Convert.ToBase64Url(HeaderText, TextEncoding::UTF8) + '.' + Base64Convert.ToBase64Url(ClaimsText, TextEncoding::UTF8);

        // The signing input is ASCII; avoid adding an encoding preamble.
        DataBlob.CreateOutStream(DataOutStream);
        DataOutStream.WriteText(SigningInput);
        DataBlob.CreateInStream(DataInStream);
        SignatureBlob.CreateOutStream(SignatureOutStream);
        if not TrySign(PrivateKey, DataInStream, SignatureOutStream) then
            Error(SigningFailedErr);
        if not SignatureBlob.HasValue() then
            Error(SigningFailedErr);
        SignatureBlob.CreateInStream(SignatureInStream);
        exit(SecretStrSubstNo('%1.%2', SigningInput, Base64Convert.ToBase64Url(SignatureInStream)));
    end;

    [TryFunction]
    [NonDebuggable]
    local procedure TrySign(PrivateKey: SecretText; DataInStream: InStream; SignatureOutStream: OutStream)
    var
        RSA: Codeunit RSA;
    begin
        RSA.SignData(PrivateKey, DataInStream, Enum::"Hash Algorithm"::SHA256, Enum::"RSA Signature Padding"::Pkcs1, SignatureOutStream);
    end;
}
