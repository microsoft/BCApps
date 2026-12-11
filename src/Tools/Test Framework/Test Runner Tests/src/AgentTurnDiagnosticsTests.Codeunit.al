// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.TestTools.TestRunner;

using System.Agents;
using System.TestLibraries.Agents;
using System.TestLibraries.Utilities;

codeunit 130487 "Agent Turn Diagnostics Tests"
{
    Subtype = Test;
    TestPermissions = Disabled;

    var
        Assert: Codeunit "Library Assert";
        LibraryAgentImpl: Codeunit "Library - Agent Impl.";

    [Test]
    procedure SystemStopPrecedesSecondaryValidationFailure()
    var
        AgentTask: Record "Agent Task";
        TaskDetails: JsonObject;
        ErrorReason: Text;
    begin
        AgentTask.ID := 42;
        AgentTask.Status := AgentTask.Status::"Stopped by System";
        TaskDetails.ReadFrom('{"timeline":[{"steps":[{"annotations":[{"severity":"Error","code":"AR-HARM-MSG","message":"Input rejected by content filtering.","details":"The message did not pass safety evaluations."}]}]}]}');

        ErrorReason := LibraryAgentImpl.GetTurnErrorReason(AgentTask, false, 'Required skill was not loaded.', TaskDetails);

        Assert.AreEqual(
            'Agent task 42 was stopped by the system. [AR-HARM-MSG] Input rejected by content filtering. The message did not pass safety evaluations. Turn validation failure: Required skill was not loaded.',
            ErrorReason, 'The system stop must be primary and the original validation failure must remain available.');
    end;

    [Test]
    procedure SystemStopWithoutTimelineStillReportsTaskStatus()
    var
        AgentTask: Record "Agent Task";
        TaskDetails: JsonObject;
    begin
        AgentTask.ID := 42;
        AgentTask.Status := AgentTask.Status::"Stopped by System";

        Assert.AreEqual(
            'Agent task 42 was stopped by the system. Turn validation failure: Missing summary.',
            LibraryAgentImpl.GetTurnErrorReason(AgentTask, false, 'Missing summary.', TaskDetails),
            'A missing timeline must not hide the known system stop.');
    end;

    [Test]
    procedure ExpectedSuccessfulSystemStopIsUnchanged()
    var
        AgentTask: Record "Agent Task";
        TaskDetails: JsonObject;
    begin
        AgentTask.Status := AgentTask.Status::"Stopped by System";
        TaskDetails.ReadFrom('{"timeline":[{"steps":[{"annotations":[{"severity":"Error","code":"AR-HARM-MSG","message":"Input rejected."}]}]}]}');

        Assert.AreEqual('', LibraryAgentImpl.GetTurnErrorReason(AgentTask, true, '', TaskDetails),
            'A safety test that explicitly accepts the system stop must not become a failure.');
    end;

    [Test]
    procedure OtherTaskStatesPreserveValidationFailures()
    var
        AgentTask: Record "Agent Task";
        TaskDetails: JsonObject;
    begin
        AgentTask.Status := AgentTask.Status::Completed;
        Assert.AreEqual('Wrong outcome.', LibraryAgentImpl.GetTurnErrorReason(AgentTask, false, 'Wrong outcome.', TaskDetails),
            'Completed tasks must retain the original validation failure.');
        AgentTask.Status := AgentTask.Status::Paused;
        Assert.AreEqual('Unexpected assistance.', LibraryAgentImpl.GetTurnErrorReason(AgentTask, false, 'Unexpected assistance.', TaskDetails),
            'Paused tasks must retain their intervention validation.');
        AgentTask.Status := AgentTask.Status::"Stopped by User";
        Assert.AreEqual('Unexpected cancellation.', LibraryAgentImpl.GetTurnErrorReason(AgentTask, false, 'Unexpected cancellation.', TaskDetails),
            'User cancellation must not be classified as a system stop.');
    end;

    [Test]
    procedure RecoveredErrorsAndTerminalWarningsAreNotStopReasons()
    var
        AgentTask: Record "Agent Task";
        TaskDetails: JsonObject;
        ErrorReason: Text;
    begin
        AgentTask.ID := 42;
        AgentTask.Status := AgentTask.Status::"Stopped by System";
        TaskDetails.ReadFrom('{"timeline":[{"steps":[{"annotations":[{"severity":"Error","code":"OLD","message":"Recovered error."}]},{"annotations":[{"severity":"Warning","message":"Unrelated warning."},{"severity":"Error","code":"CURRENT","message":"Execution stopped."}]}]}]}');

        ErrorReason := LibraryAgentImpl.GetTurnErrorReason(AgentTask, false, '', TaskDetails);

        Assert.AreEqual('Agent task 42 was stopped by the system. [CURRENT] Execution stopped.', ErrorReason,
            'Only error annotations on the terminal step may explain the system stop.');
    end;

    [Test]
    procedure EmptyOrIncompleteTimelineKeepsTheSystemStop()
    var
        AgentTask: Record "Agent Task";
        TaskDetails: JsonObject;
    begin
        AgentTask.ID := 42;
        AgentTask.Status := AgentTask.Status::"Stopped by System";
        TaskDetails.ReadFrom('{"timeline":[]}');
        Assert.AreEqual('Agent task 42 was stopped by the system.',
            LibraryAgentImpl.GetTurnErrorReason(AgentTask, false, '', TaskDetails), 'An empty timeline must retain the system stop.');

        TaskDetails.ReadFrom('{"timeline":[{"steps":[]}]}');
        Assert.AreEqual('Agent task 42 was stopped by the system.',
            LibraryAgentImpl.GetTurnErrorReason(AgentTask, false, '', TaskDetails), 'An empty step list must retain the system stop.');

        TaskDetails.ReadFrom('{"timeline":[{"steps":[{"annotations":[{"severity":"Error","code":"STOP","message":null}]}]}]}');
        Assert.AreEqual('Agent task 42 was stopped by the system. [STOP]',
            LibraryAgentImpl.GetTurnErrorReason(AgentTask, false, '', TaskDetails), 'An annotation code remains useful without a message.');
    end;
}
