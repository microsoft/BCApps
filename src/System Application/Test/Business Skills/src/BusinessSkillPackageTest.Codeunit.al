// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace System.Test.AI.BusinessSkills;

using System.AI.BusinessSkills;
using System.IO;
using System.TestLibraries.AI.BusinessSkills;
using System.TestLibraries.Utilities;
using System.Text;
using System.Utilities;

/// <summary>
/// Verifies the import of SKILL.md and zip files and the export of skills to the same layout.
/// </summary>
codeunit 130054 "Business Skill Package Test"
{
    Subtype = Test;
    TestType = IntegrationTest;
    TestPermissions = Disabled;
    RequiredTestIsolation = Codeunit;
    EventSubscriberInstance = Manual;

    trigger OnRun()
    begin
        // [FEATURE] [Business Skills] [Import] [Export]
    end;

    [Test]
    procedure MarkdownImportReadsFrontMatterAndPreservesBody()
    var
        TempImportBuffer: Record "Business Skill Import Buffer" temporary;
        Skill: Record "Business Skill";
        Body: Text;
    begin
        // [SCENARIO] A SKILL.md file creates an inactive manual skill with the name, description, version and body of the file.
        Initialize();
        Body := '# Instructions' + LF() + LF() + 'Keep **formatting** and trailing spaces  ' + LF() + '---' + LF() + '```xml' + LF() + '<tag>literal & text</tag>' + LF() + '```';
        AddMarkdownFile(TempImportBuffer, 'SKILL.md',
            '---' + LF() + 'name: review-sales' + LF() + 'description: >-' + LF() + '  Review sales orders.' + LF() + '  Use before release.' + LF() +
            'metadata:' + LF() + '  version: "v2.0"' + LF() + '---' + LF() + Body);

        Assert.AreEqual(1, PackageImport.ImportPlan(TempImportBuffer), 'One skill must be imported.');

        TempImportBuffer.FindFirst();
        Assert.AreEqual(TempImportBuffer.Result::Imported, TempImportBuffer.Result, 'The file must be imported without warnings.');
        Skill.Get(TempImportBuffer."Imported Skill ID");
        Assert.AreEqual('review-sales', Skill.Title, 'The name becomes the title.');
        Assert.AreEqual('Review sales orders. Use before release.', Skill.Description, 'The folded description is parsed.');
        Assert.AreEqual('v2.0', Skill.Version, 'metadata.version becomes the version.');
        Assert.IsTrue(Skill.Manual, 'Imported skills are manual.');
        Assert.AreEqual(Skill.Status::Inactive, Skill.Status, 'Imported skills are inactive.');
        // The import reads the file line by line, so the stored instructions use CRLF line endings.
        Assert.IsTrue(BusinessSkillImpl.ContentEquals(SecretStrSubstNo(Body.Replace(LF(), CRLF())), BusinessSkillImpl.GetContent(Skill)), 'Only the front matter is removed from the instructions.');
    end;

    [Test]
    procedure ExportDialogDescribesSelectedFormat()
    var
        ExportDialog: TestPage "Business Skill Export Dialog";
        StandardText: Text;
        ExportFormat: Enum "Business Skill Export Format";
    begin
        // [SCENARIO] The export dialog explains the selected format and updates the explanation when the format changes.
        ExportDialog.OpenEdit();
        StandardText := ExportDialog.FormatDescription.Value();
        Assert.IsTrue(StandardText.Contains('SKILL.md'), 'The default format explains the folders with SKILL.md files.');

        ExportDialog.Format.SetValue(ExportFormat::Xml);
        Assert.IsTrue(ExportDialog.FormatDescription.Value().Contains('XML'), 'Selecting XML explains the XML file.');
        Assert.AreNotEqual(StandardText, ExportDialog.FormatDescription.Value(), 'The explanation changes with the format.');
        ExportDialog.Close();
    end;

    [Test]
    procedure InvalidMarkdownIsReportedAsFailed()
    var
        TempImportBuffer: Record "Business Skill Import Buffer" temporary;
        Skill: Record "Business Skill";
    begin
        // [SCENARIO] Files that do not follow the standard are reported with the reason and do not create skills.
        Initialize();
        AddMarkdownFile(TempImportBuffer, 'plain.md', '# No front matter');
        AddMarkdownFile(TempImportBuffer, 'invalid-name.md', SkillText('Sales Review', 'Description'));
        AddMarkdownFile(TempImportBuffer, 'no-description.md', SkillText('no-description', ''));
        AddMarkdownFile(TempImportBuffer, 'long-description.md', SkillText('long-description', PadStr('', 1025, 'x')));
        AddMarkdownFile(TempImportBuffer, 'unclosed.md', '---' + LF() + 'name: unclosed');
        AddMarkdownFile(TempImportBuffer, 'invalid-yaml.md', '---' + LF() + 'name: [unterminated' + LF() + '---' + LF() + 'Body');

        Assert.AreEqual(0, PackageImport.ImportPlan(TempImportBuffer), 'No skill must be imported.');

        AssertResult(TempImportBuffer, 'plain.md', TempImportBuffer.Result::Failed, 'must start with YAML front matter');
        AssertResult(TempImportBuffer, 'invalid-name.md', TempImportBuffer.Result::Failed, 'The name Sales Review is not valid');
        AssertResult(TempImportBuffer, 'no-description.md', TempImportBuffer.Result::Failed, 'must contain a description');
        AssertResult(TempImportBuffer, 'long-description.md', TempImportBuffer.Result::Failed, 'must not exceed 1024 characters');
        AssertResult(TempImportBuffer, 'unclosed.md', TempImportBuffer.Result::Failed, 'invalid YAML front matter');
        AssertResult(TempImportBuffer, 'invalid-yaml.md', TempImportBuffer.Result::Failed, 'invalid YAML front matter');
        Assert.IsTrue(Skill.IsEmpty(), 'Invalid files must not create skills.');
    end;

    [Test]
    procedure ZipImportClassifiesFiles()
    var
        TempImportBuffer: Record "Business Skill Import Buffer" temporary;
        DataCompression: Codeunit "Data Compression";
    begin
        // [SCENARIO] A zip file in the plugin layout imports its skill files, reports other files and ignores operating system files.
        Initialize();
        DataCompression.CreateZipArchive();
        AddZipEntry(DataCompression, 'root-skill/SKILL.md', SkillText('root-skill', 'Root skill'));
        AddZipEntry(DataCompression, 'root-skill/reference.md', '# Reference');
        AddZipEntry(DataCompression, 'root-skill/script.py', 'print()');
        AddZipEntry(DataCompression, 'sales/skills/quote-review/SKILL.md', SkillText('quote-review', 'Quote review'));
        AddZipEntry(DataCompression, 'sales/skills/renamed/skill.md', SkillText('other-name', 'Renamed'));
        AddZipEntry(DataCompression, 'sales/skills/broken/SKILL.md', SkillText('Broken Name', 'Broken'));
        AddZipEntry(DataCompression, 'sales/README.md', '# Readme');
        AddZipEntry(DataCompression, 'loose.md', SkillText('loose', 'Loose skill'));
        AddZipEntry(DataCompression, '__MACOSX/root-skill/._SKILL.md', 'junk');
        AddZipEntry(DataCompression, 'sales/.DS_Store', 'junk');
        BuildPlan(DataCompression, TempImportBuffer);

        Assert.AreEqual(8, TempImportBuffer.Count(), 'Operating system files must be ignored.');
        AssertPlan(TempImportBuffer, 'root-skill/SKILL.md', TempImportBuffer.Action::Import, '');
        AssertPlan(TempImportBuffer, 'root-skill/reference.md', TempImportBuffer.Action::Skip, '');
        AssertPlan(TempImportBuffer, 'root-skill/script.py', TempImportBuffer.Action::"Not Supported", '');
        AssertPlan(TempImportBuffer, 'sales/skills/quote-review/SKILL.md', TempImportBuffer.Action::Import, 'sales');
        AssertPlan(TempImportBuffer, 'sales/skills/renamed/skill.md', TempImportBuffer.Action::Import, 'sales');
        AssertPlan(TempImportBuffer, 'sales/skills/broken/SKILL.md', TempImportBuffer.Action::Import, 'sales');
        AssertPlan(TempImportBuffer, 'sales/README.md', TempImportBuffer.Action::Skip, 'sales');
        AssertPlan(TempImportBuffer, 'loose.md', TempImportBuffer.Action::Import, '');

        Assert.AreEqual(4, PackageImport.ImportPlan(TempImportBuffer), 'The valid skill files must be imported.');

        AssertResult(TempImportBuffer, 'root-skill/SKILL.md', TempImportBuffer.Result::Imported, '');
        AssertResult(TempImportBuffer, 'root-skill/reference.md', TempImportBuffer.Result::Skipped, 'resource of a skill');
        AssertResult(TempImportBuffer, 'root-skill/script.py', TempImportBuffer.Result::"Not Imported", 'Only Markdown skill files');
        AssertResult(TempImportBuffer, 'sales/skills/quote-review/SKILL.md', TempImportBuffer.Result::Imported, '');
        AssertResult(TempImportBuffer, 'sales/skills/renamed/skill.md', TempImportBuffer.Result::Warning, 'differs from its folder name');
        AssertResult(TempImportBuffer, 'sales/skills/broken/SKILL.md', TempImportBuffer.Result::Failed, 'is not valid');
        AssertResult(TempImportBuffer, 'sales/README.md', TempImportBuffer.Result::Skipped, 'no skill front matter');
        AssertResult(TempImportBuffer, 'loose.md', TempImportBuffer.Result::Warning, 'Non-standard layout: expected loose/SKILL.md');
    end;

    [Test]
    procedure ZipImportFlatMarkdownSkills()
    var
        TempImportBuffer: Record "Business Skill Import Buffer" temporary;
        DataCompression: Codeunit "Data Compression";
    begin
        // [SCENARIO] Markdown files with skill front matter are proposed for import wherever they are; documents and skill resources are skipped.
        Initialize();
        DataCompression.CreateZipArchive();
        AddZipEntry(DataCompression, 'sales/skills/quote-review.md', SkillText('quote-review', 'Quote review'));
        AddZipEntry(DataCompression, 'sales/price-check.md', SkillText('other-name', 'Price check'));
        AddZipEntry(DataCompression, 'skills/general-skill.md', SkillText('general-skill', 'General'));
        AddZipEntry(DataCompression, 'sales/docs/guide.md', '# Guide');
        AddZipEntry(DataCompression, 'sales/skills/folder-skill/SKILL.md', SkillText('folder-skill', 'Folder skill'));
        AddZipEntry(DataCompression, 'sales/skills/folder-skill/references/nested.md', SkillText('nested', 'Nested'));
        AddZipEntry(DataCompression, 'sales/skills/bad-skill.md', SkillText('Bad Skill', 'Bad'));
        BuildPlan(DataCompression, TempImportBuffer);

        AssertPlan(TempImportBuffer, 'sales/skills/quote-review.md', TempImportBuffer.Action::Import, 'sales');
        AssertPlan(TempImportBuffer, 'sales/price-check.md', TempImportBuffer.Action::Import, 'sales');
        AssertPlan(TempImportBuffer, 'skills/general-skill.md', TempImportBuffer.Action::Import, '');
        AssertPlan(TempImportBuffer, 'sales/docs/guide.md', TempImportBuffer.Action::Skip, 'sales');
        AssertPlan(TempImportBuffer, 'sales/skills/folder-skill/SKILL.md', TempImportBuffer.Action::Import, 'sales');
        AssertPlan(TempImportBuffer, 'sales/skills/folder-skill/references/nested.md', TempImportBuffer.Action::Skip, 'sales');
        AssertPlan(TempImportBuffer, 'sales/skills/bad-skill.md', TempImportBuffer.Action::Import, 'sales');

        Assert.AreEqual(4, PackageImport.ImportPlan(TempImportBuffer), 'The flat and folder skills must be imported.');

        AssertResult(TempImportBuffer, 'sales/skills/quote-review.md', TempImportBuffer.Result::Warning, 'Non-standard layout: expected quote-review/SKILL.md');
        AssertResult(TempImportBuffer, 'sales/price-check.md', TempImportBuffer.Result::Warning, 'differs from its file name');
        AssertResult(TempImportBuffer, 'skills/general-skill.md', TempImportBuffer.Result::Warning, 'Non-standard layout');
        AssertResult(TempImportBuffer, 'sales/docs/guide.md', TempImportBuffer.Result::Skipped, 'no skill front matter');
        AssertResult(TempImportBuffer, 'sales/skills/folder-skill/SKILL.md', TempImportBuffer.Result::Imported, '');
        AssertResult(TempImportBuffer, 'sales/skills/folder-skill/references/nested.md', TempImportBuffer.Result::Skipped, 'resource of a skill');
        AssertResult(TempImportBuffer, 'sales/skills/bad-skill.md', TempImportBuffer.Result::Failed, 'is not valid');
    end;

    [Test]
    procedure SkippedFileCanBeImported()
    var
        TempImportBuffer: Record "Business Skill Import Buffer" temporary;
        DataCompression: Codeunit "Data Compression";
    begin
        // [SCENARIO] The user can import a valid Markdown file that is proposed to be skipped, but not an unsupported file.
        Initialize();
        DataCompression.CreateZipArchive();
        AddZipEntry(DataCompression, 'sales/skills/main/SKILL.md', SkillText('main', 'Main'));
        AddZipEntry(DataCompression, 'sales/skills/main/extra.md', SkillText('extra', 'Extra'));
        AddZipEntry(DataCompression, 'sales/data.csv', 'a,b');
        BuildPlan(DataCompression, TempImportBuffer);

        FindRow(TempImportBuffer, 'sales/data.csv');
        asserterror TempImportBuffer.Validate(Action, TempImportBuffer.Action::Import);
        Assert.ExpectedError('Only the action of a Markdown or XML file can be changed.');

        FindRow(TempImportBuffer, 'sales/skills/main/extra.md');
        Assert.AreEqual(TempImportBuffer.Action::Skip, TempImportBuffer.Action, 'A Markdown file in a skill folder must be proposed to be skipped.');
        TempImportBuffer.Validate(Action, TempImportBuffer.Action::Import);
        TempImportBuffer.Modify();
        TempImportBuffer.Reset();
        Assert.AreEqual(2, PackageImport.ImportPlan(TempImportBuffer), 'The overridden file must be imported.');
    end;

    [Test]
    procedure DuplicateNamesAreSkippedOrUpdateExisting()
    var
        TempImportBuffer: Record "Business Skill Import Buffer" temporary;
        Skill: Record "Business Skill";
        SkillId: BigInteger;
    begin
        // [SCENARIO] A file with the name of an existing skill is proposed to be skipped, and can update the existing manual skill.
        Initialize();
        SkillId := LibraryBusinessSkill.CreateSkill('review-sales', SecretStrSubstNo('Original'));
        AddMarkdownFile(TempImportBuffer, 'SKILL.md', SkillText('review-sales', 'Updated description'));

        TempImportBuffer.FindFirst();
        Assert.AreEqual(TempImportBuffer.Action::Skip, TempImportBuffer.Action, 'A duplicate must be proposed to be skipped.');
        Assert.AreEqual(SkillId, TempImportBuffer."Existing Skill ID", 'The existing manual skill must be found.');
        TempImportBuffer.Validate(Action, TempImportBuffer.Action::"Update Existing");
        TempImportBuffer.Modify();

        Assert.AreEqual(1, PackageImport.ImportPlan(TempImportBuffer), 'The existing skill must be updated.');

        Assert.AreEqual(1, Skill.Count(), 'Updating must not create another skill.');
        Skill.Get(SkillId);
        Assert.AreEqual('Updated description', Skill.Description, 'The description must be updated.');
        Assert.IsTrue(BusinessSkillImpl.ContentEquals(SecretStrSubstNo('Body'), BusinessSkillImpl.GetContent(Skill)), 'The content must be updated.');
    end;

    [Test]
    procedure SameSkillInSeveralGroupsCanBeCombined()
    var
        TempImportBuffer: Record "Business Skill Import Buffer" temporary;
        Skill: Record "Business Skill";
        DataCompression: Codeunit "Data Compression";
    begin
        // [SCENARIO] The same skill in several groups is reported, and the user can import it as one skill in all these groups.
        Initialize();
        DataCompression.CreateZipArchive();
        AddZipEntry(DataCompression, 'sales/skills/shared/SKILL.md', SkillText('shared', 'Shared'));
        AddZipEntry(DataCompression, 'finance/skills/shared/SKILL.md', SkillText('shared', 'Shared'));
        BuildPlan(DataCompression, TempImportBuffer);

        FindRow(TempImportBuffer, 'sales/skills/shared/SKILL.md');
        Assert.AreEqual(2, TempImportBuffer."Name Count", 'The duplicate name must be counted.');
        Assert.IsTrue(TempImportBuffer.Reason.Contains('finance'), 'The other group must be reported.');
        PackageImport.SetCombineGroups(TempImportBuffer, true);
        TempImportBuffer.Reset();

        Assert.AreEqual(1, PackageImport.ImportPlan(TempImportBuffer), 'One combined skill must be imported.');
        Assert.AreEqual(1, Skill.Count(), 'Only one skill must be created.');
        AssertResult(TempImportBuffer, 'finance/skills/shared/SKILL.md', TempImportBuffer.Result::Imported, 'Imported as one skill');
    end;

    [Test]
    procedure ExportWritesSkillFoldersAtRoot()
    var
        Selection: Record "Business Skill";
        TempImportBuffer: Record "Business Skill Import Buffer" temporary;
        DataCompression: Codeunit "Data Compression";
        TempBlob: Codeunit "Temp Blob";
        Input: InStream;
        Entries: List of [Text];
    begin
        // [SCENARIO] Without groups, the zip file has a <skill-name>/SKILL.md folder per skill with unique names, which imports again.
        Initialize();
        LibraryBusinessSkill.CreateSkill('Review Sales', SecretStrSubstNo('First'));
        LibraryBusinessSkill.CreateSkill('Review: Sales', SecretStrSubstNo('Second'));
        Selection.SetRange(Manual, true);
        Port.BuildExportZip(Selection, TempBlob);

        TempBlob.CreateInStream(Input);
        DataCompression.OpenZipArchive(Input, false);
        DataCompression.GetEntryList(Entries);
        DataCompression.CloseZipArchive();
        Assert.AreEqual(2, Entries.Count(), 'Each skill must have one entry.');
        Assert.IsTrue(Entries.Contains('review-sales/SKILL.md'), 'The skill name is the kebab-case title.');
        Assert.IsTrue(Entries.Contains('review-sales-2/SKILL.md'), 'Clashing names get a suffix.');

        TempBlob.CreateInStream(Input);
        PackageImport.AddFile('BusinessSkills.zip', Input, TempImportBuffer);
        PackageImport.FinalizePlan(TempImportBuffer);
        TempImportBuffer.SetRange("Is Valid", true);
        Assert.AreEqual(2, TempImportBuffer.Count(), 'The exported files must be valid SKILL.md files.');
        TempImportBuffer.SetRange(Action, TempImportBuffer.Action::Import);
        Assert.AreEqual(2, TempImportBuffer.Count(), 'The kebab-case names do not match the existing titles, so both files are proposed for import.');
    end;

    [Test]
    procedure FlatExportRoundTrips()
    var
        Selection: Record "Business Skill";
        TempImportBuffer: Record "Business Skill Import Buffer" temporary;
        Skill: Record "Business Skill";
        DataCompression: Codeunit "Data Compression";
        TempBlob: Codeunit "Temp Blob";
        Input: InStream;
        Entries: List of [Text];
    begin
        // [SCENARIO] A flat export writes skills/<skill-name>.md files that import again as the same skills.
        Initialize();
        LibraryBusinessSkill.CreateSkill('review-sales', 'Reviews sales', SecretStrSubstNo('First'));
        LibraryBusinessSkill.CreateSkill('skills', 'Clashing name', SecretStrSubstNo('Second'));
        Selection.SetRange(Manual, true);
        Port.BuildExportZip(Selection, TempBlob, true);

        TempBlob.CreateInStream(Input);
        DataCompression.OpenZipArchive(Input, false);
        DataCompression.GetEntryList(Entries);
        DataCompression.CloseZipArchive();
        Assert.AreEqual(2, Entries.Count(), 'Each skill must have one entry.');
        Assert.IsTrue(Entries.Contains('skills/review-sales.md'), 'Skills without groups are flat files in the root skills folder.');
        Assert.IsTrue(Entries.Contains('skills/skills.md'), 'Skill names inside the skills folder do not clash with it.');

        LibraryBusinessSkill.DeleteAll();
        TempBlob.CreateInStream(Input);
        PackageImport.AddFile('BusinessSkills.zip', Input, TempImportBuffer);
        PackageImport.FinalizePlan(TempImportBuffer);
        TempImportBuffer.SetRange(Action, TempImportBuffer.Action::Import);
        TempImportBuffer.SetRange("Group Code", '');
        Assert.AreEqual(2, TempImportBuffer.Count(), 'The flat files must be proposed for import without a group.');
        TempImportBuffer.Reset();
        Assert.AreEqual(2, PackageImport.ImportPlan(TempImportBuffer), 'The flat files must be imported.');

        Skill.SetRange(Title, 'review-sales');
        Skill.FindFirst();
        Assert.AreEqual('Reviews sales', Skill.Description, 'The description must round trip.');
        Assert.IsTrue(BusinessSkillImpl.ContentEquals(SecretStrSubstNo('First'), BusinessSkillImpl.GetContent(Skill)), 'The content must round trip.');
    end;

    [Test]
    procedure ExportIncludesAppOwnedGroupsAndSkills()
    var
        Selection: Record "Business Skill";
        SkillGroup: Codeunit "Business Skill Group";
        DataCompression: Codeunit "Data Compression";
        TempBlob: Codeunit "Temp Blob";
        Input: InStream;
        Entries: List of [Text];
        ExportedText: Text;
        SkillId: BigInteger;
    begin
        // [SCENARIO] App-owned skills and their groups are exported in the plugin layout with their groups and app identity.
        Initialize();
        SkillId := LibraryBusinessSkill.CreateAppOwnedSkill('APPSKILL', 'App skill', SecretStrSubstNo('App body'));
        SkillGroup.Create('APPGROUP', 'App group', '');
        SkillGroup.AddSkill('APPGROUP', SkillId);
        Selection.SetRange(ID, SkillId);
        Port.BuildExportZip(Selection, TempBlob);

        TempBlob.CreateInStream(Input);
        DataCompression.OpenZipArchive(Input, false);
        DataCompression.GetEntryList(Entries);
        Assert.IsTrue(Entries.Contains('appgroup/.claude-plugin/plugin.json'), 'The group of the app-owned skill must be exported.');
        Assert.IsTrue(Entries.Contains('appgroup/skills/app-skill/SKILL.md'), 'The app-owned skill must be exported in its group folder.');
        ExportedText := ExtractZipText(DataCompression, 'appgroup/skills/app-skill/SKILL.md');
        DataCompression.CloseZipArchive();
        Assert.IsTrue(ExportedText.Contains('businesscentral.groups: "APPGROUP"'), 'The group membership must be exported.');
        Assert.IsTrue(ExportedText.Contains('businesscentral.active: "'), 'The status must be exported under the businesscentral prefix.');
        Assert.IsFalse(ExportedText.Contains(' active: "'), 'The status must not be exported as a bare active key.');
        Assert.IsTrue(ExportedText.Contains('businesscentral.appId: "'), 'The owning app must be exported.');
        Assert.IsTrue(ExportedText.Contains('businesscentral.skillCode: "APPSKILL"'), 'The skill code must be exported.');
        Assert.IsTrue(ExportedText.Contains('App body'), 'The content must be exported.');
    end;

    [Test]
    procedure ReimportedAppOwnedSkillIsProposedAsNewManualSkill()
    var
        Selection: Record "Business Skill";
        TempImportBuffer: Record "Business Skill Import Buffer" temporary;
        Skill: Record "Business Skill";
        TempBlob: Codeunit "Temp Blob";
        Input: InStream;
        SkillId: BigInteger;
    begin
        // [SCENARIO] An exported app-owned skill that still exists is skipped by default and can only be imported as a new manual skill.
        Initialize();
        SkillId := LibraryBusinessSkill.CreateAppOwnedSkill('APPSKILL', 'App skill', SecretStrSubstNo('App body'));
        Selection.SetRange(ID, SkillId);
        Port.BuildExportZip(Selection, TempBlob);

        TempBlob.CreateInStream(Input);
        PackageImport.AddFile('BusinessSkills.zip', Input, TempImportBuffer);
        PackageImport.FinalizePlan(TempImportBuffer);
        FindRow(TempImportBuffer, 'app-skill/SKILL.md');
        Assert.AreEqual(TempImportBuffer.Action::Skip, TempImportBuffer.Action, 'An existing app-owned skill must be proposed to be skipped.');
        Assert.IsTrue(TempImportBuffer."Existing Skill ID" = 0, 'An app-owned skill must not be offered for update.');
        Assert.IsTrue(TempImportBuffer.Reason.Contains('The app-owned skill App skill already exists.'), 'Unexpected reason: ' + TempImportBuffer.Reason);
        TempImportBuffer.Validate(Action, TempImportBuffer.Action::Import);
        TempImportBuffer.Modify();

        TempImportBuffer.Reset();
        Assert.AreEqual(1, PackageImport.ImportPlan(TempImportBuffer), 'The file must be imported as a new skill.');
        Assert.AreEqual(2, Skill.Count(), 'The app-owned skill must be kept.');
        Skill.Get(SkillId);
        Assert.IsFalse(Skill.Manual, 'The app-owned skill must stay app-owned.');
        Skill.SetRange(Manual, true);
        Assert.AreEqual(1, Skill.Count(), 'The import must create a manual skill.');
    end;

    [Test]
    procedure ExportRequiresReadAccess()
    var
        Selection: Record "Business Skill";
        Policy: Codeunit "Business Skill Package Test";
        TempBlob: Codeunit "Temp Blob";
        SkillId: BigInteger;
    begin
        // [SCENARIO] Skills that the user cannot read cannot be exported.
        Initialize();
        SkillId := LibraryBusinessSkill.CreateAppOwnedSkill('APPSKILL', 'App skill', SecretStrSubstNo('App body'));
        Commit();
        Policy.SetHiddenSkill(SkillId);
        BindSubscription(Policy);
        Selection.SetRange(ID, SkillId);
        asserterror Port.BuildExportZip(Selection, TempBlob);
        Assert.ExpectedError('You do not have permission to read this business skill.');
        asserterror Port.ExportSkillToMarkdown(SkillId);
        Assert.ExpectedError('You do not have permission to read this business skill.');
        asserterror Port.BuildExportXml(Selection);
        Assert.ExpectedError('You do not have permission to read this business skill.');
        UnbindSubscription(Policy);
    end;

    [Test]
    procedure ExportRejectsDescriptionsOverSkillMarkdownLimit()
    var
        Selection: Record "Business Skill";
        TempBlob: Codeunit "Temp Blob";
        SkillId: BigInteger;
    begin
        // [SCENARIO] A description that SKILL.md cannot hold fails the export and names the skill, instead of producing a file the import rejects.
        Initialize();
        LibraryBusinessSkill.CreateSkill('Short description', SecretStrSubstNo('Body'));
        SkillId := LibraryBusinessSkill.CreateSkill('Long description', CopyStr(PadStr('', 1025, 'x'), 1, 2048), SecretStrSubstNo('Body'));
        Commit();
        Selection.SetRange(Manual, true);
        asserterror Port.BuildExportZip(Selection, TempBlob);
        Assert.ExpectedError('Skill Long description cannot be exported because its description is too long for a SKILL.md file. Length: 1025, maximum length: 1024.');

        asserterror Port.ExportSkillToMarkdown(SkillId);
        Assert.ExpectedError('a SKILL.md description must not exceed 1024 characters');
    end;

    [Test]
    procedure XmlExportRoundTripsGroupsAndLogos()
    var
        Selection: Record "Business Skill";
        Skill: Record "Business Skill";
        SkillGroupRec: Record "Business Skill Group";
        SkillLogo: Record "Business Skill Logo";
        BusinessSkill: Codeunit "Business Skill";
        SkillGroup: Codeunit "Business Skill Group";
        ExportedXml: SecretText;
        SkillId: BigInteger;
    begin
        // [SCENARIO] An XML export keeps the groups of the skills and the logos of skills and groups.
        // [GIVEN] A skill with a logo in a group with a logo.
        Initialize();
        SkillId := LibraryBusinessSkill.CreateSkill('Xml skill', SecretStrSubstNo('Xml body'));
        SkillGroup.Create('FIN', 'Finance', 'Finance skills');
        SkillGroup.AddSkill('FIN', SkillId);
        SkillGroup.SetLogo('FIN', GetLogoStream(), 'logo.png');
        BusinessSkill.SetLogo(SkillId, GetLogoStream(), 'logo.png');
        Selection.SetRange(ID, SkillId);

        // [WHEN] The skill is exported to XML, everything is deleted, and the XML is imported.
        ExportedXml := Port.BuildExportXml(Selection);
        Initialize();
        Assert.AreEqual(1, Port.ImportFromXml(ExportedXml), 'One skill must be imported.');

        // [THEN] The group, its logo, the membership and the skill logo are restored.
        Assert.IsTrue(SkillGroupRec.Get(SkillGroup.GetId('FIN')), 'The group must be created.');
        Assert.AreEqual('Finance', SkillGroupRec.Name, 'The group name must round trip.');
        Assert.AreEqual('Finance skills', SkillGroupRec.Description, 'The group description must round trip.');
        Assert.IsTrue(SkillGroupRec.Logo.HasValue(), 'The group logo must round trip.');
        Skill.SetRange(Title, 'Xml skill');
        Skill.FindFirst();
        Assert.IsTrue(SkillGroup.HasSkill('FIN', Skill.ID), 'The skill must be added to its group.');
        Assert.IsTrue(SkillLogo.Get(Skill.ID) and SkillLogo.Logo.HasValue(), 'The skill logo must round trip.');
    end;

    [Test]
    procedure ZipExportRoundTripsGroupLogo()
    var
        Selection: Record "Business Skill";
        TempImportBuffer: Record "Business Skill Import Buffer" temporary;
        SkillGroupRec: Record "Business Skill Group";
        SkillLogo: Record "Business Skill Logo";
        BusinessSkill: Codeunit "Business Skill";
        SkillGroup: Codeunit "Business Skill Group";
        DataCompression: Codeunit "Data Compression";
        TempBlob: Codeunit "Temp Blob";
        Input: InStream;
        Entries: List of [Text];
        ManifestText: Text;
        SkillText: Text;
        SkillId: BigInteger;
    begin
        // [SCENARIO] A zip export writes the group logo next to plugin.json and the skill logo next to SKILL.md, and the import sets them.
        // [GIVEN] A skill with a logo in a group with a logo.
        Initialize();
        SkillId := LibraryBusinessSkill.CreateSkill('Zip skill', SecretStrSubstNo('Zip body'));
        SkillGroup.Create('FIN', 'Finance', '');
        SkillGroup.AddSkill('FIN', SkillId);
        SkillGroup.SetLogo('FIN', GetLogoStream(), 'logo.png');
        BusinessSkill.SetLogo(SkillId, GetLogoStream(), 'logo.png');
        Selection.SetRange(ID, SkillId);

        // [WHEN] The skill is exported to a zip file.
        Port.BuildExportZip(Selection, TempBlob);

        // [THEN] The logo is in the group folder and named in the manifest.
        TempBlob.CreateInStream(Input);
        DataCompression.OpenZipArchive(Input, false);
        DataCompression.GetEntryList(Entries);
        Assert.IsTrue(Entries.Contains('fin/logo.png'), 'The group logo must be exported to the group folder.');
        Assert.IsTrue(Entries.Contains('fin/skills/zip-skill/logo.png'), 'The skill logo must be exported to the skill folder.');
        ManifestText := ExtractZipText(DataCompression, 'fin/.claude-plugin/plugin.json');
        SkillText := ExtractZipText(DataCompression, 'fin/skills/zip-skill/SKILL.md');
        DataCompression.CloseZipArchive();
        Assert.IsTrue(ManifestText.Contains('"logo":"logo.png"'), 'The manifest must name the logo: ' + ManifestText);
        Assert.IsTrue(SkillText.Contains('businesscentral.logo: "logo.png"'), 'The skill must name its logo: ' + SkillText);

        // [WHEN] Everything is deleted and the zip file is imported.
        Initialize();
        TempBlob.CreateInStream(Input);
        PackageImport.AddFile('BusinessSkills.zip', Input, TempImportBuffer);
        PackageImport.FinalizePlan(TempImportBuffer);

        // [THEN] The logos are not offered as files, and the group and the skill are created with their logos.
        TempImportBuffer.SetFilter(Path, '%1|%2', 'fin/logo.png', 'fin/skills/zip-skill/logo.png');
        Assert.IsTrue(TempImportBuffer.IsEmpty(), 'The logos must not be listed as files to import.');
        TempImportBuffer.Reset();
        Assert.AreEqual(1, PackageImport.ImportPlan(TempImportBuffer), 'One skill must be imported.');
        Assert.IsTrue(SkillGroupRec.Get(SkillGroup.GetId('FIN')), 'The group must be created.');
        Assert.IsTrue(SkillGroupRec.Logo.HasValue(), 'The group logo must be imported.');
        TempImportBuffer.SetRange("Is Skill File", true);
        TempImportBuffer.FindFirst();
        Assert.IsTrue(SkillLogo.Get(TempImportBuffer."Imported Skill ID") and SkillLogo.Logo.HasValue(), 'The skill logo must be imported.');
    end;

    local procedure Initialize()
    begin
        LibraryBusinessSkill.DeleteAll();
    end;

    local procedure GetLogoStream() LogoInStream: InStream
    var
        Base64Convert: Codeunit "Base64 Convert";
        LogoOutStream: OutStream;
    begin
        Clear(LogoTempBlob);
        LogoTempBlob.CreateOutStream(LogoOutStream);
        Base64Convert.FromBase64(LogoPngTok, LogoOutStream);
        LogoTempBlob.CreateInStream(LogoInStream);
    end;

    procedure SetHiddenSkill(SkillId: BigInteger)
    begin
        HiddenSkillId := SkillId;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Business Skill Access", 'OnCanReadSkill', '', false, false)]
    local procedure RestrictSkillReading(SkillId: BigInteger; var Allowed: Boolean)
    begin
        Allowed := Allowed and (SkillId <> HiddenSkillId);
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

    local procedure AddMarkdownFile(var TempImportBuffer: Record "Business Skill Import Buffer" temporary; FileName: Text; Value: Text)
    var
        TempBlob: Codeunit "Temp Blob";
        Output: OutStream;
        Input: InStream;
    begin
        TempBlob.CreateOutStream(Output, TextEncoding::UTF8);
        Output.WriteText(Value);
        TempBlob.CreateInStream(Input, TextEncoding::UTF8);
        PackageImport.AddFile(FileName, Input, TempImportBuffer);
        PackageImport.FinalizePlan(TempImportBuffer);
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

    local procedure FindRow(var TempImportBuffer: Record "Business Skill Import Buffer" temporary; Path: Text)
    begin
        TempImportBuffer.Reset();
        TempImportBuffer.SetRange(Path, Path);
        TempImportBuffer.FindFirst();
        TempImportBuffer.SetRange(Path);
    end;

    local procedure AssertPlan(var TempImportBuffer: Record "Business Skill Import Buffer" temporary; Path: Text; ExpectedAction: Enum "Business Skill Import Action"; ExpectedGroup: Text)
    begin
        FindRow(TempImportBuffer, Path);
        Assert.AreEqual(ExpectedAction, TempImportBuffer.Action, 'Unexpected proposed action for ' + Path);
        Assert.AreEqual(ExpectedGroup, TempImportBuffer."Group Code", 'Unexpected group for ' + Path);
        TempImportBuffer.Reset();
    end;

    local procedure AssertResult(var TempImportBuffer: Record "Business Skill Import Buffer" temporary; Path: Text; ExpectedResult: Enum "Business Skill Import Result"; ExpectedMessagePart: Text)
    begin
        FindRow(TempImportBuffer, Path);
        Assert.AreEqual(ExpectedResult, TempImportBuffer.Result, 'Unexpected result for ' + Path + ': ' + TempImportBuffer."Result Message");
        if ExpectedMessagePart <> '' then
            Assert.IsTrue(TempImportBuffer."Result Message".Contains(ExpectedMessagePart), 'Unexpected message for ' + Path + ': ' + TempImportBuffer."Result Message");
        TempImportBuffer.Reset();
    end;

    local procedure SkillText(Name: Text; Description: Text): Text
    var
        DescriptionLine: Text;
    begin
        if Description <> '' then
            DescriptionLine := 'description: ' + Description + LF();
        exit('---' + LF() + 'name: ' + Name + LF() + DescriptionLine + '---' + LF() + 'Body');
    end;

    local procedure CRLF(): Text
    var
        CarriageReturn: Char;
    begin
        CarriageReturn := 13;
        exit(Format(CarriageReturn) + LF());
    end;

    local procedure LF(): Text
    var
        LineFeed: Char;
    begin
        LineFeed := 10;
        exit(Format(LineFeed));
    end;

    var
        Assert: Codeunit "Library Assert";
        LibraryBusinessSkill: Codeunit "Library - Business Skill";
        BusinessSkillImpl: Codeunit "Business Skill Impl.";
        Port: Codeunit "Business Skill Port";
        PackageImport: Codeunit "Business Skill Package Import";
        LogoTempBlob: Codeunit "Temp Blob";
        HiddenSkillId: BigInteger;
        LogoPngTok: Label 'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==', Locked = true;
}
