// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Inventory.Tracking;

using Microsoft.Inventory.Item;
using System.Security.AccessControl;
using System.Security.User;

/// <summary>
/// Checks that the user may change the item tracking code of an item with posting history, and writes the change to the audit log.
/// ITEM TRACKING CHANGE grants indirect insert permission on the audit log.
/// </summary>
codeunit 7050 "Item Tracking Change Logger"
{
    Access = Internal;
    Permissions = tabledata "Item Tracking Code Change Log" = I;

    internal procedure TestPermission(ItemNo: Code[20])
    var
        TempExpandedPermission: Record "Expanded Permission" temporary;
        UserPermissions: Codeunit "User Permissions";
    begin
        TempExpandedPermission :=
            UserPermissions.GetEffectivePermission(
                TempExpandedPermission."Object Type"::Codeunit,
                Codeunit::"Item Tracking Change Logger");
        if TempExpandedPermission."Execute Permission" <> TempExpandedPermission."Execute Permission"::Yes then
            Error(MissingItemTrackingChangePermissionErr, ItemNo, PermissionSetNameTxt);
    end;

    internal procedure LogChange(var Item: Record Item; PreviousItemTrackingCode: Code[10]; NewItemTrackingCode: Code[10])
    var
        ItemTrackingCodeChangeLog: Record "Item Tracking Code Change Log";
    begin
        ItemTrackingCodeChangeLog.ChangeCompany(Item.CurrentCompany());
        ItemTrackingCodeChangeLog.Init();
        ItemTrackingCodeChangeLog.Validate("Item No.", Item."No.");
        ItemTrackingCodeChangeLog.Validate("Change DateTime", CurrentDateTime());
        ItemTrackingCodeChangeLog.Validate("Previous Item Tracking Code", PreviousItemTrackingCode);
        ItemTrackingCodeChangeLog.Validate("New Item Tracking Code", NewItemTrackingCode);
        ItemTrackingCodeChangeLog.Insert(true);
    end;

    var
        PermissionSetNameTxt: Label 'ITEM TRACKING CHANGE', Locked = true;
        MissingItemTrackingChangePermissionErr: Label 'You do not have permission to change the Item Tracking Code for item %1. The %2 permission set must be assigned to you.', Comment = '%1 = Item No., %2 = Permission set name';
}
