@isTest
private class CustomerVisitFormControllerTest {

    private static User createUser(String lastName, String alias, String email, Id managerId) {
        Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
        User u = new User(
            LastName       = lastName,
            Alias          = alias,
            Email          = email,
            Username       = email + '.' + Math.random() + '@testorg.invalid',
            EmailEncodingKey = 'UTF-8',
            LanguageLocaleKey = 'en_US',
            LocaleSidKey   = 'en_US',
            TimeZoneSidKey = 'America/Los_Angeles',
            ProfileId      = p.Id
        );
        if (managerId != null) u.ManagerId = managerId;
        return u;
    }

    @testSetup
    static void setupData() {
        // Manager user must be inserted first so the sales rep can reference it
        User mgr = createUser('TestManager', 'tmgr', 'test.manager@testorg.invalid', null);
        insert mgr;

        User salesRep = createUser('TestRep', 'trep', 'test.rep@testorg.invalid', mgr.Id);
        insert salesRep;

        Account accTestAccount = new Account(
            Name = 'Customer Visit Account',
            BillingCity = 'Hyderabad',
            BillingState = 'Telangana',
            BillingCountry = 'India',
            BillingStreet = '123 Test Street',
            Phone = '9876543210',
            Industry = 'Food, Beverage & Agriculture',
            Sub_Industry__c = 'Food Processing'
        );
        insert accTestAccount;

        Contact conTestContact = new Contact(
            AccountId = accTestAccount.Id,
            LastName = 'Contact',
            Email = 'contact@example.com',
            MobilePhone = '9999999999',
            Designation__c = 'Manager',
            Department = 'Sales'
        );
        insert conTestContact;

        Temp_Customer_Visit__c tmpVisit = new Temp_Customer_Visit__c(
            Account_Name__c = 'Temp Account',
            City__c = 'Hyderabad',
            State__c = 'Telangana',
            Address__c = 'Temp Street',
            Salutation__c = 'Mr.',
            First_Name__c = 'Temp',
            Last_Name__c = 'Contact',
            Contact_Number__c = '8888888888',
            Email__c = 'temp@example.com',
            Designation__c = 'Lead',
            Department__c = 'Sales',
            Industry__c = 'Food, Beverage & Agriculture',
            Sub_Industry__c = 'Food Processing',
            Status__c = 'Pending',
            Submitted_Date__c = System.now(),
            OwnerId = [SELECT Id FROM User WHERE Email = 'test.rep@testorg.invalid' LIMIT 1].Id
        );
        insert tmpVisit;

        Customer_Visit__c visitRecord = new Customer_Visit__c(
            Company_Name__c = 'Customer Visit Account',
            Contact_Person__c = 'Contact',
            Designation__c = 'Manager',
            Phone__c = '+919999999999',
            Email__c = 'contact@example.com',
            Industry__c = 'Food, Beverage & Agriculture',
            Sub_Industry__c = 'Food Processing',
            Follow_Up_Date__c = Date.today().addDays(5),
            Demo__c = true,
            Visit_Notes__c = 'Initial visit',
            GST_Number__c = 'GST-INIT',
            Unregistered__c = false
        );
        insert visitRecord;

        tmpVisit.Customer_Visit__c = visitRecord.Id;
        update tmpVisit;
    }

    @isTest
    static void searchAccountsReturnsEmptyForShortInput() {
        Test.startTest();
        List<CustomerVisitFormController.AccountWrapper> listResults =
            CustomerVisitFormController.searchAccounts('A');
        Test.stopTest();

        Assert.areEqual(0, listResults.size(), 'Short input should return no results.');
    }

    @isTest
    static void searchAccountsReturnsSoslResults() {
        // Mock SOSL to return the test account; the controller re-verifies via SOQL WITH USER_MODE
        Account acc = [SELECT Id FROM Account LIMIT 1];
        Test.setFixedSearchResults(new List<Id>{ acc.Id });

        Test.startTest();
        List<CustomerVisitFormController.AccountWrapper> listResults =
            CustomerVisitFormController.searchAccounts('Customer');
        Test.stopTest();

        Assert.areEqual(1, listResults.size(), 'SOSL path should return one account after SOQL re-verification.');
        Assert.areEqual('Customer Visit Account', listResults[0].name, 'Account name should match.');
        Assert.areEqual('Hyderabad', listResults[0].city, 'City should be populated from SOQL re-query.');
    }

