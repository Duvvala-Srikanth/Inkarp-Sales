@isTest
private class PricebookEntrySelector_Test {

    @isTest static void testSearchByPricebookAndGetByIds() {
        // Create product
        Product2 prod = new Product2(Name = 'PBE Prod A', ProductCode = 'PBE-A', IsActive = true);
        insert prod;

        // Ensure standard pricebook entry exists
        Id stdPbId = Test.getStandardPricebookId();
        PricebookEntry pbeStd = new PricebookEntry(
            Pricebook2Id = stdPbId,
            Product2Id = prod.Id,
            UnitPrice = 1,
            IsActive = true
        );
        insert pbeStd;

        // Create custom pricebook and PBE
        Pricebook2 pb = new Pricebook2(Name = 'PBE Selector PB', IsActive = true);
        insert pb;

        PricebookEntry pbe = new PricebookEntry(
            Pricebook2Id = pb.Id,
            Product2Id = prod.Id,
            UnitPrice = 99.99,
            IsActive = true
        );
        insert pbe;

        Test.startTest();
            List<PricebookEntry> found = PricebookEntrySelector.searchByPricebook(pb.Id, 'PBE Prod', 10, 1);
        Test.stopTest();

        Assert.areEqual(1, found.size(), 'Expected one matching PricebookEntry');
        Assert.areEqual(pbe.Id, found[0].Id, 'Returned PricebookEntry Id should match');

        // Test getByIds returns expected columns
        List<PricebookEntry> byIds = PricebookEntrySelector.getByIds(new Set<Id>{pbe.Id});
        Assert.areEqual(1, byIds.size());
        Assert.areEqual(pbe.Id, byIds[0].Id);
        Assert.areEqual(prod.Name, byIds[0].Product2.Name);
    }
}