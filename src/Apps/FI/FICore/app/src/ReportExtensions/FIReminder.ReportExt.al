// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Finance.FinancialReports;

using Microsoft.Sales.Reminder;

reportextension 13537 "FI Reminder" extends Reminder
{
    rendering
    {
        layout(FIReminder)
        {
            Type = RDLC;
            LayoutFile = './src/ReportExtensions/Layouts/Reminder.rdlc';
            Caption = 'Reminder FI (RDLC)';
        }
    }
}
