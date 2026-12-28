// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Purchases.History;

using Microsoft.Purchases.Payables;
#if not CLEAN30
using Microsoft.Purchases.Vendor;
#endif

codeunit 1405 "Purch. Inv. Header - Edit"
{
    Permissions = TableData "Purch. Inv. Header" = rm;
    TableNo = "Purch. Inv. Header";

    trigger OnRun()
    var
        PurchInvHeader: Record "Purch. Inv. Header";
#if not CLEAN30
        VendorBankAccountMgt: Codeunit "Vendor Bank Account Mgt.";
#endif
        BankAccountChanged: Boolean;
        BankAccountChangedErr: Label 'The vendor bank account has changed since you opened this invoice. Reopen the invoice and try again.';
    begin
        PurchInvHeader.Copy(Rec);
        PurchInvHeader.ReadIsolation(IsolationLevel::UpdLock);
        PurchInvHeader.Find();
        PurchInvHeader."Payment Reference" := Rec."Payment Reference";
        PurchInvHeader."Payment Method Code" := Rec."Payment Method Code";
        BankAccountChanged := (PurchInvHeader."Vendor Bank Account Code" <> Rec."Vendor Bank Account Code") and
                              (not HasOriginalVendorBankAccount or (OriginalVendorBankAccount <> Rec."Vendor Bank Account Code"));
#if not CLEAN30
        if BankAccountChanged then
            BankAccountChanged := VendorBankAccountMgt.IsInvoiceSpecificVendorBankAccountEnabled();
#endif
        if BankAccountChanged then begin
            if HasOriginalVendorBankAccount and (OriginalVendorBankAccount <> PurchInvHeader."Vendor Bank Account Code") then
                Error(BankAccountChangedErr);
            PurchInvHeader.Validate("Vendor Bank Account Code", Rec."Vendor Bank Account Code");
        end;
        PurchInvHeader."Creditor No." := Rec."Creditor No.";
        PurchInvHeader."Ship-to Code" := Rec."Ship-to Code";
        PurchInvHeader."Posting Description" := Rec."Posting Description";
        PurchInvHeader."Dispute Status" := Rec."Dispute Status";
        OnBeforePurchInvHeaderModify(PurchInvHeader, Rec);
        PurchInvHeader.TestField("No.", Rec."No.");
        PurchInvHeader.Modify();
        Rec.Copy(PurchInvHeader);

        UpdateVendorLedgerEntry(Rec, BankAccountChanged);

        OnRunOnAfterPurchInvHeaderEdit(Rec);
    end;

    var
        OriginalVendorBankAccount: Code[20];
        HasOriginalVendorBankAccount: Boolean;

    internal procedure SetOriginalVendorBankAccount(AccountCode: Code[20])
    begin
        OriginalVendorBankAccount := AccountCode;
        HasOriginalVendorBankAccount := true;
    end;

    local procedure UpdateVendorLedgerEntry(PurchInvHeader: Record "Purch. Inv. Header"; BankAccountChanged: Boolean)
    var
        VendorLedgerEntry: Record "Vendor Ledger Entry";
        VendEntryEdit: Codeunit "Vend. Entry-Edit";
    begin
        if not GetVendorLedgerEntry(VendorLedgerEntry, PurchInvHeader) then
            exit;
        VendorLedgerEntry."Payment Method Code" := PurchInvHeader."Payment Method Code";
        if BankAccountChanged and VendorLedgerEntry.Open then
            VendorLedgerEntry."Recipient Bank Account" := PurchInvHeader."Vendor Bank Account Code";
        VendorLedgerEntry."Payment Reference" := PurchInvHeader."Payment Reference";
        VendorLedgerEntry."Creditor No." := PurchInvHeader."Creditor No.";
        VendorLedgerEntry.Description := PurchInvHeader."Posting Description";
        VendorLedgerEntry."Dispute Status" := PurchInvHeader."Dispute Status";
        OnBeforeUpdateVendorLedgerEntryAfterSetValues(VendorLedgerEntry, PurchInvHeader);
        VendEntryEdit.SetCalledFromPurchaseInvoice(true);
        VendEntryEdit.Run(VendorLedgerEntry);
    end;

    local procedure GetVendorLedgerEntry(var VendorLedgerEntry: Record "Vendor Ledger Entry"; PurchInvHeader: Record "Purch. Inv. Header"): Boolean
    begin
        if PurchInvHeader."Vendor Ledger Entry No." = 0 then
            exit(false);
        VendorLedgerEntry.ReadIsolation(IsolationLevel::UpdLock);
        exit(VendorLedgerEntry.Get(PurchInvHeader."Vendor Ledger Entry No."));
    end;

    [IntegrationEvent(false, false)]
    local procedure OnBeforePurchInvHeaderModify(var PurchInvHeader: Record "Purch. Inv. Header"; PurchInvHeaderRec: Record "Purch. Inv. Header")
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnBeforeUpdateVendorLedgerEntryAfterSetValues(var VendorLedgerEntry: Record "Vendor Ledger Entry"; PurchInvHeader: Record "Purch. Inv. Header")
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnRunOnAfterPurchInvHeaderEdit(var PurchInvHeader: Record "Purch. Inv. Header")
    begin
    end;
}

