// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Purchases.DeliveryReminders;

using Microsoft.Utilities;
using System.Privacy;

codeunit 11804 "DR Data Classification"
{
    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Data Classification Eval. Data", 'OnCreateEvaluationDataOnAfterClassifyTablesToNormal', '', false, false)]
    local procedure ClassifyDeliveryReminderTables()
    var
        DummyDeliveryReminderHeader: Record "Purch. Deliv. Rem. Header";
        DummyIssuedDelivReminderHeader: Record "Iss. Purch. Deliv. Rem. Header";
        DummyDeliveryReminderLedgerEntry: Record "Purch. Del. Rem. Ledger Entry";
        DataClassificationEvalData: Codeunit "Data Classification Eval. Data";
        DataClassificationMgt: Codeunit "Data Classification Mgt.";
    begin
        DataClassificationEvalData.SetTableFieldsToNormal(DATABASE::"Purch. Deliv. Rem. Header");
        DataClassificationMgt.SetFieldToPersonal(DATABASE::"Purch. Deliv. Rem. Header", DummyDeliveryReminderHeader.FieldNo(Name));
        DataClassificationMgt.SetFieldToPersonal(DATABASE::"Purch. Deliv. Rem. Header", DummyDeliveryReminderHeader.FieldNo("Name 2"));
        DataClassificationMgt.SetFieldToPersonal(DATABASE::"Purch. Deliv. Rem. Header", DummyDeliveryReminderHeader.FieldNo(Address));
        DataClassificationMgt.SetFieldToPersonal(DATABASE::"Purch. Deliv. Rem. Header", DummyDeliveryReminderHeader.FieldNo("Address 2"));
        DataClassificationMgt.SetFieldToPersonal(DATABASE::"Purch. Deliv. Rem. Header", DummyDeliveryReminderHeader.FieldNo("Post Code"));
        DataClassificationMgt.SetFieldToPersonal(DATABASE::"Purch. Deliv. Rem. Header", DummyDeliveryReminderHeader.FieldNo(City));
        DataClassificationMgt.SetFieldToPersonal(DATABASE::"Purch. Deliv. Rem. Header", DummyDeliveryReminderHeader.FieldNo(County));
        DataClassificationMgt.SetFieldToPersonal(DATABASE::"Purch. Deliv. Rem. Header", DummyDeliveryReminderHeader.FieldNo(Contact));
        DataClassificationMgt.SetFieldToPersonal(DATABASE::"Purch. Deliv. Rem. Header", DummyDeliveryReminderHeader.FieldNo("User ID"));

        DataClassificationEvalData.SetTableFieldsToNormal(DATABASE::"Purch. Deliv. Rem. Line");

        DataClassificationEvalData.SetTableFieldsToNormal(DATABASE::"Iss. Purch. Deliv. Rem. Header");
        DataClassificationMgt.SetFieldToPersonal(DATABASE::"Iss. Purch. Deliv. Rem. Header", DummyIssuedDelivReminderHeader.FieldNo(Name));
        DataClassificationMgt.SetFieldToPersonal(DATABASE::"Iss. Purch. Deliv. Rem. Header", DummyIssuedDelivReminderHeader.FieldNo("Name 2"));
        DataClassificationMgt.SetFieldToPersonal(DATABASE::"Iss. Purch. Deliv. Rem. Header", DummyIssuedDelivReminderHeader.FieldNo(Address));
        DataClassificationMgt.SetFieldToPersonal(DATABASE::"Iss. Purch. Deliv. Rem. Header", DummyIssuedDelivReminderHeader.FieldNo("Address 2"));
        DataClassificationMgt.SetFieldToPersonal(DATABASE::"Iss. Purch. Deliv. Rem. Header", DummyIssuedDelivReminderHeader.FieldNo("Post Code"));
        DataClassificationMgt.SetFieldToPersonal(DATABASE::"Iss. Purch. Deliv. Rem. Header", DummyIssuedDelivReminderHeader.FieldNo(City));
        DataClassificationMgt.SetFieldToPersonal(DATABASE::"Iss. Purch. Deliv. Rem. Header", DummyIssuedDelivReminderHeader.FieldNo(County));
        DataClassificationMgt.SetFieldToPersonal(DATABASE::"Iss. Purch. Deliv. Rem. Header", DummyIssuedDelivReminderHeader.FieldNo(Contact));
        DataClassificationMgt.SetFieldToPersonal(DATABASE::"Iss. Purch. Deliv. Rem. Header", DummyIssuedDelivReminderHeader.FieldNo("User ID"));

        DataClassificationEvalData.SetTableFieldsToNormal(DATABASE::"Iss. Purch. Deliv. Rem. Line");

        DataClassificationEvalData.SetTableFieldsToNormal(DATABASE::"Purch. Del. Rem. Ledger Entry");
        DataClassificationMgt.SetFieldToPersonal(DATABASE::"Purch. Del. Rem. Ledger Entry", DummyDeliveryReminderLedgerEntry.FieldNo("User ID"));

        DataClassificationEvalData.SetTableFieldsToNormal(DATABASE::"Purch. Del. Rem. Comment Line");
        DataClassificationEvalData.SetTableFieldsToNormal(DATABASE::"Purch. Deliv. Rem. Term");
        DataClassificationEvalData.SetTableFieldsToNormal(DATABASE::"Purch. Deliv. Rem. Level");
        DataClassificationEvalData.SetTableFieldsToNormal(DATABASE::"Purch. Deliv. Rem. Text");
    end;
}
