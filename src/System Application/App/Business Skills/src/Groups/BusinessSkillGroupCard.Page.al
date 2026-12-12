// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.AI.BusinessSkills;

/// <summary>
/// Creates and edits a business skill group. The page writes through "Business Skill Group Impl." so that ownership is checked
/// and the group events are raised.
/// </summary>
page 4164 "Business Skill Group Card"
{
    PageType = Card;
    Caption = 'Business Skill Group';
    SourceTable = "Business Skill Group";
    DataCaptionFields = "Code", Name;
    Extensible = true;
    InherentEntitlements = X;
    InherentPermissions = X;

    layout
    {
        area(Content)
        {
            group(General)
            {
                Caption = 'General';

                field("Code"; Rec.Code)
                {
                    Editable = IsNew;
                }
                field(Name; Rec.Name)
                {
                    Editable = CanEdit;
                }
                field(Description; Rec.Description)
                {
                    Editable = CanEdit;
                    MultiLine = true;
                }
                field("No. of Skills"; Rec."No. of Skills") { }
            }
        }
    }

    trigger OnAfterGetCurrRecord()
    var
        ChangeError: Text;
    begin
        IsNew := Rec.Code = '';
        CanEdit := IsNew or BusinessSkillGroupImpl.CanChangeGroup(Rec, BusinessSkillGroupImpl.GetModuleId(), ChangeError);
    end;

    trigger OnNewRecord(BelowxRec: Boolean)
    begin
        IsNew := true;
        CanEdit := true;
    end;

    trigger OnInsertRecord(BelowxRec: Boolean): Boolean
    begin
        BusinessSkillGroupImpl.CreateGroup(Rec.Code, Rec.Name, Rec.Description, BusinessSkillGroupImpl.GetModuleId());
        Rec.Get(Rec.Code);
        IsNew := false;
        exit(false);
    end;

    trigger OnModifyRecord(): Boolean
    begin
        BusinessSkillGroupImpl.UpdateGroup(Rec.Code, Rec.Name, Rec.Description, BusinessSkillGroupImpl.GetModuleId());
        Rec.Get(Rec.Code);
        exit(false);
    end;

    trigger OnDeleteRecord(): Boolean
    begin
        BusinessSkillGroupImpl.DeleteGroup(Rec.Code, BusinessSkillGroupImpl.GetModuleId());
        exit(false);
    end;

    var
        BusinessSkillGroupImpl: Codeunit "Business Skill Group Impl.";
        IsNew: Boolean;
        CanEdit: Boolean;
}
