// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

interface "PA Source"
{
    Access = Internal;

    procedure GetDocuments(Context: Codeunit "PA Get Documents Context");
    procedure OpenOriginal(WorkItem: Codeunit "PA Work Item");
}
