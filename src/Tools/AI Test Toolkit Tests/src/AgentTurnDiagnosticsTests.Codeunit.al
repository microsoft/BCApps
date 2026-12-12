// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.TestTools.AITestToolkit;

using System.Agents;
using System.TestLibraries.Agents;
using System.TestLibraries.Utilities;
using System.TestTools.TestRunner;

codeunit 149061 "Agent Turn Diagnostics Tests"
{
    Subtype = Test;
    TestPermissions = Disabled;

    trigger OnRun()
    begin
        // [FEATURE] [Agent] [Test Framework] [Turn Diagnostics]
    end;

    var
        Assert: Codeunit "Library Assert";
        LibraryAgent: Codeunit "Library - Agent";
        TestInput: Codeunit "Test Input";
        TestOutput: Codeunit "Test Output";

    [Test]
    procedure SystemStopPrecedesSecondaryValidationFailure()
    var
        TempAgentTask: Record "Agent Task" temporary;
    begin
        // [SCENARIO] Finalization reports a system stop and retains the downstream assertion in the recorded answer.
        // [GIVEN] A system-stopped task with a missing-skill validation failure.
        Initialize(TempAgentTask);

        // [WHEN] The failed turn is finalized.
        asserterror LibraryAgent.FinalizeTurn(TempAgentTask, false, 'Required skill was not loaded.');

        // [THEN] The system stop is raised and both diagnostics remain in the failed answer.
        Assert.ExpectedError('Agent task -1 was stopped by the system.');
        AssertTurnOutput(TempAgentTask, false,
            'Agent task -1 was stopped by the system. Turn validation failure: Required skill was not loaded.');
    end;

    [Test]
    procedure SystemStopPrecedesInterventionValidation()
    var
        TempAgentTask: Record "Agent Task" temporary;
    begin
        // [SCENARIO] An unmet intervention expectation does not hide the system stop.
        // [GIVEN] A stopped task whose test expected an Assistance request.
        Initialize(TempAgentTask);
        TestInput.GetTestInput().Initialize('{"expected_data":{"intervention_request":{"type":"Assistance"}}}');

        // [WHEN] The failed turn is finalized.
        asserterror LibraryAgent.FinalizeTurn(TempAgentTask, false, 'Expected assistance.');

        // [THEN] The task status takes precedence over intervention validation without losing output.
        Assert.ExpectedError('Agent task -1 was stopped by the system.');
        AssertTurnOutput(TempAgentTask, false,
            'Agent task -1 was stopped by the system. Turn validation failure: Expected assistance.');
    end;

    [Test]
    procedure SystemStopWithoutValidationFailure()
    var
        TempAgentTask: Record "Agent Task" temporary;
    begin
        // [SCENARIO] A failed system stop is reported without a caller assertion or diagnostic log entries.
        // [GIVEN] An in-memory stopped task with no log entries.
        Initialize(TempAgentTask);

        // [WHEN] The turn is finalized without a validation error message.
        asserterror LibraryAgent.FinalizeTurn(TempAgentTask, false, '');

        // [THEN] The status alone provides the primary error and recorded reason.
        Assert.ExpectedError('Agent task -1 was stopped by the system.');
        AssertTurnOutput(TempAgentTask, false, 'Agent task -1 was stopped by the system.');
    end;

    [Test]
    procedure OtherTaskStatesPreserveValidationFailures()
    var
        TempAgentTask: Record "Agent Task" temporary;
    begin
        // [SCENARIO] Failed completed, paused, and user-stopped turns retain their existing finalization result.
        // [GIVEN] A completed task with an incorrect business outcome.
        Initialize(TempAgentTask);
        TempAgentTask.Status := TempAgentTask.Status::Completed;

        // [WHEN] The completed turn fails validation.
        Assert.IsFalse(LibraryAgent.FinalizeTurn(TempAgentTask, false, 'Wrong outcome.'), 'A failed turn must not advance.');

        // [THEN] Its original error is preserved.
        AssertTurnOutput(TempAgentTask, false, 'Wrong outcome.');

        // [WHEN] A paused turn without a pending intervention fails validation.
        TempAgentTask.Status := TempAgentTask.Status::Paused;
        Assert.IsFalse(LibraryAgent.FinalizeTurn(TempAgentTask, false, 'Wrong paused outcome.'), 'A failed paused turn must not advance.');

        // [THEN] It is not reclassified as a system stop.
        AssertTurnOutput(TempAgentTask, false, 'Wrong paused outcome.');

        // [WHEN] A user-stopped turn fails validation.
        TempAgentTask.Status := TempAgentTask.Status::"Stopped by User";
        Assert.IsFalse(LibraryAgent.FinalizeTurn(TempAgentTask, false, 'Unexpected cancellation.'), 'A failed cancelled turn must not advance.');

        // [THEN] The cancellation diagnostic is preserved.
        AssertTurnOutput(TempAgentTask, false, 'Unexpected cancellation.');
    end;

    [Test]
    procedure CallerDeclaredSuccessIsUnchanged()
    var
        TempAgentTask: Record "Agent Task" temporary;
    begin
        // [SCENARIO] Finalization preserves an explicitly successful result even when the task was stopped.
        // [GIVEN] A system-stopped task that the caller has validated as successful.
        Initialize(TempAgentTask);

        // [WHEN] The successful single turn is finalized.
        Assert.IsFalse(LibraryAgent.FinalizeTurn(TempAgentTask, true, ''), 'A single-turn test has no next turn.');

        // [THEN] The answer remains successful with no synthesized error.
        AssertTurnOutput(TempAgentTask, true, '');
    end;

    [Test]
    procedure WriterPreservesCallerProvidedResult()
    var
        TempAgentTask: Record "Agent Task" temporary;
    begin
        // [SCENARIO] The output writer serializes its arguments without taking over finalization.
        // [GIVEN] A stopped task and a caller-provided failure reason.
        Initialize(TempAgentTask);

        // [WHEN] The caller writes the turn directly.
        LibraryAgent.WriteTurnToOutput(TempAgentTask, false, 'Caller diagnostic.');

        // [THEN] The writer preserves the supplied result and the task details.
        AssertTurnOutput(TempAgentTask, false, 'Caller diagnostic.');
    end;

    local procedure Initialize(var TempAgentTask: Record "Agent Task" temporary)
    begin
        Clear(TempAgentTask);
        // A negative ID cannot refer to a persisted task; no agent or business records are created.
        TempAgentTask.ID := -1;
        TempAgentTask.Status := TempAgentTask.Status::"Stopped by System";
        TestInput.GetTestInput().Initialize('{"expected_data":{}}');
        TestOutput.TestData().Initialize();
    end;

    local procedure AssertTurnOutput(TempAgentTask: Record "Agent Task" temporary; ExpectedSuccess: Boolean; ExpectedError: Text)
    var
        Answer: JsonObject;
        TaskDetails: JsonObject;
    begin
        Answer := TestOutput.TestData().AsJsonToken().AsObject().GetObject('answer');
        Assert.AreEqual(ExpectedSuccess, Answer.GetBoolean('success'), 'The recorded success must match the caller result.');
        Assert.AreEqual(ExpectedError, Answer.GetText('errorReason'), 'The recorded reason must match the finalization result.');
        TaskDetails := Answer.GetObject('taskDetails');
        Assert.AreEqual(Format(TempAgentTask.ID, 0, 9), TaskDetails.GetText('id'), 'The recorded task ID must be preserved.');
        Assert.AreEqual(Format(TempAgentTask.Status, 0, 9), TaskDetails.GetText('status'), 'The recorded task status must be preserved.');
    end;
}
