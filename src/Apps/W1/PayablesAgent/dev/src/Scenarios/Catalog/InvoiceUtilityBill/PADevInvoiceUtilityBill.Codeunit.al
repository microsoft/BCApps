// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

codeunit 133370 "PADev Invoice Utility Bill" implements "PADev Scenario"
{
    Access = Internal;

    var
        UnknownVariantErr: Label 'Utility bill for a one-line order has no variant ''%1''.', Comment = '%1 = variant code', Locked = true;

    procedure GetDescription(): Text
    begin
        exit('A utility bill with many charges for a received order of the same amount that has a single line.');
    end;

    procedure GetExpectedBehavior(): Text
    begin
        exit('Relates the bill to the vendor''s open order and invoices the order''s line, rather than ignoring the order. How the bill''s charges end up on the invoice is up to the agent.');
    end;

    procedure GetVariants(var Variant: Record "PADev Scenario Variant" temporary)
    var
        Impl: Interface "PADev Utility Bill Variant";
        Ordinal: Integer;
    begin
        foreach Ordinal in Enum::"PADev Utility Bill Variant".Ordinals() do begin
            Impl := Enum::"PADev Utility Bill Variant".FromInteger(Ordinal);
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
        Account: Codeunit "PADev G/L Account Fixture";
        PurchaseOrder: Codeunit "PADev Purch. Order Fixture";
        Variant: Interface "PADev Utility Bill Variant";
    begin
        Variant := ForVariant(VariantCode);
        Variant.GetVendor(Vendor);
        Variant.GetAccount(Account);
        PurchaseOrder
            .Init(Vendor, 'PADEV-PO-1002')
            .AddGLLine(Account, Variant.GetOrderLineDescription(), 1, Variant.GetOrderAmount())
            .SetReceived();
        Declarations
            .AddFixture(Vendor)
            .AddFixture(Account)
            .AddFixture(PurchaseOrder)
            .AddSideEffect(PurchaseDocuments.ForVendor(Vendor));
    end;

    local procedure ForVariant(VariantCode: Code[20]): Interface "PADev Utility Bill Variant"
    var
        Ordinal: Integer;
    begin
        foreach Ordinal in Enum::"PADev Utility Bill Variant".Ordinals() do
            if CodeOf(Ordinal) = VariantCode then
                exit(Enum::"PADev Utility Bill Variant".FromInteger(Ordinal));
        Error(UnknownVariantErr, VariantCode);
    end;

    local procedure CodeOf(Ordinal: Integer): Code[20]
    var
        Names: List of [Text];
    begin
        Names := Enum::"PADev Utility Bill Variant".Names();
        exit(CopyStr(Names.Get(Enum::"PADev Utility Bill Variant".Ordinals().IndexOf(Ordinal)), 1, 20));
    end;
}
