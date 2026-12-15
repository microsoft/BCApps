// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.AI.BusinessSkills;

/// <summary>
/// A named group of business skills. Skills that belong to no group are shown in the General group, which is not stored.
/// </summary>
/// <remarks>
/// Write through codeunit "Business Skill Group", which checks ownership and raises the change events.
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
            CalcFormula = count("Business Skill Group Member" where("Group Code" = field("Code")));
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
        key(PK; "Code")
        {
            Clustered = true;
        }
    }

    trigger OnInsert()
    var
        BusinessSkillGroupImpl: Codeunit "Business Skill Group Impl.";
    begin
        BusinessSkillGroupImpl.VerifyNotReserved(Rec.Code);
    end;

    trigger OnRename()
    var
        BusinessSkillGroupImpl: Codeunit "Business Skill Group Impl.";
    begin
        BusinessSkillGroupImpl.VerifyNotReserved(Rec.Code);
    end;
}
