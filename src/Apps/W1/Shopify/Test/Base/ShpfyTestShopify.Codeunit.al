// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Integration.Shopify.Test;

using Microsoft.Integration.Shopify;
using Microsoft.Sales.History;
using System.Test.Library;
using System.TestLibraries.Azure.KeyVault;
using System.TestLibraries.Environment;
using System.TestLibraries.Utilities;

codeunit 139563 "Shpfy Test Shopify"
{
    Subtype = Test;
    TestType = IntegrationTest;
    TestPermissions = Disabled;
    TestHttpRequestPolicy = BlockOutboundRequests;

    var
        LibraryAssert: Codeunit "Library Assert";
        CommunicationMgt: Codeunit "Shpfy Communication Mgt.";
        InitializeTest: Codeunit "Shpfy Initialize Test";
        EnvironmentInfoTestLibrary: Codeunit "Environment Info Test Library";

    [Test]
    procedure UnitTestConfigureShop()
    var
        Shop: Record "Shpfy Shop";
        ShopMissingUrlErr: Label 'The Shop is missing the Shopify URL.';
    begin
        // [SCENARIO] A random Shop is created and assignd to the codeunit "Shpfy Communication Mgt."
        // [WHEN] The Shop is created.
        Shop := InitializeTest.CreateShop();
        // [THEN] The Shop must have a code.
        LibraryAssert.RecordIsNotEmpty(Shop);
        // [THEN] The Shop must have a Shopify URL.
        LibraryAssert.IsFalse(Shop."Shopify URL" = '', ShopMissingUrlErr);
        // [THEN] The Shop record in the codeunit "Shpfy Communication Mgt." must be equal to the retrieved Shop.
        LibraryAssert.AreEqual(Shop.SystemId, CommunicationMgt.GetShopRecord().SystemId, '');
    end;

    [Test]
    procedure UnitTestBlockOutOfSupportAPI()
    var
        Shop: Record "Shpfy Shop";
    begin
        // [SCENARIO] If a version is out of support then the API must be blocked.
        // [WHEN] The Shop is created.
        Shop := InitializeTest.CreateShop();
        SetupKeyVaultExpiryDate(CommunicationMgt.GetApiVersion());
        EnvironmentInfoTestLibrary.SetTestabilitySoftwareAsAService(true);

        // [THEN] Test connection action should fail when invoked to call Shopify API.
        asserterror Shop.TestConnection();
        LibraryAssert.ExpectedError('The Shopify Admin API used by your current Shopify connector is no longer supported. To continue using the Shopify connector, please upgrade the Shopify connector and your Business Central environment.');
    end;

    [Test]
    procedure UnitTestCorrectShopUrl()
    var
        Shop: Record "Shpfy Shop";
    begin
        // [SCENARIO] If a shop URL from admin center it is corrected to have the correct format
        // [WHEN] The Shop is created and admin center URL is validated.
        Shop.Code := 'test-shop';
        Shop.Validate("Shopify URL", 'admin.shopify.com/store/test-shop/products?selectedView=all');

        // [THEN] The Shop URL must be corrected to have the correct format.
        LibraryAssert.AreEqual('https://test-shop.myshopify.com', Shop."Shopify URL", 'The Shopify URL should be in the correct format.');
    end;

    [Test]
    procedure ActivitiesWithoutShopDoNotCreateCue()
    var
        Cue: Record "Shpfy Cue";
        Shop: Record "Shpfy Shop";
        Activities: TestPage "Shpfy Activities";
    begin
        Shop.DeleteAll();
        Cue.DeleteAll();

        Activities.OpenView();
        LibraryAssert.IsFalse(Activities.First(), 'Activities should not load a cue when no Shopify shop exists.');
        Activities.Close();

        LibraryAssert.RecordIsEmpty(Cue);
    end;

    [Test]
    procedure ActivitiesWithoutShopDoNotLoadExistingCue()
    var
        Cue: Record "Shpfy Cue";
        Shop: Record "Shpfy Shop";
        Activities: TestPage "Shpfy Activities";
    begin
        Shop.DeleteAll();
        Cue.DeleteAll();
        Cue.Init();
        Cue.Insert();

        Activities.OpenView();
        LibraryAssert.IsFalse(Activities.First(), 'An existing cue should not load when no Shopify shop exists.');
        Activities.Close();
    end;

    [Test]
    procedure ActivitiesWithDisabledShopShowShipmentCues()
    var
        Cue: Record "Shpfy Cue";
        Shop: Record "Shpfy Shop";
        Activities: TestPage "Shpfy Activities";
        UnprocessedShipments: Integer;
        ShipmentErrors: Integer;
    begin
        Shop.DeleteAll();
        Shop.Code := 'ACTIVITIES';
        Shop.Enabled := false;
        Shop.Insert();
        Cue.DeleteAll();
        Cue.Init();
        Cue.Insert();
        Cue.CalcFields("Unprocessed Shipments", "Shipment Errors");
        UnprocessedShipments := Cue."Unprocessed Shipments";
        ShipmentErrors := Cue."Shipment Errors";
        CreateSalesShipment(1, 0);
        CreateSalesShipment(1, -1);

        Activities.OpenView();
        LibraryAssert.IsTrue(Activities.First(), 'Activities should load for a configured Shopify shop, even when disabled.');
        Activities.UnprocessedShipment.AssertEquals(UnprocessedShipments + 1);
        Activities.ShipmentErrors.AssertEquals(ShipmentErrors + 1);
        Activities.Close();
    end;

    local procedure CreateSalesShipment(OrderId: BigInteger; FulfillmentId: BigInteger)
    var
        SalesShipmentHeader: Record "Sales Shipment Header";
    begin
        SalesShipmentHeader."No." := CopyStr(Format(CreateGuid()), 1, MaxStrLen(SalesShipmentHeader."No."));
        SalesShipmentHeader."Shpfy Order Id" := OrderId;
        SalesShipmentHeader."Shpfy Fulfillment Id" := FulfillmentId;
        SalesShipmentHeader.Insert();
    end;

    local procedure SetupKeyVaultExpiryDate(ApiVersion: Text)
    var
        AzureKeyVaultTestLibrary: Codeunit "Azure Key Vault Test Library";
        MockAzureKeyvaultSecretProvider: DotNet MockAzureKeyVaultSecretProvider;
    begin
        MockAzureKeyvaultSecretProvider := MockAzureKeyvaultSecretProvider.MockAzureKeyVaultSecretProvider();
        MockAzureKeyvaultSecretProvider.AddSecretMapping('ShopifyApiVersionExpiryDate', '{"' + ApiVersion + '": "' + Format(CurrentDateTime().Date().Year, 0, 9) + '-' + Format(CurrentDateTime().Date().Month, 0, 9) + '-' + Format(CurrentDateTime().Date().Day, 0, 9) + '"}');
        AzureKeyVaultTestLibrary.SetAzureKeyVaultSecretProvider(MockAzureKeyvaultSecretProvider);
    end;
}
