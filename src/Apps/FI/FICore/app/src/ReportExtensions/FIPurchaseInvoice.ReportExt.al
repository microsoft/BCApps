// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Finance.FinancialReports;

using Microsoft.Purchases.History;

reportextension 13531 "FI Purchase Invoice" extends "Purchase - Invoice"
{
    rendering
    {
        layout(FIPurchaseInvoice)
        {
            Type = RDLC;
            LayoutFile = './src/ReportExtensions/Layouts/PurchaseInvoice.rdlc';
            Caption = 'Purchase Invoice FI (RDLC)';
        }
    }
}
