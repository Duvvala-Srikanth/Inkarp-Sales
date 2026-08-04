/**
 * Tests for CustomerVisitSharingHelper.
 * Covers searchAllContacts (match / no-match / blank / too-short input)
 * and reparentContact (moves a Contact to a new Account).
 */
@IsTest
private class CustomerVisitSharingHelperTest {

    @TestSetup
    static void setup() {
        Account acc = new Account(Name = 'Acme Labs');
        insert acc;

        List<Contact> contacts = new List<Contact>{
            new Contact(FirstName = 'Alice', LastName = 'Wonderland',
                        Email = 'alice@example.com', AccountId = acc.Id),
            new Contact(FirstName = 'Bob', LastName = 'Builder',
                        Email = 'bob@example.com', AccountId = acc.Id)
        };
        insert contacts;
    }

    @IsTest
    static void searchAllContacts_returnsMatchByName() {
        Test.startTest();
        List<CustomerVisitFormController.ContactWrapper> results =
            CustomerVisitSharingHelper.searchAllContacts('Alice');
        Test.stopTest();

        System.assertEquals(1, results.size(), 'Expected one contact matching "Alice"');
        CustomerVisitFormController.ContactWrapper w = results[0];
        System.assertEquals('Alice Wonderland', w.name, 'Name should be populated');
        System.assertNotEquals(null, w.accountId, 'accountId should be set');
        System.assertEquals('Acme Labs', w.accountName, 'accountName should be set from Account.Name');
    }

    @IsTest
    static void searchAllContacts_returnsMatchByEmail() {
        Test.startTest();
        List<CustomerVisitFormController.ContactWrapper> results =
            CustomerVisitSharingHelper.searchAllContacts('bob@example');
        Test.stopTest();

        System.assertEquals(1, results.size(), 'Expected one contact matching email');
        System.assertEquals('Bob Builder', results[0].name);
    }

    @IsTest
    static void searchAllContacts_noMatchReturnsEmpty() {
        Test.startTest();
        List<CustomerVisitFormController.ContactWrapper> results =
            CustomerVisitSharingHelper.searchAllContacts('NoSuchPerson');
        Test.stopTest();

        System.assertEquals(0, results.size(), 'Expected no matches');
    }

    @IsTest
    static void searchAllContacts_blankReturnsEmpty() {
        System.assertEquals(0, CustomerVisitSharingHelper.searchAllContacts(null).size(),
            'Null search term should return empty list');
        System.assertEquals(0, CustomerVisitSharingHelper.searchAllContacts('').size(),
            'Blank search term should return empty list');
    }

    @IsTest
    static void searchAllContacts_tooShortReturnsEmpty() {
        System.assertEquals(0, CustomerVisitSharingHelper.searchAllContacts('A').size(),
            'Single character search term should return empty list');
    }

    @IsTest
    static void searchAllContacts_escapesSingleQuotes() {
        // Should not throw and should simply find nothing.
        Test.startTest();
        List<CustomerVisitFormController.ContactWrapper> results =
            CustomerVisitSharingHelper.searchAllContacts('O\'Brien');
        Test.stopTest();

        System.assertEquals(0, results.size(), 'Quote-containing term should be handled safely');
    }

    @IsTest
    static void reparentContact_movesContactToNewAccount() {
        Account newAcc = new Account(Name = 'Globex');
        insert newAcc;

        Contact c = [SELECT Id, AccountId FROM Contact WHERE FirstName = 'Alice' LIMIT 1];
        Id originalAccountId = c.AccountId;
        System.assertNotEquals(newAcc.Id, originalAccountId, 'Precondition: contact on a different account');

        Test.startTest();
        CustomerVisitSharingHelper.reparentContact(c.Id, newAcc.Id);
        Test.stopTest();

        Contact updated = [SELECT AccountId FROM Contact WHERE Id = :c.Id];
        System.assertEquals(newAcc.Id, updated.AccountId, 'Contact should be reparented to the new account');
    }
}