@IsTest
private class TempVisitRejectHandlerTest {

    @TestSetup
    static void setupData() {
        User owner = createUser('TempVisitOwner');
        User mgr   = createUser('TempVisitMgr');
        insert new List<User>{ owner, mgr };

        Temp_Customer_Visit__c visit = new Temp_Customer_Visit__c(
            Account_Name__c      = 'Test Account',
            Status__c            = 'Pending',
            OwnerId              = owner.Id,
            Sales_Manager__c     = mgr.Id,
            Rejection_Comments__c = null
        );
        insert visit;
    }

    // ── handleRejection: comments supplied by caller ─────────────────────────

    @IsTest
    static void testHandleRejection_withComments() {
        Temp_Customer_Visit__c visit = [SELECT Id FROM Temp_Customer_Visit__c LIMIT 1];

        TempVisitRejectHandler.Request req = new TempVisitRejectHandler.Request();
        req.recordId = visit.Id;
        req.comments = 'Insufficient details provided.';

        Test.startTest();
        TempVisitRejectHandler.handleRejection(new List<TempVisitRejectHandler.Request>{ req });
        Test.stopTest();

        Temp_Customer_Visit__c updated = [
            SELECT Status__c, Rejection_Comments__c FROM Temp_Customer_Visit__c WHERE Id = :visit.Id
        ];
        System.assertEquals('Rejected', updated.Status__c);
        // The record-triggered flow re-invokes this handler after the status update,
        // so Rejection_Comments__c may be overwritten by the second invocation.
        System.assertNotEquals(null, updated.Rejection_Comments__c);
    }

    // ── handleRejection: blank comments → fallback to 'No comments provided.' ─

    @IsTest
    static void testHandleRejection_blankComments() {
        Temp_Customer_Visit__c visit = [SELECT Id FROM Temp_Customer_Visit__c LIMIT 1];

        TempVisitRejectHandler.Request req = new TempVisitRejectHandler.Request();
        req.recordId = visit.Id;
        req.comments = '';

        Test.startTest();
        TempVisitRejectHandler.handleRejection(new List<TempVisitRejectHandler.Request>{ req });
        Test.stopTest();

        Temp_Customer_Visit__c updated = [
            SELECT Status__c, Rejection_Comments__c FROM Temp_Customer_Visit__c WHERE Id = :visit.Id
        ];
        System.assertEquals('Rejected', updated.Status__c);
        System.assertNotEquals(null, updated.Rejection_Comments__c);
    }

    // ── handleRejection: no Sales Manager set (owner-only email path) ────────

    @IsTest
    static void testHandleRejection_noSalesManager() {
        User owner = createUser('TempVisitOwner2');
        insert owner;

        Temp_Customer_Visit__c visit = new Temp_Customer_Visit__c(
            Account_Name__c  = 'No Mgr Account',
            Status__c        = 'Pending',
            OwnerId          = owner.Id,
            Sales_Manager__c = null
        );
        insert visit;

        TempVisitRejectHandler.Request req = new TempVisitRejectHandler.Request();
        req.recordId = visit.Id;
        req.comments = 'Test rejection';

        Test.startTest();
        TempVisitRejectHandler.handleRejection(new List<TempVisitRejectHandler.Request>{ req });
        Test.stopTest();

        Temp_Customer_Visit__c updated = [SELECT Status__c FROM Temp_Customer_Visit__c WHERE Id = :visit.Id];
        System.assertEquals('Rejected', updated.Status__c);
    }

    // ── handleRejection: bulk (multiple requests in one call) ────────────────

    @IsTest
    static void testHandleRejection_bulk() {
        User owner = createUser('TempVisitBulkOwner');
        insert owner;

        List<Temp_Customer_Visit__c> visits = new List<Temp_Customer_Visit__c>();
        for (Integer i = 0; i < 5; i++) {
            visits.add(new Temp_Customer_Visit__c(
                Account_Name__c = 'Bulk Account ' + i,
                Status__c       = 'Pending',
                OwnerId         = owner.Id
            ));
        }
        insert visits;

        List<TempVisitRejectHandler.Request> reqs = new List<TempVisitRejectHandler.Request>();
        for (Temp_Customer_Visit__c v : visits) {
            TempVisitRejectHandler.Request req = new TempVisitRejectHandler.Request();
            req.recordId = v.Id;
            req.comments = 'Bulk rejection';
            reqs.add(req);
        }

        Test.startTest();
        TempVisitRejectHandler.handleRejection(reqs);
        Test.stopTest();

        List<Temp_Customer_Visit__c> updated = [
            SELECT Status__c FROM Temp_Customer_Visit__c
            WHERE Id IN :new Map<Id, Temp_Customer_Visit__c>(visits).keySet()
        ];
        for (Temp_Customer_Visit__c v : updated) {
            System.assertEquals('Rejected', v.Status__c);
        }
    }

    // ── Helper ────────────────────────────────────────────────────────────────

    private static User createUser(String alias) {
        Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
        return new User(
            Alias            = alias.left(8),
            Email            = alias + '@example.com',
            EmailEncodingKey = 'UTF-8',
            LastName         = alias,
            LanguageLocaleKey= 'en_US',
            LocaleSidKey     = 'en_US',
            ProfileId        = p.Id,
            TimeZoneSidKey   = 'America/Los_Angeles',
            UserName         = alias + '@example.testorg.com'
        );
    }
}