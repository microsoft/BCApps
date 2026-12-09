// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Finance.SalesTax;

using Microsoft.Finance.Currency;
using Microsoft.Sales.Setup;
using Microsoft.Service.Document;

codeunit 5969 "Serv. Tax Document Integration" implements "Serv. Tax Document Events"
{
    Permissions = TableData "Service Line" = rim;

    var
        SalesTaxDocumentCalculate: Codeunit "Sales Tax Document Calculate";
        TaxInputChangedErr: Label 'The quantities, prices, discounts, or tax settings have changed since sales tax was calculated. Restart posting to recalculate the document tax.';
        InvoiceDiscountErr: Label 'The invoice discount must be between zero and the invoice discount base amount.';

    procedure PreviewServiceQuantity(
        ServiceHeader: Record "Service Header"; var ServiceLine: Record "Service Line"; QtyType: Integer;
        var TempPreviewServiceLine: Record "Service Line" temporary; var TempSalesTaxAmountLine: Record "Sales Tax Amount Line" temporary): Boolean
    var
        SourceServiceLine: Record "Service Line";
        SavedServiceLine: Record "Service Line";
        TempSourceServiceLine: Record "Service Line" temporary;
        TempScopedServiceLine: Record "Service Line" temporary;
        Currency: Record Currency;
        SalesTaxCalculate: Codeunit "Sales Tax Calculate";
        DocumentTaxIntegration: Codeunit "Sales Tax Document Integration";
        ScopeQuantity: Decimal;
        QuantityRatio: Decimal;
    begin
        if not SalesTaxCalculate.IsDocumentTaxCalculationEnabled(ServiceHeader."Tax Area Code") then
            exit(false);
        Currency.Initialize(ServiceHeader."Currency Code");
        SavedServiceLine := ServiceLine;
        if ServiceLine.IsTemporary() then
            TempSourceServiceLine.Copy(ServiceLine, true)
        else begin
            SourceServiceLine.SetRange("Document Type", ServiceHeader."Document Type");
            SourceServiceLine.SetRange("Document No.", ServiceHeader."No.");
            if SourceServiceLine.FindSet() then
                repeat
                    TempSourceServiceLine := SourceServiceLine;
                    TempSourceServiceLine.Insert();
                until SourceServiceLine.Next() = 0;
        end;
        TempSourceServiceLine.Reset();
        TempSourceServiceLine.SetRange("Document Type", ServiceHeader."Document Type");
        TempSourceServiceLine.SetRange("Document No.", ServiceHeader."No.");
        if TempSourceServiceLine.FindSet() then
            repeat
                SourceServiceLine := TempSourceServiceLine;
                if (SavedServiceLine."Document Type" = SourceServiceLine."Document Type") and
                   (SavedServiceLine."Document No." = SourceServiceLine."Document No.") and
                   (SavedServiceLine."Line No." = SourceServiceLine."Line No.")
                then
                    SourceServiceLine := SavedServiceLine;
                TempScopedServiceLine := SourceServiceLine;
                case QtyType of
                    1:
                        ScopeQuantity := SourceServiceLine."Qty. to Invoice";
                    2:
                        if ServiceHeader."Document Type" = ServiceHeader."Document Type"::"Credit Memo" then
                            ScopeQuantity := SourceServiceLine.Quantity
                        else
                            ScopeQuantity := SourceServiceLine."Qty. to Ship";
                    3:
                        ScopeQuantity := SourceServiceLine."Qty. to Consume";
                    else
                        ScopeQuantity := SourceServiceLine.Quantity;
                end;
                QuantityRatio := 0;
                if SourceServiceLine.Quantity <> 0 then
                    QuantityRatio := ScopeQuantity / SourceServiceLine.Quantity;
                TempScopedServiceLine.Quantity := ScopeQuantity;
                TempScopedServiceLine."Quantity (Base)" := SourceServiceLine."Quantity (Base)" * QuantityRatio;
                if QtyType in [1, 2] then begin
                    QuantityRatio := 0;
                    if SourceServiceLine.CalcChargeableQty() <> 0 then
                        QuantityRatio := ScopeQuantity / SourceServiceLine.CalcChargeableQty();
                end;
                TempScopedServiceLine."Line Amount" := Round(SourceServiceLine."Line Amount" * QuantityRatio, Currency."Amount Rounding Precision");
                TempScopedServiceLine."Line Discount Amount" := Round(SourceServiceLine."Line Discount Amount" * QuantityRatio, Currency."Amount Rounding Precision");
                TempScopedServiceLine."Inv. Discount Amount" := Round(SourceServiceLine."Inv. Discount Amount" * QuantityRatio, Currency."Amount Rounding Precision");
                if QtyType = 1 then
                    TempScopedServiceLine."Inv. Discount Amount" := SourceServiceLine."Inv. Disc. Amount to Invoice";
                TempScopedServiceLine."Pmt. Discount Amount" := Round(SourceServiceLine."Pmt. Discount Amount" * QuantityRatio, Currency."Amount Rounding Precision");
                if (QtyType = 3) or ((QtyType = 2) and (SourceServiceLine."Qty. to Consume" <> 0)) then begin
                    TempScopedServiceLine."Line Amount" := 0;
                    TempScopedServiceLine."Inv. Discount Amount" := 0;
                    TempScopedServiceLine."Pmt. Discount Amount" := 0;
                    TempScopedServiceLine."Tax Liable" := false;
                end;
                TempScopedServiceLine.Insert();
            until TempSourceServiceLine.Next() = 0;
        CalculateServiceDocumentTax(ServiceHeader, TempScopedServiceLine, TempSalesTaxAmountLine);
        DocumentTaxIntegration.SetStatisticsTaxBaseline(TempSalesTaxAmountLine);
        TempPreviewServiceLine.Reset();
        TempPreviewServiceLine.DeleteAll();
        TempScopedServiceLine.Reset();
        if TempScopedServiceLine.FindSet() then
            repeat
                TempPreviewServiceLine := TempScopedServiceLine;
                TempPreviewServiceLine.Insert();
            until TempScopedServiceLine.Next() = 0;
        exit(true);
    end;

    internal procedure CheckServiceTaxInput(ServiceLine: Record "Service Line"; OriginalServiceLine: Record "Service Line")
    begin
        if (ServiceLine.Quantity <> OriginalServiceLine.Quantity) or
           (ServiceLine."Qty. to Invoice" <> OriginalServiceLine."Qty. to Invoice") or
           (ServiceLine."Qty. to Ship" <> OriginalServiceLine."Qty. to Ship") or
           (ServiceLine."Qty. to Consume" <> OriginalServiceLine."Qty. to Consume") or
           (ServiceLine."Quantity (Base)" <> OriginalServiceLine."Quantity (Base)") or
           (ServiceLine."Qty. to Invoice (Base)" <> OriginalServiceLine."Qty. to Invoice (Base)") or
           (ServiceLine."Qty. to Ship (Base)" <> OriginalServiceLine."Qty. to Ship (Base)") or
           (ServiceLine."Quantity Consumed" <> OriginalServiceLine."Quantity Consumed") or
           (ServiceLine."Line Amount" <> OriginalServiceLine."Line Amount") or
           (ServiceLine."Line Discount Amount" <> OriginalServiceLine."Line Discount Amount") or
           (ServiceLine."Pmt. Discount Amount" <> OriginalServiceLine."Pmt. Discount Amount") or
           (ServiceLine."Inv. Discount Amount" <> OriginalServiceLine."Inv. Discount Amount") or
           (ServiceLine."Inv. Disc. Amount to Invoice" <> OriginalServiceLine."Inv. Disc. Amount to Invoice") or
           (ServiceLine."Unit Price" <> OriginalServiceLine."Unit Price") or
           (ServiceLine."Line Discount %" <> OriginalServiceLine."Line Discount %") or
           (ServiceLine.Type <> OriginalServiceLine.Type) or (ServiceLine."No." <> OriginalServiceLine."No.") or
           (ServiceLine."VAT Calculation Type" <> OriginalServiceLine."VAT Calculation Type") or
           (ServiceLine."VAT Bus. Posting Group" <> OriginalServiceLine."VAT Bus. Posting Group") or
           (ServiceLine."VAT Prod. Posting Group" <> OriginalServiceLine."VAT Prod. Posting Group") or
           (ServiceLine."Tax Area Code" <> OriginalServiceLine."Tax Area Code") or
           (ServiceLine."Tax Group Code" <> OriginalServiceLine."Tax Group Code") or
           (ServiceLine."Tax Liable" <> OriginalServiceLine."Tax Liable") or
           (ServiceLine."Currency Code" <> OriginalServiceLine."Currency Code") or
           (ServiceLine."Qty. per Unit of Measure" <> OriginalServiceLine."Qty. per Unit of Measure")
        then
            Error(TaxInputChangedErr);
    end;

    procedure UpdateServiceStatistics(
        var ServiceHeader: Record "Service Header"; var TempEditedTaxLine: Record "Sales Tax Amount Line" temporary;
        QtyType: Integer; UpdateInvoiceDiscount: Boolean; InvoiceDiscountAmount: Decimal)
    var
        ServiceLine: Record "Service Line";
        TempServiceLine: Record "Service Line" temporary;
        TempCurrentTaxLine: Record "Sales Tax Amount Line" temporary;
        Currency: Record Currency;
        SalesSetup: Record "Sales & Receivables Setup";
        SalesTaxCalculate: Codeunit "Sales Tax Calculate";
        DocumentTaxIntegration: Codeunit "Sales Tax Document Integration";
        DiscountBase: Decimal;
        RemainingDiscount: Decimal;
    begin
        ServiceHeader.LockTable();
        ServiceHeader.Get(ServiceHeader."Document Type", ServiceHeader."No.");
        if not SalesTaxCalculate.IsDocumentTaxCalculationEnabled(ServiceHeader."Tax Area Code") then
            Error(TaxInputChangedErr);
        ServiceHeader.TestField("Release Status", ServiceHeader."Release Status"::Open);
        ServiceLine.LockTable();
        PreviewServiceQuantity(ServiceHeader, ServiceLine, QtyType, TempServiceLine, TempCurrentTaxLine);
        SalesSetup.Get();
        DocumentTaxIntegration.SaveStatisticsDifferences(
            TempEditedTaxLine, TempCurrentTaxLine, "Sales Tax Document Area"::Service, ServiceHeader."Document Type".AsInteger(), ServiceHeader."No.",
            ServiceHeader."Currency Code", ServiceHeader."Currency Factor",
            SalesSetup."Allow VAT Difference" and (ServiceHeader."Document Type" <> ServiceHeader."Document Type"::Quote));
        if UpdateInvoiceDiscount then begin
            Currency.Initialize(ServiceHeader."Currency Code");
            TempServiceLine.SetRange("Allow Invoice Disc.", true);
            TempServiceLine.SetFilter(Type, '<>%1', TempServiceLine.Type::" ");
            TempServiceLine.CalcSums("Line Amount");
            DiscountBase := TempServiceLine."Line Amount";
            if (InvoiceDiscountAmount < 0) or (InvoiceDiscountAmount > DiscountBase) then
                Error(InvoiceDiscountErr);
            if TempServiceLine.FindSet() then
                repeat
                    ServiceLine.Get(TempServiceLine."Document Type", TempServiceLine."Document No.", TempServiceLine."Line No.");
                    if DiscountBase <> 0 then
                        RemainingDiscount += InvoiceDiscountAmount * TempServiceLine."Line Amount" / DiscountBase;
                    if QtyType = 1 then begin
                        ServiceLine."Inv. Disc. Amount to Invoice" := Round(RemainingDiscount, Currency."Amount Rounding Precision");
                        RemainingDiscount -= ServiceLine."Inv. Disc. Amount to Invoice";
                    end else begin
                        ServiceLine."Inv. Discount Amount" := Round(RemainingDiscount, Currency."Amount Rounding Precision");
                        RemainingDiscount -= ServiceLine."Inv. Discount Amount";
                        ServiceLine."Inv. Disc. Amount to Invoice" := 0;
                        if ServiceLine.CalcChargeableQty() <> 0 then
                            ServiceLine."Inv. Disc. Amount to Invoice" := Round(
                                ServiceLine."Inv. Discount Amount" * ServiceLine."Qty. to Invoice" / ServiceLine.CalcChargeableQty(), Currency."Amount Rounding Precision");
                    end;
                    ServiceLine.Modify();
                until TempServiceLine.Next() = 0;
        end;
        ServiceLine.Reset();
        ServiceLine.SetRange("Document Type", ServiceHeader."Document Type");
        ServiceLine.SetRange("Document No.", ServiceHeader."No.");
        if UpdateInvoiceDiscount then begin
            ServiceLine.CalcSums("Inv. Discount Amount");
            ServiceHeader."Invoice Discount Calculation" := ServiceHeader."Invoice Discount Calculation"::Amount;
            ServiceHeader."Invoice Discount Value" := ServiceLine."Inv. Discount Amount";
            ServiceHeader.Modify();
        end;
        CalculateServiceDocumentTax(ServiceHeader, ServiceLine, TempCurrentTaxLine);
    end;

    procedure PreviewServiceDocumentTax(var ServiceLine: Record "Service Line"): Boolean
    var
        ServiceHeader: Record "Service Header";
        TempPreviewServiceLine: Record "Service Line" temporary;
        TempSalesTaxAmountLine: Record "Sales Tax Amount Line" temporary;
    begin
        if (ServiceLine."Document No." = '') or (ServiceLine.Type = ServiceLine.Type::" ") or (ServiceLine."No." = '') then
            exit(false);
        ServiceHeader.Get(ServiceLine."Document Type", ServiceLine."Document No.");
        exit(PreviewServiceDocumentTax(ServiceHeader, ServiceLine, true, TempPreviewServiceLine, TempSalesTaxAmountLine));
    end;

    procedure PreviewServiceDocumentTax(
        ServiceHeader: Record "Service Header"; var ServiceLine: Record "Service Line"; IncludeCurrentLine: Boolean;
        var TempPreviewServiceLine: Record "Service Line" temporary; var TempSalesTaxAmountLine: Record "Sales Tax Amount Line" temporary): Boolean
    var
        SourceServiceLine: Record "Service Line";
        TempSourceServiceLine: Record "Service Line" temporary;
        TempServiceLine: Record "Service Line" temporary;
        SalesTaxCalculate: Codeunit "Sales Tax Calculate";
    begin
        if not SalesTaxCalculate.IsDocumentTaxCalculationEnabled(ServiceHeader."Tax Area Code") then
            exit(false);
        if IncludeCurrentLine then begin
            ServiceLine.TestField("Document Type", ServiceHeader."Document Type");
            ServiceLine.TestField("Document No.", ServiceHeader."No.");
        end;

        if ServiceLine.IsTemporary() then begin
            TempSourceServiceLine.Copy(ServiceLine, true);
            TempSourceServiceLine.Reset();
            TempSourceServiceLine.SetRange("Document Type", ServiceHeader."Document Type");
            TempSourceServiceLine.SetRange("Document No.", ServiceHeader."No.");
            if TempSourceServiceLine.FindSet() then
                repeat
                    TempServiceLine := TempSourceServiceLine;
                    TempServiceLine.Insert();
                until TempSourceServiceLine.Next() = 0;
        end else begin
            SourceServiceLine.SetRange("Document Type", ServiceHeader."Document Type");
            SourceServiceLine.SetRange("Document No.", ServiceHeader."No.");
            if SourceServiceLine.FindSet() then
                repeat
                    TempServiceLine := SourceServiceLine;
                    TempServiceLine.Insert();
                until SourceServiceLine.Next() = 0;
        end;
        if IncludeCurrentLine then
            if TempServiceLine.Get(ServiceLine."Document Type", ServiceLine."Document No.", ServiceLine."Line No.") then begin
                TempServiceLine.TransferFields(ServiceLine, false);
                TempServiceLine.Modify();
            end else begin
                TempServiceLine := ServiceLine;
                TempServiceLine.Insert();
            end;

        if not CalculateServiceDocumentTax(ServiceHeader, TempServiceLine, TempSalesTaxAmountLine) then
            exit(false);
        TempPreviewServiceLine.Reset();
        TempPreviewServiceLine.DeleteAll();
        TempServiceLine.Reset();
        if TempServiceLine.FindSet() then
            repeat
                TempPreviewServiceLine := TempServiceLine;
                TempPreviewServiceLine.Insert();
            until TempServiceLine.Next() = 0;
        if IncludeCurrentLine then
            if TempServiceLine.Get(ServiceLine."Document Type", ServiceLine."Document No.", ServiceLine."Line No.") then
                ServiceLine.TransferFields(TempServiceLine, false);
        exit(true);
    end;

    procedure CalculateServiceDocumentTax(
        var ServiceHeader: Record "Service Header"; var ServiceLine: Record "Service Line";
        var TempSalesTaxAmountLine: Record "Sales Tax Amount Line" temporary): Boolean
    var
        HeaderTaxArea: Record "Tax Area";
        DocumentCurrency: Record Currency;
        SavedServiceLine: Record "Service Line";
        TempServiceLine: Record "Service Line" temporary;
        TempTaxAmountDifference: Record "Sales Tax Amount Difference" temporary;
        TempUntaxedSalesTaxAmountLine: Record "Sales Tax Amount Line" temporary;
        SalesTaxCalculate: Codeunit "Sales Tax Calculate";
        DocumentTaxCountry: Enum "Sales Tax Country";
        DocumentExchangeFactor: Decimal;
        DocumentTaxRounding: Decimal;
    begin
        if ServiceHeader."Tax Area Code" = '' then
            exit(false);
        HeaderTaxArea.Get(ServiceHeader."Tax Area Code");
        if not HeaderTaxArea.IsDocumentTaxModeConfigurable() then
            exit(false);
        if HeaderTaxArea.GetSalesTaxCalculationMode() = "Sales Tax Calculation Mode"::Legacy then
            exit(false);

        ServiceHeader.TestField("Prices Including VAT", false);
        ServiceHeader.TestField("VAT Base Discount %", 0);
        DocumentTaxCountry := HeaderTaxArea.GetDocumentTaxCountry();
        if ServiceHeader."Currency Code" = '' then
            DocumentCurrency.InitRoundingPrecision()
        else begin
            DocumentCurrency.Get(ServiceHeader."Currency Code");
            DocumentCurrency.TestField("Amount Rounding Precision");
            ServiceHeader.TestField("Currency Factor");
        end;
        if ServiceHeader."Currency Factor" = 0 then
            DocumentExchangeFactor := 1
        else
            DocumentExchangeFactor := ServiceHeader."Currency Factor";

        SavedServiceLine.Copy(ServiceLine);
        ServiceLine.SetRange("Document Type", ServiceHeader."Document Type");
        ServiceLine.SetRange("Document No.", ServiceHeader."No.");
        if ServiceLine.FindSet() then
            repeat
                if ServiceLine.Type <> ServiceLine.Type::" " then begin
                    ServiceLine.TestField("VAT Calculation Type", ServiceLine."VAT Calculation Type"::"Sales Tax");
                    SalesTaxCalculate.CheckDocumentTaxArea(ServiceLine."Tax Area Code", ServiceLine."Tax Group Code", HeaderTaxArea);
                    TempServiceLine := ServiceLine;
                    TempServiceLine.Amount := TempServiceLine."Line Amount" - TempServiceLine."Inv. Discount Amount";
                    TempServiceLine."VAT Base Amount" := TempServiceLine.Amount;
                    TempServiceLine."Amount Including VAT" := TempServiceLine.Amount;
                    TempServiceLine."VAT %" := 0;
                    TempServiceLine.Insert();
                end;
            until ServiceLine.Next() = 0;
        ServiceLine.Copy(SavedServiceLine);
        if TempServiceLine.IsEmpty() then
            exit(false);

        TempServiceLine.CalcSums("Line Amount", "Inv. Discount Amount");
        ServiceHeader.Amount := TempServiceLine."Line Amount" - TempServiceLine."Inv. Discount Amount";
        TempSalesTaxAmountLine.Reset();
        TempSalesTaxAmountLine.DeleteAll();
        TempServiceLine.SetFilter("Tax Area Code", '<>%1', '');
        TempServiceLine.SetFilter("Tax Group Code", '<>%1', '');
        TempServiceLine.SetRange("Tax Liable", true);
        if TempServiceLine.FindSet() then
            repeat
                AccumulateServiceLine(TempSalesTaxAmountLine, TempServiceLine, DocumentTaxCountry, DocumentExchangeFactor);
            until TempServiceLine.Next() = 0;

        SalesTaxCalculate.LoadDocumentTaxDifferences(
            TempTaxAmountDifference, "Sales Tax Document Area"::Service, ServiceHeader."Document Type".AsInteger(), ServiceHeader."No.");
        SalesTaxCalculate.CalculateDocumentTax(
            TempSalesTaxAmountLine, TempTaxAmountDifference, ServiceHeader."Posting Date",
            DocumentCurrency."Amount Rounding Precision", DocumentExchangeFactor);
        TempServiceLine.Reset();
        TempServiceLine.SetRange("Tax Liable", true);
        DocumentTaxRounding := 0;
        AllocateServiceLines(
            TempSalesTaxAmountLine, TempServiceLine, ServiceHeader, DocumentTaxCountry, DocumentTaxCountry = DocumentTaxCountry::CA,
            DocumentExchangeFactor, DocumentCurrency."Amount Rounding Precision", DocumentTaxRounding);

        TempServiceLine.SetRange("Tax Liable", false);
        if not TempServiceLine.IsEmpty() then begin
            DocumentTaxRounding := 0;
            AllocateServiceLines(
                TempUntaxedSalesTaxAmountLine, TempServiceLine, ServiceHeader, DocumentTaxCountry, DocumentTaxCountry = DocumentTaxCountry::CA,
                DocumentExchangeFactor, DocumentCurrency."Amount Rounding Precision", DocumentTaxRounding);
        end;
        TempServiceLine.Reset();
        TempServiceLine.SetServHeader(ServiceHeader);
        if TempServiceLine.FindSet() then
            repeat
                UpdateServiceLineOutstandingAmounts(TempServiceLine, DocumentCurrency."Amount Rounding Precision");
                TempServiceLine.Modify();
            until TempServiceLine.Next() = 0;
        if TempServiceLine.FindSet() then
            repeat
                ServiceLine.Get(TempServiceLine."Document Type", TempServiceLine."Document No.", TempServiceLine."Line No.");
                ServiceLine.TransferFields(TempServiceLine, false);
                ServiceLine.Modify();
            until TempServiceLine.Next() = 0;
        ServiceLine.Copy(SavedServiceLine);
        if TempServiceLine.Get(ServiceLine."Document Type", ServiceLine."Document No.", ServiceLine."Line No.") then
            ServiceLine.Get(TempServiceLine."Document Type", TempServiceLine."Document No.", TempServiceLine."Line No.");
        exit(true);
    end;

    local procedure UpdateServiceLineOutstandingAmounts(var ServiceLine: Record "Service Line"; AmountRoundingPrecision: Decimal)
    begin
        if (ServiceLine.Quantity = 0) or (ServiceLine.CalcChargeableQty() = 0) then begin
            ServiceLine."Outstanding Amount" := 0;
            ServiceLine."Outstanding Amount (LCY)" := 0;
            ServiceLine."Shipped Not Invoiced" := 0;
            ServiceLine."Shipped Not Invoiced (LCY)" := 0;
        end else begin
            ServiceLine.Validate(
                "Outstanding Amount",
                Round(ServiceLine."Amount Including VAT" * ServiceLine."Outstanding Quantity" / ServiceLine.Quantity, AmountRoundingPrecision));
            if ServiceLine."Document Type" <> ServiceLine."Document Type"::"Credit Memo" then
                ServiceLine.Validate(
                    "Shipped Not Invoiced",
                    Round(ServiceLine."Amount Including VAT" * ServiceLine."Qty. Shipped Not Invoiced" / ServiceLine.CalcChargeableQty(), AmountRoundingPrecision));
        end;
    end;

    procedure AccumulateServiceLine(
        var TempSalesTaxAmountLine: Record "Sales Tax Amount Line" temporary; ServiceLine: Record "Service Line";
        TaxCountry: Enum "Sales Tax Country"; ExchangeFactor: Decimal)
    var
        DocumentEvents: Interface "Serv. Tax Document Events";
    begin
        DocumentEvents := this;
        AccumulateServiceLine(TempSalesTaxAmountLine, ServiceLine, TaxCountry, ExchangeFactor, DocumentEvents);
    end;

    internal procedure AccumulateServiceLine(
        var TempSalesTaxAmountLine: Record "Sales Tax Amount Line" temporary; ServiceLine: Record "Service Line";
        TaxCountry: Enum "Sales Tax Country"; ExchangeFactor: Decimal; DocumentEvents: Interface "Serv. Tax Document Events")
    var
        TaxArea: Record "Tax Area";
        TaxAreaLine: Record "Tax Area Line";
        TaxJurisdiction: Record "Tax Jurisdiction";
    begin
        ServiceLine.TestField("Tax Group Code");

        TempSalesTaxAmountLine.Reset();
        case TaxCountry of
            "Sales Tax Country"::US:
                // Area Code
                begin
                    TempSalesTaxAmountLine.SetRange("Tax Area Code for Key", ServiceLine."Tax Area Code");
                    TempSalesTaxAmountLine."Tax Area Code for Key" := ServiceLine."Tax Area Code";
                end;
            "Sales Tax Country"::CA:
                // Jurisdictions
                begin
                    TempSalesTaxAmountLine.SetRange("Tax Area Code for Key", '');
                    TempSalesTaxAmountLine."Tax Area Code for Key" := '';
                end;
        end;
        TempSalesTaxAmountLine.SetRange("Tax Group Code", ServiceLine."Tax Group Code");
        TaxAreaLine.SetCurrentKey("Tax Area", "Calculation Order");
        TaxAreaLine.SetRange("Tax Area", ServiceLine."Tax Area Code");
        DocumentEvents.ServiceTaxFiltersSet(TempSalesTaxAmountLine);
        if TaxAreaLine.FindSet() then
            repeat
                TempSalesTaxAmountLine.SetRange("Tax Jurisdiction Code", TaxAreaLine."Tax Jurisdiction Code");
                TempSalesTaxAmountLine."Tax Jurisdiction Code" := TaxAreaLine."Tax Jurisdiction Code";
                DocumentEvents.ServiceTaxJurisdictionSet(TempSalesTaxAmountLine, ServiceLine, TaxAreaLine);
                if not TempSalesTaxAmountLine.FindFirst() then begin
                    TempSalesTaxAmountLine.Init();
                    TempSalesTaxAmountLine."Tax Group Code" := ServiceLine."Tax Group Code";
                    TempSalesTaxAmountLine."Tax Area Code" := ServiceLine."Tax Area Code";
                    TempSalesTaxAmountLine."Tax Jurisdiction Code" := TaxAreaLine."Tax Jurisdiction Code";
                    if TaxCountry = "Sales Tax Country"::US then begin
                        TaxArea.Get(ServiceLine."Tax Area Code");
                        TempSalesTaxAmountLine."Round Tax" := TaxArea."Round Tax";
                        TaxJurisdiction.Get(TempSalesTaxAmountLine."Tax Jurisdiction Code");
                        TempSalesTaxAmountLine."Is Report-to Jurisdiction" := (TempSalesTaxAmountLine."Tax Jurisdiction Code" = TaxJurisdiction."Report-to Jurisdiction");
                    end;
                    SalesTaxDocumentCalculate.SetTaxBaseAmount(
                        TempSalesTaxAmountLine, ServiceLine."Line Amount" - ServiceLine."Inv. Discount Amount", ExchangeFactor, false);
                    TempSalesTaxAmountLine."Line Amount" := ServiceLine."Line Amount" / ExchangeFactor;
                    TempSalesTaxAmountLine."Tax Liable" := ServiceLine."Tax Liable";
                    TempSalesTaxAmountLine.Quantity := ServiceLine."Quantity (Base)";
                    TempSalesTaxAmountLine."Invoice Discount Amount" := ServiceLine."Inv. Discount Amount";
                    TempSalesTaxAmountLine."Calculation Order" := TaxAreaLine."Calculation Order";
                    TempSalesTaxAmountLine.Insert();
                end else begin
                    TempSalesTaxAmountLine."Line Amount" := TempSalesTaxAmountLine."Line Amount" + (ServiceLine."Line Amount" / ExchangeFactor);
                    TempSalesTaxAmountLine."Tax Liable" := ServiceLine."Tax Liable";
                    SalesTaxDocumentCalculate.SetTaxBaseAmount(
                        TempSalesTaxAmountLine, ServiceLine."Line Amount" - ServiceLine."Inv. Discount Amount", ExchangeFactor, true);
                    TempSalesTaxAmountLine."Tax Amount" := 0;
                    TempSalesTaxAmountLine.Quantity := TempSalesTaxAmountLine.Quantity + ServiceLine."Quantity (Base)";
                    TempSalesTaxAmountLine."Invoice Discount Amount" := TempSalesTaxAmountLine."Invoice Discount Amount" + ServiceLine."Inv. Discount Amount";
                    TempSalesTaxAmountLine.Modify();
                end;
            until TaxAreaLine.Next() = 0;
    end;

    procedure AllocateServiceLines(
        var TempSalesTaxAmountLine: Record "Sales Tax Amount Line" temporary; var ServLine: Record "Service Line"; ServiceHeader: Record "Service Header";
        TaxCountry: Enum "Sales Tax Country"; RoundByJurisdiction: Boolean; ExchangeFactor: Decimal; AmountRoundingPrecision: Decimal;
        var TotalTaxAmountRounding: Decimal)
    var
        TaxAreaLine: Record "Tax Area Line";
        TempSalesTaxLine2: Record "Sales Tax Amount Line" temporary;
        TempServiceLine2: Record "Service Line" temporary;
        TaxAmount: Decimal;
        Amount: Decimal;
        ReturnTaxAmount: Decimal;
    begin
        TempSalesTaxAmountLine.Reset();
        if TempSalesTaxAmountLine.FindSet() then
            repeat
                if (TempSalesTaxAmountLine."Tax Jurisdiction Code" <> TempSalesTaxLine2."Tax Jurisdiction Code") and RoundByJurisdiction then begin
                    TempSalesTaxLine2."Tax Jurisdiction Code" := TempSalesTaxAmountLine."Tax Jurisdiction Code";
                    TotalTaxAmountRounding := 0;
                end;
                if TaxCountry = "Sales Tax Country"::US then
                    ServLine.SetRange("Tax Area Code", TempSalesTaxAmountLine."Tax Area Code");
                ServLine.SetRange("Tax Group Code", TempSalesTaxAmountLine."Tax Group Code");
                ServLine.SetCurrentKey(Amount);
                ServLine.FindSet(true);
                repeat
                    if (TaxCountry = "Sales Tax Country"::US) or
                        ((TaxCountry = "Sales Tax Country"::CA) and TaxAreaLine.Get(ServLine."Tax Area Code", TempSalesTaxAmountLine."Tax Jurisdiction Code"))
                    then begin
                        if TempSalesTaxAmountLine."Tax Type" = TempSalesTaxAmountLine."Tax Type"::"Sales and Use Tax" then begin
                            Amount := (ServLine."Line Amount" - ServLine."Inv. Discount Amount");
                            TaxAmount := Amount * TempSalesTaxAmountLine."Tax %" / 100;
                        end else
                            if (ServLine."Quantity (Base)" = 0) or (TempSalesTaxAmountLine.Quantity = 0) then
                                TaxAmount := 0
                            else
                                TaxAmount := TempSalesTaxAmountLine."Tax Amount" * ExchangeFactor * ServLine."Quantity (Base)" / TempSalesTaxAmountLine.Quantity;
                        if TaxAmount = 0 then
                            ReturnTaxAmount := 0
                        else begin
                            ReturnTaxAmount := Round(TaxAmount + TotalTaxAmountRounding, AmountRoundingPrecision);
                            TotalTaxAmountRounding := TaxAmount + TotalTaxAmountRounding - ReturnTaxAmount;
                        end;
                        ServLine.Amount :=
                          ServLine."Line Amount" - ServLine."Inv. Discount Amount";
                        ServLine."VAT Base Amount" := ServLine.Amount;
                        if TempServiceLine2.Get(ServLine."Document Type", ServLine."Document No.", ServLine."Line No.") then begin
                            TempServiceLine2."Amount Including VAT" := TempServiceLine2."Amount Including VAT" + ReturnTaxAmount;
                            TempServiceLine2.Modify();
                        end else begin
                            TempServiceLine2.Copy(ServLine);
                            TempServiceLine2."Amount Including VAT" := ServLine.Amount + ReturnTaxAmount;
                            TempServiceLine2.Insert();
                        end;
                        if ServLine."Tax Liable" then
                            ServLine."Amount Including VAT" := TempServiceLine2."Amount Including VAT"
                        else
                            ServLine."Amount Including VAT" := ServLine.Amount;
                        if ServLine.Amount <> 0 then
                            ServLine."VAT %" :=
                              Round(100 * (ServLine."Amount Including VAT" - ServLine.Amount) / ServLine.Amount, 0.00001)
                        else
                            ServLine."VAT %" := 0;
                        ServLine.Modify();
                    end;
                until ServLine.Next() = 0;
            until TempSalesTaxAmountLine.Next() = 0;

        ServLine.SetRange("Tax Area Code");
        ServLine.SetRange("Tax Group Code");
        ServLine.SetRange("Document Type", ServiceHeader."Document Type");
        ServLine.SetRange("Document No.", ServiceHeader."No.");
        if ServLine.FindSet(true) then
            repeat
                ServLine."Amount Including VAT" := Round(ServLine."Amount Including VAT", AmountRoundingPrecision);
                ServLine.Amount :=
                  Round(ServLine."Line Amount" - ServLine."Inv. Discount Amount", AmountRoundingPrecision);
                ServLine."VAT Base Amount" := ServLine.Amount;
                ServLine.Modify();
            until ServLine.Next() = 0;
    end;

    procedure ServiceTaxFiltersSet(var TempSalesTaxAmountLine: Record "Sales Tax Amount Line" temporary)
    begin
        OnAddServiceLineOnAfterTempSalesTaxAmountLineSetFilters(TempSalesTaxAmountLine);
    end;

    procedure ServiceTaxJurisdictionSet(var TempSalesTaxAmountLine: Record "Sales Tax Amount Line" temporary; ServiceLine: Record "Service Line"; TaxAreaLine: Record "Tax Area Line")
    begin
        OnAddServiceLineOnAfterSetSalesTaxAmountLineFilter(TempSalesTaxAmountLine, ServiceLine, TaxAreaLine);
    end;

    [IntegrationEvent(false, false)]
    local procedure OnAddServiceLineOnAfterTempSalesTaxAmountLineSetFilters(var TempSalesTaxAmountLine: Record "Sales Tax Amount Line" temporary)
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnAddServiceLineOnAfterSetSalesTaxAmountLineFilter(var TempSalesTaxAmountLine: Record "Sales Tax Amount Line" temporary; ServiceLine: Record "Service Line"; TaxAreaLine: Record "Tax Area Line")
    begin
    end;
}
