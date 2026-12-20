// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Bank.Payment;

using Microsoft.Bank.BankAccount;
using Microsoft.Finance.GeneralLedger.Journal;
using Microsoft.Finance.GeneralLedger.Setup;
using Microsoft.Foundation.Address;
using Microsoft.Foundation.NoSeries;
using Microsoft.Purchases.Setup;
using Microsoft.Sales.Setup;
using Microsoft.Service.Setup;
#if not CLEAN30
using System.Environment.Configuration;
using System.Upgrade;
#endif

codeunit 148238 "Library - Banking FI"
{
    EventSubscriberInstance = Manual;

    var
        LibraryERM: Codeunit "Library - ERM";
        LibraryUtility: Codeunit "Library - Utility";
#if not CLEAN30
        Enabled: Boolean;
#endif

    procedure CreatePostingNoSeries(): Code[20]
    var
        NoSeries: Record "No. Series";
        NoSeriesLine: Record "No. Series Line";
        Prefix: Code[12];
    begin
        Prefix := '91' + CopyStr(DelChr(Format(CreateGuid()), '=', '{}-'), 1, MaxStrLen(Prefix) - 2);
        LibraryUtility.CreateNoSeries(NoSeries, true, true, false);
        LibraryUtility.CreateNoSeriesLine(NoSeriesLine, NoSeries.Code, Prefix + '000001', Prefix + '999999');
        exit(NoSeries.Code);
    end;

    procedure SetFeatureEnabled(NewEnabled: Boolean)
    begin
#if not CLEAN30
        Enabled := NewEnabled;
#endif
    end;

    procedure SetInvoiceReferenceSetup()
    var
        SalesSetup: Record "Sales & Receivables Setup";
    begin
        if not SalesSetup.Get() then
            SalesSetup.Insert();
        SalesSetup."Use Invoice No. in Reference" := true;
        SalesSetup."Use Customer No. in Reference" := false;
        SalesSetup."Use Date in Reference" := false;
        SalesSetup."Payment Reference Nos." := '';
        SalesSetup."Default Reference Number" := '';
        SalesSetup."Print Payment Reference" := true;
        SalesSetup.Modify();
    end;

    procedure InitializeCompanySetup()
    var
        CountryRegion: Record "Country/Region";
        GeneralPostingSetup: Record "General Posting Setup";
        BankAccountPostingGroup: Record "Bank Account Posting Group";
        JournalTemplate: Record "Gen. Journal Template";
        JournalBatch: Record "Gen. Journal Batch";
        SourceCode: Record "Source Code";
    begin
        if not CountryRegion.Get('FI') then begin
            CountryRegion.Code := 'FI';
            CountryRegion."IBAN Length" := 18;
            CountryRegion.Insert();
        end;
        InitializeSalesNoSeries();
        InitializePurchaseNoSeries();
        InitializeServiceNoSeries();
        GeneralPostingSetup.SetFilter("Gen. Bus. Posting Group", '<>%1', '');
        GeneralPostingSetup.SetFilter("Gen. Prod. Posting Group", '<>%1', '');
        if GeneralPostingSetup.IsEmpty() then
            LibraryERM.CreateGeneralPostingSetupInvt(GeneralPostingSetup);
        LibraryERM.FindBankAccountPostingGroup(BankAccountPostingGroup);
        if BankAccountPostingGroup."G/L Account No." = '' then begin
            BankAccountPostingGroup.Validate("G/L Account No.", LibraryERM.CreateGLAccountNo());
            BankAccountPostingGroup.Modify(true);
        end;
        JournalTemplate.SetRange(Type, JournalTemplate.Type::General);
        JournalTemplate.SetRange(Recurring, false);
        JournalTemplate.SetFilter("Source Code", '<>%1', '');
        if JournalTemplate.IsEmpty() then begin
            LibraryERM.CreateGenJournalTemplate(JournalTemplate);
            LibraryERM.CreateSourceCode(SourceCode);
            JournalTemplate.Validate("Source Code", SourceCode.Code);
            JournalTemplate.Modify(true);
            LibraryERM.CreateGenJournalBatch(JournalBatch, JournalTemplate.Name);
            JournalBatch."No. Series" := CreateDocumentNoSeries();
            JournalBatch.Modify(true);
        end;
    end;

    local procedure InitializeSalesNoSeries()
    var
        SalesSetup: Record "Sales & Receivables Setup";
    begin
        SalesSetup.Get();
        EnsureDocumentNoSeries(SalesSetup."Order Nos.");
        EnsureDocumentNoSeries(SalesSetup."Invoice Nos.");
        EnsureDocumentNoSeries(SalesSetup."Credit Memo Nos.");
        EnsureDocumentNoSeries(SalesSetup."Posted Invoice Nos.");
        EnsureDocumentNoSeries(SalesSetup."Posted Credit Memo Nos.");
        EnsureDocumentNoSeries(SalesSetup."Posted Shipment Nos.");
        EnsureDocumentNoSeries(SalesSetup."Posted Prepmt. Inv. Nos.");
        EnsureDocumentNoSeries(SalesSetup."Posted Prepmt. Cr. Memo Nos.");
        SalesSetup.Modify();
    end;

    local procedure InitializePurchaseNoSeries()
    var
        PurchasesSetup: Record "Purchases & Payables Setup";
    begin
        PurchasesSetup.Get();
        EnsureDocumentNoSeries(PurchasesSetup."Order Nos.");
        EnsureDocumentNoSeries(PurchasesSetup."Invoice Nos.");
        EnsureDocumentNoSeries(PurchasesSetup."Credit Memo Nos.");
        EnsureDocumentNoSeries(PurchasesSetup."Posted Invoice Nos.");
        EnsureDocumentNoSeries(PurchasesSetup."Posted Credit Memo Nos.");
        EnsureDocumentNoSeries(PurchasesSetup."Posted Receipt Nos.");
        EnsureDocumentNoSeries(PurchasesSetup."Posted Prepmt. Inv. Nos.");
        EnsureDocumentNoSeries(PurchasesSetup."Posted Prepmt. Cr. Memo Nos.");
        PurchasesSetup.Modify();
    end;

    local procedure InitializeServiceNoSeries()
    var
        ServiceSetup: Record "Service Mgt. Setup";
    begin
        ServiceSetup.Get();
        EnsureDocumentNoSeries(ServiceSetup."Service Order Nos.");
        EnsureDocumentNoSeries(ServiceSetup."Service Invoice Nos.");
        EnsureDocumentNoSeries(ServiceSetup."Service Credit Memo Nos.");
        EnsureDocumentNoSeries(ServiceSetup."Service Item Nos.");
        EnsureDocumentNoSeries(ServiceSetup."Posted Service Shipment Nos.");
        EnsureDocumentNoSeries(ServiceSetup."Posted Service Invoice Nos.");
        EnsureDocumentNoSeries(ServiceSetup."Posted Serv. Credit Memo Nos.");
        ServiceSetup.Modify();
    end;

    local procedure EnsureDocumentNoSeries(var NoSeriesCode: Code[20])
    begin
        if NoSeriesCode = '' then
            NoSeriesCode := CreateDocumentNoSeries();
    end;

    local procedure CreateDocumentNoSeries(): Code[20]
    var
        NoSeries: Record "No. Series";
        NoSeriesLine: Record "No. Series Line";
        Prefix: Code[6];
    begin
        repeat
            Prefix := '91' + LibraryUtility.GenerateRandomNumericText(MaxStrLen(Prefix) - 2);
            NoSeriesLine.SetRange("Starting No.", Prefix + '0001');
        until NoSeriesLine.IsEmpty();
        NoSeriesLine.Reset();
        LibraryUtility.CreateNoSeries(NoSeries, true, true, false);
        LibraryUtility.CreateNoSeriesLine(NoSeriesLine, NoSeries.Code, Prefix + '0001', Prefix + '9999');
        exit(NoSeries.Code);
    end;

    procedure SetCompletedFeatureFixture()
#if not CLEAN30
    var
        FeatureKey: Record "Feature Key";
        Status: Record "Feature Data Update Status";
        FeatureManagementFacade: Codeunit "Feature Management Facade";
        UpgradeTag: Codeunit "Upgrade Tag";
        Tags: Codeunit "Banking Payments Tags FI";
#endif
    begin
#if not CLEAN30
        // Functional fixture only: this does not execute or prove data migration.
        FeatureKey.Get('BankingAndPaymentsFI');
        FeatureKey.Enabled := FeatureKey.Enabled::"All Users";
        FeatureKey.Modify();
        FeatureKey.TestField("Data Update Required", true);
        FeatureManagementFacade.GetFeatureDataUpdateStatus(FeatureKey, Status);
        Status."Data Update Required" := true;
        Status."Feature Status" := Status."Feature Status"::Complete;
        Status.Modify();
        if not UpgradeTag.HasUpgradeTag(Tags.GetMigrationTag()) then
            UpgradeTag.SetUpgradeTag(Tags.GetMigrationTag());
#endif
    end;

#if not CLEAN30
    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Banking Payments Feature FI", 'OnAfterCheckFeatureEnabled', '', false, false)]
    local procedure OverrideFeature(var IsEnabled: Boolean)
    begin
        IsEnabled := Enabled;
    end;
#endif
}
