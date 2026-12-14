// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Finance.SalesTax;

using Microsoft.Finance.Currency;
using Microsoft.Purchases.Document;
using Microsoft.Purchases.History;
using Microsoft.Purchases.Posting;
using Microsoft.Sales.Document;
using Microsoft.Sales.History;
using Microsoft.Sales.Posting;
using Microsoft.Utilities;

codeunit 10023 "Sales Tax Correction Mgt."
{
    Access = Internal;
    Permissions = tabledata "Sales Tax Document Snapshot" = rimd;

    var
        MissingHistoryErr: Label 'Invoice %1 has no recorded document sales tax. It cannot be corrected or cancelled using an exact tax reversal.', Comment = '%1 = posted invoice number';
        FullReversalErr: Label 'A corrective credit memo must reverse the original quantities, net amounts, and tax context without changes. Create an ordinary credit memo for a partial or changed reversal.';
        AlreadyReversedErr: Label 'Invoice %1 has already been reversed by credit memo %2.', Comment = '%1 = posted invoice number, %2 = posted credit memo number';
        TaxContextErr: Label 'An exact tax reversal requires the original tax area, calculation mode, currency, currency factor, and customer or vendor.';
        PrepaymentReusedErr: Label 'The prepayment deductions from invoice %1 have already been reused on invoice %2.', Comment = '%1 = original posted invoice number, %2 = replacement posted invoice number';
        RecordedDeductionErr: Label 'Recorded prepayment tax deductions cannot be changed. Adjust the tax on the goods or post a prepayment credit memo instead.';

    procedure CalculateSales(
        SalesHeader: Record "Sales Header"; var SalesLine: Record "Sales Line";
        var TempTaxLine: Record "Sales Tax Amount Line" temporary): Boolean
    var
        Binding: Record "Sales Tax Document Snapshot";
        Source: Record "Sales Tax Document Snapshot";
        Current: Record "Sales Tax Document Snapshot";
        TempTotal: Record "Sales Tax Document Snapshot" temporary;
        TempRemainder: Record "Sales Tax Document Snapshot" temporary;
        SavedLine: Record "Sales Line";
        TempLine: Record "Sales Line" temporary;
        Currency: Record Currency;
        UpdateDeferrals: Boolean;
    begin
        if not GetCorrectiveBinding(Binding, "Sales Tax Document Area"::Sales, SalesHeader."Document Type".AsInteger(), SalesHeader."No.") then
            exit(false);
        CheckSalesHeader(SalesHeader, Binding);
        Currency.Initialize(SalesHeader."Currency Code");
        SavedLine.Copy(SalesLine);
        SalesLine.Reset();
        SalesLine.SetRange("Document Type", SalesHeader."Document Type");
        SalesLine.SetRange("Document No.", SalesHeader."No.");
        if SalesLine.FindSet() then
            repeat
                TempLine := SalesLine;
                if (SalesLine.Type <> SalesLine.Type::" ") and (SalesLine.Quantity <> 0) then begin
                    GetSourceLine(Binding, SalesLine."Line No.", Source);
                    Current := Source;
                    Current.Quantity := SalesLine.Quantity;
                    Current."Quantity (Base)" := SalesLine."Quantity (Base)";
                    Current.Amount := SalesLine."Line Amount" - SalesLine."Inv. Discount Amount";
                    Current."Line Type" := SalesLine.Type.AsInteger();
                    Current."No." := SalesLine."No.";
                    Current."Dimension Set ID" := SalesLine."Dimension Set ID";
                    Current."Tax Area Code" := SalesLine."Tax Area Code";
                    Current."Tax Group Code" := SalesLine."Tax Group Code";
                    Current."Tax Liable" := SalesLine."Tax Liable";
                    Current."VAT Calculation Type" := SalesLine."VAT Calculation Type";
                    Current."VAT Identifier" := SalesLine."VAT Identifier";
                    Current."VAT Bus. Posting Group" := SalesLine."VAT Bus. Posting Group";
                    Current."VAT Prod. Posting Group" := SalesLine."VAT Prod. Posting Group";
                    Current."Prepayment Line" := SalesLine."Prepayment Line";
                    AllocateLine(Source, Current, TempTotal, TempRemainder, Currency."Amount Rounding Precision");
                    TempLine.Amount := Current.Amount;
                    TempLine."Amount Including VAT" := Current."Amount Including VAT";
                    TempLine."VAT Base Amount" := Current."VAT Base Amount";
                    TempLine."VAT %" := Source."VAT %";
                    TempLine.Validate("Outstanding Amount", Round(
                        Current."Amount Including VAT" * SalesLine."Outstanding Quantity" / SalesLine.Quantity,
                        Currency."Amount Rounding Precision"));
                end;
                TempLine.Insert();
            until SalesLine.Next() = 0;
        CheckTotals(Binding, TempTotal, false);
        LoadTaxes(Binding, TempTaxLine);
        if TempLine.FindSet() then
            repeat
                SalesLine.Get(TempLine."Document Type", TempLine."Document No.", TempLine."Line No.");
                UpdateDeferrals := false;
                if not SalesLine.IsTemporary() and (SalesLine."Deferral Code" <> '') then
                    UpdateDeferrals := SalesLine.GetDeferralAmount() <> TempLine.GetDeferralAmount();
                SalesLine.TransferFields(TempLine, false);
                if UpdateDeferrals then
                    SalesLine.UpdateDeferralAmounts();
                SalesLine.Modify();
            until TempLine.Next() = 0;
        SalesLine.Copy(SavedLine);
        if TempLine.Get(SalesLine."Document Type", SalesLine."Document No.", SalesLine."Line No.") then
            SalesLine.Get(TempLine."Document Type", TempLine."Document No.", TempLine."Line No.");
        exit(true);
    end;

    procedure CalculatePurchase(
        PurchaseHeader: Record "Purchase Header"; var PurchaseLine: Record "Purchase Line";
        var TempTaxLine: Record "Sales Tax Amount Line" temporary): Boolean
    var
        Binding: Record "Sales Tax Document Snapshot";
        Source: Record "Sales Tax Document Snapshot";
        Current: Record "Sales Tax Document Snapshot";
        TempTotal: Record "Sales Tax Document Snapshot" temporary;
        TempRemainder: Record "Sales Tax Document Snapshot" temporary;
        SavedLine: Record "Purchase Line";
        TempLine: Record "Purchase Line" temporary;
        Currency: Record Currency;
        UpdateDeferrals: Boolean;
    begin
        if not GetCorrectiveBinding(Binding, "Sales Tax Document Area"::Purchase, PurchaseHeader."Document Type".AsInteger(), PurchaseHeader."No.") then
            exit(false);
        CheckPurchaseHeader(PurchaseHeader, Binding);
        Currency.Initialize(PurchaseHeader."Currency Code");
        SavedLine.Copy(PurchaseLine);
        PurchaseLine.Reset();
        PurchaseLine.SetRange("Document Type", PurchaseHeader."Document Type");
        PurchaseLine.SetRange("Document No.", PurchaseHeader."No.");
        if PurchaseLine.FindSet() then
            repeat
                TempLine := PurchaseLine;
                if (PurchaseLine.Type <> PurchaseLine.Type::" ") and (PurchaseLine.Quantity <> 0) then begin
                    GetSourceLine(Binding, PurchaseLine."Line No.", Source);
                    Current := Source;
                    Current.Quantity := PurchaseLine.Quantity;
                    Current."Quantity (Base)" := PurchaseLine."Quantity (Base)";
                    Current.Amount := PurchaseLine."Line Amount" - PurchaseLine."Inv. Discount Amount";
                    Current."Line Type" := PurchaseLine.Type.AsInteger();
                    Current."No." := PurchaseLine."No.";
                    Current."Dimension Set ID" := PurchaseLine."Dimension Set ID";
                    Current."Tax Area Code" := PurchaseLine."Tax Area Code";
                    Current."Tax Group Code" := PurchaseLine."Tax Group Code";
                    Current."Tax Liable" := PurchaseLine."Tax Liable";
                    Current."VAT Calculation Type" := PurchaseLine."VAT Calculation Type";
                    Current."VAT Identifier" := PurchaseLine."VAT Identifier";
                    Current."VAT Bus. Posting Group" := PurchaseLine."VAT Bus. Posting Group";
                    Current."VAT Prod. Posting Group" := PurchaseLine."VAT Prod. Posting Group";
                    Current."Use Tax" := PurchaseLine."Use Tax";
                    Current."Prepayment Line" := PurchaseLine."Prepayment Line";
                    AllocateLine(Source, Current, TempTotal, TempRemainder, Currency."Amount Rounding Precision");
                    TempLine.Amount := Current.Amount;
                    TempLine."Amount Including VAT" := Current."Amount Including VAT";
                    TempLine."VAT Base Amount" := Current."VAT Base Amount";
                    TempLine."VAT %" := Source."VAT %";
                    TempLine."Tax To Be Expensed" := Current."Expense Amount FCY";
                    TempLine.Validate("Outstanding Amount", Round(
                        Current."Amount Including VAT" * PurchaseLine."Outstanding Quantity" / PurchaseLine.Quantity,
                        Currency."Amount Rounding Precision"));
                end;
                TempLine.Insert();
            until PurchaseLine.Next() = 0;
        CheckTotals(Binding, TempTotal, false);
        LoadTaxes(Binding, TempTaxLine);
        if TempLine.FindSet() then
            repeat
                PurchaseLine.Get(TempLine."Document Type", TempLine."Document No.", TempLine."Line No.");
                UpdateDeferrals := false;
                if not PurchaseLine.IsTemporary() and (PurchaseLine."Deferral Code" <> '') then
                    UpdateDeferrals := PurchaseLine.GetDeferralAmount() <> TempLine.GetDeferralAmount();
                PurchaseLine.TransferFields(TempLine, false);
                if UpdateDeferrals then
                    PurchaseLine.UpdateDeferralAmounts();
                PurchaseLine.Modify();
            until TempLine.Next() = 0;
        PurchaseLine.Copy(SavedLine);
        if TempLine.Get(PurchaseLine."Document Type", PurchaseLine."Document No.", PurchaseLine."Line No.") then
            PurchaseLine.Get(TempLine."Document Type", TempLine."Document No.", TempLine."Line No.");
        exit(true);
    end;

    procedure PreviewSales(
        SalesHeader: Record "Sales Header"; var SalesLine: Record "Sales Line";
        var TempPreviewLine: Record "Sales Line" temporary;
        var TempTaxLine: Record "Sales Tax Amount Line" temporary; ForPosting: Boolean): Boolean
    var
        Binding: Record "Sales Tax Document Snapshot";
        SavedLine: Record "Sales Line";
    begin
        if not GetCorrectiveBinding(Binding, "Sales Tax Document Area"::Sales, SalesHeader."Document Type".AsInteger(), SalesHeader."No.") then
            exit(false);
        SavedLine.Copy(SalesLine);
        SalesLine.Reset();
        SalesLine.SetRange("Document Type", SalesHeader."Document Type");
        SalesLine.SetRange("Document No.", SalesHeader."No.");
        TempPreviewLine.Reset();
        TempPreviewLine.DeleteAll();
        if SalesLine.FindSet() then
            repeat
                if ForPosting and (SalesLine.Quantity <> SalesLine."Qty. to Invoice") then
                    Error(FullReversalErr);
                TempPreviewLine := SalesLine;
                TempPreviewLine.Insert();
            until SalesLine.Next() = 0;
        SalesLine.Copy(SavedLine);
        exit(CalculateSales(SalesHeader, TempPreviewLine, TempTaxLine));
    end;

    procedure PreviewPurchase(
        PurchaseHeader: Record "Purchase Header"; var PurchaseLine: Record "Purchase Line";
        var TempPreviewLine: Record "Purchase Line" temporary;
        var TempTaxLine: Record "Sales Tax Amount Line" temporary; ForPosting: Boolean): Boolean
    var
        Binding: Record "Sales Tax Document Snapshot";
        SavedLine: Record "Purchase Line";
    begin
        if not GetCorrectiveBinding(Binding, "Sales Tax Document Area"::Purchase, PurchaseHeader."Document Type".AsInteger(), PurchaseHeader."No.") then
            exit(false);
        SavedLine.Copy(PurchaseLine);
        PurchaseLine.Reset();
        PurchaseLine.SetRange("Document Type", PurchaseHeader."Document Type");
        PurchaseLine.SetRange("Document No.", PurchaseHeader."No.");
        TempPreviewLine.Reset();
        TempPreviewLine.DeleteAll();
        if PurchaseLine.FindSet() then
            repeat
                if ForPosting and (PurchaseLine.Quantity <> PurchaseLine."Qty. to Invoice") then
                    Error(FullReversalErr);
                TempPreviewLine := PurchaseLine;
                TempPreviewLine.Insert();
            until PurchaseLine.Next() = 0;
        PurchaseLine.Copy(SavedLine);
        exit(CalculatePurchase(PurchaseHeader, TempPreviewLine, TempTaxLine));
    end;

    local procedure AllocateLine(
        Source: Record "Sales Tax Document Snapshot"; var Current: Record "Sales Tax Document Snapshot";
        var TempTotal: Record "Sales Tax Document Snapshot" temporary;
        var TempRemainder: Record "Sales Tax Document Snapshot" temporary; Precision: Decimal)
    var
        Share: Decimal;
    begin
        if (Current."Line Type" <> Source."Line Type") or (Current."No." <> Source."No.") or
           (Current."Dimension Set ID" <> Source."Dimension Set ID") or
           (Current."Tax Area Code" <> Source."Tax Area Code") or (Current."Tax Group Code" <> Source."Tax Group Code") or
           (Current."Tax Liable" <> Source."Tax Liable") or
           (Current."VAT Calculation Type" <> Source."VAT Calculation Type") or
           (Current."VAT Identifier" <> Source."VAT Identifier") or
           (Current."VAT Bus. Posting Group" <> Source."VAT Bus. Posting Group") or
           (Current."VAT Prod. Posting Group" <> Source."VAT Prod. Posting Group") or
           (Current."Use Tax" <> Source."Use Tax") or
           (Current."Prepayment Line" <> Source."Prepayment Line") or
           (Source.Quantity = 0) or (Current.Quantity * Source.Quantity <= 0)
        then
            Error(FullReversalErr);
        if not TempTotal.Get(true, Source."Document Area", 2, Source."Document No.", Source."Entry Type"::Line, Source."Entry No.") then begin
            TempTotal := Source;
            TempTotal.Quantity := 0;
            TempTotal."Quantity (Base)" := 0;
            TempTotal.Amount := 0;
            TempTotal."Amount Including VAT" := 0;
            TempTotal."VAT Base Amount" := 0;
            TempTotal."Expense Amount FCY" := 0;
            TempTotal.Insert();
            TempRemainder := Source;
            TempRemainder."Amount Including VAT" := 0;
            TempRemainder."VAT Base Amount" := 0;
            TempRemainder."Expense Amount FCY" := 0;
            TempRemainder.Insert();
        end;
        TempTotal.Quantity += Current.Quantity;
        TempTotal."Quantity (Base)" += Current."Quantity (Base)";
        TempTotal.Amount += Current.Amount;
        TempRemainder.Get(true, Source."Document Area", 2, Source."Document No.", Source."Entry Type"::Line, Source."Entry No.");
        Share := Current.Quantity / Source.Quantity;
        TempRemainder."Amount Including VAT" += Source."Amount Including VAT" * Share;
        Current."Amount Including VAT" := Round(TempRemainder."Amount Including VAT", Precision);
        TempRemainder."Amount Including VAT" -= Current."Amount Including VAT";
        TempRemainder."VAT Base Amount" += Source."VAT Base Amount" * Share;
        Current."VAT Base Amount" := Round(TempRemainder."VAT Base Amount", Precision);
        TempRemainder."VAT Base Amount" -= Current."VAT Base Amount";
        TempRemainder."Expense Amount FCY" += Source."Expense Amount FCY" * Share;
        Current."Expense Amount FCY" := Round(TempRemainder."Expense Amount FCY", Precision);
        TempRemainder."Expense Amount FCY" -= Current."Expense Amount FCY";
        if TempTotal.Quantity = Source.Quantity then begin
            Current."Amount Including VAT" := Source."Amount Including VAT" - TempTotal."Amount Including VAT";
            Current."VAT Base Amount" := Source."VAT Base Amount" - TempTotal."VAT Base Amount";
            Current."Expense Amount FCY" := Source."Expense Amount FCY" - TempTotal."Expense Amount FCY";
        end;
        TempTotal."Amount Including VAT" += Current."Amount Including VAT";
        TempTotal."VAT Base Amount" += Current."VAT Base Amount";
        TempTotal."Expense Amount FCY" += Current."Expense Amount FCY";
        TempTotal.Modify();
        TempRemainder.Modify();
    end;

    local procedure CheckTotals(Binding: Record "Sales Tax Document Snapshot"; var TempTotal: Record "Sales Tax Document Snapshot" temporary; PrepaymentsOnly: Boolean)
    var
        Source: Record "Sales Tax Document Snapshot";
    begin
        SetScope(Source, true, Binding."Document Area", 2, Binding."Source Invoice No.", 2);
        Source.SetFilter(Quantity, '<>%1', 0);
        if PrepaymentsOnly then
            Source.SetRange("Prepayment Line", true);
        if Source.FindSet() then
            repeat
                if not TempTotal.Get(true, Source."Document Area", 2, Source."Document No.", Source."Entry Type"::Line, Source."Entry No.") then
                    Error(FullReversalErr);
                if (TempTotal.Quantity <> Source.Quantity) or (TempTotal."Quantity (Base)" <> Source."Quantity (Base)") or
                   (TempTotal.Amount <> Source.Amount)
                then
                    Error(FullReversalErr);
            until Source.Next() = 0;
    end;

    local procedure GetSourceLine(Binding: Record "Sales Tax Document Snapshot"; LineNo: Integer; var Source: Record "Sales Tax Document Snapshot")
    var
        Mapping: Record "Sales Tax Document Snapshot";
    begin
        if not Mapping.Get(false, Binding."Document Area", Binding."Document Type", Binding."Document No.", Mapping."Entry Type"::Line, LineNo) then
            Error(FullReversalErr);
        Source.Get(true, Binding."Document Area", 2, Binding."Source Invoice No.", Source."Entry Type"::Line, Mapping."Source Line No.");
    end;

    local procedure LoadTaxes(Binding: Record "Sales Tax Document Snapshot"; var TempTaxLine: Record "Sales Tax Amount Line" temporary)
    var
        Source: Record "Sales Tax Document Snapshot";
    begin
        TempTaxLine.Reset();
        TempTaxLine.DeleteAll();
        SetScope(Source, true, Binding."Document Area", 2, Binding."Source Invoice No.", 1);
        if Source.FindSet() then
            repeat
                TempTaxLine.Init();
                TempTaxLine.TransferFields(Source);
                TempTaxLine."Tax Amounts Specified" := true;
                TempTaxLine.Insert();
            until Source.Next() = 0;
    end;

    procedure SavePosted(
        DocumentArea: Enum "Sales Tax Document Area"; DocumentType: Integer; DocumentNo: Code[20]; PostedDocumentNo: Code[20];
        TaxAreaCode: Code[20]; CurrencyCode: Code[10]; CurrencyFactor: Decimal;
        var TempTaxLine: Record "Sales Tax Amount Line" temporary)
    var
        Snapshot: Record "Sales Tax Document Snapshot";
        Binding: Record "Sales Tax Document Snapshot";
        Source: Record "Sales Tax Document Snapshot";
        TaxArea: Record "Tax Area";
        EntryNo: Integer;
        PostedDocumentType: Integer;
    begin
        if GetCorrectiveBinding(Binding, DocumentArea, DocumentType, DocumentNo) then begin
            Source.LockTable();
            Source.Get(true, DocumentArea, 2, Binding."Source Invoice No.", Source."Entry Type"::Document, 0);
            CheckNotReversed(Source);
            ReversePrepayments(Source);
            Source."Reversed By Doc. No." := PostedDocumentNo;
            Source.Modify();
        end else
            if IsReplacement(DocumentArea, DocumentType, DocumentNo) then begin
                Binding.Get(false, DocumentArea, DocumentType, DocumentNo, Binding."Entry Type"::Document, 0);
                Source.LockTable();
                Source.Get(true, DocumentArea, 2, Binding."Source Invoice No.", Source."Entry Type"::Document, 0);
                CheckPrepaymentReuse(Source);
                Source."Reused By Doc. No." := PostedDocumentNo;
                Source.Modify();
            end;
        PostedDocumentType := 2;
        if DocumentType in [3, 5] then
            PostedDocumentType := 3;
        TaxArea.Get(TaxAreaCode);
        InitSnapshot(Snapshot, true, DocumentArea, PostedDocumentType, PostedDocumentNo, 0, 0);
        Snapshot."Tax Area Code" := TaxAreaCode;
        Snapshot."Currency Code" := CurrencyCode;
        Snapshot."Currency Factor" := CurrencyFactor;
        Snapshot."Calculation Mode" := TaxArea.GetSalesTaxCalculationMode();
        Snapshot."Source Invoice No." := Binding."Source Invoice No.";
        Snapshot.Ready := true;
        Snapshot.Insert();
        TempTaxLine.Reset();
        if TempTaxLine.FindSet() then
            repeat
                EntryNo += 1;
                InitSnapshot(Snapshot, true, DocumentArea, PostedDocumentType, PostedDocumentNo, 1, EntryNo);
                Snapshot.TransferFields(TempTaxLine, false);
                Snapshot.Insert();
            until TempTaxLine.Next() = 0;
        MoveConsumption(DocumentArea, DocumentType, DocumentNo, PostedDocumentNo);
    end;

    local procedure GetCorrectiveBinding(var Binding: Record "Sales Tax Document Snapshot"; DocumentArea: Enum "Sales Tax Document Area"; DocumentType: Integer; DocumentNo: Code[20]): Boolean
    begin
        if DocumentType <> 3 then
            exit(false);
        if not Binding.Get(false, DocumentArea, DocumentType, DocumentNo, Binding."Entry Type"::Document, 0) then
            exit(false);
        exit(Binding.Ready);
    end;

    procedure IsCorrection(DocumentArea: Enum "Sales Tax Document Area"; DocumentType: Integer; DocumentNo: Code[20]): Boolean
    var
        Binding: Record "Sales Tax Document Snapshot";
    begin
        exit(GetCorrectiveBinding(Binding, DocumentArea, DocumentType, DocumentNo));
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Sales-Post", 'OnBeforeInvoiceRounding', '', false, false)]
    local procedure KeepSalesRounding(var SalesHeader: Record "Sales Header"; var IsHandled: Boolean)
    begin
        if IsCorrection("Sales Tax Document Area"::Sales, SalesHeader."Document Type".AsInteger(), SalesHeader."No.") then
            IsHandled := true;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Purch.-Post", 'OnBeforeInvoiceRoundingAmount', '', false, false)]
    local procedure KeepPurchaseRounding(PurchHeader: Record "Purchase Header"; var InvoiceRoundingAmount: Decimal)
    begin
        if IsCorrection("Sales Tax Document Area"::Purchase, PurchHeader."Document Type".AsInteger(), PurchHeader."No.") then
            InvoiceRoundingAmount := 0;
    end;

    local procedure CheckSalesHeader(SalesHeader: Record "Sales Header"; Binding: Record "Sales Tax Document Snapshot")
    var
        SourceHeader: Record "Sales Invoice Header";
    begin
        CheckHeader(Binding, SalesHeader."Tax Area Code", SalesHeader."Currency Code", SalesHeader."Currency Factor");
        SourceHeader.Get(Binding."Source Invoice No.");
        if (SalesHeader."Bill-to Customer No." <> SourceHeader."Bill-to Customer No.") or
           (SalesHeader."Sell-to Customer No." <> SourceHeader."Sell-to Customer No.") or SalesHeader."Prices Including VAT" or
           (SalesHeader."Dimension Set ID" <> SourceHeader."Dimension Set ID") or
           (SalesHeader."Customer Posting Group" <> SourceHeader."Customer Posting Group") or
           (SalesHeader."VAT Base Discount %" <> 0)
        then
            Error(TaxContextErr);
    end;

    local procedure CheckPurchaseHeader(PurchaseHeader: Record "Purchase Header"; Binding: Record "Sales Tax Document Snapshot")
    var
        SourceHeader: Record "Purch. Inv. Header";
    begin
        CheckHeader(Binding, PurchaseHeader."Tax Area Code", PurchaseHeader."Currency Code", PurchaseHeader."Currency Factor");
        SourceHeader.Get(Binding."Source Invoice No.");
        if (PurchaseHeader."Pay-to Vendor No." <> SourceHeader."Pay-to Vendor No.") or
           (PurchaseHeader."Buy-from Vendor No." <> SourceHeader."Buy-from Vendor No.") or PurchaseHeader."Prices Including VAT" or
           (PurchaseHeader."Dimension Set ID" <> SourceHeader."Dimension Set ID") or
           (PurchaseHeader."Vendor Posting Group" <> SourceHeader."Vendor Posting Group") or
           (PurchaseHeader."VAT Base Discount %" <> 0)
        then
            Error(TaxContextErr);
    end;

    local procedure CheckHeader(Binding: Record "Sales Tax Document Snapshot"; TaxAreaCode: Code[20]; CurrencyCode: Code[10]; CurrencyFactor: Decimal)
    var
        Source: Record "Sales Tax Document Snapshot";
        TaxArea: Record "Tax Area";
        Difference: Record "Sales Tax Amount Difference";
    begin
        Source.Get(true, Binding."Document Area", 2, Binding."Source Invoice No.", Source."Entry Type"::Document, 0);
        if Binding."Document Type" = 3 then
            CheckNotReversed(Source)
        else begin
            if Source."Reversed By Doc. No." = '' then
                Error(TaxContextErr);
            CheckPrepaymentReuse(Source);
        end;
        if (TaxAreaCode <> Source."Tax Area Code") or (CurrencyCode <> Source."Currency Code") or
           (CurrencyFactor <> Source."Currency Factor")
        then
            Error(TaxContextErr);
        TaxArea.Get(TaxAreaCode);
        if not TaxArea.IsDocumentTaxModeConfigurable() or (TaxArea.GetSalesTaxCalculationMode() <> Source."Calculation Mode") then
            Error(TaxContextErr);
        if Binding."Document Type" = 3 then begin
            Difference.SetRange("Document Product Area", Binding."Document Area");
            Difference.SetRange("Document Type", Binding."Document Type");
            Difference.SetRange("Document No.", Binding."Document No.");
            Difference.SetFilter("Tax Difference", '<>%1', 0);
            if not Difference.IsEmpty() then
                Error(FullReversalErr);
        end;
    end;

    procedure CheckEditableTaxLines(
        DocumentArea: Enum "Sales Tax Document Area"; DocumentType: Integer; DocumentNo: Code[20];
        var TempTaxLine: Record "Sales Tax Amount Line" temporary)
    var
        Corrective: Boolean;
    begin
        Corrective := IsCorrection(DocumentArea, DocumentType, DocumentNo);
        TempTaxLine.Reset();
        TempTaxLine.SetRange(Modified, true);
        if TempTaxLine.FindSet() then
            repeat
                if Corrective then
                    Error(FullReversalErr);
                if TempTaxLine."Tax Allocation Entry No." <> 0 then
                    Error(RecordedDeductionErr);
            until TempTaxLine.Next() = 0;
        TempTaxLine.Reset();
    end;

    local procedure CheckNotReversed(Source: Record "Sales Tax Document Snapshot")
    begin
        if Source."Reversed By Doc. No." <> '' then
            Error(AlreadyReversedErr, Source."Document No.", Source."Reversed By Doc. No.");
    end;

    local procedure Bind(DocumentArea: Enum "Sales Tax Document Area"; DocumentType: Integer; DocumentNo: Code[20]; SourceInvoiceNo: Code[20]; TaxAreaCode: Code[20])
    var
        Snapshot: Record "Sales Tax Document Snapshot";
    begin
        if not Snapshot.Get(true, DocumentArea, 2, SourceInvoiceNo, Snapshot."Entry Type"::Document, 0) then begin
            if SharedTaxEnabled(TaxAreaCode) and HasPostedSalesTax(DocumentArea, SourceInvoiceNo) then
                Error(MissingHistoryErr, SourceInvoiceNo);
            exit;
        end;
        if DocumentType = 3 then
            CheckNotReversed(Snapshot)
        else begin
            if (DocumentType <> 2) or (Snapshot."Reversed By Doc. No." = '') then
                exit;
            SetScope(Snapshot, true, DocumentArea, 2, SourceInvoiceNo, 3);
            if Snapshot.IsEmpty() then
                exit;
        end;
        SetScope(Snapshot, false, DocumentArea, DocumentType, DocumentNo, -1);
        Snapshot.DeleteAll();
        InitSnapshot(Snapshot, false, DocumentArea, DocumentType, DocumentNo, 0, 0);
        Snapshot."Source Invoice No." := SourceInvoiceNo;
        Snapshot.Insert();
    end;

    procedure IsReplacement(DocumentArea: Enum "Sales Tax Document Area"; DocumentType: Integer; DocumentNo: Code[20]): Boolean
    var
        Binding: Record "Sales Tax Document Snapshot";
    begin
        if DocumentType <> 2 then
            exit(false);
        if not Binding.Get(false, DocumentArea, DocumentType, DocumentNo, Binding."Entry Type"::Document, 0) then
            exit(false);
        exit(Binding.Ready);
    end;

    procedure PreviewReplacementSales(
        SalesHeader: Record "Sales Header"; var SalesLine: Record "Sales Line";
        var TempPreviewLine: Record "Sales Line" temporary; var TempTaxLine: Record "Sales Tax Amount Line" temporary): Boolean
    var
        Binding: Record "Sales Tax Document Snapshot";
        SavedLine: Record "Sales Line";
        TempSource: Record "Sales Line" temporary;
        Integration: Codeunit "Sales Tax Document Integration";
    begin
        if not IsReplacement("Sales Tax Document Area"::Sales, SalesHeader."Document Type".AsInteger(), SalesHeader."No.") then
            exit(false);
        Binding.Get(false, "Sales Tax Document Area"::Sales, 2, SalesHeader."No.", Binding."Entry Type"::Document, 0);
        CheckSalesHeader(SalesHeader, Binding);
        SavedLine.Copy(SalesLine);
        SalesLine.Reset();
        SalesLine.SetRange("Document Type", SalesHeader."Document Type");
        SalesLine.SetRange("Document No.", SalesHeader."No.");
        if SalesLine.FindSet() then
            repeat
                TempSource := SalesLine;
                TempSource."Qty. to Invoice" := TempSource.Quantity;
                TempSource."Qty. to Invoice (Base)" := TempSource."Quantity (Base)";
                TempSource.Insert();
            until SalesLine.Next() = 0;
        SalesLine.Copy(SavedLine);
        Integration.CalculateSalesQuantity(SalesHeader, TempSource, 1, false, true, TempPreviewLine, TempTaxLine);
        exit(true);
    end;

    procedure PreviewReplacementPurchase(
        PurchaseHeader: Record "Purchase Header"; var PurchaseLine: Record "Purchase Line";
        var TempPreviewLine: Record "Purchase Line" temporary; var TempTaxLine: Record "Sales Tax Amount Line" temporary): Boolean
    var
        Binding: Record "Sales Tax Document Snapshot";
        SavedLine: Record "Purchase Line";
        TempSource: Record "Purchase Line" temporary;
        Integration: Codeunit "Sales Tax Document Integration";
    begin
        if not IsReplacement("Sales Tax Document Area"::Purchase, PurchaseHeader."Document Type".AsInteger(), PurchaseHeader."No.") then
            exit(false);
        Binding.Get(false, "Sales Tax Document Area"::Purchase, 2, PurchaseHeader."No.", Binding."Entry Type"::Document, 0);
        CheckPurchaseHeader(PurchaseHeader, Binding);
        SavedLine.Copy(PurchaseLine);
        PurchaseLine.Reset();
        PurchaseLine.SetRange("Document Type", PurchaseHeader."Document Type");
        PurchaseLine.SetRange("Document No.", PurchaseHeader."No.");
        if PurchaseLine.FindSet() then
            repeat
                TempSource := PurchaseLine;
                TempSource."Qty. to Invoice" := TempSource.Quantity;
                TempSource."Qty. to Invoice (Base)" := TempSource."Quantity (Base)";
                TempSource.Insert();
            until PurchaseLine.Next() = 0;
        PurchaseLine.Copy(SavedLine);
        Integration.CalculatePurchaseQuantity(PurchaseHeader, TempSource, 1, false, TempPreviewLine, TempTaxLine);
        exit(true);
    end;

    procedure CalculateReplacementSales(
        SalesHeader: Record "Sales Header"; var SalesLine: Record "Sales Line";
        var TempTaxLine: Record "Sales Tax Amount Line" temporary): Boolean
    var
        TempPreviewLine: Record "Sales Line" temporary;
        SavedLine: Record "Sales Line";
        UpdateDeferrals: Boolean;
    begin
        if not PreviewReplacementSales(SalesHeader, SalesLine, TempPreviewLine, TempTaxLine) then
            exit(false);
        SavedLine.Copy(SalesLine);
        if TempPreviewLine.FindSet() then
            repeat
                if SalesLine.Get(TempPreviewLine."Document Type", TempPreviewLine."Document No.", TempPreviewLine."Line No.") then begin
                    UpdateDeferrals := false;
                    if not SalesLine.IsTemporary() and (SalesLine."Deferral Code" <> '') then
                        UpdateDeferrals := SalesLine.GetDeferralAmount() <> TempPreviewLine.GetDeferralAmount();
                    SalesLine.Amount := TempPreviewLine.Amount;
                    SalesLine."Amount Including VAT" := TempPreviewLine."Amount Including VAT";
                    SalesLine."VAT Base Amount" := TempPreviewLine."VAT Base Amount";
                    SalesLine."VAT %" := TempPreviewLine."VAT %";
                    if UpdateDeferrals then
                        SalesLine.UpdateDeferralAmounts();
                    SalesLine.Modify();
                end;
            until TempPreviewLine.Next() = 0;
        SalesLine.Copy(SavedLine);
        if SalesLine."Line No." <> 0 then
            SalesLine.Get(SavedLine."Document Type", SavedLine."Document No.", SavedLine."Line No.");
        exit(true);
    end;

    procedure CalculateReplacementPurchase(
        PurchaseHeader: Record "Purchase Header"; var PurchaseLine: Record "Purchase Line";
        var TempTaxLine: Record "Sales Tax Amount Line" temporary): Boolean
    var
        TempPreviewLine: Record "Purchase Line" temporary;
        SavedLine: Record "Purchase Line";
        UpdateDeferrals: Boolean;
    begin
        if not PreviewReplacementPurchase(PurchaseHeader, PurchaseLine, TempPreviewLine, TempTaxLine) then
            exit(false);
        SavedLine.Copy(PurchaseLine);
        if TempPreviewLine.FindSet() then
            repeat
                if PurchaseLine.Get(TempPreviewLine."Document Type", TempPreviewLine."Document No.", TempPreviewLine."Line No.") then begin
                    UpdateDeferrals := false;
                    if not PurchaseLine.IsTemporary() and (PurchaseLine."Deferral Code" <> '') then
                        UpdateDeferrals := PurchaseLine.GetDeferralAmount() <> TempPreviewLine.GetDeferralAmount();
                    PurchaseLine.Amount := TempPreviewLine.Amount;
                    PurchaseLine."Amount Including VAT" := TempPreviewLine."Amount Including VAT";
                    PurchaseLine."VAT Base Amount" := TempPreviewLine."VAT Base Amount";
                    PurchaseLine."VAT %" := TempPreviewLine."VAT %";
                    PurchaseLine."Tax To Be Expensed" := TempPreviewLine."Tax To Be Expensed";
                    if UpdateDeferrals then
                        PurchaseLine.UpdateDeferralAmounts();
                    PurchaseLine.Modify();
                end;
            until TempPreviewLine.Next() = 0;
        PurchaseLine.Copy(SavedLine);
        if PurchaseLine."Line No." <> 0 then
            PurchaseLine.Get(SavedLine."Document Type", SavedLine."Document No.", SavedLine."Line No.");
        exit(true);
    end;

    local procedure CheckPrepaymentReuse(Source: Record "Sales Tax Document Snapshot")
    begin
        if Source."Reused By Doc. No." <> '' then
            Error(PrepaymentReusedErr, Source."Document No.", Source."Reused By Doc. No.");
    end;

    procedure ApplyReplacementSales(
        SalesHeader: Record "Sales Header"; var TempLine: Record "Sales Line" temporary;
        var TempTaxLine: Record "Sales Tax Amount Line" temporary; Persist: Boolean): Boolean
    var
        Binding: Record "Sales Tax Document Snapshot";
        Source: Record "Sales Tax Document Snapshot";
        Current: Record "Sales Tax Document Snapshot";
        TempTotal: Record "Sales Tax Document Snapshot" temporary;
        TempRemainder: Record "Sales Tax Document Snapshot" temporary;
        Currency: Record Currency;
    begin
        if not IsReplacement("Sales Tax Document Area"::Sales, SalesHeader."Document Type".AsInteger(), SalesHeader."No.") then
            exit(false);
        Binding.Get(false, "Sales Tax Document Area"::Sales, 2, SalesHeader."No.", Binding."Entry Type"::Document, 0);
        CheckSalesHeader(SalesHeader, Binding);
        if Persist then begin
            ConsumeReplacement(Binding);
            exit(true);
        end;
        Currency.Initialize(SalesHeader."Currency Code");
        TempLine.Reset();
        TempLine.SetRange("Prepayment Line", true);
        if TempLine.FindSet() then
            repeat
                GetSourceLine(Binding, TempLine."Line No.", Source);
                Current := Source;
                Current.Quantity := TempLine.Quantity;
                Current."Quantity (Base)" := TempLine."Quantity (Base)";
                Current.Amount := TempLine.Amount;
                Current."Line Type" := TempLine.Type.AsInteger();
                Current."No." := TempLine."No.";
                Current."Dimension Set ID" := TempLine."Dimension Set ID";
                Current."Tax Area Code" := TempLine."Tax Area Code";
                Current."Tax Group Code" := TempLine."Tax Group Code";
                Current."Tax Liable" := TempLine."Tax Liable";
                Current."VAT Calculation Type" := TempLine."VAT Calculation Type";
                Current."VAT Identifier" := TempLine."VAT Identifier";
                Current."VAT Bus. Posting Group" := TempLine."VAT Bus. Posting Group";
                Current."VAT Prod. Posting Group" := TempLine."VAT Prod. Posting Group";
                Current."Prepayment Line" := true;
                AllocateLine(Source, Current, TempTotal, TempRemainder, Currency."Amount Rounding Precision");
                TempLine."Amount Including VAT" := Current."Amount Including VAT";
                TempLine."VAT Base Amount" := Current."VAT Base Amount";
                TempLine."VAT %" := Source."VAT %";
                TempLine.Modify();
            until TempLine.Next() = 0;
        TempLine.Reset();
        CheckTotals(Binding, TempTotal, true);
        AppendRecordedDeductions(Binding, TempTaxLine);
        exit(true);
    end;

    procedure ApplyReplacementPurchase(
        PurchaseHeader: Record "Purchase Header"; var TempLine: Record "Purchase Line" temporary;
        var TempTaxLine: Record "Sales Tax Amount Line" temporary; Persist: Boolean): Boolean
    var
        Binding: Record "Sales Tax Document Snapshot";
        Source: Record "Sales Tax Document Snapshot";
        Current: Record "Sales Tax Document Snapshot";
        TempTotal: Record "Sales Tax Document Snapshot" temporary;
        TempRemainder: Record "Sales Tax Document Snapshot" temporary;
        Currency: Record Currency;
    begin
        if not IsReplacement("Sales Tax Document Area"::Purchase, PurchaseHeader."Document Type".AsInteger(), PurchaseHeader."No.") then
            exit(false);
        Binding.Get(false, "Sales Tax Document Area"::Purchase, 2, PurchaseHeader."No.", Binding."Entry Type"::Document, 0);
        CheckPurchaseHeader(PurchaseHeader, Binding);
        if Persist then begin
            ConsumeReplacement(Binding);
            exit(true);
        end;
        Currency.Initialize(PurchaseHeader."Currency Code");
        TempLine.Reset();
        TempLine.SetRange("Prepayment Line", true);
        if TempLine.FindSet() then
            repeat
                GetSourceLine(Binding, TempLine."Line No.", Source);
                Current := Source;
                Current.Quantity := TempLine.Quantity;
                Current."Quantity (Base)" := TempLine."Quantity (Base)";
                Current.Amount := TempLine.Amount;
                Current."Line Type" := TempLine.Type.AsInteger();
                Current."No." := TempLine."No.";
                Current."Dimension Set ID" := TempLine."Dimension Set ID";
                Current."Tax Area Code" := TempLine."Tax Area Code";
                Current."Tax Group Code" := TempLine."Tax Group Code";
                Current."Tax Liable" := TempLine."Tax Liable";
                Current."VAT Calculation Type" := TempLine."VAT Calculation Type";
                Current."VAT Identifier" := TempLine."VAT Identifier";
                Current."VAT Bus. Posting Group" := TempLine."VAT Bus. Posting Group";
                Current."VAT Prod. Posting Group" := TempLine."VAT Prod. Posting Group";
                Current."Use Tax" := TempLine."Use Tax";
                Current."Prepayment Line" := true;
                AllocateLine(Source, Current, TempTotal, TempRemainder, Currency."Amount Rounding Precision");
                TempLine."Amount Including VAT" := Current."Amount Including VAT";
                TempLine."VAT Base Amount" := Current."VAT Base Amount";
                TempLine."VAT %" := Source."VAT %";
                TempLine."Tax To Be Expensed" := Current."Expense Amount FCY";
                TempLine.Modify();
            until TempLine.Next() = 0;
        TempLine.Reset();
        CheckTotals(Binding, TempTotal, true);
        AppendRecordedDeductions(Binding, TempTaxLine);
        exit(true);
    end;

    local procedure AppendRecordedDeductions(Binding: Record "Sales Tax Document Snapshot"; var TempTaxLine: Record "Sales Tax Amount Line" temporary)
    var
        Source: Record "Sales Tax Document Snapshot";
        TaxLine: Record "Sales Tax Amount Line";
    begin
        SetScope(Source, true, Binding."Document Area", 2, Binding."Source Invoice No.", 1);
        Source.SetFilter("Tax Allocation Entry No.", '<>%1', 0);
        if Source.FindSet() then
            repeat
                TaxLine.Init();
                TaxLine.TransferFields(Source);
                TaxLine."Tax Amounts Specified" := true;
                TempTaxLine.InsertRecordedTaxLine(TaxLine);
            until Source.Next() = 0;
        TempTaxLine.Reset();
    end;

    local procedure ConsumeReplacement(Binding: Record "Sales Tax Document Snapshot")
    var
        Source: Record "Sales Tax Document Snapshot";
        Consumption: Record "Sales Tax Document Snapshot";
        TempAllocation: Record "Sales Tax Prepayment Buffer" temporary;
        TempScope: Record "Sales Tax Prepayment Buffer" temporary;
        PrepaymentTax: Codeunit "Sales Tax Prepayment Mgt.";
    begin
        Source.LockTable();
        Source.Get(true, Binding."Document Area", 2, Binding."Source Invoice No.", Source."Entry Type"::Document, 0);
        CheckPrepaymentReuse(Source);
        SetScope(Consumption, true, Binding."Document Area", 2, Binding."Source Invoice No.", 3);
        if Consumption.FindSet() then
            repeat
                CopySnapshotToAllocation(Consumption, TempAllocation);
                TempAllocation.Insert();
                if Consumption."Prepayment Amount" <> 0 then begin
                    TempScope.Init();
                    TempScope."Document Area" := Binding."Document Area";
                    TempScope."Order No." := Consumption."Order No.";
                    TempScope."Order Line No." := Consumption."Order Line No.";
                    TempScope."Tax Base Amount FCY" := Consumption."Prepayment Amount";
                    TempScope."Tax Base Amount" := Consumption."Prepayment Amount";
                    TempScope."Deducted Tax Base Amount" := Consumption."Prepayment Amount LCY";
                    TempScope.Insert();
                end;
            until Consumption.Next() = 0;
        PrepaymentTax.ConsumeRecorded(TempAllocation);
        CaptureConsumption(Binding."Document Area", Binding."Document Type", Binding."Document No.", TempAllocation, TempScope);
        if Consumption.FindSet() then
            repeat
                UpdateOrderPrepayment(Consumption, -1);
            until Consumption.Next() = 0;
    end;

    procedure CaptureConsumption(
        DocumentArea: Enum "Sales Tax Document Area"; DocumentType: Integer; DocumentNo: Code[20];
        var TempAllocation: Record "Sales Tax Prepayment Buffer" temporary;
        var TempScope: Record "Sales Tax Prepayment Buffer" temporary)
    var
        Snapshot: Record "Sales Tax Document Snapshot";
        EntryNo: Integer;
        FirstAllocation: Boolean;
    begin
        SetScope(Snapshot, false, DocumentArea, DocumentType, DocumentNo, 3);
        Snapshot.DeleteAll();
        TempScope.Reset();
        if TempScope.FindSet() then
            repeat
                FirstAllocation := true;
                TempAllocation.Reset();
                TempAllocation.SetRange("Order No.", TempScope."Order No.");
                TempAllocation.SetRange("Order Line No.", TempScope."Order Line No.");
                if TempAllocation.FindSet() then
                    repeat
                        EntryNo += 1;
                        InitSnapshot(Snapshot, false, DocumentArea, DocumentType, DocumentNo, 3, EntryNo);
                        CopyAllocationToSnapshot(TempAllocation, Snapshot);
                        if FirstAllocation then begin
                            Snapshot."Prepayment Amount" := TempScope."Tax Base Amount FCY";
                            Snapshot."Prepayment Amount LCY" :=
                                Round(TempScope."Deducted Tax Base Amount" * TempScope."Tax Base Amount FCY" / TempScope."Tax Base Amount");
                            FirstAllocation := false;
                        end;
                        Snapshot.Insert();
                    until TempAllocation.Next() = 0;
            until TempScope.Next() = 0;
        TempAllocation.Reset();
    end;

    local procedure MoveConsumption(DocumentArea: Enum "Sales Tax Document Area"; DocumentType: Integer; DocumentNo: Code[20]; PostedDocumentNo: Code[20])
    var
        Working: Record "Sales Tax Document Snapshot";
        PostedSnapshot: Record "Sales Tax Document Snapshot";
    begin
        SetScope(Working, false, DocumentArea, DocumentType, DocumentNo, 3);
        if Working.FindSet() then
            repeat
                PostedSnapshot := Working;
                PostedSnapshot.Posted := true;
                PostedSnapshot."Document Type" := 2;
                if DocumentType in [3, 5] then
                    PostedSnapshot."Document Type" := 3;
                PostedSnapshot."Document No." := PostedDocumentNo;
                PostedSnapshot.Insert();
            until Working.Next() = 0;
        Working.DeleteAll();
    end;

    local procedure CopyAllocationToSnapshot(Allocation: Record "Sales Tax Prepayment Buffer"; var Snapshot: Record "Sales Tax Document Snapshot")
    begin
        Snapshot."Order No." := Allocation."Order No.";
        Snapshot."Order Line No." := Allocation."Order Line No.";
        Snapshot."Tax Area Code" := Allocation."Tax Area Code";
        Snapshot."Tax Area Code for Key" := Allocation."Tax Area Code for Key";
        Snapshot."Tax Jurisdiction Code" := Allocation."Tax Jurisdiction Code";
        Snapshot."Tax Group Code" := Allocation."Tax Group Code";
        Snapshot."Expense/Capitalize" := Allocation."Expense/Capitalize";
        Snapshot."Use Tax" := Allocation."Use Tax";
        Snapshot."Tax %" := Allocation."Tax %";
        Snapshot."Tax Amount" := Allocation."Tax Amount";
        Snapshot."Tax Amount FCY" := Allocation."Tax Amount FCY";
        Snapshot."Tax Base Amount" := Allocation."Tax Base Amount";
        Snapshot."Tax Base Amount FCY" := Allocation."Tax Base Amount FCY";
        Snapshot."G/L Account No." := Allocation."G/L Account No.";
        Snapshot."Dimension Set ID" := Allocation."Dimension Set ID";
        Snapshot."Job No." := Allocation."Job No.";
    end;

    local procedure CopySnapshotToAllocation(Snapshot: Record "Sales Tax Document Snapshot"; var Allocation: Record "Sales Tax Prepayment Buffer")
    begin
        Allocation.Init();
        Allocation."Document Area" := Snapshot."Document Area";
        Allocation."Order No." := Snapshot."Order No.";
        Allocation."Order Line No." := Snapshot."Order Line No.";
        Allocation."Tax Area Code" := Snapshot."Tax Area Code";
        Allocation."Tax Area Code for Key" := Snapshot."Tax Area Code for Key";
        Allocation."Tax Jurisdiction Code" := Snapshot."Tax Jurisdiction Code";
        Allocation."Tax Group Code" := Snapshot."Tax Group Code";
        Allocation."Expense/Capitalize" := Snapshot."Expense/Capitalize";
        Allocation."Use Tax" := Snapshot."Use Tax";
        Allocation."Tax %" := Snapshot."Tax %";
        Allocation."Tax Amount" := Snapshot."Tax Amount";
        Allocation."Tax Amount FCY" := Snapshot."Tax Amount FCY";
        Allocation."Tax Base Amount" := Snapshot."Tax Base Amount";
        Allocation."Tax Base Amount FCY" := Snapshot."Tax Base Amount FCY";
        Allocation."G/L Account No." := Snapshot."G/L Account No.";
        Allocation."Dimension Set ID" := Snapshot."Dimension Set ID";
        Allocation."Job No." := Snapshot."Job No.";
    end;

    local procedure ReversePrepayments(Source: Record "Sales Tax Document Snapshot")
    var
        Consumption: Record "Sales Tax Document Snapshot";
        Allocation: Record "Sales Tax Prepayment Buffer";
        PrepaymentTax: Codeunit "Sales Tax Prepayment Mgt.";
    begin
        SetScope(Consumption, true, Source."Document Area", 2, Source."Document No.", 3);
        if Consumption.FindSet() then
            repeat
                CopySnapshotToAllocation(Consumption, Allocation);
                PrepaymentTax.RestoreDeduction(Allocation);
            until Consumption.Next() = 0;
        if Consumption.FindSet() then
            repeat
                UpdateOrderPrepayment(Consumption, 1);
            until Consumption.Next() = 0;
    end;

    local procedure UpdateOrderPrepayment(Consumption: Record "Sales Tax Document Snapshot"; Sign: Integer)
    var
        SalesLine: Record "Sales Line";
        PurchaseLine: Record "Purchase Line";
        PrepaymentTax: Codeunit "Sales Tax Prepayment Mgt.";
    begin
        if Consumption."Prepayment Amount" = 0 then
            exit;
        if Consumption."Document Area" = "Sales Tax Document Area"::Sales then begin
            if not SalesLine.Get(SalesLine."Document Type"::Order, Consumption."Order No.", Consumption."Order Line No.") then
                exit;
            SalesLine."Prepmt. Amount Inv. (LCY)" += Sign * Consumption."Prepayment Amount LCY";
            SalesLine."Prepmt. VAT Amount Inv. (LCY)" :=
                PrepaymentTax.GetRecordedTax(Consumption."Document Area", Consumption."Order No.", Consumption."Order Line No.", true, false);
            SalesLine."Prepmt Amt Deducted" -= Sign * Consumption."Prepayment Amount";
            SalesLine.CalcPrepaymentToDeduct();
            SalesLine.Modify(true);
        end else begin
            if not PurchaseLine.Get(PurchaseLine."Document Type"::Order, Consumption."Order No.", Consumption."Order Line No.") then
                exit;
            PurchaseLine."Prepmt. Amount Inv. (LCY)" += Sign * Consumption."Prepayment Amount LCY";
            PurchaseLine."Prepmt. VAT Amount Inv. (LCY)" :=
                PrepaymentTax.GetRecordedTax(Consumption."Document Area", Consumption."Order No.", Consumption."Order Line No.", true, false);
            PurchaseLine."Prepmt Amt Deducted" -= Sign * Consumption."Prepayment Amount";
            PurchaseLine.CalcPrepaymentToDeduct();
            PurchaseLine.Modify(true);
        end;
    end;

    procedure HasReversedPrepayments(DocumentArea: Enum "Sales Tax Document Area"; InvoiceNo: Code[20]): Boolean
    var
        Source: Record "Sales Tax Document Snapshot";
    begin
        if not Source.Get(true, DocumentArea, 2, InvoiceNo, Source."Entry Type"::Document, 0) then
            exit(false);
        if Source."Reversed By Doc. No." = '' then
            exit(false);
        SetScope(Source, true, DocumentArea, 2, InvoiceNo, 3);
        exit(not Source.IsEmpty());
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Correct Posted Sales Invoice", 'OnUpdateSalesOrderLinePrepmtAmountOnBeforeUpdatePrepmtAmounts', '', false, false)]
    local procedure SkipSalesPrepaymentRatio(SalesInvoiceLine: Record "Sales Invoice Line"; var IsHandled: Boolean)
    begin
        if HasReversedPrepayments("Sales Tax Document Area"::Sales, SalesInvoiceLine."Document No.") then
            IsHandled := true;
    end;

    [EventSubscriber(ObjectType::Table, Database::"Sales Header", 'OnAfterDeleteEvent', '', false, false)]
    local procedure DeleteSalesBinding(var Rec: Record "Sales Header")
    var
        Snapshot: Record "Sales Tax Document Snapshot";
    begin
        if Rec.IsTemporary() then
            exit;
        SetScope(Snapshot, false, "Sales Tax Document Area"::Sales, Rec."Document Type".AsInteger(), Rec."No.", -1);
        Snapshot.DeleteAll();
    end;

    [EventSubscriber(ObjectType::Table, Database::"Purchase Header", 'OnAfterDeleteEvent', '', false, false)]
    local procedure DeletePurchaseBinding(var Rec: Record "Purchase Header")
    var
        Snapshot: Record "Sales Tax Document Snapshot";
    begin
        if Rec.IsTemporary() then
            exit;
        SetScope(Snapshot, false, "Sales Tax Document Area"::Purchase, Rec."Document Type".AsInteger(), Rec."No.", -1);
        Snapshot.DeleteAll();
    end;

    local procedure MapLine(DocumentArea: Enum "Sales Tax Document Area"; DocumentType: Integer; DocumentNo: Code[20]; LineNo: Integer; SourceLineNo: Integer)
    var
        Binding: Record "Sales Tax Document Snapshot";
        Mapping: Record "Sales Tax Document Snapshot";
    begin
        if not Binding.Get(false, DocumentArea, DocumentType, DocumentNo, Binding."Entry Type"::Document, 0) or Binding.Ready then
            exit;
        InitSnapshot(Mapping, false, DocumentArea, DocumentType, DocumentNo, 2, LineNo);
        Mapping."Source Line No." := SourceLineNo;
        Mapping.Insert();
    end;

    local procedure SetReady(var Binding: Record "Sales Tax Document Snapshot"; DocumentArea: Enum "Sales Tax Document Area"; DocumentType: Integer; DocumentNo: Code[20]): Boolean
    begin
        if not Binding.Get(false, DocumentArea, DocumentType, DocumentNo, Binding."Entry Type"::Document, 0) or Binding.Ready then
            exit(false);
        Binding.Ready := true;
        Binding.Modify();
        exit(true);
    end;

    local procedure SharedTaxEnabled(TaxAreaCode: Code[20]): Boolean
    var
        TaxArea: Record "Tax Area";
    begin
        if TaxAreaCode = '' then
            exit(false);
        TaxArea.Get(TaxAreaCode);
        exit(TaxArea.IsDocumentTaxModeConfigurable() and (TaxArea.GetSalesTaxCalculationMode() <> "Sales Tax Calculation Mode"::Legacy));
    end;

    local procedure HasPostedSalesTax(DocumentArea: Enum "Sales Tax Document Area"; InvoiceNo: Code[20]): Boolean
    var
        SalesInvoiceLine: Record "Sales Invoice Line";
        PurchaseInvoiceLine: Record "Purch. Inv. Line";
    begin
        if DocumentArea = "Sales Tax Document Area"::Sales then begin
            SalesInvoiceLine.SetRange("Document No.", InvoiceNo);
            SalesInvoiceLine.SetRange("VAT Calculation Type", SalesInvoiceLine."VAT Calculation Type"::"Sales Tax");
            exit(not SalesInvoiceLine.IsEmpty());
        end;
        PurchaseInvoiceLine.SetRange("Document No.", InvoiceNo);
        PurchaseInvoiceLine.SetRange("VAT Calculation Type", PurchaseInvoiceLine."VAT Calculation Type"::"Sales Tax");
        exit(not PurchaseInvoiceLine.IsEmpty());
    end;

    local procedure HasSourceDocumentTax(DocumentArea: Enum "Sales Tax Document Area"; DocumentType: Integer; DocumentNo: Code[20]): Boolean
    var
        SalesLine: Record "Sales Line";
        PurchaseLine: Record "Purchase Line";
    begin
        if DocumentArea = "Sales Tax Document Area"::Sales then begin
            SalesLine.SetRange("Document Type", DocumentType);
            SalesLine.SetRange("Document No.", DocumentNo);
            SalesLine.SetRange("VAT Calculation Type", SalesLine."VAT Calculation Type"::"Sales Tax");
            exit(not SalesLine.IsEmpty());
        end;
        PurchaseLine.SetRange("Document Type", DocumentType);
        PurchaseLine.SetRange("Document No.", DocumentNo);
        PurchaseLine.SetRange("VAT Calculation Type", PurchaseLine."VAT Calculation Type"::"Sales Tax");
        exit(not PurchaseLine.IsEmpty());
    end;

    local procedure SetScope(var Snapshot: Record "Sales Tax Document Snapshot"; Posted: Boolean; DocumentArea: Enum "Sales Tax Document Area"; DocumentType: Integer; DocumentNo: Code[20]; EntryType: Integer)
    begin
        Snapshot.Reset();
        Snapshot.SetRange(Posted, Posted);
        Snapshot.SetRange("Document Area", DocumentArea);
        Snapshot.SetRange("Document Type", DocumentType);
        Snapshot.SetRange("Document No.", DocumentNo);
        if EntryType >= 0 then
            Snapshot.SetRange("Entry Type", EntryType);
    end;

    local procedure InitSnapshot(var Snapshot: Record "Sales Tax Document Snapshot"; Posted: Boolean; DocumentArea: Enum "Sales Tax Document Area"; DocumentType: Integer; DocumentNo: Code[20]; EntryType: Integer; EntryNo: Integer)
    begin
        Snapshot.Init();
        Snapshot.Posted := Posted;
        Snapshot."Document Area" := DocumentArea;
        Snapshot."Document Type" := DocumentType;
        Snapshot."Document No." := DocumentNo;
        Snapshot."Entry Type" := EntryType;
        Snapshot."Entry No." := EntryNo;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Copy Document Mgt.", 'OnBeforeCopySalesDocForInvoiceCancelling', '', false, false)]
    local procedure BeforeCopySalesInvoice(var ToSalesHeader: Record "Sales Header"; FromDocNo: Code[20])
    var
        SourceHeader: Record "Sales Invoice Header";
    begin
        SourceHeader.Get(FromDocNo);
        Bind("Sales Tax Document Area"::Sales, ToSalesHeader."Document Type".AsInteger(), ToSalesHeader."No.", FromDocNo, SourceHeader."Tax Area Code");
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Copy Document Mgt.", 'OnBeforeCopyPurchaseDocForInvoiceCancelling', '', false, false)]
    local procedure BeforeCopyPurchaseInvoice(var ToPurchaseHeader: Record "Purchase Header"; FromDocNo: Code[20])
    var
        SourceHeader: Record "Purch. Inv. Header";
    begin
        SourceHeader.Get(FromDocNo);
        Bind("Sales Tax Document Area"::Purchase, ToPurchaseHeader."Document Type".AsInteger(), ToPurchaseHeader."No.", FromDocNo, SourceHeader."Tax Area Code");
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Copy Document Mgt.", 'OnCopySalesDocLineOnAfterCalcCopyThisLine', '', false, false)]
    local procedure CopySalesPrepaymentLine(ToSalesHeader: Record "Sales Header"; FromSalesHeader: Record "Sales Header"; ToSalesLine: Record "Sales Line"; var CopyThisLine: Boolean)
    var
        Binding: Record "Sales Tax Document Snapshot";
    begin
        if not ToSalesLine."Prepayment Line" then
            exit;
        if Binding.Get(false, "Sales Tax Document Area"::Sales, ToSalesHeader."Document Type".AsInteger(), ToSalesHeader."No.", Binding."Entry Type"::Document, 0) then
            if not Binding.Ready and (Binding."Source Invoice No." = FromSalesHeader."No.") then
                CopyThisLine := true;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Copy Document Mgt.", 'OnCopyPurchDocLineOnAfterCalcCopyThisLine', '', false, false)]
    local procedure CopyPurchasePrepaymentLine(ToPurchHeader: Record "Purchase Header"; FromPurchHeader: Record "Purchase Header"; FromPurchLine: Record "Purchase Line"; var CopyThisLine: Boolean)
    var
        Binding: Record "Sales Tax Document Snapshot";
    begin
        if not FromPurchLine."Prepayment Line" then
            exit;
        if Binding.Get(false, "Sales Tax Document Area"::Purchase, ToPurchHeader."Document Type".AsInteger(), ToPurchHeader."No.", Binding."Entry Type"::Document, 0) then
            if not Binding.Ready and (Binding."Source Invoice No." = FromPurchHeader."No.") then
                CopyThisLine := true;
    end;

    [EventSubscriber(ObjectType::Table, Database::"Sales Line", 'OnBeforeMaxQtyToInvoice', '', false, false)]
    local procedure KeepSalesPrepaymentQuantity(SalesLine: Record "Sales Line"; var MaxQty: Decimal; var IsHandled: Boolean)
    var
        Binding: Record "Sales Tax Document Snapshot";
    begin
        if not SalesLine."Prepayment Line" then
            exit;
        if not Binding.Get(false, "Sales Tax Document Area"::Sales, SalesLine."Document Type".AsInteger(), SalesLine."Document No.", Binding."Entry Type"::Document, 0) or
           (Binding."Source Invoice No." = '')
        then
            exit;
        // The binding already exists while copied deduction lines are being initialized.
        MaxQty := SalesLine.Quantity - SalesLine."Quantity Invoiced";
        IsHandled := true;
    end;

    [EventSubscriber(ObjectType::Table, Database::"Purchase Line", 'OnBeforeMaxQtyToInvoice', '', false, false)]
    local procedure KeepPurchasePrepaymentQuantity(PurchaseLine: Record "Purchase Line"; var MaxQty: Decimal; var IsHandled: Boolean)
    var
        Binding: Record "Sales Tax Document Snapshot";
    begin
        if not PurchaseLine."Prepayment Line" then
            exit;
        if not Binding.Get(false, "Sales Tax Document Area"::Purchase, PurchaseLine."Document Type".AsInteger(), PurchaseLine."Document No.", Binding."Entry Type"::Document, 0) or
           (Binding."Source Invoice No." = '')
        then
            exit;
        MaxQty := PurchaseLine.Quantity - PurchaseLine."Quantity Invoiced";
        IsHandled := true;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Copy Document Mgt.", 'OnAfterCopySalesLineFromSalesLineBuffer', '', false, false)]
    local procedure AfterCopySalesLine(var ToSalesLine: Record "Sales Line"; FromSalesInvLine: Record "Sales Invoice Line")
    begin
        MapLine("Sales Tax Document Area"::Sales, ToSalesLine."Document Type".AsInteger(), ToSalesLine."Document No.", ToSalesLine."Line No.", FromSalesInvLine."Line No.");
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Copy Document Mgt.", 'OnAfterCopyPurchLineFromPurchLineBuffer', '', false, false)]
    local procedure AfterCopyPurchaseLine(var ToPurchLine: Record "Purchase Line"; FromPurchInvLine: Record "Purch. Inv. Line")
    begin
        MapLine("Sales Tax Document Area"::Purchase, ToPurchLine."Document Type".AsInteger(), ToPurchLine."Document No.", ToPurchLine."Line No.", FromPurchInvLine."Line No.");
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Copy Document Mgt.", 'OnAfterCopySalesDocForInvoiceCancelling', '', false, false)]
    local procedure AfterCopySalesInvoice(var ToSalesHeader: Record "Sales Header")
    var
        Binding: Record "Sales Tax Document Snapshot";
        SalesLine: Record "Sales Line";
        TempTaxLine: Record "Sales Tax Amount Line" temporary;
    begin
        if SetReady(Binding, "Sales Tax Document Area"::Sales, ToSalesHeader."Document Type".AsInteger(), ToSalesHeader."No.") then
            if not CalculateSales(ToSalesHeader, SalesLine, TempTaxLine) then
                CalculateReplacementSales(ToSalesHeader, SalesLine, TempTaxLine);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Copy Document Mgt.", 'OnAfterCopyPurchaseDocument', '', false, false)]
    local procedure AfterCopyPurchaseInvoice(var ToPurchaseHeader: Record "Purchase Header")
    var
        Binding: Record "Sales Tax Document Snapshot";
        PurchaseLine: Record "Purchase Line";
        TempTaxLine: Record "Sales Tax Amount Line" temporary;
    begin
        if SetReady(Binding, "Sales Tax Document Area"::Purchase, ToPurchaseHeader."Document Type".AsInteger(), ToPurchaseHeader."No.") then
            if not CalculatePurchase(ToPurchaseHeader, PurchaseLine, TempTaxLine) then
                CalculateReplacementPurchase(ToPurchaseHeader, PurchaseLine, TempTaxLine);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Sales-Post", 'OnBeforeSalesInvLineInsert', '', false, false)]
    local procedure BeforeSalesInvoiceLineInsert(var SalesInvLine: Record "Sales Invoice Line"; SalesInvHeader: Record "Sales Invoice Header"; PostingSalesLine: Record "Sales Line")
    var
        Snapshot: Record "Sales Tax Document Snapshot";
    begin
        if SalesInvLine.IsTemporary() or not SharedTaxEnabled(SalesInvHeader."Tax Area Code") or SalesInvHeader."Prepayment Invoice" then
            exit;
        if not HasSourceDocumentTax("Sales Tax Document Area"::Sales, PostingSalesLine."Document Type".AsInteger(), PostingSalesLine."Document No.") then
            exit;
        InitSnapshot(Snapshot, true, "Sales Tax Document Area"::Sales, 2, SalesInvLine."Document No.", 2, SalesInvLine."Line No.");
        Snapshot."Line Type" := SalesInvLine.Type.AsInteger();
        Snapshot."No." := SalesInvLine."No.";
        Snapshot.Quantity := SalesInvLine.Quantity;
        Snapshot."Quantity (Base)" := SalesInvLine."Quantity (Base)";
        Snapshot.Amount := SalesInvLine.Amount;
        Snapshot."Amount Including VAT" := SalesInvLine."Amount Including VAT";
        Snapshot."VAT Base Amount" := SalesInvLine."VAT Base Amount";
        Snapshot."VAT %" := SalesInvLine."VAT %";
        Snapshot."Tax Area Code" := SalesInvLine."Tax Area Code";
        Snapshot."Tax Group Code" := SalesInvLine."Tax Group Code";
        Snapshot."Tax Liable" := SalesInvLine."Tax Liable";
        Snapshot."VAT Calculation Type" := SalesInvLine."VAT Calculation Type";
        Snapshot."VAT Identifier" := SalesInvLine."VAT Identifier";
        Snapshot."VAT Bus. Posting Group" := SalesInvLine."VAT Bus. Posting Group";
        Snapshot."VAT Prod. Posting Group" := SalesInvLine."VAT Prod. Posting Group";
        Snapshot."Dimension Set ID" := SalesInvLine."Dimension Set ID";
        Snapshot."Prepayment Line" := SalesInvLine."Prepayment Line";
        Snapshot."Prepmt. Rounding Amount LCY" := PostingSalesLine."Prepmt. Amount Inv. (LCY)";
        Snapshot."Prepmt. VAT Rounding LCY" := PostingSalesLine."Prepmt. VAT Amount Inv. (LCY)";
        Snapshot."Prepayment %" := PostingSalesLine."Prepayment %";
        Snapshot.Insert();
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Purch.-Post", 'OnBeforePurchInvLineInsert', '', false, false)]
    local procedure BeforePurchaseInvoiceLineInsert(var PurchInvLine: Record "Purch. Inv. Line"; var PurchInvHeader: Record "Purch. Inv. Header"; var PurchaseLine: Record "Purchase Line"; var xPurchaseLine: Record "Purchase Line")
    var
        Snapshot: Record "Sales Tax Document Snapshot";
    begin
        if PurchInvLine.IsTemporary() or not SharedTaxEnabled(PurchInvHeader."Tax Area Code") or PurchInvHeader."Prepayment Invoice" then
            exit;
        if not HasSourceDocumentTax("Sales Tax Document Area"::Purchase, PurchaseLine."Document Type".AsInteger(), PurchaseLine."Document No.") then
            exit;
        InitSnapshot(Snapshot, true, "Sales Tax Document Area"::Purchase, 2, PurchInvLine."Document No.", 2, PurchInvLine."Line No.");
        Snapshot."Line Type" := PurchInvLine.Type.AsInteger();
        Snapshot."No." := PurchInvLine."No.";
        Snapshot.Quantity := PurchInvLine.Quantity;
        Snapshot."Quantity (Base)" := PurchInvLine."Quantity (Base)";
        Snapshot.Amount := PurchInvLine.Amount;
        Snapshot."Amount Including VAT" := PurchInvLine."Amount Including VAT";
        Snapshot."VAT Base Amount" := PurchInvLine."VAT Base Amount";
        Snapshot."VAT %" := PurchInvLine."VAT %";
        Snapshot."Tax Area Code" := PurchInvLine."Tax Area Code";
        Snapshot."Tax Group Code" := PurchInvLine."Tax Group Code";
        Snapshot."Tax Liable" := PurchInvLine."Tax Liable";
        Snapshot."VAT Calculation Type" := PurchInvLine."VAT Calculation Type";
        Snapshot."VAT Identifier" := PurchInvLine."VAT Identifier";
        Snapshot."VAT Bus. Posting Group" := PurchInvLine."VAT Bus. Posting Group";
        Snapshot."VAT Prod. Posting Group" := PurchInvLine."VAT Prod. Posting Group";
        Snapshot."Use Tax" := PurchInvLine."Use Tax";
        Snapshot."Dimension Set ID" := PurchInvLine."Dimension Set ID";
        Snapshot."Prepayment Line" := PurchInvLine."Prepayment Line";
        Snapshot."Expense Amount FCY" := xPurchaseLine."Tax To Be Expensed";
        Snapshot."Prepmt. Rounding Amount LCY" := PurchaseLine."Prepmt. Amount Inv. (LCY)";
        Snapshot."Prepmt. VAT Rounding LCY" := PurchaseLine."Prepmt. VAT Amount Inv. (LCY)";
        Snapshot."Prepayment %" := PurchaseLine."Prepayment %";
        Snapshot.Insert();
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Sales-Post", 'OnBeforeAdjustPrepmtAmountLCY', '', false, false)]
    local procedure KeepSalesPrepaymentRounding(SalesHeader: Record "Sales Header"; var PrepmtSalesLine: Record "Sales Line"; var IsHandled: Boolean)
    var
        Binding: Record "Sales Tax Document Snapshot";
        Source: Record "Sales Tax Document Snapshot";
        Sign: Integer;
    begin
        if not PrepmtSalesLine."Prepayment Line" then
            exit;
        if not GetPrepaymentBinding(Binding, "Sales Tax Document Area"::Sales, SalesHeader."Document Type".AsInteger(), SalesHeader."No.", Sign) then
            exit;
        GetSourceLine(Binding, PrepmtSalesLine."Line No.", Source);
        PrepmtSalesLine."Prepmt. Amount Inv. (LCY)" := Sign * Source."Prepmt. Rounding Amount LCY";
        PrepmtSalesLine."Prepmt. VAT Amount Inv. (LCY)" := Sign * Source."Prepmt. VAT Rounding LCY";
        PrepmtSalesLine."Prepayment %" := Source."Prepayment %";
        IsHandled := true;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Purch.-Post", 'OnBeforeAdjustPrepmtAmountLCY', '', false, false)]
    local procedure KeepPurchasePrepaymentRounding(PurchaseHeader: Record "Purchase Header"; var PrepmtPurchaseLine: Record "Purchase Line"; var IsHandled: Boolean)
    var
        Binding: Record "Sales Tax Document Snapshot";
        Source: Record "Sales Tax Document Snapshot";
        Sign: Integer;
    begin
        if not PrepmtPurchaseLine."Prepayment Line" then
            exit;
        if not GetPrepaymentBinding(Binding, "Sales Tax Document Area"::Purchase, PurchaseHeader."Document Type".AsInteger(), PurchaseHeader."No.", Sign) then
            exit;
        GetSourceLine(Binding, PrepmtPurchaseLine."Line No.", Source);
        PrepmtPurchaseLine."Prepmt. Amount Inv. (LCY)" := Sign * Source."Prepmt. Rounding Amount LCY";
        PrepmtPurchaseLine."Prepmt. VAT Amount Inv. (LCY)" := Sign * Source."Prepmt. VAT Rounding LCY";
        PrepmtPurchaseLine."Prepayment %" := Source."Prepayment %";
        IsHandled := true;
    end;

    local procedure GetPrepaymentBinding(var Binding: Record "Sales Tax Document Snapshot"; DocumentArea: Enum "Sales Tax Document Area"; DocumentType: Integer; DocumentNo: Code[20]; var Sign: Integer): Boolean
    begin
        Sign := -1;
        if GetCorrectiveBinding(Binding, DocumentArea, DocumentType, DocumentNo) then
            exit(true);
        if not IsReplacement(DocumentArea, DocumentType, DocumentNo) then
            exit(false);
        Sign := 1;
        Binding.Get(false, DocumentArea, DocumentType, DocumentNo, Binding."Entry Type"::Document, 0);
        exit(true);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Sales-Post", 'OnBeforePostSalesDoc', '', false, false)]
    local procedure BeforePostSales(var SalesHeader: Record "Sales Header")
    var
        SalesLine: Record "Sales Line";
        TempPreviewLine: Record "Sales Line" temporary;
        TempTaxLine: Record "Sales Tax Amount Line" temporary;
    begin
        PreviewSales(SalesHeader, SalesLine, TempPreviewLine, TempTaxLine, true);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Purch.-Post", 'OnBeforePostPurchaseDoc', '', false, false)]
    local procedure BeforePostPurchase(var PurchaseHeader: Record "Purchase Header")
    var
        PurchaseLine: Record "Purchase Line";
        TempPreviewLine: Record "Purchase Line" temporary;
        TempTaxLine: Record "Sales Tax Amount Line" temporary;
    begin
        PreviewPurchase(PurchaseHeader, PurchaseLine, TempPreviewLine, TempTaxLine, true);
    end;
}
