// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Finance.VAT.Calculation;

enum 6270 "Non-Ded. VAT Amount Type"
{
    Access = Internal;
    Extensible = false;

    value(0; VAT)
    {
        Caption = 'VAT';
    }
    value(1; NonDeductibleVAT)
    {
        Caption = 'Non-Deductible VAT';
    }
    value(2; InvoiceDiscount)
    {
        Caption = 'Invoice Discount';
    }
}
