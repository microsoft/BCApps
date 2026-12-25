// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.Security.AccessControl;

/// <summary>
/// Displays runtime-resolved plain-text information about a permission set.
/// </summary>
page 9804 "Permission Set About"
{
    Caption = 'About this permission set';
    DeleteAllowed = false;
    Editable = false;
    InsertAllowed = false;
    LinksAllowed = false;
    ModifyAllowed = false;
    PageType = Card;
    UsageCategory = None;

    layout
    {
        area(content)
        {
            group(General)
            {
                ShowCaption = false;
                field(AboutTitle; PermissionSetAboutTitle)
                {
                    ApplicationArea = All;
                    Caption = 'Title';
                    MultiLine = true;
                    ShowCaption = false;
                    ToolTip = 'Specifies the title provided for this permission set.';
                }
                field(AboutText; PermissionSetAboutText)
                {
                    ApplicationArea = All;
                    Caption = 'Description';
                    MultiLine = true;
                    ShowCaption = false;
                    ToolTip = 'Specifies additional information provided for this permission set.';
                }
                field(NoInformation; NoInformationLbl)
                {
                    ApplicationArea = All;
                    MultiLine = true;
                    ShowCaption = false;
                    Visible = not HasInformation;
                }
            }
        }
    }

    var
        PermissionSetAboutTitle: Text;
        PermissionSetAboutText: Text;
        HasInformation: Boolean;
        NoInformationLbl: Label 'No additional information is provided for this permission set.';

    /// <summary>
    /// Replaces the complete title and text displayed on the page.
    /// </summary>
    /// <param name="AboutTitle">The runtime-resolved title.</param>
    /// <param name="AboutText">The runtime-resolved text.</param>
    procedure SetAbout(AboutTitle: Text; AboutText: Text)
    begin
        PermissionSetAboutTitle := AboutTitle;
        PermissionSetAboutText := AboutText;
        HasInformation := (AboutTitle <> '') or (AboutText <> '');
    end;
}
