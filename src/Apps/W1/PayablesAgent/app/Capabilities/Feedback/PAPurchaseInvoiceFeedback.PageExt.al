// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

using Microsoft.Purchases.Document;

pageextension 3303 "PA Purchase Invoice Feedback" extends "Purchase Invoice"
{
    actions
    {
        addlast(processing)
        {
            action(PAProvideFeedback)
            {
                ApplicationArea = Basic, Suite;
                Caption = 'Provide Payables Agent feedback', Comment = 'Payables Agent is a term, and should not be translated.';
                ToolTip = 'Give feedback on how Payables Agent created this purchase invoice.', Comment = 'Payables Agent is a term, and should not be translated.';
                Image = Comment;
                Visible = PAFeedbackVisible;

                trigger OnAction()
                begin
                    PurchaseDocFeedback.RequestFeedback(Rec);
                end;
            }
        }
        addlast(Category_Process)
        {
            actionref(PAProvideFeedback_Promoted; PAProvideFeedback)
            {
            }
        }
    }

    trigger OnAfterGetCurrRecord()
    begin
        PAFeedbackVisible := PurchaseDocFeedback.IsAvailable(Rec);
    end;

    var
        PurchaseDocFeedback: Codeunit "PA Purchase Doc. Feedback";
        PAFeedbackVisible: Boolean;
}