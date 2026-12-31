// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Peppol;

using Microsoft.Foundation.Company;
using Microsoft.Purchases.Vendor;
using Microsoft.Sales.Customer;

/// <summary>
/// Provides a party identifier from a supplied record and its PEPPOL scheme code.
/// </summary>
interface "Identifier Scheme"
{
    /// <summary>
    /// Gets the scheme code for this identifier type, including leading zeroes.
    /// </summary>
    /// <returns>The scheme code, for example 0088 for GLN.</returns>
    procedure GetSchemeId(): Text

    /// <summary>
    /// Gets the identifier stored on the supplied company information record.
    /// </summary>
    /// <param name="CompanyInformation">The company information to read.</param>
    /// <returns>The identifier, or empty when it is not specified.</returns>
    procedure GetIdentifier(CompanyInformation: Record "Company Information"): Text

    /// <summary>
    /// Gets the identifier stored on the supplied customer record.
    /// </summary>
    /// <param name="Customer">The customer to read.</param>
    /// <returns>The identifier, or empty when it is not specified.</returns>
    procedure GetIdentifier(Customer: Record Customer): Text

    /// <summary>
    /// Gets the identifier stored on the supplied vendor record.
    /// </summary>
    /// <param name="Vendor">The vendor to read.</param>
    /// <returns>The identifier, or empty when it is not specified.</returns>
    procedure GetIdentifier(Vendor: Record Vendor): Text
}
