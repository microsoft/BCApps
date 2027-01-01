// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Finance.AdvancePayments;

page 31175 "Advance Letter Appl. Edit CZZ"
{
    Caption = 'Advance Letter Application';
    PageType = List;
    SourceTable = "Advance Letter Application CZZ";
    SourceTableTemporary = true;
    UsageCategory = None;
    LinksAllowed = false;

    layout
    {
        area(content)
        {
            repeater(General)
            {
                field("Advance Letter No."; Rec."Advance Letter No.")
                {
                    ApplicationArea = Basic, Suite;
                    ToolTip = 'Specifies advance letter no.';
                    NotBlank = true;

                    trigger OnValidate()
                    begin
                        if Rec."Advance Letter No." = '' then begin
                            xRec.TestField("Used Amount", 0);
                            xRec.TestField("Used Amount (LCY)", 0);
                            exit;
                        end;
                        TempAdvanceLetterApplication.Get(Rec."Advance Letter Type", Rec."Advance Letter No.", Rec."Document Type", Rec."Document No.");
                        CopySelectedAdvance(xRec);
                        Rec.CheckVATRegistrationNoDifference();
                        AssignedAmount := Rec.GetAssignedAmount();
                    end;

                    trigger OnLookup(var Text: Text): Boolean
                    begin
                        OnBeforeOnLookupAdvanceLetterNo(Rec, TempAdvanceLetterApplication);
                        if Page.RunModal(Page::"Advance Letter Application CZZ", TempAdvanceLetterApplication) = Action::LookupOK then begin
                            CopySelectedAdvance(Rec);
                            Rec.CheckVATRegistrationNoDifference();
                            AssignedAmount := Rec.GetAssignedAmount();
                            OnAfterOnLookupAdvanceLetterNo(Rec);
                        end;
                    end;
                }
                field("Posting Date"; Rec."Posting Date")
                {
                    ApplicationArea = Basic, Suite;
                    ToolTip = 'Specifies posting date.';
                }
                field(Amount; AssignedAmount)
                {
                    Caption = 'Amount';
                    ApplicationArea = Basic, Suite;
                    ToolTip = 'Specifies amount.';
                    MinValue = 0;
                    AutoFormatType = 1;
                    AutoFormatExpression = Rec."Currency Code";

                    trigger OnValidate()
                    begin
                        if not TempAdvanceLetterApplication.Get(Rec."Advance Letter Type", Rec."Advance Letter No.", Rec."Document Type", Rec."Document No.") then
                            TempAdvanceLetterApplication.Amount := 0;
                        if AssignedAmount > TempAdvanceLetterApplication.Amount + Rec."Used Amount" then
                            Error(AmountExceededErr, TempAdvanceLetterApplication.Amount + Rec."Used Amount");
                        if AssignedAmount < Rec."Used Amount" then
                            Error(AmountLessThanUsedErr, Rec."Used Amount");
                        Rec.ValidateAssignedAmount(AssignedAmount);
                    end;
                }
                field("Job No."; Rec."Job No.")
                {
                    ApplicationArea = Basic, Suite;
                    Visible = false;
                }
                field("Job Task No."; Rec."Job Task No.")
                {
                    ApplicationArea = Basic, Suite;
                    Visible = false;
                }
            }
        }
        area(FactBoxes)
        {
            part(SalesAdvLetterFactBox; "Sales Adv. Letter FactBox CZZ")
            {
                ApplicationArea = Basic, Suite;
                SubPageLink = "No." = field("Advance Letter No.");
                Visible = Rec."Advance Letter Type" = Rec."Advance Letter Type"::Sales;
            }
            part(PurchAdvLetterFactBox; "Purch. Adv. Letter FactBox CZZ")
            {
                ApplicationArea = Basic, Suite;
                SubPageLink = "No." = field("Advance Letter No.");
                Visible = Rec."Advance Letter Type" = Rec."Advance Letter Type"::Purchase;
            }
        }
    }

    actions
    {
        area(Navigation)
        {
            action(AdvanceCard)
            {
                Caption = 'Advance Letter';
                ToolTip = 'Show advance letter.';
                ApplicationArea = Basic, Suite;
                Image = "Invoicing-Document";

                trigger OnAction()
                var
                    SalesAdvLetterHeaderCZZ: Record "Sales Adv. Letter Header CZZ";
                    PurchAdvLetterHeaderCZZ: Record "Purch. Adv. Letter Header CZZ";
                begin
                    if Rec."Advance Letter No." = '' then
                        exit;
                    case Rec."Advance Letter Type" of
                        Rec."Advance Letter Type"::Sales:
                            begin
                                SalesAdvLetterHeaderCZZ.Get(Rec."Advance Letter No.");
                                Page.Run(Page::"Sales Advance Letter CZZ", SalesAdvLetterHeaderCZZ);
                            end;
                        Rec."Advance Letter Type"::Purchase:
                            begin
                                PurchAdvLetterHeaderCZZ.Get(Rec."Advance Letter No.");
                                Page.Run(Page::"Purch. Advance Letter CZZ", PurchAdvLetterHeaderCZZ);
                            end;
                    end;
                end;
            }
        }
        area(Promoted)
        {
            group(Category_Process)
            {
                Caption = 'Process';

                actionref(AdvanceCard_Promoted; AdvanceCard)
                {
                }
            }
        }
    }

    trigger OnAfterGetRecord()
    begin
        AssignedAmount := Rec.GetAssignedAmount();
    end;

    trigger OnAfterGetCurrRecord()
    begin
        AssignedAmount := Rec.GetAssignedAmount();
    end;

    trigger OnNewRecord(BelowxRec: Boolean)
    begin
        Rec."Advance Letter Type" := AdvLetterType;
    end;

    trigger OnDeleteRecord(): Boolean
    begin
        Rec.TestField("Used Amount", 0);
        Rec.TestField("Used Amount (LCY)", 0);
        exit(true);
    end;

    var
        TempAdvanceLetterApplication: Record "Advance Letter Application CZZ" temporary;
        AdvLetterType: Enum "Advance Letter Type CZZ";
        AssignedAmount: Decimal;
        AmountExceededErr: Label 'Only %1 can be used.', Comment = '%1 = Maximal Amount';
        AmountLessThanUsedErr: Label 'The amount cannot be less than the already used amount of %1.', Comment = '%1 = Used Amount';

    procedure InitializeSales(NewFromAdvLetterUsageDocTypeCZZ: Enum "Adv. Letter Usage Doc.Type CZZ"; NewFromDocumentNo: Code[20]; NewBillToCustomerNo: Code[20]; NewPostingDate: Date; NewCurrencyCode: Code[10])
    begin
        AdvLetterType := AdvLetterType::Sales;
        Rec.GetPossibleSalesAdvance(NewFromAdvLetterUsageDocTypeCZZ, NewFromDocumentNo, NewBillToCustomerNo, NewPostingDate, NewCurrencyCode, TempAdvanceLetterApplication);
        Rec.GetAssignedAdvance(NewFromAdvLetterUsageDocTypeCZZ, NewFromDocumentNo, Rec);
    end;

    procedure InitializePurchase(NewFromAdvLetterUsageDocTypeCZZ: Enum "Adv. Letter Usage Doc.Type CZZ"; NewFromDocumentNo: Code[20]; NewPayToVendorNo: Code[20]; NewPostingDate: Date; NewCurrencyCode: Code[10])
    begin
        AdvLetterType := AdvLetterType::Purchase;
        Rec.GetPossiblePurchAdvance(NewFromAdvLetterUsageDocTypeCZZ, NewFromDocumentNo, NewPayToVendorNo, NewPostingDate, NewCurrencyCode, TempAdvanceLetterApplication);
        Rec.GetAssignedAdvance(NewFromAdvLetterUsageDocTypeCZZ, NewFromDocumentNo, Rec);
    end;

    procedure GetAssignedAdvance(var NewAdvanceLetterApplication: Record "Advance Letter Application CZZ")
    begin
        if Rec.FindSet() then
            repeat
                if Rec.Amount > 0 then begin
                    NewAdvanceLetterApplication := Rec;
                    NewAdvanceLetterApplication.Insert();
                end;
            until Rec.Next() = 0;
    end;

    local procedure CopySelectedAdvance(PreviousAdvanceLetterApplicationCZZ: Record "Advance Letter Application CZZ")
    begin
        if TempAdvanceLetterApplication."Advance Letter No." = PreviousAdvanceLetterApplicationCZZ."Advance Letter No." then begin
            TempAdvanceLetterApplication."Used Amount" := PreviousAdvanceLetterApplicationCZZ."Used Amount";
            TempAdvanceLetterApplication."Used Amount (LCY)" := PreviousAdvanceLetterApplicationCZZ."Used Amount (LCY)";
        end else begin
            PreviousAdvanceLetterApplicationCZZ.TestField("Used Amount", 0);
            PreviousAdvanceLetterApplicationCZZ.TestField("Used Amount (LCY)", 0);
        end;
        Rec.CopyFrom(TempAdvanceLetterApplication);
    end;

    [IntegrationEvent(true, false)]
    local procedure OnBeforeOnLookupAdvanceLetterNo(var AdvanceLetterApplicationCZZ: Record "Advance Letter Application CZZ"; var TempAdvanceLetterApplicationCZZ: Record "Advance Letter Application CZZ" temporary)
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnAfterOnLookupAdvanceLetterNo(var AdvanceLetterApplicationCZZ: Record "Advance Letter Application CZZ")
    begin
    end;
}
