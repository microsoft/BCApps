// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Manufacturing.Subcontracting;

permissionset 20501 "Subcontract. - Objs"
{
    Caption = 'Subcontracting - Objects';
    Assignable = true;
    Access = Internal;
    Permissions =
        // Tables
        table "Subc. Standard Task Comment" = X,
        table "Subc. Routing Comment Line" = X,
        table "Subc. Prod. Rtng. Comment" = X,
        table "Subcontractor Price" = X,
        table "Subcontractor WIP Ledger Entry" = X,
        table "Subc. WIP Activation" = X,
        table "Subc. WIP Lineage" = X,
        table "Subc. WIP Order Alias" = X,
        table "Subc. WIP Source Position" = X,
        table "Subc. WIP Receipt Appl." = X,
        table "Subc. WIP Receipt Detail" = X,
        table "Subc. Transfer Proposal" = X,
        codeunit "Subc. WIP Cohort Mgt." = X,
        codeunit "Subc. WIP Receipt Mgt." = X,
        codeunit "Subc. WIP Availability" = X,
        codeunit "Subc. Transfer Proposal Mgt." = X,
        page "Subc. Transfer Proposal" = X,

        // Codeunits
        codeunit "Subc. Session State" = X,
        codeunit "Subc. Business Setup Ext." = X,
        codeunit "Subc. Calc. Prod. Order Ext." = X,
        codeunit "Subc. Calc.StandardCost Ext." = X,
        codeunit "Subc. Calc BOM Tree Ext." = X,
        codeunit "Subc. Calc Subcontracts Ext." = X,
        codeunit "Subc. Carry Out Action Ext." = X,
        codeunit "Subc. DirectTransferLine Ext." = X,
        codeunit "Subc. Comp. Factbox Mgmt." = X,
        codeunit "Subc. Comp. Flush Preservation" = X,
        codeunit "Subc. ProdO. Factbox Mgmt." = X,
        codeunit "Subc. Purch. Factbox Mgmt." = X,
        codeunit "Subc. Routing Factbox Mgmt." = X,
        codeunit "Subc. Order Summary Mgmt." = X,
        codeunit "Subc. ItemChargeAssPurchExt" = X,
        codeunit "Subc. Item Extension" = X,
        codeunit "Subc. ItemJnlPostLine Ext" = X,
        codeunit "Subc. Notification Mgmt." = X,
        codeunit "Subc. Planning Comp. Ext." = X,
        codeunit "Subc. Planning Line Mgmt Ext." = X,
        codeunit "Subc. Price Management" = X,
        codeunit "Subc. Prod. Order Comp. Ext." = X,
        codeunit "Subc. Prod. Order Rtng. Ext." = X,
        codeunit "Subc. Prod. Ord. Comp. Res." = X,
        codeunit "Subc. Purch. Post Ext" = X,
        codeunit "Subc. Purchase Header Ext" = X,
        codeunit "Subc. Purchase Line Ext" = X,
        codeunit "Subc. Reporting Triggers Ext" = X,
        codeunit "Subc. Req.Line Extension" = X,
        codeunit "Subc. Req. Wksh. Make Ord." = X,
        codeunit "Subcontracting Comp. Init." = X,
        codeunit "Subcontracting Management" = X,
        codeunit "Subc. Synchronize Management" = X,
        codeunit "Subc. Transfer Header Ext." = X,
        codeunit "Subc. Transfer Line Ext." = X,
        codeunit "Subc. Transfer Management" = X,
        codeunit "Subc. Transfer Shipment Data" = X,
        codeunit "Subc. Transfer Rcpt Line Ext." = X,
        codeunit "Subc. Transfer Shpt Line Ext." = X,
        codeunit "Subc. TransOrderPostRcpt Ext" = X,
        codeunit "Subc. TransOrderPostShpt Ext" = X,
        codeunit "Subc. TransOrderPostTrans Ext" = X,
        codeunit "Subc. Trans Rcpt Header Ext" = X,
        codeunit "Subc. Trans Shpt Header Ext" = X,
        codeunit "Subc. Vendor Extension" = X,
        codeunit "Subc. WhsePostReceipt Ext" = X,
        codeunit "Subc. WhsePurchRelease Ext" = X,
        codeunit "Subc. Work Center Extension" = X,
        codeunit "Subcontracting Install" = X,
        codeunit "Subc. Change Prod.Order Status" = X,
        codeunit "Subc. Posting Preview Binding" = X,
        codeunit "Subc. Posting Preview Subscr." = X,
        codeunit "Subc. Pst. Prev. Event Handler" = X,
        codeunit "Subc. Purchase Order Creator" = X,
        codeunit "Subc. Transfer WIP Posting" = X,
        codeunit "Subc. WhsePostShipment Ext" = X,
        codeunit "Subc. WIP Item Ledg Find Entry" = X,
        codeunit "Subc. Application Area Mgmt." = X,
#if not CLEAN28
#pragma warning disable AL0432
        codeunit "Subc. Feature Flag Handler" = X,
#pragma warning restore AL0432
#endif
        codeunit "Subc. Feature Telemetry" = X,
        codeunit "Subc. Upgrade Tag Def. Ext." = X,
        codeunit "Subc. Worksheet Handler" = X,
        codeunit "Subc. Attachment Details Ext." = X,
        codeunit "Subc. Routing Line Ext." = X,

        // Pages
        page "Subc. Standard Task Comments" = X,
        page "Subc. Routing Comments" = X,
        page "Subc. Prod. Rtng. Comments" = X,
        page "Subc. Prod. Order Components" = X,
        page "Subc. Subcontracting Worksheet" = X,
        page "Subc. Purchase Line Factbox" = X,
        page "Subc. Routing Info Factbox" = X,
        page "Subc. Order Summary FactBox" = X,
        page "Subc. Summary Invoice Lines" = X,
        page "Subc. Transfer Line Factbox" = X,
        page "Subcontractor Prices" = X,
        page "Subcontracting Setup Wizard" = X,
        page "Subc. WIP Adjustment" = X,
        page "Subc. WIP Ledger Entries" = X,

        // Reports
        report "Subc. Calculate Subcontracts" = X,
        report "Subc. Create Transf. Order" = X,
        report "Subc. Create SubCReturnOrder" = X,
        report "Subc. Dispatching List" = X;
}
