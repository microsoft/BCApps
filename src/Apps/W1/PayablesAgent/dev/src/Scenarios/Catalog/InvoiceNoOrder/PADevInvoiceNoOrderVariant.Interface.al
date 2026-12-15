// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

interface "PADev Invoice No Order Variant"
{
    Access = Internal;

    procedure GetCaption(): Text;

    procedure GetDescription(): Text;

    procedure GetVendor(var Vendor: Codeunit "PADev Vendor Fixture")
    var
        Library: Codeunit "PADev Fixture Library";
    begin
        Vendor := Library.SunshineVendor();
    end;

    procedure DeclareItems(var Declarations: Codeunit "PADev Scenario Declarations")
    var
        Library: Codeunit "PADev Fixture Library";
    begin
        Declarations
            .AddFixture(Library.ItemA4Paper())
            .AddFixture(Library.ItemDeskLamp());
    end;

    procedure DeclareOtherFixtures(var Declarations: Codeunit "PADev Scenario Declarations")
    begin
    end;

    procedure DeclareOtherRunSideEffects(var Declarations: Codeunit "PADev Scenario Declarations")
    begin
    end;

    procedure GetPdfResourceName(): Text
    begin
        exit('InvoiceNoOrder.BASE.pdf');
    end;
}
