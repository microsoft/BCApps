// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Finance.FinancialReports;

using Microsoft.Purchases.History;

reportextension 13532 "FI Purchase Receipt" extends "Purchase - Receipt"
{
    rendering
    {
        layout(FIPurchaseReceipt)
        {
            Type = RDLC;
            LayoutFile = './src/ReportExtensions/Layouts/PurchaseReceipt.rdlc';
            Caption = 'Purchase Receipt FI (RDLC)';
        }
    }
}
