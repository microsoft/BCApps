// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

interface "PADev Run Side Effect"
{
    Access = Internal;

    procedure Describe(): Text;

    procedure Find(var Found: List of [RecordId]);

    procedure Delete(Found: RecordId);
}
