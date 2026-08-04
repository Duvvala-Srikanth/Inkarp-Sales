/**
 * Tests for LeadPrefillController.
 * Covers getPrefill (account-only, contact-only, both, null ids, field
 * precedence rules) and getRelatedContacts (with/without email+title, null).
 */
@IsTest
private class LeadPrefillControllerTest {

    @TestSetup
    static void setup() {
        Account acc = new Account(
            Name                     = 'Acme Labs',
            Phone                    = '0401112222',
            Website                  = 'www.acme.example',
            Industry                 = 'Pharmaceutical & Life Sciences',
            Sub_Industry__c          = 'Biotechnology',
            Place_of_Supply__c       = 'Hyderabad',
            Billing_GST__c           = '29ABCDE1234F1Z5',
            UnRegistered_Business__c = true,
            Purchase_Plan__c         = 'Just researching',
            Region__c                = 'North',
            Existing_Customer__c     = 'Yes',
            BillingStreet            = '1 Main St',
            BillingCity              = 'Hyderabad',
            BillingPostalCode        = '500001'
        );
        insert acc;

        // Contact with Designation__c + Department__c populated (precedence path).
        Contact withCustom = new Contact(
            Salutation     = 'Mr.',
            FirstName      = 'Alice',
            LastName       = 'Wonderland',
            Email          = 'alice@example.com',
            Phone          = '0411111111',
            MobilePhone    = '0422222222',
            Title          = 'Engineer',
            Department     = 'Standard Dept',
            Designation__c = 'Chief Engineer',
            Department__c  = 'Biotechnology',
            AccountId      = acc.Id
        );

        // Contact with only standard Title/Department (fallback path).
        Contact stdOnly = new Contact(
            FirstName  = 'Bob',
            LastName   = 'Builder',
            Title      = 'Manager',
            Department = 'Operations',
            AccountId  = acc.Id
        );

        // Contact with neither email nor title (getRelatedContacts description = '').
        Contact bare = new Contact(
            FirstName = 'Carol',
            LastName  = 'Bare',
            AccountId = acc.Id
        );

        insert new List<Contact>{ withCustom, stdOnly, bare };
    }

    private static Id accId() {
        return [SELECT Id FROM Account WHERE Name = 'Acme Labs' LIMIT 1].Id;
    }

    private static Id contactId(String firstName) {
        return [SELECT Id FROM Contact WHERE FirstName = :firstName LIMIT 1].Id;
    }

    @IsTest
    static void getPrefill_accountOnly() {
        Test.startTest();
        Map<String, Object> v = LeadPrefillController.getPrefill(accId(), null);
        Test.stopTest();

        System.assertEquals('Acme Labs', v.get('Company'));
        System.assertEquals('0401112222', v.get('Phone'));
        System.assertEquals('www.acme.example', v.get('Website'));
        System.assertEquals('Pharmaceutical & Life Sciences', v.get('Industry'));
        System.assertEquals('29ABCDE1234F1Z5', v.get('GST_No__c'),
            'Billing_GST__c maps to GST_No__c');
        System.assertEquals(true, v.get('UnRegistered_Business__c'),
            'Checkbox value put directly regardless of true/false');
        System.assertEquals('Yes', v.get('Existing_Customer__c'));
        System.assertEquals('North', v.get('Region__c'));
        System.assertEquals('1 Main St', v.get('Street'));
        System.assertEquals('Hyderabad', v.get('City'));
        System.assertEquals('500001', v.get('PostalCode'));
        // No contact supplied -> no contact-only keys.
        System.assertEquals(false, v.containsKey('LastName'));
    }

    @IsTest
    static void getPrefill_contactOnly_customFieldsTakePrecedence() {
        Test.startTest();
        Map<String, Object> v = LeadPrefillController.getPrefill(null, contactId('Alice'));
        Test.stopTest();

        System.assertEquals('Mr.', v.get('Salutation'));
        System.assertEquals('Alice', v.get('FirstName'));
        System.assertEquals('Wonderland', v.get('LastName'));
        System.assertEquals('alice@example.com', v.get('Email'));
        System.assertEquals('0411111111', v.get('Phone'));
        System.assertEquals('0422222222', v.get('MobilePhone'));
        System.assertEquals('Engineer', v.get('Title'));
        System.assertEquals('Chief Engineer', v.get('Job_Title__c'),
            'Designation__c takes precedence over Title for Job_Title__c');
        System.assertEquals('Biotechnology', v.get('Department__c'),
            'Department__c takes precedence over standard Department');
        // No account supplied -> no account-only keys.
        System.assertEquals(false, v.containsKey('Company'));
    }

    @IsTest
    static void getPrefill_contactOnly_fallsBackToStandardFields() {
        Test.startTest();
        Map<String, Object> v = LeadPrefillController.getPrefill(null, contactId('Bob'));
        Test.stopTest();

        System.assertEquals('Manager', v.get('Job_Title__c'),
            'Falls back to Title when Designation__c is blank');
        System.assertEquals('Operations', v.get('Department__c'),
            'Falls back to Department when Department__c is blank');
    }

    @IsTest
    static void getPrefill_bothIds_contactPhoneOverridesAccountPhone() {
        Test.startTest();
        Map<String, Object> v = LeadPrefillController.getPrefill(accId(), contactId('Alice'));
        Test.stopTest();

        System.assertEquals('Acme Labs', v.get('Company'), 'Account fields present');
        System.assertEquals('0411111111', v.get('Phone'),
            'Contact phone overrides account phone when both provided');
        System.assertEquals('Wonderland', v.get('LastName'), 'Contact fields present');
    }

    @IsTest
    static void getPrefill_nullIds_returnsEmpty() {
        System.assertEquals(0, LeadPrefillController.getPrefill(null, null).size(),
            'Both ids null should return an empty map');
    }

    @IsTest
    static void getRelatedContacts_buildsLabelsAndDescriptions() {
        Test.startTest();
        List<Map<String, Object>> rows = LeadPrefillController.getRelatedContacts(accId());
        Test.stopTest();

        System.assertEquals(3, rows.size(), 'All three account contacts returned');

        Map<Id, Map<String, Object>> byId = new Map<Id, Map<String, Object>>();
        for (Map<String, Object> r : rows) {
            byId.put((Id) r.get('value'), r);
        }

        Map<String, Object> alice = byId.get(contactId('Alice'));
        System.assert(((String) alice.get('label')).contains('Wonderland'),
            'Label should be the contact Name');
        System.assertEquals('alice@example.com • Engineer', alice.get('description'),
            'Email and Title combined with bullet separator');

        Map<String, Object> carol = byId.get(contactId('Carol'));
        System.assertEquals('', carol.get('description'),
            'No email or title yields an empty description');
    }

    @IsTest
    static void getRelatedContacts_nullAccount_returnsEmpty() {
        System.assertEquals(0, LeadPrefillController.getRelatedContacts(null).size(),
            'Null accountId should return an empty list');
    }
}