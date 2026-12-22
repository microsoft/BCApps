// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Purchases.Test;

#if not CLEAN30
using Microsoft.Purchases.Vendor;
#endif

codeunit 134656 "ERM Vendor Bank Acc Purch Doc"
{
    Subtype = Test;
    TestPermissions = Disabled;

#if not CLEAN30
    var
        Assert: Codeunit Assert;
        LibraryVendorBankAccFeat: Codeunit "Library - Vendor Bank Acc Feat";

    [Test]
    [Obsolete('The invoice-specific vendor bank account feature will always be enabled.', '30.0')]
    procedure FeatureSwitchOnAndOff()
    var
        VendorBankAccountMgt: Codeunit "Vendor Bank Account Mgt.";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 665597] The feature check follows the same bound switch from enabled to disabled.
        Initialize();

        // [GIVEN] The switch is set to enable the feature.
        LibraryVendorBankAccFeat.SetEnabled(true);

        // [WHEN] The switch is bound.
        BindSubscription(LibraryVendorBankAccFeat);

        // [THEN] The feature is enabled.
        Assert.IsTrue(VendorBankAccountMgt.IsInvoiceSpecificVendorBankAccountEnabled(), '');

        // [WHEN] The switch is turned off without rebinding.
        LibraryVendorBankAccFeat.SetEnabled(false);

        // [THEN] The feature is disabled.
        Assert.IsFalse(VendorBankAccountMgt.IsInvoiceSpecificVendorBankAccountEnabled(), '');
        UnbindSubscription(LibraryVendorBankAccFeat);
    end;

    local procedure Initialize()
    begin
        Clear(LibraryVendorBankAccFeat);
    end;
#endif
}
