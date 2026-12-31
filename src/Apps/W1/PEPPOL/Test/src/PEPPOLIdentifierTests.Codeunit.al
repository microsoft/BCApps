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
// [FEATURE] [PEPPOL] [Party Identifiers]
{
    Subtype = Test;
    TestType = UnitTest;

    var
        Assert: Codeunit Assert;

    [Test]
    procedure GLNSchemeIdPreservesLeadingZeroes()
    var
        IdentifierScheme: Interface "Identifier Scheme";
        SchemeId: Text;
    begin
        // [SCENARIO] The GLN scheme code retains the leading zeroes required by PEPPOL.
        // [GIVEN] The GLN identifier scheme.
        IdentifierScheme := Enum::"Peppol Identifier"::GLN;

        // [WHEN] The scheme code is requested.
        SchemeId := IdentifierScheme.GetSchemeId();

        // [THEN] The code is 0088, including both leading zeroes.
        Assert.AreEqual('0088', SchemeId, 'The GLN scheme ID must include leading zeroes.');
    end;

    [Test]
    procedure GetCompanyIdentifierReturnsGLN()
    var
        TempCompanyInformation: Record "Company Information" temporary;
        IdentifierScheme: Interface "Identifier Scheme";
        Identifier: Text;
    begin
        // [SCENARIO] The company GLN is used unchanged instead of its VAT registration number.
        // [GIVEN] A company with a leading-zero GLN and a different VAT registration number.
        TempCompanyInformation.GLN := '0123456789012';
        TempCompanyInformation."VAT Registration No." := 'VAT123456';
        IdentifierScheme := Enum::"Peppol Identifier"::GLN;

        // [WHEN] The company identifier is requested using the GLN scheme.
        Identifier := IdentifierScheme.GetIdentifier(TempCompanyInformation);

        // [THEN] The company GLN is returned with its leading zero.
        Assert.AreEqual(
            TempCompanyInformation.GLN, Identifier,
            'The company identifier must be its GLN, including the leading zero.');
    end;

    [Test]
    procedure GetCustomerIdentifierReturnsGLN()
    var
        TempCustomer: Record Customer temporary;
        IdentifierScheme: Interface "Identifier Scheme";
        Identifier: Text;
    begin
        // [SCENARIO] The customer GLN is used unchanged instead of its VAT registration number.
        // [GIVEN] A customer with a leading-zero GLN and a different VAT registration number.
        TempCustomer.GLN := '0123456789012';
        TempCustomer."VAT Registration No." := 'VAT123456';
        IdentifierScheme := Enum::"Peppol Identifier"::GLN;

        // [WHEN] The customer identifier is requested using the GLN scheme.
        Identifier := IdentifierScheme.GetIdentifier(TempCustomer);

        // [THEN] The customer GLN is returned with its leading zero.
        Assert.AreEqual(
            TempCustomer.GLN, Identifier,
            'The customer identifier must be its GLN, including the leading zero.');
    end;

    [Test]
    procedure GetVendorIdentifierReturnsGLN()
    var
        TempVendor: Record Vendor temporary;
        IdentifierScheme: Interface "Identifier Scheme";
        Identifier: Text;
    begin
        // [SCENARIO] The vendor GLN is used unchanged instead of its VAT registration number.
        // [GIVEN] A vendor with a leading-zero GLN and a different VAT registration number.
        TempVendor.GLN := '0123456789012';
        TempVendor."VAT Registration No." := 'VAT123456';
        IdentifierScheme := Enum::"Peppol Identifier"::GLN;

        // [WHEN] The vendor identifier is requested using the GLN scheme.
        Identifier := IdentifierScheme.GetIdentifier(TempVendor);

        // [THEN] The vendor GLN is returned with its leading zero.
        Assert.AreEqual(
            TempVendor.GLN, Identifier,
            'The vendor identifier must be its GLN, including the leading zero.');
    end;

    [Test]
    procedure BlankGLNReturnsEmptyIdentifier()
    var
        TempCompanyInformation: Record "Company Information" temporary;
        TempCustomer: Record Customer temporary;
        TempVendor: Record Vendor temporary;
        IdentifierScheme: Interface "Identifier Scheme";
        CompanyIdentifier: Text;
        CustomerIdentifier: Text;
        VendorIdentifier: Text;
    begin
        // [SCENARIO] A missing GLN does not fall back to a party's VAT registration number.
        // [GIVEN] A company, customer, and vendor with VAT registration numbers but no GLNs.
        TempCompanyInformation."VAT Registration No." := 'VAT123456';
        TempCustomer."VAT Registration No." := 'VAT123456';
        TempVendor."VAT Registration No." := 'VAT123456';
        IdentifierScheme := Enum::"Peppol Identifier"::GLN;

        // [WHEN] Their identifiers are requested using the GLN scheme.
        CompanyIdentifier := IdentifierScheme.GetIdentifier(TempCompanyInformation);
        CustomerIdentifier := IdentifierScheme.GetIdentifier(TempCustomer);
        VendorIdentifier := IdentifierScheme.GetIdentifier(TempVendor);

        // [THEN] All identifiers are empty rather than using VAT registration numbers.
        Assert.AreEqual('', CompanyIdentifier, 'A blank company GLN must return an empty identifier.');
        Assert.AreEqual('', CustomerIdentifier, 'A blank customer GLN must return an empty identifier.');
        Assert.AreEqual('', VendorIdentifier, 'A blank vendor GLN must return an empty identifier.');
    end;
}
