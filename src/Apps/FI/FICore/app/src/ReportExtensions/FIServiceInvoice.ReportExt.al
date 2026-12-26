// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Finance.FinancialReports;

using Microsoft.Service.History;

reportextension 13540 "FI Service Invoice" extends "Service - Invoice"
{
    rendering
    {
        layout(FIServiceInvoice)
        {
            Type = RDLC;
            LayoutFile = './src/ReportExtensions/Layouts/ServiceInvoiceFI.rdlc';
            Caption = 'Service Invoice FI (RDLC)';
        }
    }
}
