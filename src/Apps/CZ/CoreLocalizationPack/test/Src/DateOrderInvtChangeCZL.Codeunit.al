codeunit 148063 "Date Order Invt. Change CZL"
{
    Subtype = Test;
    TestPermissions = Disabled;

    trigger OnRun()
    begin
        // [FEATURE] [Core] [Date Order Inventory Change]
        isInitialized := false;
    end;

    var
        InventorySetup: Record "Inventory Setup";
        Item: Record Item;
        ItemJournalTemplate: Record "Item Journal Template";
        ItemJournalBatch: Record "Item Journal Batch";
        ItemJournalLine: Record "Item Journal Line";
        ItemLedgerEntry: Record "Item Ledger Entry";
        ItemApplicationEntry: Record "Item Application Entry";
        Assert: Codeunit Assert;
        LibraryInventory: Codeunit "Library - Inventory";
        isInitialized: Boolean;

    local procedure Initialize()
    var
        LibraryTestInitialize: Codeunit "Library - Test Initialize";
    begin
        LibraryTestInitialize.OnTestInitialize(Codeunit::"Date Order Invt. Change CZL");
        if isInitialized then
            exit;
        LibraryTestInitialize.OnBeforeTestSuiteInitialize(Codeunit::"Date Order Invt. Change CZL");

        InventorySetup.Get();
        InventorySetup."Location Mandatory" := false;
        InventorySetup."Date Order Invt. Change CZL" := true;
        InventorySetup.Modify();

        isInitialized := true;
        Commit();
        LibraryTestInitialize.OnAfterTestSuiteInitialize(Codeunit::"Date Order Invt. Change CZL");
    end;

    [Test]
    procedure PostItemWithNewerDate()
    var
        ItemJnlPostLine: Codeunit "Item Jnl.-Post Line";
    begin
        // [SCENARIO] Check posting item with newer date
        Initialize();

        // [GIVEN] New Item has been created
        LibraryInventory.CreateItem(Item);

        // [GIVEN] New Item Journal Batch has been created
        LibraryInventory.CreateItemJournalTemplate(ItemJournalTemplate);
        LibraryInventory.CreateItemJournalBatch(ItemJournalBatch, ItemJournalTemplate.Name);

        // [GIVEN] New positive Item Journal Line has been created
        LibraryInventory.CreateItemJournalLine(ItemJournalLine, ItemJournalTemplate.Name, ItemJournalBatch.Name,
                            ItemJournalLine."Entry Type"::"Positive Adjmt.", Item."No.", 10);
        ItemJournalLine.Validate("Posting Date", WorkDate());

        // [GIVEN] Positive Item Journal Line has been posted
        ItemJnlPostLine.RunWithCheck(ItemJournalLine);

        // [GIVEN] New negative Item Journal Line has been created
        LibraryInventory.CreateItemJournalLine(ItemJournalLine, ItemJournalTemplate.Name, ItemJournalBatch.Name,
                            ItemJournalLine."Entry Type"::"Negative Adjmt.", Item."No.", 2);
        ItemJournalLine.Validate("Posting Date", WorkDate());

        // [WHEN] Negative Item Journal Line post
        ItemJnlPostLine.RunWithCheck(ItemJournalLine);

        // [THEN] Two Item Ledger Entries will exist
        ItemLedgerEntry.SetCurrentKey("Item No.");
        ItemLedgerEntry.SetRange("Item No.", Item."No.");
        Assert.AreEqual(2, ItemLedgerEntry.Count(), 'Two item ledger entries expected for item.');

        // [THEN] Item Application Entry will exist
        ItemLedgerEntry.FindLast();
        ItemApplicationEntry.FindLast();
        Assert.AreEqual(ItemApplicationEntry."Outbound Item Entry No.", ItemLedgerEntry."Entry No.", 'Outbound entry must be applied.');
    end;

    [Test]
    procedure PostItemWithOlderDateDisabled()
    var
        ItemJnlPostLine: Codeunit "Item Jnl.-Post Line";
        WrongItemEntryApplicationErr: Label 'Wrong Item Ledger Entry Application (Date Order)';
    begin
        // [SCENARIO] Check posting item with older date disabled
        Initialize();

        // [GIVEN] New Item has been created
        LibraryInventory.CreateItem(Item);

        // [GIVEN] New Item Journal Batch has been created
        LibraryInventory.CreateItemJournalTemplate(ItemJournalTemplate);
        LibraryInventory.CreateItemJournalBatch(ItemJournalBatch, ItemJournalTemplate.Name);

        // [GIVEN] New positive Item Journal Line has been created
        LibraryInventory.CreateItemJournalLine(ItemJournalLine, ItemJournalTemplate.Name, ItemJournalBatch.Name,
                            ItemJournalLine."Entry Type"::"Positive Adjmt.", Item."No.", 10);
        ItemJournalLine.Validate("Posting Date", WorkDate());

        // [GIVEN] Positive Item Journal Line has been posted
        ItemJnlPostLine.RunWithCheck(ItemJournalLine);

        // [GIVEN] New negative Item Journal Line has been created
        LibraryInventory.CreateItemJournalLine(ItemJournalLine, ItemJournalTemplate.Name, ItemJournalBatch.Name,
                            ItemJournalLine."Entry Type"::"Negative Adjmt.", Item."No.", 2);
        ItemJournalLine.Validate("Posting Date", CalcDate('<-1D>', WorkDate()));

        // [WHEN] Try negative Item Journal Line post
        asserterror ItemJnlPostLine.RunWithCheck(ItemJournalLine);

        // [THEN] Error wrong application will occurs
        Assert.ExpectedError(WrongItemEntryApplicationErr);
    end;

    [Test]
    procedure PostItemWithOlderDateEnabled()
    var
        ItemJnlPostLine: Codeunit "Item Jnl.-Post Line";
    begin
        // [SCENARIO] Check posting item with older date enabled
        Initialize();

        // [GIVEN] Date Order Inventory Change has been disabled
        InventorySetup.Get();
        InventorySetup."Date Order Invt. Change CZL" := false;
        InventorySetup.Modify();

        // [GIVEN] New Item has been created
        LibraryInventory.CreateItem(Item);

        // [GIVEN] New Item Journal Batch has been created
        LibraryInventory.CreateItemJournalTemplate(ItemJournalTemplate);
        LibraryInventory.CreateItemJournalBatch(ItemJournalBatch, ItemJournalTemplate.Name);

        // [GIVEN] New positive Item Journal Line has been created
        LibraryInventory.CreateItemJournalLine(ItemJournalLine, ItemJournalTemplate.Name, ItemJournalBatch.Name,
                            ItemJournalLine."Entry Type"::"Positive Adjmt.", Item."No.", 10);
        ItemJournalLine.Validate("Posting Date", WorkDate());

        // [GIVEN] Positive Item Journal Line has been posted
        ItemJnlPostLine.RunWithCheck(ItemJournalLine);

        // [GIVEN] New negative Item Journal Line has been created
        LibraryInventory.CreateItemJournalLine(ItemJournalLine, ItemJournalTemplate.Name, ItemJournalBatch.Name,
                            ItemJournalLine."Entry Type"::"Negative Adjmt.", Item."No.", 10);
        ItemJournalLine.Validate("Posting Date", CalcDate('<-1D>', WorkDate()));

        // [WHEN] Negative Item Journal Line poste
        ItemJnlPostLine.RunWithCheck(ItemJournalLine);

        // [THEN] Two Item Ledger Entries will exist
        ItemLedgerEntry.SetCurrentKey("Item No.");
        ItemLedgerEntry.SetRange("Item No.", Item."No.");
        Assert.AreEqual(2, ItemLedgerEntry.Count(), 'Two item ledger entries expected for item.');

        // [THEN] No open Item Ledger Entry will exist
        ItemLedgerEntry.SetRange(Open, true);
        Assert.AreEqual(0, ItemLedgerEntry.Count(), 'No opened item ledger entry expected for item.');
    end;

    [Test]
    procedure CostAdjustmentUsesLaterGLPostingDate()
    begin
        VerifyCostAdjustmentPostingDate(CalcDate('<-14D>', Today()), CalcDate('<-7D>', Today()));
    end;

    [Test]
    procedure CostAdjustmentUsesLaterCZPostingDate()
    begin
        VerifyCostAdjustmentPostingDate(CalcDate('<-1D>', Today()), CalcDate('<-1D>', Today()));
    end;

    local procedure VerifyCostAdjustmentPostingDate(CZPostingDate: Date; ExpectedPostingDate: Date)
    var
        GeneralLedgerSetup: Record "General Ledger Setup";
        GeneralPostingSetup: Record "General Posting Setup";
        ItemJournalPostingSetup: Record "General Posting Setup";
        InventoryPostingGroup: Record "Inventory Posting Group";
        Location: Record Location;
        PurchasesPayablesSetup: Record "Purchases & Payables Setup";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        TestItem: Record Item;
        NegativeItemLedgerEntry: Record "Item Ledger Entry";
        UserSetup: Record "User Setup";
        VATPostingSetup: Record "VAT Posting Setup";
        ValueEntry: Record "Value Entry";
        Vendor: Record Vendor;
        VendorPostingGroup: Record "Vendor Posting Group";
        LibraryCosting: Codeunit "Library - Costing";
        LibraryERM: Codeunit "Library - ERM";
        LibraryPurchase: Codeunit "Library - Purchase";
        LibraryUtility: Codeunit "Library - Utility";
        BlankDateFormula: DateFormula;
        OriginalPostingDate: Date;
    begin
        Initialize();
        LibraryInventory.SetAutomaticCostAdjmtNever();
        GeneralLedgerSetup.Get();
        GeneralLedgerSetup."Allow Posting From" := 0D;
        GeneralLedgerSetup."Allow Posting To" := 0D;
        GeneralLedgerSetup."Allow Posting From DateFormula" := BlankDateFormula;
        GeneralLedgerSetup."Allow Posting To DateFormula" := BlankDateFormula;
        GeneralLedgerSetup."Closed Per. Entry Pos.Date CZL" := CZPostingDate;
        GeneralLedgerSetup."Rounding Date CZL" := 0D;
        GeneralLedgerSetup.Modify();
        if UserSetup.Get(UserId()) then
            UserSetup.Delete();
        PurchasesPayablesSetup.Get();
        PurchasesPayablesSetup."Posting Date Check on Posting" := false;
        PurchasesPayablesSetup."Invoice Rounding" := false;
        PurchasesPayablesSetup.Validate("Order Nos.", LibraryUtility.GetGlobalNoSeriesCode());
        PurchasesPayablesSetup.Validate("Posted Invoice Nos.", LibraryUtility.GetGlobalNoSeriesCode());
        PurchasesPayablesSetup.Validate("Posted Receipt Nos.", LibraryUtility.GetGlobalNoSeriesCode());
        PurchasesPayablesSetup.Modify();

        OriginalPostingDate := CalcDate('<-2M>', Today());
        LibraryERM.CreateGeneralPostingSetupInvt(GeneralPostingSetup);
        LibraryERM.SetGeneralPostingSetupInvtAccounts(GeneralPostingSetup);
        LibraryERM.SetGeneralPostingSetupMfgAccounts(GeneralPostingSetup);
        GeneralPostingSetup.Modify(true);
        ItemJournalPostingSetup := GeneralPostingSetup;
        ItemJournalPostingSetup."Gen. Bus. Posting Group" := '';
        ItemJournalPostingSetup.Insert(true);
        LibraryERM.CreateVATPostingSetupWithAccounts(VATPostingSetup, VATPostingSetup."VAT Calculation Type"::"Normal VAT", 0);
        LibraryInventory.CreateInventoryPostingGroup(InventoryPostingGroup);
        LibraryInventory.UpdateInventoryPostingSetup(Location, InventoryPostingGroup.Code);
        LibraryInventory.CreateItem(TestItem);
        TestItem.Validate("Gen. Prod. Posting Group", GeneralPostingSetup."Gen. Prod. Posting Group");
        TestItem.Validate("VAT Prod. Posting Group", VATPostingSetup."VAT Prod. Posting Group");
        TestItem.Validate("Inventory Posting Group", InventoryPostingGroup.Code);
        TestItem.Modify(true);
        LibraryPurchase.CreateVendor(Vendor);
        LibraryPurchase.CreateVendorPostingGroup(VendorPostingGroup);
        Vendor.Validate("Gen. Bus. Posting Group", GeneralPostingSetup."Gen. Bus. Posting Group");
        Vendor.Validate("VAT Bus. Posting Group", VATPostingSetup."VAT Bus. Posting Group");
        Vendor.Validate("Vendor Posting Group", VendorPostingGroup.Code);
        Vendor.Modify(true);
        LibraryPurchase.CreatePurchHeader(PurchaseHeader, PurchaseHeader."Document Type"::Order, Vendor."No.");
        PurchaseHeader.Validate("Posting Date", OriginalPostingDate);
        PurchaseHeader.Validate("Original Doc. VAT Date CZL", PurchaseHeader."VAT Reporting Date");
        PurchaseHeader.Modify(true);
        LibraryPurchase.CreatePurchaseLine(PurchaseLine, PurchaseHeader, PurchaseLine.Type::Item, TestItem."No.", 1);
        PurchaseLine.Validate("Direct Unit Cost", 10);
        PurchaseLine.Modify(true);
        LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, false);
        LibraryInventory.PostNegativeAdjustment(TestItem, '', '', '', 1, OriginalPostingDate, 0);
        PurchaseLine.Find();
        PurchaseLine.Validate("Direct Unit Cost", 20);
        PurchaseLine.Modify(true);
        PurchaseHeader.Find();
        LibraryPurchase.PostPurchaseDocument(PurchaseHeader, false, true);

        GeneralLedgerSetup.Get();
        Evaluate(GeneralLedgerSetup."Allow Posting From DateFormula", '<-7D>');
        GeneralLedgerSetup.Validate("Allow Posting From DateFormula");
        Evaluate(GeneralLedgerSetup."Allow Posting To DateFormula", '<+1M>');
        GeneralLedgerSetup.Validate("Allow Posting To DateFormula");
        GeneralLedgerSetup.Modify();

        LibraryCosting.AdjustCostItemEntries(TestItem."No.", '');

        NegativeItemLedgerEntry.SetRange("Item No.", TestItem."No.");
        NegativeItemLedgerEntry.SetRange("Entry Type", NegativeItemLedgerEntry."Entry Type"::"Negative Adjmt.");
        NegativeItemLedgerEntry.FindFirst();
        ValueEntry.SetRange("Item Ledger Entry No.", NegativeItemLedgerEntry."Entry No.");
        ValueEntry.SetRange(Adjustment, true);
        ValueEntry.FindFirst();
        Assert.AreEqual(ExpectedPostingDate, ValueEntry."Posting Date", ValueEntry.FieldCaption("Posting Date"));
    end;
}
