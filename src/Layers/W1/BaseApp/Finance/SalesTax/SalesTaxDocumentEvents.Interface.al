// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Finance.SalesTax;

interface "Sales Tax Document Events"
{
    Access = Internal;

    procedure BeforeApplyTaxDifference(var SalesTaxAmountLine: Record "Sales Tax Amount Line"; var IsHandled: Boolean);
    procedure BeforeApplyStoredDifference(var SalesTaxAmountLine: Record "Sales Tax Amount Line" temporary);
    procedure AfterCalculateMaximum(var SalesTaxAmountLine: Record "Sales Tax Amount Line" temporary; TaxDetail: Record "Tax Detail"; var MaxAmount: Decimal; var AddedTaxAmount: Decimal; TaxBaseAmount: Decimal);
    procedure BeforeCopyCalculatedLine(var SalesTaxAmountLine: Record "Sales Tax Amount Line" temporary; var TaxBaseAmount: Decimal; var AddedTaxAmount: Decimal; var TotalTaxAmount: Decimal);
    procedure BeforeInsertCalculatedLine(var CalculatedSalesTaxAmountLine: Record "Sales Tax Amount Line" temporary; var SalesTaxAmountLine: Record "Sales Tax Amount Line" temporary);
}
