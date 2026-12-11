// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

using Microsoft.Inventory.Item;

/// <summary>
/// Identity: description (that's what the agent searches by). Create: upsert on the key; a new item gets its No. from
/// the series, and the posting setup of an existing inventory item. Kind-level DeleteAllOwned: delete every owned item, without validation (its history stays behind).
/// </summary>
codeunit 133307 "PADev Item Fixture" implements "PADev Controlled Fixture", "PADev Fixture Kind"
{
    Access = Internal;

    var
        FixtureKey: Codeunit "PADev Fixture Key";
        ItemDescription: Text[100];
        BaseUnitOfMeasure: Code[10];
        UnitCost: Decimal;
        NoReferenceErr: Label 'No reference %1 with posting groups was found to copy the posting setup from.', Comment = '%1 = table caption', Locked = true;
        NotInitializedErr: Label 'Item fixture used before Init.', Locked = true;
        DescribeLbl: Label 'Item "%1"', Comment = '%1 = item description', Locked = true;

    procedure Init(NewDescription: Text[100]; NewBaseUnitOfMeasure: Code[10]; NewUnitCost: Decimal): Codeunit "PADev Item Fixture"
    begin
        ItemDescription := NewDescription;
        BaseUnitOfMeasure := NewBaseUnitOfMeasure;
        UnitCost := NewUnitCost;
        exit(this);
    end;

    procedure GetKey(): Text[250]
    begin
        if ItemDescription = '' then
            Error(NotInitializedErr);
        exit(FixtureKey.Compose('ITEM', ItemDescription));
    end;

    procedure Describe(): Text
    begin
        exit(StrSubstNo(DescribeLbl, ItemDescription));
    end;

    procedure GetDetails(): Text
    begin
        exit('Description: ' + ItemDescription + FixtureKey.Lf() +
            'Base unit of measure: ' + BaseUnitOfMeasure + ', last direct cost: ' + Format(UnitCost, 0, '<Precision,2:2><Standard Format,9>'));
    end;

    procedure TryGetRecordId(var RecId: RecordId): Boolean
    var
        Item: Record Item;
    begin
        Item.SetRange("PADev Fixture Key", GetKey());
        if not Item.FindFirst() then
            exit(false);
        RecId := Item.RecordId();
        exit(true);
    end;

    procedure Create()
    var
        Item: Record Item;
        ItemUnitOfMeasure: Record "Item Unit of Measure";
    begin
        Item.SetRange("PADev Fixture Key", GetKey());
        if not Item.FindFirst() then begin
            Item.Init();
            Item.Insert(true); // No. from Inventory Setup
            CopyItemPostingSetup(Item);
        end;
        if not ItemUnitOfMeasure.Get(Item."No.", BaseUnitOfMeasure) then begin
            ItemUnitOfMeasure."Item No." := Item."No.";
            ItemUnitOfMeasure.Code := BaseUnitOfMeasure;
            ItemUnitOfMeasure."Qty. per Unit of Measure" := 1;
            ItemUnitOfMeasure.Insert(true);
        end;
        Item.Validate(Description, ItemDescription);
        Item.Validate("Base Unit of Measure", BaseUnitOfMeasure);
        Item.Validate("Last Direct Cost", UnitCost);
        Item.Blocked := false;
        Item."PADev Fixture Key" := GetKey();
        Item.Modify(true);
    end;

    procedure DeleteAllOwned()
    var
        Item: Record Item;
    begin
        Item.SetFilter("PADev Fixture Key", '<>%1', '');
        Item.DeleteAll(false);
    end;

    local procedure CopyItemPostingSetup(var Item: Record Item)
    var
        Reference: Record Item;
    begin
        Reference.SetRange("PADev Fixture Key", '');
        Reference.SetRange(Type, Reference.Type::Inventory);
        Reference.SetFilter("Gen. Prod. Posting Group", '<>%1', '');
        Reference.SetFilter("Inventory Posting Group", '<>%1', '');
        if not Reference.FindFirst() then
            Error(NoReferenceErr, Reference.TableCaption());
        Item.Type := Item.Type::Inventory;
        Item."Gen. Prod. Posting Group" := Reference."Gen. Prod. Posting Group";
        Item."VAT Prod. Posting Group" := Reference."VAT Prod. Posting Group";
        Item."Inventory Posting Group" := Reference."Inventory Posting Group";
    end;
}
