// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Finance.VAT.Reporting;

using Microsoft.Purchases.Payables;

page 10049 "IRS 1099 Form Doc Line Details"
{
    PageType = List;
    SourceTable = "IRS 1099 Form Doc. Line Detail";
    ApplicationArea = BasicCA, BasicUS;
    Editable = false;

    layout
    {
        area(content)
        {
            repeater(Group)
            {
                field("Vendor Ledger Entry No."; Rec."Vendor Ledger Entry No.")
                {
                    Tooltip = 'Specifies the vendor ledger entry number.';
                }
                field("Vendor No."; VendorLedgerEntry."Vendor No.")
                {
                    Caption = 'Vendor No.';
                    ToolTip = 'Specifies the vendor number.';
                }
                field("Document Type"; Rec."Document Type")
                {
                    Tooltip = 'Specifies the document type of the vendor ledger entry.';
                }
                field("Document No."; Rec."Document No.")
                {
                    Tooltip = 'Specifies the document number of the vendor ledger entry.';
                }
                field("Posting Date"; VendorLedgerEntry."Posting Date")
                {
                    Caption = 'Posting Date';
                    ToolTip = 'Specifies the posting date of the invoice or credit memo. It can be outside the reporting period used to calculate the amount.';
                }
                field("Document Date"; VendorLedgerEntry."Document Date")
                {
                    Caption = 'Document Date';
                    ToolTip = 'Specifies the document date of the invoice or credit memo.';
                }
                field(Description; Rec.Description)
                {
                    Tooltip = 'Specifies the description of the vendor ledger entry.';
                }
                field("Calculated Amount"; Rec."Calculated Amount")
                {
                    Tooltip = 'Specifies the calculated amount that contributes to the form line total.';
                }
                field("IRS 1099 Reporting Amount"; Rec."IRS 1099 Reporting Amount")
                {
                    Caption = 'Document IRS 1099 Reporting Amount';
                    Tooltip = 'Specifies the invoice or credit memo''s stored 1099-liable amount, not the amount paid in a particular reporting period.';
                }
                field("IRS 1099 Reporting Period"; VendorLedgerEntry."IRS 1099 Reporting Period")
                {
                    Caption = 'IRS Setup Period';
                    ToolTip = 'Specifies the period used for the entry''s IRS form and box setup, not the reporting period of applied payments and refunds.';
                    Visible = false;
                }
            }
        }
    }

    var
        VendorLedgerEntry: Record "Vendor Ledger Entry";

    trigger OnAfterGetRecord()
    begin
        VendorLedgerEntry.SetLoadFields("Vendor No.", "Posting Date", "Document Date", "IRS 1099 Reporting Period");
        if not VendorLedgerEntry.Get(Rec."Vendor Ledger Entry No.") then
            Clear(VendorLedgerEntry);
    end;
}
