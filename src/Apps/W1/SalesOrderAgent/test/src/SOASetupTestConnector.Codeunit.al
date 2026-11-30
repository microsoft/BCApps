// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.SalesOrderAgent.Tests;

using System.Email;

codeunit 149981 "SOA Setup Test Connector" implements "Email Connector v4"
{
    SingleInstance = true;

    var
        AccountA: Guid;
        AccountB: Guid;
        Initialized: Boolean;
        RetrievalCount: Integer;

    procedure Initialize()
    begin
        AccountA := CreateGuid();
        AccountB := CreateGuid();
        RetrievalCount := 0;
        Initialized := true;
    end;

    procedure ResetFixture()
    begin
        Clear(AccountA);
        Clear(AccountB);
        Initialized := false;
        RetrievalCount := 0;
    end;

    procedure GetAccountId(UseAccountB: Boolean): Guid
    begin
        if not Initialized then
            Error('The SOA setup connector fixture has not been initialized.');
        if UseAccountB then
            exit(AccountB);
        exit(AccountA);
    end;

    procedure GetAddress(UseAccountB: Boolean): Text[250]
    begin
        if UseAccountB then
            exit('soa660019-b@example.invalid');
        exit('soa660019-a@example.invalid');
    end;

    procedure GetFolderId(UseAccountB: Boolean; FolderName: Text): Text
    begin
        case FolderName of
            'Inbox':
                if UseAccountB then
                    exit('b-inbox')
                else
                    exit('a-inbox');
            'SalesRequests':
                if UseAccountB then
                    exit('b-salesrequests')
                else
                    exit('a-salesrequests');
            else
                Error('Unexpected SOA setup fixture folder: %1.', FolderName);
        end;
    end;

    procedure GetRetrievalCount(): Integer
    begin
        exit(RetrievalCount);
    end;

    procedure GetAccounts(var Accounts: Record "Email Account")
    begin
        if not Initialized then
            exit;
        AddAccount(Accounts, false);
        AddAccount(Accounts, true);
    end;

    local procedure AddAccount(var Accounts: Record "Email Account"; UseAccountB: Boolean)
    begin
        Accounts.Init();
        Accounts."Account Id" := GetAccountId(UseAccountB);
        Accounts.Connector := Enum::"Email Connector"::"SOA Setup Test Connector";
        Accounts."Email Address" := GetAddress(UseAccountB);
        if UseAccountB then
            Accounts.Name := 'SOA660019 account B'
        else
            Accounts.Name := 'SOA660019 account A';
        Accounts.Insert();
    end;

    procedure GetEmailFolders(AccountId: Guid; var EmailFolders: Record "Email Folders" temporary)
    var
        UseAccountB: Boolean;
    begin
        CheckAccount(AccountId);
        UseAccountB := AccountId = AccountB;
        AddFolder(EmailFolders, UseAccountB, 1, 'Inbox');
        AddFolder(EmailFolders, UseAccountB, 2, 'SalesRequests');
    end;

    local procedure AddFolder(var EmailFolders: Record "Email Folders" temporary; UseAccountB: Boolean; Ordering: Integer; FolderName: Text)
    begin
        EmailFolders.Init();
        EmailFolders.Ordering := Ordering;
        EmailFolders."Folder Name" := FolderName;
        EmailFolders.Id := GetFolderId(UseAccountB, FolderName);
        EmailFolders.Insert();
    end;

    procedure RetrieveEmails(AccountId: Guid; var EmailInbox: Record "Email Inbox"; var Filters: Record "Email Retrieval Filters" temporary)
    begin
        CheckAccount(AccountId);
        RetrievalCount += 1;
        // Connection probes see an empty inbox. No persistent inbox rows are inserted or deleted.
    end;

    procedure Send(EmailMessage: Codeunit "Email Message"; AccountId: Guid)
    begin
        CheckAccount(AccountId);
        Error('Unexpected Send in the SOA setup persistence fixture.');
    end;

    procedure Reply(var EmailMessage: Codeunit "Email Message"; AccountId: Guid)
    begin
        CheckAccount(AccountId);
        Error('Unexpected Reply in the SOA setup persistence fixture.');
    end;

    procedure MarkAsRead(AccountId: Guid; ExternalId: Text)
    begin
        CheckAccount(AccountId);
        Error('Unexpected MarkAsRead in the SOA setup persistence fixture.');
    end;

    procedure ShowAccountInformation(AccountId: Guid)
    begin
        CheckAccount(AccountId);
        Error('Unexpected account information dialog in the SOA setup fixture.');
    end;

    procedure RegisterAccount(var EmailAccount: Record "Email Account"): Boolean
    begin
        Error('The SOA setup fixture supplies accounts without account registration.');
    end;

    procedure DeleteAccount(AccountId: Guid): Boolean
    begin
        CheckAccount(AccountId);
        Error('The SOA setup fixture does not delete email accounts.');
    end;

    procedure GetLogoAsBase64(): Text
    begin
        exit('');
    end;

    procedure GetDescription(): Text[250]
    begin
        exit('Deterministic, session-local SOA setup integration test accounts.');
    end;

    local procedure CheckAccount(AccountId: Guid)
    begin
        if not Initialized or IsNullGuid(AccountId) or
           ((AccountId <> AccountA) and (AccountId <> AccountB))
        then
            Error('Unknown SOA setup fixture account: %1.', AccountId);
    end;
}
