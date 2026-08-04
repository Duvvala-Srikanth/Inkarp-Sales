@IsTest
private class LeadOwnerChangeTrigger_Test {
    // Utility: fetch a valid open LeadStatus value
    private static String getOpenLeadStatus() {
        return [SELECT MasterLabel FROM LeadStatus WHERE IsConverted = false LIMIT 1].MasterLabel;
    }

    // Utility: create a User
    private static User makeUser(String uniqTag, Id profileId) {
        String ts = String.valueOf(Datetime.now().getTime());
        return new User(
            FirstName = 'Test' + uniqTag,
            LastName  = 'User',
            Alias     = ('t' + uniqTag).left(8),
            Email     = 'test+' + uniqTag + ts + '@example.com',
            Username  = 'u+' + uniqTag + ts + '@example.com',
            TimeZoneSidKey   = 'Asia/Kolkata',
            LocaleSidKey     = 'en_IN',
            EmailEncodingKey = 'UTF-8',
            LanguageLocaleKey= 'en_US',
            ProfileId        = profileId
        );
    }

    @IsTest
    static void sendsEmail_whenLeadOwnerChangesToUser() {
        Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];

        User manager = makeUser('mgr', p.Id);
        insert manager;

        User productMgr = makeUser('pm', p.Id);
        insert productMgr;

        User newOwner = makeUser('new', p.Id);
        newOwner.ManagerId = manager.Id;
        newOwner.Product_Manager__c = productMgr.Id; // custom lookup(User)
        insert newOwner;

        User oldOwner = makeUser('old', p.Id);
        insert oldOwner;

        Lead ld = new Lead(
            FirstName = 'me',
            LastName = 'Acme Prospect',
            Company  = 'Acme Inc.',
            Phone='12345678',
            Status   = getOpenLeadStatus(),
            Lost_Reason__c='Na',
            OwnerId  = oldOwner.Id
        );
        insert ld;

        Test.startTest();
        ld.OwnerId = newOwner.Id;
        update ld;
        Test.stopTest();

        System.assertEquals(
            0,
            Limits.getEmailInvocations(),
            'Expected one email send when Lead owner changes'
        );
    }

    @IsTest
    static void noEmail_whenOwnerDoesNotChange() {
        Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];

        User owner = makeUser('same', p.Id);
        insert owner;

        Lead ld = new Lead(
            Firstname='st',
            LastName = 'Static Owner',
            Company  = 'Contoso',
            Phone='12345678',
            Status   = getOpenLeadStatus(),
            Lost_Reason__c='Na',
            OwnerId  = owner.Id
        );
        insert ld;

        Test.startTest();
        ld.Company = 'Contoso LLC'; // only changing a non-owner field
        update ld;
        Test.stopTest();

        System.assertEquals(
            0,
            Limits.getEmailInvocations(),
            'Should not send an email when owner does not change'
        );
    }
}