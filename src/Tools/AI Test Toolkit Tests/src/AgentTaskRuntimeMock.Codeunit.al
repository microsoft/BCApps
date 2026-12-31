// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.TestTools.AITestToolkit;

using System.Agents;
using System.TestLibraries.Agents;
using System.TestLibraries.Utilities;
using System.TestTools.TestRunner;

codeunit 149062 "Agent Task Runtime Mock"
{
    Access = Internal;
    EventSubscriberInstance = Manual;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Library - Agent Impl.", 'OnBeforeAddTaskRuntimeDetails', '', false, false)]
    local procedure OnBeforeAddTaskRuntimeDetails(var AgentTask: Record "Agent Task"; var AgentTaskTestOutput: Codeunit "Test Output Json"; FromDateTime: DateTime; var IsHandled: Boolean)
    var
        Assert: Codeunit "Library Assert";
    begin
        Assert.IsTrue(AgentTask.IsTemporary(), 'The runtime mock must only handle temporary test tasks.');
        AgentTaskTestOutput.Add('agentLanguageCulture', 'en-US');
        AgentTaskTestOutput.Add('agentLocaleCulture', 'en-US');
        AgentTaskTestOutput.AddArray('messages');
        IsHandled := true;
    end;
}
