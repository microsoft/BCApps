// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Peppol;

/// <summary>
/// Selects how a party identifier and its scheme code are obtained.
/// Extensions must map each added value to a codeunit implementing "Identifier Scheme".
/// </summary>
enum 37203 "Peppol Identifier" implements "Identifier Scheme"
{
    Access = Public;
    DefaultImplementation = "Identifier Scheme" = "PEPPOL GLN Scheme Identifier";
    UnknownValueImplementation = "Identifier Scheme" = "PEPPOL GLN Scheme Identifier";

    Extensible = true;

    value(0; GLN)
    {
        Caption = 'GLN';
        Implementation = "Identifier Scheme" = "PEPPOL GLN Scheme Identifier";
    }
}

