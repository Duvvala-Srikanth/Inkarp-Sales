@isTest
private class LeadStatusPathControllerTest {

    @isTest
    static void updatesLeadToNextSequentialStatus() {
        Lead leadRecord = createLead('New');

        Test.startTest();
        LeadStatusPathController.StatusUpdateResult result =
            LeadStatusPathController.updateLeadStatus(leadRecord.Id, 'Contact Attempted');
        Test.stopTest();

        Assert.areEqual('New', result.previousStatus, 'Previous status should match the original lead status.');
        Assert.areEqual('Contact Attempted', result.currentStatus, 'Current status should reflect the target status.');

        Lead refreshedLead = [SELECT Status FROM Lead WHERE Id = :leadRecord.Id];
        Assert.areEqual('Contact Attempted', refreshedLead.Status, 'Lead status should be updated in the database.');
    }

    @isTest
    static void allowsDirectMoveToDisqualified() {
        Lead leadRecord = createLead('New');
        leadRecord.Lost_Reason__c = 'No response';
        update leadRecord;

        Test.startTest();
        LeadStatusPathController.StatusUpdateResult result =
            LeadStatusPathController.updateLeadStatus(leadRecord.Id, 'Disqualified');
        Test.stopTest();

        Assert.areEqual('Disqualified', result.currentStatus, 'Current status should be Disqualified.');
    }

    @isTest
    static void preservesApprovalAcrossStagePreparationStatuses() {
        Lead leadRecord = createLead('On Hold');
        leadRecord.Hold_Reason__c = 'Waiting';
        leadRecord.Follow_Up_Date__c = Date.today().addDays(7);
        leadRecord.Conversion_Approval_Status__c = 'Approved';
        update leadRecord;

        Test.startTest();
        LeadStatusPathController.StatusUpdateResult result =
            LeadStatusPathController.updateLeadStatus(leadRecord.Id, 'Disqualified');
        Test.stopTest();

        Assert.areEqual('On Hold', result.previousStatus, 'Previous status should be On Hold.');
        Assert.areEqual('Disqualified', result.currentStatus, 'Current status should be Disqualified.');

        Lead refreshedLead = [
            SELECT Status, Conversion_Approval_Status__c
            FROM Lead
            WHERE Id = :leadRecord.Id
        ];
        Assert.areEqual('Disqualified', refreshedLead.Status, 'Lead status should be updated.');
        Assert.areEqual('Approved', refreshedLead.Conversion_Approval_Status__c, 'Approved value should be preserved.');
    }

    @isTest
    static void resetsApprovalWhenEnteringFirstStagePreparationStatus() {
        Lead leadRecord = createLead('Proposal Shared');
        leadRecord.Conversion_Approval_Status__c = 'Approved';
        leadRecord.Hold_Reason__c = 'Waiting';
        leadRecord.Follow_Up_Date__c = Date.today().addDays(7);
        update leadRecord;

        Test.startTest();
        LeadStatusPathController.StatusUpdateResult result =
            LeadStatusPathController.updateLeadStatus(leadRecord.Id, 'On Hold');
        Test.stopTest();

        Assert.areEqual('Proposal Shared', result.previousStatus, 'Previous status should be Proposal Shared.');
        Assert.areEqual('On Hold', result.currentStatus, 'Current status should be On Hold.');

        Lead refreshedLead = [
            SELECT Status, Conversion_Approval_Status__c
            FROM Lead
            WHERE Id = :leadRecord.Id
        ];
        Assert.areEqual('On Hold', refreshedLead.Status, 'Lead status should be updated to On Hold.');
        Assert.isNull(refreshedLead.Conversion_Approval_Status__c, 'Approval status should be cleared.');
    }

