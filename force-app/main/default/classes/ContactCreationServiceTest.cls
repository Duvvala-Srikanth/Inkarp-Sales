@IsTest
private class ContactCreationServiceTest {

    @TestSetup
    static void setupData() {
        Account acc = new Account(Name = 'CCS Test Account');
        insert acc;
    }

    // ── createOrMatch: creates a new contact when none exists ────────────────

    @IsTest
    static void testCreateNewContact() {
        Account acc = [SELECT Id FROM Account LIMIT 1];

        ContactCreationService.ContactCreationInput input = new ContactCreationService.ContactCreationInput();
        input.accountId   = acc.Id;
        input.salutation  = 'Mr.';
        input.firstName   = 'John';
        input.lastName    = 'Doe';
        input.email       = 'john.doe@example.com';
        input.mobilePhone = '9876543210';
        input.phone       = '0221234567';
        input.department  = 'Sales';

        Test.startTest();
        List<ContactCreationService.ContactCreationOutput> results =
            ContactCreationService.createOrMatch(new List<ContactCreationService.ContactCreationInput>{ input });
        Test.stopTest();

        System.assertEquals(1, results.size());
        System.assertNotEquals(null, results[0].contactId);
        System.assertEquals(false, results[0].wasExisting);

        Contact c = [SELECT FirstName, LastName, Email, Department, Created_Via_Lead_Conversion__c
                     FROM Contact WHERE Id = :results[0].contactId];
        System.assertEquals('John', c.FirstName);
        System.assertEquals('Doe', c.LastName);
        System.assertEquals('Sales', c.Department);
        System.assertEquals(true, c.Created_Via_Lead_Conversion__c);
    }

    // ── createOrMatch: matches by email + mobile (exact match) ──────────────

    @IsTest
    static void testMatchByEmailAndMobile() {
        Account acc = [SELECT Id FROM Account LIMIT 1];

        Contact existing = new Contact(
            AccountId   = acc.Id,
            FirstName   = 'Jane',
            LastName    = 'Smith',
            Email       = 'jane.smith@example.com',
            MobilePhone = '1112223333'
        );
        insert existing;

        ContactCreationService.ContactCreationInput input = new ContactCreationService.ContactCreationInput();
        input.accountId   = acc.Id;
        input.firstName   = 'Jane';
        input.lastName    = 'Smith';
        input.email       = 'jane.smith@example.com';
        input.mobilePhone = '1112223333';

        Test.startTest();
        List<ContactCreationService.ContactCreationOutput> results =
            ContactCreationService.createOrMatch(new List<ContactCreationService.ContactCreationInput>{ input });
        Test.stopTest();

        System.assertEquals(1, results.size());
        System.assertEquals(existing.Id, results[0].contactId);
        System.assertEquals(true, results[0].wasExisting);
    }

    // ── createOrMatch: matches by email only ─────────────────────────────────

    @IsTest
    static void testMatchByEmailOnly() {
        Account acc = [SELECT Id FROM Account LIMIT 1];

        Contact existing = new Contact(
            AccountId = acc.Id,
            LastName  = 'EmailOnly',
            Email     = 'emailonly@example.com'
        );
        insert existing;

        ContactCreationService.ContactCreationInput input = new ContactCreationService.ContactCreationInput();
        input.accountId = acc.Id;
        input.email     = 'emailonly@example.com';
        input.lastName  = 'EmailOnly Updated';

        Test.startTest();
        List<ContactCreationService.ContactCreationOutput> results =
            ContactCreationService.createOrMatch(new List<ContactCreationService.ContactCreationInput>{ input });
        Test.stopTest();

        System.assertEquals(existing.Id, results[0].contactId);
        System.assertEquals(true, results[0].wasExisting);
    }

    // ── createOrMatch: matches by mobile only ────────────────────────────────

    @IsTest
    static void testMatchByMobileOnly() {
        Account acc = [SELECT Id FROM Account LIMIT 1];

        Contact existing = new Contact(
            AccountId   = acc.Id,
            LastName    = 'MobileOnly',
            MobilePhone = '9990001111'
        );
        insert existing;

        ContactCreationService.ContactCreationInput input = new ContactCreationService.ContactCreationInput();
        input.accountId   = acc.Id;
        input.mobilePhone = '9990001111';

        Test.startTest();
        List<ContactCreationService.ContactCreationOutput> results =
            ContactCreationService.createOrMatch(new List<ContactCreationService.ContactCreationInput>{ input });
        Test.stopTest();

        System.assertEquals(existing.Id, results[0].contactId);
        System.assertEquals(true, results[0].wasExisting);
    }

    // ── createOrMatch: updates fields on existing contact when values differ ──

