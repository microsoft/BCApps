#if not CLEANSCHEMA30
// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.ExpenseAgent;

enum 6916 "Expense Reports Grouping"
{
    Access = Internal;
    Caption = 'Expense Reports Grouping';
    ObsoleteReason = 'The expense agent no longer uses this enum.';
    ObsoleteState = Pending;
    ObsoleteTag = '30.0';

    value(0; "Trip + Period")
    {
        Caption = 'Trip + Period';
    }
}
#endif