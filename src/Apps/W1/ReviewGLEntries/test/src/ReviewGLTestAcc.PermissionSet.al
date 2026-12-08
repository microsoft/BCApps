namespace Microsoft.Test.Finance.GeneralLedger.Review;

using Microsoft.Finance.GeneralLedger.Account;

permissionset 139935 "Review GL Test Acc."
{
    Assignable = true;

    // Direct read on G/L Account lets the Review G/L Entries page compute its caption, so a test can reach the G/L Entry read.
    Permissions = tabledata "G/L Account" = R;
}
