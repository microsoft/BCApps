// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Finance.FinancialReports;

using Microsoft.Sales.History;

reportextension 13536 "FI Sales Shipment" extends "Sales - Shipment"
{
    rendering
    {
        layout(FISalesShipment)
        {
            Type = RDLC;
            LayoutFile = './src/ReportExtensions/Layouts/SalesShipment.rdlc';
            Caption = 'Sales Shipment FI (RDLC)';
        }
    }
}
