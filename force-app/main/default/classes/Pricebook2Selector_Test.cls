@isTest
private class Pricebook2Selector_Test {

    @isTest static void testGetActiveIncludesCreatedPricebook() {
        // Create an active custom Pricebook
        Pricebook2 pb = new Pricebook2(Name = 'PB Test - Selector', IsActive = true);
        insert pb;

        Test.startTest();
            List<Pricebook2> results = Pricebook2Selector.getActive();
        Test.stopTest();

        // Ensure our created pricebook appears in results
        Set<Id> ids = new Set<Id>();
        for (Pricebook2 p : results) ids.add(p.Id);
        Assert.isTrue(ids.contains(pb.Id), 'Active Pricebook should be returned by selector');
    }
}