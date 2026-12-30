// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

using Microsoft.Purchases.Document;

pageextension 3343 "PA Credit Task" extends "Purchase Credit Memo"
{
    layout
    {
        addlast(General)
        {
            field(PANeedsAttention; Rec."PA Needs Attention")
            {
                ApplicationArea = All;
                Visible = HasTask;
                ToolTip = 'Specifies whether Payables Agent is waiting for a person on this credit memo.';
            }
        }
    }
    actions
    {
        addlast(Processing)
        {
            action(PAOpenAgentTask)
            {
                ApplicationArea = All;
                Caption = 'Open agent task';
                ToolTip = 'Opens the Payables Agent task that created this credit memo.';
                Image = View;
                Visible = HasTask;

                trigger OnAction()
                begin
                    Presentation.OpenDocumentTask(Rec.RecordId());
                end;
            }
        }
    }

    trigger OnAfterGetCurrRecord()
    var
        TaskId: BigInteger;
    begin
        HasTask := false;
        if not Rec.IsTemporary() and (Rec."PA Task ID" <> 0) then
            HasTask := Presentation.CanOpenDocumentTask(Rec.RecordId(), TaskId) and (TaskId = Rec."PA Task ID");
    end;

    var
        Presentation: Codeunit "PA Work Item Presentation";
        HasTask: Boolean;
}
