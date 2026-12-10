// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

/// <summary>
/// The default behavior of "PADev Scenario" (its Prepare body calls this) and the variants: the only way to get a
/// "PADev Scenario Variant" from a scenario (GetVariant, GetDefaultVariant, GetVariants, GetAllVariants).
/// A scenario that overrides Prepare calls PrepareDeclared(this, VariantCode) and adds its own steps.
/// </summary>
codeunit 133301 "PADev Scenario Preparation"
{
    Access = Internal;

    var
        UnknownVariantErr: Label 'Scenario %1 has no variant ''%2''.', Comment = '%1 = scenario, %2 = variant code', Locked = true;
        NoVariantsErr: Label 'Scenario %1 declares no variants: Variant.Add(...) in GetVariants.', Comment = '%1 = scenario description', Locked = true;
        BlankVariantCodeErr: Label 'Scenario %1 declares a variant without code.', Comment = '%1 = scenario description', Locked = true;

    /// <summary>Clean the company of everything the tools own, then create this variant's fixtures.</summary>
    procedure PrepareDeclared(Scenario: Interface "PADev Scenario"; VariantCode: Code[20])
    var
        Declarations: Codeunit "PADev Scenario Declarations";
    begin
        CleanCompany();
        Scenario.Declare(VariantCode, Declarations);
        Declarations.CreateFixtures();
    end;

    /// <summary>
    /// Removes everything the tools own: first what runs left (the run side effects of every variant of every
    /// scenario; they are found through the fixtures, so they go first), then every owned record of every fixture
    /// kind, dependents first.
    /// </summary>
    procedure CleanCompany()
    var
        AllDeclarations: Codeunit "PADev Scenario Declarations";
        Kind: Interface "PADev Fixture Kind";
        Kinds: List of [Integer];
        Index: Integer;
    begin
        DeclareAllVariants(AllDeclarations);
        AllDeclarations.CleanupSideEffects();
        Kinds := Enum::"PADev Fixture Kind".Ordinals();
        for Index := Kinds.Count() downto 1 do begin
            Kind := Enum::"PADev Fixture Kind".FromInteger(Kinds.Get(Index));
            Kind.DeleteAllOwned();
        end;
    end;

    /// <summary>Every variant of every scenario declares into the same declarations (only their side effects are used).</summary>
    local procedure DeclareAllVariants(var AllDeclarations: Codeunit "PADev Scenario Declarations")
    var
        TempVariant: Record "PADev Scenario Variant" temporary;
        Impl: Interface "PADev Scenario";
    begin
        GetAllVariants(TempVariant);
        if TempVariant.FindSet() then
            repeat
                Impl := TempVariant.Scenario;
                Impl.Declare(TempVariant."Code", AllDeclarations);
            until TempVariant.Next() = 0;
    end;

    /// <summary>The variants of one scenario, in order, with the cross-scenario fields filled. Adds to TempVariant (the parameter).</summary>
    procedure GetVariants(Scenario: Enum "PADev Scenario"; var TempVariant: Record "PADev Scenario Variant" temporary)
    var
        TempDeclared: Record "PADev Scenario Variant" temporary;
        Impl: Interface "PADev Scenario";
    begin
        Impl := Scenario;
        Impl.GetVariants(TempDeclared);
        CheckVariants(TempDeclared, Impl.GetDescription());
        if TempDeclared.FindSet() then
            repeat
                TempVariant := TempDeclared;
                TempVariant.Scenario := Scenario;
                TempVariant."PDF File Name" := CopyStr(Impl.GetPdfResourceName(TempDeclared."Code"), 1, MaxStrLen(TempVariant."PDF File Name"));
                TempVariant."Scenario Description" := CopyStr(Impl.GetDescription(), 1, MaxStrLen(TempVariant."Scenario Description"));
                TempVariant."Expected Behavior" := CopyStr(Impl.GetExpectedBehavior(), 1, MaxStrLen(TempVariant."Expected Behavior"));
                TempVariant.Insert();
            until TempDeclared.Next() = 0;
        TempVariant.SetCurrentKey(Scenario, "Sequence No.");
    end;

    procedure GetAllVariants(var TempVariant: Record "PADev Scenario Variant" temporary)
    var
        Ordinal: Integer;
    begin
        foreach Ordinal in Enum::"PADev Scenario".Ordinals() do
            GetVariants(Enum::"PADev Scenario".FromInteger(Ordinal), TempVariant);
        TempVariant.SetCurrentKey(Scenario, "Sequence No.");
    end;

    /// <summary>The variant (Scenario, VariantCode), with every field filled. Errors if the scenario has no such variant.</summary>
    procedure GetVariant(Scenario: Enum "PADev Scenario"; VariantCode: Code[20]; var ScenarioVariant: Record "PADev Scenario Variant" temporary)
    var
        TempVariant: Record "PADev Scenario Variant" temporary;
    begin
        GetVariants(Scenario, TempVariant);
        if not TempVariant.Get(Scenario, VariantCode) then
            Error(UnknownVariantErr, Scenario, VariantCode);
        ScenarioVariant := TempVariant;
    end;

    /// <summary>The first variant of the scenario, with every field filled.</summary>
    procedure GetDefaultVariant(Scenario: Enum "PADev Scenario"; var ScenarioVariant: Record "PADev Scenario Variant" temporary)
    var
        TempVariant: Record "PADev Scenario Variant" temporary;
    begin
        GetVariants(Scenario, TempVariant);
        TempVariant.FindFirst();
        ScenarioVariant := TempVariant;
    end;

    /// <summary>Checks the variants as GetVariants declared them: at least one, none without code (codes are unique by key).</summary>
    procedure CheckVariants(var TempVariant: Record "PADev Scenario Variant" temporary; ScenarioDescription: Text)
    begin
        TempVariant.Reset();
        if TempVariant.IsEmpty() then
            Error(NoVariantsErr, ScenarioDescription);
        TempVariant.SetRange("Code", '');
        if not TempVariant.IsEmpty() then
            Error(BlankVariantCodeErr, ScenarioDescription);
        TempVariant.Reset();
        TempVariant.SetCurrentKey(Scenario, "Sequence No.");
    end;
}
