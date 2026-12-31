// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Manufacturing.Subcontracting;

enum 20512 "Subc. WIP Assessment State"
{
    Access = Internal;
    Extensible = false;

    value(0; Capturing) { Caption = 'Capturing'; }
    value(1; Complete) { Caption = 'Complete'; }
}
