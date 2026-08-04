@isTest
private class BranchPlaceOfSupplySelector_Test {

    @isTest static void testGetAllReturnsList() {
        // Branch_Place_of_Supply__mdt is metadata; querying it in tests is allowed.
        Test.startTest();
            List<Branch_Place_of_Supply__mdt> listMdt = BranchPlaceOfSupplySelector.getAll();
        Test.stopTest();

        Assert.areNotEqual(null, listMdt, 'getAll should not return null');

        // If any metadata rows exist in the org, verify we can access key fields
        if (!listMdt.isEmpty()) {
            Branch_Place_of_Supply__mdt first = listMdt[0];
            // Fields are optional — just assert access does not throw and types are valid
            Assert.areNotEqual(null, first.Id, 'Metadata Id should be present');
            // BranchName__c or City__c may be null depending on metadata row, so avoid strict asserts
        }
    }
}