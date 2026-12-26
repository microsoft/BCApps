// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Sales.History;

using Microsoft.Foundation.Attachment;

/// <summary>
/// Collects the attachments of the posted sales invoices in a list view, using the user's own permissions and security filters.
/// </summary>
codeunit 1183 "Posted Sales Inv. Attach. Mgt."
{
    Access = Internal;

    var
        [SecurityFiltering(SecurityFilter::Filtered)]
        SourceSalesInvoiceHeader: Record "Sales Invoice Header";
        [SecurityFiltering(SecurityFilter::Filtered)]
        RespCenterSalesInvoiceHeader: Record "Sales Invoice Header";
        MembershipFilterGroup: Integer;
        IsSourceViewSet: Boolean;
        AttachmentNotAvailableErr: Label 'The attachment is no longer available. Close the page and open it again to refresh the list.';
        AttachmentNoContentErr: Label 'The attachment has no content.';

    /// <summary>
    /// Captures the list view that the attachments are limited to, including the filters in all filter groups and any marks.
    /// </summary>
    /// <param name="SalesInvoiceHeader">The record of the source list.</param>
    procedure SetSourceView(var SalesInvoiceHeader: Record "Sales Invoice Header")
    begin
        SourceSalesInvoiceHeader.Copy(SalesInvoiceHeader);
        SourceSalesInvoiceHeader.SecurityFiltering(SecurityFilter::Filtered);

        // Applied to a separate record, so that it cannot replace a filter that the source view has on the same field.
        RespCenterSalesInvoiceHeader.Reset();
        RespCenterSalesInvoiceHeader.SetSecurityFilterOnRespCenter();

        MembershipFilterGroup := FindUnusedFilterGroup();
        IsSourceViewSet := true;
    end;

    /// <summary>
    /// Fills the buffer with the attachments of the posted sales invoices in the source view.
    /// </summary>
    /// <param name="TempDocumentAttachment">The buffer, which keeps the primary key of the persisted attachments.</param>
    procedure CollectAttachments(var TempDocumentAttachment: Record "Document Attachment" temporary)
    var
        [SecurityFiltering(SecurityFilter::Filtered)]
        DocumentAttachment: Record "Document Attachment";
    begin
        TempDocumentAttachment.Reset();
        TempDocumentAttachment.DeleteAll();
        if not IsSourceViewSet then
            exit;

        DocumentAttachment.SetRange("Table ID", Database::"Sales Invoice Header");

        // Either way costs about one query per record on the side it starts from, so start from the smaller one.
        if SourceSalesInvoiceHeader.Count() <= DocumentAttachment.Count() then
            CollectFromInvoices(DocumentAttachment, TempDocumentAttachment)
        else
            CollectFromAttachments(DocumentAttachment, TempDocumentAttachment);
    end;

    local procedure CollectFromInvoices(var DocumentAttachment: Record "Document Attachment"; var TempDocumentAttachment: Record "Document Attachment" temporary)
    begin
        SourceSalesInvoiceHeader.SetLoadFields("No.");
        if not SourceSalesInvoiceHeader.FindSet() then
            exit;

        repeat
            DocumentAttachment.SetRange("No.", SourceSalesInvoiceHeader."No.");
            if DocumentAttachment.FindSet() then
                if ContainsInvoice(RespCenterSalesInvoiceHeader, SourceSalesInvoiceHeader."No.") then
                    repeat
                        InsertBuffer(DocumentAttachment, TempDocumentAttachment);
                    until DocumentAttachment.Next() = 0;
        until SourceSalesInvoiceHeader.Next() = 0;
    end;

    local procedure CollectFromAttachments(var DocumentAttachment: Record "Document Attachment"; var TempDocumentAttachment: Record "Document Attachment" temporary)
    var
        InvoiceNo: Code[20];
        IsInView: Boolean;
    begin
        if not DocumentAttachment.FindSet() then
            exit;

        InvoiceNo := '';
        repeat
            // The primary key sorts the attachments by "No.", so each invoice is checked only once.
            if DocumentAttachment."No." <> InvoiceNo then begin
                InvoiceNo := DocumentAttachment."No.";
                IsInView := IsInvoiceInSourceView(InvoiceNo);
            end;
            if IsInView then
                InsertBuffer(DocumentAttachment, TempDocumentAttachment);
        until DocumentAttachment.Next() = 0;
    end;

    local procedure InsertBuffer(var DocumentAttachment: Record "Document Attachment"; var TempDocumentAttachment: Record "Document Attachment" temporary)
    begin
        TempDocumentAttachment := DocumentAttachment;
        TempDocumentAttachment.Insert();
    end;

    /// <summary>
    /// Gets the persisted attachment behind a buffer row, after checking that the user can still access it and its invoice.
    /// </summary>
    /// <param name="TempDocumentAttachment">The buffer row.</param>
    /// <param name="DocumentAttachment">The persisted attachment.</param>
    /// <returns>False if the attachment or its invoice is no longer available in the source view.</returns>
    procedure FindAttachment(var TempDocumentAttachment: Record "Document Attachment" temporary; var DocumentAttachment: Record "Document Attachment"): Boolean
    begin
        if not IsSourceViewSet then
            exit(false);
        if not IsInvoiceInSourceView(TempDocumentAttachment."No.") then
            exit(false);

        DocumentAttachment.Reset();
        DocumentAttachment.SecurityFiltering(SecurityFilter::Filtered);
        DocumentAttachment.SetRange("Table ID", Database::"Sales Invoice Header");
        DocumentAttachment.SetRange("No.", TempDocumentAttachment."No.");
        DocumentAttachment.SetRange("Document Type", TempDocumentAttachment."Document Type");
        DocumentAttachment.SetRange("Line No.", TempDocumentAttachment."Line No.");
        DocumentAttachment.SetRange(ID, TempDocumentAttachment.ID);
        exit(DocumentAttachment.FindFirst());
    end;

    /// <summary>
    /// Gets the persisted attachment behind a buffer row in order to view or download it.
    /// </summary>
    /// <param name="TempDocumentAttachment">The buffer row.</param>
    /// <param name="DocumentAttachment">The persisted attachment.</param>
    procedure GetAttachmentWithContent(var TempDocumentAttachment: Record "Document Attachment" temporary; var DocumentAttachment: Record "Document Attachment")
    begin
        if not FindAttachment(TempDocumentAttachment, DocumentAttachment) then
            Error(AttachmentNotAvailableErr);
        if not DocumentAttachment.HasContent() then
            Error(AttachmentNoContentErr);
    end;

    local procedure IsInvoiceInSourceView(InvoiceNo: Code[20]): Boolean
    begin
        if not ContainsInvoice(SourceSalesInvoiceHeader, InvoiceNo) then
            exit(false);
        exit(ContainsInvoice(RespCenterSalesInvoiceHeader, InvoiceNo));
    end;

    local procedure ContainsInvoice(var SalesInvoiceHeader: Record "Sales Invoice Header"; InvoiceNo: Code[20]) Result: Boolean
    begin
        // Unlike Get, this keeps every filter of the record. The extra filter group leaves the existing filters on "No." intact.
        SalesInvoiceHeader.FilterGroup(MembershipFilterGroup);
        SalesInvoiceHeader.SetRange("No.", InvoiceNo);
        Result := not SalesInvoiceHeader.IsEmpty();
        SalesInvoiceHeader.SetRange("No.");
        SalesInvoiceHeader.FilterGroup(0);
    end;

    local procedure FindUnusedFilterGroup() FilterGroupNo: Integer
    var
        IsUsed: Boolean;
    begin
        FilterGroupNo := 100;
        repeat
            FilterGroupNo += 1;
            SourceSalesInvoiceHeader.FilterGroup(FilterGroupNo);
            RespCenterSalesInvoiceHeader.FilterGroup(FilterGroupNo);
            IsUsed :=
                (SourceSalesInvoiceHeader.GetFilter("No.") <> '') or (RespCenterSalesInvoiceHeader.GetFilter("No.") <> '');
        until not IsUsed;
        SourceSalesInvoiceHeader.FilterGroup(0);
        RespCenterSalesInvoiceHeader.FilterGroup(0);
    end;
}
