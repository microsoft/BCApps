// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.Test.AI;

using System.AI.Troubleshooting;
using System.AI.Workspace;
using System.Security.AccessControl;
using System.TestLibraries.AI;
using System.TestLibraries.Security.AccessControl;

codeunit 132691 "Troubleshooting Session Pages"
{
    // [FEATURE] Troubleshooting sessions
    Subtype = Test;

    [Test]
    [Scope('OnPrem')]
    procedure ListIsReadOnly()
    var
        Sessions: TestPage "Troubleshooting Sessions";
    begin
        // [SCENARIO] The list cannot be edited, even in edit mode.
        Initialize();

        // [WHEN] A user opens the list in edit mode.
        Sessions.OpenEdit();
        // [THEN] The list and its report fields remain read-only.
        if Sessions.Editable then
            Error('Troubleshooting sessions must remain read-only when opened for editing.');
        if Sessions.TroubleshootingId.Editable() or Sessions.Status.Editable() or
           Sessions.FirstSavedAt.Editable() or Sessions.LastSavedAt.Editable() or
           Sessions.Revision.Editable() or Sessions.OwnerName.Editable()
        then
            Error('Troubleshooting session list fields must remain read-only.');
        Sessions.Close();
    end;

    [Test]
    [Scope('OnPrem')]
    procedure CardIsReadOnly()
    var
        SessionCard: TestPage "Troubleshooting Session Card";
    begin
        // [SCENARIO] The card shows details without allowing edits.
        Initialize();

        // [WHEN] A user opens the card in edit mode.
        SessionCard.OpenEdit();
        // [THEN] The card and its fields remain read-only and the details are visible.
        if SessionCard.Editable then
            Error('The troubleshooting session card must remain read-only when opened for editing.');
        if SessionCard.TroubleshootingId.Editable() or SessionCard.Status.Editable() or
           SessionCard.FirstSavedAt.Editable() or SessionCard.LastSavedAt.Editable() or
           SessionCard.Revision.Editable() or SessionCard.OwnerName.Editable() or
           SessionCard.Details.Editable()
        then
            Error('Troubleshooting session card fields must remain read-only.');
        if not SessionCard.Details.Visible() then
            Error('The troubleshooting session card must show the saved report details.');
        SessionCard.Close();
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ListRespectsConversationFilter()
    var
        Sessions: TestPage "Troubleshooting Sessions";
    begin
        // [SCENARIO] The list respects a conversation filter.
        Initialize();

        // [GIVEN] An open troubleshooting session list.
        Sessions.OpenView();
        // [WHEN] A user filters to a conversation that does not exist.
        Sessions.Filter.SetFilter("Troubleshooting Id", Format(CreateGuid()));
        // [THEN] No session is displayed.
        if Sessions.First() then
            Error('The troubleshooting session list must respect its conversation filter.');
        Sessions.Close();
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ListOpensWithActiveStatusFilter()
    var
        Sessions: TestPage "Troubleshooting Sessions";
    begin
        // [SCENARIO] The list opens on active sessions.
        Initialize();

        // [WHEN] A user opens the list.
        Sessions.OpenView();
        // [THEN] Only active statuses are selected.
        if Sessions.Filter.GetFilter(Status) <> GetActiveStatusFilter() then
            Error('The troubleshooting session list must open with the active status filter.');
        Sessions.Close();
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ShowAllSessionsClearsOnlyStatusFilter()
    var
        Sessions: TestPage "Troubleshooting Sessions";
        ConversationFilter: Text;
    begin
        // [SCENARIO] Showing all statuses preserves the conversation filter.
        Initialize();

        // [GIVEN] An active session list filtered to a conversation.
        Sessions.OpenView();
        Sessions.Filter.SetFilter("Troubleshooting Id", Format(CreateGuid()));
        ConversationFilter := Sessions.Filter.GetFilter("Troubleshooting Id");
        // [WHEN] A user shows all sessions.
        Sessions.ShowAllSessions.Invoke();
        // [THEN] The status filter is cleared and the conversation filter is unchanged.
        if Sessions.Filter.GetFilter(Status) <> '' then
            Error('Show all sessions must clear the status filter.');
        if Sessions.Filter.GetFilter("Troubleshooting Id") <> ConversationFilter then
            Error('Showing all sessions must preserve the conversation filter.');
        Sessions.Close();
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ShowActiveSessionsRestoresOnlyStatusFilter()
    var
        Sessions: TestPage "Troubleshooting Sessions";
        ConversationFilter: Text;
    begin
        // [SCENARIO] Showing active statuses preserves the conversation filter.
        Initialize();

        // [GIVEN] A session list with no status filter, filtered to a conversation.
        Sessions.OpenView();
        Sessions.Filter.SetFilter("Troubleshooting Id", Format(CreateGuid()));
        ConversationFilter := Sessions.Filter.GetFilter("Troubleshooting Id");
        Sessions.ShowAllSessions.Invoke();
        // [WHEN] A user shows active sessions.
        Sessions.ShowActiveSessions.Invoke();
        // [THEN] The active status filter is restored and the conversation filter is unchanged.
        if Sessions.Filter.GetFilter(Status) <> GetActiveStatusFilter() then
            Error('Show active sessions must restore the active status filter.');
        if Sessions.Filter.GetFilter("Troubleshooting Id") <> ConversationFilter then
            Error('Showing active sessions must preserve the conversation filter.');
        Sessions.Close();
    end;

    [Test]
    [Scope('OnPrem')]
    procedure EmptyCardHasNoDetails()
    var
        SessionCard: TestPage "Troubleshooting Session Card";
    begin
        // [SCENARIO] The card has no details when there is no matching report.
        Initialize();

        // [GIVEN] An open troubleshooting session card.
        SessionCard.OpenView();
        // [WHEN] A user filters to a conversation that does not exist.
        SessionCard.Filter.SetFilter("Troubleshooting Id", Format(CreateGuid()));
        // [THEN] The card shows no session or details.
        if SessionCard.First() then
            Error('The troubleshooting session card must respect its conversation filter.');
        SessionCard.Details.AssertEquals('');
        SessionCard.Close();
    end;

    [Test]
    [Scope('OnPrem')]
    procedure CardFormatsSavedConversationInOrder()
    var
        CopilotTestLibrary: Codeunit "Copilot Test Library";
        ReportJson: Text;
        Expected: TextBuilder;
        Apostrophe: Char;
        LineFeed: Char;
    begin
        ReportJson :=
            '{"history":[{"role":"user","text":"First question?"},' +
            '{"role":"assistant","text":"{\"schemaVersion\":1,\"answer\":\"Select \\u0022Alice\\u2019s account\\u0022.\\nThen retry.\",\"assessment\":{},\"contextSources\":[]}"},' +
            '{"role":"user","text":"Follow-up?"},' +
            '{"role":"assistant","text":"{\"schemaVersion\":2,\"answer\":\"It is saved as <draft> & ready.\",\"assessment\":{},\"contextSources\":[]}"},' +
            '{"role":"user","text":"What is in the old report?"},' +
            '{"role":"assistant","text":"{\"answer\":\"This is plain JSON, not an envelope.\"}"}],' +
            '"coverage":{"limitations":["Older questions were omitted."]}}';
        Apostrophe := 8217;
        LineFeed := 10;
        Expected.AppendLine('Question');
        Expected.AppendLine('First question?');
        Expected.AppendLine();
        Expected.AppendLine('Answer');
        Expected.Append('Select "Alice');
        Expected.Append(Format(Apostrophe));
        Expected.Append('s account".');
        Expected.Append(Format(LineFeed));
        Expected.AppendLine('Then retry.');
        Expected.AppendLine();
        Expected.AppendLine('Question');
        Expected.AppendLine('Follow-up?');
        Expected.AppendLine();
        Expected.AppendLine('Answer');
        Expected.AppendLine('It is saved as <draft> & ready.');
        Expected.AppendLine();
        Expected.AppendLine('Question');
        Expected.AppendLine('What is in the old report?');
        Expected.AppendLine();
        Expected.AppendLine('Answer');
        Expected.AppendLine('{"answer":"This is plain JSON, not an envelope."}');
        Expected.AppendLine();
        Expected.AppendLine('Report limitations');
        Expected.AppendLine('Older questions were omitted.');

        if CopilotTestLibrary.FormatTroubleshootingConversation(ReportJson) <> Expected.ToText() then
            Error('The saved conversation must show the decoded questions and answers in order.');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure CardShowsSourcesUnderTheirAnswers()
    var
        CopilotTestLibrary: Codeunit "Copilot Test Library";
        ReportJson: Text;
        Expected: TextBuilder;
    begin
        ReportJson :=
            '{"history":[{"role":"assistant","text":"{\"schemaVersion\":1,\"answer\":\"Check the error.\",\"assessment\":{},' +
            '\"contextSources\":[{\"tool\":\"support_QuerySessionTrail\",\"references\":[' +
            '{\"eventType\":\"ErrorMessage\",\"capturedAtUtc\":\"2026-12-14T08:30:00Z\",\"sessionId\":\"42\"}]}]}"},' +
            '{"role":"assistant","text":"{\"schemaVersion\":2,\"answer\":\"Follow the app guide.\",\"assessment\":{},' +
            '\"contextSources\":[{\"tool\":\"support_GetAppTroubleshootingGuide\",\"references\":[' +
            '{\"appId\":\"app-with-page\",\"helpPageUrl\":\"https://example.com/help?a=1&b=2\",\"packageId\":\"guide-package\"},' +
            '{\"appId\":\"app-with-guide\",\"helpPageUrl\":null,\"packageId\":\"guide-only-package\"}]},' +
            '{\"tool\":\"support_QuerySessionTrail\",\"references\":[' +
            '{\"eventType\":\"UserAction\",\"capturedAtUtc\":\"2026-12-14T08:31:00Z\",\"sessionId\":\"42\",\"eventId\":\"trail-event\"},' +
            '{\"eventType\":\"ErrorMessage\",\"capturedAtUtc\":\"2026-12-14T08:32:00Z\",\"sessionId\":\"42\",\"eventId\":null}]}]}"}]}';

        Expected.AppendLine('Answer');
        Expected.AppendLine('Check the error.');
        Expected.AppendLine();
        Expected.AppendLine('Sources used');
        Expected.AppendLine('Session Trail: ErrorMessage at 2026-12-14T08:30:00Z (session 42)');
        Expected.AppendLine();
        Expected.AppendLine('Answer');
        Expected.AppendLine('Follow the app guide.');
        Expected.AppendLine();
        Expected.AppendLine('Sources used');
        Expected.AppendLine('App guidance: app-with-page');
        Expected.AppendLine('  Help page: https://example.com/help?a=1&b=2');
        Expected.AppendLine('  Guide package ID: guide-package');
        Expected.AppendLine('App guidance: app-with-guide');
        Expected.AppendLine('  Guide package ID: guide-only-package');
        Expected.AppendLine('Session Trail: UserAction at 2026-12-14T08:31:00Z (session 42)');
        Expected.AppendLine('  Event ID: trail-event');
        Expected.AppendLine('Session Trail: ErrorMessage at 2026-12-14T08:32:00Z (session 42)');

        if CopilotTestLibrary.FormatTroubleshootingConversation(ReportJson) <> Expected.ToText() then
            Error('The card must show each answer with its own references, omitting unavailable details.');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure CardKeepsAnswerWithUnreadableSources()
    var
        CopilotTestLibrary: Codeunit "Copilot Test Library";
        ReportJson: Text;
        Expected: TextBuilder;
    begin
        ReportJson :=
            '{"history":[{"role":"assistant","text":"{\"schemaVersion\":2,\"answer\":\"Proceed with the fix.\",\"assessment\":{},' +
            '\"contextSources\":[{\"tool\":\"support_GetAppTroubleshootingGuide\",\"references\":[' +
            'null,{\"appId\":\"app-with-help\",\"helpPageUrl\":\"https://example.com/help\",\"packageId\":null}]}]}"}]}';

        Expected.AppendLine('Answer');
        Expected.AppendLine('Proceed with the fix.');
        Expected.AppendLine();
        Expected.AppendLine('Sources used');
        Expected.AppendLine('App guidance: app-with-help');
        Expected.AppendLine('  Help page: https://example.com/help');
        Expected.AppendLine('Some source references could not be displayed. Download the report JSON to inspect them.');

        if CopilotTestLibrary.FormatTroubleshootingConversation(ReportJson) <> Expected.ToText() then
            Error('An unreadable reference must not hide the answer or readable references.');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure CardExplainsUnreadableHistory()
    var
        CopilotTestLibrary: Codeunit "Copilot Test Library";
    begin
        if CopilotTestLibrary.FormatTroubleshootingConversation('{"history":[{"role":"assistant","text":null}]}') <>
           'The saved conversation could not be displayed. Download the report JSON to inspect it.'
        then
            Error('The card must explain when a saved conversation cannot be displayed.');
    end;

    local procedure Initialize()
    var
        User: Record User;
        UserPermissionsLibrary: Codeunit "User Permissions Library";
    begin
        if User.Get(UserSecurityId()) then
            exit;

        UserPermissionsLibrary.CreateSuperUser(CopyStr(UserId(), 1, MaxStrLen(User."User Name")));
        // Refresh the platform user cache and bind the session to the new user.
        Commit();
    end;

    local procedure GetActiveStatusFilter(): Text
    var
        Entry: Record "Troubleshooting Session Entry";
    begin
        Entry.SetFilter(Status, '%1|%2', Entry.Status::InProgress, Entry.Status::AwaitingUser);
        exit(Entry.GetFilter(Status));
    end;
}
