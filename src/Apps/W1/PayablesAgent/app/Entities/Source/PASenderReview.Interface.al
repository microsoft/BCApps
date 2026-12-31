// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

interface "PA Sender Review"
{
    Access = Internal;

    procedure GetFolderKind(SourceId: Guid): Enum "PA Folder Kind";
    procedure GetSenderAuthentication(LinkedRecord: RecordId): Enum "PA Sender Authentication";
}
