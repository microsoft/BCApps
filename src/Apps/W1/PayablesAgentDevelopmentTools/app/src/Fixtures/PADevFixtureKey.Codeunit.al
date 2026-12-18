// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

codeunit 133303 "PADev Fixture Key"
{
    Access = Internal;

    var
        KeyTooLongErr: Label 'Fixture key %1 is longer than %2 characters.', Comment = '%1 = key, %2 = max length', Locked = true;

    procedure Compose(Kind: Text; Identity: Text): Text[250]
    var
        FixtureKey: Text;
    begin
        FixtureKey := UpperCase(Kind + ':' + Identity.Trim());
        if StrLen(FixtureKey) > MaxKeyLength() then
            Error(KeyTooLongErr, FixtureKey, MaxKeyLength());
        exit(CopyStr(FixtureKey, 1, MaxKeyLength()));
    end;

    procedure MaxKeyLength(): Integer
    begin
        exit(250);
    end;

    procedure Lf(): Text
    var
        LineFeed: Char;
    begin
        LineFeed := 10;
        exit(Format(LineFeed));
    end;
}
