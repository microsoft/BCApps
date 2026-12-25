#pragma warning disable AA0210
codeunit 134831 "Alloc. Acc. Purch. E2E Tests"
{
    Subtype = Test;
    TestPermissions = Disabled;

    var
        LibraryDimension: Codeunit "Library - Dimension";
        LibraryVariableStorage: Codeunit "Library - Variable Storage";
        LibraryPurchase: Codeunit "Library - Purchase";
        TestProxyNotifMgtExt: Codeunit "Test Proxy Notif. Mgt. Ext.";
        LibraryTestInitialize: Codeunit "Library - Test Initialize";
        LibraryJournals: Codeunit "Library - Journals";
        LibraryERM: Codeunit "Library - ERM";
        LibraryRandom: Codeunit "Library - Random";
        LibraryUtility: Codeunit "Library - Utility";
        Any: Codeunit Any;
        Assert: Codeunit Assert;
        Initialized: Boolean;
        AmountMisMatchErr: Label 'Amount must be equal.';
        ExplicitDestinationErr: Label 'Generated line must use an explicit destination';

    [Test]
    procedure TestInheritFromParentRoundingDistributesCorrectly()
    var
        DestinationGLAccount: Record "G/L Account";
        AllocationAccount: Record "Allocation Account";
        PurchaseHeader: Record "Purchase Header";
        PurchInvHeader: Record "Purch. Inv. Header";
        PurchInvLine: Record "Purch. Inv. Line";
        PostedAmount: Decimal;
    begin
        // [FEATURE] [AI test]
        // [SCENARIO 624591] Verify rounding is correctly distributed when using Inherit from Parent with Split Amount
        Initialize();

        // [GIVEN] Destination G/L Account "G"
        DestinationGLAccount.Get(LibraryERM.CreateGLAccountWithPurchSetup());

        // [GIVEN] Fixed Allocation Account "AA" with three distribution lines using Inherit from Parent and Split Amount
        CreateFixedAllocationAccountWithThreeInheritFromParentDistributions(AllocationAccount);

        // [GIVEN] Purchase Invoice "PI" with G/L Account "G" and Selected Allocation Account "AA" with amount that causes rounding
        CreatePurchInvoiceWithInheritFromParentAllocation(PurchaseHeader, DestinationGLAccount."No.", AllocationAccount."No.", GetLineAmountToForceRounding());

        // [WHEN] Purchase Invoice "PI" is posted
        PurchInvHeader.Get(LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, true));

        // [THEN] The total of all posted line amounts equals the original amount exactly
        PurchInvLine.SetRange("Document No.", PurchInvHeader."No.");
        PurchInvLine.SetRange("No.", DestinationGLAccount."No.");
        PurchInvLine.SetRange(Type, PurchInvLine.Type::"G/L Account");
        Assert.AreEqual(3, PurchInvLine.Count(), 'Three Purchase Invoice Lines should be created');

        PurchInvLine.FindSet();
        repeat
            PostedAmount += PurchInvLine."Line Amount";
        until PurchInvLine.Next() = 0;

        Assert.AreEqual(GetLineAmountToForceRounding(), PostedAmount, 'Total posted amount must equal original amount');
    end;

    [Test]
    procedure GenerateInheritFromParentAllocationUsesVATExclusiveAmount()
    var
        AllocationAccount: Record "Allocation Account";
        TempAllocationLine: Record "Allocation Line";
        VATPostingSetup: Record "VAT Posting Setup";
        GeneralPostingSetup: Record "General Posting Setup";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        PurchaseAllocAccMgt: Codeunit "Purchase Alloc. Acc. Mgt.";
        GLAccountNo: Code[20];
        PostingDate: Date;
        AmountToAllocate: Decimal;
        ExpectedAmount: Decimal;
        ExpectedAmountInclVAT: Decimal;
    begin
        // [SCENARIO 660491] Inherit from Parent allocations use the VAT-exclusive source amount when prices include VAT.
        Initialize();

        // [GIVEN] A purchase G/L account with 19% VAT and allocation shares of 25%, 25% and 50%.
        LibraryERM.CreateVATPostingSetupWithAccounts(VATPostingSetup, VATPostingSetup."VAT Calculation Type"::"Normal VAT", 19);
        GLAccountNo := LibraryERM.CreateGLAccountWithVATPostingSetup(VATPostingSetup, "General Posting Type"::Purchase);
        LibraryERM.FindGeneralPostingSetup(GeneralPostingSetup);
        CreateFixedAllocationAccountWithInheritFromParentShares(AllocationAccount, 25, 25, 50);

        // [GIVEN] A VAT-inclusive purchase invoice with a selected allocation account and a source amount of 100 net / 119 gross.
        LibraryPurchase.CreatePurchHeader(
            PurchaseHeader, PurchaseHeader."Document Type"::Invoice,
            LibraryPurchase.CreateVendorWithBusPostingGroups(GeneralPostingSetup."Gen. Bus. Posting Group", VATPostingSetup."VAT Bus. Posting Group"));
        PurchaseHeader.Validate("Prices Including VAT", true);
        PurchaseHeader.Modify(true);
        LibraryPurchase.CreatePurchaseLine(PurchaseLine, PurchaseHeader, PurchaseLine.Type::"G/L Account", GLAccountNo, 1);
        PurchaseLine.Validate("Direct Unit Cost", 119);
        PurchaseLine.Validate("Selected Alloc. Account No.", AllocationAccount."No.");
        PurchaseLine.Modify(true);
        ExpectedAmount := 100;
        ExpectedAmountInclVAT := 119;
        Assert.AreEqual(ExpectedAmount, PurchaseLine.Amount, PurchaseLine.FieldCaption(Amount));
        Assert.AreEqual(ExpectedAmountInclVAT, PurchaseLine."Line Amount", PurchaseLine.FieldCaption("Line Amount"));

        // [WHEN] Allocation distributions are generated from the source line.
        PurchaseAllocAccMgt.GetOrGenerateAllocationLines(TempAllocationLine, PurchaseLine.SystemId, AmountToAllocate, PostingDate);

        // [THEN] The allocation basis and distribution total are 100 net, not 119 gross.
        Assert.AreEqual(ExpectedAmount, AmountToAllocate, 'Allocation basis must exclude VAT');
        Assert.RecordCount(TempAllocationLine, 3);
        TempAllocationLine.CalcSums(Amount);
        Assert.AreEqual(ExpectedAmount, TempAllocationLine.Amount, 'Allocation distributions must total the VAT-exclusive source amount');
    end;

    [Test]
    procedure AllocationBasisExcludesVATBeforeInvoiceDiscount()
    begin
        // [SCENARIO 660491] Prices excluding VAT allocate the line amount before invoice discount.
        VerifyAllocationBasisBeforeInvoiceDiscount(false);
    end;

    [Test]
    procedure AllocationBasisExcludesVATBeforeInvoiceDiscountWithPricesInclVAT()
    begin
        // [SCENARIO 660491] Prices including VAT allocate the VAT-exclusive line amount before invoice discount.
        VerifyAllocationBasisBeforeInvoiceDiscount(true);
    end;

    local procedure VerifyAllocationBasisBeforeInvoiceDiscount(PricesIncludingVAT: Boolean)
    var
        AllocationAccount: Record "Allocation Account";
        TempAllocationLine: Record "Allocation Line";
        VATPostingSetup: Record "VAT Posting Setup";
        GeneralPostingSetup: Record "General Posting Setup";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        PurchaseAllocAccMgt: Codeunit "Purchase Alloc. Acc. Mgt.";
        GLAccountNo: Code[20];
        PostingDate: Date;
        LineAmount: Decimal;
        ExpectedAmountToAllocate: Decimal;
        AmountToAllocate: Decimal;
        ExpectedDiscountedAmount: Decimal;
    begin
        Initialize();

        // [GIVEN] A purchase G/L account with 21% VAT and three Inherit from Parent shares.
        LibraryERM.CreateVATPostingSetupWithAccounts(VATPostingSetup, VATPostingSetup."VAT Calculation Type"::"Normal VAT", 21);
        GLAccountNo := LibraryERM.CreateGLAccountWithVATPostingSetup(VATPostingSetup, "General Posting Type"::Purchase);
        LibraryERM.FindGeneralPostingSetup(GeneralPostingSetup);
        CreateFixedAllocationAccountWithInheritFromParentShares(AllocationAccount, 25, 25, 50);
        LibraryPurchase.CreatePurchHeader(
            PurchaseHeader, PurchaseHeader."Document Type"::Invoice,
            LibraryPurchase.CreateVendorWithBusPostingGroups(GeneralPostingSetup."Gen. Bus. Posting Group", VATPostingSetup."VAT Bus. Posting Group"));
        PurchaseHeader.Validate("Prices Including VAT", PricesIncludingVAT);
        PurchaseHeader.Modify(true);

        // [GIVEN] The line has a VAT-exclusive amount of 1100 before a 10% invoice discount.
        ExpectedAmountToAllocate := 1100;
        ExpectedDiscountedAmount := 990;
        LineAmount := ExpectedAmountToAllocate;
        if PricesIncludingVAT then
            LineAmount *= 1 + VATPostingSetup."VAT %" / 100;
        LibraryPurchase.CreatePurchaseLine(PurchaseLine, PurchaseHeader, PurchaseLine.Type::"G/L Account", GLAccountNo, 1);
        PurchaseLine.Validate("Direct Unit Cost", LineAmount);
        PurchaseLine.Validate("Selected Alloc. Account No.", AllocationAccount."No.");
        PurchaseLine.Validate("Allow Invoice Disc.", true);
        PurchaseLine.Validate("Inv. Discount Amount", LineAmount / 10);
        PurchaseLine.Modify(true);
        PurchaseLine.TestField(Amount, ExpectedDiscountedAmount);

        // [WHEN] The allocation distributions are generated.
        PurchaseAllocAccMgt.GetOrGenerateAllocationLines(TempAllocationLine, PurchaseLine.SystemId, AmountToAllocate, PostingDate);

        // [THEN] The shares total 1100 before invoice discount, not the already-discounted 990.
        Assert.AreEqual(ExpectedAmountToAllocate, AmountToAllocate, 'Allocation basis must exclude VAT but retain invoice discount');
        Assert.RecordCount(TempAllocationLine, 3);
        TempAllocationLine.CalcSums(Amount);
        TempAllocationLine.TestField(Amount, ExpectedAmountToAllocate);
    end;

    [Test]
    procedure ExplicitGLAllocationWithPricesInclVATPreservesTotals()
    var
        AllocationAccount: Record "Allocation Account";
        VATPostingSetup: Record "VAT Posting Setup";
        GeneralPostingSetup: Record "General Posting Setup";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        PurchInvHeader: Record "Purch. Inv. Header";
        PurchInvLine: Record "Purch. Inv. Line";
        VATEntry: Record "VAT Entry";
        SourceAccountNo: Code[20];
        FirstAccountNo: Code[20];
        SecondAccountNo: Code[20];
        ExpectedAmount: Decimal;
        ExpectedGrossAmount: Decimal;
    begin
        // [SCENARIO 660491] Explicit G/L destinations preserve VAT-inclusive totals without Inherit from Parent shares.
        Initialize();

        // [GIVEN] A 119 gross source at 19% VAT and two explicit G/L destinations.
        LibraryERM.CreateVATPostingSetupWithAccounts(VATPostingSetup, VATPostingSetup."VAT Calculation Type"::"Normal VAT", 19);
        SourceAccountNo := LibraryERM.CreateGLAccountWithVATPostingSetup(VATPostingSetup, "General Posting Type"::Purchase);
        FirstAccountNo := LibraryERM.CreateGLAccountWithVATPostingSetup(VATPostingSetup, "General Posting Type"::Purchase);
        SecondAccountNo := LibraryERM.CreateGLAccountWithVATPostingSetup(VATPostingSetup, "General Posting Type"::Purchase);
        LibraryERM.FindGeneralPostingSetup(GeneralPostingSetup);
        CreateFixedAllocationAccountWithTwoDistributions(AllocationAccount, FirstAccountNo, 50, SecondAccountNo, 50);
        LibraryPurchase.CreatePurchHeader(
            PurchaseHeader, PurchaseHeader."Document Type"::Invoice,
            LibraryPurchase.CreateVendorWithBusPostingGroups(GeneralPostingSetup."Gen. Bus. Posting Group", VATPostingSetup."VAT Bus. Posting Group"));
        PurchaseHeader.Validate("Vendor Invoice No.", LibraryUtility.GenerateGUID());
        PurchaseHeader.Validate("Prices Including VAT", true);
        PurchaseHeader.Modify(true);
        ExpectedAmount := 100;
        ExpectedGrossAmount := 119;
        LibraryPurchase.CreatePurchaseLine(PurchaseLine, PurchaseHeader, PurchaseLine.Type::"G/L Account", SourceAccountNo, 1);
        PurchaseLine.Validate("Direct Unit Cost", ExpectedGrossAmount);
        PurchaseLine.Validate("Selected Alloc. Account No.", AllocationAccount."No.");
        PurchaseLine.Modify(true);
        PurchaseLine.TestField(Amount, ExpectedAmount);

        // [WHEN] Lines are generated for the explicit destinations.
        CreateLinesFromAllocationAccountLine(PurchaseLine);
        PurchaseLine.Delete();

        // [THEN] Each destination receives 59.50 gross and 50 net.
        PurchaseLine.SetRange("Document Type", PurchaseHeader."Document Type");
        PurchaseLine.SetRange("Document No.", PurchaseHeader."No.");
        PurchaseLine.SetRange(Type, PurchaseLine.Type::"G/L Account");
        Assert.RecordCount(PurchaseLine, 2);
        PurchaseLine.FindSet();
        repeat
            Assert.IsTrue(
                PurchaseLine."No." in [FirstAccountNo, SecondAccountNo],
                ExplicitDestinationErr);
            PurchaseLine.TestField("Line Amount", ExpectedGrossAmount / 2);
            PurchaseLine.TestField(Amount, ExpectedAmount / 2);
            PurchaseLine.TestField("Amount Including VAT", ExpectedGrossAmount / 2);
        until PurchaseLine.Next() = 0;
        PurchaseHeader."Doc. Amount Incl. VAT" := ExpectedGrossAmount;
        PurchaseHeader."Doc. Amount VAT" := ExpectedGrossAmount - ExpectedAmount;
        PurchaseHeader.Modify(true);

        // [WHEN] The invoice is posted.
        PurchInvHeader.Get(LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, true));

        // [THEN] Posted net, gross and VAT totals are 100, 119 and 19.
        PurchInvHeader.CalcFields(Amount, "Amount Including VAT");
        PurchInvHeader.TestField(Amount, ExpectedAmount);
        PurchInvHeader.TestField("Amount Including VAT", ExpectedGrossAmount);
        PurchInvLine.SetRange("Document No.", PurchInvHeader."No.");
        PurchInvLine.SetRange(Type, PurchInvLine.Type::"G/L Account");
        Assert.RecordCount(PurchInvLine, 2);
        PurchInvLine.CalcSums(Amount, "Amount Including VAT");
        PurchInvLine.TestField(Amount, ExpectedAmount);
        PurchInvLine.TestField("Amount Including VAT", ExpectedGrossAmount);
        VATEntry.SetRange("Document Type", VATEntry."Document Type"::Invoice);
        VATEntry.SetRange("Document No.", PurchInvHeader."No.");
        VATEntry.SetRange("Posting Date", PurchInvHeader."Posting Date");
        Assert.RecordIsNotEmpty(VATEntry);
        VATEntry.CalcSums(Base, Amount);
        VATEntry.TestField(Base, ExpectedAmount);
        VATEntry.TestField(Amount, ExpectedGrossAmount - ExpectedAmount);
    end;

    [Test]
    procedure PostInvoiceWithInheritedAndExplicitAllocationsPreservesVATTotals()
    var
        InheritedAllocationAccount: Record "Allocation Account";
        ExplicitAllocationAccount: Record "Allocation Account";
        VATPostingSetup: Record "VAT Posting Setup";
        GeneralPostingSetup: Record "General Posting Setup";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        PurchInvHeader: Record "Purch. Inv. Header";
        PurchInvLine: Record "Purch. Inv. Line";
        VATEntry: Record "VAT Entry";
        SourceAccountNo: Code[20];
        FirstAccountNo: Code[20];
        SecondAccountNo: Code[20];
        ExpectedAmount: Decimal;
        ExpectedGrossAmount: Decimal;
    begin
        // [SCENARIO 660491] Whole-document generation does not apply inherited VAT conversion to a following explicit allocation.
        Initialize();

        // [GIVEN] An inherited allocation and an explicit allocation using the same 19% VAT setup.
        LibraryERM.CreateVATPostingSetupWithAccounts(VATPostingSetup, VATPostingSetup."VAT Calculation Type"::"Normal VAT", 19);
        SourceAccountNo := LibraryERM.CreateGLAccountWithVATPostingSetup(VATPostingSetup, "General Posting Type"::Purchase);
        FirstAccountNo := LibraryERM.CreateGLAccountWithVATPostingSetup(VATPostingSetup, "General Posting Type"::Purchase);
        SecondAccountNo := LibraryERM.CreateGLAccountWithVATPostingSetup(VATPostingSetup, "General Posting Type"::Purchase);
        LibraryERM.FindGeneralPostingSetup(GeneralPostingSetup);
        CreateFixedAllocationAccountWithInheritFromParentShares(InheritedAllocationAccount, 25, 25, 50);
        CreateFixedAllocationAccountWithTwoDistributions(ExplicitAllocationAccount, FirstAccountNo, 50, SecondAccountNo, 50);
        LibraryPurchase.CreatePurchHeader(
            PurchaseHeader, PurchaseHeader."Document Type"::Invoice,
            LibraryPurchase.CreateVendorWithBusPostingGroups(GeneralPostingSetup."Gen. Bus. Posting Group", VATPostingSetup."VAT Bus. Posting Group"));
        PurchaseHeader.Validate("Vendor Invoice No.", LibraryUtility.GenerateGUID());
        PurchaseHeader.Validate("Prices Including VAT", true);
        PurchaseHeader.Modify(true);
        ExpectedAmount := 100;
        ExpectedGrossAmount := 119;

        // [GIVEN] Two 119 gross source lines, with the inherited allocation preceding the explicit allocation.
        LibraryPurchase.CreatePurchaseLine(PurchaseLine, PurchaseHeader, PurchaseLine.Type::"G/L Account", SourceAccountNo, 1);
        PurchaseLine.Validate("Direct Unit Cost", ExpectedGrossAmount);
        PurchaseLine.Validate("Selected Alloc. Account No.", InheritedAllocationAccount."No.");
        PurchaseLine.Modify(true);
        LibraryPurchase.CreatePurchaseLine(PurchaseLine, PurchaseHeader, PurchaseLine.Type::"G/L Account", SourceAccountNo, 1);
        PurchaseLine.Validate("Direct Unit Cost", ExpectedGrossAmount);
        PurchaseLine.Validate("Selected Alloc. Account No.", ExplicitAllocationAccount."No.");
        PurchaseLine.Modify(true);
        PurchaseHeader."Doc. Amount Incl. VAT" := 2 * ExpectedGrossAmount;
        PurchaseHeader."Doc. Amount VAT" := 2 * (ExpectedGrossAmount - ExpectedAmount);
        PurchaseHeader.Modify(true);

        // [WHEN] Posting generates all allocation lines using the same codeunit instance.
        PurchInvHeader.Get(LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, true));

        // [THEN] Each explicit destination receives 59.50 gross and 50 net, without another VAT conversion.
        PurchInvLine.SetRange("Document No.", PurchInvHeader."No.");
        PurchInvLine.SetRange(Type, PurchInvLine.Type::"G/L Account");
        PurchInvLine.SetFilter("No.", '%1|%2', FirstAccountNo, SecondAccountNo);
        Assert.RecordCount(PurchInvLine, 2);
        PurchInvLine.FindSet();
        repeat
            PurchInvLine.TestField("Line Amount", ExpectedGrossAmount / 2);
            PurchInvLine.TestField(Amount, ExpectedAmount / 2);
            PurchInvLine.TestField("Amount Including VAT", ExpectedGrossAmount / 2);
        until PurchInvLine.Next() = 0;

        // [THEN] The inherited lines retain 100 net and 119 gross.
        PurchInvLine.SetRange("No.", SourceAccountNo);
        Assert.RecordCount(PurchInvLine, 3);
        PurchInvLine.CalcSums(Amount, "Amount Including VAT");
        PurchInvLine.TestField(Amount, ExpectedAmount);
        PurchInvLine.TestField("Amount Including VAT", ExpectedGrossAmount);

        // [THEN] The posted invoice and VAT entries total 200 net, 238 gross and 38 VAT.
        PurchInvHeader.CalcFields(Amount, "Amount Including VAT");
        PurchInvHeader.TestField(Amount, 2 * ExpectedAmount);
        PurchInvHeader.TestField("Amount Including VAT", 2 * ExpectedGrossAmount);
        VATEntry.SetRange("Document Type", VATEntry."Document Type"::Invoice);
        VATEntry.SetRange("Document No.", PurchInvHeader."No.");
        VATEntry.SetRange("Posting Date", PurchInvHeader."Posting Date");
        Assert.RecordIsNotEmpty(VATEntry);
        VATEntry.CalcSums(Base, Amount);
        VATEntry.TestField(Base, 2 * ExpectedAmount);
        VATEntry.TestField(Amount, 2 * (ExpectedGrossAmount - ExpectedAmount));
    end;

    [Test]
    procedure PostInvoiceWithAutomaticAndManualInheritedAllocationsPreservesVATTotals()
    var
        AllocationAccount: Record "Allocation Account";
        TempAllocationLine: Record "Allocation Line" temporary;
        AllocAccManualOverride: Record "Alloc. Acc. Manual Override";
        VATPostingSetup: Record "VAT Posting Setup";
        GeneralPostingSetup: Record "General Posting Setup";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        PurchInvHeader: Record "Purch. Inv. Header";
        PurchInvLine: Record "Purch. Inv. Line";
        VATEntry: Record "VAT Entry";
        SourceAccountNo: array[2] of Code[20];
        ManualAmounts: array[3] of Decimal;
        AmountToAllocate: Decimal;
        PostingDate: Date;
        i: Integer;
    begin
        // [SCENARIO 660491] A manually saved inherited allocation retains net-to-gross conversion after an automatic inherited source.
        Initialize();

        // [GIVEN] A VAT-inclusive invoice with two 119 gross sources at 19% VAT and inherited shares.
        LibraryERM.CreateVATPostingSetupWithAccounts(VATPostingSetup, VATPostingSetup."VAT Calculation Type"::"Normal VAT", 19);
        LibraryERM.FindGeneralPostingSetup(GeneralPostingSetup);
        CreateFixedAllocationAccountWithInheritFromParentShares(AllocationAccount, 25, 25, 50);
        LibraryPurchase.CreatePurchHeader(
            PurchaseHeader, PurchaseHeader."Document Type"::Invoice,
            LibraryPurchase.CreateVendorWithBusPostingGroups(GeneralPostingSetup."Gen. Bus. Posting Group", VATPostingSetup."VAT Bus. Posting Group"));
        PurchaseHeader.Validate("Vendor Invoice No.", LibraryUtility.GenerateGUID());
        PurchaseHeader.Validate("Prices Including VAT", true);
        PurchaseHeader.Modify(true);
        for i := 1 to ArrayLen(SourceAccountNo) do begin
            SourceAccountNo[i] := LibraryERM.CreateGLAccountWithVATPostingSetup(VATPostingSetup, "General Posting Type"::Purchase);
            LibraryPurchase.CreatePurchaseLine(PurchaseLine, PurchaseHeader, PurchaseLine.Type::"G/L Account", SourceAccountNo[i], 1);
            PurchaseLine.Validate("Direct Unit Cost", 119);
            PurchaseLine.Validate("Selected Alloc. Account No.", AllocationAccount."No.");
            PurchaseLine.Modify(true);
        end;

        // [GIVEN] The second source's resolved inherited distributions are redistributed and saved as 20, 30 and 50 net.
        TempAllocationLine.GetOrGenerateAllocationLines(
            TempAllocationLine, PurchaseLine.SystemId, Database::"Purchase Line", AmountToAllocate, PostingDate);
        Assert.AreEqual(100, AmountToAllocate, PurchaseLine.FieldCaption(Amount));
        ManualAmounts[1] := 20;
        ManualAmounts[2] := 30;
        ManualAmounts[3] := 50;
        Assert.RecordCount(TempAllocationLine, ArrayLen(ManualAmounts));
        TempAllocationLine.FindSet();
        for i := 1 to ArrayLen(ManualAmounts) do begin
            TempAllocationLine.TestField("Destination Account Type", TempAllocationLine."Destination Account Type"::"G/L Account");
            TempAllocationLine.TestField("Destination Account Number", SourceAccountNo[2]);
            TempAllocationLine.Amount := ManualAmounts[i];
            TempAllocationLine.Modify();
            TempAllocationLine.Next();
        end;
        TempAllocationLine.SaveChangesToAllocationLines(TempAllocationLine, PurchaseLine.SystemId, Database::"Purchase Line", AmountToAllocate);
        PurchaseLine.CalcFields("Alloc. Acc. Modified by User");
        PurchaseLine.TestField("Alloc. Acc. Modified by User", true);
        AllocAccManualOverride.SetRange("Parent System Id", PurchaseLine.SystemId);
        AllocAccManualOverride.SetRange("Parent Table Id", Database::"Purchase Line");
        AllocAccManualOverride.CalcSums(Amount);
        AllocAccManualOverride.TestField(Amount, 100);
        PurchaseHeader."Doc. Amount Incl. VAT" := 238;
        PurchaseHeader."Doc. Amount VAT" := 38;
        PurchaseHeader.Modify(true);

        // [WHEN] Whole-document posting generates the automatic source followed by the manually redistributed source.
        PurchInvHeader.Get(LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, true));

        // [THEN] The manual source posts 20, 30 and 50 net, with VAT converted exactly once.
        PurchInvLine.SetRange("Document No.", PurchInvHeader."No.");
        PurchInvLine.SetRange(Type, PurchInvLine.Type::"G/L Account");
        PurchInvLine.SetRange("No.", SourceAccountNo[2]);
        Assert.RecordCount(PurchInvLine, ArrayLen(ManualAmounts));
        PurchInvLine.FindSet();
        for i := 1 to ArrayLen(ManualAmounts) do begin
            PurchInvLine.TestField(Amount, ManualAmounts[i]);
            PurchInvLine.TestField("Line Amount", ManualAmounts[i] * 1.19);
            PurchInvLine.TestField("Amount Including VAT", ManualAmounts[i] * 1.19);
            PurchInvLine.Next();
        end;
        PurchInvLine.CalcSums(Amount, "Amount Including VAT");
        PurchInvLine.TestField(Amount, 100);
        PurchInvLine.TestField("Amount Including VAT", 119);

        // [THEN] The automatic source remains 100 net / 119 gross and the invoice totals 200 net / 238 gross / 38 VAT.
        PurchInvLine.SetRange("No.", SourceAccountNo[1]);
        Assert.RecordCount(PurchInvLine, 3);
        PurchInvLine.CalcSums(Amount, "Amount Including VAT");
        PurchInvLine.TestField(Amount, 100);
        PurchInvLine.TestField("Amount Including VAT", 119);
        PurchInvHeader.CalcFields(Amount, "Amount Including VAT");
        PurchInvHeader.TestField(Amount, 200);
        PurchInvHeader.TestField("Amount Including VAT", 238);
        VATEntry.SetRange("Document Type", VATEntry."Document Type"::Invoice);
        VATEntry.SetRange("Document No.", PurchInvHeader."No.");
        VATEntry.SetRange("Posting Date", PurchInvHeader."Posting Date");
        Assert.RecordIsNotEmpty(VATEntry);
        VATEntry.CalcSums(Base, Amount);
        VATEntry.TestField(Base, 200);
        VATEntry.TestField(Amount, 38);
    end;

    [Test]
    [HandlerFunctions('MessageHandler')]
    procedure FullVATInheritedAllocationRoundsUnitCostInLCY()
    begin
        VerifyFullVATAllocationUnitCostPrecision(false, false);
    end;

    [Test]
    [HandlerFunctions('MessageHandler')]
    procedure FullVATInheritedAllocationRoundsUnitCostInCurrency()
    begin
        VerifyFullVATAllocationUnitCostPrecision(false, true);
    end;

    [Test]
    [HandlerFunctions('MessageHandler')]
    procedure FullVATExplicitAllocationRoundsUnitCostInLCY()
    begin
        VerifyFullVATAllocationUnitCostPrecision(true, false);
    end;

    [Test]
    [HandlerFunctions('MessageHandler')]
    procedure FullVATExplicitAllocationRoundsUnitCostInCurrency()
    begin
        VerifyFullVATAllocationUnitCostPrecision(true, true);
    end;

    local procedure VerifyFullVATAllocationUnitCostPrecision(ExplicitDestinations: Boolean; UseCurrency: Boolean)
    var
        AllocationAccount: Record "Allocation Account";
        GeneralLedgerSetup: Record "General Ledger Setup";
        Currency: Record Currency;
        VATPostingSetup: Record "VAT Posting Setup";
        GeneralPostingSetup: Record "General Posting Setup";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        GLAccountNo: Code[20];
        UnitAmountRoundingPrecision: Decimal;
        ExpectedLineCount: Integer;
    begin
        // [SCENARIO 660491] Full VAT shares use currency unit-amount precision rather than amount precision or an unrounded quotient.
        Initialize();

        // [GIVEN] Unit-amount precision is 0.00001 in the document currency, distinct from amount precision.
        UnitAmountRoundingPrecision := 0.00001;
        GeneralLedgerSetup.Get();
        if UseCurrency then begin
            GeneralLedgerSetup.Validate("Unit-Amount Rounding Precision", 0.01);
            Currency.Get(LibraryERM.CreateCurrencyWithGLAccountSetup());
            Currency.Validate("Amount Rounding Precision", 0.01);
            Currency.Validate("Unit-Amount Rounding Precision", UnitAmountRoundingPrecision);
            Currency.Modify(true);
            LibraryERM.CreateExchangeRate(Currency.Code, WorkDate(), 1, 1);
        end else
            GeneralLedgerSetup.Validate("Unit-Amount Rounding Precision", UnitAmountRoundingPrecision);
        GeneralLedgerSetup.Modify(true);
        LibraryERM.CreateVATPostingSetupWithAccounts(VATPostingSetup, VATPostingSetup."VAT Calculation Type"::"Full VAT", 100);
        GLAccountNo := LibraryERM.CreateGLAccountWithVATPostingSetup(VATPostingSetup, "General Posting Type"::Purchase);
        VATPostingSetup.Validate("Purchase VAT Account", GLAccountNo);
        VATPostingSetup.Modify(true);
        LibraryERM.FindGeneralPostingSetup(GeneralPostingSetup);
        ExpectedLineCount := 3;
        if ExplicitDestinations then begin
            CreateFixedAllocationAccountWithTwoDistributions(AllocationAccount, GLAccountNo, 25, GLAccountNo, 75);
            ExpectedLineCount := 2;
        end else
            CreateFixedAllocationAccountWithInheritFromParentShares(AllocationAccount, 25, 25, 50);
        LibraryPurchase.CreatePurchHeader(
            PurchaseHeader, PurchaseHeader."Document Type"::Invoice,
            LibraryPurchase.CreateVendorWithBusPostingGroups(GeneralPostingSetup."Gen. Bus. Posting Group", VATPostingSetup."VAT Bus. Posting Group"));
        PurchaseHeader.Validate("Currency Code", Currency.Code);
        PurchaseHeader.Validate("Prices Including VAT", true);
        PurchaseHeader.Modify(true);

        // [GIVEN] A Full VAT source of 100 with quantity 3 includes an allocation share of 25.
        LibraryPurchase.CreatePurchaseLine(PurchaseLine, PurchaseHeader, PurchaseLine.Type::"G/L Account", GLAccountNo, 3);
        PurchaseLine.Validate("Direct Unit Cost", Round(100 / 3, UnitAmountRoundingPrecision));
        PurchaseLine.Validate("Selected Alloc. Account No.", AllocationAccount."No.");
        PurchaseLine.Modify(true);
        PurchaseLine.TestField("Line Amount", 100);

        // [WHEN] Purchase lines are generated from the allocation.
        CreateLinesFromAllocationAccountLine(PurchaseLine);
        PurchaseLine.Delete();

        // [THEN] Every generated unit cost is rounded to 0.00001 and the 25 share stores 8.33333 exactly.
        PurchaseLine.SetRange("Document Type", PurchaseHeader."Document Type");
        PurchaseLine.SetRange("Document No.", PurchaseHeader."No.");
        PurchaseLine.SetRange(Type, PurchaseLine.Type::"G/L Account");
        Assert.RecordCount(PurchaseLine, ExpectedLineCount);
        PurchaseLine.FindSet();
        repeat
            PurchaseLine.TestField(Quantity, 3);
            PurchaseLine.TestField("Direct Unit Cost", Round(PurchaseLine."Line Amount" / PurchaseLine.Quantity, UnitAmountRoundingPrecision));
            PurchaseLine.TestField(Amount, 0);
            PurchaseLine.TestField("Amount Including VAT", PurchaseLine."Line Amount");
        until PurchaseLine.Next() = 0;
        PurchaseLine.CalcSums("Line Amount", "Amount Including VAT");
        PurchaseLine.TestField("Line Amount", 100);
        PurchaseLine.TestField("Amount Including VAT", 100);
        PurchaseLine.SetRange("Line Amount", 25);
        PurchaseLine.FindFirst();
        PurchaseLine.TestField("Direct Unit Cost", 8.33333);
    end;

    [Test]
    procedure FullVATAllocationWithoutPricesInclVATGeneratesAndPostsLines()
    begin
        VerifyFullVATAllocationGeneratesAndPostsLines(false, false);
    end;

    [Test]
    procedure FullVATAllocationWithPricesInclVATGeneratesAndPostsLines()
    begin
        VerifyFullVATAllocationGeneratesAndPostsLines(true, false);
    end;

    [Test]
    procedure ManualFullVATAllocationWithoutPricesInclVATGeneratesAndPostsLines()
    begin
        VerifyFullVATAllocationGeneratesAndPostsLines(false, true);
    end;

    [Test]
    procedure ManualFullVATAllocationWithPricesInclVATGeneratesAndPostsLines()
    begin
        VerifyFullVATAllocationGeneratesAndPostsLines(true, true);
    end;

    local procedure VerifyFullVATAllocationGeneratesAndPostsLines(PricesIncludingVAT: Boolean; SaveManualAllocation: Boolean)
    var
        AllocationAccount: Record "Allocation Account";
        TempAllocationLine: Record "Allocation Line";
        VATPostingSetup: Record "VAT Posting Setup";
        GeneralPostingSetup: Record "General Posting Setup";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        PurchInvHeader: Record "Purch. Inv. Header";
        PurchInvLine: Record "Purch. Inv. Line";
        VATEntry: Record "VAT Entry";
        PurchaseAllocAccMgt: Codeunit "Purchase Alloc. Acc. Mgt.";
        GLAccountNo: Code[20];
        PostingDate: Date;
        AmountToAllocate: Decimal;
        ExpectedVATAmount: Decimal;
    begin
        // [SCENARIO 660491] Full VAT allocations retain the VAT-only amount with either setting for VAT-inclusive prices.
        Initialize();

        // [GIVEN] A Full VAT purchase account and three Inherit from Parent distributions.
        LibraryERM.CreateVATPostingSetupWithAccounts(VATPostingSetup, VATPostingSetup."VAT Calculation Type"::"Full VAT", 100);
        GLAccountNo := LibraryERM.CreateGLAccountWithVATPostingSetup(VATPostingSetup, "General Posting Type"::Purchase);
        VATPostingSetup.Validate("Purchase VAT Account", GLAccountNo);
        VATPostingSetup.Modify(true);
        LibraryERM.FindGeneralPostingSetup(GeneralPostingSetup);
        CreateFixedAllocationAccountWithInheritFromParentShares(AllocationAccount, 25, 25, 50);

        // [GIVEN] The source line has Line Amount 100 and Amount zero with the selected Prices Including VAT setting.
        LibraryPurchase.CreatePurchHeader(
            PurchaseHeader, PurchaseHeader."Document Type"::Invoice,
            LibraryPurchase.CreateVendorWithBusPostingGroups(GeneralPostingSetup."Gen. Bus. Posting Group", VATPostingSetup."VAT Bus. Posting Group"));
        PurchaseHeader.Validate("Vendor Invoice No.", LibraryUtility.GenerateGUID());
        PurchaseHeader.Validate("Prices Including VAT", PricesIncludingVAT);
        PurchaseHeader.Modify(true);
        ExpectedVATAmount := 100;
        LibraryPurchase.CreatePurchaseLine(PurchaseLine, PurchaseHeader, PurchaseLine.Type::"G/L Account", GLAccountNo, 1);
        PurchaseLine.Validate("Direct Unit Cost", ExpectedVATAmount);
        PurchaseLine.Validate("Selected Alloc. Account No.", AllocationAccount."No.");
        PurchaseLine.Modify(true);
        PurchaseLine.TestField("VAT Calculation Type", PurchaseLine."VAT Calculation Type"::"Full VAT");
        PurchaseLine.TestField("Line Amount", ExpectedVATAmount);
        PurchaseLine.TestField(Amount, 0);
        PurchaseLine.TestField("Amount Including VAT", ExpectedVATAmount);

        // [WHEN] Allocation distributions are generated.
        PurchaseAllocAccMgt.GetOrGenerateAllocationLines(TempAllocationLine, PurchaseLine.SystemId, AmountToAllocate, PostingDate);

        // [THEN] The allocation basis and three distributions retain the full VAT amount.
        Assert.AreEqual(ExpectedVATAmount, AmountToAllocate, 'Full VAT allocation basis must retain the VAT amount');
        Assert.RecordCount(TempAllocationLine, 3);
        TempAllocationLine.CalcSums(Amount);
        TempAllocationLine.TestField(Amount, ExpectedVATAmount);

        // [GIVEN] When using manual overrides, inherited shares are redistributed and saved before generation.
        if SaveManualAllocation then begin
            TempAllocationLine.FindFirst();
            TempAllocationLine.Amount := 20;
            TempAllocationLine.Modify();
            TempAllocationLine.Next();
            TempAllocationLine.Amount := 30;
            TempAllocationLine.Modify();
            TempAllocationLine.SaveChangesToAllocationLines(TempAllocationLine, PurchaseLine.SystemId, Database::"Purchase Line", AmountToAllocate);
            PurchaseLine.CalcFields("Alloc. Acc. Modified by User");
            PurchaseLine.TestField("Alloc. Acc. Modified by User", true);
        end;

        // [WHEN] Purchase lines are generated from the allocation.
        CreateLinesFromAllocationAccountLine(PurchaseLine);
        PurchaseLine.Delete();

        // [THEN] Three Full VAT lines retain a total Line Amount of 100 and Amount of zero.
        PurchaseLine.SetRange("Document Type", PurchaseHeader."Document Type");
        PurchaseLine.SetRange("Document No.", PurchaseHeader."No.");
        PurchaseLine.SetRange(Type, PurchaseLine.Type::"G/L Account");
        PurchaseLine.SetRange("No.", GLAccountNo);
        Assert.RecordCount(PurchaseLine, 3);
        PurchaseLine.FindSet();
        repeat
            PurchaseLine.TestField("VAT Calculation Type", PurchaseLine."VAT Calculation Type"::"Full VAT");
            PurchaseLine.TestField(Amount, 0);
            PurchaseLine.TestField("VAT Base Amount", 0);
            PurchaseLine.TestField("Amount Including VAT", PurchaseLine."Line Amount");
        until PurchaseLine.Next() = 0;
        PurchaseLine.CalcSums("Line Amount", Amount, "Amount Including VAT");
        PurchaseLine.TestField("Line Amount", ExpectedVATAmount);
        PurchaseLine.TestField(Amount, 0);
        PurchaseLine.TestField("Amount Including VAT", ExpectedVATAmount);
        PurchaseHeader."Doc. Amount Incl. VAT" := ExpectedVATAmount;
        PurchaseHeader."Doc. Amount VAT" := ExpectedVATAmount;
        PurchaseHeader.Modify(true);

        // [WHEN] The invoice is posted.
        PurchInvHeader.Get(LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, true));

        // [THEN] The posted invoice and VAT entries retain the full VAT amount with a zero base.
        PurchInvHeader.CalcFields(Amount, "Amount Including VAT");
        PurchInvHeader.TestField(Amount, 0);
        PurchInvHeader.TestField("Amount Including VAT", ExpectedVATAmount);
        PurchInvLine.SetRange("Document No.", PurchInvHeader."No.");
        PurchInvLine.SetRange(Type, PurchInvLine.Type::"G/L Account");
        PurchInvLine.SetRange("No.", GLAccountNo);
        Assert.RecordCount(PurchInvLine, 3);
        VATEntry.SetRange("Document Type", VATEntry."Document Type"::Invoice);
        VATEntry.SetRange("Document No.", PurchInvHeader."No.");
        VATEntry.SetRange("Posting Date", PurchInvHeader."Posting Date");
        Assert.RecordIsNotEmpty(VATEntry);
        VATEntry.CalcSums(Base, Amount);
        VATEntry.TestField(Base, 0);
        VATEntry.TestField(Amount, ExpectedVATAmount);
    end;

    [Test]
    procedure GenerateLinesFromInheritFromParentAllocationRecalculatesVATWithPricesInclVAT()
    var
        AllocationAccount: Record "Allocation Account";
        AllocAccountDistribution: Record "Alloc. Account Distribution";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        GLAccountNo: Code[20];
        ExpectedLineAmount: array[3] of Decimal;
        ExpectedAmount: array[3] of Decimal;
        ExpectedTotalAmount: Decimal;
        ExpectedTotalAmountInclVAT: Decimal;
        i: Integer;
    begin
        // [SCENARIO 655888] Generate lines from allocation account line with Inherit from Parent recalculates VAT when Prices Including VAT is enabled
        Initialize();

        // [GIVEN] G/L Account "G" with a random VAT percentage
        // [GIVEN] Fixed allocation account "AA" with Split Amount and three Inherit from Parent lines with random shares totaling 100%
        // [GIVEN] Purchase invoice with Prices Including VAT, line for "G" with a random amount and Selected Alloc. Account No. = "AA"
        CreatePurchInvoicePricesInclVATWithInheritFromParentAllocation(PurchaseHeader, PurchaseLine, AllocationAccount, GLAccountNo);
        ExpectedTotalAmount := PurchaseLine.Amount;
        ExpectedTotalAmountInclVAT := PurchaseLine."Amount Including VAT";
        AllocAccountDistribution.SetRange("Allocation Account No.", AllocationAccount."No.");
        AllocAccountDistribution.FindSet();
        repeat
            i += 1;
            ExpectedLineAmount[i] := Round(ExpectedTotalAmountInclVAT * AllocAccountDistribution.Share / 100);
            ExpectedAmount[i] := Round(ExpectedTotalAmount * AllocAccountDistribution.Share / 100);
        until AllocAccountDistribution.Next() = 0;

        // [WHEN] Generate lines from allocation account line
        CreateLinesFromAllocationAccountLine(PurchaseLine);
        PurchaseLine.Delete();

        // [THEN] Three lines are created with VAT-inclusive and VAT-exclusive amounts matching their allocation shares
        i := 0;
        PurchaseLine.SetRange("Document Type", PurchaseHeader."Document Type");
        PurchaseLine.SetRange("Document No.", PurchaseHeader."No.");
        PurchaseLine.SetRange(Type, PurchaseLine.Type::"G/L Account");
        PurchaseLine.SetRange("No.", GLAccountNo);
        Assert.RecordCount(PurchaseLine, 3);
        PurchaseLine.FindSet();
        repeat
            i += 1;
            Assert.AreEqual(ExpectedLineAmount[i], PurchaseLine."Line Amount", PurchaseLine.FieldCaption("Line Amount"));
            Assert.AreEqual(ExpectedAmount[i], PurchaseLine.Amount, PurchaseLine.FieldCaption(Amount));
            Assert.AreEqual(ExpectedLineAmount[i], PurchaseLine."Amount Including VAT", PurchaseLine.FieldCaption("Amount Including VAT"));
        until PurchaseLine.Next() = 0;

        // [THEN] Document totals match the original VAT-exclusive and VAT-inclusive amounts
        PurchaseHeader.CalcFields(Amount, "Amount Including VAT");
        Assert.AreEqual(ExpectedTotalAmount, PurchaseHeader.Amount, PurchaseHeader.FieldCaption(Amount));
        Assert.AreEqual(ExpectedTotalAmountInclVAT, PurchaseHeader."Amount Including VAT", PurchaseHeader.FieldCaption("Amount Including VAT"));
    end;

    [Test]
    procedure GenerateLinesFromInheritFromParentAllocationKeepsVATRoundingWithPricesInclVAT()
    var
        AllocationAccount: Record "Allocation Account";
        VATPostingSetup: Record "VAT Posting Setup";
        GeneralPostingSetup: Record "General Posting Setup";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        GLAccountNo: Code[20];
        CumulativeLineAmount: Decimal;
        CumulativeAmount: Decimal;
        ExpectedAmount: Decimal;
    begin
        // [SCENARIO 655888] Generate lines from allocation account line excludes the source line from VAT rounding when Prices Including VAT is enabled
        Initialize();

        // [GIVEN] G/L Account "G" with 19% Normal VAT
        LibraryERM.CreateVATPostingSetupWithAccounts(VATPostingSetup, VATPostingSetup."VAT Calculation Type"::"Normal VAT", 19);
        GLAccountNo := LibraryERM.CreateGLAccountWithVATPostingSetup(VATPostingSetup, "General Posting Type"::Purchase);
        LibraryERM.FindGeneralPostingSetup(GeneralPostingSetup);

        // [GIVEN] Fixed allocation account "AA" with Split Amount and three Inherit from Parent lines with shares 33.3, 33.3 and 33.4
        CreateFixedAllocationAccountWithInheritFromParentShares(AllocationAccount, 33.3, 33.3, 33.4);

        // [GIVEN] Purchase invoice with Prices Including VAT and line for "G" with amount 100.00 including VAT and Selected Alloc. Account No. = "AA"
        LibraryPurchase.CreatePurchHeader(
            PurchaseHeader, PurchaseHeader."Document Type"::Invoice,
            LibraryPurchase.CreateVendorWithBusPostingGroups(GeneralPostingSetup."Gen. Bus. Posting Group", VATPostingSetup."VAT Bus. Posting Group"));
        PurchaseHeader.Validate("Prices Including VAT", true);
        PurchaseHeader.Modify(true);
        LibraryPurchase.CreatePurchaseLine(PurchaseLine, PurchaseHeader, PurchaseLine.Type::"G/L Account", GLAccountNo, 1);
        PurchaseLine.Validate("Direct Unit Cost", 100);
        PurchaseLine.Validate("Selected Alloc. Account No.", AllocationAccount."No.");
        PurchaseLine.Modify(true);

        // [WHEN] Generate lines from allocation account line and delete the source line
        CreateLinesFromAllocationAccountLine(PurchaseLine);
        PurchaseLine.Delete();

        // [THEN] Generated lines carry the VAT rounding of the generated lines only, not of the deleted source line
        PurchaseLine.SetRange("Document Type", PurchaseHeader."Document Type");
        PurchaseLine.SetRange("Document No.", PurchaseHeader."No.");
        PurchaseLine.SetRange(Type, PurchaseLine.Type::"G/L Account");
        PurchaseLine.SetRange("No.", GLAccountNo);
        Assert.RecordCount(PurchaseLine, 3);
        CumulativeLineAmount := 0;
        CumulativeAmount := 0;
        PurchaseLine.FindSet();
        repeat
            CumulativeLineAmount += PurchaseLine."Line Amount";
            ExpectedAmount := Round(CumulativeLineAmount / 1.19) - CumulativeAmount;
            CumulativeAmount += ExpectedAmount;
            Assert.AreEqual(ExpectedAmount, PurchaseLine.Amount, PurchaseLine.FieldCaption(Amount));
            Assert.AreEqual(ExpectedAmount, PurchaseLine."VAT Base Amount", PurchaseLine.FieldCaption("VAT Base Amount"));
            Assert.AreEqual(PurchaseLine."Line Amount", PurchaseLine."Amount Including VAT", PurchaseLine.FieldCaption("Amount Including VAT"));
        until PurchaseLine.Next() = 0;

        // [THEN] Document total excluding VAT is 84.03 and total including VAT is 100.00
        PurchaseHeader.CalcFields(Amount, "Amount Including VAT");
        Assert.AreEqual(84.03, PurchaseHeader.Amount, PurchaseHeader.FieldCaption(Amount));
        Assert.AreEqual(100, PurchaseHeader."Amount Including VAT", PurchaseHeader.FieldCaption("Amount Including VAT"));
    end;

    [Test]
    procedure GenerateSingleAllocationKeepsOtherSelectedAllocationInVATTotals()
    begin
        VerifyGenerateSingleAllocationKeepsOtherAllocationInVATTotals(false);
    end;

    [Test]
    procedure GenerateSingleAllocationKeepsOtherAllocationAccountInVATTotals()
    begin
        VerifyGenerateSingleAllocationKeepsOtherAllocationInVATTotals(true);
    end;

    local procedure VerifyGenerateSingleAllocationKeepsOtherAllocationInVATTotals(UseAllocationAccountType: Boolean)
    var
        AllocationAccount: Record "Allocation Account";
        OtherAllocationAccount: Record "Allocation Account";
        AllocAccountDistribution: Record "Alloc. Account Distribution";
        VATPostingSetup: Record "VAT Posting Setup";
        GeneralPostingSetup: Record "General Posting Setup";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        OtherAllocationPurchaseLine: Record "Purchase Line";
        OrdinaryPurchaseLine: Record "Purchase Line";
        GLAccountNo: Code[20];
        SourceSystemId: Guid;
        OtherAllocationAmount: Decimal;
        OrdinaryAmount: Decimal;
        ExpectedDocumentAmount: Decimal;
        i: Integer;
    begin
        // [SCENARIO 655888] Generating only the last allocation line retains other allocation and ordinary lines in VAT totals.
        Initialize();

        // [GIVEN] 19% Normal VAT and Inherit from Parent allocation shares 33.3, 33.3 and 33.4
        LibraryERM.CreateVATPostingSetupWithAccounts(VATPostingSetup, VATPostingSetup."VAT Calculation Type"::"Normal VAT", 19);
        GLAccountNo := LibraryERM.CreateGLAccountWithVATPostingSetup(VATPostingSetup, "General Posting Type"::Purchase);
        LibraryERM.FindGeneralPostingSetup(GeneralPostingSetup);
        CreateFixedAllocationAccountWithInheritFromParentShares(AllocationAccount, 33.3, 33.3, 33.4);
        if UseAllocationAccountType then begin
            CreateFixedAllocationAccountWithInheritFromParentShares(OtherAllocationAccount, 33.3, 33.3, 33.4);
            AllocAccountDistribution.SetRange("Allocation Account No.", OtherAllocationAccount."No.");
            AllocAccountDistribution.ModifyAll("Destination Account Type", AllocAccountDistribution."Destination Account Type"::"G/L Account");
            AllocAccountDistribution.ModifyAll("Destination Account Number", GLAccountNo);
        end;

        // [GIVEN] VAT-inclusive allocation/ordinary/allocation lines of 100, 100 and 119 gross
        LibraryPurchase.CreatePurchHeader(
            PurchaseHeader, PurchaseHeader."Document Type"::Invoice,
            LibraryPurchase.CreateVendorWithBusPostingGroups(GeneralPostingSetup."Gen. Bus. Posting Group", VATPostingSetup."VAT Bus. Posting Group"));
        PurchaseHeader.Validate("Prices Including VAT", true);
        PurchaseHeader.Modify(true);
        for i := 1 to 3 do begin
            if (i = 1) and UseAllocationAccountType then
                LibraryPurchase.CreatePurchaseLine(PurchaseLine, PurchaseHeader, PurchaseLine.Type::"Allocation Account", OtherAllocationAccount."No.", 1)
            else
                LibraryPurchase.CreatePurchaseLine(PurchaseLine, PurchaseHeader, PurchaseLine.Type::"G/L Account", GLAccountNo, 1);
            if PurchaseLine.Type = PurchaseLine.Type::"Allocation Account" then
                PurchaseLine."VAT Bus. Posting Group" := PurchaseHeader."VAT Bus. Posting Group";
            PurchaseLine.Validate("VAT Prod. Posting Group", VATPostingSetup."VAT Prod. Posting Group");
            if i = 3 then
                PurchaseLine.Validate("Direct Unit Cost", 119)
            else
                PurchaseLine.Validate("Direct Unit Cost", 100);
            if (i <> 2) and (PurchaseLine.Type = PurchaseLine.Type::"G/L Account") then
                PurchaseLine.Validate("Selected Alloc. Account No.", AllocationAccount."No.");
            PurchaseLine.Modify(true);
            case i of
                1:
                    OtherAllocationPurchaseLine := PurchaseLine;
                2:
                    OrdinaryPurchaseLine := PurchaseLine;
            end;
        end;
        SourceSystemId := PurchaseLine.SystemId;
        OtherAllocationAmount := OtherAllocationPurchaseLine.Amount;
        OrdinaryAmount := OrdinaryPurchaseLine.Amount;
        ExpectedDocumentAmount := OtherAllocationAmount + OrdinaryAmount + 100;
        PurchaseHeader.CalcFields(Amount, "Amount Including VAT");
        Assert.AreEqual(ExpectedDocumentAmount, PurchaseHeader.Amount, PurchaseHeader.FieldCaption(Amount));
        Assert.AreEqual(319, PurchaseHeader."Amount Including VAT", PurchaseHeader.FieldCaption("Amount Including VAT"));

        // [WHEN] Only the last allocation source is generated and deleted
        CreateLinesFromAllocationAccountLine(PurchaseLine);
        PurchaseLine.Delete();

        // [THEN] The ungenerated allocation and ordinary line are unchanged
        OtherAllocationPurchaseLine.Find();
        OrdinaryPurchaseLine.Find();
        Assert.AreEqual(OtherAllocationAmount, OtherAllocationPurchaseLine.Amount, OtherAllocationPurchaseLine.FieldCaption(Amount));
        Assert.AreEqual(OrdinaryAmount, OrdinaryPurchaseLine.Amount, OrdinaryPurchaseLine.FieldCaption(Amount));
        Assert.AreEqual(100, OtherAllocationPurchaseLine."Amount Including VAT", OtherAllocationPurchaseLine.FieldCaption("Amount Including VAT"));
        Assert.AreEqual(100, OrdinaryPurchaseLine."Amount Including VAT", OrdinaryPurchaseLine.FieldCaption("Amount Including VAT"));

        // [THEN] Three generated lines total 100 net and 119 gross; document totals retain the original net amount and 319 gross
        PurchaseLine.SetRange("Document Type", PurchaseHeader."Document Type");
        PurchaseLine.SetRange("Document No.", PurchaseHeader."No.");
        Assert.RecordCount(PurchaseLine, 5);
        PurchaseLine.SetRange("Alloc. Purch. Line SystemId", SourceSystemId);
        Assert.RecordCount(PurchaseLine, 3);
        PurchaseLine.CalcSums(Amount, "VAT Base Amount", "Amount Including VAT");
        Assert.AreEqual(100, PurchaseLine.Amount, PurchaseLine.FieldCaption(Amount));
        Assert.AreEqual(100, PurchaseLine."VAT Base Amount", PurchaseLine.FieldCaption("VAT Base Amount"));
        Assert.AreEqual(119, PurchaseLine."Amount Including VAT", PurchaseLine.FieldCaption("Amount Including VAT"));
        PurchaseHeader.CalcFields(Amount, "Amount Including VAT");
        Assert.AreEqual(ExpectedDocumentAmount, PurchaseHeader.Amount, PurchaseHeader.FieldCaption(Amount));
        Assert.AreEqual(319, PurchaseHeader."Amount Including VAT", PurchaseHeader.FieldCaption("Amount Including VAT"));
    end;

    [Test]
    procedure PostInvoiceAfterGenerateLinesFromInheritFromParentAllocationWithPricesInclVAT()
    var
        AllocationAccount: Record "Allocation Account";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        PurchInvHeader: Record "Purch. Inv. Header";
        VATEntry: Record "VAT Entry";
        GLAccountNo: Code[20];
        ExpectedAmount: Decimal;
        ExpectedAmountInclVAT: Decimal;
    begin
        // [SCENARIO 655888] Posting a purchase invoice after generating lines from an Inherit from Parent allocation with Prices Including VAT posts correct VAT
        Initialize();

        // [GIVEN] Purchase invoice with Prices Including VAT, a random VAT percentage and amount, and random Inherit from Parent allocation shares
        CreatePurchInvoicePricesInclVATWithInheritFromParentAllocation(PurchaseHeader, PurchaseLine, AllocationAccount, GLAccountNo);
        ExpectedAmount := PurchaseLine.Amount;
        ExpectedAmountInclVAT := PurchaseLine."Amount Including VAT";

        // [GIVEN] Lines generated from allocation account line
        CreateLinesFromAllocationAccountLine(PurchaseLine);
        PurchaseLine.Delete();
        PurchaseHeader.CalcFields(Amount, "Amount Including VAT");
        PurchaseHeader."Doc. Amount Incl. VAT" := PurchaseHeader."Amount Including VAT";
        PurchaseHeader."Doc. Amount VAT" := PurchaseHeader."Amount Including VAT" - PurchaseHeader.Amount;
        PurchaseHeader.Modify(true);

        // [WHEN] Post the purchase invoice
        PurchInvHeader.Get(LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, true));

        // [THEN] Posted invoice amounts match the original VAT-exclusive and VAT-inclusive amounts
        PurchInvHeader.CalcFields(Amount, "Amount Including VAT");
        Assert.AreEqual(ExpectedAmount, PurchInvHeader.Amount, PurchInvHeader.FieldCaption(Amount));
        Assert.AreEqual(ExpectedAmountInclVAT, PurchInvHeader."Amount Including VAT", PurchInvHeader.FieldCaption("Amount Including VAT"));

        // [THEN] VAT entries match the original VAT base and VAT amount
        VATEntry.SetRange("Document Type", VATEntry."Document Type"::Invoice);
        VATEntry.SetRange("Document No.", PurchInvHeader."No.");
        VATEntry.SetRange("Posting Date", PurchInvHeader."Posting Date");
        VATEntry.CalcSums(Base, Amount);
        Assert.AreEqual(ExpectedAmount, VATEntry.Base, VATEntry.FieldCaption(Base));
        Assert.AreEqual(ExpectedAmountInclVAT - ExpectedAmount, VATEntry.Amount, VATEntry.FieldCaption(Amount));
    end;

    local procedure CreatePurchInvoicePricesInclVATWithInheritFromParentAllocation(var PurchaseHeader: Record "Purchase Header"; var PurchaseLine: Record "Purchase Line"; var AllocationAccount: Record "Allocation Account"; var GLAccountNo: Code[20])
    var
        GeneralPostingSetup: Record "General Posting Setup";
        VATPostingSetup: Record "VAT Posting Setup";
        FirstShare: Decimal;
        SecondShare: Decimal;
        UnitCost: Decimal;
    begin
        LibraryERM.CreateVATPostingSetupWithAccounts(VATPostingSetup, VATPostingSetup."VAT Calculation Type"::"Normal VAT", LibraryRandom.RandIntInRange(5, 25));
        GLAccountNo := LibraryERM.CreateGLAccountWithVATPostingSetup(VATPostingSetup, "General Posting Type"::Purchase);
        LibraryERM.FindGeneralPostingSetup(GeneralPostingSetup);

        FirstShare := LibraryRandom.RandDecInRange(10, 40, 1);
        SecondShare := LibraryRandom.RandDecInRange(10, 40, 1);
        CreateFixedAllocationAccountWithInheritFromParentShares(AllocationAccount, FirstShare, SecondShare, 100 - FirstShare - SecondShare);

        LibraryPurchase.CreatePurchHeader(
            PurchaseHeader, PurchaseHeader."Document Type"::Invoice,
            LibraryPurchase.CreateVendorWithBusPostingGroups(GeneralPostingSetup."Gen. Bus. Posting Group", VATPostingSetup."VAT Bus. Posting Group"));
        PurchaseHeader.Validate("Vendor Invoice No.", LibraryUtility.GenerateGUID());
        PurchaseHeader.Validate("Prices Including VAT", true);
        PurchaseHeader.Modify(true);

        LibraryPurchase.CreatePurchaseLine(PurchaseLine, PurchaseHeader, PurchaseLine.Type::"G/L Account", GLAccountNo, 1);
        // Keep each randomized split exact so VAT assertions do not depend on rounding residuals.
        UnitCost := LibraryRandom.RandIntInRange(10, 100) * 1000 * (1 + VATPostingSetup."VAT %" / 100);
        PurchaseLine.Validate("Direct Unit Cost", UnitCost);
        PurchaseLine.Validate("Selected Alloc. Account No.", AllocationAccount."No.");
        PurchaseLine.Modify(true);
    end;

    local procedure CreateFixedAllocationAccountWithInheritFromParentShares(var AllocationAccount: Record "Allocation Account"; FirstShare: Decimal; SecondShare: Decimal; ThirdShare: Decimal)
    begin
        AllocationAccount."No." := Format(LibraryRandom.RandText(5));
        AllocationAccount."Account Type" := AllocationAccount."Account Type"::Fixed;
        AllocationAccount."Document Lines Split" := AllocationAccount."Document Lines Split"::"Split Amount";
        AllocationAccount.Name := CopyStr(Any.AlphabeticText(MaxStrLen(AllocationAccount.Name)), 1, MaxStrLen(AllocationAccount.Name));
        AllocationAccount.Insert(true);

        CreateInheritFromParentDistribution(AllocationAccount."No.", 10000, FirstShare);
        CreateInheritFromParentDistribution(AllocationAccount."No.", 20000, SecondShare);
        CreateInheritFromParentDistribution(AllocationAccount."No.", 30000, ThirdShare);
    end;

    local procedure CreateInheritFromParentDistribution(AllocationAccountNo: Code[20]; LineNo: Integer; Share: Decimal)
    var
        AllocAccountDistribution: Record "Alloc. Account Distribution";
    begin
        AllocAccountDistribution."Allocation Account No." := AllocationAccountNo;
        AllocAccountDistribution."Line No." := LineNo;
        AllocAccountDistribution."Destination Account Type" := AllocAccountDistribution."Destination Account Type"::"Inherit from Parent";
        AllocAccountDistribution.Share := Share;
        AllocAccountDistribution.Insert(true);
    end;

    [Test]
    procedure GenerateAllocationLinesPreservesZeroRatedVendorVAT()
    begin
        VerifyGenerateAllocationLinesPreservesVendorVAT(0, false);
    end;

    [Test]
    procedure GenerateAllocationLinesPreservesVendorNonDeductibleVAT()
    begin
        VerifyGenerateAllocationLinesPreservesVendorVAT(20, false);
    end;

    [Test]
    procedure GenerateAllocationLinesUsesGrossAmountWithStaleSourceAmount()
    begin
        VerifyGenerateAllocationLinesPreservesVendorVAT(20, true);
    end;

    local procedure VerifyGenerateAllocationLinesPreservesVendorVAT(VendorVATPct: Decimal; StaleSourceAmount: Boolean)
    var
        AllocationAccount: Record "Allocation Account";
        GLAccount: Record "G/L Account";
        GeneralPostingSetup: Record "General Posting Setup";
        DestinationVATPostingSetup: Record "VAT Posting Setup";
        HeaderVATPostingSetup: Record "VAT Posting Setup";
        HeaderVATBusinessPostingGroup: Record "VAT Business Posting Group";
        PurchaseHeader: Record "Purchase Header";
        ManualPurchaseHeader: Record "Purchase Header";
        SourcePurchaseLine: array[3] of Record "Purchase Line";
        GeneratedPurchaseLine: Record "Purchase Line";
        ManualPurchaseLine: Record "Purchase Line";
        LibraryNonDeductibleVAT: Codeunit "Library - NonDeductible VAT";
        DestinationAccountNo: array[2] of Code[20];
        VendorNo: Code[20];
        i: Integer;
        j: Integer;
    begin
        // [SCENARIO 658146] Allocation-account lines preserve vendor VAT treatment and match ordinary manually entered G/L lines.
        Initialize();
        LibraryNonDeductibleVAT.EnableNonDeductibleVAT();

        // [GIVEN] Destination accounts default to 20% VAT, but the vendor has a separate VAT posting setup.
        LibraryNonDeductibleVAT.CreateVATPostingSetupWithNonDeductibleDetail(DestinationVATPostingSetup, 20, 50);
        LibraryERM.CreateVATBusinessPostingGroup(HeaderVATBusinessPostingGroup);
        CreateVATPostingSetupWithSalesPurchAcc(
            HeaderVATPostingSetup, HeaderVATBusinessPostingGroup.Code, DestinationVATPostingSetup."VAT Prod. Posting Group",
            HeaderVATPostingSetup."VAT Calculation Type"::"Normal VAT", VendorVATPct);
        HeaderVATPostingSetup.Validate(
            "VAT Identifier", CopyStr(LibraryERM.CreateRandomVATIdentifierAndGetCode(), 1, MaxStrLen(HeaderVATPostingSetup."VAT Identifier")));
        if VendorVATPct <> 0 then begin
            LibraryNonDeductibleVAT.SetAllowNonDeductibleVATForVATPostingSetup(HeaderVATPostingSetup);
            HeaderVATPostingSetup.Validate("Non-Deductible VAT %", 50);
        end;
        HeaderVATPostingSetup.Modify(true);
        for i := 1 to ArrayLen(DestinationAccountNo) do
            DestinationAccountNo[i] := LibraryERM.CreateGLAccountWithVATPostingSetup(DestinationVATPostingSetup, "General Posting Type"::Purchase);
        CreateFixedAllocationAccountWithTwoDistributions(AllocationAccount, DestinationAccountNo[1], 75, DestinationAccountNo[2], 25);

        GLAccount.Get(DestinationAccountNo[1]);
        GeneralPostingSetup.Get(GLAccount."Gen. Bus. Posting Group", GLAccount."Gen. Prod. Posting Group");
        VendorNo := LibraryPurchase.CreateVendorWithBusPostingGroups(
            GeneralPostingSetup."Gen. Bus. Posting Group", HeaderVATBusinessPostingGroup.Code);
        LibraryPurchase.CreatePurchHeader(PurchaseHeader, PurchaseHeader."Document Type"::Invoice, VendorNo);
        PurchaseHeader.Validate("Prices Including VAT", true);
        PurchaseHeader.Modify(true);
        LibraryPurchase.CreatePurchHeader(ManualPurchaseHeader, ManualPurchaseHeader."Document Type"::Invoice, VendorNo);
        ManualPurchaseHeader.Validate("Prices Including VAT", true);
        ManualPurchaseHeader.Modify(true);

        // [GIVEN] Three allocation-account source lines with blank VAT posting groups and a gross amount of 100 each.
        for i := 1 to ArrayLen(SourcePurchaseLine) do begin
            LibraryPurchase.CreatePurchaseLine(SourcePurchaseLine[i], PurchaseHeader, SourcePurchaseLine[i].Type::"Allocation Account", AllocationAccount."No.", 1);
            SourcePurchaseLine[i]."VAT Bus. Posting Group" := '';
            SourcePurchaseLine[i]."VAT Prod. Posting Group" := '';
            SourcePurchaseLine[i].Validate("Direct Unit Cost", 100);
            if StaleSourceAmount then
                SourcePurchaseLine[i].Amount := 95;
            SourcePurchaseLine[i].Modify(true);
        end;

        for i := 1 to ArrayLen(SourcePurchaseLine) do begin
            // [WHEN] The action replaces each allocation source line, and equivalent G/L lines are entered without overriding VAT groups.
            CreateLinesFromAllocationAccountLine(SourcePurchaseLine[i]);
            SourcePurchaseLine[i].Delete();
            for j := 1 to ArrayLen(DestinationAccountNo) do begin
                LibraryPurchase.CreatePurchaseLine(ManualPurchaseLine, ManualPurchaseHeader, ManualPurchaseLine.Type::"G/L Account", DestinationAccountNo[j], 1);
                if j = 1 then
                    ManualPurchaseLine.Validate("Direct Unit Cost", 75)
                else
                    ManualPurchaseLine.Validate("Direct Unit Cost", 25);
                ManualPurchaseLine.Modify(true);
            end;

            // [THEN] All generated lines preserve the vendor's VAT business group and match manual VAT and non-deductible amounts.
            GeneratedPurchaseLine.SetRange("Document Type", PurchaseHeader."Document Type");
            GeneratedPurchaseLine.SetRange("Document No.", PurchaseHeader."No.");
            GeneratedPurchaseLine.SetRange(Type, GeneratedPurchaseLine.Type::"G/L Account");
            ManualPurchaseLine.SetRange("Document Type", ManualPurchaseHeader."Document Type");
            ManualPurchaseLine.SetRange("Document No.", ManualPurchaseHeader."No.");
            Assert.AreEqual(i * 2, GeneratedPurchaseLine.Count(), 'Generated purchase line count');
            GeneratedPurchaseLine.FindSet();
            ManualPurchaseLine.FindSet();
            repeat
                GeneratedPurchaseLine.TestField("No.", ManualPurchaseLine."No.");
                GeneratedPurchaseLine.TestField("VAT Bus. Posting Group", HeaderVATBusinessPostingGroup.Code);
                GeneratedPurchaseLine.TestField("VAT Prod. Posting Group", DestinationVATPostingSetup."VAT Prod. Posting Group");
                GeneratedPurchaseLine.TestField("VAT %", VendorVATPct);
                GeneratedPurchaseLine.TestField("Non-Deductible VAT %", HeaderVATPostingSetup."Non-Deductible VAT %");
                Assert.AreEqual(ManualPurchaseLine."Line Amount", GeneratedPurchaseLine."Line Amount", GeneratedPurchaseLine.FieldCaption("Line Amount"));
                Assert.AreEqual(ManualPurchaseLine.Amount, GeneratedPurchaseLine.Amount, GeneratedPurchaseLine.FieldCaption(Amount));
                Assert.AreEqual(ManualPurchaseLine."Amount Including VAT", GeneratedPurchaseLine."Amount Including VAT", GeneratedPurchaseLine.FieldCaption("Amount Including VAT"));
                Assert.AreEqual(ManualPurchaseLine."VAT Base Amount", GeneratedPurchaseLine."VAT Base Amount", GeneratedPurchaseLine.FieldCaption("VAT Base Amount"));
                Assert.AreEqual(ManualPurchaseLine."Non-Deductible VAT Base", GeneratedPurchaseLine."Non-Deductible VAT Base", GeneratedPurchaseLine.FieldCaption("Non-Deductible VAT Base"));
                Assert.AreEqual(ManualPurchaseLine."Non-Deductible VAT Amount", GeneratedPurchaseLine."Non-Deductible VAT Amount", GeneratedPurchaseLine.FieldCaption("Non-Deductible VAT Amount"));
                ManualPurchaseLine.Next();
            until GeneratedPurchaseLine.Next() = 0;
            ManualPurchaseLine.Reset();
        end;
    end;

    local procedure Initialize()
    var
        AllocationAccount: Record "Allocation Account";
        AllocAccManualOverride: Record "Alloc. Acc. Manual Override";
    begin
        LibraryTestInitialize.OnTestInitialize(CODEUNIT::"Alloc. Acc. Purch. E2E Tests");

        AllocationAccount.DeleteAll();
        AllocAccManualOverride.DeleteAll();

        if Initialized then
            exit;

        BindSubscription(TestProxyNotifMgtExt);
        Initialized := true;
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerTrue')]
    procedure TestAllocateToDifferentAccountsVariableGLAllocation()
    var
        FirstDestinationGLAccount: Record "G/L Account";
        SecondDestinationGLAccount: Record "G/L Account";
        ThirdDestinationGLAccount: Record "G/L Account";
        FirstBreakdownGLAccount: Record "G/L Account";
        SecondBreakdownGLAccount: Record "G/L Account";
        ThirdBreakdownGLAccount: Record "G/L Account";
        BalancingGLAccount: Record "G/L Account";
        AllocationAccount: Record "Allocation Account";
        PurchaseHeader: Record "Purchase Header";
        PurchaseInvoiceHeader: Record "Purch. Inv. Header";
        PurchaseInvoiceLine: Record "Purch. Inv. Line";
        AllocationAccountPage: TestPage "Allocation Account";
        PurchaseInvoice: TestPage "Purchase Invoice";
        PostedAmount: Decimal;
    begin
        Initialize();

        // [GIVEN] Three GL accounts with dimensions and balances, one Balancing G/L Account and three Destination G/L Accounts
        CreateBreakdownAccountsWithBalances(FirstBreakdownGLAccount, SecondBreakdownGLAccount, ThirdBreakdownGLAccount);
        FirstDestinationGLAccount.Get(LibraryERM.CreateGLAccountWithPurchSetup());
        SecondDestinationGLAccount.Get(LibraryERM.CreateGLAccountWithPurchSetup());
        ThirdDestinationGLAccount.Get(LibraryERM.CreateGLAccountWithPurchSetup());
        BalancingGLAccount.Get(LibraryERM.CreateGLAccountWithPurchSetup());

        // [GIVEN] An Allocation Account with variable GL distributions
        AllocationAccount.Get(CreateAllocationAccountWithVariableDistribution(AllocationAccountPage));
        AddGLDestinationAccountForVariableDistribution(AllocationAccountPage, FirstDestinationGLAccount);
        AddGLBreakdownAccountForVariableDistribution(AllocationAccountPage, FirstBreakdownGLAccount);

        AllocationAccountPage.VariableAccountDistribution.New();
        AddGLDestinationAccountForVariableDistribution(AllocationAccountPage, SecondDestinationGLAccount);
        AddGLBreakdownAccountForVariableDistribution(AllocationAccountPage, SecondBreakdownGLAccount);

        AllocationAccountPage.VariableAccountDistribution.New();
        AddGLDestinationAccountForVariableDistribution(AllocationAccountPage, ThirdDestinationGLAccount);
        AddGLBreakdownAccountForVariableDistribution(AllocationAccountPage, ThirdBreakdownGLAccount);
        AllocationAccountPage.Close();

        // [GIVEN] The Purchase Invoice with an Item and a Allocation Account
        CreatePurchaseInvoice(AllocationAccount."No.", PurchaseInvoice, PurchaseHeader);

        // [WHEN] The Purchase Invoice is posted
        PurchaseInvoice.Post.Invoke();
        PurchaseInvoiceHeader.SetRange("Draft Invoice SystemId", PurchaseHeader.SystemId);
        PurchaseInvoiceHeader.FindFirst();

        // [THEN] The costs are split into mulitple ledger entries which has the same dimension code
        PurchaseInvoiceLine.SetRange("Document No.", PurchaseInvoiceHeader."No.");
        PurchaseInvoiceLine.SetRange("No.", FirstDestinationGLAccount."No.");
        Assert.AreEqual(1, PurchaseInvoiceLine.Count(), 'Wrong number of Purch. Inv. Lines created for the first destination account');
        PurchaseInvoiceLine.FindFirst();
        VerifyPurchaseLineAmount(PurchaseInvoiceLine, GetLineAmountToForceRounding(), 6);
        PostedAmount := PurchaseInvoiceLine.Amount;

        PurchaseInvoiceLine.SetRange("No.", SecondDestinationGLAccount."No.");
        Assert.AreEqual(1, PurchaseInvoiceLine.Count(), 'Wrong number of Purch. Inv. Lines for the second destination account');
        PurchaseInvoiceLine.FindFirst();
        VerifyPurchaseLineAmount(PurchaseInvoiceLine, GetLineAmountToForceRounding(), 3);
        PostedAmount += PurchaseInvoiceLine.Amount;

        PurchaseInvoiceLine.SetRange("No.", ThirdDestinationGLAccount."No.");
        Assert.AreEqual(1, PurchaseInvoiceLine.Count(), 'Wrong number of Purch. Inv. Lines for the second destination account');
        PurchaseInvoiceLine.FindFirst();
        VerifyPurchaseLineAmount(PurchaseInvoiceLine, GetLineAmountToForceRounding(), 2);
        PostedAmount += PurchaseInvoiceLine.Amount;

        Assert.AreEqual(GetLineAmountToForceRounding(), PostedAmount, 'The rounding amount was not distributed correctly');
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerTrue,HandleEditDimensionSetEntriesPage')]
    procedure TestAllocateToSameAccountDifferentDimensionsVariableGLAllocation()
    var
        FirstDimensionValue: Record "Dimension Value";
        SecondDimensionValue: Record "Dimension Value";
        ThirdDimensionValue: Record "Dimension Value";
        DestinationGLAccount: Record "G/L Account";
        FirstBreakdownGLAccount: Record "G/L Account";
        SecondBreakdownGLAccount: Record "G/L Account";
        ThirdBreakdownGLAccount: Record "G/L Account";
        BalancingGLAccount: Record "G/L Account";
        AllocationAccount: Record "Allocation Account";
        PurchaseHeader: Record "Purchase Header";
        PurchaseInvoiceLine: Record "Purch. Inv. Line";
        PurchaseInvoiceHeader: Record "Purch. Inv. Header";
        PurchaseInvoice: TestPage "Purchase Invoice";
        PostedAmount: Decimal;
    begin
        Initialize();

        // [GIVEN] A dimension that is defined as a department with three values
        CreateDimensionsWithValues(FirstDimensionValue, SecondDimensionValue, ThirdDimensionValue);

        // [GIVEN] Three GL accounts with dimensions and balances and one Balancing G/L Account
        CreateBreakdownAccountsWithBalances(FirstBreakdownGLAccount, SecondBreakdownGLAccount, ThirdBreakdownGLAccount);
        DestinationGLAccount.Get(LibraryERM.CreateGLAccountWithPurchSetup());
        BalancingGLAccount.Get(LibraryERM.CreateGLAccountWithPurchSetup());

        // [GIVEN] An Allocation Account with variable GL distributions
        CreateAllocationAccountwithVariableGLDistributions(AllocationAccount, FirstDimensionValue, SecondDimensionValue, ThirdDimensionValue, DestinationGLAccount, FirstBreakdownGLAccount, SecondBreakdownGLAccount, ThirdBreakdownGLAccount);

        // [GIVEN] The Purchase Invoice with Item and Allocation account
        CreatePurchaseInvoice(AllocationAccount."No.", PurchaseInvoice, PurchaseHeader);

        // [WHEN] The Purchase Invoice is posted
        PurchaseInvoice.Post.Invoke();
        PurchaseInvoiceHeader.SetRange("Draft Invoice SystemId", PurchaseHeader.SystemId);
        PurchaseInvoiceHeader.FindFirst();

        // [THEN] The costs are split into mulitple ledger entries which has the same dimension code
        PurchaseInvoiceLine.SetRange("Document No.", PurchaseInvoiceHeader."No.");
        PurchaseInvoiceLine.SetRange("No.", DestinationGLAccount."No.");

        FirstDimensionValue.SetRecFilter();
        PurchaseInvoiceLine.SetRange("Dimension Set ID", CreateDimensionSetID(FirstDimensionValue));
        Assert.AreEqual(1, PurchaseInvoiceLine.Count(), 'Wrong number of Purch. Inv. Lines created for the first destination account');
        PurchaseInvoiceLine.FindFirst();
        VerifyPurchaseLineAmount(PurchaseInvoiceLine, GetLineAmountToForceRounding(), 6);
        PostedAmount := PurchaseInvoiceLine.Amount;

        SecondDimensionValue.SetRecFilter();
        PurchaseInvoiceLine.SetRange("Dimension Set ID", CreateDimensionSetID(SecondDimensionValue));
        Assert.AreEqual(1, PurchaseInvoiceLine.Count(), 'Wrong number of Purch. Inv. Lines for the second destination account');
        PurchaseInvoiceLine.FindFirst();
        VerifyPurchaseLineAmount(PurchaseInvoiceLine, GetLineAmountToForceRounding(), 3);
        PostedAmount += PurchaseInvoiceLine.Amount;

        ThirdDimensionValue.SetRecFilter();
        PurchaseInvoiceLine.SetRange("Dimension Set ID", CreateDimensionSetID(ThirdDimensionValue));
        Assert.AreEqual(1, PurchaseInvoiceLine.Count(), 'Wrong number of Purch. Inv. Lines for the second destination account');
        PurchaseInvoiceLine.FindFirst();
        VerifyPurchaseLineAmount(PurchaseInvoiceLine, GetLineAmountToForceRounding(), 2);
        PostedAmount += PurchaseInvoiceLine.Amount;
        Assert.AreEqual(GetLineAmountToForceRounding(), PostedAmount, 'The rounding amount was not distributed correctly');
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerTrue,HandleEditDimensionSetEntriesPage')]
    procedure TestAllocateBalancingAccountVariableGLAllocation()
    var
        FirstDimensionValue: Record "Dimension Value";
        SecondDimensionValue: Record "Dimension Value";
        ThirdDimensionValue: Record "Dimension Value";
        DestinationGLAccount: Record "G/L Account";
        FirstBreakdownGLAccount: Record "G/L Account";
        SecondBreakdownGLAccount: Record "G/L Account";
        ThirdBreakdownGLAccount: Record "G/L Account";
        BalancingGLAccount: Record "G/L Account";
        AllocationAccount: Record "Allocation Account";
        PurchaseHeader: Record "Purchase Header";
        PurchaseInvoiceLine: Record "Purch. Inv. Line";
        PurchaseInvoiceHeader: Record "Purch. Inv. Header";
        PurchaseInvoice: TestPage "Purchase Invoice";
        PostedAmount: Decimal;
    begin
        Initialize();

        // [GIVEN] A dimension that is defined as a department with three values
        CreateDimensionsWithValues(FirstDimensionValue, SecondDimensionValue, ThirdDimensionValue);

        // [GIVEN] Three GL accounts with dimensions and balances and one Balancing G/L Account
        CreateBreakdownAccountsWithBalances(FirstBreakdownGLAccount, SecondBreakdownGLAccount, ThirdBreakdownGLAccount);
        BalancingGLAccount.Get(LibraryERM.CreateGLAccountWithPurchSetup());
        DestinationGLAccount.Get(LibraryERM.CreateGLAccountWithPurchSetup());

        // [GIVEN] An Allocation Account with variable GL distributions
        CreateAllocationAccountwithVariableGLDistributions(AllocationAccount, FirstDimensionValue, SecondDimensionValue, ThirdDimensionValue, DestinationGLAccount, FirstBreakdownGLAccount, SecondBreakdownGLAccount, ThirdBreakdownGLAccount);

        // [GIVEN] The Purchase Invoice with Item and Allocation account
        CreatePurchaseInvoice(AllocationAccount."No.", PurchaseInvoice, PurchaseHeader);

        // [WHEN] The Purchase Invoice is posted
        PurchaseInvoice.Post.Invoke();
        PurchaseInvoiceHeader.SetRange("Draft Invoice SystemId", PurchaseHeader.SystemId);
        PurchaseInvoiceHeader.FindFirst();

        // [THEN] The costs are split into mulitple ledger entries which has the same dimension code
        PurchaseInvoiceLine.SetRange("Document No.", PurchaseInvoiceHeader."No.");
        PurchaseInvoiceLine.SetRange("No.", DestinationGLAccount."No.");
        FirstDimensionValue.SetRecFilter();
        PurchaseInvoiceLine.SetRange("Dimension Set ID", CreateDimensionSetID(FirstDimensionValue));
        Assert.AreEqual(1, PurchaseInvoiceLine.Count(), 'Wrong number of Purch. Inv. Lines created for the first destination account');
        PurchaseInvoiceLine.FindFirst();
        VerifyPurchaseLineAmount(PurchaseInvoiceLine, GetLineAmountToForceRounding(), 6);
        PostedAmount := PurchaseInvoiceLine.Amount;

        SecondDimensionValue.SetRecFilter();
        PurchaseInvoiceLine.SetRange("Dimension Set ID", CreateDimensionSetID(SecondDimensionValue));
        Assert.AreEqual(1, PurchaseInvoiceLine.Count(), 'Wrong number of Purch. Inv. Lines for the second destination account');
        PurchaseInvoiceLine.FindFirst();
        VerifyPurchaseLineAmount(PurchaseInvoiceLine, GetLineAmountToForceRounding(), 3);
        PostedAmount += PurchaseInvoiceLine.Amount;

        ThirdDimensionValue.SetRecFilter();
        PurchaseInvoiceLine.SetRange("Dimension Set ID", CreateDimensionSetID(ThirdDimensionValue));
        Assert.AreEqual(1, PurchaseInvoiceLine.Count(), 'Wrong number of Purch. Inv. Lines for the second destination account');
        PurchaseInvoiceLine.FindFirst();
        VerifyPurchaseLineAmount(PurchaseInvoiceLine, GetLineAmountToForceRounding(), 2);
        PostedAmount += PurchaseInvoiceLine.Amount;
        Assert.AreEqual(GetLineAmountToForceRounding(), PostedAmount, 'The rounding amount was not distributed correctly');
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerTrue,HandleEditDimensionSetEntriesPage,OverrideGLDistributions')]
    procedure TestOverrideGLAllocation()
    var
        FirstDimensionValue: Record "Dimension Value";
        SecondDimensionValue: Record "Dimension Value";
        ThirdDimensionValue: Record "Dimension Value";
        OverrideFirstDimensionValue: Record "Dimension Value";
        OverrideSecondDimensionValue: Record "Dimension Value";
        OverrideThirdDimensionValue: Record "Dimension Value";
        DestinationGLAccount: Record "G/L Account";
        FirstBreakdownGLAccount: Record "G/L Account";
        SecondBreakdownGLAccount: Record "G/L Account";
        ThirdBreakdownGLAccount: Record "G/L Account";
        BalancingGLAccount: Record "G/L Account";
        PurchaseHeader: Record "Purchase Header";
        PurchaseInvoiceLine: Record "Purch. Inv. Line";
        AllocationAccount: Record "Allocation Account";
        AllocAccManualOverride: Record "Alloc. Acc. Manual Override";
        PurchaseInvoiceHeader: Record "Purch. Inv. Header";
        PurchaseInvoice: TestPage "Purchase Invoice";
        PostedAmount: Decimal;
    begin
        Initialize();

        // [GIVEN] A dimension that is defined as a department with three values
        CreateDimensionsWithValues(FirstDimensionValue, SecondDimensionValue, ThirdDimensionValue);
        CreateDimensionsWithValues(OverrideFirstDimensionValue, OverrideSecondDimensionValue, OverrideThirdDimensionValue);

        // [GIVEN] Three GL accounts with dimensions and balances and one Balancing G/L Account
        CreateBreakdownAccountsWithBalances(FirstBreakdownGLAccount, SecondBreakdownGLAccount, ThirdBreakdownGLAccount);
        DestinationGLAccount.Get(LibraryERM.CreateGLAccountWithPurchSetup());
        BalancingGLAccount.Get(LibraryERM.CreateGLAccountWithPurchSetup());

        // [GIVEN] An Allocation Account with variable GL distributions
        CreateAllocationAccountwithVariableGLDistributions(AllocationAccount, FirstDimensionValue, SecondDimensionValue, ThirdDimensionValue, DestinationGLAccount, FirstBreakdownGLAccount, SecondBreakdownGLAccount, ThirdBreakdownGLAccount);

        // [GIVEN] The Purchase Invoice with Item and Allocation account
        CreatePurchaseInvoice(AllocationAccount."No.", PurchaseInvoice, PurchaseHeader);

        // [GIVEN] User defines an override manually
        LibraryVariableStorage.Enqueue(GetLineAmountToForceRounding());
        LibraryVariableStorage.Enqueue(OverrideFirstDimensionValue.SystemId);
        LibraryVariableStorage.Enqueue(OverrideSecondDimensionValue.SystemId);
        LibraryVariableStorage.Enqueue(OverrideThirdDimensionValue.SystemId);
        PurchaseInvoice.PurchLines.RedistributeAccAllocations.Invoke();

        // [WHEN] The Purchase Invoice is posted
        PurchaseInvoice.Post.Invoke();
        PurchaseInvoiceHeader.SetRange("Draft Invoice SystemId", PurchaseHeader.SystemId);
        PurchaseInvoiceHeader.FindFirst();

        // [THEN] The costs are split into mulitple ledger entries which has the same dimension code
        PurchaseInvoiceLine.SetRange("Document No.", PurchaseInvoiceHeader."No.");
        Assert.AreEqual(4, PurchaseInvoiceLine.Count(), 'Wrong number of Purch. Inv. Lines created for the destination account');

        // [THEN] Override values are used
        FirstDimensionValue.SetRecFilter();
        OverrideFirstDimensionValue.SetFilter(SystemId, '%1|%2', FirstDimensionValue.SystemId, OverrideFirstDimensionValue.SystemId);
        PurchaseInvoiceLine.SetRange("Dimension Set ID", CreateDimensionSetID(OverrideFirstDimensionValue));
        Assert.AreEqual(1, PurchaseInvoiceLine.Count(), 'Wrong number of Purch. Inv. Lines for the first breakdown account');
        PurchaseInvoiceLine.FindFirst();
        Assert.AreEqual(GetOverrideAmount(), PurchaseInvoiceLine."Line Amount", 'The override amount was not used');
        PostedAmount := PurchaseInvoiceLine."Line Amount";

        SecondDimensionValue.SetRecFilter();
        OverrideSecondDimensionValue.SetFilter(SystemId, '%1|%2', SecondDimensionValue.SystemId, OverrideSecondDimensionValue.SystemId);
        PurchaseInvoiceLine.SetRange("Dimension Set ID", CreateDimensionSetID(OverrideSecondDimensionValue));
        Assert.AreEqual(1, PurchaseInvoiceLine.Count(), 'Wrong number of Purch. Inv. Lines for the second breakdown account');
        PurchaseInvoiceLine.FindFirst();
        Assert.AreEqual(GetOverrideAmount(), PurchaseInvoiceLine."Line Amount", 'The override amount was not used');
        PostedAmount += PurchaseInvoiceLine."Line Amount";

        ThirdDimensionValue.SetRecFilter();
        OverrideThirdDimensionValue.SetFilter(SystemId, '%1|%2', ThirdDimensionValue.SystemId, OverrideThirdDimensionValue.SystemId);
        PurchaseInvoiceLine.SetRange("Dimension Set ID", CreateDimensionSetID(OverrideThirdDimensionValue));
        Assert.AreEqual(1, PurchaseInvoiceLine.Count(), 'Wrong number of Purch. Inv. Lines for the third breakdown account');
        PurchaseInvoiceLine.FindFirst();
        PostedAmount += PurchaseInvoiceLine."Line Amount";

        Assert.AreEqual(GetLineAmountToForceRounding(), PostedAmount, 'The rounding amount was not distributed correctly');
        Assert.IsTrue(AllocAccManualOverride.IsEmpty(), 'The manual override was not deleted');
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerTrue,HandleEditDimensionSetEntriesPage,OverrideGLDistributionsPerQuantity')]
    procedure TestOverrideGLAllocationSplitPerQuantity()
    var
        FirstDimensionValue: Record "Dimension Value";
        SecondDimensionValue: Record "Dimension Value";
        ThirdDimensionValue: Record "Dimension Value";
        OverrideFirstDimensionValue: Record "Dimension Value";
        OverrideSecondDimensionValue: Record "Dimension Value";
        OverrideThirdDimensionValue: Record "Dimension Value";
        DestinationGLAccount: Record "G/L Account";
        FirstBreakdownGLAccount: Record "G/L Account";
        SecondBreakdownGLAccount: Record "G/L Account";
        ThirdBreakdownGLAccount: Record "G/L Account";
        BalancingGLAccount: Record "G/L Account";
        PurchaseHeader: Record "Purchase Header";
        PurchInvLine: Record "Purch. Inv. Line";
        AllocationAccount: Record "Allocation Account";
        AllocAccManualOverride: Record "Alloc. Acc. Manual Override";
        PurchInvHeader: Record "Purch. Inv. Header";
        AllocationAccountMgt: Codeunit "Allocation Account Mgt.";
        PurchaseInvoice: TestPage "Purchase Invoice";
        PostedAmount: Decimal;
    begin
        Initialize();

        // [GIVEN] A dimension that is defined as a department with three values
        CreateDimensionsWithValues(FirstDimensionValue, SecondDimensionValue, ThirdDimensionValue);
        CreateDimensionsWithValues(OverrideFirstDimensionValue, OverrideSecondDimensionValue, OverrideThirdDimensionValue);

        // [GIVEN] Three GL accounts with dimensions and balances and one Balancing G/L Account
        CreateBreakdownAccountsWithBalances(FirstBreakdownGLAccount, SecondBreakdownGLAccount, ThirdBreakdownGLAccount);
        DestinationGLAccount.Get(LibraryERM.CreateGLAccountWithPurchSetup());
        BalancingGLAccount.Get(LibraryERM.CreateGLAccountWithPurchSetup());

        // [GIVEN] An Allocation Account with variable GL distributions and split per quantity
        CreateAllocationAccountwithVariableGLDistributions(AllocationAccount, FirstDimensionValue, SecondDimensionValue, ThirdDimensionValue, DestinationGLAccount, FirstBreakdownGLAccount, SecondBreakdownGLAccount, ThirdBreakdownGLAccount);
        AllocationAccount."Document Lines Split" := AllocationAccount."Document Lines Split"::"Split Quantity";
        AllocationAccount.Modify();

        // [GIVEN] The Purchase Invoice with Item and Allocation account
        CreatePurchaseInvoice(AllocationAccount."No.", PurchaseInvoice, PurchaseHeader);

        // [GIVEN] User defines an override manually
        LibraryVariableStorage.Enqueue(OverrideFirstDimensionValue.SystemId);
        LibraryVariableStorage.Enqueue(OverrideSecondDimensionValue.SystemId);
        LibraryVariableStorage.Enqueue(OverrideThirdDimensionValue.SystemId);
        PurchaseInvoice.PurchLines.RedistributeAccAllocations.Invoke();

        // [WHEN] The Purchase Invoice is posted
        PurchaseInvoice.Post.Invoke();
        PurchInvHeader.SetRange("Draft Invoice SystemId", PurchaseHeader.SystemId);
        PurchInvHeader.FindFirst();

        // [THEN] The costs are split into mulitple ledger entries which has the same dimension code
        PurchInvLine.SetRange("Document No.", PurchInvHeader."No.");
        PurchInvLine.SetRange(Type, PurchInvLine.Type::"G/L Account");
        Assert.AreEqual(3, PurchInvLine.Count(), 'Wrong number of Purchase Invoice Lines created for the destination account');
        PurchInvLine.CalcSums(Quantity);
        Assert.AreEqual(1, PurchInvLine.Quantity, 'The quantity was not calculated correctly');

        // [THEN] Override values are used
        FirstDimensionValue.SetRecFilter();
        OverrideFirstDimensionValue.SetFilter(SystemId, '%1|%2', FirstDimensionValue.SystemId, OverrideFirstDimensionValue.SystemId);
        PurchInvLine.SetRange("Dimension Set ID", CreateDimensionSetID(OverrideFirstDimensionValue));
        Assert.AreEqual(1, PurchInvLine.Count(), 'Wrong number of Purchase Invoice Lines for the first breakdown account');

        PurchInvLine.FindFirst();
        Assert.AreEqual(Round(GetLineAmountToForceRounding() * GetOverrideQuantity(), AllocationAccountMgt.GetCurrencyRoundingPrecision(PurchInvLine.GetCurrencyCode())), PurchInvLine."Line Amount", 'The override amount was not used');
        PostedAmount := PurchInvLine."Line Amount";

        SecondDimensionValue.SetRecFilter();
        OverrideSecondDimensionValue.SetFilter(SystemId, '%1|%2', SecondDimensionValue.SystemId, OverrideSecondDimensionValue.SystemId);
        PurchInvLine.SetRange("Dimension Set ID", CreateDimensionSetID(OverrideSecondDimensionValue));
        Assert.AreEqual(1, PurchInvLine.Count(), 'Wrong number of Purchase Invoice Lines for the second breakdown account');
        PurchInvLine.FindFirst();
        Assert.AreEqual(Round(GetLineAmountToForceRounding() * GetOverrideQuantity(), AllocationAccountMgt.GetCurrencyRoundingPrecision(PurchInvLine.GetCurrencyCode())), PurchInvLine."Line Amount", 'The override amount was not used');
        PostedAmount += PurchInvLine."Line Amount";

        ThirdDimensionValue.SetRecFilter();
        OverrideThirdDimensionValue.SetFilter(SystemId, '%1|%2', ThirdDimensionValue.SystemId, OverrideThirdDimensionValue.SystemId);
        PurchInvLine.SetRange("Dimension Set ID", CreateDimensionSetID(OverrideThirdDimensionValue));
        Assert.AreEqual(1, PurchInvLine.Count(), 'Wrong number of Purchase Invoice Lines for the third breakdown account');
        PurchInvLine.FindFirst();
        PostedAmount += PurchInvLine."Line Amount";

        Assert.AreEqual(GetLineAmountToForceRounding(), PostedAmount, 'The rounding amount was not distributed correctly');
        Assert.IsTrue(AllocAccManualOverride.IsEmpty(), 'The manual override was not deleted');
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerTrue')]
    procedure TestAllocateToDifferentAccountsPerQuantityGLAllocation()
    var
        FirstDestinationGLAccount: Record "G/L Account";
        SecondDestinationGLAccount: Record "G/L Account";
        ThirdDestinationGLAccount: Record "G/L Account";
        FirstBreakdownGLAccount: Record "G/L Account";
        SecondBreakdownGLAccount: Record "G/L Account";
        ThirdBreakdownGLAccount: Record "G/L Account";
        BalancingGLAccount: Record "G/L Account";
        AllocationAccount: Record "Allocation Account";
        PurchaseHeader: Record "Purchase Header";
        PurchInvHeader: Record "Purch. Inv. Header";
        PurchInvLine: Record "Purch. Inv. Line";
        AllocationAccountPage: TestPage "Allocation Account";
        PurchaseInvoice: TestPage "Purchase Invoice";
        PostedAmount: Decimal;
    begin
        Initialize();

        // [GIVEN] Three GL accounts with dimensions and balances, one Balancing G/L Account and three Destination G/L Accounts
        CreateBreakdownAccountsWithBalances(FirstBreakdownGLAccount, SecondBreakdownGLAccount, ThirdBreakdownGLAccount);
        FirstDestinationGLAccount.Get(LibraryERM.CreateGLAccountWithPurchSetup());
        SecondDestinationGLAccount.Get(LibraryERM.CreateGLAccountWithPurchSetup());
        ThirdDestinationGLAccount.Get(LibraryERM.CreateGLAccountWithPurchSetup());
        BalancingGLAccount.Get(LibraryERM.CreateGLAccountWithPurchSetup());

        // [GIVEN] An Allocation Account with variable GL distributions
        AllocationAccount.Get(CreateAllocationAccountWithVariableDistribution(AllocationAccountPage));
        AllocationAccount."Document Lines Split" := AllocationAccount."Document Lines Split"::"Split Quantity";
        AllocationAccount.Modify();

        AddGLDestinationAccountForVariableDistribution(AllocationAccountPage, FirstDestinationGLAccount);
        AddGLBreakdownAccountForVariableDistribution(AllocationAccountPage, FirstBreakdownGLAccount);

        AllocationAccountPage.VariableAccountDistribution.New();
        AddGLDestinationAccountForVariableDistribution(AllocationAccountPage, SecondDestinationGLAccount);
        AddGLBreakdownAccountForVariableDistribution(AllocationAccountPage, SecondBreakdownGLAccount);

        AllocationAccountPage.VariableAccountDistribution.New();
        AddGLDestinationAccountForVariableDistribution(AllocationAccountPage, ThirdDestinationGLAccount);
        AddGLBreakdownAccountForVariableDistribution(AllocationAccountPage, ThirdBreakdownGLAccount);
        AllocationAccountPage.Close();

        // [GIVEN] The Purchase Invoice with an Item and a Allocation Account
        CreatePurchaseInvoice(AllocationAccount."No.", PurchaseInvoice, PurchaseHeader);

        // [WHEN] The Purchase Invoice is posted
        PurchaseInvoice.Post.Invoke();
        PurchInvHeader.SetRange("Draft Invoice SystemId", PurchaseHeader.SystemId);
        PurchInvHeader.FindFirst();

        // [THEN] The costs are split into mulitple ledger entries which has the same dimension code
        PurchInvLine.SetRange("Document No.", PurchInvHeader."No.");
        PurchInvLine.SetRange("No.", FirstDestinationGLAccount."No.");
        Assert.AreEqual(1, PurchInvLine.Count(), 'Wrong number of Purchase Invoice Lines created for the first destination account');
        PurchInvLine.FindFirst();
        VerifyPurchaseLineAmount(PurchInvLine, GetLineAmountToForceRounding(), 6);
        PostedAmount := PurchInvLine.Amount;

        PurchInvLine.SetRange("No.", SecondDestinationGLAccount."No.");
        Assert.AreEqual(1, PurchInvLine.Count(), 'Wrong number of Purchase Invoice Lines for the second destination account');
        PurchInvLine.FindFirst();
        VerifyPurchaseLineAmount(PurchInvLine, GetLineAmountToForceRounding(), 3);
        PostedAmount += PurchInvLine.Amount;

        PurchInvLine.SetRange("No.", ThirdDestinationGLAccount."No.");
        Assert.AreEqual(1, PurchInvLine.Count(), 'Wrong number of Purchase Invoice Lines for the second destination account');
        PurchInvLine.FindFirst();
        VerifyPurchaseLineAmount(PurchInvLine, GetLineAmountToForceRounding(), 2);
        PostedAmount += PurchInvLine.Amount;

        PurchInvLine.CalcSums(Quantity);
        Assert.AreEqual(1, PurchInvLine.Quantity, 'The quantity was not calculated correctly');

        Assert.AreEqual(GetLineAmountToForceRounding(), PostedAmount, 'The rounding amount was not distributed correctly');
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerTrue')]
    procedure TestReplaceAllocationAccountWithLinesPerQuantityGLAllocation()
    var
        FirstDestinationGLAccount: Record "G/L Account";
        SecondDestinationGLAccount: Record "G/L Account";
        ThirdDestinationGLAccount: Record "G/L Account";
        FirstBreakdownGLAccount: Record "G/L Account";
        SecondBreakdownGLAccount: Record "G/L Account";
        ThirdBreakdownGLAccount: Record "G/L Account";
        BalancingGLAccount: Record "G/L Account";
        AllocationAccount: Record "Allocation Account";
        PurchaseHeader: Record "Purchase Header";
        PurchInvHeader: Record "Purch. Inv. Header";
        PurchInvLine: Record "Purch. Inv. Line";
        AllocationAccountPage: TestPage "Allocation Account";
        PurchaseInvoice: TestPage "Purchase Invoice";
        PostedAmount: Decimal;
    begin
        Initialize();

        // [GIVEN] Three GL accounts with dimensions and balances, one Balancing G/L Account and three Destination G/L Accounts
        CreateBreakdownAccountsWithBalances(FirstBreakdownGLAccount, SecondBreakdownGLAccount, ThirdBreakdownGLAccount);
        FirstDestinationGLAccount.Get(LibraryERM.CreateGLAccountWithPurchSetup());
        SecondDestinationGLAccount.Get(LibraryERM.CreateGLAccountWithPurchSetup());
        ThirdDestinationGLAccount.Get(LibraryERM.CreateGLAccountWithPurchSetup());
        BalancingGLAccount.Get(LibraryERM.CreateGLAccountWithPurchSetup());

        // [GIVEN] An Allocation Account with variable GL distributions
        AllocationAccount.Get(CreateAllocationAccountWithVariableDistribution(AllocationAccountPage));
        AllocationAccount."Document Lines Split" := AllocationAccount."Document Lines Split"::"Split Quantity";
        AllocationAccount.Modify();

        AddGLDestinationAccountForVariableDistribution(AllocationAccountPage, FirstDestinationGLAccount);
        AddGLBreakdownAccountForVariableDistribution(AllocationAccountPage, FirstBreakdownGLAccount);

        AllocationAccountPage.VariableAccountDistribution.New();
        AddGLDestinationAccountForVariableDistribution(AllocationAccountPage, SecondDestinationGLAccount);
        AddGLBreakdownAccountForVariableDistribution(AllocationAccountPage, SecondBreakdownGLAccount);

        AllocationAccountPage.VariableAccountDistribution.New();
        AddGLDestinationAccountForVariableDistribution(AllocationAccountPage, ThirdDestinationGLAccount);
        AddGLBreakdownAccountForVariableDistribution(AllocationAccountPage, ThirdBreakdownGLAccount);
        AllocationAccountPage.Close();

        // [GIVEN] The Purchase Invoice with an Item and a Allocation Account
        CreatePurchaseInvoice(AllocationAccount."No.", PurchaseInvoice, PurchaseHeader);

        // [WHEN] The Purchase Invoice is posted
        PurchaseInvoice.PurchLines.ReplaceAllocationAccountWithLines.Invoke();
        PurchaseInvoice.Post.Invoke();
        PurchInvHeader.SetRange("Draft Invoice SystemId", PurchaseHeader.SystemId);
        PurchInvHeader.FindFirst();

        // [THEN] The costs are split into mulitple ledger entries which has the same dimension code
        PurchInvLine.SetRange("Document No.", PurchInvHeader."No.");
        PurchInvLine.SetRange("No.", FirstDestinationGLAccount."No.");
        Assert.AreEqual(1, PurchInvLine.Count(), 'Wrong number of Purchase Invoice Lines created for the first destination account');
        PurchInvLine.FindFirst();
        VerifyPurchaseLineAmount(PurchInvLine, GetLineAmountToForceRounding(), 6);
        PostedAmount := PurchInvLine.Amount;

        PurchInvLine.SetRange("No.", SecondDestinationGLAccount."No.");
        Assert.AreEqual(1, PurchInvLine.Count(), 'Wrong number of Purchase Invoice Lines for the second destination account');
        PurchInvLine.FindFirst();
        VerifyPurchaseLineAmount(PurchInvLine, GetLineAmountToForceRounding(), 3);
        PostedAmount += PurchInvLine.Amount;

        PurchInvLine.SetRange("No.", ThirdDestinationGLAccount."No.");
        Assert.AreEqual(1, PurchInvLine.Count(), 'Wrong number of Purchase Invoice Lines for the second destination account');
        PurchInvLine.FindFirst();
        VerifyPurchaseLineAmount(PurchInvLine, GetLineAmountToForceRounding(), 2);
        PostedAmount += PurchInvLine.Amount;

        PurchInvLine.CalcSums(Quantity);
        Assert.AreEqual(1, PurchInvLine.Quantity, 'The quantity was not calculated correctly');

        Assert.AreEqual(GetLineAmountToForceRounding(), PostedAmount, 'The rounding amount was not distributed correctly');
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerTrue')]
    procedure TestReplaceAllocationAccountWithLinesPerAmountGLAllocation()
    var
        FirstDestinationGLAccount: Record "G/L Account";
        SecondDestinationGLAccount: Record "G/L Account";
        ThirdDestinationGLAccount: Record "G/L Account";
        FirstBreakdownGLAccount: Record "G/L Account";
        SecondBreakdownGLAccount: Record "G/L Account";
        ThirdBreakdownGLAccount: Record "G/L Account";
        BalancingGLAccount: Record "G/L Account";
        AllocationAccount: Record "Allocation Account";
        PurchaseHeader: Record "Purchase Header";
        PurchInvHeader: Record "Purch. Inv. Header";
        PurchInvLine: Record "Purch. Inv. Line";
        AllocationAccountPage: TestPage "Allocation Account";
        PurchaseInvoice: TestPage "Purchase Invoice";
        PostedAmount: Decimal;
    begin
        Initialize();

        // [GIVEN] Three GL accounts with dimensions and balances, one Balancing G/L Account and three Destination G/L Accounts
        CreateBreakdownAccountsWithBalances(FirstBreakdownGLAccount, SecondBreakdownGLAccount, ThirdBreakdownGLAccount);
        FirstDestinationGLAccount.Get(LibraryERM.CreateGLAccountWithPurchSetup());
        SecondDestinationGLAccount.Get(LibraryERM.CreateGLAccountWithPurchSetup());
        ThirdDestinationGLAccount.Get(LibraryERM.CreateGLAccountWithPurchSetup());
        BalancingGLAccount.Get(LibraryERM.CreateGLAccountWithPurchSetup());

        // [GIVEN] An Allocation Account with variable GL distributions
        AllocationAccount.Get(CreateAllocationAccountWithVariableDistribution(AllocationAccountPage));

        AddGLDestinationAccountForVariableDistribution(AllocationAccountPage, FirstDestinationGLAccount);
        AddGLBreakdownAccountForVariableDistribution(AllocationAccountPage, FirstBreakdownGLAccount);

        AllocationAccountPage.VariableAccountDistribution.New();
        AddGLDestinationAccountForVariableDistribution(AllocationAccountPage, SecondDestinationGLAccount);
        AddGLBreakdownAccountForVariableDistribution(AllocationAccountPage, SecondBreakdownGLAccount);

        AllocationAccountPage.VariableAccountDistribution.New();
        AddGLDestinationAccountForVariableDistribution(AllocationAccountPage, ThirdDestinationGLAccount);
        AddGLBreakdownAccountForVariableDistribution(AllocationAccountPage, ThirdBreakdownGLAccount);
        AllocationAccountPage.Close();

        // [GIVEN] The Purchase Invoice with an Item and a Allocation Account
        CreatePurchaseInvoice(AllocationAccount."No.", PurchaseInvoice, PurchaseHeader);

        // [WHEN] The Purchase Invoice is posted
        PurchaseInvoice.PurchLines.ReplaceAllocationAccountWithLines.Invoke();
        PurchaseInvoice.Post.Invoke();
        PurchInvHeader.SetRange("Draft Invoice SystemId", PurchaseHeader.SystemId);
        PurchInvHeader.FindFirst();

        // [THEN] The costs are split into mulitple ledger entries which has the same dimension code
        PurchInvLine.SetRange("Document No.", PurchInvHeader."No.");
        PurchInvLine.SetRange(Type, PurchInvLine.Type::"G/L Account");
        PurchInvLine.CalcSums(Quantity);
        Assert.AreEqual(3, PurchInvLine.Quantity, 'The quantity was not calculated correctly');

        PurchInvLine.SetRange("No.", FirstDestinationGLAccount."No.");
        Assert.AreEqual(1, PurchInvLine.Count(), 'Wrong number of Purchase Invoice Lines created for the first destination account');

        PurchInvLine.FindFirst();
        VerifyPurchaseLineAmount(PurchInvLine, GetLineAmountToForceRounding(), 6);
        PostedAmount := PurchInvLine.Amount;

        PurchInvLine.SetRange("No.", SecondDestinationGLAccount."No.");
        Assert.AreEqual(1, PurchInvLine.Count(), 'Wrong number of Purchase Invoice Lines for the second destination account');
        PurchInvLine.FindFirst();
        VerifyPurchaseLineAmount(PurchInvLine, GetLineAmountToForceRounding(), 3);
        PostedAmount += PurchInvLine.Amount;

        PurchInvLine.SetRange("No.", ThirdDestinationGLAccount."No.");
        Assert.AreEqual(1, PurchInvLine.Count(), 'Wrong number of Purchase Invoice Lines for the second destination account');
        PurchInvLine.FindFirst();
        VerifyPurchaseLineAmount(PurchInvLine, GetLineAmountToForceRounding(), 2);
        PostedAmount += PurchInvLine.Amount;

        Assert.AreEqual(GetLineAmountToForceRounding(), PostedAmount, 'The rounding amount was not distributed correctly');
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerTrue,HandleEditDimensionSetEntriesPage')]
    procedure TestAllocateToSameAccountFixedPerQuantityGLAllocation()
    var
        FirstDimensionValue: Record "Dimension Value";
        SecondDimensionValue: Record "Dimension Value";
        ThirdDimensionValue: Record "Dimension Value";
        DestinationGLAccount: Record "G/L Account";
        FirstBreakdownGLAccount: Record "G/L Account";
        SecondBreakdownGLAccount: Record "G/L Account";
        ThirdBreakdownGLAccount: Record "G/L Account";
        BalancingGLAccount: Record "G/L Account";
        PurchaseHeader: Record "Purchase Header";
        PurchaseInvoiceLine: Record "Purch. Inv. Line";
        AllocationAccount: Record "Allocation Account";
        PurchaseInvoiceHeader: Record "Purch. Inv. Header";
        PurchaseInvoice: TestPage "Purchase Invoice";
        PostedAmount: Decimal;
    begin
        Initialize();

        // [GIVEN] A dimension that is defined as a department with three values
        CreateDimensionsWithValues(FirstDimensionValue, SecondDimensionValue, ThirdDimensionValue);

        // [GIVEN] Three GL accounts with dimensions and balances and one Balancing G/L Account
        CreateBreakdownAccountsWithBalances(FirstBreakdownGLAccount, SecondBreakdownGLAccount, ThirdBreakdownGLAccount);
        DestinationGLAccount.Get(LibraryERM.CreateGLAccountWithPurchSetup());
        BalancingGLAccount.Get(LibraryERM.CreateGLAccountWithPurchSetup());

        // [GIVEN] An Allocation Account with variable GL distributions
        CreateAllocationAccountwithFixedGLDistributions(AllocationAccount, FirstDimensionValue, SecondDimensionValue, ThirdDimensionValue, DestinationGLAccount);
        AllocationAccount."Document Lines Split" := AllocationAccount."Document Lines Split"::"Split Quantity";
        AllocationAccount.Modify();

        // [GIVEN] The Purchase Invoice with Item and Allocation account
        CreatePurchaseInvoice(AllocationAccount."No.", PurchaseInvoice, PurchaseHeader);

        // [WHEN] The Purchase Invoice is posted
        PurchaseInvoice.Post.Invoke();
        PurchaseInvoiceHeader.SetRange("Draft Invoice SystemId", PurchaseHeader.SystemId);
        PurchaseInvoiceHeader.FindFirst();

        // [THEN] The costs are split into mulitple ledger entries which has the same dimension code
        PurchaseInvoiceLine.SetRange("Document No.", PurchaseInvoiceHeader."No.");
        PurchaseInvoiceLine.SetRange(Type, PurchaseInvoiceLine.Type::"G/L Account");
        Assert.AreEqual(3, PurchaseInvoiceLine.Count(), 'Wrong number of Purchase Invoice Lines created for the destination account');
        PurchaseInvoiceLine.CalcSums(Quantity);
        Assert.AreEqual(1, PurchaseInvoiceLine.Quantity, 'The quantity was not calculated correctly');

        FirstDimensionValue.SetRecFilter();
        PurchaseInvoiceLine.SetRange("Dimension Set ID", CreateDimensionSetID(FirstDimensionValue));
        Assert.AreEqual(1, PurchaseInvoiceLine.Count(), 'Wrong number of Purchase Invoice Lines for the first line');
        PurchaseInvoiceLine.FindFirst();
        VerifyPurchaseLineAmount(PurchaseInvoiceLine, GetLineAmountToForceRounding(), 6);
        PostedAmount := PurchaseInvoiceLine.Amount;

        SecondDimensionValue.SetRecFilter();
        PurchaseInvoiceLine.SetRange("Dimension Set ID", CreateDimensionSetID(SecondDimensionValue));
        Assert.AreEqual(1, PurchaseInvoiceLine.Count(), 'Wrong number of Purchase Invoice Lines for the second line');
        PurchaseInvoiceLine.FindFirst();
        VerifyPurchaseLineAmount(PurchaseInvoiceLine, GetLineAmountToForceRounding(), 3);
        PostedAmount += PurchaseInvoiceLine.Amount;

        ThirdDimensionValue.SetRecFilter();
        PurchaseInvoiceLine.SetRange("Dimension Set ID", CreateDimensionSetID(ThirdDimensionValue));
        Assert.AreEqual(1, PurchaseInvoiceLine.Count(), 'Wrong number of Purchase Invoice Lines for the third line');
        PurchaseInvoiceLine.FindFirst();
        VerifyPurchaseLineAmount(PurchaseInvoiceLine, GetLineAmountToForceRounding(), 2);
        PostedAmount += PurchaseInvoiceLine.Amount;

        Assert.AreEqual(GetLineAmountToForceRounding(), PostedAmount, 'The rounding amount was not distributed correctly');
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerTrue,HandleEditDimensionSetEntriesPage,OverrideGLDistributions')]
    procedure TestOverrideGLAllocationIsDeletedIfLineChanged()
    var
        FirstDimensionValue: Record "Dimension Value";
        SecondDimensionValue: Record "Dimension Value";
        ThirdDimensionValue: Record "Dimension Value";
        OverrideFirstDimensionValue: Record "Dimension Value";
        OverrideSecondDimensionValue: Record "Dimension Value";
        OverrideThirdDimensionValue: Record "Dimension Value";
        DestinationGLAccount: Record "G/L Account";
        FirstBreakdownGLAccount: Record "G/L Account";
        SecondBreakdownGLAccount: Record "G/L Account";
        ThirdBreakdownGLAccount: Record "G/L Account";
        BalancingGLAccount: Record "G/L Account";
        PurchaseHeader: Record "Purchase Header";
        PurchaseInvoiceLine: Record "Purch. Inv. Line";
        AllocationAccount: Record "Allocation Account";
        AllocAccManualOverride: Record "Alloc. Acc. Manual Override";
        PurchaseInvoiceHeader: Record "Purch. Inv. Header";
        PurchaseInvoice: TestPage "Purchase Invoice";
        PostedAmount: Decimal;
        NewAmount: Decimal;
    begin
        Initialize();

        // [GIVEN] A dimension that is defined as a department with three values
        CreateDimensionsWithValues(FirstDimensionValue, SecondDimensionValue, ThirdDimensionValue);
        CreateDimensionsWithValues(OverrideFirstDimensionValue, OverrideSecondDimensionValue, OverrideThirdDimensionValue);

        // [GIVEN] Three GL accounts with dimensions and balances and one Balancing G/L Account
        CreateBreakdownAccountsWithBalances(FirstBreakdownGLAccount, SecondBreakdownGLAccount, ThirdBreakdownGLAccount);
        DestinationGLAccount.Get(LibraryERM.CreateGLAccountWithPurchSetup());
        BalancingGLAccount.Get(LibraryERM.CreateGLAccountWithPurchSetup());

        // [GIVEN] An Allocation Account with variable GL distributions
        CreateAllocationAccountwithVariableGLDistributions(AllocationAccount, FirstDimensionValue, SecondDimensionValue, ThirdDimensionValue, DestinationGLAccount, FirstBreakdownGLAccount, SecondBreakdownGLAccount, ThirdBreakdownGLAccount);

        // [GIVEN] The Purchase Invoice with Item and Allocation account
        CreatePurchaseInvoice(AllocationAccount."No.", PurchaseInvoice, PurchaseHeader);

        // [GIVEN] User defines an override manually
        LibraryVariableStorage.Enqueue(GetLineAmountToForceRounding());
        LibraryVariableStorage.Enqueue(OverrideFirstDimensionValue.SystemId);
        LibraryVariableStorage.Enqueue(OverrideSecondDimensionValue.SystemId);
        LibraryVariableStorage.Enqueue(OverrideThirdDimensionValue.SystemId);
        PurchaseInvoice.PurchLines.RedistributeAccAllocations.Invoke();
        Assert.IsFalse(AllocAccManualOverride.IsEmpty(), 'The manual override was not created');

        // [WHEN] The General Journal line is modified
        PurchaseInvoice.PurchLines.First();
        PurchaseInvoice.PurchLines.Next();
        NewAmount := Round(GetLineAmountToForceRounding() / 2, 0.01);
        PurchaseInvoice.PurchLines."Line Amount".SetValue(NewAmount);
        PurchaseInvoice.PurchLines.First();

        // [GIVEN] Update Check Total on Purchase Invoice
        UpdateCheckTotal(AllocationAccount."No.", PurchaseInvoice, PurchaseHeader, NewAmount);

        // [THEN] Manual overrides are deleted
        Assert.IsTrue(AllocAccManualOverride.IsEmpty(), 'The manual override was not deleted');

        // [WHEN] The Purchase Invoice is posted without overrides
        PurchaseInvoice.Post.Invoke();
        PurchaseInvoiceHeader.SetRange("Draft Invoice SystemId", PurchaseHeader.SystemId);
        PurchaseInvoiceHeader.FindFirst();

        // [THEN] Regular values are used
        PurchaseInvoiceLine.SetRange("Document No.", PurchaseInvoiceHeader."No.");
        Assert.AreEqual(4, PurchaseInvoiceLine.Count(), 'Wrong number of Purch. Inv. Lines created for the destination account');

        FirstDimensionValue.SetRecFilter();
        PurchaseInvoiceLine.SetRange("Dimension Set ID", CreateDimensionSetID(FirstDimensionValue));
        Assert.AreEqual(1, PurchaseInvoiceLine.Count(), 'Wrong number of Purch. Inv. Lines for the first breakdown account');
        PurchaseInvoiceLine.FindFirst();
        Assert.AreEqual(NewAmount / 6, PurchaseInvoiceLine."Line Amount", 'The new amount was not used');
        PostedAmount := PurchaseInvoiceLine."Line Amount";

        SecondDimensionValue.SetRecFilter();
        PurchaseInvoiceLine.SetRange("Dimension Set ID", CreateDimensionSetID(SecondDimensionValue));
        Assert.AreEqual(1, PurchaseInvoiceLine.Count(), 'Wrong number of Purch. Inv. Lines for the second breakdown account');
        PurchaseInvoiceLine.FindFirst();
        Assert.AreEqual(NewAmount / 3, PurchaseInvoiceLine."Line Amount", 'The new amount was not used');
        PostedAmount += PurchaseInvoiceLine."Line Amount";

        ThirdDimensionValue.SetRecFilter();
        PurchaseInvoiceLine.SetRange("Dimension Set ID", CreateDimensionSetID(ThirdDimensionValue));
        Assert.AreEqual(1, PurchaseInvoiceLine.Count(), 'Wrong number of Purch. Inv. Lines for the third breakdown account');
        PurchaseInvoiceLine.FindFirst();
        PostedAmount += PurchaseInvoiceLine."Line Amount";

        Assert.AreEqual(NewAmount, PostedAmount, 'The rounding amount was not distributed correctly');
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerTrue,HandleEditDimensionSetEntriesPage')]
    procedure TestAllocateToSameAccountFixedGLAllocation()
    var
        FirstDimensionValue: Record "Dimension Value";
        SecondDimensionValue: Record "Dimension Value";
        ThirdDimensionValue: Record "Dimension Value";
        DestinationGLAccount: Record "G/L Account";
        FirstBreakdownGLAccount: Record "G/L Account";
        SecondBreakdownGLAccount: Record "G/L Account";
        ThirdBreakdownGLAccount: Record "G/L Account";
        BalancingGLAccount: Record "G/L Account";
        PurchaseHeader: Record "Purchase Header";
        PurchaseInvoiceLine: Record "Purch. Inv. Line";
        AllocationAccount: Record "Allocation Account";
        PurchaseInvoiceHeader: Record "Purch. Inv. Header";
        PurchaseInvoice: TestPage "Purchase Invoice";
        PostedAmount: Decimal;
    begin
        Initialize();

        // [GIVEN] A dimension that is defined as a department with three values
        CreateDimensionsWithValues(FirstDimensionValue, SecondDimensionValue, ThirdDimensionValue);

        // [GIVEN] Three GL accounts with dimensions and balances and one Balancing G/L Account
        CreateBreakdownAccountsWithBalances(FirstBreakdownGLAccount, SecondBreakdownGLAccount, ThirdBreakdownGLAccount);
        DestinationGLAccount.Get(LibraryERM.CreateGLAccountWithPurchSetup());
        BalancingGLAccount.Get(LibraryERM.CreateGLAccountWithPurchSetup());

        // [GIVEN] An Allocation Account with variable GL distributions
        CreateAllocationAccountwithFixedGLDistributions(AllocationAccount, FirstDimensionValue, SecondDimensionValue, ThirdDimensionValue, DestinationGLAccount);

        // [GIVEN] The Purchase Invoice with Item and Allocation account
        CreatePurchaseInvoice(AllocationAccount."No.", PurchaseInvoice, PurchaseHeader);

        // [WHEN] The Purchase Invoice is posted
        PurchaseInvoice.Post.Invoke();
        PurchaseInvoiceHeader.SetRange("Draft Invoice SystemId", PurchaseHeader.SystemId);
        PurchaseInvoiceHeader.FindFirst();

        // [THEN] The costs are split into mulitple ledger entries which has the same dimension code
        PurchaseInvoiceLine.SetRange("Document No.", PurchaseInvoiceHeader."No.");
        Assert.AreEqual(4, PurchaseInvoiceLine.Count(), 'Wrong number of Purch. Inv. Lines created for the destination account');

        FirstDimensionValue.SetRecFilter();
        PurchaseInvoiceLine.SetRange("Dimension Set ID", CreateDimensionSetID(FirstDimensionValue));
        Assert.AreEqual(1, PurchaseInvoiceLine.Count(), 'Wrong number of Purch. Inv. Lines for the first line');
        PurchaseInvoiceLine.FindFirst();
        VerifyPurchaseLineAmount(PurchaseInvoiceLine, GetLineAmountToForceRounding(), 6);
        PostedAmount := PurchaseInvoiceLine.Amount;

        SecondDimensionValue.SetRecFilter();
        PurchaseInvoiceLine.SetRange("Dimension Set ID", CreateDimensionSetID(SecondDimensionValue));
        Assert.AreEqual(1, PurchaseInvoiceLine.Count(), 'Wrong number of Purch. Inv. Lines for the second line');
        PurchaseInvoiceLine.FindFirst();
        VerifyPurchaseLineAmount(PurchaseInvoiceLine, GetLineAmountToForceRounding(), 3);
        PostedAmount += PurchaseInvoiceLine.Amount;

        ThirdDimensionValue.SetRecFilter();
        PurchaseInvoiceLine.SetRange("Dimension Set ID", CreateDimensionSetID(ThirdDimensionValue));
        Assert.AreEqual(1, PurchaseInvoiceLine.Count(), 'Wrong number of Purch. Inv. Lines for the third line');
        PurchaseInvoiceLine.FindFirst();
        VerifyPurchaseLineAmount(PurchaseInvoiceLine, GetLineAmountToForceRounding(), 2);
        PostedAmount += PurchaseInvoiceLine.Amount;

        Assert.AreEqual(GetLineAmountToForceRounding(), PostedAmount, 'The rounding amount was not distributed correctly');
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerTrue')]
    procedure TestAllocateToDifferentAccountsInheritFromParentVariableGLAllocation()
    var
        FirstDestinationGLAccount: Record "G/L Account";
        SecondDestinationGLAccount: Record "G/L Account";
        ThirdDestinationGLAccount: Record "G/L Account";
        FirstBreakdownGLAccount: Record "G/L Account";
        SecondBreakdownGLAccount: Record "G/L Account";
        ThirdBreakdownGLAccount: Record "G/L Account";
        BalancingGLAccount: Record "G/L Account";
        AllocationAccount: Record "Allocation Account";
        PurchaseHeader: Record "Purchase Header";
        PurchaseInvoiceHeader: Record "Purch. Inv. Header";
        PurchaseInvoiceLine: Record "Purch. Inv. Line";
        AllocationAccountPage: TestPage "Allocation Account";
        PurchaseInvoice: TestPage "Purchase Invoice";
        PostedAmount: Decimal;
    begin
        Initialize();

        // [GIVEN] Three GL accounts with dimensions and balances, one Balancing G/L Account and three Destination G/L Accounts
        CreateBreakdownAccountsWithBalances(FirstBreakdownGLAccount, SecondBreakdownGLAccount, ThirdBreakdownGLAccount);
        FirstDestinationGLAccount.Get(LibraryERM.CreateGLAccountWithPurchSetup());
        SecondDestinationGLAccount.Get(LibraryERM.CreateGLAccountWithPurchSetup());
        ThirdDestinationGLAccount.Get(LibraryERM.CreateGLAccountWithPurchSetup());
        BalancingGLAccount.Get(LibraryERM.CreateGLAccountWithPurchSetup());

        // [GIVEN] An Allocation Account with variable GL distributions
        AllocationAccount.Get(CreateAllocationAccountWithVariableDistribution(AllocationAccountPage));
        AddInheritFromParentForVariableDistribution(AllocationAccountPage);
        AddGLBreakdownAccountForVariableDistribution(AllocationAccountPage, FirstBreakdownGLAccount);

        AllocationAccountPage.VariableAccountDistribution.New();
        AddGLDestinationAccountForVariableDistribution(AllocationAccountPage, SecondDestinationGLAccount);
        AddGLBreakdownAccountForVariableDistribution(AllocationAccountPage, SecondBreakdownGLAccount);

        AllocationAccountPage.VariableAccountDistribution.New();
        AddGLDestinationAccountForVariableDistribution(AllocationAccountPage, ThirdDestinationGLAccount);
        AddGLBreakdownAccountForVariableDistribution(AllocationAccountPage, ThirdBreakdownGLAccount);
        AllocationAccountPage.Close();

        // [GIVEN] The Purchase Invoice with an Item and a Allocation Account
        CreatePurchaseInvoiceWithInheritFromParent(FirstDestinationGLAccount."No.", AllocationAccount."No.", PurchaseInvoice, PurchaseHeader);

        // [WHEN] The Purchase Invoice is posted
        PurchaseInvoice.Post.Invoke();
        PurchaseInvoiceHeader.SetRange("Draft Invoice SystemId", PurchaseHeader.SystemId);
        PurchaseInvoiceHeader.FindFirst();

        // [THEN] The costs are split into mulitple ledger entries which has the same dimension code
        PurchaseInvoiceLine.SetRange("Document No.", PurchaseInvoiceHeader."No.");
        PurchaseInvoiceLine.SetRange("No.", FirstDestinationGLAccount."No.");
        Assert.AreEqual(1, PurchaseInvoiceLine.Count(), 'Wrong number of Purch. Inv. Lines created for the first destination account');
        PurchaseInvoiceLine.FindFirst();
        VerifyPurchaseLineAmount(PurchaseInvoiceLine, GetLineAmountToForceRounding(), 6);
        PostedAmount := PurchaseInvoiceLine.Amount;

        PurchaseInvoiceLine.SetRange("No.", SecondDestinationGLAccount."No.");
        Assert.AreEqual(1, PurchaseInvoiceLine.Count(), 'Wrong number of Purch. Inv. Lines for the second destination account');
        PurchaseInvoiceLine.FindFirst();
        VerifyPurchaseLineAmount(PurchaseInvoiceLine, GetLineAmountToForceRounding(), 3);
        PostedAmount += PurchaseInvoiceLine.Amount;

        PurchaseInvoiceLine.SetRange("No.", ThirdDestinationGLAccount."No.");
        Assert.AreEqual(1, PurchaseInvoiceLine.Count(), 'Wrong number of Purch. Inv. Lines for the second destination account');
        PurchaseInvoiceLine.FindFirst();
        VerifyPurchaseLineAmount(PurchaseInvoiceLine, GetLineAmountToForceRounding(), 2);
        PostedAmount += PurchaseInvoiceLine.Amount;

        Assert.AreEqual(GetLineAmountToForceRounding(), PostedAmount, 'The rounding amount was not distributed correctly');
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerTrue,HandleEditDimensionSetEntriesPage')]
    procedure TestAllocateToSameAccountDifferentDimensionsVariableGLAllocationIntheritFromParent()
    var
        FirstDimensionValue: Record "Dimension Value";
        SecondDimensionValue: Record "Dimension Value";
        ThirdDimensionValue: Record "Dimension Value";
        DestinationGLAccount: Record "G/L Account";
        FirstBreakdownGLAccount: Record "G/L Account";
        SecondBreakdownGLAccount: Record "G/L Account";
        ThirdBreakdownGLAccount: Record "G/L Account";
        BalancingGLAccount: Record "G/L Account";
        AllocationAccount: Record "Allocation Account";
        PurchaseHeader: Record "Purchase Header";
        PurchaseInvoiceLine: Record "Purch. Inv. Line";
        PurchaseInvoiceHeader: Record "Purch. Inv. Header";
        PurchaseInvoice: TestPage "Purchase Invoice";
        PostedAmount: Decimal;
    begin
        Initialize();

        // [GIVEN] A dimension that is defined as a department with three values
        CreateDimensionsWithValues(FirstDimensionValue, SecondDimensionValue, ThirdDimensionValue);

        // [GIVEN] Three GL accounts with dimensions and balances and one Balancing G/L Account
        CreateBreakdownAccountsWithBalances(FirstBreakdownGLAccount, SecondBreakdownGLAccount, ThirdBreakdownGLAccount);
        DestinationGLAccount.Get(LibraryERM.CreateGLAccountWithPurchSetup());
        BalancingGLAccount.Get(LibraryERM.CreateGLAccountWithPurchSetup());

        // [GIVEN] An Allocation Account with variable GL distributions
        CreateAllocationAccountwithVariableGLDistributionsAndInheritFromParent(AllocationAccount, FirstDimensionValue, SecondDimensionValue, ThirdDimensionValue, FirstBreakdownGLAccount, SecondBreakdownGLAccount, ThirdBreakdownGLAccount);

        // [GIVEN] The Purchase Invoice with Item and Allocation account
        CreatePurchaseInvoiceWithInheritFromParent(DestinationGLAccount."No.", AllocationAccount."No.", PurchaseInvoice, PurchaseHeader);

        // [WHEN] The Purchase Invoice is posted
        PurchaseInvoice.Post.Invoke();
        PurchaseInvoiceHeader.SetRange("Draft Invoice SystemId", PurchaseHeader.SystemId);
        PurchaseInvoiceHeader.FindFirst();

        // [THEN] The costs are split into mulitple ledger entries which has the same dimension code
        PurchaseInvoiceLine.SetRange("Document No.", PurchaseInvoiceHeader."No.");
        PurchaseInvoiceLine.SetRange("No.", DestinationGLAccount."No.");

        FirstDimensionValue.SetRecFilter();
        PurchaseInvoiceLine.SetRange("Dimension Set ID", CreateDimensionSetID(FirstDimensionValue));
        Assert.AreEqual(1, PurchaseInvoiceLine.Count(), 'Wrong number of Purch. Inv. Lines created for the first destination account');
        PurchaseInvoiceLine.FindFirst();
        VerifyPurchaseLineAmount(PurchaseInvoiceLine, GetLineAmountToForceRounding(), 6);
        PostedAmount := PurchaseInvoiceLine.Amount;

        SecondDimensionValue.SetRecFilter();
        PurchaseInvoiceLine.SetRange("Dimension Set ID", CreateDimensionSetID(SecondDimensionValue));
        Assert.AreEqual(1, PurchaseInvoiceLine.Count(), 'Wrong number of Purch. Inv. Lines for the second destination account');
        PurchaseInvoiceLine.FindFirst();
        VerifyPurchaseLineAmount(PurchaseInvoiceLine, GetLineAmountToForceRounding(), 3);
        PostedAmount += PurchaseInvoiceLine.Amount;

        ThirdDimensionValue.SetRecFilter();
        PurchaseInvoiceLine.SetRange("Dimension Set ID", CreateDimensionSetID(ThirdDimensionValue));
        Assert.AreEqual(1, PurchaseInvoiceLine.Count(), 'Wrong number of Purch. Inv. Lines for the second destination account');
        PurchaseInvoiceLine.FindFirst();
        VerifyPurchaseLineAmount(PurchaseInvoiceLine, GetLineAmountToForceRounding(), 2);
        PostedAmount += PurchaseInvoiceLine.Amount;
        Assert.AreEqual(GetLineAmountToForceRounding(), PostedAmount, 'The rounding amount was not distributed correctly');
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerTrue,HandleEditDimensionSetEntriesPage,OverrideGLDistributions')]
    procedure TestOverrideGLAllocationInheritFromParent()
    var
        FirstDimensionValue: Record "Dimension Value";
        SecondDimensionValue: Record "Dimension Value";
        ThirdDimensionValue: Record "Dimension Value";
        OverrideFirstDimensionValue: Record "Dimension Value";
        OverrideSecondDimensionValue: Record "Dimension Value";
        OverrideThirdDimensionValue: Record "Dimension Value";
        DestinationGLAccount: Record "G/L Account";
        FirstBreakdownGLAccount: Record "G/L Account";
        SecondBreakdownGLAccount: Record "G/L Account";
        ThirdBreakdownGLAccount: Record "G/L Account";
        BalancingGLAccount: Record "G/L Account";
        PurchaseHeader: Record "Purchase Header";
        PurchaseInvoiceLine: Record "Purch. Inv. Line";
        AllocationAccount: Record "Allocation Account";
        AllocAccManualOverride: Record "Alloc. Acc. Manual Override";
        PurchaseInvoiceHeader: Record "Purch. Inv. Header";
        PurchaseInvoice: TestPage "Purchase Invoice";
        PostedAmount: Decimal;
    begin
        Initialize();

        // [GIVEN] A dimension that is defined as a department with three values
        CreateDimensionsWithValues(FirstDimensionValue, SecondDimensionValue, ThirdDimensionValue);
        CreateDimensionsWithValues(OverrideFirstDimensionValue, OverrideSecondDimensionValue, OverrideThirdDimensionValue);

        // [GIVEN] Three GL accounts with dimensions and balances and one Balancing G/L Account
        CreateBreakdownAccountsWithBalances(FirstBreakdownGLAccount, SecondBreakdownGLAccount, ThirdBreakdownGLAccount);
        DestinationGLAccount.Get(LibraryERM.CreateGLAccountWithPurchSetup());
        BalancingGLAccount.Get(LibraryERM.CreateGLAccountWithPurchSetup());

        // [GIVEN] An Allocation Account with variable GL distributions
        CreateAllocationAccountwithVariableGLDistributionsAndInheritFromParent(AllocationAccount, FirstDimensionValue, SecondDimensionValue, ThirdDimensionValue, FirstBreakdownGLAccount, SecondBreakdownGLAccount, ThirdBreakdownGLAccount);

        // [GIVEN] The Purchase Invoice with Item and Allocation account
        CreatePurchaseInvoiceWithInheritFromParent(DestinationGLAccount."No.", AllocationAccount."No.", PurchaseInvoice, PurchaseHeader);

        // [GIVEN] User defines an override manually
        LibraryVariableStorage.Enqueue(GetLineAmountToForceRounding());
        LibraryVariableStorage.Enqueue(OverrideFirstDimensionValue.SystemId);
        LibraryVariableStorage.Enqueue(OverrideSecondDimensionValue.SystemId);
        LibraryVariableStorage.Enqueue(OverrideThirdDimensionValue.SystemId);
        PurchaseInvoice.PurchLines.RedistributeAccAllocations.Invoke();

        // [WHEN] The Purchase Invoice is posted
        PurchaseInvoice.Post.Invoke();
        PurchaseInvoiceHeader.SetRange("Draft Invoice SystemId", PurchaseHeader.SystemId);
        PurchaseInvoiceHeader.FindFirst();

        // [THEN] The costs are split into mulitple ledger entries which has the same dimension code
        PurchaseInvoiceLine.SetRange("Document No.", PurchaseInvoiceHeader."No.");
        Assert.AreEqual(4, PurchaseInvoiceLine.Count(), 'Wrong number of Purch. Inv. Lines created for the destination account');

        // [THEN] Override values are used
        FirstDimensionValue.SetRecFilter();
        OverrideFirstDimensionValue.SetFilter(SystemId, '%1|%2', FirstDimensionValue.SystemId, OverrideFirstDimensionValue.SystemId);
        PurchaseInvoiceLine.SetRange("Dimension Set ID", CreateDimensionSetID(OverrideFirstDimensionValue));
        Assert.AreEqual(1, PurchaseInvoiceLine.Count(), 'Wrong number of Purch. Inv. Lines for the first breakdown account');
        PurchaseInvoiceLine.FindFirst();
        Assert.AreEqual(GetOverrideAmount(), PurchaseInvoiceLine."Line Amount", 'The override amount was not used');
        PostedAmount := PurchaseInvoiceLine."Line Amount";

        SecondDimensionValue.SetRecFilter();
        OverrideSecondDimensionValue.SetFilter(SystemId, '%1|%2', SecondDimensionValue.SystemId, OverrideSecondDimensionValue.SystemId);
        PurchaseInvoiceLine.SetRange("Dimension Set ID", CreateDimensionSetID(OverrideSecondDimensionValue));
        Assert.AreEqual(1, PurchaseInvoiceLine.Count(), 'Wrong number of Purch. Inv. Lines for the second breakdown account');
        PurchaseInvoiceLine.FindFirst();
        Assert.AreEqual(GetOverrideAmount(), PurchaseInvoiceLine."Line Amount", 'The override amount was not used');
        PostedAmount += PurchaseInvoiceLine."Line Amount";

        ThirdDimensionValue.SetRecFilter();
        OverrideThirdDimensionValue.SetFilter(SystemId, '%1|%2', ThirdDimensionValue.SystemId, OverrideThirdDimensionValue.SystemId);
        PurchaseInvoiceLine.SetRange("Dimension Set ID", CreateDimensionSetID(OverrideThirdDimensionValue));
        Assert.AreEqual(1, PurchaseInvoiceLine.Count(), 'Wrong number of Purch. Inv. Lines for the third breakdown account');
        PurchaseInvoiceLine.FindFirst();
        PostedAmount += PurchaseInvoiceLine."Line Amount";

        Assert.AreEqual(GetLineAmountToForceRounding(), PostedAmount, 'The rounding amount was not distributed correctly');
        Assert.IsTrue(AllocAccManualOverride.IsEmpty(), 'The manual override was not deleted');
    end;

    [Test]
    procedure PostPurchaseInvoiceWithAllocationAccountUsingSplitQuantity()
    var
        GLAccount: Record "G/L Account";
        AllocationAccount: Record "Allocation Account";
        VATPostingSetup: Record "VAT Posting Setup";
        GeneralPostingSetup: Record "General Posting Setup";
        Vendor: Record Vendor;
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        DimensionValue: array[2] of Record "Dimension Value";
        PurchInvHeader: Record "Purch. Inv. Header";
        PurchInvLine: Record "Purch. Inv. Line";
        GenPostingType: Enum "General Posting Type";
        GLAccountNo: Code[20];
    begin
        // [SCENARIO 539634] Purchase Invoice gets Posted with Allocation Account same as Inherit Parent and
        // as Breakdown Account Type equals GL Account.
        Initialize();

        // [GIVEN] Create a GL Account.
        LibraryERM.CreateGLAccount(GLAccount);

        // [GIVEN] Create a dimension that is defined as a department with two values.
        CreateDimensionsWithValues(DimensionValue);

        // [GIVEN] Create a Variable Allocation Account with Eight Distribution Lines and inherit from parent values.
        CreateVariableAllocationAccountwithEightDistributionLinesInheritFromParent(AllocationAccount, GLAccount."No.", DimensionValue);

        // [GIVEN] Create a VAT Posting Setup.
        CreateVATPostingSetup(VATPostingSetup, 0, GLAccountNo, GenPostingType);

        // [GIVEN] Create a General Posting Setup.
        CreateGeneralPostingSetup(GeneralPostingSetup, GLAccountNo, GenPostingType, VATPostingSetup);

        // [GIVEN] Create a Vendor.
        CreateVendorWithPostingGroup(Vendor, GeneralPostingSetup, VATPostingSetup);

        // [GIVEN] Create a Purchase Header.
        LibraryPurchase.CreatePurchHeader(PurchaseHeader, PurchaseHeader."Document Type"::Invoice, Vendor."No.");

        // [GIVEN] Update "Vendor Invoice No.".
        UpdatePurchInvoiceNo(PurchaseHeader);

        // [GIVEN] Create a Purchase Line and Validate "Direct Unit Cost", "Allocation Account No.".
        LibraryPurchase.CreatePurchaseLine(
            PurchaseLine,
            PurchaseHeader,
            PurchaseLine.Type::"G/L Account",
            GLAccountNo,
            LibraryRandom.RandIntInRange(6497, 6497));
        PurchaseLine.Validate("Direct Unit Cost", LibraryRandom.RandDecInDecimalRange(1.96, 1.96, 2));
        PurchaseLine.Validate("Selected Alloc. Account No.", AllocationAccount."No.");
        PurchaseLine.Modify(true);

        // [WHEN] Purchase Invoice is Posted. 
        PurchInvHeader.Get(LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, true));

        // [THEN] Line is split into 8 Lines in "Purch. Inv Line".
        PurchInvLine.SetRange("Document No.", PurchInvHeader."No.");
        Assert.RecordCount(PurchInvLine, 8);
    end;

    [Test]
    procedure PostPurchaseInvoiceWithAllocationAccountUsingFixAccountSplitAmount()
    var
        AllocationAccount: Record "Allocation Account";
        DimensionValue: array[2] of Record "Dimension Value";
        GeneralPostingSetup: Record "General Posting Setup";
        GLAccount: Record "G/L Account";
        GLEntry: Record "G/L Entry";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        PurchInvHeader: Record "Purch. Inv. Header";
        VATPostingSetup: Record "VAT Posting Setup";
        Vendor: Record Vendor;
        VendorPostingGroup: Record "Vendor Posting Group";
        GenPostingType: Enum "General Posting Type";
        GLAccountNo: Code[20];
        Quantity: Decimal;
        UnitCost: Decimal;
        LineAmount: Decimal;
    begin
        // [SCENARIO 572659] A Purchase Invoice with a G/L Account and Allocation Account generates correct 
        // allocation of the Expense and include Canada Tax in the Allocation of the Purchase Invoice Line Amount
        Initialize();

        // [GIVEN] Assign the value for quantity, unit cost and amount
        Quantity := LibraryRandom.RandIntInRange(25, 25);
        UnitCost := LibraryRandom.RandDecInDecimalRange(26.85, 26.85, 2);
        LineAmount := Quantity * UnitCost;

        // [GIVEN] Create a GL Account.
        LibraryERM.CreateGLAccount(GLAccount);

        // [GIVEN] Create a dimension that is defined as a department with two values.
        CreateDimensionsWithNineValues(DimensionValue);

        // [GIVEN] Create a fixed Allocation Account with nine Distribution Lines and inherit from parent values.
        CreateFixedAllocationAccountWithNineDistributionLinesInheritFromParent(AllocationAccount, DimensionValue);

        // [GIVEN] Create a VAT Posting Setup.
        CreateVATPostingSetup(VATPostingSetup, 0, GLAccountNo, GenPostingType);

        // [GIVEN] Create a General Posting Setup.
        CreateGeneralPostingSetup(GeneralPostingSetup, GLAccountNo, GenPostingType, VATPostingSetup);

        // [GIVEN] Create a Vendor and get Vendor Posting Group
        CreateVendorWithPostingGroup(Vendor, GeneralPostingSetup, VATPostingSetup);
        VendorPostingGroup.Get(Vendor."Vendor Posting Group");

        // [GIVEN] Create a Purchase Header.
        LibraryPurchase.CreatePurchHeader(PurchaseHeader, PurchaseHeader."Document Type"::Invoice, Vendor."No.");

        // [GIVEN] Update "Vendor Invoice No.".
        UpdatePurchInvoiceNo(PurchaseHeader);

        // [GIVEN] Create a Purchase Line and Validate "Direct Unit Cost", "Allocation Account No.".
        LibraryPurchase.CreatePurchaseLine(
            PurchaseLine,
            PurchaseHeader,
            PurchaseLine.Type::"G/L Account",
            GLAccountNo,
            Quantity);
        PurchaseLine.Validate("Direct Unit Cost", UnitCost);
        PurchaseLine.Validate("Selected Alloc. Account No.", AllocationAccount."No.");
        PurchaseLine.Modify(true);

        // [WHEN] Purchase Invoice is Posted. 
        PurchInvHeader.Get(LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, true));

        // [THEN] Verify G/L entry will be posted with correct amount.
        GLEntry.SetRange("Document No.", PurchInvHeader."No.");
        GLEntry.SetRange("G/L Account No.", VendorPostingGroup."Payables Account");
        GLEntry.FindFirst();
        Assert.AreEqual(-LineAmount, GLEntry.Amount, AmountMisMatchErr);
    end;

    [Test]
    procedure TestAllocationAccountWithPricesIncludingVAT()
    var
        FirstDestinationGLAccount: Record "G/L Account";
        SecondDestinationGLAccount: Record "G/L Account";
        AllocationAccount: Record "Allocation Account";
        GeneralPostingSetup: Record "General Posting Setup";
        VATBusinessPostingGroup: Record "VAT Business Posting Group";
        VATProductPostingGroup: array[2] of Record "VAT Product Posting Group";
        VATPostingSetup: array[2] of Record "VAT Posting Setup";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        VendorNo: Code[20];
        AllocationAmount: Decimal;
        ExpectedVATExclusiveAmount1: Decimal;
        ExpectedVATExclusiveAmount2: Decimal;
        ExpectedVATAmount1: Decimal;
        ExpectedVATAmount2: Decimal;
    begin
        // [SCENARIO 603705] Purchase Invoice with Allocation Account and Prices Incl. VAT leads to incorrect VAT and G/L Entries.
        Initialize();

        // [GIVEN] Create two destination G/L accounts with different VAT setups
        // First account with 19% VAT
        LibraryERM.FindGeneralPostingSetupInvtFull(GeneralPostingSetup);
        LibraryERM.CreateVATBusinessPostingGroup(VATBusinessPostingGroup);
        LibraryERM.CreateVATProductPostingGroup(VATProductPostingGroup[1]);
        CreateVATPostingSetupWithSalesPurchAcc(VATPostingSetup[1], VATBusinessPostingGroup.Code, VATProductPostingGroup[1].Code, VATPostingSetup[1]."VAT Calculation Type"::"Normal VAT", 19);
        FirstDestinationGLAccount.Get(
            LibraryERM.CreateGLAccountWithVATPostingSetup(VATPostingSetup[1], "General Posting Type"::Purchase));

        // Second account with 0% VAT 
        LibraryERM.CreateVATProductPostingGroup(VATProductPostingGroup[2]);
        CreateVATPostingSetupWithSalesPurchAcc(VATPostingSetup[2], VATBusinessPostingGroup.Code, VATProductPostingGroup[2].Code, VATPostingSetup[2]."VAT Calculation Type"::"Normal VAT", 0);
        SecondDestinationGLAccount.Get(
            LibraryERM.CreateGLAccountWithVATPostingSetup(VATPostingSetup[2], "General Posting Type"::Purchase));

        // [GIVEN] Create a fixed allocation account with 77% to first account (with VAT) and 23% to second account (no VAT)
        CreateFixedAllocationAccountWithTwoDistributions(AllocationAccount,
            FirstDestinationGLAccount."No.", 77, SecondDestinationGLAccount."No.", 23);

        // [GIVEN] Create a vendor and purchase invoice with "Prices Including VAT" = true
        VendorNo := LibraryPurchase.CreateVendorWithBusPostingGroups(
            GeneralPostingSetup."Gen. Bus. Posting Group", VATPostingSetup[1]."VAT Bus. Posting Group");
        LibraryPurchase.CreatePurchHeader(PurchaseHeader, PurchaseHeader."Document Type"::Invoice, VendorNo);
        PurchaseHeader.Validate("Prices Including VAT", true);
        PurchaseHeader.Modify(true);

        // [GIVEN] Create a purchase line with allocation account for €52.45 (VAT-inclusive)
        AllocationAmount := 52.45;
        LibraryPurchase.CreatePurchaseLine(PurchaseLine, PurchaseHeader, PurchaseLine.Type::"Allocation Account",
            AllocationAccount."No.", 1);
        PurchaseLine.Validate("Direct Unit Cost", AllocationAmount);
        PurchaseLine.Modify(true);

        // [WHEN] Generate allocation lines from the allocation account line
        CreateLinesFromAllocationAccountLine(PurchaseLine);

        // [THEN] Verify the generated purchase lines have correct VAT calculations
        // Expected: 77% should have VAT base of €33.94 + €6.45 VAT = €40.39 VAT-inclusive
        // Expected: 23% should have VAT base of €12.06 + €0.00 VAT = €12.06 VAT-inclusive
        ExpectedVATExclusiveAmount1 := Round(AllocationAmount * 0.77 / 1.19, 0.01); // €33.94
        ExpectedVATAmount1 := Round(ExpectedVATExclusiveAmount1 * 0.19, 0.01); // €6.45
        ExpectedVATExclusiveAmount2 := Round(AllocationAmount * 0.23, 0.01); // €12.06 (no VAT)
        ExpectedVATAmount2 := 0;

        VerifyGeneratedAllocationLines(PurchaseHeader, FirstDestinationGLAccount."No.",
            ExpectedVATExclusiveAmount1, ExpectedVATAmount1);
        VerifyGeneratedAllocationLines(PurchaseHeader, SecondDestinationGLAccount."No.",
            ExpectedVATExclusiveAmount2, ExpectedVATAmount2);
    end;

    [Test]
    procedure AllocationAccountNoCannotBeModifiedWhenStatusIsPendingApproval()
    var
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        AllocationAccount: Record "Allocation Account";
        PurchaseAllocAccMgt: Codeunit "Purchase Alloc. Acc. Mgt.";
    begin
        // [FEATURE] [AI test]
        // [SCENARIO 625938] User cannot modify Allocation Account No. when Purchase Header Status is Pending Approval
        Initialize();

        // [GIVEN] Allocation account "AA"
        AllocationAccount."No." := Format(LibraryRandom.RandText(5));
        AllocationAccount."Account Type" := AllocationAccount."Account Type"::Fixed;
        AllocationAccount.Name := Any.AlphabeticText(MaxStrLen(AllocationAccount.Name));
        AllocationAccount.Insert(true);

        // [GIVEN] Purchase Invoice "PI" with G/L account line and Status = Pending Approval
        LibraryPurchase.CreatePurchHeader(PurchaseHeader, PurchaseHeader."Document Type"::Invoice, LibraryPurchase.CreateVendorNo());
        CreatePurchaseLineWithGLAccount(PurchaseLine, PurchaseHeader);
        PurchaseHeader.Validate(Status, PurchaseHeader.Status::"Pending Approval");
        PurchaseHeader.Modify(true);

        // [WHEN] Setting Allocation Account No. on the purchase line
        PurchaseLine.Get(PurchaseLine."Document Type", PurchaseLine."Document No.", PurchaseLine."Line No.");
        PurchaseLine."Selected Alloc. Account No." := AllocationAccount."No.";
        asserterror PurchaseAllocAccMgt.VerifySelectedAllocationAccountNo(PurchaseLine);

        // [THEN] Error is raised: Status must be Open
        Assert.ExpectedTestFieldError(PurchaseHeader.FieldCaption(Status), Format(PurchaseHeader.Status::Open));
    end;

    [Test]
    procedure TestPostPurchInvoiceWithUnevenFixedAllocationDoesNotError()
    var
        DestinationGLAccount: Record "G/L Account";
        AllocationAccount: Record "Allocation Account";
        VATPostingSetup: Record "VAT Posting Setup";
        GeneralPostingSetup: Record "General Posting Setup";
        Vendor: Record Vendor;
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        PurchInvHeader: Record "Purch. Inv. Header";
        PurchInvLine: Record "Purch. Inv. Line";
        GenPostingType: Enum "General Posting Type";
        GLAccountNo: Code[20];
        PostedAmount: Decimal;
    begin
        // [FEATURE] [Allocation Account]
        // [SCENARIO 631502] Posting purchase invoice with fixed allocation account (50/35/15%) and unit cost 
        //            that causes rounding residual should not produce "line amount invalid" error
        Initialize();

        // [GIVEN] VAT Posting Setup with 0% VAT
        CreateVATPostingSetup(VATPostingSetup, 0, GLAccountNo, GenPostingType);

        // [GIVEN] General Posting Setup
        CreateGeneralPostingSetup(GeneralPostingSetup, GLAccountNo, GenPostingType, VATPostingSetup);

        // [GIVEN] Destination G/L Account "G" with 0% VAT
        DestinationGLAccount.Get(GLAccountNo);

        // [GIVEN] Vendor with matching posting groups (0% VAT)
        CreateVendorWithPostingGroup(Vendor, GeneralPostingSetup, VATPostingSetup);

        // [GIVEN] Fixed Allocation Account "AA" with three G/L distributions: 50%, 35%, 15%
        CreateFixedAllocationAccountWithThreeUnevenDistributions(AllocationAccount, DestinationGLAccount."No.");

        // [GIVEN] Purchase Invoice with Allocation Account line, Quantity = 5, Direct Unit Cost = 59.95
        LibraryPurchase.CreatePurchHeader(PurchaseHeader, PurchaseHeader."Document Type"::Invoice, Vendor."No.");
        UpdatePurchInvoiceNo(PurchaseHeader);
        LibraryPurchase.CreatePurchaseLine(PurchaseLine, PurchaseHeader, PurchaseLine.Type::"Allocation Account", AllocationAccount."No.", 5);
        PurchaseLine.Validate("Direct Unit Cost", 59.95);
        PurchaseLine.Modify(true);

        // [WHEN] Purchase Invoice is posted
        PurchInvHeader.Get(LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, true));

        // [THEN] The invoice posts successfully and total of posted line amounts equals original amount (299.75)
        PurchInvLine.SetRange("Document No.", PurchInvHeader."No.");
        PurchInvLine.SetRange("No.", DestinationGLAccount."No.");
        PurchInvLine.SetRange(Type, PurchInvLine.Type::"G/L Account");
        Assert.AreEqual(3, PurchInvLine.Count(), 'Three Purchase Invoice Lines should be created from allocation');

        PurchInvLine.FindSet();
        repeat
            PostedAmount += PurchInvLine."Line Amount";
        until PurchInvLine.Next() = 0;

        Assert.AreEqual(299.75, PostedAmount, 'Total posted amount must equal Quantity * Direct Unit Cost');
    end;

    [Test]
    procedure GeneratedAllocationLinesMatchPostedAmountsWithFineUnitAmountPrecision()
    begin
        // [FEATURE] [Allocation Account]
        // [SCENARIO 663754] With Unit-Amount Rounding Precision 0.00001, generated lines keep the original total 15 * 117.73 = 1765.95 on the document and in the posted entries
        VerifyGeneratedAllocationLinesMatchPostedAmounts(0.00001, 1765.95);
    end;

    [Test]
    procedure GeneratedAllocationLinesMatchPostedAmountsWithCoarseUnitAmountPrecision()
    begin
        // [FEATURE] [Allocation Account]
        // [SCENARIO 663754] With Unit-Amount Rounding Precision 0.01, generated lines show the amount that posting calculates from the rounded unit cost: 7 * 15 * 16.82 = 1766.10
        VerifyGeneratedAllocationLinesMatchPostedAmounts(0.01, 1766.10);
    end;

    local procedure VerifyGeneratedAllocationLinesMatchPostedAmounts(UnitAmountRoundingPrecision: Decimal; ExpectedTotalAmount: Decimal)
    var
        DestinationGLAccount: Record "G/L Account";
        AllocationAccount: Record "Allocation Account";
        VATPostingSetup: Record "VAT Posting Setup";
        GeneralPostingSetup: Record "General Posting Setup";
        Vendor: Record Vendor;
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        PurchInvHeader: Record "Purch. Inv. Header";
        PurchInvLine: Record "Purch. Inv. Line";
        GeneralLedgerSetup: Record "General Ledger Setup";
        GenPostingType: Enum "General Posting Type";
        GLAccountNo: Code[20];
    begin
        Initialize();

        // [GIVEN] VAT Posting Setup with 0% VAT, General Posting Setup and Vendor
        CreateVATPostingSetup(VATPostingSetup, 0, GLAccountNo, GenPostingType);
        CreateGeneralPostingSetup(GeneralPostingSetup, GLAccountNo, GenPostingType, VATPostingSetup);
        DestinationGLAccount.Get(GLAccountNo);
        CreateVendorWithPostingGroup(Vendor, GeneralPostingSetup, VATPostingSetup);

        // [GIVEN] Fixed Allocation Account with seven equal G/L distributions of share 14
        CreateFixedAllocationAccountWithEqualDistributions(AllocationAccount, DestinationGLAccount."No.", 7, 14);

        // [GIVEN] Unit-Amount Rounding Precision = "P"
        GeneralLedgerSetup.Get();
        GeneralLedgerSetup."Unit-Amount Rounding Precision" := UnitAmountRoundingPrecision;
        GeneralLedgerSetup.Modify();

        // [GIVEN] Purchase Invoice with Allocation Account line, Quantity = 15, Direct Unit Cost = 117.73 (Line Amount = 1765.95)
        LibraryPurchase.CreatePurchHeader(PurchaseHeader, PurchaseHeader."Document Type"::Invoice, Vendor."No.");
        UpdatePurchInvoiceNo(PurchaseHeader);
        LibraryPurchase.CreatePurchaseLine(PurchaseLine, PurchaseHeader, PurchaseLine.Type::"Allocation Account", AllocationAccount."No.", 15);
        PurchaseLine.Validate("Direct Unit Cost", 117.73);
        PurchaseLine.Modify(true);

        // [WHEN] Lines are generated from the allocation account line
        CreateLinesFromAllocationAccountLine(PurchaseLine);
        PurchaseLine.Delete();

        // [THEN] Every generated line has Line Amount = Quantity * Direct Unit Cost and the lines total the expected amount
        PurchaseLine.Reset();
        PurchaseLine.SetRange("Document Type", PurchaseHeader."Document Type");
        PurchaseLine.SetRange("Document No.", PurchaseHeader."No.");
        PurchaseLine.SetRange(Type, PurchaseLine.Type::"G/L Account");
        Assert.RecordCount(PurchaseLine, 7);
        PurchaseLine.FindSet();
        repeat
            PurchaseLine.TestField("Line Amount", Round(PurchaseLine.Quantity * PurchaseLine."Direct Unit Cost"));
        until PurchaseLine.Next() = 0;
        PurchaseLine.CalcSums("Line Amount");
        PurchaseLine.TestField("Line Amount", ExpectedTotalAmount);

        // [WHEN] Purchase Invoice is posted
        PurchInvHeader.Get(LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, true));

        // [THEN] The total posted line amount equals the document total
        PurchInvLine.SetRange("Document No.", PurchInvHeader."No.");
        PurchInvLine.SetRange(Type, PurchInvLine.Type::"G/L Account");
        PurchInvLine.CalcSums("Line Amount");
        PurchInvLine.TestField("Line Amount", ExpectedTotalAmount);
    end;

    local procedure CreateAllocationAccountwithVariableGLDistributionsAndInheritFromParent(
        var AllocationAccount: Record "Allocation Account";
        FirstDimensionValue: Record "Dimension Value";
        SecondDimensionValue: Record "Dimension Value";
        ThirdDimensionValue: Record "Dimension Value";
        FirstBreakdownGLAccount: Record "G/L Account";
        SecondBreakdownGLAccount: Record "G/L Account";
        ThirdBreakdownGLAccount: Record "G/L Account"
    )
    var
        AllocationAccountPage: TestPage "Allocation Account";
        VariableAllocationAccountCode: Code[20];
    begin
        VariableAllocationAccountCode := CreateAllocationAccountWithVariableDistribution(AllocationAccountPage);
        AddInheritFromParentForVariableDistribution(AllocationAccountPage);
        AddGLBreakdownAccountForVariableDistribution(AllocationAccountPage, FirstBreakdownGLAccount);
        SetDimensionToCurrentVariableLine(AllocationAccountPage, FirstDimensionValue);

        AllocationAccountPage.VariableAccountDistribution.New();
        AddInheritFromParentForVariableDistribution(AllocationAccountPage);
        AddGLBreakdownAccountForVariableDistribution(AllocationAccountPage, SecondBreakdownGLAccount);
        SetDimensionToCurrentVariableLine(AllocationAccountPage, SecondDimensionValue);

        AllocationAccountPage.VariableAccountDistribution.New();
        AddInheritFromParentForVariableDistribution(AllocationAccountPage);
        AddGLBreakdownAccountForVariableDistribution(AllocationAccountPage, ThirdBreakdownGLAccount);
        SetDimensionToCurrentVariableLine(AllocationAccountPage, ThirdDimensionValue);
        AllocationAccountPage.Close();

        AllocationAccount.Get(VariableAllocationAccountCode);
    end;

    local procedure AddInheritFromParentForVariableDistribution(var AllocationAccountPage: TestPage "Allocation Account")
    var
        DummyAllocAccountDistribution: Record "Alloc. Account Distribution";
    begin
        AllocationAccountPage.VariableAccountDistribution."Destination Account Type".SetValue(DummyAllocAccountDistribution."Destination Account Type"::"Inherit from Parent");
    end;

    local procedure CreatePurchaseInvoiceWithInheritFromParent(GLAccountNo: Code[20]; SelectedAlloctationAccountNo: Code[20]; var PurchaseInvoice: TestPage "Purchase Invoice"; var PurchaseHeader: Record "Purchase Header")
    var
        DummyPurchaseLine: Record "Purchase Line";
        FirstLineTotal, LineAmount : Decimal;
    begin
        LibraryPurchase.CreatePurchaseInvoice(PurchaseHeader);
        PurchaseInvoice.OpenEdit();
        PurchaseInvoice.GoToRecord(PurchaseHeader);
        Evaluate(FirstLineTotal, PurchaseInvoice.PurchLines."Total Amount Incl. VAT".Value);
        PurchaseInvoice.PurchLines.New();
        PurchaseInvoice.PurchLines.Type.SetValue(DummyPurchaseLine.Type::"G/L Account");
        PurchaseInvoice.PurchLines."No.".SetValue(GLAccountNo);
        PurchaseInvoice.PurchLines.Quantity.SetValue(1);
        PurchaseInvoice.PurchLines."Direct Unit Cost".SetValue(GetLineAmountToForceRounding());
        PurchaseInvoice.PurchLines."Allocation Account No.".SetValue(SelectedAlloctationAccountNo);
        Evaluate(LineAmount, PurchaseInvoice.PurchLines."Line Amount".Value);
        PurchaseInvoice."Check Total".SetValue(FirstLineTotal + ReturnTotalForAllocationAccount(SelectedAlloctationAccountNo, LineAmount));
    end;

    local procedure CreatePurchaseInvoice(AccountNo: Code[20]; var PurchaseInvoice: TestPage "Purchase Invoice"; var PurchaseHeader: Record "Purchase Header")
    var
        DummyPurchaseLine: Record "Purchase Line";
        FirstLineTotal, LineAmount : Decimal;
    begin
        LibraryPurchase.CreatePurchaseInvoice(PurchaseHeader);
        PurchaseInvoice.OpenEdit();
        PurchaseInvoice.GoToRecord(PurchaseHeader);
        Evaluate(FirstLineTotal, PurchaseInvoice.PurchLines."Total Amount Incl. VAT".Value);
        PurchaseInvoice.PurchLines.New();
        PurchaseInvoice.PurchLines.Type.SetValue(DummyPurchaseLine.Type::"Allocation Account");
        PurchaseInvoice.PurchLines."No.".SetValue(AccountNo);
        PurchaseInvoice.PurchLines.Quantity.SetValue(1);
        PurchaseInvoice.PurchLines."Direct Unit Cost".SetValue(GetLineAmountToForceRounding());
        Evaluate(LineAmount, PurchaseInvoice.PurchLines."Line Amount".Value);
        PurchaseInvoice."Check Total".SetValue(FirstLineTotal + ReturnTotalForAllocationAccount(AccountNo, LineAmount));
    end;

    local procedure UpdateCheckTotal(AccountNo: Code[20]; var PurchaseInvoice: TestPage "Purchase Invoice"; var PurchaseHeader: Record "Purchase Header"; LineAmount: Decimal)
    var
        DummyPurchaseLine: Record "Purchase Line";
        FirstLineTotal: Decimal;
    begin
        DummyPurchaseLine.SetRange("Document Type", PurchaseHeader."Document Type");
        DummyPurchaseLine.SetRange("Document No.", PurchaseHeader."No.");
        DummyPurchaseLine.SetRange(Type, DummyPurchaseLine.Type::Item);
        if DummyPurchaseLine.FindFirst() then
            FirstLineTotal := DummyPurchaseLine."Amount Including VAT";
        PurchaseInvoice."Check Total".SetValue(FirstLineTotal + ReturnTotalForAllocationAccount(AccountNo, LineAmount));
    end;

    local procedure ReturnTotalForAllocationAccount(AccountNo: Code[20]; Amount: Decimal) AmountWithVAT: Decimal
    var
        AllocAccountDistribution: Record "Alloc. Account Distribution";
        GLAccount: Record "G/L Account";
        VATPostingSetup: Record "VAT Posting Setup";
        VatPercent: Decimal;
    begin
        AllocAccountDistribution.SetRange("Allocation Account No.", AccountNo);
        if AllocAccountDistribution.FindSet() then
            repeat
                if AllocAccountDistribution."Destination Account Type" = AllocAccountDistribution."Destination Account Type"::"G/L Account" then
                    AccountNo := AllocAccountDistribution."Destination Account Number"
                else
                    AccountNo := AllocAccountDistribution."Breakdown Account Number";
                if GLAccount.Get(AccountNo) then begin
                    VatPercent := 0;
                    if VATPostingSetup.Get(GLAccount."VAT Bus. Posting Group", GLAccount."VAT Prod. Posting Group") then
                        VatPercent := VATPostingSetup."VAT %";

                    AmountWithVAT += Round(AllocAccountDistribution.Percent / 100 * Amount * (1 + VatPercent / 100), 0.00001);
                end;
            until AllocAccountDistribution.Next() = 0;
        AmountWithVAT := Round(AmountWithVAT, 0.01, '<');
    end;

    local procedure GetLineAmountToForceRounding(): Decimal
    begin
        exit(1025.27)
    end;

    local procedure CreateAllocationAccountwithFixedGLDistributions(
       var AllocationAccount: Record "Allocation Account";
       FirstDimensionValue: Record "Dimension Value";
       SecondDimensionValue: Record "Dimension Value";
       ThirdDimensionValue: Record "Dimension Value";
       DestinationGLAccount: Record "G/L Account"
   )
    var
        AllocationAccountPage: TestPage "Allocation Account";
        FixedAllocationAccountCode: Code[20];
    begin
        FixedAllocationAccountCode := CreateAllocationAccountWithFixedDistribution(AllocationAccountPage);
        AddGLDestinationAccountForFixedDistribution(AllocationAccountPage, DestinationGLAccount);
        AllocationAccountPage.FixedAccountDistribution.Share.SetValue(100);
        SetDimensionToCurrentFixedLine(AllocationAccountPage, FirstDimensionValue);

        AllocationAccountPage.FixedAccountDistribution.New();
        AddGLDestinationAccountForFixedDistribution(AllocationAccountPage, DestinationGLAccount);
        AllocationAccountPage.FixedAccountDistribution.Share.SetValue(200);
        SetDimensionToCurrentFixedLine(AllocationAccountPage, SecondDimensionValue);

        AllocationAccountPage.FixedAccountDistribution.New();
        AddGLDestinationAccountForFixedDistribution(AllocationAccountPage, DestinationGLAccount);
        AllocationAccountPage.FixedAccountDistribution.Share.SetValue(300);
        SetDimensionToCurrentFixedLine(AllocationAccountPage, ThirdDimensionValue);
        AllocationAccountPage.Close();

        AllocationAccount.Get(FixedAllocationAccountCode);
    end;

    local procedure CreateAllocationAccountwithVariableGLDistributions(
        var AllocationAccount: Record "Allocation Account";
        FirstDimensionValue: Record "Dimension Value";
        SecondDimensionValue: Record "Dimension Value";
        ThirdDimensionValue: Record "Dimension Value";
        DestinationGLAccount: Record "G/L Account";
        FirstBreakdownGLAccount: Record "G/L Account";
        SecondBreakdownGLAccount: Record "G/L Account";
        ThirdBreakdownGLAccount: Record "G/L Account"
    )
    var
        AllocationAccountPage: TestPage "Allocation Account";
        VariableAllocationAccountCode: Code[20];
    begin
        VariableAllocationAccountCode := CreateAllocationAccountWithVariableDistribution(AllocationAccountPage);
        AddGLDestinationAccountForVariableDistribution(AllocationAccountPage, DestinationGLAccount);
        AddGLBreakdownAccountForVariableDistribution(AllocationAccountPage, FirstBreakdownGLAccount);
        SetDimensionToCurrentVariableLine(AllocationAccountPage, FirstDimensionValue);

        AllocationAccountPage.VariableAccountDistribution.New();
        AddGLDestinationAccountForVariableDistribution(AllocationAccountPage, DestinationGLAccount);
        AddGLBreakdownAccountForVariableDistribution(AllocationAccountPage, SecondBreakdownGLAccount);
        SetDimensionToCurrentVariableLine(AllocationAccountPage, SecondDimensionValue);

        AllocationAccountPage.VariableAccountDistribution.New();
        AddGLDestinationAccountForVariableDistribution(AllocationAccountPage, DestinationGLAccount);
        AddGLBreakdownAccountForVariableDistribution(AllocationAccountPage, ThirdBreakdownGLAccount);
        SetDimensionToCurrentVariableLine(AllocationAccountPage, ThirdDimensionValue);
        AllocationAccountPage.Close();

        AllocationAccount.Get(VariableAllocationAccountCode);
    end;

    local procedure AddGLDestinationAccountForVariableDistribution(var AllocationAccountPage: TestPage "Allocation Account"; var GLAccount: Record "G/L Account")
    var
        DummyAllocAccountDistribution: Record "Alloc. Account Distribution";
    begin
        if GLAccount."No." = '' then
            GLAccount.Get(LibraryERM.CreateGLAccountWithPurchSetup());

        AllocationAccountPage.VariableAccountDistribution."Destination Account Type".SetValue(DummyAllocAccountDistribution."Destination Account Type"::"G/L Account");
        AllocationAccountPage.VariableAccountDistribution."Destination Account Number".SetValue(GLAccount."No.");
    end;

    local procedure CreateAllocationAccountWithVariableDistribution(var AllocationAccountPage: TestPage "Allocation Account"): Code[20]
    var
        DummyAllocationAccount: Record "Allocation Account";
        AllocationAccountNo: Code[20];
    begin
        AllocationAccountPage.OpenNew();
