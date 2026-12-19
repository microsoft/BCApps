// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Finance.FinancialReports;

using Microsoft.Service.Document;

reportextension 13538 "FI Service Order" extends "Service Order"
{
    rendering
    {
        layout(FIServiceOrder)
        {
            Type = RDLC;
            LayoutFile = './src/ReportExtensions/Layouts/ServiceOrderFI.rdlc';
            Caption = 'Service Order FI (RDLC)';
        }
    }
}