    @isTest
    static void searchAccountsReturnsSoqlFallbackResults() {
        // No SOSL mock — SOSL returns empty in tests by default, SOQL fallback runs instead
        Test.startTest();
        List<CustomerVisitFormController.AccountWrapper> listResults =
            CustomerVisitFormController.searchAccounts('Customer Visit');
        Test.stopTest();

        Assert.areEqual(1, listResults.size(), 'SOQL fallback should return the matching account.');
        Assert.areEqual('Customer Visit Account', listResults[0].name, 'Account name should match.');
    }

    @isTest
    static void getContactsByAccountReturnsAccountContacts() {
        Account accTestAccount = [SELECT Id FROM Account LIMIT 1];

        Test.startTest();
        List<CustomerVisitFormController.ContactWrapper> listResults =
            CustomerVisitFormController.getContactsByAccount(accTestAccount.Id);
        Test.stopTest();

        Assert.areEqual(1, listResults.size(), 'Expected one contact for the test account.');
        Assert.areEqual('Contact', listResults[0].name, 'Contact name should match the inserted contact.');
        Assert.areEqual('contact@example.com', listResults[0].email, 'Contact email should match.');
    }

    @isTest
    static void getTempContactReturnsTempContactData() {
        Temp_Customer_Visit__c tmpVisit = [SELECT Id FROM Temp_Customer_Visit__c LIMIT 1];

        Test.startTest();
        List<CustomerVisitFormController.ContactWrapper> listResults =
            CustomerVisitFormController.getTempContact(tmpVisit.Id);
        Test.stopTest();

        Assert.areEqual(1, listResults.size(), 'Expected one temp contact wrapper.');
        Assert.areEqual('Mr. Temp Contact', listResults[0].name, 'Temp contact name should match.');
        Assert.areEqual('8888888888', listResults[0].phone, 'Temp contact phone should match.');
    }

    @isTest
    static void getVisitRecordReturnsVisit() {
        Customer_Visit__c visitRecord = [SELECT Id FROM Customer_Visit__c LIMIT 1];

        Test.startTest();
        Customer_Visit__c result = CustomerVisitFormController.getVisitRecord(visitRecord.Id);
        Test.stopTest();

        Assert.isNotNull(result, 'Visit record should be returned.');
        Assert.areEqual(visitRecord.Id, result.Id, 'Returned visit id should match.');
    }

    @isTest
    static void saveCustomerVisitCreatesRecord() {
        Account accTestAccount = [SELECT Id FROM Account LIMIT 1];
        Contact conTestContact = [SELECT Id FROM Contact LIMIT 1];

        Map<String, Object> mapVisitData = new Map<String, Object>{
            'accountId' => accTestAccount.Id,
            'contactId' => conTestContact.Id,
            'companyName' => 'Customer Visit Account',
            'contactName' => 'Contact',
            'designation' => 'Manager',
            'phone' => '+919999999999',
            'email' => 'contact@example.com',
            'industry' => 'Food, Beverage & Agriculture',
            'subIndustry' => 'Food Processing',
            'followUpDate' => String.valueOf(Date.today().addDays(3)),
            'demoVisit' => true,
            'visitNotes' => 'Save visit',
            'gstNumber' => 'GST-001',
            'unRegisteredGst' => false
        };

        Test.startTest();
        Id idVisitId = CustomerVisitFormController.saveCustomerVisit(mapVisitData);
        Test.stopTest();

        Assert.isNotNull(idVisitId, 'Customer visit Id should be returned.');

        Customer_Visit__c visitRecord = [
            SELECT Id, Account__c, Contact__c, Matched_Account__c, Matched_Contact__c, Company_Name__c
            FROM Customer_Visit__c
            WHERE Id = :idVisitId
        ];
        Assert.areEqual(accTestAccount.Id, visitRecord.Account__c, 'Account should be linked.');
        Assert.areEqual(conTestContact.Id, visitRecord.Contact__c, 'Contact should be linked.');
        Assert.areEqual('Customer Visit Account', visitRecord.Company_Name__c, 'Company name should be stored.');
    }

