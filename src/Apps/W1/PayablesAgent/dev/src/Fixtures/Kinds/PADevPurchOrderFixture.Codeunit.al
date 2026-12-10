// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

using Microsoft.Purchases.Document;

/// <summary>
/// A purchase order of a vendor fixture, with item and G/L account lines, optionally received (its receipt is posted,
/// and owned too). Identity: the order No., given by the fixture so the document can quote it (e.g. PADEV-PO-1001).
/// Create: a document can't be updated in place once received, so an existing one is kept (Prepare starts from a
/// clean company anyway).
/// Kind-level DeleteAllOwned ("Purchase Document"): every owned open purchase document, of any type.
/// </summary>
codeunit 133314 "PADev Purch. Order Fixture" implements "PADev Controlled Fixture", "PADev Fixture Kind"
{
    Access = Internal;

    var
        TempLineSpec: Record "PADev Purch. Line Spec" temporary;
        VendorFixture: Codeunit "PADev Vendor Fixture";
        FixtureKey: Codeunit "PADev Fixture Key";
        PurchaseDocuments: Codeunit "PADev Purchase Documents";
        OrderNo: Code[20];
        Received: Boolean;
        NotInitializedErr: Label 'Purchase order fixture used before Init.', Locked = true;
        DescribeLbl: Label 'Purchase order %1 of %2', Comment = '%1 = order no., %2 = vendor fixture description', Locked = true;

    #region Configuration
    procedure Init(Vendor: Codeunit "PADev Vendor Fixture"; NewOrderNo: Code[20]): Codeunit "PADev Purch. Order Fixture"
    begin
        VendorFixture := Vendor;
        OrderNo := NewOrderNo;
        exit(this);
    end;

    procedure AddItemLine(Item: Codeunit "PADev Item Fixture"; Quantity: Decimal; UnitCost: Decimal): Codeunit "PADev Purch. Order Fixture"
    begin
        TempLineSpec.AddLine("Purchase Line Type"::Item, Item.GetKey(), Item.Describe(), '', Quantity, UnitCost);
        exit(this);
    end;

    procedure AddGLLine(Account: Codeunit "PADev G/L Account Fixture"; Description: Text[100]; Quantity: Decimal; UnitCost: Decimal): Codeunit "PADev Purch. Order Fixture"
    begin
        TempLineSpec.AddLine("Purchase Line Type"::"G/L Account", Account.GetKey(), Account.Describe(), Description, Quantity, UnitCost);
        exit(this);
    end;

    /// <summary>Post the receipt of the whole order.</summary>
    procedure SetReceived(): Codeunit "PADev Purch. Order Fixture"
    begin
        Received := true;
        exit(this);
    end;
    #endregion

    #region PADev Controlled Fixture
    procedure GetKey(): Text[250]
    begin
        if OrderNo = '' then
            Error(NotInitializedErr);
        exit(FixtureKey.Compose('PURCHASE ORDER', OrderNo));
    end;

    procedure Describe(): Text
    begin
        exit(StrSubstNo(DescribeLbl, OrderNo, VendorFixture.Describe()));
    end;

    procedure GetDetails(): Text
    var
        State: Text;
    begin
        State := 'open, not received';
        if Received then
            State := 'fully received (receipt posted), not invoiced';
        exit('Order No.: ' + OrderNo + ', ' + State + FixtureKey.Lf() +
            'Vendor: ' + VendorFixture.GetName() +
            PurchaseDocuments.GetLineDetails(TempLineSpec));
    end;

    procedure TryGetRecordId(var RecId: RecordId): Boolean
    var
        PurchaseHeader: Record "Purchase Header";
    begin
        PurchaseHeader.SetRange("PADev Fixture Key", GetKey());
        if not PurchaseHeader.FindFirst() then
            exit(false);
        RecId := PurchaseHeader.RecordId();
        exit(true);
    end;

    procedure Create()
    var
        PurchaseHeader: Record "Purchase Header";
        RecId: RecordId;
    begin
        if TryGetRecordId(RecId) then
            exit;
        PurchaseDocuments.CreateHeader(PurchaseHeader, PurchaseHeader."Document Type"::Order, OrderNo, VendorFixture.GetNo(), 0D, GetKey());
        PurchaseDocuments.AddLines(PurchaseHeader, TempLineSpec);
        if Received then
            PurchaseDocuments.Post(PurchaseHeader, true, false);
    end;
    #endregion

    #region PADev Fixture Kind
    procedure DeleteAllOwned()
    begin
        PurchaseDocuments.DeleteAllOwnedOpen();
    end;
    #endregion
}
