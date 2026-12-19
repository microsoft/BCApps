// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Sales.SalesFR;

using Microsoft.Foundation.Registration;
using Microsoft.Sales.Customer;

tableextension 10800 Customer extends Customer
{
    fields
    {

        field(10806; "SIREN No. FR"; Code[9])
        {
            Caption = 'SIREN No.';
            DataClassification = OrganizationIdentifiableInformation;
        }
    }

    var
        SirenNoTemplateTxt: Label '%1: %2', Comment = '%1 = SIREN No. field caption, %2 = SIREN number', Locked = true;

    procedure GetSIRENNoWithCaptionFR(): Text
    var
        RegistrationNoMgtFR: Codeunit "Registration No. Mgt. FR";
    begin
        exit(RegistrationNoMgtFR.GetRegistrationNoForReport(
            Rec.GetRegistrationNumber(), StrSubstNo(SirenNoTemplateTxt, Rec.FieldCaption("Siren No. FR"), Rec."Siren No. FR")));
    end;
}
