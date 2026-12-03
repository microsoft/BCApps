// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.ExpenseAgent;

query 7443 "EA Receipt Expense Cards"
{
    Access = Internal;
    QueryType = Normal;

    elements
    {
        dataitem(CardExpense; Expense)
        {
            DataItemTableFilter = Source = const(CorporateCard), "Credit Card Feed No." = filter(<> 0);

            filter(ExpenseUserNo; "Expense User No.") { }
            filter(ExpenseDate; "Expense Date") { }
            filter(ExpenseAmount; Amount) { }
            filter(CurrencyCode; "Currency Code") { }

            dataitem(CorpCard; "EA Corp Card")
            {
                DataItemLink = "Card Id" = CardExpense."Corporate Card Id";
                DataItemTableFilter = Blocked = const(false);
                SqlJoinType = InnerJoin;

                column(CardId; "Card Id") { }
                // Group repeated expenses into one row per card.
                column(ExpenseCount) { Method = Count; }
            }
        }
    }
}
