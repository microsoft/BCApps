// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

using Microsoft.CRM.BusinessRelation;
using Microsoft.CRM.Contact;
using Microsoft.Purchases.Vendor;

codeunit 133306 "PADev Vendor Fixture" implements "PADev Controlled Fixture", "PADev Fixture Kind"
{
    Access = Internal;

    var
        FixtureKey: Codeunit "PADev Fixture Key";
        VendorName: Text[100];
        Address: Text[100];
        PostCode: Code[20];
        City: Text[30];
        CountryCode: Code[10];
        VATRegistrationNo: Text[20];
        Email: Text[80];
        NoReferenceErr: Label 'No reference %1 with posting groups was found to copy the posting setup from.', Comment = '%1 = table caption', Locked = true;
        NotInitializedErr: Label 'Vendor fixture used before Init.', Locked = true;
        NotFoundErr: Label 'Vendor fixture %1 has not been prepared.', Comment = '%1 = fixture key', Locked = true;
        DescribeLbl: Label 'Vendor "%1"', Comment = '%1 = vendor name', Locked = true;

    #region Configuration
    procedure Init(NewName: Text[100]): Codeunit "PADev Vendor Fixture"
    begin
        VendorName := NewName;
        exit(this);
    end;

    procedure SetAddress(NewAddress: Text[100]; NewPostCode: Code[20]; NewCity: Text[30]; NewCountryCode: Code[10]): Codeunit "PADev Vendor Fixture"
    begin
        Address := NewAddress;
        PostCode := NewPostCode;
        City := NewCity;
        CountryCode := NewCountryCode;
        exit(this);
    end;

    procedure SetVATRegistrationNo(NewVATRegistrationNo: Text[20]): Codeunit "PADev Vendor Fixture"
    begin
        VATRegistrationNo := NewVATRegistrationNo;
        exit(this);
    end;

    procedure SetEmail(NewEmail: Text[80]): Codeunit "PADev Vendor Fixture"
    begin
        Email := NewEmail;
        exit(this);
    end;
    #endregion

    #region Queries for side effects (by key, never by name)
    procedure GetName(): Text[100]
    begin
        exit(VendorName);
    end;

    procedure GetNo(): Code[20]
    var
        VendorNo: Code[20];
    begin
        if not TryGetNo(VendorNo) then
            Error(NotFoundErr, GetKey());
        exit(VendorNo);
    end;

    procedure TryGetNo(var VendorNo: Code[20]): Boolean
    var
        Vendor: Record Vendor;
    begin
        SetKeyFilter(Vendor);
        if not Vendor.FindFirst() then
            exit(false);
        VendorNo := Vendor."No.";
        exit(true);
    end;
    #endregion

    #region PADev Controlled Fixture
    procedure GetKey(): Text[250]
    begin
        if VendorName = '' then
            Error(NotInitializedErr);
        exit(FixtureKey.Compose('VENDOR', VendorName));
    end;

    procedure Describe(): Text
    begin
        exit(StrSubstNo(DescribeLbl, VendorName));
    end;

    procedure GetDetails(): Text
    var
        Lf: Text;
    begin
        Lf := FixtureKey.Lf();
        exit('Name: ' + VendorName + Lf +
            'Address: ' + Address + ', ' + PostCode + ' ' + City + ', ' + CountryCode + Lf +
            'VAT registration no.: ' + VATRegistrationNo + Lf +
            'E-mail: ' + Email);
    end;

    procedure TryGetRecordId(var RecId: RecordId): Boolean
    var
        Vendor: Record Vendor;
    begin
        SetKeyFilter(Vendor);
        if not Vendor.FindFirst() then
            exit(false);
        RecId := Vendor.RecordId();
        exit(true);
    end;

    procedure Create()
    var
        Vendor: Record Vendor;
    begin
        SetKeyFilter(Vendor);
        if not Vendor.FindFirst() then begin
            Vendor.Init();
            Vendor.Insert(true);
            CopyVendorPostingSetup(Vendor);
        end;
        Vendor.Validate(Name, VendorName);
        Vendor.Address := Address;
        Vendor.Validate("Country/Region Code", CountryCode);
        Vendor."Post Code" := PostCode;
        Vendor.City := City;
        Vendor."VAT Registration No." := VATRegistrationNo;
        Vendor."E-Mail" := Email;
        Vendor.Blocked := Vendor.Blocked::" ";
        Vendor."PADev Fixture Key" := GetKey();
        Vendor.Modify(true);
    end;
    #endregion

    #region PADev Fixture Kind
    procedure DeleteAllOwned()
    var
        Vendor: Record Vendor;
    begin
        Vendor.SetFilter("PADev Fixture Key", '<>%1', '');
        if Vendor.FindSet() then
            repeat
                DeleteVendor(Vendor);
            until Vendor.Next() = 0;
    end;
    #endregion

    procedure DeleteVendor(Vendor: Record Vendor)
    begin
        DeleteContacts(Vendor);
        if Vendor.Find() then
            Vendor.Delete(false);
    end;

    local procedure DeleteContacts(Vendor: Record Vendor)
    var
        Contact: Record Contact;
        ContactBusinessRelation: Record "Contact Business Relation";
        ContactNos: List of [Code[20]];
        ContactNo: Code[20];
    begin
        ContactBusinessRelation.SetRange("Link to Table", ContactBusinessRelation."Link to Table"::Vendor);
        ContactBusinessRelation.SetRange("No.", Vendor."No.");
        if ContactBusinessRelation.FindSet() then
            repeat
                ContactNos.Add(ContactBusinessRelation."Contact No.");
            until ContactBusinessRelation.Next() = 0;
        if Vendor."VAT Registration No." <> '' then begin
            Contact.SetRange(Type, Contact.Type::Company);
            Contact.SetRange("VAT Registration No.", Vendor."VAT Registration No.");
            if Contact.FindSet() then
                repeat
                    ContactBusinessRelation.Reset();
                    ContactBusinessRelation.SetRange("Contact No.", Contact."No.");
                    if ContactBusinessRelation.IsEmpty() and not ContactNos.Contains(Contact."No.") then
                        ContactNos.Add(Contact."No.");
                until Contact.Next() = 0;
        end;
        foreach ContactNo in ContactNos do
            if Contact.Get(ContactNo) then
                Contact.Delete(true);
    end;

    local procedure CopyVendorPostingSetup(var Vendor: Record Vendor)
    var
        Reference: Record Vendor;
    begin
        Reference.SetRange("PADev Fixture Key", '');
        Reference.SetRange("Country/Region Code", CountryCode);
        Reference.SetFilter("Gen. Bus. Posting Group", '<>%1', '');
        Reference.SetFilter("Vendor Posting Group", '<>%1', '');
        Reference.SetRange(Blocked, Reference.Blocked::" ");
        if not Reference.FindFirst() then
            Error(NoReferenceErr, Reference.TableCaption());
        Vendor."Gen. Bus. Posting Group" := Reference."Gen. Bus. Posting Group";
        Vendor."VAT Bus. Posting Group" := Reference."VAT Bus. Posting Group";
        Vendor."Vendor Posting Group" := Reference."Vendor Posting Group";
        Vendor."Payment Terms Code" := Reference."Payment Terms Code";
        Vendor."Currency Code" := Reference."Currency Code";
    end;

    local procedure SetKeyFilter(var Vendor: Record Vendor)
    begin
        Vendor.SetRange("PADev Fixture Key", GetKey());
    end;
}
