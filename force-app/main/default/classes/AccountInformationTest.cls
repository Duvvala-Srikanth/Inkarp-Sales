@isTest
private class AccountInformationTest {

    @TestSetup
    static void setup() {
        Case c = new Case(Status = 'New');
        insert c;
    }

    @isTest
    static void testValidCaseNumber() {
        Case c = [SELECT CaseNumber FROM Case LIMIT 1];

        Test.startTest();
        List<String> result = AccountInformation.getinfo(new List<String>{ c.CaseNumber });
        Test.stopTest();

        Assert.areEqual('New', result[0], 'Status should match the inserted case status');
    }

    @isTest
    static void testInvalidCaseNumber() {
        Test.startTest();
        List<String> result = AccountInformation.getinfo(new List<String>{ '00000000' });
        Test.stopTest();

        Assert.areEqual('case number is not valid', result[0], 'Should return invalid message for unknown case number');
    }
}