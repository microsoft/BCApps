// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

interface "PA Source Retrieval"
{
    Access = Internal;

    procedure FindItems(Context: Codeunit "PA Find Items Context");
}
