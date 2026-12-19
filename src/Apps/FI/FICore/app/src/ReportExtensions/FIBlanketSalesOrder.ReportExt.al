// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Finance.FinancialReports;

using Microsoft.Sales.Document;

reportextension 13534 "FI Blanket Sales Order" extends "Blanket Sales Order"
{
    rendering
    {
        layout(FIBlanketSalesOrder)
        {
            Type = RDLC;
            LayoutFile = './src/ReportExtensions/Layouts/BlanketSalesOrder.rdlc';
            Caption = 'Blanket Sales Order FI (RDLC)';
        }
    }
}
