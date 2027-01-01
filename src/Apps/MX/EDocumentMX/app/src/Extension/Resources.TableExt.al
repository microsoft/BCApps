// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.EServices.EDocument.Interfactura;

using Microsoft.eServices.EDocument;
using Microsoft.Projects.Resources.Resource;

tableextension 3354 Resources extends Resource
{
    fields
    {
        field(3376; "SAT Classification Code"; Code[10])
        {
            Caption = 'SAT Classification Code';
            DataClassification = CustomerContent;
            TableRelation = "SAT Classification";
        }
    }
}
