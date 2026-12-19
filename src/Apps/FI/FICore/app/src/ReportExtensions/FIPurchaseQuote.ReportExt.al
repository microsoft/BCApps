// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Finance.FinancialReports;

using Microsoft.Purchases.Document;

reportextension 13529 "FI Purchase Quote" extends "Purchase - Quote"
{
    rendering
    {
        layout(FIPurchaseQuote)
        {
            Type = RDLC;
            LayoutFile = './src/ReportExtensions/Layouts/PurchaseQuote.rdlc';
            Caption = 'Purchase Quote FI (RDLC)';
        }
    }
}
