// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Integration.Shopify.Test;

using Microsoft.Integration.Shopify;

codeunit 139547 "Shpfy Store Approval Fixture"
{
    Access = Internal;
    TableNo = "Shpfy Shop";

    var
        AuthorizationCodeTok: Label 'shopify-fixture-authorization-code', Locked = true;

    trigger OnRun()
    begin
        RegisterApproval();
    end;

    [NonDebuggable]
    local procedure RegisterApproval()
    var
        AuthenticationMgt: Codeunit "Shpfy Authentication Mgt.";
        AuthorizationCode: SecretText;
        Store: Text;
        State: Text;
        CodeText: Text;
    begin
        Store := Rec.GetStoreName();
        State := AuthenticationMgt.BeginStoreApproval(Store);
        CodeText := AuthorizationCodeTok;
        AuthorizationCode := CodeText;
        AuthenticationMgt.RegisterStoreApproval(Store, State, AuthorizationCode);
    end;
}
