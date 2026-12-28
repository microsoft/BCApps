// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.CRM.Contact;

page 5067 "Contact Industry Groups"
{
    Caption = 'Contact Industry Groups';
    DataCaptionFields = "Contact No.";
    PageType = List;
    AboutTitle = 'About Contact Industry Groups';
    AboutText = 'Manage the industry groups assigned to a contact to classify contacts by the industry they work in.';
    SourceTable = "Contact Industry Group";

    layout
    {
        area(content)
        {
            repeater(Control1)
            {
                ShowCaption = false;
                field("Industry Group Code"; Rec."Industry Group Code")
                {
                    ApplicationArea = All;
                }
                field("Industry Group Description"; Rec."Industry Group Description")
                {
                    ApplicationArea = RelationshipMgmt;
                    DrillDown = false;
                }
            }
        }
        area(factboxes)
        {
            systempart(Control1900383207; Links)
            {
                ApplicationArea = RecordLinks;
                Visible = false;
            }
            systempart(Control1905767507; Notes)
            {
                ApplicationArea = Notes;
                Visible = false;
            }
        }
    }

    actions
    {
    }
}

