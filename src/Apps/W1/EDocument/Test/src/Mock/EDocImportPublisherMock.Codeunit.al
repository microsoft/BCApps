// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.eServices.EDocument.Test;

using Microsoft.eServices.EDocument;
using Microsoft.Inventory.Item;
using Microsoft.Purchases.Document;

codeunit 133721 "E-Doc. Import Publisher Mock"
{
    EventSubscriberInstance = Manual;

    var
        OnBeforeLogErrorIfItemNotFoundCount: Integer;
        LastItemFoundOnEntry: Boolean;
        ItemNoToResolve: Code[20];

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"E-Doc. Import", 'OnBeforeLogErrorIfItemNotFound', '', false, false)]
    local procedure CaptureOnBeforeLogErrorIfItemNotFound(EDocument: Record "E-Document"; SourceDocumentLine: RecordRef; EDocService: Record "E-Document Service"; var ItemFound: Boolean)
    begin
        OnBeforeLogErrorIfItemNotFoundCount += 1;
        LastItemFoundOnEntry := ItemFound;

        if (not ItemFound) and (ItemNoToResolve <> '') then
            ItemFound := ResolveLineToItem(SourceDocumentLine);
    end;

    procedure GetOnBeforeLogErrorIfItemNotFoundCount(): Integer
    begin
        exit(OnBeforeLogErrorIfItemNotFoundCount);
    end;

    procedure GetLastItemFoundOnEntry(): Boolean
    begin
        exit(LastItemFoundOnEntry);
    end;

    /// <summary>
    /// Makes the subscriber map every line that the standard lookups did not resolve to the given item.
    /// </summary>
    procedure SetItemToResolve(ItemNo: Code[20])
    begin
        ItemNoToResolve := ItemNo;
    end;

    local procedure ResolveLineToItem(SourceDocumentLine: RecordRef): Boolean
    var
        Item: Record Item;
        PurchaseLine: Record "Purchase Line";
        UOMCodeFieldRef: FieldRef;
    begin
        if SourceDocumentLine.Number() <> Database::"Purchase Line" then
            exit(false);

        Item.Get(ItemNoToResolve);
        SourceDocumentLine.Field(PurchaseLine.FieldNo(Type)).Value(Format(PurchaseLine.Type::Item, 0, 9));
        SourceDocumentLine.Field(PurchaseLine.FieldNo("No.")).Value(Format(Item."No.", 0, 9));

        UOMCodeFieldRef := SourceDocumentLine.Field(PurchaseLine.FieldNo("Unit of Measure Code"));
        if Format(UOMCodeFieldRef.Value()) = '' then
            UOMCodeFieldRef.Value(Item."Purch. Unit of Measure");
        exit(true);
    end;
}
