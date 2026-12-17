// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Finance.SalesTax;

using Microsoft.Finance.Currency;
using Microsoft.Finance.GeneralLedger.Account;
using Microsoft.Finance.GeneralLedger.Journal;
using Microsoft.Finance.GeneralLedger.Posting;
using Microsoft.Finance.VAT.Setup;
using Microsoft.Purchases.Document;
using Microsoft.Purchases.Posting;
using Microsoft.Purchases.Setup;
using Microsoft.Purchases.Vendor;
using Microsoft.Sales.Customer;
using Microsoft.Sales.Document;
using Microsoft.Sales.Posting;
using Microsoft.Sales.Setup;

codeunit 412 "Sales Tax Document Integration"
{
    Access = Internal;
    Permissions = TableData "Sales Line" = rim,
                  TableData "Purchase Line" = rim;

    var
        SalesTaxDocumentCalculate: Codeunit "Sales Tax Document Calculate";
        InvoiceDiscountBaseErr: Label 'The invoice discount must not exceed the amount of the lines that allow invoice discounts, and that amount must not be zero.';
        TaxSpecificationChangedErr: Label 'The document has changed since the tax details were calculated. Reopen statistics and enter the tax difference again.';
        TaxDifferenceLimitErr: Label 'The total tax difference must not exceed %1 in local currency.', Comment = '%1 = maximum tax difference in LCY';
        OppositeTaxDifferenceErr: Label 'Manual tax differences cannot be saved for both positive and negative tax bases with the same tax jurisdiction, tax group, and tax rate.';
        UnsupportedRoundingTaxErr: Label 'Invoice rounding does not support VAT calculation type %1.', Comment = '%1 = VAT calculation type';

    procedure PreviewSalesStatistics(
        SalesHeader: Record "Sales Header"; var SalesLine: Record "Sales Line";
        var TempPreviewSalesLine: Record "Sales Line" temporary; var TempSalesTaxAmountLine: Record "Sales Tax Amount Line" temporary;
        var TotalSalesLine: Record "Sales Line"; var TotalSalesLineLCY: Record "Sales Line"; var TotalAdjCostLCY: Decimal)
    var
        SavedSalesLine: Record "Sales Line";
        TempSalesLine: Record "Sales Line" temporary;
        SalesTaxCalculate: Codeunit "Sales Tax Calculate";
        SalesPost: Codeunit "Sales-Post";
        CorrectionTax: Codeunit "Sales Tax Correction Mgt.";
    begin
        if CorrectionTax.PreviewSales(SalesHeader, SalesLine, TempPreviewSalesLine, TempSalesTaxAmountLine, false) then begin
            SetStatisticsTaxBaseline(TempSalesTaxAmountLine);
            SalesPost.SumDocumentTaxLines(SalesHeader, TempPreviewSalesLine, TotalSalesLine, TotalSalesLineLCY, TotalAdjCostLCY);
            exit;
        end;
        if CorrectionTax.PreviewReplacementSales(SalesHeader, SalesLine, TempPreviewSalesLine, TempSalesTaxAmountLine) then begin
            SetStatisticsTaxBaseline(TempSalesTaxAmountLine);
            AddSalesInvoiceRounding(SalesHeader, TempPreviewSalesLine, TempSalesTaxAmountLine);
            SalesPost.SumDocumentTaxLines(SalesHeader, TempPreviewSalesLine, TotalSalesLine, TotalSalesLineLCY, TotalAdjCostLCY);
            exit;
        end;
        SavedSalesLine.Copy(SalesLine);
        SalesLine.Reset();
        SalesLine.SetRange("Document Type", SalesHeader."Document Type");
        SalesLine.SetRange("Document No.", SalesHeader."No.");
        if SalesLine.FindSet() then
            repeat
                CopySalesStatisticsLine(SalesHeader, SalesLine, TempSalesLine);
            until SalesLine.Next() = 0;
        SalesLine.Copy(SavedSalesLine);
        TempPreviewSalesLine.Reset();
        TempPreviewSalesLine.DeleteAll();
        TempSalesTaxAmountLine.Reset();
        TempSalesTaxAmountLine.DeleteAll();
        SalesTaxCalculate.PreviewSalesDocumentTax(
            SalesHeader, TempSalesLine, false, TempPreviewSalesLine, TempSalesTaxAmountLine);
        SetStatisticsTaxBaseline(TempSalesTaxAmountLine);
        AddSalesInvoiceRounding(SalesHeader, TempPreviewSalesLine, TempSalesTaxAmountLine);
        SalesPost.SumDocumentTaxLines(SalesHeader, TempPreviewSalesLine, TotalSalesLine, TotalSalesLineLCY, TotalAdjCostLCY);
    end;

    procedure PreviewPurchaseStatistics(
        PurchaseHeader: Record "Purchase Header"; var PurchaseLine: Record "Purchase Line";
        var TempPreviewPurchaseLine: Record "Purchase Line" temporary; var TempSalesTaxAmountLine: Record "Sales Tax Amount Line" temporary;
        var TotalPurchaseLine: Record "Purchase Line"; var TotalPurchaseLineLCY: Record "Purchase Line")
    var
        SavedPurchaseLine: Record "Purchase Line";
        TempPurchaseLine: Record "Purchase Line" temporary;
        SalesTaxCalculate: Codeunit "Sales Tax Calculate";
        PurchPost: Codeunit "Purch.-Post";
        CorrectionTax: Codeunit "Sales Tax Correction Mgt.";
    begin
        if CorrectionTax.PreviewPurchase(PurchaseHeader, PurchaseLine, TempPreviewPurchaseLine, TempSalesTaxAmountLine, false) then begin
            SetStatisticsTaxBaseline(TempSalesTaxAmountLine);
            PurchPost.SumDocumentTaxLines(PurchaseHeader, TempPreviewPurchaseLine, TotalPurchaseLine, TotalPurchaseLineLCY);
            exit;
        end;
        if CorrectionTax.PreviewReplacementPurchase(PurchaseHeader, PurchaseLine, TempPreviewPurchaseLine, TempSalesTaxAmountLine) then begin
            SetStatisticsTaxBaseline(TempSalesTaxAmountLine);
            AddPurchaseInvoiceRounding(PurchaseHeader, TempPreviewPurchaseLine, TempSalesTaxAmountLine);
            PurchPost.SumDocumentTaxLines(PurchaseHeader, TempPreviewPurchaseLine, TotalPurchaseLine, TotalPurchaseLineLCY);
            exit;
        end;
        SavedPurchaseLine.Copy(PurchaseLine);
        PurchaseLine.Reset();
        PurchaseLine.SetRange("Document Type", PurchaseHeader."Document Type");
        PurchaseLine.SetRange("Document No.", PurchaseHeader."No.");
        if PurchaseLine.FindSet() then
            repeat
                CopyPurchaseStatisticsLine(PurchaseHeader, PurchaseLine, TempPurchaseLine);
            until PurchaseLine.Next() = 0;
        PurchaseLine.Copy(SavedPurchaseLine);
        TempPreviewPurchaseLine.Reset();
        TempPreviewPurchaseLine.DeleteAll();
        TempSalesTaxAmountLine.Reset();
        TempSalesTaxAmountLine.DeleteAll();
        SalesTaxCalculate.PreviewPurchaseDocumentTax(
            PurchaseHeader, TempPurchaseLine, false, TempPreviewPurchaseLine, TempSalesTaxAmountLine);
        SetStatisticsTaxBaseline(TempSalesTaxAmountLine);
        AddPurchaseInvoiceRounding(PurchaseHeader, TempPreviewPurchaseLine, TempSalesTaxAmountLine);
        PurchPost.SumDocumentTaxLines(PurchaseHeader, TempPreviewPurchaseLine, TotalPurchaseLine, TotalPurchaseLineLCY);
    end;

    procedure CalculateSalesQuantity(
        SalesHeader: Record "Sales Header"; var SalesLine: Record "Sales Line";
        QtyType: Option General,Invoicing,Shipping; ForPosting: Boolean; IncludePrepayments: Boolean;
        var TempPreviewSalesLine: Record "Sales Line" temporary; var TempSalesTaxAmountLine: Record "Sales Tax Amount Line" temporary)
    var
        SavedSalesLine: Record "Sales Line";
        TempSourceSalesLine: Record "Sales Line" temporary;
        TempScopedSalesLine: Record "Sales Line" temporary;
        TempPrepaymentSalesLine: Record "Sales Line" temporary;
        SalesTaxCalculate: Codeunit "Sales Tax Calculate";
        SalesPost: Codeunit "Sales-Post";
        PrepaymentTax: Codeunit "Sales Tax Prepayment Mgt.";
        CorrectionTax: Codeunit "Sales Tax Correction Mgt.";
    begin
        if CorrectionTax.PreviewSales(SalesHeader, SalesLine, TempPreviewSalesLine, TempSalesTaxAmountLine, ForPosting) then
            exit;
        SavedSalesLine.Copy(SalesLine);
        SalesLine.Reset();
        SalesLine.SetRange("Document Type", SalesHeader."Document Type");
        SalesLine.SetRange("Document No.", SalesHeader."No.");
        if SalesLine.FindSet() then
            repeat
                CopySalesStatisticsLine(SalesHeader, SalesLine, TempSourceSalesLine);
            until SalesLine.Next() = 0;
        SalesLine.Copy(SavedSalesLine);
        TempSourceSalesLine.SetSalesHeader(SalesHeader);
        if ForPosting then
            LimitSalesInvoiceQuantities(SalesHeader, TempSourceSalesLine);
        SalesPost.PrepareDocumentTaxLines(SalesHeader, TempSourceSalesLine, TempScopedSalesLine, QtyType, IncludePrepayments);
        TempPreviewSalesLine.Reset();
        TempPreviewSalesLine.DeleteAll();
        TempSalesTaxAmountLine.Reset();
        TempSalesTaxAmountLine.DeleteAll();
        TempScopedSalesLine.Reset();
        TempScopedSalesLine.SetFilter(Quantity, '<>%1', 0);
        if TempScopedSalesLine.FindSet() then
            repeat
                if (QtyType = QtyType::Invoicing) and IncludePrepayments and TempScopedSalesLine."Prepayment Line" then begin
                    TempPrepaymentSalesLine := TempScopedSalesLine;
                    TempPrepaymentSalesLine.Amount := TempPrepaymentSalesLine."Line Amount" - TempPrepaymentSalesLine."Inv. Discount Amount";
                    TempPrepaymentSalesLine."Amount Including VAT" := TempPrepaymentSalesLine.Amount;
                    TempPrepaymentSalesLine."VAT Base Amount" := TempPrepaymentSalesLine.Amount;
                    TempPrepaymentSalesLine."VAT %" := 0;
                    TempPrepaymentSalesLine.Insert();
                end else
                    CopySalesStatisticsLine(SalesHeader, TempScopedSalesLine, TempPreviewSalesLine);
            until TempScopedSalesLine.Next() = 0;
        SalesTaxCalculate.CalculateSalesDocumentTax(SalesHeader, TempPreviewSalesLine, TempSalesTaxAmountLine, true);
        if TempPrepaymentSalesLine.FindSet() then
            repeat
                TempPreviewSalesLine := TempPrepaymentSalesLine;
                TempPreviewSalesLine.Insert();
            until TempPrepaymentSalesLine.Next() = 0;
        if (QtyType = QtyType::Invoicing) and IncludePrepayments then
            PrepaymentTax.ApplySalesDeductions(SalesHeader, TempSourceSalesLine, TempPreviewSalesLine, TempSalesTaxAmountLine, false);
        TempPreviewSalesLine.Reset();
    end;

    procedure RemoveSalesPostingRoundingLines(SalesHeader: Record "Sales Header"; var TempSalesLine: Record "Sales Line" temporary)
    var
        SavedSalesLine: Record "Sales Line";
        CustomerPostingGroup: Record "Customer Posting Group";
        CorrectionTax: Codeunit "Sales Tax Correction Mgt.";
    begin
        if CorrectionTax.IsCorrection("Sales Tax Document Area"::Sales, SalesHeader."Document Type".AsInteger(), SalesHeader."No.") then
            exit;
        CustomerPostingGroup.Get(SalesHeader."Customer Posting Group");
        SavedSalesLine.Copy(TempSalesLine);
        TempSalesLine.SetRange("System-Created Entry", true);
        TempSalesLine.SetRange(Type, TempSalesLine.Type::"G/L Account");
        TempSalesLine.SetRange("No.", CustomerPostingGroup."Invoice Rounding Account");
        TempSalesLine.DeleteAll();
        TempSalesLine.Copy(SavedSalesLine);
    end;

    procedure RemovePurchasePostingRoundingLines(PurchaseHeader: Record "Purchase Header"; var TempPurchaseLine: Record "Purchase Line" temporary)
    var
        SavedPurchaseLine: Record "Purchase Line";
        VendorPostingGroup: Record "Vendor Posting Group";
        CorrectionTax: Codeunit "Sales Tax Correction Mgt.";
    begin
        if CorrectionTax.IsCorrection("Sales Tax Document Area"::Purchase, PurchaseHeader."Document Type".AsInteger(), PurchaseHeader."No.") then
            exit;
        VendorPostingGroup.Get(PurchaseHeader."Vendor Posting Group");
        SavedPurchaseLine.Copy(TempPurchaseLine);
        TempPurchaseLine.SetRange("System-Created Entry", true);
        TempPurchaseLine.SetRange(Type, TempPurchaseLine.Type::"G/L Account");
        TempPurchaseLine.SetRange("No.", VendorPostingGroup."Invoice Rounding Account");
        TempPurchaseLine.DeleteAll();
        TempPurchaseLine.Copy(SavedPurchaseLine);
    end;

    procedure CalculatePurchaseQuantity(
        PurchaseHeader: Record "Purchase Header"; var PurchaseLine: Record "Purchase Line";
        QtyType: Option General,Invoicing,Shipping; ForPosting: Boolean;
        var TempPreviewPurchaseLine: Record "Purchase Line" temporary; var TempSalesTaxAmountLine: Record "Sales Tax Amount Line" temporary)
    var
        SavedPurchaseLine: Record "Purchase Line";
        TempSourcePurchaseLine: Record "Purchase Line" temporary;
        TempScopedPurchaseLine: Record "Purchase Line" temporary;
        TempPrepaymentPurchaseLine: Record "Purchase Line" temporary;
        SalesTaxCalculate: Codeunit "Sales Tax Calculate";
        PurchPost: Codeunit "Purch.-Post";
        PrepaymentTax: Codeunit "Sales Tax Prepayment Mgt.";
        CorrectionTax: Codeunit "Sales Tax Correction Mgt.";
    begin
        if CorrectionTax.PreviewPurchase(PurchaseHeader, PurchaseLine, TempPreviewPurchaseLine, TempSalesTaxAmountLine, ForPosting) then
            exit;
        SavedPurchaseLine.Copy(PurchaseLine);
        PurchaseLine.Reset();
        PurchaseLine.SetRange("Document Type", PurchaseHeader."Document Type");
        PurchaseLine.SetRange("Document No.", PurchaseHeader."No.");
        if PurchaseLine.FindSet() then
            repeat
                CopyPurchaseStatisticsLine(PurchaseHeader, PurchaseLine, TempSourcePurchaseLine);
            until PurchaseLine.Next() = 0;
        PurchaseLine.Copy(SavedPurchaseLine);
        TempSourcePurchaseLine.SetPurchHeader(PurchaseHeader);
        if ForPosting then
            LimitPurchaseInvoiceQuantities(PurchaseHeader, TempSourcePurchaseLine);
        PurchPost.PrepareDocumentTaxLines(PurchaseHeader, TempSourcePurchaseLine, TempScopedPurchaseLine, QtyType);
        TempPreviewPurchaseLine.Reset();
        TempPreviewPurchaseLine.DeleteAll();
        TempSalesTaxAmountLine.Reset();
        TempSalesTaxAmountLine.DeleteAll();
        TempScopedPurchaseLine.Reset();
        TempScopedPurchaseLine.SetFilter(Quantity, '<>%1', 0);
        if TempScopedPurchaseLine.FindSet() then
            repeat
                if (QtyType = QtyType::Invoicing) and TempScopedPurchaseLine."Prepayment Line" then begin
                    TempPrepaymentPurchaseLine := TempScopedPurchaseLine;
                    TempPrepaymentPurchaseLine.Amount := TempPrepaymentPurchaseLine."Line Amount" - TempPrepaymentPurchaseLine."Inv. Discount Amount";
                    TempPrepaymentPurchaseLine."Amount Including VAT" := TempPrepaymentPurchaseLine.Amount;
                    TempPrepaymentPurchaseLine."VAT Base Amount" := TempPrepaymentPurchaseLine.Amount;
                    TempPrepaymentPurchaseLine."VAT %" := 0;
                    TempPrepaymentPurchaseLine."Tax To Be Expensed" := 0;
                    TempPrepaymentPurchaseLine.Insert();
                end else
                    CopyPurchaseStatisticsLine(PurchaseHeader, TempScopedPurchaseLine, TempPreviewPurchaseLine);
            until TempScopedPurchaseLine.Next() = 0;
        SalesTaxCalculate.CalculatePurchaseDocumentTax(PurchaseHeader, TempPreviewPurchaseLine, TempSalesTaxAmountLine, true);
        if TempPrepaymentPurchaseLine.FindSet() then
            repeat
                TempPreviewPurchaseLine := TempPrepaymentPurchaseLine;
                TempPreviewPurchaseLine.Insert();
            until TempPrepaymentPurchaseLine.Next() = 0;
        if QtyType = QtyType::Invoicing then
            PrepaymentTax.ApplyPurchaseDeductions(PurchaseHeader, TempSourcePurchaseLine, TempPreviewPurchaseLine, TempSalesTaxAmountLine, false);
        TempPreviewPurchaseLine.Reset();
    end;

    local procedure LimitSalesInvoiceQuantities(SalesHeader: Record "Sales Header"; var TempSalesLine: Record "Sales Line" temporary)
    begin
        if TempSalesLine.FindSet() then
            repeat
                if not SalesHeader.Ship then begin
                    TempSalesLine."Qty. to Ship" := 0;
                    TempSalesLine."Qty. to Ship (Base)" := 0;
                end;
                if not SalesHeader.Receive then begin
                    TempSalesLine."Return Qty. to Receive" := 0;
                    TempSalesLine."Return Qty. to Receive (Base)" := 0;
                end;
                if (SalesHeader."Document Type" = SalesHeader."Document Type"::Invoice) and (TempSalesLine."Shipment No." <> '') then begin
                    TempSalesLine."Quantity Shipped" := TempSalesLine.Quantity;
                    TempSalesLine."Qty. Shipped (Base)" := TempSalesLine."Quantity (Base)";
                end;
                if (SalesHeader."Document Type" = SalesHeader."Document Type"::"Credit Memo") and (TempSalesLine."Return Receipt No." <> '') then begin
                    TempSalesLine."Return Qty. Received" := TempSalesLine.Quantity;
                    TempSalesLine."Return Qty. Received (Base)" := TempSalesLine."Quantity (Base)";
                end;
                if not SalesHeader.Invoice then begin
                    TempSalesLine."Qty. to Invoice" := 0;
                    TempSalesLine."Qty. to Invoice (Base)" := 0;
                end else
                    if Abs(TempSalesLine."Qty. to Invoice") > Abs(TempSalesLine.MaxQtyToInvoice()) then
                        TempSalesLine.InitQtyToInvoice();
                TempSalesLine.Modify();
            until TempSalesLine.Next() = 0;
        TempSalesLine.Reset();
    end;

    local procedure LimitPurchaseInvoiceQuantities(PurchaseHeader: Record "Purchase Header"; var TempPurchaseLine: Record "Purchase Line" temporary)
    begin
        if TempPurchaseLine.FindSet() then
            repeat
                if not PurchaseHeader.Receive then begin
                    TempPurchaseLine."Qty. to Receive" := 0;
                    TempPurchaseLine."Qty. to Receive (Base)" := 0;
                end;
                if not PurchaseHeader.Ship then begin
                    TempPurchaseLine."Return Qty. to Ship" := 0;
                    TempPurchaseLine."Return Qty. to Ship (Base)" := 0;
                end;
                if (PurchaseHeader."Document Type" = PurchaseHeader."Document Type"::Invoice) and TempPurchaseLine.IsMatchedToReceiptOrOrder() then begin
                    TempPurchaseLine."Quantity Received" := TempPurchaseLine.Quantity;
                    TempPurchaseLine."Qty. Received (Base)" := TempPurchaseLine."Quantity (Base)";
                end;
                if (PurchaseHeader."Document Type" = PurchaseHeader."Document Type"::"Credit Memo") and (TempPurchaseLine."Return Shipment No." <> '') then begin
                    TempPurchaseLine."Return Qty. Shipped" := TempPurchaseLine.Quantity;
                    TempPurchaseLine."Return Qty. Shipped (Base)" := TempPurchaseLine."Quantity (Base)";
                end;
                if not PurchaseHeader.Invoice then begin
                    TempPurchaseLine."Qty. to Invoice" := 0;
                    TempPurchaseLine."Qty. to Invoice (Base)" := 0;
                end else
                    if Abs(TempPurchaseLine."Qty. to Invoice") > Abs(TempPurchaseLine.MaxQtyToInvoice()) then
                        TempPurchaseLine.InitQtyToInvoice();
                TempPurchaseLine.Modify();
            until TempPurchaseLine.Next() = 0;
        TempPurchaseLine.Reset();
    end;

    procedure PreviewSalesQuantityStatistics(
        SalesHeader: Record "Sales Header"; var SalesLine: Record "Sales Line";
        var TempPreviewSalesLine: Record "Sales Line" temporary; var TempSalesTaxAmountLine: Record "Sales Tax Amount Line" temporary;
        var TotalSalesLine: Record "Sales Line"; var TotalSalesLineLCY: Record "Sales Line"; var TotalAdjCostLCY: Decimal;
        QtyType: Option General,Invoicing,Shipping)
    begin
        CalculateSalesQuantity(SalesHeader, SalesLine, QtyType, false, false, TempPreviewSalesLine, TempSalesTaxAmountLine);
        CompleteSalesQuantityStatistics(
            SalesHeader, TempPreviewSalesLine, TempSalesTaxAmountLine, TotalSalesLine, TotalSalesLineLCY, TotalAdjCostLCY, QtyType);
    end;

    procedure CompleteSalesQuantityStatistics(
        SalesHeader: Record "Sales Header"; var TempPreviewSalesLine: Record "Sales Line" temporary;
        var TempSalesTaxAmountLine: Record "Sales Tax Amount Line" temporary;
        var TotalSalesLine: Record "Sales Line"; var TotalSalesLineLCY: Record "Sales Line"; var TotalAdjCostLCY: Decimal;
        QtyType: Option General,Invoicing,Shipping)
    var
        SalesTaxCalculate: Codeunit "Sales Tax Calculate";
        SalesPost: Codeunit "Sales-Post";
    begin
        SalesTaxCalculate.CalculateSalesDocumentTax(SalesHeader, TempPreviewSalesLine, TempSalesTaxAmountLine, true);
        SetStatisticsTaxBaseline(TempSalesTaxAmountLine);
        AddSalesInvoiceRounding(SalesHeader, TempPreviewSalesLine, TempSalesTaxAmountLine);
        SalesPost.SumDocumentTaxLines(SalesHeader, TempPreviewSalesLine, TotalSalesLine, TotalSalesLineLCY, TotalAdjCostLCY, QtyType);
    end;

    procedure PreviewPurchaseQuantityStatistics(
        PurchaseHeader: Record "Purchase Header"; var PurchaseLine: Record "Purchase Line";
        var TempPreviewPurchaseLine: Record "Purchase Line" temporary; var TempSalesTaxAmountLine: Record "Sales Tax Amount Line" temporary;
        var TotalPurchaseLine: Record "Purchase Line"; var TotalPurchaseLineLCY: Record "Purchase Line";
        QtyType: Option General,Invoicing,Shipping)
    begin
        CalculatePurchaseQuantity(PurchaseHeader, PurchaseLine, QtyType, false, TempPreviewPurchaseLine, TempSalesTaxAmountLine);
        CompletePurchaseQuantityStatistics(
            PurchaseHeader, TempPreviewPurchaseLine, TempSalesTaxAmountLine, TotalPurchaseLine, TotalPurchaseLineLCY);
    end;

    procedure CompletePurchaseQuantityStatistics(
        PurchaseHeader: Record "Purchase Header"; var TempPreviewPurchaseLine: Record "Purchase Line" temporary;
        var TempSalesTaxAmountLine: Record "Sales Tax Amount Line" temporary;
        var TotalPurchaseLine: Record "Purchase Line"; var TotalPurchaseLineLCY: Record "Purchase Line")
    var
        SalesTaxCalculate: Codeunit "Sales Tax Calculate";
        PurchPost: Codeunit "Purch.-Post";
    begin
        SalesTaxCalculate.CalculatePurchaseDocumentTax(PurchaseHeader, TempPreviewPurchaseLine, TempSalesTaxAmountLine, true);
        SetStatisticsTaxBaseline(TempSalesTaxAmountLine);
        AddPurchaseInvoiceRounding(PurchaseHeader, TempPreviewPurchaseLine, TempSalesTaxAmountLine);
        PurchPost.SumDocumentTaxLines(PurchaseHeader, TempPreviewPurchaseLine, TotalPurchaseLine, TotalPurchaseLineLCY);
    end;

    procedure PostDocumentTaxes(
        var TempSalesTaxAmountLine: Record "Sales Tax Amount Line" temporary; GenJnlLine: Record "Gen. Journal Line";
        var GenJnlPostLine: Codeunit "Gen. Jnl.-Post Line"; CurrencyCode: Code[10]; CurrencyFactor: Decimal;
        IsCreditDocument: Boolean; var TaxBalanceLCY: Decimal)
    var
        TaxArea: Record "Tax Area";
        TaxJurisdiction: Record "Tax Jurisdiction";
        Currency: Record Currency;
        TaxGenJnlLine: Record "Gen. Journal Line";
        TaxAmountLCY: Decimal;
        TaxAmountFCY: Decimal;
        TaxRemainderLCY: Decimal;
        TaxRemainderFCY: Decimal;
        TaxSign: Integer;
    begin
        Currency.Initialize(CurrencyCode);
        TaxArea.Get(GenJnlLine."Tax Area Code");
        if CurrencyFactor = 0 then
            CurrencyFactor := 1;
        TaxBalanceLCY := 0;
        TempSalesTaxAmountLine.Reset();
        if TempSalesTaxAmountLine.FindSet() then
            repeat
                if (GenJnlLine."Gen. Posting Type" = GenJnlLine."Gen. Posting Type"::Sale) or
                   not TempSalesTaxAmountLine."Expense/Capitalize" or TempSalesTaxAmountLine."Use Tax"
                then begin
                    if TaxJurisdiction.Code <> TempSalesTaxAmountLine."Tax Jurisdiction Code" then begin
                        TaxJurisdiction.Get(TempSalesTaxAmountLine."Tax Jurisdiction Code");
                        if TaxArea.GetDocumentTaxCountry() = "Sales Tax Country"::CA then begin
                            TaxRemainderLCY := 0;
                            TaxRemainderFCY := 0;
                        end;
                    end;
                    TaxGenJnlLine := GenJnlLine;
                    TaxGenJnlLine."Currency Factor" := 0;
                    TaxGenJnlLine."Tax Area Code" := TempSalesTaxAmountLine."Tax Area Code";
                    TaxGenJnlLine."Tax Group Code" := TempSalesTaxAmountLine."Tax Group Code";
                    TaxGenJnlLine."Tax Liable" := TempSalesTaxAmountLine."Tax Liable";
                    TaxGenJnlLine."Use Tax" := TempSalesTaxAmountLine."Use Tax";
                    TaxGenJnlLine."VAT Calculation Type" := TaxGenJnlLine."VAT Calculation Type"::"Sales Tax";
                    TaxGenJnlLine."VAT Posting" := TaxGenJnlLine."VAT Posting"::"Manual VAT Entry";
                    TaxSign := 1;
                    if (GenJnlLine."Gen. Posting Type" = GenJnlLine."Gen. Posting Type"::Sale) or TempSalesTaxAmountLine."Use Tax" then
                        TaxSign := -1;
                    if IsCreditDocument then
                        TaxSign := -TaxSign;
                    if TempSalesTaxAmountLine."Posting Account No." <> '' then
                        TaxGenJnlLine."Account No." := TempSalesTaxAmountLine."Posting Account No."
                    else
                        if GenJnlLine."Gen. Posting Type" = GenJnlLine."Gen. Posting Type"::Sale then
                            TaxGenJnlLine."Account No." := TaxJurisdiction.GetSalesAccount(TaxJurisdiction."Unrealized VAT Type" > 0)
                        else
                            if TempSalesTaxAmountLine."Use Tax" then
                                TaxGenJnlLine."Account No." := TaxJurisdiction.GetRevChargeAccount(TaxJurisdiction."Unrealized VAT Type" > 0)
                            else
                                TaxGenJnlLine."Account No." := TaxJurisdiction.GetPurchAccount(TaxJurisdiction."Unrealized VAT Type" > 0);
                    if TempSalesTaxAmountLine."Tax Amounts Specified" then begin
                        TaxAmountLCY := TempSalesTaxAmountLine."Tax Amount";
                        TaxAmountFCY := TempSalesTaxAmountLine."Tax Amount FCY";
                    end else begin
                        TaxRemainderLCY += TempSalesTaxAmountLine."Tax Amount";
                        TaxAmountLCY := Round(TaxRemainderLCY);
                        TaxRemainderLCY -= TaxAmountLCY;
                        TaxRemainderFCY += TempSalesTaxAmountLine."Tax Amount" * CurrencyFactor;
                        TaxAmountFCY := Round(TaxRemainderFCY, Currency."Amount Rounding Precision");
                        TaxRemainderFCY -= TaxAmountFCY;
                    end;
                    TaxGenJnlLine."VAT Amount (LCY)" := TaxSign * TaxAmountLCY;
                    TaxGenJnlLine."VAT Amount" := TaxGenJnlLine."VAT Amount (LCY)";
                    if TempSalesTaxAmountLine."Tax Amounts Specified" then
                        TaxGenJnlLine."VAT Base Amount (LCY)" := TaxSign * TempSalesTaxAmountLine."Tax Base Amount"
                    else
                        TaxGenJnlLine."VAT Base Amount (LCY)" := TaxSign * Round(TempSalesTaxAmountLine."Tax Base Amount");
                    TaxGenJnlLine."VAT Base Amount" := TaxGenJnlLine."VAT Base Amount (LCY)";
                    TaxGenJnlLine."Source Curr. VAT Amount" := TaxSign * TaxAmountFCY;
                    if TempSalesTaxAmountLine."Tax Amounts Specified" then
                        TaxGenJnlLine."Source Curr. VAT Base Amount" := TaxSign * TempSalesTaxAmountLine."Tax Base Amount FCY"
                    else
                        TaxGenJnlLine."Source Curr. VAT Base Amount" :=
                            TaxSign * Round(TempSalesTaxAmountLine."Tax Base Amount" * CurrencyFactor, Currency."Amount Rounding Precision");
                    TaxGenJnlLine."VAT Difference" := TaxSign * TempSalesTaxAmountLine."Tax Difference";
                    TaxGenJnlLine.Quantity := TaxSign * TempSalesTaxAmountLine.Quantity;
                    TaxBalanceLCY += TaxGenJnlLine."VAT Amount (LCY)";
                    TempSalesTaxAmountLine."Posting Account No." := TaxGenJnlLine."Account No.";
                    TempSalesTaxAmountLine."Tax Amount" := TaxAmountLCY;
                    TempSalesTaxAmountLine."Tax Amount FCY" := TaxAmountFCY;
                    TempSalesTaxAmountLine."Tax Base Amount" := TaxSign * TaxGenJnlLine."VAT Base Amount (LCY)";
                    TempSalesTaxAmountLine."Tax Base Amount FCY" := TaxSign * TaxGenJnlLine."Source Curr. VAT Base Amount";
                    TempSalesTaxAmountLine."Tax Amounts Specified" := true;
                    TempSalesTaxAmountLine.Modify();
                    GenJnlPostLine.PostDocumentSalesTaxLine(TaxGenJnlLine, TempSalesTaxAmountLine);
                end;
            until TempSalesTaxAmountLine.Next() = 0;
    end;

    procedure CalculateSalesRoundingTax(
        SalesHeader: Record "Sales Header"; var SalesLine: Record "Sales Line";
        var TempDocumentTaxLine: Record "Sales Tax Amount Line" temporary)
    var
        VATPostingSetup: Record "VAT Posting Setup";
        TempSalesLine: Record "Sales Line" temporary;
        TempTaxLine: Record "Sales Tax Amount Line" temporary;
        TempTaxDifference: Record "Sales Tax Amount Difference" temporary;
        TaxArea: Record "Tax Area";
        Currency: Record Currency;
        SalesTaxCalculate: Codeunit "Sales Tax Calculate";
        ExchangeFactor: Decimal;
        TaxRounding: Decimal;
    begin
        Currency.Initialize(SalesHeader."Currency Code");
        VATPostingSetup.Get(SalesLine."VAT Bus. Posting Group", SalesLine."VAT Prod. Posting Group");
        TempSalesLine := SalesLine;
        TempSalesLine."Line Amount" := GetRoundingNetAmount(
            SalesLine."Amount Including VAT", VATPostingSetup, SalesLine."Tax Area Code", SalesLine."Tax Group Code",
            SalesLine."Tax Liable", SalesHeader."Posting Date", SalesHeader."Currency Factor",
            Currency."Amount Rounding Precision", SalesLine."Quantity (Base)");
        TempSalesLine.Amount := TempSalesLine."Line Amount";
        TempSalesLine."Line Discount Amount" := 0;
        TempSalesLine."Inv. Discount Amount" := 0;
        TempSalesLine."VAT Difference" := 0;
        TempSalesLine.Insert();
        TaxArea.Get(SalesHeader."Tax Area Code");
        ExchangeFactor := SalesHeader."Currency Factor";
        if ExchangeFactor = 0 then
            ExchangeFactor := 1;
        SalesTaxCalculate.AccumulateSalesDocumentLine(TempTaxLine, TempSalesLine, SalesHeader, TaxArea.GetDocumentTaxCountry(), ExchangeFactor);
        SalesTaxCalculate.CalculateDocumentTax(
            TempTaxLine, TempTaxDifference, SalesHeader."Posting Date", Currency."Amount Rounding Precision", ExchangeFactor);
        SalesTaxCalculate.AllocateSalesDocumentTax(
            TempTaxLine, TempSalesLine, SalesHeader, TaxArea.GetDocumentTaxCountry(),
            TaxArea.GetDocumentTaxCountry() = "Sales Tax Country"::CA, ExchangeFactor, Currency."Amount Rounding Precision", TaxRounding);
        TempSalesLine.FindFirst();
        SalesLine := TempSalesLine;
        MergeRoundingTaxLines(TempTaxLine, TempDocumentTaxLine, ExchangeFactor, Currency."Amount Rounding Precision");
    end;

    procedure CalculatePurchaseRoundingTax(
        PurchaseHeader: Record "Purchase Header"; var PurchaseLine: Record "Purchase Line";
        var TempDocumentTaxLine: Record "Sales Tax Amount Line" temporary)
    var
        VATPostingSetup: Record "VAT Posting Setup";
        TempPurchaseLine: Record "Purchase Line" temporary;
        TempTaxLine: Record "Sales Tax Amount Line" temporary;
        TempTaxDifference: Record "Sales Tax Amount Difference" temporary;
        TaxArea: Record "Tax Area";
        Currency: Record Currency;
        SalesTaxCalculate: Codeunit "Sales Tax Calculate";
        ExchangeFactor: Decimal;
        TaxRounding: Decimal;
    begin
        Currency.Initialize(PurchaseHeader."Currency Code");
        VATPostingSetup.Get(PurchaseLine."VAT Bus. Posting Group", PurchaseLine."VAT Prod. Posting Group");
        TempPurchaseLine := PurchaseLine;
        TempPurchaseLine.SetPurchHeader(PurchaseHeader);
        TempPurchaseLine."Line Amount" := GetRoundingNetAmount(
            PurchaseLine."Amount Including VAT", VATPostingSetup, PurchaseLine."Tax Area Code", PurchaseLine."Tax Group Code",
            PurchaseLine."Tax Liable", PurchaseHeader."Posting Date", PurchaseHeader."Currency Factor",
            Currency."Amount Rounding Precision", PurchaseLine."Quantity (Base)");
        TempPurchaseLine.Amount := TempPurchaseLine."Line Amount";
        TempPurchaseLine."Line Discount Amount" := 0;
        TempPurchaseLine."Inv. Discount Amount" := 0;
        TempPurchaseLine."VAT Difference" := 0;
        TempPurchaseLine.Insert();
        TaxArea.Get(PurchaseHeader."Tax Area Code");
        ExchangeFactor := PurchaseHeader."Currency Factor";
        if ExchangeFactor = 0 then
            ExchangeFactor := 1;
        SalesTaxCalculate.AccumulatePurchaseDocumentLine(TempTaxLine, TempPurchaseLine, PurchaseHeader, TaxArea.GetDocumentTaxCountry(), ExchangeFactor);
        SalesTaxCalculate.CalculateDocumentTax(
            TempTaxLine, TempTaxDifference, PurchaseHeader."Posting Date", Currency."Amount Rounding Precision", ExchangeFactor);
        SalesTaxCalculate.AllocatePurchaseDocumentTax(
            TempTaxLine, TempPurchaseLine, PurchaseHeader, TaxArea.GetDocumentTaxCountry(),
            TaxArea.GetDocumentTaxCountry() = "Sales Tax Country"::CA, ExchangeFactor, Currency."Amount Rounding Precision", TaxRounding);
        TempPurchaseLine.FindFirst();
        PurchaseLine := TempPurchaseLine;
        MergeRoundingTaxLines(TempTaxLine, TempDocumentTaxLine, ExchangeFactor, Currency."Amount Rounding Precision");
    end;

    internal procedure MergeRoundingTaxLines(
        var TempRoundingTaxLine: Record "Sales Tax Amount Line" temporary;
        var TempDocumentTaxLine: Record "Sales Tax Amount Line" temporary; ExchangeFactor: Decimal; AmountRoundingPrecision: Decimal)
    begin
        if ExchangeFactor = 0 then
            ExchangeFactor := 1;
        TempRoundingTaxLine.Reset();
        TempDocumentTaxLine.Reset();
        if TempRoundingTaxLine.FindSet() then
            repeat
                if TempDocumentTaxLine.Get(
                    TempRoundingTaxLine."Tax Area Code for Key", TempRoundingTaxLine."Tax Jurisdiction Code",
                    TempRoundingTaxLine."Tax %", TempRoundingTaxLine."Tax Group Code", TempRoundingTaxLine."Expense/Capitalize",
                    TempRoundingTaxLine."Tax Type", TempRoundingTaxLine."Use Tax", TempRoundingTaxLine.Positive)
                then begin
                    TempDocumentTaxLine."Tax Base Amount" += TempRoundingTaxLine."Tax Base Amount";
                    TempDocumentTaxLine."Tax Base Amount FCY" += TempRoundingTaxLine."Tax Base Amount FCY";
                    if TempDocumentTaxLine."Tax Amounts Specified" then begin
                        TempDocumentTaxLine."Tax Amount" += Round(TempRoundingTaxLine."Tax Amount");
                        TempDocumentTaxLine."Tax Amount FCY" +=
                            Round(TempRoundingTaxLine."Tax Amount" * ExchangeFactor, AmountRoundingPrecision);
                    end else
                        TempDocumentTaxLine."Tax Amount" += TempRoundingTaxLine."Tax Amount";
                    TempDocumentTaxLine."Amount Including Tax" += TempRoundingTaxLine."Amount Including Tax";
                    TempDocumentTaxLine.Quantity += TempRoundingTaxLine.Quantity;
                    TempDocumentTaxLine.Modify();
                end else begin
                    TempDocumentTaxLine := TempRoundingTaxLine;
                    TempDocumentTaxLine.Insert();
                end;
            until TempRoundingTaxLine.Next() = 0;
    end;

    procedure ConsumeDocumentTaxDifferences(
        DocumentArea: Enum "Sales Tax Document Area"; DocumentType: Integer; DocumentNo: Code[20];
        PostedDocumentType: Integer; PostedDocumentNo: Code[20])
    var
        TaxDifference: Record "Sales Tax Amount Difference";
        PostedArea: Enum "Sales Tax Document Area";
    begin
        case DocumentArea of
            DocumentArea::Sales:
                PostedArea := PostedArea::"Posted Sale";
            DocumentArea::Service:
                PostedArea := PostedArea::"Posted Service";
            else
                PostedArea := PostedArea::"Posted Purchase";
        end;
        TaxDifference.CopyTaxDifferenceRecords(
            DocumentArea, DocumentType, DocumentNo, PostedArea, PostedDocumentType, PostedDocumentNo);
        TaxDifference.ClearDocDifference(DocumentArea.AsInteger(), DocumentType, DocumentNo);
    end;

    internal procedure SetStatisticsTaxBaseline(var TempSalesTaxAmountLine: Record "Sales Tax Amount Line" temporary)
    begin
        TempSalesTaxAmountLine.Reset();
        if TempSalesTaxAmountLine.FindSet() then
            repeat
                TempSalesTaxAmountLine."Calculated Tax Amount" := TempSalesTaxAmountLine."Tax Amount";
                TempSalesTaxAmountLine.Modify();
            until TempSalesTaxAmountLine.Next() = 0;
    end;

    local procedure CopySalesStatisticsLine(SalesHeader: Record "Sales Header"; SalesLine: Record "Sales Line"; var TempSalesLine: Record "Sales Line" temporary)
    var
        CustomerPostingGroup: Record "Customer Posting Group";
    begin
        if SalesLine."System-Created Entry" and (SalesLine.Type = SalesLine.Type::"G/L Account") then
            if CustomerPostingGroup.Get(SalesHeader."Customer Posting Group") then
                if SalesLine."No." = CustomerPostingGroup."Invoice Rounding Account" then
                    exit;
        TempSalesLine := SalesLine;
        TempSalesLine.Insert();
    end;

    local procedure CopyPurchaseStatisticsLine(PurchaseHeader: Record "Purchase Header"; PurchaseLine: Record "Purchase Line"; var TempPurchaseLine: Record "Purchase Line" temporary)
    var
        VendorPostingGroup: Record "Vendor Posting Group";
    begin
        if PurchaseLine."System-Created Entry" and (PurchaseLine.Type = PurchaseLine.Type::"G/L Account") then
            if VendorPostingGroup.Get(PurchaseHeader."Vendor Posting Group") then
                if PurchaseLine."No." = VendorPostingGroup."Invoice Rounding Account" then
                    exit;
        TempPurchaseLine := PurchaseLine;
        TempPurchaseLine.Insert();
    end;

    local procedure AddSalesInvoiceRounding(
        SalesHeader: Record "Sales Header"; var TempSalesLine: Record "Sales Line" temporary;
        var TempSalesTaxAmountLine: Record "Sales Tax Amount Line" temporary)
    var
        Currency: Record Currency;
        GLAccount: Record "G/L Account";
        VATPostingSetup: Record "VAT Posting Setup";
        CustomerPostingGroup: Record "Customer Posting Group";
        SalesSetup: Record "Sales & Receivables Setup";
        InvoiceRoundingAmount: Decimal;
        NetAmount: Decimal;
        LineNo: Integer;
    begin
        SalesSetup.Get();
        if not SalesSetup."Invoice Rounding" or TempSalesLine.IsEmpty() then
            exit;
        Currency.Initialize(SalesHeader."Currency Code");
        TempSalesLine.CalcSums("Amount Including VAT");
        InvoiceRoundingAmount := GetInvoiceRoundingAmount(TempSalesLine."Amount Including VAT", Currency);
        if InvoiceRoundingAmount = 0 then
            exit;
        CustomerPostingGroup.Get(SalesHeader."Customer Posting Group");
        GLAccount.Get(CustomerPostingGroup.GetInvRoundingAccount());
        GLAccount.CheckGLAcc();
        VATPostingSetup.Get(SalesHeader."VAT Bus. Posting Group", GLAccount."VAT Prod. Posting Group");
        NetAmount := GetRoundingNetAmount(
            InvoiceRoundingAmount, VATPostingSetup, SalesHeader."Tax Area Code", GLAccount."Tax Group Code",
            SalesHeader."Tax Liable", SalesHeader."Posting Date", SalesHeader."Currency Factor", Currency."Amount Rounding Precision", 1);
        TempSalesLine.FindLast();
        LineNo := TempSalesLine."Line No." + 10000;
        TempSalesLine.Init();
        TempSalesLine."Document Type" := SalesHeader."Document Type";
        TempSalesLine."Document No." := SalesHeader."No.";
        TempSalesLine."Line No." := LineNo;
        TempSalesLine.Type := TempSalesLine.Type::"G/L Account";
        TempSalesLine."No." := GLAccount."No.";
        TempSalesLine.Description := GLAccount.Name;
        TempSalesLine."Currency Code" := SalesHeader."Currency Code";
        TempSalesLine."VAT Bus. Posting Group" := SalesHeader."VAT Bus. Posting Group";
        TempSalesLine."VAT Prod. Posting Group" := GLAccount."VAT Prod. Posting Group";
        TempSalesLine."VAT Identifier" := VATPostingSetup."VAT Identifier";
        TempSalesLine."Tax Area Code" := SalesHeader."Tax Area Code";
        TempSalesLine."Tax Group Code" := GLAccount."Tax Group Code";
        TempSalesLine."Tax Liable" := SalesHeader."Tax Liable";
        TempSalesLine."System-Created Entry" := true;
        TempSalesLine.Quantity := 1;
        TempSalesLine."Quantity (Base)" := 1;
        TempSalesLine."Unit Price" := NetAmount;
        TempSalesLine."VAT Calculation Type" := VATPostingSetup."VAT Calculation Type";
        TempSalesLine."Line Amount" := NetAmount;
        TempSalesLine.Amount := NetAmount;
        TempSalesLine."VAT Base Amount" := NetAmount;
        TempSalesLine."Amount Including VAT" := InvoiceRoundingAmount;
        TempSalesLine.Insert();
        AddRoundingTaxLine(TempSalesTaxAmountLine, NetAmount, InvoiceRoundingAmount, SalesHeader."Currency Factor");
    end;

    local procedure AddPurchaseInvoiceRounding(
        PurchaseHeader: Record "Purchase Header"; var TempPurchaseLine: Record "Purchase Line" temporary;
        var TempSalesTaxAmountLine: Record "Sales Tax Amount Line" temporary)
    var
        Currency: Record Currency;
        GLAccount: Record "G/L Account";
        VATPostingSetup: Record "VAT Posting Setup";
        VendorPostingGroup: Record "Vendor Posting Group";
        PurchaseSetup: Record "Purchases & Payables Setup";
        InvoiceRoundingAmount: Decimal;
        NetAmount: Decimal;
        LineNo: Integer;
    begin
        PurchaseSetup.Get();
        if not PurchaseSetup."Invoice Rounding" or TempPurchaseLine.IsEmpty() then
            exit;
        Currency.Initialize(PurchaseHeader."Currency Code");
        TempPurchaseLine.CalcSums("Amount Including VAT");
        InvoiceRoundingAmount := GetInvoiceRoundingAmount(TempPurchaseLine."Amount Including VAT", Currency);
        if InvoiceRoundingAmount = 0 then
            exit;
        VendorPostingGroup.Get(PurchaseHeader."Vendor Posting Group");
        GLAccount.Get(VendorPostingGroup.GetInvRoundingAccount());
        GLAccount.CheckGLAcc();
        VATPostingSetup.Get(PurchaseHeader."VAT Bus. Posting Group", GLAccount."VAT Prod. Posting Group");
        NetAmount := GetRoundingNetAmount(
            InvoiceRoundingAmount, VATPostingSetup, PurchaseHeader."Tax Area Code", GLAccount."Tax Group Code",
            PurchaseHeader."Tax Liable", PurchaseHeader."Posting Date", PurchaseHeader."Currency Factor", Currency."Amount Rounding Precision", 1);
        TempPurchaseLine.FindLast();
        LineNo := TempPurchaseLine."Line No." + 10000;
        TempPurchaseLine.Init();
        TempPurchaseLine."Document Type" := PurchaseHeader."Document Type";
        TempPurchaseLine."Document No." := PurchaseHeader."No.";
        TempPurchaseLine.SetPurchHeader(PurchaseHeader);
        TempPurchaseLine."Currency Code" := PurchaseHeader."Currency Code";
        TempPurchaseLine."Line No." := LineNo;
        TempPurchaseLine.Type := TempPurchaseLine.Type::"G/L Account";
        TempPurchaseLine."No." := GLAccount."No.";
        TempPurchaseLine.Description := GLAccount.Name;
        TempPurchaseLine."VAT Bus. Posting Group" := PurchaseHeader."VAT Bus. Posting Group";
        TempPurchaseLine."VAT Prod. Posting Group" := GLAccount."VAT Prod. Posting Group";
        TempPurchaseLine."VAT Identifier" := VATPostingSetup."VAT Identifier";
        TempPurchaseLine."Tax Area Code" := PurchaseHeader."Tax Area Code";
        TempPurchaseLine."Tax Group Code" := GLAccount."Tax Group Code";
        TempPurchaseLine."Tax Liable" := PurchaseHeader."Tax Liable";
        TempPurchaseLine."System-Created Entry" := true;
        TempPurchaseLine.Quantity := 1;
        TempPurchaseLine."Quantity (Base)" := 1;
        TempPurchaseLine."Direct Unit Cost" := NetAmount;
        TempPurchaseLine."VAT Calculation Type" := VATPostingSetup."VAT Calculation Type";
        TempPurchaseLine."Line Amount" := NetAmount;
        TempPurchaseLine.Amount := NetAmount;
        TempPurchaseLine."VAT Base Amount" := NetAmount;
        TempPurchaseLine."Amount Including VAT" := InvoiceRoundingAmount;
        if VATPostingSetup."VAT Calculation Type" = VATPostingSetup."VAT Calculation Type"::"Sales Tax" then
            TempPurchaseLine."Tax To Be Expensed" := GetPurchaseRoundingExpense(
                PurchaseHeader, GLAccount."Tax Group Code", NetAmount, Currency."Amount Rounding Precision");
        TempPurchaseLine.Insert();
        AddRoundingTaxLine(TempSalesTaxAmountLine, NetAmount, InvoiceRoundingAmount, PurchaseHeader."Currency Factor");
    end;

    local procedure GetInvoiceRoundingAmount(AmountIncludingTax: Decimal; Currency: Record Currency): Decimal
    begin
        Currency.TestField("Invoice Rounding Precision");
        exit(Round(
            Round(AmountIncludingTax, Currency."Invoice Rounding Precision", Currency.InvoiceRoundingDirection()) - AmountIncludingTax,
            Currency."Amount Rounding Precision"));
    end;

    local procedure GetRoundingNetAmount(
        AmountIncludingTax: Decimal; VATPostingSetup: Record "VAT Posting Setup"; TaxAreaCode: Code[20]; TaxGroupCode: Code[20];
        TaxLiable: Boolean; PostingDate: Date; CurrencyFactor: Decimal; AmountRoundingPrecision: Decimal; TaxQuantity: Decimal): Decimal
    var
        SalesTaxCalculate: Codeunit "Sales Tax Calculate";
    begin
        case VATPostingSetup."VAT Calculation Type" of
            VATPostingSetup."VAT Calculation Type"::"Normal VAT":
                exit(Round(AmountIncludingTax / (1 + VATPostingSetup."VAT %" / 100), AmountRoundingPrecision));
            VATPostingSetup."VAT Calculation Type"::"Full VAT":
                exit(0);
            VATPostingSetup."VAT Calculation Type"::"Sales Tax":
                exit(Round(
                    SalesTaxCalculate.ReverseCalculateTax(
                        TaxAreaCode, TaxGroupCode, TaxLiable, PostingDate, AmountIncludingTax, TaxQuantity, CurrencyFactor),
                    AmountRoundingPrecision));
            VATPostingSetup."VAT Calculation Type"::"Reverse Charge VAT",
            VATPostingSetup."VAT Calculation Type"::"No Taxable VAT":
                exit(AmountIncludingTax);
            else
                Error(UnsupportedRoundingTaxErr, VATPostingSetup."VAT Calculation Type");
        end;
    end;

    local procedure GetPurchaseRoundingExpense(PurchaseHeader: Record "Purchase Header"; TaxGroupCode: Code[20]; NetAmount: Decimal; AmountRoundingPrecision: Decimal): Decimal
    var
        TaxArea: Record "Tax Area";
        TempPurchaseLine: Record "Purchase Line" temporary;
        TempTaxLine: Record "Sales Tax Amount Line" temporary;
        TempTaxDifference: Record "Sales Tax Amount Difference" temporary;
        SalesTaxCalculate: Codeunit "Sales Tax Calculate";
        ExchangeFactor: Decimal;
        TaxRounding: Decimal;
    begin
        if not PurchaseHeader."Tax Liable" or (TaxGroupCode = '') then
            exit(0);
        TaxArea.Get(PurchaseHeader."Tax Area Code");
        ExchangeFactor := PurchaseHeader."Currency Factor";
        if ExchangeFactor = 0 then
            ExchangeFactor := 1;
        TempPurchaseLine.SetPurchHeader(PurchaseHeader);
        TempPurchaseLine."Currency Code" := PurchaseHeader."Currency Code";
        TempPurchaseLine."Document Type" := PurchaseHeader."Document Type";
        TempPurchaseLine."Document No." := PurchaseHeader."No.";
        TempPurchaseLine.Type := TempPurchaseLine.Type::"G/L Account";
        TempPurchaseLine."Tax Area Code" := PurchaseHeader."Tax Area Code";
        TempPurchaseLine."Tax Group Code" := TaxGroupCode;
        TempPurchaseLine."Tax Liable" := true;
        TempPurchaseLine."VAT Calculation Type" := TempPurchaseLine."VAT Calculation Type"::"Sales Tax";
        TempPurchaseLine.Quantity := 1;
        TempPurchaseLine."Quantity (Base)" := 1;
        TempPurchaseLine."Line Amount" := NetAmount;
        TempPurchaseLine.Amount := NetAmount;
        TempPurchaseLine.Insert();
        SalesTaxCalculate.AccumulatePurchaseDocumentLine(TempTaxLine, TempPurchaseLine, PurchaseHeader, TaxArea.GetDocumentTaxCountry(), ExchangeFactor);
        SalesTaxCalculate.CalculateDocumentTax(TempTaxLine, TempTaxDifference, PurchaseHeader."Posting Date", AmountRoundingPrecision, ExchangeFactor);
        SalesTaxCalculate.AllocatePurchaseDocumentTax(
            TempTaxLine, TempPurchaseLine, PurchaseHeader, TaxArea.GetDocumentTaxCountry(),
            TaxArea.GetDocumentTaxCountry() = "Sales Tax Country"::CA, ExchangeFactor, AmountRoundingPrecision, TaxRounding);
        TempPurchaseLine.FindFirst();
        exit(TempPurchaseLine."Tax To Be Expensed");
    end;

    local procedure AddRoundingTaxLine(var TempSalesTaxAmountLine: Record "Sales Tax Amount Line" temporary; NetAmount: Decimal; AmountIncludingTax: Decimal; CurrencyFactor: Decimal)
    begin
        if CurrencyFactor = 0 then
            CurrencyFactor := 1;
        TempSalesTaxAmountLine.Reset();
        TempSalesTaxAmountLine.Init();
        TempSalesTaxAmountLine."Tax Area Code for Key" := '';
        TempSalesTaxAmountLine."Tax Jurisdiction Code" := '';
        TempSalesTaxAmountLine."Tax %" := 0;
        TempSalesTaxAmountLine."Tax Group Code" := '';
        TempSalesTaxAmountLine."Expense/Capitalize" := false;
        TempSalesTaxAmountLine."Tax Type" := TempSalesTaxAmountLine."Tax Type"::"Sales and Use Tax";
        TempSalesTaxAmountLine."Use Tax" := false;
        TempSalesTaxAmountLine.Positive := NetAmount > 0;
        TempSalesTaxAmountLine."Tax Base Amount" := NetAmount / CurrencyFactor;
        TempSalesTaxAmountLine."Tax Amount" := (AmountIncludingTax - NetAmount) / CurrencyFactor;
        TempSalesTaxAmountLine."Amount Including Tax" := AmountIncludingTax / CurrencyFactor;
        TempSalesTaxAmountLine.Insert();
    end;

    procedure UpdateSalesInvoicingStatistics(
        var SalesHeader: Record "Sales Header"; var TempEditedTaxLine: Record "Sales Tax Amount Line" temporary;
        UpdateInvoiceDiscount: Boolean; InvoiceDiscountAmount: Decimal)
    var
        SalesLine: Record "Sales Line";
        TempSalesLine: Record "Sales Line" temporary;
        TempCurrentTaxLine: Record "Sales Tax Amount Line" temporary;
        TempUneditedTaxLine: Record "Sales Tax Amount Line" temporary;
        TempScopedTaxDifference: Record "Sales Tax Amount Difference" temporary;
        Currency: Record Currency;
        SalesSetup: Record "Sales & Receivables Setup";
        SalesTaxCalculate: Codeunit "Sales Tax Calculate";
        InvoiceDiscountBase: Decimal;
        RemainingDiscount: Decimal;
    begin
        SalesHeader.LockTable();
        SalesHeader.Get(SalesHeader."Document Type", SalesHeader."No.");
        if not SalesTaxCalculate.IsDocumentTaxCalculationEnabled(SalesHeader."Tax Area Code") then
            Error(TaxSpecificationChangedErr);
        SalesHeader.TestStatusOpen();
        SalesLine.LockTable();
        CalculateSalesQuantity(SalesHeader, SalesLine, 1, false, false, TempSalesLine, TempCurrentTaxLine);
        SalesSetup.Get();
        SaveStatisticsDifferences(
            TempEditedTaxLine, TempCurrentTaxLine, "Sales Tax Document Area"::Sales, SalesHeader."Document Type".AsInteger(), SalesHeader."No.",
            SalesHeader."Currency Code", SalesHeader."Currency Factor", SalesSetup."Allow VAT Difference");
        if UpdateInvoiceDiscount then begin
            SalesTaxCalculate.LoadDocumentTaxDifferences(
                TempScopedTaxDifference, "Sales Tax Document Area"::Sales, SalesHeader."Document Type".AsInteger(), SalesHeader."No.");
            SalesTaxCalculate.RemoveUnappliedDocumentTaxDifferences(TempScopedTaxDifference, TempCurrentTaxLine);
            Currency.Initialize(SalesHeader."Currency Code");
            TempSalesLine.SetRange("Allow Invoice Disc.", true);
            TempSalesLine.SetFilter(Type, '<>%1', TempSalesLine.Type::" ");
            TempSalesLine.CalcSums("Line Amount");
            InvoiceDiscountBase := TempSalesLine."Line Amount";
            CheckInvoiceDiscount(InvoiceDiscountAmount, InvoiceDiscountBase);
            if TempSalesLine.FindSet() then
                repeat
                    RemainingDiscount += InvoiceDiscountAmount * TempSalesLine."Line Amount" / InvoiceDiscountBase;
                    SalesLine.Get(TempSalesLine."Document Type", TempSalesLine."Document No.", TempSalesLine."Line No.");
                    SalesLine."Inv. Disc. Amount to Invoice" := Round(RemainingDiscount, Currency."Amount Rounding Precision");
                    RemainingDiscount -= SalesLine."Inv. Disc. Amount to Invoice";
                    SalesLine."Recalculate Invoice Disc." := false;
                    SalesLine.Modify();
                until TempSalesLine.Next() = 0;
            SalesLine.Reset();
            SalesLine.SetRange("Document Type", SalesHeader."Document Type");
            SalesLine.SetRange("Document No.", SalesHeader."No.");
            SalesLine.CalcSums("Inv. Discount Amount");
            SalesHeader."Invoice Discount Calculation" := SalesHeader."Invoice Discount Calculation"::Amount;
            SalesHeader."Invoice Discount Value" := SalesLine."Inv. Discount Amount";
            SalesHeader.Modify();
        end;
        CalculateSalesQuantity(SalesHeader, SalesLine, 1, false, false, TempSalesLine, TempCurrentTaxLine);
        if UpdateInvoiceDiscount then
            SalesTaxCalculate.CheckDocumentTaxDifferenceBases(TempCurrentTaxLine, TempScopedTaxDifference);
        UpdateSalesStatistics(SalesHeader, TempUneditedTaxLine, false, 0);
    end;

    procedure UpdatePurchaseInvoicingStatistics(
        var PurchaseHeader: Record "Purchase Header"; var TempEditedTaxLine: Record "Sales Tax Amount Line" temporary;
        UpdateInvoiceDiscount: Boolean; InvoiceDiscountAmount: Decimal)
    var
        PurchaseLine: Record "Purchase Line";
        TempPurchaseLine: Record "Purchase Line" temporary;
        TempCurrentTaxLine: Record "Sales Tax Amount Line" temporary;
        TempUneditedTaxLine: Record "Sales Tax Amount Line" temporary;
        TempScopedTaxDifference: Record "Sales Tax Amount Difference" temporary;
        Currency: Record Currency;
        PurchaseSetup: Record "Purchases & Payables Setup";
        SalesTaxCalculate: Codeunit "Sales Tax Calculate";
        InvoiceDiscountBase: Decimal;
        RemainingDiscount: Decimal;
    begin
        PurchaseHeader.LockTable();
        PurchaseHeader.Get(PurchaseHeader."Document Type", PurchaseHeader."No.");
        if not SalesTaxCalculate.IsDocumentTaxCalculationEnabled(PurchaseHeader."Tax Area Code") then
            Error(TaxSpecificationChangedErr);
        PurchaseHeader.TestStatusOpen();
        PurchaseLine.LockTable();
        CalculatePurchaseQuantity(PurchaseHeader, PurchaseLine, 1, false, TempPurchaseLine, TempCurrentTaxLine);
        PurchaseSetup.Get();
        SaveStatisticsDifferences(
            TempEditedTaxLine, TempCurrentTaxLine, "Sales Tax Document Area"::Purchase, PurchaseHeader."Document Type".AsInteger(), PurchaseHeader."No.",
            PurchaseHeader."Currency Code", PurchaseHeader."Currency Factor", PurchaseSetup."Allow VAT Difference");
        if UpdateInvoiceDiscount then begin
            SalesTaxCalculate.LoadDocumentTaxDifferences(
                TempScopedTaxDifference, "Sales Tax Document Area"::Purchase, PurchaseHeader."Document Type".AsInteger(), PurchaseHeader."No.");
            SalesTaxCalculate.RemoveUnappliedDocumentTaxDifferences(TempScopedTaxDifference, TempCurrentTaxLine);
            Currency.Initialize(PurchaseHeader."Currency Code");
            TempPurchaseLine.SetRange("Allow Invoice Disc.", true);
            TempPurchaseLine.SetFilter(Type, '<>%1', TempPurchaseLine.Type::" ");
            TempPurchaseLine.CalcSums("Line Amount");
            InvoiceDiscountBase := TempPurchaseLine."Line Amount";
            CheckInvoiceDiscount(InvoiceDiscountAmount, InvoiceDiscountBase);
            if TempPurchaseLine.FindSet() then
                repeat
                    RemainingDiscount += InvoiceDiscountAmount * TempPurchaseLine."Line Amount" / InvoiceDiscountBase;
                    PurchaseLine.Get(TempPurchaseLine."Document Type", TempPurchaseLine."Document No.", TempPurchaseLine."Line No.");
                    PurchaseLine."Inv. Disc. Amount to Invoice" := Round(RemainingDiscount, Currency."Amount Rounding Precision");
                    RemainingDiscount -= PurchaseLine."Inv. Disc. Amount to Invoice";
                    PurchaseLine."Recalculate Invoice Disc." := false;
                    PurchaseLine.Modify();
                until TempPurchaseLine.Next() = 0;
            PurchaseLine.Reset();
            PurchaseLine.SetRange("Document Type", PurchaseHeader."Document Type");
            PurchaseLine.SetRange("Document No.", PurchaseHeader."No.");
            PurchaseLine.CalcSums("Inv. Discount Amount");
            PurchaseHeader."Invoice Discount Calculation" := PurchaseHeader."Invoice Discount Calculation"::Amount;
            PurchaseHeader."Invoice Discount Value" := PurchaseLine."Inv. Discount Amount";
            PurchaseHeader.Modify();
        end;
        CalculatePurchaseQuantity(PurchaseHeader, PurchaseLine, 1, false, TempPurchaseLine, TempCurrentTaxLine);
        if UpdateInvoiceDiscount then
            SalesTaxCalculate.CheckDocumentTaxDifferenceBases(TempCurrentTaxLine, TempScopedTaxDifference);
        UpdatePurchaseStatistics(PurchaseHeader, TempUneditedTaxLine, false, 0);
    end;

    procedure UpdateSalesStatistics(
        var SalesHeader: Record "Sales Header"; var TempEditedTaxLine: Record "Sales Tax Amount Line" temporary;
        UpdateInvoiceDiscount: Boolean; InvoiceDiscountAmount: Decimal)
    var
        SalesLine: Record "Sales Line";
        TempSalesLine: Record "Sales Line" temporary;
        TempCalculatedSalesLine: Record "Sales Line" temporary;
        TempCurrentTaxLine: Record "Sales Tax Amount Line" temporary;
        SalesSetup: Record "Sales & Receivables Setup";
        Currency: Record Currency;
        SalesTaxCalculate: Codeunit "Sales Tax Calculate";
        InvoiceDiscountBase: Decimal;
        RemainingDiscount: Decimal;
        UpdateDeferralSchedule: Boolean;
    begin
        SalesHeader.LockTable();
        SalesHeader.Get(SalesHeader."Document Type", SalesHeader."No.");
        if not SalesTaxCalculate.IsDocumentTaxCalculationEnabled(SalesHeader."Tax Area Code") then
            Error(TaxSpecificationChangedErr);
        SalesHeader.TestStatusOpen();
        SalesLine.LockTable();
        SalesLine.SetRange("Document Type", SalesHeader."Document Type");
        SalesLine.SetRange("Document No.", SalesHeader."No.");
        if SalesLine.FindSet() then
            repeat
                CopySalesStatisticsLine(SalesHeader, SalesLine, TempSalesLine);
            until SalesLine.Next() = 0;
        SalesTaxCalculate.PreviewSalesDocumentTax(
            SalesHeader, TempSalesLine, false, TempCalculatedSalesLine, TempCurrentTaxLine);
        SalesSetup.Get();
        if UpdateInvoiceDiscount then begin
            Currency.Initialize(SalesHeader."Currency Code");
            TempSalesLine.SetRange("Allow Invoice Disc.", true);
            TempSalesLine.SetFilter(Type, '<>%1', TempSalesLine.Type::" ");
            TempSalesLine.CalcSums("Line Amount");
            InvoiceDiscountBase := TempSalesLine."Line Amount";
            CheckInvoiceDiscount(InvoiceDiscountAmount, InvoiceDiscountBase);
            if TempSalesLine.FindSet() then
                repeat
                    RemainingDiscount += InvoiceDiscountAmount * TempSalesLine."Line Amount" / InvoiceDiscountBase;
                    TempSalesLine."Inv. Discount Amount" := Round(RemainingDiscount, Currency."Amount Rounding Precision");
                    RemainingDiscount -= TempSalesLine."Inv. Discount Amount";
                    TempSalesLine.Modify();
                until TempSalesLine.Next() = 0;
            TempSalesLine.Reset();
        end;
        SaveStatisticsDifferences(
            TempEditedTaxLine, TempCurrentTaxLine, "Sales Tax Document Area"::Sales, SalesHeader."Document Type".AsInteger(), SalesHeader."No.",
            SalesHeader."Currency Code", SalesHeader."Currency Factor",
            SalesSetup."Allow VAT Difference" and
            not (SalesHeader."Document Type" in [SalesHeader."Document Type"::Quote, SalesHeader."Document Type"::"Blanket Order"]));
        SalesTaxCalculate.CalculateSalesDocumentTax(SalesHeader, TempSalesLine, TempCurrentTaxLine);
        if TempSalesLine.FindSet() then
            repeat
                if TempSalesLine.Type <> TempSalesLine.Type::" " then begin
                    if UpdateInvoiceDiscount then begin
                        TempSalesLine."Inv. Disc. Amount to Invoice" := 0;
                        if TempSalesLine.Quantity <> 0 then
                            TempSalesLine."Inv. Disc. Amount to Invoice" := Round(
                                TempSalesLine."Inv. Discount Amount" * TempSalesLine."Qty. to Invoice" / TempSalesLine.Quantity,
                                Currency."Amount Rounding Precision");
                        TempSalesLine."Recalculate Invoice Disc." := false;
                    end;
                    SalesLine.Get(TempSalesLine."Document Type", TempSalesLine."Document No.", TempSalesLine."Line No.");
                    UpdateDeferralSchedule := false;
                    if SalesLine."Deferral Code" <> '' then
                        UpdateDeferralSchedule := SalesLine.GetDeferralAmount() <> TempSalesLine.GetDeferralAmount();
                    SalesLine.TransferFields(TempSalesLine, false);
                    if UpdateDeferralSchedule then
                        SalesLine.UpdateDeferralAmounts();
                    SalesLine.Modify();
                end;
            until TempSalesLine.Next() = 0;
        if UpdateInvoiceDiscount then begin
            SalesHeader."Invoice Discount Calculation" := SalesHeader."Invoice Discount Calculation"::Amount;
            SalesHeader."Invoice Discount Value" := InvoiceDiscountAmount;
            SalesHeader.Modify();
        end;
    end;

    procedure UpdatePurchaseStatistics(
        var PurchaseHeader: Record "Purchase Header"; var TempEditedTaxLine: Record "Sales Tax Amount Line" temporary;
        UpdateInvoiceDiscount: Boolean; InvoiceDiscountAmount: Decimal)
    var
        PurchaseLine: Record "Purchase Line";
        TempPurchaseLine: Record "Purchase Line" temporary;
        TempCalculatedPurchaseLine: Record "Purchase Line" temporary;
        TempCurrentTaxLine: Record "Sales Tax Amount Line" temporary;
        PurchaseSetup: Record "Purchases & Payables Setup";
        Currency: Record Currency;
        SalesTaxCalculate: Codeunit "Sales Tax Calculate";
        InvoiceDiscountBase: Decimal;
        RemainingDiscount: Decimal;
        UpdateDeferralSchedule: Boolean;
    begin
        PurchaseHeader.LockTable();
        PurchaseHeader.Get(PurchaseHeader."Document Type", PurchaseHeader."No.");
        if not SalesTaxCalculate.IsDocumentTaxCalculationEnabled(PurchaseHeader."Tax Area Code") then
            Error(TaxSpecificationChangedErr);
        PurchaseHeader.TestStatusOpen();
        PurchaseLine.LockTable();
        PurchaseLine.SetRange("Document Type", PurchaseHeader."Document Type");
        PurchaseLine.SetRange("Document No.", PurchaseHeader."No.");
        if PurchaseLine.FindSet() then
            repeat
                CopyPurchaseStatisticsLine(PurchaseHeader, PurchaseLine, TempPurchaseLine);
            until PurchaseLine.Next() = 0;
        SalesTaxCalculate.PreviewPurchaseDocumentTax(
            PurchaseHeader, TempPurchaseLine, false, TempCalculatedPurchaseLine, TempCurrentTaxLine);
        PurchaseSetup.Get();
        if UpdateInvoiceDiscount then begin
            Currency.Initialize(PurchaseHeader."Currency Code");
            TempPurchaseLine.SetRange("Allow Invoice Disc.", true);
            TempPurchaseLine.SetFilter(Type, '<>%1', TempPurchaseLine.Type::" ");
            TempPurchaseLine.CalcSums("Line Amount");
            InvoiceDiscountBase := TempPurchaseLine."Line Amount";
            CheckInvoiceDiscount(InvoiceDiscountAmount, InvoiceDiscountBase);
            if TempPurchaseLine.FindSet() then
                repeat
                    RemainingDiscount += InvoiceDiscountAmount * TempPurchaseLine."Line Amount" / InvoiceDiscountBase;
                    TempPurchaseLine."Inv. Discount Amount" := Round(RemainingDiscount, Currency."Amount Rounding Precision");
                    RemainingDiscount -= TempPurchaseLine."Inv. Discount Amount";
                    TempPurchaseLine.Modify();
                until TempPurchaseLine.Next() = 0;
            TempPurchaseLine.Reset();
        end;
        SaveStatisticsDifferences(
            TempEditedTaxLine, TempCurrentTaxLine, "Sales Tax Document Area"::Purchase, PurchaseHeader."Document Type".AsInteger(), PurchaseHeader."No.",
            PurchaseHeader."Currency Code", PurchaseHeader."Currency Factor",
            PurchaseSetup."Allow VAT Difference" and
            not (PurchaseHeader."Document Type" in [PurchaseHeader."Document Type"::Quote, PurchaseHeader."Document Type"::"Blanket Order"]));
        SalesTaxCalculate.CalculatePurchaseDocumentTax(PurchaseHeader, TempPurchaseLine, TempCurrentTaxLine);
        if TempPurchaseLine.FindSet() then
            repeat
                if TempPurchaseLine.Type <> TempPurchaseLine.Type::" " then begin
                    if UpdateInvoiceDiscount then begin
                        TempPurchaseLine."Inv. Disc. Amount to Invoice" := 0;
                        if TempPurchaseLine.Quantity <> 0 then
                            TempPurchaseLine."Inv. Disc. Amount to Invoice" := Round(
                                TempPurchaseLine."Inv. Discount Amount" * TempPurchaseLine."Qty. to Invoice" / TempPurchaseLine.Quantity,
                                Currency."Amount Rounding Precision");
                        TempPurchaseLine."Recalculate Invoice Disc." := false;
                    end;
                    PurchaseLine.Get(TempPurchaseLine."Document Type", TempPurchaseLine."Document No.", TempPurchaseLine."Line No.");
                    UpdateDeferralSchedule := false;
                    if PurchaseLine."Deferral Code" <> '' then
                        UpdateDeferralSchedule := PurchaseLine.GetDeferralAmount() <> TempPurchaseLine.GetDeferralAmount();
                    PurchaseLine.TransferFields(TempPurchaseLine, false);
                    if UpdateDeferralSchedule then
                        PurchaseLine.UpdateDeferralAmounts();
                    PurchaseLine.Modify();
                end;
            until TempPurchaseLine.Next() = 0;
        if UpdateInvoiceDiscount then begin
            PurchaseHeader."Invoice Discount Calculation" := PurchaseHeader."Invoice Discount Calculation"::Amount;
            PurchaseHeader."Invoice Discount Value" := InvoiceDiscountAmount;
            PurchaseHeader.Modify();
        end;
    end;

    local procedure CheckInvoiceDiscount(InvoiceDiscountAmount: Decimal; InvoiceDiscountBase: Decimal)
    begin
        if InvoiceDiscountBase = 0 then
            Error(InvoiceDiscountBaseErr);
        if InvoiceDiscountAmount / InvoiceDiscountBase > 1 then
            Error(InvoiceDiscountBaseErr);
    end;

    internal procedure SaveStatisticsDifferences(
        var EditedTaxLine: Record "Sales Tax Amount Line" temporary; var TempCurrentTaxLine: Record "Sales Tax Amount Line" temporary;
        DocumentArea: Enum "Sales Tax Document Area"; DocumentType: Integer; DocumentNo: Code[20];
        CurrencyCode: Code[10]; CurrencyFactor: Decimal; AllowTaxDifference: Boolean)
    var
        TaxDifference: Record "Sales Tax Amount Difference";
        Currency: Record Currency;
        TempOtherEditedTaxLine: Record "Sales Tax Amount Line" temporary;
        CorrectionTax: Codeunit "Sales Tax Correction Mgt.";
        TotalDifference: Decimal;
        MaxDifference: Decimal;
    begin
        CorrectionTax.CheckEditableTaxLines(DocumentArea, DocumentType, DocumentNo, EditedTaxLine);
        Currency.Initialize(CurrencyCode);
        MaxDifference := Currency."Max. VAT Difference Allowed";
        if CurrencyCode <> '' then
            MaxDifference /= CurrencyFactor;
        TaxDifference.SetRange("Document Product Area", DocumentArea);
        TaxDifference.SetRange("Document Type", DocumentType);
        TaxDifference.SetRange("Document No.", DocumentNo);
        if TaxDifference.FindSet() then
            repeat
                TotalDifference += Abs(TaxDifference."Tax Difference");
            until TaxDifference.Next() = 0;
        TempCurrentTaxLine.Reset();
        EditedTaxLine.Reset();
        if EditedTaxLine.FindSet() then
            repeat
                if EditedTaxLine.Modified then begin
                    if not AllowTaxDifference then
                        EditedTaxLine.TestField("Tax Difference", 0);
                    EditedTaxLine.TestField("Tax Jurisdiction Code");
                    if not TempCurrentTaxLine.Get(
                        EditedTaxLine."Tax Area Code for Key", EditedTaxLine."Tax Jurisdiction Code", EditedTaxLine."Tax %",
                        EditedTaxLine."Tax Group Code", EditedTaxLine."Expense/Capitalize", EditedTaxLine."Tax Type",
                        EditedTaxLine."Use Tax", EditedTaxLine.Positive)
                    then
                        Error(TaxSpecificationChangedErr);
                    EditedTaxLine.TestField("Tax %");
                    EditedTaxLine.TestField("Tax Base Amount");
                    if EditedTaxLine."Tax Amount" / EditedTaxLine."Tax Base Amount" < 0 then
                        Error(TaxSpecificationChangedErr);
                    if (EditedTaxLine."Tax Allocation Entry No." <> TempCurrentTaxLine."Tax Allocation Entry No.") or
                       (EditedTaxLine."Tax Base Amount" <> TempCurrentTaxLine."Tax Base Amount") or
                       (EditedTaxLine."Calculated Tax Amount" <> TempCurrentTaxLine."Tax Amount") or
                       (EditedTaxLine.Quantity <> TempCurrentTaxLine.Quantity) or
                       (EditedTaxLine."Tax Amount" - EditedTaxLine."Tax Difference" <>
                        TempCurrentTaxLine."Tax Amount" - TempCurrentTaxLine."Tax Difference")
                    then
                        Error(TaxSpecificationChangedErr);
                    TotalDifference += Abs(EditedTaxLine."Tax Difference") - Abs(TempCurrentTaxLine."Tax Difference");
                    if EditedTaxLine."Tax Difference" <> 0 then begin
                        SetStatisticsDifferenceFilters(TaxDifference, EditedTaxLine, DocumentArea, DocumentType, DocumentNo);
                        TaxDifference.SetRange(Positive, not EditedTaxLine.Positive);
                        TaxDifference.SetRange("Tax %", EditedTaxLine."Tax %");
                        if not TaxDifference.IsEmpty() then
                            Error(OppositeTaxDifferenceErr);
                        TempOtherEditedTaxLine.Copy(EditedTaxLine, true);
                        TempOtherEditedTaxLine.Reset();
                        if TempOtherEditedTaxLine.Get(
                            EditedTaxLine."Tax Area Code for Key", EditedTaxLine."Tax Jurisdiction Code", EditedTaxLine."Tax %",
                            EditedTaxLine."Tax Group Code", EditedTaxLine."Expense/Capitalize", EditedTaxLine."Tax Type",
                            EditedTaxLine."Use Tax", not EditedTaxLine.Positive)
                        then
                            if TempOtherEditedTaxLine."Tax Difference" <> 0 then
                                Error(OppositeTaxDifferenceErr);
                    end;
                end;
            until EditedTaxLine.Next() = 0;
        if TotalDifference > MaxDifference then
            Error(TaxDifferenceLimitErr, MaxDifference);
        if EditedTaxLine.FindSet() then
            repeat
                if EditedTaxLine.Modified then begin
                    SetStatisticsDifferenceFilters(TaxDifference, EditedTaxLine, DocumentArea, DocumentType, DocumentNo);
                    TaxDifference.DeleteAll();
                    if EditedTaxLine."Tax Difference" <> 0 then begin
                        TaxDifference.Init();
                        TaxDifference."Document Product Area" := DocumentArea;
                        TaxDifference."Document Type" := DocumentType;
                        TaxDifference."Document No." := DocumentNo;
                        TaxDifference."Tax Area Code" := EditedTaxLine."Tax Area Code for Key";
                        TaxDifference."Tax Jurisdiction Code" := EditedTaxLine."Tax Jurisdiction Code";
                        TaxDifference."Tax %" := EditedTaxLine."Tax %";
                        TaxDifference."Tax Group Code" := EditedTaxLine."Tax Group Code";
                        TaxDifference."Expense/Capitalize" := EditedTaxLine."Expense/Capitalize";
                        TaxDifference."Tax Type" := EditedTaxLine."Tax Type";
                        TaxDifference."Use Tax" := EditedTaxLine."Use Tax";
                        TaxDifference.Positive := EditedTaxLine.Positive;
                        TaxDifference."Tax Difference" := EditedTaxLine."Tax Difference";
                        TaxDifference.Insert();
                    end;
                end;
            until EditedTaxLine.Next() = 0;
    end;

    local procedure SetStatisticsDifferenceFilters(
        var TaxDifference: Record "Sales Tax Amount Difference"; TaxLine: Record "Sales Tax Amount Line";
        DocumentArea: Enum "Sales Tax Document Area"; DocumentType: Integer; DocumentNo: Code[20])
    begin
        TaxDifference.Reset();
        TaxDifference.SetRange("Document Product Area", DocumentArea);
        TaxDifference.SetRange("Document Type", DocumentType);
        TaxDifference.SetRange("Document No.", DocumentNo);
        TaxDifference.SetRange("Tax Area Code", TaxLine."Tax Area Code for Key");
        TaxDifference.SetRange("Tax Jurisdiction Code", TaxLine."Tax Jurisdiction Code");
        TaxDifference.SetRange("Tax Group Code", TaxLine."Tax Group Code");
        TaxDifference.SetRange("Expense/Capitalize", TaxLine."Expense/Capitalize");
        TaxDifference.SetRange("Tax Type", TaxLine."Tax Type");
        TaxDifference.SetRange("Use Tax", TaxLine."Use Tax");
        TaxDifference.SetRange(Positive, TaxLine.Positive);
    end;

    procedure AccumulateSalesLine(
        var TempSalesTaxAmountLine: Record "Sales Tax Amount Line" temporary; var SalesLine: Record "Sales Line"; SalesHeader: Record "Sales Header";
        TaxCountry: Enum "Sales Tax Country"; ExchangeFactor: Decimal; TaxArea: Record "Tax Area";
        var TaxAreaLine: Record "Tax Area Line"; var TaxDetail: Record "Tax Detail"; var TaxJurisdiction: Record "Tax Jurisdiction";
        DocumentLineEvents: Interface "Sales Tax Document Line Events")
    var
        TotalPositive: Boolean;
        SalesLinePositive: Boolean;
    begin
        SalesLine.TestField("Tax Group Code");
        TempSalesTaxAmountLine.Reset();
        case TaxCountry of
            TaxCountry::US:
                // Area Code
                begin
                    TempSalesTaxAmountLine.SetRange("Tax Area Code for Key", SalesLine."Tax Area Code");
                    TempSalesTaxAmountLine."Tax Area Code for Key" := SalesLine."Tax Area Code";
                end;
            TaxCountry::CA:
                // Jurisdictions
                begin
                    TempSalesTaxAmountLine.SetRange("Tax Area Code for Key", '');
                    TempSalesTaxAmountLine."Tax Area Code for Key" := '';
                end;
        end;
        TempSalesTaxAmountLine.SetRange("Tax Group Code", SalesLine."Tax Group Code");
        DocumentLineEvents.SalesTaxFiltersSet(TempSalesTaxAmountLine);

        TaxAreaLine.SetCurrentKey("Tax Area", "Calculation Order");
        TaxAreaLine.SetRange("Tax Area", SalesLine."Tax Area Code");

        TotalPositive := SalesHeader.Amount > 0;
        SalesLinePositive := SalesLine."Line Amount" > 0;
        TaxDetail.SetRange("Tax Group Code", SalesLine."Tax Group Code");
        TaxDetail.SetFilter("Effective Date", '<=%1', SalesHeader."Posting Date");

        if TaxAreaLine.FindSet() then
            repeat
                TempSalesTaxAmountLine.SetRange("Tax Jurisdiction Code", TaxAreaLine."Tax Jurisdiction Code");
                TempSalesTaxAmountLine."Tax Jurisdiction Code" := TaxAreaLine."Tax Jurisdiction Code";

                TempSalesTaxAmountLine.SetRange(Positive, SalesLinePositive);
                TempSalesTaxAmountLine.Positive := SalesLinePositive;
                TaxDetail.SetRange("Tax Jurisdiction Code", TaxAreaLine."Tax Jurisdiction Code");
                if (TotalPositive <> SalesLinePositive) and (SalesHeader.Amount <> 0) then
                    if TaxDetail.FindLast() then
                        if TaxDetail."Maximum Amount/Qty." <> 0 then begin
                            TempSalesTaxAmountLine.SetRange(Positive, TotalPositive);
                            TempSalesTaxAmountLine.Positive := TotalPositive;
                        end;

                DocumentLineEvents.SalesTaxJurisdictionSet(TempSalesTaxAmountLine, SalesLine, TaxAreaLine);
                if not TempSalesTaxAmountLine.FindFirst() then begin
                    TempSalesTaxAmountLine.Init();
                    TempSalesTaxAmountLine."Tax Group Code" := SalesLine."Tax Group Code";
                    TempSalesTaxAmountLine."Tax Area Code" := SalesLine."Tax Area Code";
                    TempSalesTaxAmountLine."Tax Jurisdiction Code" := TaxAreaLine."Tax Jurisdiction Code";
                    if TaxCountry = TaxCountry::US then begin
                        TempSalesTaxAmountLine."Round Tax" := TaxArea."Round Tax";
                        TaxJurisdiction.Get(TempSalesTaxAmountLine."Tax Jurisdiction Code");
                        TempSalesTaxAmountLine."Is Report-to Jurisdiction" := (TempSalesTaxAmountLine."Tax Jurisdiction Code" = TaxJurisdiction."Report-to Jurisdiction");
                    end;
                    SalesTaxDocumentCalculate.SetTaxBaseAmount(
                        TempSalesTaxAmountLine, SalesLine."Line Amount" - SalesLine."Inv. Discount Amount", ExchangeFactor, false);
                    TempSalesTaxAmountLine."Line Amount" := SalesLine."Line Amount" / ExchangeFactor;
                    TempSalesTaxAmountLine."Tax Liable" := SalesLine."Tax Liable";
                    TempSalesTaxAmountLine.Quantity := SalesLine."Quantity (Base)";
                    TempSalesTaxAmountLine."Invoice Discount Amount" := SalesLine."Inv. Discount Amount";
                    TempSalesTaxAmountLine."Calculation Order" := TaxAreaLine."Calculation Order";
                    DocumentLineEvents.BeforeInsertSalesTaxLine(TempSalesTaxAmountLine, SalesLine);
                    TempSalesTaxAmountLine.Insert();
                end else begin
                    TempSalesTaxAmountLine."Line Amount" := TempSalesTaxAmountLine."Line Amount" + (SalesLine."Line Amount" / ExchangeFactor);
                    TempSalesTaxAmountLine."Tax Liable" := SalesLine."Tax Liable";
                    SalesTaxDocumentCalculate.SetTaxBaseAmount(
                        TempSalesTaxAmountLine, SalesLine."Line Amount" - SalesLine."Inv. Discount Amount", ExchangeFactor, true);
                    TempSalesTaxAmountLine."Tax Amount" := 0;
                    TempSalesTaxAmountLine.Quantity := TempSalesTaxAmountLine.Quantity + SalesLine."Quantity (Base)";
                    TempSalesTaxAmountLine."Invoice Discount Amount" := TempSalesTaxAmountLine."Invoice Discount Amount" + SalesLine."Inv. Discount Amount";
                    DocumentLineEvents.BeforeModifySalesTaxLine(TempSalesTaxAmountLine, SalesLine);
                    TempSalesTaxAmountLine.Modify();
                end;
            until TaxAreaLine.Next() = 0;
    end;

    procedure AccumulatePurchaseLine(
        var TempSalesTaxAmountLine: Record "Sales Tax Amount Line" temporary; PurchLine: Record "Purchase Line"; PurchHeader: Record "Purchase Header";
        TaxCountry: Enum "Sales Tax Country"; ExchangeFactor: Decimal; TaxArea: Record "Tax Area";
        var TaxAreaLine: Record "Tax Area Line"; var TaxJurisdiction: Record "Tax Jurisdiction";
        DocumentLineEvents: Interface "Sales Tax Document Line Events")
    var
        TaxDetail2: Record "Tax Detail";
    begin
        PurchLine.TestField("Tax Group Code");

        TempSalesTaxAmountLine.Reset();
        case TaxCountry of
            TaxCountry::US:
                // Area Code
                begin
                    TempSalesTaxAmountLine.SetRange("Tax Area Code for Key", PurchLine."Tax Area Code");
                    TempSalesTaxAmountLine."Tax Area Code for Key" := PurchLine."Tax Area Code";
                end;
            TaxCountry::CA:
                // Jurisdictions
                begin
                    TempSalesTaxAmountLine.SetRange("Tax Area Code for Key", '');
                    TempSalesTaxAmountLine."Tax Area Code for Key" := '';
                end;
        end;
        TempSalesTaxAmountLine.SetRange("Tax Group Code", PurchLine."Tax Group Code");
        TempSalesTaxAmountLine.SetRange("Use Tax", PurchLine."Use Tax");
        DocumentLineEvents.PurchaseTaxFiltersSet(TempSalesTaxAmountLine);

        TaxAreaLine.SetCurrentKey("Tax Area", "Calculation Order");
        TaxAreaLine.SetRange("Tax Area", PurchLine."Tax Area Code");
        if TaxAreaLine.FindSet() then
            repeat
                TempSalesTaxAmountLine.SetRange("Tax Jurisdiction Code", TaxAreaLine."Tax Jurisdiction Code");
                TempSalesTaxAmountLine."Tax Jurisdiction Code" := TaxAreaLine."Tax Jurisdiction Code";
                if not TempSalesTaxAmountLine.FindFirst() then begin
                    TempSalesTaxAmountLine.Init();
                    TempSalesTaxAmountLine."Tax Group Code" := PurchLine."Tax Group Code";
                    TempSalesTaxAmountLine."Tax Area Code" := PurchLine."Tax Area Code";
                    TempSalesTaxAmountLine."Tax Jurisdiction Code" := TaxAreaLine."Tax Jurisdiction Code";
                    if TaxCountry = TaxCountry::US then begin
                        TempSalesTaxAmountLine."Round Tax" := TaxArea."Round Tax";
                        TaxJurisdiction.Get(TempSalesTaxAmountLine."Tax Jurisdiction Code");
                        TempSalesTaxAmountLine."Is Report-to Jurisdiction" := (TempSalesTaxAmountLine."Tax Jurisdiction Code" = TaxJurisdiction."Report-to Jurisdiction");
                    end;
                    SalesTaxDocumentCalculate.SetTaxBaseAmount(
                        TempSalesTaxAmountLine, PurchLine."Line Amount" - PurchLine."Inv. Discount Amount", ExchangeFactor, false);
                    TempSalesTaxAmountLine."Line Amount" := PurchLine."Line Amount" / ExchangeFactor;
                    TempSalesTaxAmountLine."Tax Liable" := PurchLine."Tax Liable";
                    TempSalesTaxAmountLine."Use Tax" := PurchLine."Use Tax";
                    TaxDetail2.SetTaxCalculationFilters(TempSalesTaxAmountLine."Tax Jurisdiction Code", TempSalesTaxAmountLine."Tax Group Code", PurchHeader."Posting Date");
                    if TempSalesTaxAmountLine."Use Tax" then
                        TaxDetail2.SetFilter("Tax Type", '%1|%2', TempSalesTaxAmountLine."Tax Type"::"Sales and Use Tax",
                          TempSalesTaxAmountLine."Tax Type"::"Use Tax Only")
                    else
                        TaxDetail2.SetFilter("Tax Type", '%1|%2', TempSalesTaxAmountLine."Tax Type"::"Sales and Use Tax",
                          TempSalesTaxAmountLine."Tax Type"::"Sales Tax Only");

                    if TaxDetail2.FindLast() then
                        TempSalesTaxAmountLine."Expense/Capitalize" := TaxDetail2."Expense/Capitalize";

                    TempSalesTaxAmountLine."Calculation Order" := TaxAreaLine."Calculation Order";
                    TempSalesTaxAmountLine.Quantity := PurchLine."Quantity (Base)";
                    TempSalesTaxAmountLine."Invoice Discount Amount" := PurchLine."Inv. Discount Amount";
                    TempSalesTaxAmountLine.Insert();
                end else begin
                    TempSalesTaxAmountLine."Line Amount" := TempSalesTaxAmountLine."Line Amount" + (PurchLine."Line Amount" / ExchangeFactor);
                    TempSalesTaxAmountLine."Tax Liable" := PurchLine."Tax Liable";
                    SalesTaxDocumentCalculate.SetTaxBaseAmount(
                        TempSalesTaxAmountLine, PurchLine."Line Amount" - PurchLine."Inv. Discount Amount", ExchangeFactor, true);
                    TempSalesTaxAmountLine."Tax Amount" := 0;
                    TempSalesTaxAmountLine.Quantity := TempSalesTaxAmountLine.Quantity + PurchLine."Quantity (Base)";
                    TempSalesTaxAmountLine."Invoice Discount Amount" := TempSalesTaxAmountLine."Invoice Discount Amount" + PurchLine."Inv. Discount Amount";
                    TempSalesTaxAmountLine.Modify();
                end;
            until TaxAreaLine.Next() = 0;
    end;

    procedure AllocateSalesLines(
        var TempSalesTaxAmountLine: Record "Sales Tax Amount Line" temporary; var SalesLine: Record "Sales Line"; SalesHeader: Record "Sales Header";
        TaxCountry: Enum "Sales Tax Country"; RoundByJurisdiction: Boolean; ExchangeFactor: Decimal; AmountRoundingPrecision: Decimal;
        var TotalTaxAmountRounding: Decimal; var TaxDetail: Record "Tax Detail"; var TaxAreaLine: Record "Tax Area Line";
        DocumentLineEvents: Interface "Sales Tax Document Line Events")
    var
        TempSalesTaxLine2: Record "Sales Tax Amount Line" temporary;
        TempSalesLine2: Record "Sales Line" temporary;
        TaxAmount: Decimal;
        Amount: Decimal;
        ReturnTaxAmount: Decimal;
        SkipCheckTaxAmtLinePos: Boolean;
    begin
        SalesLine.ModifyAll("VAT %", 0);

        ResetTaxAmountsInSalesLines(SalesLine, SalesHeader."Tax Area Code", TempSalesTaxAmountLine, TaxCountry);

        TempSalesTaxAmountLine.Reset();
        if TempSalesTaxAmountLine.FindSet() then
            repeat
                SkipCheckTaxAmtLinePos := false;
                TaxDetail.SetTaxCalculationFilters(TempSalesTaxAmountLine."Tax Jurisdiction Code", TempSalesTaxAmountLine."Tax Group Code", SalesHeader."Posting Date");
                TaxDetail.SetRange("Tax Type", TempSalesTaxAmountLine."Tax Type");
                if TaxDetail.FindLast() then
                    if TaxDetail."Maximum Amount/Qty." <> 0 then
                        SkipCheckTaxAmtLinePos := true;

                if (TempSalesTaxAmountLine."Tax Jurisdiction Code" <> TempSalesTaxLine2."Tax Jurisdiction Code") and RoundByJurisdiction then begin
                    TempSalesTaxLine2."Tax Jurisdiction Code" := TempSalesTaxAmountLine."Tax Jurisdiction Code";
                    TotalTaxAmountRounding := 0;
                end;
                if TaxCountry = TaxCountry::US then
                    SalesLine.SetRange("Tax Area Code", TempSalesTaxAmountLine."Tax Area Code");
                SalesLine.SetRange("Tax Group Code", TempSalesTaxAmountLine."Tax Group Code");
                SalesLine.SetCurrentKey(Amount);
                DocumentLineEvents.SalesLineFiltersSet(SalesLine, TempSalesTaxAmountLine);
                SalesLine.FindSet(true);
                repeat
                    if ((TaxCountry = TaxCountry::US) or
                        ((TaxCountry = TaxCountry::CA) and TaxAreaLine.Get(SalesLine."Tax Area Code", TempSalesTaxAmountLine."Tax Jurisdiction Code"))) and
                       (CheckTaxAmtLinePos(SalesLine."Line Amount" - SalesLine."Inv. Discount Amount",
                          TempSalesTaxAmountLine.Positive) or SkipCheckTaxAmtLinePos)
                    then begin
                        if TempSalesTaxAmountLine."Tax Type" = TempSalesTaxAmountLine."Tax Type"::"Sales and Use Tax" then begin
                            Amount := (SalesLine."Line Amount" - SalesLine."Inv. Discount Amount");
                            DocumentLineEvents.SalesTaxLineAmountSet(TempSalesTaxAmountLine, SalesLine, SalesHeader, Amount);
                            if TempSalesTaxAmountLine."Tax Difference" <> 0 then
                                TaxAmount := Amount * TempSalesTaxAmountLine."Tax Amount" / TempSalesTaxAmountLine."Tax Base Amount"
                            else
                                TaxAmount := Amount * TempSalesTaxAmountLine."Tax %" / 100;
                        end else
                            if (SalesLine."Quantity (Base)" = 0) or (TempSalesTaxAmountLine.Quantity = 0) then
                                TaxAmount := 0
                            else
                                TaxAmount := TempSalesTaxAmountLine."Tax Amount" * ExchangeFactor * SalesLine."Quantity (Base)" / TempSalesTaxAmountLine.Quantity;
                        if TaxAmount = 0 then
                            ReturnTaxAmount := 0
                        else begin
                            ReturnTaxAmount := Round(TaxAmount + TotalTaxAmountRounding, AmountRoundingPrecision);
                            TotalTaxAmountRounding := TaxAmount + TotalTaxAmountRounding - ReturnTaxAmount;
                        end;
                        SalesLine.Amount :=
                          SalesLine."Line Amount" - SalesLine."Inv. Discount Amount";
                        SalesLine."VAT Base Amount" := SalesLine.Amount;
                        DocumentLineEvents.SalesLineVATBaseAmountSet(SalesLine, SalesHeader);
                        if TempSalesLine2.Get(SalesLine."Document Type", SalesLine."Document No.", SalesLine."Line No.") then begin
                            TempSalesLine2."Amount Including VAT" := TempSalesLine2."Amount Including VAT" + ReturnTaxAmount;
                            TempSalesLine2.Modify();
                        end else begin
                            TempSalesLine2.Copy(SalesLine);
                            TempSalesLine2."Amount Including VAT" := SalesLine.Amount + ReturnTaxAmount;
                            TempSalesLine2.Insert();
                        end;
                        if SalesLine."Tax Liable" then
                            SalesLine."Amount Including VAT" := TempSalesLine2."Amount Including VAT"
                        else
                            SalesLine."Amount Including VAT" := SalesLine.Amount;
                        if SalesLine.Amount <> 0 then
                            SalesLine."VAT %" += TempSalesTaxAmountLine."Tax %"
                        else
                            SalesLine."VAT %" := 0;
                        SalesLine.Modify();
                    end;
                until SalesLine.Next() = 0;
            until TempSalesTaxAmountLine.Next() = 0;
        SalesLine.SetRange("Tax Area Code");
        SalesLine.SetRange("Tax Group Code");
        SalesLine.SetRange("Document Type", SalesHeader."Document Type");
        SalesLine.SetRange("Document No.", SalesHeader."No.");
        DocumentLineEvents.BeforeFindSalesLineAmounts(SalesLine, TempSalesTaxAmountLine);
        if SalesLine.FindSet(true) then
            repeat
                SalesLine."Amount Including VAT" := Round(SalesLine."Amount Including VAT", AmountRoundingPrecision);
                SalesLine.Amount :=
                  Round(SalesLine."Line Amount" - SalesLine."Inv. Discount Amount", AmountRoundingPrecision);
                SalesLine."VAT Base Amount" := SalesLine.Amount;
                DocumentLineEvents.SalesLineFinalVATBaseAmountSet(SalesLine, SalesHeader);
                if SalesLine.Quantity = 0 then
                    SalesLine.Validate("Outstanding Amount", SalesLine."Amount Including VAT")
                else
                    SalesLine.Validate(
                      "Outstanding Amount",
                      Round(
                        SalesLine."Amount Including VAT" * SalesLine."Outstanding Quantity" / SalesLine.Quantity,
                        AmountRoundingPrecision));
                if ((SalesLine."Tax Area Code" = '') and (TempSalesTaxAmountLine."Tax Area Code" <> '')) or (SalesLine."Tax Group Code" = '') then
                    SalesLine."Amount Including VAT" := SalesLine.Amount;
                SalesLine.Modify();
            until SalesLine.Next() = 0;
    end;

    procedure AllocatePurchaseLines(
        var TempSalesTaxAmountLine: Record "Sales Tax Amount Line" temporary; var PurchLine: Record "Purchase Line"; PurchHeader: Record "Purchase Header";
        TaxCountry: Enum "Sales Tax Country"; RoundByJurisdiction: Boolean; ExchangeFactor: Decimal; AmountRoundingPrecision: Decimal;
        var TotalTaxAmountRounding: Decimal; var TaxAreaLine: Record "Tax Area Line"; DocumentLineEvents: Interface "Sales Tax Document Line Events")
    var
        TempSalesTaxLine2: Record "Sales Tax Amount Line" temporary;
        TempPurchaseLine2: Record "Purchase Line" temporary;
        TempPurchaseLine3: Record "Purchase Line" temporary;
        TaxAmount: Decimal;
        ReturnTaxAmount: Decimal;
        Amount: Decimal;
        ExpenseTaxAmountRounding: Decimal;
    begin
        ExpenseTaxAmountRounding := 0;
        ResetTaxAmountsInPurchLines(PurchLine, PurchHeader."Tax Area Code", TempSalesTaxAmountLine, TaxCountry);
        PurchLine.SetPurchHeader(PurchHeader);

        TempSalesTaxAmountLine.Reset();
        // LOCKING
        if TempSalesTaxAmountLine.FindSet() then
            repeat
                if (TempSalesTaxAmountLine."Tax Jurisdiction Code" <> TempSalesTaxLine2."Tax Jurisdiction Code") and RoundByJurisdiction then begin
                    TempSalesTaxLine2."Tax Jurisdiction Code" := TempSalesTaxAmountLine."Tax Jurisdiction Code";
                    TotalTaxAmountRounding := 0;
                    ExpenseTaxAmountRounding := 0;
                end;
                if TaxCountry = TaxCountry::US then
                    PurchLine.SetRange("Tax Area Code", TempSalesTaxAmountLine."Tax Area Code");
                PurchLine.SetRange("Tax Group Code", TempSalesTaxAmountLine."Tax Group Code");
                PurchLine.SetRange("Use Tax", TempSalesTaxAmountLine."Use Tax");
                PurchLine.SetCurrentKey(Amount);
                DocumentLineEvents.BeforeFindPurchaseLines(PurchLine, TempSalesTaxAmountLine);
                PurchLine.FindSet(true);
                repeat
                    if (TaxCountry = TaxCountry::US) or
                       ((TaxCountry = TaxCountry::CA) and TaxAreaLine.Get(PurchLine."Tax Area Code", TempSalesTaxAmountLine."Tax Jurisdiction Code"))
                    then begin
                        if TempSalesTaxAmountLine."Tax Type" = TempSalesTaxAmountLine."Tax Type"::"Sales and Use Tax" then begin
                            Amount := (PurchLine."Line Amount" - PurchLine."Inv. Discount Amount");
                            DocumentLineEvents.PurchaseTaxLineAmountSet(TempSalesTaxAmountLine, PurchLine, PurchHeader, Amount);
                            if (TempSalesTaxAmountLine."Tax Difference" <> 0) and (PurchLine."Selected Alloc. Account No." = '') then
                                TaxAmount := Amount * TempSalesTaxAmountLine."Tax Amount" / TempSalesTaxAmountLine."Tax Base Amount"
                            else
                                TaxAmount := Amount * TempSalesTaxAmountLine."Tax %" / 100;
                        end else
                            if (PurchLine."Quantity (Base)" = 0) or (TempSalesTaxAmountLine.Quantity = 0) then
                                TaxAmount := 0
                            else
                                TaxAmount := TempSalesTaxAmountLine."Tax Amount" * ExchangeFactor * PurchLine."Quantity (Base)" / TempSalesTaxAmountLine.Quantity;
                        if (PurchLine."Use Tax" or TempSalesTaxAmountLine."Expense/Capitalize") and (TaxAmount <> 0) then begin
                            ExpenseTaxAmountRounding := ExpenseTaxAmountRounding + TaxAmount;
                            if TempPurchaseLine3.Get(PurchLine."Document Type", PurchLine."Document No.", PurchLine."Line No.") then begin
                                TempPurchaseLine3."Tax To Be Expensed" :=
                                  Round(
                                    TempPurchaseLine3."Tax To Be Expensed" + ExpenseTaxAmountRounding,
                                    AmountRoundingPrecision);
                                TempPurchaseLine3.Modify();
                            end else begin
                                TempPurchaseLine3.Copy(PurchLine);
                                TempPurchaseLine3."Tax To Be Expensed" :=
                                   Round(
                                    ExpenseTaxAmountRounding,
                                    AmountRoundingPrecision);
                                TempPurchaseLine3.Insert();
                            end;
                            PurchLine."Tax To Be Expensed" := TempPurchaseLine3."Tax To Be Expensed";
                            ExpenseTaxAmountRounding :=
                              ExpenseTaxAmountRounding -
                              Round(
                                ExpenseTaxAmountRounding,
                                AmountRoundingPrecision);
                        end else begin
                            if not TempPurchaseLine3.Get(PurchLine."Document Type", PurchLine."Document No.", PurchLine."Line No.") then begin
                                TempPurchaseLine3.Copy(PurchLine);
                                TempPurchaseLine3."Tax To Be Expensed" := 0;
                                TempPurchaseLine3.Insert();
                            end;
                            PurchLine."Tax To Be Expensed" := TempPurchaseLine3."Tax To Be Expensed";
                        end;
                        if PurchLine."Use Tax" then
                            TaxAmount := 0;
                        if TaxAmount = 0 then
                            ReturnTaxAmount := 0
                        else begin
                            ReturnTaxAmount := Round(TaxAmount + TotalTaxAmountRounding, AmountRoundingPrecision);
                            TotalTaxAmountRounding := TaxAmount + TotalTaxAmountRounding - ReturnTaxAmount;
                        end;
                        PurchLine.Amount := PurchLine."Line Amount" - PurchLine."Inv. Discount Amount";
                        PurchLine."VAT Base Amount" := PurchLine.Amount;
                        DocumentLineEvents.PurchaseLineVATBaseAmountSet(PurchLine, PurchHeader);
                        if TempPurchaseLine2.Get(PurchLine."Document Type", PurchLine."Document No.", PurchLine."Line No.") then begin
                            TempPurchaseLine2."Amount Including VAT" := TempPurchaseLine2."Amount Including VAT" + ReturnTaxAmount;
                            TempPurchaseLine2.Modify();
                        end else begin
                            TempPurchaseLine2.Copy(PurchLine);
                            TempPurchaseLine2."Amount Including VAT" := PurchLine.Amount + ReturnTaxAmount;
                            TempPurchaseLine2.Insert();
                        end;
                        if PurchLine."Tax Liable" then
                            PurchLine."Amount Including VAT" := TempPurchaseLine2."Amount Including VAT"
                        else
                            PurchLine."Amount Including VAT" := PurchLine.Amount;
                        UpdatePurchaseLineVatPct(PurchLine, PurchHeader, DocumentLineEvents);
                        PurchLine.Modify();
                    end;
                until PurchLine.Next() = 0;
            until TempSalesTaxAmountLine.Next() = 0;
        PurchLine.SetRange("Tax Area Code");
        PurchLine.SetRange("Tax Group Code");
        PurchLine.SetRange("Use Tax");
        PurchLine.SetRange("Document Type", PurchHeader."Document Type");
        PurchLine.SetRange("Document No.", PurchHeader."No.");
        DocumentLineEvents.BeforeFindPurchaseLineAmounts(PurchLine, TempSalesTaxAmountLine);
        if PurchLine.FindSet(true) then
            repeat
                PurchLine."Amount Including VAT" := Round(PurchLine."Amount Including VAT", AmountRoundingPrecision);
                PurchLine.Amount :=
                  Round(PurchLine."Line Amount" - PurchLine."Inv. Discount Amount", AmountRoundingPrecision);
                PurchLine."VAT Base Amount" := PurchLine.Amount;
                DocumentLineEvents.PurchaseLineFinalVATBaseAmountSet(PurchLine, PurchHeader);
                if PurchLine.Quantity = 0 then
                    PurchLine.Validate("Outstanding Amount", PurchLine."Amount Including VAT")
                else
                    PurchLine.Validate(
                      "Outstanding Amount",
                      Round(
                        PurchLine."Amount Including VAT" * PurchLine."Outstanding Quantity" / PurchLine.Quantity,
                        AmountRoundingPrecision));
                if ((PurchLine."Tax Area Code" = '') and (TempSalesTaxAmountLine."Tax Area Code" <> '')) or (PurchLine."Tax Group Code" = '') then
                    PurchLine."Amount Including VAT" := PurchLine.Amount;
                if PurchLine.Amount <> 0 then
                    PurchLine.Modify();
            until PurchLine.Next() = 0;
    end;

    local procedure CheckTaxAmtLinePos(SalesLineAmt: Decimal; TaxAmtLinePos: Boolean): Boolean
    begin
        exit(
          ((SalesLineAmt > 0) and TaxAmtLinePos) or
          ((SalesLineAmt <= 0) and not TaxAmtLinePos)
          );
    end;

    local procedure ResetTaxAmountsInPurchLines(var PurchaseLine: Record "Purchase Line"; TaxAreaCode: Code[20]; var TempSalesTaxAmountLine: Record "Sales Tax Amount Line" temporary; TaxCountry: Enum "Sales Tax Country")
    begin
        if TaxCountry = TaxCountry::US then
            PurchaseLine.SetRange("Tax Area Code", TaxAreaCode);
        if PurchaseLine.FindSet(true) then
            repeat
                TempSalesTaxAmountLine.SetRange("Tax Area Code", TaxAreaCode);
                TempSalesTaxAmountLine.SetRange("Tax Group Code", PurchaseLine."Tax Group Code");
                TempSalesTaxAmountLine.SetRange("Use Tax", PurchaseLine."Use Tax");
                if TempSalesTaxAmountLine.IsEmpty() then begin
                    PurchaseLine.Amount := PurchaseLine."Line Amount" - PurchaseLine."Inv. Discount Amount";
                    PurchaseLine."Amount Including VAT" := PurchaseLine.Amount;
                    PurchaseLine."VAT Base Amount" := PurchaseLine.Amount;
                    PurchaseLine."VAT %" := 0;
                    PurchaseLine."Tax To Be Expensed" := 0;
                    PurchaseLine.Modify();
                end;
            until PurchaseLine.Next() = 0;
    end;

    local procedure ResetTaxAmountsInSalesLines(var SalesLine: Record "Sales Line"; TaxAreaCode: Code[20]; var TempSalesTaxAmountLine: Record "Sales Tax Amount Line" temporary; TaxCountry: Enum "Sales Tax Country")
    begin
        if TaxCountry = TaxCountry::US then
            SalesLine.SetRange("Tax Area Code", TaxAreaCode);
        if SalesLine.FindSet(true) then
            repeat
                TempSalesTaxAmountLine.SetRange("Tax Area Code", TaxAreaCode);
                TempSalesTaxAmountLine.SetRange("Tax Group Code", SalesLine."Tax Group Code");
                if TempSalesTaxAmountLine.IsEmpty() then begin
                    SalesLine.Amount := SalesLine."Line Amount" - SalesLine."Inv. Discount Amount";
                    SalesLine."Amount Including VAT" := SalesLine.Amount;
                    SalesLine."VAT Base Amount" := SalesLine.Amount;
                    SalesLine."VAT %" := 0;
                    SalesLine.Modify();
                end;
            until SalesLine.Next() = 0;
    end;

    local procedure UpdatePurchaseLineVatPct(var PurchLine: Record "Purchase Line"; PurchHeader: Record "Purchase Header"; DocumentLineEvents: Interface "Sales Tax Document Line Events")
    begin
        if PurchLine.Amount <> 0 then
            PurchLine."VAT %" := Round(100 * (PurchLine."Amount Including VAT" - PurchLine.Amount) / PurchLine.Amount, 0.00001)
        else
            PurchLine."VAT %" := 0;

        DocumentLineEvents.PurchaseLineVATPercentUpdated(PurchLine, PurchHeader);
    end;
}
