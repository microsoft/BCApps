#if not CLEAN28
namespace Microsoft.Manufacturing.Subcontracting.Migration;

using Microsoft.Inventory.Journal;
using Microsoft.Manufacturing.Setup;

codeunit 149953 "IT Subc. Journal Writer"
{
    Access = Internal;
    InherentPermissions = X;
    InherentEntitlements = X;
    ObsoleteState = Pending;
    ObsoleteReason = 'The legacy subcontracting feature is being deprecated.';
    ObsoleteTag = '28.0';

    [EventSubscriber(ObjectType::Table, Database::"Item Journal Line", 'OnBeforeInsertEvent', '', false, false)]
    local procedure BeforeInsert(var Rec: Record "Item Journal Line"; RunTrigger: Boolean)
    begin
        if HasLegacyReferences(Rec) then
            CheckLegacyWriter(Rec);
    end;

    [EventSubscriber(ObjectType::Table, Database::"Item Journal Line", 'OnBeforeModifyEvent', '', false, false)]
    local procedure BeforeModify(var Rec: Record "Item Journal Line"; var xRec: Record "Item Journal Line"; RunTrigger: Boolean)
    var
        Stored: Record "Item Journal Line";
    begin
        if not HasLegacyReferences(Rec) then
            exit;
        // Migrated lines retain their legacy fields. Editing other fields must remain possible.
        if Stored.Get(Rec."Journal Template Name", Rec."Journal Batch Name", Rec."Line No.") then
            if (Rec."Subcontr. Purch. Order No." = Stored."Subcontr. Purch. Order No.") and
               (Rec."Subcontr. Purch. Order Line" = Stored."Subcontr. Purch. Order Line") and
               (Rec."Prod. Order No." = Stored."Prod. Order No.") and (Rec."Prod. Order Line No." = Stored."Prod. Order Line No.") and
               (Rec."WIP Item" = Stored."WIP Item") and (Rec."WIP Quantity" = Stored."WIP Quantity")
            then
                exit;
        CheckLegacyWriter(Rec);
    end;

    local procedure HasLegacyReferences(var Journal: Record "Item Journal Line"): Boolean
    begin
        exit(not Journal.IsTemporary() and
            (Journal."WIP Item" or (Journal."WIP Quantity" <> 0) or
             (Journal."Subcontr. Purch. Order No." <> '') or (Journal."Subcontr. Purch. Order Line" <> 0) or
             (Journal."Prod. Order No." <> '') or (Journal."Prod. Order Line No." <> 0)));
    end;

    local procedure CheckLegacyWriter(Journal: Record "Item Journal Line")
    var
        Setup: Record "Manufacturing Setup";
        DisabledErr: Label 'Legacy Subcontracting is disabled. Recreate item journal line %1 using the Subcontracting app.', Comment = '%1 = Journal line record ID';
    begin
        // Take the same update lock as migration before writing. A waiting writer must reread the switch.
        Setup.ReadIsolation := IsolationLevel::UpdLock;
        Setup.Get();
        if not Setup."Legacy Subcontracting" then
            Error(DisabledErr, Journal.RecordId);
    end;
}
#endif
