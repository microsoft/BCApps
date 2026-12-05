// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
#if not CLEAN30
namespace Microsoft.Intercompany.Partner;

codeunit 8509 "IC Legacy Secret Storage"
{
    Access = Internal;

    [Obsolete('Only used to migrate credentials from Base Application to the Intercompany app.', '30.0')]
    [NonDebuggable]
    procedure Get(SecretKey: Guid; var Value: SecretText): Boolean
    begin
        if IsNullGuid(SecretKey) then
            exit(false);
        if not IsICPartnerSecretKey(SecretKey) then
            exit(false);

        exit(IsolatedStorage.Get(SecretKey, DataScope::Company, Value));
    end;

    local procedure IsICPartnerSecretKey(SecretKey: Guid): Boolean
    var
        ICPartnerRef: RecordRef;
        SecretFieldNos: List of [Integer];
        SecretFieldNo: Integer;
    begin
        // The moved table cannot be referenced by name when CLEANSCHEMA30 is defined.
        ICPartnerRef.Open(413);
        SecretFieldNos.Add(100);
        SecretFieldNos.Add(101);
        SecretFieldNos.Add(102);
        SecretFieldNos.Add(103);
        SecretFieldNos.Add(105);
        SecretFieldNos.Add(106);
        SecretFieldNos.Add(108);
        foreach SecretFieldNo in SecretFieldNos do begin
            ICPartnerRef.Reset();
            ICPartnerRef.Field(SecretFieldNo).SetRange(SecretKey);
            if not ICPartnerRef.IsEmpty() then
                exit(true);
        end;

        exit(false);
    end;
}
#endif
