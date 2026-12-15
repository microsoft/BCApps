// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.ExpenseAgent;

using Microsoft.Finance.Dimension;
using Microsoft.Finance.SpendRequest;

page 7129 "Travel Request Card"
{
    Caption = 'Travel Request';
    PageType = Document;
    ApplicationArea = Basic, Suite;
    SourceTable = "Spend Request";
    SourceTableView = where("Document Type" = filter("Travel Request"));
    Permissions = tabledata "Spend Request" = rimd,
                  tabledata "Spend Request Detail" = rmd,
                  tabledata "Spend Request To G/L Link" = rd;

    AboutTitle = 'About the travel request';
    AboutText = 'A travel request captures the intent to travel, its purpose, expected cost, schedule, and travelers, so it can be reviewed and approved before any expense is incurred.';

    layout
    {
        area(Content)
        {
            group(General)
            {
                Caption = 'General';

                field("No."; Rec."No.")
                {
                    ToolTip = 'Specifies the number of the travel request.';
                    Editable = Rec."No." = '';

                    trigger OnAssistEdit()
                    begin
                        Rec.AssistEditNo();
                    end;
                }
                field("Requested For"; Rec."Requested For")
                {
                    Editable = Rec.Status = Rec.Status::Open;
                }
                field("Requested For Name"; Rec."Requested For Name")
                {
                    Editable = Rec.Status = Rec.Status::Open;
                }
                field(Purpose; Rec.Purpose)
                {
                    MultiLine = true;
                    ToolTip = 'Specifies the purpose of the travel request.';
                    Editable = Rec.Status = Rec.Status::Open;
                }
                field(Status; Rec.Status)
                {
                    Importance = Promoted;
                    ToolTip = 'Specifies the status of the travel request.';
                }
                field(ClosedAt; Rec."Closed At")
                {
                    Importance = Additional;
                    ToolTip = 'Specifies when the travel request was closed.';
                }
                field(ClosedByDoc; Rec."Closed By Document No.")
                {
                    Importance = Additional;
                    ToolTip = 'Specifies the document that closed the travel request.';
                }
                field("Currency Code"; Rec."Currency Code")
                {
                    Importance = Additional;
                    Editable = Rec.Status = Rec.Status::Open;
                    ToolTip = 'Specifies the currency of the travel request.';
                }
                field("Total Expected Amount"; Rec."Total Expected Amount")
                {
                    Importance = Promoted;
                    Editable = Rec.Status = Rec.Status::Open;
                    ToolTip = 'Specifies the total expected amount of the travel request.';
                }
                field("Total Expected Amount (LCY)"; Rec."Total Expected Amount (LCY)")
                {
                    Importance = Additional;
                    ToolTip = 'Specifies the total expected amount of the travel request in local currency.';
                }
                field(TotalSpentAmountLCY; Rec."Total Spent Amount (LCY)")
                {
                    Importance = Additional;
                    ToolTip = 'Specifies the total amount that has been spent against the travel request in local currency.';
                }
                field(RemainingAmountLCY; Rec.GetRemainingAmountLCY())
                {
                    Caption = 'Remaining Amount (LCY)';
                    AutoFormatType = 1;
                    AutoFormatExpression = '';
                    ToolTip = 'Specifies the difference between estimated amount and actually spent amount.';
                    Importance = Additional;
                }
                field("Shortcut Dimension 1 Code"; Rec."Shortcut Dimension 1 Code")
                {
                    Importance = Additional;
                    ToolTip = 'Specifies the code for Shortcut Dimension 1, which is one of two global dimension codes that you set up.';
                    Editable = Rec.Status = Rec.Status::Open;
                }
                field("Shortcut Dimension 2 Code"; Rec."Shortcut Dimension 2 Code")
                {
                    Importance = Additional;
                    ToolTip = 'Specifies the code for Shortcut Dimension 2, which is one of two global dimension codes that you set up.';
                }
            }
            part(Lines; "Travel Request Subform")
            {
                Caption = 'Lines';
                Editable = Rec.Status = Rec.Status::Open;
                SubPageLink = "Spend Request No." = field("No.");
                UpdatePropagation = Both;
            }
            group(Schedule)
            {
                Caption = 'Schedule';

                field("Expected Start Date"; Rec."Expected Start Date")
                {
                    Importance = Promoted;
                    ToolTip = 'Specifies the expected start date of the travel.';
                    Editable = Rec.Status = Rec.Status::Open;
                }
                field("Expected End Date"; Rec."Expected End Date")
                {
                    Importance = Promoted;
                    ToolTip = 'Specifies the expected end date of the travel.';
                    Editable = Rec.Status = Rec.Status::Open;
                }
                // The actual date pair is checked on release, so the dates can be moved in either order.
                field("Actual Start Date and Time"; Rec."Actual Start Date and Time")
                {
                    Importance = Additional;
                    Editable = Rec.Status = Rec.Status::Open;
                    ShowMandatory = Rec."Per Diem Included";

                    trigger OnValidate()
                    begin
                        SetDefaultTimeZones();
                    end;
                }
                field("Actual End Date and Time"; Rec."Actual End Date and Time")
                {
                    Importance = Additional;
                    Editable = Rec.Status = Rec.Status::Open;
                    ShowMandatory = Rec."Per Diem Included";

                    trigger OnValidate()
                    begin
                        SetDefaultTimeZones();
                    end;
                }
                field("Start Time Zone"; ExpenseTripTimeZone.GetTimeZoneDisplayName(Rec."Start Time Zone"))
                {
                    Caption = 'Start Time Zone';
                    ToolTip = 'Specifies the time zone where the travel starts. The per diem days are the local calendar days in this time zone. If blank, UTC is used.';
                    Importance = Additional;

                    trigger OnAssistEdit()
                    begin
                        LookupTimeZone(Rec."Start Time Zone", Rec.FieldNo("Start Time Zone"));
                    end;
                }
                field("End Time Zone"; ExpenseTripTimeZone.GetTimeZoneDisplayName(Rec."End Time Zone"))
                {
                    Caption = 'End Time Zone';
                    ToolTip = 'Specifies the time zone where the travel ends. If blank, the start time zone is used.';
                    Importance = Additional;

                    trigger OnAssistEdit()
                    begin
                        LookupTimeZone(Rec."End Time Zone", Rec.FieldNo("End Time Zone"));
                    end;
                }
            }
            group("Travel Details")
            {
                Caption = 'Travel Details';

                field("Business Justification"; Rec."Business Justification")
                {
                    MultiLine = true;
                    Importance = Additional;
                    Editable = Rec.Status = Rec.Status::Open;
                }
                field("Per Diem Included"; Rec."Per Diem Included")
                {
                    Editable = Rec.Status = Rec.Status::Open;

                    trigger OnValidate()
                    begin
                        CurrPage.Update();
                    end;
                }
#if not CLEAN30
                field("International Travel"; Rec."International Travel")
                {
                    Importance = Additional;
                    Editable = false;
                    Visible = false;
                    ObsoleteReason = 'Replaced by the Expense Location field.';
                    ObsoleteState = Pending;
                    ObsoleteTag = '30.0';
                }
                field("Origin Country"; Rec."Origin Country/Region Code")
                {
                    Editable = false;
                    Visible = false;
                    ObsoleteReason = 'Replaced by the Expense Location field.';
                    ObsoleteState = Pending;
                    ObsoleteTag = '30.0';
                }
                field("Destination Country"; Rec."Dest. Country/Region Code")
                {
                    Editable = false;
                    Visible = false;
                    ObsoleteReason = 'Replaced by the Expense Location field.';
                    ObsoleteState = Pending;
                    ObsoleteTag = '30.0';
                }
#endif
                field(Restrictions; Rec.Restrictions)
                {
                    Importance = Additional;
                    Editable = Rec.Status = Rec.Status::Open;
                }
                field("Travel Policy Acknowledgment"; Rec."Travel Policy Acknowledgment")
                {
                    Editable = Rec.Status = Rec.Status::Open;
                }
                field("Expense Location"; Rec."Expense Location")
                {
                    Editable = (Rec.Status = Rec.Status::Open) and Rec."Per Diem Included";
                    ShowMandatory = Rec."Per Diem Included";
                }
            }
            group(Approval)
            {
                Caption = 'Approval';

                field("Approved by User Name"; Rec."Approved/Rejected by User Name")
                {
                    Importance = Promoted;
                    Editable = false;
                    ToolTip = 'Specifies the name of the user who approved or rejected the travel request.';
                }
                field("Approved At"; Rec."Approved/Rejected At")
                {
                    Importance = Promoted;
                    ToolTip = 'Specifies when the travel request was approved or rejected.';
                }
                group("Approval Comments")
                {
                    Caption = 'Approval Comments';

                    field("Rejection Reason"; Rec."Rejection Reason")
                    {
                        DrillDown = true;
                        Editable = false;
                        Importance = Additional;
                        ToolTip = 'Specifies the reason the travel request was rejected. Drill down to view the full comment.';

                        trigger OnDrillDown()
                        begin
                            if Rec."Rejection Reason" <> '' then
                                Message(Rec."Rejection Reason");
                        end;
                    }
                    field("Submitter Comment"; Rec."Submitter Comment")
                    {
                        DrillDown = true;
                        Editable = false;
                        Importance = Additional;
                        ToolTip = 'Specifies the latest comment from the submitter. Drill down to view the full comment.';

                        trigger OnDrillDown()
                        begin
                            if Rec."Submitter Comment" <> '' then
                                Message(Rec."Submitter Comment");
                        end;
                    }
                }
            }
        }
        area(FactBoxes)
        {
            part(Activity; "Expense Activity Log FactBox")
            {
                ApplicationArea = Basic, Suite;
                Caption = 'History';
                SubPageLink = "Source Table ID" = const(Database::"Spend Request"),
                              "Source Record System ID" = field(SystemId);
                Visible = Rec."No." <> '';
            }
        }
    }
    actions
    {
        area(Processing)
        {
            group(Action21)
            {
                Caption = 'Release';
                Image = ReleaseDoc;

                action(Release)
                {
                    Caption = 'Release';
                    ToolTip = 'Release the travel request when the Expense Agent is disabled.';
                    ApplicationArea = Basic, Suite;
                    Enabled = (Rec.Status <> Rec.Status::Released) and not AgentEnabled;
                    Image = ReleaseDoc;

                    trigger OnAction()
                    var
                        TravelRequestApproval: Codeunit "Travel Request Approval";
                        ReleaseSpendRequest: Codeunit "Release Spend Request";
                    begin
                        TravelRequestApproval.PrepareManualRelease(Rec);
                        ReleaseSpendRequest.PerformManualRelease(Rec);
                    end;
                }
                action(ReOpen)
                {
                    Caption = 'Reopen';
                    ToolTip = 'Set the status field to Open so that it can be edited.';
                    ApplicationArea = Basic, Suite;
                    Enabled = Rec.Status <> Rec.Status::Open;
                    Image = ReOpen;

                    trigger OnAction()
                    var
                        ReleaseSpendRequest: Codeunit "Release Spend Request";
                    begin
                        ReleaseSpendRequest.PerformManualReopen(Rec);
                    end;
                }
                action(Close)
                {
                    Caption = 'Close';
                    ToolTip = 'Set the status field to Closed so it cannot be used anymore.';
                    ApplicationArea = Basic, Suite;
                    Enabled = Rec.Status <> Rec.Status::Closed;
                    Image = CloseDocument;

                    trigger OnAction()
                    var
                        ReleaseSpendRequest: Codeunit "Release Spend Request";
                    begin
                        ReleaseSpendRequest.PerformManualClose(Rec);
                    end;
                }
            }
        }
        area(Navigation)
        {
            action(Dimensions)
            {
                AccessByPermission = TableData Dimension = R;
                ApplicationArea = Dimensions;
                Caption = 'Dimensions';
                Enabled = Rec."No." <> '';
                Image = Dimensions;
                ShortCutKey = 'Alt+D';
                ToolTip = 'View or edit dimensions, such as area, project, or department, that you can assign to expenses to distribute costs and analyze transaction history.';

                trigger OnAction()
                begin
                    Rec.ShowDocDim();
                    CurrPage.SaveRecord();
                end;
            }
            action(Travelers)
            {
                Image = Travel;
                Caption = 'Travelers';
                ToolTip = 'View the travelers associated with this travel request.';
                ApplicationArea = Basic, Suite;
                RunObject = page "Travelers";
                RunPageLink = "Spend Request No." = field("No.");
            }
            action(ExpenseReports)
            {
                Image = Document;
                Caption = 'Expense Reports';
                ToolTip = 'View the unposted expense reports that are linked to this travel request on the report or on any of its lines.';
                ApplicationArea = Basic, Suite;
                Enabled = Rec."No." <> '';

                trigger OnAction()
                var
                    TravelReqLinkedReports: Codeunit "Travel Req. Linked Reports";
                begin
                    TravelReqLinkedReports.ShowExpenseReports(Rec."No.");
                end;
            }
            action(PostedExpenseReports)
            {
                Image = PostedOrder;
                Caption = 'Posted Expense Reports';
                ToolTip = 'View the posted expense reports that are linked to this travel request on the report or on any of its lines. Canceled reports are not included.';
                ApplicationArea = Basic, Suite;
                Enabled = Rec."No." <> '';

                trigger OnAction()
                var
                    TravelReqLinkedReports: Codeunit "Travel Req. Linked Reports";
                begin
                    TravelReqLinkedReports.ShowPostedExpenseReports(Rec."No.");
                end;
            }
        }
        area(Promoted)
        {
            group(Category_Process)
            {
                Caption = 'Process';

                group(Category_Release)
                {
                    Caption = 'Release';
                    ShowAs = SplitButton;

                    actionref(Release_Promoted; Release)
                    {
                    }
                    actionref(Reopen_Promoted; ReOpen)
                    {
                    }
                    actionref(Close_Promoted; Close)
                    {
                    }
                }
            }
            group(Category_TravelRequest)
            {
                Caption = 'Travel Request';

                actionref(Dimensions_Promoted; Dimensions)
                {
                }
                actionref(Travelers_Promoted; Travelers)
                {
                }
                actionref(ExpenseReports_Promoted; ExpenseReports)
                {
                }
                actionref(PostedExpenseReports_Promoted; PostedExpenseReports)
                {
                }
            }
        }
    }

    trigger OnNewRecord(BelowxRec: Boolean)
    begin
        Rec."Document Type" := Rec."Document Type"::"Travel Request";
    end;

    trigger OnAfterGetCurrRecord()
    var
        ExpenseAgentSetup: Record "Expense Agent Setup";
    begin
        ExpenseAgentSetup.GetRecordOnce();
        AgentEnabled := ExpenseAgentSetup."Enable Agent";
    end;

    var
        ExpenseTripTimeZone: Codeunit "Expense Trip Time Zone";
        AgentEnabled: Boolean;

    local procedure SetDefaultTimeZones()
    var
        UserTimeZone: Text[180];
    begin
        // Date-times entered on the page are in the user's time zone, so newly set trip start and end default to it.
        UserTimeZone := ExpenseTripTimeZone.GetCurrentUserTimeZone();
        if UserTimeZone = '' then
            exit;

        if (xRec."Actual Start Date and Time" = 0DT) and (Rec."Actual Start Date and Time" <> 0DT) and (Rec."Start Time Zone" = '') then
            Rec.Validate("Start Time Zone", UserTimeZone);
        if (xRec."Actual End Date and Time" = 0DT) and (Rec."Actual End Date and Time" <> 0DT) and (Rec."End Time Zone" = '') then
            Rec.Validate("End Time Zone", UserTimeZone);
    end;

    local procedure LookupTimeZone(var TimeZoneId: Text[180]; FieldNo: Integer)
    var
        SelectedTimeZoneId: Text[180];
    begin
        if Rec.Status <> Rec.Status::Open then
            exit;
        SelectedTimeZoneId := TimeZoneId;
        if not ExpenseTripTimeZone.LookupTimeZone(SelectedTimeZoneId) then
            exit;
        case FieldNo of
            Rec.FieldNo("Start Time Zone"):
                Rec.Validate("Start Time Zone", SelectedTimeZoneId);
            Rec.FieldNo("End Time Zone"):
                Rec.Validate("End Time Zone", SelectedTimeZoneId);
        end;
        CurrPage.Update();
    end;
}
