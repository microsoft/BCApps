// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Peppol;

using Microsoft.Foundation.Company;
using Microsoft.Purchases.Vendor;
using Microsoft.Sales.Customer;

codeunit 37225 "PEPPOL GLN Scheme Identifier" implements "Identifier Scheme"
{
    Access = Internal;
    InherentEntitlements = X;
    InherentPermissions = X;

    procedure GetSchemeId(): Text
    begin
        exit('0088');
    end;

    procedure GetIdentifier(CompanyInformation: Record "Company Information"): Text
    begin
        exit(CompanyInformation.GLN);
    end;

    procedure GetIdentifier(Customer: Record Customer): Text
    begin
        exit(Customer.GLN);
    end;

    procedure GetIdentifier(Vendor: Record Vendor): Text
    begin
        exit(Vendor.GLN);
    end;
}
