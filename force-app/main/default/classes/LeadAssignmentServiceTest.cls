@isTest
private class LeadAssignmentServiceTest {

    // Simple mock provider returning in-memory custom metadata records
    private class MockCmtProvider implements CmtProvider {
        private List<Branch_Place_of_Supply__mdt> listCmt;
        MockCmtProvider(List<Branch_Place_of_Supply__mdt> listCmt) {
            this.listCmt = listCmt;
        }
        public List<Branch_Place_of_Supply__mdt> getAllCmt() {
            return listCmt;
        }
    }

    // Helper to create a test Lead (minimal required fields)
    private static Lead createLead(String company, String placeOfSupply, String leadSource) {
        Lead ld = new Lead(
            LastName = 'Test',
            Company = company == null ? 'TestCo' : company,
            Place_of_Supply__c = placeOfSupply,
            LeadSource = leadSource,
            Email = 'test.lead@inkarp.test.com'
        );
        insert ld;
        return ld;
    }

    @isTest static void testEmailLeadAssignedToCentralQueue_onBeforeInsert() {
        Id fakeQueueId = (Id) '00G000000000000AAA';
        LeadAssignmentService.setCentralQueueIdForTest(fakeQueueId);

        Lead newLd = new Lead(LastName='EmailLead', Company='Comp', LeadSource='Email');

        Test.startTest();
            LeadAssignmentService.assignOwners(new List<Lead>{ newLd }, null, true, false);
        Test.stopTest();

        Assert.areEqual(fakeQueueId, newLd.OwnerId, 'Email leads should be assigned to central queue on insert');
        Assert.areEqual(true, newLd.Already_Owner_Assigned__c, 'Already_Owner_Assigned__c should be set for Email leads');

        LeadAssignmentService.clearCentralQueueIdOverride();
    }

    @isTest static void testWebsiteCompanySubstringMatchesSalesManager() {
        Branch_Place_of_Supply__mdt md = new Branch_Place_of_Supply__mdt();
        md.CompanyName__c = 'acme';
        md.SalesManagerUserId__c = UserInfo.getUserId();
        List<Branch_Place_of_Supply__mdt> cmtList = new List<Branch_Place_of_Supply__mdt>{ md };
        LeadAssignmentService.setCmtProvider(new MockCmtProvider(cmtList));

        Lead newLd = new Lead(LastName='CompLead', Company='Acme Corporation', Place_of_Supply__c='Hyderabad', LeadSource='Website');

        Test.startTest();
            LeadAssignmentService.assignOwners(new List<Lead>{ newLd }, null, true, false);
        Test.stopTest();

        Assert.areEqual(UserInfo.getUserId(), newLd.OwnerId, 'Company substring match should assign SalesManager user');

        LeadAssignmentService.clearCmtProvider();
    }

    @isTest static void testWebsiteCityMatchesSalesManager() {
        Branch_Place_of_Supply__mdt md = new Branch_Place_of_Supply__mdt();
        md.City__c = 'Hyderabad';
        md.SalesManagerUserId__c = UserInfo.getUserId();
        LeadAssignmentService.setCmtProvider(new MockCmtProvider(new List<Branch_Place_of_Supply__mdt>{ md }));

        Lead newLd = new Lead(LastName='CityLead', Company='OtherCo', Place_of_Supply__c='Hyderabad', LeadSource='Website');

        Test.startTest();
            LeadAssignmentService.assignOwners(new List<Lead>{ newLd }, null, true, false);
        Test.stopTest();

        Assert.areEqual(UserInfo.getUserId(), newLd.OwnerId, 'City match should assign SalesManager user');
        LeadAssignmentService.clearCmtProvider();
    }

    @isTest static void testFallbackToCentralQueueWhenNoMatch() {
        LeadAssignmentService.setCmtProvider(new MockCmtProvider(new List<Branch_Place_of_Supply__mdt>()));
        Id fakeQueueId = (Id) '00G000000000000BBB';
        LeadAssignmentService.setCentralQueueIdForTest(fakeQueueId);

        Lead newLd = new Lead(LastName='FallbackLead', Company='X', Place_of_Supply__c='UnknownCity', LeadSource='Website');

        Test.startTest();
            LeadAssignmentService.assignOwners(new List<Lead>{ newLd }, null, true, false);
        Test.stopTest();

        Assert.areEqual(fakeQueueId, newLd.OwnerId, 'When no CMT matches, assignment should fallback to central queue');

        LeadAssignmentService.clearCmtProvider();
        LeadAssignmentService.clearCentralQueueIdOverride();
    }

    @isTest static void testMarkOwnersAssignedUpdatesFlag() {
        Lead ld = createLead('X','Hyderabad','Website');
        ld = [SELECT Id, Already_Owner_Assigned__c FROM Lead WHERE Id = :ld.Id];
        if (ld.Already_Owner_Assigned__c == null) {
            ld.Already_Owner_Assigned__c = false;
        }

        Test.startTest();
            LeadAssignmentService.markOwnersAssigned(new List<Lead>{ ld });
        Test.stopTest();

        Lead updated = [SELECT Already_Owner_Assigned__c FROM Lead WHERE Id = :ld.Id];
        Assert.areEqual(true, updated.Already_Owner_Assigned__c, 'markOwnersAssigned should set Already_Owner_Assigned__c to true');
    }

    @isTest static void testBeforeUpdate_systemStompedOwnerTriggersReroute() {
        Branch_Place_of_Supply__mdt md = new Branch_Place_of_Supply__mdt();
        md.City__c = 'Hyderabad';
        md.SalesManagerUserId__c = UserInfo.getUserId();
        LeadAssignmentService.setCmtProvider(new MockCmtProvider(new List<Branch_Place_of_Supply__mdt>{ md }));

        Lead existing = createLead('ABC','Hyderabad','Website');
        Lead oldLd = existing.clone(true,true,false,false);
        oldLd.OwnerId = (Id) '005000000000000AAA';
        oldLd.Already_Owner_Assigned__c = false;

        Lead newLd = existing.clone(true,true,false,false);
        newLd.OwnerId = (Id) '005000000000000BBB';

        Map<Id, Lead> oldMap = new Map<Id, Lead>{ existing.Id => oldLd };

        Test.startTest();
            LeadAssignmentService.assignOwners(new List<Lead>{ newLd }, oldMap, false, true);
        Test.stopTest();

        Assert.areEqual(UserInfo.getUserId(), newLd.OwnerId, 'System-stomped owner should be rerouted to SalesManager user');

        LeadAssignmentService.clearCmtProvider();
    }
}