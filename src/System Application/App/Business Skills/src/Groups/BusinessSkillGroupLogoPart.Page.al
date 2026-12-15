// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.AI.BusinessSkills;

/// <summary>
/// Shows and changes the logo of a skill group, which appears on its tile.
/// </summary>
page 4169 "Business Skill Group Logo Part"
{
    Caption = 'Logo';
    PageType = CardPart;
    SourceTable = "Business Skill Group";
    InsertAllowed = false;
    DeleteAllowed = false;
    ModifyAllowed = false;
    LinksAllowed = false;
    Extensible = false;
    InherentEntitlements = X;
    InherentPermissions = X;

    layout
    {
        area(Content)
        {
            field(Logo; Rec.Logo)
            {
                ApplicationArea = All;
                ShowCaption = false;
            }
        }
    }

    actions
    {
        area(Processing)
        {
            action(ImportLogo)
            {
                ApplicationArea = All;
                Caption = 'Import';
                ToolTip = 'Import an image file as the logo of the group.';
                Image = Import;
                Enabled = CanChangeLogo;

                trigger OnAction()
                var
                    LogoImpl: Codeunit "Business Skill Logo Impl.";
                begin
                    LogoImpl.UploadGroupLogo(Rec.Code);
                    CurrPage.Update(false);
                end;
            }
            action(RemoveLogo)
            {
                ApplicationArea = All;
                Caption = 'Remove';
                ToolTip = 'Remove the logo of the group.';
                Image = Delete;
                Enabled = CanChangeLogo;

                trigger OnAction()
                begin
                    if not Confirm(RemoveLogoQst) then
                        exit;
                    GroupImpl.RemoveGroupLogo(Rec.Code, GroupImpl.GetModuleId());
                    CurrPage.Update(false);
                end;
            }
        }
    }

    trigger OnAfterGetCurrRecord()
    begin
        CanChangeLogo := (Rec.Code <> '') and GroupImpl.CanChangeGroupLogo(Rec.Code, GroupImpl.GetModuleId());
    end;

    var
        GroupImpl: Codeunit "Business Skill Group Impl.";
        CanChangeLogo: Boolean;
        RemoveLogoQst: Label 'Do you want to remove the logo?';
}
