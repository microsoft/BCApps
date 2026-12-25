// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.eServices.EDocument.Test;

using Microsoft.eServices.EDocument;
using Microsoft.eServices.EDocument.Integration;
using Microsoft.eServices.EDocument.Processing.Import;
using Microsoft.eServices.EDocument.Service.Participant;
using Microsoft.Foundation.Company;
using Microsoft.Purchases.Document;
using Microsoft.Purchases.Vendor;
using System.Utilities;

codeunit 139799 "E-Doc. Helper Test"
{
    Subtype = Test;
    Access = Internal;
    TestPermissions = Disabled;

    var
        Assert: Codeunit "Assert";
        LibraryEDoc: Codeunit "Library - E-Document";
        LibraryLowerPermission: Codeunit "Library - Lower Permissions";
        LibrarySetupStorage: Codeunit "Library - Setup Storage";
        IsInitialized: Boolean;
        MultipleVendorsWithRegistrationNoErr: Label 'Multiple vendors match the registration number on the electronic document.';
        InvalidCompanyGLNErr: Label 'The customer''s GLN %1 on the electronic document does not match the GLN in the Company Information window.', Comment = '%1 = GLN';
        InvalidCompanyVATErr: Label 'The customer''s VAT registration number %1 on the electronic document does not match the VAT Registration No. in the Company Information window.', Comment = '%1 = VAT registration number';
        InvalidCompanyRegistrationErr: Label 'The receiving company registration number does not match Company Information.';
        InvalidCompanyNameErr: Label 'The customer name ''%1'' on the electronic document does not match the name in the Company Information window.', Comment = '%1 = company name';
        InvalidCompanyAddressErr: Label 'The customer''s address ''%1'' on the electronic document does not match the Address in the Company Information window.', Comment = '%1 = company address';
        MissingCompanyIdentifiersErr: Label 'You must fill either GLN or VAT Registration No. in the Company Information window.';
        UnexpectedReceivingErr: Label 'Unexpected receiving company error: %1', Comment = '%1 = error message';

    trigger OnRun()
    begin
        // [FEATURE] [E-Document]
    end;


    [Test]
    procedure ValidateLineDiscountTest()
    var
        EDocument: Record "E-Document";
        TempPurchaseLine: Record "Purchase Line" temporary;
        EDocumentImportHelper: Codeunit "E-Document Import Helper";
        RecordRef: RecordRef;
    begin
        TempPurchaseLine."Direct Unit Cost" := 0.99;
        TempPurchaseLine.Amount := 0.88 * 5;
        TempPurchaseLine.Quantity := 5;

        RecordRef.GetTable(TempPurchaseLine);
        EDocumentImportHelper.ValidateLineDiscount(EDocument, RecordRef);
        RecordRef.SetTable(TempPurchaseLine);
        Assert.AreEqual(TempPurchaseLine."Line Discount Amount", 0.55, 'Line Discount Amount does not equal');
    end;


    [Test]
    procedure ValidateDonotFindVendor()
    var
        EDocumentImportHelper: Codeunit "E-Document Import Helper";
        VendorNo: Code[20];
    begin
        VendorNo := EDocumentImportHelper.FindVendor('', '', '');
        Assert.IsTrue(VendorNo = '', 'Vendor No. should be empty');
    end;

    [Test]
    procedure FindVendorByRegistrationNo()
    var
        Vendor: Record Vendor;
        EDocumentImportHelper: Codeunit "E-Document Import Helper";
        LibraryUtility: Codeunit "Library - Utility";
        RegistrationNo: Text[20];
    begin
        // [FEATURE] [AI test]
        // [SCENARIO 646793] A vendor can be resolved by Registration No. when other identifiers are unavailable.
        RegistrationNo := CopyStr(LibraryUtility.GenerateGUID(), 1, MaxStrLen(RegistrationNo));
        CreateVendorForLookup(Vendor);
        Vendor."Use Reg. No. in E-Document" := true;
        Vendor."Registration Number" := RegistrationNo;
        Vendor.Modify();

        Assert.AreEqual(Vendor."No.", EDocumentImportHelper.FindVendor('', '', '', RegistrationNo), 'Vendor should be matched by Registration No.');
    end;

    [Test]
    procedure DoesNotFindVendorByRegistrationNoWithoutSetup()
    var
        Vendor: Record Vendor;
        EDocumentImportHelper: Codeunit "E-Document Import Helper";
        LibraryUtility: Codeunit "Library - Utility";
        RegistrationNo: Text[20];
    begin
        // [FEATURE] [AI test]
        // [SCENARIO 646793] Registration No. matching requires explicit vendor setup.
        RegistrationNo := CopyStr(LibraryUtility.GenerateGUID(), 1, MaxStrLen(RegistrationNo));
        CreateVendorForLookup(Vendor);
        Vendor."Registration Number" := RegistrationNo;
        Vendor.Modify();

        Assert.AreEqual('', EDocumentImportHelper.FindVendor('', '', '', RegistrationNo), 'Vendor should not be matched by Registration No. without setup.');
    end;

    [Test]
    procedure ErrorsWhenMultipleVendorsMatchByRegistrationNo()
    var
        Vendor: array[2] of Record Vendor;
        EDocumentImportHelper: Codeunit "E-Document Import Helper";
        LibraryUtility: Codeunit "Library - Utility";
        RegistrationNo: Text[20];
    begin
        // [FEATURE] [AI test]
        // [SCENARIO 646793] Vendor matching fails when a registration number identifies multiple vendors.
        RegistrationNo := CopyStr(LibraryUtility.GenerateGUID(), 1, MaxStrLen(RegistrationNo));
        CreateVendorForLookup(Vendor[1]);
        Vendor[1]."Use Reg. No. in E-Document" := true;
        Vendor[1]."Registration Number" := RegistrationNo;
        Vendor[1].Modify();
        CreateVendorForLookup(Vendor[2]);
        Vendor[2]."Use Reg. No. in E-Document" := true;
        Vendor[2]."Registration Number" := RegistrationNo;
        Vendor[2].Modify();

        asserterror EDocumentImportHelper.FindVendor('', '', '', RegistrationNo);

        Assert.ExpectedError(MultipleVendorsWithRegistrationNoErr);
        Assert.ExpectedErrorCode('Dialog');
    end;

    [Test]
    procedure ValidateReceivingCompanyInfoWithMatchingServiceParticipant()
    var
        EDocument: Record "E-Document";
        EDocService: Record "E-Document Service";
        ServiceParticipant: Record "Service Participant";
        EDocumentImportHelper: Codeunit "E-Document Import Helper";
        EDocErrorHelper: Codeunit "E-Document Error Helper";
        TestParticipantId: Text[200];
    begin
        LibraryLowerPermission.SetOutsideO365Scope();
        // [SCENARIO] Validation should succeed when a matching Company Service Participant exists
        // [GIVEN] An E-Document with a Receiving Company Id
        TestParticipantId := '0208:1234567890';
        EDocument.Init();
        EDocument."Entry No" := 0;
        EDocument."Receiving Company Id" := TestParticipantId;
        EDocument."Receiving Company GLN" := '';
        EDocument."Receiving Company VAT Reg. No." := '';
        EDocument.Insert(true);

        // [GIVEN] An E-Document Service
        LibraryEDoc.CreateTestReceiveServiceForEDoc(EDocService, Enum::"Service Integration"::"Mock");

        // [GIVEN] A matching Company Service Participant
        ServiceParticipant.Init();
        ServiceParticipant.Service := EDocService.Code;
        ServiceParticipant."Participant Type" := ServiceParticipant."Participant Type"::Company;
        ServiceParticipant.Participant := '';
        ServiceParticipant."Participant Identifier" := TestParticipantId;
        ServiceParticipant.Insert(true);

        // [WHEN] Validating receiving company info
        EDocumentImportHelper.ValidateReceivingCompanyInfo(EDocument, EDocService);

        // [THEN] No errors should be logged (validation should exit early due to Service Participant match)
        Assert.IsFalse(EDocErrorHelper.HasErrors(EDocument), 'No errors should be logged when Service Participant matches');

        // Cleanup
        ServiceParticipant.Delete();
        EDocument.Delete();
    end;

    [Test]
    procedure OpenDraftPageForOutgoingEDocumentOpensEDocumentCard()
    var
        EDocument: Record "E-Document";
        EDocService: Record "E-Document Service";
        EDocumentHelper: Codeunit "E-Document Helper";
        EDocumentPage: TestPage "E-Document";
    begin
        // [SCENARIO] Drilling into an outgoing E-Document should open the E-Document card, regardless of the
        // configured Import Process, since outgoing documents have no draft staging data.
        LibraryLowerPermission.SetOutsideO365Scope();

        // [GIVEN] An E-Document Service using the "Version 2.0" import process
        EDocService.Get(LibraryEDoc.CreateService(Enum::"E-Document Format"::Mock, Enum::"Service Integration"::"Mock", Enum::"E-Document Import Process"::"Version 2.0"));

        // [GIVEN] An outgoing E-Document linked to that service
        EDocument.Init();
        EDocument.Direction := EDocument.Direction::Outgoing;
        EDocument.Service := EDocService.Code;
        EDocument.Insert(true);

        // [WHEN] Opening the draft page for the outgoing E-Document
        EDocumentPage.Trap();
        EDocumentHelper.OpenDraftPage(EDocument);

        // [THEN] The E-Document card is opened, not the E-Document Purchase Draft page
        Assert.AreEqual(Format(EDocument.Direction::Outgoing), EDocumentPage.Direction.Value(), 'Expected the E-Document card to open for the outgoing E-Document.');

        // Cleanup
        EDocumentPage.Close();
        EDocument.Delete();
    end;

    [Test]
    procedure ValidateReceivingCompanyInfoFallsBackToVATWhenNoServiceParticipant()
    var
        EDocument: Record "E-Document";
        EDocService: Record "E-Document Service";
        CompanyInformation: Record "Company Information";
        EDocumentImportHelper: Codeunit "E-Document Import Helper";
        EDocErrorHelper: Codeunit "E-Document Error Helper";
    begin
        LibraryLowerPermission.SetOutsideO365Scope();
        // [SCENARIO] Validation should fall back to VAT/GLN matching when no Service Participant exists
        // [GIVEN] An E-Document with a Receiving Company Id that doesn't match any Service Participant
        // [GIVEN] But has matching VAT Registration No.
        CompanyInformation.Get();

        EDocument.Init();
        EDocument."Entry No" := 0;
        EDocument."Receiving Company Id" := '0208:NOMATCH';
        EDocument."Receiving Company VAT Reg. No." := CompanyInformation."VAT Registration No.";
        EDocument."Receiving Company GLN" := '';
        EDocument.Insert(true);

        // [GIVEN] An E-Document Service with no matching Company Service Participant
        LibraryEDoc.CreateTestReceiveServiceForEDoc(EDocService, Enum::"Service Integration"::"Mock");

        // [WHEN] Validating receiving company info
        EDocumentImportHelper.ValidateReceivingCompanyInfo(EDocument, EDocService);

        // [THEN] No errors should be logged (validation should succeed via VAT matching)
        Assert.IsFalse(EDocErrorHelper.HasErrors(EDocument), 'No errors should be logged when VAT Registration No. matches');

        // Cleanup
        EDocument.Delete();
    end;

    [Test]
    procedure ValidateReceivingCompanyInfoIgnoresGLNWhenUseGLNIsDisabled()
    var
        EDocument: Record "E-Document";
        CompanyInformation: Record "Company Information";
        EDocumentImportHelper: Codeunit "E-Document Import Helper";
        EDocErrorHelper: Codeunit "E-Document Error Helper";
        LibraryUtility: Codeunit "Library - Utility";
    begin
        LibraryLowerPermission.SetOutsideO365Scope();
        // [SCENARIO 650323] GLN is not validated when "Use GLN in Electronic Documents" is disabled in Company Information
        
        // [GIVEN] Company Information with GLN filled, VAT Registration No. filled and "Use GLN in Electronic Documents" = false
        CompanyInformation.Get();
        CompanyInformation.GLN := CopyStr(LibraryUtility.GenerateRandomNumericText(MaxStrLen(CompanyInformation.GLN)), 1, MaxStrLen(CompanyInformation.GLN));
        CompanyInformation."VAT Registration No." := CopyStr(LibraryUtility.GenerateRandomNumericText(MaxStrLen(CompanyInformation."VAT Registration No.")), 1, MaxStrLen(CompanyInformation."VAT Registration No."));
        CompanyInformation."Use GLN in Electronic Document" := false;
        CompanyInformation.Modify();

        // [GIVEN] An incoming E-Document with matching VAT Registration No. and no GLN
        EDocument.Init();
        EDocument."Entry No" := 0;
        EDocument."Receiving Company VAT Reg. No." := CompanyInformation."VAT Registration No.";
        EDocument."Receiving Company GLN" := '';
        EDocument.Insert(true);

        // [WHEN] Validating receiving company info
        EDocumentImportHelper.ValidateReceivingCompanyInfo(EDocument);

        // [THEN] No GLN mismatch error is logged
        Assert.IsFalse(EDocErrorHelper.HasErrors(EDocument), 'GLN must not be validated when "Use GLN in Electronic Documents" is disabled');

        // Cleanup
        EDocument.Delete();
    end;

    [Test]
    procedure ValidateReceivingCompanyInfoChecksGLNWhenUseGLNIsEnabled()
    var
        EDocument: Record "E-Document";
        CompanyInformation: Record "Company Information";
        EDocumentImportHelper: Codeunit "E-Document Import Helper";
        EDocErrorHelper: Codeunit "E-Document Error Helper";
        LibraryUtility: Codeunit "Library - Utility";
    begin
        LibraryLowerPermission.SetOutsideO365Scope();
        // [SCENARIO 650323] GLN is validated when "Use GLN in Electronic Documents" is enabled in Company Information
        
        // [GIVEN] Company Information with GLN filled, VAT Registration No. filled and "Use GLN in Electronic Documents" = true
        CompanyInformation.Get();
        CompanyInformation.GLN := CopyStr(LibraryUtility.GenerateRandomNumericText(MaxStrLen(CompanyInformation.GLN)), 1, MaxStrLen(CompanyInformation.GLN));
        CompanyInformation."VAT Registration No." := CopyStr(LibraryUtility.GenerateRandomNumericText(MaxStrLen(CompanyInformation."VAT Registration No.")), 1, MaxStrLen(CompanyInformation."VAT Registration No."));
        CompanyInformation."Use GLN in Electronic Document" := true;
        CompanyInformation.Modify();

        // [GIVEN] An incoming E-Document with matching VAT Registration No. and no GLN
        EDocument.Init();
        EDocument."Entry No" := 0;
        EDocument."Receiving Company VAT Reg. No." := CompanyInformation."VAT Registration No.";
        EDocument."Receiving Company GLN" := '';
        EDocument.Insert(true);

        // [WHEN] Validating receiving company info
        EDocumentImportHelper.ValidateReceivingCompanyInfo(EDocument);

        // [THEN] GLN mismatch error is logged
        Assert.IsTrue(EDocErrorHelper.HasErrors(EDocument), 'GLN mismatch must be reported when "Use GLN in Electronic Documents" is enabled');

        // Cleanup
        EDocument.Delete();
    end;

    [Test]
    procedure DisabledGLNAcceptsMissingDocumentGLN()
    var
        CompanyInformation: Record "Company Information";
        EDocument: Record "E-Document";
        EDocumentImportHelper: Codeunit "E-Document Import Helper";
    begin
        // [FEATURE] [AI test 0.3] [E-Document]
        // [SCENARIO] A disabled company GLN does not reject an absent document GLN when VAT matches.
        Initialize();

        // [GIVEN] Company "C" disables GLN and document "D" supplies only matching VAT.
        CreateReceivingCompany(CompanyInformation, false, '1234567890128', 'VAT123');
        CreateReceivingDocument(EDocument, CompanyInformation, '', 'VAT123');

        // [WHEN] The recipient is validated.
        EDocumentImportHelper.ValidateReceivingCompanyInfo(EDocument);

        // [THEN] No recipient error is logged and GLNs are unchanged.
        VerifyNoReceivingErrors(EDocument);
        VerifyReceivingGLNsUnchanged(CompanyInformation, EDocument, '');
    end;

    [Test]
    procedure DisabledGLNAcceptsMismatchWithoutServiceParticipant()
    var
        CompanyInformation: Record "Company Information";
        EDocument: Record "E-Document";
        EDocService: Record "E-Document Service";
        EDocumentImportHelper: Codeunit "E-Document Import Helper";
    begin
        // [FEATURE] [AI test 0.3] [E-Document]
        // [SCENARIO] Service-aware validation ignores disabled GLNs when no participant matches.
        Initialize();

        // [GIVEN] Company "C" and document "D" have different GLNs but matching VAT and no participant ID.
        CreateReceivingCompany(CompanyInformation, false, '1234567890128', 'VAT123');
        CreateReceivingDocument(EDocument, CompanyInformation, '9876543210982', 'VAT123');
        LibraryEDoc.CreateTestReceiveServiceForEDoc(EDocService, Enum::"Service Integration"::"Mock");

        // [WHEN] The recipient is validated through the service-aware overload.
        EDocumentImportHelper.ValidateReceivingCompanyInfo(EDocument, EDocService);

        // [THEN] VAT matching succeeds without changing either GLN.
        VerifyNoReceivingErrors(EDocument);
        VerifyReceivingGLNsUnchanged(CompanyInformation, EDocument, '9876543210982');
    end;

    [Test]
    procedure EnabledGLNRejectsMismatch()
    var
        CompanyInformation: Record "Company Information";
        EDocument: Record "E-Document";
        EDocumentImportHelper: Codeunit "E-Document Import Helper";
    begin
        // [FEATURE] [AI test 0.3] [E-Document]
        // [SCENARIO] Enabled GLN comparison rejects different GLNs even when VAT matches.
        Initialize();

        // [GIVEN] Company "C" enables GLN and document "D" has a different GLN.
        CreateReceivingCompany(CompanyInformation, true, '1234567890128', 'VAT123');
        CreateReceivingDocument(EDocument, CompanyInformation, '9876543210982', 'VAT123');

        // [WHEN] The recipient is validated.
        EDocumentImportHelper.ValidateReceivingCompanyInfo(EDocument);

        // [THEN] Only the GLN mismatch is logged for document "D".
        VerifyReceivingError(EDocument, CompanyInformation.FieldNo(GLN), StrSubstNo(InvalidCompanyGLNErr, EDocument."Receiving Company GLN"));
        VerifyReceivingGLNsUnchanged(CompanyInformation, EDocument, '9876543210982');
    end;

    [Test]
    procedure EnabledGLNRejectsMissingDocumentGLN()
    var
        CompanyInformation: Record "Company Information";
        EDocument: Record "E-Document";
        EDocumentImportHelper: Codeunit "E-Document Import Helper";
    begin
        // [FEATURE] [AI test 0.3] [E-Document]
        // [SCENARIO] Enabled GLN comparison still requires the document GLN when VAT is supplied.
        Initialize();

        // [GIVEN] Company "C" enables GLN but document "D" supplies only matching VAT.
        CreateReceivingCompany(CompanyInformation, true, '1234567890128', 'VAT123');
        CreateReceivingDocument(EDocument, CompanyInformation, '', 'VAT123');

        // [WHEN] The recipient is validated.
        EDocumentImportHelper.ValidateReceivingCompanyInfo(EDocument);

        // [THEN] Only the missing document GLN mismatch is logged.
        VerifyReceivingError(EDocument, CompanyInformation.FieldNo(GLN), StrSubstNo(InvalidCompanyGLNErr, ''));
        VerifyReceivingGLNsUnchanged(CompanyInformation, EDocument, '');
    end;

    [Test]
    procedure EnabledGLNAcceptsMatch()
    var
        CompanyInformation: Record "Company Information";
        EDocument: Record "E-Document";
        EDocumentImportHelper: Codeunit "E-Document Import Helper";
    begin
        // [FEATURE] [AI test 0.3] [E-Document]
        // [SCENARIO] Enabled GLN comparison accepts matching GLNs.
        Initialize();

        // [GIVEN] Company "C" and document "D" have matching GLNs and VAT.
        CreateReceivingCompany(CompanyInformation, true, '1234567890128', 'VAT123');
        CreateReceivingDocument(EDocument, CompanyInformation, CompanyInformation.GLN, 'VAT123');

        // [WHEN] The recipient is validated.
        EDocumentImportHelper.ValidateReceivingCompanyInfo(EDocument);

        // [THEN] No recipient error is logged and GLNs are unchanged.
        VerifyNoReceivingErrors(EDocument);
        VerifyReceivingGLNsUnchanged(CompanyInformation, EDocument, '1234567890128');
    end;

    [Test]
    procedure DisabledGLNStillRejectsVATMismatch()
    var
        CompanyInformation: Record "Company Information";
        EDocument: Record "E-Document";
        EDocumentImportHelper: Codeunit "E-Document Import Helper";
    begin
        // [FEATURE] [AI test 0.3] [E-Document]
        // [SCENARIO] Disabling GLN does not suppress VAT validation.
        Initialize();

        // [GIVEN] Company "C" disables GLN and document "D" has a different GLN and VAT.
        CreateReceivingCompany(CompanyInformation, false, '1234567890128', 'VAT123');
        CreateReceivingDocument(EDocument, CompanyInformation, '9876543210982', 'VAT999');

        // [WHEN] The recipient is validated.
        EDocumentImportHelper.ValidateReceivingCompanyInfo(EDocument);

        // [THEN] Only the VAT mismatch is logged for document "D".
        VerifyReceivingError(EDocument, CompanyInformation.FieldNo("VAT Registration No."), StrSubstNo(InvalidCompanyVATErr, EDocument."Receiving Company VAT Reg. No."));
        VerifyReceivingGLNsUnchanged(CompanyInformation, EDocument, '9876543210982');
    end;

    [Test]
    procedure DisabledGLNAcceptsNormalizedVAT()
    var
        CompanyInformation: Record "Company Information";
        EDocument: Record "E-Document";
        EDocumentImportHelper: Codeunit "E-Document Import Helper";
    begin
        // [FEATURE] [AI test 0.3] [E-Document]
        // [SCENARIO] VAT normalization remains available when GLNs are ignored.
        Initialize();

        // [GIVEN] Company "C" and document "D" have differently formatted equivalent VAT numbers.
        CreateReceivingCompany(CompanyInformation, false, '1234567890128', 'ab 12-34');
        CreateReceivingDocument(EDocument, CompanyInformation, '9876543210982', 'AB1234');

        // [WHEN] The recipient is validated.
        EDocumentImportHelper.ValidateReceivingCompanyInfo(EDocument);

        // [THEN] Normalized VAT matches without changing GLNs.
        VerifyNoReceivingErrors(EDocument);
        VerifyReceivingGLNsUnchanged(CompanyInformation, EDocument, '9876543210982');
    end;

    [Test]
    procedure DisabledGLNAcceptsRegistrationNumberMatch()
    var
        CompanyInformation: Record "Company Information";
        EDocument: Record "E-Document";
        EDocumentImportHelper: Codeunit "E-Document Import Helper";
    begin
        // [FEATURE] [AI test 0.3] [E-Document]
        // [SCENARIO] Disabled stored GLNs do not block registration-number fallback.
        Initialize();

        // [GIVEN] Company "C" enables registration matching and document "D" has the same registration number.
        CreateReceivingCompany(CompanyInformation, false, '1234567890128', '');
        CompanyInformation."Use Reg. No. in E-Document" := true;
        CompanyInformation.Modify();
        CreateReceivingDocument(EDocument, CompanyInformation, '9876543210982', '');
        EDocument."Receiving Company Reg. No." := CompanyInformation."Registration No.";
        EDocument."Receiving Company Name" := 'ZZZZZZZZZZZZ';
        EDocument.Modify();

        // [WHEN] The recipient is validated.
        EDocumentImportHelper.ValidateReceivingCompanyInfo(EDocument);

        // [THEN] Registration matching succeeds without falling through to name or GLN comparison.
        VerifyNoReceivingErrors(EDocument);
        VerifyReceivingGLNsUnchanged(CompanyInformation, EDocument, '9876543210982');
    end;

    [Test]
    procedure DisabledGLNRejectsRegistrationNumberMismatch()
    var
        CompanyInformation: Record "Company Information";
        EDocument: Record "E-Document";
        EDocumentImportHelper: Codeunit "E-Document Import Helper";
    begin
        // [FEATURE] [AI test 0.3] [E-Document]
        // [SCENARIO] Registration-number fallback rejects mismatches even when disabled GLNs match.
        Initialize();

        // [GIVEN] Company "C" enables registration matching and document "D" has a different registration number.
        CreateReceivingCompany(CompanyInformation, false, '1234567890128', '');
        CompanyInformation."Use Reg. No. in E-Document" := true;
        CompanyInformation.Modify();
        CreateReceivingDocument(EDocument, CompanyInformation, CompanyInformation.GLN, '');
        EDocument."Receiving Company Reg. No." := 'REG999';
        EDocument.Modify();

        // [WHEN] The recipient is validated.
        EDocumentImportHelper.ValidateReceivingCompanyInfo(EDocument);

        // [THEN] Only the registration mismatch is logged.
        VerifyReceivingError(EDocument, CompanyInformation.FieldNo("Registration No."), InvalidCompanyRegistrationErr);
        VerifyReceivingGLNsUnchanged(CompanyInformation, EDocument, '1234567890128');
    end;

    [Test]
    procedure DisabledGLNAcceptsNameAndAddressMatch()
    var
        CompanyInformation: Record "Company Information";
        EDocument: Record "E-Document";
        EDocumentImportHelper: Codeunit "E-Document Import Helper";
    begin
        // [FEATURE] [AI test 0.3] [E-Document]
        // [SCENARIO] Disabled GLNs allow name and address fallback without VAT or registration matching.
        Initialize();

        // [GIVEN] Company "C" and document "D" have different GLNs but identical names and addresses.
        CreateReceivingCompany(CompanyInformation, false, '1234567890128', '');
        CreateReceivingDocument(EDocument, CompanyInformation, '9876543210982', '');

        // [WHEN] The recipient is validated.
        EDocumentImportHelper.ValidateReceivingCompanyInfo(EDocument);

        // [THEN] Name and address matching succeeds without changing GLNs.
        VerifyNoReceivingErrors(EDocument);
        VerifyReceivingGLNsUnchanged(CompanyInformation, EDocument, '9876543210982');
    end;

    [Test]
    procedure DisabledGLNRejectsNameMismatch()
    var
        CompanyInformation: Record "Company Information";
        EDocument: Record "E-Document";
        EDocumentImportHelper: Codeunit "E-Document Import Helper";
    begin
        // [FEATURE] [AI test 0.3] [E-Document]
        // [SCENARIO] Matching disabled GLNs cannot conceal a name mismatch in fallback validation.
        Initialize();

        // [GIVEN] Company "C" and document "D" have matching GLNs but different names.
        CreateReceivingCompany(CompanyInformation, false, '1234567890128', '');
        CreateReceivingDocument(EDocument, CompanyInformation, CompanyInformation.GLN, '');
        EDocument."Receiving Company Name" := 'ZZZZZZZZZZZZ';
        EDocument.Modify();

        // [WHEN] The recipient is validated.
        EDocumentImportHelper.ValidateReceivingCompanyInfo(EDocument);

        // [THEN] Only the name mismatch is logged.
        VerifyReceivingError(EDocument, CompanyInformation.FieldNo(Name), StrSubstNo(InvalidCompanyNameErr, EDocument."Receiving Company Name"));
        VerifyReceivingGLNsUnchanged(CompanyInformation, EDocument, '1234567890128');
    end;

    [Test]
    procedure DisabledGLNRejectsAddressMismatch()
    var
        CompanyInformation: Record "Company Information";
        EDocument: Record "E-Document";
        EDocumentImportHelper: Codeunit "E-Document Import Helper";
    begin
        // [FEATURE] [AI test 0.3] [E-Document]
        // [SCENARIO] Matching disabled GLNs cannot conceal an address mismatch in fallback validation.
        Initialize();

        // [GIVEN] Company "C" and document "D" have matching GLNs but different addresses.
        CreateReceivingCompany(CompanyInformation, false, '1234567890128', '');
        CreateReceivingDocument(EDocument, CompanyInformation, CompanyInformation.GLN, '');
        EDocument."Receiving Company Address" := 'ZZZZZZZZZZZZ';
        EDocument.Modify();

        // [WHEN] The recipient is validated.
        EDocumentImportHelper.ValidateReceivingCompanyInfo(EDocument);

        // [THEN] Only the address mismatch is logged.
        VerifyReceivingError(EDocument, CompanyInformation.FieldNo(Address), StrSubstNo(InvalidCompanyAddressErr, EDocument."Receiving Company Address"));
        VerifyReceivingGLNsUnchanged(CompanyInformation, EDocument, '1234567890128');
    end;

    [Test]
    procedure DisabledGLNDoesNotSatisfyMissingCompanySetup()
    var
        CompanyInformation: Record "Company Information";
        EDocument: Record "E-Document";
        EDocumentImportHelper: Codeunit "E-Document Import Helper";
    begin
        // [FEATURE] [AI test 0.3] [E-Document]
        // [SCENARIO] A disabled company GLN is not a configured recipient identifier.
        Initialize();

        // [GIVEN] Company "C" has only a disabled GLN and document "D" supplies VAT.
        CreateReceivingCompany(CompanyInformation, false, '1234567890128', '');
        CreateReceivingDocument(EDocument, CompanyInformation, CompanyInformation.GLN, 'VAT123');

        // [WHEN] The recipient is validated.
        EDocumentImportHelper.ValidateReceivingCompanyInfo(EDocument);

        // [THEN] Missing company identifier setup is reported despite the stored GLN.
        VerifyReceivingError(EDocument, CompanyInformation.FieldNo(GLN), MissingCompanyIdentifiersErr);
        VerifyReceivingGLNsUnchanged(CompanyInformation, EDocument, '1234567890128');
    end;

    local procedure Initialize()
    begin
        LibraryLowerPermission.SetOutsideO365Scope();
        LibrarySetupStorage.Restore();
        if IsInitialized then
            exit;
        LibrarySetupStorage.SaveCompanyInformation();
        IsInitialized := true;
    end;

    local procedure CreateReceivingCompany(var CompanyInformation: Record "Company Information"; UseGLN: Boolean; CompanyGLN: Code[13]; VATRegistrationNo: Text[20])
    begin
        CompanyInformation.Get();
        CompanyInformation.GLN := CompanyGLN;
        CompanyInformation."Use GLN in Electronic Document" := UseGLN;
        CompanyInformation."VAT Registration No." := VATRegistrationNo;
        CompanyInformation."Registration No." := 'REG123';
        CompanyInformation."Use Reg. No. in E-Document" := false;
        CompanyInformation.Name := 'Receiving Company';
        CompanyInformation.Address := '10 Main Street';
        CompanyInformation.Modify();
    end;

    local procedure CreateReceivingDocument(var EDocument: Record "E-Document"; CompanyInformation: Record "Company Information"; DocumentGLN: Code[13]; VATRegistrationNo: Text[20])
    begin
        EDocument.Init();
        EDocument.Direction := EDocument.Direction::Incoming;
        EDocument."Receiving Company GLN" := DocumentGLN;
        EDocument."Receiving Company VAT Reg. No." := VATRegistrationNo;
        EDocument."Receiving Company Name" := CompanyInformation.Name;
        EDocument."Receiving Company Address" := CompanyInformation.Address;
        EDocument.Insert(true);
    end;

    local procedure VerifyNoReceivingErrors(EDocument: Record "E-Document")
    var
        ErrorMessage: Record "Error Message";
    begin
        ErrorMessage.SetRange("Context Record ID", EDocument.RecordId());
        ErrorMessage.SetRange("Message Type", ErrorMessage."Message Type"::Error);
        if ErrorMessage.FindFirst() then
            Assert.Fail(StrSubstNo(UnexpectedReceivingErr, ErrorMessage."Message"));
    end;

    local procedure VerifyReceivingError(EDocument: Record "E-Document"; ExpectedFieldNo: Integer; ExpectedMessage: Text)
    var
        CompanyInformation: Record "Company Information";
        ErrorMessage: Record "Error Message";
    begin
        CompanyInformation.Get();
        ErrorMessage.SetRange("Context Record ID", EDocument.RecordId());
        ErrorMessage.SetRange("Message Type", ErrorMessage."Message Type"::Error);
        Assert.AreEqual(1, ErrorMessage.Count(), 'Expected exactly one recipient validation error for this document.');
        ErrorMessage.FindFirst();
        Assert.AreEqual(CompanyInformation.RecordId(), ErrorMessage."Record ID", 'The error must refer to Company Information.');
        Assert.AreEqual(ExpectedFieldNo, ErrorMessage."Field Number", 'The wrong recipient field was rejected.');
        Assert.AreEqual(ExpectedMessage, ErrorMessage."Message", 'Unexpected recipient validation error.');
    end;

    local procedure VerifyReceivingGLNsUnchanged(CompanyInformation: Record "Company Information"; EDocument: Record "E-Document"; ExpectedDocumentGLN: Code[13])
    var
        StoredCompanyInformation: Record "Company Information";
        StoredEDocument: Record "E-Document";
    begin
        StoredCompanyInformation.Get();
        StoredEDocument.Get(EDocument."Entry No");
        Assert.AreEqual('1234567890128', CompanyInformation.GLN, 'The caller company GLN must not change.');
        Assert.AreEqual(CompanyInformation.GLN, StoredCompanyInformation.GLN, 'The stored company GLN must not change.');
        Assert.AreEqual(ExpectedDocumentGLN, EDocument."Receiving Company GLN", 'The caller document GLN must not change.');
        Assert.AreEqual(ExpectedDocumentGLN, StoredEDocument."Receiving Company GLN", 'The stored document GLN must not change.');
        Assert.AreEqual(CompanyInformation."Use GLN in Electronic Document", StoredCompanyInformation."Use GLN in Electronic Document", 'Validation must not change the company GLN setting.');
    end;

    local procedure CreateVendorForLookup(var Vendor: Record Vendor)
    var
        LibraryUtility: Codeunit "Library - Utility";
    begin
        Vendor.Init();
        Vendor."No." := CopyStr(LibraryUtility.GenerateGUID(), 1, MaxStrLen(Vendor."No."));
        Vendor.Insert();
    end;

}