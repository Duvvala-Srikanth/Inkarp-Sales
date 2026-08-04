@isTest
private class LeadDuplicateCheckerControllerTest {
    private static final String JIOTECH_VENDORS_JSON =
        '[{"vendorAccountId":"001e10000041rGDAAY","vendorName":"JioTech","productNames":["Iphone"]}]';
    private static final String OTHER_VENDORS_JSON =
        '[{"vendorAccountId":"001e10000041rGDAAZ","vendorName":"OtherTech","productNames":["Iphone"]}]';

    @isTest
    static void allowsUniqueLeadData() {
        Lead existingLead = new Lead(
            FirstName = 'John',
            LastName = 'Smith',
            Company = 'Acme',
            Email = 'john.smith@example.com',
            Purchase_Plan__c = 'Future (3-6 months)'
        );
        applyRelatedVendors(existingLead, JIOTECH_VENDORS_JSON);
        insert existingLead;

        Test.startTest();
        LeadDuplicateCheckerController.DuplicateCheckResult result =
            LeadDuplicateCheckerController.validateLeadDuplicate(
                null,
                'Jane',
                'Smith',
                'jane.smith@example.com',
                '9999999999',
                null,
                JIOTECH_VENDORS_JSON
            );
        Test.stopTest();
        System.assertEquals(false, result.isDuplicate);
    }

    @isTest
    static void returnsDuplicateForNameAndEmail() {
        Lead existingLead = new Lead(
            FirstName = 'John',
            LastName = 'Smith',
            Company = 'Acme',
            Email = 'john.smith@example.com',
            Purchase_Plan__c = 'Future (3-6 months)'
        );
        applyRelatedVendors(existingLead, JIOTECH_VENDORS_JSON);
        insert existingLead;

        Test.startTest();
        LeadDuplicateCheckerController.DuplicateCheckResult result =
            LeadDuplicateCheckerController.validateLeadDuplicate(
                null,
                'John',
                'Smith',
                'JOHN.SMITH@example.com',
                null,
                null,
                JIOTECH_VENDORS_JSON
            );
        Test.stopTest();

        System.assertEquals(true, result.isDuplicate);
        System.assertEquals('John Smith', result.duplicateLeadName);
        System.assertNotEquals(null, result.duplicateLeadId);
    }

    @isTest
    static void returnsDuplicateForNameAndPhone() {
        Lead existingLead = new Lead(
            FirstName = 'John',
            LastName = 'Smith',
            Company = 'Acme',
            Email = 'john.smith@example.com',
            MobilePhone = '9876543210',
            Purchase_Plan__c = 'Future (3-6 months)'
        );
        applyRelatedVendors(existingLead, JIOTECH_VENDORS_JSON);
        insert existingLead;

        Test.startTest();
        LeadDuplicateCheckerController.DuplicateCheckResult result =
            LeadDuplicateCheckerController.validateLeadDuplicate(
                null,
                'John',
                'Smith',
                null,
                '98765 43210',
                null,
                JIOTECH_VENDORS_JSON
            );
        Test.stopTest();

        System.assertEquals(true, result.isDuplicate);
        System.assertNotEquals(null, result.duplicateLeadId);
    }

    @isTest
    static void allowsSameNameAndEmailWhenRelatedVendorsDiffer() {
        Lead existingLead = new Lead(
            FirstName = 'John',
            LastName = 'Smith',
            Company = 'Acme',
            Email = 'john.smith@example.com',
            MobilePhone = '9876543210',
            Purchase_Plan__c = 'Immediately (within a week)'
        );
        applyRelatedVendors(existingLead, JIOTECH_VENDORS_JSON);
        insert existingLead;

        Test.startTest();
        LeadDuplicateCheckerController.DuplicateCheckResult result =
            LeadDuplicateCheckerController.validateLeadDuplicate(
                null,
                'John',
                'Smith',
                'john.smith@example.com',
                null,
                '9876543210',
                OTHER_VENDORS_JSON
            );
        Test.stopTest();

        System.assertEquals(false, result.isDuplicate);
    }

    @isTest
    static void skipsCurrentRecordDuringEdit() {
        Lead existingLead = new Lead(
            FirstName = 'John',
            LastName = 'Smith',
            Company = 'Acme',
            Email = 'john.smith@example.com',
            MobilePhone = '9876543210',
            Purchase_Plan__c = 'Future (3-6 months)'
        );
        applyRelatedVendors(existingLead, JIOTECH_VENDORS_JSON);
        insert existingLead;

        Test.startTest();
        LeadDuplicateCheckerController.DuplicateCheckResult result =
            LeadDuplicateCheckerController.validateLeadDuplicate(
            existingLead.Id,
            'John',
            'Smith',
            'john.smith@example.com',
            null,
            '9876543210',
            JIOTECH_VENDORS_JSON
        );
        Test.stopTest();
        System.assertEquals(false, result.isDuplicate);
    }

