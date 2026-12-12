// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Purchases.DeliveryReminders;

using System.TestLibraries.Security.AccessControl;

// [FEATURE] [Purchases] [Delivery Reminder] [Permissions]
codeunit 148864 "Delivery Reminder Permissions"
{
    Subtype = Test;
    TestPermissions = Restrictive;

    var
        Assert: Codeunit Assert;
        LibraryUTUtility: Codeunit "Library UT Utility";
        PermissionsMock: Codeunit "Permissions Mock";
        DeliveryRemindersPermissionSetTok: Label 'Delivery Reminders', Locked = true;
        AllObjectsPermissionSetTok: Label 'All Objects', Locked = true;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure DeliveryRemindersRoleCanManageReminderTerms()
    var
        DeliveryReminderTerm: Record "Purch. Deliv. Rem. Term";
        TermCode: Code[10];
        NewDescription: Text[30];
    begin
        // [SCENARIO] The assignable Delivery Reminders role grants direct access to manage reminder terms.
        TermCode := LibraryUTUtility.GetNewCode10();
        NewDescription := LibraryUTUtility.GetNewCode();

        // [GIVEN] Execution-only permissions do not grant write access to reminder terms.
        Assert.IsTrue(PermissionsMock.IsStarted(), 'The test runner must start Permissions Mock before the test.');
        PermissionsMock.SetExactPermissionSet(AllObjectsPermissionSetTok);
        Assert.IsFalse(DeliveryReminderTerm.WritePermission(), 'Execution-only permissions must not grant write access to reminder terms.');

        // [GIVEN] The current user has the assignable Delivery Reminders permission set.
        PermissionsMock.Set(DeliveryRemindersPermissionSetTok);

        // [WHEN] Create a reminder term under the lowered permissions.
        DeliveryReminderTerm.Init();
        DeliveryReminderTerm.Code := TermCode;
        DeliveryReminderTerm.Insert(true);

        // [THEN] The term can be read from the database.
        Assert.IsTrue(DeliveryReminderTerm.Get(TermCode), 'The Delivery Reminders role must allow creating and reading reminder terms.');

        // [WHEN] Change the reminder term description.
        DeliveryReminderTerm.Validate(Description, NewDescription);
        DeliveryReminderTerm.Modify(true);

        // [THEN] The change is persisted.
        DeliveryReminderTerm.Get(TermCode);
        DeliveryReminderTerm.TestField(Description, NewDescription);

        // [WHEN] Delete the reminder term.
        DeliveryReminderTerm.Delete(true);

        // [THEN] The term no longer exists.
        Assert.IsFalse(DeliveryReminderTerm.Get(TermCode), 'The Delivery Reminders role must allow deleting reminder terms.');
    end;
}
