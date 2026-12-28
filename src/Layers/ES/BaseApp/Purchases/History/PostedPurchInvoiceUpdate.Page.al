// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Purchases.History;

using Microsoft.EServices.EDocument;
using Microsoft.Finance.GeneralLedger.Setup;
#if not CLEAN30
using Microsoft.Purchases.Vendor;
#endif

page 1351 "Posted Purch. Invoice - Update"
{
    Caption = 'Posted Purch. Invoice - Update';
    DeleteAllowed = false;
    Editable = true;
    InsertAllowed = false;
    ModifyAllowed = true;
    PageType = Card;
    ShowFilter = false;
    SourceTable = "Purch. Inv. Header";
    SourceTableTemporary = true;

    layout
    {
        area(content)
        {
            group(General)
            {
                Caption = 'General';
                field("No."; Rec."No.")
                {
                    ApplicationArea = Basic, Suite;
                    Editable = false;
                }
                field("Buy-from Vendor Name"; Rec."Buy-from Vendor Name")
                {
                    ApplicationArea = Basic, Suite;
                    Caption = 'Vendor';
                    Editable = false;
                }
                field("Posting Date"; Rec."Posting Date")
                {
                    ApplicationArea = Basic, Suite;
                    Editable = false;
                }
            }
            group("Invoice Details")
            {
                Caption = 'Invoice Details';
                field("Payment Reference"; Rec."Payment Reference")
                {
                    ApplicationArea = Basic, Suite;
                    Editable = true;
                }
                field("Payment Method Code"; Rec."Payment Method Code")
                {
                    ApplicationArea = Basic, Suite;
                    Visible = IsPaymentMethodCodeVisible;
                }
                field("Vendor Bank Account Code"; Rec."Vendor Bank Account Code")
                {
                    ApplicationArea = Basic, Suite;
                    ToolTip = 'Specifies the vendor bank account to pay for this document. If blank, payments use the vendor''s preferred bank account.';
#if not CLEAN30
                    Visible = VendorBankAccFeatureEnabled;
#endif
                }
                field("Creditor No."; Rec."Creditor No.")
                {
                    ApplicationArea = Basic, Suite;
                    Editable = true;
                }
                field(OperationDescription; OperationDescription)
                {
                    ApplicationArea = Basic, Suite;
                    Caption = 'Operation Description';
                    Editable = true;
                    MultiLine = true;
                    ToolTip = 'Specifies the Operation Description.';

                    trigger OnValidate()
                    var
                        SIIManagement: Codeunit "SII Management";
                    begin
                        SIIManagement.SplitOperationDescription(OperationDescription, Rec."Operation Description", Rec."Operation Description 2");
                        Rec.Validate("Operation Description");
                        Rec.Validate("Operation Description 2");
                    end;
                }
                field("Special Scheme Code"; Rec."Special Scheme Code")
                {
                    ApplicationArea = Basic, Suite;
                    Editable = true;
                    ToolTip = 'Specifies the Special Scheme Code.';
                }
                field("Invoice Type"; Rec."Invoice Type")
                {
                    ApplicationArea = Basic, Suite;
                    Editable = true;
                    ToolTip = 'Specifies the Invoice Type.';
                }
                field("ID Type"; Rec."ID Type")
                {
                    ApplicationArea = Basic, Suite;
                    Editable = true;
                    ToolTip = 'Specifies the ID Type.';
                }
                field("Succeeded Company Name"; Rec."Succeeded Company Name")
                {
                    ApplicationArea = Basic, Suite;
                    Editable = true;
                    ToolTip = 'Specifies the name of the company successor in connection with corporate restructuring.';
                }
                field("Succeeded VAT Registration No."; Rec."Succeeded VAT Registration No.")
                {
                    ApplicationArea = Basic, Suite;
                    Editable = true;
                    ToolTip = 'Specifies the VAT registration number of the company successor in connection with corporate restructuring.';
                }
                field("Posting Description"; Rec."Posting Description")
                {
                    ApplicationArea = Basic, Suite;
                    Editable = true;
                }
                field("Dispute Status"; Rec."Dispute Status")
                {
                    ApplicationArea = Basic, Suite;
                    ToolTip = 'Specifies if there is an ongoing dispute for this document.';
                }
            }
            group(Shipping)
            {
                Caption = 'Shipping';
                field("Ship-to Code"; Rec."Ship-to Code")
                {
                    ApplicationArea = Basic, Suite;
                    Caption = 'Ship-to Address Code';
                    Editable = true;
                }
            }
        }
    }

    actions
    {
    }

    trigger OnOpenPage()
    var
        SIIManagement: Codeunit "SII Management";
#if not CLEAN30
        VendorBankAccountMgt: Codeunit "Vendor Bank Account Mgt.";
#endif
    begin
        xPurchInvHeader := Rec;
        SIIManagement.CombineOperationDescription(Rec."Operation Description", Rec."Operation Description 2", OperationDescription);
        GLSetup.Get();
        IsPaymentMethodCodeVisible := not GLSetup."Hide Payment Method Code";
#if not CLEAN30
        VendorBankAccFeatureEnabled := VendorBankAccountMgt.IsInvoiceSpecificVendorBankAccountEnabled();
#endif
    end;

    trigger OnQueryClosePage(CloseAction: Action): Boolean
    var
        PurchInvHeaderEdit: Codeunit "Purch. Inv. Header - Edit";
    begin
        if CloseAction = ACTION::LookupOK then
            if RecordChanged() then begin
                PurchInvHeaderEdit.SetOriginalVendorBankAccount(xPurchInvHeader."Vendor Bank Account Code");
                PurchInvHeaderEdit.Run(Rec);
            end;
    end;

    var
        xPurchInvHeader: Record "Purch. Inv. Header";
        GLSetup: Record "General Ledger Setup";
        OperationDescription: Text[500];
        IsPaymentMethodCodeVisible: Boolean;
#if not CLEAN30
        VendorBankAccFeatureEnabled: Boolean;
#endif

    local procedure RecordChanged() IsChanged: Boolean
    begin
        IsChanged :=
          (Rec."Payment Reference" <> xPurchInvHeader."Payment Reference") or
          (Rec."Payment Method Code" <> xPurchInvHeader."Payment Method Code") or
          (Rec."Vendor Bank Account Code" <> xPurchInvHeader."Vendor Bank Account Code") or
          (Rec."Creditor No." <> xPurchInvHeader."Creditor No.") or
          (Rec."Ship-to Code" <> xPurchInvHeader."Ship-to Code") or
          (Rec."Operation Description" <> xPurchInvHeader."Operation Description") or
          (Rec."Operation Description 2" <> xPurchInvHeader."Operation Description 2") or
          (Rec."Special Scheme Code" <> xPurchInvHeader."Special Scheme Code") or
          (Rec."Invoice Type" <> xPurchInvHeader."Invoice Type") or
          (Rec."ID Type" <> xPurchInvHeader."ID Type") or
          (Rec."Succeeded Company Name" <> xPurchInvHeader."Succeeded Company Name") or
          (Rec."Succeeded VAT Registration No." <> xPurchInvHeader."Succeeded VAT Registration No.") or
          (Rec."Posting Description" <> xPurchInvHeader."Posting Description") or
          (Rec."Dispute Status" <> xPurchInvHeader."Dispute Status");

        OnAfterRecordChanged(Rec, xRec, IsChanged, xPurchInvHeader);
    end;

    procedure SetRec(PurchInvHeader: Record "Purch. Inv. Header")
    begin
        Rec := PurchInvHeader;
        Rec.Insert();
    end;

    [IntegrationEvent(false, false)]
    local procedure OnAfterRecordChanged(var PurchInvHeader: Record "Purch. Inv. Header"; xPurchInvHeader: Record "Purch. Inv. Header"; var IsChanged: Boolean; xPurchInvHeaderGlobal: Record "Purch. Inv. Header")
    begin
    end;
}

