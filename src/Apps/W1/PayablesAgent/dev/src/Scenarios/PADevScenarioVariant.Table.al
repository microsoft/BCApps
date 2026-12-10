// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

/// <summary>
/// The cross-scenario view of a variant: what the UI (and later scripts) know about it. What a variant means for its
/// scenario lives in code next to the scenario (see interface "PADev Scenario").
/// A scenario fills only Code, Caption, Description (Add); "PADev Scenario Preparation".GetVariants fills the rest.
/// The variants of a scenario are a list (Sequence No.); the first one is the default.
/// </summary>
table 133300 "PADev Scenario Variant"
{
    Access = Internal;
    Caption = 'Development Scenario Variant';
    TableType = Temporary;
    DataClassification = SystemMetadata;

    fields
    {
        field(1; Scenario; Enum "PADev Scenario")
        {
            Caption = 'Scenario';
        }
        field(2; "Code"; Code[20])
        {
            Caption = 'Variant';
        }
        field(3; Caption; Text[100])
        {
            Caption = 'Caption';
        }
        field(4; Description; Text[250])
        {
            Caption = 'Description';
        }
        field(5; "Sequence No."; Integer)
        {
            Caption = 'Sequence No.';
        }
        field(6; "PDF File Name"; Text[250])
        {
            Caption = 'PDF';
        }
        field(7; "Scenario Description"; Text[250])
        {
            Caption = 'Scenario Description';
        }
        /// <summary>Scenario-level: the same for every variant of the scenario.</summary>
        field(8; "Expected Behavior"; Text[2048])
        {
            Caption = 'Expected Behavior';
        }
    }

    keys
    {
        key(PK; Scenario, "Code")
        {
            Clustered = true;
        }
        key(Ordered; Scenario, "Sequence No.")
        {
        }
    }

    var
        FullCaptionLbl: Label '%1 / %2', Comment = '%1 = scenario, %2 = variant caption', Locked = true;

    procedure Add(NewCode: Code[20]; NewCaption: Text; NewDescription: Text)
    var
        TempExisting: Record "PADev Scenario Variant" temporary;
    begin
        TempExisting.Copy(Rec, true);
        TempExisting.Reset();
        Rec.Init();
        Rec."Code" := NewCode;
        Rec.Caption := CopyStr(NewCaption, 1, MaxStrLen(Rec.Caption));
        Rec.Description := CopyStr(NewDescription, 1, MaxStrLen(Rec.Description));
        Rec."Sequence No." := TempExisting.Count() + 1;
        Rec.Insert();
    end;

    /// <summary>E.g. 'Invoice from a known vendor (no order) / Other vendor, four lines'.</summary>
    procedure FullCaption(): Text
    begin
        exit(StrSubstNo(FullCaptionLbl, Format(Rec.Scenario), Rec.Caption));
    end;
}
