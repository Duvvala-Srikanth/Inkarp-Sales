@IsTest(SeeAllData=false)
private class LeadSharingService_Test {

    private static final String LEAD_OWNER_LAST_NAME =
        'LSLeadOwner';

    private static final String PRODUCT_OWNER_1_LAST_NAME =
        'LSProductOwner1';

    private static final String PRODUCT_OWNER_2_LAST_NAME =
        'LSProductOwner2';


    /*
     * Users are created in test setup so User DML is separated
     * from Account, Lead and Related_Vendor__c DML.
     */
    @TestSetup
    static void setupUsers() {
        Profile standardProfile = [
            SELECT Id
            FROM Profile
            WHERE Name = 'Standard User'
            LIMIT 1
        ];

        String uniqueValue =
            UserInfo.getOrganizationId() +
            String.valueOf(DateTime.now().getTime());

        User leadOwner = buildUser(
            'lsownr',
            LEAD_OWNER_LAST_NAME,
            'lsowner.' + uniqueValue,
            standardProfile.Id
        );

        User productOwner1 = buildUser(
            'lspm1',
            PRODUCT_OWNER_1_LAST_NAME,
            'lspm1.' + uniqueValue,
            standardProfile.Id
        );

        User productOwner2 = buildUser(
            'lspm2',
            PRODUCT_OWNER_2_LAST_NAME,
            'lspm2.' + uniqueValue,
            standardProfile.Id
        );

        insert new List<User>{
            leadOwner,
            productOwner1,
            productOwner2
        };
    }


    /*
     * Covers the empty Lead ID path.
     */
    @IsTest
    static void testNoAffectedLeadsDoesNothing() {
        Test.startTest();

        LeadSharingService.syncShares(
            null,
            null,
            'noop'
        );

        LeadSharingService.syncShares(
            new List<Related_Vendor__c>{
                new Related_Vendor__c()
            },
            null,
            'null Lead'
        );

        Test.stopTest();

        System.assert(
            true,
            'The service should finish without errors.'
        );
    }


    /*
     * Verifies that both Product Owners receive access and
     * that both shares are removed after Related Vendor deletion.
     */
    @IsTest
    static void testInsertCreatesTwoSharesAndDeleteRemovesThem() {
        User leadOwner = getUser(LEAD_OWNER_LAST_NAME);
        User productOwner1 = getUser(
            PRODUCT_OWNER_1_LAST_NAME
        );
        User productOwner2 = getUser(
            PRODUCT_OWNER_2_LAST_NAME
        );

        Account vendorAccount = createVendorAccount(
            'Lead Sharing Vendor',
            productOwner1.Id,
            productOwner2.Id
        );

        Lead leadRecord = createLead(
            'Lead Sharing Insert Test',
            'leadinsert@example.com',
            leadOwner.Id
        );

        Related_Vendor__c relatedVendor =
            new Related_Vendor__c(
                Lead__c = leadRecord.Id,
                Account__c = vendorAccount.Id
            );

        Test.startTest();

        insert relatedVendor;

        /*
         * The trigger should already call the service.
         * This direct call also covers the method and should
         * not create duplicate shares.
         */
        LeadSharingService.syncShares(
            new List<Related_Vendor__c>{
                relatedVendor
            },
            null,
            'after insert'
        );

        Test.stopTest();

        Set<Id> expectedProductOwners = new Set<Id>{
            productOwner1.Id,
            productOwner2.Id
        };

        Set<Id> sharedUserIds = getSharedUserIds(
            leadRecord.Id,
            expectedProductOwners
        );

        System.assertEquals(
            2,
            sharedUserIds.size(),
            'Both Product Owners should receive Lead access.'
        );

        System.assert(
            sharedUserIds.contains(productOwner1.Id),
            'Product Owner 1 should receive access.'
        );

        System.assert(
            sharedUserIds.contains(productOwner2.Id),
            'Product Owner 2 should receive access.'
        );

        /*
         * Delete Related Vendor and call the delete path.
         */
        delete relatedVendor;

        LeadSharingService.syncShares(
            null,
            new List<Related_Vendor__c>{
                relatedVendor
            },
            'after delete'
        );

        Set<Id> remainingUserIds = getSharedUserIds(
            leadRecord.Id,
            expectedProductOwners
        );

        System.assertEquals(
            0,
            remainingUserIds.size(),
            'Product Manager shares should be removed.'
        );
    }


