// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.Test.Agents.PayablesAgent;

using Microsoft.Agent.PayablesAgent;
using System.Agents;
using System.AI;
using System.Privacy;
using System.TestLibraries.AI;
using System.TestLibraries.Utilities;

codeunit 133736 "PA Setup Page Tests"
{
    Subtype = Test;
    TestType = Uncategorized;
    TestPermissions = Disabled;
    Access = Internal;

    var
        Assert: Codeunit Assert;
        LibraryVariableStorage: Codeunit "Library - Variable Storage";
        AzureOpenAITxt: Label 'Azure OpenAI', Locked = true;
        KnownSendersOpenedTxt: Label 'Known senders opened', Locked = true;

    [Test]
    [HandlerFunctions('SetupPageUseLinksHandler,MessageHandler')]
    procedure SetupOpenedForOtherAgentDoesNotOpenLinkedSetup()
    var
        PayablesAgentSetup: Record "Payables Agent Setup";
        Agent: Codeunit Agent;
        OtherAgentId: Guid;
        OtherAgentUserName: Code[50];
    begin
        // [SCENARIO 654743] The setup opened for another company's agent doesn't open the pages that save setup in this company.
        // [GIVEN] An agent that isn't this company's Payables Agent.
        Initialize();
        OtherAgentId := CreateAgent();
        OtherAgentUserName := Agent.GetUserName(OtherAgentId);

        // [WHEN] Its setup is opened through Configure, the known senders and additional fields links are used, and the page is closed.
        Agent.OpenSetupPageId(Enum::"Agent Metadata Provider"::"Payables Agent", OtherAgentId);

        // [THEN] Opening the page and each link show the message that names the agent, and no other page opens.
        Assert.AreEqual(3, LibraryVariableStorage.Length(), 'Opening the setup and each link should show the message');
        while LibraryVariableStorage.Length() > 0 do
            Assert.IsSubstring(LibraryVariableStorage.DequeueText(), OtherAgentUserName);

        // [THEN] The company's setup isn't linked to that agent.
        if PayablesAgentSetup.TryGetSetup() then
            Assert.AreNotEqual(OtherAgentId, PayablesAgentSetup."User Security Id", 'The company setup must not be linked to another company''s agent');
    end;

    [Test]
    [HandlerFunctions('SetupPageOpenKnownSendersHandler,KnownSendersPageHandler')]
    procedure SetupOpenedForCompanyAgentOpensKnownSenders()
    var
        Agent: Codeunit Agent;
        CompanyAgentId: Guid;
    begin
        // [SCENARIO 654743] The setup opened for this company's own agent works as before.
        // [GIVEN] An agent linked in this company's Payables Agent setup.
        Initialize();
        CompanyAgentId := CreateAgent();
        LinkCompanyAgent(CompanyAgentId);

        // [WHEN] Its setup is opened through Configure and the known senders link is used.
        Agent.OpenSetupPageId(Enum::"Agent Metadata Provider"::"Payables Agent", CompanyAgentId);

        // [THEN] No message is shown and the known senders page opens.
        Assert.AreEqual(KnownSendersOpenedTxt, LibraryVariableStorage.DequeueText(), 'The known senders page should open');
        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    [HandlerFunctions('KnownSendersPageHandler')]
    procedure SetupOpenedWithoutAgentOpensKnownSenders()
    var
        PayablesAgentSetupPage: TestPage "Payables Agent Setup";
    begin
        // [SCENARIO 654743] The setup opened without an agent, as from "+", works as before.
        Initialize();

        // [WHEN] The setup is opened without an agent and the known senders link is used.
        PayablesAgentSetupPage.OpenEdit();
        PayablesAgentSetupPage.ManageKnownSenders.Drilldown();
        PayablesAgentSetupPage.Close();

        // [THEN] No message is shown and the known senders page opens.
        Assert.AreEqual(KnownSendersOpenedTxt, LibraryVariableStorage.DequeueText(), 'The known senders page should open');
        LibraryVariableStorage.AssertEmpty();
    end;

    local procedure Initialize()
    var
        LibraryCopilotCapability: Codeunit "Library - Copilot Capability";
        PrivacyNotice: Codeunit "Privacy Notice";
    begin
        LibraryVariableStorage.Clear();
        LibraryCopilotCapability.ActivateCopilotCapability(Enum::"Copilot Capability"::"Payables Agent", '14aa1237-2f69-4c25-9a68-fa7d54e08613');
        PrivacyNotice.SetApprovalState(AzureOpenAITxt, "Privacy Notice Approval State"::Agreed);
    end;

    local procedure CreateAgent(): Guid
    var
        TempAgentAccessControl: Record "Agent Access Control" temporary;
        Agent: Codeunit Agent;
        UserName: Code[50];
    begin
        UserName := CopyStr('PA TEST ' + DelChr(Format(CreateGuid()), '=', '{}-'), 1, MaxStrLen(UserName));
        exit(Agent.Create(Enum::"Agent Metadata Provider"::"Payables Agent", UserName, 'Payables Agent', TempAgentAccessControl));
    end;

    local procedure LinkCompanyAgent(AgentId: Guid)
    var
        PayablesAgentSetup: Record "Payables Agent Setup";
    begin
        PayablesAgentSetup.GetOrCreateSetup();
        PayablesAgentSetup."User Security Id" := AgentId;
        PayablesAgentSetup.Modify();
    end;

    [ModalPageHandler]
    procedure SetupPageUseLinksHandler(var PayablesAgentSetupPage: TestPage "Payables Agent Setup")
    begin
        PayablesAgentSetupPage.ManageKnownSenders.Drilldown();
        PayablesAgentSetupPage."Purchase Line Fields".Drilldown();
        PayablesAgentSetupPage.Cancel().Invoke();
    end;

    [ModalPageHandler]
    procedure SetupPageOpenKnownSendersHandler(var PayablesAgentSetupPage: TestPage "Payables Agent Setup")
    begin
        PayablesAgentSetupPage.ManageKnownSenders.Drilldown();
        PayablesAgentSetupPage.Cancel().Invoke();
    end;

    [ModalPageHandler]
    procedure KnownSendersPageHandler(var PAKnownSenders: TestPage "PA Known Senders")
    begin
        LibraryVariableStorage.Enqueue(KnownSendersOpenedTxt);
        PAKnownSenders.Close();
    end;

    [MessageHandler]
    procedure MessageHandler(Message: Text[1024])
    begin
        LibraryVariableStorage.Enqueue(Message);
    end;
}
