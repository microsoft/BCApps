// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.ExpenseAgent;

page 6951 "Expense Users"
{
    Caption = 'Expense Users';
    PageType = List;
    ApplicationArea = Basic, Suite;
    CardPageID = "Expense User";
    UsageCategory = Lists;
    RefreshOnActivate = true;
    SourceTable = "Expense User";
    AboutTitle = 'About expense users';
    AboutText = 'Manage records for employees who submit expenses, including the personal and job details required to process them. Expense users are managed separately from standard employees, and only individuals with an expense user record can submit expenses.';
    AdditionalSearchTerms = 'Expense Employees, Submitters, Claimants';

    layout
    {
        area(Content)
        {
            repeater(General)
            {
                field("No."; Rec."No.")
                {
                    ToolTip = 'Specifies the number assigned to the expense user.';
                    Editable = Rec."No." = '';
                }
                field("Employee No."; Rec."Employee No.")
                {
                    ToolTip = 'Specifies the employee selected from the employee table.';
                    Editable = Rec."Employee No." = '';
                }
                field("Name"; Rec."Name")
                {
                    ToolTip = 'Specifies the expense user''s name. If an employee number is selected, the name is filled automatically using the first and last name from the employee table.';
                    Editable = false;
                }
                field(CanApprove; Rec."Can Approve")
                {
                    Editable = false;
                }
                field("Job Title"; Rec."Job Title")
                {
                    ToolTip = 'Specifies the expense user''s job title. If an employee number is selected, it is filled automatically from the employee table.';
                    Editable = false;
                }
                field("E-mail"; Rec."E-mail")
                {
                    ToolTip = 'Specifies the expense user''s company email address. If an employee number is selected, it is filled automatically from the company email on the employee table.';
                    Editable = false;
                }
                field(ApproverName; Rec."Approver Name")
                {
                    DrillDown = false;
                    Editable = false;
                }
                field(ExpRepInterimApproverName; Rec."Exp. Rep. Interim Appr. Name")
                {
                    DrillDown = false;
                    Editable = false;
                    Visible = false;
                }
                field("Welcome Email Status"; Rec."Welcome Email Status")
                {
                    ToolTip = 'Specifies whether a welcome email has been queued, sent, or failed for the expense user.';
                    Visible = false;
                }
            }
        }
    }

    actions
    {
        area(Processing)
        {
            action(AddMyself)
            {
                Caption = 'Add myself';
                ApplicationArea = All;
                Image = User;
                Enabled = IsAddMyselfEnabled;
                ToolTip = 'Adds you as an expense user with the name and email of your Business Central user. When Create Employees for Expense Users is turned on in the Expense Agent Setup, you are also linked to the employee with the same email, or an employee is created. The action is not available when you are already an expense user.';

                trigger OnAction()
                var
                    ExpenseUser: Record "Expense User";
                begin
                    ExpenseUser.AddCurrentUser(ExpenseUser);
                    Message(AddedMyselfMsg, ExpenseUser."No.");
                    CurrPage.SetRecord(ExpenseUser);
                    CurrPage.Update(false);
                end;
            }
            action(AddExistingEmployees)
            {
                Caption = 'Add all employees';
                ApplicationArea = All;
                Image = Copy;
                ToolTip = 'Adds active employees from this company as expense users.';

                trigger OnAction()
                begin
                    SuggestAutomaticCreation(true);
                    CurrPage.Update(false);
                end;
            }
            action(ImportExpenseUsers)
            {
                Caption = 'Import expense users';
                ApplicationArea = All;
                Image = Import;
                ToolTip = 'Imports employees from your organization as expense users.';

                trigger OnAction()
                var
                    ImportExpenseUser: Codeunit "Import Expense User";
                begin
                    ImportExpenseUser.ImportExpenseUsers();
                    CurrPage.Update();
                end;
            }
            action(CreateEmployee)
            {
                ApplicationArea = Basic, Suite;
                Caption = 'Create employee';
                Image = Create;
                ToolTip = 'Checks for an existing employee by email and creates an employee if no match exists.';
                Visible = IsCreateEmployeeVisible;

                trigger OnAction()
                var
                    ExpenseUser: Record "Expense User";
                begin
                    CurrPage.SetSelectionFilter(ExpenseUser);
                    Rec.CreateEmployeesFromExpenseUsers(ExpenseUser);
                end;
            }
            action("Send Welcome Email")
            {
                Caption = 'Send welcome email';
                ApplicationArea = Basic, Suite;
                Image = Email;
                ToolTip = 'Sends a welcome email to the selected expense user.';

                trigger OnAction()
                var
                    ExpenseUser: Record "Expense User";
                begin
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
                Enabled = IsApprovalsEnabled;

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
                Enabled = IsApprovalsEnabled;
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
                Caption = 'Process';

                actionref(AddMyself_Promoted; AddMyself)
                {
                }
                actionref(AddExistingEmployees_Promo; AddExistingEmployees)
                {
                }
                actionref(ImportExpenseUsers_Promo; ImportExpenseUsers)
                {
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
            }
        }
    }
    var
        IsCreateEmployeeVisible: Boolean;
        IsApprovalsEnabled: Boolean;
        IsAddMyselfEnabled: Boolean;
        NoUsersQst: Label 'There are no registered expense users. Do you want to automatically create them for all employees?';
        AddedMyselfMsg: Label 'You have been added as expense user %1.', Comment = '%1 = Expense User No.';

    trigger OnDeleteRecord(): Boolean
    begin
        exit(Rec.ConfirmApproverReassignment());
    end;

    trigger OnOpenPage()
    var
        ExpenseUser: Record "Expense User";
    begin
        SetControlAppearance();
        if ExpenseUser.IsEmpty() then  // Rec may be filtered from the opening code
            if Confirm(NoUsersQst) then
                SuggestAutomaticCreation(false);
    end;

    trigger OnAfterGetCurrRecord()
    begin
        SetControlAppearance();
    end;

    local procedure SuggestAutomaticCreation(AskFirst: Boolean)
    var
        ImportExpenseUser: Codeunit "Import Expense User";
    begin
        ImportExpenseUser.AddExistingEmployees(AskFirst);
    end;

    local procedure SetControlAppearance()
    var
        ExpenseAgentSetup: Record "Expense Agent Setup";
    begin
        ExpenseAgentSetup.SetLoadFields("Create Emp. for Expense Users", "Enable Approvals");
        ExpenseAgentSetup.GetRecordOnce();

        IsCreateEmployeeVisible := ExpenseAgentSetup."Create Emp. for Expense Users";
        IsApprovalsEnabled := ExpenseAgentSetup."Enable Approvals";
        IsAddMyselfEnabled := Rec.FindExpenseUserNoForCurrentUser() = '';
    end;
}