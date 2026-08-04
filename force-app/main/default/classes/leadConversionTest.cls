@isTest
public class leadConversionTest {

    private static String uniqueSuffix() {
        return String.valueOf(Datetime.now().getTime());
    }

    @isTest
    static void testConvertLead_CreatesNewAccountAndOpportunity() {
        Lead testLead = TestDataFactory.createLeadForConversion(uniqueSuffix());

        Test.startTest();
        Id convertedAccountId = leadConversion.convertLead(
            testLead.Id,
            'options',
            false,
            null,
            null,
            'Test Opp',
            null
        );
        Test.stopTest();

        Lead convertedLead = [
            SELECT Id, IsConverted, ConvertedAccountId, ConvertedContactId, ConvertedOpportunityId
            FROM Lead
            WHERE Id = :testLead.Id
        ];

        Assert.areEqual(true, convertedLead.IsConverted, 'Lead should be converted');
        Assert.areNotEqual(null, convertedLead.ConvertedContactId, 'Converted contact should be created');
        Assert.areNotEqual(null, convertedLead.ConvertedOpportunityId, 'Converted opportunity should be created');
        Assert.areEqual(convertedLead.ConvertedAccountId, convertedAccountId, 'Returned account Id should match lead conversion result');
    }

    @isTest
    static void testConvertLead_UsesExistingAccountAndCreatesTask() {
        Account accObj = TestDataFactory.createAccountWithGst('GST-' + uniqueSuffix());
        Lead testLead = TestDataFactory.createLeadForConversion(uniqueSuffix());
        Task t = TestDataFactory.buildFollowupTask();

        Test.startTest();
        Id convertedAccountId = leadConversion.convertLead(
            testLead.Id,
            null,
            true,
            accObj.Id,
            null,
            null,
            t
        );
        Test.stopTest();

        Lead convertedLead = [
            SELECT Id, IsConverted, ConvertedAccountId, ConvertedContactId, ConvertedOpportunityId
            FROM Lead
            WHERE Id = :testLead.Id
        ];

        Assert.areEqual(true, convertedLead.IsConverted, 'Lead should be converted');
        Assert.areEqual(accObj.Id, convertedAccountId, 'Existing account must be used');
        Assert.areEqual(null, convertedLead.ConvertedOpportunityId, 'Opportunity should not be created when doNotCreateOpportunity is true');

        Task insertedTask = [
            SELECT Id, WhoId, WhatId, Subject
            FROM Task
            WHERE WhoId = :convertedLead.ConvertedContactId
            LIMIT 1
        ];
        Assert.areEqual('Follow up', insertedTask.Subject, 'Task should be inserted from taskRec');
    }

    @isTest
    static void testLookupAndInfoMethods() {
        Account accObj = TestDataFactory.createAccountWithGst('GST-' + uniqueSuffix());
        Lead testLead = TestDataFactory.createLeadForConversion(uniqueSuffix());

        Lead leadInfo = leadConversion.getLeadInformation(testLead.Id);
        Account accountInfo = leadConversion.getAccountInformation(accObj.Id);
        List<leadConversion.SObJectResult> results = leadConversion.getResults('Account', 'Name', 'TDF Acc');

        Assert.areEqual(testLead.Id, leadInfo.Id, 'Lead info should return requested Lead');
        Assert.areEqual(accObj.Id, accountInfo.Id, 'Account info should return requested Account');
        Assert.isTrue(results.size() > 0, 'Account search should return at least one record');
    }

}