// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Purchases.DeliveryReminders;

page 11807 "Purch. Del. Rem. Comment Line"
{
    AutoSplitKey = true;
    Caption = 'Delivery Reminder Comment Line';
    DataCaptionFields = "Document Type", "No.";
    MultipleNewLines = true;
    PageType = List;
    SourceTable = "Purch. Del. Rem. Comment Line";

    layout
    {
        area(content)
        {
            repeater(Control1140000)
            {
                ShowCaption = false;
                field(Date; Rec.Date)
                {
                    ApplicationArea = Basic, Suite;
                    ToolTip = 'Specifies the date the comment was created.';
                }
                field(Comment; Rec.Comment)
                {
                    ApplicationArea = Basic, Suite;
                    ToolTip = 'Specifies the comment itself.';
                }
                field("Code"; Rec.Code)
                {
                    ApplicationArea = Basic, Suite;
                    ToolTip = 'Specifies a code for the comment.';
                    Visible = false;
                }
            }
        }
        area(factboxes)
        {
            systempart(Control1905767507; Notes)
            {
                ApplicationArea = Notes;
                Visible = true;
            }
        }
    }

    actions
    {
    }

    var
        DeliveryRemindersMgt: Codeunit "Delivery Reminders Mgt.";

    trigger OnOpenPage()
    begin
        DeliveryRemindersMgt.CheckEnabled();
    end;
}

