"""The document side of the shared fixtures: parties and items as their documents print them.
Mirrors codeunit "PADev Fixture Library" (src/Library/PADevFixtureLibrary.Codeunit.al): where BC is supposed to know
a party or an item, the values here must match the AL fixture.
"""
from facts import Buyer, Party

CRONUS = Buyer("CRONUS International Ltd.", ("5 The Ring", "London W2 8HG", "United Kingdom"))

SUNSHINE = Party(
    name="Sunshine Office Supplies Ltd",
    address="12 Harbour Road",
    post_code="BS1 4DJ",
    city="Bristol",
    country="United Kingdom",
    vat_registration_no="GB314159265",
    email="billing@sunshine-office.example",
)

BRIGHTLINE = Party(
    name="Brightline Furniture Ltd",
    address="7 Canal Street",
    post_code="M1 3HE",
    city="Manchester",
    country="United Kingdom",
    vat_registration_no="GB271828182",
    email="accounts@brightline-furniture.example",
)

KESTREL = Party(
    name="Kestrel Consulting Ltd",
    address="3 Quayside",
    post_code="NE1 3DX",
    city="Newcastle upon Tyne",
    country="United Kingdom",
    vat_registration_no="GB223606797",
    email="accounts@kestrel-consulting.example",
)

NORTHGRID = Party(
    name="Northgrid Energy Ltd",
    address="20 Forbury Road",
    post_code="RG1 3EJ",
    city="Reading",
    country="United Kingdom",
    vat_registration_no="GB141421356",
    email="billing@northgrid-energy.example",
)

# Not a fixture: BC doesn't know this vendor. AL: "PADev Fixture Library".FernhillCreatedVendor (name, VAT no.).
FERNHILL = Party(
    name="Fernhill Print Studio Ltd",
    address="41 Mill Lane",
    post_code="LS2 7HP",
    city="Leeds",
    country="United Kingdom",
    vat_registration_no="GB161803398",
    email="hello@fernhill-print.example",
)

SKYLINE = Party(
    name="Skyline Telecom Ltd",
    address="1 Exchange Square",
    post_code="B2 4QA",
    city="Birmingham",
    country="United Kingdom",
    vat_registration_no="GB577215664",
    email="billing@skyline-telecom.example",
)

# Not a fixture either. AL: "PADev Fixture Library".BluewaterCreatedVendor (name, VAT no.).
BLUEWATER = Party(
    name="Bluewater Signs Ltd",
    address="9 Marina Way",
    post_code="PL1 3DG",
    city="Plymouth",
    country="United Kingdom",
    vat_registration_no="GB173205080",
    email="accounts@bluewater-signs.example",
)

# Item descriptions (the identity of the item fixtures).
A4_PAPER = "A4 copy paper, 500 sheets"
DESK_LAMP = "LED desk lamp, dimmable"
ERGONOMIC_CHAIR = "Ergonomic office chair, mesh back"
MONITOR_STAND = "Monitor stand, height adjustable"
DESK_ORGANISER = "Desk organiser, bamboo"
CABLE_TRAY = "Under-desk cable tray"
BUSINESS_CARDS = "Business cards, 500 pack"
FLYERS = "A5 flyers, 1000 pack"
ROLL_UP_BANNER = "Roll-up banner, 85 x 200 cm"
