// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Integration.Shopify.Test;

using Microsoft.Integration.Shopify;
using Microsoft.Sales.Customer;
using System.TestLibraries.Utilities;

codeunit 139543 "Shpfy Company Metafields Test"
{
    Subtype = Test;
    TestType = IntegrationTest;
    TestPermissions = Disabled;
    TestHttpRequestPolicy = BlockOutboundRequests;

    var
        Shop: Record "Shpfy Shop";
        ShpfyCompany: Record "Shpfy Company";
        ShpfyInitializeTest: Codeunit "Shpfy Initialize Test";
        LibraryAssert: Codeunit "Library Assert";
        Any: Codeunit Any;
        OutboundHttpRequests: Codeunit "Library - Variable Storage";
        IsInitialized: Boolean;

    trigger OnRun()
    begin
        IsInitialized := false;
    end;

    [Test]
    procedure UnitTestGetMetafieldOwnerTypeFromCompanyMetafield()
    var
        ShpfyMetafield: Record "Shpfy Metafield";
        ShpfyMetafieldsHelper: Codeunit "Shpfy Metafields Helper";
        ShpfyMetafieldOwnerType: Enum "Shpfy Metafield Owner Type";
    begin
        // [SCENARIO] Get Metafield Owner Type from Company Metafield.

        // [GIVEN] Shopify Metafield created for Company.
        ShpfyMetafieldsHelper.CreateMetafield(ShpfyMetafield, Database::"Shpfy Company", Any.IntegerInRange(10000, 99999));

        // [WHEN] Invoke Metafield.GetOwnerType();
        ShpfyMetafieldOwnerType := ShpfyMetafield.GetOwnerType(Database::"Shpfy Company");

        // [THEN] ShpfyMetafieldOwnerType = Enum::"Shpfy Metafield Owner Type"::Company;
        LibraryAssert.AreEqual(ShpfyMetafieldOwnerType, Enum::"Shpfy Metafield Owner Type"::Company, 'Metafield Owner Type is different than Company');
    end;

    [Test]
    [HandlerFunctions('StoreApprovalFixtureHttpHandler')]
    procedure UnitTestGetMetafieldOwnerTableId()
    var
        ShpfyMetafield: Record "Shpfy Metafield";
        ShpfyMetafieldsHelper: Codeunit "Shpfy Metafields Helper";
        IMetafieldOwnerType: Interface "Shpfy IMetafield Owner Type";
        TableId: Integer;
    begin
        // [SCENARIO] Get Metafield Owner Values from Metafield Owner Company codeunit
        Initialize();

        // [GIVEN] Shopify Metafield created for Company.
        ShpfyMetafieldsHelper.CreateMetafield(ShpfyMetafield, Any.IntegerInRange(100000, 99999), Database::"Shpfy Company");
        // [GIVEN] IMetafieldOwnerType
        IMetafieldOwnerType := ShpfyMetafield.GetOwnerType(Database::"Shpfy Company");

        // [WHEN] Invoke IMetafieldOwnerType.GetTableId
        TableId := IMetafieldOwnerType.GetTableId();

        // [THEN] TableId = Database::"Shpfy Company";
        LibraryAssert.AreEqual(TableId, Database::"Shpfy Company", 'Table Id is different than Company');
    end;

    [Test]
    [HandlerFunctions('StoreApprovalFixtureHttpHandler')]
    procedure UnitTestImportCompanyMetafieldFromShopify()
    var
        ShpfyMetafield: Record "Shpfy Metafield";
        MetafieldAPI: Codeunit "Shpfy Metafield API";
        MetafieldId: BigInteger;
        Namespace: Text;
        MetafieldKey: Text;
        MetafieldValue: Text;
        JMetafields: JsonArray;
    begin
        // [SCENARIO] Import Metafield from Shopify to Business Central
        Initialize();

        // [GIVEN] Response Json with metafield
        JMetafields := CreateCompanyMetafieldsResponse(MetafieldId, Namespace, MetafieldKey, MetafieldValue);

        // [WHEN] Invoke MetafieldAPI.UpdateMetafieldsFromShopify
        MetafieldAPI.UpdateMetafieldsFromShopify(JMetafields, Database::"Shpfy Company", ShpfyCompany.Id);

        // [THEN] Metafield with MetafieldId, Namespace, MetafieldKey, MetafieldValue is imported to Business Central
        ShpfyMetafield.Reset();
        ShpfyMetafield.SetRange("Owner Id", ShpfyCompany.Id);
        ShpfyMetafield.SetRange("Parent Table No.", Database::"Shpfy Company");

        LibraryAssert.IsTrue(ShpfyMetafield.FindFirst(), 'Metafield is not imported to Business Central');

        LibraryAssert.AreEqual(ShpfyMetafield.Id, MetafieldId, 'Metafield Id is different than imported');
        LibraryAssert.AreEqual(ShpfyMetafield.Namespace, Namespace, 'Namespace is different than imported');
        LibraryAssert.AreEqual(ShpfyMetafield.Name, MetafieldKey, 'Metafield Key is different than imported');
        LibraryAssert.AreEqual(ShpfyMetafield.Value, MetafieldValue, 'Metafield Value is different than imported');
    end;

    [Test]
    [HandlerFunctions('StoreApprovalFixtureHttpHandler')]
    procedure UnitTestUpdateRemovedCompanyMetafieldFromShopify()
    var
        ShpfyMetafield: Record "Shpfy Metafield";
        MetafieldAPI: Codeunit "Shpfy Metafield API";
        ShpfyMetafieldsHelper: Codeunit "Shpfy Metafields Helper";
        MetafieldId: BigInteger;
        JMetafields: JsonArray;
    begin
        // [SCENARIO] Update Removed Metafield from Shopify to Business Central
        Initialize();

        // [GIVEN] Shopify Metafield created for Company.
        MetafieldId := ShpfyMetafieldsHelper.CreateMetafield(ShpfyMetafield, ShpfyCompany.Id, Database::"Shpfy Company");

        // [WHEN] Invoke MetafieldAPI.UpdateMetafieldsFromShopify with empty JMetafields
        MetafieldAPI.UpdateMetafieldsFromShopify(JMetafields, Database::"Shpfy Company", ShpfyCompany.Id);

        // [THEN] Metafield is removed from Business Central
        ShpfyMetafield.Reset();
        ShpfyMetafield.SetRange(Id, MetafieldId);
        ShpfyMetafield.SetRange("Owner Id", ShpfyCompany.Id);
        ShpfyMetafield.SetRange("Parent Table No.", Database::"Shpfy Company");
        LibraryAssert.IsTrue(ShpfyMetafield.IsEmpty(), 'Metafield is not removed from Business Central');
    end;

    [Test]
    [HandlerFunctions('StoreApprovalFixtureHttpHandler')]
    procedure UnitTestUpdateCompanyMetafieldFromShopify()
    var
        ShpfyMetafield: Record "Shpfy Metafield";
        ShpfyMetafieldsHelper: Codeunit "Shpfy Metafields Helper";
        MetafieldAPI: Codeunit "Shpfy Metafield API";
        MetafieldId: BigInteger;
        Namespace: Text[255];
        MetafieldKey: Text[64];
        MetafieldValue: Text[2048];
        JMetafields: JsonArray;
    begin
        // [SCENARIO] Update Metafield from Shopify to Business Central
        Initialize();

        // [GIVEN] Shopify Metafield with values created for Company.
        Namespace := CopyStr(Any.AlphabeticText(10), 1, MaxStrLen(Namespace));
        MetafieldKey := CopyStr(Any.AlphabeticText(10), 1, MaxStrLen(MetafieldKey));
        MetafieldValue := CopyStr(Any.AlphabeticText(10), 1, MaxStrLen(MetafieldValue));
        MetafieldId := ShpfyMetafieldsHelper.CreateMetafield(ShpfyMetafield, ShpfyCompany.Id, Database::"Shpfy Company", Namespace, MetafieldKey, MetafieldValue);
        // [GIVEN] Response Json with metafield updated value
        JMetafields := ShpfyMetafieldsHelper.CreateMetafieldsResult(MetafieldId, Namespace, 'COMPANY', MetafieldKey, Any.AlphabeticText(10));

        // [WHEN] Invoke MetafieldAPI.UpdateMetafieldsFromShopify
        MetafieldAPI.UpdateMetafieldsFromShopify(JMetafields, Database::"Shpfy Company", ShpfyCompany.Id);

        // [THEN] Metafield with MetafieldId, Namespace, MetafieldKey, MetafieldValue is updated in Business Central
        ShpfyMetafield.Reset();
        ShpfyMetafield.SetRange(Id, MetafieldId);
        ShpfyMetafield.SetRange("Owner Id", ShpfyCompany.Id);
        ShpfyMetafield.SetRange("Parent Table No.", Database::"Shpfy Company");
        LibraryAssert.IsTrue(ShpfyMetafield.FindFirst(), 'Metafield is not updated in Business Central');
        LibraryAssert.AreEqual(ShpfyMetafield.Id, MetafieldId, 'Metafield Id is different than updated');
        LibraryAssert.AreEqual(ShpfyMetafield.Namespace, Namespace, 'Namespace is different than updated');
        LibraryAssert.AreEqual(ShpfyMetafield.Name, MetafieldKey, 'Metafield Key is different than updated');
        LibraryAssert.AreNotEqual(ShpfyMetafield.Value, MetafieldValue, 'Metafield Value is different than updated');
    end;

    [Test]
    [HandlerFunctions('HttpSubmitHandler')]
    procedure UnitTestExportCompanyMetafieldToShopify()
    var
        Customer: Record Customer;
        Metafield: Record "Shpfy Metafield";
        ShopifyCompany: Record "Shpfy Company";
        MetafieldsHelper: Codeunit "Shpfy Metafields Helper";
        Namespace: Text[255];
        MetafieldKey: Text[64];
        MetafieldValue: Text[2048];
    begin
        // [SCENARIO] Export Metafield from Business Central to Shopify
        Initialize();

        // [GIVEN] Shop Can Update Shopify Companies = true
        Shop."Can Update Shopify Companies" := true;
        Shop.Modify(false);

        // [GIVEN] Customer
        Customer := ShpfyInitializeTest.GetDummyCustomer();

        // [GIVEN] Shopify Company , crea for Customer
        CreateShopifyCompany(ShopifyCompany, Shop."Shop Id", Shop.Code, Customer.SystemId);

        // [GIVEN] Shopify Company Location
        CreateShopifyCompanyLocation(ShopifyCompany);

        // [GIVEN] Shopify Metafield with values created for Company.
        Namespace := CopyStr(Any.AlphabeticText(10), 1, MaxStrLen(Namespace));
        MetafieldKey := CopyStr(Any.AlphabeticText(10), 1, MaxStrLen(MetafieldKey));
        MetafieldValue := CopyStr(Any.AlphabeticText(10), 1, MaxStrLen(MetafieldValue));
        MetafieldsHelper.CreateMetafield(Metafield, ShopifyCompany.Id, Database::"Shpfy Company", Namespace, MetafieldKey, MetafieldValue);

        // [GIVEN] Register Expected Outbound API Requests.
        OutboundHttpRequests.Clear();
        OutboundHttpRequests.Enqueue('ModifyCompany');
        OutboundHttpRequests.Enqueue('ModifyCompanyLocation');
        OutboundHttpRequests.Enqueue('GetCompanyMetafields');
        OutboundHttpRequests.Enqueue('CreateMetafields');

        // [WHEN] Invoke ExportCompany codeunit for company
        InvokeExportCompany(Customer);

        // [THEN] Export completes without error (metafield data was sent to Shopify).
    end;

    local procedure Initialize()
    var
        AccessToken: SecretText;
    begin
        Any.SetDefaultSeed();

        if IsInitialized then begin
            ShpfyInitializeTest.RefreshStoreApprovalFixture(Shop.GetStoreName());
            exit;
        end;
        IsInitialized := true;
        Shop := ShpfyInitializeTest.CreateShop();
        AccessToken := Any.AlphanumericText(20);
        ShpfyInitializeTest.RegisterAccessTokenForShop(Shop.GetStoreName(), AccessToken);
        CreateShopifyCompany(ShpfyCompany, Shop."Shop Id", Shop.Code, CreateGuid());

        Commit();
    end;

    local procedure CreateCompanyMetafieldsResponse(var MetafieldId: BigInteger; var Namespace: Text; var MetafieldKey: Text; var MetafieldValue: Text): JsonArray
    var
        ShpfyMetafieldsHelper: Codeunit "Shpfy Metafields Helper";
    begin
        MetafieldId := Any.IntegerInRange(100000, 999999);
        Namespace := Any.AlphabeticText(10);
        MetafieldKey := Any.AlphabeticText(10);
        MetafieldValue := Any.AlphabeticText(10);
        exit(ShpfyMetafieldsHelper.CreateMetafieldsResult(MetafieldId, Namespace, 'COMPANY', MetafieldKey, MetafieldValue));
    end;

    local procedure CreateShopifyCompany(var ShopifyCompany: Record "Shpfy Company"; ShopId: BigInteger; ShopCode: Code[20]; CustomerSystemId: Guid)
    begin
        ShopifyCompany.Init();
        ShopifyCompany.Id := Any.IntegerInRange(100000, 999999);
        ShopifyCompany."Shop Id" := ShopId;
        ShopifyCompany."Shop Code" := ShopCode;
        ShopifyCompany.Name := CopyStr(Any.AlphabeticText(10), 1, MaxStrLen(ShopifyCompany.Name));
        ShopifyCompany."Customer SystemId" := CustomerSystemId;
        ShopifyCompany.Insert(false);
    end;

    local procedure CreateShopifyCompanyLocation(ShopifyCompany: Record "Shpfy Company")
    var
        ShpfyCompanyLocation: Record "Shpfy Company Location";
    begin
        ShpfyCompanyLocation.Init();
        ShpfyCompanyLocation.Id := Any.IntegerInRange(100000, 999999);
        ShpfyCompanyLocation."Company SystemId" := ShopifyCompany.SystemId;
        ShpfyCompanyLocation.Insert(false);
    end;

    local procedure InvokeExportCompany(var Customer: Record Customer)
    var
        CompanyExport: Codeunit "Shpfy Company Export";
    begin
        Customer.SetRange("No.", Customer."No.");
        CompanyExport.SetShop(Shop.Code);
        CompanyExport.Run(Customer);
    end;

    [HttpClientHandler]
    internal procedure HttpSubmitHandler(Request: TestHttpRequestMessage; var Response: TestHttpResponseMessage): Boolean
    var
        Body: Text;
        ResponseKey: Text;
        ApprovalFixture: Codeunit "Shpfy Initialize Test";
    begin
        if ApprovalFixture.HandleStoreApprovalRequest(Request, Response) then
            exit(false);
        if not ShpfyInitializeTest.VerifyRequestUrl(Request.Path, Shop."Shopify URL") then
            exit(true);

        Body := '{}';
        ResponseKey := OutboundHttpRequests.DequeueText();

        case ResponseKey of
            'ModifyCompany':
                Response.Content.WriteFrom(Body);
            'ModifyCompanyLocation':
                Response.Content.WriteFrom(Body);
            'GetCompanyMetafields':
                Response.Content.WriteFrom(Body);
            'CreateMetafields':
                Response.Content.WriteFrom(Body);
        end;
        exit(false);
    end;

    [HttpClientHandler]
    internal procedure StoreApprovalFixtureHttpHandler(Request: TestHttpRequestMessage; var Response: TestHttpResponseMessage): Boolean
    var
        ApprovalFixture: Codeunit "Shpfy Initialize Test";
    begin
        exit(not ApprovalFixture.HandleStoreApprovalRequest(Request, Response));
    end;
}
