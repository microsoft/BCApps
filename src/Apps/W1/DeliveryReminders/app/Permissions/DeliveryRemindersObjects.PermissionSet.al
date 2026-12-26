// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Purchases.DeliveryReminders;

permissionset 11820 "Delivery Reminders Objects"
{
    Access = Internal;
    Assignable = false;

    Permissions = table "Purch. Deliv. Rem. Header" = X,
                  table "Purch. Deliv. Rem. Line" = X,
                  table "Iss. Purch. Deliv. Rem. Header" = X,
                  table "Iss. Purch. Deliv. Rem. Line" = X,
                  table "Purch. Del. Rem. Ledger Entry" = X,
                  table "Purch. Del. Rem. Comment Line" = X,
                  table "Purch. Deliv. Rem. Term" = X,
                  table "Purch. Deliv. Rem. Level" = X,
                  table "Purch. Deliv. Rem. Text" = X,
                  page "Purch. Deliv. Reminder" = X,
                  page "Purch. Deliv. Rem. Sub." = X,
                  page "Purch. Deliv. Rem. List" = X,
                  page "Issued Purch. Deliv. Reminder" = X,
                  page "Issued Purch. Deliv. Rem. Sub" = X,
                  page "Issued Purch. Deliv. Rem. List" = X,
                  page "Purch. Del. Rem. Ledg. Entries" = X,
                  page "Purch. Del. Rem. Comment Line" = X,
                  page "Purch. Del. Rem. Comment List" = X,
                  page "Purch. Deliv. Rem. Terms" = X,
                  page "Purch. Deliv. Rem. Terms List" = X,
                  page "Purch. Deliv. Rem. Levels" = X,
                  page "Purch. Deliv. Rem. Text" = X,
                  report "Purch. Deliv. Rem. - Test" = X,
                  report "Issued Purch. Deliv. Reminder" = X,
                  report "Create Purch. Deliv. Rem." = X,
                  report "Issue Purch. Deliv. Rem." = X,
                  query "DR Reminder Purch. Lines" = X,
                  codeunit "Issue Purch. Deliv. Rem." = X,
                  codeunit "Create Purch. Deliv. Rem." = X,
                  codeunit "DR Ext. Text Transfer" = X,
                  codeunit "Purch. Deliv. Rem. Printed" = X,
                  codeunit "DR Data Classification" = X,
                  codeunit "DR Print Document" = X,
                  codeunit "DR Format Address" = X,
                  codeunit "DR Navigate Handler" = X,
                  codeunit "DR Purch. Report Selection" = X,
                  codeunit "DR Application Area Mgt." = X,
                  codeunit "Delivery Reminders Mgt." = X,
                  codeunit "Delivery Reminders Migration" = X,
#if not CLEAN30
                  codeunit "Delivery Reminders Feature" = X,
#endif
                  codeunit "Delivery Reminders Install" = X,
                  codeunit "Delivery Reminders Upgrade" = X,
                  codeunit "Delivery Reminders Upgrade Tag" = X;
}
