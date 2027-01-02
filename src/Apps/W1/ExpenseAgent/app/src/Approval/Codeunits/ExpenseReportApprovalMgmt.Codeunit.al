// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.ExpenseAgent;

using System.Agents;

codeunit 6901 "Expense Report Approval Mgmt"
{
    Access = Internal;
    Permissions = TableData "Expense User" = r;

    var
        ExpenseApprovalSetupDoesNotExistErr: Label '%1 does not exist with filters %2.', Comment = '%1 = Expense Approval Setup, %2 = Filters';
        SubmitConfirmQst: Label 'Do you want to Submit Expense Report?';
        ReopenConfirmQst: Label 'Do you want to Reopen submitted Expense Report?';
        ApproveConfirmQst: Label 'Do you want to approve submitted Expense Report?';
        RejectConfirmQst: Label 'Do you want to reject submitted Expense Report?';
        ReopenApprovedConfirmQst: Label 'Do you want to reopen approved Expense Report?';
        NoExpenseReportLinesToProcessErr: Label 'There are no Expense Report Lines to process in %1 action.', Comment = '%1 = Action';
        NotAuthorizedToOpenExpReportErr: Label 'You are not authorized to open expense reports. Please configure your %1 in the %2.', Comment = '%1 = Field Caption,%2 = Table Caption';
        NotAuthorizedToRecallExpReportErr: Label 'Only the original submitter or a user with %1 can recall a submitted expense report.', Comment = '%1 = User Setup field caption';
        MissingExpenseUserErr: Label 'Please configure your user ''%1'' on the Expense Users page, as the approval workflow for expenses is enabled.', Comment = '%1 = current user ID';
        MissingExpenseUserWithoutPermissionErr: Label 'Your user is not configured for expense approval. Please contact your administrator to configure your user on the Expense Users page.';
        MissingExpenseUserTitleTxt: Label 'Expense User is missing';
        MissingExpenseUserDetailedMessageTxt: Label 'The approval workflow for expenses is enabled, but no Expense User record exists for the current user.';
        OpenExpenseUsersLbl: Label 'Open Expense Users';
        ApproverMustBeEnabledInExpenseUserErr: Label '%1 must be enabled to approve or reject expense reports in %2.', Comment = '%1 = Field Caption, %2 = Table Caption';
        UserIdForApprovalMustNotBeBlankInExpenseUserErr: Label '%1 must not be blank in %2.', Comment = '%1 = Field Caption, %2 = Table Caption';
        InterimApproverAgentRequiredErr: Label 'An interim approver can only be assigned when the agent is enabled in %1.', Comment = '%1 = Expense Agent Setup table caption';
        InterimApproverNotAllowedErr: Label 'An interim approver cannot be assigned because %1 is turned off in %2.', Comment = '%1 = Allow Interim Approvers field caption, %2 = Expense Agent Setup table caption';
        ApprovalsNotEnabledErr: Label 'The expense report cannot be submitted for approval because %1 is turned off in %2. Turn on %1 to submit expense reports for approval.', Comment = '%1 = Enable Approvals field caption, %2 = Expense Agent Setup table caption';
        OpenExpenseAgentSetupLbl: Label 'Configure Expense Agent';
        InterimApproverChangeNotAllowedErr: Label 'You cannot assign an interim approver because %1 is turned off in %2. The interim approver is assigned from the %3.', Comment = '%1 = Allow Change Interim Approver field caption, %2 = Expense Agent Setup table caption, %3 = Expense Approval Setup table caption';
        InterimApproverStatusErr: Label 'You can only assign an interim approver while the expense report is %1 or %2.', Comment = '%1 = Released status caption, %2 = Pending Approval status caption';
        InterimApproverRequiredErr: Label 'Select an interim approver from the available approvers.';
        InterimApproverConflictErr: Label 'The %1 cannot be the same as the %2 (value: %3).', Comment = '%1 = Interim Approver No. caption, %2 = conflicting field caption, %3 = conflicting field value';
        InterimApproverCannotFinalizeErr: Label '%1 %2 cannot give final approval. Final approval must be completed by a different approver.', Comment = '%1 = Interim Approver No. caption, %2 = Interim Approver No.';
        ActorNotActiveApproverErr: Label 'This expense report is awaiting approval from %1. Only that approver can approve or reject it.', Comment = '%1 = Expense User No. of the approver the report is currently assigned to';
        InterimApproverActorErr: Label 'Only the expense report owner %1 can assign an interim approver.', Comment = '%1 = Expense User No. of the report owner';
        InterimApproverAssignedCommentTxt: Label 'Interim approver set to %1 (%2).', Comment = '%1 = Interim Approver No., %2 = Interim Approver Name';
        InterimAlternateAssignedCommentTxt: Label 'Interim approver set to %1 (%2) as alternate for %3 (%4).', Comment = '%1 = Alternate interim approver No., %2 = Alternate interim approver name, %3 = Primary interim approver No., %4 = Primary interim approver name';
        AlternateApproverInterimConflictErr: Label 'The alternate approver cannot be the same as the interim approver.';
        AlternateApproverAssignedCommentTxt: Label 'Alternate approver set to %1 (%2).', Comment = '%1 = Alternate Approver No., %2 = Alternate Approver Name';
        FinalApproverRevertedCommentTxt: Label 'Alternate coverage ended. Final approval returned to %1 (%2).', Comment = '%1 = Expense User No., %2 = Expense User Name';
        InterimApproverRevertedCommentTxt: Label 'Alternate coverage ended. Interim approval returned to %1 (%2).', Comment = '%1 = Expense User No., %2 = Expense User Name';
        AlternateApproverStatusErr: Label 'An alternate approver can only be assigned while the expense report is %1 or %2.', Comment = '%1 = Pending Approval status caption, %2 = Interim Approved status caption';
        AlternateApproverRequiredErr: Label 'Select an alternate approver from the available approvers.';
        AlternateApproverConflictErr: Label 'The alternate approver cannot be the same as the expense report owner or final approver.';
        AlternateApproverActorErr: Label 'Only an expense report owner or approval administrator can assign an alternate approver.';
        NoActiveAlternateApproverForDateErr: Label 'No active alternate approver is configured for final approver %1 on %2.', Comment = '%1 = final approver no., %2 = reference date';
        ApproverApprovalLimitErr: Label 'Expense report %1 exceeds the %2 for approver %3.', Comment = '%1 = Expense report number, %2 = Approval Limit field caption, %3 = Expense User number';
        ApproverRequiredErr: Label 'Expense report %1 exceeds the %2 for approver %3. Configure the approver in Expense Approval Setup.', Comment = '%1 = Expense report number, %2 = Approval Limit field caption, %3 = Expense User number';

    procedure ProcessAction(var ExpenseReportHeader: Record "Expense Report Header"; ActionType: Enum "Expense Approval Action")
    begin
        case ActionType of
            ActionType::Submit:
                Submit(ExpenseReportHeader);
            ActionType::"Reopen Submitted":
                ReopenSubmitted(ExpenseReportHeader);
            ActionType::Approve:
                Approve(ExpenseReportHeader);
            ActionType::"Reopen Approved":
                ReopenApproved(ExpenseReportHeader);
            ActionType::Reject:
                Reject(ExpenseReportHeader);
        end;
    end;

    procedure FilterExpenseReports(var ExpenseReportHeader: Record "Expense Report Header"; FieldNo: Integer)
    begin
        ExpenseReportHeader.FilterGroup(2);

        case FieldNo of
            ExpenseReportHeader.FieldNo("Created By"):
                ExpenseReportHeader.SetRange("Created By", UserId);
            ExpenseReportHeader.FieldNo("Approver Expense User ID"):
                ExpenseReportHeader.SetRange("Approver Expense User ID", UserId);
        end;

        ExpenseReportHeader.FilterGroup(0);
    end;

    procedure CanPerformApprovalAction(var ExpenseReportHeader: Record "Expense Report Header"; ActionType: Enum "Expense Approval Action"): Boolean
    begin
        case ActionType of
            ActionType::Submit:
                exit(ExpenseReportHeader.Status = ExpenseReportHeader.Status::Released);
            ActionType::"Reopen Submitted":
                exit((ExpenseReportHeader.Status = ExpenseReportHeader.Status::"Pending Approval") or (ExpenseReportHeader.Status = ExpenseReportHeader.Status::"Interim Approved") or (ExpenseReportHeader.Status = ExpenseReportHeader.Status::Rejected));
            ActionType::Reject,
            ActionType::Approve:
                exit((ExpenseReportHeader.Status = ExpenseReportHeader.Status::"Pending Approval") or (ExpenseReportHeader.Status = ExpenseReportHeader.Status::"Interim Approved"));
            ActionType::"Reopen Approved":
                exit((ExpenseReportHeader.Status = ExpenseReportHeader.Status::Approved) or (ExpenseReportHeader.Status = ExpenseReportHeader.Status::Rejected));
        end;
    end;

    procedure Submit(var ExpenseReportHeader: Record "Expense Report Header")
    begin
        if ExpenseReportHeader.Status = ExpenseReportHeader.Status::"Pending Approval" then
            exit;

        Submit(ExpenseReportHeader, GetExpenseUserNo(), '');
    end;

    internal procedure Submit(var ExpenseReportHeader: Record "Expense Report Header"; SubmitterExpenseUserNo: Code[20])
    begin
        Submit(ExpenseReportHeader, SubmitterExpenseUserNo, '');
    end;

    internal procedure Submit(var ExpenseReportHeader: Record "Expense Report Header"; SubmitterExpenseUserNo: Code[20]; SubmissionComment: Text)
    var
        ExpenseAgentSetup: Record "Expense Agent Setup";
        ExpenseUser: Record "Expense User";
        IsResubmission: Boolean;
        InterimApproverAssignedOnSubmit: Boolean;
    begin
        if ExpenseReportHeader.Status = ExpenseReportHeader.Status::"Pending Approval" then
            exit;

        ExpenseAgentSetup.GetRecordOnce();
        if not ExpenseAgentSetup."Enable Approvals" then
            Error(ApprovalsNotEnabledErr, ExpenseAgentSetup.FieldCaption("Enable Approvals"), ExpenseAgentSetup.TableCaption());

        IsResubmission := ExpenseReportHeader."Submission DateTime" <> 0DT;
        ExpenseUser.Get(SubmitterExpenseUserNo);
        ExpenseReportHeader.TestApprovalStatus();
        ExpenseReportHeader.UpdateApproverID();
        SetApproverBasedOnApprovalLimit(ExpenseReportHeader);
        ClearInterimApproverWhenDisabled(ExpenseReportHeader);
        InterimApproverAssignedOnSubmit := AssignInterimApproverFromSetup(ExpenseReportHeader);
        CheckAndAssignAlternateApproval(ExpenseReportHeader);
        RouteToInterimIfAssigned(ExpenseReportHeader);

        UpdateSubmitterComment(ExpenseReportHeader, SubmissionComment);
        SetApprovalStatusToPendingApprovalInExpenseReport(ExpenseReportHeader, SubmitterExpenseUserNo, ExpenseUser."User Id For Approvals");
        LogExpenseReportSubmission(ExpenseReportHeader, SubmitterExpenseUserNo, IsResubmission, SubmissionComment);
        if InterimApproverAssignedOnSubmit then
            LogInterimApproverAssignedOnSubmit(ExpenseReportHeader);
    end;

    procedure ReopenSubmitted(var ExpenseReportHeader: Record "Expense Report Header")
    var
        SubmitterExpenseUserNo: Code[20];
        RecallActorRole: Enum "Expense Activity Actor Role";
        IsRecall: Boolean;
    begin
        if ExpenseReportHeader.Status = ExpenseReportHeader.Status::Open then
            exit;

        IsRecall := ExpenseReportHeader.Status in [ExpenseReportHeader.Status::"Pending Approval", ExpenseReportHeader.Status::"Interim Approved"];
        if IsRecall then begin
            RecallActorRole := GetRecallActorRole(ExpenseReportHeader);
            SubmitterExpenseUserNo := ExpenseReportHeader."Submitter Expense User No.";
        end;

        ExpenseReportHeader.Status := ExpenseReportHeader.Status::Open;
        ExpenseReportHeader.Modify(true);
        if IsRecall then
            if RecallActorRole = RecallActorRole::Administrator then
                LogExpenseReportRecalledByAdministrator(ExpenseReportHeader)
            else
                LogExpenseReportRecalled(ExpenseReportHeader, SubmitterExpenseUserNo);
    end;

    procedure ReopenApproved(var ExpenseReportHeader: Record "Expense Report Header")
    var
        ApproverExpenseUserNo: Code[20];
    begin
        if ExpenseReportHeader.Status = ExpenseReportHeader.Status::"Pending Approval" then
            exit;

        CheckApproverPermissions(ExpenseReportHeader);
        ApproverExpenseUserNo := GetExpenseUserNo();
        ReopenApprovedAfterAuthorization(ExpenseReportHeader, ApproverExpenseUserNo);
    end;

    local procedure ReopenApprovedAfterAuthorization(
        var ExpenseReportHeader: Record "Expense Report Header";
        ApproverExpenseUserNo: Code[20]
    )
    begin
        ExpenseReportHeader.UpdateApproverID();
        SetApproverBasedOnApprovalLimit(ExpenseReportHeader);
        CheckAndAssignAlternateApproval(ExpenseReportHeader);
        RouteToInterimIfAssigned(ExpenseReportHeader);
        ExpenseReportHeader.Status := ExpenseReportHeader.Status::"Pending Approval";
        ExpenseReportHeader.Modify(true);
        LogExpenseReportEvent(
            ExpenseReportHeader,
            Enum::"Expense Activity Event Type"::ReopenedByApprover,
            Enum::"Expense Activity Actor Role"::Approver,
            ApproverExpenseUserNo,
            '');
    end;

    procedure Reject(var ExpenseReportHeader: Record "Expense Report Header")
    var
        ApproverExpenseUserNo: Code[20];
    begin
        if ExpenseReportHeader.Status = ExpenseReportHeader.Status::Rejected then
            exit;

        ExpenseReportHeader.TestApprovalPending();
        CheckApproverPermissions(ExpenseReportHeader);
        ApproverExpenseUserNo := GetExpenseUserNo();
        CheckActorIsNotInterimApprover(ExpenseReportHeader, ApproverExpenseUserNo);
        CheckActorIsActiveApprover(ExpenseReportHeader, ApproverExpenseUserNo);

        SetApprovalStatusInExpenseReport(ExpenseReportHeader, ExpenseReportHeader.Status::Rejected, ApproverExpenseUserNo, CopyStr(UserId(), 1, 50));
        LogExpenseReportRejected(ExpenseReportHeader, ApproverExpenseUserNo, '');
    end;

    internal procedure Reject(var ExpenseReportHeader: Record "Expense Report Header"; ApproverExpenseUserNo: Code[20]; RejectReason: Text)
    var
        ExpenseUser: Record "Expense User";
    begin
        if ExpenseReportHeader.Status = ExpenseReportHeader.Status::Rejected then
            exit;

        ExpenseUser.Get(ApproverExpenseUserNo);
        CheckApproverPermissions(ExpenseUser);
        CheckActorIsNotInterimApprover(ExpenseReportHeader, ApproverExpenseUserNo);
        CheckActorIsActiveApprover(ExpenseReportHeader, ApproverExpenseUserNo);

        UpdateApproverComment(ExpenseReportHeader, RejectReason);
        SetApprovalStatusInExpenseReport(ExpenseReportHeader, ExpenseReportHeader.Status::Rejected, ApproverExpenseUserNo, ExpenseUser."User Id For Approvals");
        LogExpenseReportRejected(ExpenseReportHeader, ApproverExpenseUserNo, RejectReason);
    end;

    procedure Approve(var ExpenseReportHeader: Record "Expense Report Header")
    var
        ApproverExpenseUserNo: Code[20];
    begin
        if ExpenseReportHeader.Status = ExpenseReportHeader.Status::Approved then
            exit;

        ExpenseReportHeader.TestApprovalPending();
        CheckApproverPermissions(ExpenseReportHeader);
        ApproverExpenseUserNo := GetExpenseUserNo();
        CheckActorIsNotInterimApprover(ExpenseReportHeader, ApproverExpenseUserNo);
        CheckActorIsActiveApprover(ExpenseReportHeader, ApproverExpenseUserNo);
        CheckApproverApprovalLimit(ExpenseReportHeader, ApproverExpenseUserNo);

        if ShouldRouteToFinalApprover(ExpenseReportHeader) then begin
            RouteToFinalApprover(ExpenseReportHeader, ApproverExpenseUserNo);
            exit;
        end;

        SetApprovalStatusInExpenseReport(ExpenseReportHeader, ExpenseReportHeader.Status::Approved, ApproverExpenseUserNo, CopyStr(UserId(), 1, 50));
        LogExpenseReportApproved(ExpenseReportHeader, ApproverExpenseUserNo);
    end;

    internal procedure Approve(var ExpenseReportHeader: Record "Expense Report Header"; ApproverExpenseUserNo: Code[20])
    var
        ExpenseUser: Record "Expense User";
    begin
        if ExpenseReportHeader.Status = ExpenseReportHeader.Status::Approved then
            exit;

        ExpenseUser.Get(ApproverExpenseUserNo);
        CheckApproverPermissions(ExpenseUser);
        CheckActorIsNotInterimApprover(ExpenseReportHeader, ApproverExpenseUserNo);
        CheckActorIsActiveApprover(ExpenseReportHeader, ApproverExpenseUserNo);
        CheckApproverApprovalLimit(ExpenseReportHeader, ApproverExpenseUserNo);

        if ShouldRouteToFinalApprover(ExpenseReportHeader) then begin
            RouteToFinalApprover(ExpenseReportHeader, ApproverExpenseUserNo);
            exit;
        end;

        SetApprovalStatusInExpenseReport(ExpenseReportHeader, ExpenseReportHeader.Status::Approved, ApproverExpenseUserNo, ExpenseUser."User Id For Approvals");
        LogExpenseReportApproved(ExpenseReportHeader, ApproverExpenseUserNo);
    end;

    internal procedure AssignInterimApprover(var ExpenseReportHeader: Record "Expense Report Header"; NewApproverExpenseUserNo: Code[20]; ActorExpenseUserNo: Code[20])
    var
        ExpenseAgentSetup: Record "Expense Agent Setup";
        AgentSystemPermissions: Codeunit "Agent System Permissions";
        InterimApproverErrorInfo: ErrorInfo;
    begin
        ExpenseAgentSetup.GetRecordOnce();
        if not ExpenseAgentSetup."Allow Interim Approvers" then begin
            InterimApproverErrorInfo.Message := StrSubstNo(InterimApproverNotAllowedErr, ExpenseAgentSetup.FieldCaption("Allow Interim Approvers"), ExpenseAgentSetup.TableCaption());
            InterimApproverErrorInfo.DataClassification := DataClassification::SystemMetadata;
            InterimApproverErrorInfo.ErrorType := ErrorType::Client;
            if AgentSystemPermissions.CurrentUserHasCanManageAllAgentsPermission() then begin
                InterimApproverErrorInfo.PageNo := Page::"Expense Agent Setup Wizard";
                InterimApproverErrorInfo.AddNavigationAction(OpenExpenseAgentSetupLbl);
            end;
            Error(InterimApproverErrorInfo);
        end;

        AssignInterimApprover(ExpenseReportHeader, NewApproverExpenseUserNo, ActorExpenseUserNo, Enum::"Expense Activity Actor Role"::Submitter);
    end;

    local procedure AssignInterimApprover(var ExpenseReportHeader: Record "Expense Report Header"; NewApproverExpenseUserNo: Code[20]; ActorExpenseUserNo: Code[20]; ActorRole: Enum "Expense Activity Actor Role")
    var
        InterimApprover: Record "Expense User";
        ExpenseAgentSetup: Record "Expense Agent Setup";
        ExpenseApprovalSetup: Record "Expense Approval Setup";
        AssignedInterimApproverNo: Code[20];
    begin
        ExpenseAgentSetup.GetRecordOnce();
        if not ExpenseAgentSetup."Enable Agent" then
            Error(InterimApproverAgentRequiredErr, ExpenseAgentSetup.TableCaption());

        // Only the submitter is restricted; system reassignments to an active alternate must still work.
        if (ActorRole = ActorRole::Submitter) and not ExpenseAgentSetup."Allow Change Interim Approver" then
            Error(
                InterimApproverChangeNotAllowedErr,
                ExpenseAgentSetup.FieldCaption("Allow Change Interim Approver"),
                ExpenseAgentSetup.TableCaption(),
                ExpenseApprovalSetup.TableCaption());

        if not CanAssignInterimApprover(ExpenseReportHeader) then
            Error(
                InterimApproverStatusErr,
                Format(ExpenseReportHeader.Status::Released),
                Format(ExpenseReportHeader.Status::"Pending Approval"));

        if NewApproverExpenseUserNo = '' then
            Error(InterimApproverRequiredErr);

        CheckInterimApproverConflict(ExpenseReportHeader, NewApproverExpenseUserNo);

        if (ActorExpenseUserNo <> '') and (ActorExpenseUserNo <> ExpenseReportHeader."Expense User No.") then
            Error(InterimApproverActorErr, ExpenseReportHeader."Expense User No.");

        InterimApprover.Get(NewApproverExpenseUserNo);
        CheckApproverPermissions(InterimApprover);

        AssignedInterimApproverNo := GetActiveAlternateApproverNo(NewApproverExpenseUserNo, WorkDate());
        if AssignedInterimApproverNo = '' then
            AssignedInterimApproverNo := NewApproverExpenseUserNo;

        if AssignedInterimApproverNo <> NewApproverExpenseUserNo then begin
            InterimApprover.Get(AssignedInterimApproverNo);
            CheckInterimApproverConflict(ExpenseReportHeader, AssignedInterimApproverNo);
            CheckApproverPermissions(InterimApprover);
            ExpenseReportHeader."Primary Interim Approver No." := NewApproverExpenseUserNo;
        end else
            ExpenseReportHeader."Primary Interim Approver No." := '';

        SetInterimApproverInExpenseReport(ExpenseReportHeader, InterimApprover);
        LogInterimApproverAssigned(ExpenseReportHeader, InterimApprover, ActorExpenseUserNo, ActorRole);
    end;

    /// <summary>
    /// Returns whether an interim approver can be assigned to the expense report in its current status.
    /// </summary>
    /// <param name="ExpenseReportHeader">The expense report to check.</param>
    /// <returns>True before submission (Released) and while the report is Pending Approval.</returns>
    internal procedure CanAssignInterimApprover(ExpenseReportHeader: Record "Expense Report Header"): Boolean
    begin
        exit(ExpenseReportHeader.Status in [
            ExpenseReportHeader.Status::Released,
            ExpenseReportHeader.Status::"Pending Approval"]);
    end;

    /// <summary>
    /// Returns whether submitters can assign or change the interim approver on their expense reports.
    /// </summary>
    /// <returns>True when the agent, interim approvers, and interim approver changes are enabled in the Expense Agent Setup.</returns>
    internal procedure IsInterimApproverChangeAllowed(): Boolean
    var
        ExpenseAgentSetup: Record "Expense Agent Setup";
    begin
        if not ExpenseAgentSetup.Get() then
            exit(false);
        exit(ExpenseAgentSetup."Enable Agent" and ExpenseAgentSetup."Allow Interim Approvers" and ExpenseAgentSetup."Allow Change Interim Approver");
    end;

    /// <summary>
    /// Returns the interim approver configured in the Expense Approval Setup for the owner of the expense report.
    /// </summary>
    /// <param name="ExpenseReportHeader">The expense report with the owner and final approver set.</param>
    /// <returns>The configured interim approver, or blank when the agent or interim approvers are disabled, none is configured, or it is the owner or the final approver.</returns>
    internal procedure GetInterimApproverNoFromSetup(ExpenseReportHeader: Record "Expense Report Header"): Code[20]
    var
        ExpenseAgentSetup: Record "Expense Agent Setup";
        ExpenseApprovalSetup: Record "Expense Approval Setup";
    begin
        if ExpenseReportHeader."Expense User No." = '' then
            exit('');

        ExpenseAgentSetup.GetRecordOnce();
        if not (ExpenseAgentSetup."Enable Agent" and ExpenseAgentSetup."Allow Interim Approvers") then
            exit('');

        ExpenseApprovalSetup.SetLoadFields("Exp. Rep. Interim Approver No.");
        if not ExpenseApprovalSetup.Get(ExpenseReportHeader."Expense User No.") then
            exit('');

        if (ExpenseApprovalSetup."Exp. Rep. Interim Approver No." = ExpenseReportHeader."Expense User No.") or
           (ExpenseApprovalSetup."Exp. Rep. Interim Approver No." = ExpenseReportHeader."Final Approver No.")
        then
            exit('');

        exit(ExpenseApprovalSetup."Exp. Rep. Interim Approver No.");
    end;

    // Resolves the interim approver on submission and applies an active alternate for it. When changing the interim approver is allowed, the primary
    // interim approver already on the report is used; otherwise it is taken from the Expense Approval Setup again.
    // The interim approver is cleared when it is the report owner or final approver, or is not eligible to approve.
    // Returns true when the resolved assignment needs an activity log entry.
    local procedure AssignInterimApproverFromSetup(var ExpenseReportHeader: Record "Expense Report Header"): Boolean
    var
        ExpenseAgentSetup: Record "Expense Agent Setup";
        InterimApprover: Record "Expense User";
        PrimaryInterimApproverNo: Code[20];
        AlternateInterimApproverNo: Code[20];
        PreviousInterimApproverNo: Code[20];
    begin
        ExpenseAgentSetup.GetRecordOnce();
        if not (ExpenseAgentSetup."Enable Agent" and ExpenseAgentSetup."Allow Interim Approvers") then
            exit(false);

        PreviousInterimApproverNo := ExpenseReportHeader."Interim Approver No.";
        if ExpenseAgentSetup."Allow Change Interim Approver" and (PreviousInterimApproverNo <> '') then
            PrimaryInterimApproverNo := GetPrimaryInterimApproverNo(ExpenseReportHeader)
        else
            PrimaryInterimApproverNo := GetInterimApproverNoFromSetup(ExpenseReportHeader);

        ExpenseReportHeader."Interim Approver No." := '';
        ExpenseReportHeader."Primary Interim Approver No." := '';

        if PrimaryInterimApproverNo = '' then
            exit(false);

        if (PrimaryInterimApproverNo = ExpenseReportHeader."Expense User No.") or
           (PrimaryInterimApproverNo = ExpenseReportHeader."Final Approver No.")
        then
            exit(false);

        if not InterimApprover.Get(PrimaryInterimApproverNo) then
            exit(false);

        if not IsApproverEligible(InterimApprover) then
            exit(false);

        AlternateInterimApproverNo := GetActiveAlternateApproverNo(PrimaryInterimApproverNo, WorkDate());
        if (AlternateInterimApproverNo <> '') and
           (AlternateInterimApproverNo <> ExpenseReportHeader."Expense User No.") and
           (AlternateInterimApproverNo <> ExpenseReportHeader."Final Approver No.")
        then begin
            ExpenseReportHeader."Primary Interim Approver No." := PrimaryInterimApproverNo;
            ExpenseReportHeader."Interim Approver No." := AlternateInterimApproverNo;
        end else
            ExpenseReportHeader."Interim Approver No." := PrimaryInterimApproverNo;

        if ExpenseReportHeader."Interim Approver No." <> PreviousInterimApproverNo then
            exit(true);

        // An unchanged approver prefilled from setup has not been logged yet; manual assignments and earlier submissions have.
        exit(not HasInterimApproverAssignedEntry(ExpenseReportHeader));
    end;

    local procedure HasInterimApproverAssignedEntry(ExpenseReportHeader: Record "Expense Report Header"): Boolean
    var
        ExpenseActivityLogEntry: Record "Expense Activity Log Entry";
    begin
        ExpenseActivityLogEntry.SetRange("Subject Table ID", Database::"Expense Report Header");
        ExpenseActivityLogEntry.SetRange("Subject System ID", ExpenseReportHeader.SystemId);
        ExpenseActivityLogEntry.SetRange("Event Type", Enum::"Expense Activity Event Type"::InterimApproverAssigned);
        exit(not ExpenseActivityLogEntry.IsEmpty());
    end;

    // Logs the interim approver resolved on submission as a system assignment. When it is an alternate, the comment names
    // the primary interim approver it covers, so a substituted submitter choice is not reported as coming from the setup.
    local procedure LogInterimApproverAssignedOnSubmit(ExpenseReportHeader: Record "Expense Report Header")
    var
        InterimApprover: Record "Expense User";
        PrimaryInterimApprover: Record "Expense User";
        ExpenseActivityLogMgt: Codeunit "Expense Activity Log Mgt.";
        LogComment: Text;
    begin
        if not InterimApprover.Get(ExpenseReportHeader."Interim Approver No.") then
            exit;

        if (ExpenseReportHeader."Primary Interim Approver No." <> '') and
           PrimaryInterimApprover.Get(ExpenseReportHeader."Primary Interim Approver No.")
        then
            LogComment := StrSubstNo(
                InterimAlternateAssignedCommentTxt,
                InterimApprover."No.", InterimApprover.Name,
                PrimaryInterimApprover."No.", PrimaryInterimApprover.Name)
        else
            LogComment := StrSubstNo(InterimApproverAssignedCommentTxt, InterimApprover."No.", InterimApprover.Name);

        ExpenseActivityLogMgt.LogExpenseReportEventByBCUser(
            ExpenseReportHeader,
            Enum::"Expense Activity Event Type"::InterimApproverAssigned,
            Enum::"Expense Activity Actor Role"::Administrator,
            LogComment);
    end;

    local procedure CheckInterimApproverConflict(ExpenseReportHeader: Record "Expense Report Header"; InterimApproverExpenseUserNo: Code[20])
    begin
        if InterimApproverExpenseUserNo = ExpenseReportHeader."Expense User No." then
            Error(InterimApproverConflictErr, ExpenseReportHeader.FieldCaption("Interim Approver No."), ExpenseReportHeader.FieldCaption("Expense User No."), ExpenseReportHeader."Expense User No.");

        if InterimApproverExpenseUserNo = ExpenseReportHeader."Final Approver No." then
            Error(InterimApproverConflictErr, ExpenseReportHeader.FieldCaption("Interim Approver No."), ExpenseReportHeader.FieldCaption("Final Approver No."), ExpenseReportHeader."Final Approver No.");
    end;

    procedure AssignAlternateApprover(var ExpenseReportHeader: Record "Expense Report Header"; NewApproverExpenseUserNo: Code[20]; ActorExpenseUserNo: Code[20])
    var
        AlternateApprover: Record "Expense User";
        ActorRole: Enum "Expense Activity Actor Role";
    begin
        if not (ExpenseReportHeader.Status in [ExpenseReportHeader.Status::"Pending Approval", ExpenseReportHeader.Status::"Interim Approved"]) then
            Error(AlternateApproverStatusErr, Format(ExpenseReportHeader.Status::"Pending Approval"), Format(ExpenseReportHeader.Status::"Interim Approved"));

        if NewApproverExpenseUserNo = '' then
            Error(AlternateApproverRequiredErr);

        if (NewApproverExpenseUserNo = ExpenseReportHeader."Expense User No.") or
           (NewApproverExpenseUserNo = ExpenseReportHeader."Final Approver No.") or
           (NewApproverExpenseUserNo = GetPrimaryFinalApproverNo(ExpenseReportHeader)) then
            Error(AlternateApproverConflictErr);

        if IsSameAsInterimApprover(ExpenseReportHeader, NewApproverExpenseUserNo) then
            Error(AlternateApproverInterimConflictErr);

        if (ActorExpenseUserNo <> '') and (ActorExpenseUserNo <> ExpenseReportHeader."Expense User No.") then
            Error(AlternateApproverActorErr);

        AlternateApprover.Get(NewApproverExpenseUserNo);
        ValidateAlternateApprover(ExpenseReportHeader, AlternateApprover);
        SetAlternateApproverInExpenseReport(ExpenseReportHeader, AlternateApprover);
        if ActorExpenseUserNo <> '' then
            ActorRole := Enum::"Expense Activity Actor Role"::Submitter
        else
            if ExpenseReportHeader."Expense User No." = GetExpenseUserNo() then
                ActorRole := Enum::"Expense Activity Actor Role"::Submitter
            else
                ActorRole := Enum::"Expense Activity Actor Role"::Administrator;

        LogAlternateApproverAssigned(ExpenseReportHeader, AlternateApprover, ActorExpenseUserNo, ActorRole);
    end;

    procedure AssignAlternateApprover(var ExpenseReportHeader: Record "Expense Report Header"; ActorExpenseUserNo: Code[20])
    var
        AlternateApproverExpenseUserNo: Code[20];
    begin
        AlternateApproverExpenseUserNo := GetActiveAlternateApproverNo(GetPrimaryFinalApproverNo(ExpenseReportHeader), WorkDate());
        if AlternateApproverExpenseUserNo = '' then
            Error(NoActiveAlternateApproverForDateErr, GetPrimaryFinalApproverNo(ExpenseReportHeader), WorkDate());

        AssignAlternateApprover(ExpenseReportHeader, AlternateApproverExpenseUserNo, ActorExpenseUserNo);
    end;

    internal procedure AssignActiveAlternateApproverForExpenseReport(var ExpenseReportHeader: Record "Expense Report Header")
    var
        PrimaryInterimApproverNo: Code[20];
        InterimAlternateApproverNo: Code[20];
        FinalAlternateApproverNo: Code[20];
    begin
        if not (ExpenseReportHeader.Status in [ExpenseReportHeader.Status::"Pending Approval", ExpenseReportHeader.Status::"Interim Approved"]) then
            exit;

        RevertEndedInterimCoverage(ExpenseReportHeader);
        RevertEndedFinalCoverage(ExpenseReportHeader);

        if (ExpenseReportHeader.Status = ExpenseReportHeader.Status::"Pending Approval") and (ExpenseReportHeader."Interim Approver No." <> '') then begin
            PrimaryInterimApproverNo := GetPrimaryInterimApproverNo(ExpenseReportHeader);
            InterimAlternateApproverNo := GetActiveAlternateApproverNo(PrimaryInterimApproverNo, WorkDate());
            if (InterimAlternateApproverNo <> '') and
               (InterimAlternateApproverNo <> ExpenseReportHeader."Interim Approver No.") and
               (InterimAlternateApproverNo <> ExpenseReportHeader."Expense User No.") and
               (InterimAlternateApproverNo <> ExpenseReportHeader."Final Approver No.")
            then
                AssignInterimApprover(ExpenseReportHeader, PrimaryInterimApproverNo, '', Enum::"Expense Activity Actor Role"::Administrator);
        end;

        FinalAlternateApproverNo := GetActiveAlternateApproverNo(GetPrimaryFinalApproverNo(ExpenseReportHeader), WorkDate());
        if (FinalAlternateApproverNo <> '') and
           (FinalAlternateApproverNo <> ExpenseReportHeader."Expense User No.") and
           (FinalAlternateApproverNo <> ExpenseReportHeader."Interim Approver No.") and
           (FinalAlternateApproverNo <> ExpenseReportHeader."Alternate Approver No.")
        then begin
            CheckAndAssignAlternateApproval(ExpenseReportHeader);
            ExpenseReportHeader.Modify(true);
        end;
    end;

    local procedure SetAlternateApproverInExpenseReport(var ExpenseReportHeader: Record "Expense Report Header"; AlternateApprover: Record "Expense User")
    var
        InterimApprover: Record "Expense User";
    begin
        ExpenseReportHeader."Primary Final Approver No." := GetPrimaryFinalApproverNo(ExpenseReportHeader);
        ExpenseReportHeader."Alternate Approver No." := AlternateApprover."No.";

        if (ExpenseReportHeader.Status = ExpenseReportHeader.Status::"Pending Approval") and
            TryGetEligibleInterimApprover(ExpenseReportHeader, InterimApprover)
        then begin
            ExpenseReportHeader."Final Approver No." := AlternateApprover."No.";
            ExpenseReportHeader."Approver Expense User No." := InterimApprover."No.";
            ExpenseReportHeader."Approver Expense User ID" := InterimApprover."User Id For Approvals";
        end else begin
            ExpenseReportHeader."Final Approver No." := AlternateApprover."No.";
            ExpenseReportHeader."Approver Expense User No." := AlternateApprover."No.";
            ExpenseReportHeader."Approver Expense User ID" := AlternateApprover."User Id For Approvals";
        end;

        ExpenseReportHeader.Modify(true);
    end;

    local procedure LogAlternateApproverAssigned(ExpenseReportHeader: Record "Expense Report Header"; AlternateApprover: Record "Expense User"; ActorExpenseUserNo: Code[20]; ActorRole: Enum "Expense Activity Actor Role")
    var
        ExpenseActivityLogMgt: Codeunit "Expense Activity Log Mgt.";
        LogComment: Text;
    begin
        LogComment := StrSubstNo(AlternateApproverAssignedCommentTxt, AlternateApprover."No.", AlternateApprover.Name);
        if ActorExpenseUserNo <> '' then
            LogExpenseReportEvent(
                ExpenseReportHeader,
                Enum::"Expense Activity Event Type"::AlternateApproverAssigned,
                ActorRole,
                ActorExpenseUserNo,
                LogComment)
        else
            ExpenseActivityLogMgt.LogExpenseReportEventByBCUser(
                ExpenseReportHeader,
                Enum::"Expense Activity Event Type"::AlternateApproverAssigned,
                ActorRole,
                LogComment);
    end;

    local procedure ClearInterimApproverWhenDisabled(var ExpenseReportHeader: Record "Expense Report Header")
    var
        ExpenseAgentSetup: Record "Expense Agent Setup";
    begin
        ExpenseAgentSetup.GetRecordOnce();
        if ExpenseAgentSetup."Allow Interim Approvers" then
            exit;

        Clear(ExpenseReportHeader."Interim Approver No.");
        Clear(ExpenseReportHeader."Primary Interim Approver No.");
    end;

    local procedure SetInterimApproverInExpenseReport(var ExpenseReportHeader: Record "Expense Report Header"; InterimApprover: Record "Expense User")
    begin
        ExpenseReportHeader."Interim Approver No." := InterimApprover."No.";
        if ExpenseReportHeader.Status = ExpenseReportHeader.Status::"Pending Approval" then begin
            ExpenseReportHeader."Approver Expense User No." := InterimApprover."No.";
            ExpenseReportHeader."Approver Expense User ID" := InterimApprover."User Id For Approvals";
        end;
        ExpenseReportHeader.Modify(true);
    end;

    local procedure LogInterimApproverAssigned(ExpenseReportHeader: Record "Expense Report Header"; InterimApprover: Record "Expense User"; ActorExpenseUserNo: Code[20]; ActorRole: Enum "Expense Activity Actor Role")
    var
        ExpenseActivityLogMgt: Codeunit "Expense Activity Log Mgt.";
        LogComment: Text;
    begin
        LogComment := StrSubstNo(InterimApproverAssignedCommentTxt, InterimApprover."No.", InterimApprover.Name);
        if ActorExpenseUserNo <> '' then
            LogExpenseReportEvent(
                ExpenseReportHeader,
                Enum::"Expense Activity Event Type"::InterimApproverAssigned,
                ActorRole,
                ActorExpenseUserNo,
                LogComment)
        else
            ExpenseActivityLogMgt.LogExpenseReportEventByBCUser(
                ExpenseReportHeader,
                Enum::"Expense Activity Event Type"::InterimApproverAssigned,
                ActorRole,
                LogComment);
    end;

    internal procedure IsApproverEligible(ExpenseUser: Record "Expense User"): Boolean
    begin
        exit(ExpenseUser."Can Approve" and (ExpenseUser."User Id For Approvals" <> ''));
    end;

    // Starts the two-stage flow at an assigned interim on submit, resubmit, or reopen (no-op when no interim is set).
    local procedure RouteToInterimIfAssigned(var ExpenseReportHeader: Record "Expense Report Header")
    var
        InterimApprover: Record "Expense User";
    begin
        if ExpenseReportHeader."Interim Approver No." = '' then
            exit;

        CheckInterimApproverConflict(ExpenseReportHeader, ExpenseReportHeader."Interim Approver No.");

        InterimApprover.Get(ExpenseReportHeader."Interim Approver No.");
        if not IsApproverEligible(InterimApprover) then
            exit; // interim no longer qualifies; leave the final approver as the active approver

        ExpenseReportHeader."Approver Expense User No." := InterimApprover."No.";
        ExpenseReportHeader."Approver Expense User ID" := InterimApprover."User Id For Approvals";
    end;

    local procedure ShouldRouteToFinalApprover(ExpenseReportHeader: Record "Expense Report Header"): Boolean
    begin
        exit(
            (ExpenseReportHeader."Interim Approver No." <> '') and
            (ExpenseReportHeader."Approver Expense User No." = ExpenseReportHeader."Interim Approver No.") and
            (ExpenseReportHeader."Final Approver No." <> '') and
            (ExpenseReportHeader."Final Approver No." <> ExpenseReportHeader."Interim Approver No."));
    end;

    local procedure SetApproverBasedOnApprovalLimit(var ExpenseReportHeader: Record "Expense Report Header")
    var
        ApproverExpenseUser: Record "Expense User";
        NextApproverNo: Code[20];
        ProcessedApproverNos: List of [Code[20]];
    begin
        ExpenseReportHeader."Alternate Approver No." := '';
        ExpenseReportHeader."Primary Final Approver No." := '';
        ApproverExpenseUser.Get(ExpenseReportHeader."Approver Expense User No.");
        ExpenseReportHeader.CalcFields("Amount (LCY)");

        if CanOwnerApproveOwnReport(ExpenseReportHeader) then
            ApproverExpenseUser.Get(ExpenseReportHeader."Expense User No.");

        while not ApproverExpenseUser."Unlimited Approval" and (ExpenseReportHeader."Amount (LCY)" > ApproverExpenseUser."Approval Limit (LCY)") do begin
            ProcessedApproverNos.Add(ApproverExpenseUser."No.");
            NextApproverNo := GetNextApproverNo(ApproverExpenseUser."No.");
            if (NextApproverNo = '') or ProcessedApproverNos.Contains(NextApproverNo) then
                Error(ApproverRequiredErr, ExpenseReportHeader."No.", ApproverExpenseUser.FieldCaption("Approval Limit (LCY)"), ApproverExpenseUser."No.");

            ApproverExpenseUser.Get(NextApproverNo);
            if not ApproverExpenseUser."Can Approve" then
                Error(ApproverMustBeEnabledInExpenseUserErr, ApproverExpenseUser.FieldCaption("Can Approve"), ApproverExpenseUser.TableCaption());
        end;

        ApproverExpenseUser.TestField("User Id For Approvals");

        ExpenseReportHeader."Final Approver No." := ApproverExpenseUser."No.";
        ExpenseReportHeader."Approver Expense User No." := ApproverExpenseUser."No.";
        ExpenseReportHeader."Approver Expense User ID" := ApproverExpenseUser."User Id For Approvals";
    end;

    // An approver-capable owner approves their own report when it fits within their own limit; otherwise the configured approver chain applies.
    local procedure CanOwnerApproveOwnReport(ExpenseReportHeader: Record "Expense Report Header"): Boolean
    var
        OwnerExpenseUser: Record "Expense User";
    begin
        OwnerExpenseUser.Get(ExpenseReportHeader."Expense User No.");
        if not IsApproverEligible(OwnerExpenseUser) then
            exit(false);

        exit(OwnerExpenseUser."Unlimited Approval" or (ExpenseReportHeader."Amount (LCY)" <= OwnerExpenseUser."Approval Limit (LCY)"));
    end;

    local procedure CheckAndAssignAlternateApproval(var ExpenseReportHeader: Record "Expense Report Header")
    var
        AlternateApprover: Record "Expense User";
        InterimApprover: Record "Expense User";
        AlternateApproverExpenseUserNo: Code[20];
    begin
        AlternateApproverExpenseUserNo := GetActiveAlternateApproverNo(GetPrimaryFinalApproverNo(ExpenseReportHeader), WorkDate());
        if AlternateApproverExpenseUserNo = '' then
            exit;

        if IsSameAsInterimApprover(ExpenseReportHeader, AlternateApproverExpenseUserNo) then
            exit;

        AlternateApprover.Get(AlternateApproverExpenseUserNo);
        ValidateAlternateApprover(ExpenseReportHeader, AlternateApprover);
        ExpenseReportHeader."Primary Final Approver No." := GetPrimaryFinalApproverNo(ExpenseReportHeader);
        ExpenseReportHeader."Alternate Approver No." := AlternateApprover."No.";

        if (ExpenseReportHeader.Status <> ExpenseReportHeader.Status::"Interim Approved") and
            TryGetEligibleInterimApprover(ExpenseReportHeader, InterimApprover)
        then begin
            ExpenseReportHeader."Final Approver No." := AlternateApprover."No.";
            ExpenseReportHeader."Approver Expense User No." := InterimApprover."No.";
            ExpenseReportHeader."Approver Expense User ID" := InterimApprover."User Id For Approvals";
        end else begin
            ExpenseReportHeader."Final Approver No." := AlternateApprover."No.";
            ExpenseReportHeader."Approver Expense User No." := AlternateApprover."No.";
            ExpenseReportHeader."Approver Expense User ID" := AlternateApprover."User Id For Approvals";
        end;

        LogAlternateApproverAssigned(ExpenseReportHeader, AlternateApprover, '', Enum::"Expense Activity Actor Role"::Administrator);
    end;

    local procedure GetPrimaryFinalApproverNo(ExpenseReportHeader: Record "Expense Report Header"): Code[20]
    begin
        if ExpenseReportHeader."Primary Final Approver No." <> '' then
            exit(ExpenseReportHeader."Primary Final Approver No.");

        exit(ExpenseReportHeader."Final Approver No.");
    end;

    local procedure GetPrimaryInterimApproverNo(ExpenseReportHeader: Record "Expense Report Header"): Code[20]
    begin
        if ExpenseReportHeader."Primary Interim Approver No." <> '' then
            exit(ExpenseReportHeader."Primary Interim Approver No.");

        exit(ExpenseReportHeader."Interim Approver No.");
    end;

    internal procedure IsCoverageEnded(PrimaryApproverNo: Code[20]; AlternateApproverNo: Code[20]): Boolean
    var
        ExpenseAlternateApprover: Record "Expense Alternate Approver";
    begin
        ExpenseAlternateApprover.SetRange("Primary Approver No.", PrimaryApproverNo);
        ExpenseAlternateApprover.SetRange("Alternate Approver No.", AlternateApproverNo);
        if not ExpenseAlternateApprover.FindSet() then
            exit(false);

        repeat
            if ExpenseAlternateApprover.IsActive(WorkDate()) then
                exit(false);
        until ExpenseAlternateApprover.Next() = 0;

        exit(true);
    end;

    local procedure RevertEndedFinalCoverage(var ExpenseReportHeader: Record "Expense Report Header")
    var
        PrimaryApprover: Record "Expense User";
        InterimApprover: Record "Expense User";
    begin
        if (ExpenseReportHeader."Alternate Approver No." = '') or (ExpenseReportHeader."Primary Final Approver No." = '') then
            exit;

        if not IsCoverageEnded(ExpenseReportHeader."Primary Final Approver No.", ExpenseReportHeader."Alternate Approver No.") then
            exit;

        if not PrimaryApprover.Get(ExpenseReportHeader."Primary Final Approver No.") then
            exit;

        if not IsApproverEligible(PrimaryApprover) then
            exit;

        ExpenseReportHeader."Final Approver No." := PrimaryApprover."No.";
        ExpenseReportHeader."Alternate Approver No." := '';
        ExpenseReportHeader."Primary Final Approver No." := '';

        if not ((ExpenseReportHeader.Status = ExpenseReportHeader.Status::"Pending Approval") and
                TryGetEligibleInterimApprover(ExpenseReportHeader, InterimApprover))
        then begin
            ExpenseReportHeader."Approver Expense User No." := PrimaryApprover."No.";
            ExpenseReportHeader."Approver Expense User ID" := PrimaryApprover."User Id For Approvals";
        end;

        ExpenseReportHeader.Modify(true);
        LogApproverReverted(ExpenseReportHeader, FinalApproverRevertedCommentTxt, PrimaryApprover);
    end;

    local procedure RevertEndedInterimCoverage(var ExpenseReportHeader: Record "Expense Report Header")
    var
        PrimaryInterimApprover: Record "Expense User";
    begin
        if ExpenseReportHeader.Status <> ExpenseReportHeader.Status::"Pending Approval" then
            exit;

        if (ExpenseReportHeader."Interim Approver No." = '') or (ExpenseReportHeader."Primary Interim Approver No." = '') then
            exit;

        if not IsCoverageEnded(ExpenseReportHeader."Primary Interim Approver No.", ExpenseReportHeader."Interim Approver No.") then
            exit;

        if not PrimaryInterimApprover.Get(ExpenseReportHeader."Primary Interim Approver No.") then
            exit;

        if not IsApproverEligible(PrimaryInterimApprover) then
            exit;

        if (PrimaryInterimApprover."No." = ExpenseReportHeader."Expense User No.") or
           (PrimaryInterimApprover."No." = ExpenseReportHeader."Final Approver No.")
        then
            exit;

        ExpenseReportHeader."Primary Interim Approver No." := '';
        SetInterimApproverInExpenseReport(ExpenseReportHeader, PrimaryInterimApprover);
        LogApproverReverted(ExpenseReportHeader, InterimApproverRevertedCommentTxt, PrimaryInterimApprover);
    end;

    local procedure LogApproverReverted(ExpenseReportHeader: Record "Expense Report Header"; CommentLbl: Text; ReturnedApprover: Record "Expense User")
    var
        ExpenseActivityLogMgt: Codeunit "Expense Activity Log Mgt.";
    begin
        ExpenseActivityLogMgt.LogExpenseReportEventByBCUser(
            ExpenseReportHeader,
            Enum::"Expense Activity Event Type"::AlternateApproverReverted,
            Enum::"Expense Activity Actor Role"::Administrator,
            StrSubstNo(CommentLbl, ReturnedApprover."No.", ReturnedApprover.Name));
    end;

    internal procedure GetActiveAlternateApproverNo(PrimaryApproverNo: Code[20]; ReferenceDate: Date): Code[20]
    var
        ExpenseAlternateApprover: Record "Expense Alternate Approver";
        AlternateApprover: Record "Expense User";
    begin
        if PrimaryApproverNo = '' then
            exit('');

        ExpenseAlternateApprover.SetRange("Primary Approver No.", PrimaryApproverNo);
        if ExpenseAlternateApprover.FindSet() then
            repeat
                if ExpenseAlternateApprover.IsActive(ReferenceDate) then begin
                    AlternateApprover.Get(ExpenseAlternateApprover."Alternate Approver No.");
                    if IsApproverEligible(AlternateApprover) then
                        exit(AlternateApprover."No.");
                end;
            until ExpenseAlternateApprover.Next() = 0;

        exit('');
    end;

    internal procedure GetNextApproverNo(CurrentApproverNo: Code[20]): Code[20]
    var
        ExpenseUser: Record "Expense User";
        ExpenseApprovalSetup: Record "Expense Approval Setup";
        ExpenseAgentSetup: Record "Expense Agent Setup";
    begin
        if ExpenseApprovalSetup.Get(CurrentApproverNo) and
           (ExpenseApprovalSetup."Approver No." <> '') and
           (ExpenseApprovalSetup."Approver No." <> CurrentApproverNo)
        then
            exit(ExpenseApprovalSetup."Approver No.");

        ExpenseAgentSetup.GetRecordOnce();
        if ExpenseUser.Get(ExpenseAgentSetup."Default Approver No.") and ExpenseUser."Unlimited Approval" then
            exit(ExpenseAgentSetup."Default Approver No.");
    end;

    local procedure RouteToFinalApprover(var ExpenseReportHeader: Record "Expense Report Header"; InterimApproverExpenseUserNo: Code[20])
    var
        FinalApprover: Record "Expense User";
    begin
        ExpenseReportHeader.Status := ExpenseReportHeader.Status::"Interim Approved";

        FinalApprover.Get(ExpenseReportHeader."Final Approver No.");
        CheckApproverPermissions(FinalApprover);
        ExpenseReportHeader."Approver Expense User No." := FinalApprover."No.";
        ExpenseReportHeader."Approver Expense User ID" := FinalApprover."User Id For Approvals";
        ExpenseReportHeader.Modify(true);
        LogInterimApproved(ExpenseReportHeader, InterimApproverExpenseUserNo);
    end;

    local procedure ValidateAlternateApprover(ExpenseReportHeader: Record "Expense Report Header"; AlternateApprover: Record "Expense User")
    begin
        if (AlternateApprover."No." = ExpenseReportHeader."Expense User No.") or
           (AlternateApprover."No." = ExpenseReportHeader."Final Approver No.") then
            Error(AlternateApproverConflictErr);

        if IsSameAsInterimApprover(ExpenseReportHeader, AlternateApprover."No.") then
            Error(AlternateApproverInterimConflictErr);

        CheckApproverPermissions(AlternateApprover);
    end;

    local procedure IsSameAsInterimApprover(ExpenseReportHeader: Record "Expense Report Header"; AlternateApproverNo: Code[20]): Boolean
    begin
        exit((AlternateApproverNo <> '') and
             (ExpenseReportHeader."Interim Approver No." <> '') and
             (AlternateApproverNo = ExpenseReportHeader."Interim Approver No."));
    end;

    local procedure TryGetEligibleInterimApprover(ExpenseReportHeader: Record "Expense Report Header"; var InterimApprover: Record "Expense User"): Boolean
    begin
        if ExpenseReportHeader."Interim Approver No." = '' then
            exit(false);

        if ExpenseReportHeader."Interim Approver No." = ExpenseReportHeader."Final Approver No." then
            exit(false);

        if not InterimApprover.Get(ExpenseReportHeader."Interim Approver No.") then
            exit(false);

        exit(IsApproverEligible(InterimApprover));
    end;

    local procedure LogInterimApproved(ExpenseReportHeader: Record "Expense Report Header"; InterimApproverExpenseUserNo: Code[20])
    begin
        LogExpenseReportEvent(
            ExpenseReportHeader,
            Enum::"Expense Activity Event Type"::InterimApproved,
            Enum::"Expense Activity Actor Role"::Approver,
            InterimApproverExpenseUserNo,
            '');
    end;

    local procedure CheckActorIsNotInterimApprover(ExpenseReportHeader: Record "Expense Report Header"; ActingApproverExpenseUserNo: Code[20])
    begin
        if ExpenseReportHeader.Status <> ExpenseReportHeader.Status::"Interim Approved" then
            exit;

        if ActingApproverExpenseUserNo = '' then
            exit;

        if ActingApproverExpenseUserNo = ExpenseReportHeader."Interim Approver No." then
            Error(InterimApproverCannotFinalizeErr, ExpenseReportHeader.FieldCaption("Interim Approver No."), ExpenseReportHeader."Interim Approver No.");
    end;

    local procedure CheckActorIsActiveApprover(ExpenseReportHeader: Record "Expense Report Header"; ActingApproverExpenseUserNo: Code[20])
    begin
        if ExpenseReportHeader."Interim Approver No." = '' then
            exit;

        if ActingApproverExpenseUserNo = '' then
            exit;

        if ActingApproverExpenseUserNo <> ExpenseReportHeader."Approver Expense User No." then
            Error(ActorNotActiveApproverErr, ExpenseReportHeader."Approver Expense User No.");
    end;

    local procedure CheckApproverApprovalLimit(ExpenseReportHeader: Record "Expense Report Header"; ApproverExpenseUserNo: Code[20])
    var
        ApproverExpenseUser: Record "Expense User";
    begin
        if (ExpenseReportHeader."Interim Approver No." = ApproverExpenseUserNo) or (ExpenseReportHeader."Alternate Approver No." = ApproverExpenseUserNo) then
            exit;

        ApproverExpenseUser.Get(ApproverExpenseUserNo);
        if ApproverExpenseUser."Unlimited Approval" then
            exit;

        ExpenseReportHeader.CalcFields("Amount (LCY)");
        if ExpenseReportHeader."Amount (LCY)" > ApproverExpenseUser."Approval Limit (LCY)" then
            Error(ApproverApprovalLimitErr, ExpenseReportHeader."No.", ApproverExpenseUser.FieldCaption("Approval Limit (LCY)"), ApproverExpenseUser."No.");
    end;

    local procedure SetApprovalStatusInExpenseReport(var ExpenseReportHeader: Record "Expense Report Header"; ExpenseReportStatus: Enum "Expense Report Status"; ApproverExpenseUserNo: Code[20]; ApproverUserId: Code[50])
    begin
        ExpenseReportHeader.Status := ExpenseReportStatus;
        ExpenseReportHeader."Approved/Rejected By" := ApproverUserId;
        ExpenseReportHeader."Approved/Rejected Exp.User No." := ApproverExpenseUserNo;
        ExpenseReportHeader."Approved/Rejected DateTime" := CurrentDateTime();
        ExpenseReportHeader.Modify(true);
    end;

    local procedure SetApprovalStatusToPendingApprovalInExpenseReport(var ExpenseReportHeader: Record "Expense Report Header"; SubmitterExpenseUserNo: Code[20]; SubmitterUserId: Code[50])
    begin
        ExpenseReportHeader.Status := ExpenseReportHeader.Status::"Pending Approval";
        ExpenseReportHeader."Submission DateTime" := CurrentDateTime();
        ExpenseReportHeader."Submitter Expense User No." := SubmitterExpenseUserNo;
        ExpenseReportHeader."Submitter Expense User Id" := SubmitterUserId;
        ExpenseReportHeader.Modify(true);
    end;

    local procedure UpdateApproverComment(var ExpenseReportHeader: Record "Expense Report Header"; Comment: Text)
    var
        OutStream: OutStream;
    begin
        Clear(ExpenseReportHeader."Approver Comment");
        ExpenseReportHeader."Approver Comment".CreateOutStream(OutStream, TextEncoding::UTF8);
        OutStream.WriteText(Comment);
    end;

    local procedure UpdateSubmitterComment(var ExpenseReportHeader: Record "Expense Report Header"; Comment: Text)
    var
        OutStream: OutStream;
    begin
        Clear(ExpenseReportHeader."Submitter Comment");
        ExpenseReportHeader."Submitter Comment".CreateOutStream(OutStream, TextEncoding::UTF8);
        OutStream.WriteText(Comment);
    end;

    local procedure LogExpenseReportSubmission(ExpenseReportHeader: Record "Expense Report Header"; SubmitterExpenseUserNo: Code[20]; IsResubmission: Boolean; EventComment: Text)
    var
        ExpenseActivityLogMgt: Codeunit "Expense Activity Log Mgt.";
        EventType: Enum "Expense Activity Event Type";
    begin
        // Start tracking with the earlier Created event, including reports first acted on after upgrade.
        if not ExpenseActivityLogMgt.HasEntriesForSource(Database::"Expense Report Header", ExpenseReportHeader.SystemId) then
            ExpenseActivityLogMgt.LogExpenseReportCreatedEvent(ExpenseReportHeader);

        if IsResubmission then
            EventType := EventType::Resubmitted
        else
            EventType := EventType::Submitted;

        ExpenseActivityLogMgt.LogExpenseReportEvent(
            ExpenseReportHeader,
            EventType,
            Enum::"Expense Activity Initiator"::User,
            Enum::"Expense Activity Actor Role"::Submitter,
            SubmitterExpenseUserNo,
            EventComment);
        ExpenseActivityLogMgt.LogPolicyEvaluationIfReady(ExpenseReportHeader);
    end;

    local procedure LogExpenseReportEvent(
        ExpenseReportHeader: Record "Expense Report Header";
        EventType: Enum "Expense Activity Event Type";
        ActorRole: Enum "Expense Activity Actor Role";
        ActorExpenseUserNo: Code[20];
        EventComment: Text
    )
    var
        ExpenseActivityLogMgt: Codeunit "Expense Activity Log Mgt.";
    begin
        ExpenseActivityLogMgt.LogExpenseReportEvent(
            ExpenseReportHeader,
            EventType,
            Enum::"Expense Activity Initiator"::User,
            ActorRole,
            ActorExpenseUserNo,
            EventComment);
    end;

    local procedure LogExpenseReportApproved(ExpenseReportHeader: Record "Expense Report Header"; ApproverExpenseUserNo: Code[20])
    begin
        LogExpenseReportEvent(
            ExpenseReportHeader,
            Enum::"Expense Activity Event Type"::Approved,
            Enum::"Expense Activity Actor Role"::Approver,
            ApproverExpenseUserNo,
            '');
    end;

    local procedure LogExpenseReportRejected(ExpenseReportHeader: Record "Expense Report Header"; ApproverExpenseUserNo: Code[20]; RejectReason: Text)
    begin
        LogExpenseReportEvent(
            ExpenseReportHeader,
            Enum::"Expense Activity Event Type"::Rejected,
            Enum::"Expense Activity Actor Role"::Approver,
            ApproverExpenseUserNo,
            RejectReason);
    end;

    local procedure LogExpenseReportRecalled(ExpenseReportHeader: Record "Expense Report Header"; SubmitterExpenseUserNo: Code[20])
    begin
        LogExpenseReportEvent(
            ExpenseReportHeader,
            Enum::"Expense Activity Event Type"::Recalled,
            Enum::"Expense Activity Actor Role"::Submitter,
            SubmitterExpenseUserNo,
            '');
    end;

    local procedure LogExpenseReportRecalledByAdministrator(ExpenseReportHeader: Record "Expense Report Header")
    var
        ExpenseActivityLogMgt: Codeunit "Expense Activity Log Mgt.";
    begin
        ExpenseActivityLogMgt.LogExpenseReportEventByBCUser(
            ExpenseReportHeader,
            Enum::"Expense Activity Event Type"::Recalled,
            Enum::"Expense Activity Actor Role"::Administrator,
            '');
    end;

    local procedure GetRecallActorRole(ExpenseReportHeader: Record "Expense Report Header"): Enum "Expense Activity Actor Role"
    var
        ExpenseUser: Record "Expense User";
    begin
        if ExpenseReportHeader."Submitter Expense User Id" = UserId() then
            exit(Enum::"Expense Activity Actor Role"::Submitter);

        if IsApprovalAdministrator() then
            exit(Enum::"Expense Activity Actor Role"::Administrator);

        Error(NotAuthorizedToRecallExpReportErr, ExpenseUser.FieldCaption("Unlimited Approval"));
    end;

    internal procedure IsApprovalAdministrator(): Boolean
    var
        ExpenseUser: Record "Expense User";
    begin
        ExpenseUser.SetRange("User Id For Approvals", UserId());
        ExpenseUser.SetRange("Can Approve", true);
        ExpenseUser.SetRange("Unlimited Approval", true);
        exit(not ExpenseUser.IsEmpty());
    end;

    internal procedure GetCurrentExpenseUserForApproval(var ExpenseUser: Record "Expense User")
    begin
        ExpenseUser.SetRange("User Id For Approvals", UserId());
        if not ExpenseUser.FindFirst() then
            Error(CreateMissingExpenseUserErrorInfo());
    end;

    local procedure CreateMissingExpenseUserErrorInfo(): ErrorInfo
    var
        ExpenseUser: Record "Expense User";
        MissingExpenseUserErrorInfo: ErrorInfo;
    begin
        MissingExpenseUserErrorInfo.Title := MissingExpenseUserTitleTxt;
        MissingExpenseUserErrorInfo.DetailedMessage := MissingExpenseUserDetailedMessageTxt;
        MissingExpenseUserErrorInfo.ErrorType := ErrorType::Client;
        if ExpenseUser.ReadPermission() then begin
            MissingExpenseUserErrorInfo.Message := StrSubstNo(MissingExpenseUserErr, UserId());
            MissingExpenseUserErrorInfo.DataClassification := DataClassification::EndUserIdentifiableInformation;
            MissingExpenseUserErrorInfo.PageNo := Page::"Expense Users";
            MissingExpenseUserErrorInfo.AddNavigationAction(OpenExpenseUsersLbl);
        end else
            MissingExpenseUserErrorInfo.Message := MissingExpenseUserWithoutPermissionErr;
        exit(MissingExpenseUserErrorInfo);
    end;

    internal procedure NoExpenseLinesToProcess(ExpenseApprovalAction: Enum "Expense Approval Action")
    begin
        if not GuiAllowed() then
            exit;

        Error(NoExpenseReportLinesToProcessErr, ExpenseApprovalAction);
    end;

    internal procedure GetExpenseUserNo(): Code[20]
    var
        ExpenseUser: Record "Expense User";
    begin
        ExpenseUser.SetRange("User Id For Approvals", UserId());
        if not ExpenseUser.FindFirst() then
            Error(NotAuthorizedToOpenExpReportErr, ExpenseUser.FieldCaption("User Id For Approvals"), ExpenseUser.TableCaption());

        exit(ExpenseUser."No.");
    end;

    local procedure CheckApproverPermissions(ExpenseUser: Record "Expense User")
    begin
        if not ExpenseUser."Can Approve" then
            Error(ApproverMustBeEnabledInExpenseUserErr, ExpenseUser.FieldCaption("Can Approve"), ExpenseUser.TableCaption());

        if ExpenseUser."User Id For Approvals" = '' then
            Error(UserIdForApprovalMustNotBeBlankInExpenseUserErr, ExpenseUser.FieldCaption("User Id For Approvals"), ExpenseUser.TableCaption());
    end;

    local procedure CheckApproverPermissions(ExpenseReportHeader: Record "Expense Report Header")
    var
        ExpenseUser: Record "Expense User";
        ExpenseApprovalSetup: Record "Expense Approval Setup";
        ExpenseAgentSetup: Record "Expense Agent Setup";
    begin
        ExpenseUser.SetRange("User Id For Approvals", UserId());
        if not ExpenseUser.FindFirst() then
            Error(NotAuthorizedToOpenExpReportErr, ExpenseUser.FieldCaption("User Id For Approvals"), ExpenseUser.TableCaption());

        if ExpenseUser."Can Approve" then
            exit;

        ExpenseAgentSetup.GetRecordOnce();
        if ExpenseAgentSetup."Default Approver No." = ExpenseUser."No." then
            exit;

        ExpenseApprovalSetup.SetRange("Approver No.", ExpenseUser."No.");
        ExpenseApprovalSetup.SetRange("Expense User No.", ExpenseReportHeader."Expense User No.");
        if ExpenseApprovalSetup.IsEmpty() then
            Error(ExpenseApprovalSetupDoesNotExistErr, ExpenseApprovalSetup.TableCaption(), ExpenseApprovalSetup.GetFilters());
    end;

    procedure ConfirmAction(ActionType: Enum "Expense Approval Action"): Boolean
    begin
        exit(Confirm(GetConfirmInstructions(ActionType)));
    end;

    local procedure GetConfirmInstructions(ActionType: Enum "Expense Approval Action"): Text
    begin
        case ActionType of
            ActionType::Submit:
                exit(SubmitConfirmQst);
            ActionType::"Reopen Submitted":
                exit(ReopenConfirmQst);
            ActionType::"Reopen Approved":
                exit(ReopenApprovedConfirmQst);
            ActionType::Approve:
                exit(ApproveConfirmQst);
            ActionType::Reject:
                exit(RejectConfirmQst);
        end;
    end;
}
