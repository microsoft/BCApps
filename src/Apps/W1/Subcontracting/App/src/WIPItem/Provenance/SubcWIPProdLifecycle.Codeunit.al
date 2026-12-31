// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Manufacturing.Subcontracting;

using Microsoft.Inventory.Journal;
using Microsoft.Manufacturing.Document;

codeunit 20584 "Subc. WIP Prod. Lifecycle"
{
    Access = Internal;
    SingleInstance = true;

    internal procedure ExpectStatusTransfer(Source: Record "Production Order"; Destination: Record "Production Order")
    begin
        TempStatusTransfers.Init();
        TempStatusTransfers."Destination ID" := Destination.SystemId;
        TempStatusTransfers."Source ID" := Source.SystemId;
        TempStatusTransfers."Source Status" := Source.Status;
        TempStatusTransfers."Source No." := Source."No.";
        TempStatusTransfers."Destination Status" := Destination.Status;
        TempStatusTransfers."Destination No." := Destination."No.";
        TempStatusTransfers."Root ID" := Source."Subc. WIP Provenance Root";
        TempStatusTransfers.Insert();
    end;

    internal procedure ExpectRootInitialization(Original: Record "Production Order"; RootID: Guid)
    begin
        InitializingHeader := Original;
        InitializingHeader."Subc. WIP Provenance Root" := RootID;
    end;

    [EventSubscriber(ObjectType::Table, Database::"Production Order", OnBeforeInsertEvent, '', false, false)]
    local procedure BeforeHeaderInsert(var Rec: Record "Production Order"; RunTrigger: Boolean)
    var
        CurrentSource: Record "Production Order";
        TempExpected: Record "Subc. WIP Status Transfer";
    begin
        if Rec.IsTemporary() then
            exit;
        if TempStatusTransfers.Get(Rec.SystemId) then begin
            if TempStatusTransfers.Consumed then
                Manager.RaiseRootError();
            TempExpected := TempStatusTransfers;
            // Temporary session state survives rollback: a failed attempt must not leave permission.
            TempStatusTransfers.Consumed := true;
            TempStatusTransfers.Modify();
            if (TempExpected."Destination Status" <> Rec.Status) or
               (TempExpected."Destination No." <> Rec."No.") or
               (TempExpected."Root ID" <> Rec."Subc. WIP Provenance Root")
            then
                Manager.RaiseRootError();
            if not CurrentSource.GetBySystemId(TempExpected."Source ID") then
                Manager.RaiseRootError();
            if (CurrentSource.Status <> TempExpected."Source Status") or
               (CurrentSource."No." <> TempExpected."Source No.") or
               (CurrentSource.Status = Rec.Status) or
               IsNullGuid(TempExpected."Root ID") or
               (CurrentSource."Subc. WIP Provenance Root" <> TempExpected."Root ID")
            then
                Manager.RaiseRootError();
            exit;
        end;
        if not Manager.IsAssessmentComplete() then
            exit;
        TempStatusTransfers.Reset();
        TempStatusTransfers.SetRange("Destination Status", Rec.Status);
        TempStatusTransfers.SetRange("Destination No.", Rec."No.");
        TempStatusTransfers.SetRange("Root ID", Rec."Subc. WIP Provenance Root");
        TempStatusTransfers.SetRange(Consumed, false);
        if not TempStatusTransfers.IsEmpty() then
            Manager.RaiseRootError();
        // A copied buffer or a reused deleted number is fresh work, never an adoption of its old root.
        Clear(Rec."Subc. WIP Provenance Root");
    end;

    [EventSubscriber(ObjectType::Table, Database::"Production Order", OnBeforeModifyEvent, '', false, false)]
    local procedure BeforeHeaderModify(var Rec: Record "Production Order"; var xRec: Record "Production Order"; RunTrigger: Boolean)
    var
        Original: Record "Production Order";
        Expected: Record "Production Order";
    begin
        if Rec.IsTemporary() then
            exit;
        if Original.GetBySystemId(Rec.SystemId) then begin
            Expected := InitializingHeader;
            Clear(InitializingHeader);
            if IsNullGuid(Original."Subc. WIP Provenance Root") and not IsNullGuid(Rec."Subc. WIP Provenance Root") then
                if (Expected.SystemId <> Original.SystemId) or (Expected.Status <> Rec.Status) or
                   (Expected."No." <> Rec."No.") or
                   (Expected."Subc. WIP Provenance Root" <> Rec."Subc. WIP Provenance Root")
                then
                    Manager.RaiseRootError();
            Manager.AssertProductionHeaderIdentity(Rec, Original);
            if not IsNullGuid(Original."Subc. WIP Provenance Root") then
                if (Rec.Status <> Original.Status) or (Rec."No." <> Original."No.") then
                    Manager.RaiseRootError();
        end;
    end;

    [EventSubscriber(ObjectType::Table, Database::"Production Order", OnBeforeRenameEvent, '', false, false)]
    local procedure BeforeHeaderRename(var Rec: Record "Production Order"; var xRec: Record "Production Order"; RunTrigger: Boolean)
    begin
        if not Rec.IsTemporary() and not IsNullGuid(xRec."Subc. WIP Provenance Root") then
            Manager.RaiseRootError();
    end;

    [EventSubscriber(ObjectType::Table, Database::"Prod. Order Line", OnBeforeInsertEvent, '', false, false)]
    local procedure BeforeLineInsert(var Rec: Record "Prod. Order Line"; RunTrigger: Boolean)
    var
        Original: Record "Prod. Order Line";
    begin
        Manager.AssertProductionLineIdentity(Rec, Original);
    end;

    [EventSubscriber(ObjectType::Table, Database::"Prod. Order Line", OnBeforeModifyEvent, '', false, false)]
    local procedure BeforeLineModify(var Rec: Record "Prod. Order Line"; var xRec: Record "Prod. Order Line"; RunTrigger: Boolean)
    var
        Original: Record "Prod. Order Line";
    begin
        if Rec.IsTemporary() then
            exit;
        if Original.GetBySystemId(Rec.SystemId) then
            Manager.AssertProductionLineIdentity(Rec, Original);
    end;

    [EventSubscriber(ObjectType::Table, Database::"Prod. Order Line", OnBeforeRenameEvent, '', false, false)]
    local procedure BeforeLineRename(var Rec: Record "Prod. Order Line"; var xRec: Record "Prod. Order Line"; RunTrigger: Boolean)
    begin
        Manager.AssertProductionLineIdentity(Rec, xRec);
    end;

    [EventSubscriber(ObjectType::Table, Database::"Prod. Order Routing Line", OnBeforeInsertEvent, '', false, false)]
    local procedure BeforeRoutingInsert(var Rec: Record "Prod. Order Routing Line"; RunTrigger: Boolean)
    var
        Original: Record "Prod. Order Routing Line";
    begin
        Manager.AssertProductionRoutingIdentity(Rec, Original);
    end;

    [EventSubscriber(ObjectType::Table, Database::"Prod. Order Routing Line", OnBeforeModifyEvent, '', false, false)]
    local procedure BeforeRoutingModify(var Rec: Record "Prod. Order Routing Line"; var xRec: Record "Prod. Order Routing Line"; RunTrigger: Boolean)
    var
        Original: Record "Prod. Order Routing Line";
    begin
        if Rec.IsTemporary() then
            exit;
        if Original.GetBySystemId(Rec.SystemId) then
            Manager.AssertProductionRoutingIdentity(Rec, Original);
    end;

    [EventSubscriber(ObjectType::Table, Database::"Prod. Order Routing Line", OnBeforeRenameEvent, '', false, false)]
    local procedure BeforeRoutingRename(var Rec: Record "Prod. Order Routing Line"; var xRec: Record "Prod. Order Routing Line"; RunTrigger: Boolean)
    begin
        Manager.AssertProductionRoutingIdentity(Rec, xRec);
    end;

    [EventSubscriber(ObjectType::Report, Report::"Refresh Production Order", OnBeforeRefreshProductionOrder, '', false, false)]
    local procedure BeforeRefresh(ProductionOrder: Record "Production Order"; CalcLines: Boolean; CalcRoutings: Boolean; CalcComponents: Boolean)
    begin
        Manager.AssertProductionRefresh(ProductionOrder, CalcLines, CalcRoutings, CalcComponents);
    end;

    [EventSubscriber(ObjectType::Report, Report::"Refresh Production Order", OnBeforeUpdateRoutingNo, '', false, false)]
    local procedure BeforeUpdateRoutingNo(var ProductionOrder: Record "Production Order"; RoutingNo: Code[20])
    var
        Candidate: Record "Production Order";
    begin
        Candidate := ProductionOrder;
        Candidate."Routing No." := RoutingNo;
        Manager.AssertProductionHeaderIdentity(Candidate, ProductionOrder);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Create Prod. Order Lines", OnBeforeCopy, '', false, false)]
    local procedure BeforeCreateLines(var ProductionOrder: Record "Production Order")
    begin
        Manager.AssertProductionRefresh(ProductionOrder, true, true, true);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Create Prod. Order Lines", OnBeforeDeleteLinesForProductionOrder, '', false, false)]
    local procedure BeforeDeleteLines(ProductionOrder: Record "Production Order")
    begin
        Manager.AssertProductionRefresh(ProductionOrder, true, true, true);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Calculate Prod. Order", OnCalculateOnBeforeInitializeProdOrderLine, '', false, false)]
    local procedure BeforeCalculate(ProdOrderLine: Record "Prod. Order Line"; CalcRouting: Boolean; DeleteRelations: Boolean)
    begin
        Manager.AssertProductionCalculation(ProdOrderLine, CalcRouting, DeleteRelations);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Calculate Prod. Order", OnCalculateOnBeforeDeleteRelations, '', false, false)]
    local procedure BeforeCalculateDelete(ProdOrderLine: Record "Prod. Order Line"; CalcRouting: Boolean)
    begin
        Manager.AssertProductionCalculation(ProdOrderLine, CalcRouting, true);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Prod. Order Status Management", OnBeforeChangeStatusOnProdOrder, '', false, false)]
    local procedure BeforeChangeStatus(var ProductionOrder: Record "Production Order"; NewStatus: Option Quote,Planned,"Firm Planned",Released,Finished; NewPostingDate: Date)
    var
        StatusManagement: Codeunit "Prod. Order Status Management";
    begin
        if not Manager.IsAssessmentComplete() then
            exit;
        Manager.AssertProductionRefresh(ProductionOrder, false, false, false);
        StatusManagement.CheckPlannedFlush(ProductionOrder, "Production Order Status".FromInteger(NewStatus), NewPostingDate);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Prod. Order Status Management", OnBeforeTransProdOrder, '', false, false)]
    local procedure BeforeTransfer(var FromProdOrder: Record "Production Order")
    begin
        if not Manager.IsAssessmentComplete() then
            exit;
        Manager.AssertProductionRefresh(FromProdOrder, false, false, false);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Prod. Order Status Management", OnTransProdOrderOnBeforeToProdOrderInsert, '', false, false)]
    local procedure BeforeStatusHeaderInsert(var ToProdOrder: Record "Production Order"; FromProdOrder: Record "Production Order")
    begin
        CarryStatusRoot(FromProdOrder, ToProdOrder);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Prod. Order Status Management", OnTransProdOrderOnBeforeInsert, '', false, false)]
    local procedure CheckTransferredStatusDestination(FromProductionOrder: Record "Production Order"; ToProductionOrder: Record "Production Order"; var InsertWithSystemId: Boolean)
    begin
        CheckStatusDestination(FromProductionOrder, ToProductionOrder, InsertWithSystemId);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Prod. Order Status Management", OnTransferReopenProdOrderOnBeforeInsert, '', false, false)]
    local procedure CheckReopenedStatusDestination(FromProductionOrder: Record "Production Order"; ToProductionOrder: Record "Production Order"; var InsertWithSystemId: Boolean)
    begin
        CheckStatusDestination(FromProductionOrder, ToProductionOrder, InsertWithSystemId);
    end;

    local procedure CheckStatusDestination(FromProductionOrder: Record "Production Order"; ToProductionOrder: Record "Production Order"; var InsertWithSystemId: Boolean)
    var
        CurrentSource: Record "Production Order";
        TempExpected: Record "Subc. WIP Status Transfer";
    begin
        if not Manager.IsAssessmentComplete() then
            exit;
        // This read-only producer boundary distinguishes a lost status relationship from a new copy,
        // even if another preparatory subscriber replaced every destination identity field.
        if not TempStatusTransfers.Get(ToProductionOrder.SystemId) then
            Manager.RaiseRootError();
        TempExpected := TempStatusTransfers;
        if TempExpected.Consumed or (TempExpected."Source ID" <> FromProductionOrder.SystemId) then
            Manager.RaiseRootError();
        // A failed producer validation must not leave the same buffer authorized after rollback.
        TempStatusTransfers.Consumed := true;
        TempStatusTransfers.Modify();
        if (TempExpected."Source Status" <> FromProductionOrder.Status) or
           (TempExpected."Source No." <> FromProductionOrder."No.") or
           (TempExpected."Destination Status" <> ToProductionOrder.Status) or
           (TempExpected."Destination No." <> ToProductionOrder."No.") or
           (TempExpected."Root ID" <> ToProductionOrder."Subc. WIP Provenance Root")
        then
            Manager.RaiseRootError();
        CurrentSource.GetBySystemId(TempExpected."Source ID");
        if (CurrentSource.Status <> TempExpected."Source Status") or
           (CurrentSource."No." <> TempExpected."Source No.") or
           (CurrentSource."Subc. WIP Provenance Root" <> TempExpected."Root ID")
        then
            Manager.RaiseRootError();
        Manager.AssertProductionHeaderIdentity(ToProductionOrder, CurrentSource);
        TempStatusTransfers.Get(TempExpected."Destination ID");
        TempStatusTransfers.Consumed := false;
        TempStatusTransfers.Modify();
        // Preserve the validated destination ID through OnBeforeInsertEvent.
        InsertWithSystemId := true;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Prod. Order Status Management", OnBeforeProcessProdOrderForReopen, '', false, false)]
    local procedure BeforeDirectReopen(ProductionOrder: Record "Production Order")
    begin
        Manager.AssertProductionRefresh(ProductionOrder, false, false, false);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Prod. Order Status Management", OnBeforeReopenProdOrderInsert, '', false, false)]
    local procedure BeforeReopenInsert(FromProductionOrder: Record "Production Order"; var ToProductionOrder: Record "Production Order")
    begin
        CarryStatusRoot(FromProductionOrder, ToProductionOrder);
    end;

    local procedure CarryStatusRoot(Source: Record "Production Order"; var Destination: Record "Production Order")
    begin
        if Manager.IsAssessmentComplete() then begin
            if IsNullGuid(Source."Subc. WIP Provenance Root") then
                Manager.InitializeRoot(Source);
            Manager.TransferRoot(Source, Destination);
        end;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Prod. Order Status Management", OnCheckPlannedFlushOnAfterCalculateOutput, '', false, false)]
    local procedure CheckPlannedOutput(ProductionOrder: Record "Production Order"; ProdOrderLine: Record "Prod. Order Line"; ProdOrderRoutingLine: Record "Prod. Order Routing Line"; ItemJournalLine: Record "Item Journal Line")
    begin
        Manager.AssertPlannedProductionOutput(ProductionOrder, ProdOrderLine, ProdOrderRoutingLine, ItemJournalLine);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Prod. Order Status Management", OnFlushProdOrderProcessProdOrderRtngLineOnBeforePostOutput, '', false, false)]
    local procedure CheckFlushedOutput(ProductionOrder: Record "Production Order"; ProdOrderLine: Record "Prod. Order Line"; ProdOrderRoutingLine: Record "Prod. Order Routing Line"; ItemJournalLine: Record "Item Journal Line")
    begin
        Manager.AssertPlannedProductionOutput(ProductionOrder, ProdOrderLine, ProdOrderRoutingLine, ItemJournalLine);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Prod. Order Status Management", OnBeforeFlushProdOrder, '', false, false)]
    local procedure BeforeDirectFlush(var ProductionOrder: Record "Production Order"; NewStatus: Enum "Production Order Status"; PostingDate: Date)
    var
        StatusManagement: Codeunit "Prod. Order Status Management";
    begin
        if Manager.IsAssessmentComplete() then
            StatusManagement.CheckPlannedFlush(ProductionOrder, NewStatus, PostingDate);
    end;

    var
        TempStatusTransfers: Record "Subc. WIP Status Transfer";
        InitializingHeader: Record "Production Order";
        Manager: Codeunit "Subc. WIP Provenance Mgt.";
}
