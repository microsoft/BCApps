// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Peppol.Test;

using Microsoft.Foundation.Company;
using Microsoft.Peppol;
using Microsoft.Purchases.Vendor;
using Microsoft.Sales.Customer;

codeunit 139239 "PEPPOL Identifier Tests"
{
    Subtype = Test;
    TestType = UnitTest;

    var
        Assert: Codeunit Assert;

    [Test]
    procedure GLNSchemeIdPreservesLeadingZeroes()
    var
        IdentifierScheme: Interface "Identifier Scheme";
    begin
        IdentifierScheme := Enum::"Peppol Identifier"::GLN;

        Assert.AreEqual('0088', IdentifierScheme.GetSchemeId(), 'The GLN scheme ID must include leading zeroes.');
    end;

    [Test]
    procedure GetCompanyIdentifierReturnsGLN()
    var
        TempCompanyInformation: Record "Company Information" temporary;
        IdentifierScheme: Interface "Identifier Scheme";
    begin
        TempCompanyInformation.GLN := '0123456789012';
        TempCompanyInformation."VAT Registration No." := 'VAT123456';
        IdentifierScheme := Enum::"Peppol Identifier"::GLN;

        Assert.AreEqual(
            TempCompanyInformation.GLN, IdentifierScheme.GetIdentifier(TempCompanyInformation),
            'The company identifier must be its GLN, including the leading zero.');
    end;

    [Test]
    procedure GetCustomerIdentifierReturnsGLN()
    var
        TempCustomer: Record Customer temporary;
        IdentifierScheme: Interface "Identifier Scheme";
    begin
        TempCustomer.GLN := '0123456789012';
        TempCustomer."VAT Registration No." := 'VAT123456';
        IdentifierScheme := Enum::"Peppol Identifier"::GLN;

        Assert.AreEqual(
            TempCustomer.GLN, IdentifierScheme.GetIdentifier(TempCustomer),
            'The customer identifier must be its GLN, including the leading zero.');
    end;

    [Test]
    procedure GetVendorIdentifierReturnsGLN()
    var
        TempVendor: Record Vendor temporary;
        IdentifierScheme: Interface "Identifier Scheme";
    begin
        TempVendor.GLN := '0123456789012';
        TempVendor."VAT Registration No." := 'VAT123456';
        IdentifierScheme := Enum::"Peppol Identifier"::GLN;

        Assert.AreEqual(
            TempVendor.GLN, IdentifierScheme.GetIdentifier(TempVendor),
            'The vendor identifier must be its GLN, including the leading zero.');
    end;

    [Test]
    procedure BlankGLNReturnsEmptyIdentifier()
    var
        TempCompanyInformation: Record "Company Information" temporary;
        TempCustomer: Record Customer temporary;
        TempVendor: Record Vendor temporary;
        IdentifierScheme: Interface "Identifier Scheme";
    begin
        TempCompanyInformation."VAT Registration No." := 'VAT123456';
        TempCustomer."VAT Registration No." := 'VAT123456';
        TempVendor."VAT Registration No." := 'VAT123456';
        IdentifierScheme := Enum::"Peppol Identifier"::GLN;

        Assert.AreEqual('', IdentifierScheme.GetIdentifier(TempCompanyInformation), 'A blank company GLN must return an empty identifier.');
        Assert.AreEqual('', IdentifierScheme.GetIdentifier(TempCustomer), 'A blank customer GLN must return an empty identifier.');
        Assert.AreEqual('', IdentifierScheme.GetIdentifier(TempVendor), 'A blank vendor GLN must return an empty identifier.');
    end;
}
