#if not CLEAN30
// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Finance.FinancialReports;

using Microsoft.Finance.Core;
using Microsoft.Foundation.Reporting;
using System.Environment.Configuration;
using System.Upgrade;

codeunit 13547 "Feature - FI Company Documents" implements "Feature Data Update"
{
    Access = Internal;
    InherentEntitlements = X;
    InherentPermissions = X;
    ObsoleteState = Pending;
    ObsoleteReason = 'Finnish company documents will be enabled by default in version 30.0.';
    ObsoleteTag = '30.0';

    var
        FICoreUpgradeTags: Codeunit "FI Core Upgrade Tags";
        TaskDescriptionLbl: Label 'Enable Finnish company information and document layouts while preserving company values and customized report selections.';

    procedure IsDataUpdateRequired(): Boolean
    var
        UpgradeTag: Codeunit "Upgrade Tag";
    begin
        exit(not UpgradeTag.HasUpgradeTag(FICoreUpgradeTags.GetCompanyDocumentsUpgradeTag()));
    end;

    procedure ReviewData()
    begin
    end;

    procedure UpdateData(FeatureDataUpdateStatus: Record "Feature Data Update Status")
    var
        FICompanyDocumentRouting: Codeunit "FI Company Document Routing";
    begin
        FICompanyDocumentRouting.PrepareCompanyDocuments();
    end;

    procedure AfterUpdate(FeatureDataUpdateStatus: Record "Feature Data Update Status")
    begin
        FICoreUpgradeTags.SetUpgradeTag(FICoreUpgradeTags.GetCompanyDocumentsUpgradeTag());
    end;

    procedure GetTaskDescription(): Text
    begin
        exit(TaskDescriptionLbl);
    end;
}
#endif
