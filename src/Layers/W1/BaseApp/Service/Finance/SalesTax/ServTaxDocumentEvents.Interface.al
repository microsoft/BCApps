// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Finance.SalesTax;

using Microsoft.Service.Document;

interface "Serv. Tax Document Events"
{
    Access = Internal;

    procedure ServiceTaxFiltersSet(var TempSalesTaxAmountLine: Record "Sales Tax Amount Line" temporary);
    procedure ServiceTaxJurisdictionSet(var TempSalesTaxAmountLine: Record "Sales Tax Amount Line" temporary; ServiceLine: Record "Service Line"; TaxAreaLine: Record "Tax Area Line");
}
