@isTest
private class Product2Selector_Test {

    @isTest static void testSearchByPricebookReturnsProductWithPBE() {
        // Create product
        Product2 prod = new Product2(Name = 'Prod Selector X', ProductCode = 'PSX', IsActive = true);
        insert prod;

        // Ensure standard entry exists
        Id stdPbId = Test.getStandardPricebookId();
        PricebookEntry pbeStd = new PricebookEntry(
            Pricebook2Id = stdPbId,
            Product2Id = prod.Id,
            UnitPrice = 1,
            IsActive = true
        );
        insert pbeStd;

        // Create custom pricebook and pricebookentry for that pricebook
        Pricebook2 pb = new Pricebook2(Name = 'Product2 Selector PB', IsActive = true);
        insert pb;

        PricebookEntry pbe = new PricebookEntry(
            Pricebook2Id = pb.Id,
            Product2Id = prod.Id,
            UnitPrice = 55.5,
            IsActive = true
        );
        insert pbe;

        Test.startTest();
            List<Product2> prods = Product2Selector.searchByPricebook(pb.Id, 'Prod Selector', 10, 1, null, null);
        Test.stopTest();

        Assert.areEqual(1, prods.size(), 'Expected one product returned');
        Product2 returned = prods[0];
        // Child relationship PricebookEntries should contain at least the single PBE for this pricebook
        Assert.isTrue(returned.PricebookEntries != null && returned.PricebookEntries.size() > 0, 'Expected Product2 to include PricebookEntries');
        Assert.areEqual(pbe.UnitPrice, returned.PricebookEntries[0].UnitPrice, 'UnitPrice should match inserted PBE');
    }
}