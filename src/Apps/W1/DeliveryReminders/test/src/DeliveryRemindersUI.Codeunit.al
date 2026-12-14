// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Purchases.DeliveryReminders;

using Microsoft.Foundation.Reporting;
using Microsoft.Purchases.Setup;
using System.TestLibraries.Upgrade;
using System.Upgrade;

// [FEATURE] [Purchases] [Delivery Reminder] [UI]
codeunit 148851 "Delivery Reminders UI Tests"
{
    Subtype = Test;
    TestType = IntegrationTest;
    TestPermissions = Disabled;
    RequiredTestIsolation = Codeunit;

    var
        Assert: Codeunit Assert;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure DormantPurchaseUsagesSelectTheirOwnReportConfiguration()
    var
        ReportSelections: Record "Report Selections";
        Management: Codeunit "Delivery Reminders Mgt.";
        UpgradeTag: Codeunit "Upgrade Tag";
        Tags: Codeunit "Delivery Reminders Upgrade Tag";
        UpgradeTagLibrary: Codeunit "Upgrade Tag Library";
        ReportSelectionPurchase: TestPage "Report Selection - Purchase";
    begin
        // [SCENARIO] Each replacement purchase report usage selects its own configuration while the app is dormant.
        // [GIVEN] A dormant replacement app with distinct test and issued reminder report selections.
        if UpgradeTag.HasUpgradeTag(Tags.GetMigrationTag()) then
            UpgradeTagLibrary.DeleteUpgradeTag(Tags.GetMigrationTag(), CopyStr(CompanyName(), 1, 30));
        ReportSelections.SetFilter(Usage, '%1|%2',
            Enum::"Report Selection Usage"::"Delivery Reminder Test DR", Enum::"Report Selection Usage"::"Issued Delivery Reminder DR");
        ReportSelections.DeleteAll();
        ReportSelections.Reset();
        Assert.IsFalse(Management.IsEnabled(), 'The replacement must be dormant for this metadata test.');
        ReportSelections.Init();
        ReportSelections.Usage := Enum::"Report Selection Usage"::"Delivery Reminder Test DR";
        ReportSelections.Sequence := '1';
        ReportSelections."Report ID" := Report::"Purch. Deliv. Rem. - Test";
        ReportSelections.Insert();
        ReportSelections.Usage := Enum::"Report Selection Usage"::"Issued Delivery Reminder DR";
        ReportSelections."Report ID" := Report::"Issued Purch. Deliv. Reminder";
        Clear(ReportSelections.SystemId);
        ReportSelections.Insert();

        // [WHEN] Select the test reminder usage after displaying purchase orders.
        ReportSelectionPurchase.OpenEdit();
        ReportSelectionPurchase.ReportUsage2.SetValue(Enum::"Report Selection Usage Purchase"::Order);
        ReportSelectionPurchase.ReportUsage2.SetValue(Enum::"Report Selection Usage Purchase"::"Delivery Reminder Test DR");
        ReportSelectionPurchase.First();

        // [THEN] The test reminder report is displayed.
        ReportSelectionPurchase."Report ID".AssertEquals(Report::"Purch. Deliv. Rem. - Test");

        // [WHEN] Select the issued reminder usage.
        ReportSelectionPurchase.ReportUsage2.SetValue(Enum::"Report Selection Usage Purchase"::"Issued Delivery Reminder DR");
        ReportSelectionPurchase.First();

        // [THEN] The issued reminder report is displayed instead.
        ReportSelectionPurchase."Report ID".AssertEquals(Report::"Issued Purch. Deliv. Reminder");
        ReportSelectionPurchase.Close();
    end;
}
