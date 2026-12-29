// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.AI.Troubleshooting;

codeunit 7790 "Troubleshooting Formatter"
{
    Access = Internal;
    InherentEntitlements = X;
    InherentPermissions = X;

    internal procedure FormatConversation(ReportJson: Text): Text
    var
        Report: JsonObject;
        History: JsonToken;
        Entry: JsonToken;
        Conversation: TextBuilder;
        HasUnreadableMessages: Boolean;
    begin
        if not Report.ReadFrom(ReportJson) then
            exit(InvalidReportLbl);
        if not Report.Get('history', History) or not History.IsArray() then
            exit(InvalidReportLbl);

        foreach Entry in History.AsArray() do
            if not TryAppendMessage(Entry, Conversation) then
                HasUnreadableMessages := true;

        if Conversation.Length() = 0 then begin
            if HasUnreadableMessages then
                exit(InvalidReportLbl);
            exit(EmptyHistoryLbl);
        end;

        if HasUnreadableMessages then begin
            Conversation.AppendLine();
            Conversation.AppendLine(UnreadableMessagesLbl);
        end;
        AppendLimitations(Report, Conversation);
        exit(Conversation.ToText());
    end;

    local procedure TryAppendMessage(Entry: JsonToken; var Conversation: TextBuilder): Boolean
    var
        Message: JsonObject;
        Role: Text;
        MessageText: Text;
    begin
        if not Entry.IsObject() then
            exit(false);
        Message := Entry.AsObject();
        if not TryReadText(Message, 'role', Role) or not TryReadText(Message, 'text', MessageText) then
            exit(false);
        if not (Role in ['user', 'assistant']) then
            exit(false);

        if Conversation.Length() <> 0 then
            Conversation.AppendLine();
        if Role = 'user' then begin
            Conversation.AppendLine(QuestionLbl);
            Conversation.AppendLine(MessageText);
        end else begin
            Conversation.AppendLine(AnswerLbl);
            AppendAnswer(MessageText, Conversation);
        end;
        exit(true);
    end;

    local procedure AppendAnswer(MessageText: Text; var Conversation: TextBuilder)
    var
        Response: JsonObject;
        Assessment: JsonToken;
        Sources: JsonToken;
        Version: Text;
        Answer: Text;
    begin
        if Response.ReadFrom(MessageText) then
            if TryReadText(Response, 'schemaVersion', Version) and (Version in ['1', '2']) and
               Response.Get('assessment', Assessment) and Assessment.IsObject() and
               Response.Get('contextSources', Sources) and Sources.IsArray() and
               TryReadText(Response, 'answer', Answer)
            then begin
                Conversation.AppendLine(Answer);
                AppendSources(Sources.AsArray(), Conversation);
                exit;
            end;
        Conversation.AppendLine(MessageText);
    end;

    local procedure AppendSources(Sources: JsonArray; var Conversation: TextBuilder)
    var
        Source: JsonToken;
        SourceLines: TextBuilder;
        HasUnreadableReferences: Boolean;
    begin
        foreach Source in Sources do
            if not TryAppendSourceGroup(Source, SourceLines) then
                HasUnreadableReferences := true;

        if (SourceLines.Length() = 0) and not HasUnreadableReferences then
            exit;

        Conversation.AppendLine();
        Conversation.AppendLine(SourcesUsedLbl);
        Conversation.Append(SourceLines.ToText());
        if HasUnreadableReferences then
            Conversation.AppendLine(UnreadableSourcesLbl);
    end;

    local procedure TryAppendSourceGroup(Source: JsonToken; var SourceLines: TextBuilder): Boolean
    var
        SourceGroup: JsonObject;
        References: JsonToken;
        SourceReference: JsonToken;
        Tool: Text;
        AllReferencesDisplayed: Boolean;
    begin
        if not Source.IsObject() then
            exit(false);
        SourceGroup := Source.AsObject();
        if not TryReadText(SourceGroup, 'tool', Tool) or not SourceGroup.Get('references', References) or not References.IsArray() then
            exit(false);

        AllReferencesDisplayed := true;
        foreach SourceReference in References.AsArray() do
            if not TryAppendReference(Tool, SourceReference, SourceLines) then
                AllReferencesDisplayed := false;
        exit(AllReferencesDisplayed);
    end;

    local procedure TryAppendReference(Tool: Text; SourceReference: JsonToken; var SourceLines: TextBuilder): Boolean
    var
        Entry: JsonObject;
        EventType: Text;
        CaptureTime: Text;
        AppId: Text;
        Detail: Text;
    begin
        if not SourceReference.IsObject() then
            exit(false);
        Entry := SourceReference.AsObject();
        case Tool of
            'support_QuerySessionTrail':
                begin
                    if not TryReadText(Entry, 'eventType', EventType) or not TryReadText(Entry, 'capturedAtUtc', CaptureTime) then
                        exit(false);
                    SourceLines.AppendLine(StrSubstNo(SessionTrailSourceLbl, GetEventTypeCaption(EventType), FormatCaptureTime(CaptureTime)));
                    if TryReadText(Entry, 'eventId', Detail) and (Detail <> '') then
                        SourceLines.AppendLine(StrSubstNo(EventIdLbl, Detail));
                end;
            'support_GetAppTroubleshootingGuide':
                begin
                    if not TryReadText(Entry, 'appId', AppId) then
                        exit(false);
                    SourceLines.AppendLine(StrSubstNo(AppGuidanceSourceLbl, GetAppCaption(AppId)));
                    if TryReadText(Entry, 'helpPageUrl', Detail) and (Detail <> '') then
                        SourceLines.AppendLine(StrSubstNo(HelpPageLbl, Detail));
                    if TryReadText(Entry, 'packageId', Detail) and (Detail <> '') then
                        SourceLines.AppendLine(StrSubstNo(GuidePackageIdLbl, Detail));
                end;
            else
                exit(false);
        end;
        exit(true);
    end;

    local procedure GetEventTypeCaption(EventType: Text): Text
    begin
        case EventType of
            'ErrorMessage':
                exit(ErrorLbl);
            'UserAction':
                exit(UserActionLbl);
        end;
        exit(EventType);
    end;

    local procedure FormatCaptureTime(CaptureTime: Text): Text
    var
        CapturedAt: DateTime;
    begin
        if Evaluate(CapturedAt, CaptureTime, 9) then
            exit(Format(CapturedAt));
        exit(CaptureTime);
    end;

    local procedure GetAppCaption(AppIdText: Text): Text
    var
        AppId: Guid;
        AppInfo: ModuleInfo;
    begin
        if not Evaluate(AppId, AppIdText) or IsNullGuid(AppId) then
            exit(AppIdText);
        if not NavApp.GetModuleInfo(AppId, AppInfo) then
            exit(AppIdText);
        exit(StrSubstNo(AppNamePublisherLbl, AppInfo.Name(), AppInfo.Publisher()));
    end;

    local procedure AppendLimitations(Report: JsonObject; var Conversation: TextBuilder)
    var
        Coverage: JsonToken;
        Limitations: JsonToken;
        Limitation: JsonToken;
    begin
        if not Report.Get('coverage', Coverage) or not Coverage.IsObject() then
            exit;
        if not Coverage.AsObject().Get('limitations', Limitations) or not Limitations.IsArray() then
            exit;
        if Limitations.AsArray().Count() = 0 then
            exit;

        Conversation.AppendLine();
        Conversation.AppendLine(LimitationsLbl);
        foreach Limitation in Limitations.AsArray() do
            if Limitation.IsValue() then
                if not Limitation.AsValue().IsNull() then
                    Conversation.AppendLine(Limitation.AsValue().AsText());
    end;

    local procedure TryReadText(Parent: JsonObject; PropertyName: Text; var Value: Text): Boolean
    var
        Token: JsonToken;
    begin
        if not Parent.Get(PropertyName, Token) or not Token.IsValue() then
            exit(false);
        if Token.AsValue().IsNull() then
            exit(false);
        Value := Token.AsValue().AsText();
        exit(true);
    end;

    var
        AnswerLbl: Label 'Answer';
        AppGuidanceSourceLbl: Label 'App guidance: %1', Comment = '%1 = App name and publisher, or app ID';
        AppNamePublisherLbl: Label '%1 (%2)', Comment = '%1 = App name, %2 = Publisher';
        EmptyHistoryLbl: Label 'This report has no saved conversation.';
        ErrorLbl: Label 'Error';
        EventIdLbl: Label '  Event ID: %1', Comment = '%1 = Session Trail event ID';
        GuidePackageIdLbl: Label '  Guide package ID: %1', Comment = '%1 = App package ID';
        HelpPageLbl: Label '  Help page: %1', Comment = '%1 = Help page URL';
        InvalidReportLbl: Label 'The saved conversation could not be displayed. Download the report JSON to inspect it.';
        LimitationsLbl: Label 'Report limitations';
        QuestionLbl: Label 'Question';
        SessionTrailSourceLbl: Label 'Session Trail: %1 at %2', Comment = '%1 = Event type, %2 = Local capture time';
        SourcesUsedLbl: Label 'Sources used';
        UnreadableMessagesLbl: Label 'Some saved messages could not be displayed. Download the report JSON to inspect them.';
        UnreadableSourcesLbl: Label 'Some source references could not be displayed. Download the report JSON to inspect them.';
        UserActionLbl: Label 'User action';
}
