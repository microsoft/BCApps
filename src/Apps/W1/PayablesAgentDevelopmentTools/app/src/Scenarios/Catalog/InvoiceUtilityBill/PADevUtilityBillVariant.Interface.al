// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

interface "PADev Utility Bill Variant"
{
    Access = Internal;

    procedure GetCaption(): Text;

    procedure GetDescription(): Text;

    procedure GetVendor(var Vendor: Codeunit "PADev Vendor Fixture")
    var
        Library: Codeunit "PADev Fixture Library";
    begin
        Vendor := Library.NorthgridVendor();
    end;

    procedure GetAccount(var Account: Codeunit "PADev G/L Account Fixture")
    var
        Library: Codeunit "PADev Fixture Library";
    begin
        Account := Library.AccountElectricity();
    end;

    procedure GetOrderLineDescription(): Text[100]
    begin
        exit('Electricity supply, October 2026');
    end;

    procedure GetOrderAmount(): Decimal
    begin
        exit(1547.03);
    end;

    procedure GetPdfResourceName(): Text
    begin
        exit('InvoiceUtilityBill.BASE.pdf');
    end;
}
