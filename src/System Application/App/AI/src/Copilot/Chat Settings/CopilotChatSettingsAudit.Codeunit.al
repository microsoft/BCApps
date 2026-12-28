// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace System.AI;

codeunit 7794 "Copilot Chat Settings Audit"
{
    Access = Internal;
    InherentEntitlements = X;
    InherentPermissions = X;

    var
        SettingsChangedMsg: Label 'Copilot settings changed.', Locked = true;
        SettingsAuditMsg: Label 'Copilot settings %1. Scope: %2. Actor: %3.', Comment = '%1 = operation, %2 = settings scope, %3 = actor user security ID', Locked = true;

    [EventSubscriber(ObjectType::Table, Database::"Copilot Chat Env. Setting", 'OnAfterInsertEvent', '', false, false)]
    local procedure EnvironmentInserted(var Rec: Record "Copilot Chat Env. Setting"; RunTrigger: Boolean)
    begin
        if not Rec.IsTemporary() then
            LogChange('Created', 'Environment', '', '', '', EnvironmentSnapshot(Rec));
    end;

    [EventSubscriber(ObjectType::Table, Database::"Copilot Chat Env. Setting", 'OnAfterModifyEvent', '', false, false)]
    local procedure EnvironmentModified(var Rec: Record "Copilot Chat Env. Setting"; var xRec: Record "Copilot Chat Env. Setting"; RunTrigger: Boolean)
    begin
        if not Rec.IsTemporary() then
            LogChange('Modified', 'Environment', '', '', EnvironmentSnapshot(xRec), EnvironmentSnapshot(Rec));
    end;

    [EventSubscriber(ObjectType::Table, Database::"Copilot Chat Env. Setting", 'OnAfterDeleteEvent', '', false, false)]
    local procedure EnvironmentDeleted(var Rec: Record "Copilot Chat Env. Setting"; RunTrigger: Boolean)
    begin
        if not Rec.IsTemporary() then
            LogChange('Deleted', 'Environment', '', '', EnvironmentSnapshot(Rec), '');
    end;

    [EventSubscriber(ObjectType::Table, Database::"Copilot Chat Env. Setting", 'OnAfterRenameEvent', '', false, false)]
    local procedure EnvironmentRenamed(var Rec: Record "Copilot Chat Env. Setting"; var xRec: Record "Copilot Chat Env. Setting"; RunTrigger: Boolean)
    begin
        if not Rec.IsTemporary() then
            LogChange('Renamed', 'Environment', xRec."Primary Key", Rec."Primary Key", EnvironmentSnapshot(xRec), EnvironmentSnapshot(Rec));
    end;

    [EventSubscriber(ObjectType::Table, Database::"Copilot Chat User Setting", 'OnAfterInsertEvent', '', false, false)]
    local procedure UserInserted(var Rec: Record "Copilot Chat User Setting"; RunTrigger: Boolean)
    begin
        if not Rec.IsTemporary() then
            LogChange('Created', 'User', '', Format(Rec."User Security ID", 0, 9), '', UserSnapshot(Rec));
    end;

    [EventSubscriber(ObjectType::Table, Database::"Copilot Chat User Setting", 'OnAfterModifyEvent', '', false, false)]
    local procedure UserModified(var Rec: Record "Copilot Chat User Setting"; var xRec: Record "Copilot Chat User Setting"; RunTrigger: Boolean)
    begin
        if not Rec.IsTemporary() then
            LogChange('Modified', 'User', Format(xRec."User Security ID", 0, 9), Format(Rec."User Security ID", 0, 9), UserSnapshot(xRec), UserSnapshot(Rec));
    end;

    [EventSubscriber(ObjectType::Table, Database::"Copilot Chat User Setting", 'OnAfterDeleteEvent', '', false, false)]
    local procedure UserDeleted(var Rec: Record "Copilot Chat User Setting"; RunTrigger: Boolean)
    begin
        if not Rec.IsTemporary() then
            LogChange('Deleted', 'User', Format(Rec."User Security ID", 0, 9), '', UserSnapshot(Rec), '');
    end;

    [EventSubscriber(ObjectType::Table, Database::"Copilot Chat User Setting", 'OnAfterRenameEvent', '', false, false)]
    local procedure UserRenamed(var Rec: Record "Copilot Chat User Setting"; var xRec: Record "Copilot Chat User Setting"; RunTrigger: Boolean)
    begin
        if not Rec.IsTemporary() then
            LogChange('Renamed', 'User', Format(xRec."User Security ID", 0, 9), Format(Rec."User Security ID", 0, 9), UserSnapshot(xRec), UserSnapshot(Rec));
    end;

    local procedure EnvironmentSnapshot(Setting: Record "Copilot Chat Env. Setting"): Text
    begin
        exit(SettingsSnapshot(Setting.Edit, Setting."Business Skills", Setting."Delete Records"));
    end;

    local procedure UserSnapshot(Setting: Record "Copilot Chat User Setting"): Text
    begin
        exit(SettingsSnapshot(Setting.Edit, Setting."Business Skills", Setting."Delete Records"));
    end;

    internal procedure SettingsSnapshot(Edit: Boolean; BusinessSkills: Boolean; DeleteRecords: Enum "Copilot Chat Pause Behavior"): Text
    var
        Snapshot: JsonObject;
        Result: Text;
    begin
        Snapshot.Add('edit', Edit);
        Snapshot.Add('businessSkills', BusinessSkills);
        Snapshot.Add('deleteRecords', DeleteRecords.AsInteger());
        Snapshot.WriteTo(Result);
        exit(Result);
    end;

    internal procedure BuildAuditDimensions(Operation: Text; SettingsScope: Text; PreviousTarget: Text; Target: Text; PreviousSettings: Text; NewSettings: Text): Dictionary of [Text, Text]
    var
        Dimensions: Dictionary of [Text, Text];
    begin
        Dimensions.Add('operation', Operation);
        Dimensions.Add('settingsScope', SettingsScope);
        Dimensions.Add('actorUserSecurityId', Format(UserSecurityId(), 0, 9));
        Dimensions.Add('previousTarget', PreviousTarget);
        Dimensions.Add('target', Target);
        Dimensions.Add('previousSettings', PreviousSettings);
        Dimensions.Add('newSettings', NewSettings);
        exit(Dimensions);
    end;

    local procedure LogChange(Operation: Text; SettingsScope: Text; PreviousTarget: Text; Target: Text; PreviousSettings: Text; NewSettings: Text)
    var
        Dimensions: Dictionary of [Text, Text];
    begin
        if (Operation = 'Modified') and (PreviousSettings = NewSettings) then
            exit;

        Dimensions := BuildAuditDimensions(Operation, SettingsScope, PreviousTarget, Target, PreviousSettings, NewSettings);
        // The audit API exports the detailed event to Purview and security telemetry.
        Session.LogAuditMessage(StrSubstNo(SettingsAuditMsg, Operation, SettingsScope, UserSecurityId()),
            SecurityOperationResult::Success, AuditCategory::ApplicationManagement, 5, 0, Dimensions);
        Session.LogMessage('0000XMW', SettingsChangedMsg, Verbosity::Normal, DataClassification::SystemMetadata, TelemetryScope::ExtensionPublisher,
            'operation', Operation, 'settingsScope', SettingsScope);
    end;
}
