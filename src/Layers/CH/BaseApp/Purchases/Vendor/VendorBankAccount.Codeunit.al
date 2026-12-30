// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Purchases.Vendor;

using Microsoft.Bank.BankAccount;
using Microsoft.Finance.GeneralLedger.Journal;
using Microsoft.Purchases.Document;
using Microsoft.Purchases.Payables;
using Microsoft.Purchases.Setup;
using System.Environment.Configuration;

codeunit 1384 "Vendor Bank Account"
{
    Access = Public;

    var
        MixedAccountsNameLbl: Label 'Different vendor bank accounts on applied entries';
        MixedAccountsDescriptionLbl: Label 'Warns when applied entries specify a different bank account from the payment.';
        MixedAccountsMsg: Label 'The applied entries have different vendor bank accounts. This payment goes to %1. To pay each entry to its own account, use separate payment lines or Suggest Vendor Payments.', Comment = '%1 = recipient bank account code';
        ChangedAccountNameLbl: Label 'Changed vendor bank account on an applied payment';
        ChangedAccountDescriptionLbl: Label 'Warns when you change the recipient bank account to one that differs from an applied entry.';
        ChangedAccountMsg: Label 'The payment no longer goes to the vendor bank account on the applied entry (%1).', Comment = '%1 = bank account code on the applied entry';
        DontShowAgainLbl: Label 'Don''t show again';
#if not CLEAN30
        FeatureKeyTok: Label 'InvoiceSpecificVendorBankAccount', Locked = true, MaxLength = 50;

    [Obsolete('The invoice-specific vendor bank account feature will always be enabled.', '30.0')]
    procedure IsInvoiceSpecificVendorBankAccountEnabled(): Boolean
    var
        FeatureManagementFacade: Codeunit "Feature Management Facade";
        IsEnabled: Boolean;
    begin
        IsEnabled := FeatureManagementFacade.IsEnabled(GetFeatureKey(), false);
        OnAfterIsInvoiceSpecificVendorBankAccountEnabled(IsEnabled);
        exit(IsEnabled);
    end;

    [Obsolete('The invoice-specific vendor bank account feature will always be enabled.', '30.0')]
    procedure GetFeatureKey(): Text[50]
    begin
        exit(FeatureKeyTok);
    end;

    [Obsolete('The invoice-specific vendor bank account feature will always be enabled.', '30.0')]
    [IntegrationEvent(false, false)]
    local procedure OnAfterIsInvoiceSpecificVendorBankAccountEnabled(var IsEnabled: Boolean)
    begin
    end;
#endif

    procedure GetCountryDefaultVendorBankAccount(): Enum "Default Vendor Bank Account"
    begin
        exit("Default Vendor Bank Account"::"Preferred Account");
    end;

    procedure GetDefaultVendorBankAccount(PurchaseHeader: Record "Purchase Header"): Code[20]
    var
        PurchasesPayablesSetup: Record "Purchases & Payables Setup";
        Vendor: Record Vendor;
        VendorBankAccount: Record "Vendor Bank Account";
    begin
        PurchasesPayablesSetup.Get();
        if not (PurchasesPayablesSetup."Default Vendor Bank Account" in
                ["Default Vendor Bank Account"::"Preferred Account", "Default Vendor Bank Account"::"Preferred or First Account"])
        then
            exit('');

        if not Vendor.Get(PurchaseHeader."Pay-to Vendor No.") then
            exit('');
        if (Vendor."Preferred Bank Account Code" <> '') or
           (PurchasesPayablesSetup."Default Vendor Bank Account" = "Default Vendor Bank Account"::"Preferred Account")
        then
            exit(Vendor."Preferred Bank Account Code");

        VendorBankAccount.SetRange("Vendor No.", Vendor."No.");
        if VendorBankAccount.FindFirst() then
            exit(VendorBankAccount.Code);
        exit('');
    end;

    /// <summary>
    /// Validates and saves an account belonging to the pay-to vendor on an open purchase document.
    /// </summary>
    procedure SetVendorBankAccount(var PurchaseHeader: Record "Purchase Header"; VendorBankAccountCode: Code[20])
#if not CLEAN30
    var
        FeatureDisabledErrorInfo: ErrorInfo;
        FeatureDisabledErr: Label 'Turn on the feature update "Invoice-specific vendor bank accounts" on the Feature Management page to store a vendor bank account on purchase documents.';
        OpenFeatureManagementLbl: Label 'Open Feature Management';
#endif
    begin
#if not CLEAN30
        if not IsInvoiceSpecificVendorBankAccountEnabled() then begin
            FeatureDisabledErrorInfo := ErrorInfo.Create(FeatureDisabledErr, false);
            FeatureDisabledErrorInfo.PageNo := Page::"Feature Management";
            FeatureDisabledErrorInfo.AddNavigationAction(OpenFeatureManagementLbl);
            Error(FeatureDisabledErrorInfo);
        end;
#endif
        PurchaseHeader.TestField(Status, PurchaseHeader.Status::Open);
        PurchaseHeader.Validate("Vendor Bank Account Code", VendorBankAccountCode);
        PurchaseHeader.Modify(true);
    end;

    procedure GetRecipientBankAccount(PurchaseHeader: Record "Purchase Header"): Code[20]
    begin
#if not CLEAN30
        if not IsInvoiceSpecificVendorBankAccountEnabled() then
            exit('');
#endif
        exit(PurchaseHeader."Vendor Bank Account Code");
    end;

    internal procedure UsePaymentBankAccount(BankPaymentType: Enum "Bank Payment Type"): Boolean
    begin
#if not CLEAN30
        if not IsInvoiceSpecificVendorBankAccountEnabled() then
            exit(false);
#endif
        exit(not (BankPaymentType in [BankPaymentType::"Computer Check", BankPaymentType::"Manual Check"]));
    end;

    procedure GetPaymentBankAccount(VendorLedgerEntry: Record "Vendor Ledger Entry"; BankPaymentType: Enum "Bank Payment Type"): Code[20]
    var
        Vendor: Record Vendor;
    begin
        if not UsePaymentBankAccount(BankPaymentType) then
            exit('');
        if VendorLedgerEntry."Recipient Bank Account" <> '' then
            exit(VendorLedgerEntry."Recipient Bank Account");

        Vendor.Get(VendorLedgerEntry."Vendor No.");
        exit(Vendor."Preferred Bank Account Code");
    end;

    procedure SetRecipientBankAccountFromApplication(var GenJournalLine: Record "Gen. Journal Line")
    var
        Vendor: Record Vendor;
        VendorLedgerEntry: Record "Vendor Ledger Entry";
        VendorNo: Code[20];
    begin
        if not GetPaymentVendor(GenJournalLine, VendorNo) then
            exit;
        if (GenJournalLine."Applies-to ID" = '') and (GenJournalLine."Applies-to Doc. No." = '') then begin
            if Vendor.Get(VendorNo) then
                SetPaymentRecipient(GenJournalLine, VendorNo, Vendor."Preferred Bank Account Code");
            exit;
        end;

        SetAppliedEntryFilters(VendorLedgerEntry, GenJournalLine, VendorNo);
        // Select by entry number before filtering out blanks: the first entry decides the account.
        VendorLedgerEntry.SetCurrentKey("Entry No.");
        if not VendorLedgerEntry.FindFirst() then
            exit;
        if VendorLedgerEntry."Recipient Bank Account" <> '' then
            SetPaymentRecipient(GenJournalLine, VendorNo, VendorLedgerEntry."Recipient Bank Account");
        if GenJournalLine."Applies-to ID" <> '' then
            if FindMismatchingAccount(VendorLedgerEntry, GenJournalLine."Recipient Bank Account") then
                NotifyMismatch(GenJournalLine, MixedAccountsId(), StrSubstNo(MixedAccountsMsg, GenJournalLine."Recipient Bank Account"));
    end;

    local procedure SetPaymentRecipient(var GenJournalLine: Record "Gen. Journal Line"; VendorNo: Code[20]; AccountCode: Code[20])
    var
        VendorBankAccount: Record "Vendor Bank Account";
    begin
        if GenJournalLine."Recipient Bank Account" = AccountCode then
            exit;

        // Validating the account here would check the previous application's ESR reference.
        GenJournalLine."Recipient Bank Account" := AccountCode;
        if VendorBankAccount.Get(VendorNo, AccountCode) then
            GenJournalLine."Payment Fee Code" := VendorBankAccount."Payment Fee Code"
        else
            GenJournalLine."Payment Fee Code" := GenJournalLine."Payment Fee Code"::" ";
    end;

    procedure CheckRecipientBankAccountMismatch(GenJournalLine: Record "Gen. Journal Line")
    var
        VendorLedgerEntry: Record "Vendor Ledger Entry";
        VendorNo: Code[20];
    begin
        if (GenJournalLine."Applies-to ID" = '') and (GenJournalLine."Applies-to Doc. No." = '') then
            exit;
        if not GetPaymentVendor(GenJournalLine, VendorNo) then
            exit;

        SetAppliedEntryFilters(VendorLedgerEntry, GenJournalLine, VendorNo);
        if FindMismatchingAccount(VendorLedgerEntry, GenJournalLine."Recipient Bank Account") then
            NotifyMismatch(GenJournalLine, ChangedAccountId(), StrSubstNo(ChangedAccountMsg, VendorLedgerEntry."Recipient Bank Account"));
    end;

    local procedure GetPaymentVendor(GenJournalLine: Record "Gen. Journal Line"; var VendorNo: Code[20]): Boolean
    var
        AccountType: Enum "Gen. Journal Account Type";
    begin
        if GenJournalLine."Document Type" <> GenJournalLine."Document Type"::Payment then
            exit(false);
        GenJournalLine.GetAccTypeAndNo(GenJournalLine, AccountType, VendorNo);
        if (AccountType <> AccountType::Vendor) or (VendorNo = '') then
            exit(false);
#if not CLEAN30
        if not IsInvoiceSpecificVendorBankAccountEnabled() then
            exit(false);
#endif
        exit(true);
    end;

    local procedure SetAppliedEntryFilters(var VendorLedgerEntry: Record "Vendor Ledger Entry"; GenJournalLine: Record "Gen. Journal Line"; VendorNo: Code[20])
    begin
        VendorLedgerEntry.SetLoadFields("Recipient Bank Account");
        VendorLedgerEntry.SetRange("Vendor No.", VendorNo);
        VendorLedgerEntry.SetRange(Open, true);
        if GenJournalLine."Applies-to ID" <> '' then
            VendorLedgerEntry.SetRange("Applies-to ID", GenJournalLine."Applies-to ID")
        else begin
            VendorLedgerEntry.SetRange("Document Type", GenJournalLine."Applies-to Doc. Type");
            VendorLedgerEntry.SetRange("Document No.", GenJournalLine."Applies-to Doc. No.");
        end;
    end;

    local procedure FindMismatchingAccount(var VendorLedgerEntry: Record "Vendor Ledger Entry"; RecipientBankAccount: Code[20]): Boolean
    begin
        VendorLedgerEntry.SetFilter("Recipient Bank Account", '<>%1&<>%2', '', RecipientBankAccount);
        exit(VendorLedgerEntry.FindFirst());
    end;

    local procedure NotifyMismatch(GenJournalLine: Record "Gen. Journal Line"; NotificationId: Guid; MessageText: Text)
    var
        MyNotifications: Record "My Notifications";
        NotificationLifecycleMgt: Codeunit "Notification Lifecycle Mgt.";
        AccountNotification: Notification;
    begin
        if not GuiAllowed() then
            exit;
        if not MyNotifications.IsEnabled(NotificationId) then
            exit;
        AccountNotification.Id := NotificationId;
        AccountNotification.Scope := NotificationScope::LocalScope;
        AccountNotification.Message := MessageText;
        AccountNotification.AddAction(DontShowAgainLbl, Codeunit::"Vendor Bank Account", 'DisableAccountNotification');
        NotificationLifecycleMgt.SendNotification(AccountNotification, GenJournalLine.RecordId());
    end;

    procedure DisableAccountNotification(AccountNotification: Notification)
    var
        MyNotifications: Record "My Notifications";
    begin
        if not (AccountNotification.Id in [MixedAccountsId(), ChangedAccountId()]) then
            exit;
        if not MyNotifications.Disable(AccountNotification.Id) then
            if AccountNotification.Id = MixedAccountsId() then
                MyNotifications.InsertDefault(MixedAccountsId(), MixedAccountsNameLbl, MixedAccountsDescriptionLbl, false)
            else
                MyNotifications.InsertDefault(ChangedAccountId(), ChangedAccountNameLbl, ChangedAccountDescriptionLbl, false);
    end;

    [EventSubscriber(ObjectType::Page, Page::"My Notifications", 'OnInitializingNotificationWithDefaultState', '', false, false)]
    local procedure InitializeAccountNotifications()
    var
        MyNotifications: Record "My Notifications";
    begin
#if not CLEAN30
        if not IsInvoiceSpecificVendorBankAccountEnabled() then
            exit;
#endif
        MyNotifications.InsertDefault(MixedAccountsId(), MixedAccountsNameLbl, MixedAccountsDescriptionLbl, true);
        MyNotifications.InsertDefault(ChangedAccountId(), ChangedAccountNameLbl, ChangedAccountDescriptionLbl, true);
    end;

    local procedure MixedAccountsId(): Guid
    begin
        exit('0f2a12c0-53c4-4e78-9520-31d0643947e6');
    end;

    local procedure ChangedAccountId(): Guid
    begin
        exit('92d1ff3d-7f9e-460b-8745-73fbdf21308b');
    end;
}
