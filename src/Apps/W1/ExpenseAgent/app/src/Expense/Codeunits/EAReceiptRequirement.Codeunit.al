// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.ExpenseAgent;

using Microsoft.Finance.Currency;

/// <summary>
/// Calculates the local currency amount of an expense and whether it needs a receipt. Expenses, expense report lines and
/// the receipt requirement check API use the same procedures, so a check returns what a saved expense would get.
/// </summary>
codeunit 7451 "EA Receipt Requirement"
{
    Access = Internal;

    var
        ReceiptDatedBeforeExchRateErr: Label 'You cannot upload a receipt dated before %1 for currency %2. Please update the Currency Exchange Rates setup or contact your administrator before proceeding.', Comment = '%1 = Currency Date, %2 = Currency Code';

    /// <summary>
    /// Returns the exchange rate of the currency on the expense date, or on the work date when the expense has no date.
    /// Fails when the currency has no exchange rate on that date. Returns 0 for the local currency.
    /// </summary>
    procedure GetCurrencyFactor(CurrencyCode: Code[10]; ExpenseDate: Date): Decimal
    var
        CurrencyExchangeRate: Record "Currency Exchange Rate";
        UpdateCurrencyExchangeRates: Codeunit "Update Currency Exchange Rates";
        CurrencyDate: Date;
    begin
        if CurrencyCode = '' then
            exit(0);

        CurrencyDate := GetCurrencyDate(ExpenseDate);
        if not UpdateCurrencyExchangeRates.ExchangeRatesForCurrencyExist(CurrencyDate, CurrencyCode) then
            Error(ReceiptDatedBeforeExchRateErr, CurrencyDate, CurrencyCode);
        exit(CurrencyExchangeRate.ExchangeRate(CurrencyDate, CurrencyCode));
    end;

    /// <summary>
    /// Converts an expense amount to the local currency with the currency factor from GetCurrencyFactor.
    /// </summary>
    procedure CalcAmountLCY(Amount: Decimal; CurrencyCode: Code[10]; ExpenseDate: Date; CurrencyFactor: Decimal): Decimal
    var
        Currency: Record Currency;
        CurrencyExchangeRate: Record "Currency Exchange Rate";
    begin
        if CurrencyCode = '' then
            exit(Amount);

        Currency.Initialize(CurrencyCode);
        exit(
            Round(
                CurrencyExchangeRate.ExchangeAmtFCYToLCY(GetCurrencyDate(ExpenseDate), CurrencyCode, Amount, CurrencyFactor),
                Currency."Amount Rounding Precision"));
    end;

    /// <summary>
    /// An expense needs no receipt when Allow No Receipt is enabled and its local currency amount is strictly below the
    /// category's Amount Limit for No Receipt.
    /// </summary>
    procedure IsReceiptNotNeeded(ExpenseCategoryCode: Code[20]; AmountLCY: Decimal): Boolean
    var
        ExpenseAgentSetup: Record "Expense Agent Setup";
        ExpenseCategory: Record "Expense Category";
    begin
        ExpenseAgentSetup.GetRecordOnce();
        if not ExpenseAgentSetup."Allow No Receipt" then
            exit(false);
        ExpenseCategory.SetLoadFields("Amount Limit for No Receipt");
        if not ExpenseCategory.Get(ExpenseCategoryCode) then
            exit(false);
        exit(AmountLCY < ExpenseCategory."Amount Limit for No Receipt");
    end;

    /// <summary>
    /// Sets Receipt Required of a receipt requirement check from its category, amount, currency and expense date, as for a
    /// new expense. Nothing is saved.
    /// </summary>
    procedure Check(var ReceiptReqCheckBuffer: Record "EA Receipt Req. Check Buffer")
    var
        ExpenseCategory: Record "Expense Category";
        CurrencyFactor: Decimal;
        AmountLCY: Decimal;
    begin
        ReceiptReqCheckBuffer.TestField("Expense Category");
        ReceiptReqCheckBuffer.TestField(Amount);
        ExpenseCategory.Get(ReceiptReqCheckBuffer."Expense Category");

        CurrencyFactor := GetCurrencyFactor(ReceiptReqCheckBuffer."Currency Code", ReceiptReqCheckBuffer."Expense Date");
        AmountLCY := CalcAmountLCY(ReceiptReqCheckBuffer.Amount, ReceiptReqCheckBuffer."Currency Code", ReceiptReqCheckBuffer."Expense Date", CurrencyFactor);

        if IsReceiptNotNeeded(ExpenseCategory.Code, AmountLCY) then begin
            ReceiptReqCheckBuffer."Receipt Required" := false;
            exit;
        end;

        // Only these enforcements block release without a receipt; a warning only notifies the user.
        ReceiptReqCheckBuffer."Receipt Required" := ExpenseCategory."Attachment Enforcement" in
            [ExpenseCategory."Attachment Enforcement"::Error, ExpenseCategory."Attachment Enforcement"::"Not needed under limit"];
    end;

    local procedure GetCurrencyDate(ExpenseDate: Date): Date
    begin
        if ExpenseDate <> 0D then
            exit(ExpenseDate);
        exit(WorkDate());
    end;
}
