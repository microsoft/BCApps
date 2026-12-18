// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Upgrade;

using Microsoft.Foundation.Address;
using System.Reflection;
using System.TestLibraries.Utilities;
using System.Upgrade;

codeunit 135950 "SEPA Country/Region Upg. Tests"
{
    Subtype = Test;

    [Test]
    procedure SEPAValuesSurviveMigrationOrRepeatedUpgrade()
    var
        TableMetadata: Record "Table Metadata";
        UpgradeStatus: Codeunit "Upgrade Status";
    begin
        if not UpgradeStatus.UpgradeTriggered() then
            exit;

        TableMetadata.Get(Database::"Country/Region");
        if not TableMetadata.DataPerCompany then
            exit;

        VerifyCountryRegion('UPG-SEPA-Y');
        VerifyCountryRegion('UPG-SEPA-N');
    end;

    [Test]
    procedure SEPAMigrationIsMarkedComplete()
    var
        UpgradeStatus: Codeunit "Upgrade Status";
        UpgradeTag: Codeunit "Upgrade Tag";
        UpgradeTagDefinitions: Codeunit "Upgrade Tag Definitions";
        Assert: Codeunit "Library Assert";
    begin
        if not UpgradeStatus.UpgradeTriggered() then
            exit;

        Assert.IsTrue(
            UpgradeTag.HasUpgradeTag(UpgradeTagDefinitions.GetSEPACountryRegionUpgradeTag()),
            'The SEPA Country/Region upgrade was not marked complete.');
    end;

    local procedure VerifyCountryRegion(CountryCode: Code[10])
    var
        CountryRegion: Record "Country/Region";
        ExpectedSEPAAllowed: Boolean;
    begin
        CountryRegion.Get(CountryCode);
        Evaluate(ExpectedSEPAAllowed, CountryRegion.Name, 9);
        CountryRegion.TestField("SEPA Payments Allowed", ExpectedSEPAAllowed);
        CountryRegion.TestField("ISO Code", '');
        CountryRegion.TestField("EU Country/Region Code", '');
        CountryRegion.TestField("Last Modified Date Time", CreateDateTime(20260101D, 010203T));
    end;
}
