// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Bank.Payment;

using Microsoft.Bank.BankAccount;
using Microsoft.Purchases.Payables;
using Microsoft.Purchases.Vendor;

report 13527 "Suggest Bank Payments FI"
{
    Caption = 'Suggest Bank Payments';
    ProcessingOnly = true;

    dataset
    {
        dataitem(Vendor; Vendor)
        {
            DataItemTableView = sorting("No.") where(Blocked = filter(= " "));
            RequestFilterFields = "No.", "Payment Method Code";

            trigger OnAfterGetRecord()
            begin
                if StopPayments then
                    CurrReport.Break();
                Window.Update(1, "No.");
                GetVendLedgEntries(true, false);
                GetVendLedgEntries(false, false);
                CheckAmounts(false);
            end;

            trigger OnPostDataItem()
            begin
                if UseVendorPriority and not StopPayments then begin
                    Reset();
                    CopyFilters(Vend2);
                    SetCurrentKey(Priority);
                    SetRange(Priority, 0);
                    if FindSet() then
                        repeat
                            Window.Update(1, "No.");
                            GetVendLedgEntries(true, false);
                            GetVendLedgEntries(false, false);
                            CheckAmounts(false);
                        until (Next() = 0) or StopPayments;
                end;
                Window.Close();

                if UsePaymentDisc and not StopPayments then begin
                    Reset();
                    CopyFilters(Vend2);
                    if FindSet() then begin
                        Window.Open(Text1090005Lbl);
                        repeat
                            Window.Update(1, "No.");
                            TempPayableVendLedgEntry.SetRange("Vendor No.", "No.");
                            GetVendLedgEntries(true, true);
                            GetVendLedgEntries(false, true);
                            CheckAmounts(true);
                        until (Next() = 0) or StopPayments;
                        Window.Close();
                    end;
                end;

                RefPmtLines.LockTable();

                Window.Open(Text1090006Lbl);

                TempPayableVendLedgEntry.Reset();
                TempPayableVendLedgEntry.SetFilter(Priority, '>0');
                MakeRefPmtLines();
                TempPayableVendLedgEntry.Reset();
                TempPayableVendLedgEntry.SetRange(Priority, 0);
                MakeRefPmtLines();
                TempPayableVendLedgEntry.Reset();
                TempPayableVendLedgEntry.DeleteAll();

                Window.Close();
            end;

            trigger OnPreDataItem()
            begin
                if LastDueDateToPayReq = 0D then
                    Error(Text1090000Lbl);

                if UsePaymentDisc and (LastDueDateToPayReq < WorkDate()) then
                    if not
                       Confirm(
                         Text1090001Lbl +
                         Text1090002Lbl, false,
                         WorkDate())
                    then
                        Error(Text1090003Lbl);

                Vend2.CopyFilters(Vendor);

                OriginalAmtAvailable := AvailableAmount;
                if AvailableAmount > 0 then begin
                    SetCurrentKey(Priority);
                    SetFilter(Priority, '>0');
                    UseVendorPriority := true;
                end;
                Window.Open(Text1090004Lbl);
            end;
        }
    }

    requestpage
    {

        layout
        {
            area(content)
            {
                group(Options)
                {
                    Caption = 'Options';
                    field(LastPaymentDate; LastDueDateToPayReq)
                    {
                        ApplicationArea = Basic, Suite;
                        Caption = 'Last Payment Date';
                        ToolTip = 'Specifies the latest payment date that can appear on the vendor ledger entries to be included in the batch job. Only entries that have a due date or a payment discount date before or on this date will be included.';
                    }
                    field("Find Payment Discounts"; UsePaymentDisc)
                    {
                        ApplicationArea = Basic, Suite;
                        Caption = 'Find Payment Discounts';
                        MultiLine = true;
                        ToolTip = 'Specifies whether the batch job includes vendor ledger entries for which you can receive a payment discount.';
                    }
                    field(UsePmtDiscTolerance; UsePaymentDiscountTolerance)
                    {
                        ApplicationArea = Basic, Suite;
                        Caption = 'Find Payment Discount Tolerance';
                        ToolTip = 'Specifies if the batch job includes vendor ledger entries for which you can receive a payment discount tolerance.';
                    }
                    field(UsePriority; UseVendorPriority)
                    {
                        ApplicationArea = Basic, Suite;
                        Caption = 'Use Vendor Priority';
                        ToolTip = 'Specifies if the Priority field on the vendor cards will determine in which order vendor entries are suggested for payment by the batch job. The batch job always prioritizes vendors for payment suggestions if you specify an available amount in the Available Amount (LCY) field.';

                        trigger OnValidate()
                        begin
                            if not UseVendorPriority and (AvailableAmount <> 0) then
                                Error(Text1090008Lbl);
                        end;
                    }
                    field(AmountAvailable; AvailableAmount)
                    {
                        ApplicationArea = Basic, Suite;
                        AutoFormatType = 1;
                        AutoFormatExpression = '';
                        Caption = 'Available Amount (LCY)';
                        ToolTip = 'Specifies a maximum amount available in local currency for payments. ';

                        trigger OnValidate()
                        begin
                            AmountAvailableOnAfterValidate();
                        end;
                    }
                    field("Payment Account"; SelectedAccount)
                    {
                        ApplicationArea = Basic, Suite;
                        Caption = 'Payment Account';
                        TableRelation = "Bank Account"."No." where("Country/Region Code" = filter('' | 'FI'));
                        ToolTip = 'Specifies the bank account that will be used for payments in the batch job. All payments in the batch job must use the same currency code as the selected payment account.';
                    }
                }
            }
        }

        actions
        {
        }
    }

    labels
    {
    }

    var
        RefPmtLines: Record "Ref. Payment - Exported FI";
        Vend2: Record Vendor;
        VendLedgEntry: Record "Vendor Ledger Entry";
        TempPayableVendLedgEntry: Record "Payable Vendor Ledger Entry" temporary;
        PurchRefLines: Record "Ref. Payment - Exported FI";
        Window: Dialog;
        UsePaymentDisc: Boolean;
        UsePaymentDiscountTolerance: Boolean;
        LastDueDateToPayReq: Date;
        AvailableAmount: Decimal;
        OriginalAmtAvailable: Decimal;
        UseVendorPriority: Boolean;
        StopPayments: Boolean;
        SelectedAccount: Code[20];
        NextEntryNo: Integer;
        Text1090000Lbl: Label 'Please enter the last payment date';
        Text1090001Lbl: Label 'Payment date is earlier than %1.\\', Comment = '%1 = work date';
        Text1090002Lbl: Label 'Do you wish to continue?';
        Text1090003Lbl: Label 'Export job canceled';
        Text1090004Lbl: Label 'Processing vendors     #1##########', Comment = '#1 = vendor number';
        Text1090005Lbl: Label 'Processing vendors payment discounts #1##########', Comment = '#1 = vendor number';
        Text1090006Lbl: Label 'Inserting lines into Ref Payment table #1##########', Comment = '#1 = vendor number';
        Text1090008Lbl: Label 'Use vendor priority function has to be in use when the value of Amount available field is not 0.';

    [Scope('OnPrem')]
    procedure SetRefkPmtLine(NewRefPmtLine: Record "Ref. Payment - Exported FI")
    begin
        RefPmtLines := NewRefPmtLine;
    end;

    [Scope('OnPrem')]
    procedure InitializeRequest(LastPmtDate: Date; FindPmtDisc: Boolean; NewAvailableAmount: Decimal)
    begin
        LastDueDateToPayReq := LastPmtDate;
        UsePaymentDisc := FindPmtDisc;
        AvailableAmount := NewAvailableAmount;
    end;

    [Scope('OnPrem')]
    procedure GetVendLedgEntries(Positive: Boolean; Future: Boolean)
    begin
        VendLedgEntry.Reset();
        VendLedgEntry.SetCurrentKey("Vendor No.", Open, Positive, "Due Date");
        VendLedgEntry.SetRange("Vendor No.", Vendor."No.");
        VendLedgEntry.SetFilter("Document Type", '%1|%2',
          VendLedgEntry."Document Type"::Invoice,
          VendLedgEntry."Document Type"::"Credit Memo");
        VendLedgEntry.SetRange(Open, true);
        VendLedgEntry.SetRange(Positive, Positive);
        VendLedgEntry.SetRange("On Hold", '<>''');

        if Future then begin
            VendLedgEntry.SetRange("Due Date", LastDueDateToPayReq + 1, 99991231D);
            VendLedgEntry.SetRange("Pmt. Discount Date", WorkDate(), LastDueDateToPayReq);
            VendLedgEntry.SetFilter("Original Pmt. Disc. Possible", '<0');
        end else
            VendLedgEntry.SetRange("Due Date", 0D, LastDueDateToPayReq);
        VendLedgEntry.SetRange("On Hold", '');
        VendLedgEntry.SetFilter("Currency Code", Vendor.GetFilter("Currency Filter"));
        VendLedgEntry.SetAutoCalcFields("Amount (LCY)");
        if VendLedgEntry.FindSet() then
            repeat
                SaveAmount();
            until VendLedgEntry.Next() = 0;
    end;

    local procedure SaveAmount()
    begin
        if UseVendorPriority then
            TempPayableVendLedgEntry.Priority := Vendor.Priority
        else
            TempPayableVendLedgEntry.Priority := 0;
        TempPayableVendLedgEntry."Vendor No." := VendLedgEntry."Vendor No.";
        TempPayableVendLedgEntry."Entry No." := NextEntryNo;
        TempPayableVendLedgEntry."Vendor Ledg. Entry No." := VendLedgEntry."Entry No.";
        TempPayableVendLedgEntry.Amount := -VendLedgEntry.Amount;
        TempPayableVendLedgEntry."Amount (LCY)" := -VendLedgEntry."Amount (LCY)";
        TempPayableVendLedgEntry.Positive := (TempPayableVendLedgEntry.Amount > 0);
        TempPayableVendLedgEntry.Future := (VendLedgEntry."Due Date" > LastDueDateToPayReq);
        TempPayableVendLedgEntry."Currency Code" := VendLedgEntry."Currency Code";
        TempPayableVendLedgEntry.Insert();
        NextEntryNo := NextEntryNo + 1;
    end;

    [Scope('OnPrem')]
    procedure CheckAmounts(Future: Boolean)
    var
        CurrencyBalance: Decimal;
        PrevCurrency: Code[10];
    begin
        CurrencyBalance := 0;
        TempPayableVendLedgEntry.SetRange("Vendor No.", Vendor."No.");
        TempPayableVendLedgEntry.SetRange(Future, Future);
        if TempPayableVendLedgEntry.FindSet() then begin
            PrevCurrency := TempPayableVendLedgEntry."Currency Code";
            repeat
                if TempPayableVendLedgEntry."Currency Code" <> PrevCurrency then begin
                    if CurrencyBalance < 0 then begin
                        TempPayableVendLedgEntry.SetRange("Currency Code", PrevCurrency);
                        TempPayableVendLedgEntry.DeleteAll();
                        TempPayableVendLedgEntry.SetRange("Currency Code");
                    end else
                        AvailableAmount := AvailableAmount - CurrencyBalance;
                    CurrencyBalance := 0;
                    PrevCurrency := TempPayableVendLedgEntry."Currency Code";
                end;
                if (OriginalAmtAvailable = 0) or
                   (AvailableAmount >= CurrencyBalance + TempPayableVendLedgEntry."Amount (LCY)")
                then
                    CurrencyBalance := CurrencyBalance + TempPayableVendLedgEntry."Amount (LCY)"
                else
                    TempPayableVendLedgEntry.Delete();
            until TempPayableVendLedgEntry.Next() = 0;
            if CurrencyBalance < 0 then begin
                TempPayableVendLedgEntry.SetRange("Currency Code", PrevCurrency);
                TempPayableVendLedgEntry.DeleteAll();
                TempPayableVendLedgEntry.SetRange("Currency Code");
            end else
                if OriginalAmtAvailable > 0 then
                    AvailableAmount := AvailableAmount - CurrencyBalance;
            if (OriginalAmtAvailable > 0) and (AvailableAmount <= 0) then
                StopPayments := true;
        end;
        TempPayableVendLedgEntry.Reset();
    end;

    local procedure MakeRefPmtLines()
    begin
        PurchRefLines.Reset();
        NextEntryNo := PurchRefLines.GetLastEntryNo() + 1;

        if TempPayableVendLedgEntry.FindSet() then
            repeat
                RefPmtLines."No." := NextEntryNo;
                RefPmtLines.SetUsePaymentDisc(UsePaymentDisc);
                RefPmtLines.SetUsePaymentDiscTolerance(UsePaymentDiscountTolerance);
                RefPmtLines."Payment Account" := SelectedAccount;
                RefPmtLines."Vendor No." := TempPayableVendLedgEntry."Vendor No.";
                RefPmtLines."Entry No." := TempPayableVendLedgEntry."Vendor Ledg. Entry No.";
                if not RefPmtLines.ExistsNotTransferred() then begin
                    RefPmtLines.Validate("Entry No.", TempPayableVendLedgEntry."Vendor Ledg. Entry No.");
                    if RefPmtLines."Entry No." <> 0 then begin
                        RefPmtLines.Insert();
                        NextEntryNo := NextEntryNo + 1;
                    end;
                end;
            until TempPayableVendLedgEntry.Next() = 0;
    end;

    local procedure AmountAvailableOnAfterValidate()
    begin
        if AvailableAmount <> 0 then
            UseVendorPriority := true;
    end;

    trigger OnPreReport()
    begin
#if not CLEAN30
        BankingFeature.EnsureEnabled();
#endif
    end;

#if not CLEAN30
    var
        BankingFeature: Codeunit "Banking Payments Feature FI";
#endif
}
