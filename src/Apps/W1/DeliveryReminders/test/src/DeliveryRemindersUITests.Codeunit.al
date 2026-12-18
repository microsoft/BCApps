// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Purchases.DeliveryReminders;

using Microsoft.Foundation.Reporting;
using Microsoft.Purchases.Document;
using Microsoft.Purchases.Setup;
using Microsoft.Purchases.Vendor;
using Microsoft.Sales.History;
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
        LibraryPurchase: Codeunit "Library - Purchase";

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure DormantTestReminderUsageSelectsItsReportConfiguration()
    var
        ReportSelectionPurchase: TestPage "Report Selection - Purchase";
    begin
        // [SCENARIO] The test reminder usage selects its own report configuration while the app is dormant.
        // [GIVEN] A dormant app with distinct reminder report selections and the page displaying purchase orders.
        CreateDormantReminderReportSelections();
        ReportSelectionPurchase.OpenEdit();
        ReportSelectionPurchase.ReportUsage2.SetValue(Enum::"Report Selection Usage Purchase"::Order);

        // [WHEN] Select the test reminder usage after displaying purchase orders.
        ReportSelectionPurchase.ReportUsage2.SetValue(Enum::"Report Selection Usage Purchase"::"Delivery Reminder Test DR");
        ReportSelectionPurchase.First();

        // [THEN] The test reminder report is displayed.
        ReportSelectionPurchase."Report ID".AssertEquals(Report::"Purch. Deliv. Rem. - Test");
        ReportSelectionPurchase.Close();
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure DormantIssuedReminderUsageSelectsItsReportConfiguration()
    var
        ReportSelectionPurchase: TestPage "Report Selection - Purchase";
    begin
        // [SCENARIO] The issued reminder usage selects its own report configuration while the app is dormant.
        // [GIVEN] A dormant app with distinct reminder report selections and the page displaying test reminders.
        CreateDormantReminderReportSelections();
        ReportSelectionPurchase.OpenEdit();
        ReportSelectionPurchase.ReportUsage2.SetValue(Enum::"Report Selection Usage Purchase"::"Delivery Reminder Test DR");

        // [WHEN] Select the issued reminder usage.
        ReportSelectionPurchase.ReportUsage2.SetValue(Enum::"Report Selection Usage Purchase"::"Issued Delivery Reminder DR");
        ReportSelectionPurchase.First();

        // [THEN] The issued reminder report is displayed instead.
        ReportSelectionPurchase."Report ID".AssertEquals(Report::"Issued Purch. Deliv. Reminder");
        ReportSelectionPurchase.Close();
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [HandlerFunctions('VerifyVendorReminderUsagesHandler')]
    procedure VendorLayoutsDisplayDeliveryReminderUsages()
    var
        Vendor: Record Vendor;
        VendorCard: TestPage "Vendor Card";
    begin
        // [SCENARIO] Saved delivery reminder layouts display the corresponding vendor-facing usages.
        LibraryPurchase.CreateVendor(Vendor);
        CreateVendorReportSelection(Vendor."No.", Enum::"Report Selection Usage"::"Delivery Reminder Test DR", Report::"Purch. Deliv. Rem. - Test");
        CreateVendorReportSelection(Vendor."No.", Enum::"Report Selection Usage"::"Issued Delivery Reminder DR", Report::"Issued Purch. Deliv. Reminder");

        VendorCard.OpenEdit();
        VendorCard.GoToRecord(Vendor);
        VendorCard.VendorReportSelections.Invoke();
        VendorCard.Close();
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [HandlerFunctions('SelectVendorReminderUsagesHandler')]
    procedure VendorLayoutsSaveDeliveryReminderUsages()
    var
        Vendor: Record Vendor;
        VendorCard: TestPage "Vendor Card";
    begin
        // [SCENARIO] Selecting either vendor-facing reminder usage saves the matching report selection usage.
        LibraryPurchase.CreateVendor(Vendor);

        VendorCard.OpenEdit();
        VendorCard.GoToRecord(Vendor);
        VendorCard.VendorReportSelections.Invoke();
        VendorCard.Close();

        AssertVendorReportSelection(Vendor."No.", Enum::"Report Selection Usage"::"Delivery Reminder Test DR", Report::"Purch. Deliv. Rem. - Test");
        AssertVendorReportSelection(Vendor."No.", Enum::"Report Selection Usage"::"Issued Delivery Reminder DR", Report::"Issued Purch. Deliv. Reminder");
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [HandlerFunctions('CopyVendorReportSelectionsHandler')]
    procedure VendorLayoutsCopyReminderAndStandardVendorUsages()
    var
        Vendor: Record Vendor;
        CustomReportSelection: Record "Custom Report Selection";
        VendorCard: TestPage "Vendor Card";
    begin
        // [SCENARIO] Copying vendor layouts includes reminders without losing standard usages or including sales usages.
        LibraryPurchase.CreateVendor(Vendor);
        CreateReportSelection(Enum::"Report Selection Usage"::"Delivery Reminder Test DR", Report::"Purch. Deliv. Rem. - Test");
        CreateReportSelection(Enum::"Report Selection Usage"::"Issued Delivery Reminder DR", Report::"Issued Purch. Deliv. Reminder");
        CreateReportSelection(Enum::"Report Selection Usage"::"P.Order", Report::"Standard Purchase - Order");
        CreateReportSelection(Enum::"Report Selection Usage"::"S.Invoice", Report::"Standard Sales - Invoice");

        VendorCard.OpenEdit();
        VendorCard.GoToRecord(Vendor);
        VendorCard.VendorReportSelections.Invoke();
        VendorCard.Close();

        AssertVendorReportSelection(Vendor."No.", Enum::"Report Selection Usage"::"Delivery Reminder Test DR", Report::"Purch. Deliv. Rem. - Test");
        AssertVendorReportSelection(Vendor."No.", Enum::"Report Selection Usage"::"Issued Delivery Reminder DR", Report::"Issued Purch. Deliv. Reminder");
        AssertVendorReportSelection(Vendor."No.", Enum::"Report Selection Usage"::"P.Order", Report::"Standard Purchase - Order");
        CustomReportSelection.SetRange("Source Type", Database::Vendor);
        CustomReportSelection.SetRange("Source No.", Vendor."No.");
        CustomReportSelection.SetRange(Usage, Enum::"Report Selection Usage"::"S.Invoice");
        Assert.RecordIsEmpty(CustomReportSelection);
    end;

    [ModalPageHandler]
    procedure VerifyVendorReminderUsagesHandler(var VendorReportSelections: TestPage "Vendor Report Selections")
    begin
        Assert.IsTrue(VendorReportSelections.First(), 'The test reminder layout must be available.');
        VendorReportSelections.Usage2.AssertEquals(Enum::"Report Selection Usage Vendor"::"Delivery Reminder Test DR");
        VendorReportSelections.ReportID.AssertEquals(Report::"Purch. Deliv. Rem. - Test");
        Assert.IsTrue(VendorReportSelections.Next(), 'The issued reminder layout must be available.');
        VendorReportSelections.Usage2.AssertEquals(Enum::"Report Selection Usage Vendor"::"Issued Delivery Reminder DR");
        VendorReportSelections.ReportID.AssertEquals(Report::"Issued Purch. Deliv. Reminder");
        VendorReportSelections.OK().Invoke();
    end;

    [ModalPageHandler]
    procedure SelectVendorReminderUsagesHandler(var VendorReportSelections: TestPage "Vendor Report Selections")
    begin
        VendorReportSelections.New();
        VendorReportSelections.Usage2.SetValue(Enum::"Report Selection Usage Vendor"::"Delivery Reminder Test DR");
        VendorReportSelections.ReportID.SetValue(Report::"Purch. Deliv. Rem. - Test");
        VendorReportSelections.New();
        VendorReportSelections.Usage2.SetValue(Enum::"Report Selection Usage Vendor"::"Issued Delivery Reminder DR");
        VendorReportSelections.ReportID.SetValue(Report::"Issued Purch. Deliv. Reminder");
        VendorReportSelections.OK().Invoke();
    end;

    [ModalPageHandler]
    procedure CopyVendorReportSelectionsHandler(var VendorReportSelections: TestPage "Vendor Report Selections")
    begin
        VendorReportSelections.CopyFromReportSelectionsAction.Invoke();
    end;

    local procedure CreateVendorReportSelection(VendorNo: Code[20]; Usage: Enum "Report Selection Usage"; ReportId: Integer)
    var
        CustomReportSelection: Record "Custom Report Selection";
    begin
        CustomReportSelection."Source Type" := Database::Vendor;
        CustomReportSelection."Source No." := VendorNo;
        CustomReportSelection.Usage := Usage;
        CustomReportSelection."Report ID" := ReportId;
        CustomReportSelection.Insert();
    end;

    local procedure CreateDormantReminderReportSelections()
    var
        Management: Codeunit "Delivery Reminders Mgt.";
        UpgradeTag: Codeunit "Upgrade Tag";
        Tags: Codeunit "Delivery Reminders Upgrade Tag";
        UpgradeTagLibrary: Codeunit "Upgrade Tag Library";
    begin
        if UpgradeTag.HasUpgradeTag(Tags.GetMigrationTag()) then
            UpgradeTagLibrary.DeleteUpgradeTag(Tags.GetMigrationTag(), CopyStr(CompanyName(), 1, 30));
        Assert.IsFalse(Management.IsEnabled(), 'The replacement must be dormant for this metadata test.');
        CreateReportSelection(Enum::"Report Selection Usage"::"Delivery Reminder Test DR", Report::"Purch. Deliv. Rem. - Test");
        CreateReportSelection(Enum::"Report Selection Usage"::"Issued Delivery Reminder DR", Report::"Issued Purch. Deliv. Reminder");
    end;

    local procedure CreateReportSelection(Usage: Enum "Report Selection Usage"; ReportId: Integer)
    var
        ReportSelections: Record "Report Selections";
    begin
        ReportSelections.SetRange(Usage, Usage);
        ReportSelections.DeleteAll();
        ReportSelections.Usage := Usage;
        ReportSelections.Sequence := '1';
        ReportSelections."Report ID" := ReportId;
        ReportSelections.Insert();
    end;

    local procedure AssertVendorReportSelection(VendorNo: Code[20]; Usage: Enum "Report Selection Usage"; ReportId: Integer)
    var
        CustomReportSelection: Record "Custom Report Selection";
    begin
        CustomReportSelection.SetRange("Source Type", Database::Vendor);
        CustomReportSelection.SetRange("Source No.", VendorNo);
        CustomReportSelection.SetRange(Usage, Usage);
        Assert.RecordCount(CustomReportSelection, 1);
        CustomReportSelection.FindFirst();
        CustomReportSelection.TestField("Report ID", ReportId);
    end;
}
