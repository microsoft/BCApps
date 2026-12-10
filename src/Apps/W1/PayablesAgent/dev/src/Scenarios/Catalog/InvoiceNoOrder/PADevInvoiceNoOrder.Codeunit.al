// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

/// <summary>
/// Invoice from a known vendor (no order). What distinguishes its variants is the interface "PADev Invoice No Order Variant"
/// (one codeunit per variant in Variants/, the enum of the same name lists them); this codeunit only delegates to the
/// variant. PDFs: tools/dev-scenarios-pdf-gen/scenarios/invoice_no_order.py.
/// </summary>
codeunit 133330 "PADev Invoice No Order" implements "PADev Scenario"
{
    Access = Internal;

    var
        UnknownVariantErr: Label 'Invoice from a known vendor (no order) has no variant ''%1''.', Comment = '%1 = variant code', Locked = true;

    procedure GetDescription(): Text
    begin
        exit('An invoice from a vendor the company knows, for items the company knows, with no purchase order behind it.');
    end;

    procedure GetExpectedBehavior(): Text
    begin
        exit('Recognizes the existing vendor and creates a purchase invoice for it with the lines of the document, using the items the company already has. Nothing in the document should need the user''s help.');
    end;

    procedure GetVariants(var Variant: Record "PADev Scenario Variant" temporary)
    var
        Impl: Interface "PADev Invoice No Order Variant";
        Ordinal: Integer;
    begin
        foreach Ordinal in Enum::"PADev Invoice No Order Variant".Ordinals() do begin
            Impl := Enum::"PADev Invoice No Order Variant".FromInteger(Ordinal);
            Variant.Add(CodeOf(Ordinal), Impl.GetCaption(), Impl.GetDescription());
        end;
    end;

    procedure GetPdfResourceName(VariantCode: Code[20]): Text
    begin
        exit(ForVariant(VariantCode).GetPdfResourceName());
    end;

    procedure Declare(VariantCode: Code[20]; var Declarations: Codeunit "PADev Scenario Declarations")
    var
        PurchaseDocuments: Codeunit "PADev Purch. Doc. Side Effect";
        Vendor: Codeunit "PADev Vendor Fixture";
        Variant: Interface "PADev Invoice No Order Variant";
    begin
        Variant := ForVariant(VariantCode);
        Variant.GetVendor(Vendor);
        Declarations.AddFixture(Vendor);
        Variant.DeclareOtherFixtures(Declarations);
        Variant.DeclareItems(Declarations);
        Declarations.AddSideEffect(PurchaseDocuments.ForVendor(Vendor));
        Variant.DeclareOtherRunSideEffects(Declarations);
    end;

    /// <summary>Variant code = enum value name.</summary>
    local procedure ForVariant(VariantCode: Code[20]): Interface "PADev Invoice No Order Variant"
    var
        Ordinal: Integer;
    begin
        foreach Ordinal in Enum::"PADev Invoice No Order Variant".Ordinals() do
            if CodeOf(Ordinal) = VariantCode then
                exit(Enum::"PADev Invoice No Order Variant".FromInteger(Ordinal));
        Error(UnknownVariantErr, VariantCode);
    end;

    local procedure CodeOf(Ordinal: Integer): Code[20]
    var
        Names: List of [Text];
    begin
        Names := Enum::"PADev Invoice No Order Variant".Names();
        exit(CopyStr(Names.Get(Enum::"PADev Invoice No Order Variant".Ordinals().IndexOf(Ordinal)), 1, 20));
    end;
}
