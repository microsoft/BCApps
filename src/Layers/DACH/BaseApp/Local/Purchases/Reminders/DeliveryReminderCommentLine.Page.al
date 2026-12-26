#if not CLEAN30
// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Purchases.Document;

page 5005277 "Delivery Reminder Comment Line"
{
    ObsoleteState = Pending;
    ObsoleteReason = 'Moved to the Delivery Reminders app.';
    ObsoleteTag = '30.0';
    AutoSplitKey = true;
    Caption = 'Delivery Reminder Comment Line';
    DataCaptionFields = "Document Type", "No.";
    MultipleNewLines = true;
    PageType = List;
    SourceTable = "Delivery Reminder Comment Line";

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
        DeliveryRemindersMgt: Codeunit "Deliv. Reminders Feature Mgt.";

    trigger OnOpenPage()
    begin
        DeliveryRemindersMgt.CheckLegacyEnabled();
    end;
}
#endif
