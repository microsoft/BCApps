// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Inventory.Costing;

using Microsoft.Inventory.Ledger;

codeunit 5844 "Item Application Traversal"
{
    Access = Internal;
    EventSubscriberInstance = Manual;

    var
        TempVisited: Record "Item Ledger Entry" temporary;
        RootNo: BigInteger;
        Inbounds, Outbounds: List of [BigInteger];
        SeenInbounds, SeenOutbounds, EligibleOwners: Dictionary of [BigInteger, Boolean];
        Horizon: Date;
        MissingEntryErr: Label 'Cannot build the application trace for root %1: item ledger entry %2 was not found.', Comment = '%1 = root entry number, %2 = missing entry number';
        MissingValueErr: Label 'Cannot resolve the valuation limit for item ledger entry %1 without a value entry.', Comment = '%1 = root entry number';

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Inventory Adjustment", OnGetChainOfAppliedEntriesOnBeforeCacheLookup, '', false, false)]
    local procedure SupplyTrace(var TempTrace: Record "Item Application Trace"; FromItemLedgerEntry: Record "Item Ledger Entry"; WithinValuationDate: Boolean)
    var
        Traversal: Codeunit "Item Application Traversal";
    begin
        if TempTrace.Get(FromItemLedgerEntry."Entry No.", FromItemLedgerEntry."Entry No.") then
            exit;

        // The caller owns the cache. Never share a frontier or a valuation decision across cache misses.
        Traversal.BuildTrace(FromItemLedgerEntry, WithinValuationDate, TempTrace);
    end;

    internal procedure BuildTrace(Root: Record "Item Ledger Entry"; WithinValuationDate: Boolean; var TempTrace: Record "Item Application Trace")
    var
        ValueEntry: Record "Value Entry";
        Resolver: Codeunit "Avg. Cost Entry Point Handler";
        InboundIndex, OutboundIndex: Integer;
    begin
        RootNo := Root."Entry No.";
        if WithinValuationDate then begin
            ValueEntry.SetCurrentKey("Item Ledger Entry No.", "Valuation Date");
            ValueEntry.SetRange("Item Ledger Entry No.", RootNo);
            if not ValueEntry.FindLast() then
                Error(MissingValueErr, RootNo);
            Horizon := Resolver.GetMaxValuationDate(Root, ValueEntry);
        end;

        if Root.Positive then
            QueueInbound(RootNo)
        else begin
            QueueOutbound(RootNo);
            if ((Root."Entry Type" = Root."Entry Type"::Consumption) and (Root."Order Type" = Root."Order Type"::Production)) or
               ((Root."Entry Type" = Root."Entry Type"::"Assembly Consumption") and (Root."Order Type" = Root."Order Type"::Assembly))
            then
                IncludeOrderOutputs(Root);
        end;

        InboundIndex := 0;
        OutboundIndex := 0;
        while (InboundIndex < Inbounds.Count()) or (OutboundIndex < Outbounds.Count()) do begin
            while InboundIndex < Inbounds.Count() do begin
                InboundIndex += 1;
                FollowInbound(Inbounds.Get(InboundIndex));
            end;
            while OutboundIndex < Outbounds.Count() do begin
                OutboundIndex += 1;
                FollowOutbound(Outbounds.Get(OutboundIndex));
            end;
        end;
        TempTrace.CreateChain(Root, TempVisited);
        OnAfterBuildTrace(Root, WithinValuationDate, TempTrace);
    end;

    [InternalEvent(false, false)]
    local procedure OnAfterBuildTrace(Root: Record "Item Ledger Entry"; WithinValuationDate: Boolean; var TempTrace: Record "Item Application Trace")
    begin
    end;

    local procedure QueueInbound(EntryNo: BigInteger)
    begin
        if SeenInbounds.Add(EntryNo, true) then
            Inbounds.Add(EntryNo);
    end;

    local procedure QueueOutbound(EntryNo: BigInteger)
    begin
        if SeenOutbounds.Add(EntryNo, true) then
            Outbounds.Add(EntryNo);
    end;

    local procedure FollowInbound(EntryNo: BigInteger)
    var
        Application: Record "Item Application Entry";
        OutboundLinks: Query "Item Application Entries Outb.";
        TransferLinks: Query "Item Application Entries";
        HasOutbounds: Boolean;
    begin
        HasOutbounds := Application.AppliedOutbndEntryExists(OutboundLinks, EntryNo, false, false);
        if HasOutbounds then
            repeat
                if WithinLimit(OutboundLinks.Item_Ledger_Entry_No) then begin
                    Visit(OutboundLinks.Outbound_Item_Entry_No);
                    if not SeenOutbounds.ContainsKey(OutboundLinks.Outbound_Item_Entry_No) then begin
                        QueueOutbound(OutboundLinks.Outbound_Item_Entry_No);
                        IncludeOrderOutputs(TempVisited);
                    end;
                end;
            until not OutboundLinks.Read();

        // A positive root also checks transfers when it has no ordinary outbounds.
        if HasOutbounds or (EntryNo = RootNo) then
            if Application.AppliedInbndTransEntryExists(TransferLinks, EntryNo, false) then
                repeat
                    if WithinLimit(TransferLinks.Item_Ledger_Entry_No) then begin
                        Visit(TransferLinks.Inbound_Item_Entry_No);
                        QueueInbound(TransferLinks.Inbound_Item_Entry_No);
                    end;
                until not TransferLinks.Read();
    end;

    local procedure FollowOutbound(EntryNo: BigInteger)
    var
        Application: Record "Item Application Entry";
        InboundLinks: Query "Item Application Entries Inb.";
    begin
        if Application.AppliedInbndEntryExists(InboundLinks, EntryNo, false) then
            repeat
                if WithinLimit(InboundLinks.Item_Ledger_Entry_No) then begin
                    Visit(InboundLinks.Inbound_Item_Entry_No);
                    QueueInbound(InboundLinks.Inbound_Item_Entry_No);
                end;
            until not InboundLinks.Read();
    end;

    local procedure WithinLimit(Owner: BigInteger): Boolean
    var
        ValueEntry: Record "Value Entry";
        Eligible: Boolean;
    begin
        if Horizon = 0D then
            exit(true);
        if EligibleOwners.Get(Owner, Eligible) then
            exit(Eligible);
        // The application owner need not be the endpoint. Check before enqueueing any descendants.
        ValueEntry.SetRange("Item Ledger Entry No.", Owner);
        ValueEntry.SetFilter("Valuation Date", '>%1', Horizon);
        Eligible := ValueEntry.IsEmpty();
        EligibleOwners.Add(Owner, Eligible);
        exit(Eligible);
    end;

    local procedure Visit(EntryNo: BigInteger)
    var
        Entry: Record "Item Ledger Entry";
    begin
        if TempVisited.Get(EntryNo) then
            exit;
        if not Entry.Get(EntryNo) then
            Error(MissingEntryErr, RootNo, EntryNo);
        TempVisited := Entry;
        TempVisited.Insert();
    end;

    local procedure IncludeOrderOutputs(Consumption: Record "Item Ledger Entry")
    var
        Output: Record "Item Ledger Entry";
        OutputType: Enum "Item Ledger Entry Type";
    begin
        if Consumption.Positive then
            exit;
        case Consumption."Order Type" of
            Consumption."Order Type"::Production:
                OutputType := OutputType::Output;
            Consumption."Order Type"::Assembly:
                OutputType := OutputType::"Assembly Output";
            else
                exit;
        end;
        if Consumption."Entry Type" = OutputType then
            exit;

        // Match the item-level existence check, then expand the order across items.
        Output.SetRange("Item No.", Consumption."Item No.");
        Output.SetRange("Entry Type", OutputType);
        if Output.IsEmpty() then
            exit;
        Output.SetRange("Item No.");
        Output.SetRange("Order Type", Consumption."Order Type");
        Output.SetRange("Order No.", Consumption."Order No.");
        if OutputType = OutputType::Output then
            Output.SetRange("Order Line No.", Consumption."Order Line No.");
        if Horizon <> 0D then
            Output.SetRange("Posting Date", 0D, Horizon);
        if Output.FindSet() then
            repeat
                Visit(Output."Entry No.");
                if Output.Positive then
                    QueueInbound(Output."Entry No.");
            until Output.Next() = 0;
    end;
}
