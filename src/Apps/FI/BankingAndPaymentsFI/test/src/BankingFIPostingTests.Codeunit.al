// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Bank.Payment;

using Microsoft.Bank.BankAccount;
using Microsoft.Finance.GeneralLedger.Journal;
using Microsoft.Purchases.Document;
using Microsoft.Purchases.History;
using Microsoft.Purchases.Payables;
using Microsoft.Purchases.Vendor;
#if not CLEAN30
using System.Environment.Configuration;
#endif
using System.TestLibraries.Utilities;

codeunit 148232 "Banking FI Posting Tests"
{
    Subtype = Test;
    TestPermissions = Disabled;
    EventSubscriberInstance = Manual;

    var
        CapturedJournal: Record "Gen. Journal Line";
        TempCapturedPayable: Record "Payable Vendor Ledger Entry" temporary;
        TempCapturedBuffer: Record "Vendor Payment Buffer" temporary;
        Assert: Codeunit Assert;
        LibraryBanking: Codeunit "Library - Banking FI";
        LibraryPurchasePosting: Codeunit "Library - Purchase";
        LibraryInventory: Codeunit "Library - Inventory";
        LibraryVariableStorage: Codeunit "Library - Variable Storage";
        LibrarySetupStorage: Codeunit "Library - Setup Storage";
        RequestSentToBank: Boolean;
        RequestSummarize: Boolean;
        RequestUseDueDate: Boolean;
        RequestBankNo: Code[20];
        FailOnSave: Boolean;
        MissingVendorInvoiceMsg: Label 'Enter %1 for vendor %2.', Comment = '%1 = vendor invoice number caption, %2 = vendor number';
        StopSuggestionAfterAmountCalculationErr: Label 'Stop the suggestion after amount calculation.';

    [Test]
    procedure PurchaseMessagesCopyToJournal()
    var
        Header: Record "Purchase Header";
        Journal: Record "Gen. Journal Line";
    begin
        EnableFeature();
        Header."Bank Message Type" := Header."Bank Message Type"::"Long Message";
        Header."Payment Message" := 'Payment part one';
        Header."Payment Message 2" := 'Payment part two';
        Header."Due Date" := WorkDate();
        Journal.CopyFromPurchHeader(Header);
        Assert.AreEqual(Header."Bank Message Type", Journal."Bank Message Type", 'The message ordinal must be copied.');
        Assert.AreEqual(Header."Payment Message", Journal."Payment Message", 'The first message must be copied.');
        Assert.AreEqual(Header."Payment Message 2", Journal."Payment Message 2", 'The second message must be copied.');
        Assert.AreEqual(Header."Due Date", Journal."Planned Payment Date", 'The due date must initialize the payment date.');
        DisableFeature();
    end;

    [Test]
    procedure PostedJournalRetainsReferenceAndMessageFields()
    var
        Journal: Record "Gen. Journal Line";
        PostedJournal: Record "Posted Gen. Journal Line";
    begin
        EnableFeature();
        Journal."Payment Reference No." := '268745';
        Journal."Bank Message Type" := Journal."Bank Message Type"::Message;
        Journal."Payment Message" := 'Posted message';
        Journal."Payment Message 2" := 'Continuation';
        Journal."Planned Payment Date" := WorkDate();
        PostedJournal.TransferFields(Journal);
        Assert.AreEqual(Journal."Payment Reference No.", PostedJournal."Payment Reference No.", 'Posted history must retain the payment reference.');
        Assert.AreEqual(Journal."Payment Message", PostedJournal."Payment Message", 'Posted history must retain the message.');
        Assert.AreEqual(Journal."Planned Payment Date", PostedJournal."Planned Payment Date", 'Posted history must retain the payment date.');
        DisableFeature();
    end;

    [Test]
    procedure SuggestedPaymentRetainsNonSummarizedMessages()
    begin
        VerifySuggestedPaymentMessages(false);
    end;

    [Test]
    procedure SuggestedPaymentRetainsSummarizedMessages()
    begin
        VerifySuggestedPaymentMessages(true);
    end;

    [Test]
    [HandlerFunctions('SuggestionRequestPage,SuggestionMessage')]
    procedure SentToBankUsesFirstDateAndLastAmount()
    var
        Entry: Record "Vendor Ledger Entry";
        Journal: Record "Gen. Journal Line";
        Bank: Record "Bank Account";
        OtherBank: Record "Bank Account";
        TempPayable: Record "Payable Vendor Ledger Entry" temporary;
        TempBuffer: Record "Vendor Payment Buffer" temporary;
        CalculatedJournal: Record "Gen. Journal Line";
        Observer: Codeunit "Banking FI Posting Tests";
        LibraryERM: Codeunit "Library - ERM";
    begin
        EnableFeature();
        CreateSuggestionInvoice(Entry, Journal, Bank);
        LibraryERM.CreateBankAccount(OtherBank);
        CreateExport(Entry, OtherBank."No.", WorkDate() + 4, 91, true, false);
        CreateExport(Entry, Bank."No.", WorkDate() + 2, 11, true, false);
        CreateExport(Entry, Bank."No.", WorkDate() + 20, 37, true, false);
        CreateExport(Entry, OtherBank."No.", WorkDate() + 3, 99, true, false);
        CreateExport(Entry, Bank."No.", WorkDate() + 5, 101, false, false);
        CreateExport(Entry, Bank."No.", WorkDate() + 6, 102, true, true);
        BindSubscription(Observer);
        Commit();

        RunSuggestion(Entry, Journal, Bank."No.", true, false, true, false);

        Observer.GetCapturedAmounts(CalculatedJournal, TempPayable, TempBuffer);
        Assert.AreEqual(WorkDate() + 2, CalculatedJournal."Posting Date", 'Selection must use the first eligible bank/date/status match before calculation.');
        Assert.AreEqual(37, TempPayable.Amount, 'The last bank/status match wins, without a date cutoff or summation.');
        Entry.CalcFields("Remaining Amt. (LCY)");
        Assert.AreEqual(-Entry."Remaining Amt. (LCY)", TempPayable."Amount (LCY)", 'The override must not recalculate the already validated LCY amount.');
        Assert.AreEqual(Bank."No.", TempBuffer."Payment Bal. Account No.", 'The non-summary buffer must retain the bank from the last matching export.');
        AssertSuggestedLine(Journal, 37, WorkDate() + 3);
        Assert.AreEqual(WorkDate() + 20, Journal."Planned Payment Date", 'The non-summary buffer must use the last bank/status match without a date cutoff.');
        Entry.Get(Entry."Entry No.");
        Assert.AreEqual(0, Entry."Accepted Payment Tolerance", 'A selected entry must have its tolerance cleared.');
        UnbindSubscription(Observer);
        DisableFeature();
    end;

    [Test]
    [HandlerFunctions('SuggestionRequestPage')]
    procedure SentToBankSkipsUnavailableExports()
    var
        Entry: Record "Vendor Ledger Entry";
        OtherEntry: Record "Vendor Ledger Entry";
        Journal: Record "Gen. Journal Line";
        Bank: Record "Bank Account";
        OtherBank: Record "Bank Account";
        LibraryERM: Codeunit "Library - ERM";
    begin
        EnableFeature();
        CreateSuggestionInvoice(Entry, Journal, Bank);
        LibraryERM.CreateBankAccount(OtherBank);
        CreateExport(Entry, OtherBank."No.", WorkDate() + 2, 11, true, false);
        CreateExport(Entry, Bank."No.", WorkDate() + 20, 12, true, false);
        CreateExport(Entry, Bank."No.", WorkDate() + 2, 13, false, false);
        CreateExport(Entry, Bank."No.", WorkDate() + 2, 14, true, true);
        OtherEntry."Entry No." := Entry."Entry No." + 1;
        CreateExport(OtherEntry, Bank."No.", WorkDate() + 2, 15, true, false);
        Commit();

        RunSuggestion(Entry, Journal, Bank."No.", true, false, true, false);

        Assert.IsTrue(Journal.IsEmpty(), 'Wrong bank, date, status or ledger entry must not be suggested.');
        Entry.Get(Entry."Entry No.");
        Assert.AreEqual(1, Entry."Accepted Payment Tolerance", 'Skipping must not clear tolerance.');
        DisableFeature();
    end;

    [Test]
    procedure UnselectedUsesNormalAmountAndDomesticDate()
    var
        Entry: Record "Vendor Ledger Entry";
        Journal: Record "Gen. Journal Line";
        Bank: Record "Bank Account";
    begin
        EnableFeature();
        CreateSuggestionInvoice(Entry, Journal, Bank);
        CreateExport(Entry, Bank."No.", WorkDate() + 3, 37, true, false);
        RunSuggestion(Entry, Journal, '', false, false, false, false);
        Entry.CalcFields("Remaining Amount");
        AssertSuggestedLine(Journal, -Entry."Remaining Amount", WorkDate() + 3);
        Assert.AreEqual(WorkDate() + 3, Journal."Planned Payment Date", 'Unselected, request-page-free runs must still populate the non-summary export date.');
        DisableFeature();
    end;

    [Test]
    [HandlerFunctions('SuggestionRequestPage,SuggestionMessage')]
    procedure SentToBankSummaryUsesRequestedFallback()
    var
        Entry: Record "Vendor Ledger Entry";
        Journal: Record "Gen. Journal Line";
        Bank: Record "Bank Account";
        Exported: Record "Ref. Payment - Exported FI";
    begin
        EnableFeature();
        CreateSuggestionInvoice(Entry, Journal, Bank);
        Exported.SetRange("Entry No.", 0);
        Exported.SetRange(Transferred, true);
        Exported.SetRange("Posted to G/L", false);
        Exported.DeleteAll();
        CreateExport(Entry, Bank."No.", WorkDate() + 2, 11, true, false);
        CreateExport(Entry, Bank."No.", WorkDate() + 20, 37, true, false);
        Commit();
        RunSuggestion(Entry, Journal, Bank."No.", true, true, true, false);
        AssertSuggestedLine(Journal, 37, WorkDate() + 2);
        Assert.AreEqual(Entry."Planned Payment Date", Journal."Planned Payment Date", 'Summary fields must retain the vendor ledger date, not the non-summary export date.');
        DisableFeature();
    end;

    [Test]
    [HandlerFunctions('SuggestionMessage')]
    procedure ZeroDomesticDateFallsBackToPostingDate()
    var
        Entry: Record "Vendor Ledger Entry";
        Journal: Record "Gen. Journal Line";
        Bank: Record "Bank Account";
    begin
        EnableFeature();
        CreateSuggestionInvoice(Entry, Journal, Bank);
        CreateExport(Entry, Bank."No.", WorkDate() + 3, 11, true, false);
        CreateExport(Entry, Bank."No.", 0D, 37, true, false);
        RunSuggestion(Entry, Journal, Bank."No.", false, false, false, false);
        Entry.CalcFields("Remaining Amount");
        AssertSuggestedLine(Journal, -Entry."Remaining Amount", WorkDate() + 1);
        Assert.AreEqual(0D, Journal."Planned Payment Date", 'A zero date in the last export must not retain an earlier export date.');
        DisableFeature();
    end;

    [Test]
    [HandlerFunctions('SuggestionRequestPage,SuggestionMessage')]
    procedure ZeroDomesticDatePreservesDueDateOffset()
    var
        Entry: Record "Vendor Ledger Entry";
        Journal: Record "Gen. Journal Line";
        Bank: Record "Bank Account";
    begin
        EnableFeature();
        CreateSuggestionInvoice(Entry, Journal, Bank);
        CreateExport(Entry, Bank."No.", 0D, 37, true, false);
        Commit();
        RunSuggestion(Entry, Journal, Bank."No.", false, false, true, true);
        Entry.CalcFields("Remaining Amount");
        AssertSuggestedLine(Journal, -Entry."Remaining Amount", Entry."Due Date" + 2);
        DisableFeature();
    end;

    [Test]
    [HandlerFunctions('SuggestionRequestPage,SuggestionMessage')]
    procedure SuccessiveReportsDoNotShareSentToBank()
    var
        Entry: Record "Vendor Ledger Entry";
        Journal: Record "Gen. Journal Line";
        Bank: Record "Bank Account";
    begin
        EnableFeature();
        CreateSuggestionInvoice(Entry, Journal, Bank);
        Commit();
        RunSuggestion(Entry, Journal, Bank."No.", true, false, true, false);
        Assert.IsTrue(Journal.IsEmpty(), 'Selected must exclude an entry with no export.');
        RunSuggestion(Entry, Journal, Bank."No.", false, false, false, false);
        Entry.CalcFields("Remaining Amount");
        AssertSuggestedLine(Journal, -Entry."Remaining Amount", WorkDate() + 1);
        DisableFeature();
    end;

    [Test]
    [HandlerFunctions('SuggestionRequestPage,SuggestionMessage')]
    procedure FailedReportDoesNotLeakSentToBank()
    var
        Entry: Record "Vendor Ledger Entry";
        Journal: Record "Gen. Journal Line";
        Bank: Record "Bank Account";
        Exported: Record "Ref. Payment - Exported FI";
        Observer: Codeunit "Banking FI Posting Tests";
    begin
        EnableFeature();
        CreateSuggestionInvoice(Entry, Journal, Bank);
        CreateExport(Entry, Bank."No.", WorkDate() + 2, 37, true, false);
        Observer.SetFailOnSave();
        BindSubscription(Observer);
        Commit();
        asserterror RunSuggestion(Entry, Journal, Bank."No.", true, false, true, false);
        Assert.ExpectedError(StopSuggestionAfterAmountCalculationErr);
        UnbindSubscription(Observer);
        Exported.SetRange("Entry No.", Entry."Entry No.");
        Exported.DeleteAll();

        RunSuggestion(Entry, Journal, Bank."No.", false, false, false, false);

        Entry.CalcFields("Remaining Amount");
        AssertSuggestedLine(Journal, -Entry."Remaining Amount", WorkDate() + 1);
        DisableFeature();
    end;

#if not CLEAN30
    [Test]
    [HandlerFunctions('SuggestionMessage')]
    procedure FeatureOffIgnoresNewExportedPayments()
    var
        Entry: Record "Vendor Ledger Entry";
        Journal: Record "Gen. Journal Line";
        Bank: Record "Bank Account";
        FeatureManagementFacade: Codeunit "Feature Management Facade";
    begin
        Assert.IsFalse(FeatureManagementFacade.IsEnabled('BankingAndPaymentsFI'), 'Feature-off integration tests require an inactive installation, not an unsafe rollback after migration.');
        LibraryBanking.SetFeatureEnabled(false);
        BindSubscription(LibraryBanking);
        CreateSuggestionInvoice(Entry, Journal, Bank);
        CreateExport(Entry, Bank."No.", WorkDate() + 3, 37, true, false);
        RunSuggestion(Entry, Journal, Bank."No.", false, false, false, false);
        Entry.CalcFields("Remaining Amount");
        AssertSuggestedLine(Journal, -Entry."Remaining Amount", WorkDate() + 1);
        Assert.AreEqual(0D, Journal."Planned Payment Date", 'Feature OFF must not populate extension payment fields.');
        UnbindSubscription(LibraryBanking);
    end;
#endif

    [Test]
    procedure ReferenceMessageModeClearsOriginalPurchaseMessage()
    var
        PurchaseHeader: Record "Purchase Header";
        BankNosCheck: Codeunit "Bank Nos Check FI";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Original purchase-message mode zero clears the initial message for a real pay-to vendor.
        Initialize();

        // [GIVEN] Vendor "V" has account "1030" and purchase header "P" has the original initial message.
        CreateOriginalMessageHeader(PurchaseHeader, 0, '9999');

        // [WHEN] The real public purchase-message checker is called.
        BankNosCheck.PurchMessageCheck(PurchaseHeader);

        // [THEN] Mode zero clears the original message.
        Assert.AreEqual('', PurchaseHeader."Payment Message", 'The original reference mode must clear the initial purchase message.');
        LibrarySetupStorage.Restore();
    end;

    [Test]
    [HandlerFunctions('MissingVendorInvoiceMessage')]
    procedure InvoiceInformationWithoutVendorInvoiceClearsOriginalMessage()
    var
        PurchaseHeader: Record "Purchase Header";
        BankNosCheck: Codeunit "Bank Nos Check FI";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Original invoice-information mode clears the message when its vendor invoice number is missing.
        Initialize();

        // [GIVEN] Vendor "V" has account "1030" but purchase header "P" has no vendor invoice number.
        CreateOriginalMessageHeader(PurchaseHeader, 1, '');

        // [WHEN] The real checker attempts to construct the invoice information.
        BankNosCheck.PurchMessageCheck(PurchaseHeader);

        // [THEN] It reports the missing input and clears the initial message.
        Assert.AreEqual(StrSubstNo(MissingVendorInvoiceMsg, PurchaseHeader.FieldCaption("Vendor Invoice No."), PurchaseHeader."Pay-to Vendor No."),
            LibraryVariableStorage.DequeueText(), 'The real missing-invoice message must identify the original input and pay-to vendor.');
        Assert.AreEqual('', PurchaseHeader."Payment Message", 'Missing invoice information must not retain an initial message.');
        LibraryVariableStorage.AssertEmpty();
        LibrarySetupStorage.Restore();
    end;

    [Test]
    procedure InvoiceInformationPreservesOriginalFixedWidthParts()
    var
        PurchaseHeader: Record "Purchase Header";
        BankNosCheck: Codeunit "Bank Nos Check FI";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Original invoice-information mode retains the ten- and fifteen-character message parts.
        Initialize();

        // [GIVEN] Vendor "V" has account "1030" and purchase header "P" has invoice number "9999".
        CreateOriginalMessageHeader(PurchaseHeader, 1, '9999');

        // [WHEN] The public checker composes the actual purchase message.
        BankNosCheck.PurchMessageCheck(PurchaseHeader);

        // [THEN] Both original padded fields occupy their original positions.
        VerifyOriginalInvoiceInformation(PurchaseHeader."Payment Message");
        LibrarySetupStorage.Restore();
    end;

    [Test]
    procedure BlankInvoiceMessageFailurePreservesPurchaseInvoicePostingNumber()
    var
        PurchaseHeader: Record "Purchase Header";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Original purchase-invoice posting rejects an empty message without assigning a posting number.
        Initialize();

        // [GIVEN] Purchase invoice "PI" has an item line and an empty replacement message.
        CreatePurchaseWithBlankMessage(PurchaseHeader, PurchaseHeader."Document Type"::Invoice);
        Commit();

        // [WHEN] The original invoice-only posting path is executed.
        asserterror LibraryPurchasePosting.PostPurchaseDocument2(PurchaseHeader, false, true);

        // [THEN] Message validation fails before the invoice posting number is changed.
        VerifyBlankMessagePostingFailure(PurchaseHeader);
    end;

    [Test]
    procedure BlankInvoiceMessageFailurePreservesPurchaseOrderPostingNumber()
    var
        PurchaseHeader: Record "Purchase Header";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Original receive-and-invoice posting rejects an empty message without assigning a posting number.
        Initialize();

        // [GIVEN] Purchase order "PO" has an item line and an empty replacement message.
        CreatePurchaseWithBlankMessage(PurchaseHeader, PurchaseHeader."Document Type"::Order);
        Commit();

        // [WHEN] The original receive-and-invoice path is executed.
        asserterror LibraryPurchasePosting.PostPurchaseDocument2(PurchaseHeader, true, true);

        // [THEN] Message validation fails before the order posting number is changed.
        VerifyBlankMessagePostingFailure(PurchaseHeader);
    end;

    [Test]
    procedure ReceiveOnlyPurchaseOrderPermitsOriginalBlankMessage()
    var
        PurchaseHeader: Record "Purchase Header";
        PurchaseReceiptHeader: Record "Purch. Rcpt. Header";
        ReceiptNo: Code[20];
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Original receive-only purchase posting permits an empty invoice message.
        Initialize();

        // [GIVEN] Purchase order "PO" has the original empty-message fixture.
        CreatePurchaseWithBlankMessage(PurchaseHeader, PurchaseHeader."Document Type"::Order);

        // [WHEN] The actual document is received without invoicing.
        ReceiptNo := LibraryPurchasePosting.PostPurchaseDocument2(PurchaseHeader, true, false);

        // [THEN] The original boundary produces a real posted receipt.
        Assert.IsTrue(PurchaseReceiptHeader.Get(ReceiptNo), 'Receive-only posting must create the original purchase receipt.');
        LibrarySetupStorage.Restore();
    end;

    [Test]
    procedure PurchaseCreditMemoPermitsOriginalBlankMessage()
    var
        PurchaseHeader: Record "Purchase Header";
        PurchaseCreditMemoHeader: Record "Purch. Cr. Memo Hdr.";
        CreditMemoNo: Code[20];
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Original purchase-credit-memo posting permits an empty invoice message.
        Initialize();

        // [GIVEN] Purchase credit memo "PC" has the original empty-message fixture.
        CreatePurchaseWithBlankMessage(PurchaseHeader, PurchaseHeader."Document Type"::"Credit Memo");

        // [WHEN] The actual credit memo is posted.
        CreditMemoNo := LibraryPurchasePosting.PostPurchaseDocument2(PurchaseHeader, false, true);

        // [THEN] The original boundary produces a real posted credit memo.
        Assert.IsTrue(PurchaseCreditMemoHeader.Get(CreditMemoNo), 'The blank-message exemption must create the original posted credit memo.');
        LibrarySetupStorage.Restore();
    end;

    local procedure Initialize()
    begin
        Clear(LibrarySetupStorage);
        LibrarySetupStorage.SavePurchasesSetup();
        LibrarySetupStorage.SaveSalesSetup();
        LibrarySetupStorage.SaveServiceMgtSetup();
        LibrarySetupStorage.SaveGeneralLedgerSetup();
        LibraryBanking.InitializeCompanySetup();
        LibraryBanking.SetCompletedFeatureFixture();
        LibraryVariableStorage.Clear();
    end;

    local procedure CreateOriginalMessageHeader(var PurchaseHeader: Record "Purchase Header"; MessageType: Integer; VendorInvoiceNo: Code[35])
    var
        Vendor: Record Vendor;
    begin
        LibraryPurchasePosting.CreateVendor(Vendor);
        Vendor."Our Account No." := '1030';
        Vendor.Modify();
        PurchaseHeader."Bank Message Type" := MessageType;
        PurchaseHeader."Payment Message" := 'InitialValue';
        PurchaseHeader."Pay-to Vendor No." := Vendor."No.";
        PurchaseHeader."Vendor Invoice No." := VendorInvoiceNo;
    end;

    local procedure VerifyOriginalInvoiceInformation(PaymentMessage: Text)
    begin
        Assert.AreEqual('1030      ', CopyStr(PaymentMessage, 1, 10), 'The original account information must occupy positions one through ten.');
        Assert.AreEqual('9999           ', CopyStr(PaymentMessage, 11, 15), 'The original vendor invoice number must occupy the next fifteen characters.');
    end;

    local procedure CreatePurchaseWithBlankMessage(var PurchaseHeader: Record "Purchase Header"; DocumentType: Enum "Purchase Document Type")
    var
        PurchaseLine: Record "Purchase Line";
    begin
        LibraryPurchasePosting.CreatePurchHeader(PurchaseHeader, DocumentType, LibraryPurchasePosting.CreateVendorNo());
        PurchaseHeader.Validate("Payment Message", '');
        PurchaseHeader.Modify(true);
        LibraryPurchasePosting.CreatePurchaseLine(
            PurchaseLine, PurchaseHeader, PurchaseLine.Type::Item, LibraryInventory.CreateItemNo(), 10);
    end;

    local procedure VerifyBlankMessagePostingFailure(var PurchaseHeader: Record "Purchase Header")
    begin
        Assert.ExpectedError(PurchaseHeader.FieldCaption("Payment Message"));
        Assert.ExpectedError(PurchaseHeader."No.");
        Assert.ExpectedErrorCode('TestField');
        PurchaseHeader.Get(PurchaseHeader."Document Type", PurchaseHeader."No.");
        Assert.AreEqual('', PurchaseHeader."Posting No.", 'The original message check must fail before a posting number is assigned.');
        LibrarySetupStorage.Restore();
    end;

    local procedure CreateSuggestionInvoice(var Entry: Record "Vendor Ledger Entry"; var Journal: Record "Gen. Journal Line"; var Bank: Record "Bank Account")
    var
        Header: Record "Purchase Header";
        JournalTemplate: Record "Gen. Journal Template";
        Batch: Record "Gen. Journal Batch";
        LibraryPurchase: Codeunit "Library - Purchase";
        LibraryERM: Codeunit "Library - ERM";
        InvoiceNo: Code[20];
    begin
        LibraryPurchase.CreatePurchaseInvoice(Header);
        Header.SetHideValidationDialog(true);
        Header.Validate("Currency Code", '');
        Header.Validate("Payment Discount %", 0);
        Header."Payment Message" := 'Report instance payment';
#if not CLEAN30
#pragma warning disable AL0432
        Header."Invoice Message" := 'Report instance payment';
#pragma warning restore AL0432
#endif
        Header.Validate("Due Date", WorkDate());
        Header.Modify(true);
        InvoiceNo := LibraryPurchase.PostPurchaseDocument(Header, true, true);
        Entry.SetRange("Vendor No.", Header."Buy-from Vendor No.");
        Entry.SetRange("Document Type", Entry."Document Type"::Invoice);
        Entry.SetRange("Document No.", InvoiceNo);
        Entry.FindFirst();
        Entry."Accepted Payment Tolerance" := 1;
        Entry.Modify();
        LibraryERM.CreateGenJournalTemplate(JournalTemplate);
        LibraryERM.CreateGenJournalBatch(Batch, JournalTemplate.Name);
        LibraryERM.CreateBankAccount(Bank);
        Journal."Journal Template Name" := Batch."Journal Template Name";
        Journal."Journal Batch Name" := Batch.Name;
    end;

    local procedure CreateExport(Entry: Record "Vendor Ledger Entry"; BankNo: Code[20]; PaymentDate: Date; Amount: Decimal; Transferred: Boolean; Posted: Boolean)
    var
        Exported: Record "Ref. Payment - Exported FI";
        No: Integer;
    begin
        if Exported.FindLast() then
            No := Exported."No.";
        Exported.Init();
        Exported."No." := No + 1;
        Exported."Vendor No." := Entry."Vendor No.";
        Exported."Entry No." := Entry."Entry No.";
        Exported."Payment Account" := BankNo;
        Exported."Payment Date" := PaymentDate;
        Exported.Amount := Amount;
        Exported.Transferred := Transferred;
        Exported."Posted to G/L" := Posted;
        Exported.Insert();
    end;

    local procedure RunSuggestion(Entry: Record "Vendor Ledger Entry"; var Journal: Record "Gen. Journal Line"; BankNo: Code[20]; SentToBank: Boolean; Summarize: Boolean; WithRequestPage: Boolean; UseDueDate: Boolean)
    var
        Vendor: Record Vendor;
        Suggestion: Report "Suggest Vendor Payments";
    begin
        RequestSentToBank := SentToBank;
        RequestSummarize := Summarize;
        RequestUseDueDate := UseDueDate;
        RequestBankNo := BankNo;
        Suggestion.SetGenJnlLine(Journal);
        Vendor.SetRange("No.", Entry."Vendor No.");
        Suggestion.SetTableView(Vendor);
        Suggestion.InitializeRequest(
            WorkDate() + 10, false, 0, false, WorkDate() + 1, 'FI-PAYMENT1', Summarize,
            "Gen. Journal Account Type"::"Bank Account", BankNo, "Bank Payment Type"::" ");
        Suggestion.UseRequestPage(WithRequestPage);
        Suggestion.Run();
        Journal.SetRange("Journal Template Name", Journal."Journal Template Name");
        Journal.SetRange("Journal Batch Name", Journal."Journal Batch Name");
        Journal.SetRange("Account Type", Journal."Account Type"::Vendor);
        Journal.SetRange("Account No.", Entry."Vendor No.");
    end;

    local procedure AssertSuggestedLine(var Journal: Record "Gen. Journal Line"; Amount: Decimal; PostingDate: Date)
    begin
        Assert.AreEqual(1, Journal.Count(), 'Exactly one vendor payment must be suggested.');
        Journal.FindFirst();
        Assert.AreEqual(Amount, Journal.Amount, 'The actual suggested journal amount must match.');
        Assert.AreEqual(PostingDate, Journal."Posting Date", 'The actual posting date must be selected before journal validation.');
    end;

    procedure SetFailOnSave()
    begin
        FailOnSave := true;
    end;

    procedure GetCapturedAmounts(var Journal: Record "Gen. Journal Line"; var Payable: Record "Payable Vendor Ledger Entry" temporary; var Buffer: Record "Vendor Payment Buffer" temporary)
    begin
        Journal := CapturedJournal;
        Payable := TempCapturedPayable;
        Buffer := TempCapturedBuffer;
    end;

    [EventSubscriber(ObjectType::Report, Report::"Suggest Vendor Payments", 'OnInsertGenJournalLineOnBeforeSetPostingDate', '', false, false)]
    local procedure CaptureBuffer(TempVendorPaymentBuffer: Record "Vendor Payment Buffer" temporary)
    begin
        TempCapturedBuffer := TempVendorPaymentBuffer;
    end;

    [EventSubscriber(ObjectType::Report, Report::"Suggest Vendor Payments", 'OnAfterSaveAmount', '', false, false)]
    local procedure CaptureAmounts(var GenJournalLine: Record "Gen. Journal Line"; var TempPayableVendorLedgerEntry: Record "Payable Vendor Ledger Entry" temporary)
    begin
        CapturedJournal := GenJournalLine;
        TempCapturedPayable := TempPayableVendorLedgerEntry;
        if FailOnSave then
            Error(StopSuggestionAfterAmountCalculationErr);
    end;

    [RequestPageHandler]
    procedure SuggestionRequestPage(var Suggestion: TestRequestPage "Suggest Vendor Payments")
    begin
        Suggestion.LastPaymentDate.SetValue(WorkDate() + 10);
        Suggestion.PostingDate.SetValue(WorkDate() + 1);
        Suggestion.StartingDocumentNo.SetValue('FI-PAYMENT1');
        Suggestion.FindPaymentDiscounts.SetValue(false);
        Suggestion.UseVendorPriority.SetValue(false);
        Suggestion."Available Amount (LCY)".SetValue(0);
        Suggestion.SkipExportedPayments.SetValue(false);
        Suggestion.CheckOtherJournalBatches.SetValue(false);
        Suggestion.UseDueDateAsPostingDate.SetValue(false);
        Suggestion.SummarizePerVendor.SetValue(RequestSummarize);
        Suggestion.BalAccountType.SetValue("Gen. Journal Account Type"::"Bank Account");
        Suggestion.BalAccountNo.SetValue(RequestBankNo);
        Suggestion.BankPaymentType.SetValue("Bank Payment Type"::" ");
        Suggestion.SentToBankFI.SetValue(RequestSentToBank);
        Suggestion.UseDueDateAsPostingDate.SetValue(RequestUseDueDate);
        if RequestUseDueDate then
            Suggestion.DueDateOffset.SetValue('<2D>');
        Suggestion.OK().Invoke();
    end;

    [MessageHandler]
    procedure SuggestionMessage(Message: Text[1024])
    begin
    end;

    local procedure VerifySuggestedPaymentMessages(SummarizePerVendor: Boolean)
    var
        PurchaseHeader: Record "Purchase Header";
        Vendor: Record Vendor;
        VendorLedgerEntry: Record "Vendor Ledger Entry";
        JournalTemplate: Record "Gen. Journal Template";
        JournalBatch: Record "Gen. Journal Batch";
        Journal: Record "Gen. Journal Line";
        SuggestVendorPayments: Report "Suggest Vendor Payments";
        LibraryPurchase: Codeunit "Library - Purchase";
        LibraryERM: Codeunit "Library - ERM";
        InvoiceNo: Code[20];
    begin
        EnableFeature();
        LibraryPurchase.CreatePurchaseInvoice(PurchaseHeader);
        PurchaseHeader."Bank Message Type" := PurchaseHeader."Bank Message Type"::"Long Message";
        PurchaseHeader."Payment Message" := 'Suggested payment message';
        PurchaseHeader."Payment Message 2" := 'Suggested payment continuation';
        PurchaseHeader.Validate("Due Date", WorkDate());
        PurchaseHeader.Modify(true);
        InvoiceNo := LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, true);

        VendorLedgerEntry.SetRange("Vendor No.", PurchaseHeader."Buy-from Vendor No.");
        VendorLedgerEntry.SetRange("Document Type", VendorLedgerEntry."Document Type"::Invoice);
        VendorLedgerEntry.SetRange("Document No.", InvoiceNo);
        VendorLedgerEntry.FindFirst();
        VendorLedgerEntry.TestField("Payment Message", PurchaseHeader."Payment Message");

        LibraryERM.CreateGenJournalTemplate(JournalTemplate);
        LibraryERM.CreateGenJournalBatch(JournalBatch, JournalTemplate.Name);
        Journal."Journal Template Name" := JournalBatch."Journal Template Name";
        Journal."Journal Batch Name" := JournalBatch.Name;
        SuggestVendorPayments.SetGenJnlLine(Journal);
        Vendor.SetRange("No.", PurchaseHeader."Buy-from Vendor No.");
        SuggestVendorPayments.SetTableView(Vendor);
        SuggestVendorPayments.InitializeRequest(
            WorkDate(), false, 0, false, WorkDate(), 'FI-PAYMENT', SummarizePerVendor,
            "Gen. Journal Account Type"::"G/L Account", '', "Bank Payment Type"::" ");
        SuggestVendorPayments.UseRequestPage(false);
        SuggestVendorPayments.Run();

        Journal.SetRange("Journal Template Name", JournalBatch."Journal Template Name");
        Journal.SetRange("Journal Batch Name", JournalBatch.Name);
        Journal.SetRange("Account Type", Journal."Account Type"::Vendor);
        Journal.SetRange("Account No.", PurchaseHeader."Buy-from Vendor No.");
        Journal.FindFirst();
        Assert.AreEqual(VendorLedgerEntry."Bank Message Type", Journal."Bank Message Type", 'The suggested payment must retain the message type.');
        Assert.AreEqual(VendorLedgerEntry."Payment Message", Journal."Payment Message", 'The suggested payment must retain the first message.');
        Assert.AreEqual(VendorLedgerEntry."Payment Message 2", Journal."Payment Message 2", 'The suggested payment must retain the continuation.');
        Assert.AreEqual(VendorLedgerEntry."Planned Payment Date", Journal."Planned Payment Date", 'The suggested payment must retain the payment date.');
        DisableFeature();
    end;

    local procedure EnableFeature()
    begin
        UnbindSubscription(LibraryBanking);
        LibraryBanking.SetCompletedFeatureFixture();
#if not CLEAN30
        LibraryBanking.SetFeatureEnabled(true);
        BindSubscription(LibraryBanking);
#endif
    end;

    local procedure DisableFeature()
    begin
#if not CLEAN30
        UnbindSubscription(LibraryBanking);
#endif
    end;

    [MessageHandler]
    procedure MissingVendorInvoiceMessage(Message: Text[1024])
    begin
        LibraryVariableStorage.Enqueue(Message);
    end;
}
