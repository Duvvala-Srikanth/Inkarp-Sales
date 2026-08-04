@isTest
private class OpportunityServiceTest {
    @isTest static void testCreateSampleOpportunities() {
        // Execute
        Test.startTest();
        List<Opportunity> created = OpportunityService.createSampleOpportunities();
        Test.stopTest();

        // Verify method returned 3 records
        Assert.areEqual(3, created.size(), 'Should create 3 opportunities');

        // Verify records actually inserted in DB with expected values
        List<Opportunity> dbOpps = [SELECT Id, Name, StageName, Amount FROM Opportunity WHERE Id IN :created];
        Assert.areEqual(3, dbOpps.size(), '3 opportunities should be present in DB');

        // Basic field checks
        for (Opportunity o : dbOpps) {
            Assert.areEqual('Prospecting', o.StageName, 'StageName should be Prospecting');
            Assert.isTrue(o.Amount > 0, 'Amount should be greater than 0');
            Assert.isTrue(String.isNotBlank(o.Name), 'Name should be populated');
        }
    }
}