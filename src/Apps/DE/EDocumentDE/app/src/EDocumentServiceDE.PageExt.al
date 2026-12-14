// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.eServices.EDocument.Formats;
using Microsoft.eServices.EDocument;

pageextension 13915 "E-Document Service DE" extends "E-Document Service"
{
    layout
    {
        addlast(ExportProcessing)
        {
            group(BuyerReference)
            {
                ShowCaption = false;
                field("Buyer Reference Mandatory"; Rec."Buyer Reference Mandatory")
                {
                    ApplicationArea = All;
                }
                field("ZUGFeRD Profile"; Rec."ZUGFeRD Profile")
                {
                    ApplicationArea = All;
                    Visible = IsZUGFeRDProfileVisible;
                }
#if not CLEAN29
                field("Buyer Reference"; Rec."Buyer Reference")
                {
                    ApplicationArea = All;
                    ObsoleteState = Pending;
                    ObsoleteReason = 'Buyer Reference is resolved automatically via priority chain: Document field > Customer E-Invoice Routing No. > Your Reference.';
                    ObsoleteTag = '29.0';
                    Visible = false;
                }
#endif
            }
#pragma warning restore AS0125
        }
        modify("Item Charge E-Invoice Mapping")
        {
            Visible = true;
        }

        modify("Export Format")
        {
            trigger OnBeforeValidate()
            var
                PeppolFormatErr: Label 'For Germany, please use format %1, as the selected format isn''t applicable.', Comment = '%1 = "PEPPOL BIS 3.0 DE"';
            begin
                if Rec."Document Format" = Rec."Document Format"::"PEPPOL BIS 3.0" then
                    Message(PeppolFormatErr, Format(Rec."Document Format"::"PEPPOL BIS 3.0 DE"));
            end;

            trigger OnAfterValidate()
            begin
                IsParameterVisible := Rec."Document Format" in [Rec."Document Format"::"PEPPOL BIS 3.0 DE", Rec."Document Format"::XRechnung, Rec."Document Format"::ZUGFeRD];
                IsZUGFeRDProfileVisible := Rec."Document Format" = Rec."Document Format"::ZUGFeRD;
            end;
        }

        modify(Parameters)
        {
            Visible = IsParameterVisible;
        }
    }

    trigger OnAfterGetCurrRecord()
    begin
        IsParameterVisible := Rec."Document Format" in [Rec."Document Format"::"PEPPOL BIS 3.0 DE", Rec."Document Format"::XRechnung, Rec."Document Format"::ZUGFeRD];
        IsZUGFeRDProfileVisible := Rec."Document Format" = Rec."Document Format"::ZUGFeRD;
    end;

    var
        IsParameterVisible: Boolean;
        IsZUGFeRDProfileVisible: Boolean;
}