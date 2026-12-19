// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Integration.Shopify;

page 30151 "Shpfy Return"
{
    ApplicationArea = All;
    Caption = 'Shopify Return';
    PageType = Document;
    SourceTable = "Shpfy Return Header";
    UsageCategory = None;
    InsertAllowed = false;

    layout
    {
        area(content)
        {
            group(General)
            {
                field("Return No."; Rec."Return No.")
                {
                    ApplicationArea = All;
                    ToolTip = 'Specifies the No. of the return.';
                }
                field("Shopify Order No."; Rec."Shopify Order No.")
                {
                    ApplicationArea = All;
                    ToolTip = 'Specifies the unique identifier for the order that appears on the order page in the Shopify admin and the order status page. For example, "#1001", "EN1001", or "1001-A".';
                }
                field(Status; Rec.Status)
                {
                    ApplicationArea = All;
                    ToolTip = 'Specifies the status of the return.';
                }
                field("Sell-to Customer No."; Rec."Sell-to Customer No.")
                {
                    ApplicationArea = All;
                    ToolTip = 'Specifies the value of the Sell-to Customer No. field.';
                }
                field("Sell-to Customer Name"; Rec."Sell-to Customer Full Name")
                {
                    ApplicationArea = All;
                    ToolTip = 'Specifies the value of the Sell-to Customer Name field.';
                }
                field("Bill-to Customer No."; Rec."Bill-to Customer No.")
                {
                    ApplicationArea = All;
                    ToolTip = 'Specifies the value of the Bill-to Customer No. field.';
                }
                field("Bill-to Customer Name"; Rec."Bill-to Customer Full Name")
                {
                    ApplicationArea = All;
                    ToolTip = 'Specifies the value of the Bill-to Customer Name field.';
                }
                field("Decline Reason"; Rec."Decline Reason")
                {
                    ApplicationArea = All;
                    ToolTip = 'Specifies the reason the customer''s return request was declined.';
                }
                field("Total Quantity"; Rec."Total Quantity")
                {
                    ApplicationArea = All;
                    ToolTip = 'Specifies the sum of all line item quantities for the return.';
                }
                field("Return Shipping Fee Amount"; Rec."Return Shipping Fee Amount")
                {
                    ApplicationArea = All;
                }
                field("Pres. Return Shipping Fee Amt."; Rec."Pres. Return Shipping Fee Amt.")
                {
                    ApplicationArea = All;
                    Visible = PresentmentCurrencyVisible;
                }
            }
            part(Lines; "Shpfy Return Lines")
            {
                SubPageLink = "Return Id" = field("Return Id");
            }
            group(DeclineNote)
            {
                Caption = 'Decline Note';
                Visible = HasNote;

                field("Decline Note"; Rec.GetDeclineNote())
                {
                    ApplicationArea = All;
                    ShowCaption = false;
                    ToolTip = 'Specifies the sum of all line item quantities for the return.';
                }
            }
        }
    }

    actions
    {
        area(Processing)
        {
            action(RetrievedShopifyData)
            {
                ApplicationArea = All;
                Caption = 'Retrieved Shopify Data';
                Image = Entry;
                ToolTip = 'View the data retrieved from Shopify.';

                trigger OnAction();
                var
                    DataCapture: Record "Shpfy Data Capture";
                begin
                    DataCapture.SetCurrentKey("Linked To Table", "Linked To Id");
                    DataCapture.SetRange("Linked To Table", Database::"Shpfy Return Header");
                    DataCapture.SetRange("Linked To Id", Rec.SystemId);
                    Page.Run(Page::"Shpfy Data Capture List", DataCapture);
                end;
            }
        }
        area(Promoted)
        {
            actionref(PromotedRetrievedShopifyData; RetrievedShopifyData) { }
        }
    }

    var
        HasNote: Boolean;
        PresentmentCurrencyVisible: Boolean;

    trigger OnAfterGetCurrRecord()
    begin
        HasNote := Rec."Decline Note".HasValue();
    end;

    trigger OnAfterGetRecord()
    begin
        SetPresentmentCurrencyVisibleOnLines();
    end;

    local procedure SetPresentmentCurrencyVisibleOnLines()
    var
        OrderHeader: Record "Shpfy Order Header";
    begin
        PresentmentCurrencyVisible := false;
        if not OrderHeader.Get(Rec."Order Id") then
            exit;

        PresentmentCurrencyVisible := OrderHeader.IsPresentmentCurrencyOrder();
        CurrPage.Lines.Page.ShowPresentmentCurrency(PresentmentCurrencyVisible);
    end;

}