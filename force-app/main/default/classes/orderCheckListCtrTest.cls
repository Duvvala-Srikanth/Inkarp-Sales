@isTest
public class orderCheckListCtrTest {
    @testSetup
    public static void testData(){
        Account accObj = new Account(Name = 'Test Acc');
        insert accObj;

        Account accObj1 = new Account(Name = 'Accs Testing 1');
        insert accObj1;

        Contact newCon = new Contact(LastName = 'Test 12345', Email = 'Test12345@gmail.com');
        insert newCon;

        Product2 product = new Product2(Name = 'Test');
        insert product;

        PricebookEntry pbe = new PricebookEntry(
            Pricebook2Id = Test.getStandardPricebookId(),
            Product2Id   = product.Id,
            UnitPrice    = 1020,
            IsActive     = true
        );
        insert pbe;

        // Insert directly at Closed Won — avoids 3 stage-transition DMLs and their
        // associated flow invocations (TaskManager x3, RTF email alert x3), freeing
        // significant SOQL/DML budget for the operations below.
        Opportunity opp = new Opportunity(
            Name                       = 'test',
            StageName                  = 'Closed Won',
            CloseDate                  = Date.today().addDays(7),
            Won_Against_Competitors__c = 'test won'
        );
        insert opp;

        OpportunityLineItem oli = new OpportunityLineItem(
            Quantity         = 20,
            OpportunityId    = opp.Id,
            TotalPrice       = 20000,
            PricebookEntryId = pbe.Id
        );
        insert oli;

        // quoteObj — used by getData3 and insertAttachment tests
        Quote quoteObj = new Quote(Name = 'test', OpportunityId = opp.Id, ContactId = newCon.Id);
        insert quoteObj;

        Quote orderQuote = new Quote(Name = 'Order Checklist Test Quote', OpportunityId = opp.Id);
        insert orderQuote;

        QuoteLineItem qliObj = new QuoteLineItem(
            QuoteId                = quoteObj.Id,
            OpportunityLineItemId  = oli.Id,
            PricebookEntryId       = pbe.Id,
            Product2Id             = product.Id,
            Quantity               = 20,
            UnitPrice              = 1000
        );
        insert qliObj;

        // Pre-create Order + FOC here so no flows fire inside individual test methods.
        // The Sales Order Automation and Quote StageChange Handler flows run in this
        // testSetup transaction (fresh governor-limit budget) rather than inside tests.
        Order salesOrderObj = new Order(
            AccountId        = accObj.Id,
            QuoteId          = orderQuote.Id,
            Status           = 'Sales Order Setup',
            EffectiveDate    = System.Today().addDays(10),
            CurrencyIsoCode  = 'INR',
            Exchange_Rate__c = 1
        );
        insert salesOrderObj;

        Free_Of_Cost_Supplies__c focRecord = new Free_Of_Cost_Supplies__c(
            Sales_Order__c              = salesOrderObj.Id,
            Quantity__c                 = 100,
            Value__c                    = 100000,
            Vendor_Quote_Attached_Status__c = 'Yes'
        );
        insert focRecord;

        ContentVersion contentVersion = new ContentVersion(
            Title        = 'Test Content',
            PathOnClient = 'TestPath',
            VersionData  = Blob.valueOf('Test Content Data')
        );
        insert contentVersion;
    }

    // Returns the Order pre-created in testSetup. All flow automations (Sales Order Automation,
    // Quote StageChange Handler) already ran there — no flows fire in individual test methods.
    private static Order createSalesOrder() {
        return [SELECT Id FROM Order WHERE Status = 'Sales Order Setup' LIMIT 1];
    }

