// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.eServices.EDocument.Formats;

using Microsoft.eServices.EDocument;
using Microsoft.Service.Document;
using Microsoft.Service.History;

/// <summary>
/// Provides a buyer electronic address (BT-49) only for service documents, like an extension that handles service documents on its own.
/// Bind it to check that the check and the export pass the service document, not a copied sales document, to OnAfterGetBuyerElectronicAddress.
/// </summary>
codeunit 148504 "E-Doc. DE Buyer Addr. Handler"
{
    Access = Internal;
    EventSubscriberInstance = Manual;

    procedure GetServiceEndpointID(): Text
    begin
        exit(ServiceEndpointIDTok);
    end;

    procedure GetServiceSchemeID(): Text
    begin
        exit(ServiceSchemeIDTok);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"E-Document DE Helper", OnAfterGetBuyerElectronicAddress, '', false, false)]
    local procedure SetEndpointForServiceDocuments(SourceDocumentHeader: RecordRef; EDocumentService: Record "E-Document Service"; var EndpointID: Text; var SchemeID: Text)
    begin
        if not (SourceDocumentHeader.Number() in [Database::"Service Header", Database::"Service Invoice Header", Database::"Service Cr.Memo Header"]) then
            exit;
        EndpointID := ServiceEndpointIDTok;
        SchemeID := ServiceSchemeIDTok;
    end;

    var
        ServiceEndpointIDTok: Label 'DE123456789', Locked = true;
        ServiceSchemeIDTok: Label '9930', Locked = true;
}
