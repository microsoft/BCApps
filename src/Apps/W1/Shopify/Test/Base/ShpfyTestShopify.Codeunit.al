// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Integration.Shopify.Test;

using Microsoft.Integration.Shopify;
using Microsoft.Sales.History;
using System.Environment.Configuration;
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
        ApiExpiryNotificationCount: Integer;
        DismissApiExpiryNotifications: Boolean;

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
    [TransactionModel(TransactionModel::AutoRollback)]
    [HandlerFunctions('ApiExpiryNotificationHandler')]
    procedure UnitTestApiExpiryDismissalIsKeptForSameVersion()
    var
        Shop: Record "Shpfy Shop";
    begin
        // [SCENARIO] An update that keeps the API version does not reset its dismissal.
        // [GIVEN] The advance warning for an API version has been dismissed.
        InitializeApiExpiryNotifications();
        Shop.CheckApiVersionExpiryDate('2026-01', CreateDateTime(Today() + 15, 0T));
        LibraryAssert.AreEqual(1, ApiExpiryNotificationCount, 'The first warning must be shown.');

        // [WHEN] The same API version is checked again with a refreshed expiry date.
        Shop.CheckApiVersionExpiryDate('2026-01', CreateDateTime(Today() + 20, 0T));

        // [THEN] The warning remains dismissed.
        LibraryAssert.AreEqual(1, ApiExpiryNotificationCount, 'The same API version must remain dismissed.');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [HandlerFunctions('ApiExpiryNotificationHandler')]
    procedure UnitTestApiExpiryWarningReturnsForNewVersion()
    var
        Shop: Record "Shpfy Shop";
        MyNotifications: Record "My Notifications";
        ShopMgt: Codeunit "Shpfy Shop Mgt.";
        BlockedNotification: Notification;
    begin
        // [SCENARIO] A new API version resets only the advance warning's dismissal.
        // [GIVEN] The previous API warning and the separate blocked warning are dismissed.
        InitializeApiExpiryNotifications();
        BlockedNotification.Id := 'ab9b0be3-4755-4e72-bcbd-b0b19b453d10';
        ShopMgt.DisableBlockedNotification(BlockedNotification);
        Shop.CheckApiVersionExpiryDate('2026-01', CreateDateTime(Today() + 15, 0T));
        LibraryAssert.AreEqual(1, ApiExpiryNotificationCount, 'The previous API warning must be shown before dismissal.');

        // [WHEN] The newer API version enters its warning period.
        Shop.CheckApiVersionExpiryDate('2026-07', CreateDateTime(Today() + 15, 0T));

        // [THEN] Its warning is shown and can be dismissed independently.
        LibraryAssert.AreEqual(2, ApiExpiryNotificationCount, 'The new API version must show its own warning.');
        Shop.CheckApiVersionExpiryDate('2026-07', CreateDateTime(Today() + 20, 0T));
        LibraryAssert.AreEqual(2, ApiExpiryNotificationCount, 'Dismissing the new API version must persist.');
        LibraryAssert.IsFalse(MyNotifications.IsEnabled(BlockedNotification.Id), 'The blocked warning preference must not change.');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [HandlerFunctions('ApiExpiryNotificationHandler')]
    procedure UnitTestLegacyApiExpiryDismissalIsResetOnce()
    var
        Shop: Record "Shpfy Shop";
        ShopMgt: Codeunit "Shpfy Shop Mgt.";
        LegacyNotification: Notification;
    begin
        // [SCENARIO] An unversioned legacy dismissal is reset once.
        // [GIVEN] The warning was dismissed without recording an API version.
        InitializeApiExpiryNotifications();
        LegacyNotification.Id := '89b04070-dfda-435b-9e28-7370fd019d1b';
        ShopMgt.DisableExpirationNotification(LegacyNotification);

        // [WHEN] The current API version enters its warning period.
        Shop.CheckApiVersionExpiryDate('2026-07', CreateDateTime(Today() + 15, 0T));

        // [THEN] The warning reappears once and its new dismissal is preserved.
        LibraryAssert.AreEqual(1, ApiExpiryNotificationCount, 'A legacy dismissal must not hide the warning.');
        Shop.CheckApiVersionExpiryDate('2026-07', CreateDateTime(Today() + 20, 0T));
        LibraryAssert.AreEqual(1, ApiExpiryNotificationCount, 'The versioned dismissal must not be reset again.');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [HandlerFunctions('ApiExpiryNotificationHandler')]
    procedure UnitTestApiExpiryNotificationPreferenceCanBeRestored()
    var
        Shop: Record "Shpfy Shop";
        MyNotifications: Record "My Notifications";
        ExpirationNotificationId: Guid;
    begin
        // [SCENARIO] My Notifications still controls the current API version's warning.
        // [GIVEN] The warning for the current API version has been dismissed.
        InitializeApiExpiryNotifications();
        ExpirationNotificationId := '89b04070-dfda-435b-9e28-7370fd019d1b';
        Shop.CheckApiVersionExpiryDate('2026-07', CreateDateTime(Today() + 15, 0T));

        // [WHEN] The user re-enables the warning in My Notifications.
        MyNotifications.SetStatus(ExpirationNotificationId, true);
        DismissApiExpiryNotifications := false;
        Shop.CheckApiVersionExpiryDate('2026-07', CreateDateTime(Today() + 15, 0T));

        // [THEN] The warning reappears, and disabling it manually is also respected.
        LibraryAssert.AreEqual(2, ApiExpiryNotificationCount, 'Re-enabling the preference must restore the warning.');
        MyNotifications.SetStatus(ExpirationNotificationId, false);
        Shop.CheckApiVersionExpiryDate('2026-07', CreateDateTime(Today() + 15, 0T));
        LibraryAssert.AreEqual(2, ApiExpiryNotificationCount, 'The current API version must respect a manually disabled preference.');
    end;

    local procedure InitializeApiExpiryNotifications()
    var
        MyNotifications: Record "My Notifications";
    begin
        if MyNotifications.Get(UserId(), '89b04070-dfda-435b-9e28-7370fd019d1b') then
            MyNotifications.Delete();
        ApiExpiryNotificationCount := 0;
        DismissApiExpiryNotifications := true;
    end;

    [SendNotificationHandler]
    procedure ApiExpiryNotificationHandler(var Notification: Notification): Boolean
    var
        ShopMgt: Codeunit "Shpfy Shop Mgt.";
    begin
        ApiExpiryNotificationCount += 1;
        if DismissApiExpiryNotifications then
            ShopMgt.DisableExpirationNotification(Notification);
        exit(true);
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
