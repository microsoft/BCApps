// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Finance.VAT.Registration;

using System.Reflection;

codeunit 50100 "Unrel. Payer Acc. Factory CZL"
{
    Access = Internal;

    procedure GetAccount(RecordVariant: Variant; var UnreliablePayerAccount: Interface "Unreliable Payer Account CZL")
    var
        DataTypeManagement: Codeunit "Data Type Management";
        RecordRef: RecordRef;
    begin
        if not DataTypeManagement.GetRecordRef(RecordVariant, RecordRef) then
            exit;
    end;
}