// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

using Microsoft.Purchases.Document;

pageextension 3341 "PA Credit Attention" extends "Purchase Credit Memos"
{
    views
    {
        addlast
        {
            view(PAWaitingForReview)
            {
                Caption = 'Waiting for review';
                Filters = where("PA Task ID" = filter(<> 0), "PA Needs Attention" = const(true), "PA Current Review" = const(true));
            }
            view(PANeedsHelp)
            {
                Caption = 'Needs help';
                Filters = where("PA Task ID" = filter(<> 0), "PA Needs Attention" = const(true), "PA Current Review" = const(false));
            }
        }
    }
}