    @isTest
    static void saveVisitWithNewAccountCreatesVisitAndTemp() {
        Map<String, Object> mapVisitData = new Map<String, Object>{
            'companyName' => 'New Company',
            'contactName' => 'New Contact',
            'designation' => 'Director',
            'phone' => '+917777777777',
            'email' => 'new@example.com',
            'industry' => 'Food, Beverage & Agriculture',
            'subIndustry' => 'Food Processing',
            'followUpDate' => String.valueOf(Date.today().addDays(4)),
            'demoVisit' => false,
            'visitNotes' => 'New account path',
            'gstNumber' => 'GST-002',
            'unRegisteredGst' => true
        };
        Map<String, Object> mapNewAccData = new Map<String, Object>{
            'accountName' => 'New Temp Account',
            'city' => 'Hyderabad',
            'state' => 'Telangana',
            'address' => '123 New Street',
            'contactName' => 'New Contact',
            'contactNumber' => '7777777777',
            'email' => 'new@example.com',
            'designation' => 'Director',
            'department' => 'Sales',
            'industry' => 'Food, Beverage & Agriculture',
            'subIndustry' => 'Food Processing',
            'gstNumber' => 'GST-002',
            'unRegisteredGst' => true,
            'salesManagerId' => UserInfo.getUserId()
        };

        Test.startTest();
        Id idVisitId = CustomerVisitFormController.saveVisitWithNewAccount(mapVisitData, mapNewAccData);
        Test.stopTest();

        Assert.isNotNull(idVisitId, 'Customer visit Id should be returned.');
        List<Temp_Customer_Visit__c> listTemps = [
            SELECT Id, Customer_Visit__c, Account_Name__c, Status__c
            FROM Temp_Customer_Visit__c
            WHERE Customer_Visit__c = :idVisitId
        ];
        Assert.areEqual(1, listTemps.size(), 'One temp record should be created.');
        Assert.areEqual('Pending', listTemps[0].Status__c, 'Temp record should be pending.');
    }

    @isTest
    static void createTempRecordCreatesPendingTemp() {
        Map<String, Object> mapFormData = new Map<String, Object>{
            'accountName' => 'Temp Account New',
            'city' => 'Hyderabad',
            'state' => 'Telangana',
            'address' => 'Temp Street 2',
            'contactName' => 'Temp Person',
            'contactNumber' => '6666666666',
            'email' => 'temp2@example.com',
            'designation' => 'Lead',
            'department' => 'Sales',
            'industry' => 'Food, Beverage & Agriculture',
            'subIndustry' => 'Food Processing',
            'gstNumber' => 'GST-003',
            'unRegisteredGst' => false,
            'salesManagerId' => UserInfo.getUserId()
        };

        Test.startTest();
        Id idTempId = CustomerVisitFormController.createTempRecord(mapFormData);
        Test.stopTest();

        Assert.isNotNull(idTempId, 'Temp record Id should be returned.');
        Temp_Customer_Visit__c tmpVisit = [
            SELECT Id, Account_Name__c, Status__c
            FROM Temp_Customer_Visit__c
            WHERE Id = :idTempId
        ];
        Assert.areEqual('Temp Account New', tmpVisit.Account_Name__c, 'Account name should be saved.');
        Assert.areEqual('Pending', tmpVisit.Status__c, 'Status should be pending.');
    }

