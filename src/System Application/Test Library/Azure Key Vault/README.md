# Azure Key Vault Test Library

Use `SetMockSecret(SecretName, SecretValue, SecretExists)` to install a fresh mock
secret provider without declaring a DotNet type in the calling test app. Each call
replaces the provider and clears cached secrets and certificates.

Set `SecretExists` to `true` to add the supplied value, including an empty value,
or `false` to install a provider with no secrets. Call `ClearSecrets()` after the
operation under test, before asserting its result, to reset the provider and cache.
