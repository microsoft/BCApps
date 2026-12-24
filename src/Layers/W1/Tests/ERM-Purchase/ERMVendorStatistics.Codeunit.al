codeunit 134334 "ERM Vendor Statistics"
{
    Subtype = Test;
    TestPermissions = Disabled;
    Permissions = tabledata "Purch. Inv. Header" = R;

    trigger OnRun()
    begin
        // [FEATURE] [Vendor] [Statistics] [UI]
        IsInitialized := false;
    end;

    var
        Assert: Codeunit Assert;
        LibraryTestInitialize: Codeunit "Library - Test Initialize";
        LibraryERM: Codeunit "Library - ERM";
        LibraryPurchase: Codeunit "Library - Purchase";
        LibraryInventory: Codeunit "Library - Inventory";
        LibraryRandom: Codeunit "Library - Random";
        LibraryUtility: Codeunit "Library - Utility";
        LibraryVariableStorage: Codeunit "Library - Variable Storage";
        IsInitialized: Boolean;
        OverDueBalanceErr: Label 'Vendor OverDue Balance is not correct';
        FieldIsNotHiddenErr: Label 'Field is hidden';
        MatchedPurchasesTotalErr: Label 'The vendor total must include matched purchases only once and retain unmatched amounts.';
        NoInvoiceQueryCountGrowthErr: Label 'No-invoice SQL count must not grow with unrelated orders: 10 orders = %1, 1000 orders = %2.', Comment = '%1 = SQL statement count for 10 orders, %2 = SQL statement count for 1000 orders';
        SparseMatchQueryCountGrowthErr: Label 'Sparse-match SQL count must not grow with unrelated orders: 10 orders = %1, 1000 orders = %2.', Comment = '%1 = SQL statement count for 10 orders, %2 = SQL statement count for 1000 orders';
        MatchingCalculationDurationErr: Label 'Matching calculation must finish within five seconds for up to 1000 orders. Actual duration: %1.', Comment = '%1 = Calculation duration';
        ReceiptDependentAmountErr: Label 'The receipt-dependent amount must be unavailable.';
        UnavailableAmountRetainedErr: Label 'An unavailable calculation must not retain an earlier amount.';
        ReceiptReadPermissionErr: Label 'Vendor-view users must not have purchase receipt line read permission.';
        NoInvoiceReceiptReadErr: Label 'Without eligible invoices the calculation must not read purchase receipts.';
        UnavailableMatchedAmountErr: Label 'The unavailable matched amount must not be displayed as zero.';
        IncompleteTotalDisplayedErr: Label 'An incomplete total must not be displayed.';
        MatchedAmountExplanationErr: Label 'The unavailable matched amount must be explained.';
        TotalAmountExplanationErr: Label 'The unavailable total must be explained.';
        AmountUnavailableTxt: Label 'Not available';
        VendorTotalUnavailableErr: Label 'The vendor total cannot be calculated';
        PurchaseLineReadPermissionErr: Label 'The user must retain purchase line read permission.';
        TotalMustBeUnavailableErr: Label 'The total must be unavailable.';
        StatisticsTotalMustBeHiddenErr: Label 'The unavailable statistics total must be hidden.';
        MatchedAmountMustBeHiddenErr: Label 'The unavailable matched amount must be hidden.';
        FactBoxTotalMustBeHiddenErr: Label 'The unavailable FactBox total must be hidden.';
        MatchingSqlBudgetErr: Label 'Matching used %1 SQL statements for 1,000 unmatched invoice lines, compared with %2 for 10.', Comment = '%1 = SQL statements for 1,000 lines, %2 = SQL statements for 10 lines';

    [Test]
    [Scope('OnPrem')]
    procedure VendorStatisticsBeforeRelease()
    var
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        BalanceLCY: Decimal;
        OutstandingOrdersLCY: Decimal;
        AmtRcdNotInvoicedLCY: Decimal;
        TotalAmountLCY: Decimal;
        BalanceDueLCY: Decimal;
    begin
        // [SCENARIO] Create Purchase Order and Verify Vendor Statistics before Release and Post.
        Initialize();

        // [WHEN] Create Purchase Header and Line.
        CreatePurchaseHeader(PurchaseHeader);
        CreatePurchaseLine(PurchaseHeader, PurchaseLine);
        BalanceLCY := 0;  // Value is important here.
        OutstandingOrdersLCY := PurchaseLine."Outstanding Amount (LCY)";
        AmtRcdNotInvoicedLCY := 0;
        TotalAmountLCY := PurchaseLine."Outstanding Amount (LCY)";
        BalanceDueLCY := 0;

        // [THEN] Check Balance (LCY), Outstanding Orders (LCY), TotalAmountLCY, BalanceLCY, BalanceDueLCY on Vendor Statistics page.
        VerifyVendorStatistics(
          PurchaseHeader."Buy-from Vendor No.", BalanceLCY, OutstandingOrdersLCY, AmtRcdNotInvoicedLCY, TotalAmountLCY, BalanceDueLCY);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure VendorStatisticsAfterRelease()
    var
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        BalanceLCY: Decimal;
        OutstandingOrdersLCY: Decimal;
        AmtRcdNotInvoicedLCY: Decimal;
        TotalAmountLCY: Decimal;
        BalanceDueLCY: Decimal;
    begin
        // [SCENARIO] Create Purchase Order and Verify Vendor Statistics after Release.
        Initialize();

        // [GIVEN] Create Purchase Header and Line.
        CreatePurchaseHeader(PurchaseHeader);
        CreatePurchaseLine(PurchaseHeader, PurchaseLine);

        // [WHEN] Release Purchase Order.
        LibraryPurchase.ReleasePurchaseDocument(PurchaseHeader);
        BalanceLCY := 0;   // Value is important here.
        OutstandingOrdersLCY := PurchaseLine."Outstanding Amount (LCY)";
        AmtRcdNotInvoicedLCY := 0;
        TotalAmountLCY := PurchaseLine."Outstanding Amount (LCY)";
        BalanceDueLCY := 0;

        // [THEN] Check Balance (LCY), Outstanding Orders (LCY), TotalAmountLCY, BalanceLCY, BalanceDueLCY on Vendor Statistics page.
        VerifyVendorStatistics(
          PurchaseHeader."Buy-from Vendor No.", BalanceLCY, OutstandingOrdersLCY, AmtRcdNotInvoicedLCY, TotalAmountLCY, BalanceDueLCY);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure VendorStatisticsAfterReceive()
    var
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        BalanceLCY: Decimal;
        OutstandingOrdersLCY: Decimal;
        AmtRcdNotInvoicedLCY: Decimal;
        TotalAmountLCY: Decimal;
        BalanceDueLCY: Decimal;
    begin
        // [SCENARIO] Create Purchase Order and Verify Vendor Statistics after only Receive.
        Initialize();

        // [GIVEN] Create Purchase Header and Line.
        CreatePurchaseHeader(PurchaseHeader);
        CreatePurchaseLine(PurchaseHeader, PurchaseLine);

        // [GIVEN] Release Purchase Order.
        LibraryPurchase.ReleasePurchaseDocument(PurchaseHeader);

        // [WHEN] Receive Purchase Order as Receive.
        LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, false);
        BalanceLCY := 0;   // Value is important here.
        OutstandingOrdersLCY := 0;
        AmtRcdNotInvoicedLCY := PurchaseLine."Outstanding Amount (LCY)";
        TotalAmountLCY := PurchaseLine."Outstanding Amount (LCY)";
        BalanceDueLCY := 0;

        // [THEN] Check Balance (LCY), Outstanding Orders (LCY), TotalAmountLCY, BalanceLCY, BalanceDueLCY on Vendor Statistics page.
        VerifyVendorStatistics(
          PurchaseHeader."Buy-from Vendor No.", BalanceLCY, OutstandingOrdersLCY, AmtRcdNotInvoicedLCY, TotalAmountLCY, BalanceDueLCY);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure VendorStatisticsAfterPost()
    var
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        BalanceLCY: Decimal;
        OutstandingOrdersLCY: Decimal;
        AmtRcdNotInvoicedLCY: Decimal;
        TotalAmountLCY: Decimal;
        BalanceDueLCY: Decimal;
        OldWorkDate: Date;
    begin
        // [SCENARIO] Create Purchase Order and Verify Vendor Statistics after Post.
        Initialize();

        // [GIVEN] Create Purchase Header and Line.
        CreatePurchaseHeader(PurchaseHeader);
        CreatePurchaseLine(PurchaseHeader, PurchaseLine);

        // [GIVEN] Release Purchase Order.
        OldWorkDate := WorkDate();  // Need to preserve Old WorkDate.
        WorkDate := CalcDate(StrSubstNo('<%1D>', LibraryRandom.RandInt(10)), WorkDate());
        LibraryPurchase.ReleasePurchaseDocument(PurchaseHeader);
        BalanceLCY := PurchaseLine."Outstanding Amount (LCY)";
        OutstandingOrdersLCY := 0;   // Value is important here.
        AmtRcdNotInvoicedLCY := 0;
        TotalAmountLCY := PurchaseLine."Outstanding Amount (LCY)";
        BalanceDueLCY := PurchaseLine."Outstanding Amount (LCY)";

        // [WHEN] Post Purchase Order as Receive and Invoice.
        LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, true);

        // [THEN] Check Balance (LCY), Outstanding Orders (LCY), TotalAmountLCY, BalanceLCY, BalanceDueLCY on Vendor Statistics page.
        VerifyVendorStatistics(
          PurchaseHeader."Buy-from Vendor No.", BalanceLCY, OutstandingOrdersLCY, AmtRcdNotInvoicedLCY, TotalAmountLCY, BalanceDueLCY);

        // Tear Down: Restore Old WorkDate.
        WorkDate := OldWorkDate;
    end;

    [Test]
    [Scope('OnPrem')]
    procedure CheckFilterOnVendStatsByCurrLinesFromVendList()
    var
        Currency: Record Currency;
        Vendor: Record Vendor;
        VendStatsByCurrLines: TestPage "Vend. Stats. by Curr. Lines";
        BalanceLCY: Decimal;
        BalanceFCY: Decimal;
    begin
        // [SCENARIO] Test that while opening the page VendStatsByCurrLines from the Vendor list, proper filter can be applied on that page.
        Initialize();

        // [GIVEN] Create Vendor and Purchase Document with or without currency and post it.
        LibraryPurchase.CreateVendor(Vendor);
        BalanceLCY := CreateAndPostPurchaseDocument(Vendor."No.", '');
        FindCurrency(Currency);
        BalanceFCY := CreateAndPostPurchaseDocument(Vendor."No.", Currency.Code);

        // [WHEN] Invoke page VendStatsByCurrLines from Vendor list page.
        InvokeVendStatsByCurrLinesFromVendorList(VendStatsByCurrLines, Vendor."No.");

        // [THEN] Verfiy that proper filter can be applied on the page VendStatsByCurrLines and also verified the field Vendor Balance.
        VerifyFiltersOnVendStatsByCurrLinesPage(VendStatsByCurrLines, '', BalanceLCY);
        VerifyFiltersOnVendStatsByCurrLinesPage(VendStatsByCurrLines, Currency.Code, BalanceFCY);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure CheckFilterOnVendStatsByCurrLinesFromVendCard()
    var
        Vendor: Record Vendor;
        Currency: Record Currency;
        VendStatsByCurrLines: TestPage "Vend. Stats. by Curr. Lines";
        BalanceLCY: Decimal;
        BalanceFCY: Decimal;
    begin
        // [SCENARIO] Test that while opening the page VendStatsByCurrLines from the Vendor card, proper filter can be applied on that page.
        Initialize();

        // [GIVEN] Create Vendor and Purchase Document with or without currency and post it.
        LibraryPurchase.CreateVendor(Vendor);
        BalanceLCY := CreateAndPostPurchaseDocument(Vendor."No.", '');
        FindCurrency(Currency);
        BalanceFCY := CreateAndPostPurchaseDocument(Vendor."No.", Currency.Code);

        // [WHEN] Invoke page VendStatsByCurrLines from Vendor card page.
        InvokeVendStatsByCurrLinesFromVendorCard(VendStatsByCurrLines, Vendor."No.");

        // [THEN] Verfiy that proper filter can be applied on the page VendStatsByCurrLines and also verified the field Vendor Balance.
        VerifyFiltersOnVendStatsByCurrLinesPage(VendStatsByCurrLines, '', BalanceLCY);
        VerifyFiltersOnVendStatsByCurrLinesPage(VendStatsByCurrLines, Currency.Code, BalanceFCY);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure CheckOverDueBalanceForVendor()
    var
        Vendor: Record Vendor;
        OldWorkDate: Date;
        InvoiceAmountLCY: Decimal;
        PaymentAmountLCY: Decimal;
    begin
        // [FEATURE] [UT]
        // [SCENARIO 210533] Check Over Due Balance on Customer after changing Work date greater than Payment Date.
        Initialize();

        // [GIVEN] Post Sales Invoice and make partial payment.
        LibraryPurchase.CreateVendor(Vendor);
        InvoiceAmountLCY := CreateAndPostPurchaseDocument(Vendor."No.", '');
        PaymentAmountLCY := PostPartialPaymentForVendor(Vendor."No.", InvoiceAmountLCY);

        // [WHEN] Change Work date after Posting Payment.
        OldWorkDate := WorkDate();
        WorkDate := CalcDate(StrSubstNo('<%1D>', LibraryRandom.RandInt(10)), WorkDate());

        // [THEN] Verifing Over Due Balance on Vendor Statistics.
        Assert.AreEqual(Vendor.CalcOverDueBalance(), Round(InvoiceAmountLCY - PaymentAmountLCY), OverDueBalanceErr);

        // Tear Down: Restore Old WorkDate.
        WorkDate := OldWorkDate;
    end;

    [Test]
    [Scope('OnPrem')]
    procedure VendorStatisticsFactBoxWithPayToVendorNoBlank()
    var
        Vendor: Record Vendor;
        PurchaseHeader: Record "Purchase Header";
        PurchaseOrderCard: TestPage "Purchase Order";
    begin
        // [SCENARIO 122259] Vendor Statistics Fact Box shows "Vendor.No." data in Purchase Order Card if Pay-to Vendor No. is blank
        Initialize();

        // [GIVEN] Vendor "X" with blank "Pay-to Vendor No."
        LibraryPurchase.CreateVendor(Vendor);
        Vendor.Validate("Pay-to Vendor No.", '');
        Vendor.Modify(true);

        // [GIVEN] Purchase Order for Vendor "X"
        LibraryPurchase.CreatePurchHeader(PurchaseHeader, PurchaseHeader."Document Type"::Order, Vendor."No.");

        // [WHEN] Open Purchase Order Card
        PurchaseOrderCard.OpenView();
        PurchaseOrderCard.GotoRecord(PurchaseHeader);

        // [THEN] Vendor Statistics Fact Box is opened for "Vendor.No." = 'X'
        PurchaseOrderCard.Control1904651607."No.".AssertEquals(Vendor."No.");
    end;

    [Test]
    [Scope('OnPrem')]
    procedure VendorStatisticsFactBoxWithPayToVendorNoNotBlank()
    var
        Vendor: Record Vendor;
        PurchaseHeader: Record "Purchase Header";
        PurchaseOrderCard: TestPage "Purchase Order";
    begin
        // [SCENARIO 122259] Vendor Statistics Fact Box shows "Pay-to Vendor No." data in Purchase Order Card if Pay-to Vendor No. is not blank
        Initialize();

        // [GIVEN] Vendor "X" with "Pay-to Vendor No." = Y
        LibraryPurchase.CreateVendor(Vendor);
        Vendor.Validate("Pay-to Vendor No.", LibraryPurchase.CreateVendorNo());
        Vendor.Modify(true);

        // [GIVEN] Purchase Order for Vendor "X"
        LibraryPurchase.CreatePurchHeader(PurchaseHeader, PurchaseHeader."Document Type"::Order, Vendor."No.");

        // [WHEN] Open Purchase Order Card
        PurchaseOrderCard.OpenView();
        PurchaseOrderCard.GotoRecord(PurchaseHeader);

        // [THEN] Vendor Statistics Fact Box is opened for "Pay-to Vendor No." = 'Y'
        PurchaseOrderCard.Control1904651607."No.".AssertEquals(Vendor."Pay-to Vendor No.");
    end;

    [Test]
    [Scope('OnPrem')]
    procedure DrillDownOnBalanceFromList()
    var
        Vendor: Record Vendor;
        VendorLedgerEntry: Record "Vendor Ledger Entry";
        VendorList: TestPage "Vendor List";
        VendorLedgerEntries: TestPage "Vendor Ledger Entries";
    begin
        Initialize();

        // [GIVEN] Setup new Vendor with a vendor ledger entry
        LibraryPurchase.CreateVendor(Vendor);
        CreateBasicVendorLedgerEntry(VendorLedgerEntry, Vendor."No.");

        // [WHEN] The user drills down on Balance (LCY) field from Vendor List
        VendorList.OpenView();
        VendorList.GotoRecord(Vendor);
        VendorLedgerEntries.Trap();
        VendorList."Balance (LCY)".DrillDown();

        // [THEN] Vendor Ledger Entries window opens, showing the ledger entries for the selected vendor
        VendorLedgerEntries.First();
        Assert.AreEqual(VendorLedgerEntry."Entry No.", VendorLedgerEntries."Entry No.".AsInteger(), '');
        Assert.IsFalse(VendorLedgerEntries.Next(), '');
        VendorLedgerEntries.Close();
        VendorList.Close();
    end;

    [Test]
    [Scope('OnPrem')]
    procedure DrillDownOnBalanceFromCard()
    var
        Vendor: Record Vendor;
        VendorLedgerEntry: Record "Vendor Ledger Entry";
        VendorCard: TestPage "Vendor Card";
        VendorLedgerEntries: TestPage "Vendor Ledger Entries";
    begin
        Initialize();

        // [GIVEN] Setup new Customer with a customer ledger entry
        LibraryPurchase.CreateVendor(Vendor);
        CreateBasicVendorLedgerEntry(VendorLedgerEntry, Vendor."No.");

        // [WHEN] The user drills down on Balance (LCY) field from Vendor Card
        VendorCard.OpenView();
        VendorCard.GotoRecord(Vendor);
        VendorLedgerEntries.Trap();
        VendorCard."Balance (LCY)".DrillDown();

        // [THEN] Vendor Ledger Entries window opens, showing the ledger entries for the selected vendor
        VendorLedgerEntries.First();
        Assert.AreEqual(VendorLedgerEntry."Entry No.", VendorLedgerEntries."Entry No.".AsInteger(), '');
        Assert.IsFalse(VendorLedgerEntries.Next(), '');
        VendorLedgerEntries.Close();
        VendorCard.Close();
    end;

    [Test]
    [Scope('OnPrem')]
    procedure DrillDownOnBalanceDueFromList()
    var
        Vendor: Record Vendor;
        VendorLedgerEntry: Record "Vendor Ledger Entry";
        VendorList: TestPage "Vendor List";
        VendorLedgerEntries: TestPage "Vendor Ledger Entries";
    begin
        // [SCENARIO 258948] When Drill Down on Balance Due (LCY) is called from Vendor List, Due Date filter on opened Vendor Ledger Entries Page = Date Filter.
        Initialize();

        // [GIVEN] Setup new Vendor with a vendor ledger entry
        LibraryPurchase.CreateVendor(Vendor);
        CreateBasicVendorLedgerEntry(VendorLedgerEntry, Vendor."No.");
        VendorLedgerEntry.Validate("Due Date", LibraryRandom.RandDate(100));
        VendorLedgerEntry.Modify(true);

        // [WHEN] The user drills down on Balance Due (LCY) field from Vendor List
        VendorList.OpenView();
        VendorLedgerEntries.Trap();
        VendorList.FILTER.SetFilter("Date Filter", Format(VendorLedgerEntry."Due Date"));
        VendorList.GotoRecord(Vendor);
        VendorList."Balance Due (LCY)".DrillDown();

        // [THEN] Vendor Ledger Entries window opens, Due Date filter = Date Filter from Customer List.
        Assert.AreEqual(VendorList.FILTER.GetFilter("Date Filter"), VendorLedgerEntries.FILTER.GetFilter("Due Date"), '');

        // [THEN] Vendor Ledger Entries window opens, showing the ledger entries for the selected vendor
        VendorLedgerEntries.First();
        Assert.AreEqual(VendorLedgerEntry."Entry No.", VendorLedgerEntries."Entry No.".AsInteger(), '');
        Assert.IsFalse(VendorLedgerEntries.Next(), '');

        // Tear down.
        VendorLedgerEntries.Close();
        VendorList.Close();
    end;

    [Test]
    [Scope('OnPrem')]
    procedure DrillDownOnBalanceDueFromCard()
    var
        Vendor: Record Vendor;
        VendorLedgerEntry: Record "Vendor Ledger Entry";
        VendorCard: TestPage "Vendor Card";
        VendorLedgerEntries: TestPage "Vendor Ledger Entries";
    begin
        // [SCENARIO 258948] When Drill Down on Balance Due (LCY) is called from Vendor Card, Due Date filter on opened Vendor Ledger Entries Page = Date Filter.
        Initialize();

        // [GIVEN] Setup new Customer with a customer ledger entry
        LibraryPurchase.CreateVendor(Vendor);
        CreateBasicVendorLedgerEntry(VendorLedgerEntry, Vendor."No.");
        VendorLedgerEntry.Validate("Due Date", LibraryRandom.RandDate(100));
        VendorLedgerEntry.Modify(true);

        // [WHEN] The user drills down on Balance Due (LCY) field from Vendor Card
        VendorCard.OpenView();
        VendorLedgerEntries.Trap();
        VendorCard.FILTER.SetFilter("Date Filter", Format(VendorLedgerEntry."Due Date"));
        VendorCard.GotoRecord(Vendor);
        VendorCard."Balance Due (LCY)".DrillDown();

        // [THEN] Vendor Ledger Entries window opens, Due Date filter = Date Filter from Customer List.
        Assert.AreEqual(VendorCard.FILTER.GetFilter("Date Filter"), VendorLedgerEntries.FILTER.GetFilter("Due Date"), '');

        // [THEN] Vendor Ledger Entries window opens, showing the ledger entries for the selected vendor
        VendorLedgerEntries.First();
        Assert.AreEqual(VendorLedgerEntry."Entry No.", VendorLedgerEntries."Entry No.".AsInteger(), '');
        Assert.IsFalse(VendorLedgerEntries.Next(), '');

        // Tear down.
        VendorLedgerEntries.Close();
        VendorCard.Close();
    end;

    [Test]
    [Scope('OnPrem')]
    procedure UT_VendBalanceByDateFilter()
    var
        Vendor: Record Vendor;
        DetailedVendorLedgEntry: Record "Detailed Vendor Ledg. Entry";
        NewDate: Date;
        TotalAmount: Decimal;
    begin
        // [FEATURE] [UT]
        // [SCENARIO 217425] Flow field "Balance" of Vendor does not depend on flow filter "Date Filter"

        Initialize();
        LibraryPurchase.CreateVendor(Vendor);
        MockDtldVendLedgEntry(DetailedVendorLedgEntry, Vendor."No.", WorkDate(), WorkDate());
        TotalAmount += DetailedVendorLedgEntry.Amount;
        NewDate := WorkDate() + 1;
        MockDtldVendLedgEntry(DetailedVendorLedgEntry, Vendor."No.", NewDate, NewDate);
        TotalAmount += DetailedVendorLedgEntry.Amount;

        Vendor.SetFilter("Date Filter", Format(NewDate));
        Vendor.CalcFields(Balance);

        Vendor.TestField(Balance, -TotalAmount);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure UT_VendBalanceLCYByDateFilter()
    var
        Vendor: Record Vendor;
        DetailedVendorLedgEntry: Record "Detailed Vendor Ledg. Entry";
        NewDate: Date;
        TotalAmount: Decimal;
    begin
        // [FEATURE] [UT]
        // [SCENARIO 217425] Flow field "Balance (LCY)" of Vendor does not depend on flow filter "Date Filter"

        Initialize();
        LibraryPurchase.CreateVendor(Vendor);
        MockDtldVendLedgEntry(DetailedVendorLedgEntry, Vendor."No.", WorkDate(), WorkDate());
        TotalAmount += DetailedVendorLedgEntry."Amount (LCY)";
        NewDate := WorkDate() + 1;
        MockDtldVendLedgEntry(DetailedVendorLedgEntry, Vendor."No.", NewDate, NewDate);
        TotalAmount += DetailedVendorLedgEntry."Amount (LCY)";

        Vendor.SetFilter("Date Filter", Format(NewDate));
        Vendor.CalcFields("Balance (LCY)");

        Vendor.TestField("Balance (LCY)", -TotalAmount);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure UT_BalanceDueCalcOnMaxLimitOfDateFilter()
    var
        Vendor: Record Vendor;
        DetailedVendorLedgEntry: Record "Detailed Vendor Ledg. Entry";
        DueDate: Date;
        NewDate: Date;
        ExpectedAmount: Decimal;
    begin
        // [SCENARIO 210354] Flow field "Balance Due" calculates given maximum limit of flow filter "Date Filter"

        Initialize();
        LibraryPurchase.CreateVendor(Vendor);
        DueDate := CalcDate('<1M>', WorkDate());
        MockDtldVendLedgEntry(DetailedVendorLedgEntry, Vendor."No.", WorkDate(), DueDate);
        ExpectedAmount := -DetailedVendorLedgEntry.Amount;
        NewDate := DueDate + 1;
        MockDtldVendLedgEntry(DetailedVendorLedgEntry, Vendor."No.", NewDate, CalcDate('<1M>', NewDate));

        Vendor.SetFilter("Date Filter", Format(NewDate));
        Vendor.CalcFields("Balance Due");

        Vendor.TestField("Balance Due", ExpectedAmount);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure UT_BalanceDueLCYCalcOnMaxLimitOfDateFilter()
    var
        Vendor: Record Vendor;
        DetailedVendorLedgEntry: Record "Detailed Vendor Ledg. Entry";
        DueDate: Date;
        NewDate: Date;
        ExpectedAmount: Decimal;
    begin
        // [SCENARIO 210354] Flow field "Balance Due (LCY)" calculates given maximum limit of flow filter "Date Filter"

        Initialize();
        LibraryPurchase.CreateVendor(Vendor);
        DueDate := CalcDate('<1M>', WorkDate());
        MockDtldVendLedgEntry(DetailedVendorLedgEntry, Vendor."No.", WorkDate(), DueDate);
        ExpectedAmount := -DetailedVendorLedgEntry."Amount (LCY)";
        NewDate := DueDate + 1;
        MockDtldVendLedgEntry(DetailedVendorLedgEntry, Vendor."No.", NewDate, CalcDate('<1M>', NewDate));

        Vendor.SetFilter("Date Filter", Format(NewDate));
        Vendor.CalcFields("Balance Due (LCY)");

        Vendor.TestField("Balance Due (LCY)", ExpectedAmount);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure VendorStatNotEditable()
    var
        VendorStatistics: TestPage "Vendor Statistics";
        VendorList: TestPage "Vendor List";
        VendorNo: Code[20];
    begin
        // [SCENARIO 223267] Page Vendor Statistic must be not editable
        Initialize();

        // [GIVEN] Vendor
        VendorNo := LibraryPurchase.CreateVendorNo();

        // [WHEN] Open "Vendor Statistics"
        VendorList.OpenView();
        VendorList.FILTER.SetFilter("No.", VendorNo);
        VendorStatistics.Trap();
        VendorList.Statistics.Invoke();

        // [THEN] Page "Customer Statistics" is not editable
        Assert.IsFalse(VendorStatistics.Editable(), 'Page "Vendor Statistics" must be not editable');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure FactboxStatFieldsNotAffectedByDateFilterShowTheirValues()
    var
        Vendor: Record Vendor;
        PurchaseLine: Record "Purchase Line";
        VendorList: TestPage "Vendor List";
        OrderOutstandingAmtLCY: Decimal;
        InvOutstandingAmtLCY: Decimal;
        AmtRcdNotInvoiced: Decimal;
    begin
        // [SCENARIO 253431] The fields on page "Vendor Statistics Factbox" which are not affected by "Date Filter" must show their values

        Initialize();

        // [GIVEN] Purchase Order with "Outstanding Amount (LCY)" = 100, "Amt. Rcd. Not Invoiced" = 40
        LibraryPurchase.CreateVendor(Vendor);
        OrderOutstandingAmtLCY := LibraryRandom.RandDec(100, 2);
        AmtRcdNotInvoiced := LibraryRandom.RandDec(100, 2);
        MockPurchLine(Vendor."No.", PurchaseLine."Document Type"::Order, OrderOutstandingAmtLCY, AmtRcdNotInvoiced);

        // [GIVEN] Purchase Invoice with "Outstanding Amount (LCY)" = 60
        InvOutstandingAmtLCY := LibraryRandom.RandDec(100, 2);
        MockPurchLine(Vendor."No.", PurchaseLine."Document Type"::Invoice, InvOutstandingAmtLCY, 0);

        // [WHEN] Open "Vendor Statistics Factbox"
        VendorList.OpenView();
        VendorList.GotoRecord(Vendor);

        // [THEN] Page "Vendor Statistics Factbox" has "Outstanding Orders (LCY)" = 100, "Amt. Rcd. Not Invoiced" = 40, "Outstanding Invoices (LCY)" = 60,
        VendorList.VendorStatisticsFactBox."Outstanding Orders (LCY)".AssertEquals(OrderOutstandingAmtLCY);
        Assert.IsFalse(VendorList.VendorStatisticsFactBox."Outstanding Orders (LCY)".HideValue(), FieldIsNotHiddenErr);
        VendorList.VendorStatisticsFactBox."Amt. Rcd. Not Invoiced (LCY)".AssertEquals(AmtRcdNotInvoiced);
        Assert.IsFalse(VendorList.VendorStatisticsFactBox."Amt. Rcd. Not Invoiced (LCY)".HideValue(), FieldIsNotHiddenErr);
        VendorList.VendorStatisticsFactBox."Outstanding Invoices (LCY)".AssertEquals(InvOutstandingAmtLCY);
        Assert.IsFalse(VendorList.VendorStatisticsFactBox."Outstanding Invoices (LCY)".HideValue(), FieldIsNotHiddenErr);
        VendorList.VendorStatisticsFactBox.TotalAmountLCY.AssertEquals(
          OrderOutstandingAmtLCY + AmtRcdNotInvoiced + InvOutstandingAmtLCY);
        Assert.IsFalse(VendorList.VendorStatisticsFactBox.TotalAmountLCY.HideValue(), FieldIsNotHiddenErr);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure VendorBalanceDueIsCalculatedConsideringDueDate()
    var
        Vendor: Record Vendor;
        VendorLedgerEntry: array[2] of Record "Vendor Ledger Entry";
        DetailedVendorLedgEntry: array[2] of Record "Detailed Vendor Ledg. Entry";
    begin
        // [SCENARIO 258948] Vendor "Balance Due" is calculated based on Detailed Vendor Ledger Entries with Initial Entries Due Date < Date Filter.
        Initialize();

        // [GIVEN] Vendor.
        LibraryPurchase.CreateVendor(Vendor);

        // [GIVEN] Detailed Vendor Ledger Entry "DVLE1" with Due Date > WORKDATE and Amount = 100.
        CreateVendorLedgerEntryWithDueDate(VendorLedgerEntry[1], Vendor."No.", LibraryRandom.RandDate(100));
        MockDetailedVendorLedgerEntryWithDueDate(DetailedVendorLedgEntry[1], VendorLedgerEntry[1]);

        // [GIVEN] Detailed Vendor Ledger Entry "DVLE2" with Due Date < WORKDATE and Amount = 200.
        CreateVendorLedgerEntryWithDueDate(VendorLedgerEntry[2], Vendor."No.", LibraryRandom.RandDate(-100));
        MockDetailedVendorLedgerEntryWithDueDate(DetailedVendorLedgEntry[2], VendorLedgerEntry[2]);

        // [WHEN] Set "Date Filter" = WORKDATE.
        Vendor.SetFilter("Date Filter", Format(WorkDate()));

        // [THEN] "Balance Due" = 200.
        Vendor.CalcFields("Balance Due");
        Vendor.TestField("Balance Due", -DetailedVendorLedgEntry[2].Amount);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure VendorBalanceDueSumsDetailedLedgerEntriesAnyPostingDate()
    var
        Vendor: Record Vendor;
        VendorLedgerEntry: Record "Vendor Ledger Entry";
        DetailedVendorLedgEntry: array[2] of Record "Detailed Vendor Ledg. Entry";
    begin
        // [SCENARIO 258948] Vendor "Balance Due" is calculated based on Detailed Vendor Ledger Entries with any posting date.
        Initialize();

        // [GIVEN] Vendor.
        LibraryPurchase.CreateVendor(Vendor);

        // [GIVEN] Detailed Vendor Ledger Entry "DVLE1" with Posting Date > WORKDATE and Amount = 100.
        CreateBasicVendorLedgerEntry(VendorLedgerEntry, Vendor."No.");
        MockDetailedVendorLedgerEntryWithPostingDate(DetailedVendorLedgEntry[1], VendorLedgerEntry, LibraryRandom.RandDate(100));

        // [GIVEN] Detailed Vendor Ledger Entry "DVLE2" with Posting Date < WORKDATE and Amount = 200.
        MockDetailedVendorLedgerEntryWithPostingDate(DetailedVendorLedgEntry[2], VendorLedgerEntry, LibraryRandom.RandDate(-100));

        // [WHEN] Set "Date Filter" = WORKDATE.
        Vendor.SetFilter("Date Filter", Format(WorkDate()));

        // [THEN] "Balance Due" = 300.
        Vendor.CalcFields("Balance Due");
        Vendor.TestField("Balance Due", -(DetailedVendorLedgEntry[1].Amount + DetailedVendorLedgEntry[2].Amount));
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerYes,MessageHandler')]
    [Scope('OnPrem')]
    procedure VendorStatisticsFactboxLastPaymentDate()
    var
        Vendor: Record Vendor;
        VendorCard: TestPage "Vendor Card";
        PaymentDate: array[3] of Date;
    begin
        // [SCENARIO 264555] Vendor statistics factbox shows last payment date
        Initialize();

        // [GIVEN] Create new Vendor "VEND"
        LibraryPurchase.CreateVendor(Vendor);

        // [GIVEN] Post payment "PAYM1" on 01.01
        PaymentDate[1] := CalcDate('<-CM>', WorkDate());
        PostPaymentForVendor(Vendor."No.", PaymentDate[1]);
        // [GIVEN] Post payment "PAYM2" on 15.01
        PaymentDate[2] := CalcDate('<-CM+14D>', WorkDate());
        PostPaymentForVendor(Vendor."No.", PaymentDate[2]);
        // [GIVEN] Post payment "PAYM3" on 31.01
        PaymentDate[3] := CalcDate('<CM>', WorkDate());
        PostPaymentForVendor(Vendor."No.", PaymentDate[3]);
        // [GIVEN] Reverse payment "PAYM3"
        ReversePayment(Vendor."No.", PaymentDate[3]);

        // [WHEN] Vendor card page is being opened for "VEND"
        VendorCard.OpenEdit();
        VendorCard.FILTER.SetFilter("No.", Vendor."No.");

        // [THEN] Vendor statistics factbox shows Last Payment Date = 15.01
        VendorCard.VendorStatisticsFactBox.LastPaymentDate.AssertEquals(PaymentDate[2]);
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerYes,MessageHandler')]
    [Scope('OnPrem')]
    procedure VendorStatisticsFactboxDrillDownLastPaymentDate()
    var
        Vendor: Record Vendor;
        VendorCard: TestPage "Vendor Card";
        VendorLedgerEntries: TestPage "Vendor Ledger Entries";
        PaymentDate: array[3] of Date;
    begin
        // [SCENARIO 264555] DrillDown of Last Payment Date of customer statistics factbox opens vendor payments with cursor on last payment
        Initialize();

        // [GIVEN] Create new Vendor "VEND"
        LibraryPurchase.CreateVendor(Vendor);

        // [GIVEN] Post payment "PAYM1" on 01.01
        PaymentDate[1] := CalcDate('<-CM>', WorkDate());
        PostPaymentForVendor(Vendor."No.", PaymentDate[1]);
        // [GIVEN] Post payment "PAYM2" on 15.01
        PaymentDate[2] := CalcDate('<-CM+14D>', WorkDate());
        PostPaymentForVendor(Vendor."No.", PaymentDate[2]);
        // [GIVEN] Post payment "PAYM3" on 31.01
        PaymentDate[3] := CalcDate('<CM>', WorkDate());
        PostPaymentForVendor(Vendor."No.", PaymentDate[3]);
        // [GIVEN] Reverse payment "PAYM3"
        ReversePayment(Vendor."No.", PaymentDate[3]);

        // [GIVEN] Open vendor card page for "VEND"
        VendorCard.OpenEdit();
        VendorCard.FILTER.SetFilter("No.", Vendor."No.");

        // [WHEN] Last Payment Date drill down is being invoked
        VendorLedgerEntries.Trap();
        VendorCard.VendorStatisticsFactBox.LastPaymentDate.DrillDown();

        // [THEN] Opened list of payments has cursor on payment "PAYM2"
        VendorLedgerEntries."Posting Date".AssertEquals(PaymentDate[2]);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure VendorStatisticsNoPlaceholderText()
    var
        Vendor: Record Vendor;
        VendorCard: TestPage "Vendor Card";
        VendorStatistics: TestPage "Vendor Statistics";
        VisibleValue: Boolean;
    begin
        // [SCENARIO 369640] Vendor Statistics card does not contain 'Placeholder' texts
        Initialize();

        // [GIVEN] Create new Vendor "VEND"
        LibraryPurchase.CreateVendor(Vendor);

        // [GIVEN] Open vendor card page for "VEND"
        VendorCard.OpenEdit();
        VendorCard.FILTER.SetFilter("No.", Vendor."No.");

        // [WHEN] Open Vendor Statistics
        VendorStatistics.Trap();
        VendorCard.Statistics.Invoke();

        // [THEN] 'Placeholder' text is not present under 'This Year', 'Last Year', 'To Date' fields
        ClearLastError();
        asserterror VisibleValue := VendorStatistics.Text001.Visible();
        Assert.ExpectedError('is not found on the page');
        ClearLastError();
        asserterror VisibleValue := VendorStatistics.Control81.Visible();
        Assert.ExpectedError('is not found on the page');
        ClearLastError();
        VisibleValue := VendorStatistics.Control82.Visible();
        Assert.IsTrue(VisibleValue, 'Placeholder text is found on the page');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure DefaultVendorItemCountNoItems()
    var
        Vendor: Record Vendor;
        VendorStatistics: TestPage "Vendor Statistics";
    begin
        // [FEATURE] [Vendor] [Statistics] [Default Supplier]
        // [SCENARIO] Vendor with no items as default supplier should return 0
        Initialize();

        // [GIVEN] Create a vendor
        LibraryPurchase.CreateVendor(Vendor);

        // [WHEN] Open Vendor Statistics page
        VendorStatistics.OpenView();
        VendorStatistics.FILTER.SetFilter("No.", Vendor."No.");

        // [THEN] DefaultVendorItemCount should be 0
        VendorStatistics.DefaultVendorItemCount.AssertEquals(0);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure DefaultVendorItemCountMultipleItems()
    var
        Vendor: Record Vendor;
        Item: array[10] of Record Item;
        VendorStatistics: TestPage "Vendor Statistics";
        ItemCount: Integer;
        i: Integer;
    begin
        // [FEATURE] [Vendor] [Statistics] [Default Supplier]
        // [SCENARIO] Vendor with multiple items as default supplier should return correct count
        Initialize();

        // [GIVEN] Create a vendor
        LibraryPurchase.CreateVendor(Vendor);

        // [GIVEN] Create random number of items (3-10) with the vendor as default supplier
        ItemCount := LibraryRandom.RandIntInRange(3, 10);
        for i := 1 to ItemCount do begin
            LibraryInventory.CreateItem(Item[i]);
            Item[i].Validate("Vendor No.", Vendor."No.");
            Item[i].Modify(true);
        end;

        // [WHEN] Open Vendor Statistics page
        VendorStatistics.OpenView();
        VendorStatistics.FILTER.SetFilter("No.", Vendor."No.");

        // [THEN] DefaultVendorItemCount should match the number of items created
        VendorStatistics.DefaultVendorItemCount.AssertEquals(ItemCount);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure DefaultVendorItemCountExcludesBlockedItems()
    var
        Vendor: Record Vendor;
        Item: array[30] of Record Item;
        VendorStatistics: TestPage "Vendor Statistics";
        TotalItemCount: Integer;
        BlockedItemCount: Integer;
        ExpectedCount: Integer;
        i: Integer;
    begin
        // [FEATURE] [Vendor] [Statistics] [Default Supplier]
        // [SCENARIO] Vendor assigned to items but some are blocked should exclude blocked items
        Initialize();

        // [GIVEN] Create a vendor
        LibraryPurchase.CreateVendor(Vendor);

        // [GIVEN] Create random number of items (6-20) with the vendor as default supplier
        TotalItemCount := LibraryRandom.RandIntInRange(6, 20);
        for i := 1 to TotalItemCount do begin
            LibraryInventory.CreateItem(Item[i]);
            Item[i].Validate("Vendor No.", Vendor."No.");
            Item[i].Modify(true);
        end;

        // [GIVEN] Block random number of items (2 to half of total)
        BlockedItemCount := LibraryRandom.RandIntInRange(2, TotalItemCount div 2);
        for i := 1 to BlockedItemCount do begin
            Item[i].Validate(Blocked, true);
            Item[i].Modify(true);
        end;
        ExpectedCount := TotalItemCount - BlockedItemCount;

        // [WHEN] Open Vendor Statistics page
        VendorStatistics.OpenView();
        VendorStatistics.FILTER.SetFilter("No.", Vendor."No.");

        // [THEN] DefaultVendorItemCount should exclude blocked items
        VendorStatistics.DefaultVendorItemCount.AssertEquals(ExpectedCount);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure DefaultVendorItemCountExcludesPurchasingBlocked()
    var
        Vendor: Record Vendor;
        Item: array[30] of Record Item;
        VendorStatistics: TestPage "Vendor Statistics";
        TotalItemCount: Integer;
        PurchasingBlockedCount: Integer;
        ExpectedCount: Integer;
        i: Integer;
    begin
        // [FEATURE] [Vendor] [Statistics] [Default Supplier]
        // [SCENARIO] Vendor assigned to items but some have Purchasing Blocked should exclude those items
        Initialize();

        // [GIVEN] Create a vendor
        LibraryPurchase.CreateVendor(Vendor);

        // [GIVEN] Create random number of items (6-20) with the vendor as default supplier
        TotalItemCount := LibraryRandom.RandIntInRange(6, 20);
        for i := 1 to TotalItemCount do begin
            LibraryInventory.CreateItem(Item[i]);
            Item[i].Validate("Vendor No.", Vendor."No.");
            Item[i].Modify(true);
        end;

        // [GIVEN] Set Purchasing Blocked on random number of items (2 to half of total)
        PurchasingBlockedCount := LibraryRandom.RandIntInRange(2, TotalItemCount div 2);
        for i := 1 to PurchasingBlockedCount do begin
            Item[i].Validate("Purchasing Blocked", true);
            Item[i].Modify(true);
        end;
        ExpectedCount := TotalItemCount - PurchasingBlockedCount;

        // [WHEN] Open Vendor Statistics page
        VendorStatistics.OpenView();
        VendorStatistics.FILTER.SetFilter("No.", Vendor."No.");

        // [THEN] DefaultVendorItemCount should exclude purchasing blocked items
        VendorStatistics.DefaultVendorItemCount.AssertEquals(ExpectedCount);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure DefaultVendorItemCountMixedBlockingStates()
    var
        Vendor: Record Vendor;
        Item: array[60] of Record Item;
        VendorStatistics: TestPage "Vendor Statistics";
        TotalItemCount: Integer;
        BlockedCount: Integer;
        PurchasingBlockedCount: Integer;
        BothBlockedCount: Integer;
        ExpectedCount: Integer;
        i: Integer;
        NextIndex: Integer;
    begin
        // [FEATURE] [Vendor] [Statistics] [Default Supplier]
        // [SCENARIO] Vendor assigned to items with mixed blocking states should only count non-blocked items
        Initialize();

        // [GIVEN] Create a vendor
        LibraryPurchase.CreateVendor(Vendor);

        // [GIVEN] Create random number of items (12-30) with the vendor as default supplier
        TotalItemCount := LibraryRandom.RandIntInRange(12, 30);
        for i := 1 to TotalItemCount do begin
            LibraryInventory.CreateItem(Item[i]);
            Item[i].Validate("Vendor No.", Vendor."No.");
            Item[i].Modify(true);
        end;

        // [GIVEN] Random number of items with different blocking states
        NextIndex := 1;
        BlockedCount := LibraryRandom.RandIntInRange(1, TotalItemCount div 4);
        for i := NextIndex to NextIndex + BlockedCount - 1 do begin
            Item[i].Validate(Blocked, true);
            Item[i].Modify(true);
        end;

        NextIndex += BlockedCount;
        PurchasingBlockedCount := LibraryRandom.RandIntInRange(1, TotalItemCount div 4);
        for i := NextIndex to NextIndex + PurchasingBlockedCount - 1 do begin
            Item[i].Validate("Purchasing Blocked", true);
            Item[i].Modify(true);
        end;

        NextIndex += PurchasingBlockedCount;
        BothBlockedCount := LibraryRandom.RandIntInRange(1, TotalItemCount div 4);
        for i := NextIndex to NextIndex + BothBlockedCount - 1 do begin
            Item[i].Validate(Blocked, true);
            Item[i].Validate("Purchasing Blocked", true);
            Item[i].Modify(true);
        end;

        ExpectedCount := TotalItemCount - BlockedCount - PurchasingBlockedCount - BothBlockedCount;

        // [WHEN] Open Vendor Statistics page
        VendorStatistics.OpenView();
        VendorStatistics.FILTER.SetFilter("No.", Vendor."No.");

        // [THEN] DefaultVendorItemCount should count only non-blocked items
        VendorStatistics.DefaultVendorItemCount.AssertEquals(ExpectedCount);
    end;

    [Test]
    [HandlerFunctions('ItemLookupModalPageHandler')]
    [Scope('OnPrem')]
    procedure DefaultVendorItemCountDrillDown()
    var
        Vendor: Record Vendor;
        Item: array[30] of Record Item;
        VendorStatistics: TestPage "Vendor Statistics";
        TotalItemCount: Integer;
        BlockedCount: Integer;
        PurchasingBlockedCount: Integer;
        ExpectedCount: Integer;
        i: Integer;
    begin
        // [FEATURE] [Vendor] [Statistics] [Default Supplier]
        // [SCENARIO] DrillDown on DefaultVendorItemCount should open filtered Item list
        Initialize();

        // [GIVEN] Create a vendor
        LibraryPurchase.CreateVendor(Vendor);

        // [GIVEN] Create random number of items (8-20) with mixed blocking states
        TotalItemCount := LibraryRandom.RandIntInRange(8, 20);
        for i := 1 to TotalItemCount do begin
            LibraryInventory.CreateItem(Item[i]);
            Item[i].Validate("Vendor No.", Vendor."No.");
            Item[i].Modify(true);
        end;

        // [GIVEN] Block random number of items (1 to quarter of total)
        BlockedCount := LibraryRandom.RandIntInRange(1, TotalItemCount div 4);
        for i := 1 to BlockedCount do begin
            Item[i].Validate(Blocked, true);
            Item[i].Modify(true);
        end;

        // [GIVEN] Set Purchasing Blocked on random number of items (1 to quarter of total)
        PurchasingBlockedCount := LibraryRandom.RandIntInRange(1, TotalItemCount div 4);
        for i := BlockedCount + 1 to BlockedCount + PurchasingBlockedCount do begin
            Item[i].Validate("Purchasing Blocked", true);
            Item[i].Modify(true);
        end;

        ExpectedCount := TotalItemCount - BlockedCount - PurchasingBlockedCount;

        // [WHEN] Open Vendor Statistics page and drill down on DefaultVendorItemCount
        VendorStatistics.OpenView();
        VendorStatistics.FILTER.SetFilter("No.", Vendor."No.");
        VendorStatistics.DefaultVendorItemCount.DrillDown();

        // [THEN] Item list should show only non-blocked items (verified in handler)
        Assert.AreEqual(ExpectedCount, LibraryVariableStorage.DequeueInteger(), 'Drill-down list should show only non-blocked items');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure DaysSinceLastPurchaseNoPurchaseHistory()
    var
        Vendor: Record Vendor;
        VendorStatistics: TestPage "Vendor Statistics";
    begin
        // [FEATURE] [Vendor] [Statistics] [Days Since Last Purchase]
        // [SCENARIO] Vendor with no purchase history should return 0
        Initialize();

        // [GIVEN] Create a vendor with no purchases
        LibraryPurchase.CreateVendor(Vendor);

        // [WHEN] Open Vendor Statistics page
        VendorStatistics.OpenView();
        VendorStatistics.FILTER.SetFilter("No.", Vendor."No.");

        // [THEN] DaysSinceLastPurchase should be 0
        VendorStatistics.DaysSinceLastPurchase.AssertEquals(0);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure DaysSinceLastPurchaseToday()
    var
        Vendor: Record Vendor;
        VendorStatistics: TestPage "Vendor Statistics";
    begin
        // [FEATURE] [Vendor] [Statistics] [Days Since Last Purchase]
        // [SCENARIO] Vendor with purchase posted today should return 0
        Initialize();

        // [GIVEN] Create a vendor
        LibraryPurchase.CreateVendor(Vendor);

        // [GIVEN] Create and post a purchase document with today's date
        CreateAndPostPurchaseDocument(Vendor."No.", '');
        Commit(); // Ensure all data is committed before opening statistics page

        // [WHEN] Open Vendor Statistics page
        VendorStatistics.OpenView();
        VendorStatistics.FILTER.SetFilter("No.", Vendor."No.");

        // [THEN] DaysSinceLastPurchase should be 0 (posted today)
        VendorStatistics.DaysSinceLastPurchase.AssertEquals(0);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure DaysSinceLastPurchaseXDaysAgo()
    var
        Vendor: Record Vendor;
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        VendorStatistics: TestPage "Vendor Statistics";
        DaysAgo: Integer;
        PostingDate: Date;
    begin
        // [FEATURE] [Vendor] [Statistics] [Days Since Last Purchase]
        // [SCENARIO] Vendor with purchase posted X days ago should return X
        Initialize();

        // [GIVEN] Create a vendor
        LibraryPurchase.CreateVendor(Vendor);

        // [GIVEN] Calculate a random date in the past (5-30 days ago)
        DaysAgo := LibraryRandom.RandIntInRange(5, 30);
        PostingDate := CalcDate(StrSubstNo('<-%1D>', DaysAgo), WorkDate());

        // [GIVEN] Create and post a purchase document with past posting date
        PurchaseHeader."Buy-from Vendor No." := Vendor."No.";
        CreatePurchaseHeader(PurchaseHeader);
        PurchaseHeader.Validate("Posting Date", PostingDate);
        PurchaseHeader.Modify(true);
        CreatePurchaseLine(PurchaseHeader, PurchaseLine);
        LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, true);
        Commit(); // Ensure all data is committed before opening statistics page

        // [WHEN] Open Vendor Statistics page
        VendorStatistics.OpenView();
        VendorStatistics.FILTER.SetFilter("No.", Vendor."No.");

        // [THEN] DaysSinceLastPurchase should equal the number of days
        VendorStatistics.DaysSinceLastPurchase.AssertEquals(DaysAgo);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure DaysSinceLastPurchaseMultiplePurchases()
    var
        Vendor: Record Vendor;
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        VendorStatistics: TestPage "Vendor Statistics";
        DaysAgoOld: Integer;
        DaysAgoRecent: Integer;
        i: Integer;
    begin
        // [FEATURE] [Vendor] [Statistics] [Days Since Last Purchase]
        // [SCENARIO] Vendor with multiple purchases should return days since the most recent purchase
        Initialize();

        // [GIVEN] Create a vendor
        LibraryPurchase.CreateVendor(Vendor);

        // [GIVEN] Create random number of old purchases (3-5)
        DaysAgoOld := LibraryRandom.RandIntInRange(20, 50);
        for i := 1 to LibraryRandom.RandIntInRange(3, 5) do begin
            PurchaseHeader."Buy-from Vendor No." := Vendor."No.";
            CreatePurchaseHeader(PurchaseHeader);
            PurchaseHeader.Validate("Posting Date", CalcDate(StrSubstNo('<-%1D>', DaysAgoOld + i), WorkDate()));
            PurchaseHeader.Modify(true);
            CreatePurchaseLine(PurchaseHeader, PurchaseLine);
            LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, true);
        end;

        // [GIVEN] Create a more recent purchase
        DaysAgoRecent := LibraryRandom.RandIntInRange(5, 15);
        PurchaseHeader."Buy-from Vendor No." := Vendor."No.";
        CreatePurchaseHeader(PurchaseHeader);
        PurchaseHeader.Validate("Posting Date", CalcDate(StrSubstNo('<-%1D>', DaysAgoRecent), WorkDate()));
        PurchaseHeader.Modify(true);
        CreatePurchaseLine(PurchaseHeader, PurchaseLine);
        LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, true);
        Commit(); // Ensure all data is committed before opening statistics page

        // [WHEN] Open Vendor Statistics page
        VendorStatistics.OpenView();
        VendorStatistics.FILTER.SetFilter("No.", Vendor."No.");

        // [THEN] DaysSinceLastPurchase should equal days since most recent purchase
        VendorStatistics.DaysSinceLastPurchase.AssertEquals(DaysAgoRecent);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure DaysSinceLastPurchaseDifferentDates()
    var
        Vendor: Record Vendor;
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        VendorStatistics: TestPage "Vendor Statistics";
        OldestDays: Integer;
        MiddleDays: Integer;
        LatestDays: Integer;
    begin
        // [FEATURE] [Vendor] [Statistics] [Days Since Last Sale]
        // [SCENARIO] Verify calculation uses the latest posting date among multiple purchases
        Initialize();

        // [GIVEN] Create a vendor
        LibraryPurchase.CreateVendor(Vendor);

        // [GIVEN] Create purchases on three different dates
        OldestDays := LibraryRandom.RandIntInRange(30, 50);
        MiddleDays := LibraryRandom.RandIntInRange(15, 25);
        LatestDays := LibraryRandom.RandIntInRange(3, 10);

        // [GIVEN] Post oldest purchase
        PurchaseHeader."Buy-from Vendor No." := Vendor."No.";
        CreatePurchaseHeader(PurchaseHeader);
        PurchaseHeader.Validate("Posting Date", CalcDate(StrSubstNo('<-%1D>', OldestDays), WorkDate()));
        PurchaseHeader.Modify(true);
        CreatePurchaseLine(PurchaseHeader, PurchaseLine);
        LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, true);

        // [GIVEN] Post latest purchase (should be used for calculation)
        PurchaseHeader."Buy-from Vendor No." := Vendor."No.";
        CreatePurchaseHeader(PurchaseHeader);
        PurchaseHeader.Validate("Posting Date", CalcDate(StrSubstNo('<-%1D>', LatestDays), WorkDate()));
        PurchaseHeader.Modify(true);
        CreatePurchaseLine(PurchaseHeader, PurchaseLine);
        LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, true);

        // [GIVEN] Post middle purchase
        PurchaseHeader."Buy-from Vendor No." := Vendor."No.";
        CreatePurchaseHeader(PurchaseHeader);
        PurchaseHeader.Validate("Posting Date", CalcDate(StrSubstNo('<-%1D>', MiddleDays), WorkDate()));
        PurchaseHeader.Modify(true);
        CreatePurchaseLine(PurchaseHeader, PurchaseLine);
        LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, true);
        Commit(); // Ensure all data is committed before opening statistics page

        // [WHEN] Open Vendor Statistics page
        VendorStatistics.OpenView();
        VendorStatistics.FILTER.SetFilter("No.", Vendor."No.");

        // [THEN] DaysSinceLastPurchase should equal days since the latest purchase
        VendorStatistics.DaysSinceLastPurchase.AssertEquals(LatestDays);
    end;

    [Test]
    [HandlerFunctions('VendorLedgerEntriesPageHandler')]
    [Scope('OnPrem')]
    procedure DaysSinceLastPurchaseDrillDown()
    var
        Vendor: Record Vendor;
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        VendorStatistics: TestPage "Vendor Statistics";
        DaysAgo: Integer;
    begin
        // [FEATURE] [Vendor] [Statistics] [Days Since Last Purchase]
        // [SCENARIO] DrillDown on DaysSinceLastPurchase should open Vendor Ledger Entry page filtered to last purchase
        Initialize();

        // [GIVEN] Create a vendor
        LibraryPurchase.CreateVendor(Vendor);

        // [GIVEN] Create and post a purchase document
        DaysAgo := LibraryRandom.RandIntInRange(5, 20);
        PurchaseHeader."Buy-from Vendor No." := Vendor."No.";
        CreatePurchaseHeader(PurchaseHeader);
        PurchaseHeader.Validate("Posting Date", CalcDate(StrSubstNo('<-%1D>', DaysAgo), WorkDate()));
        PurchaseHeader.Modify(true);
        CreatePurchaseLine(PurchaseHeader, PurchaseLine);
        LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, true);

        // [WHEN] Open Vendor Statistics page and drill down on DaysSinceLastPurchase
        VendorStatistics.OpenView();
        VendorStatistics.FILTER.SetFilter("No.", Vendor."No.");
        VendorStatistics.DaysSinceLastPurchase.DrillDown();

        // [THEN] Vendor Ledger Entries page should open (verified in handler)
    end;

    [Test]
    [Scope('OnPrem')]
    procedure NumberOfPurchaseDocsNoPurchases()
    var
        Vendor: Record Vendor;
        VendorStatistics: TestPage "Vendor Statistics";
    begin
        // [FEATURE] [Vendor] [Statistics] [Number of Purchase Documents]
        // [SCENARIO] Vendor with no posted purchase invoices should return 0 for all time periods
        Initialize();

        // [GIVEN] Create a vendor with no purchases
        LibraryPurchase.CreateVendor(Vendor);

        // [WHEN] Open Vendor Statistics page
        VendorStatistics.OpenView();
        VendorStatistics.FILTER.SetFilter("No.", Vendor."No.");

        // [THEN] All NumberOfPurchaseDocs fields should be 0
        VendorStatistics.NumberOfPurchaseDocs1.AssertEquals(0);
        VendorStatistics.NumberOfPurchaseDocs2.AssertEquals(0);
        VendorStatistics.NumberOfPurchaseDocs3.AssertEquals(0);
        VendorStatistics.NumberOfPurchaseDocs4.AssertEquals(0);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure NumberOfPurchaseDocsMultiplePeriods()
    var
        Vendor: Record Vendor;
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        AccountingPeriod: Record "Accounting Period";
        VendorStatistics: TestPage "Vendor Statistics";
        CurrentPeriodCount: Integer;
        CurrentYearCount: Integer;
        LastYearCount: Integer;
        PreviousPeriodDate: Date;
        i: Integer;
    begin
        // [FEATURE] [Vendor] [Statistics] [Number of Purchase Documents]
        // [SCENARIO] Verify NumberOfPurchaseDocs counts purchase invoices correctly across different fiscal periods
        Initialize();

        // [GIVEN] Create a vendor
        LibraryPurchase.CreateVendor(Vendor);

        // [GIVEN] Ensure we have accounting periods set up
        AccountingPeriod.SetFilter("Starting Date", '<=%1', WorkDate());
        if not AccountingPeriod.FindLast() then
            Error('No accounting period found for current date');

        // [GIVEN] Post invoices in current fiscal period
        CurrentPeriodCount := LibraryRandom.RandIntInRange(2, 4);
        for i := 1 to CurrentPeriodCount do begin
            PurchaseHeader."Buy-from Vendor No." := Vendor."No.";
            CreatePurchaseHeader(PurchaseHeader);
            CreatePurchaseLine(PurchaseHeader, PurchaseLine);
            LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, true);
        end;

        // [GIVEN] Post invoices in current fiscal year but previous period (if exists)
        CurrentYearCount := CurrentPeriodCount; // Start with current period count
        PreviousPeriodDate := 0D;
        AccountingPeriod.SetFilter("Starting Date", '<=%1', WorkDate());
        if AccountingPeriod.FindSet() then
            if AccountingPeriod.Next(-1) <> 0 then
                PreviousPeriodDate := AccountingPeriod."Starting Date";

        if PreviousPeriodDate <> 0D then
            for i := 1 to LibraryRandom.RandIntInRange(1, 3) do begin
                PurchaseHeader."Buy-from Vendor No." := Vendor."No.";
                CreatePurchaseHeader(PurchaseHeader);
                PurchaseHeader.Validate("Posting Date", PreviousPeriodDate);
                PurchaseHeader.Modify(true);
                CreatePurchaseLine(PurchaseHeader, PurchaseLine);
                LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, true);
                CurrentYearCount += 1;
            end;

        // [GIVEN] Post invoices in previous fiscal year
        LastYearCount := LibraryRandom.RandIntInRange(1, 3);
        for i := 1 to LastYearCount do begin
            PurchaseHeader."Buy-from Vendor No." := Vendor."No.";
            CreatePurchaseHeader(PurchaseHeader);
            PurchaseHeader.Validate("Posting Date", CalcDate('<-1Y>', WorkDate()));
            PurchaseHeader.Modify(true);
            CreatePurchaseLine(PurchaseHeader, PurchaseLine);
            LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, true);
        end;

        Commit(); // Ensure all data is committed before opening statistics page

        // [WHEN] Open Vendor Statistics page
        VendorStatistics.OpenView();
        VendorStatistics.FILTER.SetFilter("No.", Vendor."No.");

        // [THEN] NumberOfPurchaseDocs1 (This Fiscal Period) should match current period count
        VendorStatistics.NumberOfPurchaseDocs1.AssertEquals(CurrentPeriodCount);

        // [THEN] NumberOfPurchaseDocs2 (This Fiscal Year) should match current year count
        VendorStatistics.NumberOfPurchaseDocs2.AssertEquals(CurrentYearCount);

        // [THEN] NumberOfPurchaseDocs3 (Last Fiscal Year) should match last year count
        VendorStatistics.NumberOfPurchaseDocs3.AssertEquals(LastYearCount);

        // [THEN] NumberOfPurchaseDocs4 (Lifetime) should match total count
        VendorStatistics.NumberOfPurchaseDocs4.AssertEquals(CurrentYearCount + LastYearCount);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure NumberOfDistinctItemsBoughtNoPurchases()
    var
        Vendor: Record Vendor;
        VendorStatistics: TestPage "Vendor Statistics";
    begin
        // [FEATURE] [Vendor] [Statistics] [Number of Distinct Items Bought]
        // [SCENARIO] Vendor with no purchase history should return 0 for all time periods
        Initialize();

        // [GIVEN] Create a vendor with no purchases
        LibraryPurchase.CreateVendor(Vendor);

        // [WHEN] Open Vendor Statistics page
        VendorStatistics.OpenView();
        VendorStatistics.FILTER.SetFilter("No.", Vendor."No.");

        // [THEN] All NumberOfDistinctItemsPurchased fields should be 0
        VendorStatistics.NumberOfDistinctItemsPurchased1.AssertEquals(0);
        VendorStatistics.NumberOfDistinctItemsPurchased2.AssertEquals(0);
        VendorStatistics.NumberOfDistinctItemsPurchased3.AssertEquals(0);
        VendorStatistics.NumberOfDistinctItemsPurchased4.AssertEquals(0);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure NumberOfDistinctItemsBoughtSameItemMultipleTimes()
    var
        Vendor: Record Vendor;
        Item: Record Item;
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        VendorStatistics: TestPage "Vendor Statistics";
        PurchaseCount: Integer;
        i: Integer;
    begin
        // [FEATURE] [Vendor] [Statistics] [Number of Distinct Items Bought]
        // [SCENARIO] Purchasing the same item multiple times should count as 1 distinct item
        Initialize();

        // [GIVEN] Create a vendor and one item
        LibraryPurchase.CreateVendor(Vendor);
        LibraryInventory.CreateItem(Item);

        // [GIVEN] Post the same item multiple times in the current period
        PurchaseCount := LibraryRandom.RandIntInRange(3, 5);
        for i := 1 to PurchaseCount do begin
            PurchaseHeader."Buy-from Vendor No." := Vendor."No.";
            CreatePurchaseHeader(PurchaseHeader);
            LibraryPurchase.CreatePurchaseLine(
              PurchaseLine, PurchaseHeader, PurchaseLine.Type::Item, Item."No.", LibraryRandom.RandIntInRange(1, 10));
            PurchaseLine.Validate("Direct Unit Cost", LibraryRandom.RandDec(100, 2));
            PurchaseLine.Modify(true);
            LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, true);
        end;

        Commit(); // Ensure all data is committed before opening statistics page

        // [WHEN] Open Vendor Statistics page
        VendorStatistics.OpenView();
        VendorStatistics.FILTER.SetFilter("No.", Vendor."No.");

        // [THEN] NumberOfDistinctItemsPurchased should be 1 (same item purchased multiple times)
        VendorStatistics.NumberOfDistinctItemsPurchased1.AssertEquals(1);
        VendorStatistics.NumberOfDistinctItemsPurchased2.AssertEquals(1);
        VendorStatistics.NumberOfDistinctItemsPurchased4.AssertEquals(1);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure NumberOfDistinctItemsBoughtMultipleItems()
    var
        Vendor: Record Vendor;
        Item: array[10] of Record Item;
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        AccountingPeriod: Record "Accounting Period";
        VendorStatistics: TestPage "Vendor Statistics";
        CurrentPeriodItemCount: Integer;
        CurrentYearItemCount: Integer;
        LastYearItemCount: Integer;
        PreviousPeriodDate: Date;
        i: Integer;
    begin
        // [FEATURE] [Vendor] [Statistics] [Number of Distinct Items Bought]
        // [SCENARIO] Verify NumberOfDistinctItemsBought counts distinct items correctly across different fiscal periods
        Initialize();

        // [GIVEN] Create a vendor
        LibraryPurchase.CreateVendor(Vendor);

        // [GIVEN] Create multiple items
        for i := 1 to 10 do
            LibraryInventory.CreateItem(Item[i]);

        // [GIVEN] Ensure we have accounting periods set up
        AccountingPeriod.SetFilter("Starting Date", '<=%1', WorkDate());
        if not AccountingPeriod.FindLast() then
            Error('No accounting period found for current date');

        // [GIVEN] Post distinct items in current fiscal period
        CurrentPeriodItemCount := LibraryRandom.RandIntInRange(2, 4);
        for i := 1 to CurrentPeriodItemCount do begin
            PurchaseHeader."Buy-from Vendor No." := Vendor."No.";
            CreatePurchaseHeader(PurchaseHeader);
            LibraryPurchase.CreatePurchaseLine(
              PurchaseLine, PurchaseHeader, PurchaseLine.Type::Item, Item[i]."No.", LibraryRandom.RandIntInRange(1, 10));
            PurchaseLine.Validate("Direct Unit Cost", LibraryRandom.RandDec(100, 2));
            PurchaseLine.Modify(true);
            LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, true);
        end;

        // [GIVEN] Post the same item multiple times to verify it still counts as 1 distinct item
        PurchaseHeader."Buy-from Vendor No." := Vendor."No.";
        CreatePurchaseHeader(PurchaseHeader);
        LibraryPurchase.CreatePurchaseLine(
          PurchaseLine, PurchaseHeader, PurchaseLine.Type::Item, Item[1]."No.", LibraryRandom.RandIntInRange(1, 10));
        PurchaseLine.Validate("Direct Unit Cost", LibraryRandom.RandDec(100, 2));
        PurchaseLine.Modify(true);
        LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, true);

        // [GIVEN] Post distinct items in current fiscal year but previous period (if exists)
        CurrentYearItemCount := CurrentPeriodItemCount; // Start with current period count
        PreviousPeriodDate := 0D;
        AccountingPeriod.SetFilter("Starting Date", '<=%1', WorkDate());
        if AccountingPeriod.FindSet() then
            if AccountingPeriod.Next(-1) <> 0 then
                PreviousPeriodDate := AccountingPeriod."Starting Date";

        if PreviousPeriodDate <> 0D then
            for i := CurrentPeriodItemCount + 1 to CurrentPeriodItemCount + LibraryRandom.RandIntInRange(1, 2) do begin
                PurchaseHeader."Buy-from Vendor No." := Vendor."No.";
                CreatePurchaseHeader(PurchaseHeader);
                PurchaseHeader.Validate("Posting Date", PreviousPeriodDate);
                PurchaseHeader.Modify(true);
                LibraryPurchase.CreatePurchaseLine(
                  PurchaseLine, PurchaseHeader, PurchaseLine.Type::Item, Item[i]."No.", LibraryRandom.RandIntInRange(1, 10));
                PurchaseLine.Validate("Direct Unit Cost", LibraryRandom.RandDec(100, 2));
                PurchaseLine.Modify(true);
                LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, true);
                CurrentYearItemCount += 1;
            end;

        // [GIVEN] Post distinct items in previous fiscal year
        LastYearItemCount := LibraryRandom.RandIntInRange(1, 2);
        for i := CurrentYearItemCount + 1 to CurrentYearItemCount + LastYearItemCount do begin
            PurchaseHeader."Buy-from Vendor No." := Vendor."No.";
            CreatePurchaseHeader(PurchaseHeader);
            PurchaseHeader.Validate("Posting Date", CalcDate('<-1Y>', WorkDate()));
            PurchaseHeader.Modify(true);
            LibraryPurchase.CreatePurchaseLine(
              PurchaseLine, PurchaseHeader, PurchaseLine.Type::Item, Item[i]."No.", LibraryRandom.RandIntInRange(1, 10));
            PurchaseLine.Validate("Direct Unit Cost", LibraryRandom.RandDec(100, 2));
            PurchaseLine.Modify(true);
            LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, true);
        end;

        Commit(); // Ensure all data is committed before opening statistics page

        // [WHEN] Open Vendor Statistics page
        VendorStatistics.OpenView();
        VendorStatistics.FILTER.SetFilter("No.", Vendor."No.");

        // [THEN] NumberOfDistinctItemsPurchased1 (This Fiscal Period) should match current period distinct item count
        VendorStatistics.NumberOfDistinctItemsPurchased1.AssertEquals(CurrentPeriodItemCount);

        // [THEN] NumberOfDistinctItemsPurchased2 (This Fiscal Year) should match current year distinct item count
        VendorStatistics.NumberOfDistinctItemsPurchased2.AssertEquals(CurrentYearItemCount);

        // [THEN] NumberOfDistinctItemsPurchased3 (Last Fiscal Year) should match last year distinct item count
        VendorStatistics.NumberOfDistinctItemsPurchased3.AssertEquals(LastYearItemCount);

        // [THEN] NumberOfDistinctItemsPurchased4 (Lifetime) should match total distinct item count
        VendorStatistics.NumberOfDistinctItemsPurchased4.AssertEquals(CurrentYearItemCount + LastYearItemCount);
    end;

    [Test]
    [HandlerFunctions('MatchedPurchaseOrderLinesLookupHandler')]
    [Scope('OnPrem')]
    procedure VendorTotalAfterGetOrderLines()
    begin
        // [SCENARIO 658521] An unreceived order copied to an invoice is included once in vendor totals.
        VerifyVendorTotalAfterGetOrderLines(false);
    end;

    [Test]
    [HandlerFunctions('MatchedPurchaseOrderLinesLookupHandler')]
    [Scope('OnPrem')]
    procedure VendorTotalAfterGetReceivedOrderLines()
    begin
        // [SCENARIO 658521] Order and receipt matches do not duplicate received purchases in vendor totals.
        VerifyVendorTotalAfterGetOrderLines(true);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure VendorTotalForPartialMatchUsesInvoicePrice()
    var
        Vendor: Record Vendor;
        PurchaseLineOrder: Record "Purchase Line";
        PurchaseLineInvoice: Record "Purchase Line";
    begin
        // [SCENARIO 658521] A partial match uses the invoice price and retains the unmatched order quantity.
        Initialize();
        LibraryPurchase.CreateVendor(Vendor);
        MockVendorPurchaseLine(PurchaseLineOrder, Vendor."No.", PurchaseLineOrder."Document Type"::Order, 10, 100);
        MockVendorPurchaseLine(PurchaseLineInvoice, Vendor."No.", PurchaseLineInvoice."Document Type"::Invoice, 4, 60);
        MockVendorOrderMatch(PurchaseLineInvoice, PurchaseLineOrder, 4);

        Assert.AreEqual(120, Vendor.GetTotalAmountLCY(), MatchedPurchasesTotalErr);
        VerifyVendorMatchedTotal(Vendor, 120);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure VendorTotalForMultipleMatchedOrdersAndInvoices()
    var
        Vendor: Record Vendor;
        PurchaseLineOrder: array[2] of Record "Purchase Line";
        PurchaseLineInvoice: array[3] of Record "Purchase Line";
    begin
        // [SCENARIO 658521] Multiple matches and a standalone invoice retain every unmatched commitment.
        Initialize();
        LibraryPurchase.CreateVendor(Vendor);
        MockVendorPurchaseLine(PurchaseLineOrder[1], Vendor."No.", PurchaseLineOrder[1]."Document Type"::Order, 10, 100);
        MockVendorPurchaseLine(PurchaseLineOrder[2], Vendor."No.", PurchaseLineOrder[2]."Document Type"::Order, 20, 400);
        MockVendorPurchaseLine(PurchaseLineInvoice[1], Vendor."No.", PurchaseLineInvoice[1]."Document Type"::Invoice, 5, 75);
        MockVendorPurchaseLine(PurchaseLineInvoice[2], Vendor."No.", PurchaseLineInvoice[2]."Document Type"::Invoice, 4, 60);
        MockVendorPurchaseLine(PurchaseLineInvoice[3], Vendor."No.", PurchaseLineInvoice[3]."Document Type"::Invoice, 2, 30);
        MockVendorOrderMatch(PurchaseLineInvoice[1], PurchaseLineOrder[1], 3);
        MockVendorOrderMatch(PurchaseLineInvoice[1], PurchaseLineOrder[2], 2);
        MockVendorOrderMatch(PurchaseLineInvoice[2], PurchaseLineOrder[1], 4);

        Assert.AreEqual(555, Vendor.GetTotalAmountLCY(), MatchedPurchasesTotalErr);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure VendorTotalUsesCurrentReceiptMatchQuantity()
    var
        Vendor: Record Vendor;
        PurchaseLineOrder: Record "Purchase Line";
        PurchaseLineInvoice: Record "Purchase Line";
        PurchaseReceiptLine: Record "Purch. Rcpt. Line";
        MatchedOrderLine: Record "Matched Order Line";
    begin
        // [SCENARIO 658521] Receipt allocations override the order match quantity and are counted only once.
        Initialize();
        LibraryPurchase.CreateVendor(Vendor);
        MockVendorPurchaseLine(PurchaseLineOrder, Vendor."No.", PurchaseLineOrder."Document Type"::Order, 10, 60);
        PurchaseLineOrder."Outstanding Qty. (Base)" := 6;
        PurchaseLineOrder."Qty. Rcd. Not Invoiced (Base)" := 4;
        PurchaseLineOrder."Amt. Rcd. Not Invoiced (LCY)" := 40;
        PurchaseLineOrder.Modify();
        MockVendorPurchaseLine(PurchaseLineInvoice, Vendor."No.", PurchaseLineInvoice."Document Type"::Invoice, 2, 30);
        MatchedOrderLine := MockVendorOrderMatch(PurchaseLineInvoice, PurchaseLineOrder, 4);
        MockVendorPurchaseReceiptLine(PurchaseReceiptLine, PurchaseLineOrder, 1, 1);
        MatchedOrderLine."Matched Rcpt./Shpt. Line SysId" := PurchaseReceiptLine.SystemId;
        MatchedOrderLine."Qty. to Invoice" := 1;
        MatchedOrderLine."Qty. to Invoice (Base)" := 1;
        MatchedOrderLine.Insert();
        MockVendorPurchaseReceiptLine(PurchaseReceiptLine, PurchaseLineOrder, 1, 1);
        MatchedOrderLine."Matched Rcpt./Shpt. Line SysId" := PurchaseReceiptLine.SystemId;
        MatchedOrderLine.Insert();

        Assert.AreEqual(110, Vendor.GetTotalAmountLCY(), MatchedPurchasesTotalErr);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure VendorTotalUsesPostedReceiptBaseQuantity()
    var
        Vendor: Record Vendor;
        PurchaseLineOrder: Record "Purchase Line";
        PurchaseLineInvoice: Record "Purchase Line";
        PurchaseReceiptLine: Record "Purch. Rcpt. Line";
        MatchedOrderLine: Record "Matched Order Line";
    begin
        // [SCENARIO 658521] Rounded posted base quantities determine receipt capacity for both invoice link types.
        Initialize();
        LibraryPurchase.CreateVendor(Vendor);
        MockVendorPurchaseLine(PurchaseLineOrder, Vendor."No.", PurchaseLineOrder."Document Type"::Order, 0.11111, 0);
        PurchaseLineOrder.Quantity := 0.33333;
        PurchaseLineOrder."Qty. per Unit of Measure" := 0.33333;
        PurchaseLineOrder."Outstanding Qty. (Base)" := 0;
        PurchaseLineOrder."Qty. Rcd. Not Invoiced (Base)" := 0.11111;
        PurchaseLineOrder."Amt. Rcd. Not Invoiced (LCY)" := 10000;
        PurchaseLineOrder.Modify();
        MockVendorPurchaseReceiptLine(PurchaseReceiptLine, PurchaseLineOrder, 0.33333, 0.33333);
        PurchaseReceiptLine.TestField("Quantity (Base)", 0.11111);
        MockVendorPurchaseLine(PurchaseLineInvoice, Vendor."No.", PurchaseLineInvoice."Document Type"::Invoice, 0.11111, 10000);
        PurchaseLineInvoice.Quantity := 0.33333;
        PurchaseLineInvoice."Qty. per Unit of Measure" := 0.33333;
        PurchaseLineInvoice.Modify();
        MatchedOrderLine := MockVendorOrderMatch(PurchaseLineInvoice, PurchaseLineOrder, 0.11111);
        MatchedOrderLine."Matched Rcpt./Shpt. Line SysId" := PurchaseReceiptLine.SystemId;
        MatchedOrderLine.Insert();

        Assert.AreEqual(10000, Vendor.GetMatchedOrderAmountLCY(), MatchedPurchasesTotalErr);
        VerifyVendorMatchedTotal(Vendor, 10000);

        PurchaseLineInvoice."Receipt No." := PurchaseReceiptLine."Document No.";
        PurchaseLineInvoice."Receipt Line No." := PurchaseReceiptLine."Line No.";
        PurchaseLineInvoice.Modify();
        Assert.AreEqual(10000, Vendor.GetMatchedOrderAmountLCY(), MatchedPurchasesTotalErr);
        VerifyVendorMatchedTotal(Vendor, 10000);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure VendorTotalSharesReceiptCapacityAcrossLinkTypes()
    begin
        // [SCENARIO 658521] Receipt links and explicit receipt matches share the same remaining received base quantity.
        VerifyVendorReceiptCapacityAcrossLinkTypes(1);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure VendorTotalSharesNegativeReceiptCapacityAcrossLinkTypes()
    begin
        // [SCENARIO 658521] Negative receipt quantities are shared across both invoice link types.
        VerifyVendorReceiptCapacityAcrossLinkTypes(-1);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure VendorTotalMatchedAmountsRespectFlowFilters()
    var
        Vendor: Record Vendor;
        PurchaseLineOrder: Record "Purchase Line";
        PurchaseLineInvoice: Record "Purchase Line";
    begin
        // [SCENARIO 658521] Matched amounts are deducted only when both sides contribute to the filtered total.
        Initialize();
        LibraryPurchase.CreateVendor(Vendor);
        MockVendorPurchaseLine(PurchaseLineOrder, Vendor."No.", PurchaseLineOrder."Document Type"::Order, 10, 100);
        PurchaseLineOrder."Shortcut Dimension 1 Code" := 'ORDER';
        PurchaseLineOrder."Shortcut Dimension 2 Code" := 'ORDER';
        PurchaseLineOrder."Currency Code" := 'MATCHED';
        PurchaseLineOrder.Modify();
        MockVendorPurchaseLine(PurchaseLineInvoice, Vendor."No.", PurchaseLineInvoice."Document Type"::Invoice, 4, 60);
        PurchaseLineInvoice."Shortcut Dimension 1 Code" := 'INVOICE';
        PurchaseLineInvoice."Shortcut Dimension 2 Code" := 'INVOICE';
        PurchaseLineInvoice."Currency Code" := 'MATCHED';
        PurchaseLineInvoice.Modify();
        MockVendorOrderMatch(PurchaseLineInvoice, PurchaseLineOrder, 4);

        Vendor.SetRange("Currency Filter", 'MATCHED');
        Assert.AreEqual(120, Vendor.GetTotalAmountLCY(), MatchedPurchasesTotalErr);
        Vendor.SetRange("Global Dimension 1 Filter", 'ORDER');
        Assert.AreEqual(100, Vendor.GetTotalAmountLCY(), MatchedPurchasesTotalErr);
        Vendor.SetRange("Global Dimension 1 Filter", 'INVOICE');
        Assert.AreEqual(60, Vendor.GetTotalAmountLCY(), MatchedPurchasesTotalErr);
        Vendor.SetRange("Global Dimension 1 Filter");
        Vendor.SetRange("Global Dimension 2 Filter", 'ORDER');
        Assert.AreEqual(100, Vendor.GetTotalAmountLCY(), MatchedPurchasesTotalErr);
        Vendor.SetRange("Global Dimension 2 Filter", 'INVOICE');
        Assert.AreEqual(60, Vendor.GetTotalAmountLCY(), MatchedPurchasesTotalErr);
        Vendor.SetRange("Global Dimension 2 Filter");
        Vendor.SetRange("Currency Filter", 'OTHER');
        Assert.AreEqual(0, Vendor.GetTotalAmountLCY(), MatchedPurchasesTotalErr);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure VendorTotalMatchedAmountsRespectPayToVendor()
    var
        Vendor: array[2] of Record Vendor;
        PurchaseLineOrder: Record "Purchase Line";
        PurchaseLineInvoice: Record "Purchase Line";
    begin
        // [SCENARIO 658521] A match to an invoice for another pay-to vendor does not reduce either vendor's total.
        Initialize();
        LibraryPurchase.CreateVendor(Vendor[1]);
        LibraryPurchase.CreateVendor(Vendor[2]);
        MockVendorPurchaseLine(PurchaseLineOrder, Vendor[1]."No.", PurchaseLineOrder."Document Type"::Order, 10, 100);
        MockVendorPurchaseLine(PurchaseLineInvoice, Vendor[2]."No.", PurchaseLineInvoice."Document Type"::Invoice, 4, 60);
        MockVendorOrderMatch(PurchaseLineInvoice, PurchaseLineOrder, 4);

        Assert.AreEqual(100, Vendor[1].GetTotalAmountLCY(), MatchedPurchasesTotalErr);
        Assert.AreEqual(60, Vendor[2].GetTotalAmountLCY(), MatchedPurchasesTotalErr);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure VendorTotalAfterRemovingOrderMatch()
    var
        Vendor: Record Vendor;
        PurchaseLineOrder: Record "Purchase Line";
        PurchaseLineInvoice: Record "Purchase Line";
        MatchedOrderLine: Record "Matched Order Line";
    begin
        // [SCENARIO 658521] Removing a match restores both independent document amounts.
        Initialize();
        LibraryPurchase.CreateVendor(Vendor);
        MockVendorPurchaseLine(PurchaseLineOrder, Vendor."No.", PurchaseLineOrder."Document Type"::Order, 10, 100);
        MockVendorPurchaseLine(PurchaseLineInvoice, Vendor."No.", PurchaseLineInvoice."Document Type"::Invoice, 4, 60);
        MatchedOrderLine := MockVendorOrderMatch(PurchaseLineInvoice, PurchaseLineOrder, 4);
        Assert.AreEqual(120, Vendor.GetTotalAmountLCY(), MatchedPurchasesTotalErr);

        MatchedOrderLine.Delete();

        Assert.AreEqual(160, Vendor.GetTotalAmountLCY(), MatchedPurchasesTotalErr);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure VendorTotalMatchedAmountCannotExceedOrderAmount()
    var
        Vendor: Record Vendor;
        PurchaseLineOrder: Record "Purchase Line";
        PurchaseLineInvoice: Record "Purchase Line";
    begin
        // [SCENARIO 658521] The matched deduction cannot exceed the remaining order amount.
        Initialize();
        LibraryPurchase.CreateVendor(Vendor);
        MockVendorPurchaseLine(PurchaseLineOrder, Vendor."No.", PurchaseLineOrder."Document Type"::Order, 10, 100);
        MockVendorPurchaseLine(PurchaseLineInvoice, Vendor."No.", PurchaseLineInvoice."Document Type"::Invoice, 20, 300);
        MockVendorOrderMatch(PurchaseLineInvoice, PurchaseLineOrder, 20);

        Assert.AreEqual(300, Vendor.GetTotalAmountLCY(), MatchedPurchasesTotalErr);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure VendorTotalUsesReducedInvoiceQuantity()
    var
        Vendor: Record Vendor;
        PurchaseLineOrder: Record "Purchase Line";
        PurchaseLineInvoice: Record "Purchase Line";
    begin
        // [SCENARIO 658521] A stale match cannot deduct more than the current invoice quantity.
        Initialize();
        LibraryPurchase.CreateVendor(Vendor);
        MockVendorPurchaseLine(PurchaseLineOrder, Vendor."No.", PurchaseLineOrder."Document Type"::Order, 10, 100);
        MockVendorPurchaseLine(PurchaseLineInvoice, Vendor."No.", PurchaseLineInvoice."Document Type"::Invoice, 4, 60);
        MockVendorOrderMatch(PurchaseLineInvoice, PurchaseLineOrder, 10);

        VerifyVendorMatchedTotal(Vendor, 120);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure VendorTotalSharesCurrentInvoiceQuantityAcrossOrders()
    var
        Vendor: Record Vendor;
        PurchaseLineOrder: array[2] of Record "Purchase Line";
        PurchaseLineInvoice: Record "Purchase Line";
    begin
        // [SCENARIO 658521] Multiple stale matches share the same current invoice quantity.
        Initialize();
        LibraryPurchase.CreateVendor(Vendor);
        MockVendorPurchaseLine(PurchaseLineOrder[1], Vendor."No.", PurchaseLineOrder[1]."Document Type"::Order, 10, 100);
        MockVendorPurchaseLine(PurchaseLineOrder[2], Vendor."No.", PurchaseLineOrder[2]."Document Type"::Order, 10, 100);
        MockVendorPurchaseLine(PurchaseLineInvoice, Vendor."No.", PurchaseLineInvoice."Document Type"::Invoice, 4, 60);
        MockVendorOrderMatch(PurchaseLineInvoice, PurchaseLineOrder[1], 4);
        MockVendorOrderMatch(PurchaseLineInvoice, PurchaseLineOrder[2], 4);

        VerifyVendorMatchedTotal(Vendor, 220);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure VendorTotalIgnoresMatchWithOppositeInvoiceQuantity()
    var
        Vendor: Record Vendor;
        PurchaseLineOrder: Record "Purchase Line";
        PurchaseLineInvoice: Record "Purchase Line";
    begin
        // [SCENARIO 658521] A match with the opposite sign is not represented by the current invoice.
        Initialize();
        LibraryPurchase.CreateVendor(Vendor);
        MockVendorPurchaseLine(PurchaseLineOrder, Vendor."No.", PurchaseLineOrder."Document Type"::Order, 10, 100);
        MockVendorPurchaseLine(PurchaseLineInvoice, Vendor."No.", PurchaseLineInvoice."Document Type"::Invoice, -4, -60);
        MockVendorOrderMatch(PurchaseLineInvoice, PurchaseLineOrder, 4);

        VerifyVendorMatchedTotal(Vendor, 40);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure VendorFactBoxTotalDeductsInvoicedPrepayments()
    var
        Vendor: Record Vendor;
        LineGLAccount: Record "G/L Account";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        PurchasesPayablesSetup: Record "Purchases & Payables Setup";
        ExpectedAmountLCY: Decimal;
    begin
        // [SCENARIO 658521] Vendor statistics and the FactBox use the same total including invoiced prepayments.
        Initialize();

        // [GIVEN] A purchase order with a posted twenty-percent prepayment.
        PurchasesPayablesSetup.Get();
        PurchasesPayablesSetup.Validate("Posted Prepmt. Inv. Nos.", LibraryERM.CreateNoSeriesCode());
        PurchasesPayablesSetup.Modify(true);
        LibraryPurchase.CreatePrepaymentVATSetup(LineGLAccount, "Tax Calculation Type"::"Normal VAT");
        LibraryPurchase.CreateVendor(Vendor);
        Vendor.Validate("Gen. Bus. Posting Group", LineGLAccount."Gen. Bus. Posting Group");
        Vendor.Validate("VAT Bus. Posting Group", LineGLAccount."VAT Bus. Posting Group");
        Vendor.Modify(true);
        PurchaseHeader."Buy-from Vendor No." := Vendor."No.";
        CreatePurchaseHeader(PurchaseHeader);
        PurchaseHeader.Validate("Prepayment Due Date", WorkDate());
        PurchaseHeader.Modify(true);
        LibraryPurchase.CreatePurchaseLine(PurchaseLine, PurchaseHeader, PurchaseLine.Type::"G/L Account", LineGLAccount."No.", 1);
        PurchaseLine.Validate("Direct Unit Cost", 100);
        PurchaseLine.Validate("Prepayment %", 20);
        PurchaseLine.Modify(true);
        ExpectedAmountLCY := PurchaseLine."Outstanding Amount (LCY)";
        LibraryPurchase.PostPurchasePrepaymentInvoice(PurchaseHeader);

        // [WHEN] Calculate vendor statistics.
        // [THEN] The prepayment is displayed separately and is not counted twice in the total.
        Assert.AreNotEqual(0, Vendor.GetInvoicedPrepmtAmountLCY(), MatchedPurchasesTotalErr);
        VerifyVendorMatchedTotal(Vendor, ExpectedAmountLCY);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure VendorMatchingQueriesIgnoreUnrelatedOrders()
    var
        Vendor: Record Vendor;
        PurchaseLineOrder: Record "Purchase Line";
        UnrelatedPurchaseLine: Record "Purchase Line";
        PurchaseLineInvoice: Record "Purchase Line";
        NoInvoiceSmallQueryCount: BigInteger;
        NoInvoiceLargeQueryCount: BigInteger;
        SparseSmallQueryCount: BigInteger;
        SparseLargeQueryCount: BigInteger;
        OrderIndex: Integer;
    begin
        Initialize();
        LibraryPurchase.CreateVendor(Vendor);
        MockVendorPurchaseLine(PurchaseLineOrder, Vendor."No.", PurchaseLineOrder."Document Type"::Order, 10, 100);
        for OrderIndex := 2 to 10 do
            MockVendorPurchaseLine(UnrelatedPurchaseLine, Vendor."No.", UnrelatedPurchaseLine."Document Type"::Order, 10, 100);
        NoInvoiceSmallQueryCount := MeasureVendorMatchingQueryCount(Vendor, 0);

        MockVendorPurchaseLine(PurchaseLineInvoice, Vendor."No.", PurchaseLineInvoice."Document Type"::Invoice, 4, 60);
        MockVendorOrderMatch(PurchaseLineInvoice, PurchaseLineOrder, 4);
        SparseSmallQueryCount := MeasureVendorMatchingQueryCount(Vendor, 40);

        for OrderIndex := 11 to 1000 do
            MockVendorPurchaseLine(UnrelatedPurchaseLine, Vendor."No.", UnrelatedPurchaseLine."Document Type"::Order, 10, 100);
        SparseLargeQueryCount := MeasureVendorMatchingQueryCount(Vendor, 40);
        PurchaseLineInvoice.Delete();
        NoInvoiceLargeQueryCount := MeasureVendorMatchingQueryCount(Vendor, 0);

        Assert.IsTrue(
            NoInvoiceLargeQueryCount <= NoInvoiceSmallQueryCount + 2,
            StrSubstNo(NoInvoiceQueryCountGrowthErr,
                NoInvoiceSmallQueryCount, NoInvoiceLargeQueryCount));
        Assert.IsTrue(
            SparseLargeQueryCount <= SparseSmallQueryCount + 2,
            StrSubstNo(SparseMatchQueryCountGrowthErr,
                SparseSmallQueryCount, SparseLargeQueryCount));
    end;

    local procedure MeasureVendorMatchingQueryCount(Vendor: Record Vendor; ExpectedAmountLCY: Decimal): BigInteger
    var
        StatementsBefore: BigInteger;
        StatementsExecuted: BigInteger;
        MatchedOrderAmountLCY: Decimal;
        CalculationStartedAt: DateTime;
        CalculationDuration: Duration;
    begin
        SelectLatestVersion();
        StatementsBefore := SessionInformation.SqlStatementsExecuted;
        CalculationStartedAt := CurrentDateTime();
        MatchedOrderAmountLCY := Vendor.GetMatchedOrderAmountLCY();
        CalculationDuration := CurrentDateTime() - CalculationStartedAt;
        StatementsExecuted := SessionInformation.SqlStatementsExecuted - StatementsBefore;
        Assert.AreEqual(ExpectedAmountLCY, MatchedOrderAmountLCY, MatchedPurchasesTotalErr);
        Assert.IsTrue(
            CalculationDuration <= 5000,
            StrSubstNo(MatchingCalculationDurationErr, CalculationDuration));
        exit(StatementsExecuted);
    end;

    [Test]
    [Scope('OnPrem')]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure VendorFactBoxWithoutReceiptReadPermission()
    var
        Vendor: Record Vendor;
        PurchaseLine: Record "Purchase Line";
        PurchaseReceiptLine: Record "Purch. Rcpt. Line";
        LibraryLowerPermissions: Codeunit "Library - Lower Permissions";
        PermissionsMock: Codeunit "Permissions Mock";
        VendorStatisticsFactBox: TestPage "Vendor Statistics FactBox";
        MatchedOrderAmountLCY: Decimal;
    begin
        Initialize();
        LibraryPurchase.CreateVendor(Vendor);
        MockVendorPurchaseLine(PurchaseLine, Vendor."No.", PurchaseLine."Document Type"::Order, 1, 100);

        if not PermissionsMock.IsStarted() then
            PermissionsMock.Start();
        LibraryLowerPermissions.SetExactPermissionSet('D365 BASIC');
        LibraryLowerPermissions.AddPermissionSet('D365 VENDOR, VIEW');
        Assert.IsFalse(PurchaseReceiptLine.ReadPermission(), ReceiptReadPermissionErr);
        Assert.AreEqual(0, Vendor.GetMatchedOrderAmountLCY(), NoInvoiceReceiptReadErr);
        MatchedOrderAmountLCY := 1;
        Assert.IsFalse(Vendor.TryGetMatchedOrderAmountLCY(MatchedOrderAmountLCY), ReceiptDependentAmountErr);
        Assert.AreEqual(0, MatchedOrderAmountLCY, UnavailableAmountRetainedErr);

        Vendor.SetRange("No.", Vendor."No.");
        VendorStatisticsFactBox.Trap();
        Page.Run(Page::"Vendor Statistics FactBox", Vendor);
        Assert.IsFalse(VendorStatisticsFactBox.MatchedOrderAmountLCY.Visible(), UnavailableMatchedAmountErr);
        Assert.IsFalse(VendorStatisticsFactBox.TotalAmountLCY.Visible(), IncompleteTotalDisplayedErr);
        Assert.IsTrue(VendorStatisticsFactBox.MatchedOrderAmountUnavailable.Visible(), MatchedAmountExplanationErr);
        Assert.IsTrue(VendorStatisticsFactBox.TotalAmountUnavailable.Visible(), TotalAmountExplanationErr);
        VendorStatisticsFactBox.MatchedOrderAmountUnavailable.AssertEquals(AmountUnavailableTxt);
        VendorStatisticsFactBox.TotalAmountUnavailable.AssertEquals(AmountUnavailableTxt);
        VendorStatisticsFactBox.Close();
    end;

    [Test]
    [Scope('OnPrem')]
    procedure VendorTotalPrepaymentsRespectFlowFilters()
    var
        Vendor: Record Vendor;
        PurchaseLine: Record "Purchase Line";
    begin
        // [SCENARIO 658521] Only prepayments contributing to the filtered total are deducted.
        Initialize();
        LibraryPurchase.CreateVendor(Vendor);
        MockVendorPurchaseLine(PurchaseLine, Vendor."No.", PurchaseLine."Document Type"::Order, 1, 100);
        PurchaseLine."Shortcut Dimension 1 Code" := 'B';
        PurchaseLine."Shortcut Dimension 2 Code" := 'B';
        PurchaseLine."Currency Code" := 'USD';
        PurchaseLine."Prepmt. Amount Inv. (LCY)" := 16;
        PurchaseLine."Prepmt. VAT Amount Inv. (LCY)" := 4;
        PurchaseLine.Modify();

        Assert.AreEqual(20, Vendor.GetInvoicedPrepmtAmountLCY(), MatchedPurchasesTotalErr);
        VerifyVendorMatchedTotal(Vendor, 80);

        Vendor.SetRange("Global Dimension 1 Filter", 'A');
        Assert.AreEqual(0, Vendor.GetInvoicedPrepmtAmountLCY(), 'Prepayments excluded by global dimension 1.');
        VerifyVendorMatchedTotal(Vendor, 0);
        Vendor.SetRange("Global Dimension 1 Filter");
        Vendor.SetRange("Global Dimension 2 Filter", 'A');
        Assert.AreEqual(0, Vendor.GetInvoicedPrepmtAmountLCY(), 'Prepayments excluded by global dimension 2.');
        VerifyVendorMatchedTotal(Vendor, 0);
        Vendor.SetRange("Global Dimension 2 Filter");
        Vendor.SetRange("Currency Filter", 'OTHER');
        Assert.AreEqual(0, Vendor.GetInvoicedPrepmtAmountLCY(), 'Prepayments excluded by a different currency.');
        VerifyVendorMatchedTotal(Vendor, 0);
        Vendor.SetFilter("Currency Filter", '''''');
        Assert.AreEqual(0, Vendor.GetInvoicedPrepmtAmountLCY(), 'Foreign-currency prepayments excluded by the LCY filter.');
        VerifyVendorMatchedTotal(Vendor, 0);

        Vendor.SetFilter("Global Dimension 1 Filter", 'A|B');
        Vendor.SetRange("Global Dimension 2 Filter", 'B');
        Vendor.SetRange("Currency Filter", 'USD');
        Assert.AreEqual(20, Vendor.GetInvoicedPrepmtAmountLCY(), 'Prepayments included by all selected FlowFilters.');
        VerifyVendorMatchedTotal(Vendor, 80);
        Vendor.SetRange("Global Dimension 1 Filter", 'A');
        VerifyVendorMatchedTotal(Vendor, 0);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure VendorTotalAmountReturnShpdNotInv()
    var
        Vendor: Record Vendor;
        PurchaseLine: Record "Purchase Line";
    begin
        // [SCENARIO 658521] Shipped, uninvoiced purchase returns reduce vendor totals, including the FactBox.
        Initialize();
        LibraryPurchase.CreateVendor(Vendor);
        MockVendorPurchaseLine(PurchaseLine, Vendor."No.", PurchaseLine."Document Type"::"Return Order", 1, 0);
        PurchaseLine."Return Shpd. Not Invd. (LCY)" := 100;
        PurchaseLine."Shortcut Dimension 1 Code" := 'B';
        PurchaseLine."Shortcut Dimension 2 Code" := 'B';
        PurchaseLine."Currency Code" := 'USD';
        PurchaseLine.Modify();

        VerifyVendorMatchedTotal(Vendor, -100);
        Vendor.SetRange("Global Dimension 1 Filter", 'A');
        VerifyVendorMatchedTotal(Vendor, 0);
        Vendor.SetRange("Global Dimension 1 Filter");
        Vendor.SetRange("Global Dimension 2 Filter", 'A');
        VerifyVendorMatchedTotal(Vendor, 0);
        Vendor.SetRange("Global Dimension 2 Filter");
        Vendor.SetRange("Currency Filter", 'OTHER');
        VerifyVendorMatchedTotal(Vendor, 0);
        Vendor.SetRange("Currency Filter", 'USD');
        VerifyVendorMatchedTotal(Vendor, -100);
    end;

    [Test]
    [HandlerFunctions('VendorGetReceiptLinesHandler')]
    [Scope('OnPrem')]
    procedure VendorTotalAfterGetReceiptLines()
    var
        Vendor: Record Vendor;
        PurchaseHeaderOrder: Record "Purchase Header";
        PurchaseHeaderInvoice: Record "Purchase Header";
        PurchaseLineOrder: Record "Purchase Line";
        PurchaseLineInvoice: Record "Purchase Line";
        PurchaseReceiptLine: Record "Purch. Rcpt. Line";
        MatchedOrderLine: Record "Matched Order Line";
        PurchaseInvoice: TestPage "Purchase Invoice";
        ExpectedAmountLCY: Decimal;
    begin
        // [SCENARIO 658521] Get Receipt Lines represents the received order only once, even with an additional match record.
        Initialize();
        LibraryPurchase.CreateVendor(Vendor);
        LibraryPurchase.CreatePurchHeader(PurchaseHeaderOrder, PurchaseHeaderOrder."Document Type"::Order, Vendor."No.");
        CreatePurchaseLine(PurchaseHeaderOrder, PurchaseLineOrder);
        PurchaseLineOrder.Validate(Quantity, 10);
        PurchaseLineOrder.Validate("Direct Unit Cost", 10);
        PurchaseLineOrder.Modify(true);
        ExpectedAmountLCY := PurchaseLineOrder."Outstanding Amount (LCY)";
        LibraryVariableStorage.Enqueue(LibraryPurchase.PostPurchaseDocument(PurchaseHeaderOrder, true, false));
        LibraryPurchase.CreatePurchHeader(PurchaseHeaderInvoice, PurchaseHeaderInvoice."Document Type"::Invoice, Vendor."No.");

        PurchaseInvoice.OpenEdit();
        PurchaseInvoice.GoToRecord(PurchaseHeaderInvoice);
        PurchaseInvoice.PurchLines.GetReceiptLines.Invoke();
        PurchaseInvoice.Close();
        LibraryVariableStorage.AssertEmpty();

        PurchaseLineInvoice.SetRange("Document Type", PurchaseHeaderInvoice."Document Type");
        PurchaseLineInvoice.SetRange("Document No.", PurchaseHeaderInvoice."No.");
        PurchaseLineInvoice.SetFilter("Receipt No.", '<>%1', '');
        PurchaseLineInvoice.FindFirst();
        PurchaseReceiptLine.Get(PurchaseLineInvoice."Receipt No.", PurchaseLineInvoice."Receipt Line No.");
        PurchaseReceiptLine.TestField("Order No.", PurchaseHeaderOrder."No.");
        MatchedOrderLine.SetRange("Document Line SystemId", PurchaseLineInvoice.SystemId);
        Assert.IsTrue(MatchedOrderLine.IsEmpty(), 'Get Receipt Lines must create a receipt link without a match record.');
        VerifyVendorMatchedTotal(Vendor, ExpectedAmountLCY);

        PurchaseLineInvoice.Validate(Quantity, 5);
        PurchaseLineInvoice.Modify(true);
        VerifyVendorMatchedTotal(Vendor, ExpectedAmountLCY);
        PurchaseLineInvoice.Validate(Quantity, 10);
        PurchaseLineInvoice.Modify(true);
        PurchaseLineInvoice."Shortcut Dimension 1 Code" := 'INVOICE';
        PurchaseLineInvoice.Modify();
        Vendor.SetRange("Global Dimension 1 Filter", 'INVOICE');
        VerifyVendorMatchedTotal(Vendor, ExpectedAmountLCY);
        Vendor.SetFilter("Global Dimension 1 Filter", '<>%1', 'INVOICE');
        VerifyVendorMatchedTotal(Vendor, ExpectedAmountLCY);
        Vendor.SetRange("Global Dimension 1 Filter");
        VerifyVendorMatchedTotal(Vendor, ExpectedAmountLCY);

        MatchedOrderLine := MockVendorOrderMatch(PurchaseLineInvoice, PurchaseLineOrder, PurchaseLineInvoice."Quantity (Base)");
        MatchedOrderLine."Matched Rcpt./Shpt. Line SysId" := PurchaseReceiptLine.SystemId;
        MatchedOrderLine.Insert();
        VerifyVendorMatchedTotal(Vendor, ExpectedAmountLCY);

        PurchaseLineInvoice.Validate(Quantity, PurchaseLineInvoice.Quantity / 2);
        PurchaseLineInvoice.Modify(true);
        VerifyVendorMatchedTotal(Vendor, ExpectedAmountLCY);
        PurchaseLineInvoice.Validate(Quantity, 0);
        PurchaseLineInvoice.Modify(true);
        VerifyVendorMatchedTotal(Vendor, ExpectedAmountLCY);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure VendorStatisticsWithoutReceiptReadPermission()
    var
        Vendor: Record Vendor;
        PurchaseLineOrder: Record "Purchase Line";
        PurchaseLineInvoice: Record "Purchase Line";
        PurchaseReceiptLine: Record "Purch. Rcpt. Line";
        PermissionsMock: Codeunit "Permissions Mock";
        VendorStatistics: TestPage "Vendor Statistics";
        VendorList: TestPage "Vendor List";
    begin
        // [SCENARIO 658521] Both statistics pages hide unavailable totals for a matched invoice without receipt read permission.
        Initialize();

        // [GIVEN] An invoice matched to an unreceived order and a user who cannot read purchase receipts.
        LibraryPurchase.CreateVendor(Vendor);
        MockVendorPurchaseLine(PurchaseLineOrder, Vendor."No.", PurchaseLineOrder."Document Type"::Order, 10, 100);
        MockVendorPurchaseLine(PurchaseLineInvoice, Vendor."No.", PurchaseLineInvoice."Document Type"::Invoice, 4, 60);
        MockVendorOrderMatch(PurchaseLineInvoice, PurchaseLineOrder, 4);
        if not PermissionsMock.IsStarted() then
            PermissionsMock.Start();
        PermissionsMock.Set('D365 Basic - Read');
        PermissionsMock.Assign('D365 VENDOR, VIEW');
        Assert.IsFalse(PurchaseReceiptLine.ReadPermission(), ReceiptReadPermissionErr);
        Assert.IsTrue(PurchaseLineInvoice.ReadPermission(), PurchaseLineReadPermissionErr);
        Assert.IsFalse(Vendor.IsTotalAmountLCYAvailable(), TotalMustBeUnavailableErr);

        // [WHEN] Request the total directly or open either statistics page.
        // [THEN] Direct callers receive an explicit error and both pages open without displaying an inaccurate total.
        asserterror Vendor.GetTotalAmountLCY();
        Assert.ExpectedError(VendorTotalUnavailableErr);
        Vendor.SetRange("No.", Vendor."No.");
        VendorStatistics.Trap();
        Page.Run(Page::"Vendor Statistics", Vendor);
        Assert.IsFalse(VendorStatistics.GetTotalAmountLCY.Visible(), StatisticsTotalMustBeHiddenErr);
        VendorStatistics.Close();
        VendorList.Trap();
        Page.Run(Page::"Vendor List", Vendor);
        Assert.IsFalse(VendorList.VendorStatisticsFactBox.MatchedOrderAmountLCY.Visible(), MatchedAmountMustBeHiddenErr);
        Assert.IsFalse(VendorList.VendorStatisticsFactBox.TotalAmountLCY.Visible(), FactBoxTotalMustBeHiddenErr);
        VendorList.Close();
    end;

    [Test]
    [Scope('OnPrem')]
    procedure VendorTotalPreservesReceivedForeignCurrencyRounding()
    var
        Vendor: Record Vendor;
        VATPostingSetup: Record "VAT Posting Setup";
        PurchaseHeaderOrder: Record "Purchase Header";
        PurchaseHeaderInvoice: Record "Purchase Header";
        PurchaseLineOrder: Record "Purchase Line";
        PurchaseLineInvoice: Record "Purchase Line";
        PurchaseReceiptLine: Record "Purch. Rcpt. Line";
        MatchedOrderLine: Record "Matched Order Line";
    begin
        // [SCENARIO 658521] Matching a received unit preserves its separately rounded foreign-currency amount.
        Initialize();

        // [GIVEN] Three units worth 100 FCY / 200 LCY, with one unit received for 33.33 FCY / 66.66 LCY.
        LibraryERM.CreateVATPostingSetupWithAccounts(VATPostingSetup, VATPostingSetup."VAT Calculation Type"::"Normal VAT", 0);
        LibraryPurchase.CreateVendor(Vendor);
        Vendor.Validate("VAT Bus. Posting Group", VATPostingSetup."VAT Bus. Posting Group");
        Vendor.Modify(true);
        LibraryPurchase.CreatePurchHeader(PurchaseHeaderOrder, PurchaseHeaderOrder."Document Type"::Order, Vendor."No.");
        PurchaseHeaderOrder.Validate("Currency Code", LibraryERM.CreateCurrencyWithExchangeRate(WorkDate(), 0.5, 0.5));
        PurchaseHeaderOrder.Modify(true);
        CreatePurchaseLine(PurchaseHeaderOrder, PurchaseLineOrder);
        PurchaseLineOrder.Validate("VAT Prod. Posting Group", VATPostingSetup."VAT Prod. Posting Group");
        PurchaseLineOrder.Validate(Quantity, 3);
        PurchaseLineOrder.Validate("Direct Unit Cost", 33.33333);
        PurchaseLineOrder.Validate("Qty. to Receive", 1);
        PurchaseLineOrder.Modify(true);
        LibraryPurchase.PostPurchaseDocument(PurchaseHeaderOrder, true, false);
        PurchaseLineOrder.Get(PurchaseLineOrder."Document Type", PurchaseLineOrder."Document No.", PurchaseLineOrder."Line No.");
        PurchaseLineOrder.TestField("Outstanding Amount (LCY)", 133.34);
        PurchaseLineOrder.TestField("Amt. Rcd. Not Invoiced (LCY)", 66.66);
        PurchaseReceiptLine.SetRange("Order No.", PurchaseLineOrder."Document No.");
        PurchaseReceiptLine.SetRange("Order Line No.", PurchaseLineOrder."Line No.");
        PurchaseReceiptLine.FindFirst();

        // [GIVEN] A foreign-currency invoice for the one received unit.
        LibraryPurchase.CreatePurchHeader(PurchaseHeaderInvoice, PurchaseHeaderInvoice."Document Type"::Invoice, Vendor."No.");
        PurchaseHeaderInvoice.Validate("Currency Code", PurchaseHeaderOrder."Currency Code");
        PurchaseHeaderInvoice.Modify(true);
        LibraryPurchase.CreatePurchaseLine(
            PurchaseLineInvoice, PurchaseHeaderInvoice, PurchaseLineInvoice.Type::Item, PurchaseLineOrder."No.", 1);
        PurchaseLineInvoice.Validate("VAT Prod. Posting Group", VATPostingSetup."VAT Prod. Posting Group");
        PurchaseLineInvoice.Validate("Direct Unit Cost", 33.33);
        PurchaseLineInvoice.Modify(true);
        MatchedOrderLine := MockVendorOrderMatch(PurchaseLineInvoice, PurchaseLineOrder, 1);
        MatchedOrderLine."Matched Rcpt./Shpt. Line SysId" := PurchaseReceiptLine.SystemId;
        MatchedOrderLine.Insert();

        // [WHEN] Calculate totals with an explicit receipt match, then with a standard receipt link as well.
        // [THEN] Only 66.66 LCY is deducted, retaining the 133.34 LCY outstanding amount in both cases.
        Assert.AreEqual(66.66, Vendor.GetMatchedOrderAmountLCY(), MatchedPurchasesTotalErr);
        VerifyVendorMatchedTotal(Vendor, 200);
        PurchaseLineInvoice."Receipt No." := PurchaseReceiptLine."Document No.";
        PurchaseLineInvoice."Receipt Line No." := PurchaseReceiptLine."Line No.";
        PurchaseLineInvoice.Modify();
        Assert.AreEqual(66.66, Vendor.GetMatchedOrderAmountLCY(), MatchedPurchasesTotalErr);
        VerifyVendorMatchedTotal(Vendor, 200);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure VendorTotalSharesInvoiceQuantityAcrossThousandsOfOrders()
    var
        Vendor: Record Vendor;
        PurchaseLineOrder: Record "Purchase Line";
        PurchaseLineInvoice: Record "Purchase Line";
        LineNo: Integer;
    begin
        // [SCENARIO 658521] Thousands of distinct matched order lines use bounded filters and share one invoice quantity across batches.
        Initialize();

        // [GIVEN] An invoice for 1,001 units with stale one-unit matches to 2,501 distinct order lines.
        LibraryPurchase.CreateVendor(Vendor);
        MockVendorPurchaseLine(PurchaseLineInvoice, Vendor."No.", PurchaseLineInvoice."Document Type"::Invoice, 1001, 1001);
        for LineNo := 1 to 2501 do begin
            MockVendorPurchaseLine(PurchaseLineOrder, Vendor."No.", PurchaseLineOrder."Document Type"::Order, 1, 1);
            MockVendorOrderMatch(PurchaseLineInvoice, PurchaseLineOrder, 1);
        end;

        // [WHEN] Calculate the matched deduction and all vendor totals.
        // [THEN] No oversized filter is used and the invoice cannot deduct more than its 1,001 units.
        Assert.AreEqual(1001, Vendor.GetMatchedOrderAmountLCY(), MatchedPurchasesTotalErr);
        VerifyVendorMatchedTotal(Vendor, 2501);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure VendorTotalMatchingScalesWithUnmatchedInvoiceLines()
    var
        Vendor: array[2] of Record Vendor;
        PurchaseLine: Record "Purchase Line";
        StatementsForTenLines: BigInteger;
        StatementsForThousandLines: BigInteger;
        LineNo: Integer;
    begin
        // [SCENARIO 658521] Unmatched invoices do not trigger one matching lookup per invoice, even with an unrelated order.
        Initialize();

        // [GIVEN] Two vendors with ten and 1,000 unmatched invoice lines, respectively, and no purchase orders.
        LibraryPurchase.CreateVendor(Vendor[1]);
        LibraryPurchase.CreateVendor(Vendor[2]);
        for LineNo := 1 to 10 do
            MockVendorPurchaseLine(PurchaseLine, Vendor[1]."No.", PurchaseLine."Document Type"::Invoice, 1, 1);
        for LineNo := 1 to 1000 do
            MockVendorPurchaseLine(PurchaseLine, Vendor[2]."No.", PurchaseLine."Document Type"::Invoice, 1, 1);

        // [WHEN] Compare matching for ten and 1,000 unmatched invoice lines.
        StatementsForTenLines := MeasureVendorMatchingSqlStatements(Vendor[1]);
        StatementsForThousandLines := MeasureVendorMatchingSqlStatements(Vendor[2]);

        // [THEN] Matching without orders remains within a constant SQL-statement budget.
        Assert.IsTrue(
            StatementsForThousandLines <= StatementsForTenLines + 10,
            StrSubstNo(MatchingSqlBudgetErr, StatementsForThousandLines, StatementsForTenLines));

        // [GIVEN] An unrelated order for each vendor means matching must inspect invoices rather than exit early.
        MockVendorPurchaseLine(PurchaseLine, Vendor[1]."No.", PurchaseLine."Document Type"::Order, 1, 1);
        MockVendorPurchaseLine(PurchaseLine, Vendor[2]."No.", PurchaseLine."Document Type"::Order, 1, 1);

        // [WHEN] Compare the same calculations with an order present.
        StatementsForTenLines := MeasureVendorMatchingSqlStatements(Vendor[1]);
        StatementsForThousandLines := MeasureVendorMatchingSqlStatements(Vendor[2]);

        // [THEN] Batch reads, not per-invoice matching lookups, bound the SQL statements.
        Assert.IsTrue(
            StatementsForThousandLines <= StatementsForTenLines + 10,
            StrSubstNo(MatchingSqlBudgetErr, StatementsForThousandLines, StatementsForTenLines));
    end;

    local procedure MeasureVendorMatchingSqlStatements(Vendor: Record Vendor): BigInteger
    var
        StatementsBefore: BigInteger;
        MatchedAmountLCY: Decimal;
    begin
        StatementsBefore := SessionInformation.SqlStatementsExecuted();
        MatchedAmountLCY := Vendor.GetMatchedOrderAmountLCY();
        StatementsBefore := SessionInformation.SqlStatementsExecuted() - StatementsBefore;
        Assert.AreEqual(0, MatchedAmountLCY, MatchedPurchasesTotalErr);
        exit(StatementsBefore);
    end;

    [ModalPageHandler]
    [Scope('OnPrem')]
    procedure VendorGetReceiptLinesHandler(var GetReceiptLines: TestPage "Get Receipt Lines")
    begin
        GetReceiptLines.FILTER.SetFilter("Document No.", LibraryVariableStorage.DequeueText());
        GetReceiptLines.First();
        GetReceiptLines.OK().Invoke();
    end;

    local procedure VerifyVendorTotalAfterGetOrderLines(ReceiveOrder: Boolean)
    var
        Vendor: Record Vendor;
        PurchaseHeaderOrder: Record "Purchase Header";
        PurchaseHeaderInvoice: Record "Purchase Header";
        PurchaseLineOrder: Record "Purchase Line";
        PurchaseLineInvoice: Record "Purchase Line";
        PurchaseInvoice: TestPage "Purchase Invoice";
        ExpectedAmountLCY: Decimal;
    begin
        Initialize();
        LibraryPurchase.CreateVendor(Vendor);
        LibraryPurchase.CreatePurchHeader(PurchaseHeaderOrder, PurchaseHeaderOrder."Document Type"::Order, Vendor."No.");
        CreatePurchaseLine(PurchaseHeaderOrder, PurchaseLineOrder);
        ExpectedAmountLCY := PurchaseLineOrder."Outstanding Amount (LCY)";
        if ReceiveOrder then
            LibraryPurchase.PostPurchaseDocument(PurchaseHeaderOrder, true, false);
        LibraryPurchase.CreatePurchHeader(PurchaseHeaderInvoice, PurchaseHeaderInvoice."Document Type"::Invoice, Vendor."No.");

        LibraryVariableStorage.Enqueue(PurchaseHeaderOrder."No.");
        PurchaseInvoice.OpenEdit();
        PurchaseInvoice.GoToRecord(PurchaseHeaderInvoice);
        PurchaseInvoice.PurchLines.GetOrderLines.Invoke();
        PurchaseInvoice.Close();
        LibraryVariableStorage.AssertEmpty();

        VerifyVendorMatchedTotal(Vendor, ExpectedAmountLCY);
        Vendor.CalcFields("Outstanding Orders (LCY)", "Amt. Rcd. Not Invoiced (LCY)", "Outstanding Invoices (LCY)");
        Vendor.TestField("Outstanding Invoices (LCY)", ExpectedAmountLCY);
        if ReceiveOrder then
            Vendor.TestField("Amt. Rcd. Not Invoiced (LCY)", ExpectedAmountLCY)
        else
            Vendor.TestField("Outstanding Orders (LCY)", ExpectedAmountLCY);

        PurchaseLineInvoice.SetRange("Document Type", PurchaseHeaderInvoice."Document Type");
        PurchaseLineInvoice.SetRange("Document No.", PurchaseHeaderInvoice."No.");
        PurchaseLineInvoice.SetFilter(Type, '<>%1', PurchaseLineInvoice.Type::" ");
        PurchaseLineInvoice.FindFirst();
        PurchaseLineInvoice.Validate(Quantity, 0);
        PurchaseLineInvoice.Modify(true);
        VerifyVendorMatchedTotal(Vendor, ExpectedAmountLCY);

        PurchaseHeaderInvoice.Delete(true);
        VerifyVendorMatchedTotal(Vendor, ExpectedAmountLCY);
    end;

    local procedure VerifyVendorMatchedTotal(var SourceVendor: Record Vendor; ExpectedAmountLCY: Decimal)
    var
        Vendor: Record Vendor;
        VendorList: TestPage "Vendor List";
        VendorStatistics: TestPage "Vendor Statistics";
    begin
        Vendor.Copy(SourceVendor);
        Assert.AreEqual(ExpectedAmountLCY, Vendor.GetTotalAmountLCY(), 'Vendor table total with the selected FlowFilters.');
        Vendor.SetRange("No.", Vendor."No.");
        VendorStatistics.Trap();
        Page.Run(Page::"Vendor Statistics", Vendor);
        Assert.IsTrue(VendorStatistics.GetTotalAmountLCY.Visible(), FieldIsNotHiddenErr);
        Assert.AreEqual(ExpectedAmountLCY, VendorStatistics.GetTotalAmountLCY.AsDecimal(), 'Vendor Statistics page total with the selected FlowFilters.');
        VendorStatistics.Close();
        Vendor.Copy(SourceVendor);
        Vendor.SetRange("No.", Vendor."No.");
        VendorList.Trap();
        Page.Run(Page::"Vendor List", Vendor);
        Assert.IsTrue(VendorList.VendorStatisticsFactBox.MatchedOrderAmountLCY.Visible(), FieldIsNotHiddenErr);
        Assert.IsTrue(VendorList.VendorStatisticsFactBox.ReturnShpdNotInvAmountLCY.Visible(), FieldIsNotHiddenErr);
        Assert.AreEqual(ExpectedAmountLCY, VendorList.VendorStatisticsFactBox.TotalAmountLCY.AsDecimal(), 'Vendor Statistics FactBox total with the selected FlowFilters.');
        VendorList.VendorStatisticsFactBox.MatchedOrderAmountLCY.AssertEquals(Vendor.GetMatchedOrderAmountLCY());
        VendorList.VendorStatisticsFactBox.ReturnShpdNotInvAmountLCY.AssertEquals(Vendor.GetReturnShpdNotInvAmountLCY());
        VendorList.VendorStatisticsFactBox.GetInvoicedPrepmtAmountLCY.AssertEquals(Vendor.GetInvoicedPrepmtAmountLCY());
        VendorList.Close();
    end;

    local procedure VerifyVendorReceiptCapacityAcrossLinkTypes(QuantitySign: Integer)
    var
        Vendor: Record Vendor;
        PurchaseLineOrder: Record "Purchase Line";
        PurchaseLineInvoice: array[2] of Record "Purchase Line";
        PurchaseReceiptLine: Record "Purch. Rcpt. Line";
        MatchedOrderLine: Record "Matched Order Line";
    begin
        Initialize();
        LibraryPurchase.CreateVendor(Vendor);
        MockVendorPurchaseLine(PurchaseLineOrder, Vendor."No.", PurchaseLineOrder."Document Type"::Order, 10 * QuantitySign, 60 * QuantitySign);
        PurchaseLineOrder."Outstanding Qty. (Base)" := 6 * QuantitySign;
        PurchaseLineOrder."Qty. Rcd. Not Invoiced (Base)" := 4 * QuantitySign;
        PurchaseLineOrder."Amt. Rcd. Not Invoiced (LCY)" := 40 * QuantitySign;
        PurchaseLineOrder.Modify();
        MockVendorPurchaseReceiptLine(PurchaseReceiptLine, PurchaseLineOrder, 2 * QuantitySign, 2);
        MockVendorPurchaseLine(PurchaseLineInvoice[1], Vendor."No.", PurchaseLineInvoice[1]."Document Type"::Invoice, 4 * QuantitySign, 40 * QuantitySign);
        PurchaseLineInvoice[1]."Receipt No." := PurchaseReceiptLine."Document No.";
        PurchaseLineInvoice[1]."Receipt Line No." := PurchaseReceiptLine."Line No.";
        PurchaseLineInvoice[1].Modify();
        MockVendorPurchaseLine(PurchaseLineInvoice[2], Vendor."No.", PurchaseLineInvoice[2]."Document Type"::Invoice, 4 * QuantitySign, 40 * QuantitySign);
        MatchedOrderLine := MockVendorOrderMatch(PurchaseLineInvoice[2], PurchaseLineOrder, 4 * QuantitySign);
        MatchedOrderLine."Matched Rcpt./Shpt. Line SysId" := PurchaseReceiptLine.SystemId;
        MatchedOrderLine.Insert();

        VerifyVendorMatchedTotal(Vendor, 140 * QuantitySign);
        Assert.AreEqual(40 * QuantitySign, Vendor.GetMatchedOrderAmountLCY(), MatchedPurchasesTotalErr);

        PurchaseLineInvoice[1]."Outstanding Qty. (Base)" := 2 * QuantitySign;
        PurchaseLineInvoice[1]."Outstanding Amount (LCY)" := 20 * QuantitySign;
        PurchaseLineInvoice[1].Modify();
        VerifyVendorMatchedTotal(Vendor, 120 * QuantitySign);

        PurchaseLineInvoice[2]."Outstanding Qty. (Base)" := QuantitySign;
        PurchaseLineInvoice[2]."Outstanding Amount (LCY)" := 10 * QuantitySign;
        PurchaseLineInvoice[2].Modify();
        VerifyVendorMatchedTotal(Vendor, 100 * QuantitySign);

        PurchaseReceiptLine."Quantity Invoiced" := QuantitySign;
        PurchaseReceiptLine."Qty. Invoiced (Base)" := 2 * QuantitySign;
        PurchaseReceiptLine."Qty. Rcd. Not Invoiced" := QuantitySign;
        PurchaseReceiptLine.Modify();
        VerifyVendorMatchedTotal(Vendor, 110 * QuantitySign);

        PurchaseReceiptLine."Quantity Invoiced" := PurchaseReceiptLine.Quantity;
        PurchaseReceiptLine."Qty. Invoiced (Base)" := PurchaseReceiptLine."Quantity (Base)";
        PurchaseReceiptLine."Qty. Rcd. Not Invoiced" := 0;
        PurchaseReceiptLine.Modify();
        VerifyVendorMatchedTotal(Vendor, 130 * QuantitySign);
    end;

    local procedure MockVendorPurchaseReceiptLine(var PurchaseReceiptLine: Record "Purch. Rcpt. Line"; PurchaseLineOrder: Record "Purchase Line"; Quantity: Decimal; QuantityPerUnitOfMeasure: Decimal)
    var
        UnitOfMeasureManagement: Codeunit "Unit of Measure Management";
    begin
        Clear(PurchaseReceiptLine);
        PurchaseReceiptLine."Document No." := LibraryUtility.GenerateRandomCode(PurchaseReceiptLine.FieldNo("Document No."), Database::"Purch. Rcpt. Line");
        PurchaseReceiptLine."Line No." := 10000;
        PurchaseReceiptLine."Order No." := PurchaseLineOrder."Document No.";
        PurchaseReceiptLine."Order Line No." := PurchaseLineOrder."Line No.";
        PurchaseReceiptLine.Quantity := Quantity;
        PurchaseReceiptLine."Quantity (Base)" := UnitOfMeasureManagement.CalcBaseQty(Quantity, QuantityPerUnitOfMeasure);
        PurchaseReceiptLine."Qty. Rcd. Not Invoiced" := Quantity;
        PurchaseReceiptLine."Qty. per Unit of Measure" := QuantityPerUnitOfMeasure;
        PurchaseReceiptLine.Insert();
    end;

    local procedure MockVendorPurchaseLine(var PurchaseLine: Record "Purchase Line"; VendorNo: Code[20]; DocumentType: Enum "Purchase Document Type"; QuantityBase: Decimal; OutstandingAmountLCY: Decimal)
    begin
        PurchaseLine.Init();
        PurchaseLine."Document Type" := DocumentType;
        PurchaseLine."Document No." := LibraryUtility.GenerateRandomCode(PurchaseLine.FieldNo("Document No."), Database::"Purchase Line");
        PurchaseLine."Pay-to Vendor No." := VendorNo;
        PurchaseLine.Quantity := QuantityBase;
        PurchaseLine."Quantity (Base)" := QuantityBase;
        PurchaseLine."Outstanding Qty. (Base)" := QuantityBase;
        PurchaseLine."Outstanding Amount (LCY)" := OutstandingAmountLCY;
        PurchaseLine.Insert();
    end;

    local procedure MockVendorOrderMatch(PurchaseLineInvoice: Record "Purchase Line"; PurchaseLineOrder: Record "Purchase Line"; QuantityBase: Decimal) MatchedOrderLine: Record "Matched Order Line"
    begin
        MatchedOrderLine."Document Line SystemId" := PurchaseLineInvoice.SystemId;
        MatchedOrderLine."Matched Order Line SystemId" := PurchaseLineOrder.SystemId;
        MatchedOrderLine."Qty. to Invoice" := QuantityBase;
        MatchedOrderLine."Qty. to Invoice (Base)" := QuantityBase;
        MatchedOrderLine.Insert();
    end;

    [ModalPageHandler]
    [Scope('OnPrem')]
    procedure MatchedPurchaseOrderLinesLookupHandler(var PurchaseLines: TestPage "Purchase Lines")
    begin
        PurchaseLines.Filter.SetFilter("Document No.", LibraryVariableStorage.DequeueText());
        PurchaseLines.First();
        PurchaseLines.OK().Invoke();
    end;

    local procedure Initialize()
    var
        LibraryERMCountryData: Codeunit "Library - ERM Country Data";
    begin
        LibraryTestInitialize.OnTestInitialize(CODEUNIT::"ERM Vendor Statistics");
        // Lazy Setup.
        if IsInitialized then
            exit;
        LibraryTestInitialize.OnBeforeTestSuiteInitialize(CODEUNIT::"ERM Vendor Statistics");
        LibraryERMCountryData.CreateVATData();
        LibraryERMCountryData.UpdateGeneralPostingSetup();
        LibraryERMCountryData.UpdatePurchasesPayablesSetup();
        LibraryERMCountryData.UpdateGeneralLedgerSetup();
        IsInitialized := true;
        Commit();
        LibraryTestInitialize.OnAfterTestSuiteInitialize(CODEUNIT::"ERM Vendor Statistics");
    end;

    local procedure VerifyVendorStatistics(VendorNo: Code[20]; BalanceLCY: Decimal; OutstandingOrdersLCY: Decimal; AmtRcdNotInvoicedLCY: Decimal; TotalAmountLCY: Decimal; BalanceDueLCY: Decimal)
    var
        VendorStatistics: TestPage "Vendor Statistics";
    begin
        VendorStatistics.OpenView();
        VendorStatistics.FILTER.SetFilter("No.", VendorNo);
        VendorStatistics."Balance (LCY)".AssertEquals(BalanceLCY);
        VendorStatistics."Outstanding Orders (LCY)".AssertEquals(OutstandingOrdersLCY);
        VendorStatistics."Amt. Rcd. Not Invoiced (LCY)".AssertEquals(AmtRcdNotInvoicedLCY);
        VendorStatistics.GetTotalAmountLCY.AssertEquals(TotalAmountLCY);
        VendorStatistics."Balance Due (LCY)".AssertEquals(BalanceDueLCY);
    end;

    local procedure CreatePurchaseHeader(var PurchaseHeader: Record "Purchase Header")
    var
        VendorNo: Code[20];
    begin
        if PurchaseHeader."Buy-from Vendor No." = '' then
            VendorNo := CreateVendorWithCurrency()
        else
            VendorNo := PurchaseHeader."Buy-from Vendor No.";
        LibraryPurchase.CreatePurchHeader(PurchaseHeader, PurchaseHeader."Document Type"::Order, VendorNo);
        PurchaseHeader.Validate("Vendor Invoice No.", PurchaseHeader."No.");
        PurchaseHeader.SetHideValidationDialog(true);
        PurchaseHeader.Modify(true);
    end;

    local procedure CreatePurchaseLine(PurchaseHeader: Record "Purchase Header"; var PurchaseLine: Record "Purchase Line")
    var
        Item: Record Item;
    begin
        LibraryInventory.CreateItem(Item);
        LibraryPurchase.CreatePurchaseLine(
          PurchaseLine, PurchaseHeader, PurchaseLine.Type::Item, Item."No.", LibraryRandom.RandDec(20, 1));

        // Use random value, because value is not important here.
        PurchaseLine.Validate("Direct Unit Cost", LibraryRandom.RandDec(100, 2));
        PurchaseLine.Modify(true);
    end;

    local procedure CreateAndPostPurchaseDocument(VendorNo: Code[20]; CurrencyCode: Code[10]): Decimal
    var
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
    begin
        PurchaseHeader."Buy-from Vendor No." := VendorNo;
        CreatePurchaseHeader(PurchaseHeader);
        PurchaseHeader.Validate("Currency Code", CurrencyCode);
        PurchaseHeader.Modify(true);
        CreatePurchaseLine(PurchaseHeader, PurchaseLine);
        LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, true);
        exit(PurchaseLine."Amount Including VAT");
    end;

    local procedure CreateVendorWithCurrency(): Code[20]
    var
        Currency: Record Currency;
        Vendor: Record Vendor;
    begin
        // Filter Currency to Avoid Invoice Rounding Issues
        FindCurrency(Currency);
        LibraryPurchase.CreateVendor(Vendor);
        Vendor.Validate("Currency Code", Currency.Code);
        Vendor.Modify(true);
        exit(Vendor."No.");
    end;

    local procedure CreateBasicVendorLedgerEntry(var VendorLedgerEntry: Record "Vendor Ledger Entry"; VendorNo: Code[20])
    begin
        VendorLedgerEntry.Init();
        VendorLedgerEntry."Entry No." := LibraryUtility.GetNewRecNo(VendorLedgerEntry, VendorLedgerEntry.FieldNo("Entry No."));
        VendorLedgerEntry."Posting Date" := WorkDate();
        VendorLedgerEntry."Vendor No." := VendorNo;
        VendorLedgerEntry.Open := true;
        VendorLedgerEntry.Insert();
    end;

    local procedure CreateVendorLedgerEntryWithDueDate(var VendorLedgEntry: Record "Vendor Ledger Entry"; VendorNo: Code[20]; DueDate: Date)
    begin
        CreateBasicVendorLedgerEntry(VendorLedgEntry, VendorNo);
        VendorLedgEntry.Validate("Due Date", DueDate);
        VendorLedgEntry.Modify(true);
    end;

    local procedure MockDetailedVendorLedgerEntryWithDueDate(var DetailedVendorLedgEntry: Record "Detailed Vendor Ledg. Entry"; VendorLedgerEntry: Record "Vendor Ledger Entry")
    begin
        DetailedVendorLedgEntry.Init();
        DetailedVendorLedgEntry."Entry No." := LibraryUtility.GetNewRecNo(DetailedVendorLedgEntry, DetailedVendorLedgEntry.FieldNo("Entry No."));
        DetailedVendorLedgEntry."Posting Date" := WorkDate();
        DetailedVendorLedgEntry."Vendor Ledger Entry No." := VendorLedgerEntry."Entry No.";
        DetailedVendorLedgEntry."Initial Entry Due Date" := VendorLedgerEntry."Due Date";
        DetailedVendorLedgEntry."Vendor No." := VendorLedgerEntry."Vendor No.";
        DetailedVendorLedgEntry.Amount := LibraryRandom.RandDec(1000, 2);
        DetailedVendorLedgEntry.Insert();
    end;

    local procedure MockDetailedVendorLedgerEntryWithPostingDate(var DetailedVendorLedgEntry: Record "Detailed Vendor Ledg. Entry"; VendorLedgerEntry: Record "Vendor Ledger Entry"; PostingDate: Date)
    begin
        DetailedVendorLedgEntry.Init();
        DetailedVendorLedgEntry."Entry No." := LibraryUtility.GetNewRecNo(DetailedVendorLedgEntry, DetailedVendorLedgEntry.FieldNo("Entry No."));
        DetailedVendorLedgEntry."Posting Date" := PostingDate;
        DetailedVendorLedgEntry."Vendor Ledger Entry No." := VendorLedgerEntry."Entry No.";
        DetailedVendorLedgEntry."Vendor No." := VendorLedgerEntry."Vendor No.";
        DetailedVendorLedgEntry.Amount := LibraryRandom.RandDec(1000, 2);
        DetailedVendorLedgEntry.Insert();
    end;

    local procedure FindCurrency(var Currency: Record Currency)
    begin
        Currency.SetRange("Invoice Rounding Precision", LibraryERM.GetAmountRoundingPrecision());
        LibraryERM.FindCurrency(Currency);
    end;

    local procedure FindDocumentNo(VendorNo: Code[20]): Code[20]
    var
        PurchInvHeader: Record "Purch. Inv. Header";
    begin
        PurchInvHeader.SetRange("Buy-from Vendor No.", VendorNo);
        PurchInvHeader.FindFirst();
        exit(PurchInvHeader."No.");
    end;

    local procedure InvokeVendStatsByCurrLinesFromVendorList(var VendStatsByCurrLines: TestPage "Vend. Stats. by Curr. Lines"; VendorNo: Code[20])
    var
        VendorList: TestPage "Vendor List";
    begin
        VendorList.OpenView();
        VendorList.FILTER.SetFilter("No.", VendorNo);
        VendStatsByCurrLines.Trap();
        VendorList."Statistics by C&urrencies".Invoke();
    end;

    local procedure InvokeVendStatsByCurrLinesFromVendorCard(var VendStatsByCurrLines: TestPage "Vend. Stats. by Curr. Lines"; VendorNo: Code[20])
    var
        VendorCard: TestPage "Vendor Card";
    begin
        VendorCard.OpenView();
        VendorCard.FILTER.SetFilter("No.", VendorNo);
        VendStatsByCurrLines.Trap();
        VendorCard."Statistics by C&urrencies".Invoke();
    end;

    local procedure PostPartialPaymentForVendor(VendorNo: Code[20]; InvoiceAmountLCY: Decimal): Decimal
    var
        GenJournalBatch: Record "Gen. Journal Batch";
        GenJournalLine: Record "Gen. Journal Line";
        GLAccount: Record "G/L Account";
    begin
        LibraryERM.SelectGenJnlBatch(GenJournalBatch);
        LibraryERM.ClearGenJournalLines(GenJournalBatch);
        LibraryERM.CreateGLAccount(GLAccount);
        LibraryERM.CreateGeneralJnlLine(
          GenJournalLine, GenJournalBatch."Journal Template Name", GenJournalBatch.Name, GenJournalLine."Document Type"::Payment,
          GenJournalLine."Account Type"::Vendor, VendorNo, InvoiceAmountLCY / LibraryRandom.RandIntInRange(2, 4));
        GenJournalLine.Validate("Bal. Account Type", GenJournalLine."Bal. Account Type"::"G/L Account");
        GenJournalLine.Validate("Bal. Account No.", GLAccount."No.");
        GenJournalLine.Validate("Applies-to Doc. Type", GenJournalLine."Applies-to Doc. Type"::Invoice);
        GenJournalLine.Validate("Applies-to Doc. No.", FindDocumentNo(VendorNo));
        GenJournalLine.Modify(true);
        LibraryERM.PostGeneralJnlLine(GenJournalLine);
        exit(GenJournalLine.Amount);
    end;

    local procedure PostPaymentForVendor(VendorNo: Code[20]; PostingDate: Date): Decimal
    var
        GenJournalBatch: Record "Gen. Journal Batch";
        GenJournalLine: Record "Gen. Journal Line";
        GLAccount: Record "G/L Account";
    begin
        LibraryERM.SelectGenJnlBatch(GenJournalBatch);
        LibraryERM.ClearGenJournalLines(GenJournalBatch);
        LibraryERM.CreateGLAccount(GLAccount);
        LibraryERM.CreateGeneralJnlLine(
          GenJournalLine, GenJournalBatch."Journal Template Name", GenJournalBatch.Name, GenJournalLine."Document Type"::Payment,
          GenJournalLine."Account Type"::Vendor, VendorNo, LibraryRandom.RandDec(1000, 2));
        GenJournalLine.Validate("Posting Date", PostingDate);
        GenJournalLine.Validate("Bal. Account Type", GenJournalLine."Bal. Account Type"::"G/L Account");
        GenJournalLine.Validate("Bal. Account No.", GLAccount."No.");
        GenJournalLine.Modify(true);
        LibraryERM.PostGeneralJnlLine(GenJournalLine);
        exit(-GenJournalLine.Amount);
    end;

    local procedure ReversePayment(VendorNo: Code[20]; PostingDate: Date)
    var
        VendorLedgerEntry: Record "Vendor Ledger Entry";
    begin
        VendorLedgerEntry.SetRange("Vendor No.", VendorNo);
        VendorLedgerEntry.SetRange("Posting Date", PostingDate);
        VendorLedgerEntry.FindFirst();
        LibraryERM.ReverseTransaction(VendorLedgerEntry."Transaction No.");
    end;

    local procedure MockDtldVendLedgEntry(var DetailedVendorLedgEntry: Record "Detailed Vendor Ledg. Entry"; VendNo: Code[20]; PostingDate: Date; InitialEntryDueDate: Date)
    begin
        DetailedVendorLedgEntry."Entry No." :=
          LibraryUtility.GetNewRecNo(DetailedVendorLedgEntry, DetailedVendorLedgEntry.FieldNo("Entry No."));
        DetailedVendorLedgEntry."Vendor No." := VendNo;
        DetailedVendorLedgEntry."Posting Date" := PostingDate;
        DetailedVendorLedgEntry."Initial Entry Due Date" := InitialEntryDueDate;
        DetailedVendorLedgEntry.Amount := LibraryRandom.RandDec(100, 2);
        DetailedVendorLedgEntry."Amount (LCY)" := LibraryRandom.RandDec(100, 2);
        DetailedVendorLedgEntry.Insert();
    end;

    local procedure MockPurchLine(VendNo: Code[20]; DocType: Enum "Purchase Document Type"; OutstandingAmountLCY: Decimal; AmtRcdNotInvoicedLCY: Decimal)
    var
        PurchaseLine: Record "Purchase Line";
    begin
        PurchaseLine.Init();
        PurchaseLine."Document Type" := DocType;
        PurchaseLine."Document No." :=
          LibraryUtility.GenerateRandomCode(PurchaseLine.FieldNo("Document No."), DATABASE::"Purchase Line");
        PurchaseLine."Pay-to Vendor No." := VendNo;
        PurchaseLine."Outstanding Amount (LCY)" := OutstandingAmountLCY;
        PurchaseLine."Amt. Rcd. Not Invoiced (LCY)" := AmtRcdNotInvoicedLCY;
        PurchaseLine.Insert();
    end;

    [ConfirmHandler]
    [Scope('OnPrem')]
    procedure ConfirmHandlerYes(Message: Text; var Response: Boolean)
    begin
        Response := true;
    end;

    [MessageHandler]
    [Scope('OnPrem')]
    procedure MessageHandler(Message: Text)
    begin
    end;

    [ModalPageHandler]
    [Scope('OnPrem')]
    procedure VendorLedgerEntriesPageHandler(var VendorLedgerEntries: TestPage "Vendor Ledger Entries")
    begin
        // Page handler to verify that Vendor Ledger Entries page opens on drill-down
        // The page should be filtered to show the last purchase entry
        Assert.IsTrue(VendorLedgerEntries.First(), 'Vendor Ledger Entries page should contain records');
    end;

    [ModalPageHandler]
    [Scope('OnPrem')]
    procedure ItemLookupModalPageHandler(var ItemLookup: TestPage "Item Lookup")
    var
        ItemCount: Integer;
    begin
        // Modal page handler to count items in the drill-down list
        ItemCount := 0;
        if ItemLookup.First() then
            repeat
                ItemCount += 1;
            until not ItemLookup.Next();
        LibraryVariableStorage.Enqueue(ItemCount);
    end;

    local procedure VerifyFiltersOnVendStatsByCurrLinesPage(VendStatsByCurrLines: TestPage "Vend. Stats. by Curr. Lines"; CurrencyCode: Code[10]; VendorBalance: Decimal)
    begin
        VendStatsByCurrLines.FILTER.SetFilter(Code, CurrencyCode);
        VendStatsByCurrLines."Vendor Balance".AssertEquals(VendorBalance);
    end;
}