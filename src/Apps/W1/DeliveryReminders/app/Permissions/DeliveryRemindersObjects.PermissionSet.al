// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Purchases.DeliveryReminders;

permissionset 11820 "Delivery Reminders Objects"
{
    Access = Internal;
    Assignable = false;

    Permissions = table "Delivery Reminder Header" = X,
                  table "Delivery Reminder Line" = X,
                  table "Issued Deliv. Reminder Header" = X,
                  table "Issued Deliv. Reminder Line" = X,
                  table "Delivery Reminder Ledger Entry" = X,
                  table "Delivery Reminder Comment Line" = X,
                  table "Delivery Reminder Term" = X,
                  table "Delivery Reminder Level" = X,
                  table "Delivery Reminder Text" = X,
                  page "Delivery Reminder" = X,
                  page "Delivery Reminder Sub." = X,
                  page "Delivery Reminder List" = X,
                  page "Issued Delivery Reminder" = X,
                  page "Issued Delivery Reminder Sub" = X,
                  page "Issued Delivery Reminders List" = X,
                  page "Deliv. Reminder Ledger Entries" = X,
                  page "Delivery Reminder Comment Line" = X,
                  page "Deliv. Rem. Comment Line List" = X,
                  page "Delivery Reminder Terms" = X,
                  page "Delivery Reminder Terms List" = X,
                  page "Delivery Reminder Levels" = X,
                  page "Delivery Reminder Text" = X,
                  report "Delivery Reminder - Test" = X,
                  report "Issued Delivery Reminder" = X,
                  report "Create Delivery Reminder" = X,
                  report "Issue Delivery Reminder" = X,
                  codeunit "Issue Delivery Reminder" = X,
                  codeunit "Create Delivery Reminder" = X,
                  codeunit "Deliv.-Rem. Ext. Text Transfer" = X,
                  codeunit "Iss. Delivery Remind. printed" = X,
                  codeunit "DR Data Class. Eval. Data" = X,
                  codeunit "Print Document Comfort" = X,
                  codeunit "Format Adress Comfort" = X,
                  codeunit "Local Navigate Handler" = X,
                  codeunit "Report Sel. Purch. Subscribers" = X,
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
