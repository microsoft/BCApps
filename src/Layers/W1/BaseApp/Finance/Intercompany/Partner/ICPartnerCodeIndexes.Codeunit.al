// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Intercompany.Partner;

using Microsoft.Foundation.Company;
using Microsoft.Upgrade;
using System.Upgrade;

/// <summary>
/// Turns off the indexes on the "IC Partner Code" field of the G/L Entry, Customer and Vendor tables in a new company
/// that has no IC partners. Runs as a background task so that company initialization doesn't wait for the index changes.
/// </summary>
/// <remarks>
/// The upgrade tag isn't set during company initialization, so if the task can't be created or fails,
/// the upgrade code handles the company at the next upgrade.
/// </remarks>
codeunit 438 "IC Partner Code Indexes"
{
    Access = Internal;

    trigger OnRun()
    var
        ICPartner: Record "IC Partner";
        UpgradeTag: Codeunit "Upgrade Tag";
        UpgradeTagDefinitions: Codeunit "Upgrade Tag Definitions";
    begin
        if UpgradeTag.HasUpgradeTag(UpgradeTagDefinitions.GetDisableICPartnerCodeIndexesUpgradeTag()) then
            exit;

        ICPartner.DisableICPartnerCodeIndexesIfICNotUsed();

        UpgradeTag.SetUpgradeTag(UpgradeTagDefinitions.GetDisableICPartnerCodeIndexesUpgradeTag());
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Company-Initialize", 'OnCompanyInitialize', '', false, false)]
    local procedure ScheduleDisableICPartnerCodeIndexesOnCompanyInitialize()
    begin
        if not TaskScheduler.CanCreateTask() then
            exit;

        TaskScheduler.CreateTask(Codeunit::"IC Partner Code Indexes", 0, true, CompanyName(), CurrentDateTime());
    end;
}
