#if not CLEAN30
// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Purchases.Document;

using System.Apps;
using System.Environment;
using System.Environment.Configuration;
using System.Upgrade;

codeunit 5005398 "Deliv. Reminders Feature Mgt."
{
    Access = Internal;
    InherentEntitlements = X;
    InherentPermissions = X;
    Permissions = tabledata "NAV App Installed App" = r,
                  tabledata Company = r;
    ObsoleteState = Pending;
    ObsoleteReason = 'Replaced by the Delivery Reminders app.';
    ObsoleteTag = '30.0';

    var
        FeatureKeyIdTok: Label 'DeliveryReminders', Locked = true;
        AppIdTok: Label 'afb77181-fe15-4f8d-b142-771be8cda4aa', Locked = true;
        MigrationTagTok: Label 'MS-DeliveryReminders-Data-20261205', Locked = true;
        AppNotInstalledErr: Label 'Install the Delivery Reminders app before enabling this feature.';
        OpenExtensionManagementLbl: Label 'Open Extension Management';
        LegacyDisabledErr: Label 'Delivery Reminders is now provided by the Delivery Reminders app. Use the pages and reports from that app.';

    procedure IsLegacyEnabled(): Boolean
    var
        UpgradeTag: Codeunit "Upgrade Tag";
    begin
        exit(not UpgradeTag.HasUpgradeTag(MigrationTagTok));
    end;

    procedure CheckLegacyEnabled()
    var
        Company: Record Company;
    begin
        // Share the migration fence before checking its permanent completion marker.
        Company.LockTable();
        Company.Get(CompanyName());
        if not IsLegacyEnabled() then
            Error(LegacyDisabledErr);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Application Area Mgmt. Facade", 'OnGetBasicExperienceAppAreas', '', false, false)]
    local procedure SetBasicApplicationArea(var TempApplicationAreaSetup: Record "Application Area Setup" temporary)
    begin
        TempApplicationAreaSetup.LegacyDeliveryReminders := IsLegacyEnabled();
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Application Area Mgmt. Facade", 'OnGetEssentialExperienceAppAreas', '', false, false)]
    local procedure SetEssentialApplicationArea(var TempApplicationAreaSetup: Record "Application Area Setup" temporary)
    begin
        TempApplicationAreaSetup.LegacyDeliveryReminders := IsLegacyEnabled();
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Application Area Mgmt. Facade", 'OnGetPremiumExperienceAppAreas', '', false, false)]
    local procedure SetPremiumApplicationArea(var TempApplicationAreaSetup: Record "Application Area Setup" temporary)
    begin
        TempApplicationAreaSetup.LegacyDeliveryReminders := IsLegacyEnabled();
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Feature Management Facade", 'OnAfterFeatureEnableConfirmed', '', false, false)]
    local procedure VerifyAppInstalled(var FeatureKey: Record "Feature Key")
    var
        AppNotInstalledErrorInfo: ErrorInfo;
    begin
        if FeatureKey.ID <> FeatureKeyIdTok then
            exit;

        FeatureKey.TestField("Is One Way", true);
        if not IsAppInstalled() then begin
            AppNotInstalledErrorInfo.Message := AppNotInstalledErr;
            AppNotInstalledErrorInfo.DataClassification := DataClassification::SystemMetadata;
            AppNotInstalledErrorInfo.PageNo := Page::"Extension Management";
            AppNotInstalledErrorInfo.AddNavigationAction(OpenExtensionManagementLbl);
            Error(AppNotInstalledErrorInfo);
        end;
    end;

    local procedure IsAppInstalled(): Boolean
    var
        NAVAppInstalledApp: Record "NAV App Installed App";
        AppId: Guid;
    begin
        AppId := AppIdTok;
        exit(NAVAppInstalledApp.Get(AppId));
    end;
}
#endif
