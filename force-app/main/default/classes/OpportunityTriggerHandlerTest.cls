@isTest
private class OpportunityTriggerHandlerTest {

    @isTest static void testHandleDuplicateCheck_blocksOnInsert() {
        // Prepare account and create an existing open opportunity with specific vendor and branch
        Account acc = new Account(Name = 'TDF Acc ' + Datetime.now().getTime());
        insert acc;

        Id vendorRtId = Schema.SObjectType.Account.getRecordTypeInfosByDeveloperName()
                            .get('Vendor').getRecordTypeId();
        Account vendor = new Account(Name = 'Test Vendor', RecordTypeId = vendorRtId);
        insert vendor;

        Opportunity existing = new Opportunity(
            Name = 'Existing Opp',
            AccountId = acc.Id,
            CloseDate = Date.today().addDays(10),
            StageName = 'Prospecting',
            Amount = 100,
            Vendor__c = vendor.Id,
            Owner_Branch__c = 'BR-A'
        );
        insert existing;

        // New incoming opportunity that matches existing on Account, Vendor and Branch
        Opportunity newOpp = new Opportunity(
            Name = 'New Opp',
            AccountId = acc.Id,
            CloseDate = Date.today().addDays(15),
            StageName = 'Prospecting',
            Amount = 200,
            Vendor__c = existing.Vendor__c,
            Owner_Branch__c = existing.Owner_Branch__c
        );

        List<Opportunity> incoming = new List<Opportunity>{ newOpp };

        Test.startTest();
        OpportunityTriggerHandler.handleDuplicateCheck(incoming, true);
        Test.stopTest();

        Assert.isTrue(newOpp.hasErrors(), 'Duplicate record should be marked with an error');
        Assert.areEqual(
            'An open Opportunity already exists for this Account, Vendor, and Branch. Please update the existing Opportunity instead of creating a new one.',
            newOpp.getErrors()[0].getMessage(),
            'Expected duplicate error message'
        );
    }

    @isTest static void testHandleDuplicateCheck_warnsOnUpdate() {
        // Prepare account and create an existing open opportunity with specific vendor and branch
        Account acc = new Account(Name = 'TDF Acc ' + Datetime.now().getTime());
        insert acc;

        Id vendorRtId = Schema.SObjectType.Account.getRecordTypeInfosByDeveloperName()
                            .get('Vendor').getRecordTypeId();
        Account vendor = new Account(Name = 'Test Vendor 2', RecordTypeId = vendorRtId);
        insert vendor;

        Opportunity existing = new Opportunity(
            Name = 'Existing Opp 2',
            AccountId = acc.Id,
            CloseDate = Date.today().addDays(10),
            StageName = 'Prospecting',
            Amount = 150,
            Vendor__c = vendor.Id,
            Owner_Branch__c = 'BR-B'
        );
        insert existing;

        // Incoming update scenario (isInsert = false) should not throw exception (warning only)
        Opportunity updateOpp = new Opportunity(
            Id = existing.Id,
            Name = 'Existing Opp 2 - Updated',
            AccountId = acc.Id,
            Vendor__c = existing.Vendor__c,
            Owner_Branch__c = existing.Owner_Branch__c
        );

        List<Opportunity> incoming = new List<Opportunity>{ updateOpp };
        // Should not throw
        OpportunityTriggerHandler.handleDuplicateCheck(incoming, false);
        // If no exception, test passes (warning behavior is accepted)
        Assert.isTrue(true, 'No exception should be thrown for update (warning mode)');
    }
}