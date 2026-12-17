// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Manufacturing.Subcontracting;

using Microsoft.Inventory.Transfer;
using Microsoft.Purchases.Archive;
using Microsoft.Purchases.Document;
using Microsoft.Purchases.History;
using Microsoft.Purchases.Posting;
using Microsoft.Utilities;

codeunit 20583 "Subc. WIP Source Producers"
{
    Access = Internal;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Purch.-Post", OnAfterPurchRcptLineInsert, '', false, false)]
    local procedure PurchaseReceiptInserted(PurchaseLine: Record "Purchase Line"; var PurchRcptLine: Record "Purch. Rcpt. Line")
    begin
        Manager.RegisterPostedDescendant(Database::"Purchase Line", PurchaseLine.SystemId,
            Database::"Purch. Rcpt. Line", PurchRcptLine.SystemId);
        Manager.RecordPurchaseReceiptExecution(PurchaseLine, PurchRcptLine);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Purch.-Post", OnAfterPurchInvLineInsert, '', false, false)]
    local procedure PurchaseInvoiceInserted(var PurchInvLine: Record "Purch. Inv. Line"; PurchLine: Record "Purchase Line")
    begin
        Manager.RegisterPostedDescendant(Database::"Purchase Line", PurchLine.SystemId,
            Database::"Purch. Inv. Line", PurchInvLine.SystemId);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Purch.-Post", OnAfterPurchCrMemoLineInsert, '', false, false)]
    local procedure PurchaseCreditInserted(var PurchCrMemoLine: Record "Purch. Cr. Memo Line"; var PurchLine: Record "Purchase Line")
    begin
        Manager.RegisterPostedDescendant(Database::"Purchase Line", PurchLine.SystemId,
            Database::"Purch. Cr. Memo Line", PurchCrMemoLine.SystemId);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Purch.-Post", OnAfterReturnShptLineInsert, '', false, false)]
    local procedure PurchaseReturnInserted(var ReturnShptLine: Record "Return Shipment Line"; PurchLine: Record "Purchase Line")
    begin
        Manager.RegisterPostedDescendant(Database::"Purchase Line", PurchLine.SystemId,
            Database::"Return Shipment Line", ReturnShptLine.SystemId);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"TransferOrder-Post Shipment", OnAfterNewTransferLineInsert, '', false, false)]
    local procedure DerivedTransferInserted(NewTransferLine: Record "Transfer Line"; TransferLine: Record "Transfer Line")
    begin
        Manager.RegisterPostedDescendant(Database::"Transfer Line", TransferLine.SystemId,
            Database::"Transfer Line", NewTransferLine.SystemId);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::ArchiveManagement, OnBeforePurchLineArchiveInsert, '', false, false)]
    local procedure BeforeArchive(var PurchaseLineArchive: Record "Purchase Line Archive"; PurchaseLine: Record "Purchase Line")
    begin
        Manager.AssertArchiveSource(PurchaseLine);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::ArchiveManagement, OnAfterStorePurchLineArchive, '', false, false)]
    local procedure ArchiveInserted(var PurchLine: Record "Purchase Line"; var PurchLineArchive: Record "Purchase Line Archive")
    begin
        Manager.RegisterPostedDescendant(Database::"Purchase Line", PurchLine.SystemId,
            Database::"Purchase Line Archive", PurchLineArchive.SystemId);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Copy Document Mgt.", OnBeforePurchCopySourcePreflight, '', false, false)]
    local procedure BeforeCopyDocument(FromDocumentType: Enum "Purchase Document Type From"; FromDocumentNo: Code[20]; FromDocumentOccurrenceNo: Integer; FromDocumentVersionNo: Integer; MoveNegativeLines: Boolean)
    var
        PurchaseLine: Record "Purchase Line";
        ArchiveLine: Record "Purchase Line Archive";
        Receipt: Record "Purch. Rcpt. Line";
        InvoiceLine: Record "Purch. Inv. Line";
        CreditLine: Record "Purch. Cr. Memo Line";
        ReturnLine: Record "Return Shipment Line";
        CopyDocumentMgt: Codeunit "Copy Document Mgt.";
    begin
        if not Manager.IsAssessmentComplete() then
            exit;
        case FromDocumentType of
            FromDocumentType::Quote, FromDocumentType::Order, FromDocumentType::Invoice, FromDocumentType::"Credit Memo",
            FromDocumentType::"Blanket Order", FromDocumentType::"Return Order":
                begin
                    PurchaseLine.SetRange("Document Type", CopyDocumentMgt.GetPurchaseDocumentType(FromDocumentType));
                    PurchaseLine.SetRange("Document No.", FromDocumentNo);
                    if MoveNegativeLines then
                        PurchaseLine.SetFilter(Quantity, '<=0');
                    if PurchaseLine.FindSet() then
                        repeat
                            Manager.AssertCopySource(Database::"Purchase Line", PurchaseLine.SystemId);
                        until PurchaseLine.Next() = 0;
                end;
            FromDocumentType::"Arch. Quote", FromDocumentType::"Arch. Order", FromDocumentType::"Arch. Blanket Order", FromDocumentType::"Arch. Return Order":
                begin
                    ArchiveLine.SetRange("Document Type", ArchiveDocumentType(FromDocumentType));
                    ArchiveLine.SetRange("Document No.", FromDocumentNo);
                    ArchiveLine.SetRange("Doc. No. Occurrence", FromDocumentOccurrenceNo);
                    ArchiveLine.SetRange("Version No.", FromDocumentVersionNo);
                    if MoveNegativeLines then
                        ArchiveLine.SetFilter(Quantity, '<=0');
                    if ArchiveLine.FindSet() then
                        repeat
                            Manager.AssertCopySource(Database::"Purchase Line Archive", ArchiveLine.SystemId);
                        until ArchiveLine.Next() = 0;
                end;
            FromDocumentType::"Posted Receipt":
                begin
                    Receipt.SetRange("Document No.", FromDocumentNo);
                    if MoveNegativeLines then
                        Receipt.SetFilter(Quantity, '<=0');
                    AssertReceiptSelection(Receipt);
                end;
            FromDocumentType::"Posted Invoice":
                begin
                    InvoiceLine.SetRange("Document No.", FromDocumentNo);
                    if MoveNegativeLines then
                        InvoiceLine.SetFilter(Quantity, '<=0');
                    AssertPostedSelection(InvoiceLine);
                end;
            FromDocumentType::"Posted Credit Memo":
                begin
                    CreditLine.SetRange("Document No.", FromDocumentNo);
                    if MoveNegativeLines then
                        CreditLine.SetFilter(Quantity, '<=0');
                    AssertPostedSelection(CreditLine);
                end;
            FromDocumentType::"Posted Return Shipment":
                begin
                    ReturnLine.SetRange("Document No.", FromDocumentNo);
                    if MoveNegativeLines then
                        ReturnLine.SetFilter(Quantity, '<=0');
                    AssertPostedSelection(ReturnLine);
                end;
        end;
    end;

    local procedure ArchiveDocumentType(FromDocType: Enum "Purchase Document Type From"): Enum "Purchase Document Type"
    begin
        case FromDocType of
            FromDocType::"Arch. Quote":
                exit("Purchase Document Type"::Quote);
            FromDocType::"Arch. Order":
                exit("Purchase Document Type"::Order);
            FromDocType::"Arch. Blanket Order":
                exit("Purchase Document Type"::"Blanket Order");
            FromDocType::"Arch. Return Order":
                exit("Purchase Document Type"::"Return Order");
        end;
    end;

    local procedure AssertReceiptSelection(var Receipt: Record "Purch. Rcpt. Line")
    var
        Selected: Record "Purch. Rcpt. Line";
    begin
        Selected.Copy(Receipt);
        if Selected.FindSet() then
            repeat
                Manager.AssertCopySource(Database::"Purch. Rcpt. Line", Selected.SystemId);
            until Selected.Next() = 0;
    end;

    local procedure AssertPostedSelection(SelectedRecords: Variant)
    var
        Selected: RecordRef;
        SourceSystemId: Guid;
    begin
        Selected.GetTable(SelectedRecords);
        if Selected.FindSet() then
            repeat
                SourceSystemId := Selected.Field(Selected.SystemIdNo()).Value;
                Manager.AssertCopySource(Selected.Number, SourceSystemId);
            until Selected.Next() = 0;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Copy Document Mgt.", OnBeforeCopyArchPurchLine, '', false, false)]
    local procedure BeforeArchiveCopy(FromPurchLineArchive: Record "Purchase Line Archive")
    begin
        Manager.AssertCopySource(Database::"Purchase Line Archive", FromPurchLineArchive.SystemId);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Copy Document Mgt.", OnBeforePurchLineCopyWithSource, '', false, false)]
    local procedure BeforeSourceLineCopy(FromDocumentType: Enum "Purchase Document Type From"; FromPurchaseLine: Record "Purchase Line"; SourceTableID: Integer; SourceSystemId: Guid)
    begin
        if IsPostedSource(FromDocumentType) then begin
            AssertPostedSourceType(FromDocumentType, SourceTableID);
            Manager.AssertPostedCopySource(SourceTableID, SourceSystemId, FromPurchaseLine);
        end else
            Manager.AssertCopySource(Database::"Purchase Line", FromPurchaseLine.SystemId);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Copy Document Mgt.", OnAfterPurchLineCopyWithSource, '', false, false)]
    local procedure AfterSourceLineCopy(FromDocumentType: Enum "Purchase Document Type From"; ToPurchaseLine: Record "Purchase Line"; SourceTableID: Integer; SourceSystemId: Guid)
    begin
        if IsPostedSource(FromDocumentType) and (SourceTableID <> 0) then
            Manager.RegisterPostedDescendant(SourceTableID, SourceSystemId, Database::"Purchase Line", ToPurchaseLine.SystemId);
    end;

    local procedure IsPostedSource(FromDocType: Enum "Purchase Document Type From"): Boolean
    begin
        exit(FromDocType in [FromDocType::"Posted Receipt", FromDocType::"Posted Invoice",
            FromDocType::"Posted Credit Memo", FromDocType::"Posted Return Shipment"]);
    end;

    local procedure AssertPostedSourceType(FromDocType: Enum "Purchase Document Type From"; SourceTableID: Integer)
    var
        ExpectedTableID: Integer;
    begin
        if SourceTableID = 0 then
            exit;
        case FromDocType of
            FromDocType::"Posted Receipt":
                ExpectedTableID := Database::"Purch. Rcpt. Line";
            FromDocType::"Posted Invoice":
                ExpectedTableID := Database::"Purch. Inv. Line";
            FromDocType::"Posted Credit Memo":
                ExpectedTableID := Database::"Purch. Cr. Memo Line";
            FromDocType::"Posted Return Shipment":
                ExpectedTableID := Database::"Return Shipment Line";
        end;
        if SourceTableID <> ExpectedTableID then
            Error(PostedSourceErr);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Copy Document Mgt.", OnCopyArchPurchLineOnBeforeToPurchLineInsert, '', false, false)]
    local procedure PrepareArchiveCopy(var ToPurchLine: Record "Purchase Line"; FromPurchLineArchive: Record "Purchase Line Archive")
    begin
        Manager.PrepareArchiveCopy(FromPurchLineArchive, ToPurchLine);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Copy Document Mgt.", OnCopyArchPurchLineOnAfterToPurchLineInsert, '', false, false)]
    local procedure ArchiveCopyInserted(var ToPurchLine: Record "Purchase Line"; FromPurchLineArchive: Record "Purchase Line Archive")
    begin
        Manager.RegisterPostedDescendant(Database::"Purchase Line Archive", FromPurchLineArchive.SystemId,
            Database::"Purchase Line", ToPurchLine.SystemId);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Copy Document Mgt.", OnBeforeInsertToPurchLine, '', false, false)]
    local procedure PrepareLiveCopy(var ToPurchLine: Record "Purchase Line"; FromPurchLine: Record "Purchase Line"; FromDocType: Option)
    var
        SourceType: Enum "Purchase Document Type From";
    begin
        SourceType := "Purchase Document Type From".FromInteger(FromDocType);
        if SourceType in [SourceType::Quote, SourceType::Order, SourceType::Invoice,
             SourceType::"Credit Memo", SourceType::"Blanket Order", SourceType::"Return Order"]
        then
            Manager.AssertCopySource(Database::"Purchase Line", FromPurchLine.SystemId);
        Manager.PreparePurchaseCopy(FromPurchLine, ToPurchLine);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Copy Document Mgt.", OnBeforeCopyPurchInvLines, '', false, false)]
    local procedure BeforeInvoiceCopy(var FromPurchInvLine: Record "Purch. Inv. Line")
    begin
        AssertPostedSelection(FromPurchInvLine);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Copy Document Mgt.", OnBeforeCopyPurchCrMemoLinesToDoc, '', false, false)]
    local procedure BeforeCreditCopy(var FromPurchCrMemoLine: Record "Purch. Cr. Memo Line")
    begin
        AssertPostedSelection(FromPurchCrMemoLine);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Copy Document Mgt.", OnBeforeCopyPurchReturnShptLinesToDoc, '', false, false)]
    local procedure BeforeReturnCopy(var FromReturnShipmentLine: Record "Return Shipment Line")
    begin
        AssertPostedSelection(FromReturnShipmentLine);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Copy Document Mgt.", OnAfterCopyPurchLineFromPurchLineBuffer, '', false, false)]
    local procedure InvoiceCopyInserted(var ToPurchLine: Record "Purchase Line"; FromPurchInvLine: Record "Purch. Inv. Line")
    begin
        Manager.RegisterPostedDescendant(Database::"Purch. Inv. Line", FromPurchInvLine.SystemId,
            Database::"Purchase Line", ToPurchLine.SystemId);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Copy Document Mgt.", OnAfterCopyPurchLineFromPurchCrMemoLineBuffer, '', false, false)]
    local procedure CreditCopyInserted(var ToPurchaseLine: Record "Purchase Line"; FromPurchCrMemoLine: Record "Purch. Cr. Memo Line")
    begin
        Manager.RegisterPostedDescendant(Database::"Purch. Cr. Memo Line", FromPurchCrMemoLine.SystemId,
            Database::"Purchase Line", ToPurchaseLine.SystemId);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Copy Document Mgt.", OnAfterCopyPurchLineFromReturnShptLineBuffer, '', false, false)]
    local procedure ReturnCopyInserted(var ToPurchaseLine: Record "Purchase Line"; FromReturnShipmentLine: Record "Return Shipment Line")
    begin
        Manager.RegisterPostedDescendant(Database::"Return Shipment Line", FromReturnShipmentLine.SystemId,
            Database::"Purchase Line", ToPurchaseLine.SystemId);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Copy Document Mgt.", OnAfterInsertToPurchLine, '', false, false)]
    local procedure LiveCopyInserted(var ToPurchLine: Record "Purchase Line"; var FromPurchLine: Record "Purchase Line"; FromPurchDocType: Enum "Purchase Document Type From")
    begin
        if FromPurchDocType in [FromPurchDocType::Quote, FromPurchDocType::Order, FromPurchDocType::Invoice,
             FromPurchDocType::"Credit Memo", FromPurchDocType::"Blanket Order", FromPurchDocType::"Return Order"]
        then
            Manager.RegisterPostedDescendant(Database::"Purchase Line", FromPurchLine.SystemId,
                Database::"Purchase Line", ToPurchLine.SystemId);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Copy Document Mgt.", OnBeforeCopyPurchRcptLinesToDoc, '', false, false)]
    local procedure BeforeReceiptCopy(var FromPurchRcptLine: Record "Purch. Rcpt. Line")
    begin
        AssertReceiptSelection(FromPurchRcptLine);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Copy Document Mgt.", OnAfterCopyPurchLineFromPurchRcptLineBuffer, '', false, false)]
    local procedure ReceiptCopyInserted(var ToPurchaseLine: Record "Purchase Line"; FromPurchRcptLine: Record "Purch. Rcpt. Line")
    begin
        Manager.RegisterPostedDescendant(Database::"Purch. Rcpt. Line", FromPurchRcptLine.SystemId,
            Database::"Purchase Line", ToPurchaseLine.SystemId);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Purch.-Get Receipt", OnBeforeCreateInvLines, '', false, false)]
    local procedure BeforeGetReceipts(var PurchRcptLine: Record "Purch. Rcpt. Line")
    var
        Selected: Record "Purch. Rcpt. Line";
    begin
        Selected.Copy(PurchRcptLine);
        Selected.SetFilter("Qty. Rcd. Not Invoiced", '<>0');
        AssertReceiptSelection(Selected);
    end;

    [EventSubscriber(ObjectType::Table, Database::"Purch. Rcpt. Line", OnBeforeInsertInvLineFromRcptLineProcedure, '', false, false)]
    local procedure BeforeGetReceiptLine(var PurchRcptLine: Record "Purch. Rcpt. Line")
    begin
        Manager.AssertCopySource(Database::"Purch. Rcpt. Line", PurchRcptLine.SystemId);
    end;

    [EventSubscriber(ObjectType::Table, Database::"Purch. Rcpt. Line", OnAfterInsertInvLineFromRcptLine, '', false, false)]
    local procedure GetReceiptLineInserted(var PurchLine: Record "Purchase Line"; PurchRcptLine: Record "Purch. Rcpt. Line")
    begin
        Manager.RegisterPostedDescendant(Database::"Purch. Rcpt. Line", PurchRcptLine.SystemId,
            Database::"Purchase Line", PurchLine.SystemId);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Purch.-Quote to Order", OnBeforeRun, '', false, false)]
    local procedure BeforeQuoteConversion(var PurchaseHeader: Record "Purchase Header")
    begin
        AssertLiveDocument(PurchaseHeader, false);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Blanket Purch. Order to Order", OnBeforeRun, '', false, false)]
    local procedure BeforeBlanketConversion(var PurchaseHeader: Record "Purchase Header")
    begin
        AssertLiveDocument(PurchaseHeader, true);
    end;

    local procedure AssertLiveDocument(Header: Record "Purchase Header"; ReceivingOnly: Boolean)
    var
        Line: Record "Purchase Line";
    begin
        if not Manager.IsAssessmentComplete() then
            exit;
        Line.SetRange("Document Type", Header."Document Type");
        Line.SetRange("Document No.", Header."No.");
        if ReceivingOnly then
            Line.SetFilter("Qty. to Receive", '<>0');
        if Line.FindSet() then
            repeat
                Manager.AssertCopySource(Database::"Purchase Line", Line.SystemId);
            until Line.Next() = 0;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Purch.-Quote to Order", OnAfterInsertPurchOrderLine, '', false, false)]
    local procedure QuoteLineInserted(var PurchaseQuoteLine: Record "Purchase Line"; var PurchaseOrderLine: Record "Purchase Line")
    begin
        Manager.RegisterPostedDescendant(Database::"Purchase Line", PurchaseQuoteLine.SystemId,
            Database::"Purchase Line", PurchaseOrderLine.SystemId);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Blanket Purch. Order to Order", OnAfterPurchOrderLineInsert, '', false, false)]
    local procedure BlanketLineInserted(var PurchaseLine: Record "Purchase Line"; var BlanketOrderPurchLine: Record "Purchase Line")
    begin
        Manager.RegisterPostedDescendant(Database::"Purchase Line", BlanketOrderPurchLine.SystemId,
            Database::"Purchase Line", PurchaseLine.SystemId);
    end;

    var
        Manager: Codeunit "Subc. WIP Provenance Mgt.";
        PostedSourceErr: Label 'The posted purchase copy source does not match the requested document type.';
}
