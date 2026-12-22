// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Purchases.Test;

#if not CLEAN30
using Microsoft.Purchases.Vendor;

codeunit 130501 "Library - Vendor Bank Acc Feat"
{
    EventSubscriberInstance = Manual;
    ObsoleteState = Pending;
    ObsoleteReason = 'The invoice-specific vendor bank account feature will always be enabled.';
    ObsoleteTag = '30.0';

    var
        Enabled: Boolean;

    procedure SetEnabled(NewEnabled: Boolean)
    begin
        Enabled := NewEnabled;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Vendor Bank Account Mgt.", OnAfterIsInvoiceSpecificVendorBankAccountEnabled, '', false, false)]
    local procedure SetFeatureEnabled(var IsEnabled: Boolean)
    begin
        IsEnabled := Enabled;
    end;
}
#endif
