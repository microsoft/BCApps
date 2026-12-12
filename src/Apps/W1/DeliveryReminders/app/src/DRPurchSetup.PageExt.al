// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Purchases.DeliveryReminders;

using Microsoft.Purchases.Setup;
using System.Telemetry;

pageextension 11802 DRPurchSetup extends "Purchases & Payables Setup"
{
    layout
    {
        addafter("Check Prepmt. when Posting")
        {
            field("Default Del. Rem. Date DR"; Rec."Default Del. Rem. Date DR")
            {
                ApplicationArea = Basic, Suite;
                Visible = DeliveryRemindersEnabled;
                ToolTip = 'Specifies the date field of the purchase order line corresponding to the creation of delivery reminders.';

                trigger OnValidate()
                var
                    FeatureTelemetry: Codeunit "Feature Telemetry";
                begin
                    FeatureTelemetry.LogUptake('0001Q0Q', DeliverTok, Enum::"Feature Uptake Status"::Discovered);
                end;
            }
        }
        addafter("Price List Nos.")
        {
            field("Delivery Reminder Nos. DR"; Rec."Delivery Reminder Nos. DR")
            {
                ApplicationArea = Basic, Suite;
                Visible = DeliveryRemindersEnabled;
                ToolTip = 'Specifies the number series code used to assign numbers to delivery reminders.';
            }
            field("Issued Del. Reminder Nos. DR"; Rec."Issued Del. Reminder Nos. DR")
            {
                ApplicationArea = Basic, Suite;
                Visible = DeliveryRemindersEnabled;
                ToolTip = 'Specifies the number series code used to assign numbers to delivery reminders when they are issued.';
            }
        }
    }

    var
        DeliveryRemindersMgt: Codeunit "Delivery Reminders Mgt.";
        DeliveryRemindersEnabled: Boolean;
        DeliverTok: Label 'Delivery Reminders', Locked = true;

    trigger OnOpenPage()
    begin
        DeliveryRemindersEnabled := DeliveryRemindersMgt.IsEnabled();
    end;
}
