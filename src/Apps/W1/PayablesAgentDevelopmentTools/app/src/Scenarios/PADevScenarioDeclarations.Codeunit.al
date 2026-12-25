// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

codeunit 133302 "PADev Scenario Declarations"
{
    Access = Internal;

    var
        Fixtures: List of [Interface "PADev Controlled Fixture"];
        SideEffects: List of [Interface "PADev Run Side Effect"];
        DuplicateKeyErr: Label 'Fixture %1 is declared twice.', Comment = '%1 = fixture key', Locked = true;

    procedure AddFixture(Fixture: Interface "PADev Controlled Fixture"): Codeunit "PADev Scenario Declarations"
    begin
        Fixtures.Add(Fixture);
        exit(this);
    end;

    procedure AddSideEffect(SideEffect: Interface "PADev Run Side Effect"): Codeunit "PADev Scenario Declarations"
    begin
        SideEffects.Add(SideEffect);
        exit(this);
    end;

    procedure GetFixtures(var DeclaredFixtures: List of [Interface "PADev Controlled Fixture"])
    var
        Fixture: Interface "PADev Controlled Fixture";
    begin
        foreach Fixture in Fixtures do
            DeclaredFixtures.Add(Fixture);
    end;

    procedure GetSideEffects(var DeclaredSideEffects: List of [Interface "PADev Run Side Effect"])
    var
        SideEffect: Interface "PADev Run Side Effect";
    begin
        foreach SideEffect in SideEffects do
            DeclaredSideEffects.Add(SideEffect);
    end;

    procedure CreateFixtures()
    var
        Keys: List of [Text];
        Fixture: Interface "PADev Controlled Fixture";
    begin
        foreach Fixture in Fixtures do begin
            if Keys.Contains(Fixture.GetKey()) then
                Error(DuplicateKeyErr, Fixture.GetKey());
            Keys.Add(Fixture.GetKey());
        end;
        foreach Fixture in Fixtures do
            Fixture.Create();
    end;

    procedure CleanupSideEffects()
    var
        RecId: RecordId;
        SideEffect: Interface "PADev Run Side Effect";
        Found: List of [RecordId];
    begin
        foreach SideEffect in SideEffects do begin
            Clear(Found);
            SideEffect.Find(Found);
            foreach RecId in Found do
                SideEffect.Delete(RecId);
        end;
    end;
}
