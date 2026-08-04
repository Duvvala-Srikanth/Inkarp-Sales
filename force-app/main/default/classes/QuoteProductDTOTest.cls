@isTest
private class QuoteProductDTOTest {

    @isTest
    static void testProductRowDTO_fieldAssignment() {
        QuoteProductDTO.ProductRowDTO row = new QuoteProductDTO.ProductRowDTO();
        row.pricebookEntryId = null;
        row.productName = 'Test Product';
        row.productCode = 'TP-001';
        row.unitPrice = 100.00;
        row.currencyIsoCode = 'INR';
        row.partNumber = 'PN-001';
        row.vendorName = 'Test Vendor';
        row.vendorPrincipalName = 'Test Principal';
        row.productCategory = 'Category A';
        row.productSubCategory = 'Sub-Category A';
        row.listPrice = 100.00;

        Assert.areEqual('Test Product', row.productName, 'productName should be set');
        Assert.areEqual('TP-001', row.productCode, 'productCode should be set');
        Assert.areEqual(100.00, row.unitPrice, 'unitPrice should be set');
        Assert.areEqual('INR', row.currencyIsoCode, 'currencyIsoCode should be set');
    }

    @isTest
    static void testSelectionDTO_fieldAssignment() {
        QuoteProductDTO.SelectionDTO sel = new QuoteProductDTO.SelectionDTO();
        sel.pricebookEntryId = null;
        sel.quantity = 5;
        sel.listPrice = 200.00;
        sel.unitPriceOverride = 180.00;
        sel.isFOC = false;
        sel.isOptional = true;
        sel.listPriceEdited = true;
        sel.discount = 10;
        sel.productCode = 'SEL-001';
        sel.productName = 'Selection Product';

        Assert.areEqual(5, sel.quantity, 'quantity should be set');
        Assert.areEqual(200.00, sel.listPrice, 'listPrice should be set');
        Assert.areEqual(10, sel.discount, 'discount should be set');
        Assert.isFalse(sel.isFOC, 'isFOC should be false');
        Assert.isTrue(sel.isOptional, 'isOptional should be true');
    }

    @isTest
    static void testFocItemDTO_fieldAssignment() {
        QuoteProductDTO.FocItemDTO foc = new QuoteProductDTO.FocItemDTO();
        foc.inkarpFOC = true;
        foc.productId = null;
        foc.brand = 'TestBrand';
        foc.description = 'FOC Description';
        foc.quantity = 3;
        foc.valueInclGst = 5000;
        foc.fileName = 'file.pdf';
        foc.fileBase64 = 'abc123';
        foc.existingFocId = null;
        foc.includeInQuote = true;
        foc.thirdPartyProductName = 'Third Party Product';

        Assert.isTrue(foc.inkarpFOC, 'inkarpFOC should be true');
        Assert.areEqual(3, foc.quantity, 'quantity should be set');
        Assert.areEqual(5000, foc.valueInclGst, 'valueInclGst should be set');
        Assert.areEqual('file.pdf', foc.fileName, 'fileName should be set');
        Assert.areEqual('Third Party Product', foc.thirdPartyProductName, 'thirdPartyProductName should be set');
    }

    @isTest
    static void testOptionalItemDTO_fieldAssignment() {
        QuoteProductDTO.OptionalItemDTO opt = new QuoteProductDTO.OptionalItemDTO();
        opt.pricebookEntryId = null;
        opt.productId = null;
        opt.productName = 'Optional Product';
        opt.productCode = 'OPT-001';
        opt.quantity = 2;
        opt.unitPrice = 300.00;
        opt.brand = 'Opt Brand';
        opt.description = 'Optional description';
        opt.includeInQuote = false;

        Assert.areEqual('Optional Product', opt.productName, 'productName should be set');
        Assert.areEqual(2, opt.quantity, 'quantity should be set');
        Assert.areEqual(300.00, opt.unitPrice, 'unitPrice should be set');
        Assert.isFalse(opt.includeInQuote, 'includeInQuote should be false');
    }

    @isTest
    static void testQuoteFileDTO_fieldAssignment() {
        QuoteProductDTO.QuoteFileDTO qf = new QuoteProductDTO.QuoteFileDTO();
        qf.fileName = 'quote.pdf';
        qf.fileBase64 = 'base64data';

        Assert.areEqual('quote.pdf', qf.fileName, 'fileName should be set');
        Assert.areEqual('base64data', qf.fileBase64, 'fileBase64 should be set');
    }

    @isTest
    static void testUpsertResult_fieldAssignment() {
        QuoteProductDTO.UpsertResult res = new QuoteProductDTO.UpsertResult();
        res.quoteId = null;
        res.quoteLineItemIds = new List<Id>();
        res.opportunityLineItemIds = new List<Id>();
        res.focRecordIds = new List<Id>();
        res.message = 'Test message';
        res.receivedSelectionCount = 3;
        res.builtQuoteLineCount = 2;
        res.builtOpportunityLineCount = 2;

        Assert.areEqual('Test message', res.message, 'message should be set');
        Assert.areEqual(3, res.receivedSelectionCount, 'receivedSelectionCount should be set');
        Assert.areEqual(2, res.builtQuoteLineCount, 'builtQuoteLineCount should be set');
        Assert.areEqual(0, res.quoteLineItemIds.size(), 'quoteLineItemIds should be empty list');
    }
}