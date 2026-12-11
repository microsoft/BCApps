// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Test.ExpenseAgent;

using Microsoft.ExpenseAgent;
using Microsoft.Finance.Currency;
using Microsoft.Foundation.Attachment;
using System.Utilities;

// [FEATURE] [Expense Agent] [Corporate Card] [Receipt Matching]
codeunit 148370 EAReceiptMatchTests
{
    Subtype = Test;
    TestType = IntegrationTest;
    TestPermissions = Disabled;
    RequiredTestIsolation = Codeunit;

    var
        Assert: Codeunit Assert;
        CorpCardTestLib: Codeunit EACorpCardTestLib;
        LibraryERM: Codeunit "Library - ERM";
        LibraryExpense: Codeunit "Library - Expense";
        ReceiptExpenseMatch: Codeunit "EA Receipt Expense Match";
        CardReceiptDataApply: Codeunit "EA Card Receipt Data Apply";
        CannotDeleteFeedLinkedExpenseErr: Label 'You cannot delete expense %1 because it is linked to corporate card transaction %2.', Comment = '%1 = expense number, %2 = corporate card transaction entry number';
        CannotReplaceReceiptErr: Label 'The receipt of expense %1 cannot be replaced. The expense must be open or released and not on an expense report, or on an open expense report.', Comment = '%1 = Expense No.';
        CardExpenseSourceFieldCannotChangeErr: Label '%1 cannot be changed on an expense linked to a corporate card transaction.', Comment = '%1 = field caption';
        CurrencyFactorRequiredErr: Label 'A currency factor is required for currency %1.', Comment = '%1 = Currency Code';
        NotCardExpenseErr: Label 'Receipt data can only be applied to expense %1 when it was created from a corporate card transaction.', Comment = '%1 = Expense No.';
        NotWaitingForReceiptErr: Label 'Expense %1 is not waiting for a receipt.', Comment = '%1 = Expense No.';
        OpenExpenseAttachmentErr: Label 'You can only import and delete attachments on %1 %2 when the %3 is Open.', Comment = '%1 = Expense No. caption, %2 = expense number, %3 = status caption';
        ReceiptRequiredErr: Label 'Upload the receipt file and its file name before you apply the receipt data.';
        ReceiptNoMandatoryOnExpenseErr: Label 'Receipt No. is mandatory on Expense No. %1', Comment = '%1 = Expense No.';
        ReceiptNoMandatoryOnReportLineErr: Label 'Receipt No. is mandatory on Expense Report No. %1, Line No. %2', Comment = '%1 = Expense Report No., %2 = Line No.';
        MerchantNameMandatoryOnReportLineErr: Label 'Merchant Name is mandatory on Expense Report No. %1, Line No. %2', Comment = '%1 = Expense Report No., %2 = Line No.';
        RuleViolationPresentOnLineErr: Label 'There are one or more rule violations in this expense report. Check the expenses marked for review before submitting again.';
        ExpenseDocumentAttachmentMandatoryMsg: Label 'Document Attachment is mandatory on Expense No. %1', Comment = '%1 = Expense No.';
        ERLDocumentAttachmentMandatoryMsg: Label 'Document Attachment is mandatory on Expense Report No. %1 Line No. %2', Comment = '%1 = Expense Report No., %2 = Line No.';
        ItemizationTotalMismatchErr: Label 'Itemization total %1 must be equal to expense amount %2.', Comment = '%1 = Itemization total amount, %2 = Expense amount';
        JustificationRequiredErr: Label 'Justification is required for this expense based on your organization''s rule.';
        MaxAmountTok: Label 'must not exceed', Locked = true;
        NoReceiptDeclarationNotCurrentErr: Label 'The no receipt declaration for expense %1 is missing or no longer current.', Comment = '%1 = Expense No.';

    [Test]
    procedure ReceiptMatchesCardExpenseWithinDateWindow()
    var
        Expense: Record Expense;
    begin
        // [SCENARIO] A receipt with the same amount and currency matches the card expense that is still waiting for a receipt.
        Initialize();

        // [GIVEN] A card expense of 20 waiting for a receipt.
        CreateCardExpense(Expense, 'CORPCARD-0001', WorkDate(), 'CONTOSO COFFEE');

        // [WHEN] A receipt dated within the date window is matched.
        // [THEN] The card expense is returned.
        Assert.AreEqual(Expense.SystemId, FindMatch(Expense, WorkDate() + 2, 20), 'The card expense must match the receipt.');
    end;

    [Test]
    procedure ReceiptWithDifferentAmountDoesNotMatch()
    var
        Expense: Record Expense;
    begin
        // [SCENARIO] The receipt amount must match the card expense amount exactly.
        Initialize();

        // [GIVEN] A card expense of 20 waiting for a receipt.
        CreateCardExpense(Expense, 'CORPCARD-0001', WorkDate(), 'CONTOSO COFFEE');

        // [WHEN] A receipt of 21 on the same date is matched.
        // [THEN] No expense is returned.
        Assert.IsTrue(IsNullGuid(FindMatch(Expense, WorkDate(), 21)), 'A different amount must not match.');
    end;

    [Test]
    procedure ReceiptDateOutsideWindowDoesNotMatch()
    var
        Expense: Record Expense;
    begin
        // [SCENARIO] The receipt date must be within the date window of the card expense.
        Initialize();

        // [GIVEN] A card expense of 20 waiting for a receipt.
        CreateCardExpense(Expense, 'CORPCARD-0001', WorkDate(), 'CONTOSO COFFEE');

        // [WHEN] A receipt of 20 dated 8 days later, outside the 7-day window, is matched.
        // [THEN] No expense is returned.
        Assert.IsTrue(IsNullGuid(FindMatch(Expense, WorkDate() + 8, 20)), 'A date outside the window must not match.');
    end;

    [Test]
    procedure ReceiptDoesNotMatchExpenseThatAlreadyHasReceipt()
    var
        Expense: Record Expense;
    begin
        // [SCENARIO] Card expenses that already have a receipt are not candidates.
        Initialize();

        // [GIVEN] A card expense that already has a receipt.
        CreateCardExpense(Expense, 'CORPCARD-0001', WorkDate(), 'CONTOSO COFFEE');
        Expense."Receipt Attached" := true;
        Expense.Modify();

        // [WHEN] A receipt with the same amount and date is matched.
        // [THEN] No expense is returned.
        Assert.IsTrue(IsNullGuid(FindMatch(Expense, WorkDate(), 20)), 'An expense with a receipt must not match.');
    end;

    [Test]
    procedure ReceiptDoesNotMatchLostReceiptCardExpense()
    var
        Expense: Record Expense;
    begin
        // [SCENARIO] Card expenses declared as lost receipt are not candidates.
        Initialize();

        // [GIVEN] A card expense declared as lost receipt.
        CreateCardExpense(Expense, 'CORPCARD-0001', WorkDate(), 'CONTOSO COFFEE');
        Expense."No Receipt Type" := Expense."No Receipt Type"::"Lost Receipt";
        Expense.Modify();

        // [WHEN] A receipt with the same amount and date is matched.
        // [THEN] No expense is returned.
        Assert.IsTrue(IsNullGuid(FindMatch(Expense, WorkDate(), 20)), 'A lost receipt expense must not match.');
    end;

    [Test]
    procedure ReceiptMatchesReceiptNotNeededCardExpense()
    var
        Expense: Record Expense;
    begin
        // [SCENARIO] Card expenses that do not need a receipt are still candidates, so a receipt can be added anyway.
        Initialize();

        // [GIVEN] A card expense marked as receipt not needed.
        CreateCardExpense(Expense, 'CORPCARD-0001', WorkDate(), 'CONTOSO COFFEE');
        Expense."No Receipt Type" := Expense."No Receipt Type"::"Receipt not needed";
        Expense.Modify();

        // [WHEN] A receipt with the same amount and date is matched.
        // [THEN] The card expense is returned.
        Assert.AreEqual(Expense.SystemId, FindMatch(Expense, WorkDate(), 20), 'An expense that does not need a receipt must still match.');
    end;

    [Test]
    procedure ReceiptDoesNotMatchManualExpenseLinkedToTransaction()
    var
        Expense: Record Expense;
    begin
        // [SCENARIO] Only card-created expenses are candidates; a manual expense already has its own receipt flow.
        Initialize();

        // [GIVEN] A manual expense without a receipt linked to a card transaction.
        CreateLinkedManualExpense(Expense);

        // [WHEN] A receipt with the same amount and date is matched.
        // [THEN] No expense is returned.
        Assert.IsTrue(IsNullGuid(FindMatch(Expense, Expense."Expense Date", Expense.Amount)), 'A manual expense must not match.');
    end;

    [Test]
    procedure ReceiptDoesNotMatchOtherUsersCardExpense()
    var
        Expense: Record Expense;
        OtherCorpCard: Record "EA Corp Card";
        OtherExpenseUser: Record "Expense User";
    begin
        // [SCENARIO] Only the expense user's own card expenses are candidates.
        Initialize();

        // [GIVEN] A card expense waiting for a receipt and another expense user with their own card.
        CreateCardExpense(Expense, 'CORPCARD-0001', WorkDate(), 'CONTOSO COFFEE');
        OtherCorpCard.Get('CORPCARD-0002');
        OtherExpenseUser.Get(OtherCorpCard."Expense User No.");

        // [WHEN] The receipt is matched for the other expense user.
        // [THEN] No expense is returned.
        Assert.IsTrue(
            IsNullGuid(ReceiptExpenseMatch.FindMatchingExpense(OtherExpenseUser.SystemId, WorkDate(), 20, '', 'CONTOSO COFFEE', '')),
            'Another user''s expense must not match.');
    end;

    [Test]
    procedure ReceiptMatchesClosestDateAndMerchant()
    var
        FartherExpense: Record Expense;
        CloserExpense: Record Expense;
    begin
        // [SCENARIO] When several card expenses qualify, the closest date and most similar merchant win.
        Initialize();

        // [GIVEN] Two card expenses of 20: one 3 days earlier from another merchant, one on the receipt date from the same merchant.
        CreateCardExpense(FartherExpense, 'CORPCARD-0001', WorkDate() - 3, 'FABRIKAM TAXI');
        CreateCardExpense(CloserExpense, 'CORPCARD-0001', WorkDate(), 'CONTOSO COFFEE');

        // [WHEN] The receipt is matched.
        // [THEN] The expense with the same date and merchant is returned.
        Assert.AreEqual(CloserExpense.SystemId, FindMatch(CloserExpense, WorkDate(), 20), 'The closest candidate must match.');
    end;

    [Test]
    procedure ReceiptFromUnrelatedMerchantDoesNotMatch()
    var
        Expense: Record Expense;
    begin
        // [SCENARIO] Without card digits, a receipt from an unrelated merchant does not match a card expense with the same amount and date.
        Initialize();

        // [GIVEN] A card expense of 20 from a taxi company waiting for a receipt.
        CreateCardExpense(Expense, 'CORPCARD-0001', WorkDate(), 'CONTOSO TAXI');

        // [WHEN] A lunch receipt of 20 on the same date from a restaurant is matched without card digits.
        // [THEN] No expense is returned.
        Assert.IsTrue(IsNullGuid(FindMatch(Expense, WorkDate(), 20, 'Fabrikam Bistro', '')), 'An unrelated merchant must not match.');
    end;

    [Test]
    procedure ReceiptFromUnrelatedMerchantMatchesWhenCardLast4Matches()
    var
        Expense: Record Expense;
    begin
        // [SCENARIO] Card digits that match the expense's card prove the payment, so the merchant name is not required to be similar.
        Initialize();

        // [GIVEN] A card expense of 20 paid with the card ending in 0001.
        CreateCardExpense(Expense, 'CORPCARD-0001', WorkDate(), 'CONTOSO TAXI');

        // [WHEN] A receipt of 20 from a differently named merchant is matched with card last four digits 0001.
        // [THEN] The card expense is returned.
        Assert.AreEqual(Expense.SystemId, FindMatch(Expense, WorkDate(), 20, 'Fabrikam Bistro', '0001'), 'Matching card digits must match.');
    end;

    [Test]
    procedure BlockedCardsCannotMatchReceipt()
    var
        CorpCard: Record "EA Corp Card";
        Expense: Record Expense;
        ReceiptSuffixes: List of [Text];
        ReceiptSuffix: Text;
    begin
        // [SCENARIO] Blocked cards cannot match receipts through card digits or merchant-based fallback.
        Initialize();

        // [GIVEN] A card expense is waiting for a receipt, but all of its user's cards are now blocked.
        CreateCardExpense(Expense, 'CORPCARD-0001', WorkDate(), 'CONTOSO COFFEE');
        CorpCard.SetRange("Expense User No.", Expense."Expense User No.");
        CorpCard.ModifyAll(Blocked, true);
        ReceiptSuffixes.Add('0001');
        ReceiptSuffixes.Add('');
        ReceiptSuffixes.Add('12A4');
        ReceiptSuffixes.Add('00001');

        foreach ReceiptSuffix in ReceiptSuffixes do begin
            // [WHEN] A receipt with matching, absent, nonnumeric, or wrong-length digits is matched or checked.
            // [THEN] The blocked card's expense is rejected even when the merchant matches.
            Assert.IsTrue(IsNullGuid(FindMatch(Expense, WorkDate(), 20, ReceiptSuffix)), 'A blocked card must not match a receipt, including through merchant-based fallback.');
            Assert.IsTrue(IsNullGuid(CheckMatch(Expense, Expense.SystemId, WorkDate(), 20, ReceiptSuffix)), 'A selected expense paid with a blocked card must not fit a receipt.');
        end;
    end;

    [Test]
    procedure SharedReceiptSuffixSelectsOnlyUnblockedCard()
    var
        CorpCard: Record "EA Corp Card";
        BlockedCardExpense: Record Expense;
        ActiveCardExpense: Record Expense;
    begin
        // [SCENARIO] A blocked card sharing an active card's suffix cannot be selected by receipt matching.
        Initialize();

        // [GIVEN] Two otherwise identical expenses use cards sharing a suffix, and the first card is then blocked.
        CreateCardExpense(BlockedCardExpense, 'CORPCARD-0001', WorkDate(), 'CONTOSO COFFEE');
        CreateCardExpense(ActiveCardExpense, CreateAdditionalCard('CORPCARD-0001', '****0001'), WorkDate(), 'CONTOSO COFFEE');
        CorpCard.Get('CORPCARD-0001');
        CorpCard.Blocked := true;
        CorpCard.Modify(true);

        // [WHEN] A receipt with that suffix and an unrelated merchant is matched or checked against either expense.
        // [THEN] Only the active card's expense matches; the blocked card cannot prove payment.
        Assert.AreEqual(ActiveCardExpense.SystemId, FindMatch(BlockedCardExpense, WorkDate(), 20, 'UNRELATED MERCHANT', '0001'), 'The shared suffix must select only the active card expense.');
        Assert.IsTrue(IsNullGuid(CheckMatch(BlockedCardExpense, BlockedCardExpense.SystemId, WorkDate(), 20, '0001')), 'The shared suffix must not validate the blocked card expense.');
        Assert.AreEqual(ActiveCardExpense.SystemId, CheckMatch(ActiveCardExpense, ActiveCardExpense.SystemId, WorkDate(), 20, '0001'), 'The shared suffix must still validate the active card expense.');
    end;

    [Test]
    procedure MerchantMatchingSkipsBlockedAndMissingCards()
    var
        CorpCard: Record "EA Corp Card";
        BlockedCardExpense: Record Expense;
        ActiveCardExpense: Record Expense;
        MissingCardExpense: Record Expense;
        MissingCardId: Code[50];
    begin
        // [SCENARIO] Merchant-based matching selects only expenses whose referenced card exists and is unblocked.
        Initialize();

        // [GIVEN] Otherwise identical expenses reference a blocked card, an active card, and a card that no longer exists.
        CreateCardExpense(BlockedCardExpense, 'CORPCARD-0001', WorkDate(), 'CONTOSO COFFEE');
        CreateCardExpense(ActiveCardExpense, CreateAdditionalCard('CORPCARD-0001', '****0002'), WorkDate(), 'CONTOSO COFFEE');
        MissingCardId := CreateAdditionalCard('CORPCARD-0001', '****0003');
        CreateCardExpense(MissingCardExpense, MissingCardId, WorkDate(), 'CONTOSO COFFEE');
        CorpCard.Get('CORPCARD-0001');
        CorpCard.Blocked := true;
        CorpCard.Modify(true);
        CorpCard.Get(MissingCardId);
        CorpCard.Delete(false);

        // [WHEN] A receipt without card digits is matched or checked against the candidate expenses.
        // [THEN] Only the expense with an existing, unblocked card is eligible.
        Assert.AreEqual(ActiveCardExpense.SystemId, FindMatch(BlockedCardExpense, WorkDate(), 20), 'Merchant matching must skip blocked and missing cards.');
        Assert.IsTrue(IsNullGuid(CheckMatch(BlockedCardExpense, BlockedCardExpense.SystemId, WorkDate(), 20)), 'A blocked card must not validate through merchant-based fallback.');
        Assert.IsTrue(IsNullGuid(CheckMatch(MissingCardExpense, MissingCardExpense.SystemId, WorkDate(), 20)), 'A missing card must not validate through merchant-based fallback.');
        Assert.AreEqual(ActiveCardExpense.SystemId, CheckMatch(ActiveCardExpense, ActiveCardExpense.SystemId, WorkDate(), 20), 'An existing, unblocked card must remain eligible.');
    end;

    [Test]
    procedure MerchantMatchingPreservesHistoricalCardUser()
    var
        CorpCard: Record "EA Corp Card";
        OtherCorpCard: Record "EA Corp Card";
        Expense: Record Expense;
    begin
        // [SCENARIO] Merchant matching uses the expense's user even if its card is subsequently assigned to another user.
        Initialize();

        // [GIVEN] An expense's unblocked card is reassigned after the expense was created.
        CreateCardExpense(Expense, 'CORPCARD-0001', WorkDate(), 'CONTOSO COFFEE');
        CorpCard.Get('CORPCARD-0001');
        OtherCorpCard.Get('CORPCARD-0002');
        CorpCard."Expense User No." := OtherCorpCard."Expense User No.";
        CorpCard.Modify(true);

        // [WHEN] The original expense user matches or checks a receipt without card digits.
        // [THEN] The historical expense remains eligible through its referenced unblocked card.
        Assert.AreEqual(Expense.SystemId, FindMatch(Expense, WorkDate(), 20), 'Card reassignment must not hide an expense from its original user.');
        Assert.AreEqual(Expense.SystemId, CheckMatch(Expense, Expense.SystemId, WorkDate(), 20), 'The original user must still be able to check the historical expense.');
    end;

    [Test]
    procedure ReceiptMerchantMatchesStatementNameWithSuffix()
    var
        Expense: Record Expense;
    begin
        // [SCENARIO] A receipt merchant name matches a statement merchant name that adds a location suffix.
        Initialize();

        // [GIVEN] A card expense of 20 whose statement merchant name has a location suffix.
        CreateCardExpense(Expense, 'CORPCARD-0001', WorkDate(), 'FOURTH COFFEE CANARY WHARF');

        // [WHEN] A receipt of 20 from Fourth Coffee is matched without card digits.
        // [THEN] The card expense is returned.
        Assert.AreEqual(Expense.SystemId, FindMatch(Expense, WorkDate(), 20, 'Fourth Coffee', ''), 'The merchant name with a suffix must match.');
    end;

    [Test]
    procedure CategoryCanBeSetOnCardExpenseWithoutChangingCardValues()
    var
        Expense: Record Expense;
        ExpenseCategory: Record "Expense Category";
        PaymentMethodCode: Code[10];
    begin
        // [SCENARIO] A pending card expense gets its category from the user; amount, currency, date and card payment come from the card and stay unchanged.
        Initialize();

        // [GIVEN] A card expense waiting for a receipt with a description, and an employee-paid category.
        CreateCardExpense(Expense, 'CORPCARD-0001', WorkDate(), 'CONTOSO COFFEE');
        Expense.Description := 'User description';
        Expense.Modify();
        PaymentMethodCode := Expense."Payment Method Code";
        LibraryExpense.CreateExpenseCategory(ExpenseCategory, ExpenseCategory."Reimbursement Type"::"Employee Paid", ExpenseCategory."Expense Detail Required"::" ");

        // [WHEN] The category is changed to an employee-paid category.
        Expense.Validate("Expense Category", ExpenseCategory.Code);
        Expense.Modify(true);

        // [THEN] The category is saved and the card values and the description are kept.
        Expense.Get(Expense."No.");
        Expense.TestField("Expense Category", ExpenseCategory.Code);
        Expense.TestField(Description, 'User description');
        Expense.TestField(Amount, 20);
        Expense.TestField("Currency Code", '');
        Expense.TestField("Expense Date", WorkDate());
        Expense.TestField("Reimbursement Type", Expense."Reimbursement Type"::"Credit Card");
        Expense.TestField("Payment Method Code", PaymentMethodCode);
    end;

    [Test]
    procedure ClearingCategoryOnManualExpenseKeepsCurrency()
    var
        Expense: Record Expense;
        CorpCard: Record "EA Corp Card";
        CurrencyCode: Code[10];
    begin
        // [SCENARIO] Clearing the category on a manual expense resets the amount but keeps the currency.
        Initialize();

        // [GIVEN] A manual expense of 20 in a foreign currency.
        CurrencyCode := LibraryERM.CreateCurrencyWithExchangeRate(WorkDate(), 2, 1);
        CorpCard.Get('CORPCARD-0001');
        LibraryExpense.CreateExpense(Expense, CorpCard."Expense User No.", 'AIRLINE', '', '', false, CurrencyCode, 20, false);

        // [WHEN] The category is cleared.
        Expense.Validate("Expense Category", '');
        Expense.Modify(true);

        // [THEN] The amount is reset and the currency is kept.
        Expense.Get(Expense."No.");
        Expense.TestField(Source, Expense.Source::Manual);
        Expense.TestField(Amount, 0);
        Expense.TestField("Currency Code", CurrencyCode);
    end;

    [Test]
    procedure CheckReturnsExpenseWhenReceiptFits()
    var
        Expense: Record Expense;
    begin
        // [SCENARIO] Checking a receipt against a given card expense returns that expense when the receipt fits it.
        Initialize();

        // [GIVEN] A card expense of 20 waiting for a receipt.
        CreateCardExpense(Expense, 'CORPCARD-0001', WorkDate(), 'CONTOSO COFFEE');

        // [WHEN] A receipt of 20 dated within the window is checked against the expense.
        // [THEN] The expense is returned.
        Assert.AreEqual(Expense.SystemId, CheckMatch(Expense, Expense.SystemId, WorkDate() + 2, 20), 'The receipt must fit the card expense.');
    end;

    [Test]
    procedure CheckReturnsEmptyWhenAmountDiffers()
    var
        Expense: Record Expense;
    begin
        // [SCENARIO] Checking a receipt with another amount against a given card expense returns no match.
        Initialize();

        // [GIVEN] A card expense of 20 waiting for a receipt.
        CreateCardExpense(Expense, 'CORPCARD-0001', WorkDate(), 'CONTOSO COFFEE');

        // [WHEN] A receipt of 21 is checked against the expense.
        // [THEN] No expense is returned.
        Assert.IsTrue(IsNullGuid(CheckMatch(Expense, Expense.SystemId, WorkDate(), 21)), 'A different amount must not fit.');
    end;

    [Test]
    procedure CheckReturnsEmptyForOtherUsersExpense()
    var
        Expense: Record Expense;
        OtherExpense: Record Expense;
    begin
        // [SCENARIO] A receipt cannot be checked against another expense user's card expense.
        Initialize();

        // [GIVEN] A card expense for the expense user and a card expense with the same values for another expense user.
        CreateCardExpense(Expense, 'CORPCARD-0001', WorkDate(), 'CONTOSO COFFEE');
        CreateCardExpense(OtherExpense, 'CORPCARD-0002', WorkDate(), 'CONTOSO COFFEE');

        // [WHEN] The receipt is checked for the expense user against the other user's expense.
        // [THEN] No expense is returned.
        Assert.IsTrue(IsNullGuid(CheckMatch(Expense, OtherExpense.SystemId, WorkDate(), 20)), 'Another user''s expense must not fit.');
    end;

    [Test]
    procedure ReceiptCardLast4SelectsExpensePaidWithThatCard()
    var
        Expense: Record Expense;
        OtherCardExpense: Record Expense;
    begin
        // [SCENARIO] When the receipt shows the card's last four digits, only expenses paid with a card ending in those digits match.
        Initialize();

        // [GIVEN] Two equal card expenses of the same expense user, paid with cards ending in 0001 and 7777.
        CreateCardExpense(Expense, 'CORPCARD-0001', WorkDate(), 'CONTOSO COFFEE');
        CreateCardExpense(OtherCardExpense, CreateAdditionalCard('CORPCARD-0001', '****7777'), WorkDate(), 'CONTOSO COFFEE');

        // [WHEN] The receipt is matched with card last four digits 7777.
        // [THEN] The expense paid with the card ending in 7777 is returned.
        Assert.AreEqual(OtherCardExpense.SystemId, FindMatch(Expense, WorkDate(), 20, '7777'), 'The expense paid with the receipt card must match.');
    end;

    [Test]
    procedure ReceiptCardLast4OfNoUserCardDoesNotMatch()
    var
        Expense: Record Expense;
    begin
        // [SCENARIO] A receipt paid with a card the expense user does not have matches no expense.
        Initialize();

        // [GIVEN] A card expense paid with the card ending in 0001.
        CreateCardExpense(Expense, 'CORPCARD-0001', WorkDate(), 'CONTOSO COFFEE');

        // [WHEN] The receipt is matched with card last four digits 9999.
        // [THEN] No expense is returned.
        Assert.IsTrue(IsNullGuid(FindMatch(Expense, WorkDate(), 20, '9999')), 'Another card must not match.');
    end;

    [Test]
    procedure ReceiptInvalidCardLast4IsIgnored()
    var
        Expense: Record Expense;
    begin
        // [SCENARIO] Card digits that are not exactly four digits are ignored.
        Initialize();

        // [GIVEN] A card expense paid with the card ending in 0001.
        CreateCardExpense(Expense, 'CORPCARD-0001', WorkDate(), 'CONTOSO COFFEE');

        // [WHEN] The receipt is matched with card last four digits 12A4.
        // [THEN] The card expense is returned.
        Assert.AreEqual(Expense.SystemId, FindMatch(Expense, WorkDate(), 20, '12A4'), 'Invalid card digits must be ignored.');
    end;

    [Test]
    procedure CheckReturnsExpenseWhenCardLast4Matches()
    var
        Expense: Record Expense;
    begin
        // [SCENARIO] Checking a receipt paid with the expense's card against that card expense returns the expense.
        Initialize();

        // [GIVEN] A card expense paid with the card ending in 0001.
        CreateCardExpense(Expense, 'CORPCARD-0001', WorkDate(), 'CONTOSO COFFEE');

        // [WHEN] A receipt with card last four digits 0001 is checked against the expense.
        // [THEN] The expense is returned.
        Assert.AreEqual(Expense.SystemId, CheckMatch(Expense, Expense.SystemId, WorkDate(), 20, '0001'), 'The receipt paid with the expense card must fit.');
    end;

    [Test]
    procedure CheckReturnsEmptyWhenCardLast4Differs()
    var
        Expense: Record Expense;
    begin
        // [SCENARIO] Checking a receipt paid with another card of the same expense user against a given card expense returns no match.
        Initialize();

        // [GIVEN] A card expense paid with the card ending in 0001 and another card of the same expense user ending in 7777.
        CreateCardExpense(Expense, 'CORPCARD-0001', WorkDate(), 'CONTOSO COFFEE');
        CreateAdditionalCard('CORPCARD-0001', '****7777');

        // [WHEN] A receipt with card last four digits 7777 is checked against the expense.
        // [THEN] No expense is returned.
        Assert.IsTrue(IsNullGuid(CheckMatch(Expense, Expense.SystemId, WorkDate(), 20, '7777')), 'A receipt paid with another card must not fit.');
    end;

    [Test]
    procedure OpenCardExpenseWithoutCategoryCanBeAddedToReport()
    var
        Expense: Record Expense;
        ExpenseReportLine: Record "Expense Report Line";
    begin
        // [SCENARIO] A card expense from a transaction is added to a report while it is still open and has no category.
        Initialize();

        // [GIVEN] An open card expense without a category.
        CreateCardExpense(Expense, 'CORPCARD-0001', WorkDate(), 'CONTOSO COFFEE');
        ClearCategory(Expense);
        Expense.CalcFields("Card Expense Awaiting Report");
        Expense.TestField("Card Expense Awaiting Report", true);

        // [WHEN] The card-specific add releases and adds the expense in one operation.
        AddCardExpenseToReport(Expense, ExpenseReportLine);

        // [THEN] The line has the card values, and the expense is submitted and no longer pending.
        ExpenseReportLine.TestField(Amount, 20);
        ExpenseReportLine.TestField("Credit Card Feed No.", Expense."Credit Card Feed No.");
        Expense.Get(Expense."No.");
        Expense.TestField(Status, Expense.Status::Submitted);
        Expense.CalcFields("Card Expense Awaiting Report");
        Expense.TestField("Card Expense Awaiting Report", false);
    end;

    [Test]
    procedure CategoryChangeOnLinkedManualExpenseKeepsDescription()
    var
        Expense: Record Expense;
        ExpenseCategory: Record "Expense Category";
    begin
        // [SCENARIO] A manual expense matched to a card transaction is treated as a card expense, so its description survives a category change.
        Initialize();

        // [GIVEN] A manual expense with a description, matched to a card transaction, and another category.
        CreateLinkedManualExpense(Expense);
        Expense.Description := 'User description';
        Expense.Modify();
        LibraryExpense.CreateExpenseCategory(ExpenseCategory, ExpenseCategory."Reimbursement Type"::"Employee Paid", ExpenseCategory."Expense Detail Required"::" ");

        // [WHEN] The category is changed.
        Expense.Validate("Expense Category", ExpenseCategory.Code);
        Expense.Modify(true);

        // [THEN] The category is saved and the description is kept.
        Expense.Get(Expense."No.");
        Expense.TestField("Expense Category", ExpenseCategory.Code);
        Expense.TestField(Description, 'User description');
    end;

    [Test]
    procedure RemovingCardLineLeavesCardExpenseReleased()
    var
        Expense: Record Expense;
        ExpenseReportLine: Record "Expense Report Line";
    begin
        // [SCENARIO] Removing a card line keeps the expense released and linked for another report.
        Initialize();

        // [GIVEN] A card expense on a report.
        CreateCardExpense(Expense, 'CORPCARD-0001', WorkDate(), 'CONTOSO COFFEE');
        AddCardExpenseToReport(Expense, ExpenseReportLine);

        // [WHEN] The line is deleted.
        ExpenseReportLine.Delete(true);

        // [THEN] The released expense is off-report, still linked to the transaction and awaiting another report.
        Expense.Get(Expense."No.");
        Expense.TestField(Status, Expense.Status::Released);
        Expense.TestField("Expense Report No.", '');
        Expense.TestField("Credit Card Feed No.", ExpenseReportLine."Credit Card Feed No.");
        Expense.CalcFields("Card Expense Awaiting Report");
        Expense.TestField("Card Expense Awaiting Report", true);
    end;

    [Test]
    procedure CardExpenseCannotBeDeleted()
    var
        Expense: Record Expense;
    begin
        // [SCENARIO] An expense linked to a card transaction cannot be deleted.
        Initialize();

        // [GIVEN] A card expense.
        CreateCardExpense(Expense, 'CORPCARD-0001', WorkDate(), 'CONTOSO COFFEE');

        // [WHEN] The expense is deleted.
        asserterror Expense.Delete(true);

        // [THEN] An error says it is linked to a card transaction.
        Assert.ExpectedError(StrSubstNo(CannotDeleteFeedLinkedExpenseErr, Expense."No.", Expense."Credit Card Feed No."));
    end;

    [Test]
    procedure ApplyReceiptDataFillsEmptyFieldsOnExpenseAndLine()
    var
        Expense: Record Expense;
        ExpenseReportLine: Record "Expense Report Line";
        ExpenseCategory: Record "Expense Category";
        CardReceiptData: Record "EA Card Receipt Data";
        ExpenseParticipant: Record "Expense Participant";
        ExpenseReportLineParticip: Record "Expense Report Line Particip.";
    begin
        // [SCENARIO] Applying receipt data to a card line attaches the receipt to the expense and the line, and fills only empty fields.
        Initialize();

        // [GIVEN] A card expense with a participants category on an open report, with a justification entered by the user on the line.
        CreateCardExpense(Expense, 'CORPCARD-0001', WorkDate(), 'CONTOSO COFFEE');
        LibraryExpense.CreateExpenseCategory(ExpenseCategory, ExpenseCategory."Reimbursement Type"::"Employee Paid", ExpenseCategory."Expense Detail Required"::Participants);
        Expense.Validate("Expense Category", ExpenseCategory.Code);
        Expense.Modify(true);
        AddCardExpenseToReport(Expense, ExpenseReportLine);
        ExpenseReportLine.Validate(Justification, 'User justification');
        ExpenseReportLine.Modify(true);

        // [GIVEN] Receipt data with a justification, a merchant VAT registration number, a different amount and a participant.
        CreateCardReceiptData(CardReceiptData, Expense);
        CardReceiptData.Justification := 'Receipt justification';
        CardReceiptData."Merchant VAT Registration No." := 'DK12345678';
        CardReceiptData.Modify();
        AddCardReceiptParticipant(CardReceiptData, 'Jane Doe');

        // [WHEN] The receipt data is applied.
        CardReceiptDataApply.Apply(CardReceiptData);

        // [THEN] The expense gets the receipt and the receipt values, and keeps its card amount and status.
        Expense.Get(Expense."No.");
        Expense.TestField(Status, Expense.Status::Submitted);
        Expense.TestField(Amount, 20);
        Expense.TestField("Receipt Attached", true);
        Expense.TestField(Justification, 'Receipt justification');
        Expense.TestField("Merchant VAT Registration No.", 'DK12345678');
        Assert.AreEqual(1, CountAttachments(Database::Expense, Expense."No.", 0), 'The receipt must be attached to the expense.');
        ExpenseParticipant.SetRange("Expense No.", Expense."No.");
        Assert.AreEqual(1, ExpenseParticipant.Count(), 'The participant must be added to the expense.');

        // [THEN] The line gets the receipt and the empty fields, and keeps the user's justification and the card amount.
        ExpenseReportLine.Get(ExpenseReportLine."Document No.", ExpenseReportLine."Line No.");
        ExpenseReportLine.TestField(Amount, 20);
        ExpenseReportLine.TestField("Receipt Attached", true);
        ExpenseReportLine.TestField(Justification, 'User justification');
        ExpenseReportLine.TestField("Merchant VAT Registration No.", 'DK12345678');
        Assert.AreEqual(1, CountAttachments(Database::"Expense Report Line", ExpenseReportLine."Document No.", ExpenseReportLine."Line No."), 'The receipt must be attached to the line.');
        ExpenseReportLineParticip.SetRange("Expense Report No.", ExpenseReportLine."Document No.");
        ExpenseReportLineParticip.SetRange("Expense Report Line No.", ExpenseReportLine."Line No.");
        Assert.AreEqual(1, ExpenseReportLineParticip.Count(), 'The participant must be added to the line.');

        // [THEN] The receipt data is deleted.
        Assert.IsFalse(CardReceiptData.Get(CardReceiptData.Id), 'The receipt data must be deleted after it is applied.');
    end;

    [Test]
    procedure ReceiptDataCannotBeAppliedAgainToSubmittedExpense()
    var
        Expense: Record Expense;
        ExpenseReportLine: Record "Expense Report Line";
        CardReceiptData: Record "EA Card Receipt Data";
        RetryCardReceiptData: Record "EA Card Receipt Data";
    begin
        // [SCENARIO] The missing-receipt exception cannot be used again after a receipt has been applied.
        Initialize();

        CreateCardExpense(Expense, 'CORPCARD-0001', WorkDate(), 'CONTOSO COFFEE');
        AddCardExpenseToReport(Expense, ExpenseReportLine);
        CreateCardReceiptData(CardReceiptData, Expense);
        CardReceiptDataApply.Apply(CardReceiptData);
        CreateCardReceiptData(RetryCardReceiptData, Expense);
        Commit();

        asserterror CardReceiptDataApply.Apply(RetryCardReceiptData);

        Assert.ExpectedError(StrSubstNo(NotWaitingForReceiptErr, Expense."No."));
        Expense.Get(Expense."No.");
        Expense.TestField(Status, Expense.Status::Submitted);
        Assert.AreEqual(1, CountAttachments(Database::Expense, Expense."No.", 0), 'The expense must keep its single receipt.');
        Assert.AreEqual(1, CountAttachments(Database::"Expense Report Line", ExpenseReportLine."Document No.", ExpenseReportLine."Line No."), 'The line must keep its single receipt.');
    end;

    [Test]
    procedure AppliedCardReceiptCanBeReplacedAfterManualReopen()
    var
        Expense: Record Expense;
        ExpenseReportLine: Record "Expense Report Line";
        CardReceiptData: Record "EA Card Receipt Data";
        DocumentAttachment: Record "Document Attachment";
        ReplacedAttachment: Record "Document Attachment";
        ReleaseExpenseDocument: Codeunit "Release Expense Document";
        ReplacementInStream: InStream;
        OriginalReceiptId: Guid;
    begin
        // [SCENARIO] A receipt follows the normal attachment rules once its expense is open and no longer on a report.
        Initialize();

        CreateCardExpense(Expense, 'CORPCARD-0001', WorkDate(), 'CONTOSO COFFEE');
        AddCardExpenseToReport(Expense, ExpenseReportLine);
        CreateCardReceiptData(CardReceiptData, Expense);
        CardReceiptDataApply.Apply(CardReceiptData);
        Expense.Get(Expense."No.");
        Expense.TestField(Status, Expense.Status::Submitted);

        ExpenseReportLine.Delete(true);
        Expense.Get(Expense."No.");
        Expense.TestField(Status, Expense.Status::Released);
        Expense.TestField("Expense Report No.", '');
        DocumentAttachment.SetRange("Table ID", Database::Expense);
        DocumentAttachment.SetRange("No.", Expense."No.");
        DocumentAttachment.FindFirst();
        Commit();
        asserterror DocumentAttachment.Delete(true);
        Assert.ExpectedError(StrSubstNo(OpenExpenseAttachmentErr, ExpenseReportLine.FieldCaption("Expense No."), Expense."No.", Expense.FieldCaption(Status)));

        DocumentAttachment.FindFirst();
        OriginalReceiptId := DocumentAttachment."Document Reference ID".MediaId();
        Expense.Get(Expense."No.");
        ReleaseExpenseDocument.PerformManualReopen(Expense);
        CreateCardReceiptData(CardReceiptData, Expense);
        CardReceiptData.CalcFields("Attachment Content");
        CardReceiptData."Attachment Content".CreateInStream(ReplacementInStream);
        DocumentAttachment.ImportFromStream(ReplacementInStream, 'replacement.pdf');
        DocumentAttachment.Validate("File Name", 'replacement');
        DocumentAttachment.Modify(true);

        ReplacedAttachment.CopyFilters(DocumentAttachment);
        ReplacedAttachment.FindFirst();
        ReplacedAttachment.TestField("File Name", 'replacement');
        Assert.AreNotEqual(OriginalReceiptId, ReplacedAttachment."Document Reference ID".MediaId(), 'The open expense must store the replacement receipt.');
        DocumentAttachment.Delete(true);

        Expense.Get(Expense."No.");
        Expense.TestField(Status, Expense.Status::Open);
        Expense.TestField("Receipt Attached", false);
        Assert.AreEqual(0, CountAttachments(Database::Expense, Expense."No.", 0), 'The open expense must allow its receipt to be deleted.');
    end;

    [Test]
    procedure ApplyReceiptDataAddsItemizationToLineWhenCategoryDoesNotRequireIt()
    var
        Expense: Record Expense;
        ExpenseReportLine: Record "Expense Report Line";
        ExpenseCategory: Record "Expense Category";
        ExpenseSubcategory: Record "Expense Subcategory";
        CardReceiptData: Record "EA Card Receipt Data";
        ExpenseItemization: Record "Expense Itemization";
        ExpenseReportLineItem: Record "Expense Report Line Item";
    begin
        // [SCENARIO] Itemization from the receipt is added to the line even when it doesn't add up to the card amount, and to the expense only when its category requires it.
        Initialize();

        // [GIVEN] A card expense without a category on an open report.
        CreateCardExpense(Expense, 'CORPCARD-0001', WorkDate(), 'CONTOSO COFFEE');
        ClearCategory(Expense);
        AddCardExpenseToReport(Expense, ExpenseReportLine);

        // [GIVEN] Receipt data with a category that doesn't require itemization, and an item of 15 that doesn't add up to the card amount of 20.
        LibraryExpense.CreateExpenseCategory(ExpenseCategory, ExpenseCategory."Reimbursement Type"::"Employee Paid", ExpenseCategory."Expense Detail Required"::" ");
        LibraryExpense.CreateExpenseSubCategory(ExpenseSubcategory, ExpenseCategory.Code, true);
        CreateCardReceiptData(CardReceiptData, Expense);
        CardReceiptData."Expense Category" := ExpenseCategory.Code;
        CardReceiptData.Modify();
        AddCardReceiptItem(CardReceiptData, ExpenseSubcategory.Code, 15);

        // [WHEN] The receipt data is applied.
        CardReceiptDataApply.Apply(CardReceiptData);

        // [THEN] The line has the category, the card amount and the item.
        ExpenseReportLine.Get(ExpenseReportLine."Document No.", ExpenseReportLine."Line No.");
        ExpenseReportLine.TestField("Expense Category", ExpenseCategory.Code);
        ExpenseReportLine.TestField(Amount, 20);
        ExpenseReportLineItem.SetRange("Expense Report No.", ExpenseReportLine."Document No.");
        ExpenseReportLineItem.SetRange("Expense Report Line No.", ExpenseReportLine."Line No.");
        Assert.AreEqual(1, ExpenseReportLineItem.Count(), 'The item must be added to the line.');

        // [THEN] The expense has the category but no itemization.
        Expense.Get(Expense."No.");
        Expense.TestField("Expense Category", ExpenseCategory.Code);
        ExpenseItemization.SetRange("Expense No.", Expense."No.");
        Assert.IsTrue(ExpenseItemization.IsEmpty(), 'The expense must not get itemization its category does not require.');
    end;

    [Test]
    procedure ApplyReceiptDataFillingCategoryKeepsParticipantsAndDescription()
    var
        Expense: Record Expense;
        ExpenseReportLine: Record "Expense Report Line";
        ExpenseCategory: Record "Expense Category";
        CardReceiptData: Record "EA Card Receipt Data";
        ExpenseParticipant: Record "Expense Participant";
        ExpenseReportLineParticip: Record "Expense Report Line Particip.";
    begin
        // [SCENARIO] When the receipt fills a missing participants category, the participants and the description the user entered are kept.
        Initialize();

        // [GIVEN] A card expense without a category, with a description and a participant, on an open report.
        CreateCardExpense(Expense, 'CORPCARD-0001', WorkDate(), 'CONTOSO COFFEE');
        ClearCategory(Expense);
        Expense.Description := 'User description';
        Expense.Modify();
        ExpenseParticipant.Init();
        ExpenseParticipant."Expense No." := Expense."No.";
        ExpenseParticipant."Line No." := 10000;
        ExpenseParticipant."Participant Type" := ExpenseParticipant."Participant Type"::External;
        ExpenseParticipant."Participant Name" := 'John Smith';
        ExpenseParticipant.Insert(true);
        AddCardExpenseToReport(Expense, ExpenseReportLine);

        // [GIVEN] Receipt data with a participants category and another participant.
        LibraryExpense.CreateExpenseCategory(ExpenseCategory, ExpenseCategory."Reimbursement Type"::"Employee Paid", ExpenseCategory."Expense Detail Required"::Participants);
        CreateCardReceiptData(CardReceiptData, Expense);
        CardReceiptData."Expense Category" := ExpenseCategory.Code;
        CardReceiptData.Modify();
        AddCardReceiptParticipant(CardReceiptData, 'Jane Doe');

        // [WHEN] The receipt data is applied.
        CardReceiptDataApply.Apply(CardReceiptData);

        // [THEN] The expense has the category, keeps its description and keeps only the user's participant.
        Expense.Get(Expense."No.");
        Expense.TestField("Expense Category", ExpenseCategory.Code);
        Expense.TestField(Description, 'User description');
        ExpenseParticipant.SetRange("Expense No.", Expense."No.");
        Assert.AreEqual(1, ExpenseParticipant.Count(), 'The expense must keep only the user''s participant.');
        ExpenseParticipant.FindFirst();
        ExpenseParticipant.TestField("Participant Name", 'John Smith');
        ExpenseParticipant.TestField("Expense Category Code", ExpenseCategory.Code);

        // [THEN] The line has the category, keeps its description and keeps only the user's participant.
        ExpenseReportLine.Get(ExpenseReportLine."Document No.", ExpenseReportLine."Line No.");
        ExpenseReportLine.TestField("Expense Category", ExpenseCategory.Code);
        ExpenseReportLine.TestField(Description, 'User description');
        ExpenseReportLineParticip.SetRange("Expense Report No.", ExpenseReportLine."Document No.");
        ExpenseReportLineParticip.SetRange("Expense Report Line No.", ExpenseReportLine."Line No.");
        Assert.AreEqual(1, ExpenseReportLineParticip.Count(), 'The line must keep only the user''s participant.');
        ExpenseReportLineParticip.FindFirst();
        ExpenseReportLineParticip.TestField("Participant Name", 'John Smith');
        ExpenseReportLineParticip.TestField("Expense Category Code", ExpenseCategory.Code);
    end;

    [Test]
    procedure ApplyReceiptDataFillingNonParticipantCategoryRemovesParticipants()
    var
        Expense: Record Expense;
        ExpenseReportLine: Record "Expense Report Line";
        ExpenseCategory: Record "Expense Category";
        CardReceiptData: Record "EA Card Receipt Data";
        ExpenseParticipant: Record "Expense Participant";
        ExpenseReportLineParticip: Record "Expense Report Line Particip.";
    begin
        // [SCENARIO] When the receipt fills a missing category that doesn't use participants, the participants are removed like on a manual category change.
        Initialize();

        // [GIVEN] A card expense without a category and with a participant, on an open report.
        CreateCardExpense(Expense, 'CORPCARD-0001', WorkDate(), 'CONTOSO COFFEE');
        ClearCategory(Expense);
        ExpenseParticipant.Init();
        ExpenseParticipant."Expense No." := Expense."No.";
        ExpenseParticipant."Line No." := 10000;
        ExpenseParticipant."Participant Type" := ExpenseParticipant."Participant Type"::External;
        ExpenseParticipant."Participant Name" := 'John Smith';
        ExpenseParticipant.Insert(true);
        AddCardExpenseToReport(Expense, ExpenseReportLine);

        // [GIVEN] Receipt data with a category without required details and another participant.
        LibraryExpense.CreateExpenseCategory(ExpenseCategory, ExpenseCategory."Reimbursement Type"::"Employee Paid", ExpenseCategory."Expense Detail Required"::" ");
        CreateCardReceiptData(CardReceiptData, Expense);
        CardReceiptData."Expense Category" := ExpenseCategory.Code;
        CardReceiptData.Modify();
        AddCardReceiptParticipant(CardReceiptData, 'Jane Doe');

        // [WHEN] The receipt data is applied.
        CardReceiptDataApply.Apply(CardReceiptData);

        // [THEN] The expense and the line have the category and no participants.
        Expense.Get(Expense."No.");
        Expense.TestField("Expense Category", ExpenseCategory.Code);
        ExpenseParticipant.SetRange("Expense No.", Expense."No.");
        Assert.RecordIsEmpty(ExpenseParticipant);
        ExpenseReportLine.Get(ExpenseReportLine."Document No.", ExpenseReportLine."Line No.");
        ExpenseReportLine.TestField("Expense Category", ExpenseCategory.Code);
        ExpenseReportLineParticip.SetRange("Expense Report No.", ExpenseReportLine."Document No.");
        ExpenseReportLineParticip.SetRange("Expense Report Line No.", ExpenseReportLine."Line No.");
        Assert.RecordIsEmpty(ExpenseReportLineParticip);
    end;

    [Test]
    procedure ApplyReceiptDataDoesNotAddParticipantsForCategoryWithoutParticipants()
    var
        Expense: Record Expense;
        ExpenseReportLine: Record "Expense Report Line";
        ExpenseCategory: Record "Expense Category";
        CardReceiptData: Record "EA Card Receipt Data";
        ExpenseParticipant: Record "Expense Participant";
        ExpenseReportLineParticip: Record "Expense Report Line Particip.";
    begin
        // [SCENARIO] The receipt's participants are not added when the category doesn't use participants, like itemization for a category that isn't itemized.
        Initialize();

        // [GIVEN] A card expense without a category and without participants, on an open report.
        CreateCardExpense(Expense, 'CORPCARD-0001', WorkDate(), 'CONTOSO COFFEE');
        ClearCategory(Expense);
        AddCardExpenseToReport(Expense, ExpenseReportLine);

        // [GIVEN] Receipt data with a category without required details and a participant.
        LibraryExpense.CreateExpenseCategory(ExpenseCategory, ExpenseCategory."Reimbursement Type"::"Employee Paid", ExpenseCategory."Expense Detail Required"::" ");
        CreateCardReceiptData(CardReceiptData, Expense);
        CardReceiptData."Expense Category" := ExpenseCategory.Code;
        CardReceiptData.Modify();
        AddCardReceiptParticipant(CardReceiptData, 'Jane Doe');

        // [WHEN] The receipt data is applied.
        CardReceiptDataApply.Apply(CardReceiptData);

        // [THEN] The expense and the line have the category and no participants.
        Expense.Get(Expense."No.");
        Expense.TestField("Expense Category", ExpenseCategory.Code);
        ExpenseParticipant.SetRange("Expense No.", Expense."No.");
        Assert.RecordIsEmpty(ExpenseParticipant);
        ExpenseReportLine.Get(ExpenseReportLine."Document No.", ExpenseReportLine."Line No.");
        ExpenseReportLineParticip.SetRange("Expense Report No.", ExpenseReportLine."Document No.");
        ExpenseReportLineParticip.SetRange("Expense Report Line No.", ExpenseReportLine."Line No.");
        Assert.RecordIsEmpty(ExpenseReportLineParticip);
    end;

    [Test]
    procedure ApplyReceiptDataToCardExpenseNotOnReport()
    var
        Expense: Record Expense;
        CardReceiptData: Record "EA Card Receipt Data";
    begin
        // [SCENARIO] Receipt data can be applied to a card expense that is not on a report yet.
        Initialize();

        // [GIVEN] An open card expense not on a report, and receipt data with a justification.
        CreateCardExpense(Expense, 'CORPCARD-0001', WorkDate(), 'CONTOSO COFFEE');
        CreateCardReceiptData(CardReceiptData, Expense);
        CardReceiptData.Justification := 'Receipt justification';
        CardReceiptData.Modify();

        // [WHEN] The receipt data is applied.
        CardReceiptDataApply.Apply(CardReceiptData);

        // [THEN] The expense stays open with the receipt and the justification.
        Expense.Get(Expense."No.");
        Expense.TestField(Status, Expense.Status::Open);
        Expense.TestField(Amount, 20);
        Expense.TestField("Receipt Attached", true);
        Expense.TestField(Justification, 'Receipt justification');
        Assert.AreEqual(1, CountAttachments(Database::Expense, Expense."No.", 0), 'The receipt must be attached to the expense.');
    end;

    [Test]
    procedure ApplyReceiptDataWithSeveralVATRatesAddsAllVATSpecs()
    var
        Expense: Record Expense;
        ExpenseReportLine: Record "Expense Report Line";
        CardReceiptData: Record "EA Card Receipt Data";
        ExpenseVATSpecification: Record "Expense VAT Specification";
        ExpenseReportLineVATSpec: Record "Expense Report Line VAT Spec.";
    begin
        // [SCENARIO] Applying receipt data with several VAT rates adds one VAT specification per rate to the expense and the line.
        Initialize();

        // [GIVEN] A card expense on an open report, and receipt data with a 7% and a 19% VAT line.
        CreateCardExpense(Expense, 'CORPCARD-0001', WorkDate(), 'CONTOSO HOTEL');
        AddCardExpenseToReport(Expense, ExpenseReportLine);
        CreateCardReceiptData(CardReceiptData, Expense);
        AddCardReceiptVATSpec(CardReceiptData, 1, 7, 9.35, 0.65);
        AddCardReceiptVATSpec(CardReceiptData, 2, 19, 8.4, 1.6);

        // [WHEN] The receipt data is applied.
        CardReceiptDataApply.Apply(CardReceiptData);

        // [THEN] The expense has both VAT specifications.
        ExpenseVATSpecification.SetRange("Expense No.", Expense."No.");
        Assert.RecordCount(ExpenseVATSpecification, 2);

        // [THEN] The line has both VAT specifications, each linked to the matching expense VAT specification.
        ExpenseReportLineVATSpec.SetRange("Document No.", ExpenseReportLine."Document No.");
        ExpenseReportLineVATSpec.SetRange("Document Line No.", ExpenseReportLine."Line No.");
        Assert.RecordCount(ExpenseReportLineVATSpec, 2);
        ExpenseReportLineVATSpec.FindSet();
        repeat
            ExpenseVATSpecification.Get(Expense."No.", ExpenseReportLineVATSpec."Source Spec Line No.");
            ExpenseVATSpecification.TestField("VAT %", ExpenseReportLineVATSpec."VAT %");
        until ExpenseReportLineVATSpec.Next() = 0;
    end;

    [Test]
    procedure ApplyReceiptDataConvertsVATSpecsToLCY()
    var
        Expense: Record Expense;
        ExpenseReportLine: Record "Expense Report Line";
        CardReceiptData: Record "EA Card Receipt Data";
        CurrencyExchangeRate: Record "Currency Exchange Rate";
        ExpenseVATSpecification: Record "Expense VAT Specification";
        ExpenseReportLineVATSpec: Record "Expense Report Line VAT Spec.";
        CorpCardTrans: Record "EA Corp Card Trans";
        CurrencyCode: Code[10];
        AmountLCY: Decimal;
        VATAmountLCY: Decimal;
    begin
        // [SCENARIO] VAT specifications applied to a foreign currency card expense and its line are converted to LCY with the currency factor.
        Initialize();

        // [GIVEN] A foreign currency card expense on an open report, and receipt data with a 19% VAT line.
        CurrencyCode := LibraryERM.CreateCurrencyWithExchangeRate(WorkDate(), 2, 1);
        CreateCardExpense(Expense, 'CORPCARD-0001', WorkDate(), 'CONTOSO HOTEL');
        Expense."Currency Code" := CurrencyCode;
        Expense."Currency Factor" := CurrencyExchangeRate.ExchangeRate(WorkDate(), CurrencyCode);
        Expense.Modify();
        CorpCardTrans.Get(Expense."Credit Card Feed No.");
        CorpCardTrans."Currency Code" := CurrencyCode;
        CorpCardTrans.Modify();
        AddCardExpenseToReport(Expense, ExpenseReportLine);
        ExpenseReportLine.TestField("Expense Currency Factor", Expense."Currency Factor");
        CreateCardReceiptData(CardReceiptData, Expense);
        AddCardReceiptVATSpec(CardReceiptData, 1, 19, 16.81, 3.19);
        // The VAT amount equals the calculated VAT, so the LCY VAT amount is calculated from the LCY amount, as on a manually entered line.
        AmountLCY := Round(20 / Expense."Currency Factor");
        VATAmountLCY := Round(AmountLCY * 19 / (100 + 19));

        // [WHEN] The receipt data is applied.
        CardReceiptDataApply.Apply(CardReceiptData);

        // [THEN] The LCY amounts of the expense VAT specification use the expense currency factor.
        ExpenseVATSpecification.SetRange("Expense No.", Expense."No.");
        ExpenseVATSpecification.FindFirst();
        ExpenseVATSpecification.TestField("Amount (LCY)", AmountLCY);
        ExpenseVATSpecification.TestField("VAT Amount (LCY)", VATAmountLCY);
        ExpenseVATSpecification.TestField("VAT Base Amount (LCY)", AmountLCY - VATAmountLCY);

        // [THEN] The line VAT specification has the same LCY amounts, using the line currency factor.
        ExpenseReportLineVATSpec.SetRange("Document No.", ExpenseReportLine."Document No.");
        ExpenseReportLineVATSpec.SetRange("Document Line No.", ExpenseReportLine."Line No.");
        ExpenseReportLineVATSpec.FindFirst();
        ExpenseReportLineVATSpec.TestField("Amount (LCY)", AmountLCY);
        ExpenseReportLineVATSpec.TestField("VAT Amount (LCY)", VATAmountLCY);
        ExpenseReportLineVATSpec.TestField("VAT Base Amount (LCY)", AmountLCY - VATAmountLCY);
    end;

    [Test]
    procedure ApplyReceiptDataWithVATSpecsRequiresCurrencyFactor()
    var
        Expense: Record Expense;
        CardReceiptData: Record "EA Card Receipt Data";
        CurrencyCode: Code[10];
    begin
        // [SCENARIO] VAT specifications are not applied to a foreign currency card expense without a currency factor, instead of being saved with zero LCY amounts.
        Initialize();

        // [GIVEN] A card expense in a foreign currency without a currency factor, and receipt data with a 19% VAT line.
        CurrencyCode := LibraryERM.CreateCurrencyWithExchangeRate(WorkDate(), 2, 1);
        CreateCardExpense(Expense, 'CORPCARD-0001', WorkDate(), 'CONTOSO HOTEL');
        Expense."Currency Code" := CurrencyCode;
        Expense."Currency Factor" := 0;
        Expense.Modify();
        CreateCardReceiptData(CardReceiptData, Expense);
        AddCardReceiptVATSpec(CardReceiptData, 1, 19, 16.81, 3.19);
        Commit();

        // [WHEN] The receipt data is applied.
        asserterror CardReceiptDataApply.Apply(CardReceiptData);

        // [THEN] The missing currency factor is reported.
        Assert.ExpectedError(StrSubstNo(CurrencyFactorRequiredErr, CurrencyCode));
    end;

    [Test]
    procedure ApplyReceiptDataToReleasedCardExpenseNotOnReport()
    var
        Expense: Record Expense;
        CardReceiptData: Record "EA Card Receipt Data";
        FeedNo: BigInteger;
        CardId: Code[50];
    begin
        // [SCENARIO] The missing receipt can be applied to a card expense that was released but not added to a report.
        Initialize();

        // [GIVEN] A categorized card expense with a user description, released through the standard flow and not on a report.
        CreateReleasedCardExpenseNotOnReport(Expense);
        Expense.TestField(Justification, '');
        FeedNo := Expense."Credit Card Feed No.";
        CardId := Expense."Corporate Card Id";

        // [GIVEN] Receipt data with a justification and another description.
        CreateCardReceiptData(CardReceiptData, Expense);
        CardReceiptData.Justification := 'Receipt justification';
        CardReceiptData.Description := 'Receipt description';
        CardReceiptData.Modify();

        // [WHEN] The receipt data is applied.
        CardReceiptDataApply.Apply(CardReceiptData);

        // [THEN] The expense stays released, off the report and on the same transaction, with one receipt.
        Expense.Get(Expense."No.");
        Expense.TestField(Status, Expense.Status::Released);
        Expense.TestField("Expense Report No.", '');
        Expense.TestField("Credit Card Feed No.", FeedNo);
        Expense.TestField("Corporate Card Id", CardId);
        Expense.TestField("Receipt Attached", true);
        Assert.AreEqual(1, CountAttachments(Database::Expense, Expense."No.", 0), 'The receipt must be attached to the expense once.');

        // [THEN] The empty justification is filled, and the user's description is kept.
        Expense.TestField(Justification, 'Receipt justification');
        Expense.TestField(Description, 'User description');
    end;

    [Test]
    procedure ReleasedCardExpenseGoesThroughReleaseChecksWhenReceiptIsApplied()
    var
        Expense: Record Expense;
        CorpCard: Record "EA Corp Card";
        CardReceiptData: Record "EA Card Receipt Data";
    begin
        // [SCENARIO] Receipt data applied to a released card expense must pass the release checks before the expense is released again.
        Initialize();

        // [GIVEN] A released card expense that is not on a report, whose card was blocked afterwards, and receipt data for it.
        CreateReleasedCardExpenseNotOnReport(Expense);
        CorpCard.Get(Expense."Corporate Card Id");
        CorpCard.Blocked := true;
        CorpCard.Modify();
        CreateCardReceiptData(CardReceiptData, Expense);
        CardReceiptData.Justification := 'Receipt justification';
        CardReceiptData.Modify();
        Commit();

        // [WHEN] The receipt data is applied.
        asserterror CardReceiptDataApply.Apply(CardReceiptData);

        // [THEN] The release check rejects the blocked card, and the expense stays released without the receipt or the justification.
        Assert.ExpectedTestFieldError(CorpCard.FieldCaption(Blocked), Format(false));
        Expense.Get(Expense."No.");
        Expense.TestField(Status, Expense.Status::Released);
        Expense.TestField("Receipt Attached", false);
        Expense.TestField(Justification, '');
    end;

    [Test]
    procedure ReceiptDataCannotBeStagedForLostReceiptCardExpenseNotOnReport()
    var
        Expense: Record Expense;
    begin
        // [SCENARIO] Receipt data can't be staged for a card expense with a lost receipt, because it is not waiting for a receipt.
        Initialize();

        // [GIVEN] A released card expense that is not on a report, with a lost receipt.
        CreateReleasedCardExpenseNotOnReport(Expense);
        Expense."No Receipt Type" := Expense."No Receipt Type"::"Lost Receipt";
        Expense.Modify();

        // [WHEN] Receipt data is staged for the expense.
        asserterror CardReceiptDataApply.GetCardExpense(Expense.SystemId, Expense);

        // [THEN] An error says the expense is not waiting for a receipt.
        Assert.ExpectedError(StrSubstNo(NotWaitingForReceiptErr, Expense."No."));
    end;

    [Test]
    procedure StagingReceiptDataReplacesOlderDataForSameExpense()
    var
        Expense: Record Expense;
        OtherExpense: Record Expense;
        OlderCardReceiptData: Record "EA Card Receipt Data";
        OtherCardReceiptData: Record "EA Card Receipt Data";
        CardReceiptData: Record "EA Card Receipt Data";
        CardReceiptVATSpec: Record "EA Card Receipt VAT Spec.";
    begin
        // [SCENARIO] Only the latest staged receipt data is kept per expense, so data left by a failed apply is removed.
        Initialize();

        // [GIVEN] Two card expenses, each with staged receipt data, and a VAT line on the first expense's data.
        CreateCardExpense(Expense, 'CORPCARD-0001', WorkDate(), 'CONTOSO HOTEL');
        CreateCardExpense(OtherExpense, 'CORPCARD-0001', WorkDate(), 'FABRIKAM TAXI');
        CreateCardReceiptData(OlderCardReceiptData, Expense);
        AddCardReceiptVATSpec(OlderCardReceiptData, 1, 19, 16.81, 3.19);
        CreateCardReceiptData(OtherCardReceiptData, OtherExpense);

        // [WHEN] New receipt data is staged for the first expense.
        CreateCardReceiptData(CardReceiptData, Expense);

        // [THEN] The older data and its VAT line are deleted, the new data is kept, and the other expense's data is untouched.
        AssertCardReceiptDataExists(OlderCardReceiptData.Id, false);
        CardReceiptVATSpec.SetRange("Receipt Data Id", OlderCardReceiptData.Id);
        Assert.RecordIsEmpty(CardReceiptVATSpec);
        AssertCardReceiptDataExists(CardReceiptData.Id, true);
        AssertCardReceiptDataExists(OtherCardReceiptData.Id, true);
    end;

    [Test]
    procedure ReceiptDataCannotBeAppliedToLostReceiptCardExpenseNotOnReport()
    var
        Expense: Record Expense;
        CardReceiptData: Record "EA Card Receipt Data";
    begin
        // [SCENARIO] A released card expense that is not on a report and has a lost receipt is not waiting for a receipt.
        Initialize();

        // [GIVEN] A released card expense that is not on a report, with a lost receipt, and receipt data for it.
        CreateReleasedCardExpenseNotOnReport(Expense);
        CreateCardReceiptData(CardReceiptData, Expense);
        Expense."No Receipt Type" := Expense."No Receipt Type"::"Lost Receipt";
        Expense.Modify();
        Commit();

        // [WHEN] The receipt data is applied.
        asserterror CardReceiptDataApply.Apply(CardReceiptData);

        // [THEN] An error says the expense is not waiting for a receipt, and nothing is attached.
        Assert.ExpectedError(StrSubstNo(NotWaitingForReceiptErr, Expense."No."));
        Expense.Get(Expense."No.");
        Expense.TestField(Status, Expense.Status::Released);
        Expense.TestField("Receipt Attached", false);
        Assert.AreEqual(0, CountAttachments(Database::Expense, Expense."No.", 0), 'No receipt must be attached to the expense.');
    end;

    [Test]
    procedure ReceiptDataCannotBeStagedForManualExpense()
    var
        Expense: Record Expense;
    begin
        // [SCENARIO] Receipt data is only for expenses created from a card transaction.
        Initialize();

        // [GIVEN] A manual expense linked to a card transaction.
        CreateLinkedManualExpense(Expense);

        // [WHEN] Receipt data is staged for it.
        asserterror CardReceiptDataApply.GetCardExpense(Expense.SystemId, Expense);

        // [THEN] An error says the expense was not created from a card transaction.
        Assert.ExpectedError(StrSubstNo(NotCardExpenseErr, Expense."No."));
    end;

    [Test]
    procedure ReceiptDataCannotBeAppliedWhenReportIsNotOpen()
    var
        Expense: Record Expense;
        ExpenseReportLine: Record "Expense Report Line";
        ExpenseReportHeader: Record "Expense Report Header";
        CardReceiptData: Record "EA Card Receipt Data";
    begin
        // [SCENARIO] Receipt data cannot be applied once the report of the card line is no longer open.
        Initialize();

        // [GIVEN] Receipt data for a card expense whose report was then released.
        CreateCardExpense(Expense, 'CORPCARD-0001', WorkDate(), 'CONTOSO COFFEE');
        AddCardExpenseToReport(Expense, ExpenseReportLine);
        Expense.Get(Expense."No.");
        CreateCardReceiptData(CardReceiptData, Expense);
        ExpenseReportHeader.Get(ExpenseReportLine."Document No.");
        ExpenseReportHeader.Status := ExpenseReportHeader.Status::Released;
        ExpenseReportHeader.Modify();

        // [WHEN] The receipt data is applied.
        asserterror CardReceiptDataApply.Apply(CardReceiptData);

        // [THEN] An error says the expense is not waiting for a receipt.
        Assert.ExpectedError(StrSubstNo(NotWaitingForReceiptErr, Expense."No."));
    end;

    [Test]
    procedure ReceiptDataCannotBeAppliedWithoutReceiptFile()
    var
        Expense: Record Expense;
        CardReceiptData: Record "EA Card Receipt Data";
    begin
        // [SCENARIO] Receipt data must include the receipt file.
        Initialize();

        // [GIVEN] Receipt data for a card expense without file content.
        CreateCardExpense(Expense, 'CORPCARD-0001', WorkDate(), 'CONTOSO COFFEE');
        CardReceiptData.Init();
        CardReceiptData."Expense SystemId" := Expense.SystemId;
        CardReceiptData."Expense No." := Expense."No.";
        CardReceiptData."File Name" := 'receipt.pdf';
        CardReceiptData.Insert(true);

        // [WHEN] The receipt data is applied.
        asserterror CardReceiptDataApply.Apply(CardReceiptData);

        // [THEN] An error asks for the receipt file.
        Assert.ExpectedError(ReceiptRequiredErr);
    end;

    [Test]
    procedure CardLineWaitingForReceiptSkipsReceiptRules()
    var
        Expense: Record Expense;
        ExpenseReportLine: Record "Expense Report Line";
        ExpenseRuleValidation: Codeunit "Expense Rule Validation";
    begin
        // [SCENARIO] A card expense and line waiting for a receipt are not checked for the receipt number.
        Initialize();
        EnableReceiptNoRule();

        // [GIVEN] A card expense without receipt on an open report.
        CreateCardExpense(Expense, 'CORPCARD-0001', WorkDate(), 'CONTOSO COFFEE');
        AddCardExpenseToReport(Expense, ExpenseReportLine);

        // [WHEN] The expense and the line are validated against the rules.
        ExpenseRuleValidation.ValidateExpenseAgainstRule(Expense);
        ExpenseRuleValidation.ValidateExpenseReportLineAgainstRule(ExpenseReportLine);

        // [THEN] Neither has the receipt number violation, and the missing receipt is not reported when the category doesn't enforce it.
        Assert.IsFalse(HasExpenseViolation(Expense, StrSubstNo(ReceiptNoMandatoryOnExpenseErr, Expense."No.")), 'A card expense waiting for a receipt must not require a receipt number.');
        Assert.IsFalse(HasLineViolation(ExpenseReportLine, StrSubstNo(ReceiptNoMandatoryOnReportLineErr, ExpenseReportLine."Document No.", ExpenseReportLine."Line No.")), 'A card line waiting for a receipt must not require a receipt number.');
        Assert.IsFalse(HasExpenseViolation(Expense, StrSubstNo(ExpenseDocumentAttachmentMandatoryMsg, Expense."No.")), 'A card expense must report a missing receipt only when its category enforces it.');
        Assert.IsFalse(HasLineViolation(ExpenseReportLine, StrSubstNo(ERLDocumentAttachmentMandatoryMsg, ExpenseReportLine."Document No.", ExpenseReportLine."Line No.")), 'A card line must report a missing receipt only when its category enforces it.');
    end;

    [Test]
    procedure CardLineWaitingForReceiptSkipsItemizationTotal()
    var
        Expense: Record Expense;
        ExpenseReportLine: Record "Expense Report Line";
        ExpenseCategory: Record "Expense Category";
        ExpenseSubcategory: Record "Expense Subcategory";
        ExpenseRuleValidation: Codeunit "Expense Rule Validation";
    begin
        // [SCENARIO] The itemization total is checked on a card line only once it has a receipt.
        Initialize();
        EnableReceiptNoRule();

        // [GIVEN] A card line waiting for a receipt, with a category that requires itemization and no items.
        CreateCardExpense(Expense, 'CORPCARD-0001', WorkDate(), 'CONTOSO COFFEE');
        AddCardExpenseToReport(Expense, ExpenseReportLine);
        LibraryExpense.CreateExpenseCategory(ExpenseCategory, ExpenseCategory."Reimbursement Type"::"Employee Paid", ExpenseCategory."Expense Detail Required"::Itemize);
        LibraryExpense.CreateExpenseSubCategory(ExpenseSubcategory, ExpenseCategory.Code, true);
        ExpenseReportLine.Validate("Expense Category", ExpenseCategory.Code);
        ExpenseReportLine.Modify(true);

        // [WHEN] The line is validated against the rules.
        ExpenseRuleValidation.ValidateExpenseReportLineAgainstRule(ExpenseReportLine);

        // [THEN] The line has no itemization total violation.
        Assert.IsFalse(HasLineViolation(ExpenseReportLine, StrSubstNo(ItemizationTotalMismatchErr, 0, ExpenseReportLine.Amount)), 'A card line waiting for a receipt must not check the itemization total.');
    end;

    [Test]
    procedure CardLineWithReceiptChecksItemizationTotal()
    var
        Expense: Record Expense;
        ExpenseReportLine: Record "Expense Report Line";
        ExpenseCategory: Record "Expense Category";
        ExpenseSubcategory: Record "Expense Subcategory";
        ExpenseRuleValidation: Codeunit "Expense Rule Validation";
    begin
        // [SCENARIO] The itemization total is checked on a card line that has a receipt.
        Initialize();
        EnableReceiptNoRule();

        // [GIVEN] A card line with a receipt, with a category that requires itemization and no items.
        CreateCardExpense(Expense, 'CORPCARD-0001', WorkDate(), 'CONTOSO COFFEE');
        AddCardExpenseToReport(Expense, ExpenseReportLine);
        LibraryExpense.CreateExpenseCategory(ExpenseCategory, ExpenseCategory."Reimbursement Type"::"Employee Paid", ExpenseCategory."Expense Detail Required"::Itemize);
        LibraryExpense.CreateExpenseSubCategory(ExpenseSubcategory, ExpenseCategory.Code, true);
        ExpenseReportLine.Validate("Expense Category", ExpenseCategory.Code);
        ExpenseReportLine.Modify(true);
        ExpenseReportLine."Receipt Attached" := true;
        ExpenseReportLine.Modify();

        // [WHEN] The line is validated against the rules.
        ExpenseRuleValidation.ValidateExpenseReportLineAgainstRule(ExpenseReportLine);

        // [THEN] The line has the itemization total violation.
        Assert.IsTrue(HasLineViolation(ExpenseReportLine, StrSubstNo(ItemizationTotalMismatchErr, 0, ExpenseReportLine.Amount)), 'A card line with a receipt must check the itemization total.');
    end;

    [Test]
    procedure ReceiptAttachedDirectlyToCardLineRunsAllRules()
    var
        Expense: Record Expense;
        ExpenseReportLine: Record "Expense Report Line";
        DocumentAttachment: Record "Document Attachment";
        ExpenseRuleValidation: Codeunit "Expense Rule Validation";
        TempBlob: Codeunit "Temp Blob";
        LineRecordRef: RecordRef;
        ReceiptInStream: InStream;
        ReceiptOutStream: OutStream;
    begin
        // [SCENARIO] Attaching a receipt directly to a card line checks the line against all rules right away.
        Initialize();
        EnableReceiptNoRule();

        // [GIVEN] A card line waiting for a receipt on an open report.
        CreateCardExpense(Expense, 'CORPCARD-0001', WorkDate(), 'CONTOSO COFFEE');
        AddCardExpenseToReport(Expense, ExpenseReportLine);
        ExpenseRuleValidation.ValidateExpenseReportLineAgainstRule(ExpenseReportLine);

        // [WHEN] A receipt is attached directly to the line.
        TempBlob.CreateOutStream(ReceiptOutStream);
        ReceiptOutStream.WriteText('Receipt');
        TempBlob.CreateInStream(ReceiptInStream);
        LineRecordRef.GetTable(ExpenseReportLine);
        DocumentAttachment.InitFieldsFromRecRef(LineRecordRef);
        DocumentAttachment.SaveAttachmentFromStream(ReceiptInStream, LineRecordRef, 'receipt.txt');

        // [THEN] The missing receipt violation is gone and the receipt number rule applies.
        ExpenseReportLine.Get(ExpenseReportLine."Document No.", ExpenseReportLine."Line No.");
        ExpenseReportLine.TestField("Receipt Attached", true);
        Assert.IsFalse(HasLineViolation(ExpenseReportLine, StrSubstNo(ERLDocumentAttachmentMandatoryMsg, ExpenseReportLine."Document No.", ExpenseReportLine."Line No.")), 'A card line with a receipt must not report a missing receipt.');
        Assert.IsTrue(HasLineViolation(ExpenseReportLine, StrSubstNo(ReceiptNoMandatoryOnReportLineErr, ExpenseReportLine."Document No.", ExpenseReportLine."Line No.")), 'A card line with a receipt must require a receipt number.');
    end;

    [Test]
    procedure CardLineGetsAllRulesAfterReceiptIsApplied()
    var
        Expense: Record Expense;
        ExpenseReportLine: Record "Expense Report Line";
        CardReceiptData: Record "EA Card Receipt Data";
    begin
        // [SCENARIO] Once the receipt is applied, the card line is checked against all rules.
        Initialize();
        EnableReceiptNoRule();

        // [GIVEN] A card expense on an open report, and receipt data without a receipt number.
        CreateCardExpense(Expense, 'CORPCARD-0001', WorkDate(), 'CONTOSO COFFEE');
        AddCardExpenseToReport(Expense, ExpenseReportLine);
        CreateCardReceiptData(CardReceiptData, Expense);

        // [WHEN] The receipt data is applied.
        CardReceiptDataApply.Apply(CardReceiptData);

        // [THEN] The line has the receipt number violation.
        ExpenseReportLine.Get(ExpenseReportLine."Document No.", ExpenseReportLine."Line No.");
        Assert.IsTrue(HasLineViolation(ExpenseReportLine, StrSubstNo(ReceiptNoMandatoryOnReportLineErr, ExpenseReportLine."Document No.", ExpenseReportLine."Line No.")), 'A card line with a receipt must require a receipt number.');
    end;

    [Test]
    procedure ReceiptNotNeededCardLineGetsAllRules()
    var
        Expense: Record Expense;
        ExpenseReportLine: Record "Expense Report Line";
        ExpenseRuleValidation: Codeunit "Expense Rule Validation";
    begin
        // [SCENARIO] A card line that doesn't need a receipt is checked against all rules right away.
        Initialize();
        EnableReceiptNoRule();

        // [GIVEN] A card line on an open report that doesn't need a receipt.
        CreateCardExpense(Expense, 'CORPCARD-0001', WorkDate(), 'CONTOSO COFFEE');
        AddCardExpenseToReport(Expense, ExpenseReportLine);
        ExpenseReportLine."No Receipt Type" := ExpenseReportLine."No Receipt Type"::"Receipt not needed";
        ExpenseReportLine.Modify();

        // [WHEN] The line is validated against the rules.
        ExpenseRuleValidation.ValidateExpenseReportLineAgainstRule(ExpenseReportLine);

        // [THEN] The line does not need the receipt number violation.
        Assert.IsFalse(HasLineViolation(ExpenseReportLine, StrSubstNo(ReceiptNoMandatoryOnReportLineErr, ExpenseReportLine."Document No.", ExpenseReportLine."Line No.")), 'A card line that does not need a receipt must require a receipt number.');
    end;

    [Test]
    procedure ReleasingReportChecksMerchantOnCardLineWaitingForReceipt()
    var
        Expense: Record Expense;
        ExpenseReportLine: Record "Expense Report Line";
        ExpenseReportHeader: Record "Expense Report Header";
        ExpenseCategory: Record "Expense Category";
        ExpenseRuleValidation: Codeunit "Expense Rule Validation";
    begin
        // [SCENARIO] Report release enforces the merchant rule even when the card receipt is still missing.
        Initialize();
        EnableReceiptAndMerchantRules();

        // [GIVEN] A card line with a category but without receipt on an open report.
        CreateCardExpense(Expense, 'CORPCARD-0001', WorkDate(), '');
        AddCardExpenseToReport(Expense, ExpenseReportLine);
        LibraryExpense.CreateExpenseCategory(ExpenseCategory, ExpenseCategory."Reimbursement Type"::"Employee Paid", ExpenseCategory."Expense Detail Required"::" ");
        ExpenseReportLine.Validate("Expense Category", ExpenseCategory.Code);
        ExpenseReportLine.Description := 'CONTOSO COFFEE';
        ExpenseReportLine.Modify(true);
        ExpenseRuleValidation.ValidateExpenseReportLineAgainstRule(ExpenseReportLine);
        AssertCardLineMerchantNotReceiptNoViolation(ExpenseReportLine);

        // [WHEN] The report is released.
        ExpenseReportHeader.Get(ExpenseReportLine."Document No.");
        asserterror Codeunit.Run(Codeunit::"Release Exp. Report Document", ExpenseReportHeader);

        // [THEN] Release rejects the outstanding rule violation.
        Assert.ExpectedError(RuleViolationPresentOnLineErr);
    end;

    [Test]
    procedure FilledBlankMerchantLetsCardLineReportBeReleased()
    var
        Expense: Record Expense;
        ExpenseReportLine: Record "Expense Report Line";
        ExpenseReportHeader: Record "Expense Report Header";
        ExpenseCategory: Record "Expense Category";
    begin
        // [SCENARIO] A merchant the card feed left blank can be filled on the card line, and the report can then be released.
        Initialize();
        EnableReceiptAndMerchantRules();

        // [GIVEN] A card line without a merchant and receipt, with a category and description, on an open report.
        CreateCardExpense(Expense, 'CORPCARD-0001', WorkDate(), '');
        AddCardExpenseToReport(Expense, ExpenseReportLine);
        LibraryExpense.CreateExpenseCategory(ExpenseCategory, ExpenseCategory."Reimbursement Type"::"Employee Paid", ExpenseCategory."Expense Detail Required"::" ");
        ExpenseReportLine.Validate("Expense Category", ExpenseCategory.Code);
        ExpenseReportLine.Description := 'CONTOSO COFFEE';
        ExpenseReportLine.Modify(true);

        // [WHEN] The user fills in the merchant.
        ExpenseReportLine.Validate("Merchant Name", 'CONTOSO COFFEE');
        ExpenseReportLine.Modify(true);

        // [THEN] The merchant is kept and no longer flagged, and the report can be released.
        ExpenseReportLine.Get(ExpenseReportLine."Document No.", ExpenseReportLine."Line No.");
        ExpenseReportLine.TestField("Merchant Name", 'CONTOSO COFFEE');
        Assert.IsFalse(
            HasLineViolation(ExpenseReportLine, StrSubstNo(MerchantNameMandatoryOnReportLineErr, ExpenseReportLine."Document No.", ExpenseReportLine."Line No.")),
            'The filled merchant must satisfy the merchant rule.');
        ExpenseReportHeader.Get(ExpenseReportLine."Document No.");
        Codeunit.Run(Codeunit::"Release Exp. Report Document", ExpenseReportHeader);
        ExpenseReportHeader.Get(ExpenseReportHeader."No.");
        ExpenseReportHeader.TestField(Status, ExpenseReportHeader.Status::Released);
    end;

    [Test]
    procedure BlankFeedMerchantCanBeFilledOnceOnCardExpense()
    var
        Expense: Record Expense;
    begin
        // [SCENARIO] A merchant the card feed left blank can be filled on the card expense; after that it is kept.
        Initialize();

        // [GIVEN] An open card expense whose transaction has no merchant.
        CreateCardExpense(Expense, 'CORPCARD-0001', WorkDate(), '');

        // [WHEN] The user fills in the merchant.
        Expense.Validate("Merchant Name", 'CONTOSO COFFEE');
        Expense.Modify(true);

        // [THEN] The merchant is saved, and changing it again is rejected.
        Expense.Get(Expense."No.");
        Expense.TestField("Merchant Name", 'CONTOSO COFFEE');
        asserterror Expense.Validate("Merchant Name", 'OTHER MERCHANT');
        Assert.ExpectedError(StrSubstNo(CardExpenseSourceFieldCannotChangeErr, Expense.FieldCaption("Merchant Name")));
    end;

    [Test]
    procedure ExpenseWithoutCardTransactionCannotBeAddedAsCardExpense()
    var
        Expense: Record Expense;
        ExpenseReportHeader: Record "Expense Report Header";
        CreateExpenseReport: Codeunit "Create Expense Report";
    begin
        // [SCENARIO] The card-specific add requires the expense to be linked to a card transaction.
        Initialize();

        // [GIVEN] A card-origin expense that is no longer linked to a card transaction, and an open report.
        CreateCardExpense(Expense, 'CORPCARD-0001', WorkDate(), 'CONTOSO COFFEE');
        Expense."Credit Card Feed No." := 0;
        Expense.Modify();
        LibraryExpense.CreateExpenseReport(ExpenseReportHeader, Expense."Expense User No.", '', Expense."VAT Bus. Posting Group");

        // [WHEN] The expense is added with the card-specific add.
        asserterror CreateExpenseReport.AddCardExpenseToExpenseReport(Expense, ExpenseReportHeader);

        // [THEN] An error says the card transaction is missing.
        Assert.ExpectedTestFieldError(Expense.FieldCaption("Credit Card Feed No."), '');
    end;

    [Test]
    procedure ReportWithCardLineWaitingForReceiptCanBeReleased()
    var
        Expense: Record Expense;
        ExpenseReportLine: Record "Expense Report Line";
        ExpenseReportHeader: Record "Expense Report Header";
        ExpenseCategory: Record "Expense Category";
    begin
        // [SCENARIO] Releasing a report doesn't check the receipt number on card lines still waiting for a receipt.
        Initialize();
        EnableReceiptNoRule();

        // [GIVEN] A card line with a category but without receipt on an open report.
        CreateCardExpense(Expense, 'CORPCARD-0001', WorkDate(), 'CONTOSO COFFEE');
        AddCardExpenseToReport(Expense, ExpenseReportLine);
        LibraryExpense.CreateExpenseCategory(ExpenseCategory, ExpenseCategory."Reimbursement Type"::"Employee Paid", ExpenseCategory."Expense Detail Required"::" ");
        ExpenseReportLine.Validate("Expense Category", ExpenseCategory.Code);
        ExpenseReportLine.Description := 'CONTOSO COFFEE';
        ExpenseReportLine.Modify(true);

        // [WHEN] The report is released.
        ExpenseReportHeader.Get(ExpenseReportLine."Document No.");
        Codeunit.Run(Codeunit::"Release Exp. Report Document", ExpenseReportHeader);

        // [THEN] The report is released.
        ExpenseReportHeader.Get(ExpenseReportHeader."No.");
        ExpenseReportHeader.TestField(Status, ExpenseReportHeader.Status::Released);
    end;

    [Test]
    procedure ReceiptNotNeededCardLineNeedsReceiptNoAndJustification()
    var
        Expense: Record Expense;
        ExpenseReportLine: Record "Expense Report Line";
        ExpenseRuleValidation: Codeunit "Expense Rule Validation";
    begin
        // [SCENARIO] A card line that will never get a receipt no longer waits for one, so all rules apply, including the receipt
        // number and the justification.
        Initialize();
        EnableReceiptNoRule();

        // [GIVEN] An itemized card line of 20 on an open report that doesn't need a receipt, in a category with a rule that
        // requires a justification from 15 and allows at most 10.
        CreateReceiptNotNeededCardLineOverMaxAmount(Expense, ExpenseReportLine);

        // [WHEN] The line is validated against the rules.
        ExpenseRuleValidation.ValidateExpenseReportLineAgainstRule(ExpenseReportLine);

        // [THEN] Neither waits for a receipt, so the receipt number, the justification and the maximum are all flagged.
        Assert.IsFalse(ExpenseRuleValidation.IsCardExpenseWaitingForReceipt(Expense), 'A card expense that needs no receipt must not wait for one.');
        Assert.IsFalse(ExpenseRuleValidation.IsCardLineWaitingForReceipt(ExpenseReportLine), 'A card line that needs no receipt must not wait for one.');
        Assert.IsTrue(HasLineViolation(ExpenseReportLine, JustificationRequiredErr), 'The justification rule must apply to a card line that does not wait for a receipt.');
        Assert.IsTrue(HasLineViolationLike(ExpenseReportLine, MaxAmountTok), 'Without a justification, the exceeded maximum must be flagged.');
    end;

    [Test]
    procedure ReceiptNotNeededCardLineAcceptedWithReceiptNoAndJustification()
    var
        Expense: Record Expense;
        ExpenseReportLine: Record "Expense Report Line";
        ExpenseRuleValidation: Codeunit "Expense Rule Validation";
    begin
        // [SCENARIO] A card line that will never get a receipt passes the rules once it has a receipt number and a justification,
        // and the justification accepts its locked amount above the maximum.
        Initialize();
        EnableReceiptNoRule();

        // [GIVEN] An itemized card line of 20 on an open report that doesn't need a receipt, in a category with a rule that
        // requires a justification from 15 and allows at most 10.
        CreateReceiptNotNeededCardLineOverMaxAmount(Expense, ExpenseReportLine);

        // [GIVEN] The user entered the receipt number and a justification.
        ExpenseReportLine."Expense Ext. Doc. No." := 'R-0001';
        ExpenseReportLine.Justification := 'Client dinner';
        ExpenseReportLine.Modify();

        // [WHEN] The line is validated against the rules.
        ExpenseRuleValidation.ValidateExpenseReportLineAgainstRule(ExpenseReportLine);

        // [THEN] The receipt number, the justification and the locked amount are not flagged.
        Assert.IsFalse(HasLineViolation(ExpenseReportLine, StrSubstNo(ReceiptNoMandatoryOnReportLineErr, ExpenseReportLine."Document No.", ExpenseReportLine."Line No.")), 'The entered receipt number must satisfy the receipt number rule.');
        Assert.IsFalse(HasLineViolation(ExpenseReportLine, JustificationRequiredErr), 'The entered justification must satisfy the justification rule.');
        Assert.IsFalse(HasLineViolationLike(ExpenseReportLine, MaxAmountTok), 'A justification must accept the locked card amount.');
    end;

    [Test]
    procedure LostReceiptCardLineCannotBeReleasedWithoutDeclaration()
    var
        Expense: Record Expense;
        ExpenseCategory: Record "Expense Category";
        ExpenseReportLine: Record "Expense Report Line";
        ExpenseReportHeader: Record "Expense Report Header";
    begin
        // [SCENARIO] A card line marked as lost receipt doesn't wait for a receipt, but the report needs a current no receipt
        // declaration for it.
        Initialize();

        // [GIVEN] A card line with a category on an open report, marked as lost receipt without a declaration.
        CreateCardExpense(Expense, 'CORPCARD-0001', WorkDate(), 'CONTOSO COFFEE');
        AddCardExpenseToReport(Expense, ExpenseReportLine);
        LibraryExpense.CreateExpenseCategory(ExpenseCategory, ExpenseCategory."Reimbursement Type"::"Employee Paid", ExpenseCategory."Expense Detail Required"::" ");
        ExpenseReportLine.Validate("Expense Category", ExpenseCategory.Code);
        ExpenseReportLine.Modify(true);
        ExpenseReportLine."No Receipt Type" := ExpenseReportLine."No Receipt Type"::"Lost Receipt";
        ExpenseReportLine."No Receipt Reason" := 'Receipt was lost';
        ExpenseReportLine.Modify();

        // [WHEN] The report is released.
        ExpenseReportHeader.Get(ExpenseReportLine."Document No.");
        asserterror Codeunit.Run(Codeunit::"Release Exp. Report Document", ExpenseReportHeader);

        // [THEN] Release asks for the declaration.
        Assert.ExpectedError(StrSubstNo(NoReceiptDeclarationNotCurrentErr, Expense."No."));
    end;

    [Test]
    procedure LostReceiptCardExpenseWithDeclarationCanBeReleasedOnReport()
    var
        Expense: Record Expense;
        ExpenseCategory: Record "Expense Category";
        ExpensePaymentMethod: Record "Expense Payment Method";
        ExpenseReportLine: Record "Expense Report Line";
        ExpenseReportHeader: Record "Expense Report Header";
        ExpenseAgentSetup: Record "Expense Agent Setup";
        NoReceiptDeclarationMgt: Codeunit "No Receipt Declaration Mgt.";
    begin
        // [SCENARIO] A card expense whose receipt was lost gets a no receipt declaration, is added with the card action, and its
        // report can be released.
        Initialize();
        // Rules are off: this case checks the declaration at release; rule checks on a lost-receipt line are covered elsewhere.
        ExpenseAgentSetup.Get();
        ExpenseAgentSetup."Allow No Receipt" := true;
        ExpenseAgentSetup."Use Rules" := false;
        ExpenseAgentSetup.Modify();

        // [GIVEN] An open card expense with a category, a description and a no receipt declaration.
        CreateCardExpense(Expense, 'CORPCARD-0001', WorkDate(), 'CONTOSO COFFEE');
        LibraryExpense.FindExpensePaymentMethod(ExpensePaymentMethod, ExpensePaymentMethod."Reimbursement Type"::"Credit Card");
        LibraryExpense.CreateExpenseCategory(
            ExpenseCategory, ExpenseCategory."Reimbursement Type"::"Credit Card", ExpenseCategory."Expense Detail Required"::" ", ExpensePaymentMethod.Code);
        Expense.Validate("Expense Category", ExpenseCategory.Code);
        Expense.Validate(Description, 'Coffee with a client');
        Expense.Modify(true);
        NoReceiptDeclarationMgt.CreateDeclaration(Expense, 'Receipt was lost', true);
        Expense.Get(Expense."No.");
        Expense.TestField("No Receipt Type", Expense."No Receipt Type"::"Lost Receipt");

        // [WHEN] The card expense is added to a report, and the report is released.
        AddCardExpenseToReport(Expense, ExpenseReportLine);
        ExpenseReportLine.TestField("No Receipt Type", ExpenseReportLine."No Receipt Type"::"Lost Receipt");
        ExpenseReportHeader.Get(ExpenseReportLine."Document No.");
        Codeunit.Run(Codeunit::"Release Exp. Report Document", ExpenseReportHeader);

        // [THEN] The report is released.
        ExpenseReportHeader.Get(ExpenseReportHeader."No.");
        ExpenseReportHeader.TestField(Status, ExpenseReportHeader.Status::Released);
    end;

    [Test]
    procedure ReplaceReceiptOnOpenReportReplacesReceiptFieldsAndLines()
    var
        Expense: Record Expense;
        ExpenseReportLine: Record "Expense Report Line";
        CardReceiptData: Record "EA Card Receipt Data";
        ExpenseReceipt: Record "Document Attachment";
        LineReceipt: Record "Document Attachment";
        ExpenseVATSpecification: Record "Expense VAT Specification";
        ExpenseReportLineVATSpec: Record "Expense Report Line VAT Spec.";
        LineNo: Integer;
    begin
        // [SCENARIO] Replacing the receipt of a card line on an open report swaps the file on the expense and the line, overwrites the fields and replaces the VAT specifications.
        Initialize();

        // [GIVEN] A card expense on an open report with an applied receipt, justification, receipt number and a 19% VAT specification.
        CreateCardExpense(Expense, 'CORPCARD-0001', WorkDate(), 'CONTOSO COFFEE');
        AddCardExpenseToReport(Expense, ExpenseReportLine);
        LineNo := ExpenseReportLine."Line No.";
        CreateCardReceiptData(CardReceiptData, Expense);
        CardReceiptData.Justification := 'Old justification';
        CardReceiptData."Expense Ext. Doc. No." := 'R-OLD';
        CardReceiptData.Modify();
        AddCardReceiptVATSpec(CardReceiptData, 1, 19, 16.81, 3.19);
        CardReceiptDataApply.Apply(CardReceiptData);

        // [GIVEN] Replacement receipt data with another file, justification, receipt number and a 7% VAT specification.
        Expense.Get(Expense."No.");
        CreateCardReceiptData(CardReceiptData, Expense);
        CardReceiptData."File Name" := 'new.pdf';
        CardReceiptData.Justification := 'New justification';
        CardReceiptData."Expense Ext. Doc. No." := 'R-NEW';
        CardReceiptData."Replace Receipt" := true;
        CardReceiptData.Modify();
        AddCardReceiptVATSpec(CardReceiptData, 1, 7, 18.69, 1.31);

        // [WHEN] The receipt data is applied.
        CardReceiptDataApply.Apply(CardReceiptData);

        // [THEN] The expense has only the new receipt, the new values and the new VAT specification, and stays submitted.
        Expense.Get(Expense."No.");
        Expense.TestField(Status, Expense.Status::Submitted);
        Expense.TestField(Amount, 20);
        Expense.TestField("Receipt Attached", true);
        Expense.TestField(Justification, 'New justification');
        Expense.TestField("Expense Ext. Doc. No.", 'R-NEW');
        ExpenseReceipt.SetRange("Table ID", Database::Expense);
        ExpenseReceipt.SetRange("No.", Expense."No.");
        Assert.RecordCount(ExpenseReceipt, 1);
        ExpenseReceipt.FindFirst();
        ExpenseReceipt.TestField("File Name", 'new');
        Expense.TestField("Receipt Entry", ExpenseReceipt.ID);
        ExpenseVATSpecification.SetRange("Expense No.", Expense."No.");
        Assert.RecordCount(ExpenseVATSpecification, 1);
        ExpenseVATSpecification.FindFirst();
        ExpenseVATSpecification.TestField("VAT %", 7);

        // [THEN] The same line has only the new receipt, sharing the expense file, the new values and the new VAT specification.
        ExpenseReportLine.Get(ExpenseReportLine."Document No.", LineNo);
        ExpenseReportLine.TestField("Receipt Attached", true);
        ExpenseReportLine.TestField(Justification, 'New justification');
        ExpenseReportLine.TestField("Expense Ext. Doc. No.", 'R-NEW');
        LineReceipt.SetRange("Table ID", Database::"Expense Report Line");
        LineReceipt.SetRange("No.", ExpenseReportLine."Document No.");
        LineReceipt.SetRange("Line No.", LineNo);
        Assert.RecordCount(LineReceipt, 1);
        LineReceipt.FindFirst();
        Assert.AreEqual(ExpenseReceipt."Document Reference ID".MediaId(), LineReceipt."Document Reference ID".MediaId(), 'The line must share the new expense receipt.');
        ExpenseReportLine.TestField("Receipt Entry", LineReceipt.ID);
        ExpenseReportLineVATSpec.SetRange("Document No.", ExpenseReportLine."Document No.");
        ExpenseReportLineVATSpec.SetRange("Document Line No.", LineNo);
        Assert.RecordCount(ExpenseReportLineVATSpec, 1);
        ExpenseReportLineVATSpec.FindFirst();
        ExpenseReportLineVATSpec.TestField("VAT %", 7);
    end;

    [Test]
    procedure ReplaceReceiptOverwritesCategoryAndReplacesLineItems()
    var
        Expense: Record Expense;
        ExpenseReportLine: Record "Expense Report Line";
        OldExpenseCategory: Record "Expense Category";
        NewExpenseCategory: Record "Expense Category";
        OldExpenseSubcategory: Record "Expense Subcategory";
        NewExpenseSubcategory: Record "Expense Subcategory";
        CardReceiptData: Record "EA Card Receipt Data";
        ExpenseReportLineItem: Record "Expense Report Line Item";
    begin
        // [SCENARIO] A replaced receipt overwrites the category and replaces the line items with items that fit the new category.
        Initialize();

        // [GIVEN] A card expense without a category on an open report, with an applied receipt that set category A and an item of A.
        CreateCardExpense(Expense, 'CORPCARD-0001', WorkDate(), 'CONTOSO COFFEE');
        ClearCategory(Expense);
        AddCardExpenseToReport(Expense, ExpenseReportLine);
        LibraryExpense.CreateExpenseCategory(OldExpenseCategory, OldExpenseCategory."Reimbursement Type"::"Employee Paid", OldExpenseCategory."Expense Detail Required"::" ");
        LibraryExpense.CreateExpenseSubCategory(OldExpenseSubcategory, OldExpenseCategory.Code, true);
        CreateCardReceiptData(CardReceiptData, Expense);
        CardReceiptData."Expense Category" := OldExpenseCategory.Code;
        CardReceiptData.Modify();
        AddCardReceiptItem(CardReceiptData, OldExpenseSubcategory.Code, 15);
        CardReceiptDataApply.Apply(CardReceiptData);

        // [GIVEN] Replacement receipt data with category B and an item of B.
        LibraryExpense.CreateExpenseCategory(NewExpenseCategory, NewExpenseCategory."Reimbursement Type"::"Employee Paid", NewExpenseCategory."Expense Detail Required"::" ");
        LibraryExpense.CreateExpenseSubCategory(NewExpenseSubcategory, NewExpenseCategory.Code, true);
        Expense.Get(Expense."No.");
        CreateCardReceiptData(CardReceiptData, Expense);
        CardReceiptData."Expense Category" := NewExpenseCategory.Code;
        CardReceiptData."Replace Receipt" := true;
        CardReceiptData.Modify();
        AddCardReceiptItem(CardReceiptData, NewExpenseSubcategory.Code, 12);

        // [WHEN] The receipt data is applied.
        CardReceiptDataApply.Apply(CardReceiptData);

        // [THEN] The expense and the line have category B, and the line has only the item of B.
        Expense.Get(Expense."No.");
        Expense.TestField("Expense Category", NewExpenseCategory.Code);
        ExpenseReportLine.Get(ExpenseReportLine."Document No.", ExpenseReportLine."Line No.");
        ExpenseReportLine.TestField("Expense Category", NewExpenseCategory.Code);
        ExpenseReportLine.TestField(Amount, 20);
        ExpenseReportLineItem.SetRange("Expense Report No.", ExpenseReportLine."Document No.");
        ExpenseReportLineItem.SetRange("Expense Report Line No.", ExpenseReportLine."Line No.");
        Assert.RecordCount(ExpenseReportLineItem, 1);
        ExpenseReportLineItem.FindFirst();
        ExpenseReportLineItem.TestField("Expense Subcategory Code", NewExpenseSubcategory.Code);
    end;

    [Test]
    procedure ReplaceReceiptOnReleasedCardExpenseNotOnReport()
    var
        Expense: Record Expense;
        CardReceiptData: Record "EA Card Receipt Data";
        DocumentAttachment: Record "Document Attachment";
    begin
        // [SCENARIO] The receipt of a released card expense that is not on a report can be replaced, and the expense stays released.
        Initialize();

        // [GIVEN] A released card expense not on a report with an applied receipt.
        CreateReleasedCardExpenseNotOnReport(Expense);
        CreateCardReceiptData(CardReceiptData, Expense);
        CardReceiptDataApply.Apply(CardReceiptData);

        // [GIVEN] Replacement receipt data with another file and description.
        Expense.Get(Expense."No.");
        CreateCardReceiptData(CardReceiptData, Expense);
        CardReceiptData."File Name" := 'new.pdf';
        CardReceiptData.Description := 'New description';
        CardReceiptData."Replace Receipt" := true;
        CardReceiptData.Modify();

        // [WHEN] The receipt data is applied.
        CardReceiptDataApply.Apply(CardReceiptData);

        // [THEN] The expense stays released with only the new receipt and the new description.
        Expense.Get(Expense."No.");
        Expense.TestField(Status, Expense.Status::Released);
        Expense.TestField("Receipt Attached", true);
        Expense.TestField(Description, 'New description');
        DocumentAttachment.SetRange("Table ID", Database::Expense);
        DocumentAttachment.SetRange("No.", Expense."No.");
        Assert.RecordCount(DocumentAttachment, 1);
        DocumentAttachment.FindFirst();
        DocumentAttachment.TestField("File Name", 'new');
    end;

    [Test]
    procedure ReplaceReceiptIsRejectedWhenReportIsNotOpen()
    var
        Expense: Record Expense;
        ExpenseReportHeader: Record "Expense Report Header";
        ExpenseReportLine: Record "Expense Report Line";
        CardReceiptData: Record "EA Card Receipt Data";
    begin
        // [SCENARIO] The receipt of a card expense on a report that is not open can't be replaced.
        Initialize();

        // [GIVEN] A card expense with an applied receipt on a report that is no longer open.
        CreateCardExpense(Expense, 'CORPCARD-0001', WorkDate(), 'CONTOSO COFFEE');
        AddCardExpenseToReport(Expense, ExpenseReportLine);
        CreateCardReceiptData(CardReceiptData, Expense);
        CardReceiptDataApply.Apply(CardReceiptData);
        ExpenseReportHeader.Get(ExpenseReportLine."Document No.");
        ExpenseReportHeader.Status := ExpenseReportHeader.Status::Released;
        ExpenseReportHeader.Modify();

        // [WHEN] Replacement receipt data is staged for the expense.
        Expense.Get(Expense."No.");
        asserterror CardReceiptDataApply.GetCardExpense(Expense.SystemId, true, Expense);

        // [THEN] An error says the receipt can't be replaced.
        Assert.ExpectedError(StrSubstNo(CannotReplaceReceiptErr, Expense."No."));
    end;

    [Test]
    procedure CheckMatchWithReplaceReceiptAcceptsExpenseWithReceipt()
    var
        Expense: Record Expense;
        ExpenseUser: Record "Expense User";
        MatchedExpenseId: Guid;
    begin
        // [SCENARIO] Checking a receipt as a replacement matches a card expense that already has a receipt.
        Initialize();

        // [GIVEN] A card expense with an applied receipt on an open report.
        CreateCardExpenseWithAppliedReceipt(Expense, ExpenseUser);

        // [WHEN] A receipt with the same amount is checked against the expense as a replacement.
        MatchedExpenseId := ReceiptExpenseMatch.CheckMatchingExpense(ExpenseUser.SystemId, Expense.SystemId, WorkDate(), 20, '', '', true);

        // [THEN] The expense is returned.
        Assert.AreEqual(Expense.SystemId, MatchedExpenseId, 'A replacement receipt must match the expense.');
    end;

    [Test]
    procedure CheckMatchWithoutReplaceRejectsExpenseWithReceipt()
    var
        Expense: Record Expense;
        ExpenseUser: Record "Expense User";
        MatchedExpenseId: Guid;
    begin
        // [SCENARIO] A plain check doesn't match a card expense that already has a receipt.
        Initialize();

        // [GIVEN] A card expense with an applied receipt on an open report.
        CreateCardExpenseWithAppliedReceipt(Expense, ExpenseUser);

        // [WHEN] A receipt with the same amount is checked against the expense without replacing.
        MatchedExpenseId := CheckMatch(Expense, Expense.SystemId, WorkDate(), 20);

        // [THEN] No expense is returned.
        Assert.IsTrue(IsNullGuid(MatchedExpenseId), 'A plain check must not match an expense that has a receipt.');
    end;

    [Test]
    procedure CheckMatchWithReplaceReceiptRejectsDifferentAmount()
    var
        Expense: Record Expense;
        ExpenseUser: Record "Expense User";
        MatchedExpenseId: Guid;
    begin
        // [SCENARIO] Checking a replacement receipt with a different amount doesn't match the card expense.
        Initialize();

        // [GIVEN] A card expense with an applied receipt on an open report.
        CreateCardExpenseWithAppliedReceipt(Expense, ExpenseUser);

        // [WHEN] A receipt with another amount is checked against the expense as a replacement.
        MatchedExpenseId := ReceiptExpenseMatch.CheckMatchingExpense(ExpenseUser.SystemId, Expense.SystemId, WorkDate(), 21, '', '', true);

        // [THEN] No expense is returned.
        Assert.IsTrue(IsNullGuid(MatchedExpenseId), 'A replacement receipt with another amount must not match.');
    end;

    [Test]
    procedure ReplaceReceiptTwiceKeepsSupportingAttachment()
    var
        Expense: Record Expense;
        ExpenseReportLine: Record "Expense Report Line";
        CardReceiptData: Record "EA Card Receipt Data";
        ExpenseReceipt: Record "Document Attachment";
        LineReceipt: Record "Document Attachment";
        ExpenseSupporting: Record "Document Attachment";
        LineSupporting: Record "Document Attachment";
        ExpenseReceiptId: Integer;
        LineReceiptId: Integer;
    begin
        // [SCENARIO] Replacing the receipt twice replaces only the receipt and keeps a supporting attachment added after it.
        Initialize();

        // [GIVEN] A card expense on an open report with receipt A, and a supporting attachment B on the expense and the line.
        CreateCardExpense(Expense, 'CORPCARD-0001', WorkDate(), 'CONTOSO COFFEE');
        AddCardExpenseToReport(Expense, ExpenseReportLine);
        CreateCardReceiptData(CardReceiptData, Expense);
        CardReceiptData."File Name" := 'a.pdf';
        CardReceiptData.Modify();
        CardReceiptDataApply.Apply(CardReceiptData);
        Expense.Get(Expense."No.");
        ExpenseReportLine.Get(ExpenseReportLine."Document No.", ExpenseReportLine."Line No.");
        ExpenseReceiptId := Expense."Receipt Entry";
        LineReceiptId := ExpenseReportLine."Receipt Entry";
        AddSupportingAttachment(ExpenseSupporting, Database::Expense, Expense."No.", 0);
        AddSupportingAttachment(LineSupporting, Database::"Expense Report Line", ExpenseReportLine."Document No.", ExpenseReportLine."Line No.");

        // [WHEN] The receipt is replaced with C, and then with D.
        ReplaceReceipt(Expense, 'c.pdf');
        ReplaceReceipt(Expense, 'd.pdf');

        // [THEN] The expense keeps B and its receipt attachment, which now holds D.
        Expense.Get(Expense."No.");
        Expense.TestField("Receipt Entry", ExpenseReceiptId);
        Assert.AreEqual(2, CountAttachments(Database::Expense, Expense."No.", 0), 'The expense must keep its receipt and the supporting attachment.');
        ExpenseReceipt.Get(Database::Expense, Expense."No.", ExpenseReceipt."Document Type"::Expense, 0, ExpenseReceiptId);
        ExpenseReceipt.TestField("File Name", 'd');
        ExpenseSupporting.Get(ExpenseSupporting."Table ID", ExpenseSupporting."No.", ExpenseSupporting."Document Type", ExpenseSupporting."Line No.", ExpenseSupporting.ID);
        ExpenseSupporting.TestField("File Name", 'supporting');

        // [THEN] The line keeps B and its receipt attachment, which shares D with the expense.
        ExpenseReportLine.Get(ExpenseReportLine."Document No.", ExpenseReportLine."Line No.");
        ExpenseReportLine.TestField("Receipt Entry", LineReceiptId);
        Assert.AreEqual(2, CountAttachments(Database::"Expense Report Line", ExpenseReportLine."Document No.", ExpenseReportLine."Line No."), 'The line must keep its receipt and the supporting attachment.');
        LineReceipt.Get(Database::"Expense Report Line", ExpenseReportLine."Document No.", LineReceipt."Document Type"::Expense, ExpenseReportLine."Line No.", LineReceiptId);
        LineReceipt.TestField("File Name", 'd');
        Assert.AreEqual(ExpenseReceipt."Document Reference ID".MediaId(), LineReceipt."Document Reference ID".MediaId(), 'The line must share the new expense receipt.');
        LineSupporting.Get(LineSupporting."Table ID", LineSupporting."No.", LineSupporting."Document Type", LineSupporting."Line No.", LineSupporting.ID);
        LineSupporting.TestField("File Name", 'supporting');
    end;

    [Test]
    procedure ReplaceReceiptWithoutVATSpecsClearsVATLiable()
    var
        Expense: Record Expense;
        ExpenseReportLine: Record "Expense Report Line";
        CardReceiptData: Record "EA Card Receipt Data";
        ExpenseReportLineVATSpec: Record "Expense Report Line VAT Spec.";
    begin
        // [SCENARIO] Replacing a receipt that had VAT specifications with one that has none makes the line no longer VAT liable.
        Initialize();

        // [GIVEN] A card line on an open report that is VAT liable from the VAT specification of its receipt.
        CreateCardExpense(Expense, 'CORPCARD-0001', WorkDate(), 'CONTOSO COFFEE');
        AddCardExpenseToReport(Expense, ExpenseReportLine);
        CreateCardReceiptData(CardReceiptData, Expense);
        AddCardReceiptVATSpec(CardReceiptData, 1, 19, 16.81, 3.19);
        CardReceiptDataApply.Apply(CardReceiptData);
        ExpenseReportLine.Get(ExpenseReportLine."Document No.", ExpenseReportLine."Line No.");
        ExpenseReportLine.TestField("VAT Liable", true);

        // [WHEN] The receipt is replaced with one without VAT specifications.
        ReplaceReceipt(Expense, 'new.pdf');

        // [THEN] The line has no VAT specifications and is not VAT liable.
        ExpenseReportLine.Get(ExpenseReportLine."Document No.", ExpenseReportLine."Line No.");
        ExpenseReportLine.TestField("VAT Liable", false);
        ExpenseReportLineVATSpec.SetRange("Document No.", ExpenseReportLine."Document No.");
        ExpenseReportLineVATSpec.SetRange("Document Line No.", ExpenseReportLine."Line No.");
        Assert.RecordIsEmpty(ExpenseReportLineVATSpec);
    end;

    [Test]
    procedure ReplaceReceiptWithNonRefundableCategoryOnVATLiableLine()
    var
        Expense: Record Expense;
        ExpenseReportLine: Record "Expense Report Line";
        ExpenseCategory: Record "Expense Category";
        CardReceiptData: Record "EA Card Receipt Data";
    begin
        // [SCENARIO] A replaced receipt can move a VAT liable line to a non-refundable category, which doesn't allow VAT liability.
        Initialize();

        // [GIVEN] A card line on an open report that is VAT liable from the VAT specification of its receipt.
        CreateCardExpense(Expense, 'CORPCARD-0001', WorkDate(), 'CONTOSO COFFEE');
        AddCardExpenseToReport(Expense, ExpenseReportLine);
        CreateCardReceiptData(CardReceiptData, Expense);
        AddCardReceiptVATSpec(CardReceiptData, 1, 19, 16.81, 3.19);
        CardReceiptDataApply.Apply(CardReceiptData);

        // [GIVEN] Replacement receipt data with a non-refundable category and no VAT specifications.
        LibraryExpense.CreateExpenseCategory(ExpenseCategory, ExpenseCategory."Reimbursement Type"::"Employee Paid", ExpenseCategory."Expense Detail Required"::" ");
        ExpenseCategory.Refundable := false;
        ExpenseCategory.Modify();
        Expense.Get(Expense."No.");
        CreateCardReceiptData(CardReceiptData, Expense);
        CardReceiptData."Expense Category" := ExpenseCategory.Code;
        CardReceiptData."Replace Receipt" := true;
        CardReceiptData.Modify();

        // [WHEN] The receipt data is applied.
        CardReceiptDataApply.Apply(CardReceiptData);

        // [THEN] The line has the non-refundable category and is not VAT liable.
        ExpenseReportLine.Get(ExpenseReportLine."Document No.", ExpenseReportLine."Line No.");
        ExpenseReportLine.TestField("Expense Category", ExpenseCategory.Code);
        ExpenseReportLine.TestField(Refundable, false);
        ExpenseReportLine.TestField("VAT Liable", false);
    end;

    [Test]
    procedure ReplaceReceiptOfLostReceiptDeclarationOnOpenReport()
    var
        Expense: Record Expense;
        ExpenseCategory: Record "Expense Category";
        ExpensePaymentMethod: Record "Expense Payment Method";
        ExpenseReportLine: Record "Expense Report Line";
        ExpenseAgentSetup: Record "Expense Agent Setup";
        DocumentAttachment: Record "Document Attachment";
        NoReceiptDeclarationMgt: Codeunit "No Receipt Declaration Mgt.";
    begin
        // [SCENARIO] A receipt found after it was declared lost replaces the no receipt declaration of a card line on an open report.
        Initialize();
        ExpenseAgentSetup.Get();
        ExpenseAgentSetup."Allow No Receipt" := true;
        ExpenseAgentSetup."Use Rules" := false;
        ExpenseAgentSetup.Modify();

        // [GIVEN] A card expense with a no receipt declaration on an open report.
        CreateCardExpense(Expense, 'CORPCARD-0001', WorkDate(), 'CONTOSO COFFEE');
        LibraryExpense.FindExpensePaymentMethod(ExpensePaymentMethod, ExpensePaymentMethod."Reimbursement Type"::"Credit Card");
        LibraryExpense.CreateExpenseCategory(
            ExpenseCategory, ExpenseCategory."Reimbursement Type"::"Credit Card", ExpenseCategory."Expense Detail Required"::" ", ExpensePaymentMethod.Code);
        Expense.Validate("Expense Category", ExpenseCategory.Code);
        Expense.Validate(Description, 'Coffee with a client');
        Expense.Modify(true);
        NoReceiptDeclarationMgt.CreateDeclaration(Expense, 'Receipt was lost', true);
        AddCardExpenseToReport(Expense, ExpenseReportLine);
        ExpenseReportLine.TestField("No Receipt Type", ExpenseReportLine."No Receipt Type"::"Lost Receipt");

        // [WHEN] The found receipt is applied as a replacement.
        ReplaceReceipt(Expense, 'found.pdf');

        // [THEN] The expense has the receipt and no declaration, and stays submitted.
        Expense.Get(Expense."No.");
        Expense.TestField(Status, Expense.Status::Submitted);
        Expense.TestField("Receipt Attached", true);
        Expense.TestField("No Receipt Type", Expense."No Receipt Type"::" ");
        Expense.TestField("No Receipt Reason", '');
        Expense.TestField("Compliance Status", Expense."Compliance Status"::"Not Evaluated");
        Assert.IsTrue(IsNullGuid(Expense."No Receipt Declaration ID"), 'The expense must not point at a declaration.');
        DocumentAttachment.SetRange("Table ID", Database::Expense);
        DocumentAttachment.SetRange("No.", Expense."No.");
        Assert.RecordCount(DocumentAttachment, 1);
        DocumentAttachment.FindFirst();
        DocumentAttachment.TestField("No Receipt Declaration", false);
        DocumentAttachment.TestField("File Name", 'found');

        // [THEN] The line has the receipt and no declaration.
        ExpenseReportLine.Get(ExpenseReportLine."Document No.", ExpenseReportLine."Line No.");
        ExpenseReportLine.TestField("Receipt Attached", true);
        ExpenseReportLine.TestField("No Receipt Type", ExpenseReportLine."No Receipt Type"::" ");
        ExpenseReportLine.TestField("No Receipt Reason", '');
        DocumentAttachment.SetRange("Table ID", Database::"Expense Report Line");
        DocumentAttachment.SetRange("No.", ExpenseReportLine."Document No.");
        DocumentAttachment.SetRange("Line No.", ExpenseReportLine."Line No.");
        Assert.RecordCount(DocumentAttachment, 1);
        DocumentAttachment.FindFirst();
        DocumentAttachment.TestField("No Receipt Declaration", false);
    end;

    [Test]
    procedure CancelledLineDeclarationOfDeclaredExpenseFindsMatch()
    var
        Expense: Record Expense;
        ExpenseReportLine: Record "Expense Report Line";
    begin
        // [SCENARIO] After the declaration copied to a card line is cancelled, the line waits for a receipt again, although the
        // expense keeps its declaration. An ordinary match finds the expense.
        Initialize();
        // [GIVEN] A card expense declared lost on the expense and added to an open report, whose line declaration is cancelled.
        CreateDeclaredCardExpenseWithCancelledLineDeclaration(Expense, ExpenseReportLine);

        // [WHEN] A receipt for the expense is matched.
        // [THEN] Both the search and the check for the picked expense find it.
        Assert.AreEqual(Expense.SystemId, FindMatch(Expense, WorkDate(), Expense.Amount, ''), 'The expense must be found for the receipt.');
        Assert.AreEqual(Expense.SystemId, CheckMatch(Expense, Expense.SystemId, WorkDate(), Expense.Amount), 'The picked expense must accept the receipt.');
    end;

    [Test]
    procedure CancelledLineDeclarationOfDeclaredExpenseApplyReceiptClearsDeclarations()
    var
        Expense: Record Expense;
        ExpenseReportLine: Record "Expense Report Line";
        CardReceiptData: Record "EA Card Receipt Data";
        DocumentAttachment: Record "Document Attachment";
    begin
        // [SCENARIO] After the declaration copied to a card line is cancelled, applying a receipt to the expense ends both
        // the expense declaration and the line's wait for a receipt.
        Initialize();
        // [GIVEN] A card expense declared lost on the expense and added to an open report, whose line declaration is cancelled.
        CreateDeclaredCardExpenseWithCancelledLineDeclaration(Expense, ExpenseReportLine);

        // [WHEN] The receipt is applied.
        CreateCardReceiptData(CardReceiptData, Expense);
        CardReceiptDataApply.Apply(CardReceiptData);

        // [THEN] The expense has the receipt and no declaration.
        Expense.Get(Expense."No.");
        Expense.TestField("Receipt Attached", true);
        Expense.TestField("No Receipt Type", Expense."No Receipt Type"::" ");
        Expense.TestField("No Receipt Reason", '');
        Assert.IsTrue(IsNullGuid(Expense."No Receipt Declaration ID"), 'The expense must not point at a declaration.');
        DocumentAttachment.SetRange("Table ID", Database::Expense);
        DocumentAttachment.SetRange("No.", Expense."No.");
        DocumentAttachment.SetRange("No Receipt Declaration", true);
        Assert.RecordIsEmpty(DocumentAttachment);

        // [THEN] The line has the receipt.
        ExpenseReportLine.Get(ExpenseReportLine."Document No.", ExpenseReportLine."Line No.");
        ExpenseReportLine.TestField("Receipt Attached", true);
        ExpenseReportLine.TestField("No Receipt Type", ExpenseReportLine."No Receipt Type"::" ");
    end;

    [Test]
    procedure ReplaceReceiptOfCardLineDeclaration()
    var
        Expense: Record Expense;
        ExpenseReportLine: Record "Expense Report Line";
        ExpenseAgentSetup: Record "Expense Agent Setup";
        DocumentAttachment: Record "Document Attachment";
        NoReceiptDeclarationMgt: Codeunit "No Receipt Declaration Mgt.";
        ReceiptMatch: Codeunit "EA Receipt Expense Match";
    begin
        // [SCENARIO] A receipt found after the card line's receipt was declared lost on the line replaces that declaration.
        Initialize();
        ExpenseAgentSetup.Get();
        ExpenseAgentSetup."Allow No Receipt" := true;
        ExpenseAgentSetup.Modify();

        // [GIVEN] A card line on an open report whose receipt is declared lost on the line only.
        CreateCardExpense(Expense, 'CORPCARD-0001', WorkDate(), 'CONTOSO COFFEE');
        AddCardExpenseToReport(Expense, ExpenseReportLine);
        NoReceiptDeclarationMgt.CreateDeclaration(ExpenseReportLine, 'Receipt was lost', true);
        Expense.Get(Expense."No.");
        Expense.TestField("No Receipt Type", Expense."No Receipt Type"::" ");
        Assert.IsTrue(ReceiptMatch.CanReplaceReceipt(Expense), 'The line declaration must be replaceable.');

        // [WHEN] The found receipt is applied as a replacement.
        ReplaceReceipt(Expense, 'found.pdf');

        // [THEN] The line has the receipt and no declaration.
        ExpenseReportLine.Get(ExpenseReportLine."Document No.", ExpenseReportLine."Line No.");
        ExpenseReportLine.TestField("Receipt Attached", true);
        ExpenseReportLine.TestField("No Receipt Type", ExpenseReportLine."No Receipt Type"::" ");
        ExpenseReportLine.TestField("No Receipt Reason", '');
        Assert.IsTrue(IsNullGuid(ExpenseReportLine."No Receipt Declaration ID"), 'The line must not point at a declaration.');
        Assert.IsFalse(NoReceiptDeclarationMgt.HasDeclaration(ExpenseReportLine), 'The line declaration must be deleted.');
        DocumentAttachment.SetRange("Table ID", Database::"Expense Report Line");
        DocumentAttachment.SetRange("No.", ExpenseReportLine."Document No.");
        DocumentAttachment.SetRange("Line No.", ExpenseReportLine."Line No.");
        Assert.RecordCount(DocumentAttachment, 1);

        // [THEN] The expense has the receipt.
        Expense.Get(Expense."No.");
        Expense.TestField("Receipt Attached", true);
    end;

    [Test]
    procedure ReplaceReceiptMakesEvaluatedLinePolicyStale()
    var
        Expense: Record Expense;
        ExpenseReportLine: Record "Expense Report Line";
        CardReceiptData: Record "EA Card Receipt Data";
    begin
        // [SCENARIO] Replacing only the receipt file makes earlier policy verdicts on the report line stale.
        Initialize();

        // [GIVEN] A card line on an open report with an applied receipt, whose policies were evaluated.
        CreateCardExpense(Expense, 'CORPCARD-0001', WorkDate(), 'CONTOSO COFFEE');
        AddCardExpenseToReport(Expense, ExpenseReportLine);
        CreateCardReceiptData(CardReceiptData, Expense);
        CardReceiptDataApply.Apply(CardReceiptData);
        ExpenseReportLine.Get(ExpenseReportLine."Document No.", ExpenseReportLine."Line No.");
        ExpenseReportLine.MarkPoliciesEvaluated(ExpenseReportLine."Policy Eval Version");
        ExpenseReportLine.Get(ExpenseReportLine."Document No.", ExpenseReportLine."Line No.");
        Assert.AreNotEqual("Expense Policy Status"::Stale, ExpenseReportLine.GetPolicyStatus(), 'Precondition: the evaluated line must not be Stale.');

        // [WHEN] The receipt is replaced by another file without extracted data.
        ReplaceReceipt(Expense, 'other.pdf');

        // [THEN] The line's policy evaluation is Stale.
        ExpenseReportLine.Get(ExpenseReportLine."Document No.", ExpenseReportLine."Line No.");
        Assert.AreEqual("Expense Policy Status"::Stale, ExpenseReportLine.GetPolicyStatus(), 'A replaced receipt must make the policy evaluation Stale.');
    end;

    local procedure EnableReceiptNoRule()
    var
        ExpenseAgentSetup: Record "Expense Agent Setup";
    begin
        ExpenseAgentSetup.Get();
        ExpenseAgentSetup."Use Rules" := true;
        ExpenseAgentSetup."Receipt No. Mandatory" := true;
        ExpenseAgentSetup.Modify();
    end;

    local procedure EnableReceiptAndMerchantRules()
    var
        ExpenseAgentSetup: Record "Expense Agent Setup";
    begin
        EnableReceiptNoRule();
        ExpenseAgentSetup.Get();
        ExpenseAgentSetup."Merchant Name Mandatory" := true;
        ExpenseAgentSetup.Modify();
    end;

    local procedure AssertCardLineMerchantNotReceiptNoViolation(ExpenseReportLine: Record "Expense Report Line")
    begin
        Assert.IsTrue(HasLineViolation(ExpenseReportLine, StrSubstNo(MerchantNameMandatoryOnReportLineErr, ExpenseReportLine."Document No.", ExpenseReportLine."Line No.")), 'A card line must require the missing merchant.');
        Assert.IsFalse(HasLineViolation(ExpenseReportLine, StrSubstNo(ReceiptNoMandatoryOnReportLineErr, ExpenseReportLine."Document No.", ExpenseReportLine."Line No.")), 'A card line must not require a receipt number.');
    end;

    local procedure HasExpenseViolation(Expense: Record Expense; Violation: Text): Boolean
    var
        ExpenseRuleViolation: Record "Expense Rule Violation";
    begin
        ExpenseRuleViolation.SetRange("Expense No.", Expense."No.");
        ExpenseRuleViolation.SetRange(Description, CopyStr(Violation, 1, MaxStrLen(ExpenseRuleViolation.Description)));
        exit(not ExpenseRuleViolation.IsEmpty());
    end;

    local procedure HasLineViolation(ExpenseReportLine: Record "Expense Report Line"; Violation: Text): Boolean
    var
        ExpenseReportRuleViolation: Record "Expense Report Rule Violation";
    begin
        ExpenseReportRuleViolation.SetRange("Expense Report No.", ExpenseReportLine."Document No.");
        ExpenseReportRuleViolation.SetRange("Report Line No.", ExpenseReportLine."Line No.");
        ExpenseReportRuleViolation.SetRange(Description, CopyStr(Violation, 1, MaxStrLen(ExpenseReportRuleViolation.Description)));
        exit(not ExpenseReportRuleViolation.IsEmpty());
    end;

    local procedure HasLineViolationLike(ExpenseReportLine: Record "Expense Report Line"; DescriptionPart: Text): Boolean
    var
        ExpenseReportRuleViolation: Record "Expense Report Rule Violation";
    begin
        ExpenseReportRuleViolation.SetRange("Expense Report No.", ExpenseReportLine."Document No.");
        ExpenseReportRuleViolation.SetRange("Report Line No.", ExpenseReportLine."Line No.");
        ExpenseReportRuleViolation.SetFilter(Description, '@*' + DescriptionPart + '*');
        exit(not ExpenseReportRuleViolation.IsEmpty());
    end;

    [Test]
    procedure FiveDigitReceiptSelectsCardSharingLastFour()
    begin
        // [SCENARIO] Five identification digits distinguish cards sharing their last four digits.
        // [GIVEN] A five-digit provider has cards ending in 00001 and 10001, each with a matching expense.
        // [WHEN] Receipts are matched using the full suffix or only the last four digits.
        // [THEN] The full suffix identifies the correct card, while a wrong-length suffix requires merchant matching.
        CheckConfiguredReceiptSuffix(Enum::"EA Corp Card ID Length"::"5", '00001', '10001');
    end;

    [Test]
    procedure SixDigitReceiptSelectsCardSharingLastFour()
    begin
        // [SCENARIO] Six identification digits distinguish cards sharing their last four digits.
        // [GIVEN] A six-digit provider has cards ending in 000001 and 100001, each with a matching expense.
        // [WHEN] Receipts are matched using the full suffix or only the last four digits.
        // [THEN] The full suffix identifies the correct card, while a wrong-length suffix requires merchant matching.
        CheckConfiguredReceiptSuffix(Enum::"EA Corp Card ID Length"::"6", '000001', '100001');
    end;

    [Test]
    procedure ReceiptUsesEachProvidersIdentificationLength()
    var
        FiveDigitExpense: Record Expense;
        SixDigitExpense: Record Expense;
    begin
        // [SCENARIO] Receipt matching uses each card provider's configured identification length.
        Initialize();

        // [GIVEN] One employee has expenses on five-digit and six-digit providers with overlapping card suffixes.
        CreateExpensesWithDifferentProviderLengths(FiveDigitExpense, SixDigitExpense);

        // [WHEN] Receipts identify either card using its provider's configured number of digits.
        // [THEN] Each receipt finds its own expense, and five digits cannot identify the six-digit card.
        Assert.AreEqual(FiveDigitExpense.SystemId, FindMatch(FiveDigitExpense, WorkDate(), 20, '', '23456'), 'Five digits must identify only cards whose provider uses five digits.');
        Assert.AreEqual(SixDigitExpense.SystemId, FindMatch(FiveDigitExpense, WorkDate(), 20, '', '123456'), 'Six digits must identify only cards whose provider uses six digits.');
        Assert.IsTrue(IsNullGuid(CheckMatch(SixDigitExpense, SixDigitExpense.SystemId, WorkDate(), 20, '23456')), 'A valid suffix for another provider must not match only the trailing part of this card.');
    end;

    [Test]
    procedure BlockedProviderCardDoesNotMatchAnotherProvider()
    var
        CorpCard: Record "EA Corp Card";
        FiveDigitExpense: Record Expense;
        SixDigitExpense: Record Expense;
    begin
        // [SCENARIO] A blocked card's suffix does not fall back to matching an active card from another provider.
        Initialize();

        // [GIVEN] One employee has expenses on five-digit and six-digit providers with overlapping card suffixes.
        CreateExpensesWithDifferentProviderLengths(FiveDigitExpense, SixDigitExpense);

        // [GIVEN] The user's only five-digit card is blocked while the six-digit card remains active.
        CorpCard.Get(FiveDigitExpense."Corporate Card Id");
        CorpCard.Blocked := true;
        CorpCard.Modify(true);

        // [WHEN] Receipts are matched using the providers' configured identification digits.
        // [THEN] Five digits match neither expense, even though merchant, date, and amount match the active six-digit expense.
        Assert.IsTrue(IsNullGuid(FindMatch(FiveDigitExpense, WorkDate(), 20, '23456')), 'A blocked card suffix must not fall back to merchant matching on another provider.');
        Assert.IsTrue(IsNullGuid(CheckMatch(SixDigitExpense, SixDigitExpense.SystemId, WorkDate(), 20, '23456')), 'A blocked five-digit card must keep the suffix constraint active when checking a six-digit expense.');
        Assert.IsTrue(IsNullGuid(CheckMatch(FiveDigitExpense, FiveDigitExpense.SystemId, WorkDate(), 20, '23456')), 'The applicable suffix must not validate the blocked card expense.');

        // [THEN] The active six-digit card still matches its full suffix.
        Assert.AreEqual(SixDigitExpense.SystemId, FindMatch(SixDigitExpense, WorkDate(), 20, '', '123456'), 'Blocking another provider card must not prevent a full six-digit match.');
        Assert.AreEqual(SixDigitExpense.SystemId, CheckMatch(SixDigitExpense, SixDigitExpense.SystemId, WorkDate(), 20, '123456'), 'The active six-digit expense must still validate with its own suffix.');
    end;

    local procedure CreateExpensesWithDifferentProviderLengths(var FiveDigitExpense: Record Expense; var SixDigitExpense: Record Expense)
    var
        CorpCard: Record "EA Corp Card";
        CorpCardProvider: Record "EA Corp Card Provider";
    begin
        CorpCardProvider.Get('CORPCARDCSV');
        CorpCardProvider."No. of Identification Digits" := CorpCardProvider."No. of Identification Digits"::"5";
        CorpCardProvider.Modify();
        CorpCardProvider.Get('CORPCARDXML');
        CorpCardProvider."No. of Identification Digits" := CorpCardProvider."No. of Identification Digits"::"6";
        CorpCardProvider.Modify();
        CorpCard.Get('CORPCARD-0001');
        CorpCard."Masked Card No." := '****23456';
        CorpCard.Modify();
        CreateCardExpense(FiveDigitExpense, CorpCard."Card Id", WorkDate(), 'CONTOSO COFFEE');
        CorpCard.Get('XML-CARD-SAMPLE');
        CorpCard."Expense User No." := FiveDigitExpense."Expense User No.";
        CorpCard."Masked Card No." := '****123456';
        CorpCard.Modify();
        CreateCardExpense(SixDigitExpense, CorpCard."Card Id", WorkDate(), 'CONTOSO COFFEE');
    end;

    local procedure CheckConfiguredReceiptSuffix(IdentificationLength: Enum "EA Corp Card ID Length"; FirstSuffix: Text[6]; SecondSuffix: Text[6])
    var
        CorpCard: Record "EA Corp Card";
        CorpCardProvider: Record "EA Corp Card Provider";
        FirstExpense: Record Expense;
        SecondExpense: Record Expense;
    begin
        Initialize();

        // [GIVEN] Two cards share their last four digits and have expenses with the same date, amount, and merchant.
        CorpCardProvider.Get('CORPCARDCSV');
        CorpCardProvider."No. of Identification Digits" := IdentificationLength;
        CorpCardProvider.Modify();
        CorpCard.Get('CORPCARD-0001');
        CorpCard."Masked Card No." := CopyStr('****' + FirstSuffix, 1, MaxStrLen(CorpCard."Masked Card No."));
        CorpCard.Modify();
        CreateCardExpense(FirstExpense, CorpCard."Card Id", WorkDate(), 'CONTOSO COFFEE');
        CreateCardExpense(SecondExpense, CreateAdditionalCard(CorpCard."Card Id", CopyStr('****' + SecondSuffix, 1, 30)), WorkDate(), 'CONTOSO COFFEE');

        // [WHEN] A receipt identifies the second card using the full configured suffix.
        // [THEN] Only its expense matches, including when checking a selected expense.
        Assert.AreEqual(SecondExpense.SystemId, FindMatch(FirstExpense, WorkDate(), 20, '', SecondSuffix), 'The configured suffix must select only the card it identifies.');
        Assert.IsTrue(IsNullGuid(CheckMatch(FirstExpense, FirstExpense.SystemId, WorkDate(), 20, SecondSuffix)), 'A receipt identifying another card must not fit the selected expense.');
        Assert.AreEqual(SecondExpense.SystemId, CheckMatch(SecondExpense, SecondExpense.SystemId, WorkDate(), 20, SecondSuffix), 'The configured suffix must fit the matching selected expense.');

        // [WHEN] A receipt supplies only four digits instead of the configured length.
        // [THEN] Matching requires the merchant; the partial suffix alone does not establish a card match.
        Assert.AreEqual(FirstExpense.SystemId, FindMatch(FirstExpense, WorkDate(), 20, '0001'), 'A wrong-length suffix must preserve merchant-based matching.');
        Assert.IsTrue(IsNullGuid(FindMatch(FirstExpense, WorkDate(), 20, 'UNRELATED MERCHANT', '0001')), 'A wrong-length suffix must not prove a card payment.');
    end;

    local procedure Initialize()
    begin
        CorpCardTestLib.InitializeCorpCardData();
        LibraryExpense.SetupNumberSeriesInExpenseMgmt();
    end;

    local procedure FindMatch(Expense: Record Expense; ReceiptDate: Date; ReceiptAmount: Decimal): Guid
    begin
        exit(FindMatch(Expense, ReceiptDate, ReceiptAmount, ''));
    end;

    local procedure FindMatch(Expense: Record Expense; ReceiptDate: Date; ReceiptAmount: Decimal; CardLast4: Text): Guid
    begin
        exit(FindMatch(Expense, ReceiptDate, ReceiptAmount, Expense."Merchant Name", CardLast4));
    end;

    local procedure FindMatch(Expense: Record Expense; ReceiptDate: Date; ReceiptAmount: Decimal; ReceiptMerchantName: Text[100]; CardLast4: Text): Guid
    var
        ExpenseUser: Record "Expense User";
    begin
        ExpenseUser.Get(Expense."Expense User No.");
        exit(ReceiptExpenseMatch.FindMatchingExpense(ExpenseUser.SystemId, ReceiptDate, ReceiptAmount, '', ReceiptMerchantName, CardLast4));
    end;

    local procedure CheckMatch(Expense: Record Expense; ExpenseSystemId: Guid; ReceiptDate: Date; ReceiptAmount: Decimal): Guid
    begin
        exit(CheckMatch(Expense, ExpenseSystemId, ReceiptDate, ReceiptAmount, ''));
    end;

    // Checks the receipt for the expense user of Expense against the expense identified by ExpenseSystemId.
    local procedure CheckMatch(Expense: Record Expense; ExpenseSystemId: Guid; ReceiptDate: Date; ReceiptAmount: Decimal; CardLast4: Text): Guid
    var
        ExpenseUser: Record "Expense User";
    begin
        ExpenseUser.Get(Expense."Expense User No.");
        exit(ReceiptExpenseMatch.CheckMatchingExpense(ExpenseUser.SystemId, ExpenseSystemId, ReceiptDate, ReceiptAmount, '', CardLast4));
    end;

    local procedure CreateAdditionalCard(CardId: Code[50]; MaskedCardNo: Text[30]): Code[50]
    var
        CorpCard: Record "EA Corp Card";
    begin
        CorpCard.Get(CardId);
        exit(CorpCardTestLib.CreateAdditionalCard(CorpCard, MaskedCardNo));
    end;

    local procedure CreateCardExpense(var Expense: Record Expense; CardId: Code[50]; ExpenseDate: Date; MerchantName: Text[100])
    var
        CorpCard: Record "EA Corp Card";
        CorpCardTrans: Record "EA Corp Card Trans";
        ExpenseWriter: Codeunit "EA Corp Card Expense Writer";
        ExpenseNo: Code[20];
    begin
        CorpCard.Get(CardId);
        CorpCardTestLib.CreateTransaction(CorpCardTrans, CorpCard);
        ExpenseWriter.CreateDraftFromTrans(CorpCardTrans, ExpenseNo);
        Expense.Get(ExpenseNo);
        Expense."Expense Date" := ExpenseDate;
        Expense."Merchant Name" := MerchantName;
        Expense.Modify();
    end;

    local procedure CreateLinkedManualExpense(var Expense: Record Expense)
    var
        CorpCard: Record "EA Corp Card";
        CorpCardTrans: Record "EA Corp Card Trans";
        ExpenseAgentSetup: Record "Expense Agent Setup";
        CorpCardExpenseMatch: Codeunit "EA Corp Card Expense Match";
    begin
        ExpenseAgentSetup.Get();
        ExpenseAgentSetup.Validate("Require Corporate Card", false);
        ExpenseAgentSetup.Modify(true);
        CorpCard.Get('CORPCARD-0001');
        LibraryExpense.CreateExpense(Expense, CorpCard."Expense User No.", 'AIRLINE', '', '', false, '', 20);
        Expense.Validate("Corporate Card Id", CorpCard."Card Id");
        Expense.Modify(true);
        CorpCardTestLib.CreateTransaction(CorpCardTrans, CorpCard);
        CorpCardExpenseMatch.LinkExpense(CorpCardTrans, Expense."No.");
        CorpCardTrans.Modify(true);
        Expense.Get(Expense."No.");
        Expense.TestField(Source, Expense.Source::Manual);
        Expense.TestField("Receipt Attached", false);
    end;

    local procedure ClearCategory(var Expense: Record Expense)
    begin
        Expense."Expense Category" := '';
        Expense."Expense Subcategory" := '';
        Expense.Modify();
    end;

    local procedure CreateReleasedCardExpenseNotOnReport(var Expense: Record Expense)
    var
        ExpenseCategory: Record "Expense Category";
        ExpensePaymentMethod: Record "Expense Payment Method";
        ReleaseExpenseDocument: Codeunit "Release Expense Document";
    begin
        CreateCardExpense(Expense, 'CORPCARD-0001', WorkDate(), 'CONTOSO COFFEE');
        LibraryExpense.FindExpensePaymentMethod(ExpensePaymentMethod, ExpensePaymentMethod."Reimbursement Type"::"Credit Card");
        LibraryExpense.CreateExpenseCategory(
            ExpenseCategory, ExpenseCategory."Reimbursement Type"::"Credit Card", ExpenseCategory."Expense Detail Required"::" ", ExpensePaymentMethod.Code);
        Expense.Validate("Expense Category", ExpenseCategory.Code);
        Expense.Validate(Description, 'User description');
        Expense.Modify(true);
        ReleaseExpenseDocument.PerformManualCheckAndRelease(Expense);
        Expense.Get(Expense."No.");
        Expense.TestField(Status, Expense.Status::Released);
        Expense.TestField("Expense Report No.", '');
        Expense.TestField("Receipt Attached", false);
    end;

    local procedure CreateDeclaredCardExpenseWithCancelledLineDeclaration(var Expense: Record Expense; var ExpenseReportLine: Record "Expense Report Line")
    var
        ExpenseCategory: Record "Expense Category";
        ExpensePaymentMethod: Record "Expense Payment Method";
        ExpenseAgentSetup: Record "Expense Agent Setup";
        NoReceiptDeclarationMgt: Codeunit "No Receipt Declaration Mgt.";
    begin
        ExpenseAgentSetup.Get();
        ExpenseAgentSetup."Allow No Receipt" := true;
        ExpenseAgentSetup."Use Rules" := false;
        ExpenseAgentSetup.Modify();

        CreateCardExpense(Expense, 'CORPCARD-0001', WorkDate(), 'CONTOSO COFFEE');
        LibraryExpense.FindExpensePaymentMethod(ExpensePaymentMethod, ExpensePaymentMethod."Reimbursement Type"::"Credit Card");
        LibraryExpense.CreateExpenseCategory(
            ExpenseCategory, ExpenseCategory."Reimbursement Type"::"Credit Card", ExpenseCategory."Expense Detail Required"::" ", ExpensePaymentMethod.Code);
        Expense.Validate("Expense Category", ExpenseCategory.Code);
        Expense.Validate(Description, 'Coffee with a client');
        Expense.Modify(true);
        NoReceiptDeclarationMgt.CreateDeclaration(Expense, 'Receipt was lost', true);
        AddCardExpenseToReport(Expense, ExpenseReportLine);
        NoReceiptDeclarationMgt.CancelDeclaration(ExpenseReportLine);
        Expense.Get(Expense."No.");
        Expense.TestField("No Receipt Type", Expense."No Receipt Type"::"Lost Receipt");
    end;

    local procedure AddCardExpenseToReport(var Expense: Record Expense; var ExpenseReportLine: Record "Expense Report Line")
    var
        ExpenseReportHeader: Record "Expense Report Header";
        CreateExpenseReport: Codeunit "Create Expense Report";
    begin
        Expense.Get(Expense."No.");
        LibraryExpense.CreateExpenseReport(ExpenseReportHeader, Expense."Expense User No.", '', Expense."VAT Bus. Posting Group");
        ExpenseReportLine := CreateExpenseReport.AddCardExpenseToExpenseReport(Expense, ExpenseReportHeader);
        ExpenseReportLine.Get(ExpenseReportLine."Document No.", ExpenseReportLine."Line No.");
        Expense.Get(Expense."No.");
    end;

    local procedure CreateReceiptNotNeededCardLineOverMaxAmount(var Expense: Record Expense; var ExpenseReportLine: Record "Expense Report Line")
    var
        ExpenseCategory: Record "Expense Category";
        ExpenseRuleHeader: Record "Expense Rule Header";
        ExpenseRuleCondition: Record "Expense Rule Condition";
    begin
        LibraryExpense.CreateExpenseCategory(ExpenseCategory, ExpenseCategory."Reimbursement Type"::"Employee Paid", ExpenseCategory."Expense Detail Required"::" ");
        LibraryExpense.CreateExpenseRuleWithCondition(
            ExpenseRuleHeader, ExpenseRuleCondition, ExpenseCategory.Code, '', 0D, ExpenseRuleHeader."Justification Required"::"Against Conditions", '', '',
            ExpenseRuleCondition."Condition Type"::"Max Amount", 10);
        LibraryExpense.CreateExpenseRuleCondition(ExpenseRuleCondition, ExpenseRuleHeader, ExpenseRuleCondition."Condition Type"::"At Least Justification Needed", 15);

        // Amount conditions are evaluated for itemized, participant and mileage lines.
        CreateCardExpense(Expense, 'CORPCARD-0001', WorkDate(), 'CONTOSO COFFEE');
        AddCardExpenseToReport(Expense, ExpenseReportLine);
        Expense."No Receipt Type" := Expense."No Receipt Type"::"Receipt not needed";
        Expense.Modify();
        ExpenseReportLine.Validate("Expense Category", ExpenseCategory.Code);
        ExpenseReportLine.Modify(true);
        ExpenseReportLine."Expense Detail Required" := ExpenseReportLine."Expense Detail Required"::Itemize;
        ExpenseReportLine."No Receipt Type" := ExpenseReportLine."No Receipt Type"::"Receipt not needed";
        ExpenseReportLine.Modify();
    end;

    local procedure CreateCardReceiptData(var CardReceiptData: Record "EA Card Receipt Data"; Expense: Record Expense)
    var
        ContentOutStream: OutStream;
    begin
        CardReceiptData.Init();
        CardReceiptData."Expense SystemId" := Expense.SystemId;
        CardReceiptData."Expense No." := Expense."No.";
        CardReceiptData."File Name" := 'receipt.pdf';
        CardReceiptData."Attachment Content".CreateOutStream(ContentOutStream);
        ContentOutStream.WriteText('receipt');
        CardReceiptData.Insert(true);
    end;

    local procedure AssertCardReceiptDataExists(ReceiptDataId: Guid; Expected: Boolean)
    var
        CardReceiptData: Record "EA Card Receipt Data";
    begin
        CardReceiptData.SetRange(Id, ReceiptDataId);
        if Expected then
            Assert.RecordIsNotEmpty(CardReceiptData)
        else
            Assert.RecordIsEmpty(CardReceiptData);
    end;

    local procedure AddCardReceiptParticipant(CardReceiptData: Record "EA Card Receipt Data"; ParticipantName: Text[100])
    var
        CardReceiptParticipant: Record "EA Card Receipt Participant";
    begin
        CardReceiptParticipant.Init();
        CardReceiptParticipant."Receipt Data Id" := CardReceiptData.Id;
        CardReceiptParticipant."Line No." := 10000;
        CardReceiptParticipant."Participant Type" := CardReceiptParticipant."Participant Type"::External;
        CardReceiptParticipant."Participant Name" := ParticipantName;
        CardReceiptParticipant.Insert(true);
    end;

    local procedure AddCardReceiptVATSpec(CardReceiptData: Record "EA Card Receipt Data"; LineNo: Integer; VATPct: Decimal; VATBaseAmount: Decimal; VATAmount: Decimal)
    var
        CardReceiptVATSpec: Record "EA Card Receipt VAT Spec.";
    begin
        CardReceiptVATSpec.Init();
        CardReceiptVATSpec."Receipt Data Id" := CardReceiptData.Id;
        CardReceiptVATSpec."Line No." := LineNo;
        CardReceiptVATSpec."VAT %" := VATPct;
        CardReceiptVATSpec."VAT Base Amount" := VATBaseAmount;
        CardReceiptVATSpec."VAT Amount" := VATAmount;
        CardReceiptVATSpec.Amount := VATBaseAmount + VATAmount;
        CardReceiptVATSpec.Insert(true);
    end;

    local procedure AddCardReceiptItem(CardReceiptData: Record "EA Card Receipt Data"; ExpenseSubcategoryCode: Code[20]; ItemAmount: Decimal)
    var
        CardReceiptItem: Record "EA Card Receipt Item";
    begin
        CardReceiptItem.Init();
        CardReceiptItem."Receipt Data Id" := CardReceiptData.Id;
        CardReceiptItem."Line No." := 10000;
        CardReceiptItem."Expense Subcategory Code" := ExpenseSubcategoryCode;
        CardReceiptItem."Start Date" := WorkDate();
        CardReceiptItem.Quantity := 1;
        CardReceiptItem."Daily Rate" := ItemAmount;
        CardReceiptItem.Insert(true);
    end;

    local procedure CreateCardExpenseWithAppliedReceipt(var Expense: Record Expense; var ExpenseUser: Record "Expense User")
    var
        CardReceiptData: Record "EA Card Receipt Data";
        ExpenseReportLine: Record "Expense Report Line";
    begin
        CreateCardExpense(Expense, 'CORPCARD-0001', WorkDate(), 'CONTOSO COFFEE');
        AddCardExpenseToReport(Expense, ExpenseReportLine);
        CreateCardReceiptData(CardReceiptData, Expense);
        CardReceiptDataApply.Apply(CardReceiptData);
        Expense.Get(Expense."No.");
        ExpenseUser.Get(Expense."Expense User No.");
    end;

    local procedure ReplaceReceipt(var Expense: Record Expense; FileName: Text[250])
    var
        CardReceiptData: Record "EA Card Receipt Data";
    begin
        Expense.Get(Expense."No.");
        CreateCardReceiptData(CardReceiptData, Expense);
        CardReceiptData."File Name" := FileName;
        CardReceiptData."Replace Receipt" := true;
        CardReceiptData.Modify();
        CardReceiptDataApply.Apply(CardReceiptData);
    end;

    local procedure AddSupportingAttachment(var DocumentAttachment: Record "Document Attachment"; TableId: Integer; No: Code[20]; LineNo: Integer)
    var
        TempBlob: Codeunit "Temp Blob";
        ContentInStream: InStream;
        ContentOutStream: OutStream;
    begin
        TempBlob.CreateOutStream(ContentOutStream);
        ContentOutStream.WriteText('supporting');
        TempBlob.CreateInStream(ContentInStream);
        DocumentAttachment.Init();
        DocumentAttachment."Document Type" := DocumentAttachment."Document Type"::Expense;
        DocumentAttachment."Table ID" := TableId;
        DocumentAttachment."No." := No;
        DocumentAttachment."Line No." := LineNo;
        DocumentAttachment."File Name" := 'supporting';
        DocumentAttachment."File Extension" := 'pdf';
        DocumentAttachment."Document Reference ID".ImportStream(ContentInStream, 'supporting.pdf');
        DocumentAttachment.Insert(true);
    end;

    local procedure CountAttachments(TableId: Integer; No: Code[20]; LineNo: Integer): Integer
    var
        DocumentAttachment: Record "Document Attachment";
    begin
        DocumentAttachment.SetRange("Table ID", TableId);
        DocumentAttachment.SetRange("No.", No);
        DocumentAttachment.SetRange("Line No.", LineNo);
        exit(DocumentAttachment.Count());
    end;
}
