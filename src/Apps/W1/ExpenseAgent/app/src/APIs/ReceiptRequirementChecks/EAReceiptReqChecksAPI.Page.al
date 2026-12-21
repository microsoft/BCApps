// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.ExpenseAgent;

page 7426 "EA Receipt Req. Checks API"
{
    PageType = API;
    APIPublisher = 'microsoft';
    APIGroup = 'expense';
    APIVersion = 'beta';
    EntityName = 'receiptRequirementCheck';
    EntitySetName = 'receiptRequirementChecks';
    EntityCaption = 'Receipt Requirement Check';
    EntitySetCaption = 'Receipt Requirement Checks';
    SourceTable = "EA Receipt Req. Check Buffer";
    SourceTableTemporary = true;
    ODataKeyFields = Id;
    DelayedInsert = true;
    InsertAllowed = true;
    ModifyAllowed = false;
    DeleteAllowed = false;
    Extensible = false;
    AboutTitle = 'Receipt Requirement Checks';
    AboutText = 'Returns whether an expense with the given category, amount, currency and date needs a receipt, calculated as for a saved expense. It only reads data and never creates or changes an expense.';

    layout
    {
        area(Content)
        {
            repeater(General)
            {
                field(id; Rec.Id)
                {
                    Caption = 'Id';
                    Editable = false;
                }
                field(expenseCategory; Rec."Expense Category")
                {
                    Caption = 'Expense Category';
                }
                field(amount; Rec.Amount)
                {
                    Caption = 'Amount';
                }
                field(currencyCode; CurrencyCodeDisplay)
                {
                    Caption = 'Currency Code';
                    ToolTip = 'Specifies the currency of the amount. Leave blank for the local currency.';

                    trigger OnValidate()
                    begin
                        Rec.Validate("Currency Code", CurrencyHelper.GetCurrencyCodeFromAPI(CurrencyCodeDisplay));
                    end;
                }
                field(expenseDate; Rec."Expense Date")
                {
                    Caption = 'Expense Date';
                }
                field(receiptRequired; Rec."Receipt Required")
                {
                    Caption = 'Receipt Required';
                    Editable = false;
                }
            }
        }
    }

    trigger OnInit()
    var
        ExpenseAgentAPIValidation: Codeunit "Expense Agent API Validation";
    begin
        ExpenseAgentAPIValidation.VerifyAgentAccess();
    end;

    trigger OnAfterGetRecord()
    begin
        CurrencyCodeDisplay := CurrencyHelper.GetCurrencyCodeForAPI(Rec."Currency Code");
    end;

    trigger OnNewRecord(BelowxRec: Boolean)
    begin
        CurrencyCodeDisplay := '';
    end;

    trigger OnInsertRecord(BelowxRec: Boolean): Boolean
    var
        ExpenseUser: Record "Expense User";
        ReceiptRequirement: Codeunit "EA Receipt Requirement";
    begin
        Rec.Id := CreateGuid();
        Rec."Expense User SystemId" := GetScopedExpenseUserSystemId();
        if IsNullGuid(Rec."Expense User SystemId") or not ExpenseUser.GetBySystemId(Rec."Expense User SystemId") then
            Error(ExpenseUserRequiredErr, ReceiptReqChecksRouteTok);
        ReceiptRequirement.Check(Rec);
        Rec.Insert();
        exit(false);
    end;

    var
        CurrencyHelper: Codeunit "Expense API Currency Helper";
        CurrencyCodeDisplay: Code[10];
        ExpenseUserRequiredErr: Label 'A receipt requirement check must be requested for an existing expense user through %1.', Comment = '%1 = API route';
        ReceiptReqChecksRouteTok: Label 'expenseUsers({id})/receiptRequirementChecks', Locked = true;

    // The expense user comes only from the expenseUsers({id}) navigation link, never from the request body.
    local procedure GetScopedExpenseUserSystemId() ExpenseUserSystemId: Guid
    var
        UserFilter: Text;
        OriginalFilterGroup: Integer;
    begin
        OriginalFilterGroup := Rec.FilterGroup();
        Rec.FilterGroup(4);
        UserFilter := Rec.GetFilter("Expense User SystemId");
        Rec.FilterGroup(OriginalFilterGroup);
        if UserFilter <> '' then
            if Evaluate(ExpenseUserSystemId, UserFilter) then;
    end;
}
