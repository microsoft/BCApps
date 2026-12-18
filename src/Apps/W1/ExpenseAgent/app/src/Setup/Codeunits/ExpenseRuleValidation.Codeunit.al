// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.ExpenseAgent;

using Microsoft.Finance.Currency;
using Microsoft.HumanResources.Employee;

codeunit 6902 "Expense Rule Validation"
{
    Access = Internal;

    var
        ExpenseAgentSetup: Record "Expense Agent Setup";
        ExpenseAutoPopulation: Codeunit "Expense Auto Population";
        CardDuplicateFilterTok: Label '%1|%2', Locked = true, Comment = '%1 = 0 (expenses not from a credit card feed), %2 = current credit card feed number';
        JustificationRequiredErr: Label 'Justification is required for this expense based on your organization''s rule.';
        ItemizationRequiredErr: Label 'Itemization is required for this expense based on your organization''s rule.';
        MissingExpenseSubCategoryErr: Label 'Expense Subcategories is required in order to add Itemization detail(s) for expense category code %1.', Comment = '%1 = Expense Category Code';
        ParticipantsRequiredErr: Label 'Participants are required for this expense based on your organization''s rule.';
        PerDiemRequiredErr: Label 'Per Diem details are required for this expense based on your organization''s rule.';
        MileageRequiredErr: Label 'Mileage details are required for this expense based on your organization''s rule.';
        RuleRestrictOnlyItemizationErr: Label 'Your organization''s rule requires only Itemization details for this expense. Please remove the extra %1 and try again.', Comment = '%1 = Extra detail types found (e.g., Participants, Per Diem, Mileage)';
        RuleRestrictOnlyParticipantsErr: Label 'Your organization''s rule requires only Participants details for this expense. Please remove the extra %1 and try again.', Comment = '%1 = Extra detail types found (e.g., Itemization, Per Diem, Mileage)';
        RuleRestrictOnlyPerDiemErr: Label 'Your organization''s rule requires only Per Diem details for this expense. Please remove the extra %1 and try again.', Comment = '%1 = Extra detail types found (e.g., Itemization, Participants, Mileage)';
        RuleRestrictOnlyMileageErr: Label 'Your organization''s rule requires only Mileage details for this expense. Please remove the extra %1 and try again.', Comment = '%1 = Extra detail types found (e.g., Itemization, Participants, Per Diem)';
        ExpenseItemizationCurrencyMismatchErr: Label '%1 on %2 must be the same as %1 on %3 in Expense No.=%4, Line No.=%5.', Comment = '%1 = Currency Code field caption, %2 = Expense Itemization table caption, %3 = Expense table caption, %4 = Expense No., %5 = Line No.';
        ExpenseReportItemizationCurrencyMismatchErr: Label '%1 on %2 must be the same as %3 on %4 in Expense Report No.=%5, Expense Report Line No.=%6, Line No.=%7.', Comment = '%1 = Currency Code field caption, %2 = Expense Report Line Item table caption, %3 = Expense Currency Code field caption, %4 = Expense Report Line table caption, %5 = Expense Report No., %6 = Expense Report Line No., %7 = Line No.';
        ItemizationTotalMismatchErr: Label 'Itemization total %1 must be equal to expense amount %2.', Comment = '%1 = Itemization total amount, %2 = Expense amount';
        ItemizationTotalReductionMismatchErr: Label 'Itemization total reduction %1 must be equal to expense reduction amount %2.', Comment = '%1 = Itemization total reduction amount, %2 = Expense reduction amount';
        MileageCalculationMismatchErr: Label 'Mileage calculation (%1 x %2 = %3) must equal expense amount (%4).', Comment = '%1 = Effective distance (mileage doubled if round trip), %2 = Standard rate, %3 = Calculated amount, %4 = Expense amount';
        FixAmountErr: Label 'Amount must equal %1 as defined by rule.', Comment = '%1 = Required fixed amount';
        MinAmountErr: Label 'Amount must be at least %1 as defined by rule.', Comment = '%1 = Minimum required amount';
        MaxAmountErr: Label 'Amount must not exceed %1 as defined by rule.', Comment = '%1 = Maximum allowed amount';
        CurrencyCodeErr: Label 'Currency Code must be %1 as defined by rule.', Comment = '%1 = Required currency code';
        UnitOfMeasureErr: Label 'Unit of Measure Code must be %1 as defined by rule.', Comment = '%1 = Required unit of measure code';
        ParticipantsItemizationLbl: Label 'Participants/Itemization';
        PerDiemLbl: Label 'Per Diem';
        MileageLbl: Label 'Mileage';
        AndLbl: Label ' and ';
        AdditionalDetailsLbl: Label 'additional details';
        ParticipantEmployeeMustBeRequiredInExpenseErr: Label '%1 must be required in Expense No.=%2, Line No.=%3.', Comment = '%1 = Field Caption, %2 = Expense No., %3 = Line No.';
        ParticipantEmployeeMustBeRequiredInExpenseReportErr: Label '%1 must be required in Expense Report No.=%2,Expense Report No.=%3, Line No.=%4.', Comment = '%1 = Field Caption, %2 = Expense Report No.,  %3 = Expense Report Line No., %4 = Line No.';
        ExpenseReportLineAttachmentMissingMsg: Label 'Attachments are missing in Expense Report No. %1 Line No. %2.', Comment = '%1 = Expense Report No., %2 = Line No.';
        ExpenseAttachmentMissingMsg: Label 'Attachments are missing in Expense No. %1.', Comment = '%1 = Expense No.';
        ERLDocumentAttachmentMandatoryMsg: Label 'Document Attachment is mandatory on Expense Report No. %1 Line No. %2', Comment = '%1 = Expense Report No., %2 = Line No.';
        ExpenseDocumentAttachmentMandatoryMsg: Label 'Document Attachment is mandatory on Expense No. %1', Comment = '%1 = Expense No.';
        ReceiptNoMandatoryOnExpenseErr: Label 'Receipt No. is mandatory on Expense No. %1', Comment = '%1 = Expense No.';
        ReceiptNoMandatoryOnReportLineErr: Label 'Receipt No. is mandatory on Expense Report No. %1, Line No. %2', Comment = '%1 = Expense Report No., %2 = Line No.';
        MerchantNameMandatoryOnExpenseErr: Label 'Merchant Name is mandatory on Expense No. %1', Comment = '%1 = Expense No.';
        MerchantNameMandatoryOnReportLineErr: Label 'Merchant Name is mandatory on Expense Report No. %1, Line No. %2', Comment = '%1 = Expense Report No., %2 = Line No.';
        ExpenseAlreadyExistErr: Label 'An expense already exists with the same Receipt No. %1, Expense Date %2, Merchant Name %3 and Amount %4.', Comment = '%1 = Receipt No., %2 = Expense Date, %3 = Merchant Name, %4 = Amount';
        ExpenseReportAlreadyExistErr: Label 'An expense report already exists with the same Receipt No. %1, Expense Date %2, Merchant Name %3 and Amount %4.', Comment = '%1 = Receipt No., %2 = Expense Date, %3 = Merchant Name, %4 = Amount';
        EmployeePostingGroupMandatoryErr: Label '%1 is mandatory on %2 %3.', Comment = '%1 = Field Caption, %2 = Table Caption, %3 = Employee No.';
        EmployeePostingGroupMandatoryOnExpenseReportErr: Label '%1 is mandatory on Expense Report No. %2.', Comment = '%1 = Field Caption, %2 = Expense Report No.';
        ExpenseSubCategoryMustBeRequiredInExpenseErr: Label '%1 must be required in Expense No.=%2, Line No.=%3.', Comment = '%1 = Field Caption, %2 = Expense No., %3 = Line No.';
        ExpenseSubCategoryMustBeRequiredInExpenseReportErr: Label '%1 must be required in Expense Report No.=%2, Expense Report Line No.=%3, Line No.=%4.', Comment = '%1 = Field Caption, %2 = Expense Report No., %3 = Expense Report Line No., %4 = Line No.';
        AttestationStatementMandatoryOnExpenseReportErr: Label '%1 is mandatory on Expense Report No. %2.', Comment = '%1 = Attestation Statement field caption, %2 = Expense Report No.';

    /// <summary>
    /// Validates the expense against the rules. While a card expense waits for its receipt, the receipt number, the category's
    /// detail requirement, the itemization total and the justification are not checked, because the receipt brings them.
    /// </summary>
    procedure ValidateExpenseAgainstRule(var Expense: Record Expense)
    var
        ExpenseRuleHeader: Record "Expense Rule Header";
        ExpenseRuleViolation: Record "Expense Rule Violation";
        WaitingForReceipt: Boolean;
    begin
        ExpenseRuleViolation.ReadIsolation(IsolationLevel::ReadUncommitted);
        ExpenseRuleViolation.ClearRuleViolations(Expense."No.");
        WaitingForReceipt := IsCardExpenseWaitingForReceipt(Expense);
        InitialExpenseValidation(Expense, WaitingForReceipt);
        if not ShouldApplyRule(Expense."Expense Detail Required") then
            exit;
        if not ExpenseRuleHeader.FindApplicableRule(Expense) then
            exit;

        if not WaitingForReceipt then
            ValidateJustificationRequirement(Expense, ExpenseRuleHeader);
        ValidateAmountsByDetailType(Expense, ExpenseRuleHeader);
        ValidateRuleFields(Expense, ExpenseRuleHeader);
    end;

    /// <summary>
    /// Mileage and per diem expenses are system-calculated and have no merchant or receipt, so the mandatory merchant name and receipt number requirements do not apply to them.
    /// </summary>
    procedure IsMerchantReceiptRequirementApplicable(ExpenseDetailRequired: Enum "Expense Detail Needed"): Boolean
    begin
        exit(not (ExpenseDetailRequired in [ExpenseDetailRequired::Mileage, ExpenseDetailRequired::"Per Diem"]));
    end;

    /// <summary>
    /// A card expense waits for its receipt while it is linked to a card transaction, has no receipt and no no-receipt reason.
    /// </summary>
    procedure IsCardExpenseWaitingForReceipt(Expense: Record Expense): Boolean
    begin
        exit((Expense."Credit Card Feed No." <> 0) and not Expense."Receipt Attached" and (Expense."No Receipt Type" = Expense."No Receipt Type"::" "));
    end;

    /// <summary>
    /// A card report line waits for its receipt while it is linked to a card transaction, has no receipt and no no-receipt reason.
    /// </summary>
    procedure IsCardLineWaitingForReceipt(ExpenseReportLine: Record "Expense Report Line"): Boolean
    begin
        exit((ExpenseReportLine."Credit Card Feed No." <> 0) and not ExpenseReportLine."Receipt Attached" and (ExpenseReportLine."No Receipt Type" = ExpenseReportLine."No Receipt Type"::" "));
    end;

    procedure ShouldApplyRule(ExpenseDetailRequired: Enum "Expense Detail Needed"): Boolean
    begin
        ExpenseAgentSetup.GetRecordOnce();

        exit(ExpenseAgentSetup."Use Rules" or (ExpenseDetailRequired = ExpenseDetailRequired::"Per Diem"));
    end;

    /// <summary>
    /// The amount of a card transaction is locked, so the user cannot fix a fixed, minimum or maximum amount condition.
    /// A justification on the card expense or line accepts the amount instead.
    /// </summary>
    local procedure IsJustifiedCardAmount(CreditCardFeedNo: BigInteger; Justification: Text[100]): Boolean
    begin
        exit((CreditCardFeedNo <> 0) and (Justification <> ''));
    end;

    procedure ValidateItemizationAmount(ExpenseNo: Code[20]; JustWarning: Boolean)
    var
        Expense: Record Expense;
        ExpenseItemization: Record "Expense Itemization";
        ExpenseRuleViolation: Record "Expense Rule Violation";
        TotalReductionAmount: Decimal;
    begin
        Expense.Get(ExpenseNo);
        if not (Expense."Expense Detail Required" = Expense."Expense Detail Required"::Itemize) then
            exit;

        ExpenseItemization.SetRange("Expense No.", ExpenseNo);
        if not ExpenseItemization.IsEmpty() then
            ExpenseItemization.CalcSums(Amount);
        if Expense.Amount <> ExpenseItemization.Amount then
            if JustWarning then
                Message(ItemizationTotalMismatchErr, ExpenseItemization.Amount, Expense.Amount)
            else
                ExpenseRuleViolation.AddRuleViolation(ExpenseNo, StrSubstNo(ItemizationTotalMismatchErr, ExpenseItemization.Amount, Expense.Amount));
        if not JustWarning then begin
            ExpenseItemization.SetRange(Refundable, false);
            if not ExpenseItemization.IsEmpty() then begin
                ExpenseItemization.CalcSums(Amount);
                TotalReductionAmount := ExpenseItemization.Amount;
            end;
            if TotalReductionAmount <> Expense."Non-Refundable Amount" then
                ExpenseRuleViolation.AddRuleViolation(Expense."No.", StrSubstNo(ItemizationTotalReductionMismatchErr, TotalReductionAmount, Expense."Non-Refundable Amount"));
        end;
    end;

    local procedure InitialExpenseValidation(var Expense: Record Expense; WaitingForReceipt: Boolean)
    var
        ExpenseRuleViolation: Record "Expense Rule Violation";
    begin
        ExpenseAgentSetup.GetRecordOnce();

        CheckAttachmentsOnExpense(Expense);
        CheckForDuplicateExpense(Expense);
        CheckEmployeePostingGroupOnExpense(Expense);
        if ExpenseAgentSetup."Receipt No. Mandatory" and not WaitingForReceipt then
            if (Expense."Expense Ext. Doc. No." = '') and (Expense."No Receipt Type" = Expense."No Receipt Type"::" ") and IsMerchantReceiptRequirementApplicable(Expense."Expense Detail Required") then
                ExpenseRuleViolation.AddRuleViolation(Expense."No.", StrSubstNo(ReceiptNoMandatoryOnExpenseErr, Expense."No."));
        if ExpenseAgentSetup."Merchant Name Mandatory" then
            if (Expense."Merchant Name" = '') and IsMerchantReceiptRequirementApplicable(Expense."Expense Detail Required") then
                ExpenseRuleViolation.AddRuleViolation(Expense."No.", StrSubstNo(MerchantNameMandatoryOnExpenseErr, Expense."No."));

        ValidateExpenseDetailRequirement(Expense, WaitingForReceipt);
        if not WaitingForReceipt then
            ValidateAmountsByDetailType(Expense);
    end;

    local procedure InitialExpenseReportLineValidation(var ExpenseReportLine: Record "Expense Report Line"; WaitingForReceipt: Boolean)
    var
        ExpenseReportRuleViolation: Record "Expense Report Rule Violation";
    begin
        ExpenseAgentSetup.GetRecordOnce();

        CheckAttachmentsOnExpenseReportLine(ExpenseReportLine);
        CheckForDuplicateExpenseReportLine(ExpenseReportLine);
        CheckEmployeePostingGroupOnExpenseReport(ExpenseReportLine);
        CheckAttestationStatementOnExpenseReport(ExpenseReportLine);
        if ExpenseAgentSetup."Receipt No. Mandatory" and not WaitingForReceipt then
            if (ExpenseReportLine."Expense Ext. Doc. No." = '') and (ExpenseReportLine."No Receipt Type" = ExpenseReportLine."No Receipt Type"::" ") and IsMerchantReceiptRequirementApplicable(ExpenseReportLine."Expense Detail Required") then
                ExpenseReportRuleViolation.AddRuleViolation(ExpenseReportLine."Document No.", ExpenseReportLine."Line No.", StrSubstNo(ReceiptNoMandatoryOnReportLineErr, ExpenseReportLine."Document No.", ExpenseReportLine."Line No."));
        if ExpenseAgentSetup."Merchant Name Mandatory" then
            if (ExpenseReportLine."Merchant Name" = '') and IsMerchantReceiptRequirementApplicable(ExpenseReportLine."Expense Detail Required") then
                ExpenseReportRuleViolation.AddRuleViolation(ExpenseReportLine."Document No.", ExpenseReportLine."Line No.", StrSubstNo(MerchantNameMandatoryOnReportLineErr, ExpenseReportLine."Document No.", ExpenseReportLine."Line No."));

        ValidateExpenseDetailRequirementForReportLine(ExpenseReportLine, WaitingForReceipt);
        if not WaitingForReceipt then
            ValidateAmountsByDetailTypeForReportLine(ExpenseReportLine);
    end;

    local procedure ValidateJustificationRequirement(Expense: Record Expense; ExpenseRuleHeader: Record "Expense Rule Header")
    var
        ExpenseRuleViolation: Record "Expense Rule Violation";
        JustificationRequired: Boolean;
    begin
        case ExpenseRuleHeader."Justification Required" of
            ExpenseRuleHeader."Justification Required"::" ":
                exit;
            ExpenseRuleHeader."Justification Required"::Always:
                JustificationRequired := true;
            ExpenseRuleHeader."Justification Required"::"Against Conditions":
                JustificationRequired := CheckJustificationFromConditions(Expense, ExpenseRuleHeader);
        end;
        if JustificationRequired and (Expense.Justification = '') then
            ExpenseRuleViolation.AddRuleViolation(Expense."No.", JustificationRequiredErr);
    end;

    local procedure CheckEmployeePostingGroupOnExpense(Expense: Record Expense)
    var
        ExpenseUser: Record "Expense User";
        Employee: Record Employee;
        ExpenseRuleViolation: Record "Expense Rule Violation";
    begin
        if Expense."Expense User No." = '' then
            exit;

        ExpenseUser.SetLoadFields("Employee No.");
        if not ExpenseUser.Get(Expense."Expense User No.") then
            exit;
        if ExpenseUser."Employee No." = '' then
            exit;
        if not Employee.Get(ExpenseUser."Employee No.") then
            exit;
        if Employee."Employee Posting Group" <> '' then
            exit;

        ExpenseRuleViolation.AddRuleViolation(Expense."No.", StrSubstNo(EmployeePostingGroupMandatoryErr, Employee.FieldCaption("Employee Posting Group"), Employee.TableCaption(), Employee."No."));
    end;

    local procedure CheckEmployeePostingGroupOnExpenseReport(var ExpenseReportLine: Record "Expense Report Line")
    var
        Currency: Record Currency;
        ExpenseReportHeader: Record "Expense Report Header";
        ExpenseReportRuleViolation: Record "Expense Report Rule Violation";
    begin
        ExpenseReportLine.GetExpenseReportHeader(ExpenseReportHeader, Currency);
        if ExpenseReportHeader."Employee Posting Group" <> '' then
            exit;

        ExpenseReportRuleViolation.AddRuleViolation(
            ExpenseReportLine."Document No.",
            ExpenseReportLine."Line No.",
            StrSubstNo(EmployeePostingGroupMandatoryOnExpenseReportErr, ExpenseReportHeader.FieldCaption("Employee Posting Group"), ExpenseReportHeader."No."));
    end;

    local procedure CheckAttestationStatementOnExpenseReport(var ExpenseReportLine: Record "Expense Report Line")
    var
        Currency: Record Currency;
        ExpenseReportHeader: Record "Expense Report Header";
        ExpenseReportRuleViolation: Record "Expense Report Rule Violation";
    begin
        ExpenseReportLine.GetExpenseReportHeader(ExpenseReportHeader, Currency);
        if not ExpenseReportHeader."Anti-Corruption Attestation" or (ExpenseReportHeader."Anti-Corruption Description" <> '') then
            exit;

        ExpenseReportRuleViolation.AddRuleViolation(
            ExpenseReportLine."Document No.",
            ExpenseReportLine."Line No.",
            StrSubstNo(
                AttestationStatementMandatoryOnExpenseReportErr,
                ExpenseReportHeader.FieldCaption("Anti-Corruption Description"),
                ExpenseReportHeader."No."));
    end;

    local procedure CheckJustificationFromConditions(Expense: Record Expense; ExpenseRuleHeader: Record "Expense Rule Header"): Boolean
    var
        Currency: Record Currency;
        CurrencyExchangeRate: Record "Currency Exchange Rate";
        ExpenseRuleCondition: Record "Expense Rule Condition";
        Amount: Decimal;
        AmountLCY: Decimal;
        CurrencyFactor: Decimal;
    begin
        Amount := Expense.Amount - Expense."Non-Refundable Amount";
        AmountLCY := Expense."Amount (LCY)" - Expense."Non-Refundable Amount (LCY)";
        if Expense."Currency Code" <> ExpenseRuleHeader."Currency Code" then
            if ExpenseRuleHeader."Currency Code" <> '' then begin
                Currency.Get(ExpenseRuleHeader."Currency Code");
                CurrencyFactor := CurrencyExchangeRate.ExchangeRate(Expense."Expense Date", ExpenseRuleHeader."Currency Code");
                Amount :=
                    Round(
                        CurrencyExchangeRate.ExchangeAmtLCYToFCY(Expense."Expense Date", ExpenseRuleHeader."Currency Code", AmountLCY, CurrencyFactor),
                        Currency."Amount Rounding Precision");
            end else
                Amount := AmountLCY;

        ExpenseRuleCondition.SetRange("Expense Category Code", ExpenseRuleHeader."Expense Category Code");
        ExpenseRuleCondition.SetRange("Expense Location", ExpenseRuleHeader."Expense Location");
        ExpenseRuleCondition.SetRange("Effective Date", ExpenseRuleHeader."Effective Date");
        ExpenseRuleCondition.SetRange("Condition Type", ExpenseRuleCondition."Condition Type"::"At Least Justification Needed");
        if ExpenseRuleCondition.FindSet() then
            repeat
                if Amount >= ExpenseRuleCondition.Value then
                    exit(true);
            until ExpenseRuleCondition.Next() = 0;

        exit(false);
    end;

    local procedure CheckAttachmentsOnExpense(Expense: Record Expense)
    var
        ExpenseCategory: Record "Expense Category";
    begin
        if not ExpenseCategory.Get(Expense."Expense Category") then
            exit;

        CheckForAttachmentsByRuleOnExpense(ExpenseCategory."Attachment Enforcement", Expense);
    end;

    local procedure CheckAttachmentsOnExpenseReportLine(ExpenseReportLine: Record "Expense Report Line")
    var
        ExpenseCategory: Record "Expense Category";
    begin
        if not ExpenseCategory.Get(ExpenseReportLine."Expense Category") then
            exit;

        CheckForAttachmentsByRuleOnExpenseReportLine(ExpenseCategory."Attachment Enforcement", ExpenseReportLine);
    end;

    local procedure CheckForAttachmentsByRuleOnExpense(AttachmentEnforcement: Enum "Expense Attachment Enforcement"; Expense: Record Expense)
    var
        NoReceiptDeclarationMgt: Codeunit "No Receipt Declaration Mgt.";
        HasAcceptableProof: Boolean;
    begin
        RecallExpenseAttachmentNotification();
        HasAcceptableProof := Expense."No Receipt Type" = Expense."No Receipt Type"::"Receipt not needed";
        if Expense."No Receipt Type" = Expense."No Receipt Type"::"Lost Receipt" then
            HasAcceptableProof := NoReceiptDeclarationMgt.HasCurrentDeclaration(Expense)
        else
            if Expense."No Receipt Type" = Expense."No Receipt Type"::" " then
                HasAcceptableProof := NoReceiptDeclarationMgt.HasOriginalReceipt(Expense);
        case AttachmentEnforcement of
            Enum::"Expense Attachment Enforcement"::" ":
                exit;
            Enum::"Expense Attachment Enforcement"::Warning:
                if not HasAcceptableProof then
                    ShowMissingAttachmentNotification(Expense);
            Enum::"Expense Attachment Enforcement"::Error,
            Enum::"Expense Attachment Enforcement"::"Not needed under limit":
                if not HasAcceptableProof then
                    AddMissingAttachmentViolation(Expense);
        end;
    end;

    local procedure CheckForAttachmentsByRuleOnExpenseReportLine(AttachmentEnforcement: Enum "Expense Attachment Enforcement"; ExpenseReportLine: Record "Expense Report Line")
    var
        NoReceiptDeclarationMgt: Codeunit "No Receipt Declaration Mgt.";
        HasAcceptableProof: Boolean;
    begin
        RecallExpenseReportLineAttachmentNotification();
        HasAcceptableProof := ExpenseReportLine."No Receipt Type" = ExpenseReportLine."No Receipt Type"::"Receipt not needed";
        if ExpenseReportLine."No Receipt Type" = ExpenseReportLine."No Receipt Type"::"Lost Receipt" then
            HasAcceptableProof := NoReceiptDeclarationMgt.HasDeclaration(ExpenseReportLine)
        else
            if ExpenseReportLine."No Receipt Type" = ExpenseReportLine."No Receipt Type"::" " then
                HasAcceptableProof := NoReceiptDeclarationMgt.HasOriginalReceipt(ExpenseReportLine);
        case AttachmentEnforcement of
            Enum::"Expense Attachment Enforcement"::" ":
                exit;
            Enum::"Expense Attachment Enforcement"::Warning:
                if not HasAcceptableProof then
                    ShowMissingAttachmentNotification(ExpenseReportLine);
            Enum::"Expense Attachment Enforcement"::Error,
            Enum::"Expense Attachment Enforcement"::"Not needed under limit":
                if not HasAcceptableProof then
                    AddMissingAttachmentViolation(ExpenseReportLine);
        end;
    end;

    local procedure AddMissingAttachmentViolation(Expense: Record Expense)
    var
        ExpenseRuleViolation: Record "Expense Rule Violation";
    begin
        ExpenseRuleViolation.AddRuleViolation(Expense."No.", StrSubstNo(ExpenseDocumentAttachmentMandatoryMsg, Expense."No."));
    end;

    local procedure AddMissingAttachmentViolation(ExpenseReportLine: Record "Expense Report Line")
    var
        ExpenseReportRuleViolation: Record "Expense Report Rule Violation";
    begin
        ExpenseReportRuleViolation.AddRuleViolation(ExpenseReportLine."Document No.", ExpenseReportLine."Line No.", StrSubstNo(ERLDocumentAttachmentMandatoryMsg, ExpenseReportLine."Document No.", ExpenseReportLine."Line No."));
    end;

    local procedure ShowMissingAttachmentNotification(Expense: Record Expense)
    var
        AttachmentMissingNotification: Notification;
    begin
        AttachmentMissingNotification.Id := GetExpenseAttachmentMissingNotificationGuid();
        AttachmentMissingNotification.Message(StrSubstNo(ExpenseAttachmentMissingMsg, Expense."No."));
        AttachmentMissingNotification.Scope := NotificationScope::LocalScope;
        AttachmentMissingNotification.Send();
    end;

    local procedure RecallExpenseAttachmentNotification()
    var
        AttachmentMissingNotification: Notification;
    begin
        AttachmentMissingNotification.Id := GetExpenseAttachmentMissingNotificationGuid();
        AttachmentMissingNotification.Recall();
    end;

    local procedure RecallExpenseReportLineAttachmentNotification()
    var
        AttachmentMissingNotification: Notification;
    begin
        AttachmentMissingNotification.Id := GetExpenseReportLineAttachmentMissingNotificationGuid();
        AttachmentMissingNotification.Recall();
    end;

    local procedure CheckForDuplicateExpense(Expense: Record Expense)
    var
        DuplicateExpense: Record Expense;
        ExpenseRuleViolation: Record "Expense Rule Violation";
    begin
        if (Expense."Expense Ext. Doc. No." = '') and (Expense."Credit Card Feed No." <> 0) then
            exit;

        DuplicateExpense.SetRange("Expense Ext. Doc. No.", Expense."Expense Ext. Doc. No.");
        DuplicateExpense.SetRange("Expense Date", Expense."Expense Date");
        DuplicateExpense.SetRange("Merchant Name", Expense."Merchant Name");
        DuplicateExpense.SetRange(Amount, Expense.Amount);
        DuplicateExpense.SetFilter("No.", '<>%1', Expense."No.");
        if Expense."Credit Card Feed No." <> 0 then
            DuplicateExpense.SetFilter("Credit Card Feed No.", CardDuplicateFilterTok, 0, Expense."Credit Card Feed No.");
        if not DuplicateExpense.IsEmpty() then
            ExpenseRuleViolation.AddRuleViolation(Expense."No.", StrSubstNo(ExpenseAlreadyExistErr, Expense."Expense Ext. Doc. No.", Expense."Expense Date", Expense."Merchant Name", Expense.Amount));
    end;

    local procedure GetExpenseAttachmentMissingNotificationGuid(): Guid
    begin
        exit('8e4c044a-17f0-49ea-b7a7-5ad1ed31172b');
    end;

    local procedure GetExpenseReportLineAttachmentMissingNotificationGuid(): Guid
    begin
        exit('a0f1e8f4-153b-4787-b552-8b184af930dc');
    end;

    local procedure CheckForDuplicateExpenseReportLine(ExpenseReportLine: Record "Expense Report Line")
    var
        ExpenseReportRuleViolation: Record "Expense Report Rule Violation";
        DuplicateFound: Boolean;
    begin
        if (ExpenseReportLine."Expense Ext. Doc. No." = '') and (ExpenseReportLine."Credit Card Feed No." <> 0) then
            exit;

        DuplicateFound := ExistDuplicateInExpenseReportLine(ExpenseReportLine);
        if not DuplicateFound then
            DuplicateFound := ExistDuplicateInPostedExpenseReportLine(ExpenseReportLine);
        if DuplicateFound then
            ExpenseReportRuleViolation.AddRuleViolation(ExpenseReportLine."Document No.", ExpenseReportLine."Line No.", StrSubstNo(ExpenseReportAlreadyExistErr, ExpenseReportLine."Expense Ext. Doc. No.", ExpenseReportLine."Expense Date", ExpenseReportLine."Merchant Name", ExpenseReportLine.Amount));
    end;

    local procedure ExistDuplicateInExpenseReportLine(ExpenseReportLine: Record "Expense Report Line"): Boolean
    var
        DuplicateExpenseReportLine: Record "Expense Report Line";
        TravelRequestReportNos: List of [Code[20]];
        TravelRequestNo: Code[20];
    begin
        DuplicateExpenseReportLine.SetRange("Expense Ext. Doc. No.", ExpenseReportLine."Expense Ext. Doc. No.");
        DuplicateExpenseReportLine.SetRange("Expense Date", ExpenseReportLine."Expense Date");
        DuplicateExpenseReportLine.SetRange("Merchant Name", ExpenseReportLine."Merchant Name");
        DuplicateExpenseReportLine.SetRange(Amount, ExpenseReportLine.Amount);
        DuplicateExpenseReportLine.SetFilter(SystemId, '<>%1', ExpenseReportLine.SystemId); // Exclude current record to not consider it as duplicate of itself.
        if ExpenseReportLine."Credit Card Feed No." <> 0 then
            DuplicateExpenseReportLine.SetFilter("Credit Card Feed No.", CardDuplicateFilterTok, 0, ExpenseReportLine."Credit Card Feed No.");
        TravelRequestNo := GetPerDiemTravelRequestNo(ExpenseReportLine);
        if TravelRequestNo = '' then
            exit(not DuplicateExpenseReportLine.IsEmpty());

        DuplicateExpenseReportLine.SetLoadFields("Expense User No.", "Expense Detail Required", "Spend Request No.", "Document No.");
        if not DuplicateExpenseReportLine.FindSet() then
            exit(false);
        GetTravelRequestReportNos(TravelRequestNo, TravelRequestReportNos);
        repeat
            if not IsOtherTravelerPerDiemLine(DuplicateExpenseReportLine, ExpenseReportLine."Expense User No.", TravelRequestNo, TravelRequestReportNos) then
                exit(true);
        until DuplicateExpenseReportLine.Next() = 0;
        exit(false);
    end;

    /// <summary>
    /// Returns the travel request of a per diem line, or blank for other lines.
    /// Non-refundable lines have no travel request of their own, so the travel request of the expense report is used.
    /// </summary>
    local procedure GetPerDiemTravelRequestNo(ExpenseReportLine: Record "Expense Report Line"): Code[20]
    var
        ExpenseReportHeader: Record "Expense Report Header";
    begin
        if ExpenseReportLine."Expense Detail Required" <> ExpenseReportLine."Expense Detail Required"::"Per Diem" then
            exit('');
        if ExpenseReportLine."Spend Request No." <> '' then
            exit(ExpenseReportLine."Spend Request No.");
        if ExpenseReportHeader.Get(ExpenseReportLine."Document No.") then
            exit(ExpenseReportHeader."Spend Request No.");
    end;

    /// <summary>
    /// Returns the expense reports created for the travelers of a travel request, so matches can be checked without reading their headers.
    /// </summary>
    local procedure GetTravelRequestReportNos(TravelRequestNo: Code[20]; var TravelRequestReportNos: List of [Code[20]])
    var
        ExpenseReportHeader: Record "Expense Report Header";
    begin
        ExpenseReportHeader.SetLoadFields("No.");
        ExpenseReportHeader.SetRange("Spend Request No.", TravelRequestNo);
        if ExpenseReportHeader.FindSet() then
            repeat
                TravelRequestReportNos.Add(ExpenseReportHeader."No.");
            until ExpenseReportHeader.Next() = 0;
    end;

    local procedure GetPostedTravelRequestReportNos(TravelRequestNo: Code[20]; var TravelRequestReportNos: List of [Code[20]])
    var
        PostedExpenseReportHeader: Record "Posted Expense Report Header";
    begin
        PostedExpenseReportHeader.SetLoadFields("No.");
        PostedExpenseReportHeader.SetRange("Spend Request No.", TravelRequestNo);
        if PostedExpenseReportHeader.FindSet() then
            repeat
                TravelRequestReportNos.Add(PostedExpenseReportHeader."No.");
            until PostedExpenseReportHeader.Next() = 0;
    end;

    /// <summary>
    /// Per diem lines created for each traveler of a travel request share the same date and amount and have no receipt or merchant,
    /// so a per diem line of another traveler on the same travel request must not be treated as a duplicate.
    /// Non-refundable lines have no travel request of their own, so their expense report is looked up in the travel request's reports.
    /// </summary>
    local procedure IsOtherTravelerPerDiemLine(MatchExpenseReportLine: Record "Expense Report Line"; ExpenseUserNo: Code[20]; TravelRequestNo: Code[20]; TravelRequestReportNos: List of [Code[20]]): Boolean
    begin
        if MatchExpenseReportLine."Expense User No." = ExpenseUserNo then
            exit(false);
        if MatchExpenseReportLine."Expense Detail Required" <> MatchExpenseReportLine."Expense Detail Required"::"Per Diem" then
            exit(false);
        if MatchExpenseReportLine."Spend Request No." <> '' then
            exit(MatchExpenseReportLine."Spend Request No." = TravelRequestNo);
        exit(TravelRequestReportNos.Contains(MatchExpenseReportLine."Document No."));
    end;

    local procedure IsOtherTravelerPerDiemLine(MatchPostedExpenseReportLine: Record "Posted Expense Report Line"; ExpenseUserNo: Code[20]; TravelRequestNo: Code[20]; TravelRequestReportNos: List of [Code[20]]): Boolean
    begin
        if MatchPostedExpenseReportLine."Expense User No." = ExpenseUserNo then
            exit(false);
        if MatchPostedExpenseReportLine."Expense Detail Required" <> MatchPostedExpenseReportLine."Expense Detail Required"::"Per Diem" then
            exit(false);
        if MatchPostedExpenseReportLine."Spend Request No." <> '' then
            exit(MatchPostedExpenseReportLine."Spend Request No." = TravelRequestNo);
        exit(TravelRequestReportNos.Contains(MatchPostedExpenseReportLine."Document No."));
    end;

    local procedure ExistDuplicateInPostedExpenseReportLine(ExpenseReportLine: Record "Expense Report Line"): Boolean
    var
        PostedExpenseReportLine: Record "Posted Expense Report Line";
        NegativeExpenseDateFormula: DateFormula;
        TravelRequestReportNos: List of [Code[20]];
        TravelRequestNo: Code[20];
    begin
        PostedExpenseReportLine.SetRange("Expense Ext. Doc. No.", ExpenseReportLine."Expense Ext. Doc. No.");
        if (ExpenseReportLine."Expense Date" <> 0D) and TryGetNegativeExpenseDateFormula(NegativeExpenseDateFormula) then
            PostedExpenseReportLine.SetRange("Expense Date", CalcDate(NegativeExpenseDateFormula, ExpenseReportLine."Expense Date"), ExpenseReportLine."Expense Date")
        else
            PostedExpenseReportLine.SetRange("Expense Date", ExpenseReportLine."Expense Date");

        PostedExpenseReportLine.SetRange("Merchant Name", ExpenseReportLine."Merchant Name");
        PostedExpenseReportLine.SetRange(Amount, ExpenseReportLine.Amount);
        if ExpenseReportLine."Credit Card Feed No." <> 0 then
            PostedExpenseReportLine.SetFilter("Credit Card Feed No.", CardDuplicateFilterTok, 0, ExpenseReportLine."Credit Card Feed No.");
        TravelRequestNo := GetPerDiemTravelRequestNo(ExpenseReportLine);
        if TravelRequestNo = '' then
            exit(not PostedExpenseReportLine.IsEmpty());

        PostedExpenseReportLine.SetLoadFields("Expense User No.", "Expense Detail Required", "Spend Request No.", "Document No.");
        if not PostedExpenseReportLine.FindSet() then
            exit(false);
        GetPostedTravelRequestReportNos(TravelRequestNo, TravelRequestReportNos);
        repeat
            if not IsOtherTravelerPerDiemLine(PostedExpenseReportLine, ExpenseReportLine."Expense User No.", TravelRequestNo, TravelRequestReportNos) then
                exit(true);
        until PostedExpenseReportLine.Next() = 0;
        exit(false);
    end;

    local procedure TryGetNegativeExpenseDateFormula(var NegativeExpenseAgeFormula: DateFormula): Boolean
    var
        DateFormulaText: Text;
    begin
        DateFormulaText := DelChr(Format(ExpenseAgentSetup."Do Not Allow Exp. Older Than", 0, 9), '=', '<>');
        if DateFormulaText = '' then
            exit(false);
        if not DateFormulaText.StartsWith('-') then
            DateFormulaText := '-' + DateFormulaText;

        exit(Evaluate(NegativeExpenseAgeFormula, '<' + DateFormulaText + '>', 9));
    end;

    local procedure ShowMissingAttachmentNotification(ExpenseReportLine: Record "Expense Report Line")
    var
        AttachmentMissingNotification: Notification;
    begin
        AttachmentMissingNotification.Id := GetExpenseReportLineAttachmentMissingNotificationGuid();
        AttachmentMissingNotification.Message(StrSubstNo(ExpenseReportLineAttachmentMissingMsg, ExpenseReportLine."Document No.", ExpenseReportLine."Line No."));
        AttachmentMissingNotification.Scope := NotificationScope::LocalScope;
        AttachmentMissingNotification.Send();
    end;

    local procedure ValidateExpenseDetailRequirement(Expense: Record Expense; WaitingForReceipt: Boolean)
    begin
        if not WaitingForReceipt then begin
            case Expense."Expense Detail Required" of
                Expense."Expense Detail Required"::Participants:
                    ValidateParticipantsRequired(Expense);
                Expense."Expense Detail Required"::"Per Diem":
                    ValidatePerDiemRequired(Expense);
                Expense."Expense Detail Required"::Mileage:
                    ValidateMileageRequired(Expense);
            end;

            if Expense.IsItemizationRequired() then
                ValidateItemizationRequired(Expense);
        end;

        ValidateRuleRestriction(Expense);
    end;

    local procedure ValidateItemizationRequired(Expense: Record Expense)
    var
        ExpenseSubCategory: Record "Expense Subcategory";
        ExpenseItemization: Record "Expense Itemization";
        ExpenseRuleViolation: Record "Expense Rule Violation";
        EnforcedItemization: Boolean;
    begin
        EnforcedItemization := Expense.IsEnforcedItemizationRequired();
        if not EnforcedItemization then begin
            ExpenseSubCategory.SetRange("Expense Category Code", Expense."Expense Category");
            if ExpenseSubCategory.IsEmpty() then begin
                ExpenseRuleViolation.AddRuleViolation(Expense."No.", StrSubstNo(MissingExpenseSubCategoryErr, Expense."Expense Category"));
                exit;
            end;
        end;

        ExpenseItemization.SetRange("Expense No.", Expense."No.");
        if not EnforcedItemization then
            if ExpenseItemization.IsEmpty() then
                ExpenseRuleViolation.AddRuleViolation(Expense."No.", ItemizationRequiredErr);

        ValidateExpenseItemizationCurrency(Expense);

        if not EnforcedItemization then begin
            ExpenseItemization.SetRange("Expense Subcategory Code", '');
            if ExpenseItemization.FindFirst() then
                ExpenseRuleViolation.AddRuleViolation(
                    Expense."No.",
                    StrSubstNo(
                        ExpenseSubCategoryMustBeRequiredInExpenseErr,
                        ExpenseItemization.FieldCaption("Expense Subcategory Code"),
                        ExpenseItemization."Expense No.",
                        ExpenseItemization."Line No."));
        end;
    end;

    local procedure ValidateExpenseItemizationCurrency(Expense: Record Expense)
    var
        ExpenseItemization: Record "Expense Itemization";
        ExpenseRuleViolation: Record "Expense Rule Violation";
    begin
        ExpenseItemization.SetRange("Expense No.", Expense."No.");
        ExpenseItemization.SetFilter("Currency Code", '<>%1', Expense."Currency Code");
        if ExpenseItemization.FindFirst() then
            ExpenseRuleViolation.AddRuleViolation(
                Expense."No.",
                StrSubstNo(
                    ExpenseItemizationCurrencyMismatchErr,
                    ExpenseItemization.FieldCaption("Currency Code"),
                    ExpenseItemization.TableCaption(),
                    Expense.TableCaption(),
                    ExpenseItemization."Expense No.",
                    ExpenseItemization."Line No."));
    end;

    local procedure ValidateParticipantsRequired(Expense: Record Expense)
    var
        ExpenseParticipant: Record "Expense Participant";
        ExpenseRuleViolation: Record "Expense Rule Violation";
    begin
        ExpenseParticipant.SetRange("Expense No.", Expense."No.");
        if ExpenseParticipant.IsEmpty() then
            ExpenseRuleViolation.AddRuleViolation(Expense."No.", ParticipantsRequiredErr);
        if ExpenseParticipant.FindSet() then
            repeat
                if ExpenseParticipant."Participant Type" = ExpenseParticipant."Participant Type"::Employee then
                    if ExpenseParticipant."Participant Employee No." = '' then
                        ExpenseRuleViolation.AddRuleViolation(
                            Expense."No.",
                            StrSubstNo(ParticipantEmployeeMustBeRequiredInExpenseErr, ExpenseParticipant.FieldCaption("Participant Employee No."), ExpenseParticipant."Expense No.", ExpenseParticipant."Line No."));
            until ExpenseParticipant.Next() = 0;
    end;

    local procedure ValidatePerDiemRequired(Expense: Record Expense)
    var
        ExpensePerDiem: Record "Expense Per Diem";
        ExpenseRuleViolation: Record "Expense Rule Violation";
    begin
        ExpensePerDiem.SetRange("Expense No.", Expense."No.");
        if ExpensePerDiem.IsEmpty() then
            ExpenseRuleViolation.AddRuleViolation(Expense."No.", PerDiemRequiredErr);
    end;

    local procedure ValidateMileageRequired(Expense: Record Expense)
    var
        ExpenseRuleViolation: Record "Expense Rule Violation";
    begin
        if Expense.Mileage <= 0 then
            ExpenseRuleViolation.AddRuleViolation(Expense."No.", MileageRequiredErr);
    end;

    local procedure ValidateRuleRestriction(Expense: Record Expense)
    var
        ExpenseItemization: Record "Expense Itemization";
        ExpenseParticipant: Record "Expense Participant";
        ExpensePerDiem: Record "Expense Per Diem";
        ExpenseRuleViolation: Record "Expense Rule Violation";
        HasItemization: Boolean;
        HasParticipants: Boolean;
        HasPerDiem: Boolean;
        HasMileage: Boolean;
        ItemizationRequired: Boolean;
    begin
        ExpenseItemization.SetRange("Expense No.", Expense."No.");
        HasItemization := not ExpenseItemization.IsEmpty();

        ExpenseParticipant.SetRange("Expense No.", Expense."No.");
        HasParticipants := not ExpenseParticipant.IsEmpty();

        ExpensePerDiem.SetRange("Expense No.", Expense."No.");
        HasPerDiem := not ExpensePerDiem.IsEmpty();

        HasMileage := Expense.Mileage > 0;

        ItemizationRequired := Expense.IsItemizationRequired();

        case Expense."Expense Detail Required" of
            Expense."Expense Detail Required"::Itemize:
                if HasParticipants or HasPerDiem or HasMileage then
                    ExpenseRuleViolation.AddRuleViolation(Expense."No.", StrSubstNo(RuleRestrictOnlyItemizationErr,
                        BuildExtraDetailsMessage(HasParticipants, HasPerDiem, HasMileage)));
            Expense."Expense Detail Required"::Participants:
                if (HasItemization and not ItemizationRequired) or HasPerDiem or HasMileage then
                    ExpenseRuleViolation.AddRuleViolation(Expense."No.", StrSubstNo(RuleRestrictOnlyParticipantsErr,
                        BuildExtraDetailsMessage(HasItemization and not ItemizationRequired, HasPerDiem, HasMileage)));
            Expense."Expense Detail Required"::"Per Diem":
                if (HasItemization and not ItemizationRequired) or HasParticipants or HasMileage then
                    ExpenseRuleViolation.AddRuleViolation(Expense."No.", StrSubstNo(RuleRestrictOnlyPerDiemErr,
                        BuildExtraDetailsMessage(HasItemization and not ItemizationRequired, HasParticipants, HasMileage)));
            Expense."Expense Detail Required"::Mileage:
                if (HasItemization and not ItemizationRequired) or HasParticipants or HasPerDiem then
                    ExpenseRuleViolation.AddRuleViolation(Expense."No.", StrSubstNo(RuleRestrictOnlyMileageErr,
                        BuildExtraDetailsMessage(HasItemization and not ItemizationRequired, HasParticipants, HasPerDiem)));
        end;
    end;

    local procedure ValidateAmountsByDetailType(Expense: Record Expense; ExpenseRuleHeader: Record "Expense Rule Header")
    begin
        if IsJustifiedCardAmount(Expense."Credit Card Feed No.", Expense.Justification) then
            exit;
        case Expense."Expense Detail Required" of
            Expense."Expense Detail Required"::Itemize:
                ValidateItemizationAmounts(Expense, ExpenseRuleHeader);
            Expense."Expense Detail Required"::Participants:
                ValidateParticipantsAmounts(Expense, ExpenseRuleHeader);
            Expense."Expense Detail Required"::Mileage:
                ValidateMileageAmounts(Expense, ExpenseRuleHeader);
        end;
    end;

    local procedure ValidateItemizationAmounts(Expense: Record Expense; ExpenseRuleHeader: Record "Expense Rule Header")
    begin
        ValidateAmountConditions(Expense."No.", Expense.Amount - Expense."Non-Refundable Amount", Expense."Amount (LCY)" - Expense."Non-Refundable Amount (LCY)", Expense."Currency Code", Expense."Expense Date", ExpenseRuleHeader);
    end;

    local procedure ValidateParticipantsAmounts(Expense: Record Expense; ExpenseRuleHeader: Record "Expense Rule Header")
    begin
        ValidateAmountConditions(Expense."No.", Expense.Amount - Expense."Non-Refundable Amount", Expense."Amount (LCY)" - Expense."Non-Refundable Amount (LCY)", Expense."Currency Code", Expense."Expense Date", ExpenseRuleHeader);
    end;

    local procedure ValidateMileageAmounts(Expense: Record Expense; ExpenseRuleHeader: Record "Expense Rule Header")
    begin
        ValidateAmountConditions(Expense."No.", Expense.Amount - Expense."Non-Refundable Amount", Expense."Amount (LCY)" - Expense."Non-Refundable Amount (LCY)", Expense."Currency Code", Expense."Expense Date", ExpenseRuleHeader);
    end;

    local procedure ValidateAmountConditions(ExpenseNo: Code[20]; Amount: Decimal; AmountLCY: Decimal; ExpenseCurrencyCode: Code[10]; ExpenseDate: Date; ExpenseRuleHeader: Record "Expense Rule Header")
    var
        ExpenseRuleCondition: Record "Expense Rule Condition";
        ExpenseRuleViolation: Record "Expense Rule Violation";
        CurrencyExchangeRate: Record "Currency Exchange Rate";
        Currency: Record Currency;
        CurrencyFactor: Decimal;
    begin
        if ExpenseCurrencyCode <> ExpenseRuleHeader."Currency Code" then
            if ExpenseRuleHeader."Currency Code" <> '' then begin
                Currency.Get(ExpenseRuleHeader."Currency Code");
                CurrencyFactor := CurrencyExchangeRate.ExchangeRate(ExpenseDate, ExpenseRuleHeader."Currency Code");
                Amount :=
                    Round(
                        CurrencyExchangeRate.ExchangeAmtLCYToFCY(ExpenseDate, ExpenseRuleHeader."Currency Code", AmountLCY, CurrencyFactor),
                        Currency."Amount Rounding Precision");
            end else
                Amount := AmountLCY;

        ExpenseRuleCondition.SetRange("Expense Category Code", ExpenseRuleHeader."Expense Category Code");
        ExpenseRuleCondition.SetRange("Expense Location", ExpenseRuleHeader."Expense Location");
        ExpenseRuleCondition.SetRange("Effective Date", ExpenseRuleHeader."Effective Date");
        if ExpenseRuleCondition.FindSet() then
            repeat
                case ExpenseRuleCondition."Condition Type" of
                    ExpenseRuleCondition."Condition Type"::" ":
                        ;
                    ExpenseRuleCondition."Condition Type"::"Fix Amount":
                        if Amount <> ExpenseRuleCondition.Value then
                            ExpenseRuleViolation.AddRuleViolation(ExpenseNo, StrSubstNo(FixAmountErr, ExpenseRuleCondition.Value));
                    ExpenseRuleCondition."Condition Type"::"Min Amount":
                        if Amount < ExpenseRuleCondition.Value then
                            ExpenseRuleViolation.AddRuleViolation(ExpenseNo, StrSubstNo(MinAmountErr, ExpenseRuleCondition.Value));
                    ExpenseRuleCondition."Condition Type"::"Max Amount":
                        if Amount > ExpenseRuleCondition.Value then
                            ExpenseRuleViolation.AddRuleViolation(ExpenseNo, StrSubstNo(MaxAmountErr, ExpenseRuleCondition.Value));
                end;
            until ExpenseRuleCondition.Next() = 0;
    end;

    local procedure ValidateAmountsByDetailType(Expense: Record Expense)
    begin
        case Expense."Expense Detail Required" of
            Expense."Expense Detail Required"::Itemize:
                ValidateItemizationAmounts(Expense);
            Expense."Expense Detail Required"::Mileage:
                ValidateMileageAmounts(Expense);
        end;
    end;

    local procedure ValidateItemizationAmounts(Expense: Record Expense)
    var
        ExpenseItemization: Record "Expense Itemization";
        ExpenseRuleViolation: Record "Expense Rule Violation";
        TotalAmount: Decimal;
        TotalReductionAmount: Decimal;
    begin
        ExpenseItemization.SetRange("Expense No.", Expense."No.");
        ExpenseItemization.CalcSums(Amount);
        TotalAmount := ExpenseItemization.Amount;

        ExpenseItemization.SetRange(Refundable, false);
        ExpenseItemization.CalcSums(Amount);
        TotalReductionAmount := ExpenseItemization.Amount;
        if TotalAmount <> Expense.Amount then
            ExpenseRuleViolation.AddRuleViolation(Expense."No.", StrSubstNo(ItemizationTotalMismatchErr, TotalAmount, Expense.Amount));
        if TotalReductionAmount <> Expense."Non-Refundable Amount" then
            ExpenseRuleViolation.AddRuleViolation(Expense."No.", StrSubstNo(ItemizationTotalReductionMismatchErr, TotalReductionAmount, Expense."Non-Refundable Amount"));
    end;

    local procedure ValidateMileageAmounts(Expense: Record Expense)
    var
        ExpenseCurrency: Record Currency;
        ExpenseRuleViolation: Record "Expense Rule Violation";
        StandardRate: Decimal;
        CalculatedAmount: Decimal;
        EffectiveDistance: Decimal;
    begin
        if Expense."Currency Code" = '' then
            ExpenseCurrency.InitRoundingPrecision()
        else
            ExpenseCurrency.Get(Expense."Currency Code");

        StandardRate := ExpenseAutoPopulation.GetStandardRateOfMileage(Expense."Expense Date", Expense."Currency Code", Expense."Currency Factor", ExpenseAgentSetup."Standard Rate of Mileage", Expense."Vehicle Type");
        EffectiveDistance := ExpenseAutoPopulation.GetEffectiveDistance(Expense.Mileage, Expense."Round Trip");
        CalculatedAmount := Round(EffectiveDistance * StandardRate, ExpenseCurrency."Amount Rounding Precision");
        if CalculatedAmount <> Expense.Amount then
            ExpenseRuleViolation.AddRuleViolation(Expense."No.", StrSubstNo(MileageCalculationMismatchErr, EffectiveDistance, StandardRate, CalculatedAmount, Expense.Amount));
    end;

    local procedure BuildExtraDetailsMessage(HasFirst: Boolean; HasSecond: Boolean; HasThird: Boolean): Text
    var
        ExtraItems: Text;
    begin
        ExtraItems := '';
        if HasFirst then
            ExtraItems := ParticipantsItemizationLbl;
        if HasSecond then
            if ExtraItems <> '' then
                ExtraItems := ExtraItems + AndLbl + PerDiemLbl
            else
                ExtraItems := PerDiemLbl;
        if HasThird then
            if ExtraItems <> '' then
                ExtraItems := ExtraItems + AndLbl + MileageLbl
            else
                ExtraItems := MileageLbl;
        if ExtraItems = '' then
            ExtraItems := AdditionalDetailsLbl;

        exit(ExtraItems);
    end;

    /// <summary>
    /// Validates the report line against the rules. While a card line waits for its receipt, the receipt number, the category's
    /// detail requirement, the itemization total and the justification are not checked, because the receipt brings them.
    /// </summary>
    procedure ValidateExpenseReportLineAgainstRule(var ExpenseReportLine: Record "Expense Report Line")
    var
        ExpenseRuleHeader: Record "Expense Rule Header";
        ExpenseReportRuleViolation: Record "Expense Report Rule Violation";
        WaitingForReceipt: Boolean;
    begin
        ExpenseReportRuleViolation.ClearRuleViolations(ExpenseReportLine."Document No.", ExpenseReportLine."Line No.");
        WaitingForReceipt := IsCardLineWaitingForReceipt(ExpenseReportLine);
        InitialExpenseReportLineValidation(ExpenseReportLine, WaitingForReceipt);
        if not ShouldApplyRule(ExpenseReportLine."Expense Detail Required") then
            exit;
        if not ExpenseRuleHeader.FindApplicableRule(ExpenseReportLine) then
            exit;

        if not WaitingForReceipt then
            ValidateJustificationRequirementForReportLine(ExpenseReportLine, ExpenseRuleHeader);
        ValidateAmountsByDetailTypeForReportLine(ExpenseReportLine, ExpenseRuleHeader);
        ValidateRuleFieldsForReportLine(ExpenseReportLine, ExpenseRuleHeader);
    end;

    procedure ValidateItemizationAmount(ExpenseReportLine: Record "Expense Report Line"; JustWarning: Boolean)
    var
        ExpenseReportLineItemization: Record "Expense Report Line Item";
        ExpenseReportRuleViolation: Record "Expense Report Rule Violation";
        TotalReductionAmount: Decimal;
    begin
        if not (ExpenseReportLine."Expense Detail Required" = ExpenseReportLine."Expense Detail Required"::Itemize) then
            exit;

        ExpenseReportLineItemization.SetRange("Expense Report No.", ExpenseReportLine."Document No.");
        ExpenseReportLineItemization.SetRange("Expense Report Line No.", ExpenseReportLine."Line No.");
        if not ExpenseReportLineItemization.IsEmpty() then
            ExpenseReportLineItemization.CalcSums(Amount);
        if ExpenseReportLine.Amount <> ExpenseReportLineItemization.Amount then
            if JustWarning then
                Message(ItemizationTotalMismatchErr, ExpenseReportLineItemization.Amount, ExpenseReportLine.Amount)
            else
                ExpenseReportRuleViolation.AddRuleViolation(
                    ExpenseReportLine."Document No.",
                    ExpenseReportLine."Line No.",
                    StrSubstNo(ItemizationTotalMismatchErr, ExpenseReportLineItemization.Amount, ExpenseReportLine.Amount));
        if not JustWarning then begin
            ExpenseReportLineItemization.SetRange(Refundable, false);
            if not ExpenseReportLineItemization.IsEmpty() then begin
                ExpenseReportLineItemization.CalcSums(Amount);
                TotalReductionAmount := ExpenseReportLineItemization.Amount;
            end;
            if TotalReductionAmount <> ExpenseReportLine."Non-Refundable Amount" then
                ExpenseReportRuleViolation.AddRuleViolation(ExpenseReportLine."Document No.", ExpenseReportLine."Line No.", StrSubstNo(ItemizationTotalReductionMismatchErr, TotalReductionAmount, ExpenseReportLine."Non-Refundable Amount"));
        end;
    end;

    local procedure ValidateJustificationRequirementForReportLine(ExpenseReportLine: Record "Expense Report Line"; ExpenseRuleHeader: Record "Expense Rule Header")
    var
        ExpenseReportRuleViolation: Record "Expense Report Rule Violation";
        JustificationRequired: Boolean;
    begin
        case ExpenseRuleHeader."Justification Required" of
            ExpenseRuleHeader."Justification Required"::" ":
                exit;
            ExpenseRuleHeader."Justification Required"::Always:
                JustificationRequired := true;
            ExpenseRuleHeader."Justification Required"::"Against Conditions":
                JustificationRequired := CheckJustificationFromConditionsForReportLine(ExpenseReportLine, ExpenseRuleHeader);
        end;
        if JustificationRequired and (ExpenseReportLine.Justification = '') then
            ExpenseReportRuleViolation.AddRuleViolation(ExpenseReportLine."Document No.", ExpenseReportLine."Line No.", JustificationRequiredErr);
    end;

    local procedure ValidateExpenseDetailRequirementForReportLine(ExpenseReportLine: Record "Expense Report Line"; WaitingForReceipt: Boolean)
    begin
        if not WaitingForReceipt then begin
            case ExpenseReportLine."Expense Detail Required" of
                ExpenseReportLine."Expense Detail Required"::Participants:
                    ValidateParticipantsRequiredForReportLine(ExpenseReportLine);
                ExpenseReportLine."Expense Detail Required"::"Per Diem":
                    ValidatePerDiemRequiredForReportLine(ExpenseReportLine);
                ExpenseReportLine."Expense Detail Required"::Mileage:
                    ValidateMileageRequiredForReportLine(ExpenseReportLine);
            end;

            if ExpenseReportLine.IsItemizationRequired() then
                ValidateItemizationRequiredForReportLine(ExpenseReportLine);
        end;

        ValidateRuleRestrictionForReportLine(ExpenseReportLine);
    end;

    local procedure ValidateItemizationRequiredForReportLine(ExpenseReportLine: Record "Expense Report Line")
    var
        ExpReportLineItemization: Record "Expense Report Line Item";
        ExpenseReportRuleViolation: Record "Expense Report Rule Violation";
        ExpenseSubCategory: Record "Expense Subcategory";
        EnforcedItemization: Boolean;
    begin
        EnforcedItemization := ExpenseReportLine.IsEnforcedItemizationRequired();
        if not EnforcedItemization then begin
            ExpenseSubCategory.SetRange("Expense Category Code", ExpenseReportLine."Expense Category");
            if ExpenseSubCategory.IsEmpty() then begin
                ExpenseReportRuleViolation.AddRuleViolation(ExpenseReportLine."Document No.", ExpenseReportLine."Line No.", StrSubstNo(MissingExpenseSubCategoryErr, ExpenseReportLine."Expense Category"));
                exit;
            end;
        end;

        ExpReportLineItemization.SetRange("Expense Report No.", ExpenseReportLine."Document No.");
        ExpReportLineItemization.SetRange("Expense Report Line No.", ExpenseReportLine."Line No.");
        if not EnforcedItemization then
            if ExpReportLineItemization.IsEmpty() then
                ExpenseReportRuleViolation.AddRuleViolation(ExpenseReportLine."Document No.", ExpenseReportLine."Line No.", ItemizationRequiredErr);

        ValidateExpenseReportItemizationCurrency(ExpenseReportLine);

        if not EnforcedItemization then begin
            ExpReportLineItemization.SetRange("Expense Subcategory Code", '');
            if ExpReportLineItemization.FindFirst() then
                ExpenseReportRuleViolation.AddRuleViolation(
                    ExpenseReportLine."Document No.",
                    ExpenseReportLine."Line No.",
                    StrSubstNo(
                        ExpenseSubCategoryMustBeRequiredInExpenseReportErr,
                        ExpReportLineItemization.FieldCaption("Expense Subcategory Code"),
                        ExpReportLineItemization."Expense Report No.",
                        ExpReportLineItemization."Expense Report Line No.",
                        ExpReportLineItemization."Line No."));
        end;
    end;

    local procedure ValidateExpenseReportItemizationCurrency(ExpenseReportLine: Record "Expense Report Line")
    var
        ExpReportLineItemization: Record "Expense Report Line Item";
        ExpenseReportRuleViolation: Record "Expense Report Rule Violation";
    begin
        ExpReportLineItemization.SetRange("Expense Report No.", ExpenseReportLine."Document No.");
        ExpReportLineItemization.SetRange("Expense Report Line No.", ExpenseReportLine."Line No.");
        ExpReportLineItemization.SetFilter("Currency Code", '<>%1', ExpenseReportLine."Expense Currency Code");
        if ExpReportLineItemization.FindFirst() then
            ExpenseReportRuleViolation.AddRuleViolation(
                ExpenseReportLine."Document No.",
                ExpenseReportLine."Line No.",
                StrSubstNo(
                    ExpenseReportItemizationCurrencyMismatchErr,
                    ExpReportLineItemization.FieldCaption("Currency Code"),
                    ExpReportLineItemization.TableCaption(),
                    ExpenseReportLine.FieldCaption("Expense Currency Code"),
                    ExpenseReportLine.TableCaption(),
                    ExpReportLineItemization."Expense Report No.",
                    ExpReportLineItemization."Expense Report Line No.",
                    ExpReportLineItemization."Line No."));
    end;

    local procedure ValidateParticipantsRequiredForReportLine(ExpenseReportLine: Record "Expense Report Line")
    var
        ExpenseReportLineParticip: Record "Expense Report Line Particip.";
        ExpenseReportRuleViolation: Record "Expense Report Rule Violation";
    begin
        ExpenseReportLineParticip.SetRange("Expense Report No.", ExpenseReportLine."Document No.");
        ExpenseReportLineParticip.SetRange("Expense Report Line No.", ExpenseReportLine."Line No.");
        if ExpenseReportLineParticip.IsEmpty() then
            ExpenseReportRuleViolation.AddRuleViolation(ExpenseReportLine."Document No.", ExpenseReportLine."Line No.", ParticipantsRequiredErr);
        if ExpenseReportLineParticip.FindSet() then
            repeat
                if ExpenseReportLineParticip."Participant Type" = ExpenseReportLineParticip."Participant Type"::Employee then
                    if ExpenseReportLineParticip."Participant Employee No." = '' then
                        ExpenseReportRuleViolation.AddRuleViolation(
                            ExpenseReportLine."Document No.",
                            ExpenseReportLine."Line No.",
                            StrSubstNo(
                                ParticipantEmployeeMustBeRequiredInExpenseReportErr,
                                ExpenseReportLineParticip.FieldCaption("Participant Employee No."),
                                ExpenseReportLineParticip."Expense Report No.",
                                ExpenseReportLineParticip."Expense Report Line No.",
                                ExpenseReportLineParticip."Line No."));
            until ExpenseReportLineParticip.Next() = 0;
    end;

    local procedure ValidatePerDiemRequiredForReportLine(ExpenseReportLine: Record "Expense Report Line")
    var
        ExpenseReportLinePerDiem: Record "Expense Report Line Per Diem";
        ExpenseReportRuleViolation: Record "Expense Report Rule Violation";
    begin
        ExpenseReportLinePerDiem.SetRange("Expense Report No.", ExpenseReportLine."Document No.");
        ExpenseReportLinePerDiem.SetRange("Expense Report Line No.", ExpenseReportLine."Line No.");
        if ExpenseReportLinePerDiem.IsEmpty() then
            ExpenseReportRuleViolation.AddRuleViolation(ExpenseReportLine."Document No.", ExpenseReportLine."Line No.", PerDiemRequiredErr);
    end;

    local procedure ValidateMileageRequiredForReportLine(ExpenseReportLine: Record "Expense Report Line")
    var
        ExpenseReportRuleViolation: Record "Expense Report Rule Violation";
    begin
        if ExpenseReportLine.Mileage <= 0 then
            ExpenseReportRuleViolation.AddRuleViolation(ExpenseReportLine."Document No.", ExpenseReportLine."Line No.", MileageRequiredErr);
    end;

    local procedure ValidateRuleRestrictionForReportLine(ExpenseReportLine: Record "Expense Report Line")
    var
        ExpReportLineItemization: Record "Expense Report Line Item";
        ExpenseReportLineParticip: Record "Expense Report Line Particip.";
        ExpenseReportLinePerDiem: Record "Expense Report Line Per Diem";
        ExpenseReportRuleViolation: Record "Expense Report Rule Violation";
        HasItemization: Boolean;
        HasParticipants: Boolean;
        HasPerDiem: Boolean;
        HasMileage: Boolean;
        ItemizationRequired: Boolean;
    begin
        ExpReportLineItemization.SetRange("Expense Report No.", ExpenseReportLine."Document No.");
        ExpReportLineItemization.SetRange("Expense Report Line No.", ExpenseReportLine."Line No.");
        HasItemization := not ExpReportLineItemization.IsEmpty();

        ExpenseReportLineParticip.SetRange("Expense Report No.", ExpenseReportLine."Document No.");
        ExpenseReportLineParticip.SetRange("Expense Report Line No.", ExpenseReportLine."Line No.");
        HasParticipants := not ExpenseReportLineParticip.IsEmpty();

        ExpenseReportLinePerDiem.SetRange("Expense Report No.", ExpenseReportLine."Document No.");
        ExpenseReportLinePerDiem.SetRange("Expense Report Line No.", ExpenseReportLine."Line No.");
        HasPerDiem := not ExpenseReportLinePerDiem.IsEmpty();

        HasMileage := false;

        ItemizationRequired := ExpenseReportLine.IsItemizationRequired();

        case ExpenseReportLine."Expense Detail Required" of
            ExpenseReportLine."Expense Detail Required"::Itemize:
                if HasParticipants or HasPerDiem or HasMileage then
                    ExpenseReportRuleViolation.AddRuleViolation(ExpenseReportLine."Document No.", ExpenseReportLine."Line No.", StrSubstNo(RuleRestrictOnlyItemizationErr,
                        BuildExtraDetailsMessage(HasParticipants, HasPerDiem, HasMileage)));
            ExpenseReportLine."Expense Detail Required"::Participants:
                if (HasItemization and not ItemizationRequired) or HasPerDiem or HasMileage then
                    ExpenseReportRuleViolation.AddRuleViolation(ExpenseReportLine."Document No.", ExpenseReportLine."Line No.", StrSubstNo(RuleRestrictOnlyParticipantsErr,
                        BuildExtraDetailsMessage(HasItemization and not ItemizationRequired, HasPerDiem, HasMileage)));
            ExpenseReportLine."Expense Detail Required"::"Per Diem":
                if (HasItemization and not ItemizationRequired) or HasParticipants or HasMileage then
                    ExpenseReportRuleViolation.AddRuleViolation(ExpenseReportLine."Document No.", ExpenseReportLine."Line No.", StrSubstNo(RuleRestrictOnlyPerDiemErr,
                        BuildExtraDetailsMessage(HasItemization and not ItemizationRequired, HasParticipants, HasMileage)));
            ExpenseReportLine."Expense Detail Required"::Mileage:
                if (HasItemization and not ItemizationRequired) or HasParticipants or HasPerDiem then
                    ExpenseReportRuleViolation.AddRuleViolation(ExpenseReportLine."Document No.", ExpenseReportLine."Line No.", StrSubstNo(RuleRestrictOnlyMileageErr,
                        BuildExtraDetailsMessage(HasItemization and not ItemizationRequired, HasParticipants, HasPerDiem)));
        end;
    end;

    local procedure ValidateAmountsByDetailTypeForReportLine(ExpenseReportLine: Record "Expense Report Line"; ExpenseRuleHeader: Record "Expense Rule Header")
    begin
        case ExpenseReportLine."Expense Detail Required" of
            ExpenseReportLine."Expense Detail Required"::Itemize:
                ValidateItemizationAmountsForReportLine(ExpenseReportLine, ExpenseRuleHeader);
            ExpenseReportLine."Expense Detail Required"::Participants:
                ValidateParticipantsAmountsForReportLine(ExpenseReportLine, ExpenseRuleHeader);
            ExpenseReportLine."Expense Detail Required"::Mileage:
                ValidateMileageAmountsForReportLine(ExpenseReportLine, ExpenseRuleHeader);
        end;
    end;

    local procedure ValidateItemizationAmountsForReportLine(ExpenseReportLine: Record "Expense Report Line"; ExpenseRuleHeader: Record "Expense Rule Header")
    begin
        ValidateAmountConditionsForReportLine(ExpenseReportLine, ExpenseRuleHeader);
    end;

    local procedure ValidateParticipantsAmountsForReportLine(ExpenseReportLine: Record "Expense Report Line"; ExpenseRuleHeader: Record "Expense Rule Header")
    begin
        ValidateAmountConditionsForReportLine(ExpenseReportLine, ExpenseRuleHeader);
    end;

    local procedure ValidateMileageAmountsForReportLine(ExpenseReportLine: Record "Expense Report Line"; ExpenseRuleHeader: Record "Expense Rule Header")
    begin
        ValidateAmountConditionsForReportLine(ExpenseReportLine, ExpenseRuleHeader);
    end;

    local procedure ValidateAmountsByDetailTypeForReportLine(ExpenseReportLine: Record "Expense Report Line")
    begin
        case ExpenseReportLine."Expense Detail Required" of
            ExpenseReportLine."Expense Detail Required"::Itemize:
                ValidateItemizationAmountsForReportLine(ExpenseReportLine);
            ExpenseReportLine."Expense Detail Required"::Mileage:
                ValidateMileageAmountsForReportLine(ExpenseReportLine);
        end;
    end;

    local procedure ValidateItemizationAmountsForReportLine(ExpenseReportLine: Record "Expense Report Line")
    var
        ExpenseReportItemLine: Record "Expense Report Line Item";
        ExpenseReportRuleViolation: Record "Expense Report Rule Violation";
        TotalAmount: Decimal;
        TotalReductionAmount: Decimal;
    begin
        ExpenseReportItemLine.SetRange("Expense Report No.", ExpenseReportLine."Document No.");
        ExpenseReportItemLine.SetRange("Expense Report Line No.", ExpenseReportLine."Line No.");
        ExpenseReportItemLine.CalcSums(Amount);
        TotalAmount := ExpenseReportItemLine.Amount;
        if TotalAmount <> ExpenseReportLine.Amount then
            ExpenseReportRuleViolation.AddRuleViolation(ExpenseReportLine."Document No.", ExpenseReportLine."Line No.", StrSubstNo(ItemizationTotalMismatchErr, TotalAmount, ExpenseReportLine.Amount));

        ExpenseReportItemLine.SetRange(Refundable, false);
        ExpenseReportItemLine.CalcSums(Amount);
        TotalReductionAmount := ExpenseReportItemLine.Amount;
        if TotalReductionAmount <> ExpenseReportLine."Non-Refundable Amount" then
            ExpenseReportRuleViolation.AddRuleViolation(ExpenseReportLine."Document No.", ExpenseReportLine."Line No.", StrSubstNo(ItemizationTotalReductionMismatchErr, TotalReductionAmount, ExpenseReportLine."Non-Refundable Amount"));
    end;

    local procedure ValidateMileageAmountsForReportLine(ExpenseReportLine: Record "Expense Report Line")
    var
        ExpenseCurrency: Record Currency;
        ExpenseReportRuleViolation: Record "Expense Report Rule Violation";
        StandardRate: Decimal;
        CalculatedAmount: Decimal;
        EffectiveDistance: Decimal;
    begin
        if ExpenseReportLine."Expense Currency Code" = '' then
            ExpenseCurrency.InitRoundingPrecision()
        else
            ExpenseCurrency.Get(ExpenseReportLine."Expense Currency Code");

        StandardRate := ExpenseAutoPopulation.GetStandardRateOfMileage(ExpenseReportLine."Expense Date", ExpenseReportLine."Expense Currency Code", ExpenseReportLine."Expense Currency Factor", ExpenseAgentSetup."Standard Rate of Mileage", ExpenseReportLine."Vehicle Type");
        EffectiveDistance := ExpenseAutoPopulation.GetEffectiveDistance(ExpenseReportLine.Mileage, ExpenseReportLine."Round Trip");
        CalculatedAmount := Round(EffectiveDistance * StandardRate, ExpenseCurrency."Amount Rounding Precision");
        if CalculatedAmount <> ExpenseReportLine.Amount then
            ExpenseReportRuleViolation.AddRuleViolation(ExpenseReportLine."Document No.", ExpenseReportLine."Line No.", StrSubstNo(MileageCalculationMismatchErr, EffectiveDistance, StandardRate, CalculatedAmount, ExpenseReportLine.Amount));
    end;

    local procedure CheckJustificationFromConditionsForReportLine(ExpenseReportLine: Record "Expense Report Line"; ExpenseRuleHeader: Record "Expense Rule Header"): Boolean
    var
        ExpenseRuleCondition: Record "Expense Rule Condition";
        CurrencyExchangeRate: Record "Currency Exchange Rate";
        Currency: Record Currency;
        Amount: Decimal;
        AmountLCY: Decimal;
        CurrencyFactor: Decimal;
    begin
        Amount := ExpenseReportLine.Amount - ExpenseReportLine."Non-Refundable Amount";
        AmountLCY := ExpenseReportLine."Amount (LCY)" - ExpenseReportLine."Non-Refundable Amount (LCY)";
        if ExpenseReportLine."Expense Currency Code" <> ExpenseRuleHeader."Currency Code" then
            if ExpenseRuleHeader."Currency Code" <> '' then begin
                Currency.Get(ExpenseRuleHeader."Currency Code");

                CurrencyFactor := CurrencyExchangeRate.ExchangeRate(ExpenseReportLine."Expense Date", ExpenseRuleHeader."Currency Code");
                Amount :=
                    Round(
                        CurrencyExchangeRate.ExchangeAmtLCYToFCY(ExpenseReportLine."Expense Date", ExpenseRuleHeader."Currency Code", AmountLCY, CurrencyFactor),
                        Currency."Amount Rounding Precision");
            end else
                Amount := AmountLCY;

        ExpenseRuleCondition.SetRange("Expense Category Code", ExpenseRuleHeader."Expense Category Code");
        ExpenseRuleCondition.SetRange("Expense Location", ExpenseRuleHeader."Expense Location");
        ExpenseRuleCondition.SetRange("Effective Date", ExpenseRuleHeader."Effective Date");
        ExpenseRuleCondition.SetRange("Condition Type", ExpenseRuleCondition."Condition Type"::"At Least Justification Needed");
        if ExpenseRuleCondition.FindSet() then
            repeat
                if Amount >= ExpenseRuleCondition."Value" then
                    exit(true);
            until ExpenseRuleCondition.Next() = 0;

        exit(false);
    end;

    local procedure ValidateAmountConditionsForReportLine(ExpenseReportLine: Record "Expense Report Line"; ExpenseRuleHeader: Record "Expense Rule Header")
    var
        ExpenseRuleCondition: Record "Expense Rule Condition";
        ExpenseReportRuleViolation: Record "Expense Report Rule Violation";
        CurrencyExchangeRate: Record "Currency Exchange Rate";
        Currency: Record Currency;
        Amount: Decimal;
        AmountLCY: Decimal;
        CurrencyFactor: Decimal;
    begin
        if IsJustifiedCardAmount(ExpenseReportLine."Credit Card Feed No.", ExpenseReportLine.Justification) then
            exit;
        Amount := ExpenseReportLine.Amount - ExpenseReportLine."Non-Refundable Amount";
        AmountLCY := ExpenseReportLine."Amount (LCY)" - ExpenseReportLine."Non-Refundable Amount (LCY)";
        if ExpenseReportLine."Expense Currency Code" <> ExpenseRuleHeader."Currency Code" then
            if ExpenseRuleHeader."Currency Code" <> '' then begin
                Currency.Get(ExpenseRuleHeader."Currency Code");

                CurrencyFactor := CurrencyExchangeRate.ExchangeRate(ExpenseReportLine."Expense Date", ExpenseRuleHeader."Currency Code");
                Amount :=
                    Round(
                        CurrencyExchangeRate.ExchangeAmtLCYToFCY(ExpenseReportLine."Expense Date", ExpenseRuleHeader."Currency Code", AmountLCY, CurrencyFactor),
                        Currency."Amount Rounding Precision");
            end else
                Amount := AmountLCY;

        ExpenseRuleCondition.SetRange("Expense Category Code", ExpenseRuleHeader."Expense Category Code");
        ExpenseRuleCondition.SetRange("Expense Location", ExpenseRuleHeader."Expense Location");
        ExpenseRuleCondition.SetRange("Effective Date", ExpenseRuleHeader."Effective Date");
        if ExpenseRuleCondition.FindSet() then
            repeat
                case ExpenseRuleCondition."Condition Type" of
                    ExpenseRuleCondition."Condition Type"::" ":
                        ;
                    ExpenseRuleCondition."Condition Type"::"Fix Amount":
                        if Amount <> ExpenseRuleCondition."Value" then
                            ExpenseReportRuleViolation.AddRuleViolation(ExpenseReportLine."Document No.", ExpenseReportLine."Line No.", StrSubstNo(FixAmountErr, ExpenseRuleCondition."Value"));
                    ExpenseRuleCondition."Condition Type"::"Min Amount":
                        if Amount < ExpenseRuleCondition."Value" then
                            ExpenseReportRuleViolation.AddRuleViolation(ExpenseReportLine."Document No.", ExpenseReportLine."Line No.", StrSubstNo(MinAmountErr, ExpenseRuleCondition."Value"));
                    ExpenseRuleCondition."Condition Type"::"Max Amount":
                        if Amount > ExpenseRuleCondition."Value" then
                            ExpenseReportRuleViolation.AddRuleViolation(ExpenseReportLine."Document No.", ExpenseReportLine."Line No.", StrSubstNo(MaxAmountErr, ExpenseRuleCondition."Value"));
                end;
            until ExpenseRuleCondition.Next() = 0;
    end;

    local procedure ValidateRuleFields(Expense: Record Expense; ExpenseRuleHeader: Record "Expense Rule Header")
    var
        ExpenseRuleViolation: Record "Expense Rule Violation";
    begin
        if Expense."Expense Detail Required" = Expense."Expense Detail Required"::"Per Diem" then
            if Expense."Currency Code" <> ExpenseRuleHeader."Currency Code" then
                ExpenseRuleViolation.AddRuleViolation(Expense."No.", StrSubstNo(CurrencyCodeErr, ExpenseRuleHeader."Currency Code"));
        if IsMileageRule(Expense."Expense Detail Required") then
            if ExpenseAgentSetup."Default Mileage UOM" <> Expense."Unit of Measure Code" then
                ExpenseRuleViolation.AddRuleViolation(Expense."No.", StrSubstNo(UnitOfMeasureErr, ExpenseAgentSetup."Default Mileage UOM"));
    end;

    local procedure ValidateRuleFieldsForReportLine(ExpenseReportLine: Record "Expense Report Line"; ExpenseRuleHeader: Record "Expense Rule Header")
    var
        ExpenseReportRuleViolation: Record "Expense Report Rule Violation";
    begin
        if ExpenseReportLine."Expense Detail Required" = ExpenseReportLine."Expense Detail Required"::"Per Diem" then
            if ExpenseReportLine."Expense Currency Code" <> ExpenseRuleHeader."Currency Code" then
                ExpenseReportRuleViolation.AddRuleViolation(ExpenseReportLine."Document No.", ExpenseReportLine."Line No.", StrSubstNo(CurrencyCodeErr, ExpenseRuleHeader."Currency Code"));
        if IsMileageRule(ExpenseReportLine."Expense Detail Required") then
            if ExpenseReportLine."Unit of Measure Code" <> ExpenseAgentSetup."Default Mileage UOM" then
                ExpenseReportRuleViolation.AddRuleViolation(ExpenseReportLine."Document No.", ExpenseReportLine."Line No.", StrSubstNo(UnitOfMeasureErr, ExpenseAgentSetup."Default Mileage UOM"));
    end;

    local procedure IsMileageRule(ExpenseDetailNeeded: Enum "Expense Detail Needed"): Boolean
    begin
        exit(ExpenseDetailNeeded = ExpenseDetailNeeded::Mileage);
    end;
}