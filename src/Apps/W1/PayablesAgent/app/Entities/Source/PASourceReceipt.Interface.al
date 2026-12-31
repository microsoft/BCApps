// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

interface "PA Source Receipt"
{
    Access = Internal;

    procedure MarkReceived(Source: Record "PA Source Setup"; ItemId: Text[2048]);
}
