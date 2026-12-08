// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace System.Test.AI.BusinessSkills;

using System.AI.BusinessSkills;
using System.TestLibraries.AI.BusinessSkills;
using System.TestLibraries.Utilities;
using System.Utilities;

/// <summary>
/// Verifies the Business Skills extension events report and let subscribers reject changes, and carry import and export metadata.
/// </summary>
codeunit 130053 "Business Skill Events Test"
{
    Subtype = Test;
    TestType = IntegrationTest;
    TestPermissions = Disabled;
    RequiredTestIsolation = Codeunit;
    EventSubscriberInstance = Manual;

    trigger OnRun()
    begin
        // [FEATURE] [Business Skills] [Events]
    end;

    [Test]
    procedure LifecycleChangesReportChangeTypeAndCaller()
    var
        Skill: Record "Business Skill";
        Builder: Codeunit "Business Skill Builder";
        BusinessSkill: Codeunit "Business Skill";
        Recorder: Codeunit "Business Skill Events Test";
        CurrentModule: ModuleInfo;
        CopyId: BigInteger;
    begin
        // [SCENARIO] Each lifecycle change raises OnBeforeChangeSkill once with its change type and the calling app.
        Initialize();
        NavApp.GetCurrentModuleInfo(CurrentModule);
        BindSubscription(Recorder);

        // [WHEN] A skill is created, updated, deactivated, activated, copied and deleted through the module.
        Skill.Get(Builder.Initialize('', 'Recorded', SecretStrSubstNo('First')).SetManual(true).Create());
        BusinessSkill.SetNewContentAndUpdateVersion(Skill.ID, SecretStrSubstNo('Second'), Skill.SystemId, Skill.SystemRowVersion);
        BusinessSkill.Deactivate(Skill.ID);
        BusinessSkill.Activate(Skill.ID);
        CopyId := BusinessSkillImpl.CopySkill(Skill.ID);
        BusinessSkill.Deactivate(Skill.ID);
        BusinessSkill.Delete(Skill.ID);
        UnbindSubscription(Recorder);

        // [THEN] The change types arrive in order, attributed to the test app, and deletion reports the deleted identity.
        Assert.AreEqual('Create,Update Content,Deactivate,Activate,Copy,Create,Deactivate,Delete', Recorder.GetChangeTypes(), 'Unexpected change sequence.');
        Assert.AreEqual(CurrentModule.Id, Recorder.GetLastCallerAppId(), 'Facade calls must report the calling app.');
        Assert.AreEqual(Skill.ID, Recorder.GetDeletedSkillId(), 'OnAfterDeleteSkill must report the deleted skill ID.');
        Assert.AreEqual(Skill.SystemId, Recorder.GetDeletedSkillSystemId(), 'OnAfterDeleteSkill must report the deleted SystemId.');
        Assert.IsFalse(Skill.Get(Skill.ID), 'The skill must be deleted.');
        Assert.IsTrue(Skill.Get(CopyId), 'The copy must be created.');
    end;

    [Test]
    procedure RejectingSubscriberPreventsEveryChange()
    var
        Skill: Record "Business Skill";
        Builder: Codeunit "Business Skill Builder";
        BusinessSkill: Codeunit "Business Skill";
        SkillId: BigInteger;
    begin
        // [SCENARIO] A subscriber error rejects the change before any effect, and the error reaches the caller.
        Initialize();
        SkillId := LibraryBusinessSkill.CreateSkill('Protected', SecretStrSubstNo('Original'));
        Skill.Get(SkillId);
        Commit();

        asserterror RejectAndRun("Business Skill Change Type"::Create, Builder, SkillId, 0);
        Assert.ExpectedError(RejectedErr);
        Assert.AreEqual(1, Skill.Count(), 'A rejected creation must not insert a skill.');

        asserterror RejectAndRun("Business Skill Change Type"::Copy, Builder, SkillId, 1);
        Assert.ExpectedError(RejectedErr);
        Assert.AreEqual(1, Skill.Count(), 'A rejected copy must not insert a skill.');

        asserterror RejectAndRun("Business Skill Change Type"::"Update Content", Builder, SkillId, 2);
        Assert.ExpectedError(RejectedErr);
        Skill.Get(SkillId);
        Assert.IsTrue(BusinessSkillImpl.ContentEquals(SecretStrSubstNo('Original'), BusinessSkill.GetContent(Skill)), 'A rejected content update must keep the content.');

        asserterror RejectAndRun("Business Skill Change Type"::Update, Builder, SkillId, 3);
        Assert.ExpectedError(RejectedErr);
        Skill.Get(SkillId);
        Assert.AreEqual('Protected', Skill.Title, 'A rejected update must keep the title.');

        asserterror RejectAndRun("Business Skill Change Type"::Deactivate, Builder, SkillId, 4);
        Assert.ExpectedError(RejectedErr);
        Skill.Get(SkillId);
        Assert.AreEqual(Skill.Status::Active, Skill.Status, 'A rejected deactivation must keep the skill active.');

        LibraryBusinessSkill.InactivateSkill(SkillId);
        Commit();
        asserterror RejectAndRun("Business Skill Change Type"::Activate, Builder, SkillId, 5);
        Assert.ExpectedError(RejectedErr);
        Skill.Get(SkillId);
        Assert.AreEqual(Skill.Status::Inactive, Skill.Status, 'A rejected activation must keep the skill inactive.');

        asserterror RejectAndRun("Business Skill Change Type"::Delete, Builder, SkillId, 6);
        Assert.ExpectedError(RejectedErr);
        Assert.IsTrue(Skill.Get(SkillId), 'A rejected deletion must keep the skill.');
    end;

    local procedure RejectAndRun(ChangeType: Enum "Business Skill Change Type"; var Builder: Codeunit "Business Skill Builder"; SkillId: BigInteger; Operation: Integer)
    var
        Skill: Record "Business Skill";
        BusinessSkill: Codeunit "Business Skill";
        Rejecter: Codeunit "Business Skill Events Test";
    begin
        Rejecter.SetRejectChangeType(ChangeType);
        BindSubscription(Rejecter);
        Skill.Get(SkillId);
        case Operation of
            0:
                Builder.Initialize('', 'Rejected', SecretStrSubstNo('Body')).SetManual(true).Create();
            1:
                BusinessSkillImpl.CopySkill(SkillId);
            2:
                BusinessSkill.SetNewContentAndUpdateVersion(SkillId, SecretStrSubstNo('Changed'), Skill.SystemId, Skill.SystemRowVersion);
            3:
                BusinessSkillImpl.UpdateSkill(SkillId, 'Renamed', BusinessSkill.GetContent(Skill));
            4:
                BusinessSkill.Deactivate(SkillId);
            5:
                BusinessSkill.Activate(SkillId);
            6:
                BusinessSkill.Delete(SkillId);
        end;
    end;

    [Test]
    procedure XmlExportMetadataRoundTripsToImport()
    var
        Selection: Record "Business Skill";
        Imported: Record "Business Skill";
        Recorder: Codeunit "Business Skill Events Test";
        SkillId: BigInteger;
        XmlText: SecretText;
    begin
        // [SCENARIO] Export metadata contributed by a subscriber is written to XML and returned with the persisted skill on import.
        Initialize();
        SkillId := LibraryBusinessSkill.CreateSkill('Exported', SecretStrSubstNo('Body'));
        Recorder.SetExportMetadata('groups', 'finance');
        BindSubscription(Recorder);

        Selection.SetRange(ID, SkillId);
        XmlText := Port.BuildExportXml(Selection);
        Assert.AreEqual(1, Port.ImportFromXml(XmlText), 'One skill must be imported.');
        UnbindSubscription(Recorder);

        Imported.SetFilter(ID, '>%1', SkillId);
        Imported.FindFirst();
        Assert.AreEqual('Import', Recorder.GetChangeTypes(), 'Import must report the Import change type.');
        Assert.AreEqual(Imported.ID, Recorder.GetImportedSkillId(), 'OnAfterImportSkill must report the persisted skill ID.');
        Assert.AreEqual(Imported.SystemId, Recorder.GetImportedSkillSystemId(), 'OnAfterImportSkill must report the persisted SystemId.');
        Assert.AreEqual('finance', Recorder.GetImportedMetadataValue('groups'), 'Exported metadata must be returned on import.');
    end;

    [Test]
    [NonDebuggable]
    procedure XmlExportOmitsMetadataWithoutSubscriber()
    var
        Selection: Record "Business Skill";
        SkillId: BigInteger;
    begin
        // [SCENARIO] Without a subscriber, the export contains no Metadata element.
        Initialize();
        SkillId := LibraryBusinessSkill.CreateSkill('Plain', SecretStrSubstNo('Body'));
        Selection.SetRange(ID, SkillId);
        Assert.IsFalse(Port.BuildExportXml(Selection).Unwrap().Contains('<Metadata'), 'Exports without metadata must not change.');
    end;

    [Test]
    procedure XmlExportRejectsReservedMetadataKey()
    var
        Selection: Record "Business Skill";
        Recorder: Codeunit "Business Skill Events Test";
        SkillId: BigInteger;
    begin
        // [SCENARIO] Subscribers cannot replace core skill fields through export metadata.
        Initialize();
        SkillId := LibraryBusinessSkill.CreateSkill('Reserved', SecretStrSubstNo('Body'));
        Recorder.SetExportMetadata('Name', 'Other');
        BindSubscription(Recorder);
        Selection.SetRange(ID, SkillId);
        asserterror Port.BuildExportXml(Selection);
        Assert.ExpectedError('The metadata key Name is reserved');
    end;

    [Test]
    procedure MarkdownImportPassesFrontMatter()
    var
        Recorder: Codeunit "Business Skill Events Test";
        TempBlob: Codeunit "Temp Blob";
        Output: OutStream;
        Input: InStream;
        LF: Char;
    begin
        // [SCENARIO] Markdown import passes the complete parsed front matter with the persisted skill identity.
        Initialize();
        LF := 10;
        TempBlob.CreateOutStream(Output, BusinessSkillImpl.GetEncoding());
        Output.WriteText('---' + Format(LF) + 'name: Imported' + Format(LF) + 'description: Imported skill' + Format(LF) +
            'groups: finance' + Format(LF) + '---' + Format(LF) + 'Body');
        TempBlob.CreateInStream(Input, BusinessSkillImpl.GetEncoding());
        BindSubscription(Recorder);
        Assert.AreEqual(1, Port.ImportFile(Input, 'skill.md', false), 'One skill must be imported.');
        UnbindSubscription(Recorder);

        Assert.AreNotEqual(0, Recorder.GetImportedSkillId(), 'OnAfterImportSkill must report the persisted skill ID.');
        Assert.AreEqual('finance', Recorder.GetImportedMetadataValue('groups'), 'Custom front matter must be passed to subscribers.');
        Assert.AreEqual('Imported', Recorder.GetImportedMetadataValue('name'), 'The complete front matter must be passed to subscribers.');
    end;

    local procedure Initialize()
    begin
        LibraryBusinessSkill.DeleteAll();
    end;

    internal procedure SetRejectChangeType(ChangeType: Enum "Business Skill Change Type")
    begin
        RejectChangeType := ChangeType;
        RejectEnabled := true;
    end;

    internal procedure SetExportMetadata(MetadataKey: Text; MetadataValue: Text)
    begin
        ExportMetadataKey := MetadataKey;
        ExportMetadataValue := MetadataValue;
    end;

    internal procedure GetChangeTypes(): Text
    begin
        exit(ChangeTypes);
    end;

    internal procedure GetLastCallerAppId(): Guid
    begin
        exit(LastCallerAppId);
    end;

    internal procedure GetDeletedSkillId(): BigInteger
    begin
        exit(DeletedSkillId);
    end;

    internal procedure GetDeletedSkillSystemId(): Guid
    begin
        exit(DeletedSkillSystemId);
    end;

    internal procedure GetImportedSkillId(): BigInteger
    begin
        exit(ImportedSkillId);
    end;

    internal procedure GetImportedSkillSystemId(): Guid
    begin
        exit(ImportedSkillSystemId);
    end;

    internal procedure GetImportedMetadataValue(MetadataKey: Text): Text
    var
        Token: JsonToken;
    begin
        if not ImportedMetadata.Get(MetadataKey, Token) then
            exit('');
        exit(Token.AsValue().AsText());
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Business Skill", OnBeforeChangeSkill, '', false, false)]
    local procedure RecordOrRejectChange(Skill: Record "Business Skill"; ChangeType: Enum "Business Skill Change Type"; CallerAppId: Guid)
    begin
        if RejectEnabled and (ChangeType = RejectChangeType) then
            Error(RejectedErr);
        if ChangeTypes <> '' then
            ChangeTypes += ',';
        ChangeTypes += Format(ChangeType);
        LastCallerAppId := CallerAppId;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Business Skill", OnAfterImportSkill, '', false, false)]
    local procedure RecordImport(SkillId: BigInteger; SkillSystemId: Guid; Metadata: JsonObject)
    begin
        ImportedSkillId := SkillId;
        ImportedSkillSystemId := SkillSystemId;
        ImportedMetadata := Metadata;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Business Skill", OnExportSkillMetadata, '', false, false)]
    local procedure AddExportMetadata(SkillId: BigInteger; SkillSystemId: Guid; var Metadata: JsonObject)
    begin
        if ExportMetadataKey <> '' then
            Metadata.Add(ExportMetadataKey, ExportMetadataValue);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Business Skill", OnAfterDeleteSkill, '', false, false)]
    local procedure RecordDeletion(SkillId: BigInteger; SkillSystemId: Guid)
    begin
        DeletedSkillId := SkillId;
        DeletedSkillSystemId := SkillSystemId;
    end;

    var
        Assert: Codeunit "Library Assert";
        LibraryBusinessSkill: Codeunit "Library - Business Skill";
        BusinessSkillImpl: Codeunit "Business Skill Impl.";
        Port: Codeunit "Business Skill Port";
        RejectChangeType: Enum "Business Skill Change Type";
        RejectEnabled: Boolean;
        ChangeTypes: Text;
        LastCallerAppId: Guid;
        DeletedSkillId: BigInteger;
        DeletedSkillSystemId: Guid;
        ImportedSkillId: BigInteger;
        ImportedSkillSystemId: Guid;
        ImportedMetadata: JsonObject;
        ExportMetadataKey: Text;
        ExportMetadataValue: Text;
        RejectedErr: Label 'Change rejected by subscriber.', Locked = true;
}
