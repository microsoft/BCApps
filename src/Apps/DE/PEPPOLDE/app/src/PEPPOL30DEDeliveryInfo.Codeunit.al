// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Peppol.DE;

using Microsoft.Peppol;
using Microsoft.Sales.Document;
using Microsoft.Sales.History;

/// <summary>
/// DE-specific PEPPOL delivery info provider for posted sales documents. The actual delivery date (BT-72) comes from
/// the posted shipments or return receipts the document lines were invoiced from, not from the header Shipment Date.
/// All other methods pass through to the W1 standard implementation.
/// </summary>
codeunit 37407 "PEPPOL30 DE Delivery Info" implements "PEPPOL Delivery Info Provider"
{
    Access = Internal;
    InherentEntitlements = X;
    InherentPermissions = X;

    var
        StandardProvider: Codeunit "PEPPOL30";

    procedure GetDeliveryInfo(var ActualDeliveryDate: Text; var DeliveryID: Text; var DeliveryIDSchemeID: Text)
    begin
        StandardProvider.GetDeliveryInfo(ActualDeliveryDate, DeliveryID, DeliveryIDSchemeID);
    end;

    procedure GetGLNDeliveryInfo(SalesHeader: Record "Sales Header"; var ActualDeliveryDate: Text; var DeliveryID: Text; var DeliveryIDSchemeID: Text)
    begin
        StandardProvider.GetGLNDeliveryInfo(SalesHeader, ActualDeliveryDate, DeliveryID, DeliveryIDSchemeID);
        ActualDeliveryDate := Format(GetActualDeliveryDate(SalesHeader), 0, 9);
    end;

    procedure GetGLNForHeader(SalesHeader: Record "Sales Header"): Code[13]
    begin
        exit(StandardProvider.GetGLNForHeader(SalesHeader));
    end;

    procedure GetDeliveryAddress(SalesHeader: Record "Sales Header"; var DeliveryStreetName: Text; var DeliveryAdditionalStreetName: Text; var DeliveryCityName: Text; var DeliveryPostalZone: Text; var DeliveryCountrySubentity: Text; var DeliveryCountryIdCode: Text; var DeliveryCountryListID: Text)
    begin
        StandardProvider.GetDeliveryAddress(SalesHeader, DeliveryStreetName, DeliveryAdditionalStreetName, DeliveryCityName, DeliveryPostalZone, DeliveryCountrySubentity, DeliveryCountryIdCode, DeliveryCountryListID);
    end;

    procedure GetDeliveryPartyName(SalesHeader: Record "Sales Header"; var DeliveryPartyName: Text)
    begin
        StandardProvider.GetDeliveryPartyName(SalesHeader, DeliveryPartyName);
    end;

    /// <summary>
    /// The sales header is built from the posted invoice or credit memo, so its number identifies the posted document lines.
    /// </summary>
    local procedure GetActualDeliveryDate(SalesHeader: Record "Sales Header"): Date
    var
        SalesInvoiceLine: Record "Sales Invoice Line";
        SalesCrMemoLine: Record "Sales Cr.Memo Line";
        PEPPOL30DEDeliveryDates: Codeunit "PEPPOL30 DE Delivery Dates";
        DeliveryStartDates: Dictionary of [Integer, Date];
        DeliveryEndDates: Dictionary of [Integer, Date];
    begin
        case SalesHeader."Document Type" of
            SalesHeader."Document Type"::Invoice:
                begin
                    SalesInvoiceLine.SetRange("Document No.", SalesHeader."No.");
                    PEPPOL30DEDeliveryDates.CollectActualDeliveryDates(SalesInvoiceLine, DeliveryStartDates, DeliveryEndDates);
                end;
            SalesHeader."Document Type"::"Credit Memo":
                begin
                    SalesCrMemoLine.SetRange("Document No.", SalesHeader."No.");
                    PEPPOL30DEDeliveryDates.CollectActualDeliveryDates(SalesCrMemoLine, DeliveryStartDates, DeliveryEndDates);
                end;
        end;
        exit(PEPPOL30DEDeliveryDates.GetDocumentActualDeliveryDate(DeliveryStartDates, DeliveryEndDates, SalesHeader."Shipment Date"));
    end;
}
