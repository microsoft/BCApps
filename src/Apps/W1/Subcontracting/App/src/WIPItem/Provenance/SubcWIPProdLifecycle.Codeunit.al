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
        StatusTransfers.Init();
        StatusTransfers."Destination ID" := Destination.SystemId;
        StatusTransfers."Source ID" := Source.SystemId;
        StatusTransfers."Source Status" := Source.Status;
        StatusTransfers."Source No." := Source."No.";
        StatusTransfers."Destination Status" := Destination.Status;
        StatusTransfers."Destination No." := Destination."No.";
        StatusTransfers."Root ID" := Source."Subc. WIP Provenance Root";
        StatusTransfers.Insert();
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
        Expected: Record "Subc. WIP Status Transfer";
    begin
        if Rec.IsTemporary() then
            exit;
        if StatusTransfers.Get(Rec.SystemId) then begin
            if StatusTransfers.Consumed then
                Error(RootErr);
            Expected := StatusTransfers;
            // Temporary session state survives rollback: a failed attempt must not leave permission.
            StatusTransfers.Consumed := true;
            StatusTransfers.Modify();
            if (Expected."Destination Status" <> Rec.Status) or
               (Expected."Destination No." <> Rec."No.") or
               (Expected."Root ID" <> Rec."Subc. WIP Provenance Root")
            then
                Error(RootErr);
            if not CurrentSource.GetBySystemId(Expected."Source ID") then
                Error(RootErr);
            if (CurrentSource.Status <> Expected."Source Status") or
               (CurrentSource."No." <> Expected."Source No.") or
               (CurrentSource.Status = Rec.Status) or
               IsNullGuid(Expected."Root ID") or
               (CurrentSource."Subc. WIP Provenance Root" <> Expected."Root ID")
            then
                Error(RootErr);
            exit;
        end;
        if not Manager.IsAssessmentComplete() then
            exit;
        StatusTransfers.Reset();
        StatusTransfers.SetRange("Destination Status", Rec.Status);
        StatusTransfers.SetRange("Destination No.", Rec."No.");
        StatusTransfers.SetRange("Root ID", Rec."Subc. WIP Provenance Root");
        StatusTransfers.SetRange(Consumed, false);
        if not StatusTransfers.IsEmpty() then
            Error(RootErr);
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
                    Error(RootErr);
            Manager.AssertProductionHeaderIdentity(Rec, Original);
            if not IsNullGuid(Original."Subc. WIP Provenance Root") then
                if (Rec.Status <> Original.Status) or (Rec."No." <> Original."No.") then
                    Error(RootErr);
        end;
    end;

    [EventSubscriber(ObjectType::Table, Database::"Production Order", OnBeforeRenameEvent, '', false, false)]
    local procedure BeforeHeaderRename(var Rec: Record "Production Order"; var xRec: Record "Production Order"; RunTrigger: Boolean)
    begin
        if not Rec.IsTemporary() and not IsNullGuid(xRec."Subc. WIP Provenance Root") then
            Error(RootErr);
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
        if not Rec.IsTemporary() and Original.GetBySystemId(Rec.SystemId) then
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
        if not Rec.IsTemporary() and Original.GetBySystemId(Rec.SystemId) then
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

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Calculate Prod. Order", OnBeforeProductionCalculation, '', false, false)]
    local procedure BeforeCalculate(ProductionLine: Record "Prod. Order Line"; CalcRouting: Boolean; DeleteRelations: Boolean)
    begin
        Manager.AssertProductionCalculation(ProductionLine, CalcRouting, DeleteRelations);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Calculate Prod. Order", OnBeforeProductionRelationsDelete, '', false, false)]
    local procedure BeforeCalculateDelete(ProductionLine: Record "Prod. Order Line"; CalcRouting: Boolean)
    begin
        Manager.AssertProductionCalculation(ProductionLine, CalcRouting, true);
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

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Prod. Order Status Management", OnBeforeProductionStatusDestinationInsert, '', false, false)]
    local procedure CheckStatusDestination(FromProductionOrder: Record "Production Order"; ToProductionOrder: Record "Production Order")
    var
        CurrentSource: Record "Production Order";
        Expected: Record "Subc. WIP Status Transfer";
    begin
        if not Manager.IsAssessmentComplete() then
            exit;
        // This read-only producer boundary distinguishes a lost status relationship from a new copy,
        // even if another preparatory subscriber replaced every destination identity field.
        if not StatusTransfers.Get(ToProductionOrder.SystemId) then
            Error(RootErr);
        Expected := StatusTransfers;
        if Expected.Consumed or (Expected."Source ID" <> FromProductionOrder.SystemId) then
            Error(RootErr);
        // A failed producer validation must not leave the same buffer authorized after rollback.
        StatusTransfers.Consumed := true;
        StatusTransfers.Modify();
        if (Expected."Source Status" <> FromProductionOrder.Status) or
           (Expected."Source No." <> FromProductionOrder."No.") or
           (Expected."Destination Status" <> ToProductionOrder.Status) or
           (Expected."Destination No." <> ToProductionOrder."No.") or
           (Expected."Root ID" <> ToProductionOrder."Subc. WIP Provenance Root")
        then
            Error(RootErr);
        CurrentSource.GetBySystemId(Expected."Source ID");
        if (CurrentSource.Status <> Expected."Source Status") or
           (CurrentSource."No." <> Expected."Source No.") or
           (CurrentSource."Subc. WIP Provenance Root" <> Expected."Root ID")
        then
            Error(RootErr);
        Manager.AssertProductionHeaderIdentity(ToProductionOrder, CurrentSource);
        StatusTransfers.Get(Expected."Destination ID");
        StatusTransfers.Consumed := false;
        StatusTransfers.Modify();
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

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Prod. Order Status Management", OnCheckPlannedFlushOutput, '', false, false)]
    local procedure CheckPlannedOutput(ProductionOrder: Record "Production Order"; ProductionLine: Record "Prod. Order Line"; RoutingLine: Record "Prod. Order Routing Line"; JournalLine: Record "Item Journal Line")
    begin
        Manager.AssertPlannedProductionOutput(ProductionOrder, ProductionLine, RoutingLine, JournalLine);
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
        StatusTransfers: Record "Subc. WIP Status Transfer";
        InitializingHeader: Record "Production Order";
        Manager: Codeunit "Subc. WIP Provenance Mgt.";
        RootErr: Label 'The production WIP provenance root is missing or cannot be changed or adopted.';
}
