// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Finance.TDS.TDSBase;

using Microsoft.Finance.TaxEngine.UseCaseBuilder;
using Microsoft.Purchases.Document;
using Microsoft.Purchases.History;

codeunit 18695 "TDS Stats Management"
{
    SingleInstance = true;

    var
        TDSStatsAmount: Decimal;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Tax Document Stats Mgmt.", 'OnAfterFillTotalsByTaxType', '', false, false)]
    local procedure OnAfterFillTotalsByTaxType(TotalsByTaxType: Dictionary of [Code[20], Decimal])
    var
        TDSSetup: Record "TDS Setup";
    begin
        if not TDSSetup.Get() then
            exit;

        if TotalsByTaxType.ContainsKey(TDSSetup."Tax Type") then
            TDSStatsAmount += TotalsByTaxType.Get(TDSSetup."Tax Type");
    end;

    procedure GetTDSStatsAmount(): Decimal
    begin
        exit(TDSStatsAmount);
    end;

    procedure ClearSessionVariable()
    begin
        TDSStatsAmount := 0;
    end;

    internal procedure RunOnAfterGetStatisticsAmount(PurchaseHeader: Record "Purchase Header"; var TDSAmount: Decimal)
    begin
        OnAfterGetStatisticsAmount(PurchaseHeader, TDSAmount);
    end;

    internal procedure RunOnAfterGetPartialPurchaseInvStatisticsAmount(PurchaseHeader: Record "Purchase Header"; var PartialTDSAmount: Decimal)
    begin
        OnAfterGetPartialPurchaseInvStatisticsAmount(PurchaseHeader, PartialTDSAmount);
    end;

    internal procedure RunOnAfterGetPartialPurchaseRcptStatisticsAmount(PurchaseHeader: Record "Purchase Header"; var PartialTDSAmount: Decimal)
    begin
        OnAfterGetPartialPurchaseRcptStatisticsAmount(PurchaseHeader, PartialTDSAmount);
    end;

    internal procedure RunOnAfterGetStatisticsPostedAmount(PurchInvHeader: Record "Purch. Inv. Header"; var TDSAmount: Decimal)
    begin
        OnAfterGetStatisticsPostedAmount(PurchInvHeader, TDSAmount);
    end;

    [IntegrationEvent(false, false)]
    local procedure OnAfterGetStatisticsAmount(PurchaseHeader: Record "Purchase Header"; var TDSAmount: Decimal)
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnAfterGetPartialPurchaseInvStatisticsAmount(PurchaseHeader: Record "Purchase Header"; var PartialTDSAmount: Decimal)
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnAfterGetPartialPurchaseRcptStatisticsAmount(PurchaseHeader: Record "Purchase Header"; var PartialTDSAmount: Decimal)
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnAfterGetStatisticsPostedAmount(PurchInvHeader: Record "Purch. Inv. Header"; var TDSAmount: Decimal)
    begin
    end;
}
