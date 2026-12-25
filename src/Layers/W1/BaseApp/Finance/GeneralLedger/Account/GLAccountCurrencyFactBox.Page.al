// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Finance.GeneralLedger.Account;

using System.Utilities;

/// <summary>
/// A FactBox page displaying source currency information for a G/L account.
/// This page shows the balances and currency details for different currencies in which entries have been posted to the account.
/// </summary>
page 590 "G/L Account Currency FactBox"
{
    Caption = 'Source Currencies';
    Editable = false;
    PageType = ListPart;
    SourceTable = "G/L Account Source Currency";

    layout
    {
        area(content)
        {
            repeater(Control1)
            {
                ShowCaption = false;
                field("Currency Code"; Rec."Currency Code")
                {
                    ApplicationArea = Basic, Suite;
                }
                field("Balance at Date"; Rec."Balance at Date")
                {
                    ApplicationArea = Basic, Suite;
                }
                field("Source Curr. Balance at Date"; Rec."Source Curr. Balance at Date")
                {
                    ApplicationArea = Basic, Suite;
                }
                field("Entries Exists"; Rec."Entries Exists")
                {
                    ApplicationArea = Basic, Suite;
                }
            }
        }
    }

    actions
    {
    }

    trigger OnFindRecord(Which: Text): Boolean
    begin
        SetBalanceAtDateFilter();
        exit(Rec.Find(Which));
    end;

    local procedure SetBalanceAtDateFilter()
    var
        Calendar: Record Date;
        BalanceDate: Date;
        DateFilter: Text;
        CurrentFilterGroup: Integer;
    begin
        CurrentFilterGroup := Rec.FilterGroup();
        Rec.FilterGroup(4);
        DateFilter := Rec.GetFilter("Date Filter");
        if DateFilter <> '' then begin
            // The at-date FlowFields use upperlimit("Date Filter"), which accepts only a single range,
            // so replace the filter with a range ending on the last date (normal or closing) it covers.
            Calendar.SetRange("Period Type", Calendar."Period Type"::Date);
            Calendar.SetFilter("Period End", DateFilter);
            if Calendar.FindLast() then
                BalanceDate := Calendar."Period End";
            Calendar.SetRange("Period End");
            Calendar.SetFilter("Period Start", DateFilter);
            if Calendar.FindLast() then
                if Calendar."Period Start" > BalanceDate then
                    BalanceDate := Calendar."Period Start";
            if BalanceDate <> 0D then
                Rec.SetRange("Date Filter", 0D, BalanceDate);
        end;
        Rec.FilterGroup(CurrentFilterGroup);
    end;
}

