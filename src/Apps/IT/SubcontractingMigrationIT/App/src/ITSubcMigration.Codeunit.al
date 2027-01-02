#if not CLEAN28
namespace Microsoft.Manufacturing.Subcontracting.Migration;

using Microsoft.Inventory.Item;
using Microsoft.Inventory.Journal;
using Microsoft.Inventory.Ledger;
using Microsoft.Inventory.Location;
using Microsoft.Inventory.Planning;
using Microsoft.Inventory.Requisition;
using Microsoft.Inventory.Tracking;
using Microsoft.Inventory.Transfer;
using Microsoft.Manufacturing.Capacity;
using Microsoft.Manufacturing.Document;
using Microsoft.Manufacturing.Family;
using Microsoft.Manufacturing.ProductionBOM;
using Microsoft.Manufacturing.Routing;
using Microsoft.Manufacturing.Setup;
using Microsoft.Manufacturing.Subcontracting;
using Microsoft.Manufacturing.WorkCenter;
using Microsoft.Purchases.Archive;
using Microsoft.Purchases.Document;
using Microsoft.Purchases.Vendor;
using System.Text;
using System.Utilities;

codeunit 149951 "IT Subc. Migration"
{
    Access = Internal;
    Permissions = tabledata "Item Ledger Entry" = rm,
                  tabledata "Capacity Ledger Entry" = rm,
                  tabledata "Transfer Shipment Line" = rm,
                  tabledata "Transfer Receipt Line" = rm,
                  tabledata "Transfer Shipment Header" = rm,
                  tabledata "Transfer Receipt Header" = rm,
                  tabledata "Purchase Line Archive" = rm,
                  tabledata "Purchase Header Archive" = rm,
                  tabledata "Item Journal Line" = rm,
                  tabledata "Requisition Line" = rm,
                  tabledata "Planning Routing Line" = rm,
                  tabledata "Planning Component" = rm,
                  tabledata "Value Entry" = r,
                  tabledata "Reservation Entry" = r,
                  tabledata "Subcontractor WIP Ledger Entry" = r;

    ObsoleteState = Pending;
    ObsoleteReason = 'The legacy subcontracting feature is being deprecated.';
    ObsoleteTag = '28.0';

    internal procedure RunMigration()
    var
        MigrationWorker: Codeunit "IT Subc. Migration";
    begin
        // A failed attempt cannot leave reusable capture state on the caller's codeunit instance.
        MigrationWorker.ExecuteMigration(UIAllowed);
    end;

    [CommitBehavior(CommitBehavior::Error)]
    internal procedure ExecuteMigration(ShowProgress: Boolean)
    var
        WIPCapture: Codeunit "IT Subc. WIP Capture";
    begin
        UIAllowed := ShowProgress;
        PrepareMigration();
        if UIAllowed then begin
            MigrationProgressDialog.Open(MigrationProgressLbl);
            StartProgressPhase(WIPCapturePhaseLbl, WIPCaptureEntityLbl, 1);
        end;
        WIPCapture.CaptureOriginals();
        WIPCapture.PlanTask2Mappings();
        WIPCapture.PlanTransientMappings();
        if UIAllowed then
            UpdateProgressPhase();
        WIPCapture.BeginPersistence();
        MigrateVendors();
        MigrateSubcontractorPrices();
        MigratePurchaseHeaders();
        MigratePurchaseLines();
        MigratePurchaseHeaderArchives();
        MigratePurchaseLineArchives();
        MigrateTransferLines();
        MigrateTransferHeaders();
        MigrateTransferShipmentLines();
        MigrateTransferReceiptLines();
        MigrateTransferShipmentHeaders();
        MigrateTransferReceiptHeaders();
        MigrateProductionBOMLines();
        MigrateProdOrderComponents();
        MigrateProdOrderComponentSupplyMethods();
        MigrateProdOrderRoutingLines();
        MigrateRoutingLines();
        MigrateItemLedgerEntries();
        MigrateCapacityLedgerEntries();
        MigrateItemJournalLines();
        MigrateRequisitionLines();
        MigratePlanningRoutingLines();
        MigratePlanningComponents();
        if UIAllowed then
            StartProgressPhase(WIPPersistencePhaseLbl, WIPCaptureEntityLbl, 1);
        WIPCapture.Persist();
        if UIAllowed then
            UpdateProgressPhase();
        if UIAllowed then
            StartProgressPhase(VerifyingPhaseLbl, VerifyingProgressEntityLbl, 1);
        VerifyCapturedExpectations();
        VerifyMigration();
        WIPCapture.Complete();
        if UIAllowed then begin
            UpdateProgressPhase();
            StartProgressPhase(FinalizingPhaseLbl, FinalizingProgressEntityLbl, 1);
            UpdateProgressPhase();
        end;
        ClearMigrationExpectations();
        if UIAllowed then
            MigrationProgressDialog.Close();
    end;

    internal procedure StartDisableLegacySubcontracting(ShowDialog: Boolean)
#if not CLEAN28
    var
#pragma warning disable AL0432
        LegacySubcFeatureHandler: Codeunit "Legacy Subc. Feature Handler";
#pragma warning restore AL0432
#endif
    begin
#if not CLEAN28
        LegacySubcFeatureHandler.AssertCanDisableLegacySubcontracting();
#endif
        // The assertion's read-only event runs again under authoritative locks after confirmation.
        UIAllowed := ShowDialog and GuiAllowed();
        if UIAllowed then
            ConfirmDisableLegacySubcontracting();
        RunMigration();
    end;

    internal procedure TryResolveExpectedProdOrderComponent(ProdOrderComponent: Record "Prod. Order Component"; var ExpectedSupplyMethod: Enum "Component Supply Method"; var ExpectedOriginalLocation: Code[10]; var ExpectedOriginalBin: Code[20]): Boolean
    begin
        Clear(ExpectedSupplyMethod);
        Clear(ExpectedOriginalLocation);
        Clear(ExpectedOriginalBin);
        Clear(WorkCenterSupplyMethods);
        Clear(InventoryItems);
        if ProdOrderComponent."Routing Link Code" = '' then
            exit(false);
        if not TryGetProdOrderComponentSupplyMethod(ProdOrderComponent, ExpectedSupplyMethod) then begin
            Clear(ExpectedSupplyMethod);
            exit(false);
        end;
        ExpectedOriginalLocation := ProdOrderComponent."Original Location";
        // There is no legacy bin mapping. Retain the original destination only at the same location.
        if ProdOrderComponent."Subc. Original Location Code" = ExpectedOriginalLocation then
            ExpectedOriginalBin := ProdOrderComponent."Subc. Orig. Bin Code"
        else
            if ProdOrderComponent."Subc. Orig. Bin Code" <> '' then begin
                Clear(ExpectedSupplyMethod);
                Clear(ExpectedOriginalLocation);
                exit(false);
            end;
        exit(true);
    end;

    local procedure TryGetPlanningComponentSupplyMethod(PlanningComponent: Record "Planning Component"; var ComponentSupplyMethod: Enum "Component Supply Method"): Boolean
    var
        ProdOrderComponent: Record "Prod. Order Component";
        PlanningRoutingLine: Record "Planning Routing Line";
        ExpectedOriginalLocation: Code[10];
        ExpectedOriginalBin: Code[20];
        CandidateSupplyMethod: Enum "Component Supply Method";
        HasResolvedOperation: Boolean;
    begin
        Clear(ComponentSupplyMethod);
        if PlanningComponent."Routing Link Code" = '' then
            exit(false);
        if PlanningComponent."Ref. Order Type" = PlanningComponent."Ref. Order Type"::"Prod. Order" then
            if ProdOrderComponent.Get(
                PlanningComponent."Ref. Order Status", PlanningComponent."Ref. Order No.",
                PlanningComponent."Ref. Order Line No.", PlanningComponent."Line No.")
            then
                exit(TryResolveExpectedProdOrderComponent(
                    ProdOrderComponent, ComponentSupplyMethod, ExpectedOriginalLocation, ExpectedOriginalBin));

        Clear(WorkCenterSupplyMethods);
        Clear(InventoryItems);
        PlanningRoutingLine.SetRange("Worksheet Template Name", PlanningComponent."Worksheet Template Name");
        PlanningRoutingLine.SetRange("Worksheet Batch Name", PlanningComponent."Worksheet Batch Name");
        PlanningRoutingLine.SetRange("Worksheet Line No.", PlanningComponent."Worksheet Line No.");
        PlanningRoutingLine.SetRange("Routing Link Code", PlanningComponent."Routing Link Code");
        if not PlanningRoutingLine.FindSet() then
            exit(false);
        repeat
            if PlanningRoutingLine.Type <> PlanningRoutingLine.Type::"Work Center" then
                exit(false);
            if not TryGetWorkCenterSupplyMethod(PlanningRoutingLine."No.", PlanningComponent."Item No.", CandidateSupplyMethod) then
                exit(false);
            if not MergeSupplyMethod(ComponentSupplyMethod, CandidateSupplyMethod, HasResolvedOperation) then
                exit(false);
        until PlanningRoutingLine.Next() = 0;
        exit(HasResolvedOperation);
    end;

    internal procedure CheckLegacyTransactionalData()
    var
        PlanningComponent: Record "Planning Component";
        WIPCapture: Codeunit "IT Subc. WIP Capture";
        ComponentSupplyMethod: Enum "Component Supply Method";
    begin
        WIPCapture.CheckClassification();
        CheckActiveTransferMetadata();
        CheckTransientLines();
        if PlanningComponent.FindSet() then
            repeat
                if PlanningComponentRequiresLegacySemantics(PlanningComponent) then
                    if not TryResolvePlanningComponent(PlanningComponent, ComponentSupplyMethod) then
                        Error(UnresolvedPlanningComponentErr,
                            PlanningComponent."Worksheet Template Name", PlanningComponent."Worksheet Batch Name",
                            PlanningComponent."Worksheet Line No.", PlanningComponent."Line No.",
                            PlanningComponent."Ref. Order No.", PlanningComponent."Ref. Order Line No.");
            until PlanningComponent.Next() = 0;
    end;

    local procedure CheckTransientLines()
    var
        Journal: Record "Item Journal Line";
        Requisition: Record "Requisition Line";
        Expected: Record "Requisition Line";
    begin
        if Journal.FindSet() then
            repeat
                AssertNonWIPJournal(Journal);
            until Journal.Next() = 0;
        if Requisition.FindSet() then
            repeat
                PlanRequisitionLine(Requisition, Expected);
            until Requisition.Next() = 0;
    end;

    local procedure AssertNonWIPJournal(Journal: Record "Item Journal Line")
    begin
        if Journal."WIP Item" or (Journal."WIP Quantity" <> 0) then
            Error(LegacyWIPJournalErr, Journal."Journal Template Name", Journal."Journal Batch Name", Journal."Line No.");
    end;

    // Shared only with the internal WIP capture planner; both callers run before persistence.
    internal procedure PlanItemJournalLine(Original: Record "Item Journal Line"; var Expected: Record "Item Journal Line"; var MapOperation: Boolean): Boolean
    var
        Routing: Record "Prod. Order Routing Line";
        ProductionLine: Record "Prod. Order Line";
        MatchingOperations: Integer;
    begin
        Expected := Original;
        MapOperation := false;
        AssertNonWIPJournal(Original);
        if (Original."Subcontr. Purch. Order No." = '') and (Original."Subcontr. Purch. Order Line" = 0) and
           (Original."Prod. Order No." = '') and (Original."Prod. Order Line No." = 0)
        then
            exit(false);
        Expected."Subc. Purch. Order No." := Original."Subcontr. Purch. Order No.";
        Expected."Subc. Purch. Order Line No." := Original."Subcontr. Purch. Order Line";
        Expected."Subc. Prod. Order No." := Original."Prod. Order No.";
        Expected."Subc. Prod. Order Line No." := Original."Prod. Order Line No.";
        if (Original."Prod. Order No." <> '') and (Original."Prod. Order Line No." <> 0) and
           (Original."Operation No." <> '') and (Original."Order Type" = Original."Order Type"::Production) and
           (Original."Order No." = Original."Prod. Order No.") and
           (Original."Order Line No." = Original."Prod. Order Line No.")
        then begin
            Routing.SetRange("Prod. Order No.", Original."Prod. Order No.");
            Routing.SetRange("Routing Reference No.", Original."Routing Reference No.");
            Routing.SetRange("Routing No.", Original."Routing No.");
            Routing.SetRange("Operation No.", Original."Operation No.");
            if Routing.FindSet() then
                repeat
                    if ProductionLine.Get(Routing.Status, Routing."Prod. Order No.", Original."Prod. Order Line No.") then
                        if (ProductionLine."Routing No." = Routing."Routing No.") and
                           (ProductionLine."Routing Reference No." = Routing."Routing Reference No.") and
                           (Routing.Type = Routing.Type::"Work Center") and
                           (Original."Work Center No." = Routing."No.")
                        then
                            if IsLegacyWorkCenter(Routing."No.") then
                                MatchingOperations += 1;
                until Routing.Next() = 0;
            MapOperation := (Routing.Count() = 1) and (MatchingOperations = 1);
            if MapOperation then
                Expected."Subc. Operation No." := Original."Operation No.";
        end;
        exit(true);
    end;

    internal procedure PlanRequisitionLine(Original: Record "Requisition Line"; var Expected: Record "Requisition Line"): Boolean
    var
        PlanningRouting: Record "Planning Routing Line";
        ProductionRouting: Record "Prod. Order Routing Line";
        ProductionLine: Record "Prod. Order Line";
        Owned: Boolean;
    begin
        Expected := Original;
        Owned := HasLegacyRequisitionFacts(Original);
        PlanningRouting.SetRange("Worksheet Template Name", Original."Worksheet Template Name");
        PlanningRouting.SetRange("Worksheet Batch Name", Original."Journal Batch Name");
        PlanningRouting.SetRange("Worksheet Line No.", Original."Line No.");
        if Original."Operation No." <> '' then
            PlanningRouting.SetRange("Operation No.", Original."Operation No.");
        if PlanningRouting.FindSet() then
            repeat
                Owned := Owned or IsLegacyPlanningRouting(PlanningRouting);
            until PlanningRouting.Next() = 0;
        if (Original."Prod. Order No." <> '') and (Original."Operation No." <> '') then
            if ProductionRouting.Get("Production Order Status"::Released, Original."Prod. Order No.",
                Original."Routing Reference No.", Original."Routing No.", Original."Operation No.")
            then
                if ProductionLine.Get(ProductionRouting.Status, Original."Prod. Order No.", Original."Prod. Order Line No.") then
                    if (ProductionLine."Routing Reference No." = ProductionRouting."Routing Reference No.") and
                       (ProductionLine."Routing No." = ProductionRouting."Routing No.") and
                       (ProductionRouting.Type = ProductionRouting.Type::"Work Center") and
                       (ProductionRouting."No." = Original."Work Center No.") and
                       IsLegacyWorkCenter(ProductionRouting."No.") and ProductionRouting."WIP Item"
                    then begin
                        Owned := true;
                        if Original."WIP Item" <> ProductionRouting."WIP Item" then
                            Error(UnresolvedRequisitionErr, Original."Worksheet Template Name", Original."Journal Batch Name", Original."Line No.");
                    end;
        if Original."WIP Item" then begin
            // Native subcontracting carry-out reads this exact Released operation, not a worksheet flag.
            if not ProductionRouting.Get("Production Order Status"::Released, Original."Prod. Order No.",
                Original."Routing Reference No.", Original."Routing No.", Original."Operation No.")
            then
                Error(UnresolvedRequisitionErr, Original."Worksheet Template Name", Original."Journal Batch Name", Original."Line No.");
            if not ProductionLine.Get(ProductionRouting.Status, Original."Prod. Order No.", Original."Prod. Order Line No.") then
                Error(UnresolvedRequisitionErr, Original."Worksheet Template Name", Original."Journal Batch Name", Original."Line No.");
            if (ProductionLine."Routing Reference No." <> ProductionRouting."Routing Reference No.") or
               (ProductionLine."Routing No." <> ProductionRouting."Routing No.") or
               (ProductionRouting.Type <> ProductionRouting.Type::"Work Center") or
               (ProductionRouting."No." <> Original."Work Center No.") or
               not IsLegacyWorkCenter(ProductionRouting."No.") or not ProductionRouting."WIP Item"
            then
                Error(UnresolvedRequisitionErr, Original."Worksheet Template Name", Original."Journal Batch Name", Original."Line No.");
        end;
        if not Owned then
            exit(false);
        Expected."Subc. Standard Task Code" := Original."Standard Task Code";
        Expected."Base UM Qty/PL UM Qty" := Original."Base UM Qty/Pricelist UM Qty";
        Expected."PL UM Qty/Base UM Qty" := Original."Pricelist UM Qty/Base UM Qty";
        Expected."Subc. UoM for Pricelist" := Original."UoM for Pricelist";
        Expected."Subc. Pricelist Cost" := Original."Pricelist Cost";
        exit(true);
    end;

    local procedure IsLegacyPlanningRouting(Original: Record "Planning Routing Line"): Boolean
    var
        Requisition: Record "Requisition Line";
    begin
        if Original."WIP Item" then
            exit(true);
        if Original.Type <> Original.Type::"Work Center" then
            exit(false);
        if not Requisition.Get(Original."Worksheet Template Name", Original."Worksheet Batch Name", Original."Worksheet Line No.") then
            exit(false);
        exit((Requisition."Operation No." <> '') and (Requisition."Operation No." = Original."Operation No.") and
            (Requisition."Work Center No." = Original."No.") and HasLegacyRequisitionFacts(Requisition));
    end;

    local procedure HasLegacyRequisitionFacts(Original: Record "Requisition Line"): Boolean
    begin
        exit(Original."WIP Item" or (Original."Standard Task Code" <> '') or
            ((Original."Base UM Qty/Pricelist UM Qty" <> 0) and (Original."Base UM Qty/Pricelist UM Qty" <> 1)) or
            ((Original."Pricelist UM Qty/Base UM Qty" <> 0) and (Original."Pricelist UM Qty/Base UM Qty" <> 1)) or
            (Original."UoM for Pricelist" <> '') or (Original."Pricelist Cost" <> 0));
    end;

    local procedure HasPlanningMappingAuthority(Original: Record "Planning Component"): Boolean
    var
        ProductionComponent: Record "Prod. Order Component";
        ProductionLine: Record "Prod. Order Line";
        ProductionRouting: Record "Prod. Order Routing Line";
        PlanningRouting: Record "Planning Routing Line";
    begin
        if Original."Ref. Order Type" = Original."Ref. Order Type"::"Prod. Order" then
            if ProductionComponent.Get(Original."Ref. Order Status", Original."Ref. Order No.",
                Original."Ref. Order Line No.", Original."Line No.")
            then begin
                if ProductionComponent."Original Location" <> '' then
                    exit(true);
                if (ProductionComponent."Routing Link Code" <> '') and
                   ProductionLine.Get(ProductionComponent.Status, ProductionComponent."Prod. Order No.", ProductionComponent."Prod. Order Line No.")
                then begin
                    ProductionRouting.SetRange(Status, ProductionComponent.Status);
                    ProductionRouting.SetRange("Prod. Order No.", ProductionComponent."Prod. Order No.");
                    ProductionRouting.SetRange("Routing Reference No.", ProductionLine."Routing Reference No.");
                    ProductionRouting.SetRange("Routing No.", ProductionLine."Routing No.");
                    ProductionRouting.SetRange("Routing Link Code", ProductionComponent."Routing Link Code");
                    ProductionRouting.SetRange("WIP Item", true);
                    if not ProductionRouting.IsEmpty() then
                        exit(true);
                end;
            end;
        if Original."Routing Link Code" = '' then
            exit(false);
        PlanningRouting.SetRange("Worksheet Template Name", Original."Worksheet Template Name");
        PlanningRouting.SetRange("Worksheet Batch Name", Original."Worksheet Batch Name");
        PlanningRouting.SetRange("Worksheet Line No.", Original."Worksheet Line No.");
        PlanningRouting.SetRange("Routing Link Code", Original."Routing Link Code");
        if PlanningRouting.FindSet() then
            repeat
                if IsLegacyPlanningRouting(PlanningRouting) then
                    exit(true);
            until PlanningRouting.Next() = 0;
        exit(false);
    end;

    internal procedure PlanPlanningRoutingLine(Original: Record "Planning Routing Line"; var Expected: Record "Planning Routing Line"): Boolean
    begin
        Expected := Original;
        if not IsLegacyPlanningRouting(Original) then
            exit(false);
        Expected."Transfer WIP Item" := Original."WIP Item";
        exit(true);
    end;

    local procedure TryResolvePlanningComponent(PlanningComponent: Record "Planning Component"; var Method: Enum "Component Supply Method"): Boolean
    var
        Expected: Record "Planning Component";
    begin
        exit(TryPlanPlanningComponent(PlanningComponent, Expected, Method));
    end;

    local procedure TryPlanPlanningComponent(Original: Record "Planning Component"; var Expected: Record "Planning Component"; var Method: Enum "Component Supply Method"): Boolean
    var
        ProductionComponent: Record "Prod. Order Component";
        Location: Code[10];
        Bin: Code[20];
    begin
        Expected := Original;
        Clear(Method);
        if not TryGetPlanningComponentSupplyMethod(Original, Method) then
            exit(false);
        // Native-only restoration fields do not need proof from legacy location snapshots.
        if not HasPlanningMappingAuthority(Original) then
            exit(true);
        Expected."Component Supply Method" := Method;
        if Original."Ref. Order Type" = Original."Ref. Order Type"::"Prod. Order" then
            if ProductionComponent.Get(Original."Ref. Order Status", Original."Ref. Order No.",
                Original."Ref. Order Line No.", Original."Line No.")
            then begin
                if not TryResolveExpectedProdOrderComponent(ProductionComponent, Method, Location, Bin) then
                    exit(false);
                if (Original."Item No." <> ProductionComponent."Item No.") or
                   (Original."Variant Code" <> ProductionComponent."Variant Code") or
                   (Original."Routing Link Code" <> ProductionComponent."Routing Link Code")
                then
                    exit(false);
                if Original."Orig. Bin Code" <> '' then begin
                    if Original."Orig. Location Code" <> Location then
                        exit(false);
                    Bin := Original."Orig. Bin Code";
                end;
                Expected."Orig. Location Code" := Location;
                Expected."Orig. Bin Code" := Bin;
                exit(true);
            end;
        // Old worksheet procurement could replace Location Code without retaining its original value.
        // New-only restoration fields cannot supply the missing legacy proof.
        if Method = Method::"Consignment at Vendor" then
            exit(false);
        exit(true);
    end;

    [CommitBehavior(CommitBehavior::Error)]
    internal procedure MigrateItemJournalLines()
    var
        Journal: Record "Item Journal Line";
        OwnCapture: Boolean;
        Changed: Boolean;
    begin
        OwnCapture := BeginScopedCapture();
        TempExpectedJournal.Reset();
        StartTransientPhase(Database::"Item Journal Line", Journal.TableCaption(), TempExpectedJournal.Count());
        if TempExpectedJournal.FindSet() then
            repeat
                Changed := false;
                Journal.Get(TempExpectedJournal."Journal Template Name", TempExpectedJournal."Journal Batch Name", TempExpectedJournal."Line No.");
                if IsMapped(Journal, Journal.FieldNo("Subc. Purch. Order No.")) then begin
                    Changed := (Journal."Subc. Purch. Order No." <> TempExpectedJournal."Subc. Purch. Order No.") or
                        (Journal."Subc. Purch. Order Line No." <> TempExpectedJournal."Subc. Purch. Order Line No.") or
                        (Journal."Subc. Prod. Order No." <> TempExpectedJournal."Subc. Prod. Order No.") or
                        (Journal."Subc. Prod. Order Line No." <> TempExpectedJournal."Subc. Prod. Order Line No.");
                    Journal."Subc. Purch. Order No." := TempExpectedJournal."Subc. Purch. Order No.";
                    Journal."Subc. Purch. Order Line No." := TempExpectedJournal."Subc. Purch. Order Line No.";
                    Journal."Subc. Prod. Order No." := TempExpectedJournal."Subc. Prod. Order No.";
                    Journal."Subc. Prod. Order Line No." := TempExpectedJournal."Subc. Prod. Order Line No.";
                    if IsMapped(Journal, Journal.FieldNo("Subc. Operation No.")) then begin
                        Changed := Changed or (Journal."Subc. Operation No." <> TempExpectedJournal."Subc. Operation No.");
                        Journal."Subc. Operation No." := TempExpectedJournal."Subc. Operation No.";
                    end;
                    if Changed then
                        Journal.Modify(false);
                end;
                RecordTransientRow(Database::"Item Journal Line", IsMapped(Journal, Journal.FieldNo("Subc. Purch. Order No.")), Changed);
            until TempExpectedJournal.Next() = 0;
        FinishTransientPhase(Database::"Item Journal Line");
        EndScopedCapture(OwnCapture, TempExpectedJournal, 0);
    end;

    [CommitBehavior(CommitBehavior::Error)]
    internal procedure MigrateRequisitionLines()
    var
        Requisition: Record "Requisition Line";
        OwnCapture: Boolean;
        Changed: Boolean;
    begin
        OwnCapture := BeginScopedCapture();
        TempExpectedRequisition.Reset();
        StartTransientPhase(Database::"Requisition Line", Requisition.TableCaption(), TempExpectedRequisition.Count());
        if TempExpectedRequisition.FindSet() then
            repeat
                Changed := false;
                Requisition.Get(TempExpectedRequisition."Worksheet Template Name", TempExpectedRequisition."Journal Batch Name", TempExpectedRequisition."Line No.");
                if IsMapped(Requisition, Requisition.FieldNo("Subc. Standard Task Code")) then
                    if (Requisition."Subc. Standard Task Code" <> TempExpectedRequisition."Subc. Standard Task Code") or
                       (Requisition."Base UM Qty/PL UM Qty" <> TempExpectedRequisition."Base UM Qty/PL UM Qty") or
                       (Requisition."PL UM Qty/Base UM Qty" <> TempExpectedRequisition."PL UM Qty/Base UM Qty") or
                       (Requisition."Subc. UoM for Pricelist" <> TempExpectedRequisition."Subc. UoM for Pricelist") or
                       (Requisition."Subc. Pricelist Cost" <> TempExpectedRequisition."Subc. Pricelist Cost")
                    then begin
                        Requisition."Subc. Standard Task Code" := TempExpectedRequisition."Subc. Standard Task Code";
                        Requisition."Base UM Qty/PL UM Qty" := TempExpectedRequisition."Base UM Qty/PL UM Qty";
                        Requisition."PL UM Qty/Base UM Qty" := TempExpectedRequisition."PL UM Qty/Base UM Qty";
                        Requisition."Subc. UoM for Pricelist" := TempExpectedRequisition."Subc. UoM for Pricelist";
                        Requisition."Subc. Pricelist Cost" := TempExpectedRequisition."Subc. Pricelist Cost";
                        Requisition.Modify(false);
                        Changed := true;
                    end;
                RecordTransientRow(Database::"Requisition Line", IsMapped(Requisition, Requisition.FieldNo("Subc. Standard Task Code")), Changed);
            until TempExpectedRequisition.Next() = 0;
        FinishTransientPhase(Database::"Requisition Line");
        EndScopedCapture(OwnCapture, TempExpectedRequisition, 0);
    end;

    [CommitBehavior(CommitBehavior::Error)]
    internal procedure MigratePlanningRoutingLines()
    var
        PlanningRouting: Record "Planning Routing Line";
        OwnCapture: Boolean;
        Changed: Boolean;
    begin
        OwnCapture := BeginScopedCapture();
        TempExpectedPlanningRouting.Reset();
        StartTransientPhase(Database::"Planning Routing Line", PlanningRouting.TableCaption(), TempExpectedPlanningRouting.Count());
        if TempExpectedPlanningRouting.FindSet() then
            repeat
                Changed := false;
                PlanningRouting.Get(TempExpectedPlanningRouting."Worksheet Template Name", TempExpectedPlanningRouting."Worksheet Batch Name",
                    TempExpectedPlanningRouting."Worksheet Line No.", TempExpectedPlanningRouting."Operation No.");
                if IsMapped(PlanningRouting, PlanningRouting.FieldNo("Transfer WIP Item")) then
                    if PlanningRouting."Transfer WIP Item" <> TempExpectedPlanningRouting."Transfer WIP Item" then begin
                        PlanningRouting."Transfer WIP Item" := TempExpectedPlanningRouting."Transfer WIP Item";
                        PlanningRouting.Modify(false);
                        Changed := true;
                    end;
                RecordTransientRow(Database::"Planning Routing Line", IsMapped(PlanningRouting, PlanningRouting.FieldNo("Transfer WIP Item")), Changed);
            until TempExpectedPlanningRouting.Next() = 0;
        FinishTransientPhase(Database::"Planning Routing Line");
        EndScopedCapture(OwnCapture, TempExpectedPlanningRouting, 0);
    end;

    [CommitBehavior(CommitBehavior::Error)]
    internal procedure MigratePlanningComponents()
    var
        Planning: Record "Planning Component";
        OwnCapture: Boolean;
        Changed: Boolean;
    begin
        OwnCapture := BeginScopedCapture();
        TempExpectedPlanning.Reset();
        StartTransientPhase(Database::"Planning Component", Planning.TableCaption(), TempExpectedPlanning.Count());
        if TempExpectedPlanning.FindSet() then
            repeat
                Changed := false;
                Planning.Get(TempExpectedPlanning."Worksheet Template Name", TempExpectedPlanning."Worksheet Batch Name",
                    TempExpectedPlanning."Worksheet Line No.", TempExpectedPlanning."Line No.");
                if IsMapped(Planning, Planning.FieldNo("Component Supply Method")) then begin
                    Changed := Planning."Component Supply Method" <> TempExpectedPlanning."Component Supply Method";
                    Planning."Component Supply Method" := TempExpectedPlanning."Component Supply Method";
                    if IsMapped(Planning, Planning.FieldNo("Orig. Location Code")) then begin
                        Changed := Changed or (Planning."Orig. Location Code" <> TempExpectedPlanning."Orig. Location Code");
                        Planning."Orig. Location Code" := TempExpectedPlanning."Orig. Location Code";
                    end;
                    if IsMapped(Planning, Planning.FieldNo("Orig. Bin Code")) then begin
                        Changed := Changed or (Planning."Orig. Bin Code" <> TempExpectedPlanning."Orig. Bin Code");
                        Planning."Orig. Bin Code" := TempExpectedPlanning."Orig. Bin Code";
                    end;
                    if Changed then
                        Planning.Modify(false);
                end;
                RecordTransientRow(Database::"Planning Component", IsMapped(Planning, Planning.FieldNo("Component Supply Method")), Changed);
            until TempExpectedPlanning.Next() = 0;
        FinishTransientPhase(Database::"Planning Component");
        EndScopedCapture(OwnCapture, TempExpectedPlanning, 0);
    end;

    local procedure StartTransientPhase(TableID: Integer; EntityCaption: Text; TotalRecords: Integer)
    var
        KeyPrefix: Text;
    begin
        KeyPrefix := Format(TableID, 0, 9);
        TransientCounts.Set(KeyPrefix + '|processed', 0);
        TransientCounts.Set(KeyPrefix + '|mapped', 0);
        TransientCounts.Set(KeyPrefix + '|changed', 0);
        if UIAllowed then
            StartProgressPhase(StrSubstNo(TransientPhaseLbl, EntityCaption), EntityCaption, TotalRecords);
    end;

    local procedure RecordTransientRow(TableID: Integer; Mapped: Boolean; Changed: Boolean)
    var
        KeyPrefix: Text;
        Count: Integer;
    begin
        KeyPrefix := Format(TableID, 0, 9);
        TransientCounts.Get(KeyPrefix + '|processed', Count);
        TransientCounts.Set(KeyPrefix + '|processed', Count + 1);
        if Mapped then begin
            TransientCounts.Get(KeyPrefix + '|mapped', Count);
            TransientCounts.Set(KeyPrefix + '|mapped', Count + 1);
        end;
        if Changed then begin
            TransientCounts.Get(KeyPrefix + '|changed', Count);
            TransientCounts.Set(KeyPrefix + '|changed', Count + 1);
        end;
        if UIAllowed then
            UpdateProgressPhase();
    end;

    local procedure FinishTransientPhase(TableID: Integer)
    var
        KeyPrefix: Text;
        Processed: Integer;
        Mapped: Integer;
        Changed: Integer;
    begin
        KeyPrefix := Format(TableID, 0, 9);
        TransientCounts.Get(KeyPrefix + '|processed', Processed);
        TransientCounts.Get(KeyPrefix + '|mapped', Mapped);
        TransientCounts.Get(KeyPrefix + '|changed', Changed);
        if UIAllowed then
            MigrationProgressDialog.Update(2, StrSubstNo(TransientSummaryLbl, Processed, Mapped, Processed - Changed));
    end;

    local procedure PlanningComponentRequiresLegacySemantics(PlanningComponent: Record "Planning Component"): Boolean
    var
        ProdOrderComponent: Record "Prod. Order Component";
        ProdOrderLine: Record "Prod. Order Line";
        ProdOrderRoutingLine: Record "Prod. Order Routing Line";
        PlanningRoutingLine: Record "Planning Routing Line";
    begin
        if HasPlanningMappingAuthority(PlanningComponent) then
            exit(true);
        // A routing link identifies candidates, not ownership: internal operations are ordinary manufacturing.
        if PlanningComponent."Ref. Order Type" = PlanningComponent."Ref. Order Type"::"Prod. Order" then
            if ProdOrderComponent.Get(
                PlanningComponent."Ref. Order Status", PlanningComponent."Ref. Order No.",
                PlanningComponent."Ref. Order Line No.", PlanningComponent."Line No.")
            then begin
                if ProdOrderComponent."Original Location" <> '' then
                    exit(true);
                if ProdOrderComponent."Routing Link Code" <> '' then
                    if ProdOrderLine.Get(
                        ProdOrderComponent.Status, ProdOrderComponent."Prod. Order No.", ProdOrderComponent."Prod. Order Line No.")
                    then begin
                        ProdOrderRoutingLine.SetRange(Status, ProdOrderComponent.Status);
                        ProdOrderRoutingLine.SetRange("Prod. Order No.", ProdOrderComponent."Prod. Order No.");
                        ProdOrderRoutingLine.SetRange("Routing Reference No.", ProdOrderLine."Routing Reference No.");
                        ProdOrderRoutingLine.SetRange("Routing No.", ProdOrderLine."Routing No.");
                        ProdOrderRoutingLine.SetRange("Routing Link Code", ProdOrderComponent."Routing Link Code");
                        if ProdOrderRoutingLine.FindSet() then
                            repeat
                                if ProdOrderRoutingLine."WIP Item" then
                                    exit(true);
                                if ProdOrderRoutingLine.Type = ProdOrderRoutingLine.Type::"Work Center" then
                                    if IsLegacyWorkCenter(ProdOrderRoutingLine."No.") then
                                        exit(true);
                            until ProdOrderRoutingLine.Next() = 0;
                    end;
            end;

        if PlanningComponent."Routing Link Code" = '' then
            exit(false);
        PlanningRoutingLine.SetRange("Worksheet Template Name", PlanningComponent."Worksheet Template Name");
        PlanningRoutingLine.SetRange("Worksheet Batch Name", PlanningComponent."Worksheet Batch Name");
        PlanningRoutingLine.SetRange("Worksheet Line No.", PlanningComponent."Worksheet Line No.");
        PlanningRoutingLine.SetRange("Routing Link Code", PlanningComponent."Routing Link Code");
        if PlanningRoutingLine.FindSet() then
            repeat
                if PlanningRoutingLine."WIP Item" then
                    exit(true);
                if PlanningRoutingLine.Type = PlanningRoutingLine.Type::"Work Center" then
                    if IsLegacyWorkCenter(PlanningRoutingLine."No.") then
                        exit(true);
            until PlanningRoutingLine.Next() = 0;
        exit(false);
    end;

    local procedure IsLegacyWorkCenter(WorkCenterNo: Code[20]): Boolean
    var
        WorkCenter: Record "Work Center";
    begin
        if not WorkCenter.Get(WorkCenterNo) then
            exit(false);
        exit(WorkCenter."Subcontractor No." <> '');
    end;

    [CommitBehavior(CommitBehavior::Error)]
    internal procedure MigrateItemLedgerEntries()
    var
        ItemLedgerEntry: Record "Item Ledger Entry";
        OwnCapture: Boolean;
        DoModify: Boolean;
        TotalRecords: Integer;
    begin
        OwnCapture := BeginScopedCapture();
        TempOriginalItemLedger.Reset();
        TotalRecords := TempOriginalItemLedger.Count();
        PreMigrationCounts.Set(ItemLedgerProgressEntityLbl, TotalRecords);
        if UIAllowed then
            StartProgressPhase(ItemLedgerPhaseLbl, ItemLedgerProgressEntityLbl, TotalRecords);
        if TempOriginalItemLedger.FindSet() then
            repeat
                if IsLegacyItemLedgerEntry(TempOriginalItemLedger) then begin
                    ItemLedgerEntry.Get(TempOriginalItemLedger."Entry No.");
                    TempExpectedItemLedger.Get(TempOriginalItemLedger."Entry No.");
                    DoModify := false;
                    if IsMapped(ItemLedgerEntry, ItemLedgerEntry.FieldNo("Subc. Purch. Order No.")) and
                       (ItemLedgerEntry."Subc. Purch. Order No." <> TempExpectedItemLedger."Subc. Purch. Order No.")
                    then begin
                        ItemLedgerEntry."Subc. Purch. Order No." := TempExpectedItemLedger."Subc. Purch. Order No.";
                        DoModify := true;
                    end;
                    if IsMapped(ItemLedgerEntry, ItemLedgerEntry.FieldNo("Subc. Purch. Order Line No.")) and
                       (ItemLedgerEntry."Subc. Purch. Order Line No." <> TempExpectedItemLedger."Subc. Purch. Order Line No.")
                    then begin
                        ItemLedgerEntry."Subc. Purch. Order Line No." := TempExpectedItemLedger."Subc. Purch. Order Line No.";
                        DoModify := true;
                    end;
                    if IsMapped(ItemLedgerEntry, ItemLedgerEntry.FieldNo("Subc. Prod. Order No.")) and
                       (ItemLedgerEntry."Subc. Prod. Order No." <> TempExpectedItemLedger."Subc. Prod. Order No.")
                    then begin
                        ItemLedgerEntry."Subc. Prod. Order No." := TempExpectedItemLedger."Subc. Prod. Order No.";
                        DoModify := true;
                    end;
                    if IsMapped(ItemLedgerEntry, ItemLedgerEntry.FieldNo("Subc. Prod. Order Line No.")) and
                       (ItemLedgerEntry."Subc. Prod. Order Line No." <> TempExpectedItemLedger."Subc. Prod. Order Line No.")
                    then begin
                        ItemLedgerEntry."Subc. Prod. Order Line No." := TempExpectedItemLedger."Subc. Prod. Order Line No.";
                        DoModify := true;
                    end;
                    if DoModify then
                        ItemLedgerEntry.Modify(false);
                end;
                if UIAllowed then
                    UpdateProgressPhase();
            until TempOriginalItemLedger.Next() = 0;
        EndScopedCapture(OwnCapture, TempExpectedItemLedger, 0);
    end;

    [CommitBehavior(CommitBehavior::Error)]
    internal procedure MigrateCapacityLedgerEntries()
    var
        CapacityLedgerEntry: Record "Capacity Ledger Entry";
        OwnCapture: Boolean;
        DoModify: Boolean;
        TotalRecords: Integer;
    begin
        OwnCapture := BeginScopedCapture();
        TempOriginalCapacityLedger.Reset();
        TotalRecords := TempOriginalCapacityLedger.Count();
        PreMigrationCounts.Set(CapacityLedgerProgressEntityLbl, TotalRecords);
        if UIAllowed then
            StartProgressPhase(CapacityLedgerPhaseLbl, CapacityLedgerProgressEntityLbl, TotalRecords);
        if TempOriginalCapacityLedger.FindSet() then
            repeat
                if IsLegacyCapacityLedgerEntry(TempOriginalCapacityLedger) then begin
                    CapacityLedgerEntry.Get(TempOriginalCapacityLedger."Entry No.");
                    TempExpectedCapacityLedger.Get(TempOriginalCapacityLedger."Entry No.");
                    DoModify := false;
                    if IsMapped(CapacityLedgerEntry, CapacityLedgerEntry.FieldNo("Subc. Subcontractor No.")) and
                       (CapacityLedgerEntry."Subc. Subcontractor No." <> TempExpectedCapacityLedger."Subc. Subcontractor No.")
                    then begin
                        CapacityLedgerEntry."Subc. Subcontractor No." := TempExpectedCapacityLedger."Subc. Subcontractor No.";
                        DoModify := true;
                    end;
                    if IsMapped(CapacityLedgerEntry, CapacityLedgerEntry.FieldNo("Subc. Purch. Order No.")) and
                       (CapacityLedgerEntry."Subc. Purch. Order No." <> TempExpectedCapacityLedger."Subc. Purch. Order No.")
                    then begin
                        CapacityLedgerEntry."Subc. Purch. Order No." := TempExpectedCapacityLedger."Subc. Purch. Order No.";
                        DoModify := true;
                    end;
                    if IsMapped(CapacityLedgerEntry, CapacityLedgerEntry.FieldNo("Subc. Purch. Order Line No.")) and
                       (CapacityLedgerEntry."Subc. Purch. Order Line No." <> TempExpectedCapacityLedger."Subc. Purch. Order Line No.")
                    then begin
                        CapacityLedgerEntry."Subc. Purch. Order Line No." := TempExpectedCapacityLedger."Subc. Purch. Order Line No.";
                        DoModify := true;
                    end;
                    if DoModify then
                        CapacityLedgerEntry.Modify(false);
                end;
                if UIAllowed then
                    UpdateProgressPhase();
            until TempOriginalCapacityLedger.Next() = 0;
        EndScopedCapture(OwnCapture, TempExpectedCapacityLedger, 0);
    end;

    local procedure IsLegacyItemLedgerEntry(ItemLedgerEntry: Record "Item Ledger Entry"): Boolean
    begin
        exit((ItemLedgerEntry."Subcontr. Purch. Order No." <> '') or
             (ItemLedgerEntry."Subcontr. Purch. Order Line" <> 0) or
             (ItemLedgerEntry."Prod. Order No." <> '') or
             (ItemLedgerEntry."Prod. Order Line No." <> 0));
    end;

    local procedure IsLegacyCapacityLedgerEntry(CapacityLedgerEntry: Record "Capacity Ledger Entry"): Boolean
    begin
        exit((CapacityLedgerEntry."Subcontractor No." <> '') or
             (CapacityLedgerEntry."Subcontr. Purch. Order No." <> '') or
             (CapacityLedgerEntry."Subcontr. Purch. Order Line" <> 0));
    end;

    [CommitBehavior(CommitBehavior::Error)]
    internal procedure MigrateTransferLines()
    var
        TransferLine: Record "Transfer Line";
        DoModify: Boolean;
        TotalRecords: Integer;
        OwnCapture: Boolean;
    begin
        OwnCapture := BeginScopedCapture();
        SetTransferLineMigrationFilters(TransferLine);
        TotalRecords := TransferLine.Count();
        PreMigrationCounts.Set(TransferLineProgressEntityLbl, TotalRecords);
        if UIAllowed then
            StartProgressPhase(TransferLinesPhaseLbl, TransferLineProgressEntityLbl, TotalRecords);

        if not TransferLine.FindSet() then begin
            EndScopedCapture(OwnCapture, TempExpectedTransferLine, 0);
            exit;
        end;

        repeat
            TempExpectedTransferLine.Get(TransferLine."Document No.", TransferLine."Line No.");
            DoModify := false;

            if IsMapped(TransferLine, TransferLine.FieldNo("Subc. Purch. Order No.")) and
               (TransferLine."Subc. Purch. Order No." <> TempExpectedTransferLine."Subc. Purch. Order No.")
            then begin
                TransferLine."Subc. Purch. Order No." := TempExpectedTransferLine."Subc. Purch. Order No.";
                DoModify := true;
            end;

            if IsMapped(TransferLine, TransferLine.FieldNo("Subc. Purch. Order Line No.")) and
               (TransferLine."Subc. Purch. Order Line No." <> TempExpectedTransferLine."Subc. Purch. Order Line No.")
            then begin
                TransferLine."Subc. Purch. Order Line No." := TempExpectedTransferLine."Subc. Purch. Order Line No.";
                DoModify := true;
            end;

            if IsMapped(TransferLine, TransferLine.FieldNo("Subc. Prod. Order No.")) and
               (TransferLine."Subc. Prod. Order No." <> TempExpectedTransferLine."Subc. Prod. Order No.")
            then begin
                TransferLine."Subc. Prod. Order No." := TempExpectedTransferLine."Subc. Prod. Order No.";
                DoModify := true;
            end;

            if IsMapped(TransferLine, TransferLine.FieldNo("Subc. Prod. Order Line No.")) and
               (TransferLine."Subc. Prod. Order Line No." <> TempExpectedTransferLine."Subc. Prod. Order Line No.")
            then begin
                TransferLine."Subc. Prod. Order Line No." := TempExpectedTransferLine."Subc. Prod. Order Line No.";
                DoModify := true;
            end;

            if IsMapped(TransferLine, TransferLine.FieldNo("Subc. Prod. Ord. Comp Line No.")) and
               (TransferLine."Subc. Prod. Ord. Comp Line No." <> TempExpectedTransferLine."Subc. Prod. Ord. Comp Line No.")
            then begin
                TransferLine."Subc. Prod. Ord. Comp Line No." := TempExpectedTransferLine."Subc. Prod. Ord. Comp Line No.";
                DoModify := true;
            end;

            if IsMapped(TransferLine, TransferLine.FieldNo("Subc. Routing No.")) and
               (TransferLine."Subc. Routing No." <> TempExpectedTransferLine."Subc. Routing No.")
            then begin
                TransferLine."Subc. Routing No." := TempExpectedTransferLine."Subc. Routing No.";
                DoModify := true;
            end;

            if IsMapped(TransferLine, TransferLine.FieldNo("Subc. Routing Reference No.")) and
               (TransferLine."Subc. Routing Reference No." <> TempExpectedTransferLine."Subc. Routing Reference No.")
            then begin
                TransferLine."Subc. Routing Reference No." := TempExpectedTransferLine."Subc. Routing Reference No.";
                DoModify := true;
            end;

            if IsMapped(TransferLine, TransferLine.FieldNo("Subc. Work Center No.")) and
               (TransferLine."Subc. Work Center No." <> TempExpectedTransferLine."Subc. Work Center No.")
            then begin
                TransferLine."Subc. Work Center No." := TempExpectedTransferLine."Subc. Work Center No.";
                DoModify := true;
            end;

            if IsMapped(TransferLine, TransferLine.FieldNo("Subc. Operation No.")) and
               (TransferLine."Subc. Operation No." <> TempExpectedTransferLine."Subc. Operation No.")
            then begin
                TransferLine."Subc. Operation No." := TempExpectedTransferLine."Subc. Operation No.";
                DoModify := true;
            end;

            if IsMapped(TransferLine, TransferLine.FieldNo("Subc. Return Order")) and
               (TransferLine."Subc. Return Order" <> TempExpectedTransferLine."Subc. Return Order")
            then begin
                TransferLine."Subc. Return Order" := TempExpectedTransferLine."Subc. Return Order";
                DoModify := true;
            end;
            if IsMapped(TransferLine, TransferLine.FieldNo("Transfer WIP Item")) and
               (TransferLine."Transfer WIP Item" <> TempExpectedTransferLine."Transfer WIP Item")
            then begin
                TransferLine."Transfer WIP Item" := TempExpectedTransferLine."Transfer WIP Item";
                DoModify := true;
            end;

            if DoModify then
                TransferLine.Modify();

            if UIAllowed then
                UpdateProgressPhase();
        until TransferLine.Next() = 0;
        EndScopedCapture(OwnCapture, TempExpectedTransferLine, 0);
    end;

    [CommitBehavior(CommitBehavior::Error)]
    internal procedure MigratePurchaseLines()
    var
        PurchaseLine: Record "Purchase Line";
        DoModify: Boolean;
        TotalRecords: Integer;
        OwnCapture: Boolean;
    begin
        OwnCapture := BeginScopedCapture();
        SetPurchaseLineMigrationFilters(PurchaseLine);
        TotalRecords := PurchaseLine.Count();
        PreMigrationCounts.Set(PurchaseLineProgressEntityLbl, TotalRecords);
        if UIAllowed then
            StartProgressPhase(PurchaseLinesPhaseLbl, PurchaseLineProgressEntityLbl, TotalRecords);
        if not PurchaseLine.FindSet() then begin
            EndScopedCapture(OwnCapture, TempExpectedPurchaseLine, 0);
            exit;
        end;

        repeat
            DoModify := false;
            TempExpectedPurchaseLine.Get(PurchaseLine."Document Type", PurchaseLine."Document No.", PurchaseLine."Line No.");
            if IsMapped(PurchaseLine, PurchaseLine.FieldNo("Subc. Purchase Line Type")) and
               (PurchaseLine."Subc. Purchase Line Type" <> TempExpectedPurchaseLine."Subc. Purchase Line Type")
            then begin
                PurchaseLine."Subc. Purchase Line Type" := TempExpectedPurchaseLine."Subc. Purchase Line Type";
                DoModify := true;
            end;
            if IsMapped(PurchaseLine, PurchaseLine.FieldNo("Transfer WIP Item")) and
               (PurchaseLine."Transfer WIP Item" <> TempExpectedPurchaseLine."Transfer WIP Item")
            then begin
                PurchaseLine."Transfer WIP Item" := TempExpectedPurchaseLine."Transfer WIP Item";
                DoModify := true;
            end;
            if DoModify then
                PurchaseLine.Modify();

            if UIAllowed then
                UpdateProgressPhase();
        until PurchaseLine.Next() = 0;
        EndScopedCapture(OwnCapture, TempExpectedPurchaseLine, 0);
    end;

    [CommitBehavior(CommitBehavior::Error)]
    internal procedure MigrateTransferHeaders()
    var
        TransferHeader: Record "Transfer Header";
        DoModify: Boolean;
        TotalRecords: Integer;
        OwnCapture: Boolean;
    begin
        OwnCapture := BeginScopedCapture();

        TotalRecords := TransferHeader.Count();
        PreMigrationCounts.Set(TransferHeaderProgressEntityLbl, TotalRecords);
        if UIAllowed then
            StartProgressPhase(TransferHeadersPhaseLbl, TransferHeaderProgressEntityLbl, TotalRecords);
        if not TransferHeader.FindSet() then begin
            EndScopedCapture(OwnCapture, TempExpectedTransferHeader, 0);
            exit;
        end;

        repeat
            TempExpectedTransferHeader.Get(TransferHeader."No.");
            DoModify := false;

            if IsMapped(TransferHeader, TransferHeader.FieldNo("Subc. Return Order")) and
               (TransferHeader."Subc. Return Order" <> TempExpectedTransferHeader."Subc. Return Order")
            then begin
                TransferHeader."Subc. Return Order" := TempExpectedTransferHeader."Subc. Return Order";
                DoModify := true;
            end;

            if IsMapped(TransferHeader, TransferHeader.FieldNo("Subc. Source Type")) and
               (TransferHeader."Subc. Source Type" <> TempExpectedTransferHeader."Subc. Source Type")
            then begin
                TransferHeader."Subc. Source Type" := TempExpectedTransferHeader."Subc. Source Type";
                DoModify := true;
            end;

            if IsMapped(TransferHeader, TransferHeader.FieldNo("Source ID")) and
               (TransferHeader."Source ID" <> TempExpectedTransferHeader."Source ID")
            then begin
                TransferHeader."Source ID" := TempExpectedTransferHeader."Source ID";
                DoModify := true;
            end;
            if IsMapped(TransferHeader, TransferHeader.FieldNo("Subcontr. Purch. Order No.")) and
               (TransferHeader."Subcontr. Purch. Order No." <> TempExpectedTransferHeader."Subcontr. Purch. Order No.")
            then begin
                TransferHeader."Subcontr. Purch. Order No." := TempExpectedTransferHeader."Subcontr. Purch. Order No.";
                DoModify := true;
            end;
            if IsMapped(TransferHeader, TransferHeader.FieldNo("Subcontr. PO Line No.")) and
               (TransferHeader."Subcontr. PO Line No." <> TempExpectedTransferHeader."Subcontr. PO Line No.")
            then begin
                TransferHeader."Subcontr. PO Line No." := TempExpectedTransferHeader."Subcontr. PO Line No.";
                DoModify := true;
            end;

            if DoModify then
                TransferHeader.Modify();

            if UIAllowed then
                UpdateProgressPhase();
        until TransferHeader.Next() = 0;
        EndScopedCapture(OwnCapture, TempExpectedTransferHeader, 0);
    end;

    [CommitBehavior(CommitBehavior::Error)]
    internal procedure MigrateTransferShipmentLines()
    var
        Line: Record "Transfer Shipment Line";
        OwnCapture: Boolean;
    begin
        OwnCapture := BeginScopedCapture();
        TempExpectedShipment.Reset();
        if TempExpectedShipment.FindSet() then
            repeat
                Line.Get(TempExpectedShipment."Document No.", TempExpectedShipment."Line No.");
                if IsMapped(Line, Line.FieldNo("Subc. Purch. Order No.")) then
                    if (Line."Subc. Purch. Order No." <> TempExpectedShipment."Subc. Purch. Order No.") or
                       (Line."Subc. Purch. Order Line No." <> TempExpectedShipment."Subc. Purch. Order Line No.") or
                       (Line."Subc. Prod. Order No." <> TempExpectedShipment."Subc. Prod. Order No.") or
                       (Line."Subc. Prod. Order Line No." <> TempExpectedShipment."Subc. Prod. Order Line No.") or
                       (Line."Subc. Prod. Ord. Comp Line No." <> TempExpectedShipment."Subc. Prod. Ord. Comp Line No.") or
                       (Line."Subc. Routing No." <> TempExpectedShipment."Subc. Routing No.") or
                       (Line."Subc. Routing Reference No." <> TempExpectedShipment."Subc. Routing Reference No.") or
                       (Line."Subc. Work Center No." <> TempExpectedShipment."Subc. Work Center No.") or
                       (Line."Subc. Operation No." <> TempExpectedShipment."Subc. Operation No.") or
                       (Line."Subc. Return Order" <> TempExpectedShipment."Subc. Return Order") or
                       (Line."Transfer WIP Item" <> TempExpectedShipment."Transfer WIP Item")
                    then begin
                        Line."Subc. Purch. Order No." := TempExpectedShipment."Subc. Purch. Order No.";
                        Line."Subc. Purch. Order Line No." := TempExpectedShipment."Subc. Purch. Order Line No.";
                        Line."Subc. Prod. Order No." := TempExpectedShipment."Subc. Prod. Order No.";
                        Line."Subc. Prod. Order Line No." := TempExpectedShipment."Subc. Prod. Order Line No.";
                        Line."Subc. Prod. Ord. Comp Line No." := TempExpectedShipment."Subc. Prod. Ord. Comp Line No.";
                        Line."Subc. Routing No." := TempExpectedShipment."Subc. Routing No.";
                        Line."Subc. Routing Reference No." := TempExpectedShipment."Subc. Routing Reference No.";
                        Line."Subc. Work Center No." := TempExpectedShipment."Subc. Work Center No.";
                        Line."Subc. Operation No." := TempExpectedShipment."Subc. Operation No.";
                        Line."Subc. Return Order" := TempExpectedShipment."Subc. Return Order";
                        Line."Transfer WIP Item" := TempExpectedShipment."Transfer WIP Item";
                        Line.Modify(false);
                    end;
            until TempExpectedShipment.Next() = 0;
        EndScopedCapture(OwnCapture, TempExpectedShipment, 0);
    end;

    [CommitBehavior(CommitBehavior::Error)]
    internal procedure MigrateTransferReceiptLines()
    var
        Line: Record "Transfer Receipt Line";
        OwnCapture: Boolean;
    begin
        OwnCapture := BeginScopedCapture();
        TempExpectedReceipt.Reset();
        if TempExpectedReceipt.FindSet() then
            repeat
                Line.Get(TempExpectedReceipt."Document No.", TempExpectedReceipt."Line No.");
                if IsMapped(Line, Line.FieldNo("Subc. Purch. Order No.")) then
                    if (Line."Subc. Purch. Order No." <> TempExpectedReceipt."Subc. Purch. Order No.") or
                       (Line."Subc. Purch. Order Line No." <> TempExpectedReceipt."Subc. Purch. Order Line No.") or
                       (Line."Subc. Prod. Order No." <> TempExpectedReceipt."Subc. Prod. Order No.") or
                       (Line."Subc. Prod. Order Line No." <> TempExpectedReceipt."Subc. Prod. Order Line No.") or
                       (Line."Subc. Prod. Ord. Comp Line No." <> TempExpectedReceipt."Subc. Prod. Ord. Comp Line No.") or
                       (Line."Subc. Return Order" <> TempExpectedReceipt."Subc. Return Order")
                    then begin
                        Line."Subc. Purch. Order No." := TempExpectedReceipt."Subc. Purch. Order No.";
                        Line."Subc. Purch. Order Line No." := TempExpectedReceipt."Subc. Purch. Order Line No.";
                        Line."Subc. Prod. Order No." := TempExpectedReceipt."Subc. Prod. Order No.";
                        Line."Subc. Prod. Order Line No." := TempExpectedReceipt."Subc. Prod. Order Line No.";
                        Line."Subc. Prod. Ord. Comp Line No." := TempExpectedReceipt."Subc. Prod. Ord. Comp Line No.";
                        Line."Subc. Return Order" := TempExpectedReceipt."Subc. Return Order";
                        Line.Modify(false);
                    end;
            until TempExpectedReceipt.Next() = 0;
        EndScopedCapture(OwnCapture, TempExpectedReceipt, 0);
    end;

    [CommitBehavior(CommitBehavior::Error)]
    internal procedure MigrateTransferShipmentHeaders()
    var
        Header: Record "Transfer Shipment Header";
        OwnCapture: Boolean;
        DoModify: Boolean;
    begin
        OwnCapture := BeginScopedCapture();
        TempExpectedShipmentHeader.Reset();
        if TempExpectedShipmentHeader.FindSet() then
            repeat
                Header.Get(TempExpectedShipmentHeader."No.");
                DoModify := false;
                if IsMapped(Header, Header.FieldNo("Subc. Source Type")) and
                   (Header."Subc. Source Type" <> TempExpectedShipmentHeader."Subc. Source Type")
                then begin
                    Header."Subc. Source Type" := TempExpectedShipmentHeader."Subc. Source Type";
                    DoModify := true;
                end;
                if IsMapped(Header, Header.FieldNo("Subc. Return Order")) and
                   (Header."Subc. Return Order" <> TempExpectedShipmentHeader."Subc. Return Order")
                then begin
                    Header."Subc. Return Order" := TempExpectedShipmentHeader."Subc. Return Order";
                    DoModify := true;
                end;
                if IsMapped(Header, Header.FieldNo("Source ID")) and
                   (Header."Source ID" <> TempExpectedShipmentHeader."Source ID")
                then begin
                    Header."Source ID" := TempExpectedShipmentHeader."Source ID";
                    DoModify := true;
                end;
                if IsMapped(Header, Header.FieldNo("Subcontr. Purch. Order No.")) and
                   (Header."Subcontr. Purch. Order No." <> TempExpectedShipmentHeader."Subcontr. Purch. Order No.")
                then begin
                    Header."Subcontr. Purch. Order No." := TempExpectedShipmentHeader."Subcontr. Purch. Order No.";
                    DoModify := true;
                end;
                if IsMapped(Header, Header.FieldNo("Subcontr. PO Line No.")) and
                   (Header."Subcontr. PO Line No." <> TempExpectedShipmentHeader."Subcontr. PO Line No.")
                then begin
                    Header."Subcontr. PO Line No." := TempExpectedShipmentHeader."Subcontr. PO Line No.";
                    DoModify := true;
                end;
                if DoModify then
                    Header.Modify(false);
            until TempExpectedShipmentHeader.Next() = 0;
        EndScopedCapture(OwnCapture, TempExpectedShipmentHeader, 0);
    end;

    [CommitBehavior(CommitBehavior::Error)]
    internal procedure MigrateTransferReceiptHeaders()
    var
        Header: Record "Transfer Receipt Header";
        OwnCapture: Boolean;
        DoModify: Boolean;
    begin
        OwnCapture := BeginScopedCapture();
        TempExpectedReceiptHeader.Reset();
        if TempExpectedReceiptHeader.FindSet() then
            repeat
                Header.Get(TempExpectedReceiptHeader."No.");
                DoModify := false;
                if IsMapped(Header, Header.FieldNo("Subc. Source Type")) and
                   (Header."Subc. Source Type" <> TempExpectedReceiptHeader."Subc. Source Type")
                then begin
                    Header."Subc. Source Type" := TempExpectedReceiptHeader."Subc. Source Type";
                    DoModify := true;
                end;
                if IsMapped(Header, Header.FieldNo("Subc. Return Order")) and
                   (Header."Subc. Return Order" <> TempExpectedReceiptHeader."Subc. Return Order")
                then begin
                    Header."Subc. Return Order" := TempExpectedReceiptHeader."Subc. Return Order";
                    DoModify := true;
                end;
                if IsMapped(Header, Header.FieldNo("Source ID")) and
                   (Header."Source ID" <> TempExpectedReceiptHeader."Source ID")
                then begin
                    Header."Source ID" := TempExpectedReceiptHeader."Source ID";
                    DoModify := true;
                end;
                if IsMapped(Header, Header.FieldNo("Subcontr. Purch. Order No.")) and
                   (Header."Subcontr. Purch. Order No." <> TempExpectedReceiptHeader."Subcontr. Purch. Order No.")
                then begin
                    Header."Subcontr. Purch. Order No." := TempExpectedReceiptHeader."Subcontr. Purch. Order No.";
                    DoModify := true;
                end;
                if IsMapped(Header, Header.FieldNo("Subcontr. PO Line No.")) and
                   (Header."Subcontr. PO Line No." <> TempExpectedReceiptHeader."Subcontr. PO Line No.")
                then begin
                    Header."Subcontr. PO Line No." := TempExpectedReceiptHeader."Subcontr. PO Line No.";
                    DoModify := true;
                end;
                if DoModify then
                    Header.Modify(false);
            until TempExpectedReceiptHeader.Next() = 0;
        EndScopedCapture(OwnCapture, TempExpectedReceiptHeader, 0);
    end;

    [CommitBehavior(CommitBehavior::Error)]
    internal procedure MigratePurchaseLineArchives()
    var
        Line: Record "Purchase Line Archive";
        OwnCapture: Boolean;
    begin
        OwnCapture := BeginScopedCapture();
        TempExpectedArchive.Reset();
        if TempExpectedArchive.FindSet() then
            repeat
                Line.Get(TempExpectedArchive."Document Type", TempExpectedArchive."Document No.",
                    TempExpectedArchive."Doc. No. Occurrence", TempExpectedArchive."Version No.", TempExpectedArchive."Line No.");
                if IsMapped(Line, Line.FieldNo("Subc. Purchase Line Type")) then
                    if (Line."Subc. Purchase Line Type" <> TempExpectedArchive."Subc. Purchase Line Type") or
                       (Line."Transfer WIP Item" <> TempExpectedArchive."Transfer WIP Item")
                    then begin
                        Line."Subc. Purchase Line Type" := TempExpectedArchive."Subc. Purchase Line Type";
                        Line."Transfer WIP Item" := TempExpectedArchive."Transfer WIP Item";
                        Line.Modify(false);
                    end;
            until TempExpectedArchive.Next() = 0;
        EndScopedCapture(OwnCapture, TempExpectedArchive, 0);
    end;

    [CommitBehavior(CommitBehavior::Error)]
    internal procedure MigratePurchaseHeaderArchives()
    var
        Header: Record "Purchase Header Archive";
        OwnCapture: Boolean;
    begin
        OwnCapture := BeginScopedCapture();
        TempExpectedArchiveHeader.Reset();
        if TempExpectedArchiveHeader.FindSet() then
            repeat
                Header.Get(TempExpectedArchiveHeader."Document Type", TempExpectedArchiveHeader."No.",
                    TempExpectedArchiveHeader."Doc. No. Occurrence", TempExpectedArchiveHeader."Version No.");
                if IsMapped(Header, Header.FieldNo("Subc. Location Code")) and
                   (Header."Subc. Location Code" <> TempExpectedArchiveHeader."Subc. Location Code")
                then begin
                    Header."Subc. Location Code" := TempExpectedArchiveHeader."Subc. Location Code";
                    Header.Modify(false);
                end;
            until TempExpectedArchiveHeader.Next() = 0;
        EndScopedCapture(OwnCapture, TempExpectedArchiveHeader, 0);
    end;

    [CommitBehavior(CommitBehavior::Error)]
    internal procedure MigrateProdOrderComponents()
    var
        ProdOrderComponent: Record "Prod. Order Component";
        DoModify: Boolean;
        TotalRecords: Integer;
        OwnCapture: Boolean;
    begin
        OwnCapture := BeginScopedCapture();
        SetProdOrderComponentMigrationFilters(ProdOrderComponent);
        TotalRecords := ProdOrderComponent.Count();
        PreMigrationCounts.Set(ProdOrderComponentProgressEntityLbl, TotalRecords);
        if UIAllowed then
            StartProgressPhase(ProdOrderComponentsPhaseLbl, ProdOrderComponentProgressEntityLbl, TotalRecords);
        if not ProdOrderComponent.FindSet() then begin
            EndScopedCapture(OwnCapture, TempExpectedComponent, ProdOrderComponent.FieldNo("Subc. Original Location Code"));
            exit;
        end;

        repeat
            TempExpectedComponent.Get(ProdOrderComponent.Status, ProdOrderComponent."Prod. Order No.",
                ProdOrderComponent."Prod. Order Line No.", ProdOrderComponent."Line No.");
            DoModify := false;
#pragma warning disable AL0432
            if IsMapped(ProdOrderComponent, ProdOrderComponent.FieldNo("Subc. Original Location Code")) and
               (ProdOrderComponent."Subc. Original Location Code" <> TempExpectedComponent."Subc. Original Location Code")
            then begin
                ProdOrderComponent."Subc. Original Location Code" := TempExpectedComponent."Subc. Original Location Code";
#pragma warning restore AL0432
                DoModify := true;
            end;
            if DoModify then
                ProdOrderComponent.Modify();

            if UIAllowed then
                UpdateProgressPhase();
        until ProdOrderComponent.Next() = 0;
        EndScopedCapture(OwnCapture, TempExpectedComponent, ProdOrderComponent.FieldNo("Subc. Original Location Code"));
    end;

    [CommitBehavior(CommitBehavior::Error)]
    internal procedure MigrateProductionBOMLines()
    var
        ProductionBOMLine: Record "Production BOM Line";
        TotalRecords: Integer;
        OwnCapture: Boolean;
    begin
        OwnCapture := BeginScopedCapture();
        Clear(WorkCenterSupplyMethods);
        Clear(InventoryItems);
        Clear(ItemRoutingNos);
        Clear(FamilyRoutingNos);
        SetProductionBOMLineSupplyMethodFilters(ProductionBOMLine);
        PreMigrationCounts.Set(ProductionBOMLineProgressEntityLbl, ProductionBOMLine.Count());
        TotalRecords := ProductionBOMLine.Count();
        if UIAllowed then
            StartProgressPhase(ProductionBOMLinesPhaseLbl, ProductionBOMLineProgressEntityLbl, TotalRecords);
        if not ProductionBOMLine.FindSet(true) then begin
            EndScopedCapture(OwnCapture, TempExpectedBOM, 0);
            exit;
        end;

        repeat
            TempExpectedBOM.Get(ProductionBOMLine."Production BOM No.", ProductionBOMLine."Version Code", ProductionBOMLine."Line No.");
            if IsMapped(ProductionBOMLine, ProductionBOMLine.FieldNo("Component Supply Method")) and
               (ProductionBOMLine."Component Supply Method" <> TempExpectedBOM."Component Supply Method")
            then begin
                ProductionBOMLine."Component Supply Method" := TempExpectedBOM."Component Supply Method";
                ProductionBOMLine.Modify();
            end;

            if UIAllowed then
                UpdateProgressPhase();
        until ProductionBOMLine.Next() = 0;
        EndScopedCapture(OwnCapture, TempExpectedBOM, 0);
    end;

    [CommitBehavior(CommitBehavior::Error)]
    internal procedure MigrateProdOrderComponentSupplyMethods()
    var
        ProdOrderComponent: Record "Prod. Order Component";
        TotalRecords: Integer;
        OwnCapture: Boolean;
    begin
        OwnCapture := BeginScopedCapture();
        Clear(WorkCenterSupplyMethods);
        Clear(InventoryItems);
        SetProdOrderComponentSupplyMethodFilters(ProdOrderComponent);
        PreMigrationCounts.Set(ProdOrderComponentSupplyMethodProgressEntityLbl, ProdOrderComponent.Count());
        TotalRecords := ProdOrderComponent.Count();
        if UIAllowed then
            StartProgressPhase(ProdOrderComponentSupplyMethodsPhaseLbl, ProdOrderComponentSupplyMethodProgressEntityLbl, TotalRecords);
        if not ProdOrderComponent.FindSet(true) then begin
            EndScopedCapture(OwnCapture, TempExpectedComponent, ProdOrderComponent.FieldNo("Component Supply Method"));
            exit;
        end;

        repeat
            TempExpectedComponent.Get(ProdOrderComponent.Status, ProdOrderComponent."Prod. Order No.",
                ProdOrderComponent."Prod. Order Line No.", ProdOrderComponent."Line No.");
            if IsMapped(ProdOrderComponent, ProdOrderComponent.FieldNo("Component Supply Method")) and
               (ProdOrderComponent."Component Supply Method" <> TempExpectedComponent."Component Supply Method")
            then begin
                ProdOrderComponent."Component Supply Method" := TempExpectedComponent."Component Supply Method";
                ProdOrderComponent.Modify();
            end;

            if UIAllowed then
                UpdateProgressPhase();
        until ProdOrderComponent.Next() = 0;
        EndScopedCapture(OwnCapture, TempExpectedComponent, ProdOrderComponent.FieldNo("Component Supply Method"));
    end;

    local procedure TryGetProductionBOMLineSupplyMethod(ProductionBOMLine: Record "Production BOM Line"; var ComponentSupplyMethod: Enum "Component Supply Method"): Boolean
    var
        VisitedBOMs: List of [Code[20]];
        FromDate: Date;
        ToDate: Date;
        HasResolvedUsage: Boolean;
    begin
        if not GetBOMLineUsagePeriod(ProductionBOMLine, FromDate, ToDate) then
            exit(false);
        if not CollectBOMUsageSupplyMethods(ProductionBOMLine."Production BOM No.", ProductionBOMLine,
             FromDate, ToDate, VisitedBOMs, ComponentSupplyMethod, HasResolvedUsage)
        then
            exit(false);
        exit(HasResolvedUsage);
    end;

    local procedure GetBOMLineUsagePeriod(ProductionBOMLine: Record "Production BOM Line"; var FromDate: Date; var ToDate: Date): Boolean
    var
        ProductionBOMHeader: Record "Production BOM Header";
        ProductionBOMVersion: Record "Production BOM Version";
        VersionManagement: Codeunit VersionManagement;
    begin
        FromDate := 0D;
        ToDate := 99991231D;
        if ProductionBOMLine."Version Code" = '' then begin
            if not ProductionBOMHeader.Get(ProductionBOMLine."Production BOM No.") then
                exit(false);
            if ProductionBOMHeader.Status <> ProductionBOMHeader.Status::Certified then
                exit(false);
        end else begin
            if not ProductionBOMVersion.Get(ProductionBOMLine."Production BOM No.", ProductionBOMLine."Version Code") then
                exit(false);
            if ProductionBOMVersion.Status <> ProductionBOMVersion.Status::Certified then
                exit(false);
            FromDate := ProductionBOMVersion."Starting Date";
        end;
        // A shared line must have one meaning throughout its effective lifetime, not just at WorkDate.
        if VersionManagement.GetBOMVersion(ProductionBOMLine."Production BOM No.", FromDate, true) <> ProductionBOMLine."Version Code" then
            exit(false);
        ProductionBOMVersion.Reset();
        ProductionBOMVersion.SetCurrentKey("Production BOM No.", "Starting Date");
        ProductionBOMVersion.SetRange("Production BOM No.", ProductionBOMLine."Production BOM No.");
        ProductionBOMVersion.SetRange(Status, ProductionBOMVersion.Status::Certified);
        ProductionBOMVersion.SetFilter("Starting Date", '>%1', FromDate);
        if ProductionBOMVersion.FindFirst() then
            ToDate := ProductionBOMVersion."Starting Date" - 1;
        if ProductionBOMLine."Starting Date" > FromDate then
            FromDate := ProductionBOMLine."Starting Date";
        if ProductionBOMLine."Ending Date" <> 0D then
            if ProductionBOMLine."Ending Date" < ToDate then
                ToDate := ProductionBOMLine."Ending Date";
        exit(FromDate <= ToDate);
    end;

    local procedure CollectBOMUsageSupplyMethods(BOMNo: Code[20]; ComponentLine: Record "Production BOM Line"; FromDate: Date; ToDate: Date; var VisitedBOMs: List of [Code[20]]; var ComponentSupplyMethod: Enum "Component Supply Method"; var HasResolvedUsage: Boolean): Boolean
    var
        Item: Record Item;
        StockkeepingUnit: Record "Stockkeeping Unit";
        ParentBOMLine: Record "Production BOM Line";
        ParentFromDate: Date;
        ParentToDate: Date;
    begin
        if VisitedBOMs.Contains(BOMNo) then
            exit(false);
        VisitedBOMs.Add(BOMNo);
        Item.SetRange("Production BOM No.", BOMNo);
        if Item.FindSet() then
            repeat
                ItemRoutingNos.Set(Item."No.", Item."Routing No.");
                if Item."Routing No." <> '' then
                    if not CollectRoutingSupplyMethods(Item."Routing No.", ComponentLine, FromDate, ToDate, ComponentSupplyMethod, HasResolvedUsage) then
                        exit(false);
                if not CollectFamilySupplyMethods(Item."No.", ComponentLine, FromDate, ToDate, ComponentSupplyMethod, HasResolvedUsage) then
                    exit(false);
                StockkeepingUnit.Reset();
                StockkeepingUnit.SetRange("Item No.", Item."No.");
                StockkeepingUnit.SetRange("Production BOM No.", '');
                if not CollectSKUSupplyMethods(StockkeepingUnit, ComponentLine, FromDate, ToDate, ComponentSupplyMethod, HasResolvedUsage) then
                    exit(false);
            until Item.Next() = 0;

        StockkeepingUnit.Reset();
        StockkeepingUnit.SetRange("Production BOM No.", BOMNo);
        if not CollectSKUSupplyMethods(StockkeepingUnit, ComponentLine, FromDate, ToDate, ComponentSupplyMethod, HasResolvedUsage) then
            exit(false);

        ParentBOMLine.SetRange(Type, ParentBOMLine.Type::"Production BOM");
        ParentBOMLine.SetRange("No.", BOMNo);
        if ParentBOMLine.FindSet() then
            repeat
                if GetBOMLineUsagePeriod(ParentBOMLine, ParentFromDate, ParentToDate) then begin
                    if ParentFromDate < FromDate then
                        ParentFromDate := FromDate;
                    if ParentToDate > ToDate then
                        ParentToDate := ToDate;
                    if ParentFromDate <= ParentToDate then
                        if not CollectBOMUsageSupplyMethods(ParentBOMLine."Production BOM No.", ComponentLine,
                             ParentFromDate, ParentToDate, VisitedBOMs, ComponentSupplyMethod, HasResolvedUsage)
                        then
                            exit(false);
                end;
            until ParentBOMLine.Next() = 0;
        VisitedBOMs.Remove(BOMNo);
        exit(true);
    end;

    local procedure CollectSKUSupplyMethods(var StockkeepingUnit: Record "Stockkeeping Unit"; ComponentLine: Record "Production BOM Line"; FromDate: Date; ToDate: Date; var ComponentSupplyMethod: Enum "Component Supply Method"; var HasResolvedUsage: Boolean): Boolean
    var
        ItemRoutingNo: Code[20];
        RoutingNo: Code[20];
    begin
        if StockkeepingUnit.FindSet() then
            repeat
                if not TryGetItemRoutingNo(StockkeepingUnit."Item No.", ItemRoutingNo) then
                    exit(false);
                RoutingNo := StockkeepingUnit."Routing No.";
                if RoutingNo = '' then
                    RoutingNo := ItemRoutingNo;
                if RoutingNo <> '' then
                    if not CollectRoutingSupplyMethods(RoutingNo, ComponentLine, FromDate, ToDate, ComponentSupplyMethod, HasResolvedUsage) then
                        exit(false);
                if not CollectFamilySupplyMethods(StockkeepingUnit."Item No.", ComponentLine, FromDate, ToDate, ComponentSupplyMethod, HasResolvedUsage) then
                    exit(false);
            until StockkeepingUnit.Next() = 0;
        exit(true);
    end;

    local procedure CollectFamilySupplyMethods(ItemNo: Code[20]; ComponentLine: Record "Production BOM Line"; FromDate: Date; ToDate: Date; var ComponentSupplyMethod: Enum "Component Supply Method"; var HasResolvedUsage: Boolean): Boolean
    var
        FamilyLine: Record "Family Line";
        RoutingNo: Code[20];
    begin
        FamilyLine.SetRange("Item No.", ItemNo);
        if FamilyLine.FindSet() then
            repeat
                if not TryGetFamilyRoutingNo(FamilyLine."Family No.", RoutingNo) then
                    exit(false);
                if not CollectRoutingSupplyMethods(RoutingNo, ComponentLine, FromDate, ToDate, ComponentSupplyMethod, HasResolvedUsage) then
                    exit(false);
            until FamilyLine.Next() = 0;
        exit(true);
    end;

    local procedure TryGetItemRoutingNo(ItemNo: Code[20]; var RoutingNo: Code[20]): Boolean
    var
        Item: Record Item;
    begin
        if ItemRoutingNos.Get(ItemNo, RoutingNo) then
            exit(true);
        if not Item.Get(ItemNo) then
            exit(false);
        RoutingNo := Item."Routing No.";
        ItemRoutingNos.Add(ItemNo, RoutingNo);
        exit(true);
    end;

    local procedure TryGetFamilyRoutingNo(FamilyNo: Code[20]; var RoutingNo: Code[20]): Boolean
    var
        Family: Record Family;
    begin
        if FamilyRoutingNos.Get(FamilyNo, RoutingNo) then
            exit(true);
        if not Family.Get(FamilyNo) then
            exit(false);
        RoutingNo := Family."Routing No.";
        FamilyRoutingNos.Add(FamilyNo, RoutingNo);
        exit(true);
    end;

    local procedure CollectRoutingSupplyMethods(RoutingNo: Code[20]; ComponentLine: Record "Production BOM Line"; FromDate: Date; ToDate: Date; var ComponentSupplyMethod: Enum "Component Supply Method"; var HasResolvedUsage: Boolean): Boolean
    var
        RoutingVersion: Record "Routing Version";
        CandidateSupplyMethod: Enum "Component Supply Method";
    begin
        if not TryGetRoutingSupplyMethod(RoutingNo, ComponentLine."Routing Link Code", ComponentLine."No.", FromDate, CandidateSupplyMethod) then
            exit(false);
        if not MergeSupplyMethod(ComponentSupplyMethod, CandidateSupplyMethod, HasResolvedUsage) then
            exit(false);
        RoutingVersion.SetRange("Routing No.", RoutingNo);
        RoutingVersion.SetRange(Status, RoutingVersion.Status::Certified);
        RoutingVersion.SetFilter("Starting Date", '>%1&<=%2', FromDate, ToDate);
        if RoutingVersion.FindSet() then
            repeat
                if not TryGetRoutingSupplyMethod(RoutingNo, ComponentLine."Routing Link Code", ComponentLine."No.", RoutingVersion."Starting Date", CandidateSupplyMethod) then
                    exit(false);
                if not MergeSupplyMethod(ComponentSupplyMethod, CandidateSupplyMethod, HasResolvedUsage) then
                    exit(false);
            until RoutingVersion.Next() = 0;
        exit(true);
    end;

    local procedure TryGetProdOrderComponentSupplyMethod(ProdOrderComponent: Record "Prod. Order Component"; var ComponentSupplyMethod: Enum "Component Supply Method"): Boolean
    var
        ProdOrderLine: Record "Prod. Order Line";
        ProdOrderRoutingLine: Record "Prod. Order Routing Line";
        CandidateSupplyMethod: Enum "Component Supply Method";
        HasResolvedOperation: Boolean;
    begin
        if not ProdOrderLine.Get(ProdOrderComponent.Status, ProdOrderComponent."Prod. Order No.", ProdOrderComponent."Prod. Order Line No.") then
            exit(false);
        ProdOrderRoutingLine.SetRange(Status, ProdOrderComponent.Status);
        ProdOrderRoutingLine.SetRange("Prod. Order No.", ProdOrderComponent."Prod. Order No.");
        ProdOrderRoutingLine.SetRange("Routing Reference No.", ProdOrderLine."Routing Reference No.");
        ProdOrderRoutingLine.SetRange("Routing No.", ProdOrderLine."Routing No.");
        ProdOrderRoutingLine.SetRange("Routing Link Code", ProdOrderComponent."Routing Link Code");
        if not ProdOrderRoutingLine.FindSet() then
            exit(false);

        repeat
            if ProdOrderRoutingLine.Type <> ProdOrderRoutingLine.Type::"Work Center" then
                exit(false);
            if not TryGetWorkCenterSupplyMethod(ProdOrderRoutingLine."No.", ProdOrderComponent."Item No.", CandidateSupplyMethod) then
                exit(false);
            if not MergeSupplyMethod(ComponentSupplyMethod, CandidateSupplyMethod, HasResolvedOperation) then
                exit(false);
        until ProdOrderRoutingLine.Next() = 0;

        exit(HasResolvedOperation);
    end;

    local procedure TryGetRoutingSupplyMethod(RoutingNo: Code[20]; RoutingLinkCode: Code[10]; ComponentItemNo: Code[20]; UsageDate: Date; var ComponentSupplyMethod: Enum "Component Supply Method"): Boolean
    var
        RoutingHeader: Record "Routing Header";
        RoutingLine: Record "Routing Line";
        VersionManagement: Codeunit VersionManagement;
        CandidateSupplyMethod: Enum "Component Supply Method";
        HasResolvedOperation: Boolean;
    begin
        if RoutingNo = '' then
            exit(false);

        RoutingLine.SetRange("Routing No.", RoutingNo);
        RoutingLine.SetRange("Version Code", VersionManagement.GetRtngVersion(RoutingNo, UsageDate, true));
        if RoutingLine.GetRangeMin("Version Code") = '' then begin
            if not RoutingHeader.Get(RoutingNo) then
                exit(false);
            if RoutingHeader.Status <> RoutingHeader.Status::Certified then
                exit(false);
        end;
        RoutingLine.SetRange("Routing Link Code", RoutingLinkCode);
        if not RoutingLine.FindSet() then
            exit(false);

        repeat
            if RoutingLine.Type <> RoutingLine.Type::"Work Center" then
                exit(false);
            if not TryGetWorkCenterSupplyMethod(RoutingLine."No.", ComponentItemNo, CandidateSupplyMethod) then
                exit(false);
            if not MergeSupplyMethod(ComponentSupplyMethod, CandidateSupplyMethod, HasResolvedOperation) then
                exit(false);
        until RoutingLine.Next() = 0;

        exit(HasResolvedOperation);
    end;

    local procedure TryGetWorkCenterSupplyMethod(WorkCenterNo: Code[20]; ComponentItemNo: Code[20]; var ComponentSupplyMethod: Enum "Component Supply Method"): Boolean
    var
        Item: Record Item;
        Vendor: Record Vendor;
        WorkCenter: Record "Work Center";
        IsInventoryItem: Boolean;
    begin
        if not InventoryItems.Get(ComponentItemNo, IsInventoryItem) then begin
            if Item.Get(ComponentItemNo) then
                IsInventoryItem := Item.Type = Item.Type::Inventory;
            InventoryItems.Add(ComponentItemNo, IsInventoryItem);
        end;
        if not IsInventoryItem then
            exit(false);

        if not WorkCenterSupplyMethods.Get(WorkCenterNo, ComponentSupplyMethod) then begin
            ComponentSupplyMethod := ComponentSupplyMethod::Empty;
            if WorkCenter.Get(WorkCenterNo) then
                if WorkCenter."Subcontractor No." <> '' then
                    if Vendor.Get(WorkCenter."Subcontractor No.") then
                        if Vendor."Subcontractor Procurement" then
                            ComponentSupplyMethod := ComponentSupplyMethod::"Consignment at Vendor"
                        else
                            ComponentSupplyMethod := ComponentSupplyMethod::"Transfer to Vendor";
            WorkCenterSupplyMethods.Add(WorkCenterNo, ComponentSupplyMethod);
        end;

        exit(ComponentSupplyMethod <> ComponentSupplyMethod::Empty);
    end;

    local procedure MergeSupplyMethod(var ComponentSupplyMethod: Enum "Component Supply Method"; CandidateSupplyMethod: Enum "Component Supply Method"; var HasResolvedMethod: Boolean): Boolean
    begin
        if not HasResolvedMethod then begin
            ComponentSupplyMethod := CandidateSupplyMethod;
            HasResolvedMethod := true;
            exit(true);
        end;

        exit(ComponentSupplyMethod = CandidateSupplyMethod);
    end;

    [CommitBehavior(CommitBehavior::Error)]
    internal procedure MigrateProdOrderRoutingLines()
    var
        ProdOrderRoutingLine: Record "Prod. Order Routing Line";
        DoModify: Boolean;
        TotalRecords: Integer;
        OwnCapture: Boolean;
    begin
        OwnCapture := BeginScopedCapture();
        SetProdOrderRoutingLineMigrationFilters(ProdOrderRoutingLine);
        TotalRecords := ProdOrderRoutingLine.Count();
        PreMigrationCounts.Set(ProdOrderRoutingLineProgressEntityLbl, TotalRecords);
        if UIAllowed then
            StartProgressPhase(ProdOrderRoutingLinesPhaseLbl, ProdOrderRoutingLineProgressEntityLbl, TotalRecords);
        if not ProdOrderRoutingLine.FindSet() then begin
            EndScopedCapture(OwnCapture, TempExpectedProdRouting, 0);
            exit;
        end;

        repeat
            TempExpectedProdRouting.Get(ProdOrderRoutingLine.Status, ProdOrderRoutingLine."Prod. Order No.",
                ProdOrderRoutingLine."Routing Reference No.", ProdOrderRoutingLine."Routing No.", ProdOrderRoutingLine."Operation No.");
            DoModify := false;
#pragma warning disable AL0432
            if IsMapped(ProdOrderRoutingLine, ProdOrderRoutingLine.FieldNo("Transfer WIP Item")) and
               (ProdOrderRoutingLine."Transfer WIP Item" <> TempExpectedProdRouting."Transfer WIP Item")
            then begin
                ProdOrderRoutingLine."Transfer WIP Item" := TempExpectedProdRouting."Transfer WIP Item";
#pragma warning restore AL0432
                DoModify := true;
            end;
            if DoModify then
                ProdOrderRoutingLine.Modify();

            if UIAllowed then
                UpdateProgressPhase();
        until ProdOrderRoutingLine.Next() = 0;
        EndScopedCapture(OwnCapture, TempExpectedProdRouting, 0);
    end;

    [CommitBehavior(CommitBehavior::Error)]
    internal procedure MigrateRoutingLines()
    var
        RoutingLine: Record "Routing Line";
        DoModify: Boolean;
        TotalRecords: Integer;
        OwnCapture: Boolean;
    begin
        OwnCapture := BeginScopedCapture();
        SetRoutingLineMigrationFilters(RoutingLine);
        TotalRecords := RoutingLine.Count();
        PreMigrationCounts.Set(RoutingLineProgressEntityLbl, TotalRecords);
        if UIAllowed then
            StartProgressPhase(RoutingLinesPhaseLbl, RoutingLineProgressEntityLbl, TotalRecords);
        if not RoutingLine.FindSet() then begin
            EndScopedCapture(OwnCapture, TempExpectedRouting, 0);
            exit;
        end;

        repeat
            TempExpectedRouting.Get(RoutingLine."Routing No.", RoutingLine."Version Code", RoutingLine."Operation No.");
            DoModify := false;
#pragma warning disable AL0432
            if IsMapped(RoutingLine, RoutingLine.FieldNo("Transfer WIP Item")) and
               (RoutingLine."Transfer WIP Item" <> TempExpectedRouting."Transfer WIP Item")
            then begin
                RoutingLine."Transfer WIP Item" := TempExpectedRouting."Transfer WIP Item";
#pragma warning restore AL0432
                DoModify := true;
            end;
            if DoModify then
                RoutingLine.Modify();

            if UIAllowed then
                UpdateProgressPhase();
        until RoutingLine.Next() = 0;
        EndScopedCapture(OwnCapture, TempExpectedRouting, 0);
    end;

    [CommitBehavior(CommitBehavior::Error)]
    internal procedure MigrateVendors()
    var
        Vendor: Record Vendor;
        DoModify: Boolean;
        TotalRecords: Integer;
        OwnCapture: Boolean;
    begin
        OwnCapture := BeginScopedCapture();
        SetVendorMigrationFilters(Vendor);
        TotalRecords := Vendor.Count();
        PreMigrationCounts.Set(VendorProgressEntityLbl, TotalRecords);
        if UIAllowed then
            StartProgressPhase(VendorsPhaseLbl, VendorProgressEntityLbl, TotalRecords);
        if not Vendor.FindSet() then begin
            EndScopedCapture(OwnCapture, TempExpectedVendor, 0);
            exit;
        end;

        repeat
            TempExpectedVendor.Get(Vendor."No.");
            DoModify := false;
            if IsMapped(Vendor, Vendor.FieldNo("Subc. Location Code")) and
               (Vendor."Subc. Location Code" <> TempExpectedVendor."Subc. Location Code")
            then begin
                Vendor."Subc. Location Code" := TempExpectedVendor."Subc. Location Code";
                DoModify := true;
            end;
            if DoModify then
                Vendor.Modify();

            if UIAllowed then
                UpdateProgressPhase();
        until Vendor.Next() = 0;
        EndScopedCapture(OwnCapture, TempExpectedVendor, 0);
    end;

    [CommitBehavior(CommitBehavior::Error)]
    internal procedure MigratePurchaseHeaders()
    var
        PurchaseHeader: Record "Purchase Header";
        DoModify: Boolean;
        TotalRecords: Integer;
        OwnCapture: Boolean;
    begin
        OwnCapture := BeginScopedCapture();
        SetPurchaseHeaderMigrationFilters(PurchaseHeader);
        TotalRecords := PurchaseHeader.Count();
        PreMigrationCounts.Set(PurchaseHeaderProgressEntityLbl, TotalRecords);
        if UIAllowed then
            StartProgressPhase(PurchaseHeadersPhaseLbl, PurchaseHeaderProgressEntityLbl, TotalRecords);
        if not PurchaseHeader.FindSet() then begin
            EndScopedCapture(OwnCapture, TempExpectedPurchaseHeader, 0);
            exit;
        end;

        repeat
            TempExpectedPurchaseHeader.Get(PurchaseHeader."Document Type", PurchaseHeader."No.");
            DoModify := false;
            if IsMapped(PurchaseHeader, PurchaseHeader.FieldNo("Subc. Location Code")) and
               (PurchaseHeader."Subc. Location Code" <> TempExpectedPurchaseHeader."Subc. Location Code")
            then begin
                PurchaseHeader."Subc. Location Code" := TempExpectedPurchaseHeader."Subc. Location Code";
                DoModify := true;
            end;
            if DoModify then
                PurchaseHeader.Modify();

            if UIAllowed then
                UpdateProgressPhase();
        until PurchaseHeader.Next() = 0;
        EndScopedCapture(OwnCapture, TempExpectedPurchaseHeader, 0);
    end;

    [CommitBehavior(CommitBehavior::Error)]
    internal procedure MigrateSubcontractorPrices()
    var
#pragma warning disable AL0432
        LegacySubcontractorPrice: Record "Subcontractor Prices";
#pragma warning restore AL0432
        SubcontractorPrice: Record "Subcontractor Price";
        ExpectedStandardPrice: Record "Subcontractor Price";
        SubcontractorPriceExists: Boolean;
        TotalRecords: Integer;
        OwnCapture: Boolean;
    begin
        OwnCapture := BeginScopedCapture();
        TempOriginalLegacyPrice.Reset();
        TotalRecords := LegacySubcontractorPrice.Count();
        PreMigrationCounts.Set(SubcontractorPriceProgressEntityLbl, TotalRecords);
        if UIAllowed then
            StartProgressPhase(SubcontractorPricesPhaseLbl, SubcontractorPriceProgressEntityLbl, TotalRecords);
        if not TempOriginalLegacyPrice.FindSet() then begin
            EndScopedCapture(OwnCapture, TempExpectedPrice, 0);
            exit;
        end;

        repeat
            LegacySubcontractorPrice := TempOriginalLegacyPrice;
            TempExpectedPrice.Get(LegacySubcontractorPrice."Vendor No.", LegacySubcontractorPrice."Item No.",
                LegacySubcontractorPrice."Work Center No.", LegacySubcontractorPrice."Variant Code",
                LegacySubcontractorPrice."Standard Task Code", LegacySubcontractorPrice."Start Date",
                LegacySubcontractorPrice."Unit of Measure Code", LegacySubcontractorPrice."Minimum Quantity",
                LegacySubcontractorPrice."Currency Code");
            SubcontractorPriceExists := SubcontractorPrice.Get(
                LegacySubcontractorPrice."Vendor No.",
                LegacySubcontractorPrice."Item No.",
                LegacySubcontractorPrice."Work Center No.",
                LegacySubcontractorPrice."Variant Code",
                LegacySubcontractorPrice."Standard Task Code",
                LegacySubcontractorPrice."Start Date",
                LegacySubcontractorPrice."Unit of Measure Code",
                LegacySubcontractorPrice."Minimum Quantity",
                LegacySubcontractorPrice."Currency Code");

            if not SubcontractorPriceExists then
                SubcontractorPrice.Init();
            SubcontractorPrice."Vendor No." := LegacySubcontractorPrice."Vendor No.";
            SubcontractorPrice."Item No." := LegacySubcontractorPrice."Item No.";
            SubcontractorPrice."Work Center No." := LegacySubcontractorPrice."Work Center No.";
            SubcontractorPrice."Variant Code" := LegacySubcontractorPrice."Variant Code";
            SubcontractorPrice."Standard Task Code" := LegacySubcontractorPrice."Standard Task Code";
            SubcontractorPrice."Starting Date" := LegacySubcontractorPrice."Start Date";
            SubcontractorPrice."Unit of Measure Code" := LegacySubcontractorPrice."Unit of Measure Code";
            SubcontractorPrice."Minimum Quantity" := LegacySubcontractorPrice."Minimum Quantity";
            SubcontractorPrice."Currency Code" := LegacySubcontractorPrice."Currency Code";
            SubcontractorPrice."Ending Date" := TempExpectedPrice."Ending Date";
            SubcontractorPrice."Direct Unit Cost" := TempExpectedPrice."Direct Unit Cost";
            SubcontractorPrice."Minimum Amount" := TempExpectedPrice."Minimum Amount";
            ExpectedStandardPrice := SubcontractorPrice;
            OnMigrateSubcontractorPricesOnAfterMapSubcontractorPrice(LegacySubcontractorPrice, SubcontractorPrice);
            AssertProtectedPriceFieldsUnchanged(ExpectedStandardPrice, SubcontractorPrice);
            if SubcontractorPriceExists then
                SubcontractorPrice.Modify()
            else
                SubcontractorPrice.Insert();

            if UIAllowed then
                UpdateProgressPhase();
        until TempOriginalLegacyPrice.Next() = 0;
        if OwnCapture then
            VerifyExpectedRecords(TempOriginalLegacyPrice, 0);
        EndScopedCapture(OwnCapture, TempExpectedPrice, 0);
    end;

    local procedure AssertProtectedPriceFieldsUnchanged(ExpectedStandardPrice: Record "Subcontractor Price"; ActualPrice: Record "Subcontractor Price")
    begin
        if (ActualPrice."Vendor No." <> ExpectedStandardPrice."Vendor No.") or
           (ActualPrice."Item No." <> ExpectedStandardPrice."Item No.") or
           (ActualPrice."Work Center No." <> ExpectedStandardPrice."Work Center No.") or
           (ActualPrice."Variant Code" <> ExpectedStandardPrice."Variant Code") or
           (ActualPrice."Standard Task Code" <> ExpectedStandardPrice."Standard Task Code") or
           (ActualPrice."Starting Date" <> ExpectedStandardPrice."Starting Date") or
           (ActualPrice."Unit of Measure Code" <> ExpectedStandardPrice."Unit of Measure Code") or
           (ActualPrice."Minimum Quantity" <> ExpectedStandardPrice."Minimum Quantity") or
           (ActualPrice."Currency Code" <> ExpectedStandardPrice."Currency Code") or
           (ActualPrice."Ending Date" <> ExpectedStandardPrice."Ending Date") or
           (ActualPrice."Direct Unit Cost" <> ExpectedStandardPrice."Direct Unit Cost") or
           (ActualPrice."Minimum Amount" <> ExpectedStandardPrice."Minimum Amount")
        then
            Error(ProtectedPriceFieldsChangedErr, ExpectedStandardPrice.RecordId());
    end;

    local procedure AllowPriceCustomFieldMapping(ExpectedPrice: Record "Subcontractor Price")
    var
        PriceRef: RecordRef;
        PriceField: FieldRef;
        FieldIndex: Integer;
    begin
        PriceRef.GetTable(ExpectedPrice);
        for FieldIndex := 1 to PriceRef.FieldCount() do begin
            PriceField := PriceRef.FieldIndex(FieldIndex);
            if (PriceField.Class = FieldClass::Normal) and (PriceField.Number < 2000000000) then
                // Only extension fields on this original legacy-owned key may be mapped by the event.
                case PriceField.Number of
                    ExpectedPrice.FieldNo("Vendor No."), ExpectedPrice.FieldNo("Item No."),
                    ExpectedPrice.FieldNo("Work Center No."), ExpectedPrice.FieldNo("Variant Code"),
                    ExpectedPrice.FieldNo("Standard Task Code"), ExpectedPrice.FieldNo("Starting Date"),
                    ExpectedPrice.FieldNo("Unit of Measure Code"), ExpectedPrice.FieldNo("Minimum Quantity"),
                    ExpectedPrice.FieldNo("Currency Code"), ExpectedPrice.FieldNo("Ending Date"),
                    ExpectedPrice.FieldNo("Direct Unit Cost"), ExpectedPrice.FieldNo("Minimum Amount"):
                        ;
                    else
                        begin
                            FieldDispositions.Set(DispositionKey(ExpectedPrice, PriceField.Number), MappedTok);
                            PriceCustomFieldKeys.Set(DispositionKey(ExpectedPrice, PriceField.Number), true);
                        end;
                end;
        end;
    end;

    internal procedure ConfirmDisableLegacySubcontracting()
    begin
        if not Confirm(DisableLegacySubcontractingQst, false) then
            Error(CanceledByUserErr);
    end;

    local procedure LockTables()
    var
        ShipmentHeader: Record "Transfer Shipment Header";
        ReceiptHeader: Record "Transfer Receipt Header";
        Item: Record Item;
        StockkeepingUnit: Record "Stockkeeping Unit";
        Family: Record Family;
        FamilyLine: Record "Family Line";
        ProductionBOMHeader: Record "Production BOM Header";
        ProductionBOMVersion: Record "Production BOM Version";
        ProductionBOMLine: Record "Production BOM Line";
        TransferLine: Record "Transfer Line";
        PurchaseLine: Record "Purchase Line";
        TransferHeader: Record "Transfer Header";
        ProdOrderComponent: Record "Prod. Order Component";
        ProdOrderLine: Record "Prod. Order Line";
        ProdOrderRoutingLine: Record "Prod. Order Routing Line";
        RoutingHeader: Record "Routing Header";
        RoutingVersion: Record "Routing Version";
        RoutingLine: Record "Routing Line";
        WorkCenter: Record "Work Center";
        Vendor: Record Vendor;
        PurchaseHeader: Record "Purchase Header";
        Location: Record Location;
#pragma warning disable AL0432
        LegacySubcontractorPrice: Record "Subcontractor Prices";
#pragma warning restore AL0432
        SubcontractorPrice: Record "Subcontractor Price";
        ManufacturingSetup: Record "Manufacturing Setup";
        PlanningComponent: Record "Planning Component";
        PlanningRoutingLine: Record "Planning Routing Line";
        ItemJournalLine: Record "Item Journal Line";
        RequisitionLine: Record "Requisition Line";
        ItemLedgerEntry: Record "Item Ledger Entry";
        CapacityLedgerEntry: Record "Capacity Ledger Entry";
        ValueEntry: Record "Value Entry";
        ReservationEntry: Record "Reservation Entry";
        NativeWIPEntry: Record "Subcontractor WIP Ledger Entry";
        WIPCapture: Codeunit "IT Subc. WIP Capture";
    begin
        // Keep source reads stable through conversion and verification, including reads made by VersionManagement.
        ManufacturingSetup.LockTable();
        ManufacturingSetup.Get();
        if not ManufacturingSetup."Legacy Subcontracting" then
            Error(LegacyDisabledErr);
        WIPCapture.LockSources();
        Item.LockTable();
        StockkeepingUnit.LockTable();
        Family.LockTable();
        FamilyLine.LockTable();
        ProductionBOMHeader.LockTable();
        ProductionBOMVersion.LockTable();
        RoutingHeader.LockTable();
        RoutingVersion.LockTable();
        WorkCenter.LockTable();
        ProdOrderLine.LockTable();
        TransferLine.LockTable();
        ProductionBOMLine.LockTable();
        PurchaseLine.LockTable();
        TransferHeader.LockTable();
        ShipmentHeader.LockTable();
        ReceiptHeader.LockTable();
        ProdOrderComponent.LockTable();
        ProdOrderRoutingLine.LockTable();
        RoutingLine.LockTable();
        Vendor.LockTable();
        PurchaseHeader.LockTable();
        Location.LockTable();
        LegacySubcontractorPrice.LockTable();
        SubcontractorPrice.LockTable();
        PlanningComponent.LockTable();
        PlanningRoutingLine.LockTable();
        ItemJournalLine.LockTable();
        RequisitionLine.LockTable();
        ItemLedgerEntry.LockTable();
        CapacityLedgerEntry.LockTable();
        ValueEntry.LockTable();
        ReservationEntry.LockTable();
        NativeWIPEntry.LockTable();
    end;

    local procedure GetSubcPurchaseLineType(PurchaseLine: Record "Purchase Line"): Enum "Subc. Purchase Line Type"
    begin
        exit(GetSubcPurchaseLineType(PurchaseLine, Format(PurchaseLine.RecordId)));
    end;

    local procedure GetSubcPurchaseLineType(PurchaseLine: Record "Purchase Line"; OriginalKey: Text): Enum "Subc. Purchase Line Type"
    var
        ProdOrderRoutingLine: Record "Prod. Order Routing Line";
        ProdOrderLine: Record "Prod. Order Line";
        SubcPurchaseLineType: Enum "Subc. Purchase Line Type";
        MatchingOperations: Integer;
        NextOperationNo: Code[30];
    begin
        ProdOrderRoutingLine.SetFilter(Status, '%1|%2', "Production Order Status"::Released, "Production Order Status"::Finished);
        ProdOrderRoutingLine.SetRange("Prod. Order No.", PurchaseLine."Prod. Order No.");
        ProdOrderRoutingLine.SetRange("Routing Reference No.", PurchaseLine."Routing Reference No.");
        ProdOrderRoutingLine.SetRange("Routing No.", PurchaseLine."Routing No.");
        ProdOrderRoutingLine.SetRange("Operation No.", PurchaseLine."Operation No.");
        if ProdOrderRoutingLine.FindSet() then
            repeat
                if ProdOrderLine.Get(ProdOrderRoutingLine.Status, PurchaseLine."Prod. Order No.", PurchaseLine."Prod. Order Line No.") then
                    if (ProdOrderLine."Routing Reference No." = PurchaseLine."Routing Reference No.") and
                       (ProdOrderLine."Routing No." = PurchaseLine."Routing No.")
                    then begin
                        MatchingOperations += 1;
                        NextOperationNo := ProdOrderRoutingLine."Next Operation No.";
                    end;
            until ProdOrderRoutingLine.Next() = 0;
        if MatchingOperations <> 1 then
            Error(HistoricalClassificationErr, OriginalKey);
        if NextOperationNo = '' then
            exit(SubcPurchaseLineType::LastOperation);

        exit(SubcPurchaseLineType::NotLastOperation);
    end;

    local procedure StartProgressPhase(CurrentPhase: Text; ProgressEntity: Text; TotalPhaseRecords: Integer)
    begin
        if not UIAllowed then
            exit;
        CurrentProgressEntity := ProgressEntity;
        TotalProgressRecords := TotalPhaseRecords;
        ProcessedProgressRecords := 0;
        MigrationProgressDialog.Update(1, CurrentPhase);
        MigrationProgressDialog.Update(
            2,
            StrSubstNo(
                PhaseProgressLbl,
                CurrentProgressEntity,
                ProcessedProgressRecords,
                TotalProgressRecords,
                GetPhaseProgressPercent(ProcessedProgressRecords, TotalProgressRecords),
                PercentageTok));
    end;

    local procedure UpdateProgressPhase()
    begin
        if not UIAllowed then
            exit;
        ProcessedProgressRecords += 1;
        MigrationProgressDialog.Update(
            2,
            StrSubstNo(
                PhaseProgressLbl,
                CurrentProgressEntity,
                ProcessedProgressRecords,
                TotalProgressRecords,
                GetPhaseProgressPercent(ProcessedProgressRecords, TotalProgressRecords),
                PercentageTok));
    end;

    local procedure GetPhaseProgressPercent(ProcessedRecords: Integer; TotalRecords: Integer): Integer
    begin
        if TotalRecords = 0 then
            exit(100);
        exit(Round(ProcessedRecords / TotalRecords * 100, 1));
    end;

    local procedure SetTransferLineMigrationFilters(var TransferLine: Record "Transfer Line")
    begin
        // Per-field dispositions select legacy-owned rows, including production-only history.
        TransferLine.Reset();
    end;

    local procedure SetPurchaseLineMigrationFilters(var PurchaseLine: Record "Purchase Line")
    begin
        PurchaseLine.SetRange("Document Type", PurchaseLine."Document Type"::Order);
        PurchaseLine.SetFilter("Prod. Order No.", '<>%1', '');
        PurchaseLine.SetFilter("Operation No.", '<>%1', '');
    end;

    local procedure SetProdOrderComponentMigrationFilters(var ProdOrderComponent: Record "Prod. Order Component")
    begin
        // Capture preserves non-legacy rows, including valid Empty destination values.
        ProdOrderComponent.Reset();
    end;

    local procedure SetProductionBOMLineSupplyMethodFilters(var ProductionBOMLine: Record "Production BOM Line")
    begin
        ProductionBOMLine.SetRange(Type, ProductionBOMLine.Type::Item);
        ProductionBOMLine.SetFilter("Routing Link Code", '<>%1', '');
    end;

    local procedure SetProdOrderComponentSupplyMethodFilters(var ProdOrderComponent: Record "Prod. Order Component")
    begin
        ProdOrderComponent.SetFilter("Routing Link Code", '<>%1', '');
    end;

    local procedure SetProdOrderRoutingLineMigrationFilters(var ProdOrderRoutingLine: Record "Prod. Order Routing Line")
    begin
        ProdOrderRoutingLine.SetRange("WIP Item", true);
    end;

    local procedure SetRoutingLineMigrationFilters(var RoutingLine: Record "Routing Line")
    begin
        RoutingLine.SetRange("WIP Item", true);
    end;

    local procedure SetVendorMigrationFilters(var Vendor: Record Vendor)
    begin
        Vendor.Reset();
    end;

    local procedure SetPurchaseHeaderMigrationFilters(var PurchaseHeader: Record "Purchase Header")
    begin
        PurchaseHeader.Reset();
    end;

    local procedure IsLegacyVendor(Vendor: Record Vendor): Boolean
    var
        WorkCenter: Record "Work Center";
    begin
        if Vendor."Subcontracting Location Code" <> '' then
            exit(true);
        WorkCenter.SetRange("Subcontractor No.", Vendor."No.");
        exit(not WorkCenter.IsEmpty());
    end;

    local procedure IsLegacyPurchaseHeader(PurchaseHeader: Record "Purchase Header"): Boolean
    var
        TempPurchaseLine: Record "Purchase Line" temporary;
    begin
        if PurchaseHeader."Subcontracting Location Code" <> '' then
            exit(true);
        if PurchaseHeader."Document Type" <> PurchaseHeader."Document Type"::Order then
            exit(false);
        TempPurchaseLine.Copy(TempOriginalPurchaseLine, true);
        TempPurchaseLine.SetRange("Document Type", PurchaseHeader."Document Type");
        TempPurchaseLine.SetRange("Document No.", PurchaseHeader."No.");
        TempPurchaseLine.SetFilter("Prod. Order No.", '<>%1', '');
        TempPurchaseLine.SetFilter("Operation No.", '<>%1', '');
        if TempPurchaseLine.FindSet() then
            repeat
                if HasLegacyPurchaseEvidence(TempPurchaseLine) then
                    exit(true);
            until TempPurchaseLine.Next() = 0;
        exit(false);
    end;

    [ErrorBehavior(ErrorBehavior::Collect)]
    internal procedure CheckSubcontractingLocations()
    var
        Vendor: Record Vendor;
        PurchaseHeader: Record "Purchase Header";
        Location: Record Location;
        LegacySubcontractingLocations: Dictionary of [Code[10], Boolean];
        VendorSubcontractingLocations: Dictionary of [Code[10], Boolean];
        PurchaseHeaderSubcontractingLocations: Dictionary of [Code[10], Boolean];
        LocationCode: Code[10];
        UnsupportedWarehouseSettings: Text;
        CollectedErrors: List of [ErrorInfo];
        CollectedError: ErrorInfo;
        LocationError: ErrorInfo;
        BlockingError: ErrorInfo;
        BlockingErrorTextBuilder: TextBuilder;
    begin
        SetVendorMigrationFilters(Vendor);
        Vendor.SetLoadFields("Subcontracting Location Code");
        if Vendor.FindSet() then
            repeat
                AddLegacySubcontractingLocation(LegacySubcontractingLocations, Vendor."Subcontracting Location Code");
                AddLegacySubcontractingLocation(VendorSubcontractingLocations, Vendor."Subcontracting Location Code");
            until Vendor.Next() = 0;

        SetPurchaseHeaderMigrationFilters(PurchaseHeader);
        PurchaseHeader.SetLoadFields("Subcontracting Location Code");
        if PurchaseHeader.FindSet() then
            repeat
                AddLegacySubcontractingLocation(LegacySubcontractingLocations, PurchaseHeader."Subcontracting Location Code");
                AddLegacySubcontractingLocation(PurchaseHeaderSubcontractingLocations, PurchaseHeader."Subcontracting Location Code");
            until PurchaseHeader.Next() = 0;

        Location.SetLoadFields(
            "Bin Mandatory",
            "Require Pick",
            "Require Put-away",
            "Require Receive",
            "Require Shipment",
            "Use As In-Transit");
        foreach LocationCode in LegacySubcontractingLocations.Keys() do
            if not Location.Get(LocationCode) then begin
                Clear(LocationError);
                LocationError.Message := StrSubstNo(MissingSubcontractingLocationErr, LocationCode);
                LocationError.DataClassification := DataClassification::CustomerContent;
                LocationError.Collectible := true;
                Error(LocationError);
            end else begin
                UnsupportedWarehouseSettings :=
                    GetUnsupportedWarehouseSettings(
                        Location,
                        VendorSubcontractingLocations.ContainsKey(LocationCode),
                        PurchaseHeaderSubcontractingLocations.ContainsKey(LocationCode));
                if UnsupportedWarehouseSettings <> '' then begin
                    Clear(LocationError);
                    LocationError.Message := StrSubstNo(UnsupportedSubcontractingLocationErr, Location.Code, UnsupportedWarehouseSettings);
                    LocationError.DataClassification := DataClassification::CustomerContent;
                    LocationError.Collectible := true;
                    Error(LocationError);
                end;
            end;

        if HasCollectedErrors() then begin
            CollectedErrors := GetCollectedErrors(true);
            foreach CollectedError in CollectedErrors do
                BlockingErrorTextBuilder.AppendLine(CollectedError.Message());
            BlockingError.Message := StrSubstNo(SubcontractingLocationsBlockedErr, BlockingErrorTextBuilder.ToText());
            BlockingError.DataClassification := DataClassification::CustomerContent;
            BlockingError.ErrorType := ErrorType::Client;
            BlockingError.Collectible := false;
            Error(BlockingError);
        end;
    end;

    local procedure AddLegacySubcontractingLocation(var LegacySubcontractingLocations: Dictionary of [Code[10], Boolean]; LocationCode: Code[10])
    begin
        if LocationCode = '' then
            exit;
        if not LegacySubcontractingLocations.ContainsKey(LocationCode) then
            LegacySubcontractingLocations.Add(LocationCode, true);
    end;

    local procedure GetUnsupportedWarehouseSettings(Location: Record Location; IsVendorLocation: Boolean; IsPurchaseHeaderLocation: Boolean): Text
    var
        UnsupportedWarehouseSettings: Text;
    begin
        // Vendor."Subc. Location Code" rejects all warehouse handling settings below (SubcVendor.TableExt.al).
        // "Purchase Header"."Subc. Location Code" only rejects Bin Mandatory (SubcPurchaseHeader.TableExt.al).
        // Apply the vendor's stricter rule set whenever the location is used as a vendor subcontracting location,
        // even if the same location is also used on a purchase header.
        if IsVendorLocation then begin
            AddUnsupportedWarehouseSetting(UnsupportedWarehouseSettings, Location."Bin Mandatory", Location.FieldCaption("Bin Mandatory"));
            AddUnsupportedWarehouseSetting(UnsupportedWarehouseSettings, Location."Require Pick", Location.FieldCaption("Require Pick"));
            AddUnsupportedWarehouseSetting(UnsupportedWarehouseSettings, Location."Require Put-away", Location.FieldCaption("Require Put-away"));
            AddUnsupportedWarehouseSetting(UnsupportedWarehouseSettings, Location."Require Receive", Location.FieldCaption("Require Receive"));
            AddUnsupportedWarehouseSetting(UnsupportedWarehouseSettings, Location."Require Shipment", Location.FieldCaption("Require Shipment"));
        end else
            if IsPurchaseHeaderLocation then
                AddUnsupportedWarehouseSetting(UnsupportedWarehouseSettings, Location."Bin Mandatory", Location.FieldCaption("Bin Mandatory"));

        // Both target fields' table relations exclude in-transit locations.
        AddUnsupportedWarehouseSetting(UnsupportedWarehouseSettings, Location."Use As In-Transit", Location.FieldCaption("Use As In-Transit"));
        exit(UnsupportedWarehouseSettings);
    end;

    local procedure AddUnsupportedWarehouseSetting(var UnsupportedWarehouseSettings: Text; IsEnabled: Boolean; WarehouseSettingCaption: Text)
    begin
        if not IsEnabled then
            exit;

        if UnsupportedWarehouseSettings <> '' then
            UnsupportedWarehouseSettings += ', ';
        UnsupportedWarehouseSettings += WarehouseSettingCaption;
    end;

    local procedure PrepareMigration()
    var
        ManufacturingSetup: Record "Manufacturing Setup";
        LegacySubcFeatureHandler: Codeunit "Legacy Subc. Feature Handler";
    begin
        ClearMigrationExpectations();
        LockTables();
        ManufacturingSetup.Get();
        if not ManufacturingSetup."Legacy Subcontracting" then
            Error(LegacyDisabledErr);
        LegacySubcFeatureHandler.AssertCanDisableLegacySubcontracting();
        CaptureMigrationExpectations();
        ExpectationsCaptured := true;
    end;

    local procedure BeginScopedCapture(): Boolean
    begin
        if ExpectationsCaptured then
            exit(false);
        PrepareMigration();
        // Standalone helpers own one capture only; a caught error must force the next helper to recapture.
        ExpectationsCaptured := false;
        exit(true);
    end;

    local procedure EndScopedCapture(OwnCapture: Boolean; Expected: Variant; OnlyFieldNo: Integer)
    begin
        if not OwnCapture then
            exit;
        VerifyExpectedRecords(Expected, OnlyFieldNo);
        VerifyProtectedLedgerState();
        ClearMigrationExpectations();
    end;

    local procedure CaptureMigrationExpectations()
    var
        Vendor: Record Vendor;
        TransferLine: Record "Transfer Line";
        TransferHeader: Record "Transfer Header";
        ProductionBOMLine: Record "Production BOM Line";
        ProdOrderComponent: Record "Prod. Order Component";
        ProdOrderRoutingLine: Record "Prod. Order Routing Line";
        RoutingLine: Record "Routing Line";
        PlanningComponent: Record "Planning Component";
        PlanningRoutingLine: Record "Planning Routing Line";
        PlannedComponent: Record "Planning Component";
        SubcontractorPrice: Record "Subcontractor Price";
        LegacyPrice: Record "Subcontractor Prices";
        ItemLedgerEntry: Record "Item Ledger Entry";
        CapacityLedgerEntry: Record "Capacity Ledger Entry";
        ComponentSupplyMethod: Enum "Component Supply Method";
        ExpectedLocation: Code[10];
        ExpectedBin: Code[20];
    begin
        Clear(WorkCenterSupplyMethods);
        Clear(InventoryItems);
        Clear(ItemRoutingNos);
        Clear(FamilyRoutingNos);
        CaptureProtectedLedgerState();
        CaptureTransientLines();
        if ItemLedgerEntry.FindSet() then
            repeat
                TempOriginalItemLedger := ItemLedgerEntry;
                TempOriginalItemLedger.Insert(false, true);
                TempExpectedItemLedger := ItemLedgerEntry;
                RegisterPreservedFields(ItemLedgerEntry);
                if IsLegacyItemLedgerEntry(ItemLedgerEntry) then begin
                    TempExpectedItemLedger."Subc. Purch. Order No." := ItemLedgerEntry."Subcontr. Purch. Order No.";
                    TempExpectedItemLedger."Subc. Purch. Order Line No." := ItemLedgerEntry."Subcontr. Purch. Order Line";
                    TempExpectedItemLedger."Subc. Prod. Order No." := ItemLedgerEntry."Prod. Order No.";
                    TempExpectedItemLedger."Subc. Prod. Order Line No." := ItemLedgerEntry."Prod. Order Line No.";
                    MarkMapped(ItemLedgerEntry, ItemLedgerEntry.FieldNo("Subc. Purch. Order No."));
                    MarkMapped(ItemLedgerEntry, ItemLedgerEntry.FieldNo("Subc. Purch. Order Line No."));
                    MarkMapped(ItemLedgerEntry, ItemLedgerEntry.FieldNo("Subc. Prod. Order No."));
                    MarkMapped(ItemLedgerEntry, ItemLedgerEntry.FieldNo("Subc. Prod. Order Line No."));
                end;
                TempExpectedItemLedger.Insert(false, true);
            until ItemLedgerEntry.Next() = 0;
        if CapacityLedgerEntry.FindSet() then
            repeat
                TempOriginalCapacityLedger := CapacityLedgerEntry;
                TempOriginalCapacityLedger.Insert(false, true);
                TempExpectedCapacityLedger := CapacityLedgerEntry;
                RegisterPreservedFields(CapacityLedgerEntry);
                if IsLegacyCapacityLedgerEntry(CapacityLedgerEntry) then begin
                    TempExpectedCapacityLedger."Subc. Subcontractor No." := CapacityLedgerEntry."Subcontractor No.";
                    TempExpectedCapacityLedger."Subc. Purch. Order No." := CapacityLedgerEntry."Subcontr. Purch. Order No.";
                    TempExpectedCapacityLedger."Subc. Purch. Order Line No." := CapacityLedgerEntry."Subcontr. Purch. Order Line";
                    MarkMapped(CapacityLedgerEntry, CapacityLedgerEntry.FieldNo("Subc. Subcontractor No."));
                    MarkMapped(CapacityLedgerEntry, CapacityLedgerEntry.FieldNo("Subc. Purch. Order No."));
                    MarkMapped(CapacityLedgerEntry, CapacityLedgerEntry.FieldNo("Subc. Purch. Order Line No."));
                end;
                TempExpectedCapacityLedger.Insert(false, true);
            until CapacityLedgerEntry.Next() = 0;
        if Vendor.FindSet() then
            repeat
                TempOriginalVendor := Vendor;
                TempOriginalVendor.Insert(false, true);
                TempExpectedVendor := Vendor;
                RegisterPreservedFields(Vendor);
                if IsLegacyVendor(Vendor) then begin
                    TempExpectedVendor."Subc. Location Code" := Vendor."Subcontracting Location Code";
                    MarkMapped(Vendor, Vendor.FieldNo("Subc. Location Code"));
                end;
                TempExpectedVendor.Insert(false, true);
            until Vendor.Next() = 0;
        if TransferLine.FindSet() then
            repeat
                TempOriginalTransferLine := TransferLine;
                TempOriginalTransferLine.Insert(false, true);
                TempExpectedTransferLine := TransferLine;
                RegisterPreservedFields(TransferLine);
                if IsLegacyTransferLine(TransferLine) then begin
                    TempExpectedTransferLine."Subc. Purch. Order No." := TransferLine."Subcontr. Purch. Order No.";
                    TempExpectedTransferLine."Subc. Purch. Order Line No." := TransferLine."Subcontr. Purch. Order Line";
                    TempExpectedTransferLine."Subc. Prod. Order No." := TransferLine."Prod. Order No.";
                    TempExpectedTransferLine."Subc. Prod. Order Line No." := TransferLine."Prod. Order Line No.";
                    TempExpectedTransferLine."Subc. Prod. Ord. Comp Line No." := TransferLine."Prod. Order Comp. Line No.";
                    TempExpectedTransferLine."Subc. Routing No." := TransferLine."Routing No.";
                    TempExpectedTransferLine."Subc. Routing Reference No." := TransferLine."Routing Reference No.";
                    TempExpectedTransferLine."Subc. Work Center No." := TransferLine."Work Center No.";
                    TempExpectedTransferLine."Subc. Operation No." := TransferLine."Operation No.";
                    TempExpectedTransferLine."Subc. Return Order" := TransferLine."Return Order";
                    TempExpectedTransferLine."Transfer WIP Item" := TransferLine."WIP Item";
                    MarkMapped(TransferLine, TransferLine.FieldNo("Subc. Purch. Order No."));
                    MarkMapped(TransferLine, TransferLine.FieldNo("Subc. Purch. Order Line No."));
                    MarkMapped(TransferLine, TransferLine.FieldNo("Subc. Prod. Order No."));
                    MarkMapped(TransferLine, TransferLine.FieldNo("Subc. Prod. Order Line No."));
                    MarkMapped(TransferLine, TransferLine.FieldNo("Subc. Prod. Ord. Comp Line No."));
                    MarkMapped(TransferLine, TransferLine.FieldNo("Subc. Routing No."));
                    MarkMapped(TransferLine, TransferLine.FieldNo("Subc. Routing Reference No."));
                    MarkMapped(TransferLine, TransferLine.FieldNo("Subc. Work Center No."));
                    MarkMapped(TransferLine, TransferLine.FieldNo("Subc. Operation No."));
                    MarkMapped(TransferLine, TransferLine.FieldNo("Subc. Return Order"));
                    MarkMapped(TransferLine, TransferLine.FieldNo("Transfer WIP Item"));
                end;
                TempExpectedTransferLine.Insert(false, true);
            until TransferLine.Next() = 0;
        if TransferHeader.FindSet() then
            repeat
                TempOriginalTransferHeader := TransferHeader;
                TempOriginalTransferHeader.Insert(false, true);
                TempExpectedTransferHeader := TransferHeader;
                RegisterPreservedFields(TransferHeader);
                CaptureTransferHeader(TransferHeader);
                TempExpectedTransferHeader.Insert(false, true);
            until TransferHeader.Next() = 0;
        CapturePostedTransfers();
        CapturePurchaseDocuments();
        CapturePurchaseArchives();
        if ProductionBOMLine.FindSet() then
            repeat
                TempOriginalBOM := ProductionBOMLine;
                TempOriginalBOM.Insert(false, true);
                TempExpectedBOM := ProductionBOMLine;
                RegisterPreservedFields(ProductionBOMLine);
                Clear(ComponentSupplyMethod);
                if (ProductionBOMLine.Type = ProductionBOMLine.Type::Item) and
                   (ProductionBOMLine."Routing Link Code" <> '')
                then
                    if TryGetProductionBOMLineSupplyMethod(ProductionBOMLine, ComponentSupplyMethod) then begin
                        TempExpectedBOM."Component Supply Method" := ComponentSupplyMethod;
                        MarkMapped(ProductionBOMLine, ProductionBOMLine.FieldNo("Component Supply Method"));
                    end;
                TempExpectedBOM.Insert(false, true);
            until ProductionBOMLine.Next() = 0;
        if ProdOrderComponent.FindSet() then
            repeat
                TempOriginalComponent := ProdOrderComponent;
                TempOriginalComponent.Insert(false, true);
                TempExpectedComponent := ProdOrderComponent;
                RegisterPreservedFields(ProdOrderComponent);
                if (ProdOrderComponent."Original Location" <> '') and
                   ((ProdOrderComponent."Subc. Orig. Bin Code" = '') or
                    (ProdOrderComponent."Subc. Original Location Code" = ProdOrderComponent."Original Location"))
                then begin
                    TempExpectedComponent."Subc. Original Location Code" := ProdOrderComponent."Original Location";
                    MarkMapped(ProdOrderComponent, ProdOrderComponent.FieldNo("Subc. Original Location Code"));
                end;
                if TryResolveExpectedProdOrderComponent(ProdOrderComponent, ComponentSupplyMethod, ExpectedLocation, ExpectedBin) then begin
                    TempExpectedComponent."Component Supply Method" := ComponentSupplyMethod;
                    TempExpectedComponent."Subc. Original Location Code" := ExpectedLocation;
                    MarkMapped(ProdOrderComponent, ProdOrderComponent.FieldNo("Component Supply Method"));
                    MarkMapped(ProdOrderComponent, ProdOrderComponent.FieldNo("Subc. Original Location Code"));
                end;
                TempExpectedComponent.Insert(false, true);
            until ProdOrderComponent.Next() = 0;
        if ProdOrderRoutingLine.FindSet() then
            repeat
                TempOriginalProdRouting := ProdOrderRoutingLine;
                TempOriginalProdRouting.Insert(false, true);
                TempExpectedProdRouting := ProdOrderRoutingLine;
                RegisterPreservedFields(ProdOrderRoutingLine);
                if ProdOrderRoutingLine."WIP Item" then begin
                    TempExpectedProdRouting."Transfer WIP Item" := ProdOrderRoutingLine."WIP Item";
                    MarkMapped(ProdOrderRoutingLine, ProdOrderRoutingLine.FieldNo("Transfer WIP Item"));
                end;
                TempExpectedProdRouting.Insert(false, true);
            until ProdOrderRoutingLine.Next() = 0;
        if RoutingLine.FindSet() then
            repeat
                TempOriginalRouting := RoutingLine;
                TempOriginalRouting.Insert(false, true);
                TempExpectedRouting := RoutingLine;
                RegisterPreservedFields(RoutingLine);
                if RoutingLine."WIP Item" then begin
                    TempExpectedRouting."Transfer WIP Item" := RoutingLine."WIP Item";
                    MarkMapped(RoutingLine, RoutingLine.FieldNo("Transfer WIP Item"));
                end;
                TempExpectedRouting.Insert(false, true);
            until RoutingLine.Next() = 0;
        if PlanningComponent.FindSet() then
            repeat
                TempOriginalPlanning := PlanningComponent;
                TempOriginalPlanning.Insert(false, true);
                TempExpectedPlanning := PlanningComponent;
                RegisterPreservedFields(PlanningComponent);
                if PlanningComponentRequiresLegacySemantics(PlanningComponent) then begin
                    if not TryPlanPlanningComponent(PlanningComponent, PlannedComponent, ComponentSupplyMethod) then begin
                        FieldDispositions.Set(DispositionKey(PlanningComponent, PlanningComponent.FieldNo("Component Supply Method")), RejectedTok);
                        Error(UnresolvedPlanningComponentErr,
                            PlanningComponent."Worksheet Template Name", PlanningComponent."Worksheet Batch Name",
                            PlanningComponent."Worksheet Line No.", PlanningComponent."Line No.",
                            PlanningComponent."Ref. Order No.", PlanningComponent."Ref. Order Line No.");
                    end;
                    // Resolving standard manufacturing relationships is not proof of legacy ownership.
                    if HasPlanningMappingAuthority(PlanningComponent) then begin
                        TempExpectedPlanning."Component Supply Method" := ComponentSupplyMethod;
                        MarkMapped(PlanningComponent, PlanningComponent.FieldNo("Component Supply Method"));
                        if PlanningComponent."Ref. Order Type" = PlanningComponent."Ref. Order Type"::"Prod. Order" then
                            if TempExpectedComponent.Get(PlanningComponent."Ref. Order Status", PlanningComponent."Ref. Order No.",
                                PlanningComponent."Ref. Order Line No.", PlanningComponent."Line No.")
                            then begin
                                // Production expectations were frozen earlier in this same read-only capture.
                                if not IsMapped(TempExpectedComponent, TempExpectedComponent.FieldNo("Component Supply Method")) then
                                    Error(UnresolvedPlanningComponentErr,
                                        PlanningComponent."Worksheet Template Name", PlanningComponent."Worksheet Batch Name",
                                        PlanningComponent."Worksheet Line No.", PlanningComponent."Line No.",
                                        PlanningComponent."Ref. Order No.", PlanningComponent."Ref. Order Line No.");
                                TempExpectedPlanning."Component Supply Method" := TempExpectedComponent."Component Supply Method";
                                TempExpectedPlanning."Orig. Location Code" := TempExpectedComponent."Subc. Original Location Code";
                                TempExpectedPlanning."Orig. Bin Code" := TempExpectedComponent."Subc. Orig. Bin Code";
                                if PlanningComponent."Orig. Bin Code" <> '' then
                                    TempExpectedPlanning."Orig. Bin Code" := PlannedComponent."Orig. Bin Code";
                                MarkMapped(PlanningComponent, PlanningComponent.FieldNo("Orig. Location Code"));
                                if PlanningComponent."Orig. Bin Code" = '' then
                                    MarkMapped(PlanningComponent, PlanningComponent.FieldNo("Orig. Bin Code"));
                            end;
                    end;
                end;
                TempExpectedPlanning.Insert(false, true);
            until PlanningComponent.Next() = 0;
        if PlanningRoutingLine.FindSet() then
            repeat
                TempOriginalPlanningRouting := PlanningRoutingLine;
                TempOriginalPlanningRouting.Insert(false, true);
                RegisterPreservedFields(PlanningRoutingLine);
                if PlanPlanningRoutingLine(PlanningRoutingLine, TempExpectedPlanningRouting) then
                    MarkMapped(PlanningRoutingLine, PlanningRoutingLine.FieldNo("Transfer WIP Item"));
                TempExpectedPlanningRouting.Insert(false, true);
            until PlanningRoutingLine.Next() = 0;
        if SubcontractorPrice.FindSet() then
            repeat
                TempOriginalPrice := SubcontractorPrice;
                TempOriginalPrice.Insert(false, true);
                TempExpectedPrice := SubcontractorPrice;
                TempExpectedPrice.Insert(false, true);
                RegisterPreservedFields(SubcontractorPrice);
            until SubcontractorPrice.Next() = 0;
        if LegacyPrice.FindSet() then
            repeat
                TempOriginalLegacyPrice := LegacyPrice;
                TempOriginalLegacyPrice.Insert(false, true);
                RegisterPreservedFields(LegacyPrice);
                CapturePriceExpectation(LegacyPrice);
            until LegacyPrice.Next() = 0;
    end;

    local procedure CaptureTransientLines()
    var
        Journal: Record "Item Journal Line";
        Requisition: Record "Requisition Line";
        MapOperation: Boolean;
    begin
        if Journal.FindSet() then
            repeat
                TempOriginalJournal := Journal;
                TempOriginalJournal.Insert(false, true);
                RegisterPreservedFields(Journal);
                if PlanItemJournalLine(Journal, TempExpectedJournal, MapOperation) then begin
                    MarkMapped(Journal, Journal.FieldNo("Subc. Purch. Order No."));
                    MarkMapped(Journal, Journal.FieldNo("Subc. Purch. Order Line No."));
                    MarkMapped(Journal, Journal.FieldNo("Subc. Prod. Order No."));
                    MarkMapped(Journal, Journal.FieldNo("Subc. Prod. Order Line No."));
                    if MapOperation then
                        MarkMapped(Journal, Journal.FieldNo("Subc. Operation No."));
                end;
                TempExpectedJournal.Insert(false, true);
            until Journal.Next() = 0;
        if Requisition.FindSet() then
            repeat
                TempOriginalRequisition := Requisition;
                TempOriginalRequisition.Insert(false, true);
                RegisterPreservedFields(Requisition);
                if PlanRequisitionLine(Requisition, TempExpectedRequisition) then begin
                    MarkMapped(Requisition, Requisition.FieldNo("Subc. Standard Task Code"));
                    MarkMapped(Requisition, Requisition.FieldNo("Base UM Qty/PL UM Qty"));
                    MarkMapped(Requisition, Requisition.FieldNo("PL UM Qty/Base UM Qty"));
                    MarkMapped(Requisition, Requisition.FieldNo("Subc. UoM for Pricelist"));
                    MarkMapped(Requisition, Requisition.FieldNo("Subc. Pricelist Cost"));
                end;
                TempExpectedRequisition.Insert(false, true);
            until Requisition.Next() = 0;
    end;

    local procedure CaptureProtectedLedgerState()
    var
        ValueEntry: Record "Value Entry";
        ReservationEntry: Record "Reservation Entry";
        NativeWIPEntry: Record "Subcontractor WIP Ledger Entry";
    begin
        // No migration phase writes these tables. A delete changes the count; any insert or
        // update gets a newer row version, even if it replaces a deleted row with the same key.
        ValueEntryCount := ValueEntry.Count();
        ReservationCount := ReservationEntry.Count();
        NativeWIPCount := NativeWIPEntry.Count();
        // Read the watermark after the counts have flushed any buffered inserts from the caller.
        ProtectedRowVersion := Database.LastUsedRowVersion();
    end;

    local procedure VerifyProtectedLedgerState()
    var
        ValueEntry: Record "Value Entry";
        ReservationEntry: Record "Reservation Entry";
        NativeWIPEntry: Record "Subcontractor WIP Ledger Entry";
    begin
        if ValueEntry.Count() <> ValueEntryCount then
            Error(MigrationVerificationFailedErr, ValueEntry.TableCaption(), ValueEntryCount, ValueEntry.Count());
        if ReservationEntry.Count() <> ReservationCount then
            Error(MigrationVerificationFailedErr, ReservationEntry.TableCaption(), ReservationCount, ReservationEntry.Count());
        if NativeWIPEntry.Count() <> NativeWIPCount then
            Error(MigrationVerificationFailedErr, NativeWIPEntry.TableCaption(), NativeWIPCount, NativeWIPEntry.Count());

        ValueEntry.SetFilter(SystemRowVersion, '>%1', ProtectedRowVersion);
        if ValueEntry.FindFirst() then
            Error(SnapshotMismatchErr, ValueEntry.RecordId, ValueEntry.FieldCaption(SystemRowVersion), PreservedTok);
        ReservationEntry.SetFilter(SystemRowVersion, '>%1', ProtectedRowVersion);
        if ReservationEntry.FindFirst() then
            Error(SnapshotMismatchErr, ReservationEntry.RecordId, ReservationEntry.FieldCaption(SystemRowVersion), PreservedTok);
        NativeWIPEntry.SetFilter(SystemRowVersion, '>%1', ProtectedRowVersion);
        if NativeWIPEntry.FindFirst() then
            Error(SnapshotMismatchErr, NativeWIPEntry.RecordId, NativeWIPEntry.FieldCaption(SystemRowVersion), PreservedTok);
    end;

    local procedure CapturePriceExpectation(LegacyPrice: Record "Subcontractor Prices")
    var
        Exists: Boolean;
    begin
        Exists := TempExpectedPrice.Get(LegacyPrice."Vendor No.", LegacyPrice."Item No.", LegacyPrice."Work Center No.",
            LegacyPrice."Variant Code", LegacyPrice."Standard Task Code", LegacyPrice."Start Date",
            LegacyPrice."Unit of Measure Code", LegacyPrice."Minimum Quantity", LegacyPrice."Currency Code");
        if not Exists then begin
            TempExpectedPrice.Init();
            TempExpectedPrice."Vendor No." := LegacyPrice."Vendor No.";
            TempExpectedPrice."Item No." := LegacyPrice."Item No.";
            TempExpectedPrice."Work Center No." := LegacyPrice."Work Center No.";
            TempExpectedPrice."Variant Code" := LegacyPrice."Variant Code";
            TempExpectedPrice."Standard Task Code" := LegacyPrice."Standard Task Code";
            TempExpectedPrice."Starting Date" := LegacyPrice."Start Date";
            TempExpectedPrice."Unit of Measure Code" := LegacyPrice."Unit of Measure Code";
            TempExpectedPrice."Minimum Quantity" := LegacyPrice."Minimum Quantity";
            TempExpectedPrice."Currency Code" := LegacyPrice."Currency Code";
            RegisterPreservedFields(TempExpectedPrice);
        end;
        TempExpectedPrice."Ending Date" := LegacyPrice."End Date";
        TempExpectedPrice."Direct Unit Cost" := LegacyPrice."Direct Unit Cost";
        TempExpectedPrice."Minimum Amount" := LegacyPrice."Minimum Amount";
        MarkMapped(TempExpectedPrice, TempExpectedPrice.FieldNo("Ending Date"));
        MarkMapped(TempExpectedPrice, TempExpectedPrice.FieldNo("Direct Unit Cost"));
        MarkMapped(TempExpectedPrice, TempExpectedPrice.FieldNo("Minimum Amount"));
        MarkMapped(TempExpectedPrice, TempExpectedPrice.FieldNo("Vendor No."));
        MarkMapped(TempExpectedPrice, TempExpectedPrice.FieldNo("Item No."));
        MarkMapped(TempExpectedPrice, TempExpectedPrice.FieldNo("Work Center No."));
        MarkMapped(TempExpectedPrice, TempExpectedPrice.FieldNo("Variant Code"));
        MarkMapped(TempExpectedPrice, TempExpectedPrice.FieldNo("Standard Task Code"));
        MarkMapped(TempExpectedPrice, TempExpectedPrice.FieldNo("Starting Date"));
        MarkMapped(TempExpectedPrice, TempExpectedPrice.FieldNo("Unit of Measure Code"));
        MarkMapped(TempExpectedPrice, TempExpectedPrice.FieldNo("Minimum Quantity"));
        MarkMapped(TempExpectedPrice, TempExpectedPrice.FieldNo("Currency Code"));
        AllowPriceCustomFieldMapping(TempExpectedPrice);
        if Exists then
            TempExpectedPrice.Modify()
        else
            TempExpectedPrice.Insert();
    end;

    local procedure IsLegacyTransferLine(Line: Record "Transfer Line"): Boolean
    begin
        exit((Line."Subcontr. Purch. Order No." <> '') or (Line."Subcontr. Purch. Order Line" <> 0) or
            (Line."Prod. Order No." <> '') or (Line."Prod. Order Line No." <> 0) or
            (Line."Prod. Order Comp. Line No." <> 0) or (Line."Routing No." <> '') or
            (Line."Routing Reference No." <> 0) or (Line."Work Center No." <> '') or
            (Line."Operation No." <> '') or Line."Return Order" or Line."WIP Item");
    end;

    local procedure IsLegacyShipment(Line: Record "Transfer Shipment Line"): Boolean
    begin
        exit((Line."Subcontr. Purch. Order No." <> '') or (Line."Subcontr. Purch. Order Line" <> 0) or
            (Line."Prod. Order No." <> '') or (Line."Prod. Order Line No." <> 0) or
            (Line."Prod. Order Comp. Line No." <> 0) or (Line."Routing No." <> '') or
            (Line."Routing Reference No." <> 0) or (Line."Work Center No." <> '') or
            (Line."Operation No." <> '') or Line."Return Order" or Line."WIP Item");
    end;

    local procedure IsLegacyReceipt(Line: Record "Transfer Receipt Line"): Boolean
    begin
        exit((Line."Subcontr. Purch. Order No." <> '') or (Line."Subcontr. Purch. Order Line" <> 0) or
            (Line."Prod. Order No." <> '') or (Line."Prod. Order Line No." <> 0) or
            (Line."Prod. Order Comp. Line No." <> 0) or Line."Return Order");
    end;

    local procedure CapturePostedTransfers()
    var
        Shipment: Record "Transfer Shipment Line";
        Receipt: Record "Transfer Receipt Line";
        ShipmentHeader: Record "Transfer Shipment Header";
        ReceiptHeader: Record "Transfer Receipt Header";
    begin
        if Shipment.FindSet() then
            repeat
                TempOriginalShipment := Shipment;
                TempOriginalShipment.Insert(false, true);
                TempExpectedShipment := Shipment;
                RegisterPreservedFields(Shipment);
                if IsLegacyShipment(Shipment) then begin
                    TempExpectedShipment."Subc. Purch. Order No." := Shipment."Subcontr. Purch. Order No.";
                    TempExpectedShipment."Subc. Purch. Order Line No." := Shipment."Subcontr. Purch. Order Line";
                    TempExpectedShipment."Subc. Prod. Order No." := Shipment."Prod. Order No.";
                    TempExpectedShipment."Subc. Prod. Order Line No." := Shipment."Prod. Order Line No.";
                    TempExpectedShipment."Subc. Prod. Ord. Comp Line No." := Shipment."Prod. Order Comp. Line No.";
                    TempExpectedShipment."Subc. Routing No." := Shipment."Routing No.";
                    TempExpectedShipment."Subc. Routing Reference No." := Shipment."Routing Reference No.";
                    TempExpectedShipment."Subc. Work Center No." := Shipment."Work Center No.";
                    TempExpectedShipment."Subc. Operation No." := Shipment."Operation No.";
                    TempExpectedShipment."Subc. Return Order" := Shipment."Return Order";
                    TempExpectedShipment."Transfer WIP Item" := Shipment."WIP Item";
                    MarkMapped(Shipment, Shipment.FieldNo("Subc. Purch. Order No."));
                    MarkMapped(Shipment, Shipment.FieldNo("Subc. Purch. Order Line No."));
                    MarkMapped(Shipment, Shipment.FieldNo("Subc. Prod. Order No."));
                    MarkMapped(Shipment, Shipment.FieldNo("Subc. Prod. Order Line No."));
                    MarkMapped(Shipment, Shipment.FieldNo("Subc. Prod. Ord. Comp Line No."));
                    MarkMapped(Shipment, Shipment.FieldNo("Subc. Routing No."));
                    MarkMapped(Shipment, Shipment.FieldNo("Subc. Routing Reference No."));
                    MarkMapped(Shipment, Shipment.FieldNo("Subc. Work Center No."));
                    MarkMapped(Shipment, Shipment.FieldNo("Subc. Operation No."));
                    MarkMapped(Shipment, Shipment.FieldNo("Subc. Return Order"));
                    MarkMapped(Shipment, Shipment.FieldNo("Transfer WIP Item"));
                end;
                TempExpectedShipment.Insert(false, true);
            until Shipment.Next() = 0;
        if Receipt.FindSet() then
            repeat
                TempOriginalReceipt := Receipt;
                TempOriginalReceipt.Insert(false, true);
                TempExpectedReceipt := Receipt;
                RegisterPreservedFields(Receipt);
                if IsLegacyReceipt(Receipt) then begin
                    TempExpectedReceipt."Subc. Purch. Order No." := Receipt."Subcontr. Purch. Order No.";
                    TempExpectedReceipt."Subc. Purch. Order Line No." := Receipt."Subcontr. Purch. Order Line";
                    TempExpectedReceipt."Subc. Prod. Order No." := Receipt."Prod. Order No.";
                    TempExpectedReceipt."Subc. Prod. Order Line No." := Receipt."Prod. Order Line No.";
                    TempExpectedReceipt."Subc. Prod. Ord. Comp Line No." := Receipt."Prod. Order Comp. Line No.";
                    TempExpectedReceipt."Subc. Return Order" := Receipt."Return Order";
                    MarkMapped(Receipt, Receipt.FieldNo("Subc. Purch. Order No."));
                    MarkMapped(Receipt, Receipt.FieldNo("Subc. Purch. Order Line No."));
                    MarkMapped(Receipt, Receipt.FieldNo("Subc. Prod. Order No."));
                    MarkMapped(Receipt, Receipt.FieldNo("Subc. Prod. Order Line No."));
                    MarkMapped(Receipt, Receipt.FieldNo("Subc. Prod. Ord. Comp Line No."));
                    MarkMapped(Receipt, Receipt.FieldNo("Subc. Return Order"));
                end;
                TempExpectedReceipt.Insert(false, true);
            until Receipt.Next() = 0;
        if ShipmentHeader.FindSet() then
            repeat
                TempOriginalShipmentHeader := ShipmentHeader;
                TempOriginalShipmentHeader.Insert(false, true);
                TempExpectedShipmentHeader := ShipmentHeader;
                RegisterPreservedFields(ShipmentHeader);
                CaptureShipmentHeader(ShipmentHeader);
                TempExpectedShipmentHeader.Insert(false, true);
            until ShipmentHeader.Next() = 0;
        if ReceiptHeader.FindSet() then
            repeat
                TempOriginalReceiptHeader := ReceiptHeader;
                TempOriginalReceiptHeader.Insert(false, true);
                TempExpectedReceiptHeader := ReceiptHeader;
                RegisterPreservedFields(ReceiptHeader);
                CaptureReceiptHeader(ReceiptHeader);
                TempExpectedReceiptHeader.Insert(false, true);
            until ReceiptHeader.Next() = 0;
    end;

    local procedure MergeHeaderEvidence(PurchaseNo: Code[20]; PurchaseLineNo: Integer; ReturnOrder: Boolean; var HasChild: Boolean; var ExpectedPurchaseNo: Code[20]; var ExpectedPurchaseLineNo: Integer; var ExpectedReturn: Boolean; var MixedPurchase: Boolean; var MixedLine: Boolean; var MixedReturn: Boolean)
    begin
        if not HasChild then begin
            ExpectedPurchaseNo := PurchaseNo;
            ExpectedPurchaseLineNo := PurchaseLineNo;
            ExpectedReturn := ReturnOrder;
            HasChild := true;
        end else begin
            MixedPurchase := MixedPurchase or (ExpectedPurchaseNo <> PurchaseNo);
            MixedLine := MixedLine or (ExpectedPurchaseLineNo <> PurchaseLineNo);
            MixedReturn := MixedReturn or (ExpectedReturn <> ReturnOrder);
        end;
    end;

    local procedure CaptureTransferHeader(Header: Record "Transfer Header")
    var
        TempLine: Record "Transfer Line" temporary;
        HasChild: Boolean;
        Legacy: Boolean;
        PurchaseNo: Code[20];
        PurchaseLineNo: Integer;
        ReturnOrder: Boolean;
        MixedPurchase: Boolean;
        MixedLine: Boolean;
        MixedReturn: Boolean;
    begin
        TempLine.Copy(TempOriginalTransferLine, true);
        TempLine.SetRange("Document No.", Header."No.");
        if TempLine.FindSet() then
            repeat
                Legacy := Legacy or IsLegacyTransferLine(TempLine);
                MergeHeaderEvidence(TempLine."Subcontr. Purch. Order No.", TempLine."Subcontr. Purch. Order Line", TempLine."Return Order",
                    HasChild, PurchaseNo, PurchaseLineNo, ReturnOrder, MixedPurchase, MixedLine, MixedReturn);
            until TempLine.Next() = 0;
        if not Legacy then
            exit;
        AssertActiveTransferMetadata(Header, MixedReturn, ReturnOrder, MixedPurchase);
        TempExpectedTransferHeader."Subc. Source Type" := "Transfer Source Type"::Subcontracting;
        TempExpectedTransferHeader."Subc. Return Order" := Header."Return Order";
        MarkMapped(Header, Header.FieldNo("Subc. Source Type"));
        MarkMapped(Header, Header.FieldNo("Subc. Return Order"));
        if Header."Source Type" = Header."Source Type"::Vendor then begin
            TempExpectedTransferHeader."Source ID" := Header."Source No.";
            MarkMapped(Header, Header.FieldNo("Source ID"));
        end;
        if MixedLine or (PurchaseNo = '') then
            PurchaseLineNo := 0;
        TempExpectedTransferHeader."Subcontr. Purch. Order No." := PurchaseNo;
        TempExpectedTransferHeader."Subcontr. PO Line No." := PurchaseLineNo;
        MarkMapped(Header, Header.FieldNo("Subcontr. Purch. Order No."));
        MarkMapped(Header, Header.FieldNo("Subcontr. PO Line No."));
    end;

    local procedure AssertActiveTransferMetadata(Header: Record "Transfer Header"; MixedReturn: Boolean; ReturnOrder: Boolean; MixedPurchase: Boolean)
    begin
        if MixedReturn or (ReturnOrder <> Header."Return Order") or MixedPurchase then
            Error(ActiveTransferErr, Header.RecordId);
    end;

    local procedure CheckActiveTransferMetadata()
    var
        Header: Record "Transfer Header";
        TempHeader: Record "Transfer Header" temporary;
        Line: Record "Transfer Line";
        DocumentNo: Code[20];
        MoreLines: Boolean;
        HasChild: Boolean;
        Legacy: Boolean;
        PurchaseNo: Code[20];
        PurchaseLineNo: Integer;
        ReturnOrder: Boolean;
        MixedPurchase: Boolean;
        MixedLine: Boolean;
        MixedReturn: Boolean;
    begin
        Header.SetLoadFields("No.", "Return Order");
        if not Header.FindSet() then
            exit;
        repeat
            TempHeader."No." := Header."No.";
            TempHeader."Return Order" := Header."Return Order";
            TempHeader.Insert(false);
        until Header.Next() = 0;

        Line.SetCurrentKey("Document No.", "Line No.");
        if not Line.FindSet() then
            exit;
        repeat
            DocumentNo := Line."Document No.";
            Clear(HasChild);
            Clear(Legacy);
            Clear(MixedPurchase);
            Clear(MixedLine);
            Clear(MixedReturn);
            repeat
                Legacy := Legacy or IsLegacyTransferLine(Line);
                MergeHeaderEvidence(Line."Subcontr. Purch. Order No.", Line."Subcontr. Purch. Order Line", Line."Return Order",
                    HasChild, PurchaseNo, PurchaseLineNo, ReturnOrder, MixedPurchase, MixedLine, MixedReturn);
                MoreLines := Line.Next() <> 0;
            until not MoreLines or (Line."Document No." <> DocumentNo);
            if Legacy and TempHeader.Get(DocumentNo) then
                AssertActiveTransferMetadata(TempHeader, MixedReturn, ReturnOrder, MixedPurchase);
        until not MoreLines;
    end;

    local procedure CaptureShipmentHeader(Header: Record "Transfer Shipment Header")
    var
        TempLine: Record "Transfer Shipment Line" temporary;
        HasChild: Boolean;
        Legacy: Boolean;
        PurchaseNo: Code[20];
        PurchaseLineNo: Integer;
        ReturnOrder: Boolean;
        MixedPurchase: Boolean;
        MixedLine: Boolean;
        MixedReturn: Boolean;
    begin
        TempLine.Copy(TempOriginalShipment, true);
        TempLine.SetRange("Document No.", Header."No.");
        if TempLine.FindSet() then
            repeat
                Legacy := Legacy or IsLegacyShipment(TempLine);
                MergeHeaderEvidence(TempLine."Subcontr. Purch. Order No.", TempLine."Subcontr. Purch. Order Line", TempLine."Return Order",
                    HasChild, PurchaseNo, PurchaseLineNo, ReturnOrder, MixedPurchase, MixedLine, MixedReturn);
            until TempLine.Next() = 0;
        if not Legacy then
            exit;
        TempExpectedShipmentHeader."Subc. Source Type" := "Transfer Source Type"::Subcontracting;
        MarkMapped(Header, Header.FieldNo("Subc. Source Type"));
        if not MixedReturn then begin
            TempExpectedShipmentHeader."Subc. Return Order" := ReturnOrder;
            MarkMapped(Header, Header.FieldNo("Subc. Return Order"));
        end;
        if Header."Source Type" = Header."Source Type"::Vendor then begin
            TempExpectedShipmentHeader."Source ID" := Header."Source No.";
            MarkMapped(Header, Header.FieldNo("Source ID"));
        end;
        if MixedPurchase then
            PurchaseNo := '';
        if MixedPurchase or MixedLine or (PurchaseNo = '') then
            PurchaseLineNo := 0;
        TempExpectedShipmentHeader."Subcontr. Purch. Order No." := PurchaseNo;
        TempExpectedShipmentHeader."Subcontr. PO Line No." := PurchaseLineNo;
        MarkMapped(Header, Header.FieldNo("Subcontr. Purch. Order No."));
        MarkMapped(Header, Header.FieldNo("Subcontr. PO Line No."));
    end;

    local procedure CaptureReceiptHeader(Header: Record "Transfer Receipt Header")
    var
        TempLine: Record "Transfer Receipt Line" temporary;
        HasChild: Boolean;
        Legacy: Boolean;
        PurchaseNo: Code[20];
        PurchaseLineNo: Integer;
        ReturnOrder: Boolean;
        MixedPurchase: Boolean;
        MixedLine: Boolean;
        MixedReturn: Boolean;
    begin
        TempLine.Copy(TempOriginalReceipt, true);
        TempLine.SetRange("Document No.", Header."No.");
        if TempLine.FindSet() then
            repeat
                Legacy := Legacy or IsLegacyReceipt(TempLine);
                MergeHeaderEvidence(TempLine."Subcontr. Purch. Order No.", TempLine."Subcontr. Purch. Order Line", TempLine."Return Order",
                    HasChild, PurchaseNo, PurchaseLineNo, ReturnOrder, MixedPurchase, MixedLine, MixedReturn);
            until TempLine.Next() = 0;
        if not Legacy then
            exit;
        TempExpectedReceiptHeader."Subc. Source Type" := "Transfer Source Type"::Subcontracting;
        MarkMapped(Header, Header.FieldNo("Subc. Source Type"));
        if not MixedReturn then begin
            TempExpectedReceiptHeader."Subc. Return Order" := ReturnOrder;
            MarkMapped(Header, Header.FieldNo("Subc. Return Order"));
        end;
        if Header."Source Type" = Header."Source Type"::Vendor then begin
            TempExpectedReceiptHeader."Source ID" := Header."Source No.";
            MarkMapped(Header, Header.FieldNo("Source ID"));
        end;
        if MixedPurchase then
            PurchaseNo := '';
        if MixedPurchase or MixedLine or (PurchaseNo = '') then
            PurchaseLineNo := 0;
        TempExpectedReceiptHeader."Subcontr. Purch. Order No." := PurchaseNo;
        TempExpectedReceiptHeader."Subcontr. PO Line No." := PurchaseLineNo;
        MarkMapped(Header, Header.FieldNo("Subcontr. Purch. Order No."));
        MarkMapped(Header, Header.FieldNo("Subcontr. PO Line No."));
    end;

    local procedure HasLegacyPurchaseEvidence(Source: Record "Purchase Line"): Boolean
    var
        WIPCapture: Codeunit "IT Subc. WIP Capture";
    begin
        exit(WIPCapture.HasLegacyPurchaseEvidence(Source, TempOriginalItemLedger, TempOriginalShipment, TempOriginalTransferLine));
    end;

    local procedure HasLegacyPurchaseEvidence(Source: Record "Purchase Line Archive"): Boolean
    var
        WIPCapture: Codeunit "IT Subc. WIP Capture";
    begin
        exit(WIPCapture.HasLegacyPurchaseEvidence(Source, TempOriginalItemLedger, TempOriginalShipment, TempOriginalTransferLine));
    end;

    local procedure CapturePurchaseDocuments()
    var
        PurchaseLine: Record "Purchase Line";
        PurchaseHeader: Record "Purchase Header";
    begin
        if PurchaseLine.FindSet() then
            repeat
                TempOriginalPurchaseLine := PurchaseLine;
                TempOriginalPurchaseLine.Insert(false, true);
                TempExpectedPurchaseLine := PurchaseLine;
                RegisterPreservedFields(PurchaseLine);
                if (PurchaseLine."Document Type" = PurchaseLine."Document Type"::Order) and
                   (PurchaseLine."Prod. Order No." <> '') and (PurchaseLine."Operation No." <> '') and
                   HasLegacyPurchaseEvidence(PurchaseLine)
                then begin
                    TempExpectedPurchaseLine."Subc. Purchase Line Type" := GetSubcPurchaseLineType(PurchaseLine);
                    TempExpectedPurchaseLine."Transfer WIP Item" := PurchaseLine."WIP Item";
                    MarkMapped(PurchaseLine, PurchaseLine.FieldNo("Subc. Purchase Line Type"));
                    MarkMapped(PurchaseLine, PurchaseLine.FieldNo("Transfer WIP Item"));
                end;
                TempExpectedPurchaseLine.Insert(false, true);
            until PurchaseLine.Next() = 0;
        if PurchaseHeader.FindSet() then
            repeat
                TempOriginalPurchaseHeader := PurchaseHeader;
                TempOriginalPurchaseHeader.Insert(false, true);
                TempExpectedPurchaseHeader := PurchaseHeader;
                RegisterPreservedFields(PurchaseHeader);
                if IsLegacyPurchaseHeader(PurchaseHeader) then begin
                    TempExpectedPurchaseHeader."Subc. Location Code" := PurchaseHeader."Subcontracting Location Code";
                    MarkMapped(PurchaseHeader, PurchaseHeader.FieldNo("Subc. Location Code"));
                end;
                TempExpectedPurchaseHeader.Insert(false, true);
            until PurchaseHeader.Next() = 0;
    end;

    local procedure CapturePurchaseArchives()
    var
        Line: Record "Purchase Line Archive";
        Header: Record "Purchase Header Archive";
        ClassificationSource: Record "Purchase Line";
        TempChild: Record "Purchase Line Archive" temporary;
        LegacyHeader: Boolean;
    begin
        if Line.FindSet() then
            repeat
                TempOriginalArchive := Line;
                TempOriginalArchive.Insert(false, true);
                TempExpectedArchive := Line;
                RegisterPreservedFields(Line);
                if (Line."Document Type" = Line."Document Type"::Order) and
                   (Line."Prod. Order No." <> '') and (Line."Operation No." <> '') and
                   HasLegacyPurchaseEvidence(Line)
                then begin
                    Clear(ClassificationSource);
                    ClassificationSource."Document No." := Line."Document No.";
                    ClassificationSource."Line No." := Line."Line No.";
                    ClassificationSource."Prod. Order No." := Line."Prod. Order No.";
                    ClassificationSource."Prod. Order Line No." := Line."Prod. Order Line No.";
                    ClassificationSource."Routing Reference No." := Line."Routing Reference No.";
                    ClassificationSource."Routing No." := Line."Routing No.";
                    ClassificationSource."Operation No." := Line."Operation No.";
                    TempExpectedArchive."Subc. Purchase Line Type" := GetSubcPurchaseLineType(ClassificationSource, Format(Line.RecordId));
                    TempExpectedArchive."Transfer WIP Item" := Line."WIP Item";
                    MarkMapped(Line, Line.FieldNo("Subc. Purchase Line Type"));
                    MarkMapped(Line, Line.FieldNo("Transfer WIP Item"));
                end;
                TempExpectedArchive.Insert(false, true);
            until Line.Next() = 0;
        TempChild.Copy(TempOriginalArchive, true);
        if Header.FindSet() then
            repeat
                TempOriginalArchiveHeader := Header;
                TempOriginalArchiveHeader.Insert(false, true);
                TempExpectedArchiveHeader := Header;
                RegisterPreservedFields(Header);
                LegacyHeader := Header."Subcontracting Location Code" <> '';
                if not LegacyHeader and (Header."Document Type" = Header."Document Type"::Order) then begin
                    TempChild.Reset();
                    TempChild.SetRange("Document Type", Header."Document Type");
                    TempChild.SetRange("Document No.", Header."No.");
                    TempChild.SetRange("Doc. No. Occurrence", Header."Doc. No. Occurrence");
                    TempChild.SetRange("Version No.", Header."Version No.");
                    TempChild.SetFilter("Prod. Order No.", '<>%1', '');
                    TempChild.SetFilter("Operation No.", '<>%1', '');
                    if TempChild.FindSet() then
                        repeat
                            if HasLegacyPurchaseEvidence(TempChild) then begin
                                LegacyHeader := true;
                                break;
                            end;
                        until TempChild.Next() = 0;
                end;
                if LegacyHeader then begin
                    TempExpectedArchiveHeader."Subc. Location Code" := Header."Subcontracting Location Code";
                    MarkMapped(Header, Header.FieldNo("Subc. Location Code"));
                end;
                TempExpectedArchiveHeader.Insert(false, true);
            until Header.Next() = 0;
    end;

    local procedure RegisterPreservedFields(Original: Variant)
    var
        OriginalRef: RecordRef;
        OriginalField: FieldRef;
        FieldIndex: Integer;
        OriginalSystemId: Guid;
    begin
        OriginalRef.GetTable(Original);
        if not OriginalRef.IsTemporary() then begin
            OriginalSystemId := OriginalRef.Field(OriginalRef.SystemIdNo()).Value;
            OriginalSystemIds.Set(SnapshotRecordKey(OriginalRef), OriginalSystemId);
        end;
        for FieldIndex := 1 to OriginalRef.FieldCount() do begin
            OriginalField := OriginalRef.FieldIndex(FieldIndex);
            if (OriginalField.Class = FieldClass::Normal) and (OriginalField.Number < 2000000000) then begin
                FieldDispositions.Set(DispositionKey(Original, OriginalField.Number), PreservedTok);
                if OriginalField.Type = FieldType::Blob then
                    if OriginalRef.IsTemporary() then
                        OriginalBlobValues.Set(DispositionKey(Original, OriginalField.Number), '')
                    else
                        OriginalBlobValues.Set(DispositionKey(Original, OriginalField.Number), ReadBlobValue(OriginalField));
            end;
        end;
    end;

    local procedure ReadBlobValue(BlobField: FieldRef): Text
    var
        TempBlob: Codeunit "Temp Blob";
        Base64Convert: Codeunit "Base64 Convert";
        BlobInStream: InStream;
    begin
        BlobField.CalcField();
        TempBlob.FromFieldRef(BlobField);
        TempBlob.CreateInStream(BlobInStream);
        exit(Base64Convert.ToBase64(BlobInStream));
    end;

    local procedure SnapshotFieldMatches(CurrentField: FieldRef; ExpectedField: FieldRef; SnapshotKey: Text): Boolean
    var
        OriginalBlobValue: Text;
    begin
        if ExpectedField.Type = FieldType::Blob then begin
            OriginalBlobValues.Get(SnapshotKey, OriginalBlobValue);
            exit(ReadBlobValue(CurrentField) = OriginalBlobValue);
        end;
        exit(Format(CurrentField.Value, 0, 9) = Format(ExpectedField.Value, 0, 9));
    end;

    local procedure MarkMapped(Original: Variant; FieldNo: Integer)
    begin
        FieldDispositions.Set(DispositionKey(Original, FieldNo), MappedTok);
    end;

    local procedure IsMapped(Original: Variant; FieldNo: Integer): Boolean
    var
        Disposition: Text;
    begin
        if not FieldDispositions.Get(DispositionKey(Original, FieldNo), Disposition) then
            exit(false);
        exit(Disposition = MappedTok);
    end;

    local procedure DispositionKey(Original: Variant; FieldNo: Integer): Text
    var
        OriginalRef: RecordRef;
    begin
        OriginalRef.GetTable(Original);
        exit(SnapshotRecordKey(OriginalRef) + '|' + Format(FieldNo, 0, 9));
    end;

    local procedure SnapshotRecordKey(SnapshotRef: RecordRef): Text
    begin
        exit(Format(SnapshotRef.Number, 0, 9) + '|' + Format(SnapshotRef.RecordId()));
    end;

    local procedure VerifyExpectedRecords(Expected: Variant; OnlyFieldNo: Integer)
    var
        ExpectedRef: RecordRef;
        CurrentRef: RecordRef;
        ExpectedField: FieldRef;
        CurrentField: FieldRef;
        Disposition: Text;
        FieldIndex: Integer;
        OriginalSystemId: Guid;
        CurrentSystemId: Guid;
    begin
        ExpectedRef.GetTable(Expected);
        ExpectedRef.Reset();
        CurrentRef.Open(ExpectedRef.Number);
        if CurrentRef.Count() <> ExpectedRef.Count() then
            Error(MigrationVerificationFailedErr, ExpectedRef.Caption, ExpectedRef.Count(), CurrentRef.Count());
        if ExpectedRef.FindSet() then
            repeat
                if not CurrentRef.Get(ExpectedRef.RecordId()) then
                    Error(SnapshotMissingErr, ExpectedRef.RecordId());
                if OriginalSystemIds.Get(SnapshotRecordKey(ExpectedRef), OriginalSystemId) then begin
                    CurrentSystemId := CurrentRef.Field(CurrentRef.SystemIdNo()).Value;
                    if CurrentSystemId <> OriginalSystemId then
                        Error(SnapshotMismatchErr, ExpectedRef.RecordId(), 'SystemId', PreservedTok);
                end;
                for FieldIndex := 1 to ExpectedRef.FieldCount() do begin
                    ExpectedField := ExpectedRef.FieldIndex(FieldIndex);
                    if (ExpectedField.Class = FieldClass::Normal) and (ExpectedField.Number < 2000000000) then begin
                        FieldDispositions.Get(SnapshotRecordKey(ExpectedRef) + '|' + Format(ExpectedField.Number, 0, 9), Disposition);
                        if (Disposition <> MappedTok) and (Disposition <> PreservedTok) then
                            Error(UnexpectedDispositionErr, ExpectedRef.RecordId(), ExpectedField.Name, Disposition);
                        if not PriceCustomFieldKeys.ContainsKey(SnapshotRecordKey(ExpectedRef) + '|' + Format(ExpectedField.Number, 0, 9)) and
                           ((OnlyFieldNo = 0) or (ExpectedField.Number = OnlyFieldNo) or (Disposition = PreservedTok))
                        then begin
                            CurrentField := CurrentRef.Field(ExpectedField.Number);
                            if not SnapshotFieldMatches(CurrentField, ExpectedField,
                                SnapshotRecordKey(ExpectedRef) + '|' + Format(ExpectedField.Number, 0, 9))
                            then
                                Error(SnapshotMismatchErr, ExpectedRef.RecordId(), ExpectedField.Name, Disposition);
                        end;
                    end;
                end;
            until ExpectedRef.Next() = 0;
        CurrentRef.Close();
    end;

    local procedure VerifyCapturedExpectations()
    begin
        VerifyProtectedLedgerState();
        VerifyExpectedRecords(TempExpectedShipment, 0);
        VerifyExpectedRecords(TempExpectedReceipt, 0);
        VerifyExpectedRecords(TempExpectedShipmentHeader, 0);
        VerifyExpectedRecords(TempExpectedReceiptHeader, 0);
        VerifyExpectedRecords(TempExpectedArchive, 0);
        VerifyExpectedRecords(TempExpectedArchiveHeader, 0);
        VerifyExpectedRecords(TempExpectedItemLedger, 0);
        VerifyExpectedRecords(TempExpectedCapacityLedger, 0);
        VerifyExpectedRecords(TempExpectedVendor, 0);
        VerifyExpectedRecords(TempExpectedPurchaseHeader, 0);
        VerifyExpectedRecords(TempExpectedPurchaseLine, 0);
        VerifyExpectedRecords(TempExpectedTransferLine, 0);
        VerifyExpectedRecords(TempExpectedTransferHeader, 0);
        VerifyExpectedRecords(TempExpectedBOM, 0);
        VerifyExpectedRecords(TempExpectedComponent, 0);
        VerifyExpectedRecords(TempExpectedProdRouting, 0);
        VerifyExpectedRecords(TempExpectedRouting, 0);
        VerifyExpectedRecords(TempExpectedPrice, 0);
        VerifyExpectedRecords(TempOriginalLegacyPrice, 0);
        VerifyExpectedRecords(TempExpectedJournal, 0);
        VerifyExpectedRecords(TempExpectedRequisition, 0);
        VerifyExpectedRecords(TempExpectedPlanning, 0);
        VerifyExpectedRecords(TempExpectedPlanningRouting, 0);
    end;

    local procedure ClearMigrationExpectations()
    begin
        Clear(ProtectedRowVersion);
        Clear(ValueEntryCount);
        Clear(ReservationCount);
        Clear(NativeWIPCount);
        Clear(PriceCustomFieldKeys);
        TempOriginalJournal.Reset();
        TempOriginalJournal.DeleteAll();
        TempExpectedJournal.Reset();
        TempExpectedJournal.DeleteAll();
        TempOriginalRequisition.Reset();
        TempOriginalRequisition.DeleteAll();
        TempExpectedRequisition.Reset();
        TempExpectedRequisition.DeleteAll();
        TempOriginalShipment.Reset();
        TempOriginalShipment.DeleteAll();
        TempExpectedShipment.Reset();
        TempExpectedShipment.DeleteAll();
        TempOriginalReceipt.Reset();
        TempOriginalReceipt.DeleteAll();
        TempExpectedReceipt.Reset();
        TempExpectedReceipt.DeleteAll();
        TempOriginalShipmentHeader.Reset();
        TempOriginalShipmentHeader.DeleteAll();
        TempExpectedShipmentHeader.Reset();
        TempExpectedShipmentHeader.DeleteAll();
        TempOriginalReceiptHeader.Reset();
        TempOriginalReceiptHeader.DeleteAll();
        TempExpectedReceiptHeader.Reset();
        TempExpectedReceiptHeader.DeleteAll();
        TempOriginalArchive.Reset();
        TempOriginalArchive.DeleteAll();
        TempExpectedArchive.Reset();
        TempExpectedArchive.DeleteAll();
        TempOriginalArchiveHeader.Reset();
        TempOriginalArchiveHeader.DeleteAll();
        TempExpectedArchiveHeader.Reset();
        TempExpectedArchiveHeader.DeleteAll();
        ExpectationsCaptured := false;
        Clear(FieldDispositions);
        Clear(TransientCounts);
        Clear(OriginalSystemIds);
        Clear(OriginalBlobValues);
        TempOriginalItemLedger.Reset();
        TempOriginalItemLedger.DeleteAll();
        TempExpectedItemLedger.Reset();
        TempExpectedItemLedger.DeleteAll();
        TempOriginalCapacityLedger.Reset();
        TempOriginalCapacityLedger.DeleteAll();
        TempExpectedCapacityLedger.Reset();
        TempExpectedCapacityLedger.DeleteAll();
        TempOriginalVendor.Reset();
        TempOriginalVendor.DeleteAll();
        TempExpectedVendor.Reset();
        TempExpectedVendor.DeleteAll();
        TempOriginalPurchaseHeader.Reset();
        TempOriginalPurchaseHeader.DeleteAll();
        TempExpectedPurchaseHeader.Reset();
        TempExpectedPurchaseHeader.DeleteAll();
        TempOriginalPurchaseLine.Reset();
        TempOriginalPurchaseLine.DeleteAll();
        TempExpectedPurchaseLine.Reset();
        TempExpectedPurchaseLine.DeleteAll();
        TempOriginalTransferLine.Reset();
        TempOriginalTransferLine.DeleteAll();
        TempExpectedTransferLine.Reset();
        TempExpectedTransferLine.DeleteAll();
        TempOriginalTransferHeader.Reset();
        TempOriginalTransferHeader.DeleteAll();
        TempExpectedTransferHeader.Reset();
        TempExpectedTransferHeader.DeleteAll();
        TempOriginalBOM.Reset();
        TempOriginalBOM.DeleteAll();
        TempExpectedBOM.Reset();
        TempExpectedBOM.DeleteAll();
        TempOriginalComponent.Reset();
        TempOriginalComponent.DeleteAll();
        TempExpectedComponent.Reset();
        TempExpectedComponent.DeleteAll();
        TempOriginalProdRouting.Reset();
        TempOriginalProdRouting.DeleteAll();
        TempExpectedProdRouting.Reset();
        TempExpectedProdRouting.DeleteAll();
        TempOriginalRouting.Reset();
        TempOriginalRouting.DeleteAll();
        TempExpectedRouting.Reset();
        TempExpectedRouting.DeleteAll();
        TempOriginalPrice.Reset();
        TempOriginalPrice.DeleteAll();
        TempExpectedPrice.Reset();
        TempExpectedPrice.DeleteAll();
        TempOriginalLegacyPrice.Reset();
        TempOriginalLegacyPrice.DeleteAll();
        TempOriginalPlanning.Reset();
        TempOriginalPlanning.DeleteAll();
        TempExpectedPlanning.Reset();
        TempExpectedPlanning.DeleteAll();
        TempOriginalPlanningRouting.Reset();
        TempOriginalPlanningRouting.DeleteAll();
        TempExpectedPlanningRouting.Reset();
        TempExpectedPlanningRouting.DeleteAll();
    end;

    local procedure VerifyMigration()
    var
        ItemLedgerEntry: Record "Item Ledger Entry";
        CapacityLedgerEntry: Record "Capacity Ledger Entry";
        ProductionBOMLine: Record "Production BOM Line";
        TransferLine: Record "Transfer Line";
        PurchaseLine: Record "Purchase Line";
        TransferHeader: Record "Transfer Header";
        ProdOrderComponent: Record "Prod. Order Component";
        ProdOrderRoutingLine: Record "Prod. Order Routing Line";
        RoutingLine: Record "Routing Line";
        Vendor: Record Vendor;
        PurchaseHeader: Record "Purchase Header";
#pragma warning disable AL0432
        LegacySubcontractorPrice: Record "Subcontractor Prices";
#pragma warning restore AL0432
    begin
        VerifyEntityCount(ItemLedgerProgressEntityLbl, ItemLedgerEntry.Count());
        VerifyEntityCount(CapacityLedgerProgressEntityLbl, CapacityLedgerEntry.Count());
        SetVendorMigrationFilters(Vendor);
        VerifyEntityCount(VendorProgressEntityLbl, Vendor.Count());

        VerifyEntityCount(SubcontractorPriceProgressEntityLbl, LegacySubcontractorPrice.Count());

        SetPurchaseHeaderMigrationFilters(PurchaseHeader);
        VerifyEntityCount(PurchaseHeaderProgressEntityLbl, PurchaseHeader.Count());

        SetPurchaseLineMigrationFilters(PurchaseLine);
        VerifyEntityCount(PurchaseLineProgressEntityLbl, PurchaseLine.Count());

        SetTransferLineMigrationFilters(TransferLine);
        VerifyEntityCount(TransferLineProgressEntityLbl, TransferLine.Count());

        VerifyEntityCount(TransferHeaderProgressEntityLbl, TransferHeader.Count());

        SetProductionBOMLineSupplyMethodFilters(ProductionBOMLine);
        VerifyEntityCount(ProductionBOMLineProgressEntityLbl, ProductionBOMLine.Count());

        SetProdOrderComponentMigrationFilters(ProdOrderComponent);
        VerifyEntityCount(ProdOrderComponentProgressEntityLbl, ProdOrderComponent.Count());

        ProdOrderComponent.Reset();
        SetProdOrderComponentSupplyMethodFilters(ProdOrderComponent);
        VerifyEntityCount(ProdOrderComponentSupplyMethodProgressEntityLbl, ProdOrderComponent.Count());

        SetProdOrderRoutingLineMigrationFilters(ProdOrderRoutingLine);
        VerifyEntityCount(ProdOrderRoutingLineProgressEntityLbl, ProdOrderRoutingLine.Count());

        SetRoutingLineMigrationFilters(RoutingLine);
        VerifyEntityCount(RoutingLineProgressEntityLbl, RoutingLine.Count());
    end;

    local procedure VerifyEntityCount(EntityKey: Text; PostMigrationCount: Integer)
    var
        PreCount: Integer;
    begin
        if not PreMigrationCounts.Get(EntityKey, PreCount) then
            exit;
        if PreCount <> PostMigrationCount then
            Error(MigrationVerificationFailedErr, EntityKey, PreCount, PostMigrationCount);
    end;

    var
        TempOriginalShipment: Record "Transfer Shipment Line" temporary;
        TempExpectedShipment: Record "Transfer Shipment Line" temporary;
        TempOriginalReceipt: Record "Transfer Receipt Line" temporary;
        TempExpectedReceipt: Record "Transfer Receipt Line" temporary;
        TempOriginalShipmentHeader: Record "Transfer Shipment Header" temporary;
        TempExpectedShipmentHeader: Record "Transfer Shipment Header" temporary;
        TempOriginalReceiptHeader: Record "Transfer Receipt Header" temporary;
        TempExpectedReceiptHeader: Record "Transfer Receipt Header" temporary;
        TempOriginalArchive: Record "Purchase Line Archive" temporary;
        TempExpectedArchive: Record "Purchase Line Archive" temporary;
        TempOriginalArchiveHeader: Record "Purchase Header Archive" temporary;
        TempExpectedArchiveHeader: Record "Purchase Header Archive" temporary;
        TempOriginalItemLedger: Record "Item Ledger Entry" temporary;
        TempExpectedItemLedger: Record "Item Ledger Entry" temporary;
        TempOriginalCapacityLedger: Record "Capacity Ledger Entry" temporary;
        TempExpectedCapacityLedger: Record "Capacity Ledger Entry" temporary;
        TempOriginalVendor: Record Vendor temporary;
        TempExpectedVendor: Record Vendor temporary;
        TempOriginalPurchaseHeader: Record "Purchase Header" temporary;
        TempExpectedPurchaseHeader: Record "Purchase Header" temporary;
        TempOriginalPurchaseLine: Record "Purchase Line" temporary;
        TempExpectedPurchaseLine: Record "Purchase Line" temporary;
        TempOriginalTransferLine: Record "Transfer Line" temporary;
        TempExpectedTransferLine: Record "Transfer Line" temporary;
        TempOriginalTransferHeader: Record "Transfer Header" temporary;
        TempExpectedTransferHeader: Record "Transfer Header" temporary;
        TempOriginalBOM: Record "Production BOM Line" temporary;
        TempExpectedBOM: Record "Production BOM Line" temporary;
        TempOriginalComponent: Record "Prod. Order Component" temporary;
        TempExpectedComponent: Record "Prod. Order Component" temporary;
        TempOriginalProdRouting: Record "Prod. Order Routing Line" temporary;
        TempExpectedProdRouting: Record "Prod. Order Routing Line" temporary;
        TempOriginalRouting: Record "Routing Line" temporary;
        TempExpectedRouting: Record "Routing Line" temporary;
        TempOriginalPrice: Record "Subcontractor Price" temporary;
        TempExpectedPrice: Record "Subcontractor Price" temporary;
        TempOriginalLegacyPrice: Record "Subcontractor Prices" temporary;
        TempOriginalJournal: Record "Item Journal Line" temporary;
        TempExpectedJournal: Record "Item Journal Line" temporary;
        TempOriginalRequisition: Record "Requisition Line" temporary;
        TempExpectedRequisition: Record "Requisition Line" temporary;
        TempOriginalPlanning: Record "Planning Component" temporary;
        TempExpectedPlanning: Record "Planning Component" temporary;
        TempOriginalPlanningRouting: Record "Planning Routing Line" temporary;
        TempExpectedPlanningRouting: Record "Planning Routing Line" temporary;
        ActiveTransferErr: Label 'Resolve conflicting original subcontracting purchase/direction metadata for active transfer %1 before migration.', Comment = '%1 = original record identity';
        HistoricalClassificationErr: Label 'Required historical purchase operation classification cannot be resolved uniquely for %1.', Comment = '%1 = full original purchase or archive record identity';
        WIPCapturePhaseLbl: Label 'Assessing original WIP evidence';
        WIPPersistencePhaseLbl: Label 'Persisting original WIP evidence';
        WIPCaptureEntityLbl: Label 'WIP assessment';
        ProtectedRowVersion: BigInteger;
        ValueEntryCount: Integer;
        ReservationCount: Integer;
        NativeWIPCount: Integer;
        FieldDispositions: Dictionary of [Text, Text];
        PriceCustomFieldKeys: Dictionary of [Text, Boolean];
        TransientCounts: Dictionary of [Text, Integer];
        TransientPhaseLbl: Label 'Migrating %1...', Comment = '%1 = table caption';
        TransientSummaryLbl: Label 'Processed %1; mapped %2; unchanged %3; unresolved 0.', Comment = '%1 = processed rows, %2 = legacy-owned rows, %3 = rows requiring no write';
        OriginalSystemIds: Dictionary of [Text, Guid];
        OriginalBlobValues: Dictionary of [Text, Text];
        ExpectationsCaptured: Boolean;
        MappedTok: Label 'Mapped', Locked = true;
        PreservedTok: Label 'Preserved', Locked = true;
        RejectedTok: Label 'Rejected', Locked = true;
        LegacyDisabledErr: Label 'Legacy Subcontracting is already disabled. Reload Manufacturing Setup before retrying.';
        LegacyWIPJournalErr: Label 'Resolve legacy WIP item journal %1/%2/%3 before disabling Legacy Subcontracting. The old WIP posting work cannot be converted to native balances.', Comment = '%1 = template, %2 = batch, %3 = line';
        UnresolvedRequisitionErr: Label 'Resolve legacy subcontracting routing for requisition line %1/%2/%3 before disabling Legacy Subcontracting.', Comment = '%1 = template, %2 = batch, %3 = line';
        UnresolvedPlanningComponentErr: Label 'Resolve legacy subcontracting semantics for planning component %1/%2/%3/%4 (production %5/%6) before disabling Legacy Subcontracting.', Comment = '%1 = template, %2 = batch, %3 = worksheet line, %4 = component line, %5 = production order, %6 = production line';
        SnapshotMissingErr: Label 'Migration verification failed: original record %1 is missing.', Comment = '%1 = original record identity';
        SnapshotMismatchErr: Label 'Migration verification failed for %1, field %2, disposition %3.', Comment = '%1 = original record identity, %2 = field name, %3 = captured disposition';
        MigrationProgressDialog: Dialog;
        PreMigrationCounts: Dictionary of [Text, Integer];
        WorkCenterSupplyMethods: Dictionary of [Code[20], Enum "Component Supply Method"];
        InventoryItems: Dictionary of [Code[20], Boolean];
        ItemRoutingNos: Dictionary of [Code[20], Code[20]];
        FamilyRoutingNos: Dictionary of [Code[20], Code[20]];
        UIAllowed: Boolean;
        CurrentProgressEntity: Text;
        TotalProgressRecords: Integer;
        ProcessedProgressRecords: Integer;
        CanceledByUserErr: Label 'Canceled by user.';
        DisableLegacySubcontractingQst: Label 'This migrates legacy IT subcontracting data to the new subcontracting app. Legacy subcontracting will be disabled and cannot be activated again.\\Related records will be locked during the migration process to ensure data consistency. No other processes can modify these records until the migration completes.\\Do you want to continue?';
        MigrationProgressLbl: Label 'Migrating IT subcontracting data...\\#1##################################################\\#2##################################################', Comment = '#1 = current migration phase, #2 = current record progress';
        PhaseProgressLbl: Label '%1 %2 of %3 (%4%5)', Comment = '%1 = record caption, %2 = processed record count, %3 = total record count, %4 = percentage complete, %5 = percentage symbol';
        PercentageTok: Label '%', Locked = true;
        ItemLedgerPhaseLbl: Label 'Migrating item ledger entries...';
        ItemLedgerProgressEntityLbl: Label 'Item ledger entry';
        CapacityLedgerPhaseLbl: Label 'Migrating capacity ledger entries...';
        CapacityLedgerProgressEntityLbl: Label 'Capacity ledger entry';
        TransferLinesPhaseLbl: Label 'Migrating transfer lines...';
        TransferLineProgressEntityLbl: Label 'Transfer line';
        PurchaseLinesPhaseLbl: Label 'Migrating purchase lines...';
        PurchaseLineProgressEntityLbl: Label 'Purchase line';
        TransferHeadersPhaseLbl: Label 'Migrating transfer headers...';
        TransferHeaderProgressEntityLbl: Label 'Transfer header';
        ProductionBOMLinesPhaseLbl: Label 'Migrating production BOM component supply methods...';
        ProductionBOMLineProgressEntityLbl: Label 'Production BOM line component supply method';
        ProdOrderComponentsPhaseLbl: Label 'Migrating production order components...';
        ProdOrderComponentProgressEntityLbl: Label 'Production order component';
        ProdOrderComponentSupplyMethodsPhaseLbl: Label 'Migrating production order component supply methods...';
        ProdOrderComponentSupplyMethodProgressEntityLbl: Label 'Production order component supply method';
        ProdOrderRoutingLinesPhaseLbl: Label 'Migrating production order routing lines...';
        ProdOrderRoutingLineProgressEntityLbl: Label 'Production order routing line';
        RoutingLinesPhaseLbl: Label 'Migrating routing lines...';
        RoutingLineProgressEntityLbl: Label 'Routing line';
        VendorsPhaseLbl: Label 'Migrating vendors...';
        VendorProgressEntityLbl: Label 'Vendor';
        PurchaseHeadersPhaseLbl: Label 'Migrating purchase headers...';
        PurchaseHeaderProgressEntityLbl: Label 'Purchase header';
        SubcontractorPricesPhaseLbl: Label 'Migrating subcontractor prices...';
        SubcontractorPriceProgressEntityLbl: Label 'Subcontractor price';
        ProtectedPriceFieldsChangedErr: Label 'Subcontractor price customization changed protected standard fields at %1. Only custom fields may be mapped; no price was migrated.', Comment = '%1 = original subcontractor price key';
        FinalizingPhaseLbl: Label 'Disabling legacy subcontracting...';
        FinalizingProgressEntityLbl: Label 'Final step';
        VerifyingPhaseLbl: Label 'Verifying migration...';
        VerifyingProgressEntityLbl: Label 'Verification step';
        MigrationVerificationFailedErr: Label 'Migration verification failed for %1: expected %2 record(s) but found %3 after migration.', Comment = '%1 = entity name, %2 = pre-migration count, %3 = post-migration count';
        UnexpectedDispositionErr: Label 'Migration verification failed for %1, field %2: unexpected disposition %3. No migration was completed.', Comment = '%1 = original record identity, %2 = field name, %3 = fixed field disposition';
        SubcontractingLocationsBlockedErr: Label 'Migration can''t start because one or more subcontracting locations are invalid. Resolve the following issues and run the precheck again:\%1', Comment = '%1 = detailed location validation errors';
        UnsupportedSubcontractingLocationErr: Label 'Migration can''t start because subcontracting location %1 uses unsupported warehouse settings: %2. Update the location or subcontracting setup, and then run the precheck again.', Comment = '%1 = location code, %2 = unsupported warehouse settings';
        MissingSubcontractingLocationErr: Label 'Migration can''t start because legacy subcontracting data references location %1, but that location doesn''t exist. Update the legacy vendor or purchase document, and then run the precheck again.', Comment = '%1 = location code';

    /// <summary>Maps partner fields only. Standard fields and keys are immutable; subscribers must not persist or commit records.</summary>
    [IntegrationEvent(false, false)]
    local procedure OnMigrateSubcontractorPricesOnAfterMapSubcontractorPrice(LegacySubcontractorPrice: Record "Subcontractor Prices"; var SubcontractorPrice: Record "Subcontractor Price")
    begin
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Legacy Subc. Feature Handler", 'OnMigrationSubcontractingData', '', false, false)]
    local procedure MigrateSubconOnMigrationSubcontractingData()
    begin
        StartDisableLegacySubcontracting(true);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Legacy Subc. Feature Handler", 'OnAfterCanDisableLegacySubcontracting', '', false, false)]
    local procedure CheckAfterCanDisableLegacySubcontracting()
    begin
        CheckLegacySubcontractingMigrationData();
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Legacy Subc. Feature Handler", 'OnAfterAssertCanDisableLegacySubcontracting', '', false, false)]
    local procedure CheckAfterAssertCanDisableLegacySubcontracting()
    begin
        CheckLegacySubcontractingMigrationData();
    end;

    [CommitBehavior(CommitBehavior::Error)]
    local procedure CheckLegacySubcontractingMigrationData()
    begin
        CheckSubcontractingLocations();
        CheckLegacyTransactionalData();
    end;
}
#endif
