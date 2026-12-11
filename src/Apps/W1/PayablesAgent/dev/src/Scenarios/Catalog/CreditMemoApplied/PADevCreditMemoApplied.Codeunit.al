// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

/// <summary>
/// Credit note for a posted invoice. The invoice the credit note quotes is a posted invoice fixture (posted with BC, so its vendor ledger entry is open).
/// What distinguishes its variants is the interface "PADev Credit Memo Variant" (one codeunit per variant in Variants/, the enum of the
/// same name lists them); this codeunit delegates what differs to the variant.
/// PDFs: tools/dev-scenarios-pdf-gen/scenarios/credit_memo_applied.py.
/// </summary>
codeunit 133380 "PADev Credit Memo Applied" implements "PADev Scenario"
{
    Access = Internal;

    var
        UnknownVariantErr: Label 'Credit note for a posted invoice has no variant ''%1''.', Comment = '%1 = variant code', Locked = true;

    procedure GetDescription(): Text
    begin
        exit('A credit note from a known vendor for part of an invoice that was posted; the credit note quotes the invoice.');
    end;

    procedure GetExpectedBehavior(): Text
    begin
        exit('Recognizes the document as a credit note and creates a purchase credit memo (not an invoice) for the vendor, related to the posted invoice it refers to.');
    end;

    procedure GetVariants(var Variant: Record "PADev Scenario Variant" temporary)
    var
        Impl: Interface "PADev Credit Memo Variant";
        Ordinal: Integer;
    begin
        foreach Ordinal in Enum::"PADev Credit Memo Variant".Ordinals() do begin
            Impl := Enum::"PADev Credit Memo Variant".FromInteger(Ordinal);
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
        PurchaseDocuments: Codeunit "PADev Purch. Doc. Side Effect";
        Vendor: Codeunit "PADev Vendor Fixture";
        A4Paper: Codeunit "PADev Item Fixture";
        DeskLamp: Codeunit "PADev Item Fixture";
        PostedInvoice: Codeunit "PADev Posted Invoice Fixture";
    begin
        Vendor := Library.SunshineVendor();
        A4Paper := Library.ItemA4Paper();
        DeskLamp := Library.ItemDeskLamp();
        PostedInvoice
            .Init(Vendor, 'SOS-10180', CalcDate('<-1M>', WorkDate()))
            .AddItemLine(A4Paper, 20, 4.5)
            .AddItemLine(DeskLamp, 4, 39);
        Declarations
            .AddFixture(Vendor)
            .AddFixture(A4Paper)
            .AddFixture(DeskLamp)
            .AddFixture(PostedInvoice)
            .AddSideEffect(PurchaseDocuments.ForVendor(Vendor));
    end;

    /// <summary>Variant code = enum value name.</summary>
    local procedure ForVariant(VariantCode: Code[20]): Interface "PADev Credit Memo Variant"
    var
        Ordinal: Integer;
    begin
        foreach Ordinal in Enum::"PADev Credit Memo Variant".Ordinals() do
            if CodeOf(Ordinal) = VariantCode then
                exit(Enum::"PADev Credit Memo Variant".FromInteger(Ordinal));
        Error(UnknownVariantErr, VariantCode);
    end;

    local procedure CodeOf(Ordinal: Integer): Code[20]
    var
        Names: List of [Text];
    begin
        Names := Enum::"PADev Credit Memo Variant".Names();
        exit(CopyStr(Names.Get(Enum::"PADev Credit Memo Variant".Ordinals().IndexOf(Ordinal)), 1, 20));
    end;
}
