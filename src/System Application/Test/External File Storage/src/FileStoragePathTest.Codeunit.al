// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.Test.ExternalFileStorage;

using System.ExternalFileStorage;
using System.TestLibraries.ExternalFileStorage;
using System.TestLibraries.Utilities;

codeunit 134754 "File Storage Path Test"
{
    Subtype = Test;
    TestPermissions = Disabled;

    var
        Assert: Codeunit "Library Assert";

    [Test]
    [HandlerFunctions('SelectTestFolder')]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure DirectoryLookupListsOnlyWhenOpened()
    var
        TempFileAccount: Record "File Account" temporary;
        FileStorageTestLib: Codeunit "Ext. File Storage Test Lib.";
        TestFileStorageConnector: Codeunit "Test File Storage Connector";
        StorageBrowser: Page "Storage Browser";
        InitialListCount: Integer;
    begin
        TempFileAccount."Account Id" := CreateGuid();
        TempFileAccount.Connector := Enum::"Ext. File Storage Connector"::"Test File Storage Connector";
        InitialListCount := TestFileStorageConnector.GetDirectoryListCallCount();

        FileStorageTestLib.ConfigureDirectoryLookup(StorageBrowser, TempFileAccount, 'Attachments');
        Assert.AreEqual(InitialListCount, TestFileStorageConnector.GetDirectoryListCallCount(), 'The connector must not run before RunModal.');

        Assert.IsTrue(StorageBrowser.RunModal() = Action::LookupOK, 'The folder should be selectable.');
        Assert.AreEqual(InitialListCount + 1, TestFileStorageConnector.GetDirectoryListCallCount(), 'The browser should load the starting folder once.');
    end;

    [ModalPageHandler]
    procedure SelectTestFolder(var StorageBrowser: TestPage "Storage Browser")
    begin
        StorageBrowser.CurrentPathField.AssertEquals('Attachments');
        Assert.IsTrue(StorageBrowser.GoToKey(Enum::"Ext. File Storage File Type"::Directory, 'Test Folder'), 'The starting folder should contain the test directory.');
        StorageBrowser.OK().Invoke();
    end;

}
