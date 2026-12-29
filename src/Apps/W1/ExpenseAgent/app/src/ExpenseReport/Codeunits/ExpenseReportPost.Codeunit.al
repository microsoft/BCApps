// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.ExpenseAgent;

using Microsoft.Bank.BankAccount;
using Microsoft.Finance.Currency;
using Microsoft.Finance.GeneralLedger.Journal;
using Microsoft.Finance.GeneralLedger.Posting;
using Microsoft.Finance.GeneralLedger.Preview;
using Microsoft.Finance.SpendRequest;
using Microsoft.Finance.VAT.Setup;
using Microsoft.Foundation.Attachment;
using Microsoft.Foundation.AuditCodes;
using Microsoft.Foundation.NoSeries;
using Microsoft.HumanResources.Employee;
using Microsoft.Projects.Project.Journal;
using Microsoft.Projects.Project.Posting;
using Microsoft.Purchases.Vendor;
using Microsoft.Sales.Document;
using System.Agents;
using System.Telemetry;
using System.Utilities;

/// <summary>
/// Posts released expense reports to the general ledger and creates the posted expense report and expense ledger entries.
/// </summary>
codeunit 6987 "Expense Report-Post"
{
    TableNo = "Expense Report Header";
    Permissions = TableData "Expense Report Header" = rimd,
                  TableData "Expense Report Line" = rimd,
                  TableData "Sales Header" = rimd,
                  TableData "Sales Line" = rimd,
                  TableData "Gen. Journal Line" = rimd,
                  TableData "Expense Ledger Entry" = rimd,
                  TableData "Expense Report Line Particip." = rimd,
                  TableData "Expense Report Line Item" = rimd,
                  TableData "Expense Report Line Per Diem" = rimd,
                  TableData "Posted Expense Report Header" = rimd,
                  TableData "Posted Expense Report Line" = rimd,
                  TableData "Posted Exp. Rep. Line Item" = rimd,
                  TableData "Posted Exp. Rep. Line Per Diem" = rimd,
                  TableData "Posted Exp. Rep. Line Particip" = rimd,
                  TableData "Posted Exp. Rep. Line VAT Spec" = rimd,
                  TableData "Expense Policy Evaluation" = rd,
                  TableData "Posted Exp. Policy Evaluation" = i,
                  TableData "Expense Category" = r,
                  TableData "Expense Posting Group" = r,
                  TableData "EA Corp Card" = r,
                  TableData "EA Corp Card Trans" = r,
                  TableData "Expense User" = r;

    trigger OnRun()
    var
        ExpenseReportHeader: Record "Expense Report Header";
    begin
        ExpenseReportHeader.Copy(Rec);
        ExpenseReportHeader.SetAutoCalcFields();
        RunWithCheck(ExpenseReportHeader);
    end;

    var
        ExpenseAgentSetup: Record "Expense Agent Setup";
        ExpenseUser: Record "Expense User";
        PostedExpenseReportHeader: Record "Posted Expense Report Header";
        PostedExpenseReportLine: Record "Posted Expense Report Line";
        GlobalExpenseLedgerEntry: Record "Expense Ledger Entry";
        VATSetup: Record "VAT Setup";
        SourceCodeSetup: Record "Source Code Setup";
        GenJnlPostLine: Codeunit "Gen. Jnl.-Post Line";
        FeatureTelemetry: Codeunit "Feature Telemetry";
        PreviewMode: Boolean;
        DisableNonDeductibleVATAfterPost: Boolean;
        AmountToEmployee: Decimal;
        AmountToEmployeeLCY: Decimal;
        LinkedSpendRequestNos: List of [Code[20]];
        ClosedByPostedExpenseReportTxt: Label 'Closed by posted expense report %1.', Comment = '%1 = Posted expense report number';
        CanPostExpenseReportQst: Label 'Do you want to post Expense Report %1?', Comment = '%1 = Expense Report No.';
        ExpenseReportWithStatusErr: Label 'Expense Report %1 cannot be posted because its status is %2.', Comment = '%1 = Document No., %2 = Status';
        SpendRequestStatusNotPostableErr: Label 'Expense report %1 cannot be posted because travel request %2 has status %3. The travel request must be approved.', Comment = '%1 = Expense Report No., %2 = Travel Request No., %3 = Travel Request Status';
        NothingToPostErr: Label 'There is nothing to post.';
        RuleViolationPresentOnLineErr: Label 'There are one or more rule violations in this expense report. Check the expenses marked for review before submitting again.';
        DocumentCanOnlyBePostedWhenApprovalProcessIsCompleteErr: Label 'This document can only be posted when the approval process is complete.';
        ReimbursementNotificationCannotBeSentErr: Label 'Reimbursement notification cannot be sent as the reimbursable amount is 0.';
        AgentNotEnabledErr: Label 'Please make sure the Expense Agent is active.';
        CommunicationDisabledErr: Label 'Sending emails to users is turned off. Turn on Communication for the Expense Agent before sending reimbursement notifications.';
        NoNoreplyAccountErr: Label 'No account is set for sending emails. Set the send mail account for the Expense Agent before sending reimbursement notifications.';
        ReimbursementSetupTitleErr: Label 'Reimbursement notification setup is incomplete';
        ReimbursementSetupDetailedErr: Label 'Open Configure Expense Agent to activate the agent, turn on Communication, and select an account under Send mail. Then send the reimbursement notification again. If you do not have permission to configure the agent, contact your administrator.';
        ConfigureExpenseAgentLbl: Label 'Configure Expense Agent';
        NotApprovedForVATReclaimCategoryErr: Label 'VAT Reclaim Status is not set for Line with Expense Category %1.', Comment = '%1 = Expense Category';
        NotApprovedForVATReclaimErr: Label 'VAT Reclaim Status is not set for Line with Expense Category %1 and Expense Subcategory %2.', Comment = '%1 = Expense Category, %2 = Expense Subcategory';
        PendingVATSpecTitleErr: Label 'VAT reclaim status is pending';
        PendingVATSpecDetailedErr: Label 'Open the VAT specification line and approve or reject the reclaim, and then retry posting the expense report.';
        RoundingDifferenceTooLargeErr: Label 'The difference between expense report line %1 and its posted amounts exceeds the currency rounding precision. The difference is %2 in reimbursement currency and %3 in local currency.', Comment = '%1 = Expense report line number, %2 = Difference in reimbursement currency, %3 = Difference in local currency';
        FinancialItemizationTotalMismatchErr: Label 'The financial itemization total %2 for expense report line %1 must match the expense amount %3 within the currency rounding precision.', Comment = '%1 = Expense report line number, %2 = Financial itemization total in expense currency, %3 = Expense amount in expense currency';
        NoReceiptMustBeApprovedErr: Label 'An expense report containing a no receipt declaration must be approved before it can be posted.';
        AgentVATSpecificationsPostedLbl: Label 'Agent-authored VAT specifications posted.', Locked = true;
        ShowItLbl: Label 'Show it';
        ShowTravelRequestLbl: Label 'Show travel request';
        ReimbursementNotificationCanceledErr: Label 'Reimbursement notification cannot be sent because posted expense report %1 has been canceled.', Comment = '%1 = Posted Expense Report No.';

    internal procedure RunWithCheck(var ExpenseReportHeader: Record "Expense Report Header")
    var
        GenJnlPostPreview: Codeunit "Gen. Jnl.-Post Preview";
        ReleaseExpenseReport: Codeunit "Release Exp. Report Document";
        AgentVATSpecificationCount: Integer;
    begin
        SourceCodeSetup.Get();
        SourceCodeSetup.TestField(Expense);
        ExpenseAgentSetup.GetRecordOnce();

        GenJnlPostLine.SetIgnoreJournalTemplNameMandatoryCheck();

        if ExpenseAgentSetup."Enable Approvals" and HasNoReceiptLines(ExpenseReportHeader) and not PreviewMode then
            if ExpenseReportHeader.Status <> ExpenseReportHeader.Status::Approved then
                Error(NoReceiptMustBeApprovedErr);

        if ExpenseAgentSetup."Enable Approvals" and (ExpenseAgentSetup."Enable Approval Workflow" or ExpenseAgentSetup."Enable Agent") then begin
            if not PreviewMode then
                if ExpenseReportHeader.Status <> ExpenseReportHeader.Status::Approved then
                    Error(DocumentCanOnlyBePostedWhenApprovalProcessIsCompleteErr);
        end else
            if not (ExpenseReportHeader.Status in [ExpenseReportHeader.Status::Approved, ExpenseReportHeader.Status::Released]) then
                ReleaseExpenseReport.Run(ExpenseReportHeader);

        ExpenseReportHeader.Get(ExpenseReportHeader."No."); // Refresh after release
        AgentVATSpecificationCount := GetAgentVATSpecificationCount(ExpenseReportHeader."No.");

        CheckAndCreatePostedDocument(ExpenseReportHeader);
        if not PreviewMode then begin
            if TrySendReimbursementNotification(PostedExpenseReportHeader) then;
            ExpenseReportHeader.Delete(true);
            if DisableNonDeductibleVATAfterPost then begin
                VATSetup.Get();
                VATSetup."Enable Non-Deductible VAT" := false;
                VATSetup.Modify();
                DisableNonDeductibleVATAfterPost := false;
            end;

            LogAgentVATSpecificationUsage(AgentVATSpecificationCount);
        end;
        if PreviewMode then
            GenJnlPostPreview.ThrowError();
    end;

    local procedure HasNoReceiptLines(ExpenseReportHeader: Record "Expense Report Header"): Boolean
    var
        ExpenseReportLine: Record "Expense Report Line";
    begin
        ExpenseReportLine.SetRange("Document No.", ExpenseReportHeader."No.");
        ExpenseReportLine.SetRange("No Receipt Type", ExpenseReportLine."No Receipt Type"::"Lost Receipt");
        exit(not ExpenseReportLine.IsEmpty());
    end;

    local procedure GetAgentVATSpecificationCount(ExpenseReportNo: Code[20]): Integer
    var
        ExpenseReportLineVATSpec: Record "Expense Report Line VAT Spec.";
    begin
        ExpenseReportLineVATSpec.SetRange("Document No.", ExpenseReportNo);
        ExpenseReportLineVATSpec.SetRange(Source, ExpenseReportLineVATSpec.Source::Agent);
        exit(ExpenseReportLineVATSpec.Count());
    end;

    local procedure LogAgentVATSpecificationUsage(AgentVATSpecificationCount: Integer)
    var
        TelemetryDimensions: Dictionary of [Text, Text];
    begin
        if AgentVATSpecificationCount = 0 then
            exit;

        TelemetryDimensions.Add('VATSpecificationCount', Format(AgentVATSpecificationCount));
        FeatureTelemetry.LogUsage('0000UZ8', ExpenseAgentSetup.GetFeatureName(), AgentVATSpecificationsPostedLbl, TelemetryDimensions);
    end;

    internal procedure PostExpenseReport(var ExpenseReportHeader: Record "Expense Report Header")
    var
        ExpenseReportHeaderCopy: Record "Expense Report Header";
        ConfirmManagement: Codeunit "Confirm Management";
    begin
        if not ConfirmManagement.GetResponseOrDefault(StrSubstNo(CanPostExpenseReportQst, ExpenseReportHeader."No."), true) then
            exit;

        ExpenseReportHeaderCopy.Copy(ExpenseReportHeader);
        ExpenseReportHeaderCopy.SetAutoCalcFields();

        RunWithCheck(ExpenseReportHeaderCopy);
        ExpenseReportHeader := ExpenseReportHeaderCopy;
    end;

    local procedure CheckAndCreatePostedDocument(var ExpenseReportHeader: Record "Expense Report Header")
    var
        ExpenseActivityLogMgt: Codeunit "Expense Activity Log Mgt.";
        ExpReportChangeLogMgt: Codeunit "Exp. Report Change Log Mgt.";
    begin
        AmountToEmployee := 0;
        OnBeforePostExpenseReport(ExpenseReportHeader);
        ValidateExpenseReportForPosting(ExpenseReportHeader);
        CreatePostedExpenseReport(ExpenseReportHeader);
        if not PreviewMode then
            if ExpenseActivityLogMgt.HasEntriesForSource(Database::"Expense Report Header", ExpenseReportHeader.SystemId) then
                ExpenseActivityLogMgt.LogExpenseReportEventByBCUser(
                    ExpenseReportHeader,
                    Enum::"Expense Activity Event Type"::Posted,
                    Enum::"Expense Activity Actor Role"::" ",
                    '');
        UpdateLastPostingNos(ExpenseReportHeader);
        ProcessExpenseReportLines(ExpenseReportHeader);
        InsertPstdExpReportHeaderVATSpecs(ExpenseReportHeader."No.", PostedExpenseReportHeader."No.");
        if AmountToEmployee <> 0 then
            PostEmployeeEntry(ExpenseReportHeader);
        if not PreviewMode then begin
            ExpenseActivityLogMgt.ReassignExpenseReportEntriesToPosted(ExpenseReportHeader, PostedExpenseReportHeader);
            ExpReportChangeLogMgt.ReassignEntriesToPosted(ExpenseReportHeader, PostedExpenseReportHeader);
            LogTravelRequestsClosedByPosting();
        end;
        OnAfterPostExpenseReport(ExpenseReportHeader, PostedExpenseReportHeader, PreviewMode);
    end;

    local procedure LogTravelRequestsClosedByPosting()
    var
        SpendRequest: Record "Spend Request";
        TravelRequestApproval: Codeunit "Travel Request Approval";
        SpendRequestNo: Code[20];
    begin
        // Posting only accepts approved travel requests, so a travel request that is closed now was closed by this posting.
        foreach SpendRequestNo in LinkedSpendRequestNos do
            if (SpendRequestNo <> '') and SpendRequest.Get(SpendRequestNo) then
                TravelRequestApproval.LogTravelRequestClosed(
                    SpendRequest, StrSubstNo(ClosedByPostedExpenseReportTxt, PostedExpenseReportHeader."No."));
    end;

    local procedure ValidateExpenseReportForPosting(var ExpenseReportHeader: Record "Expense Report Header")
    begin
        ExpenseAgentSetup.GetRecordOnce();
        ExpenseAgentSetup.TestField("Posted Expense Reports Nos.");

        ExpenseReportHeader.TestField("Expense User No.");
        ExpenseReportHeader.TestField("Employee Posting Group");
        ExpenseReportHeader.TestField("Expense Report Date");
        if not PreviewMode then
            if not (ExpenseReportHeader.Status in [ExpenseReportHeader.Status::Released, ExpenseReportHeader.Status::Approved]) then
                Error(ExpenseReportWithStatusErr, ExpenseReportHeader."No.", ExpenseReportHeader.Status);
        if not PreviewMode then
            ExpenseReportHeader.CheckExpenseReportPostRestrictions();

        ValidateExpenseReportLineForPosting(ExpenseReportHeader);
    end;

    local procedure CreatePostedExpenseReport(var ExpenseReportHeader: Record "Expense Report Header")
    var
        ExpenseReportCommentLine: Record "Expense Report Comment Line";
        NoSeries: Codeunit "No. Series";
    begin
        ExpenseUser.Get(ExpenseReportHeader."Expense User No.");

        PostedExpenseReportHeader.Init();
        PostedExpenseReportHeader.TransferFields(ExpenseReportHeader);
        PostedExpenseReportHeader."No." := NoSeries.GetNextNo(ExpenseAgentSetup."Posted Expense Reports Nos.", WorkDate());
        ExpenseReportHeader."Posting No." := PostedExpenseReportHeader."No.";
        PostedExpenseReportHeader.Insert();

        ExpenseReportCommentLine.CopyComments(
            ExpenseReportCommentLine."Document Type"::"Expense Report".AsInteger(),
            ExpenseReportCommentLine."Document Type"::"Posted Expense Report".AsInteger(),
            ExpenseReportHeader."No.",
            PostedExpenseReportHeader."No.");
    end;

    local procedure ProcessExpenseReportLines(var ExpenseReportHeader: Record "Expense Report Header")
    var
        ExpenseReportLine: Record "Expense Report Line";
    begin
        ExpenseReportLine.SetRange("Document No.", ExpenseReportHeader."No.");
        if ExpenseReportLine.FindSet() then
            repeat
                ExpenseReportLine.TestField("Expense Category");
                ExpenseReportLine.TestField("Reimbursement Type");

                PostedExpenseReportLine.Init();
                PostedExpenseReportLine.TransferFields(ExpenseReportLine);
                PostedExpenseReportLine."Document No." := PostedExpenseReportHeader."No.";
                PostedExpenseReportLine."Policy Status At Posting" := ExpenseReportLine.GetPolicyStatus();
                PostedExpenseReportLine.Insert();
                if not PreviewMode then
                    CopyDocumentAttachment(ExpenseReportLine, PostedExpenseReportLine);

                InsertPstdExpReportLineParticipants(PostedExpenseReportLine, ExpenseReportLine);
                InsertPstdExpReportLinePerDiem(PostedExpenseReportLine, ExpenseReportLine);
                InsertPstdExpReportLineItemization(PostedExpenseReportLine, ExpenseReportLine);
                InsertPstdExpReportLineVATSpecs(PostedExpenseReportLine, ExpenseReportLine);
                InsertPostedPolicyEvaluations(PostedExpenseReportLine, ExpenseReportLine);
                CreateSalesDocument(PostedExpenseReportHeader, PostedExpenseReportLine);
                if PostedExpenseReportLine."Expense No." <> '' then
                    UpdateExpenseFromPostedExpenseReportLine(PostedExpenseReportLine);

                if ExpenseReportLine.Refundable or (ExpenseReportLine."Reimbursement Type" <> ExpenseReportLine."Reimbursement Type"::"Employee Paid") then begin
                    InitExpenseLedgerEntry(GlobalExpenseLedgerEntry);
                    if ExpenseReportLine.Amount <> 0 then
                        CreateAndPostJournalEntry(ExpenseReportHeader, ExpenseReportLine, PostedExpenseReportLine);

                    InsertExpenseLedgerEntry(GlobalExpenseLedgerEntry);
                end;

                OnAfterProcessExpenseReportLine(ExpenseReportHeader, ExpenseReportLine, PostedExpenseReportLine, PostedExpenseReportHeader);
            until ExpenseReportLine.Next() = 0;
        if not PreviewMode then
            DeleteRelatedExpenseReportLines(ExpenseReportHeader);
    end;

    local procedure ValidateExpenseReportLineForPosting(ExpenseReportHeader: Record "Expense Report Header")
    var
        ExpenseReportLine: Record "Expense Report Line";
        CorpCardSelectionMgt: Codeunit "EA Corp Card Selection Mgt";
    begin
        // The travel requests linked to the report are kept to log the ones that this posting closes.
        Clear(LinkedSpendRequestNos);
        CheckSpendRequestStatusForPosting(ExpenseReportHeader."No.", ExpenseReportHeader."Spend Request No.");
        LinkedSpendRequestNos.Add(ExpenseReportHeader."Spend Request No.");

        ExpenseReportLine.SetRange("Document No.", ExpenseReportHeader."No.");
        if ExpenseReportLine.FindSet() then
            repeat
                CheckMandatoryFields(ExpenseReportLine);
                CorpCardSelectionMgt.ValidateReportLine(ExpenseReportLine, true);
                ValidateFinancialItemizationsForPosting(ExpenseReportLine);
                ValidateVATSpecLinesForPosting(ExpenseReportLine, ExpenseReportHeader);
                if not LinkedSpendRequestNos.Contains(ExpenseReportLine."Spend Request No.") then begin
                    CheckSpendRequestStatusForPosting(ExpenseReportHeader."No.", ExpenseReportLine."Spend Request No.");
                    LinkedSpendRequestNos.Add(ExpenseReportLine."Spend Request No.");
                end;
            until ExpenseReportLine.Next() = 0
        else
            Error(NothingToPostErr);
    end;

    local procedure ValidateFinancialItemizationsForPosting(ExpenseReportLine: Record "Expense Report Line")
    var
        ExpenseReportLineItem: Record "Expense Report Line Item";
        ExpenseCurrency: Record Currency;
        FinancialItemizationErrorInfo: ErrorInfo;
    begin
        if ExpenseReportLine.IsEnforcedItemizationRequired() then
            exit;

        ExpenseReportLineItem.SetRange("Expense Report No.", ExpenseReportLine."Document No.");
        ExpenseReportLineItem.SetRange("Expense Report Line No.", ExpenseReportLine."Line No.");
        if ExpenseReportLineItem.IsEmpty() then
            exit;

        ExpenseReportLineItem.CalcSums(Amount);
        ExpenseCurrency.Initialize(ExpenseReportLine."Expense Currency Code");
        if Abs(ExpenseReportLineItem.Amount - ExpenseReportLine.Amount) > ExpenseCurrency."Amount Rounding Precision" then begin
            FinancialItemizationErrorInfo.Message := StrSubstNo(FinancialItemizationTotalMismatchErr, ExpenseReportLine."Line No.", ExpenseReportLineItem.Amount, ExpenseReportLine.Amount);
            FinancialItemizationErrorInfo.DataClassification := DataClassification::CustomerContent;
            FinancialItemizationErrorInfo.ErrorType := ErrorType::Client;
            FinancialItemizationErrorInfo.RecordId := ExpenseReportLine.RecordId;
            FinancialItemizationErrorInfo.FieldNo := ExpenseReportLine.FieldNo(Amount);
            FinancialItemizationErrorInfo.PageNo := Page::"Expense Report Lines";
            FinancialItemizationErrorInfo.AddNavigationAction(ShowItLbl);
            Error(FinancialItemizationErrorInfo);
        end;
    end;

    local procedure CheckSpendRequestStatusForPosting(ExpenseReportNo: Code[20]; SpendRequestNo: Code[20])
    var
        SpendRequest: Record "Spend Request";
    begin
        if SpendRequestNo = '' then
            exit;

        // Business Central only posts against an approved travel request, so a closed shared travel request blocks posting.
        SpendRequest.SetLoadFields(Status);
        SpendRequest.Get(SpendRequestNo);
        if SpendRequest.Status <> SpendRequest.Status::Approved then
            Error(GetSpendRequestNotPostableError(ExpenseReportNo, SpendRequest));
    end;

    local procedure GetSpendRequestNotPostableError(ExpenseReportNo: Code[20]; SpendRequest: Record "Spend Request"): ErrorInfo
    var
        SpendRequestNotPostableError: ErrorInfo;
    begin
        SpendRequestNotPostableError.Message := StrSubstNo(SpendRequestStatusNotPostableErr, ExpenseReportNo, SpendRequest."No.", SpendRequest.Status);
        SpendRequestNotPostableError.DataClassification := DataClassification::CustomerContent;
        SpendRequestNotPostableError.ErrorType := ErrorType::Client;
        SpendRequestNotPostableError.RecordId := SpendRequest.RecordId;
        SpendRequestNotPostableError.PageNo := Page::"Travel Request Card";
        SpendRequestNotPostableError.AddNavigationAction(ShowTravelRequestLbl);
        exit(SpendRequestNotPostableError);
    end;

    local procedure ValidateVATSpecLinesForPosting(ExpenseReportLine: Record "Expense Report Line"; ExpenseReportHeader: Record "Expense Report Header")
    var
        ExpenseReportLineVATSpec: Record "Expense Report Line VAT Spec.";
    begin
        ExpenseReportLineVATSpec.SetRange("Document No.", ExpenseReportLine."Document No.");
        ExpenseReportLineVATSpec.SetRange("Document Line No.", ExpenseReportLine."Line No.");
        if ExpenseReportLineVATSpec.FindSet() then
            repeat
                ValidateVATSpecMasterRecords(ExpenseReportLineVATSpec);
                if ExpenseReportLineVATSpec."Reclaim Status" = ExpenseReportLineVATSpec."Reclaim Status"::"Pending" then
                    Error(GetPendingVATSpecErrorInfo(ExpenseReportLineVATSpec));
                if ExpenseReportLineVATSpec."Reclaim Status" = ExpenseReportLineVATSpec."Reclaim Status"::Approved then begin
                    ExpenseReportLineVATSpec.TestField("VAT Bus. Posting Group");
                    ExpenseReportLineVATSpec.TestField("VAT Prod. Posting Group");
                    CheckVATPostingSetup(ExpenseReportLineVATSpec."VAT Bus. Posting Group", ExpenseReportLineVATSpec."VAT Prod. Posting Group");
                end;
            until ExpenseReportLineVATSpec.Next() = 0
        else begin
            ExpenseReportLine.TestField("VAT Bus. Posting Group", ExpenseReportHeader."VAT Bus. Posting Group");
            if ExpenseReportLine."VAT Prod. Posting Group" <> '' then
                CheckVATPostingSetup(ExpenseReportLine."VAT Bus. Posting Group", ExpenseReportLine."VAT Prod. Posting Group");
        end;
    end;

    local procedure CheckVATPostingSetup(VATBusPostingGroup: Code[20]; VATProdPostingGroup: Code[20])
    var
        VATPostingSetup: Record "VAT Posting Setup";
    begin
        VATPostingSetup.Get(VATBusPostingGroup, VATProdPostingGroup);
        VATPostingSetup.TestField("VAT Calculation Type", VATPostingSetup."VAT Calculation Type"::"Normal VAT");
    end;

    local procedure ValidateVATSpecMasterRecords(ExpenseReportLineVATSpec: Record "Expense Report Line VAT Spec.")
    var
        ExpenseCategory: Record "Expense Category";
        ExpenseSubcategory: Record "Expense Subcategory";
    begin
        if ExpenseReportLineVATSpec."Expense Category" = '' then
            exit;

        ExpenseCategory.Get(ExpenseReportLineVATSpec."Expense Category");
        ExpenseCategory.TestField(Inactive, false);
        if ExpenseReportLineVATSpec."Expense Subcategory" <> '' then begin
            ExpenseSubcategory.Get(ExpenseReportLineVATSpec."Expense Category", ExpenseReportLineVATSpec."Expense Subcategory");
            ExpenseSubcategory.TestField(Inactive, false);
        end;
    end;

    local procedure GetPendingVATSpecErrorInfo(ExpenseReportLineVATSpec: Record "Expense Report Line VAT Spec."): ErrorInfo
    var
        PendingVATSpecErrorInfo: ErrorInfo;
    begin
        if ExpenseReportLineVATSpec."Expense Subcategory" = '' then
            PendingVATSpecErrorInfo.Message := StrSubstNo(NotApprovedForVATReclaimCategoryErr, ExpenseReportLineVATSpec."Expense Category")
        else
            PendingVATSpecErrorInfo.Message := StrSubstNo(NotApprovedForVATReclaimErr, ExpenseReportLineVATSpec."Expense Category", ExpenseReportLineVATSpec."Expense Subcategory");
        PendingVATSpecErrorInfo.Title := PendingVATSpecTitleErr;
        PendingVATSpecErrorInfo.DetailedMessage := PendingVATSpecDetailedErr;
        PendingVATSpecErrorInfo.DataClassification := DataClassification::CustomerContent;
        PendingVATSpecErrorInfo.ErrorType := ErrorType::Client;
        PendingVATSpecErrorInfo.RecordId := ExpenseReportLineVATSpec.RecordId;
        PendingVATSpecErrorInfo.FieldNo := ExpenseReportLineVATSpec.FieldNo("Reclaim Status");
        PendingVATSpecErrorInfo.PageNo := Page::"Expense Report Line VAT Spec.";
        PendingVATSpecErrorInfo.AddNavigationAction(ShowItLbl);
        exit(PendingVATSpecErrorInfo);
    end;

    local procedure CheckMandatoryFields(var ExpenseReportLine: Record "Expense Report Line")
    var
        ExpenseCategory: Record "Expense Category";
        ExpenseSubCategory: Record "Expense Subcategory";
    begin
        ExpenseReportLine.TestField("Expense Category");

        ExpenseCategory.Get(ExpenseReportLine."Expense Category");
        ExpenseCategory.TestField(Inactive, false);
        // Project costs remain aggregated on the parent category account.
        if ExpenseReportLine.Refundable and (ExpenseReportLine."Job No." <> '') and (ExpenseReportLine.Amount <> 0) then
            ExpenseCategory.TestField("Posting Group");
        if ExpenseSubCategory.Get(ExpenseReportLine."Expense Category", ExpenseReportLine."Expense Subcategory Code") then
            ExpenseSubCategory.TestField(Inactive, false);

        if ExpenseReportLine."Job No." <> '' then
            ExpenseReportLine.TestField("Job Task No.");

        CheckBillableVendor(ExpenseReportLine);
        CheckBillableCustomer(ExpenseReportLine);
        CheckRuleViolations(ExpenseReportLine);
    end;

    local procedure CheckBillableVendor(ExpenseReportLine: Record "Expense Report Line")
    begin
        if not ExpenseReportLine."Purchase Invoice" then
            exit;

        ExpenseReportLine.TestField("Vendor No.");
        ExpenseReportLine.TestField("Posted Purch. Invoice No.");
    end;

    local procedure CheckBillableCustomer(ExpenseReportLine: Record "Expense Report Line")
    begin
        if not ExpenseReportLine.Billable then
            exit;

        ExpenseReportLine.TestField("Billable to Customer");
        ExpenseReportLine.TestField("Account Type", ExpenseReportLine."Account Type"::"G/L Account");
        ExpenseReportLine.TestField("Account No.");
    end;

    local procedure CheckRuleViolations(var ExpenseReportLine: Record "Expense Report Line")
    begin
        ExpenseAgentSetup.GetRecordOnce();
        if not ExpenseAgentSetup."Use Rules" then
            exit;

        ExpenseReportLine.CalcFields("Rule Violations");
        if ExpenseReportLine."Rule Violations" then
            Error(RuleViolationPresentOnLineErr);
    end;

    local procedure CopyDocumentAttachment(ExpenseReportLine: Record "Expense Report Line"; PostedExpReportLine: Record "Posted Expense Report Line")
    var
        DocumentAttachmentMgt: Codeunit "Document Attachment Mgmt";
    begin
        DocumentAttachmentMgt.CopyAttachments(ExpenseReportLine, PostedExpReportLine);
    end;

    local procedure UpdateExpenseFromPostedExpenseReportLine(PostedExpReportLine: Record "Posted Expense Report Line")
    var
        Expense: Record Expense;
    begin
        Expense.Get(PostedExpReportLine."Expense No.");

        Expense.Validate("Posted Expense Report No.", PostedExpReportLine."Document No.");
        Expense.Modify();
    end;

    local procedure CreateSalesDocument(PostedExpReportHeader: Record "Posted Expense Report Header"; PostedExpReportLine: Record "Posted Expense Report Line")
    var
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
    begin
        if not PostedExpReportLine.Billable then
            exit;
        if not FindSalesDocumentToAppend(SalesHeader, PostedExpReportHeader, PostedExpReportLine) then begin
            SalesHeader.Init();
            SalesHeader.Validate("Document Type", SalesHeader."Document Type"::Invoice);
            SalesHeader.Insert(true);

            SalesHeader.Validate("Sell-to Customer No.", PostedExpReportLine."Billable to Customer");
            SalesHeader.Validate("Currency Code", PostedExpReportLine."Expense Currency Code");
            SalesHeader.Validate("Posting Date", PostedExpReportHeader."Posting Date");
            SalesHeader.Modify(true);
        end;

        InitSalesLine(SalesLine, SalesHeader);
        UpdateSalesLineInformation(SalesLine, PostedExpReportLine);
    end;

    local procedure InitSalesLine(var SalesLine: Record "Sales Line"; SalesHeader: Record "Sales Header")
    begin
        SalesLine.Init();
        SalesLine.Validate("Document Type", SalesHeader."Document Type");
        SalesLine.Validate("Document No.", SalesHeader."No.");
        SalesLine.Validate("Line No.", GetNextSalesLineNo(SalesHeader));
    end;

    local procedure UpdateSalesLineInformation(var SalesLine: Record "Sales Line"; PostedExpReportLine: Record "Posted Expense Report Line")
    begin
        SalesLine.Validate("Type", PostedExpReportLine."Account Type"::"G/L Account");
        SalesLine.Validate("No.", PostedExpReportLine."Account No.");
        SalesLine.Validate("Description", PostedExpReportLine.Description);
        SalesLine.Validate("Quantity", 1);
        SalesLine.Validate("Unit Price", PostedExpReportLine.Amount);
        SalesLine.Validate("Currency Code", PostedExpReportLine."Expense Currency Code");
        SalesLine.Validate("Posted Exp. Report No.", PostedExpenseReportHeader."No.");
        SalesLine.Validate("Posted Exp. Report Line No.", PostedExpReportLine."Line No.");
        SalesLine.Insert(true);
    end;

    local procedure FindSalesDocumentToAppend(var SalesHeader: Record "Sales Header"; PostedExpReportHeader: Record "Posted Expense Report Header"; PostedExpReportLine: Record "Posted Expense Report Line"): Boolean
    begin
        SalesHeader.SetRange("Document Type", SalesHeader."Document Type"::Invoice);
        SalesHeader.SetRange("Sell-to Customer No.", PostedExpReportLine."Billable to Customer");
        SalesHeader.SetRange("Currency Code", PostedExpReportLine."Expense Currency Code");
        SalesHeader.SetRange("Posting Date", PostedExpReportHeader."Posting Date");
        SalesHeader.SetRange(Status, SalesHeader.Status::Open);

        exit(SalesHeader.FindFirst());
    end;

    local procedure GetNextSalesLineNo(SalesHeader: Record "Sales Header"): Integer
    var
        SalesLine: Record "Sales Line";
    begin
        SalesLine.SetRange("Document Type", SalesHeader."Document Type");
        SalesLine.SetRange("Document No.", SalesHeader."No.");
        if SalesLine.FindLast() then
            exit(SalesLine."Line No." + 10000);

        exit(10000);
    end;

    local procedure InsertPstdExpReportLineParticipants(PstdExpenseReportLine: Record "Posted Expense Report Line"; ExpenseReportLine: Record "Expense Report Line")
    var
        ExpenseReportLineParticipants: Record "Expense Report Line Particip.";
        PostedExpReportLineParticipants: Record "Posted Exp. Rep. Line Particip";
    begin
        ExpenseReportLineParticipants.SetRange("Expense Report No.", ExpenseReportLine."Document No.");
        ExpenseReportLineParticipants.SetRange("Expense Report Line No.", ExpenseReportLine."Line No.");
        if ExpenseReportLineParticipants.FindSet() then
            repeat
                PostedExpReportLineParticipants.Init();
                PostedExpReportLineParticipants.TransferFields(ExpenseReportLineParticipants);
                PostedExpReportLineParticipants."Expense Report No." := PstdExpenseReportLine."Document No.";
                PostedExpReportLineParticipants."Expense Report Line No." := PstdExpenseReportLine."Line No.";
                PostedExpReportLineParticipants.Insert();
            until ExpenseReportLineParticipants.Next() = 0;
    end;

    local procedure InsertPstdExpReportLinePerDiem(PstdExpenseReportLine: Record "Posted Expense Report Line"; ExpenseReportLine: Record "Expense Report Line")
    var
        ExpenseReportLinePerDiem: Record "Expense Report Line Per Diem";
        PostedExpenseReportLinePerDiem: Record "Posted Exp. Rep. Line Per Diem";
    begin
        ExpenseReportLinePerDiem.SetRange("Expense Report No.", ExpenseReportLine."Document No.");
        ExpenseReportLinePerDiem.SetRange("Expense Report Line No.", ExpenseReportLine."Line No.");
        if ExpenseReportLinePerDiem.FindSet() then
            repeat
                PostedExpenseReportLinePerDiem.Init();
                PostedExpenseReportLinePerDiem.TransferFields(ExpenseReportLinePerDiem);
                PostedExpenseReportLinePerDiem."Expense Report No." := PstdExpenseReportLine."Document No.";
                PostedExpenseReportLinePerDiem."Expense Report Line No." := PstdExpenseReportLine."Line No.";
                PostedExpenseReportLinePerDiem.Insert();
            until ExpenseReportLinePerDiem.Next() = 0;
    end;

    local procedure InsertPstdExpReportLineItemization(PstdExpenseReportLine: Record "Posted Expense Report Line"; ExpenseReportLine: Record "Expense Report Line")
    var
        ExpenseReportLineItem: Record "Expense Report Line Item";
        PostedExpRepLineItem: Record "Posted Exp. Rep. Line Item";
    begin
        ExpenseReportLineItem.SetRange("Expense Report No.", ExpenseReportLine."Document No.");
        ExpenseReportLineItem.SetRange("Expense Report Line No.", ExpenseReportLine."Line No.");
        if ExpenseReportLineItem.FindSet() then
            repeat
                PostedExpRepLineItem.Init();
                PostedExpRepLineItem.TransferFields(ExpenseReportLineItem);
                PostedExpRepLineItem."Expense Report No." := PstdExpenseReportLine."Document No.";
                PostedExpRepLineItem."Expense Report Line No." := PstdExpenseReportLine."Line No.";
                PostedExpRepLineItem.Insert();
            until ExpenseReportLineItem.Next() = 0;
    end;

    local procedure InsertPostedPolicyEvaluations(PstdExpenseReportLine: Record "Posted Expense Report Line"; ExpenseReportLine: Record "Expense Report Line")
    var
        ExpensePolicyEvaluation: Record "Expense Policy Evaluation";
        PostedExpPolicyEvaluation: Record "Posted Exp. Policy Evaluation";
    begin
        // Preserve the policy verdicts that were in effect at posting as an immutable audit
        // record, re-pointed to the posted line. Only the currently evaluated version is copied;
        // superseded evaluations are historical noise on the open line.
        ExpensePolicyEvaluation.SetRange("Subject System Id", ExpenseReportLine.SystemId);
        ExpensePolicyEvaluation.SetRange("Subject Type", ExpensePolicyEvaluation."Subject Type"::"Expense Report Line");
        ExpensePolicyEvaluation.SetRange("Subject Version", ExpenseReportLine."Evaluated Policy Version");
        ExpensePolicyEvaluation.SetRange("Is Current", true);
        if ExpensePolicyEvaluation.FindSet() then
            repeat
                PostedExpPolicyEvaluation.Init();
                PostedExpPolicyEvaluation.TransferFields(ExpensePolicyEvaluation);
                PostedExpPolicyEvaluation."Subject System Id" := PstdExpenseReportLine.SystemId;
                PostedExpPolicyEvaluation.Insert();
            until ExpensePolicyEvaluation.Next() = 0;
    end;

    local procedure DeleteRelatedExpenseReportLines(ExpenseReportHeader: Record "Expense Report Header")
    var
        ExpenseReportLineParticipants: Record "Expense Report Line Particip.";
        ExpenseReportLinePerDiem: Record "Expense Report Line Per Diem";
        ExpenseReportLineItem: Record "Expense Report Line Item";
        ExpenseReportLineVATSpec: Record "Expense Report Line VAT Spec.";
    begin
        ExpenseReportLineParticipants.SetRange("Expense Report No.", ExpenseReportHeader."No.");
        ExpenseReportLineParticipants.DeleteAll();

        ExpenseReportLinePerDiem.SetRange("Expense Report No.", ExpenseReportHeader."No.");
        ExpenseReportLinePerDiem.DeleteAll();

        ExpenseReportLineItem.SetRange("Expense Report No.", ExpenseReportHeader."No.");
        ExpenseReportLineItem.DeleteAll();

        ExpenseReportLineVATSpec.SetRange("Document No.", ExpenseReportHeader."No.");
        ExpenseReportLineVATSpec.DeleteAll();
    end;

    local procedure CreateAndPostJournalEntry(ExpenseReportHeader: Record "Expense Report Header"; ExpenseReportLine: Record "Expense Report Line"; PostedExpReportLine: Record "Posted Expense Report Line")
    var
        RefundableAmount: Decimal;
        RefundableAmountLCY: Decimal;
    begin
        PostRefundableJnlLine(ExpenseReportHeader, ExpenseReportLine, PostedExpReportLine, RefundableAmount, RefundableAmountLCY);
        if ExpenseReportLine."Reimbursement Type" = ExpenseReportLine."Reimbursement Type"::"Employee Paid" then
            exit;
        if ExpenseReportLine.Refundable then
            PostCompanyPaidExpenseJournal(ExpenseReportHeader, ExpenseReportLine, PostedExpReportLine, RefundableAmount, RefundableAmountLCY);
        if ExpenseReportLine."Reimbursable Amount (LCY)" < 0 then
            PostNonRefundableJnlLine(ExpenseReportHeader, ExpenseReportLine, PostedExpReportLine);
    end;

    local procedure PostRefundableJnlLine(ExpenseReportHeader: Record "Expense Report Header"; ExpenseReportLine: Record "Expense Report Line"; PostedExpReportLine: Record "Posted Expense Report Line"; var RefundableAmount: Decimal; var RefundableAmountLCY: Decimal)
    var
        ExpenseReportLineVATSpec: Record "Expense Report Line VAT Spec.";
    begin
        if not PostedExpReportLine.Refundable then
            exit;

        ExpenseReportLineVATSpec.SetRange("Document No.", ExpenseReportLine."Document No.");
        ExpenseReportLineVATSpec.SetRange("Document Line No.", ExpenseReportLine."Line No.");
        if ExpenseReportLineVATSpec.FindSet() then
            PostRefundableJnlLineFromSpecs(ExpenseReportHeader, ExpenseReportLine, PostedExpReportLine, ExpenseReportLineVATSpec, RefundableAmount, RefundableAmountLCY)
        else
            PostRefundableJnlLineSingle(ExpenseReportHeader, ExpenseReportLine, PostedExpReportLine, RefundableAmount, RefundableAmountLCY)
    end;

    local procedure PostRefundableJnlLineSingle(ExpenseReportHeader: Record "Expense Report Header"; ExpenseReportLine: Record "Expense Report Line"; PostedExpReportLine: Record "Posted Expense Report Line"; var RefundableAmount: Decimal; var RefundableAmountLCY: Decimal)
    var
        GenJournalLine: Record "Gen. Journal Line";
    begin
        if PostItemizedJnlLines(ExpenseReportHeader, ExpenseReportLine, PostedExpReportLine, true, RefundableAmount, RefundableAmountLCY) then begin
            if ExpenseReportLine."Reimbursement Type" = ExpenseReportLine."Reimbursement Type"::"Employee Paid" then
                PostRoundingDifferenceOnCurrency(
                    ExpenseReportHeader, ExpenseReportLine,
                    ExpenseReportLine."Reimbursable Amount" - RefundableAmount,
                    ExpenseReportLine."Reimbursable Amount (LCY)" - RefundableAmountLCY);
            exit;
        end;

        CreateGenJournalLine(GenJournalLine, ExpenseReportHeader, PostedExpReportLine);
        SetupRefundableAccount(GenJournalLine, ExpenseReportHeader, ExpenseReportLine);
        SetupSourceCodeAndDimensions(GenJournalLine, ExpenseReportLine."Dimension Set ID");
        OnBeforePostExpenseGenJournalLine(GenJournalLine, ExpenseReportHeader, ExpenseReportLine);
        if ExpenseReportLine."Job No." <> '' then begin
            PostedExpReportLine."Job Ledger Entry No." := PostProjectJnlLine(PostedExpReportLine, PostedExpenseReportHeader, GenJournalLine);
            PostedExpReportLine.Modify();
        end;

        GlobalExpenseLedgerEntry.CopyFromGenJnlLine(GenJournalLine);
        GlobalExpenseLedgerEntry."Refundable Amount" := GenJournalLine.Amount;
        GlobalExpenseLedgerEntry."Refundable Amount (LCY)" := GenJournalLine."Amount (LCY)";

        GenJnlPostLine.RunWithCheck(GenJournalLine);

        RefundableAmount := GenJournalLine.Amount + GenJournalLine."VAT Amount";
        RefundableAmountLCY := GenJournalLine."Amount (LCY)" + GenJournalLine."VAT Amount (LCY)";
        if ExpenseReportLine."Reimbursement Type" = ExpenseReportLine."Reimbursement Type"::"Employee Paid" then
            PostRoundingDifferenceOnCurrency(
                ExpenseReportHeader, ExpenseReportLine,
                ExpenseReportLine."Reimbursable Amount" - RefundableAmount,
                ExpenseReportLine."Reimbursable Amount (LCY)" - RefundableAmountLCY);
    end;

    local procedure PostRefundableJnlLineFromSpecs(ExpenseReportHeader: Record "Expense Report Header"; ExpenseReportLine: Record "Expense Report Line"; PostedExpReportLine: Record "Posted Expense Report Line"; var ExpenseReportLineVATSpec: Record "Expense Report Line VAT Spec."; var RefundableAmount: Decimal; var RefundableAmountLCY: Decimal)
    var
        GenJournalLine: Record "Gen. Journal Line";
        ProjectGenJournalLine: Record "Gen. Journal Line";
        ProjectAmountLCY: Decimal;
        ProjectJournalLineInitialized: Boolean;
        GlobalEntryCopied: Boolean;
    begin
        // Each spec row produces its own Gen. Journal Line and VAT Entry.
        // Amounts are taken directly from the spec — no proportional splitting.
        repeat
            Clear(GenJournalLine);
            CreateGenJournalLineFromSpec(GenJournalLine, ExpenseReportHeader, ExpenseReportLine, ExpenseReportLineVATSpec, PostedExpReportLine);
            SetupRefundableAccountForSpec(GenJournalLine, ExpenseReportLine);
            SetupNonDeductibleVATForSpec(GenJournalLine, ExpenseReportLineVATSpec);
            SetupSourceCodeAndDimensions(GenJournalLine, ExpenseReportLine."Dimension Set ID");
            OnBeforePostExpenseGenJournalLine(GenJournalLine, ExpenseReportHeader, ExpenseReportLine);
            if ExpenseReportLine."Job No." <> '' then begin
                if not ProjectJournalLineInitialized then begin
                    ProjectGenJournalLine := GenJournalLine;
                    ProjectJournalLineInitialized := true;
                end;
                ProjectAmountLCY += GenJournalLine."Amount (LCY)";
            end;
            if not GlobalEntryCopied then begin
                GlobalExpenseLedgerEntry.CopyFromGenJnlLine(GenJournalLine);
                GlobalExpenseLedgerEntry."Refundable Amount" := ExpenseReportLine."Refundable Amount";
                GlobalExpenseLedgerEntry."Refundable Amount (LCY)" := ExpenseReportLine."Refundable Amount (LCY)";
                GlobalEntryCopied := true;
            end;

            GenJnlPostLine.RunWithCheck(GenJournalLine);

            // Accumulate gross (base + VAT) from the spec row for rounding/balance checks.
            RefundableAmount += ExpenseReportLineVATSpec."VAT Base Amount (RCY)" + ExpenseReportLineVATSpec."VAT Amount (RCY)";
            RefundableAmountLCY += ExpenseReportLineVATSpec."VAT Base Amount (LCY)" + ExpenseReportLineVATSpec."VAT Amount (LCY)";
        until ExpenseReportLineVATSpec.Next() = 0;
        if ProjectJournalLineInitialized then begin
            ProjectGenJournalLine."Amount (LCY)" := ProjectAmountLCY;
            PostedExpReportLine."Job Ledger Entry No." := PostProjectJnlLine(PostedExpReportLine, PostedExpenseReportHeader, ProjectGenJournalLine);
            PostedExpReportLine.Modify();
        end;

        // Employee paid accumulator: the employee paid the gross reimbursable amount for the whole line.
        if ExpenseReportLine."Reimbursement Type" = ExpenseReportLine."Reimbursement Type"::"Employee Paid" then begin
            AmountToEmployee += ExpenseReportLine."Reimbursable Amount";
            AmountToEmployeeLCY += ExpenseReportLine."Reimbursable Amount (LCY)";
        end;
        if ExpenseReportLine."Reimbursement Type" = ExpenseReportLine."Reimbursement Type"::"Employee Paid" then
            PostRoundingDifferenceOnCurrency(
                ExpenseReportHeader, ExpenseReportLine,
                ExpenseReportLine."Reimbursable Amount" - RefundableAmount,
                ExpenseReportLine."Reimbursable Amount (LCY)" - RefundableAmountLCY);
    end;

    local procedure PostCompanyPaidExpenseJournal(ExpenseReportHeader: Record "Expense Report Header"; ExpenseReportLine: Record "Expense Report Line"; PostedExpReportLine: Record "Posted Expense Report Line"; RefundableAmount: Decimal; RefundableAmountLCY: Decimal)
    var
        GenJournalLine: Record "Gen. Journal Line";
    begin
        CreateGenJournalLine(GenJournalLine, ExpenseReportHeader, PostedExpReportLine);
        SetupCompanyPaidAccount(GenJournalLine, ExpenseReportHeader, ExpenseReportLine);
        SetupSourceCodeAndDimensions(GenJournalLine, ExpenseReportLine."Dimension Set ID");
        OnBeforePostExpenseGenJournalLine(GenJournalLine, ExpenseReportHeader, ExpenseReportLine);

        GenJnlPostLine.RunWithCheck(GenJournalLine);

        if (ExpenseReportLine."Reimbursement Type" = ExpenseReportLine."Reimbursement Type"::"Credit Card") and
           (GenJournalLine."Account Type" = GenJournalLine."Account Type"::"G/L Account")
        then begin
            PostedExpReportLine.Get(PostedExpReportLine."Document No.", PostedExpReportLine."Line No.");
            PostedExpReportLine."Card Payable Account No." := GenJournalLine."Account No.";
            PostedExpReportLine."Card Liability Amount" := GenJournalLine.Amount;
            PostedExpReportLine."Card Liability Amount (LCY)" := GenJournalLine."Amount (LCY)";
            PostedExpReportLine."Card Liability Currency Code" := GenJournalLine."Currency Code";
            PostedExpReportLine."Card Liability Currency Factor" := GenJournalLine."Currency Factor";
            PostedExpReportLine.Modify();
        end;

        PostRoundingDifferenceOnCurrency(
            ExpenseReportHeader, ExpenseReportLine,
            Abs(GenJournalLine.Amount) - RefundableAmount,
            Abs(GenJournalLine."Amount (LCY)") - RefundableAmountLCY);
    end;

    local procedure PostNonRefundableJnlLine(ExpenseReportHeader: Record "Expense Report Header"; ExpenseReportLine: Record "Expense Report Line"; PostedExpReportLine: Record "Posted Expense Report Line")
    var
        GenJournalLine: Record "Gen. Journal Line";
        ExpenseReportLineVATSpec: Record "Expense Report Line VAT Spec.";
        RefundableAmount: Decimal;
        RefundableLCY: Decimal;
    begin
        ExpenseReportLineVATSpec.SetRange("Document No.", ExpenseReportLine."Document No.");
        ExpenseReportLineVATSpec.SetRange("Document Line No.", ExpenseReportLine."Line No.");
        if ExpenseReportLineVATSpec.FindSet() then begin
            PostNonRefundableJnlLineFromSpecs(ExpenseReportHeader, ExpenseReportLine, ExpenseReportLineVATSpec);
            exit;
        end;

        if PostItemizedJnlLines(ExpenseReportHeader, ExpenseReportLine, PostedExpReportLine, false, RefundableAmount, RefundableLCY) then begin
            PostRoundingDifferenceOnCurrency(
                ExpenseReportHeader, ExpenseReportLine,
                ExpenseReportLine."Reimbursable Amount" - RefundableAmount,
                ExpenseReportLine."Reimbursable Amount (LCY)" - RefundableLCY);
            exit;
        end;

        CreateGenJournalLine(GenJournalLine, ExpenseReportHeader, PostedExpReportLine);
        SetupNonRefundableAccount(GenJournalLine, ExpenseReportHeader, ExpenseReportLine);
        SetupSourceCodeAndDimensions(GenJournalLine, ExpenseReportLine."Dimension Set ID");
        OnBeforePostExpenseGenJournalLine(GenJournalLine, ExpenseReportHeader, ExpenseReportLine);
        if not ExpenseReportLine.Refundable then
            GlobalExpenseLedgerEntry.CopyFromGenJnlLine(GenJournalLine);

        GenJnlPostLine.RunWithCheck(GenJournalLine);

        RefundableAmount := GenJournalLine.Amount + GenJournalLine."VAT Amount";
        RefundableLCY := GenJournalLine."Amount (LCY)" + GenJournalLine."VAT Amount (LCY)";
        PostRoundingDifferenceOnCurrency(
            ExpenseReportHeader, ExpenseReportLine,
            ExpenseReportLine."Reimbursable Amount" - RefundableAmount,
            ExpenseReportLine."Reimbursable Amount (LCY)" - RefundableLCY);
    end;

    local procedure PostItemizedJnlLines(ExpenseReportHeader: Record "Expense Report Header"; ExpenseReportLine: Record "Expense Report Line"; PostedExpReportLine: Record "Posted Expense Report Line"; Refundable: Boolean; var PostedAmount: Decimal; var PostedAmountLCY: Decimal): Boolean
    var
        TempExpenseReportLineItem: Record "Expense Report Line Item" temporary;
        TempExpenseCategory: Record "Expense Category" temporary;
        TempExpenseSubcategory: Record "Expense Subcategory" temporary;
        TempExpensePostingGroup: Record "Expense Posting Group" temporary;
        ItemExpenseReportLine: Record "Expense Report Line";
        GenJournalLine: Record "Gen. Journal Line";
        ProjectGenJournalLine: Record "Gen. Journal Line";
        OriginalAmountToEmployee: Decimal;
        OriginalAmountToEmployeeLCY: Decimal;
        ProjectAmountLCY: Decimal;
        EntryCopied: Boolean;
    begin
        if not BufferItemizationsForPosting(ExpenseReportLine, TempExpenseReportLineItem, TempExpenseSubcategory) then
            exit(false);

        OriginalAmountToEmployee := AmountToEmployee;
        OriginalAmountToEmployeeLCY := AmountToEmployeeLCY;
        TempExpenseReportLineItem.FindSet();
        repeat
            ItemExpenseReportLine := ExpenseReportLine;
            ItemExpenseReportLine."Expense Category" := TempExpenseReportLineItem."Expense Category Code";
            ItemExpenseReportLine."Expense Subcategory Code" := TempExpenseReportLineItem."Expense Subcategory Code";
            ItemExpenseReportLine.Amount := TempExpenseReportLineItem.Amount;
            ItemExpenseReportLine."Non-Refundable Amount" := 0;
            if ItemExpenseReportLine.Refundable and not TempExpenseReportLineItem.Refundable then
                ItemExpenseReportLine."Non-Refundable Amount" := TempExpenseReportLineItem.Amount;
            ItemExpenseReportLine.UpdateAmounts();

            Clear(GenJournalLine);
            CreateGenJournalLine(GenJournalLine, ExpenseReportHeader, PostedExpReportLine);
            GenJournalLine.Validate("Expense Category", ItemExpenseReportLine."Expense Category");
            GenJournalLine.Validate("Expense Subcategory Code", ItemExpenseReportLine."Expense Subcategory Code");
            GenJournalLine.Validate(Description, ItemExpenseReportLine.UpdatePostingDescription());
            GetCachedItemPostingGroup(ItemExpenseReportLine, TempExpenseCategory, TempExpenseSubcategory, TempExpensePostingGroup);
            if Refundable then
                SetupRefundableAccount(GenJournalLine, ExpenseReportHeader, ItemExpenseReportLine, TempExpensePostingGroup)
            else
                SetupNonRefundableAccount(GenJournalLine, ExpenseReportHeader, ItemExpenseReportLine, TempExpensePostingGroup);
            SetupSourceCodeAndDimensions(GenJournalLine, ExpenseReportLine."Dimension Set ID");
            OnBeforePostExpenseGenJournalLine(GenJournalLine, ExpenseReportHeader, ExpenseReportLine);

            if (GenJournalLine.Amount <> 0) or (GenJournalLine."Amount (LCY)" <> 0) then begin
                if not EntryCopied then begin
                    if Refundable or not ExpenseReportLine.Refundable then begin
                        GlobalExpenseLedgerEntry.CopyFromGenJnlLine(GenJournalLine);
                        // The expense ledger summarizes the parent, not the first posted item.
                        GlobalExpenseLedgerEntry.CopyFromPostedExpenseReportLine(PostedExpReportLine);
                    end;
                    ProjectGenJournalLine := GenJournalLine;
                    EntryCopied := true;
                end;
                ProjectAmountLCY += GenJournalLine."Amount (LCY)";
                GenJnlPostLine.RunWithCheck(GenJournalLine);
                PostedAmount += GenJournalLine.Amount + GenJournalLine."VAT Amount";
                PostedAmountLCY += GenJournalLine."Amount (LCY)" + GenJournalLine."VAT Amount (LCY)";
            end;
        until TempExpenseReportLineItem.Next() = 0;

        // Reimburse the parent total once, independently of per-item currency rounding.
        AmountToEmployee := OriginalAmountToEmployee;
        AmountToEmployeeLCY := OriginalAmountToEmployeeLCY;
        if not Refundable or (ExpenseReportLine."Reimbursement Type" = ExpenseReportLine."Reimbursement Type"::"Employee Paid") then begin
            AmountToEmployee += ExpenseReportLine."Reimbursable Amount";
            AmountToEmployeeLCY += ExpenseReportLine."Reimbursable Amount (LCY)";
        end;
        if Refundable then begin
            GlobalExpenseLedgerEntry."Refundable Amount" := ExpenseReportLine."Refundable Amount";
            GlobalExpenseLedgerEntry."Refundable Amount (LCY)" := ExpenseReportLine."Refundable Amount (LCY)";
            if EntryCopied and (ExpenseReportLine."Job No." <> '') then begin
                ProjectGenJournalLine."Amount (LCY)" := ProjectAmountLCY;
                PostedExpReportLine."Job Ledger Entry No." := PostProjectJnlLine(PostedExpReportLine, PostedExpenseReportHeader, ProjectGenJournalLine);
                PostedExpReportLine.Modify();
            end;
        end;
        exit(true);
    end;

    local procedure BufferItemizationsForPosting(ExpenseReportLine: Record "Expense Report Line"; var TempExpenseReportLineItem: Record "Expense Report Line Item" temporary; var TempExpenseSubcategory: Record "Expense Subcategory" temporary): Boolean
    var
        ExpenseReportLineItem: Record "Expense Report Line Item";
        HasPostingGroup: Boolean;
    begin
        // Policy-only itemizations do not determine the parent's financial amounts.
        if ExpenseReportLine.IsEnforcedItemizationRequired() then
            exit(false);

        ExpenseReportLineItem.SetRange("Expense Report No.", ExpenseReportLine."Document No.");
        ExpenseReportLineItem.SetRange("Expense Report Line No.", ExpenseReportLine."Line No.");
        if not ExpenseReportLineItem.FindSet() then
            exit(false);

        if ExpenseReportLine."Expense Subcategory Code" <> '' then begin
            GetCachedItemSubcategory(ExpenseReportLine."Expense Category", ExpenseReportLine."Expense Subcategory Code", TempExpenseSubcategory);
            HasPostingGroup := TempExpenseSubcategory."Posting Group" <> '';
        end;
        repeat
            TempExpenseReportLineItem := ExpenseReportLineItem;
            TempExpenseReportLineItem.Insert();
            if not HasPostingGroup and (ExpenseReportLineItem."Expense Subcategory Code" <> '') then begin
                GetCachedItemSubcategory(ExpenseReportLineItem."Expense Category Code", ExpenseReportLineItem."Expense Subcategory Code", TempExpenseSubcategory);
                HasPostingGroup := TempExpenseSubcategory."Posting Group" <> '';
            end;
        until ExpenseReportLineItem.Next() = 0;
        exit(HasPostingGroup);
    end;

    local procedure GetCachedItemSubcategory(ExpenseCategoryCode: Code[20]; ExpenseSubcategoryCode: Code[20]; var TempExpenseSubcategory: Record "Expense Subcategory" temporary)
    var
        ExpenseSubcategory: Record "Expense Subcategory";
    begin
        if TempExpenseSubcategory.Get(ExpenseCategoryCode, ExpenseSubcategoryCode) then
            exit;

        ExpenseSubcategory.Get(ExpenseCategoryCode, ExpenseSubcategoryCode);
        TempExpenseSubcategory := ExpenseSubcategory;
        TempExpenseSubcategory.Insert();
    end;

    local procedure GetCachedItemPostingGroup(ExpenseReportLine: Record "Expense Report Line"; var TempExpenseCategory: Record "Expense Category" temporary; var TempExpenseSubcategory: Record "Expense Subcategory" temporary; var TempExpensePostingGroup: Record "Expense Posting Group" temporary)
    var
        ExpenseCategory: Record "Expense Category";
        ExpensePostingGroup: Record "Expense Posting Group";
        PostingGroupCode: Code[20];
    begin
        if not TempExpenseCategory.Get(ExpenseReportLine."Expense Category") then begin
            ExpenseCategory.Get(ExpenseReportLine."Expense Category");
            TempExpenseCategory := ExpenseCategory;
            TempExpenseCategory.Insert();
        end;

        PostingGroupCode := TempExpenseCategory."Posting Group";
        if ExpenseReportLine."Expense Subcategory Code" <> '' then begin
            GetCachedItemSubcategory(ExpenseReportLine."Expense Category", ExpenseReportLine."Expense Subcategory Code", TempExpenseSubcategory);
            if TempExpenseSubcategory."Posting Group" <> '' then
                PostingGroupCode := TempExpenseSubcategory."Posting Group";
        end;

        if not TempExpensePostingGroup.Get(PostingGroupCode) then begin
            ExpensePostingGroup.Get(PostingGroupCode);
            TempExpensePostingGroup := ExpensePostingGroup;
            TempExpensePostingGroup.Insert();
        end;
    end;

    local procedure PostNonRefundableJnlLineFromSpecs(ExpenseReportHeader: Record "Expense Report Header"; ExpenseReportLine: Record "Expense Report Line"; var ExpenseReportLineVATSpec: Record "Expense Report Line VAT Spec.")
    var
        GenJournalLine: Record "Gen. Journal Line";
        GlobalEntryCopied: Boolean;
        PostedAmount: Decimal;
        PostedAmountLCY: Decimal;
    begin
        // Each spec row produces its own Gen. Journal Line and VAT Entry.
        // Amounts are taken directly from the spec — no proportional splitting.
        repeat
            Clear(GenJournalLine);
            CreateGenJournalLineFromSpec(GenJournalLine, ExpenseReportHeader, ExpenseReportLine, ExpenseReportLineVATSpec, PostedExpenseReportLine);
            SetupNonRefundableAccountForSpec(GenJournalLine);
            SetupSourceCodeAndDimensions(GenJournalLine, ExpenseReportLine."Dimension Set ID");
            OnBeforePostExpenseGenJournalLine(GenJournalLine, ExpenseReportHeader, ExpenseReportLine);
            if not GlobalEntryCopied then begin
                if not ExpenseReportLine.Refundable then
                    GlobalExpenseLedgerEntry.CopyFromGenJnlLine(GenJournalLine);
                GlobalEntryCopied := true;
            end;

            GenJnlPostLine.RunWithCheck(GenJournalLine);
            PostedAmount += ExpenseReportLineVATSpec."VAT Base Amount (RCY)" + ExpenseReportLineVATSpec."VAT Amount (RCY)";
            PostedAmountLCY += ExpenseReportLineVATSpec."VAT Base Amount (LCY)" + ExpenseReportLineVATSpec."VAT Amount (LCY)";
        until ExpenseReportLineVATSpec.Next() = 0;

        // Accumulate employee reimbursement amount once per line.
        AmountToEmployee += ExpenseReportLine."Reimbursable Amount";
        AmountToEmployeeLCY += ExpenseReportLine."Reimbursable Amount (LCY)";
        PostRoundingDifferenceOnCurrency(
            ExpenseReportHeader, ExpenseReportLine,
            ExpenseReportLine."Reimbursable Amount" - PostedAmount,
            ExpenseReportLine."Reimbursable Amount (LCY)" - PostedAmountLCY);
    end;

    local procedure SetupNonRefundableAccountForSpec(var GenJournalLine: Record "Gen. Journal Line")
    var
        ExpenseCategory: Record "Expense Category";
        ExpensePostingGroup: Record "Expense Posting Group";
    begin
        ExpenseCategory.Get(GenJournalLine."Expense Category");
        ExpensePostingGroup.Get(ExpenseCategory.GetPostingGroupCode(GenJournalLine."Expense Subcategory Code"));
        ExpensePostingGroup.TestField("Non-Refundable Debit Account");

        GenJournalLine.Validate("Account Type", GenJournalLine."Account Type"::"G/L Account");
        GenJournalLine."Account No." := ExpensePostingGroup."Non-Refundable Debit Account";
    end;

    local procedure PostProjectJnlLine(PostedExpReportLine: Record "Posted Expense Report Line"; PostedExpReportHeader: Record "Posted Expense Report Header"; GenJournalLine: Record "Gen. Journal Line"): Integer
    var
        ProjectJournalLine: Record "Job Journal Line";
        ExpenseCategory: Record "Expense Category";
        ExpensePostingGroup: Record "Expense Posting Group";
        JobPostLine: Codeunit "Job Jnl.-Post Line";
        JobLedgEntryNo: Integer;
    begin
        SourceCodeSetup.TestField("Job Journal");
        PostedExpReportLine.TestField("Job Task No.");

        // Project costs remain aggregated on the parent category account.
        ExpenseCategory.Get(PostedExpReportLine."Expense Category");
        ExpensePostingGroup.Get(ExpenseCategory."Posting Group");
        ExpensePostingGroup.TestField("Refundable Debit Account");

        ProjectJournalLine.Init();
        ProjectJournalLine."Source Code" := SourceCodeSetup."Job Journal";
        ProjectJournalLine.Validate("Line Type", ProjectJournalLine."Line Type"::Billable);
        ProjectJournalLine.Validate("Posting Date", PostedExpReportHeader."Posting Date");
        ProjectJournalLine.Validate("Document No.", PostedExpReportHeader."No.");
        ProjectJournalLine.Validate("Job No.", PostedExpReportLine."Job No.");
        ProjectJournalLine.Validate("Job Task No.", PostedExpReportLine."Job Task No.");
        ProjectJournalLine.Validate(Type, ProjectJournalLine.Type::"G/L Account");
        ProjectJournalLine.Validate("No.", ExpensePostingGroup."Refundable Debit Account");
        ProjectJournalLine.Validate(Quantity, 1);
        ProjectJournalLine.Validate("Unit Cost (LCY)", GenJournalLine."Amount (LCY)");
        ProjectJournalLine.Validate("Unit Price (LCY)", GenJournalLine."Amount (LCY)");
        ProjectJournalLine."Expense Report No." := PostedExpReportHeader."No.";
        ProjectJournalLine."Expense Report Line No." := PostedExpReportLine."Line No.";
        JobLedgEntryNo := JobPostLine.RunWithCheck(ProjectJournalLine);

        exit(JobLedgEntryNo);
    end;

    local procedure PostEmployeeEntry(ExpenseReportHeader: Record "Expense Report Header")
    var
        GenJournalLine: Record "Gen. Journal Line";
    begin
        GenJournalLine.Init();
        GenJournalLine.Validate("Account Type", GenJournalLine."Account Type"::Employee);
        GenJournalLine.Validate("Posting Date", ExpenseReportHeader."Posting Date");
        GenJournalLine.Validate("Document Type", GenJournalLine."Document Type"::Invoice);
        GenJournalLine.Validate("Document No.", PostedExpenseReportHeader."No.");
        GenJournalLine.Validate("Expense User No.", ExpenseReportHeader."Expense User No.");
        GenJournalLine.Validate("Account No.", ExpenseUser."Employee No.");
        GenJournalLine.Validate("Posting Group", ExpenseReportHeader."Employee Posting Group");
        GenJournalLine.Validate("Currency Code", ExpenseReportHeader."Reimbursement Currency Code");
        GenJournalLine.Validate("Source Currency Code", ExpenseReportHeader."Reimbursement Currency Code");
        GenJournalLine."Currency Factor" := ExpenseReportHeader."Reimbursement Currency Factor";
        GenJournalLine.Amount := -AmountToEmployee;
        GenJournalLine."Amount (LCY)" := -AmountToEmployeeLCY;
        if ExpenseReportHeader.Description <> '' then begin
            GenJournalLine.Validate(Description, ExpenseReportHeader.Description);
            GenJournalLine.Validate("Keep Description", true);
        end;

        SetupSourceCodeAndDimensions(GenJournalLine, ExpenseReportHeader."Dimension Set ID");
        GenJournalLine."System-Created Entry" := true;

        OnBeforePostEmployeeEntry(GenJournalLine, ExpenseReportHeader, PostedExpenseReportHeader);
        GenJnlPostLine.RunWithCheck(GenJournalLine);
        OnAfterPostEmployeeEntry(GenJournalLine, ExpenseReportHeader, PostedExpenseReportHeader);
    end;

    local procedure UpdateLastPostingNos(var ExpenseReportHeader: Record "Expense Report Header")
    begin
        ExpenseReportHeader."Last Posting No." := ExpenseReportHeader."Posting No.";
        ExpenseReportHeader."Posting No." := '';
    end;

    local procedure UpdateVATInformationOnGenJnlLine(var GenJournalLine: Record "Gen. Journal Line"; ExpenseReportLine: Record "Expense Report Line")
    var
        Vendor: Record Vendor;
    begin
        ExpenseReportLine.TestField("Vendor No.");
        Vendor.SetLoadFields("Country/Region Code", "VAT Registration No.");
        Vendor.Get(ExpenseReportLine."Vendor No.");
        GenJournalLine."VAT %" := ExpenseReportLine."VAT %";
        GenJournalLine."Bill-to/Pay-to No." := Vendor."No.";
        GenJournalLine."Country/Region Code" := Vendor."Country/Region Code";
        GenJournalLine."VAT Registration No." := Vendor."VAT Registration No.";
        GenJournalLine."VAT Calculation Type" := ExpenseReportLine."VAT Calculation Type";
        GenJournalLine."VAT Posting" := GenJournalLine."VAT Posting"::"Manual VAT Entry";

        GenJournalLine.Validate("VAT Bus. Posting Group", ExpenseReportLine."VAT Bus. Posting Group");
        GenJournalLine.Validate("VAT Prod. Posting Group", ExpenseReportLine."VAT Prod. Posting Group");
        if (GenJournalLine."VAT Bus. Posting Group" <> '') or (GenJournalLine."VAT Prod. Posting Group" <> '') then
            GenJournalLine.Validate("Gen. Posting Type", GenJournalLine."Gen. Posting Type"::Purchase);
    end;

    local procedure CreateGenJournalLine(var GenJournalLine: Record "Gen. Journal Line"; ExpenseReportHeader: Record "Expense Report Header"; PostedExpReportLine: Record "Posted Expense Report Line")
    begin
        GenJournalLine.Init();
        GenJournalLine.Validate("Posting Date", ExpenseReportHeader."Posting Date");
        GenJournalLine.Validate("Document Type", GenJournalLine."Document Type"::Invoice);
        GenJournalLine.Validate("Document No.", PostedExpReportLine."Document No.");
        GenJournalLine.Validate("Expense User No.", ExpenseReportHeader."Expense User No.");
        GenJournalLine.Validate("Expense Category", PostedExpReportLine."Expense Category");
        GenJournalLine.Validate("Expense Subcategory Code", PostedExpReportLine."Expense Subcategory Code");
        GenJournalLine.Validate(Description, PostedExpReportLine.Description);
        GenJournalLine.Validate("Keep Description", true);
    end;

    /// <summary>
    /// Initialises a Gen. Journal Line whose amounts, VAT fields, and expense classification come
    /// directly from a single <see cref="Exp. Report Line VAT Spec."/> row. The posting engine
    /// creates the VAT Entry and routes non-deductible VAT via VAT Posting Setup automatically.
    /// </summary>
    local procedure CreateGenJournalLineFromSpec(var GenJournalLine: Record "Gen. Journal Line"; ExpenseReportHeader: Record "Expense Report Header"; ExpenseReportLine: Record "Expense Report Line"; ExpenseReportLineVATSpec: Record "Expense Report Line VAT Spec."; PostedExpReportLine: Record "Posted Expense Report Line")
    var
        Vendor: Record Vendor;
    begin
        GenJournalLine.Init();
        GenJournalLine.Validate("Posting Date", ExpenseReportHeader."Posting Date");
        GenJournalLine.Validate("Document Type", GenJournalLine."Document Type"::Invoice);
        GenJournalLine.Validate("Document No.", PostedExpReportLine."Document No.");
        GenJournalLine.Validate("Expense User No.", ExpenseReportHeader."Expense User No.");
        GenJournalLine.Validate("Keep Description", true);

        // Use spec-level expense category/subcategory when present; fall back to parent line.
        if ExpenseReportLineVATSpec."Expense Category" <> '' then begin
            GenJournalLine.Validate("Expense Category", ExpenseReportLineVATSpec."Expense Category");
            GenJournalLine.Validate("Expense Subcategory Code", ExpenseReportLineVATSpec."Expense Subcategory");
        end else begin
            GenJournalLine.Validate("Expense Category", ExpenseReportLine."Expense Category");
            GenJournalLine.Validate("Expense Subcategory Code", ExpenseReportLine."Expense Subcategory Code");
        end;
        GenJournalLine.Validate(
            Description,
            ExpenseReportLine.UpdatePostingDescription(GenJournalLine."Expense Category", GenJournalLine."Expense Subcategory Code"));

        GenJournalLine.Validate("Currency Code", ExpenseReportHeader."Reimbursement Currency Code");
        GenJournalLine.Validate("Source Currency Code", ExpenseReportHeader."Reimbursement Currency Code");
        GenJournalLine."Currency Factor" := ExpenseReportHeader."Reimbursement Currency Factor";

        // Amounts come directly from the spec row in reimbursement currency and LCY.
        GenJournalLine."Gen. Posting Type" := GenJournalLine."Gen. Posting Type"::Purchase;
        GenJournalLine.Amount := ExpenseReportLineVATSpec."VAT Base Amount (RCY)";
        GenJournalLine."Amount (LCY)" := ExpenseReportLineVATSpec."VAT Base Amount (LCY)";
        GenJournalLine."Source Currency Amount" := GenJournalLine.Amount;
        if ExpenseReportLineVATSpec."Reclaim Status" = ExpenseReportLineVATSpec."Reclaim Status"::"Approved" then begin
            GenJournalLine."VAT Bus. Posting Group" := ExpenseReportLineVATSpec."VAT Bus. Posting Group";
            GenJournalLine."VAT Prod. Posting Group" := ExpenseReportLineVATSpec."VAT Prod. Posting Group";
            GenJournalLine."VAT Posting" := GenJournalLine."VAT Posting"::"Manual VAT Entry";
            GenJournalLine."VAT Calculation Type" := ExpenseReportLine."VAT Calculation Type";
            GenJournalLine."VAT %" := ExpenseReportLineVATSpec."VAT %";
            GenJournalLine."VAT Base Amount" := ExpenseReportLineVATSpec."VAT Base Amount (RCY)";
            GenJournalLine."VAT Base Amount (LCY)" := ExpenseReportLineVATSpec."VAT Base Amount (LCY)";
            GenJournalLine."VAT Amount" := ExpenseReportLineVATSpec."VAT Amount (RCY)";
            GenJournalLine."VAT Amount (LCY)" := ExpenseReportLineVATSpec."VAT Amount (LCY)";
            GenJournalLine."Source Curr. VAT Base Amount" := ExpenseReportLineVATSpec."VAT Base Amount (RCY)";
            GenJournalLine."Source Curr. VAT Amount" := ExpenseReportLineVATSpec."VAT Amount (RCY)";
        end else begin
            // VAT is not reclaimable: include VAT in the expense amount (gross) and do not create a VAT entry.
            GenJournalLine.Amount := ExpenseReportLineVATSpec."VAT Base Amount (RCY)" + ExpenseReportLineVATSpec."VAT Amount (RCY)";
            GenJournalLine."Amount (LCY)" := ExpenseReportLineVATSpec."VAT Base Amount (LCY)" + ExpenseReportLineVATSpec."VAT Amount (LCY)";
            GenJournalLine."Source Currency Amount" := GenJournalLine.Amount;
            GenJournalLine."VAT Posting" := GenJournalLine."VAT Posting"::"Automatic VAT Entry";
            GenJournalLine."VAT %" := 0;
            GenJournalLine."VAT Amount" := 0;
            GenJournalLine."VAT Amount (LCY)" := 0;
            GenJournalLine."VAT Base Amount" := 0;
            GenJournalLine."VAT Base Amount (LCY)" := 0;
            GenJournalLine."VAT Bus. Posting Group" := '';
            GenJournalLine."VAT Prod. Posting Group" := '';
            GenJournalLine."Gen. Posting Type" := GenJournalLine."Gen. Posting Type"::" ";
        end;

        // Vendor details for VAT registration tracing.
        if ExpenseReportLine."Vendor No." <> '' then begin
            Vendor.SetLoadFields("Country/Region Code", "VAT Registration No.");
            Vendor.Get(ExpenseReportLine."Vendor No.");
            GenJournalLine."Bill-to/Pay-to No." := Vendor."No.";
            GenJournalLine."Country/Region Code" := Vendor."Country/Region Code";
            GenJournalLine."VAT Registration No." := Vendor."VAT Registration No.";
        end;

        GenJournalLine."System-Created Entry" := true;
    end;

    local procedure SetupNonDeductibleVATForSpec(var GenJournalLine: Record "Gen. Journal Line"; ExpenseReportLineVATSpec: Record "Expense Report Line VAT Spec.")
    begin
        if ExpenseReportLineVATSpec."Reclaim Status" <> ExpenseReportLineVATSpec."Reclaim Status"::Approved then
            exit;
        if (ExpenseReportLineVATSpec."Reclaim %" = 100) or (ExpenseReportLineVATSpec."VAT Amount (LCY)" = 0) then
            exit;

        VATSetup.Get();
        if not VATSetup."Enable Non-Deductible VAT" then begin
            VATSetup."Enable Non-Deductible VAT" := true;
            VATSetup.Modify();
            DisableNonDeductibleVATAfterPost := true;
        end;
        GenJournalLine.Validate("Non-Deductible VAT %", 100 - ExpenseReportLineVATSpec."Reclaim %");
        GenJournalLine.Validate("Non-Deductible VAT Base", ExpenseReportLineVATSpec."VAT Base Amount (RCY)" * (100 - ExpenseReportLineVATSpec."Reclaim %") / 100);
        GenJournalLine.Validate("Non-Deductible VAT Amount", ExpenseReportLineVATSpec."VAT Amount (RCY)" - ExpenseReportLineVATSpec."Reclaim VAT Amount (RCY)");
        GenJournalLine.Validate("Non-Deductible VAT Base LCY", ExpenseReportLineVATSpec."VAT Base Amount (LCY)" * (100 - ExpenseReportLineVATSpec."Reclaim %") / 100);
        GenJournalLine.Validate("Non-Deductible VAT Amount LCY", ExpenseReportLineVATSpec."VAT Amount (LCY)" - ExpenseReportLineVATSpec."Reclaim VAT Amount (LCY)");
        GenJournalLine."Source Curr. VAT Amount" := ExpenseReportLineVATSpec."Reclaim VAT Amount (RCY)";
    end;

    local procedure SetupRefundableAccount(var GenJournalLine: Record "Gen. Journal Line"; ExpenseReportHeader: Record "Expense Report Header"; ExpenseReportLine: Record "Expense Report Line")
    var
        ExpenseCategory: Record "Expense Category";
        ExpensePostingGroup: Record "Expense Posting Group";
    begin
        ExpenseCategory.Get(ExpenseReportLine."Expense Category");
        ExpensePostingGroup.Get(ExpenseCategory.GetPostingGroupCode(ExpenseReportLine."Expense Subcategory Code"));
        SetupRefundableAccount(GenJournalLine, ExpenseReportHeader, ExpenseReportLine, ExpensePostingGroup);
    end;

    local procedure SetupRefundableAccount(var GenJournalLine: Record "Gen. Journal Line"; ExpenseReportHeader: Record "Expense Report Header"; ExpenseReportLine: Record "Expense Report Line"; ExpensePostingGroup: Record "Expense Posting Group")
    begin
        ExpensePostingGroup.TestField("Refundable Debit Account");

        GenJournalLine.Validate("Account Type", GenJournalLine."Account Type"::"G/L Account");
        GenJournalLine."Account No." := ExpensePostingGroup."Refundable Debit Account";

        GenJournalLine.Validate("Currency Code", PostedExpenseReportHeader."Reimbursement Currency Code");
        GenJournalLine.Validate("Source Currency Code", PostedExpenseReportHeader."Reimbursement Currency Code");
        if ExpenseReportLine."VAT Liable" then
            UpdateVATInformationOnGenJnlLine(GenJournalLine, ExpenseReportLine);

        GenJournalLine.Amount := ExpenseReportLine."Refundable Amount";
        GenJournalLine."Amount (LCY)" := ExpenseReportLine."Refundable Amount (LCY)";

        UpdateVATAmount(
            GenJournalLine.Amount, GenJournalLine."Amount (LCY)",
            GenJournalLine."VAT Amount", GenJournalLine."VAT Amount (LCY)",
            GenJournalLine."VAT Base Amount", GenJournalLine."VAT Base Amount (LCY)",
            ExpenseReportHeader, ExpenseReportLine);

        GenJournalLine."Currency Factor" := PostedExpenseReportHeader."Reimbursement Currency Factor";
        GenJournalLine."Source Currency Amount" := GenJournalLine.Amount;
        if ExpenseReportLine."Reimbursement Type" = ExpenseReportLine."Reimbursement Type"::"Employee Paid" then begin
            AmountToEmployee += ExpenseReportLine."Reimbursable Amount";
            AmountToEmployeeLCY += ExpenseReportLine."Reimbursable Amount (LCY)";
        end;

        GenJournalLine."Spend Request No." := ExpenseReportLine."Spend Request No.";
        GenJournalLine."Spend Request Close" := ExpenseReportLine."Spend Request Close";
        GenJournalLine."System-Created Entry" := true;
    end;

    local procedure SetupCompanyPaidAccount(var GenJournalLine: Record "Gen. Journal Line"; ExpenseReportHeader: Record "Expense Report Header"; ExpenseReportLine: Record "Expense Report Line")
    var
        EmployeePostingGroup: Record "Employee Posting Group";
    begin
        EmployeePostingGroup.Get(ExpenseReportHeader."Employee Posting Group");
        if ExpenseReportLine."Reimbursement Type" = ExpenseReportLine."Reimbursement Type"::"Company Paid" then
            GenJournalLine.Validate("Account Type", GenJournalLine."Account Type"::"G/L Account");
        if ExpenseReportLine."Reimbursement Type" = ExpenseReportLine."Reimbursement Type"::"Company Paid" then
            GenJournalLine."Account No." := EmployeePostingGroup.GetExpensePayableBankPaidAccount();
        if ExpenseReportLine."Reimbursement Type" = ExpenseReportLine."Reimbursement Type"::"Credit Card" then
            if ExpenseReportLine."Credit Card Feed No." = 0 then begin
                GenJournalLine.Validate("Account Type", GenJournalLine."Account Type"::"G/L Account");
                GenJournalLine."Account No." := EmployeePostingGroup.GetExpensePayableCardPaidAccount();
            end else
                SetupCorpCardBankAccount(GenJournalLine, ExpenseReportLine."Credit Card Feed No.");

        GenJournalLine.Validate("Currency Code", PostedExpenseReportHeader."Reimbursement Currency Code");
        GenJournalLine.Validate("Source Currency Code", PostedExpenseReportHeader."Reimbursement Currency Code");

        GetCompanyPaidAmount(ExpenseReportHeader, ExpenseReportLine, GenJournalLine.Amount, GenJournalLine."Amount (LCY)");

        GenJournalLine."Currency Factor" := PostedExpenseReportHeader."Reimbursement Currency Factor";
        GenJournalLine."Source Currency Amount" := GenJournalLine.Amount;
        if GenJournalLine."Account Type" = GenJournalLine."Account Type"::"G/L Account" then begin
            GenJournalLine."VAT Base Amount" := GenJournalLine.Amount;
            GenJournalLine."VAT Base Amount (LCY)" := GenJournalLine."Amount (LCY)";
        end;

        GenJournalLine."System-Created Entry" := true;
    end;

    local procedure SetupCorpCardBankAccount(var GenJournalLine: Record "Gen. Journal Line"; CorpCardTransEntryNo: Integer)
    var
        BankAccount: Record "Bank Account";
        CorpCard: Record "EA Corp Card";
        CorpCardProvider: Record "EA Corp Card Provider";
        CorpCardTrans: Record "EA Corp Card Trans";
    begin
        CorpCardTrans.LockTable();
        CorpCardTrans.Get(CorpCardTransEntryNo);
        CorpCard.Get(CorpCardTrans."Card Id");
        CorpCard.TestField(Blocked, false);
        CorpCardProvider.Get(CorpCardTrans."Provider Code");
        CorpCardProvider.TestField("Corp Card Bank Account No.");
        BankAccount.Get(CorpCardProvider."Corp Card Bank Account No.");
        BankAccount.TestField("Bank Acc. Posting Group");

        GenJournalLine.Validate("Account Type", GenJournalLine."Account Type"::"Bank Account");
        GenJournalLine.Validate("Account No.", BankAccount."No.");
        GenJournalLine."EA Corp Card Trans Entry No." := CorpCardTransEntryNo;
    end;

    local procedure SetupNonRefundableAccount(var GenJournalLine: Record "Gen. Journal Line"; ExpenseReportHeader: Record "Expense Report Header"; ExpenseReportLine: Record "Expense Report Line")
    var
        ExpenseCategory: Record "Expense Category";
        ExpensePostingGroup: Record "Expense Posting Group";
    begin
        ExpenseCategory.Get(ExpenseReportLine."Expense Category");
        ExpensePostingGroup.Get(ExpenseCategory.GetPostingGroupCode(ExpenseReportLine."Expense Subcategory Code"));
        SetupNonRefundableAccount(GenJournalLine, ExpenseReportHeader, ExpenseReportLine, ExpensePostingGroup);
    end;

    local procedure SetupNonRefundableAccount(var GenJournalLine: Record "Gen. Journal Line"; ExpenseReportHeader: Record "Expense Report Header"; ExpenseReportLine: Record "Expense Report Line"; ExpensePostingGroup: Record "Expense Posting Group")
    begin
        ExpensePostingGroup.TestField("Non-Refundable Debit Account");

        GenJournalLine.Validate("Account Type", GenJournalLine."Account Type"::"G/L Account");
        GenJournalLine."Account No." := ExpensePostingGroup."Non-Refundable Debit Account";
        GenJournalLine.Validate("Currency Code", PostedExpenseReportHeader."Reimbursement Currency Code");
        GenJournalLine.Validate("Source Currency Code", PostedExpenseReportHeader."Reimbursement Currency Code");

        GetNonRefundableAmount(ExpenseReportHeader, ExpenseReportLine, GenJournalLine.Amount, GenJournalLine."Amount (LCY)");

        GenJournalLine."Currency Factor" := PostedExpenseReportHeader."Reimbursement Currency Factor";
        GenJournalLine."Source Currency Amount" := GenJournalLine.Amount;

        AmountToEmployee += ExpenseReportLine."Reimbursable Amount";
        AmountToEmployeeLCY += ExpenseReportLine."Reimbursable Amount (LCY)";

        GenJournalLine."System-Created Entry" := true;
    end;

    local procedure SetupRefundableAccountForSpec(var GenJournalLine: Record "Gen. Journal Line"; ExpenseReportLine: Record "Expense Report Line")
    var
        ExpenseCategory: Record "Expense Category";
        ExpensePostingGroup: Record "Expense Posting Group";
    begin
        ExpenseCategory.Get(GenJournalLine."Expense Category");
        ExpensePostingGroup.Get(ExpenseCategory.GetPostingGroupCode(GenJournalLine."Expense Subcategory Code"));
        ExpensePostingGroup.TestField("Refundable Debit Account");

        GenJournalLine.Validate("Account Type", GenJournalLine."Account Type"::"G/L Account");
        GenJournalLine."Account No." := ExpensePostingGroup."Refundable Debit Account";

        GenJournalLine."Spend Request No." := ExpenseReportLine."Spend Request No.";
        GenJournalLine."Spend Request Close" := ExpenseReportLine."Spend Request Close";
        GenJournalLine."System-Created Entry" := true;
    end;

    local procedure GetCompanyPaidAmount(ExpenseReportHeader: Record "Expense Report Header"; ExpenseReportLine: Record "Expense Report Line"; var Amount: Decimal; var AmountLCY: Decimal)
    var
        ExpenseCurrency: Record Currency;
        ReimbursementCurrency: Record Currency;
        CurrencyExchangeRate: Record "Currency Exchange Rate";
    begin
        ReimbursementCurrency.Initialize(ExpenseReportHeader."Reimbursement Currency Code");
        ExpenseCurrency.Initialize(ExpenseReportLine."Expense Currency Code");

        // The conversion date and currency factor to consider for Company Paid calculation will depend on the setup in Expense Agent Setup. 
        // If the setup is based on posting date, then the conversion date will be the posting date of the expense report. 
        // If the setup is based on expense date, then the conversion date will be the expense date of the line.

        // For Company Paid amount calculation, we need to consider the exchange rate on conversion date based on the setup.
        // Because We need to post rounding difference on Refundable amount if the exchange rate on posting date is different from the exchange rate based on expense date in setup.
        // so we need to consider exchange rate on conversion date to calculate the accurate Company Paid amount in LCY and calculate the rounding difference on refundable amount.
        Amount := -(ExpenseReportLine.Amount - ExpenseReportLine."Non-Refundable Amount");
        AmountLCY :=
            Round(
                CurrencyExchangeRate.ExchangeAmtFCYToLCY(
                    ExpenseReportLine.GetReimbursementConversionDate(),
                    ExpenseCurrency.Code,
                    Amount,
                    CurrencyExchangeRate.ExchangeRate(ExpenseReportLine.GetReimbursementConversionDate(), ExpenseCurrency.Code)),
                ExpenseCurrency."Amount Rounding Precision");
        if ExpenseCurrency.Code <> ReimbursementCurrency.Code then
            Amount :=
                Round(
                    CurrencyExchangeRate.ExchangeAmtLCYToFCY(
                        ExpenseReportLine.GetReimbursementConversionDate(),
                        ReimbursementCurrency.Code,
                        AmountLCY,
                        CurrencyExchangeRate.ExchangeRate(ExpenseReportLine.GetReimbursementConversionDate(), ReimbursementCurrency.Code)),
                    ReimbursementCurrency."Amount Rounding Precision");
    end;

    local procedure GetNonRefundableAmount(ExpenseReportHeader: Record "Expense Report Header"; ExpenseReportLine: Record "Expense Report Line"; var Amount: Decimal; var AmountLCY: Decimal)
    var
        ExpenseCurrency: Record Currency;
        ReimbursementCurrency: Record Currency;
        CurrencyExchangeRate: Record "Currency Exchange Rate";
    begin
        ReimbursementCurrency.Initialize(ExpenseReportHeader."Reimbursement Currency Code");
        ExpenseCurrency.Initialize(ExpenseReportLine."Expense Currency Code");
        if ExpenseReportLine.Refundable then
            Amount := -ExpenseReportLine."Non-Refundable Amount"
        else
            Amount := -ExpenseReportLine.Amount;

        // For Non-Refundable amount calculation, we need to consider the exchange rate on posting date, not on the date of expense date.
        // Because We need to post rounding difference on reimbursable amount if the exchange rate on posting date is different from the exchange rate based on expense date in setup.
        // so we need to consider exchange rate on posting date for conversion to calculate the accurate Non-Refundable amount in LCY and calculate the rounding difference.
        AmountLCY :=
            Round(
                CurrencyExchangeRate.ExchangeAmtFCYToLCY(
                    ExpenseReportHeader."Posting Date",
                    ExpenseCurrency.Code,
                    Amount,
                    CurrencyExchangeRate.ExchangeRate(ExpenseReportHeader."Posting Date", ExpenseCurrency.Code)),
                ExpenseCurrency."Amount Rounding Precision");
        if ExpenseCurrency.Code <> ReimbursementCurrency.Code then
            Amount :=
                Round(
                    CurrencyExchangeRate.ExchangeAmtLCYToFCY(
                        ExpenseReportHeader."Posting Date",
                        ReimbursementCurrency.Code,
                        AmountLCY,
                        CurrencyExchangeRate.ExchangeRate(ExpenseReportHeader."Posting Date", ReimbursementCurrency.Code)),
                    ReimbursementCurrency."Amount Rounding Precision");
    end;

    local procedure PostRoundingDifferenceOnCurrency(ExpenseReportHeader: Record "Expense Report Header"; ExpenseReportLine: Record "Expense Report Line"; AmountToPost: Decimal; AmountToPostLCY: Decimal)
    var
        LCYCurrency: Record Currency;
        ReimbursementCurrency: Record Currency;
        ExpenseCategory: Record "Expense Category";
        ExpensePostingGroup: Record "Expense Posting Group";
        ExpenseReportLineVATSpec: Record "Expense Report Line VAT Spec.";
        GenJournalLine: Record "Gen. Journal Line";
        AccNo: Code[20];
        AmountForAccountSelection: Decimal;
        AmountRoundingPrecision: Decimal;
    begin
        LCYCurrency.Initialize('');
        ReimbursementCurrency.Initialize(ExpenseReportHeader."Reimbursement Currency Code");
        if (AmountToPost = 0) and (AmountToPostLCY = 0) then
            exit;

        ExpenseCategory.Get(ExpenseReportLine."Expense Category");
        ExpensePostingGroup.Get(ExpenseCategory.GetPostingGroupCode(ExpenseReportLine."Expense Subcategory Code"));
        AmountForAccountSelection := AmountToPostLCY;
        AmountRoundingPrecision := LCYCurrency."Amount Rounding Precision";
        if AmountForAccountSelection = 0 then begin
            AmountForAccountSelection := AmountToPost;
            AmountRoundingPrecision := ReimbursementCurrency."Amount Rounding Precision";
        end;
        ExpenseReportLineVATSpec.SetRange("Document No.", ExpenseReportLine."Document No.");
        ExpenseReportLineVATSpec.SetRange("Document Line No.", ExpenseReportLine."Line No.");
        if not ExpenseReportLineVATSpec.IsEmpty() then
            if Abs(AmountForAccountSelection) > AmountRoundingPrecision then
                Error(RoundingDifferenceTooLargeErr, ExpenseReportLine."Line No.", AmountToPost, AmountToPostLCY);
        if AmountForAccountSelection > 0 then begin
            ExpensePostingGroup.TestField("Debit Rounding Account");
            AccNo := ExpensePostingGroup."Debit Rounding Account";
        end else begin
            ExpensePostingGroup.TestField("Credit Rounding Account");
            AccNo := ExpensePostingGroup."Credit Rounding Account";
        end;

        GenJournalLine.Init();
        GenJournalLine.Validate("Posting Date", ExpenseReportHeader."Posting Date");
        GenJournalLine.Validate("Document Type", GenJournalLine."Document Type"::Invoice);
        GenJournalLine.Validate("Document No.", PostedExpenseReportHeader."No.");
        GenJournalLine.Validate("Expense User No.", ExpenseReportHeader."Expense User No.");
        GenJournalLine.Validate("Expense Category", ExpenseReportLine."Expense Category");
        GenJournalLine.Validate("Expense Subcategory Code", ExpenseReportLine."Expense Subcategory Code");
        GenJournalLine.Validate(Description, ExpenseReportLine.UpdatePostingDescription());
        GenJournalLine.Validate("Keep Description", true);
        GenJournalLine.Validate("Currency Code", ExpenseReportHeader."Reimbursement Currency Code");
        GenJournalLine.Validate("Source Currency Code", ExpenseReportHeader."Reimbursement Currency Code");
        GenJournalLine."Currency Factor" := ExpenseReportHeader."Reimbursement Currency Factor";
        GenJournalLine.Validate("Account Type", GenJournalLine."Account Type"::"G/L Account");
        GenJournalLine."Account No." := AccNo;
        GenJournalLine.Amount := AmountToPost;
        GenJournalLine."Amount (LCY)" := AmountToPostLCY;
        GenJournalLine."Source Currency Amount" := AmountToPost;
        SetupSourceCodeAndDimensions(GenJournalLine, ExpenseReportLine."Dimension Set ID");
        OnBeforePostExpenseGenJournalLine(GenJournalLine, ExpenseReportHeader, ExpenseReportLine);
        GenJournalLine."System-Created Entry" := true;
        GenJnlPostLine.RunWithCheck(GenJournalLine);
    end;

    internal procedure UpdateVATAmount(
        var Amount: Decimal;
        var AmountLCY: Decimal;
        var VATAmount: Decimal;
        var VATAmountLCY: Decimal;
        var VATBaseAmount: Decimal;
        var VATBaseAmountLCY: Decimal;
        ExpenseReportHeader: Record "Expense Report Header";
        ExpenseReportLine: Record "Expense Report Line")
    var
        CurrencyToConsider: Record Currency;
        CurrExchRate: Record "Currency Exchange Rate";
        ConversionDate: Date;
        CurrFactor: Decimal;
    begin
        VATBaseAmount := Amount;
        VATBaseAmountLCY := AmountLCY;
        VATAmount := 0;
        VATAmountLCY := 0;
        if not ExpenseReportLine."VAT Liable" then
            exit;
        if ExpenseReportHeader."Reimbursement Currency Code" = '' then begin
            if ExpenseReportLine."Expense Currency Code" = '' then
                CurrencyToConsider.InitRoundingPrecision()
            else
                CurrencyToConsider.Get(ExpenseReportLine."Expense Currency Code");
        end else
            CurrencyToConsider.Get(ExpenseReportHeader."Reimbursement Currency Code");

        ConversionDate := ExpenseReportHeader."Posting Date";
        CurrFactor := CurrExchRate.ExchangeRate(ConversionDate, CurrencyToConsider.Code);
        if ExpenseReportLine."VAT Difference" <> 0 then begin
            ExpenseReportLine.CheckVATDifference(CurrencyToConsider);
            VATAmount := ExpenseReportLine."VAT Amount";
            VATAmountLCY := ExpenseReportLine."VAT Amount (LCY)";
            VATBaseAmount := ExpenseReportLine."Amount without VAT";
            VATBaseAmountLCY := ExpenseReportLine."Amount without VAT (LCY)";
            Amount := VATBaseAmount;
            AmountLCY := VATBaseAmountLCY;
            exit;
        end;

        VATBaseAmount := Round((Amount) / (1 + ExpenseReportLine."VAT %" / 100), CurrencyToConsider."Amount Rounding Precision");
        VATAmount := Amount - VATBaseAmount;
        if ExpenseReportHeader."Reimbursement Currency Code" = '' then begin
            VATAmountLCY := VATAmount;
            VATBaseAmountLCY := VATBaseAmount;
        end else begin
            VATBaseAmountLCY :=
                Round(
                    CurrExchRate.ExchangeAmtFCYToLCY(
                        ConversionDate,
                        ExpenseReportLine."Expense Currency Code",
                        VATBaseAmount,
                        CurrFactor),
                        CurrencyToConsider."Amount Rounding Precision");

            VATAmountLCY :=
               Round(
                   CurrExchRate.ExchangeAmtFCYToLCY(
                       ConversionDate,
                       ExpenseReportLine."Expense Currency Code",
                       VATAmount,
                       CurrFactor),
                       CurrencyToConsider."Amount Rounding Precision");
        end;

        Amount := VATBaseAmount;
        AmountLCY := VATBaseAmountLCY;
    end;

    local procedure SetupSourceCodeAndDimensions(var GenJournalLine: Record "Gen. Journal Line"; DimensionSetId: Integer)
    begin
        GenJournalLine."System-Created Entry" := true;
        GenJournalLine.Validate("Source Code", SourceCodeSetup.Expense);
        GenJournalLine.Validate("Dimension Set ID", DimensionSetId);
    end;

    local procedure InitExpenseLedgerEntry(var ExpenseLedgerEntry: Record "Expense Ledger Entry")
    begin
        ExpenseLedgerEntry.LockTable();
        ExpenseLedgerEntry.Init();
        ExpenseLedgerEntry."Entry No." := ExpenseLedgerEntry.GetNextEntryNo();
        ExpenseLedgerEntry.CopyFromPostedExpenseReportLine(PostedExpenseReportLine);
        ExpenseLedgerEntry."Posting Date" := PostedExpenseReportHeader."Posting Date";
        ExpenseLedgerEntry."Document Type" := ExpenseLedgerEntry."Document Type"::Invoice;
        ExpenseLedgerEntry."Employee No." := ExpenseUser."Employee No.";
        ExpenseLedgerEntry."Source Code" := SourceCodeSetup.Expense;
    end;

    local procedure InsertExpenseLedgerEntry(var ExpenseLedgerEntry: Record "Expense Ledger Entry")
    begin
        ExpenseLedgerEntry."Transaction No." := GenJnlPostLine.GetNextTransactionNo();
        ExpenseLedgerEntry."Employee Posting Group" := PostedExpenseReportHeader."Employee Posting Group";
        ExpenseLedgerEntry.Insert(true);
    end;

    /// <summary>
    /// Sets the Preview Mode for the current instance of the codeunit.
    /// Preview Mode ensures no transactions are committed to the database and no documents are sent.
    /// </summary>
    /// <param name="NewPreviewMode">The new value for the Preview Mode.</param>
    internal procedure SetPreviewMode(NewPreviewMode: Boolean)
    begin
        PreviewMode := NewPreviewMode;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Gen. Jnl.-Post Preview", 'OnAfterBindSubscription', '', true, true)]
    local procedure OnAfterBindSubscription()
    begin
        TryBindPostingPreviewHandler();
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Gen. Jnl.-Post Preview", 'OnAfterUnbindSubscription', '', true, true)]
    local procedure OnAfterUnbindSubscription()
    begin
        TryUnbindPostingPreviewHandler();
    end;

    local procedure TryBindPostingPreviewHandler(): Boolean
    var
        ExpensePreviewPostingHandler: Codeunit "Exp. Preview Posting Handler";
        ExpensePreviewPostInstance: Codeunit "Expense Preview Post Instance";
    begin
        ExpensePreviewPostInstance.Initialize();
        exit(ExpensePreviewPostingHandler.TryBindPostingPreviewHandler());
    end;

    local procedure TryUnbindPostingPreviewHandler(): Boolean
    var
        ExpensePreviewPostingHandler: Codeunit "Exp. Preview Posting Handler";
    begin
        exit(ExpensePreviewPostingHandler.TryUnbindPostingPreviewHandler());
    end;

    [TryFunction]
    local procedure TrySendReimbursementNotification(PostedExpReportHeader: Record "Posted Expense Report Header")
    begin
        ExpenseAgentSetup.GetRecordOnce();
        if not ExpenseAgentSetup."Enable Agent" then
            exit;
        if not ExpenseAgentSetup.IsOutgoingCommunicationConfigured() then
            exit;

        ExpenseUser.Get(PostedExpReportHeader."Expense User No.");
        if ExpenseUser."E-mail" = '' then
            exit;

        PostedExpReportHeader.CalcFields("Reimbursable Amount");
        if PostedExpReportHeader."Reimbursable Amount" = 0 then
            exit;

        SendReimbursementNotification(PostedExpReportHeader, ExpenseUser);
    end;

    internal procedure CheckAndSendReimbursementNotification(PostedExpReportHeader: Record "Posted Expense Report Header"): Boolean
    begin
        if PostedExpReportHeader.Canceled then
            Error(ReimbursementNotificationCanceledErr, PostedExpReportHeader."No.");

        ExpenseAgentSetup.GetRecordOnce();
        if not ExpenseAgentSetup."Enable Agent" then
            Error(GetReimbursementSetupErrorInfo(AgentNotEnabledErr));
        if not ExpenseAgentSetup."Enable Communication" then
            Error(GetReimbursementSetupErrorInfo(CommunicationDisabledErr));
        if IsNullGuid(ExpenseAgentSetup."Noreply Email Account ID") then
            Error(GetReimbursementSetupErrorInfo(NoNoreplyAccountErr));

        ExpenseUser.Get(PostedExpReportHeader."Expense User No.");
        ExpenseUser.TestField("E-mail");

        PostedExpReportHeader.CalcFields("Reimbursable Amount");
        if PostedExpReportHeader."Reimbursable Amount" = 0 then
            Error(ReimbursementNotificationCannotBeSentErr);

        exit(SendReimbursementNotification(PostedExpReportHeader, ExpenseUser));
    end;

    local procedure GetReimbursementSetupErrorInfo(ErrorMessage: Text): ErrorInfo
    var
        AgentSystemPermissions: Codeunit "Agent System Permissions";
        ReimbursementSetupErrorInfo: ErrorInfo;
    begin
        ReimbursementSetupErrorInfo.Title := ReimbursementSetupTitleErr;
        ReimbursementSetupErrorInfo.Message := ErrorMessage;
        ReimbursementSetupErrorInfo.DetailedMessage := ReimbursementSetupDetailedErr;
        ReimbursementSetupErrorInfo.DataClassification := DataClassification::SystemMetadata;
        ReimbursementSetupErrorInfo.ErrorType := ErrorType::Client;
        if AgentSystemPermissions.CurrentUserHasCanManageAllAgentsPermission() then begin
            ReimbursementSetupErrorInfo.PageNo := Page::"Expense Agent Setup Wizard";
            ReimbursementSetupErrorInfo.AddNavigationAction(ConfigureExpenseAgentLbl);
        end;
        exit(ReimbursementSetupErrorInfo);
    end;

    local procedure SendReimbursementNotification(PostedExpReportHeader: Record "Posted Expense Report Header"; ExpenseUser2: Record "Expense User"): Boolean
    var
        EAHttpClient: Codeunit "EA Http Client";
    begin
        exit(EAHttpClient.SendReimbursementNotification(ExpenseUser2."E-mail", PostedExpReportHeader.SystemId));
    end;

    /// <summary>
    /// Copies per-line <see cref="Exp. Report Line VAT Spec."/> rows for the given Expense Report Line
    /// into <see cref="Posted Exp. Rep. Line VAT Spec."/>. The reclaim justification blob is
    /// transferred explicitly since TransferFields does not copy blob content.
    /// </summary>
    local procedure InsertPstdExpReportLineVATSpecs(PstdExpenseReportLine: Record "Posted Expense Report Line"; ExpenseReportLine: Record "Expense Report Line")
    var
        ExpenseReportLineVATSpec: Record "Expense Report Line VAT Spec.";
        PostedERLineVATSpec: Record "Posted Exp. Rep. Line VAT Spec";
        JustificationInStream: InStream;
        Justification: Text;
    begin
        ExpenseReportLineVATSpec.SetAutoCalcFields("Reclaim Justification");
        ExpenseReportLineVATSpec.SetRange("Document No.", ExpenseReportLine."Document No.");
        ExpenseReportLineVATSpec.SetRange("Document Line No.", ExpenseReportLine."Line No.");
        if ExpenseReportLineVATSpec.FindSet() then
            repeat
                PostedERLineVATSpec.Init();
                PostedERLineVATSpec.TransferFields(ExpenseReportLineVATSpec);
                PostedERLineVATSpec."Expense Report No." := PstdExpenseReportLine."Document No.";
                PostedERLineVATSpec."Expense Report Line No." := PstdExpenseReportLine."Line No.";
                if ExpenseReportLineVATSpec."Reclaim Justification".HasValue() then begin
                    ExpenseReportLineVATSpec."Reclaim Justification".CreateInStream(JustificationInStream, TextEncoding::UTF8);
                    JustificationInStream.ReadText(Justification);
                    PostedERLineVATSpec.SetJustification(Justification);
                end;
                PostedERLineVATSpec.Insert();
            until ExpenseReportLineVATSpec.Next() = 0;
    end;

    /// <summary>
    /// Copies the aggregate <see cref="Exp. Report Line VAT Spec."/> rows (Document Line No. = 0)
    /// for the draft Expense Report into <see cref="Posted Exp. Rep. Line VAT Spec."/> with
    /// Expense Report Line No. = 0, then deletes the source aggregate rows.
    /// Called once after all individual lines have been processed.
    /// </summary>
    local procedure InsertPstdExpReportHeaderVATSpecs(DraftDocumentNo: Code[20]; PostedDocumentNo: Code[20])
    var
        ExpenseReportLineVATSpec: Record "Expense Report Line VAT Spec.";
        PostedExpenseReportLineVATSpec: Record "Posted Exp. Rep. Line VAT Spec";
        JustificationInStream: InStream;
        Justification: Text;
    begin
        ExpenseReportLineVATSpec.SetAutoCalcFields("Reclaim Justification");
        ExpenseReportLineVATSpec.SetRange("Document No.", DraftDocumentNo);
        ExpenseReportLineVATSpec.SetRange("Document Line No.", 0);
        if not ExpenseReportLineVATSpec.FindSet() then
            exit;
        repeat
            PostedExpenseReportLineVATSpec.Init();
            PostedExpenseReportLineVATSpec.TransferFields(ExpenseReportLineVATSpec);
            PostedExpenseReportLineVATSpec."Expense Report No." := PostedDocumentNo;
            PostedExpenseReportLineVATSpec."Expense Report Line No." := 0;
            if ExpenseReportLineVATSpec."Reclaim Justification".HasValue() then begin
                ExpenseReportLineVATSpec."Reclaim Justification".CreateInStream(JustificationInStream, TextEncoding::UTF8);
                JustificationInStream.ReadText(Justification);
                PostedExpenseReportLineVATSpec.SetJustification(Justification);
            end;
            PostedExpenseReportLineVATSpec.Insert();
        until ExpenseReportLineVATSpec.Next() = 0;

        // Delete the source aggregate rows now that they are safely in the posted table.
        ExpenseReportLineVATSpec.DeleteAll();
    end;

    [CommitBehavior(CommitBehavior::Ignore)]
    [IntegrationEvent(false, false)]
    local procedure OnAfterProcessExpenseReportLine(ExpenseReportHeader: Record "Expense Report Header"; ExpenseReportLine: Record "Expense Report Line"; PostedExpenseReportLine: Record "Posted Expense Report Line"; PostedExpenseReportHeader: Record "Posted Expense Report Header")
    begin
    end;

    [CommitBehavior(CommitBehavior::Ignore)]
    [IntegrationEvent(false, false)]
    local procedure OnBeforePostEmployeeEntry(var GenJournalLine: Record "Gen. Journal Line"; ExpenseReportHeader: Record "Expense Report Header"; PostedExpenseReportHeader: Record "Posted Expense Report Header")
    begin
    end;

    [CommitBehavior(CommitBehavior::Ignore)]
    [IntegrationEvent(false, false)]
    local procedure OnAfterPostEmployeeEntry(GenJournalLine: Record "Gen. Journal Line"; ExpenseReportHeader: Record "Expense Report Header"; PostedExpenseReportHeader: Record "Posted Expense Report Header")
    begin
    end;

    /// <summary>
    /// Raised before an expense report is posted, before the built-in posting validation runs and before the posted expense report is created.
    /// </summary>
    /// <remarks>
    /// Use this event to run additional checks, raising an error to stop posting, or to prepare data before posting. Changes made here are still checked by the built-in posting validation. The event is raised inside the posting transaction and also during posting preview.
    /// </remarks>
    /// <param name="ExpenseReportHeader">The expense report that is being posted.</param>
    [CommitBehavior(CommitBehavior::Ignore)]
    [IntegrationEvent(false, false)]
    local procedure OnBeforePostExpenseReport(var ExpenseReportHeader: Record "Expense Report Header")
    begin
    end;

    /// <summary>
    /// Raised after an expense report is posted: the posted expense report, its general ledger entries and its expense ledger entries are created. The draft expense report is deleted after this event.
    /// </summary>
    /// <remarks>
    /// Use this event for follow-up actions on the posted document. The event is raised inside the posting transaction. During posting preview the event is also raised and all changes are rolled back; use the PreviewMode parameter to skip actions that must not run in preview.
    /// </remarks>
    /// <param name="ExpenseReportHeader">The expense report that was posted.</param>
    /// <param name="PostedExpenseReportHeader">The posted expense report that was created.</param>
    /// <param name="PreviewMode">Specifies whether the posting runs as a posting preview.</param>
    [CommitBehavior(CommitBehavior::Ignore)]
    [IntegrationEvent(false, false)]
    local procedure OnAfterPostExpenseReport(ExpenseReportHeader: Record "Expense Report Header"; PostedExpenseReportHeader: Record "Posted Expense Report Header"; PreviewMode: Boolean)
    begin
    end;

    /// <summary>
    /// Raised before a general journal line for an expense report line is posted. This covers the expense, VAT specification, company-paid, non-refundable and currency rounding lines of the expense report line; the employee entry has its own events.
    /// </summary>
    /// <remarks>
    /// Use this event to set fields that an extension or localization adds to the Gen. Journal Line table, for example reporting fields that must reach the G/L entries. The line's accounts, amounts, dimensions and VAT fields are already set. The event is raised before the line is copied to the expense ledger entry and the project ledger, so values set here are also available in the Expense Ledger Entry OnAfterCopyFromGenJnlLine event. The event is raised inside the posting transaction.
    /// </remarks>
    /// <param name="GenJournalLine">The general journal line that will be posted. Changes to this record are posted.</param>
    /// <param name="ExpenseReportHeader">The expense report that is being posted.</param>
    /// <param name="ExpenseReportLine">The expense report line that the general journal line is posted for.</param>
    [CommitBehavior(CommitBehavior::Ignore)]
    [IntegrationEvent(false, false)]
    local procedure OnBeforePostExpenseGenJournalLine(var GenJournalLine: Record "Gen. Journal Line"; ExpenseReportHeader: Record "Expense Report Header"; ExpenseReportLine: Record "Expense Report Line")
    begin
    end;
}
