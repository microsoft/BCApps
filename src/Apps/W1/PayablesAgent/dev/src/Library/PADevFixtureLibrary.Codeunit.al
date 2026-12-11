// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

/// <summary>
/// The single definition of every SHARED fixture (one key = one definition app-wide), and of the vendors BC doesn't
/// know but documents print. Scenarios compose from here; documents (orders, posted invoices) are defined by their
/// scenario. The values must match what the PDFs print (tools/dev-scenarios-pdf-gen/fixture_library.py).
/// </summary>
codeunit 133310 "PADev Fixture Library"
{
    Access = Internal;

    #region Vendors
    procedure SunshineVendor(): Codeunit "PADev Vendor Fixture"
    var
        Vendor: Codeunit "PADev Vendor Fixture";
    begin
        exit(Vendor
            .Init('Sunshine Office Supplies Ltd')
            .SetAddress('12 Harbour Road', 'BS1 4DJ', 'Bristol', 'GB')
            .SetVATRegistrationNo('GB314159265')
            .SetEmail('billing@sunshine-office.example'));
    end;

    procedure BrightlineVendor(): Codeunit "PADev Vendor Fixture"
    var
        Vendor: Codeunit "PADev Vendor Fixture";
    begin
        exit(Vendor
            .Init('Brightline Furniture Ltd')
            .SetAddress('7 Canal Street', 'M1 3HE', 'Manchester', 'GB')
            .SetVATRegistrationNo('GB271828182')
            .SetEmail('accounts@brightline-furniture.example'));
    end;

    procedure KestrelVendor(): Codeunit "PADev Vendor Fixture"
    var
        Vendor: Codeunit "PADev Vendor Fixture";
    begin
        exit(Vendor
            .Init('Kestrel Consulting Ltd')
            .SetAddress('3 Quayside', 'NE1 3DX', 'Newcastle upon Tyne', 'GB')
            .SetVATRegistrationNo('GB223606797')
            .SetEmail('accounts@kestrel-consulting.example'));
    end;

    procedure NorthgridVendor(): Codeunit "PADev Vendor Fixture"
    var
        Vendor: Codeunit "PADev Vendor Fixture";
    begin
        exit(Vendor
            .Init('Northgrid Energy Ltd')
            .SetAddress('20 Forbury Road', 'RG1 3EJ', 'Reading', 'GB')
            .SetVATRegistrationNo('GB141421356')
            .SetEmail('billing@northgrid-energy.example'));
    end;

    procedure SkylineVendor(): Codeunit "PADev Vendor Fixture"
    var
        Vendor: Codeunit "PADev Vendor Fixture";
    begin
        exit(Vendor
            .Init('Skyline Telecom Ltd')
            .SetAddress('1 Exchange Square', 'B2 4QA', 'Birmingham', 'GB')
            .SetVATRegistrationNo('GB577215664')
            .SetEmail('billing@skyline-telecom.example'));
    end;
    #endregion

    #region Vendors BC doesn't know (run side effects: the vendor a run creates)
    /// <summary>Fernhill Print Studio Ltd, 41 Mill Lane, LS2 7HP Leeds, GB, GB161803398 (as its documents print it).</summary>
    procedure FernhillCreatedVendor(): Codeunit "PADev New Vendor Side Effect"
    var
        NewVendor: Codeunit "PADev New Vendor Side Effect";
    begin
        exit(NewVendor.Init('Fernhill Print Studio Ltd', 'GB161803398'));
    end;

    /// <summary>Bluewater Signs Ltd, 9 Marina Way, PL1 3DG Plymouth, GB, GB173205080 (as its documents print it).</summary>
    procedure BluewaterCreatedVendor(): Codeunit "PADev New Vendor Side Effect"
    var
        NewVendor: Codeunit "PADev New Vendor Side Effect";
    begin
        exit(NewVendor.Init('Bluewater Signs Ltd', 'GB173205080'));
    end;
    #endregion

    #region Items
    procedure ItemA4Paper(): Codeunit "PADev Item Fixture"
    var
        Item: Codeunit "PADev Item Fixture";
    begin
        exit(Item.Init('A4 copy paper, 500 sheets', 'PCS', 4.5));
    end;

    procedure ItemDeskLamp(): Codeunit "PADev Item Fixture"
    var
        Item: Codeunit "PADev Item Fixture";
    begin
        exit(Item.Init('LED desk lamp, dimmable', 'PCS', 39));
    end;

    procedure ItemErgonomicChair(): Codeunit "PADev Item Fixture"
    var
        Item: Codeunit "PADev Item Fixture";
    begin
        exit(Item.Init('Ergonomic office chair, mesh back', 'PCS', 189));
    end;

    procedure ItemMonitorStand(): Codeunit "PADev Item Fixture"
    var
        Item: Codeunit "PADev Item Fixture";
    begin
        exit(Item.Init('Monitor stand, height adjustable', 'PCS', 42));
    end;

    procedure ItemDeskOrganiser(): Codeunit "PADev Item Fixture"
    var
        Item: Codeunit "PADev Item Fixture";
    begin
        exit(Item.Init('Desk organiser, bamboo', 'PCS', 18.5));
    end;

    procedure ItemCableTray(): Codeunit "PADev Item Fixture"
    var
        Item: Codeunit "PADev Item Fixture";
    begin
        exit(Item.Init('Under-desk cable tray', 'PCS', 24));
    end;

    procedure ItemBusinessCards(): Codeunit "PADev Item Fixture"
    var
        Item: Codeunit "PADev Item Fixture";
    begin
        exit(Item.Init('Business cards, 500 pack', 'PCS', 32));
    end;

    procedure ItemFlyers(): Codeunit "PADev Item Fixture"
    var
        Item: Codeunit "PADev Item Fixture";
    begin
        exit(Item.Init('A5 flyers, 1000 pack', 'PCS', 85));
    end;

    procedure ItemRollUpBanner(): Codeunit "PADev Item Fixture"
    var
        Item: Codeunit "PADev Item Fixture";
    begin
        exit(Item.Init('Roll-up banner, 85 x 200 cm', 'PCS', 120));
    end;
    #endregion

    #region G/L accounts
    procedure AccountITSupport(): Codeunit "PADev G/L Account Fixture"
    var
        Account: Codeunit "PADev G/L Account Fixture";
    begin
        exit(Account.Init('PADEV-IT-SUPPORT', 'IT support and maintenance'));
    end;

    procedure AccountSoftware(): Codeunit "PADev G/L Account Fixture"
    var
        Account: Codeunit "PADev G/L Account Fixture";
    begin
        exit(Account.Init('PADEV-SOFTWARE', 'Software subscriptions'));
    end;

    procedure AccountTravel(): Codeunit "PADev G/L Account Fixture"
    var
        Account: Codeunit "PADev G/L Account Fixture";
    begin
        exit(Account.Init('PADEV-TRAVEL', 'Travel expenses'));
    end;

    procedure AccountElectricity(): Codeunit "PADev G/L Account Fixture"
    var
        Account: Codeunit "PADev G/L Account Fixture";
    begin
        exit(Account.Init('PADEV-ELECTRICITY', 'Electricity'));
    end;

    procedure AccountTelecom(): Codeunit "PADev G/L Account Fixture"
    var
        Account: Codeunit "PADev G/L Account Fixture";
    begin
        exit(Account.Init('PADEV-TELECOM', 'Telephone and internet'));
    end;
    #endregion
}