    @isTest
    static void resetsRejectedApprovalAcrossStagePreparationStatuses() {
        Lead leadRecord = createLead('On Hold');
        leadRecord.Hold_Reason__c = 'Waiting';
        leadRecord.Follow_Up_Date__c = Date.today().addDays(7);
        leadRecord.Conversion_Approval_Status__c = 'Rejected';
        update leadRecord;

        Test.startTest();
        LeadStatusPathController.StatusUpdateResult result =
            LeadStatusPathController.updateLeadStatus(leadRecord.Id, 'Disqualified');
        Test.stopTest();

        Assert.areEqual('On Hold', result.previousStatus, 'Previous status should be On Hold.');
        Assert.areEqual('Disqualified', result.currentStatus, 'Current status should be Disqualified.');

        Lead refreshedLead = [
            SELECT Status, Conversion_Approval_Status__c
            FROM Lead
            WHERE Id = :leadRecord.Id
        ];
        Assert.areEqual('Disqualified', refreshedLead.Status, 'Lead status should be updated to Disqualified.');
        Assert.isNull(refreshedLead.Conversion_Approval_Status__c, 'Approval status should be cleared.');
    }

    @isTest
    static void surfacesValidationRuleErrorForSkippedStatus() {
        Lead leadRecord = createLead('New');

        try {
            Test.startTest();
            LeadStatusPathController.updateLeadStatus(leadRecord.Id, 'Proposal Shared');
            Test.stopTest();
            Assert.fail('Expected AuraHandledException for skipped status.');
        } catch (AuraHandledException ex) {
            Test.stopTest();
            Assert.isNotNull(ex.getMessage(), 'Exception message should be populated.');
            Assert.isFalse(String.isBlank(ex.getMessage()), 'Expected a validation-related message for skipped status.');
        }
    }

    @isTest
    static void surfacesValidationRuleErrorForConvertedStatus() {
        Lead leadRecord = createLead('Contacted');
        leadRecord.Street = '12 Test Street';
        leadRecord.City = 'Hyderabad';
        leadRecord.State = 'Telangana';
        leadRecord.PostalCode = '500001';
        leadRecord.Country = 'India';
        update leadRecord;

        try {
            Test.startTest();
            LeadStatusPathController.updateLeadStatus(leadRecord.Id, 'Converted');
            Test.stopTest();
            Assert.fail('Expected AuraHandledException when setting Converted directly.');
        } catch (AuraHandledException ex) {
            Test.stopTest();
            Assert.isNotNull(ex.getMessage(), 'Exception message should be populated.');
            Assert.isFalse(String.isBlank(ex.getMessage()), 'Expected a validation-related message when setting Converted directly.');
        }
    }

    private static Lead createLead(String statusValue) {
        Account principalAccount = new Account(Name = 'Principal ' + statusValue);
        insert principalAccount;

        Lead leadRecord = new Lead(
            FirstName = 'Test',
            LastName = 'Lead ' + statusValue,
            Company = 'Test Company ' + statusValue,
            Job_Title__c = 'Manager',
            Department__c = 'Sales',
            Email = 'lead.' + String.valueOf(Math.abs(Crypto.getRandomInteger())) + '@example.com',
            MobilePhone = '8787878787',
            STD_Code__c = '120',
            Status = 'New',
            LeadSource = 'Phone',
            Industry = 'Food, Beverage & Agriculture',
            Sub_Industry__c = 'Food Processing',
            Customer_Type__c = 'Government',
            Street = '12 Test Street',
            City = 'Hyderabad',
            State = 'Telangana',
            PostalCode = '500001',
            Country = 'India',
            Rating = 'Hot',
            Purchase_Plan__c = 'Future (3-6 months)',
            Principals__c = principalAccount.Name,
            Place_of_Supply__c = 'Hyderabad',
            Related_Vendors__c = '[{"vendorAccountId":"001000000000001AAA","vendorName":"Dummy Vendor","productNames":["Dummy Product 1","Dummy Product 2"]}]',
            Hold_Reason__c = 'Waiting',
            Follow_Up_Date__c = Date.today().addDays(7),
            Disqualified_Reason__c = 'No response',
            Lost_Reason__c = 'Lost opportunity'
        );
        leadRecord.Status = 'New';
        insert leadRecord;

        List<String> mainSequence = new List<String>{
            'New', 'Contact Attempted', 'Contacted', 'Proposal Shared'
        };
        Integer targetIndex = mainSequence.indexOf(statusValue);
        if (targetIndex > 0) {
            for (Integer i = 1; i <= targetIndex; i++) {
                leadRecord.Status = mainSequence[i];
                update leadRecord;
            }
        } else if (statusValue != 'New') {
            leadRecord.Status = statusValue;
            update leadRecord;
        }
        return leadRecord;
    }
}