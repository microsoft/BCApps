// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Finance.SalesTax;

enum 402 "Sales Tax Calculation Mode"
{
    Extensible = false;

    value(0; Legacy) { Caption = 'Legacy'; }
    value(1; "US Document") { Caption = 'US document'; }
    value(2; "CA Document") { Caption = 'CA document'; }
}
