@IsTest
private class LeadOwnerLookupControllerTest {

    @TestSetup
    static void createTestData() {
        Profile stdProfile = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];

        User testUser = new User(
            Alias = 'lowner',
            Email = 'lowner@example.com',
            EmailEncodingKey = 'UTF-8',
            LastName = 'Lead',
            LanguageLocaleKey = 'en_US',
            LocaleSidKey = 'en_US',
            TimeZoneSidKey = 'Asia/Kolkata',
            ProfileId = stdProfile.Id,
            UserName = 'lowner.' + System.currentTimeMillis() + '@example.com'
        );
        insert testUser;

        Group testQueue = new Group(
            Name = 'Lead Support Queue',
            Type = 'Queue'
        );
        insert testQueue;

        insert new QueueSobject(
            QueueId = testQueue.Id,
            SobjectType = 'Lead'
        );
    }

    @IsTest
    static void testSearchUsersAndQueues_returnsUserAndQueue() {
        Test.startTest();
        List<LeadOwnerLookupController.OwnerResult> results = LeadOwnerLookupController.searchUsersAndQueues('Lead');
        Test.stopTest();

        System.assertNotEquals(null, results, 'Results should not be null');
        System.assert(results.size() > 0, 'Expected at least one result');

        Boolean hasUser = false;
        Boolean hasQueue = false;

        for (LeadOwnerLookupController.OwnerResult resultItem : results) {
            if (resultItem.type == 'User') {
                hasUser = true;
            }
            if (resultItem.type == 'Queue') {
                hasQueue = true;
            }
        }

        System.assert(hasUser, 'Expected a user result');
        System.assert(hasQueue, 'Expected a queue result');
    }

    @IsTest
    static void testSearchUsersAndQueues_returnsEmptyForShortTerm() {
        Test.startTest();
        List<LeadOwnerLookupController.OwnerResult> results = LeadOwnerLookupController.searchUsersAndQueues('L');
        Test.stopTest();

        System.assertEquals(0, results.size(), 'Short search term should return no results');
    }

    @IsTest
    static void testGetOwnerName_returnsUserAndQueueNames() {
        User testUser = [SELECT Id, Name FROM User WHERE Alias = 'lowner' LIMIT 1];
        Group testQueue = [SELECT Id, Name FROM Group WHERE Name = 'Lead Support Queue' LIMIT 1];

        Test.startTest();
        String userName = LeadOwnerLookupController.getOwnerName(testUser.Id);
        String queueName = LeadOwnerLookupController.getOwnerName(testQueue.Id);
        Test.stopTest();

        System.assertEquals(testUser.Name, userName, 'User name should be returned');
        System.assertEquals(testQueue.Name, queueName, 'Queue name should be returned');
    }

    @IsTest
    static void testGetOwnerName_returnsNullForInvalidId() {
        Test.startTest();
        String ownerName = LeadOwnerLookupController.getOwnerName('001000000000001AAA');
        Test.stopTest();

        System.assertEquals(null, ownerName, 'Invalid owner id should return null');
    }
}