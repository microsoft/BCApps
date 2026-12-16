// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace System.Test.AI.BusinessSkills;

using System.AI.BusinessSkills;
using System.IO;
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
    procedure ZipImportPassesFrontMatterAndGroups()
    var
        TempImportBuffer: Record "Business Skill Import Buffer" temporary;
        Recorder: Codeunit "Business Skill Events Test";
        DataCompression: Codeunit "Data Compression";
        Group: JsonObject;
    begin
        // [SCENARIO] Zip import passes the complete front matter and the group of the plugin folder with the persisted skill identity.
        Initialize();
        DataCompression.CreateZipArchive();
        AddZipEntry(DataCompression, 'finance/.claude-plugin/plugin.json', '{"name":"finance","displayName":"Finance","description":"Finance skills","metadata":{"businesscentral":{"groupCode":"FIN"}}}');
        AddZipEntry(DataCompression, 'finance/skills/review-sales/SKILL.md', SkillMarkdown('review-sales', 'groups: finance'));
        BuildPlan(DataCompression, TempImportBuffer);

        BindSubscription(Recorder);
        Assert.AreEqual(1, PackageImport.ImportPlan(TempImportBuffer), 'One skill must be imported.');
        UnbindSubscription(Recorder);

        Assert.AreEqual('Import', Recorder.GetChangeTypes(), 'Import must report the Import change type.');
        Assert.AreNotEqual(0, Recorder.GetImportedSkillId(), 'OnAfterImportSkill must report the persisted skill ID.');
        Assert.AreEqual('finance', Recorder.GetImportedMetadataValue('groups'), 'Custom front matter must be passed to subscribers.');
        Assert.AreEqual('review-sales', Recorder.GetImportedMetadataValue('name'), 'The complete front matter must be passed to subscribers.');
        Assert.AreEqual(1, Recorder.GetImportedGroups().Count(), 'The plugin folder must be passed as one group.');
        Group := GetGroup(Recorder.GetImportedGroups(), 0);
        Assert.AreEqual('FIN', GetJsonText(Group, 'code'), 'The group code comes from metadata.businesscentral.groupCode.');
        Assert.AreEqual('Finance', GetJsonText(Group, 'name'), 'The group name comes from displayName.');
        Assert.AreEqual('Finance skills', GetJsonText(Group, 'description'), 'The group description comes from the manifest.');
        Assert.IsTrue(GetJsonObject(Group, 'manifest').Contains('displayName'), 'The complete manifest must be passed to subscribers.');
    end;

    [Test]
    procedure ZipImportWithoutGroupsPassesEmptyArray()
    var
        TempImportBuffer: Record "Business Skill Import Buffer" temporary;
        Recorder: Codeunit "Business Skill Events Test";
        DataCompression: Codeunit "Data Compression";
    begin
        // [SCENARIO] Skill folders at the root of the zip file have no group.
        Initialize();
        DataCompression.CreateZipArchive();
        AddZipEntry(DataCompression, 'review-sales/SKILL.md', SkillMarkdown('review-sales', ''));
        BuildPlan(DataCompression, TempImportBuffer);

        BindSubscription(Recorder);
        Assert.AreEqual(1, PackageImport.ImportPlan(TempImportBuffer), 'One skill must be imported.');
        UnbindSubscription(Recorder);

        Assert.AreEqual(0, Recorder.GetImportedGroups().Count(), 'A root skill folder must pass an empty group array.');
    end;

    [Test]
    procedure RejectedImportIsReportedAndOtherFilesImported()
    var
        TempImportBuffer: Record "Business Skill Import Buffer" temporary;
        Skill: Record "Business Skill";
        Rejecter: Codeunit "Business Skill Events Test";
        DataCompression: Codeunit "Data Compression";
    begin
        // [SCENARIO] A subscriber error rejects only its own file; the other files are still imported.
        Initialize();
        DataCompression.CreateZipArchive();
        AddZipEntry(DataCompression, 'allowed-skill/SKILL.md', SkillMarkdown('allowed-skill', ''));
        AddZipEntry(DataCompression, 'blocked-skill/SKILL.md', SkillMarkdown('blocked-skill', ''));
        BuildPlan(DataCompression, TempImportBuffer);

        Rejecter.SetRejectChangeType("Business Skill Change Type"::Import);
        Rejecter.SetRejectTitle('blocked-skill');
        BindSubscription(Rejecter);
        Assert.AreEqual(1, PackageImport.ImportPlan(TempImportBuffer), 'Only the allowed skill must be imported.');
        UnbindSubscription(Rejecter);

        TempImportBuffer.SetRange("Skill Name", 'blocked-skill');
        TempImportBuffer.FindFirst();
        Assert.AreEqual(TempImportBuffer.Result::Failed, TempImportBuffer.Result, 'The rejected file must be reported as failed.');
        Assert.AreEqual(RejectedErr, TempImportBuffer."Result Message", 'The subscriber error must be reported.');
        Skill.SetRange(Title, 'blocked-skill');
        Assert.IsTrue(Skill.IsEmpty(), 'The rejected skill must not be created.');
        Skill.SetRange(Title, 'allowed-skill');
        Assert.IsFalse(Skill.IsEmpty(), 'The other skill must be created.');
    end;

    [Test]
    procedure ExportGroupsRoundTripThroughZip()
    var
        Selection: Record "Business Skill";
        TempImportBuffer: Record "Business Skill Import Buffer" temporary;
        Recorder: Codeunit "Business Skill Events Test";
        DataCompression: Codeunit "Data Compression";
        TempBlob: Codeunit "Temp Blob";
        Input: InStream;
        Entries: List of [Text];
        SkillId: BigInteger;
    begin
        // [SCENARIO] Skill groups become plugin folders and are passed to OnAfterImportSkill when the zip file is imported.
        Initialize();
        SkillId := LibraryBusinessSkill.CreateSkill('Review Sales', SecretStrSubstNo('Body'));
        AddToNewGroup(SkillId, 'FIN', 'Finance');
        Recorder.SetExportMetadata('owner', 'finance');
        BindSubscription(Recorder);
        Selection.SetRange(ID, SkillId);
        Port.BuildExportZip(Selection, TempBlob);

        TempBlob.CreateInStream(Input);
        DataCompression.OpenZipArchive(Input, false);
        DataCompression.GetEntryList(Entries);
        DataCompression.CloseZipArchive();
        Assert.IsTrue(Entries.Contains('fin/.claude-plugin/plugin.json'), 'Each group must have a plugin manifest.');
        Assert.IsTrue(Entries.Contains('fin/skills/review-sales/SKILL.md'), 'The skill must be written to the skills folder of its group.');
        Assert.AreEqual(2, Entries.Count(), 'The zip file must contain only the manifest and the skill.');

        TempBlob.CreateInStream(Input);
        PackageImport.AddFile('BusinessSkills.zip', Input, TempImportBuffer);
        PackageImport.FinalizePlan(TempImportBuffer);
        TempImportBuffer.SetRange("Is Skill File", true);
        TempImportBuffer.FindFirst();
        TempImportBuffer.Validate(Action, TempImportBuffer.Action::Import);
        TempImportBuffer.Modify();
        TempImportBuffer.Reset();
        Assert.AreEqual(1, PackageImport.ImportPlan(TempImportBuffer), 'The exported skill must be imported.');
        UnbindSubscription(Recorder);

        Assert.AreEqual('FIN', GetJsonText(GetGroup(Recorder.GetImportedGroups(), 0), 'code'), 'The group code must round trip.');
        Assert.AreEqual('Finance', GetJsonText(GetGroup(Recorder.GetImportedGroups(), 0), 'name'), 'The group name must round trip.');
        Assert.AreEqual('finance', Recorder.GetImportedMetadataValue('owner'), 'Export metadata must round trip.');
    end;

    [Test]
    procedure FlatExportGroupsRoundTripThroughZip()
    var
        Selection: Record "Business Skill";
        TempImportBuffer: Record "Business Skill Import Buffer" temporary;
        Recorder: Codeunit "Business Skill Events Test";
        DataCompression: Codeunit "Data Compression";
        TempBlob: Codeunit "Temp Blob";
        Input: InStream;
        Entries: List of [Text];
        SkillId: BigInteger;
    begin
        // [SCENARIO] A flat export writes <group>/skills/<skill-name>.md and the groups are passed to OnAfterImportSkill when the zip file is imported.
        Initialize();
        SkillId := LibraryBusinessSkill.CreateSkill('Review Sales', SecretStrSubstNo('Body'));
        AddToNewGroup(SkillId, 'FIN', 'Finance');
        BindSubscription(Recorder);
        Selection.SetRange(ID, SkillId);
        Port.BuildExportZip(Selection, TempBlob, true);

        TempBlob.CreateInStream(Input);
        DataCompression.OpenZipArchive(Input, false);
        DataCompression.GetEntryList(Entries);
        DataCompression.CloseZipArchive();
        Assert.IsTrue(Entries.Contains('fin/.claude-plugin/plugin.json'), 'Each group must have a plugin manifest.');
        Assert.IsTrue(Entries.Contains('fin/skills/review-sales.md'), 'The skill must be a flat file in the skills folder of its group.');
        Assert.AreEqual(2, Entries.Count(), 'The zip file must contain only the manifest and the skill.');

        TempBlob.CreateInStream(Input);
        PackageImport.AddFile('BusinessSkills.zip', Input, TempImportBuffer);
        PackageImport.FinalizePlan(TempImportBuffer);
        TempImportBuffer.SetRange("Is Skill File", true);
        TempImportBuffer.FindFirst();
        TempImportBuffer.Validate(Action, TempImportBuffer.Action::Import);
        TempImportBuffer.Modify();
        TempImportBuffer.Reset();
        Assert.AreEqual(1, PackageImport.ImportPlan(TempImportBuffer), 'The exported skill must be imported.');
        UnbindSubscription(Recorder);

        Assert.AreEqual('FIN', GetJsonText(GetGroup(Recorder.GetImportedGroups(), 0), 'code'), 'The group code must round trip.');
        Assert.AreEqual('Finance', GetJsonText(GetGroup(Recorder.GetImportedGroups(), 0), 'name'), 'The group name must round trip.');
    end;

    [Test]
    procedure MetadataGroupsOverrideFolderGroup()
    var
        TempImportBuffer: Record "Business Skill Import Buffer" temporary;
        SkillGroupRec: Record "Business Skill Group";
        SkillGroup: Codeunit "Business Skill Group";
        Recorder: Codeunit "Business Skill Events Test";
        DataCompression: Codeunit "Data Compression";
        Group: JsonObject;
    begin
        // [SCENARIO] Groups in the skill metadata replace the group of the plugin folder; a plugin.json with the same code supplies the group details.
        Initialize();
        DataCompression.CreateZipArchive();
        AddZipEntry(DataCompression, 'finance/.claude-plugin/plugin.json', '{"name":"finance","displayName":"Finance","description":"Finance skills","metadata":{"businesscentral":{"groupCode":"FIN"}}}');
        AddZipEntry(DataCompression, 'sales/skills/review-sales/SKILL.md', SkillMarkdown('review-sales', 'metadata:' + LF() + '  businesscentral:' + LF() + '    groups:' + LF() + '      - fin' + LF() + '      - OPS'));
        BuildPlan(DataCompression, TempImportBuffer);

        TempImportBuffer.SetRange("Skill Name", 'review-sales');
        TempImportBuffer.FindFirst();
        Assert.IsTrue(TempImportBuffer."Groups From Metadata", 'The groups must come from the skill metadata.');
        Assert.AreNotEqual(0, StrPos(TempImportBuffer.Reason, 'From skill metadata (overrides folder)'), 'The review must explain where the groups come from.');
        Assert.AreNotEqual('', TempImportBuffer.Warnings, 'A folder that differs from the metadata groups must be reported as a warning.');
        Assert.IsTrue(TempImportBuffer."Is Valid", 'A folder that differs from the metadata groups must not make the file invalid.');
        TempImportBuffer.Reset();

        BindSubscription(Recorder);
        Assert.AreEqual(1, PackageImport.ImportPlan(TempImportBuffer), 'One skill must be imported.');
        UnbindSubscription(Recorder);

        Assert.AreEqual(2, Recorder.GetImportedGroups().Count(), 'Only the metadata groups must be passed to subscribers.');
        Group := GetGroup(Recorder.GetImportedGroups(), 0);
        Assert.AreEqual('FIN', GetJsonText(Group, 'code'), 'The normalized metadata group code must be passed.');
        Assert.AreEqual('Finance', GetJsonText(Group, 'name'), 'A plugin.json with the same code must supply the group name.');
        Assert.AreEqual('Finance skills', GetJsonText(Group, 'description'), 'A plugin.json with the same code must supply the group description.');
        Assert.IsTrue(GetJsonObject(Group, 'manifest').Contains('displayName'), 'A plugin.json with the same code must be passed as the manifest.');
        Group := GetGroup(Recorder.GetImportedGroups(), 1);
        Assert.AreEqual('OPS', GetJsonText(Group, 'code'), 'The second metadata group code must be passed.');
        Assert.AreEqual('OPS', GetJsonText(Group, 'name'), 'A group without plugin.json uses its code as name.');
        Assert.AreEqual(0, GetJsonObject(Group, 'manifest').Keys().Count(), 'A group without plugin.json has an empty manifest.');
        SkillGroupRec.Get(SkillGroup.GetId('FIN'));
        Assert.AreEqual('Finance', SkillGroupRec.Name, 'Import must create the group from the plugin.json with the same code.');
        Assert.IsTrue(SkillGroup.HasSkill('FIN', Recorder.GetImportedSkillId()), 'Import must assign the skill to the metadata group.');
        Assert.IsTrue(SkillGroup.HasSkill('OPS', Recorder.GetImportedSkillId()), 'Import must create missing groups and assign the skill.');
        Assert.IsFalse(SkillGroup.Exists('SALES'), 'The folder group must not be created when the metadata groups win.');
    end;

    [Test]
    procedure EmptyMetadataGroupsImportWithoutGroup()
    var
        TempImportBuffer: Record "Business Skill Import Buffer" temporary;
        Recorder: Codeunit "Business Skill Events Test";
        DataCompression: Codeunit "Data Compression";
    begin
        // [SCENARIO] Empty groups in the skill metadata import the skill without a group even when it is in a plugin folder.
        Initialize();
        DataCompression.CreateZipArchive();
        AddZipEntry(DataCompression, 'finance/skills/review-sales/SKILL.md', SkillMarkdown('review-sales', 'metadata:' + LF() + '  businesscentral.groups: ""'));
        BuildPlan(DataCompression, TempImportBuffer);

        BindSubscription(Recorder);
        Assert.AreEqual(1, PackageImport.ImportPlan(TempImportBuffer), 'One skill must be imported.');
        UnbindSubscription(Recorder);

        Assert.AreEqual(0, Recorder.GetImportedGroups().Count(), 'Empty metadata groups must pass an empty group array.');
    end;

    [Test]
    procedure MarkdownFileFlatMetadataGroups()
    var
        TempImportBuffer: Record "Business Skill Import Buffer" temporary;
        Recorder: Codeunit "Business Skill Events Test";
        TempBlob: Codeunit "Temp Blob";
        Output: OutStream;
        Input: InStream;
    begin
        // [SCENARIO] A single SKILL.md file is imported into the groups of its flat businesscentral.groups metadata key.
        Initialize();
        TempBlob.CreateOutStream(Output, TextEncoding::UTF8);
        Output.WriteText(SkillMarkdown('review-sales', 'metadata:' + LF() + '  businesscentral.groups: "SALES, FINANCE,sales"'));
        TempBlob.CreateInStream(Input, TextEncoding::UTF8);
        PackageImport.AddFile('SKILL.md', Input, TempImportBuffer);
        PackageImport.FinalizePlan(TempImportBuffer);
        TempImportBuffer.FindFirst();
        Assert.AreEqual('', TempImportBuffer.Warnings, 'A single file has no folder to compare with.');

        BindSubscription(Recorder);
        Assert.AreEqual(1, PackageImport.ImportPlan(TempImportBuffer), 'One skill must be imported.');
        UnbindSubscription(Recorder);

        Assert.AreEqual(2, Recorder.GetImportedGroups().Count(), 'Duplicate group codes must be passed once.');
        Assert.AreEqual('SALES', GetJsonText(GetGroup(Recorder.GetImportedGroups(), 0), 'code'), 'The first group code must be passed.');
        Assert.AreEqual('FINANCE', GetJsonText(GetGroup(Recorder.GetImportedGroups(), 1), 'code'), 'The second group code must be trimmed.');
    end;

    [Test]
    procedure ExportedGroupMetadataRoundTripsWithoutFolder()
    var
        Selection: Record "Business Skill";
        TempImportBuffer: Record "Business Skill Import Buffer" temporary;
        Recorder: Codeunit "Business Skill Events Test";
        DataCompression: Codeunit "Data Compression";
        TempBlob: Codeunit "Temp Blob";
        Input: InStream;
        SkillText: Text;
        SkillId: BigInteger;
    begin
        // [SCENARIO] Export writes the group codes into the skill metadata, so the groups are kept when the file is moved out of its group folder.
        Initialize();
        SkillId := LibraryBusinessSkill.CreateSkill('Review Sales', SecretStrSubstNo('Body'));
        AddToNewGroup(SkillId, 'FIN', 'Finance');
        BindSubscription(Recorder);
        Selection.SetRange(ID, SkillId);
        Port.BuildExportZip(Selection, TempBlob);
        UnbindSubscription(Recorder);

        TempBlob.CreateInStream(Input);
        DataCompression.OpenZipArchive(Input, false);
        SkillText := ExtractZipText(DataCompression, 'fin/skills/review-sales/SKILL.md');
        DataCompression.CloseZipArchive();
        Assert.AreNotEqual(0, StrPos(SkillText, 'businesscentral.groups: "FIN"'), 'The group codes must be written to the skill metadata.');

        LibraryBusinessSkill.DeleteAll();
        DataCompression.CreateZipArchive();
        AddZipEntry(DataCompression, 'review-sales/SKILL.md', SkillText);
        BuildPlan(DataCompression, TempImportBuffer);
        BindSubscription(Recorder);
        Assert.AreEqual(1, PackageImport.ImportPlan(TempImportBuffer), 'The moved skill must be imported.');
        UnbindSubscription(Recorder);

        Assert.AreEqual(1, Recorder.GetImportedGroups().Count(), 'The metadata group must be passed.');
        Assert.AreEqual('FIN', GetJsonText(GetGroup(Recorder.GetImportedGroups(), 0), 'code'), 'The group code must round trip.');
    end;

    [Test]
    procedure GroupApiAssignsSkillsIdempotently()
    var
        SkillGroupRec: Record "Business Skill Group";
        SkillGroup: Codeunit "Business Skill Group";
        GroupCodes: List of [Code[20]];
        GroupIds: List of [Integer];
        SkillIds: List of [BigInteger];
        SkillId: BigInteger;
        GroupId: Integer;
    begin
        // [SCENARIO] An app creates a group, assigns a skill once even when asked twice, and deleting the group removes the assignment.
        Initialize();
        SkillId := LibraryBusinessSkill.CreateSkill('Grouped', SecretStrSubstNo('Body'));
        GroupId := SkillGroup.Create('FIN', 'Finance', 'Finance skills');
        Assert.IsTrue(SkillGroup.Exists('FIN'), 'The group must exist.');
        Assert.AreEqual(GroupId, SkillGroup.GetId('FIN'), 'The code must resolve to the created group.');
        SkillGroupRec.Get(GroupId);
        Assert.AreEqual(CurrentAppId(), SkillGroupRec."Owning App ID", 'A group created by an app must belong to that app.');

        SkillGroup.AddSkill('FIN', SkillId);
        SkillGroup.AddSkill('FIN', SkillId);
        Assert.IsTrue(SkillGroup.HasSkill('FIN', SkillId), 'The skill must be in the group.');
        SkillGroup.GetSkills('FIN', SkillIds);
        Assert.AreEqual(1, SkillIds.Count(), 'A skill must be assigned once.');
        SkillGroup.GetGroups(SkillId, GroupCodes);
        Assert.IsTrue(GroupCodes.Contains('FIN'), 'The group of the skill must be returned.');
        SkillGroup.GetGroupIds(SkillId, GroupIds);
        Assert.IsTrue(GroupIds.Contains(GroupId), 'The group ID of the skill must be returned.');

        SkillGroup.RemoveSkill('FIN', SkillId);
        Assert.IsFalse(SkillGroup.HasSkill('FIN', SkillId), 'The skill must be removed from the group.');

        SkillGroup.AddSkill('FIN', SkillId);
        SkillGroup.Delete('FIN');
        Assert.IsFalse(SkillGroup.Exists('FIN'), 'The group must be deleted.');
        SkillGroup.GetGroups(SkillId, GroupCodes);
        Assert.AreEqual(0, GroupCodes.Count(), 'Deleting a group must remove its assignments.');
    end;

    [Test]
    procedure GroupCodesAreUniquePerOwningApp()
    var
        SkillGroup: Codeunit "Business Skill Group";
        GroupImpl: Codeunit "Business Skill Group Impl.";
        AppGroupId: Integer;
        ModuleGroupId: Integer;
    begin
        // [SCENARIO] A group code is unique per owning app, and a code resolves to the group of the caller first.
        Initialize();
        AppGroupId := SkillGroup.Create('FIN', 'Finance', '');
        Assert.AreEqual(AppGroupId, GroupImpl.ResolveGroupId('FIN', GroupImpl.GetModuleId()), 'The only group with the code must resolve for any caller.');

        ModuleGroupId := GroupImpl.CreateGroup('FIN', 'Finance (module)', '', GroupImpl.GetModuleId());
        Assert.AreNotEqual(AppGroupId, ModuleGroupId, 'A group without an owning app may reuse the code of an app group.');
        Assert.AreEqual(AppGroupId, SkillGroup.GetId('FIN'), 'The group of the calling app must be preferred.');
        Assert.AreEqual(ModuleGroupId, GroupImpl.ResolveGroupId('FIN', GroupImpl.GetModuleId()), 'The module must resolve the group without an owning app.');

        asserterror SkillGroup.Create('FIN', 'Finance again', '');
        Assert.ExpectedError('The skill group FIN already exists.');
    end;

    [Test]
    procedure GroupCodesAreUniqueWithoutOwningApp()
    var
        GroupImpl: Codeunit "Business Skill Group Impl.";
    begin
        // [SCENARIO] A group code is unique among the groups without an owning app.
        Initialize();
        GroupImpl.CreateGroup('FIN', 'Finance', '', GroupImpl.GetModuleId());

        asserterror GroupImpl.CreateGroup('FIN', 'Duplicate', '', GroupImpl.GetModuleId());
        Assert.ExpectedError('The skill group FIN already exists.');
    end;

    [Test]
    procedure GroupAdministratorsRestrictManagement()
    var
        GroupAdmin: Record "Business Skill Group Admin";
        SkillAccess: Codeunit "Business Skill Access";
        GroupImpl: Codeunit "Business Skill Group Impl.";
        SkillId: BigInteger;
        GroupId: Integer;
    begin
        // [SCENARIO] A group without administrators can be managed by everyone who can manage skills; a group with administrators can
        // be managed only by them, and a skill can be edited only by users who can manage all its groups.
        Initialize();
        SkillId := LibraryBusinessSkill.CreateSkill('Administered', SecretStrSubstNo('Body'));
        GroupId := GroupImpl.CreateGroup('ADM', 'Administered', '', GroupImpl.GetModuleId());
        GroupImpl.AddSkill(GroupId, SkillId, GroupImpl.GetModuleId());
        Assert.IsTrue(SkillAccess.CanManageGroup(GroupId), 'A group without administrators must be manageable.');
        Assert.IsTrue(SkillAccess.CanEditSkill(SkillId), 'A skill in a group without administrators must be editable.');

        // [WHEN] Another user becomes the administrator of the group.
        GroupAdmin."Group ID" := GroupId;
        GroupAdmin."User Security ID" := CreateGuid();
        GroupAdmin.Insert();
        Commit();

        // [THEN] The current user can no longer manage the group or edit its skills, and General is not affected.
        Assert.IsFalse(SkillAccess.CanManageGroup(GroupId), 'Only the administrators may manage a group that has administrators.');
        Assert.IsFalse(SkillAccess.CanEditSkill(SkillId), 'A skill can be edited only by users who can manage all its groups.');
        Assert.IsFalse(SkillAccess.CanChangeSkillState(SkillId, true, GroupId), 'The status cannot be changed from a group the user cannot manage.');
        Assert.IsFalse(SkillAccess.CanChangeSkillState(SkillId, false, 0), 'The status cannot be changed when an administered group does not allow it.');
        Assert.IsTrue(SkillAccess.CanManageGroup(GroupImpl.GetGeneralGroupId()), 'The administrators of a group must not restrict General.');
        asserterror GroupImpl.UpdateGroup(GroupId, 'ADM', 'Renamed', '', GroupImpl.GetModuleId());
        Assert.ExpectedError('You are not an administrator of the skill group ADM');

        // [WHEN] The current user becomes an administrator as well.
        GroupAdmin."User Security ID" := UserSecurityId();
        GroupAdmin.Insert();

        // [THEN] The current user can manage the group and edit its skills, and deleting the group deletes its administrators.
        Assert.IsTrue(SkillAccess.CanManageGroup(GroupId), 'An administrator must be able to manage the group.');
        Assert.IsTrue(SkillAccess.CanEditSkill(SkillId), 'An administrator of all groups of a skill must be able to edit it.');
        GroupImpl.DeleteGroup(GroupId, GroupImpl.GetModuleId());
        GroupAdmin.SetRange("Group ID", GroupId);
        Assert.IsTrue(GroupAdmin.IsEmpty(), 'Deleting a group must delete its administrators.');
    end;
    [Test]
    procedure GroupChangesRaiseEventsAndCanBeRejected()
    var
        SkillGroup: Codeunit "Business Skill Group";
        Recorder: Codeunit "Business Skill Events Test";
        Rejecter: Codeunit "Business Skill Events Test";
        SkillId: BigInteger;
    begin
        // [SCENARIO] Group changes raise the before and after events with the change type and caller, and a subscriber error rejects the change.
        Initialize();
        SkillId := LibraryBusinessSkill.CreateSkill('Grouped', SecretStrSubstNo('Body'));
        BindSubscription(Recorder);
        SkillGroup.Create('FIN', 'Finance', '');
        SkillGroup.Update('FIN', 'Finance team', '');
        SkillGroup.AddSkill('FIN', SkillId);
        SkillGroup.RemoveSkill('FIN', SkillId);
        SkillGroup.Delete('FIN');
        UnbindSubscription(Recorder);
        Assert.AreEqual('Create,Update,Add Skill,Remove Skill,Delete', Recorder.GetGroupChangeTypes(), 'Unexpected group change sequence.');
        Assert.AreEqual('Create,Update,Add Skill,Remove Skill,Delete', Recorder.GetAfterGroupChangeTypes(), 'Each change must raise the after event.');
        Assert.AreEqual(CurrentAppId(), Recorder.GetLastCallerAppId(), 'Group events must report the calling app.');

        SkillGroup.Create('FIN', 'Finance', '');
        Commit();
        Rejecter.SetRejectGroupChangeType("Bus. Skill Group Change Type"::"Add Skill");
        BindSubscription(Rejecter);
        asserterror SkillGroup.AddSkill('FIN', SkillId);
        UnbindSubscription(Rejecter);
        Assert.ExpectedError(RejectedErr);
        Assert.IsFalse(SkillGroup.HasSkill('FIN', SkillId), 'A rejected assignment must not add the skill.');
    end;

    [Test]
    procedure GeneralGroupCodeIsReserved()
    var
        SkillGroupRec: Record "Business Skill Group";
        TempImportBuffer: Record "Business Skill Import Buffer" temporary;
        SkillGroup: Codeunit "Business Skill Group";
        DataCompression: Codeunit "Data Compression";
        GroupCodes: List of [Code[20]];
        SkillId: BigInteger;
    begin
        // [SCENARIO] GENERAL is reserved for the General group: it cannot be created or assigned, and importing into it imports the
        // skill without a group.
        Initialize();
        SkillId := LibraryBusinessSkill.CreateSkill('Grouped', SecretStrSubstNo('Body'));
        asserterror SkillGroup.Create('GENERAL', 'General', '');
        Assert.ExpectedError('The code GENERAL is reserved for the General group');
        asserterror SkillGroup.AddSkill('GENERAL', SkillId);
        Assert.ExpectedError('The code GENERAL is reserved for the General group');
        SkillGroupRec.Code := 'GENERAL';
        asserterror SkillGroupRec.Insert(true);
        Assert.ExpectedError('The code GENERAL is reserved for the General group');

        DataCompression.CreateZipArchive();
        AddZipEntry(DataCompression, 'general/skills/review-sales/SKILL.md', SkillMarkdown('review-sales', ''));
        BuildPlan(DataCompression, TempImportBuffer);
        Assert.AreEqual(1, PackageImport.ImportPlan(TempImportBuffer), 'A skill in the General folder must be imported.');
        TempImportBuffer.SetRange("Is Skill File", true);
        TempImportBuffer.FindFirst();
        Assert.AreEqual(TempImportBuffer.Result::Imported, TempImportBuffer.Result, 'Unexpected message: ' + TempImportBuffer."Result Message");
        SkillGroup.GetGroups(TempImportBuffer."Imported Skill ID", GroupCodes);
        Assert.AreEqual(0, GroupCodes.Count(), 'A skill imported into General must have no group.');
    end;

    [Test]
    procedure GeneralGroupIsStoredAndProtected()
    var
        SkillGroupRec: Record "Business Skill Group";
        SkillGroup: Codeunit "Business Skill Group";
        GroupImpl: Codeunit "Business Skill Group Impl.";
        SkillIds: List of [BigInteger];
        GeneralId: Integer;
        SkillId: BigInteger;
    begin
        // [SCENARIO] General is a stored group that is created when missing. Its name can change, but its code cannot, it cannot be
        // deleted and skills cannot be added to it explicitly.
        Initialize();
        SkillId := LibraryBusinessSkill.CreateSkill('Ungrouped', SecretStrSubstNo('Body'));
        SkillGroupRec.SetRange(Code, 'GENERAL');
        Assert.IsTrue(SkillGroupRec.IsEmpty(), 'The test needs General to be missing.');

        // [WHEN] The ID of General is requested.
        GeneralId := SkillGroup.GetGeneralGroupId();

        // [THEN] General is created once with its default name and holds the skills without a group.
        SkillGroupRec.Get(GeneralId);
        Assert.AreEqual('General', SkillGroupRec.Name, 'General must have its default name.');
        Assert.AreNotEqual('', SkillGroupRec.Description, 'General must have its default description.');
        Assert.AreEqual(GeneralId, SkillGroup.GetGeneralGroupId(), 'General must be created only once.');
        Assert.AreEqual(GeneralId, SkillGroup.GetId('GENERAL'), 'GENERAL must resolve to the General group.');
        Assert.IsTrue(SkillGroup.Exists('GENERAL'), 'GENERAL must exist.');
        SkillGroup.GetSkills('GENERAL', SkillIds);
        Assert.IsTrue(SkillIds.Contains(SkillId), 'A skill without a group must be in General.');

        // [THEN] The name can change, but the code cannot, General cannot be deleted and skills cannot be added to it.
        GroupImpl.UpdateGroup(GeneralId, 'GENERAL', 'Everyone', 'Shared skills', GroupImpl.GetModuleId());
        SkillGroupRec.Get(GeneralId);
        Assert.AreEqual('Everyone', SkillGroupRec.Name, 'The name of General must be changeable.');
        Commit();
        asserterror GroupImpl.UpdateGroup(GeneralId, 'SHARED', 'Everyone', '', GroupImpl.GetModuleId());
        Assert.ExpectedError('The code of the General group cannot be changed.');
        asserterror GroupImpl.DeleteGroup(GeneralId, GroupImpl.GetModuleId());
        Assert.ExpectedError('cannot be deleted');
        SkillGroupRec.Get(GeneralId);
        asserterror SkillGroupRec.Delete(true);
        Assert.ExpectedError('cannot be deleted');
        asserterror GroupImpl.AddSkill(GeneralId, SkillId, GroupImpl.GetModuleId());
        Assert.ExpectedError('Skills cannot be added to the General group');
    end;

    [Test]
    procedure SkillCopyAndDeleteMaintainGroups()
    var
        SkillGroup: Codeunit "Business Skill Group";
        BusinessSkill: Codeunit "Business Skill";
        Builder: Codeunit "Business Skill Builder";
        GroupCodes: List of [Code[20]];
        SkillId: BigInteger;
        CopyId: BigInteger;
    begin
        // [SCENARIO] The builder assigns groups, a copy keeps the groups of its source and a deleted skill leaves its groups.
        Initialize();
        SkillGroup.Create('FIN', 'Finance', '');
        SkillId := Builder.Initialize('', 'Grouped', SecretStrSubstNo('Body')).SetManual(true).AddToGroup('FIN').Create();
        Assert.IsTrue(SkillGroup.HasSkill('FIN', SkillId), 'The builder must assign the skill to the group.');

        CopyId := BusinessSkillImpl.CopySkill(SkillId);
        Assert.IsTrue(SkillGroup.HasSkill('FIN', CopyId), 'The copy must be in the groups of its source.');

        BusinessSkill.Deactivate(SkillId);
        BusinessSkill.Delete(SkillId);
        SkillGroup.GetGroups(SkillId, GroupCodes);
        Assert.AreEqual(0, GroupCodes.Count(), 'A deleted skill must be removed from its groups.');
        Assert.IsTrue(SkillGroup.HasSkill('FIN', CopyId), 'Deleting a skill must not change other skills.');
    end;

    [Test]
    procedure AfterCreateSeesFinalGroupsAndCanRollback()
    var
        Skill: Record "Business Skill";
        Member: Record "Business Skill Group Member";
        History: Record "Bus Skill Content Version";
        Group: Codeunit "Business Skill Group";
        Builder: Codeunit "Business Skill Builder";
        Recorder: Codeunit "Business Skill Events Test";
        SkillId: BigInteger;
    begin
        // [SCENARIO] The final creation hook sees memberships, including on copy, and an error rolls back all creation effects.
        Initialize();
        Group.Create('FIN', 'Finance', '');
        Commit();
        BindSubscription(Recorder);
        SkillId := Builder.Initialize('', 'Grouped', SecretStrSubstNo('Body')).SetManual(true).AddToGroup('FIN').Create();
        Assert.AreEqual('FIN', Recorder.GetCreatedGroup(), 'Creation must report the final groups.');
        Assert.AreEqual(CurrentAppId(), Recorder.GetCreatedCaller(), 'Creation must report the builder caller.');
        BusinessSkillImpl.CopySkill(SkillId);
        Assert.AreEqual('FIN', Recorder.GetCreatedGroup(), 'Copy must assign groups before final creation authorization.');
        UnbindSubscription(Recorder);

        LibraryBusinessSkill.DeleteAll();
        Group.Create('FIN', 'Finance', '');
        Commit();
        Clear(Builder);
        Recorder.RejectCreation();
        BindSubscription(Recorder);
        asserterror Builder.Initialize('', 'Rejected', SecretStrSubstNo('Body')).SetManual(true).AddToGroup('FIN').Create();
        Assert.ExpectedError(RejectedErr);
        UnbindSubscription(Recorder);
        Assert.IsTrue(Skill.IsEmpty(), 'Rejected creation must roll back the skill.');
        Assert.IsTrue(Member.IsEmpty(), 'Rejected creation must roll back membership.');
        Assert.IsTrue(History.IsEmpty(), 'Rejected creation must roll back history.');
    end;

    internal procedure RejectCreation()
    begin
        RejectAfterCreate := true;
    end;

    internal procedure GetCreatedGroup(): Code[20]
    begin
        exit(CreatedGroupCode);
    end;

    internal procedure GetCreatedCaller(): Guid
    begin
        exit(CreatedCallerAppId);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Business Skill", 'OnAfterCreateSkill', '', false, false)]
    local procedure AfterCreateSkill(SkillId: BigInteger; CallerAppId: Guid)
    var
        Member: Record "Business Skill Group Member";
        SkillGroup: Record "Business Skill Group";
    begin
        Clear(CreatedGroupCode);
        Member.SetRange("Skill ID", SkillId);
        if Member.FindFirst() then
            if SkillGroup.Get(Member."Group ID") then
                CreatedGroupCode := SkillGroup.Code;
        CreatedCallerAppId := CallerAppId;
        if RejectAfterCreate then
            Error(RejectedErr);
    end;

    local procedure AddToNewGroup(SkillId: BigInteger; GroupCode: Code[20]; GroupName: Text[100])
    var
        SkillGroup: Codeunit "Business Skill Group";
    begin
        SkillGroup.Create(GroupCode, GroupName, '');
        SkillGroup.AddSkill(GroupCode, SkillId);
    end;

    local procedure CurrentAppId(): Guid
    var
        CurrentModule: ModuleInfo;
    begin
        NavApp.GetCurrentModuleInfo(CurrentModule);
        exit(CurrentModule.Id);
    end;

    local procedure ExtractZipText(var DataCompression: Codeunit "Data Compression"; EntryPath: Text): Text
    var
        TempBlob: Codeunit "Temp Blob";
        Input: InStream;
        Result: TextBuilder;
        Line: Text;
    begin
        DataCompression.ExtractEntry(EntryPath, TempBlob);
        TempBlob.CreateInStream(Input, TextEncoding::UTF8);
        while not Input.EOS() do begin
            Input.ReadText(Line);
            Result.Append(Line + LF());
        end;
        exit(Result.ToText());
    end;

    local procedure LF(): Text
    var
        LineFeed: Char;
    begin
        LineFeed := 10;
        exit(Format(LineFeed));
    end;

    local procedure BuildPlan(var DataCompression: Codeunit "Data Compression"; var TempImportBuffer: Record "Business Skill Import Buffer" temporary)
    var
        TempBlob: Codeunit "Temp Blob";
        Input: InStream;
    begin
        DataCompression.SaveZipArchive(TempBlob);
        DataCompression.CloseZipArchive();
        TempBlob.CreateInStream(Input);
        PackageImport.AddFile('skills.zip', Input, TempImportBuffer);
        PackageImport.FinalizePlan(TempImportBuffer);
    end;

    local procedure AddZipEntry(var DataCompression: Codeunit "Data Compression"; EntryPath: Text; Value: Text)
    var
        TempBlob: Codeunit "Temp Blob";
        Output: OutStream;
        Input: InStream;
    begin
        TempBlob.CreateOutStream(Output, TextEncoding::UTF8);
        Output.WriteText(Value);
        TempBlob.CreateInStream(Input, TextEncoding::UTF8);
        DataCompression.AddEntry(Input, EntryPath);
    end;

    local procedure SkillMarkdown(Name: Text; ExtraLine: Text): Text
    begin
        if ExtraLine <> '' then
            ExtraLine += LF();
        exit('---' + LF() + 'name: ' + Name + LF() + 'description: Imported skill' + LF() + ExtraLine + '---' + LF() + 'Body');
    end;

    local procedure GetGroup(Groups: JsonArray; Index: Integer): JsonObject
    var
        Token: JsonToken;
    begin
        Groups.Get(Index, Token);
        exit(Token.AsObject());
    end;

    local procedure GetJsonText(Values: JsonObject; ValueKey: Text): Text
    var
        Token: JsonToken;
    begin
        Values.Get(ValueKey, Token);
        exit(Token.AsValue().AsText());
    end;

    local procedure GetJsonObject(Values: JsonObject; ValueKey: Text): JsonObject
    var
        Token: JsonToken;
    begin
        Values.Get(ValueKey, Token);
        exit(Token.AsObject());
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

    internal procedure SetRejectTitle(Title: Text)
    begin
        RejectTitle := Title;
    end;

    internal procedure SetRejectGroupChangeType(ChangeType: Enum "Bus. Skill Group Change Type")
    begin
        RejectGroupChangeType := ChangeType;
        RejectGroupEnabled := true;
    end;

    internal procedure GetGroupChangeTypes(): Text
    begin
        exit(GroupChangeTypes);
    end;

    internal procedure GetAfterGroupChangeTypes(): Text
    begin
        exit(AfterGroupChangeTypes);
    end;


    internal procedure GetImportedGroups(): JsonArray
    begin
        exit(ImportedGroups);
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
        if RejectEnabled and (ChangeType = RejectChangeType) and ((RejectTitle = '') or (Skill.Title = RejectTitle)) then
            Error(RejectedErr);
        if ChangeTypes <> '' then
            ChangeTypes += ',';
        ChangeTypes += Format(ChangeType);
        LastCallerAppId := CallerAppId;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Business Skill", OnAfterImportSkill, '', false, false)]
    local procedure RecordImport(SkillId: BigInteger; SkillSystemId: Guid; Metadata: JsonObject; Groups: JsonArray)
    begin
        ImportedSkillId := SkillId;
        ImportedSkillSystemId := SkillSystemId;
        ImportedMetadata := Metadata;
        ImportedGroups := Groups;
    end;


    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Business Skill Group", OnBeforeChangeSkillGroup, '', false, false)]
    local procedure RecordOrRejectGroupChange(SkillGroup: Record "Business Skill Group"; SkillId: BigInteger; ChangeType: Enum "Bus. Skill Group Change Type"; CallerAppId: Guid)
    begin
        if RejectGroupEnabled and (ChangeType = RejectGroupChangeType) then
            Error(RejectedErr);
        if GroupChangeTypes <> '' then
            GroupChangeTypes += ',';
        GroupChangeTypes += Format(ChangeType);
        LastCallerAppId := CallerAppId;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Business Skill Group", OnAfterChangeSkillGroup, '', false, false)]
    local procedure RecordGroupChanged(SkillGroup: Record "Business Skill Group"; SkillId: BigInteger; ChangeType: Enum "Bus. Skill Group Change Type"; CallerAppId: Guid)
    begin
        if AfterGroupChangeTypes <> '' then
            AfterGroupChangeTypes += ',';
        AfterGroupChangeTypes += Format(ChangeType);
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
        PackageImport: Codeunit "Business Skill Package Import";
        RejectChangeType: Enum "Business Skill Change Type";
        RejectEnabled: Boolean;
        RejectAfterCreate: Boolean;
        CreatedGroupCode: Code[20];
        CreatedCallerAppId: Guid;
        ChangeTypes: Text;
        LastCallerAppId: Guid;
        DeletedSkillId: BigInteger;
        DeletedSkillSystemId: Guid;
        ImportedSkillId: BigInteger;
        ImportedSkillSystemId: Guid;
        ImportedMetadata: JsonObject;
        ImportedGroups: JsonArray;
        RejectTitle: Text;
        RejectGroupChangeType: Enum "Bus. Skill Group Change Type";
        RejectGroupEnabled: Boolean;
        GroupChangeTypes: Text;
        AfterGroupChangeTypes: Text;
        ExportMetadataKey: Text;
        ExportMetadataValue: Text;
        RejectedErr: Label 'Change rejected by subscriber.', Locked = true;
}
