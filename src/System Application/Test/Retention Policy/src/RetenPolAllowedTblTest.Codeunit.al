namespace System.Test.DataAdministration;

using System.DataAdministration;
using System.Environment;
using System.TestLibraries.DataAdministration;
using System.TestLibraries.Security.AccessControl;
using System.TestLibraries.Utilities;

// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------









// These tests rely on codeunit 138704 "Reten. Pol. Test Installer"
// if/when we get the function NavApp.GetCalllerModuleInfo(var Info: ModuleInfo) we can refactor and remove the installer dependency

codeunit 138703 "Reten. Pol. Allowed Tbl. Test"
{
    Subtype = Test;

    var
        Assert: Codeunit "Library Assert";
        PermissionsMock: Codeunit "Permissions Mock";
        RetentionPolicyTestLibrary: Codeunit "Retention Policy Test Library";
        TableIdinFilterNotListLbl: Label 'Table %1 appears in the filter but not in the list', Locked = true;
        DatefieldIsWrongLbl: Label 'The datefield number is wrong for table %1', Locked = true;
        MandatoryMinRetentionDaysLbl: Label 'The mandatory minimum number of retention days is wrong for table %1', Locked = true;
        CalcExpirationDateErr: Label 'Wrong expiration date.', Locked = true;
        MaxDateDateFormulaTxt: Label '<+CY+%1Y>', Locked = true;

    [Test]
    procedure TestAddTableIdToAllowedTables()
    var
        RetenPolAllowedTables: Codeunit "Reten. Pol. Allowed Tables";
    begin
        PermissionsMock.Set('Retention Pol. Admin');
        // setup
        // execute
        // verify
        Assert.IsTrue(RetenPolAllowedTables.IsAllowedTable(Database::"Retention Policy Test Data"), 'Retention Policy Test Data should be allowed');
        Assert.IsFalse(RetenPolAllowedTables.IsAllowedTable(Database::"Retention Policy Test Data Two"), 'Retention Policy Test Data Two should not be allowed');
        Assert.IsTrue(RetenPolAllowedTables.IsAllowedTable(Database::"Retention Policy Test Data 3"), 'Retention Policy Test Data 3 should be allowed');
        Assert.IsFalse(RetenPolAllowedTables.IsAllowedTable(17), 'Table 17 should not be allowed');
    end;

    [Test]
    procedure TestAddSessionEventWhenUpgradeTagExists()
    var
        RetentionPolicySetup: Record "Retention Policy Setup";
        ExistingRetentionPolicySetup: Record "Retention Policy Setup";
        RetentionPolicyTestData: Record "Retention Policy Test Data";
        SessionEvent: Record "Session Event";
        RetentionPolicySetupCodeunit: Codeunit "Retention Policy Setup";
        RetenPolAllowedTables: Codeunit "Reten. Pol. Allowed Tables";
        RetentionPeriodCode: Code[20];
    begin
        PermissionsMock.Set('Retention Pol. Admin');

        // [GIVEN] An existing retention policy
        RetentionPolicySetup.Validate("Table Id", Database::"Retention Policy Test Data");
        RetentionPolicySetup.Validate("Date Field No.", RetentionPolicyTestData.FieldNo("Datetime Field"));
        RetentionPeriodCode := RetentionPolicySetupCodeunit.FindOrCreateRetentionPeriod(Enum::"Retention Period Enum"::"1 Week");
        RetentionPolicySetup.Validate("Retention Period", RetentionPeriodCode);
        RetentionPolicySetup.Validate(Manual, true);
        RetentionPolicySetup.Validate(Enabled, true);
        RetentionPolicySetup.Insert(true);
        ExistingRetentionPolicySetup := RetentionPolicySetup;

        // [GIVEN] Session Event is absent from the allowed tables and the existing upgrade tag is set
        RetentionPolicyTestLibrary.AddAllowedTableWhenUpgradeTagExists(Database::"Session Event");

        // [THEN] Session Event is registered with the correct date field
        Assert.IsTrue(RetenPolAllowedTables.IsAllowedTable(Database::"Session Event"), 'Session Event should be allowed');
        Assert.AreEqual(SessionEvent.FieldNo("Event Datetime"), RetenPolAllowedTables.GetDefaultDateFieldNo(Database::"Session Event"), 'Session Event should use Event Datetime');

        // [THEN] No retention policy is created for Session Event
        Assert.IsFalse(RetentionPolicySetup.Get(Database::"Session Event"), 'A retention policy should not be created for Session Event');

        // [THEN] The existing retention policy is unchanged
        RetentionPolicySetup.Get(Database::"Retention Policy Test Data");
        Assert.AreEqual(ExistingRetentionPolicySetup."Table Id", RetentionPolicySetup."Table Id", 'The existing policy table should not change');
        Assert.AreEqual(ExistingRetentionPolicySetup."Date Field No.", RetentionPolicySetup."Date Field No.", 'The existing policy date field should not change');
        Assert.AreEqual(ExistingRetentionPolicySetup."Retention Period", RetentionPolicySetup."Retention Period", 'The existing policy retention period should not change');
        Assert.AreEqual(ExistingRetentionPolicySetup."Apply to all records", RetentionPolicySetup."Apply to all records", 'The existing policy record scope should not change');
        Assert.AreEqual(ExistingRetentionPolicySetup.Enabled, RetentionPolicySetup.Enabled, 'The existing policy enabled state should not change');
        Assert.AreEqual(ExistingRetentionPolicySetup.Manual, RetentionPolicySetup.Manual, 'The existing policy manual state should not change');
    end;

    [Test]
    procedure TestRemoveFromAllowedTables()
    var
        RetenPolAllowedTables: Codeunit "Reten. Pol. Allowed Tables";
    begin
        PermissionsMock.Set('Retention Pol. Admin');
        // setup
        Assert.IsTrue(RetenPolAllowedTables.IsAllowedTable(Database::"Retention Policy Test Data 3"), 'should be allowed');

        // execute
        RetenPolAllowedTables.RemoveAllowedTable(Database::"Retention Policy Test Data 3");

        // verify
        Assert.IsFalse(RetenPolAllowedTables.IsAllowedTable(Database::"Retention Policy Test Data 3"), 'should not be allowed');

        // roll back the change
        asserterror error('')
    end;

    [Test]
    procedure TestGetAllowedTablesAsList()
    var
        RetenPolAllowedTables: Codeunit "Reten. Pol. Allowed Tables";
        AllowedTables: List of [Integer];
    begin
        PermissionsMock.Set('Retention Pol. Admin');
        // setup

        // execute
        RetenPolAllowedTables.GetAllowedTables(AllowedTables);

        // verify
        Assert.IsTrue(AllowedTables.Contains(Database::"Retention Policy Test Data"), 'Table Retention Policy Test Data should be allowed');
        Assert.IsTrue(AllowedTables.Contains(Database::"Retention Policy Test Data 3"), 'Table Retention Policy Test Data 3 should be allowed');
        Assert.IsTrue(AllowedTables.Contains(RetentionPolicyTestLibrary.RetentionPolicyLogEntryTableId()), 'Table Retention Policy Log Entry should be allowed');
        Assert.IsTrue(AllowedTables.Contains(Database::"Session Event"), 'Table Session Event should be allowed');
        Assert.IsFalse(AllowedTables.Contains(Database::"Retention Policy Test Data Two"), 'Table Retention Policy Test Data Two should not be allowed');
        Assert.IsFalse(AllowedTables.Contains(17), 'Table G/L Entry should not be allowed');
    end;

    [Test]
    procedure TestOnRefreshAllowedTables()
    var
        RetenPolAllowedTables: Codeunit "Reten. Pol. Allowed Tables";
        OldAllowedTables: List of [Integer];
        NewAllowedTables: List of [Integer];
        TableIndex: Integer;
    begin
        PermissionsMock.Set('Retention Pol. Admin');
        // [GIVEN] ALL tables have been removed
        RetenPolAllowedTables.GetAllowedTables(OldAllowedTables);
        for TableIndex := 1 to OldAllowedTables.Count() do
            RetenPolAllowedTables.RemoveAllowedTable(OldAllowedTables.Get(TableIndex));

        // [WHEN] Tables are refreshed
        RetentionPolicyTestLibrary.RaiseOnRefreshAllowedTables();

        // [THEN] The same tables exist
        RetenPolAllowedTables.GetAllowedTables(NewAllowedTables);
        Assert.AreEqual(OldAllowedTables.Count(), NewAllowedTables.Count(), 'Old and new allowed table count are not identical.');
        for TableIndex := 1 to OldAllowedTables.Count() do
            Assert.AreEqual(OldAllowedTables.Get(TableIndex), NewAllowedTables.Get(TableIndex), 'Not all allowed tables were refreshed.');

        // [THEN] It's possible to refresh the table again, even though entries already exist
        RetentionPolicyTestLibrary.RaiseOnRefreshAllowedTables();
    end;

    [Test]
    procedure TestGetAllowedTablesAsFilterString()
    var
        RetenPolAllowedTables: Codeunit "Reten. Pol. Allowed Tables";
        AllowedTables: List of [Integer];
        AllowedTablesFilter: Text;
        AllowedTablesCommaSep: Text;
        TableId: Integer;
        i: Integer;
    begin
        PermissionsMock.Set('Retention Pol. Admin');
        // setup
        RetenPolAllowedTables.GetAllowedTables(AllowedTables);

        // execute
        AllowedTablesFilter := RetenPolAllowedTables.GetAllowedTables();

        // verify
        Assert.AreNotEqual(0, AllowedTables.Count(), ' The list of allowed tables should not be empty');
        AllowedTablesCommaSep := ConvertStr(AllowedTablesFilter, '|', ',');
        Assert.AreEqual(StrLen(DelChr(AllowedTablesFilter, '=', '0123456789')), AllowedTables.Count() - 1, 'The filter should contain all allowed tables.');
        for i := 1 to AllowedTables.Count do begin
            Evaluate(TableId, SelectStr(i, AllowedTablesCommaSep));
            Assert.IsTrue(AllowedTables.Contains(TableId), StrSubstNo(TableIdinFilterNotListLbl, TableId));
        end;
    end;

    [Test]
    procedure TestGetDefaultDateFieldNo()
    var
        RetentionPolicyTestData: Record "Retention Policy Test Data";
        RetentionPolicyTestData3: Record "Retention Policy Test Data 3";
        SessionEvent: Record "Session Event";
        RetenPolAllowedTables: Codeunit "Reten. Pol. Allowed Tables";
    begin
        PermissionsMock.Set('Retention Pol. Admin');
        // setup

        // execute

        // verify
        Assert.AreEqual(SessionEvent.FieldNo("Event Datetime"), RetenPolAllowedTables.GetDefaultDateFieldNo(Database::"Session Event"), StrSubsTNo(DatefieldIsWrongLbl, Database::"Session Event"));
        Assert.AreEqual(RetentionPolicyTestData.FieldNo("Datetime Field"), RetenPolAllowedTables.GetDefaultDateFieldNo(Database::"Retention Policy Test Data"), StrSubsTNo(DatefieldIsWrongLbl, Database::"Retention Policy Test Data"));
        Assert.AreEqual(RetentionPolicyTestData3.FieldNo("Date Field"), RetenPolAllowedTables.GetDefaultDateFieldNo(Database::"Retention Policy Test Data 3"), StrSubsTNo(DatefieldIsWrongLbl, Database::"Retention Policy Test Data 3"));
        Assert.AreEqual(RetentionPolicyTestLibrary.RetentionPolicyLogEntrySystemCreatedAtFieldNo(), RetenPolAllowedTables.GetDefaultDateFieldNo(RetentionPolicyTestLibrary.RetentionPolicyLogEntryTableId()), StrSubsTNo(DatefieldIsWrongLbl, RetentionPolicyTestLibrary.RetentionPolicyLogEntryTableId()));
        Assert.AreEqual(0, RetenPolAllowedTables.GetDefaultDateFieldNo(17), StrSubsTNo(DatefieldIsWrongLbl, 17));
    end;

    [Test]
    procedure TestGetMandatoryMinimumRetentionDays()
    var
        RetenPolAllowedTables: Codeunit "Reten. Pol. Allowed Tables";
    begin
        PermissionsMock.Set('Retention Pol. Admin');
        // setup

        // execute

        // verify
        Assert.AreEqual(7, RetenPolAllowedTables.GetMandatoryMinimumRetentionDays(Database::"Retention Policy Test Data"), StrSubsTNo(MandatoryMinRetentionDaysLbl, Database::"Retention Policy Test Data"));
        Assert.AreEqual(0, RetenPolAllowedTables.GetMandatoryMinimumRetentionDays(Database::"Retention Policy Test Data 3"), StrSubsTNo(MandatoryMinRetentionDaysLbl, Database::"Retention Policy Test Data 3"));
        Assert.AreEqual(28, RetenPolAllowedTables.GetMandatoryMinimumRetentionDays(RetentionPolicyTestLibrary.RetentionPolicyLogEntryTableId()), StrSubsTNo(MandatoryMinRetentionDaysLbl, RetentionPolicyTestLibrary.RetentionPolicyLogEntryTableId()));
        Assert.AreEqual(0, RetenPolAllowedTables.GetMandatoryMinimumRetentionDays(Database::"Session Event"), StrSubsTNo(MandatoryMinRetentionDaysLbl, Database::"Session Event"));
        Assert.AreEqual(0, RetenPolAllowedTables.GetMandatoryMinimumRetentionDays(17), StrSubsTNo(MandatoryMinRetentionDaysLbl, 17));
    end;

    [Test]
    procedure TestCalcMinimumExpirationDate()
    var
        RetenPolAllowedTables: Codeunit "Reten. Pol. Allowed Tables";
        ExpirationDate: Date;
    begin
        PermissionsMock.Set('Retention Pol. Admin');
        // setup

        // execute
        ExpirationDate := RetenPolAllowedTables.CalcMinimumExpirationDate(Database::"Retention Policy Test Data"); // 7 days

        // verify
        Assert.AreEqual(CalcDate('<-7D>', Today()), ExpirationDate, CalcExpirationDateErr);
    end;

    [Test]
    procedure TestCalcMinimumExpirationDateMaxDate()
    var
        RetenPolAllowedTables: Codeunit "Reten. Pol. Allowed Tables";
        MaxExpirationDateFormula: DateFormula;
        ExpirationDate: Date;
    begin
        PermissionsMock.Set('Retention Pol. Admin');
        // setup
        Evaluate(MaxExpirationDateFormula, StrSubstNo(MaxDateDateFormulaTxt, 9999 - Date2DMY(Today(), 3)));

        // execute
        ExpirationDate := RetenPolAllowedTables.CalcMinimumExpirationDate(Database::"Retention Policy Test Data 3"); // 0 days

        // verify
        Assert.AreEqual(CalcDate(MaxExpirationDateFormula, Today()), ExpirationDate, CalcExpirationDateErr);
    end;

    [Test]
    procedure TestIsTruncateAllowedDefaultFalse()
    var
        RetenPolAllowedTables: Codeunit "Reten. Pol. Allowed Tables";
    begin
        PermissionsMock.Set('Retention Pol. Admin');
        // setup

        // execute

        // verify
        Assert.IsFalse(RetenPolAllowedTables.IsTruncateAllowed(Database::"Retention Policy Test Data"), 'Truncate should not be allowed by default');
    end;

    [Test]
    procedure TestSetTruncateAllowedToggle()
    var
        RetenPolAllowedTables: Codeunit "Reten. Pol. Allowed Tables";
    begin
        PermissionsMock.Set('Retention Pol. Admin');
        // setup
        Assert.IsFalse(RetenPolAllowedTables.IsTruncateAllowed(Database::"Retention Policy Test Data"), 'Truncate should not be allowed by default');

        // execute - set to true (call through test library which owns the table)
        RetentionPolicyTestLibrary.SetTruncateAllowed(Database::"Retention Policy Test Data", true);

        // verify
        Assert.IsTrue(RetenPolAllowedTables.IsTruncateAllowed(Database::"Retention Policy Test Data"), 'Truncate should be allowed after setting to true');

        // execute - set back to false
        RetentionPolicyTestLibrary.SetTruncateAllowed(Database::"Retention Policy Test Data", false);

        // verify
        Assert.IsFalse(RetenPolAllowedTables.IsTruncateAllowed(Database::"Retention Policy Test Data"), 'Truncate should not be allowed after setting to false');

        // roll back the change
        asserterror error('')
    end;

    [Test]
    procedure TestIsTruncateAllowedForNonAllowedTable()
    var
        RetenPolAllowedTables: Codeunit "Reten. Pol. Allowed Tables";
    begin
        PermissionsMock.Set('Retention Pol. Admin');
        // setup

        // execute

        // verify
        Assert.IsFalse(RetenPolAllowedTables.IsTruncateAllowed(17), 'Truncate should not be allowed for a table not in the allowed list');
    end;
}