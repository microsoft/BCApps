// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.TestLibraries.Inventory;

using Microsoft.Inventory.Costing;
using Microsoft.Inventory.Ledger;
using System.TestTools.TestRunner;

codeunit 137920 "Invt. Adjustment Test Scope" implements "Test Codeunit Scope"
{
    Access = Internal;
    EventSubscriberInstance = Manual;

    var
        TempEvidence: Record "Item Application Trace";
        Traversal: Codeunit "Item Application Traversal";
        ObservedItemNo: Code[20];
        Consumed: List of [BigInteger];
        Requests, BoundedBuilds, UnboundedBuilds: Integer;
        Logging: Boolean;
        FallbackErr: Label 'Unexpected standard application walk for item %1, root %2, valuation limited: %3.', Comment = '%1 = item, %2 = ledger entry, %3 = bounded';
        TraceKeyTok: Label 'inventoryAdjustmentTraversal', Locked = true;

    procedure BindSubscribers()
    begin
        BindSubscription(this);
        BindSubscription(Traversal);
    end;

    procedure UnbindSubscribers()
    begin
        UnbindSubscription(Traversal);
        UnbindSubscription(this);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Test Runner - Mgt", OnBeforeTestMethodRun, '', false, false)]
    local procedure ResetEvidence()
    begin
        Logging := true;
        Requests := 0;
        BoundedBuilds := 0;
        UnboundedBuilds := 0;
        Clear(ObservedItemNo);
        Clear(Consumed);
        Clear(TempEvidence);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Test Runner - Mgt", OnAfterTestMethodRun, '', false, false)]
    local procedure ReportEvidence()
    var
        TestOutput: Codeunit "Test Output";
        Evidence: Codeunit "Test Output Json";
    begin
        if not Logging then
            exit;
        Logging := false;
        if Requests = 0 then
            exit;
        Evidence := TestOutput.TestData();
        Evidence := Evidence.ReplaceElement(TraceKeyTok, '{}');
        Evidence.Add('requests', Requests);
        Evidence.Add('boundedBuilds', BoundedBuilds);
        Evidence.Add('unboundedBuilds', UnboundedBuilds);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Inventory Adjustment", OnGetChainOfAppliedEntriesOnBeforeCacheLookup, '', false, false)]
    local procedure CountRequest()
    begin
        Requests += 1;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Inventory Adjustment", OnGetChainOfAppliedEntriesOnCacheMiss, '', false, false)]
    local procedure RejectFallback(FromItemLedgerEntry: Record "Item Ledger Entry"; WithinValuationDate: Boolean)
    begin
        Error(FallbackErr, FromItemLedgerEntry."Item No.", FromItemLedgerEntry."Entry No.", WithinValuationDate);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Item Application Traversal", OnAfterBuildTrace, '', false, false)]
    local procedure RecordBuild(Root: Record "Item Ledger Entry"; WithinValuationDate: Boolean; var TempTrace: Record "Item Application Trace")
    var
        TempView: Record "Item Application Trace";
    begin
        if WithinValuationDate then
            BoundedBuilds += 1
        else
            UnboundedBuilds += 1;

        if (ObservedItemNo = '') or (Root."Item No." <> ObservedItemNo) or not WithinValuationDate then
            exit;
        TempView.Copy(TempTrace, true);
        TempView.Reset();
        TempView.SetRange("From Entry No.", Root."Entry No.");
        TempView.FindSet();
        repeat
            TempEvidence := TempView;
            TempEvidence.Insert();
        until TempView.Next() = 0;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Inventory Adjustment", OnExcludeAvgCostOnValuationDateOnAfterGetItemApplicationTrace, '', false, false)]
    local procedure RecordConsumption(var OutbndValueEntry: Record "Value Entry"; var OutbndEntryItemApplicationTrace: Record "Item Application Trace")
    var
        TempView: Record "Item Application Trace";
        Root: BigInteger;
    begin
        if (ObservedItemNo = '') or (OutbndValueEntry."Item No." <> ObservedItemNo) then
            exit;
        Root := OutbndValueEntry."Item Ledger Entry No.";
        TempView.Copy(OutbndEntryItemApplicationTrace, true);
        TempView.Reset();
        if TempView.FindSet() then begin
            repeat
                TempEvidence.Get(Root, TempView."Entry No.");
                TempEvidence.TestField(Level, 1);
            until TempView.Next() = 0;
            Consumed.Add(Root);
        end;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Adjustment Trace Monitor", OnCapture, '', false, false)]
    local procedure CaptureEvidence(ItemNo: Code[20]; var TempResult: Record "Item Application Trace"; var ConsumedRoots: List of [BigInteger]; var Attached: Boolean)
    begin
        ObservedItemNo := ItemNo;
        TempEvidence.Copy(TempResult, true);
        Consumed := ConsumedRoots;
        Attached := true;
    end;
}
