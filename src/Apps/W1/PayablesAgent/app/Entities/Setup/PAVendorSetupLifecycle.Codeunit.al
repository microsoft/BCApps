// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

using Microsoft.Purchases.Vendor;

codeunit 3315 "PA Vendor Setup Lifecycle"
{
    Access = Internal;
    InherentEntitlements = X;
    InherentPermissions = X;

    [InherentPermissions(PermissionObjectType::TableData, Database::"Payables Agent Vendor Setup", 'RD', InherentPermissionsScope::Permissions)]
    [EventSubscriber(ObjectType::Table, Database::Vendor, OnAfterDeleteEvent, '', false, false)]
    local procedure OnAfterDeleteVendor(var Rec: Record Vendor; RunTrigger: Boolean)
    var
        VendorSetup: Record "Payables Agent Vendor Setup";
    begin
        // Merge Duplicates deletes and renames internally without running the vendor delete trigger.
        if not RunTrigger or Rec.IsTemporary() then
            exit;
        VendorSetup.ChangeCompany(Rec.CurrentCompany());
        if VendorSetup.Get(Rec."No.") then
            VendorSetup.Delete();
    end;

    [EventSubscriber(ObjectType::Table, Database::"Payables Agent Vendor Setup", OnBeforeModifyEvent, '', false, false)]
    local procedure CheckVendorSetupChanges(var Rec: Record "Payables Agent Vendor Setup")
    var
        Previous: Record "Payables Agent Vendor Setup";
    begin
        // Standard conflict resolution copies selected fields with Modify(false), without OnValidate.
        if Rec.IsTemporary() then
            exit;
        Previous.ChangeCompany(Rec.CurrentCompany());
        Previous.Get(Rec."Vendor No.");
        Rec.CheckChanges(Previous);
    end;
}
