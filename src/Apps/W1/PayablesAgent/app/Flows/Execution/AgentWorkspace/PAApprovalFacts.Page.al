// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

using Microsoft.Finance.VAT.Calculation;
using Microsoft.Purchases.Document;
using Microsoft.Purchases.Posting;
using Microsoft.Purchases.Setup;
using Microsoft.Purchases.Vendor;

page 3341 "PA Approval Facts"
{
    PageType = Card;
    ApplicationArea = All;
    Caption = 'Approval facts';
    Extensible = false;
    InherentEntitlements = X;
    Editable = false;

    layout
    {
        area(Content)
        {
            group(Document)
            {
                Caption = 'Purchase document';
                field(DocumentType; Header."Document Type")
                {
                    Caption = 'Document type';
                    ToolTip = 'Specifies the type of the registered purchase document.';
                }
                field(DocumentNo; Header."No.")
                {
                    Caption = 'Document no.';
                    ToolTip = 'Specifies the number of the registered purchase document.';
                }
                field(BuyFromVendorNo; Header."Buy-from Vendor No.")
                {
                    Caption = 'Buy-from Vendor No.';
                    ToolTip = 'Specifies the vendor that supplied the goods or services.';
                }
                field(AmountLCY; NetAmountLCY)
                {
                    Caption = 'Amount excluding VAT (LCY)';
                    ToolTip = 'Specifies this document''s amount after discounts, excluding VAT, in local currency.';
                    AutoFormatType = 1;
                    AutoFormatExpression = '';
                }
            }
        }
    }

    trigger OnOpenPage()
    var
        CurrentWorkItem: Codeunit "PA Work Item";
        TaskRequiredErr: Label 'Open approval facts from the current Payables Agent task.';
        InvalidDocumentErr: Label 'The current task must have a registered purchase invoice or purchase credit memo.';
    begin
        if not CurrentWorkItem.LoadCurrentSession() then
            Error(TaskRequiredErr);
        if not CurrentWorkItem.CanRegisterOutcome() or (CurrentWorkItem.GetId() <> WorkItemId) then
            Error(TaskRequiredErr);
        if CurrentWorkItem.GetOutcome().TableNo <> Database::"Purchase Header" then
            Error(InvalidDocumentErr);
        if not Header.Get(CurrentWorkItem.GetOutcome()) then
            Error(InvalidDocumentErr);
        if not (Header."Document Type" in [Header."Document Type"::Invoice, Header."Document Type"::"Credit Memo"]) then
            Error(InvalidDocumentErr);
        NetAmountLCY := GetNetAmountLCY(Header);
    end;

    var
        Header: Record "Purchase Header";
        NetAmountLCY: Decimal;
        WorkItemId: Guid;

    internal procedure SetWorkItem(WorkItem: Codeunit "PA Work Item")
    begin
        WorkItemId := WorkItem.GetId();
    end;

    internal procedure GetNetAmountLCY(PurchaseHeader: Record "Purchase Header"): Decimal
    var
        PurchaseLine: Record "Purchase Line";
        TempSource: Record "Purchase Line" temporary;
        TempLines: Record "Purchase Line" temporary;
        TotalLine: Record "Purchase Line";
        TotalLineLCY: Record "Purchase Line";
        PurchPost: Codeunit "Purch.-Post";
        VATAmount: Decimal;
        VATText: Text[30];
    begin
        // GetPurchLines repairs item charges in the database. Use its summation step on copies instead.
        PurchaseLine.SetRange("Document Type", PurchaseHeader."Document Type");
        PurchaseLine.SetRange("Document No.", PurchaseHeader."No.");
        if PurchaseLine.FindSet() then
            repeat
                TempSource := PurchaseLine;
                TempSource.Insert();
                PurchPost.UpdateChargeItemPurchaseLineGenProdPostingGroup(TempSource);
            until PurchaseLine.Next() = 0;
        ApplyInvoiceDiscount(PurchaseHeader, TempSource);
        PurchPost.SumPurchLines2(PurchaseHeader, TempLines, TempSource, 0, true);
        Clear(PurchPost);
        PurchPost.SumPurchLinesTemp(PurchaseHeader, TempLines, 0, TotalLine, TotalLineLCY, VATAmount, VATText);
        exit(TotalLineLCY.Amount);
    end;

    local procedure ApplyInvoiceDiscount(PurchaseHeader: Record "Purchase Header"; var TempLines: Record "Purchase Line" temporary)
    var
        PurchSetup: Record "Purchases & Payables Setup";
        VendorDiscount: Record "Vendor Invoice Disc.";
        VendorPostingGroup: Record "Vendor Posting Group";
        TempVAT: Record "VAT Amount Line" temporary;
        CurrencyDate: Date;
        DiscountBase: Decimal;
        ChargeBase: Decimal;
        ServiceChargeErr: Label 'The approval amount cannot be calculated without updating a vendor service charge.';
    begin
        PurchSetup.Get();
        if not PurchSetup."Calc. Inv. Discount" then
            exit;

        // The standard header calculation writes discount and service-charge lines. Work on copies only.
        TempLines.Reset();
        if VendorPostingGroup.Get(PurchaseHeader."Vendor Posting Group") then begin
            TempLines.SetRange("System-Created Entry", true);
            TempLines.SetRange(Type, TempLines.Type::"G/L Account");
            TempLines.SetRange("No.", VendorPostingGroup."Service Charge Acc.");
            if not TempLines.IsEmpty() then
                Error(ServiceChargeErr);
            TempLines.Reset();
        end;
        VendorDiscount.SetRange(Code, PurchaseHeader."Invoice Disc. Code");
        if VendorDiscount.IsEmpty() then
            exit;
        VendorDiscount.Reset();
        CurrencyDate := PurchaseHeader."Posting Date";
        if CurrencyDate = 0D then
            CurrencyDate := WorkDate();
        TempLines.SetFilter(Type, '<>0');
        TempLines.CalcVATAmountLines(0, PurchaseHeader, TempLines, TempVAT);
        ChargeBase := TempVAT.GetTotalLineAmount(PurchaseHeader."Prices Including VAT", PurchaseHeader."Currency Code");
        VendorDiscount.GetRec(PurchaseHeader."Invoice Disc. Code", PurchaseHeader."Currency Code", CurrencyDate, ChargeBase);
        if VendorDiscount."Service Charge" <> 0 then
            Error(ServiceChargeErr);
        DiscountBase := TempVAT.GetTotalInvDiscBaseAmount(PurchaseHeader."Prices Including VAT", PurchaseHeader."Currency Code");
        if DiscountBase <> ChargeBase then
            VendorDiscount.GetRec(PurchaseHeader."Invoice Disc. Code", PurchaseHeader."Currency Code", CurrencyDate, DiscountBase);
        TempVAT.SetInvoiceDiscountPercent(VendorDiscount."Discount %", PurchaseHeader."Currency Code",
            PurchaseHeader."Prices Including VAT", PurchSetup."Calc. Inv. Disc. per VAT ID", PurchaseHeader."VAT Base Discount %");

        // UpdateVATOnLines otherwise maintains real deferral schedules and item charge assignments.
        TempLines.ModifyAll("Deferral Code", '');
        TempLines.SetRange(Type, TempLines.Type::"Charge (Item)");
        TempLines.ModifyAll(Type, TempLines.Type::"G/L Account");
        TempLines.Reset();
        TempLines.SetPurchHeader(PurchaseHeader);
        TempLines.UpdateVATOnLines(0, PurchaseHeader, TempLines, TempVAT);
        TempLines.Reset();
    end;
}
