// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Purchases.Vendor;

#if not CLEAN30
using System.Environment.Configuration;
#endif

codeunit 1384 "Vendor Bank Account Mgt."
{
    Access = Public;

#if not CLEAN30
    var
        FeatureKeyTok: Label 'InvoiceSpecificVendorBankAccount', Locked = true, MaxLength = 50;

    [Obsolete('The invoice-specific vendor bank account feature will always be enabled.', '30.0')]
    procedure IsInvoiceSpecificVendorBankAccountEnabled(): Boolean
    var
        FeatureManagementFacade: Codeunit "Feature Management Facade";
        IsEnabled: Boolean;
    begin
        IsEnabled := FeatureManagementFacade.IsEnabled(GetFeatureKey(), false);
        OnAfterIsInvoiceSpecificVendorBankAccountEnabled(IsEnabled);
        exit(IsEnabled);
    end;

    [Obsolete('The invoice-specific vendor bank account feature will always be enabled.', '30.0')]
    procedure GetFeatureKey(): Text[50]
    begin
        exit(FeatureKeyTok);
    end;

    [Obsolete('The invoice-specific vendor bank account feature will always be enabled.', '30.0')]
    [IntegrationEvent(false, false)]
    local procedure OnAfterIsInvoiceSpecificVendorBankAccountEnabled(var IsEnabled: Boolean)
    begin
    end;
#endif
}
