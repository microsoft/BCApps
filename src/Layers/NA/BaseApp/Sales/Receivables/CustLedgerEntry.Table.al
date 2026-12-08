// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Sales.Receivables;

using Microsoft.Bank.BankAccount;
using Microsoft.Bank.DirectDebit;
using Microsoft.CRM.Team;
using Microsoft.EServices.EDocument;
using Microsoft.Finance.Currency;
using Microsoft.Finance.Dimension;
using Microsoft.Finance.GeneralLedger.Account;
using Microsoft.Finance.GeneralLedger.Journal;
using Microsoft.Finance.GeneralLedger.Ledger;
using Microsoft.Finance.ReceivablesPayables;
using Microsoft.Finance.VAT.Ledger;
using Microsoft.Finance.VAT.Setup;
using Microsoft.FixedAssets.FixedAsset;
using Microsoft.Foundation.Attachment;
using Microsoft.Foundation.AuditCodes;
using Microsoft.Foundation.NoSeries;
using Microsoft.Foundation.PaymentTerms;
using Microsoft.Intercompany.Partner;
using Microsoft.Purchases.Vendor;
using Microsoft.Sales.Customer;
using Microsoft.Sales.FinanceCharge;
using Microsoft.Sales.History;
using Microsoft.Sales.Reminder;
using Microsoft.Utilities;
using System.IO;
using System.Security.AccessControl;
using System.Utilities;

