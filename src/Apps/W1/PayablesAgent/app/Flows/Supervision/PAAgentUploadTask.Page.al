// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

using System.Agents;

page 3312 "PA Agent Upload Task"
{
    Caption = 'Upload Task';
    PageType = Card;
    ApplicationArea = All;
    SourceTable = "Agent Task Message";
    DataCaptionExpression = TaskCaption;
    Extensible = false;
    InherentEntitlements = X;
    InherentPermissions = X;

    layout
    {
        area(Content)
        {
            group(Upload)
            {
                Caption = 'Header';
                Visible = ShowOriginal;
                field(SourceName; SourceName)
                {
                    Caption = 'Source name';
                    ToolTip = 'Specifies the name of the source when the document was received.';
                    Editable = false;
                }
                field(FileName; FileName)
                {
                    ApplicationArea = All;
                    Editable = false;
                    Caption = 'File name';
                    ToolTip = 'Specifies the name of the PDF file.';
                }
            }
        }
    }
    actions
    {
        area(Processing)
        {
            action(ViewFile)
            {
                ApplicationArea = All;
                Caption = 'View pdf';
                ToolTip = 'View the saved PDF.';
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
    begin
        FileName := '';
        SourceName := '';
        TaskCaption := UploadedInvoiceTxt;
        ViewPDFVisible := false;
        if not ShowOriginal then
            exit;
        if not WorkItem.LoadByAgentTaskId(Rec."Task ID") then
            exit;
        if WorkItem.GetSourceType() <> "PA Source Type"::Upload then
            TaskCaption := InvoiceDocumentTxt;
        SourceName := WorkItem.GetSourceName();
        FileName := WorkItem.GetFileName();
        ViewPDFVisible := WorkItem.HasPdf();
    end;

    var
        WorkItem: Codeunit "PA Work Item";
        Presentation: Codeunit "PA Work Item Presentation";
        FileName: Text;
        SourceName: Text;
        TaskCaption: Text;
        ShowOriginal: Boolean;
        ViewPDFVisible: Boolean;
        InvoiceDocumentTxt: Label 'Invoice document';
        UploadedInvoiceTxt: Label 'Uploaded invoice';
}
