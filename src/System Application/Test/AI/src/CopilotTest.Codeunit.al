namespace System.Test.AI;

using System.AI;
using System.TestLibraries.AI;
using System.TestLibraries.Security.AccessControl;
using System.TestLibraries.Utilities;

// [FEATURE] [Copilot]
codeunit 132683 "Copilot Test"
{
    Subtype = Test;
    TestPermissions = Disabled;

    var
        CopilotCapability: Codeunit "Copilot Capability";
        CopilotTestLibrary: Codeunit "Copilot Test Library";
        LibraryAssert: Codeunit "Library Assert";
        LearnMoreUrlLbl: Label 'http://LearnMore.com', Locked = true;
        LearnMoreUrl2Lbl: Label 'http://LearnMore2.com', Locked = true;
        NotRegisteredErr: Label 'Copilot capability has not been registered by the module.';
        AlreadyRegisteredErr: Label 'Capability has already been registered.';
        InvalidBillingTypeErr: Label 'Invalid billing type for Copilot capability ''%1''', Comment = '%1 is the name of the Copilot Capability';
        ConsumptionIdMustBeSpecifiedErr: Label 'The consumption ID must be specified.';
        TrialIdMustBeSpecifiedErr: Label 'The trial ID must be specified.';
        QuotaLimitsMustBeNonNegativeErr: Label 'All trial quota limits must be non-negative.';
        NotAnAgentErr: Label 'The user with security ID %1 is not an agent.', Comment = '%1 = the user security ID';

    [Test]
    procedure TestRegisterCapability()
    var
        CopilotSettingsTestLibrary: Codeunit "Copilot Settings Test Library";
        CurrentModuleInfo: ModuleInfo;
    begin
        // [SCENARIO] Register a copilot capability

        // [GIVEN] Copilot capability is not registered
        Initialize();

        // [WHEN] RegisterCapability is called
        CopilotCapability.RegisterCapability(Enum::"Copilot Capability"::"Text Capability", LearnMoreUrlLbl);

        // [THEN] Copilot capability is registered
        LibraryAssert.IsTrue(CopilotSettingsTestLibrary.FindFirst(), 'Copilot capability should be registered');
        LibraryAssert.AreEqual(Enum::"Copilot Capability"::"Text Capability", CopilotSettingsTestLibrary.GetCapability(), 'Copilot capability is not "Text Capability"');

        // [THEN] Registered capability is associated with the current module
        NavApp.GetCurrentModuleInfo(CurrentModuleInfo);
        LibraryAssert.AreEqual(CurrentModuleInfo.Id(), CopilotSettingsTestLibrary.GetAppId(), 'App Id is different from the current module');

        // [THEN] Registered capability is in preview
        LibraryAssert.AreEqual(Enum::"Copilot Availability"::Preview, CopilotSettingsTestLibrary.GetAvailability(), 'Availability is not preview');
    end;

    [Test]
    procedure TestRegisterCapabilityAlreadyRegistered()
    var
        CopilotSettingsTestLibrary: Codeunit "Copilot Settings Test Library";
    begin
        // [SCENARIO] Register a copilot capability

        // [GIVEN] Copilot capability is not registered
        Initialize();

        // [WHEN] RegisterCapability is called
        CopilotCapability.RegisterCapability(Enum::"Copilot Capability"::"Text Capability", LearnMoreUrlLbl);
        LibraryAssert.IsFalse(CopilotSettingsTestLibrary.IsEmpty(), 'Copilot capability should be registered');

        // [WHEN] RegisterCapability is called again
        asserterror CopilotCapability.RegisterCapability(Enum::"Copilot Capability"::"Text Capability", LearnMoreUrlLbl);
        LibraryAssert.ExpectedError(AlreadyRegisteredErr);
    end;

    [Test]
    procedure TestRegisterCapabilityWithGAAvailability()
    var
        CopilotSettingsTestLibrary: Codeunit "Copilot Settings Test Library";
        CurrentModuleInfo: ModuleInfo;
    begin
        // [SCENARIO] Register a copilot capability with availability set to Generally Available

        // [GIVEN] Copilot capability is not registered
        Initialize();

        // [WHEN] RegisterCapability is called
        CopilotCapability.RegisterCapability(Enum::"Copilot Capability"::"Text Capability", Enum::"Copilot Availability"::"Generally Available", Enum::"Copilot Billing Type"::"Not Billed", LearnMoreUrlLbl);

        // [THEN] Copilot capability is registered
        LibraryAssert.IsTrue(CopilotSettingsTestLibrary.FindFirst(), 'Copilot capability should be registered');
        LibraryAssert.AreEqual(Enum::"Copilot Capability"::"Text Capability", CopilotSettingsTestLibrary.GetCapability(), 'Copilot capability is not "Text Capability"');

        // [THEN] Registered capability is associated with the current module
        NavApp.GetCurrentModuleInfo(CurrentModuleInfo);
        LibraryAssert.AreEqual(CurrentModuleInfo.Id(), CopilotSettingsTestLibrary.GetAppId(), 'App Id is different from the current module');

        // [THEN] Registered capability is generally available
        LibraryAssert.AreEqual(Enum::"Copilot Availability"::"Generally Available", CopilotSettingsTestLibrary.GetAvailability(), 'Availability is not Generally Available');
    end;

    [Test]
    procedure TestRegisterCapabilityWithInvalidBillingType()
    var
        ErrorMessage: Text;
    begin
        // [SCENARIO] Register a copilot capability with invalid billing type

        // [GIVEN] Copilot capability is not registered
        Initialize();

        // [WHEN] RegisterCapability is called
        asserterror CopilotCapability.RegisterCapability(Enum::"Copilot Capability"::"Text Capability", Enum::"Copilot Availability"::"Generally Available", Enum::"Copilot Billing Type"::Undefined, LearnMoreUrlLbl);

        // [THEN] Registered capability should throw an error
        ErrorMessage := StrSubstNo(InvalidBillingTypeErr, Enum::"Copilot Capability"::"Text Capability");
        LibraryAssert.ExpectedError(ErrorMessage);
    end;

    [Test]
    procedure TestModifyCapability()
    var
        CopilotSettingsTestLibrary: Codeunit "Copilot Settings Test Library";
    begin
        // [SCENARIO] Modify a copilot capability

        // [GIVEN] Copilot capability is registered
        Initialize();
        CopilotCapability.RegisterCapability(Enum::"Copilot Capability"::"Text Capability", LearnMoreUrlLbl);

        // [WHEN] ModifyCapability is called
        CopilotCapability.ModifyCapability(Enum::"Copilot Capability"::"Text Capability", Enum::"Copilot Availability"::"Generally Available", Enum::"Copilot Billing Type"::"Not Billed", LearnMoreUrl2Lbl);

        // [THEN] Copilot capability is modified
        CopilotSettingsTestLibrary.FindFirst();
        LibraryAssert.AreEqual(Enum::"Copilot Availability"::"Generally Available", CopilotSettingsTestLibrary.GetAvailability(), 'Availability is not Generally Available');
        LibraryAssert.AreEqual(LearnMoreUrl2Lbl, CopilotSettingsTestLibrary.GetLearnMoreUrl(), 'Learn More Url is not updated');
        LibraryAssert.AreEqual(Enum::"Copilot Status"::Active, CopilotSettingsTestLibrary.GetStatus(), 'Status is not Active');
        LibraryAssert.AreEqual(Enum::"Copilot Billing Type"::"Not Billed", CopilotSettingsTestLibrary.GetBillingType(), 'Billing Type is not Not Billed');
    end;

    [Test]
    procedure TestModifyCapabilityInactiveCapabilityToGA()
    var
        CopilotSettingsTestLibrary: Codeunit "Copilot Settings Test Library";
    begin
        // [SCENARIO] Modify a copilot capability

        // [GIVEN] Copilot capability is registered
        Initialize();
        CopilotCapability.RegisterCapability(Enum::"Copilot Capability"::"Text Capability", LearnMoreUrlLbl);
        CopilotTestLibrary.SetCopilotStatus(Enum::"Copilot Capability"::"Text Capability", GetModuleAppId(), Enum::"Copilot Status"::Inactive);

        CopilotSettingsTestLibrary.FindFirst();
        LibraryAssert.AreEqual(Enum::"Copilot Status"::Inactive, CopilotSettingsTestLibrary.GetStatus(), 'Status is not Inactive');

        // [WHEN] ModifyCapability is called
        CopilotCapability.ModifyCapability(Enum::"Copilot Capability"::"Text Capability", Enum::"Copilot Availability"::"Generally Available", Enum::"Copilot Billing Type"::"Not Billed", LearnMoreUrl2Lbl);

        // [THEN] Copilot capability is modified
        CopilotSettingsTestLibrary.FindFirst();
        LibraryAssert.AreEqual(Enum::"Copilot Availability"::"Generally Available", CopilotSettingsTestLibrary.GetAvailability(), 'Availability is not Generally Available');
        LibraryAssert.AreEqual(LearnMoreUrl2Lbl, CopilotSettingsTestLibrary.GetLearnMoreUrl(), 'Learn More Url is not updated');
        LibraryAssert.AreEqual(Enum::"Copilot Status"::Active, CopilotSettingsTestLibrary.GetStatus(), 'Status is not Active');
        LibraryAssert.AreEqual(Enum::"Copilot Billing Type"::"Not Billed", CopilotSettingsTestLibrary.GetBillingType(), 'Billing Type is not Not Billed');
    end;

    [Test]
    procedure TestModifyCapabilityWithInvalidBillingType()
    var
        CopilotSettingsTestLibrary: Codeunit "Copilot Settings Test Library";
        ErrorMessage: Text;
    begin
        // [SCENARIO] Modify a copilot capability

        // [GIVEN] Copilot capability is registered
        Initialize();
        //CopilotCapability.RegisterCapability(Enum::"Copilot Capability"::"Text Capability", LearnMoreUrlLbl);
        CopilotCapability.RegisterCapability(Enum::"Copilot Capability"::"Text Capability", Enum::"Copilot Availability"::Preview, Enum::"Copilot Billing Type"::"Not Billed", LearnMoreUrlLbl);
        // [WHEN] ModifyCapability is called
        asserterror CopilotCapability.ModifyCapability(Enum::"Copilot Capability"::"Text Capability", Enum::"Copilot Availability"::"Generally Available", Enum::"Copilot Billing Type"::Undefined, LearnMoreUrl2Lbl);
        ErrorMessage := StrSubstNo(InvalidBillingTypeErr, Enum::"Copilot Capability"::"Text Capability");
        LibraryAssert.ExpectedError(ErrorMessage);
        // Copilot capability is not modified
        CopilotSettingsTestLibrary.FindFirst();
        LibraryAssert.AreEqual(Enum::"Copilot Availability"::Preview, CopilotSettingsTestLibrary.GetAvailability(), 'Availability is updated to Generally Available');
        LibraryAssert.AreEqual(LearnMoreUrlLbl, CopilotSettingsTestLibrary.GetLearnMoreUrl(), 'Learn More Url is updated');
        LibraryAssert.AreEqual(Enum::"Copilot Status"::Active, CopilotSettingsTestLibrary.GetStatus(), 'Status is not Active');
    end;

    [Test]
    procedure TestUnregisterCapability()
    var
        CopilotSettingsTestLibrary: Codeunit "Copilot Settings Test Library";
    begin
        // [SCENARIO] Unregister a copilot capability

        // [GIVEN] Copilot capability is registered
        Initialize();
        CopilotCapability.RegisterCapability(Enum::"Copilot Capability"::"Text Capability", LearnMoreUrlLbl);

        // [THEN]
        LibraryAssert.IsFalse(CopilotSettingsTestLibrary.IsEmpty(), 'Copilot capability should be registered');

        // [WHEN] UnregisterCapability is called
        CopilotCapability.UnregisterCapability(Enum::"Copilot Capability"::"Text Capability");

        // [THEN] Copilot capability is unregistered
        LibraryAssert.IsTrue(CopilotSettingsTestLibrary.IsEmpty(), 'Copilot capability should be unregistered');
    end;

    [Test]
    procedure TestUnregisterCapabilityOfAnotherModule()
    var
        CopilotSettingsTestLibrary: Codeunit "Copilot Settings Test Library";
    begin
        // [SCENARIO] Try to unregister a copilot capability of another module

        // [GIVEN] Copilot capability is registered from another module
        Initialize();
        CopilotTestLibrary.RegisterCopilotCapability(Enum::"Copilot Capability"::"Text Capability");

        // [WHEN] UnregisterCapability is called
        asserterror CopilotCapability.UnregisterCapability(Enum::"Copilot Capability"::"Text Capability");

        // [THEN] Error is thrown
        LibraryAssert.ExpectedError(NotRegisteredErr);

        // [THEN] Copilot capability is still registered
        LibraryAssert.IsFalse(CopilotSettingsTestLibrary.IsEmpty(), 'Copilot capability should be registered');
    end;

    [Test]
    procedure TestIsCapabilityRegistered()
    begin
        // [SCENARIO] Check if a copilot capability is registered after registering

        // [GIVEN] Copilot capability is registered
        Initialize();
        CopilotCapability.RegisterCapability(Enum::"Copilot Capability"::"Text Capability", LearnMoreUrlLbl);

        // [WHEN] IsCapabilityRegistered is called
        // [THEN] True is returned
        LibraryAssert.IsTrue(CopilotCapability.IsCapabilityRegistered(Enum::"Copilot Capability"::"Text Capability"), 'Copilot capability should be registered');
    end;

    [Test]
    procedure TestIsCapabilityRegisteredOfCapabilityFromAnotherModule()
    var
        ModuleGuid: Guid;
    begin
        // [SCENARIO] Check if a copilot capability is registered after registering

        // [GIVEN] Copilot capability from another module is registered
        Initialize();
        CopilotTestLibrary.RegisterCopilotCapability(Enum::"Copilot Capability"::"Text Capability", ModuleGuid);

        // [WHEN] IsCapabilityRegistered is called
        // [THEN] False is returned
        LibraryAssert.IsFalse(CopilotCapability.IsCapabilityRegistered(Enum::"Copilot Capability"::"Text Capability"), 'Copilot capability should not be registered');

        // [WHEN] IsCapabilityRegistered is called with the module id of the system test library
        // [THEN] True is returned
        LibraryAssert.IsTrue(CopilotCapability.IsCapabilityRegistered(Enum::"Copilot Capability"::"Text Capability", ModuleGuid), 'Copilot capability should be registered');
    end;

    [Test]
    procedure TestIsCapabilityRegisteredWithoutRegistering()
    begin
        // [SCENARIO] Check if a copilot capability is registered without registering

        // [GIVEN] Copilot capability is not registered
        Initialize();

        // [WHEN] IsCapabilityRegistered is called
        // [THEN] False is returned
        LibraryAssert.IsFalse(CopilotCapability.IsCapabilityRegistered(Enum::"Copilot Capability"::"Text Capability"), 'Copilot capability should not be registered');
    end;

    [Test]
    procedure TestIsCapabilityActive()
    begin
        // [SCENARIO] Check if a copilot capability is active after registering

        // [GIVEN] Copilot capability is registered
        Initialize();
        CopilotCapability.RegisterCapability(Enum::"Copilot Capability"::"Text Capability", LearnMoreUrlLbl);

        // [WHEN] IsCapabilityActive is called
        // [THEN] True is returned
        LibraryAssert.IsTrue(CopilotCapability.IsCapabilityActive(Enum::"Copilot Capability"::"Text Capability"), 'Copilot capability should be enabled');
    end;

    [Test]
    procedure TestIsCapabilityActiveOnInactiveCapability()
    begin
        // [SCENARIO] Check if a copilot capability is active after setting to inactive

        // [GIVEN] Copilot capability is registered and status set to inactive
        Initialize();
        CopilotCapability.RegisterCapability(Enum::"Copilot Capability"::"Text Capability", LearnMoreUrlLbl);
        CopilotTestLibrary.SetCopilotStatus(Enum::"Copilot Capability"::"Text Capability", GetModuleAppId(), Enum::"Copilot Status"::Inactive);

        // [WHEN] IsCapabilityActive is called
        // [THEN] False is returned
        LibraryAssert.IsFalse(CopilotCapability.IsCapabilityActive(Enum::"Copilot Capability"::"Text Capability"), 'Copilot capability should not be enabled');
    end;

    [Test]
    procedure TestReportFeatureTrialQuotaWithEmptyConsumptionId()
    var
        CopilotFeatureTrial: Codeunit "Copilot Feature Trial";
        ConsumptionId: Guid;
    begin
        // [SCENARIO] Report feature trial quota with an empty consumption ID
        Initialize();
        CopilotCapability.RegisterCapability(Enum::"Copilot Capability"::"Text Capability", LearnMoreUrlLbl);

        // [WHEN] Feature trial quota is reported
        asserterror CopilotFeatureTrial.ReportNonRecurringFeatureTrialQuota(ConsumptionId, 'Trial', Enum::"Copilot Capability"::"Text Capability", 0, 0, 0, 0, '');

        // [THEN] An error is thrown
        LibraryAssert.ExpectedError(ConsumptionIdMustBeSpecifiedErr);
    end;

    [Test]
    procedure TestGetFeatureTrialQuotaWithBlankTrialId()
    var
        CopilotFeatureTrial: Codeunit "Copilot Feature Trial";
    begin
        // [SCENARIO] Get feature trial quota with a blank trial ID
        Initialize();
        CopilotCapability.RegisterCapability(Enum::"Copilot Capability"::"Text Capability", LearnMoreUrlLbl);

        // [WHEN] Feature trial quota is retrieved
        asserterror CopilotFeatureTrial.GetQuotaRemaining(' ', Enum::"Copilot Capability"::"Text Capability");

        // [THEN] An error is thrown
        LibraryAssert.ExpectedError(TrialIdMustBeSpecifiedErr);

        // [WHEN] Whether the feature trial has started is retrieved
        asserterror CopilotFeatureTrial.IsTrialStarted(' ', Enum::"Copilot Capability"::"Text Capability");

        // [THEN] An error is thrown
        LibraryAssert.ExpectedError(TrialIdMustBeSpecifiedErr);

        // [WHEN] Whether the feature trial has quota remaining is retrieved
        asserterror CopilotFeatureTrial.HasQuotaRemaining(' ', Enum::"Copilot Capability"::"Text Capability");

        // [THEN] An error is thrown
        LibraryAssert.ExpectedError(TrialIdMustBeSpecifiedErr);
    end;

    [Test]
    procedure TestReportFeatureTrialQuotaWithNegativeQuotaLimits()
    var
        CopilotFeatureTrial: Codeunit "Copilot Feature Trial";
        ConsumptionId: Guid;
    begin
        // [SCENARIO] Report feature trial quota with negative quota limits
        Initialize();
        CopilotCapability.RegisterCapability(Enum::"Copilot Capability"::"Text Capability", LearnMoreUrlLbl);
        ConsumptionId := CreateGuid();

        // [WHEN] Feature trial quota is reported with a negative paid production quota limit
        asserterror CopilotFeatureTrial.ReportMonthlyFeatureTrialQuota(ConsumptionId, 'Trial', Enum::"Copilot Capability"::"Text Capability", -1, 0, 0, 0, '');
        // [THEN] An error is thrown
        LibraryAssert.ExpectedError(QuotaLimitsMustBeNonNegativeErr);

        // [WHEN] Feature trial quota is reported with a negative paid sandbox quota limit
        asserterror CopilotFeatureTrial.ReportMonthlyFeatureTrialQuota(ConsumptionId, 'Trial', Enum::"Copilot Capability"::"Text Capability", 0, -1, 0, 0, '');
        // [THEN] An error is thrown
        LibraryAssert.ExpectedError(QuotaLimitsMustBeNonNegativeErr);

        // [WHEN] Feature trial quota is reported with a negative unpaid production quota limit
        asserterror CopilotFeatureTrial.ReportMonthlyFeatureTrialQuota(ConsumptionId, 'Trial', Enum::"Copilot Capability"::"Text Capability", 0, 0, -1, 0, '');
        // [THEN] An error is thrown
        LibraryAssert.ExpectedError(QuotaLimitsMustBeNonNegativeErr);

        // [WHEN] Feature trial quota is reported with a negative unpaid sandbox quota limit
        asserterror CopilotFeatureTrial.ReportMonthlyFeatureTrialQuota(ConsumptionId, 'Trial', Enum::"Copilot Capability"::"Text Capability", 0, 0, 0, -1, '');
        // [THEN] An error is thrown
        LibraryAssert.ExpectedError(QuotaLimitsMustBeNonNegativeErr);
    end;

    [Test]
    procedure ActiveV2QuotaDeniesWhenBothPipelinesDeny()
    begin
        // [SCENARIO] Active V2 denies consumption when both pipelines deny it.
        // [GIVEN] Both quota results deny consumption and V2 is active.
        // [WHEN] [THEN] The shared quota decision denies consumption.
        LibraryAssert.IsFalse(CopilotTestLibrary.SelectQuotaDecision(false, false, true), 'Both denials must deny consumption.');
    end;

    [Test]
    procedure InactiveV2QuotaDeniesWithoutLegacyAllowance()
    begin
        // [SCENARIO] Inactive V2 can't permit consumption when legacy quota denies it.
        // [GIVEN] Both allowances and V2 activation are false.
        // [WHEN] [THEN] The shared quota decision denies consumption.
        LibraryAssert.IsFalse(CopilotTestLibrary.SelectQuotaDecision(false, false, false), 'An inactive pipeline without legacy allowance must deny consumption.');
    end;

    [Test]
    procedure ActiveV2QuotaDenialOverridesLegacyAllowance()
    begin
        // [SCENARIO] No caller can bypass an active V2 denial using legacy quota.
        // [GIVEN] Legacy quota allows consumption and active V2 denies it.
        // [WHEN] [THEN] The shared quota decision denies consumption.
        LibraryAssert.IsFalse(CopilotTestLibrary.SelectQuotaDecision(true, false, true), 'Active V2 must override a conflicting legacy allowance.');
    end;

    [Test]
    procedure InactiveV2QuotaUsesLegacyAllowanceBeforeClean30()
    var
        ExpectedAllowance: Boolean;
    begin
        // [SCENARIO] An inactive V2 pipeline permits legacy fallback only while V1 is supported.
        // [GIVEN] Legacy quota allows consumption and V2 is inactive.
#if CLEAN30
        ExpectedAllowance := false;
#else
        ExpectedAllowance := true;
#endif
        // [WHEN] [THEN] The shared decision uses only a supported legacy allowance.
        LibraryAssert.AreEqual(ExpectedAllowance, CopilotTestLibrary.SelectQuotaDecision(true, false, false), 'CLEAN30 must exclude the legacy allowance.');
    end;

    [Test]
    procedure ActiveV2QuotaAllowanceOverridesLegacyDenial()
    begin
        // [SCENARIO] An active V2 allowance permits consumption when legacy quota denies it.
        // [GIVEN] V1 denies consumption and active V2 allows it.
        // [WHEN] [THEN] The shared quota decision permits consumption.
        LibraryAssert.IsTrue(CopilotTestLibrary.SelectQuotaDecision(false, true, true), 'An active V2 allowance must permit consumption.');
    end;

    [Test]
    procedure ActiveV2QuotaAllowsWhenBothPipelinesAllow()
    begin
        // [SCENARIO] Matching allowances permit consumption while V2 is active.
        // [GIVEN] Both quota results allow consumption and V2 is active.
        // [WHEN] [THEN] The shared quota decision permits consumption.
        LibraryAssert.IsTrue(CopilotTestLibrary.SelectQuotaDecision(true, true, true), 'Matching allowances must permit consumption.');
    end;

    [Test]
    procedure InactiveV2QuotaIgnoresV2AllowanceBeforeClean30()
    var
        ExpectedAllowance: Boolean;
    begin
        // [SCENARIO] An inactive V2 allowance doesn't replace the supported legacy decision.
        // [GIVEN] Both allowances are true but V2 is inactive.
#if CLEAN30
        ExpectedAllowance := false;
#else
        ExpectedAllowance := true;
#endif
        // [WHEN] [THEN] Legacy quota applies before CLEAN30; afterward consumption is denied.
        LibraryAssert.AreEqual(ExpectedAllowance, CopilotTestLibrary.SelectQuotaDecision(true, true, false), 'An inactive V2 allowance must not bypass CLEAN30.');
    end;

    [Test]
    procedure InactiveV2QuotaAllowanceDoesNotOverrideLegacyDenial()
    begin
        // [SCENARIO] An inactive V2 allowance can't override legacy denial.
        // [GIVEN] V1 denies consumption and V2 is inactive, regardless of its allowance value.
        // [WHEN] [THEN] The shared quota decision denies consumption.
        LibraryAssert.IsFalse(CopilotTestLibrary.SelectQuotaDecision(false, true, false), 'Inactive V2 must not supply the quota decision.');
    end;

    [Test]
    procedure TestCanAgentConsumeRejectsNonAgent()
    var
        CopilotQuota: Codeunit "Copilot Quota";
        UserSecurityId: Guid;
    begin
        // [SCENARIO] Checking the quota of a user that is not an agent fails with a clear error

        // [GIVEN] A user security ID that does not belong to an agent
        UserSecurityId := CreateGuid();

        // [WHEN] CanAgentConsume is called
        asserterror CopilotQuota.CanAgentConsume(UserSecurityId);

        // [THEN] An error is thrown
        LibraryAssert.ExpectedError(StrSubstNo(NotAnAgentErr, UserSecurityId));
    end;

    [Test]
    procedure TestCanAgentConsumeRejectsExistingNonAgentUser()
    var
        CopilotQuota: Codeunit "Copilot Quota";
        UserPermissionsLibrary: Codeunit "User Permissions Library";
        UserSecurityId: Guid;
    begin
        // [SCENARIO] Checking the quota of an existing user that is not an agent fails with a clear error

        // [GIVEN] An existing user that is not an agent
        UserSecurityId := UserPermissionsLibrary.CreateSuperUser('COPILOTQUOTANONAGENT');

        // [WHEN] CanAgentConsume is called
        asserterror CopilotQuota.CanAgentConsume(UserSecurityId);

        // [THEN] An error is thrown
        LibraryAssert.ExpectedError(StrSubstNo(NotAnAgentErr, UserSecurityId));
    end;

    local procedure Initialize()
    var
        CopilotSettingsTestLibrary: Codeunit "Copilot Settings Test Library";
    begin
        CopilotSettingsTestLibrary.DeleteAll();
    end;

    local procedure GetModuleAppId(): Guid
    var
        CurrentModuleInfo: ModuleInfo;
    begin
        NavApp.GetCurrentModuleInfo(CurrentModuleInfo);
        exit(CurrentModuleInfo.Id());
    end;
}