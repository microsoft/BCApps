// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Integration.Shopify;

using System.Apps;
using System.Environment;
using System.Environment.Configuration;
using System.Feedback;

codeunit 30211 "Shpfy Shop Mgt."
{
    var
        BelgianCountryCodeTok: Label 'BE', Locked = true;
        BelgianLocalizationAppIdTok: Label 'c2d93c78-f87a-4b0e-b71f-570f578d78de', Locked = true;
        InstallActionLbl: Label 'Install';
        DontShowThisAgainLbl: Label 'Don''t show this again.';
        DontRemindForApiVersionLbl: Label 'Don''t remind me again for this API version';
        ExpirationNotificationMsg: Label 'The Shopify Admin API used by your current Shopify connector will go out of support on %1. Please upgrade your Business Central environment.', Comment = '%1 - expiry date';
        ExpirationNotificationApiVersionKeyTok: Label 'ExpirationNotificationApiVersion', Locked = true;
        BlockedNotificationMsg: Label 'The Shopify Admin API used by your current Shopify connector is no longer supported. To continue using the Shopify connector, please upgrade your Business Central environment.';
        ExpirationNotificationNameTok: Label 'Notify user of Shopify connector going out of support.';
        ExpirationNotificationDescTok: Label 'Show a notification informing the user that Shopify connector going out of support.';
        BlockedNotificationNameTok: Label 'Notify user of Shopify connector is out of support.';
        BlockedNotificationDescTok: Label 'Show a notification informing the user that Shopify connector is out of support.';
        NoItemNotificationNameTok: Label 'Notify user of Shopify connector has no items.';
        NoItemNotificationDescTok: Label 'Show a notification informing the user that Shopify connector has no items.';
        BelgianLocalizationNotificationMsg: Label 'Belgian customers use the Enterprise No. as their tax registration identifier. Install the Shopify Connector BE extension to synchronize Belgian companies and customers.';
        BelgianLocalizationNotificationNameTok: Label 'Notify user to install the Shopify Connector BE extension.';
        BelgianLocalizationNotificationDescTok: Label 'Show a notification informing the user that the Shopify Connector BE extension is required for Belgian localizations.';
        NorthAmericaLocalizationNotificationMsg: Label 'Install the Shopify Connector NA extension to enable North America-specific features, including AI-assisted matching of Shopify tax lines to Business Central tax jurisdictions.';
        NorthAmericaLocalizationNotificationNameTok: Label 'Notify user to install the Shopify Connector NA extension.';
        NorthAmericaLocalizationNotificationDescTok: Label 'Show a notification informing the user that the Shopify Connector NA extension provides North America-specific features.';
        UnitedStatesCountryCodeTok: Label 'US', Locked = true;
        NorthAmericaLocalizationAppIdTok: Label 'a1b2c3d4-e5f6-47a8-9b0c-1d2e3f4a5b6c', Locked = true;

    internal procedure IsEnabled(): Boolean
    var
        Shop: Record "Shpfy Shop";
    begin
        if not Shop.ReadPermission() then
            exit(false);

        Shop.SetRange(Enabled, true);
        exit(not Shop.IsEmpty());
    end;

    internal procedure SendExpirationNotification(ApiVersion: Text; ExpiryDate: Date)
    var
        MyNotifications: Record "My Notifications";
        ExpirationNotification: Notification;
        PreviousApiVersion: Text;
    begin
        if MyNotifications.WritePermission() then
            if not IsolatedStorage.Get(ExpirationNotificationApiVersionKeyTok, DataScope::CompanyAndUser, PreviousApiVersion) or (PreviousApiVersion <> ApiVersion) then begin
                MyNotifications.SetStatus(GetExpirationNotificationId(), true);
                IsolatedStorage.Set(ExpirationNotificationApiVersionKeyTok, ApiVersion, DataScope::CompanyAndUser);
            end;

        if MyNotifications.IsEnabled(GetExpirationNotificationId()) then begin
            ExpirationNotification.Id := GetExpirationNotificationId();
            ExpirationNotification.Message := StrSubstNo(ExpirationNotificationMsg, Format(ExpiryDate));
            ExpirationNotification.Scope := NotificationScope::LocalScope;
            ExpirationNotification.SetData('ApiVersion', ApiVersion);
            ExpirationNotification.AddAction(DontRemindForApiVersionLbl, Codeunit::"Shpfy Shop Mgt.", 'DisableExpirationNotification');
            ExpirationNotification.Send();
        end;
    end;

    internal procedure SendBlockedNotification()
    var
        MyNotifications: Record "My Notifications";
        BlockedNotification: Notification;
    begin
        if MyNotifications.IsEnabled(GetBlockedNotificationId()) then begin
            BlockedNotification.Id := GetBlockedNotificationId();
            BlockedNotification.Message := BlockedNotificationMsg;
            BlockedNotification.Scope := NotificationScope::LocalScope;
            BlockedNotification.AddAction(DontShowThisAgainLbl, Codeunit::"Shpfy Shop Mgt.", 'DisableBlockedNotification');
            BlockedNotification.Send();
        end;
    end;

    local procedure GetExpirationNotificationId(): Guid
    begin
        exit('89b04070-dfda-435b-9e28-7370fd019d1b');
    end;

    local procedure GetBlockedNotificationId(): Guid
    begin
        exit('ab9b0be3-4755-4e72-bcbd-b0b19b453d10');
    end;

    internal procedure GetNoItemNotificationId(): Guid
    begin
        exit('f1e3f868-2c4c-4b0b-bdca-4e305a8a9154');
    end;

    procedure DisableExpirationNotification(Notification: Notification)
    var
        MyNotifications: Record "My Notifications";
    begin
        if MyNotifications.WritePermission() then begin
            if not MyNotifications.Disable(GetExpirationNotificationId()) then
                MyNotifications.InsertDefault(GetExpirationNotificationId(), ExpirationNotificationNameTok, ExpirationNotificationDescTok, false);

            if Notification.HasData('ApiVersion') then
                IsolatedStorage.Set(ExpirationNotificationApiVersionKeyTok, Notification.GetData('ApiVersion'), DataScope::CompanyAndUser)
            else
                if IsolatedStorage.Contains(ExpirationNotificationApiVersionKeyTok, DataScope::CompanyAndUser) then
                    IsolatedStorage.Delete(ExpirationNotificationApiVersionKeyTok, DataScope::CompanyAndUser);
        end;
    end;

    procedure DisableBlockedNotification(Notification: Notification)
    var
        MyNotifications: Record "My Notifications";
    begin
        if MyNotifications.WritePermission() then
            if not MyNotifications.Disable(GetBlockedNotificationId()) then
                MyNotifications.InsertDefault(GetBlockedNotificationId(), BlockedNotificationNameTok, BlockedNotificationDescTok, false);
    end;

    internal procedure RequestFeedback()
    var
        Feedback: Codeunit "Microsoft User Feedback";
    begin
        Feedback.RequestFeedback('Shopify Connector', 'ShopifyConnector', 'Shopify Connector');
    end;

    procedure DisableNoItemNotification(Notification: Notification)
    var
        MyNotifications: Record "My Notifications";
    begin
        if MyNotifications.WritePermission() then
            if not MyNotifications.Disable(GetNoItemNotificationId()) then
                MyNotifications.InsertDefault(GetNoItemNotificationId(), NoItemNotificationNameTok, NoItemNotificationDescTok, false);
    end;

    internal procedure SendBelgianLocalizationNotification()
    var
        MyNotifications: Record "My Notifications";
        EnvironmentInformation: Codeunit "Environment Information";
        BelgianLocalizationNotification: Notification;
        IsInstalled: Boolean;
    begin
        if EnvironmentInformation.GetApplicationFamily() <> BelgianCountryCodeTok then
            exit;

        if not TryIsBelgianLocalizationInstalled(IsInstalled) then
            exit;

        if IsInstalled then
            exit;

        if not MyNotifications.IsEnabled(GetBelgianLocalizationNotificationId()) then
            exit;

        BelgianLocalizationNotification.Id := GetBelgianLocalizationNotificationId();
        BelgianLocalizationNotification.Message := BelgianLocalizationNotificationMsg;
        BelgianLocalizationNotification.Scope := NotificationScope::LocalScope;
        BelgianLocalizationNotification.AddAction(InstallActionLbl, Codeunit::"Shpfy Shop Mgt.", 'InstallBelgianLocalization');
        BelgianLocalizationNotification.AddAction(DontShowThisAgainLbl, Codeunit::"Shpfy Shop Mgt.", 'DisableBelgianLocalizationNotification');
        BelgianLocalizationNotification.Send();
    end;

    [TryFunction]
    local procedure TryIsBelgianLocalizationInstalled(var IsInstalled: Boolean)
    var
        ExtensionManagement: Codeunit "Extension Management";
    begin
        IsInstalled := ExtensionManagement.IsInstalledByAppId(GetBelgianLocalizationAppId());
    end;

    procedure InstallBelgianLocalization(Notification: Notification)
    var
        ExtensionManagement: Codeunit "Extension Management";
    begin
        ExtensionManagement.InstallMarketplaceExtension(GetBelgianLocalizationAppId());
    end;

    procedure DisableBelgianLocalizationNotification(Notification: Notification)
    var
        MyNotifications: Record "My Notifications";
    begin
        if MyNotifications.WritePermission() then
            if not MyNotifications.Disable(GetBelgianLocalizationNotificationId()) then
                MyNotifications.InsertDefault(GetBelgianLocalizationNotificationId(), BelgianLocalizationNotificationNameTok, BelgianLocalizationNotificationDescTok, false);
    end;

    local procedure GetBelgianLocalizationNotificationId(): Guid
    begin
        exit('ca66423d-4607-4a81-8805-2f5e58e70373');
    end;

    local procedure GetBelgianLocalizationAppId(): Guid
    begin
        exit(BelgianLocalizationAppIdTok);
    end;

    internal procedure SendNorthAmericaLocalizationNotification()
    var
        MyNotifications: Record "My Notifications";
        NorthAmericaLocalizationNotification: Notification;
        IsInstalled: Boolean;
    begin
        if not IsNorthAmericaApplicationFamily() then
            exit;

        if not TryIsNorthAmericaLocalizationInstalled(IsInstalled) then
            exit;

        if IsInstalled then
            exit;

        if not MyNotifications.IsEnabled(GetNorthAmericaLocalizationNotificationId()) then
            exit;

        NorthAmericaLocalizationNotification.Id := GetNorthAmericaLocalizationNotificationId();
        NorthAmericaLocalizationNotification.Message := NorthAmericaLocalizationNotificationMsg;
        NorthAmericaLocalizationNotification.Scope := NotificationScope::LocalScope;
        NorthAmericaLocalizationNotification.AddAction(InstallActionLbl, Codeunit::"Shpfy Shop Mgt.", 'InstallNorthAmericaLocalization');
        NorthAmericaLocalizationNotification.AddAction(DontShowThisAgainLbl, Codeunit::"Shpfy Shop Mgt.", 'DisableNorthAmericaLocalizationNotification');
        NorthAmericaLocalizationNotification.Send();
    end;

    [TryFunction]
    local procedure TryIsNorthAmericaLocalizationInstalled(var IsInstalled: Boolean)
    var
        ExtensionManagement: Codeunit "Extension Management";
    begin
        IsInstalled := ExtensionManagement.IsInstalledByAppId(GetNorthAmericaLocalizationAppId());
    end;

    procedure InstallNorthAmericaLocalization(Notification: Notification)
    var
        ExtensionManagement: Codeunit "Extension Management";
    begin
        ExtensionManagement.InstallMarketplaceExtension(GetNorthAmericaLocalizationAppId());
    end;

    procedure DisableNorthAmericaLocalizationNotification(Notification: Notification)
    var
        MyNotifications: Record "My Notifications";
    begin
        if MyNotifications.WritePermission() then
            if not MyNotifications.Disable(GetNorthAmericaLocalizationNotificationId()) then
                MyNotifications.InsertDefault(GetNorthAmericaLocalizationNotificationId(), NorthAmericaLocalizationNotificationNameTok, NorthAmericaLocalizationNotificationDescTok, false);
    end;

    local procedure IsNorthAmericaApplicationFamily(): Boolean
    var
        EnvironmentInformation: Codeunit "Environment Information";
    begin
        // Shopify Connector NA is published for US only for now; add CA/MX when it is supported there.
        exit(EnvironmentInformation.GetApplicationFamily() = UnitedStatesCountryCodeTok);
    end;

    local procedure GetNorthAmericaLocalizationNotificationId(): Guid
    begin
        exit('97659f9d-bc4a-45ca-90b7-a61b4e9aa455');
    end;

    local procedure GetNorthAmericaLocalizationAppId(): Guid
    begin
        exit(NorthAmericaLocalizationAppIdTok);
    end;
}