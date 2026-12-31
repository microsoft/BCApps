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
        TempAttachmentWithContent: Record "Document Attachment" temporary;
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
        PostedSalesInvAttachments: Query "Posted Sales Inv. Attachments";
        AppliedFilters: Dictionary of [Integer, List of [Text]];
        IsSourceViewExact: Boolean;
        IsRespCenterViewExact: Boolean;
    begin
        TempDocumentAttachment.Reset();
        TempDocumentAttachment.DeleteAll();
        TempAttachmentWithContent.Reset();
        TempAttachmentWithContent.DeleteAll();
        if not IsSourceViewSet then
            exit;

        // The query keeps a subset of the filters, so it can return more attachments but never fewer.
        IsSourceViewExact := ApplyViewToQuery(SourceSalesInvoiceHeader, PostedSalesInvAttachments, AppliedFilters);
        IsRespCenterViewExact := ApplyViewToQuery(RespCenterSalesInvoiceHeader, PostedSalesInvAttachments, AppliedFilters);

        if IsSourceViewExact then
            ReadAttachments(PostedSalesInvAttachments, TempDocumentAttachment)
        else
            // A small view, such as a selection of marked invoices, is cheaper to read first than all attachments that the query returns.
            if SourceSalesInvoiceHeader.Count() <= GetSmallViewInvoiceCount() then
                ReadAttachmentsOfInvoicesInView(PostedSalesInvAttachments, TempDocumentAttachment)
            else begin
                ReadAttachments(PostedSalesInvAttachments, TempDocumentAttachment);
                RemoveInvoicesOutsideView(SourceSalesInvoiceHeader, TempDocumentAttachment);
            end;

        if not IsRespCenterViewExact then
            RemoveInvoicesOutsideView(RespCenterSalesInvoiceHeader, TempDocumentAttachment);

        CollectContentState(TempDocumentAttachment);
    end;

    /// <summary>
    /// Specifies whether the attachment of a buffer row had content when the attachments were collected.
    /// Viewing and downloading check the persisted attachment again.
    /// </summary>
    /// <param name="TempDocumentAttachment">The buffer row.</param>
    /// <returns>True if the attachment had content.</returns>
    procedure HasContent(var TempDocumentAttachment: Record "Document Attachment" temporary): Boolean
    begin
        // The whole primary key is needed, because posted copies keep the ID of their source.
        exit(TempAttachmentWithContent.Get(
            TempDocumentAttachment."Table ID", TempDocumentAttachment."No.", TempDocumentAttachment."Document Type",
            TempDocumentAttachment."Line No.", TempDocumentAttachment.ID));
    end;

    local procedure CollectContentState(var TempDocumentAttachment: Record "Document Attachment" temporary)
    var
        [SecurityFiltering(SecurityFilter::Filtered)]
        DocumentAttachment: Record "Document Attachment";
        InvoiceNoFilter: Text;
    begin
        DocumentAttachment.SetRange("Table ID", Database::"Sales Invoice Header");

        // The full record is loaded, because subscribers of HasContent can read fields of other apps.
        foreach InvoiceNoFilter in GetInvoiceNoBatchFilters(GetInvoiceNos(TempDocumentAttachment)) do begin
            DocumentAttachment.SetFilter("No.", InvoiceNoFilter);
            if DocumentAttachment.FindSet() then
                repeat
                    if TempDocumentAttachment.Get(
                        DocumentAttachment."Table ID", DocumentAttachment."No.", DocumentAttachment."Document Type",
                        DocumentAttachment."Line No.", DocumentAttachment.ID)
                    then
                        if DocumentAttachment.HasContent() then begin
                            TempAttachmentWithContent := TempDocumentAttachment;
                            TempAttachmentWithContent.Insert();
                        end;
                until DocumentAttachment.Next() = 0;
        end;
    end;

    local procedure GetInvoiceNos(var TempDocumentAttachment: Record "Document Attachment" temporary) InvoiceNos: List of [Code[20]]
    var
        InvoiceNo: Code[20];
    begin
        // The primary key sorts the attachments by "No.", so each invoice is added only once.
        InvoiceNo := '';
        if TempDocumentAttachment.FindSet() then
            repeat
                if TempDocumentAttachment."No." <> InvoiceNo then begin
                    InvoiceNo := TempDocumentAttachment."No.";
                    InvoiceNos.Add(InvoiceNo);
                end;
            until TempDocumentAttachment.Next() = 0;
    end;

    local procedure ReadAttachmentsOfInvoicesInView(var PostedSalesInvAttachments: Query "Posted Sales Inv. Attachments"; var TempDocumentAttachment: Record "Document Attachment" temporary)
    var
        InvoiceNos: List of [Code[20]];
        InvoiceNoFilter: Text;
    begin
        SourceSalesInvoiceHeader.SetLoadFields("No.");
        if SourceSalesInvoiceHeader.FindSet() then
            repeat
                InvoiceNos.Add(SourceSalesInvoiceHeader."No.");
            until SourceSalesInvoiceHeader.Next() = 0;

        foreach InvoiceNoFilter in GetInvoiceNoBatchFilters(InvoiceNos) do begin
            PostedSalesInvAttachments.SetFilter(InvoiceNoBatch, InvoiceNoFilter);
            ReadAttachments(PostedSalesInvAttachments, TempDocumentAttachment);
        end;
    end;

    local procedure ReadAttachments(var PostedSalesInvAttachments: Query "Posted Sales Inv. Attachments"; var TempDocumentAttachment: Record "Document Attachment" temporary)
    begin
        PostedSalesInvAttachments.Open();
        while PostedSalesInvAttachments.Read() do begin
            TempDocumentAttachment.Init();
            TempDocumentAttachment."Table ID" := Database::"Sales Invoice Header";
            TempDocumentAttachment."No." := PostedSalesInvAttachments.DocumentNo;
            TempDocumentAttachment."Document Type" := PostedSalesInvAttachments.DocumentType;
            TempDocumentAttachment."Line No." := PostedSalesInvAttachments.LineNo;
            TempDocumentAttachment.ID := PostedSalesInvAttachments.ID;
            TempDocumentAttachment."File Name" := PostedSalesInvAttachments.FileName;
            TempDocumentAttachment."File Extension" := PostedSalesInvAttachments.FileExtension;
            TempDocumentAttachment."File Type" := PostedSalesInvAttachments.FileType;
            TempDocumentAttachment."Attached Date" := PostedSalesInvAttachments.AttachedDate;
            TempDocumentAttachment."Attached By" := PostedSalesInvAttachments.AttachedBy;
            TempDocumentAttachment.Insert();
        end;
        PostedSalesInvAttachments.Close();
    end;

    /// <summary>
    /// Copies the filters of a view to the query.
    /// </summary>
    /// <returns>False if the view has filters or marks that the query cannot apply, so that its result must be checked against the view.</returns>
    local procedure ApplyViewToQuery(var SalesInvoiceHeader: Record "Sales Invoice Header"; var PostedSalesInvAttachments: Query "Posted Sales Inv. Attachments"; var AppliedFilters: Dictionary of [Integer, List of [Text]]) IsExact: Boolean
    var
        SalesInvoiceHeaderRecordRef: RecordRef;
        SalesInvoiceHeaderFieldRef: FieldRef;
        FilterGroupNo: Integer;
        FieldIndex: Integer;
        FilterText: Text;
    begin
        IsExact := not SalesInvoiceHeader.MarkedOnly();
        SalesInvoiceHeaderRecordRef.GetTable(SalesInvoiceHeader);

        // The cross-column search group needs only one of its filters to match, so it cannot be combined with the other filters.
        SalesInvoiceHeaderRecordRef.FilterGroup(-1);
        if SalesInvoiceHeaderRecordRef.GetFilters() <> '' then
            IsExact := false;

        for FilterGroupNo := 0 to 255 do begin
            SalesInvoiceHeaderRecordRef.FilterGroup(FilterGroupNo);
            if SalesInvoiceHeaderRecordRef.GetFilters() <> '' then
                for FieldIndex := 1 to SalesInvoiceHeaderRecordRef.FieldCount() do begin
                    SalesInvoiceHeaderFieldRef := SalesInvoiceHeaderRecordRef.FieldIndex(FieldIndex);
                    FilterText := SalesInvoiceHeaderFieldRef.GetFilter();
                    // A FlowFilter alone does not limit the invoices.
                    if (FilterText <> '') and (SalesInvoiceHeaderFieldRef.Class() <> FieldClass::FlowFilter) then
                        if not ApplyFilterToQuery(PostedSalesInvAttachments, SalesInvoiceHeaderFieldRef.Number(), FilterText, AppliedFilters) then
                            IsExact := false;
                end;
        end;
        SalesInvoiceHeaderRecordRef.FilterGroup(0);
    end;

    local procedure ApplyFilterToQuery(var PostedSalesInvAttachments: Query "Posted Sales Inv. Attachments"; FieldNo: Integer; FilterText: Text; var AppliedFilters: Dictionary of [Integer, List of [Text]]): Boolean
    var
        FieldFilters: List of [Text];
    begin
        if AppliedFilters.Get(FieldNo, FieldFilters) then
            if FieldFilters.Contains(FilterText) then
                exit(true);

        if not SetQueryFilter(PostedSalesInvAttachments, FieldNo, FieldFilters.Count() + 1, FilterText) then
            exit(false);

        FieldFilters.Add(FilterText);
        AppliedFilters.Set(FieldNo, FieldFilters);
        exit(true);
    end;

    local procedure SetQueryFilter(var PostedSalesInvAttachments: Query "Posted Sales Inv. Attachments"; FieldNo: Integer; Slot: Integer; FilterText: Text): Boolean
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
    begin
        // A query filter replaces the previous filter on the same element, so a second filter on a field needs a second element.
        if Slot = 2 then begin
            if FieldNo <> SalesInvoiceHeader.FieldNo("Responsibility Center") then
                exit(false);
            PostedSalesInvAttachments.SetFilter(ResponsibilityCenter2, FilterText);
            exit(true);
        end;
        if Slot <> 1 then
            exit(false);

        case FieldNo of
            SalesInvoiceHeader.FieldNo("No."):
                PostedSalesInvAttachments.SetFilter(No, FilterText);
            SalesInvoiceHeader.FieldNo("Order No."):
                PostedSalesInvAttachments.SetFilter(OrderNo, FilterText);
            SalesInvoiceHeader.FieldNo("Pre-Assigned No."):
                PostedSalesInvAttachments.SetFilter(PreAssignedNo, FilterText);
            SalesInvoiceHeader.FieldNo("Sell-to Customer No."):
                PostedSalesInvAttachments.SetFilter(SellToCustomerNo, FilterText);
            SalesInvoiceHeader.FieldNo("Sell-to Customer Name"):
                PostedSalesInvAttachments.SetFilter(SellToCustomerName, FilterText);
            SalesInvoiceHeader.FieldNo("Sell-to Post Code"):
                PostedSalesInvAttachments.SetFilter(SellToPostCode, FilterText);
            SalesInvoiceHeader.FieldNo("Sell-to Country/Region Code"):
                PostedSalesInvAttachments.SetFilter(SellToCountryRegionCode, FilterText);
            SalesInvoiceHeader.FieldNo("Sell-to Contact"):
                PostedSalesInvAttachments.SetFilter(SellToContact, FilterText);
            SalesInvoiceHeader.FieldNo("Bill-to Customer No."):
                PostedSalesInvAttachments.SetFilter(BillToCustomerNo, FilterText);
            SalesInvoiceHeader.FieldNo("Bill-to Name"):
                PostedSalesInvAttachments.SetFilter(BillToName, FilterText);
            SalesInvoiceHeader.FieldNo("Bill-to Post Code"):
                PostedSalesInvAttachments.SetFilter(BillToPostCode, FilterText);
            SalesInvoiceHeader.FieldNo("Bill-to Country/Region Code"):
                PostedSalesInvAttachments.SetFilter(BillToCountryRegionCode, FilterText);
            SalesInvoiceHeader.FieldNo("Bill-to Contact"):
                PostedSalesInvAttachments.SetFilter(BillToContact, FilterText);
            SalesInvoiceHeader.FieldNo("Ship-to Code"):
                PostedSalesInvAttachments.SetFilter(ShipToCode, FilterText);
            SalesInvoiceHeader.FieldNo("Ship-to Name"):
                PostedSalesInvAttachments.SetFilter(ShipToName, FilterText);
            SalesInvoiceHeader.FieldNo("Ship-to Post Code"):
                PostedSalesInvAttachments.SetFilter(ShipToPostCode, FilterText);
            SalesInvoiceHeader.FieldNo("Ship-to Country/Region Code"):
                PostedSalesInvAttachments.SetFilter(ShipToCountryRegionCode, FilterText);
            SalesInvoiceHeader.FieldNo("Ship-to Contact"):
                PostedSalesInvAttachments.SetFilter(ShipToContact, FilterText);
            SalesInvoiceHeader.FieldNo("Posting Date"):
                PostedSalesInvAttachments.SetFilter(PostingDate, FilterText);
            SalesInvoiceHeader.FieldNo("Document Date"):
                PostedSalesInvAttachments.SetFilter(DocumentDate, FilterText);
            SalesInvoiceHeader.FieldNo("Due Date"):
                PostedSalesInvAttachments.SetFilter(DueDate, FilterText);
            SalesInvoiceHeader.FieldNo("Shipment Date"):
                PostedSalesInvAttachments.SetFilter(ShipmentDate, FilterText);
            SalesInvoiceHeader.FieldNo("Currency Code"):
                PostedSalesInvAttachments.SetFilter(CurrencyCode, FilterText);
            SalesInvoiceHeader.FieldNo("Salesperson Code"):
                PostedSalesInvAttachments.SetFilter(SalespersonCode, FilterText);
            SalesInvoiceHeader.FieldNo("Shortcut Dimension 1 Code"):
                PostedSalesInvAttachments.SetFilter(ShortcutDimension1Code, FilterText);
            SalesInvoiceHeader.FieldNo("Shortcut Dimension 2 Code"):
                PostedSalesInvAttachments.SetFilter(ShortcutDimension2Code, FilterText);
            SalesInvoiceHeader.FieldNo("Location Code"):
                PostedSalesInvAttachments.SetFilter(LocationCode, FilterText);
            SalesInvoiceHeader.FieldNo("Responsibility Center"):
                PostedSalesInvAttachments.SetFilter(ResponsibilityCenter, FilterText);
            SalesInvoiceHeader.FieldNo("No. Printed"):
                PostedSalesInvAttachments.SetFilter(NoPrinted, FilterText);
            SalesInvoiceHeader.FieldNo("External Document No."):
                PostedSalesInvAttachments.SetFilter(ExternalDocumentNo, FilterText);
            SalesInvoiceHeader.FieldNo("Your Reference"):
                PostedSalesInvAttachments.SetFilter(YourReference, FilterText);
            SalesInvoiceHeader.FieldNo("Payment Terms Code"):
                PostedSalesInvAttachments.SetFilter(PaymentTermsCode, FilterText);
            SalesInvoiceHeader.FieldNo("Payment Discount %"):
                PostedSalesInvAttachments.SetFilter(PaymentDiscountPct, FilterText);
            SalesInvoiceHeader.FieldNo("Shipment Method Code"):
                PostedSalesInvAttachments.SetFilter(ShipmentMethodCode, FilterText);
            SalesInvoiceHeader.FieldNo("Shipping Agent Code"):
                PostedSalesInvAttachments.SetFilter(ShippingAgentCode, FilterText);
            SalesInvoiceHeader.FieldNo("Document Exchange Status"):
                PostedSalesInvAttachments.SetFilter(DocumentExchangeStatus, FilterText);
            SalesInvoiceHeader.FieldNo(Amount):
                PostedSalesInvAttachments.SetFilter(Amount, FilterText);
            SalesInvoiceHeader.FieldNo("Amount Including VAT"):
                PostedSalesInvAttachments.SetFilter(AmountIncludingVAT, FilterText);
            SalesInvoiceHeader.FieldNo("Remaining Amount"):
                PostedSalesInvAttachments.SetFilter(RemainingAmount, FilterText);
            SalesInvoiceHeader.FieldNo(Closed):
                PostedSalesInvAttachments.SetFilter(Closed, FilterText);
            SalesInvoiceHeader.FieldNo(Cancelled):
                PostedSalesInvAttachments.SetFilter(Cancelled, FilterText);
            SalesInvoiceHeader.FieldNo(Corrective):
                PostedSalesInvAttachments.SetFilter(Corrective, FilterText);
            else
                exit(false);
        end;
        exit(true);
    end;

    /// <summary>
    /// Removes the attachments of the invoices that are not in the view, checking a batch of invoices per statement.
    /// </summary>
    local procedure RemoveInvoicesOutsideView(var SalesInvoiceHeader: Record "Sales Invoice Header"; var TempDocumentAttachment: Record "Document Attachment" temporary)
    var
        InvoiceNos: List of [Code[20]];
        InvoiceNosInView: Dictionary of [Code[20], Boolean];
        InvoiceNoFilter: Text;
        InvoiceNo: Code[20];
    begin
        InvoiceNos := GetInvoiceNos(TempDocumentAttachment);
        foreach InvoiceNoFilter in GetInvoiceNoBatchFilters(InvoiceNos) do
            CollectInvoicesInView(SalesInvoiceHeader, InvoiceNoFilter, InvoiceNosInView);

        foreach InvoiceNo in InvoiceNos do
            if not InvoiceNosInView.ContainsKey(InvoiceNo) then begin
                TempDocumentAttachment.SetRange("No.", InvoiceNo);
                TempDocumentAttachment.DeleteAll();
            end;
        TempDocumentAttachment.Reset();
    end;

    local procedure CollectInvoicesInView(var SalesInvoiceHeader: Record "Sales Invoice Header"; InvoiceNoFilter: Text; var InvoiceNosInView: Dictionary of [Code[20], Boolean])
    begin
        // The extra filter group keeps every filter of the view, including existing filters on "No.".
        SalesInvoiceHeader.FilterGroup(MembershipFilterGroup);
        SalesInvoiceHeader.SetFilter("No.", InvoiceNoFilter);
        SalesInvoiceHeader.SetLoadFields("No.");
        if SalesInvoiceHeader.FindSet() then
            repeat
                InvoiceNosInView.Set(SalesInvoiceHeader."No.", true);
            until SalesInvoiceHeader.Next() = 0;
        SalesInvoiceHeader.SetRange("No.");
        SalesInvoiceHeader.FilterGroup(0);
    end;

    /// <summary>
    /// Splits invoice numbers into filters of one batch each, with every number quoted so that it matches literally.
    /// </summary>
    local procedure GetInvoiceNoBatchFilters(InvoiceNos: List of [Code[20]]) BatchFilters: List of [Text]
    var
        InvoiceNoFilter: TextBuilder;
        InvoiceNo: Code[20];
        BatchCount: Integer;
    begin
        BatchCount := 0;
        foreach InvoiceNo in InvoiceNos do begin
            if BatchCount > 0 then
                InvoiceNoFilter.Append('|');
            InvoiceNoFilter.Append('''' + Format(InvoiceNo).Replace('''', '''''') + '''');
            BatchCount += 1;
            if BatchCount = GetInvoiceBatchSize() then begin
                BatchFilters.Add(InvoiceNoFilter.ToText());
                InvoiceNoFilter.Clear();
                BatchCount := 0;
            end;
        end;
        if BatchCount > 0 then
            BatchFilters.Add(InvoiceNoFilter.ToText());
    end;

    local procedure GetInvoiceBatchSize(): Integer
    begin
        exit(200);
    end;

    local procedure GetSmallViewInvoiceCount(): Integer
    begin
        exit(5 * GetInvoiceBatchSize());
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
