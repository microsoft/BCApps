// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Finance.CashDesk;

using Microsoft.Finance;
using Microsoft.Finance.GeneralLedger.Posting;
#if not CLEAN30
using Microsoft.Finance.VAT.Ledger;
#endif
using Microsoft.Sales.Receivables;

codeunit 31083 "EET Management CZP"
{
    Permissions = tabledata "Posted Cash Document Hdr. CZP" = rm,
                  tabledata "EET Entry CZL" = rimd;

    var
        EETManagementCZL: Codeunit "EET Management CZL";
        LinesWithDifferentCustomersErr: Label 'There are lines with different customers.';
        EntryDescriptionTxt: Label '%1 %2', Comment = '%1 = Applied Document Type;%2 = Applied Document No.';

    local procedure CheckEETTransaction(CashDocumentHeaderCZP: Record "Cash Document Header CZP"): Boolean
    begin
        exit(EETManagementCZL.IsEETEnabled() and CashDocumentHeaderCZP.IsEETTransaction());
    end;

    procedure CheckCashDocument(var CashDocumentHeaderCZP: Record "Cash Document Header CZP")
    var
        CashDocumentLineCZP: Record "Cash Document Line CZP";
        CustomerNo: Code[20];
        NoOfLines: Integer;
        IsHandled: Boolean;
    begin
        OnBeforeCheckCashDocument(CashDocumentHeaderCZP, IsHandled);
        if IsHandled then
            exit;
        if not CheckEETTransaction(CashDocumentHeaderCZP) then
            exit;

        SetFilterCashDocumentLine(CashDocumentHeaderCZP, CashDocumentLineCZP);
        NoOfLines := CashDocumentLineCZP.Count();

        // All lines must be of EET
        CashDocumentLineCZP.SetRange("EET Transaction", true);
        if CashDocumentLineCZP.Count() < NoOfLines then begin
            CashDocumentLineCZP.SetRange("EET Transaction", false);
            CashDocumentLineCZP.FindFirst();
            CashDocumentLineCZP.TestField("EET Transaction");
        end;

        // If there is a line with cash desk event then all lines must be of cash desk event
        CashDocumentLineCZP.SetFilter("Cash Desk Event", '<>%1', '');
        if not CashDocumentLineCZP.IsEmpty() then
            if CashDocumentLineCZP.Count() < NoOfLines then begin
                CashDocumentLineCZP.SetRange("Cash Desk Event", '');
                CashDocumentLineCZP.FindFirst();
                CashDocumentLineCZP.TestField("Cash Desk Event");
            end;

        // If there is a line without cash desk event then must be with customer account type
        CashDocumentLineCZP.SetRange("Cash Desk Event", '');
        CashDocumentLineCZP.SetFilter("Account Type", '<>%1', CashDocumentLineCZP."Account Type"::Customer);
        if CashDocumentLineCZP.FindFirst() then
            CashDocumentLineCZP.TestField("Account Type", CashDocumentLineCZP."Account Type"::Customer);

        // Each line with customer account type must not exceed the original amount of the applied customer ledger entry and must belong to the same customer.
        CashDocumentLineCZP.SetRange("Cash Desk Event");
        CashDocumentLineCZP.SetRange("Account Type", CashDocumentLineCZP."Account Type"::Customer);
        if CashDocumentLineCZP.FindSet() then begin
            CustomerNo := CashDocumentLineCZP."Account No.";
            repeat
                if CashDocumentLineCZP."Account No." <> CustomerNo then
                    Error(LinesWithDifferentCustomersErr);
                if CashDocumentLineCZP."Applies-To Doc. No." <> '' then
                    CheckLineWithAppliedDocument(CashDocumentLineCZP, GetAppliedDocumentAmount(CashDocumentLineCZP));
            until CashDocumentLineCZP.Next() = 0;
        end
    end;

    local procedure CheckLineWithAppliedDocument(CashDocumentLineCZP: Record "Cash Document Line CZP"; AppliedDocumentAmount: Decimal)
    var
        IsHandled: Boolean;
    begin
        OnBeforeCheckLineWithAppliedDocument(CashDocumentLineCZP, AppliedDocumentAmount, IsHandled);
        if IsHandled then
            exit;
        if CashDocumentLineCZP."Amount Including VAT" > AppliedDocumentAmount then
            CashDocumentLineCZP.TestField("Amount Including VAT", AppliedDocumentAmount);
    end;

    local procedure GetAppliedDocumentAmount(CashDocumentLineCZP: Record "Cash Document Line CZP") AppliedDocumentAmount: Decimal
    var
        CustLedgerEntry: Record "Cust. Ledger Entry";
        IsHandled: Boolean;
    begin
        OnBeforeGetAppliedDocumentAmount(CashDocumentLineCZP, AppliedDocumentAmount, IsHandled);
        if IsHandled then
            exit(AppliedDocumentAmount);
        if FindCustLedgerEntryForAppliedDocument(CashDocumentLineCZP, CustLedgerEntry) then
            AppliedDocumentAmount := CalculateOriginalAmount(CustLedgerEntry, false);

        OnAfterGetAppliedDocumentAmount(CashDocumentLineCZP, AppliedDocumentAmount);
    end;

    local procedure CalculateOriginalAmount(CustLedgerEntry: Record "Cust. Ledger Entry"; UseLCY: Boolean): Decimal
    begin
        if UseLCY then begin
            CustLedgerEntry.CalcFields("Original Amt. (LCY)");
            exit(Abs(CustLedgerEntry."Original Amt. (LCY)"));
        end;
        CustLedgerEntry.CalcFields("Original Amount");
        exit(Abs(CustLedgerEntry."Original Amount"));
    end;

    procedure CreateEETEntry(CashDocumentHeaderCZP: Record "Cash Document Header CZP"; PostedCashDocumentHdrCZP: Record "Posted Cash Document Hdr. CZP"): Integer
    var
        CashDocumentLineCZP: Record "Cash Document Line CZP";
        PostedCashDocumentLineCZP: Record "Posted Cash Document Line CZP";
        EETCashRegisterCZL: Record "EET Cash Register CZL";
        EETEntryCZL: Record "EET Entry CZL";
        IsHandled: Boolean;
        CreatedEETEntryNo: Integer;
    begin
        OnBeforeCreateEETEntry(CashDocumentHeaderCZP, PostedCashDocumentHdrCZP, CreatedEETEntryNo, IsHandled);
        if IsHandled then
            exit(CreatedEETEntryNo);

        CashDocumentHeaderCZP.FindEETCashRegister(EETCashRegisterCZL);
        EETCashRegisterCZL.TestField("Receipt Serial Nos.");

        EETEntryCZL.Init();
        EETEntryCZL."Cash Register Type" := EETEntryCZL."Cash Register Type"::"Cash Desk";
        EETEntryCZL."Cash Register No." := PostedCashDocumentHdrCZP."Cash Desk No.";
        EETEntryCZL."Document No." := PostedCashDocumentHdrCZP."No.";
        EETEntryCZL."Business Premises Code" := EETCashRegisterCZL."Business Premises Code";
        EETEntryCZL."Cash Register Code" := EETCashRegisterCZL.Code;

        SetFilterCashDocumentLine(CashDocumentHeaderCZP, CashDocumentLineCZP);
        CashDocumentLineCZP.SetFilter("Applies-To Doc. No.", '<>%1', '');
        if CashDocumentLineCZP.Count() = 1 then begin
            CashDocumentLineCZP.FindFirst();
            EETEntryCZL."Applied Document Type" := GetAppliedDocumentType(CashDocumentLineCZP);
            EETEntryCZL."Applied Document No." := GetAppliedDocumentNo(CashDocumentLineCZP);
        end;

        // Calculate amounts
        PostedCashDocumentHdrCZP.CalcFields("Amount Including VAT (LCY)");
        EETEntryCZL."Total Sales Amount" := -CashDocumentHeaderCZP.SignAmount() * PostedCashDocumentHdrCZP."Amount Including VAT (LCY)";

        PostedCashDocumentLineCZP.Reset();
        PostedCashDocumentLineCZP.SetRange("Cash Desk No.", PostedCashDocumentHdrCZP."Cash Desk No.");
        PostedCashDocumentLineCZP.SetRange("Cash Document No.", PostedCashDocumentHdrCZP."No.");
        PostedCashDocumentLineCZP.SetFilter("Amount Type", '<>%1', PostedCashDocumentLineCZP."Amount Type"::" ");
        PostedCashDocumentLineCZP.SetLoadFields("Amount Type", "Amount Including VAT (LCY)");
        if PostedCashDocumentLineCZP.FindSet() then
            repeat
                case PostedCashDocumentLineCZP."Amount Type" of
                    PostedCashDocumentLineCZP."Amount Type"::Settlement:
                        EETEntryCZL."Amt. For Subseq. Draw/Settle" += -CashDocumentHeaderCZP.SignAmount() * PostedCashDocumentLineCZP."Amount Including VAT (LCY)";
                    PostedCashDocumentLineCZP."Amount Type"::Drawing:
                        EETEntryCZL."Amt. Subseq. Drawn/Settled" += -CashDocumentHeaderCZP.SignAmount() * PostedCashDocumentLineCZP."Amount Including VAT (LCY)";
                end;
            until PostedCashDocumentLineCZP.Next() = 0;

        EETEntryCZL."Amt. For Subseq. Draw/Settle" := Round(EETEntryCZL."Amt. For Subseq. Draw/Settle", 1);
        EETEntryCZL."Amt. Subseq. Drawn/Settled" := Round(EETEntryCZL."Amt. Subseq. Drawn/Settled", 1);
        EETEntryCZL.RoundAmounts();
        EETEntryCZL.Description := CopyStr(PostedCashDocumentHdrCZP."Payment Purpose", 1, MaxStrLen(EETEntryCZL.Description));
        if EETEntryCZL."Applied Document No." <> '' then
            EETEntryCZL.Description := StrSubstNo(EntryDescriptionTxt, EETEntryCZL."Applied Document Type", EETEntryCZL."Applied Document No.");

        OnCreateEETEntryOnBeforeInsertEETEntry(CashDocumentHeaderCZP, PostedCashDocumentHdrCZP, EETEntryCZL);
        EETEntryCZL.Insert(true);
        exit(EETEntryCZL."Entry No.");
    end;

    local procedure GetAppliedDocumentType(CashDocumentLineCZP: Record "Cash Document Line CZP") EETAppliedDocumentTypeCZL: Enum "EET Applied Document Type CZL"
    begin
        case true of
            CashDocumentLineCZP.IsInvoicePayment():
                EETAppliedDocumentTypeCZL := EETAppliedDocumentTypeCZL::Invoice;
            CashDocumentLineCZP.IsCreditMemoRefund():
                EETAppliedDocumentTypeCZL := EETAppliedDocumentTypeCZL::"Credit Memo";
            else
                OnGetAppliedDocumentType(CashDocumentLineCZP, EETAppliedDocumentTypeCZL);
        end;
    end;

    local procedure GetAppliedDocumentNo(CashDocumentLineCZP: Record "Cash Document Line CZP") AppliedDocumentNo: Code[20]
    begin
        AppliedDocumentNo := CashDocumentLineCZP."Applies-To Doc. No.";

        OnGetAppliedDocumentNo(CashDocumentLineCZP, AppliedDocumentNo);
    end;

    local procedure FindCustLedgerEntryForAppliedDocument(CashDocumentLineCZP: Record "Cash Document Line CZP"; var CustLedgerEntry: Record "Cust. Ledger Entry"): Boolean
    begin
        if CashDocumentLineCZP."Applies-To Doc. No." = '' then
            exit(false);
        SetFilterCustLedgerEntryForAppliedDocument(CashDocumentLineCZP, CustLedgerEntry);
        exit(CustLedgerEntry.FindFirst());
    end;

    local procedure SetFilterCashDocumentLine(CashDocumentHeaderCZP: Record "Cash Document Header CZP"; var CashDocumentLineCZP: Record "Cash Document Line CZP")
    begin
        CashDocumentLineCZP.Reset();
        CashDocumentLineCZP.SetRange("Cash Desk No.", CashDocumentHeaderCZP."Cash Desk No.");
        CashDocumentLineCZP.SetRange("Cash Document No.", CashDocumentHeaderCZP."No.");
        CashDocumentLineCZP.SetRange("System-Created Entry", false);
        CashDocumentLineCZP.SetFilter(Amount, '<>0');
    end;

    local procedure SetFilterCustLedgerEntryForAppliedDocument(CashDocumentLineCZP: Record "Cash Document Line CZP"; var CustLedgerEntry: Record "Cust. Ledger Entry")
    begin
        CustLedgerEntry.SetRange("Document Type", CashDocumentLineCZP."Applies-To Doc. Type");
        CustLedgerEntry.SetRange("Document No.", CashDocumentLineCZP."Applies-To Doc. No.");
        CustLedgerEntry.SetRange("Customer No.", CashDocumentLineCZP."Account No.");
        CustLedgerEntry.SetRange("Currency Code", CashDocumentLineCZP."Currency Code");
    end;

    procedure CheckCashDocumentAction(CashDeskNo: Code[20]; CashDocumentAction: Enum "Cash Document Action CZP")
    var
        EETCashRegisterCZL: Record "EET Cash Register CZL";
        EETDocReleaseDeniedErr: Label 'Cash desk %1 is set up as EET cash register. Cash documents for this EET cash register is not possible release only.\Cash document action must not be set up to value "Release", "Release and Print" or "Release and Send".', Comment = '%1 = cash desk code';
    begin
        if CashDeskNo = '' then
            exit;
        if (CashDocumentAction in [CashDocumentAction::Release, CashDocumentAction::"Release and Print", CashDocumentAction::"Release and Send"]) and
           EETCashRegisterCZL.FindByCashRegisterNo("EET Cash Register Type CZL"::"Cash Desk", CashDeskNo)
        then
            Error(EETDocReleaseDeniedErr, CashDeskNo);
    end;

    local procedure TryCreateEETEntry(var CashDocumentHeaderCZP: Record "Cash Document Header CZP"; var PostedCashDocumentHdrCZP: Record "Posted Cash Document Hdr. CZP"): Boolean
    begin
        if not CheckEETTransaction(CashDocumentHeaderCZP) then
            exit(false);

        PostedCashDocumentHdrCZP."EET Entry No." := CreateEETEntry(CashDocumentHeaderCZP, PostedCashDocumentHdrCZP);
        PostedCashDocumentHdrCZP.Modify();
        exit(PostedCashDocumentHdrCZP."EET Entry No." <> 0);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Cash Document-Post CZP", OnBeforePostCashDoc, '', false, false)]
    local procedure CheckCashDocumentOnBeforePostCashDoc(var CashDocumentHeaderCZP: Record "Cash Document Header CZP")
    begin
        CheckCashDocument(CashDocumentHeaderCZP);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Cash Document-Post CZP", OnBeforeDeleteAfterPosting, '', false, false)]
    local procedure CreateEETEntryOnBeforeDeleteAfterPosting(var CashDocumentHeaderCZP: Record "Cash Document Header CZP"; var PostedCashDocumentHdrCZP: Record "Posted Cash Document Hdr. CZP")
    begin
        TryCreateEETEntry(CashDocumentHeaderCZP, PostedCashDocumentHdrCZP);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Cash Document-Post CZP", OnAfterFinalizePosting, '', false, false)]
    local procedure SendEntryToServiceOnAfterFinalizePosting(var CashDocumentHeaderCZP: Record "Cash Document Header CZP"; var PostedCashDocumentHdrCZP: Record "Posted Cash Document Hdr. CZP"; var GenJnlPostLine: Codeunit "Gen. Jnl.-Post Line")
    var
        EETEntryCZL: Record "EET Entry CZL";
    begin
        if not EETEntryCZL.Get(PostedCashDocumentHdrCZP."EET Entry No.") then
            exit;

        EETManagementCZL.TrySendEntryToService(EETEntryCZL);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Cash Document-Post CZP", OnAfterFinalizePostingPreview, '', false, false)]
    local procedure SendEntryToVerificationOnAfterFinalizePostingPreview(var CashDocumentHeaderCZP: Record "Cash Document Header CZP"; var PostedCashDocumentHdrCZP: Record "Posted Cash Document Hdr. CZP"; var GenJnlPostLine: Codeunit "Gen. Jnl.-Post Line")
    var
        EETEntryCZL: Record "EET Entry CZL";
    begin
        if not TryCreateEETEntry(CashDocumentHeaderCZP, PostedCashDocumentHdrCZP) then
            exit;
        EETEntryCZL.Get(PostedCashDocumentHdrCZP."EET Entry No.");
        EETEntryCZL.Verify();
    end;

    [IntegrationEvent(false, false)]
    local procedure OnBeforeCheckCashDocument(var CashDocumentHeaderCZP: Record "Cash Document Header CZP"; var IsHandled: Boolean)
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnBeforeCheckLineWithAppliedDocument(CashDocumentLineCZP: Record "Cash Document Line CZP"; AppliedDocumentAmount: Decimal; var IsHandled: Boolean)
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnBeforeGetAppliedDocumentAmount(CashDocumentLineCZP: Record "Cash Document Line CZP"; var AppliedDocumentAmount: Decimal; var IsHandled: Boolean)
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnAfterGetAppliedDocumentAmount(CashDocumentLineCZP: Record "Cash Document Line CZP"; var AppliedDocumentAmount: Decimal)
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnBeforeCreateEETEntry(CashDocumentHeaderCZP: Record "Cash Document Header CZP"; PostedCashDocumentHdrCZP: Record "Posted Cash Document Hdr. CZP"; var CreatedEETEntryNo: Integer; var IsHandled: Boolean)
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnCreateEETEntryOnBeforeInsertEETEntry(CashDocumentHeaderCZP: Record "Cash Document Header CZP"; PostedCashDocumentHdrCZP: Record "Posted Cash Document Hdr. CZP"; var EETEntryCZL: Record "EET Entry CZL")
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnGetAppliedDocumentType(CashDocumentLineCZP: Record "Cash Document Line CZP"; var EETAppliedDocumentTypeCZL: Enum "EET Applied Document Type CZL")
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnGetAppliedDocumentNo(CashDocumentLineCZP: Record "Cash Document Line CZP"; var AppliedDocumentNo: Code[20]);
    begin
    end;
#if not CLEAN30
    [Obsolete('This event is not used anymore and will be removed in future versions.', '30.0')]
    [IntegrationEvent(false, false)]
    local procedure OnBeforeCollectVATEntries(EETEntryCZL: Record "EET Entry CZL"; CashDocumentHeaderCZP: Record "Cash Document Header CZP"; CashDocumentLineCZP: Record "Cash Document Line CZP"; var TempVATEntry: Record "VAT Entry" temporary; var IsHandled: Boolean);
    begin
    end;

    [Obsolete('This event is not used anymore and will be removed in future versions.', '30.0')]
    [IntegrationEvent(false, false)]
    local procedure OnAfterCollectVATEntries(EETEntryCZL: Record "EET Entry CZL"; CashDocumentHeaderCZP: Record "Cash Document Header CZP"; CashDocumentLineCZP: Record "Cash Document Line CZP"; var TempVATEntry: Record "VAT Entry" temporary);
    begin
    end;
#endif
}
