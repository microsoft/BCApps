// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

/// <summary>
/// Invoice from an unknown vendor. The vendor is not a fixture: the one a run creates is a side effect, found by the name and VAT registration no. the document prints.
/// What distinguishes its variants is the interface "PADev New Vendor Variant" (one codeunit per variant in Variants/, the enum of the
/// same name lists them); this codeunit delegates what differs to the variant.
/// PDFs: tools/dev-scenarios-pdf-gen/scenarios/invoice_new_vendor.py.
/// </summary>
codeunit 133350 "PADev Invoice New Vendor" implements "PADev Scenario"
{
    Access = Internal;

    var
        UnknownVariantErr: Label 'Invoice from an unknown vendor has no variant ''%1''.', Comment = '%1 = variant code', Locked = true;

    procedure GetDescription(): Text
    begin
        exit('An invoice from a vendor the company doesn''t know, for items the company knows.');
    end;

    procedure GetExpectedBehavior(): Text
    begin
        exit('Doesn''t find the vendor and doesn''t settle for a different one: it involves the user, proposing to create the vendor from the details on the document. Once the vendor exists, it continues with the purchase invoice.');
    end;

    procedure GetVariants(var Variant: Record "PADev Scenario Variant" temporary)
    var
        Impl: Interface "PADev New Vendor Variant";
        Ordinal: Integer;
    begin
        foreach Ordinal in Enum::"PADev New Vendor Variant".Ordinals() do begin
            Impl := Enum::"PADev New Vendor Variant".FromInteger(Ordinal);
            Variant.Add(CodeOf(Ordinal), Impl.GetCaption(), Impl.GetDescription());
        end;
    end;

    procedure GetPdfResourceName(VariantCode: Code[20]): Text
    begin
        exit(ForVariant(VariantCode).GetPdfResourceName());
    end;

    procedure Declare(VariantCode: Code[20]; var Declarations: Codeunit "PADev Scenario Declarations")
    var
        Library: Codeunit "PADev Fixture Library";
        NewVendor: Codeunit "PADev New Vendor Side Effect";
        Variant: Interface "PADev New Vendor Variant";
    begin
        Variant := ForVariant(VariantCode);
        Variant.GetCreatedVendor(NewVendor);
        Declarations
            .AddFixture(Library.ItemBusinessCards())
            .AddFixture(Library.ItemFlyers())
            .AddFixture(Library.ItemRollUpBanner())
            .AddSideEffect(NewVendor);
    end;

    /// <summary>Variant code = enum value name.</summary>
    local procedure ForVariant(VariantCode: Code[20]): Interface "PADev New Vendor Variant"
    var
        Ordinal: Integer;
    begin
        foreach Ordinal in Enum::"PADev New Vendor Variant".Ordinals() do
            if CodeOf(Ordinal) = VariantCode then
                exit(Enum::"PADev New Vendor Variant".FromInteger(Ordinal));
        Error(UnknownVariantErr, VariantCode);
    end;

    local procedure CodeOf(Ordinal: Integer): Code[20]
    var
        Names: List of [Text];
    begin
        Names := Enum::"PADev New Vendor Variant".Names();
        exit(CopyStr(Names.Get(Enum::"PADev New Vendor Variant".Ordinals().IndexOf(Ordinal)), 1, 20));
    end;
}
