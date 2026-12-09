// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Finance.GeneralLedger.Reports;

#if not CLEAN30
using Microsoft.Localization.FI;
using System.Environment.Configuration;
using System.Upgrade;

codeunit 13521 "Feature - FI G/L Register" implements "Feature Data Update"
{
    Access = Internal;
    InherentEntitlements = X;
    InherentPermissions = X;
    ObsoleteState = Pending;
    ObsoleteReason = 'The Finnish G/L register feature will be enabled by default in version 30.0.';
    ObsoleteTag = '30.0';

    var
        FICoreUpgradeTags: Codeunit "FI Core Upgrade Tags";
        TaskDescriptionTxt: Label 'Enable the Finnish G/L register report. No general ledger entries or company information will be changed.';

    procedure IsDataUpdateRequired(): Boolean
    var
        UpgradeTag: Codeunit "Upgrade Tag";
    begin
        exit(not UpgradeTag.HasUpgradeTag(FICoreUpgradeTags.GetGLRegisterUpgradeTag()));
    end;

    procedure ReviewData()
    begin
    end;

    procedure UpdateData(FeatureDataUpdateStatus: Record "Feature Data Update Status")
    begin
        // This report-only feature has no business data to migrate.
    end;

    procedure AfterUpdate(FeatureDataUpdateStatus: Record "Feature Data Update Status")
    begin
        FICoreUpgradeTags.SetUpgradeTag(FICoreUpgradeTags.GetGLRegisterUpgradeTag());
    end;

    procedure GetTaskDescription(): Text
    begin
        exit(TaskDescriptionTxt);
    end;
}
#endif
