// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Purchases.DeliveryReminders;

using Microsoft.Purchases.Vendor;
using System.Telemetry;

page 11800 "Purch. Deliv. Reminder"
{
    Caption = 'Delivery Reminder';
    PageType = Document;
    SourceTable = "Purch. Deliv. Rem. Header";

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
                    ToolTip = 'Specifies the number of the delivery reminder header you are setting up.';

                    trigger OnAssistEdit()
                    begin
                        if Rec.AssistEdit(xRec) then
                            CurrPage.Update();
                    end;
                }
                field("Vendor No."; Rec."Vendor No.")
                {
                    ApplicationArea = Basic, Suite;
                    Importance = Promoted;
                    ToolTip = 'Specifies the number of the vendor who you want to post a delivery reminder for.';
                }
                field(Name; Rec.Name)
                {
                    ApplicationArea = Basic, Suite;
                    ToolTip = 'Specifies the name of the vendor who the delivery reminder is for.';
                }
                field(Address; Rec.Address)
                {
                    ApplicationArea = Basic, Suite;
                    ToolTip = 'Specifies the address of the vendor.';
                }
                field("Address 2"; Rec."Address 2")
                {
                    ApplicationArea = Basic, Suite;
                    ToolTip = 'Specifies another line of the address.';
                }
                field("Post Code"; Rec."Post Code")
                {
                    ApplicationArea = Basic, Suite;
                    Caption = 'Post Code/City';
                    ToolTip = 'Specifies the postal code of the address.';
                }
                field(City; Rec.City)
                {
                    ApplicationArea = Basic, Suite;
                    ToolTip = 'Specifies the city name of the address.';
                }
                field(Contact; Rec.Contact)
                {
                    ApplicationArea = Basic, Suite;
                    ToolTip = 'Specifies the name of your regular contact when you communicate with the vendor.';
                }
                field("Posting Date"; Rec."Posting Date")
                {
                    ApplicationArea = Basic, Suite;
                    ToolTip = 'Specifies the date when the deliver reminder should be issued.';
                }
                field("Document Date"; Rec."Document Date")
                {
                    ApplicationArea = Basic, Suite;
                    Importance = Promoted;
                    ToolTip = 'Specifies the date when you created the delivery reminder.';
                }
                field("Reminder Level"; Rec."Reminder Level")
                {
                    ApplicationArea = Basic, Suite;
                    Importance = Promoted;
                    ToolTip = 'Specifies the delivery reminder''s level.';
                }
                field("Reminder Terms Code"; Rec."Reminder Terms Code")
                {
                    ApplicationArea = Basic, Suite;
                    ToolTip = 'Specifies the vendor''s delivery reminder terms code.';
                }
                field("Due Date"; Rec."Due Date")
                {
                    ApplicationArea = Basic, Suite;
                    ToolTip = 'Specifies when the delivery reminder is due.';
                }
            }
            part(DeliveryReminderLines; "Purch. Deliv. Rem. Sub.")
            {
                ApplicationArea = Basic, Suite;
                SubPageLink = "Document No." = field("No.");
            }
        }
    }

    actions
    {
        area(navigation)
        {
            group("&Reminder")
            {
                Caption = '&Reminder';
                Image = Reminder;
                action("V&endor")
                {
                    ApplicationArea = Basic, Suite;
                    Caption = 'V&endor';
                    Image = Vendor;
                    RunObject = Page "Vendor List";
                    RunPageLink = "No." = field("Vendor No.");
                    ToolTip = 'View detailed information for the vendor.';
                }
                action("Co&mment")
                {
                    ApplicationArea = Basic, Suite;
                    Caption = 'Co&mment';
                    Image = ViewComments;
                    RunObject = Page "Purch. Del. Rem. Comment Line";
                    RunPageLink = "No." = field("No.");
                    RunPageView = sorting("Document Type", "No.", "Line No.")
                                  where("Document Type" = const("Delivery Reminder"));
                    ToolTip = 'View or add comments for the record.';
                }
            }
            action("Delivery Reminder")
            {
                ApplicationArea = Basic, Suite;
                Caption = 'Create delivery reminder';
                Image = ReceiptReminder;
                RunObject = Page "Purch. Deliv. Reminder";
                RunPageMode = Create;
                ToolTip = 'Create a reminder to a vendor about late delivery.';
            }
        }
        area(processing)
        {
            group("F&unctions")
            {
                Caption = 'F&unctions';
                Image = "Action";
                action(CreateDeliveryReminder)
                {
                    ApplicationArea = Basic, Suite;
                    Caption = '&Create delivery reminder';
                    Ellipsis = true;
                    Image = CreateReminders;
                    ToolTip = 'Create a reminder to a vendor about late delivery.';

                    trigger OnAction()
                    begin
                        REPORT.RunModal(REPORT::"Create Purch. Deliv. Rem.");
                    end;
                }
                action(SuggestReminderLines)
                {
                    ApplicationArea = Basic, Suite;
                    Caption = 'Suggest reminder lines';
                    Image = SuggestReminderLines;
                    ToolTip = 'Create reminder lines in existing reminders for any late deliveries based on information in the Delivery Reminder window.';

                    trigger OnAction()
                    begin
                        DeliveryReminderHeader := Rec;
                        CreateDeliveryReminderMgt.SuggestLines(DeliveryReminderHeader);
                    end;
                }
                action("Update Reminder Text")
                {
                    ApplicationArea = Basic, Suite;
                    Caption = 'Update reminder text';
                    Image = RefreshText;
                    ToolTip = 'Replace the beginning and ending text that has been defined for the related reminder level with those from a different level.';

                    trigger OnAction()
                    begin
                        DeliveryReminderHeader := Rec;
                        CreateDeliveryReminderMgt.UpdateLines(DeliveryReminderHeader);
                    end;
                }
            }
            group("&Issuing")
            {
                Caption = '&Issuing';
                Image = Add;
                action("Test Report")
                {
                    ApplicationArea = Basic, Suite;
                    Caption = 'Test Report';
                    Ellipsis = true;
                    Image = TestReport;
                    ToolTip = 'View a test report so that you can find and correct any errors before you perform the actual posting of the journal or document.';

                    trigger OnAction()
                    begin
                        PrintDocumentProfessional.PrintDeliveryReminder(Rec);
                    end;
                }
                action(Issue)
                {
                    ApplicationArea = Basic, Suite;
                    Caption = 'Issue';
                    Ellipsis = true;
                    Image = ReleaseDoc;
                    ShortCutKey = 'F9';
                    ToolTip = 'Post the specified reminder entries according to your specifications in the Delivery Reminder Terms window.';

                    trigger OnAction()
                    var
                        FeatureTelemetry: Codeunit "Feature Telemetry";
                    begin
                        DeliveryReminderHeader := Rec;
                        DeliveryReminderHeader.SetRecFilter();
                        REPORT.RunModal(REPORT::"Issue Purch. Deliv. Rem.", true, true, DeliveryReminderHeader);
                        if not DeliveryReminderHeader.Get(Rec."No.") then begin
                            FeatureTelemetry.LogUptake('0001Q0S', DeliverTok, Enum::"Feature Uptake Status"::"Used");
                            FeatureTelemetry.LogUsage('0001Q0T', DeliverTok, 'DACH delivery reminder set up');
                        end;
                    end;
                }
            }
        }
        area(Promoted)
        {
            group(Category_Home)
            {
                Caption = 'Home';

                actionref("Delivery Reminder_Promoted"; "Delivery Reminder")
                {
                }
            }
            group(Category_Process)
            {
                Caption = 'Process';

                actionref(CreateDeliveryReminder_Promoted; CreateDeliveryReminder)
                {
                }
                actionref("Update Reminder Text_Promoted"; "Update Reminder Text")
                {
                }
                actionref(Issue_Promoted; Issue)
                {
                }
            }
        }
    }

    var
        DeliveryReminderHeader: Record "Purch. Deliv. Rem. Header";
        DeliveryRemindersMgt: Codeunit "Delivery Reminders Mgt.";
        CreateDeliveryReminderMgt: Codeunit "Create Purch. Deliv. Rem.";
        PrintDocumentProfessional: Codeunit "DR Print Document";
        // Keep the legacy feature name for telemetry continuity.
        DeliverTok: Label 'DACH Delivery Reminder', Locked = true;

    trigger OnOpenPage()
    begin
        DeliveryRemindersMgt.CheckEnabled();
        DeliveryRemindersMgt.LogSetupUptake();
    end;
}

