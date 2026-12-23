codeunit 134282 "Non-Deductible UT"
{
    Subtype = Test;
    TestPermissions = Disabled;
    EventSubscriberInstance = Manual;

    trigger OnRun()
    begin
        // [FEATURE] [Non-Deductible VAT] [UT]
    end;

    var
        LibraryTestInitialize: Codeunit "Library - Test Initialize";
        LibraryNonDeductibleVAT: Codeunit "Library - NonDeductible VAT";
        LibrarySetupStorage: Codeunit "Library - Setup Storage";
        LibraryPurchase: Codeunit "Library - Purchase";
        LibraryInventory: Codeunit "Library - Inventory";
        LibraryRandom: Codeunit "Library - Random";
        LibraryERM: Codeunit "Library - ERM";
        LibraryJournals: Codeunit "Library - Journals";
        LibraryUtility: Codeunit "Library - Utility";
        Assert: Codeunit Assert;
        PostingGroupPrefixLength: Integer;
        PostingGroupIDOverride: Text;
        isInitialized: Boolean;
        OverridePostingGroupRate: Boolean;
        OverridePostingUpdateRate: Boolean;
        OverridePurchaseDivisionRate: Boolean;
        OverrideZeroPurchaseDivisionAmounts: Boolean;
        HandleReverseChargeEnvelopeCalculation: Boolean;
        OverrideCurrencySplitAfterRounding: Boolean;
        DifferentNonDedVATRatesSameVATIdentifierErr: Label 'You cannot set different Non-Deductible VAT % for the combinations of business and product groups with the same VAT identifier.\The following combination with the same VAT identifier has different Non-Deductible VAT %: business group %1, product group %2', Comment = '%1, %2 - codes';
        GLEntryAmountErrLbl: Label '%1 must be %2 in %3.', Comment = '%1 = Amount Field Caption, %2 = Amount Value, %3 = G/L Account No.', Locked = true;
        AmountErrorLbl: Label '%1 must be %2.', Comment = '%1 = Amount Field Caption, %2 = Expected Amount';
        NonDeductibleVATAmountErr: Label 'Unexpected non-deductible VAT amount.';
        NonDeductibleVATRoundingErr: Label 'Unexpected non-deductible VAT rounding remainder.';
        NonDeductibleVATRateErr: Label 'Unexpected non-deductible VAT rate.';
        NonDeductibleVATRateStateErr: Label 'Unexpected non-deductible VAT rate state.';
        NonDeductibleVATRateRangeErr: Label 'must be between 0 and 100';
        NonDeductibleVATRateNotAllowedErr: Label 'must be zero when non-deductible VAT is not allowed';
        PreflightChangedRecordErr: Label 'Preflight must not change source or setup records.';
        PreflightChangedFiltersErr: Label 'Preflight must preserve the caller''s filters.';
        PreflightTemporaryBufferErr: Label 'requires a temporary Error Message record';
        PostingGroupIdentityErr: Label 'Unexpected posting group identity.';
        PostingGroupChangedErr: Label 'Preserve its complete suffix and rate';
        PostingGroupLengthErr: Label 'too long to retain the captured non-deductible VAT rate';

    [Test]
    procedure NonDeductibleAmountsInPurchLineEndToEnd()
    var
        VATPostingSetup: Record "VAT Posting Setup";
        PurchHeader: Record "Purchase Header";
        PurchLine: Record "Purchase Line";
        NonDeductibleVATPct: Decimal;
    begin
        // [FEATURE] [Purchase]
        // [SCENARIO 456471] Non-Deductible VAT data is correct in purchase line
        Initialize();
        // [GIVEN] VAT Posting Setup with "VAT %" = 20, "Non-Deductible %" = 10
        LibraryNonDeductibleVAT.CreateNonDeductibleNormalVATPostingSetup(VATPostingSetup);
        // [GIVEN] Purchase invoice with item connected to Non-Deductible VAT Posting Setup
        LibraryPurchase.CreatePurchHeader(
            PurchHeader, PurchHeader."Document Type"::Invoice,
            LibraryPurchase.CreateVendorWithVATBusPostingGroup(VATPostingSetup."VAT Bus. Posting Group"));
        LibraryPurchase.CreatePurchaseLine(
            PurchLine, PurchHeader, PurchLine.Type::Item,
            LibraryInventory.CreateItemWithVATProdPostingGroup(VATPostingSetup."VAT Prod. Posting Group"), LibraryRandom.RandInt(100));
        // [WHEN] Set Amount = 1000 in purcahse line
        PurchLine.Validate("Direct Unit Cost", LibraryRandom.RandDec(100, 2));
        // [THEN] "Non-Deductible VAT %" is 10 in purchase line
        // [THEN] "Non-Deductible VAT Base" is 1000 in purchase line
        // [THEN] "Non-Deductible VAT Amount" is 20 in purchase line
        NonDeductibleVATPct := LibraryNonDeductibleVAT.GetNonDeductibleVATPctFromVATPostingSetup(VATPostingSetup);
        LibraryNonDeductibleVAT.VerifyNonDeductibleAmountsInPurchLine(
            PurchLine, NonDeductibleVATPct,
            Round(PurchLine.Amount * NonDeductibleVATPct / 100),
            Round((PurchLine."Amount Including VAT" - PurchLine.Amount) * NonDeductibleVATPct / 100));
    end;

    [Test]
    procedure NonDeductibleVATInVATAmountLineOnCalcVATFields()
    var
        VATPostingSetup: Record "VAT Posting Setup";
        VATAmountLine: Record "VAT Amount Line";
    begin
        // [FEATURE] [VAT Amount Line]
        // [SCENARIO 456471] The CalcVATFields function of the VAT Amount Line table calculates Non-Deductible VAT
        Initialize();
        LibraryNonDeductibleVAT.CreateNonDeductibleNormalVATPostingSetup(VATPostingSetup);
        // [GIVEN] "VAT Base" is 1000 in the VAT Amount Line
        VATAmountLine."VAT Base" := LibraryRandom.RandDec(100, 2);
        // [GIVEN] "Amount Including VAT" is 1250 in the VAT Amount Line
        VATAmountLine."Amount Including VAT" := VATAmountLine."VAT Base" + LibraryRandom.RandDec(100, 2);
        VATAmountLine."Non-Deductible VAT %" := VATPostingSetup."Non-Deductible VAT %";
        // [WHEN] Call CalcVATFields of the VAT Amount Line table
        VATAmountLine.CalcVATFields('', false, 0);
        // [THEN] Non-Deductible VAT Base is
        VATAmountLine.TestField("Non-Deductible VAT Base", Round(VATAmountLine."VAT Base" * VATAmountLine."Non-Deductible VAT %" / 100));
        VATAmountLine.TestField(
            "Non-Deductible VAT Amount",
            Round((VATAmountLine."Amount Including VAT" - VATAmountLine."VAT Base") * VATAmountLine."Non-Deductible VAT %" / 100));
    end;

    [Test]
    procedure NonDedVATAmountRecalcWhenUpdateNonDedVATPctInPurchaseLine()
    var
        VATPostingSetup: Record "VAT Posting Setup";
        PurchHeader: Record "Purchase Header";
        PurchLine: Record "Purchase Line";
        NonDeductibleVATPct: Decimal;
    begin
        // [SCENARIO 456471] Non-Deductible VAT amount is updated when Stan changes the Non-Deductible VAT % in purchase line

        Initialize();
        // [GIVEN] VAT Posting Setup with "VAT %" = 20, "Non-Deductible %" = 10
        LibraryNonDeductibleVAT.CreateNonDeductibleNormalVATPostingSetup(VATPostingSetup);
        // [GIVEN] Purchase invoice with item connected to Non-Deductible VAT Posting Setup
        LibraryPurchase.CreatePurchHeader(
            PurchHeader, PurchHeader."Document Type"::Invoice,
            LibraryPurchase.CreateVendorWithVATBusPostingGroup(VATPostingSetup."VAT Bus. Posting Group"));
        // [GIVEN] Purchase line with amount = 1000
        LibraryPurchase.CreatePurchaseLine(
            PurchLine, PurchHeader, PurchLine.Type::Item,
            LibraryInventory.CreateItemWithVATProdPostingGroup(VATPostingSetup."VAT Prod. Posting Group"), LibraryRandom.RandInt(100));
        PurchLine.Validate("Direct Unit Cost", LibraryRandom.RandDec(100, 2));
        NonDeductibleVATPct := Round(LibraryNonDeductibleVAT.GetNonDeductibleVATPctFromVATPostingSetup(VATPostingSetup) / 2);
        // [WHEN] Change "Non-Deductible VAT %" to 20 in purchase line
        PurchLine.Validate("Non-Deductible VAT %", NonDeductibleVATPct);
        // [THEN] "Non-Deductible VAT Amount" is 40 in purchase line
        LibraryNonDeductibleVAT.VerifyNonDeductibleAmountsInPurchLine(
            PurchLine, NonDeductibleVATPct,
            Round(PurchLine.Amount * NonDeductibleVATPct / 100),
            Round((PurchLine."Amount Including VAT" - PurchLine.Amount) * NonDeductibleVATPct / 100));
    end;

    [Test]
    procedure SetDiffNonDedVATPercentInVATPostingSetupWithDiffVATIdentifiers()
    var
        VATPostingSetup: Record "VAT Posting Setup";
        NonDedVATPercent: Decimal;
    begin
        // [SCENARIO 474024] Stan can create VAT Posting Setup with the different Non-Deductible VAT percents and different VAT identifiers

        Initialize();
        // [GIVEN] VAT Posting Setup "V1" with "VAT Identifier" = "X", "Allow Non-Deductible VAT" is enabled and "Non-Deductible VAT %" = 10
        LibraryNonDeductibleVAT.CreateNonDeductibleNormalVATPostingSetup(VATPostingSetup);
        NonDedVATPercent := VATPostingSetup."Non-Deductible VAT %";
        // [GIVEN] VAT Posting Setup "V2" with "VAT Identifier" = "Y", "Allow Non-Deductible VAT" is enabled and "Non-Deductible VAT %" = 10
        LibraryNonDeductibleVAT.CreateNonDeductibleNormalVATPostingSetup(VATPostingSetup);
        // [WHEN] Set "Non-Deductible VAT %" = 11 in "V2"
        NonDedVATPercent += 1;
        VATPostingSetup.Validate("Non-Deductible VAT %", NonDedVATPercent);
        VATPostingSetup.Modify(true);
        // [THEN] The changes are saved in V2 without error
        VATPostingSetup.Find();
        VATPostingSetup.TestField("Non-Deductible VAT %", NonDedVATPercent);
    end;

    [Test]
    procedure CannotSetDiffNonDedVATPercentInVATPostingSetupWithSameVATIdentifiers()
    var
        VATPostingSetup: Record "VAT Posting Setup";
        VATPostingSetupCopy: Record "VAT Posting Setup";
    begin
        // [SCENARIO 474024] Stan cannot create VAT Posting Setup with the different Non-Deductible VAT percents and same VAT identifiers

        Initialize();
        // [GIVEN] VAT Posting Setup "V1" with "VAT Identifier" = "X", "Allow Non-Deductible VAT" is enabled and "Non-Deductible VAT %" = 10
        LibraryNonDeductibleVAT.CreateNonDeductibleNormalVATPostingSetup(VATPostingSetup);
        VATPostingSetupCopy := VATPostingSetup;
        // [GIVEN] VAT Posting Setup "V2" with "VAT Identifier" = "Y", "Allow Non-Deductible VAT" is enabled and "Non-Deductible VAT %" = 20
        LibraryNonDeductibleVAT.CreateNonDeductibleNormalVATPostingSetup(VATPostingSetup);
        // [GIVEN] Set "VAT Identifier" = "X" to "V1"
        asserterror VATPostingSetup.Validate("VAT Identifier", VATPostingSetupCopy."VAT Identifier");
        // [THEN] An error message thrown that it is not possible and the same setup exists for "V1"
        Assert.ExpectedError(StrSubstNo(DifferentNonDedVATRatesSameVATIdentifierErr, VATPostingSetupCopy."VAT Bus. Posting Group", VATPostingSetupCopy."VAT Prod. Posting Group"));
    end;

    [Test]
    procedure CannotSetDiffNonDedVATPercentInPurchaseLineWithSameVATIdentifiers()
    var
        VATPostingSetup: Record "VAT Posting Setup";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
    begin
        // [SCENARIO 475903] Stan cannot set different Non-Deductible VAT percents for the same VAT identifiers in purchase line

        Initialize();
        // [GIVEN] VAT Posting Setup with "VAT Identifier" = "X", "Allow Non-Deductible VAT" is enabled and "Non-Deductible VAT %" = 10
        LibraryNonDeductibleVAT.CreateNonDeductibleNormalVATPostingSetup(VATPostingSetup);
        // [GIVEN] Purchase invoice with two lines, each with VAT Posting Setup with Non-Deductible VAT
        LibraryPurchase.CreatePurchHeader(
            PurchaseHeader, PurchaseHeader."Document Type"::Invoice,
            LibraryPurchase.CreateVendorWithVATBusPostingGroup(VATPostingSetup."VAT Bus. Posting Group"));
        LibraryPurchase.CreatePurchaseLine(
            PurchaseLine, PurchaseHeader, PurchaseLine.Type::Item,
            LibraryInventory.CreateItemWithVATProdPostingGroup(VATPostingSetup."VAT Prod. Posting Group"), LibraryRandom.RandInt(100));
        LibraryPurchase.CreatePurchaseLine(
            PurchaseLine, PurchaseHeader, PurchaseLine.Type::Item,
            LibraryInventory.CreateItemWithVATProdPostingGroup(VATPostingSetup."VAT Prod. Posting Group"), LibraryRandom.RandInt(100));

        // [WHEN] Change "Non-Deductible VAT %" to 15 in the second purchase line
        asserterror PurchaseLine.Validate("Non-Deductible VAT %", VATPostingSetup."Non-Deductible VAT %" + 1);
        // [THEN] An error message thrown that it is not possible to set different Non-Deductible VAT percents for the same VAT identifiers
        Assert.ExpectedError(StrSubstNo(DifferentNonDedVATRatesSameVATIdentifierErr, VATPostingSetup."VAT Bus. Posting Group", VATPostingSetup."VAT Prod. Posting Group"));
    end;

    [Test]
    procedure PurchVATAccandNonDedPurchVATAccAreBalancedWhenPostsRecurrJnlWithRFReversingMethod()
    var
        VATPostingSetup: Record "VAT Posting Setup";
        GenJournalBatch: Record "Gen. Journal Batch";
        GLAccount: Record "G/L Account";
        GenJournalLine: array[2] of Record "Gen. Journal Line";
        Amount: Decimal;
        DocumentNo: Code[20];
        GLAccountNo: Code[20];
    begin
        // [SCENARIO 541997] When Stan posts Recurring Journal Lines with Recurring Method
        // "RF Reversing Fixed" then G/L Entries and VAT Entries are created with correct Amount 
        // Which balances Purchase VAT Account and Non-Ded. Purchase VAT Account both.
        Initialize();

        // [GIVEN] Create VAT Posting Setups.
        LibraryNonDeductibleVAT.CreateVATPostingSetupWithNonDeductibleDetail(VATPostingSetup, 20, 60);

        // [GIVEN] Create Recurring Journal Batch.
        CreateRecurringGenJournalBatch(GenJournalBatch);

        // [GIVEN] Create General Posting Setup.
        CreateGeneralPostingSetupForVAT(GLAccountNo);

        // [GIVEN] Generate Amount and save it in a Variable.
        Amount := LibraryRandom.RandInt(1000);

        // [GIVEN] Generate Document No. and save it in a Variable.        
        DocumentNo := LibraryUtility.GenerateGUID();

        // [GIVEN] Create Recurring Journal Line.
        CreateRecurringJournalLine(
            GenJournalLine[1],
            GenJournalBatch,
            GenJournalLine[1]."Recurring Method"::"RF Reversing Fixed",
            GenJournalLine[1]."Document Type"::" ",
            GLAccountNo,
            Amount,
            DocumentNo);

        // [GIVEN] Validate VAT Bus. Posting Group and VAT Prod. Posting Group in Gen. Journal Line.
        GenJournalLine[1].Validate("VAT Bus. Posting Group", VATPostingSetup."VAT Bus. Posting Group");
        GenJournalLine[1].Validate("VAT Prod. Posting Group", VATPostingSetup."VAT Prod. Posting Group");

        // [GIVEN] Validate Recurring Journal Line Reversal Parameters. 
        ValidateRecurringJnlLineReversalParameters(GenJournalLine[1], DocumentNo);

        // [GIVEN] Create Recurring Journal Line for Reversal.
        CreateRecurringJournalLine(
            GenJournalLine[2],
            GenJournalBatch,
            GenJournalLine[2]."Recurring Method"::"RF Reversing Fixed",
            GenJournalLine[2]."Document Type"::" ",
            CreateGLAccount(GLAccount."Income/Balance"::"Balance Sheet"),
            -Amount,
            DocumentNo);

        // [GIVEN] Validate Recurring Journal Line Reversal Parameters. 
        ValidateRecurringJnlLineReversalParameters(GenJournalLine[2], DocumentNo);

        // [WHEN] Post recurring Gen. Journal Lines.
        LibraryERM.PostGeneralJnlLine(GenJournalLine[2]);

        // [THEN] Posted Gen. Journal Lines are balanced by Account No. and Document No.        
        VerifyGLEntryAmountByAccountNo(0, VATPostingSetup."Purchase VAT Account", DocumentNo);

        // [THEN] Reversed Posted Gen. Journal Lines are balanced by Account No. and Document No.
        VerifyGLEntryAmountByAccountNo(0, VATPostingSetup."Non-Ded. Purchase VAT Account", DocumentNo);

        // [THEN] Reversed Posted VAT Entries are balanced by Document No.
        VerifyVATEntry(0, DocumentNo);
    end;

    [Test]
    procedure ChangingDirectUnitCostToZeroChangesNonDeductibleVAT()
    var
        VATPostingSetup: Record "VAT Posting Setup";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
    begin
        // [SCENARIO 546032] Changeing the direct unit cost to zero also changes the Non-Deductible VAT of the purchase document

        Initialize();
        // [GIVEN] VAT Posting Setup with "VAT Identifier" = "X", "Allow Non-Deductible VAT" is enabled and "Non-Deductible VAT %" is specified
        LibraryNonDeductibleVAT.CreateNonDeductibleNormalVATPostingSetup(VATPostingSetup);
        // [GIVEN] Purchase invoice with Non-Deductible VAT posting setup and a single line with direct unit cost
        LibraryPurchase.CreatePurchHeader(
            PurchaseHeader, PurchaseHeader."Document Type"::Invoice,
            LibraryPurchase.CreateVendorWithVATBusPostingGroup(VATPostingSetup."VAT Bus. Posting Group"));
        LibraryPurchase.CreatePurchaseLine(
            PurchaseLine, PurchaseHeader, PurchaseLine.Type::Item,
            LibraryInventory.CreateItemWithVATProdPostingGroup(VATPostingSetup."VAT Prod. Posting Group"), LibraryRandom.RandInt(100));
        PurchaseLine.Validate("Direct Unit Cost", LibraryRandom.RandDec(100, 2));

        // [WHEN] Change "Direct Unit Cost" to 0 in the purchase line
        PurchaseLine.Validate("Direct Unit Cost", 0);
        // [THEN] "Non-Deductible VAT Base" and "Non-Deductible VAT Amount" are 0 in the purchase line
        PurchaseLine.TestField("Non-Deductible VAT Base", 0);
        PurchaseLine.TestField("Non-Deductible VAT Amount", 0);
    end;

    [Test]
    procedure CheckVATEntryNonDeductibleVATPurchaseInvoicePosting()
    var
        GenPostingSetup: Record "General Posting Setup";
        GLAccount: Record "G/L Account";
        PurchHeader: Record "Purchase Header";
        PurchLine: Record "Purchase Line";
        PurchasePayableSetup: Record "Purchases & Payables Setup";
        VATEntry: Record "VAT Entry";
        VATPostingSetup: Record "VAT Posting Setup";
        Vendor: Record Vendor;
        GLAccountNo: Code[20];
        PostedDocumentNo: Code[20];
        VATRate: Decimal;
    begin
        // [SCENARIO 595966] Check VAT Entry Non-Deductible VAT on Purchase Invoice Posting with G/L Account Line.
        Initialize();

        // [GIVEN] Modify Purchase Payable Setup to disable "Check Doc. Total Amount"   
        PurchasePayableSetup.Get();
        PurchasePayableSetup.Validate("Check Doc. Total Amounts", false);
        PurchasePayableSetup.Modify(true);

        // [GIVEN] Create Vendor and set Prices Including VAT
        LibraryPurchase.CreateVendor(Vendor);
        Vendor.Validate("Prices Including VAT", true);
        Vendor.Modify(true);

        // [GIVEN] Enable Non-Deductible VAT in VAT Setup (with confirm handler)
        LibraryNonDeductibleVAT.EnableNonDeductibleVAT();

        // [GIVEN] Create G/L Account and set posting groups/categories
        VATRate := 20.0;
        GLAccountNo := CreateGLAccountWithVATPostingSetup(VATRate);
        GLAccount.Get(GLAccountNo);

        // [GIVEN] Create/Modify VAT Product Posting Group and VAT Posting Setup.
        LibraryERM.CreateVATPostingSetup(VATPostingSetup, Vendor."VAT Bus. Posting Group", GLAccount."VAT Prod. Posting Group");
        VATPostingSetup.Validate("VAT Calculation Type", VATPostingSetup."VAT Calculation Type"::"Normal VAT");
        if VATPostingSetup."VAT Identifier" = '' then
            VATPostingSetup.Validate("VAT Identifier", VATPostingSetup."VAT Prod. Posting Group");
        VATPostingSetup.Validate("Allow Non-Deductible VAT", VATPostingSetup."Allow Non-Deductible VAT"::Allow);
        VATPostingSetup.Validate("VAT %", 20);
        VATPostingSetup.Validate("Non-Deductible VAT %", 100);
        VATPostingSetup.Modify(true);

        // [WHEN] Create and post Purchase Invoice for the vendor with G/L Account line
        LibraryPurchase.CreatePurchHeader(PurchHeader, PurchHeader."Document Type"::Invoice, Vendor."No.");
        LibraryPurchase.CreatePurchaseLine(PurchLine, PurchHeader, PurchLine.Type::"G/L Account", GLAccountNo, 1);
        PurchLine.Validate("Direct Unit Cost", 14.19);
        PurchLine.Modify(true);
        PurchHeader.Validate("Vendor Invoice No.", 'Test-1001');
        PurchHeader.Modify(true);
        LibraryERM.CreateGeneralPostingSetup(GenPostingSetup, PurchLine."Gen. Bus. Posting Group", PurchLine."Gen. Prod. Posting Group");
        PostedDocumentNo := LibraryPurchase.PostPurchaseDocument(PurchHeader, false, true);

        // [THEN] verify that Purchase Invoice is posted with 0 VAT Amount and 0 Non-Deductible VAT Amount
        VATEntry.SetRange("Document No.", PostedDocumentNo);
        VATEntry.SetRange("Document Type", VATEntry."Document Type"::Invoice);
        VATEntry.FindFirst();
        Assert.AreEqual(0, VATEntry.Base, 'Vat Base should be 0.');
        Assert.AreEqual(0, VATEntry.Amount, 'Vat Amount should be 0.');
    end;

    [Test]
    procedure NonDeductibleVATWithItemCostNotAppliedToSales()
    var
        CustomerPostingGroup: Record "Customer Posting Group";
        GLAccount: Record "G/L Account";
        ItemJournalLine: Record "Item Journal Line";
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        ValueEntry: Record "Value Entry";
        VATPostingSetup: Record "VAT Posting Setup";
        LibrarySales: Codeunit "Library - Sales";
        DocNo: Code[20];
        ItemNo: Code[20];
        PurchaseCost: Decimal;
        SalesPrice: Decimal;
    begin
        // [SCENARIO 610525] Non-Deductible VAT "Use For Item Cost" should not apply to Sales transactions.
        Initialize();

        // [GIVEN] Non-Deductible VAT is enabled with "Use For Item Cost"
        LibraryNonDeductibleVAT.SetUseForItemCost();
        LibraryNonDeductibleVAT.CreateNonDeductibleNormalVATPostingSetup(VATPostingSetup);
        VATPostingSetup."Allow Non-Deductible VAT" := VATPostingSetup."Allow Non-Deductible VAT"::"Do Not Allow";
        VATPostingSetup.Modify(true);

        // [GIVEN] Create an Item.
        ItemNo := LibraryInventory.CreateItemWithVATProdPostingGroup(VATPostingSetup."VAT Prod. Posting Group");

        // [GIVEN] Create Item Journal Line with Unit Amount.
        PurchaseCost := LibraryRandom.RandDecInRange(40, 60, 2);
        LibraryInventory.CreateItemJournalLineInItemTemplate(ItemJournalLine, ItemNo, '', '', LibraryRandom.RandIntInRange(5, 10));
        ItemJournalLine.Validate("Unit Amount", PurchaseCost);
        ItemJournalLine.Modify(true);
        LibraryInventory.PostItemJournalLine(ItemJournalLine."Journal Template Name", ItemJournalLine."Journal Batch Name");

        // [GIVEN] Create Sales Order with unit price.
        SalesPrice := LibraryRandom.RandDecInRange(150, 250, 2);
        LibrarySales.CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::Order,
            LibrarySales.CreateCustomerWithVATBusPostingGroup(VATPostingSetup."VAT Bus. Posting Group"));
        CustomerPostingGroup.Get(SalesHeader."Customer Posting Group");
        GLAccount.Get(CustomerPostingGroup."Invoice Rounding Account");
        GLAccount.Validate("VAT Prod. Posting Group", VATPostingSetup."VAT Prod. Posting Group");
        GLAccount.Modify(true);

        LibrarySales.CreateSalesLine(SalesLine, SalesHeader, SalesLine.Type::Item, ItemNo, 1);
        SalesLine.Validate("Unit Price", SalesPrice);
        SalesLine.Modify(true);

        // [WHEN] Sales order is posted.
        DocNo := LibrarySales.PostSalesDocument(SalesHeader, true, true);

        // [THEN] Value Entry for sales has "Cost Amount (Actual)" same as the Purchase Cost.
        ValueEntry.SetRange("Document No.", DocNo);
        ValueEntry.SetRange("Item No.", ItemNo);
        ValueEntry.SetRange("Item Ledger Entry Type", ValueEntry."Item Ledger Entry Type"::Sale);
        ValueEntry.FindFirst();
        Assert.AreEqual(-PurchaseCost, ValueEntry."Cost Amount (Actual)",
            StrSubstNo(AmountErrorLbl, ValueEntry.FieldCaption("Cost Amount (Actual)"), -PurchaseCost));
    end;

    [Test]
    procedure CannotSetZeroNonDedVATPercentInPurchaseLineWhenOtherLineHasNonZeroWithSameVATIdentifier()
    var
        VATPostingSetup: Record "VAT Posting Setup";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
    begin
        // [SCENARIO 647053] [AI test 1.0] Stan cannot set Non-Deductible VAT % to 0 in a purchase line when another line with
        // the same VAT Identifier has a non-zero Non-Deductible VAT %, regardless of the order the lines were entered
        Initialize();
        // [GIVEN] VAT Posting Setup with "VAT Identifier" = "X", "Allow Non-Deductible VAT" is enabled and "Non-Deductible VAT %" = 10
        LibraryNonDeductibleVAT.CreateNonDeductibleNormalVATPostingSetup(VATPostingSetup);
        // [GIVEN] Purchase invoice with two lines, each with the same VAT Posting Setup and "Non-Deductible VAT %" = 10
        LibraryPurchase.CreatePurchHeader(
            PurchaseHeader, PurchaseHeader."Document Type"::Invoice,
            LibraryPurchase.CreateVendorWithVATBusPostingGroup(VATPostingSetup."VAT Bus. Posting Group"));
        LibraryPurchase.CreatePurchaseLine(
            PurchaseLine, PurchaseHeader, PurchaseLine.Type::Item,
            LibraryInventory.CreateItemWithVATProdPostingGroup(VATPostingSetup."VAT Prod. Posting Group"), LibraryRandom.RandInt(100));
        LibraryPurchase.CreatePurchaseLine(
            PurchaseLine, PurchaseHeader, PurchaseLine.Type::Item,
            LibraryInventory.CreateItemWithVATProdPostingGroup(VATPostingSetup."VAT Prod. Posting Group"), LibraryRandom.RandInt(100));

        // [WHEN] Set "Non-Deductible VAT %" to 0 (deductible) in the second purchase line
        asserterror PurchaseLine.Validate("Non-Deductible VAT %", 0);
        // [THEN] An error message thrown that it is not possible to set different Non-Deductible VAT percents for the same VAT identifiers
        Assert.ExpectedError(StrSubstNo(DifferentNonDedVATRatesSameVATIdentifierErr, VATPostingSetup."VAT Bus. Posting Group", VATPostingSetup."VAT Prod. Posting Group"));
    end;

    [Test]
    procedure CannotSetNonZeroNonDedVATPercentInPurchaseLineWhenOtherLineHasZeroWithSameVATIdentifier()
    var
        VATPostingSetup: Record "VAT Posting Setup";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
    begin
        // [SCENARIO 647053] Stan cannot set a non-zero Non-Deductible VAT % in a purchase line when another line with
        // the same VAT Identifier already has Non-Deductible VAT % = 0 (reverse entry order of the previous scenario)
        Initialize();
        // [GIVEN] VAT Posting Setup with "VAT Identifier" = "X", "Allow Non-Deductible VAT" is enabled and "Non-Deductible VAT %" = 10
        LibraryNonDeductibleVAT.CreateNonDeductibleNormalVATPostingSetup(VATPostingSetup);
        // [GIVEN] Purchase invoice with a line where "Non-Deductible VAT %" is set to 0 (deductible)
        LibraryPurchase.CreatePurchHeader(
            PurchaseHeader, PurchaseHeader."Document Type"::Invoice,
            LibraryPurchase.CreateVendorWithVATBusPostingGroup(VATPostingSetup."VAT Bus. Posting Group"));
        LibraryPurchase.CreatePurchaseLine(
            PurchaseLine, PurchaseHeader, PurchaseLine.Type::Item,
            LibraryInventory.CreateItemWithVATProdPostingGroup(VATPostingSetup."VAT Prod. Posting Group"), LibraryRandom.RandInt(100));
        PurchaseLine.Validate("Non-Deductible VAT %", 0);
        PurchaseLine.Modify(true);

        // [WHEN] Add a second purchase line with the same VAT Identifier, which defaults to a non-zero "Non-Deductible VAT %"
        asserterror
            LibraryPurchase.CreatePurchaseLine(
                PurchaseLine, PurchaseHeader, PurchaseLine.Type::Item,
                LibraryInventory.CreateItemWithVATProdPostingGroup(VATPostingSetup."VAT Prod. Posting Group"), LibraryRandom.RandInt(100));
        // [THEN] An error message thrown that it is not possible to set different Non-Deductible VAT percents for the same VAT identifiers
        Assert.ExpectedError(StrSubstNo(DifferentNonDedVATRatesSameVATIdentifierErr, VATPostingSetup."VAT Bus. Posting Group", VATPostingSetup."VAT Prod. Posting Group"));
    end;

    [Test]
    procedure AutomaticVATEntryStillCalculatesNonDeductibleVAT()
    var
        GenJournalLine: Record "Gen. Journal Line";
        NonDeductibleVAT: Codeunit "Non-Deductible VAT";
        VATAmount: Decimal;
        VATBase: Decimal;
        VATAmountACY: Decimal;
        VATBaseACY: Decimal;
    begin
        // [SCENARIO 657371] Automatic journal VAT entries still calculate non-deductible VAT.
        Initialize();
        GenJournalLine."Document Type" := GenJournalLine."Document Type"::Invoice;
        GenJournalLine."VAT Calculation Type" := GenJournalLine."VAT Calculation Type"::"Normal VAT";
        GenJournalLine."VAT Posting" := GenJournalLine."VAT Posting"::"Automatic VAT Entry";
        GenJournalLine."Non-Deductible VAT %" := 50;
        VATAmount := 0.03;
        VATBase := 0.13;

        NonDeductibleVAT.AdjustVATAmountsFromGenJnlLine(VATAmount, VATBase, VATAmountACY, VATBaseACY, GenJournalLine);

        GenJournalLine.TestField("Non-Deductible VAT Amount LCY", 0.02);
        GenJournalLine.TestField("Non-Deductible VAT Base LCY", 0.07);
        Assert.AreEqual(0.01, VATAmount, AmountErrorLbl);
        Assert.AreEqual(0.06, VATBase, AmountErrorLbl);
    end;

    [Test]
    procedure NonDeductibleHalfCentRemainderIsCarried()
    var
        NonDeductibleVAT: Codeunit "Non-Deductible VAT";
        Rounding: Decimal;
    begin
        // [SCENARIO] Two half-cent non-deductible amounts share one cent through the rounding remainder.
        Initialize();

        Assert.AreEqual(0.01, NonDeductibleVAT.GetNonDeductibleAmount(0.01, 50, 0.01, Rounding), NonDeductibleVATAmountErr);
        Assert.AreEqual(-0.005, Rounding, NonDeductibleVATRoundingErr);
        Assert.AreEqual(0, NonDeductibleVAT.GetNonDeductibleAmount(0.01, 50, 0.01, Rounding), NonDeductibleVATAmountErr);
        Assert.AreEqual(0, Rounding, NonDeductibleVATRoundingErr);
    end;

    [Test]
    procedure NegativeNonDeductibleHalfCentRemainderIsCarried()
    var
        NonDeductibleVAT: Codeunit "Non-Deductible VAT";
        Rounding: Decimal;
    begin
        // [SCENARIO] Credit amounts carry the rounding remainder with the opposite sign.
        Initialize();

        Assert.AreEqual(-0.01, NonDeductibleVAT.GetNonDeductibleAmount(-0.01, 50, 0.01, Rounding), NonDeductibleVATAmountErr);
        Assert.AreEqual(0.005, Rounding, NonDeductibleVATRoundingErr);
        Assert.AreEqual(0, NonDeductibleVAT.GetNonDeductibleAmount(-0.01, 50, 0.01, Rounding), NonDeductibleVATAmountErr);
        Assert.AreEqual(0, Rounding, NonDeductibleVATRoundingErr);
    end;

    [Test]
    procedure ExplicitZeroRateSurvivesInitializationAndRefresh()
    var
        TempVATPostingSetup: Record "VAT Posting Setup" temporary;
        TempDefaultGLAccount: Record "G/L Account" temporary;
        NonDeductibleVAT: Codeunit "Non-Deductible VAT";
        RateState: Enum "Non-Deductible VAT Rate State";
        Rate: Decimal;
    begin
        // [SCENARIO] An explicit zero takes precedence over both account and VAT setup defaults.
        InitializeFixedRateContext(TempVATPostingSetup, TempDefaultGLAccount);
        NonDeductibleVAT.SetExplicitNonDeductibleVATRate(TempVATPostingSetup, Enum::"General Posting Type"::Purchase, 0, Rate, RateState);
        TempDefaultGLAccount."Use Non-Ded. VAT Default" := true;
        TempDefaultGLAccount."Default Non-Deductible VAT %" := 60;

        NonDeductibleVAT.InitializeNonDeductibleVATRate(TempVATPostingSetup, Enum::"General Posting Type"::Purchase, TempDefaultGLAccount, Rate, RateState);
        NonDeductibleVAT.RefreshNonDeductibleVATRate(TempVATPostingSetup, Enum::"General Posting Type"::Purchase, TempDefaultGLAccount, Rate, RateState);

        Assert.AreEqual(0, Rate, NonDeductibleVATRateErr);
        Assert.AreEqual(RateState::Explicit, RateState, NonDeductibleVATRateStateErr);
    end;

    [Test]
    procedure ConfiguredZeroAccountDefaultDiffersFromNoDefault()
    var
        TempVATPostingSetup: Record "VAT Posting Setup" temporary;
        TempDefaultGLAccount: Record "G/L Account" temporary;
        NonDeductibleVAT: Codeunit "Non-Deductible VAT";
        RateState: Enum "Non-Deductible VAT Rate State";
        Rate: Decimal;
    begin
        // [SCENARIO] Zero overrides VAT setup only when the account default is configured.
        InitializeFixedRateContext(TempVATPostingSetup, TempDefaultGLAccount);
        NonDeductibleVAT.InitializeNonDeductibleVATRate(TempVATPostingSetup, Enum::"General Posting Type"::Purchase, TempDefaultGLAccount, Rate, RateState);
        Assert.AreEqual(50, Rate, NonDeductibleVATRateErr);

        TempDefaultGLAccount."Use Non-Ded. VAT Default" := true;
        NonDeductibleVAT.RefreshNonDeductibleVATRate(TempVATPostingSetup, Enum::"General Posting Type"::Purchase, TempDefaultGLAccount, Rate, RateState);
        Assert.AreEqual(0, Rate, NonDeductibleVATRateErr);
        Assert.AreEqual(RateState::Automatic, RateState, NonDeductibleVATRateStateErr);

        TempDefaultGLAccount."Use Non-Ded. VAT Default" := false;
        TempDefaultGLAccount."Default Non-Deductible VAT %" := 60;
        NonDeductibleVAT.InitializeNonDeductibleVATRate(TempVATPostingSetup, Enum::"General Posting Type"::Purchase, TempDefaultGLAccount, Rate, RateState);
        Assert.AreEqual(0, Rate, NonDeductibleVATRateErr);
        NonDeductibleVAT.RefreshNonDeductibleVATRate(TempVATPostingSetup, Enum::"General Posting Type"::Purchase, TempDefaultGLAccount, Rate, RateState);
        Assert.AreEqual(50, Rate, NonDeductibleVATRateErr);
    end;

    [Test]
    procedure AutomaticRateChangesOnlyOnExplicitRefresh()
    var
        TempVATPostingSetup: Record "VAT Posting Setup" temporary;
        TempDefaultGLAccount: Record "G/L Account" temporary;
        NonDeductibleVAT: Codeunit "Non-Deductible VAT";
        RateState: Enum "Non-Deductible VAT Rate State";
        Rate: Decimal;
    begin
        // [SCENARIO] Reinitialization retains a captured automatic rate until context is explicitly refreshed.
        InitializeFixedRateContext(TempVATPostingSetup, TempDefaultGLAccount);
        NonDeductibleVAT.InitializeNonDeductibleVATRate(TempVATPostingSetup, Enum::"General Posting Type"::Purchase, TempDefaultGLAccount, Rate, RateState);
        TempDefaultGLAccount."Use Non-Ded. VAT Default" := true;
        TempDefaultGLAccount."Default Non-Deductible VAT %" := 60;
        TempVATPostingSetup."Non-Deductible VAT %" := 80;

        NonDeductibleVAT.InitializeNonDeductibleVATRate(TempVATPostingSetup, Enum::"General Posting Type"::Purchase, TempDefaultGLAccount, Rate, RateState);
        Assert.AreEqual(50, Rate, NonDeductibleVATRateErr);
        NonDeductibleVAT.RefreshNonDeductibleVATRate(TempVATPostingSetup, Enum::"General Posting Type"::Purchase, TempDefaultGLAccount, Rate, RateState);
        Assert.AreEqual(60, Rate, NonDeductibleVATRateErr);
        Assert.AreEqual(RateState::Automatic, RateState, NonDeductibleVATRateStateErr);
    end;

    [Test]
    procedure ResetRateReplacesExplicitValueWithCurrentDefault()
    var
        TempVATPostingSetup: Record "VAT Posting Setup" temporary;
        TempDefaultGLAccount: Record "G/L Account" temporary;
        NonDeductibleVAT: Codeunit "Non-Deductible VAT";
        RateState: Enum "Non-Deductible VAT Rate State";
        Rate: Decimal;
    begin
        // [SCENARIO] Returning to defaults is a deliberate operation, not a special percentage.
        InitializeFixedRateContext(TempVATPostingSetup, TempDefaultGLAccount);
        NonDeductibleVAT.SetExplicitNonDeductibleVATRate(TempVATPostingSetup, Enum::"General Posting Type"::Purchase, 25, Rate, RateState);

        NonDeductibleVAT.ResetNonDeductibleVATRate(TempVATPostingSetup, Enum::"General Posting Type"::Purchase, TempDefaultGLAccount, Rate, RateState);

        Assert.AreEqual(50, Rate, NonDeductibleVATRateErr);
        Assert.AreEqual(RateState::Automatic, RateState, NonDeductibleVATRateStateErr);
    end;

    [Test]
    procedure ExplicitRateCannotBypassVATEligibility()
    var
        TempVATPostingSetup: Record "VAT Posting Setup" temporary;
        TempDefaultGLAccount: Record "G/L Account" temporary;
        NonDeductibleVAT: Codeunit "Non-Deductible VAT";
        RateState: Enum "Non-Deductible VAT Rate State";
        Rate: Decimal;
    begin
        // [SCENARIO] A captured override is rejected, not silently cleared, when its context no longer allows it.
        InitializeFixedRateContext(TempVATPostingSetup, TempDefaultGLAccount);
        NonDeductibleVAT.SetExplicitNonDeductibleVATRate(TempVATPostingSetup, Enum::"General Posting Type"::Purchase, 25, Rate, RateState);
        TempVATPostingSetup."Allow Non-Deductible VAT" := TempVATPostingSetup."Allow Non-Deductible VAT"::"Do Not Allow";

        asserterror NonDeductibleVAT.RefreshNonDeductibleVATRate(TempVATPostingSetup, Enum::"General Posting Type"::Purchase, TempDefaultGLAccount, Rate, RateState);
        Assert.ExpectedError(NonDeductibleVATRateNotAllowedErr);
        Assert.AreEqual(25, Rate, NonDeductibleVATRateErr);
        Assert.AreEqual(RateState::Explicit, RateState, NonDeductibleVATRateStateErr);

        NonDeductibleVAT.ResetNonDeductibleVATRate(TempVATPostingSetup, Enum::"General Posting Type"::Purchase, TempDefaultGLAccount, Rate, RateState);
        Assert.AreEqual(0, Rate, NonDeductibleVATRateErr);
        Assert.AreEqual(RateState::Automatic, RateState, NonDeductibleVATRateStateErr);
        TempVATPostingSetup."Allow Non-Deductible VAT" := TempVATPostingSetup."Allow Non-Deductible VAT"::Allow;
        asserterror NonDeductibleVAT.SetExplicitNonDeductibleVATRate(TempVATPostingSetup, Enum::"General Posting Type"::Sale, 25, Rate, RateState);
        Assert.ExpectedError(NonDeductibleVATRateNotAllowedErr);
        TempVATPostingSetup."VAT Calculation Type" := TempVATPostingSetup."VAT Calculation Type"::"Sales Tax";
        asserterror NonDeductibleVAT.SetExplicitNonDeductibleVATRate(TempVATPostingSetup, Enum::"General Posting Type"::Purchase, 25, Rate, RateState);
        Assert.ExpectedError(NonDeductibleVATRateNotAllowedErr);
    end;

    [Test]
    procedure InvalidFixedRatesDoNotChangeCapturedState()
    var
        TempVATPostingSetup: Record "VAT Posting Setup" temporary;
        TempDefaultGLAccount: Record "G/L Account" temporary;
        NonDeductibleVAT: Codeunit "Non-Deductible VAT";
        RateState: Enum "Non-Deductible VAT Rate State";
        Rate: Decimal;
    begin
        // [SCENARIO] Invalid explicit or default percentages fail before either output changes.
        InitializeFixedRateContext(TempVATPostingSetup, TempDefaultGLAccount);
        NonDeductibleVAT.SetExplicitNonDeductibleVATRate(TempVATPostingSetup, Enum::"General Posting Type"::Purchase, 100, Rate, RateState);

        asserterror NonDeductibleVAT.SetExplicitNonDeductibleVATRate(TempVATPostingSetup, Enum::"General Posting Type"::Purchase, -1, Rate, RateState);
        Assert.ExpectedError(NonDeductibleVATRateRangeErr);
        asserterror NonDeductibleVAT.SetExplicitNonDeductibleVATRate(TempVATPostingSetup, Enum::"General Posting Type"::Purchase, 101, Rate, RateState);
        Assert.ExpectedError(NonDeductibleVATRateRangeErr);
        TempVATPostingSetup."Non-Deductible VAT %" := 101;
        asserterror NonDeductibleVAT.ResetNonDeductibleVATRate(TempVATPostingSetup, Enum::"General Posting Type"::Purchase, TempDefaultGLAccount, Rate, RateState);
        Assert.ExpectedError(NonDeductibleVATRateRangeErr);
        TempDefaultGLAccount."Use Non-Ded. VAT Default" := true;
        TempDefaultGLAccount."Default Non-Deductible VAT %" := -1;
        asserterror NonDeductibleVAT.ResetNonDeductibleVATRate(TempVATPostingSetup, Enum::"General Posting Type"::Purchase, TempDefaultGLAccount, Rate, RateState);
        Assert.ExpectedError(NonDeductibleVATRateRangeErr);

        Assert.AreEqual(100, Rate, NonDeductibleVATRateErr);
        Assert.AreEqual(RateState::Explicit, RateState, NonDeductibleVATRateStateErr);
    end;

    [Test]
    procedure AccountDefaultCannotEnableUnrealizedNonDeductibleVAT()
    var
        TempVATPostingSetup: Record "VAT Posting Setup" temporary;
        TempDefaultGLAccount: Record "G/L Account" temporary;
        NonDeductibleVAT: Codeunit "Non-Deductible VAT";
        RateState: Enum "Non-Deductible VAT Rate State";
        Rate: Decimal;
    begin
        // [SCENARIO] An account default cannot bypass an unsupported unrealized-VAT combination.
        InitializeFixedRateContext(TempVATPostingSetup, TempDefaultGLAccount);
        TempVATPostingSetup."Non-Deductible VAT %" := 0;
        TempVATPostingSetup."Unrealized VAT Type" := TempVATPostingSetup."Unrealized VAT Type"::Percentage;
        TempDefaultGLAccount."Use Non-Ded. VAT Default" := true;
        TempDefaultGLAccount."Default Non-Deductible VAT %" := 50;

        asserterror NonDeductibleVAT.InitializeNonDeductibleVATRate(TempVATPostingSetup, Enum::"General Posting Type"::Purchase, TempDefaultGLAccount, Rate, RateState);
        Assert.ExpectedError('You cannot post unrealized VAT that contains Non-Deductible VAT.');
        Assert.AreEqual(0, Rate, NonDeductibleVATRateErr);
        Assert.AreEqual(RateState::Uninitialized, RateState, NonDeductibleVATRateStateErr);
    end;

    [Test]
    procedure AccountDefaultCannotEnableDisabledNonDeductibleVAT()
    var
        TempVATPostingSetup: Record "VAT Posting Setup" temporary;
        TempDefaultGLAccount: Record "G/L Account" temporary;
        VATSetup: Record "VAT Setup";
        NonDeductibleVAT: Codeunit "Non-Deductible VAT";
        RateState: Enum "Non-Deductible VAT Rate State";
        Rate: Decimal;
    begin
        // [SCENARIO] Configured defaults and explicit rates cannot activate the disabled feature.
        InitializeFixedRateContext(TempVATPostingSetup, TempDefaultGLAccount);
        VATSetup.Get();
        VATSetup."Enable Non-Deductible VAT" := false;
        VATSetup.Modify();
        TempDefaultGLAccount."Use Non-Ded. VAT Default" := true;
        TempDefaultGLAccount."Default Non-Deductible VAT %" := 60;

        NonDeductibleVAT.InitializeNonDeductibleVATRate(TempVATPostingSetup, Enum::"General Posting Type"::Purchase, TempDefaultGLAccount, Rate, RateState);
        Assert.AreEqual(0, Rate, NonDeductibleVATRateErr);
        Assert.AreEqual(RateState::Automatic, RateState, NonDeductibleVATRateStateErr);
        asserterror NonDeductibleVAT.SetExplicitNonDeductibleVATRate(TempVATPostingSetup, Enum::"General Posting Type"::Purchase, 25, Rate, RateState);
        Assert.ExpectedError(NonDeductibleVATRateNotAllowedErr);
        Assert.AreEqual(0, Rate, NonDeductibleVATRateErr);
        Assert.AreEqual(RateState::Automatic, RateState, NonDeductibleVATRateStateErr);
    end;

    [Test]
    procedure JournalExplicitZeroSurvivesRecalculation()
    var
        VATPostingSetup: Record "VAT Posting Setup";
        GenJournalLine: Record "Gen. Journal Line";
        NonDeductibleVAT: Codeunit "Non-Deductible VAT";
    begin
        // [SCENARIO] Amount, VAT and currency validation preserve a journal's explicit zero.
        CreateFixedRateJournalContext(GenJournalLine, VATPostingSetup);
        NonDeductibleVAT.SetExplicitNonDeductibleVATRate(GenJournalLine, false, 0);

        GenJournalLine.Validate(Amount, 240);
        GenJournalLine.Validate("VAT Amount", GenJournalLine."VAT Amount");
        GenJournalLine.Validate("Currency Code", LibraryERM.CreateCurrencyWithExchangeRate(GenJournalLine."Posting Date", 2, 2));

        GenJournalLine.TestField("Non-Deductible VAT %", 0);
        GenJournalLine.TestField("Non-Deductible VAT Base", 0);
        GenJournalLine.TestField("Non-Deductible VAT Amount", 0);
        GenJournalLine.TestField("Non-Deductible VAT Base LCY", 0);
        GenJournalLine.TestField("Non-Deductible VAT Amount LCY", 0);
        GenJournalLine.TestField("Non-Ded. VAT Rate State", GenJournalLine."Non-Ded. VAT Rate State"::Explicit);
    end;

    [Test]
    procedure JournalAutomaticRateRefreshesOnlyWithContext()
    var
        VATPostingSetup: Record "VAT Posting Setup";
        GenJournalLine: Record "Gen. Journal Line";
        NonDeductibleVAT: Codeunit "Non-Deductible VAT";
    begin
        // [SCENARIO] Amount recalculation retains a captured default; posting-context validation refreshes it.
        CreateFixedRateJournalContext(GenJournalLine, VATPostingSetup);
        NonDeductibleVAT.InitializeNonDeductibleVATRate(GenJournalLine, false);
        VATPostingSetup.Validate("Non-Deductible VAT %", 80);
        VATPostingSetup.Modify(true);

        GenJournalLine.Validate(Amount, 240);

        GenJournalLine.TestField("Non-Deductible VAT %", 50);
        GenJournalLine.TestField("Non-Deductible VAT Base", 100);
        GenJournalLine.TestField("Non-Deductible VAT Amount", 20);
        GenJournalLine.TestField("Non-Ded. VAT Rate State", GenJournalLine."Non-Ded. VAT Rate State"::Automatic);

        GenJournalLine.Validate("VAT Prod. Posting Group");

        GenJournalLine.TestField("Non-Deductible VAT %", 80);
        GenJournalLine.TestField("Non-Deductible VAT Base", 160);
        GenJournalLine.TestField("Non-Deductible VAT Amount", 32);
        GenJournalLine.TestField("Non-Ded. VAT Rate State", GenJournalLine."Non-Ded. VAT Rate State"::Automatic);
    end;

    [Test]
    procedure JournalAccountDefaultAndExplicitRateHaveSeparateIntent()
    var
        VATPostingSetup: Record "VAT Posting Setup";
        GenJournalLine: Record "Gen. Journal Line";
        GLAccount: Record "G/L Account";
        NonDeductibleVAT: Codeunit "Non-Deductible VAT";
    begin
        // [SCENARIO] A configured account zero, a direct override and resetting to a changed default remain distinct.
        CreateFixedRateJournalContext(GenJournalLine, VATPostingSetup);
        GLAccount.Get(GenJournalLine."Account No.");
        GLAccount.Validate("Use Non-Ded. VAT Default", true);
        GLAccount.Validate("Default Non-Deductible VAT %", 0);
        GLAccount.Modify(true);
        NonDeductibleVAT.InitializeNonDeductibleVATRate(GenJournalLine, false);
        GenJournalLine.TestField("Non-Deductible VAT %", 0);
        GenJournalLine.TestField("Non-Ded. VAT Rate State", GenJournalLine."Non-Ded. VAT Rate State"::Automatic);

        GenJournalLine.Validate("Non-Deductible VAT %", 0);
        GenJournalLine.TestField("Non-Ded. VAT Rate State", GenJournalLine."Non-Ded. VAT Rate State"::Explicit);
        GenJournalLine.Validate("Non-Deductible VAT %", 25);
        GLAccount.Validate("Default Non-Deductible VAT %", 60);
        GLAccount.Modify(true);
        GenJournalLine.Validate("VAT Prod. Posting Group");
        GenJournalLine.TestField("Non-Deductible VAT %", 25);
        GenJournalLine.TestField("Non-Ded. VAT Rate State", GenJournalLine."Non-Ded. VAT Rate State"::Explicit);

        NonDeductibleVAT.ResetNonDeductibleVATRate(GenJournalLine, false);
        GenJournalLine.TestField("Non-Deductible VAT %", 60);
        GenJournalLine.TestField("Non-Deductible VAT Amount", 12);
        GenJournalLine.TestField("Non-Ded. VAT Rate State", GenJournalLine."Non-Ded. VAT Rate State"::Automatic);
    end;

    [Test]
    procedure JournalAccountChangesRefreshAutomaticRate()
    var
        VATPostingSetup: Record "VAT Posting Setup";
        NewVATPostingSetup: Record "VAT Posting Setup";
        GenJournalLine: Record "Gen. Journal Line";
        GLAccount: Record "G/L Account";
        NonDeductibleVAT: Codeunit "Non-Deductible VAT";
    begin
        // [SCENARIO] Account context refresh precedes currency recalculation, including a change to an ineligible account.
        CreateFixedRateJournalContext(GenJournalLine, VATPostingSetup);
        NonDeductibleVAT.InitializeNonDeductibleVATRate(GenJournalLine, false);
        GLAccount.Get(LibraryERM.CreateGLAccountWithVATPostingSetup(VATPostingSetup, Enum::"General Posting Type"::Purchase));
        GLAccount.Validate("Use Non-Ded. VAT Default", true);
        GLAccount.Validate("Default Non-Deductible VAT %", 60);
        GLAccount.Modify(true);

        GenJournalLine.Validate("Account No.", GLAccount."No.");

        GenJournalLine.TestField("Non-Deductible VAT %", 60);
        GenJournalLine.TestField("Non-Deductible VAT Amount", 12);
        GenJournalLine.TestField("Non-Ded. VAT Rate State", GenJournalLine."Non-Ded. VAT Rate State"::Automatic);

        LibraryNonDeductibleVAT.CreateVATPostingSetupWithNonDeductibleDetail(NewVATPostingSetup, 20, 0);
        NewVATPostingSetup.Validate("Allow Non-Deductible VAT", NewVATPostingSetup."Allow Non-Deductible VAT"::"Do Not Allow");
        NewVATPostingSetup.Modify(true);
        GenJournalLine.Validate(
            "Account No.", LibraryERM.CreateGLAccountWithVATPostingSetup(NewVATPostingSetup, Enum::"General Posting Type"::Purchase));

        GenJournalLine.TestField("Non-Deductible VAT %", 0);
        GenJournalLine.TestField("Non-Deductible VAT Amount", 0);
        GenJournalLine.TestField("Non-Ded. VAT Rate State", GenJournalLine."Non-Ded. VAT Rate State"::Automatic);
    end;

    [Test]
    procedure JournalBalancingExplicitZeroIsIndependent()
    var
        VATPostingSetup: Record "VAT Posting Setup";
        GenJournalLine: Record "Gen. Journal Line";
        NonDeductibleVAT: Codeunit "Non-Deductible VAT";
    begin
        // [SCENARIO] A balancing override cannot replace the main side's captured automatic rate.
        CreateFixedRateJournalContext(GenJournalLine, VATPostingSetup);
        GenJournalLine.Validate(
            "Bal. Account No.", LibraryERM.CreateGLAccountWithVATPostingSetup(VATPostingSetup, Enum::"General Posting Type"::Purchase));
        NonDeductibleVAT.InitializeNonDeductibleVATRate(GenJournalLine, false);
        NonDeductibleVAT.SetExplicitNonDeductibleVATRate(GenJournalLine, true, 0);
        VATPostingSetup.Validate("Non-Deductible VAT %", 80);
        VATPostingSetup.Modify(true);

        GenJournalLine.Validate(Amount, 240);
        GenJournalLine.Validate("Bal. VAT Prod. Posting Group");

        GenJournalLine.TestField("Non-Deductible VAT %", 50);
        GenJournalLine.TestField("Non-Deductible VAT Amount", 20);
        GenJournalLine.TestField("Non-Ded. VAT Rate State", GenJournalLine."Non-Ded. VAT Rate State"::Automatic);
        GenJournalLine.TestField("Bal. Non-Ded. VAT %", 0);
        GenJournalLine.TestField("Bal. Non-Ded. VAT Amount", 0);
        GenJournalLine.TestField("Bal. Non-Ded. VAT Amount LCY", 0);
        GenJournalLine.TestField("Bal. Non-Ded. VAT Rate State", GenJournalLine."Bal. Non-Ded. VAT Rate State"::Explicit);
    end;

    [Test]
    procedure JournalExchangeCarriesRateIntentWithAmounts()
    var
        VATPostingSetup: Record "VAT Posting Setup";
        GenJournalLine: Record "Gen. Journal Line";
        CopiedGenJournalLine: Record "Gen. Journal Line";
        NonDeductibleVAT: Codeunit "Non-Deductible VAT";
    begin
        // [SCENARIO] Exchanging account sides moves rate intent together with the corresponding split.
        CreateFixedRateJournalContext(GenJournalLine, VATPostingSetup);
        GenJournalLine.Validate(
            "Bal. Account No.", LibraryERM.CreateGLAccountWithVATPostingSetup(VATPostingSetup, Enum::"General Posting Type"::Purchase));
        NonDeductibleVAT.InitializeNonDeductibleVATRate(GenJournalLine, false);
        NonDeductibleVAT.SetExplicitNonDeductibleVATRate(GenJournalLine, true, 25);
        CopiedGenJournalLine := GenJournalLine;

        NonDeductibleVAT.ExchangeAccGLJournalLine(GenJournalLine, CopiedGenJournalLine);

        GenJournalLine.TestField("Non-Deductible VAT %", 25);
        GenJournalLine.TestField("Non-Ded. VAT Rate State", GenJournalLine."Non-Ded. VAT Rate State"::Explicit);
        GenJournalLine.TestField("Non-Deductible VAT Base", CopiedGenJournalLine."Bal. Non-Ded. VAT Base");
        GenJournalLine.TestField("Non-Deductible VAT Amount", CopiedGenJournalLine."Bal. Non-Ded. VAT Amount");
        GenJournalLine.TestField("Bal. Non-Ded. VAT %", 50);
        GenJournalLine.TestField("Bal. Non-Ded. VAT Rate State", GenJournalLine."Bal. Non-Ded. VAT Rate State"::Automatic);
        GenJournalLine.TestField("Bal. Non-Ded. VAT Base", CopiedGenJournalLine."Non-Deductible VAT Base");
        GenJournalLine.TestField("Bal. Non-Ded. VAT Amount", CopiedGenJournalLine."Non-Deductible VAT Amount");
    end;

    [Test]
    procedure UninitializedJournalRetainsLegacyRateRevalidation()
    var
        VATPostingSetup: Record "VAT Posting Setup";
        GenJournalLine: Record "Gen. Journal Line";
    begin
        // [SCENARIO] Deployment does not reinterpret an old zero override or activate stored journal lines.
        CreateFixedRateJournalContext(GenJournalLine, VATPostingSetup);
        GenJournalLine.Validate("Non-Deductible VAT %", 0);
        VATPostingSetup.Validate("Non-Deductible VAT %", 80);
        VATPostingSetup.Modify(true);

        GenJournalLine.Validate(Amount, 240);

        GenJournalLine.TestField("Non-Deductible VAT %", 80);
        GenJournalLine.TestField("Non-Deductible VAT Amount", 32);
        GenJournalLine.TestField("Non-Ded. VAT Rate State", GenJournalLine."Non-Ded. VAT Rate State"::Uninitialized);
        GenJournalLine.TestField("Bal. Non-Ded. VAT Rate State", GenJournalLine."Bal. Non-Ded. VAT Rate State"::Uninitialized);
    end;

    [Test]
    procedure JournalAutomaticRateClearsSplitWhenContextDisallowsVAT()
    var
        VATPostingSetup: Record "VAT Posting Setup";
        GenJournalLine: Record "Gen. Journal Line";
        NonDeductibleVAT: Codeunit "Non-Deductible VAT";
    begin
        // [SCENARIO] Refresh to an ineligible context clears the split rather than validating a stale captured default.
        CreateFixedRateJournalContext(GenJournalLine, VATPostingSetup);
        NonDeductibleVAT.InitializeNonDeductibleVATRate(GenJournalLine, false);
        GenJournalLine."Non-Deductible VAT Base ACY" := 50;
        GenJournalLine."Non-Deductible VAT Amount ACY" := 10;
        GenJournalLine."Non-Deductible VAT Diff." := 0.01;
        VATPostingSetup.Validate("Allow Non-Deductible VAT", VATPostingSetup."Allow Non-Deductible VAT"::"Do Not Allow");
        VATPostingSetup.Modify(true);

        GenJournalLine.Validate("VAT Prod. Posting Group");

        GenJournalLine.TestField("Non-Deductible VAT %", 0);
        GenJournalLine.TestField("Non-Deductible VAT Base", 0);
        GenJournalLine.TestField("Non-Deductible VAT Amount", 0);
        GenJournalLine.TestField("Non-Deductible VAT Base LCY", 0);
        GenJournalLine.TestField("Non-Deductible VAT Amount LCY", 0);
        GenJournalLine.TestField("Non-Deductible VAT Base ACY", 0);
        GenJournalLine.TestField("Non-Deductible VAT Amount ACY", 0);
        GenJournalLine.TestField("Non-Deductible VAT Diff.", 0);
        GenJournalLine.TestField("Non-Ded. VAT Rate State", GenJournalLine."Non-Ded. VAT Rate State"::Automatic);
    end;

    [Test]
    procedure JournalExplicitRateRejectsIneligibleContext()
    var
        VATPostingSetup: Record "VAT Posting Setup";
        GenJournalLine: Record "Gen. Journal Line";
        NonDeductibleVAT: Codeunit "Non-Deductible VAT";
    begin
        // [SCENARIO] Context validation does not silently discard a now-ineligible explicit override.
        CreateFixedRateJournalContext(GenJournalLine, VATPostingSetup);
        NonDeductibleVAT.SetExplicitNonDeductibleVATRate(GenJournalLine, false, 25);
        VATPostingSetup.Validate("Allow Non-Deductible VAT", VATPostingSetup."Allow Non-Deductible VAT"::"Do Not Allow");
        VATPostingSetup.Modify(true);

        asserterror GenJournalLine.Validate("VAT Prod. Posting Group");

        Assert.ExpectedError(NonDeductibleVATRateNotAllowedErr);
        GenJournalLine.TestField("Non-Deductible VAT %", 25);
        GenJournalLine.TestField("Non-Ded. VAT Rate State", GenJournalLine."Non-Ded. VAT Rate State"::Explicit);
    end;

    [Test]
    procedure ClearingJournalAccountsResetsOnlyTheirRateIntent()
    var
        VATPostingSetup: Record "VAT Posting Setup";
        GenJournalLine: Record "Gen. Journal Line";
        NonDeductibleVAT: Codeunit "Non-Deductible VAT";
    begin
        // [SCENARIO] Removing an account explicitly resets that side without losing the opposite side's override.
        CreateFixedRateJournalContext(GenJournalLine, VATPostingSetup);
        GenJournalLine.Validate(
            "Bal. Account No.", LibraryERM.CreateGLAccountWithVATPostingSetup(VATPostingSetup, Enum::"General Posting Type"::Purchase));
        NonDeductibleVAT.SetExplicitNonDeductibleVATRate(GenJournalLine, false, 25);
        NonDeductibleVAT.SetExplicitNonDeductibleVATRate(GenJournalLine, true, 60);

        GenJournalLine.Validate("Bal. Account No.", '');

        GenJournalLine.TestField("Bal. Non-Ded. VAT %", 0);
        GenJournalLine.TestField("Bal. Non-Ded. VAT Amount", 0);
        GenJournalLine.TestField("Bal. Non-Ded. VAT Rate State", GenJournalLine."Bal. Non-Ded. VAT Rate State"::Automatic);
        GenJournalLine.TestField("Non-Deductible VAT %", 25);
        GenJournalLine.TestField("Non-Ded. VAT Rate State", GenJournalLine."Non-Ded. VAT Rate State"::Explicit);

        GenJournalLine.Validate("Account No.", '');

        GenJournalLine.TestField("Non-Deductible VAT %", 0);
        GenJournalLine.TestField("Non-Deductible VAT Amount", 0);
        GenJournalLine.TestField("Non-Ded. VAT Rate State", GenJournalLine."Non-Ded. VAT Rate State"::Automatic);
    end;

    [Test]
    procedure JournalBalancingFullVATRejectsNonzeroRate()
    var
        VATPostingSetup: Record "VAT Posting Setup";
        GenJournalLine: Record "Gen. Journal Line";
        NonDeductibleVAT: Codeunit "Non-Deductible VAT";
    begin
        // [SCENARIO] The new rate contract rejects a split that the balancing amount calculation does not support.
        CreateFixedRateJournalContext(GenJournalLine, VATPostingSetup);
        GenJournalLine.Validate(
            "Bal. Account No.", LibraryERM.CreateGLAccountWithVATPostingSetup(VATPostingSetup, Enum::"General Posting Type"::Purchase));
        VATPostingSetup.Validate("VAT Calculation Type", VATPostingSetup."VAT Calculation Type"::"Full VAT");
        VATPostingSetup.Modify(true);
        GenJournalLine."Bal. VAT Calculation Type" := GenJournalLine."Bal. VAT Calculation Type"::"Full VAT";

        asserterror NonDeductibleVAT.SetExplicitNonDeductibleVATRate(GenJournalLine, true, 25);

        Assert.ExpectedError(NonDeductibleVATRateNotAllowedErr);
        GenJournalLine.TestField("Bal. Non-Ded. VAT Rate State", GenJournalLine."Bal. Non-Ded. VAT Rate State"::Uninitialized);
    end;

    [Test]
    procedure CapturedJournalZeroAllowsDeferrals()
    var
        VATPostingSetup: Record "VAT Posting Setup";
        GenJournalLine: Record "Gen. Journal Line";
        DeferralTemplate: Record "Deferral Template";
        NonDeductibleVAT: Codeunit "Non-Deductible VAT";
    begin
        // [SCENARIO] Deferral validation preserves an explicit journal zero.
        CreateFixedRateJournalContext(GenJournalLine, VATPostingSetup);
        NonDeductibleVAT.SetExplicitNonDeductibleVATRate(GenJournalLine, false, 0);
        LibraryERM.CreateDeferralTemplate(DeferralTemplate, DeferralTemplate."Calc. Method", DeferralTemplate."Start Date", 1);

        GenJournalLine.Validate("Deferral Code", DeferralTemplate."Deferral Code");

        GenJournalLine.TestField("Deferral Code", DeferralTemplate."Deferral Code");
        GenJournalLine.TestField("Non-Deductible VAT %", 0);
        GenJournalLine.TestField("Non-Ded. VAT Rate State", GenJournalLine."Non-Ded. VAT Rate State"::Explicit);
    end;

    [Test]
    procedure PurchaseExplicitZeroSurvivesRecalculation()
    var
        VATPostingSetup: Record "VAT Posting Setup";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        NonDeductibleVAT: Codeunit "Non-Deductible VAT";
    begin
        // [SCENARIO] Quantity, cost and discount validation preserve an explicit purchase-line zero.
        CreateFixedRatePurchaseContext(PurchaseHeader, PurchaseLine, VATPostingSetup);
        NonDeductibleVAT.SetExplicitNonDeductibleVATRate(PurchaseLine, 0);

        PurchaseLine.Validate(Quantity, 2);
        PurchaseLine.Validate("Direct Unit Cost", 200);
        PurchaseLine.Validate("Line Discount %", 10);
        PurchaseLine.Validate("Allow Invoice Disc.", true);
        PurchaseLine.Validate("Inv. Discount Amount", 50);

        PurchaseLine.TestField(Amount, 310);
        PurchaseLine.TestField("Non-Deductible VAT %", 0);
        PurchaseLine.TestField("Non-Deductible VAT Base", 0);
        PurchaseLine.TestField("Non-Deductible VAT Amount", 0);
        PurchaseLine.TestField("Non-Ded. VAT Rate State", PurchaseLine."Non-Ded. VAT Rate State"::Explicit);
    end;

    [Test]
    procedure PurchaseAutomaticRateRefreshesOnlyWithContext()
    var
        VATPostingSetup: Record "VAT Posting Setup";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        NonDeductibleVAT: Codeunit "Non-Deductible VAT";
    begin
        // [SCENARIO] Recalculation preserves the captured default until VAT context is deliberately revalidated.
        CreateFixedRatePurchaseContext(PurchaseHeader, PurchaseLine, VATPostingSetup);
        NonDeductibleVAT.InitializeNonDeductibleVATRate(PurchaseLine);
        VATPostingSetup.Validate("Non-Deductible VAT %", 80);
        VATPostingSetup.Modify(true);

        PurchaseLine.Validate(Quantity, 2);

        PurchaseLine.TestField("Non-Deductible VAT %", 50);
        PurchaseLine.TestField("Non-Deductible VAT Base", 100);
        PurchaseLine.TestField("Non-Deductible VAT Amount", 20);
        PurchaseLine.TestField("Non-Ded. VAT Rate State", PurchaseLine."Non-Ded. VAT Rate State"::Automatic);

        PurchaseLine.Validate("VAT Prod. Posting Group");

        PurchaseLine.TestField("Non-Deductible VAT %", 80);
        PurchaseLine.TestField("Non-Deductible VAT Base", 160);
        PurchaseLine.TestField("Non-Deductible VAT Amount", 32);
        PurchaseLine.TestField("Non-Ded. VAT Rate State", PurchaseLine."Non-Ded. VAT Rate State"::Automatic);
    end;

    [Test]
    procedure PurchaseAccountDefaultAndExplicitRateHaveSeparateIntent()
    var
        VATPostingSetup: Record "VAT Posting Setup";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        GLAccount: Record "G/L Account";
        NonDeductibleVAT: Codeunit "Non-Deductible VAT";
    begin
        // [SCENARIO] Configured account zero, explicit zero and reset to a changed account default remain distinct.
        CreateFixedRatePurchaseContext(PurchaseHeader, PurchaseLine, VATPostingSetup);
        GLAccount.Get(PurchaseLine."No.");
        GLAccount.Validate("Use Non-Ded. VAT Default", true);
        GLAccount.Validate("Default Non-Deductible VAT %", 0);
        GLAccount.Modify(true);
        NonDeductibleVAT.InitializeNonDeductibleVATRate(PurchaseLine);
        PurchaseLine.TestField("Non-Deductible VAT %", 0);
        PurchaseLine.TestField("Non-Ded. VAT Rate State", PurchaseLine."Non-Ded. VAT Rate State"::Automatic);

        PurchaseLine.Validate("Non-Deductible VAT %", 0);
        GLAccount.Validate("Default Non-Deductible VAT %", 60);
        GLAccount.Modify(true);
        PurchaseLine.Validate("VAT Prod. Posting Group");
        PurchaseLine.TestField("Non-Deductible VAT %", 0);
        PurchaseLine.TestField("Non-Ded. VAT Rate State", PurchaseLine."Non-Ded. VAT Rate State"::Explicit);

        PurchaseLine.Validate("Non-Deductible VAT %", 25);
        PurchaseLine."Non-Deductible VAT Diff." := 0.01;
        NonDeductibleVAT.ResetNonDeductibleVATRate(PurchaseLine);
        PurchaseLine.TestField("Non-Deductible VAT %", 60);
        PurchaseLine.TestField("Non-Deductible VAT Amount", 12);
        PurchaseLine.TestField("Non-Deductible VAT Diff.", 0);
        PurchaseLine.TestField("Non-Ded. VAT Rate State", PurchaseLine."Non-Ded. VAT Rate State"::Automatic);
    end;

    [Test]
    procedure PurchaseAccountChangeRefreshesOnlyAutomaticRate()
    var
        VATPostingSetup: Record "VAT Posting Setup";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        GLAccount: Record "G/L Account";
        NonDeductibleVAT: Codeunit "Non-Deductible VAT";
        OriginalAccountNo: Code[20];
    begin
        // [SCENARIO] No. validation refreshes an automatic default but carries an explicit zero through record initialization.
        CreateFixedRatePurchaseContext(PurchaseHeader, PurchaseLine, VATPostingSetup);
        OriginalAccountNo := PurchaseLine."No.";
        NonDeductibleVAT.InitializeNonDeductibleVATRate(PurchaseLine);
        GLAccount.Get(LibraryERM.CreateGLAccountWithVATPostingSetup(VATPostingSetup, Enum::"General Posting Type"::Purchase));
        GLAccount.Validate("Use Non-Ded. VAT Default", true);
        GLAccount.Validate("Default Non-Deductible VAT %", 60);
        GLAccount.Modify(true);

        PurchaseLine.Validate("No.", GLAccount."No.");

        PurchaseLine.TestField("Non-Deductible VAT %", 60);
        PurchaseLine.TestField("Non-Ded. VAT Rate State", PurchaseLine."Non-Ded. VAT Rate State"::Automatic);

        NonDeductibleVAT.SetExplicitNonDeductibleVATRate(PurchaseLine, 0);
        PurchaseLine.Validate("No.", OriginalAccountNo);
        PurchaseLine.TestField("Non-Deductible VAT %", 0);
        PurchaseLine.TestField("Non-Ded. VAT Rate State", PurchaseLine."Non-Ded. VAT Rate State"::Explicit);
    end;

    [Test]
    procedure PurchaseCurrencyRecreationPreservesExplicitZero()
    var
        VATPostingSetup: Record "VAT Posting Setup";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        NonDeductibleVAT: Codeunit "Non-Deductible VAT";
    begin
        // [SCENARIO] Changing document currency does not lose an explicit zero when purchase lines are recreated.
        CreateFixedRatePurchaseContext(PurchaseHeader, PurchaseLine, VATPostingSetup);
        NonDeductibleVAT.SetExplicitNonDeductibleVATRate(PurchaseLine, 0);
        PurchaseLine.Modify(true);
        PurchaseHeader.SetHideValidationDialog(true);

        PurchaseHeader.Validate(
            "Currency Code", LibraryERM.CreateCurrencyWithExchangeRate(PurchaseHeader."Posting Date", 2, 2));
        PurchaseLine.Get(PurchaseLine."Document Type", PurchaseLine."Document No.", PurchaseLine."Line No.");

        PurchaseLine.TestField("Currency Code", PurchaseHeader."Currency Code");
        PurchaseLine.TestField("Non-Deductible VAT %", 0);
        PurchaseLine.TestField("Non-Deductible VAT Amount", 0);
        PurchaseLine.TestField("Non-Ded. VAT Rate State", PurchaseLine."Non-Ded. VAT Rate State"::Explicit);
    end;

    [Test]
    procedure PurchaseCurrencyRecreationPreservesAutomaticSnapshots()
    var
        VATPostingSetup: Record "VAT Posting Setup";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        OtherPurchaseLine: Record "Purchase Line";
        NonDeductibleVAT: Codeunit "Non-Deductible VAT";
    begin
        // [SCENARIO] Currency recreation retains multiple automatic snapshots without introducing a transient mixed-rate error.
        CreateFixedRatePurchaseContext(PurchaseHeader, PurchaseLine, VATPostingSetup);
        NonDeductibleVAT.InitializeNonDeductibleVATRate(PurchaseLine);
        PurchaseLine.Modify(true);
        LibraryPurchase.CreatePurchaseLine(OtherPurchaseLine, PurchaseHeader, PurchaseLine.Type, PurchaseLine."No.", 1);
        NonDeductibleVAT.InitializeNonDeductibleVATRate(OtherPurchaseLine);
        OtherPurchaseLine.Modify(true);
        VATPostingSetup.Validate("Non-Deductible VAT %", 80);
        VATPostingSetup.Modify(true);
        PurchaseHeader.SetHideValidationDialog(true);

        PurchaseHeader.Validate(
            "Currency Code", LibraryERM.CreateCurrencyWithExchangeRate(PurchaseHeader."Posting Date", 2, 2));

        PurchaseLine.SetRange("Document Type", PurchaseHeader."Document Type");
        PurchaseLine.SetRange("Document No.", PurchaseHeader."No.");
        Assert.RecordCount(PurchaseLine, 2);
        PurchaseLine.FindSet();
        repeat
            PurchaseLine.TestField("Currency Code", PurchaseHeader."Currency Code");
            PurchaseLine.TestField("Non-Deductible VAT %", 50);
            PurchaseLine.TestField("Non-Ded. VAT Rate State", PurchaseLine."Non-Ded. VAT Rate State"::Automatic);
        until PurchaseLine.Next() = 0;
    end;

    [Test]
    procedure UninitializedPurchaseRetainsLegacyRefresh()
    var
        VATPostingSetup: Record "VAT Posting Setup";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        GLAccount: Record "G/L Account";
    begin
        // [SCENARIO] Deployment neither activates an account default nor treats an old zero as a captured override.
        CreateFixedRatePurchaseContext(PurchaseHeader, PurchaseLine, VATPostingSetup);
        GLAccount.Get(PurchaseLine."No.");
        GLAccount.Validate("Use Non-Ded. VAT Default", true);
        GLAccount.Validate("Default Non-Deductible VAT %", 60);
        GLAccount.Modify(true);
        PurchaseLine.Validate("Non-Deductible VAT %", 0);
        VATPostingSetup.Validate("Non-Deductible VAT %", 80);
        VATPostingSetup.Modify(true);

        PurchaseLine.Validate("VAT Prod. Posting Group");

        PurchaseLine.TestField("Non-Deductible VAT %", 80);
        PurchaseLine.TestField("Non-Ded. VAT Rate State", PurchaseLine."Non-Ded. VAT Rate State"::Uninitialized);
    end;

    [Test]
    procedure PurchaseAutomaticRateClearsDisallowedContext()
    var
        VATPostingSetup: Record "VAT Posting Setup";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        NonDeductibleVAT: Codeunit "Non-Deductible VAT";
    begin
        // [SCENARIO] Refresh to a disallowed context clears both current and stale prepayment non-deductible amounts.
        CreateFixedRatePurchaseContext(PurchaseHeader, PurchaseLine, VATPostingSetup);
        NonDeductibleVAT.InitializeNonDeductibleVATRate(PurchaseLine);
        PurchaseLine."Non-Deductible VAT Diff." := 0.01;
        PurchaseLine."Prepmt. Non-Deduct. VAT Base" := 5;
        PurchaseLine."Prepmt. Non-Deduct. VAT Amount" := 1;
        VATPostingSetup.Validate("Allow Non-Deductible VAT", VATPostingSetup."Allow Non-Deductible VAT"::"Do Not Allow");
        VATPostingSetup.Modify(true);

        PurchaseLine.Validate("VAT Prod. Posting Group");

        PurchaseLine.TestField("Non-Deductible VAT %", 0);
        PurchaseLine.TestField("Non-Deductible VAT Base", 0);
        PurchaseLine.TestField("Non-Deductible VAT Amount", 0);
        PurchaseLine.TestField("Non-Deductible VAT Diff.", 0);
        PurchaseLine.TestField("Prepmt. Non-Deduct. VAT Base", 0);
        PurchaseLine.TestField("Prepmt. Non-Deduct. VAT Amount", 0);
        PurchaseLine.TestField("Non-Ded. VAT Rate State", PurchaseLine."Non-Ded. VAT Rate State"::Automatic);
    end;

    [Test]
    procedure PurchaseExplicitRateRejectsIneligibleContext()
    var
        VATPostingSetup: Record "VAT Posting Setup";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        NonDeductibleVAT: Codeunit "Non-Deductible VAT";
    begin
        // [SCENARIO] A VAT-context change cannot silently discard an explicit purchase-line rate.
        CreateFixedRatePurchaseContext(PurchaseHeader, PurchaseLine, VATPostingSetup);
        NonDeductibleVAT.SetExplicitNonDeductibleVATRate(PurchaseLine, 25);
        VATPostingSetup.Validate("Allow Non-Deductible VAT", VATPostingSetup."Allow Non-Deductible VAT"::"Do Not Allow");
        VATPostingSetup.Modify(true);

        asserterror PurchaseLine.Validate("VAT Prod. Posting Group");

        Assert.ExpectedError(NonDeductibleVATRateNotAllowedErr);
        PurchaseLine.TestField("Non-Deductible VAT %", 25);
        PurchaseLine.TestField("Non-Ded. VAT Rate State", PurchaseLine."Non-Ded. VAT Rate State"::Explicit);
    end;

    [Test]
    procedure PurchaseClearingResetsCapturedIntent()
    var
        VATPostingSetup: Record "VAT Posting Setup";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        NonDeductibleVAT: Codeunit "Non-Deductible VAT";
        AccountNo: Code[20];
    begin
        // [SCENARIO] Clearing No. or changing Type resets rate intent, while selecting another number remains opt-in.
        CreateFixedRatePurchaseContext(PurchaseHeader, PurchaseLine, VATPostingSetup);
        AccountNo := PurchaseLine."No.";
        NonDeductibleVAT.SetExplicitNonDeductibleVATRate(PurchaseLine, 25);

        PurchaseLine.Validate("No.", '');

        PurchaseLine.TestField("Non-Deductible VAT %", 0);
        PurchaseLine.TestField("Non-Deductible VAT Amount", 0);
        PurchaseLine.TestField("Non-Ded. VAT Rate State", PurchaseLine."Non-Ded. VAT Rate State"::Automatic);

        PurchaseLine.Validate("No.", AccountNo);
        PurchaseLine.TestField("Non-Deductible VAT %", 50);
        PurchaseLine.TestField("Non-Ded. VAT Rate State", PurchaseLine."Non-Ded. VAT Rate State"::Automatic);
        PurchaseLine.Validate(Type, PurchaseLine.Type::Item);
        PurchaseLine.TestField("No.", '');
        PurchaseLine.TestField("Non-Deductible VAT %", 0);
        PurchaseLine.TestField("Non-Ded. VAT Rate State", PurchaseLine."Non-Ded. VAT Rate State"::Automatic);
    end;

    [Test]
    procedure CapturedPurchaseRateKeepsMixedRateRestriction()
    var
        VATPostingSetup: Record "VAT Posting Setup";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        OtherPurchaseLine: Record "Purchase Line";
        NonDeductibleVAT: Codeunit "Non-Deductible VAT";
    begin
        // [SCENARIO] Opting in cannot bypass the existing same-VAT-identifier rate restriction.
        CreateFixedRatePurchaseContext(PurchaseHeader, PurchaseLine, VATPostingSetup);
        LibraryPurchase.CreatePurchaseLine(OtherPurchaseLine, PurchaseHeader, PurchaseLine.Type, PurchaseLine."No.", 1);
        NonDeductibleVAT.InitializeNonDeductibleVATRate(PurchaseLine);

        asserterror NonDeductibleVAT.SetExplicitNonDeductibleVATRate(PurchaseLine, 25);

        Assert.ExpectedError(
            StrSubstNo(DifferentNonDedVATRatesSameVATIdentifierErr, VATPostingSetup."VAT Bus. Posting Group", VATPostingSetup."VAT Prod. Posting Group"));
    end;

    [Test]
    procedure PurchaseRateGroupsKeepExplicitZeroSeparate()
    var
        PurchaseHeader: Record "Purchase Header";
        TempPurchaseLine: Record "Purchase Line" temporary;
        TempVATAmountLine: Record "VAT Amount Line";
        TempNonDedVATGroup: Record "Non-Ded. VAT Group";
    begin
        // [SCENARIO] The internal paired-buffer calculation supports F11 without relaxing document validation.
        CreatePurchaseRateGroupFixture(PurchaseHeader, TempPurchaseLine, 100, false);

        TempPurchaseLine.CalcVATAmountLines(0, PurchaseHeader, TempPurchaseLine, TempVATAmountLine, TempNonDedVATGroup);

        Assert.AreEqual(1, TempVATAmountLine.Count(), 'The public tax envelope retains its existing key.');
        Assert.AreEqual(2, TempNonDedVATGroup.Count(), 'Captured zero and fifty percent require different groups.');
        TempVATAmountLine.FindFirst();
        TempVATAmountLine.TestField("VAT Base", 200);
        TempVATAmountLine.TestField("VAT Amount", 40);
        TempVATAmountLine.TestField("Non-Deductible VAT Base", 50);
        TempVATAmountLine.TestField("Non-Deductible VAT Amount", 10);
        TempVATAmountLine.TestField("Deductible VAT Base", 150);
        TempVATAmountLine.TestField("Deductible VAT Amount", 30);
        TempNonDedVATGroup.SetRange("Captured Rate", 0);
        TempNonDedVATGroup.FindFirst();
        TempNonDedVATGroup.TestField(Captured, true);
        TempNonDedVATGroup.TestField("Non-Deductible VAT Amount", 0);
    end;

    [Test]
    procedure PurchaseRateGroupsNormalizeAuthorityButNotLegacy()
    var
        PurchaseHeader: Record "Purchase Header";
        TempPurchaseLine: Record "Purchase Line" temporary;
        TempVATAmountLine: Record "VAT Amount Line";
        TempNonDedVATGroup: Record "Non-Ded. VAT Group";
    begin
        // [SCENARIO] Automatic and Explicit at the same rate combine, while legacy zero stays distinct from captured zero.
        CreatePurchaseRateGroupFixture(PurchaseHeader, TempPurchaseLine, 100, false);
        TempPurchaseLine.FindLast();
        TempPurchaseLine."Line No." += 10000;
        TempPurchaseLine."Non-Ded. VAT Rate State" := TempPurchaseLine."Non-Ded. VAT Rate State"::Automatic;
        TempPurchaseLine.Insert();
        TempPurchaseLine."Line No." += 10000;
        TempPurchaseLine."Non-Ded. VAT Rate State" := TempPurchaseLine."Non-Ded. VAT Rate State"::Uninitialized;
        TempPurchaseLine."Non-Deductible VAT %" := 0;
        TempPurchaseLine."Non-Deductible VAT Base" := 0;
        TempPurchaseLine."Non-Deductible VAT Amount" := 0;
        TempPurchaseLine.Insert();

        TempPurchaseLine.CalcVATAmountLines(0, PurchaseHeader, TempPurchaseLine, TempVATAmountLine, TempNonDedVATGroup);

        Assert.AreEqual(3, TempNonDedVATGroup.Count(), 'Authority is normalized only inside captured groups.');
        TempNonDedVATGroup.SetRange(Captured, true);
        TempNonDedVATGroup.SetRange("Captured Rate", 50);
        TempNonDedVATGroup.FindFirst();
        TempNonDedVATGroup.TestField("VAT Base", 200);
        TempNonDedVATGroup.TestField("Non-Deductible VAT Amount", 20);
        TempPurchaseLine.FindLast();
        TempPurchaseLine.TestField("Non-Ded. VAT Rate State", TempPurchaseLine."Non-Ded. VAT Rate State"::Uninitialized);
    end;

    [Test]
    procedure PurchaseRateGroupsConserveHalfCentEnvelope()
    var
        PurchaseHeader: Record "Purchase Header";
        TempPurchaseLine: Record "Purchase Line" temporary;
        TempOtherPurchaseLine: Record "Purchase Line" temporary;
        TempVATAmountLine: Record "VAT Amount Line";
        TempOtherVATAmountLine: Record "VAT Amount Line";
        TempNonDedVATGroup: Record "Non-Ded. VAT Group";
        TempOtherNonDedVATGroup: Record "Non-Ded. VAT Group";
    begin
        // [SCENARIO] Independent group rounding cannot increase full VAT; correction ownership does not follow source order.
        CreatePurchaseRateGroupFixture(PurchaseHeader, TempPurchaseLine, 0.03, false);
        TempPurchaseLine.FindSet();
        repeat
            TempOtherPurchaseLine := TempPurchaseLine;
            TempOtherPurchaseLine."Line No." := 100000 - TempPurchaseLine."Line No.";
            TempOtherPurchaseLine.Insert();
        until TempPurchaseLine.Next() = 0;

        TempPurchaseLine.CalcVATAmountLines(0, PurchaseHeader, TempPurchaseLine, TempVATAmountLine, TempNonDedVATGroup);
        TempOtherPurchaseLine.CalcVATAmountLines(0, PurchaseHeader, TempOtherPurchaseLine, TempOtherVATAmountLine, TempOtherNonDedVATGroup);

        TempVATAmountLine.FindFirst();
        TempVATAmountLine.TestField("VAT Amount", 0.01);
        TempNonDedVATGroup.FindSet();
        repeat
            TempOtherNonDedVATGroup.Get(
                TempNonDedVATGroup."VAT Identifier", TempNonDedVATGroup."VAT Calculation Type", TempNonDedVATGroup."Tax Group Code",
                TempNonDedVATGroup."Use Tax", TempNonDedVATGroup.Positive, TempNonDedVATGroup.Captured, TempNonDedVATGroup."Captured Rate");
            TempOtherNonDedVATGroup.TestField("VAT Amount", TempNonDedVATGroup."VAT Amount");
            TempOtherNonDedVATGroup.TestField("Non-Deductible VAT Amount", TempNonDedVATGroup."Non-Deductible VAT Amount");
        until TempNonDedVATGroup.Next() = 0;
        TempOtherVATAmountLine.FindFirst();
        TempOtherVATAmountLine.TestField("VAT Amount", TempVATAmountLine."VAT Amount");
    end;

    [Test]
    procedure PurchaseRateGroupsPreserveSignedTaxCarry()
    var
        PurchaseHeader: Record "Purchase Header";
        TempPurchaseLine: Record "Purchase Line" temporary;
        TempVATAmountLine: Record "VAT Amount Line";
        TempNonDedVATGroup: Record "Non-Ded. VAT Group";
    begin
        // [SCENARIO] The negative-to-positive full-tax carry remains outside the rate-specific ND allocation.
        CreatePurchaseRateGroupFixture(PurchaseHeader, TempPurchaseLine, 0.03, false);
        TempPurchaseLine.FindFirst();
        TempPurchaseLine."Line No." += 20000;
        TempPurchaseLine."Line Amount" := -0.03;
        TempPurchaseLine."Direct Unit Cost" := -0.03;
        TempPurchaseLine.Amount := -0.03;
        TempPurchaseLine."VAT Base Amount" := -0.03;
        TempPurchaseLine."Amount Including VAT" := -0.04;
        TempPurchaseLine.Insert();

        TempPurchaseLine.CalcVATAmountLines(0, PurchaseHeader, TempPurchaseLine, TempVATAmountLine, TempNonDedVATGroup);

        TempVATAmountLine.SetRange(Positive, false);
        TempVATAmountLine.FindFirst();
        TempVATAmountLine.TestField("VAT Amount", -0.01);
        TempVATAmountLine.SetRange(Positive, true);
        TempVATAmountLine.FindFirst();
        TempVATAmountLine.TestField("VAT Amount", 0.02);
        TempNonDedVATGroup.SetRange(Positive, true);
        TempNonDedVATGroup.SetRange("Captured Rate", 50);
        TempNonDedVATGroup.FindFirst();
        TempNonDedVATGroup.TestField("Non-Deductible VAT Amount", 0.01);
    end;

    [Test]
    procedure PurchaseRateGroupsRedistributeOnlyTheirSplit()
    var
        PurchaseHeader: Record "Purchase Header";
        TempPurchaseLine: Record "Purchase Line" temporary;
        TempVATAmountLine: Record "VAT Amount Line";
        TempNonDedVATGroup: Record "Non-Ded. VAT Group";
        OriginalFilters: Text;
    begin
        // [SCENARIO] Group-specific ND amounts and bases reach the source lines without losing filters or authority.
        CreatePurchaseRateGroupFixture(PurchaseHeader, TempPurchaseLine, 100, false);
        TempPurchaseLine.CalcVATAmountLines(0, PurchaseHeader, TempPurchaseLine, TempVATAmountLine, TempNonDedVATGroup);
        OriginalFilters := TempPurchaseLine.GetFilters();

        TempPurchaseLine.UpdateVATOnLines(0, PurchaseHeader, TempPurchaseLine, TempVATAmountLine, TempNonDedVATGroup);

        Assert.AreEqual(OriginalFilters, TempPurchaseLine.GetFilters(), 'Redistribution must preserve source filters.');
        TempPurchaseLine.FindFirst();
        TempPurchaseLine.TestField("Non-Deductible VAT Base", 0);
        TempPurchaseLine.TestField("Non-Deductible VAT Amount", 0);
        TempPurchaseLine.TestField("Non-Ded. VAT Rate State", TempPurchaseLine."Non-Ded. VAT Rate State"::Explicit);
        TempPurchaseLine.FindLast();
        TempPurchaseLine.TestField("Non-Deductible VAT Base", 50);
        TempPurchaseLine.TestField("Non-Deductible VAT Amount", 10);
    end;

    [Test]
    procedure PurchaseRateGroupsPreserveDiscountsAndDifferences()
    var
        PurchaseHeader: Record "Purchase Header";
        TempPurchaseLine: Record "Purchase Line" temporary;
        TempVATAmountLine: Record "VAT Amount Line";
        TempNonDedVATGroup: Record "Non-Ded. VAT Group";
    begin
        // [SCENARIO] Discount and difference amounts stay with the selected rate group during redistribution.
        CreatePurchaseRateGroupFixture(PurchaseHeader, TempPurchaseLine, 100, false);
        TempPurchaseLine.FindLast();
        TempPurchaseLine."Inv. Discount Amount" := 10;
        TempPurchaseLine."VAT Difference" := 0.02;
        TempPurchaseLine."Non-Deductible VAT Diff." := 0.01;
        TempPurchaseLine.Amount := 90;
        TempPurchaseLine."Amount Including VAT" := 108.02;
        TempPurchaseLine.Modify();
        TempPurchaseLine.CalcVATAmountLines(0, PurchaseHeader, TempPurchaseLine, TempVATAmountLine, TempNonDedVATGroup);

        TempPurchaseLine.UpdateVATOnLines(0, PurchaseHeader, TempPurchaseLine, TempVATAmountLine, TempNonDedVATGroup);

        TempPurchaseLine.FindFirst();
        TempPurchaseLine.TestField("Inv. Discount Amount", 0);
        TempPurchaseLine.TestField("Non-Deductible VAT Amount", 0);
        TempPurchaseLine.FindLast();
        TempPurchaseLine.TestField("Inv. Discount Amount", 10);
        TempPurchaseLine.TestField("VAT Difference", 0.02);
        TempPurchaseLine.TestField("Non-Deductible VAT Diff.", 0.01);
        TempPurchaseLine.TestField("Non-Deductible VAT Base", 45);
        TempPurchaseLine.TestField("Non-Deductible VAT Amount", 9.01);
    end;

    [Test]
    procedure PurchaseRateGroupsUseAdjustedTaxableBase()
    var
        PurchaseHeader: Record "Purchase Header";
        TempPurchaseLine: Record "Purchase Line" temporary;
        TempVATAmountLine: Record "VAT Amount Line";
        TempNonDedVATGroup: Record "Non-Ded. VAT Group";
    begin
        // [SCENARIO] F13's taxable base adjustment is not another invoice discount or the unadjusted tax-envelope base.
        CreatePurchaseRateGroupFixture(PurchaseHeader, TempPurchaseLine, 100, false);
        PurchaseHeader."VAT Base Discount %" := 2;
        PurchaseHeader.Modify();
        TempPurchaseLine.FindSet();
        repeat
            TempPurchaseLine."VAT Base Amount" := 98;
            TempPurchaseLine."Amount Including VAT" := 119.6;
            TempPurchaseLine.Modify();
        until TempPurchaseLine.Next() = 0;
        TempPurchaseLine.CalcVATAmountLines(0, PurchaseHeader, TempPurchaseLine, TempVATAmountLine, TempNonDedVATGroup);

        TempPurchaseLine.UpdateVATOnLines(0, PurchaseHeader, TempPurchaseLine, TempVATAmountLine, TempNonDedVATGroup);

        TempVATAmountLine.FindFirst();
        TempVATAmountLine.TestField("VAT Base", 200);
        TempVATAmountLine.TestField("VAT Amount", 39.2);
        TempNonDedVATGroup.SetRange("Captured Rate", 50);
        TempNonDedVATGroup.FindFirst();
        TempNonDedVATGroup.TestField("Taxable Base", 98);
        TempNonDedVATGroup.TestField("Non-Deductible VAT Base", 49);
        TempNonDedVATGroup.TestField("Deductible VAT Base", 49);
        TempPurchaseLine.FindLast();
        TempPurchaseLine.TestField("VAT Base Amount", 98);
        TempPurchaseLine.TestField("Non-Deductible VAT Base", 49);
        TempPurchaseLine.TestField("Non-Deductible VAT Amount", 9.8);
    end;

    [Test]
    procedure PurchaseRateGroupsUsePartialInvoiceQuantities()
    var
        PurchaseHeader: Record "Purchase Header";
        TempPurchaseLine: Record "Purchase Line" temporary;
        TempVATAmountLine: Record "VAT Amount Line";
        TempNonDedVATGroup: Record "Non-Ded. VAT Group";
    begin
        // [SCENARIO] The invoicing scope allocates only selected quantities and does not consume a different rate's share.
        CreatePurchaseRateGroupFixture(PurchaseHeader, TempPurchaseLine, 100, false);
        PurchaseHeader.Receive := true;
        TempPurchaseLine.FindSet();
        repeat
            TempPurchaseLine."Qty. to Invoice" := 0.5;
            TempPurchaseLine."Qty. to Invoice (Base)" := 0.5;
            TempPurchaseLine.Modify();
        until TempPurchaseLine.Next() = 0;
        TempPurchaseLine.CalcVATAmountLines(1, PurchaseHeader, TempPurchaseLine, TempVATAmountLine, TempNonDedVATGroup);

        TempPurchaseLine.UpdateVATOnLines(1, PurchaseHeader, TempPurchaseLine, TempVATAmountLine, TempNonDedVATGroup);

        TempVATAmountLine.FindFirst();
        TempVATAmountLine.TestField("VAT Base", 100);
        TempVATAmountLine.TestField("VAT Amount", 20);
        TempPurchaseLine.FindFirst();
        TempPurchaseLine.TestField("Non-Deductible VAT Base", 0);
        TempPurchaseLine.TestField("Non-Deductible VAT Amount", 0);
        TempPurchaseLine.FindLast();
        TempPurchaseLine.TestField("Non-Deductible VAT Base", 25);
        TempPurchaseLine.TestField("Non-Deductible VAT Amount", 5);
        TempPurchaseLine.TestField(Amount, 100);
    end;

    [Test]
    procedure PurchaseRateGroupsRejectChangedScopeAndSource()
    var
        PurchaseHeader: Record "Purchase Header";
        TempPurchaseLine: Record "Purchase Line" temporary;
        TempVATAmountLine: Record "VAT Amount Line";
        TempNonDedVATGroup: Record "Non-Ded. VAT Group";
    begin
        // [SCENARIO] Wrong quantity scopes and stale source amounts are rejected before redistribution.
        CreatePurchaseRateGroupFixture(PurchaseHeader, TempPurchaseLine, 100, false);
        TempPurchaseLine.CalcVATAmountLines(0, PurchaseHeader, TempPurchaseLine, TempVATAmountLine, TempNonDedVATGroup);

        asserterror TempPurchaseLine.UpdateVATOnLines(1, PurchaseHeader, TempPurchaseLine, TempVATAmountLine, TempNonDedVATGroup);
        Assert.ExpectedError('do not match the purchase calculation scope');
        TempPurchaseLine.FindFirst();
        TempPurchaseLine."Line Amount" := 90;
        TempPurchaseLine.Modify();

        asserterror TempPurchaseLine.UpdateVATOnLines(0, PurchaseHeader, TempPurchaseLine, TempVATAmountLine, TempNonDedVATGroup);
        Assert.ExpectedError('purchase lines changed');
        TempPurchaseLine.FindLast();
        TempPurchaseLine.TestField("Line Amount", 100);
    end;

    [Test]
    procedure PurchaseRateGroupsRejectGeneralDifferenceEdits()
    var
        PurchaseHeader: Record "Purchase Header";
        TempPurchaseLine: Record "Purchase Line" temporary;
        TempVATAmountLine: Record "VAT Amount Line";
        TempNonDedVATGroup: Record "Non-Ded. VAT Group";
    begin
        // [SCENARIO] General difference editing stays gated until statistics can update the complete group contract.
        CreatePurchaseRateGroupFixture(PurchaseHeader, TempPurchaseLine, 100, false);
        TempPurchaseLine.CalcVATAmountLines(0, PurchaseHeader, TempPurchaseLine, TempVATAmountLine, TempNonDedVATGroup);
        TempPurchaseLine.FindFirst();
        TempPurchaseLine."Non-Deductible VAT Base" := 777;
        TempPurchaseLine.Modify();
        TempNonDedVATGroup.FindLast();
        TempNonDedVATGroup."VAT Difference" := 0.01;
        TempNonDedVATGroup.Modify();

        asserterror TempPurchaseLine.UpdateVATOnLines(0, PurchaseHeader, TempPurchaseLine, TempVATAmountLine, TempNonDedVATGroup);

        Assert.ExpectedError('Use the explicit non-deductible VAT group editing operations');
        TempPurchaseLine.FindFirst();
        TempPurchaseLine.TestField("Non-Deductible VAT Base", 777);
    end;

    [Test]
    procedure GroupEditsPersistVATAndNonDeductibleDifferences()
    var
        PurchaseHeader: Record "Purchase Header";
        TempPurchaseLine: Record "Purchase Line" temporary;
        TempVATAmountLine: Record "VAT Amount Line";
        TempNonDedVATGroup: Record "Non-Ded. VAT Group";
        TempCopiedVATAmountLine: Record "VAT Amount Line";
        TempCopiedNonDedVATGroup: Record "Non-Ded. VAT Group";
        NonDedVATGroupMgt: Codeunit "Non-Ded. VAT Group Mgt.";
        OriginalFilters: Text;
    begin
        // [SCENARIO] Explicit group edits persist both differences and return a reusable, reconciled statistics pair.
        CreateGroupEditFixture(PurchaseHeader, TempPurchaseLine, 100, false);
        OriginalFilters := TempPurchaseLine.GetFilters();
        NonDedVATGroupMgt.CalculateStatistics(PurchaseHeader, TempPurchaseLine, 0, TempVATAmountLine, TempNonDedVATGroup);
        TempNonDedVATGroup.FindLast();

        NonDedVATGroupMgt.UpdateVATAmount(PurchaseHeader, TempPurchaseLine, 0, TempVATAmountLine, TempNonDedVATGroup, 20.02);

        TempNonDedVATGroup.TestField("VAT Difference", 0.02);
        TempNonDedVATGroup.TestField("Non-Deductible VAT Diff.", 0.01);
        TempNonDedVATGroup.TestField("Source VAT Difference", 0.02);
        TempPurchaseLine.FindLast();
        TempPurchaseLine.TestField("VAT Difference", 0.02);
        TempPurchaseLine.TestField("Non-Deductible VAT Diff.", 0.01);
        TempPurchaseLine.TestField("Amount Including VAT", 120.02);

        NonDedVATGroupMgt.UpdateNonDeductibleVATAmount(PurchaseHeader, TempPurchaseLine, 0, TempVATAmountLine, TempNonDedVATGroup, 10.02);

        TempNonDedVATGroup.TestField("Non-Deductible VAT Amount", 10.02);
        TempNonDedVATGroup.TestField("Source Non-Ded. VAT Diff.", 0.02);
        TempNonDedVATGroup.TestField(Modified, false);
        TempPurchaseLine.FindLast();
        TempPurchaseLine.TestField("Non-Deductible VAT Amount", 10.02);
        TempPurchaseLine.TestField("Non-Deductible VAT Diff.", 0.02);
        TempPurchaseLine.TestField("Non-Ded. VAT Rate State", TempPurchaseLine."Non-Ded. VAT Rate State"::Explicit);
        TempPurchaseLine.FindFirst();
        TempPurchaseLine.TestField("VAT Difference", 0);
        TempPurchaseLine.TestField("Non-Deductible VAT Amount", 0);
        TempPurchaseLine.TestField("Amount Including VAT", 120);
        Assert.AreEqual(OriginalFilters, TempPurchaseLine.GetFilters(), 'Editing must preserve caller filters.');
        TempVATAmountLine.FindFirst();
        TempVATAmountLine.TestField("VAT Amount", 40.02);
        TempVATAmountLine.TestField("Non-Deductible VAT Amount", 10.02);
        TempVATAmountLine.TestField("Deductible VAT Amount", 30);
        NonDedVATGroupMgt.CopyStatistics(PurchaseHeader, 0, TempVATAmountLine, TempNonDedVATGroup, TempCopiedVATAmountLine, TempCopiedNonDedVATGroup);
        Assert.AreEqual(2, TempCopiedNonDedVATGroup.Count(), 'Applied edits retain both rate groups.');
    end;

    [Test]
    procedure GroupEditsRetainSignedVATInclusiveTotals()
    var
        PurchaseHeader: Record "Purchase Header";
        TempPurchaseLine: Record "Purchase Line" temporary;
        TempVATAmountLine: Record "VAT Amount Line";
        TempNonDedVATGroup: Record "Non-Ded. VAT Group";
        NonDedVATGroupMgt: Codeunit "Non-Ded. VAT Group Mgt.";
    begin
        // [SCENARIO] A negative VAT-inclusive correction changes only its own base and preserves gross amounts.
        CreateGroupEditFixture(PurchaseHeader, TempPurchaseLine, -120, true);
        NonDedVATGroupMgt.CalculateStatistics(PurchaseHeader, TempPurchaseLine, 0, TempVATAmountLine, TempNonDedVATGroup);
        TempNonDedVATGroup.FindLast();

        NonDedVATGroupMgt.UpdateVATAmount(PurchaseHeader, TempPurchaseLine, 0, TempVATAmountLine, TempNonDedVATGroup, -20.02);

        TempNonDedVATGroup.TestField("VAT Base", -99.98);
        TempNonDedVATGroup.TestField("Non-Deductible VAT Base", -49.99);
        TempNonDedVATGroup.TestField("Non-Deductible VAT Amount", -10.01);
        TempPurchaseLine.FindLast();
        TempPurchaseLine.TestField(Amount, -99.98);
        TempPurchaseLine.TestField("Amount Including VAT", -120);
        TempPurchaseLine.TestField("VAT Difference", -0.02);
        TempPurchaseLine.TestField("Non-Deductible VAT Diff.", -0.01);
        TempPurchaseLine.FindFirst();
        TempPurchaseLine.TestField(Amount, -100);
        TempVATAmountLine.FindFirst();
        TempVATAmountLine.TestField("VAT Base", -199.98);
        TempVATAmountLine.TestField("VAT Amount", -40.02);
        TempVATAmountLine.TestField("Amount Including VAT", -240);
    end;

    [Test]
    procedure GroupInvoiceDiscountResetsOnlySelectedDifferences()
    var
        PurchaseHeader: Record "Purchase Header";
        TempPurchaseLine: Record "Purchase Line" temporary;
        TempVATAmountLine: Record "VAT Amount Line";
        TempNonDedVATGroup: Record "Non-Ded. VAT Group";
        NonDedVATGroupMgt: Codeunit "Non-Ded. VAT Group Mgt.";
    begin
        // [SCENARIO] Discount editing recalculates the full-tax envelope and clears only the edited group's differences.
        CreateGroupEditFixture(PurchaseHeader, TempPurchaseLine, 100, false);
        NonDedVATGroupMgt.CalculateStatistics(PurchaseHeader, TempPurchaseLine, 0, TempVATAmountLine, TempNonDedVATGroup);
        TempNonDedVATGroup.FindFirst();
        NonDedVATGroupMgt.UpdateVATAmount(PurchaseHeader, TempPurchaseLine, 0, TempVATAmountLine, TempNonDedVATGroup, 20.02);
        TempNonDedVATGroup.FindLast();
        NonDedVATGroupMgt.UpdateVATAmount(PurchaseHeader, TempPurchaseLine, 0, TempVATAmountLine, TempNonDedVATGroup, 20.02);

        NonDedVATGroupMgt.UpdateInvoiceDiscountAmount(PurchaseHeader, TempPurchaseLine, 0, TempVATAmountLine, TempNonDedVATGroup, 10);

        TempNonDedVATGroup.TestField("VAT Amount", 18);
        TempNonDedVATGroup.TestField("Non-Deductible VAT Amount", 9);
        TempNonDedVATGroup.TestField("Source Invoice Discount", 10);
        TempPurchaseLine.FindLast();
        TempPurchaseLine.TestField("Inv. Discount Amount", 10);
        TempPurchaseLine.TestField("VAT Difference", 0);
        TempPurchaseLine.TestField("Non-Deductible VAT Diff.", 0);
        TempPurchaseLine.TestField("Non-Deductible VAT Base", 45);
        TempPurchaseLine.TestField("Non-Deductible VAT Amount", 9);
        TempPurchaseLine.FindFirst();
        TempPurchaseLine.TestField("VAT Difference", 0.02);
        TempPurchaseLine.TestField("Inv. Discount Amount", 0);
        TempVATAmountLine.FindFirst();
        TempVATAmountLine.TestField("VAT Base", 190);
        TempVATAmountLine.TestField("VAT Amount", 38.02);
        TempVATAmountLine.TestField("VAT Difference", 0.02);
    end;

    [Test]
    procedure GroupDiscountKeepsFullTaxRoundingOutsideRateSplits()
    var
        PurchaseHeader: Record "Purchase Header";
        TempPurchaseLine: Record "Purchase Line" temporary;
        TempVATAmountLine: Record "VAT Amount Line";
        TempNonDedVATGroup: Record "Non-Ded. VAT Group";
        NonDedVATGroupMgt: Codeunit "Non-Ded. VAT Group Mgt.";
    begin
        // [SCENARIO] Discounting a half-cent group reuses full-envelope rounding, not separately rounded full VAT per rate.
        CreateGroupEditFixture(PurchaseHeader, TempPurchaseLine, 0.03, false);
        NonDedVATGroupMgt.CalculateStatistics(PurchaseHeader, TempPurchaseLine, 0, TempVATAmountLine, TempNonDedVATGroup);
        TempNonDedVATGroup.FindLast();

        NonDedVATGroupMgt.UpdateInvoiceDiscountAmount(PurchaseHeader, TempPurchaseLine, 0, TempVATAmountLine, TempNonDedVATGroup, 0.01);

        TempVATAmountLine.FindFirst();
        TempVATAmountLine.TestField("VAT Base", 0.05);
        TempVATAmountLine.TestField("VAT Amount", 0.01);
        TempVATAmountLine.TestField("Non-Deductible VAT Amount", 0);
        TempNonDedVATGroup.TestField("VAT Amount", 0);
        TempPurchaseLine.FindLast();
        TempPurchaseLine.TestField("Inv. Discount Amount", 0.01);
        TempPurchaseLine.TestField("Non-Deductible VAT Amount", 0);
    end;

    [Test]
    procedure GroupEditsUseCurrencyPrecisionForVATSplit()
    var
        PurchaseHeader: Record "Purchase Header";
        TempPurchaseLine: Record "Purchase Line" temporary;
        Currency: Record Currency;
        TempVATAmountLine: Record "VAT Amount Line";
        TempNonDedVATGroup: Record "Non-Ded. VAT Group";
        NonDedVATGroupMgt: Codeunit "Non-Ded. VAT Group Mgt.";
    begin
        // [SCENARIO] Group VAT edits use the document precision, including three-decimal currencies.
        CreateGroupEditFixture(PurchaseHeader, TempPurchaseLine, 100, false);
        Currency.Get(LibraryERM.CreateCurrencyWithExchangeRate(PurchaseHeader."Posting Date", 1, 1));
        Currency."Amount Rounding Precision" := 0.001;
        Currency."Max. VAT Difference Allowed" := 0.1;
        Currency."VAT Rounding Type" := Currency."VAT Rounding Type"::Nearest;
        Currency.Modify();
        PurchaseHeader."Currency Code" := Currency.Code;
        PurchaseHeader."Currency Factor" := 1;
        PurchaseHeader.Modify();
        TempPurchaseLine.ModifyAll("Currency Code", Currency.Code);
        NonDedVATGroupMgt.CalculateStatistics(PurchaseHeader, TempPurchaseLine, 0, TempVATAmountLine, TempNonDedVATGroup);
        TempNonDedVATGroup.FindLast();

        NonDedVATGroupMgt.UpdateVATAmount(PurchaseHeader, TempPurchaseLine, 0, TempVATAmountLine, TempNonDedVATGroup, 20.002);

        TempNonDedVATGroup.TestField("Non-Deductible VAT Amount", 10.001);
        TempPurchaseLine.FindLast();
        TempPurchaseLine.TestField("VAT Difference", 0.002);
        TempPurchaseLine.TestField("Non-Deductible VAT Diff.", 0.001);
        TempPurchaseLine.TestField("Non-Deductible VAT Amount", 10.001);
        asserterror NonDedVATGroupMgt.UpdateVATAmount(PurchaseHeader, TempPurchaseLine, 0, TempVATAmountLine, TempNonDedVATGroup, 20.0025);
        Assert.ExpectedError('currency amount rounding precision');
        TempNonDedVATGroup.TestField("VAT Amount", 20.002);
    end;

    [Test]
    procedure GroupEditsUpdatePartialInvoicingAmounts()
    var
        PurchaseHeader: Record "Purchase Header";
        TempPurchaseLine: Record "Purchase Line" temporary;
        TempVATAmountLine: Record "VAT Amount Line";
        TempNonDedVATGroup: Record "Non-Ded. VAT Group";
        NonDedVATGroupMgt: Codeunit "Non-Ded. VAT Group Mgt.";
    begin
        // [SCENARIO] An invoicing edit refreshes the selected quantity's ND amount without replacing full-line amounts.
        CreateGroupEditFixture(PurchaseHeader, TempPurchaseLine, 100, false);
        PurchaseHeader.Receive := true;
        PurchaseHeader.Modify();
        TempPurchaseLine.ModifyAll("Qty. to Invoice", 0.5);
        TempPurchaseLine.ModifyAll("Qty. to Invoice (Base)", 0.5);
        NonDedVATGroupMgt.CalculateStatistics(PurchaseHeader, TempPurchaseLine, 1, TempVATAmountLine, TempNonDedVATGroup);
        TempNonDedVATGroup.FindLast();

        NonDedVATGroupMgt.UpdateNonDeductibleVATAmount(PurchaseHeader, TempPurchaseLine, 1, TempVATAmountLine, TempNonDedVATGroup, 5.01);

        TempNonDedVATGroup.TestField("Non-Deductible VAT Amount", 5.01);
        TempNonDedVATGroup.TestField("Source Non-Ded. VAT Diff.", 0.01);
        TempPurchaseLine.FindLast();
        TempPurchaseLine.TestField(Amount, 100);
        TempPurchaseLine.TestField("Amount Including VAT", 120);
        TempPurchaseLine.TestField("Non-Deductible VAT Base", 25);
        TempPurchaseLine.TestField("Non-Deductible VAT Amount", 5.01);
        TempPurchaseLine.TestField("Non-Deductible VAT Diff.", 0.01);
        TempPurchaseLine.FindFirst();
        TempPurchaseLine.TestField("Non-Deductible VAT Amount", 0);
    end;

    [Test]
    procedure GroupInvoiceDiscountUsesManualInvoicingScope()
    var
        PurchaseHeader: Record "Purchase Header";
        TempPurchaseLine: Record "Purchase Line" temporary;
        TempVATAmountLine: Record "VAT Amount Line";
        TempNonDedVATGroup: Record "Non-Ded. VAT Group";
        NonDedVATGroupMgt: Codeunit "Non-Ded. VAT Group Mgt.";
    begin
        // [SCENARIO] A manual invoice-scope discount does not overwrite the full document's discount amounts.
        CreateGroupEditFixture(PurchaseHeader, TempPurchaseLine, 100, false);
        PurchaseHeader.Receive := true;
        PurchaseHeader."Invoice Discount Calculation" := PurchaseHeader."Invoice Discount Calculation"::Amount;
        PurchaseHeader.Modify();
        TempPurchaseLine.ModifyAll("Qty. to Invoice", 0.5);
        TempPurchaseLine.ModifyAll("Qty. to Invoice (Base)", 0.5);
        NonDedVATGroupMgt.CalculateStatistics(PurchaseHeader, TempPurchaseLine, 1, TempVATAmountLine, TempNonDedVATGroup);
        TempNonDedVATGroup.FindLast();

        NonDedVATGroupMgt.UpdateInvoiceDiscountAmount(PurchaseHeader, TempPurchaseLine, 1, TempVATAmountLine, TempNonDedVATGroup, 5);

        TempNonDedVATGroup.TestField("VAT Base", 45);
        TempNonDedVATGroup.TestField("Non-Deductible VAT Amount", 4.5);
        TempPurchaseLine.FindLast();
        TempPurchaseLine.TestField("Inv. Discount Amount", 0);
        TempPurchaseLine.TestField("Inv. Disc. Amount to Invoice", 5);
        TempPurchaseLine.TestField("Non-Deductible VAT Base", 22.5);
        TempPurchaseLine.TestField("Non-Deductible VAT Amount", 4.5);
        TempVATAmountLine.FindFirst();
        TempVATAmountLine.TestField("VAT Amount", 19);
    end;

    [Test]
    procedure GroupEditsRejectDisabledDifferencesAndShipping()
    var
        PurchaseHeader: Record "Purchase Header";
        TempPurchaseLine: Record "Purchase Line" temporary;
        PurchasesPayablesSetup: Record "Purchases & Payables Setup";
        TempVATAmountLine: Record "VAT Amount Line";
        TempNonDedVATGroup: Record "Non-Ded. VAT Group";
        NonDedVATGroupMgt: Codeunit "Non-Ded. VAT Group Mgt.";
    begin
        // [SCENARIO] Editing permissions and unavailable quantity scopes fail before modifying the pair or source.
        CreateGroupEditFixture(PurchaseHeader, TempPurchaseLine, 100, false);
        NonDedVATGroupMgt.CalculateStatistics(PurchaseHeader, TempPurchaseLine, 0, TempVATAmountLine, TempNonDedVATGroup);
        TempNonDedVATGroup.FindLast();
        PurchasesPayablesSetup.Get();
        PurchasesPayablesSetup."Allow VAT Difference" := false;
        PurchasesPayablesSetup.Modify();

        asserterror NonDedVATGroupMgt.UpdateVATAmount(PurchaseHeader, TempPurchaseLine, 0, TempVATAmountLine, TempNonDedVATGroup, 20.02);
        Assert.ExpectedError(PurchasesPayablesSetup.FieldCaption("Allow VAT Difference"));
        asserterror NonDedVATGroupMgt.UpdateInvoiceDiscountAmount(PurchaseHeader, TempPurchaseLine, 2, TempVATAmountLine, TempNonDedVATGroup, 10);
        Assert.ExpectedError('General or Invoicing');
        TempNonDedVATGroup.TestField("VAT Amount", 20);
        TempNonDedVATGroup.TestField("Invoice Discount Amount", 0);
        TempPurchaseLine.FindLast();
        TempPurchaseLine.TestField("VAT Difference", 0);
        TempPurchaseLine.TestField("Inv. Discount Amount", 0);
    end;

    [Test]
    procedure GroupEditsRejectZeroRateAndInvalidSplits()
    var
        PurchaseHeader: Record "Purchase Header";
        TempPurchaseLine: Record "Purchase Line" temporary;
        TempVATAmountLine: Record "VAT Amount Line";
        TempNonDedVATGroup: Record "Non-Ded. VAT Group";
        NonDedVATGroupMgt: Codeunit "Non-Ded. VAT Group Mgt.";
    begin
        // [SCENARIO] Editing cannot create an ND amount at captured zero or exceed a group's full VAT.
        CreateGroupEditFixture(PurchaseHeader, TempPurchaseLine, 100, false);
        NonDedVATGroupMgt.CalculateStatistics(PurchaseHeader, TempPurchaseLine, 0, TempVATAmountLine, TempNonDedVATGroup);
        TempNonDedVATGroup.FindFirst();

        asserterror NonDedVATGroupMgt.UpdateNonDeductibleVATAmount(PurchaseHeader, TempPurchaseLine, 0, TempVATAmountLine, TempNonDedVATGroup, 0.01);
        Assert.ExpectedError(TempNonDedVATGroup.FieldCaption("Non-Deductible VAT Diff."));
        TempNonDedVATGroup.FindLast();
        asserterror NonDedVATGroupMgt.UpdateNonDeductibleVATAmount(PurchaseHeader, TempPurchaseLine, 0, TempVATAmountLine, TempNonDedVATGroup, 20.01);
        Assert.ExpectedError('outside its full base or VAT amount');
        TempNonDedVATGroup.TestField("Non-Deductible VAT Amount", 10);
        TempPurchaseLine.FindLast();
        TempPurchaseLine.TestField("Non-Deductible VAT Amount", 10);
        TempPurchaseLine.TestField("Non-Deductible VAT Diff.", 0);
    end;

    [Test]
    procedure GroupEditsEnforceAbsoluteDocumentLimitOutsideFilters()
    var
        PurchaseHeader: Record "Purchase Header";
        TempPurchaseLine: Record "Purchase Line" temporary;
        GeneralLedgerSetup: Record "General Ledger Setup";
        TempVATAmountLine: Record "VAT Amount Line";
        TempNonDedVATGroup: Record "Non-Ded. VAT Group";
        NonDedVATGroupMgt: Codeunit "Non-Ded. VAT Group Mgt.";
        OriginalFilters: Text;
    begin
        // [SCENARIO] Opposing differences in different rate groups cannot cancel or hide behind source filters.
        CreateGroupEditFixture(PurchaseHeader, TempPurchaseLine, 100, false);
        GeneralLedgerSetup.Get();
        GeneralLedgerSetup."Max. VAT Difference Allowed" := 0.02;
        GeneralLedgerSetup.Modify();
        NonDedVATGroupMgt.CalculateStatistics(PurchaseHeader, TempPurchaseLine, 0, TempVATAmountLine, TempNonDedVATGroup);
        TempNonDedVATGroup.FindFirst();
        NonDedVATGroupMgt.UpdateVATAmount(PurchaseHeader, TempPurchaseLine, 0, TempVATAmountLine, TempNonDedVATGroup, 20.02);
        TempPurchaseLine.FindLast();
        TempPurchaseLine.SetRange("Line No.", TempPurchaseLine."Line No.");
        OriginalFilters := TempPurchaseLine.GetFilters();
        NonDedVATGroupMgt.CalculateStatistics(PurchaseHeader, TempPurchaseLine, 0, TempVATAmountLine, TempNonDedVATGroup);
        TempNonDedVATGroup.FindFirst();

        asserterror NonDedVATGroupMgt.UpdateVATAmount(PurchaseHeader, TempPurchaseLine, 0, TempVATAmountLine, TempNonDedVATGroup, 19.98);

        Assert.ExpectedError('total absolute VAT or non-deductible VAT difference');
        Assert.AreEqual(OriginalFilters, TempPurchaseLine.GetFilters(), 'Rejected edits preserve source filters.');
        TempNonDedVATGroup.TestField("VAT Amount", 20);
        TempPurchaseLine.FindFirst();
        TempPurchaseLine.TestField("VAT Difference", 0);
        TempPurchaseLine.SetRange("Line No.");
        TempPurchaseLine.FindFirst();
        TempPurchaseLine.TestField("VAT Difference", 0.02);
    end;

    [Test]
    procedure GroupEditsRejectStaleSourceAndExcessDiscount()
    var
        PurchaseHeader: Record "Purchase Header";
        TempPurchaseLine: Record "Purchase Line" temporary;
        TempVATAmountLine: Record "VAT Amount Line";
        TempNonDedVATGroup: Record "Non-Ded. VAT Group";
        NonDedVATGroupMgt: Codeunit "Non-Ded. VAT Group Mgt.";
    begin
        // [SCENARIO] Invalid discounts and stale source snapshots fail without writing otherwise valid rate groups.
        CreateGroupEditFixture(PurchaseHeader, TempPurchaseLine, 100, false);
        NonDedVATGroupMgt.CalculateStatistics(PurchaseHeader, TempPurchaseLine, 0, TempVATAmountLine, TempNonDedVATGroup);
        TempNonDedVATGroup.FindLast();

        asserterror NonDedVATGroupMgt.UpdateInvoiceDiscountAmount(PurchaseHeader, TempPurchaseLine, 0, TempVATAmountLine, TempNonDedVATGroup, 101);
        Assert.ExpectedError('maximum');
        TempPurchaseLine.FindFirst();
        TempPurchaseLine."Line Amount" := 90;
        TempPurchaseLine.Modify();
        asserterror NonDedVATGroupMgt.UpdateVATAmount(PurchaseHeader, TempPurchaseLine, 0, TempVATAmountLine, TempNonDedVATGroup, 20.02);
        Assert.ExpectedError('purchase lines changed');
        TempNonDedVATGroup.TestField("VAT Difference", 0);
        TempPurchaseLine.FindLast();
        TempPurchaseLine.TestField("VAT Difference", 0);
        TempPurchaseLine.TestField("Inv. Discount Amount", 0);
    end;

    [Test]
    procedure GroupEditsPersistRateLocalRemaindersOnPurchaseLines()
    var
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        TempVATAmountLine: Record "VAT Amount Line";
        TempNonDedVATGroup: Record "Non-Ded. VAT Group";
        NonDedVATGroupMgt: Codeunit "Non-Ded. VAT Group Mgt.";
        TotalVATDifference: Decimal;
        TotalNonDeductibleDifference: Decimal;
        TotalNonDeductibleAmount: Decimal;
    begin
        // [SCENARIO] Two persisted lines in one captured group share a cent without donating its remainder to captured zero.
        CreateStatisticsPurchaseFixture(PurchaseHeader, false);
        ConfigureGroupEditing();
        PurchaseLine.SetRange("Document Type", PurchaseHeader."Document Type");
        PurchaseLine.SetRange("Document No.", PurchaseHeader."No.");
        PurchaseLine.FindLast();
        PurchaseLine."Line No." += 10000;
        PurchaseLine.Insert();
        NonDedVATGroupMgt.CalculateStatistics(PurchaseHeader, PurchaseLine, 0, TempVATAmountLine, TempNonDedVATGroup);
        TempNonDedVATGroup.FindLast();

        NonDedVATGroupMgt.UpdateVATAmount(PurchaseHeader, PurchaseLine, 0, TempVATAmountLine, TempNonDedVATGroup, 40.01);

        PurchaseLine.FindFirst();
        PurchaseLine.TestField("VAT Difference", 0);
        PurchaseLine.TestField("Non-Deductible VAT Amount", 0);
        PurchaseLine.FindSet();
        repeat
            if PurchaseLine."Non-Deductible VAT %" = 50 then begin
                TotalVATDifference += PurchaseLine."VAT Difference";
                TotalNonDeductibleDifference += PurchaseLine."Non-Deductible VAT Diff.";
                TotalNonDeductibleAmount += PurchaseLine."Non-Deductible VAT Amount";
            end;
        until PurchaseLine.Next() = 0;
        Assert.AreEqual(0.01, TotalVATDifference, 'The full VAT difference is allocated once inside its rate group.');
        Assert.AreEqual(0.01, TotalNonDeductibleDifference, 'The ND difference retains its own rate-local remainder.');
        Assert.AreEqual(20.01, TotalNonDeductibleAmount, 'The persisted ND amount closes its group total.');
        TempVATAmountLine.FindFirst();
        TempVATAmountLine.TestField("VAT Amount", 60.01);
        TempVATAmountLine.TestField("Non-Deductible VAT Amount", 20.01);
    end;

    [Test]
    procedure GroupDiscountCannotAllocateNDToZeroVATLine()
    var
        PurchaseHeader: Record "Purchase Header";
        TempPurchaseLine: Record "Purchase Line" temporary;
        TempVATAmountLine: Record "VAT Amount Line";
        TempNonDedVATGroup: Record "Non-Ded. VAT Group";
        NonDedVATGroupMgt: Codeunit "Non-Ded. VAT Group Mgt.";
        TotalNonDeductibleVAT: Decimal;
    begin
        // [SCENARIO] ND follows actual rounded full VAT, not independent net-weight rounding that can expense VAT twice.
        CreateGroupEditFixture(PurchaseHeader, TempPurchaseLine, 0.03, false);
        TempPurchaseLine.FindLast();
        TempPurchaseLine."Line No." += 10000;
        TempPurchaseLine.Insert();
        TempPurchaseLine."Line No." += 10000;
        TempPurchaseLine."Line Amount" := 0.04;
        TempPurchaseLine."Direct Unit Cost" := 0.04;
        TempPurchaseLine.Amount := 0.04;
        TempPurchaseLine."VAT Base Amount" := 0.04;
        TempPurchaseLine."Amount Including VAT" := 0.05;
        TempPurchaseLine.Insert();
        NonDedVATGroupMgt.CalculateStatistics(PurchaseHeader, TempPurchaseLine, 0, TempVATAmountLine, TempNonDedVATGroup);
        TempNonDedVATGroup.FindLast();

        NonDedVATGroupMgt.UpdateInvoiceDiscountAmount(PurchaseHeader, TempPurchaseLine, 0, TempVATAmountLine, TempNonDedVATGroup, 0.01);

        TempNonDedVATGroup.TestField("VAT Amount", 0.02);
        TempNonDedVATGroup.TestField("Non-Deductible VAT Amount", 0.01);
        TempPurchaseLine.FindSet();
        repeat
            if TempPurchaseLine."Non-Deductible VAT %" = 50 then begin
                Assert.IsTrue(
                    TempPurchaseLine."Non-Deductible VAT Amount" <= TempPurchaseLine."Amount Including VAT" - TempPurchaseLine.Amount,
                    'A rounded zero-VAT source cannot receive non-deductible VAT from another source.');
                TotalNonDeductibleVAT += TempPurchaseLine."Non-Deductible VAT Amount";
            end;
        until TempPurchaseLine.Next() = 0;
        Assert.AreEqual(0.01, TotalNonDeductibleVAT, 'The bounded source allocation retains the complete group amount.');
    end;

    [Test]
    procedure GroupEditsRejectUnselectedInvoiceQuantities()
    var
        PurchaseHeader: Record "Purchase Header";
        TempPurchaseLine: Record "Purchase Line" temporary;
        TempVATAmountLine: Record "VAT Amount Line";
        TempNonDedVATGroup: Record "Non-Ded. VAT Group";
        NonDedVATGroupMgt: Codeunit "Non-Ded. VAT Group Mgt.";
    begin
        // [SCENARIO] Editing cannot redistribute raw invoice quantities beyond the receipt-limited calculated scope.
        CreateGroupEditFixture(PurchaseHeader, TempPurchaseLine, 100, false);
        PurchaseHeader.Receive := false;
        PurchaseHeader.Invoice := true;
        PurchaseHeader.Modify();
        TempPurchaseLine.ModifyAll("Qty. Rcd. Not Invoiced", 0.5);
        TempPurchaseLine.ModifyAll("Qty. Rcd. Not Invoiced (Base)", 0.5);
        NonDedVATGroupMgt.CalculateStatistics(PurchaseHeader, TempPurchaseLine, 1, TempVATAmountLine, TempNonDedVATGroup);
        TempNonDedVATGroup.FindLast();

        asserterror NonDedVATGroupMgt.UpdateNonDeductibleVATAmount(PurchaseHeader, TempPurchaseLine, 1, TempVATAmountLine, TempNonDedVATGroup, 5.01);

        Assert.ExpectedError('purchase quantity does not match');
        TempNonDedVATGroup.TestField("Non-Deductible VAT Amount", 5);
        TempPurchaseLine.FindLast();
        TempPurchaseLine.TestField("Non-Deductible VAT Amount", 10);
        TempPurchaseLine.TestField("Non-Deductible VAT Diff.", 0);
    end;

    [Test]
    procedure GroupEditsKeepPersistentFullLineAmounts()
    var
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        TempVATAmountLine: Record "VAT Amount Line";
        TempNonDedVATGroup: Record "Non-Ded. VAT Group";
        NonDedVATGroupMgt: Codeunit "Non-Ded. VAT Group Mgt.";
    begin
        // [SCENARIO] A partial ND edit refreshes the full line without replacing it with the partial amount.
        CreateStatisticsPurchaseFixture(PurchaseHeader, true);
        ConfigureGroupEditing();
        NonDedVATGroupMgt.CalculateStatistics(PurchaseHeader, PurchaseLine, 1, TempVATAmountLine, TempNonDedVATGroup);
        TempNonDedVATGroup.FindLast();

        NonDedVATGroupMgt.UpdateNonDeductibleVATAmount(PurchaseHeader, PurchaseLine, 1, TempVATAmountLine, TempNonDedVATGroup, 2.51);

        TempNonDedVATGroup.TestField("Non-Deductible VAT Amount", 2.51);
        PurchaseLine.SetRange("Document Type", PurchaseHeader."Document Type");
        PurchaseLine.SetRange("Document No.", PurchaseHeader."No.");
        PurchaseLine.FindLast();
        PurchaseLine.TestField("Non-Deductible VAT Base", 50);
        PurchaseLine.TestField("Non-Deductible VAT Amount", 10.01);
        PurchaseLine.TestField("Non-Deductible VAT Diff.", 0.01);
    end;

    [Test]
    procedure PurchaseRateGroupsRebuildFilteredBuffers()
    var
        PurchaseHeader: Record "Purchase Header";
        TempPurchaseLine: Record "Purchase Line" temporary;
        TempVATAmountLine: Record "VAT Amount Line";
        TempNonDedVATGroup: Record "Non-Ded. VAT Group";
    begin
        // [SCENARIO] Reused output filters cannot retain rows from a previous calculation scope.
        CreatePurchaseRateGroupFixture(PurchaseHeader, TempPurchaseLine, 100, false);
        TempPurchaseLine.CalcVATAmountLines(0, PurchaseHeader, TempPurchaseLine, TempVATAmountLine, TempNonDedVATGroup);
        TempPurchaseLine.FindFirst();
        TempPurchaseLine.SetRange("Line No.", TempPurchaseLine."Line No.");
        TempVATAmountLine.SetRange("VAT Identifier", 'FILTERED');
        TempNonDedVATGroup.SetRange("Captured Rate", 50);

        TempPurchaseLine.CalcVATAmountLines(0, PurchaseHeader, TempPurchaseLine, TempVATAmountLine, TempNonDedVATGroup);

        Assert.AreEqual(1, TempNonDedVATGroup.Count(), 'The filtered source produces exactly one fresh group.');
        TempNonDedVATGroup.FindFirst();
        TempNonDedVATGroup.TestField("Captured Rate", 0);
        TempVATAmountLine.FindFirst();
        TempVATAmountLine.TestField("VAT Base", 100);
        TempPurchaseLine.SetRange("Line No.");
        TempPurchaseLine.CalcVATAmountLines(0, PurchaseHeader, TempPurchaseLine, TempVATAmountLine, TempNonDedVATGroup);
        Assert.AreEqual(2, TempNonDedVATGroup.Count(), 'Clearing the source filter rebuilds both groups.');
    end;

    [Test]
    procedure PurchaseRateGroupsKeepSignedPricesIncludingVAT()
    var
        PurchaseHeader: Record "Purchase Header";
        TempPurchaseLine: Record "Purchase Line" temporary;
        TempVATAmountLine: Record "VAT Amount Line";
        TempNonDedVATGroup: Record "Non-Ded. VAT Group";
    begin
        // [SCENARIO] Negative VAT-inclusive lines retain the existing signed tax envelope and their captured rates.
        CreatePurchaseRateGroupFixture(PurchaseHeader, TempPurchaseLine, -120, true);

        TempPurchaseLine.CalcVATAmountLines(0, PurchaseHeader, TempPurchaseLine, TempVATAmountLine, TempNonDedVATGroup);

        TempVATAmountLine.FindFirst();
        TempVATAmountLine.TestField(Positive, false);
        TempVATAmountLine.TestField("VAT Base", -200);
        TempVATAmountLine.TestField("VAT Amount", -40);
        TempVATAmountLine.TestField("Non-Deductible VAT Base", -50);
        TempVATAmountLine.TestField("Non-Deductible VAT Amount", -10);
    end;

    [Test]
    procedure CapturedPurchaseZeroAllowsDeferrals()
    var
        VATPostingSetup: Record "VAT Posting Setup";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        DeferralTemplate: Record "Deferral Template";
        NonDeductibleVAT: Codeunit "Non-Deductible VAT";
    begin
        // [SCENARIO] Deferral validation preserves an explicit purchase-line zero.
        CreateFixedRatePurchaseContext(PurchaseHeader, PurchaseLine, VATPostingSetup);
        NonDeductibleVAT.SetExplicitNonDeductibleVATRate(PurchaseLine, 0);
        LibraryERM.CreateDeferralTemplate(DeferralTemplate, DeferralTemplate."Calc. Method", DeferralTemplate."Start Date", 1);

        PurchaseLine.Validate("Deferral Code", DeferralTemplate."Deferral Code");

        PurchaseLine.TestField("Deferral Code", DeferralTemplate."Deferral Code");
        PurchaseLine.TestField("Non-Deductible VAT %", 0);
        PurchaseLine.TestField("Non-Ded. VAT Rate State", PurchaseLine."Non-Ded. VAT Rate State"::Explicit);
    end;

    [Test]
    procedure PairedPurchaseDivisionKeepsZeroAndFiftySeparate()
    var
        PurchaseHeader: Record "Purchase Header";
        TempPurchaseLine: Record "Purchase Line" temporary;
        TempVATAmountLine: Record "VAT Amount Line";
        TempNonDedVATGroup: Record "Non-Ded. VAT Group";
        TempNonDedVATGroupRemainder: Record "Non-Ded. VAT Group";
        PurchPost: Codeunit "Purch.-Post";
        NonDedVATGroupMgt: Codeunit "Non-Ded. VAT Group Mgt.";
    begin
        // [SCENARIO] Selected purchase groups retain their amounts and cannot consume another rate's remainder.
        CreatePurchaseRateGroupFixture(PurchaseHeader, TempPurchaseLine, 100, false);
        TempPurchaseLine.CalcVATAmountLines(1, PurchaseHeader, TempPurchaseLine, TempVATAmountLine, TempNonDedVATGroup);
        TempPurchaseLine.FindSet();
        repeat
            PurchPost.DivideAmount(PurchaseHeader, TempPurchaseLine, 1, TempPurchaseLine."Qty. to Invoice", TempVATAmountLine, TempNonDedVATGroup, TempNonDedVATGroupRemainder);
            TempPurchaseLine.TestField(Amount, 100);
            TempPurchaseLine.TestField("Amount Including VAT", 120);
            TempPurchaseLine.TestField("Non-Deductible VAT Base", TempPurchaseLine."Non-Deductible VAT %");
            TempPurchaseLine.TestField("Non-Deductible VAT Amount", TempPurchaseLine."Non-Deductible VAT %" / 5);
            TempPurchaseLine.TestField("Non-Ded. VAT Rate State", TempPurchaseLine."Non-Ded. VAT Rate State"::Explicit);
        until TempPurchaseLine.Next() = 0;
        NonDedVATGroupMgt.CheckPostingTotals(TempNonDedVATGroup, TempNonDedVATGroupRemainder, 0.01);
        Assert.RecordCount(TempNonDedVATGroupRemainder, 2);
        TempVATAmountLine.FindFirst();
        TempVATAmountLine.TestField("VAT Base", 200);
        TempVATAmountLine.TestField("VAT Amount", 40);
    end;

    [Test]
    procedure PairedPurchaseDivisionUsesPartialDiscountedTaxableBase()
    var
        PurchaseHeader: Record "Purchase Header";
        TempPurchaseLine: Record "Purchase Line" temporary;
        TempVATAmountLine: Record "VAT Amount Line";
        TempNonDedVATGroup: Record "Non-Ded. VAT Group";
        TempNonDedVATGroupRemainder: Record "Non-Ded. VAT Group";
        PurchPost: Codeunit "Purch.-Post";
        NonDedVATGroupMgt: Codeunit "Non-Ded. VAT Group Mgt.";
    begin
        // [SCENARIO] Partial invoicing applies invoice discount once and splits the adjusted taxable base.
        CreatePurchaseRateGroupFixture(PurchaseHeader, TempPurchaseLine, 100, false);
        PurchaseHeader."VAT Base Discount %" := 2;
        PurchaseHeader.Modify();
        TempPurchaseLine.FindSet();
        repeat
            TempPurchaseLine."Qty. to Invoice" := 0.5;
            if TempPurchaseLine."Non-Deductible VAT %" = 50 then begin
                TempPurchaseLine."Inv. Discount Amount" := 10;
                TempPurchaseLine."Inv. Disc. Amount to Invoice" := 5;
            end;
            TempPurchaseLine.Modify();
        until TempPurchaseLine.Next() = 0;
        TempPurchaseLine.CalcVATAmountLines(1, PurchaseHeader, TempPurchaseLine, TempVATAmountLine, TempNonDedVATGroup);
        TempPurchaseLine.FindSet();
        repeat
            PurchPost.DivideAmount(PurchaseHeader, TempPurchaseLine, 1, 0.5, TempVATAmountLine, TempNonDedVATGroup, TempNonDedVATGroupRemainder);
            if TempPurchaseLine."Non-Deductible VAT %" = 50 then begin
                TempPurchaseLine.TestField(Amount, 45);
                TempPurchaseLine.TestField("VAT Base Amount", 44.1);
                TempPurchaseLine.TestField("Non-Deductible VAT Base", 22.05);
                TempPurchaseLine.TestField("Non-Deductible VAT Amount", 4.41);
            end;
        until TempPurchaseLine.Next() = 0;
        NonDedVATGroupMgt.CheckPostingTotals(TempNonDedVATGroup, TempNonDedVATGroupRemainder, 0.01);
    end;

    [Test]
    procedure PairedPurchaseDivisionDoesNotAllocateVATToZeroVATLine()
    begin
        // [SCENARIO] ND VAT follows the allocated full VAT, not an independent net-line rounding sequence.
        DivideThreeHalfCentPurchaseLines(0.03, 0.02, 0.01);
    end;

    [Test]
    procedure PairedPurchaseDivisionKeepsSignedHalfCentResidue()
    begin
        // [SCENARIO] A zero-VAT credit line cannot consume the positive residue from negative half-up rounding.
        DivideThreeHalfCentPurchaseLines(-0.03, -0.02, -0.01);
    end;

    [Test]
    procedure PairedPurchaseDivisionKeepsInclusiveNetBase()
    var
        PurchaseHeader: Record "Purchase Header";
        TempPurchaseLine: Record "Purchase Line" temporary;
        TempVATAmountLine: Record "VAT Amount Line";
        TempNonDedVATGroup: Record "Non-Ded. VAT Group";
        TempNonDedVATGroupRemainder: Record "Non-Ded. VAT Group";
        PurchPost: Codeunit "Purch.-Post";
        NonDedVATGroupMgt: Codeunit "Non-Ded. VAT Group Mgt.";
        Sign: Integer;
    begin
        // [SCENARIO] VAT-inclusive half-cent division keeps taxable base equal to the actual net amount without a base discount.
        for Sign := -1 to 1 do
            if Sign <> 0 then begin
                TempPurchaseLine.Reset();
                TempPurchaseLine.DeleteAll();
                CreatePurchaseRateGroupFixture(PurchaseHeader, TempPurchaseLine, Sign * 0.03, true);
                TempNonDedVATGroupRemainder.Reset();
                TempNonDedVATGroupRemainder.DeleteAll();
                TempPurchaseLine.FindSet();
                repeat
                    TempPurchaseLine."Non-Deductible VAT %" := 50;
                    TempPurchaseLine.Modify();
                until TempPurchaseLine.Next() = 0;
                TempPurchaseLine.CalcVATAmountLines(1, PurchaseHeader, TempPurchaseLine, TempVATAmountLine, TempNonDedVATGroup);
                TempPurchaseLine.FindFirst();
                PurchPost.DivideAmount(PurchaseHeader, TempPurchaseLine, 1, 1, TempVATAmountLine, TempNonDedVATGroup, TempNonDedVATGroupRemainder);
                TempPurchaseLine.TestField(Amount, Sign * 0.02);
                TempPurchaseLine.TestField("VAT Base Amount", Sign * 0.02);
                TempPurchaseLine.TestField("Non-Deductible VAT Base", Sign * 0.01);
                TempPurchaseLine.TestField("Non-Deductible VAT Amount", Sign * 0.01);
                TempPurchaseLine.Next();
                PurchPost.DivideAmount(PurchaseHeader, TempPurchaseLine, 1, 1, TempVATAmountLine, TempNonDedVATGroup, TempNonDedVATGroupRemainder);
                TempPurchaseLine.TestField(Amount, Sign * 0.03);
                TempPurchaseLine.TestField("VAT Base Amount", Sign * 0.03);
                TempPurchaseLine.TestField("Non-Deductible VAT Base", Sign * 0.02);
                TempPurchaseLine.TestField("Non-Deductible VAT Amount", 0);
                NonDedVATGroupMgt.CheckPostingTotals(TempNonDedVATGroup, TempNonDedVATGroupRemainder, 0.01);
            end;
    end;

    [Test]
    procedure PairedPurchaseDivisionRejectsWrongScopeBeforeMutation()
    var
        PurchaseHeader: Record "Purchase Header";
        TempPurchaseLine: Record "Purchase Line" temporary;
        TempVATAmountLine: Record "VAT Amount Line";
        TempNonDedVATGroup: Record "Non-Ded. VAT Group";
        TempNonDedVATGroupRemainder: Record "Non-Ded. VAT Group";
        PurchPost: Codeunit "Purch.-Post";
    begin
        // [SCENARIO] An incorrect quantity or document scope is rejected before changing line or remainder data.
        CreatePurchaseRateGroupFixture(PurchaseHeader, TempPurchaseLine, 100, false);
        TempPurchaseLine.CalcVATAmountLines(1, PurchaseHeader, TempPurchaseLine, TempVATAmountLine, TempNonDedVATGroup);
        TempPurchaseLine.FindFirst();
        TempPurchaseLine."Non-Deductible VAT Base" := 777;
        asserterror PurchPost.DivideAmount(PurchaseHeader, TempPurchaseLine, 1, 0.5, TempVATAmountLine, TempNonDedVATGroup, TempNonDedVATGroupRemainder);
        Assert.ExpectedError('quantity does not match');
        TempPurchaseLine.TestField("Non-Deductible VAT Base", 777);
        Assert.RecordCount(TempNonDedVATGroupRemainder, 0);
        PurchaseHeader."Posting Date" += 1;
        asserterror PurchPost.DivideAmount(PurchaseHeader, TempPurchaseLine, 1, 1, TempVATAmountLine, TempNonDedVATGroup, TempNonDedVATGroupRemainder);
        Assert.ExpectedError('do not match the purchase calculation scope');
        TempPurchaseLine.TestField("Non-Deductible VAT Base", 777);
        Assert.RecordCount(TempNonDedVATGroupRemainder, 0);
    end;

    [Test]
    procedure PairedPurchaseDivisionConsumesTrailingZeroAmountQuantity()
    var
        PurchaseHeader: Record "Purchase Header";
        TempPurchaseLine: Record "Purchase Line" temporary;
        TempVATAmountLine: Record "VAT Amount Line";
        TempNonDedVATGroup: Record "Non-Ded. VAT Group";
        TempNonDedVATGroupRemainder: Record "Non-Ded. VAT Group";
        PurchPost: Codeunit "Purch.-Post";
        NonDedVATGroupMgt: Codeunit "Non-Ded. VAT Group Mgt.";
    begin
        // [SCENARIO] A group does not close before its trailing zero-amount source quantity is consumed.
        CreatePurchaseRateGroupFixture(PurchaseHeader, TempPurchaseLine, 100, false);
        TempPurchaseLine.FindSet();
        repeat
            TempPurchaseLine."Non-Deductible VAT %" := 50;
            TempPurchaseLine.Modify();
        until TempPurchaseLine.Next() = 0;
        TempPurchaseLine.FindLast();
        TempPurchaseLine."Direct Unit Cost" := 0.001;
        TempPurchaseLine."Line Amount" := 0;
        TempPurchaseLine.Amount := 0;
        TempPurchaseLine."Amount Including VAT" := 0;
        TempPurchaseLine."VAT Base Amount" := 0;
        TempPurchaseLine.Modify();
        TempPurchaseLine.CalcVATAmountLines(1, PurchaseHeader, TempPurchaseLine, TempVATAmountLine, TempNonDedVATGroup);
        TempPurchaseLine.FindFirst();
        PurchPost.DivideAmount(PurchaseHeader, TempPurchaseLine, 1, 1, TempVATAmountLine, TempNonDedVATGroup, TempNonDedVATGroupRemainder);
        TempPurchaseLine.TestField("Non-Deductible VAT Amount", 10);
        TempPurchaseLine.Next();
        PurchPost.DivideAmount(PurchaseHeader, TempPurchaseLine, 1, 1, TempVATAmountLine, TempNonDedVATGroup, TempNonDedVATGroupRemainder);
        TempPurchaseLine.TestField("Non-Deductible VAT Base", 0);
        TempPurchaseLine.TestField("Non-Deductible VAT Amount", 0);
        NonDedVATGroupMgt.CheckPostingTotals(TempNonDedVATGroup, TempNonDedVATGroupRemainder, 0.01);
    end;

    [Test]
    procedure PairedPurchaseDivisionRejectsStaleRemainders()
    var
        PurchaseHeader: Record "Purchase Header";
        TempPurchaseLine: Record "Purchase Line" temporary;
        TempVATAmountLine: Record "VAT Amount Line";
        TempNonDedVATGroup: Record "Non-Ded. VAT Group";
        TempNonDedVATGroupRemainder: Record "Non-Ded. VAT Group";
        PurchPost: Codeunit "Purch.-Post";
    begin
        // [SCENARIO] Recalculating the same document at another date cannot reuse the earlier operation's remainder.
        CreatePurchaseRateGroupFixture(PurchaseHeader, TempPurchaseLine, 100, false);
        TempPurchaseLine.CalcVATAmountLines(1, PurchaseHeader, TempPurchaseLine, TempVATAmountLine, TempNonDedVATGroup);
        TempPurchaseLine.FindFirst();
        PurchPost.DivideAmount(PurchaseHeader, TempPurchaseLine, 1, 1, TempVATAmountLine, TempNonDedVATGroup, TempNonDedVATGroupRemainder);
        PurchaseHeader."Posting Date" += 1;
        PurchaseHeader.Modify();
        TempPurchaseLine.CalcVATAmountLines(1, PurchaseHeader, TempPurchaseLine, TempVATAmountLine, TempNonDedVATGroup);
        TempPurchaseLine.FindFirst();
        asserterror PurchPost.DivideAmount(PurchaseHeader, TempPurchaseLine, 1, 1, TempVATAmountLine, TempNonDedVATGroup, TempNonDedVATGroupRemainder);
        Assert.ExpectedError('belongs to a different calculation');
        Assert.RecordCount(TempNonDedVATGroupRemainder, 1);
    end;

    [Test]
    procedure PairedPurchaseDivisionPreservesMetadataAndRejectsMissingComponents()
    var
        PurchaseHeader: Record "Purchase Header";
        TempPurchaseLine: Record "Purchase Line" temporary;
        TempVATAmountLine: Record "VAT Amount Line";
        TempNonDedVATGroup: Record "Non-Ded. VAT Group";
        TempNonDedVATGroupRemainder: Record "Non-Ded. VAT Group";
        PurchPost: Codeunit "Purch.-Post";
    begin
        // [SCENARIO] W1 clause/category metadata survives projection; unsupported financial components fail explicitly.
        CreatePurchaseRateGroupFixture(PurchaseHeader, TempPurchaseLine, 100, false);
        TempPurchaseLine.CalcVATAmountLines(1, PurchaseHeader, TempPurchaseLine, TempVATAmountLine, TempNonDedVATGroup);
        TempVATAmountLine.FindFirst();
        TempVATAmountLine."VAT Clause Code" := 'CLAUSE';
        TempVATAmountLine."Tax Category" := 'S';
        TempVATAmountLine.Modify();
        TempNonDedVATGroup.FindSet();
        repeat
            TempNonDedVATGroup."VAT Clause Code" := 'CLAUSE';
            TempNonDedVATGroup."Tax Category" := 'S';
            TempNonDedVATGroup.Modify();
        until TempNonDedVATGroup.Next() = 0;
        TempPurchaseLine.FindFirst();
        PurchPost.DivideAmount(PurchaseHeader, TempPurchaseLine, 1, 1, TempVATAmountLine, TempNonDedVATGroup, TempNonDedVATGroupRemainder);
        TempNonDedVATGroupRemainder.TestField("VAT Clause Code", 'CLAUSE');
        TempNonDedVATGroupRemainder.TestField("Tax Category", 'S');
        TempVATAmountLine."Pmt. Discount Amount" := 0.01;
        TempVATAmountLine.Modify();
        asserterror PurchPost.DivideAmount(PurchaseHeader, TempPurchaseLine, 1, 1, TempVATAmountLine, TempNonDedVATGroup, TempNonDedVATGroupRemainder);
        Assert.ExpectedError('does not support VAT component');
        Assert.RecordCount(TempNonDedVATGroupRemainder, 1);
    end;

    [Test]
    procedure PairedPurchasePostingKeepsMixedRateRestriction()
    var
        PurchaseHeader: Record "Purchase Header";
        TempPurchaseLine: Record "Purchase Line" temporary;
        TempVATAmountLine: Record "VAT Amount Line";
        TempNonDedVATGroup: Record "Non-Ded. VAT Group";
        TempNonDedVATGroupRemainder: Record "Non-Ded. VAT Group";
        NonDedVATGroupMgt: Codeunit "Non-Ded. VAT Group Mgt.";
    begin
        // [SCENARIO] Preparing the internal posting path does not bypass the retained mixed-rate document gate.
        CreatePurchaseRateGroupFixture(PurchaseHeader, TempPurchaseLine, 100, false);
        TempPurchaseLine.CalcVATAmountLines(1, PurchaseHeader, TempPurchaseLine, TempVATAmountLine, TempNonDedVATGroup);
        TempNonDedVATGroupRemainder.Insert();
        asserterror NonDedVATGroupMgt.PreparePosting(PurchaseHeader, TempPurchaseLine, TempVATAmountLine, TempNonDedVATGroup, TempNonDedVATGroupRemainder);
        Assert.ExpectedError('Mixed-rate purchase posting remains blocked');
        Assert.RecordCount(TempNonDedVATGroupRemainder, 1);
    end;

    [Test]
    procedure PairedPurchasePostingRunsThroughCheckedInvoicePath()
    var
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        PurchInvLine: Record "Purch. Inv. Line";
        PurchasesPayablesSetup: Record "Purchases & Payables Setup";
        VATPostingSetup: Record "VAT Posting Setup";
        PurchPost: Codeunit "Purch.-Post";
        NonDeductibleVAT: Codeunit "Non-Deductible VAT";
    begin
        // [SCENARIO] Explicit internal opt-in uses the paired path through actual checked invoice posting.
        CreateFixedRatePurchaseContext(PurchaseHeader, PurchaseLine, VATPostingSetup);
        NonDeductibleVAT.SetExplicitNonDeductibleVATRate(PurchaseLine, 50);
        PurchaseLine.Modify();
        PurchasesPayablesSetup.Get();
        PurchasesPayablesSetup.Validate("Check Doc. Total Amounts", false);
        PurchasesPayablesSetup.Modify(true);
        PurchaseHeader.Invoice := true;
        PurchPost.RunWithCheck(PurchaseHeader, true);
        PurchInvLine.Get(PurchaseHeader."Last Posting No.", PurchaseLine."Line No.");
        PurchInvLine.TestField("Non-Deductible VAT %", 50);
        PurchInvLine.TestField("Non-Deductible VAT Base", 50);
        PurchInvLine.TestField("Non-Deductible VAT Amount", 10);
    end;

    [Test]
    procedure PairedCurrencySplitKeepsZeroAndFiftyResiduesSeparate()
    var
        PurchaseHeader: Record "Purchase Header";
        TempCurrencyScope: Record "Purchase Header" temporary;
        SourcePurchaseLine: Record "Purchase Line";
        PurchaseLine: Record "Purchase Line";
        TempCurrencyGroup: Record "Invoice Posting Buffer" temporary;
        NonDedVATPostingMgt: Codeunit "Non-Ded. VAT Posting Mgt.";
    begin
        // [SCENARIO] A zero-rate line cannot consume a half-cent from the fifty-percent currency group.
        CreateCurrencySplitFixture(PurchaseHeader, SourcePurchaseLine, PurchaseLine, 50);
        NonDedVATPostingMgt.SplitCurrencyAmounts(PurchaseHeader, SourcePurchaseLine, PurchaseLine, TempCurrencyGroup, TempCurrencyScope);
        PurchaseLine.TestField("Non-Deductible VAT Base", 0.01);
        PurchaseLine.TestField("Non-Deductible VAT Amount", 0.01);
        SourcePurchaseLine."Non-Deductible VAT %" := 0;
        SourcePurchaseLine."Non-Deductible VAT Base" := 0;
        SourcePurchaseLine."Non-Deductible VAT Amount" := 0;
        PurchaseLine := SourcePurchaseLine;
        PurchaseLine.Amount := 0.01;
        PurchaseLine."VAT Base Amount" := 0.01;
        PurchaseLine."Amount Including VAT" := 0.02;
        NonDedVATPostingMgt.SplitCurrencyAmounts(PurchaseHeader, SourcePurchaseLine, PurchaseLine, TempCurrencyGroup, TempCurrencyScope);
        PurchaseLine.TestField("Non-Deductible VAT Base", 0);
        PurchaseLine.TestField("Non-Deductible VAT Amount", 0);
        SourcePurchaseLine."Non-Deductible VAT %" := 50;
        PurchaseLine."Non-Deductible VAT %" := 50;
        NonDedVATPostingMgt.SplitCurrencyAmounts(PurchaseHeader, SourcePurchaseLine, PurchaseLine, TempCurrencyGroup, TempCurrencyScope);
        PurchaseLine.TestField("Non-Deductible VAT Base", 0);
        PurchaseLine.TestField("Non-Deductible VAT Amount", 0);
        Assert.RecordCount(TempCurrencyGroup, 2);
    end;

    [Test]
    procedure PairedCurrencySplitKeepsSourceAccountsAndSignsSeparate()
    var
        PurchaseHeader: Record "Purchase Header";
        TempCurrencyScope: Record "Purchase Header" temporary;
        SourcePurchaseLine: Record "Purchase Line";
        PurchaseLine: Record "Purchase Line";
        TempCurrencyGroup: Record "Invoice Posting Buffer" temporary;
        NonDedVATPostingMgt: Codeunit "Non-Ded. VAT Posting Mgt.";
    begin
        // [SCENARIO] Neither a different source account nor an opposite sign consumes another conversion residue.
        CreateCurrencySplitFixture(PurchaseHeader, SourcePurchaseLine, PurchaseLine, 50);
        NonDedVATPostingMgt.SplitCurrencyAmounts(PurchaseHeader, SourcePurchaseLine, PurchaseLine, TempCurrencyGroup, TempCurrencyScope);
        PurchaseLine.TestField("Non-Deductible VAT Amount", 0.01);
        SourcePurchaseLine."No." := 'OTHER';
        PurchaseLine."No." := SourcePurchaseLine."No.";
        PurchaseLine."Non-Deductible VAT Base" := SourcePurchaseLine."Non-Deductible VAT Base";
        PurchaseLine."Non-Deductible VAT Amount" := SourcePurchaseLine."Non-Deductible VAT Amount";
        NonDedVATPostingMgt.SplitCurrencyAmounts(PurchaseHeader, SourcePurchaseLine, PurchaseLine, TempCurrencyGroup, TempCurrencyScope);
        PurchaseLine.TestField("Non-Deductible VAT Amount", 0.01);
        SourcePurchaseLine.Amount := -SourcePurchaseLine.Amount;
        SourcePurchaseLine."VAT Base Amount" := -SourcePurchaseLine."VAT Base Amount";
        SourcePurchaseLine."Amount Including VAT" := -SourcePurchaseLine."Amount Including VAT";
        SourcePurchaseLine."Non-Deductible VAT Base" := -SourcePurchaseLine."Non-Deductible VAT Base";
        SourcePurchaseLine."Non-Deductible VAT Amount" := -SourcePurchaseLine."Non-Deductible VAT Amount";
        PurchaseLine.Amount := -0.01;
        PurchaseLine."VAT Base Amount" := -0.01;
        PurchaseLine."Amount Including VAT" := -0.02;
        PurchaseLine."Non-Deductible VAT Base" := SourcePurchaseLine."Non-Deductible VAT Base";
        PurchaseLine."Non-Deductible VAT Amount" := SourcePurchaseLine."Non-Deductible VAT Amount";
        NonDedVATPostingMgt.SplitCurrencyAmounts(PurchaseHeader, SourcePurchaseLine, PurchaseLine, TempCurrencyGroup, TempCurrencyScope);
        PurchaseLine.TestField("Non-Deductible VAT Base", -0.01);
        PurchaseLine.TestField("Non-Deductible VAT Amount", -0.01);
        Assert.RecordCount(TempCurrencyGroup, 3);
    end;

    [Test]
    procedure PairedCurrencySplitDoesNotAllocateVATToZeroFullVAT()
    var
        PurchaseHeader: Record "Purchase Header";
        TempCurrencyScope: Record "Purchase Header" temporary;
        SourcePurchaseLine: Record "Purchase Line";
        PurchaseLine: Record "Purchase Line";
        TempCurrencyGroup: Record "Invoice Posting Buffer" temporary;
        NonDedVATPostingMgt: Codeunit "Non-Ded. VAT Posting Mgt.";
    begin
        // [SCENARIO] Input ND VAT follows the converted full VAT and never appears on a zero-full-VAT line.
        CreateCurrencySplitFixture(PurchaseHeader, SourcePurchaseLine, PurchaseLine, 50);
        NonDedVATPostingMgt.SplitCurrencyAmounts(PurchaseHeader, SourcePurchaseLine, PurchaseLine, TempCurrencyGroup, TempCurrencyScope);
        PurchaseLine."Amount Including VAT" := PurchaseLine.Amount;
        PurchaseLine."Non-Deductible VAT Base" := SourcePurchaseLine."Non-Deductible VAT Base";
        PurchaseLine."Non-Deductible VAT Amount" := SourcePurchaseLine."Non-Deductible VAT Amount";
        NonDedVATPostingMgt.SplitCurrencyAmounts(PurchaseHeader, SourcePurchaseLine, PurchaseLine, TempCurrencyGroup, TempCurrencyScope);
        PurchaseLine.TestField("Non-Deductible VAT Amount", 0);
        PurchaseLine."Amount Including VAT" := 0.02;
        PurchaseLine."Non-Deductible VAT Base" := SourcePurchaseLine."Non-Deductible VAT Base";
        PurchaseLine."Non-Deductible VAT Amount" := SourcePurchaseLine."Non-Deductible VAT Amount";
        NonDedVATPostingMgt.SplitCurrencyAmounts(PurchaseHeader, SourcePurchaseLine, PurchaseLine, TempCurrencyGroup, TempCurrencyScope);
        PurchaseLine.TestField("Non-Deductible VAT Amount", 0);
        TempCurrencyGroup.FindFirst();
        TempCurrencyGroup.TestField("VAT Amount", 0.02);
        TempCurrencyGroup.TestField("Non-Deductible VAT Amount", 0.01);
    end;

    [Test]
    procedure PairedCurrencySplitKeepsHundredPctWithinFullComponents()
    var
        PurchaseHeader: Record "Purchase Header";
        TempCurrencyScope: Record "Purchase Header" temporary;
        SourcePurchaseLine: Record "Purchase Line";
        PurchaseLine: Record "Purchase Line";
        TempCurrencyGroup: Record "Invoice Posting Buffer" temporary;
        NonDedVATPostingMgt: Codeunit "Non-Ded. VAT Posting Mgt.";
    begin
        // [SCENARIO] With a discounted taxable base, full input VAT is gross minus net, not gross minus taxable base.
        CreateCurrencySplitFixture(PurchaseHeader, SourcePurchaseLine, PurchaseLine, 100);
        PurchaseLine.Amount := 100;
        PurchaseLine."VAT Base Amount" := 98;
        PurchaseLine."Amount Including VAT" := 119.6;
        NonDedVATPostingMgt.SplitCurrencyAmounts(PurchaseHeader, SourcePurchaseLine, PurchaseLine, TempCurrencyGroup, TempCurrencyScope);
        PurchaseLine.TestField("Non-Deductible VAT Base", 98);
        PurchaseLine.TestField("Non-Deductible VAT Amount", 19.6);
        PurchaseLine.TestField(Amount, 100);
        PurchaseLine.TestField("Amount Including VAT", 119.6);
    end;

    [Test]
    procedure PairedCurrencySplitRejectsChangedDocumentScope()
    var
        PurchaseHeader: Record "Purchase Header";
        TempCurrencyScope: Record "Purchase Header" temporary;
        SourcePurchaseLine: Record "Purchase Line";
        PurchaseLine: Record "Purchase Line";
        TempCurrencyGroup: Record "Invoice Posting Buffer" temporary;
        NonDedVATPostingMgt: Codeunit "Non-Ded. VAT Posting Mgt.";
    begin
        // [SCENARIO] Explicitly transported currency buffers cannot be reused after the exchange factor changes.
        CreateCurrencySplitFixture(PurchaseHeader, SourcePurchaseLine, PurchaseLine, 50);
        NonDedVATPostingMgt.SplitCurrencyAmounts(PurchaseHeader, SourcePurchaseLine, PurchaseLine, TempCurrencyGroup, TempCurrencyScope);
        PurchaseHeader."Currency Factor" += 1;
        asserterror NonDedVATPostingMgt.SplitCurrencyAmounts(PurchaseHeader, SourcePurchaseLine, PurchaseLine, TempCurrencyGroup, TempCurrencyScope);
        Assert.ExpectedError('different purchase document or conversion scope');
    end;

    [Test]
    procedure PairedCurrencySplitKeepsLegacyAuthoritySeparate()
    var
        PurchaseHeader: Record "Purchase Header";
        TempCurrencyScope: Record "Purchase Header" temporary;
        SourcePurchaseLine: Record "Purchase Line";
        PurchaseLine: Record "Purchase Line";
        TempCurrencyGroup: Record "Invoice Posting Buffer" temporary;
        NonDedVATPostingMgt: Codeunit "Non-Ded. VAT Posting Mgt.";
    begin
        // [SCENARIO] Equal numeric rates do not merge legacy and captured currency authority.
        CreateCurrencySplitFixture(PurchaseHeader, SourcePurchaseLine, PurchaseLine, 50);
        NonDedVATPostingMgt.SplitCurrencyAmounts(PurchaseHeader, SourcePurchaseLine, PurchaseLine, TempCurrencyGroup, TempCurrencyScope);
        SourcePurchaseLine."Non-Ded. VAT Rate State" := SourcePurchaseLine."Non-Ded. VAT Rate State"::Uninitialized;
        PurchaseLine."Non-Ded. VAT Rate State" := SourcePurchaseLine."Non-Ded. VAT Rate State";
        PurchaseLine."Non-Deductible VAT Base" := SourcePurchaseLine."Non-Deductible VAT Base";
        PurchaseLine."Non-Deductible VAT Amount" := SourcePurchaseLine."Non-Deductible VAT Amount";
        NonDedVATPostingMgt.SplitCurrencyAmounts(PurchaseHeader, SourcePurchaseLine, PurchaseLine, TempCurrencyGroup, TempCurrencyScope);
        PurchaseLine.TestField("Non-Deductible VAT Amount", 0.01);
        Assert.RecordCount(TempCurrencyGroup, 2);
    end;

    [Test]
    procedure PairedCurrencyTotalsRejectChangedDocumentTotals()
    var
        PurchaseHeader: Record "Purchase Header";
        TempCurrencyScope: Record "Purchase Header" temporary;
        SourcePurchaseLine: Record "Purchase Line";
        PurchaseLine: Record "Purchase Line";
        TempCurrencyGroup: Record "Invoice Posting Buffer" temporary;
        NonDedVATPostingMgt: Codeunit "Non-Ded. VAT Posting Mgt.";
    begin
        // [SCENARIO] Group emissions must reconcile to the LCY ND totals before invoice ledger posting.
        CreateCurrencySplitFixture(PurchaseHeader, SourcePurchaseLine, PurchaseLine, 50);
        NonDedVATPostingMgt.SplitCurrencyAmounts(PurchaseHeader, SourcePurchaseLine, PurchaseLine, TempCurrencyGroup, TempCurrencyScope);
        NonDedVATPostingMgt.CheckCurrencyTotals(PurchaseHeader, TempCurrencyGroup, TempCurrencyScope, PurchaseLine);
        PurchaseLine."Non-Deductible VAT Amount" += 0.01;
        asserterror NonDedVATPostingMgt.CheckCurrencyTotals(PurchaseHeader, TempCurrencyGroup, TempCurrencyScope, PurchaseLine);
        Assert.ExpectedError('outside the checked non-deductible VAT route');
    end;

    [Test]
    procedure PairedCurrencySplitRejectsTruncatedIdentity()
    var
        PurchaseHeader: Record "Purchase Header";
        TempCurrencyScope: Record "Purchase Header" temporary;
        SourcePurchaseLine: Record "Purchase Line";
        PurchaseLine: Record "Purchase Line";
        TempCurrencyGroup: Record "Invoice Posting Buffer" temporary;
        NonDedVATPostingMgt: Codeunit "Non-Ded. VAT Posting Mgt.";
        NonDeductibleUT: Codeunit "Non-Deductible UT";
        PrefixLength: Integer;
    begin
        // [SCENARIO] Adding currency rate/sign identity cannot truncate a maximum-length extension key.
        CreateCurrencySplitFixture(PurchaseHeader, SourcePurchaseLine, PurchaseLine, 50);
        PrefixLength := MaxStrLen(TempCurrencyGroup."Group ID") -
            MaxStrLen(TempCurrencyGroup."Additional Grouping Identifier") - 10 - StrLen('|NDV:50|');
        NonDeductibleUT.ConfigurePostingGroupEvents(PrefixLength, '', false, false);
        BindSubscription(NonDeductibleUT);
        asserterror NonDedVATPostingMgt.SplitCurrencyAmounts(PurchaseHeader, SourcePurchaseLine, PurchaseLine, TempCurrencyGroup, TempCurrencyScope);
        UnbindSubscription(NonDeductibleUT);
        Assert.ExpectedError('too long to retain its non-deductible VAT rate and sign');
        Assert.RecordCount(TempCurrencyGroup, 0);
    end;

    [Test]
    procedure PairedCurrencyRoundingRejectsLateSplitReplacement()
    var
        PurchaseHeader: Record "Purchase Header";
        TempCurrencyScope: Record "Purchase Header" temporary;
        PurchaseLine: Record "Purchase Line";
        VATPostingSetup: Record "VAT Posting Setup";
        TempCurrencyGroup: Record "Invoice Posting Buffer" temporary;
        PurchPost: Codeunit "Purch.-Post";
        NonDeductibleUT: Codeunit "Non-Deductible UT";
    begin
        // [SCENARIO] A late posting hook cannot replace the checked ND split before it reaches costing.
        CreateFixedRatePurchaseContext(PurchaseHeader, PurchaseLine, VATPostingSetup);
        PurchaseHeader.Validate("Currency Code", LibraryERM.CreateCurrencyWithExchangeRate(PurchaseHeader."Posting Date", 1, 2));
        PurchaseHeader.Modify(true);
        PurchaseLine.Get(PurchaseLine."Document Type", PurchaseLine."Document No.", PurchaseLine."Line No.");
        NonDeductibleUT.EnableCurrencySplitOverride();
        BindSubscription(NonDeductibleUT);
        asserterror PurchPost.RoundAmountWithNonDedVATGroups(PurchaseHeader, PurchaseLine, 1, TempCurrencyGroup, TempCurrencyScope);
        UnbindSubscription(NonDeductibleUT);
        Assert.ExpectedError('outside the checked non-deductible VAT route');
    end;

    procedure EnableCurrencySplitOverride()
    begin
        OverrideCurrencySplitAfterRounding := true;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Purch.-Post", 'OnAfterRoundAmount', '', false, false)]
    local procedure OverrideCurrencySplit(var PurchaseLine: Record "Purchase Line")
    begin
        if OverrideCurrencySplitAfterRounding then
            PurchaseLine."Non-Deductible VAT Amount" += 0.01;
    end;

    [Test]
    procedure PairedCurrencyPostingPreservesNetSupplierAndSplit()
    var
        VendorLedgerEntry: Record "Vendor Ledger Entry";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        VATEntry: Record "VAT Entry";
        PurchasesPayablesSetup: Record "Purchases & Payables Setup";
        VATPostingSetup: Record "VAT Posting Setup";
        PurchPost: Codeunit "Purch.-Post";
        NonDeductibleVAT: Codeunit "Non-Deductible VAT";
    begin
        // [SCENARIO] Checked FCY invoice posting preserves source supplier totals and the LCY ND split.
        CreateFixedRatePurchaseContext(PurchaseHeader, PurchaseLine, VATPostingSetup);
        PurchaseHeader.Validate("Currency Code", LibraryERM.CreateCurrencyWithExchangeRate(PurchaseHeader."Posting Date", 1, 2));
        PurchaseHeader.Modify(true);
        PurchaseLine.Get(PurchaseLine."Document Type", PurchaseLine."Document No.", PurchaseLine."Line No.");
        NonDeductibleVAT.SetExplicitNonDeductibleVATRate(PurchaseLine, 50);
        PurchaseLine.Modify(true);
        PurchasesPayablesSetup.Get();
        PurchasesPayablesSetup."Check Doc. Total Amounts" := false;
        PurchasesPayablesSetup.Modify();
        PurchaseHeader.Invoice := true;
        PurchPost.RunWithCheck(PurchaseHeader, true);
        VendorLedgerEntry.SetRange("Document No.", PurchaseHeader."Last Posting No.");
        VendorLedgerEntry.FindFirst();
        VendorLedgerEntry.CalcFields(Amount);
        VendorLedgerEntry.TestField(Amount, -PurchaseLine."Amount Including VAT");
        VATEntry.SetRange("Document No.", PurchaseHeader."Last Posting No.");
        VATEntry.FindFirst();
        Assert.AreEqual(VATEntry.Amount, VATEntry."Non-Deductible VAT Amount", NonDeductibleVATAmountErr);
        Assert.AreEqual(VATEntry.Base, VATEntry."Non-Deductible VAT Base", NonDeductibleVATAmountErr);
    end;

    [Test]
    procedure PairedReverseChargeKeepsFullOutputAcrossInputRates()
    var
        PurchaseHeader: Record "Purchase Header";
        TempInvoicePostingBuffer: Record "Invoice Posting Buffer";
        NonDedVATPostingMgt: Codeunit "Non-Ded. VAT Posting Mgt.";
        RateIndex: Integer;
    begin
        // [SCENARIO] Full reverse-charge liability and supplier amounts do not depend on the input deduction rate.
        CreateReverseChargePostingFixture(PurchaseHeader, TempInvoicePostingBuffer);
        for RateIndex := 0 to 2 do begin
            TempInvoicePostingBuffer."Group ID" := Format(RateIndex);
            TempInvoicePostingBuffer."G/L Account" := Format(RateIndex);
            TempInvoicePostingBuffer."Non-Deductible VAT %" := RateIndex * 50;
            TempInvoicePostingBuffer.Insert();
        end;

        NonDedVATPostingMgt.CalculateReverseChargeVAT(PurchaseHeader, TempInvoicePostingBuffer);

        TempInvoicePostingBuffer.FindSet();
        repeat
            TempInvoicePostingBuffer.TestField(Amount, 100);
            TempInvoicePostingBuffer.TestField("Amount (ACY)", 100);
            TempInvoicePostingBuffer.TestField("VAT Base Amount", 100);
            TempInvoicePostingBuffer.TestField("VAT Amount", 20);
            TempInvoicePostingBuffer.TestField("VAT Amount (ACY)", 20);
            TempInvoicePostingBuffer.TestField("Non-Deductible VAT Amount", TempInvoicePostingBuffer."Non-Deductible VAT %" / 5);
        until TempInvoicePostingBuffer.Next() = 0;
        TempInvoicePostingBuffer.CalcSums("VAT Amount", "Non-Deductible VAT Amount");
        TempInvoicePostingBuffer.TestField("VAT Amount", 60);
        TempInvoicePostingBuffer.TestField("Non-Deductible VAT Amount", 30);
    end;

    [Test]
    procedure PairedReverseChargeKeepsSignedEnvelopeRounding()
    var
        PurchaseHeader: Record "Purchase Header";
        TempInvoicePostingBuffer: Record "Invoice Posting Buffer";
        NonDedVATPostingMgt: Codeunit "Non-Ded. VAT Posting Mgt.";
    begin
        // [SCENARIO] Opposite signs share only full-tax envelope carry, never an input-rate rounding pool.
        CreateReverseChargePostingFixture(PurchaseHeader, TempInvoicePostingBuffer);
        TempInvoicePostingBuffer."Group ID" := 'NEGATIVE';
        TempInvoicePostingBuffer.SetAmountsNoVAT(-0.03, -0.03, 0);
        TempInvoicePostingBuffer."Non-Deductible VAT %" := 100;
        TempInvoicePostingBuffer.Insert();
        TempInvoicePostingBuffer."Group ID" := 'POSITIVE';
        TempInvoicePostingBuffer.SetAmountsNoVAT(0.03, 0.03, 0);
        TempInvoicePostingBuffer."Non-Deductible VAT %" := 0;
        TempInvoicePostingBuffer.Insert();

        NonDedVATPostingMgt.CalculateReverseChargeVAT(PurchaseHeader, TempInvoicePostingBuffer);

        TempInvoicePostingBuffer.Get('NEGATIVE');
        TempInvoicePostingBuffer.TestField("VAT Amount", -0.01);
        TempInvoicePostingBuffer.TestField("Non-Deductible VAT Amount", -0.01);
        TempInvoicePostingBuffer.Get('POSITIVE');
        TempInvoicePostingBuffer.TestField("VAT Amount", 0.01);
        TempInvoicePostingBuffer.TestField("Non-Deductible VAT Amount", 0);
    end;

    [Test]
    procedure PairedReverseChargeRejectsHandledFullEnvelope()
    var
        PurchaseHeader: Record "Purchase Header";
        TempInvoicePostingBuffer: Record "Invoice Posting Buffer";
        NonDedVATPostingMgt: Codeunit "Non-Ded. VAT Posting Mgt.";
        NonDeductibleUT: Codeunit "Non-Deductible UT";
    begin
        // [SCENARIO] A legacy handled calculation cannot silently erase checked full output liability.
        CreateReverseChargePostingFixture(PurchaseHeader, TempInvoicePostingBuffer);
        TempInvoicePostingBuffer."Group ID" := 'HANDLED';
        TempInvoicePostingBuffer.Insert();
        NonDeductibleUT.EnableHandledReverseChargeEnvelope();
        BindSubscription(NonDeductibleUT);
        asserterror NonDedVATPostingMgt.CalculateReverseChargeVAT(PurchaseHeader, TempInvoicePostingBuffer);
        UnbindSubscription(NonDeductibleUT);
        Assert.ExpectedError('do not reconcile to their full VAT envelope');
    end;

    procedure EnableHandledReverseChargeEnvelope()
    begin
        HandleReverseChargeEnvelopeCalculation := true;
    end;

    [EventSubscriber(ObjectType::Table, Database::"VAT Amount Line", 'OnBeforeUpdateLines', '', false, false)]
    local procedure HandleReverseChargeEnvelope(var IsHandled: Boolean)
    begin
        if HandleReverseChargeEnvelopeCalculation then
            IsHandled := true;
    end;

    [Test]
    procedure PairedReverseChargeUsesEachCurrencyPrecision()
    var
        Currency: Record Currency;
        PurchaseHeader: Record "Purchase Header";
        TempInvoicePostingBuffer: Record "Invoice Posting Buffer";
        NonDedVATPostingMgt: Codeunit "Non-Ded. VAT Posting Mgt.";
    begin
        // [SCENARIO] Buffer ACY means source document currency, with its own full and input VAT precision.
        CreateReverseChargePostingFixture(PurchaseHeader, TempInvoicePostingBuffer);
        LibraryERM.CreateCurrency(Currency);
        Currency."Amount Rounding Precision" := 0.001;
        Currency."VAT Rounding Type" := Currency."VAT Rounding Type"::Nearest;
        Currency.Modify();
        PurchaseHeader."Currency Code" := Currency.Code;
        TempInvoicePostingBuffer."Group ID" := 'SOURCE-CURRENCY';
        TempInvoicePostingBuffer.SetAmountsNoVAT(0.03, 0.03, 0);
        TempInvoicePostingBuffer."Non-Deductible VAT %" := 50;
        TempInvoicePostingBuffer.Insert();

        NonDedVATPostingMgt.CalculateReverseChargeVAT(PurchaseHeader, TempInvoicePostingBuffer);

        TempInvoicePostingBuffer.FindFirst();
        TempInvoicePostingBuffer.TestField("VAT Amount", 0.01);
        TempInvoicePostingBuffer.TestField("VAT Amount (ACY)", 0.006);
        TempInvoicePostingBuffer.TestField("Non-Deductible VAT Amount", 0.01);
        TempInvoicePostingBuffer.TestField("Non-Deductible VAT Amount ACY", 0.003);
        TempInvoicePostingBuffer.TestField(Amount, 0.03);
        TempInvoicePostingBuffer.TestField("Amount (ACY)", 0.03);
    end;

    [Test]
    procedure PairedReverseChargeAppliesBaseDiscountOnce()
    var
        PurchaseHeader: Record "Purchase Header";
        TempInvoicePostingBuffer: Record "Invoice Posting Buffer";
        NonDedVATPostingMgt: Codeunit "Non-Ded. VAT Posting Mgt.";
    begin
        // [SCENARIO] Reverse-charge taxable bases, not supplier balances, receive the header base discount.
        CreateReverseChargePostingFixture(PurchaseHeader, TempInvoicePostingBuffer);
        PurchaseHeader."VAT Base Discount %" := 2;
        TempInvoicePostingBuffer."Group ID" := 'DISCOUNT';
        TempInvoicePostingBuffer."Non-Deductible VAT %" := 50;
        TempInvoicePostingBuffer.Insert();

        NonDedVATPostingMgt.CalculateReverseChargeVAT(PurchaseHeader, TempInvoicePostingBuffer);

        TempInvoicePostingBuffer.FindFirst();
        TempInvoicePostingBuffer.TestField(Amount, 100);
        TempInvoicePostingBuffer.TestField("VAT Base Amount", 98);
        TempInvoicePostingBuffer.TestField("VAT Amount", 19.6);
        TempInvoicePostingBuffer.TestField("Non-Deductible VAT Base", 49);
        TempInvoicePostingBuffer.TestField("Non-Deductible VAT Amount", 9.8);
    end;

    [Test]
    procedure PairedReverseChargeClosesDiscountedHalfCentBase()
    var
        PurchaseHeader: Record "Purchase Header";
        TempInvoicePostingBuffer: Record "Invoice Posting Buffer";
        NonDedVATPostingMgt: Codeunit "Non-Ded. VAT Posting Mgt.";
    begin
        // [SCENARIO] A raw half-cent taxable base closes against its rounded currency target.
        CreateReverseChargePostingFixture(PurchaseHeader, TempInvoicePostingBuffer);
        PurchaseHeader."VAT Base Discount %" := 50;
        TempInvoicePostingBuffer."Group ID" := 'HALF-CENT-BASE';
        TempInvoicePostingBuffer.SetAmountsNoVAT(0.01, 0.01, 0);
        TempInvoicePostingBuffer."Non-Deductible VAT %" := 50;
        TempInvoicePostingBuffer.Insert();

        NonDedVATPostingMgt.CalculateReverseChargeVAT(PurchaseHeader, TempInvoicePostingBuffer);

        TempInvoicePostingBuffer.FindFirst();
        TempInvoicePostingBuffer.TestField("VAT Base Amount", 0.01);
        TempInvoicePostingBuffer.TestField("Non-Deductible VAT Base", 0.01);
        TempInvoicePostingBuffer.TestField("VAT Amount", 0);
        TempInvoicePostingBuffer.TestField("Non-Deductible VAT Amount", 0);
    end;

    [Test]
    procedure PairedPostingGroupSeparatesSourceCurrencySigns()
    var
        TempSourceInvoicePostingBuffer: Record "Invoice Posting Buffer";
        TempInvoicePostingBuffer: Record "Invoice Posting Buffer";
        TempGroupRounding: Record "Invoice Posting Buffer";
        InvDefLineNo: Integer;
        DeferralLineNo: Integer;
        PositiveGroupID: Text;
    begin
        // [SCENARIO] Sign survives LCY rounding to zero, and the captured authority suffix remains final.
        TempSourceInvoicePostingBuffer."Non-Ded. VAT Rate State" := TempSourceInvoicePostingBuffer."Non-Ded. VAT Rate State"::Explicit;
        TempSourceInvoicePostingBuffer."Non-Deductible VAT %" := 50;
        TempSourceInvoicePostingBuffer.SetAmountsNoVAT(0, 0.01, 0);
        TempInvoicePostingBuffer.UpdateWithNonDedVATGroups(TempSourceInvoicePostingBuffer, InvDefLineNo, DeferralLineNo, TempGroupRounding);
        PositiveGroupID := TempInvoicePostingBuffer."Group ID";
        TempSourceInvoicePostingBuffer.SetAmountsNoVAT(0, -0.01, 0);
        TempInvoicePostingBuffer.UpdateWithNonDedVATGroups(TempSourceInvoicePostingBuffer, InvDefLineNo, DeferralLineNo, TempGroupRounding);

        Assert.RecordCount(TempInvoicePostingBuffer, 2);
        Assert.AreNotEqual(PositiveGroupID, TempInvoicePostingBuffer."Group ID", PostingGroupIdentityErr);
        Assert.IsTrue(StrPos(PositiveGroupID, '|NDP:+|') > 0, PostingGroupIdentityErr);
        Assert.IsTrue(StrPos(TempInvoicePostingBuffer."Group ID", '|NDP:-|') > 0, PostingGroupIdentityErr);
        Assert.AreEqual('|NDV:50|', CopyStr(TempInvoicePostingBuffer."Group ID", StrLen(TempInvoicePostingBuffer."Group ID") - StrLen('|NDV:50|') + 1), PostingGroupIdentityErr);
    end;

    [Test]
    procedure PairedPostingGroupRejectsTruncatedSignIdentity()
    var
        TempSourceInvoicePostingBuffer: Record "Invoice Posting Buffer";
        TempInvoicePostingBuffer: Record "Invoice Posting Buffer";
        TempGroupRounding: Record "Invoice Posting Buffer";
        NonDeductibleUT: Codeunit "Non-Deductible UT";
        InvDefLineNo: Integer;
        DeferralLineNo: Integer;
        PrefixLength: Integer;
    begin
        // [SCENARIO] A valid maximum-length captured key cannot silently truncate its additional posting-sign identity.
        TempSourceInvoicePostingBuffer."Non-Ded. VAT Rate State" := TempSourceInvoicePostingBuffer."Non-Ded. VAT Rate State"::Explicit;
        TempSourceInvoicePostingBuffer."Non-Deductible VAT %" := 50;
        PrefixLength := MaxStrLen(TempSourceInvoicePostingBuffer."Group ID") -
            MaxStrLen(TempSourceInvoicePostingBuffer."Additional Grouping Identifier") - 10 - StrLen('|NDV:50|');
        NonDeductibleUT.ConfigurePostingGroupEvents(PrefixLength, '', false, false);
        BindSubscription(NonDeductibleUT);
        asserterror TempInvoicePostingBuffer.UpdateWithNonDedVATGroups(TempSourceInvoicePostingBuffer, InvDefLineNo, DeferralLineNo, TempGroupRounding);
        UnbindSubscription(NonDeductibleUT);
        Assert.ExpectedError(PostingGroupLengthErr);
        Assert.RecordCount(TempInvoicePostingBuffer, 0);
    end;

    [Test]
    procedure PairedPostingRoundingCannotDonateToAnotherGroup()
    var
        TempSourceInvoicePostingBuffer: Record "Invoice Posting Buffer";
        TempInvoicePostingBuffer: Record "Invoice Posting Buffer";
        TempGroupRounding: Record "Invoice Posting Buffer";
        InvDefLineNo: Integer;
        DeferralLineNo: Integer;
        StrandedGroupID: Text;
    begin
        // [SCENARIO] A stranded LCY residue fails explicitly instead of moving to another account, rate or sign.
        TempSourceInvoicePostingBuffer."G/L Account" := 'STRANDED';
        TempSourceInvoicePostingBuffer."Non-Ded. VAT Rate State" := TempSourceInvoicePostingBuffer."Non-Ded. VAT Rate State"::Explicit;
        TempSourceInvoicePostingBuffer."Non-Deductible VAT %" := 50;
        TempSourceInvoicePostingBuffer.SetAmountsNoVAT(0.01, 0, 0);
        TempInvoicePostingBuffer.UpdateWithNonDedVATGroups(TempSourceInvoicePostingBuffer, InvDefLineNo, DeferralLineNo, TempGroupRounding);
        TempInvoicePostingBuffer.UpdateWithNonDedVATGroups(TempSourceInvoicePostingBuffer, InvDefLineNo, DeferralLineNo, TempGroupRounding);
        StrandedGroupID := TempInvoicePostingBuffer."Group ID";
        TempSourceInvoicePostingBuffer."G/L Account" := 'OTHER';
        TempSourceInvoicePostingBuffer."Non-Deductible VAT %" := 0;
        TempSourceInvoicePostingBuffer.SetAmountsNoVAT(-1, -1, 0);
        TempInvoicePostingBuffer.UpdateWithNonDedVATGroups(TempSourceInvoicePostingBuffer, InvDefLineNo, DeferralLineNo, TempGroupRounding);
        TempInvoicePostingBuffer.ApplyNonDedVATGroupRounding(TempGroupRounding);
        TempInvoicePostingBuffer.TestField(Amount, -1);
        TempInvoicePostingBuffer.Get(StrandedGroupID);
        asserterror TempInvoicePostingBuffer.ApplyNonDedVATGroupRounding(TempGroupRounding);
        Assert.ExpectedError('no eligible amount in its non-deductible VAT posting group');
    end;

    [Test]
    procedure PairedPostingRejectsMissingAndChangedShadow()
    var
        PurchaseHeader: Record "Purchase Header";
        TempInvoicePostingBuffer: Record "Invoice Posting Buffer";
        TempSourceInvoicePostingBuffer: Record "Invoice Posting Buffer";
        NonDedVATPostingMgt: Codeunit "Non-Ded. VAT Posting Mgt.";
    begin
        // [SCENARIO] A finalized posting row cannot be added or changed without its operation-owned shadow.
        CreateReverseChargePostingFixture(PurchaseHeader, TempInvoicePostingBuffer);
        TempInvoicePostingBuffer."Group ID" := 'SHADOW';
        TempInvoicePostingBuffer.Insert();
        asserterror NonDedVATPostingMgt.CheckPostingBuffers(TempInvoicePostingBuffer, TempSourceInvoicePostingBuffer);
        Assert.ExpectedError('outside their checked posting group');
        TempSourceInvoicePostingBuffer := TempInvoicePostingBuffer;
        TempSourceInvoicePostingBuffer.Insert();
        TempInvoicePostingBuffer."VAT Base Amount" += 0.01;
        TempInvoicePostingBuffer.Modify();
        asserterror NonDedVATPostingMgt.CheckPostingBuffers(TempInvoicePostingBuffer, TempSourceInvoicePostingBuffer);
        Assert.ExpectedError('outside their checked posting group');
    end;

    [Test]
    procedure PairedInvoicePostingRejectsChangedAndMissingScope()
    var
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        VATPostingSetup: Record "VAT Posting Setup";
        GenJnlPostLine: Codeunit "Gen. Jnl.-Post Line";
        PurchPostInvoice: Codeunit "Purch. Post Invoice";
        Window: Dialog;
        TotalAmount: Decimal;
    begin
        // [SCENARIO] Paired posting requires preparation for this exact document and currency scope.
        CreateFixedRatePurchaseContext(PurchaseHeader, PurchaseLine, VATPostingSetup);
        asserterror PurchPostInvoice.PostLinesWithNonDedVATGroups(PurchaseHeader, GenJnlPostLine, Window, TotalAmount);
        Assert.ExpectedError('different purchase document or currency scope');
        PurchPostInvoice.PrepareLineWithNonDedVATGroups(PurchaseHeader, PurchaseLine, PurchaseLine);
        PurchaseHeader."Currency Factor" += 1;
        asserterror PurchPostInvoice.PostLinesWithNonDedVATGroups(PurchaseHeader, GenJnlPostLine, Window, TotalAmount);
        Assert.ExpectedError('different purchase document or currency scope');
    end;

    [Test]
    procedure PairedReverseChargePostsFullLiabilityAndNetSupplier()
    var
        GLEntry: Record "G/L Entry";
        VendorLedgerEntry: Record "Vendor Ledger Entry";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        VATEntry: Record "VAT Entry";
        PurchasesPayablesSetup: Record "Purchases & Payables Setup";
        VATPostingSetup: Record "VAT Posting Setup";
        PurchPost: Codeunit "Purch.-Post";
        NonDeductibleVAT: Codeunit "Non-Deductible VAT";
    begin
        // [SCENARIO] Checked invoice posting retains full output VAT, splits input VAT and leaves the supplier net.
        CreateFixedRatePurchaseContext(PurchaseHeader, PurchaseLine, VATPostingSetup);
        VATPostingSetup.Validate("VAT Calculation Type", VATPostingSetup."VAT Calculation Type"::"Reverse Charge VAT");
        VATPostingSetup."Reverse Chrg. VAT Acc." := LibraryERM.CreateGLAccountNo();
        VATPostingSetup.Modify(true);
        PurchaseLine.Validate("VAT Prod. Posting Group");
        NonDeductibleVAT.SetExplicitNonDeductibleVATRate(PurchaseLine, 50);
        PurchaseLine.Modify(true);
        PurchasesPayablesSetup.Get();
        PurchasesPayablesSetup."Check Doc. Total Amounts" := false;
        PurchasesPayablesSetup.Modify();
        PurchaseHeader.Invoice := true;

        PurchPost.RunWithCheck(PurchaseHeader, true);

        GLEntry.SetRange("Document No.", PurchaseHeader."Last Posting No.");
        GLEntry.SetRange("G/L Account No.", VATPostingSetup."Reverse Chrg. VAT Acc.");
        GLEntry.CalcSums(Amount);
        GLEntry.TestField(Amount, -20);
        VATEntry.SetRange("Document No.", PurchaseHeader."Last Posting No.");
        VATEntry.FindFirst();
        VATEntry.TestField(Amount, 10);
        VATEntry.TestField("Non-Deductible VAT Amount", 10);
        VendorLedgerEntry.SetRange("Document No.", PurchaseHeader."Last Posting No.");
        VendorLedgerEntry.FindFirst();
        VendorLedgerEntry.CalcFields("Amount (LCY)");
        VendorLedgerEntry.TestField("Amount (LCY)", -100);
    end;

    [Test]
    procedure PairedPurchaseDivisionRejectsLateRateReplacement()
    var
        PurchaseHeader: Record "Purchase Header";
        TempPurchaseLine: Record "Purchase Line" temporary;
        TempVATAmountLine: Record "VAT Amount Line";
        TempNonDedVATGroup: Record "Non-Ded. VAT Group";
        TempNonDedVATGroupRemainder: Record "Non-Ded. VAT Group";
        PurchPost: Codeunit "Purch.-Post";
        NonDeductibleUT: Codeunit "Non-Deductible UT";
    begin
        // [SCENARIO] A late division subscriber cannot change the authoritative rate while retaining the earlier split.
        CreatePurchaseRateGroupFixture(PurchaseHeader, TempPurchaseLine, 100, false);
        TempPurchaseLine.CalcVATAmountLines(1, PurchaseHeader, TempPurchaseLine, TempVATAmountLine, TempNonDedVATGroup);
        TempPurchaseLine.FindLast();
        TempPurchaseLine.TestField("Non-Deductible VAT %", 50);
        NonDeductibleUT.EnablePurchaseDivisionRateOverride();
        BindSubscription(NonDeductibleUT);
        asserterror PurchPost.DivideAmount(PurchaseHeader, TempPurchaseLine, 1, 1, TempVATAmountLine, TempNonDedVATGroup, TempNonDedVATGroupRemainder);
        UnbindSubscription(NonDeductibleUT);
        Assert.ExpectedError('purchase lines changed after');
    end;

    procedure EnablePurchaseDivisionRateOverride()
    begin
        OverridePurchaseDivisionRate := true;
    end;

    [Test]
    procedure PairedPurchaseDivisionRejectsLateAmountsOnZeroQuantity()
    var
        PurchaseHeader: Record "Purchase Header";
        TempPurchaseLine: Record "Purchase Line" temporary;
        TempVATAmountLine: Record "VAT Amount Line";
        TempNonDedVATGroup: Record "Non-Ded. VAT Group";
        TempNonDedVATGroupRemainder: Record "Non-Ded. VAT Group";
        PurchPost: Codeunit "Purch.-Post";
        NonDeductibleUT: Codeunit "Non-Deductible UT";
    begin
        // [SCENARIO] A late subscriber cannot restore ND amounts to a line outside the invoicing quantity scope.
        CreatePurchaseRateGroupFixture(PurchaseHeader, TempPurchaseLine, 100, false);
        TempPurchaseLine.FindFirst();
        TempPurchaseLine."Qty. to Invoice" := 0;
        TempPurchaseLine.Modify();
        TempPurchaseLine.CalcVATAmountLines(1, PurchaseHeader, TempPurchaseLine, TempVATAmountLine, TempNonDedVATGroup);
        TempPurchaseLine.FindFirst();
        NonDeductibleUT.EnableZeroPurchaseDivisionAmountsOverride();
        BindSubscription(NonDeductibleUT);
        asserterror PurchPost.DivideAmount(PurchaseHeader, TempPurchaseLine, 1, 0, TempVATAmountLine, TempNonDedVATGroup, TempNonDedVATGroupRemainder);
        UnbindSubscription(NonDeductibleUT);
        Assert.ExpectedError('divided purchase amounts do not reconcile');
        Assert.RecordCount(TempNonDedVATGroupRemainder, 0);
    end;

    procedure EnableZeroPurchaseDivisionAmountsOverride()
    begin
        OverrideZeroPurchaseDivisionAmounts := true;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Purch.-Post", 'OnAfterDivideAmount', '', false, false)]
    local procedure OverridePurchaseDivisionValues(var PurchLine: Record "Purchase Line")
    begin
        if OverridePurchaseDivisionRate then
            PurchLine."Non-Deductible VAT %" := 25;
        if OverrideZeroPurchaseDivisionAmounts then begin
            PurchLine."Non-Deductible VAT Base" := 0.01;
            PurchLine."Non-Deductible VAT Amount" := 0.01;
        end;
    end;

    [Test]
    procedure PurchaseItemRecalculationPreservesExplicitRate()
    var
        VATPostingSetup: Record "VAT Posting Setup";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        NonDeductibleVAT: Codeunit "Non-Deductible VAT";
    begin
        // [SCENARIO] Item cost and discount recalculation use the captured rate without inferring an expense G/L default.
        CreateFixedRatePurchaseContext(PurchaseHeader, PurchaseLine, VATPostingSetup);
        PurchaseLine.Validate(Type, PurchaseLine.Type::Item);
        PurchaseLine.Validate("No.", LibraryInventory.CreateItemWithVATProdPostingGroup(VATPostingSetup."VAT Prod. Posting Group"));
        PurchaseLine.Validate(Quantity, 1);
        PurchaseLine.Validate("Direct Unit Cost", 100);
        NonDeductibleVAT.SetExplicitNonDeductibleVATRate(PurchaseLine, 25);

        PurchaseLine.Validate(Quantity, 3);
        PurchaseLine.Validate("Direct Unit Cost", 200);
        PurchaseLine.Validate("Line Discount %", 10);

        PurchaseLine.TestField(Amount, 540);
        PurchaseLine.TestField("Non-Deductible VAT %", 25);
        PurchaseLine.TestField("Non-Deductible VAT Base", 135);
        PurchaseLine.TestField("Non-Deductible VAT Amount", 27);
        PurchaseLine.TestField("Non-Ded. VAT Rate State", PurchaseLine."Non-Ded. VAT Rate State"::Explicit);
    end;

    [Test]
    procedure PurchasePostingRetainsExplicitZero()
    var
        VATPostingSetup: Record "VAT Posting Setup";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        TempSourceInvoicePostingBuffer: Record "Invoice Posting Buffer";
        GenJournalLine: Record "Gen. Journal Line";
        NonDeductibleVAT: Codeunit "Non-Deductible VAT";
    begin
        // [SCENARIO] A source zero remains authoritative through preparation, copying and journal context validation.
        CreateFixedRatePurchaseContext(PurchaseHeader, PurchaseLine, VATPostingSetup);
        NonDeductibleVAT.SetExplicitNonDeductibleVATRate(PurchaseLine, 0);
        VATPostingSetup.Validate("Non-Deductible VAT %", 80);
        VATPostingSetup.Modify(true);
        PrepareFixedRateInvoicePostingBuffer(PurchaseLine, TempSourceInvoicePostingBuffer);
        LibraryJournals.CreateGenJournalLineWithBatch(
            GenJournalLine, GenJournalLine."Document Type"::Invoice, GenJournalLine."Account Type"::"G/L Account", PurchaseLine."No.", 120);

        TempSourceInvoicePostingBuffer.CopyToGenJnlLine(GenJournalLine);
        GenJournalLine.Validate("VAT Prod. Posting Group");

        TempSourceInvoicePostingBuffer.TestField("Non-Deductible VAT %", 0);
        TempSourceInvoicePostingBuffer.TestField("Non-Ded. VAT Rate State", TempSourceInvoicePostingBuffer."Non-Ded. VAT Rate State"::Explicit);
        GenJournalLine.TestField("Non-Deductible VAT %", 0);
        GenJournalLine.TestField("Non-Deductible VAT Base", 0);
        GenJournalLine.TestField("Non-Deductible VAT Amount", 0);
        GenJournalLine.TestField("Non-Ded. VAT Rate State", GenJournalLine."Non-Ded. VAT Rate State"::Explicit);
    end;

    [Test]
    procedure PurchasePostingFreezesAutomaticSnapshot()
    var
        VATPostingSetup: Record "VAT Posting Setup";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        GLAccount: Record "G/L Account";
        TempSourceInvoicePostingBuffer: Record "Invoice Posting Buffer";
        GenJournalLine: Record "Gen. Journal Line";
        NonDeductibleVAT: Codeunit "Non-Deductible VAT";
    begin
        // [SCENARIO] An Automatic document rate becomes authoritative, not a new account/setup default, for posting.
        CreateFixedRatePurchaseContext(PurchaseHeader, PurchaseLine, VATPostingSetup);
        NonDeductibleVAT.InitializeNonDeductibleVATRate(PurchaseLine);
        VATPostingSetup.Validate("Non-Deductible VAT %", 80);
        VATPostingSetup.Modify(true);
        GLAccount.Get(PurchaseLine."No.");
        GLAccount.Validate("Use Non-Ded. VAT Default", true);
        GLAccount.Validate("Default Non-Deductible VAT %", 60);
        GLAccount.Modify(true);
        PrepareFixedRateInvoicePostingBuffer(PurchaseLine, TempSourceInvoicePostingBuffer);
        LibraryJournals.CreateGenJournalLineWithBatch(
            GenJournalLine, GenJournalLine."Document Type"::Invoice, GenJournalLine."Account Type"::"G/L Account", PurchaseLine."No.", 120);

        TempSourceInvoicePostingBuffer.CopyToGenJnlLine(GenJournalLine);
        GenJournalLine.TestField("Non-Deductible VAT Base LCY", 50);
        GenJournalLine.TestField("Non-Deductible VAT Amount LCY", 10);
        GenJournalLine.Validate("VAT Prod. Posting Group");

        PurchaseLine.TestField("Non-Ded. VAT Rate State", PurchaseLine."Non-Ded. VAT Rate State"::Automatic);
        TempSourceInvoicePostingBuffer.TestField("Non-Deductible VAT %", 50);
        TempSourceInvoicePostingBuffer.TestField("Non-Ded. VAT Rate State", TempSourceInvoicePostingBuffer."Non-Ded. VAT Rate State"::Explicit);
        GenJournalLine.TestField("Non-Deductible VAT %", 50);
        GenJournalLine.TestField("Non-Ded. VAT Rate State", GenJournalLine."Non-Ded. VAT Rate State"::Explicit);
    end;

    [Test]
    procedure CapturedPostingCopiesRoundedSplitsWithoutRecalculation()
    var
        VATPostingSetup: Record "VAT Posting Setup";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        TempSourceInvoicePostingBuffer: Record "Invoice Posting Buffer";
        GenJournalLine: Record "Gen. Journal Line";
        NonDeductibleVAT: Codeunit "Non-Deductible VAT";
    begin
        // [SCENARIO] Copying an authoritative buffer does not recalculate its rounded LCY/ACY splits or VAT difference.
        CreateFixedRatePurchaseContext(PurchaseHeader, PurchaseLine, VATPostingSetup);
        NonDeductibleVAT.SetExplicitNonDeductibleVATRate(PurchaseLine, 25);
        PrepareFixedRateInvoicePostingBuffer(PurchaseLine, TempSourceInvoicePostingBuffer);
        TempSourceInvoicePostingBuffer."Non-Deductible VAT Base" := 12.34;
        TempSourceInvoicePostingBuffer."Non-Deductible VAT Amount" := 2.48;
        TempSourceInvoicePostingBuffer."Non-Deductible VAT Base ACY" := 18.51;
        TempSourceInvoicePostingBuffer."Non-Deductible VAT Amount ACY" := 3.72;
        TempSourceInvoicePostingBuffer."Non-Deductible VAT Diff." := 0.01;

        TempSourceInvoicePostingBuffer.CopyToGenJnlLine(GenJournalLine);

        GenJournalLine.TestField("Non-Deductible VAT %", 25);
        GenJournalLine.TestField("Non-Ded. VAT Rate State", GenJournalLine."Non-Ded. VAT Rate State"::Explicit);
        GenJournalLine.TestField("Non-Deductible VAT Base", 12.34);
        GenJournalLine.TestField("Non-Deductible VAT Amount", 2.48);
        GenJournalLine.TestField("Non-Deductible VAT Base LCY", 12.34);
        GenJournalLine.TestField("Non-Deductible VAT Amount LCY", 2.48);
        GenJournalLine.TestField("Non-Deductible VAT Base ACY", 18.51);
        GenJournalLine.TestField("Non-Deductible VAT Amount ACY", 3.72);
        GenJournalLine.TestField("Non-Deductible VAT Diff.", 0.01);
    end;

    [Test]
    procedure CapturedPostingDiscountKeepsSourceRate()
    var
        VATPostingSetup: Record "VAT Posting Setup";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        TempSourceInvoicePostingBuffer: Record "Invoice Posting Buffer";
        GenJournalLine: Record "Gen. Journal Line";
        NonDeductibleVAT: Codeunit "Non-Deductible VAT";
    begin
        // [SCENARIO] Separate discount postings retain the source rate rather than a changed setup rate.
        CreateFixedRatePurchaseContext(PurchaseHeader, PurchaseLine, VATPostingSetup);
        NonDeductibleVAT.InitializeNonDeductibleVATRate(PurchaseLine);
        PrepareFixedRateInvoicePostingBuffer(PurchaseLine, TempSourceInvoicePostingBuffer);
        VATPostingSetup.Validate("Non-Deductible VAT %", 80);
        VATPostingSetup.Modify(true);

        TempSourceInvoicePostingBuffer.CalcDiscount(false, -10, -20);
        TempSourceInvoicePostingBuffer.CopyToGenJnlLine(GenJournalLine);

        GenJournalLine.TestField("Non-Deductible VAT %", 50);
        GenJournalLine.TestField("Non-Deductible VAT Base LCY", -5);
        GenJournalLine.TestField("Non-Deductible VAT Amount LCY", -1);
        GenJournalLine.TestField("Non-Deductible VAT Base ACY", -10);
        GenJournalLine.TestField("Non-Deductible VAT Amount ACY", -2);
        GenJournalLine.TestField("Non-Ded. VAT Rate State", GenJournalLine."Non-Ded. VAT Rate State"::Explicit);
    end;

    [Test]
    procedure PostingBuffersSeparateLegacyAndCapturedIntent()
    var
        VATPostingSetup: Record "VAT Posting Setup";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        TempSourceInvoicePostingBuffer: Record "Invoice Posting Buffer";
        TempLegacyInvoicePostingBuffer: Record "Invoice Posting Buffer";
        TempInvoicePostingBuffer: Record "Invoice Posting Buffer" temporary;
        NonDeductibleVAT: Codeunit "Non-Deductible VAT";
    begin
        // [SCENARIO] Equal legacy/captured rates do not merge, while Automatic and Explicit captured rates can share a group.
        CreateFixedRatePurchaseContext(PurchaseHeader, PurchaseLine, VATPostingSetup);
        NonDeductibleVAT.InitializeNonDeductibleVATRate(PurchaseLine);
        PrepareFixedRateInvoicePostingBuffer(PurchaseLine, TempSourceInvoicePostingBuffer);
        TempLegacyInvoicePostingBuffer := TempSourceInvoicePostingBuffer;
        TempLegacyInvoicePostingBuffer."Non-Ded. VAT Rate State" := TempLegacyInvoicePostingBuffer."Non-Ded. VAT Rate State"::Uninitialized;
        TempInvoicePostingBuffer.Update(TempLegacyInvoicePostingBuffer);
        TempInvoicePostingBuffer.Update(TempSourceInvoicePostingBuffer);
        NonDeductibleVAT.SetExplicitNonDeductibleVATRate(PurchaseLine, 50);
        PrepareFixedRateInvoicePostingBuffer(PurchaseLine, TempSourceInvoicePostingBuffer);
        TempInvoicePostingBuffer.Update(TempSourceInvoicePostingBuffer);

        Assert.RecordCount(TempInvoicePostingBuffer, 2);
        TempSourceInvoicePostingBuffer.BuildPrimaryKey();
        TempInvoicePostingBuffer.Get(TempSourceInvoicePostingBuffer."Group ID");
        TempInvoicePostingBuffer.TestField("Non-Ded. VAT Rate State", TempInvoicePostingBuffer."Non-Ded. VAT Rate State"::Explicit);
        TempInvoicePostingBuffer.TestField(Amount, 200);
        TempInvoicePostingBuffer.TestField("Non-Deductible VAT Base", 100);
        TempInvoicePostingBuffer.TestField("Non-Deductible VAT Amount", 20);
        TempLegacyInvoicePostingBuffer.BuildPrimaryKey();
        TempInvoicePostingBuffer.Get(TempLegacyInvoicePostingBuffer."Group ID");
        TempInvoicePostingBuffer.TestField("Non-Ded. VAT Rate State", TempInvoicePostingBuffer."Non-Ded. VAT Rate State"::Uninitialized);
        TempInvoicePostingBuffer.TestField(Amount, 100);
        TempInvoicePostingBuffer.TestField("Non-Deductible VAT Amount", 10);
    end;

    [Test]
    procedure CapturedPostingBuffersSeparateDifferentRates()
    var
        VATPostingSetup: Record "VAT Posting Setup";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        TempSourceInvoicePostingBuffer: Record "Invoice Posting Buffer";
        TempInvoicePostingBuffer: Record "Invoice Posting Buffer" temporary;
        NonDeductibleVAT: Codeunit "Non-Deductible VAT";
    begin
        // [SCENARIO] Captured posting groups retain distinct rates without changing purchase validation.
        CreateFixedRatePurchaseContext(PurchaseHeader, PurchaseLine, VATPostingSetup);
        NonDeductibleVAT.InitializeNonDeductibleVATRate(PurchaseLine);
        PrepareFixedRateInvoicePostingBuffer(PurchaseLine, TempSourceInvoicePostingBuffer);
        TempInvoicePostingBuffer.Update(TempSourceInvoicePostingBuffer);
        NonDeductibleVAT.SetExplicitNonDeductibleVATRate(PurchaseLine, 25);
        PrepareFixedRateInvoicePostingBuffer(PurchaseLine, TempSourceInvoicePostingBuffer);
        TempInvoicePostingBuffer.Update(TempSourceInvoicePostingBuffer);

        Assert.RecordCount(TempInvoicePostingBuffer, 2);
        TempSourceInvoicePostingBuffer."Non-Deductible VAT %" := 50;
        TempSourceInvoicePostingBuffer.BuildPrimaryKey();
        TempInvoicePostingBuffer.Get(TempSourceInvoicePostingBuffer."Group ID");
        TempInvoicePostingBuffer.TestField("Non-Deductible VAT %", 50);
        TempInvoicePostingBuffer.TestField(Amount, 100);
        TempInvoicePostingBuffer.TestField("Non-Deductible VAT Base", 50);
        TempInvoicePostingBuffer.TestField("Non-Deductible VAT Amount", 10);
        TempSourceInvoicePostingBuffer."Non-Deductible VAT %" := 25;
        TempSourceInvoicePostingBuffer.BuildPrimaryKey();
        TempInvoicePostingBuffer.Get(TempSourceInvoicePostingBuffer."Group ID");
        TempInvoicePostingBuffer.TestField("Non-Deductible VAT %", 25);
        TempInvoicePostingBuffer.TestField(Amount, 100);
        TempInvoicePostingBuffer.TestField("Non-Deductible VAT Base", 25);
        TempInvoicePostingBuffer.TestField("Non-Deductible VAT Amount", 5);
    end;

    [Test]
    [HandlerFunctions('ReadOnlyInvoiceStatisticsHandler')]
    procedure PurchaseStatisticsCanOpenReadOnlyRateGroups()
    var
        PurchaseHeader: Record "Purchase Header";
        PurchaseStatistics: Page "Purchase Statistics";
    begin
        // [SCENARIO] The explicit invoice entry point opens a read-only rate-group view, not the legacy editor.
        CreateStatisticsPurchaseFixture(PurchaseHeader, false);
        PurchaseStatistics.SetRecord(PurchaseHeader);

        PurchaseStatistics.RunWithNonDedVATGroups();
    end;

    [ModalPageHandler]
    procedure ReadOnlyInvoiceStatisticsHandler(var NonDedVATStatistics: TestPage "Non-Ded. VAT Statistics")
    begin
        NonDedVATStatistics.First();
        NonDedVATStatistics."Non-Deductible VAT %".AssertEquals(0);
        NonDedVATStatistics."Non-Deductible VAT Amount".AssertEquals(0);
        Assert.IsFalse(NonDedVATStatistics."Non-Deductible VAT Amount".Editable(), 'Rate-group amounts must remain read-only.');
        Assert.IsFalse(NonDedVATStatistics."VAT Amount".Editable(), 'Existing invoice entry points must not become VAT editors.');
        NonDedVATStatistics.Next();
        NonDedVATStatistics."Non-Deductible VAT %".AssertEquals(50);
        NonDedVATStatistics."Non-Deductible VAT Amount".AssertEquals(10);
    end;

    [Test]
    [HandlerFunctions('ReadOnlyOrderStatisticsHandler')]
    procedure OrderStatisticsCanSwitchReadOnlyQuantityScopes()
    var
        PurchaseHeader: Record "Purchase Header";
        PurchaseOrderStatistics: Page "Purchase Order Statistics";
    begin
        // [SCENARIO] The read-only order view switches among the three explicitly supplied pairs.
        CreateStatisticsPurchaseFixture(PurchaseHeader, true);
        PurchaseOrderStatistics.SetRecord(PurchaseHeader);

        PurchaseOrderStatistics.RunWithNonDedVATGroups();
    end;

    [ModalPageHandler]
    procedure ReadOnlyOrderStatisticsHandler(var NonDedVATStatistics: TestPage "Non-Ded. VAT Statistics")
    begin
        NonDedVATStatistics.Last();
        NonDedVATStatistics."Non-Deductible VAT Amount".AssertEquals(10);
        NonDedVATStatistics.QuantityType.SetValue('Invoicing');
        NonDedVATStatistics.Last();
        NonDedVATStatistics."Non-Deductible VAT Amount".AssertEquals(2.5);
        NonDedVATStatistics.QuantityType.SetValue('Shipping');
        NonDedVATStatistics.Last();
        NonDedVATStatistics."Non-Deductible VAT Amount".AssertEquals(5);
        NonDedVATStatistics.QuantityType.SetValue('General');
        NonDedVATStatistics.Last();
        NonDedVATStatistics."Non-Deductible VAT Amount".AssertEquals(10);
    end;

    [Test]
    [HandlerFunctions('LiveInvoiceStatisticsHandler')]
    procedure PurchaseStatisticsCanEditLiveRateGroups()
    var
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        PurchaseStatistics: Page "Purchase Statistics";
    begin
        // [SCENARIO] The explicit live invoice editor applies successive group edits and coordinates the header discount.
        CreateStatisticsPurchaseFixture(PurchaseHeader, false);
        ConfigureGroupEditing();
        PurchaseStatistics.SetRecord(PurchaseHeader);

        PurchaseStatistics.RunWithEditableNonDedVATGroups();

        PurchaseHeader.Get(PurchaseHeader."Document Type", PurchaseHeader."No.");
        PurchaseHeader.TestField("Invoice Discount Calculation", PurchaseHeader."Invoice Discount Calculation"::Amount);
        PurchaseHeader.TestField("Invoice Discount Value", 10);
        PurchaseLine.SetRange("Document Type", PurchaseHeader."Document Type");
        PurchaseLine.SetRange("Document No.", PurchaseHeader."No.");
        PurchaseLine.FindFirst();
        PurchaseLine.TestField("Inv. Discount Amount", 0);
        PurchaseLine.TestField("Non-Deductible VAT Amount", 0);
        PurchaseLine.FindLast();
        PurchaseLine.TestField("Inv. Discount Amount", 10);
        PurchaseLine.TestField("VAT Difference", 0);
        PurchaseLine.TestField("Non-Deductible VAT Diff.", 0);
        PurchaseLine.TestField("Non-Deductible VAT Amount", 9);
    end;

    [ModalPageHandler]
    procedure LiveInvoiceStatisticsHandler(var NonDedVATStatistics: TestPage "Non-Ded. VAT Statistics")
    begin
        NonDedVATStatistics.First();
        Assert.IsFalse(NonDedVATStatistics."Non-Deductible VAT %".Editable(), 'Captured rates are not editable group amounts.');
        Assert.IsFalse(NonDedVATStatistics."VAT Base".Editable(), 'Full bases remain calculated.');
        Assert.IsFalse(NonDedVATStatistics."Non-Deductible VAT Amount".Editable(), 'Captured zero cannot receive an ND override.');
        Assert.IsTrue(NonDedVATStatistics."VAT Amount".Editable(), 'The explicit General editor permits allowed VAT differences.');
        NonDedVATStatistics.Last();
        NonDedVATStatistics."VAT Amount".SetValue(20.02);
        NonDedVATStatistics."Non-Deductible VAT Amount".AssertEquals(10.01);
        NonDedVATStatistics."Non-Deductible VAT Amount".SetValue(10.02);
        NonDedVATStatistics."Non-Deductible VAT Amount".AssertEquals(10.02);
        NonDedVATStatistics."Invoice Discount Amount".SetValue(10);
        NonDedVATStatistics."VAT Amount".AssertEquals(18);
        NonDedVATStatistics."Non-Deductible VAT Amount".AssertEquals(9);
        NonDedVATStatistics."Non-Deductible VAT %".AssertEquals(50);
    end;

    [Test]
    [HandlerFunctions('LiveOrderStatisticsHandler')]
    procedure OrderStatisticsLiveEditsRefreshQuantityScopes()
    var
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        PurchaseOrderStatistics: Page "Purchase Order Statistics";
    begin
        // [SCENARIO] A General edit refreshes the independent invoice/shipping views without enabling partial persisted edits.
        CreateStatisticsPurchaseFixture(PurchaseHeader, true);
        ConfigureGroupEditing();
        PurchaseOrderStatistics.SetRecord(PurchaseHeader);

        PurchaseOrderStatistics.RunWithEditableNonDedVATGroups();

        PurchaseHeader.Get(PurchaseHeader."Document Type", PurchaseHeader."No.");
        PurchaseHeader.TestField("Invoice Discount Value", 20);
        PurchaseLine.SetRange("Document Type", PurchaseHeader."Document Type");
        PurchaseLine.SetRange("Document No.", PurchaseHeader."No.");
        PurchaseLine.FindLast();
        PurchaseLine.TestField("Non-Deductible VAT Base", 40);
        PurchaseLine.TestField("Non-Deductible VAT Amount", 8);
        PurchaseLine.TestField("Inv. Disc. Amount to Invoice", 5);
    end;

    [ModalPageHandler]
    procedure LiveOrderStatisticsHandler(var NonDedVATStatistics: TestPage "Non-Ded. VAT Statistics")
    begin
        NonDedVATStatistics.Last();
        NonDedVATStatistics."Invoice Discount Amount".SetValue(10);
        NonDedVATStatistics.QuantityType.SetValue('Invoicing');
        NonDedVATStatistics.Last();
        NonDedVATStatistics."Non-Deductible VAT Amount".AssertEquals(2.25);
        Assert.IsTrue(NonDedVATStatistics."VAT Amount".Editable(), 'The explicit Invoicing editor permits VAT differences.');
        Assert.IsTrue(NonDedVATStatistics."Non-Deductible VAT Amount".Editable(), 'Full-line coordination protects costs and deferrals.');
        Assert.IsTrue(NonDedVATStatistics."Invoice Discount Amount".Editable(), 'Partial discounts are coordinated with full-line amounts.');
        NonDedVATStatistics.QuantityType.SetValue('Shipping');
        NonDedVATStatistics.Last();
        NonDedVATStatistics."Non-Deductible VAT Amount".AssertEquals(4.5);
        Assert.IsFalse(NonDedVATStatistics."VAT Amount".Editable(), 'Shipping remains read-only.');
        NonDedVATStatistics.QuantityType.SetValue('General');
        NonDedVATStatistics.Last();
        NonDedVATStatistics."Invoice Discount Amount".SetValue(20);
        NonDedVATStatistics.QuantityType.SetValue('Invoicing');
        NonDedVATStatistics.Last();
        NonDedVATStatistics."Non-Deductible VAT Amount".AssertEquals(2);
        NonDedVATStatistics.QuantityType.SetValue('Shipping');
        NonDedVATStatistics.Last();
        NonDedVATStatistics."Non-Deductible VAT Amount".AssertEquals(4);
        NonDedVATStatistics.QuantityType.SetValue('General');
        NonDedVATStatistics.Last();
        NonDedVATStatistics."Non-Deductible VAT Amount".AssertEquals(8);
    end;

    [Test]
    procedure LiveStatisticsDiscountsCoordinateHeaderTotal()
    var
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        TempVATAmountLine: Record "VAT Amount Line";
        TempNonDedVATGroup: Record "Non-Ded. VAT Group";
        NonDedVATGroupMgt: Codeunit "Non-Ded. VAT Group Mgt.";
    begin
        // [SCENARIO] Header Amount mode records the sum of distinct group discounts without redistributing them proportionally.
        CreateStatisticsPurchaseFixture(PurchaseHeader, false);
        ConfigureGroupEditing();
        PurchaseHeader.Get(PurchaseHeader."Document Type", PurchaseHeader."No.");
        PurchaseLine.SetRange("Document Type", PurchaseHeader."Document Type");
        PurchaseLine.SetRange("Document No.", PurchaseHeader."No.");
        PurchaseLine.ModifyAll("Recalculate Invoice Disc.", true);
        NonDedVATGroupMgt.CalculateStatistics(PurchaseHeader, PurchaseLine, 0, TempVATAmountLine, TempNonDedVATGroup);
        TempNonDedVATGroup.FindFirst();

        NonDedVATGroupMgt.UpdateStatisticsAmount(
            PurchaseHeader, TempVATAmountLine, TempNonDedVATGroup, TempNonDedVATGroup.FieldNo("Invoice Discount Amount"), 5);
        TempNonDedVATGroup.FindLast();
        NonDedVATGroupMgt.UpdateStatisticsAmount(
            PurchaseHeader, TempVATAmountLine, TempNonDedVATGroup, TempNonDedVATGroup.FieldNo("Invoice Discount Amount"), 10);

        PurchaseHeader.TestField("Invoice Discount Calculation", PurchaseHeader."Invoice Discount Calculation"::Amount);
        PurchaseHeader.TestField("Invoice Discount Value", 15);
        PurchaseHeader.CalcFields("Recalculate Invoice Disc.");
        PurchaseHeader.TestField("Recalculate Invoice Disc.", false);
        PurchaseLine.FindFirst();
        PurchaseLine.TestField("Inv. Discount Amount", 5);
        PurchaseLine.FindLast();
        PurchaseLine.TestField("Inv. Discount Amount", 10);
        PurchaseLine.TestField("Non-Deductible VAT Amount", 9);
        TempVATAmountLine.FindFirst();
        TempVATAmountLine.TestField("Invoice Discount Amount", 15);
        TempVATAmountLine.TestField("VAT Amount", 37);
    end;

    [Test]
    procedure LiveStatisticsRejectChangedHeader()
    var
        PurchaseHeader: Record "Purchase Header";
        ChangedPurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        TempVATAmountLine: Record "VAT Amount Line";
        TempNonDedVATGroup: Record "Non-Ded. VAT Group";
        NonDedVATGroupMgt: Codeunit "Non-Ded. VAT Group Mgt.";
    begin
        // [SCENARIO] A concurrent header edit cannot be overwritten by a live statistics snapshot.
        CreateStatisticsPurchaseFixture(PurchaseHeader, false);
        ConfigureGroupEditing();
        PurchaseHeader.Get(PurchaseHeader."Document Type", PurchaseHeader."No.");
        NonDedVATGroupMgt.CalculateStatistics(PurchaseHeader, PurchaseLine, 0, TempVATAmountLine, TempNonDedVATGroup);
        TempNonDedVATGroup.FindLast();
        ChangedPurchaseHeader.Get(PurchaseHeader."Document Type", PurchaseHeader."No.");
        ChangedPurchaseHeader."Vendor Invoice No." := 'CHANGED';
        ChangedPurchaseHeader.Modify();

        asserterror NonDedVATGroupMgt.UpdateStatisticsAmount(
            PurchaseHeader, TempVATAmountLine, TempNonDedVATGroup, TempNonDedVATGroup.FieldNo("VAT Amount"), 20.02);

        Assert.ExpectedError('purchase header changed');
        TempNonDedVATGroup.TestField("VAT Amount", 20);
        PurchaseLine.SetRange("Document Type", PurchaseHeader."Document Type");
        PurchaseLine.SetRange("Document No.", PurchaseHeader."No.");
        PurchaseLine.FindLast();
        PurchaseLine.TestField("VAT Difference", 0);
    end;

    [Test]
    procedure LiveStatisticsRejectFilteredPair()
    var
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        TempVATAmountLine: Record "VAT Amount Line";
        TempNonDedVATGroup: Record "Non-Ded. VAT Group";
        NonDedVATGroupMgt: Codeunit "Non-Ded. VAT Group Mgt.";
    begin
        // [SCENARIO] A filtered projection cannot become the document-wide editor's source or header discount total.
        CreateStatisticsPurchaseFixture(PurchaseHeader, false);
        ConfigureGroupEditing();
        PurchaseHeader.Get(PurchaseHeader."Document Type", PurchaseHeader."No.");
        PurchaseLine.SetRange("Document Type", PurchaseHeader."Document Type");
        PurchaseLine.SetRange("Document No.", PurchaseHeader."No.");
        PurchaseLine.FindLast();
        PurchaseLine.SetRange("Line No.", PurchaseLine."Line No.");
        NonDedVATGroupMgt.CalculateStatistics(PurchaseHeader, PurchaseLine, 0, TempVATAmountLine, TempNonDedVATGroup);
        TempNonDedVATGroup.FindFirst();

        asserterror NonDedVATGroupMgt.UpdateStatisticsAmount(
            PurchaseHeader, TempVATAmountLine, TempNonDedVATGroup, TempNonDedVATGroup.FieldNo("Invoice Discount Amount"), 10);

        Assert.ExpectedError('do not match the purchase calculation scope');
        TempNonDedVATGroup.TestField("Invoice Discount Amount", 0);
        PurchaseHeader.Get(PurchaseHeader."Document Type", PurchaseHeader."No.");
        PurchaseHeader.TestField("Invoice Discount Value", 0);
        PurchaseLine.FindFirst();
        PurchaseLine.TestField("Inv. Discount Amount", 0);
    end;

    [Test]
    procedure LiveStatisticsRejectUnsupportedInputs()
    var
        PurchaseHeader: Record "Purchase Header";
        TempPurchaseHeader: Record "Purchase Header" temporary;
        PurchaseLine: Record "Purchase Line";
        TempVATAmountLine: Record "VAT Amount Line";
        TempNonDedVATGroup: Record "Non-Ded. VAT Group";
        NonDedVATGroupMgt: Codeunit "Non-Ded. VAT Group Mgt.";
    begin
        // [SCENARIO] The live coordinator cannot edit captured rates or write through a temporary header.
        CreateStatisticsPurchaseFixture(PurchaseHeader, false);
        ConfigureGroupEditing();
        PurchaseHeader.Get(PurchaseHeader."Document Type", PurchaseHeader."No.");
        NonDedVATGroupMgt.CalculateStatistics(PurchaseHeader, PurchaseLine, 0, TempVATAmountLine, TempNonDedVATGroup);
        TempNonDedVATGroup.FindLast();

        asserterror NonDedVATGroupMgt.UpdateStatisticsAmount(
            PurchaseHeader, TempVATAmountLine, TempNonDedVATGroup, TempNonDedVATGroup.FieldNo("Non-Deductible VAT %"), 25);
        Assert.ExpectedError('Only VAT amount, non-deductible VAT amount and invoice discount amount');
        TempPurchaseHeader := PurchaseHeader;
        TempPurchaseHeader.Insert();
        asserterror NonDedVATGroupMgt.UpdateStatisticsAmount(
            TempPurchaseHeader, TempVATAmountLine, TempNonDedVATGroup, TempNonDedVATGroup.FieldNo("VAT Amount"), 20.02);
        Assert.ExpectedError('require a stored purchase document');
        TempNonDedVATGroup.TestField("Non-Deductible VAT %", 50);
        TempNonDedVATGroup.TestField("VAT Amount", 20);
    end;

    [Test]
    procedure LiveStatisticsOpeningDoesNotWrite()
    var
        PurchaseHeader: Record "Purchase Header";
        OriginalPurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        TempVATAmountLine: Record "VAT Amount Line";
        TempNonDedVATGroup: Record "Non-Ded. VAT Group";
        NonDedVATStatistics: Page "Non-Ded. VAT Statistics";
    begin
        // [SCENARIO] Preparing the editor owns fresh pairs but does not apply discounts, reset recalc flags or alter header state.
        CreateStatisticsPurchaseFixture(PurchaseHeader, true);
        ConfigureGroupEditing();
        OriginalPurchaseHeader.Get(PurchaseHeader."Document Type", PurchaseHeader."No.");
        PurchaseLine.SetRange("Document Type", PurchaseHeader."Document Type");
        PurchaseLine.SetRange("Document No.", PurchaseHeader."No.");
        PurchaseLine.ModifyAll("Recalculate Invoice Disc.", true);

        NonDedVATStatistics.SetEditableDocument(PurchaseHeader, true);

        NonDedVATStatistics.GetBuffers(1, TempVATAmountLine, TempNonDedVATGroup);
        VerifyStatisticsTotals(TempVATAmountLine, TempNonDedVATGroup, 50, 10, 12.5, 2.5);
        PurchaseHeader.Get(PurchaseHeader."Document Type", PurchaseHeader."No.");
        Assert.AreEqual(OriginalPurchaseHeader.SystemRowVersion, PurchaseHeader.SystemRowVersion, 'Opening must not modify the header.');
        PurchaseLine.FindLast();
        PurchaseLine.TestField("Recalculate Invoice Disc.", true);
        PurchaseLine.TestField("Inv. Discount Amount", 0);
        PurchaseLine.TestField("Non-Deductible VAT Amount", 10);
    end;

    [Test]
    [HandlerFunctions('AutomaticDiscountStatisticsHandler')]
    procedure LiveStatisticsHonorAutomaticInvoiceDiscount()
    var
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        PurchasesPayablesSetup: Record "Purchases & Payables Setup";
        VendorInvoiceDisc: Record "Vendor Invoice Disc.";
        TempVATAmountLine: Record "VAT Amount Line";
        TempNonDedVATGroup: Record "Non-Ded. VAT Group";
        NonDedVATGroupMgt: Codeunit "Non-Ded. VAT Group Mgt.";
        PurchaseStatistics: Page "Purchase Statistics";
    begin
        // [SCENARIO] Vendor-driven automatic discounts stay non-editable in the page and are enforced again by the coordinator.
        CreateStatisticsPurchaseFixture(PurchaseHeader, false);
        ConfigureGroupEditing();
        PurchasesPayablesSetup.Get();
        PurchasesPayablesSetup."Calc. Inv. Discount" := true;
        PurchasesPayablesSetup.Modify();
        VendorInvoiceDisc.Init();
        VendorInvoiceDisc.Code := PurchaseHeader."Invoice Disc. Code";
        VendorInvoiceDisc.Insert();
        PurchaseStatistics.SetRecord(PurchaseHeader);

        PurchaseStatistics.RunWithEditableNonDedVATGroups();

        PurchaseHeader.Get(PurchaseHeader."Document Type", PurchaseHeader."No.");
        NonDedVATGroupMgt.CalculateStatistics(PurchaseHeader, PurchaseLine, 0, TempVATAmountLine, TempNonDedVATGroup);
        TempNonDedVATGroup.FindLast();
        asserterror NonDedVATGroupMgt.UpdateStatisticsAmount(
            PurchaseHeader, TempVATAmountLine, TempNonDedVATGroup, TempNonDedVATGroup.FieldNo("Invoice Discount Amount"), 10);
        Assert.ExpectedError('Invoice discounts are calculated automatically');
    end;

    [ModalPageHandler]
    procedure AutomaticDiscountStatisticsHandler(var NonDedVATStatistics: TestPage "Non-Ded. VAT Statistics")
    begin
        NonDedVATStatistics.Last();
        Assert.IsFalse(NonDedVATStatistics."Invoice Discount Amount".Editable(), 'Automatic vendor discounts cannot be overridden by group.');
        Assert.IsTrue(NonDedVATStatistics."VAT Amount".Editable(), 'Automatic discounts do not disable otherwise allowed VAT differences.');
    end;

    [Test]
    procedure PostedStatisticsPreserveStoredAmounts()
    var
        TempPurchInvHeader: Record "Purch. Inv. Header" temporary;
        TempPurchInvLine: Record "Purch. Inv. Line" temporary;
        PurchaseHeader: Record "Purchase Header";
        GeneralLedgerSetup: Record "General Ledger Setup";
        TempVATAmountLine: Record "VAT Amount Line";
        TempNonDedVATGroup: Record "Non-Ded. VAT Group";
        NonDedVATGroupMgt: Codeunit "Non-Ded. VAT Group Mgt.";
    begin
        // [SCENARIO] Historical amounts and manual differences are not recalculated at today's precision.
        CreatePostedStatisticsFixture(TempPurchInvHeader, TempPurchInvLine);
        TempPurchInvLine.FindLast();
        TempPurchInvLine."Amount Including VAT" := 120.02;
        TempPurchInvLine."VAT Difference" := 0.02;
        TempPurchInvLine."Non-Deductible VAT Amount" := 10.02;
        TempPurchInvLine."Non-Deductible VAT Diff." := 0.02;
        TempPurchInvLine.Modify();
        GeneralLedgerSetup.Get();
        GeneralLedgerSetup."Amount Rounding Precision" := 0.1;
        GeneralLedgerSetup.Modify();

        NonDedVATGroupMgt.CalculatePostedStatistics(
            TempPurchInvHeader, TempPurchInvLine, PurchaseHeader, TempVATAmountLine, TempNonDedVATGroup);

        VerifyStatisticsTotals(TempVATAmountLine, TempNonDedVATGroup, 200, 40.02, 50, 10.02);
        TempNonDedVATGroup.FindLast();
        TempNonDedVATGroup.TestField(Captured, true);
        TempNonDedVATGroup.TestField("Captured Rate", 50);
        TempNonDedVATGroup.TestField("Source Table ID", Database::"Purch. Inv. Line");
        TempNonDedVATGroup.TestField("VAT Difference", 0.02);
        TempPurchInvLine.FindLast();
        TempPurchInvLine.TestField("Non-Deductible VAT Amount", 10.02);
    end;

    [Test]
    procedure PostedStatisticsKeepLegacyZeroSeparate()
    var
        TempPurchInvHeader: Record "Purch. Inv. Header" temporary;
        TempPurchInvLine: Record "Purch. Inv. Line" temporary;
        PurchaseHeader: Record "Purchase Header";
        TempVATAmountLine: Record "VAT Amount Line";
        TempNonDedVATGroup: Record "Non-Ded. VAT Group";
        NonDedVATGroupMgt: Codeunit "Non-Ded. VAT Group Mgt.";
    begin
        // [SCENARIO] A stored legacy zero is not classified as captured zero.
        CreatePostedStatisticsFixture(TempPurchInvHeader, TempPurchInvLine);
        TempPurchInvLine.FindFirst();
        TempPurchInvLine."Line No." := 30000;
        TempPurchInvLine."Non-Ded. VAT Rate State" := TempPurchInvLine."Non-Ded. VAT Rate State"::Uninitialized;
        TempPurchInvLine.Insert();

        NonDedVATGroupMgt.CalculatePostedStatistics(
            TempPurchInvHeader, TempPurchInvLine, PurchaseHeader, TempVATAmountLine, TempNonDedVATGroup);

        Assert.RecordCount(TempNonDedVATGroup, 3);
        TempNonDedVATGroup.SetRange(Captured, false);
        Assert.RecordCount(TempNonDedVATGroup, 1);
        TempVATAmountLine.FindFirst();
        TempVATAmountLine.TestField("VAT Base", 300);
        TempVATAmountLine.TestField("Non-Deductible VAT Amount", 10);
    end;

    [Test]
    procedure PostedCreditsPreserveSignedTaxableBases()
    var
        TempPurchInvHeader: Record "Purch. Inv. Header" temporary;
        TempPurchInvLine: Record "Purch. Inv. Line" temporary;
        TempPurchCrMemoHeader: Record "Purch. Cr. Memo Hdr." temporary;
        TempPurchCrMemoLine: Record "Purch. Cr. Memo Line" temporary;
        PurchaseHeader: Record "Purchase Header";
        TempVATAmountLine: Record "VAT Amount Line";
        TempNonDedVATGroup: Record "Non-Ded. VAT Group";
        NonDedVATGroupMgt: Codeunit "Non-Ded. VAT Group Mgt.";
    begin
        // [SCENARIO] Credit statistics retain stored signed ND and discounted taxable bases without the legacy negative clamp.
        CreatePostedStatisticsFixture(TempPurchInvHeader, TempPurchInvLine);
        TempPurchCrMemoHeader.TransferFields(TempPurchInvHeader, false, true);
        TempPurchCrMemoHeader."No." := TempPurchInvHeader."No.";
        TempPurchCrMemoHeader.Insert();
        TempPurchInvLine.FindLast();
        TempPurchCrMemoLine.TransferFields(TempPurchInvLine, false, true);
        TempPurchCrMemoLine."Document No." := TempPurchCrMemoHeader."No.";
        TempPurchCrMemoLine."Line No." := 10000;
        TempPurchCrMemoLine."Non-Ded. VAT Rate State" := TempPurchInvLine."Non-Ded. VAT Rate State";
        TempPurchCrMemoLine."Line Amount" := -100;
        TempPurchCrMemoLine.Amount := -100;
        TempPurchCrMemoLine."VAT Base Amount" := -98;
        TempPurchCrMemoLine."Amount Including VAT" := -119.61;
        TempPurchCrMemoLine."Non-Deductible VAT Base" := -49;
        TempPurchCrMemoLine."Non-Deductible VAT Amount" := -9.81;
        TempPurchCrMemoLine."Non-Deductible VAT Diff." := -0.01;
        TempPurchCrMemoLine.Insert();

        NonDedVATGroupMgt.CalculatePostedStatistics(
            TempPurchCrMemoHeader, TempPurchCrMemoLine, PurchaseHeader, TempVATAmountLine, TempNonDedVATGroup);

        TempNonDedVATGroup.FindFirst();
        TempNonDedVATGroup.TestField("Source Table ID", Database::"Purch. Cr. Memo Line");
        TempNonDedVATGroup.TestField("Taxable Base", -98);
        TempNonDedVATGroup.TestField("Non-Deductible VAT Base", -49);
        TempNonDedVATGroup.TestField("Deductible VAT Base", -49);
        TempNonDedVATGroup.TestField("Non-Deductible VAT Amount", -9.81);
        TempNonDedVATGroup.TestField("Deductible VAT Amount", -9.8);
    end;

    [Test]
    procedure PostedStatisticsRejectLiveTransport()
    var
        TempPurchInvHeader: Record "Purch. Inv. Header" temporary;
        TempPurchInvLine: Record "Purch. Inv. Line" temporary;
        PurchaseHeader: Record "Purchase Header";
        TempVATAmountLine: Record "VAT Amount Line";
        TempNonDedVATGroup: Record "Non-Ded. VAT Group";
        TempCopiedVATAmountLine: Record "VAT Amount Line";
        TempCopiedNonDedVATGroup: Record "Non-Ded. VAT Group";
        NonDedVATGroupMgt: Codeunit "Non-Ded. VAT Group Mgt.";
    begin
        // [SCENARIO] Matching document numbers cannot turn stored history into a live editing pair.
        CreatePostedStatisticsFixture(TempPurchInvHeader, TempPurchInvLine);
        NonDedVATGroupMgt.CalculatePostedStatistics(
            TempPurchInvHeader, TempPurchInvLine, PurchaseHeader, TempVATAmountLine, TempNonDedVATGroup);

        asserterror NonDedVATGroupMgt.CopyStatistics(
            PurchaseHeader, 0, TempVATAmountLine, TempNonDedVATGroup, TempCopiedVATAmountLine, TempCopiedNonDedVATGroup);

        Assert.ExpectedError('Source Table ID');
        Assert.RecordCount(TempNonDedVATGroup, 2);
        Assert.RecordIsEmpty(TempCopiedNonDedVATGroup);
        TempNonDedVATGroup.FindLast();

        asserterror NonDedVATGroupMgt.GetPostingRemainder(TempNonDedVATGroup, TempCopiedNonDedVATGroup);

        Assert.ExpectedError('Source Table ID');
        Assert.RecordIsEmpty(TempCopiedNonDedVATGroup);
    end;

    [Test]
    procedure PostedStatisticsPreserveFiltersAndDetachCopies()
    var
        TempPurchInvHeader: Record "Purch. Inv. Header" temporary;
        TempPurchInvLine: Record "Purch. Inv. Line" temporary;
        PurchaseHeader: Record "Purchase Header";
        TempVATAmountLine: Record "VAT Amount Line";
        TempNonDedVATGroup: Record "Non-Ded. VAT Group";
        NonDedVATGroupMgt: Codeunit "Non-Ded. VAT Group Mgt.";
        NonDedVATStatistics: Page "Non-Ded. VAT Statistics";
        SourceFilters: Text;
    begin
        // [SCENARIO] Filtered report transport preserves its caller; posted page output is a detached, General-only pair.
        CreatePostedStatisticsFixture(TempPurchInvHeader, TempPurchInvLine);
        TempPurchInvLine.FindLast();
        TempPurchInvLine.SetRange("Line No.", TempPurchInvLine."Line No.");
        SourceFilters := TempPurchInvLine.GetFilters();
        NonDedVATGroupMgt.CalculatePostedStatistics(
            TempPurchInvHeader, TempPurchInvLine, PurchaseHeader, TempVATAmountLine, TempNonDedVATGroup);
        Assert.AreEqual(SourceFilters, TempPurchInvLine.GetFilters(), 'Posted source filters must not change.');
        Assert.RecordCount(TempNonDedVATGroup, 1);
        TempNonDedVATGroup.FindFirst();
        TempNonDedVATGroup.TestField("Non-Deductible VAT Amount", 10);

        TempPurchInvLine.Reset();
        NonDedVATStatistics.SetPostedDocument(TempPurchInvHeader, TempPurchInvLine);
        NonDedVATStatistics.GetBuffers(0, TempVATAmountLine, TempNonDedVATGroup);
        TempNonDedVATGroup.DeleteAll();
        NonDedVATStatistics.GetBuffers(0, TempVATAmountLine, TempNonDedVATGroup);
        Assert.RecordCount(TempNonDedVATGroup, 2);
        asserterror NonDedVATStatistics.GetBuffers(1, TempVATAmountLine, TempNonDedVATGroup);
        Assert.ExpectedError('have not been supplied');
    end;

    [Test]
    procedure InvoicingEditsPreserveOtherQuantityDiscounts()
    var
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        TempVATAmountLine: Record "VAT Amount Line";
        TempNonDedVATGroup: Record "Non-Ded. VAT Group";
        NonDedVATGroupMgt: Codeunit "Non-Ded. VAT Group Mgt.";
    begin
        // [SCENARIO] Raising a quarter-quantity discount preserves the other three quarters' existing allocation.
        CreateStatisticsPurchaseFixture(PurchaseHeader, true);
        ConfigureGroupEditing();
        PurchaseHeader.Get(PurchaseHeader."Document Type", PurchaseHeader."No.");
        NonDedVATGroupMgt.CalculateStatistics(PurchaseHeader, PurchaseLine, 0, TempVATAmountLine, TempNonDedVATGroup);
        TempNonDedVATGroup.FindLast();
        NonDedVATGroupMgt.UpdateStatisticsAmount(
            PurchaseHeader, TempVATAmountLine, TempNonDedVATGroup, TempNonDedVATGroup.FieldNo("Invoice Discount Amount"), 20);
        NonDedVATGroupMgt.CalculateStatistics(PurchaseHeader, PurchaseLine, 1, TempVATAmountLine, TempNonDedVATGroup);
        TempNonDedVATGroup.FindLast();

        NonDedVATGroupMgt.UpdateStatisticsAmount(
            PurchaseHeader, 1, TempVATAmountLine, TempNonDedVATGroup, TempNonDedVATGroup.FieldNo("Invoice Discount Amount"), 10);

        PurchaseHeader.TestField("Invoice Discount Value", 25);
        TempNonDedVATGroup.TestField("Non-Deductible VAT Amount", 1.5);
        PurchaseLine.SetRange("Document Type", PurchaseHeader."Document Type");
        PurchaseLine.SetRange("Document No.", PurchaseHeader."No.");
        PurchaseLine.FindLast();
        PurchaseLine.TestField("Inv. Discount Amount", 25);
        PurchaseLine.TestField("Inv. Disc. Amount to Invoice", 10);
        PurchaseLine.TestField("Non-Deductible VAT Base", 37.5);
        PurchaseLine.TestField("Non-Deductible VAT Amount", 7.5);
        NonDedVATGroupMgt.UpdateStatisticsAmount(
            PurchaseHeader, 1, TempVATAmountLine, TempNonDedVATGroup, TempNonDedVATGroup.FieldNo("Invoice Discount Amount"), 15);
        PurchaseHeader.TestField("Invoice Discount Value", 30);
        TempNonDedVATGroup.TestField("Non-Deductible VAT Amount", 1);
        PurchaseLine.FindLast();
        PurchaseLine.TestField("Inv. Discount Amount", 30);
        PurchaseLine.TestField("Inv. Disc. Amount to Invoice", 15);
        PurchaseLine.TestField("Non-Deductible VAT Amount", 7);
    end;

    [Test]
    procedure InvoicingEditorCoordinatesInitialAmountMode()
    var
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        TempVATAmountLine: Record "VAT Amount Line";
        TempNonDedVATGroup: Record "Non-Ded. VAT Group";
        NonDedVATGroupMgt: Codeunit "Non-Ded. VAT Group Mgt.";
    begin
        // [SCENARIO] The first partial discount edit deliberately establishes manual header policy and full-line amounts.
        CreateStatisticsPurchaseFixture(PurchaseHeader, true);
        ConfigureGroupEditing();
        PurchaseHeader.Get(PurchaseHeader."Document Type", PurchaseHeader."No.");
        NonDedVATGroupMgt.CalculateStatistics(PurchaseHeader, PurchaseLine, 1, TempVATAmountLine, TempNonDedVATGroup);
        TempNonDedVATGroup.FindLast();

        NonDedVATGroupMgt.UpdateStatisticsAmount(
            PurchaseHeader, 1, TempVATAmountLine, TempNonDedVATGroup, TempNonDedVATGroup.FieldNo("Invoice Discount Amount"), 5);

        PurchaseHeader.TestField("Invoice Discount Calculation", PurchaseHeader."Invoice Discount Calculation"::Amount);
        PurchaseHeader.TestField("Invoice Discount Value", 5);
        TempNonDedVATGroup.TestField("Non-Deductible VAT Amount", 2);
        PurchaseLine.SetRange("Document Type", PurchaseHeader."Document Type");
        PurchaseLine.SetRange("Document No.", PurchaseHeader."No.");
        PurchaseLine.FindLast();
        PurchaseLine.TestField("Inv. Discount Amount", 5);
        PurchaseLine.TestField("Inv. Disc. Amount to Invoice", 5);
        PurchaseLine.TestField("Non-Deductible VAT Amount", 9.5);
    end;

    [Test]
    procedure LegacyVATCalculationRejectsMixedGroups()
    var
        PurchaseHeader: Record "Purchase Header";
        TempPurchaseLine: Record "Purchase Line" temporary;
        TempVATAmountLine: Record "VAT Amount Line";
    begin
        // [SCENARIO] The old scalar API cannot flatten an explicitly mixed source.
        CreatePurchaseRateGroupFixture(PurchaseHeader, TempPurchaseLine, 100, false);

        asserterror TempPurchaseLine.CalcVATAmountLines(0, PurchaseHeader, TempPurchaseLine, TempVATAmountLine);

        Assert.ExpectedError('require the paired VAT amount-line and rate-group operations');
        Assert.RecordIsEmpty(TempVATAmountLine);
        TempPurchaseLine.FindLast();
        TempPurchaseLine.TestField("Non-Deductible VAT Amount", 10);
    end;

    [Test]
    procedure LegacyVATUpdatesRejectMixedGroups()
    var
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        TempVATAmountLine: Record "VAT Amount Line";
        TempNonDedVATGroup: Record "Non-Ded. VAT Group";
        NonDedVATGroupMgt: Codeunit "Non-Ded. VAT Group Mgt.";
    begin
        // [SCENARIO] An envelope-only editor cannot write a mixed document.
        CreateStatisticsPurchaseFixture(PurchaseHeader, false);
        NonDedVATGroupMgt.CalculateStatistics(PurchaseHeader, PurchaseLine, 0, TempVATAmountLine, TempNonDedVATGroup);
        TempVATAmountLine.ModifyAll(Modified, true);

        asserterror PurchaseLine.UpdateVATOnLines(0, PurchaseHeader, PurchaseLine, TempVATAmountLine);

        Assert.ExpectedError('require the paired VAT amount-line and rate-group operations');
        PurchaseLine.SetRange("Document Type", PurchaseHeader."Document Type");
        PurchaseLine.SetRange("Document No.", PurchaseHeader."No.");
        PurchaseLine.FindLast();
        PurchaseLine.TestField("Non-Deductible VAT Amount", 10);
        PurchaseLine.TestField("VAT Difference", 0);
    end;

    [Test]
    procedure SingleCapturedRateRetainsScalarCalculation()
    var
        PurchaseHeader: Record "Purchase Header";
        TempPurchaseLine: Record "Purchase Line" temporary;
        TempVATAmountLine: Record "VAT Amount Line";
        NonDedVATGroupMgt: Codeunit "Non-Ded. VAT Group Mgt.";
    begin
        // [SCENARIO] The unchanged scalar result remains available for a homogeneous captured rate.
        CreatePurchaseRateGroupFixture(PurchaseHeader, TempPurchaseLine, 100, false);
        TempPurchaseLine.FindLast();
        TempPurchaseLine."Non-Deductible VAT %" := 0;
        TempPurchaseLine."Non-Deductible VAT Base" := 0;
        TempPurchaseLine."Non-Deductible VAT Amount" := 0;
        TempPurchaseLine.Modify();
        Assert.IsFalse(NonDedVATGroupMgt.RequiresRateGroups(PurchaseHeader, TempPurchaseLine), 'One captured rate retains its legacy API capability.');

        TempPurchaseLine.CalcVATAmountLines(0, PurchaseHeader, TempPurchaseLine, TempVATAmountLine);

        TempVATAmountLine.FindFirst();
        TempVATAmountLine.TestField("VAT Base", 200);
        TempVATAmountLine.TestField("VAT Amount", 40);
        TempVATAmountLine.TestField("Non-Deductible VAT Amount", 0);
    end;

    [Test]
    procedure PersistedInvoiceEditsRejectFilteredPairs()
    var
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        TempVATAmountLine: Record "VAT Amount Line";
        TempNonDedVATGroup: Record "Non-Ded. VAT Group";
        NonDedVATGroupMgt: Codeunit "Non-Ded. VAT Group Mgt.";
    begin
        // [SCENARIO] Full-line coordination cannot treat a filtered rate projection as the full document.
        CreateStatisticsPurchaseFixture(PurchaseHeader, true);
        ConfigureGroupEditing();
        PurchaseLine.SetRange("Document Type", PurchaseHeader."Document Type");
        PurchaseLine.SetRange("Document No.", PurchaseHeader."No.");
        PurchaseLine.FindLast();
        PurchaseLine.SetRange("Line No.", PurchaseLine."Line No.");
        NonDedVATGroupMgt.CalculateStatistics(PurchaseHeader, PurchaseLine, 1, TempVATAmountLine, TempNonDedVATGroup);
        TempNonDedVATGroup.FindFirst();

        asserterror NonDedVATGroupMgt.UpdateNonDeductibleVATAmount(
            PurchaseHeader, PurchaseLine, 1, TempVATAmountLine, TempNonDedVATGroup, 2.51);

        Assert.ExpectedError('do not match the purchase calculation scope');
        PurchaseLine.FindFirst();
        PurchaseLine.TestField("Non-Deductible VAT Amount", 10);
        PurchaseLine.TestField("Non-Deductible VAT Diff.", 0);
    end;

    [Test]
    procedure PartialDiscountsKeepFullDeferralSchedules()
    var
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        DeferralTemplate: Record "Deferral Template";
        DeferralHeader: Record "Deferral Header";
        TempVATAmountLine: Record "VAT Amount Line";
        TempNonDedVATGroup: Record "Non-Ded. VAT Group";
        NonDedVATGroupMgt: Codeunit "Non-Ded. VAT Group Mgt.";
    begin
        // [SCENARIO] Editing one quarter's discount updates the whole-line schedule, not a quarter-sized replacement.
        CreateStatisticsPurchaseFixture(PurchaseHeader, true);
        ConfigureGroupEditing();
        LibraryERM.CreateDeferralTemplate(DeferralTemplate, DeferralTemplate."Calc. Method", DeferralTemplate."Start Date", 1);
        DeferralTemplate."Deferral %" := 100;
        DeferralTemplate.Modify();
        PurchaseLine.SetRange("Document Type", PurchaseHeader."Document Type");
        PurchaseLine.SetRange("Document No.", PurchaseHeader."No.");
        PurchaseLine.FindLast();
        PurchaseLine."Deferral Code" := DeferralTemplate."Deferral Code";
        PurchaseLine.Modify();
        PurchaseLine.UpdateDeferralAmounts();
        PurchaseHeader.Get(PurchaseHeader."Document Type", PurchaseHeader."No.");
        NonDedVATGroupMgt.CalculateStatistics(PurchaseHeader, PurchaseLine, 1, TempVATAmountLine, TempNonDedVATGroup);
        TempNonDedVATGroup.FindLast();

        NonDedVATGroupMgt.UpdateStatisticsAmount(
            PurchaseHeader, 1, TempVATAmountLine, TempNonDedVATGroup, TempNonDedVATGroup.FieldNo("Invoice Discount Amount"), 5);

        PurchaseLine.FindLast();
        PurchaseLine.TestField("Non-Deductible VAT Amount", 9.5);
        PurchaseLine.TestField("VAT Base Amount", 95);
        DeferralHeader.Get(
            DeferralHeader."Deferral Doc. Type"::Purchase, '', '', PurchaseHeader."Document Type".AsInteger(),
            PurchaseHeader."No.", PurchaseLine."Line No.");
        DeferralHeader.TestField("Initial Amount to Defer", 95);
    end;

    [Test]
    procedure PartialDifferencesStayWithInvoicingLines()
    var
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        TempVATAmountLine: Record "VAT Amount Line";
        TempNonDedVATGroup: Record "Non-Ded. VAT Group";
        NonDedVATGroupMgt: Codeunit "Non-Ded. VAT Group Mgt.";
        OriginalLineNo: Integer;
    begin
        // [SCENARIO] Full-line cost recalculation cannot move an invoice difference to another line of the same rate.
        CreateStatisticsPurchaseFixture(PurchaseHeader, true);
        ConfigureGroupEditing();
        PurchaseLine.SetRange("Document Type", PurchaseHeader."Document Type");
        PurchaseLine.SetRange("Document No.", PurchaseHeader."No.");
        PurchaseLine.FindLast();
        OriginalLineNo := PurchaseLine."Line No.";
        PurchaseLine."Line No." += 10000;
        PurchaseLine.Insert();
        PurchaseLine.Get(PurchaseHeader."Document Type", PurchaseHeader."No.", OriginalLineNo);
        PurchaseLine."Qty. to Invoice" := 0;
        PurchaseLine."Qty. to Invoice (Base)" := 0;
        PurchaseLine.Modify();
        NonDedVATGroupMgt.CalculateStatistics(PurchaseHeader, PurchaseLine, 1, TempVATAmountLine, TempNonDedVATGroup);
        TempNonDedVATGroup.FindLast();

        NonDedVATGroupMgt.UpdateNonDeductibleVATAmount(
            PurchaseHeader, PurchaseLine, 1, TempVATAmountLine, TempNonDedVATGroup, 2.51);

        TempNonDedVATGroup.TestField("Non-Deductible VAT Amount", 2.51);
        PurchaseLine.Get(PurchaseHeader."Document Type", PurchaseHeader."No.", OriginalLineNo);
        PurchaseLine.TestField("Non-Deductible VAT Diff.", 0);
        PurchaseLine.FindLast();
        PurchaseLine.TestField("Non-Deductible VAT Diff.", 0.01);
        PurchaseLine.TestField("Non-Deductible VAT Amount", 10);
    end;

    [Test]
    procedure PartialDifferencesRetainCalculatedDiscountPolicy()
    var
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        TempVATAmountLine: Record "VAT Amount Line";
        TempNonDedVATGroup: Record "Non-Ded. VAT Group";
        NonDedVATGroupMgt: Codeunit "Non-Ded. VAT Group Mgt.";
    begin
        // [SCENARIO] Normalizing a calculated invoice discount is not a new whole-line discount allocation.
        CreateStatisticsPurchaseFixture(PurchaseHeader, true);
        ConfigureGroupEditing();
        PurchaseHeader.Get(PurchaseHeader."Document Type", PurchaseHeader."No.");
        NonDedVATGroupMgt.CalculateStatistics(PurchaseHeader, PurchaseLine, 0, TempVATAmountLine, TempNonDedVATGroup);
        TempNonDedVATGroup.FindLast();
        NonDedVATGroupMgt.UpdateStatisticsAmount(
            PurchaseHeader, TempVATAmountLine, TempNonDedVATGroup, TempNonDedVATGroup.FieldNo("Invoice Discount Amount"), 20);
        PurchaseHeader."Invoice Discount Calculation" := PurchaseHeader."Invoice Discount Calculation"::None;
        PurchaseHeader."Invoice Discount Value" := 0;
        PurchaseHeader.Modify();
        PurchaseHeader.Get(PurchaseHeader."Document Type", PurchaseHeader."No.");
        PurchaseLine.SetRange("Document Type", PurchaseHeader."Document Type");
        PurchaseLine.SetRange("Document No.", PurchaseHeader."No.");
        PurchaseLine.FindLast();
        PurchaseLine."Inv. Disc. Amount to Invoice" := 0;
        PurchaseLine.Modify();
        NonDedVATGroupMgt.CalculateStatistics(PurchaseHeader, PurchaseLine, 1, TempVATAmountLine, TempNonDedVATGroup);
        TempNonDedVATGroup.FindLast();

        NonDedVATGroupMgt.UpdateStatisticsAmount(
            PurchaseHeader, 1, TempVATAmountLine, TempNonDedVATGroup, TempNonDedVATGroup.FieldNo("Non-Deductible VAT Amount"), 2.01);

        PurchaseHeader.TestField("Invoice Discount Calculation", PurchaseHeader."Invoice Discount Calculation"::None);
        PurchaseHeader.TestField("Invoice Discount Value", 0);
        PurchaseLine.FindLast();
        PurchaseLine.TestField("Inv. Discount Amount", 20);
        PurchaseLine.TestField("Inv. Disc. Amount to Invoice", 5);
        PurchaseLine.TestField("Non-Deductible VAT Amount", 8.01);
        NonDedVATGroupMgt.UpdateStatisticsAmount(
            PurchaseHeader, 1, TempVATAmountLine, TempNonDedVATGroup, TempNonDedVATGroup.FieldNo("Invoice Discount Amount"), 10);
        PurchaseHeader.TestField("Invoice Discount Calculation", PurchaseHeader."Invoice Discount Calculation"::Amount);
        PurchaseHeader.TestField("Invoice Discount Value", 25);
        PurchaseLine.FindLast();
        PurchaseLine.TestField("Inv. Discount Amount", 25);
        PurchaseLine.TestField("Inv. Disc. Amount to Invoice", 10);
        PurchaseLine.TestField("Non-Deductible VAT Amount", 7.5);
    end;

    [Test]
    procedure PartialDifferencesRespectFullDocumentLimits()
    var
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        TempVATAmountLine: Record "VAT Amount Line";
        TempNonDedVATGroup: Record "Non-Ded. VAT Group";
        NonDedVATGroupMgt: Codeunit "Non-Ded. VAT Group Mgt.";
        OriginalLineNo: Integer;
    begin
        // [SCENARIO] Partial edits include existing differences on quantities outside the invoice in the document limit.
        CreateStatisticsPurchaseFixture(PurchaseHeader, true);
        ConfigureGroupEditing();
        PurchaseLine.SetRange("Document Type", PurchaseHeader."Document Type");
        PurchaseLine.SetRange("Document No.", PurchaseHeader."No.");
        PurchaseLine.FindLast();
        OriginalLineNo := PurchaseLine."Line No.";
        PurchaseLine."Line No." += 10000;
        PurchaseLine."Qty. to Invoice" := 0;
        PurchaseLine."Qty. to Invoice (Base)" := 0;
        PurchaseLine."Non-Deductible VAT Diff." := 0.1;
        PurchaseLine."Non-Deductible VAT Amount" := 10.1;
        PurchaseLine.Insert();
        NonDedVATGroupMgt.CalculateStatistics(PurchaseHeader, PurchaseLine, 1, TempVATAmountLine, TempNonDedVATGroup);
        TempNonDedVATGroup.FindLast();

        asserterror NonDedVATGroupMgt.UpdateNonDeductibleVATAmount(
            PurchaseHeader, PurchaseLine, 1, TempVATAmountLine, TempNonDedVATGroup, 2.51);

        Assert.ExpectedError('must not exceed');
        PurchaseLine.Get(PurchaseHeader."Document Type", PurchaseHeader."No.", OriginalLineNo);
        PurchaseLine.TestField("Non-Deductible VAT Diff.", 0);
        PurchaseLine.TestField("Non-Deductible VAT Amount", 10);
    end;

    [Test]
    procedure StatisticsBuffersRetainMixedRatesAndFullVAT()
    var
        PurchaseHeader: Record "Purchase Header";
        TempPurchaseLine: Record "Purchase Line" temporary;
        TempVATAmountLine: Record "VAT Amount Line";
        TempNonDedVATGroup: Record "Non-Ded. VAT Group";
        NonDedVATGroupMgt: Codeunit "Non-Ded. VAT Group Mgt.";
        NonDedVATStatistics: Page "Non-Ded. VAT Statistics";
    begin
        // [SCENARIO] Read-only statistics carry distinct zero/fifty groups and their full-tax envelope together.
        CreatePurchaseRateGroupFixture(PurchaseHeader, TempPurchaseLine, 100, false);
        NonDedVATGroupMgt.CalculateStatistics(PurchaseHeader, TempPurchaseLine, 0, TempVATAmountLine, TempNonDedVATGroup);
        NonDedVATStatistics.SetBuffers(PurchaseHeader, 0, TempVATAmountLine, TempNonDedVATGroup);
        TempVATAmountLine.DeleteAll();
        TempNonDedVATGroup.DeleteAll();
        Clear(NonDedVATGroupMgt);

        NonDedVATStatistics.GetBuffers(0, TempVATAmountLine, TempNonDedVATGroup);

        VerifyStatisticsTotals(TempVATAmountLine, TempNonDedVATGroup, 200, 40, 50, 10);
        TempVATAmountLine.FindFirst();
        TempNonDedVATGroup.Get(
            TempVATAmountLine."VAT Identifier", TempVATAmountLine."VAT Calculation Type", TempVATAmountLine."Tax Group Code",
            TempVATAmountLine."Use Tax", true, true, 0);
        TempNonDedVATGroup.TestField("Non-Deductible VAT Amount", 0);
        TempNonDedVATGroup.Get(
            TempVATAmountLine."VAT Identifier", TempVATAmountLine."VAT Calculation Type", TempVATAmountLine."Tax Group Code",
            TempVATAmountLine."Use Tax", true, true, 50);
        TempNonDedVATGroup.TestField("Non-Deductible VAT Amount", 10);
    end;

    [Test]
    procedure PurchaseStatisticsEntryPointUsesCapturedSourceRates()
    var
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        TempVATAmountLine: Record "VAT Amount Line";
        TempNonDedVATGroup: Record "Non-Ded. VAT Group";
        PurchaseStatistics: Page "Purchase Statistics";
    begin
        // [SCENARIO] The internal invoice-statistics entry point reads source authority without updating live lines.
        CreateStatisticsPurchaseFixture(PurchaseHeader, false);
        PurchaseStatistics.SetRecord(PurchaseHeader);

        PurchaseStatistics.GetNonDedVATStatistics(TempVATAmountLine, TempNonDedVATGroup);

        VerifyStatisticsTotals(TempVATAmountLine, TempNonDedVATGroup, 200, 40, 50, 10);
        PurchaseLine.SetRange("Document Type", PurchaseHeader."Document Type");
        PurchaseLine.SetRange("Document No.", PurchaseHeader."No.");
        PurchaseLine.FindFirst();
        PurchaseLine.TestField("Non-Deductible VAT %", 0);
        PurchaseLine.TestField(Amount, 100);
        PurchaseLine.Next();
        PurchaseLine.TestField("Non-Deductible VAT %", 50);
        PurchaseLine.TestField("Non-Deductible VAT Amount", 10);
    end;

    [Test]
    procedure OrderStatisticsOwnThreeIndependentQuantityPairs()
    var
        PurchaseHeader: Record "Purchase Header";
        TempVATAmountLine: Record "VAT Amount Line";
        TempNonDedVATGroup: Record "Non-Ded. VAT Group";
        PurchaseOrderStatistics: Page "Purchase Order Statistics";
        NonDedVATStatistics: Page "Non-Ded. VAT Statistics";
        QuantityType: Integer;
    begin
        // [SCENARIO] General, invoice and receipt statistics use original quantities and retain independent pairs.
        CreateStatisticsPurchaseFixture(PurchaseHeader, true);
        PurchaseOrderStatistics.SetRecord(PurchaseHeader);
        for QuantityType := 0 to 2 do begin
            PurchaseOrderStatistics.GetNonDedVATStatistics(QuantityType, TempVATAmountLine, TempNonDedVATGroup);
            NonDedVATStatistics.SetBuffers(PurchaseHeader, QuantityType, TempVATAmountLine, TempNonDedVATGroup);
        end;
        Clear(PurchaseOrderStatistics);

        NonDedVATStatistics.GetBuffers(2, TempVATAmountLine, TempNonDedVATGroup);
        VerifyStatisticsTotals(TempVATAmountLine, TempNonDedVATGroup, 100, 20, 25, 5);
        TempNonDedVATGroup.FindFirst();
        TempNonDedVATGroup.TestField("Quantity Type", 2);
        NonDedVATStatistics.GetBuffers(0, TempVATAmountLine, TempNonDedVATGroup);
        VerifyStatisticsTotals(TempVATAmountLine, TempNonDedVATGroup, 200, 40, 50, 10);
        TempNonDedVATGroup.FindFirst();
        TempNonDedVATGroup.TestField("Quantity Type", 0);
        NonDedVATStatistics.GetBuffers(1, TempVATAmountLine, TempNonDedVATGroup);
        VerifyStatisticsTotals(TempVATAmountLine, TempNonDedVATGroup, 50, 10, 12.5, 2.5);
        TempNonDedVATGroup.FindFirst();
        TempNonDedVATGroup.TestField("Quantity Type", 1);
    end;

    [Test]
    procedure StatisticsCalculationPreservesSourceAndFilters()
    var
        PurchaseHeader: Record "Purchase Header";
        TempPurchaseLine: Record "Purchase Line" temporary;
        TempVATAmountLine: Record "VAT Amount Line";
        TempNonDedVATGroup: Record "Non-Ded. VAT Group";
        NonDedVATGroupMgt: Codeunit "Non-Ded. VAT Group Mgt.";
        SourceView: Text;
    begin
        // [SCENARIO] A filtered statistics calculation works on a snapshot and cannot redistribute source amounts.
        CreatePurchaseRateGroupFixture(PurchaseHeader, TempPurchaseLine, 100, false);
        TempPurchaseLine.FindLast();
        TempPurchaseLine.SetRange("Line No.", TempPurchaseLine."Line No.");
        TempPurchaseLine."Non-Deductible VAT Amount" := 777;
        TempPurchaseLine.Modify();
        TempPurchaseLine.Mark(true);
        TempPurchaseLine.MarkedOnly(true);
        SourceView := TempPurchaseLine.GetView(false);

        NonDedVATGroupMgt.CalculateStatistics(PurchaseHeader, TempPurchaseLine, 0, TempVATAmountLine, TempNonDedVATGroup);

        Assert.AreEqual(SourceView, TempPurchaseLine.GetView(false), PreflightChangedFiltersErr);
        Assert.IsTrue(TempPurchaseLine.MarkedOnly(), PreflightChangedFiltersErr);
        Assert.RecordCount(TempNonDedVATGroup, 1);
        TempVATAmountLine.FindFirst();
        TempVATAmountLine.TestField("Non-Deductible VAT Amount", 10);
        TempPurchaseLine.FindFirst();
        TempPurchaseLine.TestField("Non-Deductible VAT Amount", 777);
    end;

    [Test]
    procedure StatisticsEmptySelectionClearsBothOutputs()
    var
        PurchaseHeader: Record "Purchase Header";
        TempPurchaseLine: Record "Purchase Line" temporary;
        TempVATAmountLine: Record "VAT Amount Line";
        TempNonDedVATGroup: Record "Non-Ded. VAT Group";
        NonDedVATGroupMgt: Codeunit "Non-Ded. VAT Group Mgt.";
    begin
        // [SCENARIO] Recalculation with no selected lines removes both previous buffers, even when outputs are filtered.
        CreatePurchaseRateGroupFixture(PurchaseHeader, TempPurchaseLine, 100, false);
        NonDedVATGroupMgt.CalculateStatistics(PurchaseHeader, TempPurchaseLine, 0, TempVATAmountLine, TempNonDedVATGroup);
        TempVATAmountLine.SetRange("VAT Identifier", 'FILTERED');
        TempNonDedVATGroup.SetRange("Captured Rate", 0);
        TempPurchaseLine.SetRange("Line No.", -1);

        NonDedVATGroupMgt.CalculateStatistics(PurchaseHeader, TempPurchaseLine, 0, TempVATAmountLine, TempNonDedVATGroup);

        Assert.RecordIsEmpty(TempVATAmountLine);
        Assert.RecordIsEmpty(TempNonDedVATGroup);
    end;

    [Test]
    procedure StatisticsRejectEnvelopeWithoutRateGroups()
    var
        PurchaseHeader: Record "Purchase Header";
        TempPurchaseLine: Record "Purchase Line" temporary;
        TempVATAmountLine: Record "VAT Amount Line";
        TempNonDedVATGroup: Record "Non-Ded. VAT Group";
        NonDedVATGroupMgt: Codeunit "Non-Ded. VAT Group Mgt.";
        NonDedVATStatistics: Page "Non-Ded. VAT Statistics";
    begin
        // [SCENARIO] A table-290-only copy cannot recover missing rate groups or become a mixed-rate editor.
        CreatePurchaseRateGroupFixture(PurchaseHeader, TempPurchaseLine, 100, false);
        NonDedVATGroupMgt.CalculateStatistics(PurchaseHeader, TempPurchaseLine, 0, TempVATAmountLine, TempNonDedVATGroup);
        TempNonDedVATGroup.DeleteAll();

        asserterror NonDedVATStatistics.SetBuffers(PurchaseHeader, 0, TempVATAmountLine, TempNonDedVATGroup);

        Assert.ExpectedError('A non-deductible VAT group is missing');
    end;

    [Test]
    procedure StatisticsRejectMismatchedQuantityPair()
    var
        PurchaseHeader: Record "Purchase Header";
        TempPurchaseLine: Record "Purchase Line" temporary;
        TempVATAmountLine: Record "VAT Amount Line";
        TempNonDedVATGroup: Record "Non-Ded. VAT Group";
        NonDedVATGroupMgt: Codeunit "Non-Ded. VAT Group Mgt.";
        NonDedVATStatistics: Page "Non-Ded. VAT Statistics";
    begin
        // [SCENARIO] A general pair cannot be relabeled as an invoicing pair.
        CreatePurchaseRateGroupFixture(PurchaseHeader, TempPurchaseLine, 100, false);
        NonDedVATGroupMgt.CalculateStatistics(PurchaseHeader, TempPurchaseLine, 0, TempVATAmountLine, TempNonDedVATGroup);

        asserterror NonDedVATStatistics.SetBuffers(PurchaseHeader, 1, TempVATAmountLine, TempNonDedVATGroup);

        Assert.ExpectedError('do not match the purchase calculation scope');
    end;

    [Test]
    procedure StatisticsRejectUnavailableQuantityScope()
    var
        PurchaseHeader: Record "Purchase Header";
        TempPurchaseLine: Record "Purchase Line" temporary;
        TempVATAmountLine: Record "VAT Amount Line";
        TempNonDedVATGroup: Record "Non-Ded. VAT Group";
        NonDedVATGroupMgt: Codeunit "Non-Ded. VAT Group Mgt.";
        NonDedVATStatistics: Page "Non-Ded. VAT Statistics";
    begin
        // [SCENARIO] Missing receipt statistics cannot silently reuse the general pair.
        CreatePurchaseRateGroupFixture(PurchaseHeader, TempPurchaseLine, 100, false);
        NonDedVATGroupMgt.CalculateStatistics(PurchaseHeader, TempPurchaseLine, 0, TempVATAmountLine, TempNonDedVATGroup);
        NonDedVATStatistics.SetBuffers(PurchaseHeader, 0, TempVATAmountLine, TempNonDedVATGroup);

        asserterror NonDedVATStatistics.GetBuffers(2, TempVATAmountLine, TempNonDedVATGroup);

        Assert.ExpectedError('have not been supplied for this quantity scope');
    end;

    [Test]
    procedure StatisticsRejectChangedCurrencyScope()
    var
        PurchaseHeader: Record "Purchase Header";
        TempPurchaseLine: Record "Purchase Line" temporary;
        TempVATAmountLine: Record "VAT Amount Line";
        TempNonDedVATGroup: Record "Non-Ded. VAT Group";
        NonDedVATGroupMgt: Codeunit "Non-Ded. VAT Group Mgt.";
        NonDedVATStatistics: Page "Non-Ded. VAT Statistics";
    begin
        // [SCENARIO] Replacing one quantity scope after a header currency-factor change requires a fresh page.
        CreatePurchaseRateGroupFixture(PurchaseHeader, TempPurchaseLine, 100, false);
        NonDedVATGroupMgt.CalculateStatistics(PurchaseHeader, TempPurchaseLine, 0, TempVATAmountLine, TempNonDedVATGroup);
        NonDedVATStatistics.SetBuffers(PurchaseHeader, 0, TempVATAmountLine, TempNonDedVATGroup);
        PurchaseHeader."Currency Factor" += 1;

        asserterror NonDedVATStatistics.SetBuffers(PurchaseHeader, 0, TempVATAmountLine, TempNonDedVATGroup);

        Assert.ExpectedError('belong to a different purchase scope');
    end;

    [Test]
    procedure StatisticsRejectEditedGroupBuffers()
    var
        PurchaseHeader: Record "Purchase Header";
        TempPurchaseLine: Record "Purchase Line" temporary;
        TempVATAmountLine: Record "VAT Amount Line";
        TempNonDedVATGroup: Record "Non-Ded. VAT Group";
        NonDedVATGroupMgt: Codeunit "Non-Ded. VAT Group Mgt.";
        NonDedVATStatistics: Page "Non-Ded. VAT Statistics";
    begin
        // [SCENARIO] The read-only handoff cannot accept a buffer marked by an editor.
        CreatePurchaseRateGroupFixture(PurchaseHeader, TempPurchaseLine, 100, false);
        NonDedVATGroupMgt.CalculateStatistics(PurchaseHeader, TempPurchaseLine, 0, TempVATAmountLine, TempNonDedVATGroup);
        TempNonDedVATGroup.FindLast();
        TempNonDedVATGroup.Modified := true;
        TempNonDedVATGroup.Modify();

        asserterror NonDedVATStatistics.SetBuffers(PurchaseHeader, 0, TempVATAmountLine, TempNonDedVATGroup);

        Assert.ExpectedError('statistics are read-only');
    end;

    [Test]
    procedure StatisticsCopiesDoNotSharePageBuffers()
    var
        PurchaseHeader: Record "Purchase Header";
        TempPurchaseLine: Record "Purchase Line" temporary;
        TempVATAmountLine: Record "VAT Amount Line";
        TempNonDedVATGroup: Record "Non-Ded. VAT Group";
        NonDedVATGroupMgt: Codeunit "Non-Ded. VAT Group Mgt.";
        NonDedVATStatistics: Page "Non-Ded. VAT Statistics";
    begin
        // [SCENARIO] Editing or filtering a returned copy cannot change the page's operation-owned pair.
        CreatePurchaseRateGroupFixture(PurchaseHeader, TempPurchaseLine, 100, false);
        NonDedVATGroupMgt.CalculateStatistics(PurchaseHeader, TempPurchaseLine, 0, TempVATAmountLine, TempNonDedVATGroup);
        NonDedVATStatistics.SetBuffers(PurchaseHeader, 0, TempVATAmountLine, TempNonDedVATGroup);
        NonDedVATStatistics.GetBuffers(0, TempVATAmountLine, TempNonDedVATGroup);
        TempVATAmountLine.DeleteAll();
        TempNonDedVATGroup.DeleteAll();
        TempVATAmountLine.SetRange("VAT Identifier", 'FILTERED');
        TempNonDedVATGroup.SetRange("Captured Rate", 0);

        NonDedVATStatistics.GetBuffers(0, TempVATAmountLine, TempNonDedVATGroup);

        VerifyStatisticsTotals(TempVATAmountLine, TempNonDedVATGroup, 200, 40, 50, 10);
        NonDedVATGroupMgt.CopyStatistics(PurchaseHeader, 0, TempVATAmountLine, TempNonDedVATGroup, TempVATAmountLine, TempNonDedVATGroup);
        VerifyStatisticsTotals(TempVATAmountLine, TempNonDedVATGroup, 200, 40, 50, 10);
    end;

    [Test]
    procedure StatisticsConsecutiveDocumentsRequireFreshScope()
    var
        PurchaseHeader: Record "Purchase Header";
        TempPurchaseLine: Record "Purchase Line" temporary;
        TempVATAmountLine: Record "VAT Amount Line";
        TempNonDedVATGroup: Record "Non-Ded. VAT Group";
        NonDedVATGroupMgt: Codeunit "Non-Ded. VAT Group Mgt.";
        NonDedVATStatistics: Page "Non-Ded. VAT Statistics";
    begin
        // [SCENARIO] A new document cannot inherit the previous document's pair or quantity-scope availability.
        CreatePurchaseRateGroupFixture(PurchaseHeader, TempPurchaseLine, 100, false);
        NonDedVATGroupMgt.CalculateStatistics(PurchaseHeader, TempPurchaseLine, 0, TempVATAmountLine, TempNonDedVATGroup);
        NonDedVATStatistics.SetBuffers(PurchaseHeader, 0, TempVATAmountLine, TempNonDedVATGroup);
        CreatePurchaseRateGroupFixture(PurchaseHeader, TempPurchaseLine, 30, false);
        NonDedVATGroupMgt.CalculateStatistics(PurchaseHeader, TempPurchaseLine, 0, TempVATAmountLine, TempNonDedVATGroup);
        asserterror NonDedVATStatistics.SetBuffers(PurchaseHeader, 0, TempVATAmountLine, TempNonDedVATGroup);
        Assert.ExpectedError('belong to a different purchase scope');
        Clear(NonDedVATStatistics);

        NonDedVATStatistics.SetBuffers(PurchaseHeader, 0, TempVATAmountLine, TempNonDedVATGroup);
        NonDedVATStatistics.GetBuffers(0, TempVATAmountLine, TempNonDedVATGroup);

        VerifyStatisticsTotals(TempVATAmountLine, TempNonDedVATGroup, 60, 12, 15, 3);
        TempNonDedVATGroup.FindFirst();
        TempNonDedVATGroup.TestField("Document No.", PurchaseHeader."No.");
    end;

    [Test]
    procedure PostingBufferKeysPreserveLegacyAndCapturedZero()
    var
        TempInvoicePostingBuffer: Record "Invoice Posting Buffer";
        LegacyGroupID: Text;
    begin
        // [SCENARIO] Legacy percentages do not change the key; captured zero has an explicit suffix.
        TempInvoicePostingBuffer."G/L Account" := '1000';
        TempInvoicePostingBuffer."Dimension Set ID" := 17;
        TempInvoicePostingBuffer."Deferral Code" := 'DEF';
        TempInvoicePostingBuffer."Additional Grouping Identifier" := 'EXT';
        TempInvoicePostingBuffer."Non-Deductible VAT %" := 50;
        TempInvoicePostingBuffer.BuildPrimaryKey();
        LegacyGroupID := TempInvoicePostingBuffer."Group ID";
        TempInvoicePostingBuffer."Non-Deductible VAT %" := 0;
        TempInvoicePostingBuffer.BuildPrimaryKey();
        Assert.AreEqual(LegacyGroupID, TempInvoicePostingBuffer."Group ID", PostingGroupIdentityErr);

        TempInvoicePostingBuffer."Non-Ded. VAT Rate State" := TempInvoicePostingBuffer."Non-Ded. VAT Rate State"::Explicit;
        TempInvoicePostingBuffer.BuildPrimaryKey();
        Assert.AreEqual(LegacyGroupID, CopyStr(TempInvoicePostingBuffer."Group ID", 1, StrLen(LegacyGroupID)), PostingGroupIdentityErr);
        Assert.IsTrue(StrPos(TempInvoicePostingBuffer."Group ID", '|NDV:0|') > 0, PostingGroupIdentityErr);
    end;

    [Test]
    procedure PostingBufferKeysRetainFractionalRatePrecision()
    var
        TempInvoicePostingBuffer: Record "Invoice Posting Buffer";
        GroupID: Text;
    begin
        // [SCENARIO] Adjacent fractional rates differ, while equivalent decimal values share an invariant key.
        TempInvoicePostingBuffer."Non-Ded. VAT Rate State" := TempInvoicePostingBuffer."Non-Ded. VAT Rate State"::Explicit;
        TempInvoicePostingBuffer."Non-Deductible VAT %" := 25.12345;
        TempInvoicePostingBuffer.BuildPrimaryKey();
        GroupID := TempInvoicePostingBuffer."Group ID";
        Assert.IsTrue(StrPos(GroupID, '|NDV:25.12345|') > 0, PostingGroupIdentityErr);

        TempInvoicePostingBuffer."Non-Deductible VAT %" := 25.12346;
        TempInvoicePostingBuffer.BuildPrimaryKey();
        Assert.AreNotEqual(GroupID, TempInvoicePostingBuffer."Group ID", PostingGroupIdentityErr);
        TempInvoicePostingBuffer."Non-Deductible VAT %" := 25.123450;
        TempInvoicePostingBuffer.BuildPrimaryKey();
        Assert.AreEqual(GroupID, TempInvoicePostingBuffer."Group ID", PostingGroupIdentityErr);
    end;

    [Test]
    procedure PostingBufferKeysRejectInvalidCapturedRates()
    var
        TempInvoicePostingBuffer: Record "Invoice Posting Buffer";
    begin
        // [SCENARIO] Direct buffer assignments cannot create out-of-range captured identities.
        TempInvoicePostingBuffer."Non-Ded. VAT Rate State" := TempInvoicePostingBuffer."Non-Ded. VAT Rate State"::Explicit;
        TempInvoicePostingBuffer."Non-Deductible VAT %" := -0.00001;
        asserterror TempInvoicePostingBuffer.BuildPrimaryKey();
        Assert.ExpectedError(NonDeductibleVATRateRangeErr);
        TempInvoicePostingBuffer."Non-Deductible VAT %" := 100.00001;
        asserterror TempInvoicePostingBuffer.BuildPrimaryKey();
        Assert.ExpectedError(NonDeductibleVATRateRangeErr);
        TempInvoicePostingBuffer."Non-Deductible VAT %" := 100;
        TempInvoicePostingBuffer.BuildPrimaryKey();
        Assert.IsTrue(StrPos(TempInvoicePostingBuffer."Group ID", '|NDV:100|') > 0, PostingGroupIdentityErr);
    end;

    [Test]
    procedure CapturedPostingGroupHonorsLengthBoundary()
    var
        TempInvoicePostingBuffer: Record "Invoice Posting Buffer";
        NonDeductibleUT: Codeunit "Non-Deductible UT";
        PrefixLength: Integer;
    begin
        // [SCENARIO] The complete extension prefix and rate suffix fit exactly, or fail without truncation.
        TempInvoicePostingBuffer."Non-Ded. VAT Rate State" := TempInvoicePostingBuffer."Non-Ded. VAT Rate State"::Explicit;
        TempInvoicePostingBuffer."Non-Deductible VAT %" := 50;
        PrefixLength := MaxStrLen(TempInvoicePostingBuffer."Group ID") -
            MaxStrLen(TempInvoicePostingBuffer."Additional Grouping Identifier") - 10 - StrLen('|NDV:50|');
        NonDeductibleUT.ConfigurePostingGroupEvents(PrefixLength, '', false, false);
        BindSubscription(NonDeductibleUT);
        TempInvoicePostingBuffer.BuildPrimaryKey();
        UnbindSubscription(NonDeductibleUT);
        Assert.AreEqual(MaxStrLen(TempInvoicePostingBuffer."Group ID"), StrLen(TempInvoicePostingBuffer."Group ID"), PostingGroupIdentityErr);

        NonDeductibleUT.ConfigurePostingGroupEvents(PrefixLength + 1, '', false, false);
        BindSubscription(NonDeductibleUT);
        asserterror TempInvoicePostingBuffer.BuildPrimaryKey();
        UnbindSubscription(NonDeductibleUT);
        Assert.ExpectedError(PostingGroupLengthErr);
    end;

    [Test]
    procedure CapturedPostingGroupProtectsSuffixFromExtensions()
    var
        TempInvoicePostingBuffer: Record "Invoice Posting Buffer";
        NonDeductibleUT: Codeunit "Non-Deductible UT";
        GroupID: Text;
    begin
        // [SCENARIO] An after-build extension may customize the prefix, but cannot remove the rate suffix.
        TempInvoicePostingBuffer."Non-Ded. VAT Rate State" := TempInvoicePostingBuffer."Non-Ded. VAT Rate State"::Explicit;
        TempInvoicePostingBuffer."Non-Deductible VAT %" := 50;
        TempInvoicePostingBuffer.BuildPrimaryKey();
        GroupID := 'EXT' + TempInvoicePostingBuffer."Group ID";
        NonDeductibleUT.ConfigurePostingGroupEvents(0, GroupID, false, false);
        BindSubscription(NonDeductibleUT);
        TempInvoicePostingBuffer.BuildPrimaryKey();
        UnbindSubscription(NonDeductibleUT);
        Assert.AreEqual(GroupID, TempInvoicePostingBuffer."Group ID", PostingGroupIdentityErr);

        NonDeductibleUT.ConfigurePostingGroupEvents(0, 'replacement', false, false);
        BindSubscription(NonDeductibleUT);
        asserterror TempInvoicePostingBuffer.BuildPrimaryKey();
        UnbindSubscription(NonDeductibleUT);
        Assert.ExpectedError(PostingGroupChangedErr);
    end;

    [Test]
    procedure CapturedPostingGroupRejectsRateChangesAfterBuild()
    var
        TempInvoicePostingBuffer: Record "Invoice Posting Buffer";
        NonDeductibleUT: Codeunit "Non-Deductible UT";
    begin
        // [SCENARIO] Changing the rate after key construction cannot leave a stale captured identity.
        TempInvoicePostingBuffer."Non-Ded. VAT Rate State" := TempInvoicePostingBuffer."Non-Ded. VAT Rate State"::Explicit;
        TempInvoicePostingBuffer."Non-Deductible VAT %" := 50;
        NonDeductibleUT.ConfigurePostingGroupEvents(0, '', true, false);
        BindSubscription(NonDeductibleUT);
        asserterror TempInvoicePostingBuffer.BuildPrimaryKey();
        UnbindSubscription(NonDeductibleUT);
        Assert.ExpectedError(PostingGroupChangedErr);
    end;

    [Test]
    procedure CapturedPostingGroupRejectsRateChangesBeforeUpdate()
    var
        VATPostingSetup: Record "VAT Posting Setup";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        TempSourceInvoicePostingBuffer: Record "Invoice Posting Buffer";
        TempInvoicePostingBuffer: Record "Invoice Posting Buffer";
        NonDeductibleVAT: Codeunit "Non-Deductible VAT";
        NonDeductibleUT: Codeunit "Non-Deductible UT";
    begin
        // [SCENARIO] A before-update extension cannot insert a buffer under another rate's key.
        CreateFixedRatePurchaseContext(PurchaseHeader, PurchaseLine, VATPostingSetup);
        NonDeductibleVAT.SetExplicitNonDeductibleVATRate(PurchaseLine, 50);
        PrepareFixedRateInvoicePostingBuffer(PurchaseLine, TempSourceInvoicePostingBuffer);
        NonDeductibleUT.ConfigurePostingGroupEvents(0, '', false, true);
        BindSubscription(NonDeductibleUT);
        asserterror TempInvoicePostingBuffer.Update(TempSourceInvoicePostingBuffer);
        UnbindSubscription(NonDeductibleUT);
        Assert.ExpectedError(PostingGroupChangedErr);
        Assert.RecordCount(TempInvoicePostingBuffer, 0);
    end;

    procedure ConfigurePostingGroupEvents(PrefixLength: Integer; GroupIDOverride: Text; OverrideRateAfterBuild: Boolean; OverrideRateBeforeUpdate: Boolean)
    begin
        PostingGroupPrefixLength := PrefixLength;
        PostingGroupIDOverride := GroupIDOverride;
        OverridePostingGroupRate := OverrideRateAfterBuild;
        OverridePostingUpdateRate := OverrideRateBeforeUpdate;
    end;

    [EventSubscriber(ObjectType::Table, Database::"Invoice Posting Buffer", 'OnBuildPrimaryKeyAfterDeferralCode', '', false, false)]
    local procedure OverridePostingGroupPrefix(var GroupID: Text)
    begin
        if PostingGroupPrefixLength > 0 then
            GroupID := PadStr('', PostingGroupPrefixLength, 'X');
    end;

    [EventSubscriber(ObjectType::Table, Database::"Invoice Posting Buffer", 'OnAfterBuildPrimaryKey', '', false, false)]
    local procedure OverridePostingGroupAfterBuild(var InvoicePostingBuffer: Record "Invoice Posting Buffer")
    begin
        if PostingGroupIDOverride <> '' then
            InvoicePostingBuffer."Group ID" := CopyStr(PostingGroupIDOverride, 1, MaxStrLen(InvoicePostingBuffer."Group ID"));
        if OverridePostingGroupRate then
            InvoicePostingBuffer."Non-Deductible VAT %" := 25;
    end;

    [EventSubscriber(ObjectType::Table, Database::"Invoice Posting Buffer", 'OnBeforeUpdate', '', false, false)]
    local procedure OverridePostingGroupBeforeUpdate(var FromInvoicePostingBuffer: Record "Invoice Posting Buffer")
    begin
        if OverridePostingUpdateRate then
            FromInvoicePostingBuffer."Non-Deductible VAT %" := 25;
    end;

    [Test]
    procedure LegacyPostingCopyClearsPriorCapturedIntent()
    var
        VATPostingSetup: Record "VAT Posting Setup";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        TempSourceInvoicePostingBuffer: Record "Invoice Posting Buffer";
        GenJournalLine: Record "Gen. Journal Line";
        NonDeductibleVAT: Codeunit "Non-Deductible VAT";
    begin
        // [SCENARIO] Reused buffers/journals must not activate a legacy source using stale captured metadata.
        CreateFixedRatePurchaseContext(PurchaseHeader, PurchaseLine, VATPostingSetup);
        PrepareFixedRateInvoicePostingBuffer(PurchaseLine, TempSourceInvoicePostingBuffer);
        TempSourceInvoicePostingBuffer."Non-Ded. VAT Rate State" := TempSourceInvoicePostingBuffer."Non-Ded. VAT Rate State"::Explicit;
        NonDeductibleVAT.Copy(TempSourceInvoicePostingBuffer, PurchaseLine);
        LibraryJournals.CreateGenJournalLineWithBatch(
            GenJournalLine, GenJournalLine."Document Type"::Invoice, GenJournalLine."Account Type"::"G/L Account", PurchaseLine."No.", 120);
        NonDeductibleVAT.SetExplicitNonDeductibleVATRate(GenJournalLine, false, 0);

        TempSourceInvoicePostingBuffer.CopyToGenJnlLine(GenJournalLine);

        TempSourceInvoicePostingBuffer.TestField("Non-Ded. VAT Rate State", TempSourceInvoicePostingBuffer."Non-Ded. VAT Rate State"::Uninitialized);
        GenJournalLine.TestField("Non-Deductible VAT %", 50);
        GenJournalLine.TestField("Non-Ded. VAT Rate State", GenJournalLine."Non-Ded. VAT Rate State"::Uninitialized);
        VATPostingSetup.Validate("Non-Deductible VAT %", 80);
        VATPostingSetup.Modify(true);
        GenJournalLine.Validate("VAT Prod. Posting Group");
        GenJournalLine.TestField("Non-Deductible VAT %", 80);
        GenJournalLine.TestField("Non-Ded. VAT Rate State", GenJournalLine."Non-Ded. VAT Rate State"::Uninitialized);
    end;

    [Test]
    procedure CapturedPostingBufferRejectsIneligibleContext()
    var
        VATPostingSetup: Record "VAT Posting Setup";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        TempSourceInvoicePostingBuffer: Record "Invoice Posting Buffer";
        GenJournalLine: Record "Gen. Journal Line";
        NonDeductibleVAT: Codeunit "Non-Deductible VAT";
    begin
        // [SCENARIO] Posting validates a captured buffer without silently resetting a now-disallowed rate.
        CreateFixedRatePurchaseContext(PurchaseHeader, PurchaseLine, VATPostingSetup);
        NonDeductibleVAT.InitializeNonDeductibleVATRate(PurchaseLine);
        PrepareFixedRateInvoicePostingBuffer(PurchaseLine, TempSourceInvoicePostingBuffer);
        VATPostingSetup.Validate("Allow Non-Deductible VAT", VATPostingSetup."Allow Non-Deductible VAT"::"Do Not Allow");
        VATPostingSetup.Modify(true);

        asserterror TempSourceInvoicePostingBuffer.CopyToGenJnlLine(GenJournalLine);

        Assert.ExpectedError(NonDeductibleVATRateNotAllowedErr);
    end;

    [Test]
    procedure CapturedPostingBufferRetainsDeferralRate()
    var
        VATPostingSetup: Record "VAT Posting Setup";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        TempSourceInvoicePostingBuffer: Record "Invoice Posting Buffer";
        GenJournalLine: Record "Gen. Journal Line";
        DeferralTemplate: Record "Deferral Template";
        NonDeductibleVAT: Codeunit "Non-Deductible VAT";
    begin
        // [SCENARIO] Copying a deferral buffer retains captured zero without looking up today's default.
        CreateFixedRatePurchaseContext(PurchaseHeader, PurchaseLine, VATPostingSetup);
        NonDeductibleVAT.SetExplicitNonDeductibleVATRate(PurchaseLine, 0);
        PrepareFixedRateInvoicePostingBuffer(PurchaseLine, TempSourceInvoicePostingBuffer);
        LibraryERM.CreateDeferralTemplate(DeferralTemplate, DeferralTemplate."Calc. Method", DeferralTemplate."Start Date", 1);
        TempSourceInvoicePostingBuffer."Deferral Code" := DeferralTemplate."Deferral Code";

        TempSourceInvoicePostingBuffer.CopyToGenJnlLine(GenJournalLine);

        GenJournalLine.TestField("Deferral Code", DeferralTemplate."Deferral Code");
        GenJournalLine.TestField("Non-Deductible VAT %", 0);
        GenJournalLine.TestField("Non-Ded. VAT Rate State", GenJournalLine."Non-Ded. VAT Rate State"::Explicit);
    end;

    [Test]
    procedure CapturedPostingClearsZeroSplitResidue()
    var
        VATPostingSetup: Record "VAT Posting Setup";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        TempSourceInvoicePostingBuffer: Record "Invoice Posting Buffer";
        GenJournalLine: Record "Gen. Journal Line";
        NonDeductibleVAT: Codeunit "Non-Deductible VAT";
    begin
        // [SCENARIO] Neither a stale source split nor a stale posting-buffer split can enable captured zero VAT.
        CreateFixedRatePurchaseContext(PurchaseHeader, PurchaseLine, VATPostingSetup);
        NonDeductibleVAT.SetExplicitNonDeductibleVATRate(PurchaseLine, 0);
        PurchaseLine."Non-Deductible VAT Base" := 5;
        PurchaseLine."Non-Deductible VAT Amount" := 1;
        PurchaseLine."Non-Deductible VAT Diff." := 0.01;

        PrepareFixedRateInvoicePostingBuffer(PurchaseLine, TempSourceInvoicePostingBuffer);

        TempSourceInvoicePostingBuffer.TestField("Non-Deductible VAT Base", 0);
        TempSourceInvoicePostingBuffer.TestField("Non-Deductible VAT Amount", 0);
        TempSourceInvoicePostingBuffer.TestField("Non-Deductible VAT Base ACY", 0);
        TempSourceInvoicePostingBuffer.TestField("Non-Deductible VAT Amount ACY", 0);
        TempSourceInvoicePostingBuffer.TestField("Non-Deductible VAT Diff.", 0);
        TempSourceInvoicePostingBuffer."Non-Deductible VAT Base" := 5;
        TempSourceInvoicePostingBuffer."Non-Deductible VAT Amount" := 1;
        TempSourceInvoicePostingBuffer."Non-Deductible VAT Base ACY" := 10;
        TempSourceInvoicePostingBuffer."Non-Deductible VAT Amount ACY" := 2;
        TempSourceInvoicePostingBuffer."Non-Deductible VAT Diff." := 0.01;
        TempSourceInvoicePostingBuffer.CopyToGenJnlLine(GenJournalLine);
        GenJournalLine.TestField("Non-Deductible VAT Base", 0);
        GenJournalLine.TestField("Non-Deductible VAT Amount", 0);
        GenJournalLine.TestField("Non-Deductible VAT Base LCY", 0);
        GenJournalLine.TestField("Non-Deductible VAT Amount LCY", 0);
        GenJournalLine.TestField("Non-Deductible VAT Base ACY", 0);
        GenJournalLine.TestField("Non-Deductible VAT Amount ACY", 0);
        GenJournalLine.TestField("Non-Deductible VAT Diff.", 0);
        GenJournalLine.TestField("Non-Ded. VAT Rate State", GenJournalLine."Non-Ded. VAT Rate State"::Explicit);
    end;

    [Test]
    procedure CapturedPurchasePreparationRetainsDeferralRate()
    var
        VATPostingSetup: Record "VAT Posting Setup";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        TempSourceInvoicePostingBuffer: Record "Invoice Posting Buffer";
        DeferralTemplate: Record "Deferral Template";
        PurchPostInvoice: Codeunit "Purch. Post Invoice";
        NonDeductibleVAT: Codeunit "Non-Deductible VAT";
    begin
        // [SCENARIO] Preparation carries captured zero for a source with a deferral code.
        CreateFixedRatePurchaseContext(PurchaseHeader, PurchaseLine, VATPostingSetup);
        NonDeductibleVAT.SetExplicitNonDeductibleVATRate(PurchaseLine, 0);
        LibraryERM.CreateDeferralTemplate(DeferralTemplate, DeferralTemplate."Calc. Method", DeferralTemplate."Start Date", 1);
        PurchaseLine."Deferral Code" := DeferralTemplate."Deferral Code";

        PurchPostInvoice.PrepareInvoicePostingBuffer(PurchaseLine, TempSourceInvoicePostingBuffer);

        TempSourceInvoicePostingBuffer.TestField("Non-Deductible VAT %", 0);
        TempSourceInvoicePostingBuffer.TestField("Non-Ded. VAT Rate State", TempSourceInvoicePostingBuffer."Non-Ded. VAT Rate State"::Explicit);
    end;

    [Test]
    procedure DeferralRateLookupPreservesCapturedIntent()
    var
        VATPostingSetup: Record "VAT Posting Setup";
        GenJournalLine: Record "Gen. Journal Line";
        NonDeductibleVAT: Codeunit "Non-Deductible VAT";
    begin
        CreateFixedRateJournalContext(GenJournalLine, VATPostingSetup);
        NonDeductibleVAT.InitializeNonDeductibleVATRate(GenJournalLine, false);
        VATPostingSetup.Validate("Non-Deductible VAT %", 80);
        VATPostingSetup.Modify(true);

        Assert.AreEqual(
            50, NonDeductibleVAT.GetNonDeductibleVATPct(GenJournalLine, Enum::"Deferral Document Type"::"G/L"), NonDeductibleVATRateErr);
        GenJournalLine.TestField("Non-Ded. VAT Rate State", GenJournalLine."Non-Ded. VAT Rate State"::Automatic);
        GenJournalLine.TestField("Non-Deductible VAT %", 50);

        NonDeductibleVAT.SetExplicitNonDeductibleVATRate(GenJournalLine, false, 0);
        Assert.AreEqual(
            0, NonDeductibleVAT.GetNonDeductibleVATPct(GenJournalLine, Enum::"Deferral Document Type"::Purchase), NonDeductibleVATRateErr);
        GenJournalLine.TestField("Non-Ded. VAT Rate State", GenJournalLine."Non-Ded. VAT Rate State"::Explicit);
    end;

    [Test]
    procedure DeferralLegacyLookupDoesNotInitialize()
    var
        VATPostingSetup: Record "VAT Posting Setup";
        GenJournalLine: Record "Gen. Journal Line";
        NonDeductibleVAT: Codeunit "Non-Deductible VAT";
    begin
        CreateFixedRateJournalContext(GenJournalLine, VATPostingSetup);
        VATPostingSetup.Validate("Non-Deductible VAT %", 80);
        VATPostingSetup.Modify(true);

        Assert.AreEqual(
            80, NonDeductibleVAT.GetNonDeductibleVATPct(GenJournalLine, Enum::"Deferral Document Type"::Purchase), NonDeductibleVATRateErr);
        Assert.AreEqual(
            0, NonDeductibleVAT.GetNonDeductibleVATPct(GenJournalLine, Enum::"Deferral Document Type"::"G/L"), NonDeductibleVATRateErr);
        GenJournalLine.TestField("Non-Ded. VAT Rate State", GenJournalLine."Non-Ded. VAT Rate State"::Uninitialized);
    end;

    [Test]
    procedure DeferralCapturedLookupRejectsIneligibleRate()
    var
        VATPostingSetup: Record "VAT Posting Setup";
        GenJournalLine: Record "Gen. Journal Line";
        NonDeductibleVAT: Codeunit "Non-Deductible VAT";
    begin
        CreateFixedRateJournalContext(GenJournalLine, VATPostingSetup);
        NonDeductibleVAT.InitializeNonDeductibleVATRate(GenJournalLine, false);
        VATPostingSetup.Validate("Allow Non-Deductible VAT", VATPostingSetup."Allow Non-Deductible VAT"::"Do not allow");
        VATPostingSetup.Modify(true);

        asserterror NonDeductibleVAT.GetNonDeductibleVATPct(GenJournalLine, Enum::"Deferral Document Type"::Purchase);

        Assert.ExpectedError(NonDeductibleVATRateNotAllowedErr);
        GenJournalLine.TestField("Non-Deductible VAT %", 50);
        GenJournalLine.TestField("Non-Ded. VAT Rate State", GenJournalLine."Non-Ded. VAT Rate State"::Automatic);
    end;

    [Test]
    procedure CapturedFullVATPostingDeferralRemainsBlocked()
    var
        VATPostingSetup: Record "VAT Posting Setup";
        GenJournalLine: Record "Gen. Journal Line";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        TempSourceInvoicePostingBuffer: Record "Invoice Posting Buffer";
        DeferralTemplate: Record "Deferral Template";
        NonDeductibleVAT: Codeunit "Non-Deductible VAT";
    begin
        CreateFixedRatePurchaseContext(PurchaseHeader, PurchaseLine, VATPostingSetup);
        NonDeductibleVAT.SetExplicitNonDeductibleVATRate(PurchaseLine, 25);
        PrepareFixedRateInvoicePostingBuffer(PurchaseLine, TempSourceInvoicePostingBuffer);
        LibraryERM.CreateDeferralTemplate(DeferralTemplate, DeferralTemplate."Calc. Method", DeferralTemplate."Start Date", 1);
        TempSourceInvoicePostingBuffer."Deferral Code" := DeferralTemplate."Deferral Code";
        TempSourceInvoicePostingBuffer."VAT Calculation Type" := TempSourceInvoicePostingBuffer."VAT Calculation Type"::"Full VAT";

        asserterror TempSourceInvoicePostingBuffer.CopyToGenJnlLine(GenJournalLine);
        Assert.ExpectedError(NonDeductibleVATRateNotAllowedErr);
    end;

    [Test]
    procedure CapturedFullVATPurchaseDeferralRemainsBlocked()
    var
        VATPostingSetup: Record "VAT Posting Setup";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        DeferralTemplate: Record "Deferral Template";
        NonDeductibleVAT: Codeunit "Non-Deductible VAT";
    begin
        CreateFixedRatePurchaseContext(PurchaseHeader, PurchaseLine, VATPostingSetup);
        NonDeductibleVAT.SetExplicitNonDeductibleVATRate(PurchaseLine, 25);
        LibraryERM.CreateDeferralTemplate(DeferralTemplate, DeferralTemplate."Calc. Method", DeferralTemplate."Start Date", 1);
        PurchaseLine."VAT Calculation Type" := PurchaseLine."VAT Calculation Type"::"Full VAT";

        asserterror PurchaseLine.Validate("Deferral Code", DeferralTemplate."Deferral Code");

        Assert.ExpectedError(NonDeductibleVATRateNotAllowedErr);
    end;

    [Test]
    procedure CapturedFullVATJournalDeferralRemainsBlocked()
    var
        VATPostingSetup: Record "VAT Posting Setup";
        GenJournalLine: Record "Gen. Journal Line";
        DeferralTemplate: Record "Deferral Template";
        NonDeductibleVAT: Codeunit "Non-Deductible VAT";
    begin
        CreateFixedRateJournalContext(GenJournalLine, VATPostingSetup);
        NonDeductibleVAT.SetExplicitNonDeductibleVATRate(GenJournalLine, false, 25);
        LibraryERM.CreateDeferralTemplate(DeferralTemplate, DeferralTemplate."Calc. Method", DeferralTemplate."Start Date", 1);
        GenJournalLine."VAT Calculation Type" := GenJournalLine."VAT Calculation Type"::"Full VAT";

        asserterror GenJournalLine.Validate("Deferral Code", DeferralTemplate."Deferral Code");

        Assert.ExpectedError(NonDeductibleVATRateNotAllowedErr);
    end;

    [Test]
    procedure CopiedPurchAutomaticRateBecomesExplicit()
    begin
        RunPurchaseRateCopy(Enum::"Non-Deductible VAT Rate State"::Automatic, 50, false, false, 50);
    end;

    [Test]
    procedure CopiedPurchAutomaticZeroBecomesExplicit()
    begin
        RunPurchaseRateCopy(Enum::"Non-Deductible VAT Rate State"::Automatic, 0, false, false, 0);
    end;

    [Test]
    procedure CopiedPurchExplicitRateIsPreserved()
    begin
        RunPurchaseRateCopy(Enum::"Non-Deductible VAT Rate State"::Explicit, 25, false, false, 25);
    end;

    [Test]
    procedure CopiedPurchExplicitZeroIsPreserved()
    begin
        RunPurchaseRateCopy(Enum::"Non-Deductible VAT Rate State"::Explicit, 0, false, false, 0);
    end;

    [Test]
    procedure RecalculatedPurchAutomaticUsesAccountDefault()
    begin
        RunPurchaseRateCopy(Enum::"Non-Deductible VAT Rate State"::Automatic, 50, true, false, 60);
    end;

    [Test]
    procedure RecalculatedPurchAutomaticZeroRefreshesDefault()
    begin
        RunPurchaseRateCopy(Enum::"Non-Deductible VAT Rate State"::Automatic, 0, true, false, 60);
    end;

    [Test]
    procedure RecalculatedPurchAutomaticUsesDestinationVATContext()
    begin
        RunPurchaseRateCopy(Enum::"Non-Deductible VAT Rate State"::Automatic, 50, true, true, 30);
    end;

    [Test]
    procedure RecalculatedPurchExplicitRateIsPreserved()
    begin
        RunPurchaseRateCopy(Enum::"Non-Deductible VAT Rate State"::Explicit, 25, true, true, 25);
    end;

    [Test]
    procedure RecalculatedPurchExplicitZeroIsPreserved()
    begin
        RunPurchaseRateCopy(Enum::"Non-Deductible VAT Rate State"::Explicit, 0, true, true, 0);
    end;

    [Test]
    procedure CopiedLegacyPurchRemainsUninitialized()
    begin
        RunPurchaseRateCopy(Enum::"Non-Deductible VAT Rate State"::Uninitialized, 50, false, false, 50);
    end;

    [Test]
    procedure RecalculatedLegacyPurchRemainsUninitialized()
    begin
        RunPurchaseRateCopy(Enum::"Non-Deductible VAT Rate State"::Uninitialized, 50, true, false, 80);
    end;

    [Test]
    procedure RecalculatedPurchExplicitRejectsIneligibleContext()
    var
        VATPostingSetup: Record "VAT Posting Setup";
        FromPurchaseHeader: Record "Purchase Header";
        ToPurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        NonDeductibleVAT: Codeunit "Non-Deductible VAT";
        CopyDocumentMgt: Codeunit "Copy Document Mgt.";
    begin
        CreateFixedRatePurchaseContext(FromPurchaseHeader, PurchaseLine, VATPostingSetup);
        NonDeductibleVAT.SetExplicitNonDeductibleVATRate(PurchaseLine, 25);
        PurchaseLine.Modify(true);
        VATPostingSetup.Validate("Non-Deductible VAT %", 0);
        VATPostingSetup.Validate("Allow Non-Deductible VAT", VATPostingSetup."Allow Non-Deductible VAT"::"Do Not Allow");
        VATPostingSetup.Modify(true);
        LibraryPurchase.CreatePurchHeader(ToPurchaseHeader, ToPurchaseHeader."Document Type"::Invoice, FromPurchaseHeader."Buy-from Vendor No.");
        CopyDocumentMgt.SetProperties(false, true, false, false, true, false, false);

        asserterror CopyDocumentMgt.CopyPurchDoc(Enum::"Purchase Document Type From"::Invoice, FromPurchaseHeader."No.", ToPurchaseHeader);

        Assert.ExpectedError(NonDeductibleVATRateNotAllowedErr);
    end;

    [Test]
    procedure PostedPurchInvoiceAutomaticSnapshot()
    begin
        RunPostedPurchaseRateCopy(Enum::"Purchase Document Type From"::"Posted Invoice", Enum::"Non-Deductible VAT Rate State"::Automatic, 50, false, 50);
    end;

    [Test]
    procedure PostedPurchInvoiceAutomaticRefresh()
    begin
        RunPostedPurchaseRateCopy(Enum::"Purchase Document Type From"::"Posted Invoice", Enum::"Non-Deductible VAT Rate State"::Automatic, 50, true, 60);
    end;

    [Test]
    procedure PostedPurchInvoiceExplicitZeroSnapshot()
    begin
        RunPostedPurchaseRateCopy(Enum::"Purchase Document Type From"::"Posted Invoice", Enum::"Non-Deductible VAT Rate State"::Explicit, 0, false, 0);
    end;

    [Test]
    procedure PostedPurchInvoiceExplicitZeroRecalculation()
    begin
        RunPostedPurchaseRateCopy(Enum::"Purchase Document Type From"::"Posted Invoice", Enum::"Non-Deductible VAT Rate State"::Explicit, 0, true, 0);
    end;

    [Test]
    procedure PostedPurchInvoiceExplicitRateRecalculation()
    begin
        RunPostedPurchaseRateCopy(Enum::"Purchase Document Type From"::"Posted Invoice", Enum::"Non-Deductible VAT Rate State"::Explicit, 25, true, 25);
    end;

    [Test]
    procedure PostedPurchCrMemoAutomaticSnapshot()
    begin
        RunPostedPurchaseRateCopy(Enum::"Purchase Document Type From"::"Posted Credit Memo", Enum::"Non-Deductible VAT Rate State"::Automatic, 50, false, 50);
    end;

    [Test]
    procedure PostedPurchCrMemoAutomaticRefresh()
    begin
        RunPostedPurchaseRateCopy(Enum::"Purchase Document Type From"::"Posted Credit Memo", Enum::"Non-Deductible VAT Rate State"::Automatic, 50, true, 60);
    end;

    [Test]
    procedure PostedPurchCrMemoExplicitZeroRecalculation()
    begin
        RunPostedPurchaseRateCopy(Enum::"Purchase Document Type From"::"Posted Credit Memo", Enum::"Non-Deductible VAT Rate State"::Explicit, 0, true, 0);
    end;

    [Test]
    procedure PostedPurchReceiptAutomaticRefresh()
    begin
        RunPostedPurchaseRateCopy(Enum::"Purchase Document Type From"::"Posted Receipt", Enum::"Non-Deductible VAT Rate State"::Automatic, 50, true, 60);
    end;

    [Test]
    procedure PostedPurchReceiptExplicitZeroRecalculation()
    begin
        RunPostedPurchaseRateCopy(Enum::"Purchase Document Type From"::"Posted Receipt", Enum::"Non-Deductible VAT Rate State"::Explicit, 0, true, 0);
    end;

    [Test]
    procedure PostedPurchReturnShipmentAutomaticRefresh()
    begin
        RunPostedPurchaseRateCopy(Enum::"Purchase Document Type From"::"Posted Return Shipment", Enum::"Non-Deductible VAT Rate State"::Automatic, 50, true, 60);
    end;

    [Test]
    procedure PostedPurchReturnShipmentExplicitZeroRecalculation()
    begin
        RunPostedPurchaseRateCopy(Enum::"Purchase Document Type From"::"Posted Return Shipment", Enum::"Non-Deductible VAT Rate State"::Explicit, 0, true, 0);
    end;

    [Test]
    procedure PostedLegacyPurchCopyRemainsUninitialized()
    begin
        RunPostedPurchaseRateCopy(Enum::"Purchase Document Type From"::"Posted Invoice", Enum::"Non-Deductible VAT Rate State"::Uninitialized, 50, true, 80);
    end;

    [Test]
    procedure ArchivedPurchAutomaticSnapshot()
    begin
        RunArchivedPurchaseRateCopy(Enum::"Non-Deductible VAT Rate State"::Automatic, 50, false, 50);
    end;

    [Test]
    procedure ArchivedPurchAutomaticRefresh()
    begin
        RunArchivedPurchaseRateCopy(Enum::"Non-Deductible VAT Rate State"::Automatic, 50, true, 60);
    end;

    [Test]
    procedure ArchivedPurchAutomaticZeroSnapshot()
    begin
        RunArchivedPurchaseRateCopy(Enum::"Non-Deductible VAT Rate State"::Automatic, 0, false, 0);
    end;

    [Test]
    procedure ArchivedPurchExplicitSnapshot()
    begin
        RunArchivedPurchaseRateCopy(Enum::"Non-Deductible VAT Rate State"::Explicit, 25, false, 25);
    end;

    [Test]
    procedure ArchivedPurchExplicitZeroRecalculation()
    begin
        RunArchivedPurchaseRateCopy(Enum::"Non-Deductible VAT Rate State"::Explicit, 0, true, 0);
    end;

    [Test]
    procedure ArchivedLegacyPurchCopyRemainsUninitialized()
    begin
        RunArchivedPurchaseRateCopy(Enum::"Non-Deductible VAT Rate State"::Uninitialized, 50, true, 80);
    end;

    [Test]
    procedure ReceiptInvoicingFreezesAutomaticRate()
    begin
        RunPostedPurchaseLineInvoicing(false, Enum::"Non-Deductible VAT Rate State"::Automatic, 50, false);
    end;

    [Test]
    procedure ReceiptInvoicingPreservesExplicitRate()
    begin
        RunPostedPurchaseLineInvoicing(false, Enum::"Non-Deductible VAT Rate State"::Explicit, 25, false);
    end;

    [Test]
    procedure ReceiptInvoicingFreezesAutomaticZero()
    begin
        RunPostedPurchaseLineInvoicing(false, Enum::"Non-Deductible VAT Rate State"::Automatic, 0, false);
    end;

    [Test]
    procedure ReceiptInvoicingPreservesExplicitZero()
    begin
        RunPostedPurchaseLineInvoicing(false, Enum::"Non-Deductible VAT Rate State"::Explicit, 0, false);
    end;

    [Test]
    procedure ReceiptInvoicingLegacyRemainsUninitialized()
    begin
        RunPostedPurchaseLineInvoicing(false, Enum::"Non-Deductible VAT Rate State"::Uninitialized, 50, false);
    end;

    [Test]
    procedure ReceiptInvoicingRejectsIneligibleRate()
    begin
        RunPostedPurchaseLineInvoicing(false, Enum::"Non-Deductible VAT Rate State"::Explicit, 25, true);
    end;

    [Test]
    procedure ReturnShipmentInvoicingFreezesAutomaticRate()
    begin
        RunPostedPurchaseLineInvoicing(true, Enum::"Non-Deductible VAT Rate State"::Automatic, 50, false);
    end;

    [Test]
    procedure ReturnShipmentInvoicingPreservesExplicitRate()
    begin
        RunPostedPurchaseLineInvoicing(true, Enum::"Non-Deductible VAT Rate State"::Explicit, 25, false);
    end;

    [Test]
    procedure ReturnShipmentInvoicingFreezesAutomaticZero()
    begin
        RunPostedPurchaseLineInvoicing(true, Enum::"Non-Deductible VAT Rate State"::Automatic, 0, false);
    end;

    [Test]
    procedure ReturnShipmentInvoicingPreservesExplicitZero()
    begin
        RunPostedPurchaseLineInvoicing(true, Enum::"Non-Deductible VAT Rate State"::Explicit, 0, false);
    end;

    [Test]
    procedure ReturnShipmentInvoicingLegacyRemainsUninitialized()
    begin
        RunPostedPurchaseLineInvoicing(true, Enum::"Non-Deductible VAT Rate State"::Uninitialized, 50, false);
    end;

    [Test]
    procedure ReturnShipmentInvoicingRejectsIneligibleRate()
    begin
        RunPostedPurchaseLineInvoicing(true, Enum::"Non-Deductible VAT Rate State"::Explicit, 25, true);
    end;

    [Test]
    procedure PreflightLegacyZeroRequiresEvidence()
    begin
        RunPurchasePreflightClassification(Enum::"Non-Deductible VAT Rate State"::Uninitialized, 0, false);
    end;

    [Test]
    procedure PreflightLegacyMatchingDefaultRequiresEvidence()
    begin
        RunPurchasePreflightClassification(Enum::"Non-Deductible VAT Rate State"::Uninitialized, 50, false);
    end;

    [Test]
    procedure PreflightAutomaticRateDoesNotRefresh()
    begin
        RunPurchasePreflightClassification(Enum::"Non-Deductible VAT Rate State"::Automatic, 50, true);
    end;

    [Test]
    procedure PreflightExplicitZeroRetainsIntent()
    begin
        RunPurchasePreflightClassification(Enum::"Non-Deductible VAT Rate State"::Explicit, 0, true);
    end;

    [Test]
    procedure PreflightCollectsInvalidAndMissingRateContexts()
    var
        VATPostingSetup: Record "VAT Posting Setup";
        PurchaseHeader: Record "Purchase Header";
        FirstPurchaseLine: Record "Purchase Line";
        SecondPurchaseLine: Record "Purchase Line";
        PurchaseLine: Record "Purchase Line";
        TempErrorMessage: Record "Error Message" temporary;
        VATSetup: Record "VAT Setup";
        NonDedVATPreflight: Codeunit "Non-Ded. VAT Preflight";
    begin
        CreateFixedRatePurchaseContext(PurchaseHeader, FirstPurchaseLine, VATPostingSetup);
        FirstPurchaseLine."Non-Deductible VAT %" := 101;
        FirstPurchaseLine."Non-Ded. VAT Rate State" := FirstPurchaseLine."Non-Ded. VAT Rate State"::Explicit;
        FirstPurchaseLine.Modify(true);
        CreateFixedRatePurchaseContext(PurchaseHeader, SecondPurchaseLine, VATPostingSetup);
        SecondPurchaseLine."VAT Prod. Posting Group" := '';
        SecondPurchaseLine.Modify(true);
        VATSetup.Get();
        PurchaseLine.SetRange("Document Type", PurchaseLine."Document Type"::Invoice);
        PurchaseLine.SetFilter("Document No.", '%1|%2', FirstPurchaseLine."Document No.", SecondPurchaseLine."Document No.");

        NonDedVATPreflight.CheckPurchaseLines(PurchaseLine, TempErrorMessage);

        VerifyPreflightDiagnostic(
            TempErrorMessage, FirstPurchaseLine.RecordId(), FirstPurchaseLine.FieldNo("Non-Deductible VAT %"), TempErrorMessage."Message Type"::Error);
        Assert.ExpectedMessage(NonDeductibleVATRateRangeErr, TempErrorMessage."Message");
        VerifyPreflightDiagnostic(
            TempErrorMessage, SecondPurchaseLine.RecordId(), SecondPurchaseLine.FieldNo("Non-Deductible VAT %"), TempErrorMessage."Message Type"::Error);
        TempErrorMessage.SetRange("Message Type", TempErrorMessage."Message Type"::Error);
        Assert.RecordCount(TempErrorMessage, 2);
        VerifyPreflightRecordUnchanged(FirstPurchaseLine);
        VerifyPreflightRecordUnchanged(SecondPurchaseLine);
        VerifyPreflightRecordUnchanged(VATSetup);
    end;

    [Test]
    procedure PreflightCollectsUnsupportedPurchaseContexts()
    var
        VATPostingSetup: Record "VAT Posting Setup";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        TempErrorMessage: Record "Error Message" temporary;
    begin
        CreateFixedRatePurchaseContext(PurchaseHeader, PurchaseLine, VATPostingSetup);
        CapturePurchaseRateForCopy(PurchaseLine, VATPostingSetup, Enum::"Non-Deductible VAT Rate State"::Explicit, 25);
        PurchaseLine."Prepayment %" := 10;
        PurchaseLine."VAT Calculation Type" := PurchaseLine."VAT Calculation Type"::"Full VAT";
        PurchaseLine."Deferral Code" := LibraryUtility.GenerateGUID();
        PurchaseLine.Modify(true);
        VATPostingSetup."Unrealized VAT Type" := VATPostingSetup."Unrealized VAT Type"::Percentage;
        VATPostingSetup.Modify(true);

        CheckPurchasePreflightReadOnly(PurchaseLine, TempErrorMessage);

        VerifyPreflightDiagnostic(
            TempErrorMessage, PurchaseLine.RecordId(), PurchaseLine.FieldNo("Non-Deductible VAT %"), TempErrorMessage."Message Type"::Error);
        VerifyPreflightDiagnostic(
            TempErrorMessage, PurchaseLine.RecordId(), PurchaseLine.FieldNo("Prepayment %"), TempErrorMessage."Message Type"::Error);
        VerifyPreflightDiagnostic(
            TempErrorMessage, PurchaseLine.RecordId(), PurchaseLine.FieldNo("VAT Calculation Type"), TempErrorMessage."Message Type"::Error);
        TempErrorMessage.SetRange("Message Type", TempErrorMessage."Message Type"::Error);
        Assert.RecordCount(TempErrorMessage, 3);
    end;

    [Test]
    procedure PreflightDetectsMixedRatesOutsideSelectedLines()
    var
        VATPostingSetup: Record "VAT Posting Setup";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        OtherPurchaseLine: Record "Purchase Line";
        TempErrorMessage: Record "Error Message" temporary;
    begin
        CreateFixedRatePurchaseContext(PurchaseHeader, PurchaseLine, VATPostingSetup);
        LibraryPurchase.CreatePurchaseLine(OtherPurchaseLine, PurchaseHeader, PurchaseLine.Type, PurchaseLine."No.", 1);
        OtherPurchaseLine."Non-Deductible VAT %" := 25;
        OtherPurchaseLine.Modify(true);

        CheckPurchasePreflightReadOnly(PurchaseLine, TempErrorMessage);

        VerifyPreflightDiagnostic(
            TempErrorMessage, PurchaseLine.RecordId(), PurchaseLine.FieldNo("Non-Deductible VAT %"), TempErrorMessage."Message Type"::Error);
        VerifyPreflightRecordUnchanged(OtherPurchaseLine);
    end;

    [Test]
    procedure PreflightJournalSidesKeepIndependentZeroIntent()
    var
        VATPostingSetup: Record "VAT Posting Setup";
        GenJournalLine: Record "Gen. Journal Line";
        TempErrorMessage: Record "Error Message" temporary;
        NonDeductibleVAT: Codeunit "Non-Deductible VAT";
    begin
        CreateFixedRateJournalContext(GenJournalLine, VATPostingSetup);
        GenJournalLine.Validate(
            "Bal. Account No.", LibraryERM.CreateGLAccountWithVATPostingSetup(VATPostingSetup, Enum::"General Posting Type"::Purchase));
        GenJournalLine.Validate("Non-Deductible VAT %", 0);
        NonDeductibleVAT.SetExplicitNonDeductibleVATRate(GenJournalLine, true, 0);
        GenJournalLine.Modify(true);
        VATPostingSetup.Validate("Non-Deductible VAT %", 80);
        VATPostingSetup.Modify(true);

        CheckJournalPreflightReadOnly(GenJournalLine, TempErrorMessage);

        Assert.RecordCount(TempErrorMessage, 2);
        VerifyPreflightDiagnostic(
            TempErrorMessage, GenJournalLine.RecordId(), GenJournalLine.FieldNo("Non-Ded. VAT Rate State"), TempErrorMessage."Message Type"::Warning);
        VerifyPreflightDiagnostic(
            TempErrorMessage, GenJournalLine.RecordId(), GenJournalLine.FieldNo("Bal. Non-Ded. VAT Rate State"), TempErrorMessage."Message Type"::Information);
    end;

    [Test]
    procedure PreflightInventoriesNonPurchaseBalancingAccount()
    var
        VATPostingSetup: Record "VAT Posting Setup";
        GenJournalLine: Record "Gen. Journal Line";
        TempErrorMessage: Record "Error Message" temporary;
    begin
        CreateFixedRateJournalContext(GenJournalLine, VATPostingSetup);
        GenJournalLine.TestField("Bal. Gen. Posting Type", GenJournalLine."Bal. Gen. Posting Type"::" ");
        GenJournalLine.TestField("Bal. Non-Ded. VAT %", 0);
        GenJournalLine.TestField("Bal. Non-Ded. VAT Rate State", GenJournalLine."Bal. Non-Ded. VAT Rate State"::Uninitialized);

        CheckJournalPreflightReadOnly(GenJournalLine, TempErrorMessage);

        Assert.RecordCount(TempErrorMessage, 2);
        VerifyPreflightDiagnostic(
            TempErrorMessage, GenJournalLine.RecordId(), GenJournalLine.FieldNo("Non-Ded. VAT Rate State"), TempErrorMessage."Message Type"::Warning);
        VerifyPreflightDiagnostic(
            TempErrorMessage, GenJournalLine.RecordId(), GenJournalLine.FieldNo("Bal. Non-Ded. VAT Rate State"), TempErrorMessage."Message Type"::Warning);
    end;

    [Test]
    procedure PreflightCollectsUnsupportedJournalSides()
    var
        VATPostingSetup: Record "VAT Posting Setup";
        GenJournalLine: Record "Gen. Journal Line";
        TempErrorMessage: Record "Error Message" temporary;
        NonDeductibleVAT: Codeunit "Non-Deductible VAT";
    begin
        CreateFixedRateJournalContext(GenJournalLine, VATPostingSetup);
        GenJournalLine.Validate(
            "Bal. Account No.", LibraryERM.CreateGLAccountWithVATPostingSetup(VATPostingSetup, Enum::"General Posting Type"::Purchase));
        NonDeductibleVAT.SetExplicitNonDeductibleVATRate(GenJournalLine, false, 50);
        NonDeductibleVAT.SetExplicitNonDeductibleVATRate(GenJournalLine, true, 25);
        GenJournalLine."VAT Calculation Type" := GenJournalLine."VAT Calculation Type"::"Full VAT";
        GenJournalLine."Bal. VAT Calculation Type" := GenJournalLine."Bal. VAT Calculation Type"::"Full VAT";
        GenJournalLine."Deferral Code" := LibraryUtility.GenerateGUID();
        GenJournalLine.Modify(true);

        CheckJournalPreflightReadOnly(GenJournalLine, TempErrorMessage);

        VerifyPreflightDiagnostic(
            TempErrorMessage, GenJournalLine.RecordId(), GenJournalLine.FieldNo("VAT Calculation Type"), TempErrorMessage."Message Type"::Error);
        VerifyPreflightDiagnostic(
            TempErrorMessage, GenJournalLine.RecordId(), GenJournalLine.FieldNo("Bal. VAT Calculation Type"), TempErrorMessage."Message Type"::Error);
        TempErrorMessage.SetRange("Message Type", TempErrorMessage."Message Type"::Error);
        Assert.RecordCount(TempErrorMessage, 2);
    end;

    [Test]
    procedure PreflightDoesNotActivateDisabledFeature()
    var
        VATPostingSetup: Record "VAT Posting Setup";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        VATSetup: Record "VAT Setup";
        TempErrorMessage: Record "Error Message" temporary;
    begin
        CreateFixedRatePurchaseContext(PurchaseHeader, PurchaseLine, VATPostingSetup);
        CapturePurchaseRateForCopy(PurchaseLine, VATPostingSetup, Enum::"Non-Deductible VAT Rate State"::Explicit, 25);
        VATSetup.Get();
        VATSetup."Enable Non-Deductible VAT" := false;
        VATSetup."Non-Deductible VAT Is Enabled" := false;
        VATSetup.Modify(true);

        CheckPurchasePreflightReadOnly(PurchaseLine, TempErrorMessage);

        VerifyPreflightDiagnostic(
            TempErrorMessage, PurchaseLine.RecordId(), PurchaseLine.FieldNo("Non-Deductible VAT %"), TempErrorMessage."Message Type"::Error);
        Assert.ExpectedMessage(NonDeductibleVATRateNotAllowedErr, TempErrorMessage."Message");
        VerifyPreflightRecordUnchanged(VATSetup);
    end;

    [Test]
    procedure PreflightRejectsPersistentDiagnosticBuffers()
    var
        PurchaseLine: Record "Purchase Line";
        GenJournalLine: Record "Gen. Journal Line";
        ErrorMessage: Record "Error Message";
        NonDedVATPreflight: Codeunit "Non-Ded. VAT Preflight";
    begin
        Initialize();

        asserterror NonDedVATPreflight.CheckPurchaseLines(PurchaseLine, ErrorMessage);
        Assert.ExpectedError(PreflightTemporaryBufferErr);
        asserterror NonDedVATPreflight.CheckGenJournalLines(GenJournalLine, ErrorMessage);
        Assert.ExpectedError(PreflightTemporaryBufferErr);
    end;

    [Test]
    procedure PreflightIncludesPartiallyReceivedOrders()
    var
        VATPostingSetup: Record "VAT Posting Setup";
        PurchasesPayablesSetup: Record "Purchases & Payables Setup";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        PurchRcptLine: Record "Purch. Rcpt. Line";
        TempErrorMessage: Record "Error Message" temporary;
        ReceiptNo: Code[20];
    begin
        CreateFixedRatePurchaseContext(PurchaseHeader, PurchaseLine, VATPostingSetup, Enum::"Purchase Document Type"::Order);
        PurchaseLine.Validate(Quantity, 4);
        PurchaseLine.Validate("Qty. to Receive", 2);
        CapturePurchaseRateForCopy(PurchaseLine, VATPostingSetup, Enum::"Non-Deductible VAT Rate State"::Automatic, 50);
        PurchasesPayablesSetup.Get();
        PurchasesPayablesSetup.Validate("Check Doc. Total Amounts", false);
        PurchasesPayablesSetup.Modify(true);
        ReceiptNo := LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, false);
        PurchaseHeader.Get(PurchaseHeader."Document Type", PurchaseHeader."No.");
        PurchaseLine.Get(PurchaseLine."Document Type", PurchaseLine."Document No.", PurchaseLine."Line No.");
        PurchaseLine.TestField("Quantity Received", 2);
        PurchRcptLine.Get(ReceiptNo, PurchaseLine."Line No.");
        PurchRcptLine.TestField("No.", PurchaseLine."No.");

        CheckPurchasePreflightReadOnly(PurchaseLine, TempErrorMessage);

        Assert.RecordCount(TempErrorMessage, 1);
        VerifyPreflightDiagnostic(
            TempErrorMessage, PurchaseLine.RecordId(), PurchaseLine.FieldNo("Non-Ded. VAT Rate State"), TempErrorMessage."Message Type"::Information);
        VerifyPreflightRecordUnchanged(PurchaseHeader);
        VerifyPreflightRecordUnchanged(PurchRcptLine);
    end;

    local procedure RunPurchasePreflightClassification(SourceRateState: Enum "Non-Deductible VAT Rate State"; SourceRate: Decimal; ChangeDefaults: Boolean)
    var
        VATPostingSetup: Record "VAT Posting Setup";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        GLAccount: Record "G/L Account";
        TempErrorMessage: Record "Error Message" temporary;
        MessageType: Option Error,Warning,Information;
    begin
        CreateFixedRatePurchaseContext(PurchaseHeader, PurchaseLine, VATPostingSetup);
        if SourceRateState = SourceRateState::Uninitialized then begin
            PurchaseLine.Validate("Non-Deductible VAT %", SourceRate);
            PurchaseLine.Modify(true);
        end else
            CapturePurchaseRateForCopy(PurchaseLine, VATPostingSetup, SourceRateState, SourceRate);
        if ChangeDefaults then
            ChangePurchaseCopyDefaults(PurchaseLine, VATPostingSetup);
        GLAccount.Get(PurchaseLine."No.");

        CheckPurchasePreflightReadOnly(PurchaseLine, TempErrorMessage);

        Assert.RecordCount(TempErrorMessage, 1);
        MessageType := MessageType::Information;
        if SourceRateState = SourceRateState::Uninitialized then
            MessageType := MessageType::Warning;
        VerifyPreflightDiagnostic(
            TempErrorMessage, PurchaseLine.RecordId(), PurchaseLine.FieldNo("Non-Ded. VAT Rate State"), MessageType);
        VerifyPreflightRecordUnchanged(GLAccount);
    end;

    local procedure CheckPurchasePreflightReadOnly(PurchaseLine: Record "Purchase Line"; var TempErrorMessage: Record "Error Message" temporary)
    var
        VATSetup: Record "VAT Setup";
        VATPostingSetup: Record "VAT Posting Setup";
        NonDedVATPreflight: Codeunit "Non-Ded. VAT Preflight";
        OriginalView: Text;
    begin
        VATSetup.Get();
        VATPostingSetup.Get(PurchaseLine."VAT Bus. Posting Group", PurchaseLine."VAT Prod. Posting Group");
        PurchaseLine.SetRecFilter();
        OriginalView := PurchaseLine.GetView();

        NonDedVATPreflight.CheckPurchaseLines(PurchaseLine, TempErrorMessage);

        Assert.AreEqual(OriginalView, PurchaseLine.GetView(), PreflightChangedFiltersErr);
        VerifyPreflightRecordUnchanged(PurchaseLine);
        VerifyPreflightRecordUnchanged(VATSetup);
        VerifyPreflightRecordUnchanged(VATPostingSetup);
    end;

    local procedure CheckJournalPreflightReadOnly(GenJournalLine: Record "Gen. Journal Line"; var TempErrorMessage: Record "Error Message" temporary)
    var
        VATSetup: Record "VAT Setup";
        VATPostingSetup: Record "VAT Posting Setup";
        NonDedVATPreflight: Codeunit "Non-Ded. VAT Preflight";
        OriginalView: Text;
    begin
        VATSetup.Get();
        VATPostingSetup.Get(GenJournalLine."VAT Bus. Posting Group", GenJournalLine."VAT Prod. Posting Group");
        GenJournalLine.SetRecFilter();
        OriginalView := GenJournalLine.GetView();

        NonDedVATPreflight.CheckGenJournalLines(GenJournalLine, TempErrorMessage);

        Assert.AreEqual(OriginalView, GenJournalLine.GetView(), PreflightChangedFiltersErr);
        VerifyPreflightRecordUnchanged(GenJournalLine);
        VerifyPreflightRecordUnchanged(VATSetup);
        VerifyPreflightRecordUnchanged(VATPostingSetup);
    end;

    local procedure VerifyPreflightDiagnostic(var TempErrorMessage: Record "Error Message" temporary; SourceRecordID: RecordId; FieldNo: Integer; MessageType: Option)
    begin
        TempErrorMessage.Reset();
        TempErrorMessage.SetRange("Record ID", SourceRecordID);
        TempErrorMessage.SetRange("Field Number", FieldNo);
        TempErrorMessage.SetRange("Message Type", MessageType);
        Assert.RecordCount(TempErrorMessage, 1);
        TempErrorMessage.FindFirst();
        TempErrorMessage.TestField("Table Number", SourceRecordID.TableNo());
        Assert.IsSubstring(TempErrorMessage."Additional Information", CompanyName());
        TempErrorMessage.Reset();
    end;

    local procedure VerifyPreflightRecordUnchanged(SourceRecord: Variant)
    var
        TempFieldToIgnore: Record "Field" temporary;
        BeforeRecordRef: RecordRef;
        AfterRecordRef: RecordRef;
    begin
        BeforeRecordRef.GetTable(SourceRecord);
        AfterRecordRef.Get(BeforeRecordRef.RecordId());
        Assert.RecordsAreEqualExceptCertainFields(BeforeRecordRef, AfterRecordRef, TempFieldToIgnore, PreflightChangedRecordErr);
    end;

    local procedure RunPostedPurchaseLineInvoicing(ReturnShipment: Boolean; SourceRateState: Enum "Non-Deductible VAT Rate State"; SourceRate: Decimal; RejectContext: Boolean)
    var
        VATPostingSetup: Record "VAT Posting Setup";
        FromPurchaseHeader: Record "Purchase Header";
        ToPurchaseHeader: Record "Purchase Header";
        FromPurchaseLine: Record "Purchase Line";
        ToPurchaseLine: Record "Purchase Line";
        PurchasesPayablesSetup: Record "Purchases & Payables Setup";
        PurchRcptLine: Record "Purch. Rcpt. Line";
        ReturnShipmentLine: Record "Return Shipment Line";
        VATEntry: Record "VAT Entry";
        NonDeductibleVAT: Codeunit "Non-Deductible VAT";
        DocumentType: Enum "Purchase Document Type";
        PostedSourceType: Enum "Purchase Document Type From";
        PostedInvoiceType: Enum "Purchase Document Type From";
        ExpectedRateState: Enum "Non-Deductible VAT Rate State";
        SourceDocumentNo: Code[20];
        InvoiceDocumentNo: Code[20];
        ExpectedRate: Decimal;
        AmountSign: Integer;
    begin
        DocumentType := DocumentType::Order;
        PostedSourceType := PostedSourceType::"Posted Receipt";
        PostedInvoiceType := PostedInvoiceType::"Posted Invoice";
        AmountSign := 1;
        if ReturnShipment then begin
            DocumentType := DocumentType::"Return Order";
            PostedSourceType := PostedSourceType::"Posted Return Shipment";
            PostedInvoiceType := PostedInvoiceType::"Posted Credit Memo";
            AmountSign := -1;
        end;
        CreateFixedRatePurchaseContext(FromPurchaseHeader, FromPurchaseLine, VATPostingSetup, DocumentType);
        FromPurchaseLine.Validate(Quantity, 4);
        if ReturnShipment then
            FromPurchaseLine.Validate("Return Qty. to Ship", 2)
        else
            FromPurchaseLine.Validate("Qty. to Receive", 2);
        CapturePurchaseRateForCopy(FromPurchaseLine, VATPostingSetup, SourceRateState, SourceRate);
        PurchasesPayablesSetup.Get();
        PurchasesPayablesSetup.Validate("Check Doc. Total Amounts", false);
        PurchasesPayablesSetup.Modify(true);

        SourceDocumentNo := LibraryPurchase.PostPurchaseDocument(FromPurchaseHeader, true, false);

        VerifyPostedPurchaseRate(PostedSourceType, SourceDocumentNo, FromPurchaseLine."No.", SourceRateState, SourceRate);
        FromPurchaseHeader.Get(FromPurchaseHeader."Document Type", FromPurchaseHeader."No.");
        LibraryPurchase.ReopenPurchaseDocument(FromPurchaseHeader);
        FromPurchaseLine.Get(FromPurchaseLine."Document Type", FromPurchaseLine."Document No.", FromPurchaseLine."Line No.");
        ChangePurchaseCopyDefaults(FromPurchaseLine, VATPostingSetup);
        NonDeductibleVAT.SetExplicitNonDeductibleVATRate(FromPurchaseLine, 90);
        FromPurchaseLine.Validate("Direct Unit Cost", 150);
        FromPurchaseLine.Validate("Line Discount %", 10);
        FromPurchaseLine.Modify(true);
        DocumentType := DocumentType::Invoice;
        if ReturnShipment then
            DocumentType := DocumentType::"Credit Memo";
        LibraryPurchase.CreatePurchHeader(ToPurchaseHeader, DocumentType, FromPurchaseHeader."Buy-from Vendor No.");
        if RejectContext then begin
            VATPostingSetup.Validate("Non-Deductible VAT %", 0);
            VATPostingSetup.Validate("Allow Non-Deductible VAT", VATPostingSetup."Allow Non-Deductible VAT"::"Do Not Allow");
            VATPostingSetup.Modify(true);
            asserterror GetPostedPurchaseLinesForInvoicing(ToPurchaseHeader, SourceDocumentNo, ReturnShipment);
            Assert.ExpectedError(NonDeductibleVATRateNotAllowedErr);
            exit;
        end;

        GetPostedPurchaseLinesForInvoicing(ToPurchaseHeader, SourceDocumentNo, ReturnShipment);

        ExpectedRate := SourceRate;
        ExpectedRateState := ExpectedRateState::Explicit;
        if SourceRateState = SourceRateState::Uninitialized then begin
            ExpectedRate := 90;
            ExpectedRateState := ExpectedRateState::Uninitialized;
        end;
        ToPurchaseLine.SetRange("Document Type", ToPurchaseHeader."Document Type");
        ToPurchaseLine.SetRange("Document No.", ToPurchaseHeader."No.");
        ToPurchaseLine.SetRange(Type, FromPurchaseLine.Type);
        ToPurchaseLine.SetRange("No.", FromPurchaseLine."No.");
        Assert.RecordCount(ToPurchaseLine, 1);
        ToPurchaseLine.FindFirst();
        Assert.AreEqual(ExpectedRateState, ToPurchaseLine."Non-Ded. VAT Rate State", NonDeductibleVATRateStateErr);
        ToPurchaseLine.TestField(Quantity, 2);
        ToPurchaseLine.TestField("Direct Unit Cost", 150);
        ToPurchaseLine.TestField("Line Discount %", 10);
        ToPurchaseLine.TestField(Amount, 270);
        ToPurchaseLine.TestField("Amount Including VAT", 324);
        LibraryNonDeductibleVAT.VerifyNonDeductibleAmountsInPurchLine(
            ToPurchaseLine, ExpectedRate, Round(270 * ExpectedRate / 100), Round(54 * ExpectedRate / 100));
        ToPurchaseLine.Validate(Quantity, 1);
        ToPurchaseLine.Modify(true);
        ToPurchaseLine.TestField(Amount, 135);
        ToPurchaseLine.TestField("Amount Including VAT", 162);
        Assert.AreEqual(ExpectedRateState, ToPurchaseLine."Non-Ded. VAT Rate State", NonDeductibleVATRateStateErr);
        LibraryNonDeductibleVAT.VerifyNonDeductibleAmountsInPurchLine(
            ToPurchaseLine, ExpectedRate, Round(135 * ExpectedRate / 100), Round(27 * ExpectedRate / 100));

        InvoiceDocumentNo := LibraryPurchase.PostPurchaseDocument(ToPurchaseHeader, true, true);

        VerifyPostedPurchaseRate(PostedInvoiceType, InvoiceDocumentNo, FromPurchaseLine."No.", ExpectedRateState, ExpectedRate);
        VerifyPostedPurchaseRate(PostedSourceType, SourceDocumentNo, FromPurchaseLine."No.", SourceRateState, SourceRate);
        VATEntry.SetRange("Document No.", InvoiceDocumentNo);
        VATEntry.SetRange(Type, VATEntry.Type::Purchase);
        VATEntry.FindFirst();
        VATEntry.TestField("Non-Deductible VAT Amount", AmountSign * Round(27 * ExpectedRate / 100));
        if ReturnShipment then begin
            ReturnShipmentLine.SetRange("Document No.", SourceDocumentNo);
            ReturnShipmentLine.SetRange("No.", FromPurchaseLine."No.");
            ReturnShipmentLine.FindFirst();
            ReturnShipmentLine.TestField("Quantity Invoiced", 1);
            ReturnShipmentLine.TestField("Return Qty. Shipped Not Invd.", 1);
        end else begin
            PurchRcptLine.SetRange("Document No.", SourceDocumentNo);
            PurchRcptLine.SetRange("No.", FromPurchaseLine."No.");
            PurchRcptLine.FindFirst();
            PurchRcptLine.TestField("Quantity Invoiced", 1);
            PurchRcptLine.TestField("Qty. Rcd. Not Invoiced", 1);
        end;
        FromPurchaseLine.Get(FromPurchaseLine."Document Type", FromPurchaseLine."Document No.", FromPurchaseLine."Line No.");
        FromPurchaseLine.TestField("Non-Deductible VAT %", 90);
        Assert.AreEqual(FromPurchaseLine."Non-Ded. VAT Rate State"::Explicit, FromPurchaseLine."Non-Ded. VAT Rate State", NonDeductibleVATRateStateErr);
    end;

    local procedure GetPostedPurchaseLinesForInvoicing(PurchaseHeader: Record "Purchase Header"; DocumentNo: Code[20]; ReturnShipment: Boolean)
    var
        PurchRcptLine: Record "Purch. Rcpt. Line";
        ReturnShipmentLine: Record "Return Shipment Line";
        PurchGetReceipt: Codeunit "Purch.-Get Receipt";
        PurchGetReturnShipments: Codeunit "Purch.-Get Return Shipments";
    begin
        if ReturnShipment then begin
            ReturnShipmentLine.SetRange("Document No.", DocumentNo);
            PurchGetReturnShipments.SetPurchHeader(PurchaseHeader);
            PurchGetReturnShipments.CreateInvLines(ReturnShipmentLine);
        end else begin
            PurchRcptLine.SetRange("Document No.", DocumentNo);
            PurchGetReceipt.SetPurchHeader(PurchaseHeader);
            PurchGetReceipt.CreateInvLines(PurchRcptLine);
        end;
    end;

    local procedure RunPostedPurchaseRateCopy(FromDocType: Enum "Purchase Document Type From"; SourceRateState: Enum "Non-Deductible VAT Rate State"; SourceRate: Decimal; RecalculateLines: Boolean; ExpectedRate: Decimal)
    var
        VATPostingSetup: Record "VAT Posting Setup";
        FromPurchaseHeader: Record "Purchase Header";
        ToPurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        PurchasesPayablesSetup: Record "Purchases & Payables Setup";
        CopyDocumentMgt: Codeunit "Copy Document Mgt.";
        DocumentType: Enum "Purchase Document Type";
        PostedDocumentNo: Code[20];
        VendorNo: Code[20];
        Invoice: Boolean;
    begin
        case FromDocType of
            FromDocType::"Posted Invoice":
                DocumentType := DocumentType::Invoice;
            FromDocType::"Posted Credit Memo":
                DocumentType := DocumentType::"Credit Memo";
            FromDocType::"Posted Receipt":
                DocumentType := DocumentType::Order;
            FromDocType::"Posted Return Shipment":
                DocumentType := DocumentType::"Return Order";
        end;
        CreateFixedRatePurchaseContext(FromPurchaseHeader, PurchaseLine, VATPostingSetup, DocumentType);
        CapturePurchaseRateForCopy(PurchaseLine, VATPostingSetup, SourceRateState, SourceRate);
        PurchasesPayablesSetup.Get();
        PurchasesPayablesSetup.Validate("Check Doc. Total Amounts", false);
        PurchasesPayablesSetup.Modify(true);
        VendorNo := FromPurchaseHeader."Buy-from Vendor No.";
        Invoice := FromDocType in [FromDocType::"Posted Invoice", FromDocType::"Posted Credit Memo"];

        PostedDocumentNo := LibraryPurchase.PostPurchaseDocument(FromPurchaseHeader, true, Invoice);

        VerifyPostedPurchaseRate(FromDocType, PostedDocumentNo, PurchaseLine."No.", SourceRateState, SourceRate);
        ChangePurchaseCopyDefaults(PurchaseLine, VATPostingSetup);
        LibraryPurchase.CreatePurchHeader(ToPurchaseHeader, ToPurchaseHeader."Document Type"::Invoice, VendorNo);
        CopyDocumentMgt.SetProperties(false, RecalculateLines, false, false, true, false, false);

        CopyDocumentMgt.CopyPurchDoc(FromDocType, PostedDocumentNo, ToPurchaseHeader);

        VerifyCopiedPurchaseRate(ToPurchaseHeader, PurchaseLine, RecalculateLines, ExpectedRate);
        VerifyPostedPurchaseRate(FromDocType, PostedDocumentNo, PurchaseLine."No.", SourceRateState, SourceRate);
    end;

    local procedure RunArchivedPurchaseRateCopy(SourceRateState: Enum "Non-Deductible VAT Rate State"; SourceRate: Decimal; RecalculateLines: Boolean; ExpectedRate: Decimal)
    var
        VATPostingSetup: Record "VAT Posting Setup";
        FromPurchaseHeader: Record "Purchase Header";
        ToPurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        PurchaseHeaderArchive: Record "Purchase Header Archive";
        PurchaseLineArchive: Record "Purchase Line Archive";
        ArchiveManagement: Codeunit ArchiveManagement;
        CopyDocumentMgt: Codeunit "Copy Document Mgt.";
    begin
        CreateFixedRatePurchaseContext(FromPurchaseHeader, PurchaseLine, VATPostingSetup, Enum::"Purchase Document Type"::Order);
        CapturePurchaseRateForCopy(PurchaseLine, VATPostingSetup, SourceRateState, SourceRate);

        ArchiveManagement.StorePurchDocument(FromPurchaseHeader, false);

        PurchaseHeaderArchive.SetRange("Document Type", FromPurchaseHeader."Document Type");
        PurchaseHeaderArchive.SetRange("No.", FromPurchaseHeader."No.");
        PurchaseHeaderArchive.FindLast();
        PurchaseLineArchive.Get(
            PurchaseHeaderArchive."Document Type", PurchaseHeaderArchive."No.", PurchaseHeaderArchive."Doc. No. Occurrence",
            PurchaseHeaderArchive."Version No.", PurchaseLine."Line No.");
        Assert.AreEqual(SourceRateState, PurchaseLineArchive."Non-Ded. VAT Rate State", NonDeductibleVATRateStateErr);
        PurchaseLineArchive.TestField("Non-Deductible VAT %", SourceRate);
        PurchaseLineArchive.TestField("Non-Deductible VAT Base", PurchaseLine."Non-Deductible VAT Base");
        PurchaseLineArchive.TestField("Non-Deductible VAT Amount", PurchaseLine."Non-Deductible VAT Amount");
        ChangePurchaseCopyDefaults(PurchaseLine, VATPostingSetup);
        LibraryPurchase.CreatePurchHeader(ToPurchaseHeader, ToPurchaseHeader."Document Type"::Invoice, FromPurchaseHeader."Buy-from Vendor No.");
        CopyDocumentMgt.SetProperties(false, RecalculateLines, false, false, true, false, false);
        CopyDocumentMgt.SetArchDocVal(PurchaseHeaderArchive."Doc. No. Occurrence", PurchaseHeaderArchive."Version No.");

        CopyDocumentMgt.CopyPurchDoc(Enum::"Purchase Document Type From"::"Arch. Order", FromPurchaseHeader."No.", ToPurchaseHeader);

        VerifyCopiedPurchaseRate(ToPurchaseHeader, PurchaseLine, RecalculateLines, ExpectedRate);
        PurchaseLineArchive.Find();
        Assert.AreEqual(SourceRateState, PurchaseLineArchive."Non-Ded. VAT Rate State", NonDeductibleVATRateStateErr);
        PurchaseLineArchive.TestField("Non-Deductible VAT %", SourceRate);
        PurchaseLine.Get(PurchaseLine."Document Type", PurchaseLine."Document No.", PurchaseLine."Line No.");
        Assert.AreEqual(SourceRateState, PurchaseLine."Non-Ded. VAT Rate State", NonDeductibleVATRateStateErr);
        PurchaseLine.TestField("Non-Deductible VAT %", SourceRate);
    end;

    local procedure CapturePurchaseRateForCopy(var PurchaseLine: Record "Purchase Line"; var VATPostingSetup: Record "VAT Posting Setup"; SourceRateState: Enum "Non-Deductible VAT Rate State"; SourceRate: Decimal)
    var
        NonDeductibleVAT: Codeunit "Non-Deductible VAT";
    begin
        case SourceRateState of
            SourceRateState::Automatic:
                begin
                    VATPostingSetup.Validate("Non-Deductible VAT %", SourceRate);
                    VATPostingSetup.Modify(true);
                    NonDeductibleVAT.InitializeNonDeductibleVATRate(PurchaseLine);
                end;
            SourceRateState::Explicit:
                NonDeductibleVAT.SetExplicitNonDeductibleVATRate(PurchaseLine, SourceRate);
        end;
        PurchaseLine.Modify(true);
    end;

    local procedure ChangePurchaseCopyDefaults(PurchaseLine: Record "Purchase Line"; var VATPostingSetup: Record "VAT Posting Setup")
    var
        GLAccount: Record "G/L Account";
    begin
        VATPostingSetup.Validate("Non-Deductible VAT %", 80);
        VATPostingSetup.Modify(true);
        GLAccount.Get(PurchaseLine."No.");
        GLAccount.Validate("Use Non-Ded. VAT Default", true);
        GLAccount.Validate("Default Non-Deductible VAT %", 60);
        GLAccount.Modify(true);
    end;

    local procedure VerifyPostedPurchaseRate(FromDocType: Enum "Purchase Document Type From"; DocumentNo: Code[20]; GLAccountNo: Code[20]; ExpectedState: Enum "Non-Deductible VAT Rate State"; ExpectedRate: Decimal)
    var
        PurchInvLine: Record "Purch. Inv. Line";
        PurchCrMemoLine: Record "Purch. Cr. Memo Line";
        PurchRcptLine: Record "Purch. Rcpt. Line";
        ReturnShipmentLine: Record "Return Shipment Line";
        ActualState: Enum "Non-Deductible VAT Rate State";
        ActualRate: Decimal;
    begin
        case FromDocType of
            FromDocType::"Posted Invoice":
                begin
                    PurchInvLine.SetRange("Document No.", DocumentNo);
                    PurchInvLine.SetRange("No.", GLAccountNo);
                    PurchInvLine.FindFirst();
                    ActualState := PurchInvLine."Non-Ded. VAT Rate State";
                    ActualRate := PurchInvLine."Non-Deductible VAT %";
                end;
            FromDocType::"Posted Credit Memo":
                begin
                    PurchCrMemoLine.SetRange("Document No.", DocumentNo);
                    PurchCrMemoLine.SetRange("No.", GLAccountNo);
                    PurchCrMemoLine.FindFirst();
                    ActualState := PurchCrMemoLine."Non-Ded. VAT Rate State";
                    ActualRate := PurchCrMemoLine."Non-Deductible VAT %";
                end;
            FromDocType::"Posted Receipt":
                begin
                    PurchRcptLine.SetRange("Document No.", DocumentNo);
                    PurchRcptLine.SetRange("No.", GLAccountNo);
                    PurchRcptLine.FindFirst();
                    ActualState := PurchRcptLine."Non-Ded. VAT Rate State";
                    ActualRate := PurchRcptLine."Non-Deductible VAT %";
                end;
            FromDocType::"Posted Return Shipment":
                begin
                    ReturnShipmentLine.SetRange("Document No.", DocumentNo);
                    ReturnShipmentLine.SetRange("No.", GLAccountNo);
                    ReturnShipmentLine.FindFirst();
                    ActualState := ReturnShipmentLine."Non-Ded. VAT Rate State";
                    ActualRate := ReturnShipmentLine."Non-Deductible VAT %";
                end;
        end;
        Assert.AreEqual(ExpectedState, ActualState, NonDeductibleVATRateStateErr);
        Assert.AreEqual(ExpectedRate, ActualRate, NonDeductibleVATRateErr);
    end;

    local procedure VerifyCopiedPurchaseRate(ToPurchaseHeader: Record "Purchase Header"; SourcePurchaseLine: Record "Purchase Line"; RecalculateLines: Boolean; ExpectedRate: Decimal)
    var
        ToPurchaseLine: Record "Purchase Line";
        ExpectedRateState: Enum "Non-Deductible VAT Rate State";
    begin
        ToPurchaseLine.SetRange("Document Type", ToPurchaseHeader."Document Type");
        ToPurchaseLine.SetRange("Document No.", ToPurchaseHeader."No.");
        ToPurchaseLine.SetRange(Type, SourcePurchaseLine.Type);
        ToPurchaseLine.SetRange("No.", SourcePurchaseLine."No.");
        Assert.RecordCount(ToPurchaseLine, 1);
        ToPurchaseLine.FindFirst();
        ToPurchaseLine.TestField(Amount, SourcePurchaseLine.Amount);
        ToPurchaseLine.TestField("Amount Including VAT", SourcePurchaseLine."Amount Including VAT");
        ExpectedRateState := SourcePurchaseLine."Non-Ded. VAT Rate State";
        if (ExpectedRateState <> ExpectedRateState::Uninitialized) and
           not (RecalculateLines and (ExpectedRateState = ExpectedRateState::Automatic))
        then
            ExpectedRateState := ExpectedRateState::Explicit;
        Assert.AreEqual(ExpectedRateState, ToPurchaseLine."Non-Ded. VAT Rate State", NonDeductibleVATRateStateErr);
        LibraryNonDeductibleVAT.VerifyNonDeductibleAmountsInPurchLine(
            ToPurchaseLine, ExpectedRate, Round(ToPurchaseLine.Amount * ExpectedRate / 100),
            Round((ToPurchaseLine."Amount Including VAT" - ToPurchaseLine.Amount) * ExpectedRate / 100));
    end;

    local procedure RunPurchaseRateCopy(SourceRateState: Enum "Non-Deductible VAT Rate State"; SourceRate: Decimal; RecalculateLines: Boolean; ChangeVATContext: Boolean; ExpectedRate: Decimal)
    var
        VATPostingSetup: Record "VAT Posting Setup";
        DestinationVATPostingSetup: Record "VAT Posting Setup";
        VATBusinessPostingGroup: Record "VAT Business Posting Group";
        GLAccount: Record "G/L Account";
        FromPurchaseHeader: Record "Purchase Header";
        ToPurchaseHeader: Record "Purchase Header";
        FromPurchaseLine: Record "Purchase Line";
        SourcePurchaseLine: Record "Purchase Line";
        ToPurchaseLine: Record "Purchase Line";
        CopyDocumentMgt: Codeunit "Copy Document Mgt.";
    begin
        CreateFixedRatePurchaseContext(FromPurchaseHeader, FromPurchaseLine, VATPostingSetup);
        CapturePurchaseRateForCopy(FromPurchaseLine, VATPostingSetup, SourceRateState, SourceRate);
        SourcePurchaseLine := FromPurchaseLine;

        VATPostingSetup.Validate("Non-Deductible VAT %", 80);
        VATPostingSetup.Modify(true);
        GLAccount.Get(FromPurchaseLine."No.");
        GLAccount.Validate("Use Non-Ded. VAT Default", not ChangeVATContext);
        GLAccount.Validate("Default Non-Deductible VAT %", 60);
        GLAccount.Modify(true);
        LibraryPurchase.CreatePurchHeader(ToPurchaseHeader, ToPurchaseHeader."Document Type"::Invoice, FromPurchaseHeader."Buy-from Vendor No.");
        if ChangeVATContext then begin
            LibraryERM.CreateVATBusinessPostingGroup(VATBusinessPostingGroup);
            DestinationVATPostingSetup := VATPostingSetup;
            DestinationVATPostingSetup."VAT Bus. Posting Group" := VATBusinessPostingGroup.Code;
            DestinationVATPostingSetup."VAT Identifier" :=
                CopyStr(LibraryUtility.GenerateGUID(), 1, MaxStrLen(DestinationVATPostingSetup."VAT Identifier"));
            DestinationVATPostingSetup.Validate("Non-Deductible VAT %", 30);
            DestinationVATPostingSetup.Insert(true);
            ToPurchaseHeader.Validate("VAT Bus. Posting Group", VATBusinessPostingGroup.Code);
            ToPurchaseHeader.Modify(true);
        end;
        CopyDocumentMgt.SetProperties(false, RecalculateLines, false, false, true, false, false);

        CopyDocumentMgt.CopyPurchDoc(Enum::"Purchase Document Type From"::Invoice, FromPurchaseHeader."No.", ToPurchaseHeader);

        VerifyCopiedPurchaseRate(ToPurchaseHeader, SourcePurchaseLine, RecalculateLines, ExpectedRate);
        if ChangeVATContext then begin
            ToPurchaseLine.SetRange("Document Type", ToPurchaseHeader."Document Type");
            ToPurchaseLine.SetRange("Document No.", ToPurchaseHeader."No.");
            ToPurchaseLine.SetRange(Type, SourcePurchaseLine.Type);
            ToPurchaseLine.FindFirst();
            ToPurchaseLine.TestField("VAT Bus. Posting Group", ToPurchaseHeader."VAT Bus. Posting Group");
        end;
        FromPurchaseLine.Get(SourcePurchaseLine."Document Type", SourcePurchaseLine."Document No.", SourcePurchaseLine."Line No.");
        Assert.AreEqual(SourcePurchaseLine."Non-Ded. VAT Rate State", FromPurchaseLine."Non-Ded. VAT Rate State", NonDeductibleVATRateStateErr);
        LibraryNonDeductibleVAT.VerifyNonDeductibleAmountsInPurchLine(
            FromPurchaseLine, SourcePurchaseLine."Non-Deductible VAT %",
            SourcePurchaseLine."Non-Deductible VAT Base", SourcePurchaseLine."Non-Deductible VAT Amount");
    end;

    local procedure CreateCurrencySplitFixture(var PurchaseHeader: Record "Purchase Header"; var SourcePurchaseLine: Record "Purchase Line"; var PurchaseLine: Record "Purchase Line"; Rate: Decimal)
    var
        GeneralLedgerSetup: Record "General Ledger Setup";
    begin
        Initialize();
        GeneralLedgerSetup.Get();
        GeneralLedgerSetup."Amount Rounding Precision" := 0.01;
        GeneralLedgerSetup.Modify();
        PurchaseHeader."Document Type" := PurchaseHeader."Document Type"::Invoice;
        PurchaseHeader."No." := 'CURRENCY-SPLIT';
        PurchaseHeader."Currency Code" := 'SOURCE';
        PurchaseHeader."Currency Factor" := 2;
        PurchaseHeader."Posting Date" := WorkDate();
        SourcePurchaseLine."Document Type" := PurchaseHeader."Document Type";
        SourcePurchaseLine."Document No." := PurchaseHeader."No.";
        SourcePurchaseLine."Line No." := 10000;
        SourcePurchaseLine.Type := SourcePurchaseLine.Type::"G/L Account";
        SourcePurchaseLine."No." := 'SOURCE-ACCOUNT';
        SourcePurchaseLine."Currency Code" := PurchaseHeader."Currency Code";
        SourcePurchaseLine.Amount := 0.03;
        SourcePurchaseLine."VAT Base Amount" := 0.03;
        SourcePurchaseLine."Amount Including VAT" := 0.04;
        SourcePurchaseLine."Non-Ded. VAT Rate State" := SourcePurchaseLine."Non-Ded. VAT Rate State"::Explicit;
        SourcePurchaseLine."Non-Deductible VAT %" := Rate;
        SourcePurchaseLine."Non-Deductible VAT Base" := Round(0.03 * Rate / 100);
        SourcePurchaseLine."Non-Deductible VAT Amount" := Round(0.01 * Rate / 100);
        PurchaseLine := SourcePurchaseLine;
        PurchaseLine.Amount := 0.01;
        PurchaseLine."VAT Base Amount" := 0.01;
        PurchaseLine."Amount Including VAT" := 0.02;
    end;

    local procedure CreateReverseChargePostingFixture(var PurchaseHeader: Record "Purchase Header"; var TempInvoicePostingBuffer: Record "Invoice Posting Buffer")
    var
        GeneralLedgerSetup: Record "General Ledger Setup";
        VATPostingSetup: Record "VAT Posting Setup";
    begin
        Initialize();
        GeneralLedgerSetup.Get();
        GeneralLedgerSetup."Amount Rounding Precision" := 0.01;
        GeneralLedgerSetup."VAT Rounding Type" := GeneralLedgerSetup."VAT Rounding Type"::Nearest;
        GeneralLedgerSetup.Modify();
        LibraryNonDeductibleVAT.CreateNonDeductibleReverseChargeVATPostingSetup(VATPostingSetup);
        VATPostingSetup."VAT %" := 20;
        VATPostingSetup.Modify();
        PurchaseHeader."Posting Date" := WorkDate();
        TempInvoicePostingBuffer."VAT Bus. Posting Group" := VATPostingSetup."VAT Bus. Posting Group";
        TempInvoicePostingBuffer."VAT Prod. Posting Group" := VATPostingSetup."VAT Prod. Posting Group";
        TempInvoicePostingBuffer."VAT Calculation Type" := VATPostingSetup."VAT Calculation Type";
        TempInvoicePostingBuffer."Non-Ded. VAT Rate State" := TempInvoicePostingBuffer."Non-Ded. VAT Rate State"::Explicit;
        TempInvoicePostingBuffer.SetAmountsNoVAT(100, 100, 0);
    end;

    local procedure DivideThreeHalfCentPurchaseLines(LineAmount: Decimal; ExpectedVAT: Decimal; ExpectedNonDeductibleVAT: Decimal)
    var
        PurchaseHeader: Record "Purchase Header";
        TempPurchaseLine: Record "Purchase Line" temporary;
        TempVATAmountLine: Record "VAT Amount Line";
        TempNonDedVATGroup: Record "Non-Ded. VAT Group";
        TempNonDedVATGroupRemainder: Record "Non-Ded. VAT Group";
        PurchPost: Codeunit "Purch.-Post";
        NonDedVATGroupMgt: Codeunit "Non-Ded. VAT Group Mgt.";
        VATAmount: Decimal;
        NonDeductibleVATAmount: Decimal;
    begin
        CreatePurchaseRateGroupFixture(PurchaseHeader, TempPurchaseLine, LineAmount, false);
        TempPurchaseLine.FindSet();
        repeat
            TempPurchaseLine."Non-Deductible VAT %" := 50;
            TempPurchaseLine.Modify();
        until TempPurchaseLine.Next() = 0;
        TempPurchaseLine."Line No." += 10000;
        TempPurchaseLine.Insert();
        TempPurchaseLine.CalcVATAmountLines(1, PurchaseHeader, TempPurchaseLine, TempVATAmountLine, TempNonDedVATGroup);
        TempPurchaseLine.FindSet();
        repeat
            PurchPost.DivideAmount(PurchaseHeader, TempPurchaseLine, 1, 1, TempVATAmountLine, TempNonDedVATGroup, TempNonDedVATGroupRemainder);
            VATAmount += TempPurchaseLine."Amount Including VAT" - TempPurchaseLine.Amount;
            NonDeductibleVATAmount += TempPurchaseLine."Non-Deductible VAT Amount";
            if TempPurchaseLine."Amount Including VAT" = TempPurchaseLine.Amount then
                TempPurchaseLine.TestField("Non-Deductible VAT Amount", 0);
        until TempPurchaseLine.Next() = 0;
        NonDedVATGroupMgt.CheckPostingTotals(TempNonDedVATGroup, TempNonDedVATGroupRemainder, 0.01);
        Assert.AreEqual(ExpectedVAT, VATAmount, NonDeductibleVATAmountErr);
        Assert.AreEqual(ExpectedNonDeductibleVAT, NonDeductibleVATAmount, NonDeductibleVATAmountErr);
    end;

    local procedure CreatePurchaseRateGroupFixture(var PurchaseHeader: Record "Purchase Header"; var TempPurchaseLine: Record "Purchase Line" temporary; LineAmount: Decimal; PricesIncludingVAT: Boolean)
    begin
        CreatePurchaseRateGroupFixture(PurchaseHeader, TempPurchaseLine, LineAmount, PricesIncludingVAT, Enum::"Purchase Document Type"::Invoice);
    end;

    local procedure CreatePurchaseRateGroupFixture(var PurchaseHeader: Record "Purchase Header"; var TempPurchaseLine: Record "Purchase Line" temporary; LineAmount: Decimal; PricesIncludingVAT: Boolean; DocumentType: Enum "Purchase Document Type")
    var
        PurchaseLine: Record "Purchase Line";
        GeneralLedgerSetup: Record "General Ledger Setup";
        VATPostingSetup: Record "VAT Posting Setup";
    begin
        CreateFixedRatePurchaseContext(PurchaseHeader, PurchaseLine, VATPostingSetup, DocumentType);
        GeneralLedgerSetup.Get();
        GeneralLedgerSetup."Amount Rounding Precision" := 0.01;
        GeneralLedgerSetup."VAT Rounding Type" := GeneralLedgerSetup."VAT Rounding Type"::Nearest;
        GeneralLedgerSetup.Modify();
        PurchaseHeader."Prices Including VAT" := PricesIncludingVAT;
        PurchaseHeader.Modify();
        TempPurchaseLine := PurchaseLine;
        TempPurchaseLine."Line Amount" := LineAmount;
        TempPurchaseLine."Direct Unit Cost" := LineAmount;
        if PricesIncludingVAT then begin
            TempPurchaseLine.Amount := Round(LineAmount / 1.2);
            TempPurchaseLine."Amount Including VAT" := LineAmount;
        end else begin
            TempPurchaseLine.Amount := LineAmount;
            TempPurchaseLine."Amount Including VAT" := LineAmount + Round(LineAmount * 0.2);
        end;
        TempPurchaseLine."VAT Base Amount" := TempPurchaseLine.Amount;
        TempPurchaseLine."Non-Ded. VAT Rate State" := TempPurchaseLine."Non-Ded. VAT Rate State"::Explicit;
        TempPurchaseLine."Non-Deductible VAT %" := 0;
        TempPurchaseLine."Non-Deductible VAT Base" := 0;
        TempPurchaseLine."Non-Deductible VAT Amount" := 0;
        TempPurchaseLine.Insert();
        TempPurchaseLine."Line No." += 10000;
        TempPurchaseLine."Non-Deductible VAT %" := 50;
        TempPurchaseLine."Non-Deductible VAT Base" := Round(TempPurchaseLine.Amount * 0.5);
        TempPurchaseLine."Non-Deductible VAT Amount" := Round((TempPurchaseLine."Amount Including VAT" - TempPurchaseLine.Amount) * 0.5);
        TempPurchaseLine.Insert();
    end;

    local procedure CreatePostedStatisticsFixture(var TempPurchInvHeader: Record "Purch. Inv. Header" temporary; var TempPurchInvLine: Record "Purch. Inv. Line" temporary)
    var
        PurchaseHeader: Record "Purchase Header";
        TempPurchaseLine: Record "Purchase Line" temporary;
    begin
        CreatePurchaseRateGroupFixture(PurchaseHeader, TempPurchaseLine, 100, false);
        TempPurchInvHeader.TransferFields(PurchaseHeader, false, true);
        TempPurchInvHeader."No." := PurchaseHeader."No.";
        TempPurchInvHeader.Insert();
        TempPurchaseLine.FindSet();
        repeat
            TempPurchInvLine.Init();
            TempPurchInvLine.TransferFields(TempPurchaseLine, false, true);
            TempPurchInvLine."Document No." := TempPurchInvHeader."No.";
            TempPurchInvLine."Line No." := TempPurchaseLine."Line No.";
            TempPurchInvLine."Non-Ded. VAT Rate State" := TempPurchaseLine."Non-Ded. VAT Rate State";
            TempPurchInvLine.Insert();
        until TempPurchaseLine.Next() = 0;
    end;

    local procedure CreateGroupEditFixture(var PurchaseHeader: Record "Purchase Header"; var TempPurchaseLine: Record "Purchase Line" temporary; LineAmount: Decimal; PricesIncludingVAT: Boolean)
    begin
        CreatePurchaseRateGroupFixture(PurchaseHeader, TempPurchaseLine, LineAmount, PricesIncludingVAT);
        ConfigureGroupEditing();
    end;

    local procedure ConfigureGroupEditing()
    var
        GeneralLedgerSetup: Record "General Ledger Setup";
        PurchasesPayablesSetup: Record "Purchases & Payables Setup";
    begin
        GeneralLedgerSetup.Get();
        GeneralLedgerSetup."Max. VAT Difference Allowed" := 0.1;
        GeneralLedgerSetup.Modify();
        PurchasesPayablesSetup.Get();
        PurchasesPayablesSetup."Allow VAT Difference" := true;
        PurchasesPayablesSetup."Calc. Inv. Discount" := false;
        PurchasesPayablesSetup.Modify();
    end;

    local procedure CreateStatisticsPurchaseFixture(var PurchaseHeader: Record "Purchase Header"; OrderDocument: Boolean)
    var
        PurchaseLine: Record "Purchase Line";
        TempPurchaseLine: Record "Purchase Line" temporary;
        DocumentType: Enum "Purchase Document Type";
    begin
        DocumentType := DocumentType::Invoice;
        if OrderDocument then
            DocumentType := DocumentType::Order;
        CreatePurchaseRateGroupFixture(PurchaseHeader, TempPurchaseLine, 100, false, DocumentType);
        if OrderDocument then begin
            PurchaseHeader.Receive := true;
            PurchaseHeader.Invoice := true;
            PurchaseHeader.Modify();
            TempPurchaseLine.FindSet();
            repeat
                TempPurchaseLine.Quantity := 4;
                TempPurchaseLine."Quantity (Base)" := 4;
                TempPurchaseLine."Direct Unit Cost" := 25;
                TempPurchaseLine."Qty. to Invoice" := 1;
                TempPurchaseLine."Qty. to Invoice (Base)" := 1;
                TempPurchaseLine."Qty. to Receive" := 2;
                TempPurchaseLine."Qty. to Receive (Base)" := 2;
                TempPurchaseLine.Modify();
            until TempPurchaseLine.Next() = 0;
        end;
        TempPurchaseLine.FindSet();
        PurchaseLine.Get(TempPurchaseLine."Document Type", TempPurchaseLine."Document No.", TempPurchaseLine."Line No.");
        PurchaseLine := TempPurchaseLine;
        PurchaseLine.Modify();
        TempPurchaseLine.Next();
        PurchaseLine := TempPurchaseLine;
        PurchaseLine.Insert();
    end;

    local procedure VerifyStatisticsTotals(var TempVATAmountLine: Record "VAT Amount Line"; var TempNonDedVATGroup: Record "Non-Ded. VAT Group"; FullBase: Decimal; FullVAT: Decimal; NonDeductibleBase: Decimal; NonDeductibleAmount: Decimal)
    begin
        Assert.RecordCount(TempVATAmountLine, 1);
        Assert.RecordCount(TempNonDedVATGroup, 2);
        TempVATAmountLine.FindFirst();
        TempVATAmountLine.TestField("VAT Base", FullBase);
        TempVATAmountLine.TestField("VAT Amount", FullVAT);
        TempVATAmountLine.TestField("Non-Deductible VAT Base", NonDeductibleBase);
        TempVATAmountLine.TestField("Non-Deductible VAT Amount", NonDeductibleAmount);
        TempVATAmountLine.TestField("Deductible VAT Base", FullBase - NonDeductibleBase);
        TempVATAmountLine.TestField("Deductible VAT Amount", FullVAT - NonDeductibleAmount);
    end;

    local procedure PrepareFixedRateInvoicePostingBuffer(var PurchaseLine: Record "Purchase Line"; var InvoicePostingBuffer: Record "Invoice Posting Buffer")
    var
        PurchPostInvoice: Codeunit "Purch. Post Invoice";
    begin
        PurchPostInvoice.PrepareInvoicePostingBuffer(PurchaseLine, InvoicePostingBuffer);
        InvoicePostingBuffer."G/L Account" := PurchaseLine."No.";
        InvoicePostingBuffer.SetAmounts(
            PurchaseLine."Amount Including VAT" - PurchaseLine.Amount, PurchaseLine."Amount Including VAT" - PurchaseLine.Amount,
            PurchaseLine.Amount, PurchaseLine.Amount, PurchaseLine."VAT Difference", PurchaseLine."VAT Base Amount", PurchaseLine."VAT Base Amount");
        InvoicePostingBuffer."Non-Deductible VAT Base ACY" := InvoicePostingBuffer."Non-Deductible VAT Base";
        InvoicePostingBuffer."Non-Deductible VAT Amount ACY" := InvoicePostingBuffer."Non-Deductible VAT Amount";
    end;

    local procedure CreateFixedRatePurchaseContext(var PurchaseHeader: Record "Purchase Header"; var PurchaseLine: Record "Purchase Line"; var VATPostingSetup: Record "VAT Posting Setup")
    begin
        CreateFixedRatePurchaseContext(PurchaseHeader, PurchaseLine, VATPostingSetup, Enum::"Purchase Document Type"::Invoice);
    end;

    local procedure CreateFixedRatePurchaseContext(var PurchaseHeader: Record "Purchase Header"; var PurchaseLine: Record "Purchase Line"; var VATPostingSetup: Record "VAT Posting Setup"; DocumentType: Enum "Purchase Document Type")
    var
        GLAccount: Record "G/L Account";
        Vendor: Record Vendor;
    begin
        Initialize();
        LibraryNonDeductibleVAT.CreateVATPostingSetupWithNonDeductibleDetail(VATPostingSetup, 20, 50);
        GLAccount.Get(LibraryERM.CreateGLAccountWithVATPostingSetup(VATPostingSetup, Enum::"General Posting Type"::Purchase));
        Vendor.Get(LibraryPurchase.CreateVendorWithVATBusPostingGroup(VATPostingSetup."VAT Bus. Posting Group"));
        Vendor.Validate("Gen. Bus. Posting Group", GLAccount."Gen. Bus. Posting Group");
        Vendor.Validate("VAT Bus. Posting Group", VATPostingSetup."VAT Bus. Posting Group");
        Vendor.Validate("Prices Including VAT", false);
        Vendor.Modify(true);
        LibraryPurchase.CreatePurchHeader(PurchaseHeader, DocumentType, Vendor."No.");
        LibraryPurchase.CreatePurchaseLine(PurchaseLine, PurchaseHeader, PurchaseLine.Type::"G/L Account", GLAccount."No.", 1);
        PurchaseLine.Validate("Direct Unit Cost", 100);
        PurchaseLine.Modify(true);
    end;

    local procedure CreateFixedRateJournalContext(var GenJournalLine: Record "Gen. Journal Line"; var VATPostingSetup: Record "VAT Posting Setup")
    begin
        Initialize();
        LibraryNonDeductibleVAT.CreateVATPostingSetupWithNonDeductibleDetail(VATPostingSetup, 20, 50);
        LibraryJournals.CreateGenJournalLineWithBatch(
            GenJournalLine, GenJournalLine."Document Type"::" ", GenJournalLine."Account Type"::"G/L Account",
            LibraryERM.CreateGLAccountWithVATPostingSetup(VATPostingSetup, Enum::"General Posting Type"::Purchase), 120);
    end;

    local procedure InitializeFixedRateContext(var VATPostingSetup: Record "VAT Posting Setup"; var DefaultGLAccount: Record "G/L Account")
    begin
        Initialize();
        VATPostingSetup."VAT Calculation Type" := VATPostingSetup."VAT Calculation Type"::"Normal VAT";
        VATPostingSetup."Allow Non-Deductible VAT" := VATPostingSetup."Allow Non-Deductible VAT"::Allow;
        VATPostingSetup."Non-Deductible VAT %" := 50;
        DefaultGLAccount."No." := 'ND-DEFAULT';
        DefaultGLAccount."Account Type" := DefaultGLAccount."Account Type"::Posting;
    end;

    local procedure Initialize()
    begin
        LibraryTestInitialize.OnTestInitialize(Codeunit::"Non-Deductible UT");
        LibrarySetupStorage.Restore();
        if isInitialized then
            exit;

        LibraryTestInitialize.OnBeforeTestSuiteInitialize(Codeunit::"Non-Deductible UT");
        LibraryNonDeductibleVAT.EnableNonDeductibleVAT();
        LibrarySetupStorage.Save(Database::"VAT Setup");
        LibrarySetupStorage.Save(Database::"Purchases & Payables Setup");
        LibrarySetupStorage.Save(Database::"General Ledger Setup");
        isInitialized := true;
        Commit();
        LibraryTestInitialize.OnAfterTestSuiteInitialize(Codeunit::"Non-Deductible UT");
    end;

    local procedure CreateRecurringJournalLine(var GenJournalLine: Record "Gen. Journal Line"; GenJournalBatch: Record "Gen. Journal Batch"; RecurringMethod: Enum "Gen. Journal Recurring Method"; DocumentType: Enum "Gen. Journal Document Type"; AccountNo: Code[20]; Amount: Decimal; DocumentNo: Code[20])
    begin
        LibraryERM.CreateGeneralJnlLine(
          GenJournalLine, GenJournalBatch."Journal Template Name", GenJournalBatch.Name, DocumentType,
          GenJournalLine."Account Type"::"G/L Account", AccountNo, Amount);
        GenJournalLine.Validate("Recurring Method", RecurringMethod);
        GenJournalLine.Validate("Document No.", DocumentNo);

        Evaluate(GenJournalLine."Recurring Frequency", '<' + Format(LibraryRandom.RandInt(5)) + 'M>');
        GenJournalLine.Modify(true);
    end;

    local procedure CreateGLAccount(IncomeBalance: Enum "G/L Account Report Type"): Code[20]
    var
        GLAccount: Record "G/L Account";
    begin
        LibraryERM.CreateGLAccount(GLAccount);
        GLAccount.Validate("Income/Balance", IncomeBalance);
        GLAccount.Modify(true);
        exit(GLAccount."No.");
    end;

    local procedure CreateRecurringGenJournalBatch(var GenJournalBatch: Record "Gen. Journal Batch")
    var
        GenJournalTemplate: Record "Gen. Journal Template";
    begin
        LibraryERM.CreateRecurringTemplateName(GenJournalTemplate);
        LibraryERM.CreateRecurringBatchName(GenJournalBatch, GenJournalTemplate.Name);
    end;

    local procedure CreateGeneralPostingSetupForVAT(var GLAccountNo: Code[20])
    var
        GenBusinessPostingGroup: Record "Gen. Business Posting Group";
        GenProductPostingGroup: Record "Gen. Product Posting Group";
        GeneralPostingSetup: Record "General Posting Setup";
        GLAccount: Record "G/L Account";
    begin
        LibraryERM.CreateGenBusPostingGroup(GenBusinessPostingGroup);
        LibraryERM.CreateGenProdPostingGroup(GenProductPostingGroup);

        GLAccountNo := CreateGLAccount(GLAccount."Income/Balance"::"Balance Sheet");

        GLAccount.Get(GLAccountNo);
        GLAccount.Validate("Gen. Posting Type", GLAccount."Gen. Posting Type"::Purchase);
        GLAccount.Validate("Gen. Bus. Posting Group", GenBusinessPostingGroup.Code);
        GLAccount.Validate("Gen. Prod. Posting Group", GenProductPostingGroup.Code);
        GLAccount.Modify();

        LibraryERM.CreateGeneralPostingSetup(GeneralPostingSetup, GenBusinessPostingGroup.Code, GenProductPostingGroup.Code);
    end;

    local procedure ValidateRecurringJnlLineReversalParameters(var GenJournalLine: Record "Gen. Journal Line"; DocumentNo: Code[20])
    begin
        GenJournalLine.Validate("Document No.", DocumentNo);
        Evaluate(GenJournalLine."Recurring Frequency", '<' + Format(LibraryRandom.RandIntInRange(15, 15)) + 'D>');
        Evaluate(GenJournalLine."Reverse Date Calculation", '<' + Format(LibraryRandom.RandIntInRange(1, 1)) + 'D>');
        GenJournalLine.Validate("Posting Date", Today);
        GenJournalLine.Validate("VAT Reporting Date", Today);
        GenJournalLine.Modify(true);
    end;

    local procedure VerifyGLEntryAmountByAccountNo(ExpectedAmount: Decimal; GLAccountNo: Code[20]; DocumentNo: Code[20])
    var
        GLEntry: Record "G/L Entry";
    begin
        GLEntry.SetRange("Document No.", DocumentNo);
        GLEntry.SetRange("Document Type", GLEntry."Document Type"::" ");
        GLEntry.SetRange("G/L Account No.", GLAccountNo);
        GLEntry.CalcSums(Amount);
        Assert.AreEqual(ExpectedAmount, GLEntry.Amount, StrSubstNo(GLEntryAmountErrLbl, GLEntry.FieldCaption(Amount), ExpectedAmount, GLEntry."G/L Account No."));
    end;

    local procedure VerifyVATEntry(ExpectedAmount: Decimal; DocumentNo: Code[20])
    var
        VATEntry: Record "VAT Entry";
    begin
        VATEntry.SetRange("Document No.", DocumentNo);
        VATEntry.CalcSums(Amount, Base, "Non-Deductible VAT Amount", "Non-Deductible VAT Base");
        Assert.AreEqual(ExpectedAmount, VATEntry.Base, StrSubstNo(AmountErrorLbl, VATEntry.FieldCaption(Base), ExpectedAmount));
        Assert.AreEqual(ExpectedAmount, VATEntry.Amount, StrSubstNo(AmountErrorLbl, VATEntry.FieldCaption(Amount), ExpectedAmount));
        Assert.AreEqual(ExpectedAmount, VATEntry."Non-Deductible VAT Base", StrSubstNo(AmountErrorLbl, VATEntry.FieldCaption("Non-Deductible VAT Base"), ExpectedAmount));
        Assert.AreEqual(ExpectedAmount, VATEntry."Non-Deductible VAT Amount", StrSubstNo(AmountErrorLbl, VATEntry.FieldCaption("Non-Deductible VAT Amount"), ExpectedAmount));
    end;

    local procedure CreateGLAccountWithVATPostingSetup(var VATRate: Decimal) GLAccountNo: Code[20]
    var
        VATPostingSetup: Record "VAT Posting Setup";
    begin
        VATRate := LibraryRandom.RandIntInRange(2, 5);
        LibraryERM.CreateVATPostingSetupWithAccounts(VATPostingSetup,
           VATPostingSetup."VAT Calculation Type"::"Normal VAT", VATRate);
        GLAccountNo := VATPostingSetup."Purchase VAT Account";
        UpdateGLAccountPostingGroups(GLAccountNo,
           VATPostingSetup."VAT Prod. Posting Group", VATPostingSetup."VAT Bus. Posting Group");
    end;

    local procedure UpdateGLAccountPostingGroups(GLAccountNo: Code[20]; VATProdPostingGroup: Code[20]; VATBusPostingGroup: Code[20])
    var
        GLAccount: Record "G/L Account";
        GenProductPostingGroup: Record "Gen. Product Posting Group";
    begin
        GLAccount.Get(GLAccountNo);
        LibraryERM.CreateGenProdPostingGroup(GenProductPostingGroup);
        GLAccount."Gen. Posting Type" := GLAccount."Gen. Posting Type"::Purchase;
        GLAccount.Validate("Account Category", GLAccount."Account Category"::Expense);
        GLAccount.Validate("Account Type", GLAccount."Account Type"::Posting);
        GLAccount.Validate("Direct Posting", true);
        GLAccount."Gen. Prod. Posting Group" := GenProductPostingGroup.Code;
        GLAccount."VAT Prod. Posting Group" := VATProdPostingGroup;
        GLAccount."VAT Bus. Posting Group" := VATBusPostingGroup;
        GLAccount.Modify(true);
    end;
}