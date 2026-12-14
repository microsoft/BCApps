// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Purchases.DeliveryReminders;

using Microsoft.Finance.GeneralLedger.Setup;
using Microsoft.Purchases.Vendor;
using System.Security.User;
using System.Utilities;

report 11800 "Purch. Deliv. Rem. - Test"
{
    DefaultLayout = RDLC;
    RDLCLayout = './src/DeliveryReminderTest.rdlc';
    ApplicationArea = DeliveryReminders;
    Caption = 'Delivery Reminder - Test';
    UsageCategory = ReportsAndAnalysis;

    dataset
    {
        dataitem("Delivery Reminder Header"; "Purch. Deliv. Rem. Header")
        {
            DataItemTableView = sorting("No.");
            RequestFilterFields = "No.";
            RequestFilterHeading = 'Delivery Reminder';
            column(Delivery_Reminder_Header_No_; "No.")
            {
            }
            dataitem(PageCounter; "Integer")
            {
                DataItemTableView = sorting(Number) where(Number = const(1));
                column(TODAY; Today)
                {
                }
                column(COMPANYNAME; COMPANYPROPERTY.DisplayName())
                {
                }
                column(USERID; UserId)
                {
                }
                column(Text1140006___ReminderHeaderFilter; ReminderFilterLbl + ReminderHeaderFilter)
                {
                }
                column(ReminderHeaderFilter; ReminderHeaderFilter)
                {
                }
                column(Delivery_Reminder_Header___No___________Vend_Name; "Delivery Reminder Header"."No." + ' ' + Vend.Name)
                {
                }
                column(VendAddr_8_; VendAddr[8])
                {
                }
                column(VendAddr_7_; VendAddr[7])
                {
                }
                column(VendAddr_6_; VendAddr[6])
                {
                }
                column(VendAddr_5_; VendAddr[5])
                {
                }
                column(VendAddr_4_; VendAddr[4])
                {
                }
                column(VendAddr_3_; VendAddr[3])
                {
                }
                column(VendAddr_2_; VendAddr[2])
                {
                }
                column(VendAddr_1_; VendAddr[1])
                {
                }
                column(Delivery_Reminder_Header___Reminder_Terms_Code_; "Delivery Reminder Header"."Reminder Terms Code")
                {
                }
                column(Delivery_Reminder_Header___Reminder_Level_; "Delivery Reminder Header"."Reminder Level")
                {
                }
                column(Delivery_Reminder_Header___Document_Date_; Format("Delivery Reminder Header"."Document Date"))
                {
                }
                column(Delivery_Reminder_Header___Posting_Date_; Format("Delivery Reminder Header"."Posting Date"))
                {
                }
                column(Delivery_Reminder_Header___Your_Reference_; "Delivery Reminder Header"."Your Reference")
                {
                }
                column(Delivery_Reminder_Header___Vendor_No__; "Delivery Reminder Header"."Vendor No.")
                {
                }
                column(ReferenceText; ReferenceText)
                {
                }
                column(PageCounter_Number; Number)
                {
                }
                column(Delivery_Reminder___TestCaption; Delivery_Reminder___TestCaptionLbl)
                {
                }
                column(CurrReport_PAGENOCaption; CurrReport_PAGENOCaptionLbl)
                {
                }
                column(Delivery_Reminder_Header___Reminder_Terms_Code_Caption; "Delivery Reminder Header".FieldCaption("Reminder Terms Code"))
                {
                }
                column(Delivery_Reminder_Header___Reminder_Level_Caption; "Delivery Reminder Header".FieldCaption("Reminder Level"))
                {
                }
                column(Delivery_Reminder_Header___Document_Date_Caption; Delivery_Reminder_Header___Document_Date_CaptionLbl)
                {
                }
                column(Delivery_Reminder_Header___Posting_Date_Caption; Delivery_Reminder_Header___Posting_Date_CaptionLbl)
                {
                }
                column(Delivery_Reminder_Header___Vendor_No__Caption; "Delivery Reminder Header".FieldCaption("Vendor No."))
                {
                }
                dataitem(HeaderErrorCounter; "Integer")
                {
                    DataItemTableView = sorting(Number);
                    column(ErrorText_Number_; ErrorText[Number])
                    {
                    }
                    column(HeaderErrorCounter_Number; Number)
                    {
                    }
                    column(ErrorText_Number_Caption; ErrorText_Number_CaptionLbl)
                    {
                    }

                    trigger OnPostDataItem()
                    begin
                        ErrorCounter := 0;
                    end;

                    trigger OnPreDataItem()
                    begin
                        SetRange(Number, 1, ErrorCounter);
                    end;
                }
                dataitem("Delivery Reminder Line"; "Purch. Deliv. Rem. Line")
                {
                    DataItemLink = "Document No." = field("No.");
                    DataItemLinkReference = "Delivery Reminder Header";
                    DataItemTableView = sorting("Document No.", "Line No.");
                    column(Delivery_Reminder_Line_Description; Description)
                    {
                    }
                    column(Delivery_Reminder_Line__Expected_Receipt_Date_; Format("Expected Receipt Date"))
                    {
                    }
                    column(Delivery_Reminder_Line__Remaining_Quantity_; "Remaining Quantity")
                    {
                    }
                    column(Delivery_Reminder_Line_Quantity; Quantity)
                    {
                    }
                    column(Delivery_Reminder_Line__Order_No__; "Order No.")
                    {
                    }
                    column(Delivery_Reminder_Line_Description_Control38; Description)
                    {
                    }
                    column(Delivery_Reminder_Line__No__; "No.")
                    {
                    }
                    column(StartLineNo; StartLineNo)
                    {
                    }
                    column(TypeInt; TypeInt)
                    {
                    }
                    column(Delivery_Reminder_Line_Description_Control98; Description)
                    {
                    }
                    column(Delivery_Reminder_Line_Document_No_; "Document No.")
                    {
                    }
                    column(Delivery_Reminder_Line_Line_No_; "Line No.")
                    {
                    }
                    column(Delivery_Reminder_Line__Remaining_Quantity_Caption; Delivery_Reminder_Line__Remaining_Quantity_CaptionLbl)
                    {
                    }
                    column(Delivery_Reminder_Line_QuantityCaption; Delivery_Reminder_Line_QuantityCaptionLbl)
                    {
                    }
                    column(Delivery_Reminder_Line_Description_Control38Caption; FieldCaption(Description))
                    {
                    }
                    column(Delivery_Reminder_Line__Expected_Receipt_Date_Caption; Delivery_Reminder_Line__Expected_Receipt_Date_CaptionLbl)
                    {
                    }
                    column(Delivery_Reminder_Line__Order_No__Caption; FieldCaption("Order No."))
                    {
                    }
                    column(Delivery_Reminder_Line__No__Caption; FieldCaption("No."))
                    {
                    }
                    dataitem(LineErrorCounter; "Integer")
                    {
                        DataItemTableView = sorting(Number);
                        column(ErrorText_Number__Control97; ErrorText[Number])
                        {
                        }
                        column(LineErrorCounter_Number; Number)
                        {
                        }
                        column(ErrorText_Number__Control97Caption; ErrorText_Number__Control97CaptionLbl)
                        {
                        }

                        trigger OnPostDataItem()
                        begin
                            ErrorCounter := 0;
                        end;

                        trigger OnPreDataItem()
                        begin
                            SetRange(Number, 1, ErrorCounter);
                        end;
                    }

                    trigger OnAfterGetRecord()
                    begin
                        TypeInt := Type;
                        if Type = Type::" " then begin
                            if Quantity <> 0 then
                                AddError(StrSubstNo(ZeroQuantityErr, FieldCaption(Quantity)));
                        end else
                            if not ReminderLinesWithPurchaseLine.ContainsKey("Line No.") then
                                AddError(InvalidPurchaseLineErr);
                    end;

                    trigger OnPreDataItem()
                    begin
                        if Find('-') then begin
                            StartLineNo := 0;
                            repeat
                                Continue := Type = Type::" ";
                                StartLineNo := "Line No.";
                            until (Next() = 0) or not Continue;
                        end;
                        if Find('+') then begin
                            EndLineNo := "Line No." + 1;
                            repeat
                                Continue := Type = Type::" ";
                                if Continue or (Description = '') then
                                    EndLineNo := "Line No.";
                            until (Next(-1) = 0) or not Continue;
                        end;
                        SetFilter("Line No.", '<%1', EndLineNo);
                        LoadPurchaseOrderLineReferences("Delivery Reminder Header"."No.", GetFilter("Line No."));
                    end;
                }
                dataitem(DeliveryReminderLine2; "Purch. Deliv. Rem. Line")
                {
                    DataItemLink = "Document No." = field("No.");
                    DataItemLinkReference = "Delivery Reminder Header";
                    DataItemTableView = sorting("Document No.", "Line No.");
                    column(DeliveryReminderLine2_Description; Description)
                    {
                    }
                    column(DeliveryReminderLine2_Document_No_; "Document No.")
                    {
                    }
                    column(DeliveryReminderLine2_Line_No_; "Line No.")
                    {
                    }

                    trigger OnPreDataItem()
                    begin
                        SetFilter("Line No.", '>=%1', EndLineNo);
                    end;
                }
            }

            trigger OnAfterGetRecord()
            begin
                if "Vendor No." = '' then
                    AddError(StrSubstNo(ValueSpecifiedErr, FieldCaption("Vendor No.")))
                else
                    if Vend.Get("Vendor No.") then begin
                        if Vend."Currency Code" <> "Currency Code" then
                            AddError(
                              StrSubstNo(
                                FieldValueErr,
                                FieldCaption("Currency Code"), Vend."Currency Code"));
                    end else
                        AddError(
                          StrSubstNo(
                            RecordNotFoundErr,
                            Vend.TableCaption(), "Vendor No."));

                GLSetup.Get();

                if "Posting Date" = 0D then
                    AddError(StrSubstNo(ValueSpecifiedErr, FieldCaption("Posting Date")))
                else begin
                    if (AllowPostingFrom = 0D) and (AllowPostingTo = 0D) then begin
                        if UserId <> '' then
                            if UserSetup.Get(UserId) then begin
                                AllowPostingFrom := UserSetup."Allow Posting From";
                                AllowPostingTo := UserSetup."Allow Posting To";
                            end;
                        if (AllowPostingFrom = 0D) and (AllowPostingTo = 0D) then begin
                            AllowPostingFrom := GLSetup."Allow Posting From";
                            AllowPostingTo := GLSetup."Allow Posting To";
                        end;
                        if AllowPostingTo = 0D then
                            AllowPostingTo := 99991231D;
                    end;
                    if ("Posting Date" < AllowPostingFrom) or ("Posting Date" > AllowPostingTo) then
                        AddError(
                          StrSubstNo(
                            AllowedPostingRangeErr, FieldCaption("Posting Date")));
                end;
                if "Document Date" = 0D then
                    AddError(StrSubstNo(ValueSpecifiedErr, FieldCaption("Document Date")));

                FormatAdrProfessional.DelifRemindVend(VendAddr, "Delivery Reminder Header");

                if "Your Reference" = '' then
                    ReferenceText := ''
                else
                    ReferenceText := CopyStr(FieldCaption("Your Reference"), 1, MaxStrLen(ReferenceText));
            end;
        }
    }

    requestpage
    {

        layout
        {
        }

        actions
        {
        }
    }

    labels
    {
    }

    trigger OnPreReport()
    begin
        DeliveryRemindersMgt.CheckEnabled();
        ReminderHeaderFilter := CopyStr("Delivery Reminder Header".GetFilters(), 1, MaxStrLen(ReminderHeaderFilter));
    end;

    var
        GLSetup: Record "General Ledger Setup";
        UserSetup: Record "User Setup";
        Vend: Record Vendor;
        DeliveryRemindersMgt: Codeunit "Delivery Reminders Mgt.";
        FormatAdrProfessional: Codeunit "DR Format Address";
        ValueSpecifiedErr: Label '%1 must be specified.', Comment = '%1 = Field caption';
        FieldValueErr: Label '%1 must be %2.', Comment = '%1 = Field caption, %2 = Expected field value';
        RecordNotFoundErr: Label '%1 %2 does not exist.', Comment = '%1 = Table caption, %2 = Record number';
        AllowedPostingRangeErr: Label '%1 is not within your allowed range of posting dates.', Comment = '%1 = Posting date field caption';
        ReminderFilterLbl: Label 'Reminder: ';
        ZeroQuantityErr: Label '%1 has to be 0.', Comment = '%1 = Quantity field caption';
        InvalidPurchaseLineErr: Label 'Delivery Reminder Line has no valid Purch. Order Line';
        VendAddr: array[8] of Text[80];
        ReminderHeaderFilter: Text[250];
        ReferenceText: Text[35];
        ErrorText: array[99] of Text[250];
        AllowPostingFrom: Date;
        AllowPostingTo: Date;
        StartLineNo: Integer;
        EndLineNo: Integer;
        ErrorCounter: Integer;
        Continue: Boolean;
        TypeInt: Integer;
        ReminderLinesWithPurchaseLine: Dictionary of [Integer, Boolean];
        Delivery_Reminder___TestCaptionLbl: Label 'Delivery Reminder - Test';
        CurrReport_PAGENOCaptionLbl: Label 'Page';
        Delivery_Reminder_Header___Document_Date_CaptionLbl: Label 'Document Date';
        Delivery_Reminder_Header___Posting_Date_CaptionLbl: Label 'Posting Date';
        ErrorText_Number_CaptionLbl: Label 'Warning!';
        Delivery_Reminder_Line__Remaining_Quantity_CaptionLbl: Label 'Outstanding Qty.';
        Delivery_Reminder_Line_QuantityCaptionLbl: Label 'Quantity Reminded';
        Delivery_Reminder_Line__Expected_Receipt_Date_CaptionLbl: Label 'Expected Receipt Date';
        ErrorText_Number__Control97CaptionLbl: Label 'Warning!';

    local procedure LoadPurchaseOrderLineReferences(DocumentNo: Code[20]; LineNoFilter: Text)
    var
        ReminderPurchaseLines: Query "DR Reminder Purch. Lines";
    begin
        Clear(ReminderLinesWithPurchaseLine);
        ReminderPurchaseLines.SetRange(DocumentNo, DocumentNo);
        ReminderPurchaseLines.SetFilter(ReminderLineNo, LineNoFilter);
        ReminderPurchaseLines.Open();
        while ReminderPurchaseLines.Read() do
            ReminderLinesWithPurchaseLine.Add(ReminderPurchaseLines.ReminderLineNo, true);
        ReminderPurchaseLines.Close();
    end;

    local procedure AddError(Text: Text)
    begin
        ErrorCounter := ErrorCounter + 1;
        ErrorText[ErrorCounter] := CopyStr(Text, 1, MaxStrLen(ErrorText[ErrorCounter]));
    end;
}

