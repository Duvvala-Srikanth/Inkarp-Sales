@IsTest
private class StageLeadPreparationServiceTest {

    @IsTest
    static void createsPreparedAccountAndContactForApprovedDisqualifiedLead() {
        Lead leadRecord = createStageLead(
            'Disqualified',
            '10AAAAA0000A1ZA',
            'prepare.one@example.com',
            '9000000001',
            'Approved'
        );

        Test.startTest();
        StageLeadPreparationService.PreparedRecordResult result =
            StageLeadPreparationService.createAccountAndContact(leadRecord.Id);
        Test.stopTest();

        System.assertNotEquals(null, result.accountId);
        System.assertNotEquals(null, result.contactId);
        System.assertEquals(false, result.accountWasExisting);
        System.assertEquals(false, result.contactWasExisting);

        Account preparedAccount = [
            SELECT Billing_GST__c, Created_Via_Lead_Conversion__c
            FROM Account
            WHERE Id = :result.accountId
        ];
        System.assertEquals(leadRecord.GST_No__c, preparedAccount.Billing_GST__c);
        System.assertEquals(true, preparedAccount.Created_Via_Lead_Conversion__c);

        Contact preparedContact = [
            SELECT AccountId, Email, MobilePhone, Created_Via_Lead_Conversion__c
            FROM Contact
            WHERE Id = :result.contactId
        ];
        System.assertEquals(result.accountId, preparedContact.AccountId);
        System.assertEquals(leadRecord.Email, preparedContact.Email);
        System.assertEquals(leadRecord.MobilePhone, preparedContact.MobilePhone);
        System.assertEquals(true, preparedContact.Created_Via_Lead_Conversion__c);
    }

    @IsTest
    static void reusesExistingPreparedAccountAndContactWithoutApprovalForExistingGst() {
        String gstNumber = '10BBBBB1111B1ZB';
        String email = 'reuse.one@example.com';
        String mobile = '9000000002';

        Account existingAccount = new Account(
            Name = 'Existing Prepared Account',
            Billing_GST__c = gstNumber,
            Created_Via_Lead_Conversion__c = true
        );
        insert existingAccount;

        Contact existingContact = new Contact(
            AccountId = existingAccount.Id,
            FirstName = 'Reuse',
            LastName = 'Contact',
            Email = email,
            MobilePhone = mobile,
            Created_Via_Lead_Conversion__c = true
        );
        insert existingContact;

        Lead leadRecord = createStageLead('Disqualified', gstNumber, email, mobile, null);

        Test.startTest();
        StageLeadPreparationService.PreparedRecordResult result =
            StageLeadPreparationService.createAccountAndContact(leadRecord.Id);
        Test.stopTest();

        System.assertEquals(existingAccount.Id, result.accountId);
        System.assertEquals(existingContact.Id, result.contactId);
        System.assertEquals(true, result.accountWasExisting);
        System.assertEquals(true, result.contactWasExisting);
    }

    @IsTest
    static void requiresApprovalBeforePreparationWhenGstIsNew() {
        Lead leadRecord = createStageLead(
            'Disqualified',
            '10CCCCC2222C1ZC',
            'prepare.block@example.com',
            '9000000003',
            null
        );

        try {
            Test.startTest();
            StageLeadPreparationService.createAccountAndContact(leadRecord.Id);
            Test.stopTest();
            System.assert(false, 'Expected stage preparation to require approval.');
        } catch (AuraHandledException ex) {
            Test.stopTest();
            System.assert(ex != null, 'Expected AuraHandledException to be thrown when approval is missing.');
        }
    }

    @IsTest
    static void requiresApprovalBeforePreparationWhenNoGstExists() {
        Lead leadRecord = createStageLead(
            'On Hold',
            null,
            'prepare.nogst@example.com',
            '9000000004',
            null
        );

        try {
            Test.startTest();
            StageLeadPreparationService.createAccountAndContact(leadRecord.Id);
            Test.stopTest();
            System.assert(false, 'Expected stage preparation to require approval when no GST exists.');
        } catch (AuraHandledException ex) {
            Test.stopTest();
            System.assert(ex != null, 'Expected AuraHandledException to be thrown when approval is missing.');
        }
    }

    private static Lead createStageLead(
        String statusValue,
        String gstNumber,
        String email,
        String mobile,
        String approvalStatus
    ) {
        Account principalAccount = new Account(Name = 'Principal ' + mobile);
        insert principalAccount;

        Lead leadRecord = new Lead(
            FirstName = 'Test',
            LastName = 'Lead ' + mobile,
            Company = 'Test Company ' + mobile,
            Job_Title__c = 'Manager',
            Email = email,
            MobilePhone = mobile,
            STD_Code__c = '120',
            Status = 'New',
            LeadSource = 'Phone',
            Industry = 'Industry',
            Customer_Type__c = 'Government',
            Rating = 'Hot',
            Purchase_Plan__c = 'Future (3-6 months)',
            Principals__c = principalAccount.Name,
            Place_of_Supply__c = 'Hyderabad',
            GST_No__c = gstNumber,
            Conversion_Approval_Status__c = approvalStatus
        );

        if (statusValue == 'On Hold') {
            leadRecord.Hold_Reason__c = 'Waiting';
            leadRecord.Follow_Up_Date__c = Date.today().addDays(7);
        } else if (statusValue == 'Disqualified') {
            leadRecord.Disqualified_Reason__c = 'No response';
        } else if (statusValue == 'Closed - Not Converted') {
            leadRecord.Lost_Reason__c = 'Budget issue';
        }

        insert leadRecord;
        if (statusValue != 'New') {
            leadRecord.Status = statusValue;
            update leadRecord;
        }
        return [SELECT Id, Email, MobilePhone, GST_No__c, Status, Conversion_Approval_Status__c FROM Lead WHERE Id = :leadRecord.Id];
    }
}