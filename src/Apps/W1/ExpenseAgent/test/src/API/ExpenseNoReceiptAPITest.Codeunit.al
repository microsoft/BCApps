// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Test.ExpenseAgent;

using Microsoft.ExpenseAgent;
using Microsoft.Finance.Currency;
using Microsoft.Finance.GeneralLedger.Setup;

codeunit 148367 "Expense No Receipt API Test"
{
    Subtype = Test;
    TestHttpRequestPolicy = AllowOutboundFromHandler;
    TestType = IntegrationTest;
    RequiredTestIsolation = Disabled;
    TestPermissions = Disabled;

    var
        Assert: Codeunit Assert;
        LibraryExpense: Codeunit "Library - Expense";
        LibraryERM: Codeunit "Library - ERM";
        LibraryGraphMgt: Codeunit "Library - Graph Mgt";
        LibraryTestInitialize: Codeunit "Library - Test Initialize";
        IsInitialized: Boolean;
        SuiteLCYCode: Code[10];
        ExpensesServiceNameTok: Label 'expenses', Locked = true;
        LCYCodeTok: Label 'TSTLCY', Locked = true;

    [Test]
    [HandlerFunctions('LocalServerRequestHandler')]
    procedure BlankDraftCanBeCreatedThroughAPI()
    var
        Expense: Record Expense;
        ExpenseUser: Record "Expense User";
        RequestBody: JsonObject;
        Response: JsonObject;
        Token: JsonToken;
        RequestText: Text;
        ResponseText: Text;
        TargetURL: Text;
        ExpenseId: Guid;
    begin
        Initialize();
        LibraryExpense.CreateExpenseUser(ExpenseUser);
        Commit();
        RequestBody.Add('expenseUserNumber', ExpenseUser."No.");
        RequestBody.Add('merchantName', '');
        RequestBody.Add('description', '');
        RequestBody.Add('expenseCategory', '');
        RequestBody.Add('currencyCode', '');
        RequestBody.Add('amount', 0);
        RequestBody.Add('expenseDate', Format(WorkDate(), 0, 9));
        RequestBody.WriteTo(RequestText);
        TargetURL := LibraryGraphMgt.CreateTargetURL('', Page::"Expenses API", ExpensesServiceNameTok);
        LibraryGraphMgt.PostToWebServiceAndCheckResponseCode(TargetURL, RequestText, ResponseText, 201);

        Response.ReadFrom(ResponseText);
        Response.Get('id', Token);
        Evaluate(ExpenseId, Token.AsValue().AsText());
        Expense.GetBySystemId(ExpenseId);
        Assert.AreEqual(Expense.Status::Open, Expense.Status, 'A draft must remain Open.');
        Assert.AreEqual('', Expense."Expense Category", 'A draft does not require a finalized category.');
        Assert.AreEqual('', Expense.Description, 'A draft does not require a finalized description.');
        Assert.AreEqual(0, Expense.Amount, 'A draft does not require an amount.');
        Assert.IsTrue(IsNullGuid(Expense."No Receipt Declaration ID"), 'Creating a draft must not generate a declaration.');
    end;

    [Test]
    [HandlerFunctions('LocalServerRequestHandler')]
    procedure ScopedBlankDraftInheritsExpenseUserThroughAPI()
    var
        Expense: Record Expense;
        ExpenseUser: Record "Expense User";
        RequestBody: JsonObject;
        Response: JsonObject;
        Token: JsonToken;
        RequestText: Text;
        ResponseText: Text;
        TargetURL: Text;
        ExpenseId: Guid;
    begin
        Initialize();
        LibraryExpense.CreateExpenseUser(ExpenseUser);
        Commit();
        RequestBody.Add('merchantName', '');
        RequestBody.Add('description', '');
        RequestBody.Add('expenseCategory', '');
        RequestBody.Add('currencyCode', '');
        RequestBody.Add('amount', 0);
        RequestBody.Add('expenseDate', Format(WorkDate(), 0, 9));
        RequestBody.WriteTo(RequestText);
        TargetURL := LibraryGraphMgt.CreateTargetURLWithSubpage(
            Format(ExpenseUser.SystemId), Page::"Expense Users API", 'expenseUsers', ExpensesServiceNameTok);
        LibraryGraphMgt.PostToWebServiceAndCheckResponseCode(TargetURL, RequestText, ResponseText, 201);

        Response.ReadFrom(ResponseText);
        Response.Get('id', Token);
        Evaluate(ExpenseId, Token.AsValue().AsText());
        Expense.GetBySystemId(ExpenseId);
        Assert.AreEqual(ExpenseUser."No.", Expense."Expense User No.", 'Scoped insertion must inherit the navigation owner without user fields in the payload.');
        Assert.AreEqual(Expense.Status::Open, Expense.Status, 'A scoped draft must remain Open.');
        Assert.AreEqual('', Expense."Expense Category", 'A scoped draft must allow an unfinished category.');
        Assert.AreEqual('', Expense.Description, 'A scoped draft must allow an unfinished description.');
        Assert.AreEqual('', Expense."Currency Code", 'An empty API currency must remain the internal LCY currency.');
        Assert.AreEqual(0, Expense.Amount, 'A scoped draft must allow an unfinished amount.');
        Assert.IsTrue(IsNullGuid(Expense."No Receipt Declaration ID"), 'Scoped insertion must not attest or generate a declaration.');
    end;

    [Test]
    [HandlerFunctions('LocalServerRequestHandler')]
    procedure SupportsItemizationReflectsDetailAndPoliciesThroughAPI()
    var
        Expense: Record Expense;
        ExpenseUser: Record "Expense User";
        ExpenseCategories: array[5] of Record "Expense Category";
        ExpensePolicy: Record "Expense Policy";
        ExpenseDetail: Enum "Expense Detail Needed";
        Response: JsonObject;
        ExpenseObject: JsonObject;
        Expenses: JsonArray;
        Row: JsonToken;
        Token: JsonToken;
        ResponseText: Text;
        TargetURL: Text;
        ExpenseId: Guid;
        Index: Integer;
        ExpectedSupport: Boolean;
    begin
        // [SCENARIO] The API advertises itemization support for Itemize and policy-only expenses, but not mileage or per diem.
        Initialize();
        LibraryExpense.CreateExpenseUser(ExpenseUser);
        for Index := 1 to ArrayLen(ExpenseCategories) do begin
            ExpenseDetail := ExpenseDetail::" ";
            case Index of
                3:
                    ExpenseDetail := ExpenseDetail::Itemize;
                4:
                    ExpenseDetail := ExpenseDetail::Mileage;
                5:
                    ExpenseDetail := ExpenseDetail::"Per Diem";
            end;
            LibraryExpense.CreateExpenseCategory(
                ExpenseCategories[Index], ExpenseCategories[Index]."Reimbursement Type"::"Employee Paid", ExpenseDetail);
            if Index in [2, 4, 5] then begin
                Clear(ExpensePolicy);
                LibraryExpense.CreateExpensePolicy(ExpensePolicy, ExpenseCategories[Index].Code, 'Itemize expenses for this category.');
            end;
            Clear(Expense);
            LibraryExpense.CreateExpense(Expense, ExpenseUser."No.", ExpenseCategories[Index].Code, '', '', true, '', 100);
        end;
        Commit();

        TargetURL := LibraryGraphMgt.CreateTargetURLWithSubpage(
            Format(ExpenseUser.SystemId), Page::"Expense Users API", 'expenseUsers', ExpensesServiceNameTok);
        LibraryGraphMgt.GetFromWebServiceAndCheckResponseCode(ResponseText, TargetURL, 200);
        Response.ReadFrom(ResponseText);
        Response.Get('value', Token);
        Expenses := Token.AsArray();
        Assert.AreEqual(5, Expenses.Count(), 'The response must include each test expense.');
        foreach Row in Expenses do begin
            ExpenseObject := Row.AsObject();
            ExpenseObject.Get('id', Token);
            Evaluate(ExpenseId, Token.AsValue().AsText());
            Expense.GetBySystemId(ExpenseId);
            ExpectedSupport := Expense."Expense Category" in [ExpenseCategories[2].Code, ExpenseCategories[3].Code];
            Assert.IsTrue(ExpenseObject.Get('supportsItemization', Token), 'The response must expose supportsItemization.');
            Assert.AreEqual(ExpectedSupport, Token.AsValue().AsBoolean(), 'Itemization support must match the expense detail and category policies.');
        end;
    end;

    [Test]
    [HandlerFunctions('LocalServerRequestHandler')]
    procedure ExpensePostReturnsItemizationSupportAndAllowsPolicyOnlyChild()
    var
        ExpenseUser: Record "Expense User";
        ExpenseCategories: array[2] of Record "Expense Category";
        ExpensePolicy: Record "Expense Policy";
        ExpenseItemization: Record "Expense Itemization";
        RequestBody: JsonObject;
        Response: JsonObject;
        Token: JsonToken;
        RequestText: Text;
        ResponseText: Text;
        TargetURL: Text;
        ExpenseId: Guid;
        ItemizationId: Guid;
        Index: Integer;
    begin
        // [SCENARIO] Clients can use the expense POST response to decide whether to create policy-only itemization.
        Initialize();
        LibraryExpense.CreateExpenseUser(ExpenseUser);
        for Index := 1 to ArrayLen(ExpenseCategories) do
            LibraryExpense.CreateExpenseCategory(
                ExpenseCategories[Index], ExpenseCategories[Index]."Reimbursement Type"::"Employee Paid",
                ExpenseCategories[Index]."Expense Detail Required"::" ");
        LibraryExpense.CreateExpensePolicy(ExpensePolicy, ExpenseCategories[1].Code, 'Itemize expenses for this category.');
        Commit();

        for Index := 1 to ArrayLen(ExpenseCategories) do begin
            Clear(RequestBody);
            RequestBody.Add('expenseUserNumber', ExpenseUser."No.");
            RequestBody.Add('expenseCategory', ExpenseCategories[Index].Code);
            RequestBody.Add('description', 'Expense with receipt details');
            RequestBody.Add('merchantName', 'Test merchant');
            RequestBody.Add('currencyCode', '');
            RequestBody.Add('amount', 100);
            RequestBody.Add('expenseDate', Format(WorkDate(), 0, 9));
            RequestBody.WriteTo(RequestText);
            TargetURL := LibraryGraphMgt.CreateTargetURL('', Page::"Expenses API", ExpensesServiceNameTok);
            Clear(ResponseText);
            LibraryGraphMgt.PostToWebServiceAndCheckResponseCode(TargetURL, RequestText, ResponseText, 201);

            Clear(Response);
            Response.ReadFrom(ResponseText);
            Assert.IsTrue(Response.Get('supportsItemization', Token), 'The POST response must expose supportsItemization.');
            Assert.AreEqual(Index = 1, Token.AsValue().AsBoolean(), 'The POST response must reflect the category policy.');
            if Index = 1 then begin
                Response.Get('id', Token);
                Evaluate(ExpenseId, Token.AsValue().AsText());
                Clear(RequestBody);
                Response.Get('number', Token);
                RequestBody.Add('expenseNo', Token.AsValue().AsText());
                RequestBody.Add('expenseCategoryCode', ExpenseCategories[Index].Code);
                RequestBody.Add('description', 'Receipt item without a subcategory');
                RequestBody.Add('quantity', 1);
                RequestBody.Add('dailyRate', 100);
                RequestBody.WriteTo(RequestText);
                TargetURL := LibraryGraphMgt.CreateTargetURLWithSubpage(
                    Format(ExpenseId), Page::"Expenses API", ExpensesServiceNameTok, 'expenseItemizations');
                Clear(ResponseText);
                LibraryGraphMgt.PostToWebServiceAndCheckResponseCode(TargetURL, RequestText, ResponseText, 201);

                Clear(Response);
                Response.ReadFrom(ResponseText);
                Response.Get('id', Token);
                Evaluate(ItemizationId, Token.AsValue().AsText());
                SelectLatestVersion();
                ExpenseItemization.GetBySystemId(ItemizationId);
                Assert.AreEqual('', ExpenseItemization."Expense Subcategory Code", 'Policy-only itemization must allow a blank subcategory.');
                Assert.AreEqual(100, ExpenseItemization.Amount, 'The child POST must persist the receipt amount.');
            end;
        end;
    end;

    [Test]
    [HandlerFunctions('LocalServerRequestHandler')]
    procedure NoReceiptFieldsAndEnumsAreExposedThroughAPI()
    var
        Expense: Record Expense;
        ExpenseCategory: Record "Expense Category";
        Response: JsonObject;
        Token: JsonToken;
        ResponseText: Text;
        TargetURL: Text;
    begin
        Initialize();
        CreateExpense(Expense);
        ExpenseCategory.Get(Expense."Expense Category");
        ExpenseCategory."Amount Limit for No Receipt" := 101;
        ExpenseCategory.Modify();
        Expense.UpdateAmount();
        Expense.Modify();
        Commit();
        TargetURL := LibraryGraphMgt.CreateTargetURL(Format(Expense.SystemId), Page::"Expenses API", ExpensesServiceNameTok);
        LibraryGraphMgt.GetFromWebServiceAndCheckResponseCode(ResponseText, TargetURL, 200);
        Response.ReadFrom(ResponseText);
        Response.Get('noReceiptType', Token);
        Assert.AreEqual('Receipt_x0020_not_x0020_needed', Token.AsValue().AsText(), 'The default-schema enum wire name must remain stable.');
        Response.Get('noReceiptDeclarationCurrent', Token);
        Assert.IsFalse(Token.AsValue().AsBoolean(), 'An automatic exemption has no current declaration.');
        Response.Get('amountLCY', Token);
        Assert.AreEqual(100, Token.AsValue().AsDecimal(), 'The existing amountLCY field is the canonical local-currency amount.');

        Expense."No Receipt Type" := Expense."No Receipt Type"::"Lost Receipt";
        Expense.Modify();
        Commit();
        LibraryGraphMgt.GetFromWebServiceAndCheckResponseCode(ResponseText, TargetURL, 200);
        Clear(Response);
        Response.ReadFrom(ResponseText);
        Response.Get('noReceiptType', Token);
        Assert.AreEqual('Receipt_x0020_not_x0020_needed', Token.AsValue().AsText(), 'The lost-receipt wire name must remain stable.');

        Clear(Expense."No Receipt Type");
        Expense.Modify();
        Commit();
        LibraryGraphMgt.GetFromWebServiceAndCheckResponseCode(ResponseText, TargetURL, 200);
        Clear(Response);
        Response.ReadFrom(ResponseText);
        Response.Get('noReceiptType', Token);
        Assert.AreEqual('Receipt_x0020_not_x0020_needed', Token.AsValue().AsText(), 'The blank wire name must remain stable.');
    end;

    [Test]
    [HandlerFunctions('LocalServerRequestHandler')]
    procedure CurrencyOnlyPatchInvalidatesDeclarationAndRecalculatesLCY()
    var
        Expense: Record Expense;
        Currency: Record Currency;
        RequestBody: JsonObject;
        RequestText: Text;
        ResponseText: Text;
        TargetURL: Text;
    begin
        Initialize();
        CreateExpense(Expense);
        Currency.Get(LibraryERM.CreateCurrencyWithExchangeRate(WorkDate(), 2, 1));
        Expense."No Receipt Type" := Expense."No Receipt Type"::"Lost Receipt";
        Expense.Modify();
        Commit();

        RequestBody.Add('currencyCode', Currency.Code);
        RequestBody.WriteTo(RequestText);
        TargetURL := LibraryGraphMgt.CreateTargetURL(Format(Expense.SystemId), Page::"Expenses API", ExpensesServiceNameTok);
        LibraryGraphMgt.PatchToWebServiceAndCheckResponseCode(TargetURL, RequestText, ResponseText, 200);
        Expense.Get(Expense."No.");
        Assert.AreEqual(Currency.Code, Expense."Currency Code", 'A currency-only PATCH must validate and persist the currency.');
        Assert.AreNotEqual(100, Expense."Amount (LCY)", 'A currency-only PATCH must recalculate LCY.');
    end;

    [Test]
    [HandlerFunctions('LocalServerRequestHandler')]
    procedure BoundActionRequiresExplicitAttestationThroughAPI()
    var
        Expense: Record Expense;
        RequestBody: JsonObject;
        RequestText: Text;
        ResponseText: Text;
        TargetURL: Text;
    begin
        Initialize();
        CreateExpense(Expense);
        Commit();
        RequestBody.Add('reason', 'Receipt was lost');
        RequestBody.Add('attestationConfirmed', false);
        RequestBody.WriteTo(RequestText);
        TargetURL := LibraryGraphMgt.CreateTargetURLWithSubpage(
            Format(Expense.SystemId), Page::"Expenses API", ExpensesServiceNameTok, 'Microsoft.NAV.createNoReceiptDeclaration');
        asserterror LibraryGraphMgt.PostToWebServiceAndCheckResponseCode(TargetURL, RequestText, ResponseText, 400);
        Assert.ExpectedError('Confirm the declaration before creating the lost receipt document.');
        Expense.Get(Expense."No.");
        Assert.IsTrue(IsNullGuid(Expense."No Receipt Declaration ID"), 'The bound action must not silently attest.');
    end;

    [Test]
    [HandlerFunctions('LocalServerRequestHandler')]
    procedure ReceiptRequirementCheckUnderLimitSavesNothing()
    var
        Expense: Record Expense;
        ExpenseCategory: Record "Expense Category";
        ExpenseUser: Record "Expense User";
        Response: JsonObject;
        ExpenseCount: Integer;
    begin
        // [SCENARIO] A check under the category's limit returns Receipt not needed without creating an expense
        Initialize();
        LibraryExpense.CreateExpenseUser(ExpenseUser);
        CreateCategoryWithNoReceiptLimit(ExpenseCategory, ExpenseCategory."Attachment Enforcement"::"Not needed under limit", 50);
        ExpenseCount := Expense.Count();

        // [WHEN] Checking an amount of 20 LCY
        Response := PostReceiptRequirementCheck(ExpenseUser, ExpenseCategory.Code, 20, '');

        // [THEN] No receipt is needed and nothing is saved
        Assert.IsFalse(GetResponseBoolean(Response, 'receiptRequired'), 'Under the limit no receipt is needed.');
        Assert.AreEqual(ExpenseCount, Expense.Count(), 'A receipt requirement check must not create an expense.');
    end;

    [Test]
    [HandlerFunctions('LocalServerRequestHandler')]
    procedure ReceiptRequirementCheckForeignCurrencyAtLimitIsRequired()
    var
        Expense: Record Expense;
        ExpenseCategory: Record "Expense Category";
        ExpenseUser: Record "Expense User";
        Response: JsonObject;
        CurrencyCode: Code[10];
    begin
        // [SCENARIO] A foreign currency check compares the limit with the LCY amount of the same expense when saved
        Initialize();
        // [GIVEN] A saved foreign currency expense, and a limit equal to its LCY amount
        CreateForeignCurrencyExpense(ExpenseUser, ExpenseCategory, Expense, CurrencyCode);
        ExpenseCategory."Amount Limit for No Receipt" := Expense."Amount (LCY)";
        ExpenseCategory.Modify();

        // [WHEN] Checking the same amount, currency and date
        Response := PostReceiptRequirementCheck(ExpenseUser, ExpenseCategory.Code, 100, CurrencyCode);

        // [THEN] A receipt is required
        Assert.IsTrue(GetResponseBoolean(Response, 'receiptRequired'), 'At the limit a receipt is required.');
    end;

    [Test]
    [HandlerFunctions('LocalServerRequestHandler')]
    procedure ReceiptRequirementCheckForeignCurrencyUnderLimitIsNotRequired()
    var
        Expense: Record Expense;
        ExpenseCategory: Record "Expense Category";
        ExpenseUser: Record "Expense User";
        Response: JsonObject;
        CurrencyCode: Code[10];
    begin
        // [SCENARIO] A foreign currency check compares the limit with the LCY amount of the same expense when saved
        Initialize();
        // [GIVEN] A saved foreign currency expense, and a limit just above its LCY amount
        CreateForeignCurrencyExpense(ExpenseUser, ExpenseCategory, Expense, CurrencyCode);
        ExpenseCategory."Amount Limit for No Receipt" := Expense."Amount (LCY)" + 0.01;
        ExpenseCategory.Modify();

        // [WHEN] Checking the same amount, currency and date
        Response := PostReceiptRequirementCheck(ExpenseUser, ExpenseCategory.Code, 100, CurrencyCode);

        // [THEN] No receipt is needed
        Assert.IsFalse(GetResponseBoolean(Response, 'receiptRequired'), 'Under the limit no receipt is needed.');
    end;

    [Test]
    [HandlerFunctions('LocalServerRequestHandler')]
    procedure ReceiptRequirementCheckWithExplicitLCYCodeUnderLimitMatchesSavedExpense()
    var
        Expense: Record Expense;
        ExpenseCategory: Record "Expense Category";
        ExpenseUser: Record "Expense User";
        Response: JsonObject;
        OriginalLCYCode: Code[10];
    begin
        // [SCENARIO] A check that sends the LCY code explicitly is treated as LCY, as when saving an expense
        Initialize();
        // [GIVEN] An LCY code that has no exchange rates, and a saved LCY expense under the limit that doesn't need a receipt
        OriginalLCYCode := SetLCYCode(LCYCodeTok);
        CreateLCYExpenseWithNoReceiptLimit(ExpenseUser, ExpenseCategory, Expense, 100.01);
        Assert.AreEqual(Expense."No Receipt Type"::"Receipt not needed", Expense."No Receipt Type", 'The saved expense must not need a receipt.');

        // [WHEN] Checking the same amount with the LCY code
        Response := PostReceiptRequirementCheck(ExpenseUser, ExpenseCategory.Code, 100, LCYCodeTok);

        // [THEN] No receipt is needed, as for the saved expense, and the LCY code is returned
        Assert.IsFalse(GetResponseBoolean(Response, 'receiptRequired'), 'Under the limit no receipt is needed.');
        Assert.AreEqual(LCYCodeTok, GetResponseText(Response, 'currencyCode'), 'The LCY code must be returned.');
        SetLCYCode(OriginalLCYCode);
    end;

    [Test]
    [HandlerFunctions('LocalServerRequestHandler')]
    procedure ReceiptRequirementCheckWithExplicitLCYCodeAtLimitIsRequired()
    var
        Expense: Record Expense;
        ExpenseCategory: Record "Expense Category";
        ExpenseUser: Record "Expense User";
        Response: JsonObject;
        OriginalLCYCode: Code[10];
    begin
        // [SCENARIO] A check that sends the LCY code explicitly is treated as LCY, as when saving an expense
        Initialize();
        // [GIVEN] An LCY code that has no exchange rates, and a saved LCY expense at the limit that needs a receipt
        OriginalLCYCode := SetLCYCode(LCYCodeTok);
        CreateLCYExpenseWithNoReceiptLimit(ExpenseUser, ExpenseCategory, Expense, 100);
        Assert.AreNotEqual(Expense."No Receipt Type"::"Receipt not needed", Expense."No Receipt Type", 'The saved expense must need a receipt.');

        // [WHEN] Checking the same amount with the LCY code
        Response := PostReceiptRequirementCheck(ExpenseUser, ExpenseCategory.Code, 100, LCYCodeTok);

        // [THEN] A receipt is required, as for the saved expense
        Assert.IsTrue(GetResponseBoolean(Response, 'receiptRequired'), 'At the limit a receipt is required.');
        SetLCYCode(OriginalLCYCode);
    end;

    [Test]
    [HandlerFunctions('LocalServerRequestHandler')]
    procedure ReceiptRequirementCheckWithWarningEnforcementIsNotRequired()
    var
        ExpenseCategory: Record "Expense Category";
        ExpenseUser: Record "Expense User";
        Response: JsonObject;
    begin
        // [SCENARIO] A category that only warns about a missing receipt doesn't require one
        Initialize();
        LibraryExpense.CreateExpenseUser(ExpenseUser);
        CreateCategoryWithNoReceiptLimit(ExpenseCategory, ExpenseCategory."Attachment Enforcement"::Warning, 0);

        // [WHEN] Checking an amount over the limit
        Response := PostReceiptRequirementCheck(ExpenseUser, ExpenseCategory.Code, 10, '');

        // [THEN] No receipt is required
        Assert.IsFalse(GetResponseBoolean(Response, 'receiptRequired'), 'A warning never blocks release.');
    end;

    [Test]
    [HandlerFunctions('LocalServerRequestHandler')]
    procedure ReceiptRequirementCheckWithoutExchangeRateFails()
    var
        Currency: Record Currency;
        ExpenseCategory: Record "Expense Category";
        ExpenseUser: Record "Expense User";
    begin
        // [SCENARIO] A currency without an exchange rate fails as when saving an expense
        Initialize();
        LibraryExpense.CreateExpenseUser(ExpenseUser);
        CreateCategoryWithNoReceiptLimit(ExpenseCategory, ExpenseCategory."Attachment Enforcement"::Error, 50);
        LibraryERM.CreateCurrency(Currency);
        Commit();

        // [WHEN] Checking an amount in that currency
        asserterror PostReceiptRequirementCheck(ExpenseUser, ExpenseCategory.Code, 10, Currency.Code);

        // [THEN] The expense exchange rate error is returned
        Assert.ExpectedError('You cannot upload a receipt dated before');
    end;

    [Test]
    [HandlerFunctions('LocalServerRequestHandler')]
    procedure ReceiptRequirementCheckWithoutCategoryFails()
    var
        ExpenseUser: Record "Expense User";
    begin
        // [SCENARIO] A check needs a category
        Initialize();
        LibraryExpense.CreateExpenseUser(ExpenseUser);
        Commit();

        // [WHEN] Checking without a category
        asserterror PostReceiptRequirementCheck(ExpenseUser, '', 10, '');

        // [THEN] The category is required
        Assert.ExpectedError('Expense Category must have a value');
    end;

    [Test]
    [HandlerFunctions('LocalServerRequestHandler')]
    procedure ReceiptRequirementCheckWithoutAmountFails()
    var
        ExpenseCategory: Record "Expense Category";
        ExpenseUser: Record "Expense User";
        RequestBody: JsonObject;
    begin
        // [SCENARIO] A check needs an amount, so an omitted amount is not treated as zero under the limit
        Initialize();
        LibraryExpense.CreateExpenseUser(ExpenseUser);
        CreateCategoryWithNoReceiptLimit(ExpenseCategory, ExpenseCategory."Attachment Enforcement"::"Not needed under limit", 50);
        RequestBody.Add('expenseCategory', ExpenseCategory.Code);
        RequestBody.Add('expenseDate', Format(WorkDate(), 0, 9));

        // [WHEN] Checking without an amount
        asserterror PostReceiptRequirementCheckBody(ExpenseUser, RequestBody);

        // [THEN] The amount is required
        Assert.ExpectedError('Amount must have a value');
    end;

    local procedure CreateCategoryWithNoReceiptLimit(var ExpenseCategory: Record "Expense Category"; AttachmentEnforcement: Enum "Expense Attachment Enforcement"; NoReceiptLimit: Decimal)
    begin
        LibraryExpense.CreateExpenseCategory(
            ExpenseCategory, ExpenseCategory."Reimbursement Type"::"Employee Paid", ExpenseCategory."Expense Detail Required"::" ");
        ExpenseCategory."Attachment Enforcement" := AttachmentEnforcement;
        ExpenseCategory."Amount Limit for No Receipt" := NoReceiptLimit;
        ExpenseCategory.Modify();
    end;

    local procedure CreateForeignCurrencyExpense(var ExpenseUser: Record "Expense User"; var ExpenseCategory: Record "Expense Category"; var Expense: Record Expense; var CurrencyCode: Code[10])
    begin
        LibraryExpense.CreateExpenseUser(ExpenseUser);
        CreateCategoryWithNoReceiptLimit(ExpenseCategory, ExpenseCategory."Attachment Enforcement"::Error, 0);
        CurrencyCode := LibraryERM.CreateCurrencyWithExchangeRate(WorkDate(), 2, 1);
        LibraryExpense.CreateExpense(Expense, ExpenseUser."No.", ExpenseCategory.Code, '', '', true, CurrencyCode, 100);
        Assert.AreNotEqual(100, Expense."Amount (LCY)", 'The test currency must have a different exchange rate.');
    end;

    local procedure CreateLCYExpenseWithNoReceiptLimit(var ExpenseUser: Record "Expense User"; var ExpenseCategory: Record "Expense Category"; var Expense: Record Expense; NoReceiptLimit: Decimal)
    begin
        LibraryExpense.CreateExpenseUser(ExpenseUser);
        CreateCategoryWithNoReceiptLimit(ExpenseCategory, ExpenseCategory."Attachment Enforcement"::Error, NoReceiptLimit);
        LibraryExpense.CreateExpense(Expense, ExpenseUser."No.", ExpenseCategory.Code, '', '', true, '', 100);
    end;

    // The suite runs without test isolation, so tests restore the LCY code they set, and Initialize restores it after a failure.
    local procedure SetLCYCode(NewLCYCode: Code[10]) OriginalLCYCode: Code[10]
    var
        GeneralLedgerSetup: Record "General Ledger Setup";
    begin
        GeneralLedgerSetup.Get();
        OriginalLCYCode := GeneralLedgerSetup."LCY Code";
        GeneralLedgerSetup."LCY Code" := NewLCYCode;
        GeneralLedgerSetup.Modify();
    end;

    local procedure GetLCYCode(): Code[10]
    var
        GeneralLedgerSetup: Record "General Ledger Setup";
    begin
        GeneralLedgerSetup.Get();
        exit(GeneralLedgerSetup."LCY Code");
    end;

    local procedure PostReceiptRequirementCheck(ExpenseUser: Record "Expense User"; ExpenseCategoryCode: Code[20]; Amount: Decimal; CurrencyCode: Code[10]): JsonObject
    var
        RequestBody: JsonObject;
    begin
        RequestBody.Add('expenseCategory', ExpenseCategoryCode);
        RequestBody.Add('amount', Amount);
        RequestBody.Add('currencyCode', CurrencyCode);
        RequestBody.Add('expenseDate', Format(WorkDate(), 0, 9));
        exit(PostReceiptRequirementCheckBody(ExpenseUser, RequestBody));
    end;

    local procedure PostReceiptRequirementCheckBody(ExpenseUser: Record "Expense User"; RequestBody: JsonObject) Response: JsonObject
    var
        RequestText: Text;
        ResponseText: Text;
        TargetURL: Text;
    begin
        Commit();
        RequestBody.WriteTo(RequestText);
        TargetURL := LibraryGraphMgt.CreateTargetURLWithSubpage(
            Format(ExpenseUser.SystemId), Page::"Expense Users API", 'expenseUsers', 'receiptRequirementChecks');
        LibraryGraphMgt.PostToWebServiceAndCheckResponseCode(TargetURL, RequestText, ResponseText, 201);
        Response.ReadFrom(ResponseText);
    end;

    local procedure GetResponseBoolean(Response: JsonObject; PropertyName: Text): Boolean
    var
        Token: JsonToken;
    begin
        Response.Get(PropertyName, Token);
        exit(Token.AsValue().AsBoolean());
    end;

    local procedure GetResponseText(Response: JsonObject; PropertyName: Text): Text
    var
        Token: JsonToken;
    begin
        Response.Get(PropertyName, Token);
        exit(Token.AsValue().AsText());
    end;

    local procedure CreateExpense(var Expense: Record Expense)
    var
        ExpenseUser: Record "Expense User";
        ExpenseCategory: Record "Expense Category";
    begin
        LibraryExpense.CreateExpenseUser(ExpenseUser);
        LibraryExpense.CreateExpenseCategory(
            ExpenseCategory, ExpenseCategory."Reimbursement Type"::"Employee Paid", ExpenseCategory."Expense Detail Required"::" ");
        LibraryExpense.CreateExpense(Expense, ExpenseUser."No.", ExpenseCategory.Code, '', '', true, '', 100);
        Expense.Validate(Description, 'Taxi without a receipt');
        Expense.Modify();
    end;

    local procedure Initialize()
    var
        ExpenseAgentSetup: Record "Expense Agent Setup";
        LibraryERMCountryData: Codeunit "Library - ERM Country Data";
    begin
        LibraryTestInitialize.OnTestInitialize(Codeunit::"Expense No Receipt API Test");
        LibraryExpense.CleanUpBeforeTesting();
        if not IsInitialized then begin
            LibraryTestInitialize.OnBeforeTestSuiteInitialize(Codeunit::"Expense No Receipt API Test");
            SuiteLCYCode := GetLCYCode();
            LibraryERMCountryData.CreateVATData();
            LibraryERMCountryData.UpdateGeneralPostingSetup();
            LibraryERMCountryData.CreateGeneralPostingSetupData();
            LibraryERMCountryData.UpdatePurchasesPayablesSetup();
            LibraryERMCountryData.UpdateJournalTemplMandatory(false);
            LibraryExpense.SetupNumberSeriesInExpenseMgmt();
            LibraryExpense.InitializeExpenseSourceCode();
            LibraryExpense.UpdateDefaultUnitOfMeasureInAgentSetup();
            IsInitialized := true;
            LibraryTestInitialize.OnAfterTestSuiteInitialize(Codeunit::"Expense No Receipt API Test");
        end;
        // Restores the LCY code if a test that set it failed before its own restore.
        if GetLCYCode() <> SuiteLCYCode then
            SetLCYCode(SuiteLCYCode);
        ExpenseAgentSetup.Get();
        ExpenseAgentSetup."Allow No Receipt" := true;
        ExpenseAgentSetup."Use Rules" := false;
        ExpenseAgentSetup.Modify();
        Commit();
    end;

    [HttpClientHandler]
    internal procedure LocalServerRequestHandler(Request: TestHttpRequestMessage; var Response: TestHttpResponseMessage): Boolean
    begin
        Assert.IsTrue(LibraryGraphMgt.IsLocalServerRequest(Request), 'Only requests to the local Business Central server are allowed.');
        exit(true);
    end;
}
