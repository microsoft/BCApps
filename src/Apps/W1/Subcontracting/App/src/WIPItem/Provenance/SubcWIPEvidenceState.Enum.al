// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Manufacturing.Subcontracting;

enum 20510 "Subc. WIP Evidence State"
{
    Access = Internal;
    Extensible = false;

    value(0; Unproven) { Caption = 'Unproven'; }
    value(1; LegacyNonWIP) { Caption = 'Legacy Non-WIP'; }
    value(2; LegacyWIP) { Caption = 'Legacy WIP'; }
    value(3; Native) { Caption = 'Native'; }
}
