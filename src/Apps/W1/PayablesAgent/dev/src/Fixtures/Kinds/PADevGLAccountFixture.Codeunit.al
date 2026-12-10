// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

using Microsoft.Finance.GeneralLedger.Account;

/// <summary>
/// A purchase expense account with a meaningful name (what the agent sees), so a scenario doesn't depend on the
/// company's chart of accounts. Identity: the account No., given by the fixture (e.g. PADEV-TRAVEL: outside the
/// numeric ranges of a chart of accounts). Posting groups copied from an existing expense account.
/// Kind-level DeleteAllOwned: delete every owned account, without validation (its G/L entries stay behind).
/// </summary>
codeunit 133313 "PADev G/L Account Fixture" implements "PADev Controlled Fixture", "PADev Fixture Kind"
{
    Access = Internal;

    var
        FixtureKey: Codeunit "PADev Fixture Key";
        AccountNo: Code[20];
        AccountName: Text[100];
        NoReferenceErr: Label 'No reference %1 with posting groups was found to copy the posting setup from.', Comment = '%1 = table caption', Locked = true;
        NotInitializedErr: Label 'G/L account fixture used before Init.', Locked = true;
        NotOwnedErr: Label 'G/L account %1 exists and is not a fixture: choose another No. for the fixture.', Comment = '%1 = account no.', Locked = true;
        DescribeLbl: Label 'G/L account "%1"', Comment = '%1 = account name', Locked = true;

    procedure Init(NewAccountNo: Code[20]; NewName: Text[100]): Codeunit "PADev G/L Account Fixture"
    begin
        AccountNo := NewAccountNo;
        AccountName := NewName;
        exit(this);
    end;

    procedure GetKey(): Text[250]
    begin
        if AccountNo = '' then
            Error(NotInitializedErr);
        exit(FixtureKey.Compose('G/L ACCOUNT', AccountNo));
    end;

    procedure Describe(): Text
    begin
        exit(StrSubstNo(DescribeLbl, AccountName));
    end;

    procedure GetDetails(): Text
    begin
        exit('No.: ' + AccountNo + FixtureKey.Lf() +
            'Name: ' + AccountName + FixtureKey.Lf() +
            'Purchase expense account, direct posting, posting groups of an existing expense account');
    end;

    procedure TryGetRecordId(var RecId: RecordId): Boolean
    var
        GLAccount: Record "G/L Account";
    begin
        GLAccount.SetRange("PADev Fixture Key", GetKey());
        if not GLAccount.FindFirst() then
            exit(false);
        RecId := GLAccount.RecordId();
        exit(true);
    end;

    procedure Create()
    var
        GLAccount: Record "G/L Account";
    begin
        GLAccount.SetRange("PADev Fixture Key", GetKey());
        if not GLAccount.FindFirst() then begin
            if GLAccount.Get(AccountNo) then
                Error(NotOwnedErr, AccountNo);
            GLAccount.Init();
            GLAccount."No." := AccountNo;
            GLAccount.Insert(true);
            CopyGLAccountPostingSetup(GLAccount);
        end;
        GLAccount.Validate(Name, AccountName);
        GLAccount."Account Type" := GLAccount."Account Type"::Posting;
        GLAccount."Income/Balance" := GLAccount."Income/Balance"::"Income Statement";
        GLAccount."Gen. Posting Type" := GLAccount."Gen. Posting Type"::Purchase;
        GLAccount."Direct Posting" := true;
        GLAccount.Blocked := false;
        GLAccount."PADev Fixture Key" := GetKey();
        GLAccount.Modify(true);
    end;

    procedure DeleteAllOwned()
    var
        GLAccount: Record "G/L Account";
    begin
        GLAccount.SetFilter("PADev Fixture Key", '<>%1', '');
        GLAccount.DeleteAll(false);
    end;

    /// <summary>Copies the posting groups of a direct-posting purchase expense account.</summary>
    local procedure CopyGLAccountPostingSetup(var GLAccount: Record "G/L Account")
    var
        Reference: Record "G/L Account";
    begin
        Reference.SetRange("PADev Fixture Key", '');
        Reference.SetRange("Account Type", Reference."Account Type"::Posting);
        Reference.SetRange("Income/Balance", Reference."Income/Balance"::"Income Statement");
        Reference.SetRange("Direct Posting", true);
        Reference.SetRange(Blocked, false);
        Reference.SetRange("Gen. Posting Type", Reference."Gen. Posting Type"::Purchase);
        Reference.SetFilter("Gen. Prod. Posting Group", '<>%1', '');
        Reference.SetFilter("VAT Prod. Posting Group", '<>%1', '');
        if not Reference.FindFirst() then
            Error(NoReferenceErr, Reference.TableCaption());
        GLAccount."Gen. Prod. Posting Group" := Reference."Gen. Prod. Posting Group";
        GLAccount."VAT Prod. Posting Group" := Reference."VAT Prod. Posting Group";
    end;
}
