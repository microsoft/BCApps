// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Finance.VAT.Calculation;

using Microsoft.Purchases.Document;
using Microsoft.Sales.Document;
using Microsoft.Service.Document;

codeunit 10818 "Payment Discount VAT Context ES"
{
    [EventSubscriber(ObjectType::Table, Database::"Sales Line", 'OnAfterCalcVATAmountLines', '', false, false)]
    local procedure OnAfterCalcSalesVATAmountLines(var SalesHeader: Record "Sales Header"; var SalesLine: Record "Sales Line"; var VATAmountLine: Record "VAT Amount Line"; QtyType: Option General,Invoicing,Shipping)
    begin
        VATAmountLine.SetPaymentDiscountContext(SalesHeader."Payment Discount Context ID");
    end;

    [EventSubscriber(ObjectType::Table, Database::"Purchase Line", 'OnAfterCalcVATAmountLines', '', false, false)]
    local procedure OnAfterCalcPurchaseVATAmountLines(var PurchHeader: Record "Purchase Header"; var PurchLine: Record "Purchase Line"; var VATAmountLine: Record "VAT Amount Line"; QtyType: Option General,Invoicing,Shipping)
    begin
        VATAmountLine.SetPaymentDiscountContext(PurchHeader."Payment Discount Context ID");
    end;

    [EventSubscriber(ObjectType::Table, Database::"Service Line", 'OnAfterCalcVATAmountLines', '', false, false)]
    local procedure OnAfterCalcServiceVATAmountLines(var ServHeader: Record "Service Header"; var ServiceLine: Record "Service Line"; var VATAmountLine: Record "VAT Amount Line"; QtyType: Option General,Invoicing,Shipping,Consuming)
    begin
        VATAmountLine.SetPaymentDiscountContext(ServHeader."Payment Discount Context ID");
    end;
}