    @isTest
    static void returnsOpportunityDuplicateForConvertedLeadMatch() {
        Account customerAccount = new Account(Name = 'Converted Customer');
        insert customerAccount;

        Account vendorAccount = new Account(Name = 'JioTech Vendor');
        insert vendorAccount;

        // Create contact directly — org validation rule blocks programmatic lead conversion
        Contact primaryContact = new Contact(
            FirstName = 'John',
            LastName = 'Smith',
            Email = 'john.smith@example.com',
            MobilePhone = '9876543210',
            AccountId = customerAccount.Id
        );
        insert primaryContact;

        String vendorsJson =
            '[{"vendorAccountId":"' + vendorAccount.Id + '","vendorName":"JioTech","productNames":["Iphone"]}]';

        Opportunity existingOpportunity = new Opportunity(
            Name = 'Converted Lead Opportunity',
            AccountId = customerAccount.Id,
            StageName = 'Prospecting',
            CloseDate = Date.today().addDays(30)
        );
        applyRelatedVendors(existingOpportunity, vendorsJson);
        insert existingOpportunity;

        insert new OpportunityContactRole(
            OpportunityId = existingOpportunity.Id,
            ContactId = primaryContact.Id,
            Role = 'Decision Maker',
            IsPrimary = true
        );

        Test.startTest();
        LeadDuplicateCheckerController.DuplicateCheckResult result =
            LeadDuplicateCheckerController.validateLeadDuplicate(
                null,
                'John',
                'Smith',
                'john.smith@example.com',
                null,
                '9876543210',
                vendorsJson
            );
        Test.stopTest();

        System.assertEquals(true, result.isDuplicate);
        System.assertEquals('Opportunity', result.duplicateObjectApiName);
        System.assertEquals(existingOpportunity.Id, result.duplicateRecordId);
        System.assertEquals('Converted Lead Opportunity', result.duplicateRecordName);
        System.assertEquals(null, result.duplicateLeadId);
    }

    @isTest
    static void allowsOpportunityWhenRelatedVendorsDiffer() {
        Account customerAccount = new Account(Name = 'Different Vendor Customer');
        insert customerAccount;

        Account vendorAccount = new Account(Name = 'JioTech Vendor');
        insert vendorAccount;

        Contact primaryContact = new Contact(
            FirstName = 'John',
            LastName = 'Smith',
            Email = 'john.smith@example.com',
            MobilePhone = '9876543210',
            AccountId = customerAccount.Id
        );
        insert primaryContact;

        Opportunity existingOpportunity = new Opportunity(
            Name = 'Different Vendor Opportunity',
            AccountId = customerAccount.Id,
            StageName = 'Prospecting',
            CloseDate = Date.today().addDays(30)
        );
        String vendorsJson =
            '[{"vendorAccountId":"' + vendorAccount.Id + '","vendorName":"JioTech","productNames":["Iphone"]}]';
        applyRelatedVendors(existingOpportunity, vendorsJson);
        insert existingOpportunity;

        insert new OpportunityContactRole(
            OpportunityId = existingOpportunity.Id,
            ContactId = primaryContact.Id,
            Role = 'Decision Maker',
            IsPrimary = true
        );

        Test.startTest();
        LeadDuplicateCheckerController.DuplicateCheckResult result =
            LeadDuplicateCheckerController.validateLeadDuplicate(
                null,
                'John',
                'Smith',
                'john.smith@example.com',
                null,
                '9876543210',
                OTHER_VENDORS_JSON
            );
        Test.stopTest();

        System.assertEquals(false, result.isDuplicate);
    }

    @isTest
    static void returnsDuplicateWhenLeadUsesRelatedVendorChildrenFallback() {
        RecordType vendorRT = [SELECT Id FROM RecordType WHERE SObjectType = 'Account' AND Name = 'Vendor' LIMIT 1];
        // Product_Owner__c required so the "RV Send Mail to Product Owner" process has a recipient
        Account vendorAccount = new Account(
            Name = 'JioTech Vendor',
            RecordTypeId = vendorRT.Id,
            Product_Owner__c = UserInfo.getUserId()
        );
        insert vendorAccount;

        Lead existingLead = new Lead(
            FirstName = 'John',
            LastName = 'Smith',
            Company = 'Acme',
            Email = 'john.smith@example.com',
            MobilePhone = '9876543210',
            Purchase_Plan__c = 'Future (3-6 months)'
        );
        insert existingLead;

        insert new Related_Vendor__c(
            Lead__c = existingLead.Id,
            Account__c = vendorAccount.Id,
            Products_of_Interest__c = 'Iphone'
        );

        String vendorsJson =
            '[{"vendorAccountId":"' + vendorAccount.Id + '","vendorName":"JioTech Vendor","productNames":["Iphone"]}]';

        Test.startTest();
        LeadDuplicateCheckerController.DuplicateCheckResult result =
            LeadDuplicateCheckerController.validateLeadDuplicate(
                null,
                'John',
                'Smith',
                'john.smith@example.com',
                null,
                '9876543210',
                vendorsJson
            );
        Test.stopTest();

        System.assertEquals(true, result.isDuplicate);
        System.assertEquals('Lead', result.duplicateObjectApiName);
        System.assertEquals(existingLead.Id, result.duplicateRecordId);
    }

    private static void applyRelatedVendors(Lead leadRecord, String relatedVendorsJson) {
        if (Schema.SObjectType.Lead.fields.getMap().containsKey('Related_Vendors__c')) {
            leadRecord.put('Related_Vendors__c', relatedVendorsJson);
        }
    }

    private static void applyRelatedVendors(Opportunity opportunityRecord, String relatedVendorsJson) {
        if (Schema.SObjectType.Opportunity.fields.getMap().containsKey('Related_Vendors__c')) {
            opportunityRecord.put('Related_Vendors__c', relatedVendorsJson);
        }
    }
}