    @IsTest
    static void testUpdateExistingContactFields() {
        Account acc = [SELECT Id FROM Account LIMIT 1];

        Contact existing = new Contact(
            AccountId = acc.Id,
            LastName  = 'OldLast',
            Email     = 'update@example.com'
        );
        insert existing;

        ContactCreationService.ContactCreationInput input = new ContactCreationService.ContactCreationInput();
        input.accountId  = acc.Id;
        input.email      = 'update@example.com';
        input.firstName  = 'NewFirst';
        input.lastName   = 'NewLast';
        input.department = 'Engineering';

        Test.startTest();
        ContactCreationService.createOrMatch(new List<ContactCreationService.ContactCreationInput>{ input });
        Test.stopTest();

        Contact updated = [SELECT FirstName, LastName, Department, Created_Via_Lead_Conversion__c
                           FROM Contact WHERE Id = :existing.Id];
        System.assertEquals('NewFirst', updated.FirstName);
        System.assertEquals('NewLast', updated.LastName);
        System.assertEquals('Engineering', updated.Department);
        System.assertEquals(true, updated.Created_Via_Lead_Conversion__c);
    }

    // ── createOrMatch: empty input list returns empty output ─────────────────

    @IsTest
    static void testEmptyInputList() {
        Test.startTest();
        List<ContactCreationService.ContactCreationOutput> results =
            ContactCreationService.createOrMatch(new List<ContactCreationService.ContactCreationInput>());
        Test.stopTest();

        System.assertEquals(0, results.size());
    }

    // ── createOrMatch: null input list returns empty output ──────────────────

    @IsTest
    static void testNullInputList() {
        Test.startTest();
        List<ContactCreationService.ContactCreationOutput> results =
            ContactCreationService.createOrMatch(null);
        Test.stopTest();

        System.assertEquals(0, results.size());
    }

    // ── buildLastName fallback: lastName blank → uses firstName ──────────────

    @IsTest
    static void testBuildLastName_fallbackToFirstName() {
        Account acc = [SELECT Id FROM Account LIMIT 1];

        ContactCreationService.ContactCreationInput input = new ContactCreationService.ContactCreationInput();
        input.accountId = acc.Id;
        input.firstName = 'OnlyFirst';
        // lastName intentionally blank

        Test.startTest();
        List<ContactCreationService.ContactCreationOutput> results =
            ContactCreationService.createOrMatch(new List<ContactCreationService.ContactCreationInput>{ input });
        Test.stopTest();

        Contact c = [SELECT LastName FROM Contact WHERE Id = :results[0].contactId];
        System.assertEquals('OnlyFirst', c.LastName);
    }

    // ── buildLastName fallback: both blank → 'Lead Contact' ──────────────────

    @IsTest
    static void testBuildLastName_fallbackToLeadContact() {
        Account acc = [SELECT Id FROM Account LIMIT 1];

        ContactCreationService.ContactCreationInput input = new ContactCreationService.ContactCreationInput();
        input.accountId = acc.Id;
        // both firstName and lastName blank

        Test.startTest();
        List<ContactCreationService.ContactCreationOutput> results =
            ContactCreationService.createOrMatch(new List<ContactCreationService.ContactCreationInput>{ input });
        Test.stopTest();

        Contact c = [SELECT LastName FROM Contact WHERE Id = :results[0].contactId];
        System.assertEquals('Lead Contact', c.LastName);
    }

    // ── findExisting public method ────────────────────────────────────────────

    @IsTest
    static void testFindExisting_returnsNullWhenNoMatch() {
        Account acc = [SELECT Id FROM Account LIMIT 1];

        Test.startTest();
        ContactCreationService.ContactCreationOutput result =
            ContactCreationService.findExisting(acc.Id, 'No', 'Match', 'nomatch@example.com', '0000000000', null, null);
        Test.stopTest();

        System.assertEquals(null, result);
    }

    // ── createOrMatchSingle public method ────────────────────────────────────

    @IsTest
    static void testCreateOrMatchSingle() {
        Account acc = [SELECT Id FROM Account LIMIT 1];

        ContactCreationService.ContactCreationInput input = new ContactCreationService.ContactCreationInput();
        input.accountId = acc.Id;
        input.firstName = 'Single';
        input.lastName  = 'Call';
        input.email     = 'single@example.com';

        Test.startTest();
        ContactCreationService.ContactCreationOutput result =
            ContactCreationService.createOrMatchSingle(input);
        Test.stopTest();

        System.assertNotEquals(null, result.contactId);
        System.assertEquals(false, result.wasExisting);
    }

    // ── findExistingOnly: null accountId returns null ─────────────────────────

    @IsTest
    static void testFindExisting_nullAccountId() {
        Test.startTest();
        ContactCreationService.ContactCreationOutput result =
            ContactCreationService.findExisting(null, 'A', 'B', 'a@b.com', null, null, null);
        Test.stopTest();

        System.assertEquals(null, result);
    }
}