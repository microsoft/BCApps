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
        D365ReadPermissionSetTok: Label 'D365 READ', Locked = true;
        D365TeamMemberPermissionSetTok: Label 'D365 TEAM MEMBER', Locked = true;
        D365BasicPermissionSetTok: Label 'D365 BASIC', Locked = true;
        D365BasicISVPermissionSetTok: Label 'D365 BASIC ISV', Locked = true;
        DACHDeliveryRemindersPermissionSetTok: Label 'PURCHASE-DEL.REMIND.', Locked = true;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure DeliveryRemindersRoleCanCompleteReminderTermLifecycle()
    begin
        // [SCENARIO] The assignable Delivery Reminders role supports the complete reminder term lifecycle.
        VerifyRoleCanCompleteReminderTermLifecycle(DeliveryRemindersPermissionSetTok);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure D365BasicRoleCanCompleteReminderTermLifecycle()
    begin
        // [SCENARIO] D365 BASIC supports the complete reminder term lifecycle through its edit permissions.
        VerifyRoleCanCompleteReminderTermLifecycle(D365BasicPermissionSetTok);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure D365BasicISVRoleCanCompleteReminderTermLifecycle()
    begin
        // [SCENARIO] D365 BASIC ISV supports the complete reminder term lifecycle through its edit permissions.
        VerifyRoleCanCompleteReminderTermLifecycle(D365BasicISVPermissionSetTok);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure D365ReadRoleCanReadButNotModifyReminderTerms()
    begin
        // [SCENARIO] D365 READ can read reminder terms but cannot change them.
        VerifyRoleCanReadButNotModifyReminderTerms(D365ReadPermissionSetTok);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure D365TeamMemberRoleCanReadButNotModifyReminderTerms()
    begin
        // [SCENARIO] D365 TEAM MEMBER can read reminder terms but cannot change them.
        VerifyRoleCanReadButNotModifyReminderTerms(D365TeamMemberPermissionSetTok);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure DACHDeliveryRemindersRoleCanCompleteReminderTermLifecycle()
    var
        Management: Codeunit "Delivery Reminders Mgt.";
    begin
        // [SCENARIO] The DACH compatibility role supports the replacement app's complete reminder term lifecycle.
        if not Management.IsDACH() then
            exit;

        VerifyRoleCanCompleteReminderTermLifecycle(DACHDeliveryRemindersPermissionSetTok);
    end;

    local procedure VerifyRoleCanCompleteReminderTermLifecycle(PermissionSetId: Code[20])
    var
        DeliveryReminderTerm: Record "Purch. Deliv. Rem. Term";
        TermCode: Code[10];
        NewDescription: Text[30];
        PersistedDescription: Text;
    begin
        TermCode := LibraryUTUtility.GetNewCode10();
        NewDescription := LibraryUTUtility.GetNewCode();

        // [GIVEN] Execution-only permissions do not grant write access to reminder terms.
        Assert.IsTrue(PermissionsMock.IsStarted(), 'The test runner must start Permissions Mock before the test.');
        PermissionsMock.SetExactPermissionSet(AllObjectsPermissionSetTok);
        Assert.IsFalse(DeliveryReminderTerm.WritePermission(), 'Execution-only permissions must not grant write access to reminder terms.');

        // [GIVEN] The current user has only execution permissions and the role under test.
        PermissionsMock.Set(PermissionSetId);

        // [WHEN] Complete the create, read, modify and delete lifecycle under the lowered permissions.
        DeliveryReminderTerm.Init();
        DeliveryReminderTerm.Code := TermCode;
        DeliveryReminderTerm.Insert(true);

        DeliveryReminderTerm.Get(TermCode);

        DeliveryReminderTerm.Validate(Description, NewDescription);
        DeliveryReminderTerm.Modify(true);

        DeliveryReminderTerm.Get(TermCode);
        PersistedDescription := DeliveryReminderTerm.Description;

        DeliveryReminderTerm.Delete(true);

        // [THEN] The description change was persisted and the term no longer exists.
        Assert.AreEqual(NewDescription, PersistedDescription, 'The assigned role must allow persisting reminder term changes.');
        Assert.IsFalse(DeliveryReminderTerm.Get(TermCode), 'The assigned role must allow deleting reminder terms.');
    end;

    local procedure VerifyRoleCanReadButNotModifyReminderTerms(PermissionSetId: Code[20])
    var
        DeliveryReminderTerm: Record "Purch. Deliv. Rem. Term";
        TermCode: Code[10];
        OriginalDescription: Text[30];
    begin
        TermCode := LibraryUTUtility.GetNewCode10();
        OriginalDescription := LibraryUTUtility.GetNewCode();

        // [GIVEN] An existing reminder term, created before lowering to the read-only role.
        Assert.IsTrue(PermissionsMock.IsStarted(), 'The test runner must start Permissions Mock before the test.');
        PermissionsMock.Set(DeliveryRemindersPermissionSetTok);
        DeliveryReminderTerm.Init();
        DeliveryReminderTerm.Code := TermCode;
        DeliveryReminderTerm.Description := OriginalDescription;
        DeliveryReminderTerm.Insert(true);

        PermissionsMock.SetExactPermissionSet(AllObjectsPermissionSetTok);
        Assert.IsFalse(DeliveryReminderTerm.ReadPermission(), 'Execution-only permissions must not grant read access to reminder terms.');

        // [WHEN] Read the term with only execution permissions and the role under test.
        PermissionsMock.Set(PermissionSetId);
        Assert.IsTrue(DeliveryReminderTerm.Get(TermCode), 'The assigned role must allow reading reminder terms.');
        DeliveryReminderTerm.TestField(Description, OriginalDescription);

        // [THEN] Read access does not grant write access.
        Assert.IsFalse(DeliveryReminderTerm.WritePermission(), 'The assigned role must not grant write access to reminder terms.');
        DeliveryReminderTerm.Description := LibraryUTUtility.GetNewCode();
        asserterror DeliveryReminderTerm.Modify(true);
        Assert.ExpectedErrorCode('Permission');
        Assert.ExpectedError(DeliveryReminderTerm.TableName());
    end;
}