    @IsTest
    static void orderCheckListCtr_getData(){
        Order orderObj = createSalesOrder();
        Test.startTest();
        orderCheckListCtr.getData(orderObj.Id,'Order_Checklist_BOQ_Fields', 'OrderItem');
        Test.stopTest();
    }
    @IsTest
    static void orderCheckListCtr_getData1(){
        Order orderObj = createSalesOrder();
        Test.startTest();
        orderCheckListCtr.getData(orderObj.Id,'Order_Checklist_BOQ_Fields', 'OrderItem');
        Test.stopTest();
    }
    @IsTest
    static void orderCheckListCtr_getData2(){
        Order orderObj = createSalesOrder();
        Test.startTest();
        orderCheckListCtr.getData(orderObj.Id,'Order_Checklist_BOQ_Fields', '');
        Test.stopTest();
    }
    @IsTest
    static void orderCheckListCtr_getData3(){
        Quote quoteObj=[SELECT Id FROM Quote LIMIT 1];
        Test.startTest();
        orderCheckListCtr.getData(quoteObj.Id,'Order_Checklist_BOQ_Fields', 'OrderItem');
        Test.stopTest();
    }
    @IsTest
    static void orderCheckListCtr_getPDFBlob(){
        Order orderObj = createSalesOrder();
        Test.startTest();
        Blob pdfContent=orderCheckListCtr.getPDFBlob(orderObj.Id, 'OrderChecklist');
        Test.stopTest();
    }
    @IsTest
    static void orderCheckListCtr_insertAttachment(){
        Quote quoteObj=[SELECT Id FROM Quote LIMIT 1];
        Test.startTest();
        Blob pdfBody = orderCheckListCtr.getPDFBlob(quoteObj.Id, 'QuotePDF');
        orderCheckListCtr.insertAttachment(quoteObj.Id,pdfBody, 'QuotePDF');
        Test.stopTest();
    }
    @IsTest
    static void orderCheckListCtr_deleteRecord(){
        Order orderObj = createSalesOrder();
        Free_Of_Cost_Supplies__c focRecord=[SELECT Id FROM Free_Of_Cost_Supplies__c LIMIT 1];
        Test.startTest();
        orderCheckListCtr.deleteRecord(focRecord.Id);
        Test.stopTest();
    }
    @IsTest
    static void orderCheckListCtr_saveData(){
        Order orderObj = createSalesOrder();
        Test.startTest();
        orderCheckListCtr.savedata('', orderObj.Id);
        Test.stopTest();
    }

