// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Inventory.Item;

using Microsoft.Inventory.BOM;

codeunit 134470 "ERM Copy Item Tests"
{
    Subtype = Test;
    TestPermissions = Disabled;

    trigger OnRun()
    begin
        // [FEATURE] [Copy Item]
        IsInitialized := false;
    end;

    var
        Assert: Codeunit Assert;
        LibraryInventory: Codeunit "Library - Inventory";
        LibraryTestInitialize: Codeunit "Library - Test Initialize";
        LibraryUtility: Codeunit "Library - Utility";
        IsInitialized: Boolean;
        CopiedItemModificationDateTimeErr: Label 'The copied item must have a modification date and time within the copy operation.';

    [Test]
    [Scope('OnPrem')]
    procedure CopyItemResetsOperationalFieldsWithoutBOMComponents()
    var
        SourceItem: Record Item;
        ComponentItem: Record Item;
        TargetItem: Record Item;
        BOMComponent: Record "BOM Component";
        CopyItemCodeunit: Codeunit "Copy Item";
        TargetItemNo: Code[20];
        CopyStartedAt: DateTime;
        CopyFinishedAt: DateTime;
    begin
        // [SCENARIO 666614] Copying an item without BOM components resets inherited operational fields.
        Initialize();

        // [GIVEN] A source item has a parent, a BOM component, operational flags, a worksheet lock, and old timestamps.
        CreateSourceItemWithOperationalFields(SourceItem, ComponentItem);
        TargetItemNo := PrepareCopyItem(CopyItemCodeunit, SourceItem."No.", false);

        // [WHEN] The source item is copied without BOM components.
        CopyStartedAt := CurrentDateTime();
        CopyItemCodeunit.DoCopyItem();
        CopyFinishedAt := CurrentDateTime();

        // [THEN] The target has default operational fields and current timestamps, no BOM components, and the source is unchanged.
        TargetItem.Get(TargetItemNo);
        VerifyTargetItemOperationalFields(TargetItem, CopyStartedAt, CopyFinishedAt);
        BOMComponent.SetRange("Parent Item No.", TargetItemNo);
        Assert.RecordIsEmpty(BOMComponent);
        VerifySourceItemUnchanged(SourceItem);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure CopyItemResetsOperationalFieldsWithBOMComponents()
    var
        SourceItem: Record Item;
        ComponentItem: Record Item;
        TargetItem: Record Item;
        BOMComponent: Record "BOM Component";
        CopyItemCodeunit: Codeunit "Copy Item";
        TargetItemNo: Code[20];
        CopyStartedAt: DateTime;
        CopyFinishedAt: DateTime;
    begin
        // [SCENARIO 666614] Copying an item with BOM components resets inherited operational fields.
        Initialize();

        // [GIVEN] A source item has a parent, a BOM component, operational flags, a worksheet lock, and old timestamps.
        CreateSourceItemWithOperationalFields(SourceItem, ComponentItem);
        TargetItemNo := PrepareCopyItem(CopyItemCodeunit, SourceItem."No.", true);

        // [WHEN] The source item is copied with BOM components.
        CopyStartedAt := CurrentDateTime();
        CopyItemCodeunit.DoCopyItem();
        CopyFinishedAt := CurrentDateTime();

        // [THEN] The target has default operational fields and current timestamps, the BOM component is copied, and the source is unchanged.
        TargetItem.Get(TargetItemNo);
        VerifyTargetItemOperationalFields(TargetItem, CopyStartedAt, CopyFinishedAt);
        BOMComponent.SetRange("Parent Item No.", TargetItemNo);
        BOMComponent.SetRange(Type, BOMComponent.Type::Item);
        BOMComponent.SetRange("No.", ComponentItem."No.");
        BOMComponent.FindFirst();
        BOMComponent.TestField("Quantity per", 1);
        VerifySourceItemUnchanged(SourceItem);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure AddSourceToItemCopiedWithoutBOMComponentsPreservesSource()
    var
        SourceItem: Record Item;
        ComponentItem: Record Item;
        CopyItemCodeunit: Codeunit "Copy Item";
        TargetItemNo: Code[20];
    begin
        // [SCENARIO 666614] Adding the source to an item copied without BOM components does not increase its low-level code.
        Initialize();

        // [GIVEN] A source item at low-level code 1 has been copied without BOM components.
        CreateSourceItemWithOperationalFields(SourceItem, ComponentItem);
        TargetItemNo := PrepareCopyItem(CopyItemCodeunit, SourceItem."No.", false);
        CopyItemCodeunit.DoCopyItem();

        // [WHEN] The source item is added as a component of the copied item.
        CreateBOMComponent(SourceItem, TargetItemNo);

        // [THEN] The source retains its original low-level code, operational fields, and modification timestamps.
        VerifySourceItemUnchanged(SourceItem);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure AddSourceToItemCopiedWithBOMComponentsPreservesSource()
    var
        SourceItem: Record Item;
        ComponentItem: Record Item;
        CopyItemCodeunit: Codeunit "Copy Item";
        TargetItemNo: Code[20];
    begin
        // [SCENARIO 666614] Adding the source to an item copied with BOM components does not increase its low-level code.
        Initialize();

        // [GIVEN] A source item at low-level code 1 has been copied with BOM components.
        CreateSourceItemWithOperationalFields(SourceItem, ComponentItem);
        TargetItemNo := PrepareCopyItem(CopyItemCodeunit, SourceItem."No.", true);
        CopyItemCodeunit.DoCopyItem();

        // [WHEN] The source item is added as a component of the copied item.
        CreateBOMComponent(SourceItem, TargetItemNo);

        // [THEN] The source retains its original low-level code, operational fields, and modification timestamps.
        VerifySourceItemUnchanged(SourceItem);
    end;

    local procedure Initialize()
    var
        LibraryERMCountryData: Codeunit "Library - ERM Country Data";
    begin
        LibraryTestInitialize.OnTestInitialize(Codeunit::"ERM Copy Item Tests");
        if IsInitialized then
            exit;

        LibraryTestInitialize.OnBeforeTestSuiteInitialize(Codeunit::"ERM Copy Item Tests");
        LibraryERMCountryData.UpdateGeneralPostingSetup();
        Commit();
        IsInitialized := true;
        LibraryTestInitialize.OnAfterTestSuiteInitialize(Codeunit::"ERM Copy Item Tests");
    end;

    local procedure CreateSourceItemWithOperationalFields(var SourceItem: Record Item; var ComponentItem: Record Item)
    var
        ParentItem: Record Item;
    begin
        LibraryInventory.CreateItem(ParentItem);
        LibraryInventory.CreateItem(SourceItem);
        LibraryInventory.CreateItem(ComponentItem);
        CreateBOMComponent(SourceItem, ParentItem."No.");
        CreateBOMComponent(ComponentItem, SourceItem."No.");

        SourceItem.Get(SourceItem."No.");
        SourceItem.TestField("Low-Level Code", 1);
        SourceItem."Cost is Adjusted" := false;
        SourceItem."Allow Online Adjustment" := false;
        SourceItem."Application Wksh. User ID" := CopyStr(UserId(), 1, MaxStrLen(SourceItem."Application Wksh. User ID"));
        SourceItem."Last DateTime Modified" := CreateDateTime(20000101D, 120000T);
        SourceItem."Last Date Modified" := DT2Date(SourceItem."Last DateTime Modified");
        SourceItem."Last Time Modified" := DT2Time(SourceItem."Last DateTime Modified");
        SourceItem.Modify();
    end;

    local procedure PrepareCopyItem(var CopyItemCodeunit: Codeunit "Copy Item"; SourceItemNo: Code[20]; CopyBOMComponents: Boolean): Code[20]
    var
        CopyItemBuffer: Record "Copy Item Buffer";
    begin
        CopyItemBuffer."Source Item No." := SourceItemNo;
        CopyItemBuffer."Target Item No." := LibraryUtility.GenerateGUID();
        CopyItemBuffer."Units of Measure" := true;
        CopyItemBuffer."BOM Components" := CopyBOMComponents;
        CopyItemBuffer."Number of Copies" := 1;
        CopyItemCodeunit.SetCopyItemBuffer(CopyItemBuffer);
        exit(CopyItemBuffer."Target Item No.");
    end;

    local procedure CreateBOMComponent(Item: Record Item; ParentItemNo: Code[20])
    var
        BOMComponent: Record "BOM Component";
    begin
        LibraryInventory.CreateBOMComponent(
          BOMComponent, ParentItemNo, BOMComponent.Type::Item, Item."No.", 1, Item."Base Unit of Measure");
    end;

    local procedure VerifyTargetItemOperationalFields(TargetItem: Record Item; CopyStartedAt: DateTime; CopyFinishedAt: DateTime)
    begin
        TargetItem.TestField("Low-Level Code", 0);
        TargetItem.TestField("Cost is Adjusted", true);
        TargetItem.TestField("Allow Online Adjustment", true);
        TargetItem.TestField("Application Wksh. User ID", '');
        Assert.IsTrue(
          (TargetItem."Last DateTime Modified" >= CopyStartedAt) and
          (TargetItem."Last DateTime Modified" <= CopyFinishedAt), CopiedItemModificationDateTimeErr);
        TargetItem.TestField("Last Date Modified", DT2Date(TargetItem."Last DateTime Modified"));
        TargetItem.TestField("Last Time Modified", DT2Time(TargetItem."Last DateTime Modified"));
    end;

    local procedure VerifySourceItemUnchanged(OriginalSourceItem: Record Item)
    var
        SourceItem: Record Item;
    begin
        SourceItem.Get(OriginalSourceItem."No.");
        SourceItem.TestField("Low-Level Code", OriginalSourceItem."Low-Level Code");
        SourceItem.TestField("Cost is Adjusted", OriginalSourceItem."Cost is Adjusted");
        SourceItem.TestField("Allow Online Adjustment", OriginalSourceItem."Allow Online Adjustment");
        SourceItem.TestField("Application Wksh. User ID", OriginalSourceItem."Application Wksh. User ID");
        SourceItem.TestField("Last DateTime Modified", OriginalSourceItem."Last DateTime Modified");
        SourceItem.TestField("Last Date Modified", OriginalSourceItem."Last Date Modified");
        SourceItem.TestField("Last Time Modified", OriginalSourceItem."Last Time Modified");
    end;
}
