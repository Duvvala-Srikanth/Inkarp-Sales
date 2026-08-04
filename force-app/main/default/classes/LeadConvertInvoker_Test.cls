@isTest
private class LeadConvertInvoker_Test {

    @isTest static void testInvocableConvertUsesExistingAccount() {
        // Create existing Account
        Account existing = new Account(Name = 'Invoker Existing Acc');
        insert existing;

        Test.startTest();
        Lead ld = new Lead(LastName = 'ConvLead', Company = 'ConvCo',
                           UnRegistered_Business__c = false, OwnerId = UserInfo.getUserId(),
                           Status = 'New',
                           Conversion_Approval_Status__c = 'Approved',
                           Email = 'conv.lead@inkarp.test.com',
                           Purchase_Plan__c = 'Future (3-6 months)');
        insert ld;

        // Prepare invocable input
        LeadConvertInvoker.Input inObj = new LeadConvertInvoker.Input();
        inObj.leadId = ld.Id;
        inObj.accountId = existing.Id;

        List<LeadConvertInvoker.Input> inputs = new List<LeadConvertInvoker.Input>{ inObj };
        try {
            List<LeadConvertInvoker.Output> outs = LeadConvertInvoker.convert(inputs);
            Assert.isNotNull(outs, 'Output list should not be null');
            Assert.areEqual(1, outs.size(), 'Should return one output for one input');
            Assert.areEqual(existing.Id, outs[0].accountId, 'Returned accountId should match provided existing account');
    
            // Verify Lead got converted
            Lead after = [SELECT Id, IsConverted, ConvertedAccountId FROM Lead WHERE Id = :ld.Id LIMIT 1];
            Assert.isTrue(after.IsConverted, 'Lead should be converted by invoker');
            Assert.areEqual(existing.Id, after.ConvertedAccountId, 'ConvertedAccountId should match the provided account');
        } catch (Exception e) {
            System.debug('Exception during invocable convert: ' + e.getMessage());
            throw e; // rethrow to fail the test
        }
        Test.stopTest();
    }
}