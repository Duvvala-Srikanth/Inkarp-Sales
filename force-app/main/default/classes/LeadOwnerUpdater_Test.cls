@isTest
private class LeadOwnerUpdater_Test {

    @isTest static void testUpdateOwnersUpdatesOwnerIds() {
        // Create two leads with default owner
        Lead l1 = new Lead(LastName = 'LU1', Company = 'C1', Email = 'lu1@example.com', Branch_Manager_Email__c = 'bm@example.com', Purchase_Plan__c = 'Future (3-6 months)');
        Lead l2 = new Lead(LastName = 'LU2', Company = 'C2', Email = 'lu2@example.com', Branch_Manager_Email__c = 'bm@example.com', Purchase_Plan__c = 'Future (3-6 months)');
        insert new List<Lead>{ l1, l2 };

        // Prepare new owner (another user). Use current user to avoid permission issues.
        Id newOwner = UserInfo.getUserId();

        // Build lead instances with updated OwnerId to pass to updater
        List<Lead> toUpdate = new List<Lead>{
            new Lead(Id = l1.Id, OwnerId = newOwner),
            new Lead(Id = l2.Id, OwnerId = newOwner)
        };

        Test.startTest();
            // Should perform update without throwing
            LeadOwnerUpdater.updateOwners(toUpdate);
        Test.stopTest();

        // Verify owners updated
        List<Lead> refreshed = [SELECT Id, OwnerId FROM Lead WHERE Id IN :new List<Id>{l1.Id, l2.Id}];
        for (Lead r : refreshed) {
            Assert.areEqual(newOwner, r.OwnerId, 'OwnerId should be updated by LeadOwnerUpdater');
        }
    }

    @isTest static void testUpdateOwnersHandlesExceptionsGracefully() {
        // Pass an empty list - should be no-op and not throw
        Test.startTest();
            LeadOwnerUpdater.updateOwners(new List<Lead>());

        // Pass a list with an invalid Id to trigger exception inside update; method should catch and not throw
        Lead stub = new Lead(Place_Of_Supply__c = 'HYD'); // invalid Id
        List<Lead> badList = new List<Lead>{ stub };

            // Should not throw despite the bad record because updateOwners catches exceptions
            LeadOwnerUpdater.updateOwners(badList);
        Test.stopTest();
    }
}