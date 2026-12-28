// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

codeunit 133360 "PADev Invoice Order Match" implements "PADev Scenario"
{
    Access = Internal;

    var
        UnknownVariantErr: Label 'Invoice for a received order has no variant ''%1''.', Comment = '%1 = variant code', Locked = true;

    procedure GetDescription(): Text
    begin
        exit('An invoice for a purchase order of a known vendor; the goods were received.');
    end;

    procedure GetExpectedBehavior(): Text
    begin
        exit('Relates the invoice to the vendor''s open purchase order and invoices what was received on it, so that the order gets invoiced, instead of creating lines unrelated to the order.');
    end;

    procedure GetVariants(var Variant: Record "PADev Scenario Variant" temporary)
    var
        Impl: Interface "PADev Order Match Variant";
        Ordinal: Integer;
    begin
        foreach Ordinal in Enum::"PADev Order Match Variant".Ordinals() do begin
            Impl := Enum::"PADev Order Match Variant".FromInteger(Ordinal);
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
        Chair: Codeunit "PADev Item Fixture";
        MonitorStand: Codeunit "PADev Item Fixture";
        PurchaseOrder: Codeunit "PADev Purch. Order Fixture";
    begin
        Vendor := Library.BrightlineVendor();
        Chair := Library.ItemErgonomicChair();
        MonitorStand := Library.ItemMonitorStand();
        PurchaseOrder
            .Init(Vendor, 'PADEV-PO-1001')
            .AddItemLine(Chair, 4, 189)
            .AddItemLine(MonitorStand, 6, 42)
            .SetReceived();
        Declarations
            .AddFixture(Vendor)
            .AddFixture(Chair)
            .AddFixture(MonitorStand)
            .AddFixture(PurchaseOrder)
            .AddSideEffect(PurchaseDocuments.ForVendor(Vendor));
    end;

    local procedure ForVariant(VariantCode: Code[20]): Interface "PADev Order Match Variant"
    var
        Ordinal: Integer;
    begin
        foreach Ordinal in Enum::"PADev Order Match Variant".Ordinals() do
            if CodeOf(Ordinal) = VariantCode then
                exit(Enum::"PADev Order Match Variant".FromInteger(Ordinal));
        Error(UnknownVariantErr, VariantCode);
    end;

    local procedure CodeOf(Ordinal: Integer): Code[20]
    var
        Names: List of [Text];
    begin
        Names := Enum::"PADev Order Match Variant".Names();
        exit(CopyStr(Names.Get(Enum::"PADev Order Match Variant".Ordinals().IndexOf(Ordinal)), 1, 20));
    end;
}
