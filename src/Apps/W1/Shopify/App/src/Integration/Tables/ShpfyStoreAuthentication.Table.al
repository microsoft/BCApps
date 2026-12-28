// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Integration.Shopify;

/// <summary>
/// Table Shpfy Store Authentication (ID 30450).
/// Holds the offline access token of a store. Shopify keeps only one active token per app and store,
/// so the token is shared by all companies connected to the store.
/// </summary>
table 30450 "Shpfy Store Authentication"
{
    Access = Internal;
    Caption = 'Shopify Store Authentication';
    DataClassification = SystemMetadata;
    DataPerCompany = false;

    fields
    {
        field(1; Store; Text[250])
        {
            Caption = 'Store';
        }
        field(2; "Actual Scope"; Text[1024])
        {
            Caption = 'Actual Scope';
        }
        field(3; "Token Expires At"; DateTime)
        {
            Caption = 'Token Expires At';
        }
        field(4; "Refresh Token Expires At"; DateTime)
        {
            Caption = 'Refresh Token Expires At';
        }
        field(5; "Last Migration Attempt"; DateTime)
        {
            Caption = 'Last Migration Attempt';
        }
        field(6; "Last Force Refresh At"; DateTime)
        {
            Caption = 'Last Force Refresh At';
        }
        field(7; "Token Generation"; Guid)
        {
            Caption = 'Token Generation';
        }
    }
    keys
    {
        key(PK; Store)
        {
            Clustered = true;
        }
    }

    internal procedure SetAccessToken(AccessToken: SecretText)
    begin
        if EncryptionEnabled() then
            IsolatedStorage.SetEncrypted('StoreAccessToken(' + Rec.SystemId + ')', AccessToken, DataScope::Module)
        else
            IsolatedStorage.Set('StoreAccessToken(' + Rec.SystemId + ')', AccessToken, DataScope::Module);
    end;

    internal procedure GetAccessToken() Result: SecretText
    begin
        if not IsolatedStorage.Get('StoreAccessToken(' + Rec.SystemId + ')', DataScope::Module, Result) then;
    end;

    internal procedure SetRefreshToken(RefreshToken: SecretText)
    begin
        if EncryptionEnabled() then
            IsolatedStorage.SetEncrypted('StoreRefreshToken(' + Rec.SystemId + ')', RefreshToken, DataScope::Module)
        else
            IsolatedStorage.Set('StoreRefreshToken(' + Rec.SystemId + ')', RefreshToken, DataScope::Module);
    end;

    internal procedure GetRefreshToken() Result: SecretText
    begin
        if not IsolatedStorage.Get('StoreRefreshToken(' + Rec.SystemId + ')', DataScope::Module, Result) then;
    end;

    internal procedure HasRefreshToken(): Boolean
    begin
        exit(not GetRefreshToken().IsEmpty());
    end;
}
