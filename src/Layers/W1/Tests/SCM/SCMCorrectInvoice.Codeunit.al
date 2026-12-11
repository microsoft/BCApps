codeunit 137019 "SCM Correct Invoice"
{
    Subtype = Test;
    TestPermissions = Disabled;

    trigger OnRun()
    begin
        // [FEATURE] [Cancelled Document] [Invoice] [Sales]
        IsInitialized := false;
    end;

    var
        Assert: Codeunit Assert;
        LibraryTestInitialize: Codeunit "Library - Test Initialize";
        LibraryCosting: Codeunit "Library - Costing";
        LibraryERM: Codeunit "Library - ERM";
        LibraryInventory: Codeunit "Library - Inventory";
        LibraryItemTracking: Codeunit "Library - Item Tracking";
        LibraryPurchase: Codeunit "Library - Purchase";
        LibrarySales: Codeunit "Library - Sales";
        LibrarySetupStorage: Codeunit "Library - Setup Storage";
        LibrarySmallBusiness: Codeunit "Library - Small Business";
        LibraryLowerPermissions: Codeunit "Library - Lower Permissions";
        LibraryVariableStorage: Codeunit "Library - Variable Storage";
        LibraryRandom: Codeunit "Library - Random";
        LibraryUtility: Codeunit "Library - Utility";
        LibraryJob: Codeunit "Library - Job";
        LibraryWarehouse: Codeunit "Library - Warehouse";
        ItemTrackingMode: Option "Assign Lot","Verify Lot";
        IsInitialized: Boolean;
        WasConfirmShown: Boolean;
        CancelledDocExistsErr: Label 'Cancelled document exists.';
        CannotAssignNumbersAutoErr: Label 'It is not possible to assign numbers automatically. If you want the program to assign numbers automatically, please activate Default Nos.';
        CommentCountErr: Label 'Wrong Sales Line Count';
        ConfirmDialogErr: Label 'Expected confirm dialog was not shown';
        SalesOrderLineReducedErr: Label 'Sales Order Line "%1" should be reduced by credit memo quantity.';
        TrackingCodeChangedCancelCorrectErr: Label 'You cannot cancel or correct posted sales invoice %2 because the item tracking code for item %1 has changed since the item was posted.', Comment = '%1 = Item No., %2 = Posted Sales Invoice No.';
        InvoiceLinesNotCopiedErr: Label 'All posted invoice lines must be copied.';
        MissingExactCostReversingLinkErr: Label 'The credit memo must retain the exact cost reversing link.';
        ReopenedItemTrackingErr: Label 'Only the item tracking included in the credit memo must be reopened on the order line. Reopened: %1', Comment = '%1 = reopened serial or lot numbers with quantities';
        OrderLineTrackingErr: Label 'Unexpected %1 on the order line. Order line tracking: %2', Comment = '%1 = field caption, %2 = tracking specifications and reservation entries of the order line';
        SharedShipmentEntryErr: Label 'Both invoices must be posted against the same shipment item ledger entry.';
        HandledTrackingStateTok: Label 'Handled entry %1 lot %2: quantity %3, handled %4, invoiced %5; ', Locked = true;
        OpenTrackingStateTok: Label 'Open lot %1: quantity %2; ', Locked = true;

    [Test]
    procedure CancelPostedSalesInvoiceIsBlockedAfterTrackingCodeChange()
    var
        Customer: Record Customer;
        Item: Record Item;
        ItemTrackingCode: Record "Item Tracking Code";
        SalesInvoiceHeader: Record "Sales Invoice Header";
        CorrectPostedSalesInvoice: Codeunit "Correct Posted Sales Invoice";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 435436] A posted sales invoice cannot be cancelled automatically after a later tracking-code change.
        Initialize();

        // [GIVEN] Posted sales invoice "SI" for untracked item "I".
        CreateAndPostSalesInvForNewItemAndCust(Item, Customer, 1, 1, SalesInvoiceHeader);

        // [GIVEN] Item "I" is later changed to lot tracking.
        LibraryItemTracking.CreateItemTrackingCode(ItemTrackingCode, false, true);
        Item.Get(Item."No.");
        Item."Item Tracking Code" := ItemTrackingCode.Code;
        Item.Modify();
        CreateItemTrackingCodeChangeLog(Item."No.", CurrentDateTime() + 1000, '', ItemTrackingCode.Code);

        // [WHEN] Posted sales invoice "SI" is cancelled.
        asserterror CorrectPostedSalesInvoice.CancelPostedInvoice(SalesInvoiceHeader);

        // [THEN] Automatic cancellation is blocked and directs the user to a manual corrective credit memo.
        Assert.ExpectedError(
            StrSubstNo(TrackingCodeChangedCancelCorrectErr, Item."No.", SalesInvoiceHeader."No."));
        Assert.ExpectedErrorCode('Dialog');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure TestCorrectInvoiceCostReversing()
    var
        Cust: Record Customer;
        Item: Record Item;
        SalesInvoiceHeader: Record "Sales Invoice Header";
        GLEntry: Record "G/L Entry";
        Vend: Record Vendor;
        SalesHeaderCorrection: Record "Sales Header";
        LastItemLedgEntry: Record "Item Ledger Entry";
        CorrectPostedSalesInvoice: Codeunit "Correct Posted Sales Invoice";
        LibraryPurch: Codeunit "Library - Purchase";
    begin
        Initialize();

        if GLEntry.FindLast() then;

        CreateAndPostSalesInvForNewItemAndCust(Item, Cust, 1, 1, SalesInvoiceHeader);
        CheckSomethingIsPosted(Item, Cust);

        LastItemLedgEntry.FindLast();
        Assert.AreEqual(-1, LastItemLedgEntry."Shipped Qty. Not Returned", '');

        // EXERCISE
        TurnOffExactCostReversing();
        CorrectPostedSalesInvoice.CancelPostedInvoiceCreateNewInvoice(SalesInvoiceHeader, SalesHeaderCorrection);

        // VERIFY: The correction must use Exact Cost reversing
        LastItemLedgEntry.Find();
        Assert.AreEqual(
          0, LastItemLedgEntry."Shipped Qty. Not Returned",
          'The quantity on the shipment item ledger should appear as returned');

        CheckEverythingIsReverted(Item, Cust, GLEntry);

        // VERIFY: Check exact reversing work even when new costs are introduced
        LibraryPurch.CreateVendor(Vend);
        CreateAndPostPurchInvForItem(Vend, Item, 1, 1);

        CheckEverythingIsReverted(Item, Cust, GLEntry);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure TestCorrectInvoiceGLAccount()
    var
        SalesHeader: Record "Sales Header";
        Cust: Record Customer;
        Item: Record Item;
        SalesLine: Record "Sales Line";
        SalesInvoiceHeader: Record "Sales Invoice Header";
        SalesHeaderTmp: Record "Sales Header";
        GLEntry: Record "G/L Entry";
        CorrectPostedSalesInvoice: Codeunit "Correct Posted Sales Invoice";
        LibrarySales: Codeunit "Library - Sales";
    begin
        Initialize();

        CreateSalesInvForNewItemAndCust(Item, Cust, 1, 1, SalesHeader, SalesLine);

        LibrarySales.CreateSalesLine(
          SalesLine, SalesHeader, SalesLine.Type::"G/L Account", LibraryERM.CreateGLAccountWithSalesSetup(), 1);
        SalesLine.Validate("Unit Price", 1);
        SalesLine.Modify(true);

        LibrarySales.CreateSalesLine(
          SalesLine, SalesHeader, SalesLine.Type::"G/L Account", LibraryERM.CreateGLAccountWithSalesSetup(), 1);
        SalesLine.Validate(Type, SalesLine.Type::" ");
        SalesLine.Validate(Description, 'Blank line');
        SalesLine.Modify(true);

        SalesInvoiceHeader.Get(LibrarySales.PostSalesDocument(SalesHeader, true, true));

        GLEntry.FindLast();

        CorrectPostedSalesInvoice.CancelPostedInvoiceCreateNewInvoice(SalesInvoiceHeader, SalesHeaderTmp);

        CheckEverythingIsReverted(Item, Cust, GLEntry);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure TestPostingDateInvtBlocked()
    var
        Cust: Record Customer;
        Vend: Record Vendor;
        Item: Record Item;
        SalesInvoiceHeader: Record "Sales Invoice Header";
        SalesHeaderTmp: Record "Sales Header";
        InvtPeriod: Record "Inventory Period";
        GLEntry: Record "G/L Entry";
        CorrectPostedSalesInvoice: Codeunit "Correct Posted Sales Invoice";
        LibrarySales: Codeunit "Library - Sales";
        LibraryPurch: Codeunit "Library - Purchase";
    begin
        Initialize();

        CreateItemWithPrice(Item, 0);

        LibraryPurch.CreateVendor(Vend);
        CreateAndPostPurchInvForItem(Vend, Item, 1, 1);

        LibrarySales.CreateCustomer(Cust);
        SellItem(Cust, Item, 1, SalesInvoiceHeader);

        LibraryCosting.AdjustCostItemEntries('', '');

        InvtPeriod.Init();
        InvtPeriod."Ending Date" := CalcDate('<+1D>', WorkDate());
        InvtPeriod.Closed := true;
        InvtPeriod.Insert();
        Commit();

        GLEntry.FindLast();

        // EXERCISE
        asserterror CorrectPostedSalesInvoice.CancelPostedInvoiceCreateNewInvoice(SalesInvoiceHeader, SalesHeaderTmp);
        InvtPeriod.Delete();
        Commit();

        CheckNothingIsCreated(Cust, GLEntry);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure TestGetShptInvoiceFromOrder()
    var
        SalesHeader: Record "Sales Header";
        Cust: Record Customer;
        Item: Record Item;
        SalesLine: Record "Sales Line";
        SalesShptLine: Record "Sales Shipment Line";
        SalesInvoiceHeader: Record "Sales Invoice Header";
        SalesHeaderTmp: Record "Sales Header";
        GLEntry: Record "G/L Entry";
        CorrectPostedSalesInvoice: Codeunit "Correct Posted Sales Invoice";
        SalesGetShpt: Codeunit "Sales-Get Shipment";
    begin
        Initialize();

        CreateItemWithPrice(Item, 1);
        LibrarySales.CreateCustomer(Cust);

        // It should not be possible to cancel a get shipment invoice that is associated to an order
        CreateSalesOrderForItem(Cust, Item, 1, SalesHeader, SalesLine);
        LibrarySales.PostSalesDocument(SalesHeader, true, false);

        SalesShptLine.SetRange("Order No.", SalesLine."Document No.");
        SalesShptLine.SetRange("Order Line No.", SalesLine."Line No.");
        SalesShptLine.FindFirst();

        Clear(SalesHeader);
        LibrarySales.CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::Invoice, Cust."No.");
        SalesGetShpt.SetSalesHeader(SalesHeader);
        SalesGetShpt.CreateInvLines(SalesShptLine);
        SalesInvoiceHeader.Get(LibrarySales.PostSalesDocument(SalesHeader, true, true));
        Commit();

        GLEntry.FindLast();

        // EXERCISE (TFS ID: 306797)
        CorrectPostedSalesInvoice.CancelPostedInvoiceCreateNewInvoice(SalesInvoiceHeader, SalesHeaderTmp);

        CheckEverythingIsReverted(Item, Cust, GLEntry);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure TestItemTracking()
    var
        GLEntry: Record "G/L Entry";
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        Customer: Record Customer;
        Item: Record Item;
        SalesInvoiceHeader: Record "Sales Invoice Header";
        SalesHeaderCorrection: Record "Sales Header";
        ReservEntry: Record "Reservation Entry";
        CorrectPostedSalesInvoice: Codeunit "Correct Posted Sales Invoice";
        InvoiceNo: Code[20];
    begin
        Initialize();

        CreateItemWithPrice(Item, 0);

        LibraryPurchase.CreatePurchaseDocumentWithItem(
          PurchaseHeader, PurchaseLine, PurchaseHeader."Document Type"::Invoice, LibraryPurchase.CreateVendorNo(), Item."No.", 1, '', 0D);
        LibraryItemTracking.CreatePurchOrderItemTracking(ReservEntry, PurchaseLine, '', 'LOT1', 1);
        LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, true);
        GLEntry.FindLast();

        LibrarySales.CreateSalesDocumentWithItem(
          SalesHeader, SalesLine, SalesHeader."Document Type"::Invoice, LibrarySales.CreateCustomerNo(), Item."No.", 1, '', 0D);
        LibraryItemTracking.CreateSalesOrderItemTracking(ReservEntry, SalesLine, '', 'LOT1', 1);
        InvoiceNo := LibrarySales.PostSalesDocument(SalesHeader, true, true);

        SalesInvoiceHeader.Get(InvoiceNo);
        CorrectPostedSalesInvoice.CancelPostedInvoiceCreateNewInvoice(SalesInvoiceHeader, SalesHeaderCorrection);

        // VERIFY
        Customer.Get(SalesInvoiceHeader."Sell-to Customer No.");
        CheckEverythingIsReverted(Item, Customer, GLEntry);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure TestJobNo()
    var
        SalesHeader: Record "Sales Header";
        Cust: Record Customer;
        Item: Record Item;
        SalesLine: Record "Sales Line";
        SalesInvoiceHeader: Record "Sales Invoice Header";
        Job: Record Job;
        GLEntry: Record "G/L Entry";
        SalesHeaderCorrection: Record "Sales Header";
        CorrectPostedSalesInvoice: Codeunit "Correct Posted Sales Invoice";
    begin
        Initialize();

        CreateSalesInvForNewItemAndCust(Item, Cust, 1, 1, SalesHeader, SalesLine);

        LibraryJob.CreateJob(Job);
        SalesLine.Validate("Job No.", Job."No.");
        SalesLine.Modify(true);
        SalesInvoiceHeader.Get(LibrarySales.PostSalesDocument(SalesHeader, true, true));

        // CHECK IT NOT BE POSSIBLE TO REVERT A JOBS RELATED INVOICE
        GLEntry.FindLast();
        CorrectPostedSalesInvoice.CancelPostedInvoiceCreateNewInvoice(SalesInvoiceHeader, SalesHeaderCorrection);

        // VERIFY
        CheckEverythingIsReverted(Item, Cust, GLEntry);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure CancelInvoiceAfterApplyUnapplyToCreditMemo()
    var
        Item: Record Item;
        Cust: Record Customer;
        SalesInvHeader: Record "Sales Invoice Header";
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        NewSalesCrMemoHeader: Record "Sales Cr.Memo Header";
        CancelledDocument: Record "Cancelled Document";
        CorrectPostedSalesInvoice: Codeunit "Correct Posted Sales Invoice";
    begin
        // [SCENARIO 168492] Corrective Credit Memo is generated when there are other credit memos applied and unapplied to invoice before cancellation

        Initialize();
        // [GIVEN] Posted Invoice "A"
        CreateAndPostSalesInvForNewItemAndCust(Item, Cust, 1, 1, SalesInvHeader);

        // [GIVEN] Unapplied Credit Memo "B"
        PostApplyUnapplyCreditMemoToInvoice(SalesInvHeader);
        SalesCrMemoHeader.SetRange("Bill-to Customer No.", SalesInvHeader."Bill-to Customer No.");
        SalesCrMemoHeader.FindLast();
        Commit();

        // [WHEN] Cancel Posted Invoice "A"
        CorrectPostedSalesInvoice.CancelPostedInvoice(SalesInvHeader);

        // [THEN] Corrective Credit Memo "C" is generated
        NewSalesCrMemoHeader.SetRange("Bill-to Customer No.", SalesInvHeader."Bill-to Customer No.");
        NewSalesCrMemoHeader.FindLast();

        // [THEN] Cancelled Document is generated (Invoice = "A", "Credit Memo" = "C")
        CancelledDocument.Get(DATABASE::"Sales Invoice Header", SalesInvHeader."No.");
        CancelledDocument.TestField("Cancelled By Doc. No.", NewSalesCrMemoHeader."No.");

        // [THEN] No Cancelled Document with "Credit Memo" = "B"
        Assert.IsFalse(
          CancelledDocument.FindSalesCorrectiveCrMemo(SalesCrMemoHeader."No."), CancelledDocExistsErr);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure NoInvoiceRoundingWhenCorrectInvoice()
    var
        Item: Record Item;
        Cust: Record Customer;
        SalesHeader: Record "Sales Header";
        SalesInvHeader: Record "Sales Invoice Header";
        CorrectPostedSalesInvoice: Codeunit "Correct Posted Sales Invoice";
        ExpectedAmount: Decimal;
    begin
        // [FEATURE] [Invoice Rounding]
        // [SCENARIO 169199] No invoice rounding is assigned to new Invoice when correct original invoice

        Initialize();
        // [GIVEN] "Invoice Rounding Precision" is 1.00 in "General Ledger Setup" and On in Sales & Receivables Setup
        SetInvoiceRounding();

        // [GIVEN] Posted Invoice "A" with total amount = 100 (Amount Including VAT is 99.98, Invoice Rounding Line is 0.02)
        CreateAndPostSalesInvForNewItemAndCust(Item, Cust, 99.98, 1, SalesInvHeader);
        LibrarySmallBusiness.UpdateInvRoundingAccountWithSalesSetup(
          SalesInvHeader."Customer Posting Group", SalesInvHeader."Gen. Bus. Posting Group");
        ExpectedAmount := GetAmountInclVATOfSalesInvLine(SalesInvHeader);
        LibraryLowerPermissions.SetSalesDocsPost();
        Commit();

        // [WHEN] Correct Posted Invoice "A" with new Invoice "B"
        CorrectPostedSalesInvoice.CancelPostedInvoiceCreateNewInvoice(SalesInvHeader, SalesHeader);

        // [THEN] "Amount Including VAT" of Invoice "B" is 99.98
        SalesHeader.CalcFields("Amount Including VAT");
        SalesHeader.TestField("Amount Including VAT", ExpectedAmount);

        // [THEN] Invoice Rounding Line does not exist in Invoice "B"
        VerifyInvRndLineDoesNotExistInSalesHeader(SalesHeader);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure CorrectiveCrMemoIsRoundedWhenCancelInvoice()
    var
        Item: Record Item;
        Cust: Record Customer;
        SalesInvHeader: Record "Sales Invoice Header";
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        CorrectPostedSalesInvoice: Codeunit "Correct Posted Sales Invoice";
    begin
        // [FEATURE] [Invoice Rounding]
        // [SCENARIO 169199] Corrective Credit Memo is rounded according to "Inv. Rounding Precision" when cancel Invoice

        Initialize();
        // [GIVEN] "Invoice Rounding Precision" is 1.00 in "General Ledger Setup" and On in Sales & Receivables Setup
        SetInvoiceRounding();

        // [GIVEN] Posted Invoice "A" with total amount = 100 (Amount Including VAT is 99.98, Invoice Rounding Line is 0.02)
        CreateAndPostSalesInvForNewItemAndCust(Item, Cust, 99.98, 1, SalesInvHeader);
        LibrarySmallBusiness.UpdateInvRoundingAccountWithSalesSetup(
          SalesInvHeader."Customer Posting Group", SalesInvHeader."Gen. Bus. Posting Group");
        SalesInvHeader.CalcFields("Amount Including VAT");
        LibraryLowerPermissions.SetSalesDocsPost();
        Commit();

        // [WHEN] Cancel Posted Invoice "A" with Corrective Credit Memo "B"
        CorrectPostedSalesInvoice.CancelPostedInvoice(SalesInvHeader);

        // [THEN] "Amount Including VAT" of Credit Memo "B" is 100
        LibrarySmallBusiness.FindSalesCorrectiveCrMemo(SalesCrMemoHeader, SalesInvHeader);
        SalesCrMemoHeader.CalcFields("Amount Including VAT");
        SalesCrMemoHeader.TestField("Amount Including VAT", SalesInvHeader."Amount Including VAT");

        // [THEN] Invoice Rounding Line exists in Invoice "B"
        VerifyInvRndLineExistsInSalesCrMemoHeader(SalesCrMemoHeader);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure PossibleToCorrectInvoiceWithManuallyInsertedInvRndAccount()
    var
        Item: Record Item;
        Cust: Record Customer;
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        SalesInvHeader: Record "Sales Invoice Header";
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        CorrectPostedSalesInvoice: Codeunit "Correct Posted Sales Invoice";
        InvRndAccountNo: Code[20];
        OldInvRndAccountNo: Code[20];
    begin
        // [FEATURE] [Invoice Rounding]
        // [SCENARIO 169199] It is possible to correct Invoice with manually inserted "Invoice Rounding Account"

        Initialize();

        // [GIVEN] No automtic invoice rounding, and an invoice with a manually added invoice rounding account
        LibrarySales.SetInvoiceRounding(false);
        LibrarySales.CreateCustomer(Cust);
        CreateSalesInvForNewItemAndCust(Item, Cust, 1, 1, SalesHeader, SalesLine);
        InvRndAccountNo := LibraryERM.CreateGLAccountWithSalesSetup();
        OldInvRndAccountNo :=
          UpdateInvRndAccountInCustPostingGroup(SalesHeader."Customer Posting Group", InvRndAccountNo);
        LibrarySales.CreateSalesLine(SalesLine, SalesHeader, SalesLine.Type::"G/L Account", InvRndAccountNo, 1);
        SalesLine.Validate("Unit Price", 1);
        SalesLine.Modify(true);
        SalesInvHeader.Get(LibrarySales.PostSalesDocument(SalesHeader, true, true));

        // [WHEN] Cancel Posted Invoice
        LibraryLowerPermissions.SetSalesDocsPost();
        CorrectPostedSalesInvoice.CancelPostedInvoice(SalesInvHeader);

        // [THEN] Credit memo of cancelled invoice has same Amount Including VAT
        LibrarySmallBusiness.FindSalesCorrectiveCrMemo(SalesCrMemoHeader, SalesInvHeader);
        SalesCrMemoHeader.CalcFields("Amount Including VAT");
        SalesInvHeader.CalcFields("Amount Including VAT");
        SalesCrMemoHeader.TestField("Amount Including VAT", SalesInvHeader."Amount Including VAT");

        // [THEN] Invoice Rounding Line exists in Credit Memo
        VerifyInvRndLineExistsInSalesCrMemoHeader(SalesCrMemoHeader);

        // Tear down
        UpdateInvRndAccountInCustPostingGroup(SalesHeader."Customer Posting Group", OldInvRndAccountNo);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure UI_ShowCorrectiveCrMemoFromPostedSalesInvoicePage()
    var
        Item: Record Item;
        Cust: Record Customer;
        SalesInvHeader: Record "Sales Invoice Header";
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        CorrectPostedSalesInvoice: Codeunit "Correct Posted Sales Invoice";
        PostedSalesInvoice: TestPage "Posted Sales Invoice";
        PostedSalesCreditMemo: TestPage "Posted Sales Credit Memo";
    begin
        // [FEATURE] [UI]
        // [SCENARIO 170460] Action "Show Canceled/Corrective Credit Memo" on page "Posted Sales Invoice" open Corrective Credit Memo when called from canceled Sales Invoice

        Initialize();
        // [GIVEN] Posted Invoice "A"
        CreateAndPostSalesInvForNewItemAndCust(Item, Cust, 1, 1, SalesInvHeader);

        // [GIVEN] Canceled Posted Invoice "A" with corrective Credit Memo "B"
        CorrectPostedSalesInvoice.CancelPostedInvoice(SalesInvHeader);
        LibrarySmallBusiness.FindSalesCorrectiveCrMemo(SalesCrMemoHeader, SalesInvHeader);

        // [GIVEN] Opened page "Posted Sales Invoice" with Invoice "A"
        PostedSalesCreditMemo.Trap();
        PostedSalesInvoice.OpenView();
        PostedSalesInvoice.FILTER.SetFilter("No.", SalesInvHeader."No.");

        // [WHEN] Run action "Show Canceled/Corrective Credit Memo"
        PostedSalesInvoice.ShowCreditMemo.Invoke();

        // [THEN] "Posted Sales Credit Memo" page with Credit Memo "B" is opened
        PostedSalesCreditMemo."No.".AssertEquals(SalesCrMemoHeader."No.");
    end;

    [Test]
    [Scope('OnPrem')]
    procedure UI_ShowCorrectiveCrMemoFromPostedSalesInvoicesPage()
    var
        Item: Record Item;
        Cust: Record Customer;
        SalesInvHeader: Record "Sales Invoice Header";
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        CorrectPostedSalesInvoice: Codeunit "Correct Posted Sales Invoice";
        PostedSalesInvoices: TestPage "Posted Sales Invoices";
        PostedSalesCreditMemo: TestPage "Posted Sales Credit Memo";
    begin
        // [FEATURE] [UI]
        // [SCENARIO 170460] Action "Show Canceled/Corrective Credit Memo" on page "Posted Sales Invoices" open Corrective Credit Memo when called from canceled Sales Invoice

        Initialize();
        // [GIVEN] Posted Invoice "A"
        CreateAndPostSalesInvForNewItemAndCust(Item, Cust, 1, 1, SalesInvHeader);

        // [GIVEN] Canceled Posted Invoice "A" with corrective Credit Memo "B"
        CorrectPostedSalesInvoice.CancelPostedInvoice(SalesInvHeader);
        LibrarySmallBusiness.FindSalesCorrectiveCrMemo(SalesCrMemoHeader, SalesInvHeader);

        // [GIVEN] Opened page "Posted Sales Invoices" with Invoice "A"
        PostedSalesCreditMemo.Trap();
        PostedSalesInvoices.OpenView();
        PostedSalesInvoices.FILTER.SetFilter("No.", SalesInvHeader."No.");

        // [WHEN] Run action "Show Canceled/Corrective Credit Memo"
        PostedSalesInvoices.ShowCreditMemo.Invoke();

        // [THEN] "Posted Sales Credit Memo" page with Credit Memo "B" is opened
        PostedSalesCreditMemo."No.".AssertEquals(SalesCrMemoHeader."No.");
    end;

    [Test]
    [Scope('OnPrem')]
    procedure UI_ShowCanceledInvoiceFromPostedSalesCrMemoPage()
    var
        Item: Record Item;
        Cust: Record Customer;
        SalesInvHeader: Record "Sales Invoice Header";
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        CorrectPostedSalesInvoice: Codeunit "Correct Posted Sales Invoice";
        PostedSalesInvoice: TestPage "Posted Sales Invoice";
        PostedSalesCreditMemo: TestPage "Posted Sales Credit Memo";
    begin
        // [FEATURE] [UI]
        // [SCENARIO 170460] Action "Show Canceled/Corrective Invoice" on page "Posted Sales Credit Credit Memo" open canceled Invoice when called from corrective Credit Memo

        Initialize();
        // [GIVEN] Posted Invoice "A"
        CreateAndPostSalesInvForNewItemAndCust(Item, Cust, 1, 1, SalesInvHeader);

        // [GIVEN] Canceled Posted Invoice "A" with corrective Credit Memo "B"
        CorrectPostedSalesInvoice.CancelPostedInvoice(SalesInvHeader);
        LibrarySmallBusiness.FindSalesCorrectiveCrMemo(SalesCrMemoHeader, SalesInvHeader);

        // [GIVEN] Opened page "Posted Sales Credit Memo" with Credit Memo "B"
        PostedSalesInvoice.Trap();
        PostedSalesCreditMemo.OpenView();
        PostedSalesCreditMemo.FILTER.SetFilter("No.", SalesCrMemoHeader."No.");

        // [WHEN] Run action "Show Canceled/Corrective Invoice"
        PostedSalesCreditMemo.ShowInvoice.Invoke();

        // [THEN] "Posted Sales Invoice" page with Invoice "A" is opened
        PostedSalesInvoice."No.".AssertEquals(SalesInvHeader."No.");
    end;

    [Test]
    [Scope('OnPrem')]
    procedure UI_ShowCanceledInvoiceFromPostedSalesCrMemosPage()
    var
        Item: Record Item;
        Cust: Record Customer;
        SalesInvHeader: Record "Sales Invoice Header";
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        CorrectPostedSalesInvoice: Codeunit "Correct Posted Sales Invoice";
        PostedSalesInvoice: TestPage "Posted Sales Invoice";
        PostedSalesCreditMemos: TestPage "Posted Sales Credit Memos";
    begin
        // [FEATURE] [UI]
        // [SCENARIO 170460] Action "Show Canceled/Corrective Invoice" on page "Posted Sales Credit Memos" open canceled Invoice when called from corrective Credit Memo

        Initialize();
        // [GIVEN] Posted Invoice "A"
        CreateAndPostSalesInvForNewItemAndCust(Item, Cust, 1, 1, SalesInvHeader);

        // [GIVEN] Canceled Posted Invoice "A" with corrective Credit Memo "B"
        CorrectPostedSalesInvoice.CancelPostedInvoice(SalesInvHeader);
        LibrarySmallBusiness.FindSalesCorrectiveCrMemo(SalesCrMemoHeader, SalesInvHeader);

        // [GIVEN] Opened page "Posted Sales Credit Memos" with Credit Memo "B"
        PostedSalesInvoice.Trap();
        PostedSalesCreditMemos.OpenView();
        PostedSalesCreditMemos.FILTER.SetFilter("No.", SalesCrMemoHeader."No.");

        // [WHEN] Run action "Show Canceled/Corrective Invoice"
        PostedSalesCreditMemos.ShowInvoice.Invoke();

        // [THEN] "Posted Sales Invoice" page with Invoice "A" is opened
        PostedSalesInvoice."No.".AssertEquals(SalesInvHeader."No.");
    end;

    [Test]
    [Scope('OnPrem')]
    procedure NoDescriptionLineWithCancelledInvNoInNewInvoice()
    var
        Item: Record Item;
        Cust: Record Customer;
        SalesInvHeader: Record "Sales Invoice Header";
        SalesHeader: Record "Sales Header";
        CorrectPostedSalesInvoice: Codeunit "Correct Posted Sales Invoice";
    begin
        // [SCENARIO 171281] There is no blank line with description about copied-from document when correct Sales Invoice

        Initialize();
        // [GIVEN] Posted Sales Invoice "A"
        CreateAndPostSalesInvForNewItemAndCust(Item, Cust, 1, 1, SalesInvHeader);

        // [WHEN] Correct Sales Invoice "A" with new Sales Invoice "B"
        CorrectPostedSalesInvoice.CancelPostedInvoiceCreateNewInvoice(SalesInvHeader, SalesHeader);

        // [THEN] No description line in Sales Invoice "B"
        VerifyBlankLineDoesNotExist(SalesHeader);
    end;

    [Test]
    [HandlerFunctions('NoSeriesListModalPageHandler')]
    [Scope('OnPrem')]
    procedure CreateCorrectiveCreditMemoWithNonDefaultNoSeriesWithRelation()
    var
        Item: Record Item;
        Cust: Record Customer;
        SalesInvHeader: Record "Sales Invoice Header";
        SalesHeader: Record "Sales Header";
        NoSeries: Record "No. Series";
        RelatedNoSeries: Record "No. Series";
        RelatedNoSeriesLine: Record "No. Series Line";
        CorrectPostedSalesInvoice: Codeunit "Correct Posted Sales Invoice";
        LibraryNoSeries: Codeunit "Library - No. Series";
        ExpectedCrMemoNo: Code[20];
    begin
        // [FEATURE] [Corrective Credit Memo] [No. Series]
        // [SCENARIO 210983] Stan can select no. series for Corrective Credit Memo if no. series from "Credit Memo Nos." in Sales Setup is not "Default Nos" and has relations

        Initialize();

        // [GIVEN] Posted Invoice
        CreateAndPostSalesInvForNewItemAndCust(Item, Cust, 1, 1, SalesInvHeader);

        // [GIVEN] No. Series "Y" with "Default Nos" = Yes and no. series line setup
        LibraryUtility.CreateNoSeries(RelatedNoSeries, true, false, false);
        LibraryUtility.CreateNoSeriesLine(RelatedNoSeriesLine, RelatedNoSeries.Code, '', '');
        LibraryVariableStorage.Enqueue(RelatedNoSeries.Code);
        ExpectedCrMemoNo := LibraryUtility.GetNextNoFromNoSeries(RelatedNoSeries.Code, WorkDate());

        // [GIVEN] No. Series "X" with "Default Nos" = No and related No. series "Y". Next "No." in no. series is "X1"
        LibraryUtility.CreateNoSeries(NoSeries, false, false, false);
        LibraryNoSeries.CreateNoSeriesRelationship(NoSeries.Code, RelatedNoSeries.Code);

        // [GIVEN] "Credit Memo Nos." in Sales Setup is "X"
        SetCreditMemoNosInSalesSetup(NoSeries.Code);

        // [WHEN] Create Corrective Credit Memo for Sales Invoice "A" and specify "No. Series" = "Y" from "No. Series" page
        // No. Series selection handles by NoSeriesListModalPageHandler
        CorrectPostedSalesInvoice.CreateCreditMemoCopyDocument(SalesInvHeader, SalesHeader);

        // [THEN] Corrective Credit Memo created with "No." = "X1"
        SalesHeader.TestField("No.", ExpectedCrMemoNo);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure CreateCorrectiveCreditMemoWithDefaultNoSeries()
    var
        SalesReceivablesSetup: Record "Sales & Receivables Setup";
        Item: Record Item;
        Cust: Record Customer;
        SalesInvHeader: Record "Sales Invoice Header";
        SalesHeader: Record "Sales Header";
        CorrectPostedSalesInvoice: Codeunit "Correct Posted Sales Invoice";
        ExpectedCrMemoNo: Code[20];
    begin
        // [FEATURE] [Corrective Credit Memo] [No. Series]
        // [SCENARIO 210983]  Corrective Credit Memo posts with default no. series from "Credit Memo Nos." in Sales Setup

        Initialize();

        // [GIVEN] Posted Invoice
        CreateAndPostSalesInvForNewItemAndCust(Item, Cust, 1, 1, SalesInvHeader);

        // [GIVEN] Next no. in no. series "Credit Memo Nos." of Sales Setup is "X1"
        SalesReceivablesSetup.Get();
        ExpectedCrMemoNo := LibraryUtility.GetNextNoFromNoSeries(SalesReceivablesSetup."Credit Memo Nos.", WorkDate());

        // [WHEN] Create Corrective Credit Memo for Sales Invoice "A"
        CorrectPostedSalesInvoice.CreateCreditMemoCopyDocument(SalesInvHeader, SalesHeader);

        // [THEN] Corrective Credit Memo created with "No." = "X1"
        SalesHeader.TestField("No.", ExpectedCrMemoNo);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure CreateCorrectiveCreditMemoWithNonDefaultNoSeriesWithoutRelation()
    var
        Item: Record Item;
        Cust: Record Customer;
        SalesInvHeader: Record "Sales Invoice Header";
        SalesHeader: Record "Sales Header";
        NoSeries: Record "No. Series";
        CorrectPostedSalesInvoice: Codeunit "Correct Posted Sales Invoice";
    begin
        // [FEATURE] [Corrective Credit Memo] [No. Series]
        // [SCENARIO 210983] Error message is thrown when create Corrective Credit Memo if no. series from "Credit Memo Nos." in Sales Setup is not "Default Nos" and has no relations

        Initialize();

        // [GIVEN] Posted Invoice
        CreateAndPostSalesInvForNewItemAndCust(Item, Cust, 1, 1, SalesInvHeader);

        // [GIVEN] No. Series "X" with "Default Nos" = No
        LibraryUtility.CreateNoSeries(NoSeries, false, false, false);

        // [GIVEN] "Credit Memo Nos." in Sales Setup is "X"
        SetCreditMemoNosInSalesSetup(NoSeries.Code);

        // [WHEN] Create Corrective Credit Memo for Sales Invoice "A"
        asserterror CorrectPostedSalesInvoice.CreateCreditMemoCopyDocument(SalesInvHeader, SalesHeader);

        // [THEN] Error message 'It is not possible to assign numbers automatically. If you want the program to assign numbers automatically, please activate Default Nos.' is thrown
        Assert.ExpectedError(CannotAssignNumbersAutoErr);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure CreateCorrectiveCreditMemoWithNonDefaultNoSeriesWithRelationCancelSeriesSelection()
    var
        Item: Record Item;
        Cust: Record Customer;
        SalesInvHeader: Record "Sales Invoice Header";
        SalesHeader: Record "Sales Header";
        NoSeries: Record "No. Series";
        CorrectPostedSalesInvoice: Codeunit "Correct Posted Sales Invoice";
    begin
        // [FEATURE] [Corrective Credit Memo] [No. Series]
        // [SCENARIO 210983] Error message is thrown when create Corrective Credit Memo if no. series from "Credit Memo Nos." in Sales Setup is not "Default Nos" and has relations but No. Series is not selected from the list of series.

        Initialize();

        // [GIVEN] Posted Invoice
        CreateAndPostSalesInvForNewItemAndCust(Item, Cust, 1, 1, SalesInvHeader);

        // [GIVEN] No. Series "X" with "Default Nos" = No and related No. series "Y". Next "No." in no. series is "X1"
        LibraryUtility.CreateNoSeries(NoSeries, false, false, false);

        // [GIVEN] "Credit Memo Nos." in Sales Setup is "X"
        SetCreditMemoNosInSalesSetup(NoSeries.Code);

        // [WHEN] Create Corrective Credit Memo for Sales Invoice "A" and do not specify any no. series from "No. Series" page
        // No. Series selection cancellation handles by NoSeriesListSelectNothingModalPageHandler
        asserterror CorrectPostedSalesInvoice.CreateCreditMemoCopyDocument(SalesInvHeader, SalesHeader);

        // [THEN] Error message 'It is not possible to assign numbers automatically. If you want the program to assign numbers automatically, please activate Default Nos.' is thrown
        Assert.ExpectedError(CannotAssignNumbersAutoErr);
        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    [HandlerFunctions('AssignLotItemTrackingPageHandler')]
    [Scope('OnPrem')]
    procedure NegativeLineWithTrackingCopiedToCorrCrMemo()
    var
        SalesHeaderCorrection: Record "Sales Header";
        SalesLine: Record "Sales Line";
        SalesInvoiceHeader: Record "Sales Invoice Header";
        CorrectPostedSalesInvoice: Codeunit "Correct Posted Sales Invoice";
        ItemNo: Code[20];
        InvNo: Code[20];
    begin
        // [FEATURE] [Corrective Credit Memo] [Item Tracking] [Exact Cost Reversing Mandatory]
        // [SCENARIO 210894] Negative Line of Posted Sales Invoice with Lot Tracking copies to Corrective Credit Memo

        Initialize();

        // [GIVEN] Item with Lot Tracking
        ItemNo := CreateTrackedItem();

        // [GIVEN] Posted Sales Invoice with Quantity = - 1 and "Lot No."
        PostSalesInvWithNegativeLineAndLotNo(InvNo, SalesLine, ItemNo);
        SalesInvoiceHeader.Get(InvNo);

        // [WHEN] Create Corrective Credit Memo for Posted Sales Invoice
        CorrectPostedSalesInvoice.CreateCreditMemoCopyDocument(SalesInvoiceHeader, SalesHeaderCorrection);

        // [THEN] Credit Memo created with Quantity = -1 and "Lot No."
        VerifySalesLineWithTrackedQty(SalesHeaderCorrection, SalesLine.Quantity);
    end;

    [Test]
    [HandlerFunctions('AssignLotItemTrackingPageHandler')]
    [Scope('OnPrem')]
    procedure NegativeLineWithTrackingCopiedWithExactCostRevMandatory()
    var
        SalesHeaderCorrection: Record "Sales Header";
        SalesLine: Record "Sales Line";
        ItemNo: Code[20];
        InvNo: Code[20];
    begin
        // [FEATURE] [Item Tracking] [Exact Cost Reversing Mandatory]
        // [SCENARIO 210894] Negative Line of Posted Sales Invoice with Lot Tracking copies to Credit Memo when "Exact Cost Reversing Mandatory" is set

        Initialize();

        // [GIVEN] Item with Lot Tracking
        ItemNo := CreateTrackedItem();

        // [GIVEN] Posted Sales Invoice with Quantity = - 1 and "Lot No."
        PostSalesInvWithNegativeLineAndLotNo(InvNo, SalesLine, ItemNo);

        // [GIVEN] "Exact Cost Reversing Mandatory" is set
        LibrarySales.SetExactCostReversingMandatory(true);

        // [GIVEN] Sales Credit Memo
        LibrarySales.CreateSalesHeader(
          SalesHeaderCorrection, SalesHeaderCorrection."Document Type"::"Credit Memo", SalesLine."Sell-to Customer No.");

        // [WHEN]  Copy Posted Sales Invoice to Sales Credit Memo
        LibrarySales.CopySalesDocument(SalesHeaderCorrection, "Sales Document Type From"::"Posted Invoice", InvNo, true, false);

        // [THEN] Credit Memo created with Quantity = -1 and "Lot No."
        VerifySalesLineWithTrackedQty(SalesHeaderCorrection, SalesLine.Quantity);
    end;

    [Test]
    [HandlerFunctions('SetLotItemWithQtyToHandleTrackingPageHandler')]
    procedure CancelSalesInvoiceFromOrderWithItemTracking()
    var
        Item: Record Item;
        Customer: Record Customer;
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        SalesInvoiceHeader: Record "Sales Invoice Header";
        ReservationEntry: Record "Reservation Entry";
        TrackingSpecification: Record "Tracking Specification";
        CorrectPostedSalesInvoice: Codeunit "Correct Posted Sales Invoice";
        QtyToShip: Decimal;
        LotNo: Code[50];
    begin
        // [FEATURE] [Item Tracking]
        // [SCENARIO 387956] Item Tracking Lines for the original Sales Order Lines have "Qty. Handled (Base)" and "Qty. Invoiced (Base)" values reverted when canceling Posted Sales Invoice
        Initialize();

        // [GIVEN] Item with Lot Tracking
        Item.Get(CreateTrackedItem());

        //[GIVEN] 15 PCS of Item with Lot No. = "L" in Inventory
        LotNo := LibraryUtility.GenerateGUID();
        QtyToShip := LibraryRandom.RandDec(10, 2);
        PostPositiveAdjmtWithLotNo(Item."No.", LotNo, 3 * QtyToShip);

        // [GIVEN] Sales Order for 15 PCS of the Item, with "Qty. to Ship" = "Qty. to Invoice" = 5 PCS
        LibrarySales.CreateCustomer(Customer);
        CreateSalesOrderForItem(Customer, Item, 3 * QtyToShip, SalesHeader, SalesLine);
        SalesLine.Validate("Qty. to Ship", QtyToShip);
        SalesLine.Validate("Unit Price", LibraryRandom.RandDec(10, 2));
        SalesLine.Modify(true);

        // [GIVEN] Item Tracking Line for Lot "L", Quantity = "Qty. to Handle" = 5 PCS
        LibraryVariableStorage.Enqueue(LotNo);
        LibraryVariableStorage.Enqueue(QtyToShip);
        LibraryVariableStorage.Enqueue(QtyToShip);
        SalesLine.OpenItemTrackingLines();

        // [GIVEN] Sales Order posted with Ship and Invoice
        SalesInvoiceHeader.Get(LibrarySales.PostSalesDocument(SalesHeader, true, true));

        // [WHEN] Cancel the Posted Sales Invoice 
        CorrectPostedSalesInvoice.CancelPostedInvoice(SalesInvoiceHeader);

        // [THEN] Item Tracking for the original Sales Order has "Quantity Handled (Base)" = 0
        SalesLine.Find();
        TrackingSpecification.SetSourceFilter(
            Database::"Sales Line", SalesLine."Document Type".AsInteger(), SalesLine."Document No.",
            SalesLine."Line No.", false);
        Assert.RecordIsEmpty(TrackingSpecification);

        // [THEN] Item Tracking for the original Sales Order has "Quantity Invoiced (Base)" = 0
        ReservationEntry.SetSourceFilter(
            Database::"Sales Line", SalesLine."Document Type".AsInteger(), SalesLine."Document No.",
            SalesLine."Line No.", false);
        ReservationEntry.FindFirst();
        Assert.AreEqual(ReservationEntry."Quantity Invoiced (Base)", 0, 'Quantity Invoiced must be 0.');

        // [THEN] The Sales Order can be posted again
        SalesLine.Validate("Qty. to Ship", QtyToShip);
        SalesLine.Modify(true);
        LibrarySales.PostSalesDocument(SalesHeader, true, true);

        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    [HandlerFunctions('SetLotItemWithQtyToHandleTrackingPageHandler')]
    procedure CancelSalesInvoiceCreatedViaGetShipmentLinesWithItemTracking()
    var
        Item: Record Item;
        Customer: Record Customer;
        SalesHeader: Record "Sales Header";
        SalesLine: array[2] of Record "Sales Line";
        SalesHeaderInvoice: Record "Sales Header";
        SalesShipmentHeader: Record "Sales Shipment Header";
        SalesShipmentLine: Record "Sales Shipment Line";
        SalesInvoiceHeader: Record "Sales Invoice Header";
        ReservationEntry: Record "Reservation Entry";
        TrackingSpecification: Record "Tracking Specification";
        SalesGetShipment: Codeunit "Sales-Get Shipment";
        CorrectPostedSalesInvoice: Codeunit "Correct Posted Sales Invoice";
        LotNos: array[2] of Code[50];
        i: Integer;
    begin
        // [FEATURE] [Item Tracking] [Get Shipment Lines]
        // [SCENARIO 400516] Restore item tracking in the original sales order when the invoice is created via "Get Shipment Lines" and then canceled.
        Initialize();

        // [GIVEN] Lot-tracked item.
        Item.Get(CreateTrackedItem());

        // [GIVEN] Post two lots to inventory.
        for i := 1 to ArrayLen(LotNos) do begin
            LotNos[i] := LibraryUtility.GenerateGUID();
            PostPositiveAdjmtWithLotNo(Item."No.", LotNos[i], LibraryRandom.RandInt(10));
        end;

        // [GIVEN] Sales order.
        LibrarySales.CreateCustomer(Customer);
        LibrarySales.CreateSalesHeader(SalesHeader, "Sales Document Type"::Order, Customer."No.");

        // [GIVEN] Add two sales lines, quantity = 1, assign lot no.
        for i := 1 to ArrayLen(SalesLine) do begin
            LibrarySales.CreateSalesLineWithUnitPrice(
                SalesLine[i], SalesHeader, Item."No.", LibraryRandom.RandDec(10, 2), 1);
            LibraryVariableStorage.Enqueue(LotNos[i]);
            LibraryVariableStorage.Enqueue(SalesLine[i].Quantity);
            LibraryVariableStorage.Enqueue(SalesLine[i].Quantity);
            SalesLine[i].OpenItemTrackingLines();
        end;

        // [GIVEN] Ship the sales order.
        SalesShipmentHeader.Get(LibrarySales.PostSalesDocument(SalesHeader, true, false));

        // [GIVEN] Create sales invoice using "Get Shipment Lines".
        // [GIVEN] Post the invoice.
        SalesShipmentLine.SetRange("Document No.", SalesShipmentHeader."No.");
        LibrarySales.CreateSalesHeader(SalesHeaderInvoice, "Sales Document Type"::Invoice, Customer."No.");
        SalesGetShipment.SetSalesHeader(SalesHeaderInvoice);
        SalesGetShipment.CreateInvLines(SalesShipmentLine);
        SalesInvoiceHeader.Get(LibrarySales.PostSalesDocument(SalesHeaderInvoice, true, true));

        // [WHEN] Cancel the posted invoice.
        CorrectPostedSalesInvoice.CancelPostedInvoice(SalesInvoiceHeader);

        // [THEN] Item tracking is restored in the original sales order.
        // [THEN] "Quantity Handled" = "Quantity Invoiced" = 0 in item tracking for each sales line.
        for i := 1 to ArrayLen(SalesLine) do begin
            SalesLine[i].Find();
            TrackingSpecification.SetSourceFilter(
                Database::"Sales Line", SalesLine[i]."Document Type".AsInteger(), SalesLine[i]."Document No.",
                SalesLine[i]."Line No.", false);
            Assert.RecordIsEmpty(TrackingSpecification);

            ReservationEntry.SetSourceFilter(
                Database::"Sales Line", SalesLine[i]."Document Type".AsInteger(), SalesLine[i]."Document No.",
                SalesLine[i]."Line No.", false);
            ReservationEntry.FindFirst();
            ReservationEntry.TestField("Quantity Invoiced (Base)", 0);
        end;

        // [THEN] The purchase order can be posted again.
        SalesHeader.Find();
        LibrarySales.PostSalesDocument(SalesHeader, true, true);

        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    procedure CancelSalesInvoiceCreatedViaGetShipmentLinesWithLocationRequireWhseShipment()
    var
        ItemNo: Code[20];
        LocationCode: Code[10];
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        SalesInvoiceHeader: Record "Sales Invoice Header";
        CorrectPostedSalesInvoice: Codeunit "Correct Posted Sales Invoice";
    begin
        // [FEATURE] [Whse Shipment] [Get Shipment Lines] [Cancel Posted Sales Invoice]
        // [SCENARIO 464072] Post again sales order when the invoice is created via "Get Shipment Lines" and then canceled when Whse. Shipment is mandatory for location.
        Initialize();

        // [GIVEN] Item, available on location with "Require Shipment"
        ItemNo := LibraryInventory.CreateItemNo();
        CreateLocationWithRequireShip(LocationCode);
        PostItemJournalPositiveAdj(ItemNo, LocationCode, LibraryRandom.RandDec(10, 0));

        // [GIVEN] Sales order.        
        LibrarySales.CreateSalesOrderWithLocation(SalesHeader, LibrarySales.CreateCustomerNo(), LocationCode);

        // [GIVEN] Add sales line, quantity = 1        
        LibrarySales.CreateSalesLineWithUnitPrice(SalesLine, SalesHeader, ItemNo, LibraryRandom.RandDec(10, 2), 1);

        // [GIVEN] Release sales order        
        LibrarySales.ReleaseSalesDocument(SalesHeader);

        // [GIVEN] Create WhseShipment and post (ship only)
        CreateAndPostWhseShipment(SalesHeader, false);

        // [GIVEN] Create sales invoice using "Get Shipment Lines" and post it
        CreateInvoiceWithGetShipmentLineAndPostIt(SalesHeader, SalesInvoiceHeader);

        // [WHEN] Cancel the posted invoice.
        CorrectPostedSalesInvoice.CancelPostedInvoice(SalesInvoiceHeader);

        // [THEN] The sales order can be posted again.
        VerifySalesOrderCouldBeProcessedAgain(SalesHeader, SalesLine);
    end;

    local procedure CreateLocationWithRequireShip(var LocationCode: Code[10])
    var
        Location: Record Location;
    begin
        LocationCode := LibraryWarehouse.CreateLocationWithInventoryPostingSetup(Location);
        Location.Validate("Require Shipment", true);
        Location.Modify(true);
    end;

    local procedure PostItemJournalPositiveAdj(ItemNo: Code[20]; LocationCode: Code[10]; Quantity: Decimal)
    var
        ItemJournalLine: Record "Item Journal Line";
    begin
        LibraryInventory.CreateItemJnlLine(
          ItemJournalLine, "Item Ledger Entry Type"::"Positive Adjmt.", Today, ItemNo, Quantity, LocationCode);
        LibraryInventory.PostItemJnlLineWithCheck(ItemJournalLine);
    end;

    local procedure CreateAndPostWhseShipment(var SalesHeader: Record "Sales Header"; DoInvoice: Boolean)
    var
        WarehouseShipmentHeader: Record "Warehouse Shipment Header";
    begin
        LibraryWarehouse.CreateWhseShipmentFromSO(SalesHeader);
        WarehouseShipmentHeader.Get(
            LibraryWarehouse.FindWhseShipmentNoBySourceDoc(
                DATABASE::"Sales Line", SalesHeader."Document Type".AsInteger(), SalesHeader."No."));
        LibraryWarehouse.PostWhseShipment(WarehouseShipmentHeader, DoInvoice);
    end;

    local procedure CreateInvoiceWithGetShipmentLineAndPostIt(var SalesHeader: Record "Sales Header"; var SalesInvoiceHeader: Record "Sales Invoice Header")
    var
        SalesHeaderInvoice: Record "Sales Header";
        SalesShipmentHeader: Record "Sales Shipment Header";
        SalesShipmentLine: Record "Sales Shipment Line";
        SalesGetShipment: Codeunit "Sales-Get Shipment";
    begin
        SalesShipmentHeader.SetCurrentKey("Order No.");
        SalesShipmentHeader.SetRange("Order No.", SalesHeader."No.");
        SalesShipmentHeader.FindLast();
        SalesShipmentLine.SetRange("Document No.", SalesShipmentHeader."No.");
        LibrarySales.CreateSalesHeader(SalesHeaderInvoice, "Sales Document Type"::Invoice, SalesHeader."Sell-to Customer No.");
        SalesGetShipment.SetSalesHeader(SalesHeaderInvoice);
        SalesGetShipment.CreateInvLines(SalesShipmentLine);
        SalesInvoiceHeader.Get(LibrarySales.PostSalesDocument(SalesHeaderInvoice, true, true));
    end;

    local procedure VerifySalesOrderCouldBeProcessedAgain(var SalesHeader: Record "Sales Header"; var SalesLine: Record "Sales Line")
    begin
        SalesHeader.Find();
        SalesLine.Find();
        SalesLine.TestField("Qty. to Ship", 0);  //as whse shipment reqired
        CreateAndPostWhseShipment(SalesHeader, false);
    end;

    [Test]
    [HandlerFunctions('SetOrVerifyLotItemTrackingLinesModalPageHandler')]
    procedure CancelInvoiceOneLotFullyShippedPartiallyInvoiced()
    var
        Item: Record Item;
        ItemJournalLine: Record "Item Journal Line";
        ReservEntry: Record "Reservation Entry";
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        SalesInvoiceHeader: Record "Sales Invoice Header";
        CorrectPostedSalesInvoice: Codeunit "Correct Posted Sales Invoice";
        LotNo: Code[50];
        Qty: Decimal;
        QtyToInvoice: Decimal;
    begin
        // [FEATURE] [Item Tracking]
        // [SCENARIO 432890] Reverting item tracking when cancelling a partial invoice for sales order line.
        Initialize();
        LotNo := LibraryUtility.GenerateGUID();
        Qty := LibraryRandom.RandIntInRange(11, 20);
        QtyToInvoice := LibraryRandom.RandInt(10);

        // [GIVEN] Lot-tracked item.
        // [GIVEN] Post inventory adjustment for 6 pcs of lot "L".
        Item.Get(CreateTrackedItem());
        LibraryInventory.CreateItemJournalLineInItemTemplate(ItemJournalLine, Item."No.", '', '', Qty);
        LibraryItemTracking.CreateItemJournalLineItemTracking(ReservEntry, ItemJournalLine, '', LotNo, Qty);
        LibraryInventory.PostItemJournalLine(ItemJournalLine."Journal Template Name", ItemJournalLine."Journal Batch Name");

        // [GIVEN] Sales order for 6 pcs, select lot "L".
        LibrarySales.CreateSalesHeader(SalesHeader, "Sales Document Type"::Order, '');
        LibrarySales.CreateSalesLineWithUnitPrice(SalesLine, SalesHeader, Item."No.", LibraryRandom.RandDec(10, 2), Qty);
        LibraryVariableStorage.Enqueue(ItemTrackingMode::"Assign Lot");
        LibraryVariableStorage.Enqueue(LotNo);
        LibraryVariableStorage.Enqueue(Qty);
        LibraryVariableStorage.Enqueue(Qty);
        LibraryVariableStorage.Enqueue(Qty);
        SalesLine.OpenItemTrackingLines();

        // [GIVEN] Post the sales order as "Ship".
        LibrarySales.PostSalesDocument(SalesHeader, true, false);

        // [GIVEN] Set "Qty. to Invoice" = 5.
        // [GIVEN] Post the sales order as "Invoice".
        SalesLine.Find();
        SalesLine.Validate("Qty. to Invoice", QtyToInvoice);
        SalesLine.Modify(true);
        SalesHeader.Find();
        SalesInvoiceHeader.Get(LibrarySales.PostSalesDocument(SalesHeader, false, true));

        // [WHEN] Cancel the posted sales invoice.
        CorrectPostedSalesInvoice.CancelPostedInvoice(SalesInvoiceHeader);

        // [THEN] Check the item tracking for the sales order:
        // [THEN] Quantity = 6, "Qty. to Handle" = 5 (6 shipped and 5 reverted), "Qty. to Invoice" = 6 (6 invoiced and cancelled)
        SalesLine.Find();
        LibraryVariableStorage.Enqueue(ItemTrackingMode::"Verify Lot");
        LibraryVariableStorage.Enqueue(LotNo);
        LibraryVariableStorage.Enqueue(Qty);
        LibraryVariableStorage.Enqueue(QtyToInvoice);
        LibraryVariableStorage.Enqueue(Qty);
        SalesLine.OpenItemTrackingLines();

        // [THEN] The sales order can be shipped and invoiced again.
        SalesHeader.Find();
        LibrarySales.PostSalesDocument(SalesHeader, true, true);

        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    [Scope('OnPrem')]
    [HandlerFunctions('ConfirmHandler')]
    procedure NoDuplicateCommentLineWhenUsingCorrectiveCreditMemoOnPostedSalesInv()
    var
        SalesHeader: Record "Sales Header";
        Cust: Record Customer;
        Item: Record Item;
        SalesLine: Record "Sales Line";
        SalesShptLine: Record "Sales Shipment Line";
        SalesInvoiceHeader: Record "Sales Invoice Header";
        SalesHeaderCorrection: Record "Sales Header";
        CorrectPostedSalesInvoice: Codeunit "Correct Posted Sales Invoice";
        SalesGetShpt: Codeunit "Sales-Get Shipment";
    begin
        // [SCENARIO 456470] Duplicate comment lines in Sales/Purchase Credit Memo when created by Corrective Credit Memo
        Initialize();

        // [GIVEN] Create a Item with a Price
        CreateItemWithPrice(Item, LibraryRandom.RandDec(10, 2));

        // [GIVEN] Create a Customer
        LibrarySales.CreateCustomer(Cust);

        // [GIVEN] Create a Sales Order
        CreateSalesOrderForItem(Cust, Item, 1, SalesHeader, SalesLine);

        // [GIVEN] Post a Sales Order
        LibrarySales.PostSalesDocument(SalesHeader, true, false);

        // [GIVEN] Select a Sales Shipment Line
        SalesShptLine.SetRange("Order No.", SalesLine."Document No.");
        SalesShptLine.SetRange("Order Line No.", SalesLine."Line No.");
        SalesShptLine.FindFirst();

        // [GIVEN] Create a Sales Invoice for selected Sales Shipment Line
        Clear(SalesHeader);
        LibrarySales.CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::Invoice, Cust."No.");
        SalesGetShpt.SetSalesHeader(SalesHeader);
        SalesGetShpt.CreateInvLines(SalesShptLine);

        // [GIVEN] Post the Sales Invoice 
        SalesInvoiceHeader.Get(LibrarySales.PostSalesDocument(SalesHeader, true, true));
        //Commit();

        // [WHEN] Correct the posted Sales Invoice
        CorrectPostedSalesInvoice.CreateCreditMemoCopyDocument(SalesInvoiceHeader, SalesHeaderCorrection);

        // [THEN] Two Comments Lines should be created in the Sales Line.
        CheckCommentsOnCreditLine(SalesHeaderCorrection);
    end;

    [Test]
    [HandlerFunctions('ConfirmHandler')]
    procedure CheckCorrectiveCreditMemoConfirmDialogOnPostedSalesInvWhenRestoreQtyEnabled()
    var
        Cust: Record Customer;
        Item: Record Item;
        SalesHeader: Record "Sales Header";
        SalesHeaderCorrection: Record "Sales Header";
        SalesInvoiceHeader: Record "Sales Invoice Header";
        SalesLine: Record "Sales Line";
        CorrectPostedSalesInvoice: Codeunit "Correct Posted Sales Invoice";
    begin
        // [SCENARIO 578461] Message when using "Create corrective Credit Memo" on a partial sales or purchase invoice related to an 
        // existing Order needs to inform that the Order Quantities will be changed.
        Initialize();
        SetRestoreOrderQtyOnReturn(true);

        // [GIVEN] Create a Item with a Price
        CreateItemWithPrice(Item, LibraryRandom.RandDec(10, 2));

        // [GIVEN] Create a Customer
        LibrarySales.CreateCustomer(Cust);

        // [GIVEN] Create a Sales Order
        CreateSalesOrderForItem(Cust, Item, 10, SalesHeader, SalesLine);
        SalesLine.Validate("Qty. to Ship", 5);
        SalesLine.Modify(true);

        // [GIVEN] Post a Sales Order.
        LibrarySales.PostSalesDocument(SalesHeader, true, true);

        // [GIVEN] Get Posted Sales Invoice. 
        GetPostedInvoice(SalesInvoiceHeader, SalesHeader);

        // [WHEN] Correct the posted Sales Invoice.
        CorrectPostedSalesInvoice.CreateCreditMemoCopyDocument(SalesInvoiceHeader, SalesHeaderCorrection);

        // [THEN] Assert that confirm was called.
        Assert.IsTrue(WasConfirmShown, ConfirmDialogErr);
    end;

    [Test]
    procedure CheckCorrectiveCreditMemoConfirmDialogNotShownWhenRestoreQtyDisabled()
    var
        Cust: Record Customer;
        Item: Record Item;
        SalesHeader: Record "Sales Header";
        SalesHeaderCorrection: Record "Sales Header";
        SalesInvoiceHeader: Record "Sales Invoice Header";
        SalesLine: Record "Sales Line";
        CorrectPostedSalesInvoice: Codeunit "Correct Posted Sales Invoice";
    begin
        // [SCENARIO 649626] The order quantity restoration confirmation is not shown when "Restore Order Qty. on Return" is disabled.
        Initialize();
        SetRestoreOrderQtyOnReturn(false);

        // [GIVEN] A partially posted sales order invoice.
        CreateItemWithPrice(Item, LibraryRandom.RandDec(10, 2));
        LibrarySales.CreateCustomer(Cust);
        CreateSalesOrderForItem(Cust, Item, 10, SalesHeader, SalesLine);
        SalesLine.Validate("Qty. to Ship", 5);
        SalesLine.Modify(true);
        LibrarySales.PostSalesDocument(SalesHeader, true, true);
        GetPostedInvoice(SalesInvoiceHeader, SalesHeader);

        // [WHEN] A corrective credit memo is created.
        CorrectPostedSalesInvoice.CreateCreditMemoCopyDocument(SalesInvoiceHeader, SalesHeaderCorrection);

        // [THEN] The credit memo is created without requiring a confirmation handler.
        SalesHeaderCorrection.TestField("No.");
    end;

    [Test]
    procedure CancelSalesInvoiceWithLocationRequireWhseShipmentHavingZeroQuantity()
    var
        ItemNo: Code[20];
        LocationCode: Code[10];
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        SalesInvoiceHeader: Record "Sales Invoice Header";
        CorrectPostedSalesInvoice: Codeunit "Correct Posted Sales Invoice";
    begin
        // [SCENARIO 596983] Stan can cancel or correct this Posted Sales Invoice with Warehouse Receive is not required for Line without quantity when canceling Sales Invoice.
        Initialize();

        // [GIVEN] Create an Item.
        ItemNo := LibraryInventory.CreateItemNo();

        // [GIVEN] Create a Location with "Require Shipment" = true.
        CreateLocationWithRequireShip(LocationCode);

        // [GIVEN] Post positive adjustment for the Item.
        PostItemJournalPositiveAdj(ItemNo, '', LibraryRandom.RandDec(10, 0));

        // [GIVEN]  Create a Sales Order.       
        LibrarySales.CreateSalesOrderWithLocation(SalesHeader, LibrarySales.CreateCustomerNo(), '');

        // [GIVEN] Create a Sales Line for an Item.
        LibrarySales.CreateSalesLineWithUnitPrice(SalesLine, SalesHeader, ItemNo, LibraryRandom.RandDec(10, 2), LibraryRandom.RandIntInRange(1, 1));

        // [GIVEN] Create a Sales Line with Unit Price = 0 and Quantity = 0 and Validate "Location Code".
        LibrarySales.CreateSalesLineWithUnitPrice(SalesLine, SalesHeader, LibraryInventory.CreateItemNo(), 0, 0);
        SalesLine.Validate("Location Code", LocationCode);
        SalesLine.Modify(true);

        // [GIVEN] Release sales order        
        LibrarySales.ReleaseSalesDocument(SalesHeader);

        // [GIVEN] Post the Sales Order as "Ship" and "Invoice".
        SalesInvoiceHeader.Get(LibrarySales.PostSalesDocument(SalesHeader, true, true));

        // [WHEN] Cancel the Posted Sales Invoice.
        CorrectPostedSalesInvoice.CancelPostedInvoice(SalesInvoiceHeader);

        // [THEN] The Sales Invoice is Cancled without an error.
        SalesCrMemoHeader.SetRange("Sell-to Customer No.", SalesInvoiceHeader."Sell-to Customer No.");
        SalesCrMemoHeader.SetRange(Corrective, true);
        Assert.RecordIsNotEmpty(SalesCrMemoHeader);
    end;

    [Test]
    procedure PostCrMemoCopyDocWithModifiedQtyUpdatesCorrectSalesOrderLineWhenRestoreQtyEnabled()
    var
        Item: Record Item;
        Customer: Record Customer;
        SalesHeader: Record "Sales Header";
        SalesLine: array[2] of Record "Sales Line";
        SalesInvoiceHeader: Record "Sales Invoice Header";
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        CreditMemoHeader: Record "Sales Header";
        CreditMemoLine: Record "Sales Line";
        CopyDocMgt: Codeunit "Copy Document Mgt.";
        OriginalQty: array[2] of Decimal;
    begin
        // [SCENARIO 626470] Quantities on Sales Order lines remain consistent after posting a Credit Memo
        // created via Copy Document from Posted Invoice when lines are modified (quantity reduced).
        Initialize();
        SetRestoreOrderQtyOnReturn(true);

        // [GIVEN] Create an Item with a Price.
        CreateItemWithPrice(Item, LibraryRandom.RandDecInRange(10, 50, 2));

        // [GIVEN] Post positive adjustment for the Item to have stock.
        PostItemJournalPositiveAdj(Item."No.", '', 100);

        // [GIVEN] Create a Customer.
        LibrarySales.CreateCustomer(Customer);

        // [GIVEN] Create a Sales Order with two lines for the same item with different quantities.
        LibrarySales.CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::Order, Customer."No.");
        OriginalQty[1] := LibraryRandom.RandIntInRange(5, 10);
        OriginalQty[2] := LibraryRandom.RandIntInRange(11, 20);
        LibrarySales.CreateSalesLine(SalesLine[1], SalesHeader, SalesLine[1].Type::Item, Item."No.", OriginalQty[1]);
        LibrarySales.CreateSalesLine(SalesLine[2], SalesHeader, SalesLine[2].Type::Item, Item."No.", OriginalQty[2]);

        Salesline[2].Validate(SalesLine[2]."Qty. to Ship", OriginalQty[2] - 1);
        SalesLine[2].Modify(true);

        // [GIVEN] Ship and Invoice the Sales Order.
        SalesInvoiceHeader.Get(LibrarySales.PostSalesDocument(SalesHeader, true, true));

        // [GIVEN] Create a Credit Memo via Copy Document from the Posted Invoice.
        CreditMemoHeader.Init();
        CreditMemoHeader.Validate("Document Type", CreditMemoHeader."Document Type"::"Credit Memo");
        CreditMemoHeader.Insert(true);
        CopyDocMgt.SetProperties(true, false, false, false, false, false, false);
        CopyDocMgt.CopySalesDoc("Sales Document Type From"::"Posted Invoice", SalesInvoiceHeader."No.", CreditMemoHeader);

        // [GIVEN] Modify the Credit Memo: reduce the quantity of the first line to 1.
        CreditMemoLine.SetRange("Document Type", CreditMemoHeader."Document Type");
        CreditMemoLine.SetRange("Document No.", CreditMemoHeader."No.");
        CreditMemoLine.SetRange(Type, CreditMemoLine.Type::Item);
        CreditMemoLine.FindFirst();
        CreditMemoLine.Validate(Quantity, OriginalQty[2]);
        CreditMemoLine.Modify(true);

        // [GIVEN] Delete the second item line from the Credit Memo.
        CreditMemoLine.Next();
        CreditMemoLine.Delete(true);

        // [WHEN] Post the Credit Memo.
        SalesCrMemoHeader.Get(LibrarySales.PostSalesDocument(CreditMemoHeader, true, true));

        // [THEN] The Sales Order line quantities are correctly updated.
        // The first line should have Quantity Shipped and Quantity Invoiced reduced by 1 (credit memo qty).
        SalesLine[1].Find();
        Assert.AreEqual(
            OriginalQty[1], SalesLine[1]."Quantity Shipped",
            StrSubstNo(SalesOrderLineReducedErr, SalesLine[1].FieldCaption("Quantity Shipped")));
    end;

    [Test]
    procedure PostCrMemoCopyDocRevertsCorrectOrderLinesForSameItemAcrossOrdersWhenRestoreQtyEnabled()
    var
        Item: Record Item;
        Customer: Record Customer;
        SalesHeaderOrder: array[2] of Record "Sales Header";
        SalesLineOrder: array[2] of Record "Sales Line";
        SalesHeaderInvoice: Record "Sales Header";
        SalesInvoiceHeader: Record "Sales Invoice Header";
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        CreditMemoHeader: Record "Sales Header";
        SalesShipmentLine: Record "Sales Shipment Line";
        SalesGetShipment: Codeunit "Sales-Get Shipment";
        CopyDocMgt: Codeunit "Copy Document Mgt.";
        OrderQty: array[2] of Decimal;
    begin
        // [SCENARIO 646375] Negative Shipped and Invoiced quantities no longer appear on Sales Order lines
        // when the same item is shipped from several orders, invoiced together, and a Credit Memo is created
        // via Copy Document from that Posted Invoice.
        Initialize();
        SetRestoreOrderQtyOnReturn(true);

        // [GIVEN] An item with stock.
        CreateItemWithPrice(Item, LibraryRandom.RandDecInRange(10, 50, 2));
        PostItemJournalPositiveAdj(Item."No.", '', 100);

        // [GIVEN] Two Sales Orders for the same customer, each with a line for the same item but different quantities.
        LibrarySales.CreateCustomer(Customer);
        OrderQty[1] := LibraryRandom.RandIntInRange(11, 20);
        OrderQty[2] := LibraryRandom.RandIntInRange(5, 10);
        CreateAndShipSalesOrderWithItem(SalesHeaderOrder[1], SalesLineOrder[1], Customer."No.", Item."No.", OrderQty[1]);
        CreateAndShipSalesOrderWithItem(SalesHeaderOrder[2], SalesLineOrder[2], Customer."No.", Item."No.", OrderQty[2]);

        // [GIVEN] A single Sales Invoice created via Get Shipment Lines from both shipments, then posted.
        LibrarySales.CreateSalesHeader(SalesHeaderInvoice, "Sales Document Type"::Invoice, Customer."No.");
        SalesShipmentLine.SetFilter("Order No.", '%1|%2', SalesHeaderOrder[1]."No.", SalesHeaderOrder[2]."No.");
        SalesGetShipment.SetSalesHeader(SalesHeaderInvoice);
        SalesGetShipment.CreateInvLines(SalesShipmentLine);
        SalesInvoiceHeader.Get(LibrarySales.PostSalesDocument(SalesHeaderInvoice, true, true));

        // [GIVEN] A Credit Memo created via Copy Document from the Posted Invoice.
        CreditMemoHeader.Init();
        CreditMemoHeader.Validate("Document Type", CreditMemoHeader."Document Type"::"Credit Memo");
        CreditMemoHeader.Insert(true);
        CopyDocMgt.SetProperties(true, false, false, false, false, false, false);
        CopyDocMgt.CopySalesDoc("Sales Document Type From"::"Posted Invoice", SalesInvoiceHeader."No.", CreditMemoHeader);

        // [WHEN] Post the Credit Memo and update the linked Sales Order lines (as the Sales Credit Memo page does after posting).
        SalesCrMemoHeader.Get(LibrarySales.PostSalesDocument(CreditMemoHeader, true, true));
        CreditMemoHeader.UpdateSalesOrderLineIfExist();

        // [THEN] Each Sales Order line is reverted to its own shipped/invoiced quantity, with no negative values.
        SalesLineOrder[1].Find();
        Assert.AreEqual(
            0, SalesLineOrder[1]."Quantity Shipped",
            StrSubstNo(SalesOrderLineReducedErr, SalesLineOrder[1].FieldCaption("Quantity Shipped")));
        Assert.AreEqual(
            0, SalesLineOrder[1]."Quantity Invoiced",
            StrSubstNo(SalesOrderLineReducedErr, SalesLineOrder[1].FieldCaption("Quantity Invoiced")));

        SalesLineOrder[2].Find();
        Assert.AreEqual(
            0, SalesLineOrder[2]."Quantity Shipped",
            StrSubstNo(SalesOrderLineReducedErr, SalesLineOrder[2].FieldCaption("Quantity Shipped")));
        Assert.AreEqual(
            0, SalesLineOrder[2]."Quantity Invoiced",
            StrSubstNo(SalesOrderLineReducedErr, SalesLineOrder[2].FieldCaption("Quantity Invoiced")));
    end;

    [Test]
    procedure PostCrMemoWithDifferentUOMUpdatesOrderQuantities()
    begin
        // [SCENARIO 658769] A credit of 8 base units reduces shipped and invoiced order quantities by 2 units of 4.
        VerifyCreditMemoUOMUpdatesOrderQuantities(true, 8, 18, 72);
    end;

    [Test]
    procedure PostCrMemoWithDifferentUOMUpdatesFractionalOrderQuantities()
    begin
        // [SCENARIO 658769] A credit of 1 base unit reduces shipped and invoiced order quantities by 0.25 units of 4.
        VerifyCreditMemoUOMUpdatesOrderQuantities(true, 1, 19.75, 79);
    end;

    [Test]
    procedure PostCrMemoWithSameUOMPreservesOrderQuantityConversion()
    begin
        // [SCENARIO 658769] A credit in the original unit of measure continues to update order quantities correctly.
        VerifyCreditMemoUOMUpdatesOrderQuantities(false, 2, 18, 72);
    end;

    [Test]
    [HandlerFunctions('ConfirmHandler')]
    procedure PartialCorrectiveCrMemoReopensOnlyCreditedSerialNosOnSalesOrder()
    var
        Item: Record Item;
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        SalesInvoiceHeader: Record "Sales Invoice Header";
        CreditMemoHeader: Record "Sales Header";
        CorrectPostedSalesInvoice: Codeunit "Correct Posted Sales Invoice";
        SerialNos: array[5] of Code[50];
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 662057] A partial corrective credit memo reopens only the serial numbers it reverses on the sales order.
        Initialize();
        SetRestoreOrderQtyOnReturn(true);

        // [GIVEN] Serial-tracked item with serial numbers "S1".."S5" in inventory.
        CreateSerialItemWithInventory(Item, SerialNos);

        // [GIVEN] Sales order for 10 units, shipped and invoiced for 5 units with serial numbers "S1".."S5".
        CreateAndPostSalesOrderWithSerialNos(SalesHeader, SalesLine, SalesInvoiceHeader, Item."No.", SerialNos);

        // [GIVEN] Corrective credit memo for the posted invoice, reduced to 2 units with serial numbers "S1" and "S2".
        CorrectPostedSalesInvoice.CreateCreditMemoCopyDocument(SalesInvoiceHeader, CreditMemoHeader);
        KeepFirstSerialNosOnSalesDocument(CreditMemoHeader, SerialNos, 2);

        // [WHEN] Post the credit memo and update the sales order as the Sales Credit Memo page does.
        LibrarySales.PostSalesDocument(CreditMemoHeader, true, true);
        CreditMemoHeader.UpdateSalesOrderLineIfExist();

        // [THEN] Only serial numbers "S1" and "S2" are reopened on the sales order line.
        VerifyReopenedSerialNosOnSalesLine(SalesLine, SerialNos, 2);
    end;

    [Test]
    procedure PartialReturnOrderReopensOnlyReturnedSerialNosOnSalesOrder()
    var
        Item: Record Item;
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        SalesInvoiceHeader: Record "Sales Invoice Header";
        SalesInvoiceLine: Record "Sales Invoice Line";
        ReturnOrderHeader: Record "Sales Header";
        CopyDocMgt: Codeunit "Copy Document Mgt.";
        SerialNos: array[5] of Code[50];
        LinesNotCopied: Integer;
        MissingExCostRevLink: Boolean;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 662057] A partial sales return order created with Get Posted Document Lines to Reverse reopens only the returned serial numbers on the sales order.
        Initialize();
        SetRestoreOrderQtyOnReturn(true);

        // [GIVEN] Serial-tracked item with serial numbers "S1".."S5" in inventory.
        CreateSerialItemWithInventory(Item, SerialNos);

        // [GIVEN] Sales order for 10 units, shipped and invoiced for 5 units with serial numbers "S1".."S5".
        CreateAndPostSalesOrderWithSerialNos(SalesHeader, SalesLine, SalesInvoiceHeader, Item."No.", SerialNos);

        // [GIVEN] Sales return order with the posted invoice lines to reverse, reduced to 2 units with serial numbers "S1" and "S2".
        LibrarySales.CreateSalesHeader(ReturnOrderHeader, ReturnOrderHeader."Document Type"::"Return Order", SalesHeader."Sell-to Customer No.");
        SalesInvoiceLine.SetRange("Document No.", SalesInvoiceHeader."No.");
        CopyDocMgt.SetProperties(false, false, false, false, true, true, false);
        CopyDocMgt.CopySalesInvLinesToDoc(ReturnOrderHeader, SalesInvoiceLine, LinesNotCopied, MissingExCostRevLink);
        KeepFirstSerialNosOnSalesDocument(ReturnOrderHeader, SerialNos, 2);

        // [WHEN] Receive and invoice the return order.
        LibrarySales.PostSalesDocument(ReturnOrderHeader, true, true);

        // [THEN] Only serial numbers "S1" and "S2" are reopened on the sales order line.
        VerifyReopenedSerialNosOnSalesLine(SalesLine, SerialNos, 2);
    end;

    [Test]
    [HandlerFunctions('ConfirmHandler')]
    procedure PartialCorrectiveCrMemoReopensOnlyCreditedLotOnSalesOrder()
    var
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        SalesInvoiceHeader: Record "Sales Invoice Header";
        CreditMemoHeader: Record "Sales Header";
        ItemJournalLine: Record "Item Journal Line";
        ReservationEntry: Record "Reservation Entry";
        CorrectPostedSalesInvoice: Codeunit "Correct Posted Sales Invoice";
        ItemNo: Code[20];
        LotNos: array[2] of Code[50];
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 662057] A corrective credit memo for one of two invoiced lots reopens only that lot on the sales order.
        Initialize();
        SetRestoreOrderQtyOnReturn(true);

        // [GIVEN] Lot-tracked item with 3 units of lot "A" and 2 units of lot "B" in inventory.
        ItemNo := CreateTrackedItem();
        LotNos[1] := LibraryUtility.GenerateGUID();
        LotNos[2] := LibraryUtility.GenerateGUID();
        LibraryInventory.CreateItemJournalLineInItemTemplate(ItemJournalLine, ItemNo, '', '', 5);
        LibraryItemTracking.CreateItemJournalLineItemTracking(ReservationEntry, ItemJournalLine, '', LotNos[1], 3);
        LibraryItemTracking.CreateItemJournalLineItemTracking(ReservationEntry, ItemJournalLine, '', LotNos[2], 2);
        LibraryInventory.PostItemJournalLine(ItemJournalLine."Journal Template Name", ItemJournalLine."Journal Batch Name");

        // [GIVEN] Sales order for 10 units, shipped and invoiced for 3 units of lot "A" and 2 units of lot "B".
        LibrarySales.CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::Order, LibrarySales.CreateCustomerNo());
        LibrarySales.CreateSalesLineWithUnitPrice(SalesLine, SalesHeader, ItemNo, 10, 10);
        SalesLine.Validate("Qty. to Ship", 5);
        SalesLine.Modify(true);
        LibraryItemTracking.CreateSalesOrderItemTracking(ReservationEntry, SalesLine, '', LotNos[1], 3);
        LibraryItemTracking.CreateSalesOrderItemTracking(ReservationEntry, SalesLine, '', LotNos[2], 2);
        SalesInvoiceHeader.Get(LibrarySales.PostSalesDocument(SalesHeader, true, true));

        // [GIVEN] Corrective credit memo for the posted invoice, reduced to the 3 units of lot "A".
        CorrectPostedSalesInvoice.CreateCreditMemoCopyDocument(SalesInvoiceHeader, CreditMemoHeader);
        RemoveLotFromSalesDocument(CreditMemoHeader, LotNos[2], 3);

        // [WHEN] Post the credit memo and update the sales order as the Sales Credit Memo page does.
        LibrarySales.PostSalesDocument(CreditMemoHeader, true, true);
        CreditMemoHeader.UpdateSalesOrderLineIfExist();

        // [THEN] Only lot "A" is reopened on the sales order line, for 3 units.
        VerifyReopenedLotOnSalesLine(SalesLine, LotNos[1], 3);
    end;

    [Test]
    [HandlerFunctions('ConfirmHandler')]
    procedure FullCorrectiveCrMemoReopensAllSerialNosOnSalesOrder()
    var
        Item: Record Item;
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        SalesInvoiceHeader: Record "Sales Invoice Header";
        CreditMemoHeader: Record "Sales Header";
        CorrectPostedSalesInvoice: Codeunit "Correct Posted Sales Invoice";
        SerialNos: array[5] of Code[50];
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 662057] A corrective credit memo for the full invoiced quantity reopens all invoiced serial numbers on the sales order.
        Initialize();
        SetRestoreOrderQtyOnReturn(true);

        // [GIVEN] Serial-tracked item with serial numbers "S1".."S5" in inventory.
        CreateSerialItemWithInventory(Item, SerialNos);

        // [GIVEN] Sales order for 10 units, shipped and invoiced for 5 units with serial numbers "S1".."S5".
        CreateAndPostSalesOrderWithSerialNos(SalesHeader, SalesLine, SalesInvoiceHeader, Item."No.", SerialNos);

        // [GIVEN] Corrective credit memo for the posted invoice with all 5 units.
        CorrectPostedSalesInvoice.CreateCreditMemoCopyDocument(SalesInvoiceHeader, CreditMemoHeader);

        // [WHEN] Post the credit memo and update the sales order as the Sales Credit Memo page does.
        LibrarySales.PostSalesDocument(CreditMemoHeader, true, true);
        CreditMemoHeader.UpdateSalesOrderLineIfExist();

        // [THEN] Serial numbers "S1".."S5" are reopened on the sales order line.
        VerifyReopenedSerialNosOnSalesLine(SalesLine, SerialNos, 5);
    end;

    [Test]
    [HandlerFunctions('ConfirmHandler')]
    procedure SequentialCrMemosForTwoInvoicesOfSameLotShipmentRestoreOrderTracking()
    var
        SalesHeader: Record "Sales Header";
        SalesLine: array[2] of Record "Sales Line";
        SalesInvoiceHeader: array[2] of Record "Sales Invoice Header";
        ItemJournalLine: Record "Item Journal Line";
        ReservationEntry: Record "Reservation Entry";
        ItemNo: Code[20];
        LotNos: array[2] of Code[50];
        Index: Integer;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 662057] Two invoices posted against the same lot-tracked shipment and reversed by two sequential corrective credit memos restore the order lines and their item tracking step by step.
        Initialize();
        SetRestoreOrderQtyOnReturn(true);

        // [GIVEN] Lot-tracked item with 10 units of lot "A" and 10 units of lot "B" in inventory.
        ItemNo := CreateTrackedItem();
        LotNos[1] := LibraryUtility.GenerateGUID();
        LotNos[2] := LibraryUtility.GenerateGUID();
        LibraryInventory.CreateItemJournalLineInItemTemplate(ItemJournalLine, ItemNo, '', '', 20);
        LibraryItemTracking.CreateItemJournalLineItemTracking(ReservationEntry, ItemJournalLine, '', LotNos[1], 10);
        LibraryItemTracking.CreateItemJournalLineItemTracking(ReservationEntry, ItemJournalLine, '', LotNos[2], 10);
        LibraryInventory.PostItemJournalLine(ItemJournalLine."Journal Template Name", ItemJournalLine."Journal Batch Name");

        // [GIVEN] Sales order with two lines of 15 units, 10 units of lot "A" shipped on the first line and 10 units of lot "B" on the second.
        LibrarySales.CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::Order, LibrarySales.CreateCustomerNo());
        for Index := 1 to ArrayLen(SalesLine) do begin
            LibrarySales.CreateSalesLineWithUnitPrice(SalesLine[Index], SalesHeader, ItemNo, 10, 15);
            SalesLine[Index].Validate("Qty. to Ship", 10);
            SalesLine[Index].Modify(true);
            LibraryItemTracking.CreateSalesOrderItemTracking(ReservationEntry, SalesLine[Index], '', LotNos[Index], 10);
        end;
        LibrarySales.PostSalesDocument(SalesHeader, true, false);

        // [GIVEN] Invoice "I1" for 5 units of each line and invoice "I2" for the other 5 shipped units, both against the same shipment entries.
        for Index := 1 to ArrayLen(SalesInvoiceHeader) do
            SalesInvoiceHeader[Index].Get(InvoiceSalesOrderLines(SalesHeader, SalesLine, 5));
        for Index := 1 to ArrayLen(SalesLine) do
            VerifyInvoicesShareShipmentEntry(SalesInvoiceHeader, SalesLine[Index]);

        // [WHEN] Round 1: post a corrective credit memo for "I1" and update the sales order as the Sales Credit Memo page does.
        PostCorrectiveCrMemoAndUpdateOrder(SalesInvoiceHeader[1]);

        // [THEN] Each order line has 5 units shipped and invoiced, 5 units of its lot still handled and 5 units reopened.
        for Index := 1 to ArrayLen(SalesLine) do
            VerifyOrderLineTrackingForLot(SalesLine[Index], LotNos[Index], 5, 10);

        // [WHEN] Round 2: post a corrective credit memo for "I2" and update the sales order as the Sales Credit Memo page does.
        PostCorrectiveCrMemoAndUpdateOrder(SalesInvoiceHeader[2]);

        // [THEN] Each order line has nothing shipped or invoiced, no handled tracking, and all 10 units of its lot reopened.
        for Index := 1 to ArrayLen(SalesLine) do
            VerifyOrderLineTrackingForLot(SalesLine[Index], LotNos[Index], 0, 10);
    end;

    local procedure VerifyCreditMemoUOMUpdatesOrderQuantities(ChangeUOM: Boolean; CreditQuantity: Decimal; ExpectedQuantity: Decimal; ExpectedQtyBase: Decimal)
    var
        Item: Record Item;
        ItemUnitOfMeasure: Record "Item Unit of Measure";
        SalesReceivablesSetup: Record "Sales & Receivables Setup";
        BlanketSalesHeader: Record "Sales Header";
        BlanketSalesLine: Record "Sales Line";
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        SalesInvoiceLine: Record "Sales Invoice Line";
        CreditMemoHeader: Record "Sales Header";
        CreditMemoLine: Record "Sales Line";
        SalesCrMemoLine: Record "Sales Cr.Memo Line";
        TempItemLedgerEntry: Record "Item Ledger Entry" temporary;
        CopyDocMgt: Codeunit "Copy Document Mgt.";
        PostedInvoiceNo: Code[20];
        PostedCreditMemoNo: Code[20];
        LinesNotCopied: Integer;
        MissingExCostRevLink: Boolean;
    begin
        Initialize();
        SalesReceivablesSetup.Get();
        SalesReceivablesSetup.Validate("Restore Order Qty. on Return", true);
        SalesReceivablesSetup.Modify(true);

        // [GIVEN] An item with stock and an alternate unit containing 4 base units.
        CreateItemWithPrice(Item, 10);
        LibraryInventory.CreateItemUnitOfMeasureCode(ItemUnitOfMeasure, Item."No.", 4);
        PostItemJournalPositiveAdj(Item."No.", '', 400);

        // [GIVEN] A blanket order for 100 alternate units and a linked order for 40, with 20 shipped and invoiced.
        LibrarySales.CreateSalesHeader(BlanketSalesHeader, BlanketSalesHeader."Document Type"::"Blanket Order", LibrarySales.CreateCustomerNo());
        LibrarySales.CreateSalesLine(BlanketSalesLine, BlanketSalesHeader, BlanketSalesLine.Type::Item, Item."No.", 100);
        BlanketSalesLine.Validate("Unit of Measure Code", ItemUnitOfMeasure.Code);
        BlanketSalesLine.Modify(true);
        LibrarySales.CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::Order, BlanketSalesHeader."Sell-to Customer No.");
        LibrarySales.CreateSalesLine(SalesLine, SalesHeader, SalesLine.Type::Item, Item."No.", 40);
        SalesLine.Validate("Unit of Measure Code", ItemUnitOfMeasure.Code);
        SalesLine.Validate("Blanket Order No.", BlanketSalesHeader."No.");
        SalesLine.Validate("Blanket Order Line No.", BlanketSalesLine."Line No.");
        SalesLine.Validate("Qty. to Ship", 20);
        SalesLine.Validate("Qty. to Invoice", 20);
        SalesLine.Modify(true);
        PostedInvoiceNo := LibrarySales.PostSalesDocument(SalesHeader, true, true);

        // [GIVEN] A credit memo populated through Get Posted Document Lines to Reverse.
        LibrarySales.CreateSalesHeader(CreditMemoHeader, CreditMemoHeader."Document Type"::"Credit Memo", BlanketSalesHeader."Sell-to Customer No.");
        SalesInvoiceLine.SetRange("Document No.", PostedInvoiceNo);
        SalesInvoiceLine.SetRange(Type, SalesInvoiceLine.Type::Item);
        CopyDocMgt.SetProperties(false, false, false, false, true, true, false);
        CopyDocMgt.CopySalesInvLinesToDoc(CreditMemoHeader, SalesInvoiceLine, LinesNotCopied, MissingExCostRevLink);
        Assert.AreEqual(0, LinesNotCopied, InvoiceLinesNotCopiedErr);
        Assert.IsFalse(MissingExCostRevLink, MissingExactCostReversingLinkErr);
        CreditMemoLine.SetRange("Document Type", CreditMemoHeader."Document Type");
        CreditMemoLine.SetRange("Document No.", CreditMemoHeader."No.");
        CreditMemoLine.SetRange(Type, CreditMemoLine.Type::Item);
        CreditMemoLine.FindFirst();
        if ChangeUOM then
            CreditMemoLine.Validate("Unit of Measure Code", Item."Base Unit of Measure");
        CreditMemoLine.Validate(Quantity, CreditQuantity);
        CreditMemoLine.Modify(true);

        // [WHEN] Post the credit memo and perform the order update invoked by the Sales Credit Memo page.
        PostedCreditMemoNo := LibrarySales.PostSalesDocument(CreditMemoHeader, true, true);
        CreditMemoHeader.UpdateSalesOrderLineIfExist();

        // [THEN] Both linked orders have matching quantities in their own unit and in base units.
        SalesLine.Find();
        SalesLine.TestField("Quantity Shipped", ExpectedQuantity);
        SalesLine.TestField("Quantity Invoiced", ExpectedQuantity);
        SalesLine.TestField("Qty. Shipped (Base)", ExpectedQtyBase);
        SalesLine.TestField("Qty. Invoiced (Base)", ExpectedQtyBase);
        SalesLine.TestField("Outstanding Quantity", 40 - ExpectedQuantity);
        SalesLine.TestField("Outstanding Qty. (Base)", 160 - ExpectedQtyBase);
        BlanketSalesLine.Find();
        BlanketSalesLine.TestField("Quantity Shipped", ExpectedQuantity);
        BlanketSalesLine.TestField("Quantity Invoiced", ExpectedQuantity);
        BlanketSalesLine.TestField("Qty. Shipped (Base)", ExpectedQtyBase);
        BlanketSalesLine.TestField("Qty. Invoiced (Base)", ExpectedQtyBase);

        // [THEN] The posted credit memo and inventory entry retain the credited base quantity.
        SalesCrMemoLine.Get(PostedCreditMemoNo, CreditMemoLine."Line No.");
        SalesCrMemoLine.TestField("Quantity (Base)", 80 - ExpectedQtyBase);
        SalesCrMemoLine.GetItemLedgEntries(TempItemLedgerEntry, false);
        TempItemLedgerEntry.FindFirst();
        TempItemLedgerEntry.TestField("Item No.", Item."No.");
        TempItemLedgerEntry.TestField(Quantity, 80 - ExpectedQtyBase);
    end;

    local procedure CreateAndShipSalesOrderWithItem(var SalesHeader: Record "Sales Header"; var SalesLine: Record "Sales Line"; CustomerNo: Code[20]; ItemNo: Code[20]; Qty: Decimal)
    begin
        LibrarySales.CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::Order, CustomerNo);
        LibrarySales.CreateSalesLine(SalesLine, SalesHeader, SalesLine.Type::Item, ItemNo, Qty);
        LibrarySales.PostSalesDocument(SalesHeader, true, false);
    end;

    local procedure Initialize()
    var
        LibraryERMCountryData: Codeunit "Library - ERM Country Data";
    begin
        LibraryTestInitialize.OnTestInitialize(CODEUNIT::"SCM Correct Invoice");
        // Initialize setup.
        LibrarySetupStorage.Restore();
        if IsInitialized then
            exit;
        LibraryTestInitialize.OnBeforeTestSuiteInitialize(CODEUNIT::"SCM Correct Invoice");

        LibraryERMCountryData.CreateVATData();
        LibraryERMCountryData.UpdateGeneralLedgerSetup();
        LibraryERMCountryData.UpdateGeneralPostingSetup();
        LibraryERMCountryData.UpdateSalesReceivablesSetup();
        LibraryERMCountryData.CreateGeneralPostingSetupData();

        // fix No. Series setup
        SetGlobalNoSeriesInSetups();

        IsInitialized := true;
        LibrarySetupStorage.Save(DATABASE::"Sales & Receivables Setup");
        LibrarySetupStorage.Save(DATABASE::"General Ledger Setup");
        Commit();
        LibraryTestInitialize.OnAfterTestSuiteInitialize(CODEUNIT::"SCM Correct Invoice");
    end;

    local procedure SetRestoreOrderQtyOnReturn(RestoreOrderQtyOnReturn: Boolean)
    var
        SalesReceivablesSetup: Record "Sales & Receivables Setup";
    begin
        SalesReceivablesSetup.Get();
        SalesReceivablesSetup.Validate("Restore Order Qty. on Return", RestoreOrderQtyOnReturn);
        SalesReceivablesSetup.Modify(true);
    end;

    local procedure SetGlobalNoSeriesInSetups()
    var
        SalesReceivablesSetup: Record "Sales & Receivables Setup";
        PurchasesPayablesSetup: Record "Purchases & Payables Setup";
        MarketingSetup: Record "Marketing Setup";
        WarehouseSetup: Record "Warehouse Setup";
    begin
        SalesReceivablesSetup.Get();
        SalesReceivablesSetup."Credit Memo Nos." := LibraryUtility.GetGlobalNoSeriesCode();
        SalesReceivablesSetup."Posted Credit Memo Nos." := LibraryUtility.GetGlobalNoSeriesCode();
        SalesReceivablesSetup."Invoice Nos." := LibraryUtility.GetGlobalNoSeriesCode();
        //        SalesReceivablesSetup."Posted Invoice Nos." := LibraryUtility.GetGlobalNoSeriesCode();
        SalesReceivablesSetup."Order Nos." := LibraryUtility.GetGlobalNoSeriesCode();
        SalesReceivablesSetup."Customer Nos." := LibraryUtility.GetGlobalNoSeriesCode();
        SalesReceivablesSetup.Modify();

        MarketingSetup.Get();
        MarketingSetup."Contact Nos." := LibraryUtility.GetGlobalNoSeriesCode();
        MarketingSetup.Modify();

        PurchasesPayablesSetup.Get();
        PurchasesPayablesSetup."Credit Memo Nos." := LibraryUtility.GetGlobalNoSeriesCode();
        PurchasesPayablesSetup."Posted Credit Memo Nos." := LibraryUtility.GetGlobalNoSeriesCode();
        PurchasesPayablesSetup."Invoice Nos." := LibraryUtility.GetGlobalNoSeriesCode();
        PurchasesPayablesSetup."Order Nos." := LibraryUtility.GetGlobalNoSeriesCode();
        PurchasesPayablesSetup."Vendor Nos." := LibraryUtility.GetGlobalNoSeriesCode();
        PurchasesPayablesSetup.Modify();

        WarehouseSetup.Get();
        WarehouseSetup."Whse. Ship Nos." := LibraryUtility.GetGlobalNoSeriesCode();
        WarehouseSetup.Modify();
    end;

    local procedure CreateItemWithPrice(var Item: Record Item; UnitPrice: Decimal)
    begin
        LibraryInventory.CreateItem(Item);
        Item."Unit Price" := UnitPrice;
        Item.Modify();
    end;

    local procedure SellItem(SellToCust: Record Customer; Item: Record Item; Qty: Decimal; var SalesInvoiceHeader: Record "Sales Invoice Header")
    var
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
    begin
        CreateSalesInvoiceForItem(SellToCust, Item, Qty, SalesHeader, SalesLine);
        SalesInvoiceHeader.Get(LibrarySales.PostSalesDocument(SalesHeader, true, true));
    end;

    local procedure CreateAndPostSalesInvForNewItemAndCust(var Item: Record Item; var Cust: Record Customer; UnitPrice: Decimal; Qty: Decimal; var SalesInvoiceHeader: Record "Sales Invoice Header")
    begin
        CreateItemWithPrice(Item, UnitPrice);
        LibrarySales.CreateCustomer(Cust);
        SellItem(Cust, Item, Qty, SalesInvoiceHeader);
    end;

    local procedure CreateItemTrackingCodeChangeLog(ItemNo: Code[20]; ChangeDateTime: DateTime; PreviousItemTrackingCode: Code[10]; NewItemTrackingCode: Code[10])
    var
        ItemTrackingCodeChangeLog: Record "Item Tracking Code Change Log";
    begin
        ItemTrackingCodeChangeLog.Init();
        ItemTrackingCodeChangeLog."Item No." := ItemNo;
        ItemTrackingCodeChangeLog."Change DateTime" := ChangeDateTime;
        ItemTrackingCodeChangeLog."Previous Item Tracking Code" := PreviousItemTrackingCode;
        ItemTrackingCodeChangeLog."New Item Tracking Code" := NewItemTrackingCode;
        ItemTrackingCodeChangeLog.Insert(true);
    end;

    local procedure CreateSalesInvForNewItemAndCust(var Item: Record Item; var Cust: Record Customer; UnitPrice: Decimal; Qty: Decimal; var SalesHeader: Record "Sales Header"; var SalesLine: Record "Sales Line")
    begin
        CreateItemWithPrice(Item, UnitPrice);
        LibrarySales.CreateCustomer(Cust);
        CreateSalesInvoiceForItem(Cust, Item, Qty, SalesHeader, SalesLine);
    end;

    local procedure CreateSalesInvoiceForItem(Cust: Record Customer; Item: Record Item; Qty: Decimal; var SalesHeader: Record "Sales Header"; var SalesLine: Record "Sales Line")
    begin
        LibrarySales.CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::Invoice, Cust."No.");
        LibrarySales.CreateSalesLine(SalesLine, SalesHeader, SalesLine.Type::Item, Item."No.", Qty);
    end;

    local procedure CreateSalesOrderForItem(Cust: Record Customer; Item: Record Item; Qty: Decimal; var SalesHeader: Record "Sales Header"; var SalesLine: Record "Sales Line")
    var
        LibrarySales: Codeunit "Library - Sales";
    begin
        LibrarySales.CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::Order, Cust."No.");
        LibrarySales.CreateSalesLine(SalesLine, SalesHeader, SalesLine.Type::Item, Item."No.", Qty);
    end;

    local procedure CreateAndPostPurchInvForItem(Vend: Record Vendor; Item: Record Item; UnitCost: Decimal; Qty: Decimal)
    var
        PurchHeader: Record "Purchase Header";
        PurchLine: Record "Purchase Line";
        LibraryPurch: Codeunit "Library - Purchase";
    begin
        LibraryPurch.CreatePurchHeader(PurchHeader, PurchHeader."Document Type"::Invoice, Vend."No.");
        LibraryPurch.CreatePurchaseLine(PurchLine, PurchHeader, PurchLine.Type::Item, Item."No.", Qty);
        PurchLine.Validate("Unit Cost", UnitCost);
        PurchLine.Modify(true);
        LibraryPurch.PostPurchaseDocument(PurchHeader, true, true);
    end;

    local procedure PostPositiveAdjmtWithLotNo(ItemNo: Code[20]; LotNo: Code[50]; Quantity: Decimal)
    var
        ItemJournalLine: Record "Item Journal Line";
    begin
        LibraryInventory.CreateItemJournalLineInItemTemplate(
          ItemJournalLine, ItemNo, '', '', Quantity);
        LibraryVariableStorage.Enqueue(LotNo);
        LibraryVariableStorage.Enqueue(Quantity);
        LibraryVariableStorage.Enqueue(Quantity);
        ItemJournalLine.OpenItemTrackingLines(false);
        LibraryInventory.PostItemJournalLine(
          ItemJournalLine."Journal Template Name", ItemJournalLine."Journal Batch Name");
    end;

    local procedure PostSalesInvWithNegativeLineAndLotNo(var InvNo: Code[20]; var SalesLine: Record "Sales Line"; ItemNo: Code[20])
    var
        SalesHeader: Record "Sales Header";
    begin
        LibrarySales.CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::Invoice, LibrarySales.CreateCustomerNo());
        LibrarySales.CreateSalesLine(SalesLine, SalesHeader, SalesLine.Type::Item, ItemNo, -1);
        SalesLine.OpenItemTrackingLines();
        InvNo := LibrarySales.PostSalesDocument(SalesHeader, true, true);
    end;

    local procedure TurnOffExactCostReversing()
    var
        SalesSetup: Record "Sales & Receivables Setup";
    begin
        SalesSetup.Get();
        SalesSetup.Validate("Exact Cost Reversing Mandatory", false);
        SalesSetup.Modify(true);
        Commit();
    end;

    local procedure SetInvoiceRounding()
    begin
        LibraryERM.SetInvRoundingPrecisionLCY(1);
        LibrarySales.SetInvoiceRounding(true);
    end;

    local procedure SetCreditMemoNosInSalesSetup(NoSeriesCode: Code[20])
    var
        SalesReceivablesSetup: Record "Sales & Receivables Setup";
    begin
        SalesReceivablesSetup.Get();
        SalesReceivablesSetup.Validate("Credit Memo Nos.", NoSeriesCode);
        SalesReceivablesSetup.Modify(true);
    end;

    [Scope('OnPrem')]
    procedure PostApplyUnapplyCreditMemoToInvoice(SalesInvHeader: Record "Sales Invoice Header")
    var
        SalesHeader: Record "Sales Header";
        CustLedgEntry: Record "Cust. Ledger Entry";
        CopyDocMgt: Codeunit "Copy Document Mgt.";
        InvNo: Code[20];
    begin
        SalesHeader.Init();
        SalesHeader.Validate("Document Type", SalesHeader."Document Type"::"Credit Memo");
        SalesHeader.Insert(true);
        CopyDocMgt.SetProperties(true, false, false, false, false, false, false);
        CopyDocMgt.CopySalesDoc("Sales Document Type From"::"Posted Invoice", SalesInvHeader."No.", SalesHeader);
        InvNo := LibrarySales.PostSalesDocument(SalesHeader, true, true);

        LibraryERM.FindCustomerLedgerEntry(CustLedgEntry, CustLedgEntry."Document Type"::"Credit Memo", InvNo);
        LibraryERM.UnapplyCustomerLedgerEntry(CustLedgEntry);
    end;

    local procedure GetAmountInclVATOfSalesInvLine(SalesInvoiceHeader: Record "Sales Invoice Header"): Decimal
    var
        SalesInvoiceLine: Record "Sales Invoice Line";
    begin
        SalesInvoiceLine.SetRange("Document No.", SalesInvoiceHeader."No.");
        SalesInvoiceLine.FindFirst();
        exit(SalesInvoiceLine."Amount Including VAT");
    end;

    local procedure UpdateInvRndAccountInCustPostingGroup(CustPostingGroupCode: Code[20]; GLAccNo: Code[20]) OldInvRndAccNo: Code[20]
    var
        CustPostingGroup: Record "Customer Posting Group";
    begin
        CustPostingGroup.Get(CustPostingGroupCode);
        OldInvRndAccNo := CustPostingGroup."Invoice Rounding Account";
        CustPostingGroup.Validate("Invoice Rounding Account", GLAccNo);
        CustPostingGroup.Modify(true);
    end;

    local procedure VerifyInvRndLineDoesNotExistInSalesHeader(SalesHeader: Record "Sales Header")
    var
        SalesLine: Record "Sales Line";
    begin
        SalesLine.SetRange("Document Type", SalesHeader."Document Type");
        SalesLine.SetRange("Document No.", SalesHeader."No.");
        SalesLine.SetRange(Type, SalesLine.Type::"G/L Account");
        SalesLine.SetRange("No.", LibrarySales.GetInvRoundingAccountOfCustPostGroup(SalesHeader."Customer Posting Group"));
        Assert.RecordIsEmpty(SalesLine);
    end;

    local procedure VerifyInvRndLineExistsInSalesCrMemoHeader(SalesCrMemoHeader: Record "Sales Cr.Memo Header")
    var
        SalesCrMemoLine: Record "Sales Cr.Memo Line";
    begin
        SalesCrMemoLine.SetRange("Document No.", SalesCrMemoHeader."No.");
        SalesCrMemoLine.SetRange(Type, SalesCrMemoLine.Type::"G/L Account");
        SalesCrMemoLine.SetRange("No.", LibrarySales.GetInvRoundingAccountOfCustPostGroup(SalesCrMemoHeader."Customer Posting Group"));
        Assert.RecordIsNotEmpty(SalesCrMemoLine);
    end;

    local procedure VerifyBlankLineDoesNotExist(SalesHeader: Record "Sales Header")
    var
        SalesLine: Record "Sales Line";
    begin
        SalesLine.SetRange("Document Type", SalesHeader."Document Type");
        SalesLine.SetRange("Document No.", SalesHeader."No.");
        SalesLine.SetRange(Type, SalesLine.Type::" ");
        Assert.RecordIsEmpty(SalesLine);
    end;

    local procedure CheckSomethingIsPosted(Item: Record Item; Cust: Record Customer)
    begin
        // Inventory should go back to zero
        Item.CalcFields(Inventory);
        Assert.IsTrue(Item.Inventory < 0, '');

        // Customer balance should go back to zero
        Cust.CalcFields(Balance);
        Assert.IsTrue(Cust.Balance > 0, '');
    end;

    local procedure CheckEverythingIsReverted(Item: Record Item; Cust: Record Customer; LastGLEntry: Record "G/L Entry")
    var
        CustPostingGroup: Record "Customer Posting Group";
        GLEntry: Record "G/L Entry";
        ValueEntry: Record "Value Entry";
        TotalDebit: Decimal;
        TotalCredit: Decimal;
        TotalCost: Decimal;
        TotalQty: Decimal;
    begin
        LibraryCosting.AdjustCostItemEntries(Item."No.", '');
        ValueEntry.SetRange("Source Type", ValueEntry."Source Type"::Customer);
        ValueEntry.SetRange("Source No.", Cust."No.");
        ValueEntry.FindSet();
        repeat
            TotalQty += ValueEntry."Item Ledger Entry Quantity";
            TotalCost += ValueEntry."Cost Amount (Actual)";
        until ValueEntry.Next() = 0;
        Assert.AreEqual(0, TotalQty, '');
        Assert.AreEqual(0, TotalCost, '');

        // Customer balance should go back to zero
        Cust.CalcFields(Balance);
        Assert.AreEqual(0, Cust.Balance, '');

        CustPostingGroup.Get(Cust."Customer Posting Group");
        GLEntry.SetFilter("Entry No.", '>%1', LastGLEntry."Entry No.");
        GLEntry.FindSet();
        repeat
            TotalDebit += GLEntry."Credit Amount";
            TotalCredit += GLEntry."Debit Amount";
        until GLEntry.Next() = 0;

        Assert.AreEqual(TotalDebit, TotalCredit, '');
    end;

    local procedure CheckNothingIsCreated(Cust: Record Customer; LastGLEntry: Record "G/L Entry")
    var
        SalesHeader: Record "Sales Header";
    begin
        Assert.IsTrue(LastGLEntry.Next() = 0, 'No new G/L entries are created');
        SalesHeader.SetRange("Document Type", SalesHeader."Document Type"::"Credit Memo");
        SalesHeader.SetRange("Bill-to Customer No.", Cust."No.");
        Assert.IsTrue(SalesHeader.IsEmpty, 'The Credit Memo should not have been created');
    end;

    local procedure CreateTrackedItem(): Code[20]
    var
        Item: Record Item;
        ItemTrackingCode: Record "Item Tracking Code";
    begin
        LibraryInventory.CreateItemTrackingCode(ItemTrackingCode);
        ItemTrackingCode.Validate("Lot Specific Tracking", true);
        ItemTrackingCode.Modify(true);
        LibraryInventory.CreateTrackedItem(Item, LibraryUtility.GetGlobalNoSeriesCode(), '', ItemTrackingCode.Code);
        exit(Item."No.");
    end;

    local procedure VerifySalesLineWithTrackedQty(SalesHeader: Record "Sales Header"; ExpectedQty: Decimal)
    var
        SalesLine: Record "Sales Line";
    begin
        SalesLine.SetRange("Document Type", SalesHeader."Document Type");
        SalesLine.SetRange("Document No.", SalesHeader."No.");
        SalesLine.SetRange(Type, SalesLine.Type::Item);
        SalesLine.FindFirst();
        SalesLine.TestField(Quantity, ExpectedQty);
        LibraryInventory.VerifyReservationEntryWithLotExists(
          DATABASE::"Sales Line", SalesHeader."Document Type".AsInteger(),
          SalesHeader."No.", SalesLine."Line No.", SalesLine."No.", SalesLine.Quantity);
    end;

    local procedure CheckCommentsOnCreditLine(SalesHeaderCorrection: Record "Sales Header")
    var
        SalesLine: Record "Sales Line";
        SalesLineCount: Integer;
    begin
        SalesLine.SetRange("Document Type", SalesLine."Document Type"::"Credit Memo");
        SalesLine.SetRange("Document No.", SalesHeaderCorrection."No.");
        SalesLine.SetFilter(Type, '%1', SalesLine.Type::" ");
        SalesLineCount := SalesLine.Count();
        Assert.AreEqual(2, SalesLineCount, CommentCountErr);
    end;

    local procedure GetPostedInvoice(var SalesInvoiceHeader: Record "Sales Invoice Header"; var SalesHeader: Record "Sales Header")
    begin
        SalesInvoiceHeader.SetRange("Order No.", SalesHeader."No.");
        SalesInvoiceHeader.FindFirst();
    end;

    local procedure CreateSerialItemWithInventory(var Item: Record Item; var SerialNos: array[5] of Code[50])
    var
        ItemJournalLine: Record "Item Journal Line";
        ReservationEntry: Record "Reservation Entry";
        Index: Integer;
    begin
        LibraryItemTracking.CreateSerialItem(Item);
        LibraryInventory.CreateItemJournalLineInItemTemplate(ItemJournalLine, Item."No.", '', '', ArrayLen(SerialNos));
        for Index := 1 to ArrayLen(SerialNos) do begin
            SerialNos[Index] := LibraryUtility.GenerateGUID();
            LibraryItemTracking.CreateItemJournalLineItemTracking(ReservationEntry, ItemJournalLine, SerialNos[Index], '', 1);
        end;
        LibraryInventory.PostItemJournalLine(ItemJournalLine."Journal Template Name", ItemJournalLine."Journal Batch Name");
    end;

    local procedure CreateAndPostSalesOrderWithSerialNos(var SalesHeader: Record "Sales Header"; var SalesLine: Record "Sales Line"; var SalesInvoiceHeader: Record "Sales Invoice Header"; ItemNo: Code[20]; SerialNos: array[5] of Code[50])
    var
        ReservationEntry: Record "Reservation Entry";
        Index: Integer;
    begin
        LibrarySales.CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::Order, LibrarySales.CreateCustomerNo());
        LibrarySales.CreateSalesLineWithUnitPrice(SalesLine, SalesHeader, ItemNo, 10, 2 * ArrayLen(SerialNos));
        SalesLine.Validate("Qty. to Ship", ArrayLen(SerialNos));
        SalesLine.Modify(true);
        for Index := 1 to ArrayLen(SerialNos) do
            LibraryItemTracking.CreateSalesOrderItemTracking(ReservationEntry, SalesLine, SerialNos[Index], '', 1);
        SalesInvoiceHeader.Get(LibrarySales.PostSalesDocument(SalesHeader, true, true));
    end;

    local procedure FindSalesItemLine(var SalesLine: Record "Sales Line"; SalesHeader: Record "Sales Header")
    begin
        SalesLine.SetRange("Document Type", SalesHeader."Document Type");
        SalesLine.SetRange("Document No.", SalesHeader."No.");
        SalesLine.SetRange(Type, SalesLine.Type::Item);
        SalesLine.FindFirst();
    end;

    local procedure KeepFirstSerialNosOnSalesDocument(SalesHeader: Record "Sales Header"; SerialNos: array[5] of Code[50]; KeepCount: Integer)
    var
        SalesLine: Record "Sales Line";
        ReservationEntry: Record "Reservation Entry";
        Index: Integer;
    begin
        FindSalesItemLine(SalesLine, SalesHeader);
        ReservationEntry.SetSourceFilter(Database::"Sales Line", SalesLine."Document Type".AsInteger(), SalesLine."Document No.", SalesLine."Line No.", false);
        for Index := KeepCount + 1 to ArrayLen(SerialNos) do begin
            ReservationEntry.SetRange("Serial No.", SerialNos[Index]);
            ReservationEntry.DeleteAll();
        end;
        SalesLine.Validate(Quantity, KeepCount);
        SalesLine.Modify(true);
    end;

    local procedure RemoveLotFromSalesDocument(SalesHeader: Record "Sales Header"; LotNo: Code[50]; NewQuantity: Decimal)
    var
        SalesLine: Record "Sales Line";
        ReservationEntry: Record "Reservation Entry";
    begin
        FindSalesItemLine(SalesLine, SalesHeader);
        ReservationEntry.SetSourceFilter(Database::"Sales Line", SalesLine."Document Type".AsInteger(), SalesLine."Document No.", SalesLine."Line No.", false);
        ReservationEntry.SetRange("Lot No.", LotNo);
        ReservationEntry.DeleteAll();
        SalesLine.Validate(Quantity, NewQuantity);
        SalesLine.Modify(true);
    end;

    local procedure VerifyReopenedSerialNosOnSalesLine(SalesLine: Record "Sales Line"; SerialNos: array[5] of Code[50]; ExpectedCount: Integer)
    var
        ReservationEntry: Record "Reservation Entry";
        Index: Integer;
    begin
        ReservationEntry.SetSourceFilter(Database::"Sales Line", SalesLine."Document Type".AsInteger(), SalesLine."Document No.", SalesLine."Line No.", false);
        Assert.AreEqual(ExpectedCount, ReservationEntry.Count(), StrSubstNo(ReopenedItemTrackingErr, GetReopenedItemTracking(ReservationEntry)));
        for Index := 1 to ExpectedCount do begin
            ReservationEntry.SetRange("Serial No.", SerialNos[Index]);
            Assert.RecordCount(ReservationEntry, 1);
        end;
    end;

    local procedure VerifyReopenedLotOnSalesLine(SalesLine: Record "Sales Line"; LotNo: Code[50]; ExpectedQuantity: Decimal)
    var
        ReservationEntry: Record "Reservation Entry";
    begin
        ReservationEntry.SetSourceFilter(Database::"Sales Line", SalesLine."Document Type".AsInteger(), SalesLine."Document No.", SalesLine."Line No.", false);
        Assert.AreEqual(1, ReservationEntry.Count(), StrSubstNo(ReopenedItemTrackingErr, GetReopenedItemTracking(ReservationEntry)));
        ReservationEntry.FindFirst();
        Assert.AreEqual(LotNo, ReservationEntry."Lot No.", StrSubstNo(ReopenedItemTrackingErr, GetReopenedItemTracking(ReservationEntry)));
        Assert.AreEqual(-ExpectedQuantity, ReservationEntry."Quantity (Base)", StrSubstNo(ReopenedItemTrackingErr, GetReopenedItemTracking(ReservationEntry)));
    end;

    local procedure GetReopenedItemTracking(var ReservationEntry: Record "Reservation Entry") ReopenedItemTracking: Text
    begin
        if ReservationEntry.FindSet() then
            repeat
                ReopenedItemTracking += StrSubstNo('%1%2 (%3); ', ReservationEntry."Serial No.", ReservationEntry."Lot No.", ReservationEntry."Quantity (Base)");
            until ReservationEntry.Next() = 0;
    end;

    local procedure InvoiceSalesOrderLines(var SalesHeader: Record "Sales Header"; var SalesLine: array[2] of Record "Sales Line"; QtyToInvoice: Decimal): Code[20]
    var
        Index: Integer;
    begin
        for Index := 1 to ArrayLen(SalesLine) do begin
            SalesLine[Index].Find();
            SalesLine[Index].Validate("Qty. to Ship", 0);
            SalesLine[Index].Validate("Qty. to Invoice", QtyToInvoice);
            SalesLine[Index].Modify(true);
        end;
        SalesHeader.Find();
        exit(LibrarySales.PostSalesDocument(SalesHeader, false, true));
    end;

    local procedure VerifyInvoicesShareShipmentEntry(SalesInvoiceHeader: array[2] of Record "Sales Invoice Header"; SalesLine: Record "Sales Line")
    var
        SalesInvoiceLine: Record "Sales Invoice Line";
        TempItemLedgerEntry: Record "Item Ledger Entry" temporary;
        EntryNos: array[2] of Integer;
        Index: Integer;
    begin
        for Index := 1 to ArrayLen(SalesInvoiceHeader) do begin
            SalesInvoiceLine.SetRange("Document No.", SalesInvoiceHeader[Index]."No.");
            SalesInvoiceLine.SetRange("Order Line No.", SalesLine."Line No.");
            SalesInvoiceLine.FindFirst();
            TempItemLedgerEntry.DeleteAll();
            SalesInvoiceLine.GetItemLedgEntries(TempItemLedgerEntry, false);
            Assert.RecordCount(TempItemLedgerEntry, 1);
            TempItemLedgerEntry.FindFirst();
            EntryNos[Index] := TempItemLedgerEntry."Entry No.";
        end;
        Assert.AreEqual(EntryNos[1], EntryNos[2], SharedShipmentEntryErr);
    end;

    local procedure PostCorrectiveCrMemoAndUpdateOrder(var SalesInvoiceHeader: Record "Sales Invoice Header")
    var
        CreditMemoHeader: Record "Sales Header";
        CorrectPostedSalesInvoice: Codeunit "Correct Posted Sales Invoice";
    begin
        CorrectPostedSalesInvoice.CreateCreditMemoCopyDocument(SalesInvoiceHeader, CreditMemoHeader);
        LibrarySales.PostSalesDocument(CreditMemoHeader, true, true);
        CreditMemoHeader.UpdateSalesOrderLineIfExist();
    end;

    local procedure VerifyOrderLineTrackingForLot(SalesLine: Record "Sales Line"; LotNo: Code[50]; ExpectedHandledQty: Decimal; ShippedQty: Decimal)
    var
        TrackingSpecification: Record "Tracking Specification";
        ReservationEntry: Record "Reservation Entry";
        TrackingState: Text;
    begin
        SalesLine.Find();
        TrackingState := GetOrderLineTrackingState(SalesLine);
        Assert.AreEqual(ExpectedHandledQty, SalesLine."Quantity Shipped", StrSubstNo(OrderLineTrackingErr, SalesLine.FieldCaption("Quantity Shipped"), TrackingState));
        Assert.AreEqual(ExpectedHandledQty, SalesLine."Quantity Invoiced", StrSubstNo(OrderLineTrackingErr, SalesLine.FieldCaption("Quantity Invoiced"), TrackingState));

        TrackingSpecification.SetSourceFilter(Database::"Sales Line", SalesLine."Document Type".AsInteger(), SalesLine."Document No.", SalesLine."Line No.", false);
        TrackingSpecification.SetRange("Lot No.", LotNo);
        TrackingSpecification.CalcSums("Quantity Handled (Base)", "Quantity Invoiced (Base)");
        Assert.AreEqual(ExpectedHandledQty, Abs(TrackingSpecification."Quantity Handled (Base)"), StrSubstNo(OrderLineTrackingErr, TrackingSpecification.FieldCaption("Quantity Handled (Base)"), TrackingState));
        Assert.AreEqual(ExpectedHandledQty, Abs(TrackingSpecification."Quantity Invoiced (Base)"), StrSubstNo(OrderLineTrackingErr, TrackingSpecification.FieldCaption("Quantity Invoiced (Base)"), TrackingState));

        ReservationEntry.SetSourceFilter(Database::"Sales Line", SalesLine."Document Type".AsInteger(), SalesLine."Document No.", SalesLine."Line No.", false);
        ReservationEntry.SetRange("Lot No.", LotNo);
        ReservationEntry.CalcSums("Quantity (Base)");
        Assert.AreEqual(ShippedQty - ExpectedHandledQty, Abs(ReservationEntry."Quantity (Base)"), StrSubstNo(OrderLineTrackingErr, ReservationEntry.FieldCaption("Quantity (Base)"), TrackingState));
        ReservationEntry.SetFilter("Lot No.", '<>%1', LotNo);
        Assert.RecordIsEmpty(ReservationEntry);
    end;

    local procedure GetOrderLineTrackingState(SalesLine: Record "Sales Line") TrackingState: Text
    var
        TrackingSpecification: Record "Tracking Specification";
        ReservationEntry: Record "Reservation Entry";
    begin
        TrackingSpecification.SetSourceFilter(Database::"Sales Line", SalesLine."Document Type".AsInteger(), SalesLine."Document No.", SalesLine."Line No.", false);
        if TrackingSpecification.FindSet() then
            repeat
                TrackingState += StrSubstNo(HandledTrackingStateTok, TrackingSpecification."Entry No.", TrackingSpecification."Lot No.", TrackingSpecification."Quantity (Base)", TrackingSpecification."Quantity Handled (Base)", TrackingSpecification."Quantity Invoiced (Base)");
            until TrackingSpecification.Next() = 0;
        ReservationEntry.SetSourceFilter(Database::"Sales Line", SalesLine."Document Type".AsInteger(), SalesLine."Document No.", SalesLine."Line No.", false);
        if ReservationEntry.FindSet() then
            repeat
                TrackingState += StrSubstNo(OpenTrackingStateTok, ReservationEntry."Lot No.", ReservationEntry."Quantity (Base)");
            until ReservationEntry.Next() = 0;
    end;

    [ModalPageHandler]
    [Scope('OnPrem')]
    procedure NoSeriesListModalPageHandler(var NoSeriesList: TestPage "No. Series")
    begin
        NoSeriesList.FILTER.SetFilter(Code, LibraryVariableStorage.DequeueText());
        NoSeriesList.OK().Invoke();
    end;

    [ModalPageHandler]
    [Scope('OnPrem')]
    procedure AssignLotItemTrackingPageHandler(var ItemTrackingLines: TestPage "Item Tracking Lines")
    begin
        ItemTrackingLines."Assign Lot No.".Invoke();
        ItemTrackingLines.OK().Invoke();
    end;

    [ModalPageHandler]
    procedure SetLotItemWithQtyToHandleTrackingPageHandler(var ItemTrackingLines: TestPage "Item Tracking Lines")
    begin
        ItemTrackingLines."Lot No.".SetValue(LibraryVariableStorage.DequeueText());
        ItemTrackingLines."Quantity (Base)".SetValue(LibraryVariableStorage.DequeueDecimal());
        ItemTrackingLines."Qty. to Handle (Base)".SetValue(LibraryVariableStorage.DequeueDecimal());
        ItemTrackingLines.OK().Invoke();
    end;

    [ModalPageHandler]
    procedure SetOrVerifyLotItemTrackingLinesModalPageHandler(var ItemTrackingLines: TestPage "Item Tracking Lines")
    begin
        case LibraryVariableStorage.DequeueInteger() of
            ItemTrackingMode::"Assign Lot":
                begin
                    ItemTrackingLines."Lot No.".SetValue(LibraryVariableStorage.DequeueText());
                    ItemTrackingLines."Quantity (Base)".SetValue(LibraryVariableStorage.DequeueDecimal());
                    ItemTrackingLines."Qty. to Handle (Base)".SetValue(LibraryVariableStorage.DequeueDecimal());
                    ItemTrackingLines."Qty. to Invoice (Base)".SetValue(LibraryVariableStorage.DequeueDecimal());
                end;
            ItemTrackingMode::"Verify Lot":
                begin
                    ItemTrackingLines.Filter.SetFilter("Lot No.", LibraryVariableStorage.DequeueText());
                    ItemTrackingLines."Quantity (Base)".AssertEquals(LibraryVariableStorage.DequeueDecimal());
                    ItemTrackingLines."Qty. to Handle (Base)".AssertEquals(LibraryVariableStorage.DequeueDecimal());
                    ItemTrackingLines."Qty. to Invoice (Base)".AssertEquals(LibraryVariableStorage.DequeueDecimal());
                end;
        end;
        ItemTrackingLines.OK().Invoke();
    end;

    [ConfirmHandler]
    procedure ConfirmHandler(Question: Text; var Reply: Boolean)
    begin
        WasConfirmShown := true;
        Reply := true;
    end;
}
