// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Finance.SalesTax;

using Microsoft.Finance.Currency;
using Microsoft.Service.Document;
using Microsoft.Service.History;

codeunit 5968 "Serv. Sales Tax Calculate" implements "Serv. Tax Document Events"
{
    Permissions = TableData "Service Header" = rim,
                  TableData "Service Line" = rim;

    var
        Currency: Record Currency;
        ServiceHeader: Record "Service Header";
        SalesTaxAmountDifference: Record "Sales Tax Amount Difference";
        TempSalesTaxAmountLine: Record "Sales Tax Amount Line" temporary;
        SalesTaxCalculate: Codeunit "Sales Tax Calculate";
        ExchangeFactor: Decimal;
        TotalTaxAmountRounding: Decimal;
        ServHeaderRead: Boolean;

    procedure StartSalesTaxCalculation()
    begin
        TempSalesTaxAmountLine.Reset();
        TempSalesTaxAmountLine.DeleteAll();
        ClearAll();

        SalesTaxCalculate.StartSalesTaxCalculation();
    end;

    procedure CallExternalTaxEngineForServ(var ServiceHeader2: Record "Service Header"; UpdateRecIfChanged: Boolean) STETransactionIDChanged: Boolean
    var
        OldTransactionID: Text[20];
    begin
        OldTransactionID := ServiceHeader2."STE Transaction ID";
        ServiceHeader2."STE Transaction ID" := CallExternalTaxEngineForDoc(DATABASE::"Service Header", ServiceHeader2."Document Type".AsInteger(), ServiceHeader2."No.");
        STETransactionIDChanged := (ServiceHeader2."STE Transaction ID" <> OldTransactionID);
        if STETransactionIDChanged and UpdateRecIfChanged then
            ServiceHeader2.Modify();
    end;

    procedure CallExternalTaxEngineForDoc(DocTable: Integer; DocType: Option Quote,"Order",Invoice,"Credit Memo","Blanket Order","Return Order"; DocNo: Code[20]) STETransactionID: Text[20]
    begin
        exit(SalesTaxCalculate.CallExternalTaxEngineForDoc(DocTable, DocType, DocNo));
    end;

    procedure EndSalesTaxCalculation(PostingDate: Date)
    begin
        SalesTaxCalculate.SetExchangeFactor(ExchangeFactor);
        SalesTaxCalculate.EndSalesTaxCalculation(PostingDate);
        SalesTaxCalculate.GetSalesTaxAmountLineTable(TempSalesTaxAmountLine);
    end;

    procedure GetSummarizedSalesTaxTable(var TempSummarizedSalesTaxAmountLine: Record "Sales Tax Amount Line" temporary);
    begin
        SalesTaxCalculate.GetSummarizedSalesTaxTable(TempSummarizedSalesTaxAmountLine);
    end;

    procedure AddServiceLine(ServiceLine: Record "Service Line")
    var
        ServTaxDocumentIntegration: Codeunit "Serv. Tax Document Integration";
        DocumentEvents: Interface "Serv. Tax Document Events";
    begin
        OnBeforeAddServiceLine(ServiceLine);
        if not ServHeaderRead then begin
            ServiceHeader.Get(ServiceLine."Document Type", ServiceLine."Document No.");
            ServHeaderRead := true;
            ServiceHeader.TestField("Prices Including VAT", false);
            if not SalesTaxCalculate.GetSalesTaxCountry(ServiceHeader."Tax Area Code") then
                exit;
            SetUpCurrency(ServiceHeader."Currency Code");
            if ServiceHeader."Currency Code" <> '' then
                ServiceHeader.TestField("Currency Factor");
            if ServiceHeader."Currency Factor" = 0 then
                ExchangeFactor := 1
            else
                ExchangeFactor := ServiceHeader."Currency Factor";

            SalesTaxCalculate.CopyTaxDifferencesToTemp(
                Enum::"Sales Tax Document Area"::Service, ServiceLine."Document Type".AsInteger(), ServiceLine."Document No.");
        end;
        if not SalesTaxCalculate.GetSalesTaxCountry(ServiceLine."Tax Area Code") then
            exit;

        DocumentEvents := this;
        ServTaxDocumentIntegration.AccumulateServiceLine(
            TempSalesTaxAmountLine, ServiceLine, SalesTaxCalculate.GetTaxCountry(), ExchangeFactor, DocumentEvents);

        SalesTaxCalculate.SetSalesTaxAmountLineTable(TempSalesTaxAmountLine);
        OnAfterAddServiceLine(TempSalesTaxAmountLine, ServiceLine)
    end;

    procedure AddServInvoiceLines(DocNo: Code[20])
    var
        ServiceInvoiceHeader: Record "Service Invoice Header";
        ServiceInvoiceLine: Record "Service Invoice Line";
    begin
        ServiceInvoiceHeader.Get(DocNo);
        ServiceInvoiceHeader.TestField("Prices Including VAT", false);
        if not SalesTaxCalculate.GetSalesTaxCountry(ServiceInvoiceHeader."Tax Area Code") then
            exit;
        SetUpCurrency(ServiceInvoiceHeader."Currency Code");
        if ServiceInvoiceHeader."Currency Factor" = 0 then
            ExchangeFactor := 1
        else
            ExchangeFactor := ServiceInvoiceHeader."Currency Factor";

        ServiceInvoiceLine.SetRange("Document No.", DocNo);
        ServiceInvoiceLine.SetFilter("Tax Group Code", '<>%1', '');
        if ServiceInvoiceLine.FindSet() then
            repeat
                ServiceInvoiceLine.TestField("Tax Group Code");
                SalesTaxCalculate.CalcSalesTaxAmountLine(
                    TempSalesTaxAmountLine, SalesTaxCalculate.GetTaxCountry(), ExchangeFactor,
                    ServiceInvoiceLine."Tax Area Code", ServiceInvoiceLine."Tax Group Code", ServiceInvoiceLine.Type.AsInteger(),
                    ServiceInvoiceLine."Line Amount", ServiceInvoiceLine."VAT Base Amount", ServiceInvoiceLine."Quantity (Base)",
                    ServiceInvoiceLine."Posting Date", ServiceInvoiceLine."Tax Liable", false, "Sales Tax Document Area"::"Posted Service");
            until ServiceInvoiceLine.Next() = 0;

        SalesTaxCalculate.CopyTaxDifferencesToTemp(
          Enum::"Sales Tax Document Area"::"Posted Service", SalesTaxAmountDifference."Document Type"::Invoice, ServiceInvoiceHeader."No.");
    end;

    procedure AddServCrMemoLines(DocNo: Code[20])
    var
        ServiceCrMemoHeader: Record "Service Cr.Memo Header";
        ServiceCrMemoLine: Record "Service Cr.Memo Line";
    begin
        ServiceCrMemoHeader.Get(DocNo);
        ServiceCrMemoHeader.TestField("Prices Including VAT", false);
        if not SalesTaxCalculate.GetSalesTaxCountry(ServiceCrMemoHeader."Tax Area Code") then
            exit;
        SetUpCurrency(ServiceCrMemoHeader."Currency Code");
        if ServiceCrMemoHeader."Currency Factor" = 0 then
            ExchangeFactor := 1
        else
            ExchangeFactor := ServiceCrMemoHeader."Currency Factor";

        ServiceCrMemoLine.SetRange("Document No.", DocNo);
        ServiceCrMemoLine.SetFilter("Tax Group Code", '<>%1', '');
        if ServiceCrMemoLine.FindSet() then
            repeat
                ServiceCrMemoLine.TestField("Tax Group Code");
                SalesTaxCalculate.CalcSalesTaxAmountLine(
                    TempSalesTaxAmountLine, SalesTaxCalculate.GetTaxCountry(), ExchangeFactor,
                    ServiceCrMemoLine."Tax Area Code", ServiceCrMemoLine."Tax Group Code", ServiceCrMemoLine.Type.AsInteger(),
                    ServiceCrMemoLine."Line Amount", ServiceCrMemoLine."VAT Base Amount", ServiceCrMemoLine."Quantity (Base)",
                    ServiceCrMemoLine."Posting Date", ServiceCrMemoLine."Tax Liable", false, "Sales Tax Document Area"::"Posted Service");
            until ServiceCrMemoLine.Next() = 0;

        SalesTaxCalculate.CopyTaxDifferencesToTemp(
          Enum::"Sales Tax Document Area"::"Posted Service", SalesTaxAmountDifference."Document Type"::"Credit Memo", ServiceCrMemoHeader."No.");
    end;

    procedure DistTaxOverServLines(var ServLine: Record "Service Line")
    var
        ServTaxDocumentIntegration: Codeunit "Serv. Tax Document Integration";
        IsHandled: Boolean;
    begin
        IsHandled := false;
        OnBeforeDistTaxOverServLines(ServLine, IsHandled);
        if IsHandled then
            exit;

        TotalTaxAmountRounding := 0;
        if not ServHeaderRead then begin
            if not ServiceHeader.Get(ServLine."Document Type", ServLine."Document No.") then
                exit;
            ServHeaderRead := true;
            SetUpCurrency(ServiceHeader."Currency Code");
            if ServiceHeader."Currency Factor" = 0 then
                ExchangeFactor := 1
            else
                ExchangeFactor := ServiceHeader."Currency Factor";
            if not SalesTaxCalculate.GetSalesTaxCountry(ServiceHeader."Tax Area Code") then
                exit;
        end;

        ServTaxDocumentIntegration.AllocateServiceLines(
            TempSalesTaxAmountLine, ServLine, ServiceHeader, SalesTaxCalculate.GetTaxCountry(), SalesTaxCalculate.GetRoundByJurisdiction(),
            ExchangeFactor, Currency."Amount Rounding Precision", TotalTaxAmountRounding);
    end;

    procedure GetSalesTaxAmountLineTable(var TempSalesTaxAmountLineTo: Record "Sales Tax Amount Line" temporary)
    begin
        TempSalesTaxAmountLineTo.DeleteAll();
        TempSalesTaxAmountLine.Reset();
        if TempSalesTaxAmountLine.FindSet() then
            repeat
                TempSalesTaxAmountLineTo.Copy(TempSalesTaxAmountLine);
                TempSalesTaxAmountLineTo.Insert();
            until TempSalesTaxAmountLine.Next() = 0;
    end;

    procedure PutSalesTaxAmountLineTable(var TempSalesTaxAmountLine2: Record "Sales Tax Amount Line" temporary; ProductArea: Integer; DocumentType: Integer; DocumentNo: Code[20])
    begin
        TempSalesTaxAmountLine.Reset();
        TempSalesTaxAmountLine.DeleteAll();
        if TempSalesTaxAmountLine2.FindSet() then
            repeat
                TempSalesTaxAmountLine.Copy(TempSalesTaxAmountLine2);
                TempSalesTaxAmountLine.Insert();
            until TempSalesTaxAmountLine2.Next() = 0;

        SalesTaxCalculate.PutSalesTaxAmountLineTable(TempSalesTaxAmountLine2, ProductArea, DocumentType, DocumentNo);
    end;

    procedure SaveTaxDifferences()
    begin
        SalesTaxCalculate.SaveTaxDifferences();
    end;

    local procedure SetUpCurrency(CurrencyCode: Code[10])
    begin
        if CurrencyCode = '' then
            Currency.InitRoundingPrecision()
        else begin
            Currency.Get(CurrencyCode);
            Currency.TestField("Amount Rounding Precision");
        end;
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
    local procedure OnBeforeDistTaxOverServLines(var ServiceLine: Record "Service Line"; var IsHandled: Boolean)
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnBeforeAddServiceLine(var ServiceLine: Record "Service Line")
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnAddServiceLineOnAfterTempSalesTaxAmountLineSetFilters(var TempSalesTaxAmountLine: Record "Sales Tax Amount Line" temporary)
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnAddServiceLineOnAfterSetSalesTaxAmountLineFilter(var TempSalesTaxAmountLine: Record "Sales Tax Amount Line" temporary; ServiceLine: Record "Service Line"; TaxAreaLine: Record "Tax Area Line")
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnAfterAddServiceLine(var TempSalesTaxAmountLine: Record "Sales Tax Amount Line" temporary; ServiceLine: Record "Service Line")
    begin
    end;
}
