// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

#if not CLEAN30
namespace Microsoft.Integration.Shopify.Test;

using Microsoft.Integration.Shopify;
using System.TestLibraries.Utilities;

#pragma warning disable AL0432
codeunit 139416 "Shpfy Field Compatibility Test"
{
    Subtype = Test;
    TestType = IntegrationTest;
    TestPermissions = Disabled;
    TestHttpRequestPolicy = BlockOutboundRequests;

    var
        LibraryAssert: Codeunit "Library Assert";
        Any: Codeunit Any;

    [Test]
    procedure ProductTypeValidationSynchronizesBothFields()
    var
        Product: Record "Shpfy Product";
        FullType: Text;
    begin
        // [SCENARIO] Validation synchronizes both fields without truncating the full value on legacy revalidation.
        FullType := Any.AlphabeticText(250);
        Product.Validate("Full Product Type", CopyStr(FullType, 1, MaxStrLen(Product."Full Product Type")));
        AssertProductType(Product, FullType);

        Product.Validate("Product Type", Product."Product Type");
        AssertProductType(Product, FullType);

        Product.Validate("Product Type", 'Legacy type');
        AssertProductType(Product, 'Legacy type');

        Product.Validate("Full Product Type", '');
        AssertProductType(Product, '');
        Product.Validate("Full Product Type", CopyStr(FullType, 1, MaxStrLen(Product."Full Product Type")));
        Product.Validate("Product Type", '');
        AssertProductType(Product, '');
    end;

    [Test]
    procedure OrderNameValidationSynchronizesBothFields()
    var
        OrderHeader: Record "Shpfy Order Header";
        FullBillToName: Text;
        FullShipToName: Text;
    begin
        // [SCENARIO] Address-name validation synchronizes full names and their legacy copies.
        FullBillToName := Any.AlphabeticText(100);
        FullShipToName := Any.AlphabeticText(100);
        OrderHeader.Validate("Bill-to Full Name", CopyStr(FullBillToName, 1, MaxStrLen(OrderHeader."Bill-to Full Name")));
        OrderHeader.Validate("Ship-to Full Name", CopyStr(FullShipToName, 1, MaxStrLen(OrderHeader."Ship-to Full Name")));
        AssertOrderNames(OrderHeader, '', FullBillToName, FullShipToName);

        OrderHeader.Validate("Bill-to Name", OrderHeader."Bill-to Name");
        OrderHeader.Validate("Ship-to Name", OrderHeader."Ship-to Name");
        AssertOrderNames(OrderHeader, '', FullBillToName, FullShipToName);

        OrderHeader.Validate("Bill-to Name", 'Legacy bill-to');
        OrderHeader.Validate("Ship-to Name", 'Legacy ship-to');
        AssertOrderNames(OrderHeader, '', 'Legacy bill-to', 'Legacy ship-to');

        OrderHeader.Validate("Bill-to Full Name", '');
        OrderHeader.Validate("Ship-to Name", '');
        AssertOrderNames(OrderHeader, '', '', '');
    end;

    local procedure AssertProductType(Product: Record "Shpfy Product"; ExpectedType: Text)
    begin
        LibraryAssert.AreEqual(ExpectedType, Product."Full Product Type", 'The full product type must retain the complete value.');
        LibraryAssert.AreEqual(CopyStr(ExpectedType, 1, 50), Product."Product Type", 'The obsolete product type must retain its 50-character value.');
    end;

    local procedure AssertOrderNames(OrderHeader: Record "Shpfy Order Header"; SellToName: Text; BillToName: Text; ShipToName: Text)
    begin
        LibraryAssert.AreEqual(SellToName, OrderHeader."Sell-to Customer Full Name", 'Full sell-to name');
        LibraryAssert.AreEqual(BillToName, OrderHeader."Bill-to Full Name", 'Full bill-to name');
        LibraryAssert.AreEqual(ShipToName, OrderHeader."Ship-to Full Name", 'Full ship-to name');
        LibraryAssert.AreEqual(CopyStr(SellToName, 1, 50), OrderHeader."Sell-to Customer Name", 'Legacy sell-to name');
        LibraryAssert.AreEqual(CopyStr(BillToName, 1, 50), OrderHeader."Bill-to Name", 'Legacy bill-to name');
        LibraryAssert.AreEqual(CopyStr(ShipToName, 1, 50), OrderHeader."Ship-to Name", 'Legacy ship-to name');
    end;

}
#pragma warning restore AL0432
#endif
