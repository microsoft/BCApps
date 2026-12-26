// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Sales.History;

using Microsoft.Foundation.Attachment;

/// <summary>
/// Read-only list of the attachments of the posted sales invoices in a list view.
/// </summary>
page 1183 "Posted Sales Inv. Attachments"
{
    Caption = 'Posted Sales Invoice Attachments';
    DeleteAllowed = false;
    Editable = false;
    InsertAllowed = false;
    ModifyAllowed = false;
    PageType = List;
    SourceTable = "Document Attachment";
    SourceTableTemporary = true;

    layout
    {
        area(content)
        {
            repeater(Group)
            {
                field("No."; Rec."No.")
                {
                    ApplicationArea = Basic, Suite;
                    Caption = 'Invoice No.';
                    ToolTip = 'Specifies the number of the posted sales invoice that the file is attached to.';
                }
                field("File Name"; Rec."File Name")
                {
                    ApplicationArea = Basic, Suite;
                    Caption = 'File Name';

                    trigger OnDrillDown()
                    begin
                        OpenAttachment();
                    end;
                }
                field("File Extension"; Rec."File Extension")
                {
                    ApplicationArea = Basic, Suite;
                }
                field("Attached Date"; Rec."Attached Date")
                {
                    ApplicationArea = Basic, Suite;
                }
                field(User; Rec.User)
                {
                    ApplicationArea = Basic, Suite;
                    Caption = 'Attached By';
                }
            }
        }
    }

    actions
    {
        area(Processing)
        {
            action(OpenInFileViewer)
            {
                ApplicationArea = Basic, Suite;
                Caption = 'View';
                Enabled = ViewEnabled;
                Image = View;
                Scope = Repeater;
                ToolTip = 'View the file. You will be able to download the file from the viewer control. Works only on limited number of file types.';

                trigger OnAction()
                begin
                    ViewAttachment();
                end;
            }
            action(DownloadInRepeater)
            {
                ApplicationArea = Basic, Suite;
                Caption = 'Download';
                Enabled = DownloadEnabled;
                Image = Download;
                Scope = Repeater;
                ToolTip = 'Download the file to your device. Depending on the file, you will need an app to view or edit the file.';

                trigger OnAction()
                begin
                    DownloadAttachment();
                end;
            }
        }
        area(Promoted)
        {
            actionref(OpenInFileViewer_Promoted; OpenInFileViewer)
            {
            }
            actionref(DownloadInRepeater_Promoted; DownloadInRepeater)
            {
            }
        }
    }

    trigger OnOpenPage()
    begin
        PostedSalesInvAttachMgt.CollectAttachments(Rec);
        if Rec.FindFirst() then;
    end;

    trigger OnAfterGetCurrRecord()
    var
        DocumentAttachment: Record "Document Attachment";
    begin
        DownloadEnabled := false;
        ViewEnabled := false;
        if PostedSalesInvAttachMgt.FindAttachment(Rec, DocumentAttachment) then begin
            DownloadEnabled := DocumentAttachment.HasContent();
            ViewEnabled := DownloadEnabled and DocumentAttachment.SupportedByFileViewer();
        end;
    end;

    var
        PostedSalesInvAttachMgt: Codeunit "Posted Sales Inv. Attach. Mgt.";
        DownloadEnabled: Boolean;
        ViewEnabled: Boolean;

    internal procedure SetSourceView(var SalesInvoiceHeader: Record "Sales Invoice Header")
    begin
        PostedSalesInvAttachMgt.SetSourceView(SalesInvoiceHeader);
    end;

    local procedure OpenAttachment()
    var
        DocumentAttachment: Record "Document Attachment";
    begin
        PostedSalesInvAttachMgt.GetAttachmentWithContent(Rec, DocumentAttachment);
        if DocumentAttachment.SupportedByFileViewer() then
            DocumentAttachment.ViewFile()
        else
            DocumentAttachment.Export(true);
    end;

    local procedure ViewAttachment()
    var
        DocumentAttachment: Record "Document Attachment";
    begin
        PostedSalesInvAttachMgt.GetAttachmentWithContent(Rec, DocumentAttachment);
        DocumentAttachment.ViewFile();
    end;

    local procedure DownloadAttachment()
    var
        DocumentAttachment: Record "Document Attachment";
    begin
        PostedSalesInvAttachMgt.GetAttachmentWithContent(Rec, DocumentAttachment);
        DocumentAttachment.Export(true);
    end;
}
