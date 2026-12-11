// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.ExternalStorage.DocumentAttachments;

using System.Upgrade;

codeunit 8761 "DA Ext. Storage Install"
{
    Access = Internal;
    InherentEntitlements = X;
    InherentPermissions = X;
    Subtype = Install;

    trigger OnInstallAppPerCompany()
    begin
        InitializeStoredInternally();
    end;

    internal procedure InitializeStoredInternally()
    var
        DAExtStorageUpgrade: Codeunit "DA Ext. Storage Upgrade";
        UpgradeTag: Codeunit "Upgrade Tag";
    begin
        // Also runs on reinstall, because attachments can be added while the app is uninstalled.
        DAExtStorageUpgrade.SetStoredInternallyForExistingAttachments();

        if not UpgradeTag.HasUpgradeTag(DAExtStorageUpgrade.GetStoredInternallyUpgradeTag()) then
            UpgradeTag.SetUpgradeTag(DAExtStorageUpgrade.GetStoredInternallyUpgradeTag());
    end;
}