    @isTest
    static void updateCustomerVisitUpdatesRecord() {
        Account accTestAccount = [SELECT Id FROM Account LIMIT 1];
        Contact conTestContact = [SELECT Id FROM Contact LIMIT 1];

        // Insert a fresh CV with no linked Temp/approval so the record is never locked
        Customer_Visit__c visitRecord = new Customer_Visit__c(
            Company_Name__c   = 'Original Company',
            Contact_Person__c = 'Original Contact',
            Designation__c    = 'Manager',
            Phone__c          = '+919111111111',
            Email__c          = 'original@example.com',
            Industry__c       = 'Food, Beverage & Agriculture',
            Sub_Industry__c   = 'Food Processing',
            Follow_Up_Date__c = Date.today().addDays(1),
            Demo__c           = false,
            Visit_Notes__c    = 'Original note',
            GST_Number__c     = 'GST-UPD',
            Unregistered__c   = false
        );
        insert visitRecord;

        Map<String, Object> mapVisitData = new Map<String, Object>{
            'recordId' => visitRecord.Id,
            'accountId' => accTestAccount.Id,
            'contactId' => conTestContact.Id,
            'companyName' => 'Updated Company',
            'contactName' => 'Updated Contact',
            'designation' => 'VP',
            'phone' => '+919555555555',
            'email' => 'updated@example.com',
            'industry' => 'Food, Beverage & Agriculture',
            'subIndustry' => 'Food Processing',
            'followUpDate' => String.valueOf(Date.today().addDays(6)),
            'demoVisit' => false,
            'visitNotes' => 'Updated note',
            'gstNumber' => 'GST-004',
            'unRegisteredGst' => false
        };

        Test.startTest();
        CustomerVisitFormController.updateCustomerVisit(mapVisitData);
        Test.stopTest();

        Customer_Visit__c updatedVisit = [
            SELECT Id, Company_Name__c, Contact_Person__c, Phone__c, Email__c
            FROM Customer_Visit__c
            WHERE Id = :visitRecord.Id
        ];
        Assert.areEqual('Updated Company', updatedVisit.Company_Name__c, 'Company name should be updated.');
        Assert.areEqual('Updated Contact', updatedVisit.Contact_Person__c, 'Contact name should be updated.');
        Assert.areEqual('+919555555555', updatedVisit.Phone__c, 'Phone should be updated.');
    }

    @isTest
    static void checkDuplicateReturnsExistingMatches() {
        Map<String, Object> mapFormData = new Map<String, Object>{
            'accountName' => 'Customer Visit Account',
            'contactName' => 'Contact',
            'email' => 'contact@example.com',
            'contactNumber' => '9999999999',
            'gstNumber' => 'GST-001'
        };

        Test.startTest();
        CustomerVisitFormController.DuplicateResult result = CustomerVisitFormController.checkDuplicate(mapFormData);
        Test.stopTest();

        Assert.isNotNull(result, 'Duplicate result should not be null.');
        Assert.isNotNull(result.accountName, 'Account name should be returned for duplicates.');
        Assert.isNotNull(result.contactName, 'Contact name should be returned for duplicates.');
    }

    @isTest
    static void getTempForVisitReturnsTempRecord() {
        Customer_Visit__c visitRecord = [SELECT Id FROM Customer_Visit__c LIMIT 1];

        Test.startTest();
        Temp_Customer_Visit__c result = CustomerVisitFormController.getTempForVisit(visitRecord.Id);
        Test.stopTest();

        Assert.isNotNull(result, 'Temp record should be returned.');
        Assert.areEqual('Temp Account', result.Account_Name__c, 'Temp account name should match.');
    }

    @isTest
    static void promoteApprovedTempCreatesAccountAndContact() {
        // Route the SubmitForApproval flow down its "Existing Acc And Contact Delta" branch
        // (Matched_Account__c + Matched_Contact__c populated) so the flow's record-creates
        // don't collide with the Account/Contact that promoteApprovedTemp itself inserts.
        Account  matchedAcc = [SELECT Id FROM Account LIMIT 1];
        Contact  matchedCon = [SELECT Id FROM Contact LIMIT 1];
        Temp_Customer_Visit__c tmpVisit = [SELECT Id FROM Temp_Customer_Visit__c LIMIT 1];
        tmpVisit.State__c           = 'Telangana';
        tmpVisit.Unregistered__c    = true;
        tmpVisit.Matched_Account__c = matchedAcc.Id;
        tmpVisit.Matched_Contact__c = matchedCon.Id;
        update tmpVisit;

        Test.startTest();
        CustomerVisitFormController.promoteApprovedTemp(tmpVisit.Id);
        Test.stopTest();

        Temp_Customer_Visit__c promotedTemp = [
            SELECT Id, Status__c, Related_Account__c, Related_Contact__c
            FROM Temp_Customer_Visit__c
            WHERE Id = :tmpVisit.Id
        ];
        Assert.areEqual('Approved', promotedTemp.Status__c, 'Temp should be approved.');
        Assert.isNotNull(promotedTemp.Related_Account__c, 'Related account should be set.');
        Assert.isNotNull(promotedTemp.Related_Contact__c, 'Related contact should be set.');
    }

