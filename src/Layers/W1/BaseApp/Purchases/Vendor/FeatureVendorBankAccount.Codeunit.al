#if not CLEAN30
// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Purchases.Vendor;

using Microsoft.Upgrade;
using System.Environment.Configuration;
using System.Upgrade;

codeunit 1386 "Feature - Vendor Bank Account" implements "Feature Data Update"
{
    ObsoleteState = Pending;
    ObsoleteReason = 'The invoice-specific vendor bank account feature will always be enabled.';
    ObsoleteTag = '30.0';

    procedure IsDataUpdateRequired(): Boolean
    var
        UpgradeTag: Codeunit "Upgrade Tag";
        UpgradeTagDefinitions: Codeunit "Upgrade Tag Definitions";
    begin
        exit(not UpgradeTag.HasUpgradeTag(UpgradeTagDefinitions.GetInvoiceSpecificVendorBankAccountUpgradeTag()));
    end;

    procedure ReviewData()
    begin
        Message(GetTaskDescription());
    end;

    procedure UpdateData(FeatureDataUpdateStatus: Record "Feature Data Update Status")
    var
        VendorBankAccUpgrade: Codeunit "Vendor Bank Acc. Upgrade";
        FeatureDataUpdateMgt: Codeunit "Feature Data Update Mgt.";
        StartDateTime: DateTime;
    begin
        StartDateTime := CurrentDateTime();
        VendorBankAccUpgrade.UpdateData();
        FeatureDataUpdateMgt.LogTask(FeatureDataUpdateStatus, GetTaskDescription(), StartDateTime);
    end;

    procedure AfterUpdate(FeatureDataUpdateStatus: Record "Feature Data Update Status")
    begin
    end;

    procedure GetTaskDescription(): Text
    var
        DescriptionTxt: Label 'Copies the local vendor bank account on purchase documents to the new Vendor Bank Account Code field and sets the default option in Purchases & Payables Setup.';
    begin
        exit(DescriptionTxt);
    end;
}
#endif
