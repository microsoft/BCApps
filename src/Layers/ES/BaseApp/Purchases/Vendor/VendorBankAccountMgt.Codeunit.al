// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Purchases.Vendor;

using Microsoft.Bank.BankAccount;
using Microsoft.Purchases.Document;
using Microsoft.Purchases.Payables;
using Microsoft.Purchases.Setup;
#if not CLEAN30
using System.Environment.Configuration;
#endif

codeunit 1384 "Vendor Bank Account Mgt."
{
    Access = Public;

#if not CLEAN30
    var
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

    procedure GetRecipientBankAccount(PurchaseHeader: Record "Purchase Header"): Code[20]
    begin
#if not CLEAN30
        if not IsInvoiceSpecificVendorBankAccountEnabled() then
            exit(PurchaseHeader."Vendor Bank Acc. Code");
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
}
