// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Peppol;

using Microsoft.Sales.History;

interface "PEPPOL Billing Ref. Provider"
{
    /// <summary>
    /// Gets billing reference information using the original credit memo document type.
    /// </summary>
    /// <param name="SalesCrMemoHeader">The posted credit memo header represented as a sales credit memo.</param>
    /// <param name="InvoiceDocRefID">Returns the invoice document reference ID.</param>
    /// <param name="InvoiceDocRefIssueDate">Returns the invoice document reference issue date.</param>
    /// <param name="ProcessedDocType">The original document type being processed (Sale or Service).</param>
    procedure GetCrMemoBillingReferenceInfo(SalesCrMemoHeader: Record "Sales Cr.Memo Header"; var InvoiceDocRefID: Text; var InvoiceDocRefIssueDate: Text; ProcessedDocType: Option Sale,Service)
}
