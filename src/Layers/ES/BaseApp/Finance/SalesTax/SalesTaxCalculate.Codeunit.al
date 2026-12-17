// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Finance.SalesTax;

using Microsoft.Finance.Currency;
using Microsoft.Finance.GeneralLedger.Journal;
using Microsoft.Finance.GeneralLedger.Ledger;
using Microsoft.Purchases.Document;
using Microsoft.Sales.Document;

/// <summary>
/// Provides comprehensive sales tax calculation functionality for transactions.
/// Handles complex tax scenarios including tax-on-tax calculations and multi-jurisdictional rates.
/// </summary>
codeunit 398 "Sales Tax Calculate" implements "Sales Tax Document Events", "Sales Tax Document Line Events"
{
    Permissions = TableData "Sales Header" = rim,
                  TableData "Sales Line" = rim,
                  TableData "Purchase Header" = rim,
                  TableData "Purchase Line" = rim;

    trigger OnRun()
    begin
    end;

    var
        TaxArea: Record "Tax Area";
        TaxAreaLine: Record "Tax Area Line";
        TaxDetail: Record "Tax Detail";
        TaxJurisdiction: Record "Tax Jurisdiction";
        TempTaxDetail: Record "Tax Detail" temporary;
        ExchangeFactor: Decimal;
        TotalTaxAmountRounding: Decimal;
        TotalForAllocation: Decimal;
        RemainingTaxDetails: Integer;
        LastCalculationOrder: Integer;
        Initialised: Boolean;
        FirstLine: Boolean;
        TaxOnTaxCalculated: Boolean;
        CalculationOrderViolation: Boolean;
        TotalAmountForTax: Decimal;
        TotalLineAmountForTax: Decimal;

#pragma warning disable AA0074
#pragma warning disable AA0470
        Text000: Label '%1 in %2 %3 must be filled in with unique values when %4 is %5.';
        Text001: Label 'The sales tax amount for the %1 %2 and the %3 %4 is incorrect. ';
#pragma warning restore AA0470
        Text003: Label 'Lines is not initialized';
#pragma warning disable AA0470
        Text004: Label 'The calculated sales tax amount is %5, but was supposed to be %6.';
#pragma warning restore AA0470
#pragma warning restore AA0074

        ExternalTaxEngine: Interface "External Tax Engine";
        ExternalTaxEngineInitialized: Boolean;
        MixedDocumentTaxModeErr: Label 'Tax area %1 must use the same document sales tax calculation mode as tax area %2.', Comment = '%1 = line tax area code, %2 = document tax area code';
        TaxAreaWithoutJurisdictionsErr: Label 'Specify at least one tax jurisdiction for tax area %1 before using document tax calculation.', Comment = '%1 = tax area code';
        TaxDifferenceWithoutBaseErr: Label 'Clear the manual tax difference for tax jurisdiction %1 before reducing its tax base to zero.', Comment = '%1 = tax jurisdiction code';

    procedure PreviewSalesDocumentTax(
        SalesHeader: Record "Sales Header"; var SalesLine: Record "Sales Line"; IncludeCurrentLine: Boolean;
        var TempPreviewSalesLine: Record "Sales Line" temporary; var TempSalesTaxAmountLine: Record "Sales Tax Amount Line" temporary): Boolean
    var
        SourceSalesLine: Record "Sales Line";
        TempSourceSalesLine: Record "Sales Line" temporary;
        TempSalesLine: Record "Sales Line" temporary;
    begin
        if not IsDocumentTaxCalculationEnabled(SalesHeader."Tax Area Code") then
            exit(false);
        if IncludeCurrentLine then begin
            SalesLine.TestField("Document Type", SalesHeader."Document Type");
            SalesLine.TestField("Document No.", SalesHeader."No.");
        end;

        if SalesLine.IsTemporary() then begin
            TempSourceSalesLine.Copy(SalesLine, true);
            TempSourceSalesLine.Reset();
            TempSourceSalesLine.SetRange("Document Type", SalesHeader."Document Type");
            TempSourceSalesLine.SetRange("Document No.", SalesHeader."No.");
            if TempSourceSalesLine.FindSet() then
                repeat
                    TempSalesLine := TempSourceSalesLine;
                    TempSalesLine.Insert();
                until TempSourceSalesLine.Next() = 0;
        end else begin
            SourceSalesLine.SetRange("Document Type", SalesHeader."Document Type");
            SourceSalesLine.SetRange("Document No.", SalesHeader."No.");
            if SourceSalesLine.FindSet() then
                repeat
                    TempSalesLine := SourceSalesLine;
                    TempSalesLine.Insert();
                until SourceSalesLine.Next() = 0;
        end;
        if IncludeCurrentLine then
            if TempSalesLine.Get(SalesLine."Document Type", SalesLine."Document No.", SalesLine."Line No.") then begin
                TempSalesLine.TransferFields(SalesLine, false);
                TempSalesLine.Modify();
            end else begin
                TempSalesLine := SalesLine;
                TempSalesLine.Insert();
            end;

        if not CalculateSalesDocumentTax(SalesHeader, TempSalesLine, TempSalesTaxAmountLine, SalesLine.IsTemporary()) then
            exit(false);
        TempPreviewSalesLine.Reset();
        TempPreviewSalesLine.DeleteAll();
        TempSalesLine.Reset();
        if TempSalesLine.FindSet() then
            repeat
                TempPreviewSalesLine := TempSalesLine;
                TempPreviewSalesLine.Insert();
            until TempSalesLine.Next() = 0;
        if IncludeCurrentLine then
            if TempSalesLine.Get(SalesLine."Document Type", SalesLine."Document No.", SalesLine."Line No.") then
                SalesLine.TransferFields(TempSalesLine, false);
        exit(true);
    end;

    procedure PreviewPurchaseDocumentTax(
        PurchaseHeader: Record "Purchase Header"; var PurchaseLine: Record "Purchase Line"; IncludeCurrentLine: Boolean;
        var TempPreviewPurchaseLine: Record "Purchase Line" temporary; var TempSalesTaxAmountLine: Record "Sales Tax Amount Line" temporary): Boolean
    var
        SourcePurchaseLine: Record "Purchase Line";
        TempSourcePurchaseLine: Record "Purchase Line" temporary;
        TempPurchaseLine: Record "Purchase Line" temporary;
    begin
        if not IsDocumentTaxCalculationEnabled(PurchaseHeader."Tax Area Code") then
            exit(false);
        if IncludeCurrentLine then begin
            PurchaseLine.TestField("Document Type", PurchaseHeader."Document Type");
            PurchaseLine.TestField("Document No.", PurchaseHeader."No.");
        end;

        if PurchaseLine.IsTemporary() then begin
            TempSourcePurchaseLine.Copy(PurchaseLine, true);
            TempSourcePurchaseLine.Reset();
            TempSourcePurchaseLine.SetRange("Document Type", PurchaseHeader."Document Type");
            TempSourcePurchaseLine.SetRange("Document No.", PurchaseHeader."No.");
            if TempSourcePurchaseLine.FindSet() then
                repeat
                    TempPurchaseLine := TempSourcePurchaseLine;
                    TempPurchaseLine.Insert();
                until TempSourcePurchaseLine.Next() = 0;
        end else begin
            SourcePurchaseLine.SetRange("Document Type", PurchaseHeader."Document Type");
            SourcePurchaseLine.SetRange("Document No.", PurchaseHeader."No.");
            if SourcePurchaseLine.FindSet() then
                repeat
                    TempPurchaseLine := SourcePurchaseLine;
                    TempPurchaseLine.Insert();
                until SourcePurchaseLine.Next() = 0;
        end;
        if IncludeCurrentLine then
            if TempPurchaseLine.Get(PurchaseLine."Document Type", PurchaseLine."Document No.", PurchaseLine."Line No.") then begin
                TempPurchaseLine.TransferFields(PurchaseLine, false);
                TempPurchaseLine.Modify();
            end else begin
                TempPurchaseLine := PurchaseLine;
                TempPurchaseLine.Insert();
            end;

        if not CalculatePurchaseDocumentTax(PurchaseHeader, TempPurchaseLine, TempSalesTaxAmountLine, PurchaseLine.IsTemporary()) then
            exit(false);
        TempPreviewPurchaseLine.Reset();
        TempPreviewPurchaseLine.DeleteAll();
        TempPurchaseLine.Reset();
        if TempPurchaseLine.FindSet() then
            repeat
                TempPreviewPurchaseLine := TempPurchaseLine;
                TempPreviewPurchaseLine.Insert();
            until TempPurchaseLine.Next() = 0;
        if IncludeCurrentLine then
            if TempPurchaseLine.Get(PurchaseLine."Document Type", PurchaseLine."Document No.", PurchaseLine."Line No.") then
                PurchaseLine.TransferFields(TempPurchaseLine, false);
        exit(true);
    end;

    procedure PreviewSalesDocumentStatistics(
        SalesHeader: Record "Sales Header"; var SalesLine: Record "Sales Line";
        var TempPreviewSalesLine: Record "Sales Line" temporary; var TempSalesTaxAmountLine: Record "Sales Tax Amount Line" temporary;
        var TotalSalesLine: Record "Sales Line"; var TotalSalesLineLCY: Record "Sales Line"; var TotalAdjCostLCY: Decimal): Boolean
    var
        SalesTaxDocumentIntegration: Codeunit "Sales Tax Document Integration";
    begin
        if not IsDocumentTaxCalculationEnabled(SalesHeader."Tax Area Code") then
            exit(false);
        SalesTaxDocumentIntegration.PreviewSalesStatistics(
            SalesHeader, SalesLine, TempPreviewSalesLine, TempSalesTaxAmountLine, TotalSalesLine, TotalSalesLineLCY, TotalAdjCostLCY);
        exit(true);
    end;

    procedure PreviewPurchaseDocumentStatistics(
        PurchaseHeader: Record "Purchase Header"; var PurchaseLine: Record "Purchase Line";
        var TempPreviewPurchaseLine: Record "Purchase Line" temporary; var TempSalesTaxAmountLine: Record "Sales Tax Amount Line" temporary;
        var TotalPurchaseLine: Record "Purchase Line"; var TotalPurchaseLineLCY: Record "Purchase Line"): Boolean
    var
        SalesTaxDocumentIntegration: Codeunit "Sales Tax Document Integration";
    begin
        if not IsDocumentTaxCalculationEnabled(PurchaseHeader."Tax Area Code") then
            exit(false);
        SalesTaxDocumentIntegration.PreviewPurchaseStatistics(
            PurchaseHeader, PurchaseLine, TempPreviewPurchaseLine, TempSalesTaxAmountLine, TotalPurchaseLine, TotalPurchaseLineLCY);
        exit(true);
    end;

    procedure PreviewSalesDocumentQuantity(
        SalesHeader: Record "Sales Header"; var SalesLine: Record "Sales Line";
        QtyType: Option General,Invoicing,Shipping; ForPosting: Boolean; IncludePrepayments: Boolean;
        var TempPreviewSalesLine: Record "Sales Line" temporary; var TempSalesTaxAmountLine: Record "Sales Tax Amount Line" temporary): Boolean
    var
        SalesTaxDocumentIntegration: Codeunit "Sales Tax Document Integration";
    begin
        if not IsDocumentTaxCalculationEnabled(SalesHeader."Tax Area Code") then
            exit(false);
        SalesTaxDocumentIntegration.CalculateSalesQuantity(
            SalesHeader, SalesLine, QtyType, ForPosting, IncludePrepayments, TempPreviewSalesLine, TempSalesTaxAmountLine);
        exit(true);
    end;

    procedure PreviewPurchaseDocumentQuantity(
        PurchaseHeader: Record "Purchase Header"; var PurchaseLine: Record "Purchase Line";
        QtyType: Option General,Invoicing,Shipping; ForPosting: Boolean;
        var TempPreviewPurchaseLine: Record "Purchase Line" temporary; var TempSalesTaxAmountLine: Record "Sales Tax Amount Line" temporary): Boolean
    var
        SalesTaxDocumentIntegration: Codeunit "Sales Tax Document Integration";
    begin
        if not IsDocumentTaxCalculationEnabled(PurchaseHeader."Tax Area Code") then
            exit(false);
        SalesTaxDocumentIntegration.CalculatePurchaseQuantity(
            PurchaseHeader, PurchaseLine, QtyType, ForPosting, TempPreviewPurchaseLine, TempSalesTaxAmountLine);
        exit(true);
    end;

    procedure PreviewSalesDocumentStatistics(
        SalesHeader: Record "Sales Header"; var SalesLine: Record "Sales Line";
        var TempPreviewSalesLine: Record "Sales Line" temporary; var TempSalesTaxAmountLine: Record "Sales Tax Amount Line" temporary;
        var TotalSalesLine: Record "Sales Line"; var TotalSalesLineLCY: Record "Sales Line"; var TotalAdjCostLCY: Decimal;
        QtyType: Option General,Invoicing,Shipping): Boolean
    var
        SalesTaxDocumentIntegration: Codeunit "Sales Tax Document Integration";
    begin
        if not IsDocumentTaxCalculationEnabled(SalesHeader."Tax Area Code") then
            exit(false);
        SalesTaxDocumentIntegration.PreviewSalesQuantityStatistics(
            SalesHeader, SalesLine, TempPreviewSalesLine, TempSalesTaxAmountLine, TotalSalesLine, TotalSalesLineLCY, TotalAdjCostLCY, QtyType);
        exit(true);
    end;

    procedure PreviewPurchaseDocumentStatistics(
        PurchaseHeader: Record "Purchase Header"; var PurchaseLine: Record "Purchase Line";
        var TempPreviewPurchaseLine: Record "Purchase Line" temporary; var TempSalesTaxAmountLine: Record "Sales Tax Amount Line" temporary;
        var TotalPurchaseLine: Record "Purchase Line"; var TotalPurchaseLineLCY: Record "Purchase Line";
        QtyType: Option General,Invoicing,Shipping): Boolean
    var
        SalesTaxDocumentIntegration: Codeunit "Sales Tax Document Integration";
    begin
        if not IsDocumentTaxCalculationEnabled(PurchaseHeader."Tax Area Code") then
            exit(false);
        SalesTaxDocumentIntegration.PreviewPurchaseQuantityStatistics(
            PurchaseHeader, PurchaseLine, TempPreviewPurchaseLine, TempSalesTaxAmountLine, TotalPurchaseLine, TotalPurchaseLineLCY, QtyType);
        exit(true);
    end;

    procedure UpdateSalesDocumentStatistics(
        var SalesHeader: Record "Sales Header"; var TempEditedTaxLine: Record "Sales Tax Amount Line" temporary;
        UpdateInvoiceDiscount: Boolean; InvoiceDiscountAmount: Decimal): Boolean
    var
        SalesTaxDocumentIntegration: Codeunit "Sales Tax Document Integration";
    begin
        if not IsDocumentTaxCalculationEnabled(SalesHeader."Tax Area Code") then
            exit(false);
        SalesTaxDocumentIntegration.UpdateSalesStatistics(SalesHeader, TempEditedTaxLine, UpdateInvoiceDiscount, InvoiceDiscountAmount);
        exit(true);
    end;

    procedure UpdatePurchaseDocumentStatistics(
        var PurchaseHeader: Record "Purchase Header"; var TempEditedTaxLine: Record "Sales Tax Amount Line" temporary;
        UpdateInvoiceDiscount: Boolean; InvoiceDiscountAmount: Decimal): Boolean
    var
        SalesTaxDocumentIntegration: Codeunit "Sales Tax Document Integration";
    begin
        if not IsDocumentTaxCalculationEnabled(PurchaseHeader."Tax Area Code") then
            exit(false);
        SalesTaxDocumentIntegration.UpdatePurchaseStatistics(PurchaseHeader, TempEditedTaxLine, UpdateInvoiceDiscount, InvoiceDiscountAmount);
        exit(true);
    end;

    internal procedure IsDocumentTaxCalculationEnabled(TaxAreaCode: Code[20]): Boolean
    var
        DocumentTaxArea: Record "Tax Area";
    begin
        if TaxAreaCode = '' then
            exit(false);
        DocumentTaxArea.Get(TaxAreaCode);
        if not DocumentTaxArea.IsDocumentTaxModeConfigurable() then
            exit(false);
        exit(DocumentTaxArea.GetSalesTaxCalculationMode() <> "Sales Tax Calculation Mode"::Legacy);
    end;

    procedure CalculateSalesDocumentTax(
        var SalesHeader: Record "Sales Header"; var SalesLine: Record "Sales Line";
        var TempSalesTaxAmountLine: Record "Sales Tax Amount Line" temporary): Boolean
    begin
        exit(CalculateSalesDocumentTax(SalesHeader, SalesLine, TempSalesTaxAmountLine, false));
    end;

    internal procedure CalculateSalesDocumentTax(
        var SalesHeader: Record "Sales Header"; var SalesLine: Record "Sales Line";
        var TempSalesTaxAmountLine: Record "Sales Tax Amount Line" temporary; QuantityContext: Boolean): Boolean
    begin
        exit(CalculateSalesDocumentTax(SalesHeader, SalesLine, TempSalesTaxAmountLine, QuantityContext, false));
    end;

    internal procedure CalculateSalesDocumentTax(
        var SalesHeader: Record "Sales Header"; var SalesLine: Record "Sales Line";
        var TempSalesTaxAmountLine: Record "Sales Tax Amount Line" temporary; QuantityContext: Boolean; DeferExcise: Boolean): Boolean
    var
        HeaderTaxArea: Record "Tax Area";
        DocumentCurrency: Record Currency;
        SavedSalesLine: Record "Sales Line";
        TempSalesLine: Record "Sales Line" temporary;
        TempDocumentTaxAmountDifference: Record "Sales Tax Amount Difference" temporary;
        TempUntaxedSalesTaxAmountLine: Record "Sales Tax Amount Line" temporary;
        CorrectionTax: Codeunit "Sales Tax Correction Mgt.";
        DocumentTaxCountry: Enum "Sales Tax Country";
        DocumentExchangeFactor: Decimal;
        DocumentTaxRounding: Decimal;
        UpdateDeferralSchedule: Boolean;
    begin
        if CorrectionTax.CalculateSales(SalesHeader, SalesLine, TempSalesTaxAmountLine) then
            exit(true);
        if not QuantityContext then
            if CorrectionTax.CalculateReplacementSales(SalesHeader, SalesLine, TempSalesTaxAmountLine) then
                exit(true);
        if SalesHeader."Tax Area Code" = '' then
            exit(false);
        HeaderTaxArea.Get(SalesHeader."Tax Area Code");
        if not HeaderTaxArea.IsDocumentTaxModeConfigurable() then
            exit(false);
        if HeaderTaxArea.GetSalesTaxCalculationMode() = "Sales Tax Calculation Mode"::Legacy then
            exit(false);

        SalesHeader.TestField("Prices Including VAT", false);
        SalesHeader.TestField("VAT Base Discount %", 0);
        DocumentTaxCountry := HeaderTaxArea.GetDocumentTaxCountry();
        if SalesHeader."Currency Code" = '' then
            DocumentCurrency.InitRoundingPrecision()
        else begin
            DocumentCurrency.Get(SalesHeader."Currency Code");
            DocumentCurrency.TestField("Amount Rounding Precision");
            SalesHeader.TestField("Currency Factor");
        end;
        if SalesHeader."Currency Factor" = 0 then
            DocumentExchangeFactor := 1
        else
            DocumentExchangeFactor := SalesHeader."Currency Factor";

        SavedSalesLine.Copy(SalesLine);
        SalesLine.SetRange("Document Type", SalesHeader."Document Type");
        SalesLine.SetRange("Document No.", SalesHeader."No.");
        if SalesLine.FindSet() then
            repeat
                if SalesLine.Type <> SalesLine.Type::" " then begin
                    SalesLine.TestField("VAT Calculation Type", SalesLine."VAT Calculation Type"::"Sales Tax");
                    CheckDocumentTaxArea(SalesLine."Tax Area Code", SalesLine."Tax Group Code", HeaderTaxArea);
                    TempSalesLine := SalesLine;
                    TempSalesLine.Amount := TempSalesLine."Line Amount" - TempSalesLine."Inv. Discount Amount";
                    TempSalesLine."VAT Base Amount" := TempSalesLine.Amount;
                    TempSalesLine."Amount Including VAT" := TempSalesLine.Amount;
                    TempSalesLine."VAT %" := 0;
                    TempSalesLine.Insert();
                end;
            until SalesLine.Next() = 0;
        SalesLine.Copy(SavedSalesLine);
        if TempSalesLine.IsEmpty() then
            exit(false);

        TempSalesLine.CalcSums("Line Amount", "Inv. Discount Amount");
        SalesHeader.Amount := TempSalesLine."Line Amount" - TempSalesLine."Inv. Discount Amount";
        TempSalesTaxAmountLine.Reset();
        TempSalesTaxAmountLine.DeleteAll();
        Clear(TaxArea);
        Clear(TaxAreaLine);
        Clear(TaxDetail);
        Clear(TaxJurisdiction);
        TaxOnTaxCalculated := false;
        CalculationOrderViolation := false;
        TempSalesLine.SetFilter("Tax Area Code", '<>%1', '');
        TempSalesLine.SetFilter("Tax Group Code", '<>%1', '');
        TempSalesLine.SetRange("Tax Liable", true);
        if TempSalesLine.FindSet() then
            repeat
                AccumulateSalesDocumentLine(TempSalesTaxAmountLine, TempSalesLine, SalesHeader, DocumentTaxCountry, DocumentExchangeFactor);
            until TempSalesLine.Next() = 0;

        LoadDocumentTaxDifferences(TempDocumentTaxAmountDifference, "Sales Tax Document Area"::Sales, SalesHeader."Document Type".AsInteger(), SalesHeader."No.");
        if DeferExcise then begin
            TempDocumentTaxAmountDifference.SetRange("Tax Type", TempDocumentTaxAmountDifference."Tax Type"::"Excise Tax");
            TempDocumentTaxAmountDifference.DeleteAll();
            TempDocumentTaxAmountDifference.Reset();
        end;
        if QuantityContext then
            RemoveUnappliedDocumentTaxDifferences(TempDocumentTaxAmountDifference, TempSalesTaxAmountLine);
        CalculateDocumentTax(
            TempSalesTaxAmountLine, TempDocumentTaxAmountDifference, SalesHeader."Posting Date",
            DocumentCurrency."Amount Rounding Precision", DocumentExchangeFactor);
        CheckDocumentTaxDifferenceBases(TempSalesTaxAmountLine, TempDocumentTaxAmountDifference);
        TempSalesLine.Reset();
        TempSalesLine.SetSalesHeader(SalesHeader);
        TempSalesLine.SetRange("Tax Liable", true);
        DocumentTaxRounding := 0;
        AllocateSalesDocumentTax(
            TempSalesTaxAmountLine, TempSalesLine, SalesHeader, DocumentTaxCountry, DocumentTaxCountry = DocumentTaxCountry::CA,
            DocumentExchangeFactor, DocumentCurrency."Amount Rounding Precision", DocumentTaxRounding);

        // Exempt lines must not contribute to taxable thresholds or consume tax rounding remainders.
        TempSalesLine.SetRange("Tax Liable", false);
        if not TempSalesLine.IsEmpty() then begin
            DocumentTaxRounding := 0;
            AllocateSalesDocumentTax(
                TempUntaxedSalesTaxAmountLine, TempSalesLine, SalesHeader, DocumentTaxCountry, DocumentTaxCountry = DocumentTaxCountry::CA,
                DocumentExchangeFactor, DocumentCurrency."Amount Rounding Precision", DocumentTaxRounding);
        end;
        TempSalesLine.Reset();
        if TempSalesLine.FindSet() then
            repeat
                SalesLine.Get(TempSalesLine."Document Type", TempSalesLine."Document No.", TempSalesLine."Line No.");
                UpdateDeferralSchedule := false;
                if not SalesLine.IsTemporary() and (SalesLine."Deferral Code" <> '') then
                    UpdateDeferralSchedule := SalesLine.GetDeferralAmount() <> TempSalesLine.GetDeferralAmount();
                SalesLine.TransferFields(TempSalesLine, false);
                if UpdateDeferralSchedule then
                    SalesLine.UpdateDeferralAmounts();
                SalesLine.Modify();
            until TempSalesLine.Next() = 0;
        SalesLine.Copy(SavedSalesLine);
        if TempSalesLine.Get(SalesLine."Document Type", SalesLine."Document No.", SalesLine."Line No.") then
            SalesLine.Get(TempSalesLine."Document Type", TempSalesLine."Document No.", TempSalesLine."Line No.");
        exit(true);
    end;

    procedure CalculatePurchaseDocumentTax(
        var PurchaseHeader: Record "Purchase Header"; var PurchaseLine: Record "Purchase Line";
        var TempSalesTaxAmountLine: Record "Sales Tax Amount Line" temporary): Boolean
    begin
        exit(CalculatePurchaseDocumentTax(PurchaseHeader, PurchaseLine, TempSalesTaxAmountLine, false));
    end;

    internal procedure CalculatePurchaseDocumentTax(
        var PurchaseHeader: Record "Purchase Header"; var PurchaseLine: Record "Purchase Line";
        var TempSalesTaxAmountLine: Record "Sales Tax Amount Line" temporary; QuantityContext: Boolean): Boolean
    begin
        exit(CalculatePurchaseDocumentTax(PurchaseHeader, PurchaseLine, TempSalesTaxAmountLine, QuantityContext, false));
    end;

    internal procedure CalculatePurchaseDocumentTax(
        var PurchaseHeader: Record "Purchase Header"; var PurchaseLine: Record "Purchase Line";
        var TempSalesTaxAmountLine: Record "Sales Tax Amount Line" temporary; QuantityContext: Boolean; DeferExcise: Boolean): Boolean
    var
        HeaderTaxArea: Record "Tax Area";
        DocumentCurrency: Record Currency;
        SavedPurchaseLine: Record "Purchase Line";
        TempPurchaseLine: Record "Purchase Line" temporary;
        TempDocumentTaxAmountDifference: Record "Sales Tax Amount Difference" temporary;
        TempUntaxedSalesTaxAmountLine: Record "Sales Tax Amount Line" temporary;
        CorrectionTax: Codeunit "Sales Tax Correction Mgt.";
        DocumentTaxCountry: Enum "Sales Tax Country";
        DocumentExchangeFactor: Decimal;
        DocumentTaxRounding: Decimal;
        UpdateDeferralSchedule: Boolean;
    begin
        if CorrectionTax.CalculatePurchase(PurchaseHeader, PurchaseLine, TempSalesTaxAmountLine) then
            exit(true);
        if not QuantityContext then
            if CorrectionTax.CalculateReplacementPurchase(PurchaseHeader, PurchaseLine, TempSalesTaxAmountLine) then
                exit(true);
        if PurchaseHeader."Tax Area Code" = '' then
            exit(false);
        HeaderTaxArea.Get(PurchaseHeader."Tax Area Code");
        if not HeaderTaxArea.IsDocumentTaxModeConfigurable() then
            exit(false);
        if HeaderTaxArea.GetSalesTaxCalculationMode() = "Sales Tax Calculation Mode"::Legacy then
            exit(false);

        PurchaseHeader.TestField("Prices Including VAT", false);
        PurchaseHeader.TestField("VAT Base Discount %", 0);
        DocumentTaxCountry := HeaderTaxArea.GetDocumentTaxCountry();
        if PurchaseHeader."Currency Code" = '' then
            DocumentCurrency.InitRoundingPrecision()
        else begin
            DocumentCurrency.Get(PurchaseHeader."Currency Code");
            DocumentCurrency.TestField("Amount Rounding Precision");
            PurchaseHeader.TestField("Currency Factor");
        end;
        if PurchaseHeader."Currency Factor" = 0 then
            DocumentExchangeFactor := 1
        else
            DocumentExchangeFactor := PurchaseHeader."Currency Factor";

        SavedPurchaseLine.Copy(PurchaseLine);
        PurchaseLine.SetRange("Document Type", PurchaseHeader."Document Type");
        PurchaseLine.SetRange("Document No.", PurchaseHeader."No.");
        if PurchaseLine.FindSet() then
            repeat
                if PurchaseLine.Type <> PurchaseLine.Type::" " then begin
                    PurchaseLine.TestField("VAT Calculation Type", PurchaseLine."VAT Calculation Type"::"Sales Tax");
                    CheckDocumentTaxArea(PurchaseLine."Tax Area Code", PurchaseLine."Tax Group Code", HeaderTaxArea);
                    TempPurchaseLine := PurchaseLine;
                    TempPurchaseLine.Amount := TempPurchaseLine."Line Amount" - TempPurchaseLine."Inv. Discount Amount";
                    TempPurchaseLine."VAT Base Amount" := TempPurchaseLine.Amount;
                    TempPurchaseLine."Amount Including VAT" := TempPurchaseLine.Amount;
                    TempPurchaseLine."VAT %" := 0;
                    TempPurchaseLine."Tax To Be Expensed" := 0;
                    TempPurchaseLine.Insert();
                end;
            until PurchaseLine.Next() = 0;
        PurchaseLine.Copy(SavedPurchaseLine);
        if TempPurchaseLine.IsEmpty() then
            exit(false);

        TempPurchaseLine.CalcSums("Line Amount", "Inv. Discount Amount");
        PurchaseHeader.Amount := TempPurchaseLine."Line Amount" - TempPurchaseLine."Inv. Discount Amount";
        TempSalesTaxAmountLine.Reset();
        TempSalesTaxAmountLine.DeleteAll();
        Clear(TaxArea);
        Clear(TaxAreaLine);
        Clear(TaxDetail);
        Clear(TaxJurisdiction);
        TaxOnTaxCalculated := false;
        CalculationOrderViolation := false;
        TempPurchaseLine.SetFilter("Tax Area Code", '<>%1', '');
        TempPurchaseLine.SetFilter("Tax Group Code", '<>%1', '');
        TempPurchaseLine.SetRange("Tax Liable", true);
        if TempPurchaseLine.FindSet() then
            repeat
                AccumulatePurchaseDocumentLine(TempSalesTaxAmountLine, TempPurchaseLine, PurchaseHeader, DocumentTaxCountry, DocumentExchangeFactor);
            until TempPurchaseLine.Next() = 0;

        LoadDocumentTaxDifferences(TempDocumentTaxAmountDifference, "Sales Tax Document Area"::Purchase, PurchaseHeader."Document Type".AsInteger(), PurchaseHeader."No.");
        if DeferExcise then begin
            TempDocumentTaxAmountDifference.SetRange("Tax Type", TempDocumentTaxAmountDifference."Tax Type"::"Excise Tax");
            TempDocumentTaxAmountDifference.DeleteAll();
            TempDocumentTaxAmountDifference.Reset();
        end;
        if QuantityContext then
            RemoveUnappliedDocumentTaxDifferences(TempDocumentTaxAmountDifference, TempSalesTaxAmountLine);
        CalculateDocumentTax(
            TempSalesTaxAmountLine, TempDocumentTaxAmountDifference, PurchaseHeader."Posting Date",
            DocumentCurrency."Amount Rounding Precision", DocumentExchangeFactor);
        CheckDocumentTaxDifferenceBases(TempSalesTaxAmountLine, TempDocumentTaxAmountDifference);
        TempPurchaseLine.Reset();
        TempPurchaseLine.SetRange("Tax Liable", true);
        DocumentTaxRounding := 0;
        AllocatePurchaseDocumentTax(
            TempSalesTaxAmountLine, TempPurchaseLine, PurchaseHeader, DocumentTaxCountry, DocumentTaxCountry = DocumentTaxCountry::CA,
            DocumentExchangeFactor, DocumentCurrency."Amount Rounding Precision", DocumentTaxRounding);

        TempPurchaseLine.SetRange("Tax Liable", false);
        if not TempPurchaseLine.IsEmpty() then begin
            DocumentTaxRounding := 0;
            AllocatePurchaseDocumentTax(
                TempUntaxedSalesTaxAmountLine, TempPurchaseLine, PurchaseHeader, DocumentTaxCountry, DocumentTaxCountry = DocumentTaxCountry::CA,
                DocumentExchangeFactor, DocumentCurrency."Amount Rounding Precision", DocumentTaxRounding);
        end;
        TempPurchaseLine.Reset();
        // The legacy allocator does not persist its final balance update for zero-amount lines.
        TempPurchaseLine.SetRange(Amount, 0);
        if TempPurchaseLine.FindSet() then
            repeat
                TempPurchaseLine."Amount Including VAT" := Round(TempPurchaseLine."Amount Including VAT", DocumentCurrency."Amount Rounding Precision");
                if TempPurchaseLine.Quantity = 0 then
                    TempPurchaseLine.Validate("Outstanding Amount", TempPurchaseLine."Amount Including VAT")
                else
                    TempPurchaseLine.Validate(
                        "Outstanding Amount",
                        Round(
                            TempPurchaseLine."Amount Including VAT" * TempPurchaseLine."Outstanding Quantity" / TempPurchaseLine.Quantity,
                            DocumentCurrency."Amount Rounding Precision"));
                TempPurchaseLine.Modify();
            until TempPurchaseLine.Next() = 0;
        TempPurchaseLine.Reset();
        if TempPurchaseLine.FindSet() then
            repeat
                PurchaseLine.Get(TempPurchaseLine."Document Type", TempPurchaseLine."Document No.", TempPurchaseLine."Line No.");
                UpdateDeferralSchedule := false;
                if not PurchaseLine.IsTemporary() and (PurchaseLine."Deferral Code" <> '') then
                    UpdateDeferralSchedule := PurchaseLine.GetDeferralAmount() <> TempPurchaseLine.GetDeferralAmount();
                PurchaseLine.TransferFields(TempPurchaseLine, false);
                if UpdateDeferralSchedule then
                    PurchaseLine.UpdateDeferralAmounts();
                PurchaseLine.Modify();
            until TempPurchaseLine.Next() = 0;
        PurchaseLine.Copy(SavedPurchaseLine);
        if TempPurchaseLine.Get(PurchaseLine."Document Type", PurchaseLine."Document No.", PurchaseLine."Line No.") then
            PurchaseLine.Get(TempPurchaseLine."Document Type", TempPurchaseLine."Document No.", TempPurchaseLine."Line No.");
        exit(true);
    end;

    internal procedure RemoveUnappliedDocumentTaxDifferences(
        var TempTaxAmountDifference: Record "Sales Tax Amount Difference" temporary;
        var TempSalesTaxAmountLine: Record "Sales Tax Amount Line" temporary)
    begin
        TempTaxAmountDifference.Reset();
        if TempTaxAmountDifference.FindSet() then
            repeat
                TempSalesTaxAmountLine.Reset();
                TempSalesTaxAmountLine.SetRange("Tax Area Code for Key", TempTaxAmountDifference."Tax Area Code");
                TempSalesTaxAmountLine.SetRange("Tax Jurisdiction Code", TempTaxAmountDifference."Tax Jurisdiction Code");
                TempSalesTaxAmountLine.SetRange("Tax Group Code", TempTaxAmountDifference."Tax Group Code");
                TempSalesTaxAmountLine.SetRange("Expense/Capitalize", TempTaxAmountDifference."Expense/Capitalize");
                TempSalesTaxAmountLine.SetRange("Tax Type", TempTaxAmountDifference."Tax Type");
                TempSalesTaxAmountLine.SetRange("Use Tax", TempTaxAmountDifference."Use Tax");
                TempSalesTaxAmountLine.SetRange(Positive, TempTaxAmountDifference.Positive);
                if TempTaxAmountDifference."Tax Type" <> TempTaxAmountDifference."Tax Type"::"Excise Tax" then
                    TempSalesTaxAmountLine.SetFilter("Tax Base Amount", '<>%1', 0);
                if TempSalesTaxAmountLine.IsEmpty() then
                    TempTaxAmountDifference.Delete();
            until TempTaxAmountDifference.Next() = 0;
        TempSalesTaxAmountLine.Reset();
        TempTaxAmountDifference.Reset();
    end;

    internal procedure CheckDocumentTaxDifferenceBases(
        var TempSalesTaxAmountLine: Record "Sales Tax Amount Line" temporary;
        var TempTaxAmountDifference: Record "Sales Tax Amount Difference" temporary)
    begin
        TempTaxAmountDifference.Reset();
        TempTaxAmountDifference.SetFilter("Tax Difference", '<>%1', 0);
        TempTaxAmountDifference.SetFilter("Tax Type", '<>%1', TempTaxAmountDifference."Tax Type"::"Excise Tax");
        if TempTaxAmountDifference.FindSet() then
            repeat
                TempSalesTaxAmountLine.Reset();
                TempSalesTaxAmountLine.SetRange("Tax Area Code for Key", TempTaxAmountDifference."Tax Area Code");
                TempSalesTaxAmountLine.SetRange("Tax Jurisdiction Code", TempTaxAmountDifference."Tax Jurisdiction Code");
                TempSalesTaxAmountLine.SetRange("Tax Group Code", TempTaxAmountDifference."Tax Group Code");
                TempSalesTaxAmountLine.SetRange("Expense/Capitalize", TempTaxAmountDifference."Expense/Capitalize");
                TempSalesTaxAmountLine.SetRange("Tax Type", TempTaxAmountDifference."Tax Type");
                TempSalesTaxAmountLine.SetRange("Use Tax", TempTaxAmountDifference."Use Tax");
                TempSalesTaxAmountLine.SetRange(Positive, TempTaxAmountDifference.Positive);
                TempSalesTaxAmountLine.SetFilter("Tax Base Amount", '<>%1', 0);
                if TempSalesTaxAmountLine.IsEmpty() then
                    Error(TaxDifferenceWithoutBaseErr, TempTaxAmountDifference."Tax Jurisdiction Code");
            until TempTaxAmountDifference.Next() = 0;
        TempTaxAmountDifference.Reset();
        TempSalesTaxAmountLine.Reset();
    end;

    internal procedure CheckDocumentTaxArea(TaxAreaCode: Code[20]; TaxGroupCode: Code[20]; DocumentTaxArea: Record "Tax Area")
    var
        LineTaxArea: Record "Tax Area";
        LineTaxAreaLine: Record "Tax Area Line";
    begin
        if (TaxAreaCode = '') or (TaxGroupCode = '') then
            exit;
        LineTaxArea.Get(TaxAreaCode);
        if LineTaxArea.GetSalesTaxCalculationMode() <> DocumentTaxArea.GetSalesTaxCalculationMode() then
            Error(MixedDocumentTaxModeErr, LineTaxArea.Code, DocumentTaxArea.Code);
        LineTaxAreaLine.SetRange("Tax Area", LineTaxArea.Code);
        if LineTaxAreaLine.IsEmpty() then
            Error(TaxAreaWithoutJurisdictionsErr, LineTaxArea.Code);
    end;

    internal procedure LoadDocumentTaxDifferences(
        var TempTaxAmountDifference: Record "Sales Tax Amount Difference" temporary;
        DocumentProductArea: Enum "Sales Tax Document Area"; DocumentType: Integer; DocumentNo: Code[20])
    var
        DocumentTaxAmountDifference: Record "Sales Tax Amount Difference";
    begin
        TempTaxAmountDifference.Reset();
        TempTaxAmountDifference.DeleteAll();
        DocumentTaxAmountDifference.SetRange("Document Product Area", DocumentProductArea);
        DocumentTaxAmountDifference.SetRange("Document Type", DocumentType);
        DocumentTaxAmountDifference.SetRange("Document No.", DocumentNo);
        if DocumentTaxAmountDifference.FindSet() then
            repeat
                TempTaxAmountDifference := DocumentTaxAmountDifference;
                TempTaxAmountDifference.Insert();
            until DocumentTaxAmountDifference.Next() = 0;
    end;

    procedure InitializeExternalTaxEngine()
    begin
        ExternalTaxEngine := "External Tax Engine"::Default;
        ExternalTaxEngineInitialized := true;
        OnAfterInitializeExternalTaxEngine(ExternalTaxEngine);
    end;

    procedure CallExternalTaxEngineForDoc(DocTable: Integer; DocType: Option Quote,"Order",Invoice,"Credit Memo","Blanket Order","Return Order"; DocNo: Code[20]) STETransactionID: Text[20]
    begin
        if not ExternalTaxEngineInitialized then
            InitializeExternalTaxEngine();
        STETransactionID := ExternalTaxEngine.CallExternalTaxEngineForDoc(DocTable, DocType, DocNo);
    end;

    procedure CallExternalTaxEngineForJnl(var GenJnlLine: Record "Gen. Journal Line"; CalculationType: Option Normal,Reverse,Expense): Decimal
    begin
        if not ExternalTaxEngineInitialized then
            InitializeExternalTaxEngine();
        exit(ExternalTaxEngine.CallExternalTaxEngineForJnl(GenJnlLine, CalculationType));
    end;

    procedure CallExternalTaxEngineForSales(var SalesHeader2: Record "Sales Header"; UpdateRecIfChanged: Boolean) STETransactionIDChanged: Boolean
    var
        OldTransactionID: Text[20];
    begin
        OldTransactionID := SalesHeader2."STE Transaction ID";
        SalesHeader2."STE Transaction ID" := CallExternalTaxEngineForDoc(DATABASE::"Sales Header", SalesHeader2."Document Type".AsInteger(), SalesHeader2."No.");
        STETransactionIDChanged := (SalesHeader2."STE Transaction ID" <> OldTransactionID);
        if STETransactionIDChanged and UpdateRecIfChanged then
            SalesHeader2.Modify();
    end;

    procedure CallExternalTaxEngineForPurch(var PurchHeader2: Record "Purchase Header"; UpdateRecIfChanged: Boolean) STETransactionIDChanged: Boolean
    var
        OldTransactionID: Text[20];
    begin
        OldTransactionID := PurchHeader2."STE Transaction ID";
        PurchHeader2."STE Transaction ID" := CallExternalTaxEngineForDoc(DATABASE::"Purchase Header", PurchHeader2."Document Type".AsInteger(), PurchHeader2."No.");
        STETransactionIDChanged := (PurchHeader2."STE Transaction ID" <> OldTransactionID);
        if STETransactionIDChanged and UpdateRecIfChanged then
            PurchHeader2.Modify();
    end;

    procedure FinalizeExternalTaxCalcForDoc(DocTable: Integer; DocNo: Code[20])
    begin
        if not ExternalTaxEngineInitialized then
            InitializeExternalTaxEngine();
        ExternalTaxEngine.FinalizeExternalTaxCalcForDoc(DocTable, DocNo);
    end;

    procedure FinalizeExternalTaxCalcForJnl(var GLEntry: Record "G/L Entry")
    begin
        if not ExternalTaxEngineInitialized then
            InitializeExternalTaxEngine();
        ExternalTaxEngine.FinalizeExternalTaxCalcForJnl(GLEntry);
    end;

    /// <summary>
    /// Calculates total sales tax amount for a transaction based on tax area and group codes.
    /// Handles multiple jurisdictions, tax-on-tax scenarios, and currency conversion.
    /// </summary>
    /// <param name="TaxAreaCode">Tax area code determining applicable jurisdictions</param>
    /// <param name="TaxGroupCode">Tax group code for item classification</param>
    /// <param name="TaxLiable">Whether the transaction is subject to tax</param>
    /// <param name="Date">Transaction date for tax rate lookup</param>
    /// <param name="Amount">Transaction amount for tax calculation</param>
    /// <param name="Quantity">Transaction quantity for quantity-based taxes</param>
    /// <param name="ExchangeRate">Currency exchange rate for foreign transactions</param>
    /// <returns>Total calculated tax amount</returns>
    procedure CalculateTax(TaxAreaCode: Code[20]; TaxGroupCode: Code[20]; TaxLiable: Boolean; Date: Date; Amount: Decimal; Quantity: Decimal; ExchangeRate: Decimal) TaxAmount: Decimal
    var
        TaxBaseAmount: Decimal;
        IsHandled: Boolean;
    begin
        TaxAmount := 0;
        IsHandled := false;
        OnBeforeCalculateTaxProcedure(TaxAreaCode, TaxGroupCode, TaxLiable, Date, Amount, Quantity, ExchangeRate, TaxAmount, IsHandled);
        if IsHandled then
            exit;

        if not TaxLiable or (TaxAreaCode = '') or (TaxGroupCode = '') or
           ((Amount = 0) and (Quantity = 0))
        then
            exit;

        if ExchangeRate = 0 then
            ExchangeFactor := 1
        else
            ExchangeFactor := ExchangeRate;

        Amount := Amount / ExchangeFactor;

        TaxAreaLine.SetCurrentKey("Tax Area", "Calculation Order");
        TaxAreaLine.SetRange("Tax Area", TaxAreaCode);
        if TaxAreaLine.Find('+') then begin
            LastCalculationOrder := TaxAreaLine."Calculation Order" + 1;
            TaxOnTaxCalculated := false;
            CalculationOrderViolation := false;
            repeat
                if TaxAreaLine."Calculation Order" >= LastCalculationOrder then
                    CalculationOrderViolation := true
                else
                    LastCalculationOrder := TaxAreaLine."Calculation Order";
                TaxDetail.SetTaxCalculationFilters(TaxAreaLine."Tax Jurisdiction Code", TaxGroupCode, Date);
                TaxDetail.SetRange("Tax Type", TaxDetail."Tax Type"::"Sales Tax");
                if TaxDetail.FindLast() then begin
                    TaxOnTaxCalculated := TaxOnTaxCalculated or TaxDetail."Calculate Tax on Tax";
                    if TaxDetail."Calculate Tax on Tax" then
                        TaxBaseAmount := Amount + TaxAmount
                    else
                        TaxBaseAmount := Amount;
                    TaxAmount := TaxAmount + TaxDetail.CalculateTaxAmount(TaxBaseAmount, Quantity);
                end;
                TaxDetail.SetRange("Tax Type", TaxDetail."Tax Type"::"Excise Tax");
                if TaxDetail.FindLast() then
                    TaxAmount := TaxAmount + TaxDetail.CalculateTaxAmount(Amount, Quantity);
            until TaxAreaLine.Next(-1) = 0;
            TaxAmount := TaxAmount * ExchangeFactor;

            if TaxOnTaxCalculated and CalculationOrderViolation then
                Error(
                  Text000,
                  TaxAreaLine.FieldCaption("Calculation Order"), TaxArea.TableCaption(), TaxAreaLine."Tax Area",
                  TaxDetail.FieldCaption("Calculate Tax on Tax"), CalculationOrderViolation);
        end;
    end;

    /// <summary>
    /// Reverse calculates the net amount from a total amount including tax.
    /// Determines the base amount when given an amount that includes sales tax.
    /// </summary>
    /// <param name="TaxAreaCode">Tax area code for jurisdiction determination</param>
    /// <param name="TaxGroupCode">Tax group code for item classification</param>
    /// <param name="TaxLiable">Whether the transaction is subject to tax</param>
    /// <param name="Date">Transaction date for tax rate lookup</param>
    /// <param name="TotalAmount">Total amount including tax</param>
    /// <param name="Quantity">Transaction quantity for quantity-based taxes</param>
    /// <param name="ExchangeRate">Currency exchange rate for foreign transactions</param>
    /// <returns>Net amount excluding tax</returns>
    procedure ReverseCalculateTax(TaxAreaCode: Code[20]; TaxGroupCode: Code[20]; TaxLiable: Boolean; Date: Date; TotalAmount: Decimal; Quantity: Decimal; ExchangeRate: Decimal) Amount: Decimal
    var
        Inclination: array[10] of Decimal;
        Constant: array[10] of Decimal;
        MaxRangeAmount: array[10] of Decimal;
        MaxTaxAmount: Decimal;
        i: Integer;
        j: Integer;
        Steps: Integer;
        InclinationLess: Decimal;
        InclinationHigher: Decimal;
        ConstantHigher: Decimal;
        SplitAmount: Decimal;
        Inserted: Boolean;
        Found: Boolean;
    begin
        Amount := TotalAmount;

        if not TaxLiable or (TaxAreaCode = '') or (TaxGroupCode = '') or
           ((Amount = 0) and (Quantity = 0))
        then
            exit;

        if ExchangeRate = 0 then
            ExchangeFactor := 1
        else
            ExchangeFactor := ExchangeRate;

        TotalAmount := TotalAmount / ExchangeFactor;

        TaxAreaLine.SetCurrentKey("Tax Area", "Calculation Order");
        TaxAreaLine.SetRange("Tax Area", TaxAreaCode);
        Steps := 1;
        Clear(Inclination);
        Clear(Constant);
        Clear(MaxRangeAmount);
        if TaxAreaLine.Find('+') then begin
            LastCalculationOrder := TaxAreaLine."Calculation Order" + 1;
            TaxOnTaxCalculated := false;
            CalculationOrderViolation := false;
            repeat
                if TaxAreaLine."Calculation Order" >= LastCalculationOrder then
                    CalculationOrderViolation := true
                else
                    LastCalculationOrder := TaxAreaLine."Calculation Order";
                TaxDetail.SetTaxCalculationFilters(TaxAreaLine."Tax Jurisdiction Code", TaxGroupCode, Date);
                TaxDetail.SetRange("Tax Type", TaxDetail."Tax Type"::"Sales Tax");
                if TaxDetail.FindLast() then begin
                    TaxOnTaxCalculated := TaxOnTaxCalculated or TaxDetail."Calculate Tax on Tax";
                    InclinationLess := TaxDetail."Tax Below Maximum" / 100;
                    InclinationHigher := TaxDetail."Tax Above Maximum" / 100;

                    if TaxDetail."Maximum Amount/Qty." = 0 then
                        for i := 1 to Steps do
                            if TaxDetail."Calculate Tax on Tax" then begin
                                Inclination[i] := Inclination[i] + (1 + Inclination[i]) * InclinationLess;
                                Constant[i] := (1 + InclinationLess) * Constant[i];
                            end else
                                Inclination[i] := Inclination[i] + InclinationLess
                    else begin
                        if TaxDetail."Calculate Tax on Tax" then begin
                            ConstantHigher :=
                              (TaxDetail."Tax Below Maximum" - TaxDetail."Tax Above Maximum") / 100 *
                              TaxDetail."Maximum Amount/Qty.";
                            i := 1;
                            Found := false;
                            while i < Steps do begin
                                MaxTaxAmount := (1 + Inclination[i]) * MaxRangeAmount[i] + Constant[i];
                                if Abs(TaxDetail."Maximum Amount/Qty.") < MaxTaxAmount then begin
                                    SplitAmount :=
                                      (Abs(TaxDetail."Maximum Amount/Qty.") / TaxDetail."Maximum Amount/Qty.") *
                                      ((Abs(TaxDetail."Maximum Amount/Qty.") - Constant[i]) / (1 + Inclination[i]));
                                    i := Steps;
                                    Found := true;
                                end;
                                i := i + 1;
                            end;
                            if not Found then
                                SplitAmount :=
                                  (Abs(TaxDetail."Maximum Amount/Qty.") / TaxDetail."Maximum Amount/Qty.") *
                                  (Abs(TaxDetail."Maximum Amount/Qty.") - Constant[Steps]) / (1 + Inclination[Steps]);
                        end else begin
                            ConstantHigher :=
                              (TaxDetail."Tax Below Maximum" - TaxDetail."Tax Above Maximum") / 100 *
                              TaxDetail."Maximum Amount/Qty.";
                            SplitAmount := TaxDetail."Maximum Amount/Qty.";
                        end;
                        i := 1;
                        Inserted := false;
                        while i <= Steps do begin
                            case true of
                                (MaxRangeAmount[i] < SplitAmount) and (MaxRangeAmount[i] > 0):
                                    if TaxDetail."Calculate Tax on Tax" then begin
                                        Inclination[i] := Inclination[i] + (1 + Inclination[i]) * InclinationLess;
                                        Constant[i] := (1 + InclinationLess) * Constant[i];
                                    end else
                                        Inclination[i] := Inclination[i] + InclinationLess;
                                MaxRangeAmount[i] = SplitAmount:
                                    begin
                                        if TaxDetail."Calculate Tax on Tax" then begin
                                            Inclination[i] := Inclination[i] + (1 + Inclination[i]) * InclinationLess;
                                            Constant[i] := (1 + InclinationLess) * Constant[i];
                                        end else
                                            Inclination[i] := Inclination[i] + InclinationLess;
                                        Inserted := true;
                                    end;
                                (MaxRangeAmount[i] > SplitAmount) or (MaxRangeAmount[i] = 0):
                                    if Inserted then begin
                                        if TaxDetail."Calculate Tax on Tax" then begin
                                            Inclination[i] := Inclination[i] + (1 + Inclination[i]) * InclinationHigher;
                                            Constant[i] := (1 + InclinationHigher) * Constant[i];
                                        end else
                                            Inclination[i] := Inclination[i] + InclinationHigher;
                                        Constant[i] := Constant[i] + ConstantHigher;
                                    end else begin
                                        Steps := Steps + 1;
                                        for j := Steps downto i + 1 do begin
                                            Inclination[j] := Inclination[j - 1];
                                            Constant[j] := Constant[j - 1];
                                            MaxRangeAmount[j] := MaxRangeAmount[j - 1];
                                        end;
                                        if TaxDetail."Calculate Tax on Tax" then begin
                                            Inclination[i] := Inclination[i] + (1 + Inclination[i]) * InclinationLess;
                                            Constant[i] := (1 + InclinationLess) * Constant[i];
                                        end else
                                            Inclination[i] := Inclination[i] + InclinationLess;
                                        MaxRangeAmount[i] := SplitAmount;
                                        Inserted := true;
                                    end;
                            end;
                            i := i + 1;
                        end;
                    end;
                end;
                TaxDetail.SetRange("Tax Type", TaxDetail."Tax Type"::"Excise Tax");
                if TaxDetail.FindLast() then begin
                    ConstantHigher := TaxDetail.CalculateTaxAmount(Amount, Quantity);
                    ConstantHigher := Abs(ConstantHigher);

                    for i := 1 to Steps do
                        Constant[i] := Constant[i] + ConstantHigher;
                end;
            until TaxAreaLine.Next(-1) = 0;

            if TaxOnTaxCalculated and CalculationOrderViolation then
                Error(
                  Text000,
                  TaxAreaLine.FieldCaption("Calculation Order"), TaxArea.TableCaption(), TaxAreaLine."Tax Area",
                  TaxDetail.FieldCaption("Calculate Tax on Tax"), CalculationOrderViolation);
        end;

        i := 1;
        Found := false;
        while i < Steps do begin
            MaxTaxAmount := (1 + Inclination[i]) * MaxRangeAmount[i] + Constant[i];
            if Abs(TotalAmount) < MaxTaxAmount then begin
                if TotalAmount = 0 then
                    Amount := 0
                else
                    Amount :=
                      (Abs(TotalAmount) / TotalAmount) *
                      ((Abs(TotalAmount) - Constant[i]) / (1 + Inclination[i]));
                i := Steps;
                Found := true;
            end;
            i := i + 1;
        end;

        if not Found then
            if TotalAmount = 0 then
                Amount := 0
            else
                Amount :=
                  (Abs(TotalAmount) / TotalAmount) *
                  (Abs(TotalAmount) - Constant[Steps]) / (1 + Inclination[Steps]);

        Amount := Amount * ExchangeFactor;
    end;

    /// <summary>
    /// Initializes detailed sales tax lines for allocation across multiple tax jurisdictions.
    /// Prepares temporary tax detail records for posting and distribution calculations.
    /// </summary>
    /// <param name="TaxAreaCode">Tax area code determining jurisdictions</param>
    /// <param name="TaxGroupCode">Tax group code for item classification</param>
    /// <param name="TaxLiable">Whether the transaction is subject to tax</param>
    /// <param name="Amount">Transaction amount for tax calculation</param>
    /// <param name="Quantity">Transaction quantity for quantity-based taxes</param>
    /// <param name="Date">Transaction date for tax rate lookup</param>
    /// <param name="DesiredTaxAmount">Target tax amount for reconciliation</param>
    procedure InitSalesTaxLines(TaxAreaCode: Code[20]; TaxGroupCode: Code[20]; TaxLiable: Boolean; Amount: Decimal; Quantity: Decimal; Date: Date; DesiredTaxAmount: Decimal)
    var
        GenJnlLine: Record "Gen. Journal Line";
        MaxAmount: Decimal;
        TaxAmount: Decimal;
        AddedTaxAmount: Decimal;
        TaxBaseAmount: Decimal;
        TotalTaxBaseAmount: Decimal;
        IsHandled: Boolean;
    begin
        IsHandled := false;
        OnBeforeInitSalesTaxLines(TaxAreaCode, TaxGroupCode, TaxLiable, Amount, Quantity, Date, DesiredTaxAmount, TempTaxDetail, IsHandled, Initialised, FirstLine, TotalForAllocation);
        if IsHandled then
            exit;

        TaxAmount := 0;

        Initialised := true;
        FirstLine := true;
        TempTaxDetail.DeleteAll();

        RemainingTaxDetails := 0;

        if (TaxAreaCode = '') or (TaxGroupCode = '') then
            exit;

        TaxAreaLine.SetCurrentKey("Tax Area", "Calculation Order");
        TaxAreaLine.SetRange("Tax Area", TaxAreaCode);
        if TaxAreaLine.Find('+') then begin
            LastCalculationOrder := TaxAreaLine."Calculation Order" + 1;
            TaxOnTaxCalculated := false;
            CalculationOrderViolation := false;
            repeat
                if TaxAreaLine."Calculation Order" >= LastCalculationOrder then
                    CalculationOrderViolation := true
                else
                    LastCalculationOrder := TaxAreaLine."Calculation Order";
                TaxDetail.SetTaxCalculationFilters(TaxAreaLine."Tax Jurisdiction Code", TaxGroupCode, Date);
                TaxDetail.SetRange("Tax Type", TaxDetail."Tax Type"::"Sales Tax");
                if TaxDetail.FindLast() and ((TaxDetail."Tax Below Maximum" <> 0) or (TaxDetail."Tax Above Maximum" <> 0)) then begin
                    TaxOnTaxCalculated := TaxOnTaxCalculated or TaxDetail."Calculate Tax on Tax";
                    if TaxDetail."Calculate Tax on Tax" then
                        TaxBaseAmount := Amount + TaxAmount
                    else
                        TaxBaseAmount := Amount;

                    if TotalLineAmountForTax <> 0 then
                        TotalTaxBaseAmount := TaxBaseAmount * TotalAmountForTax / TotalLineAmountForTax
                    else
                        TotalTaxBaseAmount := TaxBaseAmount;
                    if TaxLiable then begin
                        if (Abs(TotalTaxBaseAmount) <= TaxDetail."Maximum Amount/Qty.") or
                           (TaxDetail."Maximum Amount/Qty." = 0)
                        then
                            AddedTaxAmount := TaxBaseAmount * TaxDetail."Tax Below Maximum" / 100
                        else begin
                            MaxAmount := TaxBaseAmount / Abs(TaxBaseAmount) * TaxDetail."Maximum Amount/Qty.";
                            if TotalAmountForTax = 0 then
                                TotalAmountForTax := 1;
                            AddedTaxAmount :=
                              (((TaxDetail."Tax Below Maximum" - TaxDetail."Tax Above Maximum") * MaxAmount / 100) *
                               TotalLineAmountForTax / TotalAmountForTax) + (TaxBaseAmount * TaxDetail."Tax Above Maximum") / 100;
                        end;
                    end else
                        AddedTaxAmount := 0;
                    TaxAmount := TaxAmount + AddedTaxAmount;
                    TempTaxDetail := TaxDetail;
                    TempTaxDetail."Tax Below Maximum" := AddedTaxAmount;
                    TempTaxDetail."Tax Above Maximum" := TaxBaseAmount;
                    TempTaxDetail.Insert();
                    RemainingTaxDetails := RemainingTaxDetails + 1;
                end;
                TaxDetail.SetRange("Tax Type", TaxDetail."Tax Type"::"Excise Tax");
                if TaxDetail.FindLast() and ((TaxDetail."Tax Below Maximum" <> 0) or (TaxDetail."Tax Above Maximum" <> 0)) then begin
                    if TaxLiable then begin
                        if TaxDetail."Maximum Amount/Qty." = 0 then
                            AddedTaxAmount := Quantity * TaxDetail."Tax Below Maximum"
                        else begin
                            MaxAmount := Quantity / Abs(Quantity) * TaxDetail."Maximum Amount/Qty.";
                            if TotalAmountForTax = 0 then
                                TotalAmountForTax := 1;
                            AddedTaxAmount :=
                              (((TaxDetail."Tax Below Maximum" - TaxDetail."Tax Above Maximum") * MaxAmount / 100) *
                               TotalLineAmountForTax / TotalAmountForTax) + (Quantity * TaxDetail."Tax Above Maximum") / 100
                        end;
                    end else
                        AddedTaxAmount := 0;
                    TaxAmount := TaxAmount + AddedTaxAmount;
                    TempTaxDetail := TaxDetail;
                    TempTaxDetail."Tax Below Maximum" := AddedTaxAmount;
                    TempTaxDetail."Tax Above Maximum" := TaxBaseAmount;
                    TempTaxDetail.Insert();
                    RemainingTaxDetails := RemainingTaxDetails + 1;
                end;
            until TaxAreaLine.Next(-1) = 0;

            TaxAmount := Round(TaxAmount);

            if (TaxAmount <> DesiredTaxAmount) and (Abs(TaxAmount - DesiredTaxAmount) <= 0.01) then
                if TempTaxDetail.Find('-') then begin
                    TempTaxDetail."Tax Below Maximum" :=
                      TempTaxDetail."Tax Below Maximum" - TaxAmount + DesiredTaxAmount;
                    TempTaxDetail.Modify();
                    TaxAmount := DesiredTaxAmount;
                end;

            if TaxOnTaxCalculated and CalculationOrderViolation then
                Error(
                  Text000,
                  TaxAreaLine.FieldCaption("Calculation Order"), TaxArea.TableCaption(), TaxAreaLine."Tax Area",
                  TaxDetail.FieldCaption("Calculate Tax on Tax"), CalculationOrderViolation);
        end;

        if TaxAmount <> DesiredTaxAmount then
            Error(
              Text001 +
              Text004,
              TaxAreaCode, GenJnlLine.FieldCaption("Tax Area Code"),
              TaxGroupCode, GenJnlLine.FieldCaption("Tax Group Code"),
              TaxAmount, DesiredTaxAmount);

        TotalForAllocation := DesiredTaxAmount;
    end;

    /// <summary>
    /// Retrieves the next sales tax line from initialized tax details for posting allocation.
    /// Returns individual tax jurisdiction amounts with proper rounding adjustments.
    /// </summary>
    /// <param name="TaxDetail2">Tax detail record to populate with current line</param>
    /// <param name="ReturnTaxAmount">Calculated tax amount for this jurisdiction</param>
    /// <param name="ReturnTaxBaseAmount">Base amount for tax calculation</param>
    /// <returns>True if a tax line was retrieved, false if no more lines</returns>
    procedure GetSalesTaxLine(var TaxDetail2: Record "Tax Detail"; var ReturnTaxAmount: Decimal; var ReturnTaxBaseAmount: Decimal): Boolean
    var
        TaxAmount: Decimal;
    begin
        ReturnTaxAmount := 0;

        if not Initialised then
            Error(Text003);

        if FirstLine then begin
            if not TempTaxDetail.Find('-') then begin
                Initialised := false;
                exit(false);
            end;
            TotalTaxAmountRounding := 0;
            FirstLine := false;
        end else
            if TempTaxDetail.Next() = 0 then begin
                Initialised := false;
                exit(false);
            end;

        ReturnTaxBaseAmount := Round(TempTaxDetail."Tax Above Maximum");

        TaxAmount := TempTaxDetail."Tax Below Maximum";
        ReturnTaxAmount := Round(TaxAmount + TotalTaxAmountRounding);
        TotalTaxAmountRounding := TaxAmount + TotalTaxAmountRounding - ReturnTaxAmount;

        if RemainingTaxDetails = 0 then
            TaxAmount := TotalForAllocation
        else
            if Abs(TaxAmount) > Abs(TotalForAllocation) then
                TaxAmount := TotalForAllocation;

        TotalForAllocation := TotalForAllocation - TaxAmount;

        TaxDetail2 := TempTaxDetail;

        exit(true);
    end;

    procedure AccumulateSalesDocumentLine(
        var TempSalesTaxAmountLine: Record "Sales Tax Amount Line" temporary; var SalesLine: Record "Sales Line"; SalesHeader: Record "Sales Header";
        TaxCountry: Enum "Sales Tax Country"; ExchangeFactor: Decimal)
    var
        SalesTaxDocumentIntegration: Codeunit "Sales Tax Document Integration";
        DocumentLineEvents: Interface "Sales Tax Document Line Events";
    begin
        if (TaxCountry = TaxCountry::US) and (TaxArea.Code <> SalesLine."Tax Area Code") then
            TaxArea.Get(SalesLine."Tax Area Code");
        DocumentLineEvents := this;
        SalesTaxDocumentIntegration.AccumulateSalesLine(
            TempSalesTaxAmountLine, SalesLine, SalesHeader, TaxCountry, ExchangeFactor, TaxArea, TaxAreaLine, TaxDetail, TaxJurisdiction, DocumentLineEvents);
        OnAfterAddSalesLine(TempSalesTaxAmountLine, SalesLine, SalesHeader, ExchangeFactor);
    end;

    procedure AccumulatePurchaseDocumentLine(
        var TempSalesTaxAmountLine: Record "Sales Tax Amount Line" temporary; PurchLine: Record "Purchase Line"; PurchHeader: Record "Purchase Header";
        TaxCountry: Enum "Sales Tax Country"; ExchangeFactor: Decimal)
    var
        SalesTaxDocumentIntegration: Codeunit "Sales Tax Document Integration";
        DocumentLineEvents: Interface "Sales Tax Document Line Events";
    begin
        if (TaxCountry = TaxCountry::US) and (TaxArea.Code <> PurchLine."Tax Area Code") then
            TaxArea.Get(PurchLine."Tax Area Code");
        DocumentLineEvents := this;
        SalesTaxDocumentIntegration.AccumulatePurchaseLine(
            TempSalesTaxAmountLine, PurchLine, PurchHeader, TaxCountry, ExchangeFactor, TaxArea, TaxAreaLine, TaxJurisdiction, DocumentLineEvents);
        OnAfterAddPurchLine(TempSalesTaxAmountLine, PurchLine, PurchHeader, ExchangeFactor);
    end;

    procedure AllocateSalesDocumentTax(
        var TempSalesTaxAmountLine: Record "Sales Tax Amount Line" temporary; var SalesLine: Record "Sales Line"; SalesHeader: Record "Sales Header";
        TaxCountry: Enum "Sales Tax Country"; RoundByJurisdiction: Boolean; ExchangeFactor: Decimal; AmountRoundingPrecision: Decimal;
        var TotalTaxAmountRounding: Decimal)
    var
        SalesTaxDocumentIntegration: Codeunit "Sales Tax Document Integration";
        DocumentLineEvents: Interface "Sales Tax Document Line Events";
    begin
        DocumentLineEvents := this;
        SalesTaxDocumentIntegration.AllocateSalesLines(
            TempSalesTaxAmountLine, SalesLine, SalesHeader, TaxCountry, RoundByJurisdiction, ExchangeFactor, AmountRoundingPrecision,
            TotalTaxAmountRounding, TaxDetail, TaxAreaLine, DocumentLineEvents);
    end;

    procedure AllocatePurchaseDocumentTax(
        var TempSalesTaxAmountLine: Record "Sales Tax Amount Line" temporary; var PurchLine: Record "Purchase Line"; PurchHeader: Record "Purchase Header";
        TaxCountry: Enum "Sales Tax Country"; RoundByJurisdiction: Boolean; ExchangeFactor: Decimal; AmountRoundingPrecision: Decimal;
        var TotalTaxAmountRounding: Decimal)
    var
        SalesTaxDocumentIntegration: Codeunit "Sales Tax Document Integration";
        DocumentLineEvents: Interface "Sales Tax Document Line Events";
    begin
        DocumentLineEvents := this;
        SalesTaxDocumentIntegration.AllocatePurchaseLines(
            TempSalesTaxAmountLine, PurchLine, PurchHeader, TaxCountry, RoundByJurisdiction, ExchangeFactor, AmountRoundingPrecision,
            TotalTaxAmountRounding, TaxAreaLine, DocumentLineEvents);
    end;

    procedure SalesTaxFiltersSet(var TempSalesTaxAmountLine: Record "Sales Tax Amount Line" temporary)
    begin
        OnAddSalesLineOnAfterTempSalesTaxAmountLineSetFilters(TempSalesTaxAmountLine);
    end;

    procedure SalesTaxJurisdictionSet(var TempSalesTaxAmountLine: Record "Sales Tax Amount Line" temporary; SalesLine: Record "Sales Line"; TaxAreaLine: Record "Tax Area Line")
    begin
        OnAddSalesLineOnAfterSetSalesTaxAmountLineFilter(TempSalesTaxAmountLine, SalesLine, TaxAreaLine);
    end;

    procedure BeforeInsertSalesTaxLine(var TempSalesTaxLine: Record "Sales Tax Amount Line" temporary; var SalesLine: Record "Sales Line")
    begin
        OnAddSalesLineOnBeforeTempSalesTaxAmountLineInsert(TempSalesTaxLine, SalesLine);
    end;

    procedure BeforeModifySalesTaxLine(var TempSalesTaxAmountLine: Record "Sales Tax Amount Line" temporary; SalesLine: Record "Sales Line")
    begin
        OnAddSalesLineOnBeforeModifySalesTaxAmountLine(TempSalesTaxAmountLine, SalesLine);
    end;

    procedure PurchaseTaxFiltersSet(var TempSalesTaxAmountLine: Record "Sales Tax Amount Line" temporary)
    begin
        OnAddPurchLineOnAfterTempSalesTaxAmountLineSetFilters(TempSalesTaxAmountLine);
    end;

    procedure SalesLineFiltersSet(var SalesLine: Record "Sales Line"; var TempSalesTaxAmountLine: Record "Sales Tax Amount Line" temporary)
    begin
        OnDistTaxOverSalesLinesOnAfterSetSalesLineFilters(SalesLine, TempSalesTaxAmountLine);
    end;

    procedure SalesTaxLineAmountSet(var TempSalesTaxLine: Record "Sales Tax Amount Line" temporary; SalesLine: Record "Sales Line"; SalesHeader: Record "Sales Header"; var Amount: Decimal)
    begin
        OnDistTaxOverSalesLinesOnTempSalesTaxLineLoopOnAfterSetTempSalesTaxLineAmount(TempSalesTaxLine, SalesLine, SalesHeader, Amount);
    end;

    procedure SalesLineVATBaseAmountSet(var SalesLine: Record "Sales Line"; SalesHeader: Record "Sales Header")
    begin
        OnDistTaxOverSalesLinesOnTempSalesTaxLineLoopOnAfterSetSalesLineVATBaseAmount(SalesLine, SalesHeader);
    end;

    procedure BeforeFindSalesLineAmounts(var SalesLine: Record "Sales Line"; var TempSalesTaxAmountLine: Record "Sales Tax Amount Line" temporary)
    begin
        OnDistTaxOverSalesLinesOnBeforeFindSalesLineAmounts(SalesLine, TempSalesTaxAmountLine);
    end;

    procedure SalesLineFinalVATBaseAmountSet(var SalesLine: Record "Sales Line"; SalesHeader: Record "Sales Header")
    begin
        OnDistTaxOverSalesLinesOnSalesLineLoopOnAfterSetSalesLineVATBaseAmount(SalesLine, SalesHeader);
    end;

    procedure BeforeFindPurchaseLines(var PurchLine: Record "Purchase Line"; var TempSalesTaxAmountLine: Record "Sales Tax Amount Line" temporary)
    begin
        OnDistTaxOverPurchLinesOnBeforeFindPurchLineSetTempSalesTaxLineAmount(PurchLine, TempSalesTaxAmountLine);
    end;

    procedure PurchaseTaxLineAmountSet(var TempSalesTaxLine: Record "Sales Tax Amount Line" temporary; PurchLine: Record "Purchase Line"; PurchHeader: Record "Purchase Header"; var Amount: Decimal)
    begin
        OnDistTaxOverPurchLinesOnTempSalesTaxLineLoopOnAfterSetTempSalesTaxLineAmount(TempSalesTaxLine, PurchLine, PurchHeader, Amount);
    end;

    procedure PurchaseLineVATBaseAmountSet(var PurchLine: Record "Purchase Line"; PurchHeader: Record "Purchase Header")
    begin
        OnDistTaxOverPurchLinesOnTempSalesTaxLineLoopOnAfterSetPurchLineVATBaseAmount(PurchLine, PurchHeader);
    end;

    procedure PurchaseLineVATPercentUpdated(var PurchLine: Record "Purchase Line"; PurchHeader: Record "Purchase Header")
    begin
        OnAfterUpdatePurchaseLineVatPct(PurchLine, PurchHeader);
    end;

    procedure BeforeFindPurchaseLineAmounts(var PurchLine: Record "Purchase Line"; var TempSalesTaxAmountLine: Record "Sales Tax Amount Line" temporary)
    begin
        OnDistTaxOverPurchLinesOnBeforeFindPurchLineAmounts(PurchLine, TempSalesTaxAmountLine);
    end;

    procedure PurchaseLineFinalVATBaseAmountSet(var PurchLine: Record "Purchase Line"; PurchHeader: Record "Purchase Header")
    begin
        OnDistTaxOverPurchLinesOnPurchLineLoopOnAfterSetPurchLineVATBaseAmount(PurchLine, PurchHeader);
    end;

    [IntegrationEvent(false, false)]
    local procedure OnAddSalesLineOnAfterTempSalesTaxAmountLineSetFilters(var TempSalesTaxAmountLine: Record "Sales Tax Amount Line" temporary)
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnAddSalesLineOnAfterSetSalesTaxAmountLineFilter(var TempSalesTaxAmountLine: Record "Sales Tax Amount Line" temporary; SalesLine: Record "Sales Line"; TaxAreaLine: Record "Tax Area Line");
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnAddSalesLineOnBeforeTempSalesTaxAmountLineInsert(var TempSalesTaxLine: Record "Sales Tax Amount Line" temporary; var SalesLine: Record "Sales Line")
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnAddSalesLineOnBeforeModifySalesTaxAmountLine(var TempSalesTaxAmountLine: Record "Sales Tax Amount Line" temporary; SalesLine: Record "Sales Line");
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnAddPurchLineOnAfterTempSalesTaxAmountLineSetFilters(var TempSalesTaxAmountLine: Record "Sales Tax Amount Line" temporary)
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnDistTaxOverSalesLinesOnAfterSetSalesLineFilters(var SalesLine: Record "Sales Line"; var TempSalesTaxAmountLine: Record "Sales Tax Amount Line" temporary);
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnDistTaxOverSalesLinesOnTempSalesTaxLineLoopOnAfterSetTempSalesTaxLineAmount(var TempSalesTaxLine: Record "Sales Tax Amount Line" temporary; SalesLine: Record "Sales Line"; SalesHeader: Record "Sales Header"; var Amount: Decimal)
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnDistTaxOverSalesLinesOnTempSalesTaxLineLoopOnAfterSetSalesLineVATBaseAmount(var SalesLine: Record "Sales Line"; SalesHeader: Record "Sales Header")
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnDistTaxOverSalesLinesOnBeforeFindSalesLineAmounts(var SalesLine: Record "Sales Line"; var TempSalesTaxAmountLine: Record "Sales Tax Amount Line" temporary)
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnDistTaxOverSalesLinesOnSalesLineLoopOnAfterSetSalesLineVATBaseAmount(var SalesLine: Record "Sales Line"; SalesHeader: Record "Sales Header");
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnDistTaxOverPurchLinesOnBeforeFindPurchLineSetTempSalesTaxLineAmount(var PurchLine: Record "Purchase Line"; var TempSalesTaxAmountLine: Record "Sales Tax Amount Line" temporary)
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnDistTaxOverPurchLinesOnTempSalesTaxLineLoopOnAfterSetTempSalesTaxLineAmount(var TempSalesTaxLine: Record "Sales Tax Amount Line" temporary; PurchLine: Record "Purchase Line"; PurchHeader: Record "Purchase Header"; var Amount: Decimal)
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnDistTaxOverPurchLinesOnTempSalesTaxLineLoopOnAfterSetPurchLineVATBaseAmount(var PurchLine: Record "Purchase Line"; PurchHeader: Record "Purchase Header");
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnAfterUpdatePurchaseLineVatPct(var PurchLine: Record "Purchase Line"; PurchHeader: Record "Purchase Header")
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnDistTaxOverPurchLinesOnBeforeFindPurchLineAmounts(var PurchLine: Record "Purchase Line"; var TempSalesTaxAmountLine: Record "Sales Tax Amount Line" temporary)
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnDistTaxOverPurchLinesOnPurchLineLoopOnAfterSetPurchLineVATBaseAmount(var PurchLine: Record "Purchase Line"; PurchHeader: Record "Purchase Header")
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnAfterAddSalesLine(var TempSalesTaxLine: Record "Sales Tax Amount Line" temporary; SalesLine: Record "Sales Line"; SalesHeader: Record "Sales Header"; ExchangeFactor: Decimal)
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnAfterAddPurchLine(var TempSalesTaxLine: Record "Sales Tax Amount Line" temporary; PurchLine: Record "Purchase Line"; PurchHeader: Record "Purchase Header"; ExchangeFactor: Decimal)
    begin
    end;

    procedure AccumulateDocumentTaxLine(
        var SalesTaxAmountLine: Record "Sales Tax Amount Line"; TaxCountry: Enum "Sales Tax Country"; ExchangeFactor: Decimal;
        TaxAreaCode: Code[20]; TaxGroupCode: Code[20]; LineType: Integer; LineAmount: Decimal; VATBaseAmount: Decimal; LineQuantity: Decimal; PostingDate: Date; TaxLiable: Boolean; UseTax: Boolean;
        DocumentArea: Enum "Sales Tax Document Area")
    var
        SalesTaxDocumentCalculate: Codeunit "Sales Tax Document Calculate";
    begin
        SalesTaxDocumentCalculate.AccumulateLine(
            SalesTaxAmountLine, TaxCountry, ExchangeFactor, TaxAreaCode, TaxGroupCode, LineType,
            LineAmount, VATBaseAmount, LineQuantity, PostingDate, TaxLiable, UseTax, DocumentArea, TaxDetail);
    end;

    procedure CalculateDocumentTax(
        var TempSalesTaxAmountLine: Record "Sales Tax Amount Line" temporary; var TempTaxAmountDifference: Record "Sales Tax Amount Difference" temporary;
        PostingDate: Date; AmountRoundingPrecision: Decimal; ExchangeFactor: Decimal)
    var
        SalesTaxDocumentCalculate: Codeunit "Sales Tax Document Calculate";
        DocumentEvents: Interface "Sales Tax Document Events";
    begin
        DocumentEvents := this;
        SalesTaxDocumentCalculate.Calculate(
            TempSalesTaxAmountLine, TempTaxAmountDifference, TaxDetail, PostingDate, AmountRoundingPrecision, ExchangeFactor, TaxAreaLine."Tax Area",
            LastCalculationOrder, TaxOnTaxCalculated, CalculationOrderViolation, DocumentEvents);
    end;

    procedure SummarizeDocumentTax(
        var TempSalesTaxAmountLine: Record "Sales Tax Amount Line" temporary; var SummarizedSalesTaxAmountLine: Record "Sales Tax Amount Line";
        TaxCountry: Enum "Sales Tax Country"; RoundByJurisdiction: Boolean; AmountRoundingPrecision: Decimal)
    var
        SalesTaxDocumentCalculate: Codeunit "Sales Tax Document Calculate";
    begin
        SalesTaxDocumentCalculate.Summarize(
            TempSalesTaxAmountLine, SummarizedSalesTaxAmountLine, TaxCountry, RoundByJurisdiction, AmountRoundingPrecision, TaxArea);
    end;

    procedure RoundDocumentTax(var SalesTaxAmountLine: Record "Sales Tax Amount Line"; RoundTax: Option "To Nearest",Up,Down; TotalTaxAmount: Decimal; TaxAreaCode: Code[20]; TaxGroupCode: Code[20])
    var
        SalesTaxDocumentCalculate: Codeunit "Sales Tax Document Calculate";
    begin
        SalesTaxDocumentCalculate.RoundTaxAmount(SalesTaxAmountLine, RoundTax, TotalTaxAmount, TaxAreaCode, TaxGroupCode);
    end;

    procedure BeforeApplyTaxDifference(var SalesTaxAmountLine: Record "Sales Tax Amount Line"; var IsHandled: Boolean)
    begin
        OnBeforeApplyDocumentTaxDifference(SalesTaxAmountLine, IsHandled);
    end;

    procedure BeforeApplyStoredDifference(var SalesTaxAmountLine: Record "Sales Tax Amount Line" temporary)
    begin
        OnBeforeApplyStoredDocumentTaxDiff(SalesTaxAmountLine);
    end;

    procedure AfterCalculateMaximum(var SalesTaxAmountLine: Record "Sales Tax Amount Line" temporary; TaxDetail: Record "Tax Detail"; var MaxAmount: Decimal; var AddedTaxAmount: Decimal; TaxBaseAmount: Decimal)
    begin
        OnAfterCalculateDocumentTaxMaximum(SalesTaxAmountLine, TaxDetail, MaxAmount, AddedTaxAmount, TaxBaseAmount);
    end;

    procedure BeforeCopyCalculatedLine(var SalesTaxAmountLine: Record "Sales Tax Amount Line" temporary; var TaxBaseAmount: Decimal; var AddedTaxAmount: Decimal; var TotalTaxAmount: Decimal)
    begin
        OnBeforeCopyCalculatedDocumentTax(SalesTaxAmountLine, TaxBaseAmount, AddedTaxAmount, TotalTaxAmount);
    end;

    procedure BeforeInsertCalculatedLine(var CalculatedSalesTaxAmountLine: Record "Sales Tax Amount Line" temporary; var SalesTaxAmountLine: Record "Sales Tax Amount Line" temporary)
    begin
        OnBeforeInsertCalculatedDocumentTax(CalculatedSalesTaxAmountLine, SalesTaxAmountLine);
    end;

    [IntegrationEvent(false, false)]
    local procedure OnBeforeApplyDocumentTaxDifference(var SalesTaxAmountLine: Record "Sales Tax Amount Line"; var IsHandled: Boolean)
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnBeforeApplyStoredDocumentTaxDiff(var SalesTaxAmountLine: Record "Sales Tax Amount Line" temporary)
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnAfterCalculateDocumentTaxMaximum(var SalesTaxAmountLine: Record "Sales Tax Amount Line" temporary; TaxDetail: Record "Tax Detail"; var MaxAmount: Decimal; var AddedTaxAmount: Decimal; TaxBaseAmount: Decimal)
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnBeforeCopyCalculatedDocumentTax(var SalesTaxAmountLine: Record "Sales Tax Amount Line" temporary; var TaxBaseAmount: Decimal; var AddedTaxAmount: Decimal; var TotalTaxAmount: Decimal)
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnBeforeInsertCalculatedDocumentTax(var CalculatedSalesTaxAmountLine: Record "Sales Tax Amount Line" temporary; var SalesTaxAmountLine: Record "Sales Tax Amount Line" temporary)
    begin
    end;

    [Scope('OnPrem')]
    procedure SetAmount(TotalAmountForTax2: Decimal; TotalLineAmountForTax2: Decimal)
    begin
        TotalAmountForTax := TotalAmountForTax2;
        TotalLineAmountForTax := TotalLineAmountForTax2;
    end;

    /// <summary>
    /// Integration event raised before starting the main tax calculation procedure.
    /// Enables custom tax calculation logic or external tax service integration.
    /// </summary>
    /// <param name="TaxAreaCode">Tax area code determining jurisdictions</param>
    /// <param name="TaxGroupCode">Tax group code for item classification</param>
    /// <param name="TaxLiable">Whether the transaction is subject to tax</param>
    /// <param name="Date">Transaction date for tax rate lookup</param>
    /// <param name="Amount">Transaction amount for tax calculation</param>
    /// <param name="Quantity">Transaction quantity for quantity-based taxes</param>
    /// <param name="ExchangeRate">Currency exchange rate for foreign transactions</param>
    /// <param name="TaxAmount">Calculated tax amount (can be modified by subscribers)</param>
    /// <param name="IsHandled">Set to true to skip standard calculation</param>
    [IntegrationEvent(false, false)]
    local procedure OnBeforeCalculateTaxProcedure(TaxAreaCode: Code[20]; TaxGroupCode: Code[20]; TaxLiable: Boolean; Date: Date; Amount: Decimal; Quantity: Decimal; ExchangeRate: Decimal; var TaxAmount: Decimal; var IsHandled: Boolean)
    begin
    end;

    /// <summary>
    /// Integration event raised before initializing sales tax lines for detailed calculations.
    /// Enables custom tax line initialization or external tax service integration.
    /// </summary>
    /// <param name="TaxAreaCode">Tax area code determining jurisdictions</param>
    /// <param name="TaxGroupCode">Tax group code for item classification</param>
    /// <param name="TaxLiable">Whether the transaction is subject to tax</param>
    /// <param name="Amount">Transaction amount for tax calculation</param>
    /// <param name="Quantity">Transaction quantity for quantity-based taxes</param>
    /// <param name="Date">Transaction date for tax rate lookup</param>
    /// <param name="DesiredTaxAmount">Target tax amount for reconciliation</param>
    /// <param name="TMPTaxDetail">Temporary tax detail record for line processing</param>
    /// <param name="IsHandled">Set to true to skip standard initialization</param>
    /// <param name="Initialised">Initialization status flag</param>
    /// <param name="FirstLine">First line processing flag</param>
    /// <param name="TotalForAllocation">Total amount available for allocation</param>
    [IntegrationEvent(false, false)]
    local procedure OnBeforeInitSalesTaxLines(var TaxAreaCode: Code[20]; var TaxGroupCode: Code[20]; TaxLiable: Boolean; Amount: Decimal; Quantity: Decimal; Date: Date; DesiredTaxAmount: Decimal; var TMPTaxDetail: Record "Tax Detail"; var IsHandled: Boolean; var Initialised: Boolean; var FirstLine: Boolean; var TotalForAllocation: Decimal)
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnAfterInitializeExternalTaxEngine(var ExternalTaxEngineImplementation: Interface "External Tax Engine")
    begin
    end;
}

