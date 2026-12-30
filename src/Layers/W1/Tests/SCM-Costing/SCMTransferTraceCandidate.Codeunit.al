// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

codeunit 137919 "SCM Transfer Trace Candidate"
{
    Access = Internal;
    EventSubscriberInstance = Manual;

    var
        TempEntries: Record "Item Ledger Entry" temporary;
        TempCandidate: Record "Item Application Trace";
        Assert: Codeunit Assert;
        TestItemNo: Code[20];
        TestItemId: Guid;
        Roots, Delivered: List of [BigInteger];
        Successors: Dictionary of [BigInteger, List of [BigInteger]];
        LatestValuation, Limits: Dictionary of [BigInteger, Date];
        ExpectCutoff, ConsumedChain: Boolean;
        ReferenceRoot: BigInteger;
        ReferenceLimit: Date;
        Cuts, Excluded, Retained: Integer;
        ScopeErr: Label 'Unexpected transfer trace input for item %1, entry %2.', Comment = '%1 = test item, %2 = ledger entry number';
        FallbackErr: Label 'Unexpected standard traversal for root %1. Only the explicit reference walks are allowed.', Comment = '%1 = ledger entry number';
        MismatchErr: Label 'Candidate and standard transfer traces differ for root %1, child %2.', Comment = '%1 = root ledger entry number, %2 = child ledger entry number';

    procedure Initialize(Item: Record Item; TestCutoff: Boolean)
    begin
        TestItemNo := Item."No.";
        TestItemId := Item.SystemId;
        ExpectCutoff := TestCutoff;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Inventory Adjustment", 'OnGetChainOfAppliedEntriesOnBeforeCacheLookup', '', false, false)]
    local procedure SupplyTrace(var TempTrace: Record "Item Application Trace"; FromItemLedgerEntry: Record "Item Ledger Entry"; WithinValuationDate: Boolean)
    var
        Root: BigInteger;
    begin
        Root := FromItemLedgerEntry."Entry No.";
        if not WithinValuationDate or (FromItemLedgerEntry."Item No." <> TestItemNo) or (ReferenceRoot <> 0) then
            Error(ScopeErr, TestItemNo, Root);
        if Delivered.Count() = 0 then begin
            TempTrace.Reset();
            Assert.RecordIsEmpty(TempTrace);
            BuildAndCheckTraces();
        end;
        if not Roots.Contains(Root) then
            Error(ScopeErr, TestItemNo, Root);
        TempEntries.Get(Root);
        FromItemLedgerEntry.TestField(SystemId, TempEntries.SystemId);
        if not Delivered.Contains(Root) then begin
            TempCandidate.SetRange("From Entry No.", Root);
            TempCandidate.FindSet();
            repeat
                TempTrace := TempCandidate;
                TempTrace.Insert();
            until TempCandidate.Next() = 0;
            Delivered.Add(Root);
        end;
        TempTrace.Get(Root, Root);
    end;

    procedure VerifyDelivery()
    begin
        Assert.AreEqual(5, Delivered.Count(), 'Adjustment must request and receive all five negative roots.');
        Assert.IsTrue(ConsumedChain, 'Average cost exclusion never received a nonempty candidate chain.');
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Inventory Adjustment", 'OnExcludeAvgCostOnValuationDateOnAfterGetItemApplicationTrace', '', false, false)]
    local procedure VerifyExclusionChain(var OutbndValueEntry: Record "Value Entry"; var OutbndEntryItemApplicationTrace: Record "Item Application Trace")
    var
        TempView: Record "Item Application Trace";
        Root: BigInteger;
    begin
        Root := OutbndValueEntry."Item Ledger Entry No.";
        Assert.IsTrue(Delivered.Contains(Root), 'Exclusion used a root not supplied by the candidate.');
        TempView.Copy(OutbndEntryItemApplicationTrace, true);
        TempView.Reset();
        TempCandidate.SetRange("From Entry No.", Root);
        Assert.AreEqual(TempCandidate.Count() - 1, TempView.Count(), 'Exclusion must receive all children but not the root.');
        if TempView.FindSet() then
            repeat
                TempCandidate.Get(Root, TempView."Entry No.");
                TempCandidate.TestField(Level, 1);
                ConsumedChain := true;
            until TempView.Next() = 0;
    end;

    local procedure BuildAndCheckTraces()
    var
        Item: Record Item;
        Entry: Record "Item Ledger Entry";
        OwnerFilter: Text;
        Root: BigInteger;
    begin
        Item.Get(TestItemNo);
        Item.TestField(SystemId, TestItemId);
        Item.TestField("Costing Method", Item."Costing Method"::Average);
        Entry.SetCurrentKey("Entry No.");
        Entry.SetRange("Item No.", TestItemNo);
        Entry.FindSet();
        repeat
            Entry.TestField("Variant Code", '');
            Entry.TestField("Invoiced Quantity", Entry.Quantity);
            Entry.TestField(Open, false);
            TempEntries := Entry;
            TempEntries.SystemId := Entry.SystemId;
            TempEntries.Insert(false, true);
            if OwnerFilter <> '' then
                OwnerFilter += '|';
            OwnerFilter += Format(Entry."Entry No.", 0, 9);
            ReadValuation(Entry);
        until Entry.Next() = 0;
        Assert.AreEqual(5, Roots.Count(), 'Unexpected number of transfer and sale roots.');
        ReadApplications(OwnerFilter);
        foreach Root in Roots do
            BuildAndCheckRoot(Root);
        if ExpectCutoff then begin
            Assert.AreEqual(2, Cuts, 'Both early roots must stop before the second shipment.');
            Assert.AreEqual(10, Excluded, 'The second transfer and sale must disappear under both early roots.');
            Assert.AreEqual(10, Retained, 'Children at the limit must remain reachable, including the later sale.');
        end else begin
            Assert.AreEqual(0, Cuts, 'The same-day fixture must not cut any application.');
            Assert.AreEqual(8, Retained, 'Both transfer roots must include both destination sales.');
        end;
    end;

    local procedure ReadValuation(Entry: Record "Item Ledger Entry")
    var
        ValueEntry: Record "Value Entry";
        Resolver: Codeunit "Avg. Cost Entry Point Handler";
    begin
        ValueEntry.SetCurrentKey("Item Ledger Entry No.", "Valuation Date");
        ValueEntry.SetRange("Item Ledger Entry No.", Entry."Entry No.");
        ValueEntry.FindLast();
        ValueEntry.TestField("Item No.", TestItemNo);
        ValueEntry.TestField("Location Code", Entry."Location Code");
        ValueEntry.TestField("Variant Code", '');
        ValueEntry.TestField("Valuation Date", Entry."Posting Date");
        LatestValuation.Add(Entry."Entry No.", ValueEntry."Valuation Date");
        if not Entry.Positive then begin
            Roots.Add(Entry."Entry No.");
            Limits.Add(Entry."Entry No.", Resolver.GetMaxValuationDate(Entry, ValueEntry));
        end;
    end;

    local procedure ReadApplications(OwnerFilter: Text)
    var
        Application: Record "Item Application Entry";
        Owners: List of [BigInteger];
        Owner, Parent: BigInteger;
    begin
        // Include foreign owners touching the fixture. These tests allow one signed application per movement.
        Application.FilterGroup(-1);
        Application.SetFilter("Item Ledger Entry No.", OwnerFilter);
        Application.SetFilter("Inbound Item Entry No.", OwnerFilter);
        Application.SetFilter("Outbound Item Entry No.", OwnerFilter);
        Application.SetFilter("Transferred-from Entry No.", OwnerFilter);
        Application.FilterGroup(0);
        Application.FindSet();
        repeat
            Owner := Application."Item Ledger Entry No.";
            if not TempEntries.Get(Owner) or Owners.Contains(Owner) then
                Error(ScopeErr, TestItemNo, Owner);
            Owners.Add(Owner);
            Application.TestField("Transferred-from Entry No.", 0);
            Application.TestField(Quantity, TempEntries.Quantity);
            Application.TestField("Posting Date", TempEntries."Posting Date");
            if TempEntries.Positive then begin
                Application.TestField("Inbound Item Entry No.", Owner);
                Parent := Application."Outbound Item Entry No.";
            end else begin
                Application.TestField("Outbound Item Entry No.", Owner);
                Parent := Application."Inbound Item Entry No.";
            end;
            if TempEntries."Entry Type" = TempEntries."Entry Type"::Purchase then begin
                Application.TestField("Outbound Item Entry No.", 0);
                continue;
            end;
            if (Parent >= Owner) or not TempEntries.Get(Parent) then
                Error(ScopeErr, TestItemNo, Owner);
            TempEntries.TestField(Positive, Application.Quantity < 0);
            AddSuccessor(Parent, Owner);
        until Application.Next() = 0;
        Assert.AreEqual(TempEntries.Count(), Owners.Count(), 'An application owner is missing.');
    end;

    local procedure AddSuccessor(Parent: BigInteger; Owner: BigInteger)
    var
        Children: List of [BigInteger];
    begin
        if not Successors.Get(Parent, Children) then
            Successors.Add(Parent, Children);
        Children.Add(Owner);
    end;

    local procedure BuildAndCheckRoot(RootNo: BigInteger)
    var
        Root: Record "Item Ledger Entry";
        TempChildren, TempReference: Record "Item Ledger Entry" temporary;
        Limit: Date;
    begin
        Root.Get(RootNo);
        Limit := Limits.Get(RootNo);
        Assert.AreEqual(LatestValuation.Get(RootNo), Limit, 'Expected a finite Day limit for the root.');
        Walk(RootNo, Limit, TempChildren);

        // The standard walks are oracles only. Neither supplies rows to the adjustment cache.
        ReadReference(Root, true, Limit, TempReference);
        Assert.AreEqual(TempReference.Count(), TempChildren.Count(), 'Unexpected bounded child count.');
        if TempReference.FindSet() then
            repeat
                if not TempChildren.Get(TempReference."Entry No.") then
                    Error(MismatchErr, RootNo, TempReference."Entry No.");
                TempChildren.TestField("Item No.", TempReference."Item No.");
                TempChildren.TestField("Location Code", TempReference."Location Code");
                TempChildren.TestField("Variant Code", TempReference."Variant Code");
                TempChildren.TestField(Positive, TempReference.Positive);
                TempChildren.TestField("Order Type", TempReference."Order Type");
                TempChildren.TestField("Order No.", TempReference."Order No.");
                TempChildren.TestField("Order Line No.", TempReference."Order Line No.");
                Retained += 1;
            until TempReference.Next() = 0;
        if ExpectCutoff then
            CheckUnrestricted(Root, Limit, TempChildren);
        TempCandidate.CreateChain(Root, TempChildren);
    end;

    local procedure Walk(Root: BigInteger; Limit: Date; var TempChildren: Record "Item Ledger Entry" temporary)
    var
        Pending, Children: List of [BigInteger];
        Child: BigInteger;
        Position: Integer;
    begin
        Pending.Add(Root);
        while Position < Pending.Count() do begin
            Position += 1;
            if Successors.Get(Pending.Get(Position), Children) then
                foreach Child in Children do begin
                    // The child owns this application. Cut before enqueueing, not after visiting descendants.
                    if LatestValuation.Get(Child) > Limit then begin
                        Cuts += 1;
                        continue;
                    end;
                    TempEntries.Get(Child);
                    TempChildren := TempEntries;
                    TempChildren.Insert();
                    Pending.Add(Child);
                end;
        end;
    end;

    local procedure CheckUnrestricted(Root: Record "Item Ledger Entry"; Limit: Date; var TempChildren: Record "Item Ledger Entry" temporary)
    var
        TempAll: Record "Item Ledger Entry" temporary;
    begin
        ReadReference(Root, false, 0D, TempAll);
        if TempAll.FindSet() then
            repeat
                if LatestValuation.Get(TempAll."Entry No.") = Limit then
                    TempChildren.Get(TempAll."Entry No.")
                else begin
                    if (LatestValuation.Get(TempAll."Entry No.") < Limit) or TempChildren.Get(TempAll."Entry No.") then
                        Error(MismatchErr, Root."Entry No.", TempAll."Entry No.");
                    Excluded += 1;
                end;
            until TempAll.Next() = 0;
    end;

    local procedure ReadReference(Root: Record "Item Ledger Entry"; Bounded: Boolean; Limit: Date; var TempReference: Record "Item Ledger Entry" temporary)
    var
        Application: Record "Item Application Entry";
    begin
        ReferenceRoot := Root."Entry No.";
        ReferenceLimit := Limit;
        Application.GetVisitedEntries(Root, TempReference, Bounded);
        Assert.AreEqual(0, ReferenceRoot, 'Expected the table 339 root callback.');
    end;

    [EventSubscriber(ObjectType::Table, Database::"Item Application Entry", 'OnCheckIsCyclicalLoopOnBeforeCheckCyclicForwardToAppliedInbounds', '', false, false)]
    local procedure RejectFallback(CheckItemLedgEntry: Record "Item Ledger Entry"; FromItemLedgEntry: Record "Item Ledger Entry"; MaxValuationDate: Date; var IsCyclicalLoop: Boolean)
    begin
        if (CheckItemLedgEntry."Entry No." <> -1) or (FromItemLedgEntry."Item No." <> TestItemNo) then
            exit;
        if (FromItemLedgEntry."Entry No." <> ReferenceRoot) or (MaxValuationDate <> ReferenceLimit) or IsCyclicalLoop then
            Error(FallbackErr, FromItemLedgEntry."Entry No.");
        ReferenceRoot := 0;
    end;
}