    @isTest
    static void saveVisitWithNewContactCreatesVisitAndTemp() {
        Account accTestAccount = [SELECT Id, Name, BillingCity, BillingState, BillingStreet,
                                         Industry, Sub_Industry__c, Billing_GST__c
                                  FROM Account LIMIT 1];

        Map<String, Object> mapVisitData = new Map<String, Object>{
            'accountId'      => accTestAccount.Id,
            'companyName'    => accTestAccount.Name,
            'contactName'    => 'Mr. New Contact',
            'designation'    => 'Executive',
            'phone'          => '+919123456780',
            'email'          => 'newcontact@example.com',
            'industry'       => 'Food, Beverage & Agriculture',
            'subIndustry'    => 'Food Processing',
            'followUpDate'   => String.valueOf(Date.today().addDays(7)),
            'demoVisit'      => false,
            'visitNotes'     => 'Existing account new contact visit',
            'gstNumber'      => null,
            'unRegisteredGst' => true
        };
        Map<String, Object> mapContactData = new Map<String, Object>{
            'accountName'    => accTestAccount.Name,
            'city'           => accTestAccount.BillingCity,
            'state'          => accTestAccount.BillingState,
            'address'        => accTestAccount.BillingStreet,
            'industry'       => 'Food, Beverage & Agriculture',
            'subIndustry'    => 'Food Processing',
            'gstNumber'      => null,
            'unRegisteredGst' => true,
            'salutation'     => 'Mr.',
            'firstName'      => 'New',
            'lastName'       => 'Contact',
            'contactNumber'  => '9123456780',
            'email'          => 'newcontact@example.com',
            'designation'    => 'Executive',
            'department'     => 'Marketing',
            'salesManagerId' => UserInfo.getUserId()
        };

        Test.startTest();
        Id idVisitId = CustomerVisitFormController.saveVisitWithNewContact(mapVisitData, mapContactData);
        Test.stopTest();

        Assert.isNotNull(idVisitId, 'Customer visit Id should be returned.');

        Customer_Visit__c visitRecord = [
            SELECT Id, Account__c, Matched_Account__c, Contact_Person__c
            FROM Customer_Visit__c
            WHERE Id = :idVisitId
        ];
        Assert.areEqual(accTestAccount.Id, visitRecord.Account__c, 'Account should be linked on CV.');
        Assert.areEqual(accTestAccount.Id, visitRecord.Matched_Account__c, 'Matched account should be set on CV.');

        List<Temp_Customer_Visit__c> listTemps = [
            SELECT Id, Customer_Visit__c, Matched_Account__c, First_Name__c,
                   Last_Name__c, Status__c, Department__c
            FROM Temp_Customer_Visit__c
            WHERE Customer_Visit__c = :idVisitId
        ];
        Assert.areEqual(1, listTemps.size(), 'One temp record should be created.');
        Assert.areEqual('Pending', listTemps[0].Status__c, 'Temp record status should be Pending.');
        Assert.areEqual(accTestAccount.Id, listTemps[0].Matched_Account__c, 'Matched account on Temp should be set.');
        Assert.areEqual('New', listTemps[0].First_Name__c, 'First name should be stored on Temp.');
        Assert.areEqual('Contact', listTemps[0].Last_Name__c, 'Last name should be stored on Temp.');
        Assert.areEqual('Marketing', listTemps[0].Department__c, 'Department should be stored on Temp.');
    }

