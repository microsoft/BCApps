#pragma warning disable AA0247
codeunit 148057 "SAF-T Modification DK Tests"
#pragma warning restore AA0247
{
    Subtype = Test;
    TestType = IntegrationTest;
    TestPermissions = Disabled;

    trigger OnRun()
    begin
        // [FEATURE] [Audit File Export] [SAF-T] [SAF-T Modification DK]
    end;

    [Test]
    procedure TestGetStandardAccountsCSVForFourDigitStandardAccount()
    var
        StandardAccount: Record "Standard Account";
        AuditFileExportSetup: Record "Audit File Export Setup";
        CreateStandardDataSAFTDK: Codeunit "Create Standard Data SAF-T DK";
        Assert: Codeunit "Assert";
        StandardAccountType: Enum "Standard Account Type";
        ExpectedAccounts: Dictionary of [Text, Text];
        Result: Boolean;
        AccountNo: Text;
    begin
        // [FEATURE] [AI test]
        // [FEATURE] [RegF][DK] New Standard Chart of Accounts 2025
        // [SCENARIO] LoadStandardAccounts loads correct standard accounts for Four Digit Standard Account

        // [GIVEN] Standard Account Type is "Four Digit Standard Account"
        StandardAccountType := StandardAccountType::"Four Digit Standard Account";
        StandardAccount.DeleteAll();
        AuditFileExportSetup.DeleteAll();
        AuditFileExportSetup.Init();
        AuditFileExportSetup."Standard Account Type" := StandardAccountType;
        AuditFileExportSetup.Insert();

        // [GIVEN] Expected standard accounts (sample from beginning, middle, and end)
        ExpectedAccounts.Add('1010', 'Salg af varer og ydelser');
        ExpectedAccounts.Add('1050', 'Salg af varer udland, EU');
        ExpectedAccounts.Add('1100', 'Salg af varer udland, ikke-EU');
        ExpectedAccounts.Add('2850', 'Lønninger');
        ExpectedAccounts.Add('3000', 'Af- og nedskrivninger af erhvervede immaterielle anlægsaktiver');
        ExpectedAccounts.Add('5010', 'Goodwill, bogført værdi primo');
        ExpectedAccounts.Add('6000', 'Andre værdipapirer og kapitalandele');
        ExpectedAccounts.Add('7010', 'Hensættelser til udskudt skat');
        ExpectedAccounts.Add('8040', 'Øvrig anden gæld');
        ExpectedAccounts.Add('8070', 'Periodeafgrænsningsposter');
        ExpectedAccounts.Add('8080', 'Periodeafgrænsningsposter');

        // [WHEN] LoadStandardAccounts is called
        Result := CreateStandardDataSAFTDK.LoadStandardAccounts(StandardAccountType);

        // [THEN] The method returns true
        Assert.IsTrue(Result, 'LoadStandardAccounts should return true.');

        // [THEN] Standard Accounts are loaded correctly
        StandardAccount.SetRange(Type, StandardAccountType);
        Assert.RecordCount(StandardAccount, 335);
        Assert.RecordIsNotEmpty(StandardAccount);
        foreach AccountNo in ExpectedAccounts.Keys do begin
            StandardAccount.Get(StandardAccountType, '', AccountNo);
            Assert.AreEqual(ExpectedAccounts.Get(AccountNo), StandardAccount.Description, 'Account ' + AccountNo + ' description is incorrect.');
        end;
    end;

    [Test]
    procedure TestGetStandardAccountsCSVForStandardAccountsDecember2025()
    var
        StandardAccount: Record "Standard Account";
        AuditFileExportSetup: Record "Audit File Export Setup";
        CreateStandardDataSAFTDK: Codeunit "Create Standard Data SAF-T DK";
        Assert: Codeunit "Assert";
        StandardAccountType: Enum "Standard Account Type";
        ExpectedAccounts: Dictionary of [Text, Text];
        Result: Boolean;
        AccountNo: Text;
    begin
        // [FEATURE] [AI test]
        // [FEATURE] [RegF][DK] New Standard Chart of Accounts 2025
        // [SCENARIO] LoadStandardAccounts loads correct standard accounts for Standard Account 2025

        // [GIVEN] Standard Account Type is "Standard Account 2025"
        StandardAccountType := StandardAccountType::"Standard Account 2025";
        StandardAccount.DeleteAll();
        AuditFileExportSetup.DeleteAll();
        AuditFileExportSetup.Init();
        AuditFileExportSetup."Standard Account Type" := StandardAccountType;
        AuditFileExportSetup.Insert();

        // [GIVEN] Expected standard accounts (sample from beginning, middle, and end)
        ExpectedAccounts.Add('1010', 'Salg af varer og ydelser');
        ExpectedAccounts.Add('1050', 'Salg af varer udland, EU');
        ExpectedAccounts.Add('1100', 'Salg af varer udland, ikke-EU');
        ExpectedAccounts.Add('1210', 'Salgsrabatter');
        ExpectedAccounts.Add('2845', 'AM Bidragspligtig A-Indkomst');
        ExpectedAccounts.Add('3000', 'Af- og nedskrivninger af erhvervede immaterielle anlægsaktiver');
        ExpectedAccounts.Add('5010', 'Færdiggjort udviklingsprojekter, herunder patenter og lignende rettigheder, der stammer fra udviklingsprojekter, Kostpris primo');
        ExpectedAccounts.Add('6000', 'Andre værdipapirer og kapitalandele');
        ExpectedAccounts.Add('7010', 'Hensættelser til udskudt skat');
        ExpectedAccounts.Add('8040', 'Øvrig anden gæld');
        ExpectedAccounts.Add('9999', 'PASSIVER I ALT');

        // [WHEN] LoadStandardAccounts is called
        Result := CreateStandardDataSAFTDK.LoadStandardAccounts(StandardAccountType);

        // [THEN] The method returns true
        Assert.IsTrue(Result, 'LoadStandardAccounts should return true.');

        // [THEN] Standard Accounts are loaded correctly
        StandardAccount.SetRange(Type, StandardAccountType);
        Assert.RecordCount(StandardAccount, 604);
        Assert.RecordIsNotEmpty(StandardAccount);
        foreach AccountNo in ExpectedAccounts.Keys do begin
            StandardAccount.Get(StandardAccountType, '', AccountNo);
            Assert.AreEqual(ExpectedAccounts.Get(AccountNo), StandardAccount.Description, 'Account ' + AccountNo + ' description is incorrect.');
        end;
    end;

    [Test]
    procedure TestLoadStandardTaxCodesForFourDigitStandardAccount()
    var
        AuditFileExportSetup: Record "Audit File Export Setup";
        VATReportingCode: Record "VAT Reporting Code";
        CreateStandardDataSAFTDK: Codeunit "Create Standard Data SAF-T DK";
        Assert: Codeunit Assert;
        StandardAccountType: Enum "Standard Account Type";
        ExpectedTaxCodes: Dictionary of [Text, Text];
        Result: Boolean;
        TaxCode: Text;
    begin
        // [FEATURE] [AI test]
        // [FEATURE] [RegF][DK] New Standard Chart of Accounts 2025
        // [SCENARIO] LoadStandardTaxCodes loads correct tax codes for Four Digit Standard Account

        // [GIVEN] Audit File Export Setup with "Four Digit Standard Account"
        AuditFileExportSetup.DeleteAll();
        VATReportingCode.DeleteAll();
        AuditFileExportSetup.Init();
        AuditFileExportSetup."Standard Account Type" := StandardAccountType::"Four Digit Standard Account";
        AuditFileExportSetup.Insert();

        // [GIVEN] Expected tax codes and descriptions
        ExpectedTaxCodes.Add('S1', 'Salgsmoms (udgående moms)');
        ExpectedTaxCodes.Add('S0', 'Skal som udgangspunkt medtages i rubrik C, hvis feks. skibe i udenrigsfart, salg af aviser');
        ExpectedTaxCodes.Add('S%', 'Skal ikke medtages i angivelsen');
        ExpectedTaxCodes.Add('SMF', 'Skal ikke medtages i angivelsen');
        ExpectedTaxCodes.Add('Sbrugt', 'Salgsmoms (udgående moms)');
        ExpectedTaxCodes.Add('Smargin', 'Salgsmoms (udgående moms)');
        ExpectedTaxCodes.Add('Smotor', 'Salgsmoms (udgående moms)');
        ExpectedTaxCodes.Add('Sleasing', 'Salgsmoms (udgående moms)');
        ExpectedTaxCodes.Add('Skunstnere', 'Salgsmoms (udgående moms)');
        ExpectedTaxCodes.Add('Slokal', 'Skal ikke medtages i angivelsen');
        ExpectedTaxCodes.Add('S2', 'Rubrik B - varer');
        ExpectedTaxCodes.Add('S7', 'Rubrik B - oplysninger, der ikke skal indberettes til "EU-salg uden moms"');
        ExpectedTaxCodes.Add('S3', 'Rubrik B - ydelser');
        ExpectedTaxCodes.Add('SMFEU', 'Skal ikke medtages i angivelsen');
        ExpectedTaxCodes.Add('S4', 'Rubrik C - eksport udenfor EU');
        ExpectedTaxCodes.Add('S5', 'Rubrik C - eksport udenfor EU');
        ExpectedTaxCodes.Add('S6', 'Skal ikke medtages i angivelsen');
        ExpectedTaxCodes.Add('K1', 'Købsmoms (indgående moms)');
        ExpectedTaxCodes.Add('K3', 'Købsmoms (indgående moms - skønsmæssig andel)');
        ExpectedTaxCodes.Add('K0', 'Skal ikke medtages i angivelsen');
        ExpectedTaxCodes.Add('K7', 'Købsmoms (indgående moms 66,6%)');
        ExpectedTaxCodes.Add('K5A', 'Købsmoms (indgående moms 50%)');
        ExpectedTaxCodes.Add('K5B', 'Købsmoms (indgående moms 50% af "pro rata")');
        ExpectedTaxCodes.Add('KL1', 'Købsmoms (indgående moms 33,3%)');
        ExpectedTaxCodes.Add('K25A', 'Købsmoms (indgående moms 25%)');
        ExpectedTaxCodes.Add('K25B', 'Købsmoms (indgående moms 25% af "pro rata")');
        ExpectedTaxCodes.Add('KL2', 'Købsmoms (indgående moms - faktura fradrag)');
        ExpectedTaxCodes.Add('KL3', 'Købsmoms (indgående moms - faktura pro rata fradrag)');
        ExpectedTaxCodes.Add('K2', 'Købsmoms (indgående moms - omsætningsfordeling)');
        ExpectedTaxCodes.Add('K6', 'Købsmoms (indgående moms - omsætningsfordeling i sektoren)');
        ExpectedTaxCodes.Add('K4', 'Købsmoms (indgående moms - forholdsmæssig andel)');
        ExpectedTaxCodes.Add('K-brugtmoms', 'Indgår i særligt beregningsgrundlag');
        ExpectedTaxCodes.Add('K-marginmoms', 'Indgår i særligt beregningsgrundlag');
        ExpectedTaxCodes.Add('K-brugtbil', 'Indgår i særligt beregningsgrundlag');
        ExpectedTaxCodes.Add('K-leasingbil', 'Indgår i særligt beregningsgrundlag');
        ExpectedTaxCodes.Add('K-DK0-1', 'Salgsmoms (udgående) og købsmoms (indgående moms)');
        ExpectedTaxCodes.Add('K-DKO-2', 'Salgsmoms og købsmoms ( indgående moms omsætningsfordeling)');
        ExpectedTaxCodes.Add('K-DKO-3', 'Salgsmoms og købsmoms (indgående moms skønsmæssig andel)');
        ExpectedTaxCodes.Add('K-DKO-0', 'Salgsmoms (udgående moms)');
        ExpectedTaxCodes.Add('K-DKO-4', 'Salgsmoms og købsmoms ( indgående moms arealfordeling)');
        ExpectedTaxCodes.Add('K-LokalMoms', 'Tilbagesøgning efter refusionsordningsreglerne');
        ExpectedTaxCodes.Add('K-DKO-I', 'Refusionsordning');
        ExpectedTaxCodes.Add('K-EU-V-1', 'Moms af varekøb i udlandet (både EU og lande uden for EU) og Købsmoms (indgående moms)');
        ExpectedTaxCodes.Add('K-EU-V-3', 'Moms af varekøb i udlandet (både EU og lande uden for EU) og Købsmoms (indgående moms - skønsmæssig andel)');
        ExpectedTaxCodes.Add('K-EU-V-0', 'Moms af varekøb i udlandet (både EU og lande uden for EU)');
        ExpectedTaxCodes.Add('K-EU-V-2', 'Moms af varekøb i udlandet (både EU og lande uden for EU) og Købsmoms (indgående moms - omsætningsfordeling)');
        ExpectedTaxCodes.Add('K-EU-V-4', 'Moms af varekøb i udlandet (både EU og lande uden for EU)  samt Købsmoms (indgående moms - forholdsmæssig andel)');
        ExpectedTaxCodes.Add('K-EU-Y-1', 'Moms af ydelseskøb i udlandet med omvendt betalingspligt og Købsmoms (indgående moms)');
        ExpectedTaxCodes.Add('K-EU-Y-3', 'Moms af ydelseskøb i udlandet med omvendt betalingspligt og Købsmoms (indgående moms - skønsmæssig andel)');
        ExpectedTaxCodes.Add('K-EU-Y-0', 'Moms af ydelseskøb i udlandet med omvendt betalingspligt');
        ExpectedTaxCodes.Add('K-EU-Y-2', 'Moms af ydelseskøb i udlandet med omvendt betalingspligt og Købsmoms (indgående moms - omsætningsfordeling)');
        ExpectedTaxCodes.Add('K-EU-Y-4', 'Moms af ydelseskøb i udlandet med omvendt betalingspligt og Købsmoms (indgående moms - forholdsmæssig andel)');
        ExpectedTaxCodes.Add('KL-EU-2', 'Købsmoms (indgående moms - faktura fradrag)');
        ExpectedTaxCodes.Add('KL-EU-3', 'Købsmoms (indgående moms - faktura pro rata fradrag)');
        ExpectedTaxCodes.Add('K-EU-Y-L1', 'Moms af ydelseskøb i udlandet med omvendt betalingspligt samt Købsmoms (indgående moms 33,3%)');
        ExpectedTaxCodes.Add('K-EU-MF', 'Skal ikke medtages i angivelsen');
        ExpectedTaxCodes.Add('K-%EU-V-1', 'Moms af varekøb i udlandet (både EU og lande uden for EU) og Købsmoms (indgående moms)');
        ExpectedTaxCodes.Add('K-%EU-V-3', 'Moms af varekøb i udlandet (både EU og lande uden for EU) og Købsmoms (indgående moms - skønsmæssig andel)');
        ExpectedTaxCodes.Add('K-%EU-V-0', 'Moms af varekøb i udlandet (både EU og lande uden for EU)');
        ExpectedTaxCodes.Add('K-%EU-V-2', 'Moms af varekøb i udlandet (både EU og lande uden for EU) og Købsmoms (indgående moms - omsætningsfordeling)');
        ExpectedTaxCodes.Add('K-%EU-V-4', 'Moms af varekøb i udlandet (både EU og lande uden for EU) og Købsmoms (indgående moms - forholdsmæssig andel)');
        ExpectedTaxCodes.Add('K-%EU-Y-1', 'Moms af ydelseskøb i udlandet med omvendt betalingspligt og Købsmoms (indgående moms)');
        ExpectedTaxCodes.Add('K-%EU-Y-3', 'Moms af ydelseskøb i udlandet med omvendt betalingspligt og Købsmoms (indgående moms - skønsmæssig andel)');
        ExpectedTaxCodes.Add('K-%EU-Y-0', 'Moms af ydelseskøb i udlandet med omvendt betalingspligt');
        ExpectedTaxCodes.Add('K-%EU-Y-2', 'Moms af ydelseskøb i udlandet med omvendt betalingspligt og Købsmoms (indgående moms - omsætningsfordeling)');
        ExpectedTaxCodes.Add('K-%EU-Y-4', 'Moms af ydelseskøb i udlandet med omvendt betalingspligt og Købsmoms (indgående moms - forholdsmæssig andel)');

        // [WHEN] LoadStandardTaxCodes is called
        Result := CreateStandardDataSAFTDK.LoadStandardTaxCodes();

        // [THEN] The method returns true
        Assert.IsTrue(Result, 'LoadStandardTaxCodes should return true.');

        // [THEN] VAT Reporting Codes are loaded correctly
        foreach TaxCode in ExpectedTaxCodes.Keys do begin
            VATReportingCode.Get(TaxCode);
            Assert.AreEqual(ExpectedTaxCodes.Get(TaxCode), VATReportingCode.Description, 'Tax code ' + TaxCode + ' description is incorrect.');
        end;
    end;

    [Test]
    procedure TestLoadStandardTaxCodesForStandardAccount2025()
    var
        AuditFileExportSetup: Record "Audit File Export Setup";
        VATReportingCode: Record "VAT Reporting Code";
        CreateStandardDataSAFTDK: Codeunit "Create Standard Data SAF-T DK";
        Assert: Codeunit Assert;
        StandardAccountType: Enum "Standard Account Type";
        ExpectedTaxCodes: Dictionary of [Text, Text];
        Result: Boolean;
        TaxCode: Text;
    begin
        // [FEATURE] [AI test]
        // [FEATURE] [RegF][DK] New Standard Chart of Accounts 2025
        // [SCENARIO] LoadStandardTaxCodes loads correct tax codes for Standard Account 2025

        // [GIVEN] Audit File Export Setup with "Standard Account 2025"
        AuditFileExportSetup.DeleteAll();
        VATReportingCode.DeleteAll();
        AuditFileExportSetup.Init();
        AuditFileExportSetup."Standard Account Type" := StandardAccountType::"Standard Account 2025";
        AuditFileExportSetup.Insert();

        // [GIVEN] Expected tax codes and descriptions for 2025
        ExpectedTaxCodes.Add('S01', 'Salgsmoms (udgående moms)');
        ExpectedTaxCodes.Add('S02', 'Skal som udgangspunkt medtages i rubrik C, hvis feks. skibe i udenrigsfart, salg af aviser');
        ExpectedTaxCodes.Add('S81', 'Skal ikke medtages i angivelsen');
        ExpectedTaxCodes.Add('S82', 'Skal ikke medtages i angivelsen');
        ExpectedTaxCodes.Add('S83', 'Salgsmoms (udgående moms)');
        ExpectedTaxCodes.Add('S84', 'Salgsmoms (udgående moms)');
        ExpectedTaxCodes.Add('S85', 'Salgsmoms (udgående moms)');
        ExpectedTaxCodes.Add('S86', 'Salgsmoms (udgående moms)');
        ExpectedTaxCodes.Add('S87', 'Salgsmoms (udgående moms)');
        ExpectedTaxCodes.Add('S88', 'Skal ikke medtages i angivelsen');
        ExpectedTaxCodes.Add('S21', 'Rubrik B - varer');
        ExpectedTaxCodes.Add('S22', 'Rubrik B - oplysninger, der ikke skal indberettes til "EU-salg uden moms"');
        ExpectedTaxCodes.Add('S23', 'Rubrik B - ydelser');
        ExpectedTaxCodes.Add('S24', 'Skal ikke medtages i angivelsen');
        ExpectedTaxCodes.Add('S25', 'Skal ikke medtages på momsangivelsen, men som trekantshandel på EU-salgsangivelsen');
        ExpectedTaxCodes.Add('S41', 'Rubrik C - eksport udenfor EU.');
        ExpectedTaxCodes.Add('S42', 'Rubrik C - eksport udenfor EU.');
        ExpectedTaxCodes.Add('S43', 'Skal ikke medtages i angivelsen');
        ExpectedTaxCodes.Add('S61', 'OSS angivelsen + momsangivelsens rubrik C');
        ExpectedTaxCodes.Add('S62', 'OSS angivelsen + Rubrik B - oplysninger der ikke skal indberettes til "EU-salg uden moms"');
        ExpectedTaxCodes.Add('S63', 'OSS angivelsen + Rubrik C');
        ExpectedTaxCodes.Add('S64', 'OSS angivelsen (skal ikke angives på momsangivelsen)');
        ExpectedTaxCodes.Add('S65', 'OSS angivelsen + rubrik A  - varer');
        ExpectedTaxCodes.Add('K010', 'Købsmoms (indgående moms)');
        ExpectedTaxCodes.Add('K020', 'Købsmoms (indgående moms - skønsmæssig andel)');
        ExpectedTaxCodes.Add('K030', 'Skal ikke medtages i angivelsen');
        ExpectedTaxCodes.Add('K610', 'Købsmoms (indgående moms 66,6%)');
        ExpectedTaxCodes.Add('K040', 'Købsmoms (indgående moms 50%)');
        ExpectedTaxCodes.Add('K050', 'Købsmoms (indgående moms 50% af "pro rata")');
        ExpectedTaxCodes.Add('K060', 'Købsmoms (indgående moms 33,3%)');
        ExpectedTaxCodes.Add('K070', 'Købsmoms (indgående moms 25%)');
        ExpectedTaxCodes.Add('K080', 'Købsmoms (indgående moms 25% af "pro rata")');
        ExpectedTaxCodes.Add('K090', 'Købsmoms (indgående moms - faktura fradrag)');
        ExpectedTaxCodes.Add('K100', 'Købsmoms (indgående moms - faktura pro rata fradrag)');
        ExpectedTaxCodes.Add('K110', 'Købsmoms (indgående moms - omsætningsfordeling)');
        ExpectedTaxCodes.Add('K120', 'Købsmoms (indgående moms - omsætningsfordeling i sektoren)');
        ExpectedTaxCodes.Add('K130', 'Købsmoms (indgående moms - forholdsmæssig andel)');
        ExpectedTaxCodes.Add('K620', 'Indgår i særligt beregningsgrundlag');
        ExpectedTaxCodes.Add('K630', 'Indgår i særligt beregningsgrundlag');
        ExpectedTaxCodes.Add('K640', 'Indgår i særligt beregningsgrundlag');
        ExpectedTaxCodes.Add('K650', 'Indgår i særligt beregningsgrundlag');
        ExpectedTaxCodes.Add('K660', 'Salgsmoms (udgående) og købsmoms (indgående moms)');
        ExpectedTaxCodes.Add('K670', 'Salgsmoms og købsmoms ( indgående moms omsætningsfordeling)');
        ExpectedTaxCodes.Add('K680', 'Salgsmoms og købsmoms (indgående moms skønsmæssig andel)');
        ExpectedTaxCodes.Add('K690', 'Salgsmoms (udgående moms)');
        ExpectedTaxCodes.Add('K700', 'Salgsmoms og købsmoms ( indgående moms arealfordeling)');
        ExpectedTaxCodes.Add('K710', 'Tilbagesøgning efter refusionsordningsreglerne');
        ExpectedTaxCodes.Add('K720', 'Angives ikke på momsangivelsen - indgår i opgørelsen ved refusionsordning');
        ExpectedTaxCodes.Add('K210', 'Varer + Moms af varekøb i udlandet (både EU og lande uden for EU) og Købsmoms (indgående moms)');
        ExpectedTaxCodes.Add('K220', 'Varer + Moms af varekøb i udlandet (både EU og lande uden for EU) og Købsmoms (indgående moms)');
        ExpectedTaxCodes.Add('K230', 'Varer + Moms af varekøb i udlandet (både EU og lande uden for EU)');
        ExpectedTaxCodes.Add('K240', 'Varer + Moms af varekøb i udlandet (både EU og lande uden for EU) og Købsmoms (indgående moms)');
        ExpectedTaxCodes.Add('K250', 'Varer + Moms af varekøb i udlandet (både EU og lande uden for EU)  samt Købsmoms (indgående moms)');
        ExpectedTaxCodes.Add('K260', 'Ydelser + Moms af ydelseskøb i udlandet med omvendt betalingspligt og Købsmoms (indgående moms)');
        ExpectedTaxCodes.Add('K270', 'Ydelser + Moms af ydelseskøb i udlandet med omvendt betalingspligt og Købsmoms (indgående moms)');
        ExpectedTaxCodes.Add('K280', 'Ydelser + Moms af ydelseskøb i udlandet med omvendt betalingspligt');
        ExpectedTaxCodes.Add('K290', 'Ydelser + Moms af ydelseskøb i udlandet med omvendt betalingspligt og Købsmoms (indgående moms - omsætningsfordeling)');
        ExpectedTaxCodes.Add('K300', 'Ydelser + Moms af ydelseskøb i udlandet med omvendt betalingspligt og Købsmoms (indgående moms - forholdsmæssig andel)');
        ExpectedTaxCodes.Add('K310', 'Ydelser + Moms af ydelseskøb i udlandet med omvendt betalingspligt og Købsmoms (indgående moms)');
        ExpectedTaxCodes.Add('K320', 'Ydelser + Moms af ydelseskøb i udlandet med omvendt betalingspligt og Købsmoms (indgående moms)');
        ExpectedTaxCodes.Add('K330', 'Ydelser + Moms af ydelseskøb i udlandet med omvendt betalingspligt samt Købsmoms (indgående moms 33,3%)');
        ExpectedTaxCodes.Add('K340', 'Skal ikke medtages i angivelsen');
        ExpectedTaxCodes.Add('K410', 'Moms af varekøb i udlandet (både EU og lande uden for EU) og Købsmoms (indgående moms)');
        ExpectedTaxCodes.Add('K420', 'Moms af varekøb i udlandet (både EU og lande uden for EU) og Købsmoms (indgående moms - skønsmæssig andel)');
        ExpectedTaxCodes.Add('K430', 'Moms af varekøb i udlandet (både EU og lande uden for EU)');
        ExpectedTaxCodes.Add('K440', 'Moms af varekøb i udlandet (både EU og lande uden for EU) og Købsmoms (indgående moms - omsætningsfordeling)');
        ExpectedTaxCodes.Add('K450', 'Moms af varekøb i udlandet (både EU og lande uden for EU) og Købsmoms (indgående moms - forholdsmæssig andel)');
        ExpectedTaxCodes.Add('K460', 'Moms af ydelseskøb i udlandet med omvendt betalingspligt og Købsmoms (indgående moms)');
        ExpectedTaxCodes.Add('K470', 'Moms af ydelseskøb i udlandet med omvendt betalingspligt og Købsmoms (indgående moms - skønsmæssig andel)');
        ExpectedTaxCodes.Add('K480', 'Moms af ydelseskøb i udlandet med omvendt betalingspligt');
        ExpectedTaxCodes.Add('K490', 'Moms af ydelseskøb i udlandet med omvendt betalingspligt og Købsmoms (indgående moms - omsætningsfordeling)');
        ExpectedTaxCodes.Add('K500', 'Moms af ydelseskøb i udlandet med omvendt betalingspligt og Købsmoms (indgående moms - forholdsmæssig andel)');

        // [WHEN] LoadStandardTaxCodes is called
        Result := CreateStandardDataSAFTDK.LoadStandardTaxCodes();

        // [THEN] The method returns true
        Assert.IsTrue(Result, 'LoadStandardTaxCodes should return true.');

        // [THEN] VAT Reporting Codes are loaded correctly
        foreach TaxCode in ExpectedTaxCodes.Keys do begin
            VATReportingCode.Get(TaxCode);
            Assert.AreEqual(ExpectedTaxCodes.Get(TaxCode), VATReportingCode.Description, 'Tax code ' + TaxCode + ' description is incorrect.');
        end;
    end;

    [Test]
    [HandlerFunctions('SendNotificationHandler')]
    procedure NotificationShownForFourDigitStandardAccount()
    var
        AuditFileExportSetup: Record "Audit File Export Setup";
        MyNotifications: Record "My Notifications";
        AuditFileExportDocuments: TestPage "Audit File Export Documents";
    begin
        // [FEATURE] [AI test]
        // [FEATURE] [RegF][DK] New Standard Chart of Accounts 2025
        // [SCENARIO] Notification is shown when Audit File Export Setup has "Four Digit Standard Account"

        // [GIVEN] Audit File Export Setup with Standard Account Type "Four Digit Standard Account", notification not disabled
        AuditFileExportSetup.DeleteAll();
        AuditFileExportSetup.Init();
        AuditFileExportSetup."Standard Account Type" := AuditFileExportSetup."Standard Account Type"::"Four Digit Standard Account";
        AuditFileExportSetup.Insert();

        MyNotifications.SetRange("Notification Id", GetStandardAccount2025NotificationId());
        MyNotifications.DeleteAll();

        LibraryVariableStorage.Clear();
        LibraryVariableStorage.Enqueue(StandardAccount2025AvailableMsg);

        // [WHEN] User opens "Audit File Export Documents" page
        AuditFileExportDocuments.OpenView();

        // [THEN] Notification with message 'New standard account type is available for year 2025.' is sent
        // Verified in SendNotificationHandler
        AuditFileExportDocuments.Close();
        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    procedure NotificationNotShownWhenSetupNotExists()
    var
        AuditFileExportSetup: Record "Audit File Export Setup";
        AuditFileExportDocuments: TestPage "Audit File Export Documents";
    begin
        // [FEATURE] [AI test]
        // [FEATURE] [RegF][DK] New Standard Chart of Accounts 2025
        // [SCENARIO] Notification is not shown when Audit File Export Setup does not exist

        // [GIVEN] No Audit File Export Setup record exists
        AuditFileExportSetup.DeleteAll();

        // [WHEN] User opens "Audit File Export Documents" page
        AuditFileExportDocuments.OpenView();

        // [THEN] No notification is sent (page opens without error)
        AuditFileExportDocuments.Close();
    end;

    [Test]
    procedure NotificationNotShownWhenStandardAccount2025Configured()
    var
        AuditFileExportSetup: Record "Audit File Export Setup";
        AuditFileExportDocuments: TestPage "Audit File Export Documents";
    begin
        // [FEATURE] [AI test]
        // [FEATURE] [RegF][DK] New Standard Chart of Accounts 2025
        // [SCENARIO] Notification is not shown when Audit File Export Setup already has "Standard Account 2025"

        // [GIVEN] Audit File Export Setup with Standard Account Type "Standard Account 2025"
        AuditFileExportSetup.DeleteAll();
        AuditFileExportSetup.Init();
        AuditFileExportSetup."Standard Account Type" := AuditFileExportSetup."Standard Account Type"::"Standard Account 2025";
        AuditFileExportSetup.Insert();

        // [WHEN] User opens "Audit File Export Documents" page
        AuditFileExportDocuments.OpenView();

        // [THEN] No notification is sent
        AuditFileExportDocuments.Close();
    end;

    [Test]
    procedure NotificationNotShownWhenUserDisabledNotification()
    var
        AuditFileExportSetup: Record "Audit File Export Setup";
        MyNotifications: Record "My Notifications";
        AuditFileExportDocuments: TestPage "Audit File Export Documents";
    begin
        // [FEATURE] [AI test]
        // [FEATURE] [RegF][DK] New Standard Chart of Accounts 2025
        // [SCENARIO] Notification is not shown when user has disabled the notification

        // [GIVEN] Audit File Export Setup with Standard Account Type "Four Digit Standard Account"
        AuditFileExportSetup.DeleteAll();
        AuditFileExportSetup.Init();
        AuditFileExportSetup."Standard Account Type" := AuditFileExportSetup."Standard Account Type"::"Four Digit Standard Account";
        AuditFileExportSetup.Insert();

        // [GIVEN] My Notifications record for current user with notification ID disabled
        MyNotifications.SetRange("Notification Id", GetStandardAccount2025NotificationId());
        MyNotifications.DeleteAll();
        MyNotifications.Init();
        MyNotifications."User Id" := CopyStr(UserId(), 1, MaxStrLen(MyNotifications."User Id"));
        MyNotifications."Notification Id" := GetStandardAccount2025NotificationId();
        MyNotifications.Enabled := false;
        MyNotifications.Insert();

        // [WHEN] User opens "Audit File Export Documents" page
        AuditFileExportDocuments.OpenView();

        // [THEN] No notification is sent
        AuditFileExportDocuments.Close();
    end;

    [Test]
    procedure SAFTVersionCanBeChangedWhenNoExportIsInProgress()
    var
        AuditFileExportSetup: Record "Audit File Export Setup";
        AuditFileExportHeader: Record "Audit File Export Header";
        AuditFileExportLine: Record "Audit File Export Line";
        XmlDataHandlingSAFTDK: Codeunit "Xml Data Handling SAF-T DK";
        Assert: Codeunit Assert;
    begin
        // [FEATURE] [RegF][DK] SAF-T Financial format version 2.1
        // [SCENARIO 650146] The user decides which SAF-T version is exported and can change it in the setup when no export is in progress
        // [GIVEN] Audit File Export Setup with SAF-T version 1.0, completed audit file export document and no export in progress
        SetupSAFTModificationDK(Enum::"SAF-T Modification"::DK);
        AuditFileExportHeader.SetRange(Status, AuditFileExportHeader.Status::"In Progress");
        AuditFileExportHeader.ModifyAll(Status, AuditFileExportHeader.Status::Completed);
        AuditFileExportLine.SetRange(Status, AuditFileExportLine.Status::"In Progress");
        AuditFileExportLine.ModifyAll(Status, AuditFileExportLine.Status::Completed);
        CreateAuditFileExportDoc(AuditFileExportHeader);
        AuditFileExportHeader.Status := AuditFileExportHeader.Status::Completed;
        AuditFileExportHeader.Modify();

        // [WHEN] Change the SAF-T version in the setup to 2.1
        AuditFileExportSetup.Get();
        AuditFileExportSetup.Validate("SAF-T Modification", Enum::"SAF-T Modification"::"DK 2.1");
        AuditFileExportSetup.Modify(true);

        // [THEN] SAF-T 2.1 is exported
        Assert.IsTrue(XmlDataHandlingSAFTDK.IsSAFTVersion21(), 'SAF-T 2.1 must be exported.');

        // [WHEN] Change the SAF-T version in the setup back to 1.0
        AuditFileExportSetup.Validate("SAF-T Modification", Enum::"SAF-T Modification"::DK);
        AuditFileExportSetup.Modify(true);

        // [THEN] SAF-T 1.0 is exported
        Assert.IsFalse(XmlDataHandlingSAFTDK.IsSAFTVersion21(), 'SAF-T 1.0 must be exported.');
    end;

    [Test]
    procedure SAFTVersionCannotBeChangedWhileExportIsInProgress()
    var
        AuditFileExportSetup: Record "Audit File Export Setup";
        AuditFileExportHeader: Record "Audit File Export Header";
        Assert: Codeunit Assert;
    begin
        // [FEATURE] [RegF][DK] SAF-T Financial format version 2.1
        // [SCENARIO 650146] SAF-T version in the setup cannot be changed while an export is in progress, because all files of an export must have the same version
        // [GIVEN] Audit File Export Setup with SAF-T version 1.0 and audit file export document "D" in progress
        SetupSAFTModificationDK(Enum::"SAF-T Modification"::DK);
        CreateAuditFileExportDoc(AuditFileExportHeader);
        AuditFileExportHeader.Status := AuditFileExportHeader.Status::"In Progress";
        AuditFileExportHeader.Modify();

        // [WHEN] Change the SAF-T version in the setup to 2.1
        AuditFileExportSetup.Get();
        asserterror AuditFileExportSetup.Validate("SAF-T Modification", Enum::"SAF-T Modification"::"DK 2.1");

        // [THEN] Error that export "D" is in progress
        Assert.ExpectedError(StrSubstNo(SAFTVersionCannotBeChangedTxt, AuditFileExportHeader.ID));
    end;

    [Test]
    procedure SAFTVersionCannotBeChangedWhileAuditFileOfFailedExportIsInProgress()
    var
        AuditFileExportSetup: Record "Audit File Export Setup";
        AuditFileExportHeader: Record "Audit File Export Header";
        AuditFileExportLine: Record "Audit File Export Line";
        Assert: Codeunit Assert;
    begin
        // [FEATURE] [RegF][DK] SAF-T Financial format version 2.1
        // [SCENARIO 650146] SAF-T version in the setup cannot be changed while an audit file of a failed parallel export is still being generated
        // [GIVEN] Audit File Export Setup with SAF-T version 1.0
        // [GIVEN] Failed audit file export document "D" with failed audit file 1 and audit file 2 in progress
        SetupSAFTModificationDK(Enum::"SAF-T Modification"::DK);
        CreateAuditFileExportDoc(AuditFileExportHeader);
        AuditFileExportHeader.Status := AuditFileExportHeader.Status::Failed;
        AuditFileExportHeader.Modify();
        InsertAuditFileExportLine(AuditFileExportHeader.ID, 1, AuditFileExportLine.Status::Failed, '');
        InsertAuditFileExportLine(AuditFileExportHeader.ID, 2, AuditFileExportLine.Status::"In Progress", '');

        // [WHEN] Change the SAF-T version in the setup to 2.1
        AuditFileExportSetup.Get();
        asserterror AuditFileExportSetup.Validate("SAF-T Modification", Enum::"SAF-T Modification"::"DK 2.1");

        // [THEN] Error that export "D" is in progress
        Assert.ExpectedError(StrSubstNo(SAFTVersionCannotBeChangedTxt, AuditFileExportHeader.ID));
    end;

    [Test]
    procedure ExportOptionsForSAFTVersion21()
    var
        AuditFileExportHeader: Record "Audit File Export Header";
        SAFTExportOptions: Codeunit "Xml Helper SAF-T Public";
        XmlDataHandlingSAFTDK: Codeunit "Xml Data Handling SAF-T DK";
        Assert: Codeunit Assert;
    begin
        // [FEATURE] [RegF][DK] SAF-T Financial format version 2.1
        // [SCENARIO 650146] Export options for SAF-T 2.1 enable the structures that are mandatory in SAF-T 2.1
        // [GIVEN] Audit File Export Setup with SAF-T version 2.1
        SetupSAFTModificationDK(Enum::"SAF-T Modification"::"DK 2.1");

        // [WHEN] Get export options
        XmlDataHandlingSAFTDK.GetExportOptions(AuditFileExportHeader, SAFTExportOptions);

        // [THEN] Audit file version is 2.1, assorted journals have type AJ and all options are enabled
        Assert.AreEqual('2.1', SAFTExportOptions.GetAuditFileVersion(), 'Audit file version must be 2.1.');
        Assert.AreEqual('AJ', SAFTExportOptions.GetJournalType('A'), 'Assorted journals must have type AJ.');
        Assert.AreEqual('GL', SAFTExportOptions.GetJournalType('GL'), 'General ledger journals must have type GL.');
        Assert.IsTrue(SAFTExportOptions.ExportSelectionDates(), 'Selection dates must be exported.');
        Assert.IsTrue(SAFTExportOptions.ExportMandatorySectionsInEachFile(), 'Mandatory sections must be exported in each file.');
        Assert.IsTrue(SAFTExportOptions.ExportCurrencyInfoForLCYAmounts(), 'Currency information must be exported for amounts in local currency.');
        Assert.IsTrue(SAFTExportOptions.ExportAnalysisAmount(), 'Analysis amount must be exported.');
        Assert.IsTrue(SAFTExportOptions.ExportSystemID(), 'SystemID must be exported.');
        Assert.IsTrue(SAFTExportOptions.ExportInvoiceLineAccountID(), 'Invoice line account must be exported.');
        Assert.IsTrue(SAFTExportOptions.ExportTaxInfoTotalsWithoutVATEntries(), 'Tax information totals must be exported for documents without VAT entries.');
        Assert.IsTrue(SAFTExportOptions.SkipShippingPointWithoutAddress(), 'Shipping points without address must be skipped.');
        Assert.IsTrue(SAFTExportOptions.ExportDeductibles(), 'Deductibles must be exported.');
        Assert.IsTrue(SAFTExportOptions.ExportMajorMinorSoftwareVersion(), 'Only the major and minor software version must be exported.');
        Assert.IsTrue(SAFTExportOptions.EnforceSchemaCompliance(), 'Schema compliance must be enforced.');
    end;

    [Test]
    procedure ExportOptionsForSAFTVersion10()
    var
        AuditFileExportHeader: Record "Audit File Export Header";
        SAFTExportOptions: Codeunit "Xml Helper SAF-T Public";
        XmlDataHandlingSAFTDK: Codeunit "Xml Data Handling SAF-T DK";
        Assert: Codeunit Assert;
    begin
        // [FEATURE] [RegF][DK] SAF-T Financial format version 2.1
        // [SCENARIO 650146] Export options for SAF-T 1.0 keep the existing file content
        // [GIVEN] Audit File Export Setup with SAF-T version 1.0
        SetupSAFTModificationDK(Enum::"SAF-T Modification"::DK);

        // [WHEN] Get export options
        XmlDataHandlingSAFTDK.GetExportOptions(AuditFileExportHeader, SAFTExportOptions);

        // [THEN] Audit file version is 1.0, only the major and minor software version is exported and the other options are disabled
        Assert.AreEqual('1.0', SAFTExportOptions.GetAuditFileVersion(), 'Audit file version must be 1.0.');
        Assert.AreEqual('A', SAFTExportOptions.GetJournalType('A'), 'Journal type must not be changed.');
        Assert.IsFalse(SAFTExportOptions.ExportMandatorySectionsInEachFile(), 'Mandatory sections must not be exported in each file.');
        Assert.IsFalse(SAFTExportOptions.ExportCurrencyInfoForLCYAmounts(), 'Currency information must not be exported for amounts in local currency.');
        Assert.IsFalse(SAFTExportOptions.ExportSelectionDates(), 'Selection dates must not be exported.');
        Assert.IsTrue(SAFTExportOptions.ExportMajorMinorSoftwareVersion(), 'Only the major and minor software version must be exported.');
        Assert.IsFalse(SAFTExportOptions.EnforceSchemaCompliance(), 'Schema compliance must not be enforced.');
    end;

    [Test]
    procedure CVRNumberIsValidated()
    var
        XmlDataHandlingSAFTDK: Codeunit "Xml Data Handling SAF-T DK";
        Assert: Codeunit Assert;
    begin
        // [FEATURE] [RegF][DK] SAF-T Financial format version 2.1
        // [SCENARIO 650146] CVR number is an 8-digit number which does not start with zero
        // [WHEN] Get the CVR number of valid and invalid registration numbers
        // [THEN] Valid registration numbers are normalized to the 8-digit CVR number and invalid ones return an empty value
        Assert.AreEqual('12345678', XmlDataHandlingSAFTDK.GetCVRNumber('12345678'), 'Valid CVR number.');
        Assert.AreEqual('12345678', XmlDataHandlingSAFTDK.GetCVRNumber('DK12345678'), 'DK prefix must be removed.');
        Assert.AreEqual('12345678', XmlDataHandlingSAFTDK.GetCVRNumber('dk 12 34 56 78'), 'Spaces must be removed.');
        Assert.AreEqual('', XmlDataHandlingSAFTDK.GetCVRNumber('01234567'), 'CVR number cannot start with zero.');
        Assert.AreEqual('', XmlDataHandlingSAFTDK.GetCVRNumber('1234567'), 'CVR number must have 8 digits.');
        Assert.AreEqual('', XmlDataHandlingSAFTDK.GetCVRNumber('123456789'), 'CVR number must have 8 digits.');
        Assert.AreEqual('', XmlDataHandlingSAFTDK.GetCVRNumber('1234567A'), 'CVR number must contain digits only.');
        Assert.AreEqual('', XmlDataHandlingSAFTDK.GetCVRNumber(''), 'Empty registration number.');
    end;

    [Test]
    procedure DanishCustomerNodesForSAFTVersion21()
    var
        Customer: Record Customer;
        XmlDataHandlingSAFTDK: Codeunit "Xml Data Handling SAF-T DK";
        Assert: Codeunit Assert;
        RecRef: RecordRef;
        Params: Dictionary of [Text, Text];
        Nodes: XmlNodeList;
        Name: Text;
        Content: Text;
        EmptyContentAllowed: Boolean;
    begin
        // [FEATURE] [RegF][DK] SAF-T Financial format version 2.1
        // [SCENARIO 650146] Danish customer has CustomerID as the first element, CVR and SE-nr in SAF-T 2.1
        // [GIVEN] Danish customer "C" with registration number 12345678
        CreateCustomer(Customer, '', 'DK12345678');
        RecRef.GetTable(Customer);
        Params.Set(AuditFileVersionParamTxt, '2.1');

        // [WHEN] Get the nodes added before the registration number
        Nodes := XmlDataHandlingSAFTDK.GetPrevSiblingsToAdd(RecRef, CustomerRegistrationNumberXPathTxt, NamespaceUriTxt, Params);

        // [THEN] CustomerID with value "C" is added
        VerifyNodes(Nodes, 'CustomerID', Customer."No.");

        // [WHEN] Get the name and value of the registration number
        Name := 'RegistrationNumber';
        XmlDataHandlingSAFTDK.SetCurrXmlElementNameValue(Name, Content, EmptyContentAllowed, RecRef, CustomerRegistrationNumberXPathTxt, Params);

        // [THEN] Element name is CVR and the value is 12345678
        Assert.AreEqual('CVR', Name, 'Element name must be CVR.');
        Assert.AreEqual('12345678', Content, 'CVR number is incorrect.');

        // [WHEN] Get the nodes added after the registration number
        Nodes := XmlDataHandlingSAFTDK.GetNextSiblingsToAdd(RecRef, CustomerRegistrationNumberXPathTxt, NamespaceUriTxt, Params);

        // [THEN] EntityType and SE-nr are added
        VerifyNodes(Nodes, 'EntityType', 'Company');
        VerifyNodeExists(Nodes, 'SE-nr', '12345678');

        // [THEN] CustomerID at the original position is removed
        Assert.IsTrue(
            XmlDataHandlingSAFTDK.RemoveCurrentXmlElement(RecRef, '/AuditFile/MasterFiles/Customers/Customer/CustomerID', Params),
            'CustomerID at the original position must be removed.');
    end;

    [Test]
    procedure ForeignCustomerNodesForSAFTVersion21()
    var
        Customer: Record Customer;
        XmlDataHandlingSAFTDK: Codeunit "Xml Data Handling SAF-T DK";
        Assert: Codeunit Assert;
        RecRef: RecordRef;
        Params: Dictionary of [Text, Text];
        Nodes: XmlNodeList;
        Name: Text;
        Content: Text;
        EmptyContentAllowed: Boolean;
    begin
        // [FEATURE] [RegF][DK] SAF-T Financial format version 2.1
        // [SCENARIO 650146] Foreign customer has RegistrationNumber and no SE-nr in SAF-T 2.1
        // [GIVEN] Foreign customer with registration number 12345678
        CreateCustomer(Customer, CreateCountryRegion('DE'), '12345678');
        RecRef.GetTable(Customer);
        Params.Set(AuditFileVersionParamTxt, '2.1');

        // [WHEN] Get the name and value of the registration number
        Name := 'RegistrationNumber';
        XmlDataHandlingSAFTDK.SetCurrXmlElementNameValue(Name, Content, EmptyContentAllowed, RecRef, CustomerRegistrationNumberXPathTxt, Params);

        // [THEN] Element name is RegistrationNumber
        Assert.AreEqual('RegistrationNumber', Name, 'Element name must be RegistrationNumber.');
        Assert.AreEqual('12345678', Content, 'Registration number is incorrect.');

        // [THEN] Only EntityType is added after the registration number
        Nodes := XmlDataHandlingSAFTDK.GetNextSiblingsToAdd(RecRef, CustomerRegistrationNumberXPathTxt, NamespaceUriTxt, Params);
        Assert.AreEqual(1, Nodes.Count(), 'Only EntityType must be added.');
        VerifyNodes(Nodes, 'EntityType', 'Company');
    end;

    [Test]
    procedure CustomerNodesForSAFTVersion10()
    var
        Customer: Record Customer;
        XmlDataHandlingSAFTDK: Codeunit "Xml Data Handling SAF-T DK";
        Assert: Codeunit Assert;
        RecRef: RecordRef;
        Params: Dictionary of [Text, Text];
        Nodes: XmlNodeList;
        Name: Text;
        Content: Text;
        EmptyContentAllowed: Boolean;
    begin
        // [FEATURE] [RegF][DK] SAF-T Financial format version 2.1
        // [SCENARIO 650146] Customer nodes are not changed in SAF-T 1.0
        // [GIVEN] Danish customer with registration number 12345678
        CreateCustomer(Customer, '', '12345678');
        RecRef.GetTable(Customer);
        Params.Set(AuditFileVersionParamTxt, '1.0');

        // [THEN] No nodes are added before the registration number
        Nodes := XmlDataHandlingSAFTDK.GetPrevSiblingsToAdd(RecRef, CustomerRegistrationNumberXPathTxt, NamespaceUriTxt, Params);
        Assert.AreEqual(0, Nodes.Count(), 'No nodes must be added before the registration number.');

        // [THEN] Element name is RegistrationNumber
        Name := 'RegistrationNumber';
        XmlDataHandlingSAFTDK.SetCurrXmlElementNameValue(Name, Content, EmptyContentAllowed, RecRef, CustomerRegistrationNumberXPathTxt, Params);
        Assert.AreEqual('RegistrationNumber', Name, 'Element name must be RegistrationNumber.');

        // [THEN] EntityType and SENR are added after the registration number
        Nodes := XmlDataHandlingSAFTDK.GetNextSiblingsToAdd(RecRef, CustomerRegistrationNumberXPathTxt, NamespaceUriTxt, Params);
        VerifyNodeExists(Nodes, 'SENR', '12345678');

        // [THEN] CustomerID is not removed
        Assert.IsFalse(
            XmlDataHandlingSAFTDK.RemoveCurrentXmlElement(RecRef, '/AuditFile/MasterFiles/Customers/Customer/CustomerID', Params),
            'CustomerID must not be removed.');
    end;

    [Test]
    procedure CustomerRegistrationNumberIsCVRNumberInSAFTVersion10()
    var
        Customer: Record Customer;
        XmlDataHandlingSAFTDK: Codeunit "Xml Data Handling SAF-T DK";
        Assert: Codeunit Assert;
        RecRef: RecordRef;
        Params: Dictionary of [Text, Text];
        Nodes: XmlNodeList;
        Name: Text;
        Content: Text;
        EmptyContentAllowed: Boolean;
    begin
        // [FEATURE] [RegF][DK] SAF-T Financial format version 2.1
        // [SCENARIO 650146] The registration number of customers is exported in SAF-T 1.0 only as the 8-digit CVR number required by the schema
        Params.Set(AuditFileVersionParamTxt, '1.0');

        // [WHEN] Customer has registration number DK 87 65 43 21
        CreateCustomer(Customer, '', 'DK 87 65 43 21');
        RecRef.GetTable(Customer);
        Name := 'RegistrationNumber';
        XmlDataHandlingSAFTDK.SetCurrXmlElementNameValue(Name, Content, EmptyContentAllowed, RecRef, CustomerRegistrationNumberXPathTxt, Params);

        // [THEN] Registration number is 87654321
        Assert.AreEqual('RegistrationNumber', Name, 'Element name must be RegistrationNumber.');
        Assert.AreEqual('87654321', Content, 'Registration number must be the 8-digit CVR number.');

        // [WHEN] Customer has foreign registration number DE123456789
        CreateCustomer(Customer, '', 'DE123456789');
        RecRef.GetTable(Customer);
        XmlDataHandlingSAFTDK.SetCurrXmlElementNameValue(Name, Content, EmptyContentAllowed, RecRef, CustomerRegistrationNumberXPathTxt, Params);

        // [THEN] Registration number is empty, so the optional element is not exported
        Assert.AreEqual('', Content, 'Registration number that is not a CVR number must not be exported.');
        Assert.IsFalse(EmptyContentAllowed, 'Empty registration number must not be exported.');

        // [THEN] SENR is not exported for the foreign registration number
        Nodes := XmlDataHandlingSAFTDK.GetNextSiblingsToAdd(RecRef, CustomerRegistrationNumberXPathTxt, NamespaceUriTxt, Params);
        VerifyNodeAbsent(Nodes, 'SENR');
    end;

    local procedure VerifyNodeAbsent(var Nodes: XmlNodeList; NodeName: Text)
    var
        Assert: Codeunit Assert;
        Node: XmlNode;
    begin
        foreach Node in Nodes do
            Assert.AreNotEqual(NodeName, Node.AsXmlElement().LocalName(), StrSubstNo(NodeMustNotBeAddedErr, NodeName));
    end;

    [Test]
    procedure ValuesChangedForSAFTVersion21()
    var
        CompanyInformation: Record "Company Information";
        XmlDataHandlingSAFTDK: Codeunit "Xml Data Handling SAF-T DK";
        Assert: Codeunit Assert;
        RecRef: RecordRef;
        Params: Dictionary of [Text, Text];
        Name: Text;
        Content: Text;
        EmptyContentAllowed: Boolean;
    begin
        // [FEATURE] [RegF][DK] SAF-T Financial format version 2.1
        // [SCENARIO 650146] Values with predefined enumerations in SAF-T 2.1 are exported
        // [GIVEN] Export parameters for SAF-T 2.1
        Params.Set(AuditFileVersionParamTxt, '2.1');

        // [WHEN] Set the name and value of the company registration number, tax table description, goods and services and payment indicators
        // [THEN] Company registration number is exported as CVR
        CompanyInformation.Get();
        CompanyInformation."Registration No." := '87654321';
        RecRef.GetTable(CompanyInformation);
        Name := 'RegistrationNumber';
        Content := 'DK87654321';
        XmlDataHandlingSAFTDK.SetCurrXmlElementNameValue(Name, Content, EmptyContentAllowed, RecRef, '/AuditFile/Header/Company/RegistrationNumber', Params);
        Assert.AreEqual('CVR', Name, 'Company registration number must be exported as CVR.');
        Assert.AreEqual('87654321', Content, 'Company CVR number is incorrect.');

        // [THEN] Tax table description is VAT
        Content := '';
        XmlDataHandlingSAFTDK.SetCurrXmlElementNameValue(Name, Content, EmptyContentAllowed, RecRef, '/AuditFile/MasterFiles/TaxTable/TaxTableEntry/Description', Params);
        Assert.AreEqual('VAT', Content, 'Tax table description must be VAT.');

        // [THEN] Goods and services are exported as Goods and Services
        Params.Set('IsService', Format(false));
        XmlDataHandlingSAFTDK.SetCurrXmlElementNameValue(Name, Content, EmptyContentAllowed, RecRef, '/AuditFile/MasterFiles/Products/Product/GoodsServicesID', Params);
        Assert.AreEqual('Goods', Content, 'Goods must be exported as Goods.');
        Params.Set('IsService', Format(true));
        XmlDataHandlingSAFTDK.SetCurrXmlElementNameValue(Name, Content, EmptyContentAllowed, RecRef, '/AuditFile/MasterFiles/Products/Product/GoodsServicesID', Params);
        Assert.AreEqual('Services', Content, 'Services must be exported as Services.');

        // [THEN] Payment debit and credit indicators are exported as Debit and Credit
        Content := 'D';
        XmlDataHandlingSAFTDK.SetCurrXmlElementNameValue(Name, Content, EmptyContentAllowed, RecRef, PaymentDebitCreditIndicatorXPathTxt, Params);
        Assert.AreEqual('Debit', Content, 'Debit indicator must be Debit.');
        Content := 'C';
        XmlDataHandlingSAFTDK.SetCurrXmlElementNameValue(Name, Content, EmptyContentAllowed, RecRef, PaymentDebitCreditIndicatorXPathTxt, Params);
        Assert.AreEqual('Credit', Content, 'Credit indicator must be Credit.');
    end;

    [Test]
    procedure ValuesNotChangedForSAFTVersion10()
    var
        CompanyInformation: Record "Company Information";
        XmlDataHandlingSAFTDK: Codeunit "Xml Data Handling SAF-T DK";
        Assert: Codeunit Assert;
        RecRef: RecordRef;
        Params: Dictionary of [Text, Text];
        Name: Text;
        Content: Text;
        EmptyContentAllowed: Boolean;
    begin
        // [FEATURE] [RegF][DK] SAF-T Financial format version 2.1
        // [SCENARIO 650146] Values are exported as before in SAF-T 1.0
        // [GIVEN] Export parameters for SAF-T 1.0
        // [WHEN] Set the name and value of the company registration number, tax table description, goods and payment indicators
        // [THEN] The names and values are not changed
        Params.Set(AuditFileVersionParamTxt, '1.0');
        CompanyInformation.Get();
        CompanyInformation."Registration No." := '87654321';
        RecRef.GetTable(CompanyInformation);

        Name := 'RegistrationNumber';
        Content := 'DK87654321';
        XmlDataHandlingSAFTDK.SetCurrXmlElementNameValue(Name, Content, EmptyContentAllowed, RecRef, '/AuditFile/Header/Company/RegistrationNumber', Params);
        Assert.AreEqual('RegistrationNumber', Name, 'Company registration number must not be renamed.');
        Assert.AreEqual('87654321', Content, 'Company registration number must be the 8-digit CVR number required by the SAF-T 1.0 schema.');

        XmlDataHandlingSAFTDK.SetCurrXmlElementNameValue(Name, Content, EmptyContentAllowed, RecRef, '/AuditFile/MasterFiles/TaxTable/TaxTableEntry/Description', Params);
        Assert.AreEqual('Moms', Content, 'Tax table description must be Moms.');

        Params.Set('IsService', Format(false));
        XmlDataHandlingSAFTDK.SetCurrXmlElementNameValue(Name, Content, EmptyContentAllowed, RecRef, '/AuditFile/MasterFiles/Products/Product/GoodsServicesID', Params);
        Assert.AreEqual('Vare', Content, 'Goods must be exported as Vare.');

        Content := 'D';
        XmlDataHandlingSAFTDK.SetCurrXmlElementNameValue(Name, Content, EmptyContentAllowed, RecRef, PaymentDebitCreditIndicatorXPathTxt, Params);
        Assert.AreEqual('D', Content, 'Debit indicator must not be changed.');
    end;

    [Test]
    procedure StandardAccountNodesForSAFTVersion21()
    var
        AuditFileExportHeader: Record "Audit File Export Header";
        GLAccountMappingHeader: Record "G/L Account Mapping Header";
        XmlDataHandlingSAFTDK: Codeunit "Xml Data Handling SAF-T DK";
        LibraryUtility: Codeunit "Library - Utility";
        Assert: Codeunit Assert;
        RecRef: RecordRef;
        Params: Dictionary of [Text, Text];
        Nodes: XmlNodeList;
    begin
        // [FEATURE] [RegF][DK] SAF-T Financial format version 2.1
        // [SCENARIO 650146] Name and version of the standard chart of accounts are added to the general ledger accounts in SAF-T 2.1
        // [GIVEN] Audit file export document with G/L account mapping for "Standard Account 2025"
        GLAccountMappingHeader.Init();
        GLAccountMappingHeader.Code := LibraryUtility.GenerateGUID();
        GLAccountMappingHeader."Standard Account Type" := Enum::"Standard Account Type"::"Standard Account 2025";
        GLAccountMappingHeader.Insert();
        AuditFileExportHeader.Init();
        AuditFileExportHeader."G/L Account Mapping Code" := GLAccountMappingHeader.Code;
        AuditFileExportHeader.Insert();
        Params.Set(AuditFileVersionParamTxt, '2.1');
        Params.Set('AuditFileExportHeaderID', Format(AuditFileExportHeader.ID));

        // [WHEN] Get the child nodes of the general ledger accounts
        Nodes := XmlDataHandlingSAFTDK.GetChildNodesToAdd(RecRef, '/AuditFile/MasterFiles/GeneralLedgerAccounts', NamespaceUriTxt, Params);

        // [THEN] NameOfStandardAccount is Standardkontoplanen and VersionOfStandardAccount is 20260101
        VerifyNodes(Nodes, 'NameOfStandardAccount', 'Standardkontoplanen');
        VerifyNodeExists(Nodes, 'VersionOfStandardAccount', '20260101');

        // [THEN] Four digit standard accounts have version 20230131
        Assert.AreEqual(
            '20230131', XmlDataHandlingSAFTDK.GetVersionOfStandardAccount(Enum::"Standard Account Type"::"Four Digit Standard Account"),
            'Version of the four digit standard accounts is incorrect.');
    end;

    [Test]
    procedure DataCheckPassesForSAFTVersion10InFiscalYearFrom2027()
    var
        AuditFileExportHeader: Record "Audit File Export Header";
        ErrorMessageHandler: Codeunit "Error Message Handler";
        ErrorMessageManagement: Codeunit "Error Message Management";
        DataCheckSAFTDK: Codeunit "Data Check SAF-T DK";
        Assert: Codeunit Assert;
    begin
        // [FEATURE] [RegF][DK] SAF-T Financial format version 2.1
        // [SCENARIO 650146] The user can export SAF-T 1.0 for a fiscal year starting on or after 1 January 2027
        // [GIVEN] Danish company with fiscal year starting on 1 January 2027 and data required for the SAF-T 1.0 export
        SetupSAFTModificationDK(Enum::"SAF-T Modification"::DK);
        SetCompanyCountry('DK');
        SetDataRequiredForSAFTVersion10();
        CreateFiscalYear(DMY2Date(1, 1, 2027));

        // [GIVEN] Audit file export document for February 2027
        AuditFileExportHeader.Init();
        AuditFileExportHeader."Audit File Export Format" := Enum::"Audit File Export Format"::SAFT;
        AuditFileExportHeader."Starting Date" := DMY2Date(1, 2, 2027);
        AuditFileExportHeader."Ending Date" := DMY2Date(28, 2, 2027);
        AuditFileExportHeader.Insert();

        // [WHEN] Check the audit file export document
        ErrorMessageManagement.Activate(ErrorMessageHandler);

        // [THEN] Data check passes
        Assert.AreEqual(
            Enum::"Audit Data Check Status"::Passed, DataCheckSAFTDK.CheckAuditDocReadyToExport(AuditFileExportHeader),
            'Data check must pass for SAF-T 1.0 chosen by the user.');
    end;

    local procedure CreateAuditFileExportDoc(var AuditFileExportHeader: Record "Audit File Export Header")
    begin
        // The insert trigger sets the export format and the SAF-T version from the setup
        AuditFileExportHeader.Init();
        AuditFileExportHeader.Insert(true);
    end;

    local procedure SetupSAFTModificationDK(SAFTModification: Enum "SAF-T Modification")
    var
        AuditFileExportSetup: Record "Audit File Export Setup";
    begin
        AuditFileExportSetup.DeleteAll();
        AuditFileExportSetup.Init();
        AuditFileExportSetup."Audit File Export Format" := Enum::"Audit File Export Format"::SAFT;
        AuditFileExportSetup."SAF-T Modification" := SAFTModification;
        AuditFileExportSetup.Insert();
    end;

    local procedure SetDataRequiredForSAFTVersion10()
    var
        AuditFileExportSetup: Record "Audit File Export Setup";
        CompanyInformation: Record "Company Information";
    begin
        CompanyInformation.Get();
        CompanyInformation."Registration No." := '12345678';
        CompanyInformation.Modify();
        AuditFileExportSetup.Get();
        AuditFileExportSetup."Default Payment Method Code" := 'TEST';
        AuditFileExportSetup."Default Post Code" := '1000';
        AuditFileExportSetup.Modify();
    end;

    local procedure SetCompanyCountry(ISOCode: Code[2])
    var
        CompanyInformation: Record "Company Information";
    begin
        CompanyInformation.Get();
        CompanyInformation."Country/Region Code" := CreateCountryRegion(ISOCode);
        CompanyInformation.Modify();
    end;

    local procedure CreateCountryRegion(ISOCode: Code[2]): Code[10]
    var
        CountryRegion: Record "Country/Region";
    begin
        CountryRegion.SetRange("ISO Code", ISOCode);
        if CountryRegion.FindFirst() then
            exit(CountryRegion.Code);
        CountryRegion.Init();
        CountryRegion.Code := ISOCode;
        CountryRegion."ISO Code" := ISOCode;
        CountryRegion.Insert();
        exit(CountryRegion.Code);
    end;

    local procedure CreateFiscalYear(StartingDate: Date)
    var
        AccountingPeriod: Record "Accounting Period";
    begin
        // The fiscal year ends where the next fiscal year starts
        AccountingPeriod.SetRange("Starting Date", CalcDate('<-1Y>', StartingDate), CalcDate('<1Y>', StartingDate));
        AccountingPeriod.DeleteAll();
        AccountingPeriod.Init();
        AccountingPeriod."Starting Date" := StartingDate;
        AccountingPeriod."New Fiscal Year" := true;
        AccountingPeriod.Insert();
        AccountingPeriod."Starting Date" := CalcDate('<1Y>', StartingDate);
        AccountingPeriod.Insert();
    end;

    local procedure CreateCustomer(var Customer: Record Customer; CountryRegionCode: Code[10]; RegistrationNumber: Text[50])
    var
        LibrarySales: Codeunit "Library - Sales";
    begin
        LibrarySales.CreateCustomer(Customer);
        Customer."Country/Region Code" := CountryRegionCode;
        Customer."Registration Number" := RegistrationNumber;
        Customer."Partner Type" := Enum::"Partner Type"::Company;
        Customer.Modify();
    end;

    local procedure VerifyNodes(var Nodes: XmlNodeList; ExpectedName: Text; ExpectedValue: Text)
    var
        Assert: Codeunit Assert;
        Node: XmlNode;
    begin
        Assert.IsTrue(Nodes.Count() > 0, 'Nodes must be added.');
        Nodes.Get(1, Node);
        Assert.AreEqual(ExpectedName, Node.AsXmlElement().LocalName(), 'Name of the first node is incorrect.');
        Assert.AreEqual(ExpectedValue, Node.AsXmlElement().InnerText(), 'Value of the first node is incorrect.');
    end;

    local procedure VerifyNodeExists(var Nodes: XmlNodeList; ExpectedName: Text; ExpectedValue: Text)
    var
        Assert: Codeunit Assert;
        Node: XmlNode;
    begin
        foreach Node in Nodes do
            if Node.AsXmlElement().LocalName() = ExpectedName then begin
                Assert.AreEqual(ExpectedValue, Node.AsXmlElement().InnerText(), StrSubstNo(NodeValueIncorrectErr, ExpectedName));
                exit;
            end;
        Assert.Fail(StrSubstNo(NodeMustBeAddedErr, ExpectedName));
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerYes')]
    procedure ExportedSAFTVersion21FilesAreValidAgainstSchema()
    var
        DimensionValue: Record "Dimension Value";
        CustomerNo: Code[20];
        VendorNo: Code[20];
        BankAccountNo: Code[20];
    begin
        // [FEATURE] [RegF][DK] SAF-T Financial format version 2.1
        // [SCENARIO 650146] All xml files of a SAF-T 2.1 export are valid against the official Danish SAF-T 2.1 schema
        // [GIVEN] SAF-T setup for Denmark with SAF-T version 2.1 where only data created by the test is exported
        BankAccountNo := InitializeSAFTExport();
        CreateDimensionForSAFT(DimensionValue);

        // [GIVEN] Danish customer and vendor with complete master data
        CustomerNo := CreateDanishCustomer();
        VendorNo := CreateDanishVendor();

        // [GIVEN] Posted sales invoices in local and foreign currency, purchase invoice, customer payment and G/L journal line with dimension
        PostSalesInvoice(CustomerNo, '');
        PostSalesInvoice(CustomerNo, CreateCurrency());
        PostPurchaseInvoice(VendorNo);
        PostCustomerPayment(CustomerNo, BankAccountNo);
        PostGLJournalLineWithDimension(BankAccountNo, DimensionValue);

        // [WHEN] Export the audit file for the work date
        // [THEN] Three xml files are created and every file is valid against the Danish SAF-T 2.1 schema
        ExportAndVerifySAFTVersion21Files(WorkDate(), WorkDate(), false, false, 3);
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerYes')]
    procedure ExportedSAFTVersion21FilesSplitByMonthAreValidAgainstSchema()
    var
        StartingDate: Date;
        EndingDate: Date;
    begin
        // [FEATURE] [RegF][DK] SAF-T Financial format version 2.1
        // [SCENARIO 650146] All xml files of a SAF-T 2.1 export split by month are valid against the schema
        InitializeSAFTExport();

        // [GIVEN] Sales invoice posted in the first month and purchase invoice posted in the second month of the period
        GetTwoMonthPeriod(StartingDate, EndingDate);
        PostSalesDocument(Enum::"Sales Document Type"::Invoice, CreateDanishCustomer(), '', CreateItemWithDescription(), StartingDate, '');
        PostPurchaseDocument(Enum::"Purchase Document Type"::Invoice, CreateDanishVendor(), CreateItemWithDescription(), EndingDate, '');

        // [WHEN] Export the audit file split by month
        // [THEN] Master data, one general ledger entries file per month and source documents are valid against the schema
        ExportAndVerifySAFTVersion21Files(StartingDate, EndingDate, true, false, 4);
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerYes')]
    procedure ExportedSAFTVersion21FilesSplitByDateAreValidAgainstSchema()
    var
        StartingDate: Date;
        EndingDate: Date;
    begin
        // [FEATURE] [RegF][DK] SAF-T Financial format version 2.1
        // [SCENARIO 650146] All xml files of a SAF-T 2.1 export split by date are valid against the schema
        InitializeSAFTExport();

        // [GIVEN] Sales invoice posted on the first day and purchase invoice posted on the second day of the period
        GetTwoDayPeriod(StartingDate, EndingDate);
        PostSalesDocument(Enum::"Sales Document Type"::Invoice, CreateDanishCustomer(), '', CreateItemWithDescription(), StartingDate, '');
        PostPurchaseDocument(Enum::"Purchase Document Type"::Invoice, CreateDanishVendor(), CreateItemWithDescription(), EndingDate, '');

        // [WHEN] Export the audit file split by date
        // [THEN] Master data, one general ledger entries file per date and source documents are valid against the schema
        ExportAndVerifySAFTVersion21Files(StartingDate, EndingDate, false, true, 4);
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerYes')]
    procedure ExportedSAFTVersion21FilesWithoutEntriesAreValidAgainstSchema()
    begin
        // [FEATURE] [RegF][DK] SAF-T Financial format version 2.1
        // [SCENARIO 650146] All xml files of a SAF-T 2.1 export for a period without entries are valid against the schema
        // [GIVEN] Customer and vendor without ledger entries and no posted entries in the period
        InitializeSAFTExport();
        CreateDanishCustomer();
        CreateDanishVendor();

        // [WHEN] Export the audit file
        // [THEN] Master data, empty general ledger entries and source documents are valid against the schema
        ExportAndVerifySAFTVersion21Files(WorkDate(), WorkDate(), false, false, 3);
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerYes')]
    procedure ExportedSAFTVersion21FilesWithZeroVATAreValidAgainstSchema()
    var
        VATPostingSetup: Record "VAT Posting Setup";
        LibraryERM: Codeunit "Library - ERM";
        ItemNo: Code[20];
    begin
        // [FEATURE] [RegF][DK] SAF-T Financial format version 2.1
        // [SCENARIO 650146] All xml files of a SAF-T 2.1 export with VAT exempt invoices are valid against the schema
        InitializeSAFTExport();

        // [GIVEN] VAT posting setup with 0 % VAT used by customer, vendor and item
        LibraryERM.CreateVATPostingSetupWithAccounts(VATPostingSetup, VATPostingSetup."VAT Calculation Type"::"Normal VAT", 0);
        SetupVATPostingSetupsForSAFT();
        ItemNo := CreateItemWithVATProdPostingGroup(VATPostingSetup."VAT Prod. Posting Group");

        // [GIVEN] Posted sales and purchase invoices without VAT
        PostSalesDocument(
            Enum::"Sales Document Type"::Invoice, CreateCustomerWithVATBusPostingGroup(VATPostingSetup."VAT Bus. Posting Group"), '', ItemNo, WorkDate(), '');
        PostPurchaseDocument(
            Enum::"Purchase Document Type"::Invoice, CreateVendorWithVATBusPostingGroup(VATPostingSetup."VAT Bus. Posting Group"), ItemNo, WorkDate(), '');

        // [WHEN] Export the audit file
        // [THEN] Three xml files are created and every file is valid against the schema
        ExportAndVerifySAFTVersion21Files(WorkDate(), WorkDate(), false, false, 3);
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerYes')]
    procedure ExportedSAFTVersion21FilesWithCreditMemosAreValidAgainstSchema()
    var
        CustomerNo: Code[20];
        VendorNo: Code[20];
        BankAccountNo: Code[20];
        ItemNo: Code[20];
        InvoiceNo: Code[20];
    begin
        // [FEATURE] [RegF][DK] SAF-T Financial format version 2.1
        // [SCENARIO 650146] All xml files of a SAF-T 2.1 export with invoices that have several applied credit memos and payments are valid against the schema
        BankAccountNo := InitializeSAFTExport();
        CustomerNo := CreateDanishCustomer();
        VendorNo := CreateDanishVendor();
        ItemNo := CreateItemWithDescription();

        // [GIVEN] Sales invoice with two applied sales credit memos and a customer payment
        InvoiceNo := PostSalesDocument(Enum::"Sales Document Type"::Invoice, CustomerNo, '', ItemNo, WorkDate(), '');
        PostSalesDocument(Enum::"Sales Document Type"::"Credit Memo", CustomerNo, '', ItemNo, WorkDate(), InvoiceNo);
        PostSalesDocument(Enum::"Sales Document Type"::"Credit Memo", CustomerNo, '', ItemNo, WorkDate(), InvoiceNo);
        PostCustomerPayment(CustomerNo, BankAccountNo);

        // [GIVEN] Purchase invoice with two applied purchase credit memos and a vendor payment
        InvoiceNo := PostPurchaseDocument(Enum::"Purchase Document Type"::Invoice, VendorNo, ItemNo, WorkDate(), '');
        PostPurchaseDocument(Enum::"Purchase Document Type"::"Credit Memo", VendorNo, ItemNo, WorkDate(), InvoiceNo);
        PostPurchaseDocument(Enum::"Purchase Document Type"::"Credit Memo", VendorNo, ItemNo, WorkDate(), InvoiceNo);
        PostVendorPayment(VendorNo, BankAccountNo, '');

        // [WHEN] Export the audit file
        // [THEN] Three xml files are created and every file is valid against the schema
        ExportAndVerifySAFTVersion21Files(WorkDate(), WorkDate(), false, false, 3);
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerYes')]
    procedure ExportedSAFTVersion21FilesWithNonDeductibleVATAreValidAgainstSchema()
    var
        VATPostingSetup: Record "VAT Posting Setup";
        LibraryNonDeductibleVAT: Codeunit "Library - NonDeductible VAT";
    begin
        // [FEATURE] [RegF][DK] SAF-T Financial format version 2.1
        // [SCENARIO 650146] All xml files of a SAF-T 2.1 export with non-deductible VAT are valid against the schema
        InitializeSAFTExport();

        // [GIVEN] Non-deductible VAT is enabled and used for the item cost
        LibraryNonDeductibleVAT.EnableNonDeductibleVAT();
        LibraryNonDeductibleVAT.SetUseForItemCost();
        LibraryNonDeductibleVAT.CreateNonDeductibleNormalVATPostingSetup(VATPostingSetup);
        SetupVATPostingSetupsForSAFT();

        // [GIVEN] Posted purchase invoice with non-deductible VAT
        PostPurchaseDocument(
            Enum::"Purchase Document Type"::Invoice, CreateVendorWithVATBusPostingGroup(VATPostingSetup."VAT Bus. Posting Group"),
            CreateItemWithVATProdPostingGroup(VATPostingSetup."VAT Prod. Posting Group"), WorkDate(), '');

        // [WHEN] Export the audit file
        // [THEN] Three xml files are created and every file is valid against the schema
        ExportAndVerifySAFTVersion21Files(WorkDate(), WorkDate(), false, false, 3);
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerYes')]
    procedure ExportedSAFTVersion21FilesWithForeignPartnersAreValidAgainstSchema()
    var
        CurrencyCode: Code[10];
    begin
        // [FEATURE] [RegF][DK] SAF-T Financial format version 2.1
        // [SCENARIO 650146] All xml files of a SAF-T 2.1 export with foreign customers and vendors in foreign currency are valid against the schema
        InitializeSAFTExport();
        CurrencyCode := CreateCurrency();

        // [GIVEN] Posted sales and purchase invoices in foreign currency for a German customer and vendor without CVR number
        PostSalesDocument(Enum::"Sales Document Type"::Invoice, CreateForeignCustomer(CurrencyCode), CurrencyCode, CreateItemWithDescription(), WorkDate(), '');
        PostPurchaseDocument(Enum::"Purchase Document Type"::Invoice, CreateForeignVendor(CurrencyCode), CreateItemWithDescription(), WorkDate(), '');

        // [WHEN] Export the audit file
        // [THEN] Three xml files are created and every file is valid against the schema
        ExportAndVerifySAFTVersion21Files(WorkDate(), WorkDate(), false, false, 3);
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerYes')]
    procedure ExportedSAFTVersion21FilesWithInventoryAreValidAgainstSchema()
    var
        Location: Record Location;
        ItemNo: Code[20];
    begin
        // [FEATURE] [RegF][DK] SAF-T Financial format version 2.1
        // [SCENARIO 650146] All xml files of a SAF-T 2.1 export with lot tracked inventory movements are valid against the schema
        InitializeSAFTExport();

        // [GIVEN] Lot tracked item received and sold from a location with address
        CreateLocationWithAddress(Location);
        ItemNo := CreateLotTrackedItem();
        PostPurchaseInvoiceWithLot(CreateDanishVendor(), ItemNo, Location.Code, 'LOT1', 5);
        PostSalesInvoiceWithLot(CreateDanishCustomer(), ItemNo, Location.Code, 'LOT1', 2);

        // [WHEN] Export the audit file
        // [THEN] Physical stock and movement of goods are valid against the schema
        ExportAndVerifySAFTVersion21Files(WorkDate(), WorkDate(), false, false, 3);
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerYes')]
    procedure ExportedSAFTVersion21FilesWithNegativeInventoryAreValidAgainstSchema()
    begin
        // [FEATURE] [RegF][DK] SAF-T Financial format version 2.1
        // [SCENARIO 650146] All xml files of a SAF-T 2.1 export are valid against the schema when the items only have negative inventory
        InitializeSAFTExport();

        // [GIVEN] Posted sales invoice for an item without inventory
        PostSalesDocument(Enum::"Sales Document Type"::Invoice, CreateDanishCustomer(), '', CreateItemWithDescription(), WorkDate(), '');

        // [WHEN] Export the audit file
        // [THEN] Physical stock without positive stock is not exported and every file is valid against the schema
        ExportAndVerifySAFTVersion21Files(WorkDate(), WorkDate(), false, false, 3);
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerYes')]
    procedure TaxTotalsOfInvoiceWithoutVATEntriesAreExportedPerTaxCodeInSAFTVersion21()
    var
        AuditFileExportHeader: Record "Audit File Export Header";
        FirstVATPostingSetup: Record "VAT Posting Setup";
        SecondVATPostingSetup: Record "VAT Posting Setup";
        InvoiceNo: Code[20];
        InvoiceXPath: Text;
    begin
        // [FEATURE] [RegF][DK] SAF-T Financial format version 2.1
        // [SCENARIO 650146] Tax totals of an invoice without VAT entries are exported for each tax code of the invoice lines
        InitializeSAFTExport();

        // [GIVEN] VAT posting setups "A" and "B" with the same VAT business posting group and different SAF-T tax codes
        CreateVATPostingSetupsWithSameBusinessGroup(FirstVATPostingSetup, SecondVATPostingSetup);

        // [GIVEN] Posted sales invoice with a line for "A" and a line for "B" and without VAT entries, for example after VAT date compression
        InvoiceNo :=
            PostSalesInvoiceWithTwoLines(
                CreateCustomerWithVATBusPostingGroup(FirstVATPostingSetup."VAT Bus. Posting Group"),
                CreateItemWithVATProdPostingGroup(FirstVATPostingSetup."VAT Prod. Posting Group"),
                CreateItemWithVATProdPostingGroup(SecondVATPostingSetup."VAT Prod. Posting Group"));
        DeleteVATEntriesOfDocument(InvoiceNo);

        // [WHEN] Export the audit file
        ExportAndVerifySAFTFiles(AuditFileExportHeader, Enum::"SAF-T Modification"::"DK 2.1", WorkDate(), WorkDate(), false, false, 3);

        // [THEN] The invoice has tax totals for the tax code of "A" and for the tax code of "B"
        InvoiceXPath := '/n:AuditFile/n:SourceDocuments/n:SalesInvoices/n:Invoice[n:InvoiceNo="' + InvoiceNo + '"]/n:DocumentTotals/n:TaxInformationTotals';
        VerifyAuditFileNodeValue(
            AuditFileExportHeader, 3, InvoiceXPath + '[n:TaxCode="' + FirstVATPostingSetup."Sales Tax Code SAF-T" + '"]/n:TaxType', 'VAT');
        VerifyAuditFileNodeValue(
            AuditFileExportHeader, 3, InvoiceXPath + '[n:TaxCode="' + SecondVATPostingSetup."Sales Tax Code SAF-T" + '"]/n:TaxType', 'VAT');

        // [THEN] The tax totals of each tax code have the VAT rate, the tax base and the tax amount of the invoice lines with this tax code
        VerifyTaxTotalsOfInvoiceWithoutVATEntries(AuditFileExportHeader, InvoiceXPath, InvoiceNo, FirstVATPostingSetup);
        VerifyTaxTotalsOfInvoiceWithoutVATEntries(AuditFileExportHeader, InvoiceXPath, InvoiceNo, SecondVATPostingSetup);
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerYes')]
    procedure TaxTotalsOfPurchaseDocumentsWithReverseChargeVATAreRoundedWithAmountRoundingPrecision()
    var
        AuditFileExportHeader: Record "Audit File Export Header";
        VATPostingSetup: Record "VAT Posting Setup";
        GeneralLedgerSetup: Record "General Ledger Setup";
        LibraryERM: Codeunit "Library - ERM";
        VendorNo: Code[20];
        ItemNo: Code[20];
        DocumentNo: Code[20];
        DocumentNos: List of [Code[20]];
    begin
        // [FEATURE] [RegF][DK] SAF-T Financial format version 2.1
        // [SCENARIO 663758] Reverse charge VAT in the tax totals of purchase documents without VAT entries is rounded with the amount rounding precision of the local currency
        InitializeSAFTExport();

        // [GIVEN] Amount rounding precision 0.05 of the local currency
        GeneralLedgerSetup.Get();
        GeneralLedgerSetup."Amount Rounding Precision" := 0.05;
        GeneralLedgerSetup.Modify();

        // [GIVEN] VAT posting setup "S" with reverse charge VAT of 25 %
        LibraryERM.CreateVATPostingSetupWithAccounts(VATPostingSetup, VATPostingSetup."VAT Calculation Type"::"Reverse Charge VAT", 25);
        VATPostingSetup.Validate("Reverse Chrg. VAT Acc.", LibraryERM.CreateGLAccountNo());
        VATPostingSetup.Modify(true);
        SetupVATPostingSetupsForSAFT();
        VATPostingSetup.Get(VATPostingSetup."VAT Bus. Posting Group", VATPostingSetup."VAT Prod. Posting Group");

        // [GIVEN] Posted purchase invoice and credit memo with "S" and amount 100.05, posted with VAT 25.00, without VAT entries
        VendorNo := CreateVendorWithVATBusPostingGroup(VATPostingSetup."VAT Bus. Posting Group");
        ItemNo := CreateItemWithVATProdPostingGroup(VATPostingSetup."VAT Prod. Posting Group");
        DocumentNos.Add(PostPurchaseDocumentWithDirectUnitCost(Enum::"Purchase Document Type"::Invoice, VendorNo, ItemNo, 100.05));
        DocumentNos.Add(PostPurchaseDocumentWithDirectUnitCost(Enum::"Purchase Document Type"::"Credit Memo", VendorNo, ItemNo, 100.05));
        foreach DocumentNo in DocumentNos do
            DeleteVATEntriesOfDocument(DocumentNo);

        // [GIVEN] The reverse charge VAT account of "S" is changed, so the posted VAT is not found and is calculated from the tax base
        VATPostingSetup."Reverse Chrg. VAT Acc." := LibraryERM.CreateGLAccountNo();
        VATPostingSetup.Modify();

        // [WHEN] Export the audit file
        ExportAndVerifySAFTFiles(AuditFileExportHeader, Enum::"SAF-T Modification"::"DK 2.1", WorkDate(), WorkDate(), false, false, 3);

        // [THEN] The tax totals of both documents have the tax base 100.05 and the posted VAT 25.00 instead of 25.01
        foreach DocumentNo in DocumentNos do begin
            VerifyAuditFileNodeDecimalValue(
                AuditFileExportHeader, 3, GetPurchaseTaxTotalsXPath(DocumentNo, VATPostingSetup."Purchase Tax Code SAF-T") + '/n:TaxBase', 100.05);
            VerifyAuditFileNodeDecimalValue(
                AuditFileExportHeader, 3, GetPurchaseTaxTotalsXPath(DocumentNo, VATPostingSetup."Purchase Tax Code SAF-T") + '/n:TaxAmount/n:Amount', 25);
        end;
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerYes')]
    procedure TaxTotalsOfPurchaseDocumentsWithReverseChargeVATOnPurchaseVATAccountAreNotOffset()
    var
        AuditFileExportHeader: Record "Audit File Export Header";
        VATPostingSetup: Record "VAT Posting Setup";
        LibraryERM: Codeunit "Library - ERM";
        VendorNo: Code[20];
        ItemNo: Code[20];
        InvoiceNo: Code[20];
        CreditMemoNo: Code[20];
    begin
        // [FEATURE] [RegF][DK] SAF-T Financial format version 2.1
        // [SCENARIO 663758] The reverse charge VAT of purchase documents without VAT entries is not offset by the purchase VAT when both are posted to the same account
        InitializeSAFTExport();

        // [GIVEN] VAT posting setup "S" with reverse charge VAT of 25 % posted to its purchase VAT account
        LibraryERM.CreateVATPostingSetupWithAccounts(VATPostingSetup, VATPostingSetup."VAT Calculation Type"::"Reverse Charge VAT", 25);
        VATPostingSetup.Validate("Reverse Chrg. VAT Acc.", VATPostingSetup."Purchase VAT Account");
        VATPostingSetup.Modify(true);
        SetupVATPostingSetupsForSAFT();
        VATPostingSetup.Get(VATPostingSetup."VAT Bus. Posting Group", VATPostingSetup."VAT Prod. Posting Group");

        // [GIVEN] Posted purchase invoice with VAT 80 and credit memo with VAT 20, with "S" and without VAT entries
        VendorNo := CreateVendorWithVATBusPostingGroup(VATPostingSetup."VAT Bus. Posting Group");
        ItemNo := CreateItemWithVATProdPostingGroup(VATPostingSetup."VAT Prod. Posting Group");
        InvoiceNo := PostPurchaseDocument(Enum::"Purchase Document Type"::Invoice, VendorNo, ItemNo, WorkDate(), '');
        CreditMemoNo := PostPurchaseDocument(Enum::"Purchase Document Type"::"Credit Memo", VendorNo, ItemNo, WorkDate(), '');
        DeleteVATEntriesOfDocument(InvoiceNo);
        DeleteVATEntriesOfDocument(CreditMemoNo);

        // [WHEN] Export the audit file
        ExportAndVerifySAFTFiles(AuditFileExportHeader, Enum::"SAF-T Modification"::"DK 2.1", WorkDate(), WorkDate(), false, false, 3);

        // [THEN] The tax totals of both documents have the reverse charge VAT and the VAT percentage 25 instead of zero
        VerifyAuditFileNodeDecimalValue(AuditFileExportHeader, 3, GetPurchaseTaxTotalsXPath(InvoiceNo, VATPostingSetup."Purchase Tax Code SAF-T") + '/n:TaxAmount/n:Amount', 80);
        VerifyAuditFileNodeDecimalValue(AuditFileExportHeader, 3, GetPurchaseTaxTotalsXPath(InvoiceNo, VATPostingSetup."Purchase Tax Code SAF-T") + '/n:TaxPercentage', 25);
        VerifyAuditFileNodeDecimalValue(AuditFileExportHeader, 3, GetPurchaseTaxTotalsXPath(CreditMemoNo, VATPostingSetup."Purchase Tax Code SAF-T") + '/n:TaxAmount/n:Amount', 20);
        VerifyAuditFileNodeDecimalValue(AuditFileExportHeader, 3, GetPurchaseTaxTotalsXPath(CreditMemoNo, VATPostingSetup."Purchase Tax Code SAF-T") + '/n:TaxPercentage', 25);
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerYes')]
    procedure TaxTotalsOfPurchaseDocumentsWithReverseChargeVATAndNegativeLineHavePostedVAT()
    var
        AuditFileExportHeader: Record "Audit File Export Header";
        VATPostingSetup: Record "VAT Posting Setup";
        DimensionValue: Record "Dimension Value";
        LibraryERM: Codeunit "Library - ERM";
        BankAccountNo: Code[20];
        VendorNo: Code[20];
        ItemNo: Code[20];
        InvoiceNo: Code[20];
        CreditMemoNo: Code[20];
    begin
        // [FEATURE] [RegF][DK] SAF-T Financial format version 2.1
        // [SCENARIO 663758] The posted reverse charge VAT of purchase documents without VAT entries is the net VAT of their posting, also with negative lines posted separately
        BankAccountNo := InitializeSAFTExport();
        CreateDimensionForSAFT(DimensionValue);

        // [GIVEN] VAT posting setup "S" with reverse charge VAT of 25 % on reverse charge VAT account "A"
        LibraryERM.CreateVATPostingSetupWithAccounts(VATPostingSetup, VATPostingSetup."VAT Calculation Type"::"Reverse Charge VAT", 25);
        VATPostingSetup.Validate("Reverse Chrg. VAT Acc.", LibraryERM.CreateGLAccountNo());
        VATPostingSetup.Modify(true);
        SetupVATPostingSetupsForSAFT();
        VATPostingSetup.Get(VATPostingSetup."VAT Bus. Posting Group", VATPostingSetup."VAT Prod. Posting Group");

        // [GIVEN] Posted purchase invoice and credit memo with "S", each with a line of 100 and a negative line of -20 with another dimension, without VAT entries
        VendorNo := CreateVendorWithVATBusPostingGroup(VATPostingSetup."VAT Bus. Posting Group");
        ItemNo := CreateItemWithVATProdPostingGroup(VATPostingSetup."VAT Prod. Posting Group");
        InvoiceNo := PostPurchaseDocumentWithNegativeLine(Enum::"Purchase Document Type"::Invoice, VendorNo, ItemNo, DimensionValue);
        CreditMemoNo := PostPurchaseDocumentWithNegativeLine(Enum::"Purchase Document Type"::"Credit Memo", VendorNo, ItemNo, DimensionValue);
        DeleteVATEntriesOfDocument(InvoiceNo);
        DeleteVATEntriesOfDocument(CreditMemoNo);

        // [GIVEN] G/L journal postings to "A" with the document numbers, types and posting date of both documents
        PostGLJournalLineWithDocumentNo(BankAccountNo, Enum::"Gen. Journal Document Type"::Invoice, InvoiceNo, VATPostingSetup."Reverse Chrg. VAT Acc.", -50);
        PostGLJournalLineWithDocumentNo(BankAccountNo, Enum::"Gen. Journal Document Type"::"Credit Memo", CreditMemoNo, VATPostingSetup."Reverse Chrg. VAT Acc.", 50);

        // [GIVEN] The VAT percentage of "S" is changed to 20 % afterwards
        VATPostingSetup."VAT %" := 20;
        VATPostingSetup.Modify();

        // [WHEN] Export the audit file
        ExportAndVerifySAFTFiles(AuditFileExportHeader, Enum::"SAF-T Modification"::"DK 2.1", WorkDate(), WorkDate(), false, false, 3);

        // [THEN] The tax totals of both documents have the tax base 80, the posted net VAT 20 and the VAT percentage 25
        VerifyAuditFileNodeDecimalValue(AuditFileExportHeader, 3, GetPurchaseTaxTotalsXPath(InvoiceNo, VATPostingSetup."Purchase Tax Code SAF-T") + '/n:TaxBase', 80);
        VerifyAuditFileNodeDecimalValue(AuditFileExportHeader, 3, GetPurchaseTaxTotalsXPath(InvoiceNo, VATPostingSetup."Purchase Tax Code SAF-T") + '/n:TaxAmount/n:Amount', 20);
        VerifyAuditFileNodeDecimalValue(AuditFileExportHeader, 3, GetPurchaseTaxTotalsXPath(InvoiceNo, VATPostingSetup."Purchase Tax Code SAF-T") + '/n:TaxPercentage', 25);
        VerifyAuditFileNodeDecimalValue(AuditFileExportHeader, 3, GetPurchaseTaxTotalsXPath(CreditMemoNo, VATPostingSetup."Purchase Tax Code SAF-T") + '/n:TaxBase', 80);
        VerifyAuditFileNodeDecimalValue(AuditFileExportHeader, 3, GetPurchaseTaxTotalsXPath(CreditMemoNo, VATPostingSetup."Purchase Tax Code SAF-T") + '/n:TaxAmount/n:Amount', 20);
        VerifyAuditFileNodeDecimalValue(AuditFileExportHeader, 3, GetPurchaseTaxTotalsXPath(CreditMemoNo, VATPostingSetup."Purchase Tax Code SAF-T") + '/n:TaxPercentage', 25);
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerYes')]
    procedure InvoiceLinesOfGLAccountsHaveNoProductCodeInSAFTVersion21()
    var
        AuditFileExportHeader: Record "Audit File Export Header";
        ItemNo: Code[20];
        SalesInvoiceNo: Code[20];
        SalesCreditMemoNo: Code[20];
        PurchaseInvoiceNo: Code[20];
        PurchaseCreditMemoNo: Code[20];
    begin
        // [FEATURE] [RegF][DK] SAF-T Financial format version 2.1
        // [SCENARIO 663758] Only invoice lines of items and resources have a product code, because only items and resources are exported as products
        InitializeSAFTExport();

        // [GIVEN] Posted sales and purchase invoices and credit memos, each with an item line of item "I" and a G/L account line
        ItemNo := CreateItemWithDescription();
        SalesInvoiceNo := PostSalesDocumentWithGLAccountLine(Enum::"Sales Document Type"::Invoice, CreateDanishCustomer(), ItemNo);
        SalesCreditMemoNo := PostSalesDocumentWithGLAccountLine(Enum::"Sales Document Type"::"Credit Memo", CreateDanishCustomer(), ItemNo);
        PurchaseInvoiceNo := PostPurchaseDocumentWithGLAccountLine(Enum::"Purchase Document Type"::Invoice, CreateDanishVendor(), ItemNo);
        PurchaseCreditMemoNo := PostPurchaseDocumentWithGLAccountLine(Enum::"Purchase Document Type"::"Credit Memo", CreateDanishVendor(), ItemNo);

        // [WHEN] Export the audit file
        // [THEN] The audit files meet the key constraints of the schema, so the product code of each invoice line refers to a product
        ExportAndVerifySAFTFiles(AuditFileExportHeader, Enum::"SAF-T Modification"::"DK 2.1", WorkDate(), WorkDate(), false, false, 3);

        // [THEN] The item lines have the product code "I" and the G/L account lines have no product code
        VerifyInvoiceLineProductCodes(AuditFileExportHeader, 'SalesInvoices', SalesInvoiceNo, ItemNo);
        VerifyInvoiceLineProductCodes(AuditFileExportHeader, 'SalesInvoices', SalesCreditMemoNo, ItemNo);
        VerifyInvoiceLineProductCodes(AuditFileExportHeader, 'PurchaseInvoices', PurchaseInvoiceNo, ItemNo);
        VerifyInvoiceLineProductCodes(AuditFileExportHeader, 'PurchaseInvoices', PurchaseCreditMemoNo, ItemNo);
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerYes')]
    procedure TaxTotalsOfPurchaseDocumentsWithReverseChargeVATHavePostedVATAfterVATRateChange()
    var
        AuditFileExportHeader: Record "Audit File Export Header";
        VATPostingSetup: Record "VAT Posting Setup";
        LibraryERM: Codeunit "Library - ERM";
        VendorNo: Code[20];
        ItemNo: Code[20];
        InvoiceNo: Code[20];
        CreditMemoNo: Code[20];
    begin
        // [FEATURE] [RegF][DK] SAF-T Financial format version 2.1
        // [SCENARIO 663758] Tax totals of purchase documents with reverse charge VAT and without VAT entries have the posted VAT also when the VAT percentage of the setup was changed afterwards
        InitializeSAFTExport();

        // [GIVEN] VAT posting setup "S" with reverse charge VAT of 25 %
        LibraryERM.CreateVATPostingSetupWithAccounts(VATPostingSetup, VATPostingSetup."VAT Calculation Type"::"Reverse Charge VAT", 25);
        VATPostingSetup.Validate("Reverse Chrg. VAT Acc.", LibraryERM.CreateGLAccountNo());
        VATPostingSetup.Modify(true);
        SetupVATPostingSetupsForSAFT();
        VATPostingSetup.Get(VATPostingSetup."VAT Bus. Posting Group", VATPostingSetup."VAT Prod. Posting Group");

        // [GIVEN] Posted purchase invoice with base 320 and VAT 80 and credit memo with base 80 and VAT 20, with "S" and without VAT entries
        VendorNo := CreateVendorWithVATBusPostingGroup(VATPostingSetup."VAT Bus. Posting Group");
        ItemNo := CreateItemWithVATProdPostingGroup(VATPostingSetup."VAT Prod. Posting Group");
        InvoiceNo := PostPurchaseDocument(Enum::"Purchase Document Type"::Invoice, VendorNo, ItemNo, WorkDate(), '');
        CreditMemoNo := PostPurchaseDocument(Enum::"Purchase Document Type"::"Credit Memo", VendorNo, ItemNo, WorkDate(), '');
        DeleteVATEntriesOfDocument(InvoiceNo);
        DeleteVATEntriesOfDocument(CreditMemoNo);

        // [GIVEN] The VAT percentage of "S" is changed to 20 % afterwards
        VATPostingSetup."VAT %" := 20;
        VATPostingSetup.Modify();

        // [WHEN] Export the audit file
        ExportAndVerifySAFTFiles(AuditFileExportHeader, Enum::"SAF-T Modification"::"DK 2.1", WorkDate(), WorkDate(), false, false, 3);

        // [THEN] The tax totals of both documents have the posted VAT and the VAT percentage 25
        VerifyAuditFileNodeDecimalValue(AuditFileExportHeader, 3, GetPurchaseTaxTotalsXPath(InvoiceNo, VATPostingSetup."Purchase Tax Code SAF-T") + '/n:TaxAmount/n:Amount', 80);
        VerifyAuditFileNodeDecimalValue(AuditFileExportHeader, 3, GetPurchaseTaxTotalsXPath(InvoiceNo, VATPostingSetup."Purchase Tax Code SAF-T") + '/n:TaxPercentage', 25);
        VerifyAuditFileNodeDecimalValue(AuditFileExportHeader, 3, GetPurchaseTaxTotalsXPath(CreditMemoNo, VATPostingSetup."Purchase Tax Code SAF-T") + '/n:TaxAmount/n:Amount', 20);
        VerifyAuditFileNodeDecimalValue(AuditFileExportHeader, 3, GetPurchaseTaxTotalsXPath(CreditMemoNo, VATPostingSetup."Purchase Tax Code SAF-T") + '/n:TaxPercentage', 25);
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerYes')]
    procedure TaxTotalsOfPurchaseDocumentsWithReverseChargeVATWithoutVATEntriesInSAFTVersion21()
    var
        AuditFileExportHeader: Record "Audit File Export Header";
        VATPostingSetup: Record "VAT Posting Setup";
        PurchInvLine: Record "Purch. Inv. Line";
        PurchCrMemoLine: Record "Purch. Cr. Memo Line";
        LibraryERM: Codeunit "Library - ERM";
        VendorNo: Code[20];
        ItemNo: Code[20];
        InvoiceNo: Code[20];
        CreditMemoNo: Code[20];
        TaxTotalsXPath: Text;
    begin
        // [FEATURE] [RegF][DK] SAF-T Financial format version 2.1
        // [SCENARIO 663758] Tax totals of purchase invoices and credit memos with reverse charge VAT and without VAT entries have the VAT of the VAT posting setup
        InitializeSAFTExport();

        // [GIVEN] VAT posting setup "S" with reverse charge VAT of 25 %
        LibraryERM.CreateVATPostingSetupWithAccounts(VATPostingSetup, VATPostingSetup."VAT Calculation Type"::"Reverse Charge VAT", 25);
        VATPostingSetup.Validate("Reverse Chrg. VAT Acc.", LibraryERM.CreateGLAccountNo());
        VATPostingSetup.Modify(true);
        SetupVATPostingSetupsForSAFT();
        VATPostingSetup.Get(VATPostingSetup."VAT Bus. Posting Group", VATPostingSetup."VAT Prod. Posting Group");

        // [GIVEN] Posted purchase invoice "I" and credit memo "C" with "S", without VAT entries, for example after VAT date compression
        VendorNo := CreateVendorWithVATBusPostingGroup(VATPostingSetup."VAT Bus. Posting Group");
        ItemNo := CreateItemWithVATProdPostingGroup(VATPostingSetup."VAT Prod. Posting Group");
        InvoiceNo := PostPurchaseDocument(Enum::"Purchase Document Type"::Invoice, VendorNo, ItemNo, WorkDate(), '');
        CreditMemoNo := PostPurchaseDocument(Enum::"Purchase Document Type"::"Credit Memo", VendorNo, ItemNo, WorkDate(), '');
        DeleteVATEntriesOfDocument(InvoiceNo);
        DeleteVATEntriesOfDocument(CreditMemoNo);

        // [WHEN] Export the audit file
        ExportAndVerifySAFTFiles(AuditFileExportHeader, Enum::"SAF-T Modification"::"DK 2.1", WorkDate(), WorkDate(), false, false, 3);

        // [THEN] The tax totals of "I" and "C" have the VAT rate of "S" and the reverse charge VAT of their tax base
        PurchInvLine.SetRange("Document No.", InvoiceNo);
        PurchInvLine.FindFirst();
        TaxTotalsXPath :=
            '/n:AuditFile/n:SourceDocuments/n:PurchaseInvoices/n:Invoice[n:InvoiceNo="' + InvoiceNo + '"]/n:DocumentTotals/n:TaxInformationTotals[n:TaxCode="' +
            VATPostingSetup."Purchase Tax Code SAF-T" + '"]';
        VerifyAuditFileNodeDecimalValue(AuditFileExportHeader, 3, TaxTotalsXPath + '/n:TaxPercentage', VATPostingSetup."VAT %");
        VerifyAuditFileNodeDecimalValue(AuditFileExportHeader, 3, TaxTotalsXPath + '/n:TaxBase', PurchInvLine."VAT Base Amount");
        VerifyAuditFileNodeDecimalValue(
            AuditFileExportHeader, 3, TaxTotalsXPath + '/n:TaxAmount/n:Amount', Round(PurchInvLine."VAT Base Amount" * VATPostingSetup."VAT %" / 100, 0.01));

        PurchCrMemoLine.SetRange("Document No.", CreditMemoNo);
        PurchCrMemoLine.FindFirst();
        TaxTotalsXPath :=
            '/n:AuditFile/n:SourceDocuments/n:PurchaseInvoices/n:Invoice[n:InvoiceNo="' + CreditMemoNo + '"]/n:DocumentTotals/n:TaxInformationTotals[n:TaxCode="' +
            VATPostingSetup."Purchase Tax Code SAF-T" + '"]';
        VerifyAuditFileNodeDecimalValue(AuditFileExportHeader, 3, TaxTotalsXPath + '/n:TaxPercentage', VATPostingSetup."VAT %");
        VerifyAuditFileNodeDecimalValue(AuditFileExportHeader, 3, TaxTotalsXPath + '/n:TaxBase', PurchCrMemoLine."VAT Base Amount");
        VerifyAuditFileNodeDecimalValue(
            AuditFileExportHeader, 3, TaxTotalsXPath + '/n:TaxAmount/n:Amount', Round(PurchCrMemoLine."VAT Base Amount" * VATPostingSetup."VAT %" / 100, 0.01));
    end;

    [Test]
    procedure DataCheckFailsForMissingVATPostingSetupOfDocumentWithoutVATEntries()
    var
        AuditFileExportHeader: Record "Audit File Export Header";
        VATPostingSetup: Record "VAT Posting Setup";
        LibraryERM: Codeunit "Library - ERM";
        Assert: Codeunit Assert;
        InvoiceNo: Code[20];
    begin
        // [FEATURE] [RegF][DK] SAF-T Financial format version 2.1
        // [SCENARIO 650146] Data check fails when a posted document without VAT entries uses a VAT posting setup that does not exist
        InitializeSAFTExport();

        // [GIVEN] Posted sales invoice without VAT entries whose VAT posting setup "S" was deleted afterwards
        LibraryERM.CreateVATPostingSetupWithAccounts(VATPostingSetup, VATPostingSetup."VAT Calculation Type"::"Normal VAT", 25);
        InvoiceNo :=
            PostSalesDocument(
                Enum::"Sales Document Type"::Invoice, CreateCustomerWithVATBusPostingGroup(VATPostingSetup."VAT Bus. Posting Group"), '',
                CreateItemWithVATProdPostingGroup(VATPostingSetup."VAT Prod. Posting Group"), WorkDate(), '');
        DeleteVATEntriesOfDocument(InvoiceNo);
        VATPostingSetup.Delete();

        // [WHEN] Check the audit file export document with SAF-T version 2.1
        CreateSAFTExportDoc(
            AuditFileExportHeader, CreateGLAccountMapping(WorkDate()), Enum::"SAF-T Modification"::"DK 2.1", WorkDate(), WorkDate(), false, false);

        // [THEN] Data check reports the missing VAT posting setup "S"
        Assert.IsTrue(
            GetDataCheckErrors(AuditFileExportHeader).Contains(
                StrSubstNo(VATPostingSetupMissingTxt, VATPostingSetup."VAT Bus. Posting Group", VATPostingSetup."VAT Prod. Posting Group", InvoiceNo)),
            'Data check must report the missing VAT posting setup.');
    end;

    [Test]
    procedure DataCheckFailsForUnmappedReceivablesAccountInSAFTVersion21()
    var
        AuditFileExportHeader: Record "Audit File Export Header";
        Customer: Record Customer;
        CustomerPostingGroup: Record "Customer Posting Group";
        Assert: Codeunit Assert;
        GLAccountMappingCode: Code[20];
    begin
        // [FEATURE] [RegF][DK] SAF-T Financial format version 2.1
        // [SCENARIO 650146] Data check fails when the receivables account exported for a customer with entries in the period is not mapped, also without G/L entries
        InitializeSAFTExport();

        // [GIVEN] Customer with a posted sales invoice in the period
        Customer.Get(CreateDanishCustomer());
        PostSalesInvoice(Customer."No.", '');
        GLAccountMappingCode := CreateGLAccountMapping(WorkDate());

        // [GIVEN] Customer posting group of the customer changed to "P" whose receivables account "R" has no G/L entries and is not mapped
        CreateCustomerPostingGroupWithNewAccount(CustomerPostingGroup);
        Customer."Customer Posting Group" := CustomerPostingGroup.Code;
        Customer.Modify();

        // [WHEN] Check the audit file export document with SAF-T version 2.1
        CreateSAFTExportDoc(
            AuditFileExportHeader, GLAccountMappingCode, Enum::"SAF-T Modification"::"DK 2.1", WorkDate(), WorkDate(), false, false);

        // [THEN] Data check reports that "R" is not mapped
        Assert.IsTrue(
            GetDataCheckErrors(AuditFileExportHeader).Contains(StrSubstNo(ReferencedGLAccountNotMappedTxt, CustomerPostingGroup."Receivables Account")),
            'Data check must report the unmapped receivables account.');
    end;

    [Test]
    procedure DataCheckIgnoresCustomerDataWhenCustomersAreNotExportedInSAFTVersion21()
    var
        AuditFileExportHeader: Record "Audit File Export Header";
        Customer: Record Customer;
        CustomerPostingGroup: Record "Customer Posting Group";
        CustomerBankAccount: Record "Customer Bank Account";
        Assert: Codeunit Assert;
        LibraryUtility: Codeunit "Library - Utility";
        GLAccountMappingCode: Code[20];
        DataCheckErrors: Text;
    begin
        // [FEATURE] [RegF][DK] SAF-T Financial format version 2.1
        // [SCENARIO 663758] Data check does not report the receivables account, the address and the bank account of a customer when no section exports them
        InitializeSAFTExport();

        // [GIVEN] Customer "C" with a posted sales invoice in the period
        Customer.Get(CreateDanishCustomer());
        PostSalesInvoice(Customer."No.", '');
        GLAccountMappingCode := CreateGLAccountMapping(WorkDate());

        // [GIVEN] "C" has an unmapped receivables account "R", no city and bank account "B" without IBAN and bank branch number
        CreateCustomerPostingGroupWithNewAccount(CustomerPostingGroup);
        Customer."Customer Posting Group" := CustomerPostingGroup.Code;
        Customer.City := '';
        Customer.Modify();
        CustomerBankAccount.Init();
        CustomerBankAccount."Customer No." := Customer."No.";
        CustomerBankAccount.Code := CopyStr(LibraryUtility.GenerateGUID(), 1, MaxStrLen(CustomerBankAccount.Code));
        CustomerBankAccount.Insert();

        // [GIVEN] Export of customers, sales invoices and payments is disabled
        SetExportDataTypeEnabled(Enum::"Audit File Export Data Type"::Customers, false);
        SetExportDataTypeEnabled(Enum::"Audit File Export Data Type"::SalesInvoices, false);
        SetExportDataTypeEnabled(Enum::"Audit File Export Data Type"::Payments, false);

        // [WHEN] Check the audit file export document with SAF-T version 2.1
        CreateSAFTExportDoc(
            AuditFileExportHeader, GLAccountMappingCode, Enum::"SAF-T Modification"::"DK 2.1", WorkDate(), WorkDate(), false, false);
        DataCheckErrors := GetDataCheckErrors(AuditFileExportHeader);

        // [THEN] Data check does not report "R", the city of "C" and "B"
        Assert.IsFalse(
            DataCheckErrors.Contains(StrSubstNo(ReferencedGLAccountNotMappedTxt, CustomerPostingGroup."Receivables Account")),
            'Data check must not report the receivables account when it is not exported.');
        Assert.IsFalse(
            DataCheckErrors.Contains(StrSubstNo(AddressFieldMissingTxt, Customer.FieldCaption(City), Customer.TableCaption(), Customer."No.")),
            'Data check must not report the address of the customer when it is not exported.');
        Assert.IsFalse(
            DataCheckErrors.Contains(StrSubstNo(BankAccountSortCodeMissingTxt, CustomerBankAccount.Code)),
            'Data check must not report the bank account of the customer when it is not exported.');

        // [WHEN] Export of customers is enabled
        SetExportDataTypeEnabled(Enum::"Audit File Export Data Type"::Customers, true);
        DataCheckErrors := GetDataCheckErrors(AuditFileExportHeader);

        // [THEN] Data check reports "R", the city of "C" and "B"
        Assert.IsTrue(
            DataCheckErrors.Contains(StrSubstNo(ReferencedGLAccountNotMappedTxt, CustomerPostingGroup."Receivables Account")),
            'Data check must report the unmapped receivables account.');
        Assert.IsTrue(
            DataCheckErrors.Contains(StrSubstNo(AddressFieldMissingTxt, Customer.FieldCaption(City), Customer.TableCaption(), Customer."No.")),
            'Data check must report the missing city of the customer.');
        Assert.IsTrue(
            DataCheckErrors.Contains(StrSubstNo(BankAccountSortCodeMissingTxt, CustomerBankAccount.Code)),
            'Data check must report the bank account of the customer.');
    end;

    [Test]
    procedure DataCheckIgnoresUnmappedAccountOfPostingGroupNotExportedInSAFTVersion21()
    var
        AuditFileExportHeader: Record "Audit File Export Header";
        Customer: Record Customer;
        CustomerPostingGroup: Record "Customer Posting Group";
        Assert: Codeunit Assert;
        GLAccountMappingCode: Code[20];
    begin
        // [FEATURE] [RegF][DK] SAF-T Financial format version 2.1
        // [SCENARIO 650146] Data check does not report unmapped accounts of posting groups that are not exported in the period
        InitializeSAFTExport();
        GLAccountMappingCode := CreateGLAccountMapping(WorkDate());

        // [GIVEN] Customer posting group "P" whose receivables account "R" is not mapped
        CreateCustomerPostingGroupWithNewAccount(CustomerPostingGroup);

        // [GIVEN] Customer with customer posting group "P" and without entries in the period
        Customer.Get(CreateDanishCustomer());
        Customer."Customer Posting Group" := CustomerPostingGroup.Code;
        Customer.Modify();

        // [WHEN] Check the audit file export document with SAF-T version 2.1
        CreateSAFTExportDoc(
            AuditFileExportHeader, GLAccountMappingCode, Enum::"SAF-T Modification"::"DK 2.1", WorkDate(), WorkDate(), false, false);

        // [THEN] Data check does not report "R"
        Assert.IsFalse(
            GetDataCheckErrors(AuditFileExportHeader).Contains(StrSubstNo(ReferencedGLAccountNotMappedTxt, CustomerPostingGroup."Receivables Account")),
            'Data check must not report the account of a posting group that is not exported.');
    end;

    [Test]
    procedure DataCheckFailsForUnmappedInvoiceLineAccountInSAFTVersion21()
    var
        AuditFileExportHeader: Record "Audit File Export Header";
        SalesInvoiceLine: Record "Sales Invoice Line";
        Assert: Codeunit Assert;
        GLAccountMappingCode: Code[20];
        InvoiceNo: Code[20];
    begin
        // [FEATURE] [RegF][DK] SAF-T Financial format version 2.1
        // [SCENARIO 650146] Data check fails when the account exported for an invoice line without G/L entries is not mapped
        InitializeSAFTExport();

        // [GIVEN] Posted sales invoice with a G/L account line "L" without G/L entries, whose G/L account "A" is not mapped
        InvoiceNo := PostSalesDocument(Enum::"Sales Document Type"::Invoice, CreateDanishCustomer(), '', CreateItemWithDescription(), WorkDate(), '');
        GLAccountMappingCode := CreateGLAccountMapping(WorkDate());
        InsertSalesInvoiceLineWithoutGLEntries(SalesInvoiceLine, InvoiceNo, false);

        // [WHEN] Check the audit file export document with SAF-T version 2.1
        CreateSAFTExportDoc(
            AuditFileExportHeader, GLAccountMappingCode, Enum::"SAF-T Modification"::"DK 2.1", WorkDate(), WorkDate(), false, false);

        // [THEN] Data check reports that "A" of line "L" is not mapped
        Assert.IsTrue(
            GetDataCheckErrors(AuditFileExportHeader).Contains(
                StrSubstNo(InvoiceLineAccountNotMappedTxt, SalesInvoiceLine."No.", SalesInvoiceLine."Line No.", InvoiceNo)),
            'Data check must report the unmapped account of the invoice line.');

        // [WHEN] Check the audit file export document with SAF-T version 1.0
        SetSAFTModification(Enum::"SAF-T Modification"::DK);

        // [THEN] Data check does not report the account of the invoice line, because SAF-T 1.0 does not export it
        Assert.IsFalse(
            GetDataCheckErrors(AuditFileExportHeader).Contains(
                StrSubstNo(InvoiceLineAccountNotMappedTxt, SalesInvoiceLine."No.", SalesInvoiceLine."Line No.", InvoiceNo)),
            'Data check must not report the account of the invoice line for SAF-T 1.0.');
    end;

    [Test]
    procedure DataCheckIgnoresInvoiceLineAccountWhenSalesInvoicesAreNotExported()
    var
        AuditFileExportHeader: Record "Audit File Export Header";
        AuditExportDataTypeSetup: Record "Audit Export Data Type Setup";
        SalesInvoiceLine: Record "Sales Invoice Line";
        Assert: Codeunit Assert;
        GLAccountMappingCode: Code[20];
        InvoiceNo: Code[20];
    begin
        // [FEATURE] [RegF][DK] SAF-T Financial format version 2.1
        // [SCENARIO 650146] Data check does not report the account of an invoice line when sales invoices are not exported
        InitializeSAFTExport();

        // [GIVEN] Posted sales invoice with a G/L account line "L" without G/L entries, whose G/L account "A" is not mapped
        InvoiceNo := PostSalesDocument(Enum::"Sales Document Type"::Invoice, CreateDanishCustomer(), '', CreateItemWithDescription(), WorkDate(), '');
        GLAccountMappingCode := CreateGLAccountMapping(WorkDate());
        InsertSalesInvoiceLineWithoutGLEntries(SalesInvoiceLine, InvoiceNo, false);

        // [GIVEN] Export of sales invoices is disabled
        AuditExportDataTypeSetup.Get(Enum::"Audit File Export Format"::SAFT, Enum::"Audit File Export Data Type"::SalesInvoices);
        AuditExportDataTypeSetup."Export Enabled" := false;
        AuditExportDataTypeSetup.Modify();

        // [WHEN] Check the audit file export document with SAF-T version 2.1
        CreateSAFTExportDoc(
            AuditFileExportHeader, GLAccountMappingCode, Enum::"SAF-T Modification"::"DK 2.1", WorkDate(), WorkDate(), false, false);

        // [THEN] Data check does not report "A" of line "L"
        Assert.IsFalse(
            GetDataCheckErrors(AuditFileExportHeader).Contains(
                StrSubstNo(InvoiceLineAccountNotMappedTxt, SalesInvoiceLine."No.", SalesInvoiceLine."Line No.", InvoiceNo)),
            'Data check must not report the account of an invoice line that is not exported.');
    end;

    [Test]
    procedure DataCheckUsesOwnAccountOfGLAccountLineWithoutGLEntriesAndSharedPostingGroups()
    var
        AuditFileExportHeader: Record "Audit File Export Header";
        SalesInvoiceLine: Record "Sales Invoice Line";
        Assert: Codeunit Assert;
        GLAccountMappingCode: Code[20];
        InvoiceNo: Code[20];
    begin
        // [FEATURE] [RegF][DK] SAF-T Financial format version 2.1
        // [SCENARIO 663758] The account of a G/L account line without G/L entries is its own G/L account, also when another line of the document has the same posting groups and dimensions
        InitializeSAFTExport();

        // [GIVEN] Posted sales invoice with an item line "I" and a G/L account line "L" without G/L entries
        // [GIVEN] "L" has the posting groups and the dimensions of "I", and its G/L account "A" is not mapped
        InvoiceNo := PostSalesDocument(Enum::"Sales Document Type"::Invoice, CreateDanishCustomer(), '', CreateItemWithDescription(), WorkDate(), '');
        GLAccountMappingCode := CreateGLAccountMapping(WorkDate());
        InsertSalesInvoiceLineWithoutGLEntries(SalesInvoiceLine, InvoiceNo, true);

        // [WHEN] Check the audit file export document with SAF-T version 2.1
        CreateSAFTExportDoc(
            AuditFileExportHeader, GLAccountMappingCode, Enum::"SAF-T Modification"::"DK 2.1", WorkDate(), WorkDate(), false, false);

        // [THEN] Data check reports that "A" of line "L" is not mapped, instead of checking the account of the G/L entries of "I"
        Assert.IsTrue(
            GetDataCheckErrors(AuditFileExportHeader).Contains(
                StrSubstNo(InvoiceLineAccountNotMappedTxt, SalesInvoiceLine."No.", SalesInvoiceLine."Line No.", InvoiceNo)),
            'Data check must report the unmapped account of the G/L account line.');
    end;

    [Test]
    procedure DataCheckIgnoresDocumentWithoutVATEntriesWhenPurchaseInvoicesAreNotExported()
    var
        AuditFileExportHeader: Record "Audit File Export Header";
        AuditExportDataTypeSetup: Record "Audit Export Data Type Setup";
        VATPostingSetup: Record "VAT Posting Setup";
        LibraryERM: Codeunit "Library - ERM";
        Assert: Codeunit Assert;
        GLAccountMappingCode: Code[20];
        InvoiceNo: Code[20];
    begin
        // [FEATURE] [RegF][DK] SAF-T Financial format version 2.1
        // [SCENARIO 663758] Data check does not report the missing VAT posting setup of a purchase invoice without VAT entries when purchase invoices are not exported
        InitializeSAFTExport();

        // [GIVEN] Posted purchase invoice "P" without VAT entries whose VAT posting setup "S" was deleted afterwards
        LibraryERM.CreateVATPostingSetupWithAccounts(VATPostingSetup, VATPostingSetup."VAT Calculation Type"::"Normal VAT", 25);
        InvoiceNo :=
            PostPurchaseDocument(
                Enum::"Purchase Document Type"::Invoice, CreateVendorWithVATBusPostingGroup(VATPostingSetup."VAT Bus. Posting Group"),
                CreateItemWithVATProdPostingGroup(VATPostingSetup."VAT Prod. Posting Group"), WorkDate(), '');
        DeleteVATEntriesOfDocument(InvoiceNo);
        VATPostingSetup.Delete();
        GLAccountMappingCode := CreateGLAccountMapping(WorkDate());

        // [GIVEN] Export of purchase invoices is disabled
        AuditExportDataTypeSetup.Get(Enum::"Audit File Export Format"::SAFT, Enum::"Audit File Export Data Type"::PurchaseInvoices);
        AuditExportDataTypeSetup."Export Enabled" := false;
        AuditExportDataTypeSetup.Modify();

        // [WHEN] Check the audit file export document with SAF-T version 2.1
        CreateSAFTExportDoc(
            AuditFileExportHeader, GLAccountMappingCode, Enum::"SAF-T Modification"::"DK 2.1", WorkDate(), WorkDate(), false, false);

        // [THEN] Data check does not report "S" of "P"
        Assert.IsFalse(
            GetDataCheckErrors(AuditFileExportHeader).Contains(
                StrSubstNo(VATPostingSetupMissingTxt, VATPostingSetup."VAT Bus. Posting Group", VATPostingSetup."VAT Prod. Posting Group", InvoiceNo)),
            'Data check must not report the VAT posting setup of a document that is not exported.');

        // [WHEN] Export of purchase invoices is enabled
        AuditExportDataTypeSetup."Export Enabled" := true;
        AuditExportDataTypeSetup.Modify();

        // [THEN] Data check reports "S" of "P"
        Assert.IsTrue(
            GetDataCheckErrors(AuditFileExportHeader).Contains(
                StrSubstNo(VATPostingSetupMissingTxt, VATPostingSetup."VAT Bus. Posting Group", VATPostingSetup."VAT Prod. Posting Group", InvoiceNo)),
            'Data check must report the missing VAT posting setup of an exported purchase invoice.');
    end;

    [Test]
    procedure DataCheckIgnoresAcquisitionCostAccountWhenAssetsAreNotExported()
    var
        AuditFileExportHeader: Record "Audit File Export Header";
        AuditExportDataTypeSetup: Record "Audit Export Data Type Setup";
        FixedAsset: Record "Fixed Asset";
        FAPostingGroup: Record "FA Posting Group";
        GLAccountMappingLine: Record "G/L Account Mapping Line";
        Assert: Codeunit Assert;
        GLAccountMappingCode: Code[20];
        PeriodDate: Date;
    begin
        // [FEATURE] [RegF][DK] SAF-T Financial format version 2.1
        // [SCENARIO 663758] Data check does not report the unmapped acquisition cost account of a fixed asset when assets are not exported
        // [GIVEN] Fixed asset with acquisition cost posted before the export period
        PostFixedAssetAcquisition(InitializeSAFTExport());
        FixedAsset.FindFirst();
        FAPostingGroup.Get(FixedAsset."FA Posting Group");

        // [GIVEN] G/L account mapping of the export period without the acquisition cost account "A", which has no entries in the period
        PeriodDate := CalcDate('<1Y>', WorkDate());
        GLAccountMappingCode := CreateGLAccountMapping(PeriodDate);
        GLAccountMappingLine.Get(GLAccountMappingCode, FAPostingGroup."Acquisition Cost Account");
        GLAccountMappingLine.Delete();

        // [GIVEN] Export of assets is disabled
        AuditExportDataTypeSetup.Get(Enum::"Audit File Export Format"::SAFT, Enum::"Audit File Export Data Type"::Assets);
        AuditExportDataTypeSetup."Export Enabled" := false;
        AuditExportDataTypeSetup.Modify();

        // [WHEN] Check the audit file export document with SAF-T version 2.1
        CreateSAFTExportDoc(
            AuditFileExportHeader, GLAccountMappingCode, Enum::"SAF-T Modification"::"DK 2.1", PeriodDate, PeriodDate, false, false);

        // [THEN] Data check does not report "A", because it is only exported in the Assets section
        Assert.IsFalse(
            GetDataCheckErrors(AuditFileExportHeader).Contains(StrSubstNo(ReferencedGLAccountNotMappedTxt, FAPostingGroup."Acquisition Cost Account")),
            'Data check must not report the acquisition cost account when assets are not exported.');

        // [WHEN] Export of assets is enabled
        AuditExportDataTypeSetup."Export Enabled" := true;
        AuditExportDataTypeSetup.Modify();

        // [THEN] Data check reports "A"
        Assert.IsTrue(
            GetDataCheckErrors(AuditFileExportHeader).Contains(StrSubstNo(ReferencedGLAccountNotMappedTxt, FAPostingGroup."Acquisition Cost Account")),
            'Data check must report the unmapped acquisition cost account when assets are exported.');
    end;

    [Test]
    procedure RestartOfSingleAuditFileFailsWhenSAFTVersionDiffersFromGeneratedFiles()
    var
        AuditFileExportHeader: Record "Audit File Export Header";
        AuditFileExportLine: Record "Audit File Export Line";
        AuditFileExportMgt: Codeunit "Audit File Export Mgt.";
        Assert: Codeunit Assert;
    begin
        // [FEATURE] [RegF][DK] SAF-T Financial format version 2.1
        // [SCENARIO 650146] A single audit file cannot be restarted in another SAF-T version than the generated audit files of the export
        // [GIVEN] Audit file export document "D" with audit file 1 generated in SAF-T 1.0 and failed audit file 2
        SetupSAFTModificationDK(Enum::"SAF-T Modification"::DK);
        CreateAuditFileExportDoc(AuditFileExportHeader);
        AuditFileExportHeader.Status := AuditFileExportHeader.Status::Failed;
        AuditFileExportHeader.Modify();
        InsertAuditFileExportLine(AuditFileExportHeader.ID, 1, AuditFileExportLine.Status::Completed, '1.0');
        InsertAuditFileExportLine(AuditFileExportHeader.ID, 2, AuditFileExportLine.Status::Failed, '');

        // [GIVEN] SAF-T version 2.1 is selected in the setup
        SetSAFTModification(Enum::"SAF-T Modification"::"DK 2.1");

        // [WHEN] Restart audit file 2
        AuditFileExportLine.SetRange(ID, AuditFileExportHeader.ID);
        AuditFileExportLine.SetRange("Line No.", 2);
        asserterror AuditFileExportMgt.RestartTaskOnExportLine(AuditFileExportLine);

        // [THEN] Error that the audit files of "D" were generated in SAF-T 1.0
        Assert.ExpectedError(StrSubstNo(SAFTVersionOfExportDiffersTxt, AuditFileExportHeader.ID, '1.0', '2.1'));
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerYes')]
    procedure ExportedSAFTVersion21FilesWithFixedAssetsAreValidAgainstSchema()
    var
        FixedAsset: Record "Fixed Asset";
        LibraryFixedAsset: Codeunit "Library - Fixed Asset";
        BankAccountNo: Code[20];
    begin
        // [FEATURE] [RegF][DK] SAF-T Financial format version 2.1
        // [SCENARIO 650146] All xml files of a SAF-T 2.1 export with fixed assets are valid against the schema
        BankAccountNo := InitializeSAFTExport();

        // [GIVEN] Fixed asset with posted acquisition cost
        PostFixedAssetAcquisition(BankAccountNo);

        // [GIVEN] Fixed asset without acquisition cost
        LibraryFixedAsset.CreateFAWithPostingGroup(FixedAsset);

        // [WHEN] Export the audit file
        // [THEN] Assets and asset transactions are valid against the schema
        ExportAndVerifySAFTVersion21Files(WorkDate(), WorkDate(), false, false, 3);
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerYes')]
    procedure ExportedSAFTVersion21FilesWithShippingAddressesAreValidAgainstSchema()
    var
        Location: Record Location;
    begin
        // [FEATURE] [RegF][DK] SAF-T Financial format version 2.1
        // [SCENARIO 650146] All xml files of a SAF-T 2.1 export with ship-to and ship-from addresses are valid against the schema
        InitializeSAFTExport();

        // [GIVEN] Sales invoice with ship-to address shipped from a location with address
        CreateLocationWithAddress(Location);
        PostSalesInvoiceWithShipToAddress(CreateDanishCustomer(), Location.Code);

        // [GIVEN] Purchase invoice received at a location with address
        PostPurchaseInvoiceAtLocation(CreateDanishVendor(), Location.Code);

        // [WHEN] Export the audit file
        // [THEN] Three xml files are created and every file is valid against the schema
        ExportAndVerifySAFTVersion21Files(WorkDate(), WorkDate(), false, false, 3);
    end;

    [Test]
    procedure IncompleteSAFTFileIsNotValidAgainstSchema()
    var
        TempBlob: Codeunit "Temp Blob";
        Assert: Codeunit Assert;
        XmlOutStream: OutStream;
        XmlInStream: InStream;
    begin
        // [FEATURE] [RegF][DK] SAF-T Financial format version 2.1
        // [SCENARIO 650146] The schema validation used by the export tests rejects a file without the mandatory nodes
        // [GIVEN] SAF-T file with an empty header
        TempBlob.CreateOutStream(XmlOutStream, TextEncoding::UTF8);
        XmlOutStream.WriteText('<?xml version="1.0" encoding="UTF-8"?><AuditFile xmlns="' + NamespaceUriTxt + '"><Header/></AuditFile>');
        TempBlob.CreateInStream(XmlInStream, TextEncoding::UTF8);

        // [WHEN] Validate the file against the Danish SAF-T 2.1 schema
        // [THEN] The file is not valid
        Assert.IsFalse(IsValidAgainstSAFTSchema(XmlInStream, SchemaVersion21ResourceTxt), 'An incomplete SAF-T file must not be valid against the schema.');
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerYes')]
    procedure ExportedSAFTVersion10FilesAreValidAgainstSchema()
    var
        AuditFileExportHeader: Record "Audit File Export Header";
        DimensionValue: Record "Dimension Value";
        ForeignCustomer: Record Customer;
        CustomerNo: Code[20];
        VendorNo: Code[20];
        ItemNo: Code[20];
        PurchasedItemNo: Code[20];
        InvoiceNo: Code[20];
        PostingDate: Date;
    begin
        // [FEATURE] [RegF][DK] SAF-T Financial format version 2.1
        // [SCENARIO 650146] All xml files of a SAF-T 1.0 export are still valid against the Danish SAF-T 1.0 schema
        // [GIVEN] SAF-T setup for Denmark where only data created by the test is exported and fiscal year starting on 1 January 2026
        InitializeSAFTExport();
        CreateFiscalYear(DMY2Date(1, 1, 2026));
        PostingDate := DMY2Date(15, 6, 2026);
        CreateDimensionForSAFT(DimensionValue);

        // [GIVEN] Posted sales invoice with applied credit memo and purchase invoice with applied credit memo in 2026
        // [GIVEN] The purchased item has positive stock, because SAF-T 1.0 exports an empty PhysicalStock node when there is only negative stock
        CustomerNo := CreateDanishCustomer();
        VendorNo := CreateDanishVendor();
        ItemNo := CreateItemWithDescription();
        InvoiceNo := PostSalesDocument(Enum::"Sales Document Type"::Invoice, CustomerNo, '', ItemNo, PostingDate, '');
        PostSalesDocument(Enum::"Sales Document Type"::"Credit Memo", CustomerNo, '', ItemNo, PostingDate, InvoiceNo);
        PurchasedItemNo := CreateItemWithDescription();
        InvoiceNo := PostPurchaseDocument(Enum::"Purchase Document Type"::Invoice, VendorNo, PurchasedItemNo, PostingDate, '');
        PostPurchaseDocument(Enum::"Purchase Document Type"::"Credit Memo", VendorNo, PurchasedItemNo, PostingDate, InvoiceNo);

        // [GIVEN] Posted sales invoice for a German customer with German registration number
        ForeignCustomer.Get(CreateForeignCustomer(''));
        ForeignCustomer."Registration Number" := 'HRB 12345';
        ForeignCustomer.Modify();
        PostSalesDocument(Enum::"Sales Document Type"::Invoice, ForeignCustomer."No.", '', ItemNo, PostingDate, '');


        // [GIVEN] There are items but no resources, so no empty product is exported for the resources
        // [WHEN] Export the audit file in SAF-T 1.0
        // [THEN] Three xml files are created and every file is valid against the Danish SAF-T 1.0 schema
        ExportAndVerifySAFTFiles(AuditFileExportHeader, Enum::"SAF-T Modification"::DK, PostingDate, PostingDate, false, false, 3);
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerYes')]
    procedure VendorPaymentHasTaxPointDateOfAppliedInvoiceInSAFTVersion21()
    var
        AuditFileExportHeader: Record "Audit File Export Header";
        PurchInvHeader: Record "Purch. Inv. Header";
        BankAccountNo: Code[20];
        VendorNo: Code[20];
    begin
        // [FEATURE] [RegF][DK] SAF-T Financial format version 2.1
        // [SCENARIO 650146] Tax point date of a vendor payment is the document date of the purchase invoice that the payment is applied to
        BankAccountNo := InitializeSAFTExport();

        // [GIVEN] Posted purchase invoice and vendor payment applied to the invoice
        VendorNo := CreateDanishVendor();
        PurchInvHeader.Get(PostPurchaseDocument(Enum::"Purchase Document Type"::Invoice, VendorNo, CreateItemWithDescription(), WorkDate(), ''));
        PostVendorPayment(VendorNo, BankAccountNo, PurchInvHeader."No.");

        // [WHEN] Export the audit file
        ExportAndVerifySAFTFiles(AuditFileExportHeader, Enum::"SAF-T Modification"::"DK 2.1", WorkDate(), WorkDate(), false, false, 3);

        // [THEN] Tax point date of the vendor payment line is the document date of the purchase invoice
        VerifyAuditFileNodeValue(
            AuditFileExportHeader, 3, '/n:AuditFile/n:SourceDocuments/n:Payments/n:Payment/n:Line[n:SupplierID="' + VendorNo + '"]/n:TaxPointDate',
            Format(PurchInvHeader."Document Date", 0, 9));
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerYes')]
    procedure PurchaseInvoiceWithIncompleteAddressIsExportedWithAddressOfVendorInSAFTVersion21()
    var
        AuditFileExportHeader: Record "Audit File Export Header";
        PurchInvHeader: Record "Purch. Inv. Header";
        Vendor: Record Vendor;
    begin
        // [FEATURE] [RegF][DK] SAF-T Financial format version 2.1
        // [SCENARIO 650146] A posted purchase invoice without pay-to city is exported with the address of the vendor, because the billing address is mandatory
        InitializeSAFTExport();

        // [GIVEN] Posted purchase invoice "I" for vendor "V" with city "Odense"
        Vendor.Get(CreateDanishVendor());
        PurchInvHeader.Get(PostPurchaseDocument(Enum::"Purchase Document Type"::Invoice, Vendor."No.", CreateItemWithDescription(), WorkDate(), ''));

        // [GIVEN] Pay-to city of "I" is empty
        PurchInvHeader."Pay-to City" := '';
        PurchInvHeader.Modify();

        // [WHEN] Export the audit file
        ExportAndVerifySAFTFiles(AuditFileExportHeader, Enum::"SAF-T Modification"::"DK 2.1", WorkDate(), WorkDate(), false, false, 3);

        // [THEN] The files are valid against the schema and the billing address of "I" has city "Odense"
        VerifyAuditFileNodeValue(
            AuditFileExportHeader, 3,
            '/n:AuditFile/n:SourceDocuments/n:PurchaseInvoices/n:Invoice[n:InvoiceNo="' + PurchInvHeader."No." + '"]/n:SupplierInfo/n:BillingAddress/n:City',
            Vendor.City);
    end;

    [Test]
    procedure DataCheckFailsForExportedVendorWithoutCityInSAFTVersion21()
    var
        AuditFileExportHeader: Record "Audit File Export Header";
        VendorWithEntries: Record Vendor;
        VendorWithoutEntries: Record Vendor;
        Assert: Codeunit Assert;
        Errors: Text;
    begin
        // [FEATURE] [RegF][DK] SAF-T Financial format version 2.1
        // [SCENARIO 650146] Data check fails for a vendor without city that is exported, but not for a vendor without city and without entries in the period
        InitializeSAFTExport();

        // [GIVEN] Vendor "V1" with a posted purchase invoice in the period and without city
        VendorWithEntries.Get(CreateDanishVendor());
        PostPurchaseInvoice(VendorWithEntries."No.");
        VendorWithEntries.City := '';
        VendorWithEntries.Modify();

        // [GIVEN] Vendor "V2" without entries and without city
        VendorWithoutEntries.Get(CreateDanishVendor());
        VendorWithoutEntries.City := '';
        VendorWithoutEntries.Modify();

        // [WHEN] Check the audit file export document with SAF-T version 2.1
        CreateSAFTExportDoc(
            AuditFileExportHeader, CreateGLAccountMapping(WorkDate()), Enum::"SAF-T Modification"::"DK 2.1", WorkDate(), WorkDate(), false, false);
        Errors := GetDataCheckErrors(AuditFileExportHeader);

        // [THEN] Data check reports the missing city of "V1" but not of "V2"
        Assert.IsTrue(
            Errors.Contains(StrSubstNo(AddressFieldMissingTxt, VendorWithEntries.FieldCaption(City), VendorWithEntries.TableCaption(), VendorWithEntries."No.")),
            'Data check must report the missing city of the exported vendor.');
        Assert.IsFalse(
            Errors.Contains(StrSubstNo(AddressFieldMissingTxt, VendorWithoutEntries.FieldCaption(City), VendorWithoutEntries.TableCaption(), VendorWithoutEntries."No.")),
            'Data check must not report a vendor that is not exported.');
    end;

    [Test]
    procedure DataCheckFailsForVATPostingSetupWithoutDescriptionInSAFTVersion21()
    var
        AuditFileExportHeader: Record "Audit File Export Header";
        VATPostingSetup: Record "VAT Posting Setup";
        LibraryERM: Codeunit "Library - ERM";
        Assert: Codeunit Assert;
    begin
        // [FEATURE] [RegF][DK] SAF-T Financial format version 2.1
        // [SCENARIO 650146] Data check fails for a VAT posting setup without description, because the description of the exported tax codes is mandatory
        InitializeSAFTExport();

        // [GIVEN] VAT posting setup "S" with VAT accounts and without description
        LibraryERM.CreateVATPostingSetupWithAccounts(VATPostingSetup, VATPostingSetup."VAT Calculation Type"::"Normal VAT", 25);
        VATPostingSetup.Description := '';
        VATPostingSetup.Modify();

        // [WHEN] Check the audit file export document with SAF-T version 2.1
        CreateSAFTExportDoc(
            AuditFileExportHeader, CreateGLAccountMapping(WorkDate()), Enum::"SAF-T Modification"::"DK 2.1", WorkDate(), WorkDate(), false, false);

        // [THEN] Data check reports the missing description of "S"
        Assert.IsTrue(
            GetDataCheckErrors(AuditFileExportHeader).Contains(
                StrSubstNo(TaxCodeDescriptionMissingTxt, VATPostingSetup."VAT Bus. Posting Group", VATPostingSetup."VAT Prod. Posting Group")),
            'Data check must report the VAT posting setup without description.');
    end;

    [Test]
    procedure DataCheckFailsForVATPostingSetupWithoutTaxCodesInSAFTVersion21()
    var
        AuditFileExportHeader: Record "Audit File Export Header";
        VATPostingSetup: Record "VAT Posting Setup";
        LibraryERM: Codeunit "Library - ERM";
        Assert: Codeunit Assert;
        GLAccountMappingCode: Code[20];
        DataCheckErrors: Text;
    begin
        // [FEATURE] [RegF][DK] SAF-T Financial format version 2.1
        // [SCENARIO 663758] Data check fails for a VAT posting setup without SAF-T tax codes in SAF-T 2.1, because the tax code is mandatory in the exported tax information
        InitializeSAFTExport();

        // [GIVEN] VAT posting setup "S" without sales and purchase tax codes, for example created after the SAF-T setup
        LibraryERM.CreateVATPostingSetupWithAccounts(VATPostingSetup, VATPostingSetup."VAT Calculation Type"::"Normal VAT", 25);
        VATPostingSetup."Sales Tax Code SAF-T" := '';
        VATPostingSetup."Purchase Tax Code SAF-T" := '';
        VATPostingSetup.Modify();
        GLAccountMappingCode := CreateGLAccountMapping(WorkDate());

        // [WHEN] Check the audit file export document with SAF-T version 2.1
        CreateSAFTExportDoc(
            AuditFileExportHeader, GLAccountMappingCode, Enum::"SAF-T Modification"::"DK 2.1", WorkDate(), WorkDate(), false, false);
        DataCheckErrors := GetDataCheckErrors(AuditFileExportHeader);

        // [THEN] Data check reports the missing sales and purchase tax codes of "S"
        Assert.IsTrue(
            DataCheckErrors.Contains(
                StrSubstNo(TaxCodeMissingTxt, VATPostingSetup."VAT Bus. Posting Group", VATPostingSetup."VAT Prod. Posting Group", VATPostingSetup.FieldCaption("Sales Tax Code SAF-T"))),
            'Data check must report the missing sales tax code.');
        Assert.IsTrue(
            DataCheckErrors.Contains(
                StrSubstNo(TaxCodeMissingTxt, VATPostingSetup."VAT Bus. Posting Group", VATPostingSetup."VAT Prod. Posting Group", VATPostingSetup.FieldCaption("Purchase Tax Code SAF-T"))),
            'Data check must report the missing purchase tax code.');

        // [THEN] Data check with SAF-T version 1.0 does not report the missing tax codes, because the tax code is optional there
        SetSAFTModification(Enum::"SAF-T Modification"::DK);
        DataCheckErrors := GetDataCheckErrors(AuditFileExportHeader);
        Assert.IsFalse(
            DataCheckErrors.Contains(
                StrSubstNo(TaxCodeMissingTxt, VATPostingSetup."VAT Bus. Posting Group", VATPostingSetup."VAT Prod. Posting Group", VATPostingSetup.FieldCaption("Sales Tax Code SAF-T"))),
            'Data check must not report the missing sales tax code in SAF-T 1.0.');
        Assert.IsFalse(
            DataCheckErrors.Contains(
                StrSubstNo(TaxCodeMissingTxt, VATPostingSetup."VAT Bus. Posting Group", VATPostingSetup."VAT Prod. Posting Group", VATPostingSetup.FieldCaption("Purchase Tax Code SAF-T"))),
            'Data check must not report the missing purchase tax code in SAF-T 1.0.');
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerYes')]
    procedure PaymentTotalsHaveTaxOfTheirOwnPaymentInSAFTVersion21()
    var
        AuditFileExportHeader: Record "Audit File Export Header";
        BankAccountNo: Code[20];
        CustomerNo: Code[20];
    begin
        // [FEATURE] [RegF][DK] SAF-T Financial format version 2.1
        // [SCENARIO 650146] Document totals of a payment are taken from the payment itself and not from the next payment
        BankAccountNo := InitializeSAFTExport();

        // [GIVEN] Customer payment "AAPAY1" with VAT, which is exported before customer payment without VAT
        CustomerNo := CreateDanishCustomer();
        PostCustomerPaymentWithVAT(CustomerNo, PaymentWithVATDocNoTxt);
        PostCustomerPayment(CustomerNo, BankAccountNo);

        // [WHEN] Export the audit file
        ExportAndVerifySAFTFiles(AuditFileExportHeader, Enum::"SAF-T Modification"::"DK 2.1", WorkDate(), WorkDate(), false, false, 3);

        // [THEN] Document totals of payment "AAPAY1" have the tax information of its VAT entries
        VerifyAuditFileNodeValue(
            AuditFileExportHeader, 3,
            '/n:AuditFile/n:SourceDocuments/n:Payments/n:Payment[n:PaymentRefNo="' + PaymentWithVATDocNoTxt + '"]/n:DocumentTotals/n:TaxInformationTotals/n:TaxType', 'VAT');

        // [THEN] Document totals of the payment without VAT have no tax information
        VerifyAuditFileNodeAbsent(
            AuditFileExportHeader, 3,
            '/n:AuditFile/n:SourceDocuments/n:Payments/n:Payment[n:PaymentRefNo!="' + PaymentWithVATDocNoTxt + '"]/n:DocumentTotals/n:TaxInformationTotals');
    end;

    local procedure InitializeSAFTExport() BankAccountNo: Code[20]
    begin
        // Only data created by the test is exported
        DeleteDataNotCreatedByTest();
        SetupSAFTVersion21Export();
        BankAccountNo := CreateBankAccount();
    end;

    local procedure ExportAndVerifySAFTVersion21Files(StartingDate: Date; EndingDate: Date; SplitByMonth: Boolean; SplitByDate: Boolean; ExpectedNoOfFiles: Integer)
    var
        AuditFileExportHeader: Record "Audit File Export Header";
    begin
        ExportAndVerifySAFTFiles(
            AuditFileExportHeader, Enum::"SAF-T Modification"::"DK 2.1", StartingDate, EndingDate, SplitByMonth, SplitByDate, ExpectedNoOfFiles);
    end;

    local procedure ExportAndVerifySAFTFiles(var AuditFileExportHeader: Record "Audit File Export Header"; SAFTVersion: Enum "SAF-T Modification"; StartingDate: Date; EndingDate: Date; SplitByMonth: Boolean; SplitByDate: Boolean; ExpectedNoOfFiles: Integer)
    var
        UnitOfMeasure: Record "Unit of Measure";
        AuditFileExportMgt: Codeunit "Audit File Export Mgt.";
    begin
        UnitOfMeasure.SetRange(Description, '');
        UnitOfMeasure.ModifyAll(Description, 'Unit');

        CreateSAFTExportDoc(
            AuditFileExportHeader, CreateGLAccountMapping(StartingDate), SAFTVersion, StartingDate, EndingDate, SplitByMonth, SplitByDate);
        VerifyDataCheckPassed(AuditFileExportHeader);

        AuditFileExportMgt.StartExport(AuditFileExportHeader);

        VerifyAuditFilesAreValidAgainstSchema(AuditFileExportHeader, ExpectedNoOfFiles, GetSchemaResource(SAFTVersion));
        // The key and key reference constraints of the schema are not applied by the schema validation because their XPaths have no namespace prefix
        if SAFTVersion = SAFTVersion::"DK 2.1" then
            VerifyAuditFilesMeetSchemaKeyConstraints(AuditFileExportHeader, GetSchemaResource(SAFTVersion));
    end;

    local procedure GetSchemaResource(SAFTVersion: Enum "SAF-T Modification"): Text
    begin
        if SAFTVersion = SAFTVersion::DK then
            exit(SchemaVersion10ResourceTxt);
        exit(SchemaVersion21ResourceTxt);
    end;

    local procedure GetTwoMonthPeriod(var StartingDate: Date; var EndingDate: Date)
    begin
        // Both months are in the year of the work date
        StartingDate := CalcDate('<-CM>', WorkDate());
        if Date2DMY(WorkDate(), 2) = 12 then
            StartingDate := CalcDate('<-1M>', StartingDate);
        EndingDate := CalcDate('<1M+CM>', StartingDate);
    end;

    local procedure GetTwoDayPeriod(var StartingDate: Date; var EndingDate: Date)
    begin
        // Both dates are in the year of the work date
        StartingDate := WorkDate();
        if StartingDate = CalcDate('<CY>', StartingDate) then
            StartingDate -= 1;
        EndingDate := StartingDate + 1;
    end;

    local procedure DeleteDataNotCreatedByTest()
    var
        GLEntry: Record "G/L Entry";
        VATEntry: Record "VAT Entry";
        GLEntryVATEntryLink: Record "G/L Entry - VAT Entry Link";
        CustLedgerEntry: Record "Cust. Ledger Entry";
        DetailedCustLedgEntry: Record "Detailed Cust. Ledg. Entry";
        VendorLedgerEntry: Record "Vendor Ledger Entry";
        DetailedVendorLedgEntry: Record "Detailed Vendor Ledg. Entry";
        BankAccountLedgerEntry: Record "Bank Account Ledger Entry";
        ItemLedgerEntry: Record "Item Ledger Entry";
        ValueEntry: Record "Value Entry";
        FALedgerEntry: Record "FA Ledger Entry";
        SalesInvoiceHeader: Record "Sales Invoice Header";
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        PurchInvHeader: Record "Purch. Inv. Header";
        PurchCrMemoHdr: Record "Purch. Cr. Memo Hdr.";
        FixedAsset: Record "Fixed Asset";
        BankAccount: Record "Bank Account";
        Item: Record Item;
        Resource: Record Resource;
    begin
        GLEntry.DeleteAll();
        VATEntry.DeleteAll();
        GLEntryVATEntryLink.DeleteAll();
        CustLedgerEntry.DeleteAll();
        DetailedCustLedgEntry.DeleteAll();
        VendorLedgerEntry.DeleteAll();
        DetailedVendorLedgEntry.DeleteAll();
        BankAccountLedgerEntry.DeleteAll();
        ItemLedgerEntry.DeleteAll();
        ValueEntry.DeleteAll();
        FALedgerEntry.DeleteAll();
        SalesInvoiceHeader.DeleteAll();
        SalesCrMemoHeader.DeleteAll();
        PurchInvHeader.DeleteAll();
        PurchCrMemoHdr.DeleteAll();
        FixedAsset.DeleteAll();
        BankAccount.DeleteAll();
        Item.DeleteAll();
        Resource.DeleteAll();
    end;

    local procedure SetupSAFTVersion21Export()
    var
        AuditFileExportSetup: Record "Audit File Export Setup";
        AuditFileExportFormatSetup: Record "Audit File Export Format Setup";
        CompanyInformation: Record "Company Information";
        PaymentMethod: Record "Payment Method";
        GeneralLedgerSetup: Record "General Ledger Setup";
        UserSetup: Record "User Setup";
        CreateStandardDataSAFTDK: Codeunit "Create Standard Data SAF-T DK";
        LibraryERM: Codeunit "Library - ERM";
    begin
        LibraryERM.CreatePaymentMethod(PaymentMethod);
        AuditFileExportSetup.InitSetup(Enum::"Audit File Export Format"::SAFT);
        AuditFileExportSetup.Get();
        AuditFileExportSetup."SAF-T Modification" := Enum::"SAF-T Modification"::"DK 2.1";
        AuditFileExportSetup."Standard Account Type" := Enum::"Standard Account Type"::"Standard Account 2025";
        AuditFileExportSetup."Default Payment Method Code" := PaymentMethod.Code;
        AuditFileExportSetup."Default Post Code" := '1000';
        AuditFileExportSetup.Modify();
        AuditFileExportFormatSetup.InitSetup(Enum::"Audit File Export Format"::SAFT, 'SAF-T.zip', false);

        CreateStandardDataSAFTDK.InitAuditExportDataTypeSetup();
        CreateStandardDataSAFTDK.LoadStandardAccounts(Enum::"Standard Account Type"::"Standard Account 2025");
        CreateStandardDataSAFTDK.LoadStandardTaxCodes();

        CompanyInformation.Get();
        CompanyInformation.Name := 'CRONUS Danmark A/S';
        CompanyInformation.Address := 'Testvej 1';
        CompanyInformation.City := 'Koebenhavn';
        CompanyInformation."Post Code" := '1000';
        CompanyInformation."Country/Region Code" := CreateCountryRegion('DK');
        CompanyInformation."Registration No." := '12345678';
        CompanyInformation."VAT Registration No." := 'DK12345678';
        CompanyInformation."Bank Name" := 'Danske Bank';
        CompanyInformation.IBAN := 'DK5000400440116243';
        CompanyInformation."Contact No. SAF-T" := CreateContactEmployee();
        CompanyInformation.Modify();

        GeneralLedgerSetup.Get();
        GeneralLedgerSetup."Allow Posting From" := 0D;
        GeneralLedgerSetup."Allow Posting To" := 0D;
        GeneralLedgerSetup.Modify();
        UserSetup.ModifyAll("Allow Posting From", 0D);
        UserSetup.ModifyAll("Allow Posting To", 0D);

        SetupVATPostingSetupsForSAFT();
        SetupSourceCodesForSAFT();
    end;

    local procedure CreateContactEmployee(): Code[20]
    var
        Employee: Record Employee;
        LibraryHumanResource: Codeunit "Library - Human Resource";
    begin
        // The contact person and telephone of the company are mandatory in SAF-T 1.0
        LibraryHumanResource.SetupEmployeeNumberSeries();
        Employee.Get(LibraryHumanResource.CreateEmployeeNo());
        Employee."First Name" := 'Anne';
        Employee."Last Name" := 'Hansen';
        Employee."Phone No." := '+4512345678';
        Employee.Modify();
        exit(Employee."No.");
    end;

    local procedure SetupVATPostingSetupsForSAFT()
    var
        VATPostingSetup: Record "VAT Posting Setup";
        TaxCodeNo: Integer;
    begin
        if not VATPostingSetup.FindSet() then
            exit;
        repeat
            TaxCodeNo += 1;
            VATPostingSetup."Sales Tax Code SAF-T" := CopyStr('S' + Format(TaxCodeNo), 1, MaxStrLen(VATPostingSetup."Sales Tax Code SAF-T"));
            VATPostingSetup."Purchase Tax Code SAF-T" := CopyStr('P' + Format(TaxCodeNo), 1, MaxStrLen(VATPostingSetup."Purchase Tax Code SAF-T"));
            VATPostingSetup."Starting Date" := DMY2Date(1, 1, 2020);
            if VATPostingSetup.Description = '' then
                VATPostingSetup.Description := VATPostingSetup."Sales Tax Code SAF-T";
            VATPostingSetup.Modify();
        until VATPostingSetup.Next() = 0;
    end;

    local procedure SetupSourceCodesForSAFT()
    var
        SourceCodeSAFT: Record "Source Code SAF-T";
        SourceCode: Record "Source Code";
        SAFTSourceCodes: List of [Text];
        SAFTSourceCode: Text;
    begin
        SourceCodeSAFT.SetFilter(Code, '<>GL&<>AR&<>AP&<>A');
        SourceCodeSAFT.DeleteAll();
        SAFTSourceCodes.AddRange('GL', 'AR', 'AP', 'A');
        foreach SAFTSourceCode in SAFTSourceCodes do
            if not SourceCodeSAFT.Get(SAFTSourceCode) then begin
                SourceCodeSAFT.Init();
                SourceCodeSAFT.Code := CopyStr(SAFTSourceCode, 1, MaxStrLen(SourceCodeSAFT.Code));
                SourceCodeSAFT.Description := SourceCodeSAFT.Code;
                SourceCodeSAFT.Insert();
            end;
        SourceCodeSAFT.Reset();
        SourceCodeSAFT.ModifyAll("Includes No Source Code", false);
        SourceCodeSAFT.Get('A');
        SourceCodeSAFT."Includes No Source Code" := true;
        SourceCodeSAFT.Modify();

        SourceCode.SetFilter("Source Code SAF-T", '<>GL&<>AR&<>AP&<>A');
        SourceCode.ModifyAll("Source Code SAF-T", 'A');
    end;

    local procedure CreateBankAccount(): Code[20]
    var
        BankAccount: Record "Bank Account";
        GLAccount: Record "G/L Account";
        LibraryERM: Codeunit "Library - ERM";
    begin
        LibraryERM.CreateGLAccount(GLAccount);
        BankAccount.Get(LibraryERM.CreateBankAccountNoWithNewPostingGroup(GLAccount));
        BankAccount.Name := 'Danske Bank';
        BankAccount.IBAN := 'DK5000400440116243';
        BankAccount.Modify();
        exit(BankAccount."No.");
    end;

    local procedure CreateDimensionForSAFT(var DimensionValue: Record "Dimension Value")
    var
        Dimension: Record Dimension;
        SecondDimensionValue: Record "Dimension Value";
    begin
        // Only the dimensions created by the test are exported.
        // The analysis type table has several values of the same dimension and the same value code in two dimensions.
        Dimension.ModifyAll("SAF-T Export", false);
        CreateDimensionWithAnalysisType(Dimension, 'Department', 'DEPT');
        CreateDimensionValueWithName(DimensionValue, Dimension.Code, 'SALES', 'Sales');
        CreateDimensionValueWithName(SecondDimensionValue, Dimension.Code, 'ADM', 'Administration');
        CreateDimensionWithAnalysisType(Dimension, 'Project', 'PROJ');
        CreateDimensionValueWithName(SecondDimensionValue, Dimension.Code, DimensionValue.Code, 'Sales project');
    end;

    local procedure CreateDimensionWithAnalysisType(var Dimension: Record Dimension; DimensionName: Text[30]; AnalysisType: Code[9])
    var
        LibraryDimension: Codeunit "Library - Dimension";
    begin
        LibraryDimension.CreateDimension(Dimension);
        Dimension.Name := DimensionName;
        Dimension."SAF-T Export" := true;
        Dimension."Analysis Type SAF-T" := AnalysisType;
        Dimension.Modify();
    end;

    local procedure CreateDimensionValueWithName(var DimensionValue: Record "Dimension Value"; DimensionCode: Code[20]; DimensionValueCode: Code[20]; DimensionValueName: Text[50])
    var
        LibraryDimension: Codeunit "Library - Dimension";
    begin
        LibraryDimension.CreateDimensionValueWithCode(DimensionValue, DimensionValueCode, DimensionCode);
        DimensionValue.Name := DimensionValueName;
        DimensionValue.Modify();
    end;

    local procedure CreateDanishCustomer(): Code[20]
    var
        Customer: Record Customer;
        LibrarySales: Codeunit "Library - Sales";
    begin
        LibrarySales.CreateCustomer(Customer);
        Customer.Name := 'Dansk Kunde A/S';
        Customer.Address := 'Kundevej 2';
        Customer.City := 'Aarhus';
        Customer."Post Code" := '8000';
        Customer."Country/Region Code" := CreateCountryRegion('DK');
        Customer."Registration Number" := '87654321';
        Customer."VAT Registration No." := 'DK87654321';
        Customer."Partner Type" := Enum::"Partner Type"::Company;
        Customer.Modify();
        exit(Customer."No.");
    end;

    local procedure CreateDanishVendor(): Code[20]
    var
        Vendor: Record Vendor;
        LibraryPurchase: Codeunit "Library - Purchase";
    begin
        LibraryPurchase.CreateVendor(Vendor);
        Vendor.Name := 'Dansk Leverandoer A/S';
        Vendor.Address := 'Leverandoervej 3';
        Vendor.City := 'Odense';
        Vendor."Post Code" := '5000';
        Vendor."Country/Region Code" := CreateCountryRegion('DK');
        Vendor."Registration Number" := '11223344';
        Vendor."VAT Registration No." := 'DK11223344';
        Vendor."Partner Type" := Enum::"Partner Type"::Company;
        Vendor.Modify();
        exit(Vendor."No.");
    end;

    local procedure CreateCurrency(): Code[10]
    var
        Currency: Record Currency;
        LibraryERM: Codeunit "Library - ERM";
    begin
        Currency.Get(LibraryERM.CreateCurrencyWithExchangeRate(WorkDate(), 0.15, 0.15));
        Currency."ISO Code" := 'EUR';
        Currency.Modify();
        exit(Currency.Code);
    end;

    local procedure CreateItemWithDescription(): Code[20]
    var
        Item: Record Item;
        LibraryInventory: Codeunit "Library - Inventory";
    begin
        LibraryInventory.CreateItem(Item);
        Item.Description := 'Test item';
        Item.Modify();
        exit(Item."No.");
    end;

    local procedure CreateItemWithVATProdPostingGroup(VATProdPostingGroup: Code[20]): Code[20]
    var
        Item: Record Item;
    begin
        Item.Get(CreateItemWithDescription());
        Item.Validate("VAT Prod. Posting Group", VATProdPostingGroup);
        Item.Modify(true);
        exit(Item."No.");
    end;

    local procedure CreateLotTrackedItem(): Code[20]
    var
        Item: Record Item;
        LibraryItemTracking: Codeunit "Library - Item Tracking";
    begin
        LibraryItemTracking.CreateLotItem(Item);
        Item.Description := 'Lot tracked item';
        Item.Modify();
        exit(Item."No.");
    end;

    local procedure CreateCustomerWithVATBusPostingGroup(VATBusPostingGroup: Code[20]): Code[20]
    var
        Customer: Record Customer;
    begin
        Customer.Get(CreateDanishCustomer());
        Customer.Validate("VAT Bus. Posting Group", VATBusPostingGroup);
        Customer.Modify(true);
        exit(Customer."No.");
    end;

    local procedure CreateVendorWithVATBusPostingGroup(VATBusPostingGroup: Code[20]): Code[20]
    var
        Vendor: Record Vendor;
    begin
        Vendor.Get(CreateDanishVendor());
        Vendor.Validate("VAT Bus. Posting Group", VATBusPostingGroup);
        Vendor.Modify(true);
        exit(Vendor."No.");
    end;

    local procedure CreateForeignCustomer(CurrencyCode: Code[10]): Code[20]
    var
        Customer: Record Customer;
    begin
        Customer.Get(CreateDanishCustomer());
        Customer.Name := 'Deutscher Kunde GmbH';
        Customer.Address := 'Hauptstrasse 5';
        Customer.City := 'Hamburg';
        Customer."Post Code" := '20095';
        Customer."Country/Region Code" := CreateCountryRegion('DE');
        Customer."Registration Number" := '';
        Customer."VAT Registration No." := 'DE123456789';
        Customer."Currency Code" := CurrencyCode;
        Customer.Modify();
        exit(Customer."No.");
    end;

    local procedure CreateForeignVendor(CurrencyCode: Code[10]): Code[20]
    var
        Vendor: Record Vendor;
    begin
        Vendor.Get(CreateDanishVendor());
        Vendor.Name := 'Deutscher Lieferant GmbH';
        Vendor.Address := 'Industriestrasse 7';
        Vendor.City := 'Berlin';
        Vendor."Post Code" := '10115';
        Vendor."Country/Region Code" := CreateCountryRegion('DE');
        Vendor."Registration Number" := '';
        Vendor."VAT Registration No." := 'DE987654321';
        Vendor."Currency Code" := CurrencyCode;
        Vendor.Modify();
        exit(Vendor."No.");
    end;

    local procedure CreateLocationWithAddress(var Location: Record Location)
    var
        LibraryWarehouse: Codeunit "Library - Warehouse";
    begin
        LibraryWarehouse.CreateLocationWithInventoryPostingSetup(Location);
        Location.Name := 'Lager Odense';
        Location.Address := 'Lagervej 4';
        Location.City := 'Odense';
        Location."Post Code" := '5000';
        Location."Country/Region Code" := CreateCountryRegion('DK');
        Location.Modify();
    end;

    local procedure PostSalesInvoice(CustomerNo: Code[20]; CurrencyCode: Code[10])
    begin
        PostSalesDocument(Enum::"Sales Document Type"::Invoice, CustomerNo, CurrencyCode, CreateItemWithDescription(), WorkDate(), '');
    end;

    local procedure PostSalesDocument(DocumentType: Enum "Sales Document Type"; CustomerNo: Code[20]; CurrencyCode: Code[10]; ItemNo: Code[20]; PostingDate: Date; AppliesToInvoiceNo: Code[20]): Code[20]
    var
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        LibrarySales: Codeunit "Library - Sales";
        Quantity: Decimal;
    begin
        LibrarySales.CreateSalesHeader(SalesHeader, DocumentType, CustomerNo);
        SalesHeader.Validate("Posting Date", PostingDate);
        SalesHeader.Validate("Document Date", PostingDate);
        if CurrencyCode <> '' then
            SalesHeader.Validate("Currency Code", CurrencyCode);
        if AppliesToInvoiceNo <> '' then begin
            SalesHeader.Validate("Applies-to Doc. Type", SalesHeader."Applies-to Doc. Type"::Invoice);
            SalesHeader.Validate("Applies-to Doc. No.", AppliesToInvoiceNo);
        end;
        SalesHeader.Modify(true);
        Quantity := 4;
        if DocumentType = DocumentType::"Credit Memo" then
            Quantity := 1;
        LibrarySales.CreateSalesLine(SalesLine, SalesHeader, Enum::"Sales Line Type"::Item, ItemNo, Quantity);
        SalesLine.Validate("Unit Price", 150);
        SalesLine.Modify(true);
        exit(LibrarySales.PostSalesDocument(SalesHeader, true, true));
    end;

    local procedure PostPurchaseInvoice(VendorNo: Code[20])
    begin
        PostPurchaseDocument(Enum::"Purchase Document Type"::Invoice, VendorNo, CreateItemWithDescription(), WorkDate(), '');
    end;

    local procedure PostPurchaseDocument(DocumentType: Enum "Purchase Document Type"; VendorNo: Code[20]; ItemNo: Code[20]; PostingDate: Date; AppliesToInvoiceNo: Code[20]): Code[20]
    var
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        LibraryPurchase: Codeunit "Library - Purchase";
        Quantity: Decimal;
    begin
        LibraryPurchase.CreatePurchHeader(PurchaseHeader, DocumentType, VendorNo);
        PurchaseHeader.Validate("Posting Date", PostingDate);
        PurchaseHeader.Validate("Document Date", PostingDate);
        if AppliesToInvoiceNo <> '' then begin
            PurchaseHeader.Validate("Applies-to Doc. Type", PurchaseHeader."Applies-to Doc. Type"::Invoice);
            PurchaseHeader.Validate("Applies-to Doc. No.", AppliesToInvoiceNo);
        end;
        PurchaseHeader.Modify(true);
        Quantity := 4;
        if DocumentType = DocumentType::"Credit Memo" then
            Quantity := 1;
        LibraryPurchase.CreatePurchaseLine(PurchaseLine, PurchaseHeader, Enum::"Purchase Line Type"::Item, ItemNo, Quantity);
        PurchaseLine.Validate("Direct Unit Cost", 80);
        PurchaseLine.Modify(true);
        exit(LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, true));
    end;

    local procedure PostPurchaseDocumentWithDirectUnitCost(DocumentType: Enum "Purchase Document Type"; VendorNo: Code[20]; ItemNo: Code[20]; DirectUnitCost: Decimal): Code[20]
    var
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        LibraryPurchase: Codeunit "Library - Purchase";
    begin
        LibraryPurchase.CreatePurchHeader(PurchaseHeader, DocumentType, VendorNo);
        LibraryPurchase.CreatePurchaseLine(PurchaseLine, PurchaseHeader, Enum::"Purchase Line Type"::Item, ItemNo, 1);
        PurchaseLine.Validate("Direct Unit Cost", DirectUnitCost);
        PurchaseLine.Modify(true);
        exit(LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, true));
    end;

    local procedure PostSalesDocumentWithGLAccountLine(DocumentType: Enum "Sales Document Type"; CustomerNo: Code[20]; ItemNo: Code[20]): Code[20]
    var
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        GLAccountSalesLine: Record "Sales Line";
        LibrarySales: Codeunit "Library - Sales";
    begin
        LibrarySales.CreateSalesHeader(SalesHeader, DocumentType, CustomerNo);
        LibrarySales.CreateSalesLine(SalesLine, SalesHeader, Enum::"Sales Line Type"::Item, ItemNo, 1);
        SalesLine.Validate("Unit Price", 100);
        SalesLine.Modify(true);
        LibrarySales.CreateSalesLine(
            GLAccountSalesLine, SalesHeader, Enum::"Sales Line Type"::"G/L Account",
            CreateGLAccountWithPostingGroups(SalesLine."Gen. Prod. Posting Group", SalesLine."VAT Prod. Posting Group"), 1);
        GLAccountSalesLine.Validate("Unit Price", 50);
        GLAccountSalesLine.Modify(true);
        exit(LibrarySales.PostSalesDocument(SalesHeader, true, true));
    end;

    local procedure PostPurchaseDocumentWithGLAccountLine(DocumentType: Enum "Purchase Document Type"; VendorNo: Code[20]; ItemNo: Code[20]): Code[20]
    var
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        GLAccountPurchaseLine: Record "Purchase Line";
        LibraryPurchase: Codeunit "Library - Purchase";
    begin
        LibraryPurchase.CreatePurchHeader(PurchaseHeader, DocumentType, VendorNo);
        LibraryPurchase.CreatePurchaseLine(PurchaseLine, PurchaseHeader, Enum::"Purchase Line Type"::Item, ItemNo, 1);
        PurchaseLine.Validate("Direct Unit Cost", 100);
        PurchaseLine.Modify(true);
        LibraryPurchase.CreatePurchaseLine(
            GLAccountPurchaseLine, PurchaseHeader, Enum::"Purchase Line Type"::"G/L Account",
            CreateGLAccountWithPostingGroups(PurchaseLine."Gen. Prod. Posting Group", PurchaseLine."VAT Prod. Posting Group"), 1);
        GLAccountPurchaseLine.Validate("Direct Unit Cost", 50);
        GLAccountPurchaseLine.Modify(true);
        exit(LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, true));
    end;

    local procedure CreateGLAccountWithPostingGroups(GenProdPostingGroup: Code[20]; VATProdPostingGroup: Code[20]): Code[20]
    var
        GLAccount: Record "G/L Account";
        LibraryERM: Codeunit "Library - ERM";
    begin
        // The G/L account line gets the posting groups of the G/L account, so it uses the posting setups of the item line
        GLAccount.Get(LibraryERM.CreateGLAccountNo());
        GLAccount."Gen. Prod. Posting Group" := GenProdPostingGroup;
        GLAccount."VAT Prod. Posting Group" := VATProdPostingGroup;
        GLAccount.Modify();
        exit(GLAccount."No.");
    end;

    local procedure VerifyInvoiceLineProductCodes(AuditFileExportHeader: Record "Audit File Export Header"; SectionName: Text; DocumentNo: Code[20]; ItemNo: Code[20])
    var
        InvoiceXPath: Text;
    begin
        // The item line is the first line and the G/L account line the second line of the document
        InvoiceXPath := '/n:AuditFile/n:SourceDocuments/n:' + SectionName + '/n:Invoice[n:InvoiceNo="' + DocumentNo + '"]';
        VerifyAuditFileNodeValue(AuditFileExportHeader, 3, InvoiceXPath + '/n:Line[1]/n:ProductCode', ItemNo);
        GetAuditFileNodeValue(AuditFileExportHeader, 3, InvoiceXPath + '/n:Line[2]/n:LineNumber');
        VerifyAuditFileNodeAbsent(AuditFileExportHeader, 3, InvoiceXPath + '/n:Line[2]/n:ProductCode');
    end;

    local procedure PostPurchaseDocumentWithNegativeLine(DocumentType: Enum "Purchase Document Type"; VendorNo: Code[20]; ItemNo: Code[20]; DimensionValue: Record "Dimension Value"): Code[20]
    var
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        NegativePurchaseLine: Record "Purchase Line";
        LibraryPurchase: Codeunit "Library - Purchase";
        LibraryDimension: Codeunit "Library - Dimension";
    begin
        // The negative line has another dimension, so its reverse charge VAT is posted separately with the opposite sign
        LibraryPurchase.CreatePurchHeader(PurchaseHeader, DocumentType, VendorNo);
        LibraryPurchase.CreatePurchaseLine(PurchaseLine, PurchaseHeader, Enum::"Purchase Line Type"::Item, ItemNo, 1);
        PurchaseLine.Validate("Direct Unit Cost", 100);
        PurchaseLine.Modify(true);
        LibraryPurchase.CreatePurchaseLine(NegativePurchaseLine, PurchaseHeader, Enum::"Purchase Line Type"::Item, ItemNo, -1);
        NegativePurchaseLine.Validate("Direct Unit Cost", 20);
        NegativePurchaseLine.Validate(
            "Dimension Set ID", LibraryDimension.CreateDimSet(NegativePurchaseLine."Dimension Set ID", DimensionValue."Dimension Code", DimensionValue.Code));
        NegativePurchaseLine.Modify(true);
        exit(LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, true));
    end;

    local procedure GetPurchaseTaxTotalsXPath(DocumentNo: Code[20]; TaxCode: Code[9]): Text
    begin
        exit(
            '/n:AuditFile/n:SourceDocuments/n:PurchaseInvoices/n:Invoice[n:InvoiceNo="' + DocumentNo + '"]/n:DocumentTotals/n:TaxInformationTotals[n:TaxCode="' + TaxCode + '"]');
    end;

    local procedure PostPurchaseInvoiceWithLot(VendorNo: Code[20]; ItemNo: Code[20]; LocationCode: Code[10]; LotNo: Code[50]; Quantity: Decimal)
    var
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        ReservationEntry: Record "Reservation Entry";
        LibraryPurchase: Codeunit "Library - Purchase";
        LibraryItemTracking: Codeunit "Library - Item Tracking";
    begin
        LibraryPurchase.CreatePurchHeader(PurchaseHeader, Enum::"Purchase Document Type"::Invoice, VendorNo);
        PurchaseHeader.Validate("Location Code", LocationCode);
        PurchaseHeader.Modify(true);
        LibraryPurchase.CreatePurchaseLine(PurchaseLine, PurchaseHeader, Enum::"Purchase Line Type"::Item, ItemNo, Quantity);
        PurchaseLine.Validate("Direct Unit Cost", 80);
        PurchaseLine.Modify(true);
        LibraryItemTracking.CreatePurchOrderItemTracking(ReservationEntry, PurchaseLine, '', LotNo, Quantity);
        LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, true);
    end;

    local procedure CreateVATPostingSetupsWithSameBusinessGroup(var FirstVATPostingSetup: Record "VAT Posting Setup"; var SecondVATPostingSetup: Record "VAT Posting Setup")
    var
        VATProductPostingGroup: Record "VAT Product Posting Group";
        LibraryERM: Codeunit "Library - ERM";
    begin
        LibraryERM.CreateVATPostingSetupWithAccounts(FirstVATPostingSetup, FirstVATPostingSetup."VAT Calculation Type"::"Normal VAT", 25);
        LibraryERM.CreateVATProductPostingGroup(VATProductPostingGroup);
        SecondVATPostingSetup := FirstVATPostingSetup;
        SecondVATPostingSetup."VAT Prod. Posting Group" := VATProductPostingGroup.Code;
        SecondVATPostingSetup.Insert();

        // The SAF-T tax codes are assigned to all VAT posting setups
        SetupVATPostingSetupsForSAFT();
        FirstVATPostingSetup.Find();
        SecondVATPostingSetup.Find();
    end;

    local procedure PostSalesInvoiceWithTwoLines(CustomerNo: Code[20]; FirstItemNo: Code[20]; SecondItemNo: Code[20]): Code[20]
    var
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        LibrarySales: Codeunit "Library - Sales";
    begin
        LibrarySales.CreateSalesHeader(SalesHeader, Enum::"Sales Document Type"::Invoice, CustomerNo);
        LibrarySales.CreateSalesLine(SalesLine, SalesHeader, Enum::"Sales Line Type"::Item, FirstItemNo, 1);
        SalesLine.Validate("Unit Price", 100);
        SalesLine.Modify(true);
        LibrarySales.CreateSalesLine(SalesLine, SalesHeader, Enum::"Sales Line Type"::Item, SecondItemNo, 1);
        SalesLine.Validate("Unit Price", 200);
        SalesLine.Modify(true);
        exit(LibrarySales.PostSalesDocument(SalesHeader, true, true));
    end;

    local procedure VerifyTaxTotalsOfInvoiceWithoutVATEntries(AuditFileExportHeader: Record "Audit File Export Header"; TaxTotalsXPath: Text; InvoiceNo: Code[20]; VATPostingSetup: Record "VAT Posting Setup")
    var
        SalesInvoiceLine: Record "Sales Invoice Line";
        Assert: Codeunit Assert;
        TaxCodeXPath: Text;
    begin
        SalesInvoiceLine.SetRange("Document No.", InvoiceNo);
