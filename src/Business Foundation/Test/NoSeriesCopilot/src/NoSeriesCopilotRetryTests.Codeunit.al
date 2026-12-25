// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Foundation.NoSeries.Test;

using System.AI;
using System.TestLibraries.AI;
using System.TestLibraries.Utilities;

codeunit 134533 "No. Series Copilot Retry Tests"
{
    Subtype = Test;

    var
        LibraryAssert: Codeunit "Library Assert";
        NoSeriesCopilotTestLib: Codeunit "Library - No. Series Copilot";
        AzureOpenAITestLibrary: Codeunit "Azure OpenAI Test Library";

    [Test]
    procedure InvalidCompletionCanBeRetried()
    var
        ChatMessages: Codeunit "AOAI Chat Messages";
        InitialMessageCount: Integer;
    begin
        ChatMessages.AddUserMessage('Generate a number series');
        InitialMessageCount := ChatMessages.GetHistory().Count();

        AddToolExchange(ChatMessages, 'failed', '[]');
        LibraryAssert.IsFalse(NoSeriesCopilotTestLib.ReviewToolCompletion(ChatMessages, InitialMessageCount, 1), 'An empty result should be retried.');
        LibraryAssert.AreEqual(InitialMessageCount, ChatMessages.GetHistory().Count(), 'The failed tool call and response should both be removed.');
        LibraryAssert.AreEqual('Generate a number series', ChatMessages.GetLastMessage(), 'The original request should be ready to resend.');

        AddToolExchange(ChatMessages, 'retry', '[{"exists":true}]');
        LibraryAssert.IsTrue(NoSeriesCopilotTestLib.ReviewToolCompletion(ChatMessages, InitialMessageCount, 1), 'The valid retry should succeed.');
        LibraryAssert.AreEqual(InitialMessageCount + 2, ChatMessages.GetHistory().Count(), 'A successful exchange should be retained.');
    end;

    [Test]
    procedure FailedAttemptPreservesEarlierTurns()
    var
        ChatMessages: Codeunit "AOAI Chat Messages";
        InitialMessageCount: Integer;
    begin
        ChatMessages.AddUserMessage('Earlier request');
        AddToolExchange(ChatMessages, 'earlier', '[{"exists":true}]');
        ChatMessages.AddUserMessage('Current request');
        InitialMessageCount := ChatMessages.GetHistory().Count();

        ChatMessages.AddAssistantMessage('Generating suggestions');
        AddToolExchange(ChatMessages, 'failed', '[]');
        LibraryAssert.IsFalse(NoSeriesCopilotTestLib.ReviewToolCompletion(ChatMessages, InitialMessageCount, 1), 'An empty result should be retried.');

        LibraryAssert.AreEqual(InitialMessageCount, ChatMessages.GetHistory().Count(), 'Only the messages from this attempt should be removed.');
        LibraryAssert.AreEqual(Enum::"AOAI Chat Roles"::Assistant, ChatMessages.GetHistoryRoles().Get(2), 'The earlier call should be retained.');
        LibraryAssert.AreEqual('[{"exists":true}]', ChatMessages.GetHistory().Get(3), 'The earlier tool result should be retained.');
        LibraryAssert.AreEqual('Current request', ChatMessages.GetLastMessage(), 'The current request should be retained.');
    end;

    local procedure AddToolExchange(ChatMessages: Codeunit "AOAI Chat Messages"; CallId: Text; Result: Text)
    begin
        AzureOpenAITestLibrary.SetToolCalls(ChatMessages, CallId, 'GenerateNumberSeries');
        ChatMessages.AddToolMessage(CallId, 'GenerateNumberSeries', Result);
    end;
}
