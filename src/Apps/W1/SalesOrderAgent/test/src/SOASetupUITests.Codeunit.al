// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.SalesOrderAgent.Tests;

using Microsoft.Agent.SalesOrderAgent;
using System.Agents;
using System.AI;
using System.Email;
using System.Test.Library;
using System.TestLibraries.AI;
using System.TestLibraries.Azure.KeyVault;
using System.TestLibraries.Utilities;

codeunit 149980 "SOA Setup UI Tests"
{
    Subtype = Test;
    TestType = IntegrationTest;
    RequiredTestIsolation = Disabled;

    var
        Agent: Codeunit Agent;
        Assert: Codeunit "Library Assert";
        Connector: Codeunit "SOA Setup Test Connector";
        CopilotTestLibrary: Codeunit "Copilot Test Library";
        AzureKeyVaultTestLibrary: Codeunit "Azure Key Vault Test Library";
        OwnedAgentIds: List of [Guid];
        OriginalAgentId: Guid;
        OriginalName: Text[50];
        OriginalInitials: Text[4];
        DialogAgentId: Guid;
        DialogName: Text[50];
        DialogInitials: Text[4];
        DefaultNameCapture: Text;
        DefaultInitialsCapture: Text;
        DialogMode: Option None,Defaults,Seed,Edit,Inspect,Conflict;
        DialogHandled: Boolean;
        SelectAccount: Boolean;
        SelectedAccountB: Boolean;
        SelectFolder: Boolean;
        SelectedFolder: Text;
        ExpectedAccountB: Boolean;
        ExpectedFolder: Text;
        ExpectedMonitoring: Boolean;
        ExpectedActive: Boolean;
        EditedMonitoring: Boolean;
        CancelEdit: Boolean;
        AccountLookupPending: Boolean;
        FolderLookupPending: Boolean;
        ActivationOfferPending: Boolean;
        SaveWithoutMonitoringPending: Boolean;
        ExpectedUniquenessError: Text;
        ActivationOfferQst: Label 'The agent is configured but not active, so it won''t process emails or tasks.\\Do you want to activate it now?', Locked = true;
        SaveWithoutMonitoringQst: Label 'The monitoring of email is not enabled. Are you sure you want to continue?', Locked = true;
        MailboxAndFolderUsedErr: Label 'This email account and folder combination is already used by Sales Order Agent "%1" (%2).', Locked = true;

    trigger OnRun()
    begin
        // [FEATURE] [Sales Order Agent] [Email configuration] [ADO660019]
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    [HandlerFunctions('SetupHandler,AccountsHandler,FoldersHandler,ConfirmHandler')]
    procedure ActiveAgentFolderPersistsWithMonitoringOff()
    begin
        // [SCENARIO 660019-1] Active agent accepts a folder change while monitoring is turned off.
        // [GIVEN] A persisted A/Inbox configuration, monitoring on, on a publicly activated agent.
        Initialize();
        ActivateOriginal();
        InspectOriginal(true, false, 'Inbox', true);

        // [WHEN] Update accepts monitoring off and SalesRequests in the native configuration dialog.
        EditOriginal(false, false, false, true, 'SalesRequests', false);

        // [THEN] A fresh dialog shows SalesRequests and A, monitoring off, and Active remains on.
        InspectOriginal(false, false, 'SalesRequests', true);
        CleanupOwnedAgents();
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    [HandlerFunctions('SetupHandler,AccountsHandler,FoldersHandler,ConfirmHandler')]
    procedure OffFolderIdMovesUniquenessReservation()
    begin
        // [SCENARIO 660019-2] Saving a folder with monitoring off moves its persisted ID reservation.
        // [GIVEN] An active agent with persisted monitoring on and A/Inbox.
        Initialize();
        ActivateOriginal();
        InspectOriginal(true, false, 'Inbox', true);

        // [WHEN] Update accepts monitoring off and A/SalesRequests.
        EditOriginal(false, false, false, true, 'SalesRequests', false);

        // [THEN] A/SalesRequests conflicts with the original agent and A/Inbox is now available.
        // These public probe saves observe a persisted consumer, independently of the folder caption.
        AssertReservation(false, 'SalesRequests', false, 'Inbox');
        CleanupOwnedAgents();
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    [HandlerFunctions('SetupHandler,AccountsHandler,FoldersHandler,ConfirmHandler')]
    procedure AlreadyOffFolderEditPersists()
    begin
        // [SCENARIO 660019-3] A later folder edit persists when monitoring was already saved off.
        // [GIVEN] An active agent with an independently reopened off/A/Inbox configuration.
        Initialize();
        ActivateOriginal();
        EstablishMonitoringOff();

        // [WHEN] Update accepts SalesRequests without changing the off flag.
        EditOriginal(false, false, false, true, 'SalesRequests', false);

        // [THEN] Reopen shows off/A/SalesRequests and its persisted ID replaces the Inbox reservation.
        InspectOriginal(false, false, 'SalesRequests', true);
        AssertReservation(false, 'SalesRequests', false, 'Inbox');
        CleanupOwnedAgents();
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    [HandlerFunctions('SetupHandler,AccountsHandler,FoldersHandler,ConfirmHandler')]
    procedure AccountSwitchWhileOffPersistsCoherentTuple()
    begin
        // [SCENARIO 660019-4] An off account switch persists one coherent account/connector/folder tuple.
        // [GIVEN] An active agent with persisted off/A/Inbox.
        Initialize();
        ActivateOriginal();
        EstablishMonitoringOff();

        // [WHEN] Update accepts account B, clears the prior folder, and selects B/SalesRequests.
        EditOriginal(false, true, true, true, 'SalesRequests', false);

        // [THEN] Reopen shows B/SalesRequests, B's persisted ID is reserved, and A/Inbox is available.
        InspectOriginal(false, true, 'SalesRequests', true);
        AssertReservation(true, 'SalesRequests', false, 'Inbox');
        CleanupOwnedAgents();
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    [HandlerFunctions('SetupHandler,AccountsHandler,FoldersHandler,ConfirmHandler')]
    procedure CancelDiscardsOffFolderEdit()
    begin
        // [SCENARIO 660019-5] Cancel discards an off folder edit without changing persisted configuration.
        // [GIVEN] An active agent with persisted monitoring on and A/Inbox.
        Initialize();
        ActivateOriginal();
        InspectOriginal(true, false, 'Inbox', true);

        // [WHEN] The user clears monitoring, selects SalesRequests, and cancels the dialog.
        EditOriginal(false, false, false, true, 'SalesRequests', true);

        // [THEN] Monitoring on/A/Inbox and the original ID reservation are unchanged.
        InspectOriginal(true, false, 'Inbox', true);
        AssertReservation(false, 'Inbox', false, 'SalesRequests');
        CleanupOwnedAgents();
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    [HandlerFunctions('SetupHandler,AccountsHandler,FoldersHandler,ConfirmHandler')]
    procedure FlagOnlyEditPreservesMailbox()
    begin
        // [SCENARIO 660019-6] Turning monitoring off alone preserves the complete mailbox configuration.
        // [GIVEN] An active agent with persisted monitoring on and A/Inbox.
        Initialize();
        ActivateOriginal();
        InspectOriginal(true, false, 'Inbox', true);

        // [WHEN] Update accepts monitoring off without editing account or folder.
        EditOriginal(false, false, false, false, '', false);

        // [THEN] Monitoring is off, Active is on, and A/Inbox remains displayed and reserved.
        InspectOriginal(false, false, 'Inbox', true);
        AssertReservation(false, 'Inbox', false, 'SalesRequests');
        CleanupOwnedAgents();
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    [HandlerFunctions('SetupHandler,AccountsHandler,FoldersHandler,ConfirmHandler')]
    procedure MonitoringOnFolderEditStillPersists()
    begin
        // [SCENARIO 660019-7] Folder changes still persist on an active monitoring-on agent.
        // [GIVEN] An active agent with persisted monitoring on and A/Inbox.
        Initialize();
        ActivateOriginal();
        InspectOriginal(true, false, 'Inbox', true);

        // [WHEN] Update accepts SalesRequests while leaving monitoring on.
        EditOriginal(true, false, false, true, 'SalesRequests', false);

        // [THEN] Monitoring on/A/SalesRequests is displayed, reserved, and replaces A/Inbox.
        InspectOriginal(true, false, 'SalesRequests', true);
        AssertReservation(false, 'SalesRequests', false, 'Inbox');
        CleanupOwnedAgents();
    end;

    local procedure Initialize()
    var
        MockProvider: DotNet MockAzureKeyVaultSecretProvider;
        SalesOrderAgentAppId: Guid;
    begin
        CleanupOwnedAgents();
        Evaluate(SalesOrderAgentAppId, '23b1772f-b8b8-4e87-9339-9ff7cbb2364b');
        CopilotTestLibrary.RegisterCopilotCapabilityWithAppId(Enum::"Copilot Capability"::"Sales Order Agent", SalesOrderAgentAppId);
        MockProvider := MockProvider.MockAzureKeyVaultSecretProvider();
        MockProvider.AddSecretMapping('SalesOrderAgent-AgentInstructions-SecurityPromptV28', 'Synthetic setup persistence test safety clause.');
        AzureKeyVaultTestLibrary.SetAzureKeyVaultSecretProvider(MockProvider);
        Connector.Initialize();

        // Native creation stays disabled; a public Update seeds the existing-agent branch.
        OriginalAgentId := CreateOwnedAgent(OriginalName, OriginalInitials);
        ConfigureSeed(OriginalAgentId, OriginalName, OriginalInitials, false, 'Inbox', false);
        InspectOriginal(true, false, 'Inbox', false);
    end;

    local procedure CreateOwnedAgent(var AgentName: Text[50]; var Initials: Text[4]): Guid
    var
        TempAgentAccessControl: Record "Agent Access Control" temporary;
        AgentUserName: Code[50];
        TemporaryDisplayName: Text[50];
        NewAgentId: Guid;
    begin
        TemporaryDisplayName := CopyStr('SOA660019-' + DelChr(Format(CreateGuid()), '=', '{}-'), 1, MaxStrLen(TemporaryDisplayName));
        AgentUserName := TemporaryDisplayName;
        TempAgentAccessControl.Init();
        TempAgentAccessControl."User Security ID" := UserSecurityId();
        TempAgentAccessControl."Company Name" := CompanyName();
        TempAgentAccessControl."Can Configure Agent" := true;
        TempAgentAccessControl.Insert();
        NewAgentId := Agent.Create(Enum::"Agent Metadata Provider"::"SO Agent", AgentUserName, TemporaryDisplayName, TempAgentAccessControl);
        OwnedAgentIds.Add(NewAgentId);
        Assert.IsFalse(Agent.IsActive(NewAgentId), 'A native fixture agent must initially be disabled.');
        CaptureDefaultIdentity(NewAgentId, AgentName, Initials);
        exit(NewAgentId);
    end;

    local procedure CaptureDefaultIdentity(AgentId: Guid; var AgentName: Text[50]; var Initials: Text[4])
    begin
        ResetDialog(AgentId, '', '');
        Clear(DefaultNameCapture);
        Clear(DefaultInitialsCapture);
        DialogMode := DialogMode::Defaults;
        RunDialog();
        AgentName := DefaultNameCapture;
        Initials := DefaultInitialsCapture;
    end;

    local procedure ActivateOriginal()
    begin
        Agent.Activate(OriginalAgentId);
        Assert.IsTrue(Agent.IsActive(OriginalAgentId), 'The measured original agent must be Active.');
    end;

    local procedure EstablishMonitoringOff()
    begin
        // This flag-only fixture action is a known passing baseline, not the measured folder edit.
        EditOriginal(false, false, false, false, '', false);
        InspectOriginal(false, false, 'Inbox', true);
    end;

    local procedure ResetDialog(AgentId: Guid; AgentName: Text[50]; Initials: Text[4])
    begin
        Assert.AreEqual(DialogMode::None, DialogMode, 'A previous dialog phase was not completed.');
        DialogAgentId := AgentId;
        DialogName := AgentName;
        DialogInitials := Initials;
        DialogHandled := false;
        SelectAccount := false;
        SelectFolder := false;
        CancelEdit := false;
        AccountLookupPending := false;
        FolderLookupPending := false;
        ActivationOfferPending := false;
        SaveWithoutMonitoringPending := false;
    end;

    local procedure RunDialog()
    begin
        Agent.OpenSetupPageId(Enum::"Agent Metadata Provider"::"SO Agent", DialogAgentId);
        Assert.IsTrue(DialogHandled, 'The expected public configuration dialog was not handled.');
        Assert.IsFalse(AccountLookupPending, 'The account lookup was not handled.');
        Assert.IsFalse(FolderLookupPending, 'The folder lookup was not handled.');
        Assert.IsFalse(ActivationOfferPending, 'The expected disabled-agent activation offer was not handled.');
        Assert.IsFalse(SaveWithoutMonitoringPending, 'The expected monitoring-off save confirmation was not handled.');
        DialogMode := DialogMode::None;
    end;

    local procedure ConfigureSeed(AgentId: Guid; AgentName: Text[50]; Initials: Text[4]; UseAccountB: Boolean; FolderName: Text; ExpectConflict: Boolean)
    begin
        ResetDialog(AgentId, AgentName, Initials);
        if ExpectConflict then
            DialogMode := DialogMode::Conflict
        else
            DialogMode := DialogMode::Seed;
        SelectAccount := true;
        SelectedAccountB := UseAccountB;
        SelectFolder := true;
        SelectedFolder := FolderName;
        ActivationOfferPending := true;
        RunDialog();
    end;

    local procedure EditOriginal(Monitoring: Boolean; ChangeAccount: Boolean; UseAccountB: Boolean; ChangeFolder: Boolean; FolderName: Text; Discard: Boolean)
    begin
        ResetDialog(OriginalAgentId, OriginalName, OriginalInitials);
        DialogMode := DialogMode::Edit;
        EditedMonitoring := Monitoring;
        SelectAccount := ChangeAccount;
        SelectedAccountB := UseAccountB;
        SelectFolder := ChangeFolder;
        SelectedFolder := FolderName;
        CancelEdit := Discard;
        SaveWithoutMonitoringPending := ChangeAccount and not Monitoring and not Discard;
        RunDialog();
    end;

    local procedure InspectOriginal(Monitoring: Boolean; UseAccountB: Boolean; FolderName: Text; Active: Boolean)
    begin
        InspectAgent(OriginalAgentId, OriginalName, OriginalInitials, Monitoring, UseAccountB, FolderName, Active);
    end;

    local procedure InspectAgent(AgentId: Guid; AgentName: Text[50]; Initials: Text[4]; Monitoring: Boolean; UseAccountB: Boolean; FolderName: Text; Active: Boolean)
    begin
        ResetDialog(AgentId, AgentName, Initials);
        DialogMode := DialogMode::Inspect;
        ExpectedMonitoring := Monitoring;
        ExpectedAccountB := UseAccountB;
        ExpectedFolder := FolderName;
        ExpectedActive := Active;
        RunDialog();
        Assert.AreEqual(Active, Agent.IsActive(AgentId), 'Reopening setup must preserve the public Active state.');
        Assert.AreEqual(AgentName, Agent.GetDisplayName(AgentId), 'The native agent identity must be preserved.');
    end;

    local procedure AssertReservation(ReservedAccountB: Boolean; ReservedFolder: Text; FreeAccountB: Boolean; FreeFolder: Text)
    var
        ProbeAgentId: Guid;
        ProbeName: Text[50];
        ProbeInitials: Text[4];
    begin
        ExpectedUniquenessError := StrSubstNo(MailboxAndFolderUsedErr, OriginalName, OriginalInitials);
        ProbeAgentId := CreateOwnedAgent(ProbeName, ProbeInitials);
        // The expected rejected save must not roll back the original persisted configuration.
        Commit();
        ConfigureSeed(ProbeAgentId, ProbeName, ProbeInitials, ReservedAccountB, ReservedFolder, true);
        Assert.IsFalse(Agent.IsActive(ProbeAgentId), 'The rejected probe must remain disabled.');

        ProbeAgentId := CreateOwnedAgent(ProbeName, ProbeInitials);
        ConfigureSeed(ProbeAgentId, ProbeName, ProbeInitials, FreeAccountB, FreeFolder, false);
        InspectAgent(ProbeAgentId, ProbeName, ProbeInitials, true, FreeAccountB, FreeFolder, false);
    end;

    [ModalPageHandler]
    procedure SetupHandler(var SetupPage: TestPage "SOA Setup")
    var
        TempAgentSetupBuffer: Record "Agent Setup Buffer" temporary;
    begin
        Assert.AreNotEqual(DialogMode::None, DialogMode, 'Unexpected setup dialog.');
        Assert.IsFalse(DialogHandled, 'The same setup phase was opened twice.');
        DialogHandled := true;

        if DialogMode = DialogMode::Defaults then begin
            SetupPage.AgentSetupPart.State.AssertEquals(TempAgentSetupBuffer.State::Disabled);
            DefaultNameCapture := SetupPage.AgentName.Value();
            DefaultInitialsCapture := SetupPage.AgentInitials.Value();
            Assert.IsTrue((StrLen(DefaultNameCapture) > 0) and (StrLen(DefaultNameCapture) <= MaxStrLen(DialogName)), 'The public default agent name must be nonempty and fit the setup identity.');
            Assert.IsTrue((StrLen(DefaultInitialsCapture) > 0) and (StrLen(DefaultInitialsCapture) <= MaxStrLen(DialogInitials)), 'The public default agent initials must be nonempty and fit the setup identity.');
            SetupPage.Cancel.Invoke();
            exit;
        end;

        if DialogMode = DialogMode::Inspect then begin
            SetupPage.AgentName.AssertEquals(DialogName);
            SetupPage.AgentInitials.AssertEquals(DialogInitials);
            SetupPage.MailEnabled.AssertEquals(ExpectedMonitoring);
            SetupPage.Mailbox.AssertEquals(Connector.GetAddress(ExpectedAccountB));
            SetupPage.MailboxFolder.AssertEquals(ExpectedFolder);
            if ExpectedActive then
                TempAgentSetupBuffer.State := TempAgentSetupBuffer.State::Enabled
            else
                TempAgentSetupBuffer.State := TempAgentSetupBuffer.State::Disabled;
            SetupPage.AgentSetupPart.State.AssertEquals(TempAgentSetupBuffer.State);
            SetupPage.Cancel.Invoke();
            exit;
        end;

        if DialogMode in [DialogMode::Seed, DialogMode::Conflict] then begin
            SetupPage.AgentSetupPart.State.AssertEquals(TempAgentSetupBuffer.State::Disabled);
            SetupPage.AgentName.SetValue(DialogName);
            SetupPage.AgentInitials.SetValue(DialogInitials);
            SetupPage.DailyEmailLimit.SetValue(10);
            SetupPage.MailEnabled.SetValue(true);
        end else
            SetupPage.MailEnabled.SetValue(EditedMonitoring);

        if SelectAccount then begin
            AccountLookupPending := true;
            SetupPage.Mailbox.AssistEdit();
            Assert.IsFalse(AccountLookupPending, 'Expected account lookup was not consumed.');
            SetupPage.Mailbox.AssertEquals(Connector.GetAddress(SelectedAccountB));
            SetupPage.MailboxFolder.AssertEquals('');
        end;
        if SelectFolder then begin
            FolderLookupPending := true;
            SetupPage.MailboxFolder.AssistEdit();
            Assert.IsFalse(FolderLookupPending, 'Expected folder lookup was not consumed.');
            SetupPage.MailboxFolder.AssertEquals(SelectedFolder);
        end;

        if CancelEdit then begin
            SetupPage.Cancel.Invoke();
            exit;
        end;
        Assert.IsTrue(SetupPage.OK.Enabled(), 'The measured Update action must be enabled.');
        if DialogMode = DialogMode::Conflict then begin
            ClearLastError();
            asserterror SetupPage.OK.Invoke();
            Assert.AreEqual(ExpectedUniquenessError, GetLastErrorText(), 'Only the existing conflict naming the original agent proves the persisted mailbox/folder ID reservation.');
            SetupPage.Cancel.Invoke();
        end else
            SetupPage.OK.Invoke();
    end;

    [ModalPageHandler]
    procedure AccountsHandler(var AccountsPage: TestPage "Email Accounts")
    begin
        Assert.IsTrue(AccountLookupPending, 'Unexpected email account dialog.');
        AccountLookupPending := false;
        AccountsPage.Filter.SetFilter(EmailAddressLookup, Connector.GetAddress(SelectedAccountB));
        AccountsPage.Filter.SetFilter(EmailConnector, Format(Enum::"Email Connector"::"SOA Setup Test Connector"));
        Assert.IsTrue(AccountsPage.First(), 'The expected fixture account is not available.');
        AccountsPage.EmailAddressLookup.AssertEquals(Connector.GetAddress(SelectedAccountB));
        AccountsPage.EmailConnector.AssertEquals(Enum::"Email Connector"::"SOA Setup Test Connector");
        AccountsPage.OK.Invoke();
    end;

    [ModalPageHandler]
    procedure FoldersHandler(var FoldersPage: TestPage "Email Account Folders")
    var
        AccountB: Boolean;
        IndependentExpectedId: Text;
    begin
        Assert.IsTrue(FolderLookupPending, 'Unexpected email folder dialog.');
        FolderLookupPending := false;
        if SelectAccount then
            AccountB := SelectedAccountB;
        // Folder-only original edits are always on account A.
        case SelectedFolder of
            'Inbox':
                if AccountB then
                    IndependentExpectedId := 'b-inbox'
                else
                    IndependentExpectedId := 'a-inbox';
            'SalesRequests':
                if AccountB then
                    IndependentExpectedId := 'b-salesrequests'
                else
                    IndependentExpectedId := 'a-salesrequests';
            else
                Assert.Fail('Unexpected requested folder in the setup test.');
        end;
        FoldersPage.Filter.SetFilter(Name, SelectedFolder);
        Assert.IsTrue(FoldersPage.First(), 'The expected fixture folder is not available.');
        FoldersPage.Name.AssertEquals(SelectedFolder);
        FoldersPage.ID.AssertEquals(IndependentExpectedId);
        FoldersPage.OK.Invoke();
    end;

    [ConfirmHandler]
    procedure ConfirmHandler(Question: Text; var Reply: Boolean)
    begin
        if ActivationOfferPending then begin
            Assert.AreEqual(ActivationOfferQst, Question, 'Only the specifically expected disabled-agent activation offer may be declined.');
            ActivationOfferPending := false;
            Reply := false;
            exit;
        end;
        if SaveWithoutMonitoringPending then begin
            Assert.AreEqual(SaveWithoutMonitoringQst, Question, 'Only the expected active account-switch save warning may be accepted.');
            SaveWithoutMonitoringPending := false;
            Reply := true;
            exit;
        end;
        Assert.Fail('Unexpected confirmation: ' + Question);
    end;

    local procedure CleanupOwnedAgents()
    var
        OwnedAgent: Record Agent;
        OwnedId: Guid;
    begin
        // Quiescence only: the owner must restore the whole combined database after every method,
        // including failures, to remove retained native/provider/capability/task/search state.
        foreach OwnedId in OwnedAgentIds do
            if OwnedAgent.Get(OwnedId) then begin
                if Agent.IsActive(OwnedId) then
                    Agent.Deactivate(OwnedId);
                Assert.IsFalse(Agent.IsActive(OwnedId), 'An owned fixture agent must be disabled before ownership is cleared.');
            end;
        Clear(OwnedAgentIds);
        AzureKeyVaultTestLibrary.ClearSecrets();
        Connector.ResetFixture();
        Clear(DialogAgentId);
        Clear(DialogName);
        Clear(DialogInitials);
        Clear(DefaultNameCapture);
        Clear(DefaultInitialsCapture);
        DialogHandled := false;
        SelectAccount := false;
        SelectFolder := false;
        CancelEdit := false;
        AccountLookupPending := false;
        FolderLookupPending := false;
        ActivationOfferPending := false;
        SaveWithoutMonitoringPending := false;
        DialogMode := DialogMode::None;
    end;
}
