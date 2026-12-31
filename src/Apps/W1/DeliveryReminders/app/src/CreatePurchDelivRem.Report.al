// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Purchases.DeliveryReminders;

using Microsoft.Purchases.Document;
using Microsoft.Purchases.Vendor;

report 11802 "Create Purch. Deliv. Rem."
{
    Caption = 'Create Delivery Reminder';
    ProcessingOnly = true;

    dataset
    {
        dataitem("Purchase Header"; "Purchase Header")
        {
            DataItemTableView = sorting("Document Type", "Buy-from Vendor No.", "No.") where("Document Type" = const(Order));
            RequestFilterFields = "Buy-from Vendor No.", "No.";
            dataitem("Purchase Line"; "Purchase Line")
            {
                DataItemLink = "Document Type" = field("Document Type"), "Document No." = field("No.");
                DataItemTableView = sorting("Document Type", "Document No.", "Line No.") where("Outstanding Quantity" = filter(<> 0));
                RequestFilterFields = Type, "No.";

                trigger OnAfterGetRecord()
                begin
                    Window.Update(2, "Line No.");

                    VendorChanged := "Purchase Header"."Buy-from Vendor No." <> LastVendorNo;
                    OnAfterGetVendorChanged("Purchase Header", "Purchase Line", VendorChanged);
                    if VendorChanged then
                        Clear(CreateDeliveryReminderMgt);
                    if CreateDeliveryReminderMgt.Remind("Purchase Line", DeliveryReminderTerms, DeliveryReminderLevel, DateOfTheCurrentDay) then begin
                        if VendorChanged then begin
                            if DeliveryReminderHeader."Vendor No." <> '' then begin
                                CreateDeliveryReminderMgt.HeaderReminderLevelRefresh(DeliveryReminderHeader);
                                CreateDeliveryReminderMgt.UpdateLines(DeliveryReminderHeader);
                            end;
                            CreateDeliveryReminderMgt.CreateDelivReminHeader(
                              DeliveryReminderHeader, "Purchase Header", DeliveryReminderTerms, DeliveryReminderLevel, DateOfTheCurrentDay);
                            LastVendorNo := "Purchase Header"."Buy-from Vendor No.";
                            ReminderCounter := ReminderCounter + 1;
                        end;
                        CreateDeliveryReminderMgt.CreateDelivRemindLine(
                          DeliveryReminderHeader, "Purchase Header", "Purchase Line", DeliveryReminderTerms, DeliveryReminderLevel, DateOfTheCurrentDay);
                    end;
                end;

                trigger OnPreDataItem()
                begin
                    AddLoadFields(
                        Type, "No.", Description, "Description 2", "Vendor Item No.", "Unit of Measure",
                        Quantity, "Outstanding Quantity", "Requested Receipt Date", "Promised Receipt Date", "Expected Receipt Date");
                end;
            }

            trigger OnAfterGetRecord()
            begin
                Window.Update(1, "No.");
                if "Buy-from Vendor No." = '' then begin
                    CurrReport.Skip();
                    exit;
                end;
                Vendor.Get("Buy-from Vendor No.");
                if Vendor."Delivery Reminder Terms DR" = '' then begin
                    CurrReport.Skip();
                    exit;
                end;

                DeliveryReminderTerms.Get(Vendor."Delivery Reminder Terms DR");
            end;

            trigger OnPreDataItem()
            begin
                AddLoadFields("Buy-from Vendor No.", "Order Date");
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

    trigger OnPostReport()
    begin
        if DeliveryReminderHeader."Vendor No." <> '' then begin
            CreateDeliveryReminderMgt.HeaderReminderLevelRefresh(DeliveryReminderHeader);
            CreateDeliveryReminderMgt.UpdateLines(DeliveryReminderHeader);
        end;

        Window.Close();

        Message(DelivRemindersCreatedMsg, ReminderCounter);
    end;

    trigger OnPreReport()
    begin
        DeliveryRemindersMgt.CheckEnabled();
        LastVendorNo := '';
        DateOfTheCurrentDay := WorkDate();
        ReminderCounter := 0;

        Window.Open(
          ChangingPurchOrderMsg +
          ChangingLineMsg);
    end;

    var
        DeliveryReminderHeader: Record "Purch. Deliv. Rem. Header";
        DeliveryReminderTerms: Record "Purch. Deliv. Rem. Term";
        DeliveryReminderLevel: Record "Purch. Deliv. Rem. Level";
        Vendor: Record Vendor;
        DeliveryRemindersMgt: Codeunit "Delivery Reminders Mgt.";
        CreateDeliveryReminderMgt: Codeunit "Create Purch. Deliv. Rem.";
        Window: Dialog;
        ReminderCounter: Integer;
        LastVendorNo: Code[20];
        VendorChanged: Boolean;
        DateOfTheCurrentDay: Date;
        ChangingPurchOrderMsg: Label 'Changing Purch. Order   #1#########\', Comment = '#1 = Purchase Order Number';
        ChangingLineMsg: Label 'Changing Line          #2######', Comment = '#2 = Line Number';
        DelivRemindersCreatedMsg: Label '%1 Delivery Reminders had been created.', Comment = '%1 = Number of reminders created';

    [IntegrationEvent(true, false)]
    local procedure OnAfterGetVendorChanged(PurchaseHeader: Record "Purchase Header"; PurchaseLine: Record "Purchase Line"; var VendorChanged: Boolean)
    begin
    end;
}

