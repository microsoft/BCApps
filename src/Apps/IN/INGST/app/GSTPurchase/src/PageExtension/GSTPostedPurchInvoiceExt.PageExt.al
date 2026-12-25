// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Purchases.History;

using Microsoft.Finance.GST.Purchase;

pageextension 18081 "GST Posted Purch. Invoice Ext" extends "Posted Purchase Invoice"
{
    layout
    {
        addafter("Shipping and Payment")
        {
            group("Tax Information")
            {
                field("Bill of Entry Date"; Rec."Bill of Entry Date")
                {
                    Editable = false;
                    ApplicationArea = Basic, Suite;
                    ToolTip = 'Specifies the entry date defined in bill of entry document.';
                }
                field("Bill of Entry No."; Rec."Bill of Entry No.")
                {
                    Editable = false;
                    ApplicationArea = Basic, Suite;
                    ToolTip = 'Specifies the bill of entry number. It is a document number which is submitted to custom department .';
                }
                field("Without Bill Of Entry"; Rec."Without Bill Of Entry")
                {
                    Editable = false;
                    ApplicationArea = Basic, Suite;
                    ToolTip = 'Specifies whether the invoice is with or without bill of entry.';
                }
                field("Bill of Entry Value"; Rec."Bill of Entry Value")
                {
                    Editable = false;
                    ApplicationArea = Basic, Suite;
                    ToolTip = 'Specifies the values as mentioned in bill of entry document.';
                }
                field("Invoice Type"; Rec."Invoice Type")
                {
                    Editable = false;
                    ApplicationArea = Basic, Suite;
                    ToolTip = 'Specifies the type of the invoice created. For example, Self Invoice/Debit Note/Supplementary/Non-GST.';
                }
                field("GST Invoice"; Rec."GST Invoice")
                {
                    Editable = false;
                    ApplicationArea = Basic, Suite;
                    ToolTip = 'Specifies if GST is applicable.';
                }
                field("POS Out Of India"; Rec."POS Out Of India")
                {
                    Editable = false;
                    ApplicationArea = Basic, Suite;
                    ToolTip = 'Specifies if the place of supply of invoice is out of India.';

                }
                field("POS as Vendor State"; Rec."POS as Vendor State")
                {
                    Editable = false;
                    ApplicationArea = Basic, Suite;
                    ToolTip = 'Specifies the vendor state code.';
                }
                field("Associated Enterprises"; Rec."Associated Enterprises")
                {
                    Editable = false;
                    ApplicationArea = Basic, Suite;
                    ToolTip = 'Specifies that an import transaction of services from companys Associates Vendor';
                }
                field("Location State Code"; Rec."Location State Code")
                {
                    Editable = false;
                    ApplicationArea = Basic, Suite;
                    ToolTip = 'Specifies the state code mentioned in location used in the transaction.';
                }
                field("Location GST Reg. No."; Rec."Location GST Reg. No.")
                {
                    Editable = false;
                    ApplicationArea = Basic, Suite;
                    ToolTip = 'Specifies the GST Registration number of the Location specified on the journal line.';
                }
                field("Vendor GST Reg. No."; Rec."Vendor GST Reg. No.")
                {
                    Editable = false;
                    ApplicationArea = Basic, Suite;
                    ToolTip = 'Specifies the GST Registration number of the vendor';
                }
                field("Order Address GST Reg. No."; Rec."Order Address GST Reg. No.")
                {
                    Editable = false;
                    ApplicationArea = Basic, Suite;
                    ToolTip = 'Specifies the GST registration number of the mentioned order address in the transaction.';
                }
                field("GST Order Address State"; Rec."GST Order Address State")
                {
                    Editable = false;
                    ApplicationArea = Basic, Suite;
                    ToolTip = 'Specifies the state code of the mentioned order address in the transaction.';
                }
                field("Nature of Supply"; Rec."Nature of Supply")
                {
                    Editable = false;
                    ApplicationArea = Basic, Suite;
                    ToolTip = 'Specifies the nature of GST transaction. For example, B2B/B2C.';
                }
                field("Vehicle No."; Rec."Vehicle No.")
                {
                    Editable = false;
                    ApplicationArea = Basic, Suite;
                    ToolTip = 'Specifies the vehicle number on the sales document.';
                }
                field("Vehicle Type"; Rec."Vehicle Type")
                {
                    Editable = false;
                    ApplicationArea = Basic, Suite;
                    ToolTip = 'Specifies the vehicle type on the sales document. For example, Regular/ODC.';
                }
                field("Distance (Km)"; Rec."Distance (Km)")
                {
                    Editable = false;
                    ApplicationArea = Basic, Suite;
                    ToolTip = 'Specifies the distance on the purchase document.';
                }
                field("Shipping Agent Code"; Rec."Shipping Agent Code")
                {
                    Editable = false;
                    ApplicationArea = Basic, Suite;
                    ToolTip = 'Specifies the shipping agent code. For example, DHL, FedEx etc.';

                }
                field("Rate Change Applicable"; Rec."Rate Change Applicable")
                {
                    Editable = false;
                    ApplicationArea = Basic, Suite;
                    ToolTip = 'Specifies if rate change is applicable on the sales document.';
                }
                field("Supply Finish Date"; Rec."Supply Finish Date")
                {
                    Editable = false;
                    ApplicationArea = Basic, Suite;
                    ToolTip = 'Specifies the supply finish date. For example, Before rate change/After rate change.';
                }
                field("E-Way Bill No."; Rec."E-Way Bill No.")
                {
                    ApplicationArea = Basic, Suite;
                    ToolTip = 'Specifies the E-way bill number on the purchase document.';
                }
                field("Acknowledgement No."; Rec."Acknowledgement No.")
                {
                    ApplicationArea = Basic, Suite;
                    Editable = false;
                    ToolTip = 'Specifies the acknowledgement number assigned by the e-invoice portal.';
                }
                field("IRN Hash"; Rec."IRN Hash")
                {
                    ApplicationArea = Basic, Suite;
                    Editable = false;
                    ToolTip = 'Specifies the invoice reference number assigned by the e-invoice portal.';
                }
                field("Acknowledgement Date"; Rec."Acknowledgement Date")
                {
                    ApplicationArea = Basic, Suite;
                    Editable = false;
                    ToolTip = 'Specifies the date and time of the e-invoice acknowledgement.';
                }
                field(IsJSONImported; Rec.IsJSONImported)
                {
                    ApplicationArea = Basic, Suite;
                    Editable = false;
                    ToolTip = 'Specifies whether an e-invoice response has been imported.';
                }
                field("E-Inv. Cancelled Date"; Rec."E-Inv. Cancelled Date")
                {
                    ApplicationArea = Basic, Suite;
                    Editable = false;
                    ToolTip = 'Specifies the date and time the e-invoice was cancelled.';
                }
                field("Cancel Reason"; Rec."Cancel Reason")
                {
                    ApplicationArea = Basic, Suite;
                    Editable = false;
                    ToolTip = 'Specifies the reason for cancelling the e-invoice.';
                }
            }
        }
        addlast(FactBoxes)
        {
            part("QR Code"; "Purch. Invoice QR Code")
            {
                ApplicationArea = Basic, Suite;
                Caption = 'QR Code';
                SubPageLink = "No." = field("No.");
            }
        }
    }

    actions
    {
        addafter(Print)
        {
            action("Generate E-Invoice")
            {
                ApplicationArea = Basic, Suite;
                Caption = 'Generate e-invoice';
                Image = ExportFile;
                ToolTip = 'Exports an e-invoice JSON file for an unregistered vendor or an import of services under reverse charge.';

                trigger OnAction()
                var
                    GSTPurchaseSubscribers: Codeunit "GST Purchase Subscribers";
                begin
                    GSTPurchaseSubscribers.GenerateEInvoice(Rec);
                end;
            }
            action("Import E-Invoice Response")
            {
                ApplicationArea = Basic, Suite;
                Caption = 'Import e-invoice response';
                Image = ImportCodes;
                ToolTip = 'Imports an e-invoice response and updates the acknowledgement, IRN, QR code, or cancellation date.';

                trigger OnAction()
                var
                    GSTPurchaseSubscribers: Codeunit "GST Purchase Subscribers";
                begin
                    GSTPurchaseSubscribers.ImportEInvoiceResponse(Rec);
                    CurrPage.Update(false);
                end;
            }
            action("Cancel E-Invoice")
            {
                ApplicationArea = Basic, Suite;
                Caption = 'Cancel e-invoice';
                Image = Cancel;
                ToolTip = 'Exports a cancellation JSON file for the purchase e-invoice.';

                trigger OnAction()
                var
                    GSTPurchaseSubscribers: Codeunit "GST Purchase Subscribers";
                begin
                    GSTPurchaseSubscribers.GenerateCancelEInvoice(Rec);
                    CurrPage.Update(false);
                end;
            }
        }
    }
}
