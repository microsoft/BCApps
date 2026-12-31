// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

using System.Email;

page 3319 "PA Outlook Setup"
{
    Caption = 'Outlook Settings';
    PageType = Card;
    SourceTable = "PA Outlook Setup";
    ApplicationArea = All;
    UsageCategory = None;
    Extensible = false;
    InsertAllowed = false;
    DeleteAllowed = false;
    InherentEntitlements = X;
    InherentPermissions = X;

    layout
    {
        area(Content)
        {
            group(Mailbox)
            {
                Caption = 'Mailbox';
                InstructionalText = 'Use a dedicated mailbox or folder. The agent processes PDF attachments only.';
                field(EmailAccount; Address)
                {
                    Caption = 'Email account';
                    ToolTip = 'Specifies which Microsoft 365 account to monitor.';
                    Editable = false;
                    Enabled = CanMove;

                    trigger OnAssistEdit()
                    var
                        Account: Record "Email Account" temporary;
                        Accounts: Page "Email Accounts";
                    begin
                        Accounts.EnableLookupMode();
                        Accounts.FilterConnectorV4Accounts(true);
                        if Accounts.RunModal() <> Action::LookupOK then
                            exit;
                        Accounts.GetAccount(Account);
                        Account.TestField(Connector, "Email Connector"::"Microsoft 365");
                        if Rec."Email Account Id" = Account."Account Id" then
                            exit;
                        Rec."Email Account Id" := Account."Account Id";
                        Rec."Email Connector" := Account.Connector;
                        Clear(Rec."Folder Name");
                        Clear(Rec."Folder Id");
                        Outlook.VerifyLocation(Rec);
                        Rec."Monitoring Consent" := false;
                        CurrPage.Update(true);
                    end;
                }
                field(Folder; Rec."Folder Name")
                {
                    Caption = 'Folder';
                    Editable = false;
                    Enabled = CanMove;
                    ToolTip = 'Specifies the monitored folder. Leave it blank for Inbox.';

                    trigger OnAssistEdit()
                    var
                        Selected: Record "Email Folders" temporary;
                        Folders: Page "Email Account Folders";
                    begin
                        Rec.TestField("Email Account Id");
                        Folders.LookupMode(true);
                        Folders.SetEmailAccount(Rec."Email Account Id", Rec."Email Connector");
                        if Folders.RunModal() <> Action::LookupOK then
                            exit;
                        Folders.GetRecord(Selected);
                        Rec."Folder Name" := Selected."Folder Name";
                        Rec."Folder Id" := Selected.Id;
                        Outlook.VerifyLocation(Rec);
                        CurrPage.Update(true);
                    end;
                }
                field("Monitoring Consent"; Rec."Monitoring Consent")
                {
                    Editable = CanChangeConsent;
                    ToolTip = 'Specifies whether you consent to monitoring this mailbox.';
                }
                field("Mark Email as Read"; Rec."Mark Email as Read") { ToolTip = 'Specifies whether to mark email as read after tagging succeeds.'; }
                field("Folder Kind"; Rec."Folder Kind") { ToolTip = 'Specifies whether the folder has been verified as Inbox or another folder.'; }
            }
        }
    }

    trigger OnOpenPage()
    var
        Source: Record "PA Source Setup";
    begin
        Source.CheckPageAccess();
        Source.CheckAdministrator();
        Rec.SetRecFilter();
    end;

    trigger OnAfterGetCurrRecord()
    var
        Source: Record "PA Source Setup";
        Accounts: Record "Email Account" temporary;
        EmailAccount: Codeunit "Email Account";
    begin
        Source.Get(Rec."Source Id");
        CanChangeConsent := not Source.Enabled;
        CanMove := CanChangeConsent and (Source."Start Date" = 0DT) and IsNullGuid(Source."Run ID");
        Clear(Address);
        if IsNullGuid(Rec."Email Account Id") then
            exit;
        EmailAccount.GetAllAccounts(false, Accounts);
        Accounts.SetRange("Account Id", Rec."Email Account Id");
        Accounts.SetRange(Connector, Rec."Email Connector");
        if Accounts.FindFirst() then
            Address := Accounts."Email Address";
    end;

    var
        Outlook: Codeunit "PA Outlook Source";
        Address: Text;
        CanMove: Boolean;
        CanChangeConsent: Boolean;
}
