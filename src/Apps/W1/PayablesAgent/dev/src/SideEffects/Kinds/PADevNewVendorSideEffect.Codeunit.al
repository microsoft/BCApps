// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

using Microsoft.CRM.BusinessRelation;
using Microsoft.CRM.Contact;
using Microsoft.Purchases.Vendor;

/// <summary>
/// A vendor a run creates (the tools don't own it): found by the name or the VAT registration no. its documents print,
/// so a vendor created with a slightly different name is still found. Deleted with its purchase documents (first) and
/// contacts, and company contacts with that name or VAT registration no. that no business relation uses.
/// Only for vendors that don't exist in the company otherwise: everything with that name or VAT no. is deleted.
/// </summary>
codeunit 133317 "PADev New Vendor Side Effect" implements "PADev Run Side Effect"
{
    Access = Internal;

    var
        PurchaseDocuments: Codeunit "PADev Purch. Doc. Side Effect";
        VendorFixture: Codeunit "PADev Vendor Fixture";
        VendorName: Text[100];
        VATRegistrationNo: Text[20];
        DescribeLbl: Label 'Vendor "%1" created by a run (by name or VAT registration no. %2), with its purchase documents and contacts', Comment = '%1 = vendor name, %2 = VAT registration no.', Locked = true;

    procedure Init(NewVendorName: Text[100]; NewVATRegistrationNo: Text[20]): Codeunit "PADev New Vendor Side Effect"
    begin
        VendorName := NewVendorName;
        VATRegistrationNo := NewVATRegistrationNo;
        exit(this);
    end;

    procedure Describe(): Text
    begin
        exit(StrSubstNo(DescribeLbl, VendorName, VATRegistrationNo));
    end;

    procedure Find(var Found: List of [RecordId])
    var
        Vendor: Record Vendor;
        VendorNos: List of [Code[20]];
        VendorNo: Code[20];
    begin
        Vendor.SetRange("PADev Fixture Key", '');
        Vendor.SetRange(Name, VendorName);
        AddVendorNos(Vendor, VendorNos);
        if VATRegistrationNo <> '' then begin
            Vendor.SetRange(Name);
            Vendor.SetRange("VAT Registration No.", VATRegistrationNo);
            AddVendorNos(Vendor, VendorNos);
        end;
        foreach VendorNo in VendorNos do begin
            PurchaseDocuments.FindForVendorNo(VendorNo, Found);
            Vendor.Get(VendorNo);
            Found.Add(Vendor.RecordId());
        end;
        FindUnusedContacts(Found);
    end;

    procedure Delete(Found: RecordId)
    var
        Vendor: Record Vendor;
        Contact: Record Contact;
    begin
        case Found.TableNo() of
            Database::Vendor:
                if Vendor.Get(Found) then
                    VendorFixture.DeleteVendor(Vendor);
            Database::Contact:
                if Contact.Get(Found) then
                    Contact.Delete(true);
            else
                PurchaseDocuments.Delete(Found);
        end;
    end;

    local procedure AddVendorNos(var Vendor: Record Vendor; var VendorNos: List of [Code[20]])
    begin
        if Vendor.FindSet() then
            repeat
                if not VendorNos.Contains(Vendor."No.") then
                    VendorNos.Add(Vendor."No.");
            until Vendor.Next() = 0;
    end;

    local procedure FindUnusedContacts(var Found: List of [RecordId])
    var
        Contact: Record Contact;
    begin
        Contact.SetRange(Type, Contact.Type::Company);
        Contact.SetRange(Name, VendorName);
        AddUnusedContacts(Contact, Found);
        if VATRegistrationNo <> '' then begin
            Contact.SetRange(Name);
            Contact.SetRange("VAT Registration No.", VATRegistrationNo);
            AddUnusedContacts(Contact, Found);
        end;
    end;

    local procedure AddUnusedContacts(var Contact: Record Contact; var Found: List of [RecordId])
    var
        ContactBusinessRelation: Record "Contact Business Relation";
    begin
        if Contact.FindSet() then
            repeat
                ContactBusinessRelation.SetRange("Contact No.", Contact."No.");
                if ContactBusinessRelation.IsEmpty() and not Found.Contains(Contact.RecordId()) then
                    Found.Add(Contact.RecordId());
            until Contact.Next() = 0;
    end;
}
