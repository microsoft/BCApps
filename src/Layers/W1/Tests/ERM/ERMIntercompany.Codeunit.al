codeunit 134151 "ERM Intercompany"
{
    Subtype = Test;
    TestPermissions = Restrictive;
    Permissions = tabledata "G/L Entry" = r;
    EventSubscriberInstance = Manual;

    trigger OnRun()
    begin
        // [FEATURE] [Intercompany]
        IsInitialized := false;
    end;

    var
        Assert: Codeunit Assert;
        LibraryTestInitialize: Codeunit "Library - Test Initialize";
        LibraryERM: Codeunit "Library - ERM";
        LibraryPurchase: Codeunit "Library - Purchase";
        LibrarySales: Codeunit "Library - Sales";
        LibraryRandom: Codeunit "Library - Random";
        LibraryUtility: Codeunit "Library - Utility";
        LibraryLowerPermissions: Codeunit "Library - Lower Permissions";
        IsInitialized: Boolean;
        BlockedErr: Label 'You cannot create this type of document when %1 %2 is blocked with type %3', Locked = true;
        BlockedICPartnerErr: Label '%1 %2 is linked to a blocked IC Partner.', Locked = true;
        ValidationErr: Label '%1 must be %2 in %3.', Locked = true;
        AccountNo: Code[20];
        GLAccountNo: Code[20];
        AccountType: Text[30];
        Amount2: Decimal;
        AccountValidationErr: Label 'You cannot enter G/L Account or Bank Account in both %1 and %2.', Locked = true;
        EntryMustExistErr: Label '%1 must exist.', Locked = true;
        SameICPartnerErr: Label 'The %1 %2 has been assigned to %3 %4.', Locked = true;
        BlankCodeErr: Label 'Validation error for Field: %1,  Message = ''%1 must be filled in. Enter a value.''', Locked = true;
        OpenEntryDeleteErr: Label 'You cannot delete IC Partner %1 because it has ledger entries in a fiscal year that has not been closed yet.', Locked = true;
        CustomerDeleteErr: Label 'You cannot delete IC Partner %1 because it is used for Customer %2', Locked = true;
        VendorDeleteErr: Label 'You cannot delete IC Partner %1 because it is used for Vendor %2', Locked = true;
        RemoveICPartnerErr: Label 'You cannot change the contents of the IC Partner Code field because this %1 has one or more open ledger entries.', Locked = true;
        EntryMustNotExistErr: Label '%1 must not exist.', Locked = true;
        BlockedDimValueErr: Label '%1 %2 - %3 is blocked.', Locked = true;
        BlockedDimensionErr: Label '%1 %2 is blocked.', Locked = true;
        OutOfBalanceErr: Label '%1 %2 is out of balance by %3. Please check that %4, %5, %6 and %7 are correct for each line.', Locked = true;
        InsertDuplicateKeyPassedTxt: Label 'Inserting duplicate values into the IC Outbox Jnl. Line table should have failed.';
        RecordExistsErr: Label 'DB:RecordExists';
        TransAlreadyExistErr: Label 'Transaction %1 for %2 %3 already exists in the %4 table.', Locked = true;
        BlockedPrivacyBlockedErr: Label 'You cannot create this type of document when %1 %2 is blocked for privacy.', Locked = true;
        ExpectedDiffBetweenNumberOfEntriesErr: Label 'There should be a difference between the initial number of entries in %1 and the final one. Initial = %2, Final = %3', Locked = true;
        WrongExpectedNumberOfEntriesErr: Label 'It was expected to find %1 entries, but there are %2 entries.', Locked = true;
        WrongFieldValueErr: Label 'Field %1 must be %2. Current value is %3', Locked = true;
        UnexpectedEntryErr: Label 'Entry with field %1 and value %2 must not exist in %3', Locked = true;
        MissingICGLAccountEntry: Label 'IC G/L Account with No. %1 is missing', Locked = true;
        InvalidICPartnerDestinationUrlErr: Label 'The intercompany connection URL must use the trusted Business Central API host.', Locked = true;
#if not CLEAN30
        VerifyLegacyICEvents: Boolean;
        LegacyICPostingEventCalls: Integer;
        LegacyICIndentEventErr: Label 'Legacy intercompany indentation event invoked.', Locked = true;
        LegacySalesLineICEventMode: Integer;
        LegacySalesLineICEventCalls: array[5] of Integer;
        LegacySalesLineICDescriptionLbl: Label 'Changed by legacy IC subscriber', Locked = true;
        VerifyLegacyPurchaseLineICEvents: Boolean;
        LegacyPurchaseLineICEventCalls: array[2] of Integer;
        LegacyPurchaseLineICDescriptionLbl: Label 'Changed by legacy purchase IC subscriber', Locked = true;
        VerifyLegacyPurchaseHeaderICEvent: Boolean;
        LegacyPurchaseHeaderICEventCalls: Integer;
        LegacyPurchaseHeaderICDescriptionLbl: Label 'Changed by legacy purchase header IC subscriber', Locked = true;
        VerifyLegacyGenJournalICEvents: Boolean;
        LegacyGenJournalICEventCalls: array[3] of Integer;
#if not CLEANSCHEMA30
        LegacyGenJournalICDescriptionLbl: Label 'Changed by legacy journal IC subscriber', Locked = true;
#endif
#endif
#if not CLEAN30 and not CLEANSCHEMA30
        RejectLegacyICDimensionValue: Boolean;
        UpdateLegacyHandledICInboxTrans: Boolean;
#endif

#if not CLEAN30 and not CLEANSCHEMA30
#pragma warning disable AL0432
    [Test]
    [Scope('OnPrem')]
    procedure LegacyICDimensionCopiesTemporaryRecords()
    var
        FromICDocDim: Record "IC Document Dimension";
        TempToICDocDim: Record "IC Document Dimension" temporary;
        TempFromICJnlDim: Record "IC Inbox/Outbox Jnl. Line Dim." temporary;
        TempToICJnlDim: Record "IC Inbox/Outbox Jnl. Line Dim." temporary;
        DimensionManagement: Codeunit DimensionManagement;
    begin
        // [SCENARIO] Legacy dimension APIs preserve temporary destinations and source filters when copying or moving dimensions.
        // [GIVEN] Two persisted document dimensions and a temporary destination.
        Initialize();

        // The legacy document APIs take the source by value, so it must not be temporary.
        FromICDocDim."Table ID" := Database::"IC Inbox Sales Header";
        FromICDocDim."Transaction No." := 1;
        FromICDocDim."Dimension Code" := 'A';
        FromICDocDim.Insert();
        FromICDocDim."Dimension Code" := 'B';
        FromICDocDim.Insert();
        DimensionManagement.SetICDocDimFilters(
            FromICDocDim, FromICDocDim."Table ID", 1, '', FromICDocDim."Transaction Source", 0);

        // [WHEN] The document dimensions are copied through the legacy API.
        DimensionManagement.CopyICDocDimtoICDocDim(
            FromICDocDim, TempToICDocDim, Database::"IC Outbox Sales Header", 1);
        // [THEN] Both dimensions reach the temporary destination with the requested table and transaction source.
        TempToICDocDim.TestField("Table ID", Database::"IC Outbox Sales Header");
        TempToICDocDim.TestField("Transaction Source", 1);
        Assert.AreEqual(2, TempToICDocDim.Count(), 'Both document dimensions must be copied into the temporary destination.');
        TempToICDocDim.DeleteAll();

        // [WHEN] The same document dimensions are moved through the legacy API.
        DimensionManagement.MoveICDocDimtoICDocDim(
            FromICDocDim, TempToICDocDim, Database::"IC Outbox Sales Header", 1);
        // [THEN] The source records are deleted and both dimensions remain in the temporary destination.
        Assert.IsTrue(FromICDocDim.IsEmpty(), 'Moving dimensions must delete the original records.');
        Assert.AreEqual(2, TempToICDocDim.Count(), 'Moving dimensions must retain the temporary destination table.');

        // [GIVEN] Two temporary journal dimensions with the source filtered to one dimension.
        TempFromICJnlDim."Dimension Code" := 'A';
        TempFromICJnlDim.Insert();
        TempFromICJnlDim."Dimension Code" := 'B';
        TempFromICJnlDim.Insert();
        TempFromICJnlDim.SetRange("Dimension Code", 'A');

        // [WHEN] The journal dimensions are copied through the legacy API.
        DimensionManagement.CopyICJnlDimToICJnlDim(TempFromICJnlDim, TempToICJnlDim);
        // [THEN] Only the filtered dimension is copied and the source filter is preserved.
        TempFromICJnlDim.TestField("Dimension Code", 'A');
        TempToICJnlDim.TestField("Dimension Code", 'A');
        Assert.AreEqual(1, TempToICJnlDim.Count(), 'Only filtered journal dimensions must be copied.');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure LegacyICDimensionValidationPreservesErrorState()
    var
        ICDimension: Record "IC Dimension";
        ICDimensionValue: Record "IC Dimension Value";
        LibraryDimension: Codeunit "Library - Dimension";
        DimensionManagement: Codeunit DimensionManagement;
    begin
        // [SCENARIO] Legacy dimension validation retains error details in the calling DimensionManagement instance.
        // [GIVEN] A blocked intercompany dimension and a blocked value.
        Initialize();
        LibraryDimension.CreateICDimension(ICDimension);
        ICDimension.Blocked := true;
        ICDimension.Modify();
        LibraryDimension.CreateICDimensionValue(ICDimensionValue, ICDimension.Code);
        ICDimensionValue.Blocked := true;
        ICDimensionValue.Modify();

        // [WHEN] The blocked dimension is checked through the legacy API.
        Assert.IsFalse(DimensionManagement.CheckICDim(ICDimension.Code), 'A blocked intercompany dimension must be rejected.');
        // [THEN] The caller retains the dimension error.
        Assert.AreEqual(
            StrSubstNo(BlockedDimensionErr, ICDimension.TableCaption(), ICDimension.Code),
            DimensionManagement.GetDimErr(), 'The original DimensionManagement instance must retain the error.');
        // [WHEN] The blocked dimension value is checked through the legacy API.
        Assert.IsFalse(
            DimensionManagement.CheckICDimValue(ICDimension.Code, ICDimensionValue.Code),
            'A blocked intercompany dimension value must be rejected.');
        // [THEN] The caller retains the dimension-value error.
        Assert.AreEqual(
            StrSubstNo(BlockedDimValueErr, ICDimensionValue.TableCaption(), ICDimension.Code, ICDimensionValue.Code),
            DimensionManagement.GetDimErr(), 'The original DimensionManagement instance must retain the value error.');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure LegacyICDimensionValueEventAffectsValidation()
    var
        ICDimension: Record "IC Dimension";
        ICDimensionValue: Record "IC Dimension Value";
        LibraryDimension: Codeunit "Library - Dimension";
        DimensionManagement: Codeunit DimensionManagement;
        ERMIntercompany: Codeunit "ERM Intercompany";
    begin
        // [SCENARIO] A legacy dimension-value subscriber can still reject an otherwise valid value.
        // [GIVEN] A valid dimension value and a bound legacy subscriber that rejects it.
        Initialize();
        LibraryDimension.CreateICDimension(ICDimension);
        LibraryDimension.CreateICDimensionValue(ICDimensionValue, ICDimension.Code);
        Assert.IsTrue(
            DimensionManagement.CheckICDimValue(ICDimension.Code, ICDimensionValue.Code),
            'A standard dimension value must be accepted before binding the legacy subscriber.');
        ERMIntercompany.EnableLegacyICDimensionEvent();
        BindSubscription(ERMIntercompany);

        // [WHEN] The dimension value is checked through the legacy API.
        // [THEN] The subscriber causes validation to fail.
        Assert.IsFalse(
            DimensionManagement.CheckICDimValue(ICDimension.Code, ICDimensionValue.Code),
            'The original OnCheckICDimValueAllowed subscriber must still be able to reject a dimension value.');
        UnbindSubscription(ERMIntercompany);
    end;

    procedure EnableLegacyICDimensionEvent()
    begin
        RejectLegacyICDimensionValue := true;
    end;

    [Test]
    [Scope('OnPrem')]
    procedure LegacyHandledICInboxEventUpdatesRecord()
    var
        TempHandledICInboxTrans: Record "Handled IC Inbox Trans." temporary;
        GenJournalLine: Record "Gen. Journal Line";
        GenJnlPostBatch: Codeunit "Gen. Jnl.-Post Batch";
        ERMIntercompany: Codeunit "ERM Intercompany";
    begin
        // [SCENARIO] The legacy handled-inbox event preserves subscriber changes to a temporary record.
        // [GIVEN] A temporary handled-inbox transaction and a bound legacy subscriber.
        ERMIntercompany.EnableLegacyHandledICInboxEvent();
        BindSubscription(ERMIntercompany);

        // [WHEN] The original journal-posting event wrapper is invoked.
        GenJnlPostBatch.RunOnProcessICLinesOnBeforeHandledICInboxTransModify(TempHandledICInboxTrans, GenJournalLine);

        // [THEN] The subscriber changes the transaction status to Posted.
        TempHandledICInboxTrans.TestField(Status, TempHandledICInboxTrans.Status::Posted);
        UnbindSubscription(ERMIntercompany);
    end;

    procedure EnableLegacyHandledICInboxEvent()
    begin
        UpdateLegacyHandledICInboxTrans := true;
    end;
#pragma warning restore AL0432
#endif

#if not CLEAN30
#if not CLEANSCHEMA30
    [Test]
    [TestPermissions(TestPermissions::Disabled)]
    [Scope('OnPrem')]
    procedure LegacyGenJournalICAccountEventsPreserveSubscriberChanges()
    var
        ICPartner: Record "IC Partner";
        GenJournalLine: Record "Gen. Journal Line";
        ERMIntercompany: Codeunit "ERM Intercompany";
    begin
        // [SCENARIO] Legacy journal account events preserve subscriber changes for both account lookups.
        // [GIVEN] A journal line with an intercompany partner account and bound legacy subscribers.
        Initialize();
        LibraryERM.CreateICPartner(ICPartner);
        GenJournalLine."Account Type" := GenJournalLine."Account Type"::"IC Partner";
        GenJournalLine."Account No." := ICPartner.Code;
        ERMIntercompany.EnableLegacyGenJournalICEvents();
        BindSubscription(ERMIntercompany);

        // [WHEN] The intercompany partner account is looked up.
        GenJournalLine.GetICPartnerAccount();

        // [THEN] The account subscriber changes the journal-line description.
        GenJournalLine.TestField(Description, LegacyGenJournalICDescriptionLbl);
        // [GIVEN] The journal line instead uses the partner as its balancing account.
        Clear(GenJournalLine);
        GenJournalLine."Bal. Account Type" := GenJournalLine."Bal. Account Type"::"IC Partner";
        GenJournalLine."Bal. Account No." := ICPartner.Code;

        // [WHEN] The intercompany partner balancing account is looked up.
        GenJournalLine.GetICPartnerBalAccount();

        // [THEN] The balancing subscriber changes the description and each lookup event runs once.
        UnbindSubscription(ERMIntercompany);
        GenJournalLine.TestField(Description, LegacyGenJournalICDescriptionLbl);
        ERMIntercompany.VerifyLegacyGenJournalICEventCounts(1, 1, 0);
    end;
#endif

    [Test]
    [Scope('OnPrem')]
    procedure LegacyGenJournalICAddedEventPreservesHandledResult()
    var
        GenJournalLine: Record "Gen. Journal Line";
        TempBaselineGenJournalLine: Record "Gen. Journal Line" temporary;
        TempGenJournalLine: Record "Gen. Journal Line" temporary;
        ERMIntercompany: Codeunit "ERM Intercompany";
    begin
        // [SCENARIO] Handling the legacy partner-added event prevents insertion and preserves the false return value.
        // [GIVEN] A partner that the unhandled operation would add and a bound subscriber that handles the check.
        GenJournalLine."Account Type" := GenJournalLine."Account Type"::"IC Partner";
        GenJournalLine."Account No." := CopyStr(LibraryUtility.GenerateGUID(), 1, MaxStrLen(GenJournalLine."Account No."));
        Assert.IsTrue(TempBaselineGenJournalLine.IsCustVendICAdded(GenJournalLine), 'The unhandled operation must add the partner.');
        ERMIntercompany.EnableLegacyGenJournalICEvents();
        BindSubscription(ERMIntercompany);

        // [WHEN] The partner-added check is handled by the legacy subscriber.
        Assert.IsFalse(TempGenJournalLine.IsCustVendICAdded(GenJournalLine), 'A handled operation must retain its false return value.');

        // [THEN] No partner is added and the legacy event runs once.
        UnbindSubscription(ERMIntercompany);
        TempGenJournalLine.Reset();
        Assert.IsTrue(TempGenJournalLine.IsEmpty(), 'The handled operation must not add a partner.');
        ERMIntercompany.VerifyLegacyGenJournalICEventCounts(0, 0, 1);
    end;

    procedure EnableLegacyGenJournalICEvents()
    begin
        VerifyLegacyGenJournalICEvents := true;
        Clear(LegacyGenJournalICEventCalls);
    end;

    procedure VerifyLegacyGenJournalICEventCounts(AccountCalls: Integer; BalAccountCalls: Integer; AddedCalls: Integer)
    begin
        Assert.AreEqual(AccountCalls, LegacyGenJournalICEventCalls[1], 'The legacy journal account event must run once per lookup.');
        Assert.AreEqual(BalAccountCalls, LegacyGenJournalICEventCalls[2], 'The legacy balancing account event must run once per lookup.');
        Assert.AreEqual(AddedCalls, LegacyGenJournalICEventCalls[3], 'The legacy partner-added event must run once per check.');
    end;

    [Test]
    [TestPermissions(TestPermissions::Disabled)]
    [Scope('OnPrem')]
    procedure LegacyPurchaseHeaderSendICDocumentPreservesSubscriberChanges()
    var
        PurchaseHeader: Record "Purchase Header";
        ERMIntercompany: Codeunit "ERM Intercompany";
    begin
        // [SCENARIO] The legacy purchase-header event preserves subscriber changes when validating Send IC Document.
        // [GIVEN] An incoming purchase header and a bound legacy validation subscriber.
        Initialize();
        PurchaseHeader."IC Direction" := PurchaseHeader."IC Direction"::Incoming;
        ERMIntercompany.EnableLegacyPurchaseHeaderICEvent();
        BindSubscription(ERMIntercompany);

        // [WHEN] Send IC Document is enabled.
        PurchaseHeader.Validate("Send IC Document", true);

        // [THEN] The value is enabled, the subscriber changes the posting description, and the event runs once.
        UnbindSubscription(ERMIntercompany);
        PurchaseHeader.TestField("Send IC Document", true);
        PurchaseHeader.TestField("Posting Description", LegacyPurchaseHeaderICDescriptionLbl);
        ERMIntercompany.VerifyLegacyPurchaseHeaderICEventCall();
    end;

    procedure EnableLegacyPurchaseHeaderICEvent()
    begin
        VerifyLegacyPurchaseHeaderICEvent := true;
        LegacyPurchaseHeaderICEventCalls := 0;
    end;

    procedure VerifyLegacyPurchaseHeaderICEventCall()
    begin
        Assert.AreEqual(1, LegacyPurchaseHeaderICEventCalls, 'The legacy purchase header validation event must run once.');
    end;

    [Test]
    [TestPermissions(TestPermissions::Disabled)]
    [Scope('OnPrem')]
    procedure LegacyPurchaseLineICUpdateEventsPreserveSubscriberChanges()
    var
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        ERMIntercompany: Codeunit "ERM Intercompany";
    begin
        // [SCENARIO] Legacy purchase-line events preserve subscriber changes and raise the post-event for handled updates.
        // [GIVEN] An outgoing intercompany purchase order, a G/L account line, and bound legacy subscribers.
        Initialize();
        PurchaseHeader."Document Type" := PurchaseHeader."Document Type"::Order;
        PurchaseHeader."No." := CopyStr(LibraryUtility.GenerateGUID(), 1, MaxStrLen(PurchaseHeader."No."));
        PurchaseHeader."Send IC Document" := true;
        PurchaseHeader."IC Direction" := PurchaseHeader."IC Direction"::Outgoing;
        PurchaseHeader.Insert();
        PurchaseLine."Document Type" := PurchaseHeader."Document Type";
        PurchaseLine."Document No." := PurchaseHeader."No.";
        PurchaseLine.Type := PurchaseLine.Type::"G/L Account";
        ERMIntercompany.EnableLegacyPurchaseLineICEvents();
        BindSubscription(ERMIntercompany);

        // [WHEN] The purchase line's intercompany partner is updated.
        PurchaseLine.UpdateICPartner();

        // [THEN] The subscriber changes the description and both update events run once.
        UnbindSubscription(ERMIntercompany);
        PurchaseLine.TestField(Description, LegacyPurchaseLineICDescriptionLbl);
        ERMIntercompany.VerifyLegacyPurchaseLineICUpdateEvents();
    end;

    procedure EnableLegacyPurchaseLineICEvents()
    begin
        VerifyLegacyPurchaseLineICEvents := true;
        Clear(LegacyPurchaseLineICEventCalls);
    end;

    procedure VerifyLegacyPurchaseLineICUpdateEvents()
    begin
        Assert.AreEqual(1, LegacyPurchaseLineICEventCalls[1], 'The legacy purchase pre-update event must run once.');
        Assert.AreEqual(1, LegacyPurchaseLineICEventCalls[2], 'The legacy purchase post-update event must run once, including handled updates.');
    end;

    [Test]
    [TestPermissions(TestPermissions::Disabled)]
    [Scope('OnPrem')]
    procedure LegacySalesLineICUpdateEventsPreserveSubscriberChanges()
    var
        ICPartner: Record "IC Partner";
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        ERMIntercompany: Codeunit "ERM Intercompany";
        EventMode: Integer;
    begin
        // [SCENARIO] Legacy sales-line events preserve subscriber changes for handled, skipped, and reference-type updates.
        // [GIVEN] An outgoing intercompany sales order.
        Initialize();
        LibraryERM.CreateICPartner(ICPartner);
        ICPartner."Outbound Sales Item No. Type" := ICPartner."Outbound Sales Item No. Type"::"Common Item No.";
        ICPartner.Modify();
        SalesHeader."Document Type" := SalesHeader."Document Type"::Order;
        SalesHeader."No." := CopyStr(LibraryUtility.GenerateGUID(), 1, MaxStrLen(SalesHeader."No."));
        SalesHeader."Send IC Document" := true;
        SalesHeader."IC Direction" := SalesHeader."IC Direction"::Outgoing;
        SalesHeader."Bill-to IC Partner Code" := ICPartner.Code;
        SalesHeader.Insert();

        for EventMode := 1 to 3 do begin
            // [GIVEN] An item line and legacy subscribers configured for the current update path.
            Clear(SalesLine);
            SalesLine."Document Type" := SalesHeader."Document Type";
            SalesLine."Document No." := SalesHeader."No.";
            SalesLine.Type := SalesLine.Type::Item;
            ERMIntercompany.EnableLegacySalesLineICEvents(EventMode);
            BindSubscription(ERMIntercompany);

            // [WHEN] The sales line's intercompany partner is updated.
            SalesLine.UpdateICPartner();

            // [THEN] Subscriber changes are retained and only the events expected for this path are raised.
            UnbindSubscription(ERMIntercompany);
            SalesLine.TestField(Description, LegacySalesLineICDescriptionLbl);
            if EventMode = 3 then
                SalesLine.TestField("IC Partner Ref. Type", SalesLine."IC Partner Ref. Type"::"G/L Account");
            ERMIntercompany.VerifyLegacySalesLineICUpdateEvents();
        end;
    end;

    [Test]
    [Scope('OnPrem')]
    procedure LegacySalesLineICLookupPreservesSender()
    var
        SalesLine: Record "Sales Line";
        ERMIntercompany: Codeunit "ERM Intercompany";
    begin
        // [SCENARIO] The legacy sales-line lookup event exposes the original sender to its subscriber.
        // [GIVEN] A bound legacy lookup subscriber that changes the sender's description.
        ERMIntercompany.EnableLegacySalesLineICEvents(4);
        BindSubscription(ERMIntercompany);

        // [WHEN] The original lookup event wrapper is invoked.
        SalesLine.RunOnLookUpICPartnerReferenceTypeCaseElse();

        // [THEN] The original sales line contains the subscriber's change and the event runs once.
        UnbindSubscription(ERMIntercompany);
        SalesLine.TestField(Description, LegacySalesLineICDescriptionLbl);
        ERMIntercompany.VerifyLegacySalesLineICLookupEvent();
    end;

    procedure EnableLegacySalesLineICEvents(EventMode: Integer)
    begin
        LegacySalesLineICEventMode := EventMode;
        Clear(LegacySalesLineICEventCalls);
    end;

    procedure VerifyLegacySalesLineICUpdateEvents()
    begin
        Assert.AreEqual(1, LegacySalesLineICEventCalls[1], 'The legacy pre-update event must run once.');
        if LegacySalesLineICEventMode = 1 then
            Assert.AreEqual(0, LegacySalesLineICEventCalls[2], 'Handled updates must not run the legacy update-condition event.')
        else
            Assert.AreEqual(1, LegacySalesLineICEventCalls[2], 'The legacy update-condition event must run once.');
        if LegacySalesLineICEventMode = 3 then
            Assert.AreEqual(1, LegacySalesLineICEventCalls[3], 'The legacy reference-type event must run once.')
        else
            Assert.AreEqual(0, LegacySalesLineICEventCalls[3], 'Skipped updates must not run the legacy reference-type event.');
        Assert.AreEqual(1, LegacySalesLineICEventCalls[4], 'The legacy post-update event must run once, including handled updates.');
    end;

    procedure VerifyLegacySalesLineICLookupEvent()
    begin
        Assert.AreEqual(1, LegacySalesLineICEventCalls[5], 'The legacy lookup event must run once.');
    end;

    [Test]
    [HandlerFunctions('YesConfirmHandler')]
    [Scope('OnPrem')]
    procedure LegacyICAccountIndentInvokesOriginalEvent()
    var
        GLAccountIndent: Codeunit "G/L Account-Indent";
        ERMIntercompany: Codeunit "ERM Intercompany";
    begin
        // [SCENARIO] The legacy intercompany account-indentation API still invokes its original event.
        // [GIVEN] A bound legacy indentation subscriber that raises a recognizable error.
        ERMIntercompany.EnableLegacyICEvents();
        BindSubscription(ERMIntercompany);

        // [WHEN] Account indentation is run through the legacy API.
#pragma warning disable AL0432
        asserterror GLAccountIndent.RunICAccountIndent();
#pragma warning restore AL0432
        // [THEN] The error raised by the original event subscriber is propagated.
        Assert.ExpectedError(LegacyICIndentEventErr);
        UnbindSubscription(ERMIntercompany);
    end;

    procedure EnableLegacyICEvents()
    begin
        VerifyLegacyICEvents := true;
        LegacyICPostingEventCalls := 0;
    end;

    procedure VerifyLegacyICPostingEvents()
    begin
        Assert.AreEqual(2, LegacyICPostingEventCalls, 'The legacy posting event must run once for each journal line.');
    end;
#endif

    [Test]
    [Scope('OnPrem')]
    procedure WorkflowCustomerEntityICPartnerCode()
    var
        Customer: Record Customer;
        CustomerWithoutPartner: Record Customer;
        ICPartner: Record "IC Partner";
        WorkflowCustomerEntity: TestPage "Workflow - Customer Entity";
        NewICPartnerCode: Code[20];
    begin
        // [SCENARIO] The workflow customer page displays and updates intercompany partner relationships.
        // [GIVEN] A customer linked to a partner, a customer without a partner, and a replacement partner.
        Initialize();
        Customer.Get(CreateCustomer(Customer.Blocked::" ", CreateICPartner()));
        LibrarySales.CreateCustomer(CustomerWithoutPartner);
        NewICPartnerCode := CreateICPartner();

        // [WHEN] The linked customer is opened on the workflow page.
        WorkflowCustomerEntity.OpenEdit();
        WorkflowCustomerEntity.GoToRecord(Customer);
        // [THEN] The existing partner code is displayed.
        WorkflowCustomerEntity.icPartnerCode.AssertEquals(Customer."IC Partner Code");
        // [WHEN] The partner is changed and the unlinked customer is displayed.
        WorkflowCustomerEntity.icPartnerCode.SetValue(NewICPartnerCode);
        WorkflowCustomerEntity.GoToRecord(CustomerWithoutPartner);
        // [THEN] The unlinked customer's partner code is blank.
        WorkflowCustomerEntity.icPartnerCode.AssertEquals('');
        WorkflowCustomerEntity.Close();

        // [THEN] The changed relationship is saved on both the customer and its new partner.
        Customer.Get(Customer."No.");
        Customer.TestField("IC Partner Code", NewICPartnerCode);
        ICPartner.Get(NewICPartnerCode);
        ICPartner.TestField("Customer No.", Customer."No.");
    end;

    [Test]
    [Scope('OnPrem')]
    procedure WorkflowVendorEntityICPartnerCode()
    var
        Vendor: Record Vendor;
        VendorWithoutPartner: Record Vendor;
        ICPartner: Record "IC Partner";
        WorkflowVendorEntity: TestPage "Workflow - Vendor Entity";
        NewICPartnerCode: Code[20];
    begin
        // [SCENARIO] The workflow vendor page displays and updates intercompany partner relationships.
        // [GIVEN] A vendor linked to a partner, a vendor without a partner, and a replacement partner.
        Initialize();
        Vendor.Get(CreateVendor(Vendor.Blocked::" ", CreateICPartner()));
        LibraryPurchase.CreateVendor(VendorWithoutPartner);
        NewICPartnerCode := CreateICPartner();

        // [WHEN] The linked vendor is opened on the workflow page.
        WorkflowVendorEntity.OpenEdit();
        WorkflowVendorEntity.GoToRecord(Vendor);
        // [THEN] The existing partner code is displayed.
        WorkflowVendorEntity.icPartnerCode.AssertEquals(Vendor."IC Partner Code");
        // [WHEN] The partner is changed and the unlinked vendor is displayed.
        WorkflowVendorEntity.icPartnerCode.SetValue(NewICPartnerCode);
        WorkflowVendorEntity.GoToRecord(VendorWithoutPartner);
        // [THEN] The unlinked vendor's partner code is blank.
        WorkflowVendorEntity.icPartnerCode.AssertEquals('');
        WorkflowVendorEntity.Close();

        // [THEN] The changed relationship is saved on both the vendor and its new partner.
        Vendor.Get(Vendor."No.");
        Vendor.TestField("IC Partner Code", NewICPartnerCode);
        ICPartner.Get(NewICPartnerCode);
        ICPartner.TestField("Vendor No.", Vendor."No.");
    end;

    [Test]
    [Scope('OnPrem')]
    procedure BlockedAllForVendor()
    var
        Vendor: Record Vendor;
        GenJournalLine: Record "Gen. Journal Line";
        VendorNo: Code[20];
    begin
        // Check error while creating IC Journal Line for Blocked Vendor with All.

        // Setup.
        Initialize();
        VendorNo := CreateVendor(Vendor.Blocked::All, CreateICPartner());

        // Exercise: Create IC Journal Line with random values, take -1 for sign factor.
        LibraryLowerPermissions.SetIntercompanyPostingsEdit();
        LibraryLowerPermissions.AddJournalsEdit();
        asserterror CreateICJournalLine(
            GenJournalLine, GenJournalLine."Document Type"::Invoice, GenJournalLine."Account Type"::Vendor, VendorNo, -1);

        // Verify: Verify error message.
        Assert.ExpectedError(StrSubstNo(BlockedErr, Vendor.TableCaption(), VendorNo, Vendor.Blocked::All));
    end;

    [Test]
    [Scope('OnPrem')]
    procedure BlockedPaymentForVendor()
    var
        Vendor: Record Vendor;
        GenJournalLine: Record "Gen. Journal Line";
        ICOutboxTransaction: Record "IC Outbox Transaction";
    begin
        // Check values on the IC Outbox Transaction for Blocked Vendor with Payment.

        // Setup: Taking -1 for sign factor.
        Initialize();
        CreateAndUpdateICJournalLine(
          GenJournalLine, GenJournalLine."Document Type"::Invoice, GenJournalLine."Account Type"::Vendor,
          CreateVendor(Vendor.Blocked::Payment, CreateICPartner()), -1);

        // Exercise: Post the General Journal Line.
        LibraryLowerPermissions.SetJournalsPost();
        LibraryLowerPermissions.AddIntercompanyPostingsEdit();
        LibraryERM.PostGeneralJnlLine(GenJournalLine);

        // Verify: Verify values on IC Outbox Transactions.
        Assert.IsTrue(
          FindICOutboxTransaction(
            ICOutboxTransaction, GenJournalLine."IC Partner Code", GenJournalLine."Document Type", GenJournalLine."Document No."),
          StrSubstNo(EntryMustExistErr, ICOutboxTransaction.TableCaption()));

        // Tear Down.
        LibraryLowerPermissions.SetOutsideO365Scope();
        DeleteGeneralJournalBatch(GenJournalLine."Journal Template Name", GenJournalLine."Journal Batch Name");
    end;

    [Test]
    [Scope('OnPrem')]
    procedure BlockedAllForVendorWithBlockedICPartner()
    var
        Vendor: Record Vendor;
        GenJournalLine: Record "Gen. Journal Line";
        VendorNo: Code[20];
    begin
        // Check error while creating General Journal Line for Blocked IC Partner and Blocked Vendor with All.

        // Setup.
        Initialize();
        VendorNo := CreateVendor(Vendor.Blocked::All, CreateICPartner());

        // Exercise: Create General Journal Line with random values, take -1 for sign factor.
        LibraryLowerPermissions.SetIntercompanyPostingsEdit();
        LibraryLowerPermissions.AddIntercompanyPostingsSetup();
        LibraryLowerPermissions.AddO365Setup();
        asserterror CreateAndUpdateICJournalLine(
            GenJournalLine, GenJournalLine."Document Type"::Invoice, GenJournalLine."Account Type"::Vendor, VendorNo, -1);

        // Verify: Verify error message.
        Assert.ExpectedError(StrSubstNo(BlockedErr, Vendor.TableCaption(), VendorNo, Vendor.Blocked::All));
    end;

    [Test]
    [Scope('OnPrem')]
    procedure BlockedPaymentForVendorWithBlockedICPartner()
    var
        Vendor: Record Vendor;
        GenJournalLine: Record "Gen. Journal Line";
        ICOutboxTransaction: Record "IC Outbox Transaction";
    begin
        // Check values on the IC Outbox Transaction for Blocked IC Partner and Blocked Vendor with Payment.

        // Setup: Taking -1 for sign factor.
        Initialize();
        CreateAndUpdateICJournalLine(
          GenJournalLine, GenJournalLine."Document Type"::Invoice, GenJournalLine."Account Type"::Vendor,
          CreateVendor(Vendor.Blocked::Payment, CreateICPartner()), -1);

        // Exercise: Post the General Journal Line.
        LibraryLowerPermissions.SetJournalsPost();
        LibraryLowerPermissions.AddIntercompanyPostingsEdit();
        LibraryERM.PostGeneralJnlLine(GenJournalLine);

        // Verify: Verify values on IC Outbox Transactions.
        Assert.IsTrue(
          FindICOutboxTransaction(
            ICOutboxTransaction, GenJournalLine."IC Partner Code", GenJournalLine."Document Type", GenJournalLine."Document No."),
          StrSubstNo(EntryMustExistErr, ICOutboxTransaction.TableCaption()));

        // Tear Down: Setup default values.
        LibraryLowerPermissions.SetOutsideO365Scope();
        DeleteGeneralJournalBatch(GenJournalLine."Journal Template Name", GenJournalLine."Journal Batch Name");
    end;

    [Test]
    [Scope('OnPrem')]
    procedure PostICJournalLineWithGLAccountAndBalanceAccount()
    var
        GenJournalLine: Record "Gen. Journal Line";
        GenJournalBatch: Record "Gen. Journal Batch";
        GLAccount: Record "G/L Account";
        ICGLAccount: Record "IC G/L Account";
        DocumentNo: Code[20];
    begin
        // Check error while posting two General Journal Lines with G/L Account No. and Balance Account Number.

        // Setup: Create General Journal Batch and two General Journal Lines, take Random Amount.
        Initialize();
        CreateICJournalBatch(GenJournalBatch);
        CreateICGLAccount(ICGLAccount);
        LibraryERM.CreateGLAccount(GLAccount);
        LibraryERM.CreateGeneralJnlLine(
          GenJournalLine, GenJournalBatch."Journal Template Name", GenJournalBatch.Name, GenJournalLine."Document Type"::Invoice,
          GenJournalLine."Account Type"::"IC Partner", CreateICPartner(), LibraryRandom.RandDec(100, 2));
        DocumentNo := GenJournalLine."Document No.";
        LibraryERM.CreateGeneralJnlLine(
          GenJournalLine, GenJournalBatch."Journal Template Name", GenJournalBatch.Name, GenJournalLine."Document Type"::Invoice,
          GenJournalLine."Account Type"::"G/L Account", GLAccount."No.", -GenJournalLine.Amount);
        UpdateICJournalLine(GenJournalLine, DocumentNo, ICGLAccount."Map-to G/L Acc. No.", ICGLAccount."No.");
        GenJournalLine.Validate("Document No.", DocumentNo);
        GenJournalLine.Modify(true);

        // Exercise: Post the General Journal Line.
        LibraryLowerPermissions.SetJournalsPost();
        LibraryLowerPermissions.AddIntercompanyPostingsEdit();
        asserterror LibraryERM.PostGeneralJnlLine(GenJournalLine);

        // Verify: Verify error message.
        Assert.ExpectedError(
          StrSubstNo(AccountValidationErr, GenJournalLine.FieldCaption("Account No."), GenJournalLine.FieldCaption("Bal. Account No.")));
    end;

    [Test]
    [Scope('OnPrem')]
    procedure PostICJournalLineWithBalanceAccountNoBlank()
    var
        GenJournalLine: Record "Gen. Journal Line";
        GenJournalBatch: Record "Gen. Journal Batch";
        ICOutboxJnlLine: Record "IC Outbox Jnl. Line";
        ICGLAccount: Record "IC G/L Account";
        DocumentNo: Code[20];
        ICPartnerCode: Code[20];
        Amount: Decimal;
#if not CLEAN30
        ERMIntercompany: Codeunit "ERM Intercompany";
#endif
    begin
        // Check values on the IC Outbox Transaction after posting of two General Journal Lines with Balance Account No. blank.

        // Setup: Create General Journal Batch and General Journal Lines, take Random Amount.
        Initialize();
        CreateICJournalBatch(GenJournalBatch);
        CreateICGLAccount(ICGLAccount);
        LibraryERM.CreateGeneralJnlLine(
          GenJournalLine, GenJournalBatch."Journal Template Name", GenJournalBatch.Name, GenJournalLine."Document Type"::Invoice,
          GenJournalLine."Account Type"::"IC Partner", CreateICPartner(), LibraryRandom.RandDec(100, 2));
        ICPartnerCode := GenJournalLine."Account No.";
        Amount := GenJournalLine.Amount;
        DocumentNo := GenJournalLine."Document No.";

        LibraryERM.CreateGeneralJnlLine(
          GenJournalLine, GenJournalBatch."Journal Template Name", GenJournalBatch.Name, GenJournalLine."Document Type"::Invoice,
          GenJournalLine."Account Type"::"G/L Account", ICGLAccount."Map-to G/L Acc. No.", -Amount);
        GenJournalLine.Validate("Document No.", DocumentNo);
        GenJournalLine.Validate("IC Partner Code", CreateICPartner());
        GenJournalLine.Validate("IC Account Type", "IC Journal Account Type"::"G/L Account");
        GenJournalLine.Validate("IC Account No.", ICGLAccount."No.");
        GenJournalLine.Modify(true);

        // Exercise: Post the General Journal Line.
        LibraryLowerPermissions.SetJournalsPost();
        LibraryLowerPermissions.AddIntercompanyPostingsEdit();
#if not CLEAN30
        ERMIntercompany.EnableLegacyICEvents();
        BindSubscription(ERMIntercompany);
#endif
        LibraryERM.PostGeneralJnlLine(GenJournalLine);
#if not CLEAN30
        UnbindSubscription(ERMIntercompany);
        ERMIntercompany.VerifyLegacyICPostingEvents();
#endif

        // Verify: Verify Account and IC Partner GL Account Entries in IC Outbox Journal Line.
        VerifyICOutboxJournalLine(
          ICPartnerCode, ICOutboxJnlLine."Account Type"::"IC Partner", ICPartnerCode, GenJournalLine."Document No.", Amount);
        VerifyICOutboxJournalLine(
          ICPartnerCode, ICOutboxJnlLine."Account Type"::"G/L Account", ICGLAccount."No.", GenJournalLine."Document No.",
          GenJournalLine.Amount);

        // Tear Down.
        DeleteGeneralJournalBatch(GenJournalLine."Journal Template Name", GenJournalLine."Journal Batch Name");
    end;

    [Test]
    [Scope('OnPrem')]
    procedure PostICJournalLineWithoutICPartnerAccountNo()
    var
        GenJournalLine: Record "Gen. Journal Line";
        GenJournalBatch: Record "Gen. Journal Batch";
        GLAccount: Record "G/L Account";
    begin
        // Check values on the IC Outbox Transaction after posting of two General Journal Lines.

        // Setup: Create General Journal Batch and General Journal Line, take Random Amount.
        Initialize();
        LibraryERM.CreateGLAccount(GLAccount);
        CreateICJournalBatch(GenJournalBatch);
        LibraryERM.CreateGeneralJnlLine(
          GenJournalLine, GenJournalBatch."Journal Template Name", GenJournalBatch.Name, GenJournalLine."Document Type"::Invoice,
          GenJournalLine."Account Type"::"IC Partner", CreateICPartner(), LibraryRandom.RandDec(100, 2));
        GenJournalLine.Validate("Bal. Account No.", GLAccount."No.");
        GenJournalLine.Modify(true);

        // Exercise: Post the General Journal Line.
        LibraryLowerPermissions.SetJournalsPost();
        LibraryLowerPermissions.AddIntercompanyPostingsEdit();
        asserterror LibraryERM.PostGeneralJnlLine(GenJournalLine);

        // Verify: Verify error message.
        Assert.ExpectedTestFieldError(GenJournalLine.FieldCaption("IC Account No."), '');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure PostICJournalLineWithoutBalanceAccountAndICPartner()
    var
        GenJournalLine: Record "Gen. Journal Line";
        GenJournalBatch: Record "Gen. Journal Batch";
        GLAccount: Record "G/L Account";
        DocumentNo: Code[20];
    begin
        // Check error while posting two General Journal Lines without Balance Account No. and IC Partner Number.

        // Setup: Create General Journal Batch and two General Journal Lines, take Random Amount.
        Initialize();
        LibraryERM.CreateGLAccount(GLAccount);
        CreateICJournalBatch(GenJournalBatch);
        LibraryERM.CreateGeneralJnlLine(
          GenJournalLine, GenJournalBatch."Journal Template Name", GenJournalBatch.Name, GenJournalLine."Document Type"::Invoice,
          GenJournalLine."Account Type"::"IC Partner", CreateICPartner(), LibraryRandom.RandDec(100, 2));
        DocumentNo := GenJournalLine."Document No.";
        LibraryERM.CreateGeneralJnlLine(
          GenJournalLine, GenJournalBatch."Journal Template Name", GenJournalBatch.Name, GenJournalLine."Document Type"::Invoice,
          GenJournalLine."Account Type"::"G/L Account", GLAccount."No.", -GenJournalLine.Amount);
        GenJournalLine.Validate("Document No.", DocumentNo);
        GenJournalLine.Modify(true);

        // Exercise: Post the General Journal Line.
        LibraryLowerPermissions.SetJournalsPost();
        LibraryLowerPermissions.AddIntercompanyPostingsEdit();
        asserterror LibraryERM.PostGeneralJnlLine(GenJournalLine);

        // Verify: Verify error message.
        Assert.ExpectedTestFieldError(GenJournalLine.FieldCaption("IC Account No."), '');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure CustomerBlockedAllError()
    var
        Customer: Record Customer;
    begin
        // Check Error Message while using a Customer with blocked All and unblocked IC Partner on IC Journal Line.
        Initialize();

        LibraryLowerPermissions.SetIntercompanyPostingsEdit();
        LibraryLowerPermissions.AddIntercompanyPostingsSetup();
        LibraryLowerPermissions.AddO365Setup();
        CreateICJournalLineWithCustomerAndICPartner(Customer.Blocked::All, CreateICPartner());
    end;

    [Test]
    [Scope('OnPrem')]
    procedure CustomerBlockedInvoiceError()
    var
        Customer: Record Customer;
    begin
        // Check error message while using a Customer with blocked Invoice and unblocked IC Partner on IC Journal Line.
        Initialize();

        LibraryLowerPermissions.SetIntercompanyPostingsEdit();
        LibraryLowerPermissions.AddIntercompanyPostingsSetup();
        LibraryLowerPermissions.AddO365Setup();
        CreateICJournalLineWithCustomerAndICPartner(Customer.Blocked::Invoice, CreateICPartner());
    end;

    [Test]
    [Scope('OnPrem')]
    procedure CustomerBlockedAllWithBlockedICPartnerError()
    var
        Customer: Record Customer;
    begin
        // Check error message while using a Customer with blocked All and blocked IC Partner on IC Journal Line.
        Initialize();

        LibraryLowerPermissions.SetIntercompanyPostingsEdit();
        LibraryLowerPermissions.AddIntercompanyPostingsSetup();
        LibraryLowerPermissions.AddO365Setup();
        CreateICJournalLineWithCustomerAndICPartner(Customer.Blocked::All, UpdateICPartnerBlocked(CreateICPartner(), true));
    end;

    [Test]
    [Scope('OnPrem')]
    procedure CustomerBlockedInvoiceWithBlockedICPartnerError()
    var
        Customer: Record Customer;
    begin
        // Check error message while using a Customer with blocked Invoice and blocked IC Partner on IC Journal Line.
        Initialize();

        LibraryLowerPermissions.SetIntercompanyPostingsEdit();
        LibraryLowerPermissions.AddIntercompanyPostingsSetup();
        LibraryLowerPermissions.AddO365Setup();
        CreateICJournalLineWithCustomerAndICPartner(Customer.Blocked::Invoice, UpdateICPartnerBlocked(CreateICPartner(), true));
    end;

    local procedure CreateICJournalLineWithCustomerAndICPartner(CustomerBlocked: Enum "Customer Blocked"; ICPartnerCode: Code[20])
    var
        Customer: Record Customer;
        GenJournalLine: Record "Gen. Journal Line";
        CustomerNo: Code[20];
    begin
        // Setup: Create Customer with Blocked Options and IC Partner.
        CustomerNo := CreateCustomer(CustomerBlocked, ICPartnerCode);

        // Exercise: Create IC Journal Line. Taking 1 for sign factor.
        asserterror CreateICJournalLine(
            GenJournalLine, GenJournalLine."Document Type"::Invoice, GenJournalLine."Account Type"::Customer, CustomerNo, 1);

        // Verify: Verify Error Message.
        Assert.ExpectedError(StrSubstNo(BlockedErr, Customer.TableCaption(), CustomerNo, CustomerBlocked));
    end;

    [Test]
    [Scope('OnPrem')]
    procedure CustomerBlockedShipICGLAccountError()
    var
        Customer: Record Customer;
        GenJournalLine: Record "Gen. Journal Line";
        GLAccount: Record "G/L Account";
        CustomerNo: Code[20];
    begin
        // Check IC GL Account error while creating IC Journal Lines for a Customer with blocked Ship and Unblocked IC Partner.

        // Setup: Create IC Journal Batch and Customer with IC Partner and Blocked Ship, Create IC Journal Line with Balance Account as GL Account.
        Initialize();
        CustomerNo := CreateCustomer(Customer.Blocked::Ship, CreateICPartner());
        LibraryERM.CreateGLAccount(GLAccount);
        CreateICJournalLine(GenJournalLine, GenJournalLine."Document Type"::Invoice, GenJournalLine."Account Type"::Customer, CustomerNo, 1);  // Taking 1 for sign factor.
        GenJournalLine.Validate("Bal. Account No.", GLAccount."No.");
        GenJournalLine.Modify(true);

        // Exercise: Post IC Journal Line.
        LibraryLowerPermissions.SetJournalsPost();
        LibraryLowerPermissions.AddIntercompanyPostingsEdit();
        asserterror LibraryERM.PostGeneralJnlLine(GenJournalLine);

        // Verify: Verify Error Message.
        Assert.ExpectedTestFieldError(GenJournalLine.FieldCaption("IC Account No."), '');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure CustomerBlockedShipPosting()
    var
        Customer: Record Customer;
        GenJournalLine: Record "Gen. Journal Line";
        ICOutboxJnlLine: Record "IC Outbox Jnl. Line";
        ICAccountNo: Code[20];
    begin
        // Check IC Outbox Journal Entries after posting IC Journal Line with Customer blocked Ship and unblocked IC Partner.

        // Setup: Create Customer with blocked Ship and unblocked IC Partner, Create and update IC Journal Line, Taking 1 for sign factor.
        Initialize();
        CreateAndUpdateICJournalLine(
          GenJournalLine, GenJournalLine."Document Type"::Invoice, GenJournalLine."Account Type"::Customer,
          CreateCustomer(Customer.Blocked::Ship, CreateICPartner()), 1);

        // Exercise: Post IC Journal Line.
        LibraryLowerPermissions.SetJournalsPost();
        LibraryLowerPermissions.AddIntercompanyPostingsEdit();
        LibraryERM.PostGeneralJnlLine(GenJournalLine);

        // Verify: Verify Account and IC Partner GL Account Entries in IC Outbox Journal Line.
        VerifyICOutboxJournalLine(
          GenJournalLine."IC Partner Code", ICOutboxJnlLine."Account Type"::Customer, GenJournalLine."Account No.",
          GenJournalLine."Document No.", GenJournalLine.Amount);

        ICAccountNo := GenJournalLine."IC Account No.";
        VerifyICOutboxJournalLine(
          GenJournalLine."IC Partner Code", ICOutboxJnlLine."Account Type"::"G/L Account", ICAccountNo,
          GenJournalLine."Document No.", -GenJournalLine.Amount);

        // Tear Down: Delete newly created batch.
        DeleteGeneralJournalBatch(GenJournalLine."Journal Template Name", GenJournalLine."Journal Batch Name");
    end;

    [Test]
    [Scope('OnPrem')]
    procedure CustomerBlockedShipWithBlockedICPartnerError()
    var
        Customer: Record Customer;
    begin
        // Check Error Message while creating IC Journal Line with Customer blocked Ship and blocked IC Partner.
        Initialize();

        LibraryLowerPermissions.SetIntercompanyPostingsEdit();
        LibraryLowerPermissions.AddIntercompanyPostingsSetup();
        LibraryLowerPermissions.AddO365Setup();
        LibraryLowerPermissions.AddJournalsEdit();
        ICJournalLineWithCustomerAndICPartner(Customer.Blocked::Ship);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure CustomerWithBlockedICPartnerError()
    var
        Customer: Record Customer;
    begin
        // Check Error Message while creating IC Journal Line with Customer having blocked IC Partner.
        Initialize();

        LibraryLowerPermissions.SetIntercompanyPostingsEdit();
        LibraryLowerPermissions.AddIntercompanyPostingsSetup();
        LibraryLowerPermissions.AddO365Setup();
        ICJournalLineWithCustomerAndICPartner(Customer.Blocked::" ");
    end;

    local procedure ICJournalLineWithCustomerAndICPartner(Blocked: Enum "Customer Blocked")
    var
        Customer: Record Customer;
        GenJournalLine: Record "Gen. Journal Line";
        CustomerNo: Code[20];
    begin
        // Setup: Create Customer with blocked IC Partner.
        CustomerNo := CreateCustomer(Blocked, UpdateICPartnerBlocked(CreateICPartner(), true));

        // Exercise: Create IC Journal Line, Taking 1 for sign factor.
        asserterror CreateICJournalLine(
            GenJournalLine, GenJournalLine."Document Type"::Invoice, GenJournalLine."Account Type"::Customer, CustomerNo, 1);

        // Verify: Verify Error Message.
        Assert.ExpectedError(StrSubstNo(BlockedICPartnerErr, Customer.TableCaption(), CustomerNo));
    end;

    [Test]
    [HandlerFunctions('ICOutboxJnlLinesPageHandler')]
    [Scope('OnPrem')]
    procedure CustomerWithUnblockedICPartner()
    var
        Customer: Record Customer;
        GenJournalLine: Record "Gen. Journal Line";
        CustomerNo: Code[20];
    begin
        // Check IC Outbox Journal Entries after posting IC Journal Line with Customer having unblocked IC Partner.
        Initialize();
        CustomerNo := CreateCustomer(Customer.Blocked::" ", CreateICPartner());

        LibraryLowerPermissions.SetIntercompanyPostingsEdit();
        LibraryLowerPermissions.AddJournalsPost();
        LibraryLowerPermissions.AddO365Setup();
        LibraryLowerPermissions.AddIntercompanyPostingsSetup();
        PostICPartnerLinkedWithCustomer(GenJournalLine."Account Type"::Customer, CustomerNo);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ICJournalLinePostAfterBlockingICPartner()
    var
        Customer: Record Customer;
        GenJournalLine: Record "Gen. Journal Line";
        CustomerNo: Code[20];
    begin
        // Check Error Message while posting IC Journal Line and IC Partner Blocked after IC General Line creation.

        // Setup: Create Customer with unblocked IC Partner, Create and update IC Journal Line, taking 1 for sign factor.
        Initialize();
        CreateAndUpdateICJournalLine(
          GenJournalLine, GenJournalLine."Document Type"::Invoice, GenJournalLine."Account Type"::Customer,
          CreateCustomer(Customer.Blocked::" ", CreateICPartner()), 1);
        CustomerNo := GenJournalLine."Account No.";
        UpdateICPartnerBlocked(GenJournalLine."IC Partner Code", true);

        // Exercise: Post IC Journal Line.
        LibraryLowerPermissions.SetJournalsPost();
        LibraryLowerPermissions.AddIntercompanyPostingsEdit();
        asserterror LibraryERM.PostGeneralJnlLine(GenJournalLine);

        // Verify: Verify Error Message.
        Assert.ExpectedError(StrSubstNo(BlockedICPartnerErr, Customer.TableCaption(), CustomerNo));
    end;

    [Test]
    [Scope('OnPrem')]
    procedure BlockICPartnerAfterCreatingICJournalLine()
    var
        GenJournalLine: Record "Gen. Journal Line";
        ICPartner: Record "IC Partner";
        ICPartnerCode: Code[20];
    begin
        // Verify Error Message when IC Partner is used in IC Journal Line and updated as Blocked before posting IC Journal Line.

        // Setup: Create IC Journal Line for IC Partner, Block IC Partner after creating IC Journal Line, taking 1 for sign factor.
        Initialize();
        CreateAndUpdateICJournalLine(
          GenJournalLine, GenJournalLine."Document Type"::" ", GenJournalLine."Account Type"::"IC Partner", CreateICPartner(), 1);
        ICPartnerCode := GenJournalLine."Account No.";
        UpdateICPartnerBlocked(ICPartnerCode, true);

        // Exercise: Post IC Journal Line.
        LibraryLowerPermissions.SetJournalsPost();
        LibraryLowerPermissions.AddIntercompanyPostingsEdit();
        asserterror LibraryERM.PostGeneralJnlLine(GenJournalLine);

        // Verify: Verify Error Message.
        Assert.ExpectedTestFieldError(ICPartner.FieldCaption(Blocked), Format(false));
    end;

    [Test]
    [Scope('OnPrem')]
    procedure BlockICPartnerBeforeCreatingICJournalLine()
    var
        GenJournalLine: Record "Gen. Journal Line";
        ICPartner: Record "IC Partner";
        ICPartnerCode: Code[20];
    begin
        // Verify Error Message while using blocked IC Partner in IC Journal Line.

        // Setup: Create blocked IC Partner.
        Initialize();
        ICPartnerCode := UpdateICPartnerBlocked(CreateICPartner(), true);

        // Exercise: Create IC Journal Line for IC Partner, taking 1 for sign factor.
        LibraryLowerPermissions.SetJournalsPost();
        LibraryLowerPermissions.AddIntercompanyPostingsEdit();
        asserterror CreateICJournalLine(
            GenJournalLine, GenJournalLine."Document Type"::" ", GenJournalLine."Account Type"::"IC Partner", ICPartnerCode, 1);

        // Verify: Verify Error Message.
        Assert.ExpectedTestFieldError(ICPartner.FieldCaption(Blocked), Format(false));
    end;

    [Test]
    [HandlerFunctions('ICOutboxJnlLinesPageHandler')]
    [Scope('OnPrem')]
    procedure ICPartnerLinkedToNonBlockedCustomer()
    var
        Customer: Record Customer;
        GenJournalLine: Record "Gen. Journal Line";
        AccountNumber: Code[20];
    begin
        // Check IC Outbox Journal Entries after posting IC Journal Line with unblocked IC Partner linked with unblocked Customer.
        Initialize();
        AccountNumber := CreateICPartner();
        CreateCustomer(Customer.Blocked::" ", AccountNumber);

        LibraryLowerPermissions.SetIntercompanyPostingsEdit();
        LibraryLowerPermissions.AddJournalsPost();
        LibraryLowerPermissions.AddO365Setup();
        LibraryLowerPermissions.AddIntercompanyPostingsSetup();
        PostICPartnerLinkedWithCustomer(GenJournalLine."Account Type"::"IC Partner", AccountNumber);
    end;

    [Test]
    [HandlerFunctions('ICOutboxJnlLinesPageHandler')]
    [Scope('OnPrem')]
    procedure ICPartnerLinkedToCustomerBlockedAsAll()
    var
        Customer: Record Customer;
        GenJournalLine: Record "Gen. Journal Line";
        Vendor: Record Vendor;
        AccountNumber: Code[20];
    begin
        // Check IC Outbox Journal Entries after posting IC Journal Line with unblocked IC Partner linked with Customer and Vendor Blocked as ALL.
        Initialize();
        AccountNumber := CreateICPartner();
        CreateCustomer(Customer.Blocked::All, AccountNumber);
        CreateVendor(Vendor.Blocked::All, AccountNumber);

        LibraryLowerPermissions.SetIntercompanyPostingsEdit();
        LibraryLowerPermissions.AddJournalsPost();
        LibraryLowerPermissions.AddO365Setup();
        LibraryLowerPermissions.AddIntercompanyPostingsSetup();
        PostICPartnerLinkedWithCustomer(GenJournalLine."Account Type"::"IC Partner", AccountNumber);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure PrivacyBlockedForVendor()
    var
        Vendor: Record Vendor;
        GenJournalLine: Record "Gen. Journal Line";
        VendorNo: Code[20];
    begin
        // Check error while creating IC Journal Line for Blocked Vendor with Privacy.

        // Setup.
        Initialize();
        VendorNo := CreateVendor(Vendor.Blocked::All, CreateICPartner());
        Vendor.Get(VendorNo);
        Vendor.Validate("Privacy Blocked", true);
        Vendor.Modify();

        // Exercise: Create IC Journal Line with random values, take -1 for sign factor.
        LibraryLowerPermissions.SetIntercompanyPostingsEdit();
        LibraryLowerPermissions.AddJournalsEdit();
        asserterror CreateICJournalLine(
            GenJournalLine, GenJournalLine."Document Type"::Invoice, GenJournalLine."Account Type"::Vendor, VendorNo, -1);

        // Verify: Verify error message.
        Assert.ExpectedError(StrSubstNo(BlockedPrivacyBlockedErr, Vendor.TableCaption(), VendorNo));
    end;

    [Test]
    [Scope('OnPrem')]
    procedure PrivacyBlockedForVendorWithBlockedICPartner()
    var
        Vendor: Record Vendor;
        GenJournalLine: Record "Gen. Journal Line";
        VendorNo: Code[20];
    begin
        // Check error while creating General Journal Line for Blocked IC Partner and Blocked Vendor with Privacy.

        // Setup.
        Initialize();
        VendorNo := CreateVendor(Vendor.Blocked::All, CreateICPartner());
        Vendor.Get(VendorNo);
        Vendor.Validate("Privacy Blocked", true);
        Vendor.Modify();

        // Exercise: Create General Journal Line with random values, take -1 for sign factor.
        LibraryLowerPermissions.SetIntercompanyPostingsEdit();
        LibraryLowerPermissions.AddIntercompanyPostingsSetup();
        LibraryLowerPermissions.AddO365Setup();
        asserterror CreateAndUpdateICJournalLine(
            GenJournalLine, GenJournalLine."Document Type"::Invoice, GenJournalLine."Account Type"::Vendor, VendorNo, -1);

        // Verify: Verify error message.
        Assert.ExpectedError(StrSubstNo(BlockedPrivacyBlockedErr, Vendor.TableCaption(), VendorNo));
    end;

    [Test]
    [Scope('OnPrem')]
    procedure CustomerPrivacyBlockedError()
    var
        Customer: Record Customer;
    begin
        // Check Error Message while using a Customer with blocked Privacy and unblocked IC Partner on IC Journal Line.
        Initialize();

        LibraryLowerPermissions.SetIntercompanyPostingsEdit();
        LibraryLowerPermissions.AddIntercompanyPostingsSetup();
        LibraryLowerPermissions.AddO365Setup();
        CreateICJournalLineWithCustomerAndICPartnerPrivacyBlocked(Customer.Blocked::All, CreateICPartner());
    end;

    [Test]
    [Scope('OnPrem')]
    procedure CustomerPrivacyBlockedWithBlockedICPartnerError()
    var
        Customer: Record Customer;
    begin
        // Check error message while using a Customer with blocked Privacy and blocked IC Partner on IC Journal Line.
        Initialize();

        LibraryLowerPermissions.SetIntercompanyPostingsEdit();
        LibraryLowerPermissions.AddIntercompanyPostingsSetup();
        LibraryLowerPermissions.AddO365Setup();
        CreateICJournalLineWithCustomerAndICPartnerPrivacyBlocked(
          Customer.Blocked::All, UpdateICPartnerBlocked(CreateICPartner(), true));
    end;

    local procedure CreateICJournalLineWithCustomerAndICPartnerPrivacyBlocked(CustomerBlocked: Enum "Customer Blocked"; ICPartnerCode: Code[20])
    var
        Customer: Record Customer;
        GenJournalLine: Record "Gen. Journal Line";
        CustomerNo: Code[20];
    begin
        // Setup: Create Customer with Blocked Options and IC Partner.
        CustomerNo := CreateCustomer(CustomerBlocked, ICPartnerCode);
        Customer.Get(CustomerNo);
        Customer.Validate("Privacy Blocked", true);
        Customer.Modify();

        // Exercise: Create IC Journal Line. Taking 1 for sign factor.
        asserterror CreateICJournalLine(
            GenJournalLine, GenJournalLine."Document Type"::Invoice, GenJournalLine."Account Type"::Customer, CustomerNo, 1);

        // Verify: Verify Error Message.
        Assert.ExpectedError(StrSubstNo(BlockedPrivacyBlockedErr, Customer.TableCaption(), CustomerNo));
    end;

    local procedure PostICPartnerLinkedWithCustomer(JournalLineAccountType: Enum "Gen. Journal Account Type"; AccountNumber: Code[20])
    var
        GenJournalLine: Record "Gen. Journal Line";
        ICOutboxTransaction: Record "IC Outbox Transaction";
    begin
        // Setup: Create Customer with unblocked IC Partner, Create and update IC Journal Line, taking 1 for sign factor.
        CreateAndUpdateICJournalLine(GenJournalLine, GenJournalLine."Document Type"::Invoice, JournalLineAccountType, AccountNumber, 1);
        AccountNo := AccountNumber;  // Assigning Value to Global Variable.
        GLAccountNo := GenJournalLine."IC Account No.";  // Assigning Value to Global Variable.
        AccountType := Format(JournalLineAccountType);  // Assigning Value to Global Variable.
        Amount2 := GenJournalLine.Amount;  // Assigning Value to Global Variable.

        // Exercise: Post IC Journal Line.
        LibraryERM.PostGeneralJnlLine(GenJournalLine);

        // Verify: Verify Account and IC Partner GL Account Entries in IC Outbox Journal Line. Verification Done in Page Handler.
        FindICOutboxTransaction(
          ICOutboxTransaction, GenJournalLine."IC Partner Code", GenJournalLine."Document Type", GenJournalLine."Document No.");
        ICOutboxTransaction.ShowDetails();

        // Tear Down: Delete newly created batch.
        DeleteGeneralJournalBatch(GenJournalLine."Journal Template Name", GenJournalLine."Journal Batch Name");
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ICPartnerUpdationWhenNoOutboxLines()
    var
        ICSetup: Record "IC Setup";
        OldICPartnerCode: Code[20];
        ICPartnerCode: Code[20];
    begin
        // Check that any IC Partner can be updated on Company Information when there is no IC Outbox Transaction is present.

        // Setup.
        Initialize();
        ICPartnerCode := CreateICPartner();

        // Exercise.
        LibraryLowerPermissions.SetO365Setup();
        OldICPartnerCode := UpdateICPartnerInCompanyInformation(ICPartnerCode);

        // Verify: Verify that correct IC Partner Code is updated on Company Information.
        ICSetup.Get();
        ICSetup.TestField("IC Partner Code", ICPartnerCode);

        // Tear Down: Roll back Company Information.
        UpdateICPartnerInCompanyInformation(OldICPartnerCode);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ICPartnerUpdationWhenInboxDetailsNotFilled()
    var
        GenJournalLine: Record "Gen. Journal Line";
        ICPartner: Record "IC Partner";
        ICPartnerCode: Code[20];
    begin
        // Check Error Message while completing Line Action when Inbox Details for IC Partner is not filled.

        // Setup.
        Initialize();
        ICPartnerCode := SetupCompanyInformationAndPostICJournalLine(GenJournalLine);

        // Exercise.
        LibraryLowerPermissions.SetIntercompanyPostingsEdit();
        asserterror CompleteLineActionFromICOutboxTransactionsPage(
            GenJournalLine."Account No.", GenJournalLine."Document Type", GenJournalLine."Document No.");

        // Verify: Verify Error Message.
        Assert.ExpectedTestFieldError(ICPartner.FieldCaption("Inbox Details"), '');

        // Tear Down: Rollback Partner Code updated in Company Information.
        LibraryLowerPermissions.SetO365Setup();
        UpdateICPartnerInCompanyInformation(ICPartnerCode);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ICPartnerUpdationWhenOutboxLineExists()
    var
        GenJournalLine: Record "Gen. Journal Line";
        ICSetup: Record "IC Setup";
        ICPartnerCode: Code[20];
    begin
        // Check Error Message while completing Line Action when IC Partner Code on Company Information is Blank.

        // Setup.
        Initialize();
        ICPartnerCode := SetupCompanyInformationAndPostICJournalLine(GenJournalLine);
        UpdateICPartnerInboxDetails(GenJournalLine."Account No.");

        // Exercise.
        LibraryLowerPermissions.SetIntercompanyPostingsEdit();
        asserterror CompleteLineActionFromICOutboxTransactionsPage(
            GenJournalLine."Account No.", GenJournalLine."Document Type", GenJournalLine."Document No.");

        // Verify: Verify Error Message.
        Assert.ExpectedTestFieldError(ICSetup.FieldCaption("IC Partner Code"), '');

        // Tear Down: Rollback IC Partner Code updated in Company Information.
        LibraryLowerPermissions.SetO365Setup();
        UpdateICPartnerInCompanyInformation(ICPartnerCode);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ICPartnerUsedByAnotherVendorError()
    var
        Vendor: Record Vendor;
        ICPartnerCode: Code[20];
        VendorNo: Code[20];
    begin
        // Check that error message appears while using same IC Partner Code on two different Vendors.

        // Setup.
        Initialize();
        ICPartnerCode := CreateICPartner();
        VendorNo := CreateVendor(Vendor.Blocked::" ", ICPartnerCode);

        // Exercise: Create another Vendor and assign same IC Partner Code to it.
        LibraryLowerPermissions.SetVendorEdit();
        LibraryLowerPermissions.AddIntercompanyPostingsView();
        asserterror CreateVendor(Vendor.Blocked::" ", ICPartnerCode);

        // Verify: Verify Error Message.
        Assert.ExpectedError(
          StrSubstNo(SameICPartnerErr, Vendor.FieldCaption("IC Partner Code"), ICPartnerCode, Vendor.TableCaption(), VendorNo));
    end;

    [Test]
    [Scope('OnPrem')]
    procedure SameICPartnerUsedByVendorAndCustomer()
    var
        Customer: Record Customer;
        Vendor: Record Vendor;
        ICPartnerCode: Code[20];
        VendorNo: Code[20];
    begin
        // Check that Same IC Partner Code can be used by a Customer and Vendor.

        // Setup.
        Initialize();
        ICPartnerCode := CreateICPartner();
        CreateCustomer(Customer.Blocked::" ", ICPartnerCode);

        // Exercise: Create Vendor and update same IC Partner Code to it.
        LibraryLowerPermissions.SetVendorEdit();
        LibraryLowerPermissions.AddIntercompanyPostingsSetup();
        VendorNo := CreateVendor(Vendor.Blocked::" ", ICPartnerCode);

        // Verify: Verify that correct IC Partner updated on Vendor.
        Vendor.Get(VendorNo);
        Vendor.TestField("IC Partner Code", ICPartnerCode);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure SameICPartnerUsedByVendorAndCustomerError()
    var
        Customer: Record Customer;
        Vendor: Record Vendor;
        ICPartnerCode: Code[20];
        VendorNo: Code[20];
    begin
        // Check error message while updating same IC Partner Code on Vendor that is already used for a Customer and Vendor.

        // Setup: Create Customer and Vendor with same IC Partner Code.
        Initialize();
        ICPartnerCode := CreateICPartner();
        CreateCustomer(Customer.Blocked::" ", ICPartnerCode);
        VendorNo := CreateVendor(Vendor.Blocked::" ", ICPartnerCode);

        // Exercise: Create another Vendor and assign same IC Partner Code to it.
        LibraryLowerPermissions.SetVendorEdit();
        LibraryLowerPermissions.AddIntercompanyPostingsView();
        asserterror CreateVendor(Vendor.Blocked::" ", ICPartnerCode);

        // Verify: Verify error message for Vendor.
        Assert.ExpectedError(
          StrSubstNo(SameICPartnerErr, Vendor.FieldCaption("IC Partner Code"), ICPartnerCode, Vendor.TableCaption(), VendorNo));
    end;

    [Test]
    [Scope('OnPrem')]
    procedure CreationOfICPartnerWithBlankCode()
    var
        ICPartnerCard: TestPage "IC Partner Card";
    begin
        // Check that an error message appears when a new IC Partner is created with a blank Code.
        // Setup: Create IC Partner with Blank code.
        Initialize();
        ICPartnerCard.OpenNew();
        // Exercise.
        LibraryLowerPermissions.SetIntercompanyPostingsEdit();
        asserterror ICPartnerCard.Code.SetValue('');
        // Verify: Verify error message.
        Assert.ExpectedError(StrSubstNo(BlankCodeErr, ICPartnerCard.Code.Caption));
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ICPartnerUpdateReflectedInGLEntry()
    var
        GenJournalLine: Record "Gen. Journal Line";
        ICPartner: Record "IC Partner";
    begin
        // Check that IC Partner Code is automatically modified in the General Ledger Entries after modifying the IC Partner Code.

        // Setup: Create IC Partner, create and post IC General Journal, taking 1 for positive sign factor.
        Initialize();
        CreateAndUpdateICJournalLine(
          GenJournalLine, GenJournalLine."Document Type"::Invoice, GenJournalLine."Account Type"::"IC Partner", CreateICPartner(), 1);
        LibraryERM.PostGeneralJnlLine(GenJournalLine);
        ICPartner.Get(GenJournalLine."Account No.");

        // Exercise: Rename IC Partner using Random Integer value.
        LibraryLowerPermissions.SetIntercompanyPostingsSetup();
        ICPartner.Rename(ICPartner.Code + Format(LibraryRandom.RandInt(10)));

        // Verify: Verify GL Entry for IC Partner Code.
        VerifyGLEntry(GenJournalLine."Document No.", ICPartner.Code);

        // Tear Down.
        LibraryLowerPermissions.SetO365Setup();
        DeleteGeneralJournalBatch(GenJournalLine."Journal Template Name", GenJournalLine."Journal Batch Name");
    end;

    [Test]
    [Scope('OnPrem')]
    procedure DeleteICPartnerWithOpenEntries()
    var
        GenJournalLine: Record "Gen. Journal Line";
        ICPartner: Record "IC Partner";
    begin
        // Check that error appears if Delete an IC Partner Code with open Ledger Entries.

        // Setup: Create and post IC General Journal Line, taking 1 for positive sign factor.
        Initialize();
        CreateAndUpdateICJournalLine(
          GenJournalLine, GenJournalLine."Document Type"::Invoice, GenJournalLine."Account Type"::"IC Partner", CreateICPartner(), 1);
        LibraryERM.PostGeneralJnlLine(GenJournalLine);
        ICPartner.Get(GenJournalLine."Account No.");

        // Exercise.
        LibraryLowerPermissions.SetIntercompanyPostingsSetup();
        asserterror ICPartner.Delete(true);

        // Verify: Verify error message.
        Assert.ExpectedError(StrSubstNo(OpenEntryDeleteErr, ICPartner.Code));
    end;

    [Test]
    [Scope('OnPrem')]
    procedure DeleteICPartnerCodeAttachedCustomer()
    var
        Customer: Record Customer;
        ICPartner: Record "IC Partner";
    begin
        // Check that error appears if Delete the IC Partner Code with is attached to a Customer.

        // Setup: Create Customer with IC Partner Code.
        Initialize();
        Customer.Get(CreateCustomer(Customer.Blocked::" ", CreateICPartner()));
        ICPartner.Get(Customer."IC Partner Code");

        // Exercise.
        LibraryLowerPermissions.SetIntercompanyPostingsSetup();
        asserterror ICPartner.Delete(true);

        // Verify: Verify error message.
        Assert.ExpectedError(StrSubstNo(CustomerDeleteErr, ICPartner.Code, Customer."No."));
    end;

    [Test]
    [Scope('OnPrem')]
    procedure DeleteICPartnerWithOpenCustomerEntries()
    var
        Customer: Record Customer;
        GenJournalLine: Record "Gen. Journal Line";
    begin
        // Check that error appears if an IC Partner is deleted when IC Partner Code is used by a Customer with open entries.

        // Setup: Create Customer with IC Partner Code, Create and post IC General Journal Line, taking 1 for positive sign factor.
        Initialize();
        Customer.Get(CreateCustomer(Customer.Blocked::" ", CreateICPartner()));
        CreateAndUpdateICJournalLine(
          GenJournalLine, GenJournalLine."Document Type"::Invoice, GenJournalLine."Account Type"::Customer, Customer."No.", 1);
        LibraryERM.PostGeneralJnlLine(GenJournalLine);

        // Exercise: Remove IC Partner Code from Customer.
        LibraryLowerPermissions.SetCustomerEdit();
        asserterror Customer.Validate("IC Partner Code", '');

        // Verify: Verify error message.
        Assert.ExpectedError(StrSubstNo(RemoveICPartnerErr, Customer.TableCaption()));
    end;

    [Test]
    [Scope('OnPrem')]
    procedure DeleteICPartnerWithOpenVendorEntries()
    var
        Vendor: Record Vendor;
        GenJournalLine: Record "Gen. Journal Line";
    begin
        // Check that error appears if an IC Partner is deleted when IC Partner Code is used by a Vendor with open entries.

        // Setup: Create Vendor with IC Partner Code, Create and post IC General Journal Line, taking -1 for negative sign factor.
        Initialize();
        Vendor.Get(CreateVendor(Vendor.Blocked::" ", CreateICPartner()));
        CreateAndUpdateICJournalLine(
          GenJournalLine, GenJournalLine."Document Type"::Invoice, GenJournalLine."Account Type"::Vendor, Vendor."No.", -1);
        LibraryERM.PostGeneralJnlLine(GenJournalLine);

        // Exercise: Remove IC Partner Code from Vendor.
        LibraryLowerPermissions.SetVendorEdit();
        asserterror Vendor.Validate("IC Partner Code", '');

        // Verify: Verify error message.
        Assert.ExpectedError(StrSubstNo(RemoveICPartnerErr, Vendor.TableCaption()));
    end;

    [Test]
    [Scope('OnPrem')]
    procedure PostICJournalLineWithBlankReceivableAccount()
    var
        ICPartner: Record "IC Partner";
    begin
        // Check that error appears when post an IC General Journal with blank Receivable account on the IC Partner.
        Initialize();

        LibraryLowerPermissions.SetIntercompanyPostingsSetup();
        LibraryLowerPermissions.AddIntercompanyPostingsEdit();
        LibraryLowerPermissions.AddJournalsPost();
        LibraryLowerPermissions.AddO365Setup();
        ReceivablePayableAccountErrorForICPartner(ICPartner, ICPartner.FieldCaption("Receivables Account"), 1);  // Take 1 as positive sign factor.
    end;

    [Test]
    [Scope('OnPrem')]
    procedure PostICJournalLineWithBlankPayableAccount()
    var
        ICPartner: Record "IC Partner";
    begin
        // Check that error appears when post an IC General Journal with blank Payable account on the IC Partner.
        Initialize();

        LibraryLowerPermissions.SetIntercompanyPostingsSetup();
        LibraryLowerPermissions.AddIntercompanyPostingsEdit();
        LibraryLowerPermissions.AddJournalsPost();
        LibraryLowerPermissions.AddO365Setup();
        ReceivablePayableAccountErrorForICPartner(ICPartner, ICPartner.FieldCaption("Payables Account"), -1);  // Take -1 as negative sign factor.
    end;

    local procedure ReceivablePayableAccountErrorForICPartner(var ICPartner: Record "IC Partner"; FieldCaption: Text[50]; SignFactor: Integer)
    var
        GenJournalLine: Record "Gen. Journal Line";
    begin
        // Setup: Create IC Partner without Receivable and Payable Account and Create IC General Journal Line.
        LibraryERM.CreateICPartner(ICPartner);
        ICPartner."Receivables Account" := '';
        ICPartner."Payables Account" := '';
        ICPartner.Modify();

        CreateAndUpdateICJournalLine(
          GenJournalLine, GenJournalLine."Document Type"::Invoice, GenJournalLine."Account Type"::"IC Partner", ICPartner.Code, SignFactor);

        // Exercise.
        asserterror LibraryERM.PostGeneralJnlLine(GenJournalLine);

        // Verify: Verify Error Message.
        Assert.ExpectedTestFieldError(FieldCaption, ICPartner.Code);
    end;

    [Test]
    [TestPermissions(TestPermissions::Disabled)]
    [Scope('OnPrem')]
    procedure SubmitJobQueueEntryReturnsFalseWhenPostRequestFails()
    var
        TempICPartner: Record "IC Partner" temporary;
        CrossIntercompanyConnector: Codeunit "CrossIntercompany Connector";
        EmptyGuid: Guid;
    begin
        // [SCENARIO] A failed job-queue POST returns false and retains the underlying error for the caller.
        // [GIVEN] A partner with an untrusted destination that must be rejected before any HTTP request.
        TempICPartner."Connection Url Key" := TempICPartner.SetSecret(EmptyGuid, 'https://example.invalid/');
        TempICPartner."Company Id Key" := TempICPartner.SetSecret(EmptyGuid, Format(CreateGuid()));
        ClearLastError();

        // [WHEN] A job queue entry is submitted to the partner.
        // [THEN] Submission returns false instead of raising, and the destination-validation error is retained.
        Assert.IsFalse(
            CrossIntercompanyConnector.SubmitJobQueueEntryToICPartner(TempICPartner, '{}', 'id', ''),
            'A failed POST must return false without attempting to parse the response.');
        Assert.ExpectedError(InvalidICPartnerDestinationUrlErr);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure TrustedCrossIntercompanyDestinationUrlIsAllowed()
    var
        CrossIntercompanyConnector: Codeunit "CrossIntercompany Connector";
    begin
        // [FEATURE] [AI test 0.4]
        LibraryLowerPermissions.SetO365Basic();
        Assert.IsTrue(
            CrossIntercompanyConnector.IsDestinationUrlAllowed('https://api.businesscentral.dynamics.com/v2.0/tenant/environment/api/v2.0/companies', '.dynamics.com'),
            'The trusted Business Central API URL must be allowed.');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure UntrustedCrossIntercompanyDestinationUrlsAreBlocked()
    var
        CrossIntercompanyConnector: Codeunit "CrossIntercompany Connector";
    begin
        // [FEATURE] [AI test 0.4]
        LibraryLowerPermissions.SetO365Basic();
        Assert.IsFalse(CrossIntercompanyConnector.IsDestinationUrlAllowed('http://api.businesscentral.dynamics.com/v2.0/companies', '.dynamics.com'), 'A non-HTTPS URL must be rejected.');
        Assert.IsFalse(CrossIntercompanyConnector.IsDestinationUrlAllowed('https://api.businesscentral.dynamics.com.example.com/v2.0/companies', '.dynamics.com'), 'A look-alike host must be rejected.');
        Assert.IsFalse(CrossIntercompanyConnector.IsDestinationUrlAllowed('', '.dynamics.com'), 'A blank URL must be rejected.');
        Assert.IsFalse(CrossIntercompanyConnector.IsDestinationUrlAllowed('not-a-valid-uri', '.dynamics.com'), 'A malformed URL must be rejected.');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure TrustedCrossIntercompanyTokenEndpointIsAllowed()
    var
        CrossIntercompanyConnector: Codeunit "CrossIntercompany Connector";
        TokenEndpoint: Text;
    begin
        // [FEATURE] [AI test 0.4]
        LibraryLowerPermissions.SetO365Basic();
        TokenEndpoint := 'https://login.microsoftonline.com/' + Format(CreateGuid(), 0, 4) + '/oauth2/v2.0/token';

        Assert.AreEqual(TokenEndpoint, CrossIntercompanyConnector.GetValidatedTokenEndpointForAuthority(TokenEndpoint, 'https://login.microsoftonline.com/'), 'The trusted Microsoft Entra token endpoint must be returned unchanged.');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure TrustedCrossIntercompanyTokenEndpointAllowsDomainTenant()
    var
        CrossIntercompanyConnector: Codeunit "CrossIntercompany Connector";
        TokenEndpoint: Text;
    begin
        // [FEATURE] [AI test 0.4]
        LibraryLowerPermissions.SetO365Basic();
        TokenEndpoint := 'https://login.microsoftonline.com/contoso.onmicrosoft.com/oauth2/v2.0/token';

        Assert.AreEqual(TokenEndpoint, CrossIntercompanyConnector.GetValidatedTokenEndpointForAuthority(TokenEndpoint, 'https://login.microsoftonline.com/'), 'A domain-based tenant identifier must be accepted.');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure UntrustedCrossIntercompanyTokenEndpointsAreBlocked()
    var
        CrossIntercompanyConnector: Codeunit "CrossIntercompany Connector";
        TokenEndpoint: Text;
    begin
        // [FEATURE] [AI test 0.4]
        LibraryLowerPermissions.SetO365Basic();
        TokenEndpoint := 'https://login.microsoftonline.com/common/oauth2/v2.0/token';
        asserterror CrossIntercompanyConnector.GetValidatedTokenEndpointForAuthority(TokenEndpoint, 'https://login.microsoftonline.com/');
        Assert.ExpectedError('The token endpoint must identify a Microsoft Entra tenant on the trusted authority.');

        TokenEndpoint := 'https://login.microsoftonline.com.example.com/' + Format(CreateGuid(), 0, 4) + '/oauth2/v2.0/token';
        asserterror CrossIntercompanyConnector.GetValidatedTokenEndpointForAuthority(TokenEndpoint, 'https://login.microsoftonline.com/');
        Assert.ExpectedError('The token endpoint must identify a Microsoft Entra tenant on the trusted authority.');

        // An empty tenant segment must be rejected (verifies the tenant identifier extraction boundary).
        TokenEndpoint := 'https://login.microsoftonline.com//oauth2/v2.0/token';
        asserterror CrossIntercompanyConnector.GetValidatedTokenEndpointForAuthority(TokenEndpoint, 'https://login.microsoftonline.com/');
        Assert.ExpectedError('The token endpoint must identify a Microsoft Entra tenant on the trusted authority.');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure CrossIntercompanyDestinationUrlPpeHostIsValidated()
    var
        CrossIntercompanyConnector: Codeunit "CrossIntercompany Connector";
    begin
        // [FEATURE] [AI test 0.4]
        LibraryLowerPermissions.SetO365Basic();
        Assert.IsTrue(
            CrossIntercompanyConnector.IsDestinationUrlAllowed('https://api.businesscentral.dynamics-tie.com/v2.0/tenant/environment/api/v2.0/companies', '.dynamics-tie.com'),
            'The trusted PPE Business Central API URL must be allowed.');
        Assert.IsFalse(
            CrossIntercompanyConnector.IsDestinationUrlAllowed('https://api.businesscentral.dynamics-tie.com.example.com/v2.0/companies', '.dynamics-tie.com'),
            'A look-alike PPE host must be rejected.');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure CrossIntercompanyTokenEndpointPpeAuthorityIsValidated()
    var
        CrossIntercompanyConnector: Codeunit "CrossIntercompany Connector";
        TokenEndpoint: Text;
    begin
        // [FEATURE] [AI test 0.4]
        LibraryLowerPermissions.SetO365Basic();
        TokenEndpoint := 'https://login.windows-ppe.net/' + Format(CreateGuid(), 0, 4) + '/oauth2/v2.0/token';
        Assert.AreEqual(TokenEndpoint, CrossIntercompanyConnector.GetValidatedTokenEndpointForAuthority(TokenEndpoint, 'https://login.windows-ppe.net/'), 'The trusted PPE token endpoint must be returned unchanged.');

        asserterror CrossIntercompanyConnector.GetValidatedTokenEndpointForAuthority('https://login.windows-ppe.net/common/oauth2/v2.0/token', 'https://login.windows-ppe.net/');
        Assert.ExpectedError('The token endpoint must identify a Microsoft Entra tenant on the trusted authority.');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure PostICJournalLineWithInboxTypeFileLocation()
    var
        ICPartner: Record "IC Partner";
    begin
        // Post IC General Journal Line for an IC Partner with blank Indox Details and Inbox Type 'File Location'.
        Initialize();

        LibraryLowerPermissions.SetIntercompanyPostingsSetup();
        LibraryLowerPermissions.AddIntercompanyPostingsEdit();
        LibraryLowerPermissions.AddJournalsPost();
        LibraryLowerPermissions.AddO365Setup();
        PostICJournalLineWithDifferentInboxType(ICPartner."Inbox Type"::"File Location");
    end;

    [Test]
    [Scope('OnPrem')]
    procedure PostICJournalLineWithInboxTypeDatabase()
    var
        ICPartner: Record "IC Partner";
    begin
        // Post IC General Journal Line for an IC Partner with blank Indox Details and Inbox Type 'Database'.
        Initialize();

        LibraryLowerPermissions.SetIntercompanyPostingsSetup();
        LibraryLowerPermissions.AddIntercompanyPostingsEdit();
        LibraryLowerPermissions.AddJournalsPost();
        LibraryLowerPermissions.AddO365Setup();
        PostICJournalLineWithDifferentInboxType(ICPartner."Inbox Type"::Database);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure PostICJournalLineWithInboxTypeEmail()
    var
        ICPartner: Record "IC Partner";
    begin
        // Post IC General Journal Line for an IC Partner with blank Indox Details and Inbox Type 'E-mail'.
        Initialize();

        LibraryLowerPermissions.SetIntercompanyPostingsSetup();
        LibraryLowerPermissions.AddIntercompanyPostingsEdit();
        LibraryLowerPermissions.AddJournalsPost();
        LibraryLowerPermissions.AddO365Setup();
        PostICJournalLineWithDifferentInboxType(ICPartner."Inbox Type"::Email);
    end;

    local procedure PostICJournalLineWithDifferentInboxType(InboxType: Enum "IC Partner Inbox Type")
    var
        GenJournalLine: Record "Gen. Journal Line";
        ICPartner: Record "IC Partner";
    begin
        // Setup: Create and modify IC Partner and Create IC General Journal Line. Take 1 for positive Sign Factor.
        ICPartner.Get(CreateICPartner());
        ICPartner.Validate("Inbox Type", InboxType);
        ICPartner.Modify(true);
        CreateAndUpdateICJournalLine(
          GenJournalLine, GenJournalLine."Document Type"::Invoice, GenJournalLine."Account Type"::"IC Partner", ICPartner.Code, 1);

        // Exercise.
        LibraryERM.PostGeneralJnlLine(GenJournalLine);

        // Verify: Verify GL Entry.
        VerifyGLEntry(GenJournalLine."Document No.", GenJournalLine."Account No.");
    end;

    [Test]
    [Scope('OnPrem')]
    procedure SendTransactionToBlockedICPartner()
    var
        GenJournalLine: Record "Gen. Journal Line";
        ICPartner: Record "IC Partner";
    begin
        // Check that an error appears when sending transaction to a blocked IC Partner.

        // Setup: Create Blocked IC Partner.
        Initialize();
        ICPartner.Get(UpdateICPartnerBlocked(CreateICPartner(), true));

        // Exercise: Create IC General Journal Line with Blocked IC Partner, take 1 for positive sign factor.
        LibraryLowerPermissions.SetIntercompanyPostingsEdit();
        LibraryLowerPermissions.AddJournalsEdit();
        asserterror CreateICJournalLine(
            GenJournalLine, GenJournalLine."Document Type"::Invoice, GenJournalLine."Account Type"::"IC Partner", ICPartner.Code, 1);

        // Verify: Verify error message.
        Assert.ExpectedTestFieldError(ICPartner.FieldCaption(Blocked), Format(false));
    end;

    [Test]
    [Scope('OnPrem')]
    procedure PostNonICJournalLine()
    var
        GenJournalLine: Record "Gen. Journal Line";
        ICOutboxTransaction: Record "IC Outbox Transaction";
    begin
        // Check no IC Outbox Transaction is created after posting a non-IC line from IC General Journals.

        // Setup: Create Non-IC General Journal Line without IC Partner G/L Account No.
        Initialize();
        CreateNonICJournalLine(GenJournalLine);

        // Exercise.
        LibraryLowerPermissions.SetJournalsPost();
        LibraryLowerPermissions.AddIntercompanyPostingsEdit();
        LibraryERM.PostGeneralJnlLine(GenJournalLine);

        // Verify: Verify IC Outbox Transactions.
        Assert.IsFalse(
          FindICOutboxTransaction(
            ICOutboxTransaction, GenJournalLine."IC Partner Code", GenJournalLine."Document Type", GenJournalLine."Document No."),
          StrSubstNo(EntryMustNotExistErr, ICOutboxTransaction.TableCaption()));
    end;

    [Test]
    [Scope('OnPrem')]
    procedure PostNonICJournalLineWithICPartnerCodeAccountNo()
    var
        GLAccount: Record "G/L Account";
        GenJournalLine: Record "Gen. Journal Line";
    begin
        // Check that an error appears when posting a non-IC line with IC Partner G/L Account No.

        // Setup: Create Non-IC General Journal Line with IC Partner G/L Account No., take 1 for positive sign factor.
        Initialize();
        LibraryERM.CreateGLAccount(GLAccount);
        CreateAndUpdateICJournalLine(
          GenJournalLine, GenJournalLine."Document Type"::" ", GenJournalLine."Account Type"::"G/L Account", GLAccount."No.", 1);

        // Exercise.
        LibraryLowerPermissions.SetJournalsPost();
        LibraryLowerPermissions.AddIntercompanyPostingsView();
        asserterror LibraryERM.PostGeneralJnlLine(GenJournalLine);

        // Verify: Verify error message.
        Assert.ExpectedTestFieldError(GenJournalLine.FieldCaption("IC Account No."), '');
    end;

    [Test]
    [HandlerFunctions('MessageHandler')]
    [Scope('OnPrem')]
    procedure PostNonICAndICJournalLine()
    var
        GenJournalLine: Record "Gen. Journal Line";
        ICGLAccount: Record "IC G/L Account";
        ICOutboxJnlLine: Record "IC Outbox Jnl. Line";
        ICAccountNo: Code[20];
    begin
        // Check IC Outbox Journal Lines after posting a non-IC line and an IC line at the same time.

        // Setup: Create Non-IC and IC General Journal Lines with Random amount.
        Initialize();
        CreateICGLAccount(ICGLAccount);
        CreateNonICJournalLine(GenJournalLine);
        LibraryERM.CreateGeneralJnlLine(
          GenJournalLine, GenJournalLine."Journal Template Name", GenJournalLine."Journal Batch Name", GenJournalLine."Document Type",
          GenJournalLine."Account Type"::"IC Partner", CreateICPartner(), LibraryRandom.RandDec(100, 2));
        UpdateICJournalLine(GenJournalLine, GenJournalLine."Document No.", ICGLAccount."Map-to G/L Acc. No.", ICGLAccount."No.");

        // Exercise.
        LibraryLowerPermissions.SetJournalsPost();
        LibraryLowerPermissions.AddIntercompanyPostingsEdit();
        LibraryERM.PostGeneralJnlLine(GenJournalLine);

        // Verify: Verify Account and IC Partner GL Account Entries in IC Outbox Journal Line.
        VerifyICOutboxJournalLine(
          GenJournalLine."IC Partner Code", ICOutboxJnlLine."Account Type"::"IC Partner", GenJournalLine."IC Partner Code",
          GenJournalLine."Document No.", GenJournalLine.Amount);
        ICAccountNo := GenJournalLine."IC Account No.";
        VerifyICOutboxJournalLine(
          GenJournalLine."IC Partner Code", ICOutboxJnlLine."Account Type"::"G/L Account", ICAccountNo,
          GenJournalLine."Document No.", -GenJournalLine.Amount);

        // Tear Down.
        LibraryLowerPermissions.SetO365Setup();
        DeleteGeneralJournalBatch(GenJournalLine."Journal Template Name", GenJournalLine."Journal Batch Name");
    end;

    [Test]
    [Scope('OnPrem')]
    procedure DeletionOfICDimension()
    var
        Dimension: Record Dimension;
        DimensionValue: Record "Dimension Value";
        ICDimension: Record "IC Dimension";
        ICDimensionValue: Record "IC Dimension Value";
        LibraryDimension: Codeunit "Library - Dimension";
    begin
        // Check IC Dimension Value deletion after deleting IC Dimension.

        // Setup: Create new IC Dimension and IC Dimension Values, Map them with existing Dimension and its value.
        Initialize();
        LibraryDimension.FindDimension(Dimension);
        LibraryDimension.FindDimensionValue(DimensionValue, Dimension.Code);
        LibraryDimension.CreateICDimension(ICDimension);
        ICDimension.Validate("Map-to Dimension Code", Dimension.Code);
        ICDimension.Modify(true);

        LibraryDimension.CreateICDimensionValue(ICDimensionValue, ICDimension.Code);
        ICDimensionValue.Validate("Map-to Dimension Value Code", DimensionValue.Code);
        ICDimensionValue.Modify(true);
        ICDimension.SetRange(Code, ICDimension.Code);

        // Exercise: Delete IC Dimension created earlier.
        LibraryLowerPermissions.SetIntercompanyPostingsSetup();
        ICDimension.Delete(true);

        // Verify: Verify that after deleting IC Dimension, IC Dimension Value deleted automatically.
        ICDimensionValue.SetRange("Dimension Code", ICDimension.Code);
        ICDimensionValue.SetRange(Code, ICDimensionValue.Code);
        Assert.IsFalse(ICDimensionValue.FindFirst(), StrSubstNo(EntryMustNotExistErr, ICDimensionValue.TableCaption()));
    end;

    [Test]
    [HandlerFunctions('YesConfirmHandler')]
    [Scope('OnPrem')]
    procedure BlockedICDimensionValueError()
    var
        ICDimension: Record "IC Dimension";
        ICDimensionValue: Record "IC Dimension Value";
        GenJournalLine: Record "Gen. Journal Line";
        ICInboxOutboxJnlLineDim: Record "IC Inbox/Outbox Jnl. Line Dim.";
    begin
        // Check Error Message while updating blocked IC Dimension Value after posting IC General Journal Line.

        // Setup: Create and map IC Dimension with newly created Dimension, block newly created IC Dimension Value and Post IC Journal Line for the Customer using this Dimension.
        Initialize();
        MapDimensionWithSameICDimension(CreateAndRenameICDimensionAndICDimensionValue(ICDimension, ICDimensionValue));
        ICDimensionValue.Validate(Blocked, true);
        ICDimensionValue.Modify(true);

        CreateAndPostICJournalLineWithDimension(GenJournalLine, ICDimension.Code, ICDimensionValue.Code);
        FindICJournalLineDimension(ICInboxOutboxJnlLineDim, GenJournalLine."IC Partner Code", ICDimension.Code);

        // Exercise: Update Dimension Value Code in IC Inbox Outbox Journal Line Dimension with same name.
        LibraryLowerPermissions.SetIntercompanyPostingsEdit();
        asserterror ICInboxOutboxJnlLineDim.Validate("Dimension Value Code", ICDimensionValue.Code);

        // Verify: Verify Error Message.
        Assert.ExpectedError(
          StrSubstNo(BlockedDimValueErr, ICDimensionValue.TableCaption(), ICDimensionValue."Dimension Code", ICDimensionValue.Code));

        // Tear Down: Rollback IC General Journal Batch created during test case.
        LibraryLowerPermissions.SetO365Setup();
        DeleteGeneralJournalBatch(GenJournalLine."Journal Template Name", GenJournalLine."Journal Batch Name");
    end;

    [Test]
    [HandlerFunctions('YesConfirmHandler')]
    [Scope('OnPrem')]
    procedure BlockedICDimensionError()
    var
        ICDimension: Record "IC Dimension";
        ICDimensionValue: Record "IC Dimension Value";
        GenJournalLine: Record "Gen. Journal Line";
        ICInboxOutboxJnlLineDim: Record "IC Inbox/Outbox Jnl. Line Dim.";
    begin
        // Check Error Message while updating blocked IC Dimension after posting IC General Journal Line.

        // Setup: Create and map IC Dimension with newly created Dimension, block newly created IC Dimension and Post IC Journal Line for the Customer using this Dimension.
        Initialize();
        MapDimensionWithSameICDimension(CreateAndRenameICDimensionAndICDimensionValue(ICDimension, ICDimensionValue));
        ICDimension.Validate(Blocked, true);
        ICDimension.Modify(true);

        CreateAndPostICJournalLineWithDimension(GenJournalLine, ICDimension.Code, ICDimensionValue.Code);
        FindICJournalLineDimension(ICInboxOutboxJnlLineDim, GenJournalLine."IC Partner Code", ICDimension.Code);

        // Exercise: Update Dimension Code in IC Inbox Outbox Journal Line Dimension with same name.
        LibraryLowerPermissions.SetIntercompanyPostingsEdit();
        asserterror ICInboxOutboxJnlLineDim.Validate("Dimension Code", ICDimension.Code);

        // Verify: Verify Error Message.
        Assert.ExpectedError(StrSubstNo(BlockedDimensionErr, ICDimension.TableCaption(), ICDimension.Code));

        // Tear Down: Rollback IC General Journal Batch created during test case.
        LibraryLowerPermissions.SetO365Setup();
        DeleteGeneralJournalBatch(GenJournalLine."Journal Template Name", GenJournalLine."Journal Batch Name");
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ICPartnerWithICPartner()
    var
        GenJournalBatch: Record "Gen. Journal Batch";
        GenJournalLine: Record "Gen. Journal Line";
        ICOutboxTransaction: Record "IC Outbox Transaction";
        ICGLAccount: Record "IC G/L Account";
    begin
        // Check Out of Balance error while posting General Journal Lines for two IC Partner.

        // Setup.
        Initialize();
        CreateICJournalBatch(GenJournalBatch);
        CreateICGLAccount(ICGLAccount);

        // Using RANDOM value for Amount.
        CreateAndUpdateICJournalUsingSameBatch(
          GenJournalLine, GenJournalBatch, GenJournalLine."Document Type"::" ", GenJournalLine."Account Type"::"IC Partner",
          CreateICPartner(), LibraryRandom.RandDec(100, 2), ICGLAccount."Map-to G/L Acc. No.", ICGLAccount."No.");
        CreateAndUpdateICJournalUsingSameBatch(
          GenJournalLine, GenJournalBatch, GenJournalLine."Document Type"::" ", GenJournalLine."Account Type"::"IC Partner",
          GenJournalLine."Account No.", GenJournalLine.Amount, ICGLAccount."Map-to G/L Acc. No.", ICGLAccount."No.");

        // Exercise.
        LibraryLowerPermissions.SetJournalsPost();
        LibraryLowerPermissions.AddIntercompanyPostingsEdit();
        asserterror LibraryERM.PostGeneralJnlLine(GenJournalLine);

        // Verify.
        ICOutboxTransaction.FindLast();
        Assert.VerifyFailure(RecordExistsErr, InsertDuplicateKeyPassedTxt);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ICPartnerWithICCustomer()
    var
        Customer: Record Customer;
        ICPartner: Record "IC Partner";
    begin
        // Check Out of Balance error while posting General Journal Lines for IC Partner with IC Customer.

        // Setup.
        Initialize();
        LibraryERM.CreateICPartner(ICPartner);

        LibraryLowerPermissions.SetIntercompanyPostingsSetup();
        LibraryLowerPermissions.AddO365Setup();
        ICPartnerWithCustomer(CreateCustomer(Customer.Blocked::" ", ICPartner.Code), ICPartner.Code);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ICPartnerWithNonICCustomer()
    var
        Customer: Record Customer;
        ICPartner: Record "IC Partner";
    begin
        // Check Out of Balance error while posting General Journal Lines for IC Partner with Non IC Customer.

        // Setup.
        Initialize();
        LibraryERM.CreateICPartner(ICPartner);
        LibrarySales.CreateCustomer(Customer);

        LibraryLowerPermissions.SetIntercompanyPostingsSetup();
        LibraryLowerPermissions.AddO365Setup();
        ICPartnerWithCustomer(Customer."No.", ICPartner.Code);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ICCustomerWithICVendor()
    var
        Customer: Record Customer;
        ICPartner: Record "IC Partner";
        Vendor: Record Vendor;
    begin
        // Check Out of Balance error while posting General Journal Lines for IC Partner with IC Vendor.

        // Setup.
        Initialize();
        LibraryERM.CreateICPartner(ICPartner);

        LibraryLowerPermissions.SetIntercompanyPostingsSetup();
        LibraryLowerPermissions.AddO365Setup();
        ICCustomerWithVendor(CreateCustomer(Customer.Blocked::" ", ICPartner.Code), CreateVendor(Vendor.Blocked::" ", ICPartner.Code));
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ICCustomerWithNonICVendor()
    var
        Customer: Record Customer;
        ICPartner: Record "IC Partner";
        Vendor: Record Vendor;
    begin
        // Check Out of Balance error while posting General Journal Lines for IC Partner with Non IC Vendor.

        // Setup.
        Initialize();
        LibraryERM.CreateICPartner(ICPartner);
        LibraryPurchase.CreateVendor(Vendor);

        LibraryLowerPermissions.SetIntercompanyPostingsSetup();
        LibraryLowerPermissions.AddO365Setup();
        ICCustomerWithVendor(CreateCustomer(Customer.Blocked::" ", ICPartner.Code), Vendor."No.");
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ICCustomerWithDiscountSetup()
    var
        Customer: Record Customer;
        GenJournalBatch: Record "Gen. Journal Batch";
        GenJournalLine: Record "Gen. Journal Line";
        ICGLAccount: Record "IC G/L Account";
        ICPartner: Record "IC Partner";
        PaymentTerms: Record "Payment Terms";
        CustomerNo: Code[20];
    begin
        // Setup discount: Post an Invoice to IC Customer and Verify IC Outbox Journal Line.

        // Setup.
        Initialize();
        CreateICJournalBatch(GenJournalBatch);
        LibraryERM.CreateICPartner(ICPartner);
        CustomerNo := CreateCustomer(Customer.Blocked::" ", ICPartner.Code);
        UpdatePaymentTermOnCustomer(PaymentTerms, CustomerNo);
        CreateICGLAccount(ICGLAccount);

        // Using RANDOM value for Amount.
        CreateAndUpdateICJournalUsingSameBatch(
          GenJournalLine, GenJournalBatch, GenJournalLine."Document Type"::Invoice, GenJournalLine."Account Type"::Customer, CustomerNo,
          LibraryRandom.RandDec(100, 2), ICGLAccount."Map-to G/L Acc. No.", ICGLAccount."No.");

        // Exercise.
        LibraryLowerPermissions.SetJournalsPost();
        LibraryLowerPermissions.AddIntercompanyPostingsEdit();
        LibraryERM.PostGeneralJnlLine(GenJournalLine);

        // Verify: Verify Amount, VAT Amount, Due Date, Payment Discount Date and Payment Discount % in IC Outbox Journal Line, Using 0 for Payment Discount % and 0D for Due Date and Discount Date.
        VerifyICOutboxJournalLineForDiscountEntry(
          ICPartner.Code, GenJournalLine."Account Type"::Customer.AsInteger(), CustomerNo, CustomerNo, 0, GenJournalLine.Amount,
          PaymentTerms."Discount %", CalcDate(PaymentTerms."Discount Date Calculation", WorkDate()),
          CalcDate(PaymentTerms."Due Date Calculation", WorkDate()));
        VerifyICOutboxJournalLineForDiscountEntry(
          ICPartner.Code, GenJournalLine."Account Type"::"G/L Account".AsInteger(), ICGLAccount."No.", CustomerNo, 0, -GenJournalLine.Amount, 0, 0D, 0D);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ICVendorWithoutDiscountSetup()
    var
        Vendor: Record Vendor;
        GenJournalBatch: Record "Gen. Journal Batch";
        GenJournalLine: Record "Gen. Journal Line";
        ICGLAccount: Record "IC G/L Account";
        ICPartner: Record "IC Partner";
        VendorNo: Code[20];
    begin
        // Post an Invoice to IC Vendor and Verify IC Outbox Journal Line.

        // Setup.
        Initialize();
        CreateICJournalBatch(GenJournalBatch);
        LibraryERM.CreateICPartner(ICPartner);
        VendorNo := CreateVendor(Vendor.Blocked::" ", ICPartner.Code);
        CreateICGLAccount(ICGLAccount);

        // Using RANDOM value for Amount.
        CreateAndUpdateICJournalUsingSameBatch(
          GenJournalLine, GenJournalBatch, GenJournalLine."Document Type"::Invoice, GenJournalLine."Account Type"::Vendor, VendorNo,
          -LibraryRandom.RandDec(100, 2), ICGLAccount."Map-to G/L Acc. No.", ICGLAccount."No.");

        // Exercise.
        LibraryLowerPermissions.SetJournalsPost();
        LibraryLowerPermissions.AddIntercompanyPostingsEdit();
        LibraryERM.PostGeneralJnlLine(GenJournalLine);

        // Verify: Verify Amount, VAT Amount, Due Date, Payment Discount Date and Payment Discount % in IC Outbox Journal Line, Using 0 for Payment Discount % and 0D for Due Date and Discount Date.
        VerifyICOutboxJournalLineForDiscountEntry(
          ICPartner.Code, GenJournalLine."Account Type"::Vendor.AsInteger(), VendorNo, VendorNo, 0, GenJournalLine.Amount, 0, WorkDate(), WorkDate());
        VerifyICOutboxJournalLineForDiscountEntry(
          ICPartner.Code, GenJournalLine."Account Type"::"G/L Account".AsInteger(), ICGLAccount."No.", VendorNo, 0, -GenJournalLine.Amount, 0, 0D, 0D);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ICCustomerWithDiscountAndVATSetup()
    var
        Customer: Record Customer;
        GenJournalBatch: Record "Gen. Journal Batch";
        GenJournalLine: Record "Gen. Journal Line";
        ICGLAccount: Record "IC G/L Account";
        ICPartner: Record "IC Partner";
        PaymentTerms: Record "Payment Terms";
        VATPostingSetup: Record "VAT Posting Setup";
        VATAmount: Decimal;
        CustomerNo: Code[20];
    begin
        // Post an IC Invoice with both VAT and Payment discount. Verify IC Outbox Journal Line.

        // Setup.
        Initialize();
        CreateICJournalBatch(GenJournalBatch);
        LibraryERM.CreateICPartner(ICPartner);
        CustomerNo := CreateCustomer(Customer.Blocked::" ", ICPartner.Code);
        UpdatePaymentTermOnCustomer(PaymentTerms, CustomerNo);
        LibraryERM.FindVATPostingSetup(VATPostingSetup, VATPostingSetup."VAT Calculation Type"::"Normal VAT");
        CreateICGLAccountWithVATSetup(ICGLAccount, VATPostingSetup);

        // Using RANDOM value for Amount.
        CreateAndUpdateICJournalUsingSameBatch(
          GenJournalLine, GenJournalBatch, GenJournalLine."Document Type"::Invoice, GenJournalLine."Account Type"::Customer, CustomerNo,
          LibraryRandom.RandDec(100, 2), ICGLAccount."Map-to G/L Acc. No.", ICGLAccount."No.");
        VATAmount := GenJournalLine.Amount * VATPostingSetup."VAT %" / (100 + VATPostingSetup."VAT %");

        // Exercise.
        LibraryLowerPermissions.SetJournalsPost();
        LibraryLowerPermissions.AddIntercompanyPostingsEdit();
        LibraryERM.PostGeneralJnlLine(GenJournalLine);

        // Verify: Verify Amount, VAT Amount, Due Date, Payment Discount Date and Payment Discount % in IC Outbox Journal Line, Using 0 for Payment Discount % and 0D for Due Date and Discount Date.
        VerifyICOutboxJournalLineForDiscountEntry(
          ICPartner.Code, GenJournalLine."Account Type"::Customer.AsInteger(), CustomerNo, CustomerNo, 0, GenJournalLine.Amount,
          PaymentTerms."Discount %", CalcDate(PaymentTerms."Discount Date Calculation", WorkDate()),
          CalcDate(PaymentTerms."Due Date Calculation", WorkDate()));
        VerifyICOutboxJournalLineForDiscountEntry(
          ICPartner.Code, GenJournalLine."Account Type"::"G/L Account".AsInteger(), ICGLAccount."No.", CustomerNo, -VATAmount, -GenJournalLine.Amount, 0,
          0D, 0D);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure OutboxTransToInbox_UT_Positive()
    var
        ICOutboxTransaction: Record "IC Outbox Transaction";
        ICInboxTransaction: Record "IC Inbox Transaction";
        ICInboxOutboxMgt: Codeunit ICInboxOutboxMgt;
    begin
        // [FEATURE] [UT]
        // [SCENARIO 378528] COD 427 ICInboxOutboxMgt.OutboxTransToInbox() creates ICInboxTrans for a new transaction
        Initialize();
        MockICOutboxTrans(ICOutboxTransaction);

        LibraryLowerPermissions.SetIntercompanyPostingsEdit();
        ICInboxOutboxMgt.OutboxTransToInbox(ICOutboxTransaction, ICInboxTransaction, ICOutboxTransaction."IC Partner Code");

        VerifyICInboxTrans(ICInboxTransaction, ICOutboxTransaction);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure OutboxTransToInbox_UT_Negative_Inbox()
    var
        ICOutboxTransaction: Record "IC Outbox Transaction";
        ICInboxTransaction: Record "IC Inbox Transaction";
        ICInboxOutboxMgt: Codeunit ICInboxOutboxMgt;
    begin
        // [FEATURE] [UT]
        // [SCENARIO 378528] COD 427 ICInboxOutboxMgt.OutboxTransToInbox() throws an error in case when transaction is already in partner's Inbox
        Initialize();

        MockICOutboxTrans(ICOutboxTransaction);
        MockICInboxTrans(ICOutboxTransaction);

        LibraryLowerPermissions.SetIntercompanyPostingsEdit();
        asserterror ICInboxOutboxMgt.OutboxTransToInbox(ICOutboxTransaction, ICInboxTransaction, ICOutboxTransaction."IC Partner Code");
        Assert.ExpectedErrorCode('Dialog');
        Assert.ExpectedError(
          StrSubstNo(
            TransAlreadyExistErr, ICOutboxTransaction."Transaction No.", ICOutboxTransaction.FieldCaption("IC Partner Code"),
            ICOutboxTransaction."IC Partner Code", ICInboxTransaction.TableCaption()));
    end;

    [Test]
    [Scope('OnPrem')]
    procedure OutboxTransToInbox_UT_Negative_HandledInbox()
    var
        ICOutboxTransaction: Record "IC Outbox Transaction";
        ICInboxTransaction: Record "IC Inbox Transaction";
        HandledICInboxTrans: Record "Handled IC Inbox Trans.";
        ICInboxOutboxMgt: Codeunit ICInboxOutboxMgt;
    begin
        // [FEATURE] [UT]
        // [SCENARIO 378528] COD 427 ICInboxOutboxMgt.OutboxTransToInbox() throws an error in case when transaction is already in partner's HandledInbox
        Initialize();

        MockICOutboxTrans(ICOutboxTransaction);
        MockHandledICInboxTrans(ICOutboxTransaction);

        LibraryLowerPermissions.SetIntercompanyPostingsEdit();
        asserterror ICInboxOutboxMgt.OutboxTransToInbox(ICOutboxTransaction, ICInboxTransaction, ICOutboxTransaction."IC Partner Code");

        Assert.ExpectedErrorCode('Dialog');
        Assert.ExpectedError(
          StrSubstNo(
            TransAlreadyExistErr, ICOutboxTransaction."Transaction No.", HandledICInboxTrans.FieldCaption("IC Partner Code"),
            ICOutboxTransaction."IC Partner Code", HandledICInboxTrans.TableCaption()));
    end;

    [Test]
    [Scope('OnPrem')]
    procedure DeleteICPartnerWithCustomerDeleted()
    var
        ICPartner: Record "IC Partner";
        Customer: Record Customer;
    begin
        // [FEATURE] [UT]
        // [SCENARIO 230162] Stan delete IC Partner if "Customer No." field filled with nonexistent Customer number
        Initialize();

        // [GIVEN] Create IC Partner, fill "Customer No." field
        ICPartner.Init();
        ICPartner.Code := LibraryUtility.GenerateRandomCode(ICPartner.FieldNo(Code), DATABASE::"IC Partner");
        LibrarySales.CreateCustomer(Customer);
        ICPartner."Customer No." := Customer."No.";
        ICPartner.Insert();

        // [GIVEN] Delete Customer
        Customer.Delete();
        LibraryLowerPermissions.SetIntercompanyPostingsEdit();
        LibraryLowerPermissions.SetIntercompanyPostingsSetup();

        // [WHEN] Delete IC Partner
        ICPartner.Delete(true);

        // [THEN] IC Partner is deleted
        ICPartner.SetRecFilter();
        Assert.RecordIsEmpty(ICPartner);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure CannotDeleteICPartnerWithVendorNo()
    var
        ICPartner: Record "IC Partner";
    begin
        // [FEATURE] [UT]
        // [SCENARIO 230162] Stan can't delete IC Partner if "Vendor No." field filled with existing Vendor number
        Initialize();

        // [GIVEN] Create IC Partner, fill "Vendor No." field
        ICPartner.Init();
        ICPartner.Code := LibraryUtility.GenerateRandomCode(ICPartner.FieldNo(Code), DATABASE::"IC Partner");
        ICPartner."Vendor No." := LibraryPurchase.CreateVendorNo();
        ICPartner.Insert();
        LibraryLowerPermissions.SetIntercompanyPostingsEdit();

        // [WHEN] Delete IC Partner
        asserterror ICPartner.Delete(true);

        // [THEN] An error "You can't delete IC Partner because it is used for Vendor" occured
        Assert.ExpectedError(StrSubstNo(VendorDeleteErr, ICPartner.Code, ICPartner."Vendor No."));
    end;

    [Test]
    [Scope('OnPrem')]
    procedure DeleteICPartnerWithVendorDeleted()
    var
        ICPartner: Record "IC Partner";
        Vendor: Record Vendor;
    begin
        // [FEATURE] [UT]
        // [SCENARIO 230162] Stan delete IC Partner if "Vendor No." filled with nonexistent Vendor number
        Initialize();

        // [GIVEN] Create IC Partner, fill "Vendor No." field
        ICPartner.Init();
        ICPartner.Code := LibraryUtility.GenerateRandomCode(ICPartner.FieldNo(Code), DATABASE::"IC Partner");
        LibraryPurchase.CreateVendor(Vendor);
        ICPartner."Vendor No." := Vendor."No.";
        ICPartner.Insert();

        // [GIVEN] Delete Vendor
        Vendor.Delete();
        LibraryLowerPermissions.SetIntercompanyPostingsEdit();
        LibraryLowerPermissions.SetIntercompanyPostingsSetup();

        // [WHEN] Delete IC Partner
        ICPartner.Delete(true);

        // [THEN] IC Partner is deleted
        ICPartner.SetRecFilter();
        Assert.RecordIsEmpty(ICPartner);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure PurchaseInvoicePostCorrectlyWithFullSizeYourReference()
    var
        PurchaseHeader: Record "Purchase Header";
        PurchInvHeader: Record "Purch. Inv. Header";
        DocumentNo: Code[20];
    begin
        // [SCENARIO 355257] Post Purchase order with "IC Direction" = Incoming and "Your Reference" length = 35 
        // [SCENARIO 355257] and "Your Reference" with max length greater than length of Order No
        Initialize();

        // [GIVEN] Create Purchase Invoice with "IC Direction" = Incoming, "Vendor Order No."
        LibraryPurchase.CreatePurchaseInvoice(PurchaseHeader);
        PurchaseHeader."IC Direction" := PurchaseHeader."IC Direction"::Incoming;
        PurchaseHeader."Vendor Order No." :=
          CopyStr(LibraryRandom.RandText(MaxStrLen(PurchaseHeader."Vendor Order No.")), 1, MaxStrLen(PurchaseHeader."Vendor Order No."));

        // [GIVEN] Set "Your Reference" to max length
        PurchaseHeader."Your Reference" :=
          CopyStr(LibraryRandom.RandText(MaxStrLen(PurchaseHeader."Your Reference")), 1, MaxStrLen(PurchaseHeader."Your Reference"));
        LibraryLowerPermissions.SetOutsideO365Scope();

        // [WHEN] Post Purchase Document
        DocumentNo := LibraryPurchase.PostPurchaseDocument(PurchaseHeader, false, true);

        // [THEN] The Document posted correctly
        PurchInvHeader.Get(DocumentNo);

        LibraryLowerPermissions.SetIntercompanyPostingsEdit();
        LibraryLowerPermissions.SetIntercompanyPostingsSetup();
    end;

    [Test]
    [HandlerFunctions('YesConfirmHandler')]
    [Scope('OnPrem')]
    procedure CopyGLAccountsToICGLAccounts()
    var
        GLAccountHeading: Record "G/L Account";
        GLAccountBegin: Record "G/L Account";
        GLAccountPosting: Record "G/L Account";
        GLAccountEnd: Record "G/L Account";
        ICGLAccount: Record "IC G/L Account";
        ICChartOfAccounts: TestPage "IC Chart of Accounts";
        InitialICGLAccountsNumber: Integer;
        FinalICGLAccountsNumber: Integer;
    begin
        // [SCENARIO] Copy the Chart of Accounts to be used as IC Chart of Accounts
        Initialize();

        // [GIVEN] Empty G/L Accounts table
        if not GLAccountHeading.IsEmpty() then
            GLAccountHeading.DeleteAll(false);

        // [GIVEN] An existing number of IC G/L Accounts
        InitialICGLAccountsNumber := ICGLAccount.Count();

        // [GIVEN] Multiple G/L Accounts with different Account types
        CreateMultipleGLAccounts(GLAccountHeading, GLAccountBegin, GLAccountPosting, GLAccountEnd);

        // [WHEN] Invoke the action "Copy from Chart of Accounts"
        ICChartOfAccounts.OpenView();
        ICChartOfAccounts."Copy from Chart of Accounts".Invoke();
        FinalICGLAccountsNumber := ICGLAccount.Count();

        // [THEN] The are multiple IC G/L Account entries compare to the initial empty table
        Assert.IsFalse(Assert.Equal(InitialICGLAccountsNumber, FinalICGLAccountsNumber), StrSubstNo(ExpectedDiffBetweenNumberOfEntriesErr, ICGLAccount.TableCaption, InitialICGLAccountsNumber, FinalICGLAccountsNumber));
        Assert.IsTrue(Assert.Equal(4, FinalICGLAccountsNumber), StrSubstNo(WrongExpectedNumberOfEntriesErr, 4, FinalICGLAccountsNumber));

        // [THEN] An IC G/L Account of type Heading is generated
        ICGLAccount.SetRange("No.", GLAccountHeading."No.");
        ICGLAccount.FindFirst();
        CompareGLAccountAndICGLAccountFields(GLAccountHeading, ICGLAccount);

        // [THEN] An IC G/L Account of type "Begin-Total" is generated
        ICGLAccount.SetRange("No.", GLAccountBegin."No.");
        ICGLAccount.FindFirst();
        CompareGLAccountAndICGLAccountFields(GLAccountBegin, ICGLAccount);

        // [THEN] An IC G/L Account of type Posting is generated
        ICGLAccount.SetRange("No.", GLAccountPosting."No.");
        ICGLAccount.FindFirst();
        CompareGLAccountAndICGLAccountFields(GLAccountPosting, ICGLAccount);

        // [THEN] An IC G/L Account of type "End-Total" is generated
        ICGLAccount.SetRange("No.", GLAccountEnd."No.");
        ICGLAccount.FindFirst();
        CompareGLAccountAndICGLAccountFields(GLAccountEnd, ICGLAccount);
        LibraryLowerPermissions.SetIntercompanyPostingsEdit();
    end;

    [Test]
    [HandlerFunctions('YesConfirmHandler')]
    [Scope('OnPrem')]
    procedure CopyGLAccountsToICGLAccounts_WithExistingICGLAccounts()
    var
        GLAccount: Record "G/L Account";
        ICGLAccount: Record "IC G/L Account";
        ICChartOfAccounts: TestPage "IC Chart of Accounts";
        ICGLAccountNo: Code[20];
        InitialICGLAccountsNumber: Integer;
        FinalICGLAccountsNumber: Integer;
    begin
        // [SCENARIO] Copy the Chart of Accounts to be used as IC Chart of Accounts. Any existing IC Account should be removed.
        Initialize();

        // [GIVEN] Empty G/L Accounts table
        if not GLAccount.IsEmpty() then
            GLAccount.DeleteAll(false);

        // [GIVEN] Empty IC G/L Accounts table
        if not ICGLAccount.IsEmpty() then
            ICGLAccount.DeleteAll(false);

        // [GIVEN] An existing IC G/L Account
        LibraryERM.CreateICGLAccount(ICGLAccount);
        ICGLAccountNo := ICGLAccount."No.";

        // [GIVEN] An existing number of IC G/L Accounts
        InitialICGLAccountsNumber := ICGLAccount.Count();

        // [GIVEN] Multiple G/L Accounts
        CreateMultipleGLAccounts();

        // [WHEN] Invoke the action "Copy from Chart of Accounts"
        ICChartOfAccounts.OpenView();
        ICChartOfAccounts."Copy from Chart of Accounts".Invoke();
        FinalICGLAccountsNumber := ICGLAccount.Count();

        // [THEN] The are multiple IC G/L Account entries, and the old ones were overwritten.
        Assert.IsFalse(Assert.Equal(InitialICGLAccountsNumber, FinalICGLAccountsNumber), StrSubstNo(ExpectedDiffBetweenNumberOfEntriesErr, ICGLAccount.TableCaption, InitialICGLAccountsNumber, FinalICGLAccountsNumber));
        Assert.IsTrue(Assert.Equal(4, FinalICGLAccountsNumber), StrSubstNo(WrongExpectedNumberOfEntriesErr, 4, FinalICGLAccountsNumber));

        // [THEN] The initial IC G/L Account has been deleted
        ICGLAccount.Reset();
        ICGLAccount.SetRange("No.", ICGLAccountNo);
        Assert.IsFalse(ICGLAccount.FindFirst(), StrSubstNo(UnexpectedEntryErr, ICGLAccount.FieldCaption("No."), ICGLAccount."No.", ICGLAccount.TableCaption));
        LibraryLowerPermissions.SetIntercompanyPostingsEdit();
    end;

    [Test]
    [HandlerFunctions('YesConfirmHandler')]
    [Scope('OnPrem')]
    procedure SynchronizeICAccountsWithICPartner()
    var
        ICSetup: Record "IC Setup";
        ICPartner: Record "IC Partner";
        ICGLAccount: Record "IC G/L Account";
        ICGLAccountHeading: Record "IC G/L Account";
        ICGLAccountBegin: Record "IC G/L Account";
        ICGLAccountPosting: Record "IC G/L Account";
        ICGLAccountEnd: Record "IC G/L Account";
        ERMIntercompany: Codeunit "ERM Intercompany";
        ICChartOfAccounts: TestPage "IC Chart of Accounts";
    begin
        // [SCENARIO] Synchronize IC G/L Accounts from IC Partner.
        Initialize();

        // [GIVEN] An IC Partner selected for syncronization
        LibraryERM.CreateICPartner(ICPartner);
        ICSetup.Get();
        ICSetup.Validate("Partner Code for Acc. Syn.", ICPartner.Code);
        ICSetup.Modify();

        // [GIVEN] Empty IC G/L Accounts table
        if not ICGLAccountHeading.IsEmpty() then
            ICGLAccountHeading.DeleteAll(false);

        // [GIVEN] Multiple IC G/L Accounts with different Account types
        CreateMultipleICGLAccounts(ICGLAccountHeading, ICGLAccountBegin, ICGLAccountPosting, ICGLAccountEnd);

        // [GIVEN] Bind to the integration event to mock data as if it came from another partner
        BindSubscription(ERMIntercompany);

        // [WHEN] Invoke the action "Synchronization Setup"
        ICChartOfAccounts.OpenView();
        ICChartOfAccounts.SynchronizationSetup.Invoke();

        // [THEN] The IC G/L Accounts were transfer.
        Assert.IsTrue(ICGLAccount.Get(ICGLAccountHeading."No."), StrSubstNo(MissingICGLAccountEntry, ICGLAccountHeading."No."));
        Assert.IsTrue(ICGLAccount.Get(ICGLAccountBegin."No."), StrSubstNo(MissingICGLAccountEntry, ICGLAccountBegin."No."));
        Assert.IsTrue(ICGLAccount.Get(ICGLAccountPosting."No."), StrSubstNo(MissingICGLAccountEntry, ICGLAccountPosting."No."));
        Assert.IsTrue(ICGLAccount.Get(ICGLAccountEnd."No."), StrSubstNo(MissingICGLAccountEntry, ICGLAccountEnd."No."));
        LibraryLowerPermissions.SetIntercompanyPostingsEdit();
    end;

    [Test]
    [Scope('OnPrem')]
    procedure CleanICGLAccountsAndGLAccountsWhenDeleted()
    var
        GLAccount: Record "G/L Account";
        ICGLAccount: Record "IC G/L Account";
        ERMIntercompany: Codeunit "ERM Intercompany";
        GLAccountNo: Code[20];
        ICGLAccountNo: Code[20];
    begin
        // [SCENARIO] Delete an IC G/L Account and a G/L Account. Any existing mapping to said accounts should be clean.
        Initialize();

        // [GIVEN] A set of G/L Accounts
        if not GLAccount.IsEmpty() then
            GLAccount.DeleteAll(false);
        CreateMultipleGLAccounts();

        // [GIVEN] A set of IC G/L Accounts
        if not ICGLAccount.IsEmpty() then
            ICGLAccount.DeleteAll(false);
        CreateMultipleICGLAccounts();

        // [GIVEN] Two G/L Accounts mapped to an IC G/L Account
        ICGLAccount.SetRange("Account Type", "G/L Account Type"::Heading);
        ICGLAccount.FindFirst();
        ICGLAccountNo := ICGLAccount."No.";
        GLAccount.SetRange("Account Type", "G/L Account Type"::"Begin-Total");
        GLAccount.FindFirst();
        GLAccount."Default IC Partner G/L Acc. No" := ICGLAccountNo;
        GLAccount.Modify();
        GLAccount.SetRange("Account Type", "G/L Account Type"::"End-Total");
        GLAccount.FindFirst();
        GLAccount."Default IC Partner G/L Acc. No" := ICGLAccountNo;
        GLAccount.Modify();

        // [GIVEN] Two IC G/L Accounts mapped to a G/L Account
        GLAccount.SetRange("Account Type", "G/L Account Type"::Heading);
        GLAccount.FindFirst();
        GLAccountNo := GLAccount."No.";
        ICGLAccount.SetRange("Account Type", "G/L Account Type"::"Begin-Total");
        ICGLAccount.FindFirst();
        ICGLAccount."Map-to G/L Acc. No." := GLAccountNo;
        ICGLAccount.Modify();
        ICGLAccount.SetRange("Account Type", "G/L Account Type"::"Begin-Total");
        ICGLAccount.FindFirst();
        ICGLAccount."Map-to G/L Acc. No." := GLAccountNo;
        ICGLAccount.Modify();

        // [WHEN] The IC G/L Account is deleted
        ICGLAccount.SetRange("Account Type", "G/L Account Type"::Heading);
        ICGLAccount.FindFirst();
        ICGLAccount.Delete(true);

        // [THEN] The two G/L Account entries are not mapped.
        GLAccount.Reset();
#pragma warning disable AA0210
        GLAccount.SetRange("Default IC Partner G/L Acc. No", ICGLAccountNo);
#pragma warning restore AA0210
        Assert.IsTrue(GLAccount.IsEmpty(), StrSubstNo(UnexpectedEntryErr, GLAccount.FieldCaption("Default IC Partner G/L Acc. No"), ICGLAccountNo, GLAccount.TableCaption));

        // [GIVEN] Bind to the integration event to avoid checks on GLEntries
        BindSubscription(ERMIntercompany);

        // [WHEN] The G/L Account is deleted
#pragma warning disable AA0210
        GLAccount.SetRange("Default IC Partner G/L Acc. No");
#pragma warning restore AA0210
        GLAccount.SetRange("Account Type", "G/L Account Type"::Heading);
        GLAccount.FindFirst();
        GLAccount.Delete(true);

        // [THEN] The two IC G/L Account entries are not mapped.
        ICGLAccount.Reset();
        ICGLAccount.SetRange("Map-to G/L Acc. No.", GLAccountNo);
        Assert.IsTrue(ICGLAccount.IsEmpty(), StrSubstNo(UnexpectedEntryErr, ICGLAccount.FieldCaption("Map-to G/L Acc. No."), GLAccountNo, ICGLAccount.TableCaption));
        LibraryLowerPermissions.SetIntercompanyPostingsEdit();
    end;

    [Test]
    [HandlerFunctions('YesConfirmHandler')]
    [Scope('OnPrem')]
    procedure CopyDimensionsToICDimensions_WithExistingDimensions()
    var
        Dimension: Record Dimension;
        DimensionValue: Record "Dimension Value";
        ICDimension: Record "IC Dimension";
        ICDimensionValue: Record "IC Dimension Value";
        ERMIntercompany: Codeunit "ERM Intercompany";
        ICDimensionsSelector: TestPage "IC Dimensions Selector";
        ICDimensionCode: Code[20];
        InitialICDimensionsNumber: Integer;
        FinalICDimensionsNumber: Integer;
    begin
        // [SCENARIO] Copy the Dimensions to be used as IC Dimensions. Any existing IC Dimension should be kept.
        Initialize();

        // [GIVEN] Empty Dimension Values table
        if not DimensionValue.IsEmpty() then
            DimensionValue.DeleteAll(false);

        // [GIVEN] Empty Dimensions table
        if not Dimension.IsEmpty() then
            Dimension.DeleteAll(false);

        // [GIVEN] Empty IC Dimension Values table
        if not ICDimensionValue.IsEmpty() then
            ICDimensionValue.DeleteAll(false);

        // [GIVEN] Empty IC Dimensions table
        if not ICDimension.IsEmpty() then
            ICDimension.DeleteAll(false);

        // [GIVEN] An existing IC Dimension
        LibraryERM.CreateICDimension(ICDimension);
        ICDimensionCode := ICDimension."Code";

        // [GIVEN] An existing number of IC G/L Accounts
        InitialICDimensionsNumber := ICDimension.Count();

        // [GIVEN] Multiple Dimensions
        CreateMultipleDimensions();

        // [GIVEN] Bind to the integration event to avoid Selection Filter
        BindSubscription(ERMIntercompany);

        // [WHEN] Invoke the action "Copy from Dimensions"
        ICDimensionsSelector.OpenView();
        ICDimensionsSelector.CopyFromDimensions.Invoke();
        FinalICDimensionsNumber := ICDimension.Count();

        // [THEN] The are multiple IC Dimension entries, and old ones should still be present.
        Assert.IsFalse(Assert.Equal(InitialICDimensionsNumber, FinalICDimensionsNumber), StrSubstNo(ExpectedDiffBetweenNumberOfEntriesErr, ICDimension.TableCaption, InitialICDimensionsNumber, FinalICDimensionsNumber));
        Assert.IsTrue(Assert.Equal(5, FinalICDimensionsNumber), StrSubstNo(WrongExpectedNumberOfEntriesErr, 4, FinalICDimensionsNumber));
        LibraryLowerPermissions.SetIntercompanyPostingsEdit();
    end;

    [Test]
    [Scope('OnPrem')]
    procedure CleanICDimensionsAndDimensionsWhenDeleted()
    var
        Dimension: Record Dimension;
        ICDimension: Record "IC Dimension";
        ERMIntercompany: Codeunit "ERM Intercompany";
        DimensionCode: Code[20];
        ICDimensionCode: Code[20];
    begin
        // [SCENARIO] Delete an IC Dimension and a Dimension. Any existing mapping to said entries should be clean.
        Initialize();

        // [GIVEN] A set of Dimensions
        if not Dimension.IsEmpty() then
            Dimension.DeleteAll(false);
        CreateMultipleDimensions();

        // [GIVEN] A set of IC Dimensions
        if not ICDimension.IsEmpty() then
            ICDimension.DeleteAll(false);
        CreateMultipleICDimensions();

        // [GIVEN] Two Dimensions mapped to an IC Dimension
        ICDimension.FindFirst();
        ICDimensionCode := ICDimension."Code";
        Dimension.FindSet();
        Dimension."Map-to IC Dimension Code" := ICDimensionCode;
        Dimension.Modify();
        Dimension.Next();
        Dimension."Map-to IC Dimension Code" := ICDimensionCode;
        Dimension.Modify();

        // [GIVEN] Two IC Dimensions mapped to a Dimension
        Dimension.FindFirst();
        DimensionCode := Dimension."Code";
        ICDimension.FindSet();
        ICDimension."Map-to Dimension Code" := DimensionCode;
        ICDimension.Modify();
        Dimension.Next();
        ICDimension."Map-to Dimension Code" := DimensionCode;
        ICDimension.Modify();

        // [WHEN] The IC Dimension is deleted
        ICDimension.SetRange("Code", ICDimensionCode);
        ICDimension.FindFirst();
        ICDimension.Delete(true);

        // [THEN] The two Dimension entries are not mapped.
        Dimension.Reset();
#pragma warning disable AA0210
        Dimension.SetRange("Map-to IC Dimension Code", ICDimensionCode);
#pragma warning restore AA0210
        Assert.IsTrue(Dimension.IsEmpty(), StrSubstNo(UnexpectedEntryErr, Dimension.FieldCaption("Map-to IC Dimension Code"), ICDimensionCode, Dimension.TableCaption));

        // [GIVEN] Bind to the integration event to avoid unnnecesary checks.
        BindSubscription(ERMIntercompany);

        // [WHEN] The Dimension is deleted
#pragma warning disable AA0210
        Dimension.SetRange("Map-to IC Dimension Code");
#pragma warning restore AA0210
        Dimension.SetRange("Code", DimensionCode);
        Dimension.FindFirst();
        Dimension.Delete(true);

        // [THEN] The two IC Dimension entries are not mapped.
        ICDimension.Reset();
        ICDimension.SetRange("Map-to Dimension Code", DimensionCode);
        Assert.IsTrue(ICDimension.IsEmpty(), StrSubstNo(UnexpectedEntryErr, ICDimension.FieldCaption("Map-to Dimension Code"), DimensionCode, ICDimension.TableCaption));
        LibraryLowerPermissions.SetIntercompanyPostingsEdit();
    end;

    [Test]
    [Scope('OnPrem')]
    procedure VerifyICPartnerCodeInGLEntriesWithSameDocumentNoAndDifferentICPartner()
    var
        GenJournalBatch: Record "Gen. Journal Batch";
        GenJournalLine: Record "Gen. Journal Line";
        ICGLAccount: Record "IC G/L Account";
        ICPartner1: Record "IC Partner";
        ICPartner2: Record "IC Partner";
        GLEntry: Record "G/L Entry";
        DocumentNo: Code[20];
    begin
        // [SCENARIO 474187] Verify the IC Partner Code in GL Entries With the Same Document No. and Different ICPartner.
        Initialize();

        // [GIVEN] Create an IC Partner with Inbox Type.
        CreateICPartnerWithInboxType(ICPartner1, "IC Partner Inbox Type"::"No IC Transfer");

        // [GIVEN] Create another IC Partner with Inbox Type.
        CreateICPartnerWithInboxType(ICPartner2, "IC Partner Inbox Type"::"No IC Transfer");

        // [GIVEN] Create a GL Account and an IC GL Account.
        CreateICGLAccount(ICGLAccount);

        // [GIVEN] Update a default IC Partner GL Acc. No. in GL Account.
        UpdateDefaultICPartnerInGLAccount(ICGLAccount);

        // [GIVEN] Create an IC Journal Batch.
        CreateICJournalBatch(GenJournalBatch);

        // [GIVEN] Create a General Journal Line with "Account Type" IC Partner.
        LibraryERM.CreateGeneralJnlLine(
            GenJournalLine,
            GenJournalBatch."Journal Template Name",
            GenJournalBatch.Name,
            GenJournalLine."Document Type"::" ",
            GenJournalLine."Account Type"::"IC Partner",
            ICPartner1.Code,
            LibraryRandom.RandDec(100, 2));

        // [GIVEN] Update Bal. Account Type and Bal. Account No. in the General Journal Line.
        GenJournalLine.Validate("Bal. Account Type", GenJournalLine."Bal. Account Type"::"G/L Account");
        GenJournalLine.Validate("Bal. Account No.", ICGLAccount."Map-to G/L Acc. No.");
        GenJournalLine.Modify();

        // [GIVEN] Save the Document No.
        DocumentNo := GenJournalLine."Document No.";

        // [GIVEN] Create another General Journal Line with the "Account Type" IC Partner.
        LibraryERM.CreateGeneralJnlLine(
            GenJournalLine,
            GenJournalBatch."Journal Template Name",
            GenJournalBatch.Name,
            GenJournalLine."Document Type"::" ",
            GenJournalLine."Account Type"::"IC Partner",
            ICPartner2.Code,
            LibraryRandom.RandDec(100, 2));

        // [GIVEN] Update Document No., Bal. Account Type and Bal. Account No. in the General Journal Line.
        GenJournalLine.Validate("Document No.", DocumentNo);
        GenJournalLine.Validate("Bal. Account Type", GenJournalLine."Bal. Account Type"::"G/L Account");
        GenJournalLine.Validate("Bal. Account No.", ICGLAccount."Map-to G/L Acc. No.");
        GenJournalLine.Modify(true);

        // [WHEN] Post the General Journal Line with the same Document No. and Posting Date with a different IC Partner Code.
        LibraryLowerPermissions.SetJournalsPost();
        LibraryLowerPermissions.AddIntercompanyPostingsEdit();
        LibraryERM.PostGeneralJnlLine(GenJournalLine);

        // [VERIFY] Verify that the IC Partner Code must exist in the GL Entry with the same document number.
        GLEntry.SetRange("IC Partner Code", ICPartner1.Code);
        Assert.RecordIsNotEmpty(GLEntry);

        // [VERIFY] Verify that another IC Partner Code must exist in the GL Entry with the same document number.
        GLEntry.SetRange("IC Partner Code", ICPartner2.Code);
        Assert.RecordIsNotEmpty(GLEntry);
    end;

    local procedure Initialize()
    var
        ICSetup: Record "IC Setup";
        LibraryERMCountryData: Codeunit "Library - ERM Country Data";
    begin
        LibraryTestInitialize.OnTestInitialize(CODEUNIT::"ERM Intercompany");
        if not ICSetup.Get() then begin
            ICSetup.Init();
            ICSetup.Insert();
        end;
        ICSetup."Auto. Send Transactions" := false;
        ICSetup.Modify();
        ClearGlobalVariables();
        if IsInitialized then
            exit;
        LibraryTestInitialize.OnBeforeTestSuiteInitialize(CODEUNIT::"ERM Intercompany");
        LibraryERMCountryData.CreateVATData();
        LibraryERMCountryData.UpdateGeneralPostingSetup();
        LibraryERMCountryData.UpdatePurchasesPayablesSetup();
        LibraryERMCountryData.UpdateSalesReceivablesSetup();

        IsInitialized := true;
        Commit();
        LibraryTestInitialize.OnAfterTestSuiteInitialize(CODEUNIT::"ERM Intercompany");
    end;

    local procedure ClearGlobalVariables()
    begin
        Clear(AccountNo);
        Clear(GLAccountNo);
        Clear(AccountType);
        Amount2 := 0;
    end;

    local procedure CompleteLineActionFromICOutboxTransactionsPage(ICPartnerCode: Code[20]; DocumentType: Enum "Gen. Journal Document Type"; DocumentNo: Code[20])
    var
        ICOutboxTransactions: TestPage "IC Outbox Transactions";
    begin
        ICOutboxTransactions.OpenEdit();
        ICOutboxTransactions.FILTER.SetFilter("IC Partner Code", ICPartnerCode);
        ICOutboxTransactions.FILTER.SetFilter("Document Type", Format(DocumentType));
        ICOutboxTransactions.FILTER.SetFilter("Document No.", DocumentNo);
        ICOutboxTransactions.SendToICPartner.Invoke();
        ICOutboxTransactions."Complete Line Actions".Invoke();
    end;

    local procedure CreateAndPostICJournalLineWithDimension(var GenJournalLine: Record "Gen. Journal Line"; ICDimensionCode: Code[20]; ICDimensionValueCode: Code[20])
    var
        Customer: Record Customer;
        DefaultDimension: Record "Default Dimension";
        LibraryDimension: Codeunit "Library - Dimension";
    begin
        LibraryDimension.CreateDefaultDimensionCustomer(
          DefaultDimension, CreateCustomer(Customer.Blocked::" ", CreateICPartner()), ICDimensionCode, ICDimensionValueCode);
        CreateAndUpdateICJournalLine(
          GenJournalLine, GenJournalLine."Document Type"::Invoice, GenJournalLine."Account Type"::Customer, DefaultDimension."No.", 1);  // Taking 1 for positive sign factor.
        LibraryERM.PostGeneralJnlLine(GenJournalLine);
    end;

    local procedure CreateAndRenameICDimensionAndICDimensionValue(var ICDimension: Record "IC Dimension"; var ICDimensionValue: Record "IC Dimension Value"): Code[20]
    var
        Dimension: Record Dimension;
        DimensionValue: Record "Dimension Value";
        LibraryDimension: Codeunit "Library - Dimension";
    begin
        LibraryDimension.CreateDimension(Dimension);
        LibraryDimension.CreateDimensionValue(DimensionValue, Dimension.Code);
        LibraryDimension.CreateICDimension(ICDimension);
        ICDimension.Rename(Dimension.Code);  // Renaming IC Dimension Code with Dimension Code to create similar Code. Value important for test.
        LibraryDimension.CreateICDimensionValue(ICDimensionValue, ICDimension.Code);
        ICDimensionValue.Rename(ICDimension.Code, DimensionValue.Code);  // Renaming IC Dimension Value Code with Dimension Value Code to create similar code. Value important for test.
        exit(Dimension.Code);
    end;

    local procedure CreateAndUpdateICJournalLine(var GenJournalLine: Record "Gen. Journal Line"; DocumentType: Enum "Gen. Journal Document Type"; AccountType: Enum "Gen. Journal Account Type"; AccountNo: Code[20]; SignFactor: Decimal)
    var
        ICGLAccount: Record "IC G/L Account";
    begin
        CreateICGLAccount(ICGLAccount);
        CreateICJournalLine(GenJournalLine, DocumentType, AccountType, AccountNo, SignFactor);
        UpdateICJournalLine(GenJournalLine, GenJournalLine."Document No.", ICGLAccount."Map-to G/L Acc. No.", ICGLAccount."No.");
    end;

    local procedure CreateAndUpdateICJournalUsingSameBatch(var GenJournalLine: Record "Gen. Journal Line"; GenJournalBatch: Record "Gen. Journal Batch"; DocumentType: Enum "Gen. Journal Document Type"; AccountType: Enum "Gen. Journal Account Type"; AccountNo: Code[20]; Amount: Decimal; BalAccountNo: Code[20]; ICPartnerGLAccNo: Code[20])
    begin
        LibraryERM.CreateGeneralJnlLine(
          GenJournalLine, GenJournalBatch."Journal Template Name", GenJournalBatch.Name, DocumentType, AccountType, AccountNo, Amount);
        UpdateICJournalLine(GenJournalLine, AccountNo, BalAccountNo, ICPartnerGLAccNo);
    end;

    local procedure CreateCustomer(Blocked: Enum "Customer Blocked"; ICPartnerCode: Code[20]): Code[20]
    var
        Customer: Record Customer;
    begin
        LibrarySales.CreateCustomer(Customer);
        Customer.Validate("IC Partner Code", ICPartnerCode);
        Customer.Validate(Blocked, Blocked);
        Customer.Modify(true);
        exit(Customer."No.");
    end;

    local procedure CreateICGLAccount(var ICGLAccount: Record "IC G/L Account")
    var
        GLAccount: Record "G/L Account";
    begin
        LibraryERM.CreateGLAccount(GLAccount);
        LibraryERM.CreateICGLAccount(ICGLAccount);
        ICGLAccount.Validate("Map-to G/L Acc. No.", GLAccount."No.");
        ICGLAccount.Modify(true);
    end;

    local procedure CreateICGLAccountWithVATSetup(var ICGLAccount: Record "IC G/L Account"; VATPostingSetup: Record "VAT Posting Setup")
    var
        GLAccount: Record "G/L Account";
    begin
        // TFS ID: 307158
        GLAccount.Get(LibraryERM.CreateGLAccountWithSalesSetup());
        GLAccount.Validate("Gen. Posting Type", GLAccount."Gen. Posting Type"::Sale);
        GLAccount.Validate("VAT Bus. Posting Group", VATPostingSetup."VAT Bus. Posting Group");
        GLAccount.Validate("VAT Prod. Posting Group", VATPostingSetup."VAT Prod. Posting Group");
        GLAccount.Modify(true);

        LibraryERM.CreateICGLAccount(ICGLAccount);
        ICGLAccount.Validate("Map-to G/L Acc. No.", GLAccount."No.");
        ICGLAccount.Modify(true);
    end;

    local procedure CreateICJournalBatch(var GenJournalBatch: Record "Gen. Journal Batch")
    var
        GenJournalTemplate: Record "Gen. Journal Template";
    begin
        GenJournalTemplate.SetRange(Type, GenJournalTemplate.Type::Intercompany);
        LibraryERM.FindGenJournalTemplate(GenJournalTemplate);
        LibraryERM.CreateGenJournalBatch(GenJournalBatch, GenJournalTemplate.Name);
    end;

    local procedure CreateICJournalLine(var GenJournalLine: Record "Gen. Journal Line"; DocumentType: Enum "Gen. Journal Document Type"; AccountType: Enum "Gen. Journal Account Type"; AccountNo: Code[20]; SignFactor: Integer)
    var
        GenJournalBatch: Record "Gen. Journal Batch";
    begin
        // Take Random Amount.
        CreateICJournalBatch(GenJournalBatch);
        LibraryERM.CreateGeneralJnlLine(
          GenJournalLine, GenJournalBatch."Journal Template Name", GenJournalBatch.Name, DocumentType, AccountType, AccountNo,
          SignFactor * LibraryRandom.RandDec(100, 2));
    end;

    local procedure CreateNonICJournalLine(var GenJournalLine: Record "Gen. Journal Line")
    var
        GLAccount: Record "G/L Account";
    begin
        LibraryERM.CreateGLAccount(GLAccount);
        CreateICJournalLine(
          GenJournalLine, GenJournalLine."Document Type"::" ", GenJournalLine."Account Type"::"G/L Account", GLAccount."No.", 1);  // Create 1 for positive sign factor.
        GenJournalLine.Validate("Bal. Account No.", GLAccount."No.");
        GenJournalLine.Modify(true);
    end;

    local procedure CreateICPartner(): Code[20]
    var
        GLAccount: Record "G/L Account";
        ICPartner: Record "IC Partner";
    begin
        LibraryERM.CreateGLAccount(GLAccount);
        LibraryERM.CreateICPartner(ICPartner);
        ICPartner.Validate("Receivables Account", GLAccount."No.");
        LibraryERM.CreateGLAccount(GLAccount);
        ICPartner.Validate("Payables Account", GLAccount."No.");
        ICPartner.Modify(true);
        exit(ICPartner.Code);
    end;

    local procedure CreateVendor(Blocked: Enum "Vendor Blocked"; ICPartnerCode: Code[20]): Code[20]
    var
        Vendor: Record Vendor;
    begin
        LibraryPurchase.CreateVendor(Vendor);
        Vendor.Validate(Blocked, Blocked);
        Vendor.Validate("IC Partner Code", ICPartnerCode);
        Vendor.Modify(true);
        exit(Vendor."No.");
    end;

    local procedure MockICOutboxTrans(var ICOutboxTransaction: Record "IC Outbox Transaction")
    begin
        ICOutboxTransaction.Init();
        ICOutboxTransaction."Transaction No." := LibraryUtility.GetNewRecNo(ICOutboxTransaction, ICOutboxTransaction.FieldNo("Transaction No."));
        ICOutboxTransaction."IC Partner Code" := CreateICPartner();
        ICOutboxTransaction."Transaction Source" := ICOutboxTransaction."Transaction Source"::"Created by Current Company";
        ICOutboxTransaction."Document Type" := ICOutboxTransaction."Document Type"::Invoice;
        ICOutboxTransaction."IC Source Type" := ICOutboxTransaction."IC Source Type"::Journal;
        ICOutboxTransaction."Document No." := LibraryUtility.GenerateGUID();
        ICOutboxTransaction."Posting Date" := LibraryRandom.RandDate(10);
        ICOutboxTransaction."Document Date" := LibraryRandom.RandDate(10);
        ICOutboxTransaction."IC Account Type" := "IC Journal Account Type"::"G/L Account";
        ICOutboxTransaction."IC Account No." := LibraryUtility.GenerateGUID();
        ICOutboxTransaction."Source Line No." := LibraryRandom.RandInt(100);
        ICOutboxTransaction.Insert();
    end;

    local procedure MockICInboxTrans(ICOutboxTransaction: Record "IC Outbox Transaction")
    var
        ICInboxTransaction: Record "IC Inbox Transaction";
    begin
        ICInboxTransaction.Init();
        ICInboxTransaction."Transaction No." := ICOutboxTransaction."Transaction No.";
        ICInboxTransaction."IC Partner Code" := ICOutboxTransaction."IC Partner Code";
        ICInboxTransaction."Transaction Source" := ICOutboxTransaction."Transaction Source";
        ICInboxTransaction."Document Type" := ICOutboxTransaction."Document Type";
        ICInboxTransaction.Insert();
    end;

    local procedure MockHandledICInboxTrans(ICOutboxTransaction: Record "IC Outbox Transaction")
    var
        HandledICInboxTrans: Record "Handled IC Inbox Trans.";
    begin
        HandledICInboxTrans.Init();
        HandledICInboxTrans."Transaction No." := ICOutboxTransaction."Transaction No.";
        HandledICInboxTrans."IC Partner Code" := ICOutboxTransaction."IC Partner Code";
        HandledICInboxTrans."Transaction Source" := ICOutboxTransaction."Transaction Source";
        HandledICInboxTrans."Document Type" := ICOutboxTransaction."Document Type";
        HandledICInboxTrans.Insert();
    end;

    local procedure DeleteGeneralJournalBatch(JournalTemplateName: Code[10]; Description: Text[50])
    var
        GenJournalBatch: Record "Gen. Journal Batch";
    begin
        GenJournalBatch.SetRange("Journal Template Name", JournalTemplateName);
        GenJournalBatch.SetRange(Description, Description);
        GenJournalBatch.FindFirst();
        GenJournalBatch.Delete(true);
    end;

    local procedure FindICJournalLineDimension(var ICInboxOutboxJnlLineDim: Record "IC Inbox/Outbox Jnl. Line Dim."; ICPartnerCode: Code[20]; DimensionCode: Code[20])
    begin
        ICInboxOutboxJnlLineDim.SetRange("IC Partner Code", ICPartnerCode);
        ICInboxOutboxJnlLineDim.SetRange("Dimension Code", DimensionCode);
        ICInboxOutboxJnlLineDim.FindFirst();
    end;

    local procedure FindICOutboxTransaction(var ICOutboxTransaction: Record "IC Outbox Transaction"; ICPartnerCode: Code[20]; DocumentType: Enum "Gen. Journal Document Type"; DocumentNo: Code[20]): Boolean
    begin
        ICOutboxTransaction.SetRange("IC Partner Code", ICPartnerCode);
        ICOutboxTransaction.SetRange("Document Type", DocumentType);
        ICOutboxTransaction.SetRange("Document No.", DocumentNo);
        exit(ICOutboxTransaction.FindFirst())
    end;

    local procedure FindICOutboxJournalLine(var ICOutboxJnlLine: Record "IC Outbox Jnl. Line"; ICPartnerCode: Code[20]; AccountType: Option; AccountNo: Code[20]; DocumentNo: Code[20])
    begin
        ICOutboxJnlLine.SetRange("Account Type", AccountType);
        ICOutboxJnlLine.SetRange("IC Partner Code", ICPartnerCode);
        ICOutboxJnlLine.SetRange("Account No.", AccountNo);
        ICOutboxJnlLine.SetRange("Document No.", DocumentNo);
        ICOutboxJnlLine.FindFirst();
    end;

    local procedure ICPartnerWithCustomer(CustomerNo: Code[20]; ICPartnerCode: Code[20])
    var
        GenJournalBatch: Record "Gen. Journal Batch";
        GenJournalLine: Record "Gen. Journal Line";
        ICGLAccount: Record "IC G/L Account";
        Amount: Decimal;
    begin
        // Using blank value for Balancing Account No. and IC Partner G/L Account No.
        CreateICJournalBatch(GenJournalBatch);
        CreateICGLAccount(ICGLAccount);
        Amount := LibraryRandom.RandDec(100, 2); // Using RANDOM value for Amount.
        CreateAndUpdateICJournalUsingSameBatch(
          GenJournalLine, GenJournalBatch, GenJournalLine."Document Type"::" ", GenJournalLine."Account Type"::"IC Partner", ICPartnerCode,
          Amount, '', '');
        CreateAndUpdateICJournalUsingSameBatch(
          GenJournalLine, GenJournalBatch, GenJournalLine."Document Type"::" ", GenJournalLine."Account Type"::Customer, CustomerNo, Amount,
          '', '');
        CreateAndUpdateICJournalUsingSameBatch(
          GenJournalLine, GenJournalBatch, GenJournalLine."Document Type"::" ", GenJournalLine."Account Type"::"G/L Account",
          ICGLAccount."Map-to G/L Acc. No.", -(Amount * 2), '', '');

        // Exercise.
        asserterror LibraryERM.PostGeneralJnlLine(GenJournalLine);

        // Verify: Verifying Out of Balance Error.
        Assert.ExpectedError(
          StrSubstNo(
            OutOfBalanceErr, GenJournalLine.FieldCaption("Document No."), GenJournalLine."Document No.", GenJournalLine.Amount,
            GenJournalLine.FieldCaption("Posting Date"),
            GenJournalLine.FieldCaption("Document Type"), GenJournalLine.FieldCaption("Document No."), GenJournalLine.FieldCaption(Amount)));
    end;

    local procedure ICCustomerWithVendor(CustomerNo: Code[20]; VendorNo: Code[20])
    var
        GenJournalBatch: Record "Gen. Journal Batch";
        GenJournalLine: Record "Gen. Journal Line";
        ICGLAccount: Record "IC G/L Account";
        Amount: Decimal;
    begin
        // Using blank value for Balancing Account No. and IC Partner G/L Account No.
        CreateICJournalBatch(GenJournalBatch);
        CreateICGLAccount(ICGLAccount);
        Amount := LibraryRandom.RandDec(100, 2);  // Using RANDOM value for Amount.
        CreateAndUpdateICJournalUsingSameBatch(
          GenJournalLine, GenJournalBatch, GenJournalLine."Document Type"::" ", GenJournalLine."Account Type"::Customer, CustomerNo, Amount,
          '', '');
        CreateAndUpdateICJournalUsingSameBatch(
          GenJournalLine, GenJournalBatch, GenJournalLine."Document Type"::" ", GenJournalLine."Account Type"::Vendor, VendorNo, Amount, '',
          '');
        CreateAndUpdateICJournalUsingSameBatch(
          GenJournalLine, GenJournalBatch, GenJournalLine."Document Type"::" ", GenJournalLine."Account Type"::"G/L Account",
          ICGLAccount."Map-to G/L Acc. No.", -(Amount * 2), '', '');

        // Exercise.
        asserterror LibraryERM.PostGeneralJnlLine(GenJournalLine);

        // Verify: Verifying Out of Balance Error.
        Assert.ExpectedError(
          StrSubstNo(
            OutOfBalanceErr, GenJournalLine.FieldCaption("Document No."), GenJournalLine."Document No.", GenJournalLine.Amount,
            GenJournalLine.FieldCaption("Posting Date"),
            GenJournalLine.FieldCaption("Document Type"), GenJournalLine.FieldCaption("Document No."), GenJournalLine.FieldCaption(Amount)));
    end;

    local procedure MapDimensionWithSameICDimension("Code": Code[20])
    var
        Dimensions: TestPage Dimensions;
    begin
        Dimensions.OpenEdit();
        Dimensions.FILTER.SetFilter(Code, Code);
        Dimensions.MapToICDimWithSameCode.Invoke();
    end;

    local procedure SetupCompanyInformationAndPostICJournalLine(var GenJournalLine: Record "Gen. Journal Line") ICPartnerCode: Code[20]
    begin
        ICPartnerCode := UpdateICPartnerInCompanyInformation('');
        CreateAndUpdateICJournalLine(
          GenJournalLine, GenJournalLine."Document Type"::Invoice, GenJournalLine."Account Type"::"IC Partner", CreateICPartner(), 1);  // Taking 1 for sign factor.
        LibraryERM.PostGeneralJnlLine(GenJournalLine);
    end;

    local procedure UpdateICJournalLine(var GenJournalLine: Record "Gen. Journal Line"; DocumentNo: Code[20]; BalAccountNo: Code[20]; ICPartnerGLAccNo: Code[20])
    begin
        GenJournalLine.Validate("Document No.", DocumentNo);
        GenJournalLine.Validate("Bal. Account No.", BalAccountNo);
        GenJournalLine.Validate("IC Account No.", ICPartnerGLAccNo);
        GenJournalLine.Modify(true);
    end;

    local procedure UpdateICPartnerBlocked("Code": Code[20]; Blocked: Boolean): Code[20]
    var
        ICPartner: Record "IC Partner";
    begin
        ICPartner.Get(Code);
        ICPartner.Validate(Blocked, Blocked);
        ICPartner.Modify(true);
        exit(ICPartner.Code);
    end;

    local procedure UpdateICPartnerInboxDetails("Code": Code[20])
    var
        ICPartner: Record "IC Partner";
    begin
        ICPartner.Get(Code);
        ICPartner.Validate("Inbox Type", ICPartner."Inbox Type"::Email);
        ICPartner.Validate("Inbox Details", TemporaryPath);
        ICPartner.Modify(true);
    end;

    local procedure UpdateICPartnerInCompanyInformation(ICPartnerCode: Code[20]) OldICPartnerCode: Code[20]
    var
        ICSetup: Record "IC Setup";
    begin
        ICSetup.Get();
        OldICPartnerCode := ICSetup."IC Partner Code";
        ICSetup.Validate("IC Partner Code", ICPartnerCode);
        ICSetup.Modify(true);
    end;

    local procedure UpdatePaymentTermOnCustomer(var PaymentTerms: Record "Payment Terms"; No: Code[20])
    var
        Customer: Record Customer;
    begin
        LibraryERM.GetDiscountPaymentTerm(PaymentTerms);
        Customer.Get(No);
        Customer.Validate("Payment Terms Code", PaymentTerms.Code);
        Customer.Modify(true);
    end;

    local procedure VerifyICOutboxJournalLine(ICPartnerCode: Code[20]; AccountType: Option; AccountNo: Code[20]; DocumentNo: Code[20]; Amount: Decimal)
    var
        ICOutboxJnlLine: Record "IC Outbox Jnl. Line";
    begin
        FindICOutboxJournalLine(ICOutboxJnlLine, ICPartnerCode, AccountType, AccountNo, DocumentNo);
        Assert.AreEqual(
          AccountNo, ICOutboxJnlLine."Account No.",
          StrSubstNo(
            ValidationErr, ICOutboxJnlLine.FieldCaption("Account No."), ICOutboxJnlLine."Account No.", ICOutboxJnlLine.TableCaption()));
        Assert.AreNearlyEqual(
          Amount, ICOutboxJnlLine.Amount, LibraryERM.GetAmountRoundingPrecision(),
          StrSubstNo(ValidationErr, ICOutboxJnlLine.FieldCaption(Amount), ICOutboxJnlLine.Amount, ICOutboxJnlLine.TableCaption()));
    end;

    local procedure VerifyICOutboxJournalLineForDiscountEntry(ICPartnerCode: Code[20]; AccountType: Option; AccountNo: Code[20]; DocumentNo: Code[20]; VATAmount: Decimal; Amount: Decimal; PaymentDiscountPct: Decimal; PaymentDiscountDate: Date; DueDate: Date)
    var
        ICOutboxJnlLine: Record "IC Outbox Jnl. Line";
    begin
        FindICOutboxJournalLine(ICOutboxJnlLine, ICPartnerCode, AccountType, AccountNo, DocumentNo);
        Assert.AreEqual(
          PaymentDiscountPct, ICOutboxJnlLine."Payment Discount %",
          StrSubstNo(ValidationErr, ICOutboxJnlLine.FieldCaption("Payment Discount %"), PaymentDiscountPct, ICOutboxJnlLine.TableCaption()));
        Assert.AreEqual(
          PaymentDiscountDate, ICOutboxJnlLine."Payment Discount Date",
          StrSubstNo(
            ValidationErr, ICOutboxJnlLine.FieldCaption("Payment Discount Date"), PaymentDiscountDate, ICOutboxJnlLine.TableCaption()));
        Assert.AreEqual(
          DueDate, ICOutboxJnlLine."Due Date",
          StrSubstNo(ValidationErr, ICOutboxJnlLine.FieldCaption("Due Date"), DueDate, ICOutboxJnlLine.TableCaption()));
        Assert.AreEqual(
          0, ICOutboxJnlLine.Quantity, StrSubstNo(ValidationErr, ICOutboxJnlLine.FieldCaption(Quantity), 0, ICOutboxJnlLine.TableCaption()));
        Assert.AreNearlyEqual(
          VATAmount, ICOutboxJnlLine."VAT Amount", LibraryERM.GetAmountRoundingPrecision(),
          StrSubstNo(ValidationErr, ICOutboxJnlLine.FieldCaption("VAT Amount"), VATAmount, ICOutboxJnlLine.TableCaption()));
        Assert.AreNearlyEqual(
          Amount, ICOutboxJnlLine.Amount, LibraryERM.GetAmountRoundingPrecision(),
          StrSubstNo(ValidationErr, ICOutboxJnlLine.FieldCaption(Amount), ICOutboxJnlLine.Amount, ICOutboxJnlLine.TableCaption()));
    end;

    local procedure VerifyGLEntry(DocumentNo: Code[20]; ICPartnerCode: Code[20])
    var
        GLEntry: Record "G/L Entry";
    begin
        GLEntry.SetRange("Document No.", DocumentNo);
        GLEntry.FindFirst();
        GLEntry.TestField("IC Partner Code", ICPartnerCode);
    end;

    local procedure VerifyICInboxTrans(ICInboxTransaction: Record "IC Inbox Transaction"; ICOutboxTransaction: Record "IC Outbox Transaction")
    begin
        Assert.AreEqual(ICOutboxTransaction."Transaction No.", ICInboxTransaction."Transaction No.", ICInboxTransaction.FieldCaption("Transaction No."));
        Assert.AreEqual(ICInboxTransaction."IC Partner Code", ICInboxTransaction."IC Partner Code", ICInboxTransaction.FieldCaption("IC Partner Code"));
        Assert.AreEqual(ICOutboxTransaction."Transaction Source", ICInboxTransaction."Transaction Source", ICInboxTransaction.FieldCaption("Transaction Source"));
        Assert.AreEqual(ICOutboxTransaction."Document Type", ICInboxTransaction."Document Type", ICInboxTransaction.FieldCaption("Document Type"));
        Assert.AreEqual(ICInboxTransaction."IC Source Type"::Journal, ICInboxTransaction."IC Source Type", ICInboxTransaction.FieldCaption("IC Source Type"));
        Assert.AreEqual(ICOutboxTransaction."Document No.", ICInboxTransaction."Document No.", ICInboxTransaction.FieldCaption("Document No."));
        Assert.AreEqual(ICOutboxTransaction."Document No.", ICInboxTransaction."Original Document No.", ICInboxTransaction.FieldCaption("Original Document No."));
        Assert.AreEqual(ICOutboxTransaction."Posting Date", ICInboxTransaction."Posting Date", ICInboxTransaction.FieldCaption("Posting Date"));
        Assert.AreEqual(ICOutboxTransaction."Document Date", ICInboxTransaction."Document Date", ICInboxTransaction.FieldCaption("Document Date"));
        Assert.AreEqual(ICInboxTransaction."Line Action"::"No Action", ICInboxTransaction."Line Action", ICInboxTransaction.FieldCaption("Line Action"));
        Assert.AreEqual(ICOutboxTransaction."IC Account Type", ICInboxTransaction."IC Account Type", ICInboxTransaction.FieldCaption("IC Account Type"));
        Assert.AreEqual(ICOutboxTransaction."IC Account No.", ICInboxTransaction."IC Account No.", ICInboxTransaction.FieldCaption("IC Account No."));
        Assert.AreEqual(ICOutboxTransaction."Source Line No.", ICInboxTransaction."Source Line No.", ICInboxTransaction.FieldCaption("Source Line No."));
    end;

    local procedure CreateMultipleGLAccounts()
    var
        GLAccountHeading: Record "G/L Account";
        GLAccountBegin: Record "G/L Account";
        GLAccountPosting: Record "G/L Account";
        GLAccountEnd: Record "G/L Account";
    begin
        CreateMultipleGLAccounts(GLAccountHeading, GLAccountBegin, GLAccountPosting, GLAccountEnd);
    end;

    local procedure CreateMultipleGLAccounts(var GLAccountHeading: Record "G/L Account"; var GLAccountBegin: Record "G/L Account"; var GLAccountPosting: Record "G/L Account"; var GLAccountEnd: Record "G/L Account")
    begin
        LibraryERM.CreateGLAccount(GLAccountHeading);
        GLAccountHeading."Account Type" := "G/L Account Type"::Heading;
        GLAccountHeading.Modify();

        LibraryERM.CreateGLAccount(GLAccountBegin);
        GLAccountBegin."Account Type" := "G/L Account Type"::"Begin-Total";
        GLAccountBegin.Modify();

        LibraryERM.CreateGLAccount(GLAccountPosting);
        GLAccountPosting."Account Type" := "G/L Account Type"::Posting;
        GLAccountPosting.Modify();

        LibraryERM.CreateGLAccount(GLAccountEnd);
        GLAccountEnd."Account Type" := "G/L Account Type"::"End-Total";
        GLAccountEnd.Modify();
    end;

    local procedure CompareGLAccountAndICGLAccountFields(var GLAccount: Record "G/L Account"; var ICGLAccount: Record "IC G/L Account")
    begin
        Assert.IsTrue(Assert.Equal(GLAccount."No.", ICGLAccount."No."), StrSubstNo(WrongFieldValueErr, ICGLAccount.FieldCaption("No."), GLAccount."No.", ICGLAccount."No."));
        Assert.IsTrue(Assert.Equal(GLAccount.Name, ICGLAccount.Name), StrSubstNo(WrongFieldValueErr, ICGLAccount.FieldCaption(Name), GLAccount.Name, ICGLAccount.Name));
        Assert.IsTrue(Assert.Equal(GLAccount."Account Type", ICGLAccount."Account Type"), StrSubstNo(WrongFieldValueErr, ICGLAccount.FieldCaption("Account Type"), GLAccount."Account Type", ICGLAccount."Account Type"));
        Assert.IsTrue(Assert.Equal(GLAccount."Income/Balance", ICGLAccount."Income/Balance"), StrSubstNo(WrongFieldValueErr, ICGLAccount.FieldCaption("Income/Balance"), GLAccount."Income/Balance", ICGLAccount."Income/Balance"));
        Assert.IsTrue(Assert.Equal(GLAccount.Blocked, ICGLAccount.Blocked), StrSubstNo(WrongFieldValueErr, ICGLAccount.FieldCaption(Blocked), GLAccount.Blocked, ICGLAccount.Blocked));
        Assert.IsTrue(Assert.Equal('', ICGLAccount."Map-to G/L Acc. No."), StrSubstNo(WrongFieldValueErr, ICGLAccount.FieldCaption("Map-to G/L Acc. No."), '', ICGLAccount."Map-to G/L Acc. No."));
    end;

    local procedure CreateMultipleICGLAccounts()
    var
        ICAccountHeading: Record "IC G/L Account";
        ICAccountBegin: Record "IC G/L Account";
        ICAccountPosting: Record "IC G/L Account";
        ICAccountEnd: Record "IC G/L Account";
    begin
        CreateMultipleICGLAccounts(ICAccountHeading, ICAccountBegin, ICAccountPosting, ICAccountEnd);
    end;

    local procedure CreateMultipleICGLAccounts(var ICAccountHeading: Record "IC G/L Account"; var ICAccountBegin: Record "IC G/L Account"; var ICAccountPosting: Record "IC G/L Account"; var ICAccountEnd: Record "IC G/L Account")
    begin
        LibraryERM.CreateICGLAccount(ICAccountHeading);
        ICAccountHeading."Account Type" := "G/L Account Type"::Heading;
        ICAccountHeading.Modify();

        LibraryERM.CreateICGLAccount(ICAccountBegin);
        ICAccountBegin."Account Type" := "G/L Account Type"::"Begin-Total";
        ICAccountBegin.Modify();

        LibraryERM.CreateICGLAccount(ICAccountPosting);
        ICAccountPosting."Account Type" := "G/L Account Type"::Posting;
        ICAccountPosting.Modify();

        LibraryERM.CreateICGLAccount(ICAccountEnd);
        ICAccountEnd."Account Type" := "G/L Account Type"::"End-Total";
        ICAccountEnd.Modify();
    end;

    local procedure CreateMultipleDimensions()
    var
        Dimension: Record Dimension;
        DimensionValue: Record "Dimension Value";
    begin
        LibraryERM.CreateDimension(Dimension);
        CreateDimensionValue(DimensionValue, Dimension.Code, DimensionValue."Dimension Value Type"::Heading);
        LibraryERM.CreateDimension(Dimension);
        CreateDimensionValue(DimensionValue, Dimension.Code, DimensionValue."Dimension Value Type"::"Begin-Total");
        LibraryERM.CreateDimension(Dimension);
        CreateDimensionValue(DimensionValue, Dimension.Code, DimensionValue."Dimension Value Type"::Standard);
        LibraryERM.CreateDimension(Dimension);
        CreateDimensionValue(DimensionValue, Dimension.Code, DimensionValue."Dimension Value Type"::"End-Total");
    end;

    local procedure CreateDimensionValue(var DimensionValue: Record "Dimension Value"; DimensionCode: Code[20]; DimensionValueType: Option)
    begin
        LibraryERM.CreateDimensionValue(DimensionValue, DimensionCode);
        DimensionValue."Dimension Value Type" := DimensionValueType;
        DimensionValue.Modify();
    end;

    local procedure CreateMultipleICDimensions()
    var
        ICDimension: Record "IC Dimension";
        ICDimensionValue: Record "IC Dimension Value";
    begin
        LibraryERM.CreateICDimension(ICDimension);
        CreateICDimensionValue(ICDimensionValue, ICDimension.Code, ICDimensionValue."Dimension Value Type"::Heading);
        LibraryERM.CreateICDimension(ICDimension);
        CreateICDimensionValue(ICDimensionValue, ICDimension.Code, ICDimensionValue."Dimension Value Type"::"Begin-Total");
        LibraryERM.CreateICDimension(ICDimension);
        CreateICDimensionValue(ICDimensionValue, ICDimension.Code, ICDimensionValue."Dimension Value Type"::Standard);
        LibraryERM.CreateICDimension(ICDimension);
        CreateICDimensionValue(ICDimensionValue, ICDimension.Code, ICDimensionValue."Dimension Value Type"::"End-Total");
    end;

    local procedure CreateICDimensionValue(var ICDimensionValue: Record "IC Dimension Value"; ICDimensionCode: Code[20]; ICDimensionValueType: Option)
    begin
        LibraryERM.CreateICDimensionValue(ICDimensionValue, ICDimensionCode);
        ICDimensionValue."Dimension Value Type" := ICDimensionValueType;
        ICDimensionValue.Modify();
    end;

    local procedure UpdateDefaultICPartnerInGLAccount(ICGLAccount: Record "IC G/L Account")
    var
        GLAccount: Record "G/L Account";
    begin
        GLAccount.Get(ICGLAccount."Map-to G/L Acc. No.");
        GLAccount.Validate("Default IC Partner G/L Acc. No", ICGLAccount."No.");
        GLAccount.Modify();
    end;

    local procedure CreateICPartnerWithInboxType(
        var ICPartner: Record "IC Partner";
        ICPartnerInboxType: Enum "IC Partner Inbox Type")
    begin
        LibraryERM.CreateICPartner(ICPartner);

        ICPartner.Validate("Inbox Type", ICPartnerInboxType);
        ICPartner.Modify();
    end;

    [ModalPageHandler]
    [Scope('OnPrem')]
    procedure ICOutboxJnlLinesPageHandler(var ICOutboxJnlLines: TestPage "IC Outbox Jnl. Lines")
    var
        ICOutboxJnlLine: Record "IC Outbox Jnl. Line";
    begin
        ICOutboxJnlLines.FILTER.SetFilter("Account Type", AccountType);
        ICOutboxJnlLines."Account No.".AssertEquals(AccountNo);
        ICOutboxJnlLines.Amount.AssertEquals(Amount2);
        ICOutboxJnlLines.FILTER.SetFilter("Account Type", Format(ICOutboxJnlLine."Account Type"::"G/L Account"));
        ICOutboxJnlLines."Account No.".AssertEquals(GLAccountNo);
        ICOutboxJnlLines.Amount.AssertEquals(-Amount2);
    end;

    [ConfirmHandler]
    [Scope('OnPrem')]
    procedure YesConfirmHandler(Message: Text[1024]; var Reply: Boolean)
    begin
        Reply := true;
    end;

    [MessageHandler]
    [Scope('OnPrem')]
    procedure MessageHandler(Message: Text)
    begin

    end;

#if not CLEAN30 and not CLEANSCHEMA30
#pragma warning disable AL0432
    [EventSubscriber(ObjectType::Codeunit, Codeunit::DimensionManagement, 'OnCheckICDimValueAllowed', '', false, false)]
    local procedure OnCheckICDimValueAllowed(ICDimVal: Record "IC Dimension Value"; var DimValueAllowed: Boolean)
    begin
        if RejectLegacyICDimensionValue then
            DimValueAllowed := false;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Gen. Jnl.-Post Batch", 'OnProcessICLinesOnBeforeHandledICInboxTransModify', '', false, false)]
    local procedure OnProcessICLinesOnBeforeHandledICInboxTransModify(var HandledICInboxTrans: Record "Handled IC Inbox Trans."; GenJournalLine: Record "Gen. Journal Line")
    begin
        if UpdateLegacyHandledICInboxTrans then
            HandledICInboxTrans.Status := HandledICInboxTrans.Status::Posted;
    end;
#pragma warning restore AL0432
#endif

#if not CLEAN30
#pragma warning disable AL0432
#if not CLEANSCHEMA30
    [EventSubscriber(ObjectType::Table, Database::"Gen. Journal Line", 'OnAfterAccountNoOnValidateGetICPartnerAccount', '', false, false)]
    local procedure LegacyGenJournalOnAfterGetICPartnerAccount(var GenJournalLine: Record "Gen. Journal Line"; var ICPartner: Record "IC Partner")
    begin
        if not VerifyLegacyGenJournalICEvents then
            exit;

        LegacyGenJournalICEventCalls[1] += 1;
        GenJournalLine.TestField("Account No.", ICPartner.Code);
        GenJournalLine.TestField("IC Partner Code", ICPartner.Code);
        GenJournalLine.Description := LegacyGenJournalICDescriptionLbl;
    end;

    [EventSubscriber(ObjectType::Table, Database::"Gen. Journal Line", 'OnAfterAccountNoOnValidateGetICPartnerBalAccount', '', false, false)]
    local procedure LegacyGenJournalOnAfterGetICPartnerBalAccount(var GenJournalLine: Record "Gen. Journal Line"; var ICPartner: Record "IC Partner")
    begin
        if not VerifyLegacyGenJournalICEvents then
            exit;

        LegacyGenJournalICEventCalls[2] += 1;
        GenJournalLine.TestField("Bal. Account No.", ICPartner.Code);
        GenJournalLine.TestField("IC Partner Code", ICPartner.Code);
        GenJournalLine.Description := LegacyGenJournalICDescriptionLbl;
    end;
#endif

    [EventSubscriber(ObjectType::Table, Database::"Gen. Journal Line", 'OnBeforeIsCustVendICAdded', '', false, false)]
    local procedure LegacyGenJournalOnBeforeIsCustVendICAdded(GenJournalLine: Record "Gen. Journal Line"; var IsHandled: Boolean)
    begin
        if not VerifyLegacyGenJournalICEvents then
            exit;

        LegacyGenJournalICEventCalls[3] += 1;
        GenJournalLine.TestField("Account Type", GenJournalLine."Account Type"::"IC Partner");
        GenJournalLine.TestField("Account No.");
        IsHandled := true;
    end;

    [EventSubscriber(ObjectType::Table, Database::"Purchase Header", 'OnBeforeValidateSendICDocument', '', false, false)]
    local procedure LegacyPurchaseHeaderOnBeforeValidateSendICDocument(var PurchaseHeader: Record "Purchase Header"; xPurchaseHeader: Record "Purchase Header"; var IsHandled: Boolean)
    begin
        if not VerifyLegacyPurchaseHeaderICEvent then
            exit;

        LegacyPurchaseHeaderICEventCalls += 1;
        Assert.IsFalse(xPurchaseHeader."Send IC Document", 'The legacy event must receive the previous purchase header.');
        PurchaseHeader."Posting Description" := LegacyPurchaseHeaderICDescriptionLbl;
        IsHandled := true;
    end;

    [EventSubscriber(ObjectType::Table, Database::"Purchase Line", 'OnBeforeUpdateICPartner', '', false, false)]
    local procedure LegacyPurchaseLineOnBeforeUpdateICPartner(var PurchLine: Record "Purchase Line"; GLAcc: Record "G/L Account"; var PurchHeader: Record "Purchase Header"; var IsHandled: Boolean)
    begin
        if not VerifyLegacyPurchaseLineICEvents then
            exit;

        LegacyPurchaseLineICEventCalls[1] += 1;
        Assert.AreEqual(PurchLine."Document No.", PurchHeader."No.", 'The legacy event must receive the current purchase header.');
        PurchLine.Description := LegacyPurchaseLineICDescriptionLbl;
        PurchHeader."Posting Description" := LegacyPurchaseLineICDescriptionLbl;
        IsHandled := true;
    end;

    [EventSubscriber(ObjectType::Table, Database::"Purchase Line", 'OnAfterUpdateICPartner', '', false, false)]
    local procedure LegacyPurchaseLineOnAfterUpdateICPartner(var PurchaseLine: Record "Purchase Line"; PurchaseHeader: Record "Purchase Header")
    begin
        if not VerifyLegacyPurchaseLineICEvents then
            exit;

        LegacyPurchaseLineICEventCalls[2] += 1;
        Assert.AreEqual(
            LegacyPurchaseLineICDescriptionLbl, PurchaseHeader."Posting Description",
            'The legacy post-update event must receive the purchase header changed by the pre-update subscriber.');
    end;

    [EventSubscriber(ObjectType::Table, Database::"Sales Line", 'OnBeforeDoUpdateICPartner', '', false, false)]
    local procedure LegacySalesLineOnBeforeDoUpdateICPartner(var SalesLine: Record "Sales Line"; SalesHeader: Record "Sales Header"; var IsHandled: Boolean)
    begin
        if LegacySalesLineICEventMode = 0 then
            exit;

        LegacySalesLineICEventCalls[1] += 1;
        Assert.AreEqual(SalesLine."Document No.", SalesHeader."No.", 'The legacy event must receive the current sales header.');
        if LegacySalesLineICEventMode = 1 then begin
            SalesLine.Description := LegacySalesLineICDescriptionLbl;
            IsHandled := true;
        end;
    end;

    [EventSubscriber(ObjectType::Table, Database::"Sales Line", 'OnBeforeUpdateICPartner', '', false, false)]
    local procedure LegacySalesLineOnBeforeUpdateICPartner(SalesHeader: Record "Sales Header"; var SalesLine: Record "Sales Line"; var ShouldUpdateICPartner: Boolean)
    begin
        if LegacySalesLineICEventMode = 0 then
            exit;

        LegacySalesLineICEventCalls[2] += 1;
        if LegacySalesLineICEventMode = 2 then begin
            SalesLine.Description := LegacySalesLineICDescriptionLbl;
            ShouldUpdateICPartner := false;
        end;
    end;

    [EventSubscriber(ObjectType::Table, Database::"Sales Line", 'OnBeforeSetICPartnerRefType', '', false, false)]
    local procedure LegacySalesLineOnBeforeSetICPartnerRefType(var SalesLine: Record "Sales Line"; NewType: Enum "IC Partner Reference Type"; FieldNo: Integer; var IsHandled: Boolean)
    begin
        if LegacySalesLineICEventMode = 0 then
            exit;

        LegacySalesLineICEventCalls[3] += 1;
        if LegacySalesLineICEventMode = 3 then begin
            SalesLine.Description := LegacySalesLineICDescriptionLbl;
            SalesLine."IC Partner Ref. Type" := SalesLine."IC Partner Ref. Type"::"G/L Account";
            IsHandled := true;
        end;
    end;

    [EventSubscriber(ObjectType::Table, Database::"Sales Line", 'OnAfterUpdateICPartner', '', false, false)]
    local procedure LegacySalesLineOnAfterUpdateICPartner(var SalesLine: Record "Sales Line"; SalesHeader: Record "Sales Header")
    begin
        if LegacySalesLineICEventMode <> 0 then
            LegacySalesLineICEventCalls[4] += 1;
    end;

    [EventSubscriber(ObjectType::Table, Database::"Sales Line", 'OnLookUpICPartnerReferenceTypeCaseElse', '', false, false)]
    local procedure LegacySalesLineOnLookUpICPartnerReferenceTypeCaseElse(var Sender: Record "Sales Line")
    begin
        if LegacySalesLineICEventMode <> 4 then
            exit;

        LegacySalesLineICEventCalls[5] += 1;
        Sender.Description := LegacySalesLineICDescriptionLbl;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"G/L Account-Indent", 'OnBeforeIndentICAccount', '', false, false)]
    local procedure OnBeforeIndentICAccount(var GLAcc: Record "G/L Account"; var IsHandled: Boolean)
    begin
        if VerifyLegacyICEvents then
            Error(LegacyICIndentEventErr);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Gen. Jnl.-Post Batch", 'OnProcessLinesOnAfterPostGenJournalLine', '', false, false)]
    local procedure OnProcessLinesOnAfterPostGenJournalLine(var GenJournalLine: Record "Gen. Journal Line"; CurrentICPartner: Code[20]; ICTransactionNo: Integer; var LastTaxLineNo: Integer)
    var
        ICGenJnlPostBatch: Codeunit "IC Gen. Jnl.-Post Batch";
    begin
        if not VerifyLegacyICEvents then
            exit;
        Assert.AreEqual(ICGenJnlPostBatch.GetICPartnerCode(), CurrentICPartner, 'The legacy event must receive the current IC partner.');
        Assert.AreEqual(ICGenJnlPostBatch.GetICTransactionNo(), ICTransactionNo, 'The legacy event must receive the current IC transaction.');
        Assert.IsTrue(ICTransactionNo > 0, 'The legacy posting event must receive a populated IC transaction.');
        LegacyICPostingEventCalls += 1;
    end;