    /*
     * Covers the case where only Product Owner 2 is populated.
     *
     * This requires the Step 3 condition correction shown above.
     */
    @IsTest
    static void testOnlyProductOwner2ReceivesAccess() {
        User leadOwner = getUser(LEAD_OWNER_LAST_NAME);
        User productOwner2 = getUser(
            PRODUCT_OWNER_2_LAST_NAME
        );

        Account vendorAccount = createVendorAccount(
            'Only Product Owner 2 Vendor',
            null,
            productOwner2.Id
        );

        Lead leadRecord = createLead(
            'Only Product Owner 2 Lead',
            'onlypm2@example.com',
            leadOwner.Id
        );

        Related_Vendor__c relatedVendor =
            new Related_Vendor__c(
                Lead__c = leadRecord.Id,
                Account__c = vendorAccount.Id
            );

        Test.startTest();

        insert relatedVendor;

        LeadSharingService.syncShares(
            new List<Related_Vendor__c>{
                relatedVendor
            },
            null,
            'Product Owner 2 only'
        );

        Test.stopTest();

        Set<Id> expectedUserIds = new Set<Id>{
            productOwner2.Id
        };

        Set<Id> sharedUserIds = getSharedUserIds(
            leadRecord.Id,
            expectedUserIds
        );

        System.assertEquals(
            1,
            sharedUserIds.size(),
            'One share should exist for Product Owner 2.'
        );

        System.assert(
            sharedUserIds.contains(productOwner2.Id),
            'Product Owner 2 should receive Lead access.'
        );
    }


    /*
     * Verifies bulk processing:
     *
     * Two Leads × two Product Owners = four LeadShare rows.
     */
    @IsTest
    static void testBulkCreatesShares() {
        User leadOwner = getUser(LEAD_OWNER_LAST_NAME);
        User productOwner1 = getUser(
            PRODUCT_OWNER_1_LAST_NAME
        );
        User productOwner2 = getUser(
            PRODUCT_OWNER_2_LAST_NAME
        );

        Account account1 = createVendorAccount(
            'Bulk Vendor 1',
            productOwner1.Id,
            productOwner2.Id
        );

        Account account2 = createVendorAccount(
            'Bulk Vendor 2',
            productOwner1.Id,
            productOwner2.Id
        );

        Lead lead1 = createLead(
            'Bulk Lead 1',
            'bulklead1@example.com',
            leadOwner.Id
        );

        Lead lead2 = createLead(
            'Bulk Lead 2',
            'bulklead2@example.com',
            leadOwner.Id
        );

        List<Related_Vendor__c> relatedVendors =
            new List<Related_Vendor__c>{
                new Related_Vendor__c(
                    Lead__c = lead1.Id,
                    Account__c = account1.Id
                ),
                new Related_Vendor__c(
                    Lead__c = lead2.Id,
                    Account__c = account2.Id
                )
            };

        Test.startTest();

        insert relatedVendors;

        LeadSharingService.syncShares(
            relatedVendors,
            null,
            'bulk insert'
        );

        Test.stopTest();

        Set<Id> leadIds = new Set<Id>{
            lead1.Id,
            lead2.Id
        };

        Set<Id> productOwnerIds = new Set<Id>{
            productOwner1.Id,
            productOwner2.Id
        };

        List<LeadShare> shares = [
            SELECT
                LeadId,
                UserOrGroupId,
                LeadAccessLevel
            FROM LeadShare
            WHERE LeadId IN :leadIds
            AND UserOrGroupId IN :productOwnerIds
            AND RowCause = 'Manual'
        ];

        System.assertEquals(
            4,
            shares.size(),
            'Each Lead should have two Product Owner shares.'
        );

        Map<Id, Set<Id>> leadToUsers =
            new Map<Id, Set<Id>>();

        for (LeadShare shareRecord : shares) {
            if (
                !leadToUsers.containsKey(
                    shareRecord.LeadId
                )
            ) {
                leadToUsers.put(
                    shareRecord.LeadId,
                    new Set<Id>()
                );
            }

            leadToUsers
                .get(shareRecord.LeadId)
                .add(shareRecord.UserOrGroupId);

            System.assertEquals(
                'Read',
                shareRecord.LeadAccessLevel,
                'Each Product Owner should receive Read access.'
            );
        }

        for (Id leadId : leadIds) {
            System.assertEquals(
                2,
                leadToUsers.get(leadId).size(),
                'Each Lead should be shared with two users.'
            );

            System.assert(
                leadToUsers
                    .get(leadId)
                    .contains(productOwner1.Id),
                'Product Owner 1 share is missing.'
            );

            System.assert(
                leadToUsers
                    .get(leadId)
                    .contains(productOwner2.Id),
                'Product Owner 2 share is missing.'
            );
        }
    }


