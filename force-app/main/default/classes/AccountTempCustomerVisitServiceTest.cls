@isTest
private class AccountTempCustomerVisitServiceTest {

    @isTest
    static void createsTempCustomerVisitForValidAccount() {
        Account accTestAccount = new Account(
            Name = 'Acme Corporation',
            BillingStreet = '123 Main Street',
            BillingCity = 'Hyderabad',
            Phone = '9876543210',
            Industry = 'Technology'
        );
        insert accTestAccount;

        Test.startTest();
        List<Temp_Customer_Visit__c> listCreatedVisits = AccountTempCustomerVisitService.createTempCustomerVisitsForNewAccounts(
            new List<Account>{ accTestAccount }
        );
        Test.stopTest();

        Assert.areEqual(1, listCreatedVisits.size(), 'Expected one temp customer visit record to be created.');
        Assert.areEqual('Acme Corporation', listCreatedVisits[0].Account_Name__c, 'Account name should be copied.');
        Assert.areEqual('123 Main Street', listCreatedVisits[0].AddressNew__Street__s, 'Street should be copied.');
        Assert.areEqual('Hyderabad', listCreatedVisits[0].AddressNew__City__s, 'City should be copied.');
        Assert.areEqual('9876543210', listCreatedVisits[0].Contact_Number__c, 'Phone should be copied.');
        Assert.areEqual('Technology', listCreatedVisits[0].Industry__c, 'Industry should be copied.');
        Assert.areEqual('Pending', listCreatedVisits[0].Status__c, 'Status should default to Pending.');
        Assert.areEqual(accTestAccount.Id, listCreatedVisits[0].Related_Account__c, 'Related Account should match source account.');
        Assert.areEqual(accTestAccount.OwnerId, listCreatedVisits[0].Sales_Manager__c, 'Sales Manager should be copied from Account Owner.');
        Assert.isNotNull(listCreatedVisits[0].Submitted_Date__c, 'Submitted date should be populated.');

        List<Temp_Customer_Visit__c> listPersistedVisits = [
            SELECT Id, Account_Name__c, Related_Account__c, Status__c
            FROM Temp_Customer_Visit__c
            WHERE Related_Account__c = :accTestAccount.Id
        ];
        Assert.areEqual(1, listPersistedVisits.size(), 'One temp customer visit should be inserted.');
        Assert.areEqual('Pending', listPersistedVisits[0].Status__c, 'Inserted record should have Pending status.');
    }

    @isTest
    static void returnsEmptyListForNullOrEmptyInput() {
        Test.startTest();
        List<Temp_Customer_Visit__c> listNullResult = AccountTempCustomerVisitService.createTempCustomerVisitsForNewAccounts(null);
        List<Temp_Customer_Visit__c> listEmptyResult = AccountTempCustomerVisitService.createTempCustomerVisitsForNewAccounts(new List<Account>());
        Test.stopTest();

        Assert.areEqual(0, listNullResult.size(), 'Null input should return an empty list.');
        Assert.areEqual(0, listEmptyResult.size(), 'Empty input should return an empty list.');
    }
}