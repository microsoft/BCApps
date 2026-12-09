namespace System.Test.AI;

using System.AI;
using System.TestLibraries.AI;
using System.TestLibraries.Utilities;

// [FEATURE] [Copilot]
codeunit 132683 "Copilot Test"
{
    Subtype = Test;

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
    procedure SessionQuotaDeniesWhenBothPipelinesDeny()
    var
        CopilotQuotaImpl: Codeunit "Copilot Quota Impl.";
    begin
        // [SCENARIO] Session quota denies consumption when neither pipeline permits it.
        // [GIVEN] Both quota results deny consumption and V2 is active.
        // [WHEN] [THEN] Selecting quota for the session denies consumption.
        LibraryAssert.IsFalse(CopilotQuotaImpl.SelectQuotaDecision(true, false, false, true), 'Both denials must deny session consumption.');
    end;

    [Test]
    procedure SessionQuotaDeniesWithoutQuotaResults()
    var
        CopilotQuotaImpl: Codeunit "Copilot Quota Impl.";
    begin
        // [SCENARIO] Missing quota snapshots leave the session denied.
        // [GIVEN] Both allowances and V2 activation retain their defaults after missing results.
        // [WHEN] [THEN] Selecting quota for the session denies consumption.
        LibraryAssert.IsFalse(CopilotQuotaImpl.SelectQuotaDecision(true, false, false, false), 'Missing quota snapshots must not permit session consumption.');
    end;

    [Test]
    procedure PrincipalQuotaDeniesWithoutQuotaResults()
    var
        CopilotQuotaImpl: Codeunit "Copilot Quota Impl.";
    begin
        // [SCENARIO] Missing quota snapshots leave an explicit principal denied.
        // [GIVEN] Both allowances and V2 activation retain their defaults after missing results.
        // [WHEN] [THEN] Selecting quota for the supplied principal denies consumption.
        LibraryAssert.IsFalse(CopilotQuotaImpl.SelectQuotaDecision(false, false, false, false), 'Missing quota snapshots must not permit principal consumption.');
    end;

    [Test]
    procedure SessionQuotaUsesLegacyAllowanceBeforeClean30()
    var
        CopilotQuotaImpl: Codeunit "Copilot Quota Impl.";
        ExpectedAllowance: Boolean;
    begin
        // [SCENARIO] A legacy allowance permits session consumption only while V1 is supported.
        // [GIVEN] V1 allows consumption and active V2 denies it.
#if CLEAN30
        ExpectedAllowance := false;
#else
        ExpectedAllowance := true;
#endif
        // [WHEN] [THEN] The session combines supported pipeline allowances.
        LibraryAssert.AreEqual(ExpectedAllowance, CopilotQuotaImpl.SelectQuotaDecision(true, true, false, true), 'CLEAN30 must exclude the legacy allowance.');
    end;

    [Test]
    procedure SessionQuotaUsesV2AllowanceWhenLegacyDenies()
    var
        CopilotQuotaImpl: Codeunit "Copilot Quota Impl.";
    begin
        // [SCENARIO] A V2 allowance permits session consumption when V1 denies it.
        // [GIVEN] V1 denies consumption and active V2 allows it.
        // [WHEN] [THEN] Selecting quota for the session permits consumption.
        LibraryAssert.IsTrue(CopilotQuotaImpl.SelectQuotaDecision(true, false, true, true), 'A V2 allowance must permit session consumption.');
    end;

    [Test]
    procedure SessionQuotaAllowsWhenBothPipelinesAllow()
    var
        CopilotQuotaImpl: Codeunit "Copilot Quota Impl.";
    begin
        // [SCENARIO] Matching allowances permit session consumption.
        // [GIVEN] Both quota results allow consumption and V2 is active.
        // [WHEN] [THEN] Selecting quota for the session permits consumption.
        LibraryAssert.IsTrue(CopilotQuotaImpl.SelectQuotaDecision(true, true, true, true), 'Matching allowances must permit consumption.');
    end;

    [Test]
    procedure PrincipalQuotaUsesActiveV2DenialOverLegacyAllowance()
    var
        CopilotQuotaImpl: Codeunit "Copilot Quota Impl.";
    begin
        // [SCENARIO] Explicit-principal quota doesn't bypass an active V2 denial using V1.
        // [GIVEN] V1 allows consumption and active V2 denies it.
        // [WHEN] [THEN] Selecting quota for the supplied principal denies consumption.
        LibraryAssert.IsFalse(CopilotQuotaImpl.SelectQuotaDecision(false, true, false, true), 'Active V2 must override a conflicting legacy allowance.');
    end;

    [Test]
    procedure PrincipalQuotaUsesActiveV2AllowanceOverLegacyDenial()
    var
        CopilotQuotaImpl: Codeunit "Copilot Quota Impl.";
    begin
        // [SCENARIO] Explicit-principal quota uses the active V2 allowance.
        // [GIVEN] V1 denies consumption and active V2 allows it.
        // [WHEN] [THEN] Selecting quota for the supplied principal permits consumption.
        LibraryAssert.IsTrue(CopilotQuotaImpl.SelectQuotaDecision(false, false, true, true), 'Active V2 must supply the principal quota decision.');
    end;

    [Test]
    procedure PrincipalQuotaFallsBackToLegacyBeforeClean30()
    var
        CopilotQuotaImpl: Codeunit "Copilot Quota Impl.";
        ExpectedAllowance: Boolean;
    begin
        // [SCENARIO] Explicit-principal quota falls back to V1 only while V1 is supported.
        // [GIVEN] V1 allows consumption and V2 is inactive.
#if CLEAN30
        ExpectedAllowance := false;
#else
        ExpectedAllowance := true;
#endif
        // [WHEN] [THEN] Legacy quota applies before CLEAN30; afterward consumption is denied.
        LibraryAssert.AreEqual(ExpectedAllowance, CopilotQuotaImpl.SelectQuotaDecision(false, true, false, false), 'Inactive V2 must use only a supported legacy allowance.');
    end;

    [Test]
    procedure PrincipalQuotaIgnoresInactiveV2Allowance()
    var
        CopilotQuotaImpl: Codeunit "Copilot Quota Impl.";
    begin
        // [SCENARIO] An inactive V2 result can't override legacy quota for an explicit principal.
        // [GIVEN] V1 denies consumption and V2 is inactive, regardless of its allowance value.
        // [WHEN] [THEN] Selecting quota for the supplied principal denies consumption.
        LibraryAssert.IsFalse(CopilotQuotaImpl.SelectQuotaDecision(false, false, true, false), 'Inactive V2 must not supply a principal quota decision.');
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