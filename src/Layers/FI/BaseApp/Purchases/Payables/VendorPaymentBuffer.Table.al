// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Purchases.Payables;

using Microsoft.Bank.BankAccount;
using Microsoft.Finance.Currency;
using Microsoft.Finance.Dimension;
using Microsoft.Finance.GeneralLedger.Journal;
using Microsoft.Purchases.History;
using Microsoft.Purchases.Remittance;
using Microsoft.Purchases.Vendor;

table 475 "Vendor Payment Buffer"
{
    Caption = 'Vendor Payment Buffer';
    ReplicateData = false;
    TableType = Temporary;
    DataClassification = CustomerContent;

    fields
    {
        field(1; "Vendor No."; Code[20])
        {
            Caption = 'Vendor No.';
            DataClassification = SystemMetadata;
            TableRelation = Vendor;
        }
        field(2; "Currency Code"; Code[10])
        {
            Caption = 'Currency Code';
            DataClassification = SystemMetadata;
            TableRelation = Currency;
        }
        field(3; "Vendor Ledg. Entry No."; BigInteger)
        {
            Caption = 'Vendor Ledg. Entry No.';
            DataClassification = SystemMetadata;
            TableRelation = "Vendor Ledger Entry";
        }
        field(4; "Dimension Entry No."; Integer)
        {
            Caption = 'Dimension Entry No.';
            DataClassification = SystemMetadata;
        }
        field(5; "Global Dimension 1 Code"; Code[20])
        {
            CaptionClass = '1,1,1';
            Caption = 'Global Dimension 1 Code';
            DataClassification = SystemMetadata;
            TableRelation = "Dimension Value".Code where("Global Dimension No." = const(1));
        }
        field(6; "Global Dimension 2 Code"; Code[20])
        {
            CaptionClass = '1,1,2';
            Caption = 'Global Dimension 2 Code';
            DataClassification = SystemMetadata;
            TableRelation = "Dimension Value".Code where("Global Dimension No." = const(2));
        }
        field(7; "Document No."; Code[20])
        {
            Caption = 'Document No.';
            DataClassification = SystemMetadata;
        }
        field(8; Amount; Decimal)
        {
            AutoFormatType = 1;
            AutoFormatExpression = "Currency Code";
            Caption = 'Amount';
            DataClassification = SystemMetadata;
        }
        field(9; "Vendor Ledg. Entry Doc. Type"; Enum "Gen. Journal Document Type")
        {
            Caption = 'Vendor Ledg. Entry Doc. Type';
            DataClassification = SystemMetadata;
        }
        field(10; "Vendor Ledg. Entry Doc. No."; Code[20])
        {
            Caption = 'Vendor Ledg. Entry Doc. No.';
            DataClassification = SystemMetadata;
        }
        field(11; "Vendor Posting Group"; Code[20])
        {
            Caption = 'Vendor Posting Group';
            DataClassification = SystemMetadata;
        }
        field(20; "Ledg. Entry System Id"; Guid)
        {
            Caption = 'Ledg. Entry System Id';
            DataClassification = SystemMetadata;
        }
        field(170; "Creditor No."; Code[20])
        {
            Caption = 'Creditor No.';
            DataClassification = SystemMetadata;
            TableRelation = "Vendor Ledger Entry"."Creditor No." where("Entry No." = field("Vendor Ledg. Entry No."));
        }
        field(171; "Payment Reference"; Code[50])
        {
            Caption = 'Payment Reference';
            DataClassification = SystemMetadata;
            TableRelation = "Vendor Ledger Entry"."Payment Reference" where("Entry No." = field("Vendor Ledg. Entry No."));
        }
        field(172; "Payment Method Code"; Code[10])
        {
            Caption = 'Payment Method Code';
            DataClassification = SystemMetadata;
            TableRelation = "Vendor Ledger Entry"."Payment Method Code" where("Vendor No." = field("Vendor No."));
        }
        field(173; "Applies-to Ext. Doc. No."; Code[35])
        {
            Caption = 'Applies-to Ext. Doc. No.';
            DataClassification = SystemMetadata;
        }
        field(288; "Recipient Bank Account"; Code[20])
        {
            Caption = 'Recipient Bank Account';
            DataClassification = CustomerContent;
            TableRelation = "Vendor Bank Account".Code where("Vendor No." = field("Vendor No."));
        }
        field(290; "Exported to Payment File"; Boolean)
        {
            Caption = 'Exported to Payment File';
            DataClassification = SystemMetadata;
            Editable = false;
        }
        field(480; "Dimension Set ID"; Integer)
        {
            Caption = 'Dimension Set ID';
            DataClassification = SystemMetadata;
            Editable = false;
            TableRelation = "Dimension Set Entry";
        }
        field(1000; "Remit-to Code"; Code[20])
        {
            Caption = 'Remit-to Code';
            DataClassification = SystemMetadata;
            TableRelation = "Remit Address".Code where("Vendor No." = field("Vendor No."));
        }
        field(32000000; "Message Type"; Option)
        {
            Caption = 'Message Type';
            InitValue = "Reference No.";
            OptionCaption = 'Reference No.,Invoice Information,Message,Long Message,Tax Message';
            OptionMembers = "Reference No.","Invoice Information",Message,"Long Message","Tax Message";
            DataClassification = SystemMetadata;
        }
        field(32000001; "Invoice Message"; Text[250])
        {
            Caption = 'Invoice Message';
            DataClassification = SystemMetadata;
        }
        field(32000002; "Invoice Message 2"; Text[250])
        {
            Caption = 'Invoice Message 2';
            DataClassification = SystemMetadata;
        }
        field(32000003; "Payment Date"; Date)
        {
            Caption = 'Payment Date';
            DataClassification = SystemMetadata;
        }
        field(32000004; "Bal. Account No."; Code[20])
        {
            Caption = 'Bal. Account No.';
            DataClassification = SystemMetadata;
        }
        field(32000005; "Attached to Line No."; Integer)
        {
            Caption = 'Attached to Line No.';
            DataClassification = SystemMetadata;
        }
    }

    keys
    {
        key(Key1; "Vendor No.", "Currency Code", "Vendor Ledg. Entry No.", "Dimension Entry No.", "Remit-to Code", "Recipient Bank Account")
        {
            Clustered = true;
        }
        key(Key2; "Document No.")
        {
        }
        key(Key3; "Document No.", "Bal. Account No.")
        {
        }
        key(Key4; "Payment Date", "Vendor No.", "Document No.")
        {
        }
    }

    fieldgroups
    {
    }

    procedure CopyFieldsFromVendorLedgerEntry(VendorLedgerEntry: Record "Vendor Ledger Entry")
    begin
        "Creditor No." := VendorLedgerEntry."Creditor No.";
        "Payment Reference" := VendorLedgerEntry."Payment Reference";
        "Exported to Payment File" := VendorLedgerEntry."Exported to Payment File";
        "Applies-to Ext. Doc. No." := VendorLedgerEntry."External Document No.";
        "Vendor Posting Group" := VendorLedgerEntry."Vendor Posting Group";
        "Remit-to Code" := VendorLedgerEntry."Remit-to Code";

        OnCopyFieldsFromVendorLedgerEntry(VendorLedgerEntry, Rec);
        OnAfterCopyFieldsFromVendorLedgerEntry(VendorLedgerEntry, Rec);
    end;

    internal procedure AddEntryToPayment(var EntriesByPayment: Dictionary of [RecordId, Dictionary of [BigInteger, Decimal]]; VendorLedgerEntry: Record "Vendor Ledger Entry")
    var
        AmountsToApply: Dictionary of [BigInteger, Decimal];
    begin
        if not EntriesByPayment.Get(RecordId(), AmountsToApply) then
            EntriesByPayment.Add(RecordId(), AmountsToApply);
        AmountsToApply.Add(VendorLedgerEntry."Entry No.", VendorLedgerEntry."Remaining Amount");
    end;

    internal procedure CheckPaymentApplicationId()
    var
        Vendor: Record Vendor;
        VendorLedgerEntry: Record "Vendor Ledger Entry";
        ApplicationIdInUseErr: Label 'Applies-to ID %1 is already in use for vendor %2. Choose a different starting document number.', Comment = '%1 = proposed payment document number, %2 = vendor number';
    begin
        TestField("Document No.");
        // Posting identifies an application by vendor and ID, even across journal batches.
        Vendor.ReadIsolation(IsolationLevel::UpdLock);
        Vendor.Get("Vendor No.");
        VendorLedgerEntry.SetRange("Vendor No.", "Vendor No.");
        VendorLedgerEntry.SetRange("Applies-to ID", "Document No.");
        VendorLedgerEntry.SetRange(Open, true);
        if not VendorLedgerEntry.IsEmpty() then
            Error(ApplicationIdInUseErr, "Document No.", "Vendor No.");
    end;

    internal procedure PrepareEntryToApply(var EntryToApply: Record "Vendor Ledger Entry"; EntryNo: BigInteger; RemainingAmount: Decimal; BankPaymentType: Enum "Bank Payment Type")
    var
        PurchInvHeader: Record "Purch. Inv. Header";
        SourceEntry: Record "Vendor Ledger Entry";
        VendorBankAccount: Codeunit "Vendor Bank Account";
        AccountChangedErr: Label 'The recipient bank account for vendor ledger entry %1 has changed. Create the payment again.', Comment = '%1 = vendor ledger entry number';
    begin
        // Match Vend. Entry-Edit's lock order: posted invoice before ledger entry.
        SourceEntry.SetLoadFields("Document Type", "Document No.");
        SourceEntry.ReadIsolation(IsolationLevel::ReadCommitted);
        SourceEntry.Get(EntryNo);
        if SourceEntry."Document Type" = SourceEntry."Document Type"::Invoice then begin
            PurchInvHeader.ReadIsolation(IsolationLevel::UpdLock);
            if PurchInvHeader.Get(SourceEntry."Document No.") then;
        end;

        EntryToApply.ReadIsolation(IsolationLevel::UpdLock);
        EntryToApply.Get(EntryNo);
        EntryToApply.TestField(Open);
        EntryToApply.TestField("Applies-to ID", '');
        EntryToApply.TestField("Applying Entry", false);
        EntryToApply.CalcFields("Remaining Amount");
        EntryToApply.TestField("Remaining Amount", RemainingAmount);
        if VendorBankAccount.GetPaymentBankAccount(EntryToApply, BankPaymentType) <> "Recipient Bank Account" then
            Error(AccountChangedErr, EntryNo);
        EntryToApply."Applies-to ID" := "Document No.";
    end;

    procedure CopyFieldsToGenJournalLine(var GenJournalLine: Record "Gen. Journal Line")
    begin
        GenJournalLine."Creditor No." := "Creditor No.";
        GenJournalLine."Payment Reference" := "Payment Reference";
        GenJournalLine."Exported to Payment File" := "Exported to Payment File";
        GenJournalLine."Applies-to Ext. Doc. No." := "Applies-to Ext. Doc. No.";
        GenJournalLine."Posting Group" := "Vendor Posting Group";
        GenJournalLine."Remit-to Code" := "Remit-to Code";
        if "Recipient Bank Account" <> '' then
            GenJournalLine.Validate("Recipient Bank Account", "Recipient Bank Account");

        OnCopyFieldsToGenJournalLine(Rec, GenJournalLine);
        OnAfterCopyFieldsToGenJournalLine(Rec, GenJournalLine);
    end;

    [IntegrationEvent(false, false)]
    local procedure OnCopyFieldsFromVendorLedgerEntry(VendorLedgerEntrySource: Record "Vendor Ledger Entry"; var PaymentBufferTarget: Record "Vendor Payment Buffer")
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnCopyFieldsToGenJournalLine(PaymentBufferSource: Record "Vendor Payment Buffer"; var GenJournalLineTarget: Record "Gen. Journal Line")
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnAfterCopyFieldsFromVendorLedgerEntry(VendorLedgerEntrySource: Record "Vendor Ledger Entry"; var VendorPaymentBufferTarget: Record "Vendor Payment Buffer")
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnAfterCopyFieldsToGenJournalLine(VendorPaymentBufferSource: Record "Vendor Payment Buffer"; var GenJournalLineTarget: Record "Gen. Journal Line")
    begin
    end;
}