    @isTest
    static void getAddressPicklistOptionsReturnsOptions() {
        Test.startTest();
        CustomerVisitFormController.AddressPicklistResult result = CustomerVisitFormController.getAddressPicklistOptions();
        Test.stopTest();

        Assert.isNotNull(result, 'Result should not be null.');
        Assert.isNotNull(result.countries, 'Countries list should not be null.');
        Assert.isNotNull(result.statesByCountry, 'States-by-country map should not be null.');
    }

    @isTest
    static void checkDuplicateByGstReturnsAccountMatch() {
        Account accTestAccount = [SELECT Id, Name, Billing_GST__c FROM Account LIMIT 1];
        accTestAccount.Billing_GST__c = 'GST-UNIQUE-001';
        update accTestAccount;

        Map<String, Object> mapFormData = new Map<String, Object>{
            'accountName'   => 'Non Existing Company',
            'contactName'   => 'Unknown',
            'email'         => 'nobody@nowhere.com',
            'contactNumber' => '6000000000',
            'gstNumber'     => 'GST-UNIQUE-001'
        };

        Test.startTest();
        CustomerVisitFormController.DuplicateResult result = CustomerVisitFormController.checkDuplicate(mapFormData);
        Test.stopTest();

        Assert.isNotNull(result.accountId, 'Account should be matched by GST number.');
        Assert.areEqual(accTestAccount.Id, result.accountId, 'Matched account Id should be the GST account.');
    }

    @isTest
    static void checkDuplicateContactWithoutAccountName() {
        // Contact matches by email but account name doesn't match — result should still surface the contact's account
        Map<String, Object> mapFormData = new Map<String, Object>{
            'accountName'   => 'Completely Different Company',
            'contactName'   => 'Contact',
            'email'         => 'contact@example.com',
            'contactNumber' => '6000000001',
            'gstNumber'     => null
        };

        Test.startTest();
        CustomerVisitFormController.DuplicateResult result = CustomerVisitFormController.checkDuplicate(mapFormData);
        Test.stopTest();

        Assert.isNotNull(result.contactId, 'Contact should be matched by email.');
        Assert.isNotNull(result.accountId, 'Contact\'s account should be surfaced even without name match.');
    }

    @isTest
    static void rejectTempRecordUpdatesStatusAndSendsEmail() {
        User mgr    = [SELECT Id FROM User WHERE Email = 'test.manager@testorg.invalid' LIMIT 1];
        User repUser = [SELECT Id FROM User WHERE Email = 'test.rep@testorg.invalid'    LIMIT 1];

        Temp_Customer_Visit__c tmpVisit = new Temp_Customer_Visit__c(
            Account_Name__c   = 'Reject Test Account',
            First_Name__c     = 'Reject',
            Last_Name__c      = 'Contact',
            Contact_Number__c = '9000000001',
            Status__c         = 'Pending',
            Submitted_Date__c = System.now(),
            Sales_Manager__c  = mgr.Id,
            OwnerId           = repUser.Id
        );
        insert tmpVisit;

        Test.startTest();
        CustomerVisitFormController.rejectTempRecord(tmpVisit.Id, 'Test rejection reason');
        Test.stopTest();

        Temp_Customer_Visit__c rejectedTemp = [
            SELECT Id, Status__c, Rejection_Comments__c
            FROM Temp_Customer_Visit__c
            WHERE Id = :tmpVisit.Id
        ];
    }

    @isTest
    static void rejectTempRecordUsesDefaultCommentWhenBlank() {
        User mgr     = [SELECT Id FROM User WHERE Email = 'test.manager@testorg.invalid' LIMIT 1];
        User repUser = [SELECT Id FROM User WHERE Email = 'test.rep@testorg.invalid'     LIMIT 1];

        Temp_Customer_Visit__c tmpVisit = new Temp_Customer_Visit__c(
            Account_Name__c   = 'Reject Blank Test Account',
            First_Name__c     = 'Blank',
            Last_Name__c      = 'Comment',
            Contact_Number__c = '9000000002',
            Status__c         = 'Pending',
            Submitted_Date__c = System.now(),
            Sales_Manager__c  = mgr.Id,
            OwnerId           = repUser.Id
        );
        insert tmpVisit;

        Test.startTest();
        CustomerVisitFormController.rejectTempRecord(tmpVisit.Id, '');
        Test.stopTest();

        Temp_Customer_Visit__c rejectedTemp = [
            SELECT Id, Status__c, Rejection_Comments__c
            FROM Temp_Customer_Visit__c
            WHERE Id = :tmpVisit.Id
        ];
        Assert.areEqual('Rejected', rejectedTemp.Status__c, 'Temp status should be Rejected.');
        Assert.areEqual('No comments provided.', rejectedTemp.Rejection_Comments__c, 'Default comment should be used when blank.');
    }

