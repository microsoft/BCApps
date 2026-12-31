namespace System.Test.AI;

using System;
using System.AI;
using System.TestLibraries.AI;
using System.TestLibraries.Environment;
using System.TestLibraries.Security.AccessControl;
using System.TestLibraries.Utilities;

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
    procedure TestOtherAppsChatDisplayName()
    var
        CopilotSettingsTestLibrary: Codeunit "Copilot Settings Test Library";
        AppId: Guid;
        CapabilityDisplayName: Text;
    begin
        // [SCENARIO] Chat registered by another app keeps its enum caption.
        // [GIVEN] An application ID other than the System Application.
        AppId := CreateGuid();

        // [WHEN] The display name for that app's Chat capability is retrieved.
        CapabilityDisplayName := CopilotSettingsTestLibrary.GetCapabilityDisplayName(Enum::"Copilot Capability"::Chat, AppId);

        // [THEN] The original enum caption is returned.
        LibraryAssert.AreEqual(
            Format(Enum::"Copilot Capability"::Chat),
            CapabilityDisplayName,
            'Chat capabilities registered by other apps must not be renamed.');
    end;

    [Test]
    procedure TestOtherCapabilityDisplayName()
    var
        CopilotSettingsTestLibrary: Codeunit "Copilot Settings Test Library";
        Capability: Enum "Copilot Capability";
        CapabilityDisplayName: Text;
    begin
        // [SCENARIO] Other capabilities keep their enum captions.
        // [GIVEN] A capability other than Chat.
        Capability := Enum::"Copilot Capability"::"Text Capability";

        // [WHEN] Its display name is retrieved.
        CapabilityDisplayName := CopilotSettingsTestLibrary.GetCapabilityDisplayName(Capability, CreateGuid());

        // [THEN] The original enum caption is returned.
        LibraryAssert.AreEqual(
            Format(Capability),
            CapabilityDisplayName,
            'Other capabilities must keep their enum captions.');
    end;

    [Test]
    procedure TestSystemChatAvailabilityTracksGAGate()
    var
        CopilotSettingsTestLibrary: Codeunit "Copilot Settings Test Library";
        ExpectedAvailability: Enum "Copilot Availability";
        SystemAppId: Guid;
        LearnMoreUrl: Text;
    begin
        // [SCENARIO] Chat is promoted only with the GA gate enabled and is never downgraded.
        Initialize();
        ExpectedAvailability := GetExpectedChatAvailability();
        RegisterSystemCapabilities();
        LibraryAssert.IsTrue(CopilotSettingsTestLibrary.FindCapability(Enum::"Copilot Capability"::Chat), 'System Chat must be registered.');
        SystemAppId := CopilotSettingsTestLibrary.GetAppId();
        LearnMoreUrl := CopilotSettingsTestLibrary.GetLearnMoreUrl();
        LibraryAssert.AreEqual(ExpectedAvailability, CopilotSettingsTestLibrary.GetAvailability(), 'New Chat must follow the GA gate.');
        CopilotSettingsTestLibrary.SetAvailability(Enum::"Copilot Availability"::Preview);

        RegisterSystemCapabilities();
        CopilotSettingsTestLibrary.Get(Enum::"Copilot Capability"::Chat, SystemAppId);
        LibraryAssert.AreEqual(ExpectedAvailability, CopilotSettingsTestLibrary.GetAvailability(), 'Existing Chat must follow the GA gate.');
        LibraryAssert.AreEqual(Enum::"Copilot Status"::Active, CopilotSettingsTestLibrary.GetStatus(), 'Active Chat must stay active.');
        LibraryAssert.AreEqual(LearnMoreUrl, CopilotSettingsTestLibrary.GetLearnMoreUrl(), 'The registered URL must not change.');
        LibraryAssert.AreEqual(Enum::"Copilot Billing Type"::"Not Billed", CopilotSettingsTestLibrary.GetBillingType(), 'The billing type must not change.');

        CopilotSettingsTestLibrary.SetAvailability(Enum::"Copilot Availability"::"Generally Available");
        RegisterSystemCapabilities();
        CopilotSettingsTestLibrary.Get(Enum::"Copilot Capability"::Chat, SystemAppId);
        LibraryAssert.AreEqual(Enum::"Copilot Availability"::"Generally Available", CopilotSettingsTestLibrary.GetAvailability(), 'Existing GA Chat must not be downgraded regardless of the gate.');
    end;

    [Test]
    procedure TestSystemChatAvailabilityPreservesInactiveStatus()
    var
        CopilotSettingsTestLibrary: Codeunit "Copilot Settings Test Library";
        SystemAppId: Guid;
    begin
        // [SCENARIO] Neither an availability change nor repeated registration reactivates disabled Chat.
        Initialize();
        RegisterSystemCapabilities();
        LibraryAssert.IsTrue(CopilotSettingsTestLibrary.FindCapability(Enum::"Copilot Capability"::Chat), 'System Chat must be registered.');
        SystemAppId := CopilotSettingsTestLibrary.GetAppId();
        CopilotSettingsTestLibrary.SetAvailability(Enum::"Copilot Availability"::Preview);
        CopilotTestLibrary.SetCopilotStatus(Enum::"Copilot Capability"::Chat, SystemAppId, Enum::"Copilot Status"::Inactive);

        RegisterSystemCapabilities();
        CopilotSettingsTestLibrary.Get(Enum::"Copilot Capability"::Chat, SystemAppId);
        LibraryAssert.AreEqual(GetExpectedChatAvailability(), CopilotSettingsTestLibrary.GetAvailability(), 'Disabled Chat must follow the GA gate.');
        LibraryAssert.AreEqual(Enum::"Copilot Status"::Inactive, CopilotSettingsTestLibrary.GetStatus(), 'Changing availability must not reactivate Chat.');

        RegisterSystemCapabilities();
        CopilotSettingsTestLibrary.Get(Enum::"Copilot Capability"::Chat, SystemAppId);
        LibraryAssert.AreEqual(Enum::"Copilot Status"::Inactive, CopilotSettingsTestLibrary.GetStatus(), 'Repeated registration must not reactivate Chat.');
    end;

    [Test]
    procedure TestSystemChatAvailabilityDoesNotChangeOtherCapabilities()
    var
        CopilotSettingsTestLibrary: Codeunit "Copilot Settings Test Library";
        OtherChatAvailability: Enum "Copilot Availability";
        SystemAppId: Guid;
    begin
        // [SCENARIO] The Chat gate does not change other apps' Chat or other system capabilities.
        Initialize();
        RegisterSystemCapabilities();
        LibraryAssert.IsTrue(CopilotSettingsTestLibrary.FindCapability(Enum::"Copilot Capability"::Chat), 'System Chat must be registered.');
        SystemAppId := CopilotSettingsTestLibrary.GetAppId();
        SetOppositeChatAvailability(CopilotSettingsTestLibrary);
        CopilotTestLibrary.SetCopilotStatus(Enum::"Copilot Capability"::Autofill, SystemAppId, Enum::"Copilot Status"::Inactive);
        CopilotCapability.RegisterCapability(Enum::"Copilot Capability"::Chat, Enum::"Copilot Availability"::Preview, Enum::"Copilot Billing Type"::"Custom Billed", LearnMoreUrlLbl);
        CopilotSettingsTestLibrary.Get(Enum::"Copilot Capability"::Chat, GetModuleAppId());
        SetOppositeChatAvailability(CopilotSettingsTestLibrary);
        OtherChatAvailability := CopilotSettingsTestLibrary.GetAvailability();
        CopilotTestLibrary.SetCopilotStatus(Enum::"Copilot Capability"::Chat, GetModuleAppId(), Enum::"Copilot Status"::Inactive);

        RegisterSystemCapabilities();

        CopilotSettingsTestLibrary.Get(Enum::"Copilot Capability"::Chat, GetModuleAppId());
        LibraryAssert.AreEqual(OtherChatAvailability, CopilotSettingsTestLibrary.GetAvailability(), 'Other apps'' Chat availability must not change.');
        LibraryAssert.AreEqual(Enum::"Copilot Status"::Inactive, CopilotSettingsTestLibrary.GetStatus(), 'Other apps'' Chat must stay inactive.');
        LibraryAssert.AreEqual(Enum::"Copilot Billing Type"::"Custom Billed", CopilotSettingsTestLibrary.GetBillingType(), 'Other apps'' billing type must not change.');
        LibraryAssert.AreEqual(LearnMoreUrlLbl, CopilotSettingsTestLibrary.GetLearnMoreUrl(), 'Other apps'' URL must not change.');
        CopilotSettingsTestLibrary.Get(Enum::"Copilot Capability"::Autofill, SystemAppId);
        LibraryAssert.AreEqual(Enum::"Copilot Availability"::Preview, CopilotSettingsTestLibrary.GetAvailability(), 'Other system capabilities must remain in preview.');
        LibraryAssert.AreEqual(Enum::"Copilot Status"::Inactive, CopilotSettingsTestLibrary.GetStatus(), 'Other system capabilities must stay inactive.');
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

    local procedure RegisterSystemCapabilities()
    var
        CopilotSettingsTestLibrary: Codeunit "Copilot Settings Test Library";
        EnvironmentInfoTestLibrary: Codeunit "Environment Info Test Library";
    begin
        EnvironmentInfoTestLibrary.SetTestabilitySoftwareAsAService(true);
        CopilotSettingsTestLibrary.RegisterSystemCapabilities();
        EnvironmentInfoTestLibrary.SetTestabilitySoftwareAsAService(false);
    end;

    local procedure GetExpectedChatAvailability(): Enum "Copilot Availability"
    var
        ALCopilotFunctions: DotNet ALCopilotFunctions;
    begin
        if ALCopilotFunctions.IsMicrosoftCopilotGAEnabled() then
            exit(Enum::"Copilot Availability"::"Generally Available");

        exit(Enum::"Copilot Availability"::Preview);
    end;

    local procedure SetOppositeChatAvailability(var CopilotSettingsTestLibrary: Codeunit "Copilot Settings Test Library")
    begin
        if GetExpectedChatAvailability() = Enum::"Copilot Availability"::Preview then
            CopilotSettingsTestLibrary.SetAvailability(Enum::"Copilot Availability"::"Generally Available")
        else
            CopilotSettingsTestLibrary.SetAvailability(Enum::"Copilot Availability"::Preview);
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