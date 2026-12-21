// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.ExpenseAgent;

enum 7456 "Expense Split Method"
{
    Caption = 'Expense Split Method';

    value(0; Percentage) { Caption = 'Percentage'; }
    value(1; Amount) { Caption = 'Amount'; }
}
