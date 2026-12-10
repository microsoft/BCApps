// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

using Microsoft.Purchases.Document;
using Microsoft.Purchases.History;

/// <summary>
/// A posted purchase invoice of a vendor fixture: history (how the vendor's invoices were filled before) or what a
/// credit note refers to. Made with BC's posting, so ledger entries exist (e.g. an open vendor ledger entry to apply
/// to). Identity: vendor + vendor invoice No. (what the vendor's documents quote).
/// Create: posted documents can't change, so an existing one is kept (Prepare starts from a clean company anyway).
/// Kind-level DeleteAllOwned ("Posted Purchase Document"): every owned posted purchase document (invoices, credit
/// memos, receipts, return shipments), including what owned purchase orders posted. Ledger entries stay.
/// </summary>
codeunit 133315 "PADev Posted Invoice Fixture" implements "PADev Controlled Fixture", "PADev Fixture Kind"
{
    Access = Internal;

    var
        TempLineSpec: Record "PADev Purch. Line Spec" temporary;
        VendorFixture: Codeunit "PADev Vendor Fixture";
        FixtureKey: Codeunit "PADev Fixture Key";
        PurchaseDocuments: Codeunit "PADev Purchase Documents";
        VendorInvoiceNo: Code[35];
        PostingDate: Date;
        NotInitializedErr: Label 'Posted invoice fixture used before Init.', Locked = true;
        DescribeLbl: Label 'Posted invoice %1 of %2', Comment = '%1 = vendor invoice no., %2 = vendor fixture description', Locked = true;

    #region Configuration
    /// <summary>PostingDate: e.g. CalcDate('&lt;-1M&gt;', WorkDate()).</summary>
    procedure Init(Vendor: Codeunit "PADev Vendor Fixture"; NewVendorInvoiceNo: Code[35]; NewPostingDate: Date): Codeunit "PADev Posted Invoice Fixture"
    begin
        VendorFixture := Vendor;
        VendorInvoiceNo := NewVendorInvoiceNo;
        PostingDate := NewPostingDate;
        exit(this);
    end;

    procedure AddItemLine(Item: Codeunit "PADev Item Fixture"; Quantity: Decimal; UnitCost: Decimal): Codeunit "PADev Posted Invoice Fixture"
    begin
        TempLineSpec.AddLine("Purchase Line Type"::Item, Item.GetKey(), Item.Describe(), '', Quantity, UnitCost);
        exit(this);
    end;

    procedure AddGLLine(Account: Codeunit "PADev G/L Account Fixture"; Description: Text[100]; Quantity: Decimal; UnitCost: Decimal): Codeunit "PADev Posted Invoice Fixture"
    begin
        TempLineSpec.AddLine("Purchase Line Type"::"G/L Account", Account.GetKey(), Account.Describe(), Description, Quantity, UnitCost);
        exit(this);
    end;
    #endregion

    #region PADev Controlled Fixture
    procedure GetKey(): Text[250]
    begin
        if VendorInvoiceNo = '' then
            Error(NotInitializedErr);
        exit(FixtureKey.Compose('POSTED PURCHASE INVOICE', VendorFixture.GetName() + '/' + VendorInvoiceNo));
    end;

    procedure Describe(): Text
    begin
        exit(StrSubstNo(DescribeLbl, VendorInvoiceNo, VendorFixture.Describe()));
    end;

    procedure GetDetails(): Text
    begin
        exit('Vendor invoice No.: ' + VendorInvoiceNo + ', posted on ' + Format(PostingDate) + FixtureKey.Lf() +
            'Vendor: ' + VendorFixture.GetName() +
            PurchaseDocuments.GetLineDetails(TempLineSpec));
    end;

    procedure TryGetRecordId(var RecId: RecordId): Boolean
    var
        PurchInvHeader: Record "Purch. Inv. Header";
    begin
        PurchInvHeader.SetRange("PADev Fixture Key", GetKey());
        if not PurchInvHeader.FindFirst() then
            exit(false);
        RecId := PurchInvHeader.RecordId();
        exit(true);
    end;

    procedure Create()
    var
        PurchaseHeader: Record "Purchase Header";
        RecId: RecordId;
    begin
        if TryGetRecordId(RecId) then
            exit;
        PurchaseDocuments.CreateHeader(PurchaseHeader, PurchaseHeader."Document Type"::Invoice, '', VendorFixture.GetNo(), PostingDate, GetKey());
        PurchaseHeader."Vendor Invoice No." := VendorInvoiceNo;
        PurchaseHeader.Modify(true);
        PurchaseDocuments.AddLines(PurchaseHeader, TempLineSpec);
        PurchaseDocuments.Post(PurchaseHeader, true, true);
    end;
    #endregion

    #region PADev Fixture Kind
    procedure DeleteAllOwned()
    begin
        PurchaseDocuments.DeleteAllOwnedPosted();
    end;
    #endregion
}
