// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Finance.GeneralLedger.Setup;

codeunit 11312 "Payment Discount Context BE"
{
    Access = Internal;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Payment Discount Allocation", 'OnResolveLegacyDocumentAllocation', '', false, false)]
    local procedure ResolveLegacyDocumentAllocation(var UseAllocation: Boolean)
    begin
        UseAllocation := true;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Payment Discount Context Mgt.", 'OnAfterResolveLegacySetup', '', false, false)]
    local procedure ResolveLegacySetup(var Method: Enum "Payment Discount Method"; var Combination: Enum "Discount Combination")
    begin
        Method := Method::"Conditional Document";
        Combination := Combination::" ";
    end;
}
