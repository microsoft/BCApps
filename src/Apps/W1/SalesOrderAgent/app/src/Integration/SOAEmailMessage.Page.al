// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

#pragma warning disable AS0007
namespace Microsoft.Agent.SalesOrderAgent;

using Microsoft.CRM.Contact;
using Microsoft.Sales.Customer;
using System.Agents;

page 4404 "SOA Email Message"
{
    PageType = Card;
    ApplicationArea = All;
    SourceTable = "Agent Task Message";
    InsertAllowed = false;
    ModifyAllowed = true;
    DeleteAllowed = false;
    Caption = 'Sales Order Email Message';
    DataCaptionExpression = '';
    Extensible = false;
    InherentEntitlements = X;
    InherentPermissions = X;
    RefreshOnActivate = true;

    layout
    {
        area(Content)
        {
            group("Email Details")
            {
                Caption = 'Email Details';

                grid("Email Details Grid")
                {
                    group(EmailDetailsGroup)
                    {
                        ShowCaption = false;
                        group(ReceivedGroup)
                        {
                            ShowCaption = false;
                            Visible = ReceivedDateTimeVisible;
                            field(ReceivedAt; SOAEmail."Received DateTime")
                            {
                                Caption = 'Received at';
                                ToolTip = 'Specifies the date and time when the message was received.';
                                Editable = false;
                            }
                        }
                        group(FromGroup)
                        {
                            ShowCaption = false;
                            Visible = FromGroupVisible;
                            field(MessageFrom; GlobalFromAddress)
                            {
                                Caption = 'From';
                                ToolTip = 'Specifies the sender of the message.';
                                Editable = false;
                            }
                        }
                        group(ToGroup)
                        {
                            ShowCaption = false;
                            Visible = ToGroupVisible;

                            field(MessageTo; GlobalSendToAddress)
                            {
                                Caption = 'To';
                                ToolTip = 'Specifies the recipient of the message.';
                                Editable = false;
                            }
                        }
                        group(UnknownContact)
                        {
                            ShowCaption = false;
                            Visible = ((not ContactVisible) and (not CustomerVisible));
                            field(SelectOrCreateContact; SelectContactOrCreateLbl)
                            {
                                Caption = 'Contact';
                                ToolTip = 'Specifies the contact name.';
                                Editable = false;
                                Style = Attention;

                                trigger OnDrillDown()
                                begin
                                    InvokeContactLinkFlow();
                                end;
                            }
                        }
                        group(ContactInformation)
                        {
                            Visible = ContactVisible;
                            ShowCaption = false;
                            field(ContactName; GlobalContact.Name)
                            {
                                Caption = 'Contact';
                                ToolTip = 'Specifies the contact name. Use the assist-edit button to select another contact.';
                                Editable = false;

                                trigger OnAssistEdit()
                                begin
                                    ManageContactMapping();
                                end;

                                trigger OnDrillDown()
                                begin
                                    Page.Run(Page::"Contact Card", GlobalContact);
                                end;
                            }
                        }
                        group(CustomerInformation)
                        {
                            ShowCaption = false;
                            Visible = CustomerVisible;
                            field(CustomerName; GlobalCustomer.Name)
                            {
                                Caption = 'Customer';
                                Editable = false;
                                ToolTip = 'Specifies the customer name.';

                                trigger OnDrillDown()
                                begin
                                    Page.Run(Page::"Customer Card", GlobalCustomer);
                                end;
                            }
                            group(BlockedInformation)
                            {
                                ShowCaption = false;
                                Visible = BlockedStatusVisible;
                                field(Blocked; GlobalCustomer.Blocked)
                                {
                                    Caption = 'Blocked';
                                    Editable = false;
                                    Style = Attention;
                                }
                            }
                        }
                        group(CcGroup)
                        {
                            ShowCaption = false;

                            field(MessageCc; GlobalCcRecipients)
                            {
                                Caption = 'Cc';
                                ToolTip = 'Specifies the email CC recipients.';
                                Editable = false;
                                Importance = Additional;
                            }
                        }
                        group(AttachmentsGroup)
                        {
                            Caption = 'Attachments';
                            Editable = false;
                            Visible = AttachmentsVisible;
                            ShowCaption = false;

                            field(AttachmentCountField; ShowAttachmentTxt)
                            {
                                ApplicationArea = All;
                                Caption = 'Attachments';
                                ToolTip = 'Specifies the number of attachments.';
                                Editable = false;
                                trigger OnDrillDown()
                                var
                                    SOAEmailAttachments: Page "SOA Email Attachments";
                                begin
                                    SOAEmailAttachments.LoadRecords(Rec);
                                    SOAEmailAttachments.RunModal();
                                    CurrPage.Update(false);
                                end;
                            }
                        }
                        group(RightGroup)
                        {
                            ShowCaption = false;

                            field(CreatedAt; Rec.SystemCreatedAt)
                            {
                                Importance = Additional;
                                Caption = 'Created at';
                                ToolTip = 'Specifies the date and time when the message was created.';
                            }
                            field(SentAt; SOAEmail."Sent DateTime")
                            {
                                Importance = Additional;
                                Caption = 'Sent at';
                                ToolTip = 'Specifies the date and time when the message was sent.';
                                Editable = false;
                                Visible = SentDateTimeVisible;
                            }
                            group(StatusGroup)
                            {
                                ShowCaption = false;
                                Visible = (Rec.Status <> Rec.Status::" ") and (Rec.Status <> Rec.Status::Draft);

                                field(Status; Rec.Status)
                                {
                                    Caption = 'Status';
                                    Editable = false;
                                    StyleExpr = StatusStyleTxt;
                                }
                            }

                            group(StatusReasonGroup)
                            {
                                ShowCaption = false;
                                Visible = StatusReasonVisible;

                                field(StatusReason; Rec."Status Reason")
                                {
                                    Caption = 'Status reason';
                                    ToolTip = 'Specifies why the message has its current status.';
                                    Editable = false;
                                    MultiLine = true;
                                    Style = Unfavorable;
                                }
                            }
                        }
                    }
                }
            }

            group(Message)
            {
                Caption = 'Message';
                Editable = IsMessageEditable;
                field(MessageText; GlobalMessageText)
                {
                    ShowCaption = false;
                    Caption = 'Message';
                    ToolTip = 'Specifies the message text.';
                    MultiLine = true;
                    ExtendedDatatype = RichContent;
                    Editable = IsMessageEditable;

                    trigger OnValidate()
                    var
                        AgentMessage: Codeunit "Agent Message";
                    begin
                        AgentMessage.UpdateText(Rec."Task ID", Rec.ID, GlobalMessageText);
                        CurrPage.Update(false);
                    end;
                }
            }
            part(Attachments; "SOA Email Attachments")
            {
                ApplicationArea = All;
                Caption = 'Attachments';
                SubPageLink = "Task ID" = field("Task ID");
                Editable = false;
            }
            group(PreviousMessages)
            {
                Caption = 'Previous Messages';
                Visible = PreviousMessagesVisible;
                Editable = false;

                field(PreviousMessageText; GlobalPreviousMessageText)
                {
                    ShowCaption = false;
                    Caption = 'Message';
                    ToolTip = 'Specifies the message text.';
                    MultiLine = true;
                    ExtendedDatatype = RichContent;
                    Editable = false;

                    trigger OnValidate()
                    var
                        AgentMessage: Codeunit "Agent Message";
                    begin
                        AgentMessage.UpdateText(Rec."Task ID", Rec.ID, GlobalMessageText);
                        CurrPage.Update(false);
                    end;
                }
            }
        }
    }

    actions
    {
        area(Processing)
        {
            action(RetrySending)
            {
                ApplicationArea = All;
                Caption = 'Retry sending';
                Image = Refresh;
                ToolTip = 'Set the failed reply back to reviewed so it is sent again during the next agent run.';
                Visible = RetrySendingVisible;

                trigger OnAction()
                var
                    SOAReplyRetryMgt: Codeunit "SOA Reply Retry Mgt.";
                begin
                    if not Confirm(RetrySendingQst) then
                        exit;

                    SOAReplyRetryMgt.RetrySending(Rec."Task ID", Rec.ID);
                    Rec.Get(Rec."Task ID", Rec.ID);
                    Message(RetrySendingScheduledMsg);
                    UpdateControls();
                    CurrPage.Update(false);
                end;
            }
        }
        area(Promoted)
        {
            group(Category_Process)
            {
                Caption = 'Process';

                actionref(RetrySending_Promoted; RetrySending)
                {
                }
            }
        }
    }

    trigger OnAfterGetRecord()
    begin
        UpdateControls();
    end;

    trigger OnAfterGetCurrRecord()
    begin
        UpdateControls();
    end;

    local procedure UpdateControls()
    var
        EmailAddress: Text;
    begin
        UpdatePageCaption();
        UpdateEmailFields(EmailAddress);
        UpdateContactInformation(EmailAddress);
        RetrySendingVisible := (Rec.Type = Rec.Type::Output) and (Rec.Status = Rec.Status::Failed);
        StatusReasonVisible := (Rec.Status = Rec.Status::Failed) and (Rec."Status Reason" <> '');
        if Rec.Status = Rec.Status::Failed then
            StatusStyleTxt := UnfavorableStyleTxt
        else
            Clear(StatusStyleTxt);
        CurrPage.Attachments.Page.LoadRecords(Rec);
    end;

    local procedure UpdateEmailFields(var EmailAddress: Text)
    var
        AgentMessage: Codeunit "Agent Message";
        SOATaskMessage: Codeunit "SOA Task Message";
        SOAEmailSetup: Codeunit "SOA Email Setup";
        AttachmentCount: Integer;
    begin
        GlobalMessageText := AgentMessage.GetText(Rec);
        GlobalPreviousMessageText := SOATaskMessage.GetPreviousText(Rec);
        GlobalCcRecipients := SOATaskMessage.GetMessageCcRecipients(Rec);
        PreviousMessagesVisible := GlobalPreviousMessageText <> '';
        IsMessageEditable := AgentMessage.IsEditable(Rec);
        AttachmentCount := SOAEmailSetup.GetNumberOfAttachments(Rec);
        ShowAttachmentTxt := StrSubstNo(ShowAttachmentLbl, AttachmentCount);
        AttachmentsVisible := AttachmentCount > 0;

        if not GetSOAEmail(Rec) then
            Clear(SOAEmail);
        ReceivedDateTimeVisible := SOAEmail."Received DateTime" <> 0DT;
        SentDateTimeVisible := SOAEmail."Sent DateTime" <> 0DT;

        if Rec.Type = Rec.Type::Input then begin
            ToGroupVisible := false;
            GlobalFromAddress := GetContactEmail();
            FromGroupVisible := GlobalFromAddress <> '';
            EmailAddress := Rec.From;
            exit;
        end;

        if Rec.Type = Rec.Type::Output then begin
            FromGroupVisible := false;
            SOATaskMessage.GetSentMessageToAddress(Rec, GlobalSendToAddress);
            ToGroupVisible := (Rec.Type = Rec.Type::Output) and (GlobalSendToAddress <> '');
            EmailAddress := GlobalSendToAddress;
        end;
    end;

    local procedure UpdatePageCaption()
    begin
        if Rec.Type = Rec.Type::Output then
            CurrPage.Caption(OutgoingMessageTxt);

        if Rec.Type = Rec.Type::Input then
            CurrPage.Caption(IncomingMessageTxt);
    end;

    local procedure UpdateContactInformation(EmailAddress: Text)
    var
        SOAFiltersImpl: Codeunit "SOA Filters Impl.";
        ContactCount: Integer;
        HasAmbiguousContacts: Boolean;
    begin
        ContactVisible := false;
        ContactOverrideActive := false;
        CustomerVisible := false;
        Clear(GlobalContact);
        Clear(GlobalCustomer);

        ContactVisible := FindContact(GlobalContact, EmailAddress, ContactCount);
        if ContactVisible then begin
            CustomerVisible := GlobalContact.FindCustomer(GlobalCustomer);
            BlockedStatusVisible := GlobalCustomer.Blocked <> GlobalCustomer.Blocked::" ";
        end;

        if CustomerVisible and (not ContactOverrideActive) and (ContactCount = 1) then
            if GlobalContact.Name = GlobalCustomer.Name then
                ContactVisible := false;

        if (not ContactVisible) and (not CustomerVisible) then
            SOAFiltersImpl.ShowMissingContactNotification(EmailAddress, SOAEmail."Sender Name", Rec."Task ID", GetInputTaskMessageID())
        else
            SOAFiltersImpl.RecallMissingContactNotification();

        HasAmbiguousContacts := (Rec.Type = Rec.Type::Input) and (ContactCount >= 2);
        if HasAmbiguousContacts and CustomerVisible then
            HasAmbiguousContacts := not SOAFiltersImpl.ContactsResolveToCustomer(EmailAddress, GlobalCustomer."No.");

        if HasAmbiguousContacts then
            SOAFiltersImpl.ShowDuplicateContactNotification(EmailAddress, ContactCount, Rec."Task ID", GetInputTaskMessageID())
        else
            SOAFiltersImpl.RecallDuplicateContactNotification();
    end;

    local procedure FindContact(var Contact: Record Contact; EmailAddress: Text; var ContactCount: Integer): Boolean
    var
        SOATaskContactOverride: Record "SOA Task Contact Override";
        SOAFiltersImpl: Codeunit "SOA Filters Impl.";
    begin
        if SOATaskContactOverride.Get(Rec."Task ID", GetInputTaskMessageID()) and SOAFiltersImpl.IsContactOverrideTrusted(SOATaskContactOverride) then
            if SOATaskContactOverride."Contact No." <> '' then
                if Contact.Get(SOATaskContactOverride."Contact No.") then begin
                    ContactOverrideActive := true;
                    ContactCount := 1;
                    exit(true);
                end;

        exit(SOAFiltersImpl.FindContactByEmail(Contact, EmailAddress, ContactCount));
    end;

    local procedure GetSOAEmail(var AgentTaskMessage: Record "Agent Task Message"): Boolean
    begin
        SOAEmail.SetRange("Task ID", AgentTaskMessage."Task ID");
        SOAEmail.SetRange("Task Message ID", AgentTaskMessage.ID);
        exit(SOAEmail.FindFirst());
    end;

    local procedure InvokeContactLinkFlow()
    var
        SOAFiltersImpl: Codeunit "SOA Filters Impl.";
    begin
        Commit();
        SOAFiltersImpl.InvokeContactLinkFlow(GetContactEmail(), SOAEmail."Sender Name", Rec."Task ID", GetInputTaskMessageID());
        CurrPage.Update(false);
    end;

    local procedure ManageContactMapping()
    var
        SOAFiltersImpl: Codeunit "SOA Filters Impl.";
        Choice: Integer;
        MappingChanged: Boolean;
    begin
        Commit();
        if ContactOverrideActive then begin
            Choice := StrMenu(ContactMappingActionsQst, 0, ContactMappingActionsInstructionQst);
            case Choice of
                1:
                    MappingChanged := SOAFiltersImpl.SelectContactAndSetOverride(Rec."Task ID", GetInputTaskMessageID());
                2:
                    MappingChanged := SOAFiltersImpl.ClearContactOverride(Rec."Task ID", GetInputTaskMessageID());
            end;
        end else
            MappingChanged := SOAFiltersImpl.SelectContactAndSetOverride(Rec."Task ID", GetInputTaskMessageID());

        if MappingChanged then
            CurrPage.Update(false);
    end;

    local procedure GetInputTaskMessageID(): Guid
    begin
        if Rec.Type = Rec.Type::Output then
            exit(Rec."Input Message ID");

        exit(Rec.ID);
    end;

    local procedure GetContactEmail(): Text
    var
        ContactEmail: Text;
    begin
        if Rec.Type = Rec.Type::Input then begin
            ContactEmail := SOAEmail."Sender Address";
            if ContactEmail = '' then
                ContactEmail := Rec.From;
        end;

        if Rec.Type = Rec.Type::Output then
            ContactEmail := GlobalSendToAddress;

        exit(ContactEmail);
    end;

    var
        GlobalContact: Record Contact;
        GlobalCustomer: Record Customer;
        SOAEmail: Record "SOA Email";
        ContactOverrideActive: Boolean;
        ContactVisible: Boolean;
        CustomerVisible: Boolean;
        FromGroupVisible: Boolean;
        ToGroupVisible: Boolean;
        GlobalFromAddress: Text;
        GlobalSendToAddress: Text;
        GlobalCcRecipients: Text;
        GlobalMessageText: Text;
        GlobalPreviousMessageText: Text;
        PreviousMessagesVisible: Boolean;
        IsMessageEditable: Boolean;
        ReceivedDateTimeVisible: Boolean;
        SentDateTimeVisible: Boolean;
        ShowAttachmentTxt: Text;
        AttachmentsVisible: Boolean;
        BlockedStatusVisible: Boolean;
        RetrySendingVisible: Boolean;
        StatusReasonVisible: Boolean;
        StatusStyleTxt: Text;
        OutgoingMessageTxt: Label 'Outgoing email';
        IncomingMessageTxt: Label 'Incoming email';
        ContactMappingActionsQst: Label 'Select another contact,Use automatically matched contact', Comment = 'Comma-separated StrMenu options - do not add spaces around commas';
        ContactMappingActionsInstructionQst: Label 'Choose how to update the contact for this message:';
        SelectContactOrCreateLbl: Label 'Select an existing contact, or create a new one';
        ShowAttachmentLbl: Label 'Show attachments (%1)', Comment = '%1 = Attachment count';
        UnfavorableStyleTxt: Label 'Unfavorable', Locked = true;
        RetrySendingQst: Label 'Do you want to retry sending this reply?';
        RetrySendingScheduledMsg: Label 'The reply will be retried during the next agent run.';
}
