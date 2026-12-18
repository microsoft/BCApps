// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

interface "PADev New Vendor Variant"
{
    Access = Internal;

    procedure GetCaption(): Text;

    procedure GetDescription(): Text;

    procedure GetCreatedVendor(var NewVendor: Codeunit "PADev New Vendor Side Effect")
    var
        Library: Codeunit "PADev Fixture Library";
    begin
        NewVendor := Library.FernhillCreatedVendor();
    end;

    procedure GetPdfResourceName(): Text
    begin
        exit('InvoiceNewVendor.BASE.pdf');
    end;
}