#pragma warning disable AA0210
        SalesInvoiceLine.SetRange("VAT Prod. Posting Group", VATPostingSetup."VAT Prod. Posting Group");
#pragma warning restore AA0210
        SalesInvoiceLine.FindFirst();
        Assert.AreNotEqual(0, SalesInvoiceLine."Amount Including VAT" - SalesInvoiceLine.Amount, 'The invoice line must have VAT.');

        TaxCodeXPath := TaxTotalsXPath + '[n:TaxCode="' + VATPostingSetup."Sales Tax Code SAF-T" + '"]';
        VerifyAuditFileNodeDecimalValue(AuditFileExportHeader, 3, TaxCodeXPath + '/n:TaxPercentage', SalesInvoiceLine."VAT %");
        VerifyAuditFileNodeDecimalValue(AuditFileExportHeader, 3, TaxCodeXPath + '/n:TaxBase', SalesInvoiceLine."VAT Base Amount");
        VerifyAuditFileNodeDecimalValue(
            AuditFileExportHeader, 3, TaxCodeXPath + '/n:TaxAmount/n:Amount', Round(SalesInvoiceLine."Amount Including VAT" - SalesInvoiceLine.Amount, 0.01));
    end;

    local procedure VerifyAuditFileNodeDecimalValue(AuditFileExportHeader: Record "Audit File Export Header"; FileNo: Integer; XPath: Text; ExpectedValue: Decimal)
    var
        Assert: Codeunit Assert;
        ActualValue: Decimal;
    begin
        // Amounts are exported in XML format, which does not keep trailing zeros, so the values are compared as decimals
        Evaluate(ActualValue, GetAuditFileNodeValue(AuditFileExportHeader, FileNo, XPath), 9);
        Assert.AreEqual(ExpectedValue, ActualValue, StrSubstNo(NodeValueIncorrectErr, XPath));
    end;

    local procedure GetAuditFileNodeValue(AuditFileExportHeader: Record "Audit File Export Header"; FileNo: Integer; XPath: Text): Text
    var
        AuditFile: Record "Audit File";
        Assert: Codeunit Assert;
        AuditFileDocument: XmlDocument;
        AuditFileNamespaceManager: XmlNamespaceManager;
        FoundNode: XmlNode;
        XmlInStream: InStream;
    begin
        AuditFile.SetRange("Export ID", AuditFileExportHeader.ID);
        AuditFile.SetRange("File No.", FileNo);
        AuditFile.FindFirst();
        AuditFile.CalcFields("File Content");
        AuditFile."File Content".CreateInStream(XmlInStream, TextEncoding::UTF8);
        XmlDocument.ReadFrom(XmlInStream, AuditFileDocument);
        AuditFileNamespaceManager.NameTable(AuditFileDocument.NameTable());
        AuditFileNamespaceManager.AddNamespace('n', NamespaceUriTxt);
        Assert.IsTrue(AuditFileDocument.SelectSingleNode(XPath, AuditFileNamespaceManager, FoundNode), StrSubstNo(NodeMustBeAddedErr, XPath));
        exit(FoundNode.AsXmlElement().InnerText());
    end;

    local procedure DeleteVATEntriesOfDocument(DocumentNo: Code[20])
    var
        VATEntry: Record "VAT Entry";
        GLEntryVATEntryLink: Record "G/L Entry - VAT Entry Link";
    begin
        // Same as after VAT date compression, the posted document has no VAT entries
        VATEntry.SetRange("Document No.", DocumentNo);
        if VATEntry.FindSet() then
            repeat
                GLEntryVATEntryLink.SetRange("VAT Entry No.", VATEntry."Entry No.");
                GLEntryVATEntryLink.DeleteAll();
            until VATEntry.Next() = 0;
        VATEntry.DeleteAll();
    end;

    local procedure PostSalesInvoiceWithLot(CustomerNo: Code[20]; ItemNo: Code[20]; LocationCode: Code[10]; LotNo: Code[50]; Quantity: Decimal)
    var
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        ReservationEntry: Record "Reservation Entry";
        LibrarySales: Codeunit "Library - Sales";
        LibraryItemTracking: Codeunit "Library - Item Tracking";
    begin
        LibrarySales.CreateSalesHeader(SalesHeader, Enum::"Sales Document Type"::Invoice, CustomerNo);
        SalesHeader.Validate("Location Code", LocationCode);
        SalesHeader.Modify(true);
        LibrarySales.CreateSalesLine(SalesLine, SalesHeader, Enum::"Sales Line Type"::Item, ItemNo, Quantity);
        SalesLine.Validate("Unit Price", 150);
        SalesLine.Modify(true);
        LibraryItemTracking.CreateSalesOrderItemTracking(ReservationEntry, SalesLine, '', LotNo, Quantity);
        LibrarySales.PostSalesDocument(SalesHeader, true, true);
    end;

    local procedure PostSalesInvoiceWithShipToAddress(CustomerNo: Code[20]; LocationCode: Code[10])
    var
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        ShipToAddress: Record "Ship-to Address";
        LibrarySales: Codeunit "Library - Sales";
    begin
        LibrarySales.CreateShipToAddress(ShipToAddress, CustomerNo);
        ShipToAddress.Name := 'Lager Aarhus';
        ShipToAddress.Address := 'Havnevej 10';
        ShipToAddress.City := 'Aarhus';
        ShipToAddress."Post Code" := '8000';
        ShipToAddress."Country/Region Code" := CreateCountryRegion('DK');
        ShipToAddress.Modify();

        LibrarySales.CreateSalesHeader(SalesHeader, Enum::"Sales Document Type"::Invoice, CustomerNo);
        SalesHeader.Validate("Ship-to Code", ShipToAddress.Code);
        SalesHeader.Validate("Location Code", LocationCode);
        SalesHeader.Modify(true);
        LibrarySales.CreateSalesLine(SalesLine, SalesHeader, Enum::"Sales Line Type"::Item, CreateItemWithDescription(), 2);
        SalesLine.Validate("Unit Price", 150);
        SalesLine.Modify(true);
        LibrarySales.PostSalesDocument(SalesHeader, true, true);
    end;

    local procedure PostPurchaseInvoiceAtLocation(VendorNo: Code[20]; LocationCode: Code[10])
    var
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        LibraryPurchase: Codeunit "Library - Purchase";
    begin
        LibraryPurchase.CreatePurchHeader(PurchaseHeader, Enum::"Purchase Document Type"::Invoice, VendorNo);
        PurchaseHeader.Validate("Location Code", LocationCode);
        PurchaseHeader.Modify(true);
        LibraryPurchase.CreatePurchaseLine(PurchaseLine, PurchaseHeader, Enum::"Purchase Line Type"::Item, CreateItemWithDescription(), 3);
        PurchaseLine.Validate("Direct Unit Cost", 80);
        PurchaseLine.Modify(true);
        LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, true);
    end;

    local procedure PostFixedAssetAcquisition(BankAccountNo: Code[20])
    var
        FixedAsset: Record "Fixed Asset";
        FADepreciationBook: Record "FA Depreciation Book";
        DepreciationBook: Record "Depreciation Book";
        FASetup: Record "FA Setup";
        GenJournalBatch: Record "Gen. Journal Batch";
        GenJournalLine: Record "Gen. Journal Line";
        LibraryFixedAsset: Codeunit "Library - Fixed Asset";
        LibraryERM: Codeunit "Library - ERM";
    begin
        LibraryFixedAsset.CreateFAWithPostingGroup(FixedAsset);
        FixedAsset.Description := 'Test asset';
        FixedAsset.Modify();

        FASetup.Get();
        DepreciationBook.Get(FASetup."Default Depr. Book");
        DepreciationBook."G/L Integration - Acq. Cost" := true;
        DepreciationBook.Modify();
        if not FADepreciationBook.Get(FixedAsset."No.", DepreciationBook.Code) then
            LibraryFixedAsset.CreateFADepreciationBook(FADepreciationBook, FixedAsset."No.", DepreciationBook.Code);
        FADepreciationBook.Validate("FA Posting Group", FixedAsset."FA Posting Group");
        FADepreciationBook.Validate("Depreciation Starting Date", WorkDate());
        FADepreciationBook.Validate("No. of Depreciation Years", 5);
        FADepreciationBook.Modify(true);

        CreateGenJournalBatch(GenJournalBatch, BankAccountNo);
        LibraryERM.CreateGeneralJnlLine(
            GenJournalLine, GenJournalBatch."Journal Template Name", GenJournalBatch.Name,
            Enum::"Gen. Journal Document Type"::" ", Enum::"Gen. Journal Account Type"::"Fixed Asset", FixedAsset."No.", 1000);
        GenJournalLine.Validate("FA Posting Type", GenJournalLine."FA Posting Type"::"Acquisition Cost");
        GenJournalLine.Validate("Depreciation Book Code", DepreciationBook.Code);
        GenJournalLine.Modify(true);
        LibraryERM.PostGeneralJnlLine(GenJournalLine);
    end;

    local procedure PostCustomerPayment(CustomerNo: Code[20]; BankAccountNo: Code[20])
    var
        GenJournalLine: Record "Gen. Journal Line";
        GenJournalBatch: Record "Gen. Journal Batch";
        LibraryERM: Codeunit "Library - ERM";
    begin
        CreateGenJournalBatch(GenJournalBatch, BankAccountNo);
        LibraryERM.CreateGeneralJnlLine(
            GenJournalLine, GenJournalBatch."Journal Template Name", GenJournalBatch.Name,
            Enum::"Gen. Journal Document Type"::Payment, Enum::"Gen. Journal Account Type"::Customer, CustomerNo, -100);
        LibraryERM.PostGeneralJnlLine(GenJournalLine);
    end;

    local procedure PostVendorPayment(VendorNo: Code[20]; BankAccountNo: Code[20]; AppliesToInvoiceNo: Code[20])
    var
        GenJournalLine: Record "Gen. Journal Line";
        GenJournalBatch: Record "Gen. Journal Batch";
        LibraryERM: Codeunit "Library - ERM";
    begin
        CreateGenJournalBatch(GenJournalBatch, BankAccountNo);
        LibraryERM.CreateGeneralJnlLine(
            GenJournalLine, GenJournalBatch."Journal Template Name", GenJournalBatch.Name,
            Enum::"Gen. Journal Document Type"::Payment, Enum::"Gen. Journal Account Type"::Vendor, VendorNo, 100);
        if AppliesToInvoiceNo <> '' then begin
            GenJournalLine.Validate("Applies-to Doc. Type", GenJournalLine."Applies-to Doc. Type"::Invoice);
            GenJournalLine.Validate("Applies-to Doc. No.", AppliesToInvoiceNo);
            GenJournalLine.Modify(true);
        end;
        LibraryERM.PostGeneralJnlLine(GenJournalLine);
    end;

    local procedure PostCustomerPaymentWithVAT(CustomerNo: Code[20]; DocumentNo: Code[20])
    var
        GenJournalLine: Record "Gen. Journal Line";
        GenJournalBatch: Record "Gen. Journal Batch";
        LibraryERM: Codeunit "Library - ERM";
    begin
        // The balancing G/L account has sales VAT, so VAT entries are posted for the payment
        CreateGenJournalBatch(GenJournalBatch, CreateBankAccount());
        LibraryERM.CreateGeneralJnlLine(
            GenJournalLine, GenJournalBatch."Journal Template Name", GenJournalBatch.Name,
            Enum::"Gen. Journal Document Type"::Payment, Enum::"Gen. Journal Account Type"::Customer, CustomerNo, -100);
        GenJournalLine.Validate("Document No.", DocumentNo);
        GenJournalLine.Validate("Bal. Account Type", GenJournalLine."Bal. Account Type"::"G/L Account");
        GenJournalLine.Validate("Bal. Account No.", LibraryERM.CreateGLAccountWithSalesSetup());
        GenJournalLine.Modify(true);
        LibraryERM.PostGeneralJnlLine(GenJournalLine);
    end;

    local procedure VerifyAuditFileNodeAbsent(AuditFileExportHeader: Record "Audit File Export Header"; FileNo: Integer; XPath: Text)
    var
        AuditFile: Record "Audit File";
        Assert: Codeunit Assert;
        AuditFileDocument: XmlDocument;
        AuditFileNamespaceManager: XmlNamespaceManager;
        FoundNode: XmlNode;
        XmlInStream: InStream;
    begin
        AuditFile.SetRange("Export ID", AuditFileExportHeader.ID);
        AuditFile.SetRange("File No.", FileNo);
        AuditFile.FindFirst();
        AuditFile.CalcFields("File Content");
        AuditFile."File Content".CreateInStream(XmlInStream, TextEncoding::UTF8);
        XmlDocument.ReadFrom(XmlInStream, AuditFileDocument);
        AuditFileNamespaceManager.NameTable(AuditFileDocument.NameTable());
        AuditFileNamespaceManager.AddNamespace('n', NamespaceUriTxt);
        Assert.IsFalse(AuditFileDocument.SelectSingleNode(XPath, AuditFileNamespaceManager, FoundNode), StrSubstNo(NodeMustNotBeAddedErr, XPath));
    end;

    local procedure VerifyAuditFileNodeValue(AuditFileExportHeader: Record "Audit File Export Header"; FileNo: Integer; XPath: Text; ExpectedValue: Text)
    var
        AuditFile: Record "Audit File";
        Assert: Codeunit Assert;
        AuditFileDocument: XmlDocument;
        AuditFileNamespaceManager: XmlNamespaceManager;
        FoundNode: XmlNode;
        XmlInStream: InStream;
    begin
        AuditFile.SetRange("Export ID", AuditFileExportHeader.ID);
        AuditFile.SetRange("File No.", FileNo);
        AuditFile.FindFirst();
        AuditFile.CalcFields("File Content");
        AuditFile."File Content".CreateInStream(XmlInStream, TextEncoding::UTF8);
        XmlDocument.ReadFrom(XmlInStream, AuditFileDocument);
        AuditFileNamespaceManager.NameTable(AuditFileDocument.NameTable());
        AuditFileNamespaceManager.AddNamespace('n', NamespaceUriTxt);
        Assert.IsTrue(AuditFileDocument.SelectSingleNode(XPath, AuditFileNamespaceManager, FoundNode), StrSubstNo(NodeMustBeAddedErr, XPath));
        Assert.AreEqual(ExpectedValue, FoundNode.AsXmlElement().InnerText(), StrSubstNo(NodeValueIncorrectErr, XPath));
    end;

    local procedure PostGLJournalLineWithDimension(BankAccountNo: Code[20]; DimensionValue: Record "Dimension Value")
    var
        GenJournalLine: Record "Gen. Journal Line";
        GenJournalBatch: Record "Gen. Journal Batch";
        LibraryERM: Codeunit "Library - ERM";
        LibraryDimension: Codeunit "Library - Dimension";
    begin
        CreateGenJournalBatch(GenJournalBatch, BankAccountNo);
        LibraryERM.CreateGeneralJnlLine(
            GenJournalLine, GenJournalBatch."Journal Template Name", GenJournalBatch.Name,
            Enum::"Gen. Journal Document Type"::" ", Enum::"Gen. Journal Account Type"::"G/L Account", LibraryERM.CreateGLAccountNo(), 250);
        GenJournalLine.Validate(
            "Dimension Set ID", LibraryDimension.CreateDimSet(GenJournalLine."Dimension Set ID", DimensionValue."Dimension Code", DimensionValue.Code));
        GenJournalLine.Modify(true);
        LibraryERM.PostGeneralJnlLine(GenJournalLine);
    end;

    local procedure PostGLJournalLineWithDocumentNo(BankAccountNo: Code[20]; DocumentType: Enum "Gen. Journal Document Type"; DocumentNo: Code[20]; GLAccountNo: Code[20]; Amount: Decimal)
    var
        GenJournalBatch: Record "Gen. Journal Batch";
        GenJournalLine: Record "Gen. Journal Line";
        LibraryERM: Codeunit "Library - ERM";
    begin
        CreateGenJournalBatch(GenJournalBatch, BankAccountNo);
        LibraryERM.CreateGeneralJnlLine(
            GenJournalLine, GenJournalBatch."Journal Template Name", GenJournalBatch.Name,
            DocumentType, Enum::"Gen. Journal Account Type"::"G/L Account", GLAccountNo, Amount);
        GenJournalLine.Validate("Posting Date", WorkDate());
        GenJournalLine.Validate("Document No.", DocumentNo);
        GenJournalLine.Validate("Gen. Posting Type", GenJournalLine."Gen. Posting Type"::" ");
        GenJournalLine.Validate("VAT Bus. Posting Group", '');
        GenJournalLine.Validate("VAT Prod. Posting Group", '');
        GenJournalLine.Modify(true);
        LibraryERM.PostGeneralJnlLine(GenJournalLine);
    end;

    local procedure CreateGenJournalBatch(var GenJournalBatch: Record "Gen. Journal Batch"; BankAccountNo: Code[20])
    var
        GenJournalTemplate: Record "Gen. Journal Template";
        SourceCodeSetup: Record "Source Code Setup";
        LibraryERM: Codeunit "Library - ERM";
    begin
        SourceCodeSetup.Get();
        LibraryERM.CreateGenJournalTemplate(GenJournalTemplate);
        GenJournalTemplate."Source Code" := SourceCodeSetup."General Journal";
        GenJournalTemplate.Modify();
        LibraryERM.CreateGenJournalBatch(GenJournalBatch, GenJournalTemplate.Name);
        GenJournalBatch.Validate("Bal. Account Type", Enum::"Gen. Journal Account Type"::"Bank Account");
        GenJournalBatch.Validate("Bal. Account No.", BankAccountNo);
        GenJournalBatch.Modify(true);
    end;

    local procedure CreateGLAccountMapping(PeriodDate: Date): Code[20]
    var
        GLAccountMappingHeader: Record "G/L Account Mapping Header";
        GLAccountMappingLine: Record "G/L Account Mapping Line";
        GLAccount: Record "G/L Account";
        StandardAccount: Record "Standard Account";
        LibraryUtility: Codeunit "Library - Utility";
    begin
        StandardAccount.SetRange(Type, Enum::"Standard Account Type"::"Standard Account 2025");
        StandardAccount.FindFirst();

        GLAccountMappingHeader.Init();
        GLAccountMappingHeader.Code := LibraryUtility.GenerateGUID();
        GLAccountMappingHeader."Audit File Export Format" := Enum::"Audit File Export Format"::SAFT;
        GLAccountMappingHeader."Standard Account Type" := Enum::"Standard Account Type"::"Standard Account 2025";
        GLAccountMappingHeader."Starting Date" := CalcDate('<-CY>', PeriodDate);
        GLAccountMappingHeader."Ending Date" := CalcDate('<CY>', PeriodDate);
        GLAccountMappingHeader.Insert();

        GLAccount.SetRange("Account Type", GLAccount."Account Type"::Posting);
        GLAccount.FindSet();
        repeat
            GLAccountMappingLine.Init();
            GLAccountMappingLine."G/L Account Mapping Code" := GLAccountMappingHeader.Code;
            GLAccountMappingLine."G/L Account No." := GLAccount."No.";
            GLAccountMappingLine."Standard Account Type" := GLAccountMappingHeader."Standard Account Type";
            GLAccountMappingLine."Standard Account No." := StandardAccount."No.";
            GLAccountMappingLine.Insert();
        until GLAccount.Next() = 0;
        exit(GLAccountMappingHeader.Code);
    end;

    local procedure SetExportDataTypeEnabled(ExportDataType: Enum "Audit File Export Data Type"; Enabled: Boolean)
    var
        AuditExportDataTypeSetup: Record "Audit Export Data Type Setup";
    begin
        AuditExportDataTypeSetup.Get(Enum::"Audit File Export Format"::SAFT, ExportDataType);
        AuditExportDataTypeSetup."Export Enabled" := Enabled;
        AuditExportDataTypeSetup.Modify();
    end;

    local procedure CreateCustomerPostingGroupWithNewAccount(var CustomerPostingGroup: Record "Customer Posting Group")
    var
        LibraryERM: Codeunit "Library - ERM";
        LibraryUtility: Codeunit "Library - Utility";
    begin
        // The new receivables account is created after the G/L account mapping, so it is not mapped
        CustomerPostingGroup.Init();
        CustomerPostingGroup.Code := LibraryUtility.GenerateGUID();
        CustomerPostingGroup."Receivables Account" := LibraryERM.CreateGLAccountNo();
        CustomerPostingGroup.Insert();
    end;

    local procedure CreateSAFTExportDoc(var AuditFileExportHeader: Record "Audit File Export Header"; GLAccountMappingCode: Code[20]; SAFTVersion: Enum "SAF-T Modification"; StartingDate: Date; EndingDate: Date; SplitByMonth: Boolean; SplitByDate: Boolean)
    begin
        SetSAFTModification(SAFTVersion);
        CreateAuditFileExportDoc(AuditFileExportHeader);
        AuditFileExportHeader.Validate("Audit File Export Format", Enum::"Audit File Export Format"::SAFT);
        AuditFileExportHeader."G/L Account Mapping Code" := GLAccountMappingCode;
        AuditFileExportHeader.Validate("Starting Date", StartingDate);
        AuditFileExportHeader.Validate("Ending Date", EndingDate);

        AuditFileExportHeader."Header Comment" := 'SAF-T schema validation';
        AuditFileExportHeader."Parallel Processing" := false;
        AuditFileExportHeader."Split By Month" := SplitByMonth;
        AuditFileExportHeader."Split By Date" := SplitByDate;
        AuditFileExportHeader."Archive to Zip" := false;
        AuditFileExportHeader."Export Currency Information" := true;
        AuditFileExportHeader.Modify(true);
    end;

    local procedure InsertSalesInvoiceLineWithoutGLEntries(var SalesInvoiceLine: Record "Sales Invoice Line"; InvoiceNo: Code[20]; KeepPostingGroups: Boolean)
    var
        LibraryERM: Codeunit "Library - ERM";
    begin
        // A G/L account line without quantity and amount has no G/L entries, so its own account is exported as the account of the line.
        // With the posting groups and the dimensions of the last line, the line matches the G/L entries of the last line.
        SalesInvoiceLine.SetRange("Document No.", InvoiceNo);
        SalesInvoiceLine.FindLast();
        SalesInvoiceLine."Line No." += 10000;
        SalesInvoiceLine.Type := SalesInvoiceLine.Type::"G/L Account";
        SalesInvoiceLine."No." := LibraryERM.CreateGLAccountNo();
        if not KeepPostingGroups then begin
            SalesInvoiceLine."Gen. Bus. Posting Group" := '';
            SalesInvoiceLine."Gen. Prod. Posting Group" := '';
        end;
        SalesInvoiceLine.Quantity := 0;
        SalesInvoiceLine.Amount := 0;
        SalesInvoiceLine."Amount Including VAT" := 0;
        SalesInvoiceLine.Insert();
    end;

    local procedure InsertAuditFileExportLine(AuditFileExportHeaderID: Integer; LineNo: Integer; LineStatus: Option; AuditFileVersion: Text)
    var
        AuditFileExportLine: Record "Audit File Export Line";
        AuditFileOutStream: OutStream;
    begin
        AuditFileExportLine.Init();
        AuditFileExportLine.ID := AuditFileExportHeaderID;
        AuditFileExportLine."Line No." := LineNo;
        AuditFileExportLine.Status := LineStatus;
        if AuditFileVersion <> '' then begin
            AuditFileExportLine."Audit File Content".CreateOutStream(AuditFileOutStream, TextEncoding::UTF8);
            AuditFileOutStream.WriteText(
                '<?xml version="1.0" encoding="UTF-8"?><n1:AuditFile xmlns:n1="' + NamespaceUriTxt + '"><n1:Header><n1:AuditFileVersion>' +
                AuditFileVersion + '</n1:AuditFileVersion></n1:Header></n1:AuditFile>');
        end;
        AuditFileExportLine.Insert();
    end;

    local procedure SetSAFTModification(SAFTModification: Enum "SAF-T Modification")
    var
        AuditFileExportSetup: Record "Audit File Export Setup";
    begin
        AuditFileExportSetup.Get();
        AuditFileExportSetup."SAF-T Modification" := SAFTModification;
        AuditFileExportSetup.Modify();
    end;

    local procedure VerifyDataCheckPassed(var AuditFileExportHeader: Record "Audit File Export Header")
    var
        Assert: Codeunit Assert;
        Errors: Text;
    begin
        Errors := GetDataCheckErrors(AuditFileExportHeader);
        if Errors <> '' then
            Assert.Fail(StrSubstNo(DataCheckFailedErr, Errors));
    end;

    local procedure GetDataCheckErrors(var AuditFileExportHeader: Record "Audit File Export Header") Errors: Text
    var
        TempErrorMessage: Record "Error Message" temporary;
        ErrorMessageHandler: Codeunit "Error Message Handler";
        ErrorMessageManagement: Codeunit "Error Message Management";
        IAuditFileExportDataCheck: Interface "Audit File Export Data Check";
    begin
        ErrorMessageManagement.Activate(ErrorMessageHandler);
        IAuditFileExportDataCheck := AuditFileExportHeader."Audit File Export Format";
        IAuditFileExportDataCheck.CheckAuditDocReadyToExport(AuditFileExportHeader);
        if not ErrorMessageHandler.HasErrors() then
            exit('');

        ErrorMessageHandler.AppendTo(TempErrorMessage);
        if TempErrorMessage.FindSet() then
            repeat
                Errors += TempErrorMessage."Message" + ' ';
            until TempErrorMessage.Next() = 0;
    end;

    local procedure VerifyAuditFilesAreValidAgainstSchema(AuditFileExportHeader: Record "Audit File Export Header"; ExpectedNoOfFiles: Integer; SchemaResource: Text)
    var
        AuditFile: Record "Audit File";
        Assert: Codeunit Assert;
        XmlInStream: InStream;
    begin
        AuditFile.SetRange("Export ID", AuditFileExportHeader.ID);
        if AuditFile.Count() <> ExpectedNoOfFiles then
            Assert.Fail(StrSubstNo(AuditFilesNotCreatedErr, ExpectedNoOfFiles, AuditFile.Count(), GetExportLineErrors(AuditFileExportHeader)));

        AuditFile.FindSet();
        repeat
            AuditFile.CalcFields("File Content");
            AuditFile."File Content".CreateInStream(XmlInStream, TextEncoding::UTF8);
            if not IsValidAgainstSAFTSchema(XmlInStream, SchemaResource) then
                Assert.Fail(StrSubstNo(FileNotValidErr, AuditFile."File No.", AuditFile."File Name", SchemaResource, GetLastErrorText()));
        until AuditFile.Next() = 0;
    end;

    local procedure IsValidAgainstSAFTSchema(XmlInStream: InStream; SchemaResource: Text): Boolean
    var
        XmlValidation: Codeunit "Xml Validation";
        Assert: Codeunit Assert;
        SchemaInStream: InStream;
    begin
        NavApp.GetResource(SchemaResource, SchemaInStream);
        if not XmlValidation.TrySetValidatedDocument(XmlInStream) then
            Assert.Fail(GetLastErrorText());
        if not XmlValidation.TryAddValidationSchema(SchemaInStream, NamespaceUriTxt) then
            Assert.Fail(GetLastErrorText());
        exit(XmlValidation.TryValidateAgainstSchema());
    end;

    local procedure VerifyAuditFilesMeetSchemaKeyConstraints(AuditFileExportHeader: Record "Audit File Export Header"; SchemaResource: Text)
    var
        AuditFile: Record "Audit File";
        Assert: Codeunit Assert;
        SchemaDocument: XmlDocument;
        AuditFileDocument: XmlDocument;
        SchemaNamespaceManager: XmlNamespaceManager;
        KeyNodes: XmlNodeList;
        KeyRefNodes: XmlNodeList;
        ConstraintNode: XmlNode;
        KeyValues: Dictionary of [Text, Boolean];
        KeyRefValues: List of [Text];
        KeyRefDescriptions: List of [Text];
        Violations: List of [Text];
        SchemaInStream: InStream;
        XmlInStream: InStream;
        i: Integer;
    begin
        // Evaluates the xs:key and xs:keyref constraints of the schema with the SAF-T namespace.
        // Keys must be unique in each file. Key references must refer to a key in any file of the export, because master data is only exported in the first file.
        NavApp.GetResource(SchemaResource, SchemaInStream);
        XmlDocument.ReadFrom(SchemaInStream, SchemaDocument);
        SchemaNamespaceManager.NameTable(SchemaDocument.NameTable());
        SchemaNamespaceManager.AddNamespace('xs', XmlSchemaNamespaceTxt);
        SchemaDocument.SelectNodes('//xs:key', SchemaNamespaceManager, KeyNodes);
        SchemaDocument.SelectNodes('//xs:keyref', SchemaNamespaceManager, KeyRefNodes);
        Assert.AreNotEqual(0, KeyNodes.Count(), 'The schema must have key constraints.');

        AuditFile.SetRange("Export ID", AuditFileExportHeader.ID);
        AuditFile.FindSet();
        repeat
            AuditFile.CalcFields("File Content");
            AuditFile."File Content".CreateInStream(XmlInStream, TextEncoding::UTF8);
            XmlDocument.ReadFrom(XmlInStream, AuditFileDocument);
            foreach ConstraintNode in KeyNodes do
                CollectKeyValues(AuditFileDocument, ConstraintNode.AsXmlElement(), AuditFile."File No.", KeyValues, Violations);
            foreach ConstraintNode in KeyRefNodes do
                CollectKeyRefValues(AuditFileDocument, ConstraintNode.AsXmlElement(), AuditFile."File No.", KeyRefValues, KeyRefDescriptions);
        until AuditFile.Next() = 0;

        for i := 1 to KeyRefValues.Count() do
            if not KeyValues.ContainsKey(KeyRefValues.Get(i)) then
                Violations.Add(KeyRefDescriptions.Get(i));

        if Violations.Count() > 0 then
            Assert.Fail(StrSubstNo(KeyConstraintsViolatedErr, Violations.Count(), JoinTexts(Violations, 20)));
    end;

    local procedure CollectKeyValues(AuditFileDocument: XmlDocument; KeyElement: XmlElement; FileNo: Integer; var KeyValues: Dictionary of [Text, Boolean]; var Violations: List of [Text])
    var
        SelectedNodes: XmlNodeList;
        SelectedNode: XmlNode;
        FileKeyValues: Dictionary of [Text, Boolean];
        KeyName: Text;
        FieldPath: Text;
        Value: Text;
        UniqueValue: Text;
    begin
        KeyName := GetXmlAttributeValue(KeyElement, 'name');
        if not SelectKeyNodes(AuditFileDocument, KeyElement, SelectedNodes, FieldPath) then
            exit;
        foreach SelectedNode in SelectedNodes do
            if GetKeyFieldValue(AuditFileDocument, SelectedNode, FieldPath, Value) then begin
                UniqueValue := GetUniqueKeyValue(AuditFileDocument, SelectedNode, KeyName, Value);
                if FileKeyValues.ContainsKey(UniqueValue) then
                    Violations.Add(StrSubstNo(DuplicateKeyTxt, KeyName, UniqueValue, FileNo))
                else
                    FileKeyValues.Add(UniqueValue, true);
                if not KeyValues.ContainsKey(KeyName + '|' + Value) then
                    KeyValues.Add(KeyName + '|' + Value, true);
            end else
                Violations.Add(StrSubstNo(MissingKeyTxt, KeyName, FileNo));
    end;

    local procedure GetUniqueKeyValue(AuditFileDocument: XmlDocument; SelectedNode: XmlNode; KeyName: Text; Value: Text): Text
    var
        AnalysisType: Text;
        AnalysisID: Text;
    begin
        // The schema declares separate keys for AnalysisType and AnalysisID of the analysis type table, but the table has one entry per dimension value:
        // several values of one dimension share the AnalysisType and values of different dimensions can share the AnalysisID.
        // The entries are therefore unique by the combination of AnalysisType and AnalysisID, and the key references are checked against each field.
        if not (KeyName in [KeyAnalysisTypeTxt, KeyAnalysisIDTxt]) then
            exit(Value);
        GetKeyFieldValue(AuditFileDocument, SelectedNode, 'n:AnalysisType', AnalysisType);
        GetKeyFieldValue(AuditFileDocument, SelectedNode, 'n:AnalysisID', AnalysisID);
        exit(AnalysisType + '/' + AnalysisID);
    end;

    local procedure CollectKeyRefValues(AuditFileDocument: XmlDocument; KeyRefElement: XmlElement; FileNo: Integer; var KeyRefValues: List of [Text]; var KeyRefDescriptions: List of [Text])
    var
        SelectedNodes: XmlNodeList;
        SelectedNode: XmlNode;
        KeyRefName: Text;
        ReferredKeyName: Text;
        FieldPath: Text;
        Value: Text;
    begin
        KeyRefName := GetXmlAttributeValue(KeyRefElement, 'name');
        ReferredKeyName := GetXmlAttributeValue(KeyRefElement, 'refer');
        if not SelectKeyNodes(AuditFileDocument, KeyRefElement, SelectedNodes, FieldPath) then
            exit;
        foreach SelectedNode in SelectedNodes do
            if GetKeyFieldValue(AuditFileDocument, SelectedNode, FieldPath, Value) then begin
                KeyRefValues.Add(ReferredKeyName + '|' + Value);
                KeyRefDescriptions.Add(StrSubstNo(UnresolvedKeyRefTxt, KeyRefName, Value, FileNo, ReferredKeyName));
            end;
    end;

    local procedure SelectKeyNodes(AuditFileDocument: XmlDocument; ConstraintElement: XmlElement; var SelectedNodes: XmlNodeList; var FieldPath: Text): Boolean
    var
        SchemaNamespaceManager: XmlNamespaceManager;
        AuditFileNamespaceManager: XmlNamespaceManager;
        SelectorNode: XmlNode;
        FieldNode: XmlNode;
    begin
        SchemaNamespaceManager.AddNamespace('xs', XmlSchemaNamespaceTxt);
        ConstraintElement.SelectSingleNode('xs:selector', SchemaNamespaceManager, SelectorNode);
        ConstraintElement.SelectSingleNode('xs:field', SchemaNamespaceManager, FieldNode);
        FieldPath := AddNamespacePrefix(GetXmlAttributeValue(FieldNode.AsXmlElement(), 'xpath'));
        AuditFileNamespaceManager.NameTable(AuditFileDocument.NameTable());
        AuditFileNamespaceManager.AddNamespace('n', NamespaceUriTxt);
        exit(
            AuditFileDocument.SelectNodes(
                '/n:AuditFile/' + AddNamespacePrefix(GetXmlAttributeValue(SelectorNode.AsXmlElement(), 'xpath')), AuditFileNamespaceManager, SelectedNodes));
    end;

    local procedure GetKeyFieldValue(AuditFileDocument: XmlDocument; SelectedNode: XmlNode; FieldPath: Text; var Value: Text): Boolean
    var
        AuditFileNamespaceManager: XmlNamespaceManager;
        FieldNode: XmlNode;
    begin
        AuditFileNamespaceManager.NameTable(AuditFileDocument.NameTable());
        AuditFileNamespaceManager.AddNamespace('n', NamespaceUriTxt);
        if not SelectedNode.SelectSingleNode(FieldPath, AuditFileNamespaceManager, FieldNode) then
            exit(false);
        Value := FieldNode.AsXmlElement().InnerText();
        exit(true);
    end;

    local procedure AddNamespacePrefix(XPath: Text): Text
    begin
        exit('n:' + XPath.Replace('/', '/n:'));
    end;

    local procedure GetXmlAttributeValue(Element: XmlElement; AttributeName: Text): Text
    var
        Attribute: XmlAttribute;
    begin
        if Element.Attributes().Get(AttributeName, Attribute) then
            exit(Attribute.Value());
    end;

    local procedure JoinTexts(Texts: List of [Text]; MaxCount: Integer) Result: Text
    var
        i: Integer;
    begin
        for i := 1 to Texts.Count() do
            if i <= MaxCount then
                Result += Texts.Get(i) + ' ';
    end;

    local procedure GetExportLineErrors(AuditFileExportHeader: Record "Audit File Export Header") Errors: Text
    var
        AuditFileExportLine: Record "Audit File Export Line";
        ActivityLog: Record "Activity Log";
    begin
        AuditFileExportLine.SetRange(ID, AuditFileExportHeader.ID);
        if not AuditFileExportLine.FindSet() then
            exit;
        repeat
            ActivityLog.SetRange("Record ID", AuditFileExportLine.RecordId());
            ActivityLog.SetRange(Status, ActivityLog.Status::Failed);
            if ActivityLog.FindLast() then
                Errors += StrSubstNo(ExportLineErrorTxt, AuditFileExportLine."Line No.", ActivityLog."Activity Message");
        until AuditFileExportLine.Next() = 0;
    end;

    [ConfirmHandler]
    procedure ConfirmHandlerYes(Question: Text[1024]; var Reply: Boolean)
    begin
        Reply := true;
    end;


    [SendNotificationHandler]
    procedure SendNotificationHandler(var Notification: Notification): Boolean
    var
        Assert: Codeunit Assert;
        ExpectedMessage: Text;
    begin
        ExpectedMessage := LibraryVariableStorage.DequeueText();
        Assert.AreEqual(ExpectedMessage, Notification.Message(), 'Notification message is incorrect.');
        exit(true);
    end;

    local procedure GetStandardAccount2025NotificationId(): Guid
    begin
        exit('a1b0c3e4-d5f6-4a7b-8c9d-0e1f2a3b4c5d');
    end;

    var
        LibraryVariableStorage: Codeunit "Library - Variable Storage";
        StandardAccount2025AvailableMsg: Label 'New standard account type is available for year 2025.';
        AuditFileVersionParamTxt: Label 'AuditFileVersion', Locked = true;
        NamespaceUriTxt: Label 'urn:StandardAuditFile-Taxation-Financial:DK', Locked = true;
        CustomerRegistrationNumberXPathTxt: Label '/AuditFile/MasterFiles/Customers/Customer/RegistrationNumber', Locked = true;
        PaymentDebitCreditIndicatorXPathTxt: Label '/AuditFile/SourceDocuments/Payments/Payment/Line/DebitCreditIndicator', Locked = true;
        NodeValueIncorrectErr: Label 'Value of %1 is incorrect.', Comment = '%1 - node name';
        NodeMustBeAddedErr: Label 'Node %1 must be added.', Comment = '%1 - node name';
        NodeMustNotBeAddedErr: Label 'Node %1 must not be added.', Comment = '%1 - node name or XPath';
        TaxCodeDescriptionMissingTxt: Label 'VAT posting setup %1 %2 must have a description', Locked = true;
        TaxCodeMissingTxt: Label 'VAT posting setup %1 %2 must have a %3, because the tax code is mandatory', Locked = true;
        AddressFieldMissingTxt: Label '%1 must be specified for %2 %3, because', Locked = true;
        VATPostingSetupMissingTxt: Label 'VAT posting setup %1 %2 does not exist. It is used by document %3', Locked = true;
        ReferencedGLAccountNotMappedTxt: Label 'G/L account %1 of ', Locked = true;
        BankAccountSortCodeMissingTxt: Label 'Bank account %1 must have either an IBAN', Locked = true;
        InvoiceLineAccountNotMappedTxt: Label 'G/L account %1 is exported as the account of line %2 of document %3 ', Locked = true;
        DataCheckFailedErr: Label 'Data check failed: %1', Comment = '%1 - error messages';
        AuditFilesNotCreatedErr: Label 'Expected %1 audit files but %2 were created. %3', Comment = '%1 - expected number, %2 - actual number, %3 - export errors';
        FileNotValidErr: Label 'Audit file %1 (%2) is not valid against the schema %3: %4', Comment = '%1 - file number, %2 - file name, %3 - schema, %4 - validation error';
        ExportLineErrorTxt: Label 'Line %1: %2. ', Comment = '%1 - line number, %2 - error';
        SchemaVersion21ResourceTxt: Label 'SAFT/Danish_SAF-T_Financial_Schema_v_2_1.xsd', Locked = true;
        SchemaVersion10ResourceTxt: Label 'SAFT/Danish_SAF-T_Financial_Schema_v_1_0.xsd', Locked = true;
        PaymentWithVATDocNoTxt: Label 'AAPAY1', Locked = true;
        XmlSchemaNamespaceTxt: Label 'http://www.w3.org/2001/XMLSchema', Locked = true;
        KeyConstraintsViolatedErr: Label 'The audit files violate %1 key constraints of the schema: %2', Comment = '%1 - number of violations, %2 - violations';
        DuplicateKeyTxt: Label '%1 has duplicate value %2 in file %3.', Comment = '%1 - key name, %2 - value, %3 - file number';
        SAFTVersionOfExportDiffersTxt: Label 'The audit files of export %1 were generated in SAF-T %2, but SAF-T %3 is selected in the Audit File Export Setup.', Locked = true;
        SAFTVersionCannotBeChangedTxt: Label 'You cannot change the SAF-T version while audit file export %1 is in progress.', Locked = true;
        KeyAnalysisTypeTxt: Label 'KeyAnalysisType', Locked = true;
        KeyAnalysisIDTxt: Label 'KeyAnalysisID', Locked = true;
        MissingKeyTxt: Label '%1 has no value in file %2.', Comment = '%1 - key name, %2 - file number';
        UnresolvedKeyRefTxt: Label '%1 refers to %2 in file %3 that does not exist in %4.', Comment = '%1 - key reference name, %2 - value, %3 - file number, %4 - key name';
}
