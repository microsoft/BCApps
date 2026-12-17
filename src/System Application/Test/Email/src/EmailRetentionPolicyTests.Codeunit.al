// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.Test.Email;

using System.DataAdministration;
using System.Email;
using System.TestLibraries.DataAdministration;
using System.TestLibraries.Email;
using System.TestLibraries.Security.AccessControl;
using System.TestLibraries.Utilities;
codeunit 134706 "Email Retention Policy Tests"
{
    Subtype = Test;
    TestPermissions = Restrictive;
    Permissions = tabledata "Sent Email" = rimd,
                  tabledata "Email Outbox" = rimd,
                  tabledata "Email Inbox" = rimd;

    var
        LibraryAssert: Codeunit "Library Assert";
        PermissionsMock: Codeunit "Permissions Mock";
        IsInitialized: Boolean;


    [HandlerFunctions('ConfirmApplyRetentionPolicy')]
    [Test]
    procedure SentEmailRetentionPolicyWithoutFiltersTest()
    var
        SentEmail: Record "Sent Email";
        RetentionPolicySetup: Record "Retention Policy Setup";
        ApplyRetentionPolicy: Codeunit "Apply Retention Policy";
    begin
        // Init
        Initialize();

        // Setup
        CreateSentEmailRecord(CreateDateTime(CalcDate('<-1Y>', Today), Time()));
        CreateRetentionPolicySetup(RetentionPolicySetup, Database::"Sent Email", SentEmail.FieldNo("Date Time Sent"), CreateOrFindRetentionPeriod(enum::"Retention Period Enum"::"1 Month"));
        LibraryAssert.TableIsNotEmpty(Database::"Sent Email");

        // Exercise
        PermissionsMock.Set('Email - Edit');
        ApplyRetentionPolicy.ApplyRetentionPolicy(RetentionPolicySetup, true);
        PermissionsMock.ClearAssignments();

        // Verify
        LibraryAssert.TableIsEmpty(Database::"Sent Email");
    end;

    [HandlerFunctions('ConfirmApplyRetentionPolicy')]
    [Test]
    procedure SentEmailRetentionPolicyWithFiltersTest()
    var
        SentEmail: Record "Sent Email";
        RetentionPolicySetup: Record "Retention Policy Setup";
        ApplyRetentionPolicy: Codeunit "Apply Retention Policy";
    begin
        // Init
        Initialize();

        // Setup
        CreateSentEmailRecord(CreateDateTime(CalcDate('<-1Y>', Today), Time()));
        CreateRetentionPolicySetupWithLine(RetentionPolicySetup, Database::"Sent Email", SentEmail.FieldNo("Date Time Sent"), CreateOrFindRetentionPeriod(enum::"Retention Period Enum"::"1 Month"));
        LibraryAssert.TableIsNotEmpty(Database::"Sent Email");

        // Exercise
        PermissionsMock.Set('Email - Edit');
        ApplyRetentionPolicy.ApplyRetentionPolicy(RetentionPolicySetup, true);
        PermissionsMock.ClearAssignments();

        // Verify
        LibraryAssert.TableIsEmpty(Database::"Sent Email");
    end;

    [HandlerFunctions('ConfirmApplyRetentionPolicy')]
    [Test]
    procedure EmailInboxRetentionPolicyWithoutFiltersTest()
    var
        EmailInbox: Record "Email Inbox";
        RetentionPolicySetup: Record "Retention Policy Setup";
        ApplyRetentionPolicy: Codeunit "Apply Retention Policy";
        EmailMessage: Codeunit "Email Message";
        MessageId: Guid;
    begin
        // Init
        Initialize();

        // Setup
        CreateEmailInboxRecord(CreateDateTime(CalcDate('<-1Y>', Today), Time()), MessageId);
        CreateRetentionPolicySetup(RetentionPolicySetup, Database::"Email Inbox", EmailInbox.FieldNo("Received DateTime"), CreateOrFindRetentionPeriod(enum::"Retention Period Enum"::"1 Month"));
        LibraryAssert.IsFalse(EmailInbox.IsEmpty(), 'Email Inbox must contain a record before applying the retention policy.');

        // Exercise
        PermissionsMock.Set('Email - Edit');
        ApplyRetentionPolicy.ApplyRetentionPolicy(RetentionPolicySetup, true);

        // Verify
        LibraryAssert.IsTrue(EmailInbox.IsEmpty(), 'Email Inbox must be empty after applying the retention policy.');
        LibraryAssert.IsFalse(EmailMessage.Get(MessageId), 'The Email Message linked to the expired Email Inbox entry must be deleted.');
        PermissionsMock.ClearAssignments();
    end;

    [HandlerFunctions('ConfirmApplyRetentionPolicy')]
    [Test]
    procedure EmailInboxRetentionPolicyWithFiltersTest()
    var
        EmailInbox: Record "Email Inbox";
        RetentionPolicySetup: Record "Retention Policy Setup";
        ApplyRetentionPolicy: Codeunit "Apply Retention Policy";
        EmailMessage: Codeunit "Email Message";
        MessageId: Guid;
    begin
        // Init
        Initialize();

        // Setup
        CreateEmailInboxRecord(CreateDateTime(CalcDate('<-1Y>', Today), Time()), MessageId);
        CreateRetentionPolicySetupWithLine(RetentionPolicySetup, Database::"Email Inbox", EmailInbox.FieldNo("Received DateTime"), CreateOrFindRetentionPeriod(enum::"Retention Period Enum"::"1 Month"));
        LibraryAssert.IsFalse(EmailInbox.IsEmpty(), 'Email Inbox must contain a record before applying the retention policy.');

        // Exercise
        PermissionsMock.Set('Email - Edit');
        ApplyRetentionPolicy.ApplyRetentionPolicy(RetentionPolicySetup, true);

        // Verify
        LibraryAssert.IsTrue(EmailInbox.IsEmpty(), 'Email Inbox must be empty after applying the retention policy.');
        LibraryAssert.IsFalse(EmailMessage.Get(MessageId), 'The Email Message linked to the expired Email Inbox entry must be deleted.');
        PermissionsMock.ClearAssignments();
    end;

    local procedure CreateEmailInboxRecord(ReceivedDateTime: DateTime; var MessageId: Guid)
    var
        TempEmailAccount: Record "Email Account" temporary;
        EmailInbox: Record "Email Inbox";
        EmailMessage: Codeunit "Email Message";
        ConnectorMock: Codeunit "Connector Mock";
    begin
        PermissionsMock.Set('Email Edit');
        ConnectorMock.Initialize();
        ConnectorMock.AddAccount(TempEmailAccount);
        EmailMessage.Create('recipient@contoso.com', 'Expired inbox email', 'Body');
        MessageId := EmailMessage.GetId();
        ConnectorMock.CreateEmailInbox(TempEmailAccount."Account Id", TempEmailAccount.Connector, EmailInbox);
        PermissionsMock.ClearAssignments();

        EmailInbox."Message Id" := MessageId;
        EmailInbox."Received DateTime" := ReceivedDateTime;
        EmailInbox.Modify();
    end;

    local procedure CreateSentEmailRecord(DatetimeSent: DateTime)
    var
        SentEmail: Record "Sent Email";
    begin
        SentEmail."Date Time Sent" := DatetimeSent;
        SentEmail.Insert();
    end;

    local procedure CreateOrFindRetentionPeriod(RetentionPeriodEnum: Enum "Retention Period Enum"): Code[20]
    var
        RetentionPolicySetup: Codeunit "Retention Policy Setup";
    begin
        exit(RetentionPolicySetup.FindOrCreateRetentionPeriod(RetentionPeriodEnum))
    end;

    local procedure CreateRetentionPolicySetup(var RetentionPolicySetup: Record "Retention Policy Setup"; TableId: Integer; DateFieldNo: Integer; RetentionPeriod: Code[20])
    begin
        RetentionPolicySetup.SetRange("Table Id", TableId);
        RetentionPolicySetup.DeleteAll(true);

        RetentionPolicySetup.Validate("Table Id", TableId);
        RetentionPolicySetup.Validate("Date Field No.", DateFieldNo);
        RetentionPolicySetup.Validate("Retention Period", RetentionPeriod);
        RetentionPolicySetup.Validate("Apply to all records", true);
        RetentionPolicySetup.Validate(Manual, true);
        RetentionPolicySetup.Validate(Enabled, true);
        RetentionPolicySetup.Insert(true);
    end;

    local procedure CreateRetentionPolicySetupWithLine(var RetentionPolicySetup: Record "Retention Policy Setup"; TableId: Integer; DateFieldNo: Integer; RetentionPeriod: Code[20])
    var
        RetentionPolicySetupLine: Record "Retention Policy Setup Line";
    begin
        RetentionPolicySetup.SetRange("Table Id", TableId);
        RetentionPolicySetup.DeleteAll(true);

        RetentionPolicySetup.Validate("Table Id", TableId);
        RetentionPolicySetup.Validate("Date Field No.", DateFieldNo);
        RetentionPolicySetup.Validate("Retention Period", RetentionPeriod);
        RetentionPolicySetup.Validate("Apply to all records", false);
        RetentionPolicySetup.Validate(Manual, true);
        RetentionPolicySetup.Insert(true);

        RetentionPolicySetupLine.Validate("Table Id", TableId);
        RetentionPolicySetupLine.Validate("Line No.", RetentionPolicySetupLine."Line No." + 10000);
        RetentionPolicySetupLine.Validate("Date Field No.", DateFieldNo);
        RetentionPolicySetupLine.Validate("Retention Period", RetentionPeriod);
        RetentionPolicySetupLine.Validate(Enabled, true);
        RetentionPolicySetupLine.Insert(true);

        RetentionPolicySetup.Validate(Enabled, true);
        RetentionPolicySetup.Modify(true);
    end;


    [ConfirmHandler]
    procedure ConfirmApplyRetentionPolicy(Question: Text[1024]; var Reply: Boolean)
    begin
        LibraryAssert.ExpectedMessage('Do you want to delete expired data, as defined in the selected retention policy?', Question);
        Reply := true;
    end;

    local procedure Initialize()
    var
        SentEmail: Record "Sent Email";
        EmailInbox: Record "Email Inbox";
        RetentionPolicyTestLibrary: Codeunit "Retention Policy Test Library";
    begin
        SentEmail.DeleteAll();
        EmailInbox.DeleteAll();
        RetentionPolicyTestLibrary.RaiseOnRefreshAllowedTables();

        if IsInitialized then
            exit;

        Commit();
    end;
}