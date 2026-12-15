// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

codeunit 133332 "PADev InvNoOrder Other Vendor" implements "PADev Invoice No Order Variant"
{
    Access = Internal;

    procedure GetCaption(): Text
    begin
        exit('Other vendor, four lines');
    end;

    procedure GetDescription(): Text
    begin
        exit('Brightline Furniture Ltd instead of Sunshine, four known items, another invoice layout (sidebar).');
    end;

    procedure GetVendor(var Vendor: Codeunit "PADev Vendor Fixture")
    var
        Library: Codeunit "PADev Fixture Library";
    begin
        Vendor := Library.BrightlineVendor();
    end;

    procedure DeclareItems(var Declarations: Codeunit "PADev Scenario Declarations")
    var
        Library: Codeunit "PADev Fixture Library";
    begin
        Declarations
            .AddFixture(Library.ItemErgonomicChair())
            .AddFixture(Library.ItemMonitorStand())
            .AddFixture(Library.ItemDeskOrganiser())
            .AddFixture(Library.ItemCableTray());
    end;

    procedure GetPdfResourceName(): Text
    begin
        exit('InvoiceNoOrder.OTHER-VENDOR.pdf');
    end;
}
