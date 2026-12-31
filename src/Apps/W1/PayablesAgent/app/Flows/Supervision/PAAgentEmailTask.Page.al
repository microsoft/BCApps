// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

using System.Agents;

page 3305 "PA Agent Email Task"
{
    Caption = 'Email Task';
    PageType = Card;
    ApplicationArea = All;
    SourceTable = "Agent Task Message";
    DataCaptionExpression = GetCaption();
    Extensible = false;
    InherentEntitlements = X;
    InherentPermissions = X;

    layout
    {
        area(Content)
        {
            group(Email)
            {
                Caption = 'Header';
                Visible = ShowOriginal;
                field(EmailFrom; EmailFrom)
                {
                    ApplicationArea = All;
                    Editable = false;
                    Caption = 'From';
                    ToolTip = 'Specifies the sender of the email.';
                }
                field(EmailSubject; EmailSubject)
                {
                    ApplicationArea = All;
                    Editable = false;
                    Caption = 'Subject';
                    ToolTip = 'Specifies the subject of the email.';
                }

            }
            group(EmailContentGroup)
            {
                Caption = 'Body';
                Visible = ShowOriginal;
                field(EmailContent; EmailContent)
                {
                    ShowCaption = false;
                    ApplicationArea = All;
                    Editable = false;
                    MultiLine = true;
                    ExtendedDatatype = RichContent;
                }
            }
        }
    }
    actions
    {
        area(Processing)
        {
            action(ViewMailMessage)
            {
                ApplicationArea = All;
                Caption = 'View e-mail message';
                Visible = ShowOriginal;
                ToolTip = 'View the source e-mail message.';
                Image = Email;

                trigger OnAction()
                var
                    WebLink: Text;
                begin
                    WebLink := Presentation.GetEmailWebLink(WorkItem);
                    if WebLink <> '' then
                        HyperLink(WebLink);
                end;
            }
            action(ViewFile)
            {
                ApplicationArea = All;
                Caption = 'View pdf';
                ToolTip = 'View the received pdf.';
                Image = ViewDetails;
                Visible = ViewPDFVisible;

                trigger OnAction()
                begin
                    Presentation.ViewSourcePdf(WorkItem);
                end;
            }
        }
        area(Promoted)
        {
            actionref(ViewMailMessage_Promoted; ViewMailMessage)
            {
            }
            actionref(ViewFile_Promoted; ViewFile)
            { }
        }
    }
    trigger OnOpenPage()
    var
        AgentAccess: Codeunit "PA Agent Access";
        Version: Codeunit "PA V1V2 Flag";
    begin
        ShowOriginal := not (Version.IsV2Active() and AgentAccess.IsAgentView());
    end;

    trigger OnAfterGetCurrRecord()
    var
        SenderName: Text;
    begin
        Clear(EmailFrom);
        Clear(EmailSubject);
        Clear(EmailContent);
        ViewPDFVisible := false;
        if not ShowOriginal then
            exit;
        if not WorkItem.LoadByAgentTaskId(Rec."Task ID") then
            exit;
        EmailFrom := WorkItem.GetEmailFrom();
        SenderName := WorkItem.GetSenderName();
        if SenderName <> '' then
            EmailFrom := StrSubstNo(EmailFromTxt, SenderName, EmailFrom);
        EmailSubject := WorkItem.GetEmailSubject();
        EmailContent := WorkItem.GetSourceEmailBody();
        ViewPDFVisible := WorkItem.HasPdf();
    end;

    var
        WorkItem: Codeunit "PA Work Item";
        Presentation: Codeunit "PA Work Item Presentation";
        EmailSubject: Text;
        EmailFrom: Text;
        EmailContent: Text;
        ShowOriginal: Boolean;
        ViewPDFVisible: Boolean;
        PDFReceivedFromEmailTxt: label 'Email received with PDF attachment';
        NoPDFReceivedFromEmailTxt: label 'Email received without PDF attachment';
        EmailFromTxt: Label '%1 <%2>', Comment = '%1 = sender name, %2 = sender address';

    local procedure GetCaption(): Text[250]
    var
        CaptionWorkItem: Codeunit "PA Work Item";
    begin
        if not CaptionWorkItem.LoadByAgentTaskId(Rec."Task ID") then
            exit(NoPDFReceivedFromEmailTxt);
        if CaptionWorkItem.HasPdf() then
            exit(PDFReceivedFromEmailTxt);
        exit(NoPDFReceivedFromEmailTxt);
    end;
}
