// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Test.ExpenseAgent;

using Microsoft.ExpenseAgent;

codeunit 148318 "Expense Capabilities API Test"
{
    Subtype = Test;
    TestHttpRequestPolicy = AllowAllOutboundRequests;
    TestType = IntegrationTest;
    RequiredTestIsolation = Disabled;
    TestPermissions = Disabled;

    trigger OnRun()
    begin
        // [FEATURE] [Expense Agent] [Capabilities] [API]
    end;

    var
        Assert: Codeunit Assert;
        LibraryExpenseAgent: Codeunit "Library - Expense Agent";
        LibraryGraphMgt: Codeunit "Library - Graph Mgt";
        LibraryTestInitialize: Codeunit "Library - Test Initialize";
        IsInitialized: Boolean;
        ServiceNameTok: Label 'expenseCapabilities', Locked = true;
        ActivityLogCapabilityNameTok: Label 'activityLog', Locked = true;
        ApprovalConversationCapabilityNameTok: Label 'approvalConversation', Locked = true;
        TravelRequestCapabilityNameTok: Label 'travelRequest', Locked = true;
        PerDiemTimeZonesCapabilityNameTok: Label 'perDiemTimeZones', Locked = true;

    [Test]
    procedure ActivityLogCapabilityEnabledViaAPI()
    var
        TargetURL: Text;
        ResponseText: Text;
    begin
        // [SCENARIO] The Activity Log capability is always advertised when the API is installed.
        Initialize();

        // [WHEN] The expenseCapabilities collection is fetched through the API.
        TargetURL := LibraryGraphMgt.CreateTargetURL('', Page::"Expense Capabilities API", ServiceNameTok);
        LibraryGraphMgt.GetFromWebServiceAndCheckResponseCode(ResponseText, TargetURL, 200);

        // [THEN] ActivityLog is present and enabled.
        Assert.IsTrue(
            ResponseContainsCapabilityState(ResponseText, ActivityLogCapabilityNameTok, true),
            'Response must contain an enabled activityLog capability row.');
        Assert.IsTrue(
            ResponseContainsCapabilityState(ResponseText, 'activeApproverRouting', true),
            'Response must contain an enabled activeApproverRouting capability row.');
        Assert.IsTrue(
            ResponseContainsCapabilityState(ResponseText, 'approvalsWithOutcome', true),
            'Response must contain an enabled approvalsWithOutcome capability row.');
        Assert.IsTrue(
            ResponseContainsCapabilityState(ResponseText, 'itemizationForPolicies', true),
            'Response must contain an enabled itemizationForPolicies capability row.');
        Assert.IsTrue(
            ResponseContainsCapabilityState(ResponseText, 'consumptionV2', true),
            'Response must contain an enabled consumptionV2 capability row.');
    end;

    [Test]
    procedure ApprovalConversationCapabilityEnabledViaAPI()
    var
        TargetURL: Text;
        ResponseText: Text;
    begin
        // [SCENARIO] Approval conversation is advertised when the supporting API actions are installed.
        Initialize();

        // [WHEN] The expenseCapabilities collection is fetched through the API.
        TargetURL := LibraryGraphMgt.CreateTargetURL('', Page::"Expense Capabilities API", ServiceNameTok);
        LibraryGraphMgt.GetFromWebServiceAndCheckResponseCode(ResponseText, TargetURL, 200);

        // [THEN] ApprovalConversation is present and enabled.
        Assert.IsTrue(
            ResponseContainsCapabilityState(ResponseText, ApprovalConversationCapabilityNameTok, true),
            'Response must contain an enabled approvalConversation capability row.');
    end;

    [Test]
    procedure TravelRequestCapabilityEnabledViaAPI()
    var
        TargetURL: Text;
        ResponseText: Text;
    begin
        // [SCENARIO] Travel requests are advertised when the supporting APIs are installed.
        Initialize();

        // [WHEN] The expenseCapabilities collection is fetched through the API.
        TargetURL := LibraryGraphMgt.CreateTargetURL('', Page::"Expense Capabilities API", ServiceNameTok);
        LibraryGraphMgt.GetFromWebServiceAndCheckResponseCode(ResponseText, TargetURL, 200);

        // [THEN] TravelRequest is present and enabled.
        Assert.IsTrue(
            ResponseContainsCapabilityState(ResponseText, TravelRequestCapabilityNameTok, true),
            'Response must contain an enabled travelRequest capability row.');
    end;

    [Test]
    procedure PerDiemTimeZonesCapabilityEnabledViaAPI()
    var
        TargetURL: Text;
        ResponseText: Text;
    begin
        // [SCENARIO] Per diem time zones are advertised when the APIs accept start and end time zones.
        // [GIVEN] The expense agent setup.
        Initialize();

        // [WHEN] The expenseCapabilities collection is fetched through the API.
        TargetURL := LibraryGraphMgt.CreateTargetURL('', Page::"Expense Capabilities API", ServiceNameTok);
        LibraryGraphMgt.GetFromWebServiceAndCheckResponseCode(ResponseText, TargetURL, 200);

        // [THEN] PerDiemTimeZones is present and enabled.
        Assert.IsTrue(
            ResponseContainsCapabilityState(ResponseText, PerDiemTimeZonesCapabilityNameTok, true),
            'Response must contain an enabled perDiemTimeZones capability row.');
    end;

    [Test]
    procedure CapabilitiesProjectsDisabledViaAPI()
    var
        ExpenseAgentSetup: Record "Expense Agent Setup";
        TargetURL: Text;
        ResponseText: Text;
    begin
        // [SCENARIO] When Expense Agent Setup has "Enable Project Fields" = false,
        //            the capabilities API exposes a 'projects' row with isEnabled = false.
        Initialize();
        LibraryExpenseAgent.BackupExpenseAgentSetup();

        // [GIVEN] Expense Agent Setup exists with Enable Project Fields = false.
        if not ExpenseAgentSetup.Get() then begin
            ExpenseAgentSetup.Init();
            ExpenseAgentSetup.Insert();
        end;
        ExpenseAgentSetup."Enable Project Fields" := false;
        ExpenseAgentSetup.Modify();
        Commit();

        // [WHEN] The expenseCapabilities collection is fetched through the API.
        TargetURL := LibraryGraphMgt.CreateTargetURL('', Page::"Expense Capabilities API", ServiceNameTok);
        LibraryGraphMgt.GetFromWebServiceAndCheckResponseCode(ResponseText, TargetURL, 200);

        // [THEN] The Projects capability is disabled.
        Assert.IsTrue(
            ResponseContainsCapabilityState(ResponseText, 'projects', false),
            'Response must contain a disabled projects capability row.');
        LibraryExpenseAgent.RestoreExpenseAgentSetup();
        Commit();
    end;

    [Test]
    procedure CapabilitiesConsolidatedProjectsFollowsProjectFieldsViaAPI()
    var
        ExpenseAgentSetup: Record "Expense Agent Setup";
        TargetURL: Text;
        ResponseText: Text;
    begin
        // [SCENARIO] The 'consolidatedAssignedProjects' capability is reported enabled when
        //            project fields are enabled (the web app uses it to detect the new endpoint).
        Initialize();
        LibraryExpenseAgent.BackupExpenseAgentSetup();

        if not ExpenseAgentSetup.Get() then begin
            ExpenseAgentSetup.Init();
            ExpenseAgentSetup.Insert();
        end;
        ExpenseAgentSetup."Enable Project Fields" := true;
        ExpenseAgentSetup."Allow VAT Reclaim" := true;
        // Enable Evaluate Policies too so the aiAssistedPolicyEvaluation capability is not reported
        // disabled, keeping the "no capability disabled" assertion below valid.
        ExpenseAgentSetup."Evaluate Policies" := true;
        ExpenseAgentSetup."Require Corporate Card" := false;
        ExpenseAgentSetup.Modify();
        Commit();

        TargetURL := LibraryGraphMgt.CreateTargetURL('', Page::"Expense Capabilities API", ServiceNameTok);
        LibraryGraphMgt.GetFromWebServiceAndCheckResponseCode(ResponseText, TargetURL, 200);

        // [THEN] Consolidated Projects is enabled, regardless of other capability states.
        Assert.IsTrue(
            ResponseContainsCapabilityState(ResponseText, 'consolidatedProjects', true),
            'Response must contain an enabled consolidatedProjects capability row.');
        Assert.IsTrue(
            ResponseContainsCapabilityState(ResponseText, 'aiAssistedPolicyEvaluation', true),
            'Response must contain an enabled aiAssistedPolicyEvaluation capability row.');
        // [THEN] CreditCardFeed advertises backend support even when card selection is optional.
        Assert.IsTrue(
            ResponseContainsCapabilityState(ResponseText, 'creditCardFeed', true),
            'Response must contain an enabled creditCardFeed capability row independently of mandatory card selection.');
        LibraryExpenseAgent.RestoreExpenseAgentSetup();
        Commit();
    end;

    [Test]
    procedure CapabilitiesPolicyEvaluationEnabled()
    var
        ExpenseAgentSetup: Record "Expense Agent Setup";
        ExpenseCapabilitiesProvider: Codeunit "Expense Capabilities Provider";
    begin
        // [SCENARIO] When Expense Agent Setup has "Evaluate Policies" = true,
        //            the aiAssistedPolicyEvaluation capability is reported enabled.
        // The web-service serialization of this row is covered by
        // CapabilitiesConsolidatedProjectsFollowsProjectFieldsViaAPI; this test targets the
        // derivation directly to keep the codeunit's web-service round-trips within the
        // container auth limit (see ExpenseProjectsAPITest for the same provider-level pattern).
        Initialize();

        // [GIVEN] Expense Agent Setup exists with Evaluate Policies = true.
        if not ExpenseAgentSetup.Get() then begin
            ExpenseAgentSetup.Init();
            ExpenseAgentSetup.Insert();
        end;
        ExpenseAgentSetup."Evaluate Policies" := true;
        ExpenseAgentSetup.Modify();

        // [THEN] The provider reports aiAssistedPolicyEvaluation as enabled.
        Assert.IsTrue(ExpenseCapabilitiesProvider.IsEnabled(Enum::"Expense Capability"::AiAssistedPolicyEvaluation),
            'aiAssistedPolicyEvaluation must be enabled when Evaluate Policies is true.');
    end;

    [Test]
    procedure CapabilitiesPolicyEvaluationDisabled()
    var
        ExpenseAgentSetup: Record "Expense Agent Setup";
        ExpenseCapabilitiesProvider: Codeunit "Expense Capabilities Provider";
    begin
        // [SCENARIO] When Expense Agent Setup has "Evaluate Policies" = false,
        //            the aiAssistedPolicyEvaluation capability is reported disabled.
        Initialize();

        // [GIVEN] Expense Agent Setup exists with Evaluate Policies = false.
        if not ExpenseAgentSetup.Get() then begin
            ExpenseAgentSetup.Init();
            ExpenseAgentSetup.Insert();
        end;
        ExpenseAgentSetup."Evaluate Policies" := false;
        ExpenseAgentSetup.Modify();

        // [THEN] The provider reports aiAssistedPolicyEvaluation as disabled.
        Assert.IsFalse(ExpenseCapabilitiesProvider.IsEnabled(Enum::"Expense Capability"::AiAssistedPolicyEvaluation),
            'aiAssistedPolicyEvaluation must be disabled when Evaluate Policies is false.');
    end;

    [Test]
    procedure CapabilitiesInterimApproverEnabled()
    var
        ExpenseAgentSetup: Record "Expense Agent Setup";
        ExpenseCapabilitiesProvider: Codeunit "Expense Capabilities Provider";
    begin
        // [SCENARIO] When Expense Agent Setup has "Allow Interim Approvers" = true,
        //            interimApprover is reported enabled.
        Initialize();
        LibraryExpenseAgent.BackupExpenseAgentSetup();

        // [GIVEN] Expense Agent Setup exists with Allow Interim Approvers = true.
        if not ExpenseAgentSetup.Get() then begin
            ExpenseAgentSetup.Init();
            ExpenseAgentSetup.Insert();
        end;
        ExpenseAgentSetup."Allow Interim Approvers" := true;
        ExpenseAgentSetup.Modify();

        // [THEN] Interim approvers are enabled.
        Assert.IsTrue(ExpenseCapabilitiesProvider.IsEnabled(Enum::"Expense Capability"::InterimApprover),
            'interimApprover must be enabled when Allow Interim Approvers is true.');
        Assert.IsTrue(ExpenseCapabilitiesProvider.IsEnabled(Enum::"Expense Capability"::ApprovalsWithOutcome),
            'approvalsWithOutcome must be enabled when Allow Interim Approvers is true.');
        LibraryExpenseAgent.RestoreExpenseAgentSetup();
        Commit();
    end;

    [Test]
    procedure CapabilitiesInterimApproverDisabled()
    var
        ExpenseAgentSetup: Record "Expense Agent Setup";
        ExpenseCapabilitiesProvider: Codeunit "Expense Capabilities Provider";
    begin
        // [SCENARIO] When Expense Agent Setup has "Allow Interim Approvers" = false,
        //            interimApprover is reported disabled.
        Initialize();
        LibraryExpenseAgent.BackupExpenseAgentSetup();

        // [GIVEN] Expense Agent Setup exists with Allow Interim Approvers = false.
        if not ExpenseAgentSetup.Get() then begin
            ExpenseAgentSetup.Init();
            ExpenseAgentSetup.Insert();
        end;
        ExpenseAgentSetup."Allow Interim Approvers" := false;
        ExpenseAgentSetup.Modify();

        // [THEN] Interim approvers are disabled.
        Assert.IsFalse(ExpenseCapabilitiesProvider.IsEnabled(Enum::"Expense Capability"::InterimApprover),
            'interimApprover must be disabled when Allow Interim Approvers is false.');
        Assert.IsTrue(ExpenseCapabilitiesProvider.IsEnabled(Enum::"Expense Capability"::ApprovalsWithOutcome),
            'approvalsWithOutcome must remain enabled when Allow Interim Approvers is false.');
        LibraryExpenseAgent.RestoreExpenseAgentSetup();
        Commit();
    end;

    [Test]
    procedure CapabilitiesReceiptComplianceEnabled()
    var
        ExpenseAgentSetup: Record "Expense Agent Setup";
        ExpenseCapabilitiesProvider: Codeunit "Expense Capabilities Provider";
    begin
        // [SCENARIO] Receipt compliance follows Allow No Receipt
        Initialize();
        LibraryExpenseAgent.BackupExpenseAgentSetup();

        // [GIVEN] Expense Agent Setup with Allow No Receipt = true
        if not ExpenseAgentSetup.Get() then begin
            ExpenseAgentSetup.Init();
            ExpenseAgentSetup.Insert();
        end;
        ExpenseAgentSetup."Allow No Receipt" := true;
        ExpenseAgentSetup.Modify();

        // [WHEN] Receipt compliance support is queried.
        // [THEN] receiptCompliance is enabled
        Assert.IsTrue(ExpenseCapabilitiesProvider.IsEnabled(Enum::"Expense Capability"::ReceiptCompliance),
            'receiptCompliance must be enabled when Allow No Receipt is true.');
        LibraryExpenseAgent.RestoreExpenseAgentSetup();
        Commit();
    end;

    [Test]
    procedure CapabilitiesReceiptComplianceDisabled()
    var
        ExpenseAgentSetup: Record "Expense Agent Setup";
        ExpenseCapabilitiesProvider: Codeunit "Expense Capabilities Provider";
    begin
        // [SCENARIO] Receipt compliance follows Allow No Receipt
        Initialize();
        LibraryExpenseAgent.BackupExpenseAgentSetup();

        // [GIVEN] Expense Agent Setup with Allow No Receipt = false
        if not ExpenseAgentSetup.Get() then begin
            ExpenseAgentSetup.Init();
            ExpenseAgentSetup.Insert();
        end;
        ExpenseAgentSetup."Allow No Receipt" := false;
        ExpenseAgentSetup.Modify();

        // [WHEN] Receipt compliance support is queried.
        // [THEN] receiptCompliance is disabled
        Assert.IsFalse(ExpenseCapabilitiesProvider.IsEnabled(Enum::"Expense Capability"::ReceiptCompliance),
            'receiptCompliance must be disabled when Allow No Receipt is false.');
        LibraryExpenseAgent.RestoreExpenseAgentSetup();
        Commit();
    end;

    [Test]
    procedure CapabilitiesActiveApproverRoutingEnabled()
    var
        ExpenseCapabilitiesProvider: Codeunit "Expense Capabilities Provider";
        IsEnabled: Boolean;
    begin
        // [SCENARIO] Active approver routing is always supported.

        // [GIVEN] The test environment is initialized.
        Initialize();

        // [WHEN] Active approver routing support is queried.
        IsEnabled := ExpenseCapabilitiesProvider.IsEnabled(Enum::"Expense Capability"::ActiveApproverRouting);

        // [THEN] The provider reports activeApproverRouting as enabled.
        Assert.IsTrue(IsEnabled, 'activeApproverRouting must always be enabled.');
    end;

    [Test]
    procedure CapabilitiesInterimApproverChangeFollowsSetup()
    var
        ExpenseAgentSetup: Record "Expense Agent Setup";
        ExpenseCapabilitiesProvider: Codeunit "Expense Capabilities Provider";
    begin
        // [SCENARIO 638116] The interimApproverChange capability is enabled only when the agent, "Allow Interim Approvers", and "Allow Change Interim Approver" are enabled.
        Initialize();

        // [GIVEN] Expense Agent Setup exists with the agent enabled, Allow Interim Approvers = true, and Allow Change Interim Approver = false.
        if not ExpenseAgentSetup.Get() then begin
            ExpenseAgentSetup.Init();
            ExpenseAgentSetup.Insert();
        end;
        ExpenseAgentSetup."Enable Agent" := true;
        ExpenseAgentSetup."Allow Interim Approvers" := true;
        ExpenseAgentSetup."Allow Change Interim Approver" := false;
        ExpenseAgentSetup.Modify();

        // [THEN] The provider reports interimApproverChange as disabled.
        Assert.IsFalse(ExpenseCapabilitiesProvider.IsEnabled(Enum::"Expense Capability"::InterimApproverChange),
            'interimApproverChange must be disabled when Allow Change Interim Approver is false.');

        // [WHEN] Allow Change Interim Approver is turned on.
        ExpenseAgentSetup."Allow Change Interim Approver" := true;
        ExpenseAgentSetup.Modify();

        // [THEN] The provider reports interimApproverChange as enabled.
        Assert.IsTrue(ExpenseCapabilitiesProvider.IsEnabled(Enum::"Expense Capability"::InterimApproverChange),
            'interimApproverChange must be enabled when the agent, Allow Interim Approvers, and Allow Change Interim Approver are enabled.');

        // [WHEN] Allow Interim Approvers is turned off.
        ExpenseAgentSetup."Allow Interim Approvers" := false;
        ExpenseAgentSetup.Modify();

        // [THEN] The provider reports interimApproverChange as disabled.
        Assert.IsFalse(ExpenseCapabilitiesProvider.IsEnabled(Enum::"Expense Capability"::InterimApproverChange),
            'interimApproverChange must be disabled when Allow Interim Approvers is false.');

        // [WHEN] Allow Interim Approvers is turned on again and the agent is disabled.
        ExpenseAgentSetup."Allow Interim Approvers" := true;
        ExpenseAgentSetup."Enable Agent" := false;
        ExpenseAgentSetup.Modify();

        // [THEN] The provider reports interimApproverChange as disabled.
        Assert.IsFalse(ExpenseCapabilitiesProvider.IsEnabled(Enum::"Expense Capability"::InterimApproverChange),
            'interimApproverChange must be disabled when the agent is disabled.');
    end;

    [Test]
    procedure CapabilitiesApprovalsFollowsSetup()
    var
        ExpenseAgentSetup: Record "Expense Agent Setup";
        ExpenseCapabilitiesProvider: Codeunit "Expense Capabilities Provider";
    begin
        // [SCENARIO 649594] The approvals capability is enabled only when Enable Approvals is turned on.
        Initialize();

        // [GIVEN] Expense Agent Setup exists with Enable Approvals = true.
        if not ExpenseAgentSetup.Get() then begin
            ExpenseAgentSetup.Init();
            ExpenseAgentSetup.Insert();
        end;
        ExpenseAgentSetup."Enable Approvals" := true;
        ExpenseAgentSetup.Modify();

        // [THEN] The provider reports approvals as enabled.
        Assert.IsTrue(ExpenseCapabilitiesProvider.IsEnabled(Enum::"Expense Capability"::Approvals),
            'approvals must be enabled when Enable Approvals is true.');

        // [WHEN] Enable Approvals is turned off.
        ExpenseAgentSetup."Enable Approvals" := false;
        ExpenseAgentSetup.Modify();

        // [THEN] The provider reports approvals as disabled.
        Assert.IsFalse(ExpenseCapabilitiesProvider.IsEnabled(Enum::"Expense Capability"::Approvals),
            'approvals must be disabled when Enable Approvals is false.');
    end;

    local procedure Initialize()
    begin
        LibraryExpenseAgent.RestoreExpenseAgentSetup();
        Commit();
        LibraryTestInitialize.OnTestInitialize(Codeunit::"Expense Capabilities API Test");
        if IsInitialized then
            exit;

        LibraryTestInitialize.OnBeforeTestSuiteInitialize(Codeunit::"Expense Capabilities API Test");
        IsInitialized := true;
        Commit();
        LibraryTestInitialize.OnAfterTestSuiteInitialize(Codeunit::"Expense Capabilities API Test");
    end;

    local procedure ResponseContainsCapabilityState(
        ResponseText: Text;
        CapabilityName: Text;
        ExpectedEnabled: Boolean
    ): Boolean
    var
        RootObject: JsonObject;
        CapabilityObject: JsonObject;
        ValueArray: JsonArray;
        CapabilityToken: JsonToken;
        PropertyToken: JsonToken;
        CapabilityIndex: Integer;
    begin
        RootObject.ReadFrom(ResponseText);
        if not RootObject.Get('value', PropertyToken) then
            exit(false);

        ValueArray := PropertyToken.AsArray();
        if ValueArray.Count() = 0 then
            exit(false);
        for CapabilityIndex := 0 to ValueArray.Count() - 1 do begin
            Clear(CapabilityToken);
            Clear(CapabilityObject);
            ValueArray.Get(CapabilityIndex, CapabilityToken);
            CapabilityObject := CapabilityToken.AsObject();
            Clear(PropertyToken);
            if CapabilityObject.Get('capabilityName', PropertyToken) then
                if LowerCase(PropertyToken.AsValue().AsText()) = LowerCase(CapabilityName) then begin
                    Clear(PropertyToken);
                    if not CapabilityObject.Get('isEnabled', PropertyToken) then
                        exit(false);
                    exit(PropertyToken.AsValue().AsBoolean() = ExpectedEnabled);
                end;
        end;

        exit(false);
    end;

}
