// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

using Microsoft.Purchases.Document;
using Microsoft.Purchases.History;

/// <summary>
/// The purchase documents of a vendor fixture's current vendor, open and posted (e.g. the invoice the agent created in
/// a previous run, and what posting it produced): open documents of any type, posted invoices, credit memos, receipts
/// and return shipments. Owned documents (fixtures such as a purchase order or a posted invoice, and what they
/// posted) are not side effects. Deleted with their lines and without validation. Ledger entries (vendor, G/L, VAT,
/// item, value) stay: they only point to numbers Prepare never reuses.
/// </summary>
codeunit 133309 "PADev Purch. Doc. Side Effect" implements "PADev Run Side Effect"
{
    Access = Internal;

    var
        VendorFixture: Codeunit "PADev Vendor Fixture";
        PurchaseDocuments: Codeunit "PADev Purchase Documents";
        DescribeLbl: Label 'Purchase documents (open and posted) of %1', Comment = '%1 = vendor fixture description', Locked = true;

    procedure ForVendor(NewVendor: Codeunit "PADev Vendor Fixture"): Codeunit "PADev Purch. Doc. Side Effect"
    begin
        VendorFixture := NewVendor;
        exit(this);
    end;

    procedure Describe(): Text
    begin
        exit(StrSubstNo(DescribeLbl, VendorFixture.Describe()));
    end;

    procedure Find(var Found: List of [RecordId])
    var
        VendorNo: Code[20];
    begin
        if VendorFixture.TryGetNo(VendorNo) then
            FindForVendorNo(VendorNo, Found);
    end;

    procedure Delete(Found: RecordId)
    begin
        PurchaseDocuments.Delete(Found);
    end;

    /// <summary>The documents of any vendor that the tools don't own.</summary>
    procedure FindForVendorNo(VendorNo: Code[20]; var Found: List of [RecordId])
    var
        PurchaseHeader: Record "Purchase Header";
        PurchInvHeader: Record "Purch. Inv. Header";
        PurchCrMemoHdr: Record "Purch. Cr. Memo Hdr.";
        PurchRcptHeader: Record "Purch. Rcpt. Header";
        ReturnShipmentHeader: Record "Return Shipment Header";
    begin
        PurchaseHeader.SetRange("Buy-from Vendor No.", VendorNo);
        PurchaseHeader.SetRange("PADev Fixture Key", '');
        if PurchaseHeader.FindSet() then
            repeat
                Found.Add(PurchaseHeader.RecordId());
            until PurchaseHeader.Next() = 0;

        PurchInvHeader.SetRange("Buy-from Vendor No.", VendorNo);
        PurchInvHeader.SetRange("PADev Fixture Key", '');
        if PurchInvHeader.FindSet() then
            repeat
                Found.Add(PurchInvHeader.RecordId());
            until PurchInvHeader.Next() = 0;

        PurchCrMemoHdr.SetRange("Buy-from Vendor No.", VendorNo);
        PurchCrMemoHdr.SetRange("PADev Fixture Key", '');
        if PurchCrMemoHdr.FindSet() then
            repeat
                Found.Add(PurchCrMemoHdr.RecordId());
            until PurchCrMemoHdr.Next() = 0;

        PurchRcptHeader.SetRange("Buy-from Vendor No.", VendorNo);
        PurchRcptHeader.SetRange("PADev Fixture Key", '');
        if PurchRcptHeader.FindSet() then
            repeat
                Found.Add(PurchRcptHeader.RecordId());
            until PurchRcptHeader.Next() = 0;

        ReturnShipmentHeader.SetRange("Buy-from Vendor No.", VendorNo);
        ReturnShipmentHeader.SetRange("PADev Fixture Key", '');
        if ReturnShipmentHeader.FindSet() then
            repeat
                Found.Add(ReturnShipmentHeader.RecordId());
            until ReturnShipmentHeader.Next() = 0;
    end;
}
