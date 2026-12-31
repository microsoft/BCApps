// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Bank.Payment;

using Microsoft.Bank.BankAccount;
using Microsoft.Bank.DirectDebit;
using Microsoft.Bank.Reports;
using Microsoft.Bank.Setup;
using Microsoft.Service.Document;

permissionset 13590 "BANK PAYMENT FI - Objects"
{
    Assignable = false;
    IncludedPermissionSets = "BANK PAYMENT FI READ - Objects";
    Permissions = codeunit "Bank Nos Check FI" = X,
                  page "Payment Method Codes FI" = X,
                  codeunit "SEPA CT pain.001.001.09 FI" = X,
                  report "SEPA CT pain.001.001.09 FI" = X,
                  codeunit "Export SEPA Payment File FI" = X,
                  report "Export SEPA Payment File FI" = X,
                  page "Apply Ref. Payment FI" = X,
                  page "Bank Payments to send FI" = X,
                  tabledata "Foreign Payment Types FI" = RIMD,
                  table "Foreign Payment Types FI" = X,
                  page "Ref. Payment - Export FI" = X,
                  tabledata "Ref. Payment - Exported FI" = RIMD,
                  table "Ref. Payment - Exported FI" = X,
                  tabledata "Ref. Payment Export Buffer FI" = RIMD,
                  table "Ref. Payment Export Buffer FI" = X,
                  page "Ref. Payment - Import FI" = X,
                  report "Ref. Payment Imported FI" = X,
                  tabledata "Ref. Payment - Imported FI" = RIMD,
                  table "Ref. Payment - Imported FI" = X,
                  codeunit "Ref. Payment Management FI" = X,
                  report "Suggest Bank Payments FI" = X,
                  report "Export Ref. Payment -  LMP FI" = X,
                  report "Export Ref. Payment -  LUM FI" = X,
                  report "Import Ref. Payment FI" = X,
                  report "Payment FI" = X,
                  page "Bank Reference File Setup FI" = X,
                  page "Input Dialog FI" = X,
                  tabledata "Reference File Setup FI" = RIMD,
                  table "Reference File Setup FI" = X,
                  codeunit "Service Payment References FI" = X,
                  codeunit "Banking Payments Events FI" = X,
                  codeunit "Banking Payments Posting FI" = X,
                  codeunit "Suggest Vendor Payments FI" = X,
                  codeunit "Banking Payments References FI" = X,
#if not CLEAN30
                  codeunit "Banking Payments Update FI" = X,
#endif
                  codeunit "Banking Payments Tags FI" = X;
}
