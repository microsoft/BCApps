// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Test.ExpenseAgent;

using Microsoft.ExpenseAgent;
using Microsoft.Foundation.Attachment;
using System.Utilities;

// [FEATURE] [Expense Agent] [Corporate Card] [Report Lines]
// Card transactions become expense report lines before a receipt exists.
codeunit 148373 "EA Card Report Line Tests"
{
    Subtype = Test;
    TestType = IntegrationTest;
    TestPermissions = Disabled;
    RequiredTestIsolation = Codeunit;

    var
        Assert: Codeunit Assert;
        CorpCardTestLib: Codeunit EACorpCardTestLib;
        LibraryExpense: Codeunit "Library - Expense";
        CreateExpenseReport: Codeunit "Create Expense Report";
        ReceiptExpenseMatch: Codeunit "EA Receipt Expense Match";
        CardIdTok: Label 'CORPCARD-0001', Locked = true;
        MerchantNameTok: Label 'CONTOSO COFFEE', Locked = true;
        AttachmentMandatoryTok: Label 'Document Attachment is mandatory', Locked = true;
        MerchantMandatoryTok: Label 'Merchant Name is mandatory', Locked = true;
        JustificationRequiredTok: Label 'Justification is required', Locked = true;
        ReceiptNoMandatoryTok: Label 'Receipt No. is mandatory', Locked = true;
        RuleViolationPresentTok: Label 'There are one or more rule violations in this expense report.', Locked = true;
        DuplicateTok: Label 'already exists', Locked = true;
        MaxAmountTok: Label 'must not exceed', Locked = true;
        ReceiptFileNameTok: Label 'receipt.png', Locked = true;
        CannotDeleteFeedLinkedExpenseErr: Label 'You cannot delete expense %1 because it is linked to corporate card transaction %2.', Comment = '%1 = expense number, %2 = corporate card transaction entry number';
        NotCardLineErr: Label 'A no receipt declaration can only be created on expense report %1, line %2 when the line is linked to a corporate card transaction.', Comment = '%1 = Expense Report No., %2 = Line No.';
        OriginalReceiptExistsOnLineErr: Label 'Expense report %1, line %2 already has an original receipt.', Comment = '%1 = Expense Report No., %2 = Line No.';
        NoReceiptNotAllowedErr: Label 'Lost receipt declarations are not allowed by the current expense policy.';
        LostReceiptReasonTok: Label 'Receipt was lost', Locked = true;
        NoReceiptDeclarationNotCurrentErr: Label 'The no receipt declaration for expense %1 is missing or no longer current.', Comment = '%1 = Expense No.';
        OnePixelPngBase64Tok: Label 'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAAC0lEQVR4nGNgAAIAAAUAAen63NgAAAAASUVORK5CYII=', Locked = true;

    // ---------------------------------------------------------------------------------------------
    // Without the Expense Agent, card expenses follow the standard BC flow: release with the existing rules, then add
    // to a report. Adding a card expense without a category is only possible through the Expense Agent action, which
    // the API tests cover.
    // ---------------------------------------------------------------------------------------------

    [Test]
    procedure CardExpenseWithoutCategoryStillCannotBeReleasedInBC()
    var
        Expense: Record Expense;
        ReleaseExpenseDocument: Codeunit "Release Expense Document";
    begin
        // [SCENARIO] Regression: Releasing a card expense through the standard release keeps the existing rules, so a
        // category is required.
        Initialize();

        // [GIVEN] An open card expense without a category.
        CreateCardExpense(Expense, CardIdTok);
        ClearCategory(Expense);

        // [WHEN] The expense is released.
        asserterror ReleaseExpenseDocument.PerformManualCheckAndRelease(Expense);

        // [THEN] The category is required.
        Assert.ExpectedError(Expense.FieldCaption("Expense Category"));
    end;

    [Test]
    procedure OpenCardExpenseStillMustBeReleasedBeforeAddingToReport()
    var
        Expense: Record Expense;
        ExpenseReportHeader: Record "Expense Report Header";
    begin
        // [SCENARIO] Regression: Adding to a report still requires a released expense, also for card expenses.
        Initialize();

        // [GIVEN] An open card expense.
        CreateCardExpense(Expense, CardIdTok);
        CreateReportForExpense(ExpenseReportHeader, Expense);

        // [WHEN] The expense is added to a report.
        asserterror CreateExpenseReport.AddSingleExpenseToExpenseReport(Expense, ExpenseReportHeader);

        // [THEN] The expense must be released.
        Assert.ExpectedError(Expense.FieldCaption(Status));
    end;

    // ---------------------------------------------------------------------------------------------
    // A category change on a card line keeps the card values
    // ---------------------------------------------------------------------------------------------

    [Test]
    procedure CategoryChangeOnCardLineKeepsCardValues()
    var
        Expense: Record Expense;
        ExpenseReportLine: Record "Expense Report Line";
        EmployeePaidCategory: Record "Expense Category";
        PaymentMethodCode: Code[10];
    begin
        // [SCENARIO] Changing the category on a card line keeps the amount, currency, reimbursement type and payment method.
        Initialize();

        // [GIVEN] A card line of 20 and an employee-paid category.
        CreateCardLine(Expense, ExpenseReportLine, CardIdTok);
        PaymentMethodCode := ExpenseReportLine."Payment Method Code";
        LibraryExpense.CreateExpenseCategory(
            EmployeePaidCategory, EmployeePaidCategory."Reimbursement Type"::"Employee Paid", EmployeePaidCategory."Expense Detail Required"::" ");

        // [WHEN] The line category is changed to the employee-paid category.
        ExpenseReportLine.Validate("Expense Category", EmployeePaidCategory.Code);
        ExpenseReportLine.Modify(true);

        // [THEN] The category is saved and the card values are kept.
        ExpenseReportLine.Get(ExpenseReportLine."Document No.", ExpenseReportLine."Line No.");
        ExpenseReportLine.TestField("Expense Category", EmployeePaidCategory.Code);
        ExpenseReportLine.TestField(Amount, Expense.Amount);
        ExpenseReportLine.TestField("Expense Currency Code", Expense."Currency Code");
        ExpenseReportLine.TestField("Reimbursement Type", ExpenseReportLine."Reimbursement Type"::"Credit Card");
        ExpenseReportLine.TestField("Payment Method Code", PaymentMethodCode);
    end;

    [Test]
    procedure ClearingCategoryOnCardLineKeepsAmount()
    var
        Expense: Record Expense;
        ExpenseReportLine: Record "Expense Report Line";
    begin
        // [SCENARIO] Clearing the category on a card line keeps the card amount and currency.
        Initialize();

        // [GIVEN] A card line of 20.
        CreateCardLine(Expense, ExpenseReportLine, CardIdTok);

        // [WHEN] The line category is cleared.
        ExpenseReportLine.Validate("Expense Category", '');
        ExpenseReportLine.Modify(true);

        // [THEN] The amount and currency are kept.
        ExpenseReportLine.Get(ExpenseReportLine."Document No.", ExpenseReportLine."Line No.");
        ExpenseReportLine.TestField(Amount, Expense.Amount);
        ExpenseReportLine.TestField("Expense Currency Code", Expense."Currency Code");
    end;

    [Test]
    procedure CategoryChangeOnManualLineStillResetsAmount()
    var
        CorpCard: Record "EA Corp Card";
        ExpenseCategory: Record "Expense Category";
        OtherCategory: Record "Expense Category";
        ExpenseReportHeader: Record "Expense Report Header";
        ExpenseReportLine: Record "Expense Report Line";
    begin
        // [SCENARIO] Regression: A category change on a line that is not linked to a card transaction still resets the amount.
        Initialize();

        // [GIVEN] A standalone line of 20 without a card transaction.
        CorpCard.Get(CardIdTok);
        LibraryExpense.CreateExpenseCategory(ExpenseCategory, ExpenseCategory."Reimbursement Type"::"Employee Paid", ExpenseCategory."Expense Detail Required"::" ");
        LibraryExpense.CreateExpenseCategory(OtherCategory, OtherCategory."Reimbursement Type"::"Employee Paid", OtherCategory."Expense Detail Required"::" ");
        LibraryExpense.CreateExpenseReport(ExpenseReportHeader, CorpCard."Expense User No.", '', '');
        LibraryExpense.CreateExpenseReportLine(
            ExpenseReportLine, ExpenseReportHeader, CorpCard."Expense User No.", ExpenseCategory.Code, '', true, '', 20);

        // [WHEN] The line category is changed.
        ExpenseReportLine.Validate("Expense Category", OtherCategory.Code);
        ExpenseReportLine.Modify(true);

        // [THEN] The amount is reset as today.
        ExpenseReportLine.Get(ExpenseReportLine."Document No.", ExpenseReportLine."Line No.");
        ExpenseReportLine.TestField(Amount, 0);
    end;

    // ---------------------------------------------------------------------------------------------
    // "Receipt not needed" is recalculated on lines
    // ---------------------------------------------------------------------------------------------

    [Test]
    procedure LineCategoryUnderNoReceiptLimitSetsReceiptNotNeeded()
    var
        Expense: Record Expense;
        ExpenseReportLine: Record "Expense Report Line";
        ExpenseCategory: Record "Expense Category";
    begin
        // [SCENARIO] Setting a category whose no-receipt limit is above the line amount marks the line as not needing a receipt.
        Initialize();
        SetAllowNoReceipt(true);

        // [GIVEN] A card line of 20 and a card category with a no-receipt limit of 100.
        CreateCardLine(Expense, ExpenseReportLine, CardIdTok);
        CreateCardCategory(ExpenseCategory, 100);

        // [WHEN] The line category is changed to that category.
        ExpenseReportLine.Validate("Expense Category", ExpenseCategory.Code);
        ExpenseReportLine.Modify(true);

        // [THEN] The line does not need a receipt.
        ExpenseReportLine.Get(ExpenseReportLine."Document No.", ExpenseReportLine."Line No.");
        ExpenseReportLine.TestField("No Receipt Type", ExpenseReportLine."No Receipt Type"::"Receipt not needed");
    end;

    [Test]
    procedure LineCategoryAboveNoReceiptLimitClearsReceiptNotNeeded()
    var
        Expense: Record Expense;
        ExpenseReportLine: Record "Expense Report Line";
        ExpenseCategory: Record "Expense Category";
    begin
        // [SCENARIO] Changing to a category whose limit is below the line amount requires a receipt again.
        Initialize();
        SetAllowNoReceipt(true);

        // [GIVEN] A card line of 20 that does not need a receipt and a card category with a no-receipt limit of 10.
        CreateCardLine(Expense, ExpenseReportLine, CardIdTok);
        ExpenseReportLine."No Receipt Type" := ExpenseReportLine."No Receipt Type"::"Receipt not needed";
        ExpenseReportLine.Modify();
        CreateCardCategory(ExpenseCategory, 10);

        // [WHEN] The line category is changed to that category.
        ExpenseReportLine.Validate("Expense Category", ExpenseCategory.Code);
        ExpenseReportLine.Modify(true);

        // [THEN] The line needs a receipt.
        ExpenseReportLine.Get(ExpenseReportLine."Document No.", ExpenseReportLine."Line No.");
        ExpenseReportLine.TestField("No Receipt Type", ExpenseReportLine."No Receipt Type"::" ");
    end;

    [Test]
    procedure LineNeverGetsReceiptNotNeededWhenNoReceiptIsNotAllowed()
    var
        Expense: Record Expense;
        ExpenseReportLine: Record "Expense Report Line";
        ExpenseCategory: Record "Expense Category";
    begin
        // [SCENARIO] Without Allow No Receipt, a category limit never removes the receipt requirement.
        Initialize();
        SetAllowNoReceipt(false);

        // [GIVEN] A card line of 20 and a card category with a no-receipt limit of 100.
        CreateCardLine(Expense, ExpenseReportLine, CardIdTok);
        CreateCardCategory(ExpenseCategory, 100);

        // [WHEN] The line category is changed to that category.
        ExpenseReportLine.Validate("Expense Category", ExpenseCategory.Code);
        ExpenseReportLine.Modify(true);

        // [THEN] The line still needs a receipt.
        ExpenseReportLine.Get(ExpenseReportLine."Document No.", ExpenseReportLine."Line No.");
        ExpenseReportLine.TestField("No Receipt Type", ExpenseReportLine."No Receipt Type"::" ");
    end;

    [Test]
    procedure LostReceiptOnLineIsKeptAboveNoReceiptLimit()
    var
        Expense: Record Expense;
        ExpenseReportLine: Record "Expense Report Line";
        ExpenseCategory: Record "Expense Category";
    begin
        // [SCENARIO] Like on the expense, a lost receipt declaration is kept when the category limit is below the amount.
        Initialize();
        SetAllowNoReceipt(true);

        // [GIVEN] A card line of 20 declared as lost receipt and a card category with a no-receipt limit of 10.
        CreateCardLine(Expense, ExpenseReportLine, CardIdTok);
        ExpenseReportLine."No Receipt Type" := ExpenseReportLine."No Receipt Type"::"Lost Receipt";
        ExpenseReportLine.Modify();
        CreateCardCategory(ExpenseCategory, 10);

        // [WHEN] The line category is changed to that category.
        ExpenseReportLine.Validate("Expense Category", ExpenseCategory.Code);
        ExpenseReportLine.Modify(true);

        // [THEN] The lost receipt declaration is kept.
        ExpenseReportLine.Get(ExpenseReportLine."Document No.", ExpenseReportLine."Line No.");
        ExpenseReportLine.TestField("No Receipt Type", ExpenseReportLine."No Receipt Type"::"Lost Receipt");
    end;

    // ---------------------------------------------------------------------------------------------
    // A card line's receipt can be declared lost on the line only
    // ---------------------------------------------------------------------------------------------

    [Test]
    procedure CardLineReceiptIsDeclaredLostWithoutChangingExpense()
    var
        Expense: Record Expense;
        ExpenseReportLine: Record "Expense Report Line";
        DocumentAttachment: Record "Document Attachment";
        NoReceiptDeclarationMgt: Codeunit "No Receipt Declaration Mgt.";
    begin
        // [SCENARIO] Declaring the receipt of a card line lost gives the line a declaration document and leaves the expense as is.
        Initialize();

        // [GIVEN] A card line on an open report.
        // [WHEN] Its receipt is declared lost.
        CreateCardLineWithDeclaration(Expense, ExpenseReportLine);

        // [THEN] The line is a non-compliant lost receipt that points at its declaration document.
        ExpenseReportLine.TestField("No Receipt Type", ExpenseReportLine."No Receipt Type"::"Lost Receipt");
        ExpenseReportLine.TestField("No Receipt Reason", LostReceiptReasonTok);
        ExpenseReportLine.TestField("Compliance Status", ExpenseReportLine."Compliance Status"::"Non-Compliant");
        Assert.IsTrue(NoReceiptDeclarationMgt.HasDeclaration(ExpenseReportLine), 'The line must have a declaration document.');
        DocumentAttachment.GetBySystemId(ExpenseReportLine."No Receipt Declaration ID");
        DocumentAttachment.TestField("Table ID", Database::"Expense Report Line");
        DocumentAttachment.TestField("No.", ExpenseReportLine."Document No.");
        DocumentAttachment.TestField("Line No.", ExpenseReportLine."Line No.");
        ExpenseReportLine.TestField("Receipt Attached", false);

        // [THEN] The expense has no declaration.
        Expense.Get(Expense."No.");
        Expense.TestField("No Receipt Type", Expense."No Receipt Type"::" ");
        DocumentAttachment.Reset();
        DocumentAttachment.SetRange("Table ID", Database::Expense);
        DocumentAttachment.SetRange("No.", Expense."No.");
        Assert.RecordIsEmpty(DocumentAttachment);
    end;

    [Test]
    procedure ReportWithDeclaredCardLineCanBeReleased()
    var
        Expense: Record Expense;
        ExpenseReportLine: Record "Expense Report Line";
        ExpenseReportHeader: Record "Expense Report Header";
    begin
        // [SCENARIO] The line's own declaration satisfies the declaration check at report release.
        Initialize();
        LibraryExpense.UpdateUseRulesInAgentSetup(false);

        // [GIVEN] A card line with a description whose receipt is declared lost.
        CreateCardLineWithDeclaration(Expense, ExpenseReportLine);

        // [WHEN] The report is released.
        ExpenseReportHeader.Get(ExpenseReportLine."Document No.");
        Codeunit.Run(Codeunit::"Release Exp. Report Document", ExpenseReportHeader);

        // [THEN] The report is released.
        ExpenseReportHeader.Get(ExpenseReportHeader."No.");
        ExpenseReportHeader.TestField(Status, ExpenseReportHeader.Status::Released);
    end;

    [Test]
    procedure EditingDeclaredCardLineRemovesDeclaration()
    var
        Expense: Record Expense;
        ExpenseReportLine: Record "Expense Report Line";
        ExpenseReportHeader: Record "Expense Report Header";
        NoReceiptDeclarationMgt: Codeunit "No Receipt Declaration Mgt.";
    begin
        // [SCENARIO] Changing a value printed on a card line's declaration makes it outdated, so the report cannot be released
        // until the receipt is declared lost again.
        Initialize();
        LibraryExpense.UpdateUseRulesInAgentSetup(false);

        // [GIVEN] A card line whose receipt is declared lost.
        CreateCardLineWithDeclaration(Expense, ExpenseReportLine);

        // [WHEN] The line's description is changed.
        ExpenseReportLine.Validate(Description, 'Lunch with a client');
        ExpenseReportLine.Modify(true);

        // [THEN] The declaration document is removed, the line is still a lost receipt, and the report cannot be released.
        ExpenseReportLine.Get(ExpenseReportLine."Document No.", ExpenseReportLine."Line No.");
        ExpenseReportLine.TestField("No Receipt Type", ExpenseReportLine."No Receipt Type"::"Lost Receipt");
        Assert.IsTrue(IsNullGuid(ExpenseReportLine."No Receipt Declaration ID"), 'The line must not point at a declaration.');
        Assert.IsFalse(NoReceiptDeclarationMgt.HasDeclaration(ExpenseReportLine), 'The outdated declaration document must be deleted.');
        ExpenseReportHeader.Get(ExpenseReportLine."Document No.");
        asserterror Codeunit.Run(Codeunit::"Release Exp. Report Document", ExpenseReportHeader);
        Assert.ExpectedError(StrSubstNo(NoReceiptDeclarationNotCurrentErr, ExpenseReportLine."Expense No."));
    end;

    [Test]
    procedure FillingBlankMerchantOnDeclaredCardLineRemovesDeclaration()
    var
        Expense: Record Expense;
        ExpenseReportLine: Record "Expense Report Line";
        ExpenseReportHeader: Record "Expense Report Header";
        NoReceiptDeclarationMgt: Codeunit "No Receipt Declaration Mgt.";
    begin
        // [SCENARIO] Filling in a merchant that the card feed left blank changes a value printed on the line's declaration, so
        // the report cannot be released until the receipt is declared lost again.
        Initialize();
        LibraryExpense.UpdateUseRulesInAgentSetup(false);

        // [GIVEN] A card line without a merchant whose receipt is declared lost.
        SetAllowNoReceipt(true);
        CreateCardLine(Expense, ExpenseReportLine, CardIdTok);
        // Assigned directly: it simulates a transaction without a merchant, which the source-field check would not allow.
        ExpenseReportLine."Merchant Name" := '';
        ExpenseReportLine.Modify();
        ExpenseReportLine.Validate(Description, 'Coffee with a client');
        ExpenseReportLine.Modify(true);
        NoReceiptDeclarationMgt.CreateDeclaration(ExpenseReportLine, LostReceiptReasonTok, true);
        ExpenseReportLine.Get(ExpenseReportLine."Document No.", ExpenseReportLine."Line No.");

        // [WHEN] The merchant is filled in.
        ExpenseReportLine.Validate("Merchant Name", MerchantNameTok);
        ExpenseReportLine.Modify(true);

        // [THEN] The declaration document is removed, the line is still a lost receipt, and the report cannot be released.
        ExpenseReportLine.Get(ExpenseReportLine."Document No.", ExpenseReportLine."Line No.");
        ExpenseReportLine.TestField("No Receipt Type", ExpenseReportLine."No Receipt Type"::"Lost Receipt");
        Assert.IsTrue(IsNullGuid(ExpenseReportLine."No Receipt Declaration ID"), 'The line must not point at a declaration.');
        Assert.IsFalse(NoReceiptDeclarationMgt.HasDeclaration(ExpenseReportLine), 'The outdated declaration document must be deleted.');
        ExpenseReportHeader.Get(ExpenseReportLine."Document No.");
        asserterror Codeunit.Run(Codeunit::"Release Exp. Report Document", ExpenseReportHeader);
        Assert.ExpectedError(StrSubstNo(NoReceiptDeclarationNotCurrentErr, ExpenseReportLine."Expense No."));
    end;

    [Test]
    procedure CancellingCardLineDeclarationRecalculatesNoReceiptType()
    var
        Expense: Record Expense;
        ExpenseReportLine: Record "Expense Report Line";
        ExpenseCategory: Record "Expense Category";
        NoReceiptDeclarationMgt: Codeunit "No Receipt Declaration Mgt.";
    begin
        // [SCENARIO] Cancelling a line's declaration removes the document and the no receipt fields, then applies the
        // category's no-receipt limit again.
        Initialize();

        // [GIVEN] A declared card line of 20 whose category has a no-receipt limit of 100.
        CreateCardLineWithDeclaration(Expense, ExpenseReportLine);
        ExpenseCategory.Get(ExpenseReportLine."Expense Category");
        ExpenseCategory."Amount Limit for No Receipt" := 100;
        ExpenseCategory.Modify();

        // [WHEN] The declaration is cancelled.
        NoReceiptDeclarationMgt.CancelDeclaration(ExpenseReportLine);

        // [THEN] The line has no declaration and doesn't need a receipt.
        ExpenseReportLine.Get(ExpenseReportLine."Document No.", ExpenseReportLine."Line No.");
        ExpenseReportLine.TestField("No Receipt Type", ExpenseReportLine."No Receipt Type"::"Receipt not needed");
        ExpenseReportLine.TestField("No Receipt Reason", '');
        ExpenseReportLine.TestField("Compliance Status", ExpenseReportLine."Compliance Status"::"Not Evaluated");
        Assert.IsTrue(IsNullGuid(ExpenseReportLine."No Receipt Declaration ID"), 'The line must not point at a declaration.');
        Assert.IsFalse(NoReceiptDeclarationMgt.HasDeclaration(ExpenseReportLine), 'The declaration document must be deleted.');
    end;

    [Test]
    procedure DeclaredCardLineMovedUnderNoReceiptLimitKeepsDeclaration()
    var
        Expense: Record Expense;
        ExpenseReportLine: Record "Expense Report Line";
        ExpenseReportHeader: Record "Expense Report Header";
        ExpenseCategory: Record "Expense Category";
        NoReceiptDeclarationMgt: Codeunit "No Receipt Declaration Mgt.";
    begin
        // [SCENARIO] A declared card line keeps its declaration when a category change puts it under the no-receipt limit,
        // because the category is not printed on the declaration. Cancelling the declaration makes it Receipt not needed.
        Initialize();
        LibraryExpense.UpdateUseRulesInAgentSetup(false);

        // [GIVEN] A declared card line of 20 and a card category with a no-receipt limit of 100.
        CreateCardLineWithDeclaration(Expense, ExpenseReportLine);
        CreateCardCategory(ExpenseCategory, 100);

        // [WHEN] The line category is changed to that category.
        ExpenseReportLine.Validate("Expense Category", ExpenseCategory.Code);
        ExpenseReportLine.Modify(true);

        // [THEN] The line keeps its declaration.
        ExpenseReportLine.Get(ExpenseReportLine."Document No.", ExpenseReportLine."Line No.");
        ExpenseReportLine.TestField("No Receipt Type", ExpenseReportLine."No Receipt Type"::"Lost Receipt");
        ExpenseReportLine.TestField("No Receipt Reason", LostReceiptReasonTok);
        VerifyLineDeclarationIdIsOwnAttachment(ExpenseReportLine);
        Assert.IsTrue(NoReceiptDeclarationMgt.HasDeclaration(ExpenseReportLine), 'The declaration document must be kept.');

        // [THEN] The report can be released.
        ExpenseReportHeader.Get(ExpenseReportLine."Document No.");
        Codeunit.Run(Codeunit::"Release Exp. Report Document", ExpenseReportHeader);
        ExpenseReportHeader.Get(ExpenseReportHeader."No.");
        ExpenseReportHeader.TestField(Status, ExpenseReportHeader.Status::Released);
    end;

    [Test]
    procedure CardLineUnderNoReceiptLimitCanBeDeclaredLost()
    var
        ExpenseReportLine: Record "Expense Report Line";
        NoReceiptDeclarationMgt: Codeunit "No Receipt Declaration Mgt.";
    begin
        // [SCENARIO] The receipt of a card line that doesn't need one can still be declared lost.
        Initialize();
        SetAllowNoReceipt(true);
        LibraryExpense.UpdateUseRulesInAgentSetup(false);

        // [GIVEN] A card line of 20 in a category with a no-receipt limit of 100, so it doesn't need a receipt.
        CreateCardLineUnderNoReceiptLimit(ExpenseReportLine);

        // [WHEN] Its receipt is declared lost.
        NoReceiptDeclarationMgt.CreateDeclaration(ExpenseReportLine, LostReceiptReasonTok, true);

        // [THEN] The line is Lost Receipt with its own declaration.
        ExpenseReportLine.Get(ExpenseReportLine."Document No.", ExpenseReportLine."Line No.");
        ExpenseReportLine.TestField("No Receipt Type", ExpenseReportLine."No Receipt Type"::"Lost Receipt");
        VerifyLineDeclarationIdIsOwnAttachment(ExpenseReportLine);
    end;

    [Test]
    procedure CardLineUnderNoReceiptLimitCancelRestoresReceiptNotNeeded()
    var
        ExpenseReportLine: Record "Expense Report Line";
        NoReceiptDeclarationMgt: Codeunit "No Receipt Declaration Mgt.";
    begin
        // [SCENARIO] Cancelling a lost-receipt declaration on a card line under the no-receipt limit restores Receipt not needed.
        Initialize();
        SetAllowNoReceipt(true);
        LibraryExpense.UpdateUseRulesInAgentSetup(false);

        // [GIVEN] A card line of 20 in a category with a no-receipt limit of 100, whose receipt is declared lost.
        CreateCardLineUnderNoReceiptLimit(ExpenseReportLine);
        NoReceiptDeclarationMgt.CreateDeclaration(ExpenseReportLine, LostReceiptReasonTok, true);
        ExpenseReportLine.Get(ExpenseReportLine."Document No.", ExpenseReportLine."Line No.");

        // [WHEN] The declaration is cancelled.
        NoReceiptDeclarationMgt.CancelDeclaration(ExpenseReportLine);

        // [THEN] The line doesn't need a receipt and has no declaration.
        ExpenseReportLine.Get(ExpenseReportLine."Document No.", ExpenseReportLine."Line No.");
        ExpenseReportLine.TestField("No Receipt Type", ExpenseReportLine."No Receipt Type"::"Receipt not needed");
        Assert.IsTrue(IsNullGuid(ExpenseReportLine."No Receipt Declaration ID"), 'The line must not point at a declaration.');
        Assert.IsFalse(NoReceiptDeclarationMgt.HasDeclaration(ExpenseReportLine), 'The declaration document must be deleted.');
    end;

    [Test]
    procedure EditingDeclaredCardLineUnderNoReceiptLimitRestoresReceiptNotNeeded()
    var
        ExpenseReportLine: Record "Expense Report Line";
        NoReceiptDeclarationMgt: Codeunit "No Receipt Declaration Mgt.";
    begin
        // [SCENARIO] Editing a value printed on the declaration of a card line under the no-receipt limit removes it and restores Receipt not needed.
        Initialize();
        SetAllowNoReceipt(true);
        LibraryExpense.UpdateUseRulesInAgentSetup(false);

        // [GIVEN] A card line of 20 in a category with a no-receipt limit of 100, whose receipt is declared lost.
        CreateCardLineUnderNoReceiptLimit(ExpenseReportLine);
        NoReceiptDeclarationMgt.CreateDeclaration(ExpenseReportLine, LostReceiptReasonTok, true);
        ExpenseReportLine.Get(ExpenseReportLine."Document No.", ExpenseReportLine."Line No.");

        // [WHEN] The line's description is changed.
        ExpenseReportLine.Validate(Description, 'Lunch with a client');
        ExpenseReportLine.Modify(true);

        // [THEN] The line doesn't need a receipt and the outdated declaration is removed.
        ExpenseReportLine.Get(ExpenseReportLine."Document No.", ExpenseReportLine."Line No.");
        ExpenseReportLine.TestField("No Receipt Type", ExpenseReportLine."No Receipt Type"::"Receipt not needed");
        Assert.IsTrue(IsNullGuid(ExpenseReportLine."No Receipt Declaration ID"), 'The line must not point at a declaration.');
        Assert.IsFalse(NoReceiptDeclarationMgt.HasDeclaration(ExpenseReportLine), 'The outdated declaration document must be deleted.');
    end;

    local procedure CreateCardLineUnderNoReceiptLimit(var ExpenseReportLine: Record "Expense Report Line")
    var
        Expense: Record Expense;
        ExpenseCategory: Record "Expense Category";
    begin
        CreateCardLine(Expense, ExpenseReportLine, CardIdTok);
        CreateCardCategory(ExpenseCategory, 100);
        ExpenseReportLine.Validate("Expense Category", ExpenseCategory.Code);
        ExpenseReportLine.Validate(Description, 'Coffee with a client');
        ExpenseReportLine.Modify(true);
        ExpenseReportLine.TestField("No Receipt Type", ExpenseReportLine."No Receipt Type"::"Receipt not needed");
    end;

    [Test]
    procedure CardLineDeclarationCannotBeCancelledOnReleasedReport()
    var
        Expense: Record Expense;
        ExpenseReportLine: Record "Expense Report Line";
        ExpenseReportHeader: Record "Expense Report Header";
        NoReceiptDeclarationMgt: Codeunit "No Receipt Declaration Mgt.";
    begin
        // [SCENARIO] A line's declaration can only change while its report is open.
        Initialize();
        LibraryExpense.UpdateUseRulesInAgentSetup(false);

        // [GIVEN] A declared card line on a released report.
        CreateCardLineWithDeclaration(Expense, ExpenseReportLine);
        ExpenseReportHeader.Get(ExpenseReportLine."Document No.");
        Codeunit.Run(Codeunit::"Release Exp. Report Document", ExpenseReportHeader);

        // [WHEN] The declaration is cancelled.
        asserterror NoReceiptDeclarationMgt.CancelDeclaration(ExpenseReportLine);

        // [THEN] The report must be open.
        Assert.ExpectedTestFieldError(ExpenseReportHeader.FieldCaption(Status), Format(ExpenseReportHeader.Status::Open));
    end;

    [Test]
    procedure LineWithoutCardTransactionCannotBeDeclaredLost()
    var
        Expense: Record Expense;
        ExpenseReportLine: Record "Expense Report Line";
        NoReceiptDeclarationMgt: Codeunit "No Receipt Declaration Mgt.";
    begin
        // [SCENARIO] Only card lines get a declaration on the line; other lines are declared on their expense.
        Initialize();
        SetAllowNoReceipt(true);

        // [GIVEN] A line on an open report that is not linked to a card transaction.
        CreateCardLine(Expense, ExpenseReportLine, CardIdTok);
        ExpenseReportLine."Credit Card Feed No." := 0;
        ExpenseReportLine.Modify(false);

        // [WHEN] Its receipt is declared lost.
        asserterror NoReceiptDeclarationMgt.CreateDeclaration(ExpenseReportLine, LostReceiptReasonTok, true);

        // [THEN] An error says the line must be a card line.
        Assert.ExpectedError(StrSubstNo(NotCardLineErr, ExpenseReportLine."Document No.", ExpenseReportLine."Line No."));
    end;

    [Test]
    procedure CardLineWithReceiptCannotBeDeclaredLost()
    var
        Expense: Record Expense;
        ExpenseReportLine: Record "Expense Report Line";
        NoReceiptDeclarationMgt: Codeunit "No Receipt Declaration Mgt.";
        LineRecordRef: RecordRef;
    begin
        // [SCENARIO] A card line that has its receipt cannot be declared lost.
        Initialize();
        SetAllowNoReceipt(true);

        // [GIVEN] A card line on an open report with a receipt.
        CreateCardLine(Expense, ExpenseReportLine, CardIdTok);
        LineRecordRef.GetTable(ExpenseReportLine);
        AttachReceipt(LineRecordRef);

        // [WHEN] Its receipt is declared lost.
        asserterror NoReceiptDeclarationMgt.CreateDeclaration(ExpenseReportLine, LostReceiptReasonTok, true);

        // [THEN] An error says the line already has a receipt.
        Assert.ExpectedError(StrSubstNo(OriginalReceiptExistsOnLineErr, ExpenseReportLine."Document No.", ExpenseReportLine."Line No."));
    end;

    [Test]
    procedure CardLineCannotBeDeclaredLostWhenNoReceiptIsNotAllowed()
    var
        Expense: Record Expense;
        ExpenseReportLine: Record "Expense Report Line";
        NoReceiptDeclarationMgt: Codeunit "No Receipt Declaration Mgt.";
    begin
        // [SCENARIO] Like on the expense, the setup must allow no receipt declarations.
        Initialize();
        SetAllowNoReceipt(false);

        // [GIVEN] A card line on an open report.
        CreateCardLine(Expense, ExpenseReportLine, CardIdTok);

        // [WHEN] Its receipt is declared lost.
        asserterror NoReceiptDeclarationMgt.CreateDeclaration(ExpenseReportLine, LostReceiptReasonTok, true);

        // [THEN] An error says lost receipt declarations are not allowed.
        Assert.ExpectedError(NoReceiptNotAllowedErr);
    end;

    [Test]
    procedure DeclaredExpenseAddedToReportPointsLineAtItsOwnDeclaration()
    var
        Expense: Record Expense;
        ExpenseCategory: Record "Expense Category";
        ExpenseReportHeader: Record "Expense Report Header";
        ExpenseReportLine: Record "Expense Report Line";
        ReleaseExpenseDocument: Codeunit "Release Expense Document";
        NoReceiptDeclarationMgt: Codeunit "No Receipt Declaration Mgt.";
    begin
        // [SCENARIO] A line copied from a declared expense points at its own copy of the declaration, not at the expense's.
        Initialize();
        SetAllowNoReceipt(true);
        LibraryExpense.UpdateUseRulesInAgentSetup(false);

        // [GIVEN] A released card expense whose receipt is declared lost on the expense.
        CreateCardExpense(Expense, CardIdTok);
        CreateCardCategory(ExpenseCategory, 0);
        Expense.Validate("Expense Category", ExpenseCategory.Code);
        Expense.Validate(Description, 'Coffee with a client');
        Expense.Modify(true);
        NoReceiptDeclarationMgt.CreateDeclaration(Expense, LostReceiptReasonTok, true);
        Expense.Get(Expense."No.");
        ReleaseExpenseDocument.PerformManualCheckAndRelease(Expense);

        // [WHEN] The expense is added to a report.
        CreateReportForExpense(ExpenseReportHeader, Expense);
        ExpenseReportLine := CreateExpenseReport.AddSingleExpenseToExpenseReport(Expense, ExpenseReportHeader);

        // [THEN] The line's declaration ID is its own declaration attachment.
        Expense.Get(Expense."No.");
        Assert.AreNotEqual(Expense."No Receipt Declaration ID", ExpenseReportLine."No Receipt Declaration ID", 'The line must not point at the expense declaration.');
        VerifyLineDeclarationIdIsOwnAttachment(ExpenseReportLine);
    end;

    [Test]
    procedure DeclaredExpenseUnderNoReceiptLimitAddedToReportKeepsDeclaration()
    var
        Expense: Record Expense;
        ExpenseCategory: Record "Expense Category";
        ExpenseReportHeader: Record "Expense Report Header";
        ExpenseReportLine: Record "Expense Report Line";
        ReleaseExpenseDocument: Codeunit "Release Expense Document";
        NoReceiptDeclarationMgt: Codeunit "No Receipt Declaration Mgt.";
    begin
        // [SCENARIO] A card expense declared lost under the no-receipt limit keeps the declaration on its report line.
        Initialize();
        SetAllowNoReceipt(true);
        LibraryExpense.UpdateUseRulesInAgentSetup(false);

        // [GIVEN] A released card expense of 20 in a category with a no-receipt limit of 100, declared lost on the expense.
        CreateCardExpense(Expense, CardIdTok);
        CreateCardCategory(ExpenseCategory, 100);
        Expense.Validate("Expense Category", ExpenseCategory.Code);
        Expense.Validate(Description, 'Coffee with a client');
        Expense.Modify(true);
        NoReceiptDeclarationMgt.CreateDeclaration(Expense, LostReceiptReasonTok, true);
        Expense.Get(Expense."No.");
        Expense.TestField("No Receipt Type", Expense."No Receipt Type"::"Lost Receipt");
        ReleaseExpenseDocument.PerformManualCheckAndRelease(Expense);

        // [WHEN] The expense is added to a report.
        CreateReportForExpense(ExpenseReportHeader, Expense);
        ExpenseReportLine := CreateExpenseReport.AddSingleExpenseToExpenseReport(Expense, ExpenseReportHeader);

        // [THEN] The line is Lost Receipt with its own copy of the declaration.
        ExpenseReportLine.Get(ExpenseReportLine."Document No.", ExpenseReportLine."Line No.");
        ExpenseReportLine.TestField("No Receipt Type", ExpenseReportLine."No Receipt Type"::"Lost Receipt");
        ExpenseReportLine.TestField("No Receipt Reason", LostReceiptReasonTok);
        VerifyLineDeclarationIdIsOwnAttachment(ExpenseReportLine);
    end;

    [Test]
    procedure MovedDeclaredCardLinePointsAtItsOwnDeclaration()
    var
        Expense: Record Expense;
        ExpenseReportLine: Record "Expense Report Line";
        TargetExpenseReportHeader: Record "Expense Report Header";
    begin
        // [SCENARIO] Moving a declared card line to another report points it at the moved copy of its declaration.
        Initialize();

        // [GIVEN] A card line whose receipt is declared lost on the line, and a second open report.
        CreateCardLineWithDeclaration(Expense, ExpenseReportLine);
        CreateReportForExpense(TargetExpenseReportHeader, Expense);

        // [WHEN] The line is moved to the second report.
        ExpenseReportLine.MoveToExpenseReport(TargetExpenseReportHeader."No.");

        // [THEN] The moved line's declaration ID is its own declaration attachment.
        ExpenseReportLine.Get(ExpenseReportLine."Document No.", ExpenseReportLine."Line No.");
        ExpenseReportLine.TestField("Document No.", TargetExpenseReportHeader."No.");
        ExpenseReportLine.TestField("No Receipt Type", ExpenseReportLine."No Receipt Type"::"Lost Receipt");
        VerifyLineDeclarationIdIsOwnAttachment(ExpenseReportLine);
    end;

    [Test]
    procedure MovedDeclaredCardLineUnderNoReceiptLimitKeepsDeclaration()
    var
        Expense: Record Expense;
        ExpenseReportLine: Record "Expense Report Line";
        ExpenseCategory: Record "Expense Category";
        TargetExpenseReportHeader: Record "Expense Report Header";
        NoReceiptDeclarationMgt: Codeunit "No Receipt Declaration Mgt.";
    begin
        // [SCENARIO] Moving a card line declared lost under the no-receipt limit keeps the declaration on the moved line.
        Initialize();
        LibraryExpense.UpdateUseRulesInAgentSetup(false);

        // [GIVEN] A declared card line of 20 in a category with a no-receipt limit of 100, and a second open report.
        CreateCardLineWithDeclaration(Expense, ExpenseReportLine);
        CreateCardCategory(ExpenseCategory, 100);
        ExpenseReportLine.Validate("Expense Category", ExpenseCategory.Code);
        ExpenseReportLine.Modify(true);
        CreateReportForExpense(TargetExpenseReportHeader, Expense);

        // [WHEN] The line is moved to the second report.
        ExpenseReportLine.MoveToExpenseReport(TargetExpenseReportHeader."No.");

        // [THEN] The moved line is Lost Receipt with its own declaration.
        ExpenseReportLine.Get(ExpenseReportLine."Document No.", ExpenseReportLine."Line No.");
        ExpenseReportLine.TestField("Document No.", TargetExpenseReportHeader."No.");
        ExpenseReportLine.TestField("No Receipt Type", ExpenseReportLine."No Receipt Type"::"Lost Receipt");
        VerifyLineDeclarationIdIsOwnAttachment(ExpenseReportLine);
        Assert.IsTrue(NoReceiptDeclarationMgt.HasDeclaration(ExpenseReportLine), 'The moved declaration document must be kept.');
    end;

    // ---------------------------------------------------------------------------------------------
    // Receipt matching finds card lines on open reports
    // ---------------------------------------------------------------------------------------------

    [Test]
    procedure ReceiptMatchesCardExpenseOnOpenReport()
    var
        Expense: Record Expense;
        ExpenseReportLine: Record "Expense Report Line";
    begin
        // [SCENARIO] A receipt uploaded through the general flow finds the card expense that is already on an open report.
        Initialize();

        // [GIVEN] A card line of 20 without a receipt on an open report.
        CreateCardLine(Expense, ExpenseReportLine, CardIdTok);

        // [WHEN] A receipt of 20 from the same merchant is matched.
        // [THEN] The card expense is returned, so no duplicate expense is created.
        Assert.AreEqual(Expense.SystemId, FindMatch(Expense, WorkDate(), 20), 'A card expense on an open report must match the receipt.');
    end;

    [Test]
    procedure ReceiptMatchesReleasedCardExpenseOffReport()
    var
        Expense: Record Expense;
        ExpenseCategory: Record "Expense Category";
        ReleaseExpenseDocument: Codeunit "Release Expense Document";
    begin
        // [SCENARIO] A card expense can match a receipt after release, before it is added to any report.
        Initialize();

        // [GIVEN] A card expense released through the standard flow, without adding or removing a report line.
        CreateCardExpense(Expense, CardIdTok);
        CreateCardCategory(ExpenseCategory, 0);
        Expense.Validate("Expense Category", ExpenseCategory.Code);
        Expense.Modify(true);
        ReleaseExpenseDocument.PerformManualCheckAndRelease(Expense);
        Expense.Get(Expense."No.");
        Expense.TestField(Status, Expense.Status::Released);
        Expense.TestField("Expense Report No.", '');
        Expense.TestField("Receipt Attached", false);

        // [WHEN] A receipt with the same amount, date and merchant is matched.
        // [THEN] The matcher returns the released expense itself.
        Assert.AreEqual(Expense.SystemId, FindMatch(Expense, WorkDate(), 20), 'The receipt must match the released off-report expense.');
    end;

    [Test]
    procedure ReceiptMatchesReleasedCardExpenseRemovedFromReport()
    var
        Expense: Record Expense;
        ExpenseReportLine: Record "Expense Report Line";
    begin
        // [SCENARIO] After "Remove from report" the card expense is released and waits for a report. A receipt uploaded
        // through the general flow still finds it, so no duplicate expense is created.
        Initialize();

        // [GIVEN] A card line of 20 without a receipt that was removed from its report.
        CreateCardLine(Expense, ExpenseReportLine, CardIdTok);
        ExpenseReportLine.Delete(true);
        Expense.Get(Expense."No.");
        Expense.TestField(Status, Expense.Status::Released);

        // [WHEN] A receipt of 20 from the same merchant is matched.
        // [THEN] The released card expense is returned.
        Assert.AreEqual(Expense.SystemId, FindMatch(Expense, WorkDate(), 20), 'A released card expense that waits for a report must match the receipt.');
    end;

    [Test]
    procedure ReceiptDoesNotMatchCardExpenseOnReleasedReport()
    var
        Expense: Record Expense;
        ExpenseReportHeader: Record "Expense Report Header";
        ExpenseReportLine: Record "Expense Report Line";
    begin
        // [SCENARIO] Card expenses on a report that is no longer open are not candidates.
        Initialize();

        // [GIVEN] A card line of 20 on a released report.
        CreateCardLine(Expense, ExpenseReportLine, CardIdTok);
        ExpenseReportHeader.Get(ExpenseReportLine."Document No.");
        ExpenseReportHeader.Status := ExpenseReportHeader.Status::Released;
        ExpenseReportHeader.Modify();

        // [WHEN] A receipt of 20 is matched.
        // [THEN] No expense is returned.
        Assert.IsTrue(IsNullGuid(FindMatch(Expense, WorkDate(), 20)), 'A card expense on a released report must not match.');
    end;

    [Test]
    procedure ReceiptDoesNotMatchCardLineThatHasReceipt()
    var
        Expense: Record Expense;
        ExpenseReportLine: Record "Expense Report Line";
    begin
        // [SCENARIO] A card line that already has a receipt is not a candidate.
        Initialize();

        // [GIVEN] A card line of 20 with a receipt on an open report.
        CreateCardLine(Expense, ExpenseReportLine, CardIdTok);
        ExpenseReportLine."Receipt Attached" := true;
        ExpenseReportLine.Modify();

        // [WHEN] A receipt of 20 is matched.
        // [THEN] No expense is returned.
        Assert.IsTrue(IsNullGuid(FindMatch(Expense, WorkDate(), 20)), 'A card line with a receipt must not match.');
    end;

    [Test]
    procedure CheckReturnsCardExpenseOnOpenReport()
    var
        Expense: Record Expense;
        ExpenseReportLine: Record "Expense Report Line";
        ExpenseUser: Record "Expense User";
    begin
        // [SCENARIO] Checking a receipt against a card expense that is on an open report returns the expense.
        Initialize();

        // [GIVEN] A card line of 20 without a receipt on an open report.
        CreateCardLine(Expense, ExpenseReportLine, CardIdTok);
        ExpenseUser.Get(Expense."Expense User No.");

        // [WHEN] A receipt of 20 is checked against the expense.
        // [THEN] The expense is returned.
        Assert.AreEqual(
            Expense.SystemId,
            ReceiptExpenseMatch.CheckMatchingExpense(ExpenseUser.SystemId, Expense.SystemId, WorkDate(), 20, '', ''),
            'The receipt must fit the card expense on the open report.');
    end;

    // ---------------------------------------------------------------------------------------------
    // Removing a card line keeps the expense released and waiting for a report; card expenses cannot be deleted
    // ---------------------------------------------------------------------------------------------

    [Test]
    procedure DeletingCardLineKeepsExpenseReleasedAndLinked()
    var
        Expense: Record Expense;
        ExpenseReportLine: Record "Expense Report Line";
        CorpCardTrans: Record "EA Corp Card Trans";
        FeedNo: BigInteger;
    begin
        // [SCENARIO] "Remove from report" deletes the card line; the expense is released again, waits for a report and stays linked.
        Initialize();

        // [GIVEN] A card line on an open report.
        CreateCardLine(Expense, ExpenseReportLine, CardIdTok);
        FeedNo := Expense."Credit Card Feed No.";

        // [WHEN] The line is deleted.
        ExpenseReportLine.Delete(true);

        // [THEN] The expense is released, off the report and still linked to its transaction.
        Expense.Get(Expense."No.");
        Expense.TestField(Status, Expense.Status::Released);
        Expense.TestField("Expense Report No.", '');
        Expense.TestField("Credit Card Feed No.", FeedNo);
        CorpCardTrans.Get(FeedNo);
        CorpCardTrans.TestField("Expense No.", Expense."No.");
    end;

    [Test]
    procedure CardLinkedExpenseCannotBeDeleted()
    var
        Expense: Record Expense;
    begin
        // [SCENARIO] A card expense cannot be deleted, so its transaction never points to a missing expense.
        Initialize();

        // [GIVEN] An open card expense that is not on a report.
        CreateCardExpense(Expense, CardIdTok);
        Commit();

        // [WHEN] The expense is deleted.
        asserterror Expense.Delete(true);

        // [THEN] The delete is blocked and the expense still exists.
        Assert.ExpectedError(StrSubstNo(CannotDeleteFeedLinkedExpenseErr, Expense."No.", Expense."Credit Card Feed No."));
        Assert.IsTrue(Expense.Get(Expense."No."), 'The card expense must not be deleted.');
    end;

    [Test]
    procedure RemovedCardExpenseCanBeAddedToReportAgain()
    var
        Expense: Record Expense;
        ExpenseReportHeader: Record "Expense Report Header";
        ExpenseReportLine: Record "Expense Report Line";
    begin
        // [SCENARIO] After "Remove from report" the released card expense can be added to a report again.
        Initialize();

        // [GIVEN] A card line that was removed from its report.
        CreateCardLine(Expense, ExpenseReportLine, CardIdTok);
        ExpenseReportLine.Delete(true);
        Expense.Get(Expense."No.");
        CreateReportForExpense(ExpenseReportHeader, Expense);

        // [WHEN] The expense is added to a report again.
        ExpenseReportLine := CreateExpenseReport.AddSingleExpenseToExpenseReport(Expense, ExpenseReportHeader);

        // [THEN] A new card line is created with the card values.
        VerifyCardLine(ExpenseReportLine, Expense);
    end;

    [Test]
    procedure DeletingReportWithCardLineKeepsExpenseReleasedAndLinked()
    var
        Expense: Record Expense;
        ExpenseReportHeader: Record "Expense Report Header";
        ExpenseReportLine: Record "Expense Report Line";
        CorpCardTrans: Record "EA Corp Card Trans";
        FeedNo: BigInteger;
    begin
        // [SCENARIO] Deleting a whole draft report keeps its card expenses released and waiting for a report,
        // so no card transaction points to a deleted expense.
        Initialize();

        // [GIVEN] A card line on an open report.
        CreateCardLine(Expense, ExpenseReportLine, CardIdTok);
        FeedNo := Expense."Credit Card Feed No.";

        // [WHEN] The report is deleted.
        ExpenseReportHeader.Get(ExpenseReportLine."Document No.");
        ExpenseReportHeader.Delete(true);

        // [THEN] The expense is released, off the report and still linked to its transaction.
        Assert.IsTrue(Expense.Get(Expense."No."), 'The card expense must not be deleted with its report.');
        Expense.TestField(Status, Expense.Status::Released);
        Expense.TestField("Expense Report No.", '');
        Expense.TestField("Credit Card Feed No.", FeedNo);
        CorpCardTrans.Get(FeedNo);
        CorpCardTrans.TestField("Expense No.", Expense."No.");
    end;

    // ---------------------------------------------------------------------------------------------
    // Moving a card line to another report keeps the card link and the receipt; the moved line can still be removed
    // ---------------------------------------------------------------------------------------------

    [Test]
    procedure MovingCardLineKeepsCardLinkAndReceipt()
    var
        Expense: Record Expense;
        ExpenseCategory: Record "Expense Category";
        SourceExpenseReportHeader: Record "Expense Report Header";
        TargetExpenseReportHeader: Record "Expense Report Header";
        ExpenseReportLine: Record "Expense Report Line";
        SourceLine: Record "Expense Report Line";
        CorpCardTrans: Record "EA Corp Card Trans";
        ExpenseReceipt: Record "Document Attachment";
        LineReceipt: Record "Document Attachment";
        ReleaseExpenseDocument: Codeunit "Release Expense Document";
        FeedNo: BigInteger;
    begin
        // [SCENARIO] Moving a card line with its expense and receipt to another open report keeps the card values, the
        // link to the transaction and the receipt. The move must not be treated as "Remove from report".
        Initialize();

        // [GIVEN] A card expense of 20 with a receipt, released and added to an open report, and a second open report.
        CreateCardExpense(Expense, CardIdTok);
        CreateCardCategory(ExpenseCategory, 0);
        Expense.Validate("Expense Category", ExpenseCategory.Code);
        Expense.Modify(true);
        AttachReceiptToExpense(Expense);
        ReleaseExpenseDocument.PerformManualCheckAndRelease(Expense);
        CreateReportForExpense(SourceExpenseReportHeader, Expense);
        ExpenseReportLine := CreateExpenseReport.AddSingleExpenseToExpenseReport(Expense, SourceExpenseReportHeader);
        CreateReportForExpense(TargetExpenseReportHeader, Expense);
        FeedNo := Expense."Credit Card Feed No.";

        // [WHEN] The line is moved to the second report.
        ExpenseReportLine.MoveToExpenseReport(TargetExpenseReportHeader."No.");

        // [THEN] The source report has no line left and the moved line keeps the card values and the transaction link.
        SourceLine.SetRange("Document No.", SourceExpenseReportHeader."No.");
        Assert.RecordIsEmpty(SourceLine);
        ExpenseReportLine.Get(ExpenseReportLine."Document No.", ExpenseReportLine."Line No.");
        ExpenseReportLine.TestField("Document No.", TargetExpenseReportHeader."No.");
        ExpenseReportLine.TestField("Credit Card Feed No.", FeedNo);
        ExpenseReportLine.TestField("Corporate Card Id", CardIdTok);
        ExpenseReportLine.TestField(Amount, 20);
        ExpenseReportLine.TestField("Receipt Attached", true);

        // [THEN] The expense is submitted on the target report and still linked to its transaction.
        Expense.Get(Expense."No.");
        Expense.TestField("Expense Report No.", TargetExpenseReportHeader."No.");
        Expense.TestField(Status, Expense.Status::Submitted);
        Expense.TestField("Credit Card Feed No.", FeedNo);
        CorpCardTrans.Get(FeedNo);
        CorpCardTrans.TestField("Expense No.", Expense."No.");

        // [THEN] The moved line has one receipt, and it refers to the expense's receipt.
        FindExpenseReceipt(Expense, ExpenseReceipt);
        FindLineReceipt(ExpenseReportLine, LineReceipt);
        Assert.AreEqual(1, LineReceipt.Count(), 'The moved line must have a single receipt.');
        Assert.AreEqual(Format(ExpenseReceipt."Document Reference ID"), Format(LineReceipt."Document Reference ID"), 'The moved line receipt must refer to the expense receipt.');
    end;

    [Test]
    procedure MovedCardLineCanBeRemovedFromReport()
    var
        Expense: Record Expense;
        TargetExpenseReportHeader: Record "Expense Report Header";
        ExpenseReportLine: Record "Expense Report Line";
        CorpCardTrans: Record "EA Corp Card Trans";
        FeedNo: BigInteger;
    begin
        // [SCENARIO] A card line that was moved to another report can still be removed from that report; the expense is
        // released again, waits for a report and stays linked to its transaction.
        Initialize();

        // [GIVEN] A card line that was moved to a second open report.
        CreateCardLine(Expense, ExpenseReportLine, CardIdTok);
        CreateReportForExpense(TargetExpenseReportHeader, Expense);
        ExpenseReportLine.MoveToExpenseReport(TargetExpenseReportHeader."No.");
        FeedNo := Expense."Credit Card Feed No.";

        // [WHEN] The moved line is deleted.
        ExpenseReportLine.Get(ExpenseReportLine."Document No.", ExpenseReportLine."Line No.");
        ExpenseReportLine.Delete(true);

        // [THEN] The expense is released, off the report and still linked to its transaction.
        Expense.Get(Expense."No.");
        Expense.TestField(Status, Expense.Status::Released);
        Expense.TestField("Expense Report No.", '');
        Expense.TestField("Credit Card Feed No.", FeedNo);
        CorpCardTrans.Get(FeedNo);
        CorpCardTrans.TestField("Expense No.", Expense."No.");
    end;

    // ---------------------------------------------------------------------------------------------
    // Expense rules on card lines (Use Rules on, credit card feed on)
    // Kept as is: attachment enforcement, merchant name mandatory, justification conditions, and duplicate
    // detection against non-card lines. Relaxed for card lines: duplicates between different card transactions, and amount
    // conditions the user cannot fix because the card amount is locked. Receipt-dependent rules wait for the receipt (148370).
    // ---------------------------------------------------------------------------------------------

    [Test]
    procedure CardLineWithoutReceiptGetsAttachmentViolation()
    var
        Expense: Record Expense;
        ExpenseReportLine: Record "Expense Report Line";
    begin
        // [SCENARIO] Rules kept: a card line without a receipt is flagged when its category requires an attachment.
        Initialize();
        LibraryExpense.UpdateUseRulesInAgentSetup(true);

        // [GIVEN] A card line whose category enforces attachments.
        CreateCardLine(Expense, ExpenseReportLine, CardIdTok);
        SetAttachmentEnforcement(ExpenseReportLine."Expense Category", Enum::"Expense Attachment Enforcement"::Error);

        // [WHEN] The line is validated against the rules.
        ValidateLineAgainstRules(ExpenseReportLine);

        // [THEN] The missing receipt is a rule violation.
        Assert.IsTrue(HasLineViolation(ExpenseReportLine, AttachmentMandatoryTok), 'A card line without a receipt must be flagged.');
    end;

    [Test]
    procedure CardLineNotNeedingReceiptHasNoAttachmentViolation()
    var
        Expense: Record Expense;
        ExpenseReportLine: Record "Expense Report Line";
    begin
        // [SCENARIO] Rules kept: "Receipt not needed" satisfies attachment enforcement on a card line.
        Initialize();
        LibraryExpense.UpdateUseRulesInAgentSetup(true);

        // [GIVEN] A card line that does not need a receipt, whose category enforces attachments.
        CreateCardLine(Expense, ExpenseReportLine, CardIdTok);
        SetAttachmentEnforcement(ExpenseReportLine."Expense Category", Enum::"Expense Attachment Enforcement"::Error);
        ExpenseReportLine."No Receipt Type" := ExpenseReportLine."No Receipt Type"::"Receipt not needed";
        ExpenseReportLine.Modify();

        // [WHEN] The line is validated against the rules.
        ValidateLineAgainstRules(ExpenseReportLine);

        // [THEN] There is no attachment violation.
        Assert.IsFalse(HasLineViolation(ExpenseReportLine, AttachmentMandatoryTok), 'A card line that does not need a receipt must not be flagged.');
    end;

    [Test]
    procedure CardLineSatisfiesMerchantNameMandatory()
    var
        Expense: Record Expense;
        ExpenseReportLine: Record "Expense Report Line";
        ExpenseAgentSetup: Record "Expense Agent Setup";
    begin
        // [SCENARIO] Rules kept: the merchant from the card transaction satisfies Merchant Name Mandatory.
        Initialize();
        LibraryExpense.UpdateUseRulesInAgentSetup(true);
        ExpenseAgentSetup.Get();
        ExpenseAgentSetup."Merchant Name Mandatory" := true;
        ExpenseAgentSetup.Modify();

        // [GIVEN] A card line with the transaction's merchant.
        CreateCardLine(Expense, ExpenseReportLine, CardIdTok);

        // [WHEN] The line is validated against the rules.
        ValidateLineAgainstRules(ExpenseReportLine);

        // [THEN] There is no merchant name violation.
        Assert.IsFalse(HasLineViolation(ExpenseReportLine, MerchantMandatoryTok), 'The card merchant must satisfy Merchant Name Mandatory.');
    end;

    [Test]
    procedure JustificationConditionAppliesToCardLine()
    var
        Expense: Record Expense;
        ExpenseReportLine: Record "Expense Report Line";
        ExpenseRuleHeader: Record "Expense Rule Header";
        ExpenseRuleCondition: Record "Expense Rule Condition";
    begin
        // [SCENARIO] Rules kept: a justification threshold applies to card lines, and the user can satisfy it.
        Initialize();
        LibraryExpense.UpdateUseRulesInAgentSetup(true);

        // [GIVEN] A card line of 20 that doesn't wait for its receipt, and a rule that needs a justification from 10.
        CreateCardLine(Expense, ExpenseReportLine, CardIdTok);
        ExpenseReportLine."No Receipt Type" := ExpenseReportLine."No Receipt Type"::"Receipt not needed";
        ExpenseReportLine.Modify();
        LibraryExpense.CreateExpenseRuleWithCondition(
            ExpenseRuleHeader, ExpenseRuleCondition, ExpenseReportLine."Expense Category", '', WorkDate() - 30,
            ExpenseRuleHeader."Justification Required"::"Against Conditions", '', '', ExpenseRuleCondition."Condition Type"::"At Least Justification Needed", 10);

        // [WHEN] The line is validated without and then with a justification.
        ValidateLineAgainstRules(ExpenseReportLine);
        Assert.IsTrue(HasLineViolation(ExpenseReportLine, JustificationRequiredTok), 'The card line must need a justification.');
        ExpenseReportLine.Justification := 'Client lunch';
        ExpenseReportLine.Modify();
        ValidateLineAgainstRules(ExpenseReportLine);

        // [THEN] The justification satisfies the rule.
        Assert.IsFalse(HasLineViolation(ExpenseReportLine, JustificationRequiredTok), 'The justification must satisfy the rule.');
    end;

    [Test]
    procedure CardLineAndManualLineWithSameValuesAreDuplicates()
    var
        Expense: Record Expense;
        ExpenseReportLine: Record "Expense Report Line";
        ManualLine: Record "Expense Report Line";
        ExpenseReportHeader: Record "Expense Report Header";
    begin
        // [SCENARIO] A manual line matching a card line with a receipt number is a duplicate.
        Initialize();
        LibraryExpense.UpdateUseRulesInAgentSetup(true);

        // [GIVEN] A card line and a manual line with the same receipt number, date, merchant and amount.
        CreateCardLine(Expense, ExpenseReportLine, CardIdTok);
        ExpenseReportLine."Expense Ext. Doc. No." := 'CARD-RECEIPT';
        ExpenseReportLine.Modify();
        ExpenseReportHeader.Get(ExpenseReportLine."Document No.");
        LibraryExpense.CreateExpenseReportLine(
            ManualLine, ExpenseReportHeader, Expense."Expense User No.", ExpenseReportLine."Expense Category", '', true, '', ExpenseReportLine.Amount);
        ManualLine."Expense Ext. Doc. No." := ExpenseReportLine."Expense Ext. Doc. No.";
        ManualLine."Merchant Name" := ExpenseReportLine."Merchant Name";
        ManualLine."Expense Date" := ExpenseReportLine."Expense Date";
        ManualLine.Modify();

        // [WHEN] The card line is validated against the rules.
        ValidateLineAgainstRules(ExpenseReportLine);

        // [THEN] It is flagged as a possible duplicate.
        Assert.IsTrue(HasLineViolation(ExpenseReportLine, DuplicateTok), 'A manual line with the same values must be a duplicate.');
    end;

    [Test]
    procedure CardLineAboveMaxAmountWithoutJustificationIsFlagged()
    var
        Expense: Record Expense;
        ExpenseReportLine: Record "Expense Report Line";
        ExpenseRuleHeader: Record "Expense Rule Header";
        ExpenseRuleCondition: Record "Expense Rule Condition";
    begin
        // [SCENARIO] Rules kept: a card line above the category's maximum amount cannot be released silently.
        Initialize();
        LibraryExpense.UpdateUseRulesInAgentSetup(true);

        // [GIVEN] A card line of 20 and a rule with a maximum amount of 10.
        CreateCardLine(Expense, ExpenseReportLine, CardIdTok);
        LibraryExpense.CreateExpenseRuleWithCondition(
            ExpenseRuleHeader, ExpenseRuleCondition, ExpenseReportLine."Expense Category", '', WorkDate() - 30,
            ExpenseRuleHeader."Justification Required"::" ", '', '', ExpenseRuleCondition."Condition Type"::"Max Amount", 10);
        SetLineDetailRequired(ExpenseReportLine, ExpenseReportLine."Expense Detail Required"::Itemize);

        // [WHEN] The line is validated against the rules without a justification.
        ValidateLineAgainstRules(ExpenseReportLine);

        // [THEN] The line has a maximum amount violation.
        Assert.IsTrue(HasLineViolation(ExpenseReportLine, MaxAmountTok), 'A card line above the maximum amount must be flagged.');
    end;

    [Test]
    procedure CardLinesFromDifferentTransactionsAreNotDuplicates()
    var
        Expense: Record Expense;
        OtherExpense: Record Expense;
        ExpenseReportLine: Record "Expense Report Line";
        OtherLine: Record "Expense Report Line";
    begin
        // [SCENARIO] Relaxed: two card transactions on the same day at the same merchant for the same amount (two coffees)
        // are two purchases. Each has its own transaction, so they are not duplicates.
        Initialize();
        LibraryExpense.UpdateUseRulesInAgentSetup(true);

        // [GIVEN] Two card lines from different transactions with the same date, merchant and amount.
        CreateCardLine(Expense, ExpenseReportLine, CardIdTok);
        CreateCardLine(OtherExpense, OtherLine, CardIdTok);
        Assert.AreNotEqual(Expense."Credit Card Feed No.", OtherExpense."Credit Card Feed No.", 'The lines must come from different transactions.');

        // [WHEN] The first line is validated against the rules.
        ValidateLineAgainstRules(ExpenseReportLine);

        // [THEN] It is not flagged as a duplicate.
        Assert.IsFalse(HasLineViolation(ExpenseReportLine, DuplicateTok), 'Different card transactions must not be duplicates.');
    end;

    [Test]
    procedure CardLineWaitingForReceiptSkipsJustificationButCannotBeReleasedWithoutReceipt()
    var
        Expense: Record Expense;
        ExpenseReportLine: Record "Expense Report Line";
        ExpenseReportHeader: Record "Expense Report Header";
        ExpenseRuleHeader: Record "Expense Rule Header";
        ExpenseRuleCondition: Record "Expense Rule Condition";
    begin
        // [SCENARIO] While a card line waits for its receipt, the justification waits too, but the missing receipt blocks
        // the report when the category enforces attachments.
        Initialize();
        LibraryExpense.UpdateUseRulesInAgentSetup(true);

        // [GIVEN] A card line of 20 waiting for its receipt, a category that enforces attachments, and a rule that needs a
        // justification from 10.
        CreateCardLine(Expense, ExpenseReportLine, CardIdTok);
        SetAttachmentEnforcement(ExpenseReportLine."Expense Category", Enum::"Expense Attachment Enforcement"::Error);
        LibraryExpense.CreateExpenseRuleWithCondition(
            ExpenseRuleHeader, ExpenseRuleCondition, ExpenseReportLine."Expense Category", '', WorkDate() - 30,
            ExpenseRuleHeader."Justification Required"::"Against Conditions", '', '', ExpenseRuleCondition."Condition Type"::"At Least Justification Needed", 10);

        // [WHEN] The line is validated against the rules.
        ValidateLineAgainstRules(ExpenseReportLine);

        // [THEN] Only the missing receipt is flagged, and the report cannot be released.
        Assert.IsTrue(HasLineViolation(ExpenseReportLine, AttachmentMandatoryTok), 'A waiting card line must report the missing receipt.');
        Assert.IsFalse(HasLineViolation(ExpenseReportLine, JustificationRequiredTok), 'A waiting card line must not need a justification yet.');
        ExpenseReportHeader.Get(ExpenseReportLine."Document No.");
        asserterror Codeunit.Run(Codeunit::"Release Exp. Report Document", ExpenseReportHeader);
        Assert.ExpectedError(RuleViolationPresentTok);
    end;

    [Test]
    procedure CardLineSetToReceiptNotNeededByCategoryGetsAllRules()
    var
        Expense: Record Expense;
        ExpenseReportLine: Record "Expense Report Line";
        ExpenseCategory: Record "Expense Category";
        ExpenseAgentSetup: Record "Expense Agent Setup";
    begin
        // [SCENARIO] When the category's no-receipt limit marks a card line as not needing a receipt, the line no longer waits
        // for one, so all rules apply, excluding Receipt No. Mandatory.
        Initialize();
        LibraryExpense.UpdateUseRulesInAgentSetup(true);
        SetAllowNoReceipt(true);
        ExpenseAgentSetup.Get();
        ExpenseAgentSetup."Receipt No. Mandatory" := true;
        ExpenseAgentSetup.Modify();

        // [GIVEN] A card line of 20 without a receipt number and a card category with a no-receipt limit of 100.
        CreateCardLine(Expense, ExpenseReportLine, CardIdTok);
        CreateCardCategory(ExpenseCategory, 100);

        // [WHEN] The line category is changed to that category, and the line is validated against the rules.
        ExpenseReportLine.Validate("Expense Category", ExpenseCategory.Code);
        ExpenseReportLine.Modify(true);
        ValidateLineAgainstRules(ExpenseReportLine);

        // [THEN] The line doesn't need a receipt, and the receipt number is required.
        ExpenseReportLine.TestField("No Receipt Type", ExpenseReportLine."No Receipt Type"::"Receipt not needed");
        Assert.IsFalse(HasLineViolation(ExpenseReportLine, ReceiptNoMandatoryTok), 'A card line that doesn''t need a receipt must require a receipt number.');
    end;

    [Test]
    procedure CardLineAboveMaxAmountIsAcceptedWithJustification()
    var
        Expense: Record Expense;
        ExpenseReportLine: Record "Expense Report Line";
        ExpenseRuleHeader: Record "Expense Rule Header";
        ExpenseRuleCondition: Record "Expense Rule Condition";
    begin
        // [SCENARIO] Relaxed: the card amount is locked, so an amount condition cannot be fixed by the user. On a card line it
        // asks for a justification instead of blocking the report.
        Initialize();
        LibraryExpense.UpdateUseRulesInAgentSetup(true);

        // [GIVEN] A card line of 20 with a justification and a rule with a maximum amount of 10.
        CreateCardLine(Expense, ExpenseReportLine, CardIdTok);
        LibraryExpense.CreateExpenseRuleWithCondition(
            ExpenseRuleHeader, ExpenseRuleCondition, ExpenseReportLine."Expense Category", '', WorkDate() - 30,
            ExpenseRuleHeader."Justification Required"::" ", '', '', ExpenseRuleCondition."Condition Type"::"Max Amount", 10);
        SetLineDetailRequired(ExpenseReportLine, ExpenseReportLine."Expense Detail Required"::Itemize);
        ExpenseReportLine.Justification := 'Team dinner approved by manager';
        ExpenseReportLine.Modify();

        // [WHEN] The line is validated against the rules.
        ValidateLineAgainstRules(ExpenseReportLine);

        // [THEN] The line has no maximum amount violation.
        Assert.IsFalse(HasLineViolation(ExpenseReportLine, MaxAmountTok), 'A justified card line above the maximum amount must not be blocked.');
    end;

    [Test]
    procedure BlankReceiptManualLineIsDuplicateOfCardLineButCardLineIsNotChecked()
    var
        Expense: Record Expense;
        ExpenseReportLine: Record "Expense Report Line";
        ManualLine: Record "Expense Report Line";
        ExpenseReportHeader: Record "Expense Report Header";
    begin
        // [SCENARIO 660523] A blank receipt number skips duplicate detection only for lines from a card transaction.
        Initialize();
        LibraryExpense.UpdateUseRulesInAgentSetup(true);

        // [GIVEN] A card line and a manual line with blank receipt numbers and the same date, merchant and amount.
        CreateCardLine(Expense, ExpenseReportLine, CardIdTok);
        ExpenseReportLine."Expense Ext. Doc. No." := '';
        ExpenseReportLine.Modify();
        ExpenseReportHeader.Get(ExpenseReportLine."Document No.");
        LibraryExpense.CreateExpenseReportLine(
            ManualLine, ExpenseReportHeader, Expense."Expense User No.", ExpenseReportLine."Expense Category", '', true, '', ExpenseReportLine.Amount);
        ManualLine."Expense Ext. Doc. No." := '';
        ManualLine."Merchant Name" := ExpenseReportLine."Merchant Name";
        ManualLine."Expense Date" := ExpenseReportLine."Expense Date";
        ManualLine.Modify();

        // [WHEN] Both lines are validated against the rules.
        ValidateLineAgainstRules(ExpenseReportLine);
        ValidateLineAgainstRules(ManualLine);

        // [THEN] The card line is not flagged because its receipt number is blank.
        Assert.IsFalse(HasLineViolation(ExpenseReportLine, DuplicateTok), 'A card line with a blank receipt number must not be flagged as a duplicate.');

        // [THEN] The manual line is flagged as a possible duplicate.
        Assert.IsTrue(HasLineViolation(ManualLine, DuplicateTok), 'A manual line with a blank receipt number must still be checked for duplicates.');
    end;

    // ---------------------------------------------------------------------------------------------
    // Helpers
    // ---------------------------------------------------------------------------------------------

    local procedure Initialize()
    begin
        CorpCardTestLib.InitializeCorpCardData();
        LibraryExpense.SetupNumberSeriesInExpenseMgmt();
    end;

    local procedure CreateCardExpense(var Expense: Record Expense; CardId: Code[50])
    var
        CorpCard: Record "EA Corp Card";
        CorpCardTrans: Record "EA Corp Card Trans";
        ExpenseWriter: Codeunit "EA Corp Card Expense Writer";
        ExpenseNo: Code[20];
    begin
        CorpCard.Get(CardId);
        CorpCardTestLib.CreateTransaction(CorpCardTrans, CorpCard);
        ExpenseWriter.CreateDraftFromTrans(CorpCardTrans, ExpenseNo);
        CorpCardTrans.Modify(true);
        Expense.Get(ExpenseNo);
        Expense."Merchant Name" := MerchantNameTok;
        Expense.Modify();
    end;

    // Creates a card expense and adds it to an open report through the standard BC flow (category, release, add).
    local procedure CreateCardLine(var Expense: Record Expense; var ExpenseReportLine: Record "Expense Report Line"; CardId: Code[50])
    var
        ExpenseCategory: Record "Expense Category";
        ExpenseReportHeader: Record "Expense Report Header";
        ReleaseExpenseDocument: Codeunit "Release Expense Document";
    begin
        CreateCardExpense(Expense, CardId);
        CreateCardCategory(ExpenseCategory, 0);
        Expense.Validate("Expense Category", ExpenseCategory.Code);
        Expense.Modify(true);
        ReleaseExpenseDocument.PerformManualCheckAndRelease(Expense);
        CreateReportForExpense(ExpenseReportHeader, Expense);
        ExpenseReportLine := CreateExpenseReport.AddSingleExpenseToExpenseReport(Expense, ExpenseReportHeader);
        Expense.Get(Expense."No.");
    end;

    local procedure CreateCardCategory(var ExpenseCategory: Record "Expense Category"; NoReceiptLimit: Decimal)
    var
        ExpensePaymentMethod: Record "Expense Payment Method";
    begin
        LibraryExpense.FindExpensePaymentMethod(ExpensePaymentMethod, ExpensePaymentMethod."Reimbursement Type"::"Credit Card");
        LibraryExpense.CreateExpenseCategory(
            ExpenseCategory, ExpenseCategory."Reimbursement Type"::"Credit Card", ExpenseCategory."Expense Detail Required"::" ", ExpensePaymentMethod.Code);
        if NoReceiptLimit <> 0 then begin
            // Assigned directly: validating the limit requires Allow No Receipt, which some tests turn off on purpose.
            ExpenseCategory."Amount Limit for No Receipt" := NoReceiptLimit;
            ExpenseCategory.Modify(true);
        end;
    end;

    local procedure ClearCategory(var Expense: Record Expense)
    begin
        if Expense."Expense Category" = '' then
            exit;
        Expense.Validate("Expense Category", '');
        Expense.Modify(true);
    end;

    local procedure CreateReportForExpense(var ExpenseReportHeader: Record "Expense Report Header"; Expense: Record Expense)
    begin
        LibraryExpense.CreateExpenseReport(ExpenseReportHeader, Expense."Expense User No.", '', Expense."VAT Bus. Posting Group");
    end;

    local procedure ValidateLineAgainstRules(var ExpenseReportLine: Record "Expense Report Line")
    var
        ExpenseRuleValidation: Codeunit "Expense Rule Validation";
    begin
        ExpenseReportLine.Get(ExpenseReportLine."Document No.", ExpenseReportLine."Line No.");
        ExpenseRuleValidation.ValidateExpenseReportLineAgainstRule(ExpenseReportLine);
    end;

    local procedure HasLineViolation(ExpenseReportLine: Record "Expense Report Line"; DescriptionPart: Text): Boolean
    var
        ExpenseReportRuleViolation: Record "Expense Report Rule Violation";
    begin
        ExpenseReportRuleViolation.SetRange("Expense Report No.", ExpenseReportLine."Document No.");
        ExpenseReportRuleViolation.SetRange("Report Line No.", ExpenseReportLine."Line No.");
        ExpenseReportRuleViolation.SetFilter(Description, '@*' + DescriptionPart + '*');
        exit(not ExpenseReportRuleViolation.IsEmpty());
    end;

    // Amount conditions are evaluated for itemized, participant and mileage lines.
    local procedure SetLineDetailRequired(var ExpenseReportLine: Record "Expense Report Line"; DetailRequired: Enum "Expense Detail Needed")
    begin
        ExpenseReportLine.Get(ExpenseReportLine."Document No.", ExpenseReportLine."Line No.");
        ExpenseReportLine."Expense Detail Required" := DetailRequired;
        ExpenseReportLine.Modify();
    end;

    local procedure SetAttachmentEnforcement(CategoryCode: Code[20]; AttachmentEnforcement: Enum "Expense Attachment Enforcement")
    var
        ExpenseCategory: Record "Expense Category";
    begin
        ExpenseCategory.Get(CategoryCode);
        ExpenseCategory."Attachment Enforcement" := AttachmentEnforcement;
        ExpenseCategory.Modify();
    end;

    local procedure SetAllowNoReceipt(AllowNoReceipt: Boolean)
    var
        ExpenseAgentSetup: Record "Expense Agent Setup";
    begin
        ExpenseAgentSetup.Get();
        ExpenseAgentSetup."Allow No Receipt" := AllowNoReceipt;
        ExpenseAgentSetup.Modify();
    end;

    // Attaches a real one-pixel image as the receipt, built without DotNet like "Library - Expense".CreateTempBLOBWithImageOfType on main.
    local procedure AttachReceiptToExpense(var Expense: Record Expense)
    var
        RecRef: RecordRef;
    begin
        RecRef.GetTable(Expense);
        AttachReceipt(RecRef);
        Expense.Get(Expense."No.");
    end;

    local procedure AttachReceipt(RecRef: RecordRef)
    var
        DocumentAttachment: Record "Document Attachment";
        Image: Codeunit Image;
        TempBlob: Codeunit "Temp Blob";
        OutStream: OutStream;
        InStream: InStream;
    begin
        Image.FromBase64(OnePixelPngBase64Tok);
        Image.SetFormat(Enum::"Image Format"::Png);
        TempBlob.CreateOutStream(OutStream);
        Image.Save(OutStream);
        TempBlob.CreateInStream(InStream);
        DocumentAttachment.SaveAttachmentFromStream(InStream, RecRef, ReceiptFileNameTok);
    end;

    local procedure VerifyLineDeclarationIdIsOwnAttachment(ExpenseReportLine: Record "Expense Report Line")
    var
        DocumentAttachment: Record "Document Attachment";
    begin
        Assert.IsFalse(IsNullGuid(ExpenseReportLine."No Receipt Declaration ID"), 'The line must point at a declaration.');
        DocumentAttachment.GetBySystemId(ExpenseReportLine."No Receipt Declaration ID");
        DocumentAttachment.TestField("Table ID", Database::"Expense Report Line");
        DocumentAttachment.TestField("No.", ExpenseReportLine."Document No.");
        DocumentAttachment.TestField("Line No.", ExpenseReportLine."Line No.");
        DocumentAttachment.TestField("No Receipt Declaration", true);
    end;

    local procedure CreateCardLineWithDeclaration(var Expense: Record Expense; var ExpenseReportLine: Record "Expense Report Line")
    var
        NoReceiptDeclarationMgt: Codeunit "No Receipt Declaration Mgt.";
    begin
        SetAllowNoReceipt(true);
        CreateCardLine(Expense, ExpenseReportLine, CardIdTok);
        ExpenseReportLine.Validate(Description, 'Coffee with a client');
        ExpenseReportLine.Modify(true);
        NoReceiptDeclarationMgt.CreateDeclaration(ExpenseReportLine, LostReceiptReasonTok, true);
        ExpenseReportLine.Get(ExpenseReportLine."Document No.", ExpenseReportLine."Line No.");
    end;

    local procedure FindExpenseReceipt(Expense: Record Expense; var DocumentAttachment: Record "Document Attachment")
    begin
        DocumentAttachment.SetRange("Table ID", Database::Expense);
        DocumentAttachment.SetRange("No.", Expense."No.");
        DocumentAttachment.SetRange("No Receipt Declaration", false);
        DocumentAttachment.FindFirst();
    end;

    local procedure FindLineReceipt(ExpenseReportLine: Record "Expense Report Line"; var DocumentAttachment: Record "Document Attachment")
    begin
        DocumentAttachment.SetRange("Table ID", Database::"Expense Report Line");
        DocumentAttachment.SetRange("No.", ExpenseReportLine."Document No.");
        DocumentAttachment.SetRange("Line No.", ExpenseReportLine."Line No.");
        DocumentAttachment.SetRange("No Receipt Declaration", false);
        DocumentAttachment.FindFirst();
    end;

    local procedure FindMatch(Expense: Record Expense; ReceiptDate: Date; ReceiptAmount: Decimal): Guid
    var
        ExpenseUser: Record "Expense User";
    begin
        ExpenseUser.Get(Expense."Expense User No.");
        exit(ReceiptExpenseMatch.FindMatchingExpense(ExpenseUser.SystemId, ReceiptDate, ReceiptAmount, '', MerchantNameTok, ''));
    end;

    local procedure VerifyCardLine(ExpenseReportLine: Record "Expense Report Line"; Expense: Record Expense)
    begin
        ExpenseReportLine.Get(ExpenseReportLine."Document No.", ExpenseReportLine."Line No.");
        ExpenseReportLine.TestField("Expense No.", Expense."No.");
        ExpenseReportLine.TestField(Amount, Expense.Amount);
        ExpenseReportLine.TestField("Expense Currency Code", Expense."Currency Code");
        ExpenseReportLine.TestField("Expense Date", Expense."Expense Date");
        ExpenseReportLine.TestField("Credit Card Feed No.", Expense."Credit Card Feed No.");
        ExpenseReportLine.TestField("Corporate Card Id", Expense."Corporate Card Id");
        ExpenseReportLine.TestField("Reimbursement Type", ExpenseReportLine."Reimbursement Type"::"Credit Card");
    end;
}
