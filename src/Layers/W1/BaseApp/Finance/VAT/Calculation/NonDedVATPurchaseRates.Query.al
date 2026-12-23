// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Finance.VAT.Calculation;

using Microsoft.Purchases.Document;

query 6265 "Non-Ded. VAT Purchase Rates"
{
    Caption = 'Non-Deductible VAT Purchase Rates';
    QueryType = Normal;
    Access = Internal;

    elements
    {
        dataitem(PurchaseLine; "Purchase Line")
        {
            filter(DocumentType; "Document Type")
            {
            }
            filter(DocumentNo; "Document No.")
            {
            }
            column(VATIdentifier; "VAT Identifier")
            {
            }
            column(MinimumRate; "Non-Deductible VAT %")
            {
                Method = Min;
            }
            column(MaximumRate; "Non-Deductible VAT %")
            {
                Method = Max;
            }
        }
    }
}
