public with sharing class BranchPlaceOfSupplySelector {
    
    @TestVisible
    private static List<Branch_Place_of_Supply__mdt> testData;
    
    /**
     * Retrieve all Branch_Place_of_Supply__mdt rows.
     * Note: WITH USER_MODE/SECURITY_ENFORCED not applicable for Custom Metadata.
     */
    public static List<Branch_Place_of_Supply__mdt> getAll() {
        if (Test.isRunningTest() && testData != null) {
            return testData;
        }
        return [
            SELECT Id, BranchName__c, City__c, CompanyName__c, SalesManagerUserId__c
            FROM Branch_Place_of_Supply__mdt
        ];
    }
}