// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Finance.SalesTax;

using Microsoft.Purchases.Document;
using Microsoft.Sales.Document;

interface "Sales Tax Document Line Events"
{
    Access = Internal;

    procedure SalesTaxFiltersSet(var TempSalesTaxAmountLine: Record "Sales Tax Amount Line" temporary);
    procedure SalesTaxJurisdictionSet(var TempSalesTaxAmountLine: Record "Sales Tax Amount Line" temporary; SalesLine: Record "Sales Line"; TaxAreaLine: Record "Tax Area Line");
    procedure BeforeInsertSalesTaxLine(var TempSalesTaxLine: Record "Sales Tax Amount Line" temporary; var SalesLine: Record "Sales Line");
    procedure BeforeModifySalesTaxLine(var TempSalesTaxAmountLine: Record "Sales Tax Amount Line" temporary; SalesLine: Record "Sales Line");
    procedure PurchaseTaxFiltersSet(var TempSalesTaxAmountLine: Record "Sales Tax Amount Line" temporary);
    procedure SalesLineFiltersSet(var SalesLine: Record "Sales Line"; var TempSalesTaxAmountLine: Record "Sales Tax Amount Line" temporary);
    procedure SalesTaxLineAmountSet(var TempSalesTaxLine: Record "Sales Tax Amount Line" temporary; SalesLine: Record "Sales Line"; SalesHeader: Record "Sales Header"; var Amount: Decimal);
    procedure SalesLineVATBaseAmountSet(var SalesLine: Record "Sales Line"; SalesHeader: Record "Sales Header");
    procedure BeforeFindSalesLineAmounts(var SalesLine: Record "Sales Line"; var TempSalesTaxAmountLine: Record "Sales Tax Amount Line" temporary);
    procedure SalesLineFinalVATBaseAmountSet(var SalesLine: Record "Sales Line"; SalesHeader: Record "Sales Header");
    procedure BeforeFindPurchaseLines(var PurchLine: Record "Purchase Line"; var TempSalesTaxAmountLine: Record "Sales Tax Amount Line" temporary);
    procedure PurchaseTaxLineAmountSet(var TempSalesTaxLine: Record "Sales Tax Amount Line" temporary; PurchLine: Record "Purchase Line"; PurchHeader: Record "Purchase Header"; var Amount: Decimal);
    procedure PurchaseLineVATBaseAmountSet(var PurchLine: Record "Purchase Line"; PurchHeader: Record "Purchase Header");
    procedure PurchaseLineVATPercentUpdated(var PurchLine: Record "Purchase Line"; PurchHeader: Record "Purchase Header");
    procedure BeforeFindPurchaseLineAmounts(var PurchLine: Record "Purchase Line"; var TempSalesTaxAmountLine: Record "Sales Tax Amount Line" temporary);
    procedure PurchaseLineFinalVATBaseAmountSet(var PurchLine: Record "Purchase Line"; PurchHeader: Record "Purchase Header");
}