#pragma warning disable AA0139
        AllocationAccountNo := Any.AlphanumericText(MaxStrLen(DummyAllocationAccount."No."));
#pragma warning restore AA0139

        AllocationAccountPage."No.".SetValue(AllocationAccountNo);
        AllocationAccountPage."Account Type".SetValue(DummyAllocationAccount."Account Type"::Variable);
        AllocationAccountPage.Name.SetValue(Any.AlphabeticText(MaxStrLen(DummyAllocationAccount.Name)));
        exit(AllocationAccountNo);
    end;

    local procedure CreateAllocationAccountWithFixedDistribution(var AllocationAccountPage: TestPage "Allocation Account"): Code[20]
    var
        DummyAllocationAccount: Record "Allocation Account";
        AllocationAccountNo: Code[20];
    begin
        AllocationAccountPage.OpenNew();
#pragma warning disable AA0139
        AllocationAccountNo := Any.AlphanumericText(MaxStrLen(DummyAllocationAccount."No."));
#pragma warning restore AA0139

        AllocationAccountPage."No.".SetValue(AllocationAccountNo);
        AllocationAccountPage."Account Type".SetValue(DummyAllocationAccount."Account Type"::Fixed);
        AllocationAccountPage.Name.SetValue(Any.AlphabeticText(MaxStrLen(DummyAllocationAccount.Name)));
        exit(AllocationAccountNo);
    end;

    local procedure AddGLDestinationAccountForFixedDistribution(var AllocationAccountPage: TestPage "Allocation Account"; var GLAccount: Record "G/L Account")
    var
        DummyAllocAccountDistribution: Record "Alloc. Account Distribution";
    begin
        if GLAccount."No." = '' then
            GLAccount.Get(LibraryERM.CreateGLAccountWithPurchSetup());

        AllocationAccountPage.FixedAccountDistribution."Destination Account Type".SetValue(DummyAllocAccountDistribution."Destination Account Type"::"G/L Account");
        AllocationAccountPage.FixedAccountDistribution."Destination Account Number".SetValue(GLAccount."No.");
    end;

    local procedure SetDimensionToCurrentFixedLine(var AllocationAcccount: TestPage "Allocation Account"; var DimensionValue: Record "Dimension Value")
    begin
        LibraryVariableStorage.Enqueue(DimensionValue.SystemId);
        AllocationAcccount.FixedAccountDistribution.Dimensions.Invoke();
    end;

    local procedure AddGLBreakdownAccountForVariableDistribution(var AllocationAccountPage: TestPage "Allocation Account"; var GLAccount: Record "G/L Account")
    var
        DummyAllocAccountDistribution: Record "Alloc. Account Distribution";
    begin
        AllocationAccountPage.VariableAccountDistribution."Breakdown Account Type".SetValue(DummyAllocAccountDistribution."Breakdown Account Type"::"G/L Account");
        AllocationAccountPage.VariableAccountDistribution."Breakdown Account Number".SetValue(GLAccount."No.");
    end;

    local procedure VerifyPurchaseLineAmount(var PurchaseInvoiceLine: Record "Purch. Inv. Line"; ExpectedAmount: Decimal; Division: Integer)
    begin
        Assert.IsTrue((ExpectedAmount / Division + 0.01) >= PurchaseInvoiceLine."Line Amount", 'The Line amount is too high');
        Assert.IsTrue((ExpectedAmount / Division - 0.01) <= PurchaseInvoiceLine."Line Amount", 'The Line amount is too low');
    end;

    local procedure CreateBreakdownAccountsWithBalances(var FirstBreakdownGLAccount: Record "G/L Account"; var SecondBreakdownGLAccount: Record "G/L Account"; var ThirdBreakdownGLAccount: Record "G/L Account")
    begin
        FirstBreakdownGLAccount.Get(LibraryERM.CreateGLAccountWithPurchSetup());
        CreateBalanceForGLAccount(100, FirstBreakdownGLAccount, 0);

        SecondBreakdownGLAccount.Get(LibraryERM.CreateGLAccountWithPurchSetup());
        CreateBalanceForGLAccount(200, SecondBreakdownGLAccount, 0);

        ThirdBreakdownGLAccount.Get(LibraryERM.CreateGLAccountWithPurchSetup());
        CreateBalanceForGLAccount(300, ThirdBreakdownGLAccount, 0);
    end;

    local procedure CreateBalanceForGLAccount(Balance: Decimal; var GLAccount: Record "G/L Account"; DimensionSetID: Integer)
    var
        GenJournalLine: Record "Gen. Journal Line";
    begin
        LibraryJournals.CreateGenJournalLineWithBatch(
          GenJournalLine, GenJournalLine."Document Type"::" ", GenJournalLine."Account Type"::"G/L Account",
          GLAccount."No.", Balance);
        GenJournalLine.Validate("Posting Date", WorkDate());
        GenJournalLine.Validate("Dimension Set ID", DimensionSetID);
        GenJournalLine.Modify(true);
        LibraryERM.PostGeneralJnlLine(GenJournalLine);
    end;

    local procedure CreateDimensionSetID(var DimensionValue: Record "Dimension Value"): Integer
    var
        DimSetID: Integer;
    begin
        DimensionValue.FindSet();

        repeat
            DimSetID := LibraryDimension.CreateDimSet(DimSetID, DimensionValue."Dimension Code", DimensionValue.Code);
        until DimensionValue.Next() = 0;

        exit(DimSetID);
    end;

    local procedure SetDimensionToCurrentVariableLine(var AllocationAcccount: TestPage "Allocation Account"; var DimensionValue: Record "Dimension Value")
    begin
        LibraryVariableStorage.Enqueue(DimensionValue.SystemId);
        AllocationAcccount.VariableAccountDistribution.Dimensions.Invoke();
    end;

    local procedure CreateDimensionsWithValues(var FirstDimensionValue: Record "Dimension Value"; var SecondDimensionValue: Record "Dimension Value"; var ThirdDimensionValue: Record "Dimension Value")
    var
        Dimension: Record Dimension;
    begin
        LibraryDimension.CreateDimension(Dimension);
        LibraryDimension.CreateDimensionValue(FirstDimensionValue, Dimension.Code);
        LibraryDimension.CreateDimensionValue(SecondDimensionValue, Dimension.Code);
        LibraryDimension.CreateDimensionValue(ThirdDimensionValue, Dimension.Code);
    end;

    local procedure GetOverrideAmount(): Decimal
    begin
        exit(100.11);
    end;

    local procedure GetOverrideQuantity(): Decimal
    begin
        exit(0.33);
    end;

    local procedure CreateDimensionsWithValues(var DimensionValue: array[2] of Record "Dimension Value")
    var
        Dimension: Record Dimension;
    begin
        LibraryDimension.CreateDimension(Dimension);
        LibraryDimension.CreateDimensionValue(DimensionValue[1], Dimension.Code);
        LibraryDimension.CreateDimensionValue(DimensionValue[2], Dimension.Code);
    end;

    local procedure CreateVariableAllocationAccountwithEightDistributionLinesInheritFromParent(
        var AllocationAccount: Record "Allocation Account";
        BreakdownAccountNumber: Code[20];
        DimensionValue: array[2] of Record "Dimension Value")
    var
        VariableAllocationAccountCode: Code[20];
        i: Integer;
    begin
        VariableAllocationAccountCode := CreateAllocationAccountWithVariableDistribution();

        CreateAllocationAccountDistributionLineInheritFromParent(
            VariableAllocationAccountCode,
            BreakdownAccountNumber,
            DimensionValue[1].Code);
        CreateAllocationAccountDistributionLineInheritFromParent(
            VariableAllocationAccountCode,
            BreakdownAccountNumber,
            DimensionValue[2].Code);

        for i := 1 to 6 do
            CreateAllocationAccountDistributionLineInheritFromParent(
                VariableAllocationAccountCode,
                BreakdownAccountNumber, '');

        AllocationAccount.Get(VariableAllocationAccountCode);
    end;

    local procedure CreateAllocationAccountWithVariableDistribution(): Code[20]
    var
        AllocationAccount: Record "Allocation Account";
    begin
        AllocationAccount."No." := Format(LibraryRandom.RandText(5));
        AllocationAccount."Account Type" := AllocationAccount."Account Type"::Variable;
        AllocationAccount.Name := Format(LibraryRandom.RandText(10));
        AllocationAccount."Document Lines Split" := AllocationAccount."Document Lines Split"::"Split Quantity";
        AllocationAccount.Insert(true);
        exit(AllocationAccount."No.");
    end;

    local procedure CreateAllocationAccountDistributionLineInheritFromParent(AllocationAccountNo: Code[20]; BreakdownAccountNumber: Code[20]; DimensionValueCode: Code[20])
    var
        AllocAccountDistribution: Record "Alloc. Account Distribution";
    begin
        AllocAccountDistribution."Allocation Account No." := AllocationAccountNo;
        AllocAccountDistribution."Line No." := LibraryUtility.GetNewRecNo(AllocAccountDistribution, AllocAccountDistribution.FieldNo("Line No."));
        AllocAccountDistribution.Validate("Account Type", AllocAccountDistribution."Account Type"::Variable);
        AllocAccountDistribution.Validate("Destination Account Type", AllocAccountDistribution."Destination Account Type"::"Inherit from Parent");
        AllocAccountDistribution.Validate("Breakdown Account Type", AllocAccountDistribution."Breakdown Account Type"::"G/L Account");
        AllocAccountDistribution.Validate("Breakdown Account Number", BreakdownAccountNumber);
        AllocAccountDistribution.Validate("Calculation Period", AllocAccountDistribution."Calculation Period"::Month);
        AllocAccountDistribution.Validate("Dimension 1 Filter", DimensionValueCode);
        AllocAccountDistribution.Insert(true);
    end;

    local procedure CreateVATPostingSetup(
        var VATPostingSetup: Record "VAT Posting Setup";
        VATRate: Decimal;
        var GLAccountNo: Code[20];
        GenPostingType: Enum "General Posting Type")
    begin
        LibraryERM.CreateVATPostingSetupWithAccounts(VATPostingSetup, VATPostingSetup."VAT Calculation Type"::"Normal VAT", VATRate);
        GLAccountNo := LibraryERM.CreateGLAccountWithVATPostingSetup(VATPostingSetup, GenPostingType::Purchase);
    end;

    local procedure CreateGeneralPostingSetup(
        var GeneralPostingSetup: Record "General Posting Setup";
        GLAccountNo: Code[20];
        GenPostingType: Enum "General Posting Type";
        VATPostingSetup: Record "VAT Posting Setup")
    var
        GLAccount: Record "G/L Account";
    begin
        GLAccount.Get(GLAccountNo);
        LibraryERM.CreateGeneralPostingSetupInvt(GeneralPostingSetup);
        LibraryERM.UpdateGLAccountWithPostingSetup(GLAccount, GenPostingType, GeneralPostingSetup, VATPostingSetup);
    end;

    local procedure CreateVendorWithPostingGroup(
        var Vendor: Record Vendor;
        var GeneralPostingSetup: Record "General Posting Setup";
        var VATPostingSetup: Record "VAT Posting Setup")
    begin
        Vendor.Get(
            LibraryPurchase.CreateVendorWithBusPostingGroups(
                GeneralPostingSetup."Gen. Bus. Posting Group", VATPostingSetup."VAT Bus. Posting Group"));
    end;

    local procedure UpdatePurchInvoiceNo(var PurchaseHeader: Record "Purchase Header")
    begin
        PurchaseHeader.Validate("Vendor Invoice No.", LibraryUtility.GenerateGUID());
        PurchaseHeader.Modify(true);
    end;

    local procedure CreatePurchaseLineWithGLAccount(var PurchaseLine: Record "Purchase Line"; var PurchaseHeader: Record "Purchase Header")
    var
        GLAccount: Record "G/L Account";
    begin
        GLAccount.Get(LibraryERM.CreateGLAccountWithPurchSetup());
        LibraryPurchase.CreatePurchaseLine(PurchaseLine, PurchaseHeader, PurchaseLine.Type::"G/L Account", GLAccount."No.", 1);
        PurchaseLine.Validate("Direct Unit Cost", LibraryRandom.RandDecInRange(100, 500, 2));
        PurchaseLine.Modify(true);
    end;

    [ModalPageHandler]
    procedure HandleEditDimensionSetEntriesPage(var EditDimensionSetEntriesPage: TestPage "Edit Dimension Set Entries")
    var
        DimensionValue: Record "Dimension Value";
        DimensionValueSystemId: Text;
    begin
        DimensionValueSystemId := LibraryVariableStorage.DequeueText();
        DimensionValue.GetBySystemId(DimensionValueSystemId);
        EditDimensionSetEntriesPage.New();
        EditDimensionSetEntriesPage."Dimension Code".SetValue(DimensionValue."Dimension Code");
        EditDimensionSetEntriesPage.DimensionValueCode.SetValue(DimensionValue.Code);
        EditDimensionSetEntriesPage.OK().Invoke();
    end;

    local procedure CreateFixedAllocationAccountwithNineDistributionLinesInheritFromParent(var AllocationAccount: Record "Allocation Account"; DimensionValue: array[9] of Record "Dimension Value")
    var
        FixedAllocationAccountCode: Code[20];
        i: Integer;
    begin
        FixedAllocationAccountCode := CreateAllocationAccountWithFixedDistribution();

        for i := 1 to ArrayLen(DimensionValue) do
            CreateAllocationAccountDistributionLineInheritFromParent(FixedAllocationAccountCode, '', '');

        AllocationAccount.Get(FixedAllocationAccountCode);
    end;

    local procedure CreateAllocationAccountWithFixedDistribution(): Code[20]
    var
        AllocationAccount: Record "Allocation Account";
    begin
        AllocationAccount."No." := Format(LibraryRandom.RandText(5));
        AllocationAccount."Account Type" := AllocationAccount."Account Type"::Fixed;
        AllocationAccount.Name := Format(LibraryRandom.RandText(10));
        AllocationAccount."Document Lines Split" := AllocationAccount."Document Lines Split"::"Split Amount";
        AllocationAccount.Insert(true);
        exit(AllocationAccount."No.");
    end;

    local procedure CreateDimensionsWithNineValues(var DimensionValue: array[9] of Record "Dimension Value")
    var
        Dimension: Record Dimension;
        i: Integer;
    begin
        LibraryDimension.CreateDimension(Dimension);

        for i := 1 to ArrayLen(DimensionValue) do
            LibraryDimension.CreateDimensionValue(DimensionValue[i], Dimension.Code);
    end;

    [ConfirmHandler]
    [Scope('OnPrem')]
    procedure ConfirmHandlerTrue(QuestionText: Text[1024]; var Relpy: Boolean)
    begin
        Relpy := true;
    end;

    [MessageHandler]
    [Scope('OnPrem')]
    procedure MessageHandler(Message: Text[1024])
    begin
    end;

    [ModalPageHandler]
    [Scope('OnPrem')]
    procedure OverrideGLDistributions(var RedistributeAccAllocations: TestPage "Redistribute Acc. Allocations")
    var
        TotalAmount: Decimal;
    begin
        TotalAmount := LibraryVariableStorage.DequeueDecimal();

        RedistributeAccAllocations.First();
        RedistributeAccAllocations.Amount.SetValue(GetOverrideAmount());
        TotalAmount -= GetOverrideAmount();

        RedistributeAccAllocations.Dimensions.Invoke();

        RedistributeAccAllocations.Next();
        RedistributeAccAllocations.Amount.SetValue(GetOverrideAmount());
        TotalAmount -= GetOverrideAmount();

        RedistributeAccAllocations.Dimensions.Invoke();

        RedistributeAccAllocations.Next();
        RedistributeAccAllocations.Amount.SetValue(TotalAmount);
        RedistributeAccAllocations.Dimensions.Invoke();
    end;

    [ModalPageHandler]
    [Scope('OnPrem')]
    procedure OverrideGLDistributionsPerQuantity(var RedistributeAccAllocations: TestPage "Redistribute Acc. Allocations")
    begin
        RedistributeAccAllocations.First();
        RedistributeAccAllocations.Quantity.SetValue(GetOverrideQuantity());

        RedistributeAccAllocations.Dimensions.Invoke();

        RedistributeAccAllocations.Next();
        RedistributeAccAllocations.Quantity.SetValue(GetOverrideQuantity());

        RedistributeAccAllocations.Dimensions.Invoke();

        RedistributeAccAllocations.Next();
        RedistributeAccAllocations.Quantity.SetValue(1 - GetOverrideQuantity() * 2);
        RedistributeAccAllocations.Dimensions.Invoke();
    end;

    local procedure CreateVATPostingSetupWithSalesPurchAcc(var VATPostingSetup: Record "VAT Posting Setup"; VATBusinessPostingGroup: Code[20]; VATProductPostingGroup: Code[20]; VATCalculationType: Enum "Tax Calculation Type"; VATRate: Decimal)
    begin
        LibraryERM.CreateVATPostingSetup(VATPostingSetup, VATBusinessPostingGroup, VATProductPostingGroup);
        VATPostingSetup.Validate("VAT Calculation Type", VATCalculationType);
        VATPostingSetup.Validate("VAT %", VATRate);
        VATPostingSetup.Validate("Sales VAT Account", LibraryERM.CreateGLAccountNo());
        VATPostingSetup.Validate("Purchase VAT Account", LibraryERM.CreateGLAccountNo());
    end;

    local procedure CreateFixedAllocationAccountWithTwoDistributions(var AllocationAccount: Record "Allocation Account"; FirstAccountNo: Code[20]; FirstPercentage: Decimal; SecondAccountNo: Code[20]; SecondPercentage: Decimal)
    var
        AllocAccountDistribution: Record "Alloc. Account Distribution";
    begin
        // Create allocation account like the existing tests do
        AllocationAccount."No." := Format(LibraryRandom.RandText(5));
        AllocationAccount."Account Type" := AllocationAccount."Account Type"::Fixed;
        AllocationAccount."Document Lines Split" := AllocationAccount."Document Lines Split"::"Split Amount";
        AllocationAccount.Name := Any.AlphabeticText(MaxStrLen(AllocationAccount.Name));
        AllocationAccount.Insert(true);

        // Create first distribution line
        AllocAccountDistribution."Allocation Account No." := AllocationAccount."No.";
        AllocAccountDistribution."Line No." := 10000;
        AllocAccountDistribution."Destination Account Type" := AllocAccountDistribution."Destination Account Type"::"G/L Account";
        AllocAccountDistribution."Destination Account Number" := FirstAccountNo;
        AllocAccountDistribution.Share := FirstPercentage;
        AllocAccountDistribution.Insert(true);

        // Create second distribution line
        Clear(AllocAccountDistribution);
        AllocAccountDistribution."Allocation Account No." := AllocationAccount."No.";
        AllocAccountDistribution."Line No." := 20000;
        AllocAccountDistribution."Destination Account Type" := AllocAccountDistribution."Destination Account Type"::"G/L Account";
        AllocAccountDistribution."Destination Account Number" := SecondAccountNo;
        AllocAccountDistribution.Share := SecondPercentage;
        AllocAccountDistribution.Insert(true);
    end;

    local procedure CreateLinesFromAllocationAccountLine(var AllocationAccountPurchaseLine: Record "Purchase Line")
    var
        PurchaseAllocAccMgt: Codeunit "Purchase Alloc. Acc. Mgt.";
    begin
        PurchaseAllocAccMgt.CreateLinesFromAllocationAccountLine(AllocationAccountPurchaseLine);
    end;

    local procedure VerifyGeneratedAllocationLines(var PurchaseHeader: Record "Purchase Header"; AccountNo: Code[20]; ExpectedAmount: Decimal; ExpectedVATAmount: Decimal)
    var
        PurchaseLine: Record "Purchase Line";
        ExpectedAmountIncludingVAT: Decimal;
    begin
        PurchaseLine.SetRange("Document Type", PurchaseHeader."Document Type");
        PurchaseLine.SetRange("Document No.", PurchaseHeader."No.");
        PurchaseLine.SetRange("No.", AccountNo);
        PurchaseLine.SetRange(Type, PurchaseLine.Type::"G/L Account");
        Assert.RecordIsNotEmpty(PurchaseLine);
        PurchaseLine.FindFirst();

        ExpectedAmountIncludingVAT := ExpectedAmount + ExpectedVATAmount;

        // Verify VAT-exclusive amount (Line Amount)
        Assert.AreNearlyEqual(ExpectedAmountIncludingVAT, PurchaseLine."Line Amount", 0.01,
            StrSubstNo('Line Amount should be %1 but was %2 for account %3', ExpectedAmount, PurchaseLine."Line Amount", AccountNo));

        // Verify VAT-inclusive amount
        Assert.AreNearlyEqual(ExpectedAmountIncludingVAT, PurchaseLine."Amount Including VAT", 0.01,
            StrSubstNo('Amount Including VAT should be %1 but was %2 for account %3', ExpectedAmountIncludingVAT, PurchaseLine."Amount Including VAT", AccountNo));
    end;

    local procedure CreateFixedAllocationAccountWithThreeUnevenDistributions(var AllocationAccount: Record "Allocation Account"; DestinationAccountNo: Code[20])
    var
        AllocAccountDistribution: Record "Alloc. Account Distribution";
    begin
        AllocationAccount."No." := Format(LibraryRandom.RandText(5));
        AllocationAccount."Account Type" := AllocationAccount."Account Type"::Fixed;
        AllocationAccount."Document Lines Split" := AllocationAccount."Document Lines Split"::"Split Amount";
        AllocationAccount.Name := Any.AlphabeticText(MaxStrLen(AllocationAccount.Name));
        AllocationAccount.Insert(true);

        AllocAccountDistribution."Allocation Account No." := AllocationAccount."No.";
        AllocAccountDistribution."Line No." := 10000;
        AllocAccountDistribution."Destination Account Type" := AllocAccountDistribution."Destination Account Type"::"G/L Account";
        AllocAccountDistribution."Destination Account Number" := DestinationAccountNo;
        AllocAccountDistribution.Share := 50;
        AllocAccountDistribution.Insert(true);

        Clear(AllocAccountDistribution);
        AllocAccountDistribution."Allocation Account No." := AllocationAccount."No.";
        AllocAccountDistribution."Line No." := 20000;
        AllocAccountDistribution."Destination Account Type" := AllocAccountDistribution."Destination Account Type"::"G/L Account";
        AllocAccountDistribution."Destination Account Number" := DestinationAccountNo;
        AllocAccountDistribution.Share := 35;
        AllocAccountDistribution.Insert(true);

        Clear(AllocAccountDistribution);
        AllocAccountDistribution."Allocation Account No." := AllocationAccount."No.";
        AllocAccountDistribution."Line No." := 30000;
        AllocAccountDistribution."Destination Account Type" := AllocAccountDistribution."Destination Account Type"::"G/L Account";
        AllocAccountDistribution."Destination Account Number" := DestinationAccountNo;
        AllocAccountDistribution.Share := 15;
        AllocAccountDistribution.Insert(true);
    end;

    local procedure CreateFixedAllocationAccountWithEqualDistributions(var AllocationAccount: Record "Allocation Account"; DestinationAccountNo: Code[20]; NumberOfDistributions: Integer; Share: Decimal)
    var
        AllocAccountDistribution: Record "Alloc. Account Distribution";
        i: Integer;
    begin
        AllocationAccount."No." := Format(LibraryRandom.RandText(5));
        AllocationAccount."Account Type" := AllocationAccount."Account Type"::Fixed;
        AllocationAccount."Document Lines Split" := AllocationAccount."Document Lines Split"::"Split Amount";
        AllocationAccount.Name := CopyStr(Any.AlphabeticText(MaxStrLen(AllocationAccount.Name)), 1, MaxStrLen(AllocationAccount.Name));
        AllocationAccount.Insert(true);

        for i := 1 to NumberOfDistributions do begin
            Clear(AllocAccountDistribution);
            AllocAccountDistribution."Allocation Account No." := AllocationAccount."No.";
            AllocAccountDistribution."Line No." := i * 10000;
            AllocAccountDistribution."Destination Account Type" := AllocAccountDistribution."Destination Account Type"::"G/L Account";
            AllocAccountDistribution."Destination Account Number" := DestinationAccountNo;
            AllocAccountDistribution.Share := Share;
            AllocAccountDistribution.Insert(true);
        end;
    end;

    local procedure CreateFixedAllocationAccountWithThreeInheritFromParentDistributions(var AllocationAccount: Record "Allocation Account")
    var
        AllocAccountDistribution: Record "Alloc. Account Distribution";
    begin
        AllocationAccount."No." := Format(LibraryRandom.RandText(5));
        AllocationAccount."Account Type" := AllocationAccount."Account Type"::Fixed;
        AllocationAccount."Document Lines Split" := AllocationAccount."Document Lines Split"::"Split Amount";
        AllocationAccount.Name := Any.AlphabeticText(MaxStrLen(AllocationAccount.Name));
        AllocationAccount.Insert(true);

        AllocAccountDistribution."Allocation Account No." := AllocationAccount."No.";
        AllocAccountDistribution."Line No." := 10000;
        AllocAccountDistribution."Destination Account Type" := AllocAccountDistribution."Destination Account Type"::"Inherit from Parent";
        AllocAccountDistribution.Share := 33;
        AllocAccountDistribution.Insert(true);

        Clear(AllocAccountDistribution);
        AllocAccountDistribution."Allocation Account No." := AllocationAccount."No.";
        AllocAccountDistribution."Line No." := 20000;
        AllocAccountDistribution."Destination Account Type" := AllocAccountDistribution."Destination Account Type"::"Inherit from Parent";
        AllocAccountDistribution.Share := 33;
        AllocAccountDistribution.Insert(true);

        Clear(AllocAccountDistribution);
        AllocAccountDistribution."Allocation Account No." := AllocationAccount."No.";
        AllocAccountDistribution."Line No." := 30000;
        AllocAccountDistribution."Destination Account Type" := AllocAccountDistribution."Destination Account Type"::"Inherit from Parent";
        AllocAccountDistribution.Share := 34;
        AllocAccountDistribution.Insert(true);
    end;

    local procedure CreatePurchInvoiceWithInheritFromParentAllocation(var PurchaseHeader: Record "Purchase Header"; GLAccountNo: Code[20]; AllocationAccountNo: Code[20]; LineAmount: Decimal)
    var
        PurchaseLine: Record "Purchase Line";
    begin
        LibraryPurchase.CreatePurchHeader(PurchaseHeader, PurchaseHeader."Document Type"::Invoice, LibraryPurchase.CreateVendorNo());
        PurchaseHeader.Validate("Vendor Invoice No.", LibraryUtility.GenerateGUID());
        PurchaseHeader.Modify(true);

        LibraryPurchase.CreatePurchaseLine(PurchaseLine, PurchaseHeader, PurchaseLine.Type::"G/L Account", GLAccountNo, 1);
        PurchaseLine.Validate("Direct Unit Cost", LineAmount);
        PurchaseLine.Validate("Selected Alloc. Account No.", AllocationAccountNo);
        PurchaseLine.Modify(true);
        PurchaseHeader.CalcFields(Amount, "Amount Including VAT");
        PurchaseHeader."Doc. Amount Incl. VAT" := PurchaseHeader."Amount Including VAT";
        PurchaseHeader."Doc. Amount VAT" := PurchaseHeader."Amount Including VAT" - PurchaseHeader.Amount;
        PurchaseHeader.Modify(true);
    end;
}
#pragma warning restore AA0210