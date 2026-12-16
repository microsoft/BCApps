// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.AI.BusinessSkills;

/// <summary>
/// A named group of business skills. The General group, with the reserved code GENERAL and no owning app, is created when it is
/// missing and cannot be deleted. Skills that belong to no other group are in the General group; it has no member records.
/// </summary>
/// <remarks>
/// A group is identified by its ID, which never changes. The code is unique per owning app: groups created from the Business
/// Skills pages or by importing files have no owning app and are unique among themselves, and the groups of an app are unique
/// among that app's groups. Write through codeunit "Business Skill Group", which checks ownership and raises the change events.
/// </remarks>
table 4162 "Business Skill Group"
{
    Caption = 'Business Skill Group';
    DataPerCompany = false;
    ReplicateData = false;
    DataClassification = CustomerContent;
    InherentPermissions = RIMDX;
    InherentEntitlements = RIMDX;

    fields
    {
        /// <summary>
        /// The ID of the group, assigned when the group is created. It does not change when the code of the group changes.
        /// </summary>
        field(7; ID; Integer)
        {
            Caption = 'ID';
            ToolTip = 'Specifies the ID of the skill group.';
            DataClassification = SystemMetadata;
            AutoIncrement = true;
            Editable = false;
        }
        field(1; "Code"; Code[20])
        {
            Caption = 'Code';
            ToolTip = 'Specifies the code of the skill group.';
            NotBlank = true;
        }
        field(2; Name; Text[100])
        {
            Caption = 'Name';
            ToolTip = 'Specifies the name of the skill group.';
        }
        field(3; Description; Text[2048])
        {
            Caption = 'Description';
            ToolTip = 'Specifies what the skills in the group are used for.';
        }
        /// <summary>
        /// The app that created the group. Empty for groups created by users. Only the owning app can change or delete its group
        /// while the app is installed.
        /// </summary>
        field(4; "Owning App ID"; Guid)
        {
            Caption = 'Owning App ID';
            ToolTip = 'Specifies the app that created the group.';
            DataClassification = SystemMetadata;
            Editable = false;
        }
        field(5; "No. of Skills"; Integer)
        {
            Caption = 'No. of Skills';
            ToolTip = 'Specifies the number of skills in the group.';
            FieldClass = FlowField;
            CalcFormula = count("Business Skill Group Member" where("Group ID" = field(ID)));
            Editable = false;
        }
        field(6; Logo; Media)
        {
            Caption = 'Logo';
            ToolTip = 'Specifies the logo of the skill group, which is shown on its tile.';
        }
    }

    keys
    {
        key(PK; ID)
        {
            Clustered = true;
        }
        key(CodeApp; "Code", "Owning App ID")
        {
            Unique = true;
        }
    }

    trigger OnInsert()
    var
        BusinessSkillGroupImpl: Codeunit "Business Skill Group Impl.";
    begin
        BusinessSkillGroupImpl.VerifyNotReserved(Rec.Code);
    end;

    trigger OnModify()
    var
        BusinessSkillGroupImpl: Codeunit "Business Skill Group Impl.";
    begin
        BusinessSkillGroupImpl.VerifyCodeChange(Rec);
    end;

    trigger OnDelete()
    var
        BusinessSkillGroupImpl: Codeunit "Business Skill Group Impl.";
    begin
        BusinessSkillGroupImpl.VerifyNotGeneralDelete(Rec);
    end;
}