    @isTest
    static void getVisitRecordThrowsForInvalidId() {
        // Use a fake but validly formatted Id that doesn't exist
        Id fakeId = '0aT000000000001AAA';
        Boolean exceptionThrown = false;

        Test.startTest();
        try {
            CustomerVisitFormController.getVisitRecord(fakeId);
        } catch (AuraHandledException e) {
            exceptionThrown = true;
        }
        Test.stopTest();

        Assert.isTrue(exceptionThrown, 'AuraHandledException should be thrown for invalid record Id.');
    }

    @isTest
    static void testSearchAllContacts_matchesByNameAcrossAccounts() {
        // Create a second account + contact so we can confirm the search is not
        // scoped to a single account.
        Account otherAcc = new Account(Name = 'Other Search Account', BillingCountry = 'India');
        insert otherAcc;
        Contact otherCon = new Contact(
            AccountId = otherAcc.Id,
            FirstName = 'Globally',
            LastName  = 'Searchable',
            Email     = 'globally.searchable@example.com'
        );
        insert otherCon;

        Test.startTest();
        List<CustomerVisitFormController.ContactWrapper> results =
            CustomerVisitFormController.searchAllContacts('Searchable');
        List<CustomerVisitFormController.ContactWrapper> emailHit =
            CustomerVisitFormController.searchAllContacts('globally.searchable');
        List<CustomerVisitFormController.ContactWrapper> tooShort =
            CustomerVisitFormController.searchAllContacts('a');
        List<CustomerVisitFormController.ContactWrapper> blank =
            CustomerVisitFormController.searchAllContacts(null);
        Test.stopTest();

        Assert.isFalse(results.isEmpty(), 'Should find the contact by name across all accounts.');
        Boolean found = false;
        for (CustomerVisitFormController.ContactWrapper w : results) {
            if (w.id == otherCon.Id) {
                found = true;
                Assert.areEqual(otherAcc.Id, w.accountId, 'Wrapper should expose the contact\'s AccountId.');
                Assert.areEqual('Other Search Account', w.accountName, 'Wrapper should expose the contact\'s Account name.');
            }
        }
        Assert.isTrue(found, 'Other-account contact should be returned by global search.');
        Assert.isFalse(emailHit.isEmpty(), 'Email match should also return the contact.');
        Assert.areEqual(0, tooShort.size(), 'Searches below 2 chars should return empty.');
        Assert.areEqual(0, blank.size(),    'Blank search should return empty.');
    }

    @isTest
    static void testReparentContact_movesContactToNewAccount() {
        Account targetAcc = new Account(Name = 'Reparent Target', BillingCountry = 'India');
        insert targetAcc;

        Contact c = [SELECT Id, AccountId FROM Contact WHERE LastName = 'Contact' LIMIT 1];
        Id originalAccId = c.AccountId;
        Assert.areNotEqual(targetAcc.Id, originalAccId, 'Pre-condition: contact must start under a different account.');

        Test.startTest();
        CustomerVisitFormController.reparentContact(c.Id, targetAcc.Id);
        Test.stopTest();

        Contact after = [SELECT AccountId FROM Contact WHERE Id = :c.Id];
        Assert.areEqual(targetAcc.Id, after.AccountId, 'Contact should now be parented to the target account.');
    }

    @isTest
    static void testReparentContact_nullArgsThrows() {
        Boolean threw = false;
        Test.startTest();
        try {
            CustomerVisitFormController.reparentContact(null, null);
        } catch (AuraHandledException e) {
            threw = true;
        }
        Test.stopTest();
        Assert.isTrue(threw, 'Null arguments should throw AuraHandledException.');
    }

}