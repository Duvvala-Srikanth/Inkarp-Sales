@isTest
public class CreateQuotePDFControllerHelperTest {
    @testSetup
    public static void testData() {
        
        Contact newCon = new Contact();
        newCon.LastName ='Test 12345';
        newCon.Email='Test12345@gmail.com';
        insert newCon;
        
        Product2 product=new Product2();
        product.Name='Test';
        insert product;
        
        PricebookEntry pbe = new PricebookEntry(
            Pricebook2Id = Test.getStandardPricebookId(),
            Product2Id = product.Id,
            UnitPrice = 1020,
            IsActive = true
        );
        insert pbe;
        
        Opportunity opp=new Opportunity();
        opp.name='test';
        opp.StageName='Closed Won';
        opp.CloseDate=date.today().adddays(7);
        opp.Won_Against_Competitors__c='test won';
        opp.PO_Received__c=true;
        opp.PO_Number__c='TEST-PO-001';
        opp.PO_Value__c=1000;
        opp.PO_Date__c=Date.today();
        insert opp;
        
        OpportunityLineItem oli=new OpportunityLineItem();
        oli.Quantity=20;
        oli.OpportunityId=opp.id;
        oli.TotalPrice=20000;
        oli.PricebookEntryId=pbe.id;
        insert oli;
        
        Quote quoteObj=new Quote();
        quoteObj.Name='test';
        quoteObj.OpportunityId = opp.Id;
        insert quoteObj;
        
        
        ContentVersion testContentVersion = new ContentVersion(
            Title = 'Test Content',
            PathOnClient = 'TestPath',
            VersionData = Blob.valueOf('Test Content Data')
        );
        insert testContentVersion;
        
        
        
        
    }
    
    @isTest
    public static void getTemplates(){
        Test.startTest();
        List<EmailTemplate> templates = CreateQuotePDFControllerHelper.getTemplates();
        Test.stopTest();
        
    }
    
    @isTest
    static void testGetEmailTemplateBody() {
        
        
        List<ContentVersion> lstConVer = [Select Id From ContentVersion limit 1];
        list<String> contentVersionId= new list<String>();
        for(ContentVersion cv:lstConVer){
            contentVersionId.add(cv.id);
        }
        List<Opportunity> opp = [Select Id,Name from Opportunity limit 1];
        list<Quote>quote= [Select id from Quote limit 1];
        String strQuoteId=quote[0].Id;
        
        test.startTest();
        
        EmailTemplate email=[Select id,FolderId,TemplateType,TemplateStyle,BrandTemplateId from EmailTemplate limit 1];
        EmailTemplate testTemplate = new EmailTemplate(
            Name = 'Quote Template Test',
            DeveloperName = 'Quote_Template_Test',
            HtmlValue = '<html><body>Test Email Template Body</body></html>',
            Subject = 'Test Subject',
            FolderId=UserInfo.getUserId(),
            TemplateType='Custom',
            BrandTemplateId=email.BrandTemplateId
            //TemplateStyle=email.TemplateStyle
            
        );
        insert testTemplate;
        string templateId=testTemplate.id;
        
        CreateQuotePDFControllerHelper.sendMailAlongAttachment(strQuoteId,'ritu.dubey@cloudxperts.co.in','shubhangi.sharma@cloudxperts.co.in','Body',templateId,'Test Subject',contentVersionId);
        CreateQuotePDFControllerHelper.getEmailTemplateBody(strQuoteId);
        
        
        test.stopTest();
        
    }
    
    @istest
    static void testUploadFile() {
        
        Contact con=[Select id from Contact limit 1];
        ContentDocumentLink cdl=new ContentDocumentLink(
            LinkedEntityId=con.id);
        Blob testBlob = Blob.valueOf('Test file content'); 
        String testFileName = 'TestFile.txt'; 
        String testParentId = cdl.LinkedEntityId; 
        
        Test.startTest();
        CreateQuotePDFControllerHelper.uploadFile(testFileName, testBlob, testParentId);
        Test.stopTest();
        
    }
}