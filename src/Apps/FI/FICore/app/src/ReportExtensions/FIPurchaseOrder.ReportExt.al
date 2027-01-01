// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Finance.FinancialReports;

using Microsoft.Purchases.Document;

reportextension 13528 "FI Purchase Order" extends Order
{
    rendering
    {
        layout(FIPurchaseOrder)
        {
            Type = RDLC;
            LayoutFile = './src/ReportExtensions/Layouts/Order.rdlc';
            Caption = 'Purchase Order FI (RDLC)';
        }
    }
}
