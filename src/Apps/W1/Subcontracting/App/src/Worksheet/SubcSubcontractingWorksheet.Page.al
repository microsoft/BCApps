// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Manufacturing.Subcontracting;

using Microsoft.Finance.Currency;
using Microsoft.Finance.Dimension;
using Microsoft.Inventory.Item;
using Microsoft.Inventory.Requisition;
using Microsoft.Manufacturing.Document;
using Microsoft.Manufacturing.WorkCenter;
using Microsoft.Purchases.Document;
using System.Security.User;
using System.Utilities;

page 20504 "Subc. Subcontracting Worksheet"
{
    ApplicationArea = Subcontracting;
    AutoSplitKey = true;
    Caption = 'Subcontracting Worksheets';
    DataCaptionFields = "Journal Batch Name";
    DelayedInsert = true;
    PageType = Worksheet;
    SaveValues = true;
    SourceTable = "Requisition Line";
    UsageCategory = Tasks;

    layout
    {
        area(content)
        {
            field(CurrentJnlBatchName; CurrentJnlBatchName)
            {
                Caption = 'Name';
                Lookup = true;
                ToolTip = 'Specifies the name of the journal batch of the subcontracting worksheet.';

                trigger OnLookup(var Text: Text): Boolean
                begin
                    CurrPage.SaveRecord();
                    ReqJnlManagement.LookupName(CurrentJnlBatchName, Rec);
                    CurrPage.Update(false);
                end;

                trigger OnValidate()
                begin
                    ReqJnlManagement.CheckName(CurrentJnlBatchName, Rec);
                    CurrentJnlBatchNameOnAfterVali();
                end;
            }
            repeater(Control1)
            {
                ShowCaption = false;
                field(Type; Rec.Type)
                {
                    ToolTip = 'Specifies the type of requisition worksheet line you are creating.';

                    trigger OnValidate()
                    begin
                        ReqJnlManagement.GetDescriptionAndRcptName(Rec, Description2, BuyFromVendorName);
                    end;
                }
                field("No."; Rec."No.")
                {
                    ToolTip = 'Specifies the number of the involved entry or record, according to the specified number series.';

                    trigger OnValidate()
                    var
                        Item: Record "Item";
                    begin
                        ReqJnlManagement.GetDescriptionAndRcptName(Rec, Description2, BuyFromVendorName);
                        if Rec."Variant Code" = '' then
                            VariantCodeMandatory := Item.IsVariantMandatory(Rec.Type = Rec.Type::Item, Rec."No.");
                    end;
                }
                field("Accept Action Message"; Rec."Accept Action Message")
                {
                    ToolTip = 'Specifies whether to accept the action message proposed for the line.';
                }
                field("Action Message"; Rec."Action Message")
                {
                    ToolTip = 'Specifies an action to take to rebalance the demand-supply situation.';
                }
                field("Ref. Order No."; Rec."Ref. Order No.")
                {
                    Editable = false;
                    ToolTip = 'Specifies the purchase order referenced by the worksheet line, if any.';
                }

                field("Prod. Order No."; Rec."Prod. Order No.")
                {
                    ToolTip = 'Specifies the number of the related production order.';
                }
                field("Operation No."; Rec."Operation No.")
                {
                    ToolTip = 'Specifies the operation number for this routing line.';
                }
                field("Work Center No."; Rec."Work Center No.")
                {
                    ToolTip = 'Specifies the work center number of the journal line.';
                }
                field(Description; Rec.Description)
                {
                    ToolTip = 'Specifies text that describes the entry.';
                }
                field("Description 2"; Rec."Description 2")
                {
                    ToolTip = 'Specifies additional text describing the entry, or a remark about the requisition worksheet line.';
                    Visible = false;
                }
                field("Variant Code"; Rec."Variant Code")
                {
                    ToolTip = 'Specifies the variant of the item on the line.';
                    Visible = false;
                    ShowMandatory = VariantCodeMandatory;

                    trigger OnValidate()
                    var
                        Item: Record "Item";
                    begin
                        if Rec."Variant Code" = '' then
                            VariantCodeMandatory := Item.IsVariantMandatory(Rec.Type = Rec.Type::Item, Rec."No.");
                    end;
                }
                field("Shortcut Dimension 1 Code"; Rec."Shortcut Dimension 1 Code")
                {
                    ApplicationArea = Dimensions;
                    ToolTip = 'Specifies the code for Shortcut Dimension 1, which is one of two global dimension codes that you set up in the General Ledger Setup window.';
                    Visible = false;
                }
                field("Shortcut Dimension 2 Code"; Rec."Shortcut Dimension 2 Code")
                {
                    ApplicationArea = Dimensions;
                    ToolTip = 'Specifies the code for Shortcut Dimension 2, which is one of two global dimension codes that you set up in the General Ledger Setup window.';
                    Visible = false;
                }
                field("Location Code"; Rec."Location Code")
                {
                    ApplicationArea = Location;
                    ToolTip = 'Specifies a code for an inventory location where the items that are being ordered will be registered.';
                    Visible = false;
                }
                field(Quantity; Rec.Quantity)
                {
                    ToolTip = 'Specifies the number of units of the item.';
                }
                field("Unit of Measure Code"; Rec."Unit of Measure Code")
                {
                    ToolTip = 'Specifies how each unit of the item or resource is measured, such as in pieces or hours. By default, the value in the Base Unit of Measure field on the item or resource card is inserted.';
                }
                field("Vendor No."; Rec."Vendor No.")
                {
                    ToolTip = 'Specifies the number of the vendor who will ship the items in the purchase order.';

                    trigger OnValidate()
                    begin
                        OfferOperationSubcontractorChange();
                        ReqJnlManagement.GetDescriptionAndRcptName(Rec, Description2, BuyFromVendorName);
                    end;
                }
                field("Order Address Code"; Rec."Order Address Code")
                {
                    ToolTip = 'Specifies the order address of the related vendor.';
                    Visible = false;
                }
                field("Vendor Item No."; Rec."Vendor Item No.")
                {
                    ToolTip = 'Specifies the number that the vendor uses for this item.';
                }
                field("Sell-to Customer No."; Rec."Sell-to Customer No.")
                {
                    ToolTip = 'Specifies the number of the customer.';
                    Visible = false;
                }
                field("Ship-to Code"; Rec."Ship-to Code")
                {
                    ToolTip = 'Specifies a code for an alternate shipment address if you want to ship to another address than the one that has been entered automatically. This field is also used in case of drop shipment.';
                    Visible = false;
                }
                field("Currency Code"; Rec."Currency Code")
                {
                    AssistEdit = true;
                    ToolTip = 'Specifies the currency code for the requisition lines.';
                    Visible = false;

                    trigger OnAssistEdit()
                    var
                        ChangeExchangeRate: Page "Change Exchange Rate";
                    begin
                        ChangeExchangeRate.SetParameter(Rec."Currency Code", Rec."Currency Factor", WorkDate());
                        if ChangeExchangeRate.RunModal() = ACTION::OK then
                            Rec.Validate("Currency Factor", ChangeExchangeRate.GetParameter());

                        Clear(ChangeExchangeRate);
                    end;
                }
                field("Direct Unit Cost"; Rec."Direct Unit Cost")
                {
                    ToolTip = 'Specifies the cost of one unit of the selected item or resource.';
                }
                field("Line Discount %"; Rec."Line Discount %")
                {
                    ToolTip = 'Specifies the discount percentage used to calculate the purchase line discount.';
                    Visible = false;
                }
                field("Order Date"; Rec."Order Date")
                {
                    ToolTip = 'Specifies the order date that will apply to the requisition worksheet line.';
                    Visible = false;
                }
                field("Due Date"; Rec."Due Date")
                {
                    ToolTip = 'Specifies the date when you can expect to receive the items.';
                }
                field("Requester ID"; Rec."Requester ID")
                {
                    LookupPageID = "User Lookup";
                    ToolTip = 'Specifies the ID of the user who is ordering the items on the line.';
                    Visible = false;
                }
                field(Confirmed; Rec.Confirmed)
                {
                    ToolTip = 'Specifies whether the items on the line have been approved for purchase.';
                    Visible = false;
                }
                field("Subc. Standard Task Code"; Rec."Subc. Standard Task Code")
                {
                    Editable = false;
                    ToolTip = 'Specifies the standard task code associated with the subcontracting operation.';
                }
            }
            group(Control20)
            {
                ShowCaption = false;
                fixed(Control1901776201)
                {
                    ShowCaption = false;
                    group(Control1902759801)
                    {
                        Caption = 'Description';
                        field(Description2; Description2)
                        {
                            Editable = false;
                            ShowCaption = false;
                            ToolTip = 'Specifies an additional part of the worksheet description.';
                        }
                    }
                    group("Buy-from Vendor Name")
                    {
                        Caption = 'Buy-from Vendor Name';
                        field(BuyFromVendorName; BuyFromVendorName)
                        {
                            Caption = 'Buy-from Vendor Name';
                            Editable = false;
                            ToolTip = 'Specifies the vendor''s name.';
                        }
                    }
                }
            }
        }
        area(factboxes)
        {
            systempart(Control1900383207; Links)
            {
                ApplicationArea = RecordLinks;
                Visible = false;
            }
            systempart(Control1905767507; Notes)
            {
                ApplicationArea = Notes;
                Visible = false;
            }
        }
    }

    actions
    {
        area(navigation)
        {
            group(Line)
            {
                Caption = 'Line';
                Image = Line;
                action(ShowPurchaseOrder)
                {
                    Caption = 'Show purchase order';
                    Enabled = CanShowPurchaseOrder;
                    Image = Document;
                    ToolTip = 'Open the purchase order referenced by the current worksheet line.';

                    trigger OnAction()
                    var
                        PurchaseHeader: Record "Purchase Header";
                        MissingOrderErr: Label 'Purchase order %1 referenced by worksheet line %2 no longer exists.', Comment = '%1 = purchase order number, %2 = worksheet line number';
                    begin
                        if not PurchaseHeader.Get(PurchaseHeader."Document Type"::Order, Rec."Ref. Order No.") then
                            Error(MissingOrderErr, Rec."Ref. Order No.", Rec."Line No.");
                        Page.Run(Page::"Purchase Order", PurchaseHeader);
                    end;
                }
                action(Card)
                {
                    Caption = 'Card';
                    Image = EditLines;
                    RunObject = Codeunit "Req. Wksh.-Show Card";
                    ShortCutKey = 'Shift+F7';
                    ToolTip = 'View or change detailed information about the record on the document or journal line.';
                }
                action(ItemTrackingLines)
                {
                    ApplicationArea = ItemTracking;
                    Caption = 'Item Tracking Lines';
                    Image = ItemTrackingLines;
                    ShortCutKey = 'Ctrl+Alt+I';
                    ToolTip = 'View or edit serial, lot and package numbers that are assigned to the item on the document or journal line.';

                    trigger OnAction()
                    begin
                        Rec.OpenItemTrackingLines();
                    end;
                }
                action(Dimensions)
                {
                    AccessByPermission = TableData Dimension = R;
                    ApplicationArea = Dimensions;
                    Caption = 'Dimensions';
                    Image = Dimensions;
                    ShortCutKey = 'Alt+D';
                    ToolTip = 'View or edit dimensions, such as area, project, or department, that you can assign to sales and purchase documents to distribute costs and analyze transaction history.';

                    trigger OnAction()
                    begin
                        Rec.ShowDimensions();
                        CurrPage.SaveRecord();
                    end;
                }
            }
        }
        area(processing)
        {
            group("Functions")
            {
                Caption = 'Functions';
                Image = "Action";
                action("Calculate Subcontracts")
                {
                    Caption = 'Calculate Subcontracts';
                    Ellipsis = true;
                    Image = Calculate;
                    ToolTip = 'Calculate the external work centers that are managed by a supplier under contract.';

                    trigger OnAction()
                    var
                        CalculateSubContract: Report "Subc. Calculate Subcontracts";
                    begin
                        CalculateSubContract.SetWkShLine(Rec);
                        CalculateSubContract.RunModal();
                    end;
                }
                action(AssignPurchaseOrder)
                {
                    Caption = 'Assign purchase order';
                    Image = Purchase;
                    ToolTip = 'Select an open purchase order for the current new subcontracting suggestion.';

                    trigger OnAction()
                    var
                        PurchaseHeader: Record "Purchase Header";
                    begin
                        // Look up before saving: a modal page cannot open once SaveRecord has written in this transaction.
                        if not Rec.LookupPurchaseOrderTarget(PurchaseHeader) then
                            exit;
                        CurrPage.SaveRecord();
                        Rec.SetPurchaseOrderTarget(PurchaseHeader."No.");
                    end;
                }
                action(ClearPurchaseOrder)
                {
                    Caption = 'Clear purchase order target';
                    Image = Cancel;
                    ToolTip = 'Remove the selected purchase order from the current new suggestion.';

                    trigger OnAction()
                    begin
                        if not Rec.HasPurchaseOrderTarget() then
                            exit;

                        CurrPage.SaveRecord();
                        Rec.ClearPurchaseOrderTarget();
                        Rec.Modify(true);
                    end;
                }
                action(AcceptAllActionMessages)
                {
                    Caption = 'Accept all action messages';
                    Image = Approve;
                    ToolTip = 'Select Accept Action Message on the selected lines. If only one line is selected, all lines that match the filters in the current worksheet batch are updated.';

                    trigger OnAction()
                    begin
                        SetAcceptActionMessages(true);
                    end;
                }
                action(ClearAllAcceptances)
                {
                    Caption = 'Clear all acceptances';
                    Image = ClearFilter;
                    ToolTip = 'Clear Accept Action Message on the selected lines. If only one line is selected, all lines that match the filters in the current worksheet batch are updated.';

                    trigger OnAction()
                    begin
                        SetAcceptActionMessages(false);
                    end;
                }
                action(CarryOutActionMessage)
                {
                    Caption = 'Carry Out Action Message';
                    Ellipsis = true;
                    Image = CarryOutActionMessage;
                    ToolTip = 'Use a batch job to help you create actual supply orders from the order proposals.';

                    trigger OnAction()
                    begin
                        CarryOutActionMsg();
                    end;
                }
            }
        }
        area(Promoted)
        {
            group(Category_Process)
            {
                Caption = 'Process', Comment = 'Generated from the PromotedActionCategories property index 1.';

                actionref("Calculate Subcontracts_Promoted"; "Calculate Subcontracts")
                {
                }
                actionref(AcceptAllActionMessages_Promoted; AcceptAllActionMessages)
                {
                }
                actionref(ClearAllAcceptances_Promoted; ClearAllAcceptances)
                {
                }
                actionref(CarryOutActionMessage_Promoted; CarryOutActionMessage)
                {
                }
            }
            group(Category_Category4)
            {
                Caption = 'Line', Comment = 'Generated from the PromotedActionCategories property index 3.';

                actionref(ItemTrackingLines_Promoted; ItemTrackingLines)
                {
                }
                actionref(Dimensions_Promoted; Dimensions)
                {
                }
            }
            group(Category_Report)
            {
                Caption = 'Report', Comment = 'Generated from the PromotedActionCategories property index 2.';
            }
        }
    }

    trigger OnAfterGetCurrRecord()
    begin
        ReqJnlManagement.GetDescriptionAndRcptName(Rec, Description2, BuyFromVendorName);
        UpdateCanShowPurchaseOrder();
    end;

    trigger OnAfterGetRecord()
    var
        Item: Record Item;
    begin
        if Rec."Variant Code" = '' then
            VariantCodeMandatory := Item.IsVariantMandatory(Rec.Type = Rec.Type::Item, Rec."No.");
        UpdateCanShowPurchaseOrder();
    end;

    trigger OnNewRecord(BelowxRec: Boolean)
    begin
        ReqJnlManagement.SetUpNewLine(Rec, xRec);
    end;

    trigger OnOpenPage()
    var
        SubcFeatureTelemetry: Codeunit "Subc. Feature Telemetry";
        JnlSelected: Boolean;
    begin
        OpenedFromBatch := (Rec."Journal Batch Name" <> '') and (Rec."Worksheet Template Name" = '');
        if OpenedFromBatch then begin
            CurrentJnlBatchName := Rec."Journal Batch Name";
            ReqJnlManagement.OpenJnl(CurrentJnlBatchName, Rec);
        end else begin
            ReqJnlManagement.WkshTemplateSelection(
                PAGE::"Subc. Subcontracting Worksheet", false, "Req. Worksheet Template Type"::Subcontracting, Rec, JnlSelected);
            if not JnlSelected then
                Error('');
            ReqJnlManagement.OpenJnl(CurrentJnlBatchName, Rec);
        end;

        SubcFeatureTelemetry.LogFeatureUptakeDiscovered();
    end;

    var
        ReqJnlManagement: Codeunit ReqJnlManagement;
        CurrentJnlBatchName: Code[10];
        OpenedFromBatch: Boolean;
        VariantCodeMandatory: Boolean;
        CanShowPurchaseOrder: Boolean;
        UpdateSubcontractorQst: Label 'Do you want to update the subcontractor on operation %1 of production order %2 from %3 to %4?', Comment = '%1 = operation number, %2 = production order number, %3 = current operation subcontractor, %4 = replacement vendor number';
        OperationChangedErr: Label 'Operation %1 of production order %2 has changed. Reopen the worksheet and try again.', Comment = '%1 = operation number, %2 = production order number';

    protected var
        Description2: Text[100];
        BuyFromVendorName: Text[100];

    local procedure OfferOperationSubcontractorChange()
    var
        Routing, Snapshot: Record "Prod. Order Routing Line";
        ProductionLine, LineSnapshot: Record "Prod. Order Line";
        WorkCenter: Record "Work Center";
        ReqLineExtension: Codeunit "Subc. Req.Line Extension";
        ConfirmManagement: Codeunit "Confirm Management";
        SubcontractingManagement: Codeunit "Subcontracting Management";
#if not CLEAN28
#pragma warning disable AL0432
        FeatureFlagHandler: Codeunit "Subc. Feature Flag Handler";
#pragma warning restore AL0432
#endif
        CurrentVendor: Code[20];
        WorkCenterRowVersion: BigInteger;
    begin
#if not CLEAN28
#pragma warning disable AL0432
        if not FeatureFlagHandler.IsSubcontractingEnabled() then
#pragma warning restore AL0432
            exit;
#endif
        if (Rec."Vendor No." = '') or (xRec."Vendor No." = '') or
           (Rec."Vendor No." = xRec."Vendor No.") or not ReqLineExtension.IsProductionSuggestion(Rec)
        then
            exit;
        if not GetLinkedOperation(Routing, ProductionLine) then
            exit;
        CurrentVendor := Routing.GetEffectiveSubcontractorNo();
        if (CurrentVendor = '') or (CurrentVendor = Rec."Vendor No.") then
            exit;
        WorkCenter.Get(Routing."No.");
        WorkCenterRowVersion := WorkCenter.SystemRowVersion;
        Snapshot := Routing;
        LineSnapshot := ProductionLine;
        if not ConfirmManagement.GetResponseOrDefault(
             StrSubstNo(UpdateSubcontractorQst, Routing."Operation No.", Routing."Prod. Order No.", CurrentVendor, Rec."Vendor No."), false)
        then
            exit;

        SubcontractingManagement.ProtectOperationChange(Routing);
        ProductionLine.ReadIsolation := IsolationLevel::UpdLock;
        Routing.ReadIsolation := IsolationLevel::UpdLock;
        WorkCenter.ReadIsolation := IsolationLevel::UpdLock;
        if not GetLinkedOperation(Routing, ProductionLine) then
            Error(OperationChangedErr, Snapshot."Operation No.", Snapshot."Prod. Order No.");
        WorkCenter.Get(Routing."No.");
        if (Routing.SystemRowVersion <> Snapshot.SystemRowVersion) or
           (ProductionLine.SystemRowVersion <> LineSnapshot.SystemRowVersion) or
           (WorkCenter.SystemRowVersion <> WorkCenterRowVersion) or
           (Routing.GetEffectiveSubcontractorNo() <> CurrentVendor)
        then
            Error(OperationChangedErr, Snapshot."Operation No.", Snapshot."Prod. Order No.");
        Routing.SetOperationSubcontractor(Rec."Vendor No.");
    end;

    local procedure GetLinkedOperation(var Routing: Record "Prod. Order Routing Line"; var ProductionLine: Record "Prod. Order Line"): Boolean
    var
        SubcontractingManagement: Codeunit "Subcontracting Management";
    begin
        if (Rec."Ref. Order Type" = Rec."Ref. Order Type"::"Prod. Order") and
           ((Rec."Ref. Order Status" <> Rec."Ref. Order Status"::Released) or
            (Rec."Ref. Order No." <> Rec."Prod. Order No."))
        then
            exit(false);
        if not ProductionLine.Get(ProductionLine.Status::Released, Rec."Prod. Order No.", Rec."Prod. Order Line No.") then
            exit(false);
        SubcontractingManagement.CheckSubcontractingSuggestionIdentity(Rec, ProductionLine);
        if (ProductionLine."Routing No." <> Rec."Routing No.") or
           (ProductionLine."Routing Reference No." <> Rec."Routing Reference No.")
        then
            exit(false);
        if not Routing.Get(Routing.Status::Released, Rec."Prod. Order No.", Rec."Routing Reference No.", Rec."Routing No.", Rec."Operation No.") then
            exit(false);
        exit((Routing.Type = Routing.Type::"Work Center") and (Routing."Routing Status" < Routing."Routing Status"::Finished) and
             (Routing."No." = Rec."Work Center No.") and (Routing."Work Center No." = Rec."Work Center No."));
    end;

    local procedure UpdateCanShowPurchaseOrder()
    begin
        CanShowPurchaseOrder := (Rec."Ref. Order Type" = Rec."Ref. Order Type"::Purchase) and (Rec."Ref. Order No." <> '');
    end;

    local procedure CurrentJnlBatchNameOnAfterVali()
    begin
        CurrPage.SaveRecord();
        ReqJnlManagement.SetName(CurrentJnlBatchName, Rec);
        CurrPage.Update(false);
    end;

    local procedure SetAcceptActionMessages(Accept: Boolean)
    var
        RequisitionLine: Record "Requisition Line";
    begin
        CurrPage.SaveRecord();
        CurrPage.SetSelectionFilter(RequisitionLine);
        if RequisitionLine.Count() <= 1 then
            RequisitionLine.Copy(Rec);
        if ReqJnlManagement.SetAcceptActionMessages(RequisitionLine, Accept) then
            CurrPage.Update(false);
    end;

    local procedure CarryOutActionMsg()
    var
        CarryOutActionMsgReq: Report "Carry Out Action Msg. - Req.";
        IsHandled: Boolean;
    begin
        IsHandled := false;
        OnBeforeCarryOutActionMsg(Rec, IsHandled);
        if IsHandled then
            exit;

        CarryOutActionMsgReq.SetReqWkshLine(Rec);
        CarryOutActionMsgReq.RunModal();
    end;

    [IntegrationEvent(false, false)]
    local procedure OnBeforeCarryOutActionMsg(var RequisitionLine: Record "Requisition Line"; var IsHandled: Boolean);
    begin
    end;
}