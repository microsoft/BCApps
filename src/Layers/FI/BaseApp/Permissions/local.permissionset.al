namespace System.Security.AccessControl;

#if not CLEAN30
using Microsoft.Bank.Payment;
using Microsoft.Bank.Setup;
using Microsoft.FixedAssets.Depreciation;
#endif

permissionset 1001 "LOCAL"
{
    Access = Public;
    Assignable = true;
    Caption = 'Country/region-specific func.';

    IncludedPermissionSets = "LOCAL READ";

#if not CLEAN30
#pragma warning disable AL0432
    Permissions = tabledata "Depr. Diff. Posting Buffer" = IMD,
                  tabledata "Foreign Payment Types" = IMD,
                  tabledata "Ref. Payment - Exported" = IMD,
                  tabledata "Ref. Payment - Exported Buffer" = IMD,
                  tabledata "Ref. Payment - Imported" = IMD,
                  tabledata "Reference File Setup" = IMD;
#pragma warning restore AL0432
#endif
}
