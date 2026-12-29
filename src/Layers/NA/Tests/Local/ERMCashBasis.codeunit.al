codeunit 144056 "ERM Cash Basis"
{
    Subtype = Test;
    TestPermissions = Disabled;
    EventSubscriberInstance = Manual;

    trigger OnRun()
    begin
        // [FEATURE] [Unrealized VAT] [Cash Basis]
    end;

    var
        Assert: Codeunit Assert;
        LibraryERM: Codeunit "Library - ERM";
        LibraryERMCountryData: Codeunit "Library - ERM Country Data";
        LibraryInventory: Codeunit "Library - Inventory";
        LibraryPurchase: Codeunit "Library - Purchase";
        LibrarySales: Codeunit "Library - Sales";
        LibraryUtility: Codeunit "Library - Utility";
        LibrarySetupStorage: Codeunit "Library - Setup Storage";
        LibraryRandom: Codeunit "Library - Random";
        IsInitialized: Boolean;
        ReservedVATEntryNo: BigInteger;
        AmountErr: Label '%1 must be %2 in %3.', Comment = '%1 = Amount FieldCaption, %2 = Amount Value, %3 = Record TableCaption';
        VATPostingGroupMustBeErr: Label 'must be %1', Comment = '%1 = VAT product posting group code';
        ConfirmPostingAfterWorkingDateQst: Label 'The posting date of one or more journal lines is after the working date. Do you want to continue?';

    [Test]
    [Scope('OnPrem')]
    [HandlerFunctions('ConfirmPostingAfterWorkingDateHandler')]
    procedure VATRealizedGainLossForCustomerLCYPaymentToFCYInvoice()
    var
        CustLedgerEntry: Record "Cust. Ledger Entry";
        Currency: Record Currency;
        GenJournalLine: Record "Gen. Journal Line";
        SalesLine: Record "Sales Line";
        VATPostingSetup: Record "VAT Posting Setup";
        CustomerNo: Code[20];
        ItemNo: Code[20];
        InvoiceNo: Code[20];
        PostingDate: Date;
        RateFactor: Decimal;
        RateFactor2: Decimal;
    begin
        // [FEATURE] [Sales]
        // [SCENARIO] VAT Realized Gain/Loss for LCY payment to FCY invoice for Customer.

        // [GIVEN] Create Currency. Create Customer and Item with VAT Posting Group.
        Initialize();
        GeneralSetupForRealizedVAT(
          Currency, VATPostingSetup, VATPostingSetup."Unrealized VAT Type"::"Cash Basis", ItemNo, PostingDate, RateFactor, RateFactor2);
        CustomerNo := CreateCustomer(Currency.Code, VATPostingSetup."VAT Bus. Posting Group");

        // [GIVEN] Create and post Sales Order.
        InvoiceNo :=
          CreateAndPostSalesDocument(
            SalesLine, CustomerNo, SalesLine."Document Type"::Order, SalesLine.Type::Item, ItemNo,
            LibraryRandom.RandInt(10), LibraryRandom.RandInt(10));

        LibraryERM.FindCustomerLedgerEntry(CustLedgerEntry, CustLedgerEntry."Document Type"::Invoice, InvoiceNo);
        CustLedgerEntry.CalcFields("Amount (LCY)");

        // [WHEN] Create and post Payment Journal Line.
        CreateAndPostPaymentGenJournalLine(
          GenJournalLine, GenJournalLine."Account Type"::Customer, CustomerNo,
          InvoiceNo, -CustLedgerEntry."Amount (LCY)" / RateFactor * RateFactor2, PostingDate);

        // [THEN] Verify VAT Realized Loss Amount for customer.
        VerifyGLEntryForRealizedVAT(
          GenJournalLine."Document No.", Currency."Realized Gains Acc.",
          Round(SalesLine.Amount * SalesLine."VAT %" / 100 * (RateFactor2 - RateFactor),
            Currency."Amount Rounding Precision"));
    end;

    [Test]
    [Scope('OnPrem')]
    [HandlerFunctions('ConfirmPostingAfterWorkingDateHandler')]
    procedure VATRealizedGainLossForVendorLCYPaymentToFCYInvoice()
    var
        Currency: Record Currency;
        GenJournalLine: Record "Gen. Journal Line";
        PurchaseLine: Record "Purchase Line";
        VendorLedgerEntry: Record "Vendor Ledger Entry";
        VATPostingSetup: Record "VAT Posting Setup";
        ItemNo: Code[20];
        InvoiceNo: Code[20];
        VendorNo: Code[20];
        PostingDate: Date;
        RateFactor: Decimal;
        RateFactor2: Decimal;
    begin
        // [FEATURE] [Purchase]
        // [SCENARIO] VAT Realized Gain/Loss for LCY payment to FCY invoice for Vendor.

        // [GIVEN] Create Currency. Create Vendor and Item with VAT Posting Group.
        Initialize();
        GeneralSetupForRealizedVAT(
          Currency, VATPostingSetup, VATPostingSetup."Unrealized VAT Type"::"Cash Basis", ItemNo, PostingDate, RateFactor, RateFactor2);
        VendorNo := CreateVendor(Currency.Code, VATPostingSetup."VAT Bus. Posting Group");

        // [GIVEN] Create and post Purchase Order.
        InvoiceNo :=
          CreateAndPostPurchaseDocument(
            PurchaseLine, PurchaseLine."Document Type"::Order, VendorNo, ItemNo, PurchaseLine.Type::Item,
            LibraryRandom.RandInt(10), LibraryRandom.RandInt(10));

        LibraryERM.FindVendorLedgerEntry(VendorLedgerEntry, VendorLedgerEntry."Document Type"::Invoice, InvoiceNo);
        VendorLedgerEntry.CalcFields("Amount (LCY)");

        // [WHEN] Create and post Payment Journal Line.
        CreateAndPostPaymentGenJournalLine(
          GenJournalLine, GenJournalLine."Account Type"::Vendor, VendorNo,
          InvoiceNo, Abs(VendorLedgerEntry."Amount (LCY)") / RateFactor * RateFactor2, PostingDate);

        // [THEN] Verify VAT Realized Gain Amount for vendor.
        VerifyGLEntryForRealizedVAT(
          GenJournalLine."Document No.", Currency."Realized Losses Acc.",
          Round(-PurchaseLine.Amount * PurchaseLine."VAT %" / 100 * (RateFactor2 - RateFactor),
            Currency."Amount Rounding Precision"));
    end;

    [Test]
    [Scope('OnPrem')]
    [HandlerFunctions('ConfirmPostingAfterWorkingDateHandler')]
    procedure RealizedVATAmountInExchRateOfPaymentWhenFCYPaymentToFCYInvoice()
    var
        Currency: Record Currency;
        GenJournalLine: Record "Gen. Journal Line";
        PurchaseLine: Record "Purchase Line";
        VATPostingSetup: Record "VAT Posting Setup";
        ItemNo: Code[20];
        InvoiceNo: Code[20];
        VendorNo: Code[20];
        PostingDate: Date;
        RateFactorX: Decimal;
        RateFactorY: Decimal;
    begin
        // [FEATURE] [Purchase]
        // [SCENARIO TFS118222] Payment in FCY is applied to Invoice in FCY with unrealized VAT. Realized VAT is posted with the Exchange Rate of the Payment.
        Initialize();

        // [GIVEN] Create Currency with Exchange Rates. Create Vendor with Unrealized VAT setup.
        GeneralSetupForRealizedVAT(
          Currency, VATPostingSetup, VATPostingSetup."Unrealized VAT Type"::"Cash Basis", ItemNo, PostingDate, RateFactorX, RateFactorY);
        VendorNo := CreateVendor(Currency.Code, VATPostingSetup."VAT Bus. Posting Group");
        // [GIVEN] Posted Purchase Invoice in FCY (Exch Rate = X)
        InvoiceNo :=
          CreateAndPostPurchaseDocument(
            PurchaseLine, PurchaseLine."Document Type"::Order, VendorNo, ItemNo, PurchaseLine.Type::Item,
            LibraryRandom.RandInt(10), LibraryRandom.RandInt(10));

        // [WHEN] Post Payment in FCY (Exch Rate = Y) and apply to Invoice
        CreateAndPostPaymentGenJournalLineWithCurrency(
          GenJournalLine, GenJournalLine."Account Type"::Vendor, VendorNo,
          InvoiceNo, CalcVendInvoiceAmount(InvoiceNo), PostingDate, Currency.Code, 1 / RateFactorY);

        // [THEN] Realized VAT amount in LCY calculated with Exch Rate = Y.
        VerifyGLEntryForRealizedVAT(
          GenJournalLine."Document No.", VATPostingSetup."Purchase VAT Account",
          Round(PurchaseLine.Amount * PurchaseLine."VAT %" / 100 * RateFactorY, Currency."Amount Rounding Precision"));
    end;

    [Test]
    [Scope('OnPrem')]
    [HandlerFunctions('ConfirmPostingAfterWorkingDateHandler')]
    procedure RealizedVATAmountInExchRateOfPaymentWhenFCYPaymentToFCYInvoiceUnapplyPurchase()
    var
        Currency: Record Currency;
        GenJournalLine: Record "Gen. Journal Line";
        PurchaseLine: Record "Purchase Line";
        VATPostingSetup: Record "VAT Posting Setup";
        VendorLedgerEntry: Record "Vendor Ledger Entry";
        VATEntry: Record "VAT Entry";
        ItemNo: Code[20];
        InvoiceNo: Code[20];
        VendorNo: Code[20];
        PostingDate: Date;
        RateFactorX: Decimal;
        RateFactorY: Decimal;
        VATAmount: Decimal;
    begin
        // [FEATURE] [Purchase]
        // [SCENARIO 381218] VAT Entries for unapplied Vendor Payment in FCY with unrealized VAT are posted with Exh.Rate of Payment.
        Initialize();

        // [GIVEN] Currency with Exchange Rates assigned to Vendor with Unrealized VAT setup.
        GeneralSetupForRealizedVAT(
          Currency, VATPostingSetup, VATPostingSetup."Unrealized VAT Type"::"Cash Basis", ItemNo, PostingDate, RateFactorX, RateFactorY);
        VendorNo := CreateVendor(Currency.Code, VATPostingSetup."VAT Bus. Posting Group");
        // [GIVEN] Posted Purchase Invoice in FCY (Exch Rate = "X"), Unrealized VAT Amount = 10.22 Unrealized VAT Base = 102.24
        InvoiceNo :=
          CreateAndPostPurchaseDocument(
            PurchaseLine, PurchaseLine."Document Type"::Order, VendorNo, ItemNo, PurchaseLine.Type::Item,
            LibraryRandom.RandInt(10), LibraryRandom.RandInt(10));
        VATAmount := Round(PurchaseLine.Amount * PurchaseLine."VAT %" / 100 * RateFactorY, Currency."Amount Rounding Precision");
        FindVATEntry(VATEntry, VATEntry.Type::Purchase, VATEntry."Document Type"::Invoice, InvoiceNo);
        VATEntry.TestField("Realized Amount", 0);
        VATEntry.TestField("Realized Base", 0);

        // [GIVEN] Applied Payment in FCY (Exch Rate = "Y")
        CreateAndPostPaymentGenJournalLineWithCurrency(
          GenJournalLine, GenJournalLine."Account Type"::Vendor, VendorNo,
          InvoiceNo, CalcVendInvoiceAmount(InvoiceNo), PostingDate, Currency.Code, 1 / RateFactorY);
        // [GIVEN] VAT Entry has Base and Amount calculated with Exch Rate = "Y", VAT Amount = 10.46, VAT Base = 104.64
        VerifyVATAmountsInLastPmtVATEntry(
          VATEntry.Type::Purchase, GenJournalLine."Document No.",
          VATAmount, Round(PurchaseLine.Amount * RateFactorY, Currency."Amount Rounding Precision"));
        // [GIVEN] Invoice VAT Entry has Realized VAT Amount = -0.24(10.22 - 10.46), Realized VAT Base = -2.4 (102.24 - 104.64)
        VerifyRealizedVATAmountsInVATEntry(
          VATEntry.Type::Purchase, VATEntry."Document Type"::Invoice, InvoiceNo,
          VATEntry."Unrealized Amount" - VATAmount,
          VATEntry."Unrealized Base" - Round(PurchaseLine.Amount * RateFactorY, Currency."Amount Rounding Precision"),
          Currency."Amount Rounding Precision");

        // [WHEN] Unapply payment Vendor Ledger Entry
        LibraryERM.FindVendorLedgerEntry(VendorLedgerEntry, GenJournalLine."Document Type", GenJournalLine."Document No.");
        LibraryERM.UnapplyVendorLedgerEntry(VendorLedgerEntry);

        // [THEN] Unapplied G/L Entry for Purchase VAT Account has amount in LCY calculated with Exch Rate = "Y" = -10.46
        // [THEN] Unapplied G/L Entry for Realized Losses of VAT has amount = 0.24
        VerifyGLEntryForRealizedVAT(
          GenJournalLine."Document No.", VATPostingSetup."Purchase VAT Account", -VATAmount);
        VerifyGLEntryForRealizedVAT(
          GenJournalLine."Document No.", Currency."Realized Losses Acc.",
          -VATEntry."Unrealized Amount" + VATAmount);

        // [THEN] VAT Entry for unapplication is created with Exch Rate = "Y"
        VerifyVATAmountsInLastPmtVATEntry(
          VATEntry.Type::Purchase, GenJournalLine."Document No.",
          -VATAmount, -Round(PurchaseLine.Amount * RateFactorY, Currency."Amount Rounding Precision"));
        // [THEN] VAT Entry of the Invoice has 'Remaining Unrealized Amount' = 10.22 and 'Remaining Unrealized Base' = 102.24
        VerifyRemainingUnrealizedVATAmountAndVATBase(InvoiceNo, VATEntry."Unrealized Amount", VATEntry."Unrealized Base");
    end;

    [Test]
    [Scope('OnPrem')]
    [HandlerFunctions('ConfirmPostingAfterWorkingDateHandler')]
    procedure RealizedVATAmountInExchRateOfPaymentWhenFCYPaymentToFCYInvoiceUnapplySales()
    var
        Currency: Record Currency;
        GenJournalLine: Record "Gen. Journal Line";
        SalesLine: Record "Sales Line";
        VATPostingSetup: Record "VAT Posting Setup";
        CustLedgerEntry: Record "Cust. Ledger Entry";
        VATEntry: Record "VAT Entry";
        ItemNo: Code[20];
        InvoiceNo: Code[20];
        CustomerNo: Code[20];
        PostingDate: Date;
        RateFactorX: Decimal;
        RateFactorY: Decimal;
        VATAmount: Decimal;
    begin
        // [FEATURE] [Sales]
        // [SCENARIO 319666] VAT Entries for unapplied Customer Payment in FCY with unrealized VAT are posted with Exh.Rate of Payment.
        Initialize();

        // [GIVEN] Currency with Exchange Rates assigned to Customer with Unrealized VAT setup.
        GeneralSetupForRealizedVAT(
          Currency, VATPostingSetup, VATPostingSetup."Unrealized VAT Type"::"Cash Basis", ItemNo, PostingDate, RateFactorX, RateFactorY);
        CustomerNo := CreateCustomer(Currency.Code, VATPostingSetup."VAT Bus. Posting Group");
        // [GIVEN] Posted Sales Invoice in FCY (Exch Rate = "X"), Unrealized VAT Amount = -10.22 Unrealized VAT Base = -102.24
        InvoiceNo :=
          CreateAndPostSalesDocument(
            SalesLine, CustomerNo, SalesLine."Document Type"::Order, SalesLine.Type::Item, ItemNo,
            LibraryRandom.RandInt(10), LibraryRandom.RandInt(10));
        VATAmount := Round(SalesLine.Amount * SalesLine."VAT %" / 100 * RateFactorY, Currency."Amount Rounding Precision");
        FindVATEntry(VATEntry, VATEntry.Type::Sale, VATEntry."Document Type"::Invoice, InvoiceNo);
        VATEntry.TestField("Realized Amount", 0);
        VATEntry.TestField("Realized Base", 0);

        // [GIVEN] Applied Payment in FCY (Exch Rate = "Y")
        CreateAndPostPaymentGenJournalLineWithCurrency(
          GenJournalLine, GenJournalLine."Account Type"::Customer, CustomerNo,
          InvoiceNo, -CalcCustInvoiceAmount(InvoiceNo), PostingDate, Currency.Code, 1 / RateFactorY);

        // [GIVEN] VAT Entry has Base and Amount calculated with Exch Rate = "Y", VAT Amount = -10.46, VAT Base = -104.64
        VerifyVATAmountsInLastPmtVATEntry(
          VATEntry.Type::Sale, GenJournalLine."Document No.",
          -VATAmount, -Round(SalesLine.Amount * RateFactorY, Currency."Amount Rounding Precision"));

        // [GIVEN] Invoice VAT Entry has Realized VAT Amount = 0.24(-10.22 + 10.46), Realized VAT Base = 2.4 (-102.24 + 104.64)
        VerifyRealizedVATAmountsInVATEntry(
          VATEntry.Type::Sale, VATEntry."Document Type"::Invoice, InvoiceNo,
          VATEntry."Unrealized Amount" + VATAmount,
          VATEntry."Unrealized Base" + Round(SalesLine.Amount * RateFactorY, Currency."Amount Rounding Precision"),
          Currency."Amount Rounding Precision");

        // [WHEN] Unapply payment Customer Ledger Entry
        LibraryERM.FindCustomerLedgerEntry(CustLedgerEntry, GenJournalLine."Document Type", GenJournalLine."Document No.");
        LibraryERM.UnapplyCustomerLedgerEntry(CustLedgerEntry);

        // [THEN] Unapplied G/L Entry for Sales VAT Account has amount in LCY calculated with Exch Rate = "Y" = 10.46
        // [THEN] Unapplied G/L Entry for Realized Gains of VAT has amount = -0.24
        VerifyGLEntryForRealizedVAT(
          GenJournalLine."Document No.", VATPostingSetup."Sales VAT Account", VATAmount);
        VerifyGLEntryForRealizedVAT(
          GenJournalLine."Document No.", Currency."Realized Gains Acc.",
          -VATEntry."Unrealized Amount" - VATAmount);

        // [THEN] VAT Entry for unapplication is created with Exch Rate = "Y"
        VerifyVATAmountsInLastPmtVATEntry(
          VATEntry.Type::Sale, GenJournalLine."Document No.",
          VATAmount, Round(SalesLine.Amount * RateFactorY, Currency."Amount Rounding Precision"));
        // [THEN] VAT Entry of the Invoice has 'Remaining Unrealized Amount' = -10.22 and 'Remaining Unrealized Base' = -102.24
        VerifyRemainingUnrealizedVATAmountAndVATBase(InvoiceNo, VATEntry."Unrealized Amount", VATEntry."Unrealized Base");
    end;

    [Test]
    [Scope('OnPrem')]
    [HandlerFunctions('ConfirmPostingAfterWorkingDateHandler')]
    procedure RealizedVATAmountInManualExchRateOfPaymentFCYToPurchaseInvoiceFCY()
    var
        Currency: Record Currency;
        GenJournalLine: Record "Gen. Journal Line";
        PurchaseLine: Record "Purchase Line";
        VATPostingSetup: Record "VAT Posting Setup";
        VATEntry: Record "VAT Entry";
        ItemNo: Code[20];
        InvoiceNo: Code[20];
        VendorNo: Code[20];
        PostingDate: Date;
        RateFactorX: Decimal;
        RateFactorY: Decimal;
        RateFactorZ: Decimal;
    begin
        // [FEATURE] [Purchase]
        // [SCENARIO TFS120394] Payment in FCY is applied to Purchase Invoice in FCY with unrealized VAT. Realized VAT is posted with the updated Exchange Rate of the Payment.
        Initialize();

        // [GIVEN] Create Currency with Exchange Rates. Create Vendor with Unrealized VAT setup.
        GeneralSetupForRealizedVAT(
          Currency, VATPostingSetup, VATPostingSetup."Unrealized VAT Type"::"Cash Basis", ItemNo, PostingDate, RateFactorX, RateFactorY);
        VendorNo := CreateVendor(Currency.Code, VATPostingSetup."VAT Bus. Posting Group");

        // [GIVEN]  Posted Purchase Invoice in FCY (Exch Rate = X)
        InvoiceNo :=
          CreateAndPostPurchaseDocument(
            PurchaseLine, PurchaseLine."Document Type"::Order, VendorNo, ItemNo, PurchaseLine.Type::Item,
            LibraryRandom.RandInt(10), LibraryRandom.RandInt(10));

        // [GIVEN] Rate Factor for Payment different from Exch Rate Y
        RateFactorZ := RateFactorY + LibraryRandom.RandDec(3, 2);

        // [WHEN] Post Payment in FCY (Exch Rate = Y) and apply to Invoice
        CreateAndPostPaymentGenJournalLineWithCurrency(
          GenJournalLine, GenJournalLine."Account Type"::Vendor, VendorNo,
          InvoiceNo, CalcVendInvoiceAmount(InvoiceNo), PostingDate, Currency.Code, 1 / RateFactorZ);

        // [THEN] G/L Entry has Realized VAT amount in LCY calculated with Exch Rate = Z.
        VerifyGLEntryForRealizedVAT(
          GenJournalLine."Document No.", VATPostingSetup."Purchase VAT Account",
          Round(PurchaseLine.Amount * PurchaseLine."VAT %" / 100 * RateFactorZ, Currency."Amount Rounding Precision"));

        // [THEN] VAT Entry has Realized VAT Amount calculated with Exch Rate = Z. (TFS379865)
        VerifyVATAmountsInLastPmtVATEntry(
          VATEntry.Type::Purchase, GenJournalLine."Document No.",
          Round(PurchaseLine.Amount * PurchaseLine."VAT %" / 100 * RateFactorZ, Currency."Amount Rounding Precision"),
          Round(PurchaseLine.Amount * RateFactorZ, Currency."Amount Rounding Precision"));

        // [THEN] Remaining Unrealized VAT in VAT Entry must be exhausted, (TFS379865)
        VerifyRemainingUnrealizedVATAmountAndVATBase(GenJournalLine."Document No.", 0, 0);
    end;

    [Test]
    [Scope('OnPrem')]
    [HandlerFunctions('ConfirmPostingAfterWorkingDateHandler')]
    procedure RealizedVATAmountInManualExchRateOfPaymentFCYToSalesInvoiceFCY()
    var
        Currency: Record Currency;
        GenJournalLine: Record "Gen. Journal Line";
        SalesLine: Record "Sales Line";
        VATPostingSetup: Record "VAT Posting Setup";
        VATEntry: Record "VAT Entry";
        ItemNo: Code[20];
        InvoiceNo: Code[20];
        CustomerNo: Code[20];
        PostingDate: Date;
        RateFactorX: Decimal;
        RateFactorY: Decimal;
        RateFactorZ: Decimal;
    begin
        // [FEATURE] [Sales]
        // [SCENARIO TFS120394] Payment in FCY is applied to Sales Invoice in FCY with unrealized VAT. Realized VAT is posted with the updated Exchange Rate of the Payment.
        Initialize();

        // [GIVEN] Create Currency with Exchange Rates. Create Customer with Unrealized VAT setup.
        GeneralSetupForRealizedVAT(
          Currency, VATPostingSetup, VATPostingSetup."Unrealized VAT Type"::"Cash Basis", ItemNo, PostingDate, RateFactorX, RateFactorY);
        CustomerNo := CreateCustomer(Currency.Code, VATPostingSetup."VAT Bus. Posting Group");

        // [GIVEN]  Posted Purchase Invoice in FCY (Exch Rate = X)
        InvoiceNo :=
          CreateAndPostSalesDocument(
            SalesLine, CustomerNo, SalesLine."Document Type"::Order, SalesLine.Type::Item, ItemNo,
            LibraryRandom.RandInt(10), LibraryRandom.RandInt(10));

        // [GIVEN] Rate Factor for Payment different from Exch Rate Y
        RateFactorZ := RateFactorY + LibraryRandom.RandDec(3, 2);

        // [WHEN] Post Payment in FCY (Exch Rate = Z) and apply to Invoice
        CreateAndPostPaymentGenJournalLineWithCurrency(
          GenJournalLine, GenJournalLine."Account Type"::Customer, CustomerNo,
          InvoiceNo, -CalcCustInvoiceAmount(InvoiceNo), PostingDate, Currency.Code, 1 / RateFactorZ);

        // [THEN] G/L Entry has Realized VAT amount in LCY calculated with Exch Rate = Z.
        VerifyGLEntryForRealizedVAT(
          GenJournalLine."Document No.", VATPostingSetup."Sales VAT Account",
          -Round(SalesLine.Amount * SalesLine."VAT %" / 100 * RateFactorZ, Currency."Amount Rounding Precision"));

        // [THEN] VAT Entry has Realized VAT Amount calculated with Exch Rate = Z. (TFS379865)
        VerifyVATAmountsInLastPmtVATEntry(
          VATEntry.Type::Sale, GenJournalLine."Document No.",
          -Round(SalesLine.Amount * SalesLine."VAT %" / 100 * RateFactorZ, Currency."Amount Rounding Precision"),
          -Round(SalesLine.Amount * RateFactorZ, Currency."Amount Rounding Precision"));

        // [THEN] Remaining Unrealized VAT in VAT Entry must be exhausted. (TFS379865)
        VerifyRemainingUnrealizedVATAmountAndVATBase(GenJournalLine."Document No.", 0, 0);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure RealizedPercentageVATAdjustExchPaymentFCYtoPurchInvoiceFCY()
    var
        Currency: Record Currency;
        GenJournalLine: Record "Gen. Journal Line";
        MyNotifications: Record "My Notifications";
        PurchaseLine: Record "Purchase Line";
        VATPostingSetup: Record "VAT Posting Setup";
        UnrealizedVATEntry: Record "VAT Entry";
        RealizedVATEntry: Record "VAT Entry";
        InstructionMgt: Codeunit "Instruction Mgt.";
        ItemNo: Code[20];
        InvoiceNo: Code[20];
        VendorNo: Code[20];
        PostingDate: Date;
        RateFactorX: Decimal;
        RateFactorY: Decimal;
    begin
        // [FEATURE] [Purchase]
        // [SCENARIO 363848] Realized VAT is posted with original unrealized amounts after vendor payment with new adjusted exch. rate is applied to invoice in FCY.
        Initialize();
        LibraryERM.DisableMyNotifications(
          CopyStr(UserId(), 1, MaxStrLen(MyNotifications."User Id")), InstructionMgt.GetPostingAfterWorkingDateNotificationId());
        LibraryERM.SetUnrealizedVAT(true);

        // [GIVEN] Create Currency with Exchange Rates. Create Vendor with Percentage Unrealized VAT setup.
        GeneralSetupForRealizedVAT(
          Currency, VATPostingSetup, VATPostingSetup."Unrealized VAT Type"::Percentage, ItemNo, PostingDate, RateFactorX, RateFactorY);
        VendorNo := CreateVendor(Currency.Code, VATPostingSetup."VAT Bus. Posting Group");

        // [GIVEN]  Post Purchase Invoice in FCY (Exch Rate = X)
        InvoiceNo :=
          CreateAndPostPurchaseDocument(
            PurchaseLine, PurchaseLine."Document Type"::Order, VendorNo, ItemNo, PurchaseLine.Type::Item,
            LibraryRandom.RandInt(10), LibraryRandom.RandInt(10));

        // [GIVEN] Run Adjust Exch. Rates report with new posting date (Exch Rate = Y)
        LibraryERM.RunExchRateAdjustmentSimple(Currency.Code, PostingDate, PostingDate);

        // [WHEN] Post Payment in FCY (Exch Rate = Y) and apply to Invoice (fully paid)
        CreatePaymentGenJournalLineWithAppln(
          GenJournalLine, GenJournalLine."Account Type"::Vendor, VendorNo, InvoiceNo,
          Round(CalcVendInvoiceAmount(InvoiceNo)), PostingDate);
        LibraryERM.PostGeneralJnlLine(GenJournalLine);

        FindVATEntry(
          UnrealizedVATEntry, UnrealizedVATEntry.Type::Purchase, UnrealizedVATEntry."Document Type"::Invoice, InvoiceNo);
        FindVATEntry(
          RealizedVATEntry, RealizedVATEntry.Type::Purchase, RealizedVATEntry."Document Type"::Payment, GenJournalLine."Document No.");

        // [THEN] Realized VAT Entry is posted with original Unrealized amounts
        Assert.AreNearlyEqual(
          UnrealizedVATEntry."Unrealized Base", RealizedVATEntry.Base,
          LibraryERM.GetAmountRoundingPrecision(), RealizedVATEntry.FieldCaption(Base));
        Assert.AreNearlyEqual(
          UnrealizedVATEntry."Unrealized Amount", RealizedVATEntry.Amount,
          LibraryERM.GetAmountRoundingPrecision(), RealizedVATEntry.FieldCaption(Amount));

        // [THEN] Unrealized VAT Entry has zero Remaining amounts
        Assert.AreNearlyEqual(
          0, UnrealizedVATEntry."Remaining Unrealized Base",
          LibraryERM.GetAmountRoundingPrecision(), RealizedVATEntry.FieldCaption("Remaining Unrealized Base"));
        Assert.AreNearlyEqual(
          0, UnrealizedVATEntry."Remaining Unrealized Amount",
          LibraryERM.GetAmountRoundingPrecision(), RealizedVATEntry.FieldCaption("Remaining Unrealized Amount"));
    end;

    [Test]
    [Scope('OnPrem')]
    procedure RealizedPercentageVATAdjustExchPaymentFCYtoSalesInvoiceFCY()
    var
        Currency: Record Currency;
        GenJournalLine: Record "Gen. Journal Line";
        MyNotifications: Record "My Notifications";
        SalesLine: Record "Sales Line";
        VATPostingSetup: Record "VAT Posting Setup";
        UnrealizedVATEntry: Record "VAT Entry";
        RealizedVATEntry: Record "VAT Entry";
        InstructionMgt: Codeunit "Instruction Mgt.";
        ItemNo: Code[20];
        InvoiceNo: Code[20];
        CustomerNo: Code[20];
        PostingDate: Date;
        RateFactorX: Decimal;
        RateFactorY: Decimal;
    begin
        // [FEATURE] [Sales]
        // [SCENARIO 363848] Realized VAT is posted with original unrealized amounts after customer payment with new adjusted exch. rate is applied to invoice in FCY.
        Initialize();
        LibraryERM.DisableMyNotifications(
          CopyStr(UserId(), 1, MaxStrLen(MyNotifications."User Id")), InstructionMgt.GetPostingAfterWorkingDateNotificationId());
        LibraryERM.SetUnrealizedVAT(true);

        // [GIVEN] Create Currency with Exchange Rates. Create Customer with Percentage Unrealized VAT setup.
        GeneralSetupForRealizedVAT(
          Currency, VATPostingSetup, VATPostingSetup."Unrealized VAT Type"::Percentage, ItemNo, PostingDate, RateFactorX, RateFactorY);
        CustomerNo := CreateCustomer(Currency.Code, VATPostingSetup."VAT Bus. Posting Group");

        // [GIVEN]  Post Purchase Invoice in FCY (Exch Rate = X)
        InvoiceNo :=
          CreateAndPostSalesDocument(
            SalesLine, CustomerNo, SalesLine."Document Type"::Order, SalesLine.Type::Item, ItemNo,
            LibraryRandom.RandInt(10), LibraryRandom.RandInt(10));

        // [GIVEN] Run Adjust Exch. Rates report with new posting date (Exch Rate = Y)
        LibraryERM.RunExchRateAdjustmentSimple(Currency.Code, PostingDate, PostingDate);

        // [WHEN] Post Payment in FCY (Exch Rate = Y) and apply to Invoice (fully paid)
        CreatePaymentGenJournalLineWithAppln(
          GenJournalLine, GenJournalLine."Account Type"::Customer, CustomerNo, InvoiceNo,
          -CalcCustInvoiceAmount(InvoiceNo), PostingDate);
        LibraryERM.PostGeneralJnlLine(GenJournalLine);

        FindVATEntry(
          UnrealizedVATEntry, UnrealizedVATEntry.Type::Sale, UnrealizedVATEntry."Document Type"::Invoice, InvoiceNo);
        FindVATEntry(
          RealizedVATEntry, RealizedVATEntry.Type::Sale, RealizedVATEntry."Document Type"::Payment, GenJournalLine."Document No.");

        // [THEN] Realized VAT Entry is posted with original Unrealized amounts
        Assert.AreNearlyEqual(
          UnrealizedVATEntry."Unrealized Base", RealizedVATEntry.Base,
          LibraryERM.GetAmountRoundingPrecision(), RealizedVATEntry.FieldCaption(Base));
        Assert.AreNearlyEqual(
          UnrealizedVATEntry."Unrealized Amount", RealizedVATEntry.Amount,
          LibraryERM.GetAmountRoundingPrecision(), RealizedVATEntry.FieldCaption(Amount));

        // [THEN] Unrealized VAT Entry has zero Remaining amounts
        Assert.AreNearlyEqual(
          0, UnrealizedVATEntry."Remaining Unrealized Base",
          LibraryERM.GetAmountRoundingPrecision(), RealizedVATEntry.FieldCaption("Remaining Unrealized Base"));
        Assert.AreNearlyEqual(
          0, UnrealizedVATEntry."Remaining Unrealized Amount",
          LibraryERM.GetAmountRoundingPrecision(), RealizedVATEntry.FieldCaption("Remaining Unrealized Amount"));
    end;

    [Test]
    procedure PartialPmtMultipleVATGroupsProportionalRealization()
    var
        VATPostingSetup: array[2] of Record "VAT Posting Setup";
        GenJournalLine: Record "Gen. Journal Line";
        VATEntry: Record "VAT Entry";
        CustomerNo: Code[20];
        ItemNo: array[2] of Code[20];
        InvoiceNo: Code[20];
        UnitPrice: array[2] of Decimal;
        PaymentAmount: Decimal;
        VATPart: Decimal;
        TotalInvoiceAmountInclVAT: Decimal;
    begin
        // [FEATURE] [Sales]
        // [SCENARIO 625412] Partial payment applied to sales invoice with 2 VAT groups realizes VAT proportionally per group
        Initialize();

        // [GIVEN] Posted Sales Invoice "SI" with two lines: Item1 (VAT 10%, price 1000), Item2 (VAT 21%, price 2000)
        UnitPrice[1] := 1000;
        UnitPrice[2] := 2000;
        InvoiceNo := CreateMultiVATGroupSalesInvoice(VATPostingSetup, CustomerNo, ItemNo, UnitPrice);

        // [GIVEN] Total invoice amount incl. VAT: 1100 + 2420 = 3520
        TotalInvoiceAmountInclVAT := UnitPrice[1] + UnitPrice[1] * 10 / 100 + UnitPrice[2] + UnitPrice[2] * 21 / 100;

        // [WHEN] Apply partial payment of 1000 LCY
        PaymentAmount := 1000;
        CreateAndPostPaymentGenJournalLine(
          GenJournalLine, GenJournalLine."Account Type"::Customer, CustomerNo,
          InvoiceNo, -PaymentAmount, WorkDate());

        // [THEN] Realized VAT amount for Group1 is proportional to payment share of total invoice
        VATPart := PaymentAmount / TotalInvoiceAmountInclVAT;
        VATEntry.SetRange(Type, VATEntry.Type::Sale);
        VATEntry.SetRange("Document Type", VATEntry."Document Type"::Payment);
        VATEntry.SetRange("Document No.", GenJournalLine."Document No.");
        VATEntry.SetRange("VAT Prod. Posting Group", VATPostingSetup[1]."VAT Prod. Posting Group");
        VATEntry.FindFirst();
        Assert.AreNearlyEqual(
          -Round(UnitPrice[1] * 10 / 100 * VATPart),
          VATEntry.Amount,
          LibraryERM.GetAmountRoundingPrecision(),
          'VAT Amount for Group1 should be proportional to payment share of total invoice');

        // [THEN] Realized VAT amount for Group2 is proportional to payment share of total invoice
        VATEntry.SetRange("VAT Prod. Posting Group", VATPostingSetup[2]."VAT Prod. Posting Group");
        VATEntry.FindFirst();
        Assert.AreNearlyEqual(
          -Round(UnitPrice[2] * 21 / 100 * VATPart),
          VATEntry.Amount,
          LibraryERM.GetAmountRoundingPrecision(),
          'VAT Amount for Group2 should be proportional to payment share of total invoice');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure FullPaymentMultipleVATGroupsAllRealized()
    var
        VATPostingSetup: array[2] of Record "VAT Posting Setup";
        GenJournalLine: Record "Gen. Journal Line";
        CustLedgerEntry: Record "Cust. Ledger Entry";
        VATEntry: Record "VAT Entry";
        CustomerNo: Code[20];
        ItemNo: array[2] of Code[20];
        InvoiceNo: Code[20];
        UnitPrice: array[2] of Decimal;
    begin
        // [FEATURE] [Sales]
        // [SCENARIO 625412] Full payment applied to sales invoice with multiple VAT groups fully realizes all unrealized VAT
        Initialize();

        // [GIVEN] Posted Sales Invoice "SI" with two lines: Item1 (VAT 10%, price 1000), Item2 (VAT 21%, price 2000)
        UnitPrice[1] := 1000;
        UnitPrice[2] := 2000;
        InvoiceNo := CreateMultiVATGroupSalesInvoice(VATPostingSetup, CustomerNo, ItemNo, UnitPrice);

        // [WHEN] Apply full payment for the total invoice amount
        LibraryERM.FindCustomerLedgerEntry(CustLedgerEntry, CustLedgerEntry."Document Type"::Invoice, InvoiceNo);
        CustLedgerEntry.CalcFields("Amount (LCY)");
        CreateAndPostPaymentGenJournalLine(
          GenJournalLine, GenJournalLine."Account Type"::Customer, CustomerNo,
          InvoiceNo, -CustLedgerEntry."Amount (LCY)", WorkDate());

        // [THEN] Unrealized VAT entry for Group1 has zero remaining amounts
        VerifyUnrealizedVATFullyRealized(InvoiceNo, VATPostingSetup[1]."VAT Prod. Posting Group");

        // [THEN] Unrealized VAT entry for Group2 has zero remaining amounts
        VerifyUnrealizedVATFullyRealized(InvoiceNo, VATPostingSetup[2]."VAT Prod. Posting Group");

        // [THEN] Realized VAT entry for Group1 matches original unrealized amount
        VATEntry.SetRange(Type, VATEntry.Type::Sale);
        VATEntry.SetRange("Document Type", VATEntry."Document Type"::Payment);
        VATEntry.SetRange("Document No.", GenJournalLine."Document No.");
        VATEntry.SetRange("VAT Prod. Posting Group", VATPostingSetup[1]."VAT Prod. Posting Group");
        VATEntry.FindFirst();
        Assert.AreEqual(
          -Round(UnitPrice[1] * 10 / 100),
          VATEntry.Amount,
          'Group1 realized VAT amount should equal original unrealized amount');

        // [THEN] Realized VAT entry for Group2 matches original unrealized amount
        VATEntry.SetRange("VAT Prod. Posting Group", VATPostingSetup[2]."VAT Prod. Posting Group");
        VATEntry.FindFirst();
        Assert.AreEqual(
          -Round(UnitPrice[2] * 21 / 100),
          VATEntry.Amount,
          'Group2 realized VAT amount should equal original unrealized amount');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ConcurrentPaymentMultipleVATGroupsSkipsReservedEntryNo()
    var
        GeneralLedgerSetup: Record "General Ledger Setup";
        VATPostingSetup: array[2] of Record "VAT Posting Setup";
        GenJournalLine: Record "Gen. Journal Line";
        CustLedgerEntry: Record "Cust. Ledger Entry";
        ERMCashBasis: Codeunit "ERM Cash Basis";
        CustomerNo: Code[20];
        ItemNo: array[2] of Code[20];
        InvoiceNo: Code[20];
        UnitPrice: array[2] of Decimal;
    begin
        // [FEATURE] [Sales] [Concurrent Posting]
        // [SCENARIO] Realizing multiple VAT groups skips a VAT entry number reserved by an intervening sequence allocation.
        Initialize();
        GeneralLedgerSetup.Get();
        GeneralLedgerSetup.Validate("Use Concurrent Posting", true);
        GeneralLedgerSetup.Modify(true);

        // [GIVEN] An invoice with two unrealized VAT entries.
        UnitPrice[1] := 1000;
        UnitPrice[2] := 2000;
        InvoiceNo := CreateMultiVATGroupSalesInvoice(VATPostingSetup, CustomerNo, ItemNo, UnitPrice);
        LibraryERM.FindCustomerLedgerEntry(CustLedgerEntry, CustLedgerEntry."Document Type"::Invoice, InvoiceNo);
        CustLedgerEntry.CalcFields("Amount (LCY)");

        // [WHEN] Full payment realizes both entries while another VAT entry number is reserved before the first insertion.
        BindSubscription(ERMCashBasis);
        CreateAndPostPaymentGenJournalLine(
          GenJournalLine, GenJournalLine."Account Type"::Customer, CustomerNo,
          InvoiceNo, -CustLedgerEntry."Amount (LCY)", WorkDate());
        UnbindSubscription(ERMCashBasis);

        // [THEN] The realized entries skip the reserved number and both source entries are fully realized.
        ERMCashBasis.VerifyReservedVATEntryNoNotUsed(GenJournalLine."Document No.");
        VerifyUnrealizedVATFullyRealized(InvoiceNo, VATPostingSetup[1]."VAT Prod. Posting Group");
        VerifyUnrealizedVATFullyRealized(InvoiceNo, VATPostingSetup[2]."VAT Prod. Posting Group");
    end;

    [Test]
    [Scope('OnPrem')]
    procedure PartialCrMemoAppliesToDocMultiVATCorrectRealization()
    var
        VATPostingSetup: array[2] of Record "VAT Posting Setup";
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        VATEntry: Record "VAT Entry";
        CustomerNo: Code[20];
        ItemNo: array[2] of Code[20];
        InvoiceNo: Code[20];
        CreditMemoNo: Code[20];
        UnitPrice: array[2] of Decimal;
        PartialCrMemoPrice: Decimal;
        CrMemoAmountInclVAT: Decimal;
        InvoiceGroup1AmountInclVAT: Decimal;
    begin
        // [FEATURE] [Sales]
        // [SCENARIO 625412] Partial credit memo posted with Applies-to Doc. No. on invoice with multiple VAT groups realizes correct VAT per group
        Initialize();

        // [GIVEN] Posted Sales Invoice "SI" with two lines: Item1 (VAT 10%, price 1000), Item2 (VAT 21%, price 2000)
        UnitPrice[1] := 1000;
        UnitPrice[2] := 2000;
        InvoiceNo := CreateMultiVATGroupSalesInvoice(VATPostingSetup, CustomerNo, ItemNo, UnitPrice);
        InvoiceGroup1AmountInclVAT := UnitPrice[1] + UnitPrice[1] * 10 / 100; // 1100

        // [GIVEN] Sales Credit Memo for Item1 only with partial amount 50, Applies-to Invoice
        PartialCrMemoPrice := 50;
        CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::"Credit Memo", CustomerNo);
        SalesHeader.Validate("Applies-to Doc. Type", SalesHeader."Applies-to Doc. Type"::Invoice);
        SalesHeader.Validate("Applies-to Doc. No.", InvoiceNo);
        SalesHeader.Modify(true);
        LibrarySales.CreateSalesLine(SalesLine, SalesHeader, SalesLine.Type::Item, ItemNo[1], 1);
        SalesLine.Validate("Unit Price", PartialCrMemoPrice);
        SalesLine.Modify(true);
        CrMemoAmountInclVAT := PartialCrMemoPrice + PartialCrMemoPrice * 10 / 100; // 55

        // [WHEN] Post the Sales Credit Memo
        CreditMemoNo := LibrarySales.PostSalesDocument(SalesHeader, true, true);

        // [THEN] Invoice Group1 Remaining Unrealized Amount is correctly reduced using group-specific invoice amount
        FindVATEntryByDocumentAndPostingGroup(
          VATEntry, VATEntry.Type::Sale, VATEntry."Document Type"::Invoice,
          InvoiceNo, VATPostingSetup[1]."VAT Prod. Posting Group");
        Assert.AreNearlyEqual(
          -Round(UnitPrice[1] * 10 / 100 * (1 - CrMemoAmountInclVAT / InvoiceGroup1AmountInclVAT)),
          VATEntry."Remaining Unrealized Amount",
          LibraryERM.GetAmountRoundingPrecision(),
          'Group1 remaining unrealized VAT should be reduced by credit memo portion of Group1 invoice amount');

        // [THEN] Invoice Group2 Remaining Unrealized Amount is unchanged
        FindVATEntryByDocumentAndPostingGroup(
          VATEntry, VATEntry.Type::Sale, VATEntry."Document Type"::Invoice,
          InvoiceNo, VATPostingSetup[2]."VAT Prod. Posting Group");
        Assert.AreNearlyEqual(
          -Round(UnitPrice[2] * 21 / 100),
          VATEntry."Remaining Unrealized Amount",
          LibraryERM.GetAmountRoundingPrecision(),
          'Group2 remaining unrealized VAT should be unchanged');

        // [THEN] Invoice-side unrealized VAT G/L transfer is not posted for the credited VAT group
        VerifyInvoiceUnrealizedVATGLEntriesDoNotExist(CreditMemoNo, VATPostingSetup[1]);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure FullCrMemoOneGroupAppliesToDocMultiVATCorrectRealization()
    var
        VATPostingSetup: array[2] of Record "VAT Posting Setup";
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        VATEntry: Record "VAT Entry";
        CustomerNo: Code[20];
        ItemNo: array[2] of Code[20];
        InvoiceNo: Code[20];
        UnitPrice: array[2] of Decimal;
    begin
        // [FEATURE] [Sales]
        // [SCENARIO 625412] Full credit memo for one VAT group posted with Applies-to Doc. No. on multi-VAT invoice realizes correct VAT
        Initialize();

        // [GIVEN] Posted Sales Invoice "SI" with two lines: Item1 (VAT 10%, price 1000), Item2 (VAT 21%, price 2000)
        UnitPrice[1] := 1000;
        UnitPrice[2] := 2000;
        InvoiceNo := CreateMultiVATGroupSalesInvoice(VATPostingSetup, CustomerNo, ItemNo, UnitPrice);

        // [GIVEN] Sales Credit Memo for Item1 only with full amount, Applies-to Invoice
        CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::"Credit Memo", CustomerNo);
        SalesHeader.Validate("Applies-to Doc. Type", SalesHeader."Applies-to Doc. Type"::Invoice);
        SalesHeader.Validate("Applies-to Doc. No.", InvoiceNo);
        SalesHeader.Modify(true);
        LibrarySales.CreateSalesLine(SalesLine, SalesHeader, SalesLine.Type::Item, ItemNo[1], 1);
        SalesLine.Validate("Unit Price", UnitPrice[1]);
        SalesLine.Modify(true);

        // [WHEN] Post the Sales Credit Memo
        LibrarySales.PostSalesDocument(SalesHeader, true, true);

        // [THEN] Invoice Group1 Unrealized VAT is fully realized
        VerifyUnrealizedVATFullyRealized(InvoiceNo, VATPostingSetup[1]."VAT Prod. Posting Group");

        // [THEN] Invoice Group2 Remaining Unrealized Amount is unchanged
        FindVATEntryByDocumentAndPostingGroup(
          VATEntry, VATEntry.Type::Sale, VATEntry."Document Type"::Invoice,
          InvoiceNo, VATPostingSetup[2]."VAT Prod. Posting Group");
        Assert.AreNearlyEqual(
          -Round(UnitPrice[2] * 21 / 100),
          VATEntry."Remaining Unrealized Amount",
          LibraryERM.GetAmountRoundingPrecision(),
          'Group2 remaining unrealized VAT should be unchanged');
    end;

    [Test]
    procedure PartialCrMemoMultipleVATGroupsCorrectRealization()
    var
        VATPostingSetup: array[2] of Record "VAT Posting Setup";
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        VATEntry: Record "VAT Entry";
        CustomerNo: Code[20];
        ItemNo: array[2] of Code[20];
        InvoiceNo: Code[20];
        CreditMemoNo: Code[20];
        UnitPrice: array[2] of Decimal;
        CreditMemoPrice: array[2] of Decimal;
    begin
        // [FEATURE] [Sales]
        // [SCENARIO 625412] Partial credit memo with multiple VAT groups realizes VAT using each credit memo group amount
        Initialize();

        // [GIVEN] Posted Sales Invoice "SI" with two lines: Item1 (VAT 10%, price 1000), Item2 (VAT 21%, price 2000)
        UnitPrice[1] := 1000;
        UnitPrice[2] := 2000;
        InvoiceNo := CreateMultiVATGroupSalesInvoice(VATPostingSetup, CustomerNo, ItemNo, UnitPrice);

        // [GIVEN] Sales Credit Memo with partial amounts for both VAT groups, Applies-to Invoice
        CreditMemoPrice[1] := 50;
        CreditMemoPrice[2] := 100;
        CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::"Credit Memo", CustomerNo);
        SalesHeader.Validate("Applies-to Doc. Type", SalesHeader."Applies-to Doc. Type"::Invoice);
        SalesHeader.Validate("Applies-to Doc. No.", InvoiceNo);
        SalesHeader.Modify(true);
        LibrarySales.CreateSalesLine(SalesLine, SalesHeader, SalesLine.Type::Item, ItemNo[1], 1);
        SalesLine.Validate("Unit Price", CreditMemoPrice[1]);
        SalesLine.Modify(true);
        LibrarySales.CreateSalesLine(SalesLine, SalesHeader, SalesLine.Type::Item, ItemNo[2], 1);
        SalesLine.Validate("Unit Price", CreditMemoPrice[2]);
        SalesLine.Modify(true);

        // [WHEN] Post the Sales Credit Memo
        CreditMemoNo := LibrarySales.PostSalesDocument(SalesHeader, true, true);

        // [THEN] Invoice Group1 Remaining Unrealized Amount is reduced by the Group1 credit memo amount
        FindVATEntryByDocumentAndPostingGroup(
          VATEntry, VATEntry.Type::Sale, VATEntry."Document Type"::Invoice,
          InvoiceNo, VATPostingSetup[1]."VAT Prod. Posting Group");
        Assert.AreNearlyEqual(
          -Round((UnitPrice[1] - CreditMemoPrice[1]) * 10 / 100),
          VATEntry."Remaining Unrealized Amount",
          LibraryERM.GetAmountRoundingPrecision(),
          'Group1 remaining unrealized VAT should be reduced by the Group1 credit memo amount');

        // [THEN] Invoice Group2 Remaining Unrealized Amount is reduced by the Group2 credit memo amount
        FindVATEntryByDocumentAndPostingGroup(
          VATEntry, VATEntry.Type::Sale, VATEntry."Document Type"::Invoice,
          InvoiceNo, VATPostingSetup[2]."VAT Prod. Posting Group");
        Assert.AreNearlyEqual(
          -Round((UnitPrice[2] - CreditMemoPrice[2]) * 21 / 100),
          VATEntry."Remaining Unrealized Amount",
          LibraryERM.GetAmountRoundingPrecision(),
          'Group2 remaining unrealized VAT should be reduced by the Group2 credit memo amount');

        // [THEN] Invoice-side unrealized VAT G/L transfers are not posted for either VAT group
        VerifyInvoiceUnrealizedVATGLEntriesDoNotExist(CreditMemoNo, VATPostingSetup[1]);
        VerifyInvoiceUnrealizedVATGLEntriesDoNotExist(CreditMemoNo, VATPostingSetup[2]);
    end;

    [Test]
    procedure PartiallySettledCrMemoMultipleVATGroupsCorrectRealization()
    var
        VATPostingSetup: array[2] of Record "VAT Posting Setup";
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        GenJournalLine: Record "Gen. Journal Line";
        CustLedgerEntry: Record "Cust. Ledger Entry";
        VATEntry: Record "VAT Entry";
        CustomerNo: Code[20];
        ItemNo: array[2] of Code[20];
        InvoiceNo: Code[20];
        CreditMemoNo: Code[20];
        UnitPrice: array[2] of Decimal;
        CreditMemoPrice: array[2] of Decimal;
        PaymentAmount: Decimal;
        CreditMemoSettledAmount: Decimal;
        ExpectedRemainingVATAmount: Decimal;
    begin
        // [FEATURE] [Sales]
        // [SCENARIO 625412] Partially settled credit memo with multiple VAT groups realizes VAT proportionally to the settled amount
        Initialize();

        // [GIVEN] Posted Sales Invoice "SI" with two lines: Item1 (VAT 10%, price 1000), Item2 (VAT 21%, price 2000)
        UnitPrice[1] := 1000;
        UnitPrice[2] := 2000;
        InvoiceNo := CreateMultiVATGroupSalesInvoice(VATPostingSetup, CustomerNo, ItemNo, UnitPrice);

        // [GIVEN] Payment leaves an invoice balance of 1155
        PaymentAmount := 2365;
        CreateAndPostPaymentGenJournalLine(
          GenJournalLine, GenJournalLine."Account Type"::Customer, CustomerNo,
          InvoiceNo, -PaymentAmount, WorkDate());

        // [GIVEN] Sales Credit Memo for 2310 with different amounts per VAT group, applied to "SI"
        CreditMemoPrice[1] := 1000;
        CreditMemoPrice[2] := 1000;
        CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::"Credit Memo", CustomerNo);
        SalesHeader.Validate("Applies-to Doc. Type", SalesHeader."Applies-to Doc. Type"::Invoice);
        SalesHeader.Validate("Applies-to Doc. No.", InvoiceNo);
        SalesHeader.Modify(true);
        LibrarySales.CreateSalesLine(SalesLine, SalesHeader, SalesLine.Type::Item, ItemNo[1], 1);
        SalesLine.Validate("Unit Price", CreditMemoPrice[1]);
        SalesLine.Modify(true);
        LibrarySales.CreateSalesLine(SalesLine, SalesHeader, SalesLine.Type::Item, ItemNo[2], 1);
        SalesLine.Validate("Unit Price", CreditMemoPrice[2]);
        SalesLine.Modify(true);

        // [WHEN] Post the Sales Credit Memo, settling half of its total amount
        CreditMemoNo := LibrarySales.PostSalesDocument(SalesHeader, true, true);
        CreditMemoSettledAmount := 1155;

        // [THEN] Invoice Group1 Unrealized VAT is fully realized
        VerifyUnrealizedVATFullyRealized(InvoiceNo, VATPostingSetup[1]."VAT Prod. Posting Group");

        // [THEN] Invoice Group2 Remaining Unrealized Amount reflects the partial credit memo settlement
        ExpectedRemainingVATAmount :=
          -Round(
            UnitPrice[2] * 21 / 100 *
            (1 - PaymentAmount / 3520 - (CreditMemoPrice[2] * 1.21 * CreditMemoSettledAmount / 2310) / 2420));
        FindVATEntryByDocumentAndPostingGroup(
          VATEntry, VATEntry.Type::Sale, VATEntry."Document Type"::Invoice,
          InvoiceNo, VATPostingSetup[2]."VAT Prod. Posting Group");
        Assert.AreNearlyEqual(
          ExpectedRemainingVATAmount,
          VATEntry."Remaining Unrealized Amount",
          LibraryERM.GetAmountRoundingPrecision(),
          'Group2 remaining unrealized VAT should reflect the partially settled credit memo amount');

        // [THEN] Half of the Credit Memo remains open
        LibraryERM.FindCustomerLedgerEntry(CustLedgerEntry, CustLedgerEntry."Document Type"::"Credit Memo", CreditMemoNo);
        CustLedgerEntry.CalcFields("Remaining Amount");
        Assert.AreNearlyEqual(
          -CreditMemoSettledAmount,
          CustLedgerEntry."Remaining Amount",
          LibraryERM.GetAmountRoundingPrecision(),
          'Half of the credit memo should remain open');
    end;

    [Test]
    procedure SingleLineCrMemoAppliedToSingleVATInvoiceNoRealizationGLEntries()
    var
        VATPostingSetup: Record "VAT Posting Setup";
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        VATEntry: Record "VAT Entry";
        CustomerNo: Code[20];
        ItemNo: Code[20];
        InvoiceNo: Code[20];
        CreditMemoNo: Code[20];
        UnitPrice: Decimal;
        CreditMemoPrice: Decimal;
    begin
        // [SCENARIO 625412] Single-line credit memo applied to single-VAT invoice posts no realization G/L entries
        Initialize();

        // [GIVEN] Posted Sales Invoice "SI" with one line: price 1000, VAT 10%
        CreateCashBasisVATPostingSetup(VATPostingSetup, 10);
        ItemNo := CreateItem(VATPostingSetup."VAT Prod. Posting Group");
        CustomerNo := CreateCustomer('', VATPostingSetup."VAT Bus. Posting Group");
        UnitPrice := 1000;
        CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::Order, CustomerNo);
        LibrarySales.CreateSalesLine(SalesLine, SalesHeader, SalesLine.Type::Item, ItemNo, 1);
        SalesLine.Validate("Unit Price", UnitPrice);
        SalesLine.Modify(true);
        InvoiceNo := LibrarySales.PostSalesDocument(SalesHeader, true, true);

        // [GIVEN] Sales Credit Memo "CM" with one line: price 500, VAT 10%, applied to "SI"
        CreditMemoPrice := 500;
        CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::"Credit Memo", CustomerNo);
        SalesHeader.Validate("Applies-to Doc. Type", SalesHeader."Applies-to Doc. Type"::Invoice);
        SalesHeader.Validate("Applies-to Doc. No.", InvoiceNo);
        SalesHeader.Modify(true);
        LibrarySales.CreateSalesLine(SalesLine, SalesHeader, SalesLine.Type::Item, ItemNo, 1);
        SalesLine.Validate("Unit Price", CreditMemoPrice);
        SalesLine.Modify(true);

        // [WHEN] Post "CM"
        CreditMemoNo := LibrarySales.PostSalesDocument(SalesHeader, true, true);

        // [THEN] Invoice VAT Entry "Remaining Unrealized Amount" equals -(1000 - 500) * 10% = -50
        FindVATEntryByDocumentAndPostingGroup(
          VATEntry, VATEntry.Type::Sale, VATEntry."Document Type"::Invoice,
          InvoiceNo, VATPostingSetup."VAT Prod. Posting Group");
        Assert.AreNearlyEqual(
          -Round((UnitPrice - CreditMemoPrice) * 10 / 100),
          VATEntry."Remaining Unrealized Amount",
          LibraryERM.GetAmountRoundingPrecision(),
          'Invoice VAT Entry "Remaining Unrealized Amount" must equal -50');

        // [THEN] No G/L entries transfer VAT between unrealized and realized accounts
        VerifyInvoiceUnrealizedVATGLEntriesDoNotExist(CreditMemoNo, VATPostingSetup);
    end;

    [Test]
    procedure UnapplyFullGeneralJournalCrMemoRestoresInvoiceVAT()
    begin
        // [SCENARIO 648925] Unapplying a full general journal credit memo restores invoice VAT and reverses VAT G/L entries
        // [GIVEN] A posted sales invoice for 1000 plus 16% Cash Basis VAT
        // [GIVEN] A posted general journal credit memo for 1160 fully applied to the invoice
        // [WHEN] The journal credit memo application is reversed
        // [THEN] Invoice unrealized VAT and base are restored, and VAT and G/L realization entries net to zero
        RunGeneralJournalCrMemoVATScenario(1, true);
    end;

    [Test]
    procedure PartialGeneralJournalCrMemoRealizesMultipleInvoiceVATGroups()
    begin
        // [SCENARIO 648925] A partial recurring journal credit memo realizes invoice VAT despite an unrelated sales document with the same number
        // [GIVEN] A posted sales invoice with two different Cash Basis VAT groups
        // [GIVEN] An unrelated posted sales credit memo for another customer
        // [GIVEN] A recurring journal credit memo with the same number for half the invoice amount applied to the invoice
        // [WHEN] The journal credit memo is posted
        // [THEN] Half of each invoice VAT group's amount and base remain unrealized
        // [THEN] One proportional VAT realization entry per group and the corresponding VAT G/L transfers are posted
        Initialize();
        VerifyGeneralJournalCrMemoRealizesInvoiceVAT(0.5);
    end;

    [Test]
    procedure PartialSalesCrMemoRealizesGeneralJournalInvoiceVAT()
    begin
        // [SCENARIO 648925] A sales credit memo realizes matching VAT on a journal invoice without posted sales lines.
        // [GIVEN] A journal invoice and a sales credit memo for half its amount with matching Cash Basis VAT groups.
        // [WHEN] The sales credit memo is applied to the invoice.
        // [THEN] Half the invoice VAT and base remain, and the realization entries offset without VAT G/L transfers.
        VerifySalesCrMemoRealizesGeneralJournalInvoiceVAT(0.5);
    end;

    [Test]
    procedure FullSalesCrMemoRealizesGeneralJournalInvoiceVAT()
    begin
        // [SCENARIO 648925] A full sales credit memo clears matching unrealized VAT and base on a journal invoice.
        // [GIVEN] A journal invoice and a sales credit memo for its full amount with matching Cash Basis VAT groups.
        // [WHEN] The sales credit memo is applied to the invoice.
        // [THEN] No unrealized VAT or base remain, and the realization entries offset without VAT G/L transfers.
        VerifySalesCrMemoRealizesGeneralJournalInvoiceVAT(1);
    end;

    [Test]
    procedure PartialJournalInvoiceApplicationUsesGroupPaidAmount()
    var
        VATPostingSetup: array[2] of Record "VAT Posting Setup";
        CreditMemoVATPostingSetup: array[2] of Record "VAT Posting Setup";
        GenJournalBatch: Record "Gen. Journal Batch";
        GenJournalLine: Record "Gen. Journal Line";
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        SalesInvoiceLine: Record "Sales Invoice Line";
        InvoiceCustLedgerEntry: Record "Cust. Ledger Entry";
        CreditMemoCustLedgerEntry: Record "Cust. Ledger Entry";
        VATEntry: Record "VAT Entry";
        GLEntry: Record "G/L Entry";
        CustomerNo: Code[20];
        InvoiceNo: Code[20];
        CreditMemoNo: Code[20];
        GroupIndex: Integer;
        InvoiceVATEntryNo: BigInteger;
        CreditMemoVATEntryNo: BigInteger;
        LastVATEntryNo: BigInteger;
        LastGLEntryNo: BigInteger;
    begin
        // [SCENARIO 648925] A whole-invoice payment equal to one VAT group's total must not fully realize that group.
        Initialize();

        // [GIVEN] A journal invoice with two 16% Cash Basis VAT groups totaling 1160 and 2320, with separate VAT accounts.
        CreateCashBasisVATPostingSetup(VATPostingSetup[1], 16);
        VATPostingSetup[2]."VAT Bus. Posting Group" := VATPostingSetup[1]."VAT Bus. Posting Group";
        CreateCashBasisVATPostingSetup(VATPostingSetup[2], 16);
        CustomerNo := CreateCustomer('', VATPostingSetup[1]."VAT Bus. Posting Group");
        CreateGenJournalBatch(GenJournalBatch, GenJournalBatch."Template Type"::General);
        LibraryERM.CreateGeneralJnlLine(
          GenJournalLine, GenJournalBatch."Journal Template Name", GenJournalBatch.Name,
          GenJournalLine."Document Type"::Invoice, GenJournalLine."Account Type"::Customer, CustomerNo, 3480);
        InvoiceNo := GenJournalLine."Document No.";
        for GroupIndex := 1 to ArrayLen(VATPostingSetup) do begin
            LibraryERM.CreateGeneralJnlLine(
              GenJournalLine, GenJournalBatch."Journal Template Name", GenJournalBatch.Name,
              GenJournalLine."Document Type"::Invoice, GenJournalLine."Account Type"::"G/L Account",
              LibraryERM.CreateGLAccountWithVATPostingSetup(VATPostingSetup[GroupIndex], GenJournalLine."Gen. Posting Type"::Sale),
              -1160 * GroupIndex);
            GenJournalLine.Validate("Document No.", InvoiceNo);
            GenJournalLine.Modify(true);
        end;
        LibraryERM.PostGeneralJnlLine(GenJournalLine);
        SalesInvoiceLine.SetRange("Document No.", InvoiceNo);
        Assert.IsTrue(SalesInvoiceLine.IsEmpty(), 'The journal invoice must not have posted sales invoice lines');
        LibraryERM.FindCustomerLedgerEntry(InvoiceCustLedgerEntry, InvoiceCustLedgerEntry."Document Type"::Invoice, InvoiceNo);
        InvoiceCustLedgerEntry.TestField("Currency Code", '');
        InvoiceCustLedgerEntry.CalcFields("Amount (LCY)");
        Assert.AreEqual(3480, InvoiceCustLedgerEntry."Amount (LCY)", 'The journal invoice must contain both VAT groups');
        for GroupIndex := 1 to ArrayLen(VATPostingSetup) do begin
            VATEntry.Reset();
            FindVATEntryByDocumentAndPostingGroup(
              VATEntry, VATEntry.Type::Sale, VATEntry."Document Type"::Invoice,
              InvoiceNo, VATPostingSetup[GroupIndex]."VAT Prod. Posting Group");
            VATEntry.TestField("Transaction No.", InvoiceCustLedgerEntry."Transaction No.");
            Assert.AreEqual(-160 * GroupIndex, VATEntry."Remaining Unrealized Amount", 'Each invoice group must start fully unrealized');
            Assert.AreEqual(-1000 * GroupIndex, VATEntry."Remaining Unrealized Base", 'Each invoice group must have its original base');
        end;

        // [GIVEN] A sales credit memo for 580 per group, using an exact first group and an equivalent second group.
        CreditMemoVATPostingSetup[1] := VATPostingSetup[1];
        CreditMemoVATPostingSetup[2]."VAT Bus. Posting Group" := VATPostingSetup[2]."VAT Bus. Posting Group";
        CreateCashBasisVATPostingSetup(CreditMemoVATPostingSetup[2], 16);
        CreditMemoVATPostingSetup[2].Validate("Sales VAT Account", VATPostingSetup[2]."Sales VAT Account");
        CreditMemoVATPostingSetup[2].Validate("Sales VAT Unreal. Account", VATPostingSetup[2]."Sales VAT Unreal. Account");
        CreditMemoVATPostingSetup[2].Modify(true);
        CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::"Credit Memo", CustomerNo);
        for GroupIndex := 1 to ArrayLen(CreditMemoVATPostingSetup) do begin
            LibrarySales.CreateSalesLine(
              SalesLine, SalesHeader, SalesLine.Type::Item, CreateItem(CreditMemoVATPostingSetup[GroupIndex]."VAT Prod. Posting Group"), 1);
            SalesLine.Validate("Unit Price", 500);
            SalesLine.Modify(true);
        end;
        CreditMemoNo := LibrarySales.PostSalesDocument(SalesHeader, true, true);
        LibraryERM.FindCustomerLedgerEntry(CreditMemoCustLedgerEntry, CreditMemoCustLedgerEntry."Document Type"::"Credit Memo", CreditMemoNo);
        CreditMemoCustLedgerEntry.CalcFields("Remaining Amount");
        Assert.AreEqual(-1160, CreditMemoCustLedgerEntry."Remaining Amount", 'The credit memo total must equal only the first invoice group total');
        LibraryERM.SetApplyCustomerEntry(CreditMemoCustLedgerEntry, CreditMemoCustLedgerEntry."Remaining Amount");
        LibraryERM.SetAppliestoIdCustomer(InvoiceCustLedgerEntry);
        VATEntry.Reset();
        VATEntry.FindLast();
        LastVATEntryNo := VATEntry."Entry No.";
        GLEntry.FindLast();
        LastGLEntryNo := GLEntry."Entry No.";

        // [WHEN] The credit memo is applied for 1160 against the invoice, settling only 580 in each group.
        LibraryERM.PostCustLedgerApplication(CreditMemoCustLedgerEntry);

        // [THEN] Each invoice group realizes exactly 80 VAT on a base of 500, rather than fully realizing the first group.
        for GroupIndex := 1 to ArrayLen(VATPostingSetup) do begin
            VATEntry.Reset();
            FindVATEntryByDocumentAndPostingGroup(
              VATEntry, VATEntry.Type::Sale, VATEntry."Document Type"::Invoice,
              InvoiceNo, VATPostingSetup[GroupIndex]."VAT Prod. Posting Group");
            InvoiceVATEntryNo := VATEntry."Entry No.";
            Assert.AreEqual(-160 * GroupIndex + 80, VATEntry."Remaining Unrealized Amount", 'Only 80 VAT must be realized per invoice group');
            Assert.AreEqual(-1000 * GroupIndex + 500, VATEntry."Remaining Unrealized Base", 'Only 500 base must be realized per invoice group');
            VATEntry.Reset();
            VATEntry.SetFilter("Entry No.", '>%1', LastVATEntryNo);
            VATEntry.SetRange("Unrealized VAT Entry No.", InvoiceVATEntryNo);
            Assert.RecordCount(VATEntry, 1);
            VATEntry.FindFirst();
            Assert.AreEqual(-80, VATEntry.Amount, 'The invoice VAT realization must use the group settlement');
            Assert.AreEqual(-500, VATEntry.Base, 'The invoice base realization must use the group settlement');
            VATEntry.TestField("VAT Prod. Posting Group", CreditMemoVATPostingSetup[GroupIndex]."VAT Prod. Posting Group");

            VATEntry.Reset();
            FindVATEntryByDocumentAndPostingGroup(
              VATEntry, VATEntry.Type::Sale, VATEntry."Document Type"::"Credit Memo",
              CreditMemoNo, CreditMemoVATPostingSetup[GroupIndex]."VAT Prod. Posting Group");
            CreditMemoVATEntryNo := VATEntry."Entry No.";
            Assert.AreEqual(0, VATEntry."Remaining Unrealized Amount", 'The applied credit memo group must have no remaining VAT');
            Assert.AreEqual(0, VATEntry."Remaining Unrealized Base", 'The applied credit memo group must have no remaining base');
            VATEntry.Reset();
            VATEntry.SetFilter("Entry No.", '>%1', LastVATEntryNo);
            VATEntry.SetRange("Unrealized VAT Entry No.", CreditMemoVATEntryNo);
            Assert.RecordCount(VATEntry, 1);
            VATEntry.FindFirst();
            Assert.AreEqual(80, VATEntry.Amount, 'The credit memo VAT realization must offset the invoice realization');
            Assert.AreEqual(500, VATEntry.Base, 'The credit memo base realization must offset the invoice realization');

            GLEntry.SetFilter("Entry No.", '>%1', LastGLEntryNo);
            GLEntry.SetRange("G/L Account No.", VATPostingSetup[GroupIndex]."Sales VAT Account");
            Assert.IsTrue(GLEntry.IsEmpty(), 'The sales credit memo application must not transfer realized VAT to G/L');
            GLEntry.SetRange("G/L Account No.", VATPostingSetup[GroupIndex]."Sales VAT Unreal. Account");
            Assert.IsTrue(GLEntry.IsEmpty(), 'The sales credit memo application must not transfer unrealized VAT to G/L');
        end;
        VATEntry.Reset();
        VATEntry.SetFilter("Entry No.", '>%1', LastVATEntryNo);
        Assert.RecordCount(VATEntry, 4);
    end;

    [Test]
    procedure RepeatedJournalInvoiceApplicationsClearRoundingRemainder()
    begin
        // [SCENARIO 648925] Repeated partial applications fully realize a single-group invoice despite rounding.
        // [GIVEN] Two journal VAT entries of base 100 and VAT 16, and credit memos for 77.33, 77.33 and 77.34.
        // [WHEN] The last credit memo is applied after the first two.
        // [THEN] The invoice closes with no remaining unrealized VAT or base.
        VerifyRepeatedJournalInvoiceApplicationsClearRoundingRemainder(false, false);
    end;

    [Test]
    procedure RepeatedJournalInvoiceApplicationsClearGroupBeforeInvoice()
    begin
        // [SCENARIO 648925] A fully settled VAT group clears its rounding remainder while another group remains open.
        // [GIVEN] A journal invoice with two entries at 16% and another group at 8%, and equivalent-group credit memos.
        // [WHEN] Credit memos for 77.33, 77.33 and 77.34 settle only the 16% group.
        // [THEN] The 16% group has no remaining VAT or base, while the 8% group and its 108 remain outstanding.
        VerifyRepeatedJournalInvoiceApplicationsClearRoundingRemainder(true, false);
    end;

    [Test]
    procedure RepeatedJournalInvoiceApplicationsWithSplitCreditMemoClearGroupBeforeInvoice()
    begin
        // [SCENARIO 648925] A credit memo split across exact and equivalent VAT groups clears the invoice group remainder.
        // [GIVEN] A journal invoice with two entries at 16% and another group at 8%.
        // [GIVEN] A credit memo for 77.33 and a second credit memo with 77.33 and 77.34 in the exact and equivalent 16% groups.
        // [WHEN] The second credit memo is applied after the first one.
        // [THEN] The 16% group has no remaining VAT or base, while the 8% group and its 108 remain outstanding.
        VerifyRepeatedJournalInvoiceApplicationsClearRoundingRemainder(true, true);
    end;

    local procedure VerifyRepeatedJournalInvoiceApplicationsClearRoundingRemainder(WithOtherVATGroup: Boolean; SplitFinalCreditMemo: Boolean)
    var
        VATPostingSetup: Record "VAT Posting Setup";
        OtherVATPostingSetup: Record "VAT Posting Setup";
        CreditMemoVATPostingSetup: Record "VAT Posting Setup";
        GenJournalBatch: Record "Gen. Journal Batch";
        GenJournalLine: Record "Gen. Journal Line";
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        InvoiceCustLedgerEntry: Record "Cust. Ledger Entry";
        CreditMemoCustLedgerEntry: Record "Cust. Ledger Entry";
        InvoiceVATEntry: Record "VAT Entry";
        OtherVATEntry: Record "VAT Entry";
        RealizedVATEntry: Record "VAT Entry";
        CustomerNo: Code[20];
        InvoiceNo: Code[20];
        CreditMemoNo: Code[20];
        ApplicationAmounts: array[3] of Decimal;
        OtherGroupAmount: Decimal;
        CreditMemoAmount: Decimal;
        LineIndex: Integer;
        ApplicationIndex: Integer;
        ApplicationCount: Integer;
    begin
        // [SCENARIO 648925] Final group settlement clears rounding remainders after repeated partial applications.
        Initialize();

        // [GIVEN] A journal invoice for 232 with two original VAT entries, each with base 100 and 16 Cash Basis VAT.
        CreateCashBasisVATPostingSetup(VATPostingSetup, 16);
        CreditMemoVATPostingSetup := VATPostingSetup;
        if WithOtherVATGroup then begin
            OtherVATPostingSetup."VAT Bus. Posting Group" := VATPostingSetup."VAT Bus. Posting Group";
            CreateCashBasisVATPostingSetup(OtherVATPostingSetup, 8);
            OtherGroupAmount := 108;
            Clear(CreditMemoVATPostingSetup);
            CreditMemoVATPostingSetup."VAT Bus. Posting Group" := VATPostingSetup."VAT Bus. Posting Group";
            CreateCashBasisVATPostingSetup(CreditMemoVATPostingSetup, 16);
            CreditMemoVATPostingSetup.Validate("Sales VAT Account", VATPostingSetup."Sales VAT Account");
            CreditMemoVATPostingSetup.Validate("Sales VAT Unreal. Account", VATPostingSetup."Sales VAT Unreal. Account");
            CreditMemoVATPostingSetup.Modify(true);
        end;
        CustomerNo := CreateCustomer('', VATPostingSetup."VAT Bus. Posting Group");
        CreateGenJournalBatch(GenJournalBatch, GenJournalBatch."Template Type"::General);
        LibraryERM.CreateGeneralJnlLine(
          GenJournalLine, GenJournalBatch."Journal Template Name", GenJournalBatch.Name,
          GenJournalLine."Document Type"::Invoice, GenJournalLine."Account Type"::Customer, CustomerNo, 232 + OtherGroupAmount);
        InvoiceNo := GenJournalLine."Document No.";
        for LineIndex := 1 to 2 do begin
            LibraryERM.CreateGeneralJnlLine(
              GenJournalLine, GenJournalBatch."Journal Template Name", GenJournalBatch.Name,
              GenJournalLine."Document Type"::Invoice, GenJournalLine."Account Type"::"G/L Account",
              LibraryERM.CreateGLAccountWithVATPostingSetup(VATPostingSetup, GenJournalLine."Gen. Posting Type"::Sale), -116);
            GenJournalLine.Validate("Document No.", InvoiceNo);
            GenJournalLine.Modify(true);
        end;
        if WithOtherVATGroup then begin
            LibraryERM.CreateGeneralJnlLine(
              GenJournalLine, GenJournalBatch."Journal Template Name", GenJournalBatch.Name,
              GenJournalLine."Document Type"::Invoice, GenJournalLine."Account Type"::"G/L Account",
              LibraryERM.CreateGLAccountWithVATPostingSetup(OtherVATPostingSetup, GenJournalLine."Gen. Posting Type"::Sale),
              -OtherGroupAmount);
            GenJournalLine.Validate("Document No.", InvoiceNo);
            GenJournalLine.Modify(true);
        end;
        LibraryERM.PostGeneralJnlLine(GenJournalLine);
        LibraryERM.FindCustomerLedgerEntry(InvoiceCustLedgerEntry, InvoiceCustLedgerEntry."Document Type"::Invoice, InvoiceNo);
        InvoiceVATEntry.SetRange("Transaction No.", InvoiceCustLedgerEntry."Transaction No.");
        InvoiceVATEntry.SetRange("Document No.", InvoiceNo);
        InvoiceVATEntry.SetRange("VAT Prod. Posting Group", VATPostingSetup."VAT Prod. Posting Group");
        Assert.RecordCount(InvoiceVATEntry, 2);
        InvoiceVATEntry.FindSet();
        repeat
            InvoiceVATEntry.TestField("Document Type", InvoiceVATEntry."Document Type"::Invoice);
            InvoiceVATEntry.TestField("Unrealized VAT Entry No.", 0);
            InvoiceVATEntry.TestField("Remaining Unrealized Amount", -16);
            InvoiceVATEntry.TestField("Remaining Unrealized Base", -100);
        until InvoiceVATEntry.Next() = 0;

        // [GIVEN] Credit memos for 77.33, 77.33 and 77.34; the first two are applied and the last is ready to apply.
        ApplicationAmounts[1] := 77.33;
        ApplicationAmounts[2] := 77.33;
        ApplicationAmounts[3] := 77.34;
        ApplicationCount := ArrayLen(ApplicationAmounts);
        if SplitFinalCreditMemo then
            ApplicationCount := 2;
        for ApplicationIndex := 1 to ApplicationCount do begin
            CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::"Credit Memo", CustomerNo);
            SalesHeader.Validate("Prices Including VAT", true);
            SalesHeader.Modify(true);
            LibrarySales.CreateSalesLine(
              SalesLine, SalesHeader, SalesLine.Type::Item, CreateItem(CreditMemoVATPostingSetup."VAT Prod. Posting Group"), 1);
            SalesLine.Validate("Unit Price", ApplicationAmounts[ApplicationIndex]);
            SalesLine.Modify(true);
            CreditMemoAmount := ApplicationAmounts[ApplicationIndex];
            if SplitFinalCreditMemo and (ApplicationIndex = ApplicationCount) then begin
                // The second share uses the exact invoice VAT group; the first share uses the equivalent group.
                LibrarySales.CreateSalesLine(
                  SalesLine, SalesHeader, SalesLine.Type::Item, CreateItem(VATPostingSetup."VAT Prod. Posting Group"), 1);
                SalesLine.Validate("Unit Price", ApplicationAmounts[3]);
                SalesLine.Modify(true);
                CreditMemoAmount += ApplicationAmounts[3];
            end;
            CreditMemoNo := LibrarySales.PostSalesDocument(SalesHeader, true, true);
            LibraryERM.FindCustomerLedgerEntry(
              CreditMemoCustLedgerEntry, CreditMemoCustLedgerEntry."Document Type"::"Credit Memo", CreditMemoNo);
            CreditMemoCustLedgerEntry.CalcFields("Remaining Amount");
            Assert.AreEqual(
              -CreditMemoAmount, CreditMemoCustLedgerEntry."Remaining Amount",
              'Each credit memo must have the exact gross application amount');
            LibraryERM.SetApplyCustomerEntry(CreditMemoCustLedgerEntry, CreditMemoCustLedgerEntry."Remaining Amount");
            InvoiceCustLedgerEntry.Get(InvoiceCustLedgerEntry."Entry No.");
            LibraryERM.SetAppliestoIdCustomer(InvoiceCustLedgerEntry);
            if ApplicationIndex < ApplicationCount then
                LibraryERM.PostCustLedgerApplication(CreditMemoCustLedgerEntry);
        end;
        if not SplitFinalCreditMemo then begin
            InvoiceVATEntry.CalcSums("Remaining Unrealized Amount", "Remaining Unrealized Base");
            Assert.AreEqual(-10.68, InvoiceVATEntry."Remaining Unrealized Amount", 'Partial applications must leave the rounded remaining VAT');
            Assert.AreEqual(-66.68, InvoiceVATEntry."Remaining Unrealized Base", 'Partial applications must leave the rounded remaining base');
        end;
        InvoiceCustLedgerEntry.CalcFields("Remaining Amount");
        Assert.AreEqual(CreditMemoAmount + OtherGroupAmount, InvoiceCustLedgerEntry."Remaining Amount", 'Only the final application must settle the 16% group');

        // [WHEN] The final credit memo for 77.34 fully settles the 16% group.
        LibraryERM.PostCustLedgerApplication(CreditMemoCustLedgerEntry);

        // [THEN] Every original 16% invoice VAT entry is fully realized, including its rounding remainder.
        InvoiceCustLedgerEntry.Get(InvoiceCustLedgerEntry."Entry No.");
        InvoiceCustLedgerEntry.CalcFields("Remaining Amount");
        InvoiceCustLedgerEntry.TestField("Remaining Amount", OtherGroupAmount);
        InvoiceCustLedgerEntry.TestField(Open, WithOtherVATGroup);
        InvoiceVATEntry.FindSet();
        repeat
            InvoiceVATEntry.TestField("Remaining Unrealized Amount", 0);
            InvoiceVATEntry.TestField("Remaining Unrealized Base", 0);
            RealizedVATEntry.SetRange("Unrealized VAT Entry No.", InvoiceVATEntry."Entry No.");
            RealizedVATEntry.CalcSums(Amount, Base);
            Assert.AreEqual(-16, RealizedVATEntry.Amount, 'All original invoice VAT must be realized');
            Assert.AreEqual(-100, RealizedVATEntry.Base, 'All original invoice base must be realized');
        until InvoiceVATEntry.Next() = 0;
        if WithOtherVATGroup then begin
            OtherVATEntry.SetRange("Transaction No.", InvoiceCustLedgerEntry."Transaction No.");
            OtherVATEntry.SetRange("Document No.", InvoiceNo);
            OtherVATEntry.SetRange("VAT Prod. Posting Group", OtherVATPostingSetup."VAT Prod. Posting Group");
            Assert.RecordCount(OtherVATEntry, 1);
            OtherVATEntry.FindFirst();
            OtherVATEntry.TestField("Document Type", OtherVATEntry."Document Type"::Invoice);
            OtherVATEntry.TestField("Unrealized VAT Entry No.", 0);
            OtherVATEntry.TestField("Remaining Unrealized Amount", -8);
            OtherVATEntry.TestField("Remaining Unrealized Base", -100);
        end;
    end;

    [Test]
    procedure RepeatedPartialApplicationsOfOneCreditMemoRealizeAllGroupVAT()
    var
        VATPostingSetup: array[2] of Record "VAT Posting Setup";
        GenJournalBatch: Record "Gen. Journal Batch";
        GenJournalLine: Record "Gen. Journal Line";
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        InvoiceCustLedgerEntry: Record "Cust. Ledger Entry";
        CreditMemoCustLedgerEntry: Record "Cust. Ledger Entry";
        InvoiceVATEntry: Record "VAT Entry";
        CustomerNo: Code[20];
        InvoiceNo: Code[20];
        CreditMemoNo: Code[20];
        ApplicationAmounts: array[3] of Decimal;
        LineIndex: Integer;
        ApplicationIndex: Integer;
    begin
        // [SCENARIO 648925] Allocations of one credit memo applied in several parts cannot leave rounding remainders in any VAT group.
        Initialize();

        // [GIVEN] A journal invoice for 340 with two 16% entries (232 gross) and one 8% entry (108 gross).
        CreateCashBasisVATPostingSetup(VATPostingSetup[1], 16);
        VATPostingSetup[2]."VAT Bus. Posting Group" := VATPostingSetup[1]."VAT Bus. Posting Group";
        CreateCashBasisVATPostingSetup(VATPostingSetup[2], 8);
        CustomerNo := CreateCustomer('', VATPostingSetup[1]."VAT Bus. Posting Group");
        CreateGenJournalBatch(GenJournalBatch, GenJournalBatch."Template Type"::General);
        LibraryERM.CreateGeneralJnlLine(
          GenJournalLine, GenJournalBatch."Journal Template Name", GenJournalBatch.Name,
          GenJournalLine."Document Type"::Invoice, GenJournalLine."Account Type"::Customer, CustomerNo, 340);
        InvoiceNo := GenJournalLine."Document No.";
        for LineIndex := 1 to 2 do begin
            LibraryERM.CreateGeneralJnlLine(
              GenJournalLine, GenJournalBatch."Journal Template Name", GenJournalBatch.Name,
              GenJournalLine."Document Type"::Invoice, GenJournalLine."Account Type"::"G/L Account",
              LibraryERM.CreateGLAccountWithVATPostingSetup(VATPostingSetup[1], GenJournalLine."Gen. Posting Type"::Sale), -116);
            GenJournalLine.Validate("Document No.", InvoiceNo);
            GenJournalLine.Modify(true);
        end;
        LibraryERM.CreateGeneralJnlLine(
          GenJournalLine, GenJournalBatch."Journal Template Name", GenJournalBatch.Name,
          GenJournalLine."Document Type"::Invoice, GenJournalLine."Account Type"::"G/L Account",
          LibraryERM.CreateGLAccountWithVATPostingSetup(VATPostingSetup[2], GenJournalLine."Gen. Posting Type"::Sale), -108);
        GenJournalLine.Validate("Document No.", InvoiceNo);
        GenJournalLine.Modify(true);
        LibraryERM.PostGeneralJnlLine(GenJournalLine);
        LibraryERM.FindCustomerLedgerEntry(InvoiceCustLedgerEntry, InvoiceCustLedgerEntry."Document Type"::Invoice, InvoiceNo);

        // [GIVEN] A posted credit memo for 340 with the same group amounts (232 and 108).
        CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::"Credit Memo", CustomerNo);
        SalesHeader.Validate("Prices Including VAT", true);
        SalesHeader.Modify(true);
        LibrarySales.CreateSalesLine(
          SalesLine, SalesHeader, SalesLine.Type::Item, CreateItem(VATPostingSetup[1]."VAT Prod. Posting Group"), 1);
        SalesLine.Validate("Unit Price", 232);
        SalesLine.Modify(true);
        LibrarySales.CreateSalesLine(
          SalesLine, SalesHeader, SalesLine.Type::Item, CreateItem(VATPostingSetup[2]."VAT Prod. Posting Group"), 1);
        SalesLine.Validate("Unit Price", 108);
        SalesLine.Modify(true);
        CreditMemoNo := LibrarySales.PostSalesDocument(SalesHeader, true, true);

        // [WHEN] The credit memo is applied to the invoice as 100, 100 and 140.
        ApplicationAmounts[1] := 100;
        ApplicationAmounts[2] := 100;
        ApplicationAmounts[3] := 140;
        for ApplicationIndex := 1 to ArrayLen(ApplicationAmounts) do begin
            LibraryERM.FindCustomerLedgerEntry(
              CreditMemoCustLedgerEntry, CreditMemoCustLedgerEntry."Document Type"::"Credit Memo", CreditMemoNo);
            LibraryERM.SetApplyCustomerEntry(CreditMemoCustLedgerEntry, -ApplicationAmounts[ApplicationIndex]);
            // The applied amount is limited by the invoice's Amount to Apply.
            InvoiceCustLedgerEntry.Get(InvoiceCustLedgerEntry."Entry No.");
            InvoiceCustLedgerEntry.Validate("Amount to Apply", ApplicationAmounts[ApplicationIndex]);
            InvoiceCustLedgerEntry.Modify(true);
            LibraryERM.SetAppliestoIdCustomer(InvoiceCustLedgerEntry);
            LibraryERM.PostCustLedgerApplication(CreditMemoCustLedgerEntry);
        end;

        // [THEN] The invoice is closed and every original VAT entry is fully realized.
        InvoiceCustLedgerEntry.Get(InvoiceCustLedgerEntry."Entry No.");
        InvoiceCustLedgerEntry.CalcFields("Remaining Amount");
        InvoiceCustLedgerEntry.TestField("Remaining Amount", 0);
        InvoiceVATEntry.SetRange("Transaction No.", InvoiceCustLedgerEntry."Transaction No.");
        InvoiceVATEntry.SetRange("Document No.", InvoiceNo);
        Assert.RecordCount(InvoiceVATEntry, 3);
        InvoiceVATEntry.FindSet();
        repeat
            InvoiceVATEntry.TestField("Document Type", InvoiceVATEntry."Document Type"::Invoice);
            InvoiceVATEntry.TestField("Unrealized VAT Entry No.", 0);
            InvoiceVATEntry.TestField("Remaining Unrealized Amount", 0);
            InvoiceVATEntry.TestField("Remaining Unrealized Base", 0);
        until InvoiceVATEntry.Next() = 0;
    end;

    [Test]
    procedure ApplyingInvoiceToHalfJournalCrMemoRealizesProportionalVAT()
    begin
        // [SCENARIO 648925] An applying LCY invoice realizes half of each VAT group against a journal credit memo.
        // [GIVEN] An LCY invoice with two Cash Basis VAT groups and a journal credit memo for half its total.
        // [WHEN] The invoice is selected as the applying entry against the journal credit memo.
        // [THEN] Half of each group's VAT and base are realized with the corresponding VAT G/L transfers.
        VerifyApplyingInvoiceToGeneralJournalCrMemoVAT(0.5);
    end;

    [Test]
    procedure ApplyingInvoiceToQuarterJournalCrMemoRealizesProportionalVAT()
    begin
        // [SCENARIO 648925] An applying LCY invoice realizes one quarter of each VAT group against a journal credit memo.
        // [GIVEN] An LCY invoice with two Cash Basis VAT groups and a journal credit memo for one quarter of its total.
        // [WHEN] The invoice is selected as the applying entry against the journal credit memo.
        // [THEN] One quarter of each group's VAT and base are realized with the corresponding VAT G/L transfers.
        VerifyApplyingInvoiceToGeneralJournalCrMemoVAT(0.25);
    end;

    [Test]
    procedure PartialCrMemoWithRepeatedEquivalentVATGroupRealizesProportionalInvoiceVAT()
    begin
        // [SCENARIO 648925] Repeated equivalent VAT groups preserve proportional invoice VAT realization
        // [GIVEN] A posted invoice with two lines totaling 1000 plus 16% Cash Basis VAT in the same VAT group
        // [GIVEN] An applied credit memo with two lines totaling 500 in a different but equivalent VAT product posting group
        // [WHEN] The credit memo is posted
        // [THEN] Half of the invoice unrealized VAT amount and base remain despite the repeated VAT groups
        // [THEN] The credit memo VAT entries net to zero and no VAT G/L transfers are posted
        VerifyPartialCrMemoWithEquivalentDifferentVATGroup(2);
    end;

    [Test]
    procedure PostedCrMemoApplicationWithMandatoryJournalTemplatePreservesVATGroups()
    var
        VATPostingSetup: array[2] of Record "VAT Posting Setup";
        CreditMemoVATPostingSetup: Record "VAT Posting Setup";
        GeneralLedgerSetup: Record "General Ledger Setup";
        GenJournalBatch: Record "Gen. Journal Batch";
        GenJournalTemplate: Record "Gen. Journal Template";
        SalesLine: Record "Sales Line";
        InvoiceCustLedgerEntry: Record "Cust. Ledger Entry";
        CreditMemoCustLedgerEntry: Record "Cust. Ledger Entry";
        VATEntry: Record "VAT Entry";
        GLEntry: Record "G/L Entry";
        CustomerNo: Code[20];
        ItemNo: array[2] of Code[20];
        InvoiceNo: Code[20];
        CreditMemoNo: Code[20];
        UnitPrice: array[2] of Decimal;
        GroupIndex: Integer;
        LastVATEntryNo: BigInteger;
        LastGLEntryNo: BigInteger;
    begin
        // [SCENARIO 648925] Applying a posted sales credit memo preserves VAT groups when journal templates are mandatory.
        Initialize();

        // [GIVEN] A posted invoice with 1000 at 10% and 2000 at 21% Cash Basis VAT.
        UnitPrice[1] := 1000;
        UnitPrice[2] := 2000;
        InvoiceNo := CreateMultiVATGroupSalesInvoice(VATPostingSetup, CustomerNo, ItemNo, UnitPrice);

        // [GIVEN] A standalone posted credit memo for 500 in a different group equivalent only to the 10% group.
        CreditMemoVATPostingSetup."VAT Bus. Posting Group" := VATPostingSetup[1]."VAT Bus. Posting Group";
        CreateCashBasisVATPostingSetup(CreditMemoVATPostingSetup, 10);
        CreditMemoVATPostingSetup.Validate("Sales VAT Account", VATPostingSetup[1]."Sales VAT Account");
        CreditMemoVATPostingSetup.Validate("Sales VAT Unreal. Account", VATPostingSetup[1]."Sales VAT Unreal. Account");
        CreditMemoVATPostingSetup.Modify(true);
        CreditMemoNo := CreateAndPostSalesDocument(
          SalesLine, CustomerNo, SalesLine."Document Type"::"Credit Memo", SalesLine.Type::Item,
          CreateItem(CreditMemoVATPostingSetup."VAT Prod. Posting Group"), 1, 500);

        // [GIVEN] Mandatory journal templates and a configured application batch.
        CreateGenJournalBatch(GenJournalBatch, GenJournalTemplate.Type::General);
        GeneralLedgerSetup.Get();
        GeneralLedgerSetup.Validate("Apply Jnl. Template Name", GenJournalBatch."Journal Template Name");
        GeneralLedgerSetup.Validate("Apply Jnl. Batch Name", GenJournalBatch.Name);
        GeneralLedgerSetup.Validate("Journal Templ. Name Mandatory", true);
        GeneralLedgerSetup.Modify(true);

        // [WHEN] The posted credit memo is applied to the invoice.
        LibraryERM.FindCustomerLedgerEntry(CreditMemoCustLedgerEntry, CreditMemoCustLedgerEntry."Document Type"::"Credit Memo", CreditMemoNo);
        CreditMemoCustLedgerEntry.CalcFields("Remaining Amount");
        LibraryERM.SetApplyCustomerEntry(CreditMemoCustLedgerEntry, CreditMemoCustLedgerEntry."Remaining Amount");
        LibraryERM.FindCustomerLedgerEntry(InvoiceCustLedgerEntry, InvoiceCustLedgerEntry."Document Type"::Invoice, InvoiceNo);
        LibraryERM.SetAppliestoIdCustomer(InvoiceCustLedgerEntry);
        VATEntry.FindLast();
        LastVATEntryNo := VATEntry."Entry No.";
        GLEntry.FindLast();
        LastGLEntryNo := GLEntry."Entry No.";
        LibraryERM.PostCustLedgerApplication(CreditMemoCustLedgerEntry);

        // [THEN] Half of the 10% invoice group's VAT and base remain, and the 21% group is unchanged.
        for GroupIndex := 1 to ArrayLen(VATPostingSetup) do begin
            VATEntry.Reset();
            FindVATEntryByDocumentAndPostingGroup(
              VATEntry, VATEntry.Type::Sale, VATEntry."Document Type"::Invoice,
              InvoiceNo, VATPostingSetup[GroupIndex]."VAT Prod. Posting Group");
            if GroupIndex = 1 then begin
                Assert.AreEqual(-50, VATEntry."Remaining Unrealized Amount", 'Only half of the equivalent invoice VAT group must remain');
                Assert.AreEqual(-500, VATEntry."Remaining Unrealized Base", 'Only half of the equivalent invoice base must remain');
            end else begin
                Assert.AreEqual(-420, VATEntry."Remaining Unrealized Amount", 'The unrelated invoice VAT group must remain unchanged');
                Assert.AreEqual(-2000, VATEntry."Remaining Unrealized Base", 'The unrelated invoice base must remain unchanged');
            end;
        end;

        // [THEN] The application creates two offsetting realizations of 50 VAT on a base of 500.
        VATEntry.Reset();
        VATEntry.SetFilter("Entry No.", '>%1', LastVATEntryNo);
        Assert.RecordCount(VATEntry, 2);
        VATEntry.FindSet();
        repeat
            Assert.AreEqual(50, Abs(VATEntry.Amount), 'Each VAT realization must use only the equivalent group amount');
            Assert.AreEqual(500, Abs(VATEntry.Base), 'Each VAT realization must use only the equivalent group base');
        until VATEntry.Next() = 0;
        VATEntry.CalcSums(Amount, Base);
        Assert.AreEqual(0, VATEntry.Amount, 'Application VAT amounts must offset');
        Assert.AreEqual(0, VATEntry.Base, 'Application VAT bases must offset');

        // [THEN] No VAT G/L transfers are created for either invoice group.
        GLEntry.SetFilter("Entry No.", '>%1', LastGLEntryNo);
        for GroupIndex := 1 to ArrayLen(VATPostingSetup) do begin
            GLEntry.SetRange("G/L Account No.", VATPostingSetup[GroupIndex]."Sales VAT Account");
            Assert.IsTrue(GLEntry.IsEmpty(), 'Posted sales application must not transfer realized VAT to G/L');
            GLEntry.SetRange("G/L Account No.", VATPostingSetup[GroupIndex]."Sales VAT Unreal. Account");
            Assert.IsTrue(GLEntry.IsEmpty(), 'Posted sales application must not transfer unrealized VAT to G/L');
        end;
    end;

    local procedure VerifyPartialCrMemoWithEquivalentDifferentVATGroup(LineCount: Integer)
    var
        VATPostingSetup: array[2] of Record "VAT Posting Setup";
        GLAccount: Record "G/L Account";
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        VATEntry: Record "VAT Entry";
        CustomerNo: Code[20];
        InvoiceNo: Code[20];
        CreditMemoNo: Code[20];
        InvoiceUnitPrice: Decimal;
        CreditMemoUnitPrice: Decimal;
        LineIndex: Integer;
    begin
        // [SCENARIO 648925] Partial credit memo with an equivalent different VAT group realizes invoice VAT proportionally
        Initialize();

        // [GIVEN] Two equivalent Cash Basis VAT posting setups with different VAT product posting groups
        CreateCashBasisVATPostingSetup(VATPostingSetup[1], 16);
        VATPostingSetup[2]."VAT Bus. Posting Group" := VATPostingSetup[1]."VAT Bus. Posting Group";
        CreateCashBasisVATPostingSetup(VATPostingSetup[2], 16);
        VATPostingSetup[2].Validate("Sales VAT Account", VATPostingSetup[1]."Sales VAT Account");
        VATPostingSetup[2].Validate("Sales VAT Unreal. Account", VATPostingSetup[1]."Sales VAT Unreal. Account");
        VATPostingSetup[2].Modify(true);

        // [GIVEN] Posted Sales Invoice totaling 1000 with all G/L Account lines using the first VAT product posting group
        CreateGLAccount(GLAccount, VATPostingSetup[1]."VAT Prod. Posting Group");
        CustomerNo := CreateCustomer('', VATPostingSetup[1]."VAT Bus. Posting Group");
        InvoiceUnitPrice := 1000;
        CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::Invoice, CustomerNo);
        for LineIndex := 1 to LineCount do begin
            LibrarySales.CreateSalesLine(SalesLine, SalesHeader, SalesLine.Type::"G/L Account", GLAccount."No.", 1);
            SalesLine.Validate("Unit Price", InvoiceUnitPrice / LineCount);
            SalesLine.Modify(true);
        end;
        InvoiceNo := LibrarySales.PostSalesDocument(SalesHeader, true, true);

        // [GIVEN] Partial Sales Credit Memo for 500 using the second VAT product posting group, applied to the invoice
        CreditMemoUnitPrice := InvoiceUnitPrice / 2;
        CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::"Credit Memo", CustomerNo);
        SalesHeader.Validate("Applies-to Doc. Type", SalesHeader."Applies-to Doc. Type"::Invoice);
        SalesHeader.Validate("Applies-to Doc. No.", InvoiceNo);
        SalesHeader.Modify(true);
        for LineIndex := 1 to LineCount do begin
            LibrarySales.CreateSalesLine(SalesLine, SalesHeader, SalesLine.Type::"G/L Account", GLAccount."No.", 1);
            SalesLine.Validate("VAT Prod. Posting Group", VATPostingSetup[2]."VAT Prod. Posting Group");
            SalesLine.Validate("Unit Price", CreditMemoUnitPrice / LineCount);
            SalesLine.Modify(true);
        end;

        // [WHEN] Post the Sales Credit Memo
        CreditMemoNo := LibrarySales.PostSalesDocument(SalesHeader, true, true);

        // [THEN] Half of the invoice unrealized VAT remains
        FindVATEntryByDocumentAndPostingGroup(
          VATEntry, VATEntry.Type::Sale, VATEntry."Document Type"::Invoice,
          InvoiceNo, VATPostingSetup[1]."VAT Prod. Posting Group");
        Assert.AreNearlyEqual(
          -Round((InvoiceUnitPrice - CreditMemoUnitPrice) * 16 / 100),
          VATEntry."Remaining Unrealized Amount",
          LibraryERM.GetAmountRoundingPrecision(),
          'Invoice remaining unrealized VAT amount should reflect the partial credit memo');
        Assert.AreNearlyEqual(
          -(InvoiceUnitPrice - CreditMemoUnitPrice),
          VATEntry."Remaining Unrealized Base",
          LibraryERM.GetAmountRoundingPrecision(),
          'Invoice remaining unrealized VAT base should reflect the partial credit memo');

        // [THEN] Credit Memo has the initial entry and both offsetting proportional realized VAT entries
        VATEntry.Reset();
        VATEntry.SetRange("Document Type", VATEntry."Document Type"::"Credit Memo");
        VATEntry.SetRange("Document No.", CreditMemoNo);
        Assert.AreEqual(3, VATEntry.Count(), 'Credit memo should have three VAT entries');
        VATEntry.CalcSums(Base, Amount);
        Assert.AreEqual(0, VATEntry.Base, 'Credit memo VAT entry base should net to zero');
        Assert.AreEqual(0, VATEntry.Amount, 'Credit memo VAT entry amount should net to zero');

        // [THEN] No G/L entries transfer VAT between unrealized and realized accounts
        VerifyInvoiceUnrealizedVATGLEntriesDoNotExist(CreditMemoNo, VATPostingSetup[1]);
    end;

    [Test]
    procedure CrMemoWithDifferentNonEquivalentVATGroupDoesNotRealizeInvoiceVAT()
    var
        VATPostingSetup: array[2] of Record "VAT Posting Setup";
        GLAccount: Record "G/L Account";
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        VATEntry: Record "VAT Entry";
        CustomerNo: Code[20];
        InvoiceNo: Code[20];
        CreditMemoNo: Code[20];
        UnitPrice: Decimal;
    begin
        // [SCENARIO 648925] Different Cash Basis VAT groups with different VAT accounts are not treated as equivalent
        Initialize();

        // [GIVEN] Two Cash Basis VAT posting setups with the same percentage but different VAT accounts
        CreateCashBasisVATPostingSetup(VATPostingSetup[1], 16);
        VATPostingSetup[2]."VAT Bus. Posting Group" := VATPostingSetup[1]."VAT Bus. Posting Group";
        CreateCashBasisVATPostingSetup(VATPostingSetup[2], 16);

        // [GIVEN] Posted Sales Invoice with one G/L Account line using the first VAT product posting group
        CreateGLAccount(GLAccount, VATPostingSetup[1]."VAT Prod. Posting Group");
        CustomerNo := CreateCustomer('', VATPostingSetup[1]."VAT Bus. Posting Group");
        UnitPrice := 1000;
        CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::Invoice, CustomerNo);
        LibrarySales.CreateSalesLine(SalesLine, SalesHeader, SalesLine.Type::"G/L Account", GLAccount."No.", 1);
        SalesLine.Validate("Unit Price", UnitPrice);
        SalesLine.Modify(true);
        InvoiceNo := LibrarySales.PostSalesDocument(SalesHeader, true, true);

        // [GIVEN] Full Sales Credit Memo using the non-equivalent VAT product posting group, applied to the invoice
        CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::"Credit Memo", CustomerNo);
        SalesHeader.Validate("Applies-to Doc. Type", SalesHeader."Applies-to Doc. Type"::Invoice);
        SalesHeader.Validate("Applies-to Doc. No.", InvoiceNo);
        SalesHeader.Modify(true);
        LibrarySales.CreateSalesLine(SalesLine, SalesHeader, SalesLine.Type::"G/L Account", GLAccount."No.", 1);
        SalesLine.Validate("VAT Prod. Posting Group", VATPostingSetup[2]."VAT Prod. Posting Group");
        SalesLine.Validate("Unit Price", UnitPrice);
        SalesLine.Modify(true);

        // [WHEN] Post the Sales Credit Memo
        CreditMemoNo := LibrarySales.PostSalesDocument(SalesHeader, true, true);

        // [THEN] Invoice unrealized VAT remains unchanged because the VAT posting setups are not equivalent
        FindVATEntryByDocumentAndPostingGroup(
          VATEntry, VATEntry.Type::Sale, VATEntry."Document Type"::Invoice,
          InvoiceNo, VATPostingSetup[1]."VAT Prod. Posting Group");
        Assert.AreNearlyEqual(
          -Round(UnitPrice * 16 / 100),
          VATEntry."Remaining Unrealized Amount",
          LibraryERM.GetAmountRoundingPrecision(),
          'Invoice remaining unrealized VAT amount should remain unchanged');
        Assert.AreNearlyEqual(
          -UnitPrice,
          VATEntry."Remaining Unrealized Base",
          LibraryERM.GetAmountRoundingPrecision(),
          'Invoice remaining unrealized VAT base should remain unchanged');

        // [THEN] The missing invoice realization entry is not created for non-equivalent VAT posting setups
        VATEntry.Reset();
        VATEntry.SetRange("Document Type", VATEntry."Document Type"::"Credit Memo");
        VATEntry.SetRange("Document No.", CreditMemoNo);
        Assert.AreEqual(2, VATEntry.Count(), 'Credit memo should have two VAT entries');

        // [THEN] No G/L entries transfer VAT between unrealized and realized accounts
        VerifyInvoiceUnrealizedVATGLEntriesDoNotExist(CreditMemoNo, VATPostingSetup[1]);
    end;

    [Test]
    procedure CrMemoSplitAcrossExactAndEquivalentVATGroupsRealizesInvoiceVAT()
    var
        InvoiceVATPostingSetup: array[2] of Record "VAT Posting Setup";
        EquivalentVATPostingSetup: Record "VAT Posting Setup";
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        VATEntry: Record "VAT Entry";
        CustomerNo: Code[20];
        ItemNo: array[2] of Code[20];
        InvoiceNo: Code[20];
        CreditMemoNo: Code[20];
        UnitPrice: Decimal;
    begin
        // [SCENARIO 648925] One invoice VAT group can be split across exact and equivalent Credit Memo VAT groups
        Initialize();

        // [GIVEN] Cash Basis VAT posting setups at 16% and 8%, plus an equivalent 8% setup
        CreateCashBasisVATPostingSetup(InvoiceVATPostingSetup[1], 16);
        InvoiceVATPostingSetup[2]."VAT Bus. Posting Group" := InvoiceVATPostingSetup[1]."VAT Bus. Posting Group";
        CreateCashBasisVATPostingSetup(InvoiceVATPostingSetup[2], 8);
        EquivalentVATPostingSetup."VAT Bus. Posting Group" := InvoiceVATPostingSetup[2]."VAT Bus. Posting Group";
        CreateCashBasisVATPostingSetup(EquivalentVATPostingSetup, 8);
        EquivalentVATPostingSetup.Validate("Sales VAT Account", InvoiceVATPostingSetup[2]."Sales VAT Account");
        EquivalentVATPostingSetup.Validate("Sales VAT Unreal. Account", InvoiceVATPostingSetup[2]."Sales VAT Unreal. Account");
        EquivalentVATPostingSetup.Modify(true);

        // [GIVEN] Posted Sales Invoice with one line of 1000 for each original VAT group
        ItemNo[1] := CreateItem(InvoiceVATPostingSetup[1]."VAT Prod. Posting Group");
        ItemNo[2] := CreateItem(InvoiceVATPostingSetup[2]."VAT Prod. Posting Group");
        CustomerNo := CreateCustomer('', InvoiceVATPostingSetup[1]."VAT Bus. Posting Group");
        UnitPrice := 1000;
        CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::Invoice, CustomerNo);
        LibrarySales.CreateSalesLine(SalesLine, SalesHeader, SalesLine.Type::Item, ItemNo[1], 1);
        SalesLine.Validate("Unit Price", UnitPrice);
        SalesLine.Modify(true);
        LibrarySales.CreateSalesLine(SalesLine, SalesHeader, SalesLine.Type::Item, ItemNo[2], 1);
        SalesLine.Validate("Unit Price", UnitPrice);
        SalesLine.Modify(true);
        InvoiceNo := LibrarySales.PostSalesDocument(SalesHeader, true, true);

        // [GIVEN] Applied Sales Credit Memo splitting the amount equally between both VAT groups
        CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::"Credit Memo", CustomerNo);
        SalesHeader.Validate("Applies-to Doc. Type", SalesHeader."Applies-to Doc. Type"::Invoice);
        SalesHeader.Validate("Applies-to Doc. No.", InvoiceNo);
        SalesHeader.Modify(true);
        LibrarySales.CreateSalesLine(SalesLine, SalesHeader, SalesLine.Type::Item, ItemNo[1], 1);
        SalesLine.Validate("Unit Price", UnitPrice);
        SalesLine.Modify(true);
        LibrarySales.CreateSalesLine(SalesLine, SalesHeader, SalesLine.Type::Item, ItemNo[2], 1);
        SalesLine.Validate("Unit Price", UnitPrice / 2);
        SalesLine.Modify(true);
        LibrarySales.CreateSalesLine(SalesLine, SalesHeader, SalesLine.Type::Item, ItemNo[2], 1);
        SalesLine.Validate("VAT Prod. Posting Group", EquivalentVATPostingSetup."VAT Prod. Posting Group");
        SalesLine.Validate("Unit Price", UnitPrice / 2);
        SalesLine.Modify(true);

        // [WHEN] Post the Sales Credit Memo
        CreditMemoNo := LibrarySales.PostSalesDocument(SalesHeader, true, true);

        // [THEN] Invoice unrealized VAT is fully realized
        VerifyUnrealizedVATFullyRealized(InvoiceNo, InvoiceVATPostingSetup[1]."VAT Prod. Posting Group");
        VerifyUnrealizedVATFullyRealized(InvoiceNo, InvoiceVATPostingSetup[2]."VAT Prod. Posting Group");

        // [THEN] Each Credit Memo VAT group has its initial entry and both offsetting realized entries
        VATEntry.SetRange("Document Type", VATEntry."Document Type"::"Credit Memo");
        VATEntry.SetRange("Document No.", CreditMemoNo);
        Assert.AreEqual(9, VATEntry.Count(), 'Credit memo should have nine VAT entries');
        VATEntry.CalcSums(Base, Amount);
        Assert.AreEqual(0, VATEntry.Base, 'Credit memo VAT entry base should net to zero');
        Assert.AreEqual(0, VATEntry.Amount, 'Credit memo VAT entry amount should net to zero');
        VATEntry.SetRange("VAT Prod. Posting Group", InvoiceVATPostingSetup[1]."VAT Prod. Posting Group");
        Assert.AreEqual(3, VATEntry.Count(), 'Credit memo should have three VAT entries for the 16% VAT group');
        VATEntry.SetRange("VAT Prod. Posting Group", InvoiceVATPostingSetup[2]."VAT Prod. Posting Group");
        Assert.AreEqual(3, VATEntry.Count(), 'Credit memo should have three VAT entries for the exact 8% VAT group');
        VATEntry.SetRange("VAT Prod. Posting Group", EquivalentVATPostingSetup."VAT Prod. Posting Group");
        Assert.AreEqual(3, VATEntry.Count(), 'Credit memo should have three VAT entries for the equivalent VAT group');

        // [THEN] No G/L entries transfer VAT between unrealized and realized accounts
        VerifyInvoiceUnrealizedVATGLEntriesDoNotExist(CreditMemoNo, InvoiceVATPostingSetup[1]);
        VerifyInvoiceUnrealizedVATGLEntriesDoNotExist(CreditMemoNo, InvoiceVATPostingSetup[2]);
    end;

    [Test]
    procedure ExactVATGroupWithOffsettingLinesDoesNotUseEquivalentVATGroup()
    var
        VATPostingSetup: array[2] of Record "VAT Posting Setup";
        CustLedgerEntry: Record "Cust. Ledger Entry";
        CreditMemoDocumentNo: Code[20];
        CreditMemoVATBusPostingGroup: Code[20];
        CreditMemoVATProdPostingGroup: Code[20];
        CreditMemoPartAmount: Decimal;
        SettledAmount: Decimal;
    begin
        // [SCENARIO 648925] A positive settlement preserves the zero amount of an exact VAT group with offsetting lines.
        Initialize();

        // [GIVEN] Two equivalent Cash Basis VAT posting setups at 16% with different VAT product posting groups
        // [GIVEN] Credit Memo lines of 116 and -116 in the exact VAT group and 232 in the equivalent VAT group
        SettledAmount := 116;
        CreditMemoDocumentNo := CreateCrMemoWithOffsettingVATLines(VATPostingSetup, SettledAmount);

        // [WHEN] Calculate the exact VAT group's share of a positive settlement of 116
        CreditMemoPartAmount :=
          CustLedgerEntry.GetCreditMemoPartAmountByVAT(
            CreditMemoDocumentNo, VATPostingSetup[1]."VAT Bus. Posting Group",
            VATPostingSetup[1]."VAT Prod. Posting Group", SettledAmount,
            CreditMemoVATBusPostingGroup, CreditMemoVATProdPostingGroup);

        // [THEN] The share is zero and the exact VAT posting groups are preserved
        Assert.AreEqual(0, CreditMemoPartAmount, 'Offsetting exact VAT group amounts must remain zero');
        Assert.AreEqual(
          VATPostingSetup[1]."VAT Bus. Posting Group", CreditMemoVATBusPostingGroup,
          'The exact VAT business posting group must be preserved');
        Assert.AreEqual(
          VATPostingSetup[1]."VAT Prod. Posting Group", CreditMemoVATProdPostingGroup,
          'The exact VAT product posting group must be preserved');
    end;

    [Test]
    procedure EquivalentVATGroupsWithOffsettingLinesRemainAmbiguous()
    var
        VATPostingSetup: array[2] of Record "VAT Posting Setup";
        InvoiceVATPostingSetup: Record "VAT Posting Setup";
        CustLedgerEntry: Record "Cust. Ledger Entry";
        CreditMemoDocumentNo: Code[20];
        CreditMemoVATBusPostingGroup: Code[20];
        CreditMemoVATProdPostingGroup: Code[20];
        CreditMemoPartAmount: Decimal;
    begin
        // [SCENARIO 648925] An equivalent VAT group with a zero total still makes the group mapping ambiguous.
        Initialize();

        // [GIVEN] Two equivalent credit memo VAT groups with totals of zero and 232
        CreditMemoDocumentNo := CreateCrMemoWithOffsettingVATLines(VATPostingSetup, 116);

        // [GIVEN] An invoice VAT group equivalent to both credit memo groups but with a different code
        InvoiceVATPostingSetup."VAT Bus. Posting Group" := VATPostingSetup[1]."VAT Bus. Posting Group";
        CreateCashBasisVATPostingSetup(InvoiceVATPostingSetup, 16);
        InvoiceVATPostingSetup.Validate("Sales VAT Account", VATPostingSetup[1]."Sales VAT Account");
        InvoiceVATPostingSetup.Validate("Sales VAT Unreal. Account", VATPostingSetup[1]."Sales VAT Unreal. Account");
        InvoiceVATPostingSetup.Modify(true);

        // [WHEN] Calculate the invoice VAT group's share of a settlement of 116
        CreditMemoPartAmount :=
          CustLedgerEntry.GetCreditMemoPartAmountByVAT(
            CreditMemoDocumentNo, InvoiceVATPostingSetup."VAT Bus. Posting Group",
            InvoiceVATPostingSetup."VAT Prod. Posting Group", 116,
            CreditMemoVATBusPostingGroup, CreditMemoVATProdPostingGroup);

        // [THEN] No amount or VAT group is selected because both equivalent combinations must be considered
        Assert.AreEqual(0, CreditMemoPartAmount, 'Ambiguous equivalent VAT groups must not allocate an amount');
        Assert.AreEqual('', CreditMemoVATBusPostingGroup, 'An ambiguous mapping must not select a VAT business posting group');
        Assert.AreEqual('', CreditMemoVATProdPostingGroup, 'An ambiguous mapping must not select a VAT product posting group');
    end;

    [Test]
    procedure InvoiceVATGroupMappingReusesOperationScopedGroups()
    var
        VATPostingSetup: array[2] of Record "VAT Posting Setup";
        InvoiceVATPostingSetup: Record "VAT Posting Setup";
        TempDocumentVATPostingSetup: Record "VAT Posting Setup" temporary;
        SalesInvoiceLine: Record "Sales Invoice Line";
        CustLedgerEntry: Record "Cust. Ledger Entry";
        CreditMemoDocumentNo: Code[20];
        InvoiceVATBusPostingGroup: Code[20];
        InvoiceVATProdPostingGroup: Code[20];
        InvoiceVATGroupsLoaded: Boolean;
    begin
        // [SCENARIO 648925] A second VAT group mapping reuses the invoice groups loaded in the same operation.
        Initialize();
        CreditMemoDocumentNo := CreateCrMemoWithOffsettingVATLines(VATPostingSetup, 116);
        InvoiceVATPostingSetup."VAT Bus. Posting Group" := VATPostingSetup[1]."VAT Bus. Posting Group";
        CreateCashBasisVATPostingSetup(InvoiceVATPostingSetup, 16);
        InvoiceVATPostingSetup.Validate("Sales VAT Account", VATPostingSetup[1]."Sales VAT Account");
        InvoiceVATPostingSetup.Validate("Sales VAT Unreal. Account", VATPostingSetup[1]."Sales VAT Unreal. Account");
        InvoiceVATPostingSetup.Modify(true);

        // [GIVEN] Two invoice lines with the same group, equivalent to both credit memo groups
        SalesInvoiceLine."Document No." :=
          LibraryUtility.GenerateRandomCode(SalesInvoiceLine.FieldNo("Document No."), DATABASE::"Sales Invoice Line");
        SalesInvoiceLine."Line No." := 10000;
        SalesInvoiceLine.Type := SalesInvoiceLine.Type::"G/L Account";
        SalesInvoiceLine."VAT Bus. Posting Group" := InvoiceVATPostingSetup."VAT Bus. Posting Group";
        SalesInvoiceLine."VAT Prod. Posting Group" := InvoiceVATPostingSetup."VAT Prod. Posting Group";
        SalesInvoiceLine.Insert();
        SalesInvoiceLine."Line No." += 10000;
        SalesInvoiceLine.Insert();
        CustLedgerEntry."Document No." := SalesInvoiceLine."Document No.";

        // [GIVEN] Invoice groups have been loaded by mapping the first credit memo group
        Assert.IsTrue(
          CustLedgerEntry.GetInvoiceVATPostingGroupForCreditMemoVATGroup(
            CreditMemoDocumentNo, VATPostingSetup[1]."VAT Bus. Posting Group", VATPostingSetup[1]."VAT Prod. Posting Group",
            InvoiceVATBusPostingGroup, InvoiceVATProdPostingGroup, TempDocumentVATPostingSetup, InvoiceVATGroupsLoaded),
          'The initial mapping must load the invoice groups');

        // [GIVEN] The invoice lines are removed to detect any repeated read of the document
        SalesInvoiceLine.SetRange("Document No.", CustLedgerEntry."Document No.");
        SalesInvoiceLine.DeleteAll();

        // [WHEN] Map the second credit memo group in the same operation
        Assert.IsTrue(
          CustLedgerEntry.GetInvoiceVATPostingGroupForCreditMemoVATGroup(
            CreditMemoDocumentNo, VATPostingSetup[2]."VAT Bus. Posting Group", VATPostingSetup[2]."VAT Prod. Posting Group",
            InvoiceVATBusPostingGroup, InvoiceVATProdPostingGroup, TempDocumentVATPostingSetup, InvoiceVATGroupsLoaded),
          'The next credit memo group must reuse the invoice groups already loaded');

        // [THEN] The mapping uses the single cached invoice group without reloading the deleted lines
        Assert.IsTrue(InvoiceVATGroupsLoaded, 'Invoice groups must remain marked as loaded');
        Assert.RecordCount(TempDocumentVATPostingSetup, 1);
        Assert.AreEqual(InvoiceVATPostingSetup."VAT Bus. Posting Group", InvoiceVATBusPostingGroup, 'Cached invoice VAT business group must match');
        Assert.AreEqual(InvoiceVATPostingSetup."VAT Prod. Posting Group", InvoiceVATProdPostingGroup, 'Cached invoice VAT product group must match');
    end;

    [Test]
    procedure JournalInvoiceVATGroupMappingCachesExactAndEquivalentGroups()
    var
        VATPostingSetup: array[2] of Record "VAT Posting Setup";
        InvoiceVATPostingSetup: array[2] of Record "VAT Posting Setup";
        TempDocumentVATPostingSetup: Record "VAT Posting Setup" temporary;
        CustLedgerEntry: Record "Cust. Ledger Entry";
        GenJournalLine: Record "Gen. Journal Line";
        VATEntry: Record "VAT Entry";
        SalesCrMemoLine: Record "Sales Cr.Memo Line";
        CreditMemoVATGroupAmounts: Dictionary of [Code[20], Dictionary of [Code[20], Decimal]];
        CreditMemoAmount: Decimal;
        CreditMemoAmountsLoaded: Boolean;
        CreditMemoDocumentNo: Code[20];
        InvoiceVATBusPostingGroup: Code[20];
        InvoiceVATProdPostingGroup: Code[20];
        InvoiceVATGroupsLoaded: Boolean;
        GroupIndex: Integer;
    begin
        // [SCENARIO 648925] An exact journal invoice mapping caches all groups for a later equivalent mapping.
        Initialize();

        // [GIVEN] Credit memo groups at 16% and 21%, and an equivalent but different invoice group at 21%.
        CreditMemoDocumentNo := CreateCrMemoWithOffsettingVATLines(VATPostingSetup, 116);
        VATPostingSetup[2].Validate("VAT %", 21);
        VATPostingSetup[2].Modify(true);
        InvoiceVATPostingSetup[1] := VATPostingSetup[1];
        InvoiceVATPostingSetup[2]."VAT Bus. Posting Group" := VATPostingSetup[2]."VAT Bus. Posting Group";
        CreateCashBasisVATPostingSetup(InvoiceVATPostingSetup[2], 21);
        InvoiceVATPostingSetup[2].Validate("Sales VAT Account", VATPostingSetup[2]."Sales VAT Account");
        InvoiceVATPostingSetup[2].Validate("Sales VAT Unreal. Account", VATPostingSetup[2]."Sales VAT Unreal. Account");
        InvoiceVATPostingSetup[2].Modify(true);

        // [GIVEN] Original invoice VAT entries for bases of 1000 and 2000, with half remaining unrealized.
        CustLedgerEntry."Document Type" := CustLedgerEntry."Document Type"::Invoice;
        CustLedgerEntry."Document No." :=
          LibraryUtility.GenerateRandomCode(CustLedgerEntry.FieldNo("Document No."), DATABASE::"Cust. Ledger Entry");
        for GroupIndex := 1 to ArrayLen(InvoiceVATPostingSetup) do begin
            VATEntry.Init();
            VATEntry."Entry No." := VATEntry.GetNextEntryNo();
            if GroupIndex = 1 then
                CustLedgerEntry."Transaction No." := VATEntry."Entry No.";
            VATEntry."Transaction No." := CustLedgerEntry."Transaction No.";
            VATEntry."Document Type" := VATEntry."Document Type"::Invoice;
            VATEntry."Document No." := CustLedgerEntry."Document No.";
            VATEntry.Type := VATEntry.Type::Sale;
            VATEntry."VAT Bus. Posting Group" := InvoiceVATPostingSetup[GroupIndex]."VAT Bus. Posting Group";
            VATEntry."VAT Prod. Posting Group" := InvoiceVATPostingSetup[GroupIndex]."VAT Prod. Posting Group";
            VATEntry."Unrealized Base" := -1000 * GroupIndex;
            VATEntry."Unrealized Amount" := VATEntry."Unrealized Base" * InvoiceVATPostingSetup[GroupIndex]."VAT %" / 100;
            VATEntry."Remaining Unrealized Base" := VATEntry."Unrealized Base" / 2;
            VATEntry."Remaining Unrealized Amount" := VATEntry."Unrealized Amount" / 2;
            VATEntry.Insert();
        end;

        // [GIVEN] Both invoice and credit memo groups are cached by an exact mapping.
        Assert.IsTrue(
          CustLedgerEntry.GetInvoiceVATPostingGroupForCreditMemoVATGroup(
            CreditMemoDocumentNo, VATPostingSetup[1]."VAT Bus. Posting Group", VATPostingSetup[1]."VAT Prod. Posting Group",
            InvoiceVATBusPostingGroup, InvoiceVATProdPostingGroup, TempDocumentVATPostingSetup, InvoiceVATGroupsLoaded,
            CreditMemoVATGroupAmounts, CreditMemoAmount, CreditMemoAmountsLoaded),
          'The exact journal invoice VAT group must be found');

        // [GIVEN] Both invoice groups and the credit memo amounts are loaded, with the original invoice amounts.
        Assert.IsTrue(InvoiceVATGroupsLoaded, 'An exact match must also load the operation-scoped invoice groups');
        Assert.IsTrue(CreditMemoAmountsLoaded, 'The operation-scoped credit memo amounts must also be loaded');
        Assert.RecordCount(TempDocumentVATPostingSetup, 2);
        Assert.AreEqual(VATPostingSetup[1]."VAT Prod. Posting Group", InvoiceVATProdPostingGroup, 'The exact match must take priority');
        Assert.AreEqual(
          1160, CustLedgerEntry.GetInvoicePartAmountByVAT(
            CustLedgerEntry."Document Type", GenJournalLine,
            InvoiceVATPostingSetup[1]."VAT Bus. Posting Group", InvoiceVATPostingSetup[1]."VAT Prod. Posting Group"),
          'The first group amount must include its original VAT and base');
        Assert.AreEqual(
          2420, CustLedgerEntry.GetInvoicePartAmountByVAT(
            CustLedgerEntry."Document Type", GenJournalLine,
            InvoiceVATPostingSetup[2]."VAT Bus. Posting Group", InvoiceVATPostingSetup[2]."VAT Prod. Posting Group"),
          'The second group amount must include its original VAT and base');

        // [GIVEN] Invoice VAT entries and credit memo lines are removed to detect any repeated read instead of cache reuse.
        VATEntry.Reset();
        VATEntry.SetRange("Transaction No.", CustLedgerEntry."Transaction No.");
        VATEntry.SetRange("Document No.", CustLedgerEntry."Document No.");
        VATEntry.DeleteAll();
        SalesCrMemoLine.SetRange("Document No.", CreditMemoDocumentNo);
        SalesCrMemoLine.DeleteAll();

        // [WHEN] The next credit memo group has a different but equivalent invoice group.
        Assert.IsTrue(
          CustLedgerEntry.GetInvoiceVATPostingGroupForCreditMemoVATGroup(
            CreditMemoDocumentNo, VATPostingSetup[2]."VAT Bus. Posting Group", VATPostingSetup[2]."VAT Prod. Posting Group",
            InvoiceVATBusPostingGroup, InvoiceVATProdPostingGroup, TempDocumentVATPostingSetup, InvoiceVATGroupsLoaded,
            CreditMemoVATGroupAmounts, CreditMemoAmount, CreditMemoAmountsLoaded),
          'The equivalent journal invoice VAT group must be found in the cache');

        // [THEN] The mapping reuses the cached second group without reloading invoice or credit memo data.
        Assert.AreEqual(
          InvoiceVATPostingSetup[2]."VAT Bus. Posting Group", InvoiceVATBusPostingGroup, 'The cached VAT business group must match');
        Assert.AreEqual(
          InvoiceVATPostingSetup[2]."VAT Prod. Posting Group", InvoiceVATProdPostingGroup, 'The cached VAT product group must match');
        Assert.RecordCount(TempDocumentVATPostingSetup, 2);
    end;

    local procedure CreateCrMemoWithOffsettingVATLines(var VATPostingSetup: array[2] of Record "VAT Posting Setup"; LineAmount: Decimal): Code[20]
    var
        SalesCrMemoLine: Record "Sales Cr.Memo Line";
    begin
        CreateCashBasisVATPostingSetup(VATPostingSetup[1], 16);
        VATPostingSetup[2]."VAT Bus. Posting Group" := VATPostingSetup[1]."VAT Bus. Posting Group";
        CreateCashBasisVATPostingSetup(VATPostingSetup[2], 16);
        VATPostingSetup[2].Validate("Sales VAT Account", VATPostingSetup[1]."Sales VAT Account");
        VATPostingSetup[2].Validate("Sales VAT Unreal. Account", VATPostingSetup[1]."Sales VAT Unreal. Account");
        VATPostingSetup[2].Modify(true);

        SalesCrMemoLine."Document No." :=
          LibraryUtility.GenerateRandomCode(SalesCrMemoLine.FieldNo("Document No."), DATABASE::"Sales Cr.Memo Line");
        SalesCrMemoLine."Line No." := 10000;
        SalesCrMemoLine.Type := SalesCrMemoLine.Type::"G/L Account";
        SalesCrMemoLine."VAT Bus. Posting Group" := VATPostingSetup[1]."VAT Bus. Posting Group";
        SalesCrMemoLine."VAT Prod. Posting Group" := VATPostingSetup[1]."VAT Prod. Posting Group";
        SalesCrMemoLine."Amount Including VAT" := LineAmount;
        SalesCrMemoLine.Insert();
        SalesCrMemoLine."Line No." += 10000;
        SalesCrMemoLine."Amount Including VAT" := -LineAmount;
        SalesCrMemoLine.Insert();
        SalesCrMemoLine."Line No." += 10000;
        SalesCrMemoLine."VAT Prod. Posting Group" := VATPostingSetup[2]."VAT Prod. Posting Group";
        SalesCrMemoLine."Amount Including VAT" := 2 * LineAmount;
        SalesCrMemoLine.Insert();
        exit(SalesCrMemoLine."Document No.");
    end;

    [Test]
    procedure CreditMemoAllocationWithMissingCreditMemoVATSetupRaisesError()
    begin
        // [SCENARIO 648925] Credit memo allocation must fail when a credit memo VAT setup is missing.
        // [GIVEN] Invoice and credit memo lines with equivalent but different Cash Basis VAT groups
        // [GIVEN] The credit memo VAT posting setup has been deleted
        // [WHEN] The credit memo amount is allocated to the invoice VAT group
        // [THEN] A record-not-found error identifies the missing credit memo VAT posting setup
        VerifyMissingVATPostingSetupRaisesError(2, true);
    end;

    [Test]
    procedure InvoiceVATGroupMappingWithMissingInvoiceVATSetupRaisesError()
    begin
        // [SCENARIO 648925] Invoice VAT group mapping must fail when an invoice VAT setup is missing.
        // [GIVEN] Invoice and credit memo lines with equivalent but different Cash Basis VAT groups
        // [GIVEN] The invoice VAT posting setup has been deleted
        // [WHEN] The credit memo VAT group is mapped to an invoice VAT group
        // [THEN] A record-not-found error identifies the missing invoice VAT posting setup
        VerifyMissingVATPostingSetupRaisesError(1, false);
    end;

    local procedure VerifyMissingVATPostingSetupRaisesError(MissingSetupIndex: Integer; CalculateCreditMemoAmount: Boolean)
    var
        VATPostingSetup: array[2] of Record "VAT Posting Setup";
        SalesInvoiceLine: Record "Sales Invoice Line";
        SalesCrMemoLine: Record "Sales Cr.Memo Line";
        CustLedgerEntry: Record "Cust. Ledger Entry";
        InvoiceVATBusPostingGroup: Code[20];
        InvoiceVATProdPostingGroup: Code[20];
    begin
        // [SCENARIO 648925] Missing VAT setup must raise an error instead of silently skipping VAT realization.
        Initialize();

        // [GIVEN] Invoice and credit memo lines with equivalent but different VAT posting groups
        CreateCashBasisVATPostingSetup(VATPostingSetup[1], 16);
        VATPostingSetup[2]."VAT Bus. Posting Group" := VATPostingSetup[1]."VAT Bus. Posting Group";
        CreateCashBasisVATPostingSetup(VATPostingSetup[2], 16);
        VATPostingSetup[2].Validate("Sales VAT Account", VATPostingSetup[1]."Sales VAT Account");
        VATPostingSetup[2].Validate("Sales VAT Unreal. Account", VATPostingSetup[1]."Sales VAT Unreal. Account");
        VATPostingSetup[2].Modify(true);

        SalesInvoiceLine."Document No." :=
          LibraryUtility.GenerateRandomCode(SalesInvoiceLine.FieldNo("Document No."), DATABASE::"Sales Invoice Line");
        SalesInvoiceLine."Line No." := 10000;
        SalesInvoiceLine.Type := SalesInvoiceLine.Type::"G/L Account";
        SalesInvoiceLine."VAT Bus. Posting Group" := VATPostingSetup[1]."VAT Bus. Posting Group";
        SalesInvoiceLine."VAT Prod. Posting Group" := VATPostingSetup[1]."VAT Prod. Posting Group";
        SalesInvoiceLine."Amount Including VAT" := 116;
        SalesInvoiceLine.Insert();
        CustLedgerEntry."Document No." := SalesInvoiceLine."Document No.";

        SalesCrMemoLine."Document No." :=
          LibraryUtility.GenerateRandomCode(SalesCrMemoLine.FieldNo("Document No."), DATABASE::"Sales Cr.Memo Line");
        SalesCrMemoLine."Line No." := 10000;
        SalesCrMemoLine.Type := SalesCrMemoLine.Type::"G/L Account";
        SalesCrMemoLine."VAT Bus. Posting Group" := VATPostingSetup[2]."VAT Bus. Posting Group";
        SalesCrMemoLine."VAT Prod. Posting Group" := VATPostingSetup[2]."VAT Prod. Posting Group";
        SalesCrMemoLine."Amount Including VAT" := 116;
        SalesCrMemoLine.Insert();

        // [GIVEN] The required invoice or credit memo VAT posting setup is missing
        VATPostingSetup[MissingSetupIndex].Delete(true);

        // [WHEN] Calculate the credit memo allocation or map its VAT group to the invoice
        if CalculateCreditMemoAmount then
            asserterror CustLedgerEntry.GetCreditMemoPartAmountByVAT(
                SalesCrMemoLine."Document No.", VATPostingSetup[1]."VAT Bus. Posting Group",
                VATPostingSetup[1]."VAT Prod. Posting Group", 116)
        else
            asserterror CustLedgerEntry.GetInvoiceVATPostingGroupForCreditMemoVATGroup(
                SalesCrMemoLine."Document No.", VATPostingSetup[2]."VAT Bus. Posting Group",
                VATPostingSetup[2]."VAT Prod. Posting Group", InvoiceVATBusPostingGroup, InvoiceVATProdPostingGroup);

        // [THEN] A record-not-found error identifies the missing VAT posting setup
        Assert.ExpectedErrorCannotFind(DATABASE::"VAT Posting Setup", VATPostingSetup[MissingSetupIndex]."VAT Prod. Posting Group");
    end;

    [Test]
    procedure PaymentAfterPartialCrMemoMultiVATRealizesRemainingVAT()
    var
        VATPostingSetup: array[2] of Record "VAT Posting Setup";
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        GenJournalLine: Record "Gen. Journal Line";
        CustLedgerEntry: Record "Cust. Ledger Entry";
        CustomerNo: Code[20];
        ItemNo: array[2] of Code[20];
        InvoiceNo: Code[20];
        UnitPrice: array[2] of Decimal;
        CreditMemoPrice: array[2] of Decimal;
    begin
        // [SCENARIO 625412] Payment for remaining balance after partial multi-VAT credit memo sets both groups "Remaining Unrealized Amount" to zero
        Initialize();

        // [GIVEN] Posted Sales Invoice "SI" with two lines: Item1 (VAT 10%, price 1000), Item2 (VAT 21%, price 2000)
        UnitPrice[1] := 1000;
        UnitPrice[2] := 2000;
        InvoiceNo := CreateMultiVATGroupSalesInvoice(VATPostingSetup, CustomerNo, ItemNo, UnitPrice);

        // [GIVEN] Posted Sales Credit Memo with partial amounts (50 for Group1, 100 for Group2), applied to "SI"
        CreditMemoPrice[1] := 50;
        CreditMemoPrice[2] := 100;
        CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::"Credit Memo", CustomerNo);
        SalesHeader.Validate("Applies-to Doc. Type", SalesHeader."Applies-to Doc. Type"::Invoice);
        SalesHeader.Validate("Applies-to Doc. No.", InvoiceNo);
        SalesHeader.Modify(true);
        LibrarySales.CreateSalesLine(SalesLine, SalesHeader, SalesLine.Type::Item, ItemNo[1], 1);
        SalesLine.Validate("Unit Price", CreditMemoPrice[1]);
        SalesLine.Modify(true);
        LibrarySales.CreateSalesLine(SalesLine, SalesHeader, SalesLine.Type::Item, ItemNo[2], 1);
        SalesLine.Validate("Unit Price", CreditMemoPrice[2]);
        SalesLine.Modify(true);
        LibrarySales.PostSalesDocument(SalesHeader, true, true);

        // [WHEN] Post payment for the remaining invoice balance
        LibraryERM.FindCustomerLedgerEntry(CustLedgerEntry, CustLedgerEntry."Document Type"::Invoice, InvoiceNo);
        CustLedgerEntry.CalcFields("Remaining Amt. (LCY)");
        CreateAndPostPaymentGenJournalLine(
          GenJournalLine, GenJournalLine."Account Type"::Customer, CustomerNo,
          InvoiceNo, -CustLedgerEntry."Remaining Amt. (LCY)", WorkDate());

        // [THEN] Invoice Group1 VAT Entry "Remaining Unrealized Amount" equals 0
        VerifyUnrealizedVATFullyRealized(InvoiceNo, VATPostingSetup[1]."VAT Prod. Posting Group");

        // [THEN] Invoice Group2 VAT Entry "Remaining Unrealized Amount" equals 0
        VerifyUnrealizedVATFullyRealized(InvoiceNo, VATPostingSetup[2]."VAT Prod. Posting Group");
    end;

    [Test]
    procedure StandaloneCrMemoWithoutApplicationPostsUnrealizedVATEntry()
    var
        VATPostingSetup: Record "VAT Posting Setup";
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        VATEntry: Record "VAT Entry";
        CustomerNo: Code[20];
        ItemNo: Code[20];
        CreditMemoNo: Code[20];
        CreditMemoPrice: Decimal;
    begin
        // [SCENARIO 625412] Credit memo posted without application creates VAT Entry with "Remaining Unrealized Amount" equal to "Unrealized Amount"
        Initialize();

        // [GIVEN] Cash Basis VAT Posting Setup with 10%
        CreateCashBasisVATPostingSetup(VATPostingSetup, 10);
        ItemNo := CreateItem(VATPostingSetup."VAT Prod. Posting Group");
        CustomerNo := CreateCustomer('', VATPostingSetup."VAT Bus. Posting Group");

        // [GIVEN] Sales Credit Memo "CM" with one line: price 500, VAT 10%, no application
        CreditMemoPrice := 500;
        CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::"Credit Memo", CustomerNo);
        LibrarySales.CreateSalesLine(SalesLine, SalesHeader, SalesLine.Type::Item, ItemNo, 1);
        SalesLine.Validate("Unit Price", CreditMemoPrice);
        SalesLine.Modify(true);

        // [WHEN] Post "CM"
        CreditMemoNo := LibrarySales.PostSalesDocument(SalesHeader, true, true);

        // [THEN] Credit Memo VAT Entry "Unrealized Amount" equals 500 * 10% = 50
        FindVATEntryByDocumentAndPostingGroup(
          VATEntry, VATEntry.Type::Sale, VATEntry."Document Type"::"Credit Memo",
          CreditMemoNo, VATPostingSetup."VAT Prod. Posting Group");
        Assert.AreNearlyEqual(
          Round(CreditMemoPrice * 10 / 100),
          VATEntry."Unrealized Amount",
          LibraryERM.GetAmountRoundingPrecision(),
          'Credit Memo VAT Entry "Unrealized Amount" must equal 50');

        // [THEN] "Remaining Unrealized Amount" equals "Unrealized Amount" (no realization occurred)
        Assert.AreEqual(
          VATEntry."Unrealized Amount",
          VATEntry."Remaining Unrealized Amount",
          'Credit Memo "Remaining Unrealized Amount" must equal "Unrealized Amount" when no application exists');
    end;

    [Test]
    procedure FullCrMemoMultipleVATGroupsSetsRemainingUnrealizedToZero()
    var
        VATPostingSetup: array[2] of Record "VAT Posting Setup";
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        CustomerNo: Code[20];
        ItemNo: array[2] of Code[20];
        InvoiceNo: Code[20];
        CreditMemoNo: Code[20];
        UnitPrice: array[2] of Decimal;
    begin
        // [SCENARIO 625412] Full credit memo for both VAT groups sets invoice "Remaining Unrealized Amount" to zero with no realization G/L entries
        Initialize();

        // [GIVEN] Posted Sales Invoice "SI" with two lines: Item1 (VAT 10%, price 1000), Item2 (VAT 21%, price 2000)
        UnitPrice[1] := 1000;
        UnitPrice[2] := 2000;
        InvoiceNo := CreateMultiVATGroupSalesInvoice(VATPostingSetup, CustomerNo, ItemNo, UnitPrice);

        // [GIVEN] Sales Credit Memo for both items at full price, applied to "SI"
        CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::"Credit Memo", CustomerNo);
        SalesHeader.Validate("Applies-to Doc. Type", SalesHeader."Applies-to Doc. Type"::Invoice);
        SalesHeader.Validate("Applies-to Doc. No.", InvoiceNo);
        SalesHeader.Modify(true);
        LibrarySales.CreateSalesLine(SalesLine, SalesHeader, SalesLine.Type::Item, ItemNo[1], 1);
        SalesLine.Validate("Unit Price", UnitPrice[1]);
        SalesLine.Modify(true);
        LibrarySales.CreateSalesLine(SalesLine, SalesHeader, SalesLine.Type::Item, ItemNo[2], 1);
        SalesLine.Validate("Unit Price", UnitPrice[2]);
        SalesLine.Modify(true);

        // [WHEN] Post the Sales Credit Memo
        CreditMemoNo := LibrarySales.PostSalesDocument(SalesHeader, true, true);

        // [THEN] Invoice Group1 VAT Entry "Remaining Unrealized Amount" equals 0
        VerifyUnrealizedVATFullyRealized(InvoiceNo, VATPostingSetup[1]."VAT Prod. Posting Group");

        // [THEN] Invoice Group2 VAT Entry "Remaining Unrealized Amount" equals 0
        VerifyUnrealizedVATFullyRealized(InvoiceNo, VATPostingSetup[2]."VAT Prod. Posting Group");

        // [THEN] No G/L entries transfer VAT between unrealized and realized accounts for Group1
        VerifyInvoiceUnrealizedVATGLEntriesDoNotExist(CreditMemoNo, VATPostingSetup[1]);

        // [THEN] No G/L entries transfer VAT between unrealized and realized accounts for Group2
        VerifyInvoiceUnrealizedVATGLEntriesDoNotExist(CreditMemoNo, VATPostingSetup[2]);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure VerifyVATEntryAfterApplicationOfInvoiceWithCrMemo()
    var
        CustLedgerEntry: Record "Cust. Ledger Entry";
        Currency: Record Currency;
        SalesHeader: array[2] of Record "Sales Header";
        SalesLine: array[2] of Record "Sales Line";
        VATPostingSetup: Record "VAT Posting Setup";
        VATPostingSetup2: Record "VAT Posting Setup";
        CustomerNo: Code[20];
        ItemNo: array[2] of Code[20];
        InvoiceNo: Code[20];
        PostingDate: Date;
        RateFactor: array[2] of Decimal;
        RateFactor2: array[2] of Decimal;
        UnitAmount: array[2] of Decimal;
        VATAmount: Decimal;
    begin
        // [SCENARIO 477534] Wrong posted VAT Entries using Unrealized VAT and applying and Invoice against a partial Credit Memo in the Mexican version.
        Initialize();

        // [GIVEN] Create two VAT Posting Setup
        GeneralSetupForRealizedVAT(
          Currency, VATPostingSetup, VATPostingSetup."Unrealized VAT Type"::"Cash Basis", ItemNo[1], PostingDate, RateFactor[1], RateFactor[2]);
        GeneralSetupForRealizedVAT(
          Currency, VATPostingSetup2, VATPostingSetup2."Unrealized VAT Type"::"Cash Basis", ItemNo[2], PostingDate, RateFactor2[1], RateFactor2[2]);

        // [GIVEN] Create customer
        CustomerNo := CreateCustomer(Currency.Code, VATPostingSetup."VAT Bus. Posting Group");

        // [GIVEN] Get two Unit amount for two Items
        UnitAmount[1] := LibraryRandom.RandInt(10);
        UnitAmount[2] := LibraryRandom.RandInt(20);

        // [GIVEN] Create Sales order
        CreateSalesHeader(SalesHeader[1], SalesLine[1]."Document Type"::Order, CustomerNo);

        // [GIVEN] Create first Sales Line of Item1
        LibrarySales.CreateSalesLine(SalesLine[1], SalesHeader[1], SalesLine[1].Type::Item, ItemNo[1], 1);
        SalesLine[1].Validate("Unit Price", UnitAmount[1]);
        SalesLine[1].Modify(true);

        // Create Second Sales Line of Item2
        LibrarySales.CreateSalesLine(SalesLine[1], SalesHeader[1], SalesLine[1].Type::Item, ItemNo[2], 1);
        SalesLine[1].Validate("Unit Price", UnitAmount[2]);
        SalesLine[1].Modify(true);

        // [THEN] Post Sales Order
        InvoiceNo := LibrarySales.PostSalesDocument(SalesHeader[1], true, true);

        // [GIVEN] Create Credit Memo
        CreateSalesHeader(SalesHeader[2], SalesLine[2]."Document Type"::"Credit Memo", CustomerNo);

        // [GIVEN] Create Sales Line for Item1
        LibrarySales.CreateSalesLine(SalesLine[2], SalesHeader[2], SalesLine[2].Type::Item, ItemNo[1], 1);
        SalesLine[2].Validate("Unit Price", UnitAmount[1]);
        SalesLine[2].Modify(true);

        // [GIVEN] Get VAT Amount of Item1
        VATAmount := SalesLine[2].Quantity * SalesLine[2]."Unit Price" * SalesLine[2]."VAT %" / 100;

        // [THEN] Post the Sales Credit Memo
        LibrarySales.PostSalesDocument(SalesHeader[2], true, true);

        // [WHEN] Apply Invoice with Credit Memo
        ApplyAndPostCustomerEntry(CustLedgerEntry."Document Type"::Invoice, InvoiceNo);

        // [VERIFY] Verify VAT Realized Amount for customer.
        VerifyVATEntryForPostApplication(
          VATAmount, VATPostingSetup."VAT Prod. Posting Group", VATPostingSetup2."VAT Prod. Posting Group");
    end;

    local procedure Initialize()
    var
        InventorySetup: Record "Inventory Setup";
    begin
        LibrarySetupStorage.Restore();

        if IsInitialized then
            exit;
        LibraryERMCountryData.CreateVATData();
        LibraryInventory.NoSeriesSetup(InventorySetup);
        LibraryERMCountryData.UpdateGeneralLedgerSetup();
        UpdateGenLedgerSetup('');
        LibrarySetupStorage.Save(DATABASE::"General Ledger Setup");
        IsInitialized := true;
        Commit();
    end;

    local procedure CreateVATPostingSetupWithVAT(var VATPostingSetup: Record "VAT Posting Setup"; UnrealizedVATType: Option; VATCalculationType: Enum "Tax Calculation Type")
    var
        GLAccount: array[4] of Record "G/L Account";
    begin
        LibraryERM.FindVATPostingSetup(VATPostingSetup, VATCalculationType);
        VATPostingSetup.Validate("Unrealized VAT Type", UnrealizedVATType);
        VATPostingSetup.Validate("Sales VAT Account", CreateGLAccount(GLAccount[1], VATPostingSetup."VAT Prod. Posting Group"));
        VATPostingSetup.Validate("Sales VAT Unreal. Account", CreateGLAccount(GLAccount[2], VATPostingSetup."VAT Prod. Posting Group"));
        VATPostingSetup.Validate("Purchase VAT Account", CreateGLAccount(GLAccount[3], VATPostingSetup."VAT Prod. Posting Group"));
        VATPostingSetup.Validate("Purch. VAT Unreal. Account", CreateGLAccount(GLAccount[4], VATPostingSetup."VAT Prod. Posting Group"));
        VATPostingSetup.Modify(true);
    end;

    local procedure CreateCashBasisVATPostingSetup(var VATPostingSetup: Record "VAT Posting Setup"; VATPercent: Decimal)
    var
        VATBusinessPostingGroup: Record "VAT Business Posting Group";
        VATProductPostingGroup: Record "VAT Product Posting Group";
        GLAccount: array[4] of Record "G/L Account";
    begin
        if VATPostingSetup."VAT Bus. Posting Group" <> '' then
            VATBusinessPostingGroup.Get(VATPostingSetup."VAT Bus. Posting Group")
        else
            LibraryERM.CreateVATBusinessPostingGroup(VATBusinessPostingGroup);
        LibraryERM.CreateVATProductPostingGroup(VATProductPostingGroup);
        LibraryERM.CreateVATPostingSetup(VATPostingSetup, VATBusinessPostingGroup.Code, VATProductPostingGroup.Code);
        VATPostingSetup.Validate("VAT Calculation Type", VATPostingSetup."VAT Calculation Type"::"Normal VAT");
        VATPostingSetup.Validate("VAT Identifier", VATProductPostingGroup.Code);
        VATPostingSetup.Validate("VAT %", VATPercent);
        VATPostingSetup.Validate("Unrealized VAT Type", VATPostingSetup."Unrealized VAT Type"::"Cash Basis");
        VATPostingSetup.Validate("Sales VAT Account", CreateGLAccount(GLAccount[1], VATProductPostingGroup.Code));
        VATPostingSetup.Validate("Sales VAT Unreal. Account", CreateGLAccount(GLAccount[2], VATProductPostingGroup.Code));
        VATPostingSetup.Validate("Purchase VAT Account", CreateGLAccount(GLAccount[3], VATProductPostingGroup.Code));
        VATPostingSetup.Validate("Purch. VAT Unreal. Account", CreateGLAccount(GLAccount[4], VATProductPostingGroup.Code));
        VATPostingSetup.Modify(true);
    end;

    local procedure CreateMultiVATGroupSalesInvoice(var VATPostingSetup: array[2] of Record "VAT Posting Setup"; var CustomerNo: Code[20]; var ItemNo: array[2] of Code[20]; UnitPrice: array[2] of Decimal): Code[20]
    var
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
    begin
        CreateCashBasisVATPostingSetup(VATPostingSetup[1], 10);
        VATPostingSetup[2]."VAT Bus. Posting Group" := VATPostingSetup[1]."VAT Bus. Posting Group";
        CreateCashBasisVATPostingSetup(VATPostingSetup[2], 21);
        ItemNo[1] := CreateItem(VATPostingSetup[1]."VAT Prod. Posting Group");
        ItemNo[2] := CreateItem(VATPostingSetup[2]."VAT Prod. Posting Group");
        CustomerNo := CreateCustomer('', VATPostingSetup[1]."VAT Bus. Posting Group");
        CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::Order, CustomerNo);
        LibrarySales.CreateSalesLine(SalesLine, SalesHeader, SalesLine.Type::Item, ItemNo[1], 1);
        SalesLine.Validate("Unit Price", UnitPrice[1]);
        SalesLine.Modify(true);
        LibrarySales.CreateSalesLine(SalesLine, SalesHeader, SalesLine.Type::Item, ItemNo[2], 1);
        SalesLine.Validate("Unit Price", UnitPrice[2]);
        SalesLine.Modify(true);
        exit(LibrarySales.PostSalesDocument(SalesHeader, true, true));
    end;

    local procedure VerifySalesCrMemoRealizesGeneralJournalInvoiceVAT(SettledFraction: Decimal)
    var
        VATPostingSetup: Record "VAT Posting Setup";
        GenJournalBatch: Record "Gen. Journal Batch";
        GenJournalLine: Record "Gen. Journal Line";
        GLAccount: Record "G/L Account";
        SalesLine: Record "Sales Line";
        SalesInvoiceLine: Record "Sales Invoice Line";
        InvoiceCustLedgerEntry: Record "Cust. Ledger Entry";
        CreditMemoCustLedgerEntry: Record "Cust. Ledger Entry";
        VATEntry: Record "VAT Entry";
        GLEntry: Record "G/L Entry";
        CustomerNo: Code[20];
        InvoiceNo: Code[20];
        CreditMemoNo: Code[20];
        LastVATEntryNo: BigInteger;
        LastGLEntryNo: BigInteger;
    begin
        Initialize();

        // [GIVEN] A journal invoice for 1000 plus 16% Cash Basis VAT, with no posted sales invoice lines.
        CreateCashBasisVATPostingSetup(VATPostingSetup, 16);
        CustomerNo := CreateCustomer('', VATPostingSetup."VAT Bus. Posting Group");
        CreateGenJournalBatch(GenJournalBatch, GenJournalBatch."Template Type"::General);
        LibraryERM.CreateGeneralJnlLine(
          GenJournalLine, GenJournalBatch."Journal Template Name", GenJournalBatch.Name,
          GenJournalLine."Document Type"::Invoice, GenJournalLine."Account Type"::Customer, CustomerNo, 1160);
        GenJournalLine.Validate("Bal. Account Type", GenJournalLine."Bal. Account Type"::"G/L Account");
        GenJournalLine.Validate("Bal. Account No.", CreateGLAccount(GLAccount, VATPostingSetup."VAT Prod. Posting Group"));
        GenJournalLine.Validate("Bal. Gen. Posting Type", GenJournalLine."Bal. Gen. Posting Type"::Sale);
        GenJournalLine.Validate("Bal. VAT Bus. Posting Group", VATPostingSetup."VAT Bus. Posting Group");
        GenJournalLine.Validate("Bal. VAT Prod. Posting Group", VATPostingSetup."VAT Prod. Posting Group");
        GenJournalLine.Modify(true);
        InvoiceNo := GenJournalLine."Document No.";
        LibraryERM.PostGeneralJnlLine(GenJournalLine);
        SalesInvoiceLine.SetRange("Document No.", InvoiceNo);
        Assert.IsTrue(SalesInvoiceLine.IsEmpty(), 'The journal invoice must not have posted sales invoice lines');
        FindVATEntryByDocumentAndPostingGroup(
          VATEntry, VATEntry.Type::Sale, VATEntry."Document Type"::Invoice, InvoiceNo, VATPostingSetup."VAT Prod. Posting Group");
        Assert.AreEqual(-160, VATEntry."Remaining Unrealized Amount", 'The journal invoice must start with unrealized VAT');
        Assert.AreEqual(-1000, VATEntry."Remaining Unrealized Base", 'The journal invoice must start with unrealized base');

        // [GIVEN] A standalone sales credit memo with the same VAT groups.
        CreditMemoNo := CreateAndPostSalesDocument(
          SalesLine, CustomerNo, SalesLine."Document Type"::"Credit Memo", SalesLine.Type::Item,
          CreateItem(VATPostingSetup."VAT Prod. Posting Group"), 1, 1000 * SettledFraction);
        LibraryERM.FindCustomerLedgerEntry(CreditMemoCustLedgerEntry, CreditMemoCustLedgerEntry."Document Type"::"Credit Memo", CreditMemoNo);
        CreditMemoCustLedgerEntry.CalcFields("Remaining Amount");
        LibraryERM.SetApplyCustomerEntry(CreditMemoCustLedgerEntry, CreditMemoCustLedgerEntry."Remaining Amount");
        LibraryERM.FindCustomerLedgerEntry(InvoiceCustLedgerEntry, InvoiceCustLedgerEntry."Document Type"::Invoice, InvoiceNo);
        LibraryERM.SetAppliestoIdCustomer(InvoiceCustLedgerEntry);
        VATEntry.Reset();
        VATEntry.FindLast();
        LastVATEntryNo := VATEntry."Entry No.";
        GLEntry.FindLast();
        LastGLEntryNo := GLEntry."Entry No.";

        // [WHEN] The sales credit memo is applied to the journal invoice.
        LibraryERM.PostCustLedgerApplication(CreditMemoCustLedgerEntry);

        // [THEN] Both documents' remaining unrealized VAT and base reflect the application.
        VATEntry.Reset();
        FindVATEntryByDocumentAndPostingGroup(
          VATEntry, VATEntry.Type::Sale, VATEntry."Document Type"::Invoice, InvoiceNo, VATPostingSetup."VAT Prod. Posting Group");
        Assert.AreEqual(-160 * (1 - SettledFraction), VATEntry."Remaining Unrealized Amount", 'Invoice VAT must be realized proportionally');
        Assert.AreEqual(-1000 * (1 - SettledFraction), VATEntry."Remaining Unrealized Base", 'Invoice base must be realized proportionally');
        VATEntry.Reset();
        FindVATEntryByDocumentAndPostingGroup(
          VATEntry, VATEntry.Type::Sale, VATEntry."Document Type"::"Credit Memo", CreditMemoNo, VATPostingSetup."VAT Prod. Posting Group");
        Assert.AreEqual(0, VATEntry."Remaining Unrealized Amount", 'The applied credit memo must have no remaining unrealized VAT');
        Assert.AreEqual(0, VATEntry."Remaining Unrealized Base", 'The applied credit memo must have no remaining unrealized base');

        // [THEN] Two equal and opposite VAT realizations are posted without VAT G/L transfers.
        VATEntry.Reset();
        VATEntry.SetFilter("Entry No.", '>%1', LastVATEntryNo);
        Assert.RecordCount(VATEntry, 2);
        VATEntry.FindSet();
        repeat
            Assert.AreEqual(160 * SettledFraction, Abs(VATEntry.Amount), 'Each realization must use the applied VAT amount');
            Assert.AreEqual(1000 * SettledFraction, Abs(VATEntry.Base), 'Each realization must use the applied VAT base');
        until VATEntry.Next() = 0;
        VATEntry.CalcSums(Amount, Base);
        Assert.AreEqual(0, VATEntry.Amount, 'The VAT realization amounts must offset');
        Assert.AreEqual(0, VATEntry.Base, 'The VAT realization bases must offset');
        GLEntry.SetFilter("Entry No.", '>%1', LastGLEntryNo);
        GLEntry.SetRange("G/L Account No.", VATPostingSetup."Sales VAT Account");
        Assert.IsTrue(GLEntry.IsEmpty(), 'The sales credit memo application must not transfer realized VAT to G/L');
        GLEntry.SetRange("G/L Account No.", VATPostingSetup."Sales VAT Unreal. Account");
        Assert.IsTrue(GLEntry.IsEmpty(), 'The sales credit memo application must not transfer unrealized VAT to G/L');
    end;

    local procedure VerifyApplyingInvoiceToGeneralJournalCrMemoVAT(SettledFraction: Decimal)
    var
        VATPostingSetup: array[2] of Record "VAT Posting Setup";
        GenJournalBatch: Record "Gen. Journal Batch";
        GenJournalLine: Record "Gen. Journal Line";
        InvoiceCustLedgerEntry: Record "Cust. Ledger Entry";
        CreditMemoCustLedgerEntry: Record "Cust. Ledger Entry";
        VATEntry: Record "VAT Entry";
        SalesCrMemoLine: Record "Sales Cr.Memo Line";
        GLEntry: Record "G/L Entry";
        CustomerNo: Code[20];
        ItemNo: array[2] of Code[20];
        UnitPrice: array[2] of Decimal;
        InvoiceNo: Code[20];
        InvoiceVATAmount: Decimal;
        GroupIndex: Integer;
        InvoiceVATEntryNo: BigInteger;
        LastVATEntryNo: BigInteger;
        LastGLEntryNo: BigInteger;
    begin
        Initialize();

        // [GIVEN] An LCY invoice with 1000 at 10% and 2000 at 21% Cash Basis VAT.
        UnitPrice[1] := 1000;
        UnitPrice[2] := 2000;
        InvoiceNo := CreateMultiVATGroupSalesInvoice(VATPostingSetup, CustomerNo, ItemNo, UnitPrice);
        LibraryERM.FindCustomerLedgerEntry(InvoiceCustLedgerEntry, InvoiceCustLedgerEntry."Document Type"::Invoice, InvoiceNo);
        InvoiceCustLedgerEntry.TestField("Currency Code", '');
        InvoiceCustLedgerEntry.CalcFields("Amount (LCY)", "Remaining Amount");

        // [GIVEN] A posted journal credit memo for a fraction of the invoice, without sales credit memo lines.
        CreateGenJournalBatch(GenJournalBatch, GenJournalBatch."Template Type"::General);
        LibraryERM.CreateGeneralJnlLine(
          GenJournalLine, GenJournalBatch."Journal Template Name", GenJournalBatch.Name,
          GenJournalLine."Document Type"::"Credit Memo", GenJournalLine."Account Type"::Customer,
          CustomerNo, -InvoiceCustLedgerEntry."Amount (LCY)" * SettledFraction);
        GenJournalLine.Validate("Bal. Account Type", GenJournalLine."Bal. Account Type"::"G/L Account");
        GenJournalLine.Validate("Bal. Account No.", LibraryERM.CreateGLAccountNo());
        GenJournalLine.Modify(true);
        LibraryERM.PostGeneralJnlLine(GenJournalLine);
        SalesCrMemoLine.SetRange("Document No.", GenJournalLine."Document No.");
        Assert.IsTrue(SalesCrMemoLine.IsEmpty(), 'The journal credit memo must not have posted sales credit memo lines');
        LibraryERM.FindCustomerLedgerEntry(
          CreditMemoCustLedgerEntry, CreditMemoCustLedgerEntry."Document Type"::"Credit Memo", GenJournalLine."Document No.");

        // [WHEN] The invoice is selected as the applying entry against the journal credit memo.
        LibraryERM.SetApplyCustomerEntry(InvoiceCustLedgerEntry, InvoiceCustLedgerEntry."Remaining Amount");
        LibraryERM.SetAppliestoIdCustomer(CreditMemoCustLedgerEntry);
        VATEntry.FindLast();
        LastVATEntryNo := VATEntry."Entry No.";
        GLEntry.FindLast();
        LastGLEntryNo := GLEntry."Entry No.";
        LibraryERM.PostCustLedgerApplication(InvoiceCustLedgerEntry);

        // [THEN] Each invoice group realizes exactly the applied fraction, including the VAT G/L transfers.
        for GroupIndex := 1 to ArrayLen(VATPostingSetup) do begin
            InvoiceVATAmount := -Round(UnitPrice[GroupIndex] * VATPostingSetup[GroupIndex]."VAT %" / 100);
            VATEntry.Reset();
            FindVATEntryByDocumentAndPostingGroup(
              VATEntry, VATEntry.Type::Sale, VATEntry."Document Type"::Invoice,
              InvoiceNo, VATPostingSetup[GroupIndex]."VAT Prod. Posting Group");
            InvoiceVATEntryNo := VATEntry."Entry No.";
            Assert.AreEqual(
              InvoiceVATAmount * (1 - SettledFraction), VATEntry."Remaining Unrealized Amount",
              'Each invoice VAT group must retain only its unapplied share');
            Assert.AreEqual(
              -UnitPrice[GroupIndex] * (1 - SettledFraction), VATEntry."Remaining Unrealized Base",
              'Each invoice base must retain only its unapplied share');
            VATEntry.Reset();
            VATEntry.SetFilter("Entry No.", '>%1', LastVATEntryNo);
            VATEntry.SetRange("Unrealized VAT Entry No.", InvoiceVATEntryNo);
            Assert.RecordCount(VATEntry, 1);
            VATEntry.FindFirst();
            Assert.AreEqual(InvoiceVATAmount * SettledFraction, VATEntry.Amount, 'Realized VAT must equal the applied share');
            Assert.AreEqual(-UnitPrice[GroupIndex] * SettledFraction, VATEntry.Base, 'Realized base must equal the applied share');
            GLEntry.SetFilter("Entry No.", '>%1', LastGLEntryNo);
            GLEntry.SetRange("G/L Account No.", VATPostingSetup[GroupIndex]."Sales VAT Account");
            Assert.RecordCount(GLEntry, 1);
            GLEntry.CalcSums(Amount);
            Assert.AreEqual(InvoiceVATAmount * SettledFraction, GLEntry.Amount, 'Realized VAT G/L must equal the applied share');
            GLEntry.SetRange("G/L Account No.", VATPostingSetup[GroupIndex]."Sales VAT Unreal. Account");
            Assert.RecordCount(GLEntry, 1);
            GLEntry.CalcSums(Amount);
            Assert.AreEqual(-InvoiceVATAmount * SettledFraction, GLEntry.Amount, 'Unrealized VAT G/L must offset the realized amount');
        end;
        VATEntry.Reset();
        VATEntry.SetFilter("Entry No.", '>%1', LastVATEntryNo);
        Assert.RecordCount(VATEntry, 2);
    end;

    local procedure VerifyGeneralJournalCrMemoRealizesInvoiceVAT(SettledFraction: Decimal)
    var
        VATPostingSetup: array[2] of Record "VAT Posting Setup";
        UnrelatedVATPostingSetup: Record "VAT Posting Setup";
        VATEntry: Record "VAT Entry";
        GLEntry: Record "G/L Entry";
        SalesCrMemoLine: Record "Sales Cr.Memo Line";
        SalesLine: Record "Sales Line";
        GenJournalLine: Record "Gen. Journal Line";
        GenJournalBalanceLine: Record "Gen. Journal Line";
        GenJournalTemplate: Record "Gen. Journal Template";
        BankAccount: Record "Bank Account";
        CustLedgerEntry: Record "Cust. Ledger Entry";
        CustomerNo: Code[20];
        ItemNo: array[2] of Code[20];
        InvoiceNo: Code[20];
        UnrelatedCreditMemoNo: Code[20];
        UnitPrice: array[2] of Decimal;
        InvoiceVATAmount: Decimal;
        GroupIndex: Integer;
    begin
        // [GIVEN] A posted invoice with two different Cash Basis VAT groups.
        UnitPrice[1] := 1000;
        UnitPrice[2] := 2000;
        InvoiceNo := CreateMultiVATGroupSalesInvoice(VATPostingSetup, CustomerNo, ItemNo, UnitPrice);
        LibraryERM.FindCustomerLedgerEntry(CustLedgerEntry, CustLedgerEntry."Document Type"::Invoice, InvoiceNo);
        CustLedgerEntry.CalcFields("Amount (LCY)");

        // [GIVEN] An unrelated posted sales credit memo with separate VAT groups and accounts.
        CreateCashBasisVATPostingSetup(UnrelatedVATPostingSetup, 16);
        UnrelatedCreditMemoNo := CreateAndPostSalesDocument(
          SalesLine, CreateCustomer('', UnrelatedVATPostingSetup."VAT Bus. Posting Group"),
          SalesLine."Document Type"::"Credit Memo", SalesLine.Type::Item,
          CreateItem(UnrelatedVATPostingSetup."VAT Prod. Posting Group"), 1, 1000);

        // [GIVEN] A recurring journal credit memo reuses the unrelated sales credit memo number.
        LibraryERM.CreateBankAccount(BankAccount);
        CreatePaymentGenJournal(
          GenJournalLine, GenJournalLine."Account Type"::Customer, CustomerNo, BankAccount."No.",
          GenJournalLine."Bank Payment Type"::" ", -CustLedgerEntry."Amount (LCY)" * SettledFraction,
          GenJournalTemplate.Type::General, GenJournalLine."Document Type"::"Credit Memo");
        GenJournalTemplate.Get(GenJournalLine."Journal Template Name");
        GenJournalTemplate.Validate(Recurring, true);
        GenJournalTemplate.Modify(true);
        GenJournalLine.Validate("Bal. Account No.", '');
        GenJournalLine.Validate("Document No.", UnrelatedCreditMemoNo);
        GenJournalLine.Validate("Recurring Method", GenJournalLine."Recurring Method"::"F  Fixed");
        Evaluate(GenJournalLine."Recurring Frequency", '<1M>');
        GenJournalLine.Validate("Applies-to Doc. Type", GenJournalLine."Applies-to Doc. Type"::Invoice);
        GenJournalLine.Validate("Applies-to Doc. No.", InvoiceNo);
        GenJournalLine.Modify(true);

        LibraryERM.CreateGeneralJnlLine(
          GenJournalBalanceLine, GenJournalLine."Journal Template Name", GenJournalLine."Journal Batch Name",
          GenJournalBalanceLine."Document Type"::"Credit Memo", GenJournalBalanceLine."Account Type"::"Bank Account",
          BankAccount."No.", CustLedgerEntry."Amount (LCY)" * SettledFraction);
        GenJournalBalanceLine.Validate("Document No.", UnrelatedCreditMemoNo);
        GenJournalBalanceLine.Validate("Recurring Method", GenJournalBalanceLine."Recurring Method"::"F  Fixed");
        Evaluate(GenJournalBalanceLine."Recurring Frequency", '<1M>');
        GenJournalBalanceLine.Modify(true);

        // [WHEN] The recurring journal credit memo is posted and applied to the invoice.
        LibraryERM.PostGeneralJnlLine(GenJournalLine);

        // [THEN] The journal credit memo uses the same number but has no posted sales lines for its customer.
        CustLedgerEntry.Reset();
        CustLedgerEntry.SetRange("Document Type", CustLedgerEntry."Document Type"::"Credit Memo");
        CustLedgerEntry.SetRange("Document No.", UnrelatedCreditMemoNo);
        CustLedgerEntry.SetRange("Customer No.", CustomerNo);
        Assert.RecordCount(CustLedgerEntry, 1);
        SalesCrMemoLine.SetRange("Document No.", GenJournalLine."Document No.");
        Assert.IsFalse(SalesCrMemoLine.IsEmpty(), 'Unrelated posted sales credit memo lines must exist with the journal document number');
        SalesCrMemoLine.SetRange("Bill-to Customer No.", CustomerNo);
        Assert.IsTrue(SalesCrMemoLine.IsEmpty(), 'General journal credit memo must not create posted sales credit memo lines');

        for GroupIndex := 1 to ArrayLen(VATPostingSetup) do begin
            InvoiceVATAmount := -Round(UnitPrice[GroupIndex] * VATPostingSetup[GroupIndex]."VAT %" / 100);

            // [THEN] Each invoice VAT group retains only its unapplied unrealized amount and base.
            VATEntry.Reset();
            FindVATEntryByDocumentAndPostingGroup(
              VATEntry, VATEntry.Type::Sale, VATEntry."Document Type"::Invoice,
              InvoiceNo, VATPostingSetup[GroupIndex]."VAT Prod. Posting Group");
            Assert.AreEqual(
              InvoiceVATAmount * (1 - SettledFraction), VATEntry."Remaining Unrealized Amount",
              'Invoice remaining unrealized VAT amount must reflect the journal credit memo');
            Assert.AreEqual(
              -UnitPrice[GroupIndex] * (1 - SettledFraction), VATEntry."Remaining Unrealized Base",
              'Invoice remaining unrealized VAT base must reflect the journal credit memo');

            // [THEN] Exactly one realization entry per group is posted with the applied amount and base.
            VATEntry.Reset();
            VATEntry.SetRange("Document Type", VATEntry."Document Type"::"Credit Memo");
            VATEntry.SetRange("Document No.", GenJournalLine."Document No.");
            VATEntry.SetRange("Unrealized VAT Entry No.", VATEntry."Entry No.");
            VATEntry.SetRange("VAT Prod. Posting Group", VATPostingSetup[GroupIndex]."VAT Prod. Posting Group");
            Assert.RecordCount(VATEntry, 1);
            VATEntry.FindFirst();
            Assert.AreEqual(InvoiceVATAmount * SettledFraction, VATEntry.Amount, 'Realized VAT amount must equal the applied share');
            Assert.AreEqual(-UnitPrice[GroupIndex] * SettledFraction, VATEntry.Base, 'Realized VAT base must equal the applied share');

            // [THEN] G/L entries transfer the applied VAT from the unrealized to the realized account.
            GLEntry.SetRange("Document Type", GLEntry."Document Type"::"Credit Memo");
            GLEntry.SetRange("Document No.", GenJournalLine."Document No.");
            GLEntry.SetRange("G/L Account No.", VATPostingSetup[GroupIndex]."Sales VAT Account");
            Assert.RecordCount(GLEntry, 1);
            GLEntry.CalcSums(Amount);
            Assert.AreEqual(InvoiceVATAmount * SettledFraction, GLEntry.Amount, 'Realized VAT G/L amount must equal the applied share');
            GLEntry.SetRange("G/L Account No.", VATPostingSetup[GroupIndex]."Sales VAT Unreal. Account");
            Assert.RecordCount(GLEntry, 1);
            GLEntry.CalcSums(Amount);
            Assert.AreEqual(-InvoiceVATAmount * SettledFraction, GLEntry.Amount, 'Unrealized VAT G/L amount must offset the realized amount');
        end;
    end;

    local procedure CreateAndPostPaymentGenJournalLine(var GenJournalLine: Record "Gen. Journal Line"; AccountType: Enum "Gen. Journal Account Type"; AccountNo: Code[20]; ApplyToDocID: Code[20]; Amount: Decimal; PostingDate: Date)
    begin
        CreatePaymentGenJournalLineWithAppln(GenJournalLine, AccountType, AccountNo, ApplyToDocID, Amount, PostingDate);
        LibraryERM.PostGeneralJnlLine(GenJournalLine);
    end;

    local procedure CreatePaymentGenJournalLineWithAppln(var GenJournalLine: Record "Gen. Journal Line"; AccountType: Enum "Gen. Journal Account Type"; AccountNo: Code[20]; ApplyToDocID: Code[20]; Amount: Decimal; PostingDate: Date)
    var
        GenJournalTemplate: Record "Gen. Journal Template";
        BankAccount: Record "Bank Account";
    begin
        LibraryERM.CreateBankAccount(BankAccount);
        CreatePaymentGenJournal(
          GenJournalLine, AccountType, AccountNo, BankAccount."No.", GenJournalLine."Bank Payment Type"::" ",
          Amount, GenJournalTemplate.Type::Payments, GenJournalLine."Document Type"::Payment);
        GenJournalLine.Validate("Posting Date", PostingDate);
        GenJournalLine.Validate("Applies-to Doc. Type", GenJournalLine."Applies-to Doc. Type"::Invoice);
        GenJournalLine.Validate("Applies-to Doc. No.", ApplyToDocID);
        GenJournalLine.Modify(true);
    end;

    local procedure CreateAndPostPaymentGenJournalLineWithCurrency(var GenJournalLine: Record "Gen. Journal Line"; AccountType: Enum "Gen. Journal Account Type"; AccountNo: Code[20]; ApplyToDocID: Code[20]; Amount: Decimal; PostingDate: Date; CurrencyCode: Code[10]; CurrencyFactor: Decimal)
    begin
        CreatePaymentGenJournalLineWithAppln(GenJournalLine, AccountType, AccountNo, ApplyToDocID, Amount, PostingDate);
        GenJournalLine.Validate("Currency Code", CurrencyCode);
        GenJournalLine.Validate("Currency Factor", CurrencyFactor);
        GenJournalLine.Modify(true);
        LibraryERM.PostGeneralJnlLine(GenJournalLine);
    end;

    local procedure CreateAndPostPurchaseDocument(var PurchaseLine: Record "Purchase Line"; DocumentType: Enum "Purchase Document Type"; BuyfromVendorNo: Code[20]; No: Code[20]; Type: Enum "Purchase Line Type"; Quantity: Decimal; DirectUnitCost: Decimal): Code[20]
    var
        PurchaseHeader: Record "Purchase Header";
    begin
        LibraryPurchase.CreatePurchHeader(PurchaseHeader, DocumentType, BuyfromVendorNo);
        PurchaseHeader.Validate("Vendor Cr. Memo No.", PurchaseHeader."No.");
        PurchaseHeader.Modify(true);
        LibraryPurchase.CreatePurchaseLine(PurchaseLine, PurchaseHeader, Type, No, Quantity);
        PurchaseLine.Validate("Direct Unit Cost", DirectUnitCost);
        PurchaseLine.Modify(true);
        exit(LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, true));
    end;

    local procedure CreateAndPostSalesDocument(var SalesLine: Record "Sales Line"; CustomerNo: Code[20]; DocumentType: Enum "Sales Document Type"; Type: Enum "Sales Line Type"; No: Code[20]; Quantity: Decimal; UnitPrice: Decimal): Code[20]
    var
        SalesHeader: Record "Sales Header";
    begin
        CreateSalesHeader(SalesHeader, DocumentType, CustomerNo);
        LibrarySales.CreateSalesLine(SalesLine, SalesHeader, Type, No, Quantity);
        SalesLine.Validate("Unit Price", UnitPrice);
        SalesLine.Modify(true);
        exit(LibrarySales.PostSalesDocument(SalesHeader, true, true));
    end;

    local procedure CreateSalesHeader(var SalesHeader: Record "Sales Header"; DocumentType: Enum "Sales Document Type"; CustomerNo: Code[20])
    begin
        LibrarySales.CreateSalesHeader(SalesHeader, DocumentType, CustomerNo);
        SalesHeader.Validate("Payment Method Code", CreatePaymentMethodForSAT());
        SalesHeader.Modify(true);
    end;

    local procedure CreatePaymentMethodForSAT(): Code[10]
    var
        PaymentMethod: Record "Payment Method";
        SATPaymentMethod: Record "SAT Payment Method";
    begin
        LibraryERM.CreatePaymentMethod(PaymentMethod);
        PaymentMethod."SAT Method of Payment" := PaymentMethod.Code;
        PaymentMethod.Modify();
        SATPaymentMethod.Code := PaymentMethod."SAT Method of Payment";
        SATPaymentMethod.Insert();
        exit(PaymentMethod.Code);
    end;

    local procedure CreateCurrencyExchangeRate(CurrencyCode: Code[10]; StartingDate: Date; MultiplicationFactor: Decimal)
    var
        CurrencyExchangeRate: Record "Currency Exchange Rate";
    begin
        LibraryERM.CreateExchRate(CurrencyExchangeRate, CurrencyCode, StartingDate);
        CurrencyExchangeRate.Validate("Exchange Rate Amount", 10 + LibraryRandom.RandDec(100, 2));  // Validate any random Exchange Rate Amount greater than 10.
        CurrencyExchangeRate.Validate("Relational Exch. Rate Amount", CurrencyExchangeRate."Exchange Rate Amount" * MultiplicationFactor);
        CurrencyExchangeRate.Validate("Adjustment Exch. Rate Amount", CurrencyExchangeRate."Exchange Rate Amount");
        CurrencyExchangeRate.Validate("Relational Adjmt Exch Rate Amt", CurrencyExchangeRate."Relational Exch. Rate Amount");
        CurrencyExchangeRate.Modify(true);
    end;

    local procedure CreateCurrencyWithDifferentExchangeRate(var Currency: Record Currency; PostingDate: Date; RateFactor: Decimal; RateFactor2: Decimal)
    begin
        Currency.Get(LibraryERM.CreateCurrencyWithGLAccountSetup());
        Currency.Validate("Realized Gains Acc.", LibraryERM.CreateGLAccountNo());
        Currency.Validate("Unrealized Losses Acc.", LibraryERM.CreateGLAccountNo());
        Currency.Modify(true);
        CreateCurrencyExchangeRate(Currency.Code, WorkDate(), RateFactor);
        CreateCurrencyExchangeRate(Currency.Code, PostingDate, RateFactor2);
    end;

    local procedure CreateCustomer(CurrencyCode: Code[10]; VATBusPostingGroup: Code[20]): Code[20]
    var
        Customer: Record Customer;
    begin
        LibrarySales.CreateCustomer(Customer);
        Customer.Validate("Currency Code", CurrencyCode);
        Customer.Validate("VAT Bus. Posting Group", VATBusPostingGroup);
        Customer.Validate("Payment Method Code", CreatePaymentMethodForSAT());
        Customer.Modify(true);
        exit(Customer."No.");
    end;

    local procedure CreateVendor(CurrencyCode: Code[10]; VATBusPostingGroup: Code[20]): Code[20]
    var
        Vendor: Record Vendor;
    begin
        LibraryPurchase.CreateVendor(Vendor);
        Vendor.Validate("Currency Code", CurrencyCode);
        Vendor.Validate("VAT Bus. Posting Group", VATBusPostingGroup);
        Vendor.Modify(true);
        exit(Vendor."No.");
    end;

    local procedure CreateItem(VATProdPostingGroup: Code[20]): Code[20]
    var
        Item: Record Item;
    begin
        LibraryInventory.CreateItem(Item);
        Item.Validate("VAT Prod. Posting Group", VATProdPostingGroup);
        Item.Modify(true);
        exit(Item."No.");
    end;

    local procedure CreateGLAccount(var GLAccount: Record "G/L Account"; VATProdPostingGroup: Code[20]): Code[20]
    var
        GeneralPostingSetup: Record "General Posting Setup";
    begin
        LibraryERM.CreateGLAccount(GLAccount);
        LibraryERM.FindGeneralPostingSetup(GeneralPostingSetup);
        GLAccount.Validate("Gen. Bus. Posting Group", GeneralPostingSetup."Gen. Bus. Posting Group");
        GLAccount.Validate("Gen. Prod. Posting Group", GeneralPostingSetup."Gen. Prod. Posting Group");
        GLAccount.Validate("VAT Prod. Posting Group", VATProdPostingGroup);
        GLAccount.Modify(true);
        exit(GLAccount."No.");
    end;

    local procedure CreateGenJournalBatch(var GenJournalBatch: Record "Gen. Journal Batch"; Type: Enum "Gen. Journal Template Type")
    var
        GenJournalTemplate: Record "Gen. Journal Template";
    begin
        LibraryERM.CreateGenJournalTemplate(GenJournalTemplate);
        GenJournalTemplate.Validate(Type, Type);
        GenJournalTemplate.Modify(true);
        LibraryERM.CreateGenJournalBatch(GenJournalBatch, GenJournalTemplate.Name);
    end;

    local procedure CreatePaymentGenJournal(var GenJournalLine: Record "Gen. Journal Line"; AccountType: Enum "Gen. Journal Account Type"; AccountNo: Code[20]; BalAccountNo: Code[20]; BankPaymentType: Enum "Bank Payment Type"; Amount: Decimal; Type: Enum "Gen. Journal Template Type"; DocumentType: Enum "Gen. Journal Document Type")
    var
        GenJournalBatch: Record "Gen. Journal Batch";
    begin
        CreateGenJournalBatch(GenJournalBatch, Type);
        LibraryERM.CreateGeneralJnlLine(
          GenJournalLine, GenJournalBatch."Journal Template Name", GenJournalBatch.Name, DocumentType,
          AccountType, AccountNo, Amount);  // Using Random value for Deposit Amount.
        GenJournalLine.Validate("Bal. Account Type", GenJournalLine."Bal. Account Type"::"Bank Account");
        GenJournalLine.Validate("Bal. Account No.", BalAccountNo);
        GenJournalLine.Validate("Bank Payment Type", BankPaymentType);
        GenJournalLine.Modify(true);
    end;

    local procedure GeneralSetupForRealizedVAT(var Currency: Record Currency; var VATPostingSetup: Record "VAT Posting Setup"; UnrealizedVATType: Option; var ItemNo: Code[20]; var PostingDate: Date; var RateFactor: Decimal; var RateFactor2: Decimal)
    begin
        PostingDate := CalcDate('<' + Format(LibraryRandom.RandIntInRange(2, 6)) + 'M>', WorkDate());
        RateFactor := LibraryRandom.RandDec(3, 2); // Using Random Range value for Currency Exch. Rate factor.
        RateFactor2 := RateFactor + LibraryRandom.RandDec(3, 2);
        CreateCurrencyWithDifferentExchangeRate(Currency, PostingDate, RateFactor, RateFactor2);
        CreateVATPostingSetupWithVAT(
          VATPostingSetup, UnrealizedVATType, VATPostingSetup."VAT Calculation Type"::"Normal VAT");
        ItemNo := CreateItem(VATPostingSetup."VAT Prod. Posting Group");
    end;

    local procedure UpdateGenLedgerSetup(CurrencyCode: Code[10])
    var
        GeneralLedgerSetup: Record "General Ledger Setup";
    begin
        GeneralLedgerSetup.Get();
        GeneralLedgerSetup."Additional Reporting Currency" := CurrencyCode; // Validate is not required.
        GeneralLedgerSetup.Validate("Unrealized VAT", true); // Required for test.
        GeneralLedgerSetup.Validate("Deposit Nos.", LibraryUtility.GetGlobalNoSeriesCode());
        GeneralLedgerSetup.Validate("Bank Rec. Adj. Doc. Nos.", LibraryUtility.GetGlobalNoSeriesCode());
        GeneralLedgerSetup.Modify(true);
    end;

    local procedure FindVATEntry(var VATEntry: Record "VAT Entry"; VATType: Enum "General Posting Type"; DocumentType: Enum "Gen. Journal Document Type"; DocumentNo: Code[20])
    begin
        VATEntry.SetRange(Type, VATType);
        VATEntry.SetRange("Document Type", DocumentType);
        VATEntry.SetRange("Document No.", DocumentNo);
        VATEntry.FindFirst();
    end;

    local procedure FindVATEntryByDocumentAndPostingGroup(var VATEntry: Record "VAT Entry"; VATType: Enum "General Posting Type"; DocumentType: Enum "Gen. Journal Document Type"; DocumentNo: Code[20]; VATProdPostingGroup: Code[20])
    begin
        VATEntry.SetCurrentKey("Document No.", "Posting Date");
        VATEntry.SetRange("Document No.", DocumentNo);
        if VATEntry.FindSet() then
            repeat
                if (VATEntry.Type = VATType) and
                   (VATEntry."Document Type" = DocumentType) and
                   (VATEntry."VAT Prod. Posting Group" = VATProdPostingGroup)
                then
                    exit;
            until VATEntry.Next() = 0;
        VATEntry.FieldError("VAT Prod. Posting Group", StrSubstNo(VATPostingGroupMustBeErr, VATProdPostingGroup));
    end;

    local procedure CalcVendInvoiceAmount(InvoiceNo: Code[20]): Decimal
    var
        VendorLedgerEntry: Record "Vendor Ledger Entry";
    begin
        LibraryERM.FindVendorLedgerEntry(VendorLedgerEntry, VendorLedgerEntry."Document Type"::Invoice, InvoiceNo);
        VendorLedgerEntry.CalcFields(Amount);
        exit(Abs(VendorLedgerEntry.Amount));
    end;

    local procedure CalcCustInvoiceAmount(InvoiceNo: Code[20]): Decimal
    var
        CustLedgerEntry: Record "Cust. Ledger Entry";
    begin
        LibraryERM.FindCustomerLedgerEntry(CustLedgerEntry, CustLedgerEntry."Document Type"::Invoice, InvoiceNo);
        CustLedgerEntry.CalcFields(Amount);
        exit(Abs(CustLedgerEntry.Amount));
    end;

    local procedure VerifyGLEntryForRealizedVAT(DocumentNo: Code[20]; GLAccountNo: Code[20]; GLAmount: Decimal)
    var
        GLEntry: Record "G/L Entry";
    begin
        GLEntry.SetRange("Document No.", DocumentNo);
        GLEntry.SetRange("G/L Account No.", GLAccountNo);
        GLEntry.SetFilter("Gen. Posting Type", '<>%1', GLEntry."Gen. Posting Type"::" ");
        GLEntry.FindLast();
        GLEntry.TestField(Amount, GLAmount);
    end;

    local procedure VerifyVATAmountsInLastPmtVATEntry(VATType: Enum "General Posting Type"; DocumentNo: Code[20]; VATAmount: Decimal; VATBase: Decimal)
    var
        VATEntry: Record "VAT Entry";
    begin
        FindVATEntry(VATEntry, VATType, VATEntry."Document Type"::Payment, DocumentNo);
        VATEntry.FindLast();
        VATEntry.TestField(Amount, VATAmount);
        VATEntry.TestField(Base, VATBase);
    end;

    local procedure ApplyAndPostCustomerEntry(DocumentType: Enum "Gen. Journal Document Type"; DocumentNo: Code[20])
    var
        CustLedgerEntry: Record "Cust. Ledger Entry";
    begin
        ApplyCustomerEntry(CustLedgerEntry, DocumentType, DocumentNo);
        LibraryERM.PostCustLedgerApplication(CustLedgerEntry);
    end;

    local procedure ApplyCustomerEntry(var ApplyCustLedgerEntry: Record "Cust. Ledger Entry"; DocumentType: Enum "Gen. Journal Document Type"; DocumentNo: Code[20])
    var
        CustLedgerEntry: Record "Cust. Ledger Entry";
        GLRegister: Record "G/L Register";
    begin
        LibraryERM.FindCustomerLedgerEntry(ApplyCustLedgerEntry, DocumentType, DocumentNo);
        ApplyCustLedgerEntry.CalcFields("Remaining Amount");
        LibraryERM.SetApplyCustomerEntry(ApplyCustLedgerEntry, ApplyCustLedgerEntry."Remaining Amount");
        GLRegister.FindLast();
        CustLedgerEntry.SetRange("Entry No.", GLRegister."From Entry No.", GLRegister."To Entry No.");
        CustLedgerEntry.SetRange("Applying Entry", false);
        CustLedgerEntry.FindFirst();
        LibraryERM.SetAppliestoIdCustomer(CustLedgerEntry)
    end;

    local procedure VerifyVATEntryForPostApplication(VATAmount: Decimal; AffectedVATProdPostingGroup: Code[20]; UnaffectedVATProdPostingGroup: Code[20])
    var
        VATEntry: Record "VAT Entry";
        GLRegister: Record "G/L Register";
    begin
        GLRegister.FindLast();
        VATEntry.SetRange("Entry No.", GLRegister."From VAT Entry No.", GLRegister."To VAT Entry No.");
        Assert.AreEqual(2, VATEntry.Count, 'The application must create exactly two VAT entries');
        VATEntry.SetRange("VAT Prod. Posting Group", UnaffectedVATProdPostingGroup);
        Assert.IsTrue(VATEntry.IsEmpty(), 'The application must not create VAT entries for the unaffected VAT posting group');
        VATEntry.SetRange("VAT Prod. Posting Group", AffectedVATProdPostingGroup);
        Assert.AreEqual(2, VATEntry.Count, 'Both application VAT entries must use the affected VAT posting group');
        VATEntry.FindSet();
        Assert.AreNearlyEqual(
          VATEntry.Amount, VATAmount, LibraryERM.GetAmountRoundingPrecision(),
          StrSubstNo(AmountErr, VATEntry.FieldCaption(Amount), VATAmount, VATEntry.TableCaption()));
        VATEntry.Next();
        Assert.AreNearlyEqual(
          VATEntry.Amount, -VATAmount, LibraryERM.GetAmountRoundingPrecision(),
          StrSubstNo(AmountErr, VATEntry.FieldCaption(Amount), -VATAmount, VATEntry.TableCaption()));
    end;

    [Scope('OnPrem')]
    procedure VerifyRealizedVATAmountsInVATEntry(VATType: Enum "General Posting Type"; DocumentType: Enum "Gen. Journal Document Type"; DocumentNo: Code[20]; RealizedVATAmount: Decimal; RealizedVATBase: Decimal; AmtRounding: Decimal)
    var
        VATEntry: Record "VAT Entry";
    begin
        FindVATEntry(VATEntry, VATType, DocumentType, DocumentNo);
        Assert.AreNearlyEqual(RealizedVATAmount, VATEntry."Realized Amount", AmtRounding, '');
        Assert.AreNearlyEqual(RealizedVATBase, VATEntry."Realized Base", AmtRounding, '');
    end;

    [ConfirmHandler]
    [Scope('OnPrem')]
    procedure ConfirmPostingAfterWorkingDateHandler(Question: Text[1024]; var Reply: Boolean)
    begin
        Assert.ExpectedMessage(ConfirmPostingAfterWorkingDateQst, Question);
        Reply := true;
    end;

    local procedure VerifyRemainingUnrealizedVATAmountAndVATBase(DocumentNo: Code[20]; VATAmount: Decimal; VATBase: Decimal)
    var
        VATEntry: Record "VAT Entry";
    begin
        VATEntry.SetRange("Document No.", DocumentNo);
        VATEntry.FindFirst();
        VATEntry.TestField("Remaining Unrealized Amount", VATAmount);
        VATEntry.TestField("Remaining Unrealized Base", VATBase);
    end;

    local procedure RunGeneralJournalCrMemoVATScenario(SettledFraction: Decimal; Unapply: Boolean)
    var
        VATPostingSetup: Record "VAT Posting Setup";
        GenJournalBatch: Record "Gen. Journal Batch";
        GenJournalLine: Record "Gen. Journal Line";
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        SalesCrMemoLine: Record "Sales Cr.Memo Line";
        VATEntry: Record "VAT Entry";
        GLEntry: Record "G/L Entry";
        CustLedgerEntry: Record "Cust. Ledger Entry";
        CustomerNo: Code[20];
        ItemNo: Code[20];
        InvoiceNo: Code[20];
    begin
        Initialize();

        CreateCashBasisVATPostingSetup(VATPostingSetup, 16);
        ItemNo := CreateItem(VATPostingSetup."VAT Prod. Posting Group");
        CustomerNo := CreateCustomer('', VATPostingSetup."VAT Bus. Posting Group");
        CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::Invoice, CustomerNo);
        LibrarySales.CreateSalesLine(SalesLine, SalesHeader, SalesLine.Type::Item, ItemNo, 1);
        SalesLine.Validate("Unit Price", 1000);
        SalesLine.Modify(true);
        InvoiceNo := LibrarySales.PostSalesDocument(SalesHeader, true, true);

        CreateGenJournalBatch(GenJournalBatch, GenJournalBatch."Template Type"::General);
        LibraryERM.CreateGeneralJnlLine(
          GenJournalLine, GenJournalBatch."Journal Template Name", GenJournalBatch.Name,
          GenJournalLine."Document Type"::"Credit Memo", GenJournalLine."Account Type"::Customer,
          CustomerNo, -1160 * SettledFraction);
        GenJournalLine.Validate("Bal. Account Type", GenJournalLine."Bal. Account Type"::"G/L Account");
        GenJournalLine.Validate("Bal. Account No.", LibraryERM.CreateGLAccountNo());
        GenJournalLine.Validate("Applies-to Doc. Type", GenJournalLine."Applies-to Doc. Type"::Invoice);
        GenJournalLine.Validate("Applies-to Doc. No.", InvoiceNo);
        GenJournalLine.Modify(true);

        LibraryERM.PostGeneralJnlLine(GenJournalLine);

        SalesCrMemoLine.SetRange("Document No.", GenJournalLine."Document No.");
        Assert.IsTrue(SalesCrMemoLine.IsEmpty(), 'A general journal credit memo should not have posted sales lines');

        FindVATEntryByDocumentAndPostingGroup(
          VATEntry, VATEntry.Type::Sale, VATEntry."Document Type"::Invoice,
          InvoiceNo, VATPostingSetup."VAT Prod. Posting Group");
        Assert.AreEqual(
          -160 * (1 - SettledFraction), VATEntry."Remaining Unrealized Amount",
          'Invoice remaining unrealized VAT should reflect the journal credit memo application');
        Assert.AreEqual(
          -1000 * (1 - SettledFraction), VATEntry."Remaining Unrealized Base",
          'Invoice remaining unrealized base should reflect the journal credit memo application');

        VATEntry.Reset();
        VATEntry.SetRange("Document Type", VATEntry."Document Type"::"Credit Memo");
        VATEntry.SetRange("Document No.", GenJournalLine."Document No.");
        VATEntry.SetRange("VAT Prod. Posting Group", VATPostingSetup."VAT Prod. Posting Group");
        VATEntry.SetFilter(Base, '<>0');
        Assert.IsFalse(VATEntry.IsEmpty(), 'The journal credit memo should have a realized VAT entry');
        VATEntry.CalcSums(Base, Amount);
        Assert.AreEqual(-1000 * SettledFraction, VATEntry.Base, 'Realized VAT base should match the applied amount');
        Assert.AreEqual(-160 * SettledFraction, VATEntry.Amount, 'Realized VAT should match the applied amount');

        GLEntry.SetRange("Document Type", GLEntry."Document Type"::"Credit Memo");
        GLEntry.SetRange("Document No.", GenJournalLine."Document No.");
        GLEntry.SetRange("G/L Account No.", VATPostingSetup."Sales VAT Account");
        GLEntry.CalcSums(Amount);
        Assert.AreEqual(-160 * SettledFraction, GLEntry.Amount, 'Realized VAT should be posted to the sales VAT account');
        GLEntry.SetRange("G/L Account No.", VATPostingSetup."Sales VAT Unreal. Account");
        GLEntry.CalcSums(Amount);
        Assert.AreEqual(160 * SettledFraction, GLEntry.Amount, 'Realized VAT should be transferred from the unrealized VAT account');

        if not Unapply then
            exit;

        LibraryERM.FindCustomerLedgerEntry(
          CustLedgerEntry, CustLedgerEntry."Document Type"::"Credit Memo", GenJournalLine."Document No.");
        LibraryERM.UnapplyCustomerLedgerEntry(CustLedgerEntry);

        VATEntry.CalcSums(Base, Amount);
        Assert.AreEqual(0, VATEntry.Base, 'Unapplying should reverse the realized VAT base');
        Assert.AreEqual(0, VATEntry.Amount, 'Unapplying should reverse the realized VAT amount');
        VATEntry.Reset();
        FindVATEntryByDocumentAndPostingGroup(
          VATEntry, VATEntry.Type::Sale, VATEntry."Document Type"::Invoice,
          InvoiceNo, VATPostingSetup."VAT Prod. Posting Group");
        Assert.AreEqual(-160, VATEntry."Remaining Unrealized Amount", 'Unapplying should restore invoice unrealized VAT');
        Assert.AreEqual(-1000, VATEntry."Remaining Unrealized Base", 'Unapplying should restore invoice unrealized base');
        // Unapplication G/L entries have a blank document type, unlike the original credit memo.
        GLEntry.SetFilter("Document Type", '%1|%2', GLEntry."Document Type"::"Credit Memo", GLEntry."Document Type"::" ");
        GLEntry.SetRange("G/L Account No.", VATPostingSetup."Sales VAT Account");
        Assert.RecordCount(GLEntry, 2);
        GLEntry.CalcSums(Amount);
        Assert.AreEqual(0, GLEntry.Amount, 'Unapplying should reverse realized VAT in the sales VAT account');
        GLEntry.SetRange("G/L Account No.", VATPostingSetup."Sales VAT Unreal. Account");
        Assert.RecordCount(GLEntry, 2);
        GLEntry.CalcSums(Amount);
        Assert.AreEqual(0, GLEntry.Amount, 'Unapplying should reverse the transfer from unrealized VAT');
    end;

    local procedure VerifyUnrealizedVATFullyRealized(InvoiceNo: Code[20]; VATProdPostingGroup: Code[20])
    var
        VATEntry: Record "VAT Entry";
    begin
        FindVATEntryByDocumentAndPostingGroup(
          VATEntry, VATEntry.Type::Sale, VATEntry."Document Type"::Invoice, InvoiceNo, VATProdPostingGroup);
        Assert.AreEqual(0, VATEntry."Remaining Unrealized Amount", 'Remaining Unrealized Amount should be zero');
        Assert.AreEqual(0, VATEntry."Remaining Unrealized Base", 'Remaining Unrealized Base should be zero');
    end;

    internal procedure VerifyReservedVATEntryNoNotUsed(PaymentDocumentNo: Code[20])
    var
        VATEntry: Record "VAT Entry";
    begin
        Assert.IsTrue(ReservedVATEntryNo > 0, 'An intervening VAT sequence number must have been reserved');
        VATEntry.SetRange(Type, VATEntry.Type::Sale);
        VATEntry.SetRange("Document No.", PaymentDocumentNo);
        Assert.AreEqual(2, VATEntry.Count(), 'The payment must realize both VAT groups');
        VATEntry.FindFirst();
        VATEntry.TestField("Document Type", VATEntry."Document Type"::Payment);
        Assert.IsTrue(VATEntry."Entry No." < ReservedVATEntryNo, 'The first realized entry must precede the intervening allocation');
        VATEntry.FindLast();
        VATEntry.TestField("Document Type", VATEntry."Document Type"::Payment);
        Assert.IsTrue(VATEntry."Entry No." > ReservedVATEntryNo, 'The successor must skip the reserved VAT entry number');
        Assert.IsTrue(VATEntry.GetNextEntryNo() > VATEntry."Entry No.", 'A subsequent sequence allocation must not reuse a realized entry number');
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Gen. Jnl.-Post Line", 'OnBeforeInsertPostUnrealVATEntry', '', false, false)]
    local procedure ReserveVATEntryNoBeforeFirstUnrealVATInsertion(var VATEntry: Record "VAT Entry"; GenJournalLine: Record "Gen. Journal Line"; var VATEntry2: Record "VAT Entry")
    begin
        if ReservedVATEntryNo <> 0 then
            exit;

        ReservedVATEntryNo := VATEntry.GetNextEntryNo();
    end;

    local procedure VerifyInvoiceUnrealizedVATGLEntriesDoNotExist(CreditMemoNo: Code[20]; VATPostingSetup: Record "VAT Posting Setup")
    var
        GLEntry: Record "G/L Entry";
    begin
        GLEntry.SetRange("Document Type", GLEntry."Document Type"::"Credit Memo");
        GLEntry.SetRange("Document No.", CreditMemoNo);
        GLEntry.SetRange("G/L Account No.", VATPostingSetup."Sales VAT Unreal. Account");
        GLEntry.SetRange("Bal. Account No.", VATPostingSetup."Sales VAT Account");
        Assert.IsTrue(GLEntry.IsEmpty(), 'VAT G/L entry from unrealized to realized account should not be posted');

        GLEntry.SetRange("G/L Account No.", VATPostingSetup."Sales VAT Account");
        GLEntry.SetRange("Bal. Account No.", VATPostingSetup."Sales VAT Unreal. Account");
        Assert.IsTrue(GLEntry.IsEmpty(), 'VAT G/L entry from realized to unrealized account should not be posted');
    end;

}
