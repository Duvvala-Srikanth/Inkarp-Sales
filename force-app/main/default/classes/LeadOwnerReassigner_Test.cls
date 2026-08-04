@isTest
private class LeadOwnerReassigner_Test {

    private static Branch_Place_of_Supply__mdt createMockCMT(String city, String company, Id userId) {
        Branch_Place_of_Supply__mdt cmt = new Branch_Place_of_Supply__mdt();
        cmt.City__c = city;
        cmt.CompanyName__c = company;
        cmt.SalesManagerUserId__c = (String)userId;
        return cmt;
    }

    @isTest static void testReassignWithCityMapping() {
        // Create test users
        Profile p = [SELECT Id FROM Profile WHERE Name = 'System Administrator' LIMIT 1];
        User testUser = new User(
            Alias = 'tuser',
            Email = 'testuser@example.com',
            EmailEncodingKey = 'UTF-8',
            LastName = 'TestUser',
            LanguageLocaleKey = 'en_US',
            LocaleSidKey = 'en_US',
            ProfileId = p.Id,
            TimeZoneSidKey = 'America/Los_Angeles',
            UserName = 'testuser' + System.currentTimeMillis() + '@example.com'
        );
        User mappedUser = new User(
            Alias = 'muser',
            Email = 'mappeduser@example.com',
            EmailEncodingKey = 'UTF-8',
            LastName = 'MappedUser',
            LanguageLocaleKey = 'en_US',
            LocaleSidKey = 'en_US',
            ProfileId = p.Id,
            TimeZoneSidKey = 'America/Los_Angeles',
            UserName = 'mappeduser' + System.currentTimeMillis() + '@example.com'
        );
        insert new List<User>{ testUser, mappedUser };

        // Set up mock CMT data for Hyderabad city
        BranchPlaceOfSupplySelector.testData = new List<Branch_Place_of_Supply__mdt>{
            createMockCMT('Hyderabad', null, mappedUser.Id)
        };

        // Create a lead with Website source and Hyderabad city
        Lead ld = new Lead(
            LastName = 'WebLead',
            Company = 'TestCompany',
            LeadSource = 'Website',
            Place_of_Supply__c = 'Hyderabad',
            OwnerId = testUser.Id,
            Email = 'weblead@example.com',
            Branch_Manager_Email__c = 'bm@example.com'
        );
        insert ld;

        // Call reassign with the lead list
        Test.startTest();
            LeadOwnerReassigner.reassign(new List<Lead>{ new Lead(Id = ld.Id, OwnerId = testUser.Id) });
        Test.stopTest();

        // Reload and assert owner changed to mapped user
        Lead after = [SELECT OwnerId FROM Lead WHERE Id = :ld.Id];
        Assert.areEqual(mappedUser.Id, after.OwnerId, 'Owner should be reassigned to mapped user for Hyderabad');
    }

    @isTest static void testReassignWithCompanyMapping() {
        // Create test users
        Profile p = [SELECT Id FROM Profile WHERE Name = 'System Administrator' LIMIT 1];
        User testUser = new User(
            Alias = 'tuser2',
            Email = 'testuser2@example.com',
            EmailEncodingKey = 'UTF-8',
            LastName = 'TestUser2',
            LanguageLocaleKey = 'en_US',
            LocaleSidKey = 'en_US',
            ProfileId = p.Id,
            TimeZoneSidKey = 'America/Los_Angeles',
            UserName = 'testuser2' + System.currentTimeMillis() + '@example.com'
        );
        User companyMappedUser = new User(
            Alias = 'cuser',
            Email = 'companyuser@example.com',
            EmailEncodingKey = 'UTF-8',
            LastName = 'CompanyUser',
            LanguageLocaleKey = 'en_US',
            LocaleSidKey = 'en_US',
            ProfileId = p.Id,
            TimeZoneSidKey = 'America/Los_Angeles',
            UserName = 'companyuser' + System.currentTimeMillis() + '@example.com'
        );
        insert new List<User>{ testUser, companyMappedUser };

        // Set up mock CMT data with company match taking precedence
        BranchPlaceOfSupplySelector.testData = new List<Branch_Place_of_Supply__mdt>{
            createMockCMT(null, 'acme', companyMappedUser.Id)
        };

        // Create a lead with Website source and company containing 'acme'
        Lead ld = new Lead(
            LastName = 'WebLead',
            Company = 'Acme Corporation',
            LeadSource = 'Website',
            Place_of_Supply__c = 'Mumbai',
            OwnerId = testUser.Id,
            Email = 'weblead2@example.com',
            Branch_Manager_Email__c = 'bm@example.com'
        );
        insert ld;

        // Call reassign with the lead list
        Test.startTest();
            LeadOwnerReassigner.reassign(new List<Lead>{ new Lead(Id = ld.Id, OwnerId = testUser.Id) });
        Test.stopTest();

        // Reload and assert owner changed to company mapped user
        Lead after = [SELECT OwnerId FROM Lead WHERE Id = :ld.Id];
        Assert.areEqual(companyMappedUser.Id, after.OwnerId, 'Owner should be reassigned based on company match');
    }

    @isTest static void testReassignSkipsNonWebsiteLeads() {
        // Create test user
        Profile p = [SELECT Id FROM Profile WHERE Name = 'System Administrator' LIMIT 1];
        User testUser = new User(
            Alias = 'tuser3',
            Email = 'testuser3@example.com',
            EmailEncodingKey = 'UTF-8',
            LastName = 'TestUser3',
            LanguageLocaleKey = 'en_US',
            LocaleSidKey = 'en_US',
            ProfileId = p.Id,
            TimeZoneSidKey = 'America/Los_Angeles',
            UserName = 'testuser3' + System.currentTimeMillis() + '@example.com'
        );
        insert testUser;

        // Set up mock CMT data (will be ignored due to LeadSource)
        BranchPlaceOfSupplySelector.testData = new List<Branch_Place_of_Supply__mdt>();

        Lead ld = new Lead(
            LastName = 'ManualLead',
            Company = 'Comp',
            LeadSource = 'Phone',
            Place_of_Supply__c = 'Hyderabad',
            OwnerId = testUser.Id,
            Email = 'manuallead@example.com',
            Branch_Manager_Email__c = 'bm@example.com',
            Purchase_Plan__c = 'Future (3-6 months)'
        );
        insert ld;

        Test.startTest();
            LeadOwnerReassigner.reassign(new List<Lead>{ new Lead(Id = ld.Id, OwnerId = testUser.Id) });
        Test.stopTest();

        Lead after = [SELECT OwnerId FROM Lead WHERE Id = :ld.Id];
        Assert.areEqual(testUser.Id, after.OwnerId, 'Owner should remain unchanged for non-Website LeadSource');
    }
}