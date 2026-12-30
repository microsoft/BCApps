namespace Microsoft.Bank.StatementImport.Yodlee;

using System.Security.AccessControl;

permissionsetextension 14538 "D365 BUS FULL ACCESS - Envestnet Yodlee Bank Feeds" extends "D365 BUS FULL ACCESS"
{
    Permissions = tabledata "MS - Yodlee Bank Acc. Link" = RIMD,
                  tabledata "MS - Yodlee Bank Service Setup" = RIMD,
#if not CLEAN30
#pragma warning disable AL0432
                  tabledata "MS - Yodlee Bank Session" = RIMD,
#pragma warning restore AL0432
#endif
                  tabledata "MS - Yodlee Data Exchange Def" = RIMD;
}
