@isTest
public class OrderChecklistPdfTest {
    @testSetup
    public static void testData(){
        Account accObj=new Account();
        accObj.Name= 'Test Acc';
        insert accObj;

        Contact newCon = new Contact();
        newCon.LastName ='Test 12345';
        newCon.Email='Test12345@gmail.com';

        insert newCon;
        
        Product2 product=new Product2();
        product.Name='Test';
        product.IsActive = true;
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
        quoteObj.ContactId= newCon.Id ;
        insert quoteObj;
        
        QuoteLineItem qliObj=new QuoteLineItem();
        qliObj.QuoteId= quoteObj.Id;
        qliObj.OpportunityLineItemId= oli.Id;
        qliObj.PricebookEntryId= pbe.id;
        qliObj.Product2Id= product.id;
        qliObj.Quantity =20;
        qliObj.UnitPrice =1000;
        qliObj.Discount_Approved_Status__c = 'Approved';
        insert qliObj;

        Quote orderQuote = new Quote(Name = 'Order Checklist Test Quote', OpportunityId = opp.Id, Status = 'Draft');
        insert orderQuote;
        orderQuote.Status = 'Accepted';
        orderQuote.Po_Number__c = 'N/A';
        orderQuote.Po_Value__c = 0;
        orderQuote.PO_File__c= true;
        update orderQuote;

        Order salesOrderObj = new Order();
        salesOrderObj.AccountId = accObj.Id;
        salesOrderObj.QuoteId = orderQuote.Id;
        salesOrderObj.Status = 'Sales Order Setup';
        salesOrderObj.EffectiveDate = System.Today().addDays(10);
        salesOrderObj.CurrencyIsoCode = 'INR';
        salesOrderObj.Exchange_Rate__c = 1;
        salesOrderObj.ShippingStreet = '123 Test St';
        salesOrderObj.ShippingCity = 'Test City';
        salesOrderObj.ShippingState = 'Rajasthan';
        salesOrderObj.ShippingCountry = 'India';
        salesOrderObj.ShippingPostalCode = '400001';
        insert salesOrderObj;

        // Two OrderItems: one normal, one zero-price — covers getHasZeroUnitPrice() branch
        // and triggers OrderItemComparator.compare() during sort
        OrderItem oi1 = new OrderItem(
            OrderId = salesOrderObj.Id,
            PricebookEntryId = pbe.Id,
            Quantity = 5,
            UnitPrice = 1000
        );
        insert oi1;

        OrderItem oi2 = new OrderItem(
            OrderId = salesOrderObj.Id,
            PricebookEntryId = pbe.Id,
            Quantity = 1,
            UnitPrice = 0
        );
        insert oi2;

        Free_Of_Cost_Supplies__c focRecord= new Free_Of_Cost_Supplies__c();
        focRecord.Sales_Order__c =salesOrderObj.Id;
        focRecord.Quantity__c = 100;
        focRecord.Value__c = 100000;
        focRecord.Vendor_Quote_Attached_Status__c = 'Yes';
        insert focRecord;

        ContentVersion contentVersion = new ContentVersion();
        contentVersion.Title = 'Test Content';
        contentVersion.PathOnClient = 'TestPath';
        contentVersion.VersionData = Blob.valueOf('Test Content Data');
        insert contentVersion;
    }
    @IsTest
    static void OrderChecklistPdf_ConstructorMethod(){
        Order orderObj=[SELECT Id FROM Order limit 1];
        Test.startTest();
        if(orderObj != null){
            PageReference pageRef = Page.OrderChecklist;
            Test.setCurrentPage(pageRef);
            ApexPages.Standardcontroller sc = new ApexPages.Standardcontroller(orderObj);
            ApexPages.currentPage().getParameters().put('recId',orderObj.Id);
            OrderChecklistPdf orderPDFObj=new OrderChecklistPdf();  
            orderPDFObj.getOrderItems();
            orderPDFObj.getHasZeroUnitPrice();
            orderPDFObj.getHasZeroUnitPrice3();
            orderPDFObj.getCurrentFinancialYear();
            Double exp = orderPDFObj.overallExpenses;
        }
        Test.stopTest();   
    }
    @IsTest
    static void OrderChecklistPdf_getPDFBlob(){
        Order orderObj=[SELECT Id FROM Order limit 1];
        Test.startTest();
        Blob pdfContent=OrderChecklistPdf.getPDFBlob(orderObj.Id, 'OrderChecklist');
        Test.stopTest();
    }
    @IsTest
    static void OrderChecklistPdf_insertAttachment(){
        Order orderObj=[SELECT Id FROM Order limit 1];
        Test.startTest();
        OrderChecklistPdf.WrapperClass wrap = OrderChecklistPdf.insertAttachment(orderObj.Id);
        Test.stopTest();
        String docId = wrap.contentDocumentId;
        
    }
}