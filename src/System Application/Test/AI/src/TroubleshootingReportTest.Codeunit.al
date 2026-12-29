// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.Test.AI;

using System.TestLibraries.AI;

codeunit 132692 "Troubleshooting Report Test"
{
    // [FEATURE] Troubleshooting reports
    Subtype = Test;

    [Test]
    [Scope('OnPrem')]
    procedure FormatsSavedConversationInOrder()
    var
        CopilotTestLibrary: Codeunit "Copilot Test Library";
        ReportJson: Text;
        Actual: Text;
        Expected: TextBuilder;
        Apostrophe: Char;
        LineFeed: Char;
    begin
        // [SCENARIO] Structured and legacy answers are readable in the order they were saved.
        // [GIVEN] A report with v1, v2, and legacy answers and a coverage limitation.
        ReportJson :=
            '{"history":[{"role":"user","text":"First question?"},' +
            '{"role":"assistant","text":"{\"schemaVersion\":1,\"answer\":\"Select \\u0022Alice\\u2019s account\\u0022.\\nThen retry.\",\"assessment\":{},\"contextSources\":[]}"},' +
            '{"role":"user","text":"Follow-up?"},' +
            '{"role":"assistant","text":"{\"schemaVersion\":2,\"answer\":\"It is saved as <draft> & ready.\",\"assessment\":{},\"contextSources\":[]}"},' +
            '{"role":"user","text":"What is in the old report?"},' +
            '{"role":"assistant","text":"{\"answer\":\"This is plain JSON, not an envelope.\"}"}],' +
            '"coverage":{"limitations":["Older questions were omitted."]}}';

        // [WHEN] The report is formatted for the reader.
        Actual := CopilotTestLibrary.FormatTroubleshootingConversation(ReportJson);

        // [THEN] It preserves turn order, decoded punctuation, legacy text, and the limitation.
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

        if Actual <> Expected.ToText() then
            Error('The saved conversation must show the decoded questions and answers in order.');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ShowsSourcesUnderTheirAnswers()
    var
        CopilotTestLibrary: Codeunit "Copilot Test Library";
        CurrentModule: ModuleInfo;
        ReportJson: Text;
        Actual: Text;
        Expected: TextBuilder;
        MissingAppId: Text;
    begin
        // [SCENARIO] Sources explain what each answer relied on without showing raw JSON.
        // [GIVEN] A v1 Session Trail reference and v2 references to events, an installed app, and an unavailable app.
        NavApp.GetCurrentModuleInfo(CurrentModule);
        MissingAppId := Format(CreateGuid());
        ReportJson :=
            '{"history":[{"role":"assistant","text":"{\"schemaVersion\":1,\"answer\":\"Check the error.\",\"assessment\":{},' +
            '\"contextSources\":[{\"tool\":\"support_QuerySessionTrail\",\"references\":[' +
            '{\"eventType\":\"ErrorMessage\",\"capturedAtUtc\":\"2026-12-14T08:30:00Z\",\"sessionId\":\"42\"}]}]}"},' +
            '{"role":"assistant","text":"{\"schemaVersion\":2,\"answer\":\"Follow the app guide.\",\"assessment\":{},' +
            '\"contextSources\":[{\"tool\":\"support_GetAppTroubleshootingGuide\",\"references\":[' +
            '{\"appId\":\"%1\",\"helpPageUrl\":\"https://example.com/help?a=1&b=2\",\"packageId\":\"guide-package\"},' +
            '{\"appId\":\"%2\",\"helpPageUrl\":null,\"packageId\":\"guide-only-package\"}]},' +
            '{\"tool\":\"support_QuerySessionTrail\",\"references\":[' +
            '{\"eventType\":\"UserAction\",\"capturedAtUtc\":\"2026-12-14T08:31:00Z\",\"sessionId\":\"42\",\"eventId\":\"trail-event\"},' +
            '{\"eventType\":\"ErrorMessage\",\"capturedAtUtc\":\"unknown time\",\"sessionId\":\"42\",\"eventId\":null}]}]}"}]}';
        ReportJson := StrSubstNo(ReportJson, Format(CurrentModule.Id()), MissingAppId);

        // [WHEN] The report is formatted for the reader.
        Actual := CopilotTestLibrary.FormatTroubleshootingConversation(ReportJson);

        // [THEN] Sources show readable app and event captions where possible and keep the original value otherwise.
        Expected.AppendLine('Answer');
        Expected.AppendLine('Check the error.');
        Expected.AppendLine();
        Expected.AppendLine('Sources used');
        Expected.AppendLine('Session Trail: Error at ' + DisplayUtc('2026-12-14T08:30:00Z'));
        Expected.AppendLine();
        Expected.AppendLine('Answer');
        Expected.AppendLine('Follow the app guide.');
        Expected.AppendLine();
        Expected.AppendLine('Sources used');
        Expected.AppendLine('App guidance: ' + CurrentModule.Name() + ' (' + CurrentModule.Publisher() + ')');
        Expected.AppendLine('  Help page: https://example.com/help?a=1&b=2');
        Expected.AppendLine('  Guide package ID: guide-package');
        Expected.AppendLine('App guidance: ' + MissingAppId);
        Expected.AppendLine('  Guide package ID: guide-only-package');
        Expected.AppendLine('Session Trail: User action at ' + DisplayUtc('2026-12-14T08:31:00Z'));
        Expected.AppendLine('  Event ID: trail-event');
        Expected.AppendLine('Session Trail: Error at unknown time');

        if Actual <> Expected.ToText() then
            Error('The saved conversation must show readable sources with the answer that used them.');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure KeepsAnswerWithUnreadableSources()
    var
        CopilotTestLibrary: Codeunit "Copilot Test Library";
        ReportJson: Text;
        Actual: Text;
        Expected: TextBuilder;
    begin
        // [SCENARIO] A corrupt source does not hide an answer or its other sources.
        // [GIVEN] A v2 answer with one invalid reference and one help-page reference.
        ReportJson :=
            '{"history":[{"role":"assistant","text":"{\"schemaVersion\":2,\"answer\":\"Proceed with the fix.\",\"assessment\":{},' +
            '\"contextSources\":[{\"tool\":\"support_GetAppTroubleshootingGuide\",\"references\":[' +
            'null,{\"appId\":\"app-with-help\",\"helpPageUrl\":\"https://example.com/help\",\"packageId\":null}]}]}"}]}';

        // [WHEN] The report is formatted for the reader.
        Actual := CopilotTestLibrary.FormatTroubleshootingConversation(ReportJson);

        // [THEN] The answer and the valid reference remain visible with a notice about missing sources.
        Expected.AppendLine('Answer');
        Expected.AppendLine('Proceed with the fix.');
        Expected.AppendLine();
        Expected.AppendLine('Sources used');
        Expected.AppendLine('App guidance: app-with-help');
        Expected.AppendLine('  Help page: https://example.com/help');
        Expected.AppendLine('Some source references could not be displayed. Download the report JSON to inspect them.');

        if Actual <> Expected.ToText() then
            Error('An unreadable reference must not hide the answer or readable references.');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure KeepsReadableMessages()
    var
        CopilotTestLibrary: Codeunit "Copilot Test Library";
        ReportJson: Text;
        Actual: Text;
        Expected: TextBuilder;
    begin
        // [SCENARIO] A partially unreadable history still shows the readable conversation.
        // [GIVEN] A question and an answer with an unknown role and a malformed entry between them.
        ReportJson :=
            '{"history":[{"role":"user","text":"What failed?"},{"role":"tool","text":"Tool output"},' +
            '{"role":"assistant","text":null},{"role":"assistant","text":"The posting date was blocked."}]}';

        // [WHEN] The report is formatted for the reader.
        Actual := CopilotTestLibrary.FormatTroubleshootingConversation(ReportJson);

        // [THEN] The readable turns are kept in order and one notice explains the skipped entries.
        Expected.AppendLine('Question');
        Expected.AppendLine('What failed?');
        Expected.AppendLine();
        Expected.AppendLine('Answer');
        Expected.AppendLine('The posting date was blocked.');
        Expected.AppendLine();
        Expected.AppendLine('Some saved messages could not be displayed. Download the report JSON to inspect them.');

        if Actual <> Expected.ToText() then
            Error('Unreadable messages must not hide the rest of the conversation.');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ExplainsUnreadableHistory()
    var
        CopilotTestLibrary: Codeunit "Copilot Test Library";
        ReportJson: Text;
        Actual: Text;
    begin
        // [SCENARIO] The reader is told when no saved messages can be displayed.
        // [GIVEN] A report whose only saved message is missing the answer.
        ReportJson := '{"history":[{"role":"assistant","text":null}]}';

        // [WHEN] The report is formatted for the reader.
        Actual := CopilotTestLibrary.FormatTroubleshootingConversation(ReportJson);

        // [THEN] The display directs the reader to the original report.
        if Actual <> 'The saved conversation could not be displayed. Download the report JSON to inspect it.' then
            Error('The card must explain when a saved conversation cannot be displayed.');
    end;

    local procedure DisplayUtc(CapturedAtUtc: Text): Text
    var
        CapturedAt: DateTime;
    begin
        Evaluate(CapturedAt, CapturedAtUtc, 9);
        exit(Format(CapturedAt));
    end;
}
