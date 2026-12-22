codeunit 139430 "Permission Test Verification"
{
    Subtype = Test;
    TestPermissions = NonRestrictive;

    trigger OnRun()
    begin
        // [FEATURE] [Permissions] [G/L Entry] [UT]
    end;

    var
        Assert: Codeunit Assert;
        LibraryLowerPermissions: Codeunit "Library - Lower Permissions";

    [Test]
    [Scope('OnPrem')]
    procedure VerifyPermissionTestEnabled()
    var
        GLEntry: Record "G/L Entry";
    begin
        // [GIVEN] Permission testing is enabled (by default O365 Full Access it applied)

        if GLEntry.FindLast() then
            GLEntry."Entry No." += 1;
        GLEntry.Init();

        // [WHEN] User tries to INSERT data into G/L Entry without indirect permissions
        // [THEN] An error is thrown that you do not have permissions to insert directly into the G/L entry table
        LibraryLowerPermissions.SetO365Full();

        asserterror GLEntry.Insert();
        Assert.ExpectedError('Sorry, the current permissions prevented the action. (TableData');
    end;

    [Test]
    [HandlerFunctions('AIConsumptionNotificationHandler')]
    [Scope('OnPrem')]
    procedure AIConsumptionViewAllowsPageAccess()
    var
        AIConsumptionSummary: Record "AI Consumption Summary";
        AIConsumptionLogEntry: Record "AI Consumption Log Entry";
        CopilotQuota: Codeunit "Copilot Quota";
        AIConsumption: TestPage "AI Consumption";
    begin
        // [SCENARIO] The real AI Consumption View permission set allows the overview without raw-ledger access.
        Assert.IsFalse(CopilotQuota.IsV2ConsumptionActive(), 'The test requires the previous AI consumption model.');
        LibraryLowerPermissions.SetExactPermissionSet('AI Consumption View');
        // Allow object execution without adding tabledata permissions.
        LibraryLowerPermissions.AddPermissionSet('All Objects');

        Assert.IsTrue(AIConsumptionSummary.ReadPermission(), 'AI Consumption View must grant summary read access.');
        Assert.IsFalse(AIConsumptionLogEntry.ReadPermission(), 'AI Consumption View must not grant raw-ledger read access.');

        AIConsumption.OpenView();
        AIConsumption.Close();
    end;

    [SendNotificationHandler]
    procedure AIConsumptionNotificationHandler(var Notification: Notification): Boolean
    begin
        Assert.ExpectedMessage('not active', Notification.Message());
    end;
}

