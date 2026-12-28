// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Integration.Shopify.Test;

using Microsoft.Finance.GeneralLedger.Setup;
using Microsoft.Finance.VAT.Setup;
using Microsoft.Foundation.ExtendedText;
using Microsoft.Integration.Shopify;
using Microsoft.Inventory.Item;
using Microsoft.Inventory.Item.Attribute;
using Microsoft.Inventory.Item.Catalog;
using Microsoft.Pricing.PriceList;
using Microsoft.Purchases.Vendor;
using Microsoft.Sales.Customer;
using Microsoft.Sales.Pricing;
using System.TestLibraries.Utilities;

/// <summary>
/// Codeunit Shpfy Product Init Test (ID 139603).
/// </summary>
codeunit 139603 "Shpfy Product Init Test"
{
    var
        Any: Codeunit Any;
        LibraryPriceCalculation: Codeunit "Library - Price Calculation";
        LastItemNo: Code[20];

    internal procedure CreateGenProdPostingGroup(Code: Code[20]) GenProdPostingGroup: Record "Gen. Product Posting Group";
    begin
        GenProdPostingGroup.SetRange(Code);
        if not GenProdPostingGroup.Get(Code) then begin
            Clear(GenProdPostingGroup);
            GenProdPostingGroup.Code := Code;
            GenProdPostingGroup."Def. VAT Prod. Posting Group" := CreateVatProdPostingGroup(Code).Code;
            GenProdPostingGroup.Insert();
        end;
    end;

    internal procedure CreateVatProdPostingGroup(Code: Code[20]) VatProdPostingGroup: Record "VAT Product Posting Group"
    begin
        VatProdPostingGroup.SetRange(Code);
        if not VatProdPostingGroup.Get(Code) then begin
            Clear(VatProdPostingGroup);
            VatProdPostingGroup.Code := Code;
            VatProdPostingGroup.Insert();
        end;
    end;

    internal procedure CreateInventoryPostingGroup(Code: Code[20]) InventoryPostingGroup: Record "Inventory Posting Group"
    begin
        InventoryPostingGroup.SetRange(Code);
        if not InventoryPostingGroup.Get(Code) then begin
            Clear(InventoryPostingGroup);
            InventoryPostingGroup.Code := Code;
            InventoryPostingGroup.Insert();
        end;
    end;

    internal procedure CreateItem(): Record Item
    begin
        exit(CreateItem(false));
    end;

    internal procedure CreateItem(WithVariants: Boolean): Record Item
    var
        Shop: Record "Shpfy Shop";
        InitializeTest: Codeunit "Shpfy Initialize Test";
        ItemTemplateCode: Code[20];
    begin
        Shop := InitializeTest.CreateShop();
        ItemTemplateCode := Shop."Item Templ. Code";
        exit(CreateItem(ItemTemplateCode, Any.DecimalInRange(10, 100, 2), Any.DecimalInRange(100, 500, 2), WithVariants));
    end;

    internal procedure CreateItem(TemplateCode: code[20]; InitUnitCost: Decimal; InitPrice: Decimal): Record Item
    begin
        exit(CreateItem(TemplateCode, InitUnitCost, InitPrice, false));
    end;

    internal procedure CreateItem(TemplateCode: code[20]; InitUnitCost: Decimal; InitPrice: Decimal; WithVariants: Boolean) Item: Record Item
    var
        ItemTempl: Record "Item Templ.";
        ItemVendor: Record "Item Vendor";
        ItemReferenceMgt: Codeunit "Shpfy Item Reference Mgt.";
        ItemTemplMgt: Codeunit "Item Templ. Mgt.";
        Index: Integer;
    begin
        Any.SetDefaultSeed();
        Item.Init();
        Item."No." := CopyStr(Any.AlphabeticText(MaxStrLen(Item."No.")), 1, MaxStrLen(Item."No."));
        Item.Insert(true);
        ItemTempl.Get(TemplateCode);
        ItemTemplMgt.ApplyItemTemplate(Item, ItemTempl);
        Item.Validate("Price/Profit Calculation", Enum::"Item Price Profit Calculation"::"Profit=Price-Cost");
        Item.Validate("Unit Price", InitPrice);
        Item.Validate("Unit Cost", InitUnitCost);
        Item."Vendor No." := CopyStr(Any.AlphabeticText(MaxStrLen(Item."Vendor No.")), 1, MaxStrLen(Item."Vendor No."));
        Item."Vendor Item No." := CopyStr(Any.AlphabeticText(MaxStrLen(Item."Vendor Item No.")), 1, MaxStrLen(Item."Vendor Item No."));
        Item.Modify();
        ItemVendor.Init();
        ItemVendor."Item No." := Item."No.";
        ItemVendor."Vendor Item No." := Item."Vendor Item No.";
        ItemVendor.Insert();
        CreateExtendedText(Item);
        CreateItemAttributes(Item);
        ItemReferenceMgt.CreateItemBarCode(Item."No.", '', Item."Sales Unit of Measure", Any.AlphabeticText(10));
        if WithVariants then
            for Index := 1 to Any.IntegerInRange(1, 5) do
                CreateVariantForItem(Item);
    end;

    local procedure CreateVariantForItem(Item: Record Item)
    var
        ItemVariant: Record "Item Variant";
        ItemReferenceMgt: Codeunit "Shpfy Item Reference Mgt.";
    begin
        ItemVariant.Init();
        ItemVariant.Validate("Item No.", Item."No.");
        ItemVariant.Code := CopyStr(Any.AlphabeticText(MaxStrLen(ItemVariant.Code)), 1, MaxStrLen(ItemVariant.Code));
        ItemVariant.Description := CopyStr(Any.AlphanumericText(50), 1, MaxStrLen(ItemVariant.Description));
        ItemVariant.Insert();
        ItemReferenceMgt.CreateItemBarCode(Item."No.", ItemVariant.Code, Item."Sales Unit of Measure", Any.AlphabeticText(10));
        ItemReferenceMgt.CreateItemReference(Item."No.", ItemVariant.Code, Item."Sales Unit of Measure", "Item Reference Type"::Vendor, Item."Vendor No.", CopyStr(Any.AlphabeticText(10), 1, 50));
    end;

    local procedure CreateExtendedText(Item: Record Item)
    var
        ExtendedTextHeader: Record "Extended Text Header";
        LineNo: Integer;
    begin
        ExtendedTextHeader.Init();
        ExtendedTextHeader."Table Name" := "Extended Text Table Name"::Item;
        ExtendedTextHeader."No." := Item."No.";
        ExtendedTextHeader.Insert();
        for LineNo := 1 to Any.IntegerInRange(2, 5) do
            CreateExtendedTextLine(ExtendedTextHeader, LineNo * 10000);
    end;

    local procedure CreateExtendedTextLine(ExtendedTextHeader: Record "Extended Text Header"; LineNo: Integer)
    var
        ExtendedTextLine: Record "Extended Text Line";
    begin
        ExtendedTextLine.Init();
        ExtendedTextLine."Table Name" := ExtendedTextHeader."Table Name";
        ExtendedTextLine."No." := ExtendedTextHeader."No.";
        ExtendedTextLine."Language Code" := ExtendedTextHeader."Language Code";
        ExtendedTextLine."Text No." := ExtendedTextHeader."Text No.";
        ExtendedTextLine."Line No." := LineNo;
        ExtendedTextLine.Text := CopyStr(Any.AlphanumericText(Any.IntegerInRange(1, MaxStrLen(ExtendedTextLine.Text))), 1, MaxStrLen(ExtendedTextLine.Text));
        ExtendedTextLine.Insert();
    end;

    local procedure CreateItemAttributes(Item: Record Item)
    var
        ItemAttribute: Record "Item Attribute";
        ItemAttributeValueMapping: Record "Item Attribute Value Mapping";
        Index: Integer;
    begin
        for index := 1 to Any.IntegerInRange(1, 5) do begin
            ItemAttribute := CreateItemAttribute();

            ItemAttributeValueMapping.Init();
            ItemAttributeValueMapping."Table ID" := Database::Item;
            ItemAttributeValueMapping."No." := Item."No.";
            ItemAttributeValueMapping."Item Attribute ID" := ItemAttribute.ID;
            ItemAttributeValueMapping."Item Attribute Value ID" := CreateItemAttributeValueForItemAttribute(ItemAttribute).ID;
            ItemAttributeValueMapping.Insert();
        end;
    end;

    local procedure CreateItemAttribute() ItemAttribute: Record "Item Attribute"
    begin
        ItemAttribute.Init();
        ItemAttribute.Name := CopyStr(Any.AlphabeticText(20), 1, MaxStrLen(ItemAttribute.Name));
        ItemAttribute.Type := Any.IntegerInRange(0, 4);
        ItemAttribute.Insert();
    end;

    local procedure CreateItemAttributeValueForItemAttribute(ItemAttribute: Record "Item Attribute") ItemAttributeValue: Record "Item Attribute Value";
    begin
        ItemAttributeValue.Init();
        ItemAttributeValue."Attribute ID" := ItemAttribute.ID;
        case ItemAttribute.Type of
            ItemAttribute.Type::Text:
                ItemAttributeValue.Value := CopyStr(Any.AlphanumericText(50), 1, MaxStrLen(ItemAttributeValue.Value));
            ItemAttribute.Type::Integer,
            ItemAttribute.Type::Option:
                ItemAttributeValue."Numeric Value" := Any.IntegerInRange(0, 5);
            ItemAttribute.Type::Decimal:
                ItemAttributeValue."Numeric Value" := Any.DecimalInRange(0, 100, 2);
            ItemAttribute.Type::Date:
                ItemAttributeValue."Date Value" := Any.DateInRange(5);
        end;
        ItemAttributeValue.Insert();
    end;

    internal procedure CreateSalesPrice(Code: Code[10]; ItemNo: Code[20]; Price: Decimal)
    var
        CustomerPriceGroup: Record "Customer Price Group";
#pragma warning disable AL0432
        SalesPrice: Record "Sales Price";
#pragma warning restore AL0432
    begin
        if not CustomerPriceGroup.Get(Code) then begin
            CustomerPriceGroup.Init();
            CustomerPriceGroup.Code := Code;
            CustomerPriceGroup."Allow Line Disc." := true;
            CustomerPriceGroup.Insert();
        end;

        SalesPrice.Init();
        SalesPrice."Sales Type" := Enum::"Sales Price Type"::"All Customers";
        SalesPrice.Validate("Item No.", ItemNo);
        SalesPrice.Validate("Unit Price", Price);
        SalesPrice.Insert();
    end;

    internal procedure CreateSalesLineDiscount(Code: Code[10]; ItemNo: Code[20]; DiscountPerc: Decimal) CustDiscGrp: Record "Customer Discount Group"
    var
#pragma warning disable AL0432
        SalesLineDiscount: Record "Sales Line Discount";
#pragma warning restore AL0432
    begin
        if not CustDiscGrp.Get(Code) then begin
            CustDiscGrp.Init();
            CustDiscGrp.Code := Code;
            CustDiscGrp.Insert();
        end;

        SalesLineDiscount.Init();
        SalesLineDiscount.Type := Enum::"Sales Line Discount Type"::Item;
        SalesLineDiscount.Code := ItemNo;
        SalesLineDiscount."Sales Type" := SalesLineDiscount."Sales Type"::"Customer Disc. Group";
        SalesLineDiscount."Sales Code" := CustDiscGrp.Code;
        SalesLineDiscount.Validate("Line Discount %", DiscountPerc);
        SalesLineDiscount.Insert();
    end;

    internal procedure CreatePriceList(Code: Code[10]; ItemNo: Code[20]; Price: Decimal; DiscountPerc: Decimal) CustDiscGrp: Record "Customer Discount Group"
    var
        PriceListHeader: Record "Price List Header";
        PriceListLine: Record "Price List Line";
        CustomerPriceGroup: Record "Customer Price Group";
    begin
        if not CustomerPriceGroup.Get(Code) then begin
            CustomerPriceGroup.Init();
            CustomerPriceGroup.Code := Code;
            CustomerPriceGroup."Allow Line Disc." := true;
            CustomerPriceGroup.Insert();
        end;

        if not CustDiscGrp.Get(Code) then begin
            CustDiscGrp.Init();
            CustDiscGrp.Code := Code;
            CustDiscGrp.Insert();
        end;

        LibraryPriceCalculation.CreatePriceHeader(PriceListHeader, PriceListHeader."Price Type"::Sale, PriceListHeader."Source Type"::"Customer Disc. Group", CustDiscGrp.Code);

        PriceListLine.Init();
        PriceListLine.Validate("Price List Code", PriceListHeader.Code);
        PriceListLine.Validate("Asset Type", PriceListLine."Asset Type"::Item);
        PriceListLine.Validate("Asset No.", ItemNo);
        PriceListLine.Validate("Price Type", PriceListLine."Price Type"::Sale);
        PriceListLine.Validate("Amount Type", PriceListLine."Amount Type"::Discount);
        PriceListLine.Validate("Source Type", PriceListLine."Source Type"::"Customer Disc. Group");
        PriceListLine.Validate("Source No.", CustDiscGrp.Code);
        PriceListLine.Validate("Line Discount %", DiscountPerc);
        PriceListLine.Insert();

        PriceListHeader.Validate("Status", PriceListHeader.Status::Active);
        PriceListHeader.Modify();
    end;

    internal procedure CreateDatedAllCustPriceList(ItemNo: Code[20]; PriceUpToBoundary: Decimal; PriceFromBoundary: Decimal; BoundaryDate: Date)
    var
        PriceListHeader: Record "Price List Header";
        PriceListLine: Record "Price List Line";
    begin
        // Two dated "All Customers" price lines make the resolved price depend solely on the Work Date, which is what the caller varies.
        // Price lines (Amount Type = Price) set the sales line Unit Price directly, so the result does not rely on the item card price
        // surviving a discount-on-top-of-list-price path (that path resolves to 0 for an item that only has "All Customers" discount lines).
        LibraryPriceCalculation.CreatePriceHeader(PriceListHeader, PriceListHeader."Price Type"::Sale, PriceListHeader."Source Type"::"All Customers", '');
        // Allow each line to carry its own date range; otherwise the line dates must match the (empty) header dates.
        PriceListHeader.Validate("Allow Updating Defaults", true);
        PriceListHeader.Modify(true);

        // Price that applies up to and including the boundary date.
        PriceListLine.Init();
        PriceListLine.Validate("Price List Code", PriceListHeader.Code);
        PriceListLine.Validate("Asset Type", PriceListLine."Asset Type"::Item);
        PriceListLine.Validate("Asset No.", ItemNo);
        PriceListLine.Validate("Price Type", PriceListLine."Price Type"::Sale);
        PriceListLine.Validate("Amount Type", PriceListLine."Amount Type"::Price);
        PriceListLine.Validate("Source Type", PriceListLine."Source Type"::"All Customers");
        PriceListLine.Validate("Ending Date", BoundaryDate);
        PriceListLine.Validate("Unit Price", PriceUpToBoundary);
        PriceListLine.SetNextLineNo();
        PriceListLine.Status := PriceListLine.Status::Active;
        PriceListLine.Insert(true);

        // Price that applies from the day after the boundary date onwards.
        PriceListLine.Init();
        PriceListLine.Validate("Price List Code", PriceListHeader.Code);
        PriceListLine.Validate("Asset Type", PriceListLine."Asset Type"::Item);
        PriceListLine.Validate("Asset No.", ItemNo);
        PriceListLine.Validate("Price Type", PriceListLine."Price Type"::Sale);
        PriceListLine.Validate("Amount Type", PriceListLine."Amount Type"::Price);
        PriceListLine.Validate("Source Type", PriceListLine."Source Type"::"All Customers");
        PriceListLine.Validate("Starting Date", BoundaryDate + 1);
        PriceListLine.Validate("Unit Price", PriceFromBoundary);
        PriceListLine.SetNextLineNo();
        PriceListLine.Status := PriceListLine.Status::Active;
        PriceListLine.Insert(true);

        PriceListHeader.Validate(Status, PriceListHeader.Status::Active);
        PriceListHeader.Modify();
    end;

    internal procedure CreateAllCustomerPriceList(Code: Code[10]; ItemNo: Code[20]; Price: Decimal; DiscountPerc: Decimal)
    var
        PriceListLine: Record "Price List Line";
    begin
        PriceListLine.Init();
        PriceListLine."Asset Type" := PriceListLine."Asset Type"::Item;
        PriceListLine."Asset No." := ItemNo;
        PriceListLine."Product No." := ItemNo;
        PriceListLine."Price Type" := PriceListLine."Price Type"::Sale;
        PriceListLine."Amount Type" := PriceListLine."Amount Type"::Discount;
        PriceListLine."Source Type" := PriceListLine."Source Type"::"All Customers";
        PriceListLine.Validate("Line Discount %", DiscountPerc);
        PriceListLine.Insert();
    end;

    internal procedure CreateCustomerPriceList(Code: Code[10]; ItemNo: Code[20]; Price: Decimal; DiscountPerc: Decimal; Cust: Record "Customer")
    var
        PriceListLine: Record "Price List Line";
    begin
        PriceListLine.Init();
        PriceListLine."Asset Type" := PriceListLine."Asset Type"::Item;
        PriceListLine."Asset No." := ItemNo;
        PriceListLine."Product No." := ItemNo;
        PriceListLine."Price Type" := PriceListLine."Price Type"::Sale;
        PriceListLine."Amount Type" := PriceListLine."Amount Type"::Discount;
        PriceListLine."Source Type" := PriceListLine."Source Type"::Customer;
        PriceListLine."Source No." := Cust."No.";
        PriceListLine.Validate("Line Discount %", DiscountPerc);
        PriceListLine.Status := PriceListLine.Status::Active;
        PriceListLine.Insert();
    end;

    internal procedure CreateStandardProduct(Shop: Record "Shpfy Shop") ShopifyVariant: Record "Shpfy Variant"
    var
        ShopifyProduct: Record "Shpfy Product";
    begin
        ShopifyProduct := InitProduct(Shop);
        ShopifyProduct.Insert();

        exit(AddProductVariants(Shop, ShopifyProduct, 1));
    end;

    internal procedure CreateProductWithMultiVariants(Shop: Record "Shpfy Shop") ShopifyVariant: Record "Shpfy Variant"
    var
        ShopifyProduct: Record "Shpfy Product";
    begin
        ShopifyProduct := InitProduct(Shop);
        ShopifyProduct."Has Variants" := Shop."SKU Mapping" in [Enum::"Shpfy SKU Mapping"::"Item No. + Variant Code", Enum::"Shpfy SKU Mapping"::"Variant Code"];
        ShopifyProduct.Insert();
        Clear(LastItemNo);
        exit(AddProductVariants(Shop, ShopifyProduct, Any.IntegerInRange(2, 5)));
    end;

    internal procedure CreateProductWithVariantCode(Shop: Record "Shpfy Shop") ShopifyVariant: Record "Shpfy Variant"
    var
        ShopifyProduct: Record "Shpfy Product";
    begin
        ShopifyProduct := InitProduct(Shop);
        ShopifyProduct."Has Variants" := true;
        ShopifyProduct.Insert();

        exit(AddProductVariants(Shop, ShopifyProduct, 1));
    end;


    local procedure AddProductVariants(Shop: Record "Shpfy Shop"; ShopifyProduct: Record "Shpfy Product"; numberOfVariants: Integer) ShopifyVariant: Record "Shpfy Variant"
    var
        Index: Integer;
    begin
        for Index := 1 to numberOfVariants do begin
            clear(ShopifyVariant);
            ShopifyVariant."Shop Code" := Shop.Code;
            ShopifyVariant.Id := GetShopifyVariantId();
            ShopifyVariant."Product Id" := ShopifyProduct.Id;
            ShopifyVariant.Barcode := Format(Any.IntegerInRange(1111111, 9999999));
            ShopifyVariant."Unit Cost" := Any.DecimalInRange(10, 20, 2);
            ShopifyVariant.SKU := CreateSKUValue(Shop);
            if ShopifyProduct."Has Variants" then begin
                ShopifyVariant."Option 1 Name" := 'Test Option';
                ShopifyVariant."Option 1 Value" := CopyStr(Any.AlphabeticText(5), 1, MaxStrLen(ShopifyVariant."Option 1 Value"));
            end;
            ShopifyVariant.Insert();
        end;
        ShopifyVariant.SetRange("Product Id", ShopifyProduct.Id);
        ShopifyVariant.FindFirst();
    end;

    local procedure CreateSKUValue(Shop: Record "Shpfy Shop"): Text[50]
    begin
        case Shop."SKU Mapping" of
            "Shpfy SKU Mapping"::" ":
                exit('');
            "Shpfy SKU Mapping"::"Bar Code":
                exit(Format(Any.IntegerInRange(1111111, 9999999)));
            "Shpfy SKU Mapping"::"Item No.",
            "Shpfy SKU Mapping"::"Variant Code",
            "Shpfy SKU Mapping"::"Vendor Item No.":
                exit(CopyStr(Any.AlphabeticText(10), 1, 50));
            "Shpfy SKU Mapping"::"Item No. + Variant Code":
                begin
                    if LastItemNo = '' then
                        LastItemNo := CopyStr(Any.AlphabeticText(10).ToUpper(), 1, MaxStrLen(LastItemNo));
                    exit(LastItemNo + Shop."SKU Field Separator" + ANy.AlphabeticText(5).ToUpper());
                end;
        end;
    end;

    local procedure InitProduct(var Shop: Record "Shpfy Shop") ShopifyProduct: Record "Shpfy Product"
    var
        ItemCategory: Record "Item Category";
        Vendor: Record Vendor;
    begin
        Any.SetDefaultSeed();
        ShopifyProduct.Init();
        ShopifyProduct.Id := Any.IntegerInRange(10000, 99999);
        ShopifyProduct."Shop Code" := Shop.Code;
        ShopifyProduct.Title := CopyStr(Any.AlphabeticText(100), 1, MaxStrLen(ShopifyProduct.Title));
        if ItemCategory.FindFirst() then
            if ItemCategory.Description <> '' then
                ShopifyProduct.Validate("Full Product Type", CopyStr(ItemCategory.Description, 1, MaxStrLen(ShopifyProduct."Full Product Type")))
            else
                ShopifyProduct.Validate("Full Product Type", ItemCategory.Code);
        if Vendor.FindFirst() then
            ShopifyProduct.Vendor := Vendor.Name;
    end;

    internal procedure GetShopifyVariantId(): BigInteger
    var
        ShopifyVariant: Record "Shpfy Variant";
    begin
        if ShopifyVariant.FindLast() then
            exit(ShopifyVariant.Id + 1)
        else
            exit(10000);
    end;
}
