@isTest
public class OpportunityLineItemTriggerHandlerTest {
    @testSetup
    public static void testData(){
        
        // Pricebook2 pb = new Pricebook2(Name = 'Standard Price Book 2009', Description = 'Price Book 2009 Products', IsActive = true );
        // insert pb;
        Product2 product=new Product2();
        product.Name='Test';
        insert product;
        
        Pricebook2 standardPricebook = new Pricebook2(
            Id = Test.getStandardPricebookId(),
            IsActive = true
        ); Update standardPricebook;
        PricebookEntry pbe = new PricebookEntry(
            Pricebook2Id = standardPricebook.Id,
            Product2Id = product.Id,
            UnitPrice = 1020,
            IsActive = true
        );
        Insert pbe;
        
        Opportunity opp=new Opportunity();
        opp.name='test';
        opp.StageName='Qualification';
        opp.CloseDate=date.today().adddays(7);
        insert opp;
        
        OpportunityLineItem oli=new OpportunityLineItem();
        oli.Quantity=20;
        oli.OpportunityId=opp.id;
        oli.TotalPrice=20000;
        oli.PricebookEntryId=pbe.id;
        insert oli;
        
    }
    @isTest
    public static void validateQuantityOnUpdate_Test(){
        List<OpportunityLineItem> listOfOli=[SELECT id,Quantity FROM OpportunityLineItem];
        System.assert(!listOfOli.isEmpty(), 'Test data missing');
        listOfOli[0].Quantity = 20.10;
        Test.startTest();
        Database.SaveResult[] results = Database.update(listOfOli, false);
        Test.stopTest();
        System.assert(!results[0].isSuccess(), 'Expected update to fail for decimal quantity');
        System.assertEquals('Quantity cannot be in decimal', results[0].getErrors()[0].getMessage());
    }

    @isTest
    public static void validateQuantityOnInsert_DecimalQuantity_Test(){
        List<OpportunityLineItem> listOfOli = [SELECT Id, Quantity FROM OpportunityLineItem];
        System.assert(!listOfOli.isEmpty(), 'Test data missing');
        listOfOli[0].Quantity = 20.5;
        Test.startTest();
        OpportunityLineItemTriggerHandler.validateQuantityOnInsert(listOfOli);
        Test.stopTest();
        System.assert(listOfOli[0].hasErrors(), 'Expected decimal quantity error on insert');
    }

    @isTest
    public static void validateQuantityOnUpdate_DecimalQuantity_Test(){
        List<OpportunityLineItem> listOfOli = [SELECT Id, Quantity FROM OpportunityLineItem];
        System.assert(!listOfOli.isEmpty(), 'Test data missing');
        Map<Id, OpportunityLineItem> oldMap = new Map<Id, OpportunityLineItem>(
            new List<OpportunityLineItem>{ listOfOli[0].clone(true) }
        );
        listOfOli[0].Quantity = 20.5;
        Test.startTest();
        OpportunityLineItemTriggerHandler.validateQuantityOnUpdate(listOfOli, oldMap);
        Test.stopTest();
        System.assert(listOfOli[0].hasErrors(), 'Expected decimal quantity error on update');
    }
}