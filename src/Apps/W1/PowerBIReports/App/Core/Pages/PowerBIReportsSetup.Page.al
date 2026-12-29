// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.PowerBIReports;

using Microsoft.Finance.PowerBIReports;
using Microsoft.Foundation.Company;
using Microsoft.Inventory.Analysis;
using System.DateTime;
using System.Environment;
using System.Integration.PowerBI;

page 36951 "PowerBI Reports Setup"
{
    Caption = 'Power BI Reports Setup';
    SourceTable = "PowerBI Reports Setup";
    ApplicationArea = All;
    UsageCategory = Administration;

    layout
    {
        area(Content)
        {
            group(ConnectionDetails)
            {
                Caption = 'Connection Details';

                group(EnvironmentDetails)
                {
                    ShowCaption = false;
                    field(Environment; Text.UpperCase(EnvironmentInformation.GetEnvironmentName()))
                    {
                        ApplicationArea = All;
                        Caption = 'Environment name';
                        ToolTip = 'Specifies the name for the environment  used to connect Business Central to a Power BI semantic model.';
                        Editable = false;
                        MultiLine = false;
                        Style = Favorable;
                    }
                    field(Company; CompanyName)
                    {
                        ApplicationArea = All;
                        Caption = 'Company Name';
                        ToolTip = 'Specifies the name of the company used to connect Business Central to a Power BI semantic model. Note:  this parameter is case sensitive. )';
                        Editable = false;
                        MultiLine = false;
                        Style = Favorable;
                    }
                    field(PowerBIWorkspace; PowerBIWorkspaceName)
                    {
                        ApplicationArea = All;
                        Caption = 'Power BI Workspace';
                        ToolTip = 'Specifies the Power BI workspace that Power BI reports are deployed to. The workspace is configured on the Company Information page.';
                        Editable = false;
                        MultiLine = false;
                        Style = Favorable;

                        trigger OnDrillDown()
                        begin
                            Page.Run(Page::"Company Information");
                        end;
                    }
                }

                field(ViewDeveloperDoc; ViewDeveloperDocLbl)
                {
                    ApplicationArea = All;
                    ShowCaption = false;
                    ToolTip = 'Click here to view the developer documentation.';

                    trigger OnDrillDown()
                    begin
                        Hyperlink(DevDocUrlTxt);
                    end;
                }
            }

            group(DateSetup)
            {
                Caption = 'Date Table Configuration';
                group(CalendarDetails)
                {
                    ShowCaption = false;

                    field("Calendar Range"; Rec."Calendar Range")
                    {
                        ApplicationArea = All;
                        Caption = 'Calendar Type';
                        ToolTip = 'Specifies which type of calendar the year boundaries are applied to during Date table generation in Power BI. Using Weekly, the first and last day of the year might not correspond to a first and last day of a month, respectively.';

                        trigger OnValidate()
                        begin
                            OnUpdateCalendarSelection();
                            CurrPage.Update(true);
                        end;
                    }
                    group(StandardCalendar)
                    {
                        Caption = 'Standard Calendar Configuration';
                        Visible = StandardCalendarVisible;

                        field(FirstDayOfWeek; Rec."First Day Of Week")
                        {
                            ApplicationArea = All;
                            ToolTip = 'Specifies the first day of a week and defines when a week starts in a weekly calendar. US calendars typically use 0 (Sunday), whereas European calendars use 1 (Monday).';
                            Editable = true;
                        }
                        field(IsoCountryHolidays; Rec."ISO Country Holidays")
                        {
                            ApplicationArea = All;
                            ToolTip = 'Specifies which country to use in order to set the holidays in the calendar as non-working days. A standard monthly calendar that begins on January 1 and ends on December 31';
                            Editable = true;
                        }
                    }
                    group(FiscalCalendar)
                    {
                        Caption = 'Fiscal Monthly Calendar Configuration';
                        Visible = FiscalCalendarVisible;
                        field(FCalendarFirstMonth; Rec."First Month of Fiscal Calendar")
                        {
                            ApplicationArea = All;
                            ToolTip = 'Specifies the first month of the Fiscal calendar. If set to 1, the fiscal monthly calendar is identical to the standard calendar.';
                            Editable = true;
                        }
                        field(FirstDayOfWeek_Fiscal; Rec."First Day Of Week")
                        {
                            ApplicationArea = All;
                            ToolTip = 'Specifies the first day of a week. US calendars typically use start on Sunday, whereas European calendars start on Monday.';
                            Editable = true;
                        }
                        field(IsoCountryHolidays_Fiscal; Rec."ISO Country Holidays")
                        {
                            ApplicationArea = All;
                            ToolTip = 'Specifies which country to use in order to set the holidays in the calendar as non-working days. A fiscal monthly calendar where the year starts on the first day of a month that is not January.';
                            Editable = true;
                        }
                    }
                    group(WeekBasedCalendar)
                    {
                        Caption = 'Fiscal Weekly Calendar Configuration';
                        Visible = WeeklyCalendarVisible;
                        field(FCalendarFirstMonth_Weekly; Rec."First Month of Fiscal Calendar")
                        {
                            Caption = 'First Month of Fiscal Weekly Calendar';
                            ApplicationArea = All;
                            ToolTip = 'Specifies the starting period for the Fiscal Weekly calendar.';
                            Editable = true;
                        }
                        field(FirstDayOfWeek_Weekly; Rec."First Day Of Week")
                        {
                            ApplicationArea = All;
                            ToolTip = 'Specifies the first day of a week and defines when a week starts in the Fiscal Weekly calendar. US calendars typically start on Sunday, whereas European calendars start on Monday.';
                            Editable = true;
                        }
                        field(IsoCountryHolidays_Weekly; Rec."ISO Country Holidays")
                        {
                            ApplicationArea = All;
                            ToolTip = 'Specifies which country to use in order to set the holidays in the calendar as non-working days';
                            Editable = true;
                        }
                        field(WeeklyType; Rec."Weekly Type")
                        {
                            ApplicationArea = All;
                            ToolTip = 'Specifies the end of the year definition for the Fiscal Weekly calendar. Last: Last weekday of the month at Fiscal year end. Nearest: Last weekday nearest the end of month.';
                            Editable = true;
                        }
                        field(QuarterWeekType; Rec."Quarter Week Type")
                        {
                            ApplicationArea = All;
                            ToolTip = 'Specifies the number of weeks per period in each quarter. Quarters which always count 13 weeks in the Fiscal Weekly calendar. A fiscal weekly calendar that supports: 4-4-5, 4-5-4, or 5-4-4.';
                            Editable = true;
                        }
                    }
                }
                group(UTCOffset)
                {
                    Caption = 'UTC Offset';
                    field(TimeZone; Rec.GetTimeZoneDisplayName())
                    {
                        ApplicationArea = All;
                        Caption = 'Time Zone';
                        ToolTip = 'Specifies the time zone for Power BI related dates.';

                        trigger OnAssistEdit()
                        begin
                            TimeZoneSelection.LookupTimeZone(Rec."Time Zone");
                        end;
                    }
                }
                group(StartEndDate)
                {
                    Caption = 'Date Table Range';
                    field("Date Table Starting Date"; Rec."Date Table Starting Date")
                    {
                        Caption = 'Starting Date';
                        ApplicationArea = All;
                        ToolTip = 'Specifies the starting date reference for the Power BI Date table. Only the year number of this date is used, not the fiscal year that the date belongs to, so the generated year might not include this date. For example, with a fiscal year that starts in April, a date in October 2026 belongs to the fiscal year from April 2026 to March 2027, but only the year number 2026 is used, so the Date table starts in April 2025. This setting only defines the reporting calendar and does not filter the G/L entries or other transactions loaded into the semantic model. Entries posted before the first date in the Date table are not assigned to a reporting period and can appear in an unlabeled column in reports.';
                        Editable = true;
                    }
                    field("Date Table Ending Date"; Rec."Date Table Ending Date")
                    {
                        Caption = 'Ending Date';
                        ApplicationArea = All;
                        ToolTip = 'Specifies the ending date reference for the Power BI Date table. Only the year number of this date is used, not the fiscal year that the date belongs to, so the generated year might not include this date. For example, with a fiscal year that starts in April, a date in October 2026 belongs to the fiscal year from April 2026 to March 2027, but only the year number 2026 is used, so the Date table ends in March 2026 and October 2026 is not included. This setting only defines the reporting calendar and does not filter the G/L entries or other transactions loaded into the semantic model. Entries posted after the last date in the Date table are not assigned to a reporting period.';
                        Editable = true;
                    }
                }
            }

            group(FinanceReport)
            {
                Caption = 'Finance Report';
                group(FinanceGeneral)
                {
                    ShowCaption = false;
                    field("Finance Report Name"; Format(Rec."Finance Report Name"))
                    {
                        ApplicationArea = All;
                        Caption = 'Power BI Finance App';
                        ToolTip = 'Specifies where you have installed the Power BI Finance App.';

                        trigger OnAssistEdit()
                        begin
                            SetupHelper.EnsureUserAcceptedPowerBITerms();
                            SetupHelper.LookupPowerBIReport(Rec."Finance Report ID", Rec."Finance Report Name");
                        end;
                    }
                }
                group(IncomeStatementFilters)
                {
                    Caption = 'G/L Entry & G/L Budget Entry Filters';
                    field("Finance Start Date"; Rec."Finance Start Date")
                    {
                        Caption = 'Start Date';
                        ApplicationArea = All;
                        ToolTip = 'Specifies the start date for the G/L entries and G/L budget entries that are loaded into the Power BI Finance semantic model. The filter applies to both balance sheet and income statement accounts. Entries posted before this date are excluded, so balance sheet amounts, which are calculated cumulatively, will not include balances from earlier periods. Use this filter only to restrict the amount of data loaded into Power BI.';
                    }
                    field("Finance End Date"; Rec."Finance End Date")
                    {
                        Caption = 'End Date';
                        ApplicationArea = All;
                        ToolTip = 'Specifies the end date for the G/L entries and G/L budget entries that are loaded into the Power BI Finance semantic model. The filter applies to both balance sheet and income statement accounts. Entries posted after this date are excluded. Use this filter only to restrict the amount of data loaded into Power BI.';
                    }
                }
                group(CustomerLedgerFilters)
                {
                    Caption = 'Customer Ledger Entry Filters';

                    field("Cust. Ledger Entry Start Date"; Rec."Cust. Ledger Entry Start Date")
                    {
                        Caption = 'Start Date';
                        ApplicationArea = All;
                        ToolTip = 'Specifies the start date for the Customer Ledger Entries filter (if you want to restrict the amount of data that is loaded to the semantic model in Power BI).';
                    }
                    field("Cust. Ledger Entry End Date"; Rec."Cust. Ledger Entry End Date")
                    {
                        Caption = 'End Date';
                        ApplicationArea = All;
                        ToolTip = 'Specifies the end date for the Customer Ledger Entries filter (if you want to restrict the amount of data that is loaded to the semantic model in Power BI).';
                    }
                }
                group(VendorLedgerFilters)
                {
                    Caption = 'Vendor Ledger Entry Filters';

                    field("Vend. Ledger Entry Start Date"; Rec."Vend. Ledger Entry Start Date")
                    {
                        Caption = 'Start Date';
                        ApplicationArea = All;
                        ToolTip = 'Specifies the start date for the Vendor Ledger Entries filter (if you want to restrict the amount of data that is loaded to the semantic model in Power BI).';
                    }
                    field("Vend. Ledger Entry End Date"; Rec."Vend. Ledger Entry End Date")
                    {
                        Caption = 'End Date';
                        ApplicationArea = All;
                        ToolTip = 'Specifies the end date for the Vendor Ledger Entries filter (if you want to restrict the amount of data that is loaded to the semantic model in Power BI).';
                    }
                }
            }

            group(ItemSalesReport)
            {
                Caption = 'Sales Report';
                group(SalesGeneral)
                {
                    ShowCaption = false;
                    field("Sales Report Name"; Format(Rec."Sales Report Name"))
                    {
                        ApplicationArea = All;
                        Caption = 'Power BI Sales App';
                        ToolTip = 'Specifies where you have installed the Power BI Sales App.';

                        trigger OnAssistEdit()
                        begin
                            SetupHelper.EnsureUserAcceptedPowerBITerms();
                            SetupHelper.LookupPowerBIReport(Rec."Sales Report ID", Rec."Sales Report Name");
                        end;
                    }
                }
                field("Item Sales Load Date Type"; Rec."Item Sales Load Date Type")
                {
                    ApplicationArea = All;
                    ToolTip = 'Specifies the date filtering type for Item Sales report filter (if you want to restrict the amount of data that is loaded to the semantic model in Power BI). Choose Start/End Date to define an interval for which to load data. Chose Relative Date to load data based on a date formula, e.g. last 6 months.';
                }
                group("Item Sales Start End Date Filters")
                {
                    ShowCaption = false;
                    Visible = Rec."Item Sales Load Date Type" = Rec."Item Sales Load Date Type"::"Start/End Date";

                    field("Item Sales Start Date"; Rec."Item Sales Start Date")
                    {
                        ApplicationArea = All;
                        ToolTip = 'Specifies the start date for Item Sales report filter. Set this if you have specified Start/End Date as the Load Date Type.';
                    }
                    field("Item Sales End Date"; Rec."Item Sales End Date")
                    {
                        ApplicationArea = All;
                        ToolTip = 'Specifies the end date for Item Sales report filter. Set this if you have specified Start/End Date as the Load Date Type.';
                    }
                }
                group("Item Sales Relative Date Filter")
                {
                    ShowCaption = false;
                    Visible = Rec."Item Sales Load Date Type" = Rec."Item Sales Load Date Type"::"Relative Date";

                    field("Item Sales Date Formula"; Rec."Item Sales Date Formula")
                    {
                        ApplicationArea = All;
                        ToolTip = 'Specifies the date formula for Item Sales report filter. Set this if you have specified Relative Date as the Load Date Type.';
                    }
                }
            }

            group(ItemPurchasesReport)
            {
                Caption = 'Purchases Report';
                group(PurchasesGeneral)
                {
                    ShowCaption = false;
                    field("Purchases Report Name"; Format(Rec."Purchases Report Name"))
                    {
                        ApplicationArea = All;
                        Caption = 'Power BI Purchases App';
                        ToolTip = 'Specifies where you have installed the Power BI Purchases App.';
                        trigger OnAssistEdit()
                        begin
                            SetupHelper.EnsureUserAcceptedPowerBITerms();
                            SetupHelper.LookupPowerBIReport(Rec."Purchases Report ID", Rec."Purchases Report Name");
                        end;
                    }
                }
                field("Item Purch. Load Date Type"; Rec."Item Purch. Load Date Type")
                {
                    ApplicationArea = All;
                    ToolTip = 'Specifies the date type for Item Purchases report filter (if you want to restrict the amount of data that is loaded to the semantic model in Power BI). Choose Start/End Date to define an interval for which to load data. Chose Relative Date to load data based on a date formula, e.g. last 6 months.';
                }
                group("Item Purch. Start End Date Filters")
                {
                    ShowCaption = false;
                    Visible = Rec."Item Purch. Load Date Type" = Rec."Item Purch. Load Date Type"::"Start/End Date";

                    field("Item Purch. Start Date"; Rec."Item Purch. Start Date")
                    {
                        ApplicationArea = All;
                        ToolTip = 'Specifies the start date for Item Purchases report filter. Set this if you have specified Start/End Date as the Load Date Type.';
                    }
                    field("Item Purch. End Date"; Rec."Item Purch. End Date")
                    {
                        ApplicationArea = All;
                        ToolTip = 'Specifies the end date for Item Purchases report filter. Set this if you have specified Start/End Date as the Load Date Type.';
                    }
                }
                group("Item Purch. Relative Date Filter")
                {
                    ShowCaption = false;
                    Visible = Rec."Item Purch. Load Date Type" = Rec."Item Purch. Load Date Type"::"Relative Date";

                    field("Item Purch. Date Formula"; Rec."Item Purch. Date Formula")
                    {
                        ApplicationArea = All;
                        ToolTip = 'Specifies the date formula for Item Purchases report filter. Set this if you have specified Relative Date as the Load Date Type.';
                    }
                }
            }

            group(InventoryReport)
            {
                Caption = 'Inventory Report';
                group(InventoryGeneral)
                {
                    ShowCaption = false;
                    field("Inventory Report Name"; Format(Rec."Inventory Report Name"))
                    {
                        ApplicationArea = All;
                        Caption = 'Power BI Inventory App';
                        ToolTip = 'Specifies where you have installed the Power BI Inventory App.';

                        trigger OnAssistEdit()
                        begin
                            SetupHelper.EnsureUserAcceptedPowerBITerms();
                            SetupHelper.LookupPowerBIReport(Rec."Inventory Report ID", Rec."Inventory Report Name");
                        end;
                    }
                    field("Inventory Val. Report Name"; Format(Rec."Inventory Val. Report Name"))
                    {
                        ApplicationArea = All;
                        Caption = 'Power BI Inventory Valuation App';
                        ToolTip = 'Specifies where you have installed the Power BI Inventory Valuation App.';

                        trigger OnAssistEdit()
                        begin
                            SetupHelper.EnsureUserAcceptedPowerBITerms();
                            SetupHelper.LookupPowerBIReport(Rec."Inventory Val. Report ID", Rec."Inventory Val. Report Name");
                        end;
                    }
                }
            }

            group(JobsReport)
            {
                Caption = 'Projects Report';
                group(ProjectsGeneral)
                {
                    ShowCaption = false;
                    field("Projects Report Name"; Format(Rec."Projects Report Name"))
                    {
                        ApplicationArea = All;
                        Caption = 'Power BI Projects App';
                        ToolTip = 'Specifies where you have installed the Power BI Projects App.';

                        trigger OnAssistEdit()
                        begin
                            SetupHelper.EnsureUserAcceptedPowerBITerms();
                            SetupHelper.LookupPowerBIReport(Rec."Projects Report ID", Rec."Projects Report Name");
                        end;
                    }
                }
                group(ProjectsLedgerEntryFilters)
                {
                    Caption = 'Projects Ledger Entry Filters';
                    field("Job Ledger Entry Start Date"; Rec."Job Ledger Entry Start Date")
                    {
                        Caption = 'Start Date';
                        ApplicationArea = All;
                        ToolTip = 'Specifies the start date for Projects Ledger Entries filter (if you want to restrict the amount of data that is loaded to the semantic model in Power BI).';
                    }
                    field("Job Ledger Entry End Date"; Rec."Job Ledger Entry End Date")
                    {
                        Caption = 'End Date';
                        ApplicationArea = All;
                        ToolTip = 'Specifies the end date for Projects Ledger Entries filter (if you want to restrict the amount of data that is loaded to the semantic model in Power BI).';
                    }
                }
            }

            group(ManufacturingReport)
            {
                Caption = 'Manufacturing Report';
                group(ManufacturingGeneral)
                {
                    ShowCaption = false;
                    field("Manufacturing Report Name"; Format(Rec."Manufacturing Report Name"))
                    {
                        ApplicationArea = All;
                        Caption = 'Power BI Manufacturing App';
                        ToolTip = 'Specifies where you have installed the Power BI Manufacturing App.';

                        trigger OnAssistEdit()
                        begin
                            SetupHelper.EnsureUserAcceptedPowerBITerms();
                            SetupHelper.LookupPowerBIReport(Rec."Manufacturing Report ID", Rec."Manufacturing Report Name");
                        end;
                    }
                }
                field("Manufacturing Load Date Type"; Rec."Manufacturing Load Date Type")
                {
                    ApplicationArea = All;
                    ToolTip = 'Specifies the date type for Manufacturing report filter (if you want to restrict the amount of data that is loaded to the semantic model in Power BI). Choose Start/End Date to define an interval for which to load data. Chose Relative Date to load data based on a date formula, e.g. last 6 months.';
                }
                group("Manufacturing Start End Date Filters")
                {
                    ShowCaption = false;
                    Visible = Rec."Manufacturing Load Date Type" = Rec."Manufacturing Load Date Type"::"Start/End Date";

                    field("Manufacturing Start Date"; Rec."Manufacturing Start Date")
                    {
                        ApplicationArea = All;
                        ToolTip = 'Specifies the start date for Manufacturing report filter. Set this if you have specified Start/End Date as the Load Date Type.';
                    }
                    field("Manufacturing End Date"; Rec."Manufacturing End Date")
                    {
                        ApplicationArea = All;
                        ToolTip = 'Specifies the end date for Manufacturing report filter. Set this if you have specified Start/End Date as the Load Date Type.';
                    }
                }
                group("Manufacturing Relative Date Filter")
                {
                    ShowCaption = false;
                    Visible = Rec."Manufacturing Load Date Type" = Rec."Manufacturing Load Date Type"::"Relative Date";

                    field("Manufacturing Date Formula"; Rec."Manufacturing Date Formula")
                    {
                        ApplicationArea = All;
                        ToolTip = 'Specifies the date formula for Manufacturing report filter. Set this if you have specified Relative Date as the Load Date Type.';
                    }
                }
            }
#if not CLEAN28
            group(SubscriptionBillingReport)
            {
                Caption = 'Subscription Billing Report';
                ObsoleteReason = 'Moved to the Subscription Billing app, please add it to your dependencies and extend instead "SubBill PBI Reports Setup"';
                ObsoleteState = Pending;
                ObsoleteTag = '28.0';
                Visible = false;
                group(SubscriptionBillingGeneral)
                {
                    ShowCaption = false;
                    Visible = false;
                    ObsoleteReason = 'Moved to the Subscription Billing app, please add it to your dependencies and extend instead "SubBill PBI Reports Setup"';
                    ObsoleteState = Pending;
                    ObsoleteTag = '28.0';
#pragma warning disable AL0801
                    field("Subscription Billing Report Name"; Format(Rec."Subs. Billing Report Name"))
                    {
                        ApplicationArea = All;
                        Caption = 'Power BI Subscription Billing App';
                        ToolTip = 'Specifies where you have installed the Power BI Subscription Billing App.';
                        ObsoleteReason = 'Moved to the Subscription Billing app, please add it to your dependencies and extend instead "SubBill PBI Reports Setup"';
                        ObsoleteState = Pending;
                        ObsoleteTag = '28.0';
                        Visible = false;

                        trigger OnAssistEdit()
                        begin
                            SetupHelper.EnsureUserAcceptedPowerBITerms();
                            SetupHelper.LookupPowerBIReport(Rec."Subscription Billing Report ID", Rec."Subs. Billing Report Name");
                        end;
#pragma warning restore AL0801
                    }
                }
            }
#endif
            group(Dimensions)
            {
                Caption = 'Dimensions';

                field(LastDimensionSetEntryDateTime; Rec."Last Dim. Set Entry Date-Time")
                {
                    ApplicationArea = All;
                    ToolTip = 'Specifies when the last Dimension Set Entry was inserted or modified in the database. To improve performance, the "Update Power BI Dimension Set Entries" job queue entry will retrieve and insert Dimension Set Entry records from this point onwards.';
                }
            }
        }
    }
    actions
    {
        area(Processing)
        {
            action(InsertJobQueue)
            {
                ApplicationArea = All;
                Caption = 'Schedule Power BI Dimension Refresh';
                ToolTip = 'Create a job queue entry that will refresh Power BI Dimension Set Entries in the background. This is required for dimensions to be displayed in Power BI Reports.';
                Image = Setup;

                trigger OnAction()
                var
                    JobQueueCreatedMsg: Label 'Job Queue Entry created successfully. You can view or edit this entry on the Job Queue Entries page.';
                begin
                    Initialization.RestoreDimensionSetEntryCollectionJobQueueEntry();
                    Message(JobQueueCreatedMsg);
                end;
            }
            action(SetupWorkingDays)
            {
                ApplicationArea = All;
                Caption = 'Working Days';
                ToolTip = 'Specifies the working days of the week.';
                Image = Calendar;
                RunObject = page "Working Days Setup";
            }
            action(AccountCategories)
            {
                ApplicationArea = All;
                Caption = 'Power BI Account Categories';
                ToolTip = 'Set up your G/L account categories in the Power BI Finance reports.';
                RunObject = page "Account Categories";
                Image = MapAccounts;
            }
            action(CloseIncomeStatementSourceCodes)
            {
                ApplicationArea = All;
                Caption = 'Close Income Statement Source Codes';
                ToolTip = 'Setup your close income statement source codes in the Power BI Finance reports.';
                Image = CodesList;
                RunObject = page "PBI Close Income Stmt. SC.";
            }
            action(ABCAnalysisSetup)
            {
                ApplicationArea = All;
                Caption = 'ABC Analysis Setup';
                ToolTip = 'Set up your ABC analysis thresholds in the Power BI Inventory reports.';
                Image = Percentage;
                RunObject = page "ABC Analysis Setup";
            }
        }

        area(Promoted)
        {
            group(Category_Process)
            {
                actionref(InsertJobQueue_Promoted; InsertJobQueue)
                {
                }
                actionref(SetupWorkingDays_Promoted; SetupWorkingDays)
                {
                }
                actionref(AccountCategories_Promoted; AccountCategories)
                {
                }
                actionref(CloseIncomeStatementSourceCodes_Promoted; CloseIncomeStatementSourceCodes)
                {
                }
                actionref(ABCAnalysisSetup_Promoted; ABCAnalysisSetup)
                {
                }
            }
        }
    }

    trigger OnOpenPage()
    var
        PowerBIInitialization: Codeunit Initialization;
        FinanceInstallationHandler: Codeunit "Finance Installation Handler";
        PowerBIWorkspaceMgt: Codeunit "Power BI Workspace Mgt.";
    begin
        if not Rec.FindFirst() then
            PowerBIInitialization.SetupDefaultsForPowerBIReportsIfNotInitialized();

        FinanceInstallationHandler.NotifyIfAccountCategoryMappingIncomplete();
        PowerBIWorkspaceName := PowerBIWorkspaceMgt.GetTargetWorkspaceDisplayName();
    end;

    trigger OnAfterGetCurrRecord()
    begin
        OnUpdateCalendarSelection();
    end;

    trigger OnQueryClosePage(CloseAction: Action): Boolean
    begin
        if Rec."Item Sales Load Date Type" = Rec."Item Sales Load Date Type"::"Relative Date" then
            Rec.TestField("Item Sales Date Formula");
    end;

    local procedure OnUpdateCalendarSelection()
    begin
        case Rec."Calendar Range" of
            Rec."Calendar Range"::Calendar:
                begin
                    StandardCalendarVisible := true;
                    FiscalCalendarVisible := false;
                    WeeklyCalendarVisible := false;
                end;
            Rec."Calendar Range"::FiscalGregorian:
                begin
                    FiscalCalendarVisible := true;
                    StandardCalendarVisible := false;
                    WeeklyCalendarVisible := false;
                end;
            Rec."Calendar Range"::FiscalWeekly:
                begin
                    WeeklyCalendarVisible := true;
                    FiscalCalendarVisible := false;
                    StandardCalendarVisible := false;
                end;
        end;
    end;

    var
        EnvironmentInformation: Codeunit "Environment Information";
        Initialization: Codeunit Initialization;
        TimeZoneSelection: Codeunit "Time Zone Selection";
        SetupHelper: Codeunit "Power BI Report Setup";
        PowerBIWorkspaceName: Text;
        ViewDeveloperDocLbl: Label 'Install Power BI apps for Business Central (documentation)';
        DevDocUrlTxt: Label 'https://learn.microsoft.com/dynamics365/business-central/across-powerbi-install-business-central-apps', Locked = true;
        StandardCalendarVisible: Boolean;
        FiscalCalendarVisible: Boolean;
        WeeklyCalendarVisible: Boolean;
}