    @IsTest
    static void orderCheckListCtr_saveData1(){
        Order orderObj = createSalesOrder();
        ContentVersion contentVersionObj = [SELECT Id,Title,ContentDocumentId FROM ContentVersion LIMIT 1];
        ContentDocumentLink documentLinkObj=new ContentDocumentLink();
        documentLinkObj.LinkedEntityId = orderObj.Id;
        documentLinkObj.ContentDocumentId = contentVersionObj.ContentDocumentId;
        insert documentLinkObj;
        Test.startTest();
        List<orderCheckListCtr.FocSuppliesRecords> listOfFocRecords = new List<orderCheckListCtr.FocSuppliesRecords>();
        orderCheckListCtr.FocSuppliesRecords focRecord =new orderCheckListCtr.FocSuppliesRecords();
        focRecord.productBrand ='test';
        focRecord.productDescription ='test';
        focRecord.quantity ='100';
        focRecord.value ='1000';
        focRecord.vendorQuoteAttached ='Yes';
        listOfFocRecords.add(focRecord);
        orderCheckListCtr.listWrapper dataWrapperObj =new orderCheckListCtr.listWrapper();
        dataWrapperObj.checkListRefrence = 'test';
        dataWrapperObj.bankAccountNoValuePO = '987654321';
        dataWrapperObj.focSuppliesRecords =listOfFocRecords;
        dataWrapperObj.poDate=String.ValueOf(System.Today());
        dataWrapperObj.orderTo='Name';
        dataWrapperObj.serviceIncharge='Test';
        dataWrapperObj.branch='Noida';
        dataWrapperObj.region='India';
        dataWrapperObj.poRefrence='Reference';
        dataWrapperObj.quoteRefrence='qRef';
        dataWrapperObj.typeOfOrder='FC';
        dataWrapperObj.emdSubmitted='NA';
        dataWrapperObj.ddNumber='123';
        dataWrapperObj.portOfDestinationValue='123';
        dataWrapperObj.insuranceTermsValue='123';
        dataWrapperObj.customerBillGst='123';
        dataWrapperObj.customerShipGst='123';
        dataWrapperObj.endUserName='User123';
        dataWrapperObj.contactPersonName='Test';
        dataWrapperObj.endUserDepartment='Test';
        dataWrapperObj.contactPersonDepartment='Test';
        dataWrapperObj.endUserEmail='Test@test.com';
        dataWrapperObj.contactPersonEmail='Test@test.com';
        dataWrapperObj.endUserContact='12345';
        dataWrapperObj.contactPersonContact='12345';
        dataWrapperObj.poTermsValue='123';
        dataWrapperObj.freightForwarderName='Test Name';
        dataWrapperObj.freightForwarderAddress='Noida';
        dataWrapperObj.freightForwarderContactName='Test Name';
        dataWrapperObj.freightForwarderContactEmail='Test@test.com';
        dataWrapperObj.modeOfShipment='Sea';
        dataWrapperObj.paymentTerm='NA';
        dataWrapperObj.epcgLicenseValue='123';
        dataWrapperObj.eucRequiredValue='123';
        dataWrapperObj.bankNameValue='123';
        dataWrapperObj.bankBranchNameValue='String';
        dataWrapperObj.bankIfscCodeValue='adc12';
        dataWrapperObj.bankSwiftCodeValue='afasd';
        dataWrapperObj.bankAccountNoValue='1234';
        dataWrapperObj.bankAddressValue='Noida';
        dataWrapperObj.bankEmailIdValue='test@test.com';
        dataWrapperObj.bankNameValuePO='123';
        dataWrapperObj.bankBranchNameValuePO='123';
        dataWrapperObj.bankIfscCodeValuePO='123';
        dataWrapperObj.bankSwiftCodeValuePO='123';
        dataWrapperObj.bankAddressValuePO='123';
        dataWrapperObj.bankEmailIdValuePO='123';
        dataWrapperObj.bankAccountHolderNameValue='123';
        dataWrapperObj.bankPanNoValue='123';
        dataWrapperObj.bankCopyOfPanValue='123';
        dataWrapperObj.isIqOqInOurScopeValue='123';
        dataWrapperObj.commissionPayableValue='123';
        dataWrapperObj.additionalWarrantyValue='123';
        dataWrapperObj.amcOfferedValue='123';
        dataWrapperObj.pbgAsPerPoValue='123';
        dataWrapperObj.pbgValue='123';
        dataWrapperObj.shippingDocuments='123';
        dataWrapperObj.specialRequest='123';
        dataWrapperObj.otherPaymentTermsValue='123';
        dataWrapperObj.bgSubmitted='123';
        dataWrapperObj.cadTerm='123';
        dataWrapperObj.FreeofCostSupplyIncluded='123';
        dataWrapperObj.expectedDeliveryDateValue=String.ValueOf(System.Today());
        dataWrapperObj.dateOfDD=String.ValueOf(System.Today());
        dataWrapperObj.emdCollectiondate=String.ValueOf(System.Today());
        dataWrapperObj.bgcollectiontarget=String.ValueOf(System.Today());
        dataWrapperObj.commissionAmountValue='123';
        dataWrapperObj.costOfIqAndOQValue='123';
        dataWrapperObj.freightForwarderContactNumber='123';
        dataWrapperObj.valueOfBg='123';
        dataWrapperObj.valueOfEmd='123';
        orderCheckListCtr.savedata(JSON.serialize(dataWrapperObj), orderObj.Id);
        Test.stopTest();
    }
}