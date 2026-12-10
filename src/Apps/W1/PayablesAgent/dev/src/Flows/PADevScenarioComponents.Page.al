// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

using Microsoft.Utilities;

/// <summary>The composition of a variant: its controlled fixtures and run side effects, with the state of the company now.</summary>
page 133302 "PADev Scenario Components"
{
    Caption = 'Composition';
    PageType = ListPart;
    SourceTable = "PADev Scenario Component";
    SourceTableTemporary = true;
    InsertAllowed = false;
    ModifyAllowed = false;
    DeleteAllowed = false;
    Editable = false;
    LinksAllowed = false;
    Extensible = false;

    layout
    {
        area(Content)
        {
            repeater(Components)
            {
                field("Component Type"; Rec."Component Type")
                {
                    ApplicationArea = All;
                    ToolTip = 'Specifies whether the line is a controlled fixture (data the variant relies on: Prepare makes it exist exactly like this) or a run side effect (what a run leaves behind: Prepare cleans it up).';
                }
                field(Description; Rec.Description)
                {
                    ApplicationArea = All;
                    ToolTip = 'Specifies the fixture or side effect. Select it to open the record, if there is one.';

                    trigger OnDrillDown()
                    begin
                        OpenRecord();
                    end;
                }
                field(Status; Rec.Status)
                {
                    ApplicationArea = All;
                    StyleExpr = Rec."Status Style";
                    ToolTip = 'Specifies the state of the company now: whether the fixture exists, or how many leftovers of the side effect Prepare would clean up.';
                }
                field(Details; Rec.Details)
                {
                    ApplicationArea = All;
                    ToolTip = 'Specifies the definition of the fixture: what Prepare makes the record look like.';
                }
                field("Fixture Key"; Rec."Fixture Key")
                {
                    ApplicationArea = All;
                    Visible = false;
                    ToolTip = 'Specifies the fixture key, the value of the Development Fixture Key field on the record.';
                }
            }
        }
    }

    internal procedure Load(ScenarioVariant: Record "PADev Scenario Variant" temporary)
    var
        Composition: Codeunit "PADev Scenario Composition";
    begin
        Composition.GetComposition(ScenarioVariant, Rec);
        CurrPage.Update(false);
    end;

    local procedure OpenRecord()
    var
        PageManagement: Codeunit "Page Management";
        RecRef: RecordRef;
    begin
        if Rec."Record Id".TableNo() = 0 then
            exit;
        if not RecRef.Get(Rec."Record Id") then
            exit;
        PageManagement.PageRun(RecRef);
    end;
}
