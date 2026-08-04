@isTest
public class quoteLineItemTriggerHandlerTest {
	@testSetup
    public static void testData(){
        Product2 product=new Product2();
        product.Name='Test';
        insert product;
        
        Pricebook2 standardPricebook = new Pricebook2(
            Id = Test.getStandardPricebookId(),
            IsActive = true
        ); 
        update standardPricebook;
        PricebookEntry pbe = new PricebookEntry(
            Pricebook2Id = standardPricebook.Id,
            Product2Id = product.Id,
            UnitPrice = 1020,
            IsActive = true
        );
        insert pbe;
        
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
        
        Quote quoteObj=new Quote();
        quoteObj.Name='test';
        quoteObj.OpportunityId = opp.Id;
        insert quoteObj;

        QuoteLineItem qliObj=new QuoteLineItem();
        qliObj.Quantity=20;
        qliObj.UnitPrice = 100;
        qliObj.QuoteId= quoteObj.Id;
        qliObj.Product2Id = product.Id;
        qliObj.PricebookEntryId=pbe.Id;
        qliObj.OpportunityLineItemId = oli.Id;
        insert qliObj;
    }
    @isTest
    public static void validateQuantityOnUpdate_Test(){
        List<QuoteLineItem> listOfQli=[SELECT Id,Quantity FROM QuoteLineItem];
        Test.startTest();
        if(!(listOfQli.isEmpty())){
            listOfQli[0].Quantity = 20.10;
            update listOfQli;
        }
        Test.stopTest();
    }
}