// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Integration.D365Sales;

page 7214 "CDS Companies"
{
    Caption = 'Dataverse Companies', Comment = 'Dataverse is the name of a Microsoft Service and should not be translated.';
    PageType = List;
    AboutTitle = 'About Dataverse Companies';
    AboutText = 'View the companies in Dataverse, including company ID, name, and external ID, for example when connecting Business Central to Dataverse.';
    UsageCategory = None;
    Editable = false;
    SourceTable = "CDS Company";

    layout
    {
        area(Content)
        {
            repeater(Group)
            {
                field(CompanyId; Rec.CompanyId)
                {
                    ApplicationArea = All;
                }
                field(Name; Rec.Name)
                {
                    ApplicationArea = All;
                }
                field(ExternalId; Rec.ExternalId)
                {
                    ApplicationArea = All;
                    ToolTip = 'Specifies the ID of the Dataverse company.', Comment = 'Dataverse is the name of a Microsoft Service and should not be translated.';
                }
            }
        }
    }
}
