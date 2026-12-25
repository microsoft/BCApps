// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Manufacturing.Subcontracting;

enum 20511 "Subc. WIP Operation Scope"
{
    Access = Internal;
    Extensible = false;

    value(0; Exact) { Caption = 'Exact'; }
    value(1; Line) { Caption = 'Line'; }
    value(2; Root) { Caption = 'Root'; }
}
