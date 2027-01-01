// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Finance.FinancialReports;

using Microsoft.Purchases.Document;

reportextension 13527 "FI Blanket Purchase Order" extends "Blanket Purchase Order"
{
    rendering
    {
        layout(FIBlanketPurchaseOrder)
        {
            Type = RDLC;
            LayoutFile = './src/ReportExtensions/Layouts/BlanketPurchaseOrder.rdlc';
            Caption = 'Blanket Purchase Order FI (RDLC)';
        }
    }
}
