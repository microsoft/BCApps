// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

/// <summary>
/// What distinguishes one "Invoice from a known vendor (no order)" from another. The default bodies are the BASE variant's
/// values: a variant implements only what it changes (plus its caption and description). The variants are listed by
/// the enum of the same name; its value names are the variant codes.
/// PDF side: tools/dev-scenarios-pdf-gen/scenarios/invoice_no_order.py (same codes; a variant there overrides the same way).
/// </summary>
interface "PADev Invoice No Order Variant"
{
    Access = Internal;

    procedure GetCaption(): Text;

    /// <summary>What this variant is about.</summary>
    procedure GetDescription(): Text;

    /// <summary>The vendor as BC knows it. A var parameter: a default body must not return a codeunit.</summary>
    procedure GetVendor(var Vendor: Codeunit "PADev Vendor Fixture")
    var
        Library: Codeunit "PADev Fixture Library";
    begin
        Vendor := Library.SunshineVendor();
    end;

    /// <summary>The items BC knows.</summary>
    procedure DeclareItems(var Declarations: Codeunit "PADev Scenario Declarations")
    var
        Library: Codeunit "PADev Fixture Library";
    begin
        Declarations
            .AddFixture(Library.ItemA4Paper())
            .AddFixture(Library.ItemDeskLamp());
    end;

    /// <summary>Other master data next to the vendor and the items. Default: none.</summary>
    procedure DeclareOtherFixtures(var Declarations: Codeunit "PADev Scenario Declarations")
    begin
    end;

    /// <summary>What runs may leave behind besides the purchase documents of the vendor. Default: none.</summary>
    procedure DeclareOtherRunSideEffects(var Declarations: Codeunit "PADev Scenario Declarations")
    begin
    end;

    /// <summary>The PDF sent to the agent: InvoiceNoOrder.&lt;CODE&gt;.pdf, or another variant's when only the BC data differs.</summary>
    procedure GetPdfResourceName(): Text
    begin
        exit('InvoiceNoOrder.BASE.pdf'); // invoice SOS-10231: 10 x A4 paper, 2 x desk lamp
    end;
}
