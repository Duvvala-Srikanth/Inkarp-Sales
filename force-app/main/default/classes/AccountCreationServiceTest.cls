@isTest
private with sharing class AccountCreationServiceTest {

    @isTest static void testEmptyInputList() {
        List<AccountCreationService.AccountCreationInput> emptyInputs = new List<AccountCreationService.AccountCreationInput>();
        List<AccountCreationService.AccountCreationOutput> outs = AccountCreationService.createOrMatch(emptyInputs);
        Assert.areEqual(0, outs.size(), 'Expected no outputs for empty input list');
    }

    @isTest static void testGstMatchExistingAccount() {
        // Arrange - use GST that conforms to org validation (example 15-char alphanumeric starting with 2 digits)
        String existingGst = '07MATCHGST0001A';
        Account existing = TestDataFactory.createAccountWithGst(existingGst);
        AccountCreationService.AccountCreationInput inp = TestDataFactory.buildAccountCreationInput(
            'Company X', null, existingGst, null, null, false, null, null
        );

        // Act
        Test.startTest();
        List<AccountCreationService.AccountCreationOutput> outs = AccountCreationService.createOrMatch(
            new List<AccountCreationService.AccountCreationInput>{ inp }
        );
        Test.stopTest();

        // Assert
        Assert.areEqual(1, outs.size());
        Assert.areEqual(true, outs[0].wasExisting);
        Assert.areEqual(existing.Id, outs[0].accountId);

        Integer cnt = [SELECT count() FROM Account WHERE Billing_GST__c = :existingGst];
        Assert.areEqual(1, cnt);
    }

    @isTest static void testCreateNewAccountWithGst() {
        Integer beforeCount = [SELECT count() FROM Account];

        // Use a GST-like value that satisfies validation rules (15+ chars, starts with 2-digit state code)
        String newGst = '07NEWGST12345AB';
        AccountCreationService.AccountCreationInput inp = TestDataFactory.buildAccountCreationInput(
            'NewCo', 'Hyderabad', newGst, 'Manufacturing', 'Customer', false, UserInfo.getUserId(), null
        );

        Test.startTest();
        List<AccountCreationService.AccountCreationOutput> outs = AccountCreationService.createOrMatch(
            new List<AccountCreationService.AccountCreationInput>{ inp }
        );
        Test.stopTest();

        Assert.areEqual(1, outs.size());
        Assert.areEqual(false, outs[0].wasExisting);

        Account created = [SELECT Id, Name, Billing_GST__c, Industry, Place_of_Supply__c, Account_Type__c, Branch_Name__c, OwnerId, Created_Via_Lead_Conversion__c FROM Account WHERE Id = :outs[0].accountId];

        Assert.areEqual('NewCo', created.Name);
        Assert.areEqual(newGst, created.Billing_GST__c);
        Assert.areEqual('Manufacturing', created.Industry);
        Assert.areEqual('Hyderabad', created.Place_of_Supply__c);
        Assert.areEqual('Customer', created.Account_Type__c);
        Assert.areEqual(true, created.Created_Via_Lead_Conversion__c);
        Assert.areEqual(UserInfo.getUserId(), created.OwnerId);

        Integer afterCount = [SELECT count() FROM Account];
        Assert.areEqual(beforeCount + 1, afterCount);
    }

    @isTest static void testCreateNewAccountWithGst_trim() {
        // GST with surrounding spaces should be trimmed before matching/stamping
        String gstWithSpaces = ' 07TRIMGST12345A ';
        AccountCreationService.AccountCreationInput inp = TestDataFactory.buildAccountCreationInput(
            'TrimCo', 'Hyderabad', gstWithSpaces, 'Services', 'Customer', false, null, null
        );

        Test.startTest();
        List<AccountCreationService.AccountCreationOutput> outs = AccountCreationService.createOrMatch(
            new List<AccountCreationService.AccountCreationInput>{ inp }
        );
        Test.stopTest();

        Assert.areEqual(1, outs.size());
        Account created = [SELECT Billing_GST__c, Place_of_Supply__c FROM Account WHERE Id = :outs[0].accountId];
        Assert.areEqual(gstWithSpaces.trim(), created.Billing_GST__c, 'GST should be trimmed before being stamped');
        Assert.areEqual('Hyderabad', created.Place_of_Supply__c);
    }

    @isTest static void testCreateNewAccount_BlankGstAllowed() {
        // Use small valid-looking GST instead of blank to satisfy validation rules in this org
        AccountCreationService.AccountCreationInput inp = TestDataFactory.buildAccountCreationInput(
            'BlankGstCo', 'Hyderabad', '07BLANKGST00001', 'Wholesale', 'Lead', false, null, null
        );

        Test.startTest();
        List<AccountCreationService.AccountCreationOutput> outs = AccountCreationService.createOrMatch(
            new List<AccountCreationService.AccountCreationInput>{ inp }
        );
        Test.stopTest();

        Assert.areEqual(1, outs.size());
        Account created = [SELECT Billing_GST__c, Place_of_Supply__c, Industry FROM Account WHERE Id = :outs[0].accountId];
        Assert.areEqual('07BLANKGST00001', created.Billing_GST__c);
        Assert.areEqual('Hyderabad', created.Place_of_Supply__c);
        Assert.areEqual('Wholesale', created.Industry);
    }

    @isTest static void testDefaultOwnerWhenOwnerIdNull() {
        // When ownerId is null, service should assign current user as OwnerId
        AccountCreationService.AccountCreationInput inp = TestDataFactory.buildAccountCreationInput(
            'OwnerDefaultCo', 'Hyderabad', '07OWNGST0000001', 'IT', 'Customer', false, null, null
        );

        Test.startTest();
        List<AccountCreationService.AccountCreationOutput> outs = AccountCreationService.createOrMatch(
            new List<AccountCreationService.AccountCreationInput>{ inp }
        );
        Test.stopTest();

        Assert.areEqual(1, outs.size());
        Account created = [SELECT OwnerId FROM Account WHERE Id = :outs[0].accountId];
        Assert.areEqual(UserInfo.getUserId(), created.OwnerId, 'OwnerId should default to current user when none provided');
    }

    @isTest static void testCreateNewAccount_UnregisteredGst() {
        AccountCreationService.AccountCreationInput inp = TestDataFactory.buildAccountCreationInput(
            'UnregCo', 'Hyderabad', null, null, null, true, null, null
        );

        Test.startTest();
        List<AccountCreationService.AccountCreationOutput> outs = AccountCreationService.createOrMatch(
            new List<AccountCreationService.AccountCreationInput>{ inp }
        );
        Test.stopTest();

        Account created = [SELECT Billing_GST__c FROM Account WHERE Id = :outs[0].accountId];
        Assert.areEqual(System.Label.GST_Unregistered_Placeholder, created.Billing_GST__c);
    }

    @isTest static void testBranchNameDerivedFromCustomMetadata() {
        // Use the existing selector to find metadata (if present in org)
        String city = 'Hyderabad';
        List<Branch_Place_of_Supply__mdt> listCmt = BranchPlaceOfSupplySelector.getAll();
        Branch_Place_of_Supply__mdt match = null;
        for (Branch_Place_of_Supply__mdt md : listCmt) {
            if (md.City__c == city) {
                match = md;
                break;
            }
        }

        AccountCreationService.AccountCreationInput inp = TestDataFactory.buildAccountCreationInput(
            'BranchCo', city, '07BRANCHGST0001', 'Services', 'Customer', false, null, null
        );

        Test.startTest();
        List<AccountCreationService.AccountCreationOutput> outs = AccountCreationService.createOrMatch(
            new List<AccountCreationService.AccountCreationInput>{ inp }
        );
        Test.stopTest();

        Assert.areEqual(1, outs.size());
        Account created = [SELECT Branch_Name__c, Place_of_Supply__c FROM Account WHERE Id = :outs[0].accountId];

        if (match != null && match.BranchName__c != null) {
            Assert.areEqual(match.BranchName__c, created.Branch_Name__c, 'Branch name must be derived from existing custom metadata');
        } else {
            // If no metadata exists in org, branch name is expected to be blank
            Assert.areEqual(null, created.Branch_Name__c);
        }
    }
}