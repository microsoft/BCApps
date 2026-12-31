// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Sales.History;

using Microsoft.Foundation.Attachment;

/// <summary>
/// Joins the posted sales invoices to their header attachments, so that the attachments of a filtered invoice list are read in one statement.
/// The filter elements are the fields of the Posted Sales Invoices list that its filters can be copied to.
/// </summary>
query 1183 "Posted Sales Inv. Attachments"
{
    Access = Internal;
    QueryType = Normal;

    elements
    {
        dataitem(SalesInvoiceHeader; "Sales Invoice Header")
        {
            filter(No; "No.")
            {
            }
            // Limits the query to a batch of invoices, apart from any filter of the list on "No.".
            filter(InvoiceNoBatch; "No.")
            {
            }
            filter(OrderNo; "Order No.")
            {
            }
            filter(PreAssignedNo; "Pre-Assigned No.")
            {
            }
            filter(SellToCustomerNo; "Sell-to Customer No.")
            {
            }
            filter(SellToCustomerName; "Sell-to Customer Name")
            {
            }
            filter(SellToPostCode; "Sell-to Post Code")
            {
            }
            filter(SellToCountryRegionCode; "Sell-to Country/Region Code")
            {
            }
            filter(SellToContact; "Sell-to Contact")
            {
            }
            filter(BillToCustomerNo; "Bill-to Customer No.")
            {
            }
            filter(BillToName; "Bill-to Name")
            {
            }
            filter(BillToPostCode; "Bill-to Post Code")
            {
            }
            filter(BillToCountryRegionCode; "Bill-to Country/Region Code")
            {
            }
            filter(BillToContact; "Bill-to Contact")
            {
            }
            filter(ShipToCode; "Ship-to Code")
            {
            }
            filter(ShipToName; "Ship-to Name")
            {
            }
            filter(ShipToPostCode; "Ship-to Post Code")
            {
            }
            filter(ShipToCountryRegionCode; "Ship-to Country/Region Code")
            {
            }
            filter(ShipToContact; "Ship-to Contact")
            {
            }
            filter(PostingDate; "Posting Date")
            {
            }
            filter(DocumentDate; "Document Date")
            {
            }
            filter(DueDate; "Due Date")
            {
            }
            filter(ShipmentDate; "Shipment Date")
            {
            }
            filter(CurrencyCode; "Currency Code")
            {
            }
            filter(SalespersonCode; "Salesperson Code")
            {
            }
            filter(ShortcutDimension1Code; "Shortcut Dimension 1 Code")
            {
            }
            filter(ShortcutDimension2Code; "Shortcut Dimension 2 Code")
            {
            }
            filter(LocationCode; "Location Code")
            {
            }
            // The list filters the responsibility center twice: by the user's filter and by the user's sales responsibility center.
            filter(ResponsibilityCenter; "Responsibility Center")
            {
            }
            filter(ResponsibilityCenter2; "Responsibility Center")
            {
            }
            filter(NoPrinted; "No. Printed")
            {
            }
            filter(ExternalDocumentNo; "External Document No.")
            {
            }
            filter(YourReference; "Your Reference")
            {
            }
            filter(PaymentTermsCode; "Payment Terms Code")
            {
            }
            filter(PaymentDiscountPct; "Payment Discount %")
            {
            }
            filter(ShipmentMethodCode; "Shipment Method Code")
            {
            }
            filter(ShippingAgentCode; "Shipping Agent Code")
            {
            }
            filter(DocumentExchangeStatus; "Document Exchange Status")
            {
            }
            filter(Amount; Amount)
            {
            }
            filter(AmountIncludingVAT; "Amount Including VAT")
            {
            }
            filter(RemainingAmount; "Remaining Amount")
            {
            }
            filter(Closed; Closed)
            {
            }
            filter(Cancelled; Cancelled)
            {
            }
            filter(Corrective; Corrective)
            {
            }
            dataitem(DocumentAttachment; "Document Attachment")
            {
                DataItemLink = "No." = SalesInvoiceHeader."No.";
                DataItemTableFilter = "Table ID" = const(112);
                SqlJoinType = InnerJoin;

                column(DocumentNo; "No.")
                {
                }
                column(DocumentType; "Document Type")
                {
                }
                column(LineNo; "Line No.")
                {
                }
                column(ID; ID)
                {
                }
                column(FileName; "File Name")
                {
                }
                column(FileExtension; "File Extension")
                {
                }
                column(FileType; "File Type")
                {
                }
                column(AttachedDate; "Attached Date")
                {
                }
                column(AttachedBy; "Attached By")
                {
                }
            }
        }
    }
}
