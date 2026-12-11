// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.ExpenseAgent;

using Microsoft.Projects.Resources.Resource;
using System.Utilities;

page 6949 "Expense User"
{
    PageType = Card;
    SourceTable = "Expense User";
    ApplicationArea = Basic, Suite;

    layout
    {
        area(Content)
        {
            group(General)
            {
                Caption = 'General';
                field("No."; Rec."No.")
                {
                    ApplicationArea = Basic, Suite;
                    ToolTip = 'Specifies the number for this expense user.';
                    Visible = NoFieldVisible;

                    trigger OnAssistEdit()
                    begin
                        Rec.AssistEdit();
                    end;
                }
                field("Employee No."; Rec."Employee No.")
                {
                    ApplicationArea = Basic, Suite;
                    ShowMandatory = true;
                    ToolTip = 'Specifies the value of the Employee No. field.';

                    trigger OnValidate()
                    begin
                        CurrPage.Update();
                    end;
                }
                field("Resource No."; Rec."Resource No.")
                {
                    ApplicationArea = Basic, Suite;
                    Editable = false;
                    Importance = additional;
                    ToolTip = 'Specifies the resource linked to the employee.';

                    trigger OnDrillDown()
                    var
                        Resource: Record Resource;
                    begin
                        Rec.CalcFields("Resource No.");
                        if Rec."Resource No." = '' then
                            exit;
                        if Resource.Get(Rec."Resource No.") then
                            Page.Run(Page::"Resource Card", Resource);
                    end;
                }
                field("Name"; Rec."Name")
                {
                    ApplicationArea = Basic, Suite;
                    Editable = Rec."Employee No." = '';
                    ToolTip = 'Specifies the expense user name.';
                }
                field("E-mail"; Rec."E-mail")
                {
                    ApplicationArea = Basic, Suite;
                    Editable = Rec."Employee No." = '';
                    ToolTip = 'Specifies the expense user''s email address.';
                }
                field("Job Title"; Rec."Job Title")
                {
                    ApplicationArea = Basic, Suite;
                    Editable = Rec."Employee No." = '';
                    ToolTip = 'Specifies the expense user''s job title.';
                }
                field("Expense Team Code"; Rec."Expense Team Code")
                {
                    ApplicationArea = Basic, Suite;
                    ToolTip = 'Specifies the expense team code the expense user belongs to.';
                }
                field("Team Manager"; Rec."Team Manager")
                {
                    ApplicationArea = Basic, Suite;
                    ToolTip = 'Specifies the team manager for this expense user.';
                }
                field("Can Approve"; Rec."Can Approve")
                {
                    ApplicationArea = Basic, Suite;
                }
                field(ApproverNo; Rec."Approver No.")
                {
                    ApplicationArea = Basic, Suite;
                    ToolTip = 'Specifies the number of the approver for this expense user.';
                    Visible = false;
                }
                field(ApproverName; Rec."Approver Name")
                {
                    ApplicationArea = Basic, Suite;
                    DrillDown = false;
                    ToolTip = 'Specifies the name of the approver for this expense user.';

                    trigger OnAssistEdit()
                    var
                        ExpenseUser: Record "Expense User";
                        ExpenseApprovalSetup: Record "Expense Approval Setup";
                        ExpenseUsers: Page "Expense Users";
                    begin
                        ExpenseUser."No." := Rec."Approver No.";
                        if ExpenseUser."No." <> '' then
                            ExpenseUsers.SetRecord(ExpenseUser);
                        ExpenseUser.SetFilter("E-mail", '<>%1', '');
                        ExpenseUser.SetRange("Is a System User", true);
                        ExpenseUser.SetRange("Can Approve", true);
                        ExpenseUsers.SetTableView(ExpenseUser);
                        ExpenseUsers.LookupMode(true);
                        if ExpenseUsers.RunModal() = Action::LookupOK then begin
                            ExpenseUsers.GetRecord(ExpenseUser);
                            if ExpenseUser."No." <> Rec."Approver No." then begin
                                ExpenseApprovalSetup.ReadIsolation(IsolationLevel::UpdLock);
                                if ExpenseApprovalSetup.Get(Rec."No.") then begin
                                    ExpenseApprovalSetup.Validate("Approver No.", ExpenseUser."No.");
                                    ExpenseApprovalSetup.Modify(true);
                                end else begin
                                    ExpenseApprovalSetup.Init();
                                    ExpenseApprovalSetup."Expense User No." := Rec."No.";
                                    ExpenseApprovalSetup.Validate("Approver No.", ExpenseUser."No.");
                                    if ExpenseApprovalSetup.Insert() then; // safeguard agains race conditions
                                end;
                                CurrPage.Update(false);
                            end;
                        end;
                    end;

                }
                field(ExpRepInterimApproverName; Rec."Exp. Rep. Interim Appr. Name")
                {
                    ApplicationArea = Basic, Suite;
                    Editable = false;
                    DrillDown = false;
                    ToolTip = 'Specifies the name of the interim approver who must approve this expense user''s expense reports before the final approver.';
                }
                field("Alternate Approver Name"; AlternateApproverName)
                {
                    ApplicationArea = Basic, Suite;
                    Caption = 'Alternate Approver Name';
                    Editable = false;
                    ToolTip = 'Specifies the name of the active alternate approver for the expense user.';
                }
                field("Welcome Email Status"; Rec."Welcome Email Status")
                {
                    ApplicationArea = Basic, Suite;
                    Editable = false;
                    Importance = Additional;
                    ToolTip = 'Specifies whether a welcome email has been queued, sent, or failed for the expense user.';
                }
            }
            group("Approval Information")
            {
                Caption = 'Approval Information';
                Visible = Rec."Can Approve";

                field("Approval Limit (LCY)"; Rec."Approval Limit (LCY)")
                {
                    ApplicationArea = Basic, Suite;
                }
                field("Unlimited Approval"; Rec."Unlimited Approval")
                {
                    ApplicationArea = Basic, Suite;
                }
            }
            group("Spend Limit")
            {
                Caption = 'Spend Limit';

                field("Spending Limit Per User"; Rec."Spending Limit Per User")
                {
                    ApplicationArea = Basic, Suite;
                }
                field("Available Spend Limit (LCY)"; AvailableSpendLimitLCY)
                {
                    Caption = 'Available Spend Limit (LCY)';
                    ApplicationArea = Basic, Suite;
                    Editable = false;
                    AutoFormatType = 1;
                    AutoFormatExpression = '';
                    BlankZero = true;
                    ToolTip = 'Specifies the applicable expense spend limit in local currency.';
                }
                field("Current Spending (LCY)"; CurrentSpendingLCY)
                {
                    Caption = 'Current Spending (LCY)';
                    ApplicationArea = Basic, Suite;
                    Editable = false;
                    AutoFormatType = 1;
                    AutoFormatExpression = '';
                    BlankZero = true;
                    ToolTip = 'Specifies the amount already spent in the applicable period, in local currency.';
                }
                field("Available To Use (LCY)"; AvailableToUseLCY)
                {
                    Caption = 'Available To Use (LCY)';
                    ApplicationArea = Basic, Suite;
                    Editable = false;
                    AutoFormatType = 1;
                    AutoFormatExpression = '';
                    BlankZero = true;
                    ToolTip = 'Specifies the remaining amount available to spend in local currency.';
                }
                field("Spend Limit Payment Method"; SpendLimitPaymentMethodCode)
                {
                    Caption = 'Spend Limit Payment Method';
                    ApplicationArea = Basic, Suite;
                    Editable = false;
                    ToolTip = 'Specifies the payment method of the spend limit used for this summary. Blank means all payment methods.';
                }
            }
            part(ExpenseApprovalSetup; "Expense Approval Setups Part")
            {
                ApplicationArea = Basic, Suite;
                Caption = 'Can approve for these Expense Users';
                Visible = Rec."Can Approve";
                SubPageLink = "Approver No." = field("No.");
            }
        }
    }

    actions
    {
        area(Processing)
        {
            action(CreateEmployee)
            {
                ApplicationArea = Basic, Suite;
                Caption = 'Create employee';
                Image = Create;
                ToolTip = 'Checks for an existing employee by email and creates an employee if no match exists.';
                Visible = IsCreateEmployeeVisible;

                trigger OnAction()
                begin
                    Rec.CreateEmployeeFromExpenseUser();
                end;
            }
            action("Send Welcome Email")
            {
                Caption = 'Send welcome email';
                ApplicationArea = Basic, Suite;
                Image = Email;
                ToolTip = 'Sends a welcome email to the expense user.';

                trigger OnAction()
                var
                    ExpenseUser: Record "Expense User";
                begin
                    Rec.TestField("E-mail");

                    CurrPage.SetSelectionFilter(ExpenseUser);
                    Rec.SendWelcomeEmail(ExpenseUser);
                end;
            }
        }

        area(Navigation)
        {
            action(ApprovalSetup)
            {
                ApplicationArea = Basic, Suite;
                Caption = 'Approval Setup';
                ToolTip = 'Opens the Expense Approval Setup page for this expense user.';
                Image = Approvals;

                trigger OnAction()
                var
                    ExpenseApprovalMgmt: Codeunit "Expense Approval Helper";
                begin
                    ExpenseApprovalMgmt.OpenApprovalSetupPage(Rec);
                end;
            }
            action("Alternate Approvers")
            {
                ApplicationArea = Basic, Suite;
                Caption = 'Alternate Approvers';
                Image = UserSetup;
                RunObject = Page "Expense Alternate Approvers";
                RunPageLink = "Primary Approver No." = field("No.");
                RunPageMode = Edit;
                Visible = Rec."Can Approve";
                ToolTip = 'Configure planned alternate approvers and their coverage dates.';
            }
            action(CorporateCards)
            {
                ApplicationArea = Basic, Suite;
                Caption = 'Corporate Cards';
                Image = Card;
                AccessByPermission = tabledata "EA Corp Card" = R;
                Enabled = Rec."No." <> '';
                RunObject = Page "EA Corp Card Cards";
                RunPageLink = "Expense User No." = field("No.");
                RunPageView = sorting("Expense User No.");
                RunPageMode = View;
                ToolTip = 'Opens the Corporate Cards page filtered to this expense user.';
            }
        }

        area(Promoted)
        {
            group(Category_Process)
            {
                group(Category_Approval)
                {
                    Caption = 'Approval';
                    ShowAs = Standard;

                    actionref(ApprovalSetup_Promoted; ApprovalSetup)
                    {
                    }
                    actionref(AlternateApprovers_Promoted; "Alternate Approvers")
                    {
                    }
                }
                actionref(CreateEmployee_Promoted; CreateEmployee)
                {
                }
                actionref(SendWelcomeEmail_Promoted; "Send Welcome Email")
                {
                }
                actionref(CorporateCards_Promoted; CorporateCards)
                {
                }
            }
        }
    }

    trigger OnDeleteRecord(): Boolean
    begin
        IsDeletingExpenseUser := Rec.ConfirmApproverReassignment();
        exit(IsDeletingExpenseUser);
    end;

    trigger OnQueryClosePage(CloseAction: Action): Boolean
    var
        ConfirmManagement: Codeunit "Confirm Management";
    begin
        if not IsDeletingExpenseUser then
            if Rec."Employee No." = '' then
                if not ConfirmManagement.GetResponseOrDefault(StrSubstNo(CloseWithoutEmployeeNoQst, Rec.FieldCaption("Employee No.")), true) then
                    exit(false);
    end;

    trigger OnOpenPage()
    begin
        SetCodeFieldVisible();
        SetControlAppearance();
    end;

    trigger OnAfterGetRecord()
    begin
        UpdateSpendLimitInformation();
    end;

    trigger OnAfterGetCurrRecord()
    begin
        SetControlAppearance();
        UpdateSpendLimitInformation();
    end;

    var
        NoFieldVisible: Boolean;
        IsCreateEmployeeVisible: Boolean;
        IsDeletingExpenseUser: Boolean;
        AlternateApproverName: Text[100];
        AvailableSpendLimitLCY: Decimal;
        CurrentSpendingLCY: Decimal;
        AvailableToUseLCY: Decimal;
        SpendLimitPaymentMethodCode: Code[10];
        CloseWithoutEmployeeNoQst: Label '%1 is blank. The expense user will not be linked to an employee.\\Are you sure you want to exit?', Comment = '%1 = Employee No. field caption';

    local procedure SetCodeFieldVisible()
    var
        DocumentNoVisibility: Codeunit "Expense Doc No Visibility";
    begin
        NoFieldVisible := DocumentNoVisibility.ExpenseUserNoIsVisible();
    end;

    local procedure SetControlAppearance()
    var
        ExpenseUser: Record "Expense User";
        ExpenseAgentSetup: Record "Expense Agent Setup";
        ExpenseReportApprovalMgmt: Codeunit "Expense Report Approval Mgmt";
    begin
        ExpenseAgentSetup.SetLoadFields("Create Emp. for Expense Users");
        ExpenseAgentSetup.GetRecordOnce();

        IsCreateEmployeeVisible := ExpenseAgentSetup."Create Emp. for Expense Users";

        AlternateApproverName := '';
        if ExpenseUser.Get(ExpenseReportApprovalMgmt.GetActiveAlternateApproverNo(Rec."No.", WorkDate())) then
            AlternateApproverName := ExpenseUser."Name";
    end;

    local procedure UpdateSpendLimitInformation()
    var
        ExpenseSpendLimitMgt: Codeunit "Expense Spend Limit Mgt.";
    begin
        ExpenseSpendLimitMgt.GetExpenseUserSpendLimitInfo(Rec, AvailableSpendLimitLCY, CurrentSpendingLCY, AvailableToUseLCY, SpendLimitPaymentMethodCode);
    end;
}