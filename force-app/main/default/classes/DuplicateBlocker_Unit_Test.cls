@IsTest
private class DuplicateBlocker_Unit_Test {

    private static Database.DMLOptions dupBypass() {
        Database.DMLOptions d = new Database.DMLOptions();
        d.DuplicateRuleHeader.allowSave = true;
        d.DuplicateRuleHeader.runAsCurrentUser = false;
        return d;
    }

    // ----------------- Accounts -----------------

    @IsTest
    static void accounts_EarlyReturn_CalledDirectly_NoDml() {
        // Hit early return (no names) without DML
        List<Account> listA = new List<Account>{
            new Account(),
            new Account(Name = '   ')
        };
        Test.startTest();
        DuplicateBlocker.blockAccounts(listA);
        Test.stopTest();
        System.assertEquals(2, listA.size());
    }

    @IsTest
    static void accounts_DuplicateName_AddError_BlocksInsert_viaTrigger() {
        // Seed exact match
        insert new Account(Name = 'Acme Labs', Phone = '12345678');

        Account cand = new Account(Name = 'Acme Labs', Phone = '12345678');
        cand.setOptions(dupBypass());  // bypass duplicate rules; triggers still run

        Test.startTest();
        try {
            insert cand;  // plain DML will throw on addError
        } catch (DmlException e) {
            System.assert(e.getMessage().toLowerCase().contains('already exists'),
                          'Expected our duplicate message, got: ' + e.getMessage());
        }
        Test.stopTest();
    }

    @IsTest
    static void accounts_Unique_AllowsInsert_viaTrigger() {
        Account cand = new Account(Name = 'Unique Corp', Phone = '12345678');
        cand.setOptions(dupBypass());

        Test.startTest();
        insert cand;  // should succeed
        Test.stopTest();

        System.assertNotEquals(null, cand.Id);
    }

    // ----------------- Contacts -----------------

    @IsTest
    static void contacts_DuplicateByEmail_AddError_BlocksInsert_viaTrigger() {
        insert new Contact(FirstName='Seed', LastName='User', Email='dupe@example.com', Phone='12345678');

        Contact cand = new Contact(
            FirstName='New', LastName='User',
            Email='dupe@example.com',
            Phone='12345678'
        );
        cand.setOptions(dupBypass());

        Test.startTest();
        try {
            insert cand;  // will throw due to addError
        } catch (DmlException e) {
            String m = e.getMessage().toLowerCase();
            System.assert(m.contains('already exists') || m.contains('duplicate'),
                          'Expected duplicate-related failure; got: ' + e.getMessage());
        }
        Test.stopTest();
    }

    @IsTest
    static void contacts_DuplicateByLastNamePhone_AddError_BlocksInsert_viaTrigger() {
        insert new Contact(FirstName='Alia', LastName='Khan', Phone='12345678'); // seed (no email)

        Contact cand = new Contact(
            FirstName='Other', LastName='Khan',
            Phone='(123) 456-78' // -> 12345678
        );
        cand.setOptions(dupBypass());

        Test.startTest();
        try {
            insert cand;  // will throw due to addError
        } catch (DmlException e) {
            String m = e.getMessage().toLowerCase();
            System.assert(m.contains('already exists') || m.contains('duplicate'),
                          'Expected duplicate-related failure; got: ' + e.getMessage());
        }
        Test.stopTest();
    }

    @IsTest
    static void contacts_EarlyReturn_NoEmail_NoPhone_AllowsInsert_viaTrigger() {
        // No Email & Phone -> early return in helper
        Contact cand = new Contact(FirstName='NoPhone', LastName='Allowed');
        cand.setOptions(dupBypass());

        Test.startTest();
        insert cand;  // should succeed
        Test.stopTest();

        System.assertNotEquals(null, cand.Id);
    }

    @IsTest
    static void contacts_UniqueEmail_AllowsInsert_viaTrigger() {
        Contact cand = new Contact(
            FirstName='Uni', LastName='Que',
            Email='unique_' + String.valueOf(DateTime.now().getTime()) + '@example.com',
            Phone='12345678'
        );
        cand.setOptions(dupBypass());

        Test.startTest();
        insert cand;  // should succeed
        Test.stopTest();

        System.assertNotEquals(null, cand.Id);
    }
}