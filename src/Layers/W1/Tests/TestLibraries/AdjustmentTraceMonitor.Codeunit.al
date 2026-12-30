// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.TestLibraries.Inventory;

using Microsoft.Inventory.Costing;
using System.TestTools.TestRunner;

codeunit 137919 "Adjustment Trace Monitor"
{
    var
        MissingScopeErr: Label 'The test runner did not install the adjustment trace scope.';

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Test Runner - Mgt", OnCollectTestCodeunitScopes, '', false, false)]
    local procedure RegisterScope(var Scopes: List of [Interface "Test Codeunit Scope"])
    var
        RunScope: Codeunit "Invt. Adjustment Test Scope";
        TestScope: Interface "Test Codeunit Scope";
    begin
        TestScope := RunScope;
        Scopes.Add(TestScope);
    end;

    // Request a copy of the delivered rows, without enabling or selecting the traversal.
    procedure Capture(ItemNo: Code[20]; var TempResult: Record "Item Application Trace"; var ConsumedRoots: List of [BigInteger])
    var
        Attached: Boolean;
    begin
        OnCapture(ItemNo, TempResult, ConsumedRoots, Attached);
        if not Attached then
            Error(MissingScopeErr);
    end;

    [InternalEvent(false, false)]
    local procedure OnCapture(ItemNo: Code[20]; var TempResult: Record "Item Application Trace"; var ConsumedRoots: List of [BigInteger]; var Attached: Boolean)
    begin
    end;
}
