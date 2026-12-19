// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Foundation.Registration;

using Microsoft.Foundation.Company;

codeunit 13404 "Registration No. Migration FI"
{
    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Registration No. Feature", 'OnCollectMigrationCandidatesOnAfterSetLocalFieldNo', '', false, false)]
    local procedure GetCompanyMigrationFieldNo(CompanyInformation: Record "Company Information"; var LocalFieldNo: Integer)
    begin
        LocalFieldNo := CompanyInformation.FieldNo("Business Identity Code");
    end;
}
