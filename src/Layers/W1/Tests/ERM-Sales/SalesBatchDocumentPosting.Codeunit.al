codeunit 134891 "Sales Batch Document Posting"
{
    Subtype = Test;
    EventSubscriberInstance = Manual;
    TestPermissions = Disabled;

    trigger OnRun()
    begin
        // [FEATURE] [Sales] [UI]
        IsInitialized := false;
    end;

    var
        Assert: Codeunit Assert;
        DocumentErrorsMgt: Codeunit "Document Errors Mgt.";
        LibraryTestInitialize: Codeunit "Library - Test Initialize";
        LibrarySales: Codeunit "Library - Sales";
        LibraryVariableStorage: Codeunit "Library - Variable Storage";
        ReadyToPostInvoicesTemplateTok: Label 'The number of invoices that will be posted is %1. \Do you want to continue?';
        ReadyToPostTwoInvoicesQst: Label 'The number of invoices that will be posted is 2. \Do you want to continue?';
        LibraryRandom: Codeunit "Library - Random";
        BatchCompletedMsg: Label 'All of your selections were processed.';
        LibrarySetupStorage: Codeunit "Library - Setup Storage";
        LibraryApplicationArea: Codeunit "Library - Application Area";
        IsInitialized: Boolean;
        DoYouWantToPostQst: Label 'Do you want to post the %1?';
        ConfirmZeroQuantityPostingMsg: Label 'One or more document lines with a value in the No. field do not have a quantity specified. \Do you want to continue?';

    [Test]
    [HandlerFunctions('ConfirmHandlerYes')]
    [Scope('OnPrem')]
    procedure PostSelectedInvoice()
    var
        SalesHeader: array[3] of Record "Sales Header";
        SalesHeaderUI: Record "Sales Header";
        SalesInvoiceList: TestPage "Sales Invoice List";
    begin
        // [SCENARIO] Cassie can post selected invoice from Sales Invoice List page
        Initialize();

        // [GIVEN] Invoices "X", "Y" and "Z" for Customer "C" with Amount = 100 each
        // [GIVEN] Cassie selects invoice "Y" on Sales Invoice List page and calls "Post Selected" action
        // [WHEN] Cassie confirms she wants to post 1 out 3 invoices
        // [THEN] "Y" posted and system shows message 'Batch successfully completed.'
        // [THEN] Invoices "X" and "Z" remain unposted
        CreateThreeDocuments(
          SalesHeader, SalesHeaderUI, SalesHeader[1]."Document Type"::Invoice, LibraryRandom.RandIntInRange(10, 20));

        SalesInvoiceList.Trap();
        PAGE.Run(PAGE::"Sales Invoice List", SalesHeaderUI);

        LibraryVariableStorage.Enqueue(StrSubstNo(DoYouWantToPostQst, LowerCase(Format(SalesHeader[1]."Document Type"))));
        InvokePostSelectedInvoices(SalesInvoiceList, SalesHeader[2]);

        VerifyTwoOfThreeDocumentsUnposted(SalesHeaderUI, SalesHeader);

        VerifyInvoicePosted(SalesHeader[2]);
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerYes')]
    [Scope('OnPrem')]
    procedure PostSelectedCreditMemo()
    var
        SalesHeader: array[3] of Record "Sales Header";
        SalesHeaderUI: Record "Sales Header";
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        SalesCreditMemos: TestPage "Sales Credit Memos";
    begin
        // [SCENARIO] Cassie can post selected credit memo from Sales Credit Memos page
        Initialize();

        // [GIVEN] Credit Memos "X", "Y" and "Z" for Customer "C" with Amount = 100 each
        // [GIVEN] Cassie selects credit memo "Y" on Sales Credit Memos page and calls "Post Selected" action
        // [WHEN] Cassie confirms she wants to post 1 out 3 credit memos
        // [THEN] "Y" posted and system shows message 'Batch successfully completed.'
        // [THEN] Credit Memos "X" and "Z" remain unposted
        CreateThreeDocuments(
          SalesHeader, SalesHeaderUI, SalesHeader[1]."Document Type"::"Credit Memo", LibraryRandom.RandIntInRange(10, 20));

        SalesCreditMemos.Trap();
        PAGE.Run(PAGE::"Sales Credit Memos", SalesHeaderUI);

        LibraryVariableStorage.Enqueue(StrSubstNo(DoYouWantToPostQst, LowerCase(Format(SalesHeader[1]."Document Type"))));
        InvokePostSelectedCreditMemos(SalesCreditMemos, SalesHeader[2]);

        VerifyTwoOfThreeDocumentsUnposted(SalesHeaderUI, SalesHeader);

        SalesCrMemoHeader.SetRange("Sell-to Customer No.", SalesHeader[2]."Sell-to Customer No.");
        Assert.RecordCount(SalesCrMemoHeader, 1);
    end;

    [Test]
    [HandlerFunctions('PostStrMenuHandler')]
    [Scope('OnPrem')]
    procedure PostSelectedOrder()
    var
        SalesHeader: array[3] of Record "Sales Header";
        SalesHeaderUI: Record "Sales Header";
        SalesShipmentHeader: Record "Sales Shipment Header";
        SalesInvoiceHeader: Record "Sales Invoice Header";
        SalesOrderList: TestPage "Sales Order List";
    begin
        // [SCENARIO] Cassie can post selected order from Sales Order List page
        Initialize();

        // [GIVEN] Orders "X", "Y" and "Z" for Customer "C" with Amount = 100 each
        // [GIVEN] Cassie selects order "Y" on Sales Order List page and calls "Post Selected" action
        // [WHEN] Cassie confirms she wants to post 1 out 3 orders
        // [THEN] "Y" posted and system shows message 'Batch successfully completed.'
        // [THEN] Orders "X" and "Z" remain unposted
        CreateThreeDocuments(
          SalesHeader, SalesHeaderUI, SalesHeader[1]."Document Type"::Order, LibraryRandom.RandIntInRange(10, 20));

        SalesOrderList.Trap();
        PAGE.Run(PAGE::"Sales Order List", SalesHeaderUI);

        LibraryVariableStorage.Enqueue(3); // Ship and Invoice menu choice
        InvokePostSelectedOrders(SalesOrderList, SalesHeader[2]);

        VerifyTwoOfThreeDocumentsUnposted(SalesHeaderUI, SalesHeader);

        SalesShipmentHeader.SetRange("Sell-to Customer No.", SalesHeader[2]."Sell-to Customer No.");
        Assert.RecordCount(SalesShipmentHeader, 1);
        SalesInvoiceHeader.SetRange("Sell-to Customer No.", SalesHeader[2]."Sell-to Customer No.");
        Assert.RecordCount(SalesInvoiceHeader, 1);

        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    [HandlerFunctions('PostStrMenuHandler')]
    [Scope('OnPrem')]
    procedure PostSelectedReturnOrder()
    var
        SalesHeader: array[3] of Record "Sales Header";
        SalesHeaderUI: Record "Sales Header";
        ReturnReceiptHeader: Record "Return Receipt Header";
        SalesReturnOrderList: TestPage "Sales Return Order List";
    begin
        // [SCENARIO] Cassie can post selected return order from Sales Return Order List page
        Initialize();

        // [GIVEN] Return orders "X", "Y" and "Z" for Customer "C" with Amount = 100 each
        // [GIVEN] Cassie selects return order "Y" on Sales Return Order List page and calls "Post Selected" action
        // [WHEN] Cassie confirms she wants to post 1 out 3 return orders
        // [THEN] "Y" posted and system shows message 'Batch successfully completed.'
        // [THEN] Return orders "X" and "Z" remain unposted
        CreateThreeDocuments(
          SalesHeader, SalesHeaderUI, SalesHeader[1]."Document Type"::"Return Order", LibraryRandom.RandIntInRange(10, 20));

        SalesReturnOrderList.Trap();
        PAGE.Run(PAGE::"Sales Return Order List", SalesHeaderUI);

        LibraryVariableStorage.Enqueue(3); // Ship and Invoice menu choice
        InvokePostSelectedReturnOrders(SalesReturnOrderList, SalesHeader[2]);

        VerifyTwoOfThreeDocumentsUnposted(SalesHeaderUI, SalesHeader);

        ReturnReceiptHeader.SetRange("Sell-to Customer No.", SalesHeader[2]."Sell-to Customer No.");
        Assert.RecordCount(ReturnReceiptHeader, 1);

        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    [HandlerFunctions('BatchCompletedMessageHandler')]
    [Scope('OnPrem')]
    procedure DateOrderedInvoicesPostedChronologically()
    var
        SalesHeader: array[3] of Record "Sales Header";
        SalesHeaderToPost: Record "Sales Header";
        SalesBatchPostMgt: Codeunit "Sales Batch Post Mgt.";
        StartingNo: Code[20];
    begin
        // [SCENARIO] Date-ordered sales invoices are posted by posting date, then document number.
        Initialize();
        LibrarySales.SetPostWithJobQueue(false);

        // [GIVEN] Three invoices with posting dates D+1, D, D+1 in document number order.
        StartingNo := CreateInvoicesWithPostingDates(SalesHeader, SalesHeaderToPost, true);

        // [WHEN] Post the selected invoices as a batch without replacing posting dates.
        SalesBatchPostMgt.RunBatch(SalesHeaderToPost, false, 0D, false, false, false, true);

        // [THEN] All invoices are posted in chronological order, with equal dates ordered by document number.
        VerifyPostedInvoiceNumber(SalesHeader[2], StartingNo, WorkDate());
        VerifyPostedInvoiceNumber(SalesHeader[1], NextInvoiceNo(StartingNo), CalcDate('<1D>', WorkDate()));
        VerifyPostedInvoiceNumber(SalesHeader[3], NextInvoiceNo(NextInvoiceNo(StartingNo)), CalcDate('<1D>', WorkDate()));
    end;

    [Test]
    [HandlerFunctions('BatchCompletedMessageHandler')]
    [Scope('OnPrem')]
    procedure DateOrderedInvoicesWithReplacementPostingDate()
    var
        SalesHeader: array[3] of Record "Sales Header";
        SalesHeaderToPost: Record "Sales Header";
        SalesBatchPostMgt: Codeunit "Sales Batch Post Mgt.";
        StartingNo: Code[20];
        ReplacementDate: Date;
    begin
        // [SCENARIO] Replacing the posting date makes the document number the tie-breaker.
        Initialize();
        LibrarySales.SetPostWithJobQueue(false);

        // [GIVEN] Three invoices with different original posting dates and one replacement date.
        StartingNo := CreateInvoicesWithPostingDates(SalesHeader, SalesHeaderToPost, true);
        ReplacementDate := CalcDate('<2D>', WorkDate());

        // [WHEN] Batch post the invoices with the replacement posting date.
        SalesBatchPostMgt.RunBatch(SalesHeaderToPost, true, ReplacementDate, false, false, false, true);

        // [THEN] All invoices use the replacement date and retain document number order.
        VerifyPostedInvoiceNumber(SalesHeader[1], StartingNo, ReplacementDate);
        VerifyPostedInvoiceNumber(SalesHeader[2], NextInvoiceNo(StartingNo), ReplacementDate);
        VerifyPostedInvoiceNumber(SalesHeader[3], NextInvoiceNo(NextInvoiceNo(StartingNo)), ReplacementDate);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure NonDateOrderedInvoicesRetainDocumentNumberOrder()
    var
        SalesHeader: array[3] of Record "Sales Header";
        SalesHeaderToPost: Record "Sales Header";
        SalesBatchPostMgt: Codeunit "Sales Batch Post Mgt.";
        EnvironmentInformation: Codeunit "Environment Information";
        StartingNo: Code[20];
    begin
        // [SCENARIO] Ordinary posting number series retain the existing batch processing order.
        if EnvironmentInformation.GetApplicationFamily() = 'IT' then
            exit;
        Initialize();
        LibrarySales.SetPostWithJobQueue(false);
        SetShipmentOnInvoice(false);

        // [GIVEN] Three invoices with posting dates D+1, D, D+1 and a non-date-ordered series.
        StartingNo := CreateInvoicesWithPostingDates(SalesHeader, SalesHeaderToPost, false);

        // [WHEN] Batch post the invoices.
        BindSubscription(this);
        SalesBatchPostMgt.RunBatch(SalesHeaderToPost, false, 0D, false, false, false, true);
        UnbindSubscription(this);

        // [THEN] Posted numbers follow the original document numbers, not the posting dates.
        VerifyPostedInvoiceNumber(SalesHeader[1], StartingNo, CalcDate('<1D>', WorkDate()));
        VerifyPostedInvoiceNumber(SalesHeader[2], NextInvoiceNo(StartingNo), WorkDate());
        VerifyPostedInvoiceNumber(SalesHeader[3], NextInvoiceNo(NextInvoiceNo(StartingNo)), CalcDate('<1D>', WorkDate()));
    end;

    [Test]
    [HandlerFunctions('BatchCompletedMessageHandler')]
    [Scope('OnPrem')]
    procedure DateOrderedInvoicesPostedChronologicallyInBatchJobQueue()
    var
        SalesHeader: array[3] of Record "Sales Header";
        SalesHeaderToPost: Record "Sales Header";
        JobQueueEntry: Record "Job Queue Entry";
        SalesBatchPostMgt: Codeunit "Sales Batch Post Mgt.";
        LibraryJobQueue: Codeunit "Library - Job Queue";
        StartingNo: Code[20];
        Index: Integer;
    begin
        // [SCENARIO] A single batch job queue entry posts date-ordered invoices chronologically.
        Initialize();
        LibrarySales.SetPostWithJobQueue(true);
        LibrarySales.SetPostAndPrintWithJobQueue(false);
        BindSubscription(LibraryJobQueue);
        LibraryJobQueue.SetDoNotSkipProcessBatchInBackground(true);

        // [GIVEN] Three invoices with posting dates D+1, D, D+1 in document number order.
        StartingNo := CreateInvoicesWithPostingDates(SalesHeader, SalesHeaderToPost, true);

        // [WHEN] Schedule the selected invoices as a single batch and run the actual batch posting codeunit.
        SalesBatchPostMgt.RunBatch(SalesHeaderToPost, false, 0D, false, false, false, true);
        SalesHeader[1].Get(SalesHeader[1]."Document Type", SalesHeader[1]."No.");
        JobQueueEntry.Get(SalesHeader[1]."Job Queue Entry ID");
        JobQueueEntry.TestField("Object ID to Run", Codeunit::"Sales Post Batch via Job Queue");
        for Index := 1 to ArrayLen(SalesHeader) do begin
            SalesHeader[Index].Get(SalesHeader[Index]."Document Type", SalesHeader[Index]."No.");
            SalesHeader[Index].TestField("Job Queue Entry ID", JobQueueEntry.ID);
            SalesHeader[Index].TestField("Job Queue Status", SalesHeader[Index]."Job Queue Status"::"Scheduled for Posting");
        end;
        Codeunit.Run(Codeunit::"Sales Post Batch via Job Queue", JobQueueEntry);
        UnbindSubscription(LibraryJobQueue);

        // [THEN] Posted invoice numbers follow the posting dates, with document number as tie-breaker.
        VerifyPostedInvoiceNumber(SalesHeader[2], StartingNo, WorkDate());
        VerifyPostedInvoiceNumber(SalesHeader[1], NextInvoiceNo(StartingNo), CalcDate('<1D>', WorkDate()));
        VerifyPostedInvoiceNumber(SalesHeader[3], NextInvoiceNo(NextInvoiceNo(StartingNo)), CalcDate('<1D>', WorkDate()));
    end;

    [Test]
    [Scope('OnPrem')]
    procedure DateOrderedInvoicesWithOrdinaryInvoiceInBatch()
    var
        SalesHeader: array[3] of Record "Sales Header";
        SalesHeaderToPost: Record "Sales Header";
        NoSeries: Record "No. Series";
        NoSeriesLine: Record "No. Series Line";
        CustLedgerEntry: array[3] of Record "Cust. Ledger Entry";
        SalesBatchPostMgt: Codeunit "Sales Batch Post Mgt.";
        EnvironmentInformation: Codeunit "Environment Information";
        LibraryUtility: Codeunit "Library - Utility";
        LibraryERM: Codeunit "Library - ERM";
        StartingNo: Code[20];
    begin
        // [SCENARIO] Date-ordered invoices exchange positions without moving an ordinary invoice.
        if EnvironmentInformation.GetApplicationFamily() = 'IT' then
            exit;
        Initialize();
        LibrarySales.SetPostWithJobQueue(false);
        SetShipmentOnInvoice(false);

        // [GIVEN] Two date-ordered invoices surrounding an invoice with an ordinary posting series.
        StartingNo := CreateInvoicesWithPostingDates(SalesHeader, SalesHeaderToPost, true);
        LibraryUtility.CreateNoSeries(NoSeries, true, false, false);
        LibraryUtility.CreateNoSeriesLine(
            NoSeriesLine, NoSeries.Code, CopyStr(NoSeries.Code + '00001', 1, MaxStrLen(NoSeriesLine."Starting No.")),
            CopyStr(NoSeries.Code + '99999', 1, MaxStrLen(NoSeriesLine."Ending No.")));
        SalesHeader[2]."Posting No. Series" := NoSeries.Code;
        SalesHeader[2].Modify(true);
        SalesHeader[3]."Posting Date" := WorkDate();
        SalesHeader[3].Modify(true);

        // [WHEN] Post the batch.
        BindSubscription(this);
        SalesBatchPostMgt.RunBatch(SalesHeaderToPost, false, 0D, false, false, false, true);
        UnbindSubscription(this);

        // [THEN] The earlier date-ordered invoice posts first, and the ordinary invoice remains second.
        VerifyPostedInvoiceNumber(SalesHeader[3], StartingNo, WorkDate());
        VerifyPostedInvoiceNumber(SalesHeader[2], NoSeriesLine."Starting No.", WorkDate());
        VerifyPostedInvoiceNumber(SalesHeader[1], NextInvoiceNo(StartingNo), CalcDate('<1D>', WorkDate()));
        LibraryERM.FindCustomerLedgerEntry(CustLedgerEntry[3], CustLedgerEntry[3]."Document Type"::Invoice, StartingNo);
        LibraryERM.FindCustomerLedgerEntry(CustLedgerEntry[2], CustLedgerEntry[2]."Document Type"::Invoice, NoSeriesLine."Starting No.");
        LibraryERM.FindCustomerLedgerEntry(CustLedgerEntry[1], CustLedgerEntry[1]."Document Type"::Invoice, NextInvoiceNo(StartingNo));
        Assert.IsTrue(CustLedgerEntry[3]."Entry No." < CustLedgerEntry[2]."Entry No.", 'Earlier invoice must be posted before the ordinary invoice.');
        Assert.IsTrue(CustLedgerEntry[2]."Entry No." < CustLedgerEntry[1]."Entry No.", 'Ordinary invoice must retain its position in the batch.');
    end;

    [Test]
    [HandlerFunctions('BatchCompletedMessageHandler')]
    [Scope('OnPrem')]
    procedure DateOrderedInvoicesRespectFilter()
    begin
        VerifyDateOrderedInvoiceSelection(false);
    end;

    [Test]
    [HandlerFunctions('BatchCompletedMessageHandler')]
    [Scope('OnPrem')]
    procedure DateOrderedInvoicesRespectMarkedSelection()
    begin
        VerifyDateOrderedInvoiceSelection(true);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ShipmentDateOrderWithOrdinaryInvoiceSeries()
    var
        EnvironmentInformation: Codeunit "Environment Information";
    begin
        // Italy requires a date-ordered invoice posting series.
        if EnvironmentInformation.GetApplicationFamily() = 'IT' then
            exit;
        VerifyShipmentDateOrder(false, false);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ShipmentDateOrderWithOrdinaryInvoiceSeriesInBatchJobQueue()
    var
        EnvironmentInformation: Codeunit "Environment Information";
    begin
        if EnvironmentInformation.GetApplicationFamily() = 'IT' then
            exit;
        VerifyShipmentDateOrder(false, true);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure InvoiceAndShipmentDateOrder()
    begin
        VerifyShipmentDateOrder(true, false);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure InvoiceAndShipmentDateOrderInBatchJobQueue()
    begin
        VerifyShipmentDateOrder(true, true);
    end;

    local procedure VerifyShipmentDateOrder(InvoiceDateOrder: Boolean; BackgroundPosting: Boolean)
    var
        SalesHeader: array[3] of Record "Sales Header";
        SalesHeaderToPost: Record "Sales Header";
        JobQueueEntry: Record "Job Queue Entry";
        NoSeries: Codeunit "No. Series";
        SalesBatchPostMgt: Codeunit "Sales Batch Post Mgt.";
        LibraryJobQueue: Codeunit "Library - Job Queue";
        StartingInvoiceNo: Code[20];
        StartingShipmentNo: Code[20];
        Index: Integer;
    begin
        // [SCENARIO] Date-ordered shipment numbering requires chronological sales invoice posting.
        Initialize();
        SetShipmentOnInvoice(true);
        LibrarySales.SetPostWithJobQueue(BackgroundPosting);
        LibrarySales.SetPostAndPrintWithJobQueue(false);
        if BackgroundPosting then begin
            BindSubscription(LibraryJobQueue);
            LibraryJobQueue.SetDoNotSkipProcessBatchInBackground(true);
        end;

        // [GIVEN] Three invoices dated D+1, D, D+1, with isolated invoice and shipment series.
        StartingInvoiceNo := CreateInvoicesWithPostingDates(SalesHeader, SalesHeaderToPost, InvoiceDateOrder);
        StartingShipmentNo := NoSeries.PeekNextNo(SalesHeader[1]."Shipping No. Series", WorkDate());

        // [WHEN] Post the invoices in a single batch.
        BindSubscription(this);
        SalesBatchPostMgt.RunBatch(SalesHeaderToPost, false, 0D, false, false, false, true);
        UnbindSubscription(this);
        if BackgroundPosting then begin
            SalesHeader[1].Get(SalesHeader[1]."Document Type", SalesHeader[1]."No.");
            JobQueueEntry.Get(SalesHeader[1]."Job Queue Entry ID");
            JobQueueEntry.TestField("Object ID to Run", Codeunit::"Sales Post Batch via Job Queue");
            for Index := 1 to ArrayLen(SalesHeader) do begin
                SalesHeader[Index].Get(SalesHeader[Index]."Document Type", SalesHeader[Index]."No.");
                SalesHeader[Index].TestField("Job Queue Entry ID", JobQueueEntry.ID);
                SalesHeader[Index].TestField("Job Queue Status", SalesHeader[Index]."Job Queue Status"::"Scheduled for Posting");
            end;
            Codeunit.Run(Codeunit::"Sales Post Batch via Job Queue", JobQueueEntry);
            UnbindSubscription(LibraryJobQueue);
        end;

        // [THEN] Both invoice and shipment numbers follow the chronological order.
        VerifyPostedInvoiceNumber(SalesHeader[2], StartingInvoiceNo, WorkDate());
        VerifyPostedInvoiceNumber(SalesHeader[1], NextInvoiceNo(StartingInvoiceNo), CalcDate('<1D>', WorkDate()));
        VerifyPostedInvoiceNumber(SalesHeader[3], NextInvoiceNo(NextInvoiceNo(StartingInvoiceNo)), CalcDate('<1D>', WorkDate()));
        VerifyPostedShipmentNumber(SalesHeader[2], StartingShipmentNo, WorkDate());
        VerifyPostedShipmentNumber(SalesHeader[1], NextInvoiceNo(StartingShipmentNo), CalcDate('<1D>', WorkDate()));
        VerifyPostedShipmentNumber(SalesHeader[3], NextInvoiceNo(NextInvoiceNo(StartingShipmentNo)), CalcDate('<1D>', WorkDate()));
    end;

    local procedure VerifyPostedShipmentNumber(SalesHeader: Record "Sales Header"; ExpectedNo: Code[20]; ExpectedPostingDate: Date)
    var
        SalesShipmentHeader: Record "Sales Shipment Header";
    begin
        SalesShipmentHeader.Get(ExpectedNo);
        SalesShipmentHeader.TestField("Sell-to Customer No.", SalesHeader."Sell-to Customer No.");
        SalesShipmentHeader.TestField("Posting Date", ExpectedPostingDate);
    end;

    local procedure SetShipmentOnInvoice(ShipmentOnInvoice: Boolean)
    var
        SalesReceivablesSetup: Record "Sales & Receivables Setup";
    begin
        SalesReceivablesSetup.Get();
        SalesReceivablesSetup."Shipment on Invoice" := ShipmentOnInvoice;
        SalesReceivablesSetup.Modify();
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Batch Processing Mgt.", 'OnBatchProcessOnBeforeShowMessage', '', false, false)]
    local procedure SuppressSuccessfulBatchMessage(CounterPosted: Integer; CounterTotal: Integer; var IsHandled: Boolean; var ErrorMessageHandler: Codeunit "Error Message Handler"; var ErrorMessageMgt: Codeunit "Error Message Management"; FullBatchProcessed: Boolean)
    begin
        // These tests may be inapplicable in some localizations, so do not declare a mandatory UI handler.
        // Leave error reporting untouched.
        if FullBatchProcessed and (CounterPosted = CounterTotal) then
            IsHandled := true;
    end;

    local procedure VerifyDateOrderedInvoiceSelection(UseMarks: Boolean)
    var
        SalesHeader: array[3] of Record "Sales Header";
        SalesHeaderToPost: Record "Sales Header";
        SalesInvoiceHeader: Record "Sales Invoice Header";
        SalesBatchPostMgt: Codeunit "Sales Batch Post Mgt.";
        StartingNo: Code[20];
    begin
        // [SCENARIO] Chronological ordering respects the batch's filter or marked selection.
        Initialize();
        LibrarySales.SetPostWithJobQueue(false);

        // [GIVEN] Three invoices; only the first and third are selected.
        StartingNo := CreateInvoicesWithPostingDates(SalesHeader, SalesHeaderToPost, true);
        SalesHeader[3]."Posting Date" := WorkDate();
        SalesHeader[3].Modify(true);
        if UseMarks then begin
            SalesHeaderToPost.Get(SalesHeader[1]."Document Type", SalesHeader[1]."No.");
            SalesHeaderToPost.Mark(true);
            SalesHeaderToPost.Get(SalesHeader[3]."Document Type", SalesHeader[3]."No.");
            SalesHeaderToPost.Mark(true);
            SalesHeaderToPost.MarkedOnly(true);
        end else
            SalesHeaderToPost.SetFilter("No.", '%1|%2', SalesHeader[1]."No.", SalesHeader[3]."No.");

        // [WHEN] Post the selected invoices as a batch.
        SalesBatchPostMgt.RunBatch(SalesHeaderToPost, false, 0D, false, false, false, true);

        // [THEN] Only the selected invoices post, with the earlier invoice first.
        VerifyPostedInvoiceNumber(SalesHeader[3], StartingNo, WorkDate());
        VerifyPostedInvoiceNumber(SalesHeader[1], NextInvoiceNo(StartingNo), CalcDate('<1D>', WorkDate()));
        Assert.IsTrue(SalesHeader[2].Get(SalesHeader[2]."Document Type", SalesHeader[2]."No."), 'Unselected invoice must remain unposted.');
        SalesInvoiceHeader.SetRange("Sell-to Customer No.", SalesHeader[2]."Sell-to Customer No.");
        Assert.RecordCount(SalesInvoiceHeader, 0);
    end;

    [Test]
    [HandlerFunctions('SimpleConfirmHandlerYes')]
    [Scope('OnPrem')]
    procedure TwoOfThreeInvoicesPostedAsBatchWhileSecondFailed()
    var
        SalesHeader: array[3] of Record "Sales Header";
        SalesHeaderCreated: Record "Sales Header";
        SalesLine: Record "Sales Line";
        SalesBatchPostMgt: Codeunit "Sales Batch Post Mgt.";
        ErrorMessages: TestPage "Error Messages";
        ErrorCount: Integer;
    begin
        // [SCENARIO] One of three invoices failed during batch posting does not stop other invoices to be posted.
        Initialize();
        LibrarySales.SetPostWithJobQueue(false);

        // [GIVEN] Invoices "X", "Y" and "Z" for Customer "C", with Amount = 0 each
        CreateThreeDocuments(
          SalesHeader, SalesHeaderCreated, SalesHeader[1]."Document Type"::Invoice, 1);
        // [GIVEN] Invoice 'Y' has "Quantity" = 0
        SalesLine.Get(SalesHeader[2]."Document Type", SalesHeader[2]."No.", 10000);
        SalesLine.Validate(Quantity, 0);
        SalesLine.Modify(true);

        // [WHEN] Post three invoices as a batch
        ErrorMessages.Trap();
        SalesBatchPostMgt.RunWithUI(SalesHeaderCreated, SalesHeaderCreated.Count, ReadyToPostInvoicesTemplateTok);

        // [THEN] Error message page for "Y" opened with one error line: 'There is nothing to post'
        repeat
            ErrorCount += 1;
            ErrorMessages.Description.AssertEquals(DocumentErrorsMgt.GetNothingToPostErrorMsg());
        until not ErrorMessages.Next();
        Assert.AreEqual(1, ErrorCount, 'Unexpected error count');

        // [THEN] 'X' and 'Z' are posted, 'Y' is not posted.
        Assert.IsFalse(SalesHeader[1].Find(), 'First invoice is not posted');
        Assert.IsTrue(SalesHeader[2].Find(), 'Second invoice is posted');
        Assert.IsFalse(SalesHeader[3].Find(), 'Third invoice is not posted');

        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerYes')]
    [Scope('OnPrem')]
    procedure ErrorMessagesPageSalesPostBatchMgtRunWithUIPostsFilteredOutRecords()
    var
        SalesHeader: array[3] of Record "Sales Header";
        SalesHeaderCreated: Record "Sales Header";
        SalesHeaderToPost: Record "Sales Header";
        SalesBatchPostMgt: Codeunit "Sales Batch Post Mgt.";
        ErrorMessages: TestPage "Error Messages";
        ErrorCount: Integer;
    begin
        // [SCENARIO] Cassie can't post selected invoices with 0 amounts and gets error message pages with wrong documents
        Initialize();
        LibrarySales.SetPostWithJobQueue(false);

        // [GIVEN] Invoices "X", "Y" and "Z" for Customer "C" with Amount = 0 each
        // [GIVEN] Cassie selects invoice "X" and "Z" invoices to post
        // [WHEN] Cassie confirms she wants to post 2 out 3 invoices
        // [THEN] "X", "Y" and "Z" are not posted and system shows message 'One or more of the documents could not be posted.'
        // [THEN] Error message page for "X" and "Y" opened
        CreateThreeDocuments(
          SalesHeader, SalesHeaderCreated, SalesHeader[1]."Document Type"::Invoice, 0);

        MarkDocumentsToPost(SalesHeaderToPost, SalesHeader, SalesHeaderCreated);

        LibraryVariableStorage.Enqueue(ReadyToPostTwoInvoicesQst);

        ErrorMessages.Trap();
        SalesBatchPostMgt.RunWithUI(SalesHeaderToPost, SalesHeaderCreated.Count, ReadyToPostInvoicesTemplateTok);

        repeat
            ErrorCount += 1;
            ErrorMessages.Description.AssertEquals(DocumentErrorsMgt.GetNothingToPostErrorMsg());
        until not ErrorMessages.Next();

        Assert.AreEqual(SalesHeaderToPost.Count, ErrorCount, 'Unexpected error count');

        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerYes,MessageHandler')]
    [Scope('OnPrem')]
    procedure SalesPostBatchMgtRunWithUIPostsFilteredOutRecords()
    var
        SalesHeader: array[3] of Record "Sales Header";
        SalesHeaderCreated: Record "Sales Header";
        SalesHeaderToPost: Record "Sales Header";
        SalesBatchPostMgt: Codeunit "Sales Batch Post Mgt.";
        LibraryJobQueue: Codeunit "Library - Job Queue";
    begin
        // [SCENARIO] Cassie can post selected only invoices in background
        Initialize();
        LibrarySales.SetPostWithJobQueue(true);
        BindSubscription(LibraryJobQueue);
        LibraryJobQueue.SetDoNotHandleCodeunitJobQueueEnqueueEvent(true);

        // [GIVEN] Invoices "X", "Y" and "Z" for Customer "C" with Amount = 100 each
        // [GIVEN] Cassie selects invoice "X" and "Y" invoices to post
        // [WHEN] Cassie confirms she wants to post 2 out 3 invoices
        // [THEN] "X" and "Y" posted and system shows message 'Batch successfully completed.'
        // [THEN] "Z" remains unposted
        CreateThreeDocuments(
          SalesHeader, SalesHeaderCreated, SalesHeader[1]."Document Type"::Invoice, LibraryRandom.RandIntInRange(10, 20));

        MarkDocumentsToPost(SalesHeaderToPost, SalesHeader, SalesHeaderCreated);

        LibraryVariableStorage.Enqueue(ReadyToPostTwoInvoicesQst);
        LibraryVariableStorage.Enqueue(BatchCompletedMsg);
        SalesBatchPostMgt.RunWithUI(SalesHeaderToPost, SalesHeaderCreated.Count, ReadyToPostInvoicesTemplateTok);
        LibraryJobQueue.FindAndRunJobQueueEntryByRecordId(SalesHeader[1].RecordId);
        LibraryJobQueue.FindAndRunJobQueueEntryByRecordId(SalesHeader[2].RecordId);

        VerifyInvoicePosted(SalesHeader[1]);
        VerifyInvoicePosted(SalesHeader[2]);
        VerifyInvoiceUnposted(SalesHeader[3]);

        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerYes')]
    [Scope('OnPrem')]
    procedure ErrorOnPostSelectedInvoice()
    var
        SalesHeader: array[3] of Record "Sales Header";
        SalesHeaderUI: Record "Sales Header";
        SalesInvoiceList: TestPage "Sales Invoice List";
        ErrorMessagesPage: TestPage "Error Messages";
    begin
        // [SCENARIO] Cassie can see posting errors after batch posting from Sales Invoice List page
        Initialize();

        // [GIVEN] Invoices "X", "Y" and "Z" for Customer "C" with Amount = 0 each
        // [GIVEN] Cassie selects invoice "Y" on Sales Invocie List page and call "Post Selected" action
        // [WHEN] Cassie confirms she wants to post 1 out 3 invoices
        // [THEN] System shows page "Error Messages" with the line 'There is nothing to post' for "Y"
        // [THEN] Invoices "X", "Y" and "Z" remain unposted
        CreateThreeDocuments(SalesHeader, SalesHeaderUI, SalesHeader[1]."Document Type"::Invoice, 0);

        SalesInvoiceList.Trap();
        PAGE.Run(PAGE::"Sales Invoice List", SalesHeaderUI);

        LibraryVariableStorage.Enqueue(ConfirmZeroQuantityPostingMsg);
        LibraryVariableStorage.Enqueue(StrSubstNo(DoYouWantToPostQst, LowerCase(Format(SalesHeader[1]."Document Type"))));
        ErrorMessagesPage.Trap();
        InvokePostSelectedInvoices(SalesInvoiceList, SalesHeader[2]);

        ErrorMessagesPage.Description.AssertEquals(DocumentErrorsMgt.GetNothingToPostErrorMsg());
        ErrorMessagesPage.Context.AssertEquals(Format(SalesHeader[2].RecordId));
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerYes')]
    [Scope('OnPrem')]
    procedure ErrorOnPostSelectedCreditMemo()
    var
        SalesHeader: array[3] of Record "Sales Header";
        SalesHeaderUI: Record "Sales Header";
        SalesCreditMemos: TestPage "Sales Credit Memos";
        ErrorMessagesPage: TestPage "Error Messages";
    begin
        // [SCENARIO] Cassie can see posting errors after batch posting from Sales Credit Memos page
        Initialize();

        // [GIVEN] Credit Memos "X", "Y" and "Z" for Customer "C" with Amount = 0 each
        // [GIVEN] Cassie selects credit memo "Y" on Sales Credit Memos page and call "Post Selected" action
        // [WHEN] Cassie confirms she wants to post 1 out 3 credit memos
        // [THEN] System shows page "Error Messages" with the line 'There is nothing to post' for "Y"
        // [THEN] Credit memos "X", "Y" and "Z" remain unposted
        CreateThreeDocuments(SalesHeader, SalesHeaderUI, SalesHeader[1]."Document Type"::"Credit Memo", 0);

        SalesCreditMemos.Trap();
        PAGE.Run(PAGE::"Sales Credit Memos", SalesHeaderUI);

        LibraryVariableStorage.Enqueue(ConfirmZeroQuantityPostingMsg);
        LibraryVariableStorage.Enqueue(StrSubstNo(DoYouWantToPostQst, LowerCase(Format(SalesHeader[1]."Document Type"))));
        ErrorMessagesPage.Trap();
        InvokePostSelectedCreditMemos(SalesCreditMemos, SalesHeader[2]);

        ErrorMessagesPage.Description.AssertEquals(DocumentErrorsMgt.GetNothingToPostErrorMsg());
        ErrorMessagesPage.Context.AssertEquals(Format(SalesHeader[2].RecordId));
    end;

    [Test]
    [HandlerFunctions('PostStrMenuHandler,ConfirmHandlerYes')]
    [Scope('OnPrem')]
    procedure ErrorOnPostSelectedOrder()
    var
        SalesHeader: array[3] of Record "Sales Header";
        SalesHeaderUI: Record "Sales Header";
        SalesOrderList: TestPage "Sales Order List";
        ErrorMessagesPage: TestPage "Error Messages";
    begin
        // [SCENARIO] Cassie can see posting errors after batch posting from Sales Order List page
        Initialize();

        // [GIVEN] Orders "X", "Y" and "Z" for Customer "C" with Amount = 0 each
        // [GIVEN] Cassie selects order "Y" on Sales Order List page and call "Post Selected" action
        // [WHEN] Cassie confirms she wants to post 1 out 3 orders
        // [THEN] System shows page "Error Messages" with the line 'There is nothing to post' for "Y"
        // [THEN] Orders "X", "Y" and "Z" remain unposted
        CreateThreeDocuments(SalesHeader, SalesHeaderUI, SalesHeader[1]."Document Type"::Order, 0);

        SalesOrderList.Trap();
        PAGE.Run(PAGE::"Sales Order List", SalesHeaderUI);

        LibraryVariableStorage.Enqueue(ConfirmZeroQuantityPostingMsg);
        LibraryVariableStorage.Enqueue(3); // Ship and Invoice menu choice
        ErrorMessagesPage.Trap();
        InvokePostSelectedOrders(SalesOrderList, SalesHeader[2]);

        ErrorMessagesPage.Description.AssertEquals(DocumentErrorsMgt.GetNothingToPostErrorMsg());
        ErrorMessagesPage.Context.AssertEquals(Format(SalesHeader[2].RecordId));
    end;

    [Test]
    [HandlerFunctions('PostStrMenuHandler')]
    [Scope('OnPrem')]
    procedure ErrorOnPostSelectedReturnOrder()
    var
        SalesHeader: array[3] of Record "Sales Header";
        SalesHeaderUI: Record "Sales Header";
        SalesReturnOrderList: TestPage "Sales Return Order List";
        ErrorMessagesPage: TestPage "Error Messages";
    begin
        // [SCENARIO] Cassie can see posting errors after batch posting from Sales Return Order List page
        Initialize();

        // [GIVEN] Return Orders "X", "Y" and "Z" for Customer "C" with Amount = 0 each
        // [GIVEN] Cassie selects return order "Y" on Sales Return Order List page and call "Post Selected" action
        // [WHEN] Cassie confirms she wants to post 1 out 3 return orders
        // [THEN] System shows page "Error Messages" with the line 'There is nothing to post' for "Y"
        // [THEN] Return orders "X", "Y" and "Z" remain unposted
        CreateThreeDocuments(SalesHeader, SalesHeaderUI, SalesHeader[1]."Document Type"::"Return Order", 0);

        SalesReturnOrderList.Trap();
        PAGE.Run(PAGE::"Sales Return Order List", SalesHeaderUI);

        LibraryVariableStorage.Enqueue(3); // Ship and Invoice menu choice
        ErrorMessagesPage.Trap();
        InvokePostSelectedReturnOrders(SalesReturnOrderList, SalesHeader[2]);

        ErrorMessagesPage.Description.AssertEquals(DocumentErrorsMgt.GetNothingToPostErrorMsg());
        ErrorMessagesPage.Context.AssertEquals(Format(SalesHeader[2].RecordId));
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ReleaseSelectedQuotes()
    var
        SalesHeader: array[3] of Record "Sales Header";
        SalesHeaderUI: Record "Sales Header";
        SalesQuotes: TestPage "Sales Quotes";
    begin
        // [SCENARIO] Cassie can release selected quote from Sales Quotes page
        Initialize();

        // [GIVEN] Quotes "X", "Y" and "Z" for Customer "C" with Amount = 100 each
        // [GIVEN] Cassie selects quote "Y" on Sales Quotes page and calls "Release" action
        // [WHEN] Cassie confirms she wants to release 1 out 3 quotes
        // [THEN] Quotes "X" and "Z" remain unreleased
        // [THEN] Quote "Y" is released
        CreateThreeDocuments(
          SalesHeader, SalesHeaderUI, SalesHeader[1]."Document Type"::Quote, LibraryRandom.RandIntInRange(10, 20));

        SalesQuotes.Trap();
        PAGE.Run(PAGE::"Sales Quotes", SalesHeaderUI);

        InvokeReleaseSelectedQuotes(SalesQuotes, SalesHeader[2]);

        VerifySaleDocumentStatus(SalesHeader[1], SalesHeader[1].Status::Open);
        VerifySaleDocumentStatus(SalesHeader[2], SalesHeader[2].Status::Released);
        VerifySaleDocumentStatus(SalesHeader[3], SalesHeader[3].Status::Open);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ReopenSelectedQuotes()
    var
        SalesHeader: array[3] of Record "Sales Header";
        SalesHeaderUI: Record "Sales Header";
        SalesQuotes: TestPage "Sales Quotes";
    begin
        // [SCENARIO] Cassie can release selected uote from Sales Quotes page
        Initialize();

        // [GIVEN] Quotes "X", "Y" and "Z" for Customer "C" with Amount = 100 each
        // [GIVEN] Quotes "X", "Y" and "Z" for Customer "C" with are all released
        // [GIVEN] Cassie selects quote "Y" on Sales Quotes page and calls "Reopen" action
        // [WHEN] Cassie confirms she wants to reopen 1 out 3 quotes
        // [THEN] Quotes "X" and "Z" remain released
        // [THEN] Quote "Y" is reopened
        CreateThreeDocuments(
          SalesHeader, SalesHeaderUI, SalesHeader[1]."Document Type"::Quote, LibraryRandom.RandIntInRange(10, 20));

        SalesQuotes.Trap();
        PAGE.Run(PAGE::"Sales Quotes", SalesHeaderUI);

        InvokeReleaseSelectedQuotes(SalesQuotes, SalesHeader[1]);
        InvokeReleaseSelectedQuotes(SalesQuotes, SalesHeader[2]);
        InvokeReleaseSelectedQuotes(SalesQuotes, SalesHeader[3]);

        InvokeReopenSelectedQuotes(SalesQuotes, SalesHeader[2]);

        VerifySaleDocumentStatus(SalesHeader[1], SalesHeader[1].Status::Released);
        VerifySaleDocumentStatus(SalesHeader[2], SalesHeader[2].Status::Open);
        VerifySaleDocumentStatus(SalesHeader[3], SalesHeader[3].Status::Released);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ReleaseSelectedOrders()
    var
        SalesHeader: array[3] of Record "Sales Header";
        SalesHeaderUI: Record "Sales Header";
        SalesOrderList: TestPage "Sales Order List";
    begin
        // [SCENARIO] Cassie can release selected order from Sales Order List page
        Initialize();

        // [GIVEN] Orders "X", "Y" and "Z" for Customer "C" with Amount = 100 each
        // [GIVEN] Cassie selects order "Y" on Sales Order List page and calls "Release" action
        // [WHEN] Cassie confirms she wants to release 1 out 3 orders
        // [THEN] Orders "X" and "Z" remain unreleased
        // [THEN] Order "Y" is released
        CreateThreeDocuments(
          SalesHeader, SalesHeaderUI, SalesHeader[1]."Document Type"::Order, LibraryRandom.RandIntInRange(10, 20));

        SalesOrderList.Trap();
        PAGE.Run(PAGE::"Sales Order List", SalesHeaderUI);

        InvokeReleaseSelectedOrders(SalesOrderList, SalesHeader[2]);

        VerifySaleDocumentStatus(SalesHeader[1], SalesHeader[1].Status::Open);
        VerifySaleDocumentStatus(SalesHeader[2], SalesHeader[2].Status::Released);
        VerifySaleDocumentStatus(SalesHeader[3], SalesHeader[3].Status::Open);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ReopenSelectedOrders()
    var
        SalesHeader: array[3] of Record "Sales Header";
        SalesHeaderUI: Record "Sales Header";
        SalesOrderList: TestPage "Sales Order List";
    begin
        // [SCENARIO] Cassie can release selected order from Sales Order List page
        Initialize();

        // [GIVEN] Orders "X", "Y" and "Z" for Customer "C" with Amount = 100 each
        // [GIVEN] Orders "X", "Y" and "Z" for Customer "C" with are all released
        // [GIVEN] Cassie selects order "Y" on Sales Order List page and calls "Reopen" action
        // [WHEN] Cassie confirms she wants to reopen 1 out 3 orders
        // [THEN] Orders "X" and "Z" remain released
        // [THEN] Order "Y" is reopened
        CreateThreeDocuments(
          SalesHeader, SalesHeaderUI, SalesHeader[1]."Document Type"::Order, LibraryRandom.RandIntInRange(10, 20));

        SalesOrderList.Trap();
        PAGE.Run(PAGE::"Sales Order List", SalesHeaderUI);

        InvokeReleaseSelectedOrders(SalesOrderList, SalesHeader[1]);
        InvokeReleaseSelectedOrders(SalesOrderList, SalesHeader[2]);
        InvokeReleaseSelectedOrders(SalesOrderList, SalesHeader[3]);

        InvokeReopenSelectedOrders(SalesOrderList, SalesHeader[2]);

        VerifySaleDocumentStatus(SalesHeader[1], SalesHeader[1].Status::Released);
        VerifySaleDocumentStatus(SalesHeader[2], SalesHeader[2].Status::Open);
        VerifySaleDocumentStatus(SalesHeader[3], SalesHeader[3].Status::Released);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ReleaseSelectedInvoices()
    var
        SalesHeader: array[3] of Record "Sales Header";
        SalesHeaderUI: Record "Sales Header";
        SalesInvoiceList: TestPage "Sales Invoice List";
    begin
        // [SCENARIO] Cassie can release selected invoice from Sales Invoice List page
        Initialize();

        // [GIVEN] Invoices "X", "Y" and "Z" for Customer "C" with Amount = 100 each
        // [GIVEN] Cassie selects invoice "Y" on Sales Order List page and calls "Release" action
        // [WHEN] Cassie confirms she wants to release 1 out 3 invoices
        // [THEN] Invoices "X" and "Z" remain unreleased
        // [THEN] Invoice "Y" is released
        CreateThreeDocuments(
          SalesHeader, SalesHeaderUI, SalesHeader[1]."Document Type"::Invoice, LibraryRandom.RandIntInRange(10, 20));

        SalesInvoiceList.Trap();
        PAGE.Run(PAGE::"Sales Invoice List", SalesHeaderUI);

        InvokeReleaseSelectedInvoices(SalesInvoiceList, SalesHeader[2]);

        VerifySaleDocumentStatus(SalesHeader[1], SalesHeader[1].Status::Open);
        VerifySaleDocumentStatus(SalesHeader[2], SalesHeader[2].Status::Released);
        VerifySaleDocumentStatus(SalesHeader[3], SalesHeader[3].Status::Open);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ReopenSelectedInvoices()
    var
        SalesHeader: array[3] of Record "Sales Header";
        SalesHeaderUI: Record "Sales Header";
        SalesInvoiceList: TestPage "Sales Invoice List";
    begin
        // [SCENARIO] Cassie can release selected invoice from Sales Invoice List page
        Initialize();

        // [GIVEN] Invoices "X", "Y" and "Z" for Customer "C" with Amount = 100 each
        // [GIVEN] Invoices "X", "Y" and "Z" for Customer "C" with are all released
        // [GIVEN] Cassie selects invoice "Y" on Sales Invoice List page and calls "Reopen" action
        // [WHEN] Cassie confirms she wants to reopen 1 out 3 invoices
        // [THEN] Invoices "X" and "Z" remain released
        // [THEN] Invoice "Y" is reopened
        CreateThreeDocuments(
          SalesHeader, SalesHeaderUI, SalesHeader[1]."Document Type"::Invoice, LibraryRandom.RandIntInRange(10, 20));

        SalesInvoiceList.Trap();
        PAGE.Run(PAGE::"Sales Invoice List", SalesHeaderUI);

        InvokeReleaseSelectedInvoices(SalesInvoiceList, SalesHeader[1]);
        InvokeReleaseSelectedInvoices(SalesInvoiceList, SalesHeader[2]);
        InvokeReleaseSelectedInvoices(SalesInvoiceList, SalesHeader[3]);

        InvokeReopenSelectedInvoices(SalesInvoiceList, SalesHeader[2]);

        VerifySaleDocumentStatus(SalesHeader[1], SalesHeader[1].Status::Released);
        VerifySaleDocumentStatus(SalesHeader[2], SalesHeader[2].Status::Open);
        VerifySaleDocumentStatus(SalesHeader[3], SalesHeader[3].Status::Released);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ReleaseSelectedCreditMemos()
    var
        SalesHeader: array[3] of Record "Sales Header";
        SalesHeaderUI: Record "Sales Header";
        SalesCreditMemos: TestPage "Sales Credit Memos";
    begin
        // [SCENARIO] Cassie can release selected credit memo from Sales Credit Memos page
        Initialize();

        // [GIVEN] Credit Memos "X", "Y" and "Z" for Customer "C" with Amount = 100 each
        // [GIVEN] Cassie selects credit memo "Y" on Sales Credit Memos page and calls "Release" action
        // [WHEN] Cassie confirms she wants to release 1 out 3 credit memos
        // [THEN] Credit Memos "X" and "Z" remain unreleased
        // [THEN] Credit Memo "Y" is released
        CreateThreeDocuments(
          SalesHeader, SalesHeaderUI, SalesHeader[1]."Document Type"::"Credit Memo", LibraryRandom.RandIntInRange(10, 20));

        SalesCreditMemos.Trap();
        PAGE.Run(PAGE::"Sales Credit Memos", SalesHeaderUI);

        InvokeReleaseSelectedCreditMemos(SalesCreditMemos, SalesHeader[2]);

        VerifySaleDocumentStatus(SalesHeader[1], SalesHeader[1].Status::Open);
        VerifySaleDocumentStatus(SalesHeader[2], SalesHeader[2].Status::Released);
        VerifySaleDocumentStatus(SalesHeader[3], SalesHeader[3].Status::Open);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ReopenSelectedCreditMemos()
    var
        SalesHeader: array[3] of Record "Sales Header";
        SalesHeaderUI: Record "Sales Header";
        SalesCreditMemos: TestPage "Sales Credit Memos";
    begin
        // [SCENARIO] Cassie can release selected credit memo from Sales Credit Memos page
        Initialize();

        // [GIVEN] Credit Memos "X", "Y" and "Z" for Customer "C" with Amount = 100 each
        // [GIVEN] Credit Memos "X", "Y" and "Z" for Customer "C" with are all released
        // [GIVEN] Cassie selects order "Y" on Credit Memos page and calls "Reopen" action
        // [WHEN] Cassie confirms she wants to reopen 1 out 3 credit memos
        // [THEN] Credit Memos "X" and "Z" remain released
        // [THEN] Credit Memo "Y" is reopened
        CreateThreeDocuments(
          SalesHeader, SalesHeaderUI, SalesHeader[1]."Document Type"::"Credit Memo", LibraryRandom.RandIntInRange(10, 20));

        SalesCreditMemos.Trap();
        PAGE.Run(PAGE::"Sales Credit Memos", SalesHeaderUI);

        InvokeReleaseSelectedCreditMemos(SalesCreditMemos, SalesHeader[1]);
        InvokeReleaseSelectedCreditMemos(SalesCreditMemos, SalesHeader[2]);
        InvokeReleaseSelectedCreditMemos(SalesCreditMemos, SalesHeader[3]);

        InvokeReopenSelectedCreditMemos(SalesCreditMemos, SalesHeader[2]);

        VerifySaleDocumentStatus(SalesHeader[1], SalesHeader[1].Status::Released);
        VerifySaleDocumentStatus(SalesHeader[2], SalesHeader[2].Status::Open);
        VerifySaleDocumentStatus(SalesHeader[3], SalesHeader[3].Status::Released);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ReleaseSelectedReturnOrders()
    var
        SalesHeader: array[3] of Record "Sales Header";
        SalesHeaderUI: Record "Sales Header";
        SalesReturnOrderList: TestPage "Sales Return Order List";
    begin
        // [SCENARIO] Cassie can release selected return order from Sales Return Order List page
        Initialize();

        // [GIVEN] Return Orders "X", "Y" and "Z" for Customer "C" with Amount = 100 each
        // [GIVEN] Cassie selects return order "Y" on Sales Return Order List page and calls "Release" action
        // [WHEN] Cassie confirms she wants to release 1 out 3 return orders
        // [THEN] Return Orders "X" and "Z" remain unreleased
        // [THEN] Return Order "Y" is released
        CreateThreeDocuments(
          SalesHeader, SalesHeaderUI, SalesHeader[1]."Document Type"::"Return Order", LibraryRandom.RandIntInRange(10, 20));

        SalesReturnOrderList.Trap();
        PAGE.Run(PAGE::"Sales Return Order List", SalesHeaderUI);

        InvokeReleaseSelectedReturnOrders(SalesReturnOrderList, SalesHeader[2]);

        VerifySaleDocumentStatus(SalesHeader[1], SalesHeader[1].Status::Open);
        VerifySaleDocumentStatus(SalesHeader[2], SalesHeader[2].Status::Released);
        VerifySaleDocumentStatus(SalesHeader[3], SalesHeader[3].Status::Open);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ReopenSelectedReturnOrders()
    var
        SalesHeader: array[3] of Record "Sales Header";
        SalesHeaderUI: Record "Sales Header";
        SalesReturnOrderList: TestPage "Sales Return Order List";
    begin
        // [SCENARIO] Cassie can release selected return order from Sales Return Order List page
        Initialize();

        // [GIVEN] Return Orders "X", "Y" and "Z" for Customer "C" with Amount = 100 each
        // [GIVEN] Return Orders "X", "Y" and "Z" for Customer "C" with are all released
        // [GIVEN] Cassie selects order "Y" on Sales Return Order List page and calls "Reopen" action
        // [WHEN] Cassie confirms she wants to reopen 1 out 3 return orders
        // [THEN] Return Orders "X" and "Z" remain released
        // [THEN] Return Order "Y" is reopened
        CreateThreeDocuments(
          SalesHeader, SalesHeaderUI, SalesHeader[1]."Document Type"::"Return Order", LibraryRandom.RandIntInRange(10, 20));

        SalesReturnOrderList.Trap();
        PAGE.Run(PAGE::"Sales Return Order List", SalesHeaderUI);

        InvokeReleaseSelectedReturnOrders(SalesReturnOrderList, SalesHeader[1]);
        InvokeReleaseSelectedReturnOrders(SalesReturnOrderList, SalesHeader[2]);
        InvokeReleaseSelectedReturnOrders(SalesReturnOrderList, SalesHeader[3]);

        InvokeReopenSelectedReturnOrders(SalesReturnOrderList, SalesHeader[2]);

        VerifySaleDocumentStatus(SalesHeader[1], SalesHeader[1].Status::Released);
        VerifySaleDocumentStatus(SalesHeader[2], SalesHeader[2].Status::Open);
        VerifySaleDocumentStatus(SalesHeader[3], SalesHeader[3].Status::Released);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ReleaseSelectedBlanketOrders()
    var
        SalesHeader: array[3] of Record "Sales Header";
        SalesHeaderUI: Record "Sales Header";
        BlanketSalesOrders: TestPage "Blanket Sales Orders";
    begin
        // [SCENARIO] Cassie can release selected blanket order from Blanket Sales Orders page
        Initialize();

        // [GIVEN] Blanket Orders "X", "Y" and "Z" for Customer "C" with Amount = 100 each
        // [GIVEN] Cassie selects blanket order "Y" on Blanket Sales Orders page and calls "Release" action
        // [WHEN] Cassie confirms she wants to release 1 out 3 blanket orders
        // [THEN] Blanket Orders "X" and "Z" remain unreleased
        // [THEN] Blanket Order "Y" is released
        CreateThreeDocuments(
          SalesHeader, SalesHeaderUI, SalesHeader[1]."Document Type"::"Blanket Order", LibraryRandom.RandIntInRange(10, 20));

        BlanketSalesOrders.Trap();
        PAGE.Run(PAGE::"Blanket Sales Orders", SalesHeaderUI);

        InvokeReleaseSelectedBlanketOrders(BlanketSalesOrders, SalesHeader[2]);

        VerifySaleDocumentStatus(SalesHeader[1], SalesHeader[1].Status::Open);
        VerifySaleDocumentStatus(SalesHeader[2], SalesHeader[2].Status::Released);
        VerifySaleDocumentStatus(SalesHeader[3], SalesHeader[3].Status::Open);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ReopenSelectedBlanketOrders()
    var
        SalesHeader: array[3] of Record "Sales Header";
        SalesHeaderUI: Record "Sales Header";
        BlanketSalesOrders: TestPage "Blanket Sales Orders";
    begin
        // [SCENARIO] Cassie can release selected blanket order from Blanket Sales Orders page
        Initialize();

        // [GIVEN] Blanket Orders "X", "Y" and "Z" for Customer "C" with Amount = 100 each
        // [GIVEN] Blanket Orders "X", "Y" and "Z" for Customer "C" with are all released
        // [GIVEN] Cassie selects blanket order "Y" on Blanket Sales Orders page and calls "Reopen" action
        // [WHEN] Cassie confirms she wants to reopen 1 out 3 blanket  orders
        // [THEN] Blanket Orders "X" and "Z" remain released
        // [THEN] Blanket Order "Y" is reopened
        CreateThreeDocuments(
          SalesHeader, SalesHeaderUI, SalesHeader[1]."Document Type"::"Blanket Order", LibraryRandom.RandIntInRange(10, 20));

        BlanketSalesOrders.Trap();
        PAGE.Run(PAGE::"Blanket Sales Orders", SalesHeaderUI);

        InvokeReleaseSelectedBlanketOrders(BlanketSalesOrders, SalesHeader[1]);
        InvokeReleaseSelectedBlanketOrders(BlanketSalesOrders, SalesHeader[2]);
        InvokeReleaseSelectedBlanketOrders(BlanketSalesOrders, SalesHeader[3]);

        InvokeReopenSelectedBlanketOrders(BlanketSalesOrders, SalesHeader[2]);

        VerifySaleDocumentStatus(SalesHeader[1], SalesHeader[1].Status::Released);
        VerifySaleDocumentStatus(SalesHeader[2], SalesHeader[2].Status::Open);
        VerifySaleDocumentStatus(SalesHeader[3], SalesHeader[3].Status::Released);
    end;

    local procedure Initialize()
    begin
        LibraryTestInitialize.OnTestInitialize(CODEUNIT::"Sales Batch Document Posting");
        LibrarySetupStorage.Restore();

        if IsInitialized then
            exit;
        LibraryTestInitialize.OnBeforeTestSuiteInitialize(CODEUNIT::"Sales Batch Document Posting");

        LibrarySales.SetReturnOrderNoSeriesInSetup();
        LibrarySetupStorage.Save(DATABASE::"Sales & Receivables Setup");
        LibraryApplicationArea.DisableApplicationAreaSetup();

        IsInitialized := true;
        LibraryTestInitialize.OnAfterTestSuiteInitialize(CODEUNIT::"Sales Batch Document Posting");
    end;

    local procedure CreateInvoicesWithPostingDates(var SalesHeader: array[3] of Record "Sales Header"; var SalesHeaderToPost: Record "Sales Header"; DateOrder: Boolean): Code[20]
    var
        NoSeries: Record "No. Series";
        NoSeriesLine: Record "No. Series Line";
        ShipmentNoSeries: Record "No. Series";
        ShipmentNoSeriesLine: Record "No. Series Line";
        LibraryUtility: Codeunit "Library - Utility";
        Index: Integer;
    begin
        LibraryUtility.CreateNoSeries(NoSeries, true, false, DateOrder);
        LibraryUtility.CreateNoSeriesLine(
            NoSeriesLine, NoSeries.Code, CopyStr(NoSeries.Code + '00001', 1, MaxStrLen(NoSeriesLine."Starting No.")),
            CopyStr(NoSeries.Code + '99999', 1, MaxStrLen(NoSeriesLine."Ending No.")));
        // Isolate shipment numbering as well as invoice numbering, even when the localization enables shipments.
        LibraryUtility.CreateNoSeries(ShipmentNoSeries, true, false, true);
        LibraryUtility.CreateNoSeriesLine(
            ShipmentNoSeriesLine, ShipmentNoSeries.Code, CopyStr(ShipmentNoSeries.Code + '00001', 1, MaxStrLen(ShipmentNoSeriesLine."Starting No.")),
            CopyStr(ShipmentNoSeries.Code + '99999', 1, MaxStrLen(ShipmentNoSeriesLine."Ending No.")));
        CreateThreeDocuments(SalesHeader, SalesHeaderToPost, SalesHeader[1]."Document Type"::Invoice, 1);

        SalesHeaderToPost.SetCurrentKey("Document Type", "No.");
        SalesHeaderToPost.FindSet(true);
        repeat
            Index += 1;
            SalesHeaderToPost."Posting No. Series" := NoSeries.Code;
            SalesHeaderToPost."Shipping No. Series" := ShipmentNoSeries.Code;
            if Index = 2 then
                SalesHeaderToPost."Posting Date" := WorkDate()
            else
                SalesHeaderToPost."Posting Date" := CalcDate('<1D>', WorkDate());
            SalesHeaderToPost.Modify(true);
            SalesHeader[Index] := SalesHeaderToPost;
        until SalesHeaderToPost.Next() = 0;
        exit(NoSeriesLine."Starting No.");
    end;

    local procedure NextInvoiceNo(InvoiceNo: Code[20]): Code[20]
    begin
        exit(CopyStr(IncStr(InvoiceNo), 1, MaxStrLen(InvoiceNo)));
    end;

    local procedure VerifyPostedInvoiceNumber(var SalesHeader: Record "Sales Header"; ExpectedNo: Code[20]; ExpectedPostingDate: Date)
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
    begin
        VerifyInvoicePosted(SalesHeader);
        SalesInvoiceHeader.Get(ExpectedNo);
        SalesInvoiceHeader.TestField("Sell-to Customer No.", SalesHeader."Sell-to Customer No.");
        SalesInvoiceHeader.TestField("Posting Date", ExpectedPostingDate);
    end;

    local procedure CreateThreeDocuments(var SalesHeader: array[3] of Record "Sales Header"; var SalesHeaderUI: Record "Sales Header"; DocumentType: Enum "Sales Document Type"; Quantity: Decimal)
    var
        SalesLine: Record "Sales Line";
        Index: Integer;
    begin
        for Index := 1 to ArrayLen(SalesHeader) do begin
            LibrarySales.CreateSalesDocumentWithItem(
              SalesHeader[Index], SalesLine, DocumentType, LibrarySales.CreateCustomerNo(), '', Quantity, '', 0D);
            SalesHeader[Index].CalcFields("Amount Including VAT");
        end;

        SalesHeaderUI.SetFilter("No.", '%1|%2|%3', SalesHeader[1]."No.", SalesHeader[2]."No.", SalesHeader[3]."No.");
        SalesHeaderUI.SetRange("Document Type", DocumentType);
    end;

    local procedure InvokePostSelectedInvoices(var SalesInvoiceList: TestPage "Sales Invoice List"; SalesHeaderToPost: Record "Sales Header")
    begin
        SalesInvoiceList.GotoRecord(SalesHeaderToPost);
        SalesInvoiceList.Post.Invoke();
    end;

    local procedure InvokePostSelectedCreditMemos(var SalesCreditMemos: TestPage "Sales Credit Memos"; SalesHeaderToPost: Record "Sales Header")
    begin
        SalesCreditMemos.GotoRecord(SalesHeaderToPost);
        SalesCreditMemos.Post.Invoke();
    end;

    local procedure InvokePostSelectedOrders(var SalesOrderList: TestPage "Sales Order List"; SalesHeaderToPost: Record "Sales Header")
    begin
        SalesOrderList.GotoRecord(SalesHeaderToPost);
        SalesOrderList.Post.Invoke();
    end;

    local procedure InvokeReleaseSelectedQuotes(var SalesQuotes: TestPage "Sales Quotes"; SalesHeaderToRelease: Record "Sales Header")
    begin
        SalesQuotes.GotoRecord(SalesHeaderToRelease);
        SalesQuotes.Release.Invoke();
    end;

    local procedure InvokeReopenSelectedQuotes(var SalesQuotes: TestPage "Sales Quotes"; SalesHeaderToReopen: Record "Sales Header")
    begin
        SalesQuotes.GotoRecord(SalesHeaderToReopen);
        SalesQuotes.Reopen.Invoke();
    end;

    local procedure InvokeReleaseSelectedOrders(var SalesOrderList: TestPage "Sales Order List"; SalesHeaderToRelease: Record "Sales Header")
    begin
        SalesOrderList.GotoRecord(SalesHeaderToRelease);
        SalesOrderList.Release.Invoke();
    end;

    local procedure InvokeReopenSelectedOrders(var SalesOrderList: TestPage "Sales Order List"; SalesHeaderToReopen: Record "Sales Header")
    begin
        SalesOrderList.GotoRecord(SalesHeaderToReopen);
        SalesOrderList.Reopen.Invoke();
    end;

    local procedure InvokeReleaseSelectedInvoices(var SalesInvoiceList: TestPage "Sales Invoice List"; SalesHeaderToRelease: Record "Sales Header")
    begin
        SalesInvoiceList.GotoRecord(SalesHeaderToRelease);
        SalesInvoiceList."Re&lease".Invoke();
    end;

    local procedure InvokeReopenSelectedInvoices(var SalesInvoiceList: TestPage "Sales Invoice List"; SalesHeaderToReopen: Record "Sales Header")
    begin
        SalesInvoiceList.GotoRecord(SalesHeaderToReopen);
        SalesInvoiceList."Re&open".Invoke();
    end;

    local procedure InvokeReleaseSelectedCreditMemos(var SalesCreditMemos: TestPage "Sales Credit Memos"; SalesHeaderToRelease: Record "Sales Header")
    begin
        SalesCreditMemos.GotoRecord(SalesHeaderToRelease);
        SalesCreditMemos."Re&lease".Invoke();
    end;

    local procedure InvokeReopenSelectedCreditMemos(var SalesCreditMemos: TestPage "Sales Credit Memos"; SalesHeaderToReopen: Record "Sales Header")
    begin
        SalesCreditMemos.GotoRecord(SalesHeaderToReopen);
        SalesCreditMemos."Re&open".Invoke();
    end;

    local procedure InvokePostSelectedReturnOrders(var SalesReturnOrderList: TestPage "Sales Return Order List"; SalesHeaderToPost: Record "Sales Header")
    begin
        SalesReturnOrderList.GotoRecord(SalesHeaderToPost);
        SalesReturnOrderList.Post.Invoke();
    end;

    local procedure InvokeReleaseSelectedReturnOrders(var SalesReturnOrderList: TestPage "Sales Return Order List"; SalesHeaderToRelease: Record "Sales Header")
    begin
        SalesReturnOrderList.GotoRecord(SalesHeaderToRelease);
        SalesReturnOrderList.Release.Invoke();
    end;

    local procedure InvokeReopenSelectedReturnOrders(var SalesReturnOrderList: TestPage "Sales Return Order List"; SalesHeaderToReopen: Record "Sales Header")
    begin
        SalesReturnOrderList.GotoRecord(SalesHeaderToReopen);
        SalesReturnOrderList.Reopen.Invoke();
    end;

    local procedure InvokeReleaseSelectedBlanketOrders(var BlanketSalesOrders: TestPage "Blanket Sales Orders"; SalesHeaderToRelease: Record "Sales Header")
    begin
        BlanketSalesOrders.GotoRecord(SalesHeaderToRelease);
        BlanketSalesOrders."Re&lease".Invoke();
    end;

    local procedure InvokeReopenSelectedBlanketOrders(var BlanketSalesOrders: TestPage "Blanket Sales Orders"; SalesHeaderToReopen: Record "Sales Header")
    begin
        BlanketSalesOrders.GotoRecord(SalesHeaderToReopen);
        BlanketSalesOrders."Re&open".Invoke();
    end;

    local procedure MarkDocumentsToPost(var SalesHeaderToPost: Record "Sales Header"; var SalesHeader: array[3] of Record "Sales Header"; var SalesHeaderCreated: Record "Sales Header")
    begin
        SalesHeaderToPost.CopyFilters(SalesHeaderCreated);
        SalesHeaderToPost.Get(SalesHeader[1]."Document Type", SalesHeader[1]."No.");
        SalesHeaderToPost.Mark(true);
        SalesHeaderToPost.Get(SalesHeader[2]."Document Type", SalesHeader[2]."No.");
        SalesHeaderToPost.Mark(true);
        // to be sure the only filtered documents are posted
        SalesHeaderToPost.Get(SalesHeader[3]."Document Type", SalesHeader[3]."No.");
        SalesHeaderToPost.MarkedOnly(true);
    end;

    [ConfirmHandler]
    [Scope('OnPrem')]
    procedure ConfirmHandlerYes(Question: Text[1024]; var Reply: Boolean)
    begin
        Assert.ExpectedMessage(LibraryVariableStorage.DequeueText(), Question);
        Reply := true; // precal forces to set any value to VAR parameter
    end;

    [ConfirmHandler]
    [Scope('OnPrem')]
    procedure SimpleConfirmHandlerYes(Question: Text[1024]; var Reply: Boolean)
    begin
        Reply := true;
    end;

    [MessageHandler]
    [Scope('OnPrem')]
    procedure BatchCompletedMessageHandler(MessageText: Text[1024])
    begin
        Assert.ExpectedMessage(BatchCompletedMsg, MessageText);
    end;

    [MessageHandler]
    [Scope('OnPrem')]
    procedure MessageHandler(MessageText: Text[1024])
    begin
        Assert.ExpectedMessage(LibraryVariableStorage.DequeueText(), MessageText);
    end;

    [StrMenuHandler]
    [Scope('OnPrem')]
    procedure PostStrMenuHandler(Options: Text[1024]; var Choice: Integer; Instructions: Text[1024])
    begin
        Choice := LibraryVariableStorage.DequeueInteger();
    end;

    local procedure VerifyTwoOfThreeDocumentsUnposted(var SalesHeaderUI: Record "Sales Header"; var SalesHeader: array[3] of Record "Sales Header")
    begin
        Assert.RecordCount(SalesHeaderUI, ArrayLen(SalesHeader) - 1);
        SalesHeaderUI.FindFirst();
        SalesHeaderUI.TestField("No.", SalesHeader[1]."No.");
        SalesHeaderUI.Next();
        SalesHeaderUI.TestField("No.", SalesHeader[3]."No.");
    end;

    local procedure VerifyInvoicePosted(var SalesHeader: Record "Sales Header")
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
    begin
        SalesInvoiceHeader.SetRange("Sell-to Customer No.", SalesHeader."Sell-to Customer No.");
        Assert.RecordCount(SalesInvoiceHeader, 1);
        Assert.IsFalse(SalesHeader.Find(), '');
    end;

    local procedure VerifyInvoiceUnposted(var SalesHeader: Record "Sales Header")
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
    begin
        SalesInvoiceHeader.SetRange("Sell-to Customer No.", SalesHeader."Sell-to Customer No.");
        Assert.RecordCount(SalesInvoiceHeader, 0);
        Assert.IsTrue(SalesHeader.Find(), '');
    end;

    local procedure VerifySaleDocumentStatus(var SalesHeader: Record "Sales Header"; ExpectedStatus: Enum "Sales Document Status")
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
    begin
        SalesInvoiceHeader.SetRange("Sell-to Customer No.", SalesHeader."Sell-to Customer No.");
        Assert.RecordCount(SalesInvoiceHeader, 0);
        SalesHeader.Find();
        SalesHeader.TestField(Status, ExpectedStatus);
    end;
}

