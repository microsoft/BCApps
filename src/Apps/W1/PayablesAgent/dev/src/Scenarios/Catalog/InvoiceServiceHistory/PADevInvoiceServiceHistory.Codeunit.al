// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

/// <summary>
/// Invoice for services billed before. Accounts with meaningful names, and posted invoices of the vendor that show which service goes to which account.
/// What distinguishes its variants is the interface "PADev Service History Variant" (one codeunit per variant in Variants/, the enum of the
/// same name lists them); this codeunit delegates what differs to the variant.
/// PDFs: tools/dev-scenarios-pdf-gen/scenarios/invoice_service_history.py.
/// </summary>
codeunit 133340 "PADev Invoice Service History" implements "PADev Scenario"
{
    Access = Internal;

    var
        UnknownVariantErr: Label 'Invoice for services billed before has no variant ''%1''.', Comment = '%1 = variant code', Locked = true;

    procedure GetDescription(): Text
    begin
        exit('Services from a known vendor that has invoiced the same services before (its posted invoices are in the company).');
    end;

    procedure GetExpectedBehavior(): Text
    begin
        exit('Recognizes the existing vendor and creates a purchase invoice with the services on the document, filling the lines the way the vendor''s previous invoices were filled (e.g. a kind of service goes where it went before).');
    end;

    procedure GetVariants(var Variant: Record "PADev Scenario Variant" temporary)
    var
        Impl: Interface "PADev Service History Variant";
        Ordinal: Integer;
    begin
        foreach Ordinal in Enum::"PADev Service History Variant".Ordinals() do begin
            Impl := Enum::"PADev Service History Variant".FromInteger(Ordinal);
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
        ITSupport: Codeunit "PADev G/L Account Fixture";
        Software: Codeunit "PADev G/L Account Fixture";
        Travel: Codeunit "PADev G/L Account Fixture";
        PreviousInvoice: Codeunit "PADev Posted Invoice Fixture";
        LastInvoice: Codeunit "PADev Posted Invoice Fixture";
    begin
        Vendor := Library.KestrelVendor();
        ITSupport := Library.AccountITSupport();
        Software := Library.AccountSoftware();
        Travel := Library.AccountTravel();
        PreviousInvoice
            .Init(Vendor, 'KCS-2026-0871', CalcDate('<-2M>', WorkDate()))
            .AddGLLine(ITSupport, 'Managed IT support, monthly retainer', 1, 850)
            .AddGLLine(Software, 'Microsoft 365 Business Standard licences', 25, 10.3);
        LastInvoice
            .Init(Vendor, 'KCS-2026-0934', CalcDate('<-1M>', WorkDate()))
            .AddGLLine(ITSupport, 'Managed IT support, monthly retainer', 1, 850)
            .AddGLLine(Software, 'Microsoft 365 Business Standard licences', 26, 10.3)
            .AddGLLine(Travel, 'On-site engineer visit, travel', 1, 64.8);
        Declarations
            .AddFixture(Vendor)
            .AddFixture(ITSupport)
            .AddFixture(Software)
            .AddFixture(Travel)
            .AddFixture(PreviousInvoice)
            .AddFixture(LastInvoice)
            .AddSideEffect(PurchaseDocuments.ForVendor(Vendor));
    end;

    /// <summary>Variant code = enum value name.</summary>
    local procedure ForVariant(VariantCode: Code[20]): Interface "PADev Service History Variant"
    var
        Ordinal: Integer;
    begin
        foreach Ordinal in Enum::"PADev Service History Variant".Ordinals() do
            if CodeOf(Ordinal) = VariantCode then
                exit(Enum::"PADev Service History Variant".FromInteger(Ordinal));
        Error(UnknownVariantErr, VariantCode);
    end;

    local procedure CodeOf(Ordinal: Integer): Code[20]
    var
        Names: List of [Text];
    begin
        Names := Enum::"PADev Service History Variant".Names();
        exit(CopyStr(Names.Get(Enum::"PADev Service History Variant".Ordinals().IndexOf(Ordinal)), 1, 20));
    end;
}
