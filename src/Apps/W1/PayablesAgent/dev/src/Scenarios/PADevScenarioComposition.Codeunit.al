// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

/// <summary>
/// What a variant is made of: its own declarations, in declaration order (controlled fixtures, then run side
/// effects), each with the state of the company now. Read only: nothing is prepared or cleaned up.
/// </summary>
codeunit 133311 "PADev Scenario Composition"
{
    Access = Internal;

    var
        PresentLbl: Label 'Present', Locked = true;
        NotPreparedLbl: Label 'Not prepared', Locked = true;
        CleanLbl: Label 'Clean', Locked = true;
        LeftoversLbl: Label '%1 to clean up', Comment = '%1 = number of records', Locked = true;
        UnknownLbl: Label 'Unknown', Locked = true;

    procedure GetComposition(ScenarioVariant: Record "PADev Scenario Variant" temporary; var TempComponent: Record "PADev Scenario Component" temporary)
    var
        Declarations: Codeunit "PADev Scenario Declarations";
        Impl: Interface "PADev Scenario";
        FixtureList: List of [Interface "PADev Controlled Fixture"];
        SideEffectList: List of [Interface "PADev Run Side Effect"];
        Fixture: Interface "PADev Controlled Fixture";
        SideEffect: Interface "PADev Run Side Effect";
    begin
        TempComponent.Reset();
        TempComponent.DeleteAll();
        Impl := ScenarioVariant.Scenario;
        Impl.Declare(ScenarioVariant."Code", Declarations);

        Declarations.GetFixtures(FixtureList);
        foreach Fixture in FixtureList do
            AddFixture(TempComponent, Fixture);
        Declarations.GetSideEffects(SideEffectList);
        foreach SideEffect in SideEffectList do
            AddSideEffect(TempComponent, SideEffect);
        if TempComponent.FindFirst() then;
    end;

    local procedure AddFixture(var TempComponent: Record "PADev Scenario Component" temporary; Fixture: Interface "PADev Controlled Fixture")
    var
        RecId: RecordId;
    begin
        NewLine(TempComponent, TempComponent."Component Type"::"Controlled Fixture", Fixture.Describe(), Fixture.GetDetails());
        TempComponent."Fixture Key" := Fixture.GetKey();
        if Fixture.TryGetRecordId(RecId) then begin
            TempComponent."Record Id" := RecId;
            SetStatus(TempComponent, PresentLbl, 'Favorable');
        end else
            SetStatus(TempComponent, NotPreparedLbl, 'Attention');
        TempComponent.Insert();
    end;

    local procedure AddSideEffect(var TempComponent: Record "PADev Scenario Component" temporary; SideEffect: Interface "PADev Run Side Effect")
    var
        Found: List of [RecordId];
    begin
        NewLine(TempComponent, TempComponent."Component Type"::"Run Side Effect", SideEffect.Describe(), '');
        if not TryFind(SideEffect, Found) then
            SetStatus(TempComponent, UnknownLbl, 'Subordinate')
        else
            if Found.Count() = 0 then
                SetStatus(TempComponent, CleanLbl, 'Subordinate')
            else begin
                SetStatus(TempComponent, StrSubstNo(LeftoversLbl, Found.Count()), 'Attention');
                TempComponent."Record Id" := Found.Get(1);
            end;
        TempComponent.Insert();
    end;

    local procedure NewLine(var TempComponent: Record "PADev Scenario Component" temporary; ComponentType: Option; Description: Text; Details: Text)
    var
        TempLastLine: Record "PADev Scenario Component" temporary;
    begin
        TempLastLine.Copy(TempComponent, true);
        TempLastLine.Reset();
        TempComponent.Init();
        TempComponent."Line No." := 10000;
        if TempLastLine.FindLast() then
            TempComponent."Line No." := TempLastLine."Line No." + 10000;
        TempComponent."Component Type" := ComponentType;
        TempComponent.Description := CopyStr(Description, 1, MaxStrLen(TempComponent.Description));
        TempComponent.Details := CopyStr(Details, 1, MaxStrLen(TempComponent.Details));
    end;

    local procedure SetStatus(var TempComponent: Record "PADev Scenario Component" temporary; Status: Text; Style: Text)
    begin
        TempComponent.Status := CopyStr(Status, 1, MaxStrLen(TempComponent.Status));
        TempComponent."Status Style" := CopyStr(Style, 1, MaxStrLen(TempComponent."Status Style"));
    end;

    [TryFunction]
    local procedure TryFind(SideEffect: Interface "PADev Run Side Effect"; var Found: List of [RecordId])
    begin
        SideEffect.Find(Found);
    end;
}
