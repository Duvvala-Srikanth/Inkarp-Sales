@isTest
private class LeadEstimatePDFController_Test {

    @isTest static void testConstructorParsesEstimateJsonAndCalculatesTotals() {
        // Prepare a lead with Estimate_Json__c containing two line items in INR
        Lead ld = new Lead(FirstName='A', LastName='Tester', Company='PDF Co', Email='a@test.com', Purchase_Plan__c = 'Future (3-6 months)');
        insert ld;

        // Build JSON: two lines (unitPrice 100 qty2 gst 18) and (unitPrice 50 qty1 gst 0)
        List<Map<String, Object>> lines = new List<Map<String, Object>>();
        Map<String, Object> l1 = new Map<String, Object>{
            'productCode' => 'P-1',
            'productName' => 'Prod 1',
            'unitPrice' => 100,
            'quantity' => 2,
            'currencyCode' => 'INR',
            'gstRate' => 18
        };
        Map<String, Object> l2 = new Map<String, Object>{
            'productCode' => 'P-2',
            'productName' => 'Prod 2',
            'unitPrice' => 50,
            'quantity' => 1,
            'currencyCode' => 'INR',
            'gstRate' => 0
        };
        lines.add(l1);
        lines.add(l2);
        String estimateJson = JSON.serialize(lines);

        // Save estimate on lead
        update new Lead(Id = ld.Id, Estimate_Json__c = estimateJson);

        // Set current page parameters so controller constructor picks up leadId
        PageReference pr = new PageReference('/apex/dummy'); // page name not required
        pr.getParameters().put('leadId', ld.Id);
        Test.setCurrentPageReference(pr);

        Test.startTest();
            LeadEstimatePDFController controller = new LeadEstimatePDFController();
        Test.stopTest();

        // Expected calculations:
        // line1: 100 * 2 = 200
        // line2: 50 * 1 = 50
        // subtotal = 250
        // gstRate derived from first gst>0 line = 18
        // totalGSTAmount = 250 * 18% = 45
        // grandTotal = 295

        Assert.areEqual(250.00, controller.subTotal.setScale(2), 'Subtotal should be 250.00');
        Assert.areEqual(18.00, controller.gstRate.setScale(2), 'GST rate should be 18');
        Assert.areEqual(45.00, controller.totalGSTAmount.setScale(2), 'Total GST should be 45.00');
        Assert.areEqual(295.00, controller.grandTotal.setScale(2), 'Grand total should be 295.00');

        Assert.isNotNull(controller.lineItems);
        Assert.areEqual(2, controller.lineItems.size(), 'Should parse two line items');
        // Verify first line values
        LeadEstimatePDFController.LineItemWrapper w = controller.lineItems[0];
        Assert.areEqual(100.00, w.unitPrice.setScale(2), 'Unit price for first item');
        Assert.areEqual(2, w.quantity);
    }

    @isTest static void testConstructorHandlesEmptyOrMalformedJsonGracefully() {
        Lead ld = new Lead(FirstName='B', LastName='NoJson', Company='PDF Co', Email='b@test.com', Purchase_Plan__c = 'Future (3-6 months)');
        insert ld;

        // No estimate JSON
        PageReference pr = new PageReference('/apex/dummy2');
        pr.getParameters().put('leadId', ld.Id);
        Test.setCurrentPageReference(pr);

        Test.startTest();
            LeadEstimatePDFController ctrl = new LeadEstimatePDFController();
        Test.stopTest();

        // With no JSON, subtotal and grand totals remain zero and lineItems empty
        Assert.areEqual(0, ctrl.lineItems.size(), 'No line items expected');
        Assert.areEqual(0.00, ctrl.subTotal.setScale(2), 'Subtotal should be zero');
    }

    @isTest static void testConstructorWithCurrencyConversion() {
        // Test currency conversion logic for non-INR currencies
        Lead ld = new Lead(FirstName='C', LastName='MultiCurrency', Company='MultiCo', Email='multi@test.com', Purchase_Plan__c = 'Future (3-6 months)');
        insert ld;

        // Build JSON with USD currency (will be converted to INR)
        List<Map<String, Object>> lines = new List<Map<String, Object>>();
        Map<String, Object> l1 = new Map<String, Object>{
            'productCode' => 'P-USD',
            'productName' => 'USD Product',
            'unitPrice' => 100,
            'quantity' => 1,
            'currencyCode' => 'USD',
            'gstRate' => 18
        };
        lines.add(l1);
        String estimateJson = JSON.serialize(lines);

        update new Lead(Id = ld.Id, Estimate_Json__c = estimateJson);

        PageReference pr = new PageReference('/apex/dummyCurrency');
        pr.getParameters().put('leadId', ld.Id);
        Test.setCurrentPageReference(pr);

        Test.startTest();
            LeadEstimatePDFController controller = new LeadEstimatePDFController();
        Test.stopTest();

        // Verify currency conversion logic was executed
        Assert.areEqual(1, controller.lineItems.size(), 'Should have one line item');
        LeadEstimatePDFController.LineItemWrapper w = controller.lineItems[0];
        
        Assert.isTrue(w.isConverted, 'Line item should be marked as converted');
        Assert.areEqual('USD', w.originalCurrencyCode, 'Original currency should be USD');
        Assert.areEqual(100.00, w.originalUnitPrice.setScale(2), 'Original unit price should be 100 USD');
        Assert.areEqual(100.00, w.originalLineTotal.setScale(2), 'Original line total should be 100 USD');
        Assert.isNotNull(w.unitPrice, 'Converted INR unit price should be set');
        Assert.isNotNull(w.lineTotal, 'Converted INR line total should be set');
        Assert.isTrue(controller.subTotal > 0, 'Subtotal should be greater than zero after conversion');
    }

    @isTest static void testConstructorWithMissingCurrencyCode() {
        // Test default to INR when currencyCode is null
        Lead ld = new Lead(FirstName='D', LastName='NoCurrency', Company='NoCurrencyCo', Email='d@test.com', Purchase_Plan__c = 'Future (3-6 months)');
        insert ld;

        List<Map<String, Object>> lines = new List<Map<String, Object>>();
        Map<String, Object> l1 = new Map<String, Object>{
            'productCode' => 'P-NOCCY',
            'productName' => 'No Currency Product',
            'unitPrice' => 50,
            'quantity' => 2,
            'gstRate' => 12
        };
        // Note: no currencyCode in the map - should default to INR
        lines.add(l1);
        String estimateJson = JSON.serialize(lines);

        update new Lead(Id = ld.Id, Estimate_Json__c = estimateJson);

        PageReference pr = new PageReference('/apex/dummyNoCcy');
        pr.getParameters().put('leadId', ld.Id);
        Test.setCurrentPageReference(pr);

        Test.startTest();
            LeadEstimatePDFController controller = new LeadEstimatePDFController();
        Test.stopTest();

        Assert.areEqual(1, controller.lineItems.size(), 'Should have one line item');
        LeadEstimatePDFController.LineItemWrapper w = controller.lineItems[0];
        
        Assert.isFalse(w.isConverted, 'Line item should not be marked as converted (defaults to INR)');
        Assert.areEqual(null, w.originalCurrencyCode, 'Original currency code should be null for INR');
        Assert.areEqual(50.00, w.unitPrice.setScale(2), 'Unit price should be 50');
        Assert.areEqual(100.00, w.lineTotal.setScale(2), 'Line total should be 100 (50 * 2)');
    }
}