/// <summary>
/// Stores customer ledger entries representing all financial transactions posted to customer accounts, including invoices, payments, credit memos, and finance charges.
/// </summary>
table 21 "Cust. Ledger Entry"
{
    Caption = 'Cust. Ledger Entry';
    DrillDownPageID = "Customer Ledger Entries";
    LookupPageID = "Customer Ledger Entries";
    Permissions = tabledata "Reminder/Fin. Charge Entry" = R;
    DataClassification = CustomerContent;

    fields
    {
        /// <summary>
        /// Specifies the unique sequential number assigned to this customer ledger entry.
        /// </summary>
        field(1; "Entry No."; BigInteger)
        {
            Caption = 'Entry No.';
            ToolTip = 'Specifies the number of the entry, as assigned from the specified number series when the entry was created.';
        }
        /// <summary>
        /// Specifies the customer account number associated with this ledger entry.
        /// </summary>
        field(3; "Customer No."; Code[20])
        {
            Caption = 'Customer No.';
            TableRelation = Customer;
            ToolTip = 'Specifies the customer account number that the entry is linked to.';
        }
        /// <summary>
        /// Specifies the date when the transaction was posted to the general ledger.
        /// </summary>
        field(4; "Posting Date"; Date)
        {
            Caption = 'Posting Date';
            ToolTip = 'Specifies the customer entry''s posting date.';
        }
        /// <summary>
        /// Specifies the type of document that created this entry, such as Invoice, Credit Memo, Payment, or Reminder.
        /// </summary>
        field(5; "Document Type"; Enum "Gen. Journal Document Type")
        {
            Caption = 'Document Type';
            ToolTip = 'Specifies the document type that the customer entry belongs to.';
        }
        /// <summary>
        /// Specifies the document number of the source document that generated this entry.
        /// </summary>
        field(6; "Document No."; Code[20])
        {
            Caption = 'Document No.';
            ToolTip = 'Specifies the entry''s document number.';

            trigger OnLookup()
            var
                IncomingDocument: Record "Incoming Document";
            begin
                IncomingDocument.HyperlinkToDocument("Document No.", "Posting Date");
            end;
        }
        /// <summary>
        /// Specifies a text description of the transaction represented by this entry.
        /// </summary>
        field(7; Description; Text[100])
        {
            Caption = 'Description';
            ToolTip = 'Specifies a description of the customer entry.';
        }
        /// <summary>
        /// Specifies the name of the customer associated with this ledger entry.
        /// </summary>
        field(8; "Customer Name"; Text[100])
        {
            Caption = 'Customer Name';
            ToolTip = 'Specifies the customer name that the entry is linked to.';
        }
        /// <summary>
        /// Specifies the customer's own reference number for the transaction.
        /// </summary>
        field(10; "Your Reference"; Text[35])
        {
            Caption = 'Your Reference';
            DataClassification = CustomerContent;
            ToolTip = 'Specifies the customer''s reference.';
        }
        /// <summary>
        /// Specifies the currency in which the transaction amount is expressed.
        /// </summary>
        field(11; "Currency Code"; Code[10])
        {
            Caption = 'Currency Code';
            TableRelation = Currency;
            ToolTip = 'Specifies the currency code for the amount on the line.';
        }
        /// <summary>
        /// Contains the total transaction amount in the original currency, calculated from detailed ledger entries.
        /// </summary>
        field(13; Amount; Decimal)
        {
            AutoFormatExpression = Rec."Currency Code";
            AutoFormatType = 1;
            CalcFormula = sum("Detailed Cust. Ledg. Entry".Amount where("Ledger Entry Amount" = const(true),
                                                                         "Cust. Ledger Entry No." = field("Entry No."),
                                                                         "Posting Date" = field("Date Filter")));
            Caption = 'Amount';
            Editable = false;
            FieldClass = FlowField;
            ToolTip = 'Specifies the amount of the entry.';
        }
        /// <summary>
        /// Contains the outstanding balance that has not yet been applied or paid, in the original currency.
        /// </summary>
        field(14; "Remaining Amount"; Decimal)
        {
            AutoFormatExpression = Rec."Currency Code";
            AutoFormatType = 1;
            CalcFormula = sum("Detailed Cust. Ledg. Entry".Amount where("Cust. Ledger Entry No." = field("Entry No."),
                                                                         "Posting Date" = field("Date Filter"),
                                                                         "Excluded from calculation" = const(false)));
            Caption = 'Remaining Amount';
            Editable = false;
            FieldClass = FlowField;
            ToolTip = 'Specifies the amount that remains to be applied to before the entry has been completely applied.';
        }
        /// <summary>
        /// Contains the original transaction amount in local currency when the entry was first created.
        /// </summary>
        field(15; "Original Amt. (LCY)"; Decimal)
        {
            AutoFormatType = 1;
            AutoFormatExpression = '';
            CalcFormula = sum("Detailed Cust. Ledg. Entry"."Amount (LCY)" where("Cust. Ledger Entry No." = field("Entry No."),
                                                                                 "Entry Type" = filter("Initial Entry"),
                                                                                 "Posting Date" = field("Date Filter")));
            Caption = 'Original Amt. (LCY)';
            Editable = false;
            FieldClass = FlowField;
            ToolTip = 'Specifies the amount that the entry originally consisted of, in LCY.';
        }
        /// <summary>
        /// Contains the outstanding balance that has not yet been applied or paid, expressed in local currency.
        /// </summary>
        field(16; "Remaining Amt. (LCY)"; Decimal)
        {
            AutoFormatType = 1;
            AutoFormatExpression = '';
            CalcFormula = sum("Detailed Cust. Ledg. Entry"."Amount (LCY)" where("Cust. Ledger Entry No." = field("Entry No."),
                                                                                 "Posting Date" = field("Date Filter"),
                                                                                 "Excluded from calculation" = const(false)));
            Caption = 'Remaining Amt. (LCY)';
            Editable = false;
            FieldClass = FlowField;
            ToolTip = 'Specifies the amount that remains to be applied to before the entry is totally applied to.';
        }
        /// <summary>
        /// Contains the total transaction amount expressed in local currency, calculated from detailed ledger entries.
        /// </summary>
        field(17; "Amount (LCY)"; Decimal)
        {
            AutoFormatType = 1;
            AutoFormatExpression = '';
            CalcFormula = sum("Detailed Cust. Ledg. Entry"."Amount (LCY)" where("Ledger Entry Amount" = const(true),
                                                                                 "Cust. Ledger Entry No." = field("Entry No."),
                                                                                 "Posting Date" = field("Date Filter")));
            Caption = 'Amount (LCY)';
            Editable = false;
            FieldClass = FlowField;
            ToolTip = 'Specifies the amount of the entry in LCY.';
        }
        /// <summary>
        /// Stores the total sales amount excluding VAT in local currency for statistical purposes.
        /// </summary>
        field(18; "Sales (LCY)"; Decimal)
        {
            AutoFormatType = 1;
            AutoFormatExpression = '';
            Caption = 'Sales (LCY)';
            ToolTip = 'Specifies the total sales amount excl. VAT to the customer in LCY.';
        }
        /// <summary>
        /// Stores the profit amount from the sales transaction in local currency.
        /// </summary>
        field(19; "Profit (LCY)"; Decimal)
        {
            AutoFormatType = 1;
            AutoFormatExpression = '';
            Caption = 'Profit (LCY)';
        }
        /// <summary>
        /// Stores the invoice discount amount granted to the customer in local currency.
        /// </summary>
        field(20; "Inv. Discount (LCY)"; Decimal)
        {
            AutoFormatType = 1;
            AutoFormatExpression = '';
            Caption = 'Inv. Discount (LCY)';
        }
        /// <summary>
        /// Specifies the customer who purchased the goods or services, which may differ from the bill-to customer.
        /// </summary>
        field(21; "Sell-to Customer No."; Code[20])
        {
            Caption = 'Sell-to Customer No.';
            TableRelation = Customer;
        }
        /// <summary>
        /// Specifies the posting group that determines the general ledger accounts used for posting customer transactions.
        /// </summary>
        field(22; "Customer Posting Group"; Code[20])
        {
            Caption = 'Customer Posting Group';
            TableRelation = "Customer Posting Group";
            ToolTip = 'Specifies the customer''s market type to link business transactions to.';
        }
        /// <summary>
        /// Specifies the first global dimension value used for analysis and reporting of this entry.
        /// </summary>
        field(23; "Global Dimension 1 Code"; Code[20])
        {
            CaptionClass = '1,1,1';
            Caption = 'Global Dimension 1 Code';
            TableRelation = "Dimension Value".Code where("Global Dimension No." = const(1));
            ToolTip = 'Specifies the code for the global dimension that is linked to the record or entry for analysis purposes. Two global dimensions, typically for the company''s most important activities, are available on all cards, documents, reports, and lists.';
        }
        /// <summary>
        /// Specifies the second global dimension value used for analysis and reporting of this entry.
        /// </summary>
        field(24; "Global Dimension 2 Code"; Code[20])
        {
            CaptionClass = '1,1,2';
            Caption = 'Global Dimension 2 Code';
            TableRelation = "Dimension Value".Code where("Global Dimension No." = const(2));
            ToolTip = 'Specifies the code for the global dimension that is linked to the record or entry for analysis purposes. Two global dimensions, typically for the company''s most important activities, are available on all cards, documents, reports, and lists.';
        }
        /// <summary>
        /// Specifies the salesperson responsible for the customer or the transaction.
        /// </summary>
        field(25; "Salesperson Code"; Code[20])
        {
            Caption = 'Salesperson Code';
            TableRelation = "Salesperson/Purchaser";
            ToolTip = 'Specifies the code for the salesperson whom the entry is linked to.';
        }
        /// <summary>
        /// Specifies the user who posted this ledger entry for audit trail purposes.
        /// </summary>
        field(27; "User ID"; Code[50])
        {
            Caption = 'User ID';
            DataClassification = EndUserIdentifiableInformation;
            TableRelation = User."User Name";
            ValidateTableRelation = false;
            ToolTip = 'Specifies the ID of the user who posted the entry, to be used, for example, in the change log.';
        }
        /// <summary>
        /// Specifies the source code identifying the origin of the transaction, such as Sales Journal or Cash Receipt.
        /// </summary>
        field(28; "Source Code"; Code[10])
        {
            Caption = 'Source Code';
            TableRelation = "Source Code";
            ToolTip = 'Specifies the source code that specifies where the entry was created.';
        }
        /// <summary>
        /// Indicates that this entry is excluded from payment suggestions, reminders, or finance charge calculations.
        /// </summary>
        field(33; "On Hold"; Code[3])
        {
            Caption = 'On Hold';
            ToolTip = 'Specifies that the related entry represents an unpaid invoice for which either a payment suggestion, a reminder, or a finance charge memo exists.';

            trigger OnValidate()
            var
                GenJournalLine: Record "Gen. Journal Line";
            begin
                if "On Hold" = xRec."On Hold" then
                    exit;
                GenJournalLine.Reset();
                GenJournalLine.SetLoadFields("On Hold");
                GenJournalLine.SetRange("Account Type", GenJournalLine."Account Type"::Customer);
                GenJournalLine.SetRange("Account No.", "Customer No.");
                GenJournalLine.SetRange("Applies-to Doc. Type", "Document Type");
                GenJournalLine.SetRange("Applies-to Doc. No.", "Document No.");
                GenJournalLine.SetRange("On Hold", xRec."On Hold");
                if GenJournalLine.FIndFirst() then
                    if not Confirm(
                        StrSubstNo(
                            NetBalanceOnHoldErr,
                            GenJournalLine."Journal Template Name", GenJournalLine."Journal Batch Name", GenJournalLine."Line No."))
                    then
                        Error('');
            end;
        }
        /// <summary>
        /// Specifies the document type of the entry to which this entry is applied.
        /// </summary>
        field(34; "Applies-to Doc. Type"; Enum "Gen. Journal Document Type")
        {
            Caption = 'Applies-to Doc. Type';
        }
        /// <summary>
        /// Specifies the document number of the entry to which this entry is applied.
        /// </summary>
        field(35; "Applies-to Doc. No."; Code[20])
        {
            Caption = 'Applies-to Doc. No.';
        }
        /// <summary>
        /// Indicates whether this entry has an outstanding balance that has not been fully applied or paid.
        /// </summary>
        field(36; Open; Boolean)
        {
            Caption = 'Open';
            ToolTip = 'Specifies whether the amount on the entry has been fully paid or there is still a remaining amount that must be applied to.';
        }
        /// <summary>
        /// Specifies the date by which payment is expected from the customer.
        /// </summary>
        field(37; "Due Date"; Date)
        {
            Caption = 'Due Date';
            ToolTip = 'Specifies the due date on the entry.';

            trigger OnValidate()
            var
                ReminderEntry: Record "Reminder/Fin. Charge Entry";
                ReminderIssue: Codeunit "Reminder-Issue";
            begin
                TestField(Open, true);
                if "Due Date" <> xRec."Due Date" then begin
                    ReminderEntry.SetCurrentKey("Customer Entry No.", Type);
                    ReminderEntry.SetRange("Customer Entry No.", "Entry No.");
                    ReminderEntry.SetRange(Type, ReminderEntry.Type::Reminder);
                    ReminderEntry.SetRange("Reminder Level", "Last Issued Reminder Level");
                    if ReminderEntry.FindLast() then
                        ReminderIssue.ChangeDueDate(ReminderEntry, "Due Date", xRec."Due Date");
                end;
            end;
        }
        /// <summary>
        /// Specifies the last date on which the customer can pay to receive a payment discount.
        /// </summary>
        field(38; "Pmt. Discount Date"; Date)
        {
            Caption = 'Pmt. Discount Date';
            ToolTip = 'Specifies the date on which the amount in the entry must be paid for a payment discount to be granted.';

            trigger OnValidate()
            begin
                TestField(Open, true);
            end;
        }
        /// <summary>
        /// Stores the original payment discount amount that could be granted if paid before the discount date.
        /// </summary>
        field(39; "Original Pmt. Disc. Possible"; Decimal)
        {
            AutoFormatExpression = Rec."Currency Code";
            AutoFormatType = 1;
            Caption = 'Original Pmt. Disc. Possible';
            Editable = false;
            ToolTip = 'Specifies the discount that the customer can obtain if the entry is applied to before the payment discount date.';
        }
        /// <summary>
        /// Stores the payment discount amount that was actually granted to the customer in local currency.
        /// </summary>
        field(40; "Pmt. Disc. Given (LCY)"; Decimal)
        {
            AutoFormatType = 1;
            AutoFormatExpression = '';
            Caption = 'Pmt. Disc. Given (LCY)';
        }
        /// <summary>
        /// Stores the original payment discount amount in local currency that could be granted if paid before the discount date.
        /// </summary>
        field(42; "Orig. Pmt. Disc. Possible(LCY)"; Decimal)
        {
            AutoFormatType = 1;
            AutoFormatExpression = '';
            Caption = 'Orig. Pmt. Disc. Possible (LCY)';
            Editable = false;
        }
        /// <summary>
        /// Indicates whether this entry represents a debit (positive) or credit (negative) amount.
        /// </summary>
        field(43; Positive; Boolean)
        {
            Caption = 'Positive';
            ToolTip = 'Specifies if the entry to be applied is positive.';
        }
        /// <summary>
        /// Specifies the entry number of the customer ledger entry that closed this entry through application.
        /// </summary>
        field(44; "Closed by Entry No."; BigInteger)
        {
            Caption = 'Closed by Entry No.';
            TableRelation = "Cust. Ledger Entry";
        }
        /// <summary>
        /// Specifies the date when this entry was closed through application of payments or credit memos.
        /// </summary>
        field(45; "Closed at Date"; Date)
        {
            Caption = 'Closed at Date';
            ToolTip = 'Specifies when the entry was closed.';
        }
        /// <summary>
        /// Stores the amount in the original currency that was applied to close this entry.
        /// </summary>
        field(46; "Closed by Amount"; Decimal)
        {
            AutoFormatExpression = Rec."Currency Code";
            AutoFormatType = 1;
            Caption = 'Closed by Amount';
            ToolTip = 'Specifies the amount that the entry was finally applied to (closed) with.';
        }
        /// <summary>
        /// Specifies an identifier used to group entries that will be applied together in a single application operation.
        /// </summary>
        field(47; "Applies-to ID"; Code[50])
        {
            Caption = 'Applies-to ID';
            ToolTip = 'Specifies the ID of entries that will be applied to when you choose the Apply Entries action.';

            trigger OnValidate()
            begin
                TestField(Open, true);
            end;
        }
        /// <summary>
        /// Specifies the journal template from which this entry was posted.
        /// </summary>
        field(48; "Journal Templ. Name"; Code[10])
        {
            Caption = 'Journal Template Name';
        }
        /// <summary>
        /// Specifies the journal batch from which this entry was posted.
        /// </summary>
        field(49; "Journal Batch Name"; Code[10])
        {
            Caption = 'Journal Batch Name';
        }
        /// <summary>
        /// Specifies a supplementary code that provides additional context about the purpose of this transaction.
        /// </summary>
        field(50; "Reason Code"; Code[10])
        {
            Caption = 'Reason Code';
            TableRelation = "Reason Code";
            ToolTip = 'Specifies the reason code, a supplementary source code that enables you to trace the entry.';
        }
        /// <summary>
        /// Specifies the type of balancing account used in the original transaction, such as G/L Account, Bank Account, or Vendor.
        /// </summary>
        field(51; "Bal. Account Type"; Enum "Gen. Journal Account Type")
        {
            Caption = 'Bal. Account Type';
            ToolTip = 'Specifies the type of account that a balancing entry is posted to, such as BANK for a cash account.';
        }
        /// <summary>
        /// Specifies the account number of the balancing account used in the original transaction.
        /// </summary>
        field(52; "Bal. Account No."; Code[20])
        {
            Caption = 'Bal. Account No.';
            TableRelation = if ("Bal. Account Type" = const("G/L Account")) "G/L Account"
            else
            if ("Bal. Account Type" = const(Customer)) Customer
            else
            if ("Bal. Account Type" = const(Vendor)) Vendor
            else
            if ("Bal. Account Type" = const("Bank Account")) "Bank Account"
            else
            if ("Bal. Account Type" = const("Fixed Asset")) "Fixed Asset";
            ToolTip = 'Specifies the number of the general ledger, customer, vendor, or bank account that the balancing entry is posted to, such as a cash account for cash purchases.';
        }
        /// <summary>
        /// Specifies the transaction number that links all entries posted in the same posting operation.
        /// </summary>
        field(53; "Transaction No."; BigInteger)
        {
            Caption = 'Transaction No.';
            TableRelation = "G/L Transaction";
            ToolTip = 'Specifies the transaction number that groups related G/L entries from the same posting.';
        }
        /// <summary>
        /// Stores the amount in local currency that was applied to close this entry.
        /// </summary>
        field(54; "Closed by Amount (LCY)"; Decimal)
        {
            AutoFormatType = 1;
            AutoFormatExpression = '';
            Caption = 'Closed by Amount (LCY)';
        }
        /// <summary>
        /// Contains the total debit amount in the original currency, calculated from detailed ledger entries.
        /// </summary>
        field(58; "Debit Amount"; Decimal)
        {
            AutoFormatExpression = Rec."Currency Code";
            AutoFormatType = 1;
            BlankZero = true;
            CalcFormula = sum("Detailed Cust. Ledg. Entry"."Debit Amount" where("Ledger Entry Amount" = const(true),
                                                                                 "Cust. Ledger Entry No." = field("Entry No."),
                                                                                 "Posting Date" = field("Date Filter")));
            Caption = 'Debit Amount';
            Editable = false;
            FieldClass = FlowField;
            ToolTip = 'Specifies the total of the ledger entries that represent debits.';
        }
        /// <summary>
        /// Contains the total credit amount in the original currency, calculated from detailed ledger entries.
        /// </summary>
        field(59; "Credit Amount"; Decimal)
        {
            AutoFormatExpression = Rec."Currency Code";
            AutoFormatType = 1;
            BlankZero = true;
            CalcFormula = sum("Detailed Cust. Ledg. Entry"."Credit Amount" where("Ledger Entry Amount" = const(true),
                                                                                  "Cust. Ledger Entry No." = field("Entry No."),
                                                                                  "Posting Date" = field("Date Filter")));
            Caption = 'Credit Amount';
            Editable = false;
            FieldClass = FlowField;
            ToolTip = 'Specifies the total of the ledger entries that represent credits.';
        }
        /// <summary>
        /// Contains the total debit amount in local currency, calculated from detailed ledger entries.
        /// </summary>
        field(60; "Debit Amount (LCY)"; Decimal)
        {
            AutoFormatType = 1;
            AutoFormatExpression = '';
            BlankZero = true;
            CalcFormula = sum("Detailed Cust. Ledg. Entry"."Debit Amount (LCY)" where("Ledger Entry Amount" = const(true),
                                                                                       "Cust. Ledger Entry No." = field("Entry No."),
                                                                                       "Posting Date" = field("Date Filter")));
            Caption = 'Debit Amount (LCY)';
            Editable = false;
            FieldClass = FlowField;
            ToolTip = 'Specifies the total of the ledger entries that represent debits, expressed in LCY.';
        }
        /// <summary>
        /// Contains the total credit amount in local currency, calculated from detailed ledger entries.
        /// </summary>
        field(61; "Credit Amount (LCY)"; Decimal)
        {
            AutoFormatType = 1;
            AutoFormatExpression = '';
            BlankZero = true;
            CalcFormula = sum("Detailed Cust. Ledg. Entry"."Credit Amount (LCY)" where("Ledger Entry Amount" = const(true),
                                                                                        "Cust. Ledger Entry No." = field("Entry No."),
                                                                                        "Posting Date" = field("Date Filter")));
            Caption = 'Credit Amount (LCY)';
            Editable = false;
            FieldClass = FlowField;
            ToolTip = 'Specifies the total of the ledger entries that represent credits, expressed in LCY.';
        }
        /// <summary>
        /// Specifies the date on the original source document, which may differ from the posting date.
        /// </summary>
        field(62; "Document Date"; Date)
        {
            Caption = 'Document Date';
            ToolTip = 'Specifies the customer entry''s document date.';
        }
        /// <summary>
        /// Specifies an external document number from the customer's or trading partner's system.
        /// </summary>
        field(63; "External Document No."; Code[35])
        {
            Caption = 'External Document No.';
            ToolTip = 'Specifies a document number that refers to the customer''s or vendor''s numbering system.';
        }
        /// <summary>
        /// Indicates whether finance charges should be calculated for this entry on overdue amounts.
        /// </summary>
        field(64; "Calculate Interest"; Boolean)
        {
            Caption = 'Calculate Interest';
        }
        /// <summary>
        /// Indicates whether closing interest has already been calculated when the entry was closed.
        /// </summary>
        field(65; "Closing Interest Calculated"; Boolean)
        {
            Caption = 'Closing Interest Calculated';
        }
        /// <summary>
        /// Specifies the number series used to generate the document number for this entry.
        /// </summary>
        field(66; "No. Series"; Code[20])
        {
            Caption = 'No. Series';
            TableRelation = "No. Series";
        }
        /// <summary>
        /// Specifies the currency code of the entry that was applied to close this customer ledger entry.
        /// </summary>
        field(67; "Closed by Currency Code"; Code[10])
        {
            Caption = 'Closed by Currency Code';
            TableRelation = Currency;
            ToolTip = 'Specifies the code of the currency of the entry that was applied to (and closed) this customer ledger entry.';
        }
        /// <summary>
        /// Stores the amount in the closing entry's currency that was applied to close this entry.
        /// </summary>
        field(68; "Closed by Currency Amount"; Decimal)
        {
            AccessByPermission = TableData Currency = R;
            AutoFormatExpression = "Closed by Currency Code";
            AutoFormatType = 1;
            Caption = 'Closed by Currency Amount';
            ToolTip = 'Specifies the amount that was finally applied to (and closed) this customer ledger entry.';
        }
        /// <summary>
        /// Stores the currency exchange rate after exchange rate adjustments have been applied.
        /// </summary>
        field(73; "Adjusted Currency Factor"; Decimal)
        {
            AutoFormatType = 0;
            Caption = 'Adjusted Currency Factor';
            DecimalPlaces = 0 : 15;
        }
        /// <summary>
        /// Stores the original currency exchange rate used when the entry was created.
        /// </summary>
        field(74; "Original Currency Factor"; Decimal)
        {
            AutoFormatType = 0;
            Caption = 'Original Currency Factor';
            DecimalPlaces = 0 : 15;
        }
        /// <summary>
        /// Contains the original transaction amount in the original currency when the entry was first created.
        /// </summary>
        field(75; "Original Amount"; Decimal)
        {
            AutoFormatExpression = Rec."Currency Code";
            AutoFormatType = 1;
            CalcFormula = sum("Detailed Cust. Ledg. Entry".Amount where("Cust. Ledger Entry No." = field("Entry No."),
                                                                         "Entry Type" = filter("Initial Entry"),
                                                                         "Posting Date" = field("Date Filter")));
            Caption = 'Original Amount';
            Editable = false;
            FieldClass = FlowField;
            ToolTip = 'Specifies the amount of the original entry.';
        }
        /// <summary>
        /// Specifies a date filter used to calculate flow fields for specific date ranges.
        /// </summary>
        field(76; "Date Filter"; Date)
        {
            Caption = 'Date Filter';
            FieldClass = FlowFilter;
        }
        /// <summary>
        /// Stores the remaining payment discount amount that can still be granted if the customer pays early.
        /// </summary>
        field(77; "Remaining Pmt. Disc. Possible"; Decimal)
        {
            AutoFormatExpression = Rec."Currency Code";
            AutoFormatType = 1;
            Caption = 'Remaining Pmt. Disc. Possible';
            ToolTip = 'Specifies the remaining payment discount which can be received if the payment is made before the payment discount date.';

            trigger OnValidate()
            begin
                TestField(Open, true);
                CalcFields(Amount, "Original Amount");

                if "Remaining Pmt. Disc. Possible" * Amount < 0 then
                    FieldError("Remaining Pmt. Disc. Possible", StrSubstNo(Text000, FieldCaption(Amount)));

                if Abs("Remaining Pmt. Disc. Possible") > Abs("Original Amount") then
                    FieldError("Remaining Pmt. Disc. Possible", StrSubstNo(Text001, FieldCaption("Original Amount")));
            end;
        }
        /// <summary>
        /// Specifies the final date on which the customer can pay and still receive the payment discount tolerance.
        /// </summary>
        field(78; "Pmt. Disc. Tolerance Date"; Date)
        {
            Caption = 'Pmt. Disc. Tolerance Date';
            ToolTip = 'Specifies the latest date the amount in the entry must be paid in order for a payment discount tolerance to be granted.';

            trigger OnValidate()
            begin
                TestField(Open, true);
            end;
        }
        /// <summary>
        /// Specifies the maximum amount difference allowed when applying payments that is accepted as a tolerance.
        /// </summary>
        field(79; "Max. Payment Tolerance"; Decimal)
        {
            AutoFormatExpression = Rec."Currency Code";
            AutoFormatType = 1;
            Caption = 'Max. Payment Tolerance';
            ToolTip = 'Specifies the maximum tolerated amount the entry can differ from the amount on the invoice or credit memo.';

            trigger OnValidate()
            begin
                TestField(Open, true);
                CalcFields(Amount, "Remaining Amount");
                OnValidateMaxPaymentToleranceOnBeforeFieldError(Rec);

                if "Max. Payment Tolerance" * Amount < 0 then
                    FieldError("Max. Payment Tolerance", StrSubstNo(Text000, FieldCaption(Amount)));

                if Abs("Max. Payment Tolerance") > Abs("Remaining Amount") then
                    FieldError("Max. Payment Tolerance", StrSubstNo(Text001, FieldCaption("Remaining Amount")));
            end;
        }
        /// <summary>
        /// Stores the highest reminder level that has been issued to the customer for this entry.
        /// </summary>
        field(80; "Last Issued Reminder Level"; Integer)
        {
            Caption = 'Last Issued Reminder Level';
        }
        /// <summary>
        /// Stores the payment tolerance amount that has been accepted when applying this entry.
        /// </summary>
        field(81; "Accepted Payment Tolerance"; Decimal)
        {
            AutoFormatExpression = Rec."Currency Code";
            AutoFormatType = 1;
            Caption = 'Accepted Payment Tolerance';
        }
        /// <summary>
        /// Indicates whether a payment discount tolerance has been accepted when applying this entry.
        /// </summary>
        field(82; "Accepted Pmt. Disc. Tolerance"; Boolean)
        {
            Caption = 'Accepted Pmt. Disc. Tolerance';
        }
        /// <summary>
        /// Stores the payment tolerance amount in local currency that has been applied to this entry.
        /// </summary>
        field(83; "Pmt. Tolerance (LCY)"; Decimal)
        {
            AutoFormatType = 1;
            AutoFormatExpression = '';
            Caption = 'Pmt. Tolerance (LCY)';
        }
        /// <summary>
        /// Specifies the amount that should be applied when performing entry application.
        /// </summary>
        field(84; "Amount to Apply"; Decimal)
        {
            AutoFormatExpression = Rec."Currency Code";
            AutoFormatType = 1;
            Caption = 'Amount to Apply';
            ToolTip = 'Specifies the amount to apply.';

            trigger OnValidate()
            begin
                TestField(Open, true);
                CalcFields("Remaining Amount");
                OnValidateAmounttoApplyBeforeFieldError(Rec);

                if AreOppositeSign("Amount to Apply", "Remaining Amount") then
                    FieldError("Amount to Apply", StrSubstNo(Text000, FieldCaption("Remaining Amount")));

                if Abs("Amount to Apply") > Abs("Remaining Amount") then
                    FieldError("Amount to Apply", StrSubstNo(Text001, FieldCaption("Remaining Amount")));
            end;
        }
        /// <summary>
        /// Specifies the intercompany partner involved in this transaction for intercompany trade.
        /// </summary>
        field(85; "IC Partner Code"; Code[20])
        {
            Caption = 'IC Partner Code';
            TableRelation = "IC Partner";
            ToolTip = 'Specifies the code of the intercompany partner that the transaction is related to if the entry was created from an intercompany transaction.';
        }
        /// <summary>
        /// Indicates whether this entry is the applying entry in a payment application operation.
        /// </summary>
        field(86; "Applying Entry"; Boolean)
        {
            Caption = 'Applying Entry';
        }
        /// <summary>
        /// Indicates whether this entry has been reversed through a reversal transaction.
        /// </summary>
        field(87; Reversed; Boolean)
        {
            BlankZero = true;
            Caption = 'Reversed';
            ToolTip = 'Specifies if the entry has been part of a reverse transaction.';
        }
        /// <summary>
        /// Specifies the entry number of the correcting entry that reversed this original entry.
        /// </summary>
        field(88; "Reversed by Entry No."; BigInteger)
        {
            BlankZero = true;
            Caption = 'Reversed by Entry No.';
            TableRelation = "Cust. Ledger Entry";
            ToolTip = 'Specifies the number of the correcting entry that replaced the original entry in the reverse transaction.';
        }
        /// <summary>
        /// Specifies the entry number of the original entry that was reversed by this correcting entry.
        /// </summary>
        field(89; "Reversed Entry No."; BigInteger)
        {
            BlankZero = true;
            Caption = 'Reversed Entry No.';
            TableRelation = "Cust. Ledger Entry";
            ToolTip = 'Specifies the number of the original entry that was undone by the reverse transaction.';
        }
        /// <summary>
        /// Indicates whether this entry represents a prepayment received before goods or services are delivered.
        /// </summary>
        field(90; Prepayment; Boolean)
        {
            Caption = 'Prepayment';
            ToolTip = 'Specifies if the related payment is a prepayment.';
        }
        field(91; "Payment Terms Code"; Code[10])
        {
            Caption = 'Payment Terms Code';
            Editable = false;
            TableRelation = "Payment Terms";
            ToolTip = 'Specifies the payment terms that determine the due date and payment discount date for the entry.';
        }
        field(95; "G/L Register No."; BigInteger)
        {
            Caption = 'G/L Register No.';
            Editable = false;
            TableRelation = "G/L Register";
            ToolTip = 'Specifies the G/L register number that groups related G/L entries from the same posting.';
        }
        /// <summary>
        /// Specifies the payment reference number used by banks to identify and track the payment.
        /// </summary>
        field(171; "Payment Reference"; Code[50])
        {
            Caption = 'Payment Reference';
            ToolTip = 'Specifies the payment reference number used by banks to identify and track the payment.';
        }
        /// <summary>
        /// Specifies the payment method used or expected for this transaction, such as bank transfer, cash, or check.
        /// </summary>
        field(172; "Payment Method Code"; Code[10])
        {
            Caption = 'Payment Method Code';
            TableRelation = "Payment Method";
            ToolTip = 'Specifies how to make payment, such as with bank transfer, cash, or check.';

            trigger OnValidate()
            begin
                TestField(Open, true);
            end;
        }
        /// <summary>
        /// Specifies the external document number of the entry to which this entry applies.
        /// </summary>
        field(173; "Applies-to Ext. Doc. No."; Code[35])
        {
            Caption = 'Applies-to Ext. Doc. No.';
        }
        /// <summary>
        /// Specifies the customer's bank account where refund payments should be transferred.
        /// </summary>
        field(288; "Recipient Bank Account"; Code[20])
        {
            Caption = 'Recipient Bank Account';
            TableRelation = "Customer Bank Account".Code where("Customer No." = field("Customer No."));
            ToolTip = 'Specifies the bank account to transfer the amount to.';
        }
        /// <summary>
        /// Specifies the message text that will be sent to the recipient when the payment is exported.
        /// </summary>
        field(289; "Message to Recipient"; Text[140])
        {
            Caption = 'Message to Recipient';
            ToolTip = 'Specifies the message exported to the payment file when you use the Export Payments to File function in the Payment Journal window.';

            trigger OnValidate()
            var
                IsHandled: Boolean;
            begin
                IsHandled := false;
                OnBeforeValidateMessagetoRecipient(Rec, IsHandled);
                if IsHandled then
                    exit;

                TestField(Open, true);
            end;
        }
        /// <summary>
        /// Indicates whether this entry has been exported to a payment file for electronic processing.
        /// </summary>
        field(290; "Exported to Payment File"; Boolean)
        {
            Caption = 'Exported to Payment File';
            Editable = false;
            ToolTip = 'Specifies that the entry was created as a result of exporting a payment journal line.';
        }
        /// <summary>
        /// Specifies the combination of dimension values applied to this entry for analysis and reporting.
        /// </summary>
        field(480; "Dimension Set ID"; Integer)
        {
            Caption = 'Dimension Set ID';
            Editable = false;
            TableRelation = "Dimension Set Entry";
            ToolTip = 'Specifies a reference to a combination of dimension values. The actual values are stored in the Dimension Set Entry table.';

            trigger OnLookup()
            begin
                Rec.ShowDimensions();
            end;
        }
        /// <summary>
        /// Contains the third shortcut dimension value for additional analysis and reporting capabilities.
        /// </summary>
        field(481; "Shortcut Dimension 3 Code"; Code[20])
        {
            CaptionClass = '1,2,3';
            Caption = 'Shortcut Dimension 3 Code';
            Editable = false;
            FieldClass = FlowField;
            CalcFormula = lookup("Dimension Set Entry"."Dimension Value Code" where("Dimension Set ID" = field("Dimension Set ID"),
                                                                                    "Global Dimension No." = const(3)));
            ToolTip = 'Specifies the code for Shortcut Dimension 3, which is one of dimension codes that you set up in the General Ledger Setup window.';
        }
        /// <summary>
        /// Contains the fourth shortcut dimension value for additional analysis and reporting capabilities.
        /// </summary>
        field(482; "Shortcut Dimension 4 Code"; Code[20])
        {
            CaptionClass = '1,2,4';
            Caption = 'Shortcut Dimension 4 Code';
            Editable = false;
            FieldClass = FlowField;
            CalcFormula = lookup("Dimension Set Entry"."Dimension Value Code" where("Dimension Set ID" = field("Dimension Set ID"),
                                                                                    "Global Dimension No." = const(4)));
            ToolTip = 'Specifies the code for Shortcut Dimension 4, which is one of dimension codes that you set up in the General Ledger Setup window.';
        }
        /// <summary>
        /// Contains the fifth shortcut dimension value for additional analysis and reporting capabilities.
        /// </summary>
        field(483; "Shortcut Dimension 5 Code"; Code[20])
        {
            CaptionClass = '1,2,5';
            Caption = 'Shortcut Dimension 5 Code';
            Editable = false;
            FieldClass = FlowField;
            CalcFormula = lookup("Dimension Set Entry"."Dimension Value Code" where("Dimension Set ID" = field("Dimension Set ID"),
                                                                                    "Global Dimension No." = const(5)));
            ToolTip = 'Specifies the code for Shortcut Dimension 5, which is one of dimension codes that you set up in the General Ledger Setup window.';
        }
        /// <summary>
        /// Contains the sixth shortcut dimension value for additional analysis and reporting capabilities.
        /// </summary>
        field(484; "Shortcut Dimension 6 Code"; Code[20])
        {
            CaptionClass = '1,2,6';
            Caption = 'Shortcut Dimension 6 Code';
            Editable = false;
            FieldClass = FlowField;
            CalcFormula = lookup("Dimension Set Entry"."Dimension Value Code" where("Dimension Set ID" = field("Dimension Set ID"),
                                                                                    "Global Dimension No." = const(6)));
            ToolTip = 'Specifies the code for Shortcut Dimension 6, which is one of dimension codes that you set up in the General Ledger Setup window.';
        }
        /// <summary>
        /// Contains the seventh shortcut dimension value for additional analysis and reporting capabilities.
        /// </summary>
        field(485; "Shortcut Dimension 7 Code"; Code[20])
        {
            CaptionClass = '1,2,7';
            Caption = 'Shortcut Dimension 7 Code';
            Editable = false;
            FieldClass = FlowField;
            CalcFormula = lookup("Dimension Set Entry"."Dimension Value Code" where("Dimension Set ID" = field("Dimension Set ID"),
                                                                                    "Global Dimension No." = const(7)));
            ToolTip = 'Specifies the code for Shortcut Dimension 7, which is one of dimension codes that you set up in the General Ledger Setup window.';
        }
        /// <summary>
        /// Contains the eighth shortcut dimension value for additional analysis and reporting capabilities.
        /// </summary>
        field(486; "Shortcut Dimension 8 Code"; Code[20])
        {
            CaptionClass = '1,2,8';
            Caption = 'Shortcut Dimension 8 Code';
            Editable = false;
            FieldClass = FlowField;
            CalcFormula = lookup("Dimension Set Entry"."Dimension Value Code" where("Dimension Set ID" = field("Dimension Set ID"),
                                                                                    "Global Dimension No." = const(8)));
            ToolTip = 'Specifies the code for Shortcut Dimension 8, which is one of dimension codes that you set up in the General Ledger Setup window.';
        }
        /// <summary>
        /// Specifies the SEPA direct debit mandate used to collect payments directly from the customer's bank account.
        /// </summary>
        field(1200; "Direct Debit Mandate ID"; Code[35])
        {
            Caption = 'Direct Debit Mandate ID';
            TableRelation = "SEPA Direct Debit Mandate" where("Customer No." = field("Customer No."));
            ToolTip = 'Specifies the direct-debit mandate that the customer has signed to allow direct debit collection of payments.';
        }
        /// <summary>
        /// Specifies the dispute status when the customer has raised an issue regarding the invoice.
        /// </summary>
        field(1340; "Dispute Status"; Code[10])
        {
            Caption = 'Dispute Status';
            TableRelation = "Dispute Status";
            DataClassification = CustomerContent;
            ToolTip = 'Specifies if there is an ongoing dispute for this Invoice';

            trigger OnValidate()
            var
                DisputeStatus: Record "Dispute Status";
                MarkedAsOnHoldLbl: label 'X', Locked = true;
                NewOnHold: Code[3];
            begin
                NewOnHold := "On Hold";
                if (xRec."Dispute Status" <> '') and (xRec."Dispute Status" <> Rec."Dispute Status") and (NewOnHold = MarkedAsOnHoldLbl) then
                    if DisputeStatus.Get(xRec."Dispute Status") then
                        if DisputeStatus."Overwrite on hold" then
                            NewOnHold := '';
                if Rec."Dispute Status" <> '' then
                    if DisputeStatus.Get(Rec."Dispute Status") then
                        if DisputeStatus."Overwrite on hold" then
                            NewOnHold := MarkedAsOnHoldLbl;
                if NewOnHold <> "On Hold" then
                    Validate("On Hold", NewOnHold);
            end;
        }
        /// <summary>
        /// Specifies the date on which the customer has committed to pay the outstanding balance.
        /// </summary>
        field(1341; "Promised Pay Date"; Date)
        {
            Caption = 'Promised Pay Date';
            DataClassification = CustomerContent;
            ToolTip = 'Specifies the date on which the customer have promised to pay this invoice.';
        }
        field(10015; "Tax Exemption No."; Text[30])
        {
            Caption = 'Tax Exemption No.';
        }
        field(10018; "STE Transaction ID"; Text[20])
        {
            Caption = 'STE Transaction ID';
            Editable = false;
        }
        field(10019; "Electronic Document Sent"; Boolean)
        {
            Caption = 'Electronic Document Sent';
            Editable = false;
        }
        field(10020; "Original Document XML"; BLOB)
        {
            Caption = 'Original Document XML';
        }
        field(10021; "No. of E-Documents Sent"; Integer)
        {
            Caption = 'No. of E-Documents Sent';
            Editable = false;
        }
        field(10022; "Original String"; BLOB)
        {
            Caption = 'Original String';
        }
        field(10023; "Digital Stamp SAT"; BLOB)
        {
            Caption = 'Digital Stamp SAT';
        }
        field(10024; "Certificate Serial No."; Text[250])
        {
            Caption = 'Certificate Serial No.';
            Editable = false;
        }
        field(10025; "Signed Document XML"; BLOB)
        {
            Caption = 'Signed Document XML';
        }
        field(10026; "Digital Stamp PAC"; BLOB)
        {
            Caption = 'Digital Stamp PAC';
        }
        field(10030; "Electronic Document Status"; Option)
        {
            Caption = 'Electronic Document Status';
            Editable = false;
            OptionCaption = ' ,Stamp Received,Sent,Canceled,Stamp Request Error,Cancel Error,Cancel In Progress';
            OptionMembers = " ","Stamp Received",Sent,Canceled,"Stamp Request Error","Cancel Error","Cancel In Progress";
        }
        field(10031; "Date/Time Stamped"; Text[50])
        {
            Caption = 'Date/Time Stamped';
            Editable = false;
        }
        field(10032; "Date/Time Sent"; Text[50])
        {
            Caption = 'Date/Time Sent';
            Editable = false;
        }
        field(10033; "Date/Time Canceled"; Text[50])
        {
            Caption = 'Date/Time Canceled';
            Editable = false;
        }
        field(10035; "Error Code"; Code[10])
        {
            Caption = 'Error Code';
            Editable = false;
        }
        field(10036; "Error Description"; Text[250])
        {
            Caption = 'Error Description';
            Editable = false;
        }
        field(10037; "Date/Time Stamp Received"; DateTime)
        {
            Caption = 'Date/Time Stamp Received';
            Editable = false;
        }
        field(10038; "Date/Time Cancel Sent"; DateTime)
        {
            Caption = 'Date/Time Cancel Sent';
            Editable = false;
        }
        field(10040; "PAC Web Service Name"; Text[50])
        {
            Caption = 'PAC Web Service Name';
            Editable = false;
        }
        field(10041; "QR Code"; BLOB)
        {
            Caption = 'QR Code';
        }
        field(10042; "Fiscal Invoice Number PAC"; Text[50])
        {
            Caption = 'Fiscal Invoice Number PAC';
            Editable = false;
        }
        field(10043; "Date/Time First Req. Sent"; Text[50])
        {
            Caption = 'Date/Time First Req. Sent';
            Editable = false;
        }
        field(27002; "CFDI Cancellation Reason Code"; Code[10])
        {
            Caption = 'CFDI Cancellation Reason Code';
            TableRelation = "CFDI Cancellation Reason";
        }
        field(27003; "Substitution Entry No."; Integer)
        {
            Caption = 'Substitution Entry No.';
            TableRelation = "Cust. Ledger Entry" where("Document Type" = filter(Payment),
                                                        "Electronic Document Status" = filter("Stamp Received"));
        }
        field(27007; "CFDI Cancellation ID"; Text[50])
        {
            Caption = 'CFDI Cancellation ID';
        }
        field(27008; "Marked as Canceled"; Boolean)
        {
            Caption = 'Marked as Canceled';
        }
    }

    keys
    {
        key(Key1; "Entry No.")
        {
            Clustered = true;
        }
        key(Key2; "Customer No.", "Currency Code")
        {
            SumIndexFields = "Sales (LCY)", "Profit (LCY)", "Inv. Discount (LCY)";
        }
        key(Key4; "Document No.")
        {
        }
        key(Key5; "External Document No.")
        {
        }
        key(Key6; "Customer No.", Open, Positive, "Due Date", "Currency Code")
        {
        }
        key(Key7; Open, "Due Date")
        {
        }
        key(Key8; "Customer No.", "Document Type", "Posting Date", "Currency Code")
        {
            IncludedFields = "Sales (LCY)", "Profit (LCY)", "Inv. Discount (LCY)";
        }
        key(Key9; "Salesperson Code", "Posting Date")
        {
        }
        key(Key10; "Closed by Entry No.")
        {
        }
        key(Key11; "Transaction No.")
        {
        }
        key(Key17; "Customer No.", "Applies-to ID", Open, Positive, "Due Date")
        {
        }
        key(Key18; "Document Type", "Posting Date")
        {
            SumIndexFields = "Sales (LCY)";
        }
        key(Key19; "Document Type", "Customer No.", Open, "Due Date")
        {
        }
        key(Key20; "Customer Posting Group")
        {
        }
        key(Key21; "Document Type", Open, "Posting Date", "Closed at Date")
        {
        }
        key(Key22; "Salesperson Code")
        {
        }
        key(Key23; SystemModifiedAt)
        {
        }
        key(Key35; "Customer No.", "Posting Date", "Applies-to ID")
        {
            IncludedFields = "Currency Code", "Amount to Apply", Open;
        }
        key(Key36; "Document Type", Reversed, "Posting Date")
        {
            IncludedFields = "Customer No.", Open, "Sales (LCY)";
        }
        key(Key37; "Applies-to ID")
        {
            IncludedFields = "Accepted Payment Tolerance";
        }
    }

    fieldgroups
    {
        fieldgroup(DropDown; "Entry No.", Description, "Customer No.", "Posting Date", "Document Type", "Document No.")
        {
        }
        fieldgroup(Brick; "Document No.", Description, "Remaining Amt. (LCY)", "Due Date")
        {
        }
    }

    var
#pragma warning disable AA0074
#pragma warning disable AA0470
        Text000: Label 'must have the same sign as %1';
        Text001: Label 'must not be larger than %1';
#pragma warning restore AA0470
#pragma warning restore AA0074
        EInvoiceMgt: Codeunit "E-Invoice Mgt.";
        NoStampErr: Label 'There is no electronic stamp for document no. %1.', Comment = '%1=The document number.';
        NetBalanceOnHoldErr: Label 'General journal line number %3 on template name %1 batch name %2 is applied. Do you want to change On Hold value anyway?', Comment = '%1 - template name, %2 - batch name, %3 - line number';

    /// <summary>
    /// Gets the entry number of the last customer ledger entry in the table.
    /// </summary>
    /// <returns>The entry number of the last customer ledger entry.</returns>
    [InherentPermissions(PermissionObjectType::TableData, Database::"Cust. Ledger Entry", 'r')]
    procedure GetLastEntryNo(): BigInteger;
    var
        FindRecordManagement: Codeunit "Find Record Management";
    begin
        exit(FindRecordManagement.GetLastEntryIntFieldValue(Rec, FieldNo("Entry No.")))
    end;

    /// <summary>
    /// Opens the appropriate posted document page based on the document type.
    /// </summary>
    /// <returns>True if a document was found and displayed; otherwise, false.</returns>
    procedure ShowDoc(): Boolean
    var
        SalesInvoiceHdr: Record "Sales Invoice Header";
        SalesCrMemoHdr: Record "Sales Cr.Memo Header";
        IssuedFinChargeMemoHeader: Record "Issued Fin. Charge Memo Header";
        IssuedReminderHeader: Record "Issued Reminder Header";
        PageManagement: Codeunit "Page Management";
        IsHandled: Boolean;
        IsPageOpened: Boolean;
    begin
        IsHandled := false;
        OnBeforeShowDoc(Rec, IsPageOpened, IsHandled);
        if IsHandled then
            exit(IsPageOpened);

        case "Document Type" of
            "Document Type"::Invoice:
                if SalesInvoiceHdr.Get("Document No.") then begin
                    PageManagement.PageRun(SalesInvoiceHdr);
                    exit(true);
                end;
            "Document Type"::"Credit Memo":
                if SalesCrMemoHdr.Get("Document No.") then begin
                    PageManagement.PageRun(SalesCrMemoHdr);
                    exit(true);
                end;
            "Document Type"::"Finance Charge Memo":
                if IssuedFinChargeMemoHeader.Get("Document No.") then begin
                    PAGE.Run(PAGE::"Issued Finance Charge Memo", IssuedFinChargeMemoHeader);
                    exit(true);
                end;
            "Document Type"::Reminder:
                if IssuedReminderHeader.Get("Document No.") then begin
                    PAGE.Run(PAGE::"Issued Reminder", IssuedReminderHeader);
                    exit(true);
                end;
        end;

        OnAfterShowDoc(Rec);
    end;

    /// <summary>
    /// Opens the document attachment details page for the posted document associated with this entry.
    /// </summary>
    procedure ShowPostedDocAttachment()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        DocumentFound: Boolean;
    begin
        case "Document Type" of
            "Document Type"::Invoice:
                if SalesInvoiceHeader.Get("Document No.") then begin
                    OpenDocumentAttachmentDetails(SalesInvoiceHeader);
                    DocumentFound := true;
                end;
            "Document Type"::"Credit Memo":
                if SalesCrMemoHeader.Get("Document No.") then begin
                    OpenDocumentAttachmentDetails(SalesCrMemoHeader);
                    DocumentFound := true;
                end;
        end;

        OnAfterShowPostedDocAttachment(Rec, DocumentFound);
    end;

    local procedure OpenDocumentAttachmentDetails("Record": Variant)
    var
        DocumentAttachmentDetails: Page "Document Attachment Details";
        RecRef: RecordRef;
    begin
        RecRef.GetTable(Record);
        DocumentAttachmentDetails.OpenForRecRef(RecRef);
        DocumentAttachmentDetails.RunModal();
    end;

    /// <summary>
    /// Checks whether the posted document associated with this entry has any attachments.
    /// </summary>
    /// <returns>True if the posted document has attachments; otherwise, false.</returns>
    procedure HasPostedDocAttachment(): Boolean
    var
        [SecurityFiltering(SecurityFilter::Filtered)]
        SalesInvoiceHeader: Record "Sales Invoice Header";
        [SecurityFiltering(SecurityFilter::Filtered)]
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        DocumentAttachment: Record "Document Attachment";
        HasPostedDocumentAttachment: Boolean;
    begin
        case "Document Type" of
            "Document Type"::Invoice:
                if SalesInvoiceHeader.Get("Document No.") then
                    exit(DocumentAttachment.HasPostedDocumentAttachment(SalesInvoiceHeader));
            "Document Type"::"Credit Memo":
                if SalesCrMemoHeader.Get("Document No.") then
                    exit(DocumentAttachment.HasPostedDocumentAttachment(SalesCrMemoHeader));
        end;

        OnAfterHasPostedDocAttachment(Rec, HasPostedDocumentAttachment);
        exit(HasPostedDocumentAttachment);
    end;

    /// <summary>
    /// Opens the Customer Ledger Entries page filtered by the specified detailed customer ledger entry filters.
    /// </summary>
    /// <param name="DtldCustLedgEntry">The detailed customer ledger entry with filters to apply.</param>
    procedure DrillDownOnEntries(var DtldCustLedgEntry: Record "Detailed Cust. Ledg. Entry")
    var
        CustLedgEntry: Record "Cust. Ledger Entry";
        DrillDownPageID: Integer;
    begin
        CustLedgEntry.Reset();
        DtldCustLedgEntry.CopyFilter("Customer No.", CustLedgEntry."Customer No.");
        DtldCustLedgEntry.CopyFilter("Currency Code", CustLedgEntry."Currency Code");
        DtldCustLedgEntry.CopyFilter("Initial Entry Global Dim. 1", CustLedgEntry."Global Dimension 1 Code");
        DtldCustLedgEntry.CopyFilter("Initial Entry Global Dim. 2", CustLedgEntry."Global Dimension 2 Code");
        DtldCustLedgEntry.CopyFilter("Initial Entry Due Date", CustLedgEntry."Due Date");
        CustLedgEntry.SetCurrentKey("Customer No.", "Posting Date");
        CustLedgEntry.SetRange(Open, true);
        OnBeforeDrillDownEntries(CustLedgEntry, DtldCustLedgEntry, DrillDownPageID);
        PAGE.Run(DrillDownPageID, CustLedgEntry);
    end;

    /// <summary>
    /// Opens the Customer Ledger Entries page filtered to show only overdue entries.
    /// </summary>
    /// <param name="DtldCustLedgEntry">The detailed customer ledger entry with filters to apply.</param>
    procedure DrillDownOnOverdueEntries(var DtldCustLedgEntry: Record "Detailed Cust. Ledg. Entry")
    var
        CustLedgEntry: Record "Cust. Ledger Entry";
        DrillDownPageID: Integer;
        IsHandled: Boolean;
    begin
        IsHandled := false;
        OnBeforeDrillDownOnOverdueEntriesBeforeCode(DtldCustLedgEntry, IsHandled);
        if IsHandled then
            exit;

        CustLedgEntry.Reset();
        DtldCustLedgEntry.CopyFilter("Customer No.", CustLedgEntry."Customer No.");
        DtldCustLedgEntry.CopyFilter("Currency Code", CustLedgEntry."Currency Code");
        DtldCustLedgEntry.CopyFilter("Initial Entry Global Dim. 1", CustLedgEntry."Global Dimension 1 Code");
        DtldCustLedgEntry.CopyFilter("Initial Entry Global Dim. 2", CustLedgEntry."Global Dimension 2 Code");
        CustLedgEntry.SetCurrentKey("Customer No.", "Posting Date");
        CustLedgEntry.SetFilter("Date Filter", '..%1', Today);
        CustLedgEntry.SetFilter("Due Date", '<%1', Today);
        CustLedgEntry.SetFilter("Remaining Amount", '<>%1', 0);
        OnBeforeDrillDownOnOverdueEntries(CustLedgEntry, DtldCustLedgEntry, DrillDownPageID);
        PAGE.Run(DrillDownPageID, CustLedgEntry);
    end;

    /// <summary>
    /// Gets the original currency factor, returning 1 if not set.
    /// </summary>
    /// <returns>The original currency factor or 1 if not set.</returns>
    procedure GetOriginalCurrencyFactor(): Decimal
    begin
        if "Original Currency Factor" = 0 then
            exit(1);
        exit("Original Currency Factor");
    end;

    /// <summary>
    /// Gets the adjusted currency factor, returning 1 if not set.
    /// </summary>
    /// <returns>The adjusted currency factor or 1 if not set.</returns>
    procedure GetAdjustedCurrencyFactor(): Decimal
    begin
        if "Adjusted Currency Factor" = 0 then
            exit(1);
        exit("Adjusted Currency Factor");
    end;

    /// <summary>
    /// Opens the Dimension Set Entries page showing the dimensions for this entry.
    /// </summary>
    procedure ShowDimensions()
    var
        DimMgt: Codeunit DimensionManagement;
    begin
        DimMgt.ShowDimensionSet("Dimension Set ID", StrSubstNo('%1 %2', TableCaption(), "Entry No."));
    end;

    /// <summary>
    /// Determines the visual style for displaying this entry based on its payment status.
    /// </summary>
    /// <returns>A style text for page rendering: 'Unfavorable' for overdue open entries, 'Attention' for entries closed after due date.</returns>
    procedure SetStyle() Style: Text
    var
        IsHandled: Boolean;
    begin
        OnBeforeSetStyle(Style, IsHandled);
        if IsHandled then
            exit(Style);

        if Open then begin
            if WorkDate() > "Due Date" then
                exit('Unfavorable')
        end else
            if "Closed at Date" > "Due Date" then
                exit('Attention');
        exit('');
    end;

    /// <summary>
    /// Sets filters on the record to show entries that can be applied based on the specified criteria.
    /// </summary>
    /// <param name="CustomerNo">The customer number to filter by.</param>
    /// <param name="ApplyDocType">The document type to filter by.</param>
    /// <param name="ApplyDocNo">The document number to filter by.</param>
    /// <param name="ApplyAmount">The amount to filter by for determining positive/negative entries.</param>
    procedure SetApplyToFilters(CustomerNo: Code[20]; ApplyDocType: Option; ApplyDocNo: Code[20]; ApplyAmount: Decimal)
    begin
        SetCurrentKey("Customer No.", Open, Positive, "Due Date");
        SetRange("Customer No.", CustomerNo);
        SetRange(Open, true);
        OnSetApplyToFiltersOnBeforeSetFilters(Rec);
        if ApplyDocNo <> '' then begin
            SetRange("Document Type", ApplyDocType);
            SetRange("Document No.", ApplyDocNo);
            if FindFirst() then;
            ClearDocumentFilters();
        end else
            if ApplyDocType <> 0 then begin
                SetRange("Document Type", ApplyDocType);
                if FindFirst() then;
                SetRange("Document Type");
            end else
                if ApplyAmount <> 0 then begin
                    SetRange(Positive, ApplyAmount < 0);
                    if FindFirst() then;
                    SetRange(Positive);
                end;
    end;

    procedure SetAppliesToDocFilters(var GenJnlLine: Record "Gen. Journal Line")
    begin
        SetRange("Document Type", GenJnlLine."Applies-to Doc. Type");
        SetRange("Document No.", GenJnlLine."Applies-to Doc. No.");

        OnAfterSetAppliesToDocFilters(Rec, GenJnlLine);
    end;

    procedure ClearDocumentFilters()
    begin
        SetRange("Document Type");
        SetRange("Document No.");

        OnAfterClearDocumentFilters(Rec);
    end;

    /// <summary>
    /// Toggles the Amount to Apply field between the remaining amount and zero for the specified document.
    /// </summary>
    /// <param name="AppliesToDocNo">The document number to set the amount to apply for.</param>
    /// <param name="CustomerNo">The customer number of the entry.</param>
    procedure SetAmountToApply(AppliesToDocNo: Code[20]; CustomerNo: Code[20])
    begin
        OnBeforeSetAmountToApply(Rec, AppliesToDocNo, CustomerNo);

        SetCurrentKey("Document No.");
        SetRange("Document No.", AppliesToDocNo);
        SetRange("Customer No.", CustomerNo);
        SetRange(Open, true);
        if FindFirst() then begin
            if "Amount to Apply" = 0 then begin
                CalcFields("Remaining Amount");
                OnSetAmountToApplyOnAfterCalcRemainingAmount(Rec);
                "Amount to Apply" := "Remaining Amount";
            end else
                "Amount to Apply" := 0;
            "Accepted Payment Tolerance" := 0;
            "Accepted Pmt. Disc. Tolerance" := false;
            CODEUNIT.Run(CODEUNIT::"Cust. Entry-Edit", Rec);
        end;
    end;

    /// <summary>
    /// Copies field values from a general journal line to this customer ledger entry.
    /// </summary>
    /// <param name="GenJnlLine">The general journal line to copy values from.</param>
    procedure CopyFromGenJnlLine(GenJnlLine: Record "Gen. Journal Line")
    begin
        "Customer No." := GenJnlLine."Account No.";
        "Posting Date" := GenJnlLine."Posting Date";
        "Document Date" := GenJnlLine."Document Date";
        "Document Type" := GenJnlLine."Document Type";
        "Document No." := GenJnlLine."Document No.";
        "External Document No." := GenJnlLine."External Document No.";
        "Your Reference" := GenJnlLine."Your Reference";
        Description := GenJnlLine.Description;
        "Currency Code" := GenJnlLine."Currency Code";
        "Sales (LCY)" := GenJnlLine."Sales/Purch. (LCY)";
        "Profit (LCY)" := GenJnlLine."Profit (LCY)";
        "Inv. Discount (LCY)" := GenJnlLine."Inv. Discount (LCY)";
        "Sell-to Customer No." := GenJnlLine."Sell-to/Buy-from No.";
        "Customer Posting Group" := GenJnlLine."Posting Group";
        "Global Dimension 1 Code" := GenJnlLine."Shortcut Dimension 1 Code";
        "Global Dimension 2 Code" := GenJnlLine."Shortcut Dimension 2 Code";
        "Dimension Set ID" := GenJnlLine."Dimension Set ID";
        "Salesperson Code" := GenJnlLine."Salespers./Purch. Code";
        "Source Code" := GenJnlLine."Source Code";
        "On Hold" := GenJnlLine."On Hold";
        "Applies-to Doc. Type" := GenJnlLine."Applies-to Doc. Type";
        "Applies-to Doc. No." := GenJnlLine."Applies-to Doc. No.";
        "Due Date" := GenJnlLine."Due Date";
        "Pmt. Discount Date" := GenJnlLine."Pmt. Discount Date";
        "Applies-to ID" := GenJnlLine."Applies-to ID";
        "Journal Templ. Name" := GenJnlLine."Journal Template Name";
        "Journal Batch Name" := GenJnlLine."Journal Batch Name";
        "Reason Code" := GenJnlLine."Reason Code";
        "Direct Debit Mandate ID" := GenJnlLine."Direct Debit Mandate ID";
        "User ID" := CopyStr(UserId(), 1, MaxStrLen("User ID"));
        "Bal. Account Type" := GenJnlLine."Bal. Account Type";
        "Bal. Account No." := GenJnlLine."Bal. Account No.";
        "No. Series" := GenJnlLine."Posting No. Series";
        "IC Partner Code" := GenJnlLine."IC Partner Code";
        Prepayment := GenJnlLine.Prepayment;
        "Recipient Bank Account" := GenJnlLine."Recipient Bank Account";
        "Message to Recipient" := GenJnlLine."Message to Recipient";
        "Applies-to Ext. Doc. No." := GenJnlLine."Applies-to Ext. Doc. No.";
        "Payment Method Code" := GenJnlLine."Payment Method Code";
        "Payment Reference" := GenJnlLine."Payment Reference";
        "Exported to Payment File" := GenJnlLine."Exported to Payment File";
        "Payment Terms Code" := GenJnlLine."Payment Terms Code";

        OnAfterCopyCustLedgerEntryFromGenJnlLine(Rec, GenJnlLine);
    end;

    /// <summary>
    /// Copies field values from a CV ledger entry buffer to this customer ledger entry.
    /// </summary>
    /// <param name="CVLedgerEntryBuffer">The CV ledger entry buffer to copy values from.</param>
    procedure CopyFromCVLedgEntryBuffer(var CVLedgerEntryBuffer: Record "CV Ledger Entry Buffer")
    begin
        TransferFields(CVLedgerEntryBuffer);
        Amount := CVLedgerEntryBuffer.Amount;
        "Amount (LCY)" := CVLedgerEntryBuffer."Amount (LCY)";
        "Remaining Amount" := CVLedgerEntryBuffer."Remaining Amount";
        "Remaining Amt. (LCY)" := CVLedgerEntryBuffer."Remaining Amt. (LCY)";
        "Original Amount" := CVLedgerEntryBuffer."Original Amount";
        "Original Amt. (LCY)" := CVLedgerEntryBuffer."Original Amt. (LCY)";

        OnAfterCopyCustLedgerEntryFromCVLedgEntryBuffer(Rec, CVLedgerEntryBuffer);
    end;

    /// <summary>
    /// Recalculates amount fields from one currency to another using exchange rates at the specified posting date.
    /// </summary>
    /// <param name="FromCurrencyCode">The source currency code.</param>
    /// <param name="ToCurrencyCode">The target currency code.</param>
    /// <param name="PostingDate">The date to use for the exchange rate.</param>
    procedure RecalculateAmounts(FromCurrencyCode: Code[10]; ToCurrencyCode: Code[10]; PostingDate: Date)
    var
        CurrExchRate: Record "Currency Exchange Rate";
        IsHandled: Boolean;
    begin
        IsHandled := false;
        OnBeforeRecalculateAmounts(Rec, FromCurrencyCode, ToCurrencyCode, PostingDate, IsHandled);
        if not IsHandled then begin
            if ToCurrencyCode = FromCurrencyCode then
                exit;

            "Remaining Amount" :=
              CurrExchRate.ExchangeAmount("Remaining Amount", FromCurrencyCode, ToCurrencyCode, PostingDate);
            "Remaining Pmt. Disc. Possible" :=
              CurrExchRate.ExchangeAmount("Remaining Pmt. Disc. Possible", FromCurrencyCode, ToCurrencyCode, PostingDate);
            "Accepted Payment Tolerance" :=
              CurrExchRate.ExchangeAmount("Accepted Payment Tolerance", FromCurrencyCode, ToCurrencyCode, PostingDate);
            "Amount to Apply" :=
              CurrExchRate.ExchangeAmount("Amount to Apply", FromCurrencyCode, ToCurrencyCode, PostingDate);
        end;
        OnAfterRecalculateAmounts(Rec, FromCurrencyCode, ToCurrencyCode, PostingDate);
    end;

    /// <summary>
    /// Updates amount fields for application by converting to the application currency.
    /// </summary>
    /// <param name="ApplnDate">The application date for exchange rate lookup.</param>
    /// <param name="ApplnCurrencyCode">The application currency code.</param>
    /// <param name="RoundAmounts">Specifies whether to use rounded exchange amounts.</param>
    /// <param name="UpdateMaxPaymentTolerance">Specifies whether to update the maximum payment tolerance.</param>
    procedure UpdateAmountsForApplication(ApplnDate: Date; ApplnCurrencyCode: Code[10]; RoundAmounts: Boolean; UpdateMaxPaymentTolerance: Boolean)
    var
        CurrencyExchangeRate: Record "Currency Exchange Rate";
        IsHandled: Boolean;
    begin
        IsHandled := false;
        OnBeforeUpdateAmountsForApplication(Rec, ApplnDate, ApplnCurrencyCode, RoundAmounts, UpdateMaxPaymentTolerance, IsHandled);
        if not IsHandled then begin
            //new
            if "Currency Code" = ApplnCurrencyCode then
                exit;
            if RoundAmounts then begin
                "Remaining Amount" :=
                    CurrencyExchangeRate.ExchangeAmount(
                        "Remaining Amount", "Currency Code", ApplnCurrencyCode, ApplnDate);
                "Remaining Pmt. Disc. Possible" :=
                    CurrencyExchangeRate.ExchangeAmount(
                        "Remaining Pmt. Disc. Possible", "Currency Code", ApplnCurrencyCode, ApplnDate);
                if UpdateMaxPaymentTolerance then
                    "Max. Payment Tolerance" :=
                        CurrencyExchangeRate.ExchangeAmount(
                            "Max. Payment Tolerance", "Currency Code", ApplnCurrencyCode, ApplnDate);
                "Amount to Apply" :=
                    CurrencyExchangeRate.ExchangeAmount(
                        "Amount to Apply", "Currency Code", ApplnCurrencyCode, ApplnDate);
            end else begin
                "Remaining Amount" :=
                    CurrencyExchangeRate.ExchangeAmtFCYToFCY(
                        ApplnDate, "Currency Code", ApplnCurrencyCode, "Remaining Amount");
                "Remaining Pmt. Disc. Possible" :=
                    CurrencyExchangeRate.ExchangeAmtFCYToFCY(
                        ApplnDate, "Currency Code", ApplnCurrencyCode, "Remaining Pmt. Disc. Possible");
                if UpdateMaxPaymentTolerance then // If it is not a problem that "Max. Payment Tolerance" is updated in procedure CalcApplnAmount() on the page "Apply Customer Entries", then maybe the argument UpdateMaxPaymentTolerance can be removed.
                    "Max. Payment Tolerance" :=
                        CurrencyExchangeRate.ExchangeAmtFCYToFCY(
                            ApplnDate, "Currency Code", ApplnCurrencyCode, "Max. Payment Tolerance");
                "Amount to Apply" :=
                    CurrencyExchangeRate.ExchangeAmtFCYToFCY(
                        ApplnDate, "Currency Code", ApplnCurrencyCode, "Amount to Apply");
            end;
        end;
        OnAfterUpdateAmountsForApplication(Rec, ApplnDate, ApplnCurrencyCode, RoundAmounts, UpdateMaxPaymentTolerance);
    end;

    /// <summary>
    /// Gets the remaining payment discount possible, allowing for customization through events.
    /// </summary>
    /// <param name="ReferenceDate">The reference date for calculating the payment discount.</param>
    /// <returns>The remaining payment discount amount possible.</returns>
    procedure GetRemainingPmtDiscPossible(ReferenceDate: Date) RemainingPmtDiscPossible: Decimal
    begin
        RemainingPmtDiscPossible := "Remaining Pmt. Disc. Possible";

        OnAfterGetRemainingPmtDiscPossible(Rec, ReferenceDate, RemainingPmtDiscPossible);
    end;

    local procedure AreOppositeSign(Amount1: Decimal; Amount2: Decimal): Boolean
    var
        Math: Codeunit "Math";
    begin
        if (Amount1 = 0) or (Amount2 = 0) then
            exit(false);

        exit(Math.Sign(Amount1) <> Math.Sign(Amount2));
    end;

    procedure GetDocumentVATPostingSetup(var TempVATPostingSetup: Record "VAT Posting Setup"; GenJnlLine: Record "Gen. Journal Line")
    begin
        if not (Rec."Document Type" in [Rec."Document Type"::"Credit Memo", Rec."Document Type"::Invoice]) then
            exit;

        if not (GenJnlLine."Document Type" in [GenJnlLine."Document Type"::"Credit Memo", GenJnlLine."Document Type"::Invoice]) then
            exit;

        InsertTempVATPostingSetup(TempVATPostingSetup, GenJnlLine."Document Type", GenJnlLine."Document No.");
        InsertTempVATPostingSetup(TempVATPostingSetup, Rec."Document Type", Rec."Document No.");
    end;

    procedure GetDocumentVATPostingSetup(var TempVATPostingSetup: Record "VAT Posting Setup"; CustLedgerEntry: Record "Cust. Ledger Entry")
    begin
        if not (Rec."Document Type" in [Rec."Document Type"::"Credit Memo", Rec."Document Type"::Invoice]) then
            exit;

        if not (CustLedgerEntry."Document Type" in [CustLedgerEntry."Document Type"::"Credit Memo", CustLedgerEntry."Document Type"::Invoice]) then
            exit;
        InsertTempVATPostingSetup(TempVATPostingSetup, CustLedgerEntry."Document Type", CustLedgerEntry."Document No.");
    end;

    local procedure InsertTempVATPostingSetup(var TempVATPostingSetup: Record "VAT Posting Setup"; DocumentType: Enum "Gen. Journal Document Type"; DocumentNo: Code[20])
    begin
        // Only posted credit memo lines supply allocations; otherwise realize the whole invoice proportionally.
        if DocumentType = DocumentType::"Credit Memo" then
            InsertTempVATPostingSetupFromCreditMemo(TempVATPostingSetup, DocumentNo);
    end;

    local procedure InsertTempVATPostingSetupFromInvoice(var TempVATPostingSetup: Record "VAT Posting Setup"; DocumentNo: Code[20])
    var
        SalesInvoiceLine: Record "Sales Invoice Line";
        VATEntry: Record "VAT Entry";
    begin
        SalesInvoiceLine.SetRange("Document No.", DocumentNo);
        SalesInvoiceLine.SetFilter(Type, '<>%1', SalesInvoiceLine.Type::" ");
        SalesInvoiceLine.SetLoadFields(Type, "VAT Bus. Posting Group", "VAT Prod. Posting Group");
        if SalesInvoiceLine.FindSet() then
            repeat
                InsertTempVATPostingSetup(
                  TempVATPostingSetup, SalesInvoiceLine."VAT Bus. Posting Group", SalesInvoiceLine."VAT Prod. Posting Group");
            until SalesInvoiceLine.Next() = 0
        else begin
            // Journal and service invoices have VAT entries, but no posted sales invoice lines.
            SetInvoiceVATEntryFilters(VATEntry, DocumentNo);
            VATEntry.SetLoadFields("Document Type", "Unrealized VAT Entry No.", "VAT Bus. Posting Group", "VAT Prod. Posting Group");
            if VATEntry.FindSet() then
                repeat
                    if IsOriginalInvoiceVATEntry(VATEntry) then
                        InsertTempVATPostingSetup(
                          TempVATPostingSetup, VATEntry."VAT Bus. Posting Group", VATEntry."VAT Prod. Posting Group");
                until VATEntry.Next() = 0;
        end;
    end;

    local procedure SetInvoiceVATEntryFilters(var VATEntry: Record "VAT Entry"; DocumentNo: Code[20])
    begin
        // Use indexed filters, then check the unindexed original-invoice fields while iterating.
        VATEntry.SetRange("Transaction No.", Rec."Transaction No.");
        VATEntry.SetRange("Document No.", DocumentNo);
        VATEntry.SetRange(Type, VATEntry.Type::Sale);
    end;

    local procedure IsOriginalInvoiceVATEntry(VATEntry: Record "VAT Entry"): Boolean
    begin
        exit(
          (VATEntry."Document Type" = VATEntry."Document Type"::Invoice) and
          (VATEntry."Unrealized VAT Entry No." = 0));
    end;

    local procedure InsertTempVATPostingSetupFromCreditMemo(var TempVATPostingSetup: Record "VAT Posting Setup"; DocumentNo: Code[20])
    var
        SalesCrMemoLine: Record "Sales Cr.Memo Line";
    begin
        SalesCrMemoLine.SetRange("Document No.", DocumentNo);
        SalesCrMemoLine.SetFilter(Type, '<>%1', SalesCrMemoLine.Type::" ");
        SalesCrMemoLine.SetLoadFields(Type, "VAT Bus. Posting Group", "VAT Prod. Posting Group");
        if SalesCrMemoLine.FindSet() then
            repeat
                InsertTempVATPostingSetup(
                    TempVATPostingSetup, SalesCrMemoLine."VAT Bus. Posting Group", SalesCrMemoLine."VAT Prod. Posting Group");
            until SalesCrMemoLine.Next() = 0;
    end;

    local procedure InsertTempVATPostingSetup(var TempVATPostingSetup: Record "VAT Posting Setup"; VATBusPostingGroup: Code[20]; VATProdPostingGroup: Code[20])
    begin
        if TempVATPostingSetup.Get(VATBusPostingGroup, VATProdPostingGroup) then
            exit;
        TempVATPostingSetup.Init();
        TempVATPostingSetup."VAT Bus. Posting Group" := VATBusPostingGroup;
        TempVATPostingSetup."VAT Prod. Posting Group" := VATProdPostingGroup;
        TempVATPostingSetup.Insert();
    end;

    procedure GetInvoicePartAmountByVAT(DocType: Enum "Gen. Journal Document Type"; GenJnlLine: Record "Gen. Journal Line";
                                                     VATBusPostingGroup: Code[20];
                                                     VATProdPostingGroup: Code[20]) InvoicePartAmount: Decimal
    var
        SalesInvLine: Record "Sales Invoice Line";
        VATEntry: Record "VAT Entry";
        BaseInvoicePartAmount: Decimal;
        InvoiceVATEntryFound: Boolean;
    begin
        BaseInvoicePartAmount := Rec."Amount (LCY)";

        SalesInvLine.SetCurrentKey("Document No.", "VAT Bus. Posting Group", "VAT Prod. Posting Group");
        SalesInvLine.SetRange("Document No.", Rec."Document No.");
        SalesInvLine.SetRange("VAT Bus. Posting Group", VATBusPostingGroup);
        SalesInvLine.SetRange("VAT Prod. Posting Group", VATProdPostingGroup);
        SalesInvLine.SetLoadFields("Amount Including VAT");
        if SalesInvLine.FindSet() then
            repeat
                InvoicePartAmount += SalesInvLine."Amount Including VAT";
                if InvoicePartAmount >= BaseInvoicePartAmount then begin
                    InvoicePartAmount := BaseInvoicePartAmount;
                    exit;
                end;
            until SalesInvLine.Next() = 0
        else begin
            SetInvoiceVATEntryFilters(VATEntry, Rec."Document No.");
            VATEntry.SetRange("VAT Bus. Posting Group", VATBusPostingGroup);
            VATEntry.SetRange("VAT Prod. Posting Group", VATProdPostingGroup);
            VATEntry.SetLoadFields("Document Type", "Unrealized VAT Entry No.", "Unrealized Amount", "Unrealized Base");
            if VATEntry.FindSet() then
                repeat
                    if IsOriginalInvoiceVATEntry(VATEntry) then begin
                        InvoiceVATEntryFound := true;
                        InvoicePartAmount -= VATEntry."Unrealized Amount" + VATEntry."Unrealized Base";
                    end;
                until VATEntry.Next() = 0;
            if not InvoiceVATEntryFound then
                InvoicePartAmount := BaseInvoicePartAmount;
        end;
    end;

    internal procedure GetAppliedAmountByVATPostingGroup(PaidAmountBeforeApplication: Decimal; InvoicePartAmount: Decimal; VATBusPostingGroup: Code[20]; VATProdPostingGroup: Code[20]; var TempInvoiceVATPostingSetup: Record "VAT Posting Setup" temporary; var InvoiceVATGroupsLoaded: Boolean; var CreditMemoAppliedAmounts: Dictionary of [Code[20], Decimal]): Decimal
    var
        DetailedCustLedgEntry: Record "Detailed Cust. Ledg. Entry";
        AppliedDetailedCustLedgEntry: Record "Detailed Cust. Ledg. Entry";
        CreditMemoDocumentNo: Code[20];
        CreditMemoAppliedAmount: Decimal;
        CreditMemoGroupAppliedAmount: Decimal;
    begin
        Clear(CreditMemoAppliedAmounts);
        DetailedCustLedgEntry.SetLoadFields("Applied Cust. Ledger Entry No.", Unapplied, "Application No.", "Transaction No.", "Amount (LCY)");
        AppliedDetailedCustLedgEntry.SetLoadFields("Cust. Ledger Entry No.", Unapplied, "Amount (LCY)");
        // The current application's details are inserted after invoice VAT realization.
        DetailedCustLedgEntry.SetRange("Cust. Ledger Entry No.", Rec."Entry No.");
        DetailedCustLedgEntry.SetRange("Entry Type", DetailedCustLedgEntry."Entry Type"::Application);
        DetailedCustLedgEntry.SetFilter("Applied Cust. Ledger Entry No.", '<>%1', 0);
        if DetailedCustLedgEntry.FindSet() then
            repeat
                if not DetailedCustLedgEntry.Unapplied then
                    if DetailedCustLedgEntry."Applied Cust. Ledger Entry No." = Rec."Entry No." then begin
                        // When the invoice was applying, the counterpart details hold the individual applications.
                        AppliedDetailedCustLedgEntry.SetRange("Applied Cust. Ledger Entry No.", Rec."Entry No.");
                        AppliedDetailedCustLedgEntry.SetRange("Entry Type", AppliedDetailedCustLedgEntry."Entry Type"::Application);
                        AppliedDetailedCustLedgEntry.SetRange("Application No.", DetailedCustLedgEntry."Application No.");
                        AppliedDetailedCustLedgEntry.SetRange("Transaction No.", DetailedCustLedgEntry."Transaction No.");
                        if AppliedDetailedCustLedgEntry.FindSet() then
                            repeat
                                if not AppliedDetailedCustLedgEntry.Unapplied and
                                   (AppliedDetailedCustLedgEntry."Cust. Ledger Entry No." <> Rec."Entry No.")
                                then
                                    AddAppliedCreditMemoAmount(
                                      AppliedDetailedCustLedgEntry."Cust. Ledger Entry No.", AppliedDetailedCustLedgEntry."Amount (LCY)",
                                      CreditMemoAppliedAmounts);
                            until AppliedDetailedCustLedgEntry.Next() = 0;
                    end else
                        AddAppliedCreditMemoAmount(
                          DetailedCustLedgEntry."Applied Cust. Ledger Entry No.", -DetailedCustLedgEntry."Amount (LCY)",
                          CreditMemoAppliedAmounts);
            until DetailedCustLedgEntry.Next() = 0;

        // Allocate each credit memo's cumulative applied amount once, so partial applications cannot accumulate rounding differences.
        foreach CreditMemoDocumentNo in CreditMemoAppliedAmounts.Keys() do
            CollectAppliedCreditMemoVATGroupAmount(
              CreditMemoDocumentNo, CreditMemoAppliedAmounts.Get(CreditMemoDocumentNo),
              VATBusPostingGroup, VATProdPostingGroup, TempInvoiceVATPostingSetup, InvoiceVATGroupsLoaded,
              CreditMemoAppliedAmount, CreditMemoGroupAppliedAmount);

        // Payments and journal credit memos still settle every invoice group proportionally.
        exit(
          CreditMemoGroupAppliedAmount +
          (PaidAmountBeforeApplication - CreditMemoAppliedAmount) * InvoicePartAmount / Rec."Original Amt. (LCY)");
    end;

    local procedure AddAppliedCreditMemoAmount(AppliedCustLedgerEntryNo: BigInteger; AppliedAmount: Decimal; var CreditMemoAppliedAmounts: Dictionary of [Code[20], Decimal])
    var
        AppliedCustLedgerEntry: Record "Cust. Ledger Entry";
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        PreviousAppliedAmount: Decimal;
    begin
        AppliedCustLedgerEntry.SetLoadFields("Document Type", "Document No.", "Currency Code");
        AppliedCustLedgerEntry.Get(AppliedCustLedgerEntryNo);
        if (AppliedCustLedgerEntry."Document Type" <> AppliedCustLedgerEntry."Document Type"::"Credit Memo") or
           (AppliedCustLedgerEntry."Currency Code" <> '')
        then
            exit;
        SalesCrMemoHeader.SetLoadFields("Cust. Ledger Entry No.");
        if not SalesCrMemoHeader.Get(AppliedCustLedgerEntry."Document No.") then
            exit;
        if SalesCrMemoHeader."Cust. Ledger Entry No." <> AppliedCustLedgerEntry."Entry No." then
            exit;

        if CreditMemoAppliedAmounts.Get(AppliedCustLedgerEntry."Document No.", PreviousAppliedAmount) then
            CreditMemoAppliedAmounts.Set(AppliedCustLedgerEntry."Document No.", PreviousAppliedAmount + AppliedAmount)
        else
            CreditMemoAppliedAmounts.Add(AppliedCustLedgerEntry."Document No.", AppliedAmount);
    end;

    local procedure CollectAppliedCreditMemoVATGroupAmount(CreditMemoDocumentNo: Code[20]; AppliedAmount: Decimal; VATBusPostingGroup: Code[20]; VATProdPostingGroup: Code[20]; var TempInvoiceVATPostingSetup: Record "VAT Posting Setup" temporary; var InvoiceVATGroupsLoaded: Boolean; var CreditMemoAppliedAmount: Decimal; var CreditMemoGroupAppliedAmount: Decimal)
    var
        CreditMemoVATGroupAmounts: Dictionary of [Code[20], Dictionary of [Code[20], Decimal]];
        CreditMemoVATProdGroupAmounts: Dictionary of [Code[20], Decimal];
        DocumentVATBusPostingGroup: Code[20];
        DocumentVATProdPostingGroup: Code[20];
        InvoiceVATBusPostingGroup: Code[20];
        InvoiceVATProdPostingGroup: Code[20];
        CreditMemoVATBusPostingGroup: Code[20];
        CreditMemoVATProdPostingGroup: Code[20];
        CreditMemoAmount: Decimal;
        CreditMemoAmountsLoaded: Boolean;
    begin
        LoadCreditMemoVATGroupAmounts(
          CreditMemoDocumentNo, CreditMemoVATGroupAmounts, CreditMemoAmount, CreditMemoAmountsLoaded);
        if CreditMemoVATGroupAmounts.Count() = 0 then
            exit;

        CreditMemoAppliedAmount += AppliedAmount;
        foreach DocumentVATBusPostingGroup in CreditMemoVATGroupAmounts.Keys() do begin
            CreditMemoVATProdGroupAmounts := CreditMemoVATGroupAmounts.Get(DocumentVATBusPostingGroup);
            foreach DocumentVATProdPostingGroup in CreditMemoVATProdGroupAmounts.Keys() do
                if GetInvoiceVATPostingGroupForCreditMemoVATGroup(
                     CreditMemoDocumentNo, DocumentVATBusPostingGroup, DocumentVATProdPostingGroup,
                     InvoiceVATBusPostingGroup, InvoiceVATProdPostingGroup, TempInvoiceVATPostingSetup, InvoiceVATGroupsLoaded,
                     CreditMemoVATGroupAmounts, CreditMemoAmount, CreditMemoAmountsLoaded)
                then
                    if (InvoiceVATBusPostingGroup = VATBusPostingGroup) and (InvoiceVATProdPostingGroup = VATProdPostingGroup) then
                        CreditMemoGroupAppliedAmount +=
                          Round(
                            GetCreditMemoPartAmountByVAT(
                              CreditMemoDocumentNo, DocumentVATBusPostingGroup, DocumentVATProdPostingGroup,
                              AppliedAmount, CreditMemoVATBusPostingGroup, CreditMemoVATProdPostingGroup,
                              CreditMemoVATGroupAmounts, CreditMemoAmount, CreditMemoAmountsLoaded));
        end;
    end;

    internal procedure GetCreditMemoPartAmountByVAT(CreditMemoDocumentNo: Code[20]; VATBusPostingGroup: Code[20]; VATProdPostingGroup: Code[20]; SettledAmount: Decimal) CreditMemoPartAmount: Decimal
    var
        CreditMemoVATBusPostingGroup: Code[20];
        CreditMemoVATProdPostingGroup: Code[20];
    begin
        exit(
          GetCreditMemoPartAmountByVAT(
            CreditMemoDocumentNo, VATBusPostingGroup, VATProdPostingGroup, SettledAmount,
            CreditMemoVATBusPostingGroup, CreditMemoVATProdPostingGroup));
    end;

    internal procedure GetCreditMemoPartAmountByVAT(CreditMemoDocumentNo: Code[20]; VATBusPostingGroup: Code[20]; VATProdPostingGroup: Code[20]; SettledAmount: Decimal; var CreditMemoVATBusPostingGroup: Code[20]; var CreditMemoVATProdPostingGroup: Code[20]) CreditMemoPartAmount: Decimal
    var
        VATGroupAmounts: Dictionary of [Code[20], Dictionary of [Code[20], Decimal]];
        CreditMemoAmount: Decimal;
        CreditMemoAmountsLoaded: Boolean;
    begin
        exit(
          GetCreditMemoPartAmountByVAT(
            CreditMemoDocumentNo, VATBusPostingGroup, VATProdPostingGroup, SettledAmount,
            CreditMemoVATBusPostingGroup, CreditMemoVATProdPostingGroup,
            VATGroupAmounts, CreditMemoAmount, CreditMemoAmountsLoaded));
    end;

    // Reuse aggregated amounts only within one operation for the same credit memo.
    internal procedure GetCreditMemoPartAmountByVAT(CreditMemoDocumentNo: Code[20]; VATBusPostingGroup: Code[20]; VATProdPostingGroup: Code[20]; SettledAmount: Decimal; var CreditMemoVATBusPostingGroup: Code[20]; var CreditMemoVATProdPostingGroup: Code[20]; var VATGroupAmounts: Dictionary of [Code[20], Dictionary of [Code[20], Decimal]]; var CreditMemoAmount: Decimal; var CreditMemoAmountsLoaded: Boolean) CreditMemoPartAmount: Decimal
    var
        VATProdGroupAmounts: Dictionary of [Code[20], Decimal];
        ExactVATGroupFound: Boolean;
    begin
        Clear(CreditMemoVATBusPostingGroup);
        Clear(CreditMemoVATProdPostingGroup);
        LoadCreditMemoVATGroupAmounts(CreditMemoDocumentNo, VATGroupAmounts, CreditMemoAmount, CreditMemoAmountsLoaded);

        if VATGroupAmounts.Get(VATBusPostingGroup, VATProdGroupAmounts) then
            if VATProdGroupAmounts.Get(VATProdPostingGroup, CreditMemoPartAmount) then begin
                ExactVATGroupFound := true;
                CreditMemoVATBusPostingGroup := VATBusPostingGroup;
                CreditMemoVATProdPostingGroup := VATProdPostingGroup;
            end;

        if CreditMemoAmount = 0 then
            exit(SettledAmount);

        if not ExactVATGroupFound then
            CreditMemoPartAmount :=
              GetEquivalentCreditMemoPartAmountByVAT(
                VATGroupAmounts, VATBusPostingGroup, VATProdPostingGroup,
                CreditMemoVATBusPostingGroup, CreditMemoVATProdPostingGroup);

        CreditMemoPartAmount := CreditMemoPartAmount * Abs(SettledAmount) / Abs(CreditMemoAmount);
        if SettledAmount < 0 then
            CreditMemoPartAmount := -CreditMemoPartAmount;
    end;

    local procedure LoadCreditMemoVATGroupAmounts(CreditMemoDocumentNo: Code[20]; var VATGroupAmounts: Dictionary of [Code[20], Dictionary of [Code[20], Decimal]]; var CreditMemoAmount: Decimal; var CreditMemoAmountsLoaded: Boolean)
    var
        SalesCrMemoLine: Record "Sales Cr.Memo Line";
    begin
        if CreditMemoAmountsLoaded then
            exit;

        Clear(VATGroupAmounts);
        CreditMemoAmount := 0;
        SalesCrMemoLine.SetRange("Document No.", CreditMemoDocumentNo);
        SalesCrMemoLine.SetFilter(Type, '<>%1', SalesCrMemoLine.Type::" ");
        SalesCrMemoLine.SetLoadFields(Type, "Amount Including VAT", "VAT Bus. Posting Group", "VAT Prod. Posting Group");
        if SalesCrMemoLine.FindSet() then
            repeat
                CreditMemoAmount += SalesCrMemoLine."Amount Including VAT";
                AddCreditMemoVATGroupAmount(
                  VATGroupAmounts, SalesCrMemoLine."VAT Bus. Posting Group", SalesCrMemoLine."VAT Prod. Posting Group",
                  SalesCrMemoLine."Amount Including VAT");
            until SalesCrMemoLine.Next() = 0;
        CreditMemoAmountsLoaded := true;
    end;

    local procedure AddCreditMemoVATGroupAmount(var VATGroupAmounts: Dictionary of [Code[20], Dictionary of [Code[20], Decimal]]; VATBusPostingGroup: Code[20]; VATProdPostingGroup: Code[20]; LineAmount: Decimal)
    var
        VATProdGroupAmounts: Dictionary of [Code[20], Decimal];
        GroupAmount: Decimal;
    begin
        if not VATGroupAmounts.Get(VATBusPostingGroup, VATProdGroupAmounts) then
            VATGroupAmounts.Add(VATBusPostingGroup, VATProdGroupAmounts);

        if VATProdGroupAmounts.Get(VATProdPostingGroup, GroupAmount) then
            VATProdGroupAmounts.Set(VATProdPostingGroup, GroupAmount + LineAmount)
        else
            VATProdGroupAmounts.Add(VATProdPostingGroup, LineAmount);
    end;

    local procedure GetEquivalentCreditMemoPartAmountByVAT(VATGroupAmounts: Dictionary of [Code[20], Dictionary of [Code[20], Decimal]]; VATBusPostingGroup: Code[20]; VATProdPostingGroup: Code[20]; var CreditMemoVATBusPostingGroup: Code[20]; var CreditMemoVATProdPostingGroup: Code[20]): Decimal
    var
        InvoiceVATPostingSetup: Record "VAT Posting Setup";
        CreditMemoVATPostingSetup: Record "VAT Posting Setup";
        VATProdGroupAmounts: Dictionary of [Code[20], Decimal];
        DocumentVATBusPostingGroup: Code[20];
        DocumentVATProdPostingGroup: Code[20];
        CandidateVATBusPostingGroup: Code[20];
        CandidateVATProdPostingGroup: Code[20];
        EquivalentVATGroupCount: Integer;
    begin
        InvoiceVATPostingSetup.Get(VATBusPostingGroup, VATProdPostingGroup);

        foreach DocumentVATBusPostingGroup in VATGroupAmounts.Keys() do begin
            VATProdGroupAmounts := VATGroupAmounts.Get(DocumentVATBusPostingGroup);
            foreach DocumentVATProdPostingGroup in VATProdGroupAmounts.Keys() do begin
                CreditMemoVATPostingSetup.Get(
                  DocumentVATBusPostingGroup, DocumentVATProdPostingGroup);
                if AreEquivalentSalesCashBasisVATPostingSetups(InvoiceVATPostingSetup, CreditMemoVATPostingSetup) then begin
                    EquivalentVATGroupCount += 1;
                    CandidateVATBusPostingGroup := DocumentVATBusPostingGroup;
                    CandidateVATProdPostingGroup := DocumentVATProdPostingGroup;
                end;
            end;
        end;

        if EquivalentVATGroupCount <> 1 then
            exit(0);
        CreditMemoVATBusPostingGroup := CandidateVATBusPostingGroup;
        CreditMemoVATProdPostingGroup := CandidateVATProdPostingGroup;

        VATProdGroupAmounts := VATGroupAmounts.Get(CreditMemoVATBusPostingGroup);
        exit(VATProdGroupAmounts.Get(CreditMemoVATProdPostingGroup));
    end;

    internal procedure GetInvoiceVATPostingGroupForCreditMemoVATGroup(CreditMemoDocumentNo: Code[20]; CreditMemoVATBusPostingGroup: Code[20]; CreditMemoVATProdPostingGroup: Code[20]; var InvoiceVATBusPostingGroup: Code[20]; var InvoiceVATProdPostingGroup: Code[20]): Boolean
    var
        TempDocumentVATPostingSetup: Record "VAT Posting Setup" temporary;
        InvoiceVATGroupsLoaded: Boolean;
    begin
        exit(
          GetInvoiceVATPostingGroupForCreditMemoVATGroup(
            CreditMemoDocumentNo, CreditMemoVATBusPostingGroup, CreditMemoVATProdPostingGroup,
            InvoiceVATBusPostingGroup, InvoiceVATProdPostingGroup, TempDocumentVATPostingSetup, InvoiceVATGroupsLoaded));
    end;

    // Reuse the loaded groups only within one operation for the same invoice.
    internal procedure GetInvoiceVATPostingGroupForCreditMemoVATGroup(CreditMemoDocumentNo: Code[20]; CreditMemoVATBusPostingGroup: Code[20]; CreditMemoVATProdPostingGroup: Code[20]; var InvoiceVATBusPostingGroup: Code[20]; var InvoiceVATProdPostingGroup: Code[20]; var TempDocumentVATPostingSetup: Record "VAT Posting Setup" temporary; var InvoiceVATGroupsLoaded: Boolean): Boolean
    var
        CreditMemoVATGroupAmounts: Dictionary of [Code[20], Dictionary of [Code[20], Decimal]];
        CreditMemoAmount: Decimal;
        CreditMemoAmountsLoaded: Boolean;
    begin
        exit(
          GetInvoiceVATPostingGroupForCreditMemoVATGroup(
            CreditMemoDocumentNo, CreditMemoVATBusPostingGroup, CreditMemoVATProdPostingGroup,
            InvoiceVATBusPostingGroup, InvoiceVATProdPostingGroup, TempDocumentVATPostingSetup, InvoiceVATGroupsLoaded,
            CreditMemoVATGroupAmounts, CreditMemoAmount, CreditMemoAmountsLoaded));
    end;

    // Reuse both caches only within one operation for the same invoice and credit memo.
    internal procedure GetInvoiceVATPostingGroupForCreditMemoVATGroup(CreditMemoDocumentNo: Code[20]; CreditMemoVATBusPostingGroup: Code[20]; CreditMemoVATProdPostingGroup: Code[20]; var InvoiceVATBusPostingGroup: Code[20]; var InvoiceVATProdPostingGroup: Code[20]; var TempDocumentVATPostingSetup: Record "VAT Posting Setup" temporary; var InvoiceVATGroupsLoaded: Boolean; var CreditMemoVATGroupAmounts: Dictionary of [Code[20], Dictionary of [Code[20], Decimal]]; var CreditMemoAmount: Decimal; var CreditMemoAmountsLoaded: Boolean): Boolean
    var
        InvoiceVATPostingSetup: Record "VAT Posting Setup";
        CreditMemoVATPostingSetup: Record "VAT Posting Setup";
        CreditMemoVATProdGroupAmounts: Dictionary of [Code[20], Decimal];
        CandidateVATBusPostingGroup: Code[20];
        CandidateVATProdPostingGroup: Code[20];
        EquivalentVATGroupCount: Integer;
    begin
        Clear(InvoiceVATBusPostingGroup);
        Clear(InvoiceVATProdPostingGroup);

        LoadCreditMemoVATGroupAmounts(CreditMemoDocumentNo, CreditMemoVATGroupAmounts, CreditMemoAmount, CreditMemoAmountsLoaded);
        if not CreditMemoVATGroupAmounts.Get(CreditMemoVATBusPostingGroup, CreditMemoVATProdGroupAmounts) then
            exit(false);
        if not CreditMemoVATProdGroupAmounts.ContainsKey(CreditMemoVATProdPostingGroup) then
            exit(false);

        TempDocumentVATPostingSetup.Reset();
        if not InvoiceVATGroupsLoaded then begin
            TempDocumentVATPostingSetup.DeleteAll();
            InsertTempVATPostingSetupFromInvoice(TempDocumentVATPostingSetup, Rec."Document No.");
            InvoiceVATGroupsLoaded := true;
        end;
        if TempDocumentVATPostingSetup.Get(CreditMemoVATBusPostingGroup, CreditMemoVATProdPostingGroup) then begin
            InvoiceVATBusPostingGroup := CreditMemoVATBusPostingGroup;
            InvoiceVATProdPostingGroup := CreditMemoVATProdPostingGroup;
            exit(true);
        end;

        CreditMemoVATPostingSetup.Get(CreditMemoVATBusPostingGroup, CreditMemoVATProdPostingGroup);

        if TempDocumentVATPostingSetup.FindSet() then
            repeat
                InvoiceVATPostingSetup.Get(
                  TempDocumentVATPostingSetup."VAT Bus. Posting Group", TempDocumentVATPostingSetup."VAT Prod. Posting Group");
                if AreEquivalentSalesCashBasisVATPostingSetups(InvoiceVATPostingSetup, CreditMemoVATPostingSetup) then begin
                    EquivalentVATGroupCount += 1;
                    CandidateVATBusPostingGroup := TempDocumentVATPostingSetup."VAT Bus. Posting Group";
                    CandidateVATProdPostingGroup := TempDocumentVATPostingSetup."VAT Prod. Posting Group";
                end;
            until TempDocumentVATPostingSetup.Next() = 0;

        if EquivalentVATGroupCount <> 1 then
            exit(false);
        InvoiceVATBusPostingGroup := CandidateVATBusPostingGroup;
        InvoiceVATProdPostingGroup := CandidateVATProdPostingGroup;
        exit(true);
    end;

    local procedure AreEquivalentSalesCashBasisVATPostingSetups(InvoiceVATPostingSetup: Record "VAT Posting Setup"; CreditMemoVATPostingSetup: Record "VAT Posting Setup"): Boolean
    begin
        exit(
          (InvoiceVATPostingSetup."VAT Bus. Posting Group" = CreditMemoVATPostingSetup."VAT Bus. Posting Group") and
          (InvoiceVATPostingSetup."VAT Calculation Type" = CreditMemoVATPostingSetup."VAT Calculation Type") and
          (InvoiceVATPostingSetup."VAT %" = CreditMemoVATPostingSetup."VAT %") and
          (InvoiceVATPostingSetup."EU Service" = CreditMemoVATPostingSetup."EU Service") and
          (InvoiceVATPostingSetup."Unrealized VAT Type" = InvoiceVATPostingSetup."Unrealized VAT Type"::"Cash Basis") and
          (CreditMemoVATPostingSetup."Unrealized VAT Type" = CreditMemoVATPostingSetup."Unrealized VAT Type"::"Cash Basis") and
          (InvoiceVATPostingSetup."Sales VAT Account" = CreditMemoVATPostingSetup."Sales VAT Account") and
          (InvoiceVATPostingSetup."Sales VAT Unreal. Account" = CreditMemoVATPostingSetup."Sales VAT Unreal. Account"));
    end;

    /// <summary>
    /// Raised after copying customer ledger entry fields from a general journal line.
    /// </summary>
    /// <param name="CustLedgerEntry">The customer ledger entry that was updated.</param>
    /// <param name="GenJournalLine">The general journal line that was copied from.</param>
    [IntegrationEvent(false, false)]
    local procedure OnAfterCopyCustLedgerEntryFromGenJnlLine(var CustLedgerEntry: Record "Cust. Ledger Entry"; GenJournalLine: Record "Gen. Journal Line")
    begin
    end;

    /// <summary>
    /// Raised after copying customer ledger entry fields from a CV ledger entry buffer.
    /// </summary>
    /// <param name="CustLedgerEntry">The customer ledger entry that was updated.</param>
    /// <param name="CVLedgerEntryBuffer">The CV ledger entry buffer that was copied from.</param>
    [IntegrationEvent(false, false)]
    local procedure OnAfterCopyCustLedgerEntryFromCVLedgEntryBuffer(var CustLedgerEntry: Record "Cust. Ledger Entry"; CVLedgerEntryBuffer: Record "CV Ledger Entry Buffer")
    begin
    end;

    procedure ExportEDocument()
    var
        TempBlob: Codeunit "Temp Blob";
        FileManagement: Codeunit "File Management";
    begin
        CalcFields("Signed Document XML");
        if "Signed Document XML".HasValue() then begin
            TempBlob.FromRecord(Rec, FieldNo("Signed Document XML"));
            FileManagement.BLOBExport(TempBlob, "Document No." + '.xml', true);
        end else
            Error(NoStampErr, "Document No.");
    end;

    procedure RequestStampEDocument()
    begin
        EInvoiceMgt.RequestPaymentStampDocument(Rec);
    end;

    procedure CancelEDocument()
    var
        LoCRecRef: RecordRef;
    begin
        LoCRecRef.GetTable(Rec);
        EInvoiceMgt.CancelDocument(LoCRecRef);
    end;

    /// <summary>
    /// Raised after recalculating amounts from one currency to another.
    /// </summary>
    /// <param name="CustLedgerEntry">The customer ledger entry with recalculated amounts.</param>
    /// <param name="FromCurrencyCode">The source currency code.</param>
    /// <param name="ToCurrencyCode">The target currency code.</param>
    /// <param name="PostingDate">The posting date used for exchange rates.</param>
    [IntegrationEvent(false, false)]
    local procedure OnAfterRecalculateAmounts(var CustLedgerEntry: Record "Cust. Ledger Entry"; FromCurrencyCode: Code[10]; ToCurrencyCode: Code[10]; PostingDate: Date)
    begin
    end;

    /// <summary>
    /// Raised before validating the Amount to Apply field to allow custom validation.
    /// </summary>
    /// <param name="CustLedgerEntry">The customer ledger entry being validated.</param>
    [IntegrationEvent(false, false)]
    local procedure OnValidateAmounttoApplyBeforeFieldError(var CustLedgerEntry: Record "Cust. Ledger Entry")
    begin
    end;

    /// <summary>
    /// Raised after attempting to show the document associated with the entry.
    /// </summary>
    /// <param name="CustLedgerEntry">The customer ledger entry.</param>
    [IntegrationEvent(false, false)]
    local procedure OnAfterShowDoc(var CustLedgerEntry: Record "Cust. Ledger Entry")
    begin
    end;

    /// <summary>
    /// Raised after showing the posted document attachment.
    /// </summary>
    /// <param name="CustLedgerEntry">The customer ledger entry.</param>
    /// <param name="DocumentFound">Indicates whether a document was found.</param>
    [IntegrationEvent(false, false)]
    local procedure OnAfterShowPostedDocAttachment(var CustLedgerEntry: Record "Cust. Ledger Entry"; DocumentFound: Boolean)
    begin
    end;

    /// <summary>
    /// Raised after checking whether the posted document has attachments.
    /// </summary>
    /// <param name="CustLedgerEntry">The customer ledger entry.</param>
    /// <param name="HasPostedDocumentAttachment">Returns whether attachments were found.</param>
    [IntegrationEvent(false, false)]
    local procedure OnAfterHasPostedDocAttachment(var CustLedgerEntry: Record "Cust. Ledger Entry"; var HasPostedDocumentAttachment: Boolean)
    begin
    end;

    /// <summary>
    /// Raised before drilling down on customer ledger entries.
    /// </summary>
    /// <param name="CustLedgerEntry">The customer ledger entry record.</param>
    /// <param name="DetailedCustLedgEntry">The detailed customer ledger entry with filters.</param>
    /// <param name="DrillDownPageID">The page ID to use for drill-down.</param>
    [IntegrationEvent(false, false)]
    local procedure OnBeforeDrillDownEntries(var CustLedgerEntry: Record "Cust. Ledger Entry"; var DetailedCustLedgEntry: Record "Detailed Cust. Ledg. Entry"; var DrillDownPageID: Integer)
    begin
    end;

    /// <summary>
    /// Raised before drilling down on overdue customer ledger entries.
    /// </summary>
    /// <param name="CustLedgerEntry">The customer ledger entry record.</param>
    /// <param name="DetailedCustLedgEntry">The detailed customer ledger entry with filters.</param>
    /// <param name="DrillDownPageID">The page ID to use for drill-down.</param>
    [IntegrationEvent(false, false)]
    local procedure OnBeforeDrillDownOnOverdueEntries(var CustLedgerEntry: Record "Cust. Ledger Entry"; var DetailedCustLedgEntry: Record "Detailed Cust. Ledg. Entry"; var DrillDownPageID: Integer)
    begin
    end;

    /// <summary>
    /// Raised before setting the amount to apply for a customer ledger entry.
    /// </summary>
    /// <param name="CustLedgerEntry">The customer ledger entry.</param>
    /// <param name="AppliesToDocNo">The document number to apply to.</param>
    /// <param name="CustomerNo">The customer number.</param>
    [IntegrationEvent(false, false)]
    local procedure OnBeforeSetAmountToApply(var CustLedgerEntry: Record "Cust. Ledger Entry"; AppliesToDocNo: Code[20]; CustomerNo: Code[20])
    begin
    end;

    /// <summary>
    /// Raised before determining the visual style for the entry.
    /// </summary>
    /// <param name="Style">The style text to set.</param>
    /// <param name="IsHandled">Set to true to skip default processing.</param>
    [IntegrationEvent(true, false)]
    local procedure OnBeforeSetStyle(var Style: Text; var IsHandled: Boolean)
    begin
    end;

    /// <summary>
    /// Raised before showing the document associated with the entry.
    /// </summary>
    /// <param name="CustLedgerEntry">The customer ledger entry.</param>
    /// <param name="IsPageOpened">Returns whether a page was opened.</param>
    /// <param name="IsHandled">Set to true to skip default processing.</param>
    [IntegrationEvent(false, false)]
    local procedure OnBeforeShowDoc(CustLedgerEntry: Record "Cust. Ledger Entry"; var IsPageOpened: Boolean; var IsHandled: Boolean)
    begin
    end;

    /// <summary>
    /// Raised before validating the Message to Recipient field.
    /// </summary>
    /// <param name="CustLedgerEntry">The customer ledger entry being validated.</param>
    /// <param name="IsHandled">Set to true to skip default processing.</param>
    [IntegrationEvent(false, false)]
    local procedure OnBeforeValidateMessagetoRecipient(var CustLedgerEntry: Record "Cust. Ledger Entry"; var IsHandled: Boolean)
    begin
    end;

    /// <summary>
    /// Raised after updating amounts for application.
    /// </summary>
    /// <param name="CustLedgerEntry">The customer ledger entry with updated amounts.</param>
    /// <param name="ApplnDate">The application date.</param>
    /// <param name="ApplnCurrencyCode">The application currency code.</param>
    /// <param name="RoundAmounts">Indicates whether amounts were rounded.</param>
    /// <param name="UpdateMaxPaymentTolerance">Indicates whether max payment tolerance was updated.</param>
    [IntegrationEvent(false, false)]
    local procedure OnAfterUpdateAmountsForApplication(var CustLedgerEntry: Record "Cust. Ledger Entry"; ApplnDate: Date; ApplnCurrencyCode: Code[10]; RoundAmounts: Boolean; UpdateMaxPaymentTolerance: Boolean)
    begin
    end;

    /// <summary>
    /// Raised after getting the remaining payment discount possible.
    /// </summary>
    /// <param name="CustLedgerEntry">The customer ledger entry.</param>
    /// <param name="ReferenceDate">The reference date used.</param>
    /// <param name="RemainingPmtDiscPossible">The remaining payment discount amount.</param>
    [IntegrationEvent(false, false)]
    local procedure OnAfterGetRemainingPmtDiscPossible(CustLedgerEntry: Record "Cust. Ledger Entry"; ReferenceDate: Date; var RemainingPmtDiscPossible: Decimal)
    begin
    end;

    /// <summary>
    /// Raised before drilling down on overdue entries to allow custom handling.
    /// </summary>
    /// <param name="DetailedCustLedgEntry">The detailed customer ledger entry with filters.</param>
    /// <param name="IsHandled">Set to true to skip default processing.</param>
    [IntegrationEvent(false, false)]
    local procedure OnBeforeDrillDownOnOverdueEntriesBeforeCode(var DetailedCustLedgEntry: Record "Detailed Cust. Ledg. Entry"; var IsHandled: Boolean)
    begin
    end;

    /// <summary>
    /// Raised before recalculating amounts from one currency to another.
    /// </summary>
    /// <param name="CustLedgerEntry">The customer ledger entry.</param>
    /// <param name="FromCurrencyCode">The source currency code.</param>
    /// <param name="ToCurrencyCode">The target currency code.</param>
    /// <param name="PostingDate">The posting date for exchange rates.</param>
    /// <param name="IsHandled">Set to true to skip default processing.</param>
    [IntegrationEvent(false, false)]
    local procedure OnBeforeRecalculateAmounts(var CustLedgerEntry: Record "Cust. Ledger Entry"; FromCurrencyCode: Code[10]; ToCurrencyCode: Code[10]; PostingDate: Date; var IsHandled: Boolean)
    begin
    end;

    /// <summary>
    /// Raised before updating amounts for application.
    /// </summary>
    /// <param name="CustLedgerEntry">The customer ledger entry.</param>
    /// <param name="ApplnDate">The application date.</param>
    /// <param name="ApplnCurrencyCode">The application currency code.</param>
    /// <param name="RoundAmounts">Indicates whether to round amounts.</param>
    /// <param name="UpdateMaxPaymentTolerance">Indicates whether to update max payment tolerance.</param>
    /// <param name="IsHandled">Set to true to skip default processing.</param>
    [IntegrationEvent(false, false)]
    local procedure OnBeforeUpdateAmountsForApplication(var CustLedgerEntry: Record "Cust. Ledger Entry"; ApplnDate: Date; ApplnCurrencyCode: Code[10]; RoundAmounts: Boolean; UpdateMaxPaymentTolerance: Boolean; var IsHandled: Boolean)
    begin
    end;

    /// <summary>
    /// Raised after calculating the remaining amount when setting amount to apply.
    /// </summary>
    /// <param name="CustLedgerEntry">The customer ledger entry.</param>
    [IntegrationEvent(false, false)]
    local procedure OnSetAmountToApplyOnAfterCalcRemainingAmount(var CustLedgerEntry: Record "Cust. Ledger Entry")
    begin
    end;

    /// <summary>
    /// Raised before validating the Max Payment Tolerance field to allow custom validation.
    /// </summary>
    /// <param name="CustLedgerEntry">The customer ledger entry being validated.</param>
    [IntegrationEvent(false, false)]
    local procedure OnValidateMaxPaymentToleranceOnBeforeFieldError(var CustLedgerEntry: Record "Cust. Ledger Entry")
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnAfterSetAppliesToDocFilters(var CustLedgerEntry: Record "Cust. Ledger Entry"; var GeneralJournalLine: Record "Gen. Journal Line")
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnAfterClearDocumentFilters(var Rec: Record "Cust. Ledger Entry")
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnSetApplyToFiltersOnBeforeSetFilters(var Rec: Record "Cust. Ledger Entry")
    begin
    end;
}