#pragma warning restore AL0432
#endif

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"IC Mapping", 'OnAllowChangeCompanyForTempICAccounts', '', false, false)]
    local procedure OnAllowChangeCompanyForICAccounts(var IsChangeCompanyAllowed: Boolean; var TempPartnersICAccounts: Record "IC G/L Account" temporary)
    var
        PartnersICAccounts: Record "IC G/L Account";
    begin
        IsChangeCompanyAllowed := false;
        TempPartnersICAccounts.Reset();
        TempPartnersICAccounts.DeleteAll();
        PartnersICAccounts.FindSet();
        repeat
            TempPartnersICAccounts.TransferFields(PartnersICAccounts, true);
            TempPartnersICAccounts.Insert();
        until PartnersICAccounts.Next() = 0;
        TempPartnersICAccounts.Reset();
        TempPartnersICAccounts.FindSet();
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::MoveEntries, 'OnBeforeCheckGLAccountEntries', '', false, false)]
    local procedure OnBeforeCheckGLAccountEntries(var GLEntry: Record "G/L Entry"; var GLSetup: Record "General Ledger Setup"; var GLAccount: Record "G/L Account"; var IsHandled: Boolean)
    begin
        IsHandled := true;
    end;

    [EventSubscriber(ObjectType::Table, Database::Dimension, 'OnBeforeCheckIfDimUsedAsAnalysisViewDim', '', false, false)]
    local procedure OnBeforeCheckIfDimUsedAsAnalysisViewDim(AnalysisView: Record "Analysis View"; DimChecked: Code[20]; DimTypeChecked: Enum "Dim Type Checked"; CheckAllDim: Boolean; CheckAnalysisViewDim: Boolean; AnalysisViewChecked: Code[10]; var UsedAsAnalysisViewDim: Boolean; var IsHandled: Boolean)
    begin
        IsHandled := true;
    end;

    [EventSubscriber(ObjectType::Page, Page::"IC Dimensions Selector", 'OnBeforeSelectingDimensions', '', false, false)]
    local procedure OnBeforeSelectingDimensions(var IsHandled: Boolean; var Dimension: Record Dimension)
    begin
        IsHandled := true;
        Dimension.Reset();
    end;
}