// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

using Microsoft.Finance.GeneralLedger.Account;
using Microsoft.Inventory.Item;
using Microsoft.Purchases.Document;
using Microsoft.Purchases.History;
using Microsoft.Purchases.Posting;

/// <summary>
/// Purchase documents for fixtures and side effects: build one from "PADev Purch. Line Spec" lines (items and G/L
/// accounts found by fixture key), post it with BC's posting (so posted documents, ledger entries and history are
/// real), and delete documents without validation (one, or every owned one).
/// </summary>
codeunit 133316 "PADev Purchase Documents"
{
    Access = Internal;

    var
        FixtureKey: Codeunit "PADev Fixture Key";
        NotPreparedErr: Label '%1 has not been prepared: declare it before the documents that use it.', Comment = '%1 = fixture description', Locked = true;
        LineDetailsLbl: Label '%1 x %2 at %3', Comment = '%1 = quantity, %2 = item or account, %3 = unit cost', Locked = true;

    #region Build
    /// <summary>A new document of the vendor carrying the fixture key. DocumentNo blank = from the number series; PostingDate 0D = work date.</summary>
    procedure CreateHeader(var PurchaseHeader: Record "Purchase Header"; DocumentType: Enum "Purchase Document Type"; DocumentNo: Code[20]; VendorNo: Code[20]; PostingDate: Date; NewFixtureKey: Text[250])
    begin
        PurchaseHeader.Init();
        PurchaseHeader.SetHideValidationDialog(true);
        PurchaseHeader."Document Type" := DocumentType;
        PurchaseHeader."No." := DocumentNo;
        PurchaseHeader.Insert(true);
        PurchaseHeader.Validate("Buy-from Vendor No.", VendorNo);
        if PostingDate <> 0D then begin
            PurchaseHeader.Validate("Posting Date", PostingDate);
            PurchaseHeader.Validate("Document Date", PostingDate);
        end;
        PurchaseHeader."PADev Fixture Key" := NewFixtureKey;
        PurchaseHeader.Modify(true);
    end;

    procedure AddLines(PurchaseHeader: Record "Purchase Header"; var TempLineSpec: Record "PADev Purch. Line Spec" temporary)
    var
        PurchaseLine: Record "Purchase Line";
        LineNo: Integer;
    begin
        TempLineSpec.Reset();
        if not TempLineSpec.FindSet() then
            exit;
        repeat
            LineNo += 10000;
            PurchaseLine.Init();
            PurchaseLine."Document Type" := PurchaseHeader."Document Type";
            PurchaseLine."Document No." := PurchaseHeader."No.";
            PurchaseLine."Line No." := LineNo;
            PurchaseLine.Insert(true);
            PurchaseLine.Validate(Type, TempLineSpec.Type);
            PurchaseLine.Validate("No.", GetNo(TempLineSpec));
            if TempLineSpec.Description <> '' then
                PurchaseLine.Description := TempLineSpec.Description;
            PurchaseLine.Validate(Quantity, TempLineSpec.Quantity);
            PurchaseLine.Validate("Direct Unit Cost", TempLineSpec."Unit Cost");
            PurchaseLine.Modify(true);
        until TempLineSpec.Next() = 0;
    end;

    /// <summary>BC's posting (commits). The posted documents carry the fixture key (TransferFields).</summary>
    procedure Post(var PurchaseHeader: Record "Purchase Header"; Receive: Boolean; Invoice: Boolean)
    begin
        PurchaseHeader.Receive := Receive;
        PurchaseHeader.Invoice := Invoice;
        Codeunit.Run(Codeunit::"Purch.-Post", PurchaseHeader);
    end;

    /// <summary>One line per document line, e.g. 4 x Item "LED desk lamp, dimmable" at 39.00.</summary>
    procedure GetLineDetails(var TempLineSpec: Record "PADev Purch. Line Spec" temporary): Text
    var
        Details: Text;
        What: Text;
    begin
        TempLineSpec.Reset();
        if TempLineSpec.FindSet() then
            repeat
                What := TempLineSpec."Fixture Description";
                if TempLineSpec.Description <> '' then
                    What += ' as "' + TempLineSpec.Description + '"';
                Details += FixtureKey.Lf() + StrSubstNo(LineDetailsLbl, Format(TempLineSpec.Quantity), What,
                    Format(TempLineSpec."Unit Cost", 0, '<Precision,2:5><Standard Format,9>'));
            until TempLineSpec.Next() = 0;
        exit(Details);
    end;

    local procedure GetNo(var TempLineSpec: Record "PADev Purch. Line Spec" temporary): Code[20]
    var
        Item: Record Item;
        GLAccount: Record "G/L Account";
    begin
        case TempLineSpec.Type of
            TempLineSpec.Type::Item:
                begin
                    Item.SetRange("PADev Fixture Key", TempLineSpec."Fixture Key");
                    if not Item.FindFirst() then
                        Error(NotPreparedErr, TempLineSpec."Fixture Description");
                    exit(Item."No.");
                end;
            TempLineSpec.Type::"G/L Account":
                begin
                    GLAccount.SetRange("PADev Fixture Key", TempLineSpec."Fixture Key");
                    if not GLAccount.FindFirst() then
                        Error(NotPreparedErr, TempLineSpec."Fixture Description");
                    exit(GLAccount."No.");
                end;
        end;
    end;
    #endregion

    #region Delete (without validation)
    /// <summary>Every owned open purchase document, of any type, with its lines.</summary>
    procedure DeleteAllOwnedOpen()
    var
        PurchaseHeader: Record "Purchase Header";
    begin
        PurchaseHeader.SetFilter("PADev Fixture Key", '<>%1', '');
        if PurchaseHeader.FindSet() then
            repeat
                DeleteOpen(PurchaseHeader.RecordId());
            until PurchaseHeader.Next() = 0;
    end;

    /// <summary>Every owned posted purchase document (invoices, credit memos, receipts, return shipments), with its lines.</summary>
    procedure DeleteAllOwnedPosted()
    var
        PurchInvHeader: Record "Purch. Inv. Header";
        PurchCrMemoHdr: Record "Purch. Cr. Memo Hdr.";
        PurchRcptHeader: Record "Purch. Rcpt. Header";
        ReturnShipmentHeader: Record "Return Shipment Header";
    begin
        PurchInvHeader.SetFilter("PADev Fixture Key", '<>%1', '');
        if PurchInvHeader.FindSet() then
            repeat
                Delete(PurchInvHeader.RecordId());
            until PurchInvHeader.Next() = 0;
        PurchCrMemoHdr.SetFilter("PADev Fixture Key", '<>%1', '');
        if PurchCrMemoHdr.FindSet() then
            repeat
                Delete(PurchCrMemoHdr.RecordId());
            until PurchCrMemoHdr.Next() = 0;
        PurchRcptHeader.SetFilter("PADev Fixture Key", '<>%1', '');
        if PurchRcptHeader.FindSet() then
            repeat
                Delete(PurchRcptHeader.RecordId());
            until PurchRcptHeader.Next() = 0;
        ReturnShipmentHeader.SetFilter("PADev Fixture Key", '<>%1', '');
        if ReturnShipmentHeader.FindSet() then
            repeat
                Delete(ReturnShipmentHeader.RecordId());
            until ReturnShipmentHeader.Next() = 0;
    end;

    /// <summary>A purchase document header (open or posted) and its lines. Ledger entries stay.</summary>
    procedure Delete(Found: RecordId)
    begin
        case Found.TableNo() of
            Database::"Purchase Header":
                DeleteOpen(Found);
            Database::"Purch. Inv. Header":
                DeletePostedInvoice(Found);
            Database::"Purch. Cr. Memo Hdr.":
                DeletePostedCreditMemo(Found);
            Database::"Purch. Rcpt. Header":
                DeletePostedReceipt(Found);
            Database::"Return Shipment Header":
                DeletePostedReturnShipment(Found);
        end;
    end;

    local procedure DeleteOpen(Found: RecordId)
    var
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
    begin
        if not PurchaseHeader.Get(Found) then
            exit;
        PurchaseLine.SetRange("Document Type", PurchaseHeader."Document Type");
        PurchaseLine.SetRange("Document No.", PurchaseHeader."No.");
        PurchaseLine.DeleteAll(false);
        PurchaseHeader.Delete(false);
    end;

    local procedure DeletePostedInvoice(Found: RecordId)
    var
        PurchInvHeader: Record "Purch. Inv. Header";
        PurchInvLine: Record "Purch. Inv. Line";
    begin
        if not PurchInvHeader.Get(Found) then
            exit;
        PurchInvLine.SetRange("Document No.", PurchInvHeader."No.");
        PurchInvLine.DeleteAll(false);
        PurchInvHeader.Delete(false);
    end;

    local procedure DeletePostedCreditMemo(Found: RecordId)
    var
        PurchCrMemoHdr: Record "Purch. Cr. Memo Hdr.";
        PurchCrMemoLine: Record "Purch. Cr. Memo Line";
    begin
        if not PurchCrMemoHdr.Get(Found) then
            exit;
        PurchCrMemoLine.SetRange("Document No.", PurchCrMemoHdr."No.");
        PurchCrMemoLine.DeleteAll(false);
        PurchCrMemoHdr.Delete(false);
    end;

    local procedure DeletePostedReceipt(Found: RecordId)
    var
        PurchRcptHeader: Record "Purch. Rcpt. Header";
        PurchRcptLine: Record "Purch. Rcpt. Line";
    begin
        if not PurchRcptHeader.Get(Found) then
            exit;
        PurchRcptLine.SetRange("Document No.", PurchRcptHeader."No.");
        PurchRcptLine.DeleteAll(false);
        PurchRcptHeader.Delete(false);
    end;

    local procedure DeletePostedReturnShipment(Found: RecordId)
    var
        ReturnShipmentHeader: Record "Return Shipment Header";
        ReturnShipmentLine: Record "Return Shipment Line";
    begin
        if not ReturnShipmentHeader.Get(Found) then
            exit;
        ReturnShipmentLine.SetRange("Document No.", ReturnShipmentHeader."No.");
        ReturnShipmentLine.DeleteAll(false);
        ReturnShipmentHeader.Delete(false);
    end;
    #endregion
}
