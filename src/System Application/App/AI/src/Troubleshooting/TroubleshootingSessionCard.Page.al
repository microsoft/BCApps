// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.AI.Troubleshooting;

using System.AI.Workspace;

page 7786 "Troubleshooting Session Card"
{
    ApplicationArea = All;
    Caption = 'Troubleshooting Session';
    PageType = Card;
    SourceTable = "Troubleshooting Session Entry";
    InherentEntitlements = X;
    InherentPermissions = X;
    Editable = false;
    InsertAllowed = false;
    ModifyAllowed = false;
    DeleteAllowed = false;
    LinksAllowed = false;
    Extensible = false;
    RefreshOnActivate = true;
    AboutTitle = 'About this troubleshooting session';
    AboutText = 'Review the saved report for this conversation. The platform limits access to reports based on their owner and the companies they cover.';

    layout
    {
        area(Content)
        {
            group(General)
            {
                Caption = 'General';
                field(TroubleshootingId; Rec."Troubleshooting Id")
                {
                    Caption = 'Troubleshooting ID';
                    ToolTip = 'Specifies the identifier of the continuing troubleshooting conversation.';
                }
                field(Status; Rec.Status)
                {
                    Caption = 'Status';
                    ToolTip = 'Specifies the saved troubleshooting state. Concluded means an iteration returned an answer, not that the business problem was resolved.';
                }
                field(FirstSavedAt; Rec.SystemCreatedAt)
                {
                    Caption = 'First Saved At';
                    ToolTip = 'Specifies when the first report for this conversation was saved, not when the conversation started.';
                }
                field(LastSavedAt; Rec.SystemModifiedAt)
                {
                    Caption = 'Last Saved At';
                    ToolTip = 'Specifies when the saved report was last updated.';
                }
                field(Revision; Rec.Revision)
                {
                    Caption = 'Revision';
                    ToolTip = 'Specifies the source revision of the saved report. Revisions increase as follow-up answers are saved and can contain gaps.';
                }
                field(OwnerName; OwnerName)
                {
                    Caption = 'Owner';
                    ToolTip = 'Specifies the name of the user who owns the troubleshooting conversation, if available.';
                    Importance = Additional;
                }
            }
            group(ReportDetails)
            {
                Caption = 'Report Details';
                field(Details; DetailsText)
                {
                    Caption = 'Conversation';
                    ToolTip = 'Specifies the saved questions, answers, and sources in order, followed by any report limitations.';
                    MultiLine = true;
                }
            }
        }
    }

    actions
    {
        area(Processing)
        {
            action(DownloadReportJson)
            {
                Caption = 'Download Report JSON';
                Image = Export;
                ToolTip = 'Downloads the original saved report as a JSON file for diagnostics.';
                Enabled = HasReportDetails;

                trigger OnAction()
                var
                    DetailsStream: InStream;
                    FileName: Text;
                begin
                    Rec.CalcFields(Details);
                    if not Rec.Details.HasValue() then
                        Error(NoReportErr);

                    Rec.Details.CreateInStream(DetailsStream);
                    FileName := ReportFileNameLbl;
                    DownloadFromStream(DetailsStream, '', '', '', FileName);
                end;
            }
        }
    }

    trigger OnAfterGetCurrRecord()
    var
        DetailsContent: BigText;
        DetailsStream: InStream;
        ReportJson: Text;
    begin
        Clear(DetailsText);
        Clear(OwnerName);
        HasReportDetails := false;
        if IsNullGuid(Rec."Troubleshooting Id") then
            exit;

        OwnerName := SessionLookup.GetOwnerName(Rec."Owner User Security Id");
        Rec.CalcFields(Details);
        HasReportDetails := Rec.Details.HasValue();
        if not HasReportDetails then
            exit;

        Rec.Details.CreateInStream(DetailsStream, TextEncoding::UTF8);
        DetailsContent.Read(DetailsStream);
        DetailsContent.GetSubText(ReportJson, 1);
        DetailsText := FormatConversation(ReportJson);
    end;

    internal procedure FormatConversation(ReportJson: Text): Text
    var
        Report: JsonObject;
        History: JsonToken;
        Entry: JsonToken;
        Message: JsonObject;
        Conversation: TextBuilder;
        Role: Text;
        MessageText: Text;
    begin
        if not Report.ReadFrom(ReportJson) then
            exit(InvalidReportLbl);
        if not Report.Get('history', History) or not History.IsArray() then
            exit(InvalidReportLbl);

        foreach Entry in History.AsArray() do begin
            if not Entry.IsObject() then
                exit(InvalidReportLbl);
            Message := Entry.AsObject();
            if not TryReadText(Message, 'role', Role) or not TryReadText(Message, 'text', MessageText) then
                exit(InvalidReportLbl);

            if Conversation.Length() <> 0 then
                Conversation.AppendLine();
            case Role of
                'user':
                    begin
                        Conversation.AppendLine(QuestionLbl);
                        Conversation.AppendLine(MessageText);
                    end;
                'assistant':
                    begin
                        Conversation.AppendLine(AnswerLbl);
                        AppendAnswer(MessageText, Conversation);
                    end;
                else
                    exit(InvalidReportLbl);
            end;
        end;

        if Conversation.Length() = 0 then
            exit(EmptyHistoryLbl);

        AppendLimitations(Report, Conversation);
        exit(Conversation.ToText());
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
        SessionId: Text;
        AppId: Text;
        Detail: Text;
    begin
        if not SourceReference.IsObject() then
            exit(false);
        Entry := SourceReference.AsObject();
        case Tool of
            'support_QuerySessionTrail':
                begin
                    if not TryReadText(Entry, 'eventType', EventType) or not TryReadText(Entry, 'capturedAtUtc', CaptureTime) or
                       not TryReadText(Entry, 'sessionId', SessionId)
                    then
                        exit(false);
                    SourceLines.AppendLine(StrSubstNo(SessionTrailSourceLbl, EventType, CaptureTime, SessionId));
                    if TryReadText(Entry, 'eventId', Detail) and (Detail <> '') then
                        SourceLines.AppendLine(StrSubstNo(EventIdLbl, Detail));
                end;
            'support_GetAppTroubleshootingGuide':
                begin
                    if not TryReadText(Entry, 'appId', AppId) then
                        exit(false);
                    SourceLines.AppendLine(StrSubstNo(AppGuidanceSourceLbl, AppId));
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
        SessionLookup: Codeunit "Troubleshooting Session Lookup";
        DetailsText: Text;
        HasReportDetails: Boolean;
        OwnerName: Text;
        AnswerLbl: Label 'Answer';
        AppGuidanceSourceLbl: Label 'App guidance: %1', Comment = '%1 = App ID';
        EmptyHistoryLbl: Label 'This report has no saved conversation.';
        EventIdLbl: Label '  Event ID: %1', Comment = '%1 = Session Trail event ID';
        GuidePackageIdLbl: Label '  Guide package ID: %1', Comment = '%1 = App package ID';
        HelpPageLbl: Label '  Help page: %1', Comment = '%1 = Help page URL';
        InvalidReportLbl: Label 'The saved conversation could not be displayed. Download the report JSON to inspect it.';
        LimitationsLbl: Label 'Report limitations';
        NoReportErr: Label 'No saved report is available to download.';
        QuestionLbl: Label 'Question';
        ReportFileNameLbl: Label 'Troubleshooting-report.json', Locked = true;
        SessionTrailSourceLbl: Label 'Session Trail: %1 at %2 (session %3)', Comment = '%1 = Event type, %2 = UTC capture time, %3 = Session ID';
        SourcesUsedLbl: Label 'Sources used';
        UnreadableSourcesLbl: Label 'Some source references could not be displayed. Download the report JSON to inspect them.';
}
