// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

codeunit 133352 "PADev NewVendor Other Vendor" implements "PADev New Vendor Variant"
{
    Access = Internal;

    procedure GetCaption(): Text
    begin
        exit('Another unknown vendor');
    end;

    procedure GetDescription(): Text
    begin
        exit('Bluewater Signs Ltd (not in the company either): banners and business cards; sidebar layout.');
    end;

    procedure GetCreatedVendor(var NewVendor: Codeunit "PADev New Vendor Side Effect")
    var
        Library: Codeunit "PADev Fixture Library";
    begin
        NewVendor := Library.BluewaterCreatedVendor();
    end;

    procedure GetPdfResourceName(): Text
    begin
        exit('InvoiceNewVendor.OTHER-VENDOR.pdf');
    end;
}
