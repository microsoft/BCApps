// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Manufacturing.Subcontracting;

using Microsoft.Manufacturing.Document;

codeunit 20582 "Subc. Comp. Flush Preservation"
{
    Access = Internal;
    EventSubscriberInstance = Manual;

    var
        ComponentId: RecordId;
        TargetLocationCode: Code[10];

    internal procedure SetTarget(ProdOrderComponentId: RecordId; NewLocationCode: Code[10])
    begin
        ComponentId := ProdOrderComponentId;
        TargetLocationCode := NewLocationCode;
    end;

    [EventSubscriber(ObjectType::Table, Database::"Prod. Order Component", OnBeforeGetUpdateFromSKU, '', false, false)]
    local procedure OnBeforeGetUpdateFromSKU(var ProdOrderComponent: Record "Prod. Order Component"; var IsHandled: Boolean)
    begin
        if IsHandled or ProdOrderComponent.IsTemporary() then
            exit;

        if (ProdOrderComponent.RecordId() = ComponentId) and (ProdOrderComponent."Location Code" = TargetLocationCode) then
            IsHandled := true;
    end;
}
