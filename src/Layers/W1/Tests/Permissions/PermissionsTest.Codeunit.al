codeunit 139400 "Permissions Test"
{
    Subtype = Test;
    TestPermissions = Disabled;

    trigger OnRun()
    begin
        // [FEATURE] [Permissions]
    end;

    var
        LibraryUtility: Codeunit "Library - Utility";
        LibraryPermissions: Codeunit "Library - Permissions";
        AzureADPlanTestLibrary: Codeunit "Azure AD Plan Test Library";
        LibraryTextFileValidation: Codeunit "Library - Text File Validation";
        LibraryPlainTextFile: Codeunit "Library - Plain Text File";
        AzureADGraphTestLibrary: Codeunit "Azure AD Graph Test Library";
        SecurityGroupsTestLibrary: Codeunit "Security Groups Test Library";
        MockGraphQueryTestLibrary: Codeunit "MockGraphQuery Test Library";
        LibraryVariableStorage: Codeunit "Library - Variable Storage";
        Assert: Codeunit Assert;
        BaseAppID: Codeunit "BaseApp ID";
        D365ReadTok: Label 'D365 READ', Locked = true;
        PermissionSetNonExistentTxt: Label 'Non-existent';
        PlanSmallBusinessTxt: Label 'Plan-SmallB-Test';
        PlanOffice365Txt: Label 'Plan-Office365-Test';
        PlanOffice365ExtraTxt: Label 'Plan-Office365Ext-Test';
        UserCassieTxt: Label 'User-Cassie-Test';
        UserDebraTxt: Label 'User-Debra-Test';
        ImportEmptyFileErr: Label 'Cannot import the specified XML document because the file is empty.';
        ResolvePermissionNotificationIdTxt: Label '3301a843-3a72-4777-83a2-a1eeb2041efa', Locked = true;
        NullGuid: Guid;

    [Test]
    [Scope('OnPrem')]
    procedure UserWithoutPlansKeepReviewedStatusForOnSaaS()
    var
        UserSecurityStatus: Record "User Security Status";
        EnvironmentInfoTestLibrary: Codeunit "Environment Info Test Library";
        Cassie: Guid;
    begin
        // [SCENARIO] When a user has no plans, the reviewed status is not changed for OnPrem
        EnvironmentInfoTestLibrary.SetTestabilitySoftwareAsAService(true);
        // [GIVEN] User Cassie
        Cassie := LibraryPermissions.CreateUserWithName(UserCassieTxt);
        // [GIVEN] Cassie is not marked for review by the security admin
        UserSecurityStatus.LoadUsers();
        UserSecurityStatus.Get(Cassie);
        UserSecurityStatus.Reviewed := true;
        UserSecurityStatus.Modify(true);

        // [WHEN] User Security Status is reloaded
        UserSecurityStatus.LoadUsers();

        // [THEN] Cassie is still marked as Reviewed = TRUE
        UserSecurityStatus.Get(Cassie);
        Assert.IsTrue(UserSecurityStatus.Reviewed, 'User Cassie should have status = reviewed');

        TearDown();
    end;

    [Test]
    [Scope('OnPrem')]
    procedure UserWithoutPlansKeepReviewedStatusForOnPrem()
    var
        UserSecurityStatus: Record "User Security Status";
        EnvironmentInfoTestLibrary: Codeunit "Environment Info Test Library";
        Cassie: Guid;
    begin
        // [SCENARIO] When a user has no plans, the reviewed status is not changed for OnPrem
        EnvironmentInfoTestLibrary.SetTestabilitySoftwareAsAService(false);
        // [GIVEN] User Cassie
        Cassie := LibraryPermissions.CreateUserWithName(UserCassieTxt);
        // [GIVEN] Cassie is not marked for review by the security admin
        UserSecurityStatus.LoadUsers();
        UserSecurityStatus.Get(Cassie);
        UserSecurityStatus.Reviewed := true;
        UserSecurityStatus.Modify(true);

        // [WHEN] User Security Status is reloaded
        UserSecurityStatus.LoadUsers();

        // [THEN] Cassie is still marked as Reviewed = TRUE
        UserSecurityStatus.Get(Cassie);
        Assert.IsTrue(UserSecurityStatus.Reviewed, 'User Cassie should have status = reviewed');

        TearDown();
    end;

    [Test]
    [Scope('OnPrem')]
    procedure LoadUsersInTableUserSecurityStatus()
    var
        UserSecurityStatus: Record "User Security Status";
        PlanID: Guid;
        Cassie: Guid;
        Debra: Guid;
    begin
        // [SCENARIO] Last plan removed from user, tags it as "to review" by the security admin

        // [GIVEN] Plan Office365
        PlanID := AzureADPlanTestLibrary.CreatePlan(PlanOffice365Txt);
        // [GIVEN] User Cassie, user Debra
        Cassie := LibraryPermissions.CreateUserWithName(UserCassieTxt);
        Debra := LibraryPermissions.CreateUserWithName(UserDebraTxt);

        // [GIVEN] Cassie and Debra are part of Office365
        LibraryPermissions.AddUserToPlan(Cassie, PlanID);
        LibraryPermissions.AddUserToPlan(Debra, PlanID);

        // [WHEN] Loading users into UserSecurityStatus
        UserSecurityStatus.LoadUsers();

        // [THEN] Users are Cassie and Debra have been added to UserSecurityStatus
        Assert.IsTrue(UserSecurityStatus.Get(Cassie), 'Cassie doesn''t exist in table UserSecurityStatus');
        Assert.IsFalse(UserSecurityStatus.Reviewed, 'Cassie should be tagged as Not Reviewed');
        Assert.IsTrue(UserSecurityStatus.Get(Debra), 'Debra doesn''t exist in table UserSecurityStatus');
        Assert.IsFalse(UserSecurityStatus.Reviewed, 'Debra should be tagged as Not Reviewed');
        TearDown();
    end;

    [Test]
    [Scope('OnPrem')]
    procedure VisibilityOfControlsOnUserCardSaaS()
    var
        EnvironmentInfoTestLibrary: Codeunit "Environment Info Test Library";
        UserCard: TestPage "User Card";
    begin
        // [GIVEN] Running in SaaS
        EnvironmentInfoTestLibrary.SetTestabilitySoftwareAsAService(true);

        // [WHEN] Opening the user card page
        UserCard.OpenView();

        // [THEN] A series of PaaS/onPrem controls are not visible/editable
        Assert.IsFalse(UserCard."License Type".Visible(), 'License Type control on the User card should not be visible');
        Assert.IsFalse(UserCard."Expiry Date".Visible(), 'Expiry Date control on the User card should not be visible');
        Assert.IsFalse(UserCard.ACSStatus.Visible(), 'ACS Access Status control on the User card should not be visible');
        Assert.IsFalse(UserCard.Password.Visible(), 'Password control on the User card should not be visible');
        Assert.IsFalse(UserCard."Change Password".Visible(), 'Change Password control on the User card should not be visible');
        Assert.IsFalse(UserCard.AcsSetup.Visible(), 'ACS Setup action on the User card should not be visible');
        Assert.IsFalse(UserCard.ChangePassword.Visible(), 'Change Password action on the User card should not be visible');
        Assert.IsFalse(UserCard."Full Name".Editable(), 'Full name control on the User card should not be editable');
        Assert.IsFalse(UserCard."Authentication Email".Editable(), 'Authentication email on User Card should not be editable');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure VisibilityOfControlsOnUsersListPaaSOnPrem()
    var
        User: Record User;
        EnvironmentInfoTestLibrary: Codeunit "Environment Info Test Library";
        UsersPage: TestPage Users;
    begin
        // [GIVEN] Running in PaaS or on-prem
        EnvironmentInfoTestLibrary.SetTestabilitySoftwareAsAService(false);

        // [WHEN] Opening the user list page
        UsersPage.OpenView();

        // [THEN] "Add myself as SUPER" is visible is there are no users already defined
        if User.Count = 0 then
            Assert.IsTrue(UsersPage.AddMeAsSuper.Visible(), 'AddMeAsSuper action on Users page should be visible');
        // [THEN] A series of PaaS/onPrem controls are visible/editable
        Assert.IsTrue(UsersPage."License Type".Visible(), 'License Type control on Users page should be visible');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure VisibilityOfControlsOnUserSecurityActivitiesPage()
    var
        EnvironmentInfoTestLibrary: Codeunit "Environment Info Test Library";
        UserSecurityActivities: TestPage "User Security Activities";
    begin
        // [SCENARIO] Visibility of controls on the User Security Activities page when running PaaS or on-prem

        // [GIVEN] Running in PaaS or on-prem
        EnvironmentInfoTestLibrary.SetTestabilitySoftwareAsAService(false);

        // [WHEN] The Users security activities page is opened
        UserSecurityActivities.OpenView();

        // [THEN] SaaS-related cues are not visible
        Assert.IsFalse(UserSecurityActivities."Users - Without Subscriptions".Visible(),
          'Users without subscription plans on User Security Activities page should not be visible');
        Assert.IsFalse(UserSecurityActivities.NumberOfPlans.Visible(),
          'Users without group memberships on User Security Activities page should not be visible');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure VisibilityOfNavigationToOfficePortalOnUserSecurityStatusPage()
    var
        EnvironmentInfoTestLibrary: Codeunit "Environment Info Test Library";
        UserSecurityStatusList: TestPage "User Security Status List";
    begin
        // [SCENARIO] Navigation to Azure AD plan assignment to users should only be visible in SaaS. Idem for plans.

        // [GIVEN] Running in PaaS or on-prem
        EnvironmentInfoTestLibrary.SetTestabilitySoftwareAsAService(false);

        // [WHEN] The Users security status list page is opened
        UserSecurityStatusList.OpenView();

        // [THEN] SaaS navigation controls are not visible
        Assert.IsFalse(UserSecurityStatusList."Manage plan assignments".Visible(),
          'Navigation to azure plan assignment should not be visible');
        Assert.IsFalse(UserSecurityStatusList."Belongs To Subscription Plan".Visible(), 'Plan related information should not be visible');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure D365BusFullAccessShouldHaveAdvancedPermissions()
    var
        HRConfidentialCommentLine: Record "HR Confidential Comment Line";
        PlanningErrorLog: Record "Planning Error Log";
        TimeSheetCommentLine: Record "Time Sheet Comment Line";
        ServiceCue: Record "Service Cue";
        ReturnsRelatedDocument: Record "Returns-Related Document";
        ServiceShipmentBuffer: Record "Service Shipment Buffer";
        CauseOfInactivity: Record "Cause of Inactivity";
        MiniformHeader: Record "Miniform Header";
        CurrentSalesperson: Record "Current Salesperson";
        WarehouseWorkerWMSCue: Record "Warehouse Worker WMS Cue";
        GroundsForTermination: Record "Grounds for Termination";
        InternalMovementHeader: Record "Internal Movement Header";
        UserDefaultStyleSheet: Record "User Default Style Sheet";
        MiscArticle: Record "Misc. Article";
        WarehouseWMSCue: Record "Warehouse WMS Cue";
        ATOSalesBuffer: Record "ATO Sales Buffer";
        JobWIPBuffer: Record "Job WIP Buffer";
        Relative: Record Relative;
        FaultAreaSymptomCode: Record "Fault Area/Symptom Code";
        StandardCostWorksheet: Record "Standard Cost Worksheet";
        CertificateOfSupply: Record "Certificate of Supply";
        ContactDuplDetailsBuffer: Record "Contact Dupl. Details Buffer";
        PlanningBuffer: Record "Planning Buffer";
        StandardCostWorksheetName: Record "Standard Cost Worksheet Name";
        StandardServiceCode: Record "Standard Service Code";
        MiniformFunction: Record "Miniform Function";
        OutstandingBankTransaction: Record "Outstanding Bank Transaction";
        WhseItemTrackingLine: Record "Whse. Item Tracking Line";
        WarehouseBasicCue: Record "Warehouse Basic Cue";
        ManufacturingCue: Record "Manufacturing Cue";
        LotBinBuffer: Record "Lot Bin Buffer";
        Confidential: Record Confidential;
        StandardServiceLine: Record "Standard Service Line";
        RegisteredInvtMovementLine: Record "Registered Invt. Movement Line";
        Union: Record Union;
        MiniformLine: Record "Miniform Line";
        StandardServiceItemGrCode: Record "Standard Service Item Gr. Code";
        RegisteredInvtMovementHdr: Record "Registered Invt. Movement Hdr.";
        TimeSheetCmtLineArchive: Record "Time Sheet Cmt. Line Archive";
        JobDifferenceBuffer: Record "Job Difference Buffer";
        JobBuffer: Record "Job Buffer";
        EmploymentContract: Record "Employment Contract";
        Qualification: Record Qualification;
        InternalMovementLine: Record "Internal Movement Line";
        EmployeeStatisticsGroup: Record "Employee Statistics Group";
        MiniformFunctionGroup: Record "Miniform Function Group";
        WhereUsedBaseCalendar: Record "Where Used Base Calendar";
        AssemblyCommentLine: Record "Assembly Comment Line";
        EnvironmentInfoTestLibrary: Codeunit "Environment Info Test Library";
        LibraryE2EPlanPermissions: Codeunit "Library - E2E Plan Permissions";
    begin
        // [SCENARIO] D365 Bus Full Access should have Advanced Permissions
        // [GIVEN] SaaS
        EnvironmentInfoTestLibrary.SetTestabilitySoftwareAsAService(true);
        LibraryE2EPlanPermissions.SetBusinessManagerPlan();

        // Verify
        Assert.IsTrue(HRConfidentialCommentLine.ReadPermission, 'HRConfidentialCommentLine does not have read permission');
        Assert.IsTrue(PlanningErrorLog.ReadPermission, 'PlanningErrorLog does not have read permission');
        Assert.IsTrue(TimeSheetCommentLine.ReadPermission, 'TimeSheetCommentLine does not have read permission');
        Assert.IsTrue(ServiceCue.ReadPermission, 'ServiceCue does not have read permission');
        Assert.IsTrue(ReturnsRelatedDocument.ReadPermission, 'ReturnsRelatedDocument does not have read permission');
        Assert.IsTrue(ServiceShipmentBuffer.ReadPermission, 'ServiceShipmentBuffer does not have read permission');
        Assert.IsTrue(CauseOfInactivity.ReadPermission, 'CauseofInactivity does not have read permission');
        Assert.IsTrue(MiniformHeader.ReadPermission, 'MiniformHeader does not have read permission');
        Assert.IsTrue(CurrentSalesperson.ReadPermission, 'CurrentSalesperson does not have read permission');
        Assert.IsTrue(WarehouseWorkerWMSCue.ReadPermission, 'WarehouseWorkerWMSCue does not have read permission');
        Assert.IsTrue(GroundsForTermination.ReadPermission, 'GroundsforTermination does not have read permission');
        Assert.IsTrue(InternalMovementHeader.ReadPermission, 'InternalMovementHeader does not have read permission');
        Assert.IsTrue(UserDefaultStyleSheet.ReadPermission, 'UserDefaultStyleSheet does not have read permission');
        Assert.IsTrue(MiscArticle.ReadPermission, 'MiscArticle does not have read permission');
        Assert.IsTrue(WarehouseWMSCue.ReadPermission, 'WarehouseWMSCue does not have read permission');
        Assert.IsTrue(ATOSalesBuffer.ReadPermission, 'ATOSalesBuffer does not have read permission');
        Assert.IsTrue(JobWIPBuffer.ReadPermission, 'JobWIPBuffer does not have read permission');
        Assert.IsTrue(Relative.ReadPermission, 'Relative does not have read permission');
        Assert.IsTrue(FaultAreaSymptomCode.ReadPermission, 'FaultAreaSymptomCode does not have read permission');
        Assert.IsTrue(StandardCostWorksheetName.ReadPermission, 'StandardCostWorksheetName does not have read permission');
        Assert.IsTrue(CertificateOfSupply.ReadPermission, 'CertificateofSupply does not have read permission');
        Assert.IsTrue(ContactDuplDetailsBuffer.ReadPermission, 'ContactDuplDetailsBuffer does not have read permission');
        Assert.IsTrue(PlanningBuffer.ReadPermission, 'PlanningBuffer does not have read permission');
        Assert.IsTrue(StandardCostWorksheet.ReadPermission, 'StandardCostWorksheet does not have read permission');
        Assert.IsTrue(StandardServiceCode.ReadPermission, 'StandardServiceCode does not have read permission');
        Assert.IsTrue(MiniformFunction.ReadPermission, 'MiniformFunction does not have read permission');
        Assert.IsTrue(OutstandingBankTransaction.ReadPermission, 'OutstandingBankTransaction does not have read permission');
        Assert.IsTrue(WhseItemTrackingLine.ReadPermission, 'WhseItemTrackingLine does not have read permission');
        Assert.IsTrue(WarehouseBasicCue.ReadPermission, 'WarehouseBasicCue does not have read permission');
        Assert.IsTrue(ManufacturingCue.ReadPermission, 'ManufacturingCue does not have read permission');
        Assert.IsTrue(LotBinBuffer.ReadPermission, 'LotBinBuffer does not have read permission');
        Assert.IsTrue(Confidential.ReadPermission, 'Confidential does not have read permission');
        Assert.IsTrue(StandardServiceLine.ReadPermission, 'StandardServiceLine does not have read permission');
        Assert.IsTrue(RegisteredInvtMovementLine.ReadPermission, 'RegisteredInvtMovementLine does not have read permission');
        Assert.IsTrue(Union.ReadPermission, 'Union does not have read permission');
        Assert.IsTrue(MiniformLine.ReadPermission, 'MiniformLine does not have read permission');
        Assert.IsTrue(StandardServiceItemGrCode.ReadPermission, 'StandardServiceItemGrCode does not have read permission');
        Assert.IsTrue(RegisteredInvtMovementHdr.ReadPermission, 'RegisteredInvtMovementHdr does not have read permission');
        Assert.IsTrue(TimeSheetCmtLineArchive.ReadPermission, 'TimeSheetCmtLineArchive does not have read permission');
        Assert.IsTrue(JobDifferenceBuffer.ReadPermission, 'JobDifferenceBuffer does not have read permission');
        Assert.IsTrue(JobBuffer.ReadPermission, 'JobBuffer does not have read permission');
        Assert.IsTrue(EmploymentContract.ReadPermission, 'EmploymentContract does not have read permission');
        Assert.IsTrue(Qualification.ReadPermission, 'Qualification does not have read permission');
        Assert.IsTrue(InternalMovementLine.ReadPermission, 'InternalMovementLine does not have read permission');
        Assert.IsTrue(EmployeeStatisticsGroup.ReadPermission, 'EmployeeStatisticsGroup does not have read permission');
        Assert.IsTrue(MiniformFunctionGroup.ReadPermission, 'MiniformFunctionGroup does not have read permission');
        Assert.IsTrue(WhereUsedBaseCalendar.ReadPermission, 'WhereUsedBaseCalendar does not have read permission');
        Assert.IsTrue(AssemblyCommentLine.ReadPermission, 'AssemblyCommentLine does not have read permission');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure FillPermissionSetBufferWhenFiltered()
    var
        TenantPermissionSet: Record "Tenant Permission Set";
        TempPermissionSetBuffer: Record "Permission Set Buffer" temporary;
        RecordCountBeforeFiltered: Integer;
    begin
        // [SCENARIO 291532] Refilling Permission Set Buffer doesn't invoke an error when filtered

        // [GIVEN] Created Permission Set
        LibraryPermissions.CreateTenantPermissionSet(TenantPermissionSet, LibraryUtility.GenerateGUID(), NullGUID);

        // [GIVEN] Filled Permission Set Buffer
        TempPermissionSetBuffer.FillRecordBuffer();
        RecordCountBeforeFiltered := TempPermissionSetBuffer.Count();

        // [GIVEN] Filtered Permission Set Buffer by "Role ID"
        TempPermissionSetBuffer.SetFilter("Role ID", TenantPermissionSet."Role ID");

        // [WHEN] Refilled Permission Set Buffer with the the filter
        TempPermissionSetBuffer.FillRecordBuffer();
        TempPermissionSetBuffer.SetRange("Role ID");

        // [THEN] The number of entries in unfiltered Permission Set Buffer remains unchanged
        Assert.RecordCount(TempPermissionSetBuffer, RecordCountBeforeFiltered);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure BasicPermissionSetHasReadOnlyPermissionForProfiles()
    var
        Permission: Record Permission;
    begin
        // [FEATURE] [UI]
        // [SCENARIO 305828] User with D365 BASIC permission set must have Read permissions to "Tenant Profile" and "All Profile"
        Assert.IsTrue(Permission.GET('D365 BASIC', Permission."Object Type"::"Table Data", DATABASE::"Tenant Profile"),
          'The D365 BASIC permission set has to have the read permissions for table Tenant Profile');
        Assert.IsTrue(Permission."Read Permission" = Permission."Read Permission"::Yes,
          'The D365 BASIC permission set has to have the read permissions for table Tenant Profile');
        Assert.IsFalse(Permission."Insert Permission" = Permission."Insert Permission"::Yes,
          'The D365 BASIC permission set should not have the insert permissions for table Tenant Profile');
        Assert.IsFalse(Permission."Delete Permission" = Permission."Delete Permission"::Yes,
          'The D365 BASIC permission set should not have the delete permissions for table Tenant Profile');
        Assert.IsFalse(Permission."Modify Permission" = Permission."Modify Permission"::Yes,
          'The D365 BASIC permission set should not have the modify permissions for table Tenant Profile');

        Assert.IsTrue(Permission.GET('D365 BASIC', Permission."Object Type"::"Table Data", DATABASE::"All Profile"),
          'The D365 BASIC permission set has to have the read permissions for table All Profile');
        Assert.IsTrue(Permission."Read Permission" = Permission."Read Permission"::Yes,
          'The D365 BASIC permission set has to have the read permissions for table All Profile');
        Assert.IsFalse(Permission."Insert Permission" = Permission."Insert Permission"::Yes,
          'The D365 BASIC permission set should not have the insert permissions for table All Profile');
        Assert.IsFalse(Permission."Modify Permission" = Permission."Modify Permission"::Yes,
          'The D365 BASIC permission set should not have the modify permissions for table All Profile');
        Assert.IsFalse(Permission."Delete Permission" = Permission."Delete Permission"::Yes,
          'The D365 BASIC permission set should not have the delete permissions for table All Profile');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ExportPermissionSets()
    var
        TenantPermissionSet: Record "Tenant Permission Set";
        FileManagement: Codeunit "File Management";
        FileContent: BigText;
        ExportFile: File;
        FileOutStream: OutStream;
        TextPosition: Integer;
        FileName: Text;
    begin
        // [FEATURE] [Export] [XMLPORT] [Permission Set] [Tenant Permission Set]
        // [SCENARIO 307489] Stan can export Tenant Permission Sets via XML PORT 9171 in a single run
        CreateTenantPermissionSet(TenantPermissionSet);
        FileName := FileManagement.ServerTempFileName('txt');

        ExportFile.Create(FileName);
        ExportFile.CreateOutStream(FileOutStream);

        XMLPORT.Export(XMLPORT::"Import/Export Permission Sets", FileOutStream);

        ExportFile.Close();

        LibraryTextFileValidation.ReadTextFile(FileName, FileContent);

        TextPosition := FileContent.TextPos(TenantPermissionSet."Role ID");
        Assert.IsTrue(TextPosition > 1, 'Tenant permission set is not found in exported file');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ImportPermissionSets_01()
    var
        ImportFile: File;
        FileInStream: InStream;
        FileFullPath: Text;
    begin
        // [FEATURE] [Import] [XMLPORT] [Permission Set] [Tenant Permission Set]
        // [SCENARIO 307489] Stan cannot import empty file as permission sets
        FileFullPath := LibraryPlainTextFile.Create('txt');
        LibraryPlainTextFile.Close();

        ImportFile.Open(FileFullPath);
        ImportFile.CreateInStream(FileInStream);
        asserterror XMLPORT.Import(XMLPORT::"Import/Export Permission Sets", FileInStream);
        Assert.ExpectedError(ImportEmptyFileErr);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ImportPermissionSets_03()
    var
        PermissionSet: Record "Permission Set";
        TenantPermissionSet: Record "Tenant Permission Set";
        ImportFile: File;
        FileInStream: InStream;
        FileFullPath: Text;
        Guids: array[2] of Text;
        RecordCount: array[2] of Integer;
    begin
        // [FEATURE] [Import] [XMLPORT] [Permission Set] [Tenant Permission Set]
        // [SCENARIO 307489] Stan can import tenant permission sets only via XMLPORT 9171
        FileFullPath := LibraryPlainTextFile.Create('txt');
        RecordCount[1] := PermissionSet.Count();
        RecordCount[2] := TenantPermissionSet.Count();
        Clear(NullGuid);

        Guids[1] := LibraryUtility.GenerateGUID();
        Guids[2] := LibraryUtility.GenerateGUID();

        LibraryPlainTextFile.AddLine('');
        LibraryPlainTextFile.AddLine('');
#pragma warning disable AA0217
        LibraryPlainTextFile.AddLine(StrSubstNo('"%1","%2"', Guids[1], Guids[2]));
#pragma warning restore
        LibraryPlainTextFile.Close();

        ImportFile.Open(FileFullPath);
        ImportFile.CreateInStream(FileInStream);
        XMLPORT.Import(XMLPORT::"Import/Export Permission Sets", FileInStream);

        TenantPermissionSet.Get(NullGuid, Guids[1]);
        TenantPermissionSet.TestField(Name, Guids[2]);

        Assert.RecordCount(PermissionSet, RecordCount[1]);
        Assert.RecordCount(TenantPermissionSet, RecordCount[2] + 1);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure AggregatePermissionSetRoleIdSelectionFilterUT()
    var
        AggregatePermissionSet: Record "Aggregate Permission Set";
        PermissionSet: Record "Permission Set";
        SelectionFilterManagement: Codeunit SelectionFilterManagement;
        RoleIdFilter: Text;
        SelectedRoleIdFilter: Text;
    begin
        // [SCENARIO 292106] Return selection filter from the Aggregate Permission Set, used for multiple permission set filtering
        // [GIVEN] 5 "Permission Set"
        // [GIVEN] Filter for "Permisson Set"
        RoleIdFilter := '''D365 BASIC''|''D365 FULL ACCESS''';
        PermissionSet.SetFilter("Role ID", RoleIdFilter);
        // [GIVEN] "Aggregate Permission Set" marked according to "Permission Set"
        PermissionSet.FindSet();
        repeat
            if AggregatePermissionSet.Get(AggregatePermissionSet.Scope::System, BaseAppID.Get(), PermissionSet."Role ID") then
                AggregatePermissionSet.Mark(true);
        until PermissionSet.Next() = 0;
        AggregatePermissionSet.MarkedOnly(true);
        // [WHEN] Get "Role Id" selection filter for "Aggregate Permission Set"
        SelectedRoleIdFilter := SelectionFilterManagement.GetSelectionFilterForAggregatePermissionSetRoleId(AggregatePermissionSet);
        // [THEN] Function returns the same filter as was originally applied
        Assert.AreEqual(RoleIdFilter, SelectedRoleIdFilter, 'Role Id selection filter is wrong.');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure TestBasicHasDirectAccessToCueSetup()
    var
        LibraryLowerPermisisons: Codeunit "Library - Lower Permissions";
        RecRef: RecordRef;
    begin
        LibraryLowerPermisisons.PushPermissionSet('D365 BASIC');
        RecRef.Open(9701);

        RecRef.Insert();
        RecRef.FindFirst();
        RecRef.Modify();
        RecRef.Delete();
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [Scope('OnPrem')]
    procedure PopulatePermissionBufferPrefersSpecificObjectOverWildcard()
    var
        TenantPermissionSet: Record "Tenant Permission Set";
        TenantPermission: Record "Tenant Permission";
        AccessControl: Record "Access Control";
        TempPermissionBuffer: Record "Permission Buffer" temporary;
        EffectivePermissionsMgt: Codeunit "Effective Permissions Mgt.";
        EnvironmentInfoTestLibrary: Codeunit "Environment Info Test Library";
        SpecificPageId: Integer;
    begin
        // [SCENARIO 615963] A specific object permission is displayed instead of the wildcard permission
        // [GIVEN] Running on-prem, so entitlement permissions are not resolved for the test user
        EnvironmentInfoTestLibrary.SetTestabilitySoftwareAsAService(false);

        // [GIVEN] A permission set with an indirect wildcard permission
        SpecificPageId := Page::"Customer Card";
        LibraryPermissions.CreateTenantPermissionSet(TenantPermissionSet, LibraryUtility.GenerateGUID(), NullGuid);

        TenantPermission.Init();
        TenantPermission."App ID" := NullGuid;
        TenantPermission."Role ID" := TenantPermissionSet."Role ID";
        TenantPermission."Object Type" := TenantPermission."Object Type"::Page;
        TenantPermission."Object ID" := 0;
        TenantPermission."Execute Permission" := TenantPermission."Execute Permission"::Indirect;
        TenantPermission.Insert(true);

        // [GIVEN] The same permission set grants direct access to a specific page
        TenantPermission.Init();
        TenantPermission."App ID" := NullGuid;
        TenantPermission."Role ID" := TenantPermissionSet."Role ID";
        TenantPermission."Object Type" := TenantPermission."Object Type"::Page;
        TenantPermission."Object ID" := SpecificPageId;
        TenantPermission."Execute Permission" := TenantPermission."Execute Permission"::Yes;
        TenantPermission.Insert(true);

        // [GIVEN] The permission set is assigned to the current user
        AccessControl.Init();
        AccessControl."User Security ID" := UserSecurityId();
        AccessControl."Role ID" := TenantPermissionSet."Role ID";
        AccessControl.Scope := AccessControl.Scope::Tenant;
        AccessControl."Company Name" := GetCurrentCompanyName();
        AccessControl.Insert(true);

        // [WHEN] The permission buffer is populated for the specific page
        EffectivePermissionsMgt.PopulatePermissionBuffer(
            TempPermissionBuffer, UserSecurityId(), GetCurrentCompanyName(), TenantPermission."Object Type"::Page, SpecificPageId);

        // [THEN] The specific page permission is displayed
        TempPermissionBuffer.SetRange("Permission Set", TenantPermissionSet."Role ID");
        Assert.IsTrue(TempPermissionBuffer.FindFirst(), 'Permission buffer should contain the permission set.');
        Assert.AreEqual(
            TempPermissionBuffer."Execute Permission"::Yes, TempPermissionBuffer."Execute Permission",
            'The specific page permission should override the wildcard permission.');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [Scope('OnPrem')]
    procedure PopulatePermissionBufferPrefersSpecificEmptyOverWildcard()
    var
        TenantPermissionSet: Record "Tenant Permission Set";
        TenantPermission: Record "Tenant Permission";
        AccessControl: Record "Access Control";
        TempPermissionBuffer: Record "Permission Buffer" temporary;
        EffectivePermissionsMgt: Codeunit "Effective Permissions Mgt.";
        EnvironmentInfoTestLibrary: Codeunit "Environment Info Test Library";
        SpecificPageId: Integer;
    begin
        // [SCENARIO 615963] A specific exclusion is displayed instead of the wildcard permission
        // [GIVEN] Running on-prem, so entitlement permissions are not resolved for the test user
        EnvironmentInfoTestLibrary.SetTestabilitySoftwareAsAService(false);

        // [GIVEN] A permission set with a wildcard permission
        SpecificPageId := Page::"Customer Card";
        LibraryPermissions.CreateTenantPermissionSet(TenantPermissionSet, LibraryUtility.GenerateGUID(), NullGuid);

        TenantPermission.Init();
        TenantPermission."App ID" := NullGuid;
        TenantPermission."Role ID" := TenantPermissionSet."Role ID";
        TenantPermission."Object Type" := TenantPermission."Object Type"::Page;
        TenantPermission."Object ID" := 0;
        TenantPermission."Execute Permission" := TenantPermission."Execute Permission"::Yes;
        TenantPermission.Insert(true);

        // [GIVEN] The same permission set excludes a specific page
        TenantPermission.Init();
        TenantPermission."App ID" := NullGuid;
        TenantPermission."Role ID" := TenantPermissionSet."Role ID";
        TenantPermission."Object Type" := TenantPermission."Object Type"::Page;
        TenantPermission."Object ID" := SpecificPageId;
        TenantPermission."Execute Permission" := TenantPermission."Execute Permission"::" ";
        TenantPermission.Insert(true);

        // [GIVEN] The permission set is assigned to the current user
        AccessControl.Init();
        AccessControl."User Security ID" := UserSecurityId();
        AccessControl."Role ID" := TenantPermissionSet."Role ID";
        AccessControl.Scope := AccessControl.Scope::Tenant;
        AccessControl."Company Name" := GetCurrentCompanyName();
        AccessControl.Insert(true);

        // [WHEN] The permission buffer is populated for the specific page
        EffectivePermissionsMgt.PopulatePermissionBuffer(
            TempPermissionBuffer, UserSecurityId(), GetCurrentCompanyName(), TenantPermission."Object Type"::Page, SpecificPageId);

        // [THEN] The specific page exclusion is displayed
        TempPermissionBuffer.SetRange("Permission Set", TenantPermissionSet."Role ID");
        Assert.IsTrue(TempPermissionBuffer.FindFirst(), 'Permission buffer should contain the permission set.');
        Assert.AreEqual(
            TempPermissionBuffer."Execute Permission"::" ", TempPermissionBuffer."Execute Permission",
            'The specific page exclusion should override the wildcard permission.');
    end;

    //[Test] ignore 426467
    [HandlerFunctions('SendResolveNotificationHandler')]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure TestResolvePermissionNotificationAction()
    var
        AccessControl: Record "Access Control";
        PermissionPagesMgt: Codeunit "Permission Pages Mgt.";
        AppID: Guid;
        Found: Boolean;
    begin
        // [SCENARIO] Test resolve permissions action for resolving permissions sets that no longer exist but still show in Access Control
        // [Given] Access control record which does not exist in Aggregated Permission Set
        AppID := CreateGuid();

        AccessControl.Init();
        AccessControl."App ID" := AppID;
        AccessControl."Role ID" := PermissionSetNonExistentTxt;
        AccessControl."User Security ID" := UserSecurityId();
        AccessControl."Company Name" := GetCurrentCompanyName();
        AccessControl.Scope := AccessControl.Scope::Tenant;
        AccessControl.Insert();

        // [When] Show resolve permission notification
        PermissionPagesMgt.CreateAndSendResolvePermissionNotification();

        // [Then] Validate that the record no longer exists
        Found := AccessControl.Get(UserSecurityId(), PermissionSetNonExistentTxt, GetCurrentCompanyName(), AccessControl.Scope::Tenant, AppID);
        Assert.IsFalse(Found, 'Access control still exists.');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure PermOverviewObjTypeFilter()
    var
        ExpandedPermission: Record "Expanded Permission";
        PermissionsOverview: TestPage "Permissions Overview";
        i: Integer;
    begin
        // [SCENARIO] Object type filter correctly filters permissions by object type
        // [GIVEN] Any permission in the system
        PermissionsOverview.OpenEdit();
        for i := ExpandedPermission."Object Type"::"Table Data" to ExpandedPermission."Object Type"::System do begin
            ExpandedPermission."Object Type" := i;
            if Format(ExpandedPermission."Object Type") = Format(i) then
                continue;

            // [WHEN] Object type filter is applied
            PermissionsOverview.ObjTypeFilter.SetValue(i + 1);
            ExpandedPermission.SetRange("Object Type", i);
            if ExpandedPermission.IsEmpty() then
                // [THEN] For object types with no permissions, the permissions overview is empty
                Assert.IsFalse(PermissionsOverview.First(), 'Permissions overview should be empty for object types with no permissions.')
            else begin
                // [THEN] For object types with permissions, only permissions of the selected object type are shown
                PermissionsOverview.First();
                Assert.AreEqual(Format(ExpandedPermission."Object Type"), PermissionsOverview.ObjectType.Value, 'Object type filter not applied correctly.');
                PermissionsOverview.Next();
                Assert.AreEqual(Format(ExpandedPermission."Object Type"), PermissionsOverview.ObjectType.Value, 'Object type filter not applied correctly.');
                PermissionsOverview.Last();
                Assert.AreEqual(Format(ExpandedPermission."Object Type"), PermissionsOverview.ObjectType.Value, 'Object type filter not applied correctly.');
            end;
        end;
    end;

    [Test]
    [HandlerFunctions('CheckObjectTypeInLookup')]
    procedure PermOverviewObjectIDLookupTable()
    var
        ExpandedPermission: Record "Expanded Permission";
        PermissionsOverview: TestPage "Permissions Overview";
    begin
        // [SCENARIO] The Table lookup offers table objects, not table data with the same ID.
        // [GIVEN] The overview is filtered to table objects
        PermissionsOverview.OpenEdit();
        PermissionsOverview.ObjTypeFilter.SetValue(ExpandedPermission."Object Type"::Table + 1);

        // [WHEN] Customer is selected from the Table lookup
        LookupPermissionObject(PermissionsOverview, false, true);

        // [THEN] The Object ID filter contains the Customer table ID
        Assert.AreEqual(Format(Database::Customer), PermissionsOverview.ObjIDFilter.Value, 'Expected the selected table ID.');
        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    [HandlerFunctions('CheckObjectTypeInLookup')]
    procedure PermOverviewObjectIDLookupTableData()
    var
        PermissionsOverview: TestPage "Permissions Overview";
    begin
        // [SCENARIO] Selecting a table data ID narrows the permission rows to that table's data.
        // [GIVEN] A permission set with Customer and Vendor table data permissions, filtered to Table Data
        OpenReadTableDataPermissions(PermissionsOverview);

        // [WHEN] Vendor is selected from the Table Data lookup
        LookupPermissionObject(PermissionsOverview, true, false);

        // [THEN] The Object ID filter contains the Vendor ID and only its permission row is visible
        Assert.AreEqual(Format(Database::Vendor), PermissionsOverview.ObjIDFilter.Value, 'Expected the selected table data ID.');
        Assert.IsTrue(PermissionsOverview.First(), 'The Vendor permission should be visible.');
        Assert.AreEqual(Format(Database::Vendor), PermissionsOverview.ObjectID.Value, 'The lookup must filter the permission rows.');
        Assert.IsFalse(PermissionsOverview.Next(), 'The Customer permission should be filtered out.');
        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    [HandlerFunctions('CheckObjectTypeInLookup')]
    procedure PermOverviewObjectIDLookupCancel()
    var
        PermissionsOverview: TestPage "Permissions Overview";
        ObjectIDFilter: Text;
    begin
        // [SCENARIO] Cancelling the unrestricted lookup preserves the previous Object ID filter.
        // [GIVEN] The user has entered a noncontiguous ID filter and cleared the Table Data type
        OpenReadTableDataPermissions(PermissionsOverview);
        ObjectIDFilter := StrSubstNo('%1|%2', Database::Customer, Database::Item);
        PermissionsOverview.ObjIDFilter.SetValue(ObjectIDFilter);
        PermissionsOverview.ObjTypeFilter.SetValue(0);

        // [WHEN] The user navigates to Customer Card in the unrestricted lookup and cancels
        LookupPermissionObject(PermissionsOverview, true, true);

        // [THEN] The whole expression is preserved, not replaced with the highlighted ID
        Assert.AreEqual(ObjectIDFilter, PermissionsOverview.ObjIDFilter.Value, 'Cancel must preserve the typed ID filter.');
        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    procedure PermOverviewObjectIDFilterRange()
    var
        PermissionsOverview: TestPage "Permissions Overview";
    begin
        // [SCENARIO] A typed range includes both endpoints and IDs between them.
        // [GIVEN] D365 READ has table data permissions for Customer, Cust. Ledger Entry, Vendor and Item
        OpenReadTableDataPermissions(PermissionsOverview);

        // [WHEN] The user types the range from Customer to Vendor (18..23)
        PermissionsOverview.ObjIDFilter.SetValue(StrSubstNo('%1..%2', Database::Customer, Database::Vendor));

        // [THEN] Both endpoints and the intervening ledger entry are present, but Item is outside the range
        Assert.IsTrue(PermissionsOverview.FindFirstField(ObjectID, Database::Customer), 'Customer should be included at the start of the range.');
        Assert.IsTrue(PermissionsOverview.FindFirstField(ObjectID, Database::"Cust. Ledger Entry"), 'Cust. Ledger Entry should be included inside the range.');
        Assert.IsTrue(PermissionsOverview.FindFirstField(ObjectID, Database::Vendor), 'Vendor should be included at the end of the range.');
        Assert.IsFalse(PermissionsOverview.FindFirstField(ObjectID, Database::Item), 'Item should be outside the range.');
    end;

    [Test]
    procedure PermOverviewObjectIDFilterOr()
    var
        ExpandedPermission: Record "Expanded Permission";
        PermissionsOverview: TestPage "Permissions Overview";
        VisibleIDs: List of [Integer];
    begin
        // [SCENARIO] A typed OR filter returns just the requested table data rows.
        // [GIVEN] D365 READ has table data permissions for Customer, Vendor and Item
        OpenReadTableDataPermissions(PermissionsOverview);

        // [WHEN] The user types Customer or Item (18|27), skipping Vendor (23)
        PermissionsOverview.ObjIDFilter.SetValue(StrSubstNo('%1|%2', Database::Customer, Database::Item));

        // [THEN] Exactly the Customer and Item table data rows are shown
        Assert.IsTrue(PermissionsOverview.First(), 'The OR filter should match permission rows.');
        repeat
            PermissionsOverview.ObjectType.AssertEquals(ExpandedPermission."Object Type"::"Table Data");
            VisibleIDs.Add(PermissionsOverview.ObjectID.AsInteger());
        until not PermissionsOverview.Next();
        Assert.AreEqual(2, VisibleIDs.Count(), 'Only the two specified IDs should match.');
        Assert.IsTrue(VisibleIDs.Contains(Database::Customer), 'The Customer permission should be visible.');
        Assert.IsTrue(VisibleIDs.Contains(Database::Item), 'The Item permission should be visible.');
    end;

    local procedure OpenReadTableDataPermissions(var PermissionsOverview: TestPage "Permissions Overview")
    var
        ExpandedPermission: Record "Expanded Permission";
    begin
        PermissionsOverview.OpenEdit();
        PermissionsOverview.RoleIDFilter.SetValue(D365ReadTok);
        PermissionsOverview.ObjTypeFilter.SetValue(ExpandedPermission."Object Type"::"Table Data" + 1);
    end;

    local procedure LookupPermissionObject(var PermissionsOverview: TestPage "Permissions Overview"; ExpectTableData: Boolean; ExpectTable: Boolean)
    begin
        LibraryVariableStorage.Enqueue(ExpectTableData);
        LibraryVariableStorage.Enqueue(ExpectTable);
        PermissionsOverview.ObjIDFilter.Lookup();
    end;

    [ModalPageHandler]
    procedure CheckObjectTypeInLookup(var Objects: TestPage "All Objects with Caption")
    var
        AllObjWithCaption: Record AllObjWithCaption;
        ExpectTableData: Boolean;
        ExpectTable: Boolean;
    begin
        ExpectTableData := LibraryVariableStorage.DequeueBoolean();
        ExpectTable := LibraryVariableStorage.DequeueBoolean();
        Objects.Filter.SetFilter("Object ID", StrSubstNo('%1|%2|%3', Database::Customer, Database::Vendor, Page::"Customer Card"));
        Assert.AreEqual(ExpectTableData, Objects.GoToKey(AllObjWithCaption."Object Type"::TableData, Database::Customer), 'Unexpected availability of Customer table data.');
        Assert.AreEqual(ExpectTable, Objects.GoToKey(AllObjWithCaption."Object Type"::Table, Database::Customer), 'Unexpected availability of the Customer table.');
        if ExpectTableData and ExpectTable then begin
            Assert.IsTrue(Objects.GoToKey(AllObjWithCaption."Object Type"::Page, Page::"Customer Card"), 'Clearing the type filter must also restore non-table objects.');
            Objects.Cancel().Invoke();
            exit;
        end;

        if ExpectTableData then
            Objects.GoToKey(AllObjWithCaption."Object Type"::TableData, Database::Vendor);
        Objects.OK().Invoke();
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure PermOverviewExtensionFilter()
    var
        TenantPermissionSet: array[2] of Record "Tenant Permission Set";
        ExpandedPermission: Record "Expanded Permission";
        PermissionsOverview: TestPage "Permissions Overview";
        AppInfo: ModuleInfo;
    begin
        // [SCENARIO] Extension filter correctly filters permissions by extension
        // [GIVEN] An user defined and an extension defined permission set
        NavApp.GetCurrentModuleInfo(AppInfo);
        CreatePermSetData(TenantPermissionSet[1], AppInfo.Id);
        CreatePermSetData(TenantPermissionSet[2], NullGuid);

        // [WHEN] Filtered by the extension name
        PermissionsOverview.OpenEdit();
        PermissionsOverview.AppNameFilter.SetValue(AppInfo.Name);
        // [THEN] Only permissions from the extension are shown
        PermissionsOverview.First();
        Assert.AreEqual(PermissionsOverview.ExtensionName.Value, AppInfo.Name, 'Extension filter not applied correctly.');
        PermissionsOverview.Next();
        Assert.AreEqual(PermissionsOverview.ExtensionName.Value, AppInfo.Name, 'Extension filter not applied correctly.');
        PermissionsOverview.Last();
        Assert.AreEqual(PermissionsOverview.ExtensionName.Value, AppInfo.Name, 'Extension filter not applied correctly.');

        // [WHEN] Extension filter is cleared
        PermissionsOverview.AppNameFilter.SetValue('');
        ExpandedPermission.SetRange("App ID", TenantPermissionSet[2]."App ID");
        ExpandedPermission.SetRange("Role ID", TenantPermissionSet[2]."Role ID");
        // [THEN] Permissions from all extensions are shown (such as the user defined one)
        ExpandedPermission.FindFirst();
        Assert.IsTrue(PermissionsOverview.GoToRecord(ExpandedPermission), 'Extension filter not cleared correctly.');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure PermOverviewScopeFilter()
    var
        TenantPermissionSet: array[2] of Record "Tenant Permission Set";
        ExpandedPermission: Record "Expanded Permission";
        PermissionsOverview: TestPage "Permissions Overview";
        AppInfo: ModuleInfo;
        ScopeFilter: Enum "Permission Set Scope";
    begin
        // [SCENARIO] Scope filter correctly filters permissions by scope
        // [GIVEN] An user defined and an extension defined permission set
        NavApp.GetCurrentModuleInfo(AppInfo);
        CreatePermSetData(TenantPermissionSet[1], AppInfo.Id);
        CreatePermSetData(TenantPermissionSet[2], NullGuid);
        PermissionsOverview.OpenEdit();

        // [WHEN] Filtered by System scope
        PermissionsOverview.ScopeFilter.SetValue(ScopeFilter::Extension);
        ExpandedPermission.SetRange("App ID", TenantPermissionSet[1]."App ID");
        ExpandedPermission.SetRange("Role ID", TenantPermissionSet[1]."Role ID");
        // [THEN] Only extension defined permissions are shown
        ExpandedPermission.FindFirst();
        Assert.IsTrue(PermissionsOverview.GoToRecord(ExpandedPermission), 'Extension scope filter not set correctly.');

        // [WHEN] Filtered by User Defined scope
        PermissionsOverview.ScopeFilter.SetValue(ScopeFilter::UserDefined);
        ExpandedPermission.SetRange("App ID", TenantPermissionSet[2]."App ID");
        ExpandedPermission.SetRange("Role ID", TenantPermissionSet[2]."Role ID");
        // [THEN] Only user defined permissions are shown
        ExpandedPermission.FindFirst();
        Assert.IsTrue(PermissionsOverview.GoToRecord(ExpandedPermission), 'User defined scope filter not set correctly.');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure PermOverviewLocalUser()
    var
        GraphUser: Record User;
        LocalUser: Record User;
        SecurityGroupBuffer: Record "Security Group Buffer";
        TenantPermissionSet: Record "Tenant Permission Set";
        ExpandedPermission: Record "Expanded Permission";
        PermSetAssignmentBuffer: Record "Perm. Set Assignment Buffer";
        EnvironmentInfoTestLibrary: Codeunit "Environment Info Test Library";
        PermissionsOverview: TestPage "Permissions Overview";
    begin
        // [SCENARIO] A local user with permission set is shown in the permissions overview factbox
        // [GIVEN] Running in SaaS, so Entra security groups are resolved through the mock graph
        EnvironmentInfoTestLibrary.SetTestabilitySoftwareAsAService(true);

        CreateUserData(GraphUser, LocalUser, SecurityGroupBuffer);
        CreatePermSetData(TenantPermissionSet, NullGuid);

        // [GIVEN] A permission set is assigned to the local user
        AddUserPermission(LocalUser."User Security ID", TenantPermissionSet."App ID", TenantPermissionSet."Role ID");

        // [WHEN] The permission is selected on the Permissions Overview page
        PermissionsOverview.OpenEdit();

        ExpandedPermission.SetRange("App ID", TenantPermissionSet."App ID");
        ExpandedPermission.SetRange("Role ID", TenantPermissionSet."Role ID");
        ExpandedPermission.FindSet();
        repeat
            PermissionsOverview.GoToRecord(ExpandedPermission);

            // [THEN] The local user with the permission set is shown in the user factbox
            PermSetAssignmentBuffer.SecurityId := LocalUser."User Security ID";
            PermissionsOverview.PermissionSetUsers.GoToRecord(PermSetAssignmentBuffer);
            Assert.AreEqual(LocalUser."User Name", PermissionsOverview.PermissionSetUsers.UserName.Value,
                'Local user assigned permission set was not found in factbox');
        until (ExpandedPermission.Next() = 0);

        EnvironmentInfoTestLibrary.SetTestabilitySoftwareAsAService(false);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure PermOverviewSecurityGroupAndUser()
    var
        GraphUser: Record User;
        LocalUser: Record User;
        SecurityGroupBuffer: Record "Security Group Buffer";
        TenantPermissionSet: Record "Tenant Permission Set";
        ExpandedPermission: Record "Expanded Permission";
        PermSetAssignmentBuffer: Record "Perm. Set Assignment Buffer";
        SecurityGroup: Codeunit "Security Group";
        EnvironmentInfoTestLibrary: Codeunit "Environment Info Test Library";
        PermissionsOverview: TestPage "Permissions Overview";
    begin
        // [SCENARIO] A security group with with user and permission set is shown in the permissions overview factbox
        // [GIVEN] Running in SaaS, so Entra security groups are resolved through the mock graph
        EnvironmentInfoTestLibrary.SetTestabilitySoftwareAsAService(true);

        CreateUserData(GraphUser, LocalUser, SecurityGroupBuffer);
        CreatePermSetData(TenantPermissionSet, NullGuid);

        // [GIVEN] A permission set is assigned to the security group
        AddUserPermission(SecurityGroup.GetGroupUserSecurityId(SecurityGroupBuffer.Code), TenantPermissionSet."App ID", TenantPermissionSet."Role ID");

        // [WHEN] The permission is selected on the Permissions Overview page
        PermissionsOverview.OpenEdit();

        ExpandedPermission.SetRange("App ID", TenantPermissionSet."App ID");
        ExpandedPermission.SetRange("Role ID", TenantPermissionSet."Role ID");
        ExpandedPermission.FindSet();
        repeat
            PermissionsOverview.GoToRecord(ExpandedPermission);

            // [THEN] The security group with the permission set is shown in the security group factbox
            PermSetAssignmentBuffer.SecurityId := SecurityGroup.GetGroupUserSecurityId(SecurityGroupBuffer.Code);
            PermissionsOverview.PermissionSetSecurityGroups.GoToRecord(PermSetAssignmentBuffer);
            Assert.AreEqual(SecurityGroupBuffer.Code, PermissionsOverview.PermissionSetSecurityGroups.Code.Value,
                'Security group assigned permission set was not found in factbox');

            // [THEN] The user within the security group is also shown in the user factbox
            PermSetAssignmentBuffer.SecurityId := GraphUser."User Security ID";
            PermissionsOverview.PermissionSetUsers.GoToRecord(PermSetAssignmentBuffer);
            Assert.AreEqual(GraphUser."User Name", PermissionsOverview.PermissionSetUsers.UserName.Value,
                'Graph user inheriting permission set from security group was not found in factbox');
        until (ExpandedPermission.Next() = 0);

        EnvironmentInfoTestLibrary.SetTestabilitySoftwareAsAService(false);
    end;

    [Test]
    [HandlerFunctions('RemoveObsoletePermissionsMessageHandler')]
    [TransactionModel(TransactionModel::AutoRollback)]
    [Scope('OnPrem')]
    procedure RemoveObsoletePermissionsOnSaaS()
    begin
        // [SCENARIO] SaaS cleanup removes obsolete tenant permissions for all app IDs without modifying system permissions.
        VerifyRemoveObsoletePermissions(true);
    end;

    [Test]
    [HandlerFunctions('RemoveObsoletePermissionsMessageHandler')]
    [TransactionModel(TransactionModel::AutoRollback)]
    [Scope('OnPrem')]
    procedure RemoveObsoletePermissionsOnPrem()
    begin
        // [SCENARIO] On-premises cleanup removes obsolete tenant permissions for all app IDs without modifying system permissions.
        VerifyRemoveObsoletePermissions(false);
    end;

    local procedure VerifyRemoveObsoletePermissions(IsSaaS: Boolean)
    var
        SystemPermission: Record Permission;
        TempObsoletePermission: Record "Tenant Permission" temporary;
        TempRetainedPermission: Record "Tenant Permission" temporary;
        TenantPermission: Record "Tenant Permission";
        TenantPermissionSet: array[2] of Record "Tenant Permission Set";
        TableMetadata: Record "Table Metadata";
        AllObjWithCaption: Record AllObjWithCaption;
        AppInfo: ModuleInfo;
        Index: Integer;
        MissingCodeunitID: Integer;
        SystemPermissionsCount: Integer;
        RemainingPermissionsCount: Integer;
    begin
        LibraryVariableStorage.Clear();
        SystemPermissionsCount := SystemPermission.Count();

        // [GIVEN] User-defined and extension-owned tenant permission sets with the same role ID.
        NavApp.GetCurrentModuleInfo(AppInfo);
        Assert.IsFalse(IsNullGuid(AppInfo.Id), 'The test extension must have a non-empty App ID.');
        LibraryPermissions.CreateTenantPermissionSet(TenantPermissionSet[1], '', NullGuid);
        LibraryPermissions.CreateTenantPermissionSet(TenantPermissionSet[2], TenantPermissionSet[1]."Role ID", AppInfo.Id);

        TableMetadata.SetRange(ObsoleteState, TableMetadata.ObsoleteState::Removed);
        Assert.IsTrue(TableMetadata.FindFirst(), 'The test requires a table with ObsoleteState=Removed.');
        MissingCodeunitID := 1;
        while AllObjWithCaption.Get(TenantPermission."Object Type"::Codeunit, MissingCodeunitID) do
            MissingCodeunitID += 1;
        for Index := 1 to ArrayLen(TenantPermissionSet) do begin
            // [GIVEN] Permissions for a removed table and a missing codeunit in both permission sets.
            AddCleanupTenantPermission(TempObsoletePermission, TenantPermissionSet[Index], TenantPermission."Object Type"::"Table Data", TableMetadata.ID);
            AddCleanupTenantPermission(TempObsoletePermission, TenantPermissionSet[Index], TenantPermission."Object Type"::Table, TableMetadata.ID);
            AddCleanupTenantPermission(TempObsoletePermission, TenantPermissionSet[Index], TenantPermission."Object Type"::Codeunit, MissingCodeunitID);

            // [GIVEN] Permissions for existing objects and wildcard permissions that must be retained in both sets.
            AddCleanupTenantPermission(TempRetainedPermission, TenantPermissionSet[Index], TenantPermission."Object Type"::"Table Data", Database::Customer);
            AddCleanupTenantPermission(TempRetainedPermission, TenantPermissionSet[Index], TenantPermission."Object Type"::Table, Database::Customer);
            AddCleanupTenantPermission(TempRetainedPermission, TenantPermissionSet[Index], TenantPermission."Object Type"::Codeunit, Codeunit::"Permissions Test");
            AddCleanupTenantPermission(TempRetainedPermission, TenantPermissionSet[Index], TenantPermission."Object Type"::Codeunit, 0);
        end;

        // [WHEN] Obsolete permissions are removed.
        InvokeRemoveObsoletePermissions(IsSaaS);

        // [THEN] Obsolete user-defined and extension-owned tenant permissions are removed, while system permissions are unchanged.
        Assert.AreEqual(SystemPermissionsCount, SystemPermission.Count(), 'System permissions must not be removed in any environment.');
        TempObsoletePermission.FindSet();
        repeat
            Assert.IsFalse(
                TenantPermission.Get(TempObsoletePermission."App ID", TempObsoletePermission."Role ID", TempObsoletePermission."Object Type", TempObsoletePermission."Object ID"),
                'Obsolete tenant permissions must be removed in every environment.');
        until TempObsoletePermission.Next() = 0;

        // [THEN] Existing-object and wildcard tenant permissions are unchanged.
        TempRetainedPermission.FindSet();
        repeat
            Assert.IsTrue(
                TenantPermission.Get(TempRetainedPermission."App ID", TempRetainedPermission."Role ID", TempRetainedPermission."Object Type", TempRetainedPermission."Object ID"),
                'Tenant permissions for existing objects and wildcard permissions must be retained.');
        until TempRetainedPermission.Next() = 0;

        // [THEN] Repeating cleanup reports nothing to remove and leaves all remaining permissions unchanged.
        RemainingPermissionsCount := TenantPermission.Count();
        InvokeRemoveObsoletePermissions(IsSaaS);
        Assert.AreEqual(RemainingPermissionsCount, TenantPermission.Count(), 'Repeated cleanup must not remove any more tenant permissions.');
        Assert.AreEqual(SystemPermissionsCount, SystemPermission.Count(), 'Repeated cleanup must not remove any system permissions.');
    end;

    local procedure AddCleanupTenantPermission(var TempPermission: Record "Tenant Permission" temporary; TenantPermissionSet: Record "Tenant Permission Set"; ObjectType: Option; ObjectID: Integer)
    begin
        LibraryPermissions.AddTenantPermission(TenantPermissionSet."App ID", TenantPermissionSet."Role ID", ObjectType, ObjectID);
        TempPermission.Init();
        TempPermission."App ID" := TenantPermissionSet."App ID";
        TempPermission."Role ID" := TenantPermissionSet."Role ID";
        TempPermission."Object Type" := ObjectType;
        TempPermission."Object ID" := ObjectID;
        TempPermission.Insert();
    end;

    local procedure InvokeRemoveObsoletePermissions(IsSaaS: Boolean)
    var
        TenantPermission: Record "Tenant Permission";
        EnvironmentInfoTestLibrary: Codeunit "Environment Info Test Library";
        EnvironmentInformation: Codeunit "Environment Information";
        PermissionSets: TestPage "Permission Sets";
    begin
        LibraryVariableStorage.Enqueue(TenantPermission.Count());
        EnvironmentInfoTestLibrary.SetTestabilitySoftwareAsAService(IsSaaS);
        Assert.AreEqual(IsSaaS, EnvironmentInformation.IsSaaSInfrastructure(), 'The test must use the requested infrastructure mode.');
        PermissionSets.OpenEdit();
        PermissionSets.RemoveObsoletePermissions.Invoke();
        PermissionSets.Close();
        EnvironmentInfoTestLibrary.SetTestabilitySoftwareAsAService(false);
        LibraryVariableStorage.AssertEmpty();
    end;

    [MessageHandler]
    [Scope('OnPrem')]
    procedure RemoveObsoletePermissionsMessageHandler(MessageText: Text[1024])
    var
        TenantPermission: Record "Tenant Permission";
        RemovedPermissionsCount: Integer;
        ObsoletePermissionsMsg: Label '%1 obsolete permissions were removed.', Comment = '%1 = number of deleted records.';
        NothingToRemoveMsg: Label 'There is nothing to remove.';
    begin
        RemovedPermissionsCount := LibraryVariableStorage.DequeueInteger() - TenantPermission.Count();
        if RemovedPermissionsCount > 0 then
            Assert.AreEqual(StrSubstNo(ObsoletePermissionsMsg, RemovedPermissionsCount), MessageText, 'The message must count only deleted permissions.')
        else
            Assert.AreEqual(NothingToRemoveMsg, MessageText, 'The message must report when no tenant permissions are removed.');
    end;

    local procedure CreatePermSetData(var TenantPermissionSet: Record "Tenant Permission Set"; AppId: Guid)
    var
        TenantPermission: Record "Tenant Permission";
    begin
        LibraryPermissions.CreateTenantPermissionSet(TenantPermissionSet, LibraryUtility.GenerateRandomCode(TenantPermissionSet.FieldNo("Role ID"), Database::"Tenant Permission Set"), AppId);
        LibraryPermissions.AddTenantPermission(TenantPermissionSet."App ID", TenantPermissionSet."Role ID", TenantPermission."Object Type"::"Table Data", Database::Customer);
        LibraryPermissions.AddTenantPermission(TenantPermissionSet."App ID", TenantPermissionSet."Role ID", TenantPermission."Object Type"::"Table Data", Database::Vendor);
    end;

    local procedure CreateUserData(
        var GraphUser: Record User;
        var LocalUser: Record User;
        var SecurityGroupBuffer: Record "Security Group Buffer")
    var
        SecurityGroup: Codeunit "Security Group";
        UserInfo: DotNet UserInfo;
    begin
        Clear(AzureADGraphTestLibrary);
        Clear(SecurityGroupsTestLibrary);
        Clear(MockGraphQueryTestLibrary);

        BindSubscription(AzureADGraphTestLibrary);
        BindSubscription(SecurityGroupsTestLibrary);
        MockGraphQueryTestLibrary.SetupMockGraphQuery();
        AzureADGraphTestLibrary.SetMockGraphQuery(MockGraphQueryTestLibrary);


        SecurityGroupBuffer.Code := LibraryUtility.GenerateRandomCode(SecurityGroupBuffer.FieldNo(Code), Database::"Security Group Buffer");
        SecurityGroupBuffer."Group Name" := SecurityGroupBuffer.Code;
        SecurityGroupBuffer."Group ID" := CreateGuid();
        MockGraphQueryTestLibrary.AddGroup(SecurityGroupBuffer."Group Name", SecurityGroupBuffer."Group ID");
        SecurityGroup.Create(SecurityGroupBuffer.Code, SecurityGroupBuffer."Group ID");

        CreateUser(UserInfo, GraphUser."User Security ID");
        GraphUser.Find();
        MockGraphQueryTestLibrary.AddGraphUserToGroup(UserInfo, SecurityGroupBuffer."Group Name", SecurityGroupBuffer."Group ID");

        LibraryPermissions.CreateUser(LocalUser, CreateGuid(), false);
    end;

    local procedure CreateUser(var GraphUser: DotNet UserInfo; var UserSecId: Guid)
    var
        User: Record User;
        NavUserAccountHelper: DotNet NavUserAccountHelper;
    begin
        UserSecId := CreateGuid();
        MockGraphQueryTestLibrary.AddAndReturnGraphUser(GraphUser, CreateGuid(), '', '', '');
        User."User Security ID" := UserSecId;
        User."User Name" := Format(UserSecId);
        User.Insert();
        NavUserAccountHelper.SetAuthenticationObjectId(UserSecId, GraphUser.ObjectId);
    end;

    local procedure AddUserPermission(UserSecId: Guid; AppId: Guid; RoleId: Code[20])
    var
        AccessControl: Record "Access Control";
    begin
        AccessControl.Init();
        AccessControl."App ID" := AppId;
        AccessControl."Role ID" := RoleId;
        AccessControl."User Security ID" := UserSecId;
        AccessControl.Insert();
    end;

    [SendNotificationHandler]
    procedure SendResolveNotificationHandler(var Notification: Notification): Boolean
    var
        PermissionPagesMgt: Codeunit "Permission Pages Mgt.";
        ResolvePermissionNotificationId: Guid;
    begin
        Evaluate(ResolvePermissionNotificationId, ResolvePermissionNotificationIdTxt);
        Assert.AreEqual(ResolvePermissionNotificationId, Notification.Id, 'The notification ids do not match.');

        PermissionPagesMgt.ResolvePermissionAction(Notification);
    end;

    local procedure CreateTenantPermissionSet(var TenantPermissionSet: Record "Tenant Permission Set")
    begin
        TenantPermissionSet.Init();
        TenantPermissionSet."Role ID" := LibraryUtility.GenerateGUID();
        TenantPermissionSet.Name := LibraryUtility.GenerateGUID();
        TenantPermissionSet.Insert();
    end;

    local procedure GetCurrentCompanyName(): Text[30]
    var
        AccessControl: Record "Access Control";
    begin
        exit(CopyStr(CompanyName(), 1, MaxStrLen(AccessControl."Company Name")));
    end;

    local procedure TearDown()
    var
        UserSecurityStatus: Record "User Security Status";
        EnvironmentInfoTestLibrary: Codeunit "Environment Info Test Library";
    begin
        AzureADPlanTestLibrary.DeletePlan(PlanSmallBusinessTxt);
        AzureADPlanTestLibrary.DeletePlan(PlanOffice365ExtraTxt);
        AzureADPlanTestLibrary.DeletePlan(PlanOffice365Txt);
        DeleteUser(UserCassieTxt);
        DeleteUser(UserDebraTxt);
        UserSecurityStatus.LoadUsers();
        EnvironmentInfoTestLibrary.SetTestabilitySoftwareAsAService(false);
    end;

    local procedure DeleteUser(UserName: Code[50])
    var
        User: Record User;
        UserPersonalization: Record "User Personalization";
    begin
        User.SetRange("User Name", UserName);
        if User.FindFirst() then begin
            if UserPersonalization.Get(User."User Security ID") then
                UserPersonalization.Delete();
            User.Delete();
        end;
    end;

    [MessageHandler]
    [Scope('OnPrem')]
    procedure MessageHandlerSimple(MessageText: Text[1024])
    begin
    end;
}
