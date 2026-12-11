// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

/// <summary>Skyline Telecom Ltd, October phone and broadband: six charges (line rental, plans, calls, roaming), order PADEV-PO-1002 with one line for the net total; utility layout.</summary>
codeunit 133372 "PADev UtilityBill Telecom" implements "PADev Utility Bill Variant"
{
    Access = Internal;

    procedure GetCaption(): Text
    begin
        exit('Phone and broadband');
    end;

    procedure GetDescription(): Text
    begin
        exit('Skyline Telecom Ltd, October phone and broadband: six charges (line rental, plans, calls, roaming), order PADEV-PO-1002 with one line for the net total; utility layout.');
    end;

    procedure GetVendor(var Vendor: Codeunit "PADev Vendor Fixture")
    var
        Library: Codeunit "PADev Fixture Library";
    begin
        Vendor := Library.SkylineVendor();
    end;

    procedure GetAccount(var Account: Codeunit "PADev G/L Account Fixture")
    var
        Library: Codeunit "PADev Fixture Library";
    begin
        Account := Library.AccountTelecom();
    end;

    procedure GetOrderLineDescription(): Text[100]
    begin
        exit('Telephone and broadband, October 2026');
    end;

    procedure GetOrderAmount(): Decimal
    begin
        exit(326.52);
    end;

    procedure GetPdfResourceName(): Text
    begin
        exit('InvoiceUtilityBill.TELECOM.pdf'); // bill SKY-30418-1026: 6 telecom charges, net 326.52
    end;
}
