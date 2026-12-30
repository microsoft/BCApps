#if not CLEANSCHEMA33
namespace Microsoft.Bank.StatementImport.Yodlee;

table 1453 "MS - Yodlee Bank Session"
{
    ReplicateData = false;
    ObsoleteReason = 'Session handling has moved to isolated storage.';
#if not CLEAN30
    ObsoleteState = Pending;
    ObsoleteTag = '30.0';
#else
    ObsoleteState = Removed;
    ObsoleteTag = '33.0';
#endif

    fields
    {
        field(1; "Primary Key"; Code[10])
        {
        }
        field(40; "Cobrand Session Token"; BLOB)
        {
        }
        field(41; "Cob. Token Last Date Updated"; DateTime)
        {
            Editable = false;
        }
        field(42; "Consumer Session Token"; BLOB)
        {
        }
        field(43; "Cons. Token Last Date Updated"; DateTime)
        {
            Editable = false;
        }
    }

    keys
    {
        key(Key1; "Primary Key")
        {
            Clustered = true;
        }
    }

    fieldgroups
    {
    }
#if not CLEAN30

    trigger OnInsert();
    begin
        TESTFIELD("Primary Key", '');
    end;

    procedure GetCobrandSessionToken(): Text;
    begin
        exit('');
    end;

    procedure GeConsumerSessionToken(): Text;
    begin
        exit('');
    end;

    procedure UpdateCobrandSessionToken(NewToken: Text; LastDateUpdated: DateTime);
    begin
    end;

    procedure UpdateConsumerSessionToken(NewToken: Text; LastDateUpdated: DateTime);
    begin
    end;

    procedure UpdateSessionTokens(NewCobrandToken: Text; CobrandTokenLastDateUpdated: DateTime; NewConsumerToken: Text; ConsumerTokenLastDateUpdated: DateTime);
    begin
    end;

    procedure ResetSessionTokens();
    begin
    end;
#endif
}
#endif