// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

interface "PA Source Configuration"
{
    Access = Internal;

    procedure OpenConfiguration(Source: Record "PA Source Setup");
    procedure CheckReadyToEnable(Source: Record "PA Source Setup");
}
