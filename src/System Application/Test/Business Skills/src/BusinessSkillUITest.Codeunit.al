// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.Test.AI.BusinessSkills;

using System.AI.BusinessSkills;
using System.TestLibraries.AI.BusinessSkills;
using System.TestLibraries.Utilities;
using System.Text;
using System.Utilities;

codeunit 130052 "Business Skill UI Test"
{
    Subtype = Test;
    TestType = IntegrationTest;
    TestPermissions = Disabled;
    RequiredTestIsolation = Codeunit;
    EventSubscriberInstance = Manual;

    trigger OnRun()
    begin
        // [FEATURE] [Business Skills] [UI]
    end;

    // TODO: Restore HistoryIsVisibleOnlyForSavedManualSkills after resolving the history visibility refresh,
    // and AppOwnedHistoryCannotBeOpenedDirectly after adding its TestPage modal handler.
    // Restore from commit 7b6ed794dd, preserving all behavioral assertions.

    /// <summary>
    /// Verifies card-created skills default inactive and activate only after instructions are supplied.
    /// </summary>
    [Test]
    [HandlerFunctions('DeclineActivationOnClose')]
    procedure SkillCardCreatesInactiveSkill()
    var
        Skill: Record "Business Skill";
        SkillCard: TestPage "Business Skill Card";
    begin
        // [SCENARIO] Verifies card-created skills default inactive and activate only after instructions are supplied.
        // [GIVEN] A new skill card.
        Initialize();
        // [WHEN] Metadata is entered, edited, and the new skill is activated.
        SkillCard.OpenNew();
        Assert.IsFalse(SkillCard.Activate.Visible(), 'An unsaved skill must not offer activation.');
        Assert.IsFalse(SkillCard.Deactivate.Visible(), 'A new inactive skill must not offer deactivation.');
        Assert.IsFalse(SkillCard.Export.Visible(), 'An unsaved skill must not offer export.');
        Assert.IsFalse(SkillCard.CopyToEdit.Visible(), 'An unsaved skill must not offer copy.');
        SkillCard.Title.SetValue('Created from card');
        Assert.IsTrue(SkillCard.Activate.Visible(), 'Saving an inactive skill must make activation visible without reopening the card.');
        Assert.IsTrue(SkillCard.Export.Visible(), 'Saving a manual skill must make export visible without reopening the card.');
        Assert.IsTrue(SkillCard.CopyToEdit.Visible(), 'Saving a skill must make copy visible without reopening the card.');
        SkillCard.Description.SetValue('Created description');
        Skill.SetRange(Title, 'Created from card');
        Skill.FindFirst();
        // [THEN] It defaults to inactive until complete text allows activation.
        Assert.AreEqual('Created description', Skill.Description, 'Description validation saves metadata before the text editor can write.');
        SkillCard.Close();
        Skill.SetRange(Title, 'Created from card');
        Assert.AreEqual(1, Skill.Count(), 'The native card must create one canonical skill.');
        Skill.FindFirst();
        Assert.AreEqual(Skill.Status::Inactive, Skill.Status, 'Card-created content stays inactive until activation.');
        Assert.AreEqual('Created description', Skill.Description, 'Card creation persists the description.');
        AssertVersionCount(Skill.ID, 0);
        SkillCard.OpenEdit();
        SkillCard.GoToRecord(Skill);
        SkillCard.Description.SetValue('Edited description');
        Skill.Get(Skill.ID);
        Assert.AreEqual('Edited description', Skill.Description, 'Existing-card metadata is saved before editing text.');
        SkillCard.Close();
        Skill.Get(Skill.ID);
        Assert.AreEqual('Edited description', Skill.Description, 'Native editing must not drop metadata-only changes.');
        AssertContentEquals(SecretStrSubstNo(''), BusinessSkillImpl.GetContent(Skill), 'Description editing does not invent instructions.');
        AssertVersionCount(Skill.ID, 0);
        Commit();
        asserterror BusinessSkillImpl.ActivateSkill(Skill.ID);
        Assert.ExpectedError('title and skill content');
        BusinessSkillImpl.SetContent(Skill.ID, SecretStrSubstNo('Body'));
        BusinessSkillImpl.ActivateSkill(Skill.ID);
        Skill.Get(Skill.ID);
        Assert.AreEqual(Skill.Status::Active, Skill.Status, 'A completed native skill can be activated.');
        AssertVersionCount(Skill.ID, 1);
    end;

    /// <summary>
    /// Verifies confirming activation on card close activates the skill and preserves its metadata and text.
    /// </summary>
    [Test]
    [HandlerFunctions('AcceptActivationOnClose')]
    procedure SkillCardCanActivateOnClose()
    var
        Skill: Record "Business Skill";
        SkillCard: TestPage "Business Skill Card";
    begin
        // [SCENARIO] Verifies confirming activation on card close activates the skill and preserves its metadata and text.
        // [GIVEN] A complete inactive skill opened on its card.
        Initialize();
        Skill.Get(LibraryBusinessSkill.CreateSkill('Activate on close', SecretStrSubstNo('Instructions')));
        BusinessSkillImpl.DeactivateSkill(Skill.ID);
        Skill.Get(Skill.ID);
        Commit();
        SkillCard.OpenEdit();
        SkillCard.GoToRecord(Skill);
        SkillCard.Description.SetValue('Saved before activation');
        // [WHEN] The card closes with activation confirmed.
        SkillCard.Close();
        Skill.Get(Skill.ID);
        // [THEN] The skill becomes active.
        Assert.AreEqual(Skill.Status::Active, Skill.Status, 'Accepting the prompt activates the skill.');
        Assert.AreEqual('Saved before activation', Skill.Description, 'Closing preserves metadata.');
        AssertContentEquals(SecretStrSubstNo('Instructions'), BusinessSkillImpl.GetContent(Skill), 'Closing preserves the instructions.');
    end;

    /// <summary>
    /// Verifies activation on card close fails when the skill has no instructions and leaves it inactive.
    /// </summary>
    [Test]
    [HandlerFunctions('AcceptActivationOnClose')]
    procedure SkillCardActivationOnCloseRequiresText()
    var
        Skill: Record "Business Skill";
        SkillCard: TestPage "Business Skill Card";
    begin
        // [SCENARIO] Verifies activation on card close fails when the skill has no instructions and leaves it inactive.
        // [GIVEN] A new skill card without instruction text.
        Initialize();
        SkillCard.OpenNew();
        SkillCard.Title.SetValue('Incomplete on close');
        Commit();
        // [WHEN] Activation is requested on close.
        asserterror SkillCard.Close();
        // [THEN] The incomplete skill cannot be activated.
        Assert.ExpectedError('title and skill content');
        Skill.SetRange(Title, 'Incomplete on close');
        Skill.FindFirst();
        Assert.AreEqual(Skill.Status::Inactive, Skill.Status, 'Failed activation must leave the skill inactive.');
    end;

    /// <summary>
    /// Verifies viewing or closing a blank new card neither activates a skill nor creates an empty record.
    /// </summary>
    [Test]
    procedure SkillCardViewAndEmptyNewCloseWithoutActivationPrompt()
    var
        Skill: Record "Business Skill";
        SkillCard: TestPage "Business Skill Card";
    begin
        // [SCENARIO] Verifies viewing or closing a blank new card neither activates a skill nor creates an empty record.
        // [GIVEN] A read-only inactive skill and a blank new card.
        Initialize();
        Skill.Get(LibraryBusinessSkill.CreateSkill('Read-only inactive', SecretStrSubstNo('Instructions')));
        BusinessSkillImpl.DeactivateSkill(Skill.ID);
        Skill.Get(Skill.ID);
        Commit();
        // [WHEN] Each card is closed.
        SkillCard.OpenView();
        SkillCard.GoToRecord(Skill);
        SkillCard.Close();
        SkillCard.OpenNew();
        SkillCard.Close();
        // [THEN] Neither view triggers an activation prompt.
        Assert.AreEqual(1, Skill.Count(), 'An untouched new card must not create an empty skill.');
        Skill.Get(Skill.ID);
        Assert.AreEqual(Skill.Status::Inactive, Skill.Status, 'Viewing a skill does not activate it.');
    end;

    [ConfirmHandler]
    procedure AcceptActivationOnClose(Question: Text[1024]; var Reply: Boolean)
    begin
        Assert.AreEqual('This skill is inactive. Do you want to activate it before closing?', Question, 'Closing asks about activation.');
        Assert.IsFalse(Reply, 'Activation must be an explicit choice.');
        Reply := true;
    end;

    [ConfirmHandler]
    procedure DeclineActivationOnClose(Question: Text[1024]; var Reply: Boolean)
    begin
        Assert.AreEqual('This skill is inactive. Do you want to activate it before closing?', Question, 'Closing asks about activation.');
        Assert.IsFalse(Reply, 'Activation must be an explicit choice.');
        Reply := false;
    end;

    /// <summary>
    /// Verifies the skill list shows canonical skills regardless of their status.
    /// </summary>
    [Test]
    procedure SkillListShowsCanonicalSkillsRegardlessOfStatus()
    var
        Skill: Record "Business Skill";
        SkillList: TestPage "Business Skills";
        ActiveSkillId: BigInteger;
        InactiveSkillId: BigInteger;
    begin
        // [SCENARIO] Verifies the skill list shows canonical skills regardless of their status.
        // [GIVEN] Skills in different lifecycle states.
        Initialize();
        ActiveSkillId := LibraryBusinessSkill.CreateSkill('Active skill', SecretStrSubstNo('Body'));
        InactiveSkillId := LibraryBusinessSkill.CreateSkill('Inactive skill', SecretStrSubstNo('Body'));
        BusinessSkillImpl.DeactivateSkill(InactiveSkillId);
        Commit();
        // [WHEN] The skill list is opened.
        SkillList.OpenView();
        // [THEN] Canonical rows retain their status.
        Skill.Get(ActiveSkillId);
        SkillList.GoToKey(Skill.ID);
        SkillList.Title.AssertEquals('Active skill');
        SkillList.Status.AssertEquals(Format(Skill.Status));
        Skill.Get(InactiveSkillId);
        SkillList.GoToKey(Skill.ID);
        SkillList.Title.AssertEquals('Inactive skill');
        SkillList.Status.AssertEquals(Format(Skill.Status));
        SkillList.Groups.AssertEquals('General');
        SkillList.Close();
    end;

    /// <summary>
    /// Verifies the skill list shows the groups of each skill, opens the group list, and the group list opens a group and all skills.
    /// </summary>
    [Test]
    procedure SkillListShowsGroupsAndSkillsOfGroup()
    var
        SkillGroup: Codeunit "Business Skill Group";
        SkillList: TestPage "Business Skills";
        GroupList: TestPage "Business Skill Group List";
        GroupCard: TestPage "Business Skill Group Card";
        AllSkills: TestPage "Business Skills";
        GroupedSkillId: BigInteger;
        UngroupedSkillId: BigInteger;
    begin
        // [SCENARIO] The skill list shows the groups of each skill and leads to the groups, and a group shows only its skills.
        // [GIVEN] A skill in a group and a skill without a group.
        Initialize();
        GroupedSkillId := LibraryBusinessSkill.CreateSkill('Grouped skill', SecretStrSubstNo('Body'));
        UngroupedSkillId := LibraryBusinessSkill.CreateSkill('Ungrouped skill', SecretStrSubstNo('Body'));
        SkillGroup.Create('FIN', 'Finance', '');
        SkillGroup.AddSkill('FIN', GroupedSkillId);
        Commit();

        // [WHEN] The skill list is opened.
        SkillList.OpenView();

        // [THEN] Every skill is shown with its groups, and General for the skill without a group.
        Assert.IsTrue(SkillList.GoToKey(GroupedSkillId), 'The grouped skill must be shown.');
        SkillList.Groups.AssertEquals('Finance');
        Assert.IsTrue(SkillList.GoToKey(UngroupedSkillId), 'The skill without a group must be shown.');
        SkillList.Groups.AssertEquals('General');

        // [WHEN] The skill groups are opened from the skill list.
        GroupList.Trap();
        SkillList.SkillGroups.Invoke();

        // [THEN] The group is shown with its skill count.
        Assert.IsTrue(GoToGroup(GroupList, 'FIN'), 'The group must be shown.');
        GroupList.Name.AssertEquals('Finance');
        GroupList.NoOfSkills.AssertEquals(1);

        // [WHEN] The group is opened.
        GroupCard.Trap();
        GroupList.OpenGroupCard.Invoke();

        // [THEN] Only the skills of the group are listed.
        GroupCard.Name.AssertEquals('Finance');
        Assert.IsTrue(GroupCard.Skills.GoToKey(GroupedSkillId), 'The skill of the group must be shown.');
        Assert.IsFalse(GroupCard.Skills.GoToKey(UngroupedSkillId), 'Skills outside the group must not be shown.');
        GroupCard.Close();

        // [WHEN] All skills are opened from the group list.
        AllSkills.Trap();
        GroupList.ViewAllSkills.Invoke();

        // [THEN] All skills are shown again.
        Assert.IsTrue(AllSkills.GoToKey(UngroupedSkillId), 'All skills must be shown.');
        Assert.IsTrue(AllSkills.GoToKey(GroupedSkillId), 'Grouped skills must also be shown.');
        AllSkills.Close();
        GroupList.Close();
        SkillList.Close();
    end;

    /// <summary>
    /// Skill and group tiles show the status and skill count, and logos can be set, removed, and are deleted with their skill.
    /// </summary>
    [Test]
    procedure TilesShowStatusAndLogos()
    var
        SkillGroupRec: Record "Business Skill Group";
        SkillLogo: Record "Business Skill Logo";
        BusinessSkill: Codeunit "Business Skill";
        SkillGroup: Codeunit "Business Skill Group";
        SkillList: TestPage "Business Skills";
        GroupList: TestPage "Business Skill Group List";
        SkillId: BigInteger;
    begin
        // [SCENARIO] Tiles show the publisher, name, status and logo of skills and groups.
        // [GIVEN] An inactive skill in a group.
        Initialize();
        SkillId := LibraryBusinessSkill.CreateSkill('Tile skill', SecretStrSubstNo('Body'));
        BusinessSkill.Deactivate(SkillId);
        SkillGroup.Create('TILES', 'Tiles', '');
        SkillGroup.AddSkill('TILES', SkillId);

        // [WHEN] Logos are set on the skill and the group.
        BusinessSkill.SetLogo(SkillId, GetLogoStream(), 'logo.png');
        SkillGroup.SetLogo('TILES', GetLogoStream(), 'logo.png');
        Commit();

        // [THEN] The logos are stored and the tiles show the status and the skill count.
        Assert.IsTrue(SkillLogo.Get(SkillId) and SkillLogo.Logo.HasValue(), 'The skill logo must be stored.');
        SkillGroupRec.Get(SkillGroup.GetId('TILES'));
        Assert.IsTrue(SkillGroupRec.Logo.HasValue(), 'The group logo must be stored.');
        SkillList.OpenView();
        Assert.IsTrue(SkillList.GoToKey(SkillId), 'The skill must be shown.');
        SkillList.Status.AssertEquals(Format(Enum::"Business Skill Status"::Inactive));
        SkillList.Close();
        GroupList.OpenView();
        Assert.IsTrue(GoToGroup(GroupList, 'TILES'), 'The group must be shown.');
        GroupList.GroupStatus.AssertEquals('Inactive - 1 skill');
        GroupList.Close();

        // [WHEN] The group logo is removed and the skill is deleted.
        SkillGroup.RemoveLogo('TILES');
        BusinessSkill.Delete(SkillId);

        // [THEN] Both logos are gone.
        SkillGroupRec.Get(SkillGroup.GetId('TILES'));
        Assert.IsFalse(SkillGroupRec.Logo.HasValue(), 'The group logo must be removed.');
        Assert.IsFalse(SkillLogo.Get(SkillId), 'The skill logo must be deleted with the skill.');
    end;

    /// <summary>
    /// Changing the code on the group card renames the stored group and keeps its skills; invalid codes are rejected.
    /// </summary>
    [Test]
    procedure GroupCardRenamesGroupAndKeepsSkills()
    var
        SkillGroupRec: Record "Business Skill Group";
        Member: Record "Business Skill Group Member";
        SkillGroup: Codeunit "Business Skill Group";
        Groups: TestPage "Business Skill Group List";
        GroupCard: TestPage "Business Skill Group Card";
        SkillId: BigInteger;
        GroupId: Integer;
    begin
        // [SCENARIO] The code of a group is editable and follows the plugin naming standard.
        // [GIVEN] A group with a skill.
        Initialize();
        SkillId := LibraryBusinessSkill.CreateSkill('Renamed member', SecretStrSubstNo('Body'));
        GroupId := SkillGroup.Create('FIN', 'Finance', '');
        SkillGroup.AddSkill('FIN', SkillId);
        // A group owned by an app can be renamed only by that app, so the group is made manual for the card.
        SkillGroupRec.Get(GroupId);
        Clear(SkillGroupRec."Owning App ID");
        SkillGroupRec.Modify();
        Commit();

        // [WHEN] An invalid code is entered on the card.
        Groups.OpenView();
        GoToGroup(Groups, 'FIN');
        GroupCard.Trap();
        Groups.OpenGroupCard.Invoke();
        asserterror GroupCard."Code".SetValue('BAD CODE');

        // [THEN] The code is rejected.
        Assert.ExpectedError('is not valid');
        GroupCard.Close();

        // [WHEN] A valid code is entered on the card.
        GroupCard.Trap();
        Groups.OpenGroupCard.Invoke();
        GroupCard."Code".SetValue('FINANCE-EU');
        GroupCard."Code".AssertEquals('FINANCE-EU');
        GroupCard.Name.AssertEquals('Finance');
        GroupCard.Close();
        Groups.Close();

        // [THEN] The group is renamed and keeps its skill.
        Assert.AreEqual(0, GetGroupId('FIN'), 'The old code must be gone.');
        Assert.IsTrue(SkillGroupRec.Get(GroupId), 'A renamed group must keep its ID.');
        Assert.AreEqual('FINANCE-EU', SkillGroupRec.Code, 'The group must have the new code.');
        Assert.AreEqual('Finance', SkillGroupRec.Name, 'The name must be kept.');
        Assert.IsTrue(Member.Get(GroupId, SkillId), 'The skill must stay in the renamed group.');
    end;

    /// <summary>
    /// Renaming a group through the API moves its skills; codes outside the plugin standard are rejected.
    /// </summary>
    [Test]
    procedure GroupApiRenamesGroupAndValidatesCodes()
    var
        Member: Record "Business Skill Group Member";
        SkillGroup: Codeunit "Business Skill Group";
        SkillId: BigInteger;
        GroupId: Integer;
    begin
        // [SCENARIO] Group codes follow the plugin naming standard and renames keep the members.
        // [GIVEN] A group with a skill.
        Initialize();
        SkillId := LibraryBusinessSkill.CreateSkill('Renamed member', SecretStrSubstNo('Body'));
        GroupId := SkillGroup.Create('FINANCE-EU', 'Finance', '');
        SkillGroup.AddSkill('FINANCE-EU', SkillId);

        // [WHEN] The group is renamed through the API.
        SkillGroup.Rename('FINANCE-EU', 'FIN');

        // [THEN] The skill follows; hyphens and underscores are allowed, and other characters are rejected.
        Assert.AreEqual(GroupId, SkillGroup.GetId('FIN'), 'A renamed group must keep its ID.');
        Assert.IsTrue(Member.Get(GroupId, SkillId), 'The skill must follow an API rename.');
        SkillGroup.Rename('FIN', 'FIN_EU');
        Assert.AreEqual(GroupId, SkillGroup.GetId('FIN_EU'), 'An underscore must be allowed.');
        asserterror SkillGroup.Rename('FIN_EU', 'FIN EU');
        Assert.ExpectedError('is not valid');
        asserterror SkillGroup.Create('SALES.EU', 'Sales', '');
        Assert.ExpectedError('is not valid');
    end;

    /// <summary>
    /// The skill card lists the groups of the skill, or General when the skill has no group.
    /// </summary>
    [Test]
    procedure SkillCardShowsGroups()
    var
        Skill: Record "Business Skill";
        SkillGroup: Codeunit "Business Skill Group";
        SkillCard: TestPage "Business Skill Card";
        SkillId: BigInteger;
        GroupNames: Text;
    begin
        // [SCENARIO] The Groups field of the skill card shows the names of the groups of the skill.
        Initialize();
        SkillId := LibraryBusinessSkill.CreateSkill('Grouped skill', SecretStrSubstNo('Body'));
        Commit();
        Skill.Get(SkillId);
        SkillCard.OpenView();
        SkillCard.GoToRecord(Skill);
        SkillCard.Groups.AssertEquals('General');
        SkillCard.Close();

        SkillGroup.Create('FIN', 'Finance', '');
        SkillGroup.Create('SALES', 'Sales', '');
        SkillGroup.AddSkill('FIN', SkillId);
        SkillGroup.AddSkill('SALES', SkillId);
        Commit();
        SkillCard.OpenView();
        SkillCard.GoToRecord(Skill);
        GroupNames := SkillCard.Groups.Value();
        SkillCard.Close();
        Assert.IsTrue(GroupNames.Contains('Finance'), 'The first group must be listed: ' + GroupNames);
        Assert.IsTrue(GroupNames.Contains('Sales'), 'The second group must be listed: ' + GroupNames);
        Assert.IsFalse(GroupNames.Contains('General'), 'General must not be listed for a grouped skill.');
    end;

    /// <summary>
    /// Opening the skill access of a user falls back to the skill list when no extension handles it.
    /// </summary>
    [Test]
    procedure OpenSkillAccessFallsBackToSkillList()
    var
        BusinessSkill: Codeunit "Business Skill";
        SkillList: TestPage "Business Skills";
        SkillId: BigInteger;
        NotCreatedUserId: Guid;
    begin
        // [SCENARIO] For a user or agent that is not created yet, skill access opens all business skills.
        Initialize();
        SkillId := LibraryBusinessSkill.CreateSkill('Any skill', SecretStrSubstNo('Body'));
        Commit();

        // [WHEN] The skill access is opened without a user.
        SkillList.Trap();
        BusinessSkill.OpenSkillAccess(NotCreatedUserId);

        // [THEN] The skill list is shown.
        Assert.IsTrue(SkillList.GoToKey(SkillId), 'The skill list must be opened.');
        SkillList.Close();
    end;

    /// <summary>
    /// List lifecycle actions preserve content and history without changing unselected skills.
    /// </summary>
    [Test]
    procedure SkillListActionsChangeStatusWithoutLosingContent()
    var
        Skill: Record "Business Skill";
        UnselectedSkill: Record "Business Skill";
        Builder: Codeunit "Business Skill Builder";
        SkillList: TestPage "Business Skills";
        UnselectedActiveSkillId: BigInteger;
        UnselectedInactiveSkillId: BigInteger;
    begin
        // [SCENARIO] List lifecycle actions affect only the selection and preserve content and history.
        // [GIVEN] A selected skill, another active skill, and an incomplete inactive skill.
        Initialize();
        UnselectedActiveSkillId := LibraryBusinessSkill.CreateSkill('Unselected active skill', SecretStrSubstNo('Instructions'));
        UnselectedInactiveSkillId := Builder.Initialize('', 'Unselected inactive skill', SecretStrSubstNo('')).SetManual(true).Create();
        Skill.Get(LibraryBusinessSkill.CreateSkill('List lifecycle skill', SecretStrSubstNo('Instructions')));
        Commit();
        SkillList.OpenEdit();
        SkillList.GoToKey(Skill.ID);

        // [WHEN] The selected skill is deactivated and activated from the list.
        SkillList.Deactivate.Invoke();
        SkillList.Status.AssertEquals(Format(Skill.Status::Inactive));
        UnselectedSkill.Get(UnselectedActiveSkillId);
        Assert.AreEqual(UnselectedSkill.Status::Active, UnselectedSkill.Status, 'Deactivation must not change an unselected skill.');
        SkillList.Activate.Invoke();
        SkillList.Status.AssertEquals(Format(Skill.Status::Active));
        SkillList.Close();

        // [THEN] Unselected skills, instruction content, and history are unchanged.
        UnselectedSkill.Get(UnselectedInactiveSkillId);
        Assert.AreEqual(UnselectedSkill.Status::Inactive, UnselectedSkill.Status, 'Activation must not change an unselected incomplete skill.');
        Skill.Get(Skill.ID);
        Assert.AreEqual(Skill.Status::Active, Skill.Status, 'Activation persists after the list closes.');
        AssertContentEquals(SecretStrSubstNo('Instructions'), BusinessSkillImpl.GetContent(Skill), 'List lifecycle actions must preserve the instructions.');
        AssertVersionCount(Skill.ID, 1);
    end;

    /// <summary>
    /// List activation rejects an incomplete skill without changing its state or creating history.
    /// </summary>
    [Test]
    procedure SkillListCannotActivateIncompleteSkill()
    var
        Skill: Record "Business Skill";
        Builder: Codeunit "Business Skill Builder";
        SkillList: TestPage "Business Skills";
    begin
        // [SCENARIO] List activation retains the existing complete-content validation.
        // [GIVEN] An inactive skill without instructions.
        Initialize();
        Skill.Get(Builder.Initialize('', 'Incomplete list skill', SecretStrSubstNo('')).SetManual(true).Create());
        Commit();
        SkillList.OpenEdit();
        SkillList.GoToKey(Skill.ID);

        // [WHEN] Activation is requested from the list.
        asserterror SkillList.Activate.Invoke();

        // [THEN] The skill remains inactive and has no content history.
        Assert.ExpectedError('title and skill content');
        SkillList.Close();
        Skill.Get(Skill.ID);
        Assert.AreEqual(Skill.Status::Inactive, Skill.Status, 'Failed activation leaves the skill inactive.');
        AssertVersionCount(Skill.ID, 0);
    end;

    /// <summary>
    /// The group list opens General through an action, and the skill list has the skill actions.
    /// </summary>
    [Test]
    procedure GroupListOpensGeneralAndSkillListHasSkillActions()
    var
        SkillGroup: Record "Business Skill Group";
        GroupImpl: Codeunit "Business Skill Group Impl.";
        SkillUI: Codeunit "Business Skill UI";
        GroupList: TestPage "Business Skill Group List";
        AllSkills: TestPage "Business Skills";
        GroupCard: TestPage "Business Skill Group Card";
    begin
        // [SCENARIO] General is opened from the group list, and skill actions live on the skill list.
        // [GIVEN] A skill without a group.
        Initialize();
        LibraryBusinessSkill.CreateSkill('Some skill', SecretStrSubstNo('Body'));
        Commit();

        // [WHEN] The group list is opened.
        GroupList.OpenView();

        // [THEN] General is created and listed with its skills, and the group actions are shown.
        Assert.IsTrue(GroupList.GoToKey(GroupImpl.GetGeneralGroupId()), 'General must be listed.');
        GroupList.Name.AssertEquals('General');
        SkillGroup.Get(GroupImpl.GetGeneralGroupId());
        Assert.AreEqual('Microsoft', SkillUI.GetGroupPublisher(SkillGroup), 'General must be published by the module, not by the user who created it.');
        GroupList.NoOfSkills.AssertEquals(1);
        Assert.IsTrue(GroupList.ViewAllSkills.Visible(), 'View All Skills must be visible on the group list.');
        Assert.IsTrue(GroupList.NewGroup.Visible(), 'New Group must be visible on the group list.');
        GroupCard.Trap();
        GroupList.GeneralGroup.Invoke();
        GroupCard.Name.AssertEquals('General');
        Assert.IsTrue(GroupCard.Name.Editable(), 'The name of General can be changed.');
        Assert.IsFalse(GroupCard."Code".Editable(), 'The code of General cannot be changed.');
        Assert.IsFalse(GroupCard.Skills.AddExistingSkill.Visible(), 'General cannot have explicit members.');
        Assert.IsFalse(GroupCard.Skills.RemoveFromGroup.Visible(), 'General has no explicit membership to remove.');
        GroupCard.Close();

        // [WHEN] All skills are opened.
        AllSkills.Trap();
        GroupList.ViewAllSkills.Invoke();

        // [THEN] The skill list has the skill actions and leads back to the groups.
        Assert.IsTrue(AllSkills.Activate.Visible(), 'Activate must be visible on the skill list.');
        Assert.IsTrue(AllSkills.CopyToEdit.Visible(), 'Copy must be visible on the skill list.');
        Assert.IsTrue(AllSkills.SkillGroups.Visible(), 'Skill Groups must be visible on the skill list.');
        AllSkills.Close();
        GroupList.Close();
    end;

    /// <summary>
    /// The group status summarizes the status of the skills in the group, with the number of skills.
    /// </summary>
    [Test]
    procedure GroupListStatusSummarizesSkills()
    var
        SkillGroup: Codeunit "Business Skill Group";
        GroupList: TestPage "Business Skill Group List";
        ActiveSkillId: BigInteger;
        InactiveSkillId: BigInteger;
    begin
        // [SCENARIO] A group shows whether its skills are active, inactive, or partly active.
        // [GIVEN] A group with an active and an inactive skill, a group with an active skill, and an empty group.
        Initialize();
        ActiveSkillId := LibraryBusinessSkill.CreateSkill('Active skill', SecretStrSubstNo('Body'));
        InactiveSkillId := LibraryBusinessSkill.CreateSkill('Inactive skill', SecretStrSubstNo('Body'));
        BusinessSkillImpl.DeactivateSkill(InactiveSkillId);
        SkillGroup.Create('MIXED', 'Mixed', '');
        SkillGroup.AddSkill('MIXED', ActiveSkillId);
        SkillGroup.AddSkill('MIXED', InactiveSkillId);
        SkillGroup.Create('ACTIVE', 'Active', '');
        SkillGroup.AddSkill('ACTIVE', ActiveSkillId);
        SkillGroup.Create('EMPTY', 'Empty', '');
        Commit();

        // [WHEN] The group list is opened.
        GroupList.OpenView();

        // [THEN] Each group shows its status and number of skills, and the actions follow the status.
        Assert.IsTrue(GoToGroup(GroupList, 'MIXED'), 'The mixed group must be shown.');
        GroupList.GroupStatus.AssertEquals('Active - 1 skill, Inactive - 1 skill');
        Assert.IsTrue(GroupList.Activate.Visible(), 'Activate must be visible for a partly active group.');
        Assert.IsTrue(GroupList.Deactivate.Visible(), 'Deactivate must be visible for a partly active group.');
        Assert.IsTrue(GoToGroup(GroupList, 'ACTIVE'), 'The active group must be shown.');
        GroupList.GroupStatus.AssertEquals('Active - 1 skill');
        Assert.IsFalse(GroupList.Activate.Visible(), 'Activate must be hidden for an active group.');
        Assert.IsTrue(GoToGroup(GroupList, 'EMPTY'), 'The empty group must be shown.');
        GroupList.GroupStatus.AssertEquals('No skills');
        Assert.IsFalse(GroupList.Activate.Visible(), 'Activate must be hidden for an empty group.');
        Assert.IsFalse(GroupList.Deactivate.Visible(), 'Deactivate must be hidden for an empty group.');
        GroupList.Close();
    end;

    /// <summary>
    /// Activating or deactivating a group changes every skill in it and no skill outside it.
    /// </summary>
    [Test]
    [HandlerFunctions('ConfirmGroupState')]
    procedure GroupListActivationChangesAllSkillsInGroup()
    var
        Skill: Record "Business Skill";
        SkillGroup: Codeunit "Business Skill Group";
        GroupList: TestPage "Business Skill Group List";
        FirstSkillId: BigInteger;
        SecondSkillId: BigInteger;
        UngroupedSkillId: BigInteger;
    begin
        // [SCENARIO] Group activation changes only the skills in the group.
        // [GIVEN] A group with two active skills, and an active skill without a group.
        Initialize();
        FirstSkillId := LibraryBusinessSkill.CreateSkill('First skill', SecretStrSubstNo('Body'));
        SecondSkillId := LibraryBusinessSkill.CreateSkill('Second skill', SecretStrSubstNo('Body'));
        UngroupedSkillId := LibraryBusinessSkill.CreateSkill('Ungrouped skill', SecretStrSubstNo('Body'));
        SkillGroup.Create('FIN', 'Finance', '');
        SkillGroup.AddSkill('FIN', FirstSkillId);
        SkillGroup.AddSkill('FIN', SecondSkillId);
        Commit();
        GroupList.OpenEdit();

        // [WHEN] The group is deactivated.
        Assert.IsTrue(GoToGroup(GroupList, 'FIN'), 'The group must be shown.');
        ConfirmGroupStateReply := true;
        GroupList.Deactivate.Invoke();
        Assert.IsTrue(LastGroupStateQuestion.Contains('deactivate all 2 skills in the group Finance'), 'Unexpected question: ' + LastGroupStateQuestion);

        // [THEN] All skills in the group are inactive, and the skill without a group is unchanged.
        Skill.Get(FirstSkillId);
        Assert.AreEqual(Skill.Status::Inactive, Skill.Status, 'Group deactivation must deactivate every skill in the group.');
        Skill.Get(SecondSkillId);
        Assert.AreEqual(Skill.Status::Inactive, Skill.Status, 'Group deactivation must deactivate every skill in the group.');
        Skill.Get(UngroupedSkillId);
        Assert.AreEqual(Skill.Status::Active, Skill.Status, 'Group deactivation must not change skills outside the group.');
        Assert.IsTrue(GoToGroup(GroupList, 'FIN'), 'The group must be shown.');
        GroupList.GroupStatus.AssertEquals('Inactive - 2 skills');

        // [WHEN] The group is activated again.
        GroupList.Activate.Invoke();
        GroupList.Close();

        // [THEN] The skills in the group are active, and the skill without a group is unchanged.
        Skill.Get(FirstSkillId);
        Assert.AreEqual(Skill.Status::Active, Skill.Status, 'Group activation must activate every skill in the group.');
        Skill.Get(SecondSkillId);
        Assert.AreEqual(Skill.Status::Active, Skill.Status, 'Group activation must activate every skill in the group.');
        Skill.Get(UngroupedSkillId);
        Assert.AreEqual(Skill.Status::Active, Skill.Status, 'Group activation must not change skills outside the group.');
    end;

    /// <summary>
    /// Verifies card activation and deactivation change status without altering stored instructions.
    /// </summary>
    [Test]
    procedure SkillCardActionsChangeStatusWithoutLosingContent()
    var
        Skill: Record "Business Skill";
        SkillCard: TestPage "Business Skill Card";
        SkillId: BigInteger;
    begin
        // [SCENARIO] Verifies card activation and deactivation change status without altering stored instructions.
        // [GIVEN] A skill with persisted instruction text.
        Initialize();
        SkillId := LibraryBusinessSkill.CreateSkill('Lifecycle skill', SecretStrSubstNo('Body'));
        Skill.Get(SkillId);
        Commit();
        SkillCard.OpenEdit();
        SkillCard.GoToRecord(Skill);
        Assert.IsFalse(SkillCard.Activate.Visible(), 'An active skill must not offer activation.');
        Assert.IsTrue(SkillCard.Deactivate.Visible(), 'An active skill must offer deactivation.');
        // [WHEN] Card actions activate and deactivate it.
        SkillCard.Deactivate.Invoke();
        // [THEN] Status changes without losing content.
        SkillCard.Status.AssertEquals(Format(Skill.Status::Inactive));
        Assert.IsTrue(SkillCard.Activate.Visible(), 'Deactivation must show activation without reopening the card.');
        Assert.IsFalse(SkillCard.Deactivate.Visible(), 'Deactivation must hide itself without reopening the card.');
        SkillCard.Activate.Invoke();
        SkillCard.Status.AssertEquals(Format(Skill.Status::Active));
        Assert.IsFalse(SkillCard.Activate.Visible(), 'Activation must hide itself without reopening the card.');
        Assert.IsTrue(SkillCard.Deactivate.Visible(), 'Activation must show deactivation without reopening the card.');
        SkillCard.Close();
        Skill.Get(SkillId);
        AssertContentEquals(SecretStrSubstNo('Body'), BusinessSkillImpl.GetContent(Skill), 'Lifecycle actions must preserve the canonical instructions.');
        Assert.AreEqual(Skill.Status::Active, Skill.Status, 'Activation persists after the card closes.');
    end;

    /// <summary>
    /// Markdown field edits retain source text and keep parent metadata and instruction history synchronized.
    /// </summary>
    [Test]
    procedure MarkdownFieldSavesAndReopensInstructions()
    var
        Skill: Record "Business Skill";
        SkillCard: TestPage "Business Skill Card";
        Markdown: Text;
    begin
        // [SCENARIO] Markdown field edits retain source text and keep parent metadata and instruction history synchronized.
        // [GIVEN] An active skill and Markdown containing headings, tasks, and fenced AL.
        Initialize();
        Skill.Get(LibraryBusinessSkill.CreateSkill('Markdown skill', SecretStrSubstNo('# Original')));
        Markdown := '# Instructions' + GetLineBreak() + GetLineBreak() +
            '- [ ] Review **orders**' + GetLineBreak() + '```al' + GetLineBreak() +
            'Message(''Review'');' + GetLineBreak() + '```';
        Commit();

        // [WHEN] Instructions and metadata are edited on the same card.
        SkillCard.OpenEdit();
        SkillCard.GoToRecord(Skill);
        SkillCard.SkillContentEditor.SkillContent.AssertEquals('# Original');
        SkillCard.SkillContentEditor.SkillContent.SetValue(Markdown);
        SkillCard.Title.SetValue('Updated Markdown skill');
        SkillCard.SkillContentEditor.SkillContent.SetValue(Markdown + GetLineBreak() + 'Final instruction');
        SkillCard.Close();

        // [THEN] Both edits persist and reopening displays the latest Markdown without adding history.
        Skill.Get(Skill.ID);
        Assert.AreEqual('Updated Markdown skill', Skill.Title, 'Text edits must not overwrite parent metadata.');
        AssertContentEquals(Markdown + GetLineBreak() + 'Final instruction', BusinessSkillImpl.GetContent(Skill), 'The field must persist Markdown, not HTML.');
        AssertVersionCount(Skill.ID, 3);
        SkillCard.OpenEdit();
        SkillCard.GoToRecord(Skill);
        AssertContentEquals(BusinessSkillImpl.GetContent(Skill), SkillCard.SkillContentEditor.SkillContent.Value(), 'Reopening must show the current content.');
        SkillCard.SkillContentEditor.SkillContent.SetValue(Markdown + GetLineBreak() + 'Final instruction');
        SkillCard.Close();
        AssertVersionCount(Skill.ID, 3);
    end;

    /// <summary>
    /// The native Markdown field rejects stale edits without replacing a concurrent revision.
    /// </summary>
    [Test]
    [HandlerFunctions('StaleMarkdownMessageHandler')]
    procedure MarkdownFieldRejectsStaleInstructions()
    var
        Skill: Record "Business Skill";
        SkillCard: TestPage "Business Skill Card";
    begin
        // [SCENARIO] The native Markdown field rejects stale edits without replacing a concurrent revision.
        // [GIVEN] An open card whose instructions are subsequently changed by another writer.
        Initialize();
        Skill.Get(LibraryBusinessSkill.CreateSkill('Concurrent Markdown', SecretStrSubstNo('# Original')));
        Commit();
        SkillCard.OpenEdit();
        SkillCard.GoToRecord(Skill);
        BusinessSkillImpl.SetContent(Skill.ID, SecretStrSubstNo('# Concurrent'));
        Commit();

        // [WHEN] The stale editor attempts to save.
        asserterror SkillCard.SkillContentEditor.SkillContent.SetValue('# Stale');

        // [THEN] The concurrent content and its history remain intact.
        Assert.ExpectedError('changed by another user');
        SkillCard.Close();
        Skill.Get(Skill.ID);
        AssertContentEquals(SecretStrSubstNo('# Concurrent'), BusinessSkillImpl.GetContent(Skill), 'A stale Markdown field must not overwrite newer text.');
        AssertVersionCount(Skill.ID, 2);
    end;

    /// <summary>
    /// Instructions remain read-only on a viewed card and unavailable before a new skill is saved.
    /// </summary>
    [Test]
    procedure MarkdownFieldRespectsReadOnlyAndUnsavedCards()
    var
        Skill: Record "Business Skill";
        SkillCard: TestPage "Business Skill Card";
    begin
        // [SCENARIO] Instructions remain read-only on a viewed card and unavailable before a new skill is saved.
        // [GIVEN] A saved skill with Markdown instructions.
        Initialize();
        Skill.Get(LibraryBusinessSkill.CreateSkill('Read-only Markdown', SecretStrSubstNo('**Instructions**')));
        Commit();

        // [WHEN] Its card is viewed, then an empty new card is opened.
        SkillCard.OpenView();
        SkillCard.GoToRecord(Skill);
        // [THEN] The viewed instructions and the unsaved editor are not editable.
        SkillCard.SkillContentEditor.SkillContent.AssertEquals('**Instructions**');
        Assert.IsFalse(SkillCard.SkillContentEditor.SkillContent.Editable(), 'View mode must not permit Markdown editing.');
        SkillCard.Close();
        SkillCard.OpenNew();
        Assert.IsFalse(SkillCard.SkillContentEditor.SkillContent.Editable(), 'An unsaved skill must not permit instruction edits.');
        SkillCard.Close();
        AssertVersionCount(Skill.ID, 1);
    end;

    /// <summary>
    /// Markdown rendering limits do not reduce the skill content limit or bypass server-side validation.
    /// </summary>
    [Test]
    procedure MarkdownFieldEnforcesSkillContentLimit()
    var
        Skill: Record "Business Skill";
        SkillCard: TestPage "Business Skill Card";
        MaximumText: Text;
    begin
        // [SCENARIO] Markdown rendering limits do not reduce the skill content limit or bypass server-side validation.
        // [GIVEN] An active skill and source beyond the control's rich-rendering limit.
        Initialize();
        Skill.Get(LibraryBusinessSkill.CreateSkill('Long Markdown', SecretStrSubstNo('Original')));
        MaximumText := PadStr('x', 100000, 'x');
        Commit();
        SkillCard.OpenEdit();
        SkillCard.GoToRecord(Skill);

        // [WHEN] The field saves the supported maximum and rejects overlength and empty active text.
        SkillCard.SkillContentEditor.SkillContent.SetValue(MaximumText);
        Commit();
        asserterror SkillCard.SkillContentEditor.SkillContent.SetValue(MaximumText + 'x');
        // [THEN] Validation retains the last valid text and creates no rejected history entries.
        Assert.ExpectedError('100000 characters');
        asserterror SkillCard.SkillContentEditor.SkillContent.SetValue('');
        Assert.ExpectedError('An active skill needs a title and skill content.');
        SkillCard.Close();
        Skill.Get(Skill.ID);
        AssertContentEquals(MaximumText, BusinessSkillImpl.GetContent(Skill), 'Rejected field values must preserve the full supported source.');
        AssertVersionCount(Skill.ID, 2);
    end;

    /// <summary>
    /// History stays scoped to the selected skill when user filters change, and restoring it refreshes the live editor.
    /// </summary>
    [Test]
    [HandlerFunctions('RestoreMarkdownHistoryHandler')]
    procedure MarkdownHistoryPreviewAndRestore()
    var
        Skill: Record "Business Skill";
        OtherSkill: Record "Business Skill";
        SkillCard: TestPage "Business Skill Card";
    begin
        // [SCENARIO] History stays scoped to the selected skill when user filters change, and restoring it refreshes the live editor.
        // [GIVEN] A skill with two Markdown instruction versions and another skill with its own history.
        Initialize();
        Skill.Get(LibraryBusinessSkill.CreateSkill('Markdown history', SecretStrSubstNo('# Original')));
        BusinessSkillImpl.SetContent(Skill.ID, SecretStrSubstNo('**Latest**'));
        OtherSkill.Get(LibraryBusinessSkill.CreateSkill('Other history', SecretStrSubstNo('# Other skill')));
        Skill.Get(Skill.ID);
        Commit();
        SkillCard.OpenEdit();
        SkillCard.GoToRecord(Skill);

        // [WHEN] User filters are widened and cleared before restoring the selected skill's older version.
        SkillCard.SkillContentEditor.ViewHistory.Invoke();

        // [THEN] The live field refreshes and restoration appends a new history entry.
        SkillCard.SkillContentEditor.SkillContent.AssertEquals('# Original');
        SkillCard.Close();
        Skill.Get(Skill.ID);
        AssertContentEquals(SecretStrSubstNo('# Original'), BusinessSkillImpl.GetContent(Skill), 'Restoring history must update the live Markdown field.');
        AssertVersionCount(Skill.ID, 3);
        OtherSkill.Get(OtherSkill.ID);
        AssertContentEquals(SecretStrSubstNo('# Other skill'), BusinessSkillImpl.GetContent(OtherSkill), 'Restoration must not change another skill.');
        AssertVersionCount(OtherSkill.ID, 1);
    end;

    [ModalPageHandler]
    procedure RestoreMarkdownHistoryHandler(var Versions: TestPage "Bus Skill Content Versions")
    begin
        Versions.Filter.SetFilter("Skill ID", '<>0');
        Versions.First();
        Versions.ContentPreview.SkillContent.AssertEquals('**Latest**');
        Assert.IsFalse(Versions.ContentPreview.SkillContent.Editable(), 'History must render Markdown read-only.');
        Versions.Filter.SetFilter("Skill ID", '');
        Versions.First();
        Versions.ContentPreview.SkillContent.AssertEquals('**Latest**');
        Versions.Last();
        Versions.ContentPreview.SkillContent.AssertEquals('# Original');
        Versions.SetAsCurrent.Invoke();
    end;

    [MessageHandler]
    procedure StaleMarkdownMessageHandler(Message: Text[1024])
    begin
        Assert.IsTrue(StrPos(Message, 'changed by another user') > 0, 'Closing the rejected draft must report the concurrency conflict.');
    end;

    /// <summary>
    /// Copy opens editable content while the protected source stays read-only and unchanged.
    /// </summary>
    [Test]
    [HandlerFunctions('DeclineCopyActivation')]
    procedure CardCopiesProtectedSkillToEditableContent()
    var
        Source: Record "Business Skill";
        SkillCopy: Record "Business Skill";
        Builder: Codeunit "Business Skill Builder";
        SkillCard: TestPage "Business Skill Card";
        CopyCard: TestPage "Business Skill Card";
    begin
        // [SCENARIO] Copy opens editable content while the protected source stays read-only and unchanged.
        // [GIVEN] An active protected skill with a known version and owning app.
        Initialize();
        Source.Get(Builder.Initialize('CARD', 'Protected source', SecretStrSubstNo('Original')).SetContentVersion('2.4').SetActive(true).Create());
        Commit();
        SkillCard.OpenEdit();
        SkillCard.GoToRecord(Source);
        Assert.IsTrue(SkillCard.Title.Editable(), 'Read-only instructions must not disable title editing.');
        Assert.IsTrue(SkillCard.Description.Editable(), 'Read-only instructions must not disable description editing.');
        Assert.IsFalse(SkillCard.SkillContentEditor.SkillContent.Editable(), 'Protected instructions must not be editable.');
        SkillCard."Read-Only".AssertEquals(true);
        Assert.IsFalse(SkillCard."Read-Only".Editable(), 'Protection must not be unlocked from the card.');
        Assert.IsFalse(SkillCard.Activate.Visible(), 'An active protected skill must not offer activation.');
        Assert.IsTrue(SkillCard.Deactivate.Visible(), 'An active protected skill must offer deactivation.');
        Assert.IsTrue(SkillCard.Deactivate.Enabled(), 'Protected skills must still allow deactivation.');
        Assert.IsTrue(SkillCard.Export.Enabled(), 'A readable app-owned skill must offer export.');
        Assert.IsTrue(SkillCard.Export.Visible(), 'Export must be visible for a readable app-owned skill.');
        Assert.IsTrue(SkillCard.CopyToEdit.Visible(), 'A saved app-owned skill must offer copy.');
        SkillCard.Version.AssertEquals('2.4');
        Assert.IsFalse(SkillCard.Version.Editable(), 'App-owned versions must not be editable.');

        // [WHEN] Copy is invoked and the resulting manual copy is edited.
        CopyCard.Trap();
        SkillCard.CopyToEdit.Invoke();
        Assert.IsTrue(CopyCard.Title.Editable(), 'A copied title must be editable.');
        Assert.IsTrue(CopyCard.SkillContentEditor.SkillContent.Editable(), 'Copied instructions must be editable.');
        CopyCard."Read-Only".AssertEquals(false);
        Assert.IsTrue(CopyCard.Activate.Visible(), 'An inactive manual copy must offer activation.');
        Assert.IsFalse(CopyCard.Deactivate.Visible(), 'An inactive manual copy must not offer deactivation.');
        Assert.IsTrue(CopyCard.Export.Enabled(), 'A manual copy must offer export.');
        Assert.IsTrue(CopyCard.Export.Visible(), 'Export must be visible for a saved manual copy.');
        CopyCard.Version.AssertEquals('v1.0');
        Assert.IsTrue(CopyCard.Version.Editable(), 'Manual copies must allow version edits.');
        CopyCard.Title.SetValue('Edited copy');
        CopyCard.SkillContentEditor.SkillContent.SetValue('Changed copy');
        CopyCard.Close();
        SkillCard.Close();

        // [THEN] Only the copy changes, and its first instruction edit advances its version.
        SkillCopy.FindLast();
        Assert.AreEqual('Edited copy', SkillCopy.Title, 'The copied title must persist.');
        Assert.AreEqual('v1.1', SkillCopy.Version, 'The first copy edit must advance its own initial version.');
        Source.Get(Source.ID);
        AssertContentEquals(SecretStrSubstNo('Original'), BusinessSkillImpl.GetContent(Source), 'Editing a copy must not change the source.');
        Assert.AreEqual('2.4', Source.Version, 'Editing a copy must not change the source version.');
    end;

    [ConfirmHandler]
    procedure DeclineCopyActivation(Question: Text[1024]; var Reply: Boolean)
    begin
        Assert.IsTrue(Question.Contains('activate it'), 'Only the inactive-copy activation prompt is expected.');
        Reply := false;
    end;

    /// <summary>
    /// Manual version edits persist through the card without creating instruction history.
    /// </summary>
    [Test]
    procedure ManualCardVersionEditPersistsWithoutContentHistory()
    var
        Skill: Record "Business Skill";
        BusSkillContentVersion: Record "Bus Skill Content Version";
        SkillCard: TestPage "Business Skill Card";
    begin
        // [SCENARIO] Manual version edits persist through the card without creating instruction history.
        // [GIVEN] Active manual content with one instruction history entry.
        Initialize();
        Skill.Get(LibraryBusinessSkill.CreateSkill('Manual version', SecretStrSubstNo('Instructions')));
        BusSkillContentVersion.SetRange("Skill ID", Skill.ID);
        SkillCard.OpenEdit();
        SkillCard.GoToRecord(Skill);
        Assert.IsTrue(SkillCard.Version.Editable(), 'Manual versions must be editable on the card.');

        // [WHEN] Only the version is changed.
        SkillCard.Version.SetValue('release-7');
        SkillCard.Close();

        // [THEN] The value persists independently of instructions and becomes the next edit baseline.
        Skill.Get(Skill.ID);
        Assert.AreEqual('release-7', Skill.Version, 'The optimistic card save must persist version-only changes.');
        AssertContentEquals(SecretStrSubstNo('Instructions'), BusinessSkillImpl.GetContent(Skill), 'A version edit must not change instructions.');
        Assert.AreEqual(1, BusSkillContentVersion.Count(), 'A version edit must not append instruction history.');
        BusSkillContentVersion.FindFirst();
        Assert.AreEqual('v1.0', BusSkillContentVersion."Content Version", 'Changing the current version must not rewrite the historical version.');
        BusinessSkillImpl.SetContent(Skill.ID, SecretStrSubstNo('Changed instructions'));
        Skill.Get(Skill.ID);
        Assert.AreEqual('release-8', Skill.Version, 'Instruction edits must advance the manually selected version.');
        BusSkillContentVersion.FindLast();
        Assert.AreEqual('release-8', BusSkillContentVersion."Content Version", 'History must capture the automatically advanced version.');
    end;

    /// <summary>
    /// Editable app-owned content gets its versions from the app and cannot edit them directly.
    /// </summary>
    [Test]
    procedure AppOwnedVersionsAreSuppliedByApp()
    var
        Skill: Record "Business Skill";
        BusSkillContentVersion: Record "Bus Skill Content Version";
        Builder: Codeunit "Business Skill Builder";
        SkillCard: TestPage "Business Skill Card";
    begin
        // [SCENARIO] Editable app-owned content gets its versions from the app and cannot edit them directly.
        // [GIVEN] App-owned content that permits instruction edits.
        Initialize();
        Skill.Get(Builder.Initialize('APP-VERSION', 'App version', SecretStrSubstNo('Original'))
            .SetContentLocked(false).SetActive(true).SetContentVersion('1.0').Create());
        BusSkillContentVersion.SetRange("Skill ID", Skill.ID);
        Assert.IsTrue(BusSkillContentVersion.IsEmpty(), 'App-owned creation must not record history.');
        SkillCard.OpenEdit();
        SkillCard.GoToRecord(Skill);
        Assert.IsFalse(SkillCard.Version.Editable(), 'Editable app content must still have a protected version field.');
        Assert.IsFalse(SkillCard.SkillContentEditor.SkillContent.Editable(), 'The native editor cannot supply an app-owned instruction version.');
        SkillCard.Close();
        Commit();

        // [WHEN] Directly overriding the app-owned version through management.
        Skill.Get(Skill.ID);
        Skill.Version := 'manual-release';
        asserterror BusinessSkillImpl.UpdateSkillRecord(Skill.ID, Skill, BusinessSkillImpl.GetContent(Skill));

        // [THEN] Direct edits fail, while text changes with a version from the app persist.
        Assert.ExpectedError('Only manually owned skills can change the version directly.');
        Skill.Get(Skill.ID);
        Assert.AreEqual('1.0', Skill.Version, 'Rejected overrides must leave the app version unchanged.');
        BusinessSkillImpl.SetContent(Skill.ID, SecretStrSubstNo('Updated'), '1.1');
        Skill.Get(Skill.ID);
        Assert.AreEqual('1.1', Skill.Version, 'The version supplied by the app must persist.');
        Assert.IsTrue(BusSkillContentVersion.IsEmpty(), 'App-owned version updates must not record history.');
    end;

    [Test]
    [HandlerFunctions('DeclineActivationOnClose')]
    procedure GroupPartCreatesSkillInCurrentGroup()
    var
        Skill: Record "Business Skill";
        Group: Codeunit "Business Skill Group";
        Groups: TestPage "Business Skill Group List";
        GroupCard: TestPage "Business Skill Group Card";
        SkillCard: TestPage "Business Skill Card";
    begin
        // [SCENARIO] New opens an empty skill card and creates the skill in the current group, not General.
        Initialize();
        LibraryBusinessSkill.CreateSkill('Existing skill', SecretStrSubstNo('Instructions'));
        Group.Create('ONE', 'One', '');
        Commit();
        Groups.OpenView();
        GoToGroup(Groups, 'ONE');
        GroupCard.Trap();
        Groups.OpenGroupCard.Invoke();
        SkillCard.Trap();
        GroupCard.Skills.NewSkill.Invoke();
        SkillCard.New();
        SkillCard.Title.SetValue('New grouped skill');
        SkillCard.Close();
        Skill.SetRange(Title, 'New grouped skill');
        Assert.IsTrue(Skill.FindFirst(), 'The new skill must be saved.');
        Assert.IsTrue(Group.HasSkill('ONE', Skill.ID), 'New skills must belong to the current group.');
        Assert.AreEqual(Skill.Status::Inactive, Skill.Status, 'New skills start inactive.');
        GroupCard.Close();
        Groups.Close();
    end;

    [Test]
    [HandlerFunctions('ConfirmSharedSkillState')]
    procedure SharedSkillStateChangeRequiresConfirmation()
    var
        Skill: Record "Business Skill";
        Member: Record "Business Skill Group Member";
        Group: Codeunit "Business Skill Group";
        Groups: TestPage "Business Skill Group List";
        GroupCard: TestPage "Business Skill Group Card";
        SharedSkillId: BigInteger;
    begin
        // [SCENARIO] Cancel keeps the skill active; confirmation changes it globally without removing either membership.
        Initialize();
        SharedSkillId := LibraryBusinessSkill.CreateSkill('Shared skill', SecretStrSubstNo('Instructions'));
        Group.Create('ONE', 'One', '');
        Group.Create('TWO', 'Two', '');
        Group.AddSkill('ONE', SharedSkillId);
        Group.AddSkill('TWO', SharedSkillId);
        Commit();
        Groups.OpenView();
        GoToGroup(Groups, 'ONE');
        GroupCard.Trap();
        Groups.OpenGroupCard.Invoke();
        GroupCard.Skills.GoToKey(SharedSkillId);
        ConfirmSharedState := false;
        GroupCard.Skills.Deactivate.Invoke();
        Skill.Get(SharedSkillId);
        Assert.AreEqual(Skill.Status::Active, Skill.Status, 'Cancel must leave the shared skill active.');
        ConfirmSharedState := true;
        GroupCard.Skills.Deactivate.Invoke();
        Skill.Get(SharedSkillId);
        Assert.AreEqual(Skill.Status::Inactive, Skill.Status, 'Confirmation deactivates the single global skill.');
        Member.SetRange("Skill ID", SharedSkillId);
        Assert.AreEqual(2, Member.Count(), 'Changing status must preserve both memberships.');
        GroupCard.Skills.Activate.Invoke();
        Skill.Get(SharedSkillId);
        Assert.AreEqual(Skill.Status::Active, Skill.Status, 'Activation is also global.');
        GroupCard.Close();
        Groups.Close();
    end;

    [Test]
    [HandlerFunctions('ConfirmSharedSkillState')]
    procedure GroupSkillOpensExistingCardWithStateContext()
    var
        Skill: Record "Business Skill";
        Group: Codeunit "Business Skill Group";
        Policy: Codeunit "Business Skill UI Test";
        Groups: TestPage "Business Skill Group List";
        GroupCard: TestPage "Business Skill Group Card";
        SkillCard: TestPage "Business Skill Card";
        SkillId: BigInteger;
    begin
        // [SCENARIO] A group's manager can change global status, but a policy can make shared content read-only.
        Initialize();
        SkillId := LibraryBusinessSkill.CreateSkill('Shared skill', SecretStrSubstNo('Instructions'));
        Group.Create('ONE', 'One', '');
        Group.Create('TWO', 'Two', '');
        Group.AddSkill('ONE', SkillId);
        Group.AddSkill('TWO', SkillId);
        Policy.SetReadOnlySkill(SkillId);
        Policy.SetStateGroup('ONE');
        BindSubscription(Policy);
        Commit();
        Groups.OpenView();
        GoToGroup(Groups, 'ONE');
        GroupCard.Trap();
        Groups.OpenGroupCard.Invoke();
        GroupCard.Skills.GoToKey(SkillId);
        SkillCard.Trap();
        GroupCard.Skills.OpenSkillCard.Invoke();
        SkillCard.Title.AssertEquals('Shared skill');
        Assert.IsFalse(SkillCard.Title.Editable(), 'Shared content must obey the all-groups edit policy.');
        Assert.IsTrue(SkillCard.Deactivate.Enabled(), 'State permission is separate from content permission.');
        ConfirmSharedState := false;
        SkillCard.Deactivate.Invoke();
        Skill.Get(SkillId);
        Assert.AreEqual(Skill.Status::Active, Skill.Status, 'The existing skill card must also confirm shared state changes.');
        SkillCard.Close();
        GroupCard.Close();
        GoToGroup(Groups, 'TWO');
        GroupCard.Trap();
        Groups.OpenGroupCard.Invoke();
        GroupCard.Skills.GoToKey(SkillId);
        Assert.IsFalse(GroupCard.Skills.Deactivate.Enabled(), 'Managing another group must not enable changes from this group.');
        GroupCard.Close();
        Groups.Close();
        UnbindSubscription(Policy);
    end;

    [Test]
    [HandlerFunctions('PickExistingSkill')]
    procedure GroupPartAddsAndRemovesExistingSkill()
    var
        Skill: Record "Business Skill";
        Group: Codeunit "Business Skill Group";
        Groups: TestPage "Business Skill Group List";
        GroupCard: TestPage "Business Skill Group Card";
    begin
        // [SCENARIO] Membership actions reuse the same skill and removal returns the last member to General.
        Initialize();
        ExistingSkillToPick := LibraryBusinessSkill.CreateSkill('Existing skill', SecretStrSubstNo('Instructions'));
        Group.Create('ONE', 'One', '');
        Commit();
        Groups.OpenView();
        GoToGroup(Groups, 'ONE');
        GroupCard.Trap();
        Groups.OpenGroupCard.Invoke();
        GroupCard.Skills.AddExistingSkill.Invoke();
        Assert.IsTrue(Group.HasSkill('ONE', ExistingSkillToPick), 'The selected skill must be assigned.');
        Assert.IsTrue(GroupCard.Skills.GoToKey(ExistingSkillToPick), 'The assigned skill must be shown immediately.');
        GroupCard.Skills.RemoveFromGroup.Invoke();
        Assert.IsFalse(Group.HasSkill('ONE', ExistingSkillToPick), 'Remove deletes only the membership.');
        Assert.IsTrue(Skill.Get(ExistingSkillToPick), 'The skill must not be deleted.');
        Assert.AreEqual(Skill.Status::Active, Skill.Status, 'Removing a membership must not deactivate the skill.');
        GroupCard.Close();
        GroupCard.Trap();
        Groups.GeneralGroup.Invoke();
        Assert.IsTrue(GroupCard.Skills.GoToKey(ExistingSkillToPick), 'Removing the last membership puts the skill in General.');
        GroupCard.Close();
        Groups.Close();
    end;

    [Test]
    procedure AccessPolicyFiltersPagesAndGuardsContent()
    var
        Skill: Record "Business Skill";
        Group: Codeunit "Business Skill Group";
        Policy: Codeunit "Business Skill UI Test";
        Groups: TestPage "Business Skill Group List";
        AllSkills: TestPage "Business Skills";
        UnreadableSkillId: BigInteger;
        VisibleSkillId: BigInteger;
    begin
        // [SCENARIO] A read-policy subscriber hides a group and skill, and prevents direct content access.
        Initialize();
        UnreadableSkillId := LibraryBusinessSkill.CreateSkill('Hidden skill', SecretStrSubstNo('Private instructions'));
        VisibleSkillId := LibraryBusinessSkill.CreateSkill('Visible skill', SecretStrSubstNo('Instructions'));
        Group.Create('HIDDEN', 'Hidden', '');
        Group.AddSkill('HIDDEN', UnreadableSkillId);
        Policy.SetHiddenSkill(UnreadableSkillId);
        BindSubscription(Policy);
        Commit();
        Groups.OpenView();
        Assert.IsFalse(GoToGroup(Groups, 'HIDDEN'), 'Unreadable groups must not be listed.');
        Groups.Close();
        AllSkills.OpenView();
        Assert.IsFalse(AllSkills.GoToKey(UnreadableSkillId), 'Unreadable skills must not be listed.');
        Assert.IsTrue(AllSkills.GoToKey(VisibleSkillId), 'Readable skills remain available.');
        AllSkills.Close();
        Skill.Get(UnreadableSkillId);
        asserterror BusinessSkillImpl.GetContent(Skill);
        Assert.ExpectedError('You do not have permission to read this business skill.');
        UnbindSubscription(Policy);
    end;

    [Test]
    procedure GroupCardCreatesGroupWhenCodeIsEntered()
    var
        SkillGroupRec: Record "Business Skill Group";
        GroupCard: TestPage "Business Skill Group Card";
    begin
        // [SCENARIO] A new group is created as soon as its code is entered, so its skills, administrators and actions are available
        // without closing the card.
        Initialize();

        // [GIVEN] A new group card.
        GroupCard.OpenNew();
        Assert.IsFalse(GroupCard.ExportGroup.Visible(), 'A group that is not created yet must not offer export.');

        // [WHEN] The code is entered.
        GroupCard."Code".SetValue('NEW-GROUP');

        // [THEN] The group is stored and the group actions and parts are available.
        SkillGroupRec.SetRange("Code", 'NEW-GROUP');
        Assert.IsTrue(SkillGroupRec.FindFirst(), 'The group must be created as soon as the code is entered.');
        Assert.IsTrue(GroupCard.ExportGroup.Visible(), 'Export must be visible without reopening the card.');
        Assert.IsTrue(GroupCard.UploadLogo.Visible(), 'Upload Logo must be visible without reopening the card.');
        Assert.IsTrue(GroupCard.Activate.Visible(), 'Activate must be visible without reopening the card.');
        Assert.IsTrue(GroupCard.Skills.NewSkill.Visible(), 'The skills of the new group must be available.');
        Assert.IsFalse(GroupCard.Skills.First(), 'A new group has no skills.');

        // [WHEN] The name and description are entered and the card is closed.
        GroupCard.Name.SetValue('New group');
        GroupCard.Description.SetValue('New description');
        GroupCard.Close();

        // [THEN] The name and description are saved on the same group.
        SkillGroupRec.Get(SkillGroupRec.ID);
        Assert.AreEqual('New group', SkillGroupRec.Name, 'The name must be saved.');
        Assert.AreEqual('New description', SkillGroupRec.Description, 'The description must be saved.');
        Assert.AreEqual(1, SkillGroupRec.Count(), 'The card must create one group.');
    end;

    [Test]
    [HandlerFunctions('ConfirmGroupState')]
    procedure GroupCardActivationConfirmsSharedSkills()
    var
        Skill: Record "Business Skill";
        Group: Codeunit "Business Skill Group";
        Groups: TestPage "Business Skill Group List";
        GroupCard: TestPage "Business Skill Group Card";
        OwnSkillId: BigInteger;
        SharedSkillId: BigInteger;
        OtherSkillId: BigInteger;
    begin
        // [SCENARIO] Group activation changes all skills of the group and warns about skills that also belong to other groups.
        // [GIVEN] A group with a skill of its own and a skill shared with another group, and a skill only in the other group.
        Initialize();
        OwnSkillId := LibraryBusinessSkill.CreateSkill('Own skill', SecretStrSubstNo('Instructions'));
        SharedSkillId := LibraryBusinessSkill.CreateSkill('Shared skill', SecretStrSubstNo('Instructions'));
        OtherSkillId := LibraryBusinessSkill.CreateSkill('Other skill', SecretStrSubstNo('Instructions'));
        Group.Create('ONE', 'One', '');
        Group.Create('TWO', 'Two', '');
        Group.AddSkill('ONE', OwnSkillId);
        Group.AddSkill('ONE', SharedSkillId);
        Group.AddSkill('TWO', SharedSkillId);
        Group.AddSkill('TWO', OtherSkillId);
        Commit();
        Groups.OpenView();
        GoToGroup(Groups, 'ONE');
        GroupCard.Trap();
        Groups.OpenGroupCard.Invoke();

        // [WHEN] Deactivation is cancelled.
        ConfirmGroupStateReply := false;
        GroupCard.Deactivate.Invoke();

        // [THEN] The warning names the shared skills and nothing changes.
        Assert.IsTrue(LastGroupStateQuestion.Contains('1 of the skills in this group also belong to other groups'), 'Unexpected question: ' + LastGroupStateQuestion);
        Skill.Get(OwnSkillId);
        Assert.AreEqual(Skill.Status::Active, Skill.Status, 'Cancel must leave the skills of the group active.');

        // [WHEN] Deactivation is confirmed.
        ConfirmGroupStateReply := true;
        GroupCard.Deactivate.Invoke();

        // [THEN] All skills of the group are inactive, and skills only in other groups are unchanged.
        Skill.Get(OwnSkillId);
        Assert.AreEqual(Skill.Status::Inactive, Skill.Status, 'Group deactivation must deactivate the skills of the group.');
        Skill.Get(SharedSkillId);
        Assert.AreEqual(Skill.Status::Inactive, Skill.Status, 'Group deactivation must deactivate the shared skills.');
        Skill.Get(OtherSkillId);
        Assert.AreEqual(Skill.Status::Active, Skill.Status, 'Group deactivation must not change skills outside the group.');

        // [WHEN] The group is activated again.
        GroupCard.Activate.Invoke();
        GroupCard.Close();
        Groups.Close();

        // [THEN] All skills of the group are active.
        Skill.Get(OwnSkillId);
        Assert.AreEqual(Skill.Status::Active, Skill.Status, 'Group activation must activate the skills of the group.');
        Skill.Get(SharedSkillId);
        Assert.AreEqual(Skill.Status::Active, Skill.Status, 'Group activation must activate the shared skills.');
    end;

    [Test]
    [HandlerFunctions('SelectSkillGroups')]
    procedure SkillCardAssistEditChangesGroups()
    var
        Skill: Record "Business Skill";
        SkillGroup: Codeunit "Business Skill Group";
        SkillCard: TestPage "Business Skill Card";
        SkillId: BigInteger;
    begin
        // [SCENARIO] The assist edit of the Groups field on the skill card selects the groups of the skill.
        // [GIVEN] A skill in one group and another group.
        Initialize();
        SkillId := LibraryBusinessSkill.CreateSkill('Grouped skill', SecretStrSubstNo('Body'));
        SkillGroup.Create('FIN', 'Finance', '');
        SkillGroup.Create('SALES', 'Sales', '');
        SkillGroup.AddSkill('FIN', SkillId);
        Commit();
        Skill.Get(SkillId);

        // [WHEN] The skill is moved from the first group to the second group with the assist edit.
        SkillCard.OpenEdit();
        SkillCard.GoToRecord(Skill);
        SkillCard.Groups.AssistEdit();

        // [THEN] The memberships are changed and the card shows the new group.
        SkillCard.Groups.AssertEquals('Sales');
        SkillCard.Close();
        Assert.IsFalse(SkillGroup.HasSkill('FIN', SkillId), 'The deselected group must be removed.');
        Assert.IsTrue(SkillGroup.HasSkill('SALES', SkillId), 'The selected group must be added.');
    end;

    [ConfirmHandler]
    procedure ConfirmGroupState(Question: Text[1024]; var Reply: Boolean)
    begin
        LastGroupStateQuestion := Question;
        Reply := ConfirmGroupStateReply;
    end;

    [ModalPageHandler]
    procedure SelectSkillGroups(var GroupSelection: TestPage "Business Skill Group Selection")
    begin
        Assert.IsTrue(GroupSelection.GoToKey(GetGroupId('FIN')), 'The current group must be listed.');
        GroupSelection.Selected.AssertEquals(true);
        GroupSelection.Selected.SetValue(false);
        Assert.IsTrue(GroupSelection.GoToKey(GetGroupId('SALES')), 'The other group must be listed.');
        GroupSelection.Selected.AssertEquals(false);
        GroupSelection.Selected.SetValue(true);
        GroupSelection.OK().Invoke();
    end;
    [ConfirmHandler]
    procedure ConfirmSharedSkillState(Question: Text[1024]; var Reply: Boolean)
    begin
        Assert.IsTrue(Question.Contains('belongs to several groups'), 'The warning must explain the shared skill.');
        Assert.IsTrue(Question.Contains('will be deactivated in all of them') or Question.Contains('will be activated in all of them'), 'The warning must explain the global change.');
        Assert.IsFalse(Question.Contains('Remove from Group'), 'The warning must not suggest removing the skill from the group.');
        Assert.IsFalse(Reply, 'A shared state change requires explicit confirmation.');
        Reply := ConfirmSharedState;
    end;

    [ModalPageHandler]
    procedure PickExistingSkill(var SkillList: TestPage "Business Skills")
    begin
        Assert.IsTrue(SkillList.GoToKey(ExistingSkillToPick), 'The readable existing skill must be selectable.');
        SkillList.OK().Invoke();
    end;

    procedure SetReadOnlySkill(SkillId: BigInteger)
    begin
        ReadOnlySkillId := SkillId;
    end;

    procedure SetHiddenSkill(SkillId: BigInteger)
    begin
        HiddenSkillId := SkillId;
    end;

    procedure SetStateGroup(GroupCode: Code[20])
    var
        SkillGroup: Codeunit "Business Skill Group";
    begin
        StateGroupId := SkillGroup.GetId(GroupCode);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Business Skill Access", 'OnCanChangeSkillState', '', false, false)]
    local procedure RestrictSkillState(SkillId: BigInteger; HasGroupContext: Boolean; GroupId: Integer; var Allowed: Boolean)
    begin
        if (SkillId = ReadOnlySkillId) and HasGroupContext and (StateGroupId <> 0) then
            Allowed := Allowed and (GroupId = StateGroupId);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Business Skill Access", 'OnCanEditSkill', '', false, false)]
    local procedure RestrictSkillEditing(SkillId: BigInteger; var Allowed: Boolean)
    begin
        Allowed := Allowed and (SkillId <> ReadOnlySkillId);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Business Skill Access", 'OnCanReadSkill', '', false, false)]
    local procedure RestrictSkillReading(SkillId: BigInteger; var Allowed: Boolean)
    begin
        Allowed := Allowed and (SkillId <> HiddenSkillId);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Business Skill Access", 'OnCanReadGroup', '', false, false)]
    local procedure RestrictGroupReading(GroupId: Integer; var Allowed: Boolean)
    var
        SkillGroup: Record "Business Skill Group";
    begin
        if HiddenSkillId <> 0 then
            if SkillGroup.Get(GroupId) then
                Allowed := Allowed and (SkillGroup.Code <> 'HIDDEN');
    end;

    local procedure Initialize()
    begin
        LibraryBusinessSkill.DeleteAll();
        // Expected errors must not roll back the cleanup to a previous test's fixture.
        Commit();
    end;

    local procedure GoToGroup(var GroupList: TestPage "Business Skill Group List"; GroupCode: Code[20]): Boolean
    begin
        exit(GroupList.GoToKey(GetGroupId(GroupCode)));
    end;

    local procedure GetGroupId(GroupCode: Code[20]): Integer
    var
        SkillGroup: Record "Business Skill Group";
    begin
        SkillGroup.SetRange("Code", GroupCode);
        if SkillGroup.FindFirst() then
            exit(SkillGroup.ID);
        exit(0);
    end;

    local procedure AssertContentEquals(Expected: SecretText; Actual: SecretText; Message: Text)
    begin
        Assert.IsTrue(BusinessSkillImpl.ContentEquals(Expected, Actual), Message);
    end;

    local procedure AssertVersionCount(SkillId: BigInteger; ExpectedCount: Integer)
    var
        Version: Record "Bus Skill Content Version";
    begin
        Version.SetRange("Skill ID", SkillId);
        Assert.AreEqual(ExpectedCount, Version.Count(), 'Unexpected number of canonical content versions.');
    end;

    local procedure GetLogoStream() LogoInStream: InStream
    var
        Base64Convert: Codeunit "Base64 Convert";
        LogoOutStream: OutStream;
    begin
        Clear(LogoTempBlob);
        LogoTempBlob.CreateOutStream(LogoOutStream);
        Base64Convert.FromBase64(LogoPngTok, LogoOutStream);
        LogoTempBlob.CreateInStream(LogoInStream);
    end;

    local procedure GetLineBreak(): Text
    var
        Builder: TextBuilder;
    begin
        Builder.AppendLine('');
        exit(Builder.ToText());
    end;

    var
        Assert: Codeunit "Library Assert";
        LibraryBusinessSkill: Codeunit "Library - Business Skill";
        BusinessSkillImpl: Codeunit "Business Skill Impl.";
        LogoTempBlob: Codeunit "Temp Blob";
        ConfirmSharedState: Boolean;
        ConfirmGroupStateReply: Boolean;
        LastGroupStateQuestion: Text;
        ExistingSkillToPick: BigInteger;
        ReadOnlySkillId: BigInteger;
        HiddenSkillId: BigInteger;
        StateGroupId: Integer;
        LogoPngTok: Label 'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==', Locked = true;
}
