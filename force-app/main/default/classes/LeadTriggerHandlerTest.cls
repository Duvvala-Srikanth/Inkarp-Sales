@isTest
public class LeadTriggerHandlerTest {
    @isTest
    static void testLeadSharingSettingUpdate() {
        
        Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User']; 
        User testUser1 = new User(
            ProfileId = p.Id,
            FirstName='Test', 
            LastName = 'TestUser1',
            Email = 'testuser1@example.com',
            Username = 'testuser1@example.com' + System.currentTimeMillis(),
            Alias = 'tuser',
            TimeZoneSidKey = 'America/Los_Angeles',
            LocaleSidKey = 'en_US',
            EmailEncodingKey = 'UTF-8',
            LanguageLocaleKey = 'en_US'
        );
        insert testUser1;
        User testUser2 = new User(
            ProfileId = p.Id,
            FirstName='Test2', 
            LastName = 'TestUser2',
            Email = 'testuser2@example.com',
            Username = 'testuser2@example.com' + System.currentTimeMillis(),
            Alias = 'tuser2',
            TimeZoneSidKey = 'America/Los_Angeles',
            LocaleSidKey = 'en_US',
            EmailEncodingKey = 'UTF-8',
            LanguageLocaleKey = 'en_US'
        );
        insert testUser2;

        
        Lead testLead1 = new Lead(FirstName='Test', LastName = 'TestLead1', Company = 'TestCompany1', OwnerId = testUser1.Id,Job_Title__c='Manager'
                                 ,Email='testLead@gmail.com',MobilePhone='9876543210',STD_Code__c='120',Phone='98765432',
                                 Status='New',LeadSource='Phone',Industry='Industry',Customer_Type__c='Customer_Type__c',Rating='Hot',Purchase_Plan__c='Future (3-6 months)',
                                 Street='Test Street', City='Test City', State='Rajasthan', PostalCode='12345', Country='India',
                                 Related_Vendors__c='[{"vendorAccountId":"001000000000001AAA","vendorName":"Dummy Vendor","productNames":["Dummy Product 1","Dummy Product 2"]}]');

        insert new List<Lead>{ testLead1};
        testLead1.Status = 'Contact Attempted';
        update testLead1;
        testLead1.Status = 'Contacted';
        update testLead1;

        Map<Id, Lead> oldMap = new Map<Id, Lead>();
        oldMap.put(testLead1.Id, testLead1);
		List<Lead> updatedLeads = new List<Lead>();
        
        Test.startTest();
        
        testLead1.OwnerId = testUser2.Id;
        update testLead1; 
        updatedLeads.add(testLead1);
        Test.stopTest();

    }
}