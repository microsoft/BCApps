// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Inventory.Availability;

using Microsoft.Inventory.Requisition;

page 99000959 "Order Promising Lines"
{
    Caption = 'Order Promising Lines';
    DataCaptionExpression = AvailabilityMgt.GetCaption();
    InsertAllowed = false;
    PageType = Worksheet;
    RefreshOnActivate = true;
    SourceTable = "Order Promising Line";
    SourceTableTemporary = true;
    SourceTableView = sorting("Requested Shipment Date");

    layout
    {
        area(content)
        {
            group(Control17)
            {
                ShowCaption = false;
                field(CrntSourceID; CrntSourceID)
                {
                    ApplicationArea = OrderPromising;
                    Caption = 'No.';
                    Editable = false;
                    ToolTip = 'Specifies the number of the item.';
                }
            }
            repeater(Control16)
            {
                Editable = true;
                ShowCaption = false;
                field("Item No."; Rec."Item No.")
                {
                    ApplicationArea = OrderPromising;
                    Editable = false;
                }
                field(Description; Rec.Description)
                {
                    ApplicationArea = OrderPromising;
                    Editable = false;
                }
                field("Requested Delivery Date"; Rec."Requested Delivery Date")
                {
                    ApplicationArea = OrderPromising;
                    Editable = false;
                }
                field("Requested Shipment Date"; Rec."Requested Shipment Date")
                {
                    ApplicationArea = OrderPromising;
                }
                field("Planned Delivery Date"; Rec."Planned Delivery Date")
                {
                    ApplicationArea = OrderPromising;
                }
                field("Original Shipment Date"; Rec."Original Shipment Date")
                {
                    ApplicationArea = OrderPromising;
                    Editable = false;
                }
                field("Earliest Shipment Date"; Rec."Earliest Shipment Date")
                {
                    ApplicationArea = OrderPromising;
                }
                field(Quantity; Rec.Quantity)
                {
                    ApplicationArea = OrderPromising;
                    Editable = false;
                }
                field("Required Quantity"; Rec."Required Quantity")
                {
                    ApplicationArea = OrderPromising;
                    Editable = false;
                }
                field(CalcAvailability; Rec.CalcAvailability())
                {
                    ApplicationArea = OrderPromising;
                    AutoFormatType = 0;
                    Caption = 'Availability';
                    DecimalPlaces = 0 : 5;
                    ToolTip = 'Specifies how many units of the item on the order promising line are available.';
                }
                field("Unavailability Date"; Rec."Unavailability Date")
                {
                    ApplicationArea = OrderPromising;
                    Editable = false;
                }
                field("Unavailable Quantity"; Rec."Unavailable Quantity")
                {
                    ApplicationArea = OrderPromising;
                    Editable = false;
                }
                field("Unit of Measure Code"; Rec."Unit of Measure Code")
                {
                    ApplicationArea = OrderPromising;
                    Editable = false;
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
            group("&Calculate")
            {
                Caption = '&Calculate';
                Image = Calculate;
                action(AvailableToPromise)
                {
                    ApplicationArea = OrderPromising;
                    Caption = 'Available-to-Promise';
                    Image = AvailableToPromise;
                    ToolTip = 'Calculate the delivery date of the customer''s order because the items are available, either in inventory or on planned receipts, based on the reservation system. The function performs an availability check of the unreserved quantities in inventory with regard to planned production, purchases, transfers, and sales returns.';

                    trigger OnAction()
                    begin
                        RunCalculation(false);
                    end;
                }
                action(CapableToPromise)
                {
                    ApplicationArea = OrderPromising;
                    Caption = 'Capable-to-Promise';
                    Image = CapableToPromise;
                    ToolTip = 'Calculate the earliest date that the item can be available if it is to be produced, purchased, or transferred, assuming that the item is not in inventory and no orders are scheduled. This function is useful for "what if" scenarios.';

                    trigger OnAction()
                    begin
                        RunCalculation(true);
                    end;
                }
            }
        }
        area(processing)
        {
            action(AcceptButton)
            {
                ApplicationArea = OrderPromising;
                Caption = '&Accept';
                Enabled = AcceptButtonEnable;
                Image = Approve;
                ToolTip = 'Accept the earliest shipment date available.';

                trigger OnAction()
                var
                    ReqLine: Record "Requisition Line";
                begin
                    if RestartPending then
                        Error(RestartNotCompletedErr);
                    if Restarted then
                        if LinesHiddenByFilters() then
                            Error(ClearFiltersBeforeAcceptErr);
                    AvailabilityMgt.UpdateSource(Rec);
                    ReqLine.SetCurrentKey("Order Promising ID", "Order Promising Line ID", "Order Promising Line No.");
                    ReqLine.SetRange("Order Promising ID", CrntSourceID);
                    ReqLine.ModifyAll("Accept Action Message", true);
                    OnAcceptButtonOnActionOnBeforeClosePage(Rec, CrntSourceType, CrntSourceID, OrderPromisingCalculationDone);
                    // Set only after the source has been updated, so a failed Accept still cleans up the results on close.
                    Accepted := true;
                    CurrPage.Close();
                end;
            }
        }
        area(Promoted)
        {
            group(Category_Process)
            {
                Caption = 'Process';

                actionref(AcceptButton_Promoted; AcceptButton)
                {
                }
                actionref(AvailableToPromise_Promoted; AvailableToPromise)
                {
                }
                actionref(CapableToPromise_Promoted; CapableToPromise)
                {
                }
            }
        }
    }

    trigger OnClosePage()
    begin
        if not Accepted then
            CleanUpNotAcceptedResults();
    end;

    trigger OnInit()
    begin
        AcceptButtonEnable := true;
    end;

    trigger OnOpenPage()
    begin
        OrderPromisingCalculationDone := false;
        Accepted := false;
        RestartPending := false;
        Restarted := false;
        InitialSourceType := CrntSourceType;
        SourceTypeFilter := Rec.GetFilter("Source Type");
        SourceIDFilter := Rec.GetFilter("Source ID");
        SourceLineNoFilter := Rec.GetFilter("Source Line No.");
        LoadSourceLines(Rec, CrntSourceType, CrntSourceID, AvailabilityMgt, AcceptButtonEnable);
    end;

    var
        AvailabilityMgt: Codeunit AvailabilityManagement;
        Accepted: Boolean;
        CrntSourceID: Code[20];
        CrntSourceType: Enum "Order Promising Line Source Type";
        InitialSourceType: Enum "Order Promising Line Source Type";
        SourceTypeFilter: Text;
        SourceIDFilter: Text;
        SourceLineNoFilter: Text;
        AcceptButtonEnable: Boolean;
        OrderPromisingCalculationDone: Boolean;
        RestartPending: Boolean;
        Restarted: Boolean;
        StartNewCalculationQst: Label 'Do you want to start a new calculation? The dates shown in this window will be replaced.';
        RestartNotCompletedErr: Label 'The new calculation was not completed. Run Available-to-Promise or Capable-to-Promise again before you accept the dates.';
        ClearFiltersBeforeAcceptErr: Label 'The new calculation includes lines that are hidden by the filters in this window. Remove the filters before you accept the dates.';

    procedure SetSource(SourceType: Enum "Order Promising Line Source Type")
    begin
        CrntSourceType := SourceType;
    end;

    local procedure RunCalculation(UseCapableToPromise: Boolean)
    begin
        if not OrderPromisingCalculationDone then begin
            OrderPromisingCalculationDone := true;
            Calculate(Rec, AvailabilityMgt, CrntSourceID, UseCapableToPromise);
            exit;
        end;

        if not Confirm(StartNewCalculationQst, false) then
            exit;
        RestartOrderPromising(UseCapableToPromise);
    end;

    local procedure RestartOrderPromising(UseCapableToPromise: Boolean)
    var
        TempNewOrderPromisingLine: Record "Order Promising Line" temporary;
        NewAvailabilityMgt: Codeunit AvailabilityManagement;
        NewSourceType: Enum "Order Promising Line Source Type";
        NewSourceID: Code[20];
        NewAcceptButtonEnable: Boolean;
    begin
        // Same result as closing the page without accepting and opening it again for the same source.
        // The lines are rebuilt and calculated in a separate buffer that only has the filters the page was opened with,
        // so user filters on the page cannot hide or keep stale lines. The page lines and the current AvailabilityMgt,
        // which tracks the previous reservations, are only replaced when the new calculation succeeds,
        // because an error rolls back the database cleanup but not the page and codeunit state.
        RestartPending := true;
        CleanUpNotAcceptedResults();

        TempNewOrderPromisingLine.SetCurrentKey("Requested Shipment Date");
        SetSourceFilters(TempNewOrderPromisingLine);
        NewSourceType := InitialSourceType;
        NewSourceID := CrntSourceID;
        NewAcceptButtonEnable := true;
        LoadSourceLines(TempNewOrderPromisingLine, NewSourceType, NewSourceID, NewAvailabilityMgt, NewAcceptButtonEnable);
        Calculate(TempNewOrderPromisingLine, NewAvailabilityMgt, NewSourceID, UseCapableToPromise);

        ReplaceLines(TempNewOrderPromisingLine);
        AvailabilityMgt := NewAvailabilityMgt;
        CrntSourceType := NewSourceType;
        CrntSourceID := NewSourceID;
        AcceptButtonEnable := NewAcceptButtonEnable;
        RestartPending := false;
        Restarted := true;
        CurrPage.Update(false);
    end;

    local procedure LinesHiddenByFilters(): Boolean
    var
        TempScopeOrderPromisingLine: Record "Order Promising Line" temporary;
    begin
        // A restart calculates every line in the scope the page was opened with, but Accept only updates the visible lines.
        TempScopeOrderPromisingLine.Copy(Rec, true);
        TempScopeOrderPromisingLine.Reset();
        SetSourceFilters(TempScopeOrderPromisingLine);
        exit(TempScopeOrderPromisingLine.Count() <> Rec.Count());
    end;

    local procedure SetSourceFilters(var OrderPromisingLine: Record "Order Promising Line")
    begin
        OrderPromisingLine.SetFilter("Source Type", SourceTypeFilter);
        OrderPromisingLine.SetFilter("Source ID", SourceIDFilter);
        OrderPromisingLine.SetFilter("Source Line No.", SourceLineNoFilter);
    end;

    local procedure ReplaceLines(var TempNewOrderPromisingLine: Record "Order Promising Line" temporary)
    var
        TempAllOrderPromisingLine: Record "Order Promising Line" temporary;
    begin
        // Shares the page's temporary table without its filters, so every old line is removed and the page filters stay intact.
        TempAllOrderPromisingLine.Copy(Rec, true);
        TempAllOrderPromisingLine.Reset();
        TempAllOrderPromisingLine.DeleteAll();

        TempNewOrderPromisingLine.Reset();
        if TempNewOrderPromisingLine.FindSet() then
            repeat
                TempAllOrderPromisingLine := TempNewOrderPromisingLine;
                TempAllOrderPromisingLine.Insert();
            until TempNewOrderPromisingLine.Next() = 0;
    end;

    local procedure Calculate(var OrderPromisingLine: Record "Order Promising Line"; var CalcAvailabilityMgt: Codeunit AvailabilityManagement; var OrderPromisingID: Code[20]; UseCapableToPromise: Boolean)
    begin
        if UseCapableToPromise then
            CalcAvailabilityMgt.CalcCapableToPromise(OrderPromisingLine, OrderPromisingID)
        else
            CalcAvailabilityMgt.CalcAvailableToPromise(OrderPromisingLine);
    end;

    local procedure LoadSourceLines(var OrderPromisingLine: Record "Order Promising Line"; var SourceType: Enum "Order Promising Line Source Type"; var SourceID: Code[20]; var SourceAvailabilityMgt: Codeunit AvailabilityManagement; var SourceAcceptButtonEnable: Boolean)
    begin
        if OrderPromisingLine.GetFilter("Source ID") <> '' then
            OnOpenPageOnSetSource(OrderPromisingLine, SourceType, SourceID, SourceAvailabilityMgt, SourceAcceptButtonEnable);
    end;

    local procedure CleanUpNotAcceptedResults()
    var
        CapableToPromiseMgt: Codeunit "Capable to Promise";
    begin
        CapableToPromiseMgt.RemoveReqLines(CrntSourceID, 0, 0, true);
        AvailabilityMgt.CancelReservations();
    end;

    [IntegrationEvent(false, false)]
    local procedure OnAcceptButtonOnActionOnBeforeClosePage(var OrderPromisingLine: Record "Order Promising Line"; CrntSourceType: Enum "Order Promising Line Source Type"; CrntSourceID: Code[20]; OrderPromisingCalculationDone: Boolean)
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnOpenPageOnSetSource(var OrderPromisingLine: Record "Order Promising Line"; var CrntSourceType: Enum "Order Promising Line Source Type"; var CrntSourceID: Code[20]; var AvailabilityMgt: Codeunit AvailabilityManagement; var AcceptButtonEnable: Boolean)
    begin
    end;
}
