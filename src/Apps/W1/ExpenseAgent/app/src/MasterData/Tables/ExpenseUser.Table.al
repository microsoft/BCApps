// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.ExpenseAgent;

using Microsoft.Finance.SpendRequest;
using Microsoft.Foundation.NoSeries;
using Microsoft.HumanResources.Employee;
using System.Security.AccessControl;
using System.Security.User;
using System.Utilities;

/// <summary>
/// Stores the users who can submit or approve expenses, including the related employee and approval settings.
/// </summary>
table 6923 "Expense User"
{
    Caption = 'Expense User';
    DataClassification = CustomerContent;
    DataCaptionFields = "No.", "Employee No.", Name;
    LookupPageId = "Expense Users";
    DrillDownPageId = "Expense User";
    ReplicateData = false;
    Permissions = tabledata "Spend Request" = r;

    fields
    {
        field(1; "No."; Code[20])
        {
            Caption = 'No.';
        }
        field(2; "Employee No."; Code[20])
        {
            Caption = 'Employee No.';
            TableRelation = Employee."No.";

            trigger OnValidate()
            var
                Employee: Record Employee;
            begin
                if Rec."Employee No." <> '' then begin
                    Employee.Get("Employee No.");

                    CheckDuplicateEmployeeNo();

                    if ConfirmOverwriteExpenseUserInformation(Employee) then begin
                        Rec.Validate("Name", Employee.FullName());
                        if Employee."Company E-Mail" = '' then
                            Rec.Validate("E-mail", Employee."E-Mail")
                        else
                            Rec.Validate("E-mail", Employee."Company E-Mail");
                    end;
                    Rec.Validate("Job Title", Employee."Job Title");
                end else begin
                    Rec.Validate("Name", '');
                    Rec.Validate("E-mail", '');
                    Rec.Validate("Job Title", '');
                end;
            end;
        }
        field(3; "Name"; Text[100])
        {
            Caption = 'Name';
            DataClassification = EndUserIdentifiableInformation;
        }
        field(4; "E-mail"; Text[80])
        {
            Caption = 'E-mail';
            ExtendedDatatype = EMail;
            DataClassification = EndUserIdentifiableInformation;

            trigger OnValidate()
            begin
                if Rec."E-mail" <> '' then
                    CheckDuplicateEmail();

                if Rec."E-mail" <> xRec."E-mail" then begin
                    Rec."User Id For Approvals" := '';

                    if Rec."Can Approve" then
                        UpdateApprovalUserId();
                end;
            end;
        }
        field(5; "Job Title"; Text[30])
        {
            Caption = 'Job Title';
            DataClassification = EndUserIdentifiableInformation;
        }
        field(9; "Expense Team Code"; Code[20])
        {
            Access = Internal;
            Caption = 'Expense Team Code';
            TableRelation = "Expense Team"."Code";
        }
        field(10; "Team Manager"; Boolean)
        {
            Access = Internal;
            Caption = 'Team Manager';

            trigger OnValidate()
            begin
                if Rec."Team Manager" then
                    CheckExpenseUserIsAlreadyTeamManager();
            end;
        }
        field(15; "Entra Id"; Guid)
        {
            Access = Internal;
            Caption = 'Entra Id';
            ToolTip = 'Specifies the Entra Id of the agent.';
            DataClassification = SystemMetadata;
        }
        field(20; "Can Approve"; Boolean)
        {
            Caption = 'Can Approve';
            ToolTip = 'Specifies whether the employee can approve expense.';

            trigger OnValidate()
            begin
                if not "Can Approve" then begin
                    CheckNoPendingApprovals();
                    if not ConfirmApproverReassignment() then
                        Error('');
                    Rec."User Id For Approvals" := '';

                    Rec.Validate("Unlimited Approval", false);
                    Rec.Validate("Approval Limit (LCY)", 0);
                end else begin
                    Rec.Validate("Unlimited Approval", true);
                    UpdateApprovalUserId();
                end;
            end;
        }
#if not CLEANSCHEMA33
        field(30; "Is a System User"; Boolean)
        {
            Caption = 'Is a user in Business Central';
            Editable = false;
            FieldClass = FlowField;
            CalcFormula = exist(User where("Authentication Email" = field("E-mail")));
            ObsoleteReason = 'The email match is case-sensitive. Use the FilterToBusinessCentralUsers procedure instead.';
#if not CLEAN30
            ObsoleteState = Pending;
            ObsoleteTag = '30.0';
#else
            ObsoleteState = Removed;
            ObsoleteTag = '33.0';
#endif
        }
#endif
        field(40; "Resource No."; Code[20])
        {
            Caption = 'Resource No.';
            ToolTip = 'Specifies the resource linked to the employee.';
            FieldClass = FlowField;
            CalcFormula = lookup(Employee."Resource No." where("No." = field("Employee No.")));
        }
        field(21; "User Id For Approvals"; Code[50])
        {
            Caption = 'User Id For Approvals';
            ToolTip = 'Specifies the user ID used for approvals.';
            TableRelation = "User Setup"."User ID";
        }
        field(22; "Employee Status"; Enum "Employee Status")
        {
            Caption = 'Employee Status';
            ToolTip = 'Specifies the employment status of the related employee.';
            FieldClass = FlowField;
            CalcFormula = lookup(Employee.Status where("No." = field("Employee No.")));
            Editable = false;
        }
        field(23; "Approver No."; Code[20])
        {
            Caption = 'Approver No.';
            ToolTip = 'Specifies the number of the expense user who can approve for this user.';
            FieldClass = FlowField;
            CalcFormula = lookup("Expense Approval Setup"."Approver No." where("Expense User No." = field("No.")));
            Editable = false;
        }
        field(24; "Approver Name"; Text[100])
        {
            Caption = 'Approver';
            ToolTip = 'Specifies the name of the expense user who can approve for this user.';
            FieldClass = FlowField;
            CalcFormula = lookup("Expense User".Name where("No." = field("Approver No.")));
            Editable = false;
        }
        field(25; "Exp. Rep. Interim Approver No."; Code[20])
        {
            Caption = 'Expense Report Interim Approver No.';
            ToolTip = 'Specifies the number of the expense user who must approve this user''s expense reports before the final approver.';
            FieldClass = FlowField;
            CalcFormula = lookup("Expense Approval Setup"."Exp. Rep. Interim Approver No." where("Expense User No." = field("No.")));
            Editable = false;
        }
        field(26; "Exp. Rep. Interim Appr. Name"; Text[100])
        {
            Caption = 'Expense Report Interim Approver Name';
            ToolTip = 'Specifies the name of the expense user who must approve this user''s expense reports before the final approver.';
            FieldClass = FlowField;
            CalcFormula = lookup("Expense User".Name where("No." = field("Exp. Rep. Interim Approver No.")));
            Editable = false;
        }
        field(53; "No. Series"; Code[20])
        {
            Caption = 'No. Series';
            Editable = false;
            TableRelation = "No. Series";
        }
#if not CLEANSCHEMA29
        field(54; "Welcome Email Sent"; Boolean)
        {
            Access = Internal;
            Caption = 'Welcome Email Sent';
            Editable = false;
#if CLEAN29
            ObsoleteState = Removed;
#else
            ObsoleteState = Pending;
#endif
            ObsoleteReason = 'Replaced by Welcome Email Status, which also tracks queued and failed sends.';
#pragma warning disable AS0072 // Bug 647877: temporary v30 suppression, restore ObsoleteTag to 30.0
            ObsoleteTag = '29.0';
#pragma warning restore AS0072
        }
#endif
        field(55; "Welcome Email Sent At"; DateTime)
        {
            Access = Internal;
            Caption = 'Welcome Email Sent At';
            Editable = false;
        }
        field(56; "Welcome Email Status"; Option)
        {
            Access = Internal;
            Caption = 'Welcome Email Status';
            Editable = false;
            OptionMembers = None,Queued,"In Outbox",Sent,Failed;
            OptionCaption = 'None,Queued,In Outbox,Sent,Failed', Comment = 'None = not sent, Queued = waiting for the agent to send, In Outbox = handed to the service and waiting to be delivered, Sent = successfully sent, Failed = send failed';
        }
        field(57; "Welcome Correlation Id"; Guid)
        {
            Access = Internal;
            Caption = 'Welcome Correlation Id';
            Editable = false;
            ToolTip = 'Specifies the identifier used to correlate the welcome email with its delivery from the outbox.';
        }
        field(60; "Approval Limit (LCY)"; Integer)
        {
            AutoFormatExpression = '';
            AutoFormatType = 1;
            Caption = 'Approval Limit (LCY)';
            ToolTip = 'Specifies the maximum expense report amount this user can approve. Leave empty when Unlimited Approval is selected.';
            BlankZero = true;

            trigger OnValidate()
            begin
                if Rec."Approval Limit (LCY)" <> 0 then
                    Rec.TestField("Can Approve", true);

                if Rec."Unlimited Approval" and (Rec."Approval Limit (LCY)" <> 0) then
                    Error(ConflictingApprovalsErr, Rec.FieldCaption("Approval Limit (LCY)"), Rec.FieldCaption("Unlimited Approval"));

                if Rec."Approval Limit (LCY)" < 0 then
                    Error(ApprovalLimitMustNotBeNegativeErr, Rec.FieldCaption("Approval Limit (LCY)"));
            end;
        }
        field(61; "Unlimited Approval"; Boolean)
        {
            Caption = 'Unlimited Approval';
            ToolTip = 'Specifies that this user can approve expense reports without a maximum amount.';

            trigger OnValidate()
            begin
                if Rec."Unlimited Approval" then begin
                    Rec.TestField("Can Approve", true);
                    Rec."Approval Limit (LCY)" := 0;
                end else
                    CheckIfApproverIsDefaultApprover();
            end;
        }
        field(62; "Spending Limit Per User"; Boolean)
        {
            Caption = 'Spending Limit Per User';
            ToolTip = 'Specifies whether an expense spend limit is configured for this Expense User.';
            Editable = false;
            FieldClass = FlowField;
            CalcFormula = exist("Expense Spend Limit" where("Spend Limit Type" = const(User), "Limit For" = field("No.")));
        }
    }

    keys
    {
        key(PK; "No.")
        {
            Clustered = true;
        }
        key(WelcomeCorrelationKey; "Welcome Correlation Id")
        {
        }
        key(EmployeeNo; "Employee No.")
        {
        }
    }

    var
        ExpenseAgentSetup: Record "Expense Agent Setup";
        SkipOverwriteFromEmployee: Boolean;
        ApproverReassignToDefaultQst: Label 'Expense user %1 was an approver for some users. These users will now be assigned the default approver. Continue?', Comment = '%1 = Expense User No.';
        ApproverRemoveQst: Label 'Expense user %1 was an approver for some users. These users will now have no approver. Continue?', Comment = '%1 = Expense User No.';
        InterimApproverRemoveQst: Label 'Expense user %1 was an interim approver for some users. These users will now have no interim approver. Continue?', Comment = '%1 = Expense User No.';
        CannotRemoveDefaultApproverErr: Label 'You cannot remove approval rights from expense user %1 because this user is the default approver. Change the default approver in %2 first.', Comment = '%1 = Expense User No., %2 = Expense Agent Setup table caption';
        CannotRemovePendingApproverErr: Label 'You cannot remove approval rights from expense user %1 because this user is an interim or final approver for expense report %2 that is pending approval. Complete or reassign the pending approval first.', Comment = '%1 = Expense User No., %2 = Expense Report No.';
        CannotRemovePendingTravelApproverErr: Label 'You cannot remove approval rights from expense user %1 because this user is the approver for travel request %2 that is pending approval. Complete or reassign the pending approval first.', Comment = '%1 = Expense User No., %2 = Travel Request No.';
        ConfirmOverwriteExpenseUserInformationQst: Label 'Do you want to overwrite the employee Name and E-Mail on Expense User from Employee information of %1?', Comment = '%1 - Employee No.';
        ExistingExpenseTeamManagerErr: Label 'There is already a Team Manager (%1) for Expense Team %2.', Comment = '%1 - Expense User No. %2 -Expense Team Code';
        ExpenseApprovalSetupErr: Label 'You cannot remove approval rights from expense user %1. This expense user is currently configured as an approver in the %2.', Comment = '%1 - Expense User No., %2 - Table Caption';
        DuplicateEmailErr: Label '%1 %2 is already used by another %3. %1 must be unique.', Comment = '%1 = Email Caption, %2 = Email address, %3 = Expense User Table Caption';
        DuplicateEmployeeNoErr: Label '%1 %2 is already linked to another %3. Each employee can only be linked to one %3.', Comment = '%1 = Employee No. Caption, %2 = Employee No., %3 = Expense User Table Caption';
        OnlyBCUserCanApproveErr: Label 'Expense user %2 cannot be an approver because no user in Business Central has %1 as their Microsoft 365 authentication email. Make sure a Business Central user exists whose Microsoft 365 authentication email matches the expense user''s email.', Comment = '%1 - Email, %2 - Expense User No.';
        CannotDeleteExpenseUserWithExpenseErr: Label 'You cannot delete Expense User %1 because they have active expense.', Comment = '%1 = Expense User No.';
        CannotDeleteExpenseUserWithExpenseReportErr: Label 'You cannot delete Expense User %1 because they have active expense report.', Comment = '%1 = Expense User No.';
        CannotDeleteExpenseUserWithPostedExpenseReportErr: Label 'You cannot delete Expense User %1 because they have posted expense report.', Comment = '%1 = Expense User No.';
        ResendWelcomeEmailQst: Label 'Some of the selected expense users have already received a welcome email or have one that is still being sent. Do you want to send it to them again as well? Choose No to send only to those who have not received one yet.';
        WelcomeEmailsQueuedMsg: Label '%1 welcome email(s) have been queued. The expense agent will send them shortly.', Comment = '%1 = number of welcome emails queued';
        NoWelcomeEmailsQueuedMsg: Label 'No welcome emails were sent. The selected expense users have already received one or have one that is still being sent.';
        NoExpenseUsersWithEmailErr: Label 'There are no expense users to send welcome email.';
        NoExpenseUsersForEmployeeCreationErr: Label 'There are no selected expense users eligible for employee creation.';
        EmployeesFromExpenseUsersProgressTxt: Label 'Creating employees...\\Expense User: #1########################################\\Total: #2####\\Processed: #3####', Comment = '#1 = current expense user value, #2 = total selected expense users, #3 = number of processed expense users';
        EmployeesCreatedFromExpenseUsersMsg: Label 'Employee creation completed for %1 expense user(s).', Comment = '%1 = number of processed expense users';
        AgentNotEnabledErr: Label 'Please make sure the Expense Agent is active.';
        CommunicationDisabledErr: Label 'Sending emails to users is turned off. Turn on communication for the Expense Agent before sending welcome emails.';
        NoNoreplyAccountErr: Label 'No account is set for sending emails. Set the send mail account for the Expense Agent before sending welcome emails.';
        CurrentBCUserHasNoAuthEmailErr: Label 'Your Business Central user account is not linked to an authentication email, so it cannot be matched to an Expense User. Ask your administrator to set the Authentication Email on your user record in Business Central.';
        CurrentBCUserNotMatchedToExpenseUserErr: Label 'No Expense User exists for the email %1 used by your Business Central account. Ask your administrator to create an Expense User with this email, or to update the email on the existing Expense User to match.', Comment = '%1 = authentication email of the current Business Central user';
        CurrentUserAlreadyExpenseUserErr: Label 'You are already set up as expense user %1.', Comment = '%1 = Expense User No.';
        CurrentBCUserAuthEmailTooLongErr: Label 'The authentication email of your Business Central user account is longer than %1 characters, so it cannot be used as the email of an Expense User.', Comment = '%1 = maximum length of the Expense User email';
        ApprovalLimitMustNotBeNegativeErr: Label '%1 must not be negative.', Comment = '%1 = Approval Limit field caption';
        ConflictingApprovalsErr: Label 'You cannot have both a %1 and %2. ', Comment = '%1 = Approval Limit field caption, %2 = Unlimited Approval field caption';
        CannotMarkAsFalseBecauseDefaultApproverErr: Label 'You cannot mark %1 as false because Expense User %2 is the default approver in Expense Agent Setup.', Comment = '%1 = field caption, %2 = Expense User No.';

    trigger OnDelete()
    var
        ExpenseApprovalSetup: Record "Expense Approval Setup";
        ExpenseSpendLimit: Record "Expense Spend Limit";
    begin
        CheckExpenseUserCanBeDeleted();
        CheckExpenseUserIsDefaultApprover();
        CheckExpenseUserIsApprover();
        if ExpenseApprovalSetup.Get(Rec."No.") then
            ExpenseApprovalSetup.Delete();

        ExpenseSpendLimit.SetRange("Spend Limit Type", ExpenseSpendLimit."Spend Limit Type"::User);
        ExpenseSpendLimit.SetRange("Limit For", Rec."No.");
        if not ExpenseSpendLimit.IsEmpty() then
            ExpenseSpendLimit.DeleteAll();
    end;

    trigger OnInsert()
    var
        ExpenseUser: Record "Expense User";
        ExpenseApprovalSetup: Record "Expense Approval Setup";
        NoSeries: Codeunit "No. Series";
    begin
        ExpenseAgentSetup.GetRecordOnce();

        if Rec."No." = '' then begin
            ExpenseAgentSetup.TestField("Expense User Nos.");
            if NoSeries.AreRelated(ExpenseAgentSetup."Expense User Nos.", xRec."No. Series") then
                "No. Series" := xRec."No. Series"
            else
                "No. Series" := ExpenseAgentSetup."Expense User Nos.";
            Rec."No." := NoSeries.GetNextNo("No. Series");
            ExpenseUser.ReadIsolation(IsolationLevel::ReadUncommitted);
            ExpenseUser.SetLoadFields("No.");
            while ExpenseUser.Get("No.") do
                Rec."No." := NoSeries.GetNextNo("No. Series");
        end;
        if ExpenseAgentSetup."Default Approver No." <> '' then begin
            ExpenseApprovalSetup.Init();
            ExpenseApprovalSetup."Expense User No." := Rec."No.";
            ExpenseApprovalSetup.Validate("Approver No.", ExpenseAgentSetup."Default Approver No.");
            if ExpenseApprovalSetup.Insert() then; // safeguard agains race conditions
        end;
    end;

    local procedure CheckExpenseUserCanBeDeleted()
    var
        Expense: Record Expense;
        ExpenseReportHeader: Record "Expense Report Header";
        PostedExpenseReportHeader: Record "Posted Expense Report Header";
    begin
        Expense.SetRange("Expense User No.", Rec."No.");
        if not Expense.IsEmpty() then
            Error(CannotDeleteExpenseUserWithExpenseErr, Rec."No.");

        ExpenseReportHeader.SetRange("Expense User No.", Rec."No.");
        if not ExpenseReportHeader.IsEmpty() then
            Error(CannotDeleteExpenseUserWithExpenseReportErr, Rec."No.");

        PostedExpenseReportHeader.SetRange("Expense User No.", Rec."No.");
        if not PostedExpenseReportHeader.IsEmpty() then
            Error(CannotDeleteExpenseUserWithPostedExpenseReportErr, Rec."No.");
    end;

    local procedure ConfirmOverwriteExpenseUserInformation(Employee: Record Employee): Boolean
    var
        ConfirmManagement: Codeunit "Confirm Management";
    begin
        if SkipOverwriteFromEmployee then
            exit(false);

        if not GuiAllowed() then
            exit(true);

        if (Rec.Name <> '') or (Rec."E-mail" <> '') then
            if (Rec.Name <> Employee.FullName()) or (Rec."E-mail" <> Employee."Company E-Mail") then
                exit(ConfirmManagement.GetResponseOrDefault(StrSubstNo(ConfirmOverwriteExpenseUserInformationQst, Rec."Employee No."), true));

        exit(true);
    end;

    /// <summary>
    /// Suppresses the overwrite confirmation when validating Employee No. and keeps
    /// existing Name and E-mail values on the Expense User instead of copying from the Employee.
    /// Resets each time the record is read or initialized.
    /// </summary>
    internal procedure SetSkipOverwriteFromEmployee(NewSkipOverwriteFromEmployee: Boolean)
    begin
        SkipOverwriteFromEmployee := NewSkipOverwriteFromEmployee;
    end;

    local procedure CheckExpenseUserIsAlreadyTeamManager()
    var
        ExpenseUser: Record "Expense User";
    begin
        Rec.TestField("Expense Team Code");

        ExpenseUser.SetFilter("No.", '<>%1', Rec."No.");
        ExpenseUser.SetRange("Expense Team Code", Rec."Expense Team Code");
        ExpenseUser.SetRange("Team Manager", true);
        if ExpenseUser.FindFirst() then
            Error(ExistingExpenseTeamManagerErr, ExpenseUser."Employee No.", Rec."Expense Team Code");
    end;

    local procedure CheckExpenseUserIsDefaultApprover()
    begin
        ExpenseAgentSetup.Get();
        if ExpenseAgentSetup."Default Approver No." = Rec."No." then
            Error(CannotRemoveDefaultApproverErr, Rec."No.", ExpenseAgentSetup.TableCaption());
    end;

    local procedure CheckExpenseUserIsApprover()
    var
        ExpenseApprovalSetup: Record "Expense Approval Setup";
    begin
        ExpenseApprovalSetup.SetRange("Approver No.", Rec."No.");
        if not ExpenseApprovalSetup.IsEmpty() then
            Error(ExpenseApprovalSetupErr, Rec."No.", ExpenseApprovalSetup.TableCaption());

        ExpenseApprovalSetup.SetRange("Approver No.");
        ExpenseApprovalSetup.SetRange("Exp. Rep. Interim Approver No.", Rec."No.");
        if not ExpenseApprovalSetup.IsEmpty() then
            Error(ExpenseApprovalSetupErr, Rec."No.", ExpenseApprovalSetup.TableCaption());
    end;

    /// <summary>
    /// Reassigns or removes approver references before the user's approval role is removed
    /// (via delete or by clearing "Can Approve"). Errors if the user is the default approver,
    /// otherwise confirms with the user and reassigns to the default approver, or removes the
    /// approver when no default is configured. Interim approver references are removed after confirmation.
    /// All confirmations are collected before any change is written, so declining leaves the data unchanged.
    /// Must be called outside the write transaction (e.g. from the page's OnDeleteRecord trigger).
    /// </summary>
    /// <returns>True if the user confirmed and reassignment succeeded, or if there is nothing to reassign. False if the user declined.</returns>
    internal procedure ConfirmApproverReassignment(): Boolean
    var
        ExpenseApprovalSetup: Record "Expense Approval Setup";
        ReassignApprover: Boolean;
        RemoveInterimApprover: Boolean;
    begin
        CheckExpenseUserIsDefaultApprover();
        ExpenseAgentSetup.Get();

        ExpenseApprovalSetup.SetRange("Approver No.", Rec."No.");
        ReassignApprover := not ExpenseApprovalSetup.IsEmpty();
        if ReassignApprover then
            if ExpenseAgentSetup."Default Approver No." <> '' then begin
                if not Confirm(ApproverReassignToDefaultQst, false, Rec."No.") then
                    exit(false);
            end else
                if not Confirm(ApproverRemoveQst, false, Rec."No.") then
                    exit(false);

        ExpenseApprovalSetup.Reset();
        ExpenseApprovalSetup.SetRange("Exp. Rep. Interim Approver No.", Rec."No.");
        RemoveInterimApprover := not ExpenseApprovalSetup.IsEmpty();
        if RemoveInterimApprover then
            if not Confirm(StrSubstNo(InterimApproverRemoveQst, Rec."No."), false) then
                exit(false);

        if ReassignApprover then
            if ExpenseAgentSetup."Default Approver No." <> '' then
                AssignDefaultApprover()
            else
                RemoveApprover();

        if RemoveInterimApprover then
            ExpenseApprovalSetup.ModifyAll("Exp. Rep. Interim Approver No.", '');

        exit(true);
    end;

    local procedure AssignDefaultApprover()
    var
        ExpenseApprovalSetup: Record "Expense Approval Setup";
    begin
        ExpenseAgentSetup.Get();
        ExpenseApprovalSetup.SetRange("Approver No.", Rec."No.");
        ExpenseApprovalSetup.ModifyAll("Approver No.", ExpenseAgentSetup."Default Approver No.");
    end;

    local procedure RemoveApprover()
    var
        ExpenseApprovalSetup: Record "Expense Approval Setup";
    begin
        ExpenseApprovalSetup.SetRange("Approver No.", Rec."No.");
        ExpenseApprovalSetup.ModifyAll("Approver No.", '');
    end;

    local procedure CheckDuplicateEmail()
    var
        ExpenseUser: Record "Expense User";
    begin
        if Rec."No." <> '' then
            ExpenseUser.SetFilter("No.", '<>%1', Rec."No.");

        ExpenseUser.SetRange("E-mail", Rec."E-mail");
        if not ExpenseUser.IsEmpty() then
            Error(DuplicateEmailErr, Rec.FieldCaption("E-mail"), Rec."E-mail", Rec.TableCaption());
    end;

    local procedure CheckDuplicateEmployeeNo()
    var
        ExpenseUser: Record "Expense User";
    begin
        if Rec."No." <> '' then
            ExpenseUser.SetFilter("No.", '<>%1', Rec."No.");

        ExpenseUser.SetRange("Employee No.", Rec."Employee No.");
        if not ExpenseUser.IsEmpty() then
            Error(DuplicateEmployeeNoErr, Rec.FieldCaption("Employee No."), Rec."Employee No.", Rec.TableCaption());
    end;

    internal procedure GetExpenseUserNoBySystemId(ExpenseUserSystemId: Guid): Code[20]
    var
        ExpenseUser: Record "Expense User";
    begin
        if IsNullGuid(ExpenseUserSystemId) then
            exit('');

        ExpenseUser.SetLoadFields("No.");
        if ExpenseUser.GetBySystemId(ExpenseUserSystemId) then
            exit(ExpenseUser."No.");

        exit('');
    end;

    internal procedure GetSystemIdByExpenseUserNo(ExpenseUserNo: Code[20]): Guid
    var
        ExpenseUser: Record "Expense User";
    begin
        if ExpenseUserNo = '' then
            exit;

        ExpenseUser.SetLoadFields(SystemId);
        if ExpenseUser.Get(ExpenseUserNo) then
            exit(ExpenseUser.SystemId);

        exit;
    end;

    internal procedure GetExpenseUserNoByCurrentUser(): Code[20]
    var
        ExpenseUser: Record "Expense User";
        User: Record User;
        UserSecurityID: Guid;
        AuthEmail: Text;
    begin
        FindUserSecurityID(UserSecurityID);
        User.Get(UserSecurityID);
        if User."Authentication Email" = '' then
            Error(CurrentBCUserHasNoAuthEmailErr);

        AuthEmail := LowerCase(User."Authentication Email");

        ExpenseUser.SetLoadFields("No.", "E-mail");
        ExpenseUser.SetFilter("E-mail", '<>%1', '');
        if ExpenseUser.FindSet() then
            repeat
                if LowerCase(ExpenseUser."E-mail") = AuthEmail then
                    exit(ExpenseUser."No.");
            until ExpenseUser.Next() = 0;

        Error(CurrentBCUserNotMatchedToExpenseUserErr, User."Authentication Email");
    end;

    /// <summary>
    /// Creates an expense user for the current Business Central user from the user's full name and authentication email.
    /// When Create Employees for Expense Users is turned on in the Expense Agent Setup, the expense user is linked to the
    /// employee with the same company email, or an employee is created.
    /// </summary>
    /// <param name="ExpenseUser">The created expense user.</param>
    internal procedure AddCurrentUser(var ExpenseUser: Record "Expense User")
    var
        LockedExpenseAgentSetup: Record "Expense Agent Setup";
        User: Record User;
        UserSecurityID: Guid;
        ExistingExpenseUserNo: Code[20];
    begin
        FindUserSecurityID(UserSecurityID);
        User.Get(UserSecurityID);
        if User."Authentication Email" = '' then
            Error(CurrentBCUserHasNoAuthEmailErr);
        if StrLen(User."Authentication Email") > MaxStrLen(ExpenseUser."E-mail") then
            Error(CurrentBCUserAuthEmailTooLongErr, MaxStrLen(ExpenseUser."E-mail"));

        LockedExpenseAgentSetup.ReadIsolation := IsolationLevel::UpdLock;
        LockedExpenseAgentSetup.Get();

        ExistingExpenseUserNo := FindExpenseUserNoForCurrentUser();
        if ExistingExpenseUserNo <> '' then
            Error(CurrentUserAlreadyExpenseUserErr, ExistingExpenseUserNo);

        ExpenseUser.Init();
        ExpenseUser."No." := '';
        if User."Full Name" <> '' then
            ExpenseUser.Validate(Name, User."Full Name")
        else
            ExpenseUser.Validate(Name, User."User Name");
        ExpenseUser.Validate("E-mail", CopyStr(User."Authentication Email", 1, MaxStrLen(ExpenseUser."E-mail")));
        ExpenseUser.Insert(true);

        if LockedExpenseAgentSetup."Create Emp. for Expense Users" then begin
            // Creating the employee can open the employee template selection, which is not allowed in a write transaction.
            Commit();
            ExpenseUser.CreateEmployeeFromExpenseUser();
        end;
    end;

    /// <summary>
    /// Finds the expense user whose email matches the authentication email of the current Business Central user, ignoring case.
    /// </summary>
    /// <returns>The number of the expense user, or blank when the current user has no authentication email or no matching expense user.</returns>
    internal procedure FindExpenseUserNoForCurrentUser(): Code[20]
    var
        ExpenseUser: Record "Expense User";
        User: Record User;
        UserSecurityID: Guid;
        AuthEmail: Text;
    begin
        FindUserSecurityID(UserSecurityID);
        if not User.Get(UserSecurityID) then
            exit('');
        if User."Authentication Email" = '' then
            exit('');

        AuthEmail := LowerCase(User."Authentication Email");

        ExpenseUser.SetLoadFields("No.", "E-mail");
        ExpenseUser.SetFilter("E-mail", '<>%1', '');
        if ExpenseUser.FindSet() then
            repeat
                if LowerCase(ExpenseUser."E-mail") = AuthEmail then
                    exit(ExpenseUser."No.");
            until ExpenseUser.Next() = 0;
    end;

    local procedure FindUserSecurityID(var UserSecurityID: Guid)
    var
        User: Record User;
    begin
        if User.Get(UserSecurityId()) then begin
            UserSecurityID := User."User Security ID";
            exit;
        end;

        User.SetRange("User Name", UserId());
        if User.FindFirst() then begin
            UserSecurityID := User."User Security ID";
            exit;
        end;
    end;

    internal procedure AssistEdit() Result: Boolean
    var
        NoSeries: Codeunit "No. Series";
    begin
        ExpenseAgentSetup.GetRecordOnce();
        ExpenseAgentSetup.TestField("Expense User Nos.");
        if NoSeries.LookupRelatedNoSeries(ExpenseAgentSetup."Expense User Nos.", xRec."No. Series", "No. Series") then begin
            Rec."No." := NoSeries.GetNextNo("No. Series");
            exit(true);
        end;
    end;

    internal procedure UpdateApprovalUserId()
    var
        ApprovalUserId: Code[50];
    begin
        Rec.TestField("E-mail");

        if Rec."User Id For Approvals" <> '' then
            exit;

        ApprovalUserId := GetUserIdByEmail(Rec."E-mail");
        Rec."User Id For Approvals" := ApprovalUserId;

        if (ApprovalUserId = '') and (Rec."Can Approve") then
            Error(OnlyBCUserCanApproveErr, Rec."E-mail", Rec."No.");
    end;

    internal procedure FilterToBusinessCentralUsers(var ExpenseUser: Record "Expense User")
    var
        User: Record User;
        UserEmails: Dictionary of [Text, Boolean];
    begin
        User.SetLoadFields("Authentication Email");
        User.SetFilter("Authentication Email", '<>%1', '');
        if User.FindSet() then
            repeat
                UserEmails.Set(LowerCase(User."Authentication Email"), true);
            until User.Next() = 0;

        ExpenseUser.SetFilter("E-mail", '<>%1', '');
        ExpenseUser.ClearMarks();
        if ExpenseUser.FindSet() then
            repeat
                if UserEmails.ContainsKey(LowerCase(ExpenseUser."E-mail")) then
                    ExpenseUser.Mark(true);
            until ExpenseUser.Next() = 0;
        ExpenseUser.MarkedOnly(true);
    end;

    local procedure GetUserIdByEmail(Email: Text[100]): Code[50]
    var
        User: Record User;
        LowerEmail: Text;
    begin
        if Email = '' then
            exit('');

        LowerEmail := LowerCase(Email);

        User.SetLoadFields("User Name", "Authentication Email");
        User.SetFilter("Authentication Email", '<>%1', '');
        if User.FindSet() then
            repeat
                if LowerCase(User."Authentication Email") = LowerEmail then
                    exit(User."User Name");
            until User.Next() = 0;
    end;

    internal procedure CreateEmployeeFromExpenseUser()
    var
        ImportExpenseUser: Codeunit "Import Expense User";
        EmployeeNo: Code[20];
    begin
        ExpenseAgentSetup.GetRecordOnce();

        ExpenseAgentSetup.TestField("Create Emp. for Expense Users");
        Rec.TestField("Employee No.", '');
        Rec.TestField("Name");
        Rec.TestField("E-mail");

        EmployeeNo := ImportExpenseUser.GetEmployeeNoFromEmail(Rec."E-mail");
        if EmployeeNo = '' then begin
            SetSkipOverwriteFromEmployee(true);
            Rec.Validate("Employee No.", CreateEmployeeFromTemplate());
            SetSkipOverwriteFromEmployee(false);
        end else
            Rec.Validate("Employee No.", EmployeeNo);

        Rec.Modify();
    end;

    local procedure CreateEmployeeFromTemplate(): Code[20]
    var
        EmployeeTempl: Record "Employee Templ.";
        EmployeeTemplMgt: Codeunit "Employee Templ. Mgt.";
        TemplateSelected: Boolean;
    begin
        if EmployeeTemplMgt.IsEnabled() then begin
            TemplateSelected := EmployeeTemplMgt.SelectEmployeeTemplateFromContact(EmployeeTempl);
            if not TemplateSelected then
                if EmployeeTemplMgt.TemplatesAreNotEmpty() then
                    Error('');
        end;

        exit(CreateEmployee(EmployeeTempl, TemplateSelected));
    end;

    internal procedure CreateEmployeesFromExpenseUsers(var ExpenseUser: Record "Expense User")
    var
        EmployeeTempl: Record "Employee Templ.";
        EmployeeTemplMgt: Codeunit "Employee Templ. Mgt.";
        TemplateSelected: Boolean;
        ProcessedCount: Integer;
        TotalCount: Integer;
        ProgressDialog: Dialog;
    begin
        ExpenseAgentSetup.GetRecordOnce();
        ExpenseAgentSetup.TestField("Create Emp. for Expense Users");

        ExpenseUser.SetRange("Employee No.", '');
        ExpenseUser.SetFilter("Name", '<>%1', '');
        ExpenseUser.SetFilter("E-mail", '<>%1', '');
        if ExpenseUser.IsEmpty() then
            Error(NoExpenseUsersForEmployeeCreationErr);

        TotalCount := ExpenseUser.Count();

        if EmployeeTemplMgt.IsEnabled() then begin
            TemplateSelected := EmployeeTemplMgt.SelectEmployeeTemplateFromContact(EmployeeTempl);
            if not TemplateSelected then
                if EmployeeTemplMgt.TemplatesAreNotEmpty() then
                    Error('');
        end;

        if GuiAllowed() then begin
            ProgressDialog.Open(EmployeesFromExpenseUsersProgressTxt);
            ProgressDialog.Update(1, '');
            ProgressDialog.Update(2, TotalCount);
            ProgressDialog.Update(3, 0);
        end;

        if ExpenseUser.FindSet() then
            repeat
                if GuiAllowed() then
                    ProgressDialog.Update(1, ExpenseUser."No.");

                ExpenseUser.CreateEmployeeFromExpenseUserWithTemplate(EmployeeTempl, TemplateSelected);
                ProcessedCount += 1;
                if GuiAllowed() then
                    ProgressDialog.Update(3, ProcessedCount);
            until ExpenseUser.Next() = 0;

        if GuiAllowed() then
            ProgressDialog.Close();

        Message(EmployeesCreatedFromExpenseUsersMsg, ProcessedCount);
    end;

    internal procedure CreateEmployeeFromExpenseUserWithTemplate(EmployeeTempl: Record "Employee Templ."; TemplateSelected: Boolean)
    var
        ImportExpenseUser: Codeunit "Import Expense User";
        EmployeeNo: Code[20];
    begin
        EmployeeNo := ImportExpenseUser.GetEmployeeNoFromEmail(Rec."E-mail");
        if EmployeeNo = '' then begin
            Rec.SetSkipOverwriteFromEmployee(true);
            Rec.Validate("Employee No.", CreateEmployee(EmployeeTempl, TemplateSelected));
            Rec.SetSkipOverwriteFromEmployee(false);
        end else
            Rec.Validate("Employee No.", EmployeeNo);

        Rec.Modify();
    end;

    internal procedure CreateEmployee(EmployeeTempl: Record "Employee Templ."; TemplateSelected: Boolean): Code[20]
    var
        Employee: Record Employee;
        EmployeeTemplMgt: Codeunit "Employee Templ. Mgt.";
    begin
        Employee.Init();
        EmployeeTemplMgt.InitEmployeeNo(Employee, EmployeeTempl);
        NameBreakdown(Employee);
        Employee.Validate("Company E-Mail", Rec."E-mail");
        Employee.Validate("Job Title", Rec."Job Title");
        Employee.Validate("Search Name");
        Employee.Insert(true);
        if TemplateSelected then
            EmployeeTemplMgt.ApplyEmployeeTemplate(Employee, EmployeeTempl);

        exit(Employee."No.");
    end;

    local procedure NameBreakdown(var Employee: Record Employee)
    var
        NamePart: array[30] of Text[100];
        TempName: Text[250];
        FirstName250: Text[250];
        i: Integer;
        NoOfParts: Integer;
    begin
        TempName := Rec.Name;
        while StrPos(TempName, ' ') > 0 do begin
            if StrPos(TempName, ' ') > 1 then begin
                i := i + 1;
                NamePart[i] := CopyStr(CopyStr(TempName, 1, StrPos(TempName, ' ') - 1), 1, MaxStrLen(NamePart[i]));
            end;
            TempName := CopyStr(TempName, StrPos(TempName, ' ') + 1, MaxStrLen(TempName));
        end;

        i := i + 1;
        NamePart[i] := CopyStr(TempName, 1, MaxStrLen(NamePart[i]));
        NoOfParts := i;

        Employee."First Name" := '';
        Employee."Middle Name" := '';
        Employee."Last Name" := '';
        for i := 1 to NoOfParts do
            if (i = NoOfParts) and (NoOfParts > 1) then
                Employee.Validate("Last Name", CopyStr(NamePart[i], 1, MaxStrLen(Employee."Last Name")))
            else
                if (i = NoOfParts - 1) and (NoOfParts > 2) then
                    Employee.Validate("Middle Name", CopyStr(NamePart[i], 1, MaxStrLen(Employee."Middle Name")))
                else begin
                    FirstName250 := CopyStr(DelChr(Employee."First Name" + ' ' + NamePart[i], '<', ' '), 1, MaxStrLen(FirstName250));
                    Employee.Validate("First Name", CopyStr(FirstName250, 1, MaxStrLen(Employee."First Name")));
                end;
    end;

    internal procedure SendWelcomeEmail(var ExpenseUser: Record "Expense User")
    var
        AlreadySentExpenseUser: Record "Expense User";
        IncludeAlreadySent: Boolean;
        QueuedCount: Integer;
    begin
        ExpenseAgentSetup.GetRecordOnce();
        if not ExpenseAgentSetup."Enable Agent" then
            Error(AgentNotEnabledErr);
        if not ExpenseAgentSetup."Enable Communication" then
            Error(CommunicationDisabledErr);
        if IsNullGuid(ExpenseAgentSetup."Noreply Email Account ID") then
            Error(NoNoreplyAccountErr);

        ExpenseUser.SetFilter("E-mail", '<>%1', '');
        if ExpenseUser.IsEmpty() then
            Error(NoExpenseUsersWithEmailErr);

        AlreadySentExpenseUser.CopyFilters(ExpenseUser);
        AlreadySentExpenseUser.SetFilter("Welcome Email Status", '%1|%2', AlreadySentExpenseUser."Welcome Email Status"::"In Outbox", AlreadySentExpenseUser."Welcome Email Status"::Sent);
        if not AlreadySentExpenseUser.IsEmpty() then
            IncludeAlreadySent := not GuiAllowed() or Confirm(ResendWelcomeEmailQst, false);

        if not IncludeAlreadySent then
            ExpenseUser.SetFilter("Welcome Email Status", '<>%1&<>%2', ExpenseUser."Welcome Email Status"::"In Outbox", ExpenseUser."Welcome Email Status"::Sent);

        QueuedCount := ExpenseUser.Count();
        if QueuedCount > 0 then
            ExpenseUser.ModifyAll("Welcome Email Status", ExpenseUser."Welcome Email Status"::Queued);

        if GuiAllowed() then
            if QueuedCount = 0 then
                Message(NoWelcomeEmailsQueuedMsg)
            else
                Message(WelcomeEmailsQueuedMsg, QueuedCount);
    end;

    /// <summary>
    /// Records the outcome of a welcome-email hop-1 handoff (BC -> Expense Agent service)
    /// on the current expense user. On success the email is not yet delivered, so the
    /// status becomes In Outbox and the correlation id is stored so the dispatcher can
    /// map the eventual outbox delivery back to this user. The dispatcher calls this
    /// outside the send TryFunction, since a MODIFY inside a TryFunction is not allowed
    /// while running under the scheduled task.
    /// </summary>
    internal procedure SetWelcomeEmailHandoffResult(Success: Boolean; CorrelationId: Guid)
    var
        NullGuid: Guid;
    begin
        if Success then begin
            Rec."Welcome Email Status" := Rec."Welcome Email Status"::"In Outbox";
            Rec."Welcome Correlation Id" := CorrelationId;
        end else begin
            Rec."Welcome Email Status" := Rec."Welcome Email Status"::Failed;
            Rec."Welcome Correlation Id" := NullGuid;
        end;
        Rec.Modify();
    end;

    /// <summary>
    /// Records the final welcome-email delivery result on the current expense user,
    /// based on the outbox row's delivery status (hop-2). Sets the sent timestamp when
    /// delivered.
    /// </summary>
    internal procedure SetWelcomeEmailDelivered(Delivered: Boolean)
    begin
        if Delivered then begin
            Rec."Welcome Email Status" := Rec."Welcome Email Status"::Sent;
            Rec."Welcome Email Sent At" := CurrentDateTime();
        end else
            Rec."Welcome Email Status" := Rec."Welcome Email Status"::Failed;
        Rec.Modify();
    end;

    /// <summary>
    /// Applies an outbox delivery result (hop-2) to any expense user that is waiting
    /// In Outbox for the given correlation id. Called by the dispatcher when an outbox
    /// welcome email reaches a terminal delivery state.
    /// </summary>
    internal procedure ApplyWelcomeDeliveryResult(CorrelationId: Guid; Delivered: Boolean)
    var
        ExpenseUser: Record "Expense User";
    begin
        if IsNullGuid(CorrelationId) then
            exit;

        ExpenseUser.SetRange("Welcome Correlation Id", CorrelationId);
        ExpenseUser.SetRange("Welcome Email Status", ExpenseUser."Welcome Email Status"::"In Outbox");
        if ExpenseUser.FindSet(true) then
            repeat
                ExpenseUser.SetWelcomeEmailDelivered(Delivered);
            until ExpenseUser.Next() = 0;
    end;

    local procedure CheckIfApproverIsDefaultApprover()
    begin
        ExpenseAgentSetup.GetRecordOnce();
        if ExpenseAgentSetup."Default Approver No." = Rec."No." then
            Error(CannotMarkAsFalseBecauseDefaultApproverErr, Rec.FieldCaption("Unlimited Approval"), Rec."No.");
    end;

    local procedure CheckNoPendingApprovals()
    var
        ExpenseReportHeader: Record "Expense Report Header";
        SpendRequest: Record "Spend Request";
    begin
        ExpenseReportHeader.SetFilter(Status, '%1|%2', ExpenseReportHeader.Status::"Pending Approval", ExpenseReportHeader.Status::"Interim Approved");
        ExpenseReportHeader.SetRange("Interim Approver No.", Rec."No.");
        if ExpenseReportHeader.FindFirst() then
            Error(CannotRemovePendingApproverErr, Rec."No.", ExpenseReportHeader."No.");

        ExpenseReportHeader.SetRange("Interim Approver No.");
        ExpenseReportHeader.SetRange("Final Approver No.", Rec."No.");
        if ExpenseReportHeader.FindFirst() then
            Error(CannotRemovePendingApproverErr, Rec."No.", ExpenseReportHeader."No.");

        SpendRequest.SetRange("Document Type", SpendRequest."Document Type"::"Travel Request");
        SpendRequest.SetRange(Status, SpendRequest.Status::Released);
        SpendRequest.SetRange("Approver Expense User No.", Rec."No.");
        SpendRequest.SetLoadFields("No.");
        if SpendRequest.FindFirst() then
            Error(CannotRemovePendingTravelApproverErr, Rec."No.", SpendRequest."No.");
    end;
}
