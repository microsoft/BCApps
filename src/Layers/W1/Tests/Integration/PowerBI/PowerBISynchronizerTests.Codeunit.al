codeunit 139098 "Power BI Synchronizer Tests"
{
    Subtype = Test;
    TestPermissions = Disabled;

    var
        Assert: Codeunit Assert;
        PowerBITestSubscriber: Codeunit "Power BI Test Subscriber";
        PowerBIBlobIdTxt: Label 'bcbcbcbc-bcbc-bcbc-1111-000000000000', Locked = true;
        FailStep: Option NotSet,CheckLicense,StartImport,GetImport,UpdateParams,GetDatasource,UpdateCreds,RefreshDataset,Never;

    #region DeployableReportTests

    [Test]
    procedure TestDeployableReportSuccess()
    var
        PowerBIDeployment: Record "Power BI Deployment";
        PowerBIDeploymentState: Record "Power BI Deployment State";
        PowerBIDeploymentBuffer: Record "Power BI Deployment Buffer";
    begin
        // [SCENARIO] Deployable report uploads successfully with no failures
        // [GIVEN] A deployable report is pending deployment
        SetupBase();
        SetupDeployableReport();
        PowerBITestSubscriber.SetFailAtStep(FailStep::Never);

        // [WHEN] The synchronizer runs
        // [THEN] The report run should be successful and reach Completed status with expected deployment states recorded
        Assert.IsTrue(RunSynchronizer(), 'Synchronizer should succeed. Error: ' + GetLastErrorText() + DescribeDeployments());

        PowerBIDeployment.Get(Enum::"Power BI Deployable Report"::"Test Report");
        Assert.AreEqual(
            Enum::"Power BI Upload Status"::Completed,
            PowerBIDeployment.GetUploadStatus(),
            'Unexpected upload status');
        Assert.AreEqual(1, PowerBIDeployment."Deployed Version", 'Unexpected deployed version');

        PowerBIDeploymentState.SetRange("Report Id", Enum::"Power BI Deployable Report"::"Test Report");
        Assert.RecordCount(PowerBIDeploymentState, 5); // ImportStarted, ImportFinished, ParametersUpdated, DataRefreshed, Completed

        // [THEN] The deployment buffer should be loaded accordingly
        PowerBIDeploymentBuffer.LoadReports();
        PowerBIDeploymentBuffer.Get(Enum::"Power BI Deployable Report"::"Test Report");
        Assert.AreNotEqual(0DT, PowerBIDeploymentBuffer."Last Deployed", 'Last Deployed should be set after successful deployment');
    end;

    [Test]
    procedure TestDeployableReportFailAtStartImport_NoRetry()
    var
        PowerBIDeployment: Record "Power BI Deployment";
        PowerBIDeploymentState: Record "Power BI Deployment State";
        PowerBIDeploymentBuffer: Record "Power BI Deployment Buffer";
    begin
        // [SCENARIO] Deployable report fails at the start of import with no retry scheduled
        // [GIVEN] A deployable report is pending deployment
        SetupBase();
        SetupDeployableReport();
        PowerBITestSubscriber.SetFailAtStep(FailStep::StartImport);

        // [WHEN] The synchronizer runs
        // [THEN] The synchronizer should complete with a failed status for the report and record the failure in deployment state
        Assert.IsTrue(RunSynchronizer(), 'Synchronizer should succeed (report fails gracefully)');

        PowerBIDeployment.Get(Enum::"Power BI Deployable Report"::"Test Report");
        Assert.AreEqual(
            Enum::"Power BI Upload Status"::Failed,
            PowerBIDeployment.GetUploadStatus(),
            'Unexpected upload status');

        PowerBIDeploymentState.SetRange("Report Id", Enum::"Power BI Deployable Report"::"Test Report");
        Assert.RecordCount(PowerBIDeploymentState, 1);
        PowerBIDeploymentState.FindFirst();
        Assert.AreEqual(
            Enum::"Power BI Upload Status"::NotStarted,
            PowerBIDeploymentState."Status Reached",
            'Unexpected status reached');
        Assert.AreNotEqual(0DT, PowerBIDeploymentState."Failed At", 'Failed At should be set');

        // [THEN] The deployment buffer should show Last Deployed as 0DT after failure
        PowerBIDeploymentBuffer.LoadReports();
        PowerBIDeploymentBuffer.Get(Enum::"Power BI Deployable Report"::"Test Report");
        Assert.AreEqual(0DT, PowerBIDeploymentBuffer."Last Deployed", 'Last Deployed should be blank after failure');
    end;

    [Test]
    procedure TestDeployableReportFailAtStartImport_WithRetry()
    var
        PowerBIDeployment: Record "Power BI Deployment";
        PowerBIDeploymentState: Record "Power BI Deployment State";
    begin
        // [SCENARIO] Deployable report fails at the start of import JQ retries are still to be run
        // [GIVEN] A deployable report is pending deployment and the synchronizer is configured to retry on failure
        SetupBase();
        SetupDeployableReport();
        PowerBITestSubscriber.SetFailAtStep(FailStep::StartImport);
        PowerBITestSubscriber.SetRetryDateTime(CurrentDateTime());

        // [WHEN] The synchronizer runs
        // [THEN] The synchronizer should error to signal to the JQ engine that retry is needed
        Assert.IsFalse(RunSynchronizerWithRetries(), 'Synchronizer should error to signal retry needed');

        PowerBIDeployment.Get(Enum::"Power BI Deployable Report"::"Test Report");
        Assert.AreEqual(
            Enum::"Power BI Upload Status"::NotStarted,
            PowerBIDeployment.GetUploadStatus(),
            'Unexpected upload status');
        Assert.AreNotEqual(0DT, PowerBIDeployment."Retry After", 'Retry After should be set');

        PowerBIDeploymentState.SetRange("Report Id", Enum::"Power BI Deployable Report"::"Test Report");
        Assert.RecordCount(PowerBIDeploymentState, 0);
    end;

    [Test]
    procedure TestDeployableReportFailAtGetImport_NoRetry()
    var
        PowerBIDeployment: Record "Power BI Deployment";
        PowerBIDeploymentState: Record "Power BI Deployment State";
    begin
        // [SCENARIO] Deployable report fails at the get import step, there are no longer JQ retries left
        // [GIVEN] A deployable report is pending deployment and the synchronizer is configured to not retry on failure
        SetupBase();
        SetupDeployableReport();
        PowerBITestSubscriber.SetFailAtStep(FailStep::GetImport);

        // [WHEN] The synchronizer runs
        // [THEN] The synchronizer should complete with a failed status for the report and record the failure in deployment state
        Assert.IsTrue(RunSynchronizer(), 'Synchronizer should succeed. Error: ' + GetLastErrorText() + DescribeDeployments());

        PowerBIDeployment.Get(Enum::"Power BI Deployable Report"::"Test Report");
        Assert.AreEqual(
            Enum::"Power BI Upload Status"::Failed,
            PowerBIDeployment.GetUploadStatus(),
            'Unexpected upload status');

        PowerBIDeploymentState.SetRange("Report Id", Enum::"Power BI Deployable Report"::"Test Report");
        Assert.RecordCount(PowerBIDeploymentState, 1);
        PowerBIDeploymentState.FindFirst();
        Assert.AreEqual(
            Enum::"Power BI Upload Status"::ImportStarted,
            PowerBIDeploymentState."Status Reached",
            'Unexpected status reached');
        Assert.AreNotEqual(0DT, PowerBIDeploymentState."Failed At", 'Failed At should be set');
    end;

    [Test]
    procedure TestDeployableReportFailAtRefreshDataset_NoRetry()
    var
        PowerBIDeployment: Record "Power BI Deployment";
        PowerBIDeploymentState: Record "Power BI Deployment State";
        PowerBIDeploymentBuffer: Record "Power BI Deployment Buffer";
    begin
        // [SCENARIO] Deployable report fails at the refresh dataset step, there are no longer JQ retries left
        SetupBase();
        SetupDeployableReport();
        PowerBITestSubscriber.SetFailAtStep(FailStep::RefreshDataset);

        // [WHEN] The synchronizer runs
        // [THEN] The synchronizer should complete with a failed status for the report and record the failure in deployment state
        Assert.IsTrue(RunSynchronizer(), 'Synchronizer should succeed. Error: ' + GetLastErrorText() + DescribeDeployments());

        PowerBIDeployment.Get(Enum::"Power BI Deployable Report"::"Test Report");
        Assert.AreEqual(
            Enum::"Power BI Upload Status"::Failed,
            PowerBIDeployment.GetUploadStatus(),
            'Unexpected upload status');

        // ImportStarted, ImportFinished, ParametersUpdated (with FailedAt from RefreshDataset failure)
        PowerBIDeploymentState.SetRange("Report Id", Enum::"Power BI Deployable Report"::"Test Report");
        Assert.RecordCount(PowerBIDeploymentState, 3);

        PowerBIDeploymentState.FindLast();
        Assert.AreEqual(
            Enum::"Power BI Upload Status"::ParametersUpdated,
            PowerBIDeploymentState."Status Reached",
            'Unexpected status reached');
        Assert.AreNotEqual(0DT, PowerBIDeploymentState."Failed At", 'Failed At should be set');

        // [THEN] The deployment buffer should show the step where failure was recorded
        PowerBIDeploymentBuffer.LoadReports();
        PowerBIDeploymentBuffer.Get(Enum::"Power BI Deployable Report"::"Test Report");
        Assert.AreEqual('Parameters Updated', PowerBIDeploymentBuffer."Current Step", 'Current Step should show the step where failure was recorded');
    end;

    [Test]
    procedure TestDeploymentBufferLoadsSelection()
    var
        TempSelectedBuffer: Record "Power BI Deployment Buffer" temporary;
        TempDeploymentBuffer: Record "Power BI Deployment Buffer" temporary;
    begin
        // [SCENARIO] Loading a selection rebuilds the deployment buffer for every selected report
        SetupBase();

        TempSelectedBuffer."Report Id" := Enum::"Power BI Deployable Report"::"Test Report";
        TempSelectedBuffer.Insert();
        TempSelectedBuffer."Report Id" := Enum::"Power BI Deployable Report"::"Test Report 2";
        TempSelectedBuffer.Insert();

        TempDeploymentBuffer.LoadSelection(TempSelectedBuffer);

        Assert.AreEqual(2, TempDeploymentBuffer.Count(), 'The deployment buffer should contain every selected report.');
        Assert.IsTrue(TempDeploymentBuffer.Get(Enum::"Power BI Deployable Report"::"Test Report"), 'The first selected report should be loaded.');
        Assert.IsTrue(TempDeploymentBuffer.Get(Enum::"Power BI Deployable Report"::"Test Report 2"), 'The second selected report should be loaded.');
    end;

    [Test]
    procedure TestDeploymentBufferCountsAndRemovesOutcomes()
    var
        TempDeploymentBuffer: Record "Power BI Deployment Buffer" temporary;
    begin
        // [SCENARIO] Multi-selection helpers count and remove only reports with the requested outcome
        TempDeploymentBuffer."Report Id" := Enum::"Power BI Deployable Report"::"Test Report";
        TempDeploymentBuffer.Outcome := Enum::"Power BI Deployment Outcome"::"In Progress";
        TempDeploymentBuffer.Insert();

        TempDeploymentBuffer."Report Id" := Enum::"Power BI Deployable Report"::"Test Report 2";
        TempDeploymentBuffer.Outcome := Enum::"Power BI Deployment Outcome"::Finished;
        TempDeploymentBuffer.Insert();

        Assert.AreEqual(1, TempDeploymentBuffer.CountForOutcome(Enum::"Power BI Deployment Outcome"::"In Progress"), 'Only the in-progress report should be counted.');
        Assert.AreEqual(1, TempDeploymentBuffer.CountForOutcome(Enum::"Power BI Deployment Outcome"::Finished), 'Only the finished report should be counted.');

        TempDeploymentBuffer.RemoveOutcome(Enum::"Power BI Deployment Outcome"::"In Progress");

        Assert.AreEqual(1, TempDeploymentBuffer.Count(), 'Only reports with the requested outcome should be removed.');
        Assert.IsTrue(TempDeploymentBuffer.Get(Enum::"Power BI Deployable Report"::"Test Report 2"), 'The report with another outcome should remain selected.');
    end;

    #endregion

    #region AggregatorTests

    [Test]
    procedure TestAggregatorNoPendingReports()
    var
        ReportAggregator: Codeunit "Power BI Report Aggregator";
    begin
        // [SCENARIO] When there are no pending reports, the aggregator should return false on LoadAllPending
        SetupBase();

        Assert.IsFalse(ReportAggregator.LoadAllPending('TestContext'), 'Should have no pending reports');
    end;

    [Test]
    procedure TestAggregatorPendingSystemBlob()
    var
        Report: Interface "Power BI Uploadable Report";
        ReportAggregator: Codeunit "Power BI Report Aggregator";
    begin
        // [SCENARIO] System blob that is pending upload should be returned by the aggregator
        SetupBase();
        SetupSystemBlob();

        Assert.IsTrue(ReportAggregator.LoadAllPending('TestContext'), 'Should have pending reports');
        Assert.AreEqual(1, ReportAggregator.PendingCount(), 'Unexpected pending count');
        Assert.IsTrue(ReportAggregator.Next(Report), 'Next should return true');
    end;

    [Test]
    procedure TestAggregatorCompletedSystemBlobExcluded()
    var
        PowerBIReportUploads: Record "Power BI Report Uploads";
        ReportAggregator: Codeunit "Power BI Report Aggregator";
    begin
        // [SCENARIO] System blob that is already completed should be excluded from pending list
        SetupBase();
        SetupSystemBlob();

        PowerBIReportUploads.Init();
        PowerBIReportUploads."PBIX BLOB ID" := PowerBIBlobIdTxt;
        PowerBIReportUploads."User ID" := UserSecurityId();
        PowerBIReportUploads."Report Upload Status" := PowerBIReportUploads."Report Upload Status"::Completed;
        PowerBIReportUploads.Insert();

        Assert.IsFalse(ReportAggregator.LoadAllPending('TestContext'), 'Completed blob should be excluded');
    end;

    [Test]
    procedure TestAggregatorPendingDeployableReport()
    var
        Report: Interface "Power BI Uploadable Report";
        ReportAggregator: Codeunit "Power BI Report Aggregator";
    begin
        // [SCENARIO] Deployable report is pending deployment and returned by the aggregator
        SetupBase();
        SetupDeployableReport();

        Assert.IsTrue(ReportAggregator.LoadAllPending('TestContext'), 'Should have pending reports');
        Assert.AreEqual(1, ReportAggregator.PendingCount(), 'Unexpected pending count');
        Assert.IsTrue(ReportAggregator.Next(Report), 'Next should return true');
    end;

    [Test]
    procedure TestAggregatorCompletedDeployableExcluded()
    var
        PowerBIDeployment: Record "Power BI Deployment";
        ReportAggregator: Codeunit "Power BI Report Aggregator";
    begin
        // [SCENARIO] Deployable report that is already completed should be excluded from pending list, even if version matches
        SetupBase();
        SetupDeployableReport();

        // Mark as completed with matching version
        PowerBIDeployment.Get(Enum::"Power BI Deployable Report"::"Test Report");
        PowerBIDeployment.RecordStep(Enum::"Power BI Upload Status"::Completed);
        PowerBIDeployment."Deployed Version" := 1; // Matches test report's GetVersion()
        PowerBIDeployment.Modify();

        Assert.IsFalse(ReportAggregator.LoadAllPending('TestContext'), 'Completed deployable should be excluded');
    end;

    [Test]
    procedure TestAggregatorDeployableVersionUpgradeNotAutoPending()
    var
        PowerBIDeployment: Record "Power BI Deployment";
        ReportAggregator: Codeunit "Power BI Report Aggregator";
    begin
        // [SCENARIO] Deployable report with a new version available should not be automatically made pending without explicit user action
        SetupBase();
        SetupDeployableReport();

        // [GIVEN] A deployable report is marked as completed with an older version than the current report version
        // Mark as completed with old version (test report returns 1, deployed is 0)
        PowerBIDeployment.Get(Enum::"Power BI Deployable Report"::"Test Report");
        PowerBIDeployment.RecordStep(Enum::"Power BI Upload Status"::Completed);
        // Deployed Version stays at 0 (default), less than test report's version (1)
        PowerBIDeployment.Modify();

        // [WHEN] The aggregator loads pending reports
        // Version upgrades require explicit user action via the Update button; they should not be auto-pending
        Assert.IsFalse(ReportAggregator.LoadAllPending('TestContext'), 'Version upgrade should not automatically make report pending');
        // [THEN] The report should not be included in the pending list, an explicit update action is required to make it pending
    end;

    [Test]
    procedure TestAggregatorMultipleReports()
    var
        Report: Interface "Power BI Uploadable Report";
        ReportAggregator: Codeunit "Power BI Report Aggregator";
    begin
        // [SCENARIO] When there are multiple pending reports, the aggregator should return all of them
        SetupBase();
        SetupSystemBlob();
        SetupDeployableReport();

        Assert.IsTrue(ReportAggregator.LoadAllPending('TestContext'), 'Should have pending reports');
        Assert.AreEqual(2, ReportAggregator.PendingCount(), 'Unexpected pending count');

        Assert.IsTrue(ReportAggregator.Next(Report), 'First Next should return true');
        Assert.IsTrue(ReportAggregator.Next(Report), 'Second Next should return true');
        Assert.IsFalse(ReportAggregator.Next(Report), 'Third Next should return false');
    end;

    #endregion

    #region SynchronizerEdgeCases

    [Test]
    procedure TestSynchronizerNoPendingReports()
    begin
        // [SCENARIO] When there are no pending reports, the synchronizer should complete successfully without doing anything
        SetupBase();
        PowerBITestSubscriber.SetFailAtStep(FailStep::Never);

        Assert.IsTrue(RunSynchronizer(), 'Synchronizer should succeed with no reports');
    end;

    [Test]
    procedure TestSynchronizerMultipleReportTypes()
    var
        PowerBIReportUploads: Record "Power BI Report Uploads";
        PowerBIDeployment: Record "Power BI Deployment";
    begin
        // [SCENARIO] When there are multiple types of pending reports, the synchronizer should process all of them successfully
        SetupBase();
        // [GIVEN] Both a system blob and a deployable report are pending
        SetupSystemBlob();
        SetupDeployableReport();
        PowerBITestSubscriber.SetFailAtStep(FailStep::Never);

        // [WHEN] The synchronizer runs
        Assert.IsTrue(RunSynchronizer(), 'Synchronizer should succeed. Error: ' + GetLastErrorText() + DescribeDeployments());

        // [THEN] System blob should be completed
        Assert.RecordCount(PowerBIReportUploads, 1);
        PowerBIReportUploads.FindFirst();
        Assert.AreEqual(
            PowerBIReportUploads."Report Upload Status"::Completed,
            PowerBIReportUploads."Report Upload Status",
            'System blob should be completed');

        // [THEN] Deployable report should be completed
        PowerBIDeployment.Get(Enum::"Power BI Deployable Report"::"Test Report");
        Assert.AreEqual(
            Enum::"Power BI Upload Status"::Completed,
            PowerBIDeployment.GetUploadStatus(),
            'Deployable report should be completed');
        Assert.AreEqual(1, PowerBIDeployment."Deployed Version", 'Unexpected deployed version');
    end;

    [Test]
    procedure TestDeployableReportExplicitVersionUpgrade()
    var
        PowerBIDeployment: Record "Power BI Deployment";
        PowerBIDeploymentState: Record "Power BI Deployment State";
    begin
        // [SCENARIO] Deployable report with a new version available is upgraded to the new version when the user explicitly triggers an update
        SetupBase();
        // [GIVEN] A deployable report is marked as completed with an older version than the current report version
        SetupDeployableReport();
        PowerBITestSubscriber.SetFailAtStep(FailStep::Never);

        // [GIVEN] The report is marked as completed with an older version (test report returns version 1, deployed is 0)
        // Simulate a previously completed deployment at version 0
        PowerBIDeployment.Get(Enum::"Power BI Deployable Report"::"Test Report");
        PowerBIDeployment.RecordStep(Enum::"Power BI Upload Status"::Completed);
        // Deployed Version stays at 0; test report returns version 1 → upgrade available
        PowerBIDeployment.Modify();
        Commit();

        // [WHEN] The synchronizer runs 
        // The synchronizer should NOT auto-redeploy; the report stays completed
        Assert.IsTrue(RunSynchronizer(), 'Synchronizer should succeed with nothing to do');
        // [THEN] The report should still be completed with the old version, as auto-redeploy is not triggered by a version mismatch alone
        PowerBIDeployment.Get(Enum::"Power BI Deployable Report"::"Test Report");
        Assert.AreEqual(
            Enum::"Power BI Upload Status"::Completed,
            PowerBIDeployment.GetUploadStatus(),
            'Report should still be completed (no auto-redeploy)');
        Assert.AreEqual(0, PowerBIDeployment."Deployed Version", 'Version should not have changed');

        // [WHEN] The user explicitly triggers an update
        // Simulate the user clicking "Update" on the Deployments page
        PowerBIDeployment.ResetDeployment();
        Commit();

        Assert.IsTrue(RunSynchronizer(), 'Synchronizer should succeed for explicit version upgrade');
        // [THEN] The report should be redeployed and reach Completed status with the new version

        PowerBIDeployment.Get(Enum::"Power BI Deployable Report"::"Test Report");
        Assert.AreEqual(
            Enum::"Power BI Upload Status"::Completed,
            PowerBIDeployment.GetUploadStatus(),
            'Unexpected upload status');
        Assert.AreEqual(1, PowerBIDeployment."Deployed Version", 'Version should be updated after explicit upgrade');

        PowerBIDeploymentState.SetRange("Report Id", Enum::"Power BI Deployable Report"::"Test Report");
        Assert.RecordCount(PowerBIDeploymentState, 5);
    end;

    [Test]
    procedure TestResetDeploymentClearsState()
    var
        PowerBIDeployment: Record "Power BI Deployment";
        PowerBIDeploymentState: Record "Power BI Deployment State";
    begin
        // [SCENARIO] When a deployment is reset, the deployment status and state should be cleared to allow for a fresh redeployment
        SetupBase();
        SetupDeployableReport();
        PowerBITestSubscriber.SetFailAtStep(FailStep::RefreshDataset);
        // [GIVEN] A deployable report that has failed deployment
        Assert.IsTrue(RunSynchronizer(), 'Synchronizer should succeed. Error: ' + GetLastErrorText() + DescribeDeployments());

        PowerBIDeployment.Get(Enum::"Power BI Deployable Report"::"Test Report");
        Assert.AreEqual(
            Enum::"Power BI Upload Status"::Failed,
            PowerBIDeployment.GetUploadStatus(),
            'Should be failed before reset');

        // [WHEN] The deployment is reset to allow for a redeployment attempt
        PowerBIDeployment.ResetDeployment();

        // [THEN] The deployment status should be reset to NotStarted and all deployment states should be cleared
        Assert.AreEqual(
            Enum::"Power BI Upload Status"::NotStarted,
            PowerBIDeployment.GetUploadStatus(),
            'Should be NotStarted after reset');

        PowerBIDeploymentState.SetRange("Report Id", Enum::"Power BI Deployable Report"::"Test Report");
        Assert.RecordCount(PowerBIDeploymentState, 0);
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerYes')]
    procedure TestClearDeploymentRecordsOnlyClearsSelectedReport()
    var
        PowerBIDeployment: Record "Power BI Deployment";
        PowerBIDeploymentState: Record "Power BI Deployment State";
        ReportDeployments: TestPage "Power BI Report Deployments";
    begin
        // [SCENARIO] Clearing deployment records from the Report Deployments page only clears the selected report
        SetupBase();

        // [GIVEN] Two deployable reports with deployment records
        CreateCompletedDeployment(Enum::"Power BI Deployable Report"::"Test Report");
        CreateCompletedDeployment(Enum::"Power BI Deployable Report"::"Test Report 2");

        // [WHEN] The user selects the first report and clears its deployment records
        ReportDeployments.OpenView();
        ReportDeployments.GoToKey(Enum::"Power BI Deployable Report"::"Test Report");
        ReportDeployments.ClearDeploymentRecords.Invoke();
        ReportDeployments.Close();

        // [THEN] The deployment records of the selected report are deleted
        Assert.IsFalse(PowerBIDeployment.Get(Enum::"Power BI Deployable Report"::"Test Report"), 'The deployment of the selected report should be deleted');
        PowerBIDeploymentState.SetRange("Report Id", Enum::"Power BI Deployable Report"::"Test Report");
        Assert.RecordCount(PowerBIDeploymentState, 0);

        // [THEN] The deployment records of the other report are kept
        Assert.IsTrue(PowerBIDeployment.Get(Enum::"Power BI Deployable Report"::"Test Report 2"), 'The deployment of the other report should be kept');
        PowerBIDeploymentState.SetRange("Report Id", Enum::"Power BI Deployable Report"::"Test Report 2");
        Assert.RecordCount(PowerBIDeploymentState, 1);
    end;

    #endregion

    #region WorkspaceTests

    [Test]
    procedure TestDeployableReportDeploysToConfiguredWorkspace()
    var
        PowerBIDeployment: Record "Power BI Deployment";
        WorkspaceId: Guid;
    begin
        // [SCENARIO] A deployable report configured with a target workspace is uploaded to that workspace
        SetupBase();

        // [GIVEN] A writable shared workspace exists and a deployable report is configured to deploy to it
        WorkspaceId := CreateGuid();
        PowerBITestSubscriber.AddWorkspace(WorkspaceId, 'Shared Workspace');
        SetupDeployableReportInWorkspace(WorkspaceId, 'Shared Workspace');
        PowerBITestSubscriber.SetFailAtStep(FailStep::Never);

        // [WHEN] The synchronizer runs
        Assert.IsTrue(RunSynchronizer(), 'Synchronizer should succeed. Error: ' + GetLastErrorText() + DescribeDeployments());

        // [THEN] The report completes and the configured workspace id is the one passed to the Power BI service
        PowerBIDeployment.Get(Enum::"Power BI Deployable Report"::"Test Report");
        Assert.AreEqual(
            Enum::"Power BI Upload Status"::Completed,
            PowerBIDeployment.GetUploadStatus(),
            'Unexpected upload status');
        Assert.AreEqual(
            WorkspaceId,
            PowerBITestSubscriber.GetLastTargetWorkspaceId(),
            'The report should be deployed to the configured workspace');
    end;

    [Test]
    procedure TestDeployableReportDeploysToMyWorkspaceWhenNoWorkspaceConfigured()
    var
        PowerBIDeployment: Record "Power BI Deployment";
    begin
        // [SCENARIO] A deployable report with no configured workspace is uploaded to "My Workspace" (null workspace id)
        SetupBase();

        // [GIVEN] A deployable report with no target workspace configured
        SetupDeployableReport();
        PowerBITestSubscriber.SetFailAtStep(FailStep::Never);

        // [WHEN] The synchronizer runs
        Assert.IsTrue(RunSynchronizer(), 'Synchronizer should succeed. Error: ' + GetLastErrorText() + DescribeDeployments());

        // [THEN] The report completes and a null (My Workspace) id is passed to the Power BI service
        PowerBIDeployment.Get(Enum::"Power BI Deployable Report"::"Test Report");
        Assert.AreEqual(
            Enum::"Power BI Upload Status"::Completed,
            PowerBIDeployment.GetUploadStatus(),
            'Unexpected upload status');
        Assert.IsTrue(
            IsNullGuid(PowerBITestSubscriber.GetLastTargetWorkspaceId()),
            'The report should be deployed to My Workspace (null workspace id)');
    end;

    [Test]
    procedure TestDeployableReportFailsWhenConfiguredWorkspaceMissing()
    var
        PowerBIDeployment: Record "Power BI Deployment";
        MissingWorkspaceId: Guid;
    begin
        // [SCENARIO] A deployable report configured with a workspace the user can no longer access fails without uploading
        SetupBase();

        // [GIVEN] The configured workspace is NOT among the user's writable workspaces
        MissingWorkspaceId := CreateGuid();
        PowerBITestSubscriber.AddWorkspace(CreateGuid(), 'Some Other Workspace');
        SetupDeployableReportInWorkspace(MissingWorkspaceId, 'Deleted Workspace');
        PowerBITestSubscriber.SetFailAtStep(FailStep::Never);

        // [WHEN] The synchronizer runs
        Assert.IsTrue(RunSynchronizer(), 'Synchronizer should succeed (report fails gracefully)');

        // [THEN] The report is marked as failed and nothing was uploaded to the Power BI service
        PowerBIDeployment.Get(Enum::"Power BI Deployable Report"::"Test Report");
        Assert.AreEqual(
            Enum::"Power BI Upload Status"::Failed,
            PowerBIDeployment.GetUploadStatus(),
            'The report should fail when its configured workspace is missing');
        Assert.IsTrue(
            IsNullGuid(PowerBITestSubscriber.GetLastTargetWorkspaceId()),
            'No upload should be attempted when the configured workspace is invalid');
    end;

    [Test]
    procedure TestWorkspaceExistsIsTrueForMyWorkspace()
    var
        PowerBIWorkspaceMgt: Codeunit "Power BI Workspace Mgt.";
        EmptyWorkspaceId: Guid;
    begin
        // [SCENARIO] "My Workspace" (null id) is always considered a valid target
        SetupBase();

        // [THEN] WorkspaceExists returns true for a null workspace id
        Assert.IsTrue(
            PowerBIWorkspaceMgt.WorkspaceExists(EmptyWorkspaceId),
            'My Workspace (null workspace id) should always be valid');
    end;

    [Test]
    procedure TestWorkspaceExistsDistinguishesWritableWorkspaces()
    var
        PowerBIWorkspaceMgt: Codeunit "Power BI Workspace Mgt.";
        WritableWorkspaceId: Guid;
    begin
        // [SCENARIO] WorkspaceExists reflects whether a workspace is in the user's writable set
        SetupBase();

        // [GIVEN] One writable workspace is available
        WritableWorkspaceId := CreateGuid();
        PowerBITestSubscriber.AddWorkspace(WritableWorkspaceId, 'HQ Workspace');

        // [THEN] It exists for the writable workspace and not for an unknown one
        Assert.IsTrue(
            PowerBIWorkspaceMgt.WorkspaceExists(WritableWorkspaceId),
            'A writable workspace should exist');
        Assert.IsFalse(
            PowerBIWorkspaceMgt.WorkspaceExists(CreateGuid()),
            'An unknown workspace should not exist');
    end;

    [Test]
    procedure TestGetWritableWorkspacesIncludesMyWorkspaceAndSharedWorkspaces()
    var
        TempPowerBISelectionElement: Record "Power BI Selection Element" temporary;
        PowerBIWorkspaceMgt: Codeunit "Power BI Workspace Mgt.";
        WritableWorkspaceId: Guid;
    begin
        // [SCENARIO] GetWritableWorkspaces returns the personal workspace plus every writable shared workspace
        SetupBase();

        // [GIVEN] One writable shared workspace is available
        WritableWorkspaceId := CreateGuid();
        PowerBITestSubscriber.AddWorkspace(WritableWorkspaceId, 'HQ Workspace');

        // [WHEN] Retrieving the writable workspaces
        PowerBIWorkspaceMgt.GetWritableWorkspaces(TempPowerBISelectionElement);

        // [THEN] Both the personal ("My Workspace", null id) and the shared workspace are returned
        Assert.AreEqual(2, TempPowerBISelectionElement.Count(), 'Expected My Workspace plus one shared workspace');

        // [THEN] The shared workspace is listed with its id preserved
        TempPowerBISelectionElement.SetRange(Name, 'HQ Workspace');
        Assert.AreEqual(1, TempPowerBISelectionElement.Count(), 'The shared workspace should be listed by name');
        TempPowerBISelectionElement.FindFirst();
        Assert.AreEqual(WritableWorkspaceId, TempPowerBISelectionElement.ID, 'The shared workspace should keep its id');
    end;

    [Test]
    procedure TestCompanyInformationClearsWorkspaceNameWhenIdCleared()
    var
        CompanyInformation: Record "Company Information";
        WorkspaceId: Guid;
        EmptyWorkspaceId: Guid;
    begin
        // [SCENARIO] Clearing the Power BI Workspace Id on Company Information clears the stored workspace name
        WorkspaceId := CreateGuid();

        // [GIVEN] Company Information with a configured Power BI workspace id and name
        CompanyInformation.Init();
        CompanyInformation."Power BI Workspace Id" := WorkspaceId;
        CompanyInformation."Power BI Workspace Name" := 'HQ Workspace';

        // [WHEN] The workspace id is validated back to an empty value
        CompanyInformation.Validate("Power BI Workspace Id", EmptyWorkspaceId);

        // [THEN] The workspace name is cleared as well
        Assert.AreEqual('', CompanyInformation."Power BI Workspace Name", 'Workspace name should be cleared when the id is cleared');
    end;

    [Test]
    procedure TestDeployRecordsWorkspaceTheReportLandedIn()
    var
        PowerBIDeployment: Record "Power BI Deployment";
        WorkspaceId: Guid;
        ReportDeployments: TestPage "Power BI Report Deployments";
    begin
        // [SCENARIO] Deploying from the Report Deployments page uploads to the Company Information workspace,
        // and the deployment record afterwards shows the workspace the report actually landed in
        SetupBase();

        // [GIVEN] A writable workspace configured on Company Information in a non-evaluation company
        WorkspaceId := CreateGuid();
        PowerBITestSubscriber.AddWorkspace(WorkspaceId, 'HQ Workspace');
        SetCompanyInformationWorkspace(WorkspaceId, 'HQ Workspace');
        SetEvaluationCompany(false);
        PowerBITestSubscriber.SetFailAtStep(FailStep::Never);

        // [WHEN] The user selects the test report, deploys it, and the deployment runs
        ReportDeployments.OpenView();
        ReportDeployments.GoToKey(Enum::"Power BI Deployable Report"::"Test Report");
        ReportDeployments.Deploy.Invoke();
        ReportDeployments.Close();

        Assert.IsTrue(RunSynchronizer(), 'Synchronizer should succeed. Error: ' + GetLastErrorText() + DescribeDeployments());

        // [THEN] The report was uploaded to the Company Information workspace
        Assert.AreEqual(
            WorkspaceId,
            PowerBITestSubscriber.GetLastTargetWorkspaceId(),
            'The report should be deployed to the Company Information workspace');

        // [THEN] The deployment record shows the workspace the report landed in
        PowerBIDeployment.Get(Enum::"Power BI Deployable Report"::"Test Report");
        Assert.AreEqual(WorkspaceId, PowerBIDeployment."Power BI Workspace Id", 'Deployment should record the workspace it was uploaded to');
    end;

    #endregion

    #region Helpers

    [ConfirmHandler]
    procedure ConfirmHandlerYes(Question: Text[1024]; var Reply: Boolean)
    begin
        Reply := true;
    end;

    local procedure SetupBase()
    var
        AzureADMgtSetup: Record "Azure AD Mgt. Setup";
        PowerBIReportUploads: Record "Power BI Report Uploads";
        PowerBIDeployment: Record "Power BI Deployment";
        PowerBIDeploymentState: Record "Power BI Deployment State";
        PowerBIContextSettings: Record "Power BI Context Settings";
        PowerBIDisplayedElement: Record "Power BI Displayed Element";
        PowerBICustomerReports: Record "Power BI Customer Reports";
        JobQueueEntry: Record "Job Queue Entry";
        EnvironmentInfoTestLibrary: Codeunit "Environment Info Test Library";
        EmptyWorkspaceId: Guid;
    begin
        EnvironmentInfoTestLibrary.SetTestabilitySoftwareAsAService(true);

        if UnbindSubscription(PowerBITestSubscriber) then;
        Clear(PowerBITestSubscriber);
        if BindSubscription(PowerBITestSubscriber) then;

        JobQueueEntry.SetRange("Object Type to Run", JobQueueEntry."Object Type to Run"::Codeunit);
        JobQueueEntry.SetRange("Object ID to Run", Codeunit::"Power BI Report Synchronizer");
        JobQueueEntry.DeleteAll();

        PowerBIReportUploads.DeleteAll();
        PowerBIContextSettings.DeleteAll();
        PowerBIDisplayedElement.DeleteAll();
        PowerBICustomerReports.DeleteAll();
        PowerBIDeploymentState.DeleteAll();
        PowerBIDeployment.DeleteAll();
        CleanupSystemBlob();

        if not AzureADMgtSetup.Get() then begin
            AzureADMgtSetup.Init();
            AzureADMgtSetup.Insert();
        end;

        AzureADMgtSetup."Auth Flow Codeunit ID" := 0;
        AzureADMgtSetup.Modify();

        SetCompanyInformationWorkspace(EmptyWorkspaceId, '');
    end;

    local procedure SetupSystemBlob()
    var
        PowerBIBlob: Record "Power BI Blob";
        PowerBIDefaultSelection: Record "Power BI Default Selection";
        OutStream: OutStream;
    begin
        CleanupSystemBlob();

        PowerBIBlob.Init();
        PowerBIBlob.Id := PowerBIBlobIdTxt;
        PowerBIBlob.Name := 'Test system blob';
        PowerBIBlob."Blob File".CreateOutStream(OutStream);
        OutStream.Write('Test PBIX content');
        PowerBIBlob.Insert();

        PowerBIDefaultSelection.Init();
        PowerBIDefaultSelection.Id := PowerBIBlobIdTxt;
        PowerBIDefaultSelection.Context := 'TestContext';
        PowerBIDefaultSelection.Selected := true;
        PowerBIDefaultSelection.Insert();
    end;

    local procedure CleanupSystemBlob()
    var
        PowerBIBlob: Record "Power BI Blob";
        PowerBIDefaultSelection: Record "Power BI Default Selection";
    begin
        PowerBIBlob.DeleteAll();
        PowerBIDefaultSelection.DeleteAll();
    end;

    local procedure SetupDeployableReport()
    var
        EmptyWorkspaceId: Guid;
    begin
        SetupDeployableReportInWorkspace(EmptyWorkspaceId, '');
    end;

    local procedure SetupDeployableReportInWorkspace(WorkspaceId: Guid; WorkspaceName: Text[200])
    var
        PowerBIDeployment: Record "Power BI Deployment";
    begin
        SetCompanyInformationWorkspace(WorkspaceId, WorkspaceName);

        PowerBIDeployment.Init();
        PowerBIDeployment."Report Id" := Enum::"Power BI Deployable Report"::"Test Report";
        PowerBIDeployment.Insert();
    end;

    local procedure CreateCompletedDeployment(ReportId: Enum "Power BI Deployable Report")
    var
        PowerBIDeployment: Record "Power BI Deployment";
    begin
        PowerBIDeployment.Init();
        PowerBIDeployment."Report Id" := ReportId;
        PowerBIDeployment.Insert();
        PowerBIDeployment.RecordStep(Enum::"Power BI Upload Status"::Completed);
    end;

    local procedure SetCompanyInformationWorkspace(WorkspaceId: Guid; WorkspaceName: Text[200])
    var
        CompanyInformation: Record "Company Information";
    begin
        if not CompanyInformation.Get() then begin
            CompanyInformation.Init();
            CompanyInformation.Insert();
        end;
        CompanyInformation."Power BI Workspace Id" := WorkspaceId;
        CompanyInformation."Power BI Workspace Name" := WorkspaceName;
        CompanyInformation.Modify();
    end;

    local procedure SetEvaluationCompany(IsEvaluation: Boolean)
    var
        Company: Record Company;
    begin
        Company.Get(CompanyName());
        Company."Evaluation Company" := IsEvaluation;
        Company.Modify();
    end;

    local procedure DescribeDeployments() Description: Text
    var
        PowerBIDeployment: Record "Power BI Deployment";
        PowerBIDeploymentState: Record "Power BI Deployment State";
        PowerBIReportUploads: Record "Power BI Report Uploads";
        PowerBICustomerReports: Record "Power BI Customer Reports";
        PowerBIBlob: Record "Power BI Blob";
        Ordinal: Integer;
    begin
        Description := StrSubstNo(' Now %1. Uploads %2, customer reports %3, blobs %4. Ordinals:', CurrentDateTime(), PowerBIReportUploads.Count(), PowerBICustomerReports.Count(), PowerBIBlob.Count());
        foreach Ordinal in Enum::"Power BI Deployable Report".Ordinals() do
            Description += StrSubstNo(' %1', Ordinal);
        if PowerBIDeployment.FindSet() then
            repeat
                Description += StrSubstNo('. Deployment %1 status %2 version %3 retry %4', PowerBIDeployment."Report Id".AsInteger(), PowerBIDeployment.GetUploadStatus(), PowerBIDeployment."Deployed Version", PowerBIDeployment."Retry After");
            until PowerBIDeployment.Next() = 0;
        if PowerBIDeploymentState.FindSet() then
            repeat
                Description += StrSubstNo('. State %1 report %2 status %3 reached %4 failed %5', PowerBIDeploymentState."Entry No.", PowerBIDeploymentState."Report Id".AsInteger(), PowerBIDeploymentState."Status Reached", PowerBIDeploymentState."Reached At", PowerBIDeploymentState."Failed At");
            until PowerBIDeploymentState.Next() = 0;
    end;

    local procedure RunSynchronizer(): Boolean
    var
        JobQueueEntry: Record "Job Queue Entry";
    begin
        JobQueueEntry.Init();
        JobQueueEntry."Object Type to Run" := JobQueueEntry."Object Type to Run"::Codeunit;
        JobQueueEntry."Object ID to Run" := Codeunit::"Power BI Report Synchronizer";
        JobQueueEntry."Parameter String" := 'TestContext';
        JobQueueEntry."Maximum No. of Attempts to Run" := 1;
        JobQueueEntry."No. of Attempts to Run" := 1;

        Commit();
        ClearLastError();
        exit(Codeunit.Run(Codeunit::"Power BI Report Synchronizer", JobQueueEntry));
    end;

    local procedure RunSynchronizerWithRetries(): Boolean
    var
        JobQueueEntry: Record "Job Queue Entry";
    begin
        JobQueueEntry.Init();
        JobQueueEntry."Object Type to Run" := JobQueueEntry."Object Type to Run"::Codeunit;
        JobQueueEntry."Object ID to Run" := Codeunit::"Power BI Report Synchronizer";
        JobQueueEntry."Parameter String" := 'TestContext';
        JobQueueEntry."Maximum No. of Attempts to Run" := 3;
        JobQueueEntry."No. of Attempts to Run" := 1;

        Commit();
        ClearLastError();
        exit(Codeunit.Run(Codeunit::"Power BI Report Synchronizer", JobQueueEntry));
    end;

    #endregion
}