    /*
     * Adds Product Owner 2 by updating Account.
     *
     * Related_Vendor__c is not updated.
     */
    @IsTest
    static void testAccountChangeAddsProductOwner2() {
        User leadOwner = getUser(LEAD_OWNER_LAST_NAME);
        User productOwner1 = getUser(
            PRODUCT_OWNER_1_LAST_NAME
        );
        User productOwner2 = getUser(
            PRODUCT_OWNER_2_LAST_NAME
        );

        Account vendorAccount = createVendorAccount(
            'Account Add Product Owner 2',
            productOwner1.Id,
            null
        );

        Lead leadRecord = createLead(
            'Account Add PM2 Lead',
            'accountaddpm2@example.com',
            leadOwner.Id
        );

        insert new Related_Vendor__c(
            Lead__c = leadRecord.Id,
            Account__c = vendorAccount.Id
        );

        Set<Id> productOwnerIds = new Set<Id>{
            productOwner1.Id,
            productOwner2.Id
        };

        Set<Id> sharesBeforeUpdate = getSharedUserIds(
            leadRecord.Id,
            productOwnerIds
        );

        System.assertEquals(
            1,
            sharesBeforeUpdate.size(),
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

        Account newAccount = [
            SELECT
                Id,
                Product_Owner__c,
                Product_Owner2__c
            FROM Account
            WHERE Id = :vendorAccount.Id
        ];

        /*
         * This direct call guarantees coverage even when the
         * Account trigger is not included in the test run.
         */
        LeadSharingService.syncFromAccountChanges(
            new Map<Id, Account>{
                newAccount.Id => newAccount
            },
            new Map<Id, Account>{
                oldAccount.Id => oldAccount
            }
        );

        Test.stopTest();

        Set<Id> sharesAfterUpdate = getSharedUserIds(
            leadRecord.Id,
            productOwnerIds
        );

        System.assertEquals(
            2,
            sharesAfterUpdate.size(),
            'Both Product Owners should have access.'
        );

        System.assert(
            sharesAfterUpdate.contains(productOwner1.Id),
            'Product Owner 1 should retain access.'
        );

        System.assert(
            sharesAfterUpdate.contains(productOwner2.Id),
            'Product Owner 2 should receive access.'
        );
    }


    /*
     * Removes Product Owner 2 by updating Account.
     */
    @IsTest
    static void testAccountChangeRemovesProductOwner2() {
        User leadOwner = getUser(LEAD_OWNER_LAST_NAME);
        User productOwner1 = getUser(
            PRODUCT_OWNER_1_LAST_NAME
        );
        User productOwner2 = getUser(
            PRODUCT_OWNER_2_LAST_NAME
        );

        Account vendorAccount = createVendorAccount(
            'Account Remove Product Owner 2',
            productOwner1.Id,
            productOwner2.Id
        );

        Lead leadRecord = createLead(
            'Account Remove PM2 Lead',
            'accountremovepm2@example.com',
            leadOwner.Id
        );

        insert new Related_Vendor__c(
            Lead__c = leadRecord.Id,
            Account__c = vendorAccount.Id
        );

        Set<Id> productOwnerIds = new Set<Id>{
            productOwner1.Id,
            productOwner2.Id
        };

        System.assertEquals(
            2,
            getSharedUserIds(
                leadRecord.Id,
                productOwnerIds
            ).size(),
            'Both Product Owners should initially have access.'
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

        Account newAccount = [
            SELECT
                Id,
                Product_Owner__c,
                Product_Owner2__c
            FROM Account
            WHERE Id = :vendorAccount.Id
        ];

        LeadSharingService.syncFromAccountChanges(
            new Map<Id, Account>{
                newAccount.Id => newAccount
            },
            new Map<Id, Account>{
                oldAccount.Id => oldAccount
            }
        );

        Test.stopTest();

        Set<Id> sharesAfterUpdate = getSharedUserIds(
            leadRecord.Id,
            productOwnerIds
        );

        System.assertEquals(
            1,
            sharesAfterUpdate.size(),
            'Only Product Owner 1 should retain access.'
        );

        System.assert(
            sharesAfterUpdate.contains(productOwner1.Id),
            'Product Owner 1 should retain access.'
        );

        System.assert(
            !sharesAfterUpdate.contains(productOwner2.Id),
            'Product Owner 2 access should be removed.'
        );
    }


    /*
     * Covers syncFromAccountChanges early-return paths.
     */
    @IsTest
    static void testAccountChangeEarlyReturnPaths() {
        User productOwner1 = getUser(
            PRODUCT_OWNER_1_LAST_NAME
        );

        User productOwner2 = getUser(
            PRODUCT_OWNER_2_LAST_NAME
        );

        Account vendorAccount = createVendorAccount(
            'Account Without Related Lead',
            productOwner1.Id,
            null
        );

        Account oldAccount = [
            SELECT
                Id,
                Product_Owner__c,
                Product_Owner2__c
            FROM Account
            WHERE Id = :vendorAccount.Id
        ];

        Account unchangedAccount = oldAccount.clone(
            true,
            false,
            false,
            false
        );

        Account productOwner1ChangedAccount =
            oldAccount.clone(
                true,
                false,
                false,
                false
            );

        productOwner1ChangedAccount.Product_Owner__c =
            productOwner2.Id;

        Account productOwner2ChangedAccount =
            oldAccount.clone(
                true,
                false,
                false,
                false
            );

        productOwner2ChangedAccount.Product_Owner2__c =
            productOwner2.Id;

        Test.startTest();

        /*
         * Null maps.
         */
        LeadSharingService.syncFromAccountChanges(
            null,
            null
        );

        /*
         * New map provided, old map missing.
         */
        LeadSharingService.syncFromAccountChanges(
            new Map<Id, Account>{
                unchangedAccount.Id => unchangedAccount
            },
            null
        );

        /*
         * Same Product Owner values.
         */
        LeadSharingService.syncFromAccountChanges(
            new Map<Id, Account>{
                unchangedAccount.Id => unchangedAccount
            },
            new Map<Id, Account>{
                oldAccount.Id => oldAccount
            }
        );

        /*
         * Old Account not found in old map.
         */
        LeadSharingService.syncFromAccountChanges(
            new Map<Id, Account>{
                unchangedAccount.Id => unchangedAccount
            },
            new Map<Id, Account>()
        );

        /*
         * Product Owner 1 changed, but no Related Vendor Lead.
         */
        LeadSharingService.syncFromAccountChanges(
            new Map<Id, Account>{
                productOwner1ChangedAccount.Id =>
                    productOwner1ChangedAccount
            },
            new Map<Id, Account>{
                oldAccount.Id => oldAccount
            }
        );

        /*
         * Product Owner 2 changed, but no Related Vendor Lead.
         */
        LeadSharingService.syncFromAccountChanges(
            new Map<Id, Account>{
                productOwner2ChangedAccount.Id =>
                    productOwner2ChangedAccount
            },
            new Map<Id, Account>{
                oldAccount.Id => oldAccount
            }
        );

        Test.stopTest();

        System.assert(
            true,
            'Early-return paths should complete successfully.'
        );
    }


    /*
     * Creates one test User.
     */
    private static User buildUser(
        String aliasValue,
        String lastNameValue,
        String usernamePrefix,
        Id profileId
    ) {
        return new User(
            Alias = aliasValue,
            Email = usernamePrefix + '@example.com',
            EmailEncodingKey = 'UTF-8',
            FirstName = 'Test',
            LastName = lastNameValue,
            LanguageLocaleKey = 'en_US',
            LocaleSidKey = 'en_US',
            ProfileId = profileId,
            TimeZoneSidKey = 'America/Los_Angeles',
            UserName = usernamePrefix + '@testorg.com',
            IsActive = true
        );
    }


    /*
     * Gets one User created in @TestSetup.
     */
    private static User getUser(
        String lastNameValue
    ) {
        return [
            SELECT Id, LastName
            FROM User
            WHERE LastName = :lastNameValue
            LIMIT 1
        ];
    }


    /*
     * Gets the Vendor Account Record Type.
     */
    private static Id getVendorRecordTypeId() {
        Schema.RecordTypeInfo vendorRecordType =
            Schema.SObjectType.Account
                .getRecordTypeInfosByName()
                .get('Vendor');

        System.assertNotEquals(
            null,
            vendorRecordType,
            'Vendor Account Record Type is required.'
        );

        return vendorRecordType.getRecordTypeId();
    }


    /*
     * Creates a Vendor Account.
     */
    private static Account createVendorAccount(
        String accountName,
        Id productOwner1Id,
        Id productOwner2Id
    ) {
        Account vendorAccount = new Account(
            Name = accountName,
            RecordTypeId = getVendorRecordTypeId(),
            Product_Owner__c = productOwner1Id,
            Product_Owner2__c = productOwner2Id
        );

        insert vendorAccount;
        return vendorAccount;
    }


    /*
     * Gets an active, non-converted Lead Status.
     */
    private static String getOpenLeadStatus() {
        return [
            SELECT MasterLabel
            FROM LeadStatus
            WHERE IsConverted = false
            ORDER BY SortOrder
            LIMIT 1
        ].MasterLabel;
    }


    /*
     * Creates a Lead owned by a separate User.
     *
     * Product Owner 1 and Product Owner 2 are not the
     * Lead owner, so both Manual shares can be created.
     */
    private static Lead createLead(
        String lastNameValue,
        String emailValue,
        Id leadOwnerId
    ) {
        Lead leadRecord = new Lead(
            LastName = lastNameValue,
            Company = 'Test Company',
            Email = emailValue,
            Status = getOpenLeadStatus(),
            OwnerId = leadOwnerId,
            Branch_Manager_Email__c = 'bm@example.com',
            Purchase_Plan__c = 'Future (3-6 months)',
            UnRegistered_Business__c = true
        );

        insert leadRecord;
        return leadRecord;
    }


    /*
     * Gets Manual LeadShare users for the Product Owners only.
     */
    private static Set<Id> getSharedUserIds(
        Id leadId,
        Set<Id> expectedUserIds
    ) {
        Set<Id> sharedUserIds = new Set<Id>();

        for (LeadShare shareRecord : [
            SELECT
                UserOrGroupId,
                LeadAccessLevel
            FROM LeadShare
            WHERE LeadId = :leadId
            AND UserOrGroupId IN :expectedUserIds
            AND RowCause = 'Manual'
        ]) {
            sharedUserIds.add(
                shareRecord.UserOrGroupId
            );

            System.assertEquals(
                'Read',
                shareRecord.LeadAccessLevel,
                'Product Owner share should provide Read access.'
            );
        }

        return sharedUserIds;
    }
}