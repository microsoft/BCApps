// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Finance.GeneralLedger.Setup;

using Microsoft.Foundation.Navigate;
using Microsoft.Purchases.Document;
using Microsoft.Sales.Document;
using Microsoft.Service.Document;
using System.Environment.Configuration;
using System.Upgrade;

codeunit 359 "Feature - Payment Discount" implements "Feature Data Update"
{
    Access = Internal;
    Permissions = tabledata "Payment Discount Context" = ri,
                  tabledata "General Ledger Setup" = rm,
                  tabledata "Sales Header" = rm,
                  tabledata "Purchase Header" = rm,
                  tabledata "Service Header" = rm,
                  tabledata "Feature Key" = r,
                  tabledata "Feature Data Update Status" = r;

    var
        TempDocumentEntry: Record "Document Entry" temporary;
        FeatureKeyTok: Label 'GlobalPaymentDiscount', Locked = true, MaxLength = 50;
        MigrationTagTok: Label 'MS-GlobalPaymentDiscount-OpenDocuments-20261226', Locked = true;
        MigrationDescriptionTxt: Label 'Initialize company payment discount defaults and capture the effective legacy payment discount settings for existing sales, purchase, and service documents without recalculating amounts. Posted documents and archives are not changed.';
        MigrationInProgressErr: Label 'You cannot create a document while the global payment discount data update is running. Try again after the company data update has completed.';
        WrongCompanyErr: Label 'The payment discount data update must run in the company specified by the feature data update status.';
        MissingMigrationErr: Label 'Complete the company payment discount data update before enabling automatic context capture.';

    procedure GetFeatureKey(): Text[50]
    begin
        exit(FeatureKeyTok);
    end;

    procedure GetMigrationTag(): Code[250]
    begin
        exit(MigrationTagTok);
    end;

    procedure IsEnabled(): Boolean
    var
        FeatureKey: Record "Feature Key";
        FeatureManagementFacade: Codeunit "Feature Management Facade";
        UpgradeTag: Codeunit "Upgrade Tag";
        FeatureEnabled: Boolean;
    begin
        if FeatureKey.Get(GetFeatureKey()) then
            if FeatureKey.Enabled = FeatureKey.Enabled::"All Users" then begin
                FeatureKey.TestField("Data Update Required", true);
                FeatureEnabled := FeatureManagementFacade.IsEnabled(GetFeatureKey(), false);
            end;
        OnAfterIsFeatureEnabled(FeatureEnabled);
        exit(FeatureEnabled and UpgradeTag.HasUpgradeTag(GetMigrationTag()));
    end;

    procedure CheckDocumentCreation(): Boolean
    var
        FeatureDataUpdateStatus: Record "Feature Data Update Status";
        FeatureManagementFacade: Codeunit "Feature Management Facade";
    begin
        if IsEnabled() then
            exit(true);
        FeatureManagementFacade.IsEnabled(GetFeatureKey());
        // Activation must wait for an in-flight legacy header to finish inserting.
        FeatureDataUpdateStatus.ReadIsolation(IsolationLevel::UpdLock);
        if FeatureDataUpdateStatus.Get(GetFeatureKey(), CompanyName()) then begin
            if FeatureDataUpdateStatus."Feature Status" = FeatureDataUpdateStatus."Feature Status"::Updating then
                Error(MigrationInProgressErr);
            exit(IsEnabled());
        end;
        exit(false);
    end;

    procedure IsDataUpdateRequired(): Boolean
    var
        GLSetup: Record "General Ledger Setup";
        PaymentDiscountContextMgt: Codeunit "Payment Discount Context Mgt.";
        UpgradeTag: Codeunit "Upgrade Tag";
    begin
        GLSetup.Get();
        PaymentDiscountContextMgt.CheckLegacySetup(GLSetup);
        CountRecords();
        exit(not GLSetup."Global Discount Initialized" or not UpgradeTag.HasUpgradeTag(GetMigrationTag()) or not TempDocumentEntry.IsEmpty());
    end;

    procedure ReviewData()
    var
        DataUpgradeOverview: Page "Data Upgrade Overview";
    begin
        CountRecords();
        DataUpgradeOverview.Set(TempDocumentEntry);
        DataUpgradeOverview.RunModal();
    end;

    procedure UpdateData(FeatureDataUpdateStatus: Record "Feature Data Update Status")
    begin
        FeatureDataUpdateStatus.TestField("Feature Key", GetFeatureKey());
        if FeatureDataUpdateStatus."Company Name" <> CompanyName() then
            Error(WrongCompanyErr);
        MigrateOpenDocuments();
    end;

    procedure AfterUpdate(FeatureDataUpdateStatus: Record "Feature Data Update Status")
    var
        GLSetup: Record "General Ledger Setup";
        UpgradeTag: Codeunit "Upgrade Tag";
    begin
        FeatureDataUpdateStatus.TestField("Feature Key", GetFeatureKey());
        if FeatureDataUpdateStatus."Company Name" <> CompanyName() then
            Error(WrongCompanyErr);
        if not UpgradeTag.HasUpgradeTag(GetMigrationTag()) then
            Error(MissingMigrationErr);
        GLSetup.Get();
        GLSetup.TestField("Global Discount Initialized", true);
    end;

    procedure GetTaskDescription() TaskDescription: Text
    begin
        exit(MigrationDescriptionTxt);
    end;

    [CommitBehavior(CommitBehavior::Error)]
    procedure MigrateOpenDocuments()
    var
        GLSetup: Record "General Ledger Setup";
        SalesHeader: Record "Sales Header";
        PurchaseHeader: Record "Purchase Header";
        ServiceHeader: Record "Service Header";
        PaymentDiscountContextMgt: Codeunit "Payment Discount Context Mgt.";
        UpgradeTag: Codeunit "Upgrade Tag";
        LegacyContextID: Guid;
    begin
        GLSetup.LockTable();
        GLSetup.Get();
        PaymentDiscountContextMgt.CheckLegacySetup(GLSetup);
        if not GLSetup."Global Discount Initialized" then begin
            PaymentDiscountContextMgt.InitializeGlobalSetup(GLSetup);
            GLSetup.Modify();
        end;
        SalesHeader.LockTable();
        PurchaseHeader.LockTable();
        ServiceHeader.LockTable();

        if SalesHeader.FindSet(true) then
            repeat
                if MigrateContext(SalesHeader."Payment Discount Context ID", LegacyContextID, GLSetup) then
                    SalesHeader.Modify();
            until SalesHeader.Next() = 0;
        if PurchaseHeader.FindSet(true) then
            repeat
                if MigrateContext(PurchaseHeader."Payment Discount Context ID", LegacyContextID, GLSetup) then
                    PurchaseHeader.Modify();
            until PurchaseHeader.Next() = 0;
        if ServiceHeader.FindSet(true) then
            repeat
                if MigrateContext(ServiceHeader."Payment Discount Context ID", LegacyContextID, GLSetup) then
                    ServiceHeader.Modify();
            until ServiceHeader.Next() = 0;

        if not UpgradeTag.HasUpgradeTag(GetMigrationTag()) then
            UpgradeTag.SetUpgradeTag(GetMigrationTag());
    end;

    local procedure MigrateContext(var ContextID: Guid; var LegacyContextID: Guid; GLSetup: Record "General Ledger Setup"): Boolean
    var
        PaymentDiscountContextMgt: Codeunit "Payment Discount Context Mgt.";
    begin
        if not IsNullGuid(ContextID) then begin
            PaymentDiscountContextMgt.CheckContextChange(ContextID, ContextID);
            exit(false);
        end;
        if IsNullGuid(LegacyContextID) then
            LegacyContextID := PaymentDiscountContextMgt.CreateLegacyContext(GLSetup);
        ContextID := LegacyContextID;
        exit(true);
    end;

    local procedure CountRecords()
    var
        SalesHeader: Record "Sales Header";
        PurchaseHeader: Record "Purchase Header";
        ServiceHeader: Record "Service Header";
        BlankContextID: Guid;
    begin
        TempDocumentEntry.Reset();
        TempDocumentEntry.DeleteAll();
        SalesHeader.SetRange("Payment Discount Context ID", BlankContextID);
        PurchaseHeader.SetRange("Payment Discount Context ID", BlankContextID);
        ServiceHeader.SetRange("Payment Discount Context ID", BlankContextID);
        InsertDocumentEntry(Database::"Sales Header", SalesHeader.TableCaption(), SalesHeader.Count());
        InsertDocumentEntry(Database::"Purchase Header", PurchaseHeader.TableCaption(), PurchaseHeader.Count());
        InsertDocumentEntry(Database::"Service Header", ServiceHeader.TableCaption(), ServiceHeader.Count());
    end;

    local procedure InsertDocumentEntry(TableID: Integer; TableName: Text; RecordCount: Integer)
    begin
        if RecordCount = 0 then
            exit;
        TempDocumentEntry.Init();
        TempDocumentEntry."Entry No." += 1;
        TempDocumentEntry."Table ID" := TableID;
        TempDocumentEntry."Table Name" := CopyStr(TableName, 1, MaxStrLen(TempDocumentEntry."Table Name"));
        TempDocumentEntry."No. of Records" := RecordCount;
        TempDocumentEntry.Insert();
    end;

    [InternalEvent(false)]
    local procedure OnAfterIsFeatureEnabled(var FeatureEnabled: Boolean)
    begin
    end;
}
