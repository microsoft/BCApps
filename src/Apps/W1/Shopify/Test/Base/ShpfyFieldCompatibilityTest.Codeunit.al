// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

#if not CLEAN30
namespace Microsoft.Integration.Shopify.Test;

using Microsoft.Integration.Shopify;
using System.TestLibraries.Upgrade;
using System.TestLibraries.Utilities;
using System.Upgrade;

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

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure UpgradeCopiesLegacyValuesAndRunsOnce()
    var
        Product: Record "Shpfy Product";
        FullProduct: Record "Shpfy Product";
        OrderHeader: Record "Shpfy Order Header";
        PartialOrderHeader: Record "Shpfy Order Header";
        UpgradeMgt: Codeunit "Shpfy Upgrade Mgt.";
        UpgradeTag: Codeunit "Upgrade Tag";
        ProductModifiedAt: DateTime;
        OrderModifiedAt: DateTime;
        FullType: Text;
        FullSellToName: Text;
    begin
        // [SCENARIO] Upgrade legacy data once, preserving full values and record audit timestamps.
        DeleteUpgradeTag(UpgradeMgt.GetProductTypeLengthUpgradeTag());
        DeleteUpgradeTag(UpgradeMgt.GetOrderNameLengthUpgradeTag());
        Product.Id := Any.IntegerInRange(100000000, 999999999);
        Product."Product Type" := 'Legacy product type';
        Product.Insert(false);
        FullProduct.Id := Product.Id + 1;
        FullType := Any.AlphabeticText(250);
        FullProduct."Product Type" := CopyStr(FullType, 1, MaxStrLen(FullProduct."Product Type"));
        FullProduct."Full Product Type" := CopyStr(FullType, 1, MaxStrLen(FullProduct."Full Product Type"));
        FullProduct.Insert(false);
        OrderHeader."Shopify Order Id" := Any.IntegerInRange(100000000, 999999999);
        OrderHeader."Sell-to Customer Name" := 'Legacy sell-to';
        OrderHeader."Bill-to Name" := 'Legacy bill-to';
        OrderHeader."Ship-to Name" := 'Legacy ship-to';
        OrderHeader.Insert(false);
        PartialOrderHeader."Shopify Order Id" := OrderHeader."Shopify Order Id" + 1;
        FullSellToName := Any.AlphabeticText(100);
        PartialOrderHeader."Sell-to Customer Full Name" := CopyStr(FullSellToName, 1, MaxStrLen(PartialOrderHeader."Sell-to Customer Full Name"));
        PartialOrderHeader."Sell-to Customer Name" := CopyStr(FullSellToName, 1, MaxStrLen(PartialOrderHeader."Sell-to Customer Name"));
        PartialOrderHeader."Bill-to Name" := 'Unmigrated bill-to';
        PartialOrderHeader."Ship-to Name" := 'Unmigrated ship-to';
        PartialOrderHeader.Insert(false);
        ProductModifiedAt := Product.SystemModifiedAt;
        OrderModifiedAt := OrderHeader.SystemModifiedAt;
        LibraryAssert.AreEqual('', Product."Full Product Type", 'The legacy product must require migration.');
        LibraryAssert.AreEqual('', OrderHeader."Sell-to Customer Full Name", 'The legacy order must require migration.');

        UpgradeMgt.ProductTypeLengthUpgrade();
        UpgradeMgt.OrderNameLengthUpgrade();

        Product.Get(Product.Id);
        AssertProductType(Product, 'Legacy product type');
        LibraryAssert.AreEqual(ProductModifiedAt, Product.SystemModifiedAt, 'The product upgrade must preserve its audit timestamp.');
        FullProduct.Get(FullProduct.Id);
        AssertProductType(FullProduct, FullType);
        OrderHeader.Get(OrderHeader."Shopify Order Id");
        AssertOrderNames(OrderHeader, 'Legacy sell-to', 'Legacy bill-to', 'Legacy ship-to');
        LibraryAssert.AreEqual(OrderModifiedAt, OrderHeader.SystemModifiedAt, 'The order upgrade must preserve its audit timestamp.');
        PartialOrderHeader.Get(PartialOrderHeader."Shopify Order Id");
        AssertOrderNames(PartialOrderHeader, FullSellToName, 'Unmigrated bill-to', 'Unmigrated ship-to');
        LibraryAssert.IsTrue(UpgradeTag.HasUpgradeTag(UpgradeMgt.GetProductTypeLengthUpgradeTag()), 'The product upgrade must record its tag.');
        LibraryAssert.IsTrue(UpgradeTag.HasUpgradeTag(UpgradeMgt.GetOrderNameLengthUpgradeTag()), 'The order upgrade must record its tag.');

        Product."Full Product Type" := '';
        Product.Modify(false);
        OrderHeader."Sell-to Customer Full Name" := '';
        OrderHeader."Bill-to Full Name" := '';
        OrderHeader."Ship-to Full Name" := '';
        OrderHeader.Modify(false);

        UpgradeMgt.ProductTypeLengthUpgrade();
        UpgradeMgt.OrderNameLengthUpgrade();

        Product.Get(Product.Id);
        LibraryAssert.AreEqual('', Product."Full Product Type", 'The product upgrade must not run twice.');
        OrderHeader.Get(OrderHeader."Shopify Order Id");
        LibraryAssert.AreEqual('', OrderHeader."Sell-to Customer Full Name", 'The order upgrade must not run twice.');
        LibraryAssert.AreEqual('', OrderHeader."Bill-to Full Name", 'The order upgrade must not run twice.');
        LibraryAssert.AreEqual('', OrderHeader."Ship-to Full Name", 'The order upgrade must not run twice.');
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

    local procedure DeleteUpgradeTag(Tag: Code[250])
    var
        UpgradeTag: Codeunit "Upgrade Tag";
        UpgradeTagLibrary: Codeunit "Upgrade Tag Library";
    begin
        if UpgradeTag.HasUpgradeTag(Tag) then
            UpgradeTagLibrary.DeleteUpgradeTag(Tag, CopyStr(CompanyName(), 1, 30));
    end;

}
#pragma warning restore AL0432
#endif
