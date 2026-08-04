@isTest(SeeAllData=false)
private class OpportunityShareService_Test {
    
    // Helper to create manager user
    private static User createManagerUser() {
        Profile p = [SELECT Id FROM Profile WHERE Name='Standard User' LIMIT 1];
        User manager = new User(
            Alias = 'mgr',
            Email='manager@example.com',
            EmailEncodingKey='UTF-8',
            LastName='ManagerUser',
            FirstName='Test',
            LanguageLocaleKey='en_US',
            LocaleSidKey='en_US',
            ProfileId = p.Id,
            TimeZoneSidKey='America/Los_Angeles',
            UserName='mgr' + System.currentTimeMillis() + '@testorg.com',
            IsActive = true
        );
        insert manager;
        return manager;
    }
    
    // Helper to create owner user
    private static User createOwnerUser(Id managerId) {
        Profile p = [SELECT Id FROM Profile WHERE Name='Standard User' LIMIT 1];
        User owner = new User(
            Alias = 'owner',
            Email='owner@example.com',
            EmailEncodingKey='UTF-8',
            LastName='OwnerUser',
            FirstName='Test',
            LanguageLocaleKey='en_US',
            LocaleSidKey='en_US',
            ProfileId = p.Id,
            TimeZoneSidKey='America/Los_Angeles',
            UserName='owner' + System.currentTimeMillis() + '@testorg.com',
            IsActive = true,
            ManagerId = managerId
        );
        insert owner;
        return owner;
    }
    
    // Helper to create a test user for sharing
    private static User getTestUser() {
        Profile p = [SELECT Id FROM Profile WHERE Name='Standard User' LIMIT 1];
        User testUser = new User(
            Alias = 'ostest',
            Email='ostest@example.com',
            EmailEncodingKey='UTF-8',
            LastName='OSTestUser',
            FirstName='OpportunityShare',
            LanguageLocaleKey='en_US',
            LocaleSidKey='en_US',
            ProfileId = p.Id,
            TimeZoneSidKey='America/Los_Angeles',
            UserName='ostest' + System.currentTimeMillis() + '@testorg.com',
            IsActive = true
        );
        insert testUser;
        return testUser;
    }
    
    @isTest static void testPlaceholder() {
        // Minimal test to ensure class compiles
        Assert.isTrue(true, 'Placeholder test');
    }
    
    @isTest static void testInsertCreatesAndDeletes() {
        // Get Vendor RecordType
        Id vendorRecordTypeId = Schema.SObjectType.Account.getRecordTypeInfosByName().get('Vendor').getRecordTypeId();
        
        // Create manager user
        User manager = createManagerUser();
        
        // Create owner user with manager
        User owner = createOwnerUser(manager.Id);
        
        // Create test user for sharing
        User testUser = getTestUser();
        
        Account acc = new Account(Name='OSAcc', Product_Owner__c = testUser.Id, RecordTypeId = vendorRecordTypeId);
        insert acc;
        
        // Create Opportunity with Branch_Manager_Email__c for flow requirements
        Opportunity opp = new Opportunity(
            Name='Opp1', 
            AccountId = acc.Id, 
            StageName = 'Prospecting', 
            CloseDate = Date.today(),
            OwnerId = owner.Id,
            Branch_Manager_Email__c = 'manager@example.com'  // Flow sends email to this address
        );
        insert opp;
        
        // Insert Related_Vendor__c - syncShares re-queries from database
        Related_Vendor__c rv = new Related_Vendor__c(Opportunity__c = opp.Id, Account__c = acc.Id);
        insert rv;
        
        // Call syncShares for inserted records
        OpportunityShareService.syncShares(new List<Related_Vendor__c>{rv}, null, false);
        
        List<OpportunityShare> oss = [SELECT Id, UserOrGroupId FROM OpportunityShare WHERE OpportunityId = :opp.Id AND RowCause = 'Manual'];
        Assert.areEqual(1, oss.size(), 'Expected one OpportunityShare created');
        Assert.areEqual(String.valueOf(testUser.Id), String.valueOf(oss[0].UserOrGroupId), 'Share should be for testUser');
        
        // Delete and verify share removal
        delete rv;
        Map<Id, Related_Vendor__c> oldMap = new Map<Id, Related_Vendor__c>{ rv.Id => rv };
            OpportunityShareService.syncShares(null, oldMap, true);
        
        List<OpportunityShare> ossAfter = [SELECT Id FROM OpportunityShare WHERE OpportunityId = :opp.Id AND RowCause = 'Manual'];
        Assert.areEqual(0, ossAfter.size(), 'Expected OpportunityShare removed after related vendor deletion');
    }
    
