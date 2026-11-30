// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.TestLibraries.Azure.KeyVault;

using System.Azure.KeyVault;
using System.Test.Library;

codeunit 135210 "Azure Key Vault Test Library"
{
    SingleInstance = true;

    var
        AzureKeyVaultImpl: Codeunit "Azure Key Vault Impl.";


    /// <summary>
    /// Sets the secret provider for the Azure key vault.
    /// </summary>
    /// <param name="NewAzureKeyVaultSecretProvider">A new Azure Key Vault secret provider.</param>
    /// <remarks>Use this function only for testing.</remarks>
    procedure SetAzureKeyVaultSecretProvider(NewAzureKeyVaultSecretProvider: DotNet IAzureKeyVaultSecretProvider)
    begin
        AzureKeyVaultImpl.SetAzureKeyVaultSecretProvider(NewAzureKeyVaultSecretProvider);
    end;

    /// <summary>
    /// Replaces the secret provider with a new mock and clears the key vault cache.
    /// </summary>
    /// <param name="SecretName">The name of the secret to mock.</param>
    /// <param name="SecretValue">The value of the secret, which may be empty.</param>
    /// <param name="SecretExists">Whether to add the secret to the mock. False creates a provider with no secrets.</param>
    /// <remarks>Use this function only for testing. Call ClearSecrets when finished.</remarks>
    procedure SetMockSecret(SecretName: Text; SecretValue: Text; SecretExists: Boolean)
    var
        MockAzureKeyVaultSecretProvider: DotNet MockAzureKeyVaultSecretProvider;
    begin
        MockAzureKeyVaultSecretProvider := MockAzureKeyVaultSecretProvider.MockAzureKeyVaultSecretProvider();
        if SecretExists then
            MockAzureKeyVaultSecretProvider.AddSecretMapping(SecretName, SecretValue);
        SetAzureKeyVaultSecretProvider(MockAzureKeyVaultSecretProvider);
    end;

    /// <summary>
    /// Clears the key vault cache. Use this function to reinitialize the Azure key vault.
    /// </summary>
    /// <remarks>Use this function only for testing.</remarks>
    procedure ClearSecrets()
    begin
        AzureKeyVaultImpl.ClearSecrets();
    end;
}