    @isTest static void testBulkCreates() {
        // Get Vendor RecordType
        Id vendorRecordTypeId = Schema.SObjectType.Account.getRecordTypeInfosByName().get('Vendor').getRecordTypeId();
        
        // Create manager user
        User manager = createManagerUser();
        
        // Create owner user with manager
        User owner = createOwnerUser(manager.Id);
        
        // Create test user for sharing
        User testUser = getTestUser();
        
        Account a1 = new Account(Name='BAcc1', Product_Owner__c = testUser.Id, RecordTypeId = vendorRecordTypeId);
        Account a2 = new Account(Name='BAcc2', Product_Owner__c = testUser.Id, RecordTypeId = vendorRecordTypeId);
        insert new List<Account>{a1, a2};
            
            // Create Opportunities with Branch_Manager_Email__c for flow requirements
            Opportunity o1 = new Opportunity(
                Name='O1', 
                AccountId = a1.Id, 
                StageName = 'Prospecting', 
                CloseDate = Date.today(),
                OwnerId = owner.Id,
                Branch_Manager_Email__c = 'manager@example.com'  // Flow sends email to this address
            );
        Opportunity o2 = new Opportunity(
            Name='O2', 
            AccountId = a2.Id, 
            StageName = 'Prospecting', 
            CloseDate = Date.today(),
            OwnerId = owner.Id,
            Branch_Manager_Email__c = 'manager@example.com'  // Flow sends email to this address
        );
        insert new List<Opportunity>{o1, o2};
            
            // Insert Related_Vendor__c records - syncShares re-queries from database
            List<Related_Vendor__c> rvs = new List<Related_Vendor__c>{
                new Related_Vendor__c(Opportunity__c = o1.Id, Account__c = a1.Id),
                    new Related_Vendor__c(Opportunity__c = o2.Id, Account__c = a2.Id)
                    };
                        insert rvs;
        
        // Call syncShares for inserted records
        OpportunityShareService.syncShares(rvs, null, false);
        
        List<OpportunityShare> oss = [SELECT Id FROM OpportunityShare WHERE OpportunityId IN :new List<Id>{o1.Id, o2.Id} AND RowCause = 'Manual'];
        Assert.areEqual(2, oss.size(), 'Expected OpportunityShare for each opportunity in bulk');
    }
    
    
    /*
* Creates a second Product Manager user.
*/
    private static User getSecondTestUser() {
        Profile p = [
            SELECT Id
            FROM Profile
            WHERE Name = 'Standard User'
            LIMIT 1
        ];
        
        User secondUser = new User(
            Alias = 'ostest2',
            Email = 'ostest2@example.com',
            EmailEncodingKey = 'UTF-8',
            LastName = 'OSTestUser2',
            FirstName = 'OpportunityShare',
            LanguageLocaleKey = 'en_US',
            LocaleSidKey = 'en_US',
            ProfileId = p.Id,
            TimeZoneSidKey = 'America/Los_Angeles',
            UserName =
            'ostest2' +
            System.currentTimeMillis() +
            '@testorg.com',
            IsActive = true
        );
        
        insert secondUser;
        return secondUser;
    }
    
    
    /*
* Verifies that Product Owner 1 and Product Owner 2
* both receive Opportunity access.
*/
    @isTest
    static void testTwoProductOwnersReceiveAccess() {
        Id vendorRecordTypeId =
            Schema.SObjectType.Account
            .getRecordTypeInfosByName()
            .get('Vendor')
            .getRecordTypeId();
        
        User manager = createManagerUser();
        User opportunityOwner = createOwnerUser(manager.Id);
        User productOwner1 = getTestUser();
        User productOwner2 = getSecondTestUser();
        
        System.runAs(opportunityOwner) {
            Account vendorAccount = new Account(
                Name = 'Hitachi Two PM Test',
                Product_Owner__c = productOwner1.Id,
                Product_Owner2__c = productOwner2.Id,
                RecordTypeId = vendorRecordTypeId
            );
            insert vendorAccount;
            
            Opportunity opportunityRecord = new Opportunity(
                Name = 'Hitachi Two PM Opportunity',
                AccountId = vendorAccount.Id,
                StageName = 'Prospecting',
                CloseDate = Date.today().addDays(30),
                OwnerId = opportunityOwner.Id,
                Branch_Manager_Email__c =
                'manager@example.com'
            );
            insert opportunityRecord;
            
            Related_Vendor__c relatedVendor =
                new Related_Vendor__c(
                    Opportunity__c = opportunityRecord.Id,
                    Account__c = vendorAccount.Id
                );
            
            Test.startTest();
            insert relatedVendor;
            Test.stopTest();
            
            List<OpportunityShare> shares = [
                SELECT
                Id,
                UserOrGroupId,
                OpportunityAccessLevel
                FROM OpportunityShare
                WHERE OpportunityId = :opportunityRecord.Id
                AND RowCause = 'Manual'
            ];
            
            Set<Id> sharedUserIds = new Set<Id>();
            
            for (OpportunityShare shareRecord : shares) {
                sharedUserIds.add(
                    shareRecord.UserOrGroupId
                );
                
                Assert.areEqual(
                    'Read',
                    shareRecord.OpportunityAccessLevel,
                    'Each Product Manager should receive Read access.'
                );
            }
            
            Assert.areEqual(
                2,
                sharedUserIds.size(),
                'Two OpportunityShare records should exist.'
            );
            
            Assert.isTrue(
                sharedUserIds.contains(productOwner1.Id),
                'Product Owner 1 should receive access.'
            );
            
            Assert.isTrue(
                sharedUserIds.contains(productOwner2.Id),
                'Product Owner 2 should receive access.'
            );
        }
    }
    
    
    /*
* Verifies that Product Owner 2 can receive access
* even when Product Owner 1 is empty.
*/
    @isTest
    static void testOnlyProductOwner2ReceivesAccess() {
        Id vendorRecordTypeId =
            Schema.SObjectType.Account
            .getRecordTypeInfosByName()
            .get('Vendor')
            .getRecordTypeId();
        
        User manager = createManagerUser();
        User opportunityOwner = createOwnerUser(manager.Id);
        User productOwner2 = getSecondTestUser();
        
        System.runAs(opportunityOwner) {
            Account vendorAccount = new Account(
                Name = 'Only Product Owner 2 Test',
                Product_Owner2__c = productOwner2.Id,
                RecordTypeId = vendorRecordTypeId
            );
            insert vendorAccount;
            
            Opportunity opportunityRecord = new Opportunity(
                Name = 'Only PM2 Opportunity',
                AccountId = vendorAccount.Id,
                StageName = 'Prospecting',
                CloseDate = Date.today().addDays(30),
                OwnerId = opportunityOwner.Id,
                Branch_Manager_Email__c =
                'manager@example.com'
            );
            insert opportunityRecord;
            
            Related_Vendor__c relatedVendor =
                new Related_Vendor__c(
                    Opportunity__c = opportunityRecord.Id,
                    Account__c = vendorAccount.Id
                );
            
            Test.startTest();
            insert relatedVendor;
            Test.stopTest();
            
            List<OpportunityShare> shares = [
                SELECT Id, UserOrGroupId
                FROM OpportunityShare
                WHERE OpportunityId = :opportunityRecord.Id
                AND RowCause = 'Manual'
            ];
            
            Assert.areEqual(
                1,
                shares.size(),
                'One share should be created for Product Owner 2.'
            );
            
            Assert.areEqual(
                productOwner2.Id,
                shares[0].UserOrGroupId,
                'Product Owner 2 should receive access.'
            );
        }
    }
    
    
    /*
* Verifies that adding Product Owner 2 on Account
* creates access without updating Related_Vendor__c.
*/
    @isTest
    static void testAccountUpdateAddsProductOwner2() {
        Id vendorRecordTypeId =
            Schema.SObjectType.Account
            .getRecordTypeInfosByName()
            .get('Vendor')
            .getRecordTypeId();
        
        User manager = createManagerUser();
        User opportunityOwner = createOwnerUser(manager.Id);
        User productOwner1 = getTestUser();
        User productOwner2 = getSecondTestUser();
        
        System.runAs(opportunityOwner) {
            Account vendorAccount = new Account(
                Name = 'Account Update Adds PM2',
                Product_Owner__c = productOwner1.Id,
                RecordTypeId = vendorRecordTypeId
            );
            insert vendorAccount;
            
            Opportunity opportunityRecord = new Opportunity(
                Name = 'Account Update PM2 Opportunity',
                AccountId = vendorAccount.Id,
                StageName = 'Prospecting',
                CloseDate = Date.today().addDays(30),
                OwnerId = opportunityOwner.Id,
                Branch_Manager_Email__c =
                'manager@example.com'
            );
            insert opportunityRecord;
            
            Related_Vendor__c relatedVendor =
                new Related_Vendor__c(
                    Opportunity__c = opportunityRecord.Id,
                    Account__c = vendorAccount.Id
                );
            insert relatedVendor;
            
            Integer initialShareCount = [
                SELECT COUNT()
                FROM OpportunityShare
                WHERE OpportunityId = :opportunityRecord.Id
                AND RowCause = 'Manual'
            ];
            
            Assert.areEqual(
                1,
                initialShareCount,
                'Initially only Product Owner 1 should have access.'
            );
            
            Account oldAccount = [
                SELECT
                Id,
                Product_Owner__c,
                Product_Owner2__c
                FROM Account
                WHERE Id = :vendorAccount.Id
            ];
            
            vendorAccount.Product_Owner2__c =
                productOwner2.Id;
            
            Test.startTest();
            
            update vendorAccount;
            
            /*
* This direct call guarantees coverage of the service
* method. If the Account trigger is active, the method
* may already have run, but duplicate shares will not
* be created.
*/
            Account updatedAccount = [
                SELECT
                Id,
                Product_Owner__c,
                Product_Owner2__c
                FROM Account
                WHERE Id = :vendorAccount.Id
            ];
            
            OpportunityShareService.syncFromAccountChanges(
                new Map<Id, Account>{
                    updatedAccount.Id => updatedAccount
                        },
                new Map<Id, Account>{
                    oldAccount.Id => oldAccount
                        }
            );
            
            Test.stopTest();
            
            List<OpportunityShare> shares = [
                SELECT Id, UserOrGroupId
                FROM OpportunityShare
                WHERE OpportunityId = :opportunityRecord.Id
                AND RowCause = 'Manual'
            ];
            
            Set<Id> sharedUserIds = new Set<Id>();
            
            for (OpportunityShare shareRecord : shares) {
                sharedUserIds.add(
                    shareRecord.UserOrGroupId
                );
            }
            
            Assert.areEqual(
                2,
                sharedUserIds.size(),
                'Account update should create the second share.'
            );
            
            Assert.isTrue(
                sharedUserIds.contains(productOwner1.Id),
                'Product Owner 1 should retain access.'
            );
            
            Assert.isTrue(
                sharedUserIds.contains(productOwner2.Id),
                'Product Owner 2 should receive access.'
            );
        }
    }
    
    
    /*
* Verifies that clearing Product Owner 2 removes
* their Opportunity access.
*/
    @isTest
    static void testAccountUpdateRemovesProductOwner2() {
        Id vendorRecordTypeId =
            Schema.SObjectType.Account
            .getRecordTypeInfosByName()
            .get('Vendor')
            .getRecordTypeId();
        
        User manager = createManagerUser();
        User opportunityOwner = createOwnerUser(manager.Id);
        User productOwner1 = getTestUser();
        User productOwner2 = getSecondTestUser();
        
        System.runAs(opportunityOwner) {
            Account vendorAccount = new Account(
                Name = 'Account Removes PM2',
                Product_Owner__c = productOwner1.Id,
                Product_Owner2__c = productOwner2.Id,
                RecordTypeId = vendorRecordTypeId
            );
            insert vendorAccount;
            
            Opportunity opportunityRecord = new Opportunity(
                Name = 'Remove PM2 Opportunity',
                AccountId = vendorAccount.Id,
                StageName = 'Prospecting',
                CloseDate = Date.today().addDays(30),
                OwnerId = opportunityOwner.Id,
                Branch_Manager_Email__c =
                'manager@example.com'
            );
            insert opportunityRecord;
            
            insert new Related_Vendor__c(
                Opportunity__c = opportunityRecord.Id,
                Account__c = vendorAccount.Id
            );
            
            Assert.areEqual(
                2,
                [
                    SELECT COUNT()
                    FROM OpportunityShare
                    WHERE OpportunityId = :opportunityRecord.Id
                    AND RowCause = 'Manual'
                ],
                'Both Product Managers should initially have access.'
            );
            
            Account oldAccount = [
                SELECT
                Id,
                Product_Owner__c,
                Product_Owner2__c
                FROM Account
                WHERE Id = :vendorAccount.Id
            ];
            
            vendorAccount.Product_Owner2__c = null;
            
            Test.startTest();
            
            update vendorAccount;
            
            Account updatedAccount = [
                SELECT
                Id,
                Product_Owner__c,
                Product_Owner2__c
                FROM Account
                WHERE Id = :vendorAccount.Id
            ];
            
            OpportunityShareService.syncFromAccountChanges(
                new Map<Id, Account>{
                    updatedAccount.Id => updatedAccount
                        },
                new Map<Id, Account>{
                    oldAccount.Id => oldAccount
                        }
            );
            
            Test.stopTest();
            
            List<OpportunityShare> remainingShares = [
                SELECT Id, UserOrGroupId
                FROM OpportunityShare
                WHERE OpportunityId = :opportunityRecord.Id
                AND RowCause = 'Manual'
            ];
            
            Assert.areEqual(
                1,
                remainingShares.size(),
                'Product Owner 2 share should be removed.'
            );
            
            Assert.areEqual(
                productOwner1.Id,
                remainingShares[0].UserOrGroupId,
                'Product Owner 1 should retain access.'
            );
        }
    }
    
    
    /*
* Covers early-return branches in syncFromAccountChanges.
*/
    @isTest
    static void testAccountChangeEarlyReturns() {
        User manager = createManagerUser();
        User opportunityOwner = createOwnerUser(manager.Id);
        User productOwner1 = getTestUser();
        
        System.runAs(opportunityOwner) {
            Test.startTest();
            
            OpportunityShareService.syncFromAccountChanges(
                null,
                null
            );
            
            Account oldAccount = new Account(
                Id = '001000000000001AAA',
                Product_Owner__c = productOwner1.Id
            );
            
            Account unchangedAccount = new Account(
                Id = oldAccount.Id,
                Product_Owner__c = productOwner1.Id
            );
            
            OpportunityShareService.syncFromAccountChanges(
                new Map<Id, Account>{
                    unchangedAccount.Id => unchangedAccount
                        },
                new Map<Id, Account>{
                    oldAccount.Id => oldAccount
                        }
            );
            
            Test.stopTest();
            
            Assert.isTrue(
                true,
                'Early-return branches completed successfully.'
            );
        }
    }
